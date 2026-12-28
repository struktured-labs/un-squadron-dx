#!/bin/bash
# usage: tools/survey.sh OUTROOT ROM_TAG... (ROMs in tmp/roms/<tag>.sfc); runs test/survey.lua on NODES (default all)
# in parallel (max $J jobs), prints SUMMARY/LOAD lines.
set -u
OUT=$1; shift
NODES=${NODES:-"0 1 2 3 4 5 6 7 8 9 10"}
J=${J:-16}
for tag in "$@"; do for n in $NODES; do
  while [ "$(jobs -rp | wc -l)" -ge "$J" ]; do sleep 2; done
  ( UNS_NODE=$n UNS_RAM=AllZeros tools/run_mesen.sh tmp/roms/$tag.sfc test/survey.lua $OUT/$tag/n$n ${TO:-1500} >/dev/null 2>&1 ) &
done; done
wait
for tag in "$@"; do for n in $NODES; do
  f=$OUT/$tag/n$n/script.log
  s=$(command grep -a SUMMARY $f | sed 's/.*SUMMARY //'); l=$(command grep -a 'LOAD mean' $f | sed 's/.*LOAD //')
  e=$(command grep -a 'SCRIPT ERROR' $f | head -1)
  echo "$tag | $s | $l $e"
done; done
