#!/usr/bin/env python3
"""Tiny 65816 disassembler + exec-count profiler for LoROM SNES images (research tool).

  dis65816.py dis  ROM [CDL] START END        disassemble (SNES addresses, e.g. 008127 80A000)
  dis65816.py prof ROM CDL EXEC [N]           top routines by estimated CPU cycles

CDL = Mesen2 SNES CDL dump (1 byte per ROM byte: 1 code, 2 data, 4 jump target, 8 sub entry,
0x10 X8, 0x20 M8). EXEC = "offset count" lines from emu.getAccessCounters(execCount) (every byte of an
executed instruction is counted; we use the opcode byte).
Cycle estimate = documented base cycles (+1 per 16-bit operand byte for M/X sensitive ops). Memory
speed (FastROM/SlowROM, WRAM 8 clocks) is ignored: good for ranking, not for absolute timing.
"""
import sys

MODES = {
    'imp': 0, 'acc': 0, 'imm8': 1, 'immM': -1, 'immX': -2, 'dp': 1, 'dpx': 1, 'dpy': 1, 'idp': 1, 'idpx': 1,
    'idpy': 1, 'ildp': 1, 'ildpy': 1, 'abs': 2, 'absx': 2, 'absy': 2, 'iabs': 2, 'iabsx': 2, 'ilabs': 2,
    'long': 3, 'longx': 3, 'sr': 1, 'isry': 1, 'rel': 1, 'rell': 2, 'bm': 2,
}
# opcode -> (mnemonic, mode, base cycles)
T = {}
def op(code, m, mode, cyc): T[code] = (m, mode, cyc)
_grp = [  # ORA AND EOR ADC STA LDA CMP SBC share the 01/03/05/... pattern
    ('ora', 0x00), ('and', 0x20), ('eor', 0x40), ('adc', 0x60), ('sta', 0x80), ('lda', 0xA0), ('cmp', 0xC0), ('sbc', 0xE0)]
for m, b in _grp:
    op(b | 0x01, m, 'idpx', 6); op(b | 0x03, m, 'sr', 4); op(b | 0x05, m, 'dp', 3); op(b | 0x07, m, 'ildp', 6)
    if m != 'sta': op(b | 0x09, m, 'immM', 2)
    op(b | 0x0D, m, 'abs', 4); op(b | 0x0F, m, 'long', 5); op(b | 0x11, m, 'idpy', 5); op(b | 0x12, m, 'idp', 5)
    op(b | 0x13, m, 'isry', 7); op(b | 0x15, m, 'dpx', 4); op(b | 0x17, m, 'ildpy', 6); op(b | 0x19, m, 'absy', 4)
    op(b | 0x1D, m, 'absx', 4); op(b | 0x1F, m, 'longx', 5)
