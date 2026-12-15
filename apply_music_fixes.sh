#!/bin/bash
# apply_music_fixes.sh: applies general patches to a MUSIC already installed
# with install_music.sh (README §8.1):
#
#   - freeze_pseudo.patch: removes a free(particleList) that hangs in large
#     runs (Cooper-Frye with many sampled particles).
#   - read_in_parameters.patch: accepts EOS_to_use up to 20 (only needed for
#     a custom EOS such as 2DTExS; the 2DTExS code and table are installed
#     by apply_2dtexs.sh).
#   - hydro_source_strings_norm_clamp.patch: in compute_norm_for_strings(),
#     a string with eta_s_right < eta_s_left (reversed span) makes
#     E_string_norm strongly negative instead of close to zero; the original
#     std::max(E_string_norm, small_eps) is sign-blind and ends up using
#     small_eps, blowing it->norm up to ~1e12-1e14. Confirmed on real
#     production ICs (6/656 strings, Bi+Bi 5.8 GeV campaign).
#     Fix: std::max(std::abs(E_string_norm), small_eps).
#
# Usage:
#   ./apply_music_fixes.sh [MUSIC_directory]
#
# Uses $MUSIC_DIR or $HOME/Software/MUSIC by default.

set -euo pipefail

MUSIC_DIR="${1:-${MUSIC_DIR:-$HOME/Software/MUSIC}}"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ ! -d "$MUSIC_DIR/src" ]]; then
    echo "ERROR: not found: $MUSIC_DIR/src"
    echo "Usage: $0 /path/to/MUSIC"
    exit 1
fi

echo "================================================"
echo "  Applying general fixes to MUSIC"
echo "  MUSIC dir : $MUSIC_DIR"
echo "================================================"

apply_one() {
    local name="$1" file="$2" patch="$3"
    if patch -p1 -d "$MUSIC_DIR" --dry-run -s < "$patch" >/dev/null 2>&1; then
        patch -p1 -d "$MUSIC_DIR" < "$patch"
        echo "  ✓ $name applied"
    else
        echo "  ! $name already applied or conflict, check by hand ($file)"
    fi
}

apply_one "freeze_pseudo.patch"        "src/freeze_pseudo.cpp"        "$PROJECT_DIR/patches/freeze_pseudo.patch"
apply_one "read_in_parameters.patch"   "src/read_in_parameters.cpp"   "$PROJECT_DIR/patches/read_in_parameters.patch"
apply_one "hydro_source_strings_norm_clamp.patch" "src/hydro_source_strings.cpp" "$PROJECT_DIR/patches/hydro_source_strings_norm_clamp.patch"

echo ""
echo "── Recompiling ──"
BUILD_DIR="$MUSIC_DIR/build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"
cmake .. -DCMAKE_BUILD_TYPE=Release > /dev/null
make -j"$(nproc)" | tail -6

echo ""
echo "================================================"
echo "  Done."
echo "================================================"
