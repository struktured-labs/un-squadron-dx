#!/usr/bin/env python3
"""Build U.N. Squadron DX ROMs and patches (rumble, Gamer forced, DX extras: performance, cargo skip, L/R cycling).

usage: python3 tools/build.py [STOCK_ROM] [--fastrom-bps PATH]

Default stock ROM: roms/U.N. Squadron (USA).sfc
FastROM BPS (Vitor Vilela, not shipped): FASTROM_BPS, --fastrom-bps, or
roms/fastrom-v1.0-vitorvilela.bps / roms/un-squadron.bps

Published patches go in patches/ (apply to FastROM, or SlowROM rumble-only to stock).
Combined stock-to-FastROM+rumble patches are written only to build/patches/ for
local use; they are not published (FastROM is third-party and unlicensed).
"""
import hashlib, os, shutil, subprocess, sys, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
import bps

STOCK_CRC = 0x231F0F67
FASTROM_CRC = 0x25BDAF1F
ASAR = os.environ.get('ASAR') or shutil.which('asar') or os.path.join(ROOT, 'tools', 'bin', 'asar')


def crc(d): return zlib.crc32(d) & 0xFFFFFFFF


def fix_checksum(d):
    d = bytearray(d)
    d[0x7FDC:0x7FE0] = b'\xff\xff\x00\x00'
    s = sum(d) & 0xFFFF
    d[0x7FDC:0x7FDE] = (s ^ 0xFFFF).to_bytes(2, 'little')
    d[0x7FDE:0x7FE0] = s.to_bytes(2, 'little')
    return bytes(d)


def expand_2mb(d):
    if len(d) >= 0x200000:
        return d
    out = bytearray(d) + bytearray(0x200000 - len(d))
    out[0x7FD7] = 0x0B  # 2 MB LoROM (FastROM banks $80-$BF)
    return fix_checksum(bytes(out))


def asar(base, out, asms=('rumble.asm',), defs=()):
    """Assemble asm/<name> files (in order) onto `base`; write `out` (checksum fixed) and return its bytes."""
    tmp = out + '.tmp'
    open(tmp, 'wb').write(base)
    for a in asms:
        r = subprocess.run([ASAR] + ['-D' + x for x in defs] + ['--no-title-check', '--fix-checksum=off', os.path.join(ROOT, 'asm', a), tmp], capture_output=True, text=True)
        sys.stdout.write(r.stdout)
        if r.returncode:
            sys.stderr.write(r.stdout + r.stderr)
            os.remove(tmp)
            sys.exit('asar failed on ' + a)
    d = fix_checksum(open(tmp, 'rb').read())
    os.remove(tmp)
    open(out, 'wb').write(d)
    return d


def ips(src, dst):
    assert len(dst) >= len(src)
    def same(k): return k < len(src) and src[k] == dst[k]
    out = bytearray(b'PATCH')
    i = 0
    while i < len(dst):
        if same(i) or (i >= len(src) and dst[i] == 0):
            i += 1
            continue
        j = i
        while j < len(dst) and j - i < 0xFFFF and (not (same(j) or (j >= len(src) and dst[j] == 0)) or (j + 1 < len(dst) and not (same(j + 1) or (j + 1 >= len(src) and dst[j + 1] == 0)) and j + 2 < len(dst))):
            j += 1
        off = i
        if off == 0x454F46:  # "EOF" offset: start one byte earlier
            off -= 1
        chunk = dst[off:j]
        out += off.to_bytes(3, 'big') + len(chunk).to_bytes(2, 'big') + chunk
        i = j
    if len(dst) > len(src):
        last = len(dst) - 1
        out += last.to_bytes(3, 'big') + (1).to_bytes(2, 'big') + dst[last:last+1]
    out += b'EOF'
    return bytes(out)


def apply_ips(src, p):
    d = bytearray(src)
    i = 5
    while p[i:i + 3] != b'EOF':
        off = int.from_bytes(p[i:i + 3], 'big'); n = int.from_bytes(p[i + 3:i + 5], 'big'); i += 5
        if n == 0:
            rl = int.from_bytes(p[i:i + 2], 'big')
            if off + rl > len(d): d.extend(bytearray(off + rl - len(d)))
            d[off:off + rl] = p[i + 2:i + 3] * rl; i += 3
        else:
            if off + n > len(d): d.extend(bytearray(off + n - len(d)))
            d[off:off + n] = p[i:i + n]; i += n
    return bytes(d)


def vlq(n):
    out = bytearray()
    while True:
        x = n & 0x7F; n >>= 7
        if n == 0:
            out.append(0x80 | x); return bytes(out)
        out.append(x); n -= 1