op(0x89, 'bit', 'immM', 2)
for c, m, mode, cy in [
    (0x00, 'brk', 'imm8', 8), (0x02, 'cop', 'imm8', 8), (0x04, 'tsb', 'dp', 5), (0x06, 'asl', 'dp', 5), (0x08, 'php', 'imp', 3),
    (0x0A, 'asl', 'acc', 2), (0x0B, 'phd', 'imp', 4), (0x0C, 'tsb', 'abs', 6), (0x0E, 'asl', 'abs', 6), (0x10, 'bpl', 'rel', 2),
    (0x14, 'trb', 'dp', 5), (0x16, 'asl', 'dpx', 6), (0x18, 'clc', 'imp', 2), (0x1A, 'inc', 'acc', 2), (0x1B, 'tcs', 'imp', 2),
    (0x1C, 'trb', 'abs', 6), (0x1E, 'asl', 'absx', 7), (0x20, 'jsr', 'abs', 6), (0x22, 'jsl', 'long', 8), (0x24, 'bit', 'dp', 3),
    (0x26, 'rol', 'dp', 5), (0x28, 'plp', 'imp', 4), (0x2A, 'rol', 'acc', 2), (0x2B, 'pld', 'imp', 5), (0x2C, 'bit', 'abs', 4),
    (0x2E, 'rol', 'abs', 6), (0x30, 'bmi', 'rel', 2), (0x34, 'bit', 'dpx', 4), (0x36, 'rol', 'dpx', 6), (0x38, 'sec', 'imp', 2),
    (0x3A, 'dec', 'acc', 2), (0x3B, 'tsc', 'imp', 2), (0x3C, 'bit', 'absx', 4), (0x3E, 'rol', 'absx', 7), (0x40, 'rti', 'imp', 6),
    (0x42, 'wdm', 'imm8', 2), (0x44, 'mvp', 'bm', 7), (0x46, 'lsr', 'dp', 5), (0x48, 'pha', 'imp', 3), (0x4A, 'lsr', 'acc', 2),
    (0x4B, 'phk', 'imp', 3), (0x4C, 'jmp', 'abs', 3), (0x4E, 'lsr', 'abs', 6), (0x50, 'bvc', 'rel', 2), (0x54, 'mvn', 'bm', 7),
    (0x56, 'lsr', 'dpx', 6), (0x58, 'cli', 'imp', 2), (0x5A, 'phy', 'imp', 3), (0x5B, 'tcd', 'imp', 2), (0x5C, 'jml', 'long', 4),
    (0x5E, 'lsr', 'absx', 7), (0x60, 'rts', 'imp', 6), (0x62, 'per', 'rell', 6), (0x64, 'stz', 'dp', 3), (0x66, 'ror', 'dp', 5),
    (0x68, 'pla', 'imp', 4), (0x6A, 'ror', 'acc', 2), (0x6B, 'rtl', 'imp', 6), (0x6C, 'jmp', 'iabs', 5), (0x6E, 'ror', 'abs', 6),
    (0x70, 'bvs', 'rel', 2), (0x74, 'stz', 'dpx', 4), (0x76, 'ror', 'dpx', 6), (0x78, 'sei', 'imp', 2), (0x7A, 'ply', 'imp', 4),
    (0x7B, 'tdc', 'imp', 2), (0x7C, 'jmp', 'iabsx', 6), (0x7E, 'ror', 'absx', 7), (0x80, 'bra', 'rel', 3), (0x82, 'brl', 'rell', 4),
    (0x84, 'sty', 'dp', 3), (0x86, 'stx', 'dp', 3), (0x88, 'dey', 'imp', 2), (0x8A, 'txa', 'imp', 2), (0x8B, 'phb', 'imp', 3),
    (0x8C, 'sty', 'abs', 4), (0x8E, 'stx', 'abs', 4), (0x90, 'bcc', 'rel', 2), (0x94, 'sty', 'dpx', 4), (0x96, 'stx', 'dpy', 4),
    (0x98, 'tya', 'imp', 2), (0x9A, 'txs', 'imp', 2), (0x9B, 'txy', 'imp', 2), (0x9C, 'stz', 'abs', 4), (0x9E, 'stz', 'absx', 5),
    (0xA0, 'ldy', 'immX', 2), (0xA2, 'ldx', 'immX', 2), (0xA4, 'ldy', 'dp', 3), (0xA6, 'ldx', 'dp', 3), (0xA8, 'tay', 'imp', 2),
    (0xAA, 'tax', 'imp', 2), (0xAB, 'plb', 'imp', 4), (0xAC, 'ldy', 'abs', 4), (0xAE, 'ldx', 'abs', 4), (0xB0, 'bcs', 'rel', 2),
    (0xB4, 'ldy', 'dpx', 4), (0xB6, 'ldx', 'dpy', 4), (0xB8, 'clv', 'imp', 2), (0xBA, 'tsx', 'imp', 2), (0xBB, 'tyx', 'imp', 2),
    (0xBC, 'ldy', 'absx', 4), (0xBE, 'ldx', 'absy', 4), (0xC0, 'cpy', 'immX', 2), (0xC2, 'rep', 'imm8', 3), (0xC4, 'cpy', 'dp', 3),
    (0xC6, 'dec', 'dp', 5), (0xC8, 'iny', 'imp', 2), (0xCA, 'dex', 'imp', 2), (0xCB, 'wai', 'imp', 3), (0xCC, 'cpy', 'abs', 4),
    (0xCE, 'dec', 'abs', 6), (0xD0, 'bne', 'rel', 2), (0xD4, 'pei', 'dp', 6), (0xD6, 'dec', 'dpx', 6), (0xD8, 'cld', 'imp', 2),
    (0xDA, 'phx', 'imp', 3), (0xDB, 'stp', 'imp', 3), (0xDC, 'jml', 'ilabs', 6), (0xDE, 'dec', 'absx', 7), (0xE0, 'cpx', 'immX', 2),
    (0xE2, 'sep', 'imm8', 3), (0xE4, 'cpx', 'dp', 3), (0xE6, 'inc', 'dp', 5), (0xE8, 'inx', 'imp', 2), (0xEA, 'nop', 'imp', 2),
    (0xEB, 'xba', 'imp', 3), (0xEC, 'cpx', 'abs', 4), (0xEE, 'inc', 'abs', 6), (0xF0, 'beq', 'rel', 2), (0xF4, 'pea', 'abs', 5),
    (0xF6, 'inc', 'dpx', 6), (0xF8, 'sed', 'imp', 2), (0xFA, 'plx', 'imp', 4), (0xFB, 'xce', 'imp', 2), (0xFC, 'jsr', 'iabsx', 8),
    (0xFE, 'inc', 'absx', 7)]:
    op(c, m, mode, cy)
