"""Series: a design of lags without forming it (LagRidge), and change
points (Pelt, Binseg).
"""
import numpy as np

from ._backends import _changepoint_kernels, _lagops_kernels
from ._compat import BaseEstimator, check_is_fitted
from ._numerics import _ridge_solve


def lag_moments(a, wj, wk, b=None, n=None):
    """The moments of two lag designs, without forming either.

    With n windows a[j:j+n] (j < wj) and b[k:k+n] (k < wk):

        G[j, k] = sum_i a[j+i] b[k+i]      sa[j] = sum_i a[j+i]
                                           sb[k] = sum_i b[k+i]

    Returns (G, sa, sb), shapes (wj, wk), (wj,), (wk,).  b defaults to
    a; n defaults to the most that fits, min(len(a) - wj, len(b) - wk)
    + 1.  With b = a, wj = L and wk = L + H, the windows are the rows
    z_i = a[i:i+L+H] of a forecasting design, G[:, :L] is X'X of its L
    lags and G[:, L:] is X'Y for all H horizons.

    The kernel is ``examples/kernel-only/lag-gram.scm``, the three sums
    written as they stand above; ``--derive`` turns them into running
    sums, for G of each lag, O((n + wj)(wj + wk)) for the
    n wj wk of the definition and no window matrix.  A sum is made of
    the elements of its own window and no others, so one value far
    away spoils only the sums that it is in.  Take a large common level
    off the series first if the moments are to be centred: little is
    left of them then.  When the tables would cost more than the loops
    (few windows), the loops run.
    """
    a = np.ascontiguousarray(a, dtype=np.float64)
    b = a if b is None else np.ascontiguousarray(b, dtype=np.float64)
    if a.ndim != 1 or b.ndim != 1:
        raise ValueError("lag_moments: a and b are one-dimensional series")
    wj, wk = int(wj), int(wk)
    if wj < 1 or wk < 1:
        raise ValueError("lag_moments: wj and wk are at least 1")
    most = min(a.size - wj, b.size - wk) + 1
    n = most if n is None else int(n)
    if n < 1 or n > most:
        raise ValueError(f"lag_moments: n = {n} windows do not fit "
                         f"(series of {a.size} and {b.size}, wj = {wj}, wk = {wk})")
    if not (np.isfinite(a).all() and (b is a or np.isfinite(b).all())):
        raise ValueError("lag_moments: the series contain NaN or infinity")
    G, sa, sb = np.zeros((wj, wk)), np.zeros(wj), np.zeros(wk)
    _lagops_kernels().lag_gram(a[:n + wj - 1], b[:n + wk - 1], G, sa, sb, n, wj, wk)
    return G, sa, sb


