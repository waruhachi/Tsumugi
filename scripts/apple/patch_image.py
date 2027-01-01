"""usage: patch_image.py PATCH OUT   makes the disk image that an iOS update would write, with the function macOS has for it"""
import ctypes
import sys


class RawImage(ctypes.Structure):
    _fields_ = [
        ('unknown', ctypes.c_int64 * 2),
        ('old', ctypes.c_char_p),
        ('out', ctypes.c_char_p),
        ('patch', ctypes.c_char_p),
        ('not_cryptex_cache', ctypes.c_uint32),
        ('threads', ctypes.c_uint32),
        ('verbose', ctypes.c_uint32),
    ]


patch, out = sys.argv[1:]
open(out, 'wb').close()

library = ctypes.CDLL('/usr/lib/libParallelCompression.dylib')
result = library.RawImagePatch(ctypes.byref(RawImage(old=b'', out=out.encode(), patch=patch.encode())))
if result:
    raise SystemExit(f'RawImagePatch gave {result}')
