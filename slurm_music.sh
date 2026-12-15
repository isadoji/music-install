#!/bin/bash
#SBATCH --job-name=MUSIC
#SBATCH --output=runs/%x/slurm.log
#SBATCH --error=runs/%x/slurm.log
#SBATCH --cpus-per-task=6          # 6 threads per job → 2 fit at once on 12 CPUs
#SBATCH --mem=8G
#SBATCH --time=08:00:00

# ──────────────────────────────────────────────────────────────────────────────
# Usage:
#   mkdir -p runs/200GeV_ev001   # the --output directory must exist BEFORE
#                                 # submitting the job (SLURM opens the log at
#                                 # start-up, before this script runs its own
#                                 # mkdir)
#   sbatch --job-name=200GeV_ev001 slurm_music.sh \
#          configs/200GeV_hotQCD.inp \
#          ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat
#
# run_name is taken from --job-name. Use submit_jobs.sh to avoid doing this
# by hand for each event.
#
# Partition: deliberately not set here (each cluster has different names:
# debug, general...). If your site has no default partition, add
# --partition=<name> to the sbatch command, e.g.:
#   sbatch --partition=general --job-name=200GeV_ev001 slurm_music.sh ...
#
# For multiple events:
#   ./submit_jobs.sh 10 configs/200GeV_hotQCD.inp \
#       ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat 200GeV
# ──────────────────────────────────────────────────────────────────────────────

set -e

CONFIG="$1"
IC_FILE="$2"
RUN_NAME="${SLURM_JOB_NAME}"
MUSIC_DIR="${MUSIC_DIR:-$HOME/Software/MUSIC}"
MUSIC_BIN="${MUSIC_DIR}/build/src/MUSIChydro"
# $(dirname "$0") does NOT work here: sbatch copies this script to a spool
# directory before running it, so "$0" no longer points to the repo. SLURM
# does guarantee SLURM_SUBMIT_DIR = directory sbatch was called from.
PROJECT_DIR="${SLURM_SUBMIT_DIR}"
RUN_DIR="${PROJECT_DIR}/runs/${RUN_NAME}"

export OMP_NUM_THREADS=${SLURM_CPUS_PER_TASK}

if [[ -z "$CONFIG" || -z "$IC_FILE" ]]; then
    echo "Usage: sbatch --job-name=<name> slurm_music.sh <config> <IC_file>"
    exit 1
fi

IC_FILE_ABS="$(realpath "$IC_FILE")"
mkdir -p "${RUN_DIR}/outputs"

ln -sf "${MUSIC_DIR}/EOS"    "${RUN_DIR}/EOS"
ln -sf "${MUSIC_DIR}/tables" "${RUN_DIR}/tables"
ln -sf "$MUSIC_BIN"          "${RUN_DIR}/MUSIChydro"

echo "================================================"
echo "  Job         : ${SLURM_JOB_ID} — ${RUN_NAME}"
echo "  Run dir     : ${RUN_DIR}"
echo "  Config      : ${CONFIG}"
echo "  IC file     : ${IC_FILE_ABS}"
echo "  OMP threads : ${OMP_NUM_THREADS}"
echo "  Start       : $(date '+%Y-%m-%d %H:%M:%S')"
echo "================================================"

run_mode() {
    local MODE=$1
    sed "s|INITIAL_FILE|${IC_FILE_ABS}|g; s|^mode .*|mode ${MODE}|" \
        "$CONFIG" > "${RUN_DIR}/music_input"

    echo ""
    echo "── Mode ${MODE} — $(date '+%H:%M:%S') ──────────────────────"
    cd "${RUN_DIR}"
    ./MUSIChydro music_input >> "${RUN_DIR}/music.log" 2>&1
    local STATUS=$?
    if [ $STATUS -eq 0 ]; then
        echo "=== Mode ${MODE} FINISHED OK  $(date '+%Y-%m-%d %H:%M:%S') ===" | tee -a "${RUN_DIR}/music.log"
    else
        echo "=== Mode ${MODE} FAILED (exit $STATUS)  $(date '+%Y-%m-%d %H:%M:%S') ===" | tee -a "${RUN_DIR}/music.log"
        exit $STATUS
    fi
    cd "$PROJECT_DIR"
}

# Full pipeline: evolution → thermal spectra → decays
run_mode 2
run_mode 3
run_mode 4

echo ""
echo "================================================"
echo "=== FULL PIPELINE OK  $(date '+%Y-%m-%d %H:%M:%S')  ==="
echo "================================================"
