import struct


class Resolver:
    """Map cache addresses outside an image back to exported symbol names."""

    def __init__(self, cache):
        self.cache = cache
        self.by_image = {}

    def table(self, im):
        t = self.by_image.get(im.path)
        if t is None:
            t = {}
            for name, flags, addr, other, imp in im.exports():
                if addr is None:
                    continue
                # A stub-and-resolver export's address is its stub, which is
                # where arm64 cache islands land; binding the name lets dyld
                # run the resolver.
                t.setdefault(im.addr + addr, []).append(name.decode())
            self.by_image[im.path] = t
        return t

    def names(self, addr):
        im = self.cache.image_at(addr)
        if im is None:
            return None, []
        return im, self.table(im).get(addr, [])

    def island_target(self, addr):
        """Follow a branch island or cache stub to its final target."""
        try:
            b = self.cache.read(addr, 16)
        except KeyError:
            return None
        i0, i1, i2, i3 = struct.unpack('<4I', b)
        # Long cache island: ADR + MOVZ/MOVN + shifted ADD + BR.
        if (i0 & 0x9F00001F == 0x10000010 and i1 & 0xBFE0001F == 0x92800011
                and i2 == 0x8B115610 and i3 == 0xD61F0200):
            high = (i1 >> 5) & 0xFFFF
            if not i1 & 0x40000000:
                high = ~high
            return addr + adr_immediate(i0) + (high << 21)
        if (i0 & 0x9F00001F == 0x90000011 and i1 & 0xFFC003FF == 0x91000231
                and i2 == 0xF9400230 and i3 == 0xD71F0A11):
            slot = adrp_target(addr, i0) + ((i1 >> 10) & 0xFFF)
            return next((d['target'] for _, _, d in self.cache.pointers(slot, slot + 8)), None)
        if i0 & 0x9F00001F != 0x90000010:
            if i0 & 0xFC000000 == 0x14000000:
                imm = i0 & 0x3FFFFFF
                if imm & 0x2000000:
                    imm -= 0x4000000
                return addr + imm * 4
            return None
        page = adrp_target(addr, i0)
        if i1 & 0xFFC003FF == 0x91000210:
            target = page + ((i1 >> 10) & 0xFFF)
            if i2 == 0xD61F0200:
                return target
            return None
        if i1 & 0xFFC003FF == 0xF9400210 or i1 & 0xFFC003FF == 0xF9400211:
            slot = page + ((i1 >> 10) & 0xFFF) * 8
            for loc, raw, d in self.cache.pointers(slot, slot + 8):
                return d['target']
            return None
        if i1 & 0xFFC003FF == 0x91000211:
            slot = page + ((i1 >> 10) & 0xFFF)
            for loc, raw, d in self.cache.pointers(slot, slot + 8):
                return d['target']
            return None
        return None


def adr_immediate(ins):
    immlo = (ins >> 29) & 3
    immhi = (ins >> 5) & 0x7FFFF
    imm = (immhi << 2) | immlo
    if imm & 0x100000:
        imm -= 0x200000
    return imm


def adrp_target(pc, ins):
    return (pc & ~0xFFF) + (adr_immediate(ins) << 12)


def branch_target(pc, ins):
    imm = ins & 0x3FFFFFF
    if imm & 0x2000000:
        imm -= 0x4000000
    return pc + imm * 4
