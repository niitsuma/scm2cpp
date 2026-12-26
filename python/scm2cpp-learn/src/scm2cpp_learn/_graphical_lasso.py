"""The graphical lasso."""
import warnings

import numpy as np

from ._backends import _gramops_kernels
from ._common import _convergence_warning
from ._compat import BaseEstimator, Tagged, fit_x


class CDGraphicalLasso(Tagged, BaseEstimator):
    """The graphical lasso, scikit-learn's own algorithm translated.

    ``examples/kernel-only/graphical-lasso.scm`` is scikit-learn's
    _graphical_lasso in mode "cd" and its inner solver
    enet_coordinate_descent_gram (the gap-safe rule included), written
    out whole; ``--blas`` makes its two matrix-vector products dgemv.
    The same model and stopping rule as ``GraphicalLasso(mode="cd")``:
    ``alpha``, ``tol``, ``enet_tol``, ``max_iter`` and
    ``assume_centered`` mean what they mean there.  scikit-learn's
    ``costs_`` (the objective each iteration, a log-determinant) is not
    computed.

    Attributes after fit: covariance_, precision_, location_, n_iter_.
    """

    def __init__(self, alpha=0.01, *, tol=1e-4, enet_tol=1e-4, max_iter=100,
                 assume_centered=False):
        self.alpha, self.tol, self.enet_tol = alpha, tol, enet_tol
        self.max_iter, self.assume_centered = max_iter, assume_centered

    def fit(self, X, y=None):
        X = fit_x(self, X, ensure_min_samples=2, ensure_min_features=2)
        n, p = X.shape
        self.location_ = np.zeros(p) if self.assume_centered else X.mean(axis=0)
        Xc = X - self.location_
        emp = np.ascontiguousarray(Xc.T @ Xc / n)
        self.covariance_ = np.zeros((p, p))
        self.precision_ = np.zeros((p, p))
        self.n_iter_ = _gramops_kernels().graphical_lasso(
            emp, self.covariance_, self.precision_, float(self.alpha), int(self.max_iter),
            float(self.tol), float(self.enet_tol), p)
        if int(self.n_iter_) >= int(self.max_iter) > 0:
            # scikit-learn's test, on the dual gap at the last iterate: a fit
            # that met it in its last allowed iteration converged
            P = self.precision_
            gap = (float(np.sum(emp * P)) - p
                   + float(self.alpha) * float(np.abs(P).sum() - np.abs(np.diag(P)).sum()))
            if not abs(gap) < float(self.tol):
                warnings.warn("graphical_lasso: did not converge after %i iteration: dual "
                              "gap: %.3e" % (self.max_iter, gap), _convergence_warning())
        if not np.isfinite(self.precision_).all():
            raise FloatingPointError("the system is too ill-conditioned for this solver")
        return self
