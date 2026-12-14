#!/usr/bin/env python3
"""Post-UrQMD decayer: decays what UrQMD leaves stable (eta, K0S, hyperons) and
writes the final pions with their true decay vertex, plus a DCA-cut copy.

Why after UrQMD and not inside it (see hic-chain skill, rule 11, and
status_report_c3 sec. on lambda): UrQMD gives these species zero width
(blockres.f widmes, also in 4.0) and has no K0S/K0L mixing.  Their lifetimes
(eta c*tau ~1.5e5 fm, Sigma0 ~2.2e4 fm, weak decays ~cm) are far longer than the
fireball, so their daughters never rescatter: decaying them on the final state
is exact, and it does not touch UrQMD's transport tables.

Input : native UrQMD f19 (headerless; per event "evt npart b dummy", then rows
        "idx pdg px py pz E m x y z t"; GeV and fm).
Output: OSCAR1997A f19s readable by be/ (readers.read_oscar1997a) and
        filter_f19.py, keeping only --pdg (default 211):
          <out>.f19       all pions (UrQMD final + post-decay daughters), no DCA cut
          <out>_dca.f19   same, keeping DCA < --dca-max cm (STAR-like primary-track cut)
          <out>.tags      per row of <out>.f19: evt pidx origin root_pdg mother_pdg dca_cm
                          origin 0 = UrQMD final state, 1 = post-UrQMD decay daughter
          <out>.stats     counters (decays per species, pions per origin, DCA survival)
The input is only read.

Decay vertex: proper time ~ Exp(c*tau); vertex = x + (p/m) c*tau_s, t + (E/m) c*tau_s,
starting from the f19 freeze-out point (for never-rescattered particles osc2u has
back-propagated that point along the trajectory by <~10 fm: irrelevant vs c*tau).
DCA: straight-line extrapolation of the pion track to the primary vertex (origin);
no magnetic-field curvature (STAR 130 GeV: 0.25 T) -- approximation, documented.
Kinematics: 2-body isotropic, 3-body by phase space (no Dalitz matrix element).
Masses: UrQMD's own values for daughters (pi 0.138, N 0.938, Lambda 1.116, ...),
consistent with the rest of the sample.  BRs / c*tau: PDG 2024; channels below
~1% dropped and the rest renormalised (eta: e+e-gamma etc. 0.9%).

usage: decay_post_urqmd.py IN_native.f19 OUT_prefix [--pdg 211] [--seed N]
                           [--dca-max 3.0] [--max-events N]
"""
import argparse
import math
import sys
from collections import Counter

import numpy as np

FM_PER_CM = 1.0e13

# UrQMD masses (GeV) -- read off the f19 m column of the 130 GeV hrg1 sample
MASS = {22: 0.0, 111: 0.138, 211: 0.138, 221: 0.547, 310: 0.494, 130: 0.494,
        311: 0.494, 321: 0.494, 2112: 0.938, 2212: 0.938, 3122: 1.116,
        3112: 1.192, 3212: 1.192, 3222: 1.192, 3312: 1.315, 3322: 1.315,
        3334: 1.672}

# c*tau in fm
CTAU = {221: 1.506e5,                       # Gamma = 1.31 keV
        3212: 2.22e4,                       # Sigma0 -> Lambda gamma (EM)
        310: 2.6844 * FM_PER_CM, 3122: 7.89 * FM_PER_CM, 3222: 2.404 * FM_PER_CM,
        3112: 4.434 * FM_PER_CM, 3322: 8.71 * FM_PER_CM, 3312: 4.91 * FM_PER_CM,
        3334: 2.461 * FM_PER_CM}

# particle (positive code) -> [(BR, [daughters])]; antiparticles via conj()
CHANNELS = {
    221: [(0.3936, [22, 22]), (0.3257, [111, 111, 111]),
          (0.2292, [211, -211, 111]), (0.0422, [211, -211, 22])],
    310: [(0.6920, [211, -211]), (0.3069, [111, 111])],
    3122: [(0.641, [2212, -211]), (0.358, [2112, 111])],
    3222: [(0.5157, [2212, 111]), (0.4831, [2112, 211])],
    3112: [(0.99848, [2112, -211])],
    3212: [(1.0, [3122, 22])],
    3322: [(0.99524, [3122, 111])],
    3312: [(0.99887, [3122, -211])],
    3334: [(0.678, [3122, -321]), (0.236, [3322, -211]), (0.086, [3312, 111])],
}
SELF_CONJ = {22, 111, 130, 310, 221}
for k, ch in CHANNELS.items():                       # renormalise BRs
    s = sum(b for b, _ in ch)
    CHANNELS[k] = [(b / s, d) for b, d in ch]


