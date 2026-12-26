"""Logistic regression: the L2 penalty by L-BFGS (and its choice by
cross-validation), the L1 penalty by liblinear's Newton steps and by
majorization over the Gram matrix.
"""
import numpy as np

from ._backends import kernel, _classifier_kernels, _gpu_or_cpu
from ._common import (_LIBLINEAR_CAP, _binary_labels, _lbfgs_cap, _seed,
                      _stratified_kfold, _warn_at_cap)
from ._compat import BaseEstimator, ClassifierMixin, Tagged, classes_of, fit_xy, pred_x


class LBFGSLogisticRegression(Tagged, ClassifierMixin, BaseEstimator):
    """L2-penalised logistic regression, scikit-learn's
    ``LogisticRegression(solver="lbfgs")`` translated whole
    (``examples/kernel-only/logistic-lbfgs.scm`` over ``lbfgs.scm``):
    the mean binomial loss for two classes, the multinomial for more,
    plus |W|^2 / (2 C n), minimised by scipy's L-BFGS-B as written in
    the subset (ten pairs, the More-Thuente search, gtol ``tol``, ftol
    64 eps).  The products X W' and R' X are dgemm where a CBLAS links.
    On the same data it takes the same iterations as scikit-learn and
    lands on the same coefficients to rounding.

    Attributes after fit: classes_, coef_, intercept_, n_iter_.
    """

    def __init__(self, *, C=1.0, tol=1e-4, max_iter=100, fit_intercept=True):
        self.C, self.tol, self.max_iter, self.fit_intercept = C, tol, max_iter, fit_intercept

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        self.classes_, yi = classes_of(y)
        n, p = X.shape
        nc = len(self.classes_)
        if nc < 2:
            raise ValueError("This solver needs samples of at least 2 classes in the data, "
                             f"but the data contains only one class: {self.classes_[0]!r}")
        multi = 1 if nc > 2 else 0
        k = nc if multi else 1
        coef = np.zeros(k * (p + 1))
        out = np.zeros(2)
        it = _gpu_or_cpu(n * p, getattr(self, "backend", None)).logistic_lbfgs(
            X, yi.astype(np.float64), coef, out, float(self.C), int(self.max_iter),
            float(self.tol), multi, 1 if self.fit_intercept else 0, n, p, k)
        self.coef_ = coef[:k * p].reshape(k, p).copy()
        self.intercept_ = coef[k * p:].copy()
        self.n_iter_ = np.array([min(it, self.max_iter)])
        _lbfgs_cap(self.n_iter_, self.max_iter)
        return self

    def decision_function(self, X):
        z = pred_x(self, X) @ self.coef_.T + self.intercept_
        return z[:, 0] if z.shape[1] == 1 else z

    def predict_proba(self, X):
        z = self.decision_function(X)
        if z.ndim == 1:
            p1 = 1.0 / (1.0 + np.exp(-z))
            return np.column_stack([1.0 - p1, p1])
        e = np.exp(z - z.max(axis=1, keepdims=True))
        return e / e.sum(axis=1, keepdims=True)

    def predict(self, X):
        z = self.decision_function(X)
        if z.ndim == 1:
            return self.classes_[(z > 0).astype(int)]
        return self.classes_[np.argmax(z, axis=1)]


