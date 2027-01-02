"""usage: hook_lengths.py CACHE...   how much room each function Tsumugi hooks has for a hook, in bytes, for every given system, and which have too little"""
import bisect, os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cache import Cache

NEEDED = 16
SOURCES = ('Helper/TsumugiFunctions/TsumugiFunctions.x', 'Helper/TsumugiServices/TsumugiServices.x', 'Helper/TsumugiHelper.x', 'Shared/TsumugiSwitch/TsumugiSwitch.x', 'Shared/TsumugiSwitch/TsumugiBlocks.x')
SYSTEM = {
    'objc_getClass': 'libobjc.A.dylib', 'objc_getRequiredClass': 'libobjc.A.dylib', 'objc_lookUpClass': 'libobjc.A.dylib', 'objc_getMetaClass': 'libobjc.A.dylib', 'class_getInstanceMethod': 'libobjc.A.dylib',
    'class_getClassMethod': 'libobjc.A.dylib', 'class_getMethodImplementation': 'libobjc.A.dylib', 'class_addMethod': 'libobjc.A.dylib',
    'class_replaceMethod': 'libobjc.A.dylib', 'objc_allocateClassPair': 'libobjc.A.dylib', 'NSClassFromString': 'Foundation', '_Block_copy': 'libsystem_blocks.dylib',
    'bootstrap_look_up': 'libxpc.dylib', 'bootstrap_look_up2': 'libxpc.dylib', 'bootstrap_look_up3': 'libxpc.dylib', 'xpc_connection_create_mach_service': 'libxpc.dylib',
    'xpc_connection_send_message_with_reply': 'libxpc.dylib',
}


def run(*command):
    return subprocess.run(command, capture_output=True, text=True).stdout


def room(code):
    """bytes up to and including the first return or branch, which is where ElleKit thinks a function ends"""
    for at in range(0, len(code), 4):
        word = int.from_bytes(code[at:at + 4], 'little')
        if word in (0xD65F03C0, 0xD65F0FFF, 0xD65F0BFF) or word >> 26 == 5:
            return at + 4
    return len(code)


def lengths(cache, library, names):
    memory = Cache(cache)
    starts = sorted(int(word, 16) for word in run('ipsw', 'dyld', 'macho', cache, library, '--starts').split() if re.fullmatch(r'0x[0-9A-Fa-f]+:?', word) for word in [word.strip(':')])
    found = {}
    for line in run('ipsw', 'dyld', 'symaddr', cache, '--image', library).splitlines():
        line = re.sub(r'\x1b\[[0-9;]*m', '', line)
        match = re.match(r'(0x[0-9A-Fa-f]+):?.*?\s_(\S+)', line)
        if match and match[2] in names:
            address = int(match[1], 16)
            index = bisect.bisect_right(starts, address)
            if index and starts[index - 1] == address and index < len(starts):
                found[match[2]] = room(memory.read(address, min(starts[index] - address, 256)))
    return found


wanted = {}
for name, library in SYSTEM.items():
    wanted.setdefault(library, set()).add(name)
text = open(SOURCES[0]).read()
for name in re.findall(r'"((?:JS|WK)\w+)"', text) + ['WKGetTypeID', 'WKXPCServiceMain']:
    wanted.setdefault('/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore' if name.startswith('JS') else '/System/Library/Frameworks/WebKit.framework/WebKit', set()).add(name)

table = {}
for cache in sys.argv[1:]:
    for library, names in wanted.items():
        found = lengths(cache, library, names)
        for name in names:
            table.setdefault(name, {})[cache] = found.get(name)

for name, row in sorted(table.items()):
    values = [row[cache] for cache in sys.argv[1:]]
    short = any(value is not None and value < NEEDED for value in values)
    print('%-45s %s%s' % (name, ' '.join('%6s' % (value if value is not None else '-') for value in values), '  SHORT' if short else ''))
