#!/bin/bash
# check_urqmd_input.sh: checks UrQMD 3.4 inputs (standalone file or a
# heredoc inside a slurm script) for the known traps:
#   ERROR  `imp X` with X>0     -> fixed b in every event (use IMP bmin bmax)
#   WARN   `imp -X`             -> random b in [0,X]; valid, but prefer IMP
#   WARN   `f19` listed         -> f19 is SUPPRESSED (listing fNN turns the output off)
#   info   summary of the suppressed fNN outputs
#   WARN   no imp/IMP           -> UrQMD default b
#   WARN   no rsd               -> seed = time() in seconds: concurrent tasks
#                                  with the same input give IDENTICAL
#                                  events (verified 2026-10-23)
#   WARN   numeric `rsd N`      -> same seed in all tasks, unless the
#                                  launcher replaces it per task
#   ok     `rsd $VAR`           -> per-task seed
# Only looks at lines that look like UrQMD keywords (keyword + spaces + value
# at the start of the line). See references/urqmd.md.
#
# Usage: check_urqmd_input.sh <file>...      Exits 1 if there is any ERROR.
set -u
[ $# -ge 1 ] || { echo "usage: $0 <inputfile|script>..."; exit 2; }
rc=0
for f in "$@"; do
    [ -f "$f" ] || { echo "$f: does not exist"; rc=1; continue; }
    # only files that look like UrQMD inputs
    if ! grep -qE '^(pro|tar|PRO|TAR|nev|ecm|elb|tim)[[:space:]]' "$f"; then
        echo "$f: does not look like a UrQMD input, skipped"; continue
    fi
    while IFS=: read -r n line; do
        v=$(awk '{print $2}' <<<"$line")
        if awk -v v="$v" 'BEGIN{exit !(v+0>0)}'; then
            echo "$f:$n: ERROR \`$line\` fixes b=$v fm in ALL events; use \`IMP 0.0 $v\`"; rc=1
        else
            echo "$f:$n: WARN \`$line\` gives random b in [0,${v#-}]; prefer \`IMP 0.0 ${v#-}\`"
        fi
    done < <(grep -nE '^imp[[:space:]]+' "$f")
    grep -nE '^IMP[[:space:]]+' "$f" | while IFS=: read -r n line; do
        echo "$f:$n: ok   \`$line\`"
    done
    grep -qE '^(imp|IMP)[[:space:]]+' "$f" || echo "$f: WARN no imp/IMP: UrQMD default b"
    if ! grep -qE '^rsd[[:space:]]+' "$f"; then
        echo "$f: WARN no rsd: seed = time() in seconds, concurrent tasks with the same input give identical events; use \`rsd \$((BASE + SLURM_ARRAY_TASK_ID))\`"
    fi
    grep -nE '^rsd[[:space:]]+' "$f" | while IFS=: read -r n line; do
        if grep -qE '^rsd[[:space:]]+-?[0-9]+[[:space:]]*(#.*)?$' <<<"$line"; then
            echo "$f:$n: WARN \`$line\` fixed seed: correct only if the launcher replaces it per task (e.g. awk 12345+TASK_ID); otherwise all tasks give the same events"
        else
            echo "$f:$n: ok   \`$line\`"
        fi
    done
    grep -nE '^f19([[:space:]]|$)' "$f" | while IFS=: read -r n line; do
        echo "$f:$n: WARN \`f19\` listed SUPPRESSES the f19 (listing fNN turns it off, it does not request it)"
    done
    off=$(grep -oE '^f[0-9]{2}([[:space:]]|$)' "$f" | tr -d '[:space:]' | sed 's/f/ f/g')
    echo "$f: info suppressed outputs:${off:- none}"
done
exit $rc