assert len(T) == 256, len(T)
XOPS = {'ldx', 'ldy', 'stx', 'sty', 'cpx', 'cpy', 'phx', 'phy', 'plx', 'ply', 'inx', 'iny', 'dex', 'dey'}
NOM = {'jsr', 'jsl', 'jmp', 'jml', 'bra', 'brl', 'bpl', 'bmi', 'bvc', 'bvs', 'bcc', 'bcs', 'bne', 'beq', 'rep', 'sep',
       'php', 'plp', 'phk', 'phb', 'plb', 'phd', 'pld', 'pea', 'pei', 'per', 'rts', 'rtl', 'rti', 'brk', 'cop', 'wai', 'stp',
       'xce', 'tcs', 'tsc', 'tcd', 'tdc', 'txs', 'tsx', 'clc', 'sec', 'cli', 'sei', 'cld', 'sed', 'clv', 'nop', 'wdm',
       'mvn', 'mvp', 'xba', 'txy', 'tyx'}


def off2snes(o): return ((o >> 15) << 16) | 0x8000 | (o & 0x7FFF)
def snes2off(a): return ((a >> 16) & 0x7F) * 0x8000 + (a & 0x7FFF)


def length(opc, m8, x8):
    mode = T[opc][1]
    n = MODES[mode]
    if n == -1: n = 1 if m8 else 2
    if n == -2: n = 1 if x8 else 2
    return 1 + n


def cycles(opc, m8, x8):
    m, mode, c = T[opc]
    if m in XOPS:
        return c + (0 if x8 else 1) if mode not in ('imp',) or m in ('phx', 'phy', 'plx', 'ply') else c
    if m in NOM: return c
    if m in ('tax', 'tay', 'txa', 'tya'): return c
    if mode == 'acc': return c
    rmw = m in ('asl', 'lsr', 'rol', 'ror', 'inc', 'dec', 'tsb', 'trb')
    return c + (0 if m8 else (2 if rmw else 1))


def fmt(rom, o, m8, x8):
    a = off2snes(o)
    opc = rom[o]
    m, mode, _ = T[opc]
    L = length(opc, m8, x8)
    b = rom[o + 1:o + L]
    v = int.from_bytes(b, 'little') if b else 0
    if mode in ('rel',):
        t = (a & 0xFF0000) | ((a + 2 + (v - 256 if v > 127 else v)) & 0xFFFF); s = '$%04X' % (t & 0xFFFF)
    elif mode == 'rell':
        t = (a & 0xFF0000) | ((a + 3 + (v - 65536 if v > 32767 else v)) & 0xFFFF); s = '$%04X' % (t & 0xFFFF)
    elif mode in ('imm8', 'immM', 'immX'): s = '#$%0*X' % (2 * (L - 1), v)
    elif mode == 'bm': s = '$%02X,$%02X' % (b[1], b[0])
    else:
        w = 2 * (L - 1)
        s = {'imp': '', 'acc': 'a', 'dp': '$%02X', 'dpx': '$%02X,x', 'dpy': '$%02X,y', 'idp': '($%02X)', 'idpx': '($%02X,x)',
             'idpy': '($%02X),y', 'ildp': '[$%02X]', 'ildpy': '[$%02X],y', 'abs': '$%04X', 'absx': '$%04X,x', 'absy': '$%04X,y',
             'iabs': '($%04X)', 'iabsx': '($%04X,x)', 'ilabs': '[$%04X]', 'long': '$%06X', 'longx': '$%06X,x', 'sr': '$%02X,s',
             'isry': '($%02X,s),y'}[mode]
        s = s % v if '%' in s else s
    return L, '%02X:%04X  %-12s %s %s' % (a >> 16, a & 0xFFFF, ' '.join('%02X' % x for x in rom[o:o + L]), m, s)


