# CRAB3 and `be/` (C2/C3)

## 1. CRAB3: column 1 is the true Qinv

`crab3_qinv*.dat` (copy of `results/qinv.dat`): column 1 **is already
Q_inv in MeV/c**, even though the header says `k=Qinv/2`. Load with
`q = d[:, 0] / 1000.0`. **Never** `q = 2*d[:, 0]/1000`: it doubles the axis
and the Lévy fit (which depends on qR) returns half the R.

Evidence (2026-10-12/13): raw CRAB3 at k=X matches the validated `be/`
estimator at qinv=X (<1%). Found and fixed in 4 scripts:
`fit_plot_corecorona.py` (5.8), `fit_figA3_crab3.py`, `make_report_77.py`,
`make_report_fix_correlations_77.py` (7.7). Core 5.8: R 4.276 → 8.553 fm.

**Pending, not confirmed:** on the cluster,
`c3/code/be/validate_against_crab3.py`, `validate_against_crab3_auau200.py`
and `AuAu_200GeV/c3/compare_auau1M_vs_crab3.py` read `ref[:, 0]` as k without
dividing; `validate_against_crab3_f19.py` does divide by 2. Left pending on
purpose.

Differences between two arms with the same error are common-mode (the σ do
not change); absolute values of R are not.

Check: `checks/check_crab3_qinv.sh <script.py|dir>`.

## 2. Production configuration

- Coulomb-OFF, mixed-event, `qinv_factor 1.0`.
- Input: a single OSCAR1997A f19 (header + concatenated shards);
  `phasedescription.dat`: `1` and then `particle_list.f19 0.0 0.0 0.0 <N_events> 1 1.0`.
- Number of pairs via stdin: `echo $CRAB_NMAX | ./crab.e`.
- One build per species: π⁺ IDENT 211, π⁻ IDENT −211
  (`eos2x2_0-5/scripts/build_crab3_pipm.sh`). Validated: π⁻ build on π⁻ =
  π⁺ build on relabelled π⁻, byte for byte.
- `mkdir -p results/` before running (otherwise segfault).
- `NPHASEMAX`: old builds have a static array of 2e7 →
  `Increase NPHASEMAX`. `install_crab3.sh` raises it to 2e8 and moves the
  mixing arrays to the heap. The project's newer builds are dynamic.
- CRAB3 `--mem` is sized with an autosize step (π/event × events × 100 B
  × 1.3, min. 16 G), see `slurm_eos2x2_arm_driver.sh`.

## 3. `be/` (`music` repo, `c3/code/be/`)

- `kernels.py` works in **GeV and fm**, binning axis **k = Qinv/2**.
- `compute_c2_crab`/`compute_c2_batched` take `maxmom_mev` and convert
  themselves. A driver calling the njit functions directly must do
  `maxmom_gev = maxmom_mev/1000.0`. Otherwise: all pairs in bin 0,
  flat C2≈1.000, exit 0 (Bug #7, 2026-09-10).
- When comparing against a reference `.dat`, read the header of **that** file
  and check the axis against an independent estimator.
- C3: use `kernels.triplet_be_weight()` (sum over the 6 permutations), not
  `w12*w13*w23`.
- Memory: use the bounded reservoir (`reservoir_size`) and run under
  `ulimit -v` (`systemd-run MemoryMax` does not limit on our workstation).
- `compute_c3_diagonal_crab`: the mixed-denominator reservoir is filled with
  all attempts, the diagonal cut is applied only when binning.
- `plot_c2()`: mask `ref_err >= 0` (sentinel −1).

## 4. Minimal validation of a new C2

Compare bin by bin against the pool-random/provenance-mixed estimator on the
`all` subset before quoting an R. If they differ by ~2×, suspect the axis
first.
