"""Paths that take one feature at a time: orthogonal matching pursuit,
least angle regression and the lasso path by it, with their choices by
cross-validation and by an information criterion.
"""
import numpy as np

from ._backends import _classifier_kernels, _gramops_kernels
from ._common import _kfold
from ._compat import BaseEstimator, RegressorMixin, Tagged, fit_xy, pred_x
from ._numerics import _center, _gram


class GramOMP(Tagged, RegressorMixin, BaseEstimator):
    """Orthogonal matching pursuit over the Gram matrix, scikit-learn's
    own algorithm translated (``examples/kernel-only/omp.scm``:
    orthogonal_mp_gram and _gram_omp, X'X and X'y by dsyrk and dgemv).
    ``OrthogonalMatchingPursuit`` takes this route for n > p
    (precompute="auto"); here it is taken always.  ``n_nonzero_coefs``
    defaults, as there, to 10% of the features.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def __init__(self, *, n_nonzero_coefs=None, fit_intercept=True):
        self.n_nonzero_coefs, self.fit_intercept = n_nonzero_coefs, fit_intercept

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        n, p = Xc.shape
        k = max(int(0.1 * p), 1) if self.n_nonzero_coefs is None else int(self.n_nonzero_coefs)
        self.coef_ = np.zeros(p)
        self.n_iter_ = _gramops_kernels().omp_scm(Xc, yc, self.coef_, np.zeros(1), 0, k, n, p)
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class GramOMPCV(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``OrthogonalMatchingPursuitCV``: KFold(cv) without
    shuffling; on each fold the path of the translated OMP (``omp.scm``,
    the path recorded) up to ``max_iter`` columns on the centred training
    fold, the test fold's mean square error after each column, the number
    of columns that minimises the folds' mean (over the shortest path),
    refitted as GramOMP.  ``max_iter`` defaults, as there, to
    min(max(10% of p, 5), p).

    Attributes after fit: n_nonzero_coefs_, coef_, intercept_, n_iter_.
    """

    def __init__(self, *, fit_intercept=True, max_iter=None, cv=5):
        self.fit_intercept, self.max_iter, self.cv = fit_intercept, max_iter, cv

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        if n < int(self.cv):
            raise ValueError(f"Cannot have number of splits n_splits={self.cv} greater than "
                             f"the number of samples: n_samples={n}.")
        kmax = min(max(int(0.1 * p), 5), p) if self.max_iter is None else int(self.max_iter)
        lib = _gramops_kernels()
        mses = []
        for train, test in _kfold(n, int(self.cv)):
            Xtr, ytr, Xte, yte = X[train], y[train], X[test], y[test]
            if self.fit_intercept:
                xm, ym = Xtr.mean(axis=0), ytr.mean()
                Xtr, Xte, ytr, yte = Xtr - xm, Xte - xm, ytr - ym, yte - ym
            path = np.zeros((kmax, p))
            k = lib.omp_scm(np.ascontiguousarray(Xtr), np.ascontiguousarray(ytr), np.zeros(p),
                        path, 1, kmax, len(train), p)
            res = Xte @ path[:k].T - yte[:, None]
            mses.append((res ** 2).mean(axis=0))
        m = min(len(f) for f in mses)
        best = int(np.argmin(np.mean([f[:m] for f in mses], axis=0))) + 1
        self.n_nonzero_coefs_ = best
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        self.coef_ = np.zeros(p)
        self.n_iter_ = lib.omp_scm(Xc, yc, self.coef_, np.zeros(1), 0, best, n, p)
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class _GramLarsBase(Tagged, RegressorMixin, BaseEstimator):
    def _fit_lars(self, X, y, method, alpha, max_iter):
        X, y = fit_xy(self, X, y)
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        n, p = Xc.shape
        G = _gram(Xc)
        cov = Xc.T @ yc
        self.coef_ = np.zeros(p)
        self.n_iter_ = _classifier_kernels().lars(
            G, cov, self.coef_, np.zeros(1), np.zeros(1), 0, float(n), float(alpha), method,
            int(max_iter), float(np.finfo(np.float64).eps), p)
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class GramLars(_GramLarsBase):
    """Least angle regression, scikit-learn's _lars_path_solver with a
    Gram translated (``examples/kernel-only/lars.scm``, method "lar").
    ``Lars`` takes the Gram route for n > p (precompute="auto"); here it
    is taken always, the Gram X'X formed in numpy.  ``n_nonzero_coefs``
    defaults to 500, as there.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def __init__(self, *, n_nonzero_coefs=500, fit_intercept=True):
        self.n_nonzero_coefs, self.fit_intercept = n_nonzero_coefs, fit_intercept

    def fit(self, X, y):
        return self._fit_lars(X, y, 0, 0.0, int(self.n_nonzero_coefs))


class GramLassoLars(_GramLarsBase):
    """The lasso by least angle regression, scikit-learn's
    _lars_path_solver with a Gram translated (method "lasso": variables
    leave the active set when their coefficient crosses zero, the
    Cholesky factor downdated by Givens rotations).  ``LassoLars`` takes
    the Gram route for n > p; here it is taken always.  ``alpha``
    defaults to 1.0 and ``max_iter`` to 500, as there.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def __init__(self, alpha=1.0, *, max_iter=500, fit_intercept=True):
        self.alpha, self.max_iter, self.fit_intercept = alpha, max_iter, fit_intercept

    def fit(self, X, y):
        return self._fit_lars(X, y, 1, float(self.alpha), int(self.max_iter))