def conj(p):
    return p if p in SELF_CONJ else -p


def pcm(M, m1, m2):
    a = (M * M - (m1 + m2) ** 2) * (M * M - (m1 - m2) ** 2)
    return math.sqrt(a) / (2.0 * M) if a > 0 else 0.0


def boost(p4, b):
    """Boost 4-vector p4=(E,px,py,pz) by velocity b (3-vector)."""
    b2 = b[0] * b[0] + b[1] * b[1] + b[2] * b[2]
    if b2 <= 0.0:
        return p4
    g = 1.0 / math.sqrt(1.0 - b2)
    bp = b[0] * p4[1] + b[1] * p4[2] + b[2] * p4[3]
    f = (g - 1.0) * bp / b2 + g * p4[0]
    return (g * (p4[0] + bp), p4[1] + f * b[0], p4[2] + f * b[1], p4[3] + f * b[2])


def iso(rng, p):
    c = 2.0 * rng.random() - 1.0
    s = math.sqrt(max(0.0, 1.0 - c * c))
    ph = 2.0 * math.pi * rng.random()
    return (p * s * math.cos(ph), p * s * math.sin(ph), p * c)


def two_body(rng, M, m1, m2):
    q = pcm(M, m1, m2)
    x, y, z = iso(rng, q)
    return [(math.sqrt(q * q + m1 * m1), x, y, z), (math.sqrt(q * q + m2 * m2), -x, -y, -z)]


def three_body(rng, M, m1, m2, m3):
    lo, hi = m1 + m2, M - m3
    wmax = pcm(M, lo, m3) * pcm(hi, m1, m2)
    while True:
        m12 = lo + (hi - lo) * rng.random()
        if rng.random() * wmax <= pcm(M, m12, m3) * pcm(m12, m1, m2):
            break
    p12, p3 = two_body(rng, M, m12, m3)
    d1, d2 = two_body(rng, m12, m1, m2)
    b = (p12[1] / p12[0], p12[2] / p12[0], p12[3] / p12[0])
    return [boost(d1, b), boost(d2, b), p3]


def decay(rng, pdg, p4, x4, root, out, stats):
    """Recursively decay (pdg, p4=(E,px,py,pz), x4=(t,x,y,z)); append final
    (pdg, p4, x4, root_pdg, mother_pdg) of every stable product to out."""
    a = abs(pdg)
    if a == 311:                                   # K0 / K0bar -> K0S or K0L
        pdg = 310 if rng.random() < 0.5 else 130
        a = pdg
        stats["K0->K0S" if pdg == 310 else "K0->K0L"] += 1
        if pdg == 130:
            return
    if a not in CHANNELS:
        return
    E, px, py, pz = p4
    m = math.sqrt(max(E * E - px * px - py * py - pz * pz, 0.0))
    ch = CHANNELS[a]
    r = rng.random()
    acc = 0.0
    for br, dau in ch:
        acc += br
        if r <= acc:
            break
    if pdg < 0:
        dau = [conj(d) for d in dau]
    ms = [MASS[abs(d)] for d in dau]
    if m <= sum(ms):
        stats["skip_below_threshold_%d" % pdg] += 1
        return
    stats["decay_%d" % pdg] += 1
    s = rng.exponential(CTAU[a])                   # proper decay length, fm
    t, x, y, z = x4
    v4 = (t + E / m * s, x + px / m * s, y + py / m * s, z + pz / m * s)
    rest = two_body(rng, m, *ms) if len(ms) == 2 else three_body(rng, m, *ms)
    b = (px / E, py / E, pz / E)
    for d, q in zip(dau, rest):
        q = boost(q, b)
        root_pdg = root if root is not None else pdg
        if abs(d) in CHANNELS or abs(d) == 311:
            decay(rng, d, q, v4, root_pdg, out, stats)
        else:
            out.append((d, q, v4, root_pdg, pdg))


def dca_cm(x4, p4):
    """3D distance of closest approach of the straight track (x, p) to the origin."""
    _, x, y, z = x4
    _, px, py, pz = p4
    p2 = px * px + py * py + pz * pz
    if p2 <= 0:
        return math.sqrt(x * x + y * y + z * z) / FM_PER_CM
    rp = (x * px + y * py + z * pz) / p2
    dx, dy, dz = x - rp * px, y - rp * py, z - rp * pz
    return math.sqrt(dx * dx + dy * dy + dz * dz) / FM_PER_CM


