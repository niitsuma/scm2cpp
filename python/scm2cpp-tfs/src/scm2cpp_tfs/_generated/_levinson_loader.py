# ctypes loader for liblevinson.so, generated alongside it.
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

_lib.scm2cpp_levinson.restype = ctypes.c_int64
_lib.scm2cpp_levinson.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64]
def levinson(r, phi, work, pacf, errs, p):
    r = np.ascontiguousarray(r, dtype=np.float64)
    phi = _written(phi, np.float64, "phi")
    work = _written(work, np.float64, "work")
    pacf = _written(pacf, np.float64, "pacf")
    errs = _written(errs, np.float64, "errs")
    return _lib.scm2cpp_levinson(r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), phi.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), work.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), pacf.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), errs.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), p)