class _GramLarsCVBase(Tagged, RegressorMixin, BaseEstimator):
    """LarsCV / LassoLarsCV: KFold(cv) without shuffling; on each fold
    the whole path by the translated LARS over the training fold's Gram
    (centred on the training means), the test residuals interpolated
    onto the union of the folds' alphas as scikit-learn interpolates
    them (the path's coefficients interpolated, the residuals being
    affine in them, the mean square from the test fold's Gram); the
    alpha of the least mean square error, refitted on all the data."""

    def __init__(self, *, fit_intercept=True, max_iter=500, cv=5, max_n_alphas=1000):
        self.fit_intercept, self.max_iter, self.cv = fit_intercept, max_iter, cv
        self.max_n_alphas = max_n_alphas

    def _lars(self, Xc, yc, alpha_min, rec):
        n, p = Xc.shape
        G = _gram(Xc)
        cov = Xc.T @ yc
        coef = np.zeros(p)
        mi = int(self.max_iter)
        path = np.zeros((mi + 1, p)) if rec else np.zeros(1)
        alphas = np.zeros(mi + 1) if rec else np.zeros(1)
        it = _classifier_kernels().lars(G, cov, coef, path, alphas, 1 if rec else 0, float(n),
                                        float(alpha_min), self._method, mi,
                                        float(np.finfo(np.float64).eps), p)
        return it, coef, (path[:it + 1] if rec else None), (alphas[:it + 1] if rec else None)

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        if n < int(self.cv):
            raise ValueError(f"Cannot have number of splits n_splits={self.cv} greater than "
                             f"the number of samples: n_samples={n}.")
        folds = []
        for train, test in _kfold(n, int(self.cv)):
            Xtr, ytr, Xte, yte = X[train], y[train], X[test], y[test]
            if self.fit_intercept:
                xm, ym = Xtr.mean(axis=0), ytr.mean()
                Xtr, Xte, ytr, yte = Xtr - xm, Xte - xm, ytr - ym, yte - ym
            _, _, path, alphas = self._lars(np.ascontiguousarray(Xtr), ytr, 0.0, True)
            folds.append((alphas, path, _gram(Xte), Xte.T @ yte, float(yte @ yte), len(test)))
        all_alphas = np.unique(np.concatenate([f[0] for f in folds]))
        stride = int(max(1, int(len(all_alphas) / float(self.max_n_alphas))))
        all_alphas = all_alphas[::stride]
        mse = np.empty((len(all_alphas), len(folds)))
        for j, (alphas, path, Gt, cyt, yy, nt) in enumerate(folds):
            a, c = alphas[::-1], path[::-1]
            if a[0] != 0:
                a, c = np.r_[0, a], np.r_[c[:1], c]
            if a[-1] != all_alphas[-1]:
                a, c = np.r_[a, all_alphas[-1]], np.r_[c, c[-1:]]
            ci = np.column_stack([np.interp(all_alphas, a, c[:, q]) for q in range(p)])
            mse[:, j] = (((ci @ Gt) * ci).sum(axis=1) - 2.0 * ci @ cyt + yy) / nt
        mask = np.all(np.isfinite(mse), axis=-1)
        all_alphas, mse = all_alphas[mask], mse[mask]
        self.alpha_ = float(all_alphas[int(np.argmin(mse.mean(axis=-1)))])
        self.cv_alphas_, self.mse_path_ = all_alphas, mse
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        self.n_iter_, self.coef_, _, _ = self._lars(Xc, yc, self.alpha_, False)
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class GramLarsCV(_GramLarsCVBase):
    """scikit-learn's ``LarsCV`` (method "lar") over the translated LARS;
    see _GramLarsCVBase.  Attributes after fit: alpha_, coef_, intercept_,
    cv_alphas_, mse_path_, n_iter_."""
    _method = 0


