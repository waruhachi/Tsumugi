"""usage: zip_entry.py URL ENTRY OUT   downloads one file out of a zip file without the rest of it"""
import concurrent.futures
import struct
import sys
import time
import urllib.request
import zlib

PIECE = 16 << 20
TRIES = 6


def request(url, start, end):
    """The bytes from start up to, but not including, end."""
    headers = {'Range': f'bytes={start}-{end - 1}'}

    for attempt in range(TRIES):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as response:
                data = response.read()
            if response.status == 206 and len(data) == end - start:
                return data
            problem = f'got {len(data)} bytes with status {response.status} instead of {end - start}'
        except OSError as error:
            problem = error
        time.sleep(2 ** attempt)

    raise SystemExit(f'{url}: {problem}')


def file_size(url):
    with urllib.request.urlopen(urllib.request.Request(url, method='HEAD'), timeout=60) as response:
        return int(response.headers['Content-Length'])


def directory(url):
    """The zip file's list of its entries."""
    size = file_size(url)
    tail = request(url, max(size - (1 << 17), 0), size)
    length, start = struct.unpack_from('<II', tail, tail.rfind(b'PK\5\6') + 12)

    # Zip files over 4 GB keep the real numbers in a second record.
    large = tail.rfind(b'PK\6\6')
    if large >= 0:
        length, start = struct.unpack_from('<QQ', tail, large + 40)
    return request(url, start, start + length)


def find(listing, wanted):
    """Where the entry starts, its packed size and how it is packed."""
    at = 0
    while listing[at:at + 4] == b'PK\1\2':
        method, = struct.unpack_from('<H', listing, at + 10)
        packed, unpacked, name_size, extra_size, comment_size = struct.unpack_from('<IIHHH', listing, at + 20)
        offset, = struct.unpack_from('<I', listing, at + 42)
        extra = listing[at + 46 + name_size:at + 46 + name_size + extra_size]

        while len(extra) >= 4:
            kind, length = struct.unpack_from('<HH', extra)
            if kind == 1:
                large = list(struct.unpack_from(f'<{length // 8}Q', extra, 4))
                unpacked = large.pop(0) if unpacked == 0xFFFFFFFF else unpacked
                packed = large.pop(0) if packed == 0xFFFFFFFF else packed
                offset = large.pop(0) if offset == 0xFFFFFFFF else offset
            extra = extra[4 + length:]

        if listing[at + 46:at + 46 + name_size].decode() == wanted:
            return offset, packed, method
        at += 46 + name_size + extra_size + comment_size

    raise SystemExit(f'there is no {wanted}')


def main():
    url, entry, out = sys.argv[1:]
    offset, packed, method = find(directory(url), entry)
    name_size, extra_size = struct.unpack_from('<HH', request(url, offset, offset + 30), 26)
    start = offset + 30 + name_size + extra_size
    unpack = zlib.decompressobj(-15).decompress if method == 8 else bytes

    # A few pieces at a time, so that what waits to be written stays small.
    pieces = [(at, min(at + PIECE, start + packed)) for at in range(start, start + packed, PIECE)]
    with open(out, 'wb') as opened, concurrent.futures.ThreadPoolExecutor(4) as pool:
        for group in range(0, len(pieces), 8):
            for data in pool.map(lambda piece: request(url, *piece), pieces[group:group + 8]):
                opened.write(unpack(data))


main()
