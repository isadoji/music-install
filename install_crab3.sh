#!/bin/bash
# install_crab3.sh: installs CRAB3 (https://github.com/chunshen1987/crab3,
# fork of Scott Pratt's CRAB "Correlation After Burner"), with these changes
# already applied (README §8.5):
#
#   - NPHASEMAX -> 200e6 (static array of pointers holding ALL pooled pi+ of
#     the run; large campaigns exceed it and crab.e aborts asking to raise
#     it). Done with sed, not with crab3_increase_nphasemax.patch: upstream
#     ships 5000 (not 20e6 as the patch assumed) and the patch failed on a
#     clean installation (2026-10-23).
#   - MIXED_PAIRS_FOR_DENOM enabled and NMAX_FOR_MIXING 10000 -> 200000,
#     as in the production installation (upstream ships it commented out).
#   - crab3_nmax_mixing_heap_fix.patch: moves the MIXED_PAIRS_FOR_DENOM
#     arrays from the stack to the heap (avoids stack overflow with a large
#     NMAX_FOR_MIXING).
#
# CRAB3 does not use cmake: it is compiled as a single translation unit
# (crab.cpp includes the other .cpp files via #include).
#
# Usage:
#   ./install_crab3.sh [install_directory]
#
# Installs into $HOME/Software/crab3 by default.
#
# At the end you will have: <CRAB3_DIR>/crab.e

set -euo pipefail

CRAB3_DIR="${1:-$HOME/Software/crab3}"
CRAB3_REPO="https://github.com/chunshen1987/crab3.git"
CRAB3_COMMIT="7e885f5"   # the production one
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "================================================"
echo "  Installing CRAB3"
echo "  Target: ${CRAB3_DIR}"
echo "================================================"

# ── 1. Dependencies ──────────────────────────────────────────────────────────
echo ""
echo "── Checking dependencies ──"

missing=()
command -v g++   >/dev/null 2>&1 || missing+=("g++")
command -v git   >/dev/null 2>&1 || missing+=("git")
command -v patch >/dev/null 2>&1 || missing+=("patch")

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"
    echo "  Install them with:"
    echo "    sudo apt update && sudo apt install -y ${missing[*]}"
    exit 1
fi
echo "  ✓ g++, git, patch present"

# ── 2. Clone ────────────────────────────────────────────────────────────────
echo ""
echo "── Getting the source code ──"
if [[ -d "$CRAB3_DIR/.git" ]]; then
    echo "  A clone already exists in $CRAB3_DIR"
else
    mkdir -p "$(dirname "$CRAB3_DIR")"
    git clone "$CRAB3_REPO" "$CRAB3_DIR"
fi
git -C "$CRAB3_DIR" checkout -q "$CRAB3_COMMIT"

# ── 3. Patches ───────────────────────────────────────────────────────────────
echo ""
echo "── Applying patches ──"

C="$CRAB3_DIR/crab.cpp"
grep -qE '^#define NPHASEMAX [0-9]+' "$C" || { echo "ERROR: cannot find '#define NPHASEMAX' in $C"; exit 1; }
sed -i -E 's|^#define NPHASEMAX [0-9]+|#define NPHASEMAX 200000000|' "$C"
sed -i -E 's|^/\* *#define MIXED_PAIRS_FOR_DENOM *\*/|#define MIXED_PAIRS_FOR_DENOM|' "$C"
sed -i -E 's|^#define NMAX_FOR_MIXING [0-9]+|#define NMAX_FOR_MIXING 200000|' "$C"
for d in "NPHASEMAX 200000000" "MIXED_PAIRS_FOR_DENOM" "NMAX_FOR_MIXING 200000"; do
    grep -qx "#define $d" "$C" || { echo "ERROR: '#define $d' did not end up in $C"; exit 1; }
done
echo "  ✓ NPHASEMAX=200000000, MIXED_PAIRS_FOR_DENOM, NMAX_FOR_MIXING=200000"

if grep -q "new double\[NMAX_FOR_MIXING\]" "$CRAB3_DIR/source_files/crab_main.cpp" 2>/dev/null; then
    echo "  Mixing arrays already on the heap, skipped."
else
    patch "$CRAB3_DIR/source_files/crab_main.cpp" "$PROJECT_DIR/patches/crab3_nmax_mixing_heap_fix.patch"
    echo "  ✓ MIXED_PAIRS_FOR_DENOM arrays moved to the heap"
fi

# ── 4. Compile ───────────────────────────────────────────────────────────────
echo ""
echo "── Compiling ──"
cd "$CRAB3_DIR"

BUILD_LOG=$(mktemp)
if ! g++ -O2 -o crab.e crab.cpp > "$BUILD_LOG" 2>&1; then
    echo "ERROR: compilation failed. Full output:"
    cat "$BUILD_LOG"
    exit 1
fi
rm -f "$BUILD_LOG"

if [[ ! -x "$CRAB3_DIR/crab.e" ]]; then
    echo "ERROR: compiled without errors but cannot find $CRAB3_DIR/crab.e"
    exit 1
fi

echo ""
echo "================================================"
echo "  ✓ CRAB3 installed and compiled correctly"
echo "  Binary: $CRAB3_DIR/crab.e"
echo ""
echo "  Reminder (README §8.5):"
echo "    - create results/ before running crab.e (or crab.e segfaults)"
echo "    - the SLURM job --mem cannot be set statically: use an"
echo "      intermediate 'autosize' step that measures the real multiplicity"
echo "      before launching the real job"
echo "================================================"
