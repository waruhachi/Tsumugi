"""usage: thread_slots.py [--write] JOB [NAME]   moves our WebKit's fixed thread slots 92 and 94 to 62 and 64
Apple's copy of WebKit in the same app uses 92 and 94 as well, and either one would pick up the other's data.
The thread pointer is followed through registers and the stack, one function at a time. Needs the capstone module.
TsumugiThreadKeyInit in the support library makes the same change where a slot gets its cleanup function."""
import collections, json, struct, sys
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
from capstone.arm64 import *
from cache import Cache, uleb
from job import load

OFFSETS, MOVE = (92 * 8, 94 * 8), -30
ENDS = ('b', 'ret', 'retab', 'retaa', 'br', 'braa', 'brab', 'braaz', 'brabz', 'brk', 'bl')
SCRATCH = {'x%d' % i for i in range(19)} | {'x30'}


class Library:
    def __init__(self, path, image):
        self.path, self.data = path, bytearray(open(path, 'rb').read())
        self.segments, self.code, self.starts = [], [], []
        at = 32
        for _ in range(struct.unpack_from('<I', self.data, 16)[0]):
            cmd, size = struct.unpack_from('<II', self.data, at)
            if cmd == 0x19:
                va, vs, fo, fs = struct.unpack_from('<QQQQ', self.data, at + 24)
                self.segments.append((va, vs, fo, fs))
                for k in range(struct.unpack_from('<I', self.data, at + 64)[0]):
                    s = at + 72 + 80 * k
                    a, n = struct.unpack_from('<QQ', self.data, s + 32)
                    if struct.unpack_from('<I', self.data, s + 64)[0] & 0x80000000:
                        self.code.append((a, n, self.data[s:s + 16].rstrip(b'\0').decode()))
            at += size
        image.parse()
        o, n = struct.unpack_from('<II', next(b for c, b in image.loadcmds if c == 0x26), 8)
        table, o, a = image.linkedit(o, n), 0, image.addr
        while o < n and table[o]:
            v, o = uleb(table, o)
            a += v
            self.starts.append(a)

    def offset(self, a):
        return next(fo + a - va for va, vs, fo, fs in self.segments if va <= a < va + fs)


def wide(name):
    return 'x' + name[1:] if name[0] == 'w' and name[1:].isdigit() else {'fp': 'x29', 'lr': 'x30'}.get(name, name)


