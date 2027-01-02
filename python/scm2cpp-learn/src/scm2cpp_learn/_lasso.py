"""The lasso and the elastic net, by coordinate descent over a Gram matrix.

The solver is `examples/kernel-only/lasso-cov.scm` in the scm2cpp
repository, translated to C++ and compiled at install time.  It takes
the covariance route: given X'X and X'y, each coordinate step costs
O(p) instead of O(n), so a whole regularization path is cheap once the
Gram matrix exists.  The descent is exactly resumable, which is what
lets a path be walked warm and a batch of lambdas be handed to a GPU.

    from scm2cpp_learn import CovLasso

    model = CovLasso(X, y)                     # forms the Gram matrix
    path = model.fit_path(lambdas)             # warm, sequential
    grid = model.fit_path_batch(lambdas)       # cold, one thread each

`fit_path_batch` uses CUDA when the package was built with nvcc present
and a device is visible, and falls back to the CPU otherwise; ask
`cuda_available()` if you need to know which you got.

Designs with structure need not form X'X the general way.  `kernel`
exposes the translated functions directly, and `scm2cpp-tfs` uses them
to build the Gram matrix of a moving-average design in O(n p) time and
no design matrix at all.

DerivedLasso and DesignLasso come from the other end: the plain lasso
over the residual, which the translator's --derive turned into the Gram
form.
"""
import warnings

import numpy as np

from ._backends import (cuda_available, derived_backend, kernel, _DERIVED,
                        _batch_descend_multi, _classifier_kernels, _grid_descend)
from ._common import _CD_CAP, _convergence_warning, _warn_at_cap
from ._compat import BaseEstimator, RegressorMixin, Tagged, fit_xy, pred_x, _issparse
from ._numerics import _centered, _centered_gram, _dot, _scale


def _dedup_columns(G, tol=1e-10):
    """Indices (ascending) keeping, of each group of columns equal up to
    a factor, the one of largest norm; zero columns are dropped."""
    s = np.sqrt(np.maximum(np.diag(G), 0.0))
    d = np.where(s > 0, s, 1.0)
    gs = G / np.outer(d, d)
    gone = s == 0
    keep = []
    for j in np.argsort(-s, kind="stable"):
        if gone[j]:
            continue
        keep.append(j)
        gone |= np.abs(gs[j]) > 1.0 - tol
    return np.sort(np.array(keep, dtype=np.intp))


def _kkt_violation(r, beta, nobs, a):
    """How far beta misses the lasso's optimality conditions at alpha a,
    relative to a; r = c - G beta.  A coefficient below 1e-9 of the
    largest counts as zero (interpolation leaves ~1e-19 at a knot)."""
    g = r / nobs
    big = np.abs(beta).max() if beta.size else 0.0
    act = np.abs(beta) > 1e-9 * max(big, 1e-300)
    v = np.where(act, np.abs(g - a * np.sign(beta)), np.maximum(np.abs(g) - a, 0.0))
    return float(v.max()) / a if v.size else 0.0


def _polish_lasso(G, c, nobs, alphas, B, tol, kkt_tol=1e-5, chunk=20, max_sweeps=100000):
    """Rows of B (solutions at alphas) that miss the optimality
    conditions are redone in place by coordinate descent, from the
    better (lower objective) of the row and the previous row, until
    they meet them or the move falls below tol as in fit_path.
    Returns how many rows were redone."""
    p = c.shape[0]
    g = np.ascontiguousarray(G).ravel()
    redone = 0

    def obj(b, a):
        return 0.5 * (b @ G @ b - 2.0 * c @ b) / nobs + a * np.abs(b).sum()
    for i, a in enumerate(alphas):
        a = float(a)
        r = c - G @ B[i]
        if _kkt_violation(r, B[i], nobs, a) <= kkt_tol:
            continue
        cands = [B[i]] + ([B[i - 1]] if i > 0 else [])
        beta = np.array(min(cands, key=lambda b: obj(b, a)), dtype=np.float64)
        r = np.ascontiguousarray(c - G @ beta)
        prev = np.empty(p)
        swept = 0
        while swept < max_sweeps and _kkt_violation(r, beta, nobs, a) > kkt_tol:
            prev[:] = beta
            kernel.enet_descend(g, r, beta, a, 0.0, chunk, nobs, p)
            swept += chunk
            if np.max(np.abs(beta - prev)) < tol * _scale(beta):
                break
        B[i] = beta
        redone += 1
    return redone


