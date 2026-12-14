# iS3D (muestreo Cooper-Frye)

Instalación de producción: `/storage/software/iS3D` (cluster). Instalar
siempre con `install_is3d.sh` de este repo, que aplica 5 parches de forma
idempotente (marcadores `grep`) y copia
`configs/iS3D_parameters_music3p1d.dat` como `iS3D_parameters.dat`
(mode 8, dimension 3, df_mode 2, include_baryon 1, set_FO_temperature 0).

## Parches obligatorios

| parche                                       | sin él                                                                  |
| -------------------------------------------- | ------------------------------------------------------------------------ |
| `iS3D_deltafReader_bilinear_fix.patch`       | con `include_baryon 1` lee la tabla δf transpuesta: p̄/p ≈ 2.4 a μ_B≈0, bariones bajos (encontrado 2026-09-25) |
| `iS3D_muS_muQ_chemical_potentials.patch`     | mode 8 descarta μ_S, μ_Q: K⁺/K⁻ 1.006 en vez de 2.17, Λ/Λ̄ 99 en vez de 41, π⁺ primarios +4.4% (encontrado 2026-10-23) |
| `iS3D_mode8_music_3p1d_reader.patch`         | no existe el lector de la superficie binaria de MUSIC 3+1D (no es upstream) |
| `iS3D_deltafReader_table_clamp.patch`        | aborta con `(T,muB) outside df coefficient table` por una sola celda     |
| `iS3D_smooth_kernels_chunk_memset.patch`     | piso espurio en espectros suaves (`operation 1`)                         |

Señal en tiempo de ejecución: la salida debe imprimir
`muSQ patch: (T, muB, muS, muQ) = ...` con μ_S≠0. Si no aparece, el binario
es pre-fix.

**Toda producción con mode 8 anterior al 2026-10-23 es pre-fix μ_S/μ_Q**
(Bi+Bi 5.8/7.7, AuAu130 probablemente). Las campañas de 1M de 5.8 GeV lo
son; el efecto sobre C2 no está medido.

## Superficie de entrada

`surface.dat` binario de MUSIC (`FindFreezeOutSurface_Cornelius`), 34 float32
por celda. `average_thermodynamic_quantities.dat`: las líneas 6-7 son μ_S, μ_Q.

## Formato de eventos de salida

Un archivo por evento `event_N.dat`: línea `# N` y luego filas
`pdg t x y z E px py pz`. Conversión a OSCAR1997A para el afterburner:
`BiBi_cascade_5.8GeV/scripts/is3d_to_oscar1997a.py` → `osc2u.e` → UrQMD.

## Workaround solo de emergencia

`include_baryon 0` evita el bug bilineal (camino spline) pero solo vale con
μ_B≈0. No usar a energías NICA.

## Tabla de hadrones: `hrg_eos=1` + 256 especies comunes (obligatorio con UrQMD 3.4)

El `iS3D_parameters.dat` instalado trae `hrg_eos = 2` (tabla SMASH, 444 especies,
`PDG/chosen_particles.dat` = SMASH). UrQMD 3.4 (`pdg2ityp`) no conoce ~190 de esas
especies (a₀(980) `9000211`, f₀(500) `9000221` m=0.8, π₁(1400), K₃*(1780), …): pasan
el afterburner **sin decaer** y salen en el f19 con pdg 0, así que sus piones de
decaimiento faltan; además provocan los `STOP 137` que cortan chunks.
Medido en AuAu 130 `hotQCD_T150_1M` (2026-12-10): 36,228 partículas pdg 0 en la tarea
000 (≈11/evento, contra 62 π⁺/evento).

Configuración correcta, sin tocar la instalación compartida:
- copia de `iS3D_parameters.dat` con `hrg_eos = 1` (lee `pdg-urqmd_v3.3+.dat` y
  `deltaf_coefficients/vh/urqmd/`);
- `PDG/chosen_particles.dat` = `chosen_particles_common_to_smash_urqmd.dat`
  (256 especies, todas en la tabla UrQMD).
En AuAu 130: `configs/iS3D_parameters_hrg1.dat` + `configs/chosen_particles_hrg1_common256.dat`,
pasadas a `slurm_chain130.sh` (variables `IS3D_PARAMS`/`IS3D_CHOSEN`).

Aparte, aun con la tabla correcta UrQMD deja estables η (ancho 0 en `blockres.f`),
K⁰ y los hiperones: sus piones no aparecen. Hay que decaerlos fuera si se comparan
con datos que los incluyen.

## `dimension` debe coincidir con la superficie (2026-12-13)

`dimension 3` toma la η_s de cada celda; en una superficie 2+1D boost-invariante
(IP-Glasma + MUSIC `boost_invariant 1`) esa η_s es siempre 0 y **todos los hadrones
salen en z=0** (AuAu 130: σ_z≈1.9 fm contra R_long≈7 fm; C2 con cola ancha). Toda la
femtoscopía AuAu 130/200 previa al 2026-12-13 quedó inválida por esto.
- 3+1D (Bi+Bi NICA): `dimension 3` (`iS3D_parameters.dat` instalado).
- 2+1D (Au+Au RHIC): `dimension 2`, `y_cut 2`, `eta_cut 4`
  (`iS3D_parameters_2p1d.dat`, lo deja `install_is3d.sh`).
