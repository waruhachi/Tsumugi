"""usage: growth.py   checks that the room left in TsumugiFirstUse.m covers how much WebKit's classes grew between the two versions
usage: growth.py CACHE   writes class-sizes.json from the shared cache of iOS 16.3.1 for arm64e"""
import json, os, re, struct, sys
from cache import Cache

WEBKIT = '/System/Library/Frameworks/WebKit.framework/WebKit'
OLD = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'class-sizes.json')


def sizes(path):
    cache = Cache(path)
    image = cache.by_path[WEBKIT]
    pointer = lambda address: cache.decode_raw(address, struct.unpack('<Q', cache.read(address, 8))[0])
    found = {}
    for section in image.sections():
        if section['sectname'] != '__objc_classlist':
            continue
        for index in range(section['size'] // 8):
            data = pointer(pointer(section['addr'] + index * 8) + 32) & 0x7FFFFFFFFF8
            found[cache.cstring(pointer(data + 24)).decode()] = struct.unpack('<I', cache.read(data + 8, 4))[0]
    return found


if len(sys.argv) > 1:
    with open(OLD, 'w') as opened:
        json.dump(sizes(sys.argv[1]), opened, indent=1, sort_keys=True)
        opened.write('\n')
    sys.exit()

with open(OLD) as opened:
    old = json.load(opened)
new = sizes('Inputs/WebKit-arm64e/dyld_shared_cache_arm64e')
growth, name = max((new[name] - old[name], name) for name in old if name in new)
room = int(re.search(r'TSUMUGI_ROOM (\d+)', open('Shared/TsumugiSwitch/TsumugiFirstUse.m').read())[1])
print('%s grew the most, by %d bytes; room is %d' % (name, growth, room))
sys.exit(growth > room)
