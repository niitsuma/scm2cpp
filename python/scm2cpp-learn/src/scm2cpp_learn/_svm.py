"""Support vector machines: liblinear's solvers for the linear ones,
libsvm's over a whole kernel matrix for the others.
"""
import numpy as np

from ._backends import _classifier_kernels
from ._common import _LIBLINEAR_CAP, _binary_labels, _seed, _warn_at_cap
from ._compat import (BaseEstimator, ClassifierMixin, RegressorMixin, Tagged, fit_xy,
                      pred_x)


class LinearSVM(Tagged, ClassifierMixin, BaseEstimator):
    """The L1-loss (hinge) linear SVM by liblinear's own algorithm.

    ``examples/kernel-only/svm-liblinear.scm`` translated plainly:
    liblinear's solve_l2r_l1l2_svc, dual coordinate descent with a
    random order in every sweep, shrinking, and the projected-gradient
    stop -- what scikit-learn's ``LinearSVC(loss="hinge", dual=True,
    fit_intercept=False)`` runs, on the same problem

        min_w  1/2 ||w||^2 + C sum_i max(0, 1 - y_i w.x_i).

    No intercept (as ``fit_intercept=False``); two classes, the second
    of ``classes_`` being the positive one.  ``tol`` and ``max_iter``
    are LinearSVC's (the projected-gradient span and the sweep cap).

    Attributes after fit: classes_, coef_, dual_coef_ (the alphas),
    n_iter_.
    """

    _binary_only = True

    def __init__(self, C=1.0, tol=1e-4, max_iter=1000, random_state=0):
        self.C, self.tol, self.max_iter = C, tol, max_iter
        self.random_state = random_state

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        n, p = X.shape
        self.classes_, ys = _binary_labels(y)
        w = np.zeros(p)
        alpha = np.zeros(n)
        xnorm = np.zeros(n)
        self.n_iter_ = _classifier_kernels().svm_liblinear(
            X, ys, w, alpha, xnorm, float(self.C), int(self.max_iter), float(self.tol),
            _seed(self.random_state), n, p)
        _warn_at_cap(self.n_iter_, self.max_iter, _LIBLINEAR_CAP)
        self.coef_, self.dual_coef_ = w, alpha
        return self

    def decision_function(self, X):
        return pred_x(self, X) @ self.coef_

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]


class L1LinearSVM(Tagged, ClassifierMixin, BaseEstimator):
    """The L1-regularized L2-loss linear SVM by liblinear's own
    algorithm: ``examples/kernel-only/svm-l1.scm`` translated plainly,
    liblinear's solve_l1r_l2_svc (coordinate descent with a Newton step,
    a line search and shrinking) -- what scikit-learn's
    ``LinearSVC(penalty="l1", dual=False)`` runs, on

        min_w  sum_j |w_j| + C sum_i max(0, 1 - y_i w.x_i)^2,

    the intercept a ones column (``intercept_scaling``) penalised with
    the rest, as liblinear has it.  The coordinate order is random from
    a different generator than liblinear's, so the fit agrees with
    scikit-learn's to its tolerance.  Two classes.

    Attributes after fit: classes_, coef_, intercept_, n_iter_.
    """

    def __init__(self, C=1.0, tol=1e-4, max_iter=1000, fit_intercept=True,
                 intercept_scaling=1.0, random_state=0):
        self.C, self.tol, self.max_iter = C, tol, max_iter
        self.fit_intercept, self.intercept_scaling = fit_intercept, intercept_scaling
        self.random_state = random_state

    _binary_only = True

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        n, p = X.shape
        self.classes_, ys = _binary_labels(y)
        scaling = float(self.intercept_scaling)
        if self.fit_intercept:
            X = np.hstack([X, np.full((n, 1), scaling)])
        q = X.shape[1]
        w = np.zeros(q)
        # liblinear walks the design by columns
        self.n_iter_ = _classifier_kernels().svm_l1(
            np.ascontiguousarray(X.T), ys, w, float(self.C), float(self.tol), int(self.max_iter),
            _seed(self.random_state), n, q)
        _warn_at_cap(self.n_iter_, self.max_iter, _LIBLINEAR_CAP)
        self.coef_ = w[:p].copy()
        self.intercept_ = float(w[p] * scaling) if self.fit_intercept else 0.0
        return self

    def decision_function(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]


