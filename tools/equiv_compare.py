#!/usr/bin/env python3
"""Compare two test/equiv.lua runs (A = reference build, B = candidate).

usage: equiv_compare.py DIR_A DIR_B
Reports the first game frame where low WRAM ($0000-$1FFF) differs outside the documented don't-care set, the
differing addresses, and the same for the full-WRAM checkpoints.
Don't-care (dead scratch / below-stack garbage, see README "Performance / equivalence"):
  $0020-$002F  DP scratch rewritten before any read by every routine that uses it (test/liveness.lua)
  $0100-$02FF  unused stack bytes (below the live stack pointer of each task) - reported separately, see --stack
High WRAM $7EF800-$7EF8FF (full checkpoints) is the DX private state (rumble, options rows, cargo-skip counters):
  the reference ROM has none of the options code, so those bytes are expected to differ and are ignored.
"""
import sys, os, glob
A, B = sys.argv[1], sys.argv[2]
SKIP = set(range(0x20, 0x30))
STACK = range(0x100, 0x300)
FR = 0x2000
a = open(os.path.join(A, 'lowram.bin'), 'rb').read()
b = open(os.path.join(B, 'lowram.bin'), 'rb').read()
n = min(len(a), len(b)) // FR
print('frames: A %d B %d compared %d' % (len(a) // FR, len(b) // FR, n))
first = None
stackdiff = 0
counts = {}
for f in range(n):
    x, y = a[f * FR:(f + 1) * FR], b[f * FR:(f + 1) * FR]
    if x == y:
        continue
    diffs = [i for i in range(FR) if x[i] != y[i] and i not in SKIP]
    st = [i for i in diffs if i in STACK]
    other = [i for i in diffs if i not in STACK]
    if st:
        stackdiff += 1
    for i in other:
        counts[i] = counts.get(i, 0) + 1
    if other and first is None:
        first = f
        print('FIRST non-scratch difference at recorded frame %d: %s' % (f, ' '.join('%04X:%02X/%02X' % (i, x[i], y[i]) for i in other[:24])))
print('frames with stack-area-only differences: %d' % stackdiff)
if counts:
    top = sorted(counts.items(), key=lambda kv: -kv[1])[:30]
    print('addresses differing (frames):', ' '.join('%04X:%d' % kv for kv in top))
    print('RESULT: DIFFERENT (%d addresses)' % len(counts))
else:
    print('RESULT: low WRAM identical on all %d frames (outside $20-$2F scratch and $0100-$02FF stack)' % n)
fa = sorted(glob.glob(os.path.join(A, 'full_*.bin')))
fd = 0
for f in fa:
    g = os.path.join(B, os.path.basename(f))
    if not os.path.exists(g):
        continue
    x, y = open(f, 'rb').read(), open(g, 'rb').read()
    d = [i for i in range(len(x)) if x[i] != y[i] and i >= 0x2000 and not (0xF800 <= i < 0xF900)]
    if d:
        fd += 1
        if fd <= 3:
            print('full %s: %d high-WRAM diffs: %s' % (os.path.basename(f), len(d), ' '.join('%05X' % i for i in d[:16])))
print('full checkpoints: %d compared, %d with high-WRAM ($2000+) differences' % (len(fa), fd))