class LBFGSLogisticRegressionCV(Tagged, ClassifierMixin, BaseEstimator):
    """scikit-learn's ``LogisticRegressionCV`` with its defaults (the L2
    penalty, solver "lbfgs", Cs 10 values from 1e-4 to 1e4,
    StratifiedKFold(5) without shuffling, accuracy, refit): each fold's
    path over the Cs warm-started from the previous C by the translated
    LogisticRegression (``logistic-lbfgs.scm``), the C of the best summed
    score, and the refit from the folds' mean coefficients at that C, as
    scikit-learn starts it.

    Attributes after fit: classes_, Cs_, C_, coef_, intercept_, scores_,
    n_iter_.
    """

    def __init__(self, *, Cs=10, cv=5, tol=1e-4, max_iter=100, fit_intercept=True):
        self.Cs, self.cv, self.tol, self.max_iter = Cs, cv, tol, max_iter
        self.fit_intercept = fit_intercept

    def _path(self, X, yi, Cs, coef, multi, k):
        n, p = X.shape
        lib = _gpu_or_cpu(n * p, getattr(self, "backend", None))
        coefs, iters = [], []
        out = np.zeros(2)
        for C in Cs:
            it = lib.logistic_lbfgs(X, yi, coef, out, float(C), int(self.max_iter),
                                    float(self.tol), multi, 1 if self.fit_intercept else 0,
                                    n, p, k)
            coefs.append(coef.copy())
            iters.append(min(it, self.max_iter))
        return coefs, iters

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        self.classes_, yi = classes_of(y)
        nc = len(self.classes_)
        if nc < 2:
            raise ValueError("This solver needs samples of at least 2 classes in the data, "
                             f"but the data contains only one class: {self.classes_[0]!r}")
        multi = 1 if nc > 2 else 0
        k = nc if multi else 1
        n, p = X.shape
        Cs = (np.logspace(-4, 4, int(self.Cs)) if np.isscalar(self.Cs)
              else np.asarray(self.Cs, float))
        self.Cs_ = Cs
        yf = yi.astype(np.float64)
        folds = _stratified_kfold(y, int(self.cv))
        paths, scores, iters = [], [], []
        for train, test in folds:
            coefs, it = self._path(np.ascontiguousarray(X[train]), yf[train], Cs,
                                   np.zeros(k * (p + 1)), multi, k)
            paths.append(coefs)
            iters.append(it)
            sc = []
            for c in coefs:
                z = X[test] @ c[:k * p].reshape(k, p).T + c[k * p:]
                pred = (z[:, 0] > 0).astype(int) if k == 1 else np.argmax(z, axis=1)
                sc.append(float(np.mean(pred == yi[test])))
            scores.append(sc)
        scores = np.asarray(scores)
        best = int(np.argmax(scores.sum(axis=0)))
        self.C_ = float(Cs[best])
        start = np.mean([paths[f][best] for f in range(len(folds))], axis=0)
        coefs, it = self._path(X, yf, [self.C_], start.copy(), multi, k)
        c = coefs[0]
        self.coef_ = c[:k * p].reshape(k, p).copy()
        self.intercept_ = c[k * p:].copy()
        self.scores_ = scores
        self.n_iter_ = np.asarray(iters)
        # every fit of the search, the refit included, as scikit-learn warns
        _lbfgs_cap(np.max([np.max(self.n_iter_), np.max(it)]), self.max_iter)
        return self

    def decision_function(self, X):
        z = pred_x(self, X) @ self.coef_.T + self.intercept_
        return z[:, 0] if z.shape[1] == 1 else z

    def predict(self, X):
        z = self.decision_function(X)
        if z.ndim == 1:
            return self.classes_[(z > 0).astype(int)]
        return self.classes_[np.argmax(z, axis=1)]


class L1LogisticRegression(Tagged, ClassifierMixin, BaseEstimator):
    """L1-regularized logistic regression by liblinear's own algorithm.

    ``examples/kernel-only/logistic-l1.scm`` translated plainly:
    liblinear's solve_l1r_lr (newGLMNET: Newton iterations over a
    coordinate-descent subproblem with random order and shrinking, and
    a line search) -- what scikit-learn's
    ``LogisticRegression(l1_ratio=1, solver="liblinear",
    fit_intercept=False)`` runs, on the same problem

        min_w  sum_j |w_j| + C sum_i log(1 + exp(-y_i w.x_i)).

    ``tol`` and ``max_iter`` are LogisticRegression's (the tolerance is
    scaled as liblinear scales it; the cap counts Newton iterations).
    No intercept; two classes.  ``CovLogistic`` solves the same problem
    by majorization over the Gram matrix instead.

    Attributes after fit: classes_, coef_, n_iter_.
    """

    _binary_only = True

    def __init__(self, C=1.0, tol=1e-4, max_iter=100, random_state=0):
        self.C, self.tol, self.max_iter = C, tol, max_iter
        self.random_state = random_state

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        n, p = X.shape
        self.classes_, ys = _binary_labels(y)
        w = np.zeros(p)
        # liblinear walks the design by columns
        self.n_iter_ = _classifier_kernels().logistic_l1(
            np.ascontiguousarray(X.T), ys, w, float(self.C), float(self.tol), int(self.max_iter),
            _seed(self.random_state), n, p)
        _warn_at_cap(self.n_iter_, self.max_iter, _LIBLINEAR_CAP)
        self.coef_ = w
        self.intercept_ = 0.0
        return self

    def decision_function(self, X):
        return pred_x(self, X) @ self.coef_

    def predict_proba(self, X):
        p1 = 1.0 / (1.0 + np.exp(-self.decision_function(X)))
        return np.column_stack([1.0 - p1, p1])

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]


