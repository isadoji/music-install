# MUSIC (3+1D hydro) and 3dMCGlauber ICs

Builds: local `~/Software/MUSIC/build/`, cluster `/storage/software/MUSIC/build/`
(NFS, same binary on both cluster nodes). Installation: `install_music.sh` +
`apply_music_fixes.sh` + `apply_2dtexs.sh` (this repo).

## 1. String normalization bug (fixed 2026-10-13)

`HydroSourceStrings::compute_norm_for_strings()`
(`src/hydro_source_strings.cpp`): for strings with
`eta_s_right < eta_s_left`, `E_string_norm` comes out negative and the clamp
`std::max(E_string_norm, small_eps)` is sign-blind → `it->norm` ~1e12–1e14.
Affects `get_hydro_energy_source()` (production). 0.9% of the strings of a
real IC. Fix: `std::max(std::abs(E_string_norm), small_eps)`, in
`patches/hydro_source_strings_norm_clamp.patch`.

Check a build: `grep -n "abs(E_string_norm)" src/hydro_source_strings.cpp`.
5.8 GeV production older than that date is pre-fix (the postfix rerun did
not move R: 8.316±0.220 vs 8.553±0.171 fm).

## 2. EOS

| `EOS_to_use` | EOS                        | note                                                   |
| ------------ | -------------------------- | ------------------------------------------------------ |
| 9            | hotQCD, μ_B=0              | ships with MUSIC                                       |
| 14           | neos_bqs (μ_B, μ_S, μ_Q)   | `*_neos` arms                                          |
| 20           | 2DTExS                     | requires `apply_2dtexs.sh` (code + 41 MB table)        |

## 3. `s_factor`

Not transferable across EOS, energy or **centrality**: measure
`decay_factor` with a full 2→3→4 run and calibrate (README §7,
`s_factor_calibrate.py`). Bi+Bi 5.8 GeV: `s_factor 1.0` was calibrated
against the b<1 fm cascade (π⁺ dN/dy = 85.76); the 0–5% campaign (b<3.77)
may need recalibration against `cascade_0-5_urqmd/`.

## 4. 3dMCGlauber string format

3dMCGlauber writes 30 columns, MUSIC accepts at most 25:
use `generate_bibi_ic.sh` (trims to `*_trim25.dat`). Bi-209 requires
`patches/3dmcglauber_add_bi_nucleus.patch`. Core/corona: files
`strings_event_N_core_trim25.dat` (n_coll cut in production).

## 5. Yields and mode 4

- `yield_corrected.txt` is produced by `check_yield.py` from mode 4.
- **Open:** mode 4 gives K⁻ > K⁺ (K⁻/K⁺≈1.15) at finite μ_B: possibly the sign
  of μ_S. Do not use K⁺/K⁻ from mode 4 as physics until resolved; iS3D with
  the μ_S/μ_Q fix gives K⁺/K⁻≈2.17.

## 6. Running

- MUSIC looks for `./EOS` and `./tables` relative to the run directory:
  `run_music.sh` creates the symlinks.
- The sbatch `--output` directory must exist before submitting.
- `min_pt 0.01`, not 0 (GSL crash).

## Instability "maximum energy density increased by more than facotor of 2" (2026-12-13)

`evolve.cpp` aborts (exit 1) if ε_max grows more than ×2 after `source_tau_max`.
It depends on IC + `s_factor`, not on the installation or the number of threads:
AuAu 130 T150 `s_factor 0.1456` blows up at τ≈2.87 fm/c (reproducible), 0.14 and
0.16 are stable. Do not use the partial surface; pick a stable neighbouring
`s_factor`; check the end of the log.

## Multiplicity calibration: p_T Jacobian

`(F)yptphiSpectra.dat` stores dN/(dy p_T dp_T dφ). Integrate with `∫ p_T dp_T`;
without the Jacobian dN/dy comes out ~4× too high (Bi+Bi sfactor_scan 2026-08,
AuAu 130 yield_check 2026-12-13, music-install `ptdist.py` fixed 2026-12-14).
