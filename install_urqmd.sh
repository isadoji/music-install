#!/bin/bash
# install_urqmd.sh: installs UrQMD 3.4 (http://urqmd.org) in cascade mode,
# with the build patch for gfortran >= 10 already applied
# (patches/urqmd_Linux.mk.patch).
#
# The UrQMD source tar can NOT be cloned with git nor redistributed from this
# repo (urqmd.org license): it must be downloaded by hand once, accepting the
# site's terms, or this script tries it with curl if the site allows it
# without login.
#
# Usage:
#   ./install_urqmd.sh [install_directory]
#
# Installs into $HOME/Software/urqmd-3.4 by default.
#
# At the end you will have: <URQMD_DIR>/urqmd.x86_64

set -euo pipefail

URQMD_DIR="${1:-$HOME/Software/urqmd-3.4}"
URQMD_URL="http://urqmd.org/download/urqmd-3.4.tar"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PATCH_FILE="${PROJECT_DIR}/patches/urqmd_Linux.mk.patch"

echo "================================================"
echo "  Installing UrQMD 3.4 (cascade mode)"
echo "  Target: ${URQMD_DIR}"
echo "================================================"

# ── 1. Dependencies ──────────────────────────────────────────────────────────
echo ""
echo "── Checking dependencies ──"

missing=()
command -v gfortran >/dev/null 2>&1 || missing+=("gfortran")
command -v make      >/dev/null 2>&1 || missing+=("make")
command -v patch     >/dev/null 2>&1 || missing+=("patch")

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"
    echo "  Install them with:"
    echo "    sudo apt update && sudo apt install -y ${missing[*]}"
    exit 1
fi
echo "  ✓ gfortran, make, patch present"

GFC_MAJOR=$(gfortran -dumpversion | cut -d. -f1)
echo "  gfortran detected: version ${GFC_MAJOR}.x"

# ── 2. Download and extract ───────────────────────────────────────────────────
echo ""
echo "── Getting the source code ──"
mkdir -p "$(dirname "$URQMD_DIR")"

if [[ -d "$URQMD_DIR" && -f "$URQMD_DIR/urqmd.f" ]]; then
    echo "  A source tree already exists in $URQMD_DIR, skipping the download."
else
    TAR_FILE="$(dirname "$URQMD_DIR")/urqmd-3.4.tar"
    if [[ ! -f "$TAR_FILE" ]]; then
        echo "  Downloading from $URQMD_URL ..."
        curl -fsSL -o "$TAR_FILE" "$URQMD_URL" || true
        # urqmd.org redirects the whole domain to the maintainer's page
        # (itp.uni-frankfurt.de), which answers 200 with HTML instead of 404;
        # curl -f does not see this as an error, so the content is checked.
        if [[ ! -f "$TAR_FILE" ]] || ! tar tf "$TAR_FILE" >/dev/null 2>&1; then
            rm -f "$TAR_FILE"
            echo "ERROR: automatic download failed (urqmd.org no longer serves"
            echo "  urqmd-3.4.tar directly: the domain redirects to the maintainer's"
            echo "  page, which nowadays only publishes UrQMD 4.0)."
            echo "  Put a valid urqmd-3.4.tar by hand at:"
            echo "    $TAR_FILE"
            echo "  (ask urqmd@urqmd.org for it, or copy it from a checkout that"
            echo "  already has it, md5 7b858c35118313bce02b3407d95a82fd)"
            echo "  then run this script again."
            exit 1
        fi
    fi
    mkdir -p "$URQMD_DIR"
    tar xf "$TAR_FILE" -C "$(dirname "$URQMD_DIR")"
fi

# ── 3. Build patch (gfortran >= 10) ────────────────────────────────
echo ""
echo "── Applying build patch (gfortran >= 10) ──"
if grep -q -- "-std=legacy" "$URQMD_DIR/mk/Linux.mk" 2>/dev/null; then
    echo "  Already applied, skipped."
else
    patch "$URQMD_DIR/mk/Linux.mk" "$PATCH_FILE"
    echo "  ✓ Patch applied (-std=legacy -fallow-argument-mismatch -ffixed-line-length-none)"
fi

# ── 4. Compile ───────────────────────────────────────────────────────────────
echo ""
echo "── Compiling ──"
cd "$URQMD_DIR"

MAKE_LOG=$(mktemp)
if ! make > "$MAKE_LOG" 2>&1; then
    echo "ERROR: make failed. Last 40 lines:"
    tail -40 "$MAKE_LOG"
    echo "  Full log: $MAKE_LOG"
    exit 1
fi
rm -f "$MAKE_LOG"

# ── 5. Check binary ──────────────────────────────────────────────────────
URQMD_BIN="$URQMD_DIR/urqmd.x86_64"
if [[ ! -x "$URQMD_BIN" ]]; then
    echo "ERROR: compiled without errors but cannot find $URQMD_BIN"
    exit 1
fi

echo ""
echo "================================================"
echo "  ✓ UrQMD 3.4 installed and compiled correctly"
echo "  Binary: $URQMD_BIN"
echo ""
echo "  Next step: export URQMD_DIR and use"
echo "  scripts/run_urqmd_cascade.sh / scripts/slurm_urqmd_cascade_array.sh"
echo "  from this repo to run the yield check (README §9):"
echo "    export URQMD_DIR=$URQMD_DIR"
echo "================================================"
