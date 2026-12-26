# ctypes loader for libclassifiers.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in.  One the translated function writes must
# already be contiguous and of that dtype: the writes go to it.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_classifier_lib as _load_classifier_lib

_lib = _load_classifier_lib()

def _written(a, dtype, name):
    if not (isinstance(a, np.ndarray) and a.dtype == dtype
            and a.flags.c_contiguous and a.flags.writeable):
        raise TypeError(name + " is written in place: pass a writeable, contiguous "
                        + np.dtype(dtype).name + " array")
    return a

_lib.scm2cpp_svm_liblinear.restype = ctypes.c_int64
_lib.scm2cpp_svm_liblinear.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def svm_liblinear(x, y, w, alpha, xnorm, cost, iters, tol, seed, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    w = _written(w, np.float64, "w")
    alpha = _written(alpha, np.float64, "alpha")
    xnorm = _written(xnorm, np.float64, "xnorm")
    return _lib.scm2cpp_svm_liblinear(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xnorm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, iters, tol, seed, n, p)

_lib.scm2cpp_svm_smo.restype = ctypes.c_int64
_lib.scm2cpp_svm_smo.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def svm_smo(k, y, alpha, rho, cost, iters, eps, n):
    k = np.ascontiguousarray(k, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    alpha = _written(alpha, np.float64, "alpha")
    rho = _written(rho, np.float64, "rho")
    return _lib.scm2cpp_svm_smo(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, iters, eps, n)

_lib.scm2cpp_smo_solve.restype = ctypes.c_int64
_lib.scm2cpp_smo_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def smo_solve(k, y, lin, alpha, rho, cost, iters, eps, n, nk):
    k = np.ascontiguousarray(k, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    lin = np.ascontiguousarray(lin, dtype=np.float64)
    alpha = _written(alpha, np.float64, "alpha")
    rho = _written(rho, np.float64, "rho")
    assert rho.size == 1, "rho: expected 1 elements"
    return _lib.scm2cpp_smo_solve(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lin.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, iters, eps, n, nk)

_lib.scm2cpp_shrinkable_P.restype = ctypes.c_int64
_lib.scm2cpp_shrinkable_P.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64]
def shrinkable_P(yy, a, g, cost, gmax1, gmax2, t):
    yy = np.ascontiguousarray(yy, dtype=np.float64)
    a = np.ascontiguousarray(a, dtype=np.float64)
    g = np.ascontiguousarray(g, dtype=np.float64)
    return _lib.scm2cpp_shrinkable_P(yy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, gmax1, gmax2, t)

_lib.scm2cpp_swap_position.restype = ctypes.c_int64
_lib.scm2cpp_swap_position.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def swap_position(index, krow, pp, yy, a, g, gbar, qd, s, t):
    index = _written(index, np.int32, "index")
    krow = _written(krow, np.int32, "krow")
    pp = _written(pp, np.float64, "pp")
    yy = _written(yy, np.float64, "yy")
    a = _written(a, np.float64, "a")
    g = _written(g, np.float64, "g")
    gbar = _written(gbar, np.float64, "gbar")
    qd = _written(qd, np.float64, "qd")
    return _lib.scm2cpp_swap_position(index.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), krow.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), pp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), gbar.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qd.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s, t)

_lib.scm2cpp_reconstruct_gradient.restype = ctypes.c_int64
_lib.scm2cpp_reconstruct_gradient.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def reconstruct_gradient(k, krow, pp, yy, a, g, gbar, cost, active, n, nk):
    k = np.ascontiguousarray(k, dtype=np.float64)
    krow = np.ascontiguousarray(krow, dtype=np.int32)
    pp = np.ascontiguousarray(pp, dtype=np.float64)
    yy = np.ascontiguousarray(yy, dtype=np.float64)
    a = np.ascontiguousarray(a, dtype=np.float64)
    g = _written(g, np.float64, "g")
    gbar = np.ascontiguousarray(gbar, dtype=np.float64)
    return _lib.scm2cpp_reconstruct_gradient(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), krow.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), pp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), gbar.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, active, n, nk)

_lib.scm2cpp_select_working_set.restype = ctypes.c_int64
_lib.scm2cpp_select_working_set.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.POINTER(ctypes.c_int)]
def select_working_set(k, krow, yy, a, g, qd, cost, eps, active, nk, wi):
    k = np.ascontiguousarray(k, dtype=np.float64)
    krow = np.ascontiguousarray(krow, dtype=np.int32)
    yy = np.ascontiguousarray(yy, dtype=np.float64)
    a = np.ascontiguousarray(a, dtype=np.float64)
    g = np.ascontiguousarray(g, dtype=np.float64)
    qd = np.ascontiguousarray(qd, dtype=np.float64)
    wi = _written(wi, np.int32, "wi")
    assert wi.size == 2, "wi: expected 2 elements"
    return _lib.scm2cpp_select_working_set(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), krow.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), yy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qd.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, eps, active, nk, wi.ctypes.data_as(ctypes.POINTER(ctypes.c_int)))

