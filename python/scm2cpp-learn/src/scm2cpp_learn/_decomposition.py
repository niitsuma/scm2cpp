"""Matrix factorizations: NMF, PCA, kernel PCA, truncated SVD, factor
analysis and ICA.
"""
import warnings

import numpy as np

from ._backends import nmf_backend, _accel, _gpu_or_cpu, _gramops_kernels, _library
from ._common import _convergence_warning, _warn_at_cap
from ._compat import (BaseEstimator, Tagged, TransformerMixin, as_csr, check_is_fitted,
                      fit_x, pred_x, _issparse)
from ._libfind import gramops_backend
from ._numerics import _covariance, _dot, _gram, _sparse_gram, _sparse_mean


class CDNMF(Tagged, TransformerMixin, BaseEstimator):
    """Non-negative matrix factorization by coordinate descent, the
    translator's derivation end to end.

    ``examples/kernel-only/nmf-cd.scm`` writes scikit-learn's
    NMF(solver="cd") iteration the plain way, with the residual
    R = X - W H: each half step sweeps the coordinates of one factor and
    moves R along the other.  ``--derive`` turns that half step into
    scikit-learn's own form -- the memo X H' - W H H' over the hoisted
    Gram H H', with R never formed -- and ``--blas`` / ``--cublas`` hand
    the products to (cu)BLAS.  Nothing of the Gram form is written by
    hand.  The iteration, the stopping rule (the projected-gradient
    violation down to ``tol`` times the first iteration's) and the
    result are scikit-learn's with Frobenius loss, no regularization and
    no shuffling.

    ``init`` is "random" (scikit-learn's: |N(0, 1)| scaled by
    sqrt(mean(X) / k), H drawn before W, from ``random_state``) or
    "custom" (W and H given to fit_transform).  scikit-learn's default
    "nndsvda" is not offered; pass "custom" with its W and H for an
    exact comparison.  ``backend`` is "cublas", "blas" or "loops", or
    None for the best built (``nmf_backend()``).

    ``transform`` solves for W with H fixed by the same coordinate
    descent (scikit-learn's NMF.transform), in numpy.

    Attributes after fit: components_ (H, k x p), n_components_, n_iter_,
    reconstruction_err_ (||X - W H||_F).
    """
    _positive_X = True

    def __init__(self, n_components=None, *, init="random", tol=1e-4, max_iter=200,
                 random_state=None, backend=None):
        self.n_components = n_components
        self.init, self.tol, self.max_iter = init, tol, max_iter
        self.random_state = random_state
        self.backend = backend

    def _lib(self):
        return _library("nmf_" + (self.backend or nmf_backend()))

    def fit_transform(self, X, y=None, W=None, H=None):
        X = fit_x(self, X)
        if X.min() < 0:
            raise ValueError("Negative values in data passed to CDNMF (input X)")
        n, p = X.shape
        k = p if self.n_components is None else int(self.n_components)
        if k < 1:
            raise ValueError(f"n_components must be at least 1, got {self.n_components!r}")
        if self.init == "custom":
            if W is None or H is None:
                raise ValueError('init="custom" needs W and H')
            W = np.array(W, dtype=np.float64, copy=True)
            H = np.array(H, dtype=np.float64)
        elif self.init == "random":
            rng = np.random.RandomState(self.random_state)
            avg = np.sqrt(X.mean() / k)
            H = np.abs(avg * rng.standard_normal(size=(k, p)))
            W = np.abs(avg * rng.standard_normal(size=(n, k)))
        else:
            raise ValueError(f"init {self.init!r}: expected 'random' or 'custom'")
        W = np.ascontiguousarray(W)
        HT = np.ascontiguousarray(H.T)
        XT = np.ascontiguousarray(X.T)
        self.n_iter_ = self._lib().nmf(X, XT, W, HT, int(self.max_iter), float(self.tol),
                                       n, p, k)
        if float(self.tol) > 0:
            _warn_at_cap(self.n_iter_, self.max_iter, "Maximum number of iterations %d reached. "
                         "Increase it to improve convergence." % self.max_iter)
        self.components_ = np.ascontiguousarray(HT.T)
        self.n_components_ = k
        self.reconstruction_err_ = float(np.linalg.norm(X - W @ self.components_))
        return W

    def fit(self, X, y=None, W=None, H=None):
        self.fit_transform(X, W=W, H=H)
        return self

    def transform(self, X):
        X = pred_x(self, X)
        if X.min() < 0:
            raise ValueError("Negative values in data passed to CDNMF (input X)")
        H = self.components_
        k = H.shape[0]
        HHt = H @ H.T
        XHt = X @ H.T
        avg = np.sqrt(X.mean() / k) if X.size else 0.0
        W = np.full((X.shape[0], k), avg)
        tol = float(self.tol)
        # the half step of the fit on W alone, H fixed; the stop on the
        # projected gradient, measured against the first sweep's, as there
        first = None
        for _ in range(int(self.max_iter)):
            viol = 0.0
            for j in range(k):
                if HHt[j, j] <= 0.0:
                    continue
                grad = W @ HHt[:, j] - XHt[:, j]
                pg = np.where(W[:, j] == 0.0, np.minimum(grad, 0.0), grad)
                viol += float(np.abs(pg).sum())
                W[:, j] = np.maximum(W[:, j] - grad / HHt[j, j], 0.0)
            if first is None:
                first = viol
            if first == 0.0 or viol / first <= tol:
                break
        return W