class LagRidge(BaseEstimator):
    """Ridge regression of the next ``horizon`` values of a series on its
    last ``n_lags``, every horizon at once, from the lag moments
    (``lag_moments``): the windows are never formed.

    The windows of a series y of length T are z_i = y[i:i+L+H], i <
    T - L - H + 1, with x_i the first L values and the target the last
    H.  The fit minimises ||Y - X B - b0||^2 + alpha ||B||^2 as
    scikit-learn's ``Ridge`` does on those rows, so it agrees with
    ``Ridge(alpha).fit(X, Y)`` on ``sliding_window_view``; what differs
    is the cost, O(T (2L + H)) a channel for the moments against the
    O(T L (L + H)) of X'X and X'Y, and no T x L array.

    series is (T,) or (T, C).  channels="pooled" fits one model to the
    windows of all C channels (each channel a series of its own; no
    channel is regressed on another), "separate" one model a channel.
    center takes a level off each window before the regression and
    puts it back on the forecast: "last" the window's newest value,
    "mean" the mean of its L values, None nothing.  Both are linear in
    the window, so they act on the moments and the fitted model is
    still x -> x @ coef_.T + intercept_ on the window as it is.  With
    center="last" the newest lag is a column of zeros, and of the
    "mean" columns one depends on the rest: alpha = 0 then takes the
    least-squares solution of least norm.

    Attributes after fit: coef_ (H, L), or (C, H, L) for "separate" on a
    (T, C) series, lag j of a window against horizon h; intercept_ (H,)
    or (C, H); n_windows_ (a channel), n_channels_.
    """

    def __init__(self, n_lags, horizon=1, *, alpha=1.0, fit_intercept=True,
                 channels="pooled", center=None):
        self.n_lags, self.horizon, self.alpha = n_lags, horizon, alpha
        self.fit_intercept, self.channels, self.center = fit_intercept, channels, center

    def fit(self, series, y=None):
        L, H = int(self.n_lags), int(self.horizon)
        alpha = float(self.alpha)
        if L < 1 or H < 1:
            raise ValueError("LagRidge: n_lags and horizon are at least 1")
        if not alpha >= 0.0:
            raise ValueError("LagRidge: alpha is not negative")
        if self.channels not in ("pooled", "separate"):
            raise ValueError("LagRidge: channels is 'pooled' or 'separate'")
        if self.center not in (None, "last", "mean"):
            raise ValueError("LagRidge: center is None, 'last' or 'mean'")
        Y = np.asarray(series, dtype=np.float64)
        one = Y.ndim == 1
        if one:
            Y = Y[:, None]
        if Y.ndim != 2:
            raise ValueError("LagRidge: series is (T,) or (T, channels)")
        T, C = Y.shape
        W = L + H
        n = T - W + 1
        if n < 1:
            raise ValueError(f"LagRidge: a series of {T} holds no window of "
                             f"{L} lags and {H} horizons")
        if not np.isfinite(Y).all():
            raise ValueError("LagRidge: the series contain NaN or infinity")
        pooled = self.channels == "pooled" or one
        # A common level comes off first, so that the centred moments are
        # not small differences of large sums; the model is the same one
        # (the level goes back into the intercept), which takes the
        # intercept or a window's own level to be there.  It is the median:
        # one value far away moves a mean, and all others with it.
        if self.fit_intercept or self.center is not None:
            mu = np.full(C, np.median(Y)) if pooled else np.median(Y, axis=0)
        else:
            mu = np.zeros(C)
        per = []
        for c in range(C):
            a = Y[:, c] - mu[c]
            G, _, s = lag_moments(a[:T - H], L, W, b=a, n=n)
            per.append((G, s))
        if pooled:
            fits = [self._solve(sum(g for g, _ in per), sum(s for _, s in per),
                                n * C, mu[0], alpha)]
        else:
            fits = [self._solve(g, s, n, mu[c], alpha) for c, (g, s) in enumerate(per)]
        if pooled:
            self.coef_, self.intercept_ = fits[0]
        else:
            self.coef_ = np.stack([f[0] for f in fits])
            self.intercept_ = np.stack([f[1] for f in fits])
        self.n_windows_, self.n_channels_ = n, C
        self._one, self._tail = one, Y[T - L:].copy()
        return self

    def _solve(self, G, s, m, mu, alpha):
        L, H = int(self.n_lags), int(self.horizon)
        e = None
        if self.center is not None:
            # z -> z - (e'z) 1 on a whole window: G -> M G T' with T = I -
            # 1 e' and M its block over the lags, s -> T s
            e = np.zeros(L + H)
            if self.center == "last":
                e[L - 1] = 1.0
            else:
                e[:L] = 1.0 / L
            G = G - (G @ e)[:, None]
            G = G - (e[:L] @ G)[None, :]
            s = s - e @ s
        A, B = np.array(G[:, :L]), np.array(G[:, L:])
        if self.fit_intercept:
            A -= np.outer(s[:L], s[:L]) / m
            B -= np.outer(s[:L], s[L:]) / m
        coef = _ridge_solve(A, B, alpha)
        if coef is None:
            A.flat[::L + 1] += alpha
            coef = np.linalg.lstsq(A, B, rcond=None)[0]
        b0 = (s[L:] - s[:L] @ coef) / m if self.fit_intercept else np.zeros(H)
        if e is not None:
            # back on the window as it is: the level e'x at every horizon
            coef = coef + np.outer(e[:L], 1.0 - coef.sum(axis=0))
        return coef.T.copy(), b0 + mu * (1.0 - coef.sum(axis=0))

    def predict(self, X):
        """Forecasts from windows of n_lags values, oldest first: X (m, L)
        gives (m, H); X (m, L, C) gives (m, H, C), each channel by the
        pooled model or by its own."""
        check_is_fitted(self, "coef_")
        X = np.asarray(X, dtype=np.float64)
        L = int(self.n_lags)
        if X.ndim not in (2, 3) or X.shape[1] != L:
            raise ValueError(f"LagRidge: X is (m, {L}) or (m, {L}, channels)")
        if self.coef_.ndim == 2:
            if X.ndim == 2:
                return X @ self.coef_.T + self.intercept_
            return np.einsum("mlc,hl->mhc", X, self.coef_) + self.intercept_[None, :, None]
        if X.ndim == 2:
            X = X[:, :, None]
        if X.shape[2] != self.n_channels_:
            raise ValueError(f"LagRidge: fitted on {self.n_channels_} channels, "
                             f"X has {X.shape[2]}")
        return np.einsum("mlc,chl->mhc", X, self.coef_) + self.intercept_.T[None]

    def forecast(self, series=None):
        """The horizon values after the end of series ((T,) or (T, C), T
        at least n_lags); after the end of the fitted series when None.
        (H,) for a one-dimensional series, (H, C) otherwise."""
        check_is_fitted(self, "coef_")
        L = int(self.n_lags)
        if series is None:
            tail, one = self._tail, self._one
        else:
            tail = np.asarray(series, dtype=np.float64)
            one = tail.ndim == 1
            if one:
                tail = tail[:, None]
            if tail.ndim != 2 or tail.shape[0] < L:
                raise ValueError(f"LagRidge: series is (T,) or (T, channels), T at least {L}")
            tail = tail[tail.shape[0] - L:]
        out = self.predict(tail[None])[0]
        return out[:, 0] if one else out


