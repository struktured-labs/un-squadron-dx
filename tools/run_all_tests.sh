#!/bin/bash
# usage: tools/run_all_tests.sh [OUTROOT]
# Every headless test on the shipped DX ROMs (build/, from tools/build.py), in parallel. Prints one PASS/FAIL line per
# test and the first FAIL lines; exit 0 only if all pass. Logs: OUTROOT/<rom>/<test>/script.log (+ screenshots).
set -u
OUT=${1:-tmp/alltests}
R=build/un-squadron-fastrom-rumble-opt.sfc
G=build/un-squadron-fastrom-gamer-rumble-opt.sfc
rm -rf "$OUT"
MAX_JOBS=${UNS_JOBS:-12}
job() { # tag rom script [ENV=VAL ...]
  local tag=$1 rom=$2 script=$3; shift 3
  while [ "$(jobs -rp | wc -l)" -ge "$MAX_JOBS" ]; do wait -n 2>/dev/null || sleep 0.2; done
  ( nice -n 19 env "$@" UNS_RAM=${UNS_RAM:-AllZeros} tools/run_mesen.sh "$rom" "$script" "$OUT/$tag" 1800 >/dev/null 2>&1 ) &
}
for rt in R G; do
  rom=${!rt}
  job $rt/rumble-stage $rom test/rumble.lua UNS_SCENARIO=stage
  job $rt/attract      $rom test/attract.lua
  job $rt/pause        $rom test/pause.lua
  for c in skip cancel legit tap stage attract; do job $rt/cargoskip-$c $rom test/cargoskip.lua UNS_CASE=$c UNS_BOT=heavy; done
  job $rt/lrsel-flight $rom test/lrsel.lua UNS_CASE=flight
  job $rt/options-menu $rom test/options.lua UNS_CASE=menu
  job $rt/mapcash-on   $rom test/mapcash.lua UNS_CASE=on UNS_RAM=Random
  job $rt/mapcash-off  $rom test/mapcash.lua UNS_CASE=off
  job $rt/firemode $rom test/firemode.lua
  for m in on off; do job $rt/rumble-$m $rom test/rumble_option.lua UNS_RUMBLE=$m UNS_BOT=heavy; done
  for m in 0 1 2; do job $rt/firedemo-$m $rom test/firemode.lua UNS_DEMO=$m; done
done
# INF CASH three-value option: OFF / MID GAME (default) / ALWAYS
for rt in R G; do
  rom=${!rt}
  job $rt/infcash-menu $rom test/infcash.lua UNS_CASE=menu UNS_RAM=Random
  for c in always garbage off; do job $rt/infcash-$c $rom test/infcash.lua UNS_CASE=$c; done
done
job N/infcash-menu build/un-squadron-fastrom-opt.sfc test/infcash.lua UNS_CASE=menu UNS_NORUMBLE=1 UNS_RAM=AllOnes
job N/infcash-always build/un-squadron-fastrom-opt.sfc test/infcash.lua UNS_CASE=always UNS_NORUMBLE=1
job R/rumble-death $R test/rumble.lua UNS_SCENARIO=death
job R/perf $R test/perf.lua
job G/boot-gamer $G test/boot_gamer.lua
job N/options-menu build/un-squadron-fastrom-opt.sfc test/options.lua UNS_CASE=menu UNS_NORUMBLE=1 UNS_RAM=AllOnes
# Mickey v5 (asm/mickey.asm): 3 HP recovery per pilot, and the three hidden money drops per pilot (one stage per run, from power-on)
for p in 0 1 2; do
  job R/mickey-recover-$p $R test/mickey.lua UNS_CASE=recover UNS_PILOT=$p
  for n in 1 3 4; do job R/mickey-drop-$n-$p $R test/mickey.lua UNS_CASE=drop UNS_NODE=$n UNS_PILOT=$p; done