class CovPCA(Tagged, TransformerMixin, BaseEstimator):
    """PCA through the covariance's eigenvectors, scikit-learn's
    ``PCA(svd_solver="covariance_eigh")`` -- what its "auto" picks for a
    tall design (p <= 1000, n >= 10 p) -- translated whole
    (``examples/kernel-only/pca.scm``: X'X by dsyrk where a CBLAS links,
    the eigenproblem by sym-eigen.scm -- which the BLAS build hands to
    LAPACK's dsyevd, as numpy's eigh does, and the loop build runs as
    Householder reduction and QL iteration in the subset -- and
    svd_flip's signs).  The BLAS build is level with scikit-learn on one
    core at 50,000 x 500 and with sklearnex on twenty; the loop build's
    eigensolver falls behind LAPACK's from about a hundred features.

    Attributes after fit: components_, explained_variance_,
    explained_variance_ratio_, singular_values_, mean_, noise_variance_,
    n_components_.
    """

    def __init__(self, n_components=None, *, backend=None):
        self.n_components, self.backend = n_components, backend

    def fit(self, X, y=None):
        X = fit_x(self, X)
        n, p = X.shape
        if self.n_components is not None and not 0 <= int(self.n_components) <= min(n, p):
            raise ValueError(f"n_components={self.n_components!r} must be between 0 and "
                             f"min(n_samples, n_features)={min(n, p)}")
        comps = np.zeros((p, p)); ev = np.zeros(p); sv = np.zeros(p); mean = np.zeros(p)
        # the device forms the covariance faster, but its build keeps
        # sym-eigen.scm's eigensolver; where the CPU build has LAPACK's
        # (gramops "blas") that is the faster whole, so the device is
        # taken by default only without it
        dev = self.backend == "cublas" or (self.backend is None and gramops_backend() != "blas")
        lib = _accel(float(n) * p * p) if dev else None
        (lib or _gramops_kernels()).pca(X, comps, ev, sv, mean, n, p)
        k = min(n, p) if self.n_components is None else int(self.n_components)
        self.n_components_ = k
        self.mean_ = mean
        self.components_ = comps[:k].copy()
        self.explained_variance_ = ev[:k].copy()
        tot = ev.sum()
        self.explained_variance_ratio_ = ev[:k] / tot if tot > 0 else np.zeros(k)
        self.singular_values_ = sv[:k].copy()
        self.noise_variance_ = float(ev[k:].mean()) if k < min(n, p) else 0.0
        return self

    def transform(self, X):
        return (pred_x(self, X) - self.mean_) @ self.components_.T

    def fit_transform(self, X, y=None):
        return self.fit(X).transform(X)


_KPCA_KERNELS = {"linear": 0, "rbf": 1, "poly": 2, "sigmoid": 3, "cosine": 4}


