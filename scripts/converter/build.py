"""Rebuild a dylib from an iOS 17 shared cache as a standalone, loadable Mach-O.

The image keeps its cache layout (every segment at its cache address), so all
image-internal PC-relative code and Swift relative pointers stay valid when
dyld slides it as a whole. Everything that reaches outside the image is
rewired: pointers become chained-fixup binds, direct branches go through new
stubs, GOT-eliminated address loads go back through GOT slots, and the
Objective-C metadata the cache builder merged into libobjc is copied back in.
"""

import collections
import json
import os
import re
import struct
import subprocess
import sys
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cache import Cache, uleb
from job import load
from resolve import Resolver, adrp_target, branch_target

PAGE = 0x4000
SELBASE = None


def align(v, a):
    return (v + a - 1) & ~(a - 1)


def p32(v):
    return struct.pack('<I', v & 0xFFFFFFFF)


def p64(v):
    return struct.pack('<Q', v & 0xFFFFFFFFFFFFFFFF)


def enc_uleb(v):
    out = bytearray()
    while True:
        b = v & 0x7F
        v >>= 7
        if v:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


class Report:
    def __init__(self):
        self.counts = collections.Counter()
        self.notes = collections.defaultdict(list)

    def add(self, key, note=None):
        self.counts[key] += 1
        if note is not None and len(self.notes[key]) < 400:
            self.notes[key].append(note)


