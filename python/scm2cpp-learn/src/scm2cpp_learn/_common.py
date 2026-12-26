"""What the estimators share beside the numerics: two-class labels, the
seed of the solvers' generator, scikit-learn's folds, and its warning
when a fit stops at the iteration cap.
"""
import warnings

import numpy as np


def _binary_labels(y):
    """Two classes as (classes_, y in {-1, +1}), classes_[1] the +1."""
    y = np.asarray(y)
    classes = np.unique(y)
    if classes.size == 1:
        raise ValueError("expected two classes, got 1 class")
    if classes.size != 2:
        raise ValueError("Only binary classification is supported. The type of the target "
                         f"is multiclass ({classes.size} classes).")
    return classes, np.where(y == classes[1], 1.0, -1.0)


def _seed(random_state):
    # the solvers' Park-Miller generator wants a seed in [1, 2^31 - 2]
    return int(random_state) % 2147483646 + 1


def _kfold(n, k):
    """scikit-learn's KFold(k) without shuffling: contiguous test blocks,
    the first n % k of them one longer."""
    sizes = np.full(k, n // k)
    sizes[: n % k] += 1
    out, start = [], 0
    for sz in sizes:
        test = np.arange(start, start + sz)
        out.append((np.r_[np.arange(0, start), np.arange(start + sz, n)], test))
        start += sz
    return out


def _stratified_kfold(y, k):
    """scikit-learn's StratifiedKFold(k) without shuffling: classes in
    order of first appearance, each spread over the folds as the sorted
    labels dealt k ways."""
    y = np.asarray(y)
    _, y_idx, y_inv = np.unique(y, return_index=True, return_inverse=True)
    _, class_perm = np.unique(y_idx, return_inverse=True)
    y_enc = class_perm[y_inv]
    nc = len(y_idx)
    y_order = np.sort(y_enc)
    alloc = np.asarray([np.bincount(y_order[i::k], minlength=nc) for i in range(k)])
    test_folds = np.empty(len(y), dtype=int)
    for c in range(nc):
        test_folds[y_enc == c] = np.arange(k).repeat(alloc[:, c])
    return [(np.flatnonzero(test_folds != f), np.flatnonzero(test_folds == f))
            for f in range(k)]


_LIBLINEAR_CAP = "Liblinear failed to converge, increase the number of iterations."
_CD_CAP = ("Objective did not converge. You might want to increase the number of "
           "iterations.")


def _convergence_warning():
    try:
        from sklearn.exceptions import ConvergenceWarning
        return ConvergenceWarning
    except ImportError:
        return UserWarning


def _warn_at_cap(n_iter, cap, message):
    """scikit-learn's ConvergenceWarning, with its message, when a fit
    stopped at its iteration cap: the count (the largest, when there is
    one per fit) reached CAP.  As liblinear, libsvm and the SGD epochs
    count, a fit that converges within its last allowed iteration is
    below the cap; where a kernel counts its last iteration either way
    the warning can come one iteration early."""
    if cap is None or int(cap) <= 0 or n_iter is None or np.size(n_iter) == 0:
        return
    if int(np.max(n_iter)) >= int(cap):
        warnings.warn(message, _convergence_warning(), stacklevel=3)


def _lbfgs_cap(it, cap):
    _warn_at_cap(it, cap, "lbfgs failed to converge after %d iteration(s) (status=1):\n"
                 "STOP: TOTAL NO. OF ITERATIONS REACHED LIMIT" % int(cap))