def _psd_eigenvalues(vals):
    # scikit-learn's _check_psd_eigenvalues (double precision): refuse
    # a matrix far from PSD, zero the small negative and positive noise
    vals = np.array(vals, dtype=np.float64)
    top = vals.max() if vals.size else 0.0
    if top < 0:
        raise ValueError(f"All eigenvalues are negative (maximum is {top:g}). Either the "
                         "matrix is not PSD, or there was an issue while computing the "
                         "eigendecomposition of the matrix.")
    low = vals.min() if vals.size else 0.0
    if low < -1e-5 * top and low < -1e-10:
        raise ValueError(f"There are significant negative eigenvalues ({-low / top:g} of the "
                         "maximum positive). Either the matrix is not PSD, or there was an "
                         "issue while computing the eigendecomposition of the matrix.")
    vals[vals < 0] = 0.0
    vals[vals < 1e-12 * top] = 0.0
    return vals


class GramKernelPCA(Tagged, TransformerMixin, BaseEstimator):
    """scikit-learn's ``KernelPCA``: the kernel matrix (linear, rbf,
    poly, sigmoid, cosine or precomputed), centred in feature space, its
    largest eigenpairs with svd_flip's signs (``examples/kernel-only/
    kernel-pca.scm``).  Three routes to the eigenpairs:

    - the linear kernel with n_components <= p < n: through Xc'Xc
      (p x p, X'X by dsyrk), O(n p^2) instead of the n x n matrix;
    - a few pairs of a large matrix (``eigen_solver="auto"``, where
      scikit-learn takes ARPACK, and ``"subspace"``): subspace iteration
      whose product is a dgemm, stopped when every residual
      |K u - lam u| is under ``tol`` (1e-12 for 0) of the largest value,
      the dense route when it does not converge in ``max_iter`` steps;
    - otherwise dense: LAPACK's dsyevr over the wanted index range, as
      scipy's eigh(subset_by_index) that scikit-learn calls.

    No inverse transform.  Attributes after fit: eigenvalues_,
    eigenvectors_, X_fit_, gamma_, n_iter_ (the subspace steps, 1 for a
    direct solve), n_features_in_.
    """

    def __init__(self, n_components=None, *, kernel="linear", gamma=None, degree=3, coef0=1,
                 eigen_solver="auto", tol=0, max_iter=None, remove_zero_eig=False,
                 random_state=None):
        self.n_components, self.kernel, self.gamma = n_components, kernel, gamma
        self.degree, self.coef0, self.eigen_solver = degree, coef0, eigen_solver
        self.tol, self.max_iter, self.remove_zero_eig = tol, max_iter, remove_zero_eig
        self.random_state = random_state

    def _kernel(self, A, B):
        k = _gramops_kernels()
        if B is None:
            K = np.zeros((A.shape[0], A.shape[0]))
            k.kpca_kernel_self(A, K, self._kind, self.gamma_, float(self.degree),
                               float(self.coef0), A.shape[0], A.shape[1])
        else:
            K = np.zeros((A.shape[0], B.shape[0]))
            k.kpca_kernel(A, B, K, self._kind, self.gamma_, float(self.degree),
                          float(self.coef0), A.shape[0], B.shape[0], A.shape[1])
        return K

    def fit(self, X, y=None):
        X = fit_x(self, X)
        n, p = X.shape
        if self.kernel != "precomputed" and self.kernel not in _KPCA_KERNELS:
            raise ValueError(f"kernel={self.kernel!r}: expected one of "
                             f"{sorted(_KPCA_KERNELS) + ['precomputed']}")
        if self.eigen_solver not in ("auto", "dense", "subspace"):
            raise ValueError(f"eigen_solver={self.eigen_solver!r}: expected 'auto', 'dense' "
                             "or 'subspace'")
        if self.n_components is not None and int(self.n_components) < 1:
            raise ValueError(f"n_components={self.n_components!r} must be at least 1")
        if self.kernel == "precomputed" and n != p:
            raise ValueError(f"precomputed kernel is {n} x {p}; expected a square matrix")
        self._kind = _KPCA_KERNELS.get(self.kernel, -1)
        self.gamma_ = 1.0 / p if self.gamma is None else float(self.gamma)
        c = n if self.n_components is None else min(n, int(self.n_components))
        k = _gramops_kernels()
        vecs, vals = np.zeros((n, c)), np.zeros(c)
        m = np.zeros(n + 1)
        self.n_iter_ = 1
        if self.kernel == "linear" and c <= p < n:
            xm = X.mean(axis=0)
            G = _gram(X)
            nm2 = n * xm * xm
            if np.all(np.diagonal(G) - nm2 > 1e-4 * nm2):
                G -= np.outer(xm, n * xm)
                Xs, xs = X, xm
            else:
                Xs, xs = np.ascontiguousarray(X - xm), np.zeros(p)
                G = _gram(Xs)
            k.kpca_linear(Xs, xs, np.ascontiguousarray(G), vecs, vals, n, p, c)
            # KernelCenterer's statistics of K = X X', for transform
            m[:n] = X @ xm
            m[n] = float(xm @ xm)
        else:
            K = np.array(X, dtype=np.float64, order="C") if self.kernel == "precomputed" \
                else self._kernel(X, None)
            k.kpca_centre(K, m, n)
            # c + 25 columns: on an rbf kernel whose leading values fall
            # slowly (0.92 of the first by the fifth), 13 took 235 steps
            # to 1e-12 and 30 took 15
            b = min(n, max(2 * c, c + 25))
            # where scikit-learn's "auto" takes ARPACK; for 50 components
            # of 3,000 the 100 columns lost to dsyevr (6.2 s to 3.6 s)
            sub = self.eigen_solver == "subspace" or (
                self.eigen_solver == "auto" and n > 200 and c < 10)
            done = False
            if sub and b < n:
                rs = self.random_state
                rng = rs if isinstance(rs, np.random.RandomState) else \
                    np.random.RandomState(0 if rs is None else int(rs))
                Q = rng.standard_normal((n, b))
                tol = float(self.tol) if float(self.tol) > 0 else 1e-12
                it = 1000 if self.max_iter is None else int(self.max_iter)
                steps = k.kpca_top_subspace(K, Q, vecs, vals, n, b, c, tol, it)
                done = steps >= 0
                if done:
                    self.n_iter_ = steps
            if not done:
                k.kpca_top_dense(K, vecs, vals, n, c)
        vals = _psd_eigenvalues(vals)
        if self.remove_zero_eig or self.n_components is None:
            keep = vals > 0
            vecs, vals = vecs[:, keep], vals[keep]
        self.eigenvalues_ = vals
        self.eigenvectors_ = np.ascontiguousarray(vecs)
        self.X_fit_ = X
        self._m = m
        return self

    def fit_transform(self, X, y=None):
        self.fit(X)
        return self.eigenvectors_ * np.sqrt(self.eigenvalues_)

    def transform(self, X):
        X = pred_x(self, X)
        n = self.X_fit_.shape[0]
        if self.kernel == "precomputed":
            if X.shape[1] != n:
                raise ValueError(f"precomputed kernel has {X.shape[1]} columns; expected {n}")
            K = np.array(X, dtype=np.float64, order="C")
        else:
            K = self._kernel(X, self.X_fit_)
        _gramops_kernels().kpca_centre_new(K, self._m, K.shape[0], n)
        nz = self.eigenvalues_ > 0
        scaled = np.zeros_like(self.eigenvectors_)
        scaled[:, nz] = self.eigenvectors_[:, nz] / np.sqrt(self.eigenvalues_[nz])
        return K @ scaled