_lib.scm2cpp_svr_smo.restype = ctypes.c_int64
_lib.scm2cpp_svr_smo.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def svr_smo(k, z, beta, rho, cost, epsilon, iters, eps, n):
    k = np.ascontiguousarray(k, dtype=np.float64)
    z = np.ascontiguousarray(z, dtype=np.float64)
    beta = _written(beta, np.float64, "beta")
    rho = _written(rho, np.float64, "rho")
    return _lib.scm2cpp_svr_smo(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), beta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, epsilon, iters, eps, n)

_lib.scm2cpp_rbf_from_products.restype = ctypes.c_int64
_lib.scm2cpp_rbf_from_products.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def rbf_from_products(g, sa, sb, gamma, na, nb):
    g = _written(g, np.float64, "g")
    sa = np.ascontiguousarray(sa, dtype=np.float64)
    sb = np.ascontiguousarray(sb, dtype=np.float64)
    return _lib.scm2cpp_rbf_from_products(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sa.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), gamma, na, nb)

_lib.scm2cpp_logistic_l1.restype = ctypes.c_int64
_lib.scm2cpp_logistic_l1.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def logistic_l1(x, y, w, cost, tol, maxnewton, seed, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    w = _written(w, np.float64, "w")
    return _lib.scm2cpp_logistic_l1(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, tol, maxnewton, seed, n, p)

_lib.scm2cpp_svr_liblinear.restype = ctypes.c_int64
_lib.scm2cpp_svr_liblinear.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def svr_liblinear(x, y, w, beta, xnorm, cost, epsilon, iters, tol, seed, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    w = _written(w, np.float64, "w")
    beta = _written(beta, np.float64, "beta")
    xnorm = _written(xnorm, np.float64, "xnorm")
    return _lib.scm2cpp_svr_liblinear(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), beta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xnorm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, epsilon, iters, tol, seed, n, p)

_lib.scm2cpp_ols_rows.restype = ctypes.c_double
_lib.scm2cpp_ols_rows.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def ols_rows(x, y, rows, m, w, g, c, l, z, xm, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    rows = np.ascontiguousarray(rows, dtype=np.int32)
    w = _written(w, np.float64, "w")
    g = _written(g, np.float64, "g")
    c = _written(c, np.float64, "c")
    l = _written(l, np.float64, "l")
    z = _written(z, np.float64, "z")
    xm = _written(xm, np.float64, "xm")
    return _lib.scm2cpp_ols_rows(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rows.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), m, w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p)

_lib.scm2cpp_ransac.restype = ctypes.c_int64
_lib.scm2cpp_ransac.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def ransac(x, y, subsets, coef, mask, out, maxtrials, minsamples, thresh, stopprob, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    subsets = np.ascontiguousarray(subsets, dtype=np.int32)
    coef = _written(coef, np.float64, "coef")
    mask = _written(mask, np.float64, "mask")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_ransac(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), subsets.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mask.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), maxtrials, minsamples, thresh, stopprob, n, p)

_lib.scm2cpp_sgd_loss.restype = ctypes.c_double
_lib.scm2cpp_sgd_loss.argtypes = [ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double]
def sgd_loss(loss, y, p, epsilon):
    return _lib.scm2cpp_sgd_loss(loss, y, p, epsilon)

_lib.scm2cpp_sgd_grad.restype = ctypes.c_double
_lib.scm2cpp_sgd_grad.argtypes = [ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double]
def sgd_grad(loss, y, p, epsilon):
    return _lib.scm2cpp_sgd_grad(loss, y, p, epsilon)

_lib.scm2cpp_sgd.restype = ctypes.c_int64
_lib.scm2cpp_sgd.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def sgd(x, y, w, out, loss, lr, pen, alpha, eta0, powert, epsilon, maxiter, tol, niternochange, fitint, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    w = _written(w, np.float64, "w")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_sgd(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), loss, lr, pen, alpha, eta0, powert, epsilon, maxiter, tol, niternochange, fitint, n, p)

_lib.scm2cpp_sgd_min.restype = ctypes.c_double
_lib.scm2cpp_sgd_min.argtypes = [ctypes.c_double, ctypes.c_double]
def sgd_min(a, b):
    return _lib.scm2cpp_sgd_min(a, b)

_lib.scm2cpp_min_pos.restype = ctypes.c_double
_lib.scm2cpp_min_pos.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def min_pos(v, m):
    v = np.ascontiguousarray(v, dtype=np.float64)
    return _lib.scm2cpp_min_pos(v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_round_even.restype = ctypes.c_double
_lib.scm2cpp_round_even.argtypes = [ctypes.c_double]
def round_even(y):
    return _lib.scm2cpp_round_even(y)

_lib.scm2cpp_cholesky_delete.restype = ctypes.c_int64
_lib.scm2cpp_cholesky_delete.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def cholesky_delete(l, go, n, k):
    l = _written(l, np.float64, "l")
    return _lib.scm2cpp_cholesky_delete(l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), go, n, k)

