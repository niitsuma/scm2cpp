"""The translated libraries, and which of them a fit runs on.

A library of _generated/ is loaded through its _loader_NAME module (the
ctypes signatures scm2cpp-file.scm -M wrote), when a fit first asks for
it; _libfind.py says which were built.  A device library is taken when
one answers and the problem is large enough to pay for the transfer.
"""
import ctypes
import functools
import importlib
import os

import numpy as np

from ._generated import _loader as kernel  # noqa: F401  (taken from here)
from ._libfind import (accel_built, derived_backends, gpu_built, gramops_backend,
                       load_batch_lib, nmf_backends)


@functools.lru_cache(maxsize=None)
def _library(name):
    """The ctypes module _generated/_loader_NAME; its import binds the library."""
    return importlib.import_module(f"{__package__}._generated._loader_{name}")


def _classifier_kernels():
    """The solvers of the classifiers, SGD, LARS and the robust fits."""
    return _library("classifiers")


def _gramops_kernels():
    """The solvers over products and Gram matrices: the BLAS build or the loops."""
    return _library("gramops_" + gramops_backend())


def _lagops_kernels():
    return _library("lagops")


def _changepoint_kernels():
    return _library("changepoint")


# the derived kernel's variants that were built, each bound to its own
# library: {'cublas': module, 'blas': module, 'loops': module}
_DERIVED = {}
for _v in derived_backends():
    try:
        _DERIVED[_v] = _library("derived_" + _v)
    except ImportError:
        pass

_BATCH = load_batch_lib()
_DP = ctypes.POINTER(ctypes.c_double)


def cuda_available():
    """True when the GPU batch path was built and a device answers."""
    if _BATCH is None:
        return False
    g, c, b = np.ones(1), np.zeros(1), np.zeros(1)
    lam = np.array([1e9])          # a lambda that zeroes everything
    return 0 == _BATCH.scm2cpp_batch_descend(
        g.ctypes.data_as(_DP), 1, c.ctypes.data_as(_DP),
        b.ctypes.data_as(_DP), lam.ctypes.data_as(_DP), 1.0, 1, 1, 1.0,
        20, 20, 1e-8)


def derived_backend():
    """The derived kernel variant DerivedLasso takes by default: 'cublas'
    when built and a device answers, else 'blas', else 'loops'; None
    when none was built."""
    for v in ("cublas", "blas", "loops"):
        if v in _DERIVED and (v != "cublas" or cuda_available()):
            return v
    return None


def nmf_backend():
    """The variant CDNMF takes by default: cublas when a device
    answers, else blas, else loops."""
    built = nmf_backends()
    if not built:
        raise ImportError("scm2cpp_learn: no variant of the derived NMF was built")
    if "cublas" in built and cuda_available():
        return "cublas"
    cpu = [v for v in built if v != "cublas"]
    return cpu[0] if cpu else built[0]


def _gpu_or_cpu(size, backend=None):
    """The --cuda translation (kernels and device-resident cuBLAS) when it
    was built, a device answers, the backend allows it and the problem has
    at least a million entries; the CPU library otherwise."""
    if (backend in (None, "cuda") and size >= 1e6 and not os.environ.get("SCM2CPP_NO_DEVICE")
            and gpu_built() and cuda_available()):
        return _library("gpu_cuda")
    return _gramops_kernels()


def _accel(work):
    """The --cublas build of the selection and Gram products, when it was
    built, a device answers, and WORK (flops) is large enough to pay for
    the transfer; else None."""
    if (work < 2e9 or os.environ.get("SCM2CPP_NO_DEVICE") or not accel_built()
            or not cuda_available()):
        return None
    return _library("accel_cublas")


def _batch_descend_multi(grams, corrs, lam, nobs, p, tol=1e-8, chunk=20,
                         max_sweeps=100000, l1_ratio=1.0, force_cpu=False,
                         kernel_fn=None):
    """Descend a batch where every problem has its own Gram matrix.

    grams is (B, p*p) and corrs (B, p); one thread per problem on the
    GPU when it is there (the kernel before 0.7.0, kept for the
    comparison in bench/cv-grid-designs.py), the same chunked-tolerance
    loop on the CPU when it is not -- which is what the bootstrap
    falls back to.
    """
    B = corrs.shape[0]
    beta = np.zeros((B, p))
    c = np.ascontiguousarray(corrs.copy())
    g = np.ascontiguousarray(grams)
    # lam may be one penalty for every thread or one per thread; the
    # kernel always reads a per-thread array
    lams = (np.ascontiguousarray(lam, dtype=np.float64)
            if np.ndim(lam) else np.full(B, float(lam)))
    if _BATCH is not None and not force_cpu:
        rc = _BATCH.scm2cpp_batch_descend(
            g.ctypes.data_as(_DP), int(B), c.ctypes.data_as(_DP),
            beta.ctypes.data_as(_DP), lams.ctypes.data_as(_DP),
            float(l1_ratio), int(B), int(p), float(nobs),
            int(max_sweeps), int(chunk), float(tol))
        if rc == 0:
            return beta
    prev = np.empty(p)
    for b in range(B):
        gb, cb, bb = g[b], c[b], beta[b]
        lam_b = float(lams[b])
        swept = 0
        while swept < max_sweeps:
            prev[:] = bb
            kernel_fn(gb, cb, bb, lam_b * l1_ratio,
                      lam_b * (1.0 - l1_ratio), chunk,
                      float(nobs), p)
            swept += chunk
            if np.max(np.abs(bb - prev)) < tol * max(
                    1.0, float(np.max(np.abs(bb)))):
                break
    return beta


def _grid_descend(grams, corrs, lams, p, ntask, tol=1e-8, chunk=20,
                  max_sweeps=100000, l1_ratio=1.0, nobs=1.0):
    """A batch of cold descents on the GPU, one block per problem.

    grams is (n_grams, p*p), corrs (n_grams, width) with width p or
    p*ntask, and lams the penalties of the batch in Gram-major order:
    problem i uses Gram i // (batch // n_grams).  Every problem starts
    from zero and nothing is replicated: a cross-validation grid of cv
    folds by num penalties moves cv Gram matrices, a fit_path_batch
    one, a bootstrap one per resample.  Returns (batch, width), or
    None when the GPU path is not there or declined the shape, in
    which case the caller runs its CPU path.
    """
    fn = getattr(_BATCH, "scm2cpp_cv_descend", None) if _BATCH else None
    if fn is None:
        return None
    n_grams, batch = corrs.shape[0], lams.size
    if batch % n_grams:
        return None
    width = p * (ntask if ntask > 0 else 1)
    g = np.ascontiguousarray(grams, dtype=np.float64)
    c = np.ascontiguousarray(np.repeat(corrs, batch // n_grams, axis=0),
                             dtype=np.float64)
    w = np.zeros((batch, width))
    lams = np.ascontiguousarray(lams, dtype=np.float64)
    rc = fn(g.ctypes.data_as(_DP), int(n_grams), c.ctypes.data_as(_DP),
            w.ctypes.data_as(_DP), lams.ctypes.data_as(_DP),
            float(l1_ratio), int(batch), int(p), int(ntask), float(nobs),
            int(max_sweeps), int(chunk), float(tol), 1, 1)
    return w if rc == 0 else None
