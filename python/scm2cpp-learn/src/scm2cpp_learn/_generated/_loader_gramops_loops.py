# ctypes loader for libgramops.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in.  One the translated function writes must
# already be contiguous and of that dtype: the writes go to it.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_gramops_lib as _load_gramops_lib

_lib = _load_gramops_lib("loops")

def _written(a, dtype, name):
    if not (isinstance(a, np.ndarray) and a.dtype == dtype
            and a.flags.c_contiguous and a.flags.writeable):
        raise TypeError(name + " is written in place: pass a writeable, contiguous "
                        + np.dtype(dtype).name + " array")
    return a

_lib.scm2cpp_spd_inverse.restype = ctypes.c_int64
_lib.scm2cpp_spd_inverse.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def spd_inverse(a, inv, l, z, p):
    a = np.ascontiguousarray(a, dtype=np.float64)
    inv = _written(inv, np.float64, "inv")
    l = _written(l, np.float64, "l")
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_spd_inverse(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), inv.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p)

_lib.scm2cpp_enet_gap.restype = ctypes.c_int64
_lib.scm2cpp_enet_gap.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64]
def enet_gap(w, q, qw, xta, out, alpha, ynorm2, m):
    w = np.ascontiguousarray(w, dtype=np.float64)
    q = np.ascontiguousarray(q, dtype=np.float64)
    qw = np.ascontiguousarray(qw, dtype=np.float64)
    xta = _written(xta, np.float64, "xta")
    out = _written(out, np.float64, "out")
    assert out.size == 2, "out: expected 2 elements"
    return _lib.scm2cpp_enet_gap(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, ynorm2, m)

_lib.scm2cpp_enet_safe_rule.restype = ctypes.c_int64
_lib.scm2cpp_enet_safe_rule.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64]
def enet_safe_rule(w, qm, qw, xta, active, excl, out, alpha, m):
    w = _written(w, np.float64, "w")
    qm = np.ascontiguousarray(qm, dtype=np.float64)
    qw = _written(qw, np.float64, "qw")
    xta = np.ascontiguousarray(xta, dtype=np.float64)
    active = _written(active, np.int32, "active")
    excl = _written(excl, np.int32, "excl")
    out = np.ascontiguousarray(out, dtype=np.float64)
    assert out.size == 2, "out: expected 2 elements"
    return _lib.scm2cpp_enet_safe_rule(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), active.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), excl.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, m)

_lib.scm2cpp_enet_gram.restype = ctypes.c_int64
_lib.scm2cpp_enet_gram.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def enet_gram(w, qm, q, qw, xta, active, excl, out, alpha, maxiter, tol, m):
    w = _written(w, np.float64, "w")
    qm = np.ascontiguousarray(qm, dtype=np.float64)
    q = np.ascontiguousarray(q, dtype=np.float64)
    qw = _written(qw, np.float64, "qw")
    xta = _written(xta, np.float64, "xta")
    active = _written(active, np.int32, "active")
    excl = _written(excl, np.int32, "excl")
    out = _written(out, np.float64, "out")
    assert out.size == 2, "out: expected 2 elements"
    return _lib.scm2cpp_enet_gram(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), qw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), active.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), excl.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, maxiter, tol, m)

_lib.scm2cpp_graphical_lasso.restype = ctypes.c_int64
_lib.scm2cpp_graphical_lasso.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64]
def graphical_lasso(emp, cov, prec, alpha, maxiter, tol, enettol, p):
    emp = np.ascontiguousarray(emp, dtype=np.float64)
    cov = _written(cov, np.float64, "cov")
    prec = _written(prec, np.float64, "prec")
    return _lib.scm2cpp_graphical_lasso(emp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cov.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), prec.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, maxiter, tol, enettol, p)

_lib.scm2cpp_omp_scm.restype = ctypes.c_int64
_lib.scm2cpp_omp_scm.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def omp_scm(x, y, coef, path, rec, kmax, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    path = _written(path, np.float64, "path")
    return _lib.scm2cpp_omp_scm(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), path.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rec, kmax, n, p)

_lib.scm2cpp_logistic_fg.restype = ctypes.c_double
_lib.scm2cpp_logistic_fg.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def logistic_fg(coef, g, x, y, z, l2, multi, fitint, n, p, k):
    coef = np.ascontiguousarray(coef, dtype=np.float64)
    g = _written(g, np.float64, "g")
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_logistic_fg(coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l2, multi, fitint, n, p, k)

_lib.scm2cpp_logistic_lbfgs.restype = ctypes.c_int64
_lib.scm2cpp_logistic_lbfgs.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def logistic_lbfgs(x, y, coef, out, c, maxiter, tol, multi, fitint, n, p, k):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_logistic_lbfgs(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c, maxiter, tol, multi, fitint, n, p, k)

_lib.scm2cpp_huber_fg.restype = ctypes.c_double
_lib.scm2cpp_huber_fg.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def huber_fg(coef, g, x, y, z, epsilon, alpha, fitint, n, p):
    coef = np.ascontiguousarray(coef, dtype=np.float64)
    g = _written(g, np.float64, "g")
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_huber_fg(coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), epsilon, alpha, fitint, n, p)

