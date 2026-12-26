"""Ridge regression from the Gram matrix: a path (CovRidge), one penalty
with scikit-learn's interface (GramRidge), its choice by leave-one-out
(GramRidgeCV), and its estimate from the data (CovBayesianRidge,
CovARDRegression).
"""
import numpy as np

from ._backends import _gramops_kernels
from ._compat import BaseEstimator, RegressorMixin, Tagged, fit_xy, pred_x, _issparse
from ._numerics import _center, _centered_gram, _dot, _gram, _gram_xy, _ridge_solve


class CovRidge:
    """Ridge regression over a design given by its Gram matrix.

    The objective matches scikit-learn's ``Ridge`` with
    ``fit_intercept=False``:

        ||y - X b||^2 + alpha ||b||^2

    (note: unlike the lasso objective, scikit-learn does not scale this
    one by the number of rows), so the solution is
    ``b = (X'X + alpha I)^{-1} X'y``.

    The design matrix enters only through X'X and X'y, so the
    constructor takes either the design or a Gram matrix somebody built
    more cheaply.  One symmetric eigendecomposition is done on first
    use, O(p^3); every alpha after that costs O(p^2), which is what
    makes a whole path cheap.
    """

    def __init__(self, X=None, y=None, *, gram=None, corr=None):
        if gram is not None:
            if corr is None:
                raise ValueError("gram needs corr alongside it")
            g = np.ascontiguousarray(gram, dtype=np.float64).ravel()
            c = np.ascontiguousarray(corr, dtype=np.float64)
            p = c.size
            if g.size != p * p:
                raise ValueError(f"gram is {g.size} entries; expected {p*p}")
            self.p, self.g, self.c0 = p, g, c
        else:
            if X is None or y is None:
                raise ValueError("pass X and y, or gram and corr")
            X = np.ascontiguousarray(X, dtype=np.float64)
            y = np.ascontiguousarray(y, dtype=np.float64)
            if X.ndim != 2 or y.ndim != 1 or X.shape[0] != y.size:
                raise ValueError(
                    f"X is {X.shape} and y is {y.shape}; expected (n, p) "
                    "and (n,)")
            self.p = X.shape[1]
            self.g = np.ascontiguousarray(_gram(X).ravel())
            self.c0 = np.ascontiguousarray(_gram_xy(X, y))
        self._eig = None

    def _eigen(self):
        if self._eig is None:
            w, Q = np.linalg.eigh(self.g.reshape(self.p, self.p))
            self._eig = (w, Q, Q.T @ self.c0)
        return self._eig

    def alpha_grid(self, num=100, eps=1e-6):
        """A log-spaced path from the top eigenvalue of X'X downward.

        At ``alpha`` around the largest eigenvalue the fit is heavily
        shrunk; by ``eps`` times it the fit is essentially least
        squares.  Descending, like the lasso grids.
        """
        w, _, _ = self._eigen()
        hi = float(w.max())
        return hi * np.logspace(0, np.log10(eps), int(num))

    def fit(self, alpha):
        """Coefficients at one alpha: one solve of X'X + alpha I while no
        path has needed the eigendecomposition (at p = 200 a few
        milliseconds against eigh's tenth of a second), through it after."""
        if self._eig is None and float(alpha) > 0.0:
            b = _ridge_solve(self.g.reshape(self.p, self.p), self.c0, float(alpha))
            if b is not None:
                return b
        w, Q, qc = self._eigen()
        return Q @ (qc / (w + float(alpha)))

    def fit_path(self, alphas):
        """Coefficients per alpha, shape (len(alphas), p).

        After the one eigendecomposition this is a single dense
        product, so thousands of alphas cost what one does.
        """
        w, Q, qc = self._eigen()
        alphas = np.asarray(alphas, dtype=np.float64)
        return (Q @ (qc[:, None] / (w[:, None] + alphas[None, :]))).T


