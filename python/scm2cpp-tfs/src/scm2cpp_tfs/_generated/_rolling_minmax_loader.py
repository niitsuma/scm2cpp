# ctypes loader for librolling_minmax.so, generated alongside it.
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

_lib.scm2cpp_rolling_min.restype = ctypes.c_int64
_lib.scm2cpp_rolling_min.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def rolling_min(x, q, out, n, w):
    x = np.ascontiguousarray(x, dtype=np.float64)
    q = _written(q, np.int32, "q")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_rolling_min(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, w)

_lib.scm2cpp_rolling_max.restype = ctypes.c_int64
_lib.scm2cpp_rolling_max.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def rolling_max(x, q, out, n, w):
    x = np.ascontiguousarray(x, dtype=np.float64)
    q = _written(q, np.int32, "q")
    out = _written(out, np.float64, "out")
    return _lib.scm2cpp_rolling_max(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), q.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, w)