class CovLasso:
    """Lasso over a design given by its Gram matrix.

    Either hand it the design and the target, in which case X'X and
    X'y are formed here, or hand it a Gram matrix and correlations
    somebody else built more cheaply.

    Parameters
    ----------
    X : array (nobs, p), optional
        The design matrix.
    y : array (nobs,), optional
        The target.
    gram : array (p, p) or (p*p,), optional
        X'X, if it is already known.
    corr : array (p,), optional
        X'y, likewise.
    nobs : int, optional
        Rows behind `gram`; required when passing one, since the
        penalty is scaled by it as scikit-learn's alpha is.

    The objective is the usual one, matching scikit-learn's `Lasso`
    with `fit_intercept=False`:

        (1 / 2 nobs) ||y - X b||^2 + lam ||b||_1
    """

    def __init__(self, X=None, y=None, *, gram=None, corr=None, nobs=None):
        if gram is not None:
            if corr is None or nobs is None:
                raise ValueError("gram needs corr and nobs alongside it")
            g = np.ascontiguousarray(gram, dtype=np.float64).ravel()
            c = np.ascontiguousarray(corr, dtype=np.float64)
            p = c.size
            if g.size != p * p:
                raise ValueError(f"gram is {g.size} entries; expected {p*p}")
            self.p, self.nobs, self.g, self.c0 = p, int(nobs), g, c
        else:
            if X is None or y is None:
                raise ValueError("pass X and y, or gram, corr and nobs")
            X = np.ascontiguousarray(X, dtype=np.float64)
            y = np.ascontiguousarray(y, dtype=np.float64)
            if X.ndim != 2 or y.ndim != 1 or X.shape[0] != y.size:
                raise ValueError(
                    f"X is {X.shape} and y is {y.shape}; expected (n, p) "
                    "and (n,)")
            self.nobs, self.p = X.shape
            self.g = np.ascontiguousarray((X.T @ X).ravel())
            self.c0 = np.ascontiguousarray(X.T @ y)
            self.X, self.y = X, y


    # ------------------------- choosing lambdas -------------------------

    def lambda_max(self, l1_ratio=1.0):
        """The smallest penalty that leaves every coefficient at zero.

        Above it the solution is exactly zero, so a path that starts
        here starts where the first coefficient is about to enter --
        which is the only scale-free place to start, since the penalty
        is compared against correlations on the features' own scale.
        """
        
        return float(np.max(np.abs(self.c0))) / (self.nobs * l1_ratio)

    def lambda_grid(self, num=100, eps=1e-3, l1_ratio=1.0):
        """A log-spaced path from lambda_max down to eps * lambda_max.

        The same construction scikit-learn uses, and the same default
        ratio; give the result to fit_path, which expects descending
        lambdas.
        """
        hi = self.lambda_max(l1_ratio)
        return hi * np.logspace(0, np.log10(eps), int(num))

    # ---------------------------- fitting ----------------------------

    def fit(self, lam, **kw):
        """Coefficients at one lambda.

        A single penalty is the one-element special case of the path:
        the Gram matrix was built in the constructor, so this costs one
        descent and nothing per row -- and a warm-started path over a
        whole grid costs barely more, which is why fit_path is the
        primary interface rather than this convenience.
        """
        return self.fit_path([lam], **kw)[0]

    def fit_path(self, lambdas, tol=1e-8, chunk=20, max_sweeps=100000,
                 l1_ratio=1.0):
        """Coefficients per lambda, each warm-started from the last.

        Returns an array of shape (len(lambdas), p).  Give lambdas in
        descending order: that is what makes the warm start pay.
        """
        lambdas = np.asarray(lambdas, dtype=np.float64)
        beta, c = np.zeros(self.p), self.c0.copy()
        prev = np.empty(self.p)
        out = np.empty((lambdas.size, self.p))
        for i, lam in enumerate(lambdas):
            swept = 0
            while swept < max_sweeps:
                prev[:] = beta
                kernel.enet_descend(self.g, c, beta,
                                    float(lam) * l1_ratio,
                                    float(lam) * (1.0 - l1_ratio), chunk,
                                    float(self.nobs), self.p)
                swept += chunk
                if np.max(np.abs(beta - prev)) < tol * _scale(beta):
                    break
            out[i] = beta
        return out


    def bootstrap(self, lam, n_boot=200, l1_ratio=1.0, seed=None,
                  force_cpu=False, **kw):
        """Pairs-bootstrap coefficients at one lambda, (n_boot, p).

        Each resample draws rows with replacement; its Gram matrix is
        X' diag(m) X with the multiplicity counts m, formed as Xs' Xs
        for Xs = diag(sqrt m) X so that numpy takes the symmetric
        rank-k product (dsyrk, half the flops of a general product)
        -- one BLAS call per resample -- and the descents run as one
        batch: on the GPU one block of threads per resample over its
        own Gram, since the problems are independent.  Needs the
        design matrix, so it is unavailable when the model was built
        from a Gram matrix alone.
        """
        if not hasattr(self, "X"):
            raise ValueError("bootstrap needs X; construct from X and y")
        rng = np.random.default_rng(seed)
        B = int(n_boot)
        grams = np.empty((B, self.p * self.p))
        corrs = np.empty((B, self.p))
        for b in range(B):
            m = rng.multinomial(self.nobs,
                                np.full(self.nobs, 1.0 / self.nobs))
            Xs = self.X * np.sqrt(m)[:, None]
            grams[b] = (Xs.T @ Xs).ravel()
            corrs[b] = self.X.T @ (m * self.y)
        lams = (np.ascontiguousarray(lam, dtype=np.float64)
                if np.ndim(lam) else np.full(B, float(lam)))
        if not force_cpu:
            beta = _grid_descend(grams, corrs, lams, self.p, 0,
                                 l1_ratio=l1_ratio, nobs=float(self.nobs),
                                 **kw)
            if beta is not None:
                return beta
        return _batch_descend_multi(grams, corrs, lams, self.nobs, self.p,
                                    l1_ratio=l1_ratio, force_cpu=True,
                                    kernel_fn=kernel.enet_descend, **kw)

    def fit_path_batch(self, lambdas, tol=1e-8, chunk=20,
                       max_sweeps=100000, force_cpu=False, l1_ratio=1.0):
        """Coefficients per lambda, every lambda solved from zero.

        Independent problems, so they go to the GPU together when one
        is available: one launch, one block of threads per lambda, all
        sharing this Gram matrix.  This is the shape of a
        cross-validation grid, where warm starting across lambdas is
        not on offer anyway.
        """
        lambdas = np.ascontiguousarray(lambdas, dtype=np.float64)
        batch = lambdas.size
        if not force_cpu:
            beta = _grid_descend(self.g[None, :], self.c0[None, :], lambdas,
                                 self.p, 0, tol=tol, chunk=chunk,
                                 max_sweeps=max_sweeps, l1_ratio=l1_ratio,
                                 nobs=float(self.nobs))
            if beta is not None:
                return beta
            # a device that refused the work is not a reason to fail
        beta = np.zeros((batch, self.p))
        c = np.tile(self.c0, (batch, 1))
        prev = np.empty(self.p)
        for t in range(batch):
            bt, ct, swept = beta[t], c[t], 0
            while swept < max_sweeps:
                prev[:] = bt
                kernel.enet_descend(self.g, ct, bt,
                                    float(lambdas[t]) * l1_ratio,
                                    float(lambdas[t]) * (1.0 - l1_ratio), chunk,
                                    float(self.nobs), self.p)
                swept += chunk
                if np.max(np.abs(bt - prev)) < tol * _scale(bt):
                    break
        return beta


