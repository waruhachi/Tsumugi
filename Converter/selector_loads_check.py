"""usage: selector_loads_check.py JOB   compares the method names that code loads directly with the originals"""
import array, json, struct, sys
from cache import Cache
from job import load

job = load(sys.argv[1])
cache = Cache(job['cache'])
objc = cache.by_path['/usr/lib/libobjc.A.dylib']
objc.parse()
ro = objc.segment('__OBJC_RO')
names = (ro.vmaddr, ro.vmaddr + ro.vmsize)


def pairs(code, start):
    w = array.array('I', code[:len(code) & ~3])
    for i, v in enumerate(w):
        if v & 0x9F000000 != 0x90000000:
            continue
        imm = ((v >> 5 & 0x7FFFF) << 2 | v >> 29 & 3)
        imm -= (imm >> 20) << 21
        page = ((start + 4 * i) & ~0xFFF) + (imm << 12)
        r = v & 31
        for k in range(i + 1, min(i + 40, len(w))):
            u = w[k]
            if (u & 0xFFC00000) == 0x91000000 and (u >> 5 & 31) == r:
                yield k, 'add', page + (u >> 10 & 0xFFF)
            elif (u & 0xFFC00000) == 0xF9400000 and (u >> 5 & 31) == r:
                yield k, 'ldr', page + (u >> 10 & 0xFFF) * 8
            if (u & 31) == r and (u & 0x9F000000) == 0x90000000 or u in (0xD65F03C0, 0xD65F0FFF):
                break


for item in job['images']:
    im = cache.by_path[item['path']]
    im.parse()
    data = open(item['out'], 'rb').read()
    sections, segments, at = {}, [], 32
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        cmd, size = struct.unpack_from('<II', data, at)
        if cmd == 0x19:
            segments.append(struct.unpack_from('<QQQQ', data, at + 24))
            for k in range(struct.unpack_from('<I', data, at + 64)[0]):
                p = at + 72 + 80 * k
                sections[data[p:p + 16].rstrip(b'\0').decode()] = struct.unpack_from('<QQI', data, p + 32)
        at += size

    def raw(addr, n):
        for start, _, off, fsize in segments:
            if start <= addr < start + fsize:
                return data[off + addr - start:off + addr - start + n]
        return b''

    refs = im.section(None, '__objc_selrefs')
    if not refs or '__objc_selrefs' not in sections:
        continue
    original = [cache.cstring(d['target']) for _, _, d in cache.pointers(refs['addr'], refs['addr'] + refs['size'])]
    text = im.section('__TEXT', '__text')
    addr, size, off = sections['__text']
    old = {}
    for k, op, t in pairs(cache.read(text['addr'], text['size']), text['addr']):
        if op == 'add' and names[0] <= t < names[1]:
            old.setdefault(k, set()).add(cache.cstring(t))
        elif op == 'ldr' and refs['addr'] <= t < refs['addr'] + refs['size']:
            old.setdefault(k, set()).add(original[(t - refs['addr']) // 8])
    new = {}
    start, length, _ = sections['__objc_selrefs']
    for k, op, t in pairs(data[off:off + size], addr):
        if op == 'ldr' and start <= t < start + length:
            new.setdefault(k, set()).add(original[(t - start) // 8])
        elif op == 'add' and k in old:
            new.setdefault(k, set()).add(raw(t, 200).split(b'\0')[0])
    bad = [(hex(text['addr'] + 4 * k), v, new.get(k)) for k, v in old.items() if new.get(k) != v]
    print(im.path.split('/')[-1], 'loads', len(old), 'wrong', len(bad), 'in new', len(new))
    for b in bad[:12]:
        print('   ', *b)
