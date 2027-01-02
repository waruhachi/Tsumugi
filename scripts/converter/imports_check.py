"""usage: imports_check.py SYSTEM ARCH CACHE...   lists every symbol the converted libraries need that a given iOS doesn't have

SYSTEM is the library set, 14 or 16. Symbols that may be missing are listed too, marked weak."""
import os, re, subprocess, sys
from cache import Cache

system, arch, caches = sys.argv[1], sys.argv[2], sys.argv[3:]
folder = f'build/universal/{system}'
needed, own = {}, set()
for name in sorted(os.listdir(folder)):
    own.update(re.findall(r'0x[0-9A-F]+\s+(\S+)', subprocess.run(['xcrun', 'dyld_info', '-arch', arch, '-exports', f'{folder}/{name}'], capture_output=True, text=True).stdout))
    listing = subprocess.run(['xcrun', 'dyld_info', '-arch', arch, '-imports', f'{folder}/{name}'], capture_output=True, text=True).stdout
    for symbol, weak, library in re.findall(r'0x[0-9A-F]+\s+(\S+)\s+(\[weak-import\]\s+)?\(from ([^)]+)\)', listing):
        symbol = re.sub(r'\+0x[0-9a-fA-F]+$', '', symbol)
        if not library.startswith('Tsumugi'):
            needed.setdefault((symbol, library), [bool(weak), []])[1].append(name[7:-6])
print(f'{len(needed)} symbols needed')

for path in caches:
    exports = set()
    names = set()
    for image in Cache(path).images:
        names.add(re.sub(r'\.dylib$', '', os.path.basename(image.path)))
        exports.update(entry[0].decode() for entry in image.exports())
    print('==', path, len(exports), 'exported')
    for (symbol, library), (weak, users) in sorted(needed.items()):
        if symbol not in exports and not (library == '<weak-def-coalesce>' and symbol in own):
            print('  ', 'weak   ' if weak else 'MISSING', symbol, library, ' '.join(users))
