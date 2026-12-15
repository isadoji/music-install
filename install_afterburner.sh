#!/bin/bash
# install_afterburner.sh: installs the chain's UrQMD afterburner
# (https://bitbucket.org/Chunshen1987/urqmd_afterburner: osc2u.e + urqmd.e,
# UrQMD 3.4 reading the iS3D particle list instead of a collision), pinned to
# the commit used in production (09eeac2) and with three patches
# (README §8.4):
#
#   - urqmd_afterburner_frr_seed.patch: seeds frr0/frrx/frry/frrz with the
#     creation point read from the list (the iS3D surface). Without it,
#     particles that do not interact inside the afterburner come out in the
#     f19/f20 with freeze-out position (0,0,0,0) (Bug #2).
#     Since 2026-12-11 it seeds with the formation time tform (osc2u
#     back-propagates everything to tmin): without that they stayed at
#     t=tmin, shifted by -v*(tform-tmin) along their trajectory
#     ("tformseed" bug).
#   - urqmd_afterburner_burner_keep_f19.patch: removes `f19` from uqmd.burner
#     (listing fNN SUPPRESSES that output; see skills/hic-chain/references/urqmd.md).
#     Production scripts write their own uqmd.burner; this only fixes the
#     example one.
#   - urqmd_afterburner_rseed_env.patch: fixed seed via the environment
#     variable URQMD_RSEED>0. In old-event mode (afterburner) `rsd` does NOT
#     work: input() returns before reading the burner (input.f:454), the
#     burner is re-read per event in getoldevent, and by then uinit has
#     already decided fixedseed=.false.; each event reseeds with time() in
#     seconds (urqmd.f:66-68), so processes starting in the same second share
#     the random stream (verified: byte-identical outputs). With URQMD_RSEED
#     the output is reproducible; without it, same as before.
#
# At the end it generates urqmd/tables.dat (decay-width table, binary
# "unformatted" = system dependent: it is generated on the target machine,
# not copied).
#
# Source: bitbucket clone at 09eeac2; if bitbucket does not answer, it uses
# the vendored copy vendor/urqmd_afterburner-09eeac2.tar.gz (git archive of
# the same commit), so the installation does not depend on upstream staying
# alive (urqmd.org already stopped serving the 3.4 tar). At the end it runs a
# self-test that fails if the binary ignores URQMD_RSEED.
#
# Usage:
#   ./install_afterburner.sh [install_directory]
# Installs into $HOME/Software/urqmd_afterburner by default.
# At the end you will have: <DIR>/osc2u/osc2u.e  <DIR>/urqmd/urqmd.e  <DIR>/urqmd/tables.dat

set -euo pipefail

AB_DIR="${1:-$HOME/Software/urqmd_afterburner}"
AB_REPO="https://bitbucket.org/Chunshen1987/urqmd_afterburner.git"
AB_COMMIT="09eeac2"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
AB_VENDOR="$PROJECT_DIR/vendor/urqmd_afterburner-${AB_COMMIT}.tar.gz"

echo "================================================"
echo "  Installing urqmd_afterburner (${AB_COMMIT})"
echo "  Target: ${AB_DIR}"
echo "================================================"

missing=()
for c in gfortran make patch; do command -v $c >/dev/null 2>&1 || missing+=("$c"); done
if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: missing dependencies: ${missing[*]}"; exit 1
fi

# ── 1. Source at the production commit ────────────────────────────────────
if [[ -d "$AB_DIR/.git" ]]; then
    echo "  A clone already exists in $AB_DIR"
    git -C "$AB_DIR" checkout -q "$AB_COMMIT"
elif [[ -f "$AB_DIR/urqmd/src/init.f" ]]; then
    echo "  A (vendored) copy already exists in $AB_DIR"
else
    mkdir -p "$(dirname "$AB_DIR")"
    if command -v git >/dev/null 2>&1 && timeout 60 git clone -q "$AB_REPO" "$AB_DIR" 2>/dev/null; then
        git -C "$AB_DIR" checkout -q "$AB_COMMIT"
        echo "  ✓ cloned from bitbucket (${AB_COMMIT})"
    else
        rm -rf "$AB_DIR"
        echo "  bitbucket not available: using the vendored copy $(basename "$AB_VENDOR")"
        mkdir -p "$AB_DIR"
        tar -xzf "$AB_VENDOR" -C "$AB_DIR" --strip-components=1
    fi
