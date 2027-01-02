"""scm2cpp_tfs against the same answers written out with numpy.

    python3 python/scm2cpp-tfs/check-tfs.py

Run where the package is installed.  numpy is all it needs; pandas is
compared with where it is there.  Each line names an answer and how far
it is from the one written out, in the unit of its rounding: exits 1
when one is too far.  The series are returns, a price, and returns with a
value of 1e8 in front of all windows or among them, since an answer that is
a difference of much larger numbers has no digits there.
"""
import sys

import numpy as np

import scm2cpp_tfs as m

bad = []


def check(name, off, limit):
    off = float(off)
    print(f"  {name:58} {off:.1e}{'' if off <= limit else '   FAIL'}")
    if not off <= limit:
        bad.append(name)


def refused(name, f):
    try:
        f()
    except ValueError:
        return
    print(f"  {name}: taken   FAIL")
    bad.append(name)


def design(series, wmax, nobs):
    """The matrix that the package never forms, and that of the absolute values."""
    t = wmax + np.arange(nobs)
    back = np.stack([np.asarray(series, np.longdouble)[t - u] for u in range(wmax)], axis=1)
    length = np.arange(1, wmax + 1)
    return np.cumsum(back, axis=1) / length, np.cumsum(np.abs(back), axis=1) / length


def worst(got, exact, size):
    """The largest error in units of what the absolute values add up to."""
    got = np.asarray(got, np.longdouble)
    return np.max(np.abs(got - exact) / np.where(size > 0, size, 1))


def lasso_gap(G, c, b, n, l1, l2=0.0):
    """How far B is from the optimum of ||y - X b||^2 / 2n + l1 |b| + l2 b^2 / 2."""
    r = (c - G @ b) / n - l2 * b
    return max(np.max(np.abs(r)) - l1, np.max(np.abs(r - l1 * np.sign(b))[b != 0], initial=0.0)) / l1


