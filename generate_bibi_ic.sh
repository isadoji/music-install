#!/bin/bash
# generate_bibi_ic.sh — generate a Bi+Bi sqrt(s_NN)=9 GeV initial condition
# with 3dMCGlauber and convert it to the column format MUSIC's
# Initial_profile 13 reader expects.
#
# Usage:
#   ./generate_bibi_ic.sh <output_file> [n_events] [seed] [event_index]
#
# Example:
#   ./generate_bibi_ic.sh initial/BiBi_9GeV_event0.dat 3 12345
#
# What it does:
#   1. Runs 3dMCGlb.e with glauber_configs/BiBi_9GeV.input (b_max=2 fm,
#      central collisions) to generate <n_events> events.
#   2. Selects event <event_index> (default 0).
#   3. Trims it to 25 columns: MUSIC public_stable
#      (hydro_source_strings.cpp) expects at most 25 columns per string;
#      current 3dMCGlauber writes 30 (it includes new electric-charge
#      transport fields Qe_l/Qe_r/eta_s_Qe_l/eta_s_Qe_r that the public
#      MUSIC version does not read yet). Without this trim MUSIC aborts
#      with "the format of file...is wrong".
#
# The resulting file is used directly as <initial_condition_file> in
# run_music.sh, together with configs/BiBi_9GeV.inp.
#
# Note: 3dMCGlb.e writes its output in the directory it runs from (and looks
# for ./tables/ there), so this script runs inside GLAUBER_DIR and cleans up
# the temporary files at the end.

set -euo pipefail

GLAUBER_DIR="${GLAUBER_DIR:-$HOME/Software/3dMCGlauber}"
GLAUBER_BIN="${GLAUBER_DIR}/3dMCGlb.e"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
GLAUBER_CONFIG="${PROJECT_DIR}/glauber_configs/BiBi_9GeV.input"

OUT_FILE="$1"
N_EVENTS="${2:-3}"
SEED="${3:-$RANDOM}"
EVENT_INDEX="${4:-0}"

if [[ -z "$OUT_FILE" ]]; then
    echo "Usage: $0 <output_file> [n_events] [seed] [event_index]"
    exit 1
fi

if [[ ! -x "$GLAUBER_BIN" ]]; then
    echo "ERROR: 3dMCGlb.e not found at $GLAUBER_BIN"
    echo "  Install it with: ./install_3dmcglauber.sh"
    exit 1
fi

# resolve OUT_FILE to an absolute path BEFORE changing directory
mkdir -p "$(dirname "$OUT_FILE")"
OUT_FILE_ABS="$(realpath "$OUT_FILE" 2>/dev/null || echo "$(cd "$(dirname "$OUT_FILE")" && pwd)/$(basename "$OUT_FILE")")"

RUN_INPUT="input_BiBi_9GeV_run_$$"
cp "$GLAUBER_CONFIG" "${GLAUBER_DIR}/${RUN_INPUT}"

cleanup() {
    cd "$GLAUBER_DIR"
    rm -f "${RUN_INPUT}" \
          strings_event_*.dat participants_event_*.dat \
          spectators_event_*.dat binaryCollisions_event_*.dat \
          events_summary.dat
}
trap cleanup EXIT

cd "$GLAUBER_DIR"

echo "================================================"
echo "  Generating Bi+Bi 9 GeV IC with 3dMCGlauber"
echo "  Events: ${N_EVENTS}  Seed: ${SEED}"
echo "================================================"
./3dMCGlb.e "$N_EVENTS" "$RUN_INPUT" "$SEED"

EVENT_FILE="strings_event_${EVENT_INDEX}.dat"
if [[ ! -f "$EVENT_FILE" ]]; then
    echo "ERROR: 3dMCGlauber did not generate $EVENT_FILE"
    ls strings_event_*.dat 2>/dev/null || echo "  (no event was generated)"
    exit 1
fi

# trim to 25 columns (the 2 header lines are copied as they are).
# NF>=25: drops truncated/malformed string lines that 3dMCGlb.e sometimes
# writes (fewer than 25 columns); padding them instead of dropping them
# yields a file MUSIC rejects ("format ... wrong").
head -2 "$EVENT_FILE" > "$OUT_FILE_ABS"
tail -n +3 "$EVENT_FILE" | \
    awk 'NF>=25{for(i=1;i<=25;i++) printf "%s%s", $i, (i<25?" ":"\n")}
        NF<25{print "WARN: malformed line NF="NF" dropped" > "/dev/stderr"}' >> "$OUT_FILE_ABS"

echo ""
echo "  ✓ Initial condition ready: ${OUT_FILE_ABS}"
echo "    Use it with:"
echo "      ./run_music.sh <run_name> configs/BiBi_9GeV.inp ${OUT_FILE_ABS}"
