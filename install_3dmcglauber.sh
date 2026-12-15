#!/bin/bash
# install_3dmcglauber.sh: installs 3dMCGlauber (https://github.com/chunshen1987/3dMCGlauber),
# the 3D Monte-Carlo Glauber initial-condition generator used by MUSIC with
# Initial_profile 13 (non-boost-invariant evolution, e.g. Bi+Bi at NICA
# energies).
#
# It also applies two local patches:
#   patches/3dmcglauber_add_bi_nucleus.patch: adds the Bi-209 nucleus
#     (A=209, Z=83, R=6.96 fm, a=0.537 fm, arXiv:2401.00619 convention);
#     3dMCGlauber does not ship it.
#   patches/3dmcglauber_core_corona_split.patch: adds the core/corona split
#     of QCD strings as an INPUT PARAMETER (output_core_corona_split 1;
#     default 0 = behaviour identical to upstream, strictly additive), plus
#     two a-priori density variants (output_corecorona_density_diag,
#     output_core_corona_density_split + core_corona_density_threshold).
#     Same convention as MUSIC's 2DTExS EOS (patches/2dtexs/, EOS_to_use 20):
#     one single build, switched on/off with an input-file parameter, not a
#     separate build.
#
# Pinned commit GLAUBER_COMMIT (b6059e2, the production one). Only the
# 3dMCGlb.e target is compiled: upstream also defines Metropolis.e and
# Metropolis_for_dipole.e, which need LHAPDF (get_LHAPDF.sh) and are not used
# by the chain; a full `make` failed without LHAPDF and `make install` did
# not run (an old installation ended up like that, with the binary only in
# build/src/, seen 2026-10-23). With useQuarks 1 + cache_tables 1 (default
# and what the chain uses) Metropolis.e is only called if the tables
# tables/*valence_quark_samples*.dat are missing, and they ship with the repo.
# WITH_LHAPDF=1 reproduces the production installation: runs upstream's
# get_LHAPDF.sh (LHAPDF 6.2.1 from utilities/ + pdfset CT10nnlo downloaded
# from lhapdfsets.web.cern.ch) and compiles and installs all targets.
#
# Usage:
#   ./install_3dmcglauber.sh [install_directory]
#
# Installs into $HOME/Software/3dMCGlauber by default.
#
# At the end you will have: <GLAUBER_DIR>/3dMCGlb.e

set -euo pipefail

GLAUBER_DIR="${1:-$HOME/Software/3dMCGlauber}"
GLAUBER_REPO="https://github.com/chunshen1987/3dMCGlauber.git"
GLAUBER_COMMIT="b6059e2"
WITH_LHAPDF="${WITH_LHAPDF:-0}"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCH_FILE="${PROJECT_DIR}/patches/3dmcglauber_add_bi_nucleus.patch"
PATCH_FILE_CORECORONA="${PROJECT_DIR}/patches/3dmcglauber_core_corona_split.patch"

echo "================================================"
echo "  Installing 3dMCGlauber"
echo "  Target: ${GLAUBER_DIR}"
echo "================================================"

# ── 1. Dependencies ──────────────────────────────────────────────────────────
echo ""
echo "── Checking dependencies ──"

missing=()
command -v g++    >/dev/null 2>&1 || missing+=("g++")
command -v cmake  >/dev/null 2>&1 || missing+=("cmake")
command -v git    >/dev/null 2>&1 || missing+=("git")

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"
    echo "  Install them with:"
    echo "    sudo apt update && sudo apt install -y ${missing[*]}"
    exit 1
fi
echo "  ✓ g++, cmake, git present"

# ── 2. Clone ────────────────────────────────────────────────────────────────
echo ""
echo "── Getting the source code ──"
if [[ -d "$GLAUBER_DIR/.git" ]]; then
    echo "  A clone already exists in $GLAUBER_DIR"
else
    mkdir -p "$(dirname "$GLAUBER_DIR")"
    git clone "$GLAUBER_REPO" "$GLAUBER_DIR"
fi
git -C "$GLAUBER_DIR" checkout -q "$GLAUBER_COMMIT"
echo "  ✓ 3dMCGlauber at $(git -C "$GLAUBER_DIR" log --oneline -1)"

