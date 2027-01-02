# scm2cpp-learn

[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/niitsuma/scm2cpp/blob/master/notebooks/compare-sklearn.ipynb)

*[Japanese (README.ja.md)](README.ja.md)*

About fifty scikit-learn estimators -- the lasso and its relatives,
ridge and RidgeCV, SVMs, GLMs, PCA, KernelPCA, LDA, TruncatedSVD,
mixtures, feature selection and more -- each written in Scheme and
translated to C++ by [scm2cpp](https://github.com/niitsuma/scm2cpp),
with BLAS/LAPACK, OpenMP and an optional GPU path.

Up to 0.17.0 this package was published as `scm2cpp-lasso` (imported as
`scm2cpp_lasso`). That name still installs it: `scm2cpp-lasso` 0.18.0
depends on this package, and `import scm2cpp_lasso` gives this module,
with a DeprecationWarning.

```console
$ pip install scm2cpp-learn
```

On Linux x86_64, macOS arm64 (macOS 15 or later) and Windows AMD64
this installs a wheel: compiled, nothing to build, OpenBLAS inside.
Elsewhere pip builds the sdist, which needs a C++17 compiler and
nothing else.  The wheels carry no GPU code (a wheel cannot know the device); for the GPU builds, install
from the sdist on a machine with `nvcc` on the path:

```console
$ pip install --no-binary scm2cpp-learn scm2cpp-learn
```

Built from the sdist, the products and the eigen- and singular value
problems go to Intel MKL where pkg-config knows it
(`mkl-dynamic-lp64-gomp`, GNU OpenMP threading, as Gentoo's
`sci-libs/mkl` installs it), else to an OpenBLAS with LAPACKE, else to
the translated loops; `SCM2CPP_NO_MKL=1` skips MKL.  The translated
loops that the dependence test proves independent, and the products
where there is no CBLAS, run on OpenMP where
the compiler has it (`SCM2CPP_NO_OPENMP=1` builds them serial).  Both
use every core unless told otherwise: `OMP_NUM_THREADS` (and
`MKL_NUM_THREADS` / `OPENBLAS_NUM_THREADS`) set the threads.  The
translated loops take one thread per physical core by default (on
Linux; `SCM2CPP_OMP_THREADS=n` for another number, and
`OMP_NUM_THREADS=n` is taken as given): two per core, OpenMP's own
default, made a LARS path five to twenty times slower whenever the
machine had other work.  Where every core is busy with other
processes, start Python with `OMP_WAIT_POLICY=passive`.

The batched GPU solver, the cuBLAS variants and the `--cuda`
estimators are then built as well, for the GPU of that machine; without
`nvcc` the package installs and works exactly the same, minus those.
On another model of GPU, or under a driver that refuses the code,
`cuda_available()` is `False` and everything runs on the CPU.

Three of a hundred candidate columns carry the signal; the solver is
asked which, and answers with them and nothing else:

```python
import numpy as np
from scm2cpp_learn import CovLasso

rng = np.random.default_rng(0)
X = rng.standard_normal((500, 100))          # 500 rows, 100 candidates
beta = np.zeros(100)
beta[[7, 23, 61]] = [2.0, -1.5, 0.8]         # only three of them matter
y = X @ beta + 0.1 * rng.standard_normal(500)

model = CovLasso(X, y)                       # the Gram matrix, built once
path = model.fit_path(model.lambda_grid())   # 100 lambdas, warm-started

fit = path[60]
for j in np.flatnonzero(np.abs(fit) > 1e-6):
    print(f"  x{j:<3} {fit[j]:+.3f}")
```

```console
  x7   +1.965
  x23  -1.474
  x61  +0.770
```

The other 97 are exactly zero -- that is what the penalty is for -- and
the coefficients are the planted ones, shrunk toward zero by it.

The rest of the interface:

```python
from scm2cpp_learn import cuda_available

lambdas = model.lambda_grid(num=100)        # from lambda_max down
path = model.fit_path(lambdas)              # warm-started, sequential
grid = model.fit_path_batch(lambdas)        # every lambda from zero
one = model.fit(lambdas[60])                # a single lambda, if you must
print("GPU:", cuda_available())
```

`fit` is the one-element special case of `fit_path` -- the Gram matrix
was built in the constructor, so a whole warm-started path costs barely
more than one penalty, which is why the path is the primary interface.

The objective is scikit-learn's, with `fit_intercept=False`:

    (1 / 2 nobs) ||y - X b||^2 + lam ||b||_1

Penalties are compared against correlations on the features' own
scale, so the useful range of `lam` depends on the data.
`lambda_max()` is the smallest penalty that leaves every coefficient
at zero, and `lambda_grid()` walks down from it -- the construction
scikit-learn uses.  If your columns differ wildly in scale, standardize
them first; this solver does not do it for you.

## scikit-learn compatibility

From 0.14.0 every estimator with a `fit(X, y)` (or `fit(X)`) derives
from scikit-learn's `BaseEstimator` and the matching mixin, so `clone`,
`get_params` / `set_params`, `GridSearchCV`, `Pipeline` and
`cross_val_score` take them, and all 55 pass
`sklearn.utils.estimator_checks.check_estimator` (`check-sklearn.py`
runs it; the one expected failure is `LBFGSLogisticRegressionCV`'s
`n_iter_` of 0 for a C whose warm start is already converged, which
scikit-learn's own `LogisticRegressionCV` reports on the same data).
scikit-learn stays optional: without it a numpy-only stand-in gives
`get_params`, `set_params`, `score` and the same input checks.

```python
from sklearn.model_selection import GridSearchCV
from scm2cpp_learn import GramLasso

GridSearchCV(GramLasso(), {"alpha": [0.01, 0.1, 1.0]}, cv=5).fit(X, y)
```

`CovLasso`, `CovRidge`, `DerivedLasso`, `CovLogistic`,
`CovGroupLasso` and `CovMultiTaskLasso` keep their
data-in-the-constructor interface, which solves a whole path at once;
each has a `fit(X, y)` form with the intercept beside it (0.15.0):

| data in the constructor | `fit(X, y)` | scikit-learn |
|---|---|---|
| `CovLasso` | `GramLasso`, `GramElasticNet` | Lasso, ElasticNet |
| `CovRidge` | `GramRidge` | Ridge |
| `DerivedLasso` | `DesignLasso` | Lasso |
| `CovLogistic` | `GramLogisticRegression` | LogisticRegression(l1_ratio=1, solver="liblinear") |
| `CovGroupLasso` | `GramGroupLasso` (`groups=None`: the lasso) | (none) |
| `CovMultiTaskLasso` | `GramMultiTaskLasso`, `GramMultiTaskElasticNet` | MultiTaskLasso, MultiTaskElasticNet |

Against scikit-learn on 400 x 30 with an intercept: `DesignLasso` and
`GramGroupLasso(groups=None)` agree with `Lasso` to 1.5e-10, the
multi-task pair with `MultiTaskLasso` / `MultiTaskElasticNet` to
5e-14, and `GramLogisticRegression` reaches liblinear's objective to
eight digits with the same predictions.

Against the class each one wraps (one alpha, one core), which fits no
intercept and is unchanged: with `fit_intercept=False` the input checks
add 15 to 30 us a call (up to +50% on a 0.06 ms fit) and the finiteness
sum 8 to 14% on 20000 x 200 (none under `assume_finite`); with the
intercept, the column means add 20 to 30% on 20000 x 200 for the
Gram-matrix ones, which correct X'X
for the means rather than copy X to centre it, and about 55% for
`DesignLasso`, whose kernel needs the centred X itself.
`GramLogisticRegression` is slower than liblinear by its algorithm, 2.5x
at 20000 x 200 and more on small problems; `L1LogisticRegression` is
the fast one for that problem.

What it costs is the input checks: X must be a finite 2-D float64
array with the feature count of the fit.  A plain C-ordered float64
ndarray is checked directly (one sum for finiteness); anything else (a
list, a DataFrame, another dtype) goes through scikit-learn's
`validate_data`, which raises the errors scikit-learn raises.  The
checks alone, per call (`bench/sklearn-compat-overhead.py --checks`):

| X | fit | predict | predict, 50 rows | validate_data |
|---|---|---|---|---|
| 200 x 10 | 13 us | 7 us | 9 us | 173 us |
| 2000 x 50 | 47 us | 36 us | 9 us | 224 us |
| 20000 x 200 | 2.7 ms | 3.2 ms | 13 us | 3.2 ms |

The finiteness sum is the size-dependent part; under
`sklearn.set_config(assume_finite=True)` every row is about 3 us.
Whole calls, before and after (`bench/sklearn-compat-overhead.py`, 30
estimators, three shapes, the two packages alternating on one core of
a loaded machine): fits of a millisecond or more are unchanged within
the run-to-run spread (about 10%); fits of about 0.1 ms take 10 to
30% (10 to 40 us) longer; predict on 20000 x 200 takes about twice as
long (3 ms to 6 ms, the finiteness sum costing as much as the product
itself), and on small inputs 5 to 10 us longer.

## Estimators at a glance

Every estimator, the scikit-learn estimator it reproduces, the Scheme
kernel under `examples/kernel-only/` it is translated from, the builds
it runs on, and whether Intel's sklearnex accelerates the scikit-learn
side. Builds: *loops* is the plain translation, *BLAS* / *cuBLAS* the
products handed to (cu)BLAS, *--cuda* the translator's GPU kernels
(`gpu_cuda/`), *GPU batch* the hand-written CUDA batch solver; the
package picks the fastest one present.

| class | scikit-learn | Scheme kernel | builds | sklearnex accelerates |
|---|---|---|---|---|
| `GramLasso` | Lasso(precompute=True), fit(X, y) with the intercept, dense or sparse X | `lasso-cov.scm` | CPU | no |
| `GramElasticNet` | ElasticNet(precompute=True), fit(X, y) with the intercept, dense or sparse X | `lasso-cov.scm` | CPU | no |
| `GramRidge` | Ridge, fit(X, y) with the intercept, one or many targets, dense or sparse X | `gram.scm` (Cholesky; dposv) | loops / BLAS | Ridge |
| `GramLinearRegression` | LinearRegression, dense or sparse X, sample_weight | `linreg.scm` (Cholesky; dposv, dpocon) | loops / BLAS | no |
| `FrischNewtonQuantileRegressor` | QuantileRegressor, the L1 penalty and sample_weight included, dense X | `quantile.scm` (Frisch-Newton interior point; dsyrk, dposv) | loops / BLAS | no |
| `LagRidge` | Ridge on the windows of a series (n_lags values against the next horizon), fit(series), the windows never formed | `lag-gram.scm` (`--derive`: running sums of each lag), `gram.scm` | CPU | no |
| `Pelt` | (none; ruptures `Pelt`, least-squares cost), fit(signal) then predict(pen), the optimum for any min_size and jump | `changepoint.scm` (`-I`: running sums) | CPU | - |
| `Binseg` | (none; ruptures `Binseg`, least-squares cost), fit(signal) then predict(n_bkps / pen / epsilon) | `changepoint.scm` (`-I`: running sums) | CPU | - |
| `GramRidgeCV` | RidgeCV (cv=None), leave-one-out over every alpha from one eigenproblem | `ridge-gcv.scm` | loops / BLAS | no |
| `GramMultiTaskLasso` | MultiTaskLasso, fit(X, Y) with the intercept | `lasso-cov.scm` | CPU | no |
| `GramMultiTaskElasticNet` | MultiTaskElasticNet, fit(X, Y) with the intercept | `lasso-cov.scm` | CPU | no |
| `GramGroupLasso` | (none; skglm GroupLasso), fit(X, y) with the intercept | `lasso-cov.scm` | CPU | - |
| `GramLogisticRegression` | LogisticRegression(l1_ratio=1, solver='liblinear'), by majorization | `lasso-cov.scm` | CPU | no |
| `DesignLasso` | Lasso, fit(X, y) with the intercept, from the design | `lasso-design.scm (--derive)` | loops / BLAS / cuBLAS | no |
| `CovLasso` | Lasso, ElasticNet, lasso_path(precompute=True) | `lasso-cov.scm` | CPU; GPU batch (fit_path_batch, bootstrap) | no |
| `CovLassoCV` | LassoCV, ElasticNetCV | `lasso-cov.scm` | CPU; GPU batch | no |
| `DerivedLasso` | lasso_path, from the design | `lasso-design.scm (--derive)` | loops / BLAS / cuBLAS | no |
| `CovMultiTaskLasso` | MultiTaskLasso, MultiTaskElasticNet | `lasso-cov.scm` | CPU | no |
| `CovMultiTaskLassoCV` | MultiTaskLassoCV, MultiTaskElasticNetCV | `lasso-cov.scm` | CPU; GPU batch | no |
| `CovGroupLasso` | (none; skglm GroupLasso) | `lasso-cov.scm` | CPU | - |
| `CovLogistic` | LogisticRegression(penalty='l1'), by majorization | `lasso-cov.scm` | CPU | no |
| `CovRidge` | Ridge(fit_intercept=False), a whole alpha path | `lasso-cov.scm` | CPU | Ridge |
| `CovBayesianRidge` | BayesianRidge | `lasso-cov.scm` | CPU | no |
| `CovARDRegression` | ARDRegression (n >= p) | `ard.scm` | loops / BLAS | no |
| `GramLars` | Lars | `lars.scm` | CPU | no |
| `GramLassoLars` | LassoLars | `lars.scm` | CPU | no |
| `GramLassoLarsIC` | LassoLarsIC | `lars.scm` | CPU; device Gram | no |
| `GramLarsCV` | LarsCV | `lars.scm` | CPU | no |
| `GramLassoLarsCV` | LassoLarsCV | `lars.scm` | CPU; device Gram | no |
| `GramOMP` | OrthogonalMatchingPursuit | `omp.scm` | loops / BLAS | no |
| `GramOMPCV` | OrthogonalMatchingPursuitCV | `omp.scm` | loops / BLAS | no |
| `LBFGSLogisticRegression` | LogisticRegression(solver='lbfgs') | `logistic-lbfgs.scm, lbfgs.scm` | loops / BLAS / --cuda | LogisticRegression |
| `LBFGSLogisticRegressionCV` | LogisticRegressionCV | `logistic-lbfgs.scm, lbfgs.scm` | loops / BLAS / --cuda | no |
| `LBFGSHuberRegressor` | HuberRegressor | `huber.scm, lbfgs.scm` | loops / BLAS / --cuda | no |
| `LBFGSPoissonRegressor` | PoissonRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | no |
| `LBFGSGammaRegressor` | GammaRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | no |
| `LBFGSTweedieRegressor` | TweedieRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | no |
| `LinearSVM` | LinearSVC(loss='hinge') | `svm-liblinear.scm` | CPU | no |
| `L1LinearSVM` | LinearSVC(penalty='l1', dual=False) | `svm-l1.scm` | CPU | no |
| `KernelSVM` | SVC | `svm-smo.scm` | CPU | SVC |
| `LinearSVR` | LinearSVR | `svr-liblinear.scm` | CPU | no |
| `KernelSVR` | SVR | `svm-smo.scm` | CPU | SVR |
| `L1LogisticRegression` | LogisticRegression(penalty='l1', solver='liblinear') | `logistic-l1.scm` | CPU | no |
| `SGDLinearClassifier` | SGDClassifier(shuffle=False) | `sgd.scm` | CPU | no |
| `SGDLinearRegressor` | SGDRegressor(shuffle=False) | `sgd.scm` | CPU | no |
| `SGDPerceptron` | Perceptron(shuffle=False) | `sgd.scm` | CPU | no |
| `LinearRANSAC` | RANSACRegressor (given subsets) | `ransac.scm` | CPU | no |
| `WeiszfeldTheilSen` | TheilSenRegressor | `theilsen.scm` | CPU | no |
| `CDNMF` | NMF(solver='cd') | `nmf-cd.scm (--derive)` | loops / BLAS / cuBLAS | no |
| `CDGraphicalLasso` | GraphicalLasso | `graphical-lasso.scm` | loops / BLAS | no |
| `EMGaussianMixture` | GaussianMixture(covariance_type='full') | `gmm.scm` | loops / BLAS / --cuda | no |
| `ParallelFastICA` | FastICA | `fastica.scm` | loops / BLAS / --cuda | no |
| `CovPCA` | PCA(svd_solver='covariance_eigh') | `pca.scm` | loops / BLAS / cuBLAS | PCA |
| `GramKernelPCA` | KernelPCA (no inverse_transform) | `kernel-pca.scm` | loops / BLAS | no |
| `GramLDA` | LinearDiscriminantAnalysis (svd, lsqr, eigen) | `lda.scm` | loops / BLAS | no |
| `GramTruncatedSVD` | TruncatedSVD on dense or sparse X (exact, as arpack) | `truncated-svd.scm`, `sparse.scm` | loops / BLAS | no |
| `GramPLSRegression`, `GramPLSCanonical`, `GramCCA`, `GramPLSSVD` | PLSRegression, PLSCanonical, CCA, PLSSVD | `pls.scm` | loops / BLAS | no |
| `GramFactorAnalysis` | FactorAnalysis (exact, as svd_method='lapack'; rotations) | `fa.scm` | loops / BLAS | no |
| `f_regression, f_classif` | f_regression, f_classif | `fscore.scm` | loops / BLAS / cuBLAS | no |
| `SelectKBest, SelectPercentile` | SelectKBest, SelectPercentile | `fscore.scm` | loops / BLAS / cuBLAS | no |
| `GramRFE` | RFE(Ridge), RFE(LinearRegression) | `rfe.scm` | loops / BLAS / cuBLAS | inside: Ridge |

## Two kernels: `CovLasso` and `DerivedLasso`

Everything above, and the cross-validation, bootstrap and GPU methods
below, runs on one kernel: numpy forms the Gram matrix, and a
hand-written coordinate-descent sweep over it
(`examples/kernel-only/lasso-cov.scm` in the repository, translated to
C++) does the rest.  That is the usable one.

`DerivedLasso` is the other kernel, and it is there to show the
translator's work rather than to be the better estimator.  Its source
is `examples/kernel-only/lasso-design.scm`: the residual-form
coordinate descent -- the algorithm inside scikit-learn's
`Lasso(precompute=False)` -- written as flat loops over X exactly as
numpy holds it (n rows of p, `x[i*p+j]`), the residual copied from y
and the column norms taken inside, with no Gram matrix anywhere in
it.  The translator's `--derive` turns
that into the Gram form: it raises the loops to an array algebra,
notices that the residual is only ever updated by a scaled column and
read in dot products against columns, replaces it by the memo `c =
X'r` kept current through a Gram matrix it hoists in front of the
penalty path, reads the column norms off that Gram's diagonal, folds
the three products into one `dsyrk` and two `dgemv` calls (`--blas`),
and puts the whole thing under a test,
`(if (and (< p n) (< p (* 100 iters nlam))) ..)`, with the sweep as
written in the else branch: fewer columns than rows -- scikit-learn's
`precompute='auto'` rule, derived rather than written -- and rounds
enough to earn the Gram back.
The C++ of that derivation, as the translator emitted it, is what
`DerivedLasso` calls; numpy prepares nothing -- X and y go in as they
are, no transposed copy, no norms.

```python
from scm2cpp_learn import DerivedLasso, derived_backend

model = DerivedLasso(X, y)                   # X and y; the kernel builds its own Gram
path = model.fit_path(model.lambda_grid())   # one call, the whole warm-started path
print(derived_backend())                     # 'cublas', 'blas' or 'loops': what this machine built
gpu = DerivedLasso(X, y, backend="cublas")   # insist on one
```

A lambda is done when no coefficient moved by more than `tol`
(absolute, default 1e-8) in a sweep, or at `max_sweeps`; `tol=0.0`
asks for the exact fixed point.  Three translations of the one
derivation are committed and `pip` builds what the machine allows:
`--derive --cublas` where the CUDA toolkit is (the three products on
the device through cuBLAS, X uploaded once per `fit_path` call --
taken by default when a device answers), `--derive --blas` where
`cblas.h` and an OpenBLAS are, and `--derive` alone otherwise, the
same program with its products by the functions of `scm2cpp-loops.hpp`,
which need no library.  `check-derived.py` in the package directory runs
the two kernels and scikit-learn on the same path and prints the
differences and the times; on AR(1) designs (rho 0.9), 20 penalties
from lambda_max to 0.01 lambda_max, one core, best of three (load
about 3), whole calls with the Gram matrix wherever it is built:

| n x p                                   | 1,800 x 200 | 5,000 x 1000 | 100,000 x 200 | 100,000 x 500 |
|-----------------------------------------|-------------|--------------|---------------|---------------|
| `DerivedLasso`, cuBLAS (upload included) | 0.003 s     | 0.024 s      | 0.052 s       | 0.11 s        |
| `DerivedLasso`, CBLAS                   | 0.003 s     | 0.076 s      | 0.12 s        | 0.44 s        |
| `DerivedLasso`, no library              | 0.006 s     | 0.40 s       | 0.37 s        | 2.1 s         |
| `CovLasso(X, y).fit_path`, tol 1e-8     | 0.004 s     | 0.080 s      | 0.11 s        | 0.42 s        |
| sklearn `lasso_path(precompute=True)`, tol 1e-4 | 0.005 s     | 0.10 s       | 0.24 s        | 0.76 s        |

The CBLAS run is the same `dsyrk` and the same sweeps as `CovLasso`'s
numpy Gram and path, and times the same.  Without a library the products
take three to five times as long on one core; on ten, the three larger
shapes take 0.09 / 0.21 / 0.47 s (that row was measured later, under a
load of about 11).  The cuBLAS run is the same
program with the three products on the device, the upload of X
counted, and is 4.2x, 4.5x and 6.7x ahead of scikit-learn at the
three larger shapes -- the figures of the repository's equal-work
table, now reached from the package with nothing in front of the
kernel: the constructor keeps X and y and the kernel takes the
residual and the column norms itself (the derivation takes the norms
from the Gram's diagonal).  Threads change the picture less than one might expect: scikit-learn's
sweeps are single-threaded Cython and only its Gram product scales,
so with 20 BLAS threads `lasso_path` takes 0.051 / 0.227 / 0.450 s on
the three larger shapes, against 0.023 / 0.050 / 0.113 s for the
cuBLAS build (2.2x, 4.5x, 4.0x) and 0.025 / 0.036 / 0.123 s for the
CBLAS build (2.0x, 6.3x, 3.7x), whose `dsyrk` scales with the
threads; the GPU figures do not move.  Against a reference driven to
tol=1e-12, `DerivedLasso` lands within 5e-8 on every backend (its
tolerance is absolute, on one sweep's largest move), `CovLasso`
within 2e-10 (it tests every 20 sweeps and overshoots), and
scikit-learn at its default within 1e-3.

### Deriving it yourself

Everything `DerivedLasso` runs is reproducible from the Scheme with
the translator; this is what `regenerate.sh` does for the package,
spelled out for one kernel (Racket 8 and a C++17 compiler; a CBLAS
for `--blas`, the CUDA toolkit for `--cublas`):

```console
$ git clone https://github.com/niitsuma/scm2cpp && cd scm2cpp
$ raco link --user vendor/rkanren                 # once per machine
$ mkdir /tmp/k && cp examples/kernel-only/lasso-design.scm examples/kernel-only/soft-threshold.scm /tmp/k/
$ racket scm2cpp-file.scm -t scm2c.typ --derive --cublas -M -S /tmp/k/lasso-design.scm
derive: lasso-design: raise differencing merge matmul guard
```

`derive:` on stderr names what fired: the loops raised to the array
algebra, the residual differenced into the memo, the column norms
taken from the Gram's diagonal, the products folded to contractions,
the guard (`p < n`, and rounds enough).  The run leaves, beside the source,
`lasso-design.hpp` (the derived kernel as C++: one `blas_syrk`, two
`blas_gemv`, the sweep), `lasso-design_capi.cpp` and
`lasso_design.py` (the `-M` C ABI and its ctypes loader -- what the
package's `_loader_derived_*.py` are), and `lasso-design.expanded.scm`
(`-S`: the derived program as Scheme, before C++ -- read this to see
what the derivation did).  `--blas` instead of `--cublas` gives the
CBLAS variant, neither the loop variant.  To call it from numpy
without the package:

```console
$ g++ -O2 -std=c++17 -shared -fPIC -I. -I$CUDA_HOME/include -o /tmp/k/liblasso-design.so \
      /tmp/k/lasso-design_capi.cpp -L$CUDA_HOME/lib64 -lcublas -lcudart   # -lopenblas for --blas
$ cd /tmp/k && python3 -c 'import lasso_design'   # lasso_design.lasso_design(x, y, resid, xnorm, beta, lams, betas, iters, tol, n, p, nlam)
```

(`-M` names the Python module after the file with `-` read as `_`,
and the loader looks for `liblasso-design.so` beside it.)
`examples/kernel-only/README.md` walks through the same `-M` flow on
the row-major kernel, and `python/PACKAGING.md` through turning such
a kernel into a pip package.

## Against the other lassos pip can install

`bench/lasso-compare.py` in the repository runs the same
cross-validation-shaped grid -- 4096 lambdas, each solved from zero,
p=200, n=1800 -- against every lasso a `pip install` produces:
scikit-learn 1.9.1, celer 0.7.4, skglm 0.5, and RAPIDS cuML 26.8.
Every solver runs at its own default tolerance (ours at the tighter
1e-8), each gets one untimed warm-up fit, cuML's data is on the device
before the clock starts, and the last column is each solver's
objective minus ours at the smallest lambda -- a fast row with a loose
answer would show as one:

| solver                                 | time    | objective gap |
|----------------------------------------|---------|---------------|
| scm2cpp-learn, 1 CPU core (tol 1e-8)   | 0.91 s  | 0             |
| scm2cpp-learn, GPU, one block/lambda   | 0.044 s | 0             |
| sklearn `Lasso.fit` per lambda         | 9.6 s   | +1.6e-09      |
| celer per lambda                       | 13.5 s  | 0             |
| skglm per lambda                       | 14.5 s  | +2.8e-17      |
| cuML per lambda, GPU                   | 53.6 s  | +9.1e-07      |

(One sitting on an otherwise idle machine, best of three runs; cuML
26.08 on CUDA 12.9.)

celer and skglm are built for very large sparse designs, where their
screening rules dominate; at this size they pay their setup per fit.
cuML parallelises *within* one fit, which wins when a fit is large; at
this size its launch overhead dominates, while our GPU row
parallelises *across* lambdas -- one block of CUDA threads per
penalty, the axis a cross-validation grid actually offers.

`CovLassoCV` is scikit-learn's `LassoCV` over this machinery -- same
grid construction, same contiguous folds, same minimum-mean-MSE choice
-- with two structural savings.  A fold's training Gram is a
*subtraction* (the Gram is additive over rows, so G - Xf'Xf costs one
fold's work where rebuilding costs four folds'), and once the Grams
exist nothing downstream ever touches the n rows again -- which is why
the gap grows with n.  With a GPU the whole grid is one launch: one
*block* of threads per (fold, alpha) cell, the fold's Gram read in
place (cv Gram matrices on the device, not cv x 100), thread 0 of the
block doing the coordinate step and the block spreading the O(p)
update of the correlations.  cv x 100 = 500 cells are too few
problems to fill a device one thread each, and a block per problem is
what turns that count into enough parallel work; `bench/cv-grid-designs.py`
times the alternatives (one thread per cell, warm runs of several
alphas per thread or block) side by side, and the block per cell wins
at every size tried.  The GPU is the default when a device answers
(`force_cpu` takes the warm CPU path).  Measured at cv=5, 100 alphas,
one CPU core, sklearn 1.9.1, best of three runs, whole estimator
including the Grams:

| n       | p    | CPU    | CUDA   | sklearn `LassoCV` |
|---------|------|--------|--------|-------------------|
| 1,800   | 200  | 0.21 s | 0.02 s | 0.10 s            |
| 5,000   | 1000 | 1.48 s | 0.25 s | 0.90 s            |
| 100,000 | 200  | 0.49 s | 0.34 s | 1.72 s            |
| 100,000 | 500  | 1.32 s | 1.09 s | 4.82 s            |

(Taken on an otherwise idle machine, load 2-3 on 20 threads.  sklearn's
`LassoCV` at its default `precompute='auto'` takes the Gram route at
every size here, n > p, rebuilding each fold's Gram from that fold's
rows where we subtract it from the whole.)  The grid
launch itself takes 9 ms at n=1,800 and 64 ms at n=5,000, p=1000; at
n=100,000 the CUDA column is nearly all Gram products, which the CPU
path pays as well.  Large n is where the machinery pays either way:
nothing downstream of the Grams touches the 100,000 rows again.  At
n=5,000, p=1000 sklearn's raw-X descent beats our Gram-heavy CPU path,
and the GPU makes up the difference three and a half times over.  CPU and CUDA
choose the same alpha everywhere and agree to 1e-14; against sklearn
the pick is exact at n=5,000 and one grid step apart on a near-tie
elsewhere (mean-MSE relative gap at most 2.6e-4), and sklearn at
tol=1e-10 picks our alpha at every size.

`cv` may also be a splitter (`TimeSeriesSplit`, a shuffled `KFold`, ...)
or a list of (train, test) index pairs, and `fit_intercept=True` centres
each fold's training rows as `LassoCV` does (through the Gram, not a
centred copy); the default stays the fit through the origin.  A
`TimeSeriesSplit` fold's training rows are a prefix, so its Gram is the
previous fold's plus the new rows' -- the five folds cost one pass over
the training rows, not five.  Against `LassoCV` on the same grid the
validation errors agree to 1e-11 and the coefficients and intercept
to 1e-11.

`solver="lars"` (lasso only) solves each fold and the refit by the
translated least angle regression over the same Gram
(`examples/kernel-only/lars.scm`, method "lasso") and reads the
solutions at the grid off the recorded path, which is piecewise linear
in alpha: exact up to rounding, with no tolerance, and with a cost set
by the number of path steps rather than by conditioning.  Columns equal
up to a factor are cut to the longest one first (two equal columns tie
in the path; scikit-learn's `lars_path` stops early there), and a grid
point whose solution misses the optimality conditions (1e-5 relative)
is finished by coordinate descent (`n_polished_`).  Where the columns
are strongly correlated -- moving averages over overlapping windows --
coordinate descent needs thousands of sweeps and LARS is far faster: on
a stock-feature design with n=743 and p=180, 0.21 s against 145 s for
the descent on the same grid; at p=3495, 2.2 s, where the descent was
stopped after 30 minutes.  The default stays `solver="cd"`.

`working_set=k` (with `solver="lars"`, a dense X) is for a design too
wide for its Gram matrix -- p by p, 309 GB at p = 196,574.  Each fold
and the refit are solved on a working set of columns: the k most
correlated with y to begin with; then, while a column outside the set
breaks the optimality conditions at some grid point (the gradient
against alpha over all p columns, 1e-5 relative), the k worst of them
join and the set is solved again.  When none does, every grid solution
solves the whole problem -- checked, not assumed -- so the fit is the
full Gram's (`check-wheel.py`: 3e-13 at p = 3000, n = 150, the set
staying well below p), in memory O(np) plus the set's Gram.
`working_set_` records the rounds and the final set's size for each
fold and the refit.

The elastic net cross-validates the same way: `CovLassoCV(l1_ratio=0.5)`
against `ElasticNetCV(l1_ratio=0.5)` on the same folds and alpha grid
(`bench/lasso-compare.py --cv-only --l1-ratio 0.5`, same conditions,
load under 1):

| n       | p    | CPU    | CUDA   | sklearn `ElasticNetCV` |
|---------|------|--------|--------|------------------------|
| 1,800   | 200  | 0.35 s | 0.02 s | 0.11 s                 |
| 5,000   | 1000 | 1.55 s | 0.26 s | 0.98 s                 |
| 100,000 | 200  | 0.52 s | 0.35 s | 1.76 s                 |
| 100,000 | 500  | 1.38 s | 1.15 s | 4.97 s                 |

The picture is the lasso's: on the CPU, 3.4-3.6x at 100,000 rows and
slower than sklearn at the two small shapes; with CUDA, 3.8-5.5x
everywhere.  The chosen alpha is sklearn's at all four sizes, the
coefficients within 8e-6 (sklearn's default tolerance).

`CovMultiTaskLasso` and `CovMultiTaskLassoCV` are the multi-task
family over the same machinery: scikit-learn's `MultiTaskLasso`,
`MultiTaskElasticNet` (through `l1_ratio`), `MultiTaskLassoCV` and
`MultiTaskElasticNetCV`.  The penalty ties each feature's row of W
together across tasks, so the coordinate update becomes a block soft
threshold on the row's L2 norm; C = X'Y - GW is maintained per task
exactly as the single-task C is, and nothing downstream of the Grams
touches the n rows -- the kernel is the same translated Scheme
(`mt-descend`).  Folds are independent and both the descent (ctypes)
and the products (BLAS) release the GIL, so `n_jobs` threads scale the
CV across folds; the default is sequential, as scikit-learn's
`n_jobs=None` is, and the benchmark pins BLAS to one thread on both
sides either way.  With a GPU the CV grid is one launch exactly as
`CovLassoCV`'s is, a block per (fold, alpha) cell with the p x T
coefficient block in shared memory (`force_cpu` opts out).  Same
protocol as above, 8 tasks; single fits at alpha = 0.1 lambda_max;
the CV pairs share the 100-alpha grid:

| estimator             | n       | p   | ours   | ours `n_jobs=5` | ours CUDA | sklearn |
|-----------------------|---------|-----|--------|-----------------|-----------|---------|
| MultiTaskLasso        | 100,000 | 200 | 0.14 s | --              | --        | 0.76 s  |
| MultiTaskLasso        | 100,000 | 500 | 0.53 s | --              | --        | 1.7 s   |
| MultiTaskLassoCV      | 1,800   | 200 | 1.4 s  | 0.51 s          | 0.07 s    | 0.42 s  |
| MultiTaskLassoCV      | 100,000 | 200 | 1.6 s  | 0.64 s          | 1.3 s     | 74 s    |
| MultiTaskElasticNetCV | 1,800   | 200 | 1.4 s  | 0.49 s          | 0.08 s    | 0.75 s  |
| MultiTaskElasticNetCV | 100,000 | 200 | 1.6 s  | 0.68 s          | 1.3 s     | 162 s   |

(`MultiTaskElasticNet` single fits time the same as `MultiTaskLasso`'s;
every column was taken in one sitting on the idle machine of the
`CovLassoCV` table above, sklearn 1.9.1.  scikit-learn has no Gram
route for its multi-task estimators -- its path code sets
`precompute=False` for 2-D targets, "No Gram variant of multi-task
exists right now" -- so its column is raw-X descent at every n, which
is why it grows with n where `LassoCV`'s did not.)  At n=1,800 our sequential CV
is slower than sklearn's: the default tol=1e-8 runs more sweeps than
sklearn's 1e-4 dual-gap stop, and at that size there are no rows to
save -- and the GPU grid takes the whole thing in a tenth of a second.
At n=100,000 the Gram route is 46x and 100x ahead, essentially
unchanged from n=1,800 in absolute time; the CUDA column there is
the Gram products, the same ones the CPU path forms.  Coefficients agree with scikit-learn's to 1e-15 at tight
tolerance, and the CV pair picks the same alpha with coefficients to
1e-13.

## Which method

`fit_path` walks a single path, each lambda starting from the previous
solution -- the descent is exactly resumable, so this costs almost
nothing per lambda after the first.  `fit_path_batch` solves every
lambda from zero, which is what a cross-validation grid needs, where
the folds differ and warm starting across lambdas is not on offer; the
problems are independent, so they go to the GPU together.

Over a 400-lambda path at p=200 and 1800 rows, on an RTX 4090 and an
i9-10900X:

| call                                  | time    |
|---------------------------------------|---------|
| `fit_path` (warm, sequential)         | 0.091 s |
| `fit_path_batch` (GPU)                | 0.047 s |
| `fit_path_batch(force_cpu=True)`      | 0.178 s |

GPU and CPU agree to 2e-14, and the objectives are within 3e-17 of
scikit-learn's `lasso_path` on the same grid.

## Elastic net and ridge

The same Gram matrix serves two more estimators.  `fit_path` and
`fit_path_batch` take `l1_ratio` (scikit-learn's mixing parameter):
the L2 share of the penalty enters only the update's denominator, so
the elastic net runs on the identical machinery, GPU path included,
and `l1_ratio=1` is bit-for-bit the lasso.

`CovRidge` is the closed form: one symmetric eigendecomposition,
then every alpha costs O(p^2), so thousands of alphas cost what one
does.  Its objective matches scikit-learn's `Ridge` with
`fit_intercept=False` (which, unlike the lasso, is not scaled by the
number of rows), and agrees with it to machine precision.

```python
path = model.fit_path(lambdas, l1_ratio=0.5)   # elastic net
ridge = CovRidge(X, y)
betas = ridge.fit_path(ridge.alpha_grid())     # a whole ridge path
```

Measured (`bench/ridge-enet-compare.py` in the repository: AR(1)
designs, 20 penalties, whole calls with the Gram matrix wherever one
is built, one core, best of three):

| n x p                                        | 1,800 x 200 | 5,000 x 1000 | 100,000 x 200 | 100,000 x 500 |
|----------------------------------------------|-------------|--------------|---------------|---------------|
| elastic net, `CovLasso.fit_path(l1_ratio=0.5)`, tol 1e-8 | 0.007 s | 0.092 s | 0.11 s      | 0.40 s        |
| elastic net, sklearn `enet_path(precompute=True)`, tol 1e-4 | 0.005 s | 0.099 s | 0.23 s   | 0.74 s        |
| ridge, `CovRidge.fit_path(alphas)`           | 0.004 s     | 0.21 s       | 0.10 s        | 0.41 s        |
| ridge, sklearn `Ridge(alpha).fit` per alpha  | 0.060 s     | 2.05 s       | 3.37 s        | 11.2 s        |
| ridge, sklearn `RidgeCV(alphas)` (its LOO path) | 0.093 s  | 3.40 s       | 5.38 s        | 19.0 s        |

The elastic net is the same coordinate descent on both sides, so the
two rows differ by the Gram and the warm path, not the sweeps: level
at small n, 1.8-2.2x at 100,000 rows, and ours lands within 2e-10 of
a tight reference where scikit-learn's default tolerance lands within
6e-4.  The ridge rows compare a whole path against what a user
writes -- one `Ridge.fit` per alpha, each forming X'X and solving
afresh, O(np^2 + p^3) every time -- so the gap is the path's: 10-33x,
agreeing to 1e-14.  `RidgeCV` is given for scale (it picks one alpha
by leave-one-out rather than returning the path).  Neither row runs
on the GPU: the ridge is one eigendecomposition and the elastic net's
sweeps are the lasso's; `fit_path_batch(l1_ratio=..)` is the GPU
grid for the elastic net.

## Leave-one-out ridge: `GramRidgeCV`

`GramRidgeCV` is scikit-learn's `RidgeCV` with `cv=None`: the alpha
whose leave-one-out mean squared error is least, without a refit per
row. With the centred design Xc and H = Xc (Xc'Xc + alpha I)^-1 Xc'
(plus 1/n for the intercept), the leave-one-out residual is
(y - yhat) / (1 - diag H). One eigenproblem gives H = Z diag(1 /
(lam + alpha)) Z' for every alpha: Z = Xc V from Xc'Xc = V diag(lam) V'
when n > p (X'X by dsyrk), Z = Q diag(sqrt mu) from Xc Xc' = Q diag(mu)
Q' otherwise. Then diag H and yhat at all the alphas are two products,
(Z o Z) W and Z (R o W) with W[k, a] = 1 / (lam_k + alpha_a): the
alphas cost one dgemm, where scikit-learn loops over them in numpy
(`examples/kernel-only/ridge-gcv.scm`; the eigenproblem is LAPACK's
dsyevd in the BLAS build).

```python
from scm2cpp_learn import GramRidgeCV
m = GramRidgeCV(alphas=np.logspace(-2, 4, 50)).fit(X, y)
m.alpha_, m.best_score_, m.coef_, m.intercept_
```

It takes `fit_intercept`, `gcv_mode` (`"svd"` / `"eigen"` choose the
two Zs), `store_cv_results` and `alpha_per_target`, y one target or
several; `cv` and `scoring` must stay None. The chosen alpha is
scikit-learn's, the coefficients agree to 1e-12 and `cv_results_` to
1e-7 relative (the wide case near interpolation). Measured
(`bench/eigen-compare.py`, the MKL build, best of three):

| case | scikit-learn `RidgeCV` | `GramRidgeCV` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 200,000 x 200, 3 alphas | 2.04 s | 0.80 s | 2.6x | 3.6x |
| 200,000 x 200, 50 alphas | 26.6 s | 0.96 s | 27.7x | 29.0x |
| 20,000 x 500, 50 alphas | 9.64 s | 0.33 s | 28.9x | 29.2x |
| 2,000 x 5,000, 50 alphas | 3.16 s | 1.47 s | 2.1x | 4.5x |

## Kernel PCA: `GramKernelPCA`

`GramKernelPCA` is scikit-learn's `KernelPCA`: the kernel matrix
(linear, rbf, poly, sigmoid, cosine or precomputed), centred in feature
space, its largest eigenpairs with svd_flip's signs
(`examples/kernel-only/kernel-pca.scm`). Where the eigenpairs come from
is what differs:

- fewer than 10 components of more than 200 rows, where scikit-learn
  takes ARPACK (Lanczos, one matrix-vector product at a time): subspace
  iteration on c + 25 columns, so each step is one dgemm, stopped when
  every residual |K u - lam u| is under 1e-12 of the largest value
  (falling back to the dense route if it is not reached);
- otherwise LAPACK's dsyevr over the wanted index range, which is what
  scipy's `eigh(subset_by_index=..)` runs for scikit-learn;
- the linear kernel with no more components than features, n > p:
  through Xc'Xc, p x p (the eigenvectors of Xc Xc' are Xc v / sqrt(lam)),
  where scikit-learn forms the n x n kernel.

```python
from scm2cpp_learn import GramKernelPCA
Z = GramKernelPCA(5, kernel="rbf", gamma=0.05).fit_transform(X)
```

Eigenvalues, eigenvectors and transforms agree with scikit-learn's to
1e-12 on every kernel; no `inverse_transform`. Measured
(`bench/eigen-compare.py`, the MKL build, best of three):

| case | scikit-learn `KernelPCA` | `GramKernelPCA` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| rbf, 3,000 x 20, 5 components | 1.11 s (ARPACK) | 0.35 s (subspace) | 3.2x | 3.0x |
| rbf, 6,000 x 20, 5 components | 4.63 s (ARPACK) | 1.33 s (subspace) | 3.5x | 4.2x |
| rbf, 3,000 x 20, 50 components | 3.48 s (dense) | 3.63 s (dense) | 1.0x | 1.2x |
| linear, 5,000 x 50, 10 components | 19.8 s (ARPACK on 5,000 x 5,000) | 0.002 s (X'X) | 10,000x | 2,100x |

The linear row is the algorithm (an n x n problem against a p x p one),
not the code.

## Linear discriminant analysis: `GramLDA`

`GramLDA` is scikit-learn's `LinearDiscriminantAnalysis` with the n x p
work moved to the Gram matrix (`examples/kernel-only/lda.scm`): one pass
gives the class means and X'X (dsyrk), and the within-class covariance
is Sw = (X'X - sum_k n_k mu_k mu_k') / n. Each solver then runs its own
steps on p x p matrices:

- `"svd"` (the default) takes the SVD of the standardised within-class
  design Xc D^-1 / sqrt(n), n x p. Its right singular vectors and values
  are the eigenvectors and square roots of the eigenvalues of
  D^-1 Sw D^-1, so one p x p eigenproblem (dsyevd) replaces it; the
  second, classes x rank SVD and the coefficients follow as in
  scikit-learn;
- `"lsqr"` solves Sw W = M' by Cholesky;
- `"eigen"` solves Sb v = lam Sw v (`sym-eigen-gen`, LAPACK's dsygvd).

```python
from scm2cpp_learn import GramLDA
clf = GramLDA().fit(X, y)          # solver="svd"
clf.predict(X), clf.transform(X)
```

`shrinkage` takes None or a float (it is linear in Sw, so the Gram route
keeps it), not "auto"; custom `priors` form a Gram per class. The
coefficients, intercepts, probabilities and explained variance agree
with scikit-learn's to 1e-12, the predictions exactly, and `transform`
up to the sign of each column. Measured (`bench/eigen-compare.py`, the
MKL build, best of three):

| case | scikit-learn | `GramLDA` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| svd (default), 200,000 x 100, 5 classes | 4.80 s | 0.092 s | 52x | 35x |
| svd, 50,000 x 500, 10 classes | 4.07 s | 0.25 s | 16x | 14x |
| lsqr, 200,000 x 100, 5 classes | 0.42 s | 0.089 s | 4.7x | 8.9x |
| eigen, 200,000 x 100, 5 classes | 0.56 s | 0.094 s | 6.0x | 12x |

## Truncated SVD: `GramTruncatedSVD`

`GramTruncatedSVD` is scikit-learn's `TruncatedSVD` on a dense X
(`examples/kernel-only/truncated-svd.scm`): the leading pairs of X'X
(X'X by dsyrk; X X' when X is wide) by dsyevr over the wanted index
range, the transformed data by one dgemm, svd_flip's signs. The answer
is the exact truncated SVD, which `algorithm="arpack"` computes and the
default `"randomized"` approximates: against arpack the components agree
to 1e-13, against randomized they differ by its error (up to 1.3 on a
slowly falling spectrum). Measured (`bench/eigen-compare.py`, the MKL
build, best of three):

| case | scikit-learn | `GramTruncatedSVD` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 200,000 x 100, 10 components, randomized | 1.16 s | 0.22 s | 5.4x | 7.0x |
| 200,000 x 100, 10 components, arpack | 4.46 s | 0.22 s | 20x | 25x |
| 50,000 x 500, 20 components, randomized | 1.27 s | 0.39 s | 3.3x | 5.1x |
| 50,000 x 500, 20 components, arpack | 10.1 s | 0.41 s | 24x | 21x |
| 5,000 x 2,000, 20 components, randomized | 0.46 s | 0.96 s | 0.5x | 3.5x |
| 5,000 x 2,000, 20 components, arpack | 5.17 s | 1.01 s | 5.1x | 9.1x |

The exact route costs O(n p^2 + p^3); with few components of many
features (2,000 here) the randomized one does less work, and on one core
it is faster, at its accuracy. Sparse X is not taken yet.

## PLS and CCA: `GramPLSRegression`, `GramPLSCanonical`, `GramCCA`, `GramPLSSVD`

scikit-learn's `cross_decomposition` estimators over the cross products
(`examples/kernel-only/pls.scm`). NIPALS multiplies the blocks only by
weight vectors, and each such product is one of Cxx = X'X, Cxy = X'Y,
Cyy = Y'Y times a vector: the Y score is Y c for a coefficient vector c,
so X'(Y c) = Cxy c. The deflations are rank-one updates of the three
matrices (with a = Cxx w, b = Cxy'w and s2 = w'Cxx w, regression mode is
Cxx -= a a'/s2, Cxy -= a b'/s2, Cyy -= b b'/s2). So X and Y are read
once, for the three products (dsyrk and dgemm), and every power
iteration after that costs O(p^2 + pq + q^2) where scikit-learn's costs
O(n(p + q)). CCA's mode B takes pinv(X) y = Cxx^+ X'y, Cxx^+ from its
eigenproblem; PLSSVD is the SVD of Cxy.

```python
from scm2cpp_learn import GramPLSRegression, GramCCA
pls = GramPLSRegression(n_components=5).fit(X, Y)
pls.predict(X), pls.transform(X), pls.x_scores_
```

Weights, loadings, rotations, coefficients, scores and transforms agree
with scikit-learn's to 1e-13, with the same iteration counts. One cut
differs: a deflated block loses a rank exactly, which its SVD shows as a
singular value near eps but its Gram as an eigenvalue near eps
lam_max, so mode B's pinv also drops eigenvalues under 1e3 eps lam_max
(singular values under about 5e-7 of the largest, where scikit-learn's
cut is 2.2e-10). Measured (`bench/eigen-compare.py`, the MKL build, best
of three):

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| PLSRegression, 200,000 x 100 -> 5, 5 components | 5.64 s | 0.26 s | 21x | 19x |
| PLSCanonical, 200,000 x 100 -> 5, 5 components | 5.63 s | 0.14 s | 40x | 59x |
| CCA, 200,000 x 100 -> 5, 5 components | 31.9 s | 0.14 s | 220x | 190x |
| PLSSVD, 200,000 x 100 -> 5, 5 components | 0.28 s | 0.14 s | 2.0x | 4.0x |
| PLSRegression, 50,000 x 500 -> 10, 10 components | 45.5 s | 0.75 s | 61x | 57x |
| PLSCanonical, 50,000 x 500 -> 10, 10 components | 45.3 s | 0.60 s | 76x | 100x |
| CCA, 50,000 x 500 -> 10, 10 components | 132 s | 1.21 s | 109x | 151x |
| PLSSVD, 50,000 x 500 -> 10, 10 components | 0.34 s | 0.34 s | 1.0x | 3.4x |

PLSSVD is one SVD of X'Y on both sides, so only the product differs.

## Factor analysis: `GramFactorAnalysis`

scikit-learn's `FactorAnalysis` over the covariance
(`examples/kernel-only/fa.scm`). Every iteration of scikit-learn's takes
the SVD of the n x p matrix Xc / (sqrt(psi) sqrt(n)); its squared
singular values and right singular vectors are the eigenpairs of
D^-1 C D^-1, C = Xc'Xc / n and D = diag(sqrt psi). So C is formed once
(dsyrk) and each iteration is the top `n_components` eigenpairs of a
p x p matrix (dsyevr), then scikit-learn's own updates of the
components, the log-likelihood and psi. The eigenproblem is exact: what
`svd_method="lapack"` computes, which the fit matches to 1e-13 with the
same iterations; scikit-learn's default `"randomized"` approximates it
(here to 1e-6 in psi). Rotations (varimax, quartimax), `transform`,
`score`, `get_covariance` and `get_precision` are scikit-learn's.

```python
from scm2cpp_learn import GramFactorAnalysis
fa = GramFactorAnalysis(n_components=10).fit(X)
fa.components_, fa.noise_variance_, fa.transform(X)
```

Measured (`bench/eigen-compare.py`, the MKL build, best of two; load
average 10 to 16 from other jobs):

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| FactorAnalysis(randomized), 200,000 x 100, 10 factors | 7.06 s | 0.11 s | 62x | 56x |
| FactorAnalysis(lapack), 200,000 x 100, 10 factors | 28.4 s | 0.10 s | 286x | 219x |
| FactorAnalysis(randomized), 50,000 x 500, 20 factors | 4.37 s | 0.33 s | 13x | 28x |
| FactorAnalysis(lapack), 50,000 x 500, 20 factors | 22.0 s | 0.33 s | 67x | 106x |

## Least squares: `GramLinearRegression`

scikit-learn's `LinearRegression` over the Gram matrix
(`examples/kernel-only/linreg.scm`): Xc'Xc and Xc'y in one pass, then
the normal equations of the column-scaled Gram by Cholesky (dposv),
where scikit-learn runs LAPACK's gelsd on the n x p design. The normal
equations square the condition number, so the answer is taken only
when the scaled Gram's condition (dpocon's estimate) is at most 1e6,
which bounds the relative error near 1e-10, and the design has full
rank at `tol`; otherwise, and for `positive=True`, the fit is
scikit-learn's own (gelsd, or nnls). `rank_` and `singular_` come from
the Gram's eigenvalues when first read. A sparse X is taken (below).

Measured (`bench/eigen-compare.py`, as above):

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| LinearRegression, 500,000 x 100 | 7.25 s | 0.39 s | 19x | 19x |
| LinearRegression, 200,000 x 500 | 10.9 s | 1.15 s | 9.5x | 50x |
| LinearRegression, 200,000 x 100, 10 targets | 2.83 s | 0.17 s | 17x | 18x |
| LinearRegression, 20,000 x 2,000 | 12.3 s | 1.41 s | 8.7x | 123x |

The coefficients agree to 1e-13.

## Quantile regression: `FrischNewtonQuantileRegressor`

scikit-learn's `QuantileRegressor` by an interior point method
(`examples/kernel-only/quantile.scm`): the same objective -- the mean
check loss at `quantile` plus `alpha` times the L1 norm of the
coefficients, the intercept not penalised -- minimised by the
Frisch-Newton predictor-corrector of Portnoy and Koenker (1997) on the
dual linear program. scikit-learn hands the program to HiGHS through
scipy's `linprog`, and its default `solver="highs"` runs HiGHS's dual
simplex. Each iteration here is one weighted Gram matrix of the design
(dsyrk) and a Cholesky solve (dposv), and some 15 to 45 iterations do
whatever the number of rows. The L1 penalty enters as one more row per
coefficient; `sample_weight` scales the rows.

An interior point method stops near the solution, not at a vertex of
the program, so the iterate (duality gap at most `tol` times the
objective) is then moved to the vertex it points to: the rows whose
dual variables lie farthest inside their bounds, as many as there are
unknowns, give a square system -- a penalty row among them holds its
coefficient at exact zero -- which the same Scheme file solves by
Gaussian elimination (`lu-solve`), and the vertex is taken when it does
not raise the objective. The coefficients are then those a simplex
code returns: the same zeros, the rest equal to rounding. The result
is checked by its own duality gap, recomputed from the returned
coefficients and dual variables. When the check fails (a design
without full column rank, more columns than rows with `alpha=0`) the
fit is scikit-learn's own program through `linprog` with `solver` and
`solver_options`, which are not used otherwise. Where the minimiser is
not unique the two may return different minimisers of the same
objective. Dense X only.

Measured (`bench/quantile-compare.py`: X Gaussian, y a linear model
with Student t(3) noise; `--threads 1` under `taskset`, and `--threads
all`; the MKL build, scikit-learn 1.9.1, load average 3-8, best of
three, one run where scikit-learn takes more than 5 s). The times are
those on one core. Against scikit-learn's default solver:

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 1,000 x 20, quantile 0.5, alpha 0 | 0.12 s | 0.002 s | 56x | 42x |
| 5,000 x 20, quantile 0.5, alpha 0 | 2.00 s | 0.012 s | 174x | 232x |
| 20,000 x 20, quantile 0.5, alpha 0 | 27.8 s | 0.058 s | 479x | 836x |
| 20,000 x 20, quantile 0.9, alpha 0 | 27.0 s | 0.074 s | 363x | 672x |
| 20,000 x 20, quantile 0.5, alpha 0.01 | 20.3 s | 0.081 s | 251x | 437x |
| 20,000 x 100, quantile 0.5, alpha 0 | 221 s | 0.43 s | 515x | 1549x |
| 20,000 x 100, quantile 0.1, alpha 0.005 | 63.2 s | 0.78 s | 81x | 331x |

Against `QuantileRegressor(solver="highs-ipm")`, HiGHS's own interior
point code (`--solver highs-ipm --big`):

| case | scikit-learn, highs-ipm | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 1,000 x 20, quantile 0.5, alpha 0 | 0.09 s | 0.002 s | 41x | 34x |
| 5,000 x 20, quantile 0.5, alpha 0 | 0.68 s | 0.014 s | 50x | 81x |
| 20,000 x 20, quantile 0.5, alpha 0 | 4.49 s | 0.062 s | 73x | 111x |
| 20,000 x 20, quantile 0.9, alpha 0 | 7.80 s | 0.077 s | 101x | 188x |
| 20,000 x 20, quantile 0.5, alpha 0.01 | 6.46 s | 0.086 s | 75x | 146x |
| 20,000 x 100, quantile 0.5, alpha 0 | 32.0 s | 0.51 s | 62x | 205x |
| 20,000 x 100, quantile 0.1, alpha 0.005 | 63.4 s | 0.95 s | 67x | 265x |
| 100,000 x 100, quantile 0.5, alpha 0 | 286 s | 2.76 s | 104x | 354x |

scikit-learn's times barely change with the cores (225 s and 28 s for
20,000 x 100, quantile 0.5); the 20-core ratios are the package's dsyrk
on threads. In every row the objectives agree to 4e-16 of their value
and the coefficients to 5e-14.

## Forecasting from lags: `LagRidge`, `lag_moments`

A linear forecaster of a series from its own past is a ridge
regression on windows: row i of the design is `y[i:i+L]`, its target
the next H values `y[i+L:i+L+H]`. Formed as a matrix
(`sliding_window_view`), the T rows cost O(T L (L + H)) for X'X and
X'Y, and the matrix itself is T x L. But every entry of both is a sum
of products `y[t] * y[t+d]` over a run of t, and the runs of one lag d
differ only in where they start: each is what lies between two places
of that lag's running sum.

`examples/kernel-only/lag-gram.scm` writes the moments as they are
defined -- `g[j][k] = sum_i a[j+i] * b[k+i]`, three loops -- and
`--derive` turns them into that form: running sums for the two column
sums and for each lag of the Gram, O((n + wj)(wj + wk)) and no
window anywhere, behind a run-time comparison of the two costs that
keeps the loops when there are too few windows for the tables to pay.
`lag_moments(a, wj, wk, b=None, n=None)` is that function;
`LagRidge` is the ridge on top of it:

```python
import numpy as np
from scm2cpp_learn import LagRidge

y = np.cumsum(np.random.default_rng(0).standard_normal(20000))
model = LagRidge(n_lags=336, horizon=96, alpha=1.0).fit(y)
model.forecast()             # the 96 values after the end of y
model.predict(windows)       # (m, 336) -> (m, 96)
model.coef_                  # (96, 336): horizon by lag
```

The fit is scikit-learn's `Ridge(alpha)` on the windows -- the same
objective, the intercept not penalised, every horizon a target -- and
agrees with it to rounding. A (T, C) series has C channels:
`channels="pooled"` fits one model to the windows of all of them (no
channel is regressed on another), `"separate"` one model a channel.
`center="last"` takes the window's newest value off the window and its
targets before the regression and puts it back on the forecast, and
`center="mean"` does so with the window's mean; both are linear in the
window, so they act on the moments, and `coef_` / `intercept_` are
still those of the map from the window as it is.

Against `Ridge(alpha=1)` on the window matrix, the time to make the
matrix included, and against this package's `GramRidge` on the same
matrix (`bench/lag-ridge-compare.py`; synthetic series at the lengths
of the hourly and the 15-minute ETT files; one thread on both sides,
on a machine busy with other work):

| series x channels | lags | horizons | windows | Ridge | GramRidge | LagRidge | ratio | difference |
|---|---|---|---|---|---|---|---|---|
| 17,420 x 1 | 96 | 96 | 17,229 | 0.0355 s | 0.0251 s | 0.0055 s | 6x | 5e-14 |
| 17,420 x 1 | 336 | 96 | 16,989 | 0.116 s | 0.105 s | 0.0157 s | 7x | 1e-13 |
| 17,420 x 1 | 720 | 720 | 15,981 | 0.525 s | 0.426 s | 0.0681 s | 8x | 2e-13 |
| 17,420 x 7 | 336 | 96 | 118,923 | 0.931 s | 0.875 s | 0.0982 s | 9x | 1e-12 |
| 69,680 x 1 | 96 | 96 | 69,489 | 0.133 s | 0.108 s | 0.0201 s | 7x | 4e-13 |
| 69,680 x 1 | 336 | 96 | 69,249 | 0.46 s | 0.429 s | 0.0544 s | 8x | 8e-13 |
| 69,680 x 1 | 720 | 96 | 68,865 | 1.18 s | 1.21 s | 0.117 s | 10x | 1e-12 |
| 69,680 x 1 | 720 | 720 | 68,241 | 3.14 s | 1.99 s | 0.178 s | 18x | 1e-12 |

The difference is the largest between the two models' forecasts over
the last 200 windows, relative to the largest value forecast. With
four BLAS threads on the same machine `Ridge` was no faster (0.05 to
3.0 s); the kernel has one thread either way. The moments of a series
far from 0 are large beside what centring leaves of them, so `LagRidge`
takes the series' median off first (it goes back into the intercept; a
mean would move with a single value far away); with
`fit_intercept=False` and no centring the sums are those of the series
as given, as X'X of the windows would be.

## Change points: `Pelt`, `Binseg`

Where the level of a series changes. A segment costs the squared
distance of its samples from their mean (the `"l2"` cost of the
[ruptures](https://github.com/deepcharles/ruptures) library), and the
two classes are ruptures' `Pelt` and `Binseg` on that cost, with
ruptures' interface:

```python
import numpy as np
from scm2cpp_learn import Pelt, Binseg

rng = np.random.default_rng(0)
signal = np.repeat([0.0, 4.0, 1.0, 5.0], 500) + rng.standard_normal(2000)
Pelt(min_size=2, jump=5).fit(signal).predict(pen=20)       # [500, 1000, 1500, 2000]
b = Binseg(min_size=2, jump=5).fit(signal)
b.predict(n_bkps=3)                                        # [500, 1000, 1500, 2000]
b.cuts_                                                    # [500, 1500, 1000]: the order made
```

`Pelt` returns the segmentation of least cost plus `pen` a change
point (PELT, Killick, Fearnhead and Eckley 2012: the dynamic program
over the segments' ends, without the starts that can no longer win).
`Binseg` begins with one segment and each round makes the cut that
lowers the cost most, until `n_bkps` cuts, a gain of `pen` or less, or
a remaining cost of `epsilon` or less. Both return the ends of the
segments in order, the last one n, as ruptures does; a (n, d) signal
has d values a sample; a segment holds at least `min_size` samples and
a cut sits at a multiple of `jump`. Parameters ruptures refuses
(`BadSegmentationParameters`) raise `ValueError`.

`examples/kernel-only/changepoint.scm` writes both searches with each
cost as it is defined, the sums over the segment as loops. Translated
with `-I y,r`, every sum is the difference of two entries of a running
sum formed once before the search: a cost is d + 1 subtractions
whatever the segment's length, where ruptures' `Pelt` and `Binseg` go
over the segment's samples for each (numpy's `var`, one call a
candidate). ruptures' `KernelCPD` with the linear kernel is the same
cost in C over running sums, `jump` fixed at 1.

Against ruptures 1.1.9 (`bench/changepoint-compare.py`; piecewise
constant signals with noise, penalty 3 d log n; one thread, on a
machine busy with other work). The segmentation of least penalised
cost, ruptures' `Pelt` and `Pelt` at `min_size=2, jump=5`, `KernelCPD`
and `Pelt` at `min_size=2, jump=1`:

| samples x values | change points | ruptures.Pelt | Pelt | ratio | same | KernelCPD | Pelt, jump 1 | ratio | same |
|---|---|---|---|---|---|---|---|---|---|
| 2,000 x 1 | 10 | 0.264 s | 0.000164 s | 1611x | yes | 0.00582 s | 0.00194 s | 3.0x | yes |
| 5,000 x 1 | 25 | 0.909 s | 0.000374 s | 2429x | yes | 0.0194 s | 0.00628 s | 3.1x | yes |
| 5,000 x 3 | 25 | 1.19 s | 0.00068 s | 1748x | yes | 0.018 s | 0.00696 s | 2.6x | yes |
| 20,000 x 1 | 100 | 8.06 s | 0.00275 s | 2937x | yes | 0.153 s | 0.0513 s | 3.0x | yes |
| 20,000 x 1 | 5 | 55.4 s | 0.0177 s | 3124x | yes | 1.16 s | 0.394 s | 2.9x | yes |
| 20,000 x 3 | 100 | 8.06 s | 0.00396 s | 2037x | yes | 0.145 s | 0.0615 s | 2.4x | yes |
| 100,000 x 1 | 500 | - | 0.0133 s | - | - | 0.728 s | 0.231 s | 3.1x | yes |
| 100,000 x 3 | 500 | - | 0.0263 s | - | - | 0.762 s | 0.339 s | 2.2x | yes |
| 100,000 x 1 | 5 | - | 0.397 s | - | - | 29.2 s | 10.2 s | 2.9x | yes |

Binary segmentation to the true number of change points,
`min_size=2, jump=5`:

| samples x values | cuts | ruptures.Binseg | Binseg | ratio | same |
|---|---|---|---|---|---|
| 2,000 x 1 | 10 | 0.0953 s | 0.000188 s | 508x | yes |
| 5,000 x 1 | 25 | 0.417 s | 0.000238 s | 1751x | yes |
| 5,000 x 3 | 25 | 0.763 s | 0.000473 s | 1614x | yes |
| 20,000 x 1 | 100 | 2.7 s | 0.000894 s | 3016x | yes |
| 20,000 x 1 | 5 | 1.02 s | 0.000516 s | 1975x | yes |
| 20,000 x 3 | 100 | 16 s | 0.00183 s | 8752x | yes |
| 100,000 x 1 | 500 | 40.9 s | 0.00587 s | 6980x | yes |
| 100,000 x 3 | 500 | 254 s | 0.0142 s | 17907x | yes |
| 100,000 x 1 | 5 | 11.2 s | 0.00185 s | 6037x | yes |

"same": the two return the same change points. `Pelt` drops a start
only from the first end at which a cut there has become possible, so
its result is the optimum for every `min_size` and `jump` (equal to
the dynamic program without pruning on 1,475 random signals);
ruptures' `Pelt` drops it at once, and on 1,471 such signals returned
a segmentation of higher objective in 17, by up to 1.5%. `Binseg`
makes ruptures' cuts, equal gains included (1,373 of 1,373). The
running sums are over the whole signal, so `fit` takes each column's
mean off first; the cost does not see a level.

## Sparse X

`GramLasso`, `GramElasticNet`, `GramRidge`, `GramLinearRegression` and
`GramTruncatedSVD` take a scipy.sparse X (any format; CSR reaches the
kernels). X'X is formed by `examples/kernel-only/sparse.scm`'s
`csr-gram` -- each row's outer product into the upper triangle, rows in
order, blocks of rows on threads into their own G's -- and X'y and X B
by `csr-mm`; the intercept is the n xm xm' correction, as scikit-learn's
sparse coordinate descent keeps X uncentred too. After X'X the fits are
the dense ones, so the answers equal the dense X's to 1e-15 and are
exact: scikit-learn's sparse Ridge and LinearRegression are iterative
(sparse_cg, lsqr) and agree with its own dense answers only to their
tolerance (1e-5 and 1e-7 here).

Measured (`bench/sparse-compare.py`, the MKL build, best of two; load
average 10 to 29):

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| Lasso, 200,000 x 200, 5% dense | 0.16 s | 0.067 s | 2.4x | 2.6x |
| ElasticNet, 200,000 x 200, 5% dense | 0.16 s | 0.059 s | 2.6x | 3.4x |
| Ridge, 200,000 x 200, 5% dense | 0.056 s | 0.064 s | 0.9x | 0.9x |
| LinearRegression, 200,000 x 200, 5% dense | 0.074 s | 0.076 s | 1.0x | 1.3x |
| TruncatedSVD (randomized), 200,000 x 200, 5% dense | 0.86 s | 0.11 s | 8.1x | 6.2x |
| TruncatedSVD (arpack), 200,000 x 200, 5% dense | 1.54 s | 0.11 s | 15x | 13x |
| Lasso, 100,000 x 1,000, 1% dense | 0.14 s | 0.069 s | 2.1x | 3.0x |
| Ridge, 100,000 x 1,000, 1% dense | 0.043 s | 0.082 s | 0.5x | 0.6x |
| TruncatedSVD (arpack), 100,000 x 1,000, 1% dense | 1.41 s | 0.16 s | 8.7x | 8.7x |
| Lasso, 50,000 x 2,000, 0.5% dense | 0.11 s | 0.15 s | 0.7x | 1.2x |
| Ridge, 50,000 x 2,000, 0.5% dense | 0.024 s | 0.23 s | 0.1x | 0.2x |
| TruncatedSVD (randomized), 50,000 x 2,000, 0.5% dense | 0.16 s | 1.49 s | 0.1x | 0.6x |

The Gram route pays p^2 memory and p^3 for the solve or the
eigenproblem whatever the sparsity, where scikit-learn's iterative
sparse solvers pay a few passes over the nonzeros. So it wins for
moderate p (a few hundred) and for TruncatedSVD against arpack, and
loses for p in the thousands with few nonzeros per row: there, Ridge
and LinearRegression are better left to scikit-learn's sparse solvers
(at their tolerance), and the randomized TruncatedSVD to scikit-learn.

## Bayesian ridge

`CovBayesianRidge` is scikit-learn's `BayesianRidge` -- the same model,
the same defaults, the same iteration (MacKay's updates of the noise
precision `alpha_` and the weight precision `lambda_`, stopping when
the posterior mean moves by less than `tol`) -- with the linear
algebra moved into the eigenbasis of the Gram matrix.  scikit-learn
takes the SVD of X once and multiplies by X again in every iteration
for the squared error.  Here X enters once, through X'X (X X' when
n <= p): one eigendecomposition, after which the posterior mean, its
norm and the squared error are sums over the eigenvalues, O(p) per
iteration.  `sigma_` (the posterior covariance) and
`predict(return_std=True)` are there as in scikit-learn.

```python
from scm2cpp_learn import CovBayesianRidge
m = CovBayesianRidge().fit(X, y)          # fit_intercept=True, as sklearn
mean, std = m.predict(X_new, return_std=True)
```

Measured (`bench/bayesian-ridge-compare.py` in the repository:
Gaussian designs, a sparse truth plus noise, whole fits including
`sigma_`, one core, best of three, sklearn 1.9.1):

| n x p          | `CovBayesianRidge` | sklearn `BayesianRidge` | ratio | iterations (both) | max coefficient difference |
|----------------|--------------------|-------------------------|-------|-------------------|----------------------------|
| 1,800 x 200    | 0.005 s            | 0.026 s                 | 5.2x  | 3                 | 3.6e-15                    |
| 5,000 x 1000   | 0.257 s            | 1.231 s                 | 4.8x  | 4                 | 6.7e-15                    |
| 100,000 x 200  | 0.126 s            | 3.495 s                 | 27.8x | 3                 | 2.8e-14                    |
| 100,000 x 500  | 0.475 s            | 8.909 s                 | 18.8x | 3                 | 1.6e-14                    |
| 500 x 5000     | 0.662 s            | 8.689 s                 | 13.1x | 71                | 1.7e-15                    |

The iteration counts are identical and the coefficients agree to
rounding, so the gap is the linear algebra alone: X'X by one BLAS
product against a full SVD of the tall X, and no pass over X inside
the loop.  At 500 x 5000 scikit-learn takes the full 5000 x 5000 SVD
for `sigma_`; here `sigma_` comes from the 500 x 500 kernel side by
the Woodbury identity.  This estimator is numpy, not translated code:
the eigendecomposition is LAPACK's either way.

## Classifiers and SVRs: `LinearSVM`, `KernelSVM`, `LinearSVR`, `KernelSVR`, `L1LogisticRegression`

Three classifiers and two regressors, each the algorithm scikit-learn runs, written out
in the Scheme subset and translated plainly (no derivation; the C++
is committed under `_generated/classifiers*`):

| class | algorithm | scikit-learn counterpart |
|---|---|---|
| `LinearSVM` | liblinear's dual coordinate descent for the hinge loss (random order, shrinking) | `LinearSVC(loss="hinge", dual=True, fit_intercept=False)` |
| `KernelSVM` | libsvm's SMO (WSS3, shrinking, the bias) over the whole kernel matrix | `SVC` (`kernel="rbf"`, `"linear"` or `"precomputed"`) |
| `L1LogisticRegression` | liblinear's newGLMNET (Newton over coordinate descent, line search) | `LogisticRegression(l1_ratio=1, solver="liblinear", fit_intercept=False)` |
| `LinearSVR` | liblinear's dual coordinate descent for the epsilon-insensitive loss (random order, shrinking) | `LinearSVR(loss="epsilon_insensitive", dual=True, fit_intercept=False)` |
| `KernelSVR` | the same SMO as `KernelSVM`, set up as libsvm's epsilon-SVR (2n variables) | `SVR` (`kernel="rbf"`, `"linear"` or `"precomputed"`) |

```python
from scm2cpp_learn import LinearSVM, KernelSVM, L1LogisticRegression
LinearSVM(C=1.0).fit(X, y).predict(X_new)
KernelSVM(C=1.0, gamma="scale").fit(X, y).decision_function(X_new)
L1LogisticRegression(C=0.1).fit(X, y).predict_proba(X_new)
```

The classifiers take two classes (the second of `classes_` is the
positive one), and `tol` / `max_iter` mean what they mean in scikit-learn.
`KernelSVM` and `KernelSVR` build the kernel matrix in numpy and keep all of it,
n x n doubles (800 MB at n = 10,000), where `SVC` computes rows on
demand through a cache; that is its price.

Measured with `check-classifiers.py` (in this directory): the same
problem and stopping rule on both sides, one core, best of three,
sklearn 1.9.1, load average under 2. Ours includes building the kernel
matrix (`KernelSVM`) or transposing X into columns
(`L1LogisticRegression`):

| problem | ours | scikit-learn | ratio | objective (ours / sklearn) | same predictions |
|---|---|---|---|---|---|
| `LinearSVM`, 5,000 x 200 | 0.379 s | 0.598 s | 1.6x | 1541.06 / 1541.29 | 99.5% |
| `LinearSVM`, 100,000 x 200 | 23.0 s | 41.7 s | 1.8x | 34503.5 / 34500.7 | 98.9% |
| `LinearSVM`, 2,000 x 20,000 | 0.975 s | 1.894 s | 1.9x | 0.052484 / 0.052428 | 100% |
| `KernelSVM` rbf, 2,000 x 50 | 0.068 s | 0.139 s (precomputed 0.081 s) | 2.1x (1.2x) | -1065.5026 / -1065.5026 | 100% |
| `KernelSVM` rbf, 5,000 x 50 | 0.501 s | 1.032 s (precomputed 0.588 s) | 2.1x (1.2x) | -2628.1422 / -2628.1422 | 100% |
| `KernelSVM` rbf, 10,000 x 50 | 2.12 s | 4.15 s (precomputed 2.61 s) | 2.0x (1.2x) | -4994.9982 / -4994.9982 | 100% |
| `L1LogisticRegression`, 5,000 x 200, C=0.1 | 0.064 s | 0.103 s | 1.6x | 61.676698 / 61.676708 | 100% |
| `L1LogisticRegression`, 20,000 x 500, C=0.05 | 1.20 s | 2.23 s | 1.9x | 106.77913 / 106.77915 | 100% |
| `L1LogisticRegression`, 100,000 x 200, C=0.05 | 9.06 s | 18.7 s | 2.1x | 349.61154 / 349.61216 | 100% |

On 2,000 x 20,000 neither side reaches the optimum at tol 1e-4 (the
objective at tol 1e-10 is 0.0519588), and where each stops depends on
the coordinate order: over eight seeds ours stops at 0.05240 to
0.05251 (0.9 to 1.1% above the optimum), `LinearSVC`, whose order is
random unless `random_state` is given, at 0.05242 to 0.05319 (0.9 to
2.4%). When `LinearSVC` draws one of its worse orders the gap passes
the script's 0.5% bound and the row prints `<-- disagrees`; ours is
then the better solution of the two, so the flag there is not a fault.

The regressors, from the same script (C = 1, epsilon 0.1):

| problem | ours | scikit-learn | ratio | agreement |
|---|---|---|---|---|
| `LinearSVR`, 5,000 x 200 | 1.32 s | 2.53 s | 1.9x | both at the 1,000-sweep cap; objective 779.99 / 790.72 |
| `LinearSVR`, 20,000 x 500 | 22.1 s | 36.6 s | 1.7x | both at the cap; objective 3741.4 / 3712.2 |
| `KernelSVR` rbf, 1,000 x 10 | 0.023 s | 0.043 s | 1.9x | iterations 2,172 / 2,177; predictions within 4e-4 |
| `KernelSVR` rbf, 3,000 x 10 | 0.246 s | 0.332 s | 1.3x | iterations 7,471 / 7,581; within 5e-4 |
| `KernelSVR` rbf, 6,000 x 10 | 1.18 s | 1.38 s | 1.2x | iterations 16,805 / 16,630; within 5e-4 |

`LinearSVR` on these data does not reach its tolerance in 1,000 sweeps on
either side, and at the cap the random order alone moves the objective
by about 1% (scikit-learn's own seeds give 776-789 at 5,000 x 200);
with 20,000 sweeps both land on 728.58.  `KernelSVR`'s gain shrinks
with n here because the 10 features make each kernel row cheap for
libsvm to compute, while ours reads the rows of a matrix of n^2
doubles; the predictions agree to within scikit-learn's tolerance.

The objectives agree to the stopping tolerance on both sides, not to
rounding. The linear SVM on tall data stops at the 1,000-sweep cap on
both sides, so there the two land a hair apart and 1% of the
predictions differ. The gain is the same in all three: the same
algorithm, run as dense loops that vectorise, against libsvm's and
liblinear's sparse rows. The package is compiled at `-O3` with
`-fstrict-overflow`: Python's build flags carry
`-fno-strict-overflow`, which keeps the compiler from treating the
flat index `i*p + j` as an induction variable and makes the linear
SVM 25% slower.

## NMF: `CDNMF`

`CDNMF` is scikit-learn's `NMF(solver="cd")` -- Frobenius loss, no
regularization, no shuffling -- as the translator derives it.
`examples/kernel-only/nmf-cd.scm` writes the half step with the
residual R = X - W H and no Gram matrix. `--derive` memoises R H' over
the hoisted H H' and distributes the residual through the memo, so the
compiled half step is scikit-learn's `XHt - W HHt` with R never formed.
Like `DerivedLasso`, it is built in three variants (`nmf_backend()`
says which is taken: cublas when a device answers, else blas, else
loops).

```python
from scm2cpp_learn import CDNMF
model = CDNMF(n_components=20, random_state=0)   # init="random", as sklearn's
W = model.fit_transform(X)                       # H in model.components_
```

`init="random"` draws the start as scikit-learn does, so the same seed
gives the same W and H. scikit-learn's default `"nndsvda"` is not
offered; pass `init="custom"` with its W and H for that start.
Measured with `check-classifiers.py --only nmf` against
`NMF(solver="cd", init="random")` from the same seed, tol 1e-4, at most
200 iterations, one core:

| n x p, k | `CDNMF` cuBLAS | `CDNMF` BLAS | sklearn | iterations | max \|H - H_sklearn\| |
|---|---|---|---|---|---|
| 1,000 x 500, 10 | 0.441 s (0.6x) | 0.212 s (1.15x) | 0.244 s | 200 / 200 | 1.3e-13 |
| 5,000 x 2,000, 20 | 7.01 s (1.6x) | 8.27 s (1.36x) | 11.25 s | 200 / 200 | 4.1e-12 |
| 20,000 x 1,000, 30 | 16.9 s (1.8x) | 20.6 s (1.46x) | 30.1 s | 200 / 200 | 2.4e-12 |

The iterates are scikit-learn's to rounding. The cuBLAS variant pays
from the middle size on; at 1,000 x 500 its transfers cost more than
the products save, and `backend="blas"` is the faster choice there.

## Graphical lasso and RANSAC: `CDGraphicalLasso`, `LinearRANSAC`

Two more of scikit-learn's algorithms, written out in the Scheme subset
and translated plainly.

- `CDGraphicalLasso` is `GraphicalLasso(mode="cd")`: `_graphical_lasso`
  with `enet_coordinate_descent_gram` inside it, its two matrix-vector
  products as dgemv. `alpha`, `tol`, `enet_tol`, `max_iter` and
  `assume_centered` mean what they mean in scikit-learn. scikit-learn's
  `costs_` (a log-determinant every iteration) is not computed.
- `LinearRANSAC` is `RANSACRegressor` around `LinearRegression`, with
  the same defaults. With scikit-learn installed, the subsets are drawn
  exactly as it draws them, so `random_state` gives scikit-learn's fit.

```python
from scm2cpp_learn import CDGraphicalLasso, LinearRANSAC
prec = CDGraphicalLasso(alpha=0.1).fit(X).precision_
fit = LinearRANSAC(random_state=0).fit(X, y)       # fit.coef_, fit.inlier_mask_
```

Measured through the package, one core, best of three, against
scikit-learn on the same data (an AR(1) design with n = 20p for the
graphical lasso, 100 iterations on both sides; a linear model with
outliers for RANSAC, max_trials 1000):

| problem | ours | scikit-learn | ratio | agreement |
|---|---|---|---|---|
| `CDGraphicalLasso`, p = 50 | 0.0069 s | 0.306 s | 44.5x | 100 / 100 iterations, precision to 1.8e-14 |
| `CDGraphicalLasso`, p = 200 | 0.286 s | 1.62 s | 5.7x | precision to 2.6e-14 |
| `CDGraphicalLasso`, p = 800 | 33.9 s | 43.8 s | 1.3x | precision to 5.0e-14 |
| `LinearRANSAC`, 10,000 x 5 | 0.0254 s | 0.0916 s | 3.6x | 98 / 98 trials, same inliers |
| `LinearRANSAC`, 100,000 x 10 | 0.153 s | 0.241 s | 1.6x | 97 / 97 trials, same inliers |
| `LinearRANSAC`, 20,000 x 20 | 0.470 s | 1.19 s | 2.5x | 1,000 / 1,000 trials, same inliers |

Both gains are mostly scikit-learn's Python between its compiled steps:
the per-column bookkeeping of the graphical lasso, and the per-trial
validation and fitting of RANSAC. They shrink as the compiled part
grows (the graphical lasso at large p).

## SGD, OMP and LARS: `SGDLinearClassifier`, `SGDLinearRegressor`, `GramOMP`, `GramLars`, `GramLassoLars`

scikit-learn's own algorithms, translated:

- `SGDLinearClassifier` and `SGDLinearRegressor` are
  `SGDClassifier` / `SGDRegressor` at their defaults, run by
  `_plain_sgd` with the points in order. Against
  `shuffle=False` the weights are bit-identical. scikit-learn's
  shuffling generator is not reproduced.
- `GramOMP` is `OrthogonalMatchingPursuit` over the Gram matrix (its
  route for n > p, taken here always; X'X and X'y by dsyrk and dgemv).
- `GramLars` and `GramLassoLars` are `Lars` and `LassoLars` over the
  Gram (their route for n > p, taken here always; the Gram formed in
  numpy).

```python
from scm2cpp_learn import SGDLinearClassifier, GramOMP, GramLassoLars
SGDLinearClassifier().fit(X, y).predict(X_new)
GramOMP(n_nonzero_coefs=10).fit(X, y).coef_
GramLassoLars(alpha=0.01).fit(X, y).coef_
```

Each gives scikit-learn's coefficients, to the bit for SGD and to 1e-15
for the rest, with the same number of epochs or steps. The speed is the
repository README's table: 1.0-3.3x for SGD, 1.1-2.8x for OMP and
1.2-5.0x for LARS, largest on small problems, where scikit-learn's
Python between steps dominates.

## L2 logistic regression and Huber: `LBFGSLogisticRegression`, `LBFGSHuberRegressor`

`LogisticRegression(solver="lbfgs")` (the default; two classes
binomial, more multinomial) and `HuberRegressor`, with scipy's
L-BFGS-B written out in the subset under them. The products are dgemm
or dgemv where a CBLAS links.

```python
from scm2cpp_learn import LBFGSLogisticRegression, LBFGSHuberRegressor
LBFGSLogisticRegression(C=1.0).fit(X, y).predict_proba(X_new)
LBFGSHuberRegressor(epsilon=1.35).fit(X, y).coef_
```

Both take scikit-learn's iterations one for one and give its
coefficients to rounding (1e-13 at worst). The speed is the repository
README's table: 1.1-8x for the logistic regression (near 1x on a large
binary problem, where both sides are two matrix-vector products per
evaluation) and 2.5-18x for Huber.

## Gaussian mixture, FastICA, PCA: `EMGaussianMixture`, `ParallelFastICA`, `CovPCA`

`GaussianMixture(covariance_type="full")`, `FastICA` at its defaults
and `PCA` by the covariance's eigenvectors (scikit-learn's
"covariance_eigh", what "auto" picks for a tall design), each
scikit-learn's algorithm translated, the products dgemm / dsyrk where a
CBLAS links and the eigenproblem written in the subset.

```python
from scm2cpp_learn import EMGaussianMixture, ParallelFastICA, CovPCA
EMGaussianMixture(4, random_state=0).fit(X).predict(X)   # KMeans start: scikit-learn's
ParallelFastICA(random_state=0).fit(X).transform(X)
CovPCA(n_components=10).fit(X).components_
```

From the same `random_state` each takes scikit-learn's iterations and
lands on its parameters to rounding. The speed is the repository
README's table: 1.6-2.4x for the mixture, 1.1-1.4x for FastICA, and
for PCA 1.3-4x up to about 100 features, 0.6-0.8x at 200-500, where
LAPACK's eigensolver wins.

## Perceptron, ARD, LassoLarsIC, L1 linear SVM: `SGDPerceptron`, `CovARDRegression`, `GramLassoLarsIC`, `L1LinearSVM`

- `SGDPerceptron` is `Perceptron`. `SGDLinearClassifier` /
  `SGDLinearRegressor` also take `loss="perceptron"` /
  `"epsilon_insensitive"`, `learning_rate="constant"` / `"pa1"` /
  `"pa2"` and `penalty=None`, which covers scikit-learn's replacements
  for the passive-aggressive estimators. All run with shuffle=False.
- `CovARDRegression` is `ARDRegression` (n >= p). With `hoist=True`,
  the default, the kept features' Gram comes from X'X formed once;
  `hoist=False` forms it every iteration, as scikit-learn does.
- `GramLassoLarsIC` is `LassoLarsIC`. The whole lasso path comes from
  the translated LARS, and the criterion is evaluated from the Gram.
- `L1LinearSVM` is `LinearSVC(penalty="l1", dual=False)`, liblinear's
  solve_l1r_l2_svc. It agrees with scikit-learn to the tolerance,
  because the coordinate order comes from another generator.

```python
from scm2cpp_learn import SGDPerceptron, CovARDRegression, GramLassoLarsIC, L1LinearSVM
SGDPerceptron().fit(X, y)
CovARDRegression().fit(X, y).coef_
GramLassoLarsIC("bic").fit(X, y).alpha_
L1LinearSVM(C=1.0).fit(X, y).coef_
```

Speed, from the repository README's table: SGD 1.2-3x, ARD 1.6-1.9x
(3x with the Gram hoisted), LassoLarsIC 8-20x, the L1 SVM 1.1-1.5x.

## GLMs, CV and Theil-Sen: `LBFGSPoissonRegressor`, `LBFGSGammaRegressor`, `LBFGSTweedieRegressor`, `LBFGSLogisticRegressionCV`, `GramLarsCV`, `GramLassoLarsCV`, `GramOMPCV`, `WeiszfeldTheilSen`

- The GLMs are `PoissonRegressor`, `GammaRegressor` and
  `TweedieRegressor` (solver "lbfgs"), over the same L-BFGS-B as
  `LBFGSLogisticRegression`.
- The CV classes reproduce `LogisticRegressionCV`, `LarsCV`,
  `LassoLarsCV` and `OrthogonalMatchingPursuitCV`: the same folds (KFold
  / StratifiedKFold without shuffling), the same choice of C, alpha or
  number of columns, and the same refit.
- `WeiszfeldTheilSen` is `TheilSenRegressor` on scikit-learn's own
  subsets.

```python
from scm2cpp_learn import LBFGSPoissonRegressor, LBFGSLogisticRegressionCV, GramLassoLarsCV
LBFGSPoissonRegressor(alpha=1e-3).fit(X, counts).predict(X_new)
LBFGSLogisticRegressionCV().fit(X, labels).C_
GramLassoLarsCV().fit(X, y).alpha_
```

Speed, from the repository README's table: the GLMs 1.1-6x, the CV
estimators 1.6-6.6x, Theil-Sen 1.3-1.8x (its subset drawing dominates).

## Feature selection: `f_regression`, `f_classif`, `SelectKBest`, `SelectPercentile`, `GramRFE`

scikit-learn's univariate F statistics and its selectors over them,
and `RFE` around `Ridge` / `LinearRegression`, translated.
`f_regression` also takes an n x q array of targets: the q results in
one product, on the device when one answers.

```python
from scm2cpp_learn import SelectKBest, GramRFE, f_regression
SelectKBest("f_regression", k=20).fit(X, y).get_support()
GramRFE(alpha=1.0, n_features_to_select=10).fit(X, y).ranking_
F, p = f_regression(X, Y)          # Y: n x q, every target at once
```

The same scores, ranking and features as scikit-learn. RFE is 80-1,000x
faster (one Gram and one Cholesky factor, downdated, instead of a refit
per round), and f_regression over many targets 30-50x. The Gram-route
estimators (`GramLassoLarsIC`, `GramLarsCV`, `GramLassoLarsCV`,
`GramLars`, `GramLassoLars`, `CovPCA`) form a large X'X on the device
when one answers. `SCM2CPP_NO_DEVICE=1` keeps everything on the CPU.

## Against Intel's sklearnex

sklearnex (scikit-learn-intelex 2026.2, oneDAL underneath) replaces
some scikit-learn estimators with its own. `bench/sklearnex-compare.py`
times the ones with a counterpart here, sklearnex's estimators
imported directly (not patched in) so that scikit-learn itself is
timed in the same process. The ratios are scikit-learn's or
sklearnex's time over the package's best (its CPU build, or the device
build where one answers). The package was built against Intel MKL
(see the build section), its loops under OpenMP; the load average was
about 2.3, so the times move by some percent.

| estimator, n x p | iterations (sk / sklearnex / ours) | vs scikit-learn, one core | vs sklearnex, one core | vs sklearnex, 20 cores |
|---|---|---|---|---|
| LogisticRegression, 200,000 x 100 | 6 / 12 / 6 | 6.8x (device) | 6.4x (device) | 1.8x (device); on the CPU 0.9x |
| Ridge (alpha 1, no intercept), 200,000 x 200 | - | 1.7x | 0.8x | 2.3x |
| PCA (10 components), 100,000 x 50 | - | 1.4x | 2.2x | 1.4x |
| PCA (10 components), 50,000 x 500 | - | 1.1x | 1.4x | 1.6x (device); on the CPU 1.2x |
| SVC (rbf), 5,000 x 20 | 4,858 / 7 / 4,882 | 1.4x | 1.6x | 0.5x |
| SVR (rbf), 5,000 x 20 | 12,821 / 10 / 12,824 | 1.4x | 1.4x | 0.4x |
| RFE(Ridge), 20 of 200 kept, 20,000 x 200 | - | 138x | 106x | 116x |

On one core the package is ahead everywhere but Ridge, where both
sides are one symmetric rank-k update of the same size and sklearnex
is 0.180 s to 0.219 s. With 20 cores both sides use every core: the
package's loops run under OpenMP and its products in MKL's threads,
so it is ahead on Ridge (the Gram by dsyrk and a Cholesky solve), PCA,
the device build of logistic regression and RFE (an algorithm that
does less work: the Gram once, the Cholesky factor downdated per drop,
where scikit-learn refits), level on logistic regression on the CPU,
and behind on the SVMs: SMO takes thousands of short steps, each
waiting on the last, where sklearnex's solver takes 7 to 10 long ones. sklearnex is
not scikit-learn's arithmetic: its logistic regression takes 12
iterations to scikit-learn's 6 and its coefficients differ from
scikit-learn's by 6e-3, where the package's agree to 4e-15; its SVMs
report a different iteration count. This sklearnex accelerates no
lasso, so the lasso tables above stand against scikit-learn alone.

## The GPU build

Where the CUDA toolkit is at install time, `ParallelFastICA`,
`EMGaussianMixture`, `LBFGSLogisticRegression`,
`LBFGSLogisticRegressionCV`, `LBFGSHuberRegressor` and the `LBFGS*`
GLMs also get the same Scheme translated with `--cuda`
(`libscm2cpp_gpu.so`). Its loops are CUDA kernels and its products
cuBLAS, on arrays that stay on the device. The classes take it when a
device answers and the data has a million entries or more, and give
the CPU build's iterations and results to the last digits. Measured
against scikit-learn: 10-22x for the L-BFGS fits, 6.7x FastICA, 3x the
mixture and LogisticRegressionCV (the repository README's table).
`SCM2CPP_NO_DEVICE=1` keeps everything on the CPU.

## Logistic regression with L1

`CovLogistic` solves L1-penalized logistic regression by
majorization: the logistic Hessian is bounded by X'X/4, so the
quadratic term is the same Gram matrix, fixed once, and each outer
round costs one gradient pass before handing the majorizer to the
same coordinate descent the lasso uses.  Objectives agree with
scikit-learn's `LogisticRegression(penalty="l1",
fit_intercept=False)` at `C = 1/(n lam)` to 9e-15.

## Group lasso

`CovGroupLasso` penalizes whole groups -- `lam * sum_g sqrt(|g|)
||b_g||` -- so correlated features enter or leave together.  Block
coordinate descent on the same Gram machinery: each block visit is
one majorized proximal step (the group's Gram block dominated by its
top eigenvalue, found once), descending monotonically.  With size-one
groups it reduces exactly to the lasso -- verified against sklearn to
9e-16 -- and at convergence the group KKT conditions hold to 2e-12.

## Bootstrap on the GPU

`bootstrap` draws pairs-bootstrap resamples and refits them all at
one lambda.  Each resample's Gram matrix is `X' diag(m) X` for its
multiplicity counts `m`, written as `Xs' Xs` with `Xs = diag(sqrt m) X`
so that numpy hands it to the symmetric rank-k product (`dsyrk`,
half the flops of `X' (diag(m) X)`) -- one BLAS call -- and because
the problems are independent, the descents run as one batch: on the
GPU, one block of threads per resample, each reading its own Gram
matrix.  The products are the cost: at n=5000, p=1000 a hundred
resamples took 18.1 s as general products and 11.2 s as `dsyrk`,
descents included.

```python
betas = model.bootstrap(lam, n_boot=500, seed=0)   # (500, p)
freq = (abs(betas) > 1e-9).mean(axis=0)            # selection frequency
```

Requires constructing the model from `X, y` (a Gram matrix alone
cannot be resampled by rows).  GPU and CPU agree to machine
precision.

## A design with structure

When the design matrix has structure, forming X'X the general way is
the wrong move.  `kernel` exposes the translated functions directly,
and [`scm2cpp-tfs`](https://pypi.org/project/scm2cpp-tfs/) does exactly
that for moving-average designs: it builds the Gram matrix from a
series' prefix sums in O(n p) time, never forming the design.  That
package stands alone -- it carries its own copy of this descent -- so
neither installs the other.

## Where this comes from

The C++ this compiles is committed to `python/scm2cpp-learn/` in the
scm2cpp repository.  `CovLasso` and the rest run on the translation of
`examples/kernel-only/lasso-cov.scm`, a covariance-update sweep
written by hand at the Gram level; `DerivedLasso` runs on the
translation of `examples/kernel-only/lasso-design.scm`, the naive
residual-form descent over X as numpy holds it, with the translator's `--derive --blas`
deriving the same covariance form from it.  The two are the same
sweep over the same `dsyrk`, and they time the same.  To refresh the
committed C++ after changing the Scheme, run `regenerate.sh` -- that
step, and only that step, needs Racket.

## License

MIT, the same as scm2cpp.
