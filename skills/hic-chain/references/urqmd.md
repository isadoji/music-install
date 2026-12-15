# UrQMD 3.4 (cascade and afterburner)

Binaries on the cluster:
- cascade: `/storage/software/urqmd/urqmd-3.4/urqmd.x86_64`
- afterburner (osc2u + urqmd.e + tables.dat): `/storage/software/urqmd/urqmd_afterburner` (acaxees); install on another machine with `install_afterburner.sh` (frr* patches, Bug #2, and `URQMD_RSEED`, §7)
- local reference source: `~/Software/UrQMD/urqmd-3.4/` (`input.f`, `output.f`, `anndec.f`)

## 1. Impact parameter: `imp` vs `IMP`

`input.f:686-708`:

| input line       | what it does                                                                    |
| ---------------- | ------------------------------------------------------------------------------- |
| `imp 3.77`       | **fixed b = 3.77 fm in every event** (`bmin=0`, `CTOption(5)` untouched)        |
| `imp -3.77`      | random b in [0, 3.77] (sets `CTOption(5)=1`)                                    |
| `IMP 0.0 3.77`   | random b in [bmin, bmax] = [0, 3.77] (`CTOption(5)=1`). **Use this one.**       |

It bit the centrality project (2026-10-22): the 3 fixed-centrality campaigns
came out with a single b. All `music` inputs use `IMP` (reference cascades
`IMP 0.0 1.0`, p+p corona `IMP 0.0 1.2`, 0–5% cascade `IMP 0.0 3.77`): not
affected.

Validate after running: `checks/check_b_range.sh <f19> 0 3.77` (must give b
spread over the whole range, not a single value). Bi+Bi 5.8 GeV: 0–5% is
b < 3.77 fm.

## 2. Inverted output flags

`input.f:755-780`: the line `f19` in the input sets `bf19=.true.`, and
`output.f` does `if (bf19) return`. So **listing `fNN` suppresses that
output**. To keep f19, list the ones you do *not* want
(`f13 f14 f15 f16 f18` ...). The output is redirected with environment
variables `ftnNN=file` (e.g. `ftn19=particle_list.f19`), which neither
enable nor disable it.

## 3. Freeze-out: native f19/f20, never f14

- f20 (`osc99_event`) writes `frr0/frrx/frry/frrz`: real freeze-out
  coordinates (last interaction point).
- f14 (`file14out`) writes `r0/rx/ry/rz`: freely propagated positions.
  **Not the same quantity** (confirmed by reading `output.f`).
- Bug #1: converting f14 → f19 introduced an artificial dip in C2 near
  q≈30 MeV/c. Bug #2: the afterburner wrapper did not seed `frr*`
  (fixed, not back-applied to old AuAu200).
- "tformseed" bug (2026-12-11): the Bug #2 fix seeded `frr*` with `r0`
  **already back-propagated** by osc2u (`procev.f` brings everything to tmin
  and stores the real time in `tform`). Non-interacting particles came out at
  t=tmin, shifted by −v·(tform−tmin). AuAu 130: 11% of π⁺, ~3 fm, negligible
  effect on C2 (R +0.9%). Bi+Bi 5.8: 39% of π⁺, ~6–8 fm: **all earlier hybrid
  NICA runs are affected** (redo with an afterburner replay, iS3D output
  kept). Fix: `patches/urqmd_afterburner_frr_seed.patch` (new version). Quick
  check: the f19 must not have a spike of particles at t=tmin.

OSCAR1997A format of the f19: event line with 4 fields
(`event npart b phi`), then 11 fields per particle
(`i pdg px py pz E m x y z t`). Scripts filter with `awk 'NF==4'`/`NF==11`.

## 4. `stop 137` is not OOM

`anndec.f:289` (`anndex`, ityp 139, m=2.112 GeV, no decay channel) aborts
with `stop 137`. It is UrQMD's own exit. In chunks, the chunk is cut there:
~90% of events completed per chunk is **normal**. Count completed events
(`n_done_task_*.txt`), not requested ones. Comments in old scripts saying
"OOM" are wrong.

## 5. Build and installation

`install_urqmd.sh` applies `patches/urqmd_Linux.mk.patch`
(`-std=legacy -fallow-argument-mismatch -ffixed-line-length-none`).
`urqmd.org` no longer serves the 3.4 tar (it redirects to a page that only
has 4.0 and returns HTML with HTTP 200). A verified copy exists on the
authors' workstation (`~/github/urqmd/urqmd-3.4.tar`). The project decided
to stay on 3.4.

## 6. Per-species conversion to OSCAR

`music/BiBi_cascade_5.8GeV_corecorona/eos2x2_0-5/scripts/f19_native_to_oscar1997a_pid.awk -v PID=<pdg>`;
for PID=211 it is byte-identical to the original converter.

## 7. Afterburner seed: `rsd` does not work

In old-event mode (afterburner, `CTOption(40)=2`), `input()` returns before
reading the burner (`input.f:454`), so `uinit` sees `ranseed=0`,
`fixedseed=.false.`, and every event reseeds with `time()` in **seconds**
(`urqmd.f:66-68`, `gnuranf.f`). Processes starting an event in the same
second give **byte-identical** output for the same input (verified
2026-10-23; concurrent `rsd 4242` vs `rsd 777`: identical). Putting the seed
in the `event#` header of `OSCAR.input` is not enough either: it is read in
`getoldevent`, after `fixedseed` is decided. (If you edit that header,
format 302 is `(a7,i9,a13,i12,...)`: seed in columns 30–41; shifting one
character breaks particle reading with
`pdgid: Negative ITYP not allowed`.)

Fix: `patches/urqmd_afterburner_rseed_env.patch`, `uinit` reads
`URQMD_RSEED>0` from the environment. Log: `fixed random number: N`. Scripts
must pass a unique seed per chunk (e.g. `slurm_afterburner_provenance_pipm.sh`:
`AB_SEED_BASE + TASK_ID*100000 + chunk + 1`) and abort if the log does not
show it.
Normal cascades (`urqmd-3.4`, `-lhc`, `-Bfield`, 4.0: same seed code, md5
identical across the three 3.4 builds on the cluster and locally): there
`rsd` is read in time, **but if the input has no `rsd`** it seeds with
`time()` in seconds and concurrent tasks with the same input give
**identical events** (verified 2026-10-23: 4 concurrent Bi+Bi runs, the 2
without `rsd` came out byte-identical). Rule: a unique seed per task
(`rsd $((BASE + SLURM_ARRAY_TASK_ID))`), never a shared fixed `rsd`.
Audited 2026-10-23: music, centrality (Bi11MB, Bi11_*) and Bfield
(BiBi wave/nowave, Au200, Pb5TeV) use `12345 + TASK_ID`, with no repeated
seeds within a campaign. The same seed across energies/centralities/
wave-nowave reuses the stream with different physics (they are not
duplicates; for wave vs nowave it is even a paired comparison).
Old trap: `~/Software/UrQMD/prueba-slurm/` (PBS, fixed `rsd 12345` for
100 jobs) would give 100 identical copies if reused.

Build gotcha: the make target is `urqmd.e` itself; if it exists, `make` does
not rebuild even if `src/` changed. Delete it first.

New machine: `./install_afterburner.sh <dir>`. Clones bitbucket at `09eeac2`
or, if it does not answer, uses `vendor/urqmd_afterburner-09eeac2.tar.gz`;
applies the 3 patches, generates `tables.dat` and runs a `URQMD_RSEED`
self-test. Same seed and same input give a byte-identical f19 on the
workstation, the cluster and a vendored installation (verified 2026-10-23).
Checks:
`checks/check_afterburner_seed.sh [--bin <afterburner_dir>] <scripts|dir>`
(ERROR if a script runs `./urqmd.e` without `URQMD_RSEED` or if the binary
lacks the patch); `check_urqmd_input.sh` warns on cascades without `rsd` or
with a fixed `rsd`.
