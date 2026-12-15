#!/usr/bin/env python3
"""
s_factor calibration from mode 2->3 runs (no mode 4).

Fits the local exponent n in  dN_ch/dη_thermal ∝ s_factor^n  using 1+ measured
points, and suggests the next s_factor to try to reach the experimental target
(or a reference one, e.g. UrQMD for NICA where there is no data yet).

n=3/4 is only exact for an ideal/conformal EOS without viscosity; with a single
point that value is assumed. With 2+ points it is fitted empirically (log-log
regression), which is recommended for viscous hotQCD/2DTExS.

Usage:
    python3 s_factor_calibrate.py --target-exp 680 --decay-factor 1.993 \
        --points 0.045:171.5 0.176:298.4

    # a single point (uses n=3/4 by default):
    python3 s_factor_calibrate.py --target-exp 341.7 --decay-factor 1 \
        --points 0.176:298.4
"""
import argparse
import numpy as np


def suggest_next_s_factor(target_th, points):
    """
    points: list of tuples (s_factor, dNdeta_thermal), 1 or more.
    target_th: thermal target (already divided by the decay factor).

    Returns (suggested_s_factor, n_used, note).
    """
    s_vals = np.array([p[0] for p in points], dtype=float)
    a_vals = np.array([p[1] for p in points], dtype=float)

    if len(points) == 1:
        n = 0.75
        s0, a0 = points[0]
        s_next = s0 * (target_th / a0) ** (1 / n)
        return s_next, n, "n assumed = 3/4 (ideal/conformal EOS; only one point available)"

    ln_s = np.log(s_vals)
    ln_a = np.log(a_vals)
    n, _ = np.polyfit(ln_s, ln_a, 1)  # ln(a) = n*ln(s) + ln(c)

    # extrapolate from the measured point closest to the target (most reliable locally)
    idx = np.argmin(np.abs(a_vals - target_th))
    s0, a0 = s_vals[idx], a_vals[idx]
    s_next = s0 * (target_th / a0) ** (1 / n)
    return s_next, n, f"n fitted empirically from {len(points)} points (log-log regression)"


def main():
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--target-exp', type=float, required=True,
                     help='experimental or reference dN_ch/dη (e.g. PHENIX, STAR, or your own UrQMD) '
                          'for that energy/system/centrality')
    ap.add_argument('--decay-factor', type=float, default=2.0,
                     help='dN_ch/dη post-decay / thermal. Default 2.0 (measured for '
                          'hotQCD/2DTExS with eps_freeze=0.18). Use 1.0 if --target-exp is already thermal.')
    ap.add_argument('--points', nargs='+', required=True,
                     help='measured s_factor:dNdeta_thermal pairs (mode 2->3), e.g. 0.045:171.5 0.176:298.4')
    args = ap.parse_args()

    points = []
    for p in args.points:
        s_str, a_str = p.split(':')
        points.append((float(s_str), float(a_str)))

    target_th = args.target_exp / args.decay_factor
    s_next, n, note = suggest_next_s_factor(target_th, points)

    print(f"Experimental/reference target dN_ch/dη:  {args.target_exp:.2f}")
    print(f"Decay factor used:                        {args.decay_factor:.3f}")
    print(f"Thermal target (mode 2->3):               {target_th:.2f}")
    print()
    for s, a in points:
        print(f"  s_factor={s:<8.4f} -> thermal dN_ch/dη={a:.2f}")
    print()
    print(f"Fitted exponent n:                         {n:.4f}   ({note})")
    print(f"Suggested s_factor for the next test:      {s_next:.4f}")


if __name__ == '__main__':
    main()