class CovLogistic:
    """L1-penalized logistic regression, by majorization over the Gram.

    The objective is

        (1/n) sum_i [log(1 + exp(eta_i)) - y_i eta_i] + lam ||b||_1

    with eta = X b and y in {0,1} -- scikit-learn's ``LogisticRegression``
    with ``penalty="l1"``, ``fit_intercept=False`` and ``C = 1/(n lam)``.

    The logistic Hessian is bounded by X'X / 4 (Bohning's bound), so
    instead of reweighting the Gram matrix every round -- which would
    cost O(n p^2) each time and break the design-free construction --
    the quadratic term is fixed at G/4 once and only the gradient
    moves.  Each outer round costs one pass for eta and one for
    X'(y - mu), then hands the majorizer to the same coordinate
    descent the lasso uses: warm-started, exactly resumable, and with
    the pleasant identity that the working correlations are exactly
    X'(y - mu).  Majorization descends monotonically to the optimum
    of this convex problem.
    """

    def __init__(self, X, y):
        X = np.ascontiguousarray(X, dtype=np.float64)
        y = np.ascontiguousarray(y, dtype=np.float64)
        if X.ndim != 2 or y.ndim != 1 or X.shape[0] != y.size:
            raise ValueError(
                f"X is {X.shape} and y is {y.shape}; expected (n, p) "
                "and (n,)")
        if not np.all((y == 0.0) | (y == 1.0)):
            raise ValueError("y must be 0/1")
        self.X, self.y = X, y
        self.nobs, self.p = X.shape
        self.g4 = np.ascontiguousarray((X.T @ X).ravel() / 4.0)

    def _grad_corr(self, beta):
        mu = 1.0 / (1.0 + np.exp(-(self.X @ beta)))
        return self.X.T @ (self.y - mu)

    def lambda_max(self):
        """The smallest penalty keeping every coefficient at zero.

        At beta = 0 the gradient is X'(y - 1/2); the penalty must beat
        its largest entry, scaled as the objective is.
        """
        return float(np.max(np.abs(self.X.T @ (self.y - 0.5)))) / self.nobs

    def lambda_grid(self, num=50, eps=1e-2):
        """A log-spaced descending path from lambda_max."""
        return self.lambda_max() * np.logspace(0, np.log10(eps), int(num))

    def fit_path(self, lambdas, tol=1e-7, inner_sweeps=200,
                 max_rounds=500):
        """Coefficients per lambda, warm-started down the path."""
        lambdas = np.asarray(lambdas, dtype=np.float64)
        beta = np.zeros(self.p)
        out = np.empty((lambdas.size, self.p))
        for i, lam in enumerate(lambdas):
            beta = self._fit_one(beta, float(lam), tol, inner_sweeps,
                                 max_rounds)
            out[i] = beta
        return out

    def fit(self, lam, **kw):
        """Coefficients at one lambda, from zero."""
        return self._fit_one(np.zeros(self.p), float(lam),
                             kw.get("tol", 1e-7),
                             kw.get("inner_sweeps", 200),
                             kw.get("max_rounds", 500))

    def _fit_one(self, beta, lam, tol, inner_sweeps, max_rounds):
        beta = beta.copy()
        self._rounds = 0
        for _ in range(max_rounds):
            self._rounds += 1
            prev = beta.copy()
            # the majorizer at beta: quadratic G/4, working
            # correlations exactly X'(y - mu)
            c = np.ascontiguousarray(self._grad_corr(beta))
            kernel.cov_descend(self.g4, c, beta, lam, inner_sweeps,
                               float(self.nobs), self.p)
            if np.max(np.abs(beta - prev)) < tol * max(
                    1.0, float(np.max(np.abs(beta)))):
                break
        return beta


class GramLogisticRegression(Tagged, ClassifierMixin, BaseEstimator):
    """scikit-learn's ``LogisticRegression(l1_ratio=1, solver="liblinear")``
    interface over CovLogistic: the same problem,

        min_w  ||w||_1 + C sum_i log(1 + exp(-y_i (w.x_i + b))),

    solved by majorization over the Gram matrix instead of liblinear's
    Newton steps.  As in liblinear the intercept is the weight of a
    constant column of value ``intercept_scaling`` and is penalized
    with the rest.  ``tol`` is CovLogistic's (the largest coefficient
    move in a round, relative to their size) and ``max_iter`` caps the
    rounds.  Two classes.

    Attributes after fit: classes_, coef_, intercept_, n_iter_.
    """

    _binary_only = True

    def __init__(self, C=1.0, *, fit_intercept=True, intercept_scaling=1.0, tol=1e-7,
                 max_iter=500):
        self.C, self.fit_intercept, self.intercept_scaling = C, fit_intercept, intercept_scaling
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        n = X.shape[0]
        self.classes_, ys = _binary_labels(y)
        s = float(self.intercept_scaling)
        if self.fit_intercept:
            X = np.column_stack([X, np.full(n, s)])
        m = CovLogistic(X, (ys > 0).astype(np.float64))
        lam = 1.0 / (n * float(self.C))
        beta = m._fit_one(np.zeros(m.p), lam, float(self.tol), 200, int(self.max_iter))
        self.n_iter_ = m._rounds
        _warn_at_cap(self.n_iter_, self.max_iter, _LIBLINEAR_CAP)
        if self.fit_intercept:
            self.coef_, self.intercept_ = beta[:-1].copy(), float(beta[-1]) * s
        else:
            self.coef_, self.intercept_ = beta, 0.0
        return self

    def decision_function(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_

    def predict_proba(self, X):
        p1 = 1.0 / (1.0 + np.exp(-self.decision_function(X)))
        return np.column_stack([1.0 - p1, p1])

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]