class GramLassoLarsCV(_GramLarsCVBase):
    """scikit-learn's ``LassoLarsCV`` (method "lasso") over the translated
    LARS; see _GramLarsCVBase.  Attributes after fit: alpha_, coef_,
    intercept_, cv_alphas_, mse_path_, n_iter_."""
    _method = 1


class GramLassoLarsIC(Tagged, RegressorMixin, BaseEstimator):
    """LassoLars with the penalty chosen by AIC or BIC, scikit-learn's
    ``LassoLarsIC``: the whole "lasso" path by the translated
    _lars_path_solver (``examples/kernel-only/lars.scm``, the path
    recorded as lars_path(return_path=True) returns it), then
    scikit-learn's criterion n log(2 pi s^2) + RSS / s^2 + K df at
    each knot, s^2 the OLS noise variance RSS_ols / (n - p - 1).  The
    residual sums are taken from the Gram (|y - X c|^2 = y'y - 2 c'X'y
    + c'X'Xc, the OLS fit by its Cholesky factor) rather than from X
    at every knot as scikit-learn takes them -- the same numbers to
    rounding, without the n x knots product.  n > p + 1, as there.

    Attributes after fit: alpha_, coef_, intercept_, alphas_, criterion_,
    noise_variance_, n_iter_.
    """

    def __init__(self, criterion="aic", *, fit_intercept=True, max_iter=500,
                 noise_variance=None):
        self.criterion, self.fit_intercept, self.max_iter = criterion, fit_intercept, max_iter
        self.noise_variance = noise_variance

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        n, p = Xc.shape
        mi = int(self.max_iter)
        G0 = _gram(Xc)
        cov0 = Xc.T @ yc
        yy = float(yc @ yc)
        path = np.zeros((mi + 1, p))
        alphas = np.zeros(mi + 1)
        coef = np.zeros(p)
        it = _classifier_kernels().lars(
            G0.copy(), cov0.copy(), coef, path, alphas, 1, float(n), 0.0, 1, mi,
            float(np.finfo(np.float64).eps), p)
        cp, al = path[:it + 1], alphas[:it + 1]
        rss = yy - 2.0 * (cp @ cov0) + ((cp @ G0) * cp).sum(axis=1)
        df = (np.abs(cp) > np.finfo(np.float64).eps).sum(axis=1)
        if self.noise_variance is None:
            if n <= p + int(self.fit_intercept):
                raise ValueError(f"n must exceed p (+1 with an intercept) to estimate the "
                                 f"noise variance; got n_samples = {n} for {p} features; "
                                 "pass noise_variance")
            L = np.linalg.cholesky(G0)
            beta = np.linalg.solve(L.T, np.linalg.solve(L, cov0))
            self.noise_variance_ = (yy - 2.0 * beta @ cov0 + beta @ G0 @ beta) / (
                n - p - int(self.fit_intercept))
        else:
            self.noise_variance_ = float(self.noise_variance)
        factor = {"aic": 2.0, "bic": np.log(n)}[self.criterion]
        self.criterion_ = (n * np.log(2 * np.pi * self.noise_variance_)
                           + rss / self.noise_variance_ + factor * df)
        best = int(np.argmin(self.criterion_))
        self.alphas_, self.n_iter_ = al, it
        self.alpha_ = float(al[best])
        self.coef_ = cp[best].copy()
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_
