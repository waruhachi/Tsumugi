"""usage: code_segment_check.py FILE...   checks that every signed library and program has exactly one segment with code and that its signature covers all of it

Chips since the A12 only run code from the one range that the signature names. A second segment turns into plain data, and the first call into it crashes."""
import struct, sys

FAT, SEGMENT, SIGNATURE, CODE_DIRECTORY = 0xCAFEBABE, 0x19, 0x1D, 0xFADE0C02
CAN_RUN = 4


def slices(data):
    if struct.unpack_from('>I', data)[0] != FAT:
        return [data]

    count = struct.unpack_from('>I', data, 4)[0]
    places = [struct.unpack_from('>II', data, 16 + 20 * index) for index in range(count)]
    return [data[place:place + size] for place, size in places]


def code_segments(data):
    """(file offset, file size) of every segment that can run, and where the signature starts"""
    segments, signature, offset = [], None, 32
    for _ in range(struct.unpack_from('<I', data, 16)[0]):
        command, size = struct.unpack_from('<II', data, offset)
        if command == SEGMENT and struct.unpack_from('<i', data, offset + 60)[0] & CAN_RUN:
            segments.append(struct.unpack_from('<QQ', data, offset + 40))
        if command == SIGNATURE:
            signature = struct.unpack_from('<I', data, offset + 8)[0]
        offset += size

    return segments, signature


def signed_ranges(data, signature):
    ranges = []
    for index in range(struct.unpack_from('>I', data, signature + 8)[0]):
        blob = signature + struct.unpack_from('>I', data, signature + 16 + 8 * index)[0]
        if struct.unpack_from('>I', data, blob)[0] == CODE_DIRECTORY:
            ranges.append(struct.unpack_from('>QQ', data, blob + 64))

    return ranges


def problem(data):
    segments, signature = code_segments(data)
    if len(segments) != 1:
        return f'{len(segments)} segments with code'
    if not signature:
        return 'no signature'

    ranges = signed_ranges(data, signature)
    if not ranges or any(found != segments[0] for found in ranges):
        return f'the signature covers {ranges} and the code is {segments[0]}'

    return None


def main():
    failures = 0
    for path in sys.argv[1:]:
        with open(path, 'rb') as file:
            found = [problem(data) for data in slices(file.read())]
        for text in filter(None, found):
            failures += 1
            print(f'{path}: {text}')

    sys.exit(failures > 0)


if __name__ == '__main__':
    main()
