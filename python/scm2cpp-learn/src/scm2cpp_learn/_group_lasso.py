"""The group lasso and the multi-task lasso and elastic net, by block
coordinate descent over the Gram matrix.
"""
import warnings

import numpy as np

from ._backends import cuda_available, kernel, _grid_descend
from ._common import _CD_CAP, _convergence_warning, _warn_at_cap
from ._compat import BaseEstimator, RegressorMixin, Tagged, fit_xy, pred_x
from ._numerics import _centered_gram, _scale


class CovGroupLasso:
    """Group lasso over a design given by its Gram matrix.

    The objective groups the penalty:

        (1/2n) ||y - X b||^2 + lam * sum_g w_g ||b_g||_2

    with the usual weights w_g = sqrt(|g|), so whole groups enter or
    leave together.  Block coordinate descent runs on the Gram matrix
    exactly as the lasso's coordinate descent does -- the working
    correlations c = X'y - G b are maintained across visits -- and
    each block visit is one majorized proximal step: the group's Gram
    block is dominated by its top eigenvalue L_g (found once), and the
    resulting subproblem has the group soft-threshold in closed form.
    Majorization descends monotonically; a group of size one reduces
    exactly to the lasso's coordinate update.

    ``groups`` is a list of index arrays, a partition of 0..p-1.
    """

    def __init__(self, X=None, y=None, *, gram=None, corr=None,
                 nobs=None, groups=None):
        if gram is not None:
            if corr is None or nobs is None:
                raise ValueError("gram needs corr and nobs alongside it")
            g = np.ascontiguousarray(gram, dtype=np.float64)
            c = np.ascontiguousarray(corr, dtype=np.float64)
            self.p = c.size
            self.G = g.reshape(self.p, self.p)
            self.c0, self.nobs = c, int(nobs)
        else:
            if X is None or y is None:
                raise ValueError("pass X and y, or gram, corr and nobs")
            X = np.ascontiguousarray(X, dtype=np.float64)
            y = np.ascontiguousarray(y, dtype=np.float64)
            self.nobs, self.p = X.shape
            self.G = X.T @ X
            self.c0 = X.T @ y
        if groups is None:
            raise ValueError("groups is required")
        self.groups = [np.asarray(g, dtype=np.intp) for g in groups]
        seen = np.concatenate(self.groups)
        if sorted(seen.tolist()) != list(range(self.p)):
            raise ValueError("groups must partition 0..p-1")
        self.wg = np.array([np.sqrt(len(g)) for g in self.groups])
        # the majorizer per group: its Gram block's top eigenvalue
        self.Lg = np.array(
            [float(np.linalg.eigvalsh(self.G[np.ix_(g, g)])[-1])
             for g in self.groups])

    def lambda_max(self):
        """The smallest penalty at which every group stays zero."""
        return max(float(np.linalg.norm(self.c0[g])) / (self.nobs * w)
                   for g, w in zip(self.groups, self.wg))

    def lambda_grid(self, num=50, eps=1e-2):
        """A log-spaced descending path from lambda_max."""
        return self.lambda_max() * np.logspace(0, np.log10(eps), int(num))

    def fit_path(self, lambdas, tol=1e-8, max_sweeps=10000):
        """Coefficients per lambda, warm-started down the path."""
        lambdas = np.asarray(lambdas, dtype=np.float64)
        beta = np.zeros(self.p)
        c = self.c0.copy()
        out = np.empty((lambdas.size, self.p))
        for i, lam in enumerate(lambdas):
            beta, c = self._fit_one(beta, c, float(lam), tol, max_sweeps)
            out[i] = beta
        return out

    def fit(self, lam, **kw):
        """Coefficients at one lambda, from zero."""
        b, _ = self._fit_one(np.zeros(self.p), self.c0.copy(), float(lam),
                             kw.get("tol", 1e-8),
                             kw.get("max_sweeps", 10000))
        return b

    def _fit_one(self, beta, c, lam, tol, max_sweeps):
        thr = lam * self.nobs
        self._sweeps = 0
        for _ in range(max_sweeps):
            self._sweeps += 1
            moved = 0.0
            for g, w, L in zip(self.groups, self.wg, self.Lg):
                if L <= 0.0:    # all-zero columns: the group stays at zero
                    continue
                bg = beta[g]
                z = bg + c[g] / L
                nz = float(np.linalg.norm(z))
                scale = max(0.0, 1.0 - thr * w / (L * nz)) if nz > 0 else 0.0
                nb = scale * z
                d = nb - bg
                dmax = float(np.max(np.abs(d))) if d.size else 0.0
                if dmax > 0.0:
                    c -= self.G[:, g] @ d
                    beta[g] = nb
                    moved = max(moved, dmax)
            if moved < tol * max(1.0, float(np.max(np.abs(beta)))):
                break
        return beta, c

    def objective(self, y_or_none, beta, lam):
        """The penalized objective, up to the constant ||y||^2/(2n).

        Computable from the Gram alone: (1/2n)(b'Gb - 2 c0'b) plus the
        penalty; add ||y||^2/(2n) yourself if you want the absolute
        value.
        """
        quad = 0.5 * (beta @ self.G @ beta) - self.c0 @ beta
        pen = sum(w * float(np.linalg.norm(beta[g]))
                  for g, w in zip(self.groups, self.wg))
        return quad / self.nobs + lam * pen