def fmt_row(i, pdg, p4, m, x4):
    E, px, py, pz = p4
    t, x, y, z = x4
    return "%10d  %10d  %s\n" % (i, pdg, "  ".join("%16.8E" % v for v in (px, py, pz, E, m, x, y, z, t)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inp")
    ap.add_argument("out")
    ap.add_argument("--pdg", type=int, default=211)
    ap.add_argument("--seed", type=int, default=12345)
    ap.add_argument("--dca-max", type=float, default=3.0)
    ap.add_argument("--max-events", type=int, default=None)
    a = ap.parse_args()
    rng = np.random.default_rng(a.seed)
    stats = Counter()
    hdr = "OSC1997A\nfinal_id_p_x\nUrQMD  3.4  pdg %d + post-UrQMD decays (decay_post_urqmd.py)%s\n"
    fa = open(a.out + ".f19", "w"); fa.write(hdr % (a.pdg, ""))
    fd = open(a.out + "_dca.f19", "w"); fd.write(hdr % (a.pdg, ", DCA<%g cm" % a.dca_max))
    ft = open(a.out + ".tags", "w")
    ft.write("# evt pidx origin root_pdg mother_pdg dca_cm  (row-for-row with %s.f19; origin 0=UrQMD final, 1=post-UrQMD decay)\n" % a.out)

    def flush(evt, b, rows):
        if evt is None:
            return
        keep_all, keep_dca = [], []
        for pdg, p4, x4, origin, root, mom in rows:
            d = dca_cm(x4, p4)
            keep_all.append((pdg, p4, x4, origin, root, mom, d))
            if d < a.dca_max:
                keep_dca.append((pdg, p4, x4))
            stats["pi_origin%d" % origin] += 1
            stats["pi_from_%d" % root] += 1 if origin else 0
            stats["pi_dca_pass_origin%d" % origin] += d < a.dca_max
        fa.write("%10d  %10d  %8.3f  %8.3f\n" % (evt, len(keep_all), 0.0, 0.0))
        for i, (pdg, p4, x4, origin, root, mom, d) in enumerate(keep_all):
            fa.write(fmt_row(i + 1, pdg, p4, MASS[abs(pdg)], x4))
            ft.write("%d %d %d %d %d %.6g\n" % (evt, i, origin, root, mom, d))
        fd.write("%10d  %10d  %8.3f  %8.3f\n" % (evt, len(keep_dca), 0.0, 0.0))
        for i, (pdg, p4, x4) in enumerate(keep_dca):
            fd.write(fmt_row(i + 1, pdg, p4, MASS[abs(pdg)], x4))
        stats["events"] += 1

    evt, b, rows, nev = None, None, [], 0
    with open(a.inp) as f:
        for line in f:
            c = line.split()
            if len(c) == 4:                                  # event header
                flush(evt, b, rows)
                nev += 1
                if a.max_events and nev > a.max_events:
                    evt = None
                    break
                evt, b, rows = nev, float(c[2]), []
                continue
            if len(c) < 11 or evt is None:
                continue
            pdg = int(c[1])
            px, py, pz, E = (float(v) for v in c[2:6])
            x, y, z, t = (float(v) for v in c[7:11])
            p4, x4 = (E, px, py, pz), (t, x, y, z)
            if pdg == a.pdg:
                rows.append((pdg, p4, x4, 0, 0, 0))
            elif abs(pdg) in CHANNELS or abs(pdg) == 311:
                prods = []
                decay(rng, pdg, p4, x4, None, prods, stats)
                for d, q, v4, root, mom in prods:
                    if d == a.pdg:
                        rows.append((d, q, v4, 1, root, mom))
        flush(evt, b, rows)
    fa.close(); fd.close(); ft.close()
    with open(a.out + ".stats", "w") as fs:
        for k in sorted(stats):
            fs.write("%s %d\n" % (k, stats[k]))
    n0, n1 = stats["pi_origin0"], stats["pi_origin1"]
    print("events %d  pdg %d: UrQMD %d  post-decay %d (+%.2f%%)  DCA<%g cm keeps %.2f%% of post-decay"
          % (stats["events"], a.pdg, n0, n1, 100.0 * n1 / max(n0, 1), a.dca_max,
             100.0 * stats["pi_dca_pass_origin1"] / max(n1, 1)))


if __name__ == "__main__":
    main()
