#!/usr/bin/env python3
"""Lag table from test/survey.lua runs: OUTROOT/<tag>/n<node>/script.log.
usage: lag_table.py OUTROOT tag... [--nodes 0,2,6,9]
'play' = 300-game-frame WIN windows while the stage runs (gameplay only); 'all' = SUMMARY (stage start to the stage
end check, including the stage-clear transition)."""
import sys, re, os
a = sys.argv[1:]
nodes = [0, 2, 6, 9]
if '--nodes' in a:
    i = a.index('--nodes'); nodes = [int(x) for x in a[i + 1].split(',')]; del a[i:i + 2]
root, tags = a[0], a[1:]
print('| node (stage) | ' + ' | '.join(tags) + ' |')
print('|---|' + '---|' * len(tags))
for n in nodes:
    row = []
    st = ''
    for t in tags:
        f = os.path.join(root, t, 'n%d' % n, 'script.log')
        txt = open(f, errors='replace').read()
        lag = fr = 0
        loads = []
        for m in re.finditer(r'WIN g\d+ lag (\d+) load ([\d.]+) p95 ([\d.]+) max ([\d.]+)', txt):
            lag += int(m.group(1)); fr += 300; loads.append(float(m.group(3)))
        s = re.search(r'SUMMARY bot \S+ node \d+ stage (\w+) gf \d+ nmi (\d+) lag (\d+) \(([\d.]+)%\)', txt)
        ld = re.search(r'LOAD mean ([\d.]+) p95 ([\d.]+)', txt)
        st = s.group(1)
        row.append('%.2f%% play / %s%% all, load %s (p95 %s)' % (100.0 * lag / (fr + lag), s.group(4), ld.group(1), ld.group(2)))
    print('| %d (%s) | ' % (n, st) + ' | '.join(row) + ' |')