class _ChangePoint(BaseEstimator):
    """What Pelt and Binseg share: the parameters and the signal."""

    def __init__(self, model="l2", min_size=2, jump=5):
        self.model, self.min_size, self.jump = model, min_size, jump

    def fit(self, signal, y=None):
        """signal is (n,) or (n, d): n samples in order, d values each."""
        name = type(self).__name__
        if self.model != "l2":
            raise ValueError(f"{name}: the cost is 'l2' (least squares); "
                             f"{self.model!r} is not there")
        if int(self.min_size) < 1 or int(self.jump) < 1:
            raise ValueError(f"{name}: min_size and jump are at least 1")
        x = np.asarray(signal, dtype=np.float64)
        if x.ndim == 1:
            x = x[:, None]
        if x.ndim != 2 or x.shape[0] < 1 or x.shape[1] < 1:
            raise ValueError(f"{name}: signal is (n,) or (n, d)")
        if x.shape[0] >= 2 ** 31 - 1:
            raise ValueError(f"{name}: at most 2^31 - 2 samples")
        if not np.isfinite(x).all():
            raise ValueError(f"{name}: the signal contains NaN or infinity")
        n, d = x.shape
        # The cost does not see a level, and the tables are running sums:
        # each column's mean comes off, so that a segment's sum is not a
        # small difference of two large entries.
        self._x = np.ascontiguousarray((x - x.mean(axis=0)).T).ravel()
        self.n_samples_, self.n_features_in_ = n, d
        return self

    def _admits(self, n_bkps):
        # scikit-learn's check has no say here; this is the one ruptures
        # makes before it segments
        n, ms, jp = self.n_samples_, int(self.min_size), int(self.jump)
        if n_bkps > n // jp or n_bkps * (-(-ms // jp)) * jp + ms > n:
            raise ValueError(
                f"{type(self).__name__}: {n} samples do not hold {n_bkps} "
                f"change points with min_size={ms} and jump={jp}")


