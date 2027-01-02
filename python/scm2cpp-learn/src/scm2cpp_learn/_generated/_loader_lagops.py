# ctypes loader for liblagops.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in.  One the translated function writes must
# already be contiguous and of that dtype: the writes go to it.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_lagops_lib as _load_lagops_lib

_lib = _load_lagops_lib()

def _written(a, dtype, name):
    if not (isinstance(a, np.ndarray) and a.dtype == dtype
            and a.flags.c_contiguous and a.flags.writeable):
        raise TypeError(name + " is written in place: pass a writeable, contiguous "
                        + np.dtype(dtype).name + " array")
    return a

_lib.scm2cpp_lag_gram.restype = ctypes.c_int64
_lib.scm2cpp_lag_gram.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
def lag_gram(a, b, g, sa, sb, n, wj, wk):
    a = np.ascontiguousarray(a, dtype=np.float64)
    b = np.ascontiguousarray(b, dtype=np.float64)
    g = _written(g, np.float64, "g")
    sa = _written(sa, np.float64, "sa")
    sb = _written(sb, np.float64, "sb")
    return _lib.scm2cpp_lag_gram(a.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), a.size, b.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), b.size, g.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sa.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, wj, wk)