def make_bps(src, dst):
    out = bytearray(b'BPS1') + vlq(len(src)) + vlq(len(dst)) + vlq(0)
    i = 0
    while i < len(dst):
        j = i
        if i < len(src) and src[i] == dst[i]:
            while j < len(dst) and j < len(src) and src[j] == dst[j]: j += 1
            out += vlq(((j - i - 1) << 2) | 0)
        else:
            while j < len(dst) and not (j < len(src) and src[j] == dst[j] and j + 1 < len(dst) and j + 1 < len(src) and src[j + 1] == dst[j + 1]): j += 1
            out += vlq(((j - i - 1) << 2) | 1) + dst[i:j]
        i = j
    out += crc(src).to_bytes(4, 'little') + crc(dst).to_bytes(4, 'little')
    out += crc(bytes(out)).to_bytes(4, 'little')
    return bytes(out)


def emit(name, src, dst, subdir='patches'):
    p = ips(src, dst); b = make_bps(src, dst)
    assert apply_ips(src, p) == dst and bps.apply(src, b) == dst
    d = os.path.join(ROOT, subdir)
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, name + '.ips'), 'wb').write(p)
    open(os.path.join(d, name + '.bps'), 'wb').write(b)
    print('  %s/%s.ips (%d B)  .bps (%d B)' % (subdir, name, len(p), len(b)))


def find_fastrom_bps():
    env = os.environ.get('FASTROM_BPS')
    if env:
        return env
    args = sys.argv[1:]
    if '--fastrom-bps' in args:
        i = args.index('--fastrom-bps')
        if i + 1 >= len(args):
            sys.exit('--fastrom-bps needs a path')
        return args[i + 1]
    for name in ('fastrom-v1.0-vitorvilela.bps', 'un-squadron.bps'):
        cand = os.path.join(ROOT, 'roms', name)
        if os.path.isfile(cand):
            return cand
    sys.exit('Vitor Vilela FastROM BPS not found. Download un-squadron.bps from\n'
             'https://github.com/VitorVilela7/fastrom/releases/tag/v1.40\n'
             'and pass --fastrom-bps PATH or place it at roms/un-squadron.bps')


def stock_path():
    args = [a for a in sys.argv[1:] if a != '--fastrom-bps']
    # drop the value that follows --fastrom-bps as well
    raw = sys.argv[1:]
    out = []
    skip = False
    for a in raw:
        if skip:
            skip = False
            continue
        if a == '--fastrom-bps':
            skip = True
            continue
        out.append(a)
    return out[0] if out else os.path.join(ROOT, 'roms', 'U.N. Squadron (USA).sfc')



# "Gamer forced": four sites that make $7EFFD6 / $B0 always 3 (GAMER difficulty).
# Same bytes as rivalmage's U.N. Squadron (USA) (FastROM, Gamer forced).sfc vs FastROM (CRC 825C4169).
GAMER_PATCHES = [
    (0x315E, bytes.fromhex('AFD6FF7E'), bytes.fromhex('A903EAEA')),  # $00:B15E LDA $7EFFD6 -> LDA #$03
    (0x423F, bytes.fromhex('29'),       bytes.fromhex('A9')),         # $00:C23F AND #$03 -> LDA #$03
    (0x4258, bytes.fromhex('29'),       bytes.fromhex('A9')),         # $00:C258 AND #$03 -> LDA #$03
    (0x4431, bytes.fromhex('AFD6FF7E'), bytes.fromhex('A903EAEA')),  # $00:C431 LDA $7EFFD6 -> LDA #$03
]
GAMER_FASTROM_CRC = 0x825C4169


def apply_gamer(d):
    d = bytearray(d)
    for off, old, new in GAMER_PATCHES:
        if d[off:off + len(old)] != old:
            sys.exit('gamer patch site $%06X: expected %s, found %s' % (off, old.hex(), d[off:off + len(old)].hex()))
        d[off:off + len(new)] = new
    return fix_checksum(bytes(d))


