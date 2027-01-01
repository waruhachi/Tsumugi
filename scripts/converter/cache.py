import bisect
import mmap
import os
import struct


def u32(b, o):
    return struct.unpack_from('<I', b, o)[0]


def u64(b, o):
    return struct.unpack_from('<Q', b, o)[0]


def uleb(b, o):
    r = 0
    s = 0
    while True:
        c = b[o]
        o += 1
        r |= (c & 0x7F) << s
        s += 7
        if c < 0x80:
            return r, o


class Mapping:
    def __init__(self, addr, size, fileoff, mm, slide):
        self.addr = addr
        self.size = size
        self.fileoff = fileoff
        self.mm = mm
        self.slide = slide


class Segment:
    def __init__(self, name, vmaddr, vmsize, fileoff, filesize, prot, sections):
        self.name = name
        self.vmaddr = vmaddr
        self.vmsize = vmsize
        self.fileoff = fileoff
        self.filesize = filesize
        self.prot = prot
        self.sections = sections


class Image:
    def __init__(self, cache, path, addr):
        self.cache = cache
        self.path = path
        self.addr = addr
        self._parsed = False
        self._exports = None

    def parse(self):
        if self._parsed:
            return
        self._parsed = True
        c = self.cache
        hdr = c.read(self.addr, 32)
        self.cputype, self.cpusubtype, self.filetype, ncmds, sizeofcmds, self.flags = struct.unpack_from('<iiIIII', hdr, 4)
        lc = c.read(self.addr + 32, sizeofcmds)
        self.sizeofcmds = sizeofcmds
        self.loadcmds = []
        self.segments = []
        self.exports_trie = None
        self.symtab = None
        self.dysymtab = None
        self.deps = []
        self.install_name = None
        o = 0
        for _ in range(ncmds):
            cmd, sz = struct.unpack_from('<II', lc, o)
            body = lc[o:o + sz]
            self.loadcmds.append((cmd, body))
            if cmd == 0x19:
                name = body[8:24].rstrip(b'\0').decode()
                vmaddr, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', body, 24)
                maxprot, initprot, nsects, flags = struct.unpack_from('<iiII', body, 56)
                secs = []
                for j in range(nsects):
                    so = 72 + j * 80
                    sn = body[so:so + 16].rstrip(b'\0').decode()
                    sg = body[so + 16:so + 32].rstrip(b'\0').decode()
                    a, s = struct.unpack_from('<QQ', body, so + 32)
                    off, align, reloff, nreloc, sflags, r1, r2, r3 = struct.unpack_from('<IIIIIIII', body, so + 48)
                    secs.append(dict(sectname=sn, segname=sg, addr=a, size=s, align=align, flags=sflags, r1=r1, r2=r2))
                self.segments.append(Segment(name, vmaddr, vmsize, fileoff, filesize, initprot, secs))
            elif cmd == 0x80000033:
                self.exports_trie = struct.unpack_from('<II', body, 8)
            elif cmd in (0x22, 0x80000022):
                eo, es = struct.unpack_from('<II', body, 40)
                if es:
                    self.exports_trie = (eo, es)
            elif cmd == 0x2:
                self.symtab = struct.unpack_from('<IIII', body, 8)
            elif cmd == 0xB:
                self.dysymtab = struct.unpack_from('<18I', body, 8)
            elif cmd in (0xC, 0x80000018, 0x1F, 0x80000023, 0x8000001F):
                no = u32(body, 8)
                self.deps.append((cmd, body[no:].split(b'\0')[0].decode()))
            elif cmd == 0xD:
                no = u32(body, 8)
                self.install_name = body[no:].split(b'\0')[0].decode()
            o += sz
        self.ranges = [(s.vmaddr, s.vmaddr + s.vmsize) for s in self.segments if s.name != '__LINKEDIT']

    def segment(self, name):
        self.parse()
        for s in self.segments:
            if s.name == name:
                return s
        return None

    def section(self, segname, sectname):
        self.parse()
        for s in self.segments:
            for x in s.sections:
                if x['sectname'] == sectname and (segname is None or x['segname'] == segname):
                    return x
        return None

    def sections(self):
        self.parse()
        for s in self.segments:
            for x in s.sections:
                yield x

    def linkedit(self, off, size):
        le = self.segment('__LINKEDIT')
        return self.cache.read(le.vmaddr + (off - le.fileoff), size)

    def contains(self, a):
        self.parse()
        return any(lo <= a < hi for lo, hi in self.ranges)

    def exports(self):
        if self._exports is not None:
            return self._exports
        self.parse()
        out = []
        if self.exports_trie and self.exports_trie[1]:
            trie = self.linkedit(*self.exports_trie)
            stack = [(0, b'')]
            while stack:
                node, prefix = stack.pop()
                size, o = uleb(trie, node)
                if size:
                    flags, p = uleb(trie, o)
                    if flags & 0x8:
                        ordinal, p = uleb(trie, p)
                        imp = trie[p:trie.index(b'\0', p)]
                        out.append((prefix, flags, None, ordinal, imp))
                    else:
                        addr, p = uleb(trie, p)
                        other = None
                        if flags & 0x10:
                            other, p = uleb(trie, p)
                        out.append((prefix, flags, addr, other, None))
                o2 = o + size
                n = trie[o2]
                o2 += 1
                for _ in range(n):
                    e = trie.index(b'\0', o2)
                    edge = trie[o2:e]
                    child, o2 = uleb(trie, e + 1)
                    stack.append((child, prefix + edge))
        self._exports = out
        return out


