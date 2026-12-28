#!/bin/bash
# usage: tools/bossfight.sh OUTROOT CONFIG...   CONFIG = romtag (tmp/roms/<tag>.sfc) or romtag+gamer (poke GAMER)
# Runs test/bossfight.lua (aggressive bot, whole stage incl. boss) on NODES (default 0-10), at most J jobs.
# UNS_SHOTS_FOR=<config> gets screenshots every 300 game frames (plus load peaks).
set -u
OUT=$1; shift
NODES=${NODES:-"0 1 2 3 4 5 6 7 8 9 10"}
J=${J:-12}
for cfg in "$@"; do for n in $NODES; do
  while [ "$(jobs -rp | wc -l)" -ge "$J" ]; do sleep 5; done
  tag=${cfg%+gamer}; g=0; [ "$tag" != "$cfg" ] && g=1
  sh=0; [ "${UNS_SHOTS_FOR:-}" = "$cfg" ] && sh=300
  ( UNS_NODE=$n UNS_GAMER=$g UNS_SHOTS=$sh UNS_GF=${UNS_GF:-12000} UNS_RAM=AllZeros \
      tools/run_mesen.sh tmp/roms/$tag.sfc test/bossfight.lua $OUT/$cfg/n$n ${TO:-3600} >/dev/null 2>&1 ) &
done; done
wait
for cfg in "$@"; do for n in $NODES; do
  f=$OUT/$cfg/n$n/script.log
  echo "$cfg n$n $(command grep -a -o 'END.*' $f | head -1) $(command grep -a 'SCRIPT ERROR\|DESYNC' $f | head -1)"
done; done
