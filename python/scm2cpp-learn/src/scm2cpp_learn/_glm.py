"""The other losses under L-BFGS: the Poisson, Gamma and Tweedie deviances
and the Huber loss.
"""
import numpy as np

from ._backends import _gpu_or_cpu
from ._common import _lbfgs_cap
from ._compat import BaseEstimator, RegressorMixin, Tagged, fit_xy, pred_x


class _LBFGSGLM(Tagged, RegressorMixin, BaseEstimator):
    _family = None

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        fam, _ = self._family_power()
        if fam in (0, 2) and (y < 0).any() or fam == 1 and (y <= 0).any():
            raise ValueError(f"Some value(s) of y are out of the valid range of the loss "
                             f"{type(self).__name__}")
        coef = np.zeros(p + 1)
        out = np.zeros(2)
        fam, power = self._family_power()
        it = _gpu_or_cpu(n * p, getattr(self, "backend", None)).glm(X, y, coef, out, fam, float(power), float(self.alpha),
                                    int(self.max_iter), float(self.tol),
                                    1 if self.fit_intercept else 0, n, p)
        self.coef_, self.intercept_ = coef[:p].copy(), float(coef[p])
        self.n_iter_ = min(it, self.max_iter)
        _lbfgs_cap(self.n_iter_, self.max_iter)
        return self

    def _linear(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_

    def predict(self, X):
        z = self._linear(X)
        return z if self._family_power() == (3, 0.0) else np.exp(z)


class LBFGSPoissonRegressor(_LBFGSGLM):
    """scikit-learn's ``PoissonRegressor`` (solver "lbfgs") translated
    whole (``examples/kernel-only/glm.scm`` over ``lbfgs.scm``): the mean
    half Poisson deviance with the log link plus alpha |w|^2 / 2, from
    scikit-learn's start.  Same iterations and coefficients to rounding.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    _positive_y = True

    def __init__(self, *, alpha=1.0, fit_intercept=True, max_iter=100, tol=1e-4):
        self.alpha, self.fit_intercept, self.max_iter, self.tol = alpha, fit_intercept, max_iter, tol

    def _family_power(self):
        return 0, 1.0


class LBFGSGammaRegressor(LBFGSPoissonRegressor):
    """scikit-learn's ``GammaRegressor`` (solver "lbfgs"), as
    LBFGSPoissonRegressor with the half Gamma deviance.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def _family_power(self):
        return 1, 2.0


class LBFGSTweedieRegressor(_LBFGSGLM):
    """scikit-learn's ``TweedieRegressor`` (solver "lbfgs"): ``power`` 0
    with the identity link (the default), or a power of 1 or more with
    the log link, as link="auto" chooses.

    Attributes after fit: coef_, intercept_, n_iter_.
    """

    def __init__(self, *, power=0.0, alpha=1.0, fit_intercept=True, max_iter=100, tol=1e-4):
        self.power, self.alpha, self.fit_intercept = power, alpha, fit_intercept
        self.max_iter, self.tol = max_iter, tol

    def _family_power(self):
        if self.power == 0:
            return 3, 0.0
        if self.power < 1:
            raise ValueError("power is 0 or at least 1 here")
        return 2, float(self.power)


class LBFGSHuberRegressor(Tagged, RegressorMixin, BaseEstimator):
    """The Huber regressor, scikit-learn's ``HuberRegressor`` translated
    whole (``examples/kernel-only/huber.scm`` over ``lbfgs.scm``): its
    _huber_loss_and_gradient over the weights, the intercept and the
    scale, minimised by L-BFGS-B with the scale bounded below by 10 eps
    (the generalized Cauchy point and the subspace step for that one
    bound, as L-BFGS-B takes them), scipy's defaults otherwise.  X w
    and X'c are dgemv where a CBLAS links.  Same iterations and
    coefficients as scikit-learn to rounding.

    Attributes after fit: coef_, intercept_, scale_, n_iter_, outliers_.
    """

    def __init__(self, *, epsilon=1.35, alpha=1e-4, max_iter=100, tol=1e-5,
                 fit_intercept=True):
        self.epsilon, self.alpha, self.max_iter, self.tol = epsilon, alpha, max_iter, tol
        self.fit_intercept = fit_intercept

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        coef = np.zeros(p + 2)
        coef[-1] = 1.0
        out = np.zeros(2)
        it = _gpu_or_cpu(n * p, getattr(self, "backend", None)).huber(
            X, y, coef, out, float(self.epsilon), float(self.alpha), int(self.max_iter),
            float(self.tol), 1 if self.fit_intercept else 0, n, p)
        self.coef_ = coef[:p].copy()
        self.intercept_ = float(coef[p])
        self.scale_ = float(coef[p + 1])
        self.n_iter_ = min(it, self.max_iter)
        _lbfgs_cap(self.n_iter_, self.max_iter)
        self.outliers_ = np.abs(y - X @ self.coef_ - self.intercept_) > self.scale_ * self.epsilon
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_