class Cache:
    def __init__(self, path):
        self.path = path
        self.files = []
        self.mappings = []
        self._open(path, main=True)
        h = self.main
        header = struct.unpack_from('<I', h, 0x10)[0]
        sub_off, sub_count = struct.unpack_from('<II', h, 0x188) if header > 0x188 else (0, 0)
        for i in range(sub_count):
            # iOS 15's entries have no name. Its files are numbered.
            if header <= 0x1C8:
                self._open(f'{path}.{i + 1}')
                continue
            e = sub_off + i * 56
            ext = h[e + 24:e + 56].split(b'\0')[0].decode()
            self._open(path + ext)
        if os.path.exists(path + '.symbols'):
            self.symbols_path = path + '.symbols'
        self.mappings.sort(key=lambda m: m.addr)
        self._starts = [m.addr for m in self.mappings]
        self.images_start = self._starts[0]
        io, ic = struct.unpack_from('<II', h, 0x1C0 if header > 0x1C0 else 0x18)
        self.images = []
        for i in range(ic):
            addr, mtime, inode, pathoff, pad = struct.unpack_from('<QQQII', h, io + i * 32)
            p = h[pathoff:h.find(b'\0', pathoff)].decode()
            self.images.append(Image(self, p, addr))
        self.by_path = {i.path: i for i in self.images}
        self._image_index = None

    def private_names(self, image):
        """(name, address) of what the cache's separate symbols file names in this library"""
        with open(self.symbols_path, 'rb') as opened:
            data = mmap.mmap(opened.fileno(), 0, access=mmap.ACCESS_READ)
        start = u64(data, 0x48)
        table, _, strings, _, libraries, count = struct.unpack_from('<6I', data, start)

        for index in range(count):
            place, first, number = struct.unpack_from('<QII', data, start + libraries + 16 * index)
            if place != image.addr - self.images_start:
                continue
            for at in range(first, first + number):
                name, _, _, _, address = struct.unpack_from('<IBBHQ', data, start + table + 16 * at)
                name += start + strings
                yield data[name:data.find(b'\0', name)].decode('latin1'), address

    def _open(self, path, main=False):
        fd = open(path, 'rb')
        mm = mmap.mmap(fd.fileno(), 0, access=mmap.ACCESS_READ)
        self.files.append((fd, mm))
        if main:
            self.main = mm
        mo, mc = struct.unpack_from('<II', mm, 0x10)
        wso, wsc = struct.unpack_from('<II', mm, 0x138)
        if wsc:
            for i in range(wsc):
                a, s, fo, sio, sis, maxp, initp = struct.unpack_from('<QQQQQII', mm, wso + i * 56)
                slide = mm[sio:sio + sis] if sis else None
                self.mappings.append(Mapping(a, s, fo, mm, slide))
        else:
            for i in range(mc):
                a, s, fo, maxp, initp = struct.unpack_from('<QQQII', mm, mo + i * 32)
                self.mappings.append(Mapping(a, s, fo, mm, None))

    def mapping(self, addr):
        i = bisect.bisect_right(self._starts, addr) - 1
        if i >= 0:
            m = self.mappings[i]
            if m.addr <= addr < m.addr + m.size:
                return m
        return None

    def read(self, addr, n):
        out = b''
        while n:
            m = self.mapping(addr)
            if m is None:
                raise KeyError(hex(addr))
            o = addr - m.addr
            k = min(n, m.size - o)
            out += m.mm[m.fileoff + o:m.fileoff + o + k]
            addr += k
            n -= k
        return out

    def readable(self, addr):
        return self.mapping(addr) is not None

    def cstring(self, addr):
        m = self.mapping(addr)
        o = m.fileoff + addr - m.addr
        e = m.mm.find(b'\0', o)
        return bytes(m.mm[o:e])

    def image_index(self):
        if self._image_index is None:
            rs = []
            for im in self.images:
                im.parse()
                for lo, hi in im.ranges:
                    rs.append((lo, hi, im))
            rs.sort(key=lambda r: r[0])
            self._image_index = (rs, [r[0] for r in rs])
        return self._image_index

    def image_at(self, addr):
        rs, starts = self.image_index()
        i = bisect.bisect_right(starts, addr) - 1
        if i >= 0:
            lo, hi, im = rs[i]
            if lo <= addr < hi:
                return im
        return None

    def decode_raw(self, addr, raw):
        m = self.mapping(addr)
        if m is not None and m.slide and u32(m.slide, 0) == 2:
            delta_mask, value_add = struct.unpack_from('<QQ', m.slide, 24)
            value = raw & ~delta_mask
            return (value + value_add if value else 0) & 0xFFFFFFFFFFFFFF
        if m is not None and m.slide and u32(m.slide, 0) == 5:
            return (raw & 0x3FFFFFFFF) + u64(m.slide, 16)
        if raw & (1 << 63):
            return (raw & 0xFFFFFFFF) + struct.unpack_from('<Q', m.slide, 16)[0]
        return raw & 0x7FFFFFFFFFF

    def pointers_v2(self, m, lo, hi):
        si = m.slide
        page_size, starts_off, starts_count, extras_off, extras_count, delta_mask, value_add = struct.unpack_from('<IIIIIQQ', si, 4)
        shift = (delta_mask & -delta_mask).bit_length() - 1 - 2
        first = max(0, (lo - m.addr) // page_size)
        last = min(starts_count, (hi - m.addr + page_size - 1) // page_size)
        for p in range(first, last):
            start = struct.unpack_from('<H', si, starts_off + p * 2)[0]
            if start == 0x4000:
                continue
            if start & 0x8000:
                raise ValueError('slide info v2 page extras are not handled')
            loc = m.addr + p * page_size + (start & 0x3FFF) * 4
            while True:
                fo = m.fileoff + (loc - m.addr)
                raw = struct.unpack_from('<Q', m.mm, fo)[0]
                delta = (raw & delta_mask) >> shift
                value = raw & ~delta_mask
                if value:
                    value += value_add
                if lo <= loc < hi and value:
                    yield loc, raw, dict(auth=False, target=value & 0xFFFFFFFFFFFFFF, high8=value >> 56)
                if not delta:
                    break
                loc += delta

    def pointers(self, lo, hi):
        """Yield (location, raw value, decoded) for every slid pointer in [lo, hi)."""
        for m in self.mappings:
            if not m.slide or m.addr >= hi or m.addr + m.size <= lo:
                continue
            si = m.slide
            ver = u32(si, 0)
            if ver == 2:
                yield from self.pointers_v2(m, lo, hi)
                continue
            if ver not in (3, 5):
                raise ValueError('slide info version %d' % ver)
            page_size, count = struct.unpack_from('<II', si, 4)
            auth_add = u64(si, 16)
            first = max(0, (lo - m.addr) // page_size)
            last = min(count, (hi - m.addr + page_size - 1) // page_size)
            for p in range(first, last):
                start = struct.unpack_from('<H', si, 24 + p * 2)[0]
                if start == 0xFFFF:
                    continue
                loc = m.addr + p * page_size + start
                while True:
                    fo = m.fileoff + (loc - m.addr)
                    raw = struct.unpack_from('<Q', m.mm, fo)[0]
                    if lo <= loc < hi and ver == 5:
                        # iOS 18 arm64e: a 34-bit offset from the cache base; auth names only the A keys.
                        target = (raw & 0x3FFFFFFFF) + auth_add
                        if raw & (1 << 63):
                            d = dict(auth=True, target=target, div=(raw >> 34) & 0xFFFF,
                                     addr_div=(raw >> 50) & 1, key=2 if (raw >> 51) & 1 else 0)
                        else:
                            d = dict(auth=False, target=target, high8=(raw >> 34) & 0xFF)
                        yield loc, raw, d
                    elif lo <= loc < hi:
                        if raw & (1 << 63):
                            d = dict(auth=True, target=(raw & 0xFFFFFFFF) + auth_add, div=(raw >> 32) & 0xFFFF,
                                     addr_div=(raw >> 48) & 1, key=(raw >> 49) & 3)
                        else:
                            v = raw & 0x7FFFFFFFFFF
                            top = (raw >> 43) & 0xFF
                            d = dict(auth=False, target=v, high8=top)
                        yield loc, raw, d
                    delta = (raw >> (52 if ver == 5 else 51)) & 0x7FF
                    if not delta:
                        break
                    loc += delta * 8