class LinearSVR(Tagged, RegressorMixin, BaseEstimator):
    """The linear epsilon-SVR with the L1 loss, by liblinear's own algorithm.

    ``examples/kernel-only/svr-liblinear.scm`` translated plainly:
    liblinear's solve_l2r_l1l2_svr (dual coordinate descent, random
    order, shrinking) -- what scikit-learn's
    ``LinearSVR(loss="epsilon_insensitive", dual=True,
    fit_intercept=False)`` runs, on the same problem

        min_w  1/2 ||w||^2 + C sum_i max(0, |y_i - w.x_i| - epsilon).

    ``epsilon`` defaults to 0, ``tol`` to 1e-4 and ``max_iter`` to 1000
    sweeps, as in LinearSVR; no intercept.

    Attributes after fit: coef_, dual_coef_ (the betas), n_iter_.
    """

    def __init__(self, C=1.0, epsilon=0.0, tol=1e-4, max_iter=1000, random_state=0):
        self.C, self.epsilon = C, epsilon
        self.tol, self.max_iter = tol, max_iter
        self.random_state = random_state

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        w = np.zeros(p)
        beta = np.zeros(n)
        xnorm = np.zeros(n)
        self.n_iter_ = _classifier_kernels().svr_liblinear(
            X, y, w, beta, xnorm, float(self.C), float(self.epsilon), int(self.max_iter),
            float(self.tol), _seed(self.random_state), n, p)
        _warn_at_cap(self.n_iter_, self.max_iter, _LIBLINEAR_CAP)
        self.coef_, self.dual_coef_ = w, beta
        self.intercept_ = 0.0
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_


class _KernelMatrix:
    # the kernel matrix of KernelSVM and KernelSVR, as SVC and SVR take
    # it: rbf (gamma "scale", "auto" or a number), linear, or precomputed
    def _k(self, A, B):
        if self.kernel == "linear":
            return A @ B.T
        if self.kernel == "rbf":
            if A.shape[0] * B.shape[0] < 200_000:
                # numpy's vectorised exp, while the matrix sits in cache:
                # 0.14 ms to the loop's 0.31 at 200 x 200
                sa = (A * A).sum(1)[:, None]
                sb = (B * B).sum(1)[None, :]
                return np.exp(-self._gamma * np.maximum(sa + sb - 2.0 * (A @ B.T), 0.0))
            # the product by BLAS, the rest in place by svm-smo.scm's
            # rbf-from-products (on every thread of an OpenMP build;
            # 76 ms to numpy's 96 at 3,000 on one core, 50 to 105 on 20)
            G = np.ascontiguousarray(A @ B.T)
            _classifier_kernels().rbf_from_products(
                G, (A * A).sum(1), (B * B).sum(1), float(self._gamma), A.shape[0], B.shape[0])
            return G
        raise ValueError(f"kernel {self.kernel!r}: expected rbf, linear or precomputed")

    def _train_kernel(self, X):
        if self.kernel == "precomputed":
            return X
        p = X.shape[1]
        if self.gamma == "scale":
            v = float(X.var())
            self._gamma = 1.0 / (p * v) if v > 0 else 1.0
        elif self.gamma == "auto":
            self._gamma = 1.0 / p
        else:
            self._gamma = float(self.gamma)
        return self._k(X, X)

    def _support_kernel(self, X):
        X = pred_x(self, X)
        if self.kernel == "precomputed":
            return X[:, self.support_]
        return self._k(X, self.support_vectors_)