class GramTruncatedSVD(Tagged, TransformerMixin, BaseEstimator):
    """scikit-learn's ``TruncatedSVD`` on a dense X, through the Gram
    matrix (``examples/kernel-only/truncated-svd.scm``): the leading
    ``n_components`` pairs of X'X (n >= p; X'X by dsyrk) or of X X'
    (wide) by dsyevr over the wanted index range, the transformed data
    by one dgemm, svd_flip's signs (u_based_decision=False).

    The result is the exact truncated SVD, what ``algorithm="arpack"``
    computes; scikit-learn's default randomized solver approximates it
    (5 power iterations), so against that one the components agree to
    its approximation error.  ``algorithm``, ``n_iter``,
    ``n_oversamples``, ``power_iteration_normalizer``, ``random_state``
    and ``tol`` are taken for the interface and do not change the
    answer.  A scipy.sparse X (TruncatedSVD's usual input, latent
    semantic analysis) goes the same way: X'X (or X X') by csr-gram,
    its leading pairs by dsyevr, X V by csr-mm; no centring, as in
    scikit-learn.  The Gram is min(n, p) square, so a sparse X with
    both sides in the hundreds of thousands is beyond it.

    Attributes after fit: components_, explained_variance_,
    explained_variance_ratio_, singular_values_, n_features_in_.
    """
    _sparse = True

    def __init__(self, n_components=2, *, algorithm="randomized", n_iter=5, n_oversamples=10,
                 power_iteration_normalizer="auto", random_state=None, tol=0.0):
        self.n_components, self.algorithm, self.n_iter = n_components, algorithm, n_iter
        self.n_oversamples = n_oversamples
        self.power_iteration_normalizer = power_iteration_normalizer
        self.random_state, self.tol = random_state, tol

    def fit(self, X, y=None):
        self.fit_transform(X)
        return self

    def fit_transform(self, X, y=None):
        if self.algorithm not in ("randomized", "arpack"):
            raise ValueError(f"algorithm={self.algorithm!r}: expected 'randomized' or 'arpack'")
        X = fit_x(self, X, ensure_min_features=2)
        n, p = X.shape
        c = int(self.n_components)
        if not 1 <= c <= min(n, p):
            raise ValueError(f"n_components({c}) must be between 1 and min(n_samples, "
                             f"n_features)={min(n, p)}.")
        k = _gramops_kernels()
        V, s, Z = np.zeros((p, c)), np.zeros(c), np.zeros((n, c))
        if not _issparse(X):
            (k.tsvd_tall if n >= p else k.tsvd_wide)(X, V, s, Z, n, p, c)
            full = np.var(X, axis=0).sum()
        else:
            if n >= p:
                k.tsvd_gram(_sparse_gram(X), V, s, p, c)
                Z = _dot(X, V)
            else:
                U = np.zeros((n, c))
                k.tsvd_gram(_sparse_gram(as_csr(X.T)), U, s, n, c)
                with np.errstate(divide="ignore", invalid="ignore"):
                    V = np.where(s > 0, _dot(X, U, transpose=True) / s, 0.0)
                Z = U * s
            V, Z = np.ascontiguousarray(V), np.ascontiguousarray(Z)
            k.tsvd_flip(V, Z, n, p, c)
            m = _sparse_mean(X)
            full = float(np.sum(np.asarray(X.multiply(X).mean(axis=0)).ravel() - m * m))
        self.components_ = np.ascontiguousarray(V.T)
        self.singular_values_ = s
        self.explained_variance_ = np.var(Z, axis=0)
        self.explained_variance_ratio_ = self.explained_variance_ / full if full > 0 \
            else np.zeros(c)
        return Z

    def transform(self, X):
        check_is_fitted(self)
        X = pred_x(self, X)
        return _dot(X, self.components_.T) if _issparse(X) else X @ self.components_.T

    def inverse_transform(self, X):
        check_is_fitted(self)
        return np.asarray(X) @ self.components_