# ── 3. Bi nucleus patch ────────────────────────────────────────────────
echo ""
echo "── Applying patch (Bi nucleus) ──"
if grep -q '"Bi"' "$GLAUBER_DIR/src/Nucleus.cpp"; then
    echo "  Already applied, skipped."
else
    git -C "$GLAUBER_DIR" apply "$PATCH_FILE"
    echo "  ✓ Patch applied"
fi

# ── 3b. Core-corona split patch (parameter, default off) ────────────────────
echo ""
echo "── Applying patch (core-corona split) ──"
if grep -q "output_core_corona_split" "$GLAUBER_DIR/src/Glauber.cpp" 2>/dev/null; then
    echo "  Already applied, skipped."
else
    git -C "$GLAUBER_DIR" apply "$PATCH_FILE_CORECORONA"
    echo "  ✓ Patch applied (output_core_corona_split, default 0)"
fi

# ── 4. Compile ────────────────────────────────────────────────────────────────
echo ""
echo "── Compiling ──"
if [[ "$WITH_LHAPDF" == 1 && ! -e "$GLAUBER_DIR/LHAPDF_Lib/lib/libLHAPDF.so" ]]; then
    echo "  Compiling LHAPDF (upstream get_LHAPDF.sh)..."
    ( cd "$GLAUBER_DIR" && bash ./get_LHAPDF.sh "$(nproc)" > lhapdf_build.log 2>&1 ) \
        || { echo "ERROR: get_LHAPDF.sh failed (see $GLAUBER_DIR/lhapdf_build.log)"; exit 1; }
    [[ -d "$GLAUBER_DIR/LHAPDF_Lib/share/LHAPDF/CT10nnlo" ]] || { echo "ERROR: the CT10nnlo pdfset is missing"; exit 1; }
    echo "  ✓ LHAPDF + CT10nnlo in $GLAUBER_DIR/LHAPDF_Lib"
fi
BUILD_DIR="$GLAUBER_DIR/build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

CMAKE_LOG=$(mktemp)
if ! cmake .. -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON > "$CMAKE_LOG" 2>&1; then
    echo "ERROR: cmake failed. Full output:"
    cat "$CMAKE_LOG"
    exit 1
fi
rm -f "$CMAKE_LOG"

MAKE_LOG=$(mktemp)
TARGET=3dMCGlb.e; [[ "$WITH_LHAPDF" == 1 ]] && TARGET=all
if ! make -j"$(nproc)" $TARGET > "$MAKE_LOG" 2>&1; then
    echo "ERROR: make failed. Last 40 lines:"
    tail -40 "$MAKE_LOG"
    echo "  Full log: $MAKE_LOG"
    exit 1
fi
# `make install` would also install the Metropolis*.e (not compiled): copy by
# hand what it would install for 3dMCGlb.e (prefix = repo root,
# RPATH = <prefix>/lib).
if [[ "$WITH_LHAPDF" == 1 ]]; then
    make install >> "$MAKE_LOG" 2>&1 || { echo "ERROR: make install failed"; tail -40 "$MAKE_LOG"; exit 1; }
else
    install -D -m 755 src/3dMCGlb.e "$GLAUBER_DIR/3dMCGlb.e"
    install -D -m 755 src/lib3dMCGlb.so "$GLAUBER_DIR/lib/lib3dMCGlb.so"
fi
if ldd "$GLAUBER_DIR/3dMCGlb.e" | grep -q "not found"; then
    echo "ERROR: 3dMCGlb.e has unresolved libraries:"; ldd "$GLAUBER_DIR/3dMCGlb.e"; exit 1
fi
rm -f "$MAKE_LOG"

# ── 5. Check binary ──────────────────────────────────────────────────────
GLAUBER_BIN="$GLAUBER_DIR/3dMCGlb.e"
if [[ ! -x "$GLAUBER_BIN" ]]; then
    echo "ERROR: compiled without errors but cannot find $GLAUBER_BIN"
    exit 1
fi

echo ""
echo "================================================"
echo "  ✓ 3dMCGlauber installed and compiled correctly"
echo "  Binary: $GLAUBER_BIN"
echo ""
echo "  Next step: export GLAUBER_DIR and use generate_bibi_ic.sh"
echo "  from this repo to generate initial conditions:"
echo "    export GLAUBER_DIR=$GLAUBER_DIR"
echo "================================================"