fi

# ── 2. Patches (idempotent) ───────────────────────────────────────────────
cd "$AB_DIR"
PATCHED=0
if grep -q "frrx(i)=rx(i)" urqmd/src/output.f; then
    echo "  ✓ frr seed already applied"
else
    patch -p1 < "$PROJECT_DIR/patches/urqmd_afterburner_frr_seed.patch"
    echo "  ✓ frr seed applied"; PATCHED=1
fi
if grep -q "URQMD_RSEED" urqmd/src/init.f; then
    echo "  ✓ URQMD_RSEED already applied"
else
    patch -p1 < "$PROJECT_DIR/patches/urqmd_afterburner_rseed_env.patch"
    echo "  ✓ URQMD_RSEED applied"; PATCHED=1
fi
if grep -qx "f19" urqmd/uqmd.burner; then
    patch -p1 < "$PROJECT_DIR/patches/urqmd_afterburner_burner_keep_f19.patch"
    echo "  ✓ uqmd.burner: f19 no longer suppressed"
else
    echo "  ✓ uqmd.burner already fixed"
fi

# ── 3. Compile ─────────────────────────────────────────────────────────────
# The make target is urqmd.e itself: if it exists, it is not rebuilt even if
# src/ changed. After patching it must be deleted.
[[ $PATCHED -eq 1 ]] && rm -f urqmd/urqmd.e osc2u/osc2u.e
# The GNUmakefiles use FC=f77 (make's default). On machines without the f77
# alias (e.g. RHEL) it fails with `f77: No such file or directory`: compile
# with gfortran explicitly, which is what f77 is on Debian/Ubuntu.
make -s FC=gfortran
[[ -x osc2u/osc2u.e && -x urqmd/urqmd.e ]] || { echo "ERROR: executables missing"; exit 1; }
echo "  ✓ osc2u/osc2u.e  urqmd/urqmd.e"

# ── 4. tables.dat ───────────────────────────────────────────────────────────
# UrQMD computes and writes it if it cannot find it. Triggered with a run on
# an empty input list (it ends with an error after writing the table, that
# is expected).
if [[ -s urqmd/tables.dat ]]; then
    echo "  ✓ tables.dat already exists"
else
    echo "  Generating urqmd/tables.dat (a couple of minutes)..."
    T=$(mktemp -d)
    cp urqmd/urqmd.e urqmd/uqmd.burner "$T/"
    : > "$T/OSCAR.input"
    ( cd "$T" && URQMD_TAB=tables.dat ftn09=uqmd.burner ftn10=OSCAR.input ./urqmd.e > gen.log 2>&1 || true )
    [[ -s "$T/tables.dat" ]] || { echo "ERROR: tables.dat was not generated (see $T/gen.log)"; exit 1; }
    mv "$T/tables.dat" urqmd/tables.dat; rm -rf "$T"
    echo "  ✓ tables.dat generated"
fi

# ── 5. Seed self-test ───────────────────────────────────────────────
# The binary must recognize URQMD_RSEED (otherwise production scripts abort,
# but better to find out here). Run on an empty list: it is enough that
# uinit prints the seed.
grep -aq URQMD_RSEED urqmd/urqmd.e || { echo "ERROR: urqmd.e lacks the URQMD_RSEED patch"; exit 1; }
T=$(mktemp -d)
ln -s "$AB_DIR/urqmd/tables.dat" "$T/tables.dat"
cp urqmd/urqmd.e urqmd/uqmd.burner "$T/"; : > "$T/OSCAR.input"
( cd "$T" && URQMD_RSEED=12345 URQMD_TAB=tables.dat ftn09=uqmd.burner ftn10=OSCAR.input ./urqmd.e > seed.log 2>&1 || true )
if grep -aq "fixed random number" "$T/seed.log"; then
    echo "  ✓ self-test: URQMD_RSEED recognized"; rm -rf "$T"
else
    echo "ERROR: urqmd.e did not report 'fixed random number' with URQMD_RSEED=12345 (see $T/seed.log)"; exit 1
fi

echo ""
echo "Done: $AB_DIR"
