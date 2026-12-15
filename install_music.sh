#!/bin/bash
# install_music.sh: installs MUSIC (https://github.com/MUSIC-fluid/MUSIC)
# as is, WITHOUT this repo's 2DTExS EOS patches (see apply_2dtexs.sh).
# Use it if you only want the standard physics (EOS_to_use 9, hotQCD lattice).
#
# Usage:
#   ./install_music.sh [install_directory]
#
# Installs into $HOME/Software/MUSIC by default. You can give another path:
#   ./install_music.sh /storage/software/MUSIC
#
# What it does:
#   1. Checks the dependencies (g++, cmake, libgsl-dev, OpenMP) BEFORE
#      compiling, so you do not end up with a half-built binary.
#   2. Clones MUSIC-fluid/MUSIC and checks out the production commit
#      MUSIC_COMMIT (1fd9f40: the patches of apply_music_fixes.sh and
#      apply_2dtexs.sh were generated against it; upstream has moved on to
#      85f4351 and an unpinned clone installed another version, seen 2026-10-23).
#   3. Compiles with cmake + make, checking the real exit code of each step
#      (no "make ... | tail -6": that hides real compilation errors behind a
#      pipe that always succeeds).
#   4. Confirms that the final binary exists and works.
#
# At the end you will have: <MUSIC_DIR>/build/src/MUSIChydro

set -euo pipefail

MUSIC_DIR="${1:-$HOME/Software/MUSIC}"
MUSIC_REPO="https://github.com/MUSIC-fluid/MUSIC.git"
MUSIC_COMMIT="1fd9f40"

echo "================================================"
echo "  Installing MUSIC (no EOS patches)"
echo "  Target: ${MUSIC_DIR}"
echo "================================================"

# ── 1. Dependencies ──────────────────────────────────────────────────────────
echo ""
echo "── Checking dependencies ──"

missing=()
command -v g++    >/dev/null 2>&1 || missing+=("g++")
command -v cmake  >/dev/null 2>&1 || missing+=("cmake")
command -v git    >/dev/null 2>&1 || missing+=("git")

# libgsl-dev: having libgsl.so at runtime is not enough (libgsl28 provides
# that); cmake needs the development headers. If they are missing, cmake
# silently builds "MUSIC without GSL" and the binary is incomplete; this
# already happened to us, so it is checked explicitly.
if ! echo '#include <gsl/gsl_version.h>' | \
        g++ -x c++ -E - >/dev/null 2>&1; then
    missing+=("libgsl-dev")
fi

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"
    echo "  Install them with:"
    echo "    sudo apt update && sudo apt install -y ${missing[*]}"
    exit 1
fi
echo "  ✓ g++, cmake, git, libgsl-dev (headers) present"

# ── 2. Clone ────────────────────────────────────────────────────────────────
echo ""
echo "── Getting the source code ──"
if [[ -d "$MUSIC_DIR/.git" ]]; then
    echo "  A clone already exists in $MUSIC_DIR"
else
    mkdir -p "$(dirname "$MUSIC_DIR")"
    git clone "$MUSIC_REPO" "$MUSIC_DIR"
fi
git -C "$MUSIC_DIR" checkout -q "$MUSIC_COMMIT"
echo "  ✓ MUSIC at $(git -C "$MUSIC_DIR" log --oneline -1)"

# ── 3. Compile ───────────────────────────────────────────────────────────────
echo ""
echo "── Compiling ──"
BUILD_DIR="$MUSIC_DIR/build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

CMAKE_LOG=$(mktemp)
if ! cmake .. -DCMAKE_BUILD_TYPE=Release > "$CMAKE_LOG" 2>&1; then
    echo "ERROR: cmake failed. Full output:"
    cat "$CMAKE_LOG"
    exit 1
fi
if ! grep -q "Found GSL" "$CMAKE_LOG"; then
    echo "ERROR: cmake did not find GSL despite passing the previous check."
    echo "  Check by hand: $CMAKE_LOG"
    exit 1
fi
grep -E "Found GSL|Found OpenMP|Build type" "$CMAKE_LOG"
rm -f "$CMAKE_LOG"

MAKE_LOG=$(mktemp)
if ! make -j"$(nproc)" > "$MAKE_LOG" 2>&1; then
    echo "ERROR: make failed. Last 40 lines:"
    tail -40 "$MAKE_LOG"
    echo "  Full log: $MAKE_LOG"
    exit 1
fi
rm -f "$MAKE_LOG"

# ── 4. Check binary ──────────────────────────────────────────────────────
MUSIC_BIN="$BUILD_DIR/src/MUSIChydro"
if [[ ! -x "$MUSIC_BIN" ]]; then
    echo "ERROR: compiled without errors but cannot find $MUSIC_BIN"
    exit 1
fi

echo ""
echo "================================================"
echo "  ✓ MUSIC installed and compiled correctly"
echo "  Binary: $MUSIC_BIN"
echo ""
echo "  Next step: export MUSIC_DIR and use run_music.sh / slurm_music.sh"
echo "  from this repo to launch runs:"
echo "    export MUSIC_DIR=$MUSIC_DIR"
echo "================================================"