class Builder:
    def __init__(self, cache, path, out_name, deps_map, extra_deps, exports16, report):
        self.c = cache
        self.im = cache.by_path[path]
        self.im.parse()
        self.r = Resolver(cache)
        self.out_name = out_name
        self.deps_map = deps_map
        self.extra_deps = extra_deps
        self.exports16 = exports16
        self.rep = report
        self.fixups = {}
        self.imports = {}
        self.import_list = []
        self.objc_ro = cache.by_path['/usr/lib/libobjc.A.dylib'].segment('__OBJC_RO')
        self.cache_strings = {}
        self.cache_got = {}
        self.cache_protocols = {}
        self.cache_lists = set()
        self.own_exports = {}
        self.shim_exports = {}
        self.import_renames = {}
        self.two_level = False
        self.compact = False
        self.masks_thread_register = False
        self.minimum = 0x100000
        self.relative32 = {}
        self.moves = []
        self.class_renames = {}
        self.support_exports = set()
        self.hidden_exports = set()
        self.named_functions = {}
        self.code_room = 0
        self.skip_system_deps = False
        self.arm64e = False
        self.needed_libs = set()
        self.objc_rw = cache.by_path['/usr/lib/libobjc.A.dylib'].segment('__OBJC_RW')

    def layout(self):
        im = self.im
        text = im.segment('__TEXT')
        self.base = text.vmaddr & ~(PAGE - 1)
        self.old_base = im.addr
        first_sect = min(x['addr'] for x in text.sections)
        if first_sect - self.base < 0x3000:
            self.base -= PAGE
        self.header_room = first_sect - self.base

        data = sorted((s for s in im.segments if s.name not in ('__TEXT', '__LINKEDIT')), key=lambda s: s.vmaddr)
        groups = []
        for s in data:
            lo = s.vmaddr & ~(PAGE - 1)
            hi = align(s.vmaddr + s.vmsize, PAGE)
            if groups and lo <= groups[-1]['hi']:
                groups[-1]['hi'] = max(groups[-1]['hi'], hi)
                groups[-1]['segs'].append(s)
            else:
                groups.append(dict(lo=lo, hi=hi, segs=[s]))
        for g in groups:
            names = [s.name for s in g['segs']]
            if len(names) == 1:
                g['name'] = names[0]
            elif '__DATA_CONST' in names or '__AUTH_CONST' in names:
                g['name'] = '__DATA_CONST'
            elif '__DATA' in names or '__AUTH' in names:
                g['name'] = '__DATA'
            else:
                g['name'] = names[0]
        taken = set()
        for g in sorted(groups, key=lambda g: len(g['segs'])):
            if g['name'] in taken:
                for candidate in [s.name for s in g['segs']] + ['%s%d' % (g['name'][:14], k) for k in range(2, 10)]:
                    if candidate not in taken:
                        g['name'] = candidate
                        break
            taken.add(g['name'])
        used = collections.Counter(g['name'] for g in groups)
        if any(v > 1 for v in used.values()):
            raise ValueError('segment name clash %r' % [(g['name'], [s.name for s in g['segs']]) for g in groups])
        self.groups = groups

        self.text_end = text.vmaddr + text.vmsize
        self.text_tail = bytearray()
        self.text_tail_base = align(self.text_end, 16)

        extra_group = next((g for g in groups if g['name'] == '__DATA'), groups[-1])
        self.extra_group = extra_group
        last_real = max(s.vmaddr + s.vmsize for s in extra_group['segs'])
        self.extra_base = align(last_real, 16)
        nxt = [g['lo'] for g in groups if g['lo'] > extra_group['lo']]
        self.extra_limit = min(nxt) if nxt else 1 << 64
        self.extra = bytearray()

    def tail_string(self, s):
        cachemap = self.cache_strings
        if s in cachemap:
            return cachemap[s]
        addr = self.text_tail_base + len(self.text_tail)
        self.text_tail += s + b'\0'
        cachemap[s] = addr
        return addr

    def extra_alloc(self, n, al=8):
        while (self.extra_base + len(self.extra)) % al:
            self.extra.append(0)
        addr = self.extra_base + len(self.extra)
        self.extra += b'\0' * n
        if addr + n > self.extra_limit:
            raise ValueError('extra data overflows into the next group')
        return addr

    def import_ordinal(self, names, addend=0):
        pick = None
        names = [self.import_renames.get(n, n) for n in names]
        for n in names:
            if n in self.exports16 or n in self.own_exports or n in self.shim_exports:
                pick = n
                break
        if pick is None:
            pick = names[0]
            self.rep.add('import not on 16', pick)
        lib = self.own_exports.get(pick) or self.shim_exports.get(pick) or self.exports16.get(pick)
        if lib:
            self.needed_libs.add(lib)
        key = (pick, addend)
        if key not in self.imports:
            self.imports[key] = len(self.import_list)
            self.import_list.append(key)
        return self.imports[key]

    def branch_names(self, t):
        f = t
        for _ in range(4):
            tim, names = self.r.names(f)
            if names:
                return names, 0
            g = self.r.island_target(f)
            if g is None or self.im.contains(g):
                break
            f = g
        # Arm64 caches reach some unexported code (libsystem_platform variants)
        # only through islands; bind it as the nearest export plus an offset.
        near = self.nearest(f)
        if near and near[1]:
            self.rep.counts['branch bound by offset'] += 1
            return tuple(near[0]), near[1]
        return (), 0

    def got_slot_addend(self, names, addend):
        key = (names[0], addend)
        if key in self.cache_got:
            return self.cache_got[key]
        slot = self.extra_alloc(8)
        self.fixups[slot] = ('bind', self.import_ordinal(names, addend), 0)
        self.cache_got[key] = slot
        return slot

    def got_slot(self, names):
        cachemap = self.cache_got
        key = names[0]
        if key in cachemap:
            return cachemap[key]
        slot = self.extra_alloc(8)
        self.fixups[slot] = ('bind', self.import_ordinal(names), 0)
        cachemap[key] = slot
        return slot

    def in_objc_ro(self, a):
        if self.objc_ro.vmaddr <= a < self.objc_ro.vmaddr + self.objc_ro.vmsize:
            return True
        return self.objc_rw.vmaddr <= a < self.objc_rw.vmaddr + self.objc_rw.vmsize

    def slid_at(self, a):
        for loc, raw, d in self.c.pointers(a, a + 8):
            return d
        return None

    def is_protocol(self, a):
        d = self.slid_at(a)
        if not d:
            return False
        im, names = self.r.names(d['target'])
        return '_OBJC_CLASS_$_Protocol' in names

    def is_cstring(self, a):
        try:
            s = self.c.cstring(a)
        except Exception:
            return False
        return len(s) < 4096 and all(32 <= ch < 127 for ch in s)

    def copy_string(self, a):
        return self.tail_string(self.c.cstring(a))

    def pointer_fixup(self, d, target):
        if d['auth']:
            return ('auth_rebase', target - self.base, d['div'], d['addr_div'], d['key'])
        return ('rebase', target - self.base, d.get('high8', 0))

    def bind_fixup(self, d, ordinal):
        if d['auth']:
            return ('auth_bind', ordinal, d['div'], d['addr_div'], d['key'])
        return ('bind', ordinal, 0)

    def copy_method_list(self, a, protocol=False):
        ef, cnt = struct.unpack('<II', self.c.read(a, 8))
        small = bool(ef & 0x80000000)
        es = ef & 0xFFFC
        new = self.extra_alloc(8 + 24 * cnt)
        self.put(new, p32(24) + p32(cnt))
        for k in range(cnt):
            e = a + 8 + k * es
            dst = new + 8 + k * 24
            if small:
                n, t, i = struct.unpack('<iii', self.c.read(e, 12))
                name = SELBASE + n
                types = e + 4 + t
                self.fixups[dst] = ('rebase', self.copy_string(name) - self.base, 0)
                if self.im.contains(types):
                    self.fixups[dst + 8] = ('rebase', types - self.base, 0)
                else:
                    self.fixups[dst + 8] = ('rebase', self.copy_string(types) - self.base, 0)
                if i and not protocol:
                    self.fixups[dst + 16] = ('auth_rebase', e + 8 + i - self.base, 0xC310, 1, 0)
            else:
                for fi in range(3):
                    d = self.slid_at(e + fi * 8)
                    if not d:
                        continue
                    t = d['target']
                    if fi < 2:
                        if self.im.contains(t):
                            self.fixups[dst + fi * 8] = ('rebase', t - self.base, 0)
                        else:
                            self.fixups[dst + fi * 8] = ('rebase', self.copy_string(t) - self.base, 0)
                    elif self.im.contains(t):
                        self.fixups[dst + 16] = self.pointer_fixup(d, t)
        return new

    def copy_property_list(self, a):
        es, cnt = struct.unpack('<II', self.c.read(a, 8))
        new = self.extra_alloc(8 + es * cnt)
        self.put(new, p32(es) + p32(cnt))
        for k in range(cnt):
            for fi in range(2):
                d = self.slid_at(a + 8 + k * es + fi * 8)
                if d:
                    t = d['target']
                    tgt = t if self.im.contains(t) else self.copy_string(t)
                    self.fixups[new + 8 + k * es + fi * 8] = ('rebase', tgt - self.base, 0)
        return new

    def copy_protocol_list(self, a):
        cnt = struct.unpack('<Q', self.c.read(a, 8))[0]
        new = self.extra_alloc(8 + 8 * cnt)
        self.put(new, p64(cnt))
        for k in range(cnt):
            d = self.slid_at(a + 8 + 8 * k)
            if d:
                self.fixups[new + 8 + 8 * k] = self.protocol_ref(d)
        return new

    def protocol_ref(self, d):
        t = d['target']
        if self.im.contains(t):
            return self.pointer_fixup(d, t)
        return self.pointer_fixup(d, self.copy_protocol(t))

    def copy_protocol(self, a):
        memo = self.cache_protocols
        key = a
        if key in memo:
            return memo[key]
        size = struct.unpack('<I', self.c.read(a + 64, 4))[0]
        new = self.extra_alloc(max(size, 96))
        memo[key] = new
        raw = bytearray(self.c.read(a, size))
        flags = struct.unpack_from('<I', raw, 68)[0] & ~(7 << 29)
        struct.pack_into('<I', raw, 68, flags)
        for off in range(0, size, 8):
            if off == 64:
                continue
            struct.pack_into('<Q', raw, off, 0) if off != 64 else None
        self.put(new, bytes(raw))
        mcount = 0
        for off in range(0, min(size, 96), 8):
            if off == 64:
                continue
            d = self.slid_at(a + off)
            if not d:
                continue
            t = d['target']
            dst = new + off
            if off == 0:
                self.fixups[dst] = self.bind_fixup(d, self.import_ordinal(['_OBJC_CLASS_$_Protocol']))
            elif off in (8, 80):
                self.fixups[dst] = ('rebase', self.copy_string(t) - self.base, 0)
            elif off == 16:
                self.fixups[dst] = ('rebase', self.copy_protocol_list(t) - self.base, 0)
            elif off in (24, 32, 40, 48):
                mcount += struct.unpack('<I', self.c.read(t + 4, 4))[0]
                self.fixups[dst] = ('rebase', self.copy_method_list(t, protocol=True) - self.base, 0)
            elif off in (56, 88):
                self.fixups[dst] = ('rebase', self.copy_property_list(t) - self.base, 0)
            elif off == 72:
                arr = self.extra_alloc(8 * max(mcount, 1))
                for k in range(mcount):
                    ed = self.slid_at(t + 8 * k)
                    if ed:
                        self.fixups[arr + 8 * k] = ('rebase', self.copy_string(ed['target']) - self.base, 0)
                self.fixups[dst] = ('rebase', arr - self.base, 0)
        return new

    def put(self, addr, b):
        if self.extra_base <= addr < self.extra_base + len(self.extra):
            o = addr - self.extra_base
            self.extra[o:o + len(b)] = b
        else:
            self.writes[addr] = b

    def data_pointers(self):
        im = self.im
        for s in im.segments:
            if s.name in ('__TEXT', '__LINKEDIT'):
                continue
            for loc, raw, d in self.c.pointers(s.vmaddr, s.vmaddr + s.vmsize):
                t = d['target']
                if im.contains(t):
                    self.fixups[loc] = self.pointer_fixup(d, t)
                    continue
                tim, names = self.r.names(t)
                if names:
                    self.fixups[loc] = self.bind_fixup(d, self.import_ordinal(names))
                    continue
                if self.in_objc_ro(t):
                    if self.is_protocol(t):
                        self.fixups[loc] = self.pointer_fixup(d, self.copy_protocol(t))
                    elif self.is_cstring(t):
                        self.fixups[loc] = self.pointer_fixup(d, self.copy_string(t))
                    else:
                        self.rep.add('objc_ro pointer unknown', hex(loc))
                    continue
                # A thread-local descriptor's thunk points into libdyld, at
                # _tlv_get_addr in iOS 18. Images bind it to _tlv_bootstrap.
                sect = self.section_of(loc)
                if tim is not None and tim.path.endswith('libdyld.dylib') and sect == '__thread_vars':
                    self.fixups[loc] = self.bind_fixup(d, self.import_ordinal(['__tlv_bootstrap']))
                    continue
                if tim is not None:
                    near = self.nearest(t)
                    if near and near[1] < (1 << 18):
                        self.fixups[loc] = ('bind', self.import_ordinal(near[0], near[1]), 0)
                        self.rep.counts['bind with addend'] += 1
                        continue
                self.unresolved[loc] = (d, tim.path if tim else None, sect)

    def thread_variables(self):
        # iOS 18's cache packs a 32-bit key and offset after each descriptor's
        # thunk, with the variables' total size in the third word's upper half.
        # iOS 16's _tlv_get_addr reads a 64-bit key and a 64-bit offset.
        tv = self.im.section(None, '__thread_vars')
        if not tv:
            return
        for d in range(tv['addr'], tv['addr'] + tv['size'] - 23, 24):
            packed, third = struct.unpack('<QQ', self.c.read(d + 8, 16))
            if not third >> 32:
                continue
            self.writes[d + 8] = p64(0)
            self.writes[d + 16] = p64(packed >> 32)

    def section_of(self, a):
        for x in self.im.sections():
            if x['addr'] <= a < x['addr'] + x['size']:
                return x['sectname']
        return None

    def objc(self):
        c = self.c
        im = self.im
        ii = im.section(None, '__objc_imageinfo')
        if ii:
            ver, flags = struct.unpack('<II', c.read(ii['addr'], 8))
            self.writes[ii['addr']] = p32(ver) + p32(flags & ~0x88)

        self.selref_slot = {}
        sr = im.section(None, '__objc_selrefs')
        if sr:
            for loc, raw, d in c.pointers(sr['addr'], sr['addr'] + sr['size']):
                self.selref_slot.setdefault(c.cstring(d['target']), loc)

        empty_cache = self.import_ordinal(['__objc_empty_cache'])
        classes = set()
        for sn in ('__objc_classlist', '__objc_nlclslist'):
            x = im.section(None, sn)
            if not x:
                continue
            for loc, raw, d in c.pointers(x['addr'], x['addr'] + x['size']):
                classes.add(d['target'])
        seen = set()
        work = sorted(classes)
        while work:
            cl = work.pop()
            if cl in seen or not im.contains(cl):
                continue
            seen.add(cl)
            isa = self.slid_at(cl)
            if isa and im.contains(isa['target']):
                work.append(isa['target'])
            sup = self.slid_at(cl + 8)
            if sup and im.contains(sup['target']):
                work.append(sup['target'])
            self.fixups[cl + 16] = ('bind', empty_cache, 0)
            self.writes[cl + 24] = p64(0)
            self.fixups.pop(cl + 24, None)
            self.unresolved.pop(cl + 16, None)
            self.unresolved.pop(cl + 24, None)
            bits = self.slid_at(cl + 32)
            if bits:
                ro = bits['target'] & ~7
                if im.contains(ro):
                    self.fix_ro(ro)
        self.rep.counts['objc classes'] = len(seen)

        x = im.section(None, '__objc_protolist')
        if x:
            for loc, raw, d in c.pointers(x['addr'], x['addr'] + x['size']):
                p = d['target']
                if not im.contains(p):
                    continue
                self.rep.counts['objc own protocols'] += 1
                flags = struct.unpack('<I', c.read(p + 68, 4))[0]
                self.writes[p + 68] = p32(flags & ~(7 << 29))
                for off in (24, 32, 40, 48):
                    md = self.slid_at(p + off)
                    if md and im.contains(md['target']):
                        self.fix_method_list(md['target'])

        for sn in ('__objc_catlist', '__objc_nlcatlist', '__objc_catlist2'):
            x = im.section(None, sn)
            if not x:
                continue
            for loc, raw, d in c.pointers(x['addr'], x['addr'] + x['size']):
                cat = d['target']
                if not im.contains(cat):
                    continue
                self.rep.counts['objc categories'] += 1
                for off in (16, 24):
                    md = self.slid_at(cat + off)
                    if md and im.contains(md['target']):
                        self.fix_method_list(md['target'])

        # Runtime-instantiated Swift classes have no static class-list entry.
        methods = im.section('__TEXT', '__objc_methlist')
        if getattr(self, 'engine_images', None) and methods:
            cursor = methods['addr']
            end = cursor + methods['size']
            while cursor + 8 <= end:
                flags, count = struct.unpack('<II', c.read(cursor, 8))
                stride = flags & 0xfffc
                if not stride or count * stride > end - cursor - 8:
                    raise ValueError('invalid Objective-C method list at %#x' % cursor)
                if flags & 0xc0000000 == 0xc0000000 and stride == 12:
                    self.fix_method_list(cursor)
                cursor = (cursor + 8 + count * stride + 7) & ~7

    def fix_ro(self, ro):
        for off, kind in ((32, 'methods'), (40, 'protocols'), (64, 'properties')):
            md = self.slid_at(ro + off)
            if not md:
                continue
            t = md['target']
            if t & 1:
                self.rep.add('list of lists ' + kind, hex(ro))
                self.flatten_list_of_lists(ro + off, md, t & ~1, kind)
            elif kind == 'methods' and self.im.contains(t):
                self.fix_method_list(t)

    def flatten_list_of_lists(self, field, d, lol, kind):
        es, cnt = struct.unpack('<II', self.c.read(lol, 8))
        own = []
        for k in range(cnt):
            e = lol + 8 + k * 8
            v = struct.unpack('<Q', self.c.read(e, 8))[0]
            off = v >> 16
            if off & (1 << 47):
                off -= 1 << 48
            lst = e + off
            if self.im.contains(lst):
                own.append(lst)
        if not own:
            self.fixups.pop(field, None)
            self.writes[field] = p64(0)
            return
        if len(own) == 1:
            if kind == 'methods':
                self.fix_method_list(own[0])
            self.fixups[field] = self.pointer_fixup(d, own[0])
            return
        self.rep.add('merged own lists ' + kind, hex(field))
        if kind == 'methods':
            new = self.merge_method_lists(own)
        elif kind == 'protocols':
            new = self.merge_protocol_lists(own)
        else:
            new = self.merge_property_lists(own)
        self.fixups[field] = self.pointer_fixup(d, new)

    def method_entries(self, a):
        ef, cnt = struct.unpack('<II', self.c.read(a, 8))
        es = ef & 0xFFFC
        out = []
        for k in range(cnt):
            e = a + 8 + k * es
            if ef & 0x80000000:
                n, t, i = struct.unpack('<iii', self.c.read(e, 12))
                out.append((self.c.cstring(SELBASE + n), e + 4 + t, e + 8 + i if i else None))
            else:
                ptrs = [self.slid_at(e + 8 * f) for f in range(3)]
                out.append((self.c.cstring(ptrs[0]['target']), ptrs[1]['target'] if ptrs[1] else None,
                            ptrs[2]['target'] if ptrs[2] else None))
        return out

    def merge_method_lists(self, lists):
        entries = []
        for a in lists:
            entries += self.method_entries(a)
        new = self.extra_alloc(8 + 24 * len(entries))
        self.put(new, p32(24) + p32(len(entries)))
        for k, (name, types, imp) in enumerate(entries):
            dst = new + 8 + 24 * k
            self.fixups[dst] = ('rebase', self.tail_string(name) - self.base, 0)
            if types is not None:
                tgt = types if self.im.contains(types) else self.copy_string(types)
                self.fixups[dst + 8] = ('rebase', tgt - self.base, 0)
            if imp is not None and self.im.contains(imp):
                self.fixups[dst + 16] = ('auth_rebase', imp - self.base, 0xC310, 1, 0)
        return new

    def merge_protocol_lists(self, lists):
        refs = []
        for a in lists:
            cnt = struct.unpack('<Q', self.c.read(a, 8))[0]
            refs += [self.slid_at(a + 8 + 8 * k) for k in range(cnt)]
        new = self.extra_alloc(8 + 8 * len(refs))
        self.put(new, p64(len(refs)))
        for k, d in enumerate(refs):
            if d:
                self.fixups[new + 8 + 8 * k] = self.protocol_ref(d)
        return new

    def merge_property_lists(self, lists):
        props = []
        for a in lists:
            es, cnt = struct.unpack('<II', self.c.read(a, 8))
            props += [(self.slid_at(a + 8 + es * k), self.slid_at(a + 16 + es * k)) for k in range(cnt)]
        new = self.extra_alloc(8 + 16 * len(props))
        self.put(new, p32(16) + p32(len(props)))
        for k, pair in enumerate(props):
            for f, d in enumerate(pair):
                if d:
                    t = d['target']
                    tgt = t if self.im.contains(t) else self.copy_string(t)
                    self.fixups[new + 8 + 16 * k + 8 * f] = ('rebase', tgt - self.base, 0)
        return new

    def fix_method_list(self, a):
        done = self.cache_lists
        key = a
        if key in done:
            return
        done.add(key)
        ef, cnt = struct.unpack('<II', self.c.read(a, 8))
        if not ef & 0x80000000:
            self.writes[a] = p32(ef & 0xFFFC)
            self.rep.counts['big method lists'] += 1
            return
        es = ef & 0xFFFC
        self.writes[a] = p32((ef & 0xFFFC) | 0x80000000)
        self.rep.counts['small method lists'] += 1
        for k in range(cnt):
            e = a + 8 + k * es
            n = struct.unpack('<i', self.c.read(e, 4))[0]
            name = self.c.cstring(SELBASE + n)
            slot = self.selref_slot.get(name)
            if slot is None:
                slot = self.new_selref(name)
            self.writes[e] = struct.pack('<i', slot - e)
            self.relative32[e] = (slot, False)

    def new_selref(self, name):
        slot = self.extra_alloc(8)
        self.fixups[slot] = ('rebase', self.tail_string(name) - self.base, 0)
        self.selfix.append(slot)
        self.selref_slot[name] = slot
        self.rep.add('selector without selref', name.decode())
        return slot

    def message_island(self, target):
        try:
            page, add, branch, trap = struct.unpack('<4I', self.c.read(target, 16))
            if (page & 0x9F00001F != 0x90000001 or add & 0xFFC003FF != 0x91000021
                    or branch & 0xFC000000 != 0x14000000 or trap != 0xD4200020):
                return None
            dispatch = branch_target(target + 8, branch)
            first, _, third, _ = struct.unpack('<4I', self.c.read(dispatch, 16))
            if first != 0xF100001F or third != 0xF940000E:
                return None
        except KeyError:
            return None
        name = self.c.cstring(adrp_target(target, page) + ((add >> 10) & 0xFFF))
        return self.selref_slot.get(name) or self.new_selref(name)

    def thread_reads(self):
        """iOS 14 keeps the CPU number in the thread register's low bits. Leaves room for mrs, and, branch back; islands.py sends the reads there."""
        self.islands = {}
        if not self.masks_thread_register:
            return
        text = self.im.section('__TEXT', '__text')
        code = self.c.read(text['addr'], text['size'] & ~3)
        while (self.text_tail_base + len(self.text_tail)) % 4:
            self.text_tail.append(0)
        for i in range(0, len(code), 4):
            word = struct.unpack_from('<I', code, i)[0]
            if word & 0xFFFFFFE0 != 0xD53BD060:
                continue
            at = self.text_tail_base + len(self.text_tail)
            register, pc = word & 31, text['addr'] + i
            self.islands[pc] = at
            self.text_tail += p32(word) + p32(0x927DF000 | register << 5 | register) + p32(branch(at + 8, pc + 4))

    def code(self):
        self.thread_reads()
        c = self.c
        im = self.im
        text = im.section('__TEXT', '__text')
        lo = text['addr']
        code = bytearray(c.read(lo, text['size']))
        self.code_base = lo
        stubs = {}
        n = len(code) // 4

        def word(i):
            return struct.unpack_from('<I', code, i * 4)[0]

        def setw(i, v):
            struct.pack_into('<I', code, i * 4, v)

        for i in range(n):
            ins = word(i)
            pc = lo + i * 4
            if ins & 0x7C000000 == 0x14000000:
                t = branch_target(pc, ins)
                if im.contains(t):
                    continue
                stub = stubs.get(t)
                if stub is None:
                    selector = self.message_island(t)
                    names, addend = (['_objc_msgSend'], 0) if selector else self.branch_names(t)
                    if not names:
                        self.rep.add('branch unresolved', hex(pc))
                        continue
                    slot = self.got_slot(names) if not addend else self.got_slot_addend(names, addend)
                    stub = self.text_tail_base + len(self.text_tail)
                    while stub % 4:
                        self.text_tail.append(0)
                        stub = self.text_tail_base + len(self.text_tail)
                    if selector:
                        self.text_tail += p32(adrp(1, stub, selector)) + p32(ldr64(1, 1, selector & 0xFFF))
                    a = adrp(16, stub + (8 if selector else 0), slot)
                    l = ldr64(16, 16, slot & 0xFFF)
                    self.text_tail += p32(a) + p32(l) + p32(0xD61F0200)
                    stubs[t] = stub
                off = (stub - pc) >> 2
                if not -(1 << 25) <= off < (1 << 25):
                    raise ValueError('stub out of range')
                setw(i, (ins & 0xFC000000) | (off & 0x3FFFFFF))
            elif ins & 0x9F000000 == 0x90000000:
                t = adrp_target(pc, ins)
                if any(lo < t + 0x1000 and t < hi for lo, hi in im.ranges):
                    continue
                # An inline load may take the address of a shared cache GOT slot.
                reg = ins & 31
                if getattr(self, 'engine_images', None) and reg != 31 and i + 1 < n:
                    add = word(i + 1)
                    if (add & 0xFFC003FF) == (0x91000000 | reg << 5 | reg):
                        slot = t + ((add >> 10) & 0xFFF)
                        if slot % 8 == 0 and not c.image_at(slot) and next(c.pointers(slot, slot + 8), None):
                            match = self.pointer_slot_target(slot)
                            if match and not match[1]:
                                local = self.got_slot(match[0])
                                setw(i, adrp(reg, pc, local))
                                setw(i + 1, (add & 0xFFC003FF) | ((local & 0xFFF) << 10))
                                continue
                self.external_adrps.append(i)
        callers = collections.defaultdict(list)
        for k in range(n):
            w = word(k)
            if w & 0xFC000000 == 0x94000000:
                off = w & 0x3FFFFFF
                if off & 0x2000000:
                    off -= 0x4000000
                if 0 <= k + off < n:
                    callers[k + off].append(k)
        self.callers = callers
        self.caller_targets = sorted(callers)
        self.fix_adrps(code, n, word, setw)
        self.code_bytes = code
        self.fix_stub_sections()
        self.rep.counts['stubs'] = len(stubs)

    def fix_stub_sections(self):
        self.stub_patches = []
        for name in ('__auth_stubs', '__stubs'):
            sec = self.im.section('__TEXT', name)
            if not sec:
                continue
            data = self.c.read(sec['addr'], sec['size'])
            step = 16 if name == '__auth_stubs' else 12
            for o in range(0, len(data) - step + 1, step):
                pc = sec['addr'] + o
                a, b = struct.unpack_from('<II', data, o)
                if a & 0x9F000000 != 0x90000000:
                    continue
                page = adrp_target(pc, a)
                if b & 0xFFC00000 == 0x91000000:
                    slot = page + ((b >> 10) & 0xFFF)
                elif b & 0xFFC00000 == 0xF9400000:
                    slot = page + ((b >> 10) & 0xFFF) * 8
                else:
                    continue
                if any(lo <= slot < hi for lo, hi in self.im.ranges):
                    continue
                target = self.pointer_slot_target(slot)
                if not target or target[1]:
                    self.rep.add('stub slot unresolved', hex(pc))
                    continue
                local = self.got_slot(target[0])
                patch = p32(adrp(16, pc, local)) + p32(ldr64(16, 16, local & 0xFFF)) + p32(0xD61F0200)
                if step == 16:
                    patch += p32(0xD503201F)
                self.stub_patches.append((pc, patch))
                self.rep.counts['stub sections rewired'] += 1
        self.fix_objc_stubs()

    def fix_objc_stubs(self):
        sec = self.im.section('__TEXT', '__objc_stubs')
        if not sec:
            return
        data = self.c.read(sec['addr'], sec['size'])
        for o in range(0, len(data) - 31, 32):
            pc = sec['addr'] + o + 8
            a, b = struct.unpack_from('<II', data, o + 8)
            if a & 0x9F000000 != 0x90000000:
                self.rep.add('objc stub shape unknown', hex(pc))
                continue
            page = adrp_target(pc, a)
            if b & 0xFFC00000 == 0x91000000:
                slot = page + ((b >> 10) & 0xFFF)
            elif b & 0xFFC00000 == 0xF9400000:
                slot = page + ((b >> 10) & 0xFFF) * 8
            else:
                self.rep.add('objc stub shape unknown', hex(pc))
                continue
            if any(lo <= slot < hi for lo, hi in self.im.ranges):
                continue
            target = self.pointer_slot_target(slot)
            if not target or target[1]:
                self.rep.add('objc stub slot unresolved', hex(pc))
                continue
            local = self.got_slot(target[0])
            patch = p32(adrp(16, pc, local)) + p32(ldr64(16, 16, local & 0xFFF)) + p32(0xD61F0200) + p32(0xD503201F)
            self.stub_patches.append((pc, patch))
            self.rep.counts['objc stubs rewired'] += 1

    def helper_writes(self, start, n, word, rd):
        for x in range(start, min(n, start + 64)):
            w = word(x)
            if w == 0xD503237F or w == 0xD503233F or saves_link_register(w):
                return False
            if writes_reg(w, rd):
                return True
            if w == 0xD65F03C0 or w & 0xFC000000 == 0x14000000:
                return False
        return False

    def jump_targets(self, j, n, word):
        w = word(j)
        reg = (w >> 5) & 31
        count = table = base = None
        case = reg
        for k in range(j - 1, max(-1, j - 12), -1):
            if word(k) & 0xFFE0FC00 == 0xB8A07800:
                case = (word(k) >> 16) & 31
                break
        # Clang bounds the case index, the register the table load scales, not the branch register.
        for k in range(j - 1, max(-1, j - 12), -1):
            x = word(k)
            bound = x & 0x7FC003FF == 0x7100001F | (case << 5) or x & 0xFF8003FF == 0xF100001F | (reg << 5)
            if bound and count is None:
                count = ((x >> 10) & 0xFFF) + 1
            elif x & 0x9F000000 == 0x10000000 and base is None:
                imm = ((x >> 29) & 3) | (((x >> 5) & 0x7FFFF) << 2)
                if imm & (1 << 20):
                    imm -= 1 << 21
                base = k * 4 + imm
            elif x & 0xFFC00000 == 0x91000000 and table is None:
                r = (x >> 5) & 31
                for m in range(k - 1, max(-1, k - 4), -1):
                    y = word(m)
                    if y & 0x9F00001F == 0x90000000 | r:
                        pc = self.code_base + m * 4
                        table = adrp_target(pc, y) + ((x >> 10) & 0xFFF) - self.code_base
                        break
        if count is None or table is None or base is None or count > 512 or table % 4:
            return []
        out = []
        for e in range(count):
            t = table // 4 + e
            if not 0 <= t < n:
                return []
            v = word(t)
            if v & 0x80000000:
                v -= 1 << 32
            dest = base + v
            if dest % 4 or not 0 <= dest // 4 < n:
                return []
            out.append(dest // 4)
        return out

    def adrp_uses(self, i, n, word, rd=None, depth=0, body=True, copies=0):
        if rd is None:
            rd = word(i) & 31
        uses = []
        work = [i + 1]
        seen = set()
        budget = 6000
        while work and budget > 0:
            j = work.pop()
            while 0 <= j < n and budget > 0:
                if j in seen:
                    break
                seen.add(j)
                budget -= 1
                w = word(j)
                if w & 0xFC000000 == 0x94000000 and depth < 2:
                    off = w & 0x3FFFFFF
                    if off & 0x2000000:
                        off -= 0x4000000
                    callee = j + off
                    if 0 <= callee < n:
                        uses += self.adrp_uses(callee - 1, n, word, rd, depth + 1, False)
                        self.rep.counts['adrp callee scans'] += 1
                        if self.helper_writes(callee, n, word, rd):
                            break
                if w & 0xFFC00000 == 0x91000000 and (w >> 5) & 31 == rd:
                    uses.append((j, 'add', w, depth))
                    self.use_depth[j] = min(self.use_depth.get(j, 9), depth)
                    if w & 31 == rd:
                        break
                    j += 1
                    continue
                if w & 0x3B000000 == 0x39000000 and (w >> 5) & 31 == rd:
                    uses.append((j, 'mem', w, depth))
                    self.use_depth[j] = min(self.use_depth.get(j, 9), depth)
                    if w & 0x00400000 and not w & 0x04000000 and w & 31 == rd:
                        break
                    j += 1
                    continue
                tail = False
                if w & 0xFC000000 == 0x14000000 and 19 <= rd <= 28:
                    toff = w & 0x3FFFFFF
                    if toff & 0x2000000:
                        toff -= 0x4000000
                    tail = abs(toff) >= 8000 or not 0 <= j + toff < n
                # Inside a called function a return comes back to our own call site, which the outer scan continues.
                if (w == 0xD65F03C0 or tail) and body and depth < 3 and (rd >= 19 and rd <= 28 or depth == 0):
                    if tail:
                        self.rep.counts['adrp tail calls treated as return'] += 1
                    import bisect
                    k = bisect.bisect_right(self.caller_targets, i) - 1
                    if k >= 0:
                        start = self.caller_targets[k]
                        if i - start < 64 and all(
                            word(x) not in (0xD65F03C0, 0xD503237F) and not saves_link_register(word(x)) for x in range(start, i)
                        ):
                            for site in self.callers[start][:4096]:
                                uses += self.adrp_uses(site, n, word, rd, depth + 1, True)
                            self.rep.counts['adrp helper returns followed'] += 1
                    break
                if w & 0xFFFFFC1F == 0xD61F0000 and body:
                    cases = self.jump_targets(j, n, word)
                    if cases:
                        work += cases
                        self.rep.counts['adrp jump tables followed'] += 1
                        break
                if w & 0xFFFFFC1F == 0xD65F0000 or w & 0xFFFFFC1F == 0xD61F0000 or w in (0xD65F0BFF, 0xD65F0FFF) or w & 0xFEFFF800 == 0xD61F0800:
                    break
                # A trap ends the path: the next word starts an unrelated slow path.
                if w & 0xFFE0001F == 0xD4200000:
                    break
                if w == 0xD503237F or w == 0xD503233F or saves_link_register(w):
                    break
                if w & 0xFC000000 == 0x14000000:
                    if not body:
                        break
                    off = w & 0x3FFFFFF
                    if off & 0x2000000:
                        off -= 0x4000000
                    if abs(off) < 8000:
                        work.append(j + off)
                        self.rep.counts['adrp scan branches followed'] += 1
                    break
                if w & 0xFFFFFC1F in (0xD63F0000,) or w & 0xFFFFF800 in (0xD63F0800,):
                    if rd < 19 or rd == 30:
                        break
                if w & 0xFFE0FFE0 == 0xAA0003E0 and (w >> 16) & 31 == rd and w & 31 != rd and copies < 2:
                    uses += self.adrp_uses(j, n, word, w & 31, depth, body, copies + 1)
                    self.rep.counts['adrp register copies followed'] += 1
                if writes_reg(w, rd):
                    break
                cond = None
                if w & 0xFF000010 == 0x54000000 or w & 0x7E000000 == 0x34000000:
                    cond = (w >> 5) & 0x7FFFF
                    if cond & 0x40000:
                        cond -= 0x80000
                elif w & 0x7E000000 == 0x36000000:
                    cond = (w >> 5) & 0x3FFF
                    if cond & 0x2000:
                        cond -= 0x4000
                if cond is not None and body and abs(cond) < 8000:
                    work.append(j + cond)
                    self.rep.counts['adrp scan branches followed'] += 1
                j += 1
        lowest = {}
        for j, k, w, d in uses:
            lowest[(j, k, w)] = min(lowest.get((j, k, w), d), d)
        return [use + (d,) for use, d in lowest.items()]

    def classify_target(self, target):
        if self.in_objc_ro(target):
            if self.is_protocol(target):
                return ('proto', self.copy_protocol(target))
            if self.is_cstring(target):
                return ('sel', self.c.cstring(target))
            return None
        tim, names = self.r.names(target)
        if names:
            return ('got', tuple(names), 0)
        near = self.nearest(target)
        if near:
            return ('got', tuple(near[0]), near[1])
        return None

    def fix_adrps(self, code, n, word, setw):
        plan = []
        per_page = collections.defaultdict(dict)
        use_page = {}
        claim_depth = {}
        use_plan = {}
        self.use_depth = {}
        for i in self.external_adrps:
            pc = self.code_base + i * 4
            page = adrp_target(pc, word(i))
            walked = self.adrp_uses(i, n, word)
            own = {(j, k, w): d for j, k, w, d in walked}
            uses = list(own)
            if not uses:
                self.rep.add('adrp without use', hex(pc))
                continue
            if os.environ.get('TSUMUGI_DEBUG_USE'):
                want = {int(x, 16) for x in os.environ['TSUMUGI_DEBUG_USE'].split(',')}
                if any(self.code_base + j * 4 - 0x18b9a0000 in want for j, k, w in uses):
                    print('DEBUG adrp', hex(pc - 0x18b9a0000), [(hex(self.code_base + j * 4 - 0x18b9a0000), k, self.use_depth.get(j)) for j, k, w in uses][:12], len(uses), sorted({k for j, k, w in uses}), [(hex(self.code_base + j * 4 - 0x18b9a0000), k, self.use_depth.get(j)) for j, k, w in uses if k == 'mem'][:6])
            depth_of = lambda u: self.use_depth.get(u[0], 0)
            if len({k for j, k, w in uses}) > 1:
                low = min(depth_of(u) for u in uses)
                keep = {k for j, k, w in uses if self.use_depth.get(j, 0) == low}
                uses = [u for u in uses if u[1] in keep or depth_of(u) == 0]
                if len({k for j, k, w in uses}) > 1:
                    uses = [u for u in uses if depth_of(u) == 0]
                if not uses:
                    self.rep.add('adrp mixed deep uses only', hex(pc))
                    continue
            # A use reached straight-line takes over a claim made through calls,
            # once this ADRP is planned.
            stolen = {j for j, k, w in uses if own[(j, k, w)] == 0 and use_page.get(j, page) != page and claim_depth.get(j, 0) > 0}
            if any(use_page.get(j, page) != page and j not in stolen for j, k, w in uses):
                if any(use_page.get(j, page) != page and j not in stolen and own[(j, k, w)] == 0 for j, k, w in uses):
                    self.rep.add('adrp shared use clash', hex(pc))
                    continue
                uses = [u for u in uses if use_page.get(u[0], page) == page or u[0] in stolen]
                self.rep.counts['adrp deep clashes dropped'] += 1
            if {k for j, k, w in uses} == {'add'}:
                good = []
                for u in uses:
                    target = page + ((u[2] >> 10) & 0xFFF)
                    if target not in per_page[page] and depth_of(u) > 0 and self.classify_target(target) is None:
                        self.rep.counts['adrp deep unresolved dropped'] += 1
                        continue
                    good.append(u)
                uses = good
            if not uses:
                continue
            for j, k, w in uses:
                if j not in use_page:
                    use_page[j] = page
                    claim_depth[j] = own[(j, k, w)]

            def commit(uses):
                for j, k, w in uses:
                    if j in stolen and j in use_plan:
                        owner = plan[use_plan[j]]
                        owner[2][:] = [u for u in owner[2] if u[0] != j]
                    if j in stolen:
                        use_page[j] = page
                        claim_depth[j] = 0
                    if use_page.get(j) == page:
                        use_plan[j] = len(plan)
                plan.append((i, page, uses))
                self.rep.counts['adrp direct uses taken back'] += len(stolen & {j for j, k, w in uses})

            kinds = {k for j, k, w in uses}
            # Memory uses that all load the same slot share one rewired ADRP.
            if kinds == {'mem'} and len({w & 0xFFFFFC00 for j, k, w in uses}) == 1:
                commit(uses)
                continue
            if 'mem' in kinds:
                self.rep.add('adrp mixed uses', hex(pc))
                continue
            ok = True
            for j, kind, w in uses:
                target = page + ((w >> 10) & 0xFFF)
                key = target
                if key not in per_page[page]:
                    cls = self.classify_target(target)
                    if cls is None:
                        self.rep.add('adrp target unresolved', '%s -> %s' % (hex(pc), hex(target)))
                        ok = False
                        break
                    per_page[page][key] = cls
            if ok:
                commit(uses)

        slot_of = {}
        page_base = {}
        selref_of = {}
        sec = self.im.section(None, '__objc_selrefs')
        if sec:
            for a in range(sec['addr'], sec['addr'] + sec['size'], 8):
                raw = struct.unpack('<Q', self.c.read(a, 8))[0]
                t = self.c.decode_raw(a, raw)
                try:
                    selref_of.setdefault(self.c.cstring(t), a)
                except Exception:
                    pass
        for page, targets in list(per_page.items()):
            if targets and all(cls[0] == 'sel' and cls[1] in selref_of for cls in targets.values()):
                refs = {target: selref_of[cls[1]] for target, cls in targets.items()}
                base = min(refs.values()) & ~0xFFF
                if max(refs.values()) - base <= 32760:
                    page_base[page] = base
                    for target, ref in refs.items():
                        slot_of[(page, target)] = ref
                    self.rep.counts['adrp pages using selrefs'] += 1
                    del per_page[page]
        for page, targets in per_page.items():
            need = len(targets) * 8
            cur = self.extra_base + len(self.extra)
            cur = align(cur, 8)
            if (cur & 0xFFF) + need > 32760:
                cur = align(cur, 0x1000)
            start = self.extra_alloc(need)
            assert (start & ~0xFFF) + 32760 >= start + need
            page_base[page] = start & ~0xFFF
            for k, (target, cls) in enumerate(sorted(targets.items())):
                slot = start + 8 * k
                slot_of[(page, target)] = slot
                if cls[0] == 'sel':
                    self.fixups[slot] = ('rebase', self.tail_string(cls[1]) - self.base, 0)
                    self.selfix.append(slot)
                elif cls[0] == 'proto':
                    self.fixups[slot] = ('rebase', cls[1] - self.base, 0)
                else:
                    self.fixups[slot] = ('bind', self.import_ordinal(list(cls[1]), cls[2]), 0)

        for i, page, uses in plan:
            if not uses:
                continue
            pc = self.code_base + i * 4
            rd = word(i) & 31
            if uses[0][1] == 'mem':
                j, kind, w = uses[0]
                size = (w >> 30) & 3
                scale = 1 if w & 0x04000000 else 1 << size
                target = page + ((w >> 10) & 0xFFF) * scale
                cls = self.classify_target(target)
                if (not cls or cls[0] != 'got' or not self.im.contains(target)) and size == 3 and not w & 0x04000000 and (w >> 22) & 3 == 1:
                    g = self.pointer_slot_target(target)
                    if g:
                        key = ('ptrslot', g[0][0], g[1])
                        s = self.cache_got.get(key)
                        if s is None:
                            s = self.extra_alloc(8)
                            self.fixups[s] = ('bind', self.import_ordinal(list(g[0]), g[1]), 0)
                            self.cache_got[key] = s
                        tramp = align(self.text_tail_base + len(self.text_tail), 4)
                        while self.text_tail_base + len(self.text_tail) < tramp:
                            self.text_tail.append(0)
                        self.text_tail += p32(adrp(rd, tramp, s)) + p32(0x91000000 | ((s & 0xFFF) << 10) | (rd << 5) | rd) + p32(branch(tramp + 8, pc + 4))
                        setw(i, branch(pc, tramp))
                        for j, kind, w in uses:
                            setw(j, w & ~(0xFFF << 10))
                        self.rep.counts['adrp pointer slot rewired'] += 1
                        continue
                if not cls or cls[0] != 'got':
                    self.rep.add('adrp mem unresolved', hex(pc))
                    continue
                s = self.got_slot(list(cls[1]))
                tramp = align(self.text_tail_base + len(self.text_tail), 4)
                while self.text_tail_base + len(self.text_tail) < tramp:
                    self.text_tail.append(0)
                self.text_tail += p32(adrp(rd, tramp, s)) + p32(ldr64(rd, rd, s & 0xFFF)) + p32(branch(tramp + 8, pc + 4))
                setw(i, branch(pc, tramp))
                imm = cls[2] // scale if cls[2] % scale == 0 else None
                if imm is None or imm >= 4096:
                    self.rep.add('adrp mem addend', hex(pc))
                    imm = 0
                for j, kind, w in uses:
                    setw(j, (w & ~(0xFFF << 10)) | (imm << 10))
                self.rep.counts['adrp mem trampolined'] += 1
                continue
            base = page_base[page]
            setw(i, adrp(rd, pc, base))
            for j, kind, w in uses:
                target = page + ((w >> 10) & 0xFFF)
                slot = slot_of[(page, target)]
                setw(j, ldr64(w & 31, (w >> 5) & 31, slot - base))
            self.rep.counts['adrp rewired'] += 1
            self.rep.counts['adrp uses rewired'] += len(uses)

    def pointer_slot_target(self, slot):
        m = self.c.mapping(slot)
        if m is None or not m.slide:
            return None
        raw = struct.unpack('<Q', self.c.read(slot, 8))[0]
        t = self.c.decode_raw(slot, raw)
        if not t or self.im.contains(t):
            return None
        tim, names = self.r.names(t)
        if names:
            return tuple(names), 0
        near = self.nearest(t)
        if near:
            return tuple(near[0]), near[1]
        return None

    def nearest(self, target):
        tim = self.c.image_at(target)
        if tim is None:
            return None
        table = self.r.table(tim)
        if not hasattr(tim, '_sorted_exports'):
            tim._sorted_exports = sorted(table)
        import bisect
        k = bisect.bisect_right(tim._sorted_exports, target) - 1
        if k < 0:
            return None
        a = tim._sorted_exports[k]
        if target - a > 0x1000:
            return None
        return table[a], target - a

    def swift_indirect(self):
        # iOS 18 splits shared pointer slots out of the individual images.
        local = {}
        aligned = {'__const', '__constg_swiftt', '__swift5_assocty', '__swift5_fieldmd',
                   '__swift5_builtin', '__swift5_protos', '__swift5_proto', '__swift5_types',
                   '__swift5_capture', '__swift5_mpenum'}
        for section in self.im.segment('__TEXT').sections:
            symbolic = section['sectname'] == '__swift5_typeref'
            if not symbolic and section['sectname'] not in aligned:
                continue
            start, size = section['addr'], section['size']
            if size < 5:
                continue
            data = self.c.read(start, size)
            offset = 0 if symbolic else -start % 4
            while offset + (5 if symbolic else 4) <= size:
                if symbolic and data[offset] != 2:
                    offset += 1
                    continue
                field = start + offset + int(symbolic)
                value = struct.unpack_from('<i', data, field - start)[0]
                offset += 1 if symbolic else 4
                tag = 0 if symbolic else value & 1
                slot = field + value - tag
                if slot % 8 or self.im.contains(slot) or self.c.image_at(slot):
                    continue
                if slot not in local:
                    m = self.c.mapping(slot)
                    if not m or not m.slide:
                        continue
                    pointer = next(self.c.pointers(slot, slot + 8), None)
                    if not pointer or not pointer[2]['target']:
                        continue
                    target = pointer[2]['target']
                    if self.im.contains(target):
                        cell = self.extra_alloc(8)
                        self.fixups[cell] = ('rebase', target - self.base, 0)
                    else:
                        match = self.pointer_slot_target(slot)
                        if not match or match[1] or not match[0][0].startswith(('_$s', '_OBJC_CLASS_$_')):
                            continue
                        cell = self.got_slot(match[0])
                    local[slot] = cell
                distance = local[slot] - field
                if -(1 << 31) <= distance < (1 << 31):
                    self.writes[field] = struct.pack('<i', distance | tag)
                    if symbolic:
                        offset += 4

    def initializers(self):
        """Functions that run when the library loads. Newer libraries list them as distances from their header, which is in another place now."""
        for section in self.im.segment('__TEXT').sections:
            if section['flags'] & 0xFF != 0x16:
                continue
            for at in range(section['addr'], section['addr'] + section['size'], 4):
                self.writes[at] = p32(struct.unpack('<I', self.c.read(at, 4))[0] + self.old_base - self.base)

    def build(self):
        self.writes = {}
        self.unresolved = {}
        self.selfix = []
        self.external_adrps = []
        self.layout()
        self.initializers()
        self.data_pointers()
        self.thread_variables()
        self.objc()
        self.code()
        if getattr(self, 'engine_images', None):
            self.swift_indirect()
        self.rename_classes()
        if self.compact:
            self.unwind_info()
            self.check_method_lists()
        for loc, (d, path, sect) in sorted(self.unresolved.items()):
            self.rep.add('pointer unresolved', '%s %s -> %s %s' % (hex(loc), sect, hex(d['target']), path))
            self.fixups.pop(loc, None)
            self.writes[loc] = p64(0)
        if self.selfix:
            sel_sec = self.extra_alloc(8 * len(self.selfix))
            for k, slot in enumerate(self.selfix):
                self.fixups[sel_sec + 8 * k] = ('rebase', slot - self.base, 0)
            self.selfix_section = (sel_sec, 8 * len(self.selfix))
        else:
            self.selfix_section = None
        return self.emit()

    def segment_bytes(self, lo, hi, keep):
        buf = bytearray(hi - lo)
        for a, b in keep:
            s = max(a, lo)
            e = min(b, hi)
            if s < e:
                buf[s - lo:e - lo] = self.c.read(s, e - s)
        return buf

    def emit(self):
        im = self.im
        text = im.segment('__TEXT')
        segs = []

        # Some iPhones only run the first code segment of a library, so recompiled functions need their room in this one.
        room_base = align(self.text_tail_base + len(self.text_tail), 16)
        text_vm_end = align(room_base + self.code_room, PAGE)
        tbuf = self.segment_bytes(self.base, text_vm_end, [(text.vmaddr, self.text_end)])
        cs = self.code_base - self.base
        tbuf[cs:cs + len(self.code_bytes)] = self.code_bytes
        tt = self.text_tail_base - self.base
        tbuf[tt:tt + len(self.text_tail)] = self.text_tail
        for pc, patch in self.stub_patches + self.disabled:
            tbuf[pc - self.base:pc - self.base + len(patch)] = patch
        for image in getattr(self, 'engine_images', []):
            path = image['path'].encode()
            name = image['name'].encode()
            if len(name) <= len(path):
                for prefix in (b'\0', b'softlink:r:path:'):
                    tbuf = tbuf.replace(prefix + path + b'\0', prefix + name.ljust(len(path) + 1, b'\0'))
        for old, new in self.texts.items():
            if len(old) < len(new):
                raise ValueError('%s is longer than %s' % (new, old))
            tbuf = tbuf.replace(b'\0%s\0' % old.encode(), b'\0%s\0' % new.encode().ljust(len(old), b'\0'))
        tsects = [dict(x) for x in text.sections]
        for x in tsects:
            t = x['flags'] & 0xFF
            if t == 8:
                x['flags'] = (x['flags'] & ~0xFF)
                x['r1'] = x['r2'] = 0
        tsects.append(dict(sectname='__tsumugi_tail', segname='__TEXT', addr=self.text_tail_base,
                           size=len(self.text_tail), align=4, flags=0x80000400, r1=0, r2=0))
        if self.code_room:
            tsects.append(dict(sectname='__tsumugi_fixes', segname='__TEXT', addr=room_base,
                               size=text_vm_end - room_base, align=4, flags=0x80000400, r1=0, r2=0))
        segs.append(dict(name='__TEXT', vmaddr=self.base, vmsize=text_vm_end - self.base, data=tbuf, prot=5, sects=tsects))

        for g in self.groups:
            hi = g['hi']
            if g is self.extra_group:
                hi = max(hi, align(self.extra_base + len(self.extra), PAGE))
            keep = [(s.vmaddr, s.vmaddr + s.vmsize) for s in g['segs']]
            buf = self.segment_bytes(g['lo'], hi, keep)
            sects = []
            for s in g['segs']:
                for x in s.sections:
                    y = dict(x)
                    y['segname'] = g['name']
                    t = y['flags'] & 0xFF
                    if t in (1, 6, 5, 0xC):
                        y['flags'] &= ~0xFF
                        y['r1'] = y['r2'] = 0
                    sects.append(y)
            if g is self.extra_group:
                eo = self.extra_base - g['lo']
                buf[eo:eo + len(self.extra)] = self.extra
                sects.append(dict(sectname='__tsumugi_extra', segname=g['name'], addr=self.extra_base,
                                  size=max(len(self.extra), 8), align=3, flags=0, r1=0, r2=0))
                if self.selfix_section:
                    sects.append(dict(sectname='__tsumugi_selfix', segname=g['name'], addr=self.selfix_section[0],
                                      size=self.selfix_section[1], align=3, flags=0, r1=0, r2=0))
            segs.append(dict(name=g['name'], vmaddr=g['lo'], vmsize=hi - g['lo'], data=buf, prot=3, sects=sects))

        for a, b in self.writes.items():
            for s in segs:
                if s['vmaddr'] <= a < s['vmaddr'] + s['vmsize']:
                    o = a - s['vmaddr']
                    s['data'][o:o + len(b)] = b
                    break
            else:
                raise ValueError('write outside segments %x' % a)

        # dyld scans at the VM offset, so provide an early copy before the sparse data segments.
        info = im.section(None, '__objc_imageinfo')
        if info:
            address = info['addr']
            src = next(s for s in segs if s['vmaddr'] <= address < s['vmaddr'] + s['vmsize'])
            offset = address - src['vmaddr']
            data = bytearray(PAGE)
            data[:8] = src['data'][offset:offset + 8]
            if any(text_vm_end <= s['vmaddr'] < text_vm_end + PAGE for s in segs):
                raise ValueError('no room for the image info segment after __TEXT')
            section = dict(sectname='__objc_imageinfo', segname='__DATA_IMAGEINFO', addr=text_vm_end,
                           size=8, align=2, flags=0, r1=0, r2=0)
            segs.append(dict(name='__DATA_IMAGEINFO', vmaddr=text_vm_end, vmsize=PAGE, data=data, prot=1, sects=[section]))
        segs.sort(key=lambda s: s['vmaddr'])
        names = collections.Counter()
        for s in segs:
            if s['name'] == '__DATA_IMAGEINFO':
                continue
            for x in s['sects']:
                if x['sectname'].startswith('__objc_') and not x['sectname'].startswith('__objc_const') and x['sectname'] not in ('__objc_const', '__objc_data', '__objc_ivar', '__objc_methlist', '__objc_classname', '__objc_methname', '__objc_methtype'):
                    names[x['sectname']] += 1
        dup = [k for k, v in names.items() if v > 1]
        if dup:
            raise ValueError('duplicate objc sections %r' % dup)

        if self.compact:
            self.pack_segments(segs)
        self.encode_chains(segs)

        linkedit_vm = align(max(s['vmaddr'] + s['vmsize'] for s in segs), PAGE)
        fileoff = 0
        for s in segs:
            s['fileoff'] = fileoff
            fileoff += len(s['data'])
        le_off = fileoff
        fixups_blob = self.chained_fixups_blob(segs, linkedit_vm)
        trie = self.export_trie()
        le = bytearray()

        def le_add(b, al=8):
            while len(le) % al:
                le.append(0)
            o = le_off + len(le)
            le.extend(b)
            return o, len(b)

        fx = le_add(fixups_blob)
        ex = le_add(trie)
        strtab = le_add(b'\0\0\0\0')
        while len(le) % PAGE:
            le.append(0)
        segs.append(dict(name='__LINKEDIT', vmaddr=linkedit_vm, vmsize=len(le), data=le, prot=1, sects=[], fileoff=le_off))

        droppable = ['__oslogstring', '__cstring', '__gcc_except_tab', '__ustring', '__const', '__objc_methname',
                     '__objc_classname', '__objc_methtype', '__swift_as_entry', '__swift_as_ret', '__info_plist',
                     '__swift5_reflstr']
        skip = set()
        while True:
            blob, header = self.header_commands(segs, im, fx, ex, strtab, skip)
            if len(header) + len(blob) + 64 <= self.header_room:
                break
            if droppable:
                skip.add(droppable.pop(0))
                self.rep.counts['section headers dropped'] += 1
            elif not self.skip_system_deps:
                self.skip_system_deps = True
                self.rep.counts['always-loaded dependencies left out'] += 1
            else:
                break
        if len(header) + len(blob) + 64 > self.header_room:
            deps = self.dependencies()
            detail = 'segments %s; %d dependencies, %d bytes of names; %d original dependencies' % (
                [(x['name'], len(x['sects'])) for x in segs], len(deps), sum(len(n) for c, n in deps), len(self.im.deps))
            raise ValueError('load commands do not fit: %d > %d (%s)' % (len(header) + len(blob), self.header_room, detail))
        t = segs[0]
        assert t['name'] == '__TEXT'
        t['data'][0:len(header) + len(blob)] = header + blob
        return self.finish_after_header(segs)

    def header_commands(self, segs, im, fx, ex, strtab, skip):
        cmds = []
        for s in segs:
            # Only text headers are dropped: data sections hold fixups.
            kept = [x for x in s['sects'] if s['name'] != '__TEXT' or x['sectname'] not in skip]
            body = struct.pack('<16sQQQQiiII', s['name'].encode(), s['vmaddr'], s['vmsize'], s['fileoff'],
                               len(s['data']), s['prot'], s['prot'], len(kept), 0)
            for x in kept:
                off = 0
                # An empty section still gets its place in the file: code signers reject offset 0.
                inside = s['vmaddr'] <= x['addr'] <= s['vmaddr'] + len(s['data'])
                if (x['flags'] & 0xFF) not in (1, 0x12) and (x['size'] or inside):
                    off = s['fileoff'] + (x['addr'] - s['vmaddr'])
                body += struct.pack('<16s16sQQIIIIIIII', x['sectname'].encode(), x['segname'].encode(), x['addr'],
                                    x['size'], off, x['align'], 0, 0, x['flags'], x['r1'], x['r2'], 0)
            cmds.append(struct.pack('<II', 0x19, 8 + len(body)) + body)

        def dylib_cmd(cmd, name):
            nb = name.encode() + b'\0'
            sz = align(24 + len(nb), 8)
            return struct.pack('<IIIIII', cmd, sz, 24, 2, 0x10000, 0x10000) + nb + b'\0' * (sz - 24 - len(nb))

        cmds.append(dylib_cmd(0xD, self.out_name))
        for cmd, name in self.dependencies():
            cmds.append(dylib_cmd(cmd, name))
        cmds.append(struct.pack('<IIII', 0x80000034, 16, fx[0], fx[1]))
        cmds.append(struct.pack('<IIII', 0x80000033, 16, ex[0], ex[1]))
        cmds.append(struct.pack('<IIIIII', 0x2, 24, strtab[0], 0, strtab[0], 4))
        cmds.append(struct.pack('<II18I', 0xB, 80, *([0] * 18)))
        cmds.append(struct.pack('<II16s', 0x1B, 24, uuid.uuid4().bytes))
        cmds.append(struct.pack('<IIIIII', 0x32, 24, 2, self.minimum, 0x110000, 0))
        blob = b''.join(cmds)
        flags = im.flags & ~(0x80000000 | 0x04000000)
        header = struct.pack('<IiiIIIII', 0xFEEDFACF, 0x0100000C, -0x7FFFFFFE if self.arm64e else 0, 6, len(cmds), len(blob), flags, 0)
        return blob, header

    def finish_after_header(self, segs):
        out = bytearray()
        for s in segs:
            assert len(out) == s['fileoff']
            out += s['data']
        self.rep.counts['imports'] = len(self.import_list)
        self.rep.counts['fixups'] = len(self.fixups)
        return bytes(out)

    def dependencies(self):
        out = []
        for cmd, name in self.im.deps:
            if name in self.deps_map:
                name = self.deps_map[name]
                if name is None:
                    continue
                cmd = 0x8000001F if cmd == 0x8000001F else 0xC
            out.append((cmd, name))
        have = {n for c, n in out}
        for name in self.extra_deps:
            out.append((0xC, name))
        for lib in sorted(self.needed_libs):
            if self.skip_system_deps and lib.startswith('/usr/lib/system/'):
                continue
            if lib not in have and lib != self.out_name and lib not in self.extra_deps:
                out.append((0xC, lib))
                self.rep.add('added dependency', lib)
        self.dependency_ordinals = {}
        for index, (_, name) in enumerate(out):
            self.dependency_ordinals.setdefault(name, index + 1)
        return out

    def rename_classes(self):
        sec = self.im.section('__TEXT', '__objc_classname')
        if not sec or not self.class_renames:
            return
        names = b'\0' + self.c.read(sec['addr'], sec['size'])
        for old, new in self.class_renames.items():
            at = names.find(b'\0' + old.encode() + b'\0')
            if at < 0:
                continue
            if len(new) > len(old):
                raise ValueError('%s is longer than %s' % (new, old))
            self.writes[sec['addr'] + at] = new.encode().ljust(len(old), b'\0')
            self.rep.counts['classes renamed'] += 1

    def unwind_slot(self, slot):
        """A local copy of the pointer slot an unwind table names, keeping its signing."""
        if self.im.contains(slot):
            return slot
        key = ('unwind', slot)
        if key not in self.cache_got:
            d = self.slid_at(slot)
            local = self.extra_alloc(8)
            if self.im.contains(d['target']):
                self.fixups[local] = self.pointer_fixup(d, d['target'])
            else:
                match = self.pointer_slot_target(slot)
                if not match or match[1]:
                    raise ValueError('unwind slot %x has no name' % slot)
                self.fixups[local] = self.bind_fixup(d, self.import_ordinal(match[0]))
            self.cache_got[key] = local
            self.rep.counts['unwind slots copied'] += 1
        return self.cache_got[key]

    def unwind_info(self):
        sec = self.im.section('__TEXT', '__unwind_info')
        if not sec:
            return
        start = sec['addr']
        data = self.c.read(start, sec['size'])
        shift = self.old_base - self.base

        def word(offset):
            return struct.unpack_from('<I', data, offset)[0]

        def move_offset(offset):
            if shift:
                self.writes[start + offset] = p32(word(offset) + shift)

        version, _, _, personalities, personality_count, index, index_count = struct.unpack_from('<7I', data, 0)
        assert version == 1
        for k in range(personality_count):
            field = personalities + 4 * k
            slot = self.unwind_slot(self.old_base + word(field))
            self.writes[start + field] = p32(slot - self.base)
            self.relative32[start + field] = (slot, True)

        for k in range(index_count):
            entry = index + 12 * k
            move_offset(entry)
            page = word(entry + 4)
            if page and word(page) == 2:
                entries, count = struct.unpack_from('<HH', data, page + 4)
                for m in range(count):
                    move_offset(page + entries + 8 * m)

        lsda, end = word(index + 8), word(index + 12 * (index_count - 1) + 8)
        for entry in range(lsda, end, 8):
            move_offset(entry)
            move_offset(entry + 4)
            self.exception_types(self.old_base + word(entry + 4))

    def exception_types(self, table):
        data = self.c.read(table, 16)
        assert data[0] == 0xFF, hex(table)
        encoding = data[1]
        if encoding == 0xFF:
            return
        assert encoding == 0x9B, hex(encoding)
        distance, at = uleb(data, 2)
        types = table + at + distance
        body = self.c.read(table, at + distance)
        site_encoding = body[at]
        length, at = uleb(body, at + 1)
        end = at + length
        actions = set()
        while at < end:
            for _ in range(3):
                if site_encoding == 1:
                    _, at = uleb(body, at)
                else:
                    assert site_encoding == 3
                    at += 4
            action, at = uleb(body, at)
            if action:
                actions.add(action - 1)

        def sleb(offset):
            first = offset
            value, offset = uleb(body, offset)
            bits = 7 * (offset - first)
            return (value - (1 << bits) if value >> (bits - 1) & 1 else value), offset

        filters, seen = set(), set()
        while actions:
            action = actions.pop()
            if action in seen:
                continue
            seen.add(action)
            value, following = sleb(end + action)
            link, _ = sleb(following)
            if value > 0:
                filters.add(value)
            elif value < 0:
                self.rep.add('exception specification', hex(table))
            if link:
                actions.add(following - end + link)
        for value in filters:
            field = types - 4 * value
            offset = struct.unpack('<i', self.c.read(field, 4))[0]
            if offset:
                slot = self.unwind_slot(field + offset)
                self.writes[field] = struct.pack('<i', slot - field)
                self.relative32[field] = (slot, False)
                self.rep.counts['exception types'] += 1

    def check_method_lists(self):
        sec = self.im.section('__TEXT', '__objc_methlist')
        cursor, end = (sec['addr'], sec['addr'] + sec['size']) if sec else (0, 0)
        while cursor + 8 <= end:
            flags, count = struct.unpack('<II', self.c.read(cursor, 8))
            if not flags:
                cursor += 8
                continue
            if cursor not in self.cache_lists:
                self.rep.add('method list not reached', hex(cursor))
                self.fix_method_list(cursor)
            cursor = (cursor + 8 + count * (flags & 0xFFFC) + 7) & ~7

    def moved(self, address):
        for lo, hi, delta in self.moves:
            if lo <= address < hi:
                return address + delta
        for lo, hi, delta in self.moves:
            if address == hi:
                return address + delta
        return address

    def pack_segments(self, segs):
        """Close the shared cache's gaps between segments, so the image reserves only what it uses."""
        cursor = segs[0]['vmaddr']
        for s in segs:
            self.moves.append((s['vmaddr'], s['vmaddr'] + s['vmsize'], cursor - s['vmaddr']))
            cursor = align(cursor + s['vmsize'], PAGE)

        text = segs[0]
        text_end = text['vmaddr'] + text['vmsize']
        for x in text['sects']:
            if not x['flags'] & 0x80000400:
                continue
            offset = x['addr'] - text['vmaddr']
            words = memoryview(text['data'])[offset:offset + (x['size'] & ~3)].cast('I')
            for k, w in enumerate(words):
                if w & 0x9F000000 != 0x90000000:
                    continue
                pc = x['addr'] + 4 * k
                page = adrp_target(pc, w)
                if text['vmaddr'] <= page < text_end:
                    continue
                goal = self.moved(page)
                if goal == page:
                    self.rep.add('page address outside the image', '%s -> %s' % (hex(pc), hex(page)))
                    continue
                words[k] = adrp(w & 31, pc, goal)
                self.rep.counts['page addresses moved'] += 1

        def store(address, value):
            for s in segs:
                if s['vmaddr'] <= address < s['vmaddr'] + s['vmsize']:
                    struct.pack_into('<i', s['data'], address - s['vmaddr'], value)
                    return
            raise ValueError('field outside segments %x' % address)

        for field, (target, from_base) in self.relative32.items():
            store(field, self.moved(target) - (self.base if from_base else self.moved(field)))

        fixups = {}
        for loc, f in self.fixups.items():
            if f[0] in ('rebase', 'auth_rebase'):
                f = (f[0], self.moved(self.base + f[1]) - self.base) + tuple(f[2:])
            fixups[self.moved(loc)] = f
        self.fixups = fixups
        for s, (_, _, delta) in zip(segs, list(self.moves)):
            s['vmaddr'] += delta
            for x in s['sects']:
                x['addr'] += delta

    def encode_chains(self, segs):
        self.seg_starts = {}
        by_seg = collections.defaultdict(list)
        for loc in self.fixups:
            for idx, s in enumerate(segs):
                if s['vmaddr'] <= loc < s['vmaddr'] + s['vmsize']:
                    by_seg[idx].append(loc)
                    break
            else:
                raise ValueError('fixup outside segments %x' % loc)
        for idx, locs in by_seg.items():
            s = segs[idx]
            locs.sort()
            pages = collections.defaultdict(list)
            for loc in locs:
                pages[(loc - s['vmaddr']) // PAGE].append(loc)
            npages = (s['vmsize'] + PAGE - 1) // PAGE
            starts = [0xFFFF] * npages
            for p, pl in pages.items():
                starts[p] = pl[0] - s['vmaddr'] - p * PAGE
                for k, loc in enumerate(pl):
                    nxt = 0
                    if k + 1 < len(pl):
                        delta = pl[k + 1] - loc
                        stride, limit = (8, 2048) if self.arm64e else (4, 4096)
                        if delta % stride or delta // stride >= limit:
                            raise ValueError('chain gap at %x' % loc)
                        nxt = delta // stride
                    v = self.encode(self.fixups[loc], nxt)
                    o = loc - s['vmaddr']
                    s['data'][o:o + 8] = p64(v)
            self.seg_starts[idx] = (s, starts)

    def encode_arm64e(self, f, nxt):
        kind = f[0]
        value = nxt << 51
        if kind == 'rebase':
            assert 0 <= f[1] < (1 << 43)
            return value | f[1] | f[2] << 43
        if kind == 'auth_rebase':
            assert 0 <= f[1] < (1 << 32)
            value |= f[1]
        else:
            assert f[1] < (1 << 24)
            value |= f[1] | 1 << 62
        if kind.startswith('auth'):
            value |= f[2] << 32 | f[3] << 48 | f[4] << 49 | 1 << 63
        return value

    def encode(self, f, nxt):
        if self.arm64e:
            return self.encode_arm64e(f, nxt)
        kind = f[0]
        if kind in ('rebase', 'auth_rebase'):
            target = f[1]
            high8 = f[2] if kind == 'rebase' else 0
            assert 0 <= target < (1 << 36)
            return target | (high8 << 36) | (nxt << 51)
        ordinal = f[1]
        assert ordinal < (1 << 24)
        return ordinal | (nxt << 51) | (1 << 63)

    def is_weak(self, name):
        return not (name in self.exports16 or name in self.own_exports or name in self.shim_exports or name in self.support_exports)

    def library_ordinal(self, name):
        lib = self.own_exports.get(name) or self.shim_exports.get(name) or self.exports16.get(name)
        if lib is None:
            return 0xFE
        ordinal = self.dependency_ordinals.get(lib)
        if ordinal is None or ordinal >= 0xF0:
            self.rep.add('flat import', name)
            return 0xFE
        return ordinal

    def chained_fixups_blob(self, segs, linkedit_vm):
        self.dependencies()
        nseg = len(segs) + 1
        starts_in_image = bytearray(p32(nseg) + b'\0' * 4 * nseg)
        seg_blobs = bytearray()
        base_off = len(starts_in_image)
        for idx, s in enumerate(segs):
            if idx not in self.seg_starts:
                continue
            s_, starts = self.seg_starts[idx]
            while (base_off + len(seg_blobs)) % 8:
                seg_blobs.append(0)
            off = base_off + len(seg_blobs)
            struct.pack_into('<I', starts_in_image, 4 + 4 * idx, off)
            body = struct.pack('<IHHQIH', 22 + 2 * len(starts), PAGE, 12 if self.arm64e else 6, s['vmaddr'] - self.base, 0, len(starts))
            body += b''.join(struct.pack('<H', v) for v in starts)
            seg_blobs += body
        starts_blob = bytes(starts_in_image + seg_blobs)
        names = bytearray()
        imports = bytearray()
        name_off = {}
        for name, addend in self.import_list:
            if name not in name_off:
                name_off[name] = len(names)
                names += name.encode('latin1') + b'\0'
            off = name_off[name]
            if off >= (1 << 23):
                raise ValueError('symbol pool too large')
            weak = 1 if self.is_weak(name) else 0
            ordinal = self.library_ordinal(name) if self.two_level else 0xFE
            imports += p32(ordinal | (weak << 8) | (off << 9)) + struct.pack('<i', addend)
        hdr_size = 28
        starts_off = align(hdr_size, 8)
        imports_off = align(starts_off + len(starts_blob), 4)
        symbols_off = imports_off + len(imports)
        hdr = struct.pack('<IIIIIII', 0, starts_off, imports_off, symbols_off, len(self.import_list), 2, 0)
        blob = bytearray(hdr)
        blob += b'\0' * (starts_off - len(blob))
        blob += starts_blob
        blob += b'\0' * (imports_off - len(blob))
        blob += imports
        blob += names
        return bytes(blob)

    def export_trie(self):
        def place(addr):
            return self.moved(self.old_base + addr) - self.base

        entries = []
        for name, flags, addr, other, imp in self.im.exports():
            if name.decode('latin1') in self.hidden_exports:
                continue
            if flags & 0x8:
                entries.append((name, enc_uleb(flags) + enc_uleb(other) + (imp or b'') + b'\0'))
            else:
                payload = enc_uleb(flags) + enc_uleb(place(addr))
                if flags & 0x10:
                    payload += enc_uleb(place(other))
                entries.append((name, payload))

        # Lets the tweak find one of the library's own functions by name.
        for name, address in self.named_functions.items():
            entries.append((name.encode(), enc_uleb(0) + enc_uleb(self.moved(address) - self.base)))
        return build_trie(entries)


def build_trie(entries):
    root = {}
    for name, payload in entries:
        node = root
        for ch in name:
            node = node.setdefault(ch, {})
        node[None] = payload

    nodes = []

    def compress(node, edge=b''):
        children = []
        for ch, child in node.items():
            if ch is None:
                continue
            label = bytes([ch])
            cur = child
            while None not in cur and len(cur) == 1:
                (k, v), = cur.items()
                label += bytes([k])
                cur = v
            children.append((label, compress(cur)))
        n = dict(payload=node.get(None), children=children, offset=0)
        nodes.append(n)
        return n

    top = compress(root)
    order = []

    def walk(n):
        order.append(n)
        for label, c in n['children']:
            walk(c)

    walk(top)

    def node_bytes(n):
        b = bytearray()
        if n['payload'] is not None:
            b += enc_uleb(len(n['payload'])) + n['payload']
        else:
            b += b'\0'
        b.append(len(n['children']))
        for label, c in n['children']:
            b += label + b'\0' + enc_uleb(c['offset'])
        return b

    changed = True
    while changed:
        changed = False
        off = 0
        for n in order:
            if n['offset'] != off:
                n['offset'] = off
                changed = True
            off += len(node_bytes(n))
    out = bytearray()
    for n in order:
        out += node_bytes(n)
    while len(out) % 8:
        out.append(0)
    return bytes(out)


def adrp(rd, pc, target):
    delta = ((target & ~0xFFF) - (pc & ~0xFFF)) >> 12
    if not -(1 << 20) <= delta < (1 << 20):
        raise ValueError('adrp out of range')
    delta &= 0x1FFFFF
    return 0x90000000 | ((delta & 3) << 29) | ((delta >> 2) << 5) | rd


def ldr64(rt, rn, lo12):
    assert lo12 % 8 == 0
    return 0xF9400000 | ((lo12 // 8) << 10) | (rn << 5) | rt


def branch(pc, target):
    off = (target - pc) >> 2
    assert -(1 << 25) <= off < (1 << 25)
    return 0x14000000 | (off & 0x3FFFFFF)


# arm64 has no pacibsp to open a function that keeps a frame; storing the
# link register to the stack is the mark it leaves instead. On arm64e that
# store always follows pacibsp, so the mark changes nothing there.
def saves_link_register(w):
    if (w >> 5) & 31 != 31:
        return False
    if w & 0x3A000000 == 0x28000000 and not w & 0x00400000:
        return w & 31 == 30 or (w >> 10) & 31 == 30
    if w & 0x3B000000 in (0x39000000, 0x38000000) and not w & 0x00400000:
        return w & 31 == 30
    return False


def writes_reg(w, r):
    if w & 0x1F000000 == 0x10000000 or w & 0x1F000000 == 0x11000000:
        return w & 31 == r
    if w & 0x1F000000 in (0x0A000000, 0x0B000000, 0x12000000, 0x13000000, 0x1A000000, 0x1B000000):
        return w & 31 == r
    if w & 0x3B000000 == 0x39000000 and w & 0x00400000:
        return w & 31 == r
    if w & 0x3B000000 == 0x38000000 and w & 0x00400000:
        return w & 31 == r
    if w & 0x3A000000 == 0x28000000 and w & 0x00400000:
        return w & 31 == r or (w >> 10) & 31 == r
    if w & 0xFC000000 == 0x94000000:
        return r < 19 or r == 30
    return False


def is_terminator(w):
    if w & 0x7C000000 == 0x14000000:
        return True
    if w & 0xFE000000 == 0xD6000000:
        return True
    if w & 0xFF000010 == 0x54000000:
        return True
    if w & 0x7E000000 == 0x34000000 or w & 0x7E000000 == 0x36000000:
        return True
    return False


# What a disabled function does instead. Constructors must hand back the object they were given, so they only return.
# "empty" is for functions that give back a unique_ptr, which the caller makes room for in x8.
DISABLED = {
    'return': struct.pack('<I', 0xD65F03C0),
    'false': struct.pack('<II', 0x52800000, 0xD65F03C0),
    'empty': struct.pack('<II', 0xF900011F, 0xD65F03C0),
}


def function_address(cache, path, image, symbol):
    """Local symbols sit in the cache's separate symbols file, which ipsw reads."""
    library = cache.by_path[image]
    for name, flags, offset, other, imported in library.exports():
        if name.decode('latin1') == symbol:
            return library.addr + offset
    out = subprocess.run(['ipsw', 'dyld', 'symaddr', path, symbol, '--image', image], capture_output=True, text=True).stdout
    match = re.search(r'(0x[0-9a-f]+):[^\n]*__TEXT\.__text', out)
    if not match:
        raise ValueError('no function %s in %s' % (symbol, image))
    return int(match[1], 16)


def hide_swift(data):
    """Compact mode moves the data segments, but Swift's records in __TEXT keep their old distances to them.
    The Swift runtime reads the records of every loaded library, so it must not find these."""
    data = bytearray(data)
    at, hidden = 32, []
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        command, size = struct.unpack_from('<II', data, at)
        if command == 0x19:
            for section in range(at + 72, at + size, 80):
                name = bytes(data[section:section + 16]).rstrip(b'\0')
                if name.startswith(b'__swift5_'):
                    hidden.append(name.decode())
                    data[section:section + 16] = name.replace(b'__swift5_', b'__hidden_').ljust(16, b'\0')
        at += size
    return bytes(data), hidden


def main():
    global SELBASE
    cfg = load(*sys.argv[1:4])
    c = Cache(cfg['cache'])
    lo = c.by_path['/usr/lib/libobjc.A.dylib']
    opt = lo.section(None, '__objc_opt_ro')
    rel = struct.unpack('<q', c.read(opt['addr'] + 0x28, 8))[0]
    SELBASE = opt['addr'] + rel
    exports16 = json.load(open(cfg['exports']))
    banned = {
        '/System/Library/Frameworks/SwiftUI.framework/SwiftUI',
        '/System/Library/PrivateFrameworks/AttributeGraph.framework/AttributeGraph',
        '/System/Library/PrivateFrameworks/RenderBox.framework/RenderBox',
    }
    banned |= set(cfg.get('banned', []))
    banned |= {job['path'] for job in cfg['images']}
    moved = cfg.get('moved_exports', {})
    exports16 = {k: moved.get(v, v) for k, v in exports16.items()}
    exports16 = {k: v for k, v in exports16.items() if v not in banned}
    shims = {}
    for line in open(cfg['shim_exports']) if cfg.get('shim_exports') else []:
        name, lib = line.rstrip('\n').split('\t')
        if name not in exports16:
            shims[name] = '@rpath/Tsumugi/' + lib
    support = set(cfg.get('support_exports', []))
    own = {}
    for lib, install in cfg.get('extra_exports', {}).items():
        out = subprocess.run(['xcrun', 'dyld_info', '-exports', lib], capture_output=True, text=True).stdout.splitlines()[2:]
        for line in out:
            parts = line.split()
            if len(parts) >= 2:
                own.setdefault(parts[1], install)
    for job in cfg['images']:
        for name, flags, addr, other, imp in c.by_path[job['path']].exports():
            own.setdefault(name.decode('latin1'), job['name'])
    for job in cfg['images']:
        rep = Report()
        b = Builder(c, job['path'], job['name'], cfg['deps_map'], cfg['extra_deps'], exports16, rep)
        if any(item['path'].endswith('/SwiftUICore.framework/SwiftUICore') for item in cfg['images']):
            b.engine_images = cfg['images']
        b.own_exports = {k: v for k, v in own.items() if v != job['name']}
        b.shim_exports = shims
        b.support_exports = support
        b.arm64e = cfg.get('arm64e', False)
        b.two_level = cfg.get('two_level', False)
        b.compact = cfg.get('compact', False)
        b.masks_thread_register = cfg.get('masks_thread_register', False)
        b.minimum = int(cfg['minimum']) << 16
        b.class_renames = cfg.get('class_renames', {})
        b.import_renames = cfg.get('import_renames', {})
        b.texts = cfg.get('texts', {})
        b.hidden_exports = set(cfg.get('hidden_exports', []))
        b.disabled = [(function_address(c, cfg['cache'], job['path'], symbol), DISABLED[result]) for symbol, result in job.get('disabled_functions', {}).items()]
        b.code_room = job.get('code_room', 0)
        b.named_functions = {name: function_address(c, cfg['cache'], job['path'], symbol) for name, symbol in job.get('named_functions', {}).items()}
        data = b.build()
        if b.compact:
            data, hidden = hide_swift(data)
            rep.counts['Swift sections hidden'] = len(hidden)
        open(job['out'], 'wb').write(data)
        json.dump(b.islands, open(job['out'] + '.islands.json', 'w'))
        print('==', job['path'].split('/')[-1], '->', job['out'], '%.1f MB' % (len(data) / 1e6))
        for k, v in sorted(rep.counts.items()):
            print('  %-40s %d' % (k, v))
            for note in rep.notes.get(k, [])[:6]:
                print('      ', note)
        missing = sorted({n for n, a in b.import_list if b.is_weak(n)})
        open(job['out'] + '.missing.txt', 'w').write('\n'.join(missing))
        if b.selfix:
            print('  selfix slots', len(b.selfix))


if __name__ == '__main__':
    main()
