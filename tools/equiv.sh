#!/bin/bash
# usage: tools/equiv.sh OUTROOT REF_TAG CAND_TAG [GF]   (ROMs tmp/roms/<tag>.sfc; NODES env, default "0 2 6 9 10")
# Runs test/equiv.lua on both ROMs for each node in parallel and compares WRAM (tools/equiv_compare.py).
set -u
OUT=$1; A=$2; B=$3; GF=${4:-6000}
NODES=${NODES:-"0 2 6 9 10"}
for n in $NODES; do for t in $A $B; do
  ( UNS_NODE=$n UNS_GF=$GF UNS_RAM=AllZeros tools/run_mesen.sh tmp/roms/$t.sfc test/equiv.lua $OUT/n$n/$t ${TO:-2400} >/dev/null 2>&1 ) &
done; done
wait
for n in $NODES; do
  echo "== node $n"
  for t in $A $B; do echo "  $t: $(command grep -a 'SUMMARY\|SCRIPT ERROR\|DESYNC [1-9]\|HARNESS' $OUT/n$n/$t/script.log | sed 's/.*SUMMARY //')"; done
  python3 tools/equiv_compare.py $OUT/n$n/$A $OUT/n$n/$B | sed 's/^/  /'
done
