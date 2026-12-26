"""Gaussian mixtures by expectation maximization."""
import warnings

import numpy as np

from ._backends import _gpu_or_cpu
from ._common import _convergence_warning
from ._compat import BaseEstimator, DensityMixin, Tagged, fit_x, pred_x


class EMGaussianMixture(Tagged, DensityMixin, BaseEstimator):
    """The Gaussian mixture by EM with full covariances, scikit-learn's
    ``GaussianMixture(covariance_type="full")`` translated whole
    (``examples/kernel-only/gmm.scm``): its M step (means and
    covariances by products, the Cholesky factor, the precision factor
    L^-T), its E step (the log densities through X U - mu U, a product;
    log-sum-exp; the lower bound) and its stop on the bound.  The start
    is scikit-learn's: ``init_params="kmeans"`` takes the labels of
    ``KMeans(n_init=1)`` (scikit-learn's, so it must be installed) drawn
    from ``RandomState(random_state)``, ``"random"`` uniform draws
    normalised; with the same ``random_state`` the fit is
    scikit-learn's to rounding.  One initialisation (n_init=1).

    Attributes after fit: weights_, means_, precisions_cholesky_,
    precisions_, covariances_, converged_, n_iter_, lower_bound_.
    """

    def __init__(self, n_components=1, *, tol=1e-3, reg_covar=1e-6, max_iter=100,
                 init_params="kmeans", random_state=None):
        self.n_components, self.tol, self.reg_covar = n_components, tol, reg_covar
        self.max_iter, self.init_params, self.random_state = max_iter, init_params, random_state

    def fit(self, X, y=None):
        X = fit_x(self, X, ensure_min_samples=2)
        n, p = X.shape
        k = int(self.n_components)
        if k > n:
            raise ValueError(f"Expected n_samples >= n_components but got n_components = {k}, "
                             f"n_samples = {n}")
        rs = np.random.RandomState(self.random_state)
        if self.init_params == "kmeans":
            try:
                from sklearn.cluster import KMeans
            except ImportError as e:
                raise ImportError("init_params='kmeans' runs scikit-learn's KMeans; "
                                  "install scikit-learn or pass init_params='random'") from e
            labels = KMeans(n_clusters=k, n_init=1, random_state=rs).fit(X).labels_
            resp = np.zeros((n, k))
            resp[np.arange(n), labels] = 1.0
        elif self.init_params == "random":
            resp = rs.uniform(size=(n, k))
            resp /= resp.sum(axis=1)[:, None]
        else:
            raise ValueError("init_params is 'kmeans' or 'random'")
        resp = np.ascontiguousarray(resp)
        self.weights_ = np.zeros(k)
        self.means_ = np.zeros((k, p))
        self.precisions_cholesky_ = np.zeros((k, p, p))
        labels = np.zeros(n)
        out = np.zeros(2)
        it = _gpu_or_cpu(n * p, getattr(self, "backend", None)).gmm(X, resp, self.weights_, self.means_,
                                    self.precisions_cholesky_, labels, out,
                                    int(self.max_iter), float(self.tol),
                                    float(self.reg_covar), n, p, k)
        self.n_iter_ = it
        self.lower_bound_ = float(out[0])
        self.converged_ = bool(out[1] == 1.0)
        if not self.converged_ and int(self.max_iter) > 0:
            warnings.warn("Best performing initialization did not converge. Try different init "
                          "parameters, or increase max_iter, tol, or check for degenerate data.",
                          _convergence_warning())
        self.precisions_ = np.einsum("kij,klj->kil", self.precisions_cholesky_,
                                     self.precisions_cholesky_)
        self.covariances_ = np.linalg.inv(self.precisions_)
        return self

    def _weighted_log_prob(self, X):
        X = pred_x(self, X)
        n, p = X.shape
        out = np.empty((n, len(self.weights_)))
        for c, (mu, u) in enumerate(zip(self.means_, self.precisions_cholesky_)):
            y = X @ u - mu @ u
            out[:, c] = (-0.5 * (p * np.log(2 * np.pi) + (y * y).sum(axis=1))
                         + np.log(np.diag(u)).sum() + np.log(self.weights_[c]))
        return out

    def predict_proba(self, X):
        w = self._weighted_log_prob(X)
        w -= w.max(axis=1, keepdims=True)
        e = np.exp(w)
        return e / e.sum(axis=1, keepdims=True)

    def predict(self, X):
        return np.argmax(self._weighted_log_prob(X), axis=1)

    def fit_predict(self, X, y=None):
        return self.fit(X).predict(X)

    def score_samples(self, X):
        """The log density of each row under the mixture."""
        w = self._weighted_log_prob(X)
        m = w.max(axis=1)
        return m + np.log(np.exp(w - m[:, None]).sum(axis=1))

    def score(self, X, y=None):
        """The mean log-likelihood, as GaussianMixture.score."""
        return float(self.score_samples(X).mean())