_lib.scm2cpp_huber.restype = ctypes.c_int64
_lib.scm2cpp_huber.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def huber(x, y, coef, out, epsilon, alpha, maxiter, tol, fitint, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_huber(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), epsilon, alpha, maxiter, tol, fitint, n, p)

_lib.scm2cpp_glm_fg.restype = ctypes.c_double
_lib.scm2cpp_glm_fg.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def glm_fg(coef, g, x, y, z, family, power, l2, fitint, n, p):
    coef = np.ascontiguousarray(coef, dtype=np.float64)
    g = _written(g, np.float64, "g")
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_glm_fg(coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), family, power, l2, fitint, n, p)

_lib.scm2cpp_glm.restype = ctypes.c_int64
_lib.scm2cpp_glm.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def glm(x, y, coef, out, family, power, alpha, maxiter, tol, fitint, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_glm(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), family, power, alpha, maxiter, tol, fitint, n, p)

_lib.scm2cpp_lb_abs.restype = ctypes.c_double
_lib.scm2cpp_lb_abs.argtypes = [ctypes.c_double]
def lb_abs(a):
    return _lib.scm2cpp_lb_abs(a)

_lib.scm2cpp_lb_max.restype = ctypes.c_double
_lib.scm2cpp_lb_max.argtypes = [ctypes.c_double, ctypes.c_double]
def lb_max(a, b):
    return _lib.scm2cpp_lb_max(a, b)

_lib.scm2cpp_lb_min.restype = ctypes.c_double
_lib.scm2cpp_lb_min.argtypes = [ctypes.c_double, ctypes.c_double]
def lb_min(a, b):
    return _lib.scm2cpp_lb_min(a, b)

_lib.scm2cpp_lb_dcstep.restype = ctypes.c_int64
_lib.scm2cpp_lb_dcstep.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double]
def lb_dcstep(cs, fp, dp, stpmin, stpmax):
    cs = _written(cs, np.float64, "cs")
    assert cs.size == 8, "cs: expected 8 elements"
    return _lib.scm2cpp_lb_dcstep(cs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), fp, dp, stpmin, stpmax)

_lib.scm2cpp_lb_search_start.restype = ctypes.c_int64
_lib.scm2cpp_lb_search_start.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double]
def lb_search_start(ls, f, g, stp, stpmin, stpmax, ftol):
    ls = _written(ls, np.float64, "ls")
    assert ls.size == 16, "ls: expected 16 elements"
    return _lib.scm2cpp_lb_search_start(ls.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), f, g, stp, stpmin, stpmax, ftol)

_lib.scm2cpp_lb_search_step.restype = ctypes.c_int64
_lib.scm2cpp_lb_search_step.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double]
def lb_search_step(ls, cs, f, g, ftol, gtol, xtol, stpmin, stpmax):
    ls = _written(ls, np.float64, "ls")
    assert ls.size == 16, "ls: expected 16 elements"
    cs = _written(cs, np.float64, "cs")
    assert cs.size == 8, "cs: expected 8 elements"
    return _lib.scm2cpp_lb_search_step(ls.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), f, g, ftol, gtol, xtol, stpmin, stpmax)

_lib.scm2cpp_lb_dot.restype = ctypes.c_double
_lib.scm2cpp_lb_dot.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def lb_dot(a, b, nv):
    a = np.ascontiguousarray(a, dtype=np.float64)
    b = np.ascontiguousarray(b, dtype=np.float64)
    return _lib.scm2cpp_lb_dot(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nv)

_lib.scm2cpp_lb_dot_row.restype = ctypes.c_double
_lib.scm2cpp_lb_dot_row.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def lb_dot_row(mem, slot, v, nv):
    mem = np.ascontiguousarray(mem, dtype=np.float64)
    v = np.ascontiguousarray(v, dtype=np.float64)
    return _lib.scm2cpp_lb_dot_row(mem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), slot, v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nv)

_lib.scm2cpp_lb_dot_rows.restype = ctypes.c_double
_lib.scm2cpp_lb_dot_rows.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def lb_dot_rows(a, ra, b, rb, nv):
    a = np.ascontiguousarray(a, dtype=np.float64)
    b = np.ascontiguousarray(b, dtype=np.float64)
    return _lib.scm2cpp_lb_dot_rows(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ra, b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rb, nv)

_lib.scm2cpp_lb_projgr.restype = ctypes.c_double
_lib.scm2cpp_lb_projgr.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def lb_projgr(g, w, ib, lbv, nv):
    g = np.ascontiguousarray(g, dtype=np.float64)
    w = np.ascontiguousarray(w, dtype=np.float64)
    return _lib.scm2cpp_lb_projgr(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ib, lbv, nv)

_lib.scm2cpp_lb_hv.restype = ctypes.c_int64
_lib.scm2cpp_lb_hv.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lb_hv(q, smem, ymem, rho, al, theta, col, head, m, nv):
    q = _written(q, np.float64, "q")
    smem = np.ascontiguousarray(smem, dtype=np.float64)
    ymem = np.ascontiguousarray(ymem, dtype=np.float64)
    rho = np.ascontiguousarray(rho, dtype=np.float64)
    al = _written(al, np.float64, "al")
    return _lib.scm2cpp_lb_hv(q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), smem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ymem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), al.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), theta, col, head, m, nv)

