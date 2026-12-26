"""Linear models by stochastic gradient descent."""
import numpy as np

from ._backends import _classifier_kernels
from ._common import _binary_labels, _warn_at_cap
from ._compat import (BaseEstimator, ClassifierMixin, RegressorMixin, Tagged, fit_xy,
                      pred_x)

_SGD_LOSS = {"hinge": 0, "squared_error": 1, "perceptron": 2, "epsilon_insensitive": 3}
_SGD_LR = {"optimal": 0, "invscaling": 1, "constant": 2, "pa1": 3, "pa2": 4}


class _SGDLinear(BaseEstimator):
    # the shared run; the subclasses' __init__ name the parameters
    # (scikit-learn reads them off the signature), so this one has none
    def _set(self, *, loss, penalty, alpha, max_iter, tol, n_iter_no_change, fit_intercept,
             learning_rate, eta0, power_t, epsilon=0.1):
        self.loss, self.penalty, self.alpha = loss, penalty, alpha
        self.max_iter, self.tol = max_iter, tol
        self.n_iter_no_change, self.fit_intercept = n_iter_no_change, fit_intercept
        self.learning_rate, self.eta0, self.power_t = learning_rate, eta0, power_t
        self.epsilon = epsilon

    def _run(self, X, y):
        loss = getattr(self, "loss", "perceptron")
        lr = getattr(self, "learning_rate", "constant")
        penalty = getattr(self, "penalty", None)
        if loss not in _SGD_LOSS or lr not in _SGD_LR:
            raise ValueError("loss is one of %s, learning_rate one of %s"
                             % (sorted(_SGD_LOSS), sorted(_SGD_LR)))
        if penalty not in ("l2", None):
            raise ValueError("penalty is 'l2' or None")
        n, p = X.shape
        w = np.zeros(p)
        out = np.zeros(1)
        self.n_iter_ = _classifier_kernels().sgd(
            X, np.ascontiguousarray(y, dtype=np.float64), w, out,
            _SGD_LOSS[loss], _SGD_LR[lr],
            1 if penalty == "l2" else 0, float(getattr(self, "alpha", 1e-4)),
            float(self.eta0), float(getattr(self, "power_t", 0.5)),
            float(getattr(self, "epsilon", 0.1)), int(self.max_iter), float(self.tol),
            int(self.n_iter_no_change), 1 if self.fit_intercept else 0, n, p)
        _warn_at_cap(self.n_iter_, self.max_iter, "Maximum number of iteration reached before "
                     "convergence. Consider increasing max_iter to improve the fit.")
        self.coef_, self.intercept_ = w, float(out[0])
        return self

    def _linear(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class SGDLinearClassifier(Tagged, ClassifierMixin, _SGDLinear):
    """scikit-learn's SGDClassifier by its own _plain_sgd translated
    (``examples/kernel-only/sgd.scm``), with shuffle=False: the points
    are visited in order.  scikit-learn's shuffling draws from its own
    xorshift generator, which the kernel does not reproduce, so compare
    against ``SGDClassifier(shuffle=False)``, which this matches to
    rounding.  loss "hinge" or "perceptron", penalty "l2" or None,
    learning_rate "optimal", "constant", "invscaling", "pa1" or "pa2"
    (the passive-aggressive steps, eta0 their C: scikit-learn's
    replacement for PassiveAggressiveClassifier).  Two classes, the
    second of ``classes_`` positive.

    Attributes after fit: classes_, coef_, intercept_, n_iter_.
    """

    def __init__(self, *, loss="hinge", penalty="l2", alpha=1e-4, max_iter=1000, tol=1e-3,
                 n_iter_no_change=5, fit_intercept=True, learning_rate="optimal",
                 eta0=0.01, power_t=0.5):
        self._set(loss=loss, penalty=penalty, alpha=alpha, max_iter=max_iter,
                  tol=tol, n_iter_no_change=n_iter_no_change,
                  fit_intercept=fit_intercept, learning_rate=learning_rate,
                  eta0=eta0, power_t=power_t)
        del self.epsilon

    _binary_only = True

    def fit(self, X, y):
        X, y = fit_xy(self, X, y, classifier=True)
        self.classes_, ys = _binary_labels(y)
        return self._run(X, ys)

    def decision_function(self, X):
        return self._linear(X)

    def predict(self, X):
        z = self.decision_function(X)
        return self.classes_[(z > 0).astype(int)]


class SGDLinearRegressor(Tagged, RegressorMixin, _SGDLinear):
    """scikit-learn's SGDRegressor by its own _plain_sgd translated, with
    shuffle=False (see SGDLinearClassifier).  loss "squared_error" or
    "epsilon_insensitive" (``epsilon``), penalty "l2" or None,
    learning_rate "invscaling" (the default), "constant", "optimal",
    "pa1" or "pa2" (scikit-learn's replacement for
    PassiveAggressiveRegressor).

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def __init__(self, *, loss="squared_error", penalty="l2", alpha=1e-4, max_iter=1000,
                 tol=1e-3, n_iter_no_change=5, fit_intercept=True,
                 learning_rate="invscaling", eta0=0.01, power_t=0.25, epsilon=0.1):
        self._set(loss=loss, penalty=penalty, alpha=alpha, max_iter=max_iter,
                  tol=tol, n_iter_no_change=n_iter_no_change,
                  fit_intercept=fit_intercept, learning_rate=learning_rate,
                  eta0=eta0, power_t=power_t, epsilon=epsilon)

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        return self._run(X, y)

    def predict(self, X):
        return self._linear(X)


class SGDPerceptron(SGDLinearClassifier):
    """scikit-learn's Perceptron: SGDClassifier with the perceptron's
    hinge (threshold 0), no penalty and the constant step eta0 = 1, by
    the same translated _plain_sgd, shuffle=False.

    Attributes after fit: classes_, coef_, intercept_, n_iter_.
    """

    # the loss, penalty and step rule are fixed, not parameters: _run
    # falls back to the perceptron's when the attributes are absent
    def __init__(self, *, max_iter=1000, tol=1e-3, n_iter_no_change=5, fit_intercept=True,
                 eta0=1.0):
        self.max_iter, self.tol, self.n_iter_no_change = max_iter, tol, n_iter_no_change
        self.fit_intercept, self.eta0 = fit_intercept, eta0
