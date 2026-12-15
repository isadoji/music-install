#!/bin/bash
# check_is3d_hrg.sh: the iS3D hadron table must be compatible with UrQMD 3.4.
#
# With hrg_eos=2 (SMASH table, 444 species) iS3D samples resonances that UrQMD 3.4
# does not know (a0(980) 9000211, f0(500), pi1(1400), K3*(1780)...): UrQMD lets them
# through UNDECAYED (they come out with pdg 0 in the f19) and their pions are missing;
# they also cause the STOP 137 (lost chunks). Seen in Bi+Bi (2026-09) and again in
# the AuAu 130 T150_1M production (2026-12-10: ~11 pdg-0 particles per event).
# Correct: hrg_eos=1 + PDG/chosen_particles.dat = chosen_particles_common_to_smash_urqmd.dat
#
# Usage:
#   check_is3d_hrg.sh params <iS3D_parameters.dat> [chosen_particles.dat]   before launching
#   check_is3d_hrg.sh f19 <native f19 (all species)>                         after running
# Set IS3D_SRC to your iS3D installation (default: the cluster path below).
# Exits 1 on ERROR.
set -u
IS3D_SRC=${IS3D_SRC:-/storage/software/iS3D}
mode=${1:-}; shift || true
case "$mode" in
params)
    p=${1:?missing iS3D_parameters.dat}; ch=${2:-}
    h=$(awk '/^hrg_eos/{print $3; exit}' "$p")
    if [ "$h" != "1" ]; then
        echo "ERROR $p: hrg_eos=$h (must be 1; the SMASH table leaves resonances undecayed in UrQMD)"; exit 1
    fi
    if [ -n "$ch" ]; then
        bad=$(python3 - "$ch" "$IS3D_SRC/PDG/pdg-urqmd_v3.3+.dat" <<'E'
import sys
s=[int(l.split()[0]) for l in open(sys.argv[1]) if l.strip()]
u=set(int(l.split()[0]) for l in open(sys.argv[2]) if l.strip() and l.split()[0].lstrip('-').isdigit())
print(" ".join(str(x) for x in s if abs(x) not in u))
E
)
        [ -n "$bad" ] && { echo "ERROR $ch: species outside the UrQMD table: $bad"; exit 1; }
        echo "ok $p hrg_eos=1, $ch subset of pdg-urqmd ($(grep -c . "$ch") species)"
    else
        echo "WARN $p hrg_eos=1 but no chosen_particles.dat given: check it is common_to_smash_urqmd"
    fi ;;
f19)
    f=${1:?missing f19}
    read -r n0 ntot < <(awk 'NF>=10 && $2~/^-?[0-9]+$/{t++; if($2==0)z++} END{print z+0, t+0}' "$f")
    if [ "$n0" -gt 0 ]; then
        echo "ERROR $f: $n0 of $ntot final particles with pdg 0 (species UrQMD did not decay)"; exit 1
    fi
    echo "ok $f: 0 pdg-0 particles out of $ntot" ;;
*) echo "usage: $0 params <iS3D_parameters.dat> [chosen.dat] | f19 <native f19>"; exit 2 ;;
esac
