---
name: hic-chain
description: Correct use of the project's 3dMCGlauber → MUSIC → iS3D → UrQMD (cascade and afterburner) → CRAB3/be chain (Bi+Bi NICA, AuAu, cluster). Load BEFORE writing or modifying inputs, slurm scripts, patches or analyses of any of these codes, and before interpreting their outputs (yields, C2, radii R, centrality b).
---

# hic-chain: rules of the simulation chain

This Skill collects the traps that have already bitten the project at least
once. Each rule below has its history and evidence in `references/`; read the
reference for the code you are about to touch **before** writing anything.

| You are about to touch...                            | Read                        |
| ---------------------------------------------------- | --------------------------- |
| UrQMD input (cascade or afterburner), f19/f20/f14    | `references/urqmd.md`       |
| MUSIC (input, EOS, s_factor, strings, mode 4)        | `references/music.md`       |
| iS3D (parameters, surface, sampled events)           | `references/is3d.md`        |
| CRAB3, `be/` (C2/C3), any R/λ fit                    | `references/crab3_be.md`    |
| sbatch, paths, nodes, python, existing runs          | `references/cluster.md`     |

## Rules that are never broken (summary)

1. **UrQMD `imp` ≠ `IMP`.** `imp X` (lowercase, X>0) fixes b = X in *all*
   events. For a centrality range use `IMP bmin bmax`. See urqmd.md §1.
2. **UrQMD `fNN` in the input SUPPRESSES output NN**, it does not request it.
   To get f19, do not list `f19`.
3. **Freeze-out position: native f19/f20 only**, never derived from f14.
4. **CRAB3 column 1 = true Qinv in MeV/c**, even if the header says
   `k=Qinv/2`. Never `q = 2*k`. If you do, R comes out halved.
5. **`be/kernels.py` is GeV/fm with k = Qinv/2.** If you call the kernel
   directly, `maxmom_gev = maxmom_mev/1000`. The failure is silent (flat C2≈1).
6. **iS3D must carry the 5 patches** of `install_is3d.sh` (bilinear δf,
   μ_S/μ_Q, mode 8 reader, clamp, memset). An output without the line
   `muSQ patch: ...` with μ_S≠0 is suspicious.
7. **MUSIC must carry the `abs(E_string_norm)` clamp** (`apply_music_fixes.sh`).
8. **`s_factor` is not transferable** across EOS, energy or centrality.
   Recalibrate against the cascade in the same b window.
9. **Never overwrite reference runs.** New run = new directory. Backup (`cp`)
   before any `--force` on a live output.
10. **sbatch without `--time`.** CPUs: ≤26 if the job must fit on both nodes.
11. **iS3D with `hrg_eos=1` and `chosen_particles_common_to_smash_urqmd.dat`
    (256 species)**, never the SMASH table (`hrg_eos=2`, upstream default of
    `iS3D_parameters.dat`). With SMASH, UrQMD 3.4 lets the resonances it does
    not know pass undecayed (pdg 0 in the f19: their pions are missing) and
    aborts with `STOP 137`. It already happened twice (Bi+Bi 2026-09, AuAu 130
    T150_1M 2026-12-10). Check: `check_is3d_hrg.sh` before and after.
12. **iS3D `dimension` must match the surface.** 2+1D boost-invariant MUSIC
    (`boost_invariant 1`, AuAu RHIC) → `dimension 2`, `y_cut 2`, `eta_cut 4`
    (`iS3D_parameters_2p1d.dat`); 3+1D (Bi+Bi NICA) → `dimension 3`. With
    `dimension 3` on a 2+1D surface every hadron comes out at z = 0 (AuAu 130,
    2026-12-13: all earlier femtoscopy invalid). See is3d.md. Check:
    `check_is3d_dimension.sh` before and after.
13. **Multiplicity calibration integrates with the p_T Jacobian.** MUSIC
    spectra are dN/(dy p_T dp_T dφ): integrate `∫ p_T dp_T`, never `∫ dp_T`.
    Without it dN/dy comes out ~4× too high and the chain ~4× too dilute
    (Bi+Bi 2026-08, AuAu 130 2026-12-13). See music.md.

## Deterministic checks

Before launching, run the checks on what you wrote (they exit ≠0 on an
error):

```bash
S=~/.claude/skills/hic-chain/checks
$S/check_urqmd_input.sh  <inputfile or slurm script with heredoc>...
$S/check_crab3_qinv.sh   <.py script(s) or directory>
$S/check_afterburner_seed.sh [--bin <afterburner_dir>] <script(s) or directory>
$S/check_ref_protected.sh <new output directory>...
$S/check_b_range.sh      <f19|f14> <bmin> <bmax>     # after running
$S/check_is3d_hrg.sh     params <iS3D_parameters.dat> [chosen_particles.dat]
$S/check_is3d_hrg.sh     f19 <native f19>            # after: 0 pdg-0 particles
$S/check_is3d_dimension.sh params <iS3D_parameters.dat> <MUSIC input>
$S/check_is3d_dimension.sh events <iS3D event file>... # after: hadrons not all at z=0
$S/run_all.sh            <directory with scripts>   # all static checks together
```

`check_ref_protected.sh` reads `checks/protected_refs.txt`: add every new
reference run there.

## How to report results from this chain

- State which build/patch produced the output (date of the iS3D fix
  2026-10-23, of the MUSIC clamp 2026-10-13). Outputs older than a fix are
  marked as such, and not mixed without saying so.
- Every CRAB3 R is cross-checked against the independent estimator (`be/`)
  on the same sample when it exists.
- If you find a new trap: add it to the matching reference, to music-install
  `README.md` §8 and, if it is mechanical, to a check.