_lib.scm2cpp_lb_vbv.restype = ctypes.c_double
_lib.scm2cpp_lb_vbv.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lb_vbv(v, smem, ymem, rho, bm, sb, theta, col, head, m, nv):
    v = np.ascontiguousarray(v, dtype=np.float64)
    smem = np.ascontiguousarray(smem, dtype=np.float64)
    ymem = np.ascontiguousarray(ymem, dtype=np.float64)
    rho = np.ascontiguousarray(rho, dtype=np.float64)
    bm = _written(bm, np.float64, "bm")
    sb = _written(sb, np.float64, "sb")
    return _lib.scm2cpp_lb_vbv(v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), smem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ymem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), bm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), theta, col, head, m, nv)

_lib.scm2cpp_lb_direction.restype = ctypes.c_int64
_lib.scm2cpp_lb_direction.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def lb_direction(w, g, d, q, e, smem, ymem, rho, al, bm, sb, theta, col, head, m, ib, lbv, nv):
    w = np.ascontiguousarray(w, dtype=np.float64)
    g = np.ascontiguousarray(g, dtype=np.float64)
    d = _written(d, np.float64, "d")
    q = _written(q, np.float64, "q")
    e = _written(e, np.float64, "e")
    smem = np.ascontiguousarray(smem, dtype=np.float64)
    ymem = np.ascontiguousarray(ymem, dtype=np.float64)
    rho = np.ascontiguousarray(rho, dtype=np.float64)
    al = _written(al, np.float64, "al")
    bm = _written(bm, np.float64, "bm")
    sb = _written(sb, np.float64, "sb")
    return _lib.scm2cpp_lb_direction(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), d.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), smem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ymem.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rho.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), al.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), bm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), theta, col, head, m, ib, lbv, nv)

_lib.scm2cpp_lbfgs.restype = ctypes.c_int64
_lib.scm2cpp_lbfgs.argtypes = [ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lbfgs(kind, w, x, y, aux, work, out, m, maxiter, pgtol, ftol, maxls, ib, lbv, nv, n, p, k):
    w = _written(w, np.float64, "w")
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    aux = np.ascontiguousarray(aux, dtype=np.float64)
    assert aux.size == 4, "aux: expected 4 elements"
    work = _written(work, np.float64, "work")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_lbfgs(kind, w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), aux.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), work.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, maxiter, pgtol, ftol, maxls, ib, lbv, nv, n, p, k)

_lib.scm2cpp_lbfgs_fg.restype = ctypes.c_double
_lib.scm2cpp_lbfgs_fg.argtypes = [ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lbfgs_fg(kind, w, g, x, y, aux, work, n, p, k):
    w = np.ascontiguousarray(w, dtype=np.float64)
    g = _written(g, np.float64, "g")
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    aux = np.ascontiguousarray(aux, dtype=np.float64)
    assert aux.size == 4, "aux: expected 4 elements"
    work = _written(work, np.float64, "work")
    return _lib.scm2cpp_lbfgs_fg(kind, w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), aux.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), work.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_gmm_mstep.restype = ctypes.c_int64
_lib.scm2cpp_gmm_mstep.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def gmm_mstep(x, resp, weights, means, prec, dw, cov, l, u, reg, norm, n, p, kc):
    x = np.ascontiguousarray(x, dtype=np.float64)
    resp = np.ascontiguousarray(resp, dtype=np.float64)
    weights = _written(weights, np.float64, "weights")
    means = _written(means, np.float64, "means")
    prec = _written(prec, np.float64, "prec")
    dw = _written(dw, np.float64, "dw")
    cov = _written(cov, np.float64, "cov")
    l = _written(l, np.float64, "l")
    u = _written(u, np.float64, "u")
    return _lib.scm2cpp_gmm_mstep(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), resp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), weights.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), means.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), prec.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), dw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cov.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), u.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), reg, norm, n, p, kc)

_lib.scm2cpp_gmm_estep.restype = ctypes.c_double
_lib.scm2cpp_gmm_estep.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def gmm_estep(x, resp, weights, means, prec, wlp, y, u, mu, n, p, kc):
    x = np.ascontiguousarray(x, dtype=np.float64)
    resp = _written(resp, np.float64, "resp")
    weights = np.ascontiguousarray(weights, dtype=np.float64)
    means = np.ascontiguousarray(means, dtype=np.float64)
    prec = np.ascontiguousarray(prec, dtype=np.float64)
    wlp = _written(wlp, np.float64, "wlp")
    y = _written(y, np.float64, "y")
    u = _written(u, np.float64, "u")
    mu = _written(mu, np.float64, "mu")
    return _lib.scm2cpp_gmm_estep(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), resp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), weights.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), means.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), prec.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), wlp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), u.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mu.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, kc)

_lib.scm2cpp_gmm_abs.restype = ctypes.c_double
_lib.scm2cpp_gmm_abs.argtypes = [ctypes.c_double]
def gmm_abs(a):
    return _lib.scm2cpp_gmm_abs(a)

