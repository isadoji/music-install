# iS3D (Cooper-Frye sampling)

Production installation: `/storage/software/iS3D` (cluster). Always install
with this repo's `install_is3d.sh`, which applies 5 patches idempotently
(`grep` markers) and copies `configs/iS3D_parameters_music3p1d.dat` as
`iS3D_parameters.dat` (mode 8, dimension 3, df_mode 2, include_baryon 1,
set_FO_temperature 0).

## Mandatory patches

| patch                                        | without it                                                               |
| -------------------------------------------- | ------------------------------------------------------------------------ |
| `iS3D_deltafReader_bilinear_fix.patch`       | with `include_baryon 1` it reads the δf table transposed: p̄/p ≈ 2.4 at μ_B≈0, low baryons (found 2026-09-25) |
| `iS3D_muS_muQ_chemical_potentials.patch`     | mode 8 drops μ_S, μ_Q: K⁺/K⁻ 1.006 instead of 2.17, Λ/Λ̄ 99 instead of 41, primary π⁺ +4.4% (found 2026-10-23) |
| `iS3D_mode8_music_3p1d_reader.patch`         | there is no reader for the binary 3+1D MUSIC surface (not upstream)      |
| `iS3D_deltafReader_table_clamp.patch`        | aborts with `(T,muB) outside df coefficient table` because of a single cell |
| `iS3D_smooth_kernels_chunk_memset.patch`     | spurious floor in smooth spectra (`operation 1`)                         |

Runtime signal: the output must print
`muSQ patch: (T, muB, muS, muQ) = ...` with μ_S≠0. If it does not appear,
the binary is pre-fix.

**All mode 8 production before 2026-10-23 is pre μ_S/μ_Q fix**
(Bi+Bi 5.8/7.7, probably AuAu130). The 1M 5.8 GeV campaigns are; the effect
on C2 has not been measured.

## Input surface

Binary MUSIC `surface.dat` (`FindFreezeOutSurface_Cornelius`), 34 float32
per cell. `average_thermodynamic_quantities.dat`: lines 6-7 are μ_S, μ_Q.

## Output event format

One file per event `event_N.dat`: a `# N` line and then rows
`pdg t x y z E px py pz`. Conversion to OSCAR1997A for the afterburner:
`BiBi_cascade_5.8GeV/scripts/is3d_to_oscar1997a.py` → `osc2u.e` → UrQMD.

## Emergency-only workaround

`include_baryon 0` avoids the bilinear bug (spline path) but is only valid
at μ_B≈0. Do not use at NICA energies.

## Hadron table: `hrg_eos=1` + 256 common species (mandatory with UrQMD 3.4)

The installed upstream `iS3D_parameters.dat` has `hrg_eos = 2` (SMASH table,
444 species, `PDG/chosen_particles.dat` = SMASH). UrQMD 3.4 (`pdg2ityp`) does
not know ~190 of those species (a₀(980) `9000211`, f₀(500) `9000221` m=0.8,
π₁(1400), K₃*(1780), …): they go through the afterburner **undecayed** and
come out in the f19 with pdg 0, so their decay pions are missing; they also
cause the `STOP 137` that cut chunks.
Measured in AuAu 130 `hotQCD_T150_1M` (2026-12-10): 36,228 pdg-0 particles in
task 000 (≈11/event, against 62 π⁺/event).

Correct configuration, without touching the shared installation:
- a copy of `iS3D_parameters.dat` with `hrg_eos = 1` (reads
  `pdg-urqmd_v3.3+.dat` and `deltaf_coefficients/vh/urqmd/`);
- `PDG/chosen_particles.dat` = `chosen_particles_common_to_smash_urqmd.dat`
  (256 species, all in the UrQMD table).
In AuAu 130: `configs/iS3D_parameters_hrg1.dat` + `configs/chosen_particles_hrg1_common256.dat`,
passed to `slurm_chain130.sh` (variables `IS3D_PARAMS`/`IS3D_CHOSEN`).
(`install_is3d.sh` now sets both by default.)

Separately, even with the right table UrQMD keeps η (width 0 in `blockres.f`),
K⁰ and the hyperons stable: their pions do not appear. They must be decayed
outside (`scripts/decay_post_urqmd.py`) if compared with data that include
them.

## `dimension` must match the surface (2026-12-13)

`dimension 3` takes the η_s of each cell; on a boost-invariant 2+1D surface
(IP-Glasma + MUSIC `boost_invariant 1`) that η_s is always 0 and **all
hadrons come out at z=0** (AuAu 130: σ_z≈1.9 fm against R_long≈7 fm; C2 with
a wide tail). All AuAu 130/200 femtoscopy before 2026-12-13 was invalidated
by this.
- 3+1D (Bi+Bi NICA): `dimension 3` (installed `iS3D_parameters.dat`).
- 2+1D (Au+Au RHIC): `dimension 2`, `y_cut 2`, `eta_cut 4`
  (`iS3D_parameters_2p1d.dat`, installed by `install_is3d.sh`).