done
job G/mickey-recover-1 $G test/mickey.lua UNS_CASE=recover UNS_PILOT=1
job G/mickey-drop-1-1 $G test/mickey.lua UNS_CASE=drop UNS_NODE=1 UNS_PILOT=1
# Area 88 pilot quips (asm/quips.asm): story scripts plus Flawless/Danger performance quips, natural first clear, BCD $10, and stock text after the quote
for c in natural naturalflawless naturaldanger shin1 shin2 shin3 shin4 shin5 shinC mickey1 mickey2 mickey3t mickey3o mickey4 mickey5 mickeyC greg1 greg2 greg3 greg4 greg5 gregC bcd10 stock shinflawless shindanger mickeyflawlesst mickeyflawlesso mickeydanger gregflawless gregdanger; do
  job R/quips-$c $R test/quips.lua UNS_CASE=$c
  job G/quips-$c $G test/quips.lua UNS_CASE=$c
done
job N/quips-naturalflawless build/un-squadron-fastrom-opt.sfc test/quips.lua UNS_CASE=naturalflawless UNS_NORUMBLE=1
job N/quips-naturaldanger build/un-squadron-fastrom-opt.sfc test/quips.lua UNS_CASE=naturaldanger UNS_NORUMBLE=1
job N/quips-mickeyflawlesst build/un-squadron-fastrom-opt.sfc test/quips.lua UNS_CASE=mickeyflawlesst UNS_NORUMBLE=1
# State-based McCoy shop dialogue (asm/mccoy.asm): warmth tiers, buy-thanks variety, buy-then-return pissy lines, and all exit states
for c in danger flawless convoy late mtomcat otomcat stingy vip shin mickey greg; do
  job R/mccoy-$c $R test/mccoy.lua UNS_EXIT=$c
done
job R/mccoy-prompt-warm $R test/mccoy.lua UNS_EXIT=shin UNS_PROMPT_BUYS=3
job R/mccoy-prompt-vip  $R test/mccoy.lua UNS_EXIT=vip UNS_PROMPT_BUYS=6
job G/mccoy-danger      $G test/mccoy.lua UNS_EXIT=danger
job G/mccoy-mtomcat     $G test/mccoy.lua UNS_EXIT=mtomcat
job N/mccoy-danger      build/un-squadron-fastrom-opt.sfc test/mccoy.lua UNS_EXIT=danger
# Commander Saki post-mission debriefing (asm/debrief.asm): letter grades S-D, pilot/plane/stage & McCoy shop modifiers
for c in natural grade_s_tomcat_heavy grade_a_shin_std grade_b_greg_sell grade_c_convoy_lean grade_d_mickey_danger convoy_escort_s convoy_air_s convoy_flee_c; do
  job R/debrief-$c $R test/debrief.lua UNS_CASE=$c
  job G/debrief-$c $G test/debrief.lua UNS_CASE=$c
done
job N/debrief-grade_s_tomcat_heavy build/un-squadron-fastrom-opt.sfc test/debrief.lua UNS_CASE=grade_s_tomcat_heavy UNS_NORUMBLE=1
for c in rank_s rank_a rank_b rank_c rank_d special_mastery bounty pillar_seq passability flee_2trucks flee_1truck flee_0trucks night_raid escort_kill escort_low air_convoy air_low pass_variants; do
  job R/convoy-$c $R test/convoy.lua UNS_CASE=$c
  job G/convoy-$c $G test/convoy.lua UNS_CASE=$c
done
job N/convoy-rank_s build/un-squadron-fastrom-opt.sfc test/convoy.lua UNS_CASE=rank_s UNS_NORUMBLE=1
job N/convoy-bounty build/un-squadron-fastrom-opt.sfc test/convoy.lua UNS_CASE=bounty UNS_NORUMBLE=1
# Saki pre-mission callouts, each from a fresh power-on
for v in 0 1 2 3 4; do
  job G/convoy-saki_callout_$v $G test/convoy.lua UNS_CASE=saki_callout_$v