_lib.scm2cpp_gmm.restype = ctypes.c_int64
_lib.scm2cpp_gmm.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def gmm(x, resp, weights, means, prec, labels, out, maxiter, tol, reg, n, p, kc):
    x = np.ascontiguousarray(x, dtype=np.float64)
    resp = _written(resp, np.float64, "resp")
    weights = _written(weights, np.float64, "weights")
    means = _written(means, np.float64, "means")
    prec = _written(prec, np.float64, "prec")
    labels = _written(labels, np.float64, "labels")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_gmm(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), resp.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), weights.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), means.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), prec.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), labels.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), maxiter, tol, reg, n, p, kc)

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

_lib.scm2cpp_ica_tanh.restype = ctypes.c_double
_lib.scm2cpp_ica_tanh.argtypes = [ctypes.c_double]
def ica_tanh(x):
    return _lib.scm2cpp_ica_tanh(x)

_lib.scm2cpp_ica_sym.restype = ctypes.c_int64
_lib.scm2cpp_ica_sym.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def ica_sym(w, a, v, ev, e, t, m):
    w = _written(w, np.float64, "w")
    a = _written(a, np.float64, "a")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    t = _written(t, np.float64, "t")
    return _lib.scm2cpp_ica_sym(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), t.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_fastica.restype = ctypes.c_int64
_lib.scm2cpp_fastica.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def fastica(x, winit, comps, white, unmix, mean, maxiter, tol, n, p, nc):
    x = np.ascontiguousarray(x, dtype=np.float64)
    winit = np.ascontiguousarray(winit, dtype=np.float64)
    comps = _written(comps, np.float64, "comps")
    white = _written(white, np.float64, "white")
    unmix = _written(unmix, np.float64, "unmix")
    mean = _written(mean, np.float64, "mean")
    return _lib.scm2cpp_fastica(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), winit.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), comps.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), white.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), unmix.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mean.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), maxiter, tol, n, p, nc)

_lib.scm2cpp_pca.restype = ctypes.c_int64
_lib.scm2cpp_pca.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def pca(x, comps, ev, sv, mean, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    comps = _written(comps, np.float64, "comps")
    ev = _written(ev, np.float64, "ev")
    sv = _written(sv, np.float64, "sv")
    mean = _written(mean, np.float64, "mean")
    return _lib.scm2cpp_pca(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), comps.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sv.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mean.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p)

_lib.scm2cpp_ard_pinvh.restype = ctypes.c_int64
_lib.scm2cpp_ard_pinvh.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def ard_pinvh(a, s, v, ev, e, k):
    a = _written(a, np.float64, "a")
    s = _written(s, np.float64, "s")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    return _lib.scm2cpp_ard_pinvh(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), k)

_lib.scm2cpp_ard_sigma_coef.restype = ctypes.c_int64
_lib.scm2cpp_ard_sigma_coef.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64]
def ard_sigma_coef(xy, idx, lam, coef, sigma, a, v, ev, e, gk, alpha, k):
    xy = np.ascontiguousarray(xy, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    lam = np.ascontiguousarray(lam, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    sigma = _written(sigma, np.float64, "sigma")
    a = _written(a, np.float64, "a")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    e = _written(e, np.float64, "e")
    gk = np.ascontiguousarray(gk, dtype=np.float64)
    return _lib.scm2cpp_ard_sigma_coef(xy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), lam.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sigma.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), e.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), gk.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, k)

_lib.scm2cpp_ard.restype = ctypes.c_int64
_lib.scm2cpp_ard.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ard(x, y, coef, sigma, lam, out, maxiter, tol, alpha1, alpha2, lambda1, lambda2, thresh, hoist, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    sigma = _written(sigma, np.float64, "sigma")
    lam = _written(lam, np.float64, "lam")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_ard(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sigma.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), maxiter, tol, alpha1, alpha2, lambda1, lambda2, thresh, hoist, n, p)

_lib.scm2cpp_f_regression.restype = ctypes.c_int64
_lib.scm2cpp_f_regression.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def f_regression(x, y, r, f, center, n, p, q):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    r = _written(r, np.float64, "r")
    f = _written(f, np.float64, "f")
    return _lib.scm2cpp_f_regression(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), f.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), center, n, p, q)

_lib.scm2cpp_f_classif.restype = ctypes.c_int64
_lib.scm2cpp_f_classif.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def f_classif(x, lab, f, n, p, k):
    x = np.ascontiguousarray(x, dtype=np.float64)
    lab = np.ascontiguousarray(lab, dtype=np.int32)
    f = _written(f, np.float64, "f")
    return _lib.scm2cpp_f_classif(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lab.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), f.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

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

