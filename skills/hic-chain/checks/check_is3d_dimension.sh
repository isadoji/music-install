#!/bin/bash
# check_is3d_dimension.sh: iS3D `dimension` must match the MUSIC freeze-out surface.
#
# `dimension 3` takes the eta_s of each surface cell. On a boost-invariant 2+1D surface
# (MUSIC `boost_invariant 1`) that eta_s is always 0, so ALL sampled hadrons come out at
# z = 0 (AuAu 130, 2026-12-13: sigma_z ~ 1.9 fm after UrQMD against R_long ~ 7 fm, C2
# with a wide tail; all AuAu 130/200 femtoscopy before that date invalid).
# Correct: 2+1D -> dimension 2 (y_cut 2, eta_cut 4: iS3D_parameters_2p1d.dat);
#          3+1D -> dimension 3 (installed iS3D_parameters.dat).
#
# Usage:
#   check_is3d_dimension.sh params <iS3D_parameters.dat> <MUSIC input>   before launching
#   check_is3d_dimension.sh events <iS3D event file> [...]               after sampling
# Event files: one hadron per line, "pdg t x y z E px py pz", '#' lines are headers
# (the files the chain saves under is3d/). More than half of the hadrons at z = 0 exactly
# means dimension 3 on a 2+1D surface.
# Exits 1 on ERROR.
set -u
mode=${1:-}; shift || true
case "$mode" in
params)
    p=${1:?missing iS3D_parameters.dat}; m=${2:?missing MUSIC input file}
    d=$(awk -F'=' '/^dimension[[:space:]]/{gsub(/[[:space:]]/,"",$2); sub(/#.*/,"",$2); print $2+0; exit}' "$p")
    b=$(awk '/^boost_invariant[[:space:]]/{print $2+0; exit}' "$m")
    [ -n "$d" ] || { echo "ERROR $p: no 'dimension' line"; exit 1; }
    [ -n "$b" ] || { echo "WARN $m: no 'boost_invariant' line (MUSIC default 1 = 2+1D); dimension=$d"; b=1; }
    if [ "$b" = "1" ] && [ "$d" != "2" ]; then
        echo "ERROR $p: dimension=$d on a boost-invariant 2+1D surface ($m): every hadron at z=0; use dimension 2"; exit 1
    fi
    if [ "$b" = "0" ] && [ "$d" != "3" ]; then
        echo "ERROR $p: dimension=$d on a 3+1D surface ($m); use dimension 3"; exit 1
    fi
    echo "ok $p: dimension=$d matches boost_invariant=$b ($m)" ;;
events)
    [ $# -ge 1 ] || { echo "missing iS3D event file"; exit 2; }
    rc=0
    for f in "$@"; do
        read -r nz nt < <(awk '!/^#/ && NF>=9 {t++; if ($5+0 == 0) z++} END{print z+0, t+0}' "$f")
        if [ "$nt" -eq 0 ]; then echo "WARN $f: no hadron rows"; continue; fi
        frac=$(awk -v a="$nz" -v b="$nt" 'BEGIN{printf "%.3f", a/b}')
        if awk -v a="$nz" -v b="$nt" 'BEGIN{exit !(a > 0.5*b)}'; then
            echo "ERROR $f: $nz of $nt hadrons at z=0 (fraction $frac): dimension 3 on a 2+1D surface"; rc=1
        else
            echo "ok $f: $nz of $nt hadrons at z=0 (fraction $frac)"
        fi
    done
    exit $rc ;;
*) echo "usage: $0 params <iS3D_parameters.dat> <MUSIC input> | events <iS3D event file>..."; exit 2 ;;
esac
