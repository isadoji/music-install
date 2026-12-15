# MUSIC install & run

Guide and scripts to install **from scratch** the full hybrid chain
(3dMCGlauber or IP-Glasma → [MUSIC](https://github.com/MUSIC-fluid/MUSIC) →
iS3D → UrQMD afterburner → post-UrQMD decays → CRAB3/`be`), with all known
patches and bugs already fixed, and to start doing analysis (yields, C2/C3
femtoscopy). It covers two regimes:

- **Au+Au at RHIC (130/200 GeV):** boost-invariant 2+1D IP-Glasma, hotQCD
  EOS (`EOS_to_use 9`), μ_B≈0 (§3, §6, §7).
- **Bi+Bi at NICA (5.8–9 GeV):** 3+1D 3dMCGlauber with baryons, two
  finite-μ_B EOSs, `neos_bqs` (`EOS_to_use 14`) and `2DTExS` with a critical
  point (`EOS_to_use 20`), and optionally the core-corona split (§4, §11,
  §12).

It does modify code: MUSIC (fixes + 2DTExS EOS), 3dMCGlauber (Bi-209 +
core-corona), iS3D (5 patches) and the UrQMD afterburner (3 patches), all
vendored in `patches/` and applied by the `install_*.sh` scripts. Details of
each bug are in §8. **To start from zero, the recommended route is §14**
(installation → checks → first run → first analysis).

> Some script names, directory names and example run names keep their
> original Spanish spelling (e.g. `mi_corrida` = "my_run"). They are only
> labels; renaming them is not needed.

---

## 1. Prerequisites

| Package    | What for                            | Installation (Ubuntu/Debian)                                  |
| ---------- | ----------------------------------- | ------------------------------------------------------------- |
| g++        | compile MUSIC                       | included in `build-essential`                                 |
| cmake      | generate the build                  | `sudo apt install cmake`                                      |
| git        | clone the repos                     | `sudo apt install git`                                        |
| libgsl-dev | interpolation (required by MUSIC)   | `sudo apt install libgsl-dev`                                 |
| Python 3   | yield analysis (`ptdist.py`)        | `sudo apt install python3 python3-numpy python3-matplotlib`   |

**Watch out for `libgsl-dev` specifically:** some systems already ship
`libgsl28` (the runtime library) but not the development headers. If
`libgsl-dev` is missing, `cmake` still compiles MUSIC but **without GSL and
without a hard error**: the binary is incomplete and fails in confusing ways
later. `install_music.sh` (below) checks this explicitly before compiling.

---

## 2. Installation

```bash
git clone https://github.com/isadoji/music-install.git
cd music-install
./install_music.sh                       # installs into $HOME/Software/MUSIC
# or, to choose where:
./install_music.sh /path/of/your/choice/MUSIC
```

The script:

- Checks dependencies before compiling (fails with a clear message if
  something is missing, instead of leaving you a broken binary).
- Clones `MUSIC-fluid/MUSIC` and checks out the pinned commit (§9).
- Compiles with `cmake` + `make`, showing the full error if something fails
  (no `| tail` hiding the real output).
- Checks at the end that `build/src/MUSIChydro` exists and is executable.

When it finishes, tell the scripts of this repo where it was installed:

```bash
export MUSIC_DIR=$HOME/Software/MUSIC     # or the path you chose
```

(Add it to your `.bashrc` if you use it often. If you do not export it,
`run_music.sh` and `slurm_music.sh` assume `$HOME/Software/MUSIC` by
default.)

---

## 3. Running locally (one event)

This repo ships an example real IP-Glasma initial condition
(`ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat`, Au+Au 200 GeV) and its config
(`configs/200GeV_hotQCD.inp`), ready to use:

```bash
./run_pipeline.sh my_run configs/200GeV_hotQCD.inp \
    ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat
```

This runs mode 2 (hydro evolution) → mode 3 (thermal spectra) → mode 4
(spectra + decays), one after the other, waiting for each step to finish.
It takes ~45-60 min in total on a normal machine (mode 2 dominates).

Output in `runs/my_run/`:

- `run_mode2.log`, `run_mode3.log`, `run_mode4.log`: progress of each step
- `particleInformation.dat` / `yptphiSpectra.dat`: thermal spectra (mode 3)
- `FparticleInformation.dat` / `FyptphiSpectra.dat`: spectra with
  resonance decays (mode 4); these are the ones compared with experimental
  data

If you only want one specific step (for example only the hydro evolution):

```bash
./run_music.sh my_run configs/200GeV_hotQCD.inp \
    ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat 2   # 2=evolution, 3=spectra, 4=decays
```

---

## 4. Bi+Bi at 9 GeV (NICA): 3D MC-Glauber initial condition

At low energies (NICA regime) the IP-Glasma initial condition of section 3
does not apply: a 3D initial condition with net baryon number and a
non-boost-invariant evolution are needed. This repo adds the pipeline for
that, using [3dMCGlauber](https://github.com/chunshen1987/3dMCGlauber) (same
author as MUSIC) to generate the initial conditions read by
`Initial_profile 13`.

```bash
./install_3dmcglauber.sh                       # installs into $HOME/Software/3dMCGlauber
export GLAUBER_DIR=$HOME/Software/3dMCGlauber   # or the path you chose

./generate_bibi_ic.sh initial/BiBi_9GeV_event0.dat
./run_music.sh my_run_bibi configs/BiBi_9GeV.inp initial/BiBi_9GeV_event0.dat
```

What each piece does:

- **`install_3dmcglauber.sh`**: clones and compiles 3dMCGlauber, and applies
  two patches:
  - `patches/3dmcglauber_add_bi_nucleus.patch`: the Bi-209 nucleus (R=6.96 fm,
    a=0.537 fm, convention of [arXiv:2401.00619](https://arxiv.org/abs/2401.00619))
    is not shipped with 3dMCGlauber.
  - `patches/3dmcglauber_core_corona_split.patch`: adds the core/corona
    split of QCD strings (core iff both endpoint nucleons have n_coll≥2,
    Bozek/Petrovici convention) as a **parameter** of the input file
    (`output_core_corona_split 1`), plus an a-priori density variant
    (`output_corecorona_density_diag`,
    `output_core_corona_density_split` + `core_corona_density_threshold`).
    By default (`0`/flag absent) the behaviour is identical to upstream: it
    is strictly additive, the same convention as `EOS_to_use 20` for 2DTExS
    (§8.1): one single build, switched on/off with a parameter, no separate
    build per project.
- **`generate_bibi_ic.sh`**: runs `3dMCGlb.e` with
  `glauber_configs/BiBi_9GeV.input` (√s_NN=9 GeV, `b_max 2` fm → central
  collisions only) and **trims the output file to 25 columns**. This is
  needed because the installed 3dMCGlauber writes 30 columns (it includes
  new electric-charge transport fields that MUSIC `public_stable` does not
  read yet); without the trim MUSIC aborts with
  `the format of file...is wrong`.
- **`configs/BiBi_9GeV.inp`**: uses `Initial_profile 13`,
  `EOS_to_use 14` (`neos_bqs`, lattice EOS at finite μ_B, shipped with
  MUSIC, no patches needed), `Include_Rhob_Yes_1_No_0 1` and
  `boost_invariant 0`. Grid resolution and evolution time are deliberately
  reduced (smoke test, minutes on a laptop); for real production, raise
  them to those of `example_inputfiles/3D_dynamical/music_input_mode_2` in
  MUSIC and run on a cluster (§5).

**Validated:** this pipeline was run end to end (event with Npart=393,
b=0.32 fm → mode 2 hydro evolution) and produced a non-empty freeze-out
surface, with net baryon number and temperature evolving in a physically
consistent way. For production, the 3+1D MUSIC surface (`surface.dat`,
mode 2) is sampled with iS3D (`mode 8`, `dimension 3`) and passed through
the UrQMD afterburner, not through MUSIC modes 3/4: that is how all the
Bi+Bi 5.8/7.7 GeV campaigns with both EOSs were run (see §11, §12 and §14).
The comparison between the two EOSs is in §11.

### When to set μ_B ≠ 0? (`Include_Rhob_Yes_1_No_0`)

If other species and/or energies are run in the future, the criterion for
`Include_Rhob_Yes_1_No_0` is not "the default" but depends on the collision
energy:

- **High energies (200 GeV and above, e.g. Au+Au/Pb+Pb at top RHIC/LHC):**
  leave `Include_Rhob_Yes_1_No_0 0`. Baryon transparency is almost total
  (the nuclei pass through each other), μ_B at midrapidity is small
  (~20-25 MeV from STAR/PHENIX p/p̄ ratio extractions), and the standard
  initial condition there (boost-invariant IP-Glasma, §3) **carries no net
  baryon current**, only energy density. Switching the flag on without an
  IC that provides baryons would be useless (μ_B would stay 0 in practice);
  to get a real μ_B at these energies you would also need a 3D IC with
  "dynamical initialization"/stopping (e.g. 3dMCGlauber), not just the
  flag.
- **Low energies (NICA/BES regime, e.g. Bi+Bi 9 GeV, Au+Au ≲20 GeV):**
  use `Include_Rhob_Yes_1_No_0 1`, **mandatory**. Baryon stopping is huge
  and the system is baryon dense (finite μ_B, of order hundreds of MeV),
  which is exactly what these energies are meant to explore. This only
  makes physical sense if in addition:
  - the IC is 3D with net baryons (3dMCGlauber, `Initial_profile 13`, as
    in this section), and
  - the EOS depends on μ_B (`EOS_to_use 14`, `neos_bqs`, or equivalent;
    **do not** use a μ_B=0 EOS such as `EOS_to_use 2`/hotQCD with the flag
    on, that would be inconsistent).

  `turn_on_baryon_diffusion 0` (as in `BiBi_9GeV.inp`) is valid as a first
  approximation (ideal baryon evolution, no diffusion). If later you want
  to tune the shape of the net-baryon rapidity distribution (e.g. compare
  against the STAR BES net-proton peak), that is the next parameter to
  switch on, with a non-zero `kappa_coefficient`.

---

## 5. Running in parallel (SLURM cluster)

```bash
./submit_jobs.sh 10 configs/200GeV_hotQCD.inp \
    ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat my_prefix
```

Submits 10 independent jobs to SLURM (`my_prefix_ev01` … `my_prefix_ev10`),
each running the full pipeline (2→3→4) via `slurm_music.sh`. They run in
parallel automatically if the cluster has room; nothing else to
orchestrate.

**Note on "events":** all of them use the same IP-Glasma initial condition
(MUSIC hydro evolution is deterministic, there is no Monte Carlo sampling in
modes 2/3/4). For real event-by-event statistics you need different
IP-Glasma initial conditions, or a separate Monte Carlo sampling pipeline
(e.g. iS3D) on the freeze-out surface.

**Before your first submission, check your cluster's partitions:**

```bash
sinfo -o "%P %l"        # lists partitions and their time limit
```

`slurm_music.sh` deliberately does not set a partition (names vary between
clusters). If your site has no default partition, pass it in the `sbatch`
call (edit `submit_jobs.sh` or call `slurm_music.sh` directly):

```bash
sbatch --partition=<name> --job-name=ev01 slurm_music.sh \
    configs/200GeV_hotQCD.inp ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat
```

Monitor with:

```bash
squeue -u $USER
tail -f runs/my_prefix_ev01/music.log
```

**To compare different configs in parallel** (for example two values of
`s_factor`, or two EOSs if you have a modified MUSIC), launch them as
separate jobs with different names; it is the same mechanism, just with
different `configs/`:

```bash
mkdir -p runs/runA runs/runB
sbatch --job-name=runA slurm_music.sh configs/configA.inp ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat
sbatch --job-name=runB slurm_music.sh configs/configB.inp ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat
```

(The `mkdir -p runs/<name>` before each `sbatch` is required: SLURM opens
the log file as soon as the job starts, before the script itself creates
its output directory.)

---

## 6. Checking yields

Once a run has finished (`FparticleInformation.dat` and
`FyptphiSpectra.dat` exist in its `runs/<name>/`):

```bash
python3 ptdist.py runs/my_run
```

It prints a table of thermal vs. post-decay `dN/dy` for π±, K±, p, p̄, the
total `dN_ch/dη` compared with PHENIX 0-5% (680), the `decay_factor`
measured in that run (post-decay / thermal, not an assumed value), and the
actual `s_factor` used (read automatically from `runs/my_run/music_input`,
no need to pass it by hand). It also saves a plot in
`runs/my_run/ptdist_thermal_vs_decay.png`.

> **Fixed 2026-12-14:** earlier versions of `ptdist.py` integrated the
> spectrum without the `p_T` Jacobian (corresponding row in §8.1) and
> overestimated `dN/dy` by ~4×; the example numbers in this section and in
> §7 come from that version and only illustrate the format.

At the end it prints the calibration point already formatted for
`s_factor_calibrate.py` (§7), ready to copy/paste:

```
Calibration point for s_factor_calibrate.py:
  --decay-factor 2.175 --points 0.045:454.0
```

**Without `music_input` in the run_dir** (for example if you copied only the
`.dat` files without the rest of the run): `ptdist.py` prints a warning and
skips the `s_factor` and the calibration point, but the rest of the table is
computed anyway.

**Without a display (cluster over SSH without X forwarding):** `ptdist.py`
detects automatically that there is no `$DISPLAY` and uses a
non-interactive backend (saves the PNG without trying to open a window).

---

## 7. Calibrating `s_factor`

### Why it must be tuned (physically)

`s_factor` rescales the initial IP-Glasma energy density
(`ε_actual = s_factor × ε_IPGlasma`) before the hydrodynamic evolution
starts. It has to be tuned because that ε does not come with a
normalization fixed from first principles:

- IP-Glasma computes ε from the classical evolution of gluon fields (CGC)
  up to a very early time (τ₀~0.4 fm/c): the system is not yet thermalized,
  these are classical fields, not a fluid in local equilibrium.
- The absolute normalization of that calculation depends on parameters not
  fixed from first principles (coupling, IR regularization, fit to DIS data
  extrapolated to heavy-ion kinematics), and on how efficient early
  thermalization is, which the IP-Glasma calculation does not predict by
  itself.
- The fraction of that "pre-equilibrium" energy that ends up as thermal
  energy of the fluid also depends on the EOS you evolve with
  (`EOS_to_use`); that is why `hotQCD` and `2DTExS` need a different
  `s_factor` even when they start from the same raw IP-Glasma profile.

For this reason the global normalization of the final multiplicity
(`dN_ch/dη`) is left as a free parameter and fixed by comparing with a
reference value (measured experimental multiplicity, or a prediction from
another model such as UrQMD when there are no data, e.g. at NICA). What the
model does predict and is **not** touched by `s_factor` are the shapes:
v_n, event-by-event fluctuations, centrality dependence.

### How the tuning is done: `s_factor_calibrate.py`

0. **`decay_factor` is measured, not assumed.** You need at least one full
   run (mode 2→3→4) at the energy/EOS of interest to measure it; it cannot
   be obtained from a mode 2→3-only run, because it needs the post-decay
   `F*` files. If you already have a full run,
   `python3 ptdist.py runs/my_run` (§6) gives you the `decay_factor` and the
   first calibration point ready to use. If you are trying a new
   system/energy (e.g. Bi+Bi at 9 GeV, with no experimental reference data),
   run the full pipeline once with any reasonable starting `s_factor` just
   to measure its own `decay_factor`; do not reuse the one from another
   energy/EOS without thinking (at finite μ_B the freeze-out chemistry is
   different, so the 200 GeV `decay_factor` does not carry over to NICA).

1. Run **only mode 2→3** (no mode 4, to save the decay time) with a trial
   `s_factor`:

   ```bash
   ./run_music.sh my_run configs/my_config.inp \
       ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat 2
   ./run_music.sh my_run configs/my_config.inp \
       ipglasma/200GeV/epsilon-u-Hydro-t0.4-0.dat 3
   ```

   and measure the total thermal `dN_ch/dη` (sum of charged species from
   `particleInformation.dat`/`yptphiSpectra.dat`, same method as
   `ptdist.py`).

2. With one or more `(s_factor, thermal dN_ch/dη)` points measured this
   way, ask for the next suggested `s_factor`:

   ```bash
   python3 s_factor_calibrate.py --target-exp 680 --decay-factor 1.993 \
       --points 0.045:171.5 0.176:298.4
   ```

   - `--target-exp`: experimental (or reference) multiplicity for that
     energy/system/centrality.
   - `--decay-factor`: ratio post-decay / thermal `dN_ch/dη` (measured in a
     previous full run with mode 4; ~2.0 is typical with the freeze-out of
     this repo).
   - `--points`: measured `s_factor:thermal_dN_ch/dη` pairs.

   With **a single point** the script assumes the ideal exponent `n=3/4`
   (`dN_ch/dη ∝ s_factor^(3/4)`, exact only for a conformal EOS without
   viscosity). With **two or more points** it fits the actual exponent `n`
   by log-log regression instead of assuming it; this is needed for viscous
   and non-conformal EOSs such as `hotQCD`/`2DTExS`, where `n` deviates from
   3/4.

3. Iterate: run mode 2→3 with the suggested `s_factor`, measure again, and
   repeat until the thermal result is within your tolerance of the target.
   Only at the very end, with the calibrated `s_factor`, run the full mode 4
   to compare with experimental data.

---

## 8. Known problems

This section collects **all installation/run bugs found so far in the full
chain** (MUSIC + IP-Glasma + 3dMCGlauber + iS3D + UrQMD + CRAB3/`be`),
gathered during the Bi+Bi/AuAu campaigns in our analysis repositories
(`music`, `music/c3`, `urqmd`). The idea is that a new installation (laptop
or cluster) can apply all these fixes at once instead of rediscovering them
one by one. The MUSIC, 3dMCGlauber, iS3D and UrQMD fixes are already
vendored in this repo (`patches/`, `install_*.sh`, `apply_music_fixes.sh`):
cloning and running the `install_*.sh` scripts applies them automatically.
`be/` (Python C2/C3) still lives in the `music` repo and its fixes are listed
here for reference only; they must be applied by hand in that checkout. See
also §9 for the full installation flow from scratch and the end-to-end
sanity check, and §10 for the `hic-chain` Skill (these same pitfalls as
instructions for Claude Code, plus automatic checks).

Machine names that appear below (`doramilaje`, `acaxees`, `itzalan`, `xook`)
are the authors' local workstation and clusters; they only document where a
problem was seen.

### 8.1 MUSIC (core)

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Could NOT find GSL` in cmake, or strange behaviour later | `libgsl-dev` (headers) missing, even if `libgsl28` is installed | `sudo apt install libgsl-dev`, then delete `build/` and recompile from scratch |
| `sbatch: error` or the job fails instantly with `mkdir: Permission denied` | the `--output` directory did not exist before submitting the job | `mkdir -p runs/<name>` before `sbatch` (see §5) |
| SLURM job fails immediately with no useful log | partition does not exist on your cluster | check `sinfo -o "%P"` and use `--partition=<yours>` |
| GSL crash `x values must be strictly increasing` in `interp.c` | `min_pt` exactly 0 | use `min_pt 0.01` (already so in `configs/200GeV_hotQCD.inp`) |
| MUSIC cannot find `./outputs` in mode 3 | the directory must be created beforehand | handled automatically by `run_music.sh`/`slurm_music.sh` |
| `the format of file...is wrong` reading `strings_event_N.dat` (Bi+Bi pipeline, §4) | 3dMCGlauber writes 30 columns, MUSIC `public_stable` expects at most 25 | use `generate_bibi_ic.sh` (it already trims) instead of the raw `3dMCGlb.e` output |
| `Can not open EOS files: ./EOS/...` running Bi+Bi (§4) | MUSIC looks for `./EOS` relative to the run directory, not to `MUSIC_DIR` | handled automatically by `run_music.sh` (`EOS/` and `tables/` symlinks) |
| `free(particleList)` hangs in large runs of `freeze_pseudo.cpp` | known upstream MUSIC bug in the memory cleanup at the end of freeze-out | `./apply_music_fixes.sh $MUSIC_DIR` (this repo, `patches/freeze_pseudo.patch`): removes the problematic `free()` |
| `EOS_to_use 20` (2DTExS) not recognized / rejected when reading the input | stock MUSIC `read_in_parameters.cpp` only accepts EOS ≤ 14 | included in `./apply_2dtexs.sh $MUSIC_DIR` (see next row) |
| 2DTExS calibrated but MUSIC cannot find `EOS/2DTExS/EoS2DTExS.dat`, or stock MUSIC `eos.cpp`/`CMakeLists.txt` do not register EOS 20 | the 2DTExS EOS (code + 41 MB table) used to live only in the `music` repo (`music_patches/`), which in turn copied it from `epos/src/MSt/EoS2DTExS.dat`; a checkout without `epos/` next to it silently left `EOS_to_use 20` broken | **already vendored in this repo** (`patches/2dtexs/`: `eos_2dtexs.{h,cpp}`, `eos.cpp`, `CMakeLists.txt` and the table `EoS2DTExS.dat`, 41 MB, checksum verified against the `epos/` original): `./apply_2dtexs.sh $MUSIC_DIR` installs everything (new files + replacement of `eos.cpp`/`CMakeLists.txt` + the two previous patches + the table) and recompiles in one step; it no longer depends on a separate `epos/` checkout |
| `s_factor` calibrated for one EOS/energy is reused without re-measuring for another EOS/energy and the result is far from the target | `s_factor`/`decay_factor` are NOT transferable between EOSs or energies (different freeze-out chemistry, especially at finite μ_B) | always measure `decay_factor` with a full run (mode 2→3→4) of the new EOS/energy before calibrating (§7, step 0) |
| A string's `it->norm` comes out ~1e12-1e14 in `HydroSourceStrings::compute_norm_for_strings()` (seen in 0.9% of the strings of a real IC, Bi+Bi 5.8 GeV campaign) | for a string with `eta_s_right < eta_s_left` (reversed span) `E_string_norm` is strongly negative instead of close to zero; the original `std::max(E_string_norm, small_eps)` is sign-blind and ends up using `small_eps` as denominator | `./apply_music_fixes.sh $MUSIC_DIR` (this repo, `patches/hydro_source_strings_norm_clamp.patch`): clamps by magnitude, `std::max(std::abs(E_string_norm), small_eps)` |
| MUSIC aborts mid-evolution with `The maximum energy density increased by more than facotor of 2! This should not happen!` (sic) and does not write a complete surface | stability check in `evolve.cpp` (after `source_tau_max`, ε_max may not grow by more than ×2): numerical instability for that IC + `s_factor` combination. Seen in AuAu 130 GeV T150: `s_factor 0.1456` blows up at τ≈2.87 fm/c, reproducible and independent of the number of threads; `0.14` and `0.16` run stably | not an installation problem: choose a stable neighbouring `s_factor` (or lower `dt`/raise the resolution if that exact value is needed); **never** use the partial surface of an aborted run; always check the end of the MUSIC log before sampling |
| `s_factor` calibration ~4× too dilute (the measured thermal `dN/dy` comes out ~4× larger than the real one, so the suggested `s_factor` comes out much lower than needed) | `(F)yptphiSpectra.dat` stores `dN/(dy p_T dp_T dφ)` [GeV⁻²] (`freeze_pseudo.cpp`); integrating `∫dp_T` without the `p_T` Jacobian overweights the soft bins of the quadratic p_T mesh. The same bug was found 3 times (Bi+Bi `sfactor_scan` 2026-08-28, AuAu 130 `yield_check.py` 2026-12-13, and this repo's `ptdist.py`) | fixed in `ptdist.py` (2026-12-14): `N = ∫dy ∫p_T dp_T ∫dφ`. Calibration points and `decay_factor` values printed by earlier versions of `ptdist.py` (including the numerical examples of §6/§7 and the `s_factor 0.043` of `configs/200GeV_hotQCD.inp`) **are not valid**: re-measure |

### 8.2 Initial conditions: IP-Glasma / 3dMCGlauber

| Symptom | Cause | Fix |
| --- | --- | --- |
| IP-Glasma seems to hang / "runs out of memory" at 24-64-195 GB without finishing | it is not a real OOM: it is an **infinite loop** because `nucleusConfigurations/Au197.bin.in` (or the relevant nucleus) is missing | download the nucleus `.bin.in` file from the `glaubernucleusconfigs` repo (bitbucket) before running; with the file present the real usage is ~1.2 GB and it takes ~8 min |
| Freeze-out surface with the wrong τ / file name different from what downstream scripts expect | `maxtime` in the IP-Glasma input must be **0.4**, not 0.6 (0.6 produces a file with τ=0.6 instead of τ=0.4); also, new IP-Glasma builds renamed the output to `epsilon-u-Hydro-TauHydro-0.dat` (previously `epsilon-u-Hydro-t0.4-0.dat`) | set `maxtime 0.4` explicitly; if the build is recent, update any script that looks for the old file name |
| `the format of file...is wrong` reading `strings_event_N.dat` | 3dMCGlauber (installed build) writes 30 columns (includes electric-charge transport fields), MUSIC `public_stable` expects at most 25 | use `generate_bibi_ic.sh` (trims to 25 columns), see §4 |
| Reproducing a 200 GeV IC with a Qs table recycled to another energy does not give identical Npart | IP-Glasma Qs tables are tabulated per energy; reusing the 200 GeV one in the absence of one for the new energy introduces a small bias (~2%) in Npart | document explicitly when a Qs table from another energy is being recycled; do not assume exact reproducibility |
| Bi-209 nucleus not available in stock 3dMCGlauber | stock 3dMCGlauber does not include the Bi-209 parametrization (R=6.96 fm, a=0.537 fm, arXiv:2401.00619 convention) | apply `patches/3dmcglauber_add_bi_nucleus.patch` from this repo via `install_3dmcglauber.sh` |
| Need to separate "core" vs. "corona" strings (Bi+Bi core-corona project), which until now lived in a separate personal build with no tracked patch | the core/corona classification (core iff both endpoint nucleons have n_coll≥2, Bozek/Petrovici convention) + an optional a-priori density diagnostic was never saved as a patch in this repo, it only existed as an uncommitted diff in a local checkout | `patches/3dmcglauber_core_corona_split.patch`, applied automatically by `install_3dmcglauber.sh`: strictly additive, default `0` (no change in behaviour), switched on with `output_core_corona_split 1` in the input; same convention as `EOS_to_use 20` (§8.1): a parameter, not a separate build |

### 8.3 iS3D (particle sampling on the freeze-out surface)

| Symptom | Cause | Fix |
| --- | --- | --- |
| **p̄/p, n̄/n, Λ̄/Λ very asymmetric even at μ_B≈0** (p̄/p ~2.4 instead of ~1), inflated K/π, systematically low baryons | **Critical bug in `deltafReader.cpp`**: `Deltaf_Data::calculate_bilinear` indexes the δf table as `f_data[iT][imuB]`, but the loader stores it as `f_data[iB][iT]` (transposed axes); with `include_baryon 1`, **every** δf coefficient (F, G, betabulk, betaV, betapi) is read from the wrong table cell (e.g. G=1.65 instead of 0 at μ_B=0); it can also read out of range if `iT>80`. The `include_baryon 0` path (cubic spline) is NOT affected; pure mesons (π) barely change | `./install_is3d.sh` (this repo) applies `patches/iS3D_deltafReader_bilinear_fix.patch` automatically when cloning; **check that any new iS3D installation has it before using it for physics with baryons** |
| Quick workaround if you cannot recompile right away | same bug as above | set `include_baryon 0` in `iS3D_parameters.dat` (forces the unaffected spline path); only valid for surfaces with μ_B≈0 |
| **K⁺/K⁻≈1, K⁰/K̄⁰≈1 and inflated Λ/Λ̄** with MUSIC surfaces at finite μ_B (Bi+Bi 5.8 GeV: K⁺/K⁻=1.006 instead of ≈2.2; Λ/Λ̄=99 instead of ≈42), even though the surface carries μ_S/T≈0.45 | **iS3D only uses μ_B**: the `mode 8` reader read μ_S and μ_Q from the surface and dropped them, and `Deltaf_Data::compute_particle_densities` computes the per-species densities with `chem = B·μ_B/T` (with `fast 1` they are evaluated only once with the surface averages). Every strange species comes out as if μ_S=0 (found 2026-10-23) | `./install_is3d.sh` applies `patches/iS3D_muS_muQ_chemical_potentials.patch`: the `mode 8` reader averages μ_S, μ_Q over the surface (lines 6-7 of `average_thermodynamic_quantities.dat`) and the densities use `chem = (B·μ_B + S·μ_S + Q·μ_Q)/T`; the momentum shape still uses B·μ_B per cell (kaons/hyperons are almost Boltzmann). Verified on 2000 Bi+Bi 5.8 GeV events: K⁺/K⁻ 1.006→2.170, Λ/Λ̄ 98.7→41.4, p/p̄ 105→90, π⁺/π⁻ 1.024→0.928 (all = e^{2Σqμ/T}), primary π⁺/event −4.4%. When running, the output must print `muSQ patch: (T, muB, muS, muQ) = ...` with μ_S≠0 |
| A 3+1D MUSIC surface (binary `surface.dat` from `FindFreezeOutSurface_Cornelius`) cannot be read by a freshly cloned iS3D: upstream only has `mode 0`–`7` (the MUSIC readers, `mode 4`/`6`, are boost-invariant and text) | the `mode 8` reader (`read_surf_VH_MUSIC_3p1D`, **binary** 3+1D MUSIC surface, 34 float32 per cell) is a **local extension, it does not exist upstream**; a clean iS3D clone does not have it | `./install_is3d.sh` applies `patches/iS3D_mode8_music_3p1d_reader.patch` and installs `configs/iS3D_parameters_music3p1d.dat` as `iS3D_parameters.dat` (mode 8, dimension 3, df_mode 2, include_baryon 1, set_FO_temperature 0 = the cluster production parameters) |
| `Error: (T,muB) outside df coefficient table. Exiting...`: the whole sampling aborts because of a single surface cell with T or μ_B outside the δf table (e.g. T just below T_min in corona cells) | `Deltaf_Data::calculate_bilinear` prints `Error: (T,muB) outside df coefficient table. Exiting...` and calls `exit` instead of clamping | `./install_is3d.sh` applies `patches/iS3D_deltafReader_table_clamp.patch` (clamps (T, μ_B) to the table edge for that cell) |
| Smooth spectra (`operation 1`) with a spurious p_T-independent floor / azimuthal stripes | the per-chunk buffer of `calculate_dN_pTdpTdphidy` was not reset to zero; cells skipped by `u·dσ≤0` inherited the value of the previous chunk | `./install_is3d.sh` applies `patches/iS3D_smooth_kernels_chunk_memset.patch` (does not affect `operation 2` sampling) |
| `pdg 0` in the final f19 (≈11 particles/event in AuAu 130), missing pions, and afterburner chunks cut by `STOP 137` | with `hrg_eos 2` (SMASH table, 444 species, upstream default) iS3D samples ~190 resonances that UrQMD 3.4 does not know (a₀(980) `9000211`, f₀(500), π₁(1400), K₃*(1780)…): they go through the afterburner without decaying and their products never appear. It happened twice (Bi+Bi 2026-09, AuAu 130 T150_1M 2026-12-10) | `./install_is3d.sh` sets `hrg_eos 1` (table `pdg-urqmd_v3.3+.dat`) and `PDG/chosen_particles.dat = chosen_particles_common_to_smash_urqmd.dat` (256 species, all known to UrQMD). Check beforehand with `check_is3d_hrg.sh params <iS3D_parameters.dat> <chosen_particles.dat>` and afterwards with `check_is3d_hrg.sh f19 <native f19>` (§10) |
| **All hadrons emitted at z=0** (σ_z≈1.9 fm against STAR's R_long≈7 fm), C2 with a broad tail, in 2+1D runs (IP-Glasma + `boost_invariant 1`) | `dimension 3` takes η_s from the surface cell, which on a 2+1D surface is always 0. With a boost-invariant surface `dimension 2` must be used: iS3D draws y uniformly in \|y\|<`y_cut` and η_s from the Cooper-Frye weight (z = τ sinh η_s). It affected all AuAu 130/200 GeV femtoscopy prior to 2026-12-13 | `dimension` must match the surface: **3 for 3+1D MUSIC** (Bi+Bi, installed `iS3D_parameters.dat`), **2 for 2+1D** (`iS3D_parameters_2p1d.dat` installed by `install_is3d.sh`: `dimension 2`, `y_cut 2`, `eta_cut 4`). Check beforehand with `check_is3d_dimension.sh params <iS3D_parameters.dat> <MUSIC input>` and afterwards with `check_is3d_dimension.sh events <iS3D event file>` (§10) |

### 8.4 UrQMD (afterburner / cascade)

| Symptom | Cause | Fix |
| --- | --- | --- |
| Compilation failure with gfortran ≥ 10 (`Type mismatch`, `Rank mismatch`, etc.) | UrQMD 3.4 is legacy Fortran; gfortran ≥10 tightened type/argument checking by default | `./install_urqmd.sh` (this repo) downloads the tar from `urqmd.org` and applies `patches/urqmd_Linux.mk.patch` automatically: adds `-std=legacy -fallow-argument-mismatch -ffixed-line-length-none` before compiling |
| `tar: This does not look like a tar archive` when running `install_urqmd.sh` ("successful" download) | **`urqmd.org` no longer serves `urqmd-3.4.tar` directly**: the whole domain redirects (301→301→200) to the maintainer's personal page at `itp.uni-frankfurt.de`, which today only publishes **UrQMD 4.0** (`.tar.gz`); `curl -f` does not detect the problem because the landing page answers HTTP 200, not 404, so it downloads HTML instead of the tar | `install_urqmd.sh` now validates the downloaded file with `tar tf` and fails with a clear message instead of letting `tar xf` fail cryptically (fix applied 2026-10-01). The 3.4 tar is no longer downloadable automatically: obtain it by hand (ask `urqmd@urqmd.org`) or copy it from a checkout that already has it (not vendorable in this repo because of the urqmd.org license), and place it at `<URQMD_DIR>/../urqmd-3.4.tar` before running the script (it detects it and skips the download) |
| All events of a centrality campaign come out with the **same b** (e.g. exactly b=3.77 fm instead of distributed in [0, 3.77]) | `input.f:686`: `imp X` (lowercase, X>0) fixes b=X for all events; only `imp -X` or `IMP bmin bmax` (uppercase, `input.f:701`) sample b. It bit all 3 fixed-centrality campaigns (2026-10-22) | use `IMP 0.0 <bmax>`; check with `skills/hic-chain/checks/check_urqmd_input.sh` beforehand and `check_b_range.sh <f19> 0 <bmax>` afterwards (§10) |
| `f19` comes out empty (0 events) even though the input explicitly asks for it | **the flag is inverted**: listing an output unit (`fXX`) in the UrQMD input **suppresses** it (`bfXX=.true.` → not written), it does not enable it | to keep only `f19`, list the ones you do **not** want in the input: `f13 f14 f15 f16 f18 f20` (keep f19/f20 as needed); do NOT list `f19` directly |
| Loss of events per chunk (3–43% depending on config) in the afterburner, wrongly attributed to OOM | UrQMD 3.4 aborts with `stop 137` from `anndec.f:285` (`anndex(dec)`, ityp 139, m=2.112 GeV, no decay channel, all branching probabilities zero); it is UrQMD's own exit code, NOT memory (any comment in SLURM scripts saying "OOM" is wrong) | recognize `stop 137` as an internal UrQMD crash, not OOM. **Root cause found:** these are SMASH-table resonances that UrQMD does not know (`hrg_eos 2`, see §8.3): with `hrg_eos 1` + the 256 common species (default of `install_is3d.sh` since 2026-12-14) it has not been verified that they disappear entirely; if they still appear, run in small chunks so as not to lose the rest of the chunk |
| HBT radii/λ with an artificial dip near q≈30 MeV/c | the `f14`→native-f19 conversion introduced an artifact (Bug #1) | use UrQMD's native `f19` output directly, do not convert from `f14` |
| Freeze-out positions (`frr*`) zero/uninitialized in the afterburner provenance | the afterburner (Chun Shen's `urqmd_afterburner`) never seeded `frr*` when reading the iS3D list: non-interacting particles come out with freeze-out (0,0,0,0) (Bug #2). The fix used to live only as an uncommitted change in the cluster installation, **not** back-applied to old runs (e.g. AuAu200) | `./install_afterburner.sh <dir>` (this repo, 2026-10-23) clones the production commit `09eeac2`, applies `patches/urqmd_afterburner_frr_seed.patch` (`frr0/x/y/z = r0/x/y/z` in `output.f`) and generates `tables.dat` on the target machine; do not reuse old output generated before the fix for position physics (cτ, core/halo) |
| Concurrent afterburner tasks with the same random stream (byte-identical output for the same input); `rsd` in `uqmd.burner` has no effect | in old-event mode (`CTOption(40)=2`) `input()` returns before reading the burner (`input.f:454`) and `uinit` sets `fixedseed=.false.` with `ranseed=0`; then each event calls `sseed(0)` (`urqmd.f:66-68`), which reseeds with `time()` in **seconds**. Two processes starting an event in the same second share the stream. The seed in the `event#` header of `OSCAR.input` is read, but in `getoldevent`, too late for `fixedseed`. It does not duplicate events (the iS3D inputs differ) but correlates streams and is not reproducible; it applies to all previous runs | `patches/urqmd_afterburner_rseed_env.patch` (applied by `install_afterburner.sh`): `uinit` reads the environment variable `URQMD_RSEED>0` before `fixedseed`. Without the variable, behaviour identical to the original. Production scripts must pass a unique seed per chunk and check `fixed random number:` in the log. On a new machine `./install_afterburner.sh <dir>` is enough: if bitbucket does not answer it uses the vendored source `vendor/urqmd_afterburner-09eeac2.tar.gz` (`git archive` of the same commit), applies the 3 patches and ends with a self-test that fails if the binary ignores `URQMD_RSEED` (verified 2026-10-23: bitbucket and vendor installations give a binary and f19 identical to the reference machines with the same seed). Audit scripts and binaries with `skills/hic-chain/checks/check_afterburner_seed.sh [--bin <dir>] <scripts>` (§10). Cascades: `check_urqmd_input.sh` warns if `rsd` is missing or is a fixed number |
| `f20`/`f19` freeze-out positions look different from those of a converted `.f14` | `f20`'s `osc99_event` (final dump) writes `frrx/frry/frrz/frr0` (real freeze-out coordinates); `.f14`'s `file14out` writes `r0/rx/ry/rz` (free-streamed positions); **they are not the same quantity**, confirmed by reading `output.f` | always use native `f19`/`f20` for any analysis that depends on the real freeze-out position, never derive it from `.f14` |
| Freeze-out positions of particles that do not interact in the afterburner pile up at t=tmin, shifted by −v·(tform−tmin) along their trajectory (Bi+Bi 5.8 GeV: 39% of π⁺, ~6–8 fm; AuAu 130: 11%, ~3 fm) | the Bug #2 fix seeded `frr*` with `r0`, but `osc2u` (`procev.f`) has already back-propagated everything to tmin and stores the real creation time in `tform` ("tformseed" bug, 2026-12-11) | new version of `patches/urqmd_afterburner_frr_seed.patch` (seeds with `tform` and the position propagated up to it), applied by `install_afterburner.sh`. **All previous NICA hybrid runs are affected** for position physics (C2/C3, core-halo; in AuAu 130 the effect on R is +0.9%): redo by replaying the afterburner on the saved iS3D output. Check: the f19 must not have a peak of particles at t=tmin |
| Pions from η, K⁰_S, Λ, Σ, Ξ, Ω missing from the UrQMD final state (C2 λ biased when comparing with data that include them) | UrQMD 3.4 (and 4.0) gives η zero width (`blockres.f`), has no K⁰_S/K⁰_L mixing and leaves weak-decaying hyperons stable: even with the correct table (`hrg_eos 1`) they come out stable | decay them **after** UrQMD with `scripts/decay_post_urqmd.py` (§13). This is exact because their lifetimes (cm, or 10⁵ fm for η) are much longer than the fireball and their daughters never rescatter; it includes a STAR-like DCA cut |

### 8.5 CRAB3 / `be` (C2/C3 correlations)

| Symptom | Cause | Fix |
| --- | --- | --- |
| CRAB3 aborts: `Increase NPHASEMAX in crab.cpp` | `crab.cpp`'s `#define NPHASEMAX 20000000` is a **static array of pointers** (`NBMAX=1`) that holds ALL π+ of ALL pooled events of the run; large campaigns (~1M events) exceed it | `./install_crab3.sh` (this repo) pins commit `7e885f5` and raises the constant to `200000000` with a `sed` over any value (upstream ships `5000`, not `20000000`: the old `patches/crab3_increase_nphasemax.patch` failed on a clean install, seen 2026-10-23; it also enables `MIXED_PAIRS_FOR_DENOM` and `NMAX_FOR_MIXING 200000` as in production); since it is an array of pointers, the real memory cost (BSS) only grows with the entries used, not with the declared size |
| `crab.e` segfaults at startup in a new directory | it writes results via `fopen()` without checking that `results/` exists | `mkdir -p results/` before running `crab.e` (or patch it to create the directory if missing) |
| Stack overflow / silent crash with a large `NMAX_FOR_MIXING` | `crab_main.cpp` declares the `MIXED_PAIRS_FOR_DENOM` arrays on the stack | `./install_crab3.sh` (this repo) applies `patches/crab3_nmax_mixing_heap_fix.patch`: moves them to the heap |
| The static `--mem` of the CRAB3 SLURM job falls short (OOM) or is far too large | the real multiplicity (π+/event) is only known after running the afterburner; `#SBATCH --mem=` is fixed statically at `sbatch` time and cannot be computed inside the same script | insert an intermediate "autosize" SLURM job (samples a real shard, projects the total, applies a margin) between the afterburner and the real CRAB3/`be` job; see `slurm_*_crab3_autosize.sh` in `music/BiBi_cascade_*GeV/*/` |
| `scontrol update JobId=<id> MinMemoryNode=<value>` fails with `Invalid MinMemoryNode value` | the field expects a plain integer in MB, not a `G` suffix | use MB (`MinMemoryNode=32768`), not `32G` |
| Comparing with a `crab3_qinv*.dat` gives a factor ~2 difference in R (fitted R half of the expected one) | **confirmed 2026-10-12/13**: column 1 of `crab3_qinv*.dat` already is the real `Qinv` in MeV/c, NOT `k=Qinv/2` as the header says (the header is wrong/ambiguous); any loader doing `q = 2 * d[:, 0] / 1000.0` doubles the real momentum and the Lévy fit (`q*R`) compensates with half the `R`; the same bug was found 3 times in the same project (`fit_plot_corecorona.py` 5.8GeV, `fit_figA3_crab3.py` + `make_report_77.py`/`make_report_fix_correlations_77.py` 7.7GeV) | use `q = d[:, 0] / 1000.0` (no doubling); do not trust the header label `k=(p2-p1)/2` without checking it against an independent estimator (e.g. the `R` of the project's own provenance-mixed estimator). **Pending**: check whether the same pattern affects `c3/code/be/validate_against_crab3.py`, `validate_against_crab3_auau200.py` and `AuAu_200GeV/c3/compare_auau1M_vs_crab3.py` (cluster), which read `ref_k = ref[:, 0]` without dividing by 2, unlike `validate_against_crab3_f19.py` which does divide; not yet verified whether they are the same bug or whether those AuAu reference `.dat` files use a genuinely different binning convention |
| `be/kernels.py` (or any driver calling it directly) gives a flat `C2≈1.000`, without error, with a 0–50 GeV axis instead of 0–50 MeV | `be/kernels.py` works in GeV/fm with reduced momentum `k=Qinv/2`; the wrappers `compute_c2_crab`/`compute_c2_batched` convert `maxmom_mev/1000` internally; a driver calling the numba kernel directly does **not** do that conversion, and the failure is silent (the job ends with exit 0 and arrays of the right shape, only the content is wrong) | always convert `maxmom_gev = maxmom_mev / 1000.0` before binning if `kernels.py` is called directly; validate against the pool-random estimator as a cross-check |
| `plotting.py`'s `plot_c2()` crashes with a negative `yerr` | it draws error bars on the reference curve without filtering the `-1` sentinel that some `.dat` files use for "no data" in a bin | mask `ref_err >= 0` before plotting (already fixed in `be/plotting.py`) |
| C3 with incorrect BE symmetrization (using `weight = w12*w13*w23`) | the product of pairwise weights is NOT the genuine identical-boson symmetrization for N=3; one must sum over the 3!=6 permutations of S_3 | use `kernels.triplet_be_weight()` (sums the 6 permutation phases directly from the four-vectors) |
| A `c3.py`/`c2.py` job with large `n_triplets`/`n_pairs` goes OOM/thrashes the machine | the original implementation kept EVERY sampled pair/triplet in memory (RSS scales linearly: 100M triplets→24GB, 400M→88GB; `n_pairs=2e8`→~30GB) | use the bounded-reservoir refactor (`reservoir_size`, already in `be/c2.py`/`c3.py`): RSS stays bounded independently of `n_pairs`/`n_triplets`; also run under `ulimit -v` as a safety belt for large jobs |
| `compute_c3_diagonal_crab` gives a suspiciously low plateau (~0.5-0.6) at large k | the mixed-denominator reservoir was filled ONLY with triplets already accepted by the diagonal cut, which biases the mixed reference | fill the reservoir unconditionally from every raw attempt; apply the diagonal cut only when binning numerator/denominator |
| A SLURM script fails with `No such file or directory` looking for another script "next to it" (`estimate_piplus.py`, etc.) | using `$(dirname "$0")`/`BASH_SOURCE` to locate its own directory does not work under SLURM: the script is first copied to a spool directory before running | hardcode `SCRIPT_DIR` as an absolute path (or try `$SLURM_SUBMIT_DIR` first) instead of deriving it at runtime (it recurred twice, in the 5.8 and 7.7 GeV campaigns) |
| A `glob`/expansion of many shard files fails with `Argument list too long` | shell expansion exceeds `ARG_MAX` with thousands of shard files | use `find ... -exec` or iterate over a list read from a file, not a direct glob on the command line |

---

## 9. Full chain (MUSIC → 3dMCGlauber → UrQMD → iS3D → CRAB3) and yield check

Just by cloning this repo you can install the full chain and run an
end-to-end sanity check, without bringing anything from the `music`/`urqmd`
repos:

```bash
git clone https://github.com/isadoji/music-install.git
cd music-install

./install_music.sh                 && export MUSIC_DIR=$HOME/Software/MUSIC
./apply_music_fixes.sh $MUSIC_DIR  # freeze_pseudo + read_in_parameters (§8.1)
./apply_2dtexs.sh $MUSIC_DIR       # EOS 20 (2DTExS) vendored, recompiles

./install_3dmcglauber.sh           && export GLAUBER_DIR=$HOME/Software/3dMCGlauber
./install_urqmd.sh                 && export URQMD_DIR=$HOME/Software/urqmd-3.4   # requires ../urqmd-3.4.tar (§8.4)
./install_is3d.sh                  && export IS3D_DIR=$HOME/Software/iS3D     # hrg_eos 1 + 256 species, 2+1D variant
./install_crab3.sh                 && export CRAB3_DIR=$HOME/Software/crab3
./install_afterburner.sh           && export URQMD_AB=$HOME/Software/urqmd_afterburner  # URQMD_RSEED self-test
```

All of them accept the target directory as first argument (e.g. a shared
group software area on a cluster) and are idempotent.

**Pinned versions.** Each installer checks out a fixed commit, the
production one; never `git pull`. The patches in `patches/` were generated
against those commits, and an unpinned clone silently installed another
version (MUSIC upstream is already at `85f4351`, seen 2026-10-23):

| component    | source                                   | pinned version                       | variable in the script |
| ------------ | ---------------------------------------- | ------------------------------------ | ---------------------- |
| MUSIC        | github MUSIC-fluid/MUSIC                 | `1fd9f40`                            | `MUSIC_COMMIT`         |
| 3dMCGlauber  | github chunshen1987/3dMCGlauber          | `b6059e2`                            | `GLAUBER_COMMIT`       |
| iS3D         | github derekeverett/iS3D                 | `ede5cd4`                            | `IS3D_COMMIT`          |
| CRAB3        | github chunshen1987/crab3                | `7e885f5`                            | `CRAB3_COMMIT`         |
| afterburner  | bitbucket Chunshen1987/urqmd_afterburner | `09eeac2` (+ `vendor/` fallback)     | `AB_COMMIT`            |
| UrQMD 3.4    | tar (no longer served by urqmd.org)      | `urqmd-3.4.tar`, md5 `7b858c35118313bce02b3407d95a82fd` | n/a |
| LHAPDF (optional, `WITH_LHAPDF=1`) | 3dMCGlauber `utilities/` | 6.2.1 + pdfset CT10nnlo | n/a |

To update a component: review the upstream diff against the pinned version,
change the variable, reinstall in a **new** directory, check that all
patches apply and validate against a reference run (never on top of the
production installation).

Each `install_*.sh` downloads/clones the corresponding source, applies the
needed patches from `patches/` (see §8 for the details of each bug) and
checks that the final binary is compiled and executable.

**Before investing compute time in the full hydro chain**, it is
recommended to validate the UrQMD installation by reproducing a reference
yield with a **standalone** cascade (no MUSIC/iS3D, pure UrQMD), which is
independent of any hydrodynamic assumption:

```bash
# option without SLURM (a single machine, uses all cores):
./scripts/run_urqmd_cascade.sh 100000 runs/urqmd_check

# option with SLURM:
mkdir -p urqmd_cascade_logs
sbatch --array=0-59 scripts/slurm_urqmd_cascade_array.sh \
    100000 runs/urqmd_check 90000

# in both cases, when it finishes:
python3 scripts/check_yield_urqmd.py runs/urqmd_check --target 85.75
```

`check_yield_urqmd.py` computes `dN(π+)/dy` in `|y|<0.5` over the produced
`.f19` files (native OSCAR1997A) and compares it with the reference value
**85.75** (central Bi+Bi, √s_NN=5.8 GeV, measured with 66,670 events,
Ayala et al. [arXiv:2401.00619](https://arxiv.org/abs/2401.00619) Table 1).
A large discrepancy indicates that some UrQMD patch (`fXX` flag semantics,
or the gfortran build patch) was not applied correctly, before spending
compute on the full hydro chain.

The complete step-by-step guide, with every solved installation bug
integrated in execution order (including the `iS3D`/UrQMD/CRAB3/`be` ones of
§8 that do not have their own `install_*.sh` in this repo), is in
[`install_xook_fullchain.tex`](install_xook_fullchain.tex) /
[`install_xook_fullchain.pdf`](install_xook_fullchain.pdf); it was
originally written for a new checkout on one of our clusters (`xook`), but
applies to any new machine.

---

## 10. Claude Code Skill: `hic-chain`

This repo ships a Claude Code **Skill** in
[`skills/hic-chain/`](skills/hic-chain/). It is the "for Claude" version of
§8: the pitfalls of the chain (UrQMD `imp`/`IMP`, CRAB3 column 1 = Qinv,
`be/` units, iS3D/MUSIC patches, cluster rules) written as instructions that
Claude reads **before** writing an input, a slurm script or an analysis,
plus a few deterministic checks that catch the mechanical mistakes. The
checks are plain bash and are useful without Claude too (§10.4).

### 10.1 What a Skill is and how it is loaded

A Skill is a directory with a `SKILL.md` file. Its header (frontmatter) has
a `name` and a `description`. Claude Code looks for Skills in
`~/.claude/skills/<name>/` (personal, valid in any project) and in
`<repo>/.claude/skills/<name>/` (project ones).

Loading happens in levels, to save context:

1. **Always:** only the `name` and `description` are visible to Claude.
2. **When the task matches the `description`** (e.g. "write the UrQMD
   input for 0–5%"), Claude loads the body of `SKILL.md`: the summary of
   rules and the table of which reference to read.
3. **Only if needed**, Claude reads `references/<code>.md` (the details,
   with line numbers and evidence) and runs the `checks/`.

It can also be forced by hand by typing `/hic-chain` in the Claude Code
prompt, or by asking "use the hic-chain skill".

### 10.2 Where it lives and the symlink

The source lives **in this repo** (versioned with git). Claude finds it
through a symlink:

```
~/.claude/skills/hic-chain  ->  ~/github/music-install/skills/hic-chain
```

So editing `skills/hic-chain/...` in the repo changes the Skill immediately
(nothing to copy), and `git pull` on another machine updates it.

**Create the symlink (new machine, or if it was deleted):**

```bash
cd ~/github/music-install
./skills/install_skills.sh        # idempotent: links every skills/*/SKILL.md
# equivalent by hand:
mkdir -p ~/.claude/skills
ln -s ~/github/music-install/skills/hic-chain ~/.claude/skills/hic-chain
```

**Check that it is there:** `ls -la ~/.claude/skills/` must show
`hic-chain -> .../music-install/skills/hic-chain`. If the repo is moved,
the symlink breaks: delete it (`rm ~/.claude/skills/hic-chain`, deletes only
the link, not the repo) and run `install_skills.sh` again. An already open
Claude Code session may need a restart to see a new Skill.

### 10.3 Structure

```
skills/
├── install_skills.sh          creates the symlinks in ~/.claude/skills/
└── hic-chain/
    ├── SKILL.md               frontmatter + short rules + table of references
    ├── references/
    │   ├── urqmd.md           imp/IMP, inverted fNN flags, f19 vs f14, stop 137
    │   ├── music.md           string clamp, EOS 9/14/20, s_factor, mode 4
    │   ├── is3d.md            the 5 patches, "muSQ patch" signal, event format
    │   ├── crab3_be.md        column 1 = Qinv, production config, be/ units
    │   └── cluster.md         sbatch without --time, CPUs, python, reference runs
    └── checks/
        ├── check_urqmd_input.sh   ERROR if `imp X` (fixed b); warns if `f19` listed, no `rsd` or fixed `rsd`
        ├── check_b_range.sh       b of an f19/f14 inside [bmin,bmax] and not constant
        ├── check_crab3_qinv.sh    ERROR if `2*d[:,0]` in a script that reads CRAB3
        ├── check_afterburner_seed.sh ERROR if a script runs ./urqmd.e without URQMD_RSEED or the binary lacks the patch
        ├── check_is3d_hrg.sh      ERROR if hrg_eos=2 / species unknown to UrQMD, or pdg 0 in an f19
        ├── check_is3d_dimension.sh ERROR if iS3D dimension does not match MUSIC boost_invariant, or sampled hadrons all at z=0
        ├── check_ref_protected.sh refuses to write into a reference or a non-empty dir
        ├── protected_refs.txt     list of reference runs (edit by hand)
        └── run_all.sh             urqmd + crab3 + afterburner + iS3D checks over a tree of scripts
```

`references/cluster.md` describes the authors' own cluster conventions;
adapt it to your site.

### 10.4 Running the checks (they also work without Claude)

```bash
S=~/.claude/skills/hic-chain/checks
$S/check_urqmd_input.sh scripts/slurm_urqmd_cascade_0-5.sh    # exit 1 if `imp X`
$S/check_b_range.sh output/urqmd_task_000.f19 0 3.77          # after the cascade
$S/check_crab3_qinv.sh ~/github/music                         # exit 1 if `2*d[:,0]`
$S/check_afterburner_seed.sh --bin $URQMD_AB ~/github/music   # exit 1 if URQMD_RSEED missing
$S/check_is3d_hrg.sh params $IS3D_DIR/iS3D_parameters.dat $IS3D_DIR/PDG/chosen_particles.dat
$S/check_is3d_dimension.sh params $IS3D_DIR/iS3D_parameters_2p1d.dat configs/200GeV_hotQCD.inp
$S/check_ref_protected.sh "$NEW_DIR" || exit 1                # in a launcher
$S/run_all.sh <directory with your run scripts>
```

The checks are bash + awk, need no Python, and run the same on any Linux
machine. Validated on 2026-10-23: `check_urqmd_input` on the real cascade
scripts (ok) and on one with `imp 3.77` (ERROR); `check_b_range` on the f19
of the b<1 pilot (106 events, b 0.16–1.00, mean 0.73 ok; range [0,0.5]
ERROR; constant b ERROR); `check_crab3_qinv` over the whole `music` repo (0
errors, there remain WARNs in AuAu200 scripts with `2.0*k if reduced_mom`,
which is the REDUCED_MOM convention and must be reviewed by hand).

### 10.5 Adding a new pitfall

When a new bug appears in the chain:

1. Add it to the §8.x table of this README (as always).
2. Add it to `skills/hic-chain/references/<code>.md`: symptom, cause, fix,
   how to verify it, and the date.
3. If it is a rule that must never be broken, add it to the short list in
   `SKILL.md`.
4. If it can be detected mechanically (a pattern in an input or a script, an
   out-of-range value in an output), write a new check in `checks/` that
   exits with a non-zero code on error, test it against a real good case and
   a fabricated bad one, and add it to `run_all.sh` if it is static.
5. When a run becomes a reference, add its path to
   `checks/protected_refs.txt`.
6. `git commit` + `git push` in music-install; other machines get it with
   `git pull` (the symlink does not change).

To edit the `description` (what decides when it loads by itself): it must
say which codes it covers and when to load it, in one or two sentences. If
Claude does not load it when it should, make the `description` more
specific (name the code or the file) or invoke it with `/hic-chain`.

---

## 11. The two finite-μ_B EOSs: `neos_bqs` (14) and `2DTExS` (20)

For Bi+Bi at NICA two μ_B-dependent equations of state are used. The point
of having both is to evolve **the same initial condition** with and without
a critical point (CP) and measure the difference in the observables.

| | `EOS_to_use 14`, **neos_bqs** | `EOS_to_use 20`, **2DTExS** |
|---|---|---|
| what it is | lattice (hotQCD) + HRG, interpolated to finite μ_B | 2D EOS with an Ising-like critical point (arXiv:2406.11610) |
| phase structure | crossover over the whole (T, μ_B) plane | CP at (T, μ_B) ≈ (133, 400) MeV; first-order line from there to ≈ (67, 700) MeV, where the `chi` column is the phase fraction and c_s² drops to ~0.07 |
| charge conditions | n_S = 0, n_Q = 0.4 n_B (imposed in the table) | 2D table in (T, μ_B) without n_S or n_Q |
| installation | shipped with MUSIC (tables in `EOS/neos_bqs/`) | `./apply_2dtexs.sh $MUSIC_DIR` (code + 41 MB table vendored in `patches/2dtexs/`, §8.1) |
| tables | 7 files; header `nb0 e0` / `dnb de Nnb Ne`, e outer and n_B inner; e, P in GeV/fm³, n_B in fm⁻³, T and μ in GeV | `EoS2DTExS.dat`, 500×500 grid in tilde variables: T̃ = C·e^{1/4}, μ̃_B = 5 n_B/T̃² (e, n_B in natural units); columns T, μ_B, P [GeV⁴], s, cs2, chi2, chi |

**How MUSIC reads it (2DTExS).** `eos_2dtexs.cpp` converts MUSIC's
(e, n_B) to (T̃, μ̃_B), interpolates bilinearly on the grid and returns T, P,
μ_B and c_s² in MUSIC units (P from GeV⁴ to GeV/fm³ with 1/ħc³). Two things
to know:

- Outside the table range (T̃, μ̃_B) are **clamped to the edge** without
  warning.
- c_s² < 0 is set to 0, and c_s² > 1 is set to 1/3.

**Differences between the two tables away from the CP.** They were compared
by evaluating neos_bqs at the same (e, n_B) as 2DTExS:

- T agrees to 1–3 MeV.
- P agrees to ≲2–5% for μ_B < 450 MeV.
- **μ_B(e, n_B) differs a lot**: neos_bqs gives +30 to +180 MeV more than
  2DTExS at T > 180 MeV. The likely cause is the n_S = 0 and n_Q = 0.4 n_B
  conditions, which neos imposes and 2DTExS does not.

The hydro only uses P(e, n_B), so the expansion is almost the same outside
the critical region. But iS3D takes μ_B from the surface, so the baryon
chemistry (p, p̄, Λ) **differs between the two EOSs for reasons unrelated
to the CP**. To isolate the CP effect:

- compare meson observables (π±);
- normalize by multiplicity.

**Calibration.** With the same IC, 2DTExS gave ~1.4× fewer particles than
neos_bqs in the Bi+Bi tests. The `s_factor` (or the 3dMCGlauber deposition
parameters) **does not carry over between EOSs**: each must be calibrated
separately (§7, §8.1).

**Stability.** MUSIC with 2DTExS crossing the first-order line has not been
tested at large scale. A run that aborts (§8.1, `maximum energy density
increased`) is not silently replaced: it is excluded and documented, and
the failure rate per EOS is itself a result.

**Usage.** Just switch `EOS_to_use 14` ↔ `EOS_to_use 20` in the MUSIC
input; the rest of the chain (iS3D `mode 8` `dimension 3`, afterburner) is
identical. The EOS × core/corona comparison for Bi+Bi 5.8 GeV is in
`music/BiBi_cascade_5.8GeV_corecorona/eos2x2_0-5/README.md` (analysis repo).

---

## 12. Core-corona: split by n_coll and by local density

**Physics.** In peripheral collisions, and at the edge of central ones,
part of the participant nucleons collide only once (grazing collision).
That matter does not form a dense medium that thermalizes: it behaves like
independent p+p collisions (**corona**). The rest (**core**) does form a
fluid. A core-corona model evolves the core with hydro and treats the
corona as p+p, instead of putting everything into the hydro. This changes
the yields, the chemistry (strangeness suppression in the corona) and the
source size in femtoscopy: the core comes out smaller than the full system,
and the corona is much smaller (R ≈ 2 fm against ≈ 8.5 fm in Bi+Bi
5.8 GeV).

The patch `patches/3dmcglauber_core_corona_split.patch` (applied by
`install_3dmcglauber.sh`) classifies each 3dMCGlauber **QCD string**
according to one of two criteria. It is strictly additive: with the
parameters at 0 (default), the output is identical to upstream.

### 12.1 n_coll criterion (Bozek/Petrovici)

A string is **core** if and only if **both** nucleons at its endpoints have
n_coll ≥ 2. If either of them collided only once (n_coll = 1), it is
**corona**. More collisions are never corona. It applies equally to beam
remnant strings.

```
output_core_corona_split  1      # in the 3dMCGlauber input
```

Besides the normal `strings_event_N.dat` (unchanged), it writes:

| file | content |
|---|---|
| `strings_event_N_core.dat` | core strings only, same format |
| `strings_event_N_corona.dat` | corona strings only |
| `strings_event_N_core_corona_tag.dat` | one 0/1 per line, in the same order as the full file |

Bi+Bi 5.8 GeV 0–5% (event with N_part = 353): 793 strings = 542 core +
251 corona.

### 12.2 A-priori density criterion

An alternative independent of n_coll: for each string the local nuclear
thickness T_A + T_B at its transverse production point is computed, summing
Gaussians of width σ = 0.4 fm centred on the participants (the same kernel
used by `MakeDensity::computeTATB`). It is core if T_A + T_B ≥ threshold.

```
output_corecorona_density_diag     1      # writes _local_density.dat (diagnostic)
output_core_corona_density_split   1      # writes the density split
core_corona_density_threshold      2.28   # fm^-2 (default)
```

Files:

- `strings_event_N_local_density.dat`: one T_A + T_B value per string.
- `_core_density.dat` / `_corona_density.dat`: the density split.
- `_core_corona_density_tag.dat`: the corresponding 0/1 tag.

The 2.28 fm⁻² threshold maximizes the agreement (Cohen's κ) with the n_coll
split: κ = +0.264, with a plateau at 1.99–2.38 fm⁻², in the production Bi+Bi
5.8 GeV config. The two criteria are correlated but **not** equivalent: they
agree on 70.8% of the strings, and 29% change class. At the MUSIC surface
level they gave the same π⁺ dN/dy (51.3) in the pilot. The diagnostic is
useful to cross-check the two tags string by string.

### 12.3 How the core-corona chain is run

1. **IC:** 3dMCGlauber with `output_core_corona_split 1`. The
   `_core`/`_corona` files also come out with 30 columns: trim them to 25
   as `generate_bibi_ic.sh` does (§4):

   ```bash
   awk 'NF>=25{for(i=1;i<=25;i++) printf "%s%s",$i,(i<25?" ":"\n")}' \
       strings_event_0_core.dat > strings_event_0_core_trim25.dat
   ```

   (the `#` header lines must also be kept; see `generate_bibi_ic.sh`).
2. **Core:** MUSIC mode 2 on `strings_event_N_core_trim25.dat`, then iS3D
   and afterburner, like any Bi+Bi run.
3. **Corona:** each corona string is replaced 1 to 1 by an independent p+p
   collision from UrQMD in cascade mode (`pro 1 1`, `tar 1 1`,
   `IMP 0.0 1.2`, same √s_NN). The corona does not depend on the hydro IC:
   only the number of p+p collisions changes.
4. **Combine** core + corona per event. Tag the origin of each particle if
   you want to separate them in femtoscopy.

The reference scripts (not vendored here, they are specific to that
campaign) are in the analysis repo, `music/BiBi_cascade_5.8GeV/corecorona_test/`
(`run_corona_driver.sh`, `generate_ic_corecorona_density.sh`) and
`music/BiBi_cascade_5.8GeV_corecorona/eos2x2_0-5/` (the 4 arms
{no split, core} × {neos_bqs, 2DTExS}).

---

## 13. Post-UrQMD decays and DCA cut (`scripts/decay_post_urqmd.py`)

UrQMD 3.4 (and 4.0) leaves η, K⁰_S and the hyperons (Λ, Σ, Ξ, Ω) **stable**,
even with the correct hadron table (§8.3, §8.4). Their pions are not in the
final f19. When comparing with data that do include them (STAR, which also
applies a DCA cut), they must be decayed outside UrQMD.

Doing it after UrQMD is exact. Their lifetimes (cτ of η ≈ 1.5·10⁵ fm, cτ of
Σ⁰ ≈ 2.2·10⁴ fm, weak decays of order cm) are much longer than the fireball,
so their daughters never rescatter. Also, UrQMD's transport tables are not
touched.

```bash
python3 scripts/decay_post_urqmd.py IN_native.f19 OUT_prefix \
    [--pdg 211] [--seed N] [--dca-max 3.0] [--max-events N]
```

- **Input:** **native** UrQMD f19 with all species (no header; per event
  `evt npart b dummy` and rows `idx pdg px py pz E m x y z t`, in GeV and
  fm). It is only read.
- **Outputs** (OSCAR1997A, readable by `be/` and CRAB3), only the `--pdg`
  species:

  | file | content |
  |---|---|
  | `<out>.f19` | all pions: UrQMD final state plus the decay daughters, no cut |
  | `<out>_dca.f19` | the same with DCA < `--dca-max` cm (STAR-like primary-track cut) |
  | `<out>.tags` | per row of `<out>.f19`: `evt pidx origin root_pdg mother_pdg dca_cm`; origin 0 = UrQMD, 1 = post-UrQMD daughter |
  | `<out>.stats` | counters: decays per species, pions per origin, survival of the DCA cut |

- **Decay vertex:** proper time ~ Exp(cτ), from the f19 freeze-out point.
- **DCA:** straight-line extrapolation of the pion track to the primary
  vertex (the origin). It does **not** include the magnetic-field curvature
  (STAR 130 GeV: 0.25 T): it is an approximation.
- **Kinematics:** isotropic 2-body, 3-body by phase space (no Dalitz matrix
  element). Chains (Ω → Λ K → p π…) included.
- **Masses:** UrQMD's own masses for the daughters.
- **BRs and cτ:** PDG 2024; channels < ~1% are dropped and the rest
  renormalized.

**Before using it in production**, run the closure tests:

```bash
python3 scripts/test_decay_post_urqmd.py      # must end with "ALL OK"
```

They check the decay length (⟨displacement⟩/βγ = cτ per species), the
measured BRs against the input ones, 4-momentum and charge conservation in
every decay and chain, and the DCA geometry (radial = 0, tangential =
distance to the vertex).

---

## 14. From zero to analysis: recommended route

1. **Prerequisites** (§1) and **installation** of all components with the
   pinned versions (§9):

   ```bash
   ./install_music.sh && ./apply_music_fixes.sh $MUSIC_DIR && ./apply_2dtexs.sh $MUSIC_DIR
   ./install_3dmcglauber.sh      # Bi-209 + core-corona (§12)
   ./install_urqmd.sh            # needs ../urqmd-3.4.tar (§8.4)
   ./install_is3d.sh             # 5 patches + hrg_eos 1 + 256 species + 2+1D variant
   ./install_afterburner.sh      # frr/tformseed + URQMD_RSEED, with self-test
   ./install_crab3.sh
   ```

2. **Installation checks:**
   - standalone UrQMD cascade against the reference yield (§9,
     `check_yield_urqmd.py`);
   - `skills/hic-chain/checks/check_is3d_hrg.sh params $IS3D_DIR/iS3D_parameters.dat $IS3D_DIR/PDG/chosen_particles.dat`;
   - `check_afterburner_seed.sh --bin $URQMD_AB <your scripts>` (§10);
   - `python3 scripts/test_decay_post_urqmd.py` (§13).

3. **Choose the regime** and its iS3D configuration:

   | system | IC | MUSIC | iS3D |
   |---|---|---|---|
   | Au+Au 130/200 GeV | IP-Glasma 2+1D | `boost_invariant 1`, EOS 9 | `iS3D_parameters_2p1d.dat` (`dimension 2`) |
   | Bi+Bi 5.8–9 GeV | 3dMCGlauber 3+1D (§4) | `boost_invariant 0`, EOS 14 or 20 (§11) | `iS3D_parameters.dat` (`dimension 3`) |

   Both use `mode 8`, `hrg_eos 1` and the 256 common species.

4. **Calibrate the multiplicity** (§7) per EOS and energy, integrating with
   the p_T Jacobian (`ptdist.py` already fixed). Check that MUSIC did not
   abort (§8.1).

5. **Production:** MUSIC mode 2 → iS3D → `osc2u` → afterburner with a
   unique `URQMD_RSEED` per chunk, native f19 output. Afterwards:
   `check_is3d_hrg.sh f19 <f19>` (0 particles with pdg 0) and, for
   cascades, `check_b_range.sh`.

6. **Post-processing:** `scripts/decay_post_urqmd.py` (§13) when comparing
   with data that include weak decays and the DCA cut.

7. **Analysis:**
   - **C2/C3 femtoscopy:** CRAB3 (column 1 = real Q_inv, §8.5) or `be/`
     from the `music` repo (`c3/code/be/`, GeV/fm units, §8.5).
   - **Yields and spectra:** `ptdist.py` (MUSIC mode 3/4 output) or direct
     counting on the f19 files.

Rules that avoid most problems: new run = new directory (never overwrite a
reference), a different seed per chunk, and run the §10 checks before and
after each campaign.