def series_of(rng, n):
    noise = rng.standard_normal(n)
    yield "returns", 0.01 * noise
    yield "a price", 100.0 + np.cumsum(0.3 * noise)
    for name, at in (("1e8 in front", 0), ("1e8 among them", n // 2)):
        x = 0.01 * noise
        x[at] = 1e8
        yield name, x


def moments(rng):
    for wmax, nobs in ((30, 400), (40, 15), (1, 50), (25, 1)):
        for name, x in series_of(rng, wmax + nobs):
            X, A = design(x, wmax, nobs)
            y, beta = rng.standard_normal(nobs), rng.standard_normal(wmax)
            t = m.TemporalLasso(x, wmax, nobs)
            t.lambda_max(y)
            off = max(worst(t.g.reshape(wmax, wmax), X.T @ X, A.T @ A),
                      worst(t.c0, X.T @ y, A.T @ np.abs(y)),
                      worst(t.predict(beta), X @ beta, A @ np.abs(beta)))
            check(f"X'X, X'y and X b, {nobs} rows, {wmax} windows, {name}", off, 1e-14)


def fits(rng):
    wmax, nobs = 40, 600
    x = rng.standard_normal(wmax + nobs)
    X = np.asarray(design(x, wmax, nobs)[0], float)
    G = X.T @ X
    y = 2.0 * X[:, 4] - 1.5 * X[:, 19] + 0.3 * rng.standard_normal(nobs)
    t = m.TemporalLasso(x, wmax, nobs)
    for l1 in (1.0, 0.5):
        lams = t.lambda_grid(y, num=20, l1_ratio=l1)
        path = t.fit_path(y, lams, tol=1e-12, l1_ratio=l1)
        check(f"fit_path, l1_ratio {l1}: the conditions of the optimum",
              max(lasso_gap(G, X.T @ y, b, nobs, l1 * a, (1 - l1) * a)
                  for a, b in zip(lams, path)), 1e-8)
        for cpu in (True, False):
            check(f"fit_path_batch, l1_ratio {l1}, {'CPU' if cpu else 'as it chooses'}",
                  np.max(np.abs(t.fit_path_batch(y, lams, tol=1e-12, l1_ratio=l1,
                                                 force_cpu=cpu) - path)), 1e-8)
    b = m.TemporalRidge(x, wmax, nobs).fit(y, 3.0)
    check("TemporalRidge: (X'X + 3 I) b = X'y",
          np.max(np.abs(G @ b + 3.0 * b - X.T @ y)) / np.max(np.abs(X.T @ y)), 1e-12)

    signs = np.sign(y)
    t.fit(signs, lams[10])
    signs[:] = signs[::-1].copy()       # the same array, and the same sum
    check("a target whose values were changed in place",
          np.max(np.abs(t.fit(signs, lams[10]) - m.TemporalLasso(x, wmax, nobs).fit(signs, lams[10]))), 0.0)

    y01 = (rng.random(nobs) < 1 / (1 + np.exp(-X @ b))).astype(float)
    t = m.TemporalLogistic(x, wmax, nobs)
    lam = 0.1 * t.lambda_max(y01)
    b = t.fit(y01, lam, tol=1e-12, max_rounds=5000)
    r = X.T @ (y01 - 1 / (1 + np.exp(-X @ b))) / nobs
    check("TemporalLogistic: the conditions of the optimum",
          max(np.max(np.abs(r)) - lam, np.max(np.abs(r - lam * np.sign(b))[b != 0])) / lam, 1e-8)

    t = m.TemporalGroupLasso(x, wmax, nobs, bands=5)
    lam = 0.1 * t.lambda_max(y)
    b = t.fit(y, lam, tol=1e-13)
    r = (X.T @ y - G @ b).reshape(-1, 5) / nobs
    b = b.reshape(-1, 5)
    size, w = np.linalg.norm(b, axis=1), np.sqrt(5.0)
    kept = size > 0
    check("TemporalGroupLasso: the conditions of the optimum",
          max(np.max(np.linalg.norm(r, axis=1)) - lam * w,
              np.max(np.abs(r[kept] - lam * w * b[kept] / size[kept, None]))) / (lam * w), 1e-7)

    z = np.convolve(rng.standard_normal(3000), [1.0, 0.6, -0.3, 0.1])
    ar = m.TemporalAR(z, 12)
    v = z - z.mean()
    r = np.array([v[:v.size - k] @ v[k:] for k in range(13)])
    exact = np.linalg.solve(r[np.abs(np.subtract.outer(np.arange(7), np.arange(7)))], r[1:8])
    check("TemporalAR, order 7: the Yule-Walker equations", np.max(np.abs(ar.fit(order=7) - exact)), 1e-12)

    t = m.TemporalLasso(x, wmax, nobs)
    _, freq = t.bootstrap_windows(y, 0.02 * t.lambda_max(y), n_boot=50, seed=0)
    check("bootstrap_windows: 5 and 20, the windows of the target, missing", 2.0 - freq[4] - freq[19], 0.0)


def windows_of(x, w):
    return np.lib.stride_tricks.sliding_window_view(x, w)


def rolling(rng):
    off = {"sum": 0.0, "mean": 0.0, "std": 0.0, "min": 0.0, "max": 0.0}

    def compare(x, w):
        v = windows_of(np.asarray(x, np.longdouble), w)
        size = np.abs(v).sum(axis=1)
        centre = v.mean(axis=1, keepdims=True)
        exact = {"sum": v.sum(axis=1), "mean": v.mean(axis=1), "min": v.min(axis=1), "max": v.max(axis=1),
                 "std": np.sqrt(((v - centre) ** 2).sum(axis=1) / max(w - 1, 1))}
        unit = {"sum": size, "mean": size / w, "min": 0 * size, "max": 0 * size,
                "std": v.max(axis=1) - v.min(axis=1)}
        for name, e in exact.items():
            got = getattr(m, "rolling_" + name)(x, w)
            first, got = got[:w - 1], got[w - 1:]
            if name == "std" and w == 1:
                e = np.full(e.shape, np.nan)
            same = np.isnan(got) == np.isnan(e)
            if not (np.isnan(first).all() and same.all()):
                off[name] = np.inf
                continue
            there = ~np.isnan(e)
            if there.any():
                off[name] = max(off[name], worst(got[there], e[there], unit[name][there]))

    for n in range(1, 30):
        for missing in (False, True):
            x = np.round(rng.standard_normal(n), 2)
            if missing:
                x[rng.integers(0, n, 1 + n // 12)] = np.nan
            for w in range(1, n + 1):
                compare(x, w)
    for _, x in series_of(rng, 3000):
        for w in (2, 3, 20, 250):
            compare(x, w)
    calm = np.concatenate([1e5 * (1 + rng.random(3000)), 7.0 + 1e-6 * rng.standard_normal(200), np.full(50, 7.0)])
    for w in (5, 40):
        compare(calm, w)
    for name, d in off.items():
        check(f"rolling_{name}, missing values and calm stretches too", d, 0.0 if name in ("min", "max") else 1e-12)
    try:
        import pandas as pd
    except ImportError:
        return
    x = rng.standard_normal(500)
    x[rng.integers(0, 500, 8)] = np.nan
    for name in off:
        ours = getattr(m, "rolling_" + name)(x, range(1, 60))
        theirs = np.stack([getattr(pd.Series(x).rolling(w), name)() for w in range(1, 60)])
        there = ~np.isnan(theirs)
        check(f"rolling_{name} and pandas", np.inf if (np.isnan(ours) == there).any()
              else np.max(np.abs(ours - theirs)[there]), 0.0 if name in ("min", "max") else 1e-12)


def arguments():
    x = np.ones(20)
    for name, f in (("no rows", lambda: m.TemporalLasso(x, 5, 0)), ("no windows", lambda: m.TemporalLasso(x, 0, 5)),
                    ("a series that is too short", lambda: m.TemporalLasso(x, 10, 11)),
                    ("a target of another length", lambda: m.TemporalLasso(x, 5, 10).fit(x, 0.1)),
                    ("a window of 0", lambda: m.rolling_sum(x, 0)), ("a window of 21", lambda: m.rolling_min(x, 21))):
        refused(name, f)


if __name__ == "__main__":
    print("scm2cpp_tfs", m.__version__, "-- device:", m.cuda_available())
    rng = np.random.default_rng(0)
    for part in (moments, fits, rolling):
        part(rng)
    arguments()
    print("FAIL: " + ", ".join(bad) if bad else "every answer as written out")
    sys.exit(bool(bad))
