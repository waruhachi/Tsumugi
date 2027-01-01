"""usage: build_id.py FILE...   gives each converted library an ID made from its content, so the same content always gets the same ID

The converter leaves the ID empty. Libraries that Xcode linked have one and keep it."""
import hashlib
import struct
import sys
import uuid

LC_UUID = 0x1B

for path in sys.argv[1:]:
    with open(path, 'r+b') as opened:
        data = opened.read()
        at = 32
        for _ in range(struct.unpack_from('<I', data, 16)[0]):
            command, size = struct.unpack_from('<II', data, at)
            if command == LC_UUID and data[at + 8:at + 24] == bytes(16):
                opened.seek(at + 8)
                opened.write(uuid.UUID(bytes=hashlib.sha256(data).digest()[:16], version=5).bytes)
            at += size