class GramGroupLasso(Tagged, RegressorMixin, BaseEstimator):
    """A ``Lasso``-style interface over CovGroupLasso: fit(X, y) centres
    the data when ``fit_intercept`` and runs the block descent at
    ``alpha``,

        (1 / 2 n) ||y - X b - b0||^2 + alpha sum_g sqrt(|g|) ||b_g||_2.

    ``groups`` is a list of index arrays partitioning the columns, or
    None for one group per column (the lasso).  ``tol`` is
    CovGroupLasso's and ``max_iter`` its sweep cap.

    Attributes after fit: coef_, intercept_, n_iter_, n_features_in_.
    """

    def __init__(self, alpha=1.0, *, groups=None, fit_intercept=True, tol=1e-8,
                 max_iter=10000):
        self.alpha, self.groups, self.fit_intercept = alpha, groups, fit_intercept
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        G, c, xm, ym = _centered_gram(X, y, self.fit_intercept)
        groups = [[j] for j in range(p)] if self.groups is None else self.groups
        m = CovGroupLasso(gram=G, corr=c, nobs=n, groups=groups)
        beta, _ = m._fit_one(np.zeros(p), m.c0.copy(), float(self.alpha), float(self.tol),
                             int(self.max_iter))
        self.coef_, self.n_iter_ = beta, m._sweeps
        _warn_at_cap(self.n_iter_, self.max_iter, _CD_CAP)
        self.intercept_ = float(ym - xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class CovMultiTaskLasso:
    """Multi-task lasso and elastic net over a design's Gram matrix.

    The penalty ties each feature's row of W together across tasks --
    the row enters or leaves for every task at once -- matching
    scikit-learn's ``MultiTaskLasso`` / ``MultiTaskElasticNet`` with
    ``fit_intercept=False``:

        (1/2n)||Y - XW||^2_F + alpha l1_ratio sum_j ||W_j||_2
                             + (alpha/2)(1 - l1_ratio) ||W||^2_F

    The covariance route carries over unchanged: the solver keeps
    C = X'Y - G W per task, so a row's block update is O(p T) and never
    touches the n rows.  Coefficients are (p, n_tasks) -- the transpose
    of scikit-learn's ``coef_``.
    """

    def __init__(self, X=None, Y=None, *, gram=None, corr=None, nobs=None):
        if gram is not None:
            if corr is None or nobs is None:
                raise ValueError("gram needs corr and nobs alongside it")
            c = np.ascontiguousarray(corr, dtype=np.float64)
            if c.ndim != 2:
                raise ValueError("corr must be (p, n_tasks)")
            self.p, self.n_tasks = c.shape
            g = np.ascontiguousarray(gram, dtype=np.float64).ravel()
            if g.size != self.p * self.p:
                raise ValueError(f"gram is {g.size} entries; expected p*p")
            self.nobs, self.g, self.c0 = int(nobs), g, c.ravel()
        else:
            if X is None or Y is None:
                raise ValueError("pass X and Y, or gram, corr and nobs")
            X = np.ascontiguousarray(X, dtype=np.float64)
            Y = np.ascontiguousarray(Y, dtype=np.float64)
            if Y.ndim != 2 or X.shape[0] != Y.shape[0]:
                raise ValueError(
                    f"X is {X.shape} and Y is {Y.shape}; expected (n, p) "
                    "and (n, n_tasks)")
            self.nobs, self.p = X.shape
            self.n_tasks = Y.shape[1]
            self.g = np.ascontiguousarray((X.T @ X).ravel())
            self.c0 = np.ascontiguousarray((X.T @ Y).ravel())
            self.X, self.Y = X, Y

    def lambda_max(self, l1_ratio=1.0):
        """The smallest penalty that zeroes every row of W.

        The single-task |X_j'y| becomes the L2 norm of the row X_j'Y:
        below it the block soft threshold leaves the row at zero.
        """
        C = self.c0.reshape(self.p, self.n_tasks)
        return (float(np.max(np.linalg.norm(C, axis=1)))
                / (self.nobs * l1_ratio))

    def lambda_grid(self, num=100, eps=1e-3, l1_ratio=1.0):
        """Log-spaced from lambda_max down, as the single-task grid is."""
        hi = self.lambda_max(l1_ratio)
        return hi * np.logspace(0, np.log10(eps), int(num))

    def fit(self, lam, **kw):
        """Coefficients (p, n_tasks) at one penalty."""
        return self.fit_path([lam], **kw)[0]

    def fit_path(self, lambdas, tol=1e-8, chunk=20, max_sweeps=100000,
                 l1_ratio=1.0):
        """Coefficients per lambda, warm-started; (len(lambdas), p, n_tasks).

        Give lambdas in descending order, as with the single-task path.
        """
        lambdas = np.asarray(lambdas, dtype=np.float64)
        pt = self.p * self.n_tasks
        W, c = np.zeros(pt), self.c0.copy()
        prev = np.empty(pt)
        out = np.empty((lambdas.size, self.p, self.n_tasks))
        for i, lam in enumerate(lambdas):
            swept = 0
            while swept < max_sweeps:
                prev[:] = W
                kernel.mt_descend(self.g, c, W,
                                  float(lam) * l1_ratio,
                                  float(lam) * (1.0 - l1_ratio), chunk,
                                  float(self.nobs), self.p, self.n_tasks)
                swept += chunk
                if np.max(np.abs(W - prev)) < tol * _scale(W):
                    break
            out[i] = W.reshape(self.p, self.n_tasks)
        return out

    def fit_path_batch(self, lambdas, tol=1e-8, chunk=20,
                       max_sweeps=100000, force_cpu=False, l1_ratio=1.0):
        """Coefficients per lambda, every lambda solved from zero.

        (len(lambdas), p, n_tasks).  On the GPU one block per lambda,
        all sharing this Gram; the CPU fallback is the cold loop.
        """
        lambdas = np.ascontiguousarray(lambdas, dtype=np.float64)
        pt = self.p * self.n_tasks
        if not force_cpu:
            W = _grid_descend(self.g[None, :], self.c0[None, :], lambdas,
                              self.p, self.n_tasks, tol=tol, chunk=chunk,
                              max_sweeps=max_sweeps, l1_ratio=l1_ratio,
                              nobs=float(self.nobs))
            if W is not None:
                return W.reshape(lambdas.size, self.p, self.n_tasks)
        out = np.empty((lambdas.size, pt))
        prev = np.empty(pt)
        for i, lam in enumerate(lambdas):
            W, c, swept = np.zeros(pt), self.c0.copy(), 0
            while swept < max_sweeps:
                prev[:] = W
                kernel.mt_descend(self.g, c, W, float(lam) * l1_ratio,
                                  float(lam) * (1.0 - l1_ratio), chunk,
                                  float(self.nobs), self.p, self.n_tasks)
                swept += chunk
                if np.max(np.abs(W - prev)) < tol * _scale(W):
                    break
            out[i] = W
        return out.reshape(lambdas.size, self.p, self.n_tasks)


class GramMultiTaskElasticNet(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``MultiTaskElasticNet`` interface over
    CovMultiTaskLasso: fit(X, Y) centres the data when
    ``fit_intercept``, forms the Gram matrix once and runs the row-block
    sweep at ``alpha``.  Y is (n, n_tasks); coef_ is (n_tasks, p) as
    scikit-learn has it.  ``tol`` is CovMultiTaskLasso's and
    ``max_iter`` its sweep cap.

    Attributes after fit: coef_, intercept_, n_iter_, n_features_in_.
    """

    _multi_output = "only"

    def __init__(self, alpha=1.0, *, l1_ratio=0.5, fit_intercept=True, tol=1e-8,
                 max_iter=100000):
        self.alpha, self.l1_ratio, self.fit_intercept = alpha, l1_ratio, fit_intercept
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, multi_output=True)
        if y.ndim != 2:
            raise ValueError("For mono-task outputs, use GramElasticNet or GramLasso; "
                             "y must be (n_samples, n_tasks)")
        n, p = X.shape
        t = y.shape[1]
        G, c, xm, ym = _centered_gram(X, y, self.fit_intercept)
        g = np.ascontiguousarray(G.ravel())
        c = np.ascontiguousarray(c.ravel())
        lam, r = float(self.alpha), float(self.l1_ratio)
        tol, cap = float(self.tol), int(self.max_iter)
        W, prev = np.zeros(p * t), np.empty(p * t)
        swept = 0
        while swept < cap:
            chunk = min(20, cap - swept)
            prev[:] = W
            kernel.mt_descend(g, c, W, lam * r, lam * (1.0 - r), chunk, float(n), p, t)
            swept += chunk
            if np.max(np.abs(W - prev)) < tol * _scale(W):
                break
        else:
            if cap > 0:
                warnings.warn(_CD_CAP, _convergence_warning(), stacklevel=2)
        W = W.reshape(p, t)
        self.coef_, self.n_iter_ = np.ascontiguousarray(W.T), swept
        self.intercept_ = ym - xm @ W
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_.T + self.intercept_


class GramMultiTaskLasso(GramMultiTaskElasticNet):
    """scikit-learn's ``MultiTaskLasso`` interface over CovMultiTaskLasso:
    GramMultiTaskElasticNet with l1_ratio 1.

    Attributes after fit: coef_, intercept_, n_iter_, n_features_in_.
    """

    def __init__(self, alpha=1.0, *, fit_intercept=True, tol=1e-8, max_iter=100000):
        self.alpha, self.fit_intercept, self.tol, self.max_iter = alpha, fit_intercept, tol, max_iter

    @property
    def l1_ratio(self):
        return 1.0


class CovMultiTaskLassoCV(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``MultiTaskLassoCV`` (``MultiTaskElasticNetCV``
    with ``l1_ratio``) over the covariance machinery.

    Same construction as ``CovLassoCV``: the grid from the full data,
    contiguous folds, each fold's training Gram a subtraction from the
    full one, the whole path walked warm per fold, alpha_ by minimum
    mean validation MSE (over samples and tasks) with ties to the
    larger penalty, refit on all rows.  With a GPU the grid is one
    launch, one block per (fold, penalty) problem, as in CovLassoCV.

    Attributes after fit: alphas_, mse_path_ (num, cv), alpha_, coef_
    (p, n_tasks).
    """

    _multi_output = "only"

    def __init__(self, cv=5, num=100, eps=1e-3, tol=1e-8, l1_ratio=1.0,
                 force_cpu=False, force_gpu=False, n_jobs=1):
        # Same fold-thread parallelism as CovLassoCV; default sequential.
        self.cv, self.num, self.eps, self.tol = cv, num, eps, tol
        self.l1_ratio, self.force_cpu, self.force_gpu = l1_ratio, force_cpu, force_gpu
        self.n_jobs = n_jobs

    def fit(self, X, Y):
        X, Y = fit_xy(self, X, Y, multi_output=True)
        if Y.ndim != 2:
            raise ValueError("For mono-task outputs, use CovLassoCV; Y must be (n, n_tasks)")
        n = X.shape[0]
        cv, num = int(self.cv), int(self.num)
        tol, l1_ratio = float(self.tol), float(self.l1_ratio)
        full = CovMultiTaskLasso(X, Y)
        self.alphas_ = full.lambda_grid(num=num, eps=float(self.eps),
                                        l1_ratio=l1_ratio)
        bounds = np.linspace(0, n, cv + 1).astype(int)
        self.mse_path_ = np.empty((num, cv))
        G = full.g.reshape(full.p, full.p)
        C = full.c0.reshape(full.p, full.n_tasks)
        if cuda_available() and not self.force_cpu:
            done = self._fit_gpu(X, Y, full, G, C, bounds, n)
            if done is not None:
                return done

        def one_fold(k):
            lo, hi = bounds[k], bounds[k + 1]
            Xf, Yf = X[lo:hi], Y[lo:hi]
            m = CovMultiTaskLasso(gram=(G - Xf.T @ Xf).ravel(),
                                  corr=C - Xf.T @ Yf,
                                  nobs=n - (hi - lo))
            path = m.fit_path(self.alphas_, tol=tol, l1_ratio=l1_ratio)
            # all validation residuals in one product: (nf, num, T)
            resid = np.tensordot(Xf, path, axes=([1], [1])) - Yf[:, None, :]
            self.mse_path_[:, k] = np.mean(resid * resid, axis=(0, 2))

        if int(self.n_jobs) > 1:
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=int(self.n_jobs)) as ex:
                list(ex.map(one_fold, range(cv)))
        else:
            for k in range(cv):
                one_fold(k)
        return self._finish(full)

    def _fit_gpu(self, X, Y, full, G, C, bounds, n):
        # The grid as one launch, the fold's Gram shared by its
        # problems and nobs absorbed into each problem's lambda as in
        # CovLassoCV; None when the device declined.
        p_, T = full.p, full.n_tasks
        num, cv = int(self.num), int(self.cv)
        grams = np.empty((cv, p_ * p_))
        corrs = np.empty((cv, p_ * T))
        nobs_k = np.empty(cv)
        for k in range(cv):
            lo, hi = bounds[k], bounds[k + 1]
            Xf, Yf = X[lo:hi], Y[lo:hi]
            grams[k] = (G - Xf.T @ Xf).ravel()
            corrs[k] = (C - Xf.T @ Yf).ravel()
            nobs_k[k] = n - (hi - lo)
        lams = np.tile(self.alphas_, cv) * np.repeat(nobs_k, num)
        W = _grid_descend(grams, corrs, lams, p_, T, tol=float(self.tol),
                          l1_ratio=float(self.l1_ratio))
        if W is None:
            return None
        W = W.reshape(cv, num, p_, T)
        for k in range(cv):
            lo, hi = bounds[k], bounds[k + 1]
            resid = (np.tensordot(X[lo:hi], W[k], axes=([1], [1]))
                     - Y[lo:hi, None, :])
            self.mse_path_[:, k] = np.mean(resid * resid, axis=(0, 2))
        return self._finish(full)

    def _finish(self, full):
        mean = self.mse_path_.mean(axis=1)
        self.alpha_ = float(self.alphas_[int(np.argmin(mean))])
        self.coef_ = full.fit(self.alpha_, tol=float(self.tol),
                              l1_ratio=float(self.l1_ratio))
        self.intercept_ = 0.0 if self.coef_.ndim == 1 else np.zeros(self.coef_.shape[1])
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_
