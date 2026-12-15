#!/bin/bash
# check_b_range.sh: checks the impact parameter of a UrQMD output:
#   f19/f20 OSCAR1997A: 4-field event lines (event npart b phi)
#   f14: lines `impact_parameter_real/min/max(fm): b bmin bmax ...`
# Fails if any b falls outside [bmin, bmax] or if all b are equal
# (symptom of the lowercase `imp` bug, references/urqmd.md §1).
# Usage: check_b_range.sh <file> <bmin> <bmax>
set -u
[ $# -eq 3 ] || { echo "usage: $0 <f19|f14> <bmin> <bmax>"; exit 2; }
awk -v lo="$2" -v hi="$3" '
  /^[[:space:]]*impact_parameter/ { b=$2; seen=1 }
  !/impact_parameter/ && NF==4 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ { b=$3; seen=1 }
  seen { n++; s+=b; if (n==1||b<mn) mn=b; if (n==1||b>mx) mx=b; if (b<lo-1e-6||b>hi+1e-6) bad++; seen=0 }
  END {
    if (n==0) { print "ERROR: no events with b found"; exit 1 }
    printf "events %d  b min %.3f  max %.3f  mean %.3f  (requested range [%s, %s])\n", n, mn, mx, s/n, lo, hi
    if (bad>0) { printf "ERROR: %d events out of range\n", bad; exit 1 }
    if (n>1 && mx-mn<1e-6) { print "ERROR: all events have the same b (lowercase imp?)"; exit 1 }
    print "ok"
  }' "$1"