_lib.scm2cpp_rfe_chol.restype = ctypes.c_int64
_lib.scm2cpp_rfe_chol.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def rfe_chol(g, idx, l, alpha, k, p):
    g = np.ascontiguousarray(g, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    l = _written(l, np.float64, "l")
    return _lib.scm2cpp_rfe_chol(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, k, p)

_lib.scm2cpp_rfe_solve.restype = ctypes.c_int64
_lib.scm2cpp_rfe_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def rfe_solve(c, idx, w, l, k, p):
    c = np.ascontiguousarray(c, dtype=np.float64)
    idx = np.ascontiguousarray(idx, dtype=np.int32)
    w = _written(w, np.float64, "w")
    l = np.ascontiguousarray(l, dtype=np.float64)
    return _lib.scm2cpp_rfe_solve(c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), idx.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), k, p)

_lib.scm2cpp_rfe.restype = ctypes.c_int64
_lib.scm2cpp_rfe.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def rfe(x, y, coef, support, ranking, alpha, nsel, step, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    coef = _written(coef, np.float64, "coef")
    support = _written(support, np.int32, "support")
    ranking = _written(ranking, np.int32, "ranking")
    return _lib.scm2cpp_rfe(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), support.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), ranking.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), alpha, nsel, step, n, p)

_lib.scm2cpp_gram_xx.restype = ctypes.c_int64
_lib.scm2cpp_gram_xx.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def gram_xx(x, g, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    g = _written(g, np.float64, "g")
    return _lib.scm2cpp_gram_xx(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p)

_lib.scm2cpp_gram_xy.restype = ctypes.c_int64
_lib.scm2cpp_gram_xy.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def gram_xy(x, y, c, n, p, q):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    c = _written(c, np.float64, "c")
    return _lib.scm2cpp_gram_xy(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, q)

_lib.scm2cpp_spd_solve.restype = ctypes.c_int64
_lib.scm2cpp_spd_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def spd_solve(a, b, m, q):
    a = _written(a, np.float64, "a")
    b = _written(b, np.float64, "b")
    return _lib.scm2cpp_spd_solve(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, q)

_lib.scm2cpp_gram_abs.restype = ctypes.c_double
_lib.scm2cpp_gram_abs.argtypes = [ctypes.c_double]
def gram_abs(x):
    return _lib.scm2cpp_gram_abs(x)

_lib.scm2cpp_spd_solve_rcond.restype = ctypes.c_double
_lib.scm2cpp_spd_solve_rcond.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def spd_solve_rcond(a, b, m, q):
    a = _written(a, np.float64, "a")
    b = _written(b, np.float64, "b")
    return _lib.scm2cpp_spd_solve_rcond(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, q)

_lib.scm2cpp_gram_ridge_solve.restype = ctypes.c_int64
_lib.scm2cpp_gram_ridge_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def gram_ridge_solve(g, c, alpha, m, q):
    g = np.ascontiguousarray(g, dtype=np.float64)
    c = _written(c, np.float64, "c")
    return _lib.scm2cpp_gram_ridge_solve(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alpha, m, q)

_lib.scm2cpp_ridge_gcv_primal.restype = ctypes.c_int64
_lib.scm2cpp_ridge_gcv_primal.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ridge_gcv_primal(x, xm, yc, g, v, lam, z, r, n, p, t):
    x = np.ascontiguousarray(x, dtype=np.float64)
    xm = np.ascontiguousarray(xm, dtype=np.float64)
    yc = np.ascontiguousarray(yc, dtype=np.float64)
    g = _written(g, np.float64, "g")
    v = _written(v, np.float64, "v")
    lam = _written(lam, np.float64, "lam")
    z = _written(z, np.float64, "z")
    r = _written(r, np.float64, "r")
    return _lib.scm2cpp_ridge_gcv_primal(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yc.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, t)

_lib.scm2cpp_ridge_gcv_dual.restype = ctypes.c_int64
_lib.scm2cpp_ridge_gcv_dual.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ridge_gcv_dual(k, q, mu, yc, r, n, t, icpt):
    k = _written(k, np.float64, "k")
    q = _written(q, np.float64, "q")
    mu = _written(mu, np.float64, "mu")
    yc = np.ascontiguousarray(yc, dtype=np.float64)
    r = _written(r, np.float64, "r")
    return _lib.scm2cpp_ridge_gcv_dual(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mu.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yc.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, t, icpt)

_lib.scm2cpp_ridge_gcv_scan_dual.restype = ctypes.c_int64
_lib.scm2cpp_ridge_gcv_scan_dual.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ridge_gcv_scan_dual(q, mu, r, alphas, drop, mse, loo, store, n, t, na):
    q = np.ascontiguousarray(q, dtype=np.float64)
    mu = np.ascontiguousarray(mu, dtype=np.float64)
    r = np.ascontiguousarray(r, dtype=np.float64)
    alphas = np.ascontiguousarray(alphas, dtype=np.float64)
    mse = _written(mse, np.float64, "mse")
    loo = _written(loo, np.float64, "loo")
    return _lib.scm2cpp_ridge_gcv_scan_dual(q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), mu.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alphas.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), drop, mse.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), loo.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), store, n, t, na)