done
# CONVOY style option (OPTION MODE row CONVOY: SKIP / STANDARD / ENHANCED, default ENHANCED).
# References first: stock FastROM pillar dumps, and the ENHANCED Hold-SELECT skip result that SKIP must match.
S="roms/U.N. Squadron (USA) (FastROM).sfc"
mkdir -p "$OUT/_ref/stock" "$OUT/_ref/holdskip"
( UNS_RAM=AllZeros UNS_CASE=stock nice -n 19 tools/run_mesen.sh "$S" test/convoy_toggle.lua "$OUT/_ref/stock" 600 >/dev/null 2>&1 ) &
( UNS_RAM=AllZeros UNS_CASE=ref_holdskip nice -n 19 tools/run_mesen.sh "$G" test/convoy_toggle.lua "$OUT/_ref/holdskip" 600 >/dev/null 2>&1 ) &
wait
for rt in R G; do
  rom=${!rt}
  job $rt/toggle-menu $rom test/convoy_toggle.lua UNS_CASE=menu
  job $rt/toggle-skip $rom test/convoy_toggle.lua UNS_CASE=skip UNS_REF=$OUT/_ref/holdskip/ref.txt
  for c in standard enhanced garbage; do job $rt/toggle-$c $rom test/convoy_toggle.lua UNS_CASE=$c UNS_STOCKDUMP=$OUT/_ref/stock; done
  for c in standard_skip enhanced_skip; do job $rt/toggle-$c $rom test/convoy_toggle.lua UNS_CASE=$c; done
done
job N/toggle-menu build/un-squadron-fastrom-opt.sfc test/convoy_toggle.lua UNS_CASE=menu UNS_NORUMBLE=1 UNS_RAM=AllOnes

# Convoy Economy pass (appearance roll, Enemy Resupplied, lethality/life loss, skip/trick modes, affordability)
for c in appearance resupplied lethality skip_modes timeout affordability; do
  job R/econ-$c $R test/convoy_economy.lua UNS_CASE=$c
  job G/econ-$c $G test/convoy_economy.lua UNS_CASE=$c
done
wait
rc=0
for d in $(find "$OUT" -mindepth 2 -maxdepth 2 -type d | sort); do
  f=$d/script.log; t=${d#$OUT/}
  dl=$(command grep -a 'DONE fails=' "$f" 2>/dev/null | tail -1)
  if echo "$dl" | command grep -q 'fails=0 '; then
    echo "PASS $t $(command grep -a -o 'PERF.*' "$f" | head -1)"
  else
    echo "FAIL $t ${dl:-no DONE line ($(tail -1 $d/log.txt 2>/dev/null))}"; command grep -a 'FAIL\|SCRIPT ERROR' "$f" 2>/dev/null | head -4 | sed 's/^/    /'; rc=1
  fi
done
for rt in R G; do
  a=$(command grep -a 'REWARD skip' $OUT/$rt/cargoskip-skip/script.log | sed 's/.*bonus \(\S*\) nobonus \(\S*\) score\(\S*\) money\(\S*\).*/\1 \2/')
  b=$(command grep -a 'REWARD legit' $OUT/$rt/cargoskip-legit/script.log | sed 's/.*bonus \(\S*\) nobonus \(\S*\) score\(\S*\) money\(\S*\).*/\1 \2/')
  if [ "$a" = "nil true" ] && echo "$b" | command grep -q ' false$'; then echo "PASS $rt/cargoskip-reward skip=nobonus($a) legit=scored($b)"; else echo "FAIL $rt/cargoskip-reward skip '$a' legit '$b'"; rc=1; fi
done
for rt in R G; do   # attract / demo gate of FIRE MODE: the same shot count in NORMAL / TURBO / AUTO
  a=$(command grep -a -o 'DEMO mode 0 shots [0-9]*' $OUT/$rt/firedemo-0/script.log | awk '{print $5}')
  b=$(command grep -a -o 'DEMO mode 1 shots [0-9]*' $OUT/$rt/firedemo-1/script.log | awk '{print $5}')
  c=$(command grep -a -o 'DEMO mode 2 shots [0-9]*' $OUT/$rt/firedemo-2/script.log | awk '{print $5}')
  if [ -n "$a" ] && [ "$a" = "$b" ] && [ "$a" = "$c" ]; then echo "PASS $rt/firedemo-compare demo shots NORMAL=$a TURBO=$b AUTO=$c"; else echo "FAIL $rt/firedemo-compare '$a' '$b' '$c'"; rc=1; fi
done
exit $rc
