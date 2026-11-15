"""LagRidge against scikit-learn's Ridge on the window matrix.

    python3 bench/lag-ridge-compare.py [--quick] [--threads N]

A linear forecaster of a series from its own past is a ridge
regression on windows: row i of the design is y[i:i+L], its target
y[i+L:i+L+H].  scikit-learn's Ridge takes those rows as a matrix
(numpy's sliding_window_view, copied when it is validated) and forms
X'X and X'Y from it, O(T L (L + H)).  LagRidge of scm2cpp-learn never
forms a window: every entry of X'X and X'Y is a sum of products
y[t] y[t+d] over a run of t, a difference of two entries of the
running sum of lag d (examples/kernel-only/lag-gram.scm under
--derive), O(T (2L + H)) a channel.

Printed for each case: the fit time of Ridge(alpha) on the windows
(the time to make them included), of the package's GramRidge on the
same windows, and of LagRidge on the series; and the largest
difference between LagRidge's and Ridge's forecasts over the last
windows of the series, relative to the largest value forecast.  The
series are synthetic (trend, two periods, autoregressive noise) at the
lengths of the hourly and the 15-minute ETT files.  One thread on both
sides unless --threads says otherwise (the kernel has one either way).
"""
import argparse
import os
import sys

ap = argparse.ArgumentParser()
ap.add_argument("--quick", action="store_true")
ap.add_argument("--threads", type=int, default=1)
args = ap.parse_args()
for _v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[_v] = str(args.threads)
import time

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view
from sklearn.linear_model import Ridge

import scm2cpp_learn as m


def series(T, C, seed):
    rng = np.random.default_rng(seed)
    t = np.arange(T)[:, None]
    e = rng.standard_normal((T, C))
    for i in range(1, T):
        e[i] += 0.9 * e[i - 1]
    return (20.0 + 5.0 * np.arange(C) + 0.0002 * t + 3.0 * np.sin(2 * np.pi * t / 24.0 + np.arange(C))
            + 1.5 * np.sin(2 * np.pi * t / 168.0) + 0.5 * e)


def windows(Y, L, H):
    """The rows of every channel, one channel after another."""
    Z = sliding_window_view(Y, L + H, axis=0)            # (n, C, L + H)
    Z = Z.transpose(1, 0, 2).reshape(-1, L + H)
    return Z[:, :L], Z[:, L:]


def best(f, reps):
    out, ts = None, []
    for _ in range(reps):
        t0 = time.perf_counter()
        out = f()
        ts.append(time.perf_counter() - t0)
    return min(ts), out


cases = [(17420, 1, 96, 96), (17420, 1, 336, 96), (17420, 1, 720, 720), (17420, 7, 336, 96),
         (69680, 1, 96, 96), (69680, 1, 336, 96), (69680, 1, 720, 96), (69680, 1, 720, 720)]
if args.quick:
    cases = [(17420, 1, 96, 96), (17420, 7, 96, 24)]
alpha = 1.0
print(f"scm2cpp_learn {m.__version__}, threads {args.threads}, load {os.getloadavg()[0]:.1f}")
print("| series x channels | lags | horizons | windows | Ridge | GramRidge | LagRidge | ratio | difference |")
print("|---|---|---|---|---|---|---|---|---|")
for T, C, L, H in cases:
    Y = series(T, C, 0)
    series_in = Y[:, 0] if C == 1 else Y
    n = (T - L - H + 1) * C
    reps = 1 if n * (L + H) > 2e7 else 3

    def sk():
        X, Yt = windows(Y, L, H)
        return Ridge(alpha=alpha).fit(X, Yt)

    def gram():
        X, Yt = windows(Y, L, H)
        return m.GramRidge(alpha=alpha).fit(X, Yt)

    def lag():
        return m.LagRidge(L, H, alpha=alpha).fit(series_in)

    t_lag, est = best(lag, 3)
    t_sk, ref = best(sk, reps)
    t_gr, _ = best(gram, reps)
    Xn = sliding_window_view(Y[T - L - 199:], L, axis=0).transpose(0, 2, 1)     # (200, L, C)
    got = est.predict(Xn)
    want = np.stack([ref.predict(Xn[:, :, c]) for c in range(C)], axis=2)
    diff = np.abs(got - want).max() / np.abs(want).max()
    print(f"| {T:,} x {C} | {L} | {H} | {n:,} | {t_sk:.3g} s | {t_gr:.3g} s | {t_lag:.3g} s "
          f"| {t_sk / t_lag:.0f}x | {diff:.0e} |")
    sys.stdout.flush()
