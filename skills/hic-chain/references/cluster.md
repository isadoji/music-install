# Cluster (acaxees) and run rules

These notes describe the authors' cluster; adapt node names, partitions,
paths and core counts to your own site.

## Access and nodes

- `acaxees01` (40 CPUs) and `acaxees02` (26 CPUs). acaxees02 is only reachable
  from acaxees01. `/storage` is shared NFS (same binaries on both).
- Partition `fcfm`. `RealMemory` lowered to 150000 MB on both (2026-10-21,
  unstable memory channel D on acaxees02).
- Python on the cluster: `/storage/software/miniconda3/envs/root_env/bin/python`.
  Local workstation: `~/Software/miniconda3/bin/python`.
- `squeue` truncates names: `squeue -u $USER -o "%.10i %.30j %.8T %.10M %R"`.

## sbatch rules

- **Never `--time`** (nor `#SBATCH --time`). A pilot with `--time=04:00:00`
  was killed halfway.
- `--cpus-per-task` at the maximum: ≤26 so the job fits on either node
  (40 only if pinned to acaxees01). On the local workstation, at most 10 cores.
- `mkdir -p` the `--output` directory before `sbatch`.
- In SLURM scripts, an absolute `SCRIPT_DIR`: `$(dirname "$0")` points to the spool.
- Many shards: `find ... -exec` or a list in a file, not a glob (ARG_MAX).
- `scontrol update ... MinMemoryNode=` in integer MB, without a `G` suffix.
- Other running campaigns of the owner (`urqmd_bi*`, `mpd_urqmd_bi11`): do not
  touch them; use `--dependency=afterany:<ids>` if you need to wait for them.

## Reference runs

- Never edit or overwrite a reference run or its reports.
  New comparison = new directory (`*_postfix`, `*_normfix`, ...).
- Backup `cp` before any `--force`/`--forzar` on a live output.
- The project launchers abort if the arm directory already exists
  (`[ -e "$A" ] && exit 1`); keep that pattern.
- List of protected references: `checks/protected_refs.txt`, checked by
  `checks/check_ref_protected.sh`.

## Data

- Campaigns: `/storage/$USER/music/<campaign>/`. Cleanup manifests:
  `/storage/$USER/music/CLEANUP_*.txt` (what was deleted and what was kept).
- Missing or unusable events are excluded and documented; they are never
  interpolated or made up.