class DerivedLasso:
    """Lasso from the design matrix, by the kernel the translator derived.

    CovLasso above is the usable one: numpy forms the Gram matrix, a
    hand-written sweep (lasso-cov.scm) runs over it, and cross-
    validation, bootstrap and the GPU grid all feed that sweep their
    own Gram matrices.  This class exists to show the translator's
    work instead.  Its kernel is examples/kernel-only/lasso-design.scm
    -- the residual-form coordinate descent, the algorithm inside
    scikit-learn's Lasso(precompute=False), written as flat loops over
    X as numpy holds it (n rows of p), the residual and the column
    norms taken inside, no Gram matrix in sight -- translated with
    --derive and --blas:
    the translator raised the loops to the array algebra, replaced the
    residual by the memo c = X'r kept current through a Gram matrix it
    hoisted in front of the penalty path, read the column norms off
    that Gram's diagonal, folded the products into one dsyrk and two
    dgemv calls, and put the result under a test -- fewer columns than
    rows, and rounds enough to earn the Gram back -- with the original
    sweep in the else branch: scikit-learn's precompute='auto' rule,
    derived.  Nothing in it is written at the Gram level by hand, and
    numpy prepares nothing: X and y go in as they are.

    Three variants of the same derivation can be built: 'cublas'
    (--derive --cublas: the products on the device, X uploaded once per
    fit_path call), 'blas' (--derive --blas, CBLAS) and 'loops'
    (--derive alone: the products by the translator's own
    scm2cpp-loops.hpp, no library).  backend=None takes the best one
    this machine built and can run -- cublas only when a device
    answers -- and derived_backend() says which that is; backend='blas'
    etc. insists.

    The constructor only checks shapes and keeps X (C-contiguous, as
    numpy makes it) and y; everything else happens inside fit_path.

    Convergence is the kernel's: a sweep in which no coefficient moved
    by more than tol (absolute) ends the fit at that lambda, max_sweeps
    bounds it; tol=0.0 asks for the exact fixed point.  Same objective
    as CovLasso.
    """

    def __init__(self, X, y, backend=None):
        if backend is None:
            backend = derived_backend()
            if backend is None:
                raise ImportError(
                    "scm2cpp_learn: the derived kernel was not built; "
                    "reinstall the package (pip install --force-reinstall "
                    "scm2cpp-learn)")
        elif backend not in _DERIVED:
            raise ValueError(f"derived kernel backend {backend!r} is not built; "
                             f"built: {sorted(_DERIVED)}")
        self.backend = backend
        self._kernel = _DERIVED[backend]
        X = np.ascontiguousarray(X, dtype=np.float64)
        y = np.ascontiguousarray(y, dtype=np.float64)
        if X.ndim != 2 or y.ndim != 1 or X.shape[0] != y.size:
            raise ValueError(
                f"X is {X.shape} and y is {y.shape}; expected (n, p) and (n,)")
        self.nobs, self.p = X.shape
        self.X, self.y = X, y
        self._c0 = None

    @property
    def c0(self):
        # X'y, needed only to place the penalty grid
        if self._c0 is None:
            self._c0 = self.X.T @ self.y
        return self._c0

    def lambda_max(self):
        return float(np.max(np.abs(self.c0))) / self.nobs

    def lambda_grid(self, num=100, eps=1e-3):
        hi = self.lambda_max()
        return hi * np.logspace(0, np.log10(eps), int(num))

    def fit(self, lam, **kw):
        return self.fit_path([lam], **kw)[0]

    def fit_path(self, lambdas, tol=1e-8, max_sweeps=100000):
        """Coefficients per lambda, warm-started, shape (len(lambdas), p).

        One call into the derived kernel: it takes the residual and
        the column norms (off the Gram's diagonal when p < n),
        builds the Gram matrix, walks the penalties, and leaves the
        coefficient at each in a row of the result.  tol is the largest move of
        one coefficient in a sweep below which that lambda is done.  The
        kernel's value, the sweeps run over the whole path, is kept as
        n_iter_.
        """
        lams = np.ascontiguousarray(lambdas, dtype=np.float64).ravel()
        beta = np.zeros(self.p)
        resid = np.empty(self.nobs)      # filled by the kernel from y
        xnorm = np.empty(self.p)         # the column norms, taken inside
        betas = np.zeros(lams.size * self.p)
        self.n_iter_ = int(self._kernel.lasso_design(
            self.X, self.y, resid, xnorm, beta, lams, betas, int(max_sweeps), float(tol),
            self.nobs, self.p, lams.size))
        return betas.reshape(lams.size, self.p)