_lib.scm2cpp_ridge_gcv_scan.restype = ctypes.c_int64
_lib.scm2cpp_ridge_gcv_scan.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def ridge_gcv_scan(z, lam, r, yc, alphas, h0, mse, loo, store, n, m, t, na):
    z = np.ascontiguousarray(z, dtype=np.float64)
    lam = np.ascontiguousarray(lam, dtype=np.float64)
    r = np.ascontiguousarray(r, dtype=np.float64)
    yc = np.ascontiguousarray(yc, dtype=np.float64)
    alphas = np.ascontiguousarray(alphas, dtype=np.float64)
    mse = _written(mse, np.float64, "mse")
    loo = _written(loo, np.float64, "loo")
    return _lib.scm2cpp_ridge_gcv_scan(z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yc.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), alphas.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), h0, mse.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), loo.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), store, n, m, t, na)

_lib.scm2cpp_kpca_row_norms.restype = ctypes.c_int64
_lib.scm2cpp_kpca_row_norms.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def kpca_row_norms(x, s, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    s = _written(s, np.float64, "s")
    return _lib.scm2cpp_kpca_row_norms(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p)

_lib.scm2cpp_kpca_apply.restype = ctypes.c_int64
_lib.scm2cpp_kpca_apply.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def kpca_apply(g, sa, sb, kind, gamma, degree, coef0, na, nb):
    g = _written(g, np.float64, "g")
    sa = np.ascontiguousarray(sa, dtype=np.float64)
    sb = np.ascontiguousarray(sb, dtype=np.float64)
    return _lib.scm2cpp_kpca_apply(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sa.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), kind, gamma, degree, coef0, na, nb)

_lib.scm2cpp_kpca_kernel.restype = ctypes.c_int64
_lib.scm2cpp_kpca_kernel.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def kpca_kernel(x, y, k, kind, gamma, degree, coef0, na, nb, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    k = _written(k, np.float64, "k")
    return _lib.scm2cpp_kpca_kernel(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), kind, gamma, degree, coef0, na, nb, p)

_lib.scm2cpp_kpca_kernel_self.restype = ctypes.c_int64
_lib.scm2cpp_kpca_kernel_self.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def kpca_kernel_self(x, k, kind, gamma, degree, coef0, n, p):
    x = np.ascontiguousarray(x, dtype=np.float64)
    k = _written(k, np.float64, "k")
    return _lib.scm2cpp_kpca_kernel_self(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), kind, gamma, degree, coef0, n, p)

_lib.scm2cpp_kpca_centre.restype = ctypes.c_int64
_lib.scm2cpp_kpca_centre.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def kpca_centre(k, m, n):
    k = _written(k, np.float64, "k")
    m = _written(m, np.float64, "m")
    return _lib.scm2cpp_kpca_centre(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n)

_lib.scm2cpp_kpca_centre_new.restype = ctypes.c_int64
_lib.scm2cpp_kpca_centre_new.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def kpca_centre_new(k, m, nb, n):
    k = _written(k, np.float64, "k")
    m = np.ascontiguousarray(m, dtype=np.float64)
    return _lib.scm2cpp_kpca_centre_new(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nb, n)

_lib.scm2cpp_kpca_flip.restype = ctypes.c_int64
_lib.scm2cpp_kpca_flip.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def kpca_flip(vecs, vals, n, c):
    vecs = _written(vecs, np.float64, "vecs")
    vals = np.ascontiguousarray(vals, dtype=np.float64)
    return _lib.scm2cpp_kpca_flip(vecs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vals.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, c)

_lib.scm2cpp_kpca_top_dense.restype = ctypes.c_int64
_lib.scm2cpp_kpca_top_dense.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def kpca_top_dense(k, vecs, vals, n, c):
    k = _written(k, np.float64, "k")
    vecs = _written(vecs, np.float64, "vecs")
    vals = _written(vals, np.float64, "vals")
    return _lib.scm2cpp_kpca_top_dense(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vecs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vals.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, c)

_lib.scm2cpp_kpca_orth.restype = ctypes.c_int64
_lib.scm2cpp_kpca_orth.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def kpca_orth(y, g, n, b):
    y = _written(y, np.float64, "y")
    g = _written(g, np.float64, "g")
    return _lib.scm2cpp_kpca_orth(y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, b)

_lib.scm2cpp_kpca_top_subspace.restype = ctypes.c_int64
_lib.scm2cpp_kpca_top_subspace.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def kpca_top_subspace(k, q, vecs, vals, n, b, c, tol, maxit):
    k = np.ascontiguousarray(k, dtype=np.float64)
    q = _written(q, np.float64, "q")
    vecs = _written(vecs, np.float64, "vecs")
    vals = _written(vals, np.float64, "vals")
    return _lib.scm2cpp_kpca_top_subspace(k.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vecs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vals.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, b, c, tol, maxit)

_lib.scm2cpp_kpca_linear.restype = ctypes.c_int64
_lib.scm2cpp_kpca_linear.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def kpca_linear(x, xm, g, vecs, vals, n, p, c):
    x = np.ascontiguousarray(x, dtype=np.float64)
    xm = np.ascontiguousarray(xm, dtype=np.float64)
    g = _written(g, np.float64, "g")
    vecs = _written(vecs, np.float64, "vecs")
    vals = _written(vals, np.float64, "vals")
    return _lib.scm2cpp_kpca_linear(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vecs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vals.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, c)

