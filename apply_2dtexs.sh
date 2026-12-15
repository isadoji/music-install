#!/bin/bash
# apply_2dtexs.sh: installs the custom 2DTExS EOS (EOS_to_use 20) into a
# MUSIC already installed with install_music.sh (README §8.1).
#
# Unlike apply_music_fixes.sh (which only patches freeze_pseudo.cpp and
# read_in_parameters.cpp), this script installs the complete 2DTExS EOS:
#
#   1. New files: eos_2dtexs.h, eos_2dtexs.cpp
#   2. Fully replaced files: eos.cpp, CMakeLists.txt (stock MUSIC ones do not
#      register EOS 20, so they are replaced whole)
#   3. Patches to large files: freeze_pseudo.patch, read_in_parameters.patch
#      (idempotent: if apply_music_fixes.sh was already run, it detects them
#      as applied and does not fail)
#   4. Copies the EoS2DTExS.dat table (41MB, vendored in this repo under
#      patches/2dtexs/; it NO longer depends on a separate epos/ checkout)
#   5. Recompiles
#
# Usage:
#   ./apply_2dtexs.sh [MUSIC_directory]
#
# Uses $MUSIC_DIR or $HOME/Software/MUSIC by default.

set -euo pipefail

MUSIC_DIR="${1:-${MUSIC_DIR:-$HOME/Software/MUSIC}}"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$PROJECT_DIR/patches/2dtexs"

if [[ ! -d "$MUSIC_DIR/src" ]]; then
    echo "ERROR: not found: $MUSIC_DIR/src"
    echo "Usage: $0 /path/to/MUSIC"
    exit 1
fi

echo "================================================"
echo "  Installing the 2DTExS EOS (EOS_to_use 20) into MUSIC"
echo "  MUSIC dir : $MUSIC_DIR"
echo "================================================"

echo ""
echo "── Copying new files ──"
cp "$SRC_DIR/eos_2dtexs.h"   "$MUSIC_DIR/src/"  && echo "  ✓ eos_2dtexs.h"
cp "$SRC_DIR/eos_2dtexs.cpp" "$MUSIC_DIR/src/"  && echo "  ✓ eos_2dtexs.cpp"

echo ""
echo "── Replacing fully modified files ──"
cp "$SRC_DIR/eos.cpp"        "$MUSIC_DIR/src/"  && echo "  ✓ eos.cpp"
cp "$SRC_DIR/CMakeLists.txt" "$MUSIC_DIR/src/"  && echo "  ✓ CMakeLists.txt"

echo ""
echo "── Applying general patches (freeze_pseudo / read_in_parameters) ──"
apply_one() {
    local name="$1" patch="$2"
    if patch -p1 -d "$MUSIC_DIR" --dry-run -s < "$patch" >/dev/null 2>&1; then
        patch -p1 -d "$MUSIC_DIR" < "$patch"
        echo "  ✓ $name applied"
    else
        echo "  ! $name already applied or conflict, check by hand"
    fi
}
apply_one "freeze_pseudo.patch"      "$PROJECT_DIR/patches/freeze_pseudo.patch"
apply_one "read_in_parameters.patch" "$PROJECT_DIR/patches/read_in_parameters.patch"

echo ""
echo "── Copying the EoS2DTExS.dat table (vendored, 41MB) ──"
TABLE_DST="$MUSIC_DIR/EOS/2DTExS"
mkdir -p "$TABLE_DST"
cp "$SRC_DIR/EoS2DTExS.dat" "$TABLE_DST/"
echo "  ✓ EoS2DTExS.dat → $TABLE_DST/"

echo ""
echo "── Recompiling ──"
BUILD_DIR="$MUSIC_DIR/build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"
cmake .. -DCMAKE_BUILD_TYPE=Release > /dev/null
make -j"$(nproc)" | tail -6

echo ""
echo "================================================"
echo "  Done. Use EOS_to_use 20 in the config."
echo "  Table: $TABLE_DST/EoS2DTExS.dat"
echo "================================================"
