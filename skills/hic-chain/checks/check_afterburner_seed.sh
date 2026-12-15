#!/bin/bash
# check_afterburner_seed.sh: UrQMD afterburner seed (references/urqmd.md §7).
# In afterburner (old-event) mode `rsd` is IGNORED and every event is reseeded
# with time() in seconds: concurrent tasks share the random stream.
# The only mechanism that works is the URQMD_RSEED>0 variable of the patched
# binary (music-install patches/urqmd_afterburner_rseed_env.patch).
#
#   ERROR  script running ./urqmd.e without URQMD_RSEED
#   WARN   script running ./urqmd.e without checking "fixed random number" in the log
#   ERROR  urqmd.e binary without the patch (with --bin <afterburner_dir>)
#
# Usage: check_afterburner_seed.sh [--bin <afterburner_dir>]... <script|dir>...
# Exits 1 if there is any ERROR.
set -u
rc=0; args=()
while [ $# -gt 0 ]; do
    if [ "$1" = --bin ]; then
        b="$2/urqmd/urqmd.e"; shift 2
        if [ ! -x "$b" ]; then echo "$b: ERROR does not exist"; rc=1
        elif grep -aq URQMD_RSEED "$b"; then echo "$b: ok   binary has URQMD_RSEED"
        else echo "$b: ERROR binary WITHOUT the URQMD_RSEED patch (run install_afterburner.sh on that dir)"; rc=1; fi
    else args+=("$1"); shift; fi
done
[ ${#args[@]} -gt 0 ] || exit $rc
mapfile -t S < <(find "${args[@]}" -type f -name '*.sh' 2>/dev/null | xargs -r grep -lE '\./urqmd\.e([[:space:]]|$)' 2>/dev/null)
for f in "${S[@]}"; do
    case "$f" in *.bak*|*~) continue;; esac
    if ! grep -q URQMD_RSEED "$f"; then
        echo "$f: ERROR runs ./urqmd.e without URQMD_RSEED: concurrent tasks share the random stream"; rc=1
    elif ! grep -q 'fixed random number' "$f"; then
        echo "$f: WARN passes URQMD_RSEED but does not check \"fixed random number\" in the log (an unpatched binary silently ignores it)"
    else
        echo "$f: ok"
    fi
done
exit $rc
