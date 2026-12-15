#!/bin/bash
# install_is3d.sh: installs iS3D (https://github.com/derekeverett/iS3D),
# the particle sampler on the freeze-out surface (Cooper-Frye), with ALL the
# patches used by the production 3+1D MUSIC chain already applied (same tree
# as the production cluster installation, verified 2026-10-23):
#
#   1. iS3D_deltafReader_bilinear_fix.patch   transposed δf table with include_baryon 1
#                                              (p̄/p ~2.4 instead of ~1)
#   2. iS3D_deltafReader_table_clamp.patch     cells with (T, μ_B) outside the δf table
#                                              aborted the whole sampling
#   3. iS3D_mode8_music_3p1d_reader.patch      `mode 8` reader: binary 3+1D MUSIC surface
#                                              (34 float32/cell); does not exist upstream
#   4. iS3D_smooth_kernels_chunk_memset.patch  per-chunk buffer was not re-zeroed (spurious
#                                              floor in smooth spectra, operation 1)
#   5. iS3D_muS_muQ_chemical_potentials.patch  sampling ignored the surface's μ_S and μ_Q
#                                              (K⁺/K⁻≈1 instead of ≈2.2 at 5.8 GeV)
#
# It also copies configs/iS3D_parameters_music3p1d.dat as iS3D_parameters.dat
# (mode 8, dimension 3, df_mode 2, include_baryon 1, hrg_eos 1; the upstream
# original is kept as iS3D_parameters.dat.upstream), installs
# iS3D_parameters_2p1d.dat (dimension 2, for boost-invariant 2+1D surfaces)
# and sets PDG/chosen_particles.dat = chosen_particles_common_to_smash_urqmd.dat
# (256 species that UrQMD 3.4 knows how to decay). See README §8.3.
#
# Usage:
#   ./install_is3d.sh [install_directory]
#
# Installs into $HOME/Software/iS3D by default.
#
# At the end you will have: <IS3D_DIR>/iS3D (cmake install copies it to the clone root)

set -euo pipefail

IS3D_DIR="${1:-$HOME/Software/iS3D}"
IS3D_REPO="https://github.com/derekeverett/iS3D.git"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCH_DIR="${PROJECT_DIR}/patches"
PARAMS_FILE="${PROJECT_DIR}/configs/iS3D_parameters_music3p1d.dat"
# upstream commit the patches 2-5 were generated against
IS3D_COMMIT="ede5cd4"

echo "================================================"
echo "  Installing iS3D"
echo "  Target: ${IS3D_DIR}"
echo "================================================"

# ── 1. Dependencies ──────────────────────────────────────────────────────────
echo ""
echo "── Checking dependencies ──"

missing=()
command -v g++    >/dev/null 2>&1 || missing+=("g++")
command -v cmake  >/dev/null 2>&1 || missing+=("cmake")
command -v git    >/dev/null 2>&1 || missing+=("git")
command -v patch  >/dev/null 2>&1 || missing+=("patch")

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"
    echo "  Install them with:"
    echo "    sudo apt update && sudo apt install -y ${missing[*]}"
    exit 1
fi
echo "  ✓ g++, cmake, git, patch present"

# ── 2. Clone ────────────────────────────────────────────────────────────────
echo ""
echo "── Getting the source code ──"
if [[ -d "$IS3D_DIR/.git" ]]; then
    echo "  A clone already exists in $IS3D_DIR"
else
    mkdir -p "$(dirname "$IS3D_DIR")"
    git clone "$IS3D_REPO" "$IS3D_DIR"
fi
# Pinned commit: the 5 patches were generated against it (previously it only
# warned if the clone was at another commit). With the tree already patched
# the checkout keeps the local changes (same commit, nothing to move).
git -C "$IS3D_DIR" checkout -q "$IS3D_COMMIT"
echo "  ✓ iS3D at $(git -C "$IS3D_DIR" log --oneline -1)"

# ── 3. Patches ───────────────────────────────────────────────────────────────
echo ""
echo "── Applying patches ──"

# 3.1 bilinear (old format: single-file diff, applied with an explicit path)
DFR="$IS3D_DIR/src/cpp/deltafReader.cpp"
if grep -q 'f_data\[imuBL\]\[iTL\]' "$DFR" 2>/dev/null; then
    echo "  [1/5] bilinear δf: already applied, skipped."
else
    patch -s "$DFR" "$PATCH_DIR/iS3D_deltafReader_bilinear_fix.patch"
    echo "  [1/5] ✓ bilinear δf (indexes f_data[imuB][iT])"
fi