_lib.scm2cpp_lda_moments.restype = ctypes.c_int64
_lib.scm2cpp_lda_moments.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lda_moments(x, lab, g, means, counts, n, p, k):
    x = np.ascontiguousarray(x, dtype=np.float64)
    lab = np.ascontiguousarray(lab, dtype=np.int32)
    g = _written(g, np.float64, "g")
    means = _written(means, np.float64, "means")
    counts = _written(counts, np.float64, "counts")
    return _lib.scm2cpp_lda_moments(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lab.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), means.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), counts.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_lda_within.restype = ctypes.c_int64
_lib.scm2cpp_lda_within.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def lda_within(g, means, counts, n, p, k):
    g = _written(g, np.float64, "g")
    means = np.ascontiguousarray(means, dtype=np.float64)
    counts = np.ascontiguousarray(counts, dtype=np.float64)
    return _lib.scm2cpp_lda_within(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), means.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), counts.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_lda_svd_first.restype = ctypes.c_int64
_lib.scm2cpp_lda_svd_first.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def lda_svd_first(sw, std, v, s, p):
    sw = np.ascontiguousarray(sw, dtype=np.float64)
    std = _written(std, np.float64, "std")
    v = _written(v, np.float64, "v")
    s = _written(s, np.float64, "s")
    return _lib.scm2cpp_lda_svd_first(sw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), std.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p)

_lib.scm2cpp_lda_eigen.restype = ctypes.c_int64
_lib.scm2cpp_lda_eigen.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def lda_eigen(sb, sw, v, ev, p):
    sb = _written(sb, np.float64, "sb")
    sw = _written(sw, np.float64, "sw")
    v = _written(v, np.float64, "v")
    ev = _written(ev, np.float64, "ev")
    return _lib.scm2cpp_lda_eigen(sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ev.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p)

_lib.scm2cpp_tsvd_flip.restype = ctypes.c_int64
_lib.scm2cpp_tsvd_flip.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def tsvd_flip(v, z, n, p, k):
    v = _written(v, np.float64, "v")
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_tsvd_flip(v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_tsvd_tall.restype = ctypes.c_int64
_lib.scm2cpp_tsvd_tall.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def tsvd_tall(x, v, s, z, n, p, k):
    x = np.ascontiguousarray(x, dtype=np.float64)
    v = _written(v, np.float64, "v")
    s = _written(s, np.float64, "s")
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_tsvd_tall(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_tsvd_wide.restype = ctypes.c_int64
_lib.scm2cpp_tsvd_wide.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def tsvd_wide(x, v, s, z, n, p, k):
    x = np.ascontiguousarray(x, dtype=np.float64)
    v = _written(v, np.float64, "v")
    s = _written(s, np.float64, "s")
    z = _written(z, np.float64, "z")
    return _lib.scm2cpp_tsvd_wide(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), z.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k)

_lib.scm2cpp_tsvd_gram.restype = ctypes.c_int64
_lib.scm2cpp_tsvd_gram.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def tsvd_gram(g, v, s, m, k):
    g = _written(g, np.float64, "g")
    v = _written(v, np.float64, "v")
    s = _written(s, np.float64, "s")
    return _lib.scm2cpp_tsvd_gram(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, k)

_lib.scm2cpp_svd_jacobi.restype = ctypes.c_int64
_lib.scm2cpp_svd_jacobi.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def svd_jacobi(w, q, r, c):
    w = _written(w, np.float64, "w")
    q = _written(q, np.float64, "q")
    return _lib.scm2cpp_svd_jacobi(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r, c)

_lib.scm2cpp_svd_collect.restype = ctypes.c_int64
_lib.scm2cpp_svd_collect.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.c_int64, ctypes.c_int64]
def svd_collect(w, q, s, l, rr, ord, r, c):
    w = np.ascontiguousarray(w, dtype=np.float64)
    q = np.ascontiguousarray(q, dtype=np.float64)
    s = _written(s, np.float64, "s")
    l = _written(l, np.float64, "l")
    rr = _written(rr, np.float64, "rr")
    ord = _written(ord, np.int32, "ord")
    return _lib.scm2cpp_svd_collect(w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), l.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), rr.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ord.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), r, c)

_lib.scm2cpp_sym_svd.restype = ctypes.c_int64
_lib.scm2cpp_sym_svd.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def sym_svd(a, u, s, vt, m, n):
    a = _written(a, np.float64, "a")
    u = _written(u, np.float64, "u")
    s = _written(s, np.float64, "s")
    vt = _written(vt, np.float64, "vt")
    return _lib.scm2cpp_sym_svd(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), u.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), vt.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, n)

_lib.scm2cpp_pls_pinv.restype = ctypes.c_int64
_lib.scm2cpp_pls_pinv.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def pls_pinv(a, pv, m):
    a = np.ascontiguousarray(a, dtype=np.float64)
    pv = _written(pv, np.float64, "pv")
    return _lib.scm2cpp_pls_pinv(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), pv.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_pls_mv.restype = ctypes.c_int64