def _ortho_rotation(components, method="varimax", tol=1e-6, max_iter=100):
    # scikit-learn's decomposition._factor_analysis._ortho_rotation
    nrow, ncol = components.shape
    rotation_matrix = np.eye(ncol)
    var = 0
    for _ in range(max_iter):
        comp_rot = components @ rotation_matrix
        if method == "varimax":
            tmp = comp_rot * ((comp_rot ** 2).sum(axis=0) / nrow)
        else:
            tmp = 0
        u, s, v = np.linalg.svd(components.T @ (comp_rot ** 3 - tmp))
        rotation_matrix = u @ v
        var_new = np.sum(s)
        if var != 0 and var_new < var * (1 + tol):
            break
        var = var_new
    return (components @ rotation_matrix).T


class GramFactorAnalysis(Tagged, TransformerMixin, BaseEstimator):
    """scikit-learn's ``FactorAnalysis`` over the covariance
    (``examples/kernel-only/fa.scm``): scikit-learn takes, every
    iteration, the SVD of the n x p matrix Xc / (sqrt(psi) sqrt(n));
    its squared singular values and right singular vectors are the
    eigenpairs of D^-1 C D^-1 for C = Xc'Xc / n (formed once, by
    dsyrk) and D = diag(sqrt psi), so each iteration here is the top
    ``n_components`` eigenpairs of a p x p matrix (dsyevr) and the rows
    are read once.  The eigenproblem is exact: what
    ``svd_method="lapack"`` computes (to 1e-13 here, iterations alike);
    the default ``"randomized"`` approximates it, so against that one
    the fit agrees to its approximation.  ``iterated_power`` and
    ``random_state`` are taken for the interface.  The rows of
    ``components_`` carry scikit-learn's signs: svd_flip's under
    ``"randomized"`` (one product with X), and under ``"lapack"`` those
    of dgesdd, taken by one SVD of the n x p matrix after the last
    iteration (scikit-learn takes one every iteration).

    Attributes after fit: components_, noise_variance_, loglike_,
    n_iter_, mean_, n_features_in_.
    """

    def __init__(self, n_components=None, *, tol=1e-2, copy=True, max_iter=1000,
                 noise_variance_init=None, svd_method="randomized", iterated_power=3,
                 rotation=None, random_state=0):
        self.n_components, self.tol, self.copy, self.max_iter = n_components, tol, copy, max_iter
        self.noise_variance_init, self.svd_method = noise_variance_init, svd_method
        self.iterated_power, self.rotation, self.random_state = iterated_power, rotation, random_state

    def fit(self, X, y=None):
        if self.svd_method not in ("lapack", "randomized"):
            raise ValueError(f"svd_method={self.svd_method!r}: expected 'lapack' or 'randomized'")
        if self.rotation not in (None, "varimax", "quartimax"):
            raise ValueError(f"rotation={self.rotation!r}: expected None, 'varimax' or 'quartimax'")
        X = fit_x(self, X)
        n, p = X.shape
        c = p if self.n_components is None else int(self.n_components)
        C, self.mean_ = _covariance(X)
        var = np.diagonal(C).copy()
        if self.noise_variance_init is None:
            psi = np.ones(p)
        else:
            if len(self.noise_variance_init) != p:
                raise ValueError("noise_variance_init dimension does not with number of "
                                 "features : %d != %d" % (len(self.noise_variance_init), p))
            psi = np.array(self.noise_variance_init, dtype=np.float64)
        maxit = int(self.max_iter)
        W, ll = np.zeros((c, p)), np.zeros(max(maxit, 1))
        it = _gramops_kernels().fa_fit(np.ascontiguousarray(C), var, psi, W, ll, n, p, c,
                                       maxit, float(self.tol))
        if it > maxit:
            warnings.warn("FactorAnalysis did not converge. You might want to increase "
                          "the number of iterations.", _convergence_warning())
            it = maxit
        self._sign_like_sklearn(X, W, psi, n)
        self.components_ = W
        if self.rotation is not None:
            self.components_ = _ortho_rotation(W.T, method=self.rotation)[:c]
        self.noise_variance_ = psi
        self.loglike_ = list(ll[:it])
        self.n_iter_ = it
        return self

    def _sign_like_sklearn(self, X, W, psi, n):
        """Each row of W is defined up to sign; give it scikit-learn's.
        Row j is a positive multiple of sqrt(psi) v_j, v_j the j-th right
        singular vector of Xs = Xc / (sqrt(psi) sqrt(n)).  The randomized
        SVD signs by svd_flip on U = Xs v / s: the entry of Xc (W_j / psi)
        largest in size is positive.  The lapack one keeps what dgesdd
        returns, so take that SVD once, here, and follow its v_j."""
        if not len(W):
            return
        sq = np.sqrt(psi) + 1e-12
        Xc = X - self.mean_
        if self.svd_method == "randomized":
            U = Xc @ (W / (sq * sq)).T
            s = np.sign(U[np.argmax(np.abs(U), axis=0), np.arange(len(W))])
        else:
            _, _, Vt = np.linalg.svd(Xc / (sq * np.sqrt(n)), full_matrices=False)
            s = np.sign(np.sum(Vt[:len(W)] * (W / sq), axis=1))
        W *= np.where(s < 0, -1.0, 1.0)[:, None]

    def transform(self, X):
        check_is_fitted(self)
        X = pred_x(self, X)
        Wpsi = self.components_ / self.noise_variance_
        cov_z = np.linalg.inv(np.eye(len(self.components_)) + Wpsi @ self.components_.T)
        return ((X - self.mean_) @ Wpsi.T) @ cov_z

    def get_covariance(self):
        check_is_fitted(self)
        cov = self.components_.T @ self.components_
        cov.flat[::len(cov) + 1] += self.noise_variance_
        return cov

    def get_precision(self):
        check_is_fitted(self)
        p = self.components_.shape[1]
        if self.n_components == 0:
            return np.diag(1.0 / self.noise_variance_)
        if self.n_components == p:
            return np.linalg.inv(self.get_covariance())
        W = self.components_
        P = (W / self.noise_variance_) @ W.T
        P.flat[::len(P) + 1] += 1.0
        P = W.T @ (np.linalg.inv(P) @ W)
        P /= self.noise_variance_[:, None]
        P /= -self.noise_variance_[None, :]
        P.flat[::len(P) + 1] += 1.0 / self.noise_variance_
        return P

    def score_samples(self, X):
        check_is_fitted(self)
        Xr = pred_x(self, X) - self.mean_
        P = self.get_precision()
        sign, logdet = np.linalg.slogdet(P)
        ll = -0.5 * (Xr * (Xr @ P)).sum(axis=1)
        ll -= 0.5 * (Xr.shape[1] * np.log(2.0 * np.pi) - (logdet if sign > 0 else -np.inf))
        return ll

    def score(self, X, y=None):
        return float(np.mean(self.score_samples(X)))


