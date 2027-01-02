"""usage: cxx_library.py [--check] FILE...   makes every arm64e library for iOS 14 use TsumugiCxx, the C++ library from iOS 17.7, instead of iOS's own; with --check it only looks for what is left

iOS 14 signs the function tables of C++ objects in another way than iOS 15 and later. A process crashes when code for one uses an object from the other, such as a shared pointer.

Changing a file breaks its code signature, so sign it afterwards."""
import struct, sys
from class_data import slices
from code_segment_check import SEGMENT

ARM64E, FIRST_WITH_NEW_TABLES = 2, 15 << 16
LOAD_LIBRARY, BUILD_VERSION = 0xC, 0x32
SYSTEM, OWN = b'/usr/lib/libc++.1.dylib', b'@loader_path/TsumugiCxx.dylib'


class Header:
    def __init__(self, data, start):
        self.data, self.start, self.commands = data, start, []
        self.arm64e = struct.unpack_from('<I', data, start + 8)[0] & 0xFFFFFF == ARM64E
        self.minimum, self.room = None, len(data)

        offset = start + 32
        for _ in range(struct.unpack_from('<I', data, start + 16)[0]):
            kind, size = struct.unpack_from('<II', data, offset)
            body = bytes(data[offset:offset + size])
            self.commands.append((kind, body))
            if kind == SEGMENT:
                places = [struct.unpack_from('<I', body, 72 + 80 * index + 48)[0] for index in range(struct.unpack_from('<I', body, 64)[0])]
                self.room = min([self.room, *filter(None, places)])
            elif kind == BUILD_VERSION:
                self.minimum = struct.unpack_from('<I', body, 12)[0]
            offset += size
        self.end = offset

    def affected(self):
        if not self.arm64e:
            return False
        if self.minimum is None:
            raise ValueError('does not say which iOS it is for')

        return self.minimum < FIRST_WITH_NEW_TABLES

    def is_system(self, kind, body):
        return kind == LOAD_LIBRARY and body[struct.unpack_from('<I', body, 8)[0]:].rstrip(b'\0') == SYSTEM

    def uses_system(self):
        return any(self.is_system(*command) for command in self.commands)

    def change(self):
        name = OWN + b'\0' * (8 - len(OWN) % 8)
        own = struct.pack('<III', LOAD_LIBRARY, 24 + len(name), 24)
        commands = b''.join(own + body[12:24] + name if self.is_system(kind, body) else body for kind, body in self.commands)
        if 32 + len(commands) > self.room:
            raise ValueError('has no room for a longer path')

        struct.pack_into('<I', self.data, self.start + 20, len(commands))
        begin = self.start + 32
        self.data[begin:max(self.end, begin + len(commands))] = commands.ljust(self.end - begin, b'\0')


def main():
    check = sys.argv[1:2] == ['--check']
    failures = 0
    for path in sys.argv[1 + check:]:
        with open(path, 'rb') as file:
            original = file.read()

        data = bytearray(original)
        try:
            for header in (Header(data, start) for start in slices(data)):
                if not header.affected() or not header.uses_system():
                    continue
                if check:
                    raise ValueError("uses iOS's own C++ library, which crashes on iOS 14 with a chip since the A12")
                header.change()
        except ValueError as problem:
            failures += 1
            print(f'{path}: {problem}')
            continue

        if data != original:
            with open(path, 'wb') as file:
                file.write(data)

    sys.exit(failures > 0)


if __name__ == '__main__':
    main()