def disasm(rom, cdl, start, end, m8=True, x8=True):
    o, e = snes2off(start), snes2off(end)
    out = []
    while o < e:
        if cdl is not None and cdl[o] & 1:
            m8 = bool(cdl[o] & 0x20); x8 = bool(cdl[o] & 0x10)
        opc = rom[o]
        L, s = fmt(rom, o, m8, x8)
        tag = ''
        if cdl is not None:
            f = cdl[o]
            tag = ('S' if f & 8 else ' ') + ('J' if f & 4 else ' ') + ('c' if f & 1 else ('d' if f & 2 else '?')) + (' m8' if m8 else ' m16') + (' x8' if x8 else ' x16')
        out.append('%-48s ;%s' % (s, tag))
        m = T[opc][0]
        if m == 'rep': v = rom[o + 1]; m8 = m8 and not (v & 0x20); x8 = x8 and not (v & 0x10)
        if m == 'sep': v = rom[o + 1]; m8 = m8 or bool(v & 0x20); x8 = x8 or bool(v & 0x10)
        o += L
    return out


def prof(rom, cdl, execf, n=40, extra=()):
    cnt = {}
    for line in open(execf):
        a, c = line.split()
        cnt[int(a, 16)] = int(c)
    # instruction starts: walk code runs; an instruction start has cdl code bit and is reached by sweeping
    starts = {}
    o = 0
    N = len(rom)
    while o < N:
        if not (cdl[o] & 1) or o not in cnt:
            o += 1
            continue
        m8 = bool(cdl[o] & 0x20); x8 = bool(cdl[o] & 0x10)
        L = length(rom[o], m8, x8)
        starts[o] = (cnt[o], cycles(rom[o], m8, x8))
        o += L
    # attribute to nearest preceding sub entry point
    entries = sorted(set(i for i in range(N) if cdl[i] & 8) | set(extra))
    import bisect
    rout = {}
    total = 0
    for o, (c, cy) in starts.items():
        k = bisect.bisect_right(entries, o) - 1
        e = entries[k] if k >= 0 else 0
        r = rout.setdefault(e, [0, 0, o, o])
        r[0] += c * cy; r[1] += c; r[2] = min(r[2], o); r[3] = max(r[3], o)
        total += c * cy
    return total, sorted(rout.items(), key=lambda kv: -kv[1][0])[:n], starts


def main():
    a = sys.argv[1:]
    rom = open(a[1], 'rb').read()
    if a[0] == 'dis':
        cdl = open(a[2], 'rb').read() if len(a) > 4 else None
        s, e = (int(a[3], 16), int(a[4], 16)) if cdl else (int(a[2], 16), int(a[3], 16))
        print('\n'.join(disasm(rom, cdl, s, e)))
    elif a[0] == 'prof':
        cdl = open(a[2], 'rb').read()
        # extra region starts: ADDR[=name] (SNES hex). Code entered by JML/JSL that the CDL does not flag as a
        # subroutine entry would otherwise be charged to whatever entry precedes it in ROM order.
        names = {}
        for x in a[5:]:
            ad, _, nm = x.partition('=')
            names[snes2off(int(ad, 16))] = nm
        total, top, _ = prof(rom, cdl, a[3], int(a[4]) if len(a) > 4 else 40, names.keys())
        print('total est cycles %d' % total)
        for e, (cy, ins, lo, hi) in top:
            print('%06X  %5.1f%%  cyc %11d  ins %10d  span %06X-%06X  %s' % (off2snes(e), 100.0 * cy / total, cy, ins, off2snes(lo), off2snes(hi), names.get(e, '')))


if __name__ == '__main__':
    main()
