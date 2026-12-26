# ctypes loader for liblasso_design.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in.  One the translated function writes must
# already be contiguous and of that dtype: the writes go to it.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_derived_lib as _load_derived_lib

_lib = _load_derived_lib("cublas")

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

_lib.scm2cpp_lasso_design.restype = ctypes.c_int64
_lib.scm2cpp_lasso_design.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lasso_design(x, y, resid, xnorm, beta, lams, betas, iters, tol, n, p, nlam):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    resid = _written(resid, np.float64, "resid")
    xnorm = _written(xnorm, np.float64, "xnorm")
    beta = _written(beta, np.float64, "beta")
    lams = np.ascontiguousarray(lams, dtype=np.float64)
    betas = _written(betas, np.float64, "betas")
    return _lib.scm2cpp_lasso_design(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), resid.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), xnorm.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), beta.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lams.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), betas.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), iters, tol, n, p, nlam)

