#!/usr/bin/env python3
"""Closure tests for decay_post_urqmd.py (run before using it on production).

1. decay length: mean lab displacement / (beta gamma) == c*tau  (per species)
2. branching ratios: channel frequencies == input BRs
3. conservation: 4-momentum and electric charge in every decay (incl. chains)
4. DCA: a pion from the origin has DCA 0; a pion from a displaced vertex
   moving radially away also 0; moving tangentially = vertex distance.
"""
import math
import os
import sys
from collections import Counter

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import decay_post_urqmd as D  # noqa: E402

CHARGE = {22: 0, 111: 0, 211: 1, 221: 0, 310: 0, 130: 0, 311: 0, 321: 1, 2112: 0,
          2212: 1, 3122: 0, 3112: -1, 3212: 0, 3222: 1, 3312: -1, 3322: 0, 3334: -1}


def q(p):
    c = CHARGE[abs(p)]
    return c if p > 0 else -c


rng = np.random.default_rng(1)
N = 200000
ok = True

# 1+2: single decay step, no recursion: temporarily treat daughters as stable
saved = dict(D.CHANNELS)
for parent in [221, 310, 3122, -3122, 3222, 3112, 3212, 3322, 3312, 3334]:
    a = abs(parent)
    m = D.MASS[a]
    pmag = 0.8
    E = math.sqrt(pmag * pmag + m * m)
    bg = pmag / m
    D.CHANNELS = {a: saved[a]}                     # only the parent decays
    lengths, chans, dE, dp, dq = [], Counter(), 0.0, 0.0, 0
    for _ in range(N if a != 3334 else N // 2):
        out = []
        D.decay(rng, parent, (E, 0.0, 0.0, pmag), (0.0, 0.0, 0.0, 0.0), None, out, Counter())
        v = out[0][2]
        lengths.append(v[3])
        chans[tuple(sorted(d for d, *_ in out))] += 1
        Es = sum(o[1][0] for o in out); pz = sum(o[1][3] for o in out)
        dE = max(dE, abs(Es - E)); dp = max(dp, abs(pz - pmag))
        dq = max(dq, abs(sum(q(d) for d, *_ in out) - q(parent)))
    D.CHANNELS = saved
    ctau_meas = np.mean(lengths) / bg
    rel = ctau_meas / D.CTAU[a] - 1
    err = 1 / math.sqrt(len(lengths))
    tot = sum(chans.values())
    br_line = []
    for br, dau in saved[a]:
        dd = tuple(sorted(D.conj(x) for x in dau)) if parent < 0 else tuple(sorted(dau))
        f = chans[dd] / tot
        br_line.append("%.4f/%.4f" % (f, br))
        if abs(f - br) > 5 * math.sqrt(br * (1 - br) / tot) + 1e-9:
            ok = False
    good = abs(rel) < 5 * err and dE < 1e-9 and dp < 1e-9 and dq == 0
    ok &= good
    print("%6d  ctau rel.dev %+.4f (5sig %.4f)  maxdE %.1e maxdp %.1e dq %d  BR meas/in %s  %s"
          % (parent, rel, 5 * err, dE, dp, dq, " ".join(br_line), "OK" if good else "FAIL"))

# 3: full chains (Omega -> Xi pi -> Lambda pi pi -> p pi pi pi): conservation only
for parent in [3334, -3334, 3312, 3212, 311, -311]:
    m = D.MASS[abs(parent)]
    E = math.sqrt(1.0 + m * m)
    worst = 0.0
    for _ in range(20000):
        out = []
        D.decay(rng, parent, (E, 0.6, 0.0, 0.8), (1.0, 2.0, 3.0, 4.0), None, out, Counter())
        if not out:                                 # K0 -> K0L, stable
            continue
        s = [sum(o[1][k] for o in out) for k in range(4)]
        worst = max(worst, abs(s[0] - E), abs(s[1] - 0.6), abs(s[3] - 0.8))
        if sum(q(d) for d, *_ in out) != (0 if abs(parent) == 311 else q(parent)):
            ok = False
            print("charge violation", parent, out)
            break
    good = worst < 1e-9
    ok &= good
    print("chain %6d: max |sum p4 - p4_parent| = %.1e  %s" % (parent, worst, "OK" if good else "FAIL"))

# 4: DCA geometry
d0 = D.dca_cm((0, 0, 0, 0), (1, 0.3, 0.1, 0.2))
d1 = D.dca_cm((0, 1e13, 0, 0), (1, 0.5, 0, 0))           # radial
d2 = D.dca_cm((0, 1e13, 0, 0), (1, 0, 0.5, 0))           # tangential, 1 cm away
good = d0 == 0 and abs(d1) < 1e-12 and abs(d2 - 1.0) < 1e-12
ok &= good
print("DCA origin %.2g radial %.2g tangential %.6f cm  %s" % (d0, d1, d2, "OK" if good else "FAIL"))
print("ALL OK" if ok else "SOME TESTS FAILED")
sys.exit(0 if ok else 1)
