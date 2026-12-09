#!/bin/bash
# usage: tools/test_cargoskip.sh ROM [OUTROOT]   - headless cargo-skip tests (test/cargoskip.lua), all cases in parallel
# Prints PASS/FAIL per case, the first FAIL lines, and compares the skip reward with a legitimate full clear.
set -u
ROM=$1; OUT=${2:-tmp/cargoskip}
CASES="skip cancel legit tap stage attract"
for c in $CASES; do ( UNS_CASE=$c UNS_BOT=heavy UNS_RAM=AllZeros tools/run_mesen.sh "$ROM" test/cargoskip.lua $OUT/$c 1500 >/dev/null 2>&1 ) & done
wait
rc=0
for c in $CASES; do
  f=$OUT/$c/script.log
  d=$(command grep -a 'DONE fails=' $f | tail -1)
  if [ -n "$d" ] && echo "$d" | command grep -q 'fails=0 '; then echo "PASS $c"; else echo "FAIL $c ${d:-no DONE line}"; command grep -a 'FAIL\|SCRIPT ERROR' $f | head -5 | sed 's/^/    /'; rc=1; fi
done
a=$(command grep -a 'REWARD skip' $OUT/skip/script.log | sed 's/.*bonus \(\S*\) nobonus \(\S*\) score\(\S*\) money\(\S*\).*/\1 \2 \3 \4/')
b=$(command grep -a 'REWARD legit' $OUT/legit/script.log | sed 's/.*bonus \(\S*\) nobonus \(\S*\) score\(\S*\) money\(\S*\).*/\1 \2 \3 \4/')
echo "reward skip : $a"; echo "reward legit: $b"
if [ -n "$a" ] && [ "$a" = "$b" ]; then echo "PASS reward identical (bonus, score and money gained from mission end to stage end)"; else echo "FAIL reward differs"; rc=1; fi
exit $rc
