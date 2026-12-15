#!/bin/bash
# submit_jobs.sh: submits N events to SLURM
#
# Usage:
#   ./submit_jobs.sh <N_events> <config> <IC_file> [prefix]
#
# Example (10 events with the same initial condition):
#   ./submit_jobs.sh 10 configs/200GeV_hotQCD.inp \
#       ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat 200GeV
#
# Note: real statistics need a different IC per event (different IP-Glasma
# files with different random seeds).

N="${1:-1}"
CONFIG="$2"
IC_FILE="$3"
PREFIX="${4:-run}"

if [[ -z "$CONFIG" || -z "$IC_FILE" ]]; then
    echo "Usage: $0 <N> <config> <IC_file> [prefix]"
    exit 1
fi

echo "Submitting ${N} jobs to SLURM..."
for i in $(seq -w 1 $N); do
    JOB_NAME="${PREFIX}_ev${i}"
    # the --output directory must exist before submitting the job
    mkdir -p "runs/${JOB_NAME}"
    JOB_ID=$(sbatch --job-name="$JOB_NAME" slurm_music.sh "$CONFIG" "$IC_FILE" | awk '{print $4}')
    echo "  Submitted: ${JOB_NAME}  (SLURM job ${JOB_ID})"
done

echo ""
echo "Monitor: squeue -u $USER"
echo "Logs   : runs/<name>/music.log"
