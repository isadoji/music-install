#!/bin/bash
# check_is3d_hrg.sh -- la tabla de hadrones de iS3D debe ser compatible con UrQMD 3.4.
#
# Con hrg_eos=2 (tabla SMASH, 444 especies) iS3D muestrea resonancias que UrQMD 3.4
# no conoce (a0(980) 9000211, f0(500), pi1(1400), K3*(1780)...): UrQMD las deja pasar
# SIN DECAER (salen con pdg 0 en el f19) y sus piones faltan; ademas provocan los
# STOP 137 (chunks perdidos). Visto en Bi+Bi (README c3, 2026-09) y otra vez en la
# produccion AuAu 130 T150_1M (2026-12-10: ~11 particulas pdg 0 por evento).
# Correcto: hrg_eos=1 + PDG/chosen_particles.dat = chosen_particles_common_to_smash_urqmd.dat
#
# Uso:
#   check_is3d_hrg.sh params <iS3D_parameters.dat> [chosen_particles.dat]   antes de lanzar
#   check_is3d_hrg.sh f19 <f19 nativo (todas las especies)>                  despues de correr
# Sale 1 si hay ERROR.
set -u
IS3D_SRC=${IS3D_SRC:-/storage/software/iS3D}
mode=${1:-}; shift || true
case "$mode" in
params)
    p=${1:?falta iS3D_parameters.dat}; ch=${2:-}
    h=$(awk '/^hrg_eos/{print $3; exit}' "$p")
    if [ "$h" != "1" ]; then
        echo "ERROR $p: hrg_eos=$h (debe ser 1; la tabla SMASH deja resonancias sin decaer en UrQMD)"; exit 1
    fi
    if [ -n "$ch" ]; then
        bad=$(python3 - "$ch" "$IS3D_SRC/PDG/pdg-urqmd_v3.3+.dat" <<'E'
import sys
s=[int(l.split()[0]) for l in open(sys.argv[1]) if l.strip()]
u=set(int(l.split()[0]) for l in open(sys.argv[2]) if l.strip() and l.split()[0].lstrip('-').isdigit())
print(" ".join(str(x) for x in s if abs(x) not in u))
E
)
        [ -n "$bad" ] && { echo "ERROR $ch: especies fuera de la tabla UrQMD: $bad"; exit 1; }
        echo "ok $p hrg_eos=1, $ch subset de pdg-urqmd ($(grep -c . "$ch") especies)"
    else
        echo "WARN $p hrg_eos=1 pero no se dio chosen_particles.dat: verifica que sea common_to_smash_urqmd"
    fi ;;
f19)
    f=${1:?falta f19}
    read -r n0 ntot < <(awk 'NF>=10 && $2~/^-?[0-9]+$/{t++; if($2==0)z++} END{print z+0, t+0}' "$f")
    if [ "$n0" -gt 0 ]; then
        echo "ERROR $f: $n0 de $ntot particulas finales con pdg 0 (especies que UrQMD no decayo)"; exit 1
    fi
    echo "ok $f: 0 particulas pdg 0 de $ntot" ;;
*) echo "uso: $0 params <iS3D_parameters.dat> [chosen.dat] | f19 <f19 nativo>"; exit 2 ;;
esac