# 3.2-3.5 git diffs (-p1 from the clone root), in order. Idempotent via a text
# marker (the patches overlap in readindata.cpp/deltafReader.cpp, so a
# "patch -R --dry-run" cannot detect the ones already applied)
i=2
for SPEC in "iS3D_deltafReader_table_clamp.patch|T_clamped|src/cpp/deltafReader.cpp" \
            "iS3D_mode8_music_3p1d_reader.patch|read_surf_VH_MUSIC_3p1D|src/cpp/readindata.cpp" \
            "iS3D_smooth_kernels_chunk_memset.patch|re-zero the chunk buffer|src/cpp/emissionfunction_smooth_kernels.cpp" \
            "iS3D_muS_muQ_chemical_potentials.patch|muSQ patch|src/cpp/deltafReader.cpp"; do
    IFS='|' read -r P MARK FILE <<< "$SPEC"
    if grep -q "$MARK" "$IS3D_DIR/$FILE" 2>/dev/null; then
        echo "  [$i/5] $P: already applied, skipped."
    elif patch -s -p1 --dry-run -d "$IS3D_DIR" < "$PATCH_DIR/$P" >/dev/null 2>&1; then
        patch -s -p1 -d "$IS3D_DIR" < "$PATCH_DIR/$P"
        echo "  [$i/5] ✓ $P"
    else
        echo "ERROR: $P does not apply cleanly on $IS3D_DIR (commit different from $IS3D_COMMIT?)"
        exit 1
    fi
    i=$((i+1))
done

# 3.6 production parameters (MUSIC 3+1D)
if [[ ! -f "$IS3D_DIR/iS3D_parameters.dat.upstream" ]]; then
    cp "$IS3D_DIR/iS3D_parameters.dat" "$IS3D_DIR/iS3D_parameters.dat.upstream"
fi
cp "$PARAMS_FILE" "$IS3D_DIR/iS3D_parameters.dat"
echo "  ✓ iS3D_parameters.dat = configs/iS3D_parameters_music3p1d.dat (mode 8, dimension 3, hrg_eos 1)"
# variant for boost-invariant 2+1D surfaces (IP-Glasma + MUSIC boost_invariant 1):
# dimension 3 on a 2+1D surface puts ALL hadrons at z=0 (README §8.3)
cp "${PROJECT_DIR}/configs/iS3D_parameters_music2p1d.dat" "$IS3D_DIR/iS3D_parameters_2p1d.dat"
echo "  ✓ iS3D_parameters_2p1d.dat = configs/iS3D_parameters_music2p1d.dat (dimension 2, y_cut 2, eta_cut 4)"

# 3.7 hadron table compatible with UrQMD 3.4 (hrg_eos 1 + 256 common species).
# With the SMASH table (hrg_eos 2, upstream default) UrQMD leaves resonances undecayed
# (pdg 0 in the f19, their pions missing) and aborts with STOP 137 (README §8.3).
CHOSEN="$IS3D_DIR/PDG/chosen_particles.dat"
COMMON="$IS3D_DIR/PDG/chosen_particles_common_to_smash_urqmd.dat"
if [[ ! -f "$COMMON" ]]; then
    echo "ERROR: $COMMON is missing (commit different from $IS3D_COMMIT?)"; exit 1
fi
if ! cmp -s "$COMMON" "$CHOSEN"; then
    [[ -f "$CHOSEN.upstream" ]] || cp "$CHOSEN" "$CHOSEN.upstream"
    cp "$COMMON" "$CHOSEN"
fi
echo "  ✓ PDG/chosen_particles.dat = chosen_particles_common_to_smash_urqmd.dat ($(grep -c . "$CHOSEN") species)"

# ── 4. Compile ────────────────────────────────────────────────────────────────
echo ""
echo "── Compiling ──"
BUILD_DIR="$IS3D_DIR/build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

CMAKE_LOG=$(mktemp)
if ! cmake .. > "$CMAKE_LOG" 2>&1; then
    echo "ERROR: cmake failed. Full output:"
    cat "$CMAKE_LOG"
    exit 1
fi
rm -f "$CMAKE_LOG"

MAKE_LOG=$(mktemp)
if ! make -j"${NJOBS:-$(nproc)}" > "$MAKE_LOG" 2>&1; then
    echo "ERROR: make failed. Last 40 lines:"
    tail -40 "$MAKE_LOG"
    echo "  Full log: $MAKE_LOG"
    exit 1
fi
make install >> "$MAKE_LOG" 2>&1 || true
rm -f "$MAKE_LOG"

echo ""
echo "================================================"
echo "  ✓ iS3D installed with the 5 patches (README §8.3)"
echo "  Binary: $IS3D_DIR/iS3D"
echo ""
echo "  When running, the output must include a line"
echo "    muSQ patch: (T, muB, muS, muQ) = (...) GeV"
echo "  with μ_S ≠ 0 for MUSIC surfaces at finite μ_B."
echo "================================================"
