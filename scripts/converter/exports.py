"""usage: exports.py SYSTEM FULL < NAMES   adds names to the list for iOS SYSTEM, which is 14 or 16

exports-14.json and exports-16.json say which of Apple's libraries has each symbol that the converted libraries and the JavaScript engine use, and which symbols none has. FULL is a JSON file with the library of every symbol in that version of iOS."""
import json
import os
import sys

MISSING = 'missing'


def path(system):
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), f'exports-{system}.json')


def read(system):
    with open(path(system)) as opened:
        return {name: library for library, names in json.load(opened).items() for name in names}


class Exports:
    """Tells which library has a symbol. A symbol that isn't in the list could be in iOS or not, so finish() stops the build if one was asked for."""

    def __init__(self, system, without=(), moved={}):
        self.system = system
        self.known = {name: moved.get(library, library) for name, library in read(system).items()}
        self.libraries = {name: library for name, library in self.known.items() if library != MISSING and library not in without}
        self.unknown = set()

    def get(self, name):
        if name not in self.known:
            self.unknown.add(name)
        return self.libraries.get(name)

    def __contains__(self, name):
        return self.get(name) is not None

    def finish(self):
        if self.unknown:
            print('\n'.join(sorted(self.unknown)))
            sys.exit(f'{len(self.unknown)} symbols are not in {path(self.system)}. Add them with exports.py.')


def add(system, full, names):
    with open(full) as opened:
        libraries = json.load(opened)
    known = read(system) if os.path.exists(path(system)) else {}
    known.update({name: libraries.get(name, MISSING) for name in names})

    groups = {}
    for name in sorted(known):
        groups.setdefault(known[name], []).append(name)
    with open(path(system), 'w') as opened:
        json.dump(dict(sorted(groups.items())), opened, indent=1)
        opened.write('\n')
    print(f'iOS {system}: {len(known)} symbols, {len(groups.get(MISSING, []))} missing')


if __name__ == '__main__':
    add(sys.argv[1], sys.argv[2], sys.stdin.read().split())