class GramRidge(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``Ridge`` interface over the Gram matrix:
    (X'X + alpha I) b = X'y on the centred data by one Cholesky solve
    (least squares when alpha is 0 and X'X singular), y one target or
    several (coef_ then (n_targets, p), as Ridge has it).  For many
    alphas, CovRidge's fit_path is the faster interface.  A scipy.sparse
    X is taken (csr-gram, the intercept by the n xm xm' correction).

    Attributes after fit: coef_, intercept_, n_features_in_.
    """
    _multi_output = True
    _sparse = True

    def __init__(self, alpha=1.0, *, fit_intercept=True):
        self.alpha, self.fit_intercept = alpha, fit_intercept

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, multi_output=True)
        p = X.shape[1]
        A, b, xm, ym = _centered_gram(X, y, self.fit_intercept)
        coef = _ridge_solve(A, b, float(self.alpha))
        if coef is None:
            A.flat[::p + 1] += float(self.alpha)
            try:
                coef = np.linalg.solve(A, b)
            except np.linalg.LinAlgError:
                coef = np.linalg.lstsq(A, b, rcond=None)[0]
        self.coef_ = coef.T if coef.ndim > 1 else coef
        self.intercept_ = ym - xm @ coef
        if np.ndim(self.intercept_) == 0:
            self.intercept_ = float(self.intercept_)
        return self

    def predict(self, X):
        X = pred_x(self, X)
        return (_dot(X, self.coef_.T) if _issparse(X) else X @ self.coef_.T) + self.intercept_


class GramRidgeCV(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``RidgeCV`` with ``cv=None``: the alpha whose
    leave-one-out mean squared error is least, every alpha from one
    eigenproblem (``examples/kernel-only/ridge-gcv.scm``).  With the hat
    matrix H = Z diag(1 / (lam + alpha)) Z' (plus 1/n with an
    intercept), the leave-one-out residual is (y - yhat) / (1 - diag H),
    and diag H and yhat at every alpha are two products.  Z comes from
    the eigenvectors of Xc'Xc (``gcv_mode="svd"``, the default when
    n > p, X'X by dsyrk) or of Xc Xc' (``"eigen"``, the default
    otherwise; as scikit-learn's, it takes e = c / diag G^-1 for
    c = G^-1 y, G = Xc Xc' + 11' + alpha I with the intercept's
    eigenvalue unpenalised, so that a small alpha, where H tends to I,
    loses no digits to 1 - diag H); the eigenproblem is LAPACK's dsyevd where the BLAS
    build is here.  Only ``cv=None`` and ``scoring=None`` are taken.

    Attributes after fit: alpha_, best_score_ (minus the mean squared
    leave-one-out error), coef_, intercept_, cv_results_ (with
    ``store_cv_results``: the squared errors, (n, n_alphas) or
    (n, n_targets, n_alphas)), n_features_in_.
    """
    _multi_output = True

    def __init__(self, alphas=(0.1, 1.0, 10.0), *, fit_intercept=True, scoring=None,
                 cv=None, gcv_mode=None, store_cv_results=False, alpha_per_target=False):
        self.alphas, self.fit_intercept, self.scoring, self.cv = alphas, fit_intercept, scoring, cv
        self.gcv_mode, self.store_cv_results = gcv_mode, store_cv_results
        self.alpha_per_target = alpha_per_target

    def fit(self, X, y):
        if self.cv is not None or self.scoring is not None:
            raise ValueError("GramRidgeCV takes cv=None and scoring=None only "
                             "(leave-one-out by GCV, mean squared error)")
        if self.gcv_mode not in (None, "auto", "svd", "eigen"):
            raise ValueError(f"gcv_mode={self.gcv_mode!r}: expected None, 'auto', 'svd' or 'eigen'")
        alphas = np.ascontiguousarray(np.atleast_1d(np.asarray(self.alphas, dtype=np.float64)))
        if alphas.ndim != 1 or alphas.size == 0 or not np.all(alphas > 0.0):
            raise ValueError(f"alphas={self.alphas!r}: expected positive values")
        X, y = fit_xy(self, X, y, multi_output=True)
        n, p = X.shape
        Y = y.reshape(n, -1)
        t = Y.shape[1]
        k = _gramops_kernels()
        if self.fit_intercept:
            xm, ym = X.mean(axis=0), Y.mean(axis=0)
        else:
            xm, ym = np.zeros(p), np.zeros(t)
        yc = np.ascontiguousarray(Y - ym)
        mode = self.gcv_mode if self.gcv_mode in ("svd", "eigen") else ("svd" if n > p else "eigen")
        if mode == "svd":
            G = _gram(X)
            Xs, xs = X, xm
            nm2 = n * xm * xm
            if self.fit_intercept and not np.all(np.diagonal(G) - nm2 > 1e-4 * nm2):
                # a column whose mean dwarfs its spread: the correction
                # X'X - n xm xm' would cancel its digits (_centered_gram)
                Xs, xs = np.ascontiguousarray(X - xm), np.zeros(p)
                G = _gram(Xs)
            else:
                G -= np.outer(xm, n * xm)
            m = p
            V, lam, Z, R = np.zeros((p, p)), np.zeros(p), np.zeros((n, p)), np.zeros((p, t))
            k.ridge_gcv_primal(Xs, xs, yc, np.ascontiguousarray(G), V, lam, Z, R, n, p, t)
        else:
            Xc = np.ascontiguousarray(X - xm)
            K = _gram(np.ascontiguousarray(Xc.T))
            if self.fit_intercept:
                K += 1.0
            V, lam, R = np.zeros((n, n)), np.zeros(n), np.zeros((n, t))
            drop = k.ridge_gcv_dual(K, V, lam, yc, R, n, t, int(bool(self.fit_intercept)))
        na = alphas.size
        mse = np.zeros((na, t))
        loo = np.zeros((n, t, na)) if self.store_cv_results else np.zeros(1)
        store = int(bool(self.store_cv_results))
        if mode == "svd":
            k.ridge_gcv_scan(Z, lam, R, yc, alphas, 1.0 / n if self.fit_intercept else 0.0,
                             mse, loo, store, n, m, t, na)
        else:
            k.ridge_gcv_scan_dual(V, lam, R, alphas, drop, mse, loo, store, n, t, na)
        if self.alpha_per_target and t > 1:
            best = np.argmin(mse, axis=0)
            al = alphas[best]
            self.alpha_ = al
            self.best_score_ = -mse[best, np.arange(t)]
        else:
            best = int(np.argmin(mse.mean(axis=1)))
            al = np.full(t, alphas[best])
            self.alpha_ = float(alphas[best])
            self.best_score_ = float(-mse[best].mean())
        if mode == "svd":
            coef = V @ (R / (lam[:, None] + al[None, :]))
        else:
            # (Xc Xc' + alpha I)^-1 yc by the eigenvectors, then Xc' of
            # it; yc has no part along 1, so the 11' added changes nothing
            w = 1.0 / (lam[:, None] + al[None, :])
            if drop >= 0:
                w[drop] = 0.0
            coef = Xc.T @ (V @ (R * w))
        if y.ndim == 1:
            self.coef_ = coef[:, 0]
            self.intercept_ = float(ym[0] - xm @ coef[:, 0])
            if self.alpha_per_target:
                self.alpha_ = float(np.ravel(self.alpha_)[0])
                self.best_score_ = float(np.ravel(self.best_score_)[0])
        else:
            self.coef_ = coef.T
            self.intercept_ = ym - xm @ coef
        if self.store_cv_results:
            self.cv_results_ = loo[:, 0, :] if y.ndim == 1 else loo
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_.T + self.intercept_


class CovBayesianRidge(Tagged, RegressorMixin, BaseEstimator):
    """Bayesian ridge regression, scikit-learn's ``BayesianRidge``,
    with the linear algebra in the eigenbasis of the Gram matrix.

    The model, the defaults (``max_iter=300``, ``tol=1e-3``, the four
    gamma hyperpriors at 1e-6, ``alpha`` starting at ``1/var(y)``,
    ``lambda`` at 1) and the iteration are scikit-learn's: MacKay's
    updates of the noise precision ``alpha`` and the weight precision
    ``lambda``, the posterior mean recomputed after each, a stop when
    the mean moves by less than ``tol`` in L1.  What differs is where
    the work goes.  scikit-learn takes the SVD of X once and then, per
    iteration, multiplies by X again for the squared error, O(n p).
    Here, for n > p, X enters once, through X'X and X'y: one symmetric
    eigendecomposition, after which the posterior mean, its squared
    norm and the squared error are sums over the p eigenvalues, O(p) per
    iteration.  For n <= p the same is done with the n x n kernel
    matrix X X'.  With ``fit_intercept`` the data are centred, as in
    scikit-learn, and the Gram is centred in place.

    Attributes after fit: coef_, intercept_, alpha_, lambda_, sigma_
    (the posterior covariance of the weights, p x p), n_iter_.
    """

    def __init__(self, *, max_iter=300, tol=1e-3, alpha_1=1e-6,
                 alpha_2=1e-6, lambda_1=1e-6, lambda_2=1e-6,
                 alpha_init=None, lambda_init=None, fit_intercept=True):
        self.max_iter, self.tol = max_iter, tol
        self.alpha_1, self.alpha_2 = alpha_1, alpha_2
        self.lambda_1, self.lambda_2 = lambda_1, lambda_2
        self.alpha_init, self.lambda_init = alpha_init, lambda_init
        self.fit_intercept = fit_intercept

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        max_iter, tol = int(self.max_iter), float(self.tol)
        a1, a2 = float(self.alpha_1), float(self.alpha_2)
        l1, l2 = float(self.lambda_1), float(self.lambda_2)
        y_var = float(y.var())
        if self.fit_intercept:
            xm, ym = X.mean(axis=0), float(y.mean())
        else:
            xm, ym = np.zeros(p), 0.0
        tall = n > p
        if tall:
            # X'X and X'y of the centred data, without centring X
            G = X.T @ X
            c = X.T @ y
            if self.fit_intercept:
                G -= n * np.outer(xm, xm)
                c -= n * ym * xm
            e, V = np.linalg.eigh(G)
            z = V.T @ c
            yy = float(y @ y) - n * ym * ym
        else:
            Xc = X - xm if self.fit_intercept else X
            yc = y - ym
            e, U = np.linalg.eigh(Xc @ Xc.T)
            u = U.T @ yc
        e = np.maximum(e, 0.0)

        def mean_stats(alpha, lam):
            # the posterior mean at (alpha, lam), its squared norm, and
            # the squared error, without touching X when n > p
            r = lam / alpha
            if tall:
                w = z / (e + r)
                coef = V @ w
                sse = yy - 2.0 * float(w @ z) + float((e * w) @ w)
                return coef, float(w @ w), max(sse, 0.0)
            d = u / (e + r)
            coef = Xc.T @ (U @ d)
            resid = yc - Xc @ coef
            return coef, float((e * d) @ d), float(resid @ resid)

        eps = np.finfo(np.float64).eps
        alpha = 1.0 / (y_var + eps) if self.alpha_init is None else float(self.alpha_init)
        lam = 1.0 if self.lambda_init is None else float(self.lambda_init)
        old = None
        for it in range(max_iter):
            coef, cc, sse = mean_stats(alpha, lam)
            gamma = float(np.sum(alpha * e / (lam + alpha * e)))
            lam = (gamma + 2 * l1) / (cc + 2 * l2)
            alpha = (n - gamma + 2 * a1) / (sse + 2 * a2)
            if it != 0 and float(np.sum(np.abs(old - coef))) < tol:
                break
            old = coef
        self.n_iter_ = it + 1
        self.alpha_, self.lambda_ = alpha, lam
        self.coef_, _, _ = mean_stats(alpha, lam)
        self.intercept_ = ym - float(xm @ self.coef_) if self.fit_intercept else 0.0
        self.X_offset_ = xm
        # the posterior covariance (lambda I + alpha X'X)^-1
        if tall:
            self.sigma_ = (V / (alpha * e + lam)) @ V.T
        else:
            # Woodbury through the kernel side: (1/lam)(I - X'U D U'X),
            # D = alpha / (lam + alpha e)
            B = Xc.T @ U
            self.sigma_ = (np.eye(p) - (B * (alpha / (lam + alpha * e))) @ B.T) / lam
        return self

    def predict(self, X, return_std=False):
        X = pred_x(self, X)
        mean = X @ self.coef_ + self.intercept_
        if not return_std:
            return mean
        Xc = X - self.X_offset_
        var = np.einsum("ij,jk,ik->i", Xc, self.sigma_, Xc) + 1.0 / self.alpha_
        return mean, np.sqrt(var)


class CovARDRegression(Tagged, RegressorMixin, BaseEstimator):
    """Automatic relevance determination, scikit-learn's ``ARDRegression``
    for n >= p translated whole (``examples/kernel-only/ard.scm``): each
    iteration sigma = pinvh(diag(lambda) + alpha G) over the kept
    features (the eigenproblem in the subset, scipy's cutoff), then
    coef, gamma, lambda, alpha and the pruning at ``threshold_lambda``,
    stopping on the coefficients' summed change.  ``hoist=True`` (the
    default) takes the kept features' Gram from X'X formed once;
    ``hoist=False`` forms it from X every iteration, as scikit-learn
    does.  Same iterations and coefficients to rounding either way.

    Attributes after fit: coef_, intercept_, alpha_, lambda_, sigma_,
    n_iter_.
    """

    def __init__(self, *, max_iter=300, tol=1e-3, alpha_1=1e-6, alpha_2=1e-6,
                 lambda_1=1e-6, lambda_2=1e-6, threshold_lambda=1e4, fit_intercept=True,
                 hoist=True):
        self.max_iter, self.tol = max_iter, tol
        self.alpha_1, self.alpha_2, self.lambda_1, self.lambda_2 = alpha_1, alpha_2, lambda_1, lambda_2
        self.threshold_lambda, self.fit_intercept, self.hoist = threshold_lambda, fit_intercept, hoist

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        Xc, yc, xm, ym = _center(X, y, self.fit_intercept)
        n, p = Xc.shape
        if n < p:
            raise ValueError(f"CovARDRegression is the n >= p route (_update_sigma); got "
                             f"n_samples = {n} for {p} features")
        self.coef_ = np.zeros(p)
        self.lambda_ = np.zeros(p)
        sigma = np.zeros(p * p)
        out = np.zeros(2)
        self.n_iter_ = _gramops_kernels().ard(
            Xc, np.ascontiguousarray(yc), self.coef_, sigma, self.lambda_, out,
            int(self.max_iter), float(self.tol), float(self.alpha_1), float(self.alpha_2),
            float(self.lambda_1), float(self.lambda_2), float(self.threshold_lambda),
            1 if self.hoist else 0, n, p)
        k = int(out[1])
        self.alpha_ = float(out[0])
        self.sigma_ = sigma[:k * k].reshape(k, k).copy()
        self.intercept_ = ym - float(xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_
