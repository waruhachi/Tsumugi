"""usage: check.py ENGINES LIBRARIES   checks that the engines fit the other libraries of the package and iOS itself"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../converter'))
from exports import Exports

NAME = 'TsumugiJavaScriptCore'

# These have to go through TsumugiSupport or TsumugiOld. headers/TsumugiNames.h renames them.
REPLACED = {'_dlopen', '_dlsym', '_dyld_program_sdk_at_least', '_objc_getClass', '_pthread_key_init_np'}


def lines(option, file):
    return subprocess.run(['xcrun', 'dyld_info', option, file], capture_output=True, text=True, check=True).stdout.split('\n')


def imports(file):
    found = []
    for line in lines('-imports', file):
        match = re.match(r'\s+0x\w+\s+(\S+)\s+(\[weak-import\])?.*\(from (.+)\)', line)
        if match:
            found.append((match[1].split('+0x')[0], match[3], bool(match[2])))
    return found


def exports(file):
    return {line.split()[1] for line in lines('-exports', file) if re.match(r'\s+0x\w+\s+_', line)}


def check(system, chip, engines, libraries, known):
    file = f'{engines}/{system}/{NAME}.{chip}.dylib'
    folder = f'{libraries}/{system}'
    problems = []

    wanted = imports(file)
    for name, library, weak in wanted:
        if name in REPLACED or name == '_mach_port_get_refs' and system == '14':
            problems.append(f'{name} should have another name')
        if not library.startswith('Tsumugi') and not weak and name not in known:
            problems.append(f'{name} from {library} is not in iOS {system}')

    offered = exports(file)
    for other in sorted(os.listdir(folder)):
        if other.endswith(f'.{chip}.dylib') and not other.startswith(NAME):
            missing = {name for name, library, _ in imports(f'{folder}/{other}') if library == NAME} - offered
            problems += [f'{other} needs {name}' for name in sorted(missing)]

    # Apps can only use the names without C++. The other libraries were checked above.
    apple = exports(f'{folder}/{NAME}.{chip}.dylib')
    problems += [f"{name} is in Apple's engine only" for name in sorted(apple - offered) if not name.startswith('__Z')]

    with open(file, 'rb') as opened:
        paths = set(re.findall(rb'/(?:Users|private|var/folders|Applications)/[ -~]+', opened.read()))
    problems += [f'holds the path {path.decode()}' for path in sorted(paths)]

    print(f'iOS {system} {chip}: {len(wanted)} imports, {len(offered)} exports, {len(problems)} problems')
    for problem in problems[:20]:
        print(f'  {problem}')
    return not problems


def main():
    engines, libraries = sys.argv[1:]
    fine = True
    for system in '14', '16':
        known = Exports(system)
        for chip in 'arm64', 'arm64e':
            fine = check(system, chip, engines, libraries, known) and fine
        known.finish()
    sys.exit(not fine)


main()
