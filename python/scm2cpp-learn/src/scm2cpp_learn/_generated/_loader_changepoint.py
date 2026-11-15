# ctypes loader for libchangepoint.so, generated alongside it.
# Arrays are numpy arrays of the declared dtype; they are made
# contiguous on the way in and mutated in place where the translated
# function mutates them.
import ctypes
import numpy as np
from pathlib import Path

from .._libfind import load_changepoint_lib as _load_changepoint_lib

_lib = _load_changepoint_lib()

_lib.scm2cpp_cp_sum.restype = ctypes.c_double
_lib.scm2cpp_cp_sum.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def cp_sum(v, lo, hi):
    v = np.ascontiguousarray(v, dtype=np.float64)
    return _lib.scm2cpp_cp_sum(v.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), lo, hi)

_lib.scm2cpp_cp_load.restype = ctypes.c_int64
_lib.scm2cpp_cp_load.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def cp_load(x, y, r, n, d):
    x = np.ascontiguousarray(x, dtype=np.float64)
    y = np.ascontiguousarray(y, dtype=np.float64)
    r = np.ascontiguousarray(r, dtype=np.float64)
    return _lib.scm2cpp_cp_load(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, d)

_lib.scm2cpp_cp_whole.restype = ctypes.c_double
_lib.scm2cpp_cp_whole.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64]
def cp_whole(y, r, n, d):
    y = np.ascontiguousarray(y, dtype=np.float64)
    r = np.ascontiguousarray(r, dtype=np.float64)
    return _lib.scm2cpp_cp_whole(y.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), r.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, d)

_lib.scm2cpp_cp_pelt.restype = ctypes.c_int64
_lib.scm2cpp_cp_pelt.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def cp_pelt(x, f, prev, cand, kill, val, out, n, d, pen, minsize, jump):
    x = np.ascontiguousarray(x, dtype=np.float64)
    f = np.ascontiguousarray(f, dtype=np.float64)
    prev = np.ascontiguousarray(prev, dtype=np.int32)
    cand = np.ascontiguousarray(cand, dtype=np.int32)
    kill = np.ascontiguousarray(kill, dtype=np.int32)
    val = np.ascontiguousarray(val, dtype=np.float64)
    out = np.ascontiguousarray(out, dtype=np.int32)
    return _lib.scm2cpp_cp_pelt(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), f.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), prev.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), cand.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), kill.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), val.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), n, d, pen, minsize, jump)

_lib.scm2cpp_cp_binseg.restype = ctypes.c_int64
_lib.scm2cpp_cp_binseg.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double), ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int64, ctypes.c_int64]
def cp_binseg(x, sa, sb, sm, sg, out, gain, n, d, nbkps, pen, eps, minsize, jump):
    x = np.ascontiguousarray(x, dtype=np.float64)
    sa = np.ascontiguousarray(sa, dtype=np.int32)
    sb = np.ascontiguousarray(sb, dtype=np.int32)
    sm = np.ascontiguousarray(sm, dtype=np.int32)
    sg = np.ascontiguousarray(sg, dtype=np.float64)
    out = np.ascontiguousarray(out, dtype=np.int32)
    gain = np.ascontiguousarray(gain, dtype=np.float64)
    return _lib.scm2cpp_cp_binseg(x.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), sa.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), sb.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), sm.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), sg.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), out.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), gain.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), n, d, nbkps, pen, eps, minsize, jump)

