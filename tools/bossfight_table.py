#!/usr/bin/env python3
"""Tables from tools/bossfight.sh output (test/bossfight.lua frames.csv).

usage: bossfight_table.py OUTROOT [--normal c1,c2,..] [--gamer c1,c2,..] [--win 600]

Per scene and config:
  lag %       lag NMIs / all NMIs (a lag NMI = a 60 Hz frame on which the game did not finish its frame)
  p95 / max   CPU load per game frame, as a fraction of one 60 Hz frame (> 1.0 = that game frame lagged)
  streak      longest run of CONSECUTIVE lag frames (60 Hz frames with no new game frame)
  slow run    longest run of consecutive game frames that each lagged, in game frames
Scenes: the whole stage (start -> clear + 400 game frames, or the 12,000 game-frame cap), and the worst WIN-frame
window by the reference (first) config's lag, measured on the same game frames in every config (the replay is keyed
to game frames, and the state hashes prove every build plays the same game).
"""
import csv, os, sys

STAGE = {0: '00', 1: '02', 2: '03', 3: '04', 4: '05', 5: '07', 6: '06', 7: '01', 8: '08', 9: '0A', 10: '09'}
NAME = {0: 'stage 1 + tank boss', 1: 'dome fortress', 2: 'armored train', 3: 'stealth bomber', 4: 'laser cave',
        5: 'gunship', 6: 'battleship', 7: 'flying wing', 8: 'sky fighters', 9: 'SUBMARINE', 10: 'convoy'}


def load(path):
    rows = []
    with open(path) as f:
        for r in csv.DictReader(f):
            rows.append((int(r['gf']), int(r['lag']), float(r['load']), int(r['h'])))
    return rows


def stats(rows):
    if not rows:
        return None
    lag = sum(r[1] for r in rows)
    nmis = len(rows) + lag
    ld = sorted(r[2] for r in rows if r[2] >= 0)
    p95 = ld[max(0, int(len(ld) * 0.95) - 1)] if ld else 0
    mx = ld[-1] if ld else 0
    streak = max(r[1] for r in rows)
    run = best = 0
    for r in rows:
        run = run + 1 if r[1] > 0 else 0
        best = max(best, run)
    return dict(pct=100.0 * lag / nmis, lag=lag, p95=p95, mx=mx, streak=streak, slow=best, n=len(rows))


def fmt(s):
    if s is None:
        return 'n/a'
    return '%.2f%% (%d) p95 %.2f max %.2f streak %d slow %d' % (s['pct'], s['lag'], s['p95'], s['mx'], s['streak'], s['slow'])


def short(s):
    if s is None:
        return 'n/a'
    return '%.2f%% · %.2f/%.2f · %d/%d' % (s['pct'], s['p95'], s['mx'], s['streak'], s['slow'])


def main():
    a = sys.argv[1:]
    root = a[0]
    opt = {'--normal': 'stock,fastrom,fastrom-rumble,opt', '--gamer': 'stock+gamer,gamer-rumble,gamer-opt', '--win': '600'}
    i = 1
    while i < len(a):
        opt[a[i]] = a[i + 1]
        i += 2
    win = int(opt['--win'])
    nodes = range(11)
    for group in ('--normal', '--gamer'):
        cfgs = opt[group].split(',')
        data = {}
        for c in cfgs:
            for n in nodes:
                p = os.path.join(root, c, 'n%d' % n, 'frames.csv')
                if os.path.exists(p):
                    data[c, n] = load(p)
        ref = cfgs[0]
        print('\n## %s  (cell: lag %% · load p95/max · streak/slow-run)' % ('NORMAL difficulty' if group == '--normal' else 'GAMER difficulty'))
        # replay identity
        for n in nodes:
            if (ref, n) not in data:
                continue
            hr = {r[0]: r[3] for r in data[ref, n] if r[3]}
            for c in cfgs[1:]:
                if (c, n) not in data:
                    continue
                hc = {r[0]: r[3] for r in data[c, n] if r[3]}
                common = sorted(set(hr) & set(hc))
                bad = [t for t in common if hr[t] != hc[t]]
                if bad or len(data[c, n]) != len(data[ref, n]):
                    print('  REPLAY MISMATCH node %d %s vs %s: first hash diff at gf %s, frames %d vs %d' % (
                        n, c, ref, bad[0] if bad else '-', len(data[c, n]), len(data[ref, n])))
        rank = []
        for n in nodes:
            if (ref, n) not in data:
                continue
            rows = data[ref, n]
            best, bi = -1, 0
            lags = [r[1] for r in rows]
            acc = sum(lags[:win])
            best, bi = acc, 0
            for j in range(win, len(lags)):
                acc += lags[j] - lags[j - win]
                if acc > best:
                    best, bi = acc, j - win + 1
            rank.append((best, n, bi))
        rank.sort(reverse=True)
        print('\n### Worst %d-game-frame window per stage, ranked by %s lag' % (win, ref))
        print('| stage (node) | game frames | ' + ' | '.join(cfgs) + ' |')
        print('|---|---|' + '---|' * len(cfgs))
        for _, n, bi in rank:
            cells = []
            for c in cfgs:
                rows = data.get((c, n))
                cells.append(short(stats(rows[bi:bi + win])) if rows else 'n/a')
            print('| %s %s (%d) | %d-%d | %s |' % (STAGE[n], NAME[n], n, bi + 1, bi + win, ' | '.join(cells)))
        print('\n### Whole stage incl. boss')
        print('| stage (node) | game frames | ' + ' | '.join(cfgs) + ' |')
        print('|---|---|' + '---|' * len(cfgs))
        for _, n, _ in rank:
            cells = [short(stats(data.get((c, n)))) for c in cfgs]
            print('| %s %s (%d) | %d | %s |' % (STAGE[n], NAME[n], n, len(data[ref, n]), ' | '.join(cells)))
        tot = {}
        for c in cfgs:
            allrows = [r for n in nodes for r in data.get((c, n), [])]
            tot[c] = stats(allrows)
        print('\nAll stages together: ' + '; '.join('%s %s' % (c, fmt(tot[c])) for c in cfgs))


if __name__ == '__main__':
    main()
