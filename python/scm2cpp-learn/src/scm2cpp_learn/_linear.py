"""Linear regression: least squares, the quantile loss, and the robust fits
over subsets of the rows (RANSAC, Theil-Sen).
"""
import warnings

import numpy as np

from ._backends import _classifier_kernels, _gramops_kernels
from ._common import _convergence_warning, _warn_at_cap
from ._compat import (BaseEstimator, RegressorMixin, Tagged, as_csr, fit_xy, pred_x,
                      _issparse)
from ._numerics import _centered_gram, _dot, _gram, _gram_xy, _sparse_gram


class GramLinearRegression(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``LinearRegression`` over the Gram matrix
    (``examples/kernel-only/linreg.scm``): the rows read once into
    Xc'Xc and Xc'y (dsyrk, dgemm; csr-gram and csr-mm for a scipy.sparse
    X), then the normal equations of the column-scaled Gram solved by
    Cholesky (dposv), where scikit-learn runs LAPACK's gelsd on the
    n x p design (lsqr on a sparse one).  The normal equations square
    the condition number, so the Gram's answer is taken only when the
    scaled Gram's condition number (dpocon's estimate) is at most 1e6
    (relative error about 1e-10) and the design has full rank at
    ``tol``; otherwise -- and for ``positive=True`` (scipy's nnls, dense
    X only, as in scikit-learn) -- the fit is scikit-learn's own: least
    squares on the centred X, or lsqr at ``tol`` on a sparse one.
    ``rank_`` and ``singular_`` come from the Gram's eigenvalues
    (dsyevd), computed when first read; the Gram is kept for them.
    ``sample_weight`` scales the centred rows by its square root, as
    scikit-learn does.

    Attributes after fit: coef_, intercept_, rank_ and singular_ (not
    after lsqr), n_features_in_.
    """
    _multi_output = True

    def __init__(self, *, fit_intercept=True, copy_X=True, tol=1e-6, n_jobs=None,
                 positive=False):
        self.fit_intercept, self.copy_X, self.tol = fit_intercept, copy_X, tol
        self.n_jobs, self.positive = n_jobs, positive

    @property
    def _sparse(self):
        return not self.positive

    def fit(self, X, y, sample_weight=None):
        X, y = fit_xy(self, X, y, multi_output=True)
        n, p = X.shape
        sparse = _issparse(X)
        tol = float(self.tol)
        t = 1 if y.ndim == 1 else y.shape[1]
        if sample_weight is not None:
            sw = np.asarray(sample_weight, dtype=np.float64)
            sw = np.full(n, float(sw)) if sw.ndim == 0 else sw
            if sw.shape != (n,):
                raise ValueError(f"sample_weight.shape == {sw.shape}, expected {(n,)}!")
            if np.all(sw == 0):
                raise ValueError("Sample weights must contain at least one non-zero number.")
        else:
            sw = None
        if sw is None and not sparse:
            G, B, xm, ym = _centered_gram(X, y, self.fit_intercept)
            r = None
        else:
            # rows scaled by sqrt(w): (Xw'Xw - S xm xm') and (Xw'yw - S xm ym')
            w = np.ones(n) if sw is None else sw
            S = w.sum()
            r = np.sqrt(w)
            ry = r[:, None] if y.ndim > 1 else r
            if self.fit_intercept:
                xm = (_dot(X, w, transpose=True) if sparse else w @ X) / S
                ym = w @ y / S
            else:
                xm, ym = np.zeros(p), (np.zeros(t) if y.ndim > 1 else 0.0)
            if sparse:
                import scipy.sparse as sp
                Xw = X if sw is None else as_csr(sp.diags(r) @ X)
                G = _sparse_gram(Xw) - S * np.outer(xm, xm)
                B = _dot(Xw, ry * y, transpose=True) - S * np.multiply.outer(xm, ym)
            else:
                Xw = np.ascontiguousarray(r[:, None] * (X - xm))
                G, B = _gram(Xw), _gram_xy(Xw, np.ascontiguousarray(ry * (y - ym)))
        coef = None
        for name in ("_rank", "_singular", "_kept"):
            vars(self).pop(name, None)
        if not self.positive:
            cols = np.zeros((p, t))
            if _gramops_kernels().linreg_solve(np.array(G, dtype=np.float64, order="C"),
                                               np.array(B.reshape(p, t), dtype=np.float64,
                                                        order="C"),
                                               cols, p, t, 1e-6, tol) == 1:
                coef = cols
                # rank_ and singular_ from G's eigenvalues, on first use
                self._kept = (np.array(G, dtype=np.float64, order="C"), tol)
        if coef is None:
            if r is None:
                r, ry = np.ones(n), np.ones(n) if y.ndim == 1 else np.ones((n, 1))
            ys = ry * (y - ym)
            if sparse:
                from scipy.sparse.linalg import LinearOperator, lsqr
                Xw = X if sw is None else as_csr(sp.diags(r) @ X)
                op = LinearOperator((n, p), matvec=lambda b: Xw @ b - r * (b @ xm),
                                    rmatvec=lambda u: Xw.T @ u - xm * (u @ r))
                Y2 = ys.reshape(n, -1)
                coef = np.column_stack([lsqr(op, Y2[:, j], atol=tol, btol=tol)[0]
                                        for j in range(t)])
            else:
                Xs = np.ascontiguousarray(r[:, None] * (X - xm))
                if self.positive:
                    from scipy import optimize
                    Y2 = ys.reshape(n, -1)
                    coef = np.column_stack([optimize.nnls(Xs, Y2[:, j])[0] for j in range(t)])
                else:
                    from scipy import linalg
                    coef, _, self._rank, self._singular = linalg.lstsq(Xs, ys.reshape(n, -1),
                                                                       cond=tol)
        if y.ndim == 1:
            self.coef_ = coef[:, 0]
            self.intercept_ = float(ym - xm @ self.coef_) if self.fit_intercept else 0.0
        else:
            self.coef_ = np.ascontiguousarray(coef.T)
            self.intercept_ = ym - xm @ coef if self.fit_intercept else np.zeros(t)
        return self

    @property
    def rank_(self):
        self._spectrum()
        return self._rank

    @property
    def singular_(self):
        self._spectrum()
        return self._singular

    def _spectrum(self):
        d = vars(self)
        if "_rank" in d:
            return
        if "_kept" not in d:
            raise AttributeError("rank_ and singular_ are not set (a sparse X solved by lsqr, "
                                 "or not fitted)")
        G, tol = d["_kept"]
        sv = np.zeros(G.shape[0])
        self._rank = _gramops_kernels().linreg_singular(G.copy(), sv, G.shape[0], tol)
        self._singular = sv

    def predict(self, X):
        X = pred_x(self, X)
        return (_dot(X, self.coef_.T) if _issparse(X) else X @ self.coef_.T) + self.intercept_


def _check_loss(r, q):
    # the quantile (check, pinball) loss of the residuals r at the levels q
    return np.where(r < 0.0, (q - 1.0) * r, q * r)


class FrischNewtonQuantileRegressor(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``QuantileRegressor`` by an interior point method
    (``examples/kernel-only/quantile.scm``): the same objective,
    mean check loss at ``quantile`` plus ``alpha`` times the L1 norm of
    the coefficients (the intercept not penalised), minimised by the
    Frisch-Newton predictor-corrector of Portnoy and Koenker (1997) on
    the dual linear program, where scikit-learn's default hands the
    program to a simplex code.  Each iteration is one weighted Gram
    matrix of the design (dsyrk) and a Cholesky solve (dposv), and some
    15 to 45 iterations do whatever the number of rows.  The L1 penalty
    enters as one more row per coefficient.

    The iterate the method stops at (duality gap at most ``tol`` times
    the objective) is then moved to the vertex it points to -- the fit
    through the rows whose dual variables are strictly inside their
    bounds, with the coefficients the penalty holds at zero exactly
    zero -- when that does not raise the objective.  The result is
    checked by its own duality gap, recomputed from the returned
    coefficients and dual variables; when the check fails (a design
    without full column rank, more columns than rows with ``alpha=0``)
    the fit is scikit-learn's own linear program through scipy's
    ``linprog`` with ``solver`` and ``solver_options``, which are not
    used otherwise.  Where the minimiser is not unique the two may
    return different minimisers of the same objective.  Dense X only.

    ``sample_weight`` weights the check losses, and ``alpha`` is scaled
    by its sum, as in scikit-learn.

    Attributes after fit: coef_, intercept_, n_iter_ (interior point
    iterations, or linprog's), n_features_in_.
    """

    def __init__(self, *, quantile=0.5, alpha=1.0, fit_intercept=True, solver="highs",
                 solver_options=None, tol=1e-10, max_iter=100):
        self.quantile, self.alpha, self.fit_intercept = quantile, alpha, fit_intercept
        self.solver, self.solver_options = solver, solver_options
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y, sample_weight=None):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        q, alpha, tol = float(self.quantile), float(self.alpha), float(self.tol)
        if not 0.0 < q < 1.0:
            raise ValueError(f"quantile must be strictly between 0 and 1, got {self.quantile!r}")
        if not alpha >= 0.0:
            raise ValueError(f"alpha must be non-negative, got {self.alpha!r}")
        if sample_weight is not None:
            sw = np.asarray(sample_weight, dtype=np.float64)
            sw = np.full(n, float(sw)) if sw.ndim == 0 else sw
            if sw.shape != (n,):
                raise ValueError(f"sample_weight.shape == {sw.shape}, expected {(n,)}!")
            if not np.all(sw >= 0.0):
                raise ValueError("sample_weight must be non-negative and finite")
            if np.all(sw == 0):
                raise ValueError("Sample weights must contain at least one non-zero number.")
            if np.all(sw == 1.0):
                sw = None
            elif not np.all(sw > 0.0):
                # a row of weight zero is a row left out, as scikit-learn has it
                keep = sw > 0.0
                X, y, sw = X[keep], y[keep], sw[keep]
                n = X.shape[0]
        else:
            sw = None
        S = float(n) if sw is None else float(sw.sum())
        k = 1 if self.fit_intercept else 0
        m = p + k
        rows = n + (p if alpha > 0.0 else 0)
        # the columns and y about their means when there is an intercept
        # to absorb them: the Gram matrices stay well conditioned
        if k:
            xm, ym = X.mean(axis=0), float(y.mean())
        else:
            xm, ym = np.zeros(p), 0.0
        yy = np.zeros(rows)
        yy[:n] = y - ym
        if sw is not None:
            yy[:n] *= sw
        coef, it = None, 0
        if not yy.any():
            coef = np.zeros(m)              # the objective is zero there
        elif m <= rows:
            A = np.zeros((rows, m))
            np.subtract(X, xm, out=A[:n, k:])
            if sw is not None:
                A[:n, k:] *= sw[:, None]
            if k:
                A[:n, 0] = 1.0 if sw is None else sw
            if alpha > 0.0:
                # alpha S |b_j| is the check loss at 1/2 of the row 2 alpha S e_j
                A[n + np.arange(p), k + np.arange(p)] = 2.0 * alpha * S
            tq = np.full(rows, q)
            tq[n:] = 0.5
            x0 = 1.0 - tq
            x = x0.copy()
            b = np.zeros(m)
            out = np.zeros(3)
            it = _gramops_kernels().quantile_fn(A, np.ascontiguousarray(-yy), x, b, out, tol,
                                                int(self.max_iter), rows, m)
            if out[2] != 2.0 and np.all(np.isfinite(b)) and np.all(np.isfinite(x)):
                eps = 64.0 * np.finfo(np.float64).eps * float(np.abs(yy).sum())
                loss = float(_check_loss(yy - A @ b, tq).sum())
                # weak duality: the optimum is at least yy'd - (A'd)'b for
                # d = x - x0 within its bounds, A'd = 0 up to rounding
                d = x - x0
                gap = loss - float(yy @ d) + float(np.abs(A.T @ d) @ np.abs(b))
                if gap <= max(100.0 * tol, 1e-9) * loss + eps:
                    coef = b
                    # the vertex: the m rows strictly inside (0, 1) fitted
                    # exactly; a penalty row among them is a zero coefficient
                    h = np.argpartition(np.minimum(x, 1.0 - x), rows - m)[rows - m:]
                    zero = np.zeros(m, dtype=bool)
                    zero[k + h[h >= n] - n] = True
                    # by the kernel's own elimination, on one thread: a
                    # threaded LAPACK's LU of a system this small can take
                    # longer than the whole fit on a busy machine
                    hd = np.sort(h[h < n])
                    sq = np.ascontiguousarray(A[np.ix_(hd, ~zero)])
                    rhs = np.ascontiguousarray(yy[hd])
                    v = np.zeros(m)
                    if len(rhs) and _gramops_kernels().lu_solve(sq, rhs, len(rhs)) == 0:
                        v[~zero] = rhs
                    elif len(rhs):
                        v = None
                    if (v is not None and np.all(np.isfinite(v))
                            and float(_check_loss(yy - A @ v, tq).sum()) <= loss + eps):
                        coef = v
        if coef is None:
            # on the data as given, so that the vertex is scikit-learn's
            coef, it = self._linprog(X, y, sw, q, alpha * S, k)
            xm, ym = np.zeros(p), 0.0
        self.coef_ = coef[k:].copy()
        self.intercept_ = float(ym + coef[0] - xm @ self.coef_) if k else 0.0
        self.n_iter_ = int(it)
        return self

    def _linprog(self, X, y, sw, q, alpha, k):
        # scikit-learn's program: min c'v over v = (s, t, u, v) >= 0 with
        # the parameters s - t and the residual u - v
        try:
            from scipy import sparse
            from scipy.optimize import linprog
        except ImportError:
            raise RuntimeError("the design has no full column rank (or more columns than rows "
                               "with alpha=0): this fit needs scipy's linprog") from None
        n, p = X.shape
        m = p + k
        w = np.ones(n) if sw is None else sw
        c = np.concatenate([np.full(2 * m, alpha), w * q, w * (1.0 - q)])
        if k:
            c[0] = c[m] = 0.0
        eye = sparse.eye(n, dtype=np.float64, format="csc")
        Xs = sparse.csc_matrix(np.hstack([np.ones((n, 1)), X]) if k else X)
        A_eq = sparse.hstack([Xs, -Xs, eye, -eye], format="csc")
        res = linprog(c=c, A_eq=A_eq, b_eq=y, method=self.solver, options=self.solver_options)
        if not res.success:
            warnings.warn("Linear programming for QuantileRegressor did not succeed.\n"
                          f"Status is {res.status}: {res.message}", _convergence_warning())
        v = res.x
        return v[:m] - v[m:2 * m], res.nit

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class LinearRANSAC(Tagged, RegressorMixin, BaseEstimator):
    """RANSAC for a linear model, scikit-learn's algorithm translated.

    ``examples/kernel-only/ransac.scm`` is RANSACRegressor.fit around
    LinearRegression, written out whole: per trial, least squares with
    an intercept on a subset of ``min_samples`` points, the inliers
    within ``residual_threshold``, the fit kept by inlier count and then
    R^2, the trial count lowered by scikit-learn's _dynamic_max_trials;
    finally least squares on the best inliers.  The defaults are
    RANSACRegressor's (min_samples p + 1, the threshold the MAD of y,
    max_trials 100, stop_probability 0.99).

    The subsets are drawn here, ``max_trials`` of them, before the
    trials run.  With scikit-learn installed they are drawn exactly as
    RANSACRegressor draws them (sample_without_replacement on a
    RandomState of ``random_state``), so the result is scikit-learn's;
    without it, numpy's choice draws different subsets.

    Attributes after fit: coef_, intercept_, inlier_mask_, n_trials_.
    """

    def __init__(self, *, min_samples=None, residual_threshold=None, max_trials=100,
                 stop_probability=0.99, random_state=None):
        self.min_samples, self.residual_threshold = min_samples, residual_threshold
        self.max_trials, self.stop_probability = max_trials, stop_probability
        self.random_state = random_state

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        max_trials = int(self.max_trials)
        ms = p + 1 if self.min_samples is None else int(self.min_samples)
        thr = (float(np.median(np.abs(y - np.median(y)))) if self.residual_threshold is None
               else float(self.residual_threshold))
        rs = np.random.RandomState(self.random_state)
        try:
            from sklearn.utils.random import sample_without_replacement
            draw = lambda: sample_without_replacement(n, ms, random_state=rs)
        except ImportError:
            draw = lambda: rs.choice(n, ms, replace=False)
        if ms > n:
            raise ValueError(f"min_samples may not be larger than the number of samples: "
                             f"n_samples = {n}")
        subsets = np.array([draw() for _ in range(max_trials)], dtype=np.float64)
        coef = np.zeros(p)
        mask = np.zeros(n)
        out = np.zeros(1)
        self.n_trials_ = _classifier_kernels().ransac(
            X, y, subsets, coef, mask, out, max_trials, ms, thr, float(self.stop_probability),
            n, p)
        self.coef_, self.intercept_ = coef, float(out[0])
        self.inlier_mask_ = mask.astype(bool)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class WeiszfeldTheilSen(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``TheilSenRegressor`` translated whole
    (``examples/kernel-only/theilsen.scm``): the least squares fit of
    every subset of n_subsamples rows (p + 1 by default: each an exact
    solve, the minimum-norm fit for a singular one, as gelss gives it)
    and the spatial median of the fits by the modified Weiszfeld
    iteration.  The subsets are scikit-learn's: all the combinations
    when there are at most ``max_subpopulation``, else
    ``RandomState(random_state).choice`` draws, made here the same way
    (and on large problems that drawing is most of the time, on both
    sides).

    Attributes after fit: coef_, intercept_, n_iter_, n_subpopulation_,
    breakdown_.
    """

    def __init__(self, *, fit_intercept=True, max_subpopulation=1e4, n_subsamples=None,
                 max_iter=300, tol=1e-3, random_state=None):
        self.fit_intercept, self.max_subpopulation = fit_intercept, max_subpopulation
        self.n_subsamples, self.max_iter, self.tol = n_subsamples, max_iter, tol
        self.random_state = random_state

    def fit(self, X, y):
        from itertools import combinations
        from math import comb
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        fi = 1 if self.fit_intercept else 0
        ns = min(p + fi, n) if self.n_subsamples is None else int(self.n_subsamples)
        total = max(1, comb(n, ns))
        self.n_subpopulation_ = int(min(self.max_subpopulation, total))
        self.breakdown_ = 1 - (0.5 ** (1 / ns) * (n - ns + 1) + ns - 1) / n
        if total <= self.max_subpopulation:
            idx = np.array(list(combinations(range(n), ns)), dtype=np.int32)
        else:
            rs = np.random.RandomState(self.random_state)
            idx = np.array([rs.choice(n, size=ns, replace=False)
                            for _ in range(self.n_subpopulation_)], dtype=np.int32)
        nsub = len(idx)
        w = np.zeros((nsub, p + fi))
        c = np.zeros(p + fi)
        self.n_iter_ = _classifier_kernels().theilsen(X, y, idx, w, c, nsub, ns, fi,
                                                      int(self.max_iter), float(self.tol), p)
        _warn_at_cap(self.n_iter_, self.max_iter, "Maximum number of iterations %d reached in "
                     "spatial median for TheilSen regressor." % self.max_iter)
        self.intercept_ = float(c[0]) if fi else 0.0
        self.coef_ = c[fi:].copy()
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_
