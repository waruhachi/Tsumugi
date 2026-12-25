"""Lists what can point from one segment to another in converted images: text sections, unwind personalities, exception tables."""
import struct, subprocess, sys


def parse(path):
    d = open(path, 'rb').read()
    segs, off = [], 32
    for _ in range(struct.unpack_from('<I', d, 16)[0]):
        cmd, size = struct.unpack_from('<II', d, off)
        if cmd == 0x19:
            name, va, vs, fo, fs, _, _, ns, _ = struct.unpack_from('<16sQQQQiiII', d, off + 8)
            s = dict(name=name.strip(b'\0').decode(), va=va, vs=vs, fo=fo, sects={})
            for k in range(ns):
                sn, sg, a, z, o = struct.unpack_from('<16s16sQQI', d, off + 72 + 80 * k)
                s['sects'][sn.strip(b'\0').decode()] = (a, z, o)
            segs.append(s)
        off += size
    return d, segs


if __name__ == '__main__':
    for path in sys.argv[1:]:
        d, segs = parse(path)
        text = segs[0]
        print('==', path.split('/')[-1], 'span %.0f MB' % ((segs[-1]['va'] + segs[-1]['vs'] - text['va']) / 1e6))
        print('  ', ' '.join('%s:%x' % (k, v[1]) for k, v in text['sects'].items()))
        for s in segs[1:]:
            print('  ', s['name'], ' '.join(s['sects']))
        if '__unwind_info' in text['sects']:
            o = text['sects']['__unwind_info'][2]
            v, ce, cc, pe, pc = struct.unpack_from('<5I', d, o)
            for k in range(pc):
                a = text['va'] + struct.unpack_from('<I', d, o + pe + 4 * k)[0]
                print('   personality', hex(a), [s['name'] + ',' + n for s in segs for n, x in s['sects'].items() if x[0] <= a < x[0] + x[1]])
