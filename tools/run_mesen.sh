#!/bin/bash
# usage: tools/run_mesen.sh ROM SCRIPT OUTDIR [timeout_s]
# Headless Mesen2 test runner under a private Xvfb (xvfb-run -a), fresh Mesen home per run.
# Never touches the real display: DISPLAY/WAYLAND_DISPLAY are cleared first.
set -u
unset WAYLAND_DISPLAY DISPLAY
MESEN_DIR=${MESEN_DIR:-$HOME/tools/mesen2-rcr}
export UNS_LIB=$(readlink -f "$(dirname "$2")/lib.lua"); export UNS_DIR=$(readlink -f "$(dirname "$2")")
ROM=$(readlink -f "$1"); SCRIPT=$(readlink -f "$2"); mkdir -p "$3"; export UNS_OUT=$(readlink -f "$3")
H=$(mktemp -d /tmp/unsmesen.XXXXXX); mkdir -p $H/.config/Mesen2; cp $MESEN_DIR/home/.config/Mesen2/settings.json $H/.config/Mesen2/
cd "$(dirname "$SCRIPT")" && HOME=$H timeout $(( ${4:-300} + 30 )) xvfb-run -a "$MESEN_DIR/Mesen-src" --testrunner "$ROM" "$SCRIPT" --timeout=${4:-300} > "$UNS_OUT/log.txt" 2>&1
rc=$?; echo "exit=$rc" >> "$UNS_OUT/log.txt"; rm -rf $H; exit $rc
