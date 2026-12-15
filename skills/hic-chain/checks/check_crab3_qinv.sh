#!/bin/bash
# check_crab3_qinv.sh: in Python scripts that READ a CRAB3 .dat
# (crab3_qinv*.dat / qinv.dat), looks for the pattern that doubles its
# column 1, which is already the real Qinv in MeV/c (references/crab3_be.md):
#   ERROR  2*<array>[:, 0]          direct doubling of the column
#   WARN   2*k, 2.0*k_mev, ...      doubling of a k variable: correct only
#                                   if k comes from be/ (k=Qinv/2), not CRAB3
#   WARN   <array>[:, 0]/2          convention to check against that .dat
# Scripts that do not read CRAB3 (e.g. be/ drivers, where k=Qinv/2 is
# correct) are skipped.
# Usage: check_crab3_qinv.sh <file.py|directory>...   Exits 1 on ERROR.
set -u
[ $# -ge 1 ] || { echo "usage: $0 <file.py|dir>..."; exit 2; }
rc=0; nf=0
COL0='[A-Za-z_][A-Za-z0-9_]*\[[[:space:]]*:[[:space:]]*,[[:space:]]*0[[:space:]]*\]'
mapfile -t FILES < <(find "$@" -type f -name '*.py' 2>/dev/null | sort)
for f in "${FILES[@]}"; do
    grep -qE 'crab3_qinv|qinv\.dat|crab3[A-Za-z0-9_]*\.dat' "$f" || continue
    nf=$((nf+1))
    while IFS= read -r hit; do
        echo "$f:$hit"; echo "    ERROR: CRAB3 column 1 is already Qinv; do not double it (R comes out halved)"; rc=1
    done < <(grep -nE "2(\.0?)?[[:space:]]*\*[[:space:]]*$COL0" "$f")
    while IFS= read -r hit; do
        echo "$f:$hit"; echo "    WARN: doubles a k variable; check it does not come from CRAB3 column 1"
    done < <(grep -nE '2(\.0?)?[[:space:]]*\*[[:space:]]*k(_[A-Za-z0-9]+)?\b' "$f" | grep -vE '^[0-9]+:[[:space:]]*#')
    while IFS= read -r hit; do
        echo "$f:$hit"; echo "    WARN: divides column 0 by 2; correct only if THAT .dat uses k=Qinv/2"
    done < <(grep -nE "$COL0[[:space:]]*/[[:space:]]*2" "$f")
done
[ $rc -eq 0 ] && echo "check_crab3_qinv: no direct doubling in $nf script(s) reading CRAB3"
exit $rc
