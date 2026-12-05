"""Pelt and Binseg against ruptures on the least-squares cost.

    python3 bench/changepoint-compare.py [--quick] [--threads N]

Needs ruptures (pip install ruptures).  The signals are piecewise
constant (levels drawn with scale 3, noise of scale 1 on top), their
change points drawn uniformly; the penalty is 3 d log n.

A segment's least-squares cost is the squared distance of its samples
from their mean.  ruptures' Pelt and Binseg take it from the samples
(numpy's var over the slice, one call a candidate); its KernelCPD with
the linear kernel is the same cost in C over running sums, with
min_size as given and jump fixed at 1.  Pelt and Binseg of
scm2cpp-learn are examples/kernel-only/changepoint.scm, each cost
written as sums over its segment, translated with -I y,r, which makes
each sum a difference of two entries of a running sum.

First table, the segmentation of least cost + pen a change point:
ruptures.Pelt and Pelt at min_size 2, jump 5; then KernelCPD and Pelt
at min_size 2, jump 1.  "same" compares the change points; where they
differ the two objectives (cost + pen a change point) follow, ruptures'
first: Pelt's is the optimum for every min_size and jump, while
ruptures drops a start as soon as it is beaten, which can lose it.
Second table, binary segmentation to the true number of change points:
ruptures.Binseg and Binseg at min_size 2, jump 5.

A time is the best of the repeats, fit and predict together.  ruptures'
Pelt is left out above --slow-limit samples (default 20000).
"""
import argparse
import os
import sys

ap = argparse.ArgumentParser()
ap.add_argument("--quick", action="store_true")
ap.add_argument("--threads", type=int, default=1)
ap.add_argument("--slow-limit", type=int, default=20000)
args = ap.parse_args()
for _v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = str(args.threads)
import time

import numpy as np
import ruptures as rpt

import scm2cpp_learn as m


def signal(n, d, k, seed):
    rng = np.random.default_rng(seed)
    cuts = np.sort(rng.choice(np.arange(10, n - 10, 10), size=k, replace=False))
    x = rng.standard_normal((n, d))
    for a, b in zip(np.r_[0, cuts], np.r_[cuts, n]):
        x[a:b] += rng.normal(scale=3.0, size=d)
    return x


def best(f, reps):
    out, ts = None, []
    for _ in range(reps):
        t0 = time.perf_counter()
        out = f()
        ts.append(time.perf_counter() - t0)
    return min(ts), out


def objective(x, bk, pen):
    tot, s = 0.0, 0
    for t in bk:
        tot += float(((x[s:t] - x[s:t].mean(axis=0)) ** 2).sum()) + pen
        s = t
    return tot


def same(x, a, b, pen):
    return "yes" if a == b else f"no ({objective(x, a, pen):.6g} / {objective(x, b, pen):.6g})"


# samples, values a sample, change points
cases = [(2000, 1, 10), (5000, 1, 25), (5000, 3, 25), (20000, 1, 100), (20000, 1, 5), (20000, 3, 100),
         (100000, 1, 500), (100000, 3, 500), (100000, 1, 5)]
if args.quick:
    cases = [(2000, 1, 10), (5000, 3, 25)]
print(f"scm2cpp_learn {m.__version__}, ruptures {rpt.__version__}, threads {args.threads}, "
      f"load {os.getloadavg()[0]:.1f}")
print()
print("| samples x values | change points | ruptures.Pelt | Pelt | ratio | same | KernelCPD | Pelt, jump 1 | ratio | same |")
print("|---|---|---|---|---|---|---|---|---|---|")
for n, d, k in cases:
    x = signal(n, d, k, 0)
    pen = 3.0 * d * np.log(n)
    t_p5, b_p5 = best(lambda: m.Pelt(min_size=2, jump=5).fit(x).predict(pen), 5)
    t_p1, b_p1 = best(lambda: m.Pelt(min_size=2, jump=1).fit(x).predict(pen), 5)
    t_k, b_k = best(lambda: rpt.KernelCPD(kernel="linear", min_size=2).fit(x).predict(pen=pen), 3)
    if n <= args.slow_limit:
        t_r, b_r = best(lambda: rpt.Pelt(model="l2", min_size=2, jump=5).fit(x).predict(pen), 1)
        left = f"{t_r:.3g} s | {t_p5:.3g} s | {t_r / t_p5:.0f}x | {same(x, b_r, b_p5, pen)}"
    else:
        left = f"- | {t_p5:.3g} s | - | -"
    print(f"| {n:,} x {d} | {k} | {left} | {t_k:.3g} s | {t_p1:.3g} s | {t_k / t_p1:.1f}x "
          f"| {same(x, b_k, b_p1, pen)} |")
    sys.stdout.flush()
print()
print("| samples x values | cuts | ruptures.Binseg | Binseg | ratio | same |")
print("|---|---|---|---|---|---|")
for n, d, k in cases:
    x = signal(n, d, k, 0)
    t_b, b_b = best(lambda: m.Binseg(min_size=2, jump=5).fit(x).predict(n_bkps=k), 5)
    t_r, b_r = best(lambda: rpt.Binseg(model="l2", min_size=2, jump=5).fit(x).predict(n_bkps=k), 1 if n > 20000 else 3)
    print(f"| {n:,} x {d} | {k} | {t_r:.3g} s | {t_b:.3g} s | {t_r / t_b:.0f}x | {'yes' if b_r == b_b else 'no'} |")
    sys.stdout.flush()
