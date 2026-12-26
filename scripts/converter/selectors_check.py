"""usage: selectors_check.py JOB   compares each converted image's selector references with the originals"""
import json, struct, subprocess, sys
from cache import Cache
from job import load

job = load(sys.argv[1])
cache = Cache(job['cache'])
for item in job['images']:
    im = cache.by_path[item['path']]
    im.parse()
    s = im.section(None, '__objc_selrefs')
    if not s:
        continue
    want = [cache.cstring(d['target']) for loc, raw, d in cache.pointers(s['addr'], s['addr'] + s['size'])]

    data = open(item['out'], 'rb').read()
    segments, at, base = [], 32, None
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        cmd, size = struct.unpack_from('<II', data, at)
        if cmd == 0x19:
            addr, vsize, off, fsize = struct.unpack_from('<QQQQ', data, at + 24)
            segments.append((addr, off, fsize))
            if data[at + 8:at + 24].rstrip(b'\0') == b'__TEXT':
                base = addr
        at += size

    def text(addr):
        for start, off, size in segments:
            if start <= addr < start + size:
                p = off + addr - start
                return data[p:data.index(b'\0', p)]

    out = subprocess.run(['xcrun', 'dyld_info', '-fixups', item['out']], capture_output=True, text=True).stdout
    got = [l.split() for l in out.splitlines() if '__objc_selrefs' in l]
    have = [text(int(next(w for w in l[3:] if w.startswith('0x')), 16)) if any(w.startswith('0x') for w in l[3:]) else None for l in got]
    bad = [(l[2], a, b) for l, a, b in zip(got, want, have) if a != b]
    print(im.path.split('/')[-1], len(want), len(have), 'wrong', len(bad), bad[:5], got[0] if got else '')
