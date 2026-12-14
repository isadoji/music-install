# UrQMD 3.4 (cascada y afterburner)

Binarios en el cluster:
- cascada: `/storage/software/urqmd/urqmd-3.4/urqmd.x86_64`
- afterburner (osc2u + urqmd.e + tables.dat): `/storage/software/urqmd/urqmd_afterburner` (acaxees); instalar en otra máquina con `install_afterburner.sh` (parches frr*, Bug #2, y `URQMD_RSEED`, §7)
- fuente local de referencia: `~/Software/UrQMD/urqmd-3.4/` (`input.f`, `output.f`, `anndec.f`)

## 1. Parámetro de impacto: `imp` vs `IMP`

`input.f:686-708`:

| línea del input  | qué hace                                                                       |
| ---------------- | ------------------------------------------------------------------------------ |
| `imp 3.77`       | **b fijo = 3.77 fm en todos los eventos** (`bmin=0`, `CTOption(5)` no se toca) |
| `imp -3.77`      | b aleatorio en [0, 3.77] (pone `CTOption(5)=1`)                                |
| `IMP 0.0 3.77`   | b aleatorio en [bmin, bmax] = [0, 3.77] (`CTOption(5)=1`). **Usar esta.**      |

Mordió al proyecto de centralidad (2026-10-22): las 3 campañas de
centralidad fija salieron con un solo b. Todos los inputs de `music` usan
`IMP` (cascadas de referencia `IMP 0.0 1.0`, corona p+p `IMP 0.0 1.2`,
cascada 0–5% `IMP 0.0 3.77`): no afectados.

Validar después de correr: `checks/check_b_range.sh <f19> 0 3.77` (debe dar
b distribuidos en todo el rango, no un valor único). Bi+Bi 5.8 GeV: 0–5% es
b < 3.77 fm.

## 2. Banderas de salida invertidas

`input.f:755-780`: la línea `f19` en el input pone `bf19=.true.`, y
`output.f` hace `if (bf19) return`. O sea **listar `fNN` suprime esa
salida**. Para quedarte con f19 lista las que *no* quieres
(`f13 f14 f15 f16 f18` ...). La salida se redirige con variables de entorno
`ftnNN=archivo` (p. ej. `ftn19=particle_list.f19`), que no la habilitan ni
deshabilitan.

## 3. Freeze-out: f19/f20 nativos, nunca f14

- f20 (`osc99_event`) escribe `frr0/frrx/frry/frrz`: coordenadas reales de
  freeze-out (último punto de interacción).
- f14 (`file14out`) escribe `r0/rx/ry/rz`: posiciones propagadas
  libremente. **No es la misma cantidad** (confirmado leyendo `output.f`).
- Bug #1: convertir f14 → f19 metía un dip artificial en C2 cerca de
  q≈30 MeV/c. Bug #2: el wrapper del afterburner no sembraba `frr*`
  (corregido, no retroaplicado a AuAu200 viejo).
- Bug "tformseed" (2026-12-11): el arreglo del Bug #2 sembraba `frr*` con
  `r0` **ya retropropagado** por osc2u (`procev.f` lleva todo a tmin y guarda
  el tiempo real en `tform`). Las partículas que no interactúan salían en
  t=tmin, desplazadas −v·(tform−tmin). AuAu 130: 11% de π⁺, ~3 fm, efecto en C2
  despreciable (R +0.9%). Bi+Bi 5.8: 39% de π⁺, ~6–8 fm: **todas las corridas
  híbridas NICA previas están afectadas** (rehacer con replay del afterburner,
  iS3D guardado). Fix: `patches/urqmd_afterburner_frr_seed.patch` (versión
  nueva). Check rápido: en el f19 no debe haber un pico de partículas en t=tmin.

Formato OSCAR1997A del f19: línea de evento con 4 campos
(`evento npart b phi`), luego 11 campos por partícula
(`i pdg px py pz E m x y z t`). Los scripts filtran con `awk 'NF==4'`/`NF==11`.

## 4. `stop 137` no es OOM

`anndec.f:289` (`anndex`, ityp 139, m=2.112 GeV, sin canal de decaimiento)
aborta con `stop 137`. Es un exit propio de UrQMD. En chunks, el chunk se
corta ahí: ~90% de eventos completados por chunk es **normal**. Contar
eventos completados (`n_done_task_*.txt`), no los pedidos. Comentarios de
scripts viejos que dicen "OOM" están mal.

## 5. Compilación e instalación

`install_urqmd.sh` aplica `patches/urqmd_Linux.mk.patch`
(`-std=legacy -fallow-argument-mismatch -ffixed-line-length-none`).
`urqmd.org` ya no sirve el tar 3.4 (redirige a una página que solo tiene 4.0
y devuelve HTML con HTTP 200). Copia verificada:
`doramilaje:~/github/urqmd/urqmd-3.4.tar`. La usuaria decidió quedarse en 3.4.

## 6. Conversión a OSCAR por especie

`music/BiBi_cascade_5.8GeV_corecorona/eos2x2_0-5/scripts/f19_native_to_oscar1997a_pid.awk -v PID=<pdg>`;
para PID=211 es byte-idéntico al convertidor original.

## 7. Semilla del afterburner: `rsd` no funciona

En modo old-event (afterburner, `CTOption(40)=2`), `input()` retorna antes
de leer el burner (`input.f:454`), así que `uinit` ve `ranseed=0`,
`fixedseed=.false.`, y cada evento re-siembra con `time()` en **segundos**
(`urqmd.f:66-68`, `gnuranf.f`). Procesos que arrancan un evento en el mismo
segundo dan salida **byte-idéntica** para la misma entrada (verificado
2026-10-23; `rsd 4242` vs `rsd 777` concurrentes: idénticos). Poner la
semilla en la cabecera `event#` de `OSCAR.input` tampoco basta: se lee en
`getoldevent`, después de decidir `fixedseed`. (Si se edita esa cabecera,
el formato 302 es `(a7,i9,a13,i12,...)`: semilla en columnas 30–41; correr
un carácter rompe la lectura de partículas con
`pdgid: Negative ITYP not allowed`.)

Fix: `patches/urqmd_afterburner_rseed_env.patch`, `uinit` lee
`URQMD_RSEED>0` del entorno. Log: `fixed random number: N`. Los scripts deben
pasar una semilla única por chunk (p. ej. `slurm_afterburner_provenance_pipm.sh`:
`AB_SEED_BASE + TASK_ID*100000 + chunk + 1`) y abortar si el log no la muestra.
Cascadas normales (`urqmd-3.4`, `-lhc`, `-Bfield`, 4.0: mismo código de
semilla, md5 idéntico entre las tres 3.4 de acaxees y local): ahí `rsd` sí
se lee a tiempo, **pero si el input no trae `rsd`** se siembra con `time()`
en segundos y tareas concurrentes con el mismo input dan **eventos
idénticos** (verificado 2026-10-23: 4 corridas Bi+Bi concurrentes, las 2 sin
`rsd` salieron byte-idénticas). Regla: semilla única por tarea
(`rsd $((BASE + SLURM_ARRAY_TASK_ID))`), nunca un `rsd` fijo compartido.
Auditado 2026-10-23: music, centralidad (Bi11MB, Bi11_*) y Bfield
(BiBi wave/nowave, Au200, Pb5TeV) usan `12345 + TASK_ID`, sin semillas
repetidas dentro de una campaña. La misma semilla entre energías/
centralidades/wave-nowave reusa el flujo con otra física (no son
duplicados; para wave vs nowave es incluso una comparación pareada).
Trampa vieja: `~/Software/UrQMD/prueba-slurm/` (PBS, `rsd 12345` fijo para
100 jobs) daría 100 copias idénticas si se reusa.

Gotcha de build: el target de make es el propio `urqmd.e`; si existe, `make`
no recompila aunque `src/` cambie. Borrarlo antes.

Máquina nueva: `./install_afterburner.sh <dir>`. Clona bitbucket en `09eeac2`
o, si no responde, usa `vendor/urqmd_afterburner-09eeac2.tar.gz`; aplica los
3 parches, genera `tables.dat` y corre un autotest de `URQMD_RSEED`. Misma
semilla y misma entrada dan f19 byte-idéntico en doramilaje, acaxees y una
instalación vendorizada (verificado 2026-10-23). Checks:
`checks/check_afterburner_seed.sh [--bin <dir_afterburner>] <scripts|dir>`
(ERROR si un script corre `./urqmd.e` sin `URQMD_RSEED` o si el binario no
trae el parche); `check_urqmd_input.sh` avisa en cascadas sin `rsd` o con
`rsd` fijo.
