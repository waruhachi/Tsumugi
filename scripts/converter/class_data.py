"""usage: class_data.py [--check] FILE...   stops signing where a class keeps its data, in every arm64e library for iOS older than 15.4; with --check it only looks for what is left

Objective-C reads that signature since iOS 15.4. Before that it takes the signed address as it is, and the process crashes while the library loads. Newer versions accept both, as long as the library says which one it has.

Changing a file breaks its code signature, so sign it afterwards."""
import struct, sys
from code_segment_check import FAT, SEGMENT

ARM64E, FIRST_WITH_SIGNATURES = 2, 15 << 16 | 4 << 8
BUILD_VERSION, CHAINED_FIXUPS = 0x32, 0x80000034
SIGNED_CLASS_DATA = 1 << 4

# The pointer formats of arm64e that programs use. The first one counts from the library's address, the others from its start.
FROM_ADDRESS, FROM_START = 1, (9, 12)
NO_POINTERS = 0xFFFF

AUTHENTICATED, BOUND = 1 << 63, 1 << 62
NEXT = 0x7FF << 51
CLASS_DATA = 0x61F8 | 1 << 16 | 2 << 17


def slices(data):
    if struct.unpack_from('>I', data)[0] != FAT:
        return [0]

    return [struct.unpack_from('>I', data, 16 + 20 * index)[0] for index in range(struct.unpack_from('>I', data, 4)[0])]


class Library:
    def __init__(self, data, start):
        self.data, self.start = data, start
        self.arm64e = struct.unpack_from('<I', data, start + 8)[0] & 0xFFFFFF == ARM64E
        self.minimum, self.fixups, self.segments, self.infos = None, None, [], []

        offset = start + 32
        for _ in range(struct.unpack_from('<I', data, start + 16)[0]):
            command, size = struct.unpack_from('<II', data, offset)
            if command == SEGMENT:
                self.read_segment(offset)
            elif command == BUILD_VERSION:
                self.minimum = struct.unpack_from('<I', data, offset + 12)[0]
            elif command == CHAINED_FIXUPS:
                self.fixups = start + struct.unpack_from('<I', data, offset + 8)[0]
            offset += size

    def read_segment(self, offset):
        address, _, place, size = struct.unpack_from('<QQQQ', self.data, offset + 24)
        self.segments.append((address, place, size))

        for index in range(struct.unpack_from('<I', self.data, offset + 64)[0]):
            section = offset + 72 + 80 * index
            if self.data[section:section + 16].rstrip(b'\0') == b'__objc_imageinfo':
                self.infos.append(self.start + struct.unpack_from('<I', self.data, section + 48)[0])

    def affected(self):
        if not self.arm64e:
            return False
        if self.minimum is None:
            raise ValueError('does not say which iOS it is for')

        return self.minimum < FIRST_WITH_SIGNATURES

    def base(self):
        return next(address for address, place, size in self.segments if place == 0 and size)

    def file_offset(self, from_start):
        address = self.base() + from_start
        for begin, place, size in self.segments:
            if begin <= address < begin + size:
                return self.start + place + address - begin
        raise ValueError(f'nothing in the file at {address:#x}')

    def chains(self):
        """(pointer format, file offset) of every pointer that dyld fills in"""
        if self.fixups is None:
            if self.infos:
                raise ValueError('has Objective-C and no chained fixups')
            return

        image = self.fixups + struct.unpack_from('<I', self.data, self.fixups + 4)[0]
        count = struct.unpack_from('<I', self.data, image)[0]
        for offset in filter(None, struct.unpack_from(f'<{count}I', self.data, image + 4)):
            segment = image + offset
            _, page_size, kind, begin, _, pages = struct.unpack_from('<IHHQIH', self.data, segment)
            if kind != FROM_ADDRESS and kind not in FROM_START:
                raise ValueError(f'has pointers of the unknown kind {kind}')

            for page, first in enumerate(struct.unpack_from(f'<{pages}H', self.data, segment + 22)):
                if first == NO_POINTERS:
                    continue

                place = self.file_offset(begin + page * page_size + first)
                while True:
                    step = (struct.unpack_from('<Q', self.data, place)[0] & NEXT) >> 51
                    yield kind, place
                    if not step:
                        break
                    place += 8 * step

    def signed_pointers(self):
        for kind, place in self.chains():
            value = struct.unpack_from('<Q', self.data, place)[0]
            if value & AUTHENTICATED and not value & BOUND and value >> 32 & 0x7FFFF == CLASS_DATA:
                yield kind, place, value

    def signed_infos(self):
        return [info for info in self.infos if struct.unpack_from('<I', self.data, info + 4)[0] & SIGNED_CLASS_DATA]

    def change(self):
        for kind, place, value in list(self.signed_pointers()):
            target = (value & 0xFFFFFFFF) + (self.base() if kind == FROM_ADDRESS else 0)
            struct.pack_into('<Q', self.data, place, value & NEXT | target)

        for info in self.signed_infos():
            flags = struct.unpack_from('<I', self.data, info + 4)[0]
            struct.pack_into('<I', self.data, info + 4, flags & ~SIGNED_CLASS_DATA)


def main():
    check = sys.argv[1:2] == ['--check']
    failures = 0
    for path in sys.argv[1 + check:]:
        with open(path, 'rb') as file:
            original = file.read()

        data = bytearray(original)
        try:
            for library in (Library(data, start) for start in slices(data)):
                if not library.affected():
                    continue
                if not check:
                    library.change()
                if any(library.signed_pointers()) or library.signed_infos():
                    raise ValueError('signs class data, which iOS before 15.4 cannot read')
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