class Pelt(_ChangePoint):
    """The change points that minimise the least-squares cost of the
    segments plus ``pen`` a change point, exactly (PELT: Killick,
    Fearnhead and Eckley 2012), with the interface of ``ruptures.Pelt``::

        bkps = Pelt(model="l2", min_size=2, jump=5).fit(signal).predict(pen=10)

    A segment costs the squared distance of its samples from their mean
    (ruptures' ``"l2"``), holds at least ``min_size`` samples and ends
    at a multiple of ``jump`` (or at the end of the signal).  predict
    returns the ends of the segments in order, the last one n, as
    ruptures does.

    The kernel is ``examples/kernel-only/changepoint.scm``: the search
    with each cost written as the sums over its segment.  Translated
    with ``-I y,r`` the sums are differences of two entries of running
    sums formed once (fit to predict: O(n d) for the tables, then d + 1
    subtractions a cost), where a cost taken from the samples is as long
    as its segment.  A start is dropped only from the first end at which
    a cut there has become possible, so the result is the optimum for
    any min_size and jump; ruptures drops it at once, which can lose the
    optimum when a segment may end less than min_size after another.

    Attribute after predict: cost_ (the sum of the segments' costs).
    """

    def predict(self, pen):
        check_is_fitted(self, "n_samples_")
        pen = float(pen)
        if not np.isfinite(pen):
            raise ValueError("Pelt: pen is a finite number")
        self._admits(0)
        n, d = self.n_samples_, self.n_features_in_
        f, val = np.zeros(n + 1), np.zeros(n + 1)
        prev, cand, kill, out = (np.zeros(n + 1, dtype=np.int32) for _ in range(4))
        c = _changepoint_kernels().cp_pelt(self._x, f, prev, cand, kill, val, out, n, d, pen,
                                           int(self.min_size), int(self.jump))
        self.cost_ = float(f[n]) - pen * c
        return [int(e) for e in out[:c][::-1]]

    def fit_predict(self, signal, pen):
        return self.fit(signal).predict(pen)


class Binseg(_ChangePoint):
    """Binary segmentation under the least-squares cost, with the
    interface of ``ruptures.Binseg``::

        bkps = Binseg(model="l2", min_size=2, jump=5).fit(signal).predict(n_bkps=3)

    The signal starts as one segment; each round cuts the segment whose
    best cut lowers the cost most, at that cut.  A cut is a multiple of
    ``jump`` after its segment's start and leaves ``min_size`` samples
    on either side.  predict stops by the first of its arguments that is
    given: after ``n_bkps`` cuts, when the best cut lowers the cost by
    ``pen`` or less, or when the cost left is ``epsilon`` or less -- and
    in any case when no segment can be cut.  It returns the ends of the
    segments in order, the last one n; the cuts are the ones ruptures
    makes (the same choice among equal ones).

    The kernel is ``examples/kernel-only/changepoint.scm``; with the
    sums read off running sums a candidate cut is 3 d subtractions, so a
    round is as long as the two new segments have candidates, not as
    long as their samples times their candidates.

    Attributes after predict: cuts_ (the cuts in the order made),
    gains_ (what each lowered the cost by).
    """

    def predict(self, n_bkps=None, pen=None, epsilon=None):
        check_is_fitted(self, "n_samples_")
        if n_bkps is None and pen is None and epsilon is None:
            raise ValueError("Binseg: give n_bkps, pen or epsilon")
        n, d = self.n_samples_, self.n_features_in_
        most, p, e = n, -np.inf, -np.inf
        if n_bkps is not None:
            most = int(n_bkps)
            if most < 0:
                raise ValueError("Binseg: n_bkps is not negative")
        elif pen is not None:
            p = float(pen)
        else:
            e = float(epsilon)
        if np.isnan(p) or np.isnan(e):
            raise ValueError("Binseg: pen and epsilon are numbers")
        self._admits(most if n_bkps is not None else 0)
        m = min(most, n) + 2
        sa, sb, sm, out = (np.zeros(m, dtype=np.int32) for _ in range(4))
        sg, gain = np.zeros(m), np.zeros(m)
        c = _changepoint_kernels().cp_binseg(self._x, sa, sb, sm, sg, out, gain, n, d, most, p, e,
                                             int(self.min_size), int(self.jump))
        self.cuts_ = [int(v) for v in out[:c]]
        self.gains_ = gain[:c].copy()
        return sorted(self.cuts_) + [n]

    def fit_predict(self, signal, n_bkps=None, pen=None, epsilon=None):
        return self.fit(signal).predict(n_bkps=n_bkps, pen=pen, epsilon=epsilon)