def main():
    stock = open(stock_path(), 'rb').read()
    if len(stock) % 0x8000 == 512: stock = stock[512:]
    if crc(stock) != STOCK_CRC: sys.exit('stock ROM CRC32 %08X != %08X' % (crc(stock), STOCK_CRC))
    fbps = find_fastrom_bps()
    fast = bps.apply(stock, open(fbps, 'rb').read())
    if crc(fast) != FASTROM_CRC:
        sys.exit('FastROM ROM CRC32 %08X != %08X (check the BPS from VitorVilela7/fastrom v1.40)' % (crc(fast), FASTROM_CRC))
    os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)
    os.makedirs(os.path.join(ROOT, 'patches'), exist_ok=True)
    os.makedirs(os.path.join(ROOT, 'build', 'patches'), exist_ok=True)
    fr = asar(fast, os.path.join(ROOT, 'build', 'un-squadron-fastrom-rumble.sfc'))
    sr = asar(stock, os.path.join(ROOT, 'build', 'un-squadron-rumble-slowrom.sfc'))
    emit('un-squadron-rumble_for-fastrom', fast, fr)
    emit('un-squadron-rumble-slowrom_for-stock', stock, sr)
    # Combined FastROM+rumble-from-stock: local only (FastROM is third-party, no license).
    emit('un-squadron-fastrom-rumble_for-stock', stock, fr, subdir='build/patches')
    # Gamer-forced + FastROM + rumble: the same 4-site difficulty force, applied to the rumble ROM
    # (sites are disjoint from the rumble hooks). Also emit the FastROM-only Gamer patch.
    gf_fast = apply_gamer(fast)
    if crc(gf_fast) != GAMER_FASTROM_CRC:
        sys.exit('FastROM+Gamer CRC %08X != %08X (rivalmage original)' % (crc(gf_fast), GAMER_FASTROM_CRC))
    gf = apply_gamer(fr)
    open(os.path.join(ROOT, 'build', 'un-squadron-fastrom-gamer-rumble.sfc'), 'wb').write(gf)
    emit('un-squadron-gamer-rumble_for-fastrom', fast, gf)
    emit('un-squadron-gamer_for-fastrom', fast, gf_fast)
    emit('un-squadron-fastrom-gamer-rumble_for-stock', stock, gf, subdir='build/patches')
    # DX extras layer ("opt"): performance pass (asm/opt.asm), convoy-mission skip (asm/cargoskip.asm) and the
    # options layer (asm/lrsel.asm: LR CHANGE default ON, FIRE MODE, RUMBLE rows), the DX default controls (asm/dxdefaults.asm)
    # and the Mickey tweaks (asm/mickey.asm: 4.00 s recovery at 3 HP, Mickey-only reload barrels). Disjoint from rumble and the Gamer sites.
    EXTRAS = ('opt.asm', 'cargoskip.asm', 'dxdefaults.asm', 'lrsel.asm', 'mickey.asm', 'quips.asm', 'mccoy.asm', 'debrief.asm', 'convoy.asm')
    fast2 = expand_2mb(fast)
    fo = asar(fast2, os.path.join(ROOT, 'build', 'un-squadron-fastrom-opt.sfc'), EXTRAS)
    # RUMBLE_ROW: the options screen gets a RUMBLE ON/OFF row and rumble.asm honours it (default ON)
    fro = asar(fast2, os.path.join(ROOT, 'build', 'un-squadron-fastrom-rumble-opt.sfc'), ('rumble.asm',) + EXTRAS, defs=('RUMBLE_ROW=1',))
    # Equivalence references (tools/equiv.sh): the same ROMs with only the DX default controls, none of the speed
    # work / options rows / fire mode, so every difference seen in a replay is the performance layer.
    os.makedirs(os.path.join(ROOT, 'build', 'ref'), exist_ok=True)
    ref_f = asar(fast, os.path.join(ROOT, 'build', 'ref', 'fastrom-defaults.sfc'), ('dxdefaults.asm',))
    ref_fr = asar(fast, os.path.join(ROOT, 'build', 'ref', 'fastrom-rumble-defaults.sfc'), ('rumble.asm', 'dxdefaults.asm'))
    open(os.path.join(ROOT, 'build', 'ref', 'fastrom-gamer-rumble-defaults.sfc'), 'wb').write(apply_gamer(ref_fr))
    gfo = apply_gamer(fro)
    open(os.path.join(ROOT, 'build', 'un-squadron-fastrom-gamer-rumble-opt.sfc'), 'wb').write(gfo)
    flr = asar(fast, os.path.join(ROOT, 'build', 'un-squadron-fastrom-lrsel.sfc'), ('lrsel.asm',))
    emit('un-squadron-opt_for-fastrom', fast, fo)
    emit('un-squadron-rumble-opt_for-fastrom', fast, fro)
    emit('un-squadron-gamer-rumble-opt_for-fastrom', fast, gfo)
    emit('un-squadron-lrsel_for-fastrom', fast, flr)
    emit('un-squadron-fastrom-rumble-opt_for-stock', stock, fro, subdir='build/patches')
    emit('un-squadron-fastrom-gamer-rumble-opt_for-stock', stock, gfo, subdir='build/patches')
    for n, d in (('build/un-squadron-fastrom-rumble.sfc', fr),
                 ('build/un-squadron-rumble-slowrom.sfc', sr),
                 ('build/un-squadron-fastrom-gamer-rumble.sfc', gf),
                 ('build/un-squadron-fastrom-opt.sfc', fo),
                 ('build/un-squadron-fastrom-rumble-opt.sfc', fro),
                 ('build/un-squadron-fastrom-gamer-rumble-opt.sfc', gfo),
                 ('build/un-squadron-fastrom-lrsel.sfc', flr)):
        print('  %s CRC32 %08X SHA256 %s' % (n, crc(d), hashlib.sha256(d).hexdigest()))


if __name__ == '__main__':
    main()