class DesignLasso(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``Lasso`` interface over DerivedLasso: fit(X, y)
    centres the data when ``fit_intercept`` and runs the derived kernel
    at one penalty ``alpha``, same objective as GramLasso.  ``tol`` is
    the kernel's (the largest absolute move of one coefficient in a
    sweep), ``max_iter`` its sweep cap and ``backend`` DerivedLasso's.

    Attributes after fit: coef_, intercept_, n_iter_ (the sweeps the
    kernel ran), n_features_in_.
    """

    def __init__(self, alpha=1.0, *, fit_intercept=True, tol=1e-8, max_iter=100000,
                 backend=None):
        self.alpha, self.fit_intercept, self.tol, self.max_iter = alpha, fit_intercept, tol, max_iter
        self.backend = backend

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        Xc, yc, xm, ym = _centered(X, y, self.fit_intercept)
        m = DerivedLasso(Xc, yc, backend=self.backend)
        self.coef_ = m.fit(float(self.alpha), tol=float(self.tol), max_sweeps=int(self.max_iter))
        self.n_iter_ = m.n_iter_
        _warn_at_cap(self.n_iter_, self.max_iter, _CD_CAP)
        self.intercept_ = float(ym - xm @ self.coef_)
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class CovLassoCV(Tagged, RegressorMixin, BaseEstimator):
    """Cross-validated lasso, scikit-learn's LassoCV semantics.

    The lambda grid comes from the full data (lambda_max down, the
    sklearn construction), and validation error is one matrix product
    per fold.  alpha_ minimises the mean validation MSE, ties going to
    the larger penalty as in scikit-learn, and coef_ is the refit on all
    rows at alpha_.

    cv is a number of folds -- contiguous splits in row order,
    scikit-learn's KFold(shuffle=False) -- or a splitter with a split
    method (TimeSeriesSplit, KFold(shuffle=True), ...) or an iterable of
    (train, test) index arrays.  A fold's training Gram is formed the
    cheapest way its rows allow: as the full Gram minus the test rows'
    when train is the complement of test, as a running sum when the
    training sets are growing prefixes (TimeSeriesSplit), and from its
    own rows otherwise.

    fit_intercept=True centres each fold's training data -- the Gram
    corrected by its means, not a centred copy -- and its test rows by
    the same means, as LassoCV does; the default False keeps the data
    as given (the fit through the origin this class has always made).

    With a GPU the whole grid -- folds by num penalties, each from
    zero -- is one launch with one block of threads per problem, the
    fold's Gram matrix shared by its problems; on the CPU each fold's
    path is walked warm.  force_cpu picks the CPU path; force_gpu is
    accepted for compatibility (the GPU is now taken whenever it is
    there and force_cpu is not set).

    solver="lars" (lasso only, l1_ratio=1) solves each fold, and the
    refit, by the translated least angle regression over the same Gram
    (``examples/kernel-only/lars.scm``, method "lasso", the path
    recorded) and reads the solutions at the grid off the path, which is
    piecewise linear in alpha: exact up to rounding, with no tolerance,
    and with a cost set by the number of path steps rather than by
    conditioning.  Coordinate descent needs many sweeps when the columns
    are strongly correlated (moving averages over overlapping windows,
    say); there LARS is much faster.  Columns equal up to a factor are
    cut to one first (two of them break the path), and a grid point
    whose solution misses the optimality conditions is finished by
    coordinate descent (n_polished_ counts them).  The default "cd" is
    the descent.

    working_set=k (with solver="lars", a dense X) is for a design too
    wide for its Gram matrix (p x p: 309 GB at p = 196574).  Each fold,
    and the refit, is solved on a working set of columns: first the k
    most correlated with y; then, while a column outside the set breaks
    the optimality conditions at some grid point (|gradient| > alpha, to
    1e-5 relative, checked over all p columns), the k worst of them
    join it and the set is solved again.  When none does, every grid
    solution is a solution of the whole problem -- checked, not assumed
    -- so the fit is the one the full Gram gives, in memory O(n p) plus
    the working set's Gram.  The data is centred as a copy here.  The
    default None forms the full Gram.

    Attributes after fit: alphas_, mse_path_ (num, n_folds), alpha_,
    coef_, intercept_; with solver="lars" also n_polished_ and n_iter_ (the refit's
    path steps); with working_set also working_set_, the (rounds,
    columns in the final set) of each fold and, last, of the refit.
    """

    def __init__(self, cv=5, num=100, eps=1e-3, tol=1e-8, l1_ratio=1.0,
                 force_cpu=False, force_gpu=False, n_jobs=1, fit_intercept=False,
                 solver="cd", working_set=None):
        # Folds are independent, the descent is a ctypes call and the
        # products are BLAS calls, both of which release the GIL, so
        # plain threads scale the CPU path across folds. Default 1:
        # sequential, like scikit-learn's n_jobs=None.
        self.cv, self.num, self.eps, self.tol = cv, num, eps, tol
        self.l1_ratio, self.force_cpu, self.force_gpu = l1_ratio, force_cpu, force_gpu
        self.n_jobs, self.fit_intercept = n_jobs, fit_intercept
        self.solver = solver
        self.working_set = working_set

    def _ws_grid(self, Xc, yc):
        """The lasso solutions at alphas_ (rows, p columns) for centred
        Xc, yc by _lars_grid on a working set S of columns, with the
        (rounds, columns of S) it took.

        S starts as the working_set columns most correlated with yc.
        After each solve the gradient Xc'(yc - Xc b)/n of every grid
        solution is formed over all columns; a column outside S whose
        gradient exceeds alpha (1e-5 relative, the tolerance the path
        itself is held to) breaks the optimality conditions, and the
        working_set worst of them join S.  The loop ends when no column
        breaks them.  Columns equal up to a factor are cut by _lars_grid
        as before; one of larger norm outside S shows up as a violation
        and takes its copy's place."""
        n, p = Xc.shape
        k = int(self.working_set)
        a = self.alphas_
        den = np.where(a > 0, a, 1.0)
        c = Xc.T @ yc
        S = np.sort(np.argsort(-np.abs(c), kind="stable")[:min(k, p)])
        rounds = 0
        while True:
            rounds += 1
            XS = Xc[:, S]
            BS, it = self._lars_grid(XS.T @ XS, c[S], n)
            R = yc[:, None] - XS @ BS.T
            viol = (np.abs(Xc.T @ R) / n - a[None, :]) / den[None, :]
            viol[S] = 0.0
            worst = viol.max(axis=1)
            bad = np.flatnonzero(worst > 1e-5)
            if bad.size == 0:
                B = np.zeros((len(a), p))
                B[:, S] = BS
                return B, it, (rounds, int(S.size))
            bad = bad[np.argsort(-worst[bad], kind="stable")[:k]]
            S = np.union1d(S, bad)

    def _fit_working_set(self, X, y):
        """fit for working_set: the same grid, folds, centring,
        validation error, choice and refit as the full Gram's, each
        solve by _ws_grid on a centred copy of its rows."""
        if self.solver != "lars":
            raise ValueError("working_set needs solver='lars'")
        if float(self.l1_ratio) != 1.0:
            raise ValueError("solver='lars' solves the lasso only (l1_ratio=1)")
        if _issparse(X):
            raise ValueError("working_set needs a dense X")
        if int(self.working_set) < 1:
            raise ValueError(f"working_set must be a positive number of columns, got {self.working_set!r}")
        n, num = len(y), int(self.num)
        fi = bool(self.fit_intercept)
        self._lars_polished_ = 0

        def centre(Xt, yt):
            if not fi:
                return Xt, yt, np.zeros(Xt.shape[1]), 0.0
            xm, ym = Xt.mean(axis=0), float(yt.mean())
            return Xt - xm, yt - ym, xm, ym
        # all rows first: the grid starts at their lambda_max, and their
        # solutions at the grid are the refit's, whichever alpha wins
        Xc, yc, xm_all, ym_all = centre(X, y)
        hi = float(np.max(np.abs(Xc.T @ yc))) / n
        self.alphas_ = hi * np.logspace(0, np.log10(float(self.eps)), num)
        B_all, self.n_iter_, info_all = self._ws_grid(Xc, yc)
        del Xc, yc
        folds = self._folds(X, y, n)
        self.mse_path_ = np.empty((num, len(folds)))
        info = [None] * len(folds)

        def one_fold(k):
            train, test = folds[k]
            if train is None:
                tr = np.ones(n, dtype=bool)
                tr[test] = False
            else:
                tr = train
            Xc, yc, xm, ym = centre(X[tr], y[tr])
            B, _, info[k] = self._ws_grid(Xc, yc)
            del Xc
            resid = (X[test] - xm) @ B.T - (y[test] - ym)[:, None]
            self.mse_path_[:, k] = np.mean(resid * resid, axis=0)

        if int(self.n_jobs) > 1:
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=int(self.n_jobs)) as ex:
                list(ex.map(one_fold, range(len(folds))))
        else:
            for k in range(len(folds)):
                one_fold(k)
        # alphas_ descends, so argmin's first hit is the larger penalty
        ib = int(np.argmin(self.mse_path_.mean(axis=1)))
        self.alpha_ = float(self.alphas_[ib])
        self.coef_ = B_all[ib].copy()
        self.intercept_ = ym_all - float(xm_all @ self.coef_)
        self.n_polished_ = self._lars_polished_
        self.working_set_ = info + [info_all]
        return self

    def _lars_grid(self, G, c, nobs):
        """The lasso solutions at alphas_ (rows) for Gram G and
        correlations c, by the translated LARS path interpolated on the
        grid; also the number of path steps.

        Columns equal up to a factor (|correlation| > 1 - 1e-10) are cut
        to the one of largest norm first: the lasso puts the whole
        weight of such a group on that column anyway, and two equal
        columns tie in LARS's correlations and break its Cholesky
        updates.  The path is rerun with twice the steps while it stops
        short of the grid's end.  A grid point whose solution still
        misses the optimality conditions (|gradient| <= alpha, equal on
        the support, to 1e-5 relative) is finished by coordinate
        descent from it."""
        p = c.shape[0]
        G = np.array(G, dtype=np.float64).reshape(p, p)
        c = np.array(c, dtype=np.float64)
        alphas = self.alphas_
        keep = _dedup_columns(G)
        out = np.zeros((len(alphas), p))
        it = 0
        if keep.size:
            q = keep.size
            Gk = np.ascontiguousarray(G[np.ix_(keep, keep)])
            # the path's stopping test compares alpha with an absolute
            # 1.2e-7 (scikit-learn's): solve with the correlations scaled
            # so that the largest alpha is 1 (coefficients and alphas
            # scale with them), and run to just below the grid's end
            sc = float(np.max(np.abs(c[keep]))) / float(nobs)
            sc = sc if sc > 0 else 1.0
            amin = 0.999 * float(alphas[-1]) / sc
            maxiter = 2 * min(int(nobs), q) + 100
            while True:
                path = np.zeros((maxiter + 1, q))
                knots = np.zeros(maxiter + 1)
                it = _classifier_kernels().lars(
                    Gk.copy(), c[keep] / sc, np.zeros(q), path, knots, 1, float(nobs),
                    amin, 1, maxiter, float(np.finfo(np.float64).eps), q)
                if it < maxiter or knots[it] <= amin or maxiter > 64 * q + 1000:
                    break
                maxiter *= 2
            al, coefs = knots[:it + 1] * sc, path[:it + 1] * sc
            # knots descend; grid point a lies between knots k-1 and k
            k = np.searchsorted(-al, -alphas)
            sub = np.empty((len(alphas), q))
            lo = k == 0
            hi = k >= len(al)
            mid = ~(lo | hi)
            sub[lo] = coefs[0]
            sub[hi] = coefs[-1]
            km = k[mid]
            t = (al[km - 1] - alphas[mid]) / (al[km - 1] - al[km])
            sub[mid] = coefs[km - 1] + t[:, None] * (coefs[km] - coefs[km - 1])
            out[:, keep] = sub
        self._lars_polished_ = getattr(self, "_lars_polished_", 0) + _polish_lasso(
            G, c, float(nobs), alphas, out, self.tol)
        return out, int(it)

    def _folds(self, X, y, n):
        """[(train, test)] with train None when it is test's complement;
        test (and a non-None train) is an index array or a slice."""
        if isinstance(self.cv, (int, np.integer)):
            # contiguous folds in row order, sizes as even as they come --
            # sklearn's KFold(shuffle=False)
            bounds = np.linspace(0, n, int(self.cv) + 1).astype(int)
            return [(None, slice(lo, hi)) for lo, hi in zip(bounds[:-1], bounds[1:])]
        splits = self.cv.split(X, y) if hasattr(self.cv, "split") else self.cv
        folds = []
        for tr, te in splits:
            tr, te = np.asarray(tr, dtype=np.intp), np.asarray(te, dtype=np.intp)
            seen = np.zeros(n, dtype=bool)
            seen[tr] = True
            if tr.size + te.size == n and not seen[te].any() and seen.sum() == tr.size:
                folds.append((None, te))
            elif tr.size and tr[0] == 0 and tr[-1] == tr.size - 1 and np.all(np.diff(tr) == 1):
                folds.append((slice(0, tr.size), te))
            else:
                folds.append((tr, te))
        if not folds:
            raise ValueError("cv produced no folds")
        return folds

    def _fold_stats(self, X, y, n, raw, train, test, prefix):
        """(Gram, correlations, nobs, x mean, y mean) of a fold's training
        rows, centred when fit_intercept.  prefix is [rows, G, c, sx, sy]
        of the last prefix formed, advanced in place."""
        G, c0 = raw.g.reshape(raw.p, raw.p), raw.c0
        if train is None:
            Xf, yf = X[test], y[test]
            Gt, ct = G - Xf.T @ Xf, c0 - Xf.T @ yf
            nt = n - yf.shape[0]
            sx, sy = self._sx - Xf.sum(axis=0), self._sy - yf.sum()
        elif isinstance(train, slice):
            # growing prefixes: add the rows since the last one
            a, b = prefix[0], train.stop
            if b < a:
                prefix[:] = [0, np.zeros_like(G), np.zeros_like(c0), np.zeros(raw.p), 0.0]
                a = 0
            Xd, yd = X[a:b], y[a:b]
            prefix[1] = prefix[1] + Xd.T @ Xd
            prefix[2] = prefix[2] + Xd.T @ yd
            prefix[3] = prefix[3] + Xd.sum(axis=0)
            prefix[4] = prefix[4] + yd.sum()
            prefix[0] = b
            Gt, ct, nt, sx, sy = prefix[1].copy(), prefix[2].copy(), b, prefix[3], prefix[4]
        else:
            Xt, yt = X[train], y[train]
            Gt, ct, nt = Xt.T @ Xt, Xt.T @ yt, yt.shape[0]
            sx, sy = Xt.sum(axis=0), yt.sum()
        if not self.fit_intercept:
            return Gt, ct, nt, np.zeros(raw.p), 0.0
        xm, ym = sx / nt, sy / nt
        nm2 = nt * xm * xm
        if np.all(np.diagonal(Gt) - nm2 > 1e-4 * nm2):
            Gt -= np.outer(xm, nt * xm)
            ct -= nt * xm * ym
        else:
            # a column whose mean dwarfs its spread: the correction would
            # cancel its digits (see _centered_gram), so centre the rows
            if train is None:
                keep = np.ones(n, dtype=bool)
                keep[test] = False
                Xt, yt = X[keep], y[keep]
            else:
                Xt, yt = X[train], y[train]
            Xc = Xt - xm
            Gt, ct = Xc.T @ Xc, Xc.T @ (yt - ym)
        return Gt, ct, nt, xm, ym

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        if self.working_set is not None:
            return self._fit_working_set(X, y)
        n = len(y)
        num = int(self.num)
        tol, l1_ratio = float(self.tol), float(self.l1_ratio)
        raw = CovLasso(X, y)
        self._sx, self._sy = X.sum(axis=0), float(y.sum())
        if self.fit_intercept:
            G, c, xm, ym = _centered_gram(X, y, True)
            full = CovLasso(gram=G, corr=c, nobs=n)
            self._xm, self._ym = xm, float(ym)
        else:
            full = raw
            self._xm, self._ym = np.zeros(X.shape[1]), 0.0
        self.alphas_ = full.lambda_grid(num=num, eps=float(self.eps),
                                        l1_ratio=l1_ratio)
        folds = self._folds(X, y, n)
        self.mse_path_ = np.empty((num, len(folds)))
        if self.solver not in ("cd", "lars"):
            raise ValueError(f"solver must be 'cd' or 'lars', got {self.solver!r}")
        lars = self.solver == "lars"
        self._lars_polished_ = 0
        if lars and l1_ratio != 1.0:
            raise ValueError("solver='lars' solves the lasso only (l1_ratio=1)")
        self._full = full
        if cuda_available() and not self.force_cpu and not lars:
            done = self._fit_gpu(X, y, raw, full, folds, n)
            if done is not None:
                return done

        prefix = [0, np.zeros((raw.p, raw.p)), np.zeros(raw.p), np.zeros(raw.p), 0.0]

        def one_fold(k, stats=None):
            train, test = folds[k]
            Gt, ct, nt, xm, ym = stats or self._fold_stats(X, y, n, raw, train, test, prefix)
            m = CovLasso(gram=Gt.ravel(), corr=ct, nobs=nt)
            # The warm-started path: after the Gram, each lambda resumes
            # where the previous stopped and costs O(p) per moving
            # coordinate. That warm path is what makes searching the
            # alpha grid cheap -- the grid costs barely more than its
            # hardest single alpha.
            if lars:
                path, _ = self._lars_grid(Gt, ct, nt)
            else:
                path = m.fit_path(self.alphas_, tol=tol, l1_ratio=l1_ratio)
            resid = (X[test] - xm) @ path.T - (y[test] - ym)[:, None]
            self.mse_path_[:, k] = np.mean(resid * resid, axis=0)

        if int(self.n_jobs) > 1:
            from concurrent.futures import ThreadPoolExecutor
            # a prefix sum runs in fold order, so a prefix fold's statistics
            # are formed here and only the descents run in the threads
            pre = {k: self._fold_stats(X, y, n, raw, *folds[k], prefix)
                   for k in range(len(folds)) if isinstance(folds[k][0], slice)}
            with ThreadPoolExecutor(max_workers=int(self.n_jobs)) as ex:
                list(ex.map(lambda k: one_fold(k, pre.get(k)), range(len(folds))))
        else:
            for k in range(len(folds)):
                one_fold(k)
        return self._finish(full)

    def _fit_gpu(self, X, y, raw, full, folds, n):
        # Every fold and every alpha is an independent problem, so all of
        # them go to the device as one batch, one block per problem,
        # the problems of a fold sharing its Gram on the device.  Fold
        # sizes may differ; the kernel only ever uses lam through the
        # product lam * nobs, so each problem's nobs is absorbed into its
        # lambda and nobs is passed as 1 -- exact, not approximate.
        # Returns None when the device declined, and the CPU path takes
        # over.
        p_ = full.p
        num, nf = int(self.num), len(folds)
        grams = np.empty((nf, p_ * p_))
        corrs = np.empty((nf, p_))
        nobs_k = np.empty(nf)
        means = []
        prefix = [0, np.zeros((p_, p_)), np.zeros(p_), np.zeros(p_), 0.0]
        for k, (train, test) in enumerate(folds):
            Gt, ct, nt, xm, ym = self._fold_stats(X, y, n, raw, train, test, prefix)
            grams[k], corrs[k], nobs_k[k] = Gt.ravel(), ct, nt
            means.append((xm, ym))
        lams = (np.tile(self.alphas_, nf) * np.repeat(nobs_k, num))
        betas = _grid_descend(grams, corrs, lams, p_, 0, tol=float(self.tol),
                              l1_ratio=float(self.l1_ratio))
        if betas is None:
            return None
        betas = betas.reshape(nf, num, p_)
        for k, (train, test) in enumerate(folds):
            xm, ym = means[k]
            resid = (X[test] - xm) @ betas[k].T - (y[test] - ym)[:, None]
            self.mse_path_[:, k] = np.mean(resid * resid, axis=0)
        return self._finish(full)

    def _finish(self, full):
        mean = self.mse_path_.mean(axis=1)
        # alphas_ descends, so argmin's first hit is the larger penalty
        ib = int(np.argmin(mean))
        self.alpha_ = float(self.alphas_[ib])
        if self.solver == "lars":
            path, self.n_iter_ = self._lars_grid(full.g.reshape(full.p, full.p), full.c0,
                                                 full.nobs)
            self.coef_ = path[ib].copy()
            self.n_polished_ = self._lars_polished_
        else:
            self.coef_ = full.fit(self.alpha_, tol=float(self.tol),
                                  l1_ratio=float(self.l1_ratio))
        self.intercept_ = self._ym - float(self._xm @ self.coef_)
        del self._sx, self._sy, self._xm, self._ym, self._full
        return self

    def predict(self, X):
        return pred_x(self, X) @ self.coef_ + self.intercept_