_lib.scm2cpp_pls_mv.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def pls_mv(a, x, y, m, n):
    a = np.ascontiguousarray(a, dtype=np.float64)
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = _written(y, np.float64, "y")
    return _lib.scm2cpp_pls_mv(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, n)

_lib.scm2cpp_pls_mtv.restype = ctypes.c_int64
_lib.scm2cpp_pls_mtv.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def pls_mtv(a, x, y, m, n):
    a = np.ascontiguousarray(a, dtype=np.float64)
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = _written(y, np.float64, "y")
    return _lib.scm2cpp_pls_mtv(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m, n)

_lib.scm2cpp_pls_dot.restype = ctypes.c_double
_lib.scm2cpp_pls_dot.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def pls_dot(x, y, m):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    return _lib.scm2cpp_pls_dot(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), m)

_lib.scm2cpp_pls_fit.restype = ctypes.c_int64
_lib.scm2cpp_pls_fit.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double]
def pls_fit(cxx, cxy, cyy, xw, yw, xl, yl, niter, p, q, k, mode, canon, algo, maxit, tol):
    cxx = _written(cxx, np.float64, "cxx")
    cxy = _written(cxy, np.float64, "cxy")
    cyy = _written(cyy, np.float64, "cyy")
    xw = _written(xw, np.float64, "xw")
    yw = _written(yw, np.float64, "yw")
    xl = _written(xl, np.float64, "xl")
    yl = _written(yl, np.float64, "yl")
    niter = _written(niter, np.int32, "niter")
    return _lib.scm2cpp_pls_fit(cxx.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cxy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), cyy.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yw.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xl.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), yl.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), niter.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), p, q, k, mode, canon, algo, maxit, tol)

_lib.scm2cpp_fa_fit.restype = ctypes.c_int64
_lib.scm2cpp_fa_fit.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double]
def fa_fit(c, var, psi, w, ll, n, p, k, maxit, tol):
    c = np.ascontiguousarray(c, dtype=np.float64)
    var = np.ascontiguousarray(var, dtype=np.float64)
    psi = _written(psi, np.float64, "psi")
    w = _written(w, np.float64, "w")
    ll = _written(ll, np.float64, "ll")
    return _lib.scm2cpp_fa_fit(c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), var.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), psi.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), ll.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, p, k, maxit, tol)

_lib.scm2cpp_linreg_solve.restype = ctypes.c_int64
_lib.scm2cpp_linreg_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_double]
def linreg_solve(g, b, coef, p, t, ratio, tol):
    g = _written(g, np.float64, "g")
    b = _written(b, np.float64, "b")
    coef = _written(coef, np.float64, "coef")
    return _lib.scm2cpp_linreg_solve(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p, t, ratio, tol)

_lib.scm2cpp_linreg_singular.restype = ctypes.c_int64
_lib.scm2cpp_linreg_singular.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double]
def linreg_singular(g, s, p, tol):
    g = _written(g, np.float64, "g")
    s = _written(s, np.float64, "s")
    return _lib.scm2cpp_linreg_singular(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p, tol)

_lib.scm2cpp_csr_gram.restype = ctypes.c_int64
_lib.scm2cpp_csr_gram.argtypes = [ctypes.POINTER(ctypes.c_int64), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def csr_gram(rp, ci, v, g, p, r0, r1):
    rp = np.ascontiguousarray(rp, dtype=np.int64)
    ci = np.ascontiguousarray(ci, dtype=np.int32)
    v = np.ascontiguousarray(v, dtype=np.float64)
    g = _written(g, np.float64, "g")
    return _lib.scm2cpp_csr_gram(rp.ctypes.data_as(ctypes.POINTER(ctypes.c_int64)), ci.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p, r0, r1)

_lib.scm2cpp_csr_mm.restype = ctypes.c_int64
_lib.scm2cpp_csr_mm.argtypes = [ctypes.POINTER(ctypes.c_int64), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def csr_mm(rp, ci, v, b, c, n, k):
    rp = np.ascontiguousarray(rp, dtype=np.int64)
    ci = np.ascontiguousarray(ci, dtype=np.int32)
    v = np.ascontiguousarray(v, dtype=np.float64)
    b = np.ascontiguousarray(b, dtype=np.float64)
    c = _written(c, np.float64, "c")
    return _lib.scm2cpp_csr_mm(rp.ctypes.data_as(ctypes.POINTER(ctypes.c_int64)), ci.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, k)

_lib.scm2cpp_lu_solve.restype = ctypes.c_int64
_lib.scm2cpp_lu_solve.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def lu_solve(a, b, n):
    a = _written(a, np.float64, "a")
    b = _written(b, np.float64, "b")
    return _lib.scm2cpp_lu_solve(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n)

_lib.scm2cpp_quantile_fn.restype = ctypes.c_int64
_lib.scm2cpp_quantile_fn.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def quantile_fn(a, c, x, coef, out, tol, maxit, n, m):
    a = np.ascontiguousarray(a, dtype=np.float64)
    c = np.ascontiguousarray(c, dtype=np.float64)
    x = _written(x, np.float64, "x")
    coef = _written(coef, np.float64, "coef")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_quantile_fn(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), coef.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), tol, maxit, n, m)

