#!/bin/bash
# run_all.sh: runs the static checks over a tree of scripts:
# check_urqmd_input.sh on every *.sh / inputfile* / *.inp, check_crab3_qinv.sh
# on every *.py, check_afterburner_seed.sh on the *.sh that run ./urqmd.e, and
# check_is3d_hrg.sh on every iS3D_parameters*.dat, and check_is3d_dimension.sh on each of
# them when the MUSIC inputs of the same directory agree on boost_invariant.
# Usage: run_all.sh <directory>...   Exits 1 if any check fails.
set -u
C="$(dirname "$(readlink -f "$0")")"
[ $# -ge 1 ] || set -- .
rc=0
mapfile -t IN < <(find "$@" -type f \( -name '*.sh' -o -name 'inputfile*' -o -name '*.inp' \) 2>/dev/null \
                  | xargs -r grep -lE '^(pro|PRO)[[:space:]]' 2>/dev/null)
if [ ${#IN[@]} -gt 0 ]; then
    "$C/check_urqmd_input.sh" "${IN[@]}" | grep -v ': ok ' || true
    "$C/check_urqmd_input.sh" "${IN[@]}" > /dev/null || rc=1
fi
"$C/check_crab3_qinv.sh" "$@" || rc=1
"$C/check_afterburner_seed.sh" "$@" | grep -v ': ok' || true
"$C/check_afterburner_seed.sh" "$@" > /dev/null || rc=1
mapfile -t PAR < <(find "$@" -type f -name 'iS3D_parameters*.dat' 2>/dev/null)
for f in "${PAR[@]}"; do
    "$C/check_is3d_hrg.sh" params "$f" || rc=1
    # dimension vs surface: only when the MUSIC inputs in the same directory agree on boost_invariant
    mapfile -t MI < <(grep -lE '^boost_invariant[[:space:]]' "$(dirname "$f")"/* 2>/dev/null)
    nb=$(for m in "${MI[@]}"; do awk '/^boost_invariant[[:space:]]/{print $2+0; exit}' "$m"; done | sort -u | wc -l)
    if [ ${#MI[@]} -gt 0 ] && [ "$nb" -eq 1 ]; then
        "$C/check_is3d_dimension.sh" params "$f" "${MI[0]}" || rc=1
    fi
done
echo "run_all: $([ $rc -eq 0 ] && echo OK || echo FAIL)"
exit $rc