class ParallelFastICA(Tagged, TransformerMixin, BaseEstimator):
    """FastICA, scikit-learn's ``FastICA`` at its defaults translated
    whole (``examples/kernel-only/fastica.scm``: algorithm="parallel",
    fun="logcosh", whiten="unit-variance", whiten_solver="svd" -- the
    singular vectors of X' taken from the eigenvectors of X'X, signed as
    scikit-learn signs them).  The start is ``RandomState(random_state)
    .normal(size=(k, k))``, scikit-learn's draw, unless ``w_init`` is
    given; with the same start the fit is scikit-learn's to rounding.

    Attributes after fit: components_, mixing_, mean_, whitening_, n_iter_.
    """

    def __init__(self, n_components=None, *, max_iter=200, tol=1e-4, w_init=None,
                 random_state=None):
        self.n_components, self.max_iter, self.tol = n_components, max_iter, tol
        self.w_init, self.random_state = w_init, random_state

    def fit(self, X, y=None):
        X = fit_x(self, X, ensure_min_samples=2)
        n, p = X.shape
        k = min(n, p) if self.n_components is None else min(int(self.n_components), n, p)
        if self.w_init is None:
            w0 = np.random.RandomState(self.random_state).normal(size=(k, k))
        else:
            w0 = np.asarray(self.w_init, dtype=np.float64)
        w0 = np.ascontiguousarray(w0)
        self.components_ = np.zeros((k, p)); self.whitening_ = np.zeros((k, p))
        self._unmixing = np.zeros((k, k)); self.mean_ = np.zeros(p)
        self.n_iter_ = _gpu_or_cpu(n * p, getattr(self, "backend", None)).fastica(
            X, w0, self.components_, self.whitening_, self._unmixing, self.mean_,
            int(self.max_iter), float(self.tol), n, p, k)
        _warn_at_cap(self.n_iter_, self.max_iter, "FastICA did not converge. Consider increasing "
                     "tolerance or the maximum number of iterations.")
        self.mixing_ = np.linalg.pinv(self.components_)
        return self

    def transform(self, X):
        return (pred_x(self, X) - self.mean_) @ self.components_.T

    def fit_transform(self, X, y=None):
        return self.fit(X).transform(X)
