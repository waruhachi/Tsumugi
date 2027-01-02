"""usage: digests.py PACKAGE...   prints a checksum for every file, without signatures and IDs"""
import hashlib, os, stat, sys, tempfile
source = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'compare.py')).read()
exec(source[:source.rindex('\nmain()')])
for package in sys.argv[1:]:
    with tempfile.TemporaryDirectory() as folder:
        for name, path in sorted(unpack(package, folder + '/x').items()):
            mode = os.lstat(path).st_mode
            if stat.S_ISDIR(mode):
                content = b''
            elif stat.S_ISLNK(mode):
                content = os.readlink(path).encode()
            else:
                data = open(path, 'rb').read()
                content = b''.join(chip.encode() + key.encode() + value for chip, piece in slices(data) for key, value in parts(piece).items()) or data
            print('DIGEST', os.path.basename(package).split('_')[-1], stat.filemode(mode), hashlib.sha256(content).hexdigest()[:20], name)