class GramElasticNet(Tagged, RegressorMixin, BaseEstimator):
    """scikit-learn's ``ElasticNet(precompute=True)`` interface over
    CovLasso: fit(X, y) centres the data when ``fit_intercept``, forms
    the Gram matrix once and runs the covariance sweep at ``alpha``,

        (1 / 2 n) ||y - X b - b0||^2 + alpha l1_ratio ||b||_1
                  + (alpha / 2)(1 - l1_ratio) ||b||^2.

    ``tol`` is CovLasso's (the largest coefficient move in a sweep,
    relative to the coefficients' size) and ``max_iter`` its sweep cap.
    For a whole path or a grid, CovLasso itself (fit_path,
    fit_path_batch) is the faster interface.

    A scipy.sparse X is taken: X'X by csr-gram, its intercept by the
    n xm xm' correction (as scikit-learn's sparse coordinate descent
    keeps X uncentred too).

    Attributes after fit: coef_, intercept_, n_features_in_.
    """
    _sparse = True

    def __init__(self, alpha=1.0, *, l1_ratio=0.5, fit_intercept=True, tol=1e-8,
                 max_iter=100000):
        self.alpha, self.l1_ratio, self.fit_intercept = alpha, l1_ratio, fit_intercept
        self.tol, self.max_iter = tol, max_iter

    def fit(self, X, y):
        X, y = fit_xy(self, X, y)
        n, p = X.shape
        G, c, xm, ym = _centered_gram(X, y, self.fit_intercept)
        g = np.ascontiguousarray(G.ravel())
        c = np.ascontiguousarray(c)
        lam, r = float(self.alpha), float(self.l1_ratio)
        tol, cap = float(self.tol), int(self.max_iter)
        beta, prev = np.zeros(p), np.empty(p)
        swept = 0
        # CovLasso.fit_path's loop at one lambda, counting the sweeps
        while swept < cap:
            chunk = min(20, cap - swept)
            prev[:] = beta
            kernel.enet_descend(g, c, beta, lam * r, lam * (1.0 - r), chunk, float(n), p)
            swept += chunk
            if np.max(np.abs(beta - prev)) < tol * _scale(beta):
                break
        else:
            if cap > 0:
                warnings.warn(_CD_CAP, _convergence_warning(), stacklevel=2)
        self.coef_, self.n_iter_ = beta, swept
        self.intercept_ = float(ym - xm @ self.coef_)
        return self

    def predict(self, X):
        X = pred_x(self, X)
        return (_dot(X, self.coef_) if _issparse(X) else X @ self.coef_) + self.intercept_


class GramLasso(GramElasticNet):
    """scikit-learn's ``Lasso(precompute=True)`` interface over CovLasso:
    GramElasticNet with l1_ratio 1.

    Attributes after fit: coef_, intercept_, n_features_in_.
    """

    def __init__(self, alpha=1.0, *, fit_intercept=True, tol=1e-8, max_iter=100000):
        self.alpha, self.fit_intercept, self.tol, self.max_iter = alpha, fit_intercept, tol, max_iter

    @property
    def l1_ratio(self):
        return 1.0