_lib.scm2cpp_swap_rc.restype = ctypes.c_int64
_lib.scm2cpp_swap_rc.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def swap_rc(g, a, b, p):
    g = _written(g, np.float64, "g")
    return _lib.scm2cpp_swap_rc(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a, b, p)

_lib.scm2cpp_lars.restype = ctypes.c_int64
_lib.scm2cpp_lars.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def lars(g, cov, coef, path, alphas, rec, nsamples, alphamin, method, maxiter, eps, p):
    g = _written(g, np.float64, "g")
    cov = np.ascontiguousarray(cov, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    path = _written(path, np.float64, "path")
    alphas = _written(alphas, np.float64, "alphas")
    return _lib.scm2cpp_lars(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cov.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), path.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alphas.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rec, nsamples, alphamin, method, maxiter, eps, p)

_lib.scm2cpp_svm_l1.restype = ctypes.c_int64
_lib.scm2cpp_svm_l1.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def svm_l1(x, y, w, cost, tol, maxiter, seed, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    w = _written(w, np.float64, "w")
    return _lib.scm2cpp_svm_l1(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cost, tol, maxiter, seed, n, p)

_lib.scm2cpp_svm_l1_abs.restype = ctypes.c_double
_lib.scm2cpp_svm_l1_abs.argtypes = [ctypes.c_double]
def svm_l1_abs(a):
    return _lib.scm2cpp_svm_l1_abs(a)

_lib.scm2cpp_eig_hypot.restype = ctypes.c_double
_lib.scm2cpp_eig_hypot.argtypes = [ctypes.c_double, ctypes.c_double]
def eig_hypot(a, b):
    return _lib.scm2cpp_eig_hypot(a, b)

_lib.scm2cpp_sym_eigen.restype = ctypes.c_int64
_lib.scm2cpp_sym_eigen.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def sym_eigen(a, v, ev, e, m):
    a = _written(a, np.float64, "a")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    return _lib.scm2cpp_sym_eigen(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_eig_abs.restype = ctypes.c_double
_lib.scm2cpp_eig_abs.argtypes = [ctypes.c_double]
def eig_abs(a):
    return _lib.scm2cpp_eig_abs(a)

_lib.scm2cpp_eig_order.restype = ctypes.c_int64
_lib.scm2cpp_eig_order.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.c_int64]
def eig_order(ev, ord, m):
    ev = np.ascontiguousarray(ev, dtype=np.float64)
    ord = _written(ord, np.int32, "ord")
    return _lib.scm2cpp_eig_order(ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ord.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), m)

_lib.scm2cpp_sym_eigen_top.restype = ctypes.c_int64
_lib.scm2cpp_sym_eigen_top.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def sym_eigen_top(a, v, ev, e, m, k):
    a = _written(a, np.float64, "a")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    return _lib.scm2cpp_sym_eigen_top(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, k)

_lib.scm2cpp_sym_eigen_gen.restype = ctypes.c_int64
_lib.scm2cpp_sym_eigen_gen.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def sym_eigen_gen(a, b, v, ev, e, m):
    a = _written(a, np.float64, "a")
    b = _written(b, np.float64, "b")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    return _lib.scm2cpp_sym_eigen_gen(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_ts_minnorm.restype = ctypes.c_int64
_lib.scm2cpp_ts_minnorm.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ts_minnorm(x, y, idx, w, aa, v, ev, e, ab, s, ns, fitint, p, d):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    w = _written(w, np.float64, "w")
    aa = _written(aa, np.float64, "aa")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    ab = _written(ab, np.float64, "ab")
    return _lib.scm2cpp_ts_minnorm(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), aa.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ab.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s, ns, fitint, p, d)

_lib.scm2cpp_ts_fit.restype = ctypes.c_int64
_lib.scm2cpp_ts_fit.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ts_fit(x, y, idx, w, a, b, aa, v, ev, e, ab, s, ns, fitint, p, d):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    w = _written(w, np.float64, "w")
    a = _written(a, np.float64, "a")
    b = _written(b, np.float64, "b")
    aa = _written(aa, np.float64, "aa")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    ab = _written(ab, np.float64, "ab")
    return _lib.scm2cpp_ts_fit(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), aa.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ab.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s, ns, fitint, p, d)

_lib.scm2cpp_ts_abs.restype = ctypes.c_double
_lib.scm2cpp_ts_abs.argtypes = [ctypes.c_double]
def ts_abs(v):
    return _lib.scm2cpp_ts_abs(v)

_lib.scm2cpp_theilsen.restype = ctypes.c_int64
_lib.scm2cpp_theilsen.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def theilsen(x, y, idx, w, coef, nsub, ns, fitint, maxiter, tol, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    w = _written(w, np.float64, "w")
    coef = _written(coef, np.float64, "coef")
    return _lib.scm2cpp_theilsen(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nsub, ns, fitint, maxiter, tol, p)

