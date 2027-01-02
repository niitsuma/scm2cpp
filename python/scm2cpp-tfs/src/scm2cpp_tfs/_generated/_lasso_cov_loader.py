# ctypes loader for liblasso_cov.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in.  One the translated function writes must
# already be contiguous and of that dtype: the writes go to it.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_kernel_lib as _load_kernel_lib

_lib = _load_kernel_lib()

def _written(a, dtype, name):
    if not (isinstance(a, np.ndarray) and a.dtype == dtype
            and a.flags.c_contiguous and a.flags.writeable):
        raise TypeError(name + " is written in place: pass a writeable, contiguous "
                        + np.dtype(dtype).name + " array")
    return a

_lib.scm2cpp_soft_threshold.restype = ctypes.c_double
_lib.scm2cpp_soft_threshold.argtypes = [ctypes.c_double, ctypes.c_double]
def soft_threshold(z, g):
    return _lib.scm2cpp_soft_threshold(z, g)

_lib.scm2cpp_cov_descend.restype = ctypes.c_int64
_lib.scm2cpp_cov_descend.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def cov_descend(g, c, beta, lam, iters, nobs, p):
    g = np.ascontiguousarray(g, dtype=np.float64)
    c = _written(c, np.float64, "c")
    beta = _written(beta, np.float64, "beta")
    return _lib.scm2cpp_cov_descend(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), beta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam, iters, nobs, p)

_lib.scm2cpp_enet_descend.restype = ctypes.c_int64
_lib.scm2cpp_enet_descend.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64]
def enet_descend(g, c, beta, lam1, lam2, iters, nobs, p):
    g = np.ascontiguousarray(g, dtype=np.float64)
    c = _written(c, np.float64, "c")
    beta = _written(beta, np.float64, "beta")
    return _lib.scm2cpp_enet_descend(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), beta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam1, lam2, iters, nobs, p)

_lib.scm2cpp_mt_descend.restype = ctypes.c_int64
_lib.scm2cpp_mt_descend.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def mt_descend(g, c, w, lam1, lam2, iters, nobs, p, ntask):
    g = np.ascontiguousarray(g, dtype=np.float64)
    c = _written(c, np.float64, "c")
    w = _written(w, np.float64, "w")
    return _lib.scm2cpp_mt_descend(g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lam1, lam2, iters, nobs, p, ntask)

_lib.scm2cpp_build_S.restype = ctypes.c_int64
_lib.scm2cpp_build_S.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def build_S(x, s, nobs, wmax):
    x = np.ascontiguousarray(x, dtype=np.float64)
    s = _written(s, np.float64, "s")
    return _lib.scm2cpp_build_S(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), s.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nobs, wmax)

_lib.scm2cpp_build_G.restype = ctypes.c_int64
_lib.scm2cpp_build_G.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def build_G(x, g, nobs, wmax):
    x = np.ascontiguousarray(x, dtype=np.float64)
    g = _written(g, np.float64, "g")
    return _lib.scm2cpp_build_G(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nobs, wmax)

_lib.scm2cpp_build_c.restype = ctypes.c_int64
_lib.scm2cpp_build_c.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def build_c(x, y, c, nobs, wmax):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    c = _written(c, np.float64, "c")
    return _lib.scm2cpp_build_c(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), c.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), nobs, wmax)

