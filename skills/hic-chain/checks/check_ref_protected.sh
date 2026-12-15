#!/bin/bash
# check_ref_protected.sh: refuses (exit 1) if any write target
#   * is inside a reference run listed in protected_refs.txt, or
#   * already exists and is not empty (new run = new directory).
# Use before mkdir/sbatch in launchers:  check_ref_protected.sh "$A" || exit 1
# See references/cluster.md. To protect a new run, add its absolute path
# (one per line, # = comment) to protected_refs.txt, or to
# protected_refs.local.txt (same format, ignored by git) for site paths.
set -u
[ $# -ge 1 ] || { echo "usage: $0 <target>..."; exit 2; }
HERE="$(dirname "$(readlink -f "$0")")"
rc=0
for t in "$@"; do
    abs=$(readlink -m "$t")
    for LIST in "$HERE/protected_refs.txt" "$HERE/protected_refs.local.txt"; do
        [ -f "$LIST" ] || continue
        while read -r ref; do
            ref="${ref%%#*}"; ref="${ref%"${ref##*[![:space:]]}"}"
            [ -z "$ref" ] && continue
            ref=$(readlink -m "$ref")
            case "$abs/" in "$ref"/*)
                echo "FORBIDDEN: $abs is inside the protected reference $ref"; rc=1 ;;
            esac
        done < "$LIST"
    done
    if [ -e "$abs" ] && [ -n "$(ls -A "$abs" 2>/dev/null)" ]; then
        echo "FORBIDDEN: $abs already exists and is not empty (use a new directory or back it up first)"; rc=1
    fi
done
[ $rc -eq 0 ] && echo "check_ref_protected: ok ($# target(s))"
exit $rc
