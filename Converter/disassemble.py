"""usage: disassemble.py CACHE IMAGE SYMBOL [COUNT]   disassembles an exported function from a shared cache"""
import subprocess, sys, os, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cache import Cache
from resolve import Resolver, branch_target, adrp_target
import struct
c = Cache(sys.argv[1]); im = next(i for i in c.images if i.path.endswith('/' + sys.argv[2])); im.parse()
r = Resolver(c); addr = next(im.addr + a for n, f, a, o, x in im.exports() if n.decode() == sys.argv[3])
n = int(sys.argv[4]) if len(sys.argv) > 4 else 60
code = c.read(addr, 4 * n)
with tempfile.TemporaryDirectory() as d:
    open(d + '/a.s', 'w').write('\n'.join('.long %d' % w for w in struct.unpack('<%dI' % n, code)))
    subprocess.run(['xcrun', 'clang', '-target', 'arm64e-apple-ios16', '-c', d + '/a.s', '-o', d + '/a.o'], check=True)
    lines = subprocess.run(['xcrun', 'objdump', '-d', '--no-show-raw-insn', d + '/a.o'], capture_output=True, text=True).stdout.splitlines()[-n:]
words = struct.unpack('<%dI' % n, code); page = None
for k, l in enumerate(lines):
    w = words[k]; pc = addr + 4 * k; note = ''
    if w & 0x7C000000 == 0x14000000:
        t = branch_target(pc, w); note = hex(t)
        for _ in range(3):
            names = r.names(t)[1]
            if names: note = names[0]; break
            t = r.island_target(t)
            if t is None: break
    elif w & 0x9F000000 == 0x90000000: page = adrp_target(pc, w)
    elif w & 0xFFC00000 == 0x91000000 and page:
        t = page + ((w >> 10) & 0xFFF)
        try:
            s = c.cstring(t); note = repr(s[:80]) if s and all(32 <= x < 127 for x in s[:20]) else hex(t)
        except Exception: pass
    print(hex(pc), l.split('\t', 1)[-1].replace('\t', ' '), ';', note)
