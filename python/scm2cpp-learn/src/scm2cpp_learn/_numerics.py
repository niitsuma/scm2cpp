"""The products and solves the estimators share: X'X and X'y of a dense or
a CSR design, centred without a centred copy, and the ridge solve.
"""
import os

import numpy as np

from ._backends import _accel, _gramops_kernels
from ._compat import _issparse
from ._libfind import gramops_backend


def _scale(beta):
    """What `tol` is measured against.

    An absolute test on the coefficients is a trap when the features
    are large: the Gram diagonal is then large too, every sweep moves
    each coefficient by very little, and the descent declares victory
    a long way from the solution.  Measuring the move against the size
    of the coefficients themselves makes the test mean the same thing
    at any scale, and falls back to absolute when they are still near
    zero.
    """
    m = float(np.max(np.abs(beta))) if beta.size else 0.0
    return m if m > 1.0 else 1.0


def _center(X, y, fit_intercept):
    X = np.ascontiguousarray(X, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    if fit_intercept:
        xm, ym = X.mean(axis=0), float(y.mean())
        return np.ascontiguousarray(X - xm), y - ym, xm, ym
    return X, y, np.zeros(X.shape[1]), 0.0


def _centered(X, y, fit_intercept):
    # the data the intercept-free solvers see: centred when an intercept
    # is fitted (scikit-learn's _preprocess_data), as they are otherwise
    if not fit_intercept:
        return X, y, np.zeros(X.shape[1]), np.zeros(y.shape[1:]) if y.ndim > 1 else 0.0
    xm, ym = X.mean(axis=0), y.mean(axis=0)
    return np.ascontiguousarray(X - xm), y - ym, xm, ym


# Products under this many multiply-adds go to numpy: no BLAS threads
# them, and a ctypes call to the package's library costs 10 us more than
# numpy's (a 200 x 10 GramRidge took twice as long through it)
_SMALL = 1e6


def _gram(Xc, backend=None):
    """X'X: gram.scm's gram-xx where the BLAS build is here (one dsyrk on
    every core, half the flops of numpy's X.T @ X, which is a dgemm), on
    the device for a large product when one answers, else numpy.  With
    the BLAS build the device is taken by default only from p = 4000:
    the product reads X once, so its copy to the device is most of the
    device's time, and twenty cores' dsyrk was faster up to p = 2000
    (200,000 x 200: 0.044 s against 0.096 s)."""
    n, p = Xc.shape
    if backend is None and float(n) * p * p < _SMALL:
        return np.ascontiguousarray(Xc.T @ Xc)
    blas = gramops_backend() == "blas"
    dev = backend == "cublas" or (backend is None and (not blas or p >= 4000))
    lib = _accel(float(n) * p * p) if dev else None
    if lib is None:
        if not blas:
            return np.ascontiguousarray(Xc.T @ Xc)
        lib = _gramops_kernels()
    G = np.zeros((p, p))
    lib.gram_xx(np.ascontiguousarray(Xc), G, n, p)
    return G


def _gram_xy(Xc, y):
    """X'y (y one target or several) by gram.scm's gram-xy where the BLAS
    build is here, so that the Gram-route fits run on one BLAS: numpy's
    OpenBLAS keeps its threads spinning after a call, and the next dsyrk
    of the other library then shared the cores with them (CovRidge at
    200,000 x 200 took 0.14 s for a 0.044 s product)."""
    n, p = Xc.shape
    q = 1 if y.ndim == 1 else y.shape[1]
    if gramops_backend() != "blas" or float(n) * p * q < _SMALL:
        return Xc.T @ y
    c = np.zeros((p, q))
    _gramops_kernels().gram_xy(np.ascontiguousarray(Xc), np.ascontiguousarray(y), c, n, p, q)
    return c.ravel() if y.ndim == 1 else c


def _ridge_solve(G, c, alpha):
    """(G + alpha I) b = c by gram.scm's gram-ridge-solve (LAPACK's dposv in the
    BLAS build), c one column or several; None when the factor breaks
    down (alpha 0 on a singular G), for the caller's least squares.  In
    the package's library rather than numpy's for the reason _gram_xy
    gives: numpy's solve between two dsyrk calls cost the next one half
    its speed.  (Until 0.17 this was rfe.scm's Cholesky in loops, 3.7x
    numpy's solve at p = 200.)"""
    p = G.shape[0]
    cols = np.array(c.reshape(p, -1), dtype=np.float64, order="C")
    if _gramops_kernels().gram_ridge_solve(np.ascontiguousarray(G, dtype=np.float64), cols,
                                           float(alpha), p, cols.shape[1]) != 0:
        return None
    return cols.ravel() if c.ndim == 1 else cols


def _centered_gram(X, y, fit_intercept):
    """(Xc'Xc, Xc'yc, xm, ym) for the centred data Xc, yc, without
    forming Xc: X'X - n xm xm' and X'y - n xm ym, which saves the copy
    of X (as long as the Gram product itself on 20000 x 200 rows, where
    it took the intercept from free to twice the fit).  The correction
    cancels digits when a column's mean is large against its spread,
    about (mean / sd)^2 ulps, so a column with mean over 100 sd (or no
    spread at all) sends the whole fit through the centred copy.  A
    sparse X (CSR) takes the correction always -- centring would fill
    it in -- with X'X by csr-gram and X'y by csr-mm."""
    n = X.shape[0]
    if _issparse(X):
        G, c = _sparse_gram(X), _dot(X, y, transpose=True)
        if not fit_intercept:
            return G, c, np.zeros(X.shape[1]), np.zeros(y.shape[1:]) if y.ndim > 1 else 0.0
        xm, ym = _sparse_mean(X), y.mean(axis=0)
        G -= np.outer(xm, n * xm)
        c -= np.multiply.outer(n * xm, ym)
        return G, c, xm, ym
    G, c = _gram(X), _gram_xy(X, y)
    if not fit_intercept:
        return G, c, np.zeros(X.shape[1]), np.zeros(y.shape[1:]) if y.ndim > 1 else 0.0
    xm, ym = X.mean(axis=0), y.mean(axis=0)
    nm2 = n * xm * xm
    if np.all(np.diagonal(G) - nm2 > 1e-4 * nm2):
        G -= np.outer(xm, n * xm)
        c -= np.multiply.outer(n * xm, ym)
        return G, c, xm, ym
    Xc, yc = np.ascontiguousarray(X - xm), y - ym
    return Xc.T @ Xc, Xc.T @ yc, xm, ym


def _covariance(X):
    """(Xc'Xc / n, column means) from X'X less n m m', the centred copy
    only when a column's mean dwarfs its spread (_centered_gram's rule)."""
    n = X.shape[0]
    xm = X.mean(axis=0)
    G = _gram(X)
    nm2 = n * xm * xm
    if np.all(np.diagonal(G) - nm2 > 1e-4 * nm2):
        G -= np.outer(xm, n * xm)
    else:
        G = _gram(np.ascontiguousarray(X - xm))
    return G / n, xm


def _threads():
    # the threads the sparse Gram splits into: OMP_NUM_THREADS, else every core
    try:
        t = int(os.environ.get("OMP_NUM_THREADS", ""))
        if t > 0:
            return t
    except ValueError:
        pass
    return os.cpu_count() or 1


def _sparse_gram(X):
    """X'X (p x p) for a CSR X by sparse.scm's csr-gram: the rows in
    order, each row's outer product into the upper triangle.  Blocks of
    rows of equal work (sum nnz_i^2) run on threads (ctypes lets go of
    the GIL), each into its own G -- as many as fit in about 1 GB -- and
    the G's are summed, then the triangle mirrored.  (Walking the
    columns instead, each into its own row of one G, visited every row
    once per entry from anywhere in memory: 12x slower on one core at
    200,000 x 200, 5% dense, where this takes 0.025 s and scipy's
    X.T @ X 0.26 s.)"""
    from concurrent.futures import ThreadPoolExecutor
    n, p = X.shape
    G = np.zeros((p, p))
    if p == 0 or X.nnz == 0:
        return G
    rp, ci, v = X.indptr, X.indices, X.data
    k = _gramops_kernels()
    w = np.diff(rp).astype(np.float64) ** 2
    t = max(1, min(_threads(), n, int(1e9 // (8.0 * p * p)), int(w.sum() // 1e6) + 1))
    cuts = [0] + list(np.searchsorted(np.cumsum(w), w.sum() * np.arange(1, t) / t) + 1) + [n]
    blocks = sorted({(int(a), int(b)) for a, b in zip(cuts[:-1], cuts[1:]) if b > a})
    Gs = [G] + [np.zeros((p, p)) for _ in blocks[1:]]
    run = lambda j: k.csr_gram(rp, ci, v, Gs[j], p, blocks[j][0], blocks[j][1])
    if len(blocks) == 1:
        run(0)
    else:
        with ThreadPoolExecutor(len(blocks)) as ex:
            list(ex.map(run, range(len(blocks))))
        for H in Gs[1:]:
            G += H
    low = np.tril_indices(p, -1)
    G[low] = G.T[low]
    return G


def _dot(X, B, transpose=False):
    """X B (or X'B) for a CSR X and a dense B (1-D or 2-D) by sparse.scm's
    csr-mm, rows in parallel; scipy's product below a small size."""
    m = X.shape[1] if transpose else X.shape[0]
    B2 = np.ascontiguousarray(np.asarray(B, dtype=np.float64).reshape(X.shape[0 if transpose else 1], -1))
    if float(X.nnz) * B2.shape[1] < _SMALL:
        out = np.asarray((X.T if transpose else X) @ B2)
    else:
        A = X.tocsc() if transpose else X
        out = np.zeros((m, B2.shape[1]))
        _gramops_kernels().csr_mm(np.ascontiguousarray(A.indptr, dtype=np.int64),
                                  np.ascontiguousarray(A.indices, dtype=np.int32),
                                  np.ascontiguousarray(A.data, dtype=np.float64),
                                  B2, out, m, B2.shape[1])
    return out.ravel() if np.ndim(B) == 1 else out


def _sparse_mean(X):
    return np.asarray(X.mean(axis=0)).ravel()