def trace(decoder, code, start, strict):
    """Return {address: slot} for uses of the moved slots, and what couldn't be followed."""
    ins = list(decoder.disasm(code, start))
    index = {i.address: k for k, i in enumerate(ins)}
    state, work, found, notes = {}, [(0, frozenset())], {}, []

    def reach(k, s):
        if k is None or k >= len(ins):
            return
        old = state.get(k)
        new = s if old is None else (old & s if strict else old | s)
        if new != old:
            state[k] = new
            work.append((k, new))

    state[0] = frozenset()
    pending, orphans, fed = [], [], None
    while True:
        if not work and pending:
            s = pending.pop()
            for k in range(1, len(ins)):
                if k not in state and ins[k - 1].mnemonic in ENDS:
                    orphans.append(k)
                    reach(k, s)
            continue
        if not work:
            # Error handlers and jump table targets are only reached through data.
            kept = frozenset(set().union(*state.values()) - SCRATCH)
            k = next((k for k in range(len(ins)) if k not in state), None)
            if k is not None:
                orphans.append(k)
                reach(k, kept)
            elif not strict and kept != fed:
                fed = kept
                for k in orphans:
                    reach(k, kept)
            else:
                break
            continue
        k, _ = work.pop()
        s = set(state[k])
        i = ins[k]
        ops, m = i.operands, i.mnemonic
        reg = lambda n: wide(i.reg_name(ops[n].reg))
        written = {wide(i.reg_name(r)) for r in i.regs_access()[1]}
        new = set()
        memory = next((o for o in ops if o.type == ARM64_OP_MEM), None)
        if m == 'mrs' and 'tpidrro_el0' in i.op_str.lower():
            new.add(reg(0))
        elif m == 'mov' and ops[1].type == ARM64_OP_REG and reg(1) in s:
            new.add(reg(0))
        elif m == 'and' and ops[1].type == ARM64_OP_REG and reg(1) in s and ops[2].type == ARM64_OP_IMM and ops[2].imm & 0xFFFFFFFF in (0xFFFFFFF8, 0xFFFFFFF0):
            new.add(reg(0))
        elif m in ('add', 'sub') and ops[1].type == ARM64_OP_REG and reg(1) in s and ops[2].type == ARM64_OP_IMM:
            if m == 'add' and ops[2].imm in OFFSETS:
                found[i.address] = ('add', ops[2].imm)
            elif ops[2].imm > 0x20:
                notes.append((hex(i.address), i.mnemonic, i.op_str))
        elif m in ('add', 'sub', 'madd', 'csel') and any(o.type == ARM64_OP_REG and wide(i.reg_name(o.reg)) in s for o in ops[1:]):
            notes.append((hex(i.address), i.mnemonic, i.op_str))
        elif memory is not None:
            base = wide(i.reg_name(memory.mem.base))
            regs = [reg(n) for n, o in enumerate(ops) if o.type == ARM64_OP_REG]
            size = 8 if i.reg_name(ops[0].reg)[0] == 'x' else 4
            if base in s:
                if memory.mem.index:
                    notes.append((hex(i.address), i.mnemonic, i.op_str))
                elif memory.mem.disp in OFFSETS and size == 8 and m in ('ldr', 'str'):
                    found[i.address] = (m, memory.mem.disp)
            if base in ('sp', 'x29') and not memory.mem.index:
                for n, r in enumerate(regs[:2] if m in ('stp', 'ldp') else regs[:1]):
                    slot = (base, memory.mem.disp + n * size)
                    if m in ('str', 'stp', 'stur'):
                        s.discard(slot)
                        if r in s:
                            new.add(slot)
                    elif m in ('ldr', 'ldp', 'ldur') and slot in s:
                        new.add(r)
            elif m in ('str', 'stp', 'stur') and any(r in s for r in regs):
                notes.append((hex(i.address), i.mnemonic, i.op_str))
        s -= written
        if m in ('bl', 'blr', 'blraa', 'blraaz', 'blrab', 'blrabz'):
            passed = s & {'x%d' % r for r in range(8)}
            if passed:
                notes.append((hex(i.address), i.mnemonic, i.op_str, 'passes ' + ' '.join(sorted(passed))))
            s -= SCRATCH
        s |= new
        out = frozenset(s)
        target = next((o.imm for o in ops if o.type == ARM64_OP_IMM), None) if m in ('b', 'cbz', 'cbnz', 'tbz', 'tbnz') or m.startswith('b.') else None
        if m in ('tbz', 'tbnz'):
            target = ops[2].imm
        if target is not None:
            reach(index.get(target), out)
        if m in ('br', 'braa', 'brab', 'braaz', 'brabz'):
            pending.append(out)
        elif m not in ('b', 'ret', 'retab', 'retaa', 'brk', 'udf'):
            reach(k + 1, out)
    unseen = [i for k, i in enumerate(ins) if k not in state]
    return found, notes, ins, unseen


def main():
    write = '--write' in sys.argv
    arguments = [a for a in sys.argv[1:] if a != '--write']
    job = load(*arguments[:2])
    cache = Cache(job['cache'])
    for item in job['images']:
        path = item['out']
        if arguments[2:] and arguments[2] + '.arm' not in path:
            continue
        lib = Library(path, cache.by_path[item['path']])
        decoder = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
        decoder.detail = True
        decoder.skipdata = True
        uses, notes, doubts, kinds = {}, [], [], collections.Counter()
        for a, n, name in lib.code:
            if 'tsumugi_tail' in str(name):
                continue
            o = lib.offset(a)
            code = bytes(lib.data[o:o + n])
            starts = sorted({a} | {s for s in lib.starts if a <= s < a + n}) + [a + n]
            for lo, hi in zip(starts, starts[1:]):
                body = code[lo - a:hi - a]
                if b'\xd0\x3b\xd5' not in body:
                    continue
                loose = trace(decoder, body, lo, False)
                if not any(i.mnemonic == 'mrs' and 'tpidrro' in i.op_str.lower() for i in loose[2]):
                    continue
                tight = trace(decoder, body, lo, True)
                if loose[0] != tight[0]:
                    doubts.append((hex(lo), {hex(k): v for k, v in loose[0].items() if k not in tight[0]}))
                uses.update(loose[0])
                notes += loose[1]
        for a, (kind, value) in uses.items():
            kinds[kind, value // 8] += 1
            o = lib.offset(a)
            word = struct.unpack_from('<I', lib.data, o)[0]
            unit = 1 if kind == 'add' else 1 << (word >> 30)
            assert ((word >> 10) & 0xFFF) * unit == value, hex(a)
            struct.pack_into('<I', lib.data, o, word + ((MOVE * 8 // unit) << 10))
        print(path.split('/')[-1], len(uses), 'uses', dict(kinds), len(doubts), 'only on some paths')
        if write:
            open(path, 'wb').write(lib.data)


if __name__ == '__main__':
    main()
