#!/bin/bash
# usage: tools/hotspots.sh ROM PROFDIR [N]   (PROFDIR from: UNS_PROF=1 tools/run_mesen.sh ROM test/survey.lua PROFDIR)
# Top routines by estimated CPU cycles, with the hot routines (stock and opt layer) named.
R="008000=main-loop(idle-wait) 0081DD=NMI 00E8B5=OAM-build 00E956=OAM-piece-draw 00E24E=collision 00E4FC=hitbox
 00E12D=dispatcher 03F943=scroll-adjust 03E55C=stage-object-03E55C
 8AFD88=opt:OAM-build 8AFDB5=opt:OAM-finish/clear 8AFE30=opt:OAM-scan 8AFE7E=opt:OAM-scan-rev 8AFECC=opt:OAM-piece-draw
 8AFF80=free 80FD60=opt:collision-walk 80FE68=free 8BFE7E=opt:dispatcher 8BFEE9=free 88FE4D=opt:scroll-adjust 88FEE0=free"
python3 "$(dirname "$0")/dis65816.py" prof "$1" "$2/cdl.bin" "$2/exec.txt" ${3:-14} $R
