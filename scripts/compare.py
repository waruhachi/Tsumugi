"""usage: compare.py OLD.deb NEW.deb   lists what differs between two packages

Signatures and the IDs of libraries are left out, because they change with every build even if the code is the same."""
import collections
import os
import stat
import struct
import subprocess
import sys
import tempfile

LC_SYMTAB, LC_DYSYMTAB, LC_SEGMENT_64, LC_UUID, LC_CODE_SIGNATURE = 0x2, 0xB, 0x19, 0x1B, 0x1D
LINKEDIT_DATA = {0x1E, 0x22, 0x80000022, 0x26, 0x29, 0x2B, 0x2E, 0x80000033, 0x80000034}
ZERO_FILL = {0x1, 0xC, 0x12}


def unpack(package, folder):
    subprocess.run(['dpkg-deb', '-x', package, folder], check=True)
    subprocess.run(['dpkg-deb', '-e', package, os.path.join(folder, 'DEBIAN')], check=True)
    found = {}
    for parent, folders, files in os.walk(folder):
        for name in folders + files:
            path = os.path.join(parent, name)
            found[os.path.relpath(path, folder)] = path
    return found


def slices(data):
    if data[:4] == b'\xca\xfe\xba\xbe':
        for index in range(struct.unpack_from('>I', data, 4)[0]):
            kind, variant, start, size, _ = struct.unpack_from('>5I', data, 8 + 20 * index)
            yield f'{kind:x}/{variant:x}', data[start:start + size]
    elif data[:4] == b'\xcf\xfa\xed\xfe':
        yield 'one chip type', data


def parts(data):
    """The sections, load commands and linker tables of a program or library."""
    found = collections.OrderedDict()
    at = 32
    for index in range(struct.unpack_from('<I', data, 16)[0]):
        command, size = struct.unpack_from('<II', data, at)
        body = data[at:at + size]

        if command == LC_SEGMENT_64:
            for section in range(struct.unpack_from('<I', body, 64)[0]):
                name, segment, address, length, start, *_, flags = struct.unpack_from('<16s16sQQI3II', body, 72 + 80 * section)
                label = f"{segment.rstrip(bytes(1)).decode()},{name.rstrip(bytes(1)).decode()}"
                found[label] = struct.pack('<QQ', address, length) + (b'' if flags & 0xFF in ZERO_FILL else data[start:start + length])
        elif command == LC_SYMTAB:
            symbols, count, strings, length = struct.unpack_from('<4I', body, 8)
            found['symbols'] = data[symbols:symbols + 16 * count]
            found['names of symbols'] = data[strings:strings + length]
        elif command in LINKEDIT_DATA:
            start, length = struct.unpack_from('<II', body, 8)
            found[f'table {command & 0xFF:#x}'] = data[start:start + length]
        elif command not in (LC_UUID, LC_CODE_SIGNATURE, LC_DYSYMTAB):
            found[f'load command {index}'] = body
        at += size
    return found


def describe(old, new):
    if len(old) != len(new):
        return f'{len(old)} and {len(new)} bytes'
    size = len(old)
    changes = (int.from_bytes(old, 'big') ^ int.from_bytes(new, 'big')).to_bytes(size, 'big')
    return f"{size - changes.count(0)} of {size} bytes, first at {size - len(changes.lstrip(bytes(1))):#x}"


def compare(old, new):
    first, second = os.lstat(old), os.lstat(new)
    if first.st_mode != second.st_mode:
        yield f'mode {stat.filemode(first.st_mode)} and {stat.filemode(second.st_mode)}'
    if stat.S_IFMT(first.st_mode) != stat.S_IFMT(second.st_mode) or stat.S_ISDIR(first.st_mode):
        return
    if stat.S_ISLNK(first.st_mode):
        if os.readlink(old) != os.readlink(new):
            yield f'link to {os.readlink(old)} and {os.readlink(new)}'
        return

    with open(old, 'rb') as opened, open(new, 'rb') as other:
        old, new = opened.read(), other.read()
    if old == new:
        return

    old_slices, new_slices = dict(slices(old)), dict(slices(new))
    if not old_slices or old_slices.keys() != new_slices.keys():
        yield describe(old, new)
        return
    for chip in old_slices:
        old_parts, new_parts = parts(old_slices[chip]), parts(new_slices[chip])
        for name in list(old_parts) + [name for name in new_parts if name not in old_parts]:
            if old_parts.get(name) != new_parts.get(name):
                yield f"{chip} {name}: {describe(old_parts.get(name, b''), new_parts.get(name, b''))}"


def main():
    with tempfile.TemporaryDirectory() as folder:
        old = unpack(sys.argv[1], os.path.join(folder, 'old'))
        new = unpack(sys.argv[2], os.path.join(folder, 'new'))
        different = 0

        for path in sorted(old.keys() | new.keys()):
            if path not in new or path not in old:
                notes = ['only in the old package' if path in old else 'only in the new package']
            else:
                notes = list(compare(old[path], new[path]))
            if notes:
                different += 1
                print(path, *notes, sep='\n    ')

    print(f'{different} of {len(old.keys() | new.keys())} files differ')
    sys.exit(different > 0)


main()