class KernelSVM(Tagged, ClassifierMixin, _KernelMatrix, BaseEstimator):
    """C-SVC by libsvm's own algorithm, over the whole kernel matrix.

    ``examples/kernel-only/svm-smo.scm`` translated plainly: libsvm's
    Solver::Solve -- SMO with the second-order working-set selection
    (WSS3), shrinking with gradient reconstruction, and the bias -- the
    solver scikit-learn's ``SVC`` runs, on the same problem (with the
    intercept).  The kernel matrix is built once in numpy and held
    whole, n x n doubles (800 MB at n = 10,000): libsvm with every row
    in its cache.  ``kernel`` is "rbf" (``gamma`` "scale", "auto" or a
    number, as in SVC), "linear", or "precomputed" (X is then the
    kernel matrix, and decision_function takes the kernel between new
    points and the training points).

    Attributes after fit: classes_, support_, dual_coef_ (alpha_i y_i
    over the support), intercept_, n_iter_; support_vectors_ unless
    precomputed.
    """

    _binary_only = True
    _pairwise = True

    def __init__(self, C=1.0, kernel="rbf", gamma="scale", tol=1e-3, max_iter=-1):
        self.C, self.kernel, self.gamma = C, kernel, gamma
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        self.classes_, ys = _binary_labels(y)
        n = ys.size
        K = self._train_kernel(X)
        alpha = np.zeros(n)
        rho = np.zeros(1)
        iters = int(self.max_iter) if self.max_iter > 0 else 10_000_000
        self.n_iter_ = _classifier_kernels().svm_smo(
            np.ascontiguousarray(K), ys, alpha, rho, float(self.C), iters, float(self.tol), n)
        _warn_at_cap(self.n_iter_, self.max_iter, "Solver terminated early (max_iter=%i).  "
                     "Consider pre-processing your data with StandardScaler or MinMaxScaler."
                     % self.max_iter)
        self.support_ = np.flatnonzero(alpha > 0)
        self.dual_coef_ = (alpha * ys)[self.support_]
        self.intercept_ = -float(rho[0])
        if self.kernel != "precomputed":
            self.support_vectors_ = X[self.support_]
        return self

    def decision_function(self, X):
        return self._support_kernel(X) @ self.dual_coef_ + self.intercept_

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]


class KernelSVR(Tagged, RegressorMixin, _KernelMatrix, BaseEstimator):
    """epsilon-SVR by libsvm's own algorithm, over the whole kernel matrix.

    The same translated SMO solver as KernelSVM (``svm-smo.scm``), set
    up as libsvm's solve_epsilon_svr sets it up: the 2n variables
    alpha and alpha* with linear terms epsilon -/+ y_i.  scikit-learn's
    ``SVR``, with the intercept; ``epsilon=0.1``, ``tol=1e-3`` and the
    kernels as there.  The kernel matrix is held whole.

    Attributes after fit: support_, dual_coef_ (alpha - alpha* over the
    support), intercept_, n_iter_; support_vectors_ unless precomputed.
    """

    _pairwise = True

    def __init__(self, C=1.0, epsilon=0.1, kernel="rbf", gamma="scale", tol=1e-3, max_iter=-1):
        self.C, self.epsilon, self.kernel, self.gamma = C, epsilon, kernel, gamma
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n = y.size
        K = self._train_kernel(X)
        beta = np.zeros(n)
        rho = np.zeros(1)
        iters = int(self.max_iter) if self.max_iter > 0 else 10_000_000
        self.n_iter_ = _classifier_kernels().svr_smo(
            np.ascontiguousarray(K), y, beta, rho, float(self.C), float(self.epsilon), iters,
            float(self.tol), n)
        _warn_at_cap(self.n_iter_, self.max_iter, "Solver terminated early (max_iter=%i).  "
                     "Consider pre-processing your data with StandardScaler or MinMaxScaler."
                     % self.max_iter)
        self.support_ = np.flatnonzero(beta != 0)
        self.dual_coef_ = beta[self.support_]
        self.intercept_ = -float(rho[0])
        if self.kernel != "precomputed":
            self.support_vectors_ = X[self.support_]
        return self

    def predict(self, X):
        return self._support_kernel(X) @ self.dual_coef_ + self.intercept_
