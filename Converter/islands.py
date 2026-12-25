"""usage: islands.py LIBRARY...   sends every read of the thread register to its island; run after thread_slots.py"""
import json, os, struct, sys
for path in sys.argv[1:]:
    if not os.path.exists(path + '.islands.json'):
        continue
    data, at, segments = bytearray(open(path, 'rb').read()), 32, []
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        command, size = struct.unpack_from('<II', data, at)
        if command == 0x19:
            segments.append(struct.unpack_from('<QQQQ', data, at + 24))
        at += size
    def offset(a):
        return next(o + a - v for v, z, o, f in segments if v <= a < v + f)
    done = 0
    for pc, island in json.load(open(path + '.islands.json')).items():
        pc = int(pc)
        o = offset(pc)
        assert struct.unpack_from('<I', data, o)[0] & 0xFFFFFFE0 == 0xD53BD060
        assert struct.unpack_from('<I', data, offset(island))[0] == struct.unpack_from('<I', data, o)[0]
        struct.pack_into('<I', data, o, 0x14000000 | ((island - pc) >> 2) & 0x3FFFFFF)
        done += 1
    open(path, 'wb').write(data)
    print(path, done)
