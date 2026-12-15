#!/bin/bash
# run_urqmd_cascade.sh: SLURM-free version of the UrQMD yield check
# (README §9), to run on a single machine (workstation, laptop, etc.) using
# all available cores in parallel with xargs.
#
# Reproduces exactly the same input card as
# scripts/slurm_urqmd_cascade_array.sh (central Bi+Bi, sqrt(s_NN)=5.8 GeV,
# cascade eos=0, t_max=200 fm/c), splitting N_TOTAL events into N_TASKS
# shards that run in parallel.
#
# Usage:
#   export URQMD_DIR=$HOME/Software/urqmd-3.4
#   ./scripts/run_urqmd_cascade.sh <n_total_events> <outdir> [n_tasks] [base_seed]
#
# Default n_tasks = nproc.

set -euo pipefail

N_TOTAL="${1:?usage: run_urqmd_cascade.sh <n_total_events> <outdir> [n_tasks] [base_seed]}"
OUTDIR="${2:?usage: ...}"
N_TASKS="${3:-$(nproc)}"
BASE_SEED="${4:-90000}"

URQMD_BIN="${URQMD_DIR:?export URQMD_DIR=/path/to/urqmd-3.4 before running (see install_urqmd.sh)}/urqmd.x86_64"
[[ -x "$URQMD_BIN" ]] || { echo "ERROR: not executable: $URQMD_BIN"; exit 1; }

mkdir -p "$OUTDIR"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

run_one_task() {
    local TASK_ID=$1
    SLURM_ARRAY_TASK_ID=$TASK_ID \
    SLURM_ARRAY_TASK_MIN=0 \
    SLURM_ARRAY_TASK_MAX=$((N_TASKS - 1)) \
    URQMD_DIR="$URQMD_DIR" \
    bash "$SCRIPT_DIR/slurm_urqmd_cascade_array.sh" "$N_TOTAL" "$OUTDIR" "$BASE_SEED"
}
export -f run_one_task
export N_TOTAL OUTDIR BASE_SEED N_TASKS URQMD_DIR SCRIPT_DIR

echo "Launching $N_TASKS tasks in parallel (nproc=$(nproc)), $N_TOTAL events in total..."
seq 0 $((N_TASKS - 1)) | xargs -P "$N_TASKS" -I{} bash -c 'run_one_task "$@"' _ {}

N_OK=$(find "$OUTDIR" -maxdepth 1 -name "urqmd_task_*.f19" | wc -l)
N_FAIL=$(find "$OUTDIR" -maxdepth 1 -name "FAILED_task_*.log" | wc -l)
echo ""
echo "Done: $N_OK/$N_TASKS tasks OK, $N_FAIL failed."
[[ "$N_FAIL" -eq 0 ]] || { echo "Check $OUTDIR/FAILED_task_*.log"; exit 1; }

echo ""
echo "Next step:"
echo "  python3 $SCRIPT_DIR/check_yield_urqmd.py $OUTDIR --target 85.75"
