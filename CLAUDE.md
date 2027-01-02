# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Scm2Cpp translates a subset of Scheme into human-readable C++. Scheme
values get no runtime representation: an integer becomes `std::int64_t` (an element of an integer array stays `int`), a vector
becomes `std::array<double,N>` or `std::vector<double>`, a promise
becomes a memoising callable. Types come from whole-program inference;
what inference cannot pin down becomes a C++ template parameter.

## Commands

```console
$ raco link --user vendor/rkanren     # once per machine (or: export PLTCOLLECTS=$PWD/vendor:)
$ ./run-tests.sh                      # full regression suite; expect PASS=555 FAIL=0 (470 on CI: no CUDA device or toolkit, no cblas.h, no numpy)
```

`./run-tests.sh --quick` runs the unit checks and the small programs
only (`probe/patterns-*.scm` and the loop and form probes, `-P omp`
included). `git config core.hooksPath tools/hooks` makes it a pre-commit
hook; it does not replace the full suite.  `--part 1` and `--part 2` are
the two halves CI runs side by side; every check is in exactly one.
`--only REGEX` runs the checks whose names match (`--only derive-lasso`:
that probe in all its rounds) and `-j N` sets how many run at a time (one
per processor by default, at most six).  Every check writes under
`$SCM2CPP_WORK` (`/tmp/scm2cpp-t`), its files named after it; two suites
at once need two such directories and two result files.  The script runs
`raco make` first; by hand in a fresh copy of the tree do the same
(`raco make scm2cpp-file.scm`), or every translation compiles the
translator in memory, 16 seconds instead of under 2.  A copy made with
`cp -r` brings `compiled/` and `tools/compiled/` along; delete them
there first.  They name the files of the tree they came from, so `raco
make` looks at those and finds nothing to do.  Where the CUDA toolkit is
newer than the driver, set `NVCC_APPEND_FLAGS=-arch=native`: such a
driver refuses the toolkit's PTX, and no kernel would be launched.

Translate and run one program (what the suite does with each file of
`CASES=` in `run-tests.sh`, and then compares the output with Racket's by
`test-oracle.rkt`):

```console
$ racket scm2cpp-file.scm -t scm2c.typ prog.scm      # writes prog.hpp + prog.cpp
$ g++ -std=c++17 -I. -include boost/operators.hpp -include boost/optional.hpp \
      -o prog prog.cpp
$ ./prog
```

Use `-O3 -march=native` when timing anything: the generated loop nests
("two or more consecutive inner loops") do not vectorise at `-O2`.

`-M` additionally emits `prog_capi.cpp` (extern "C" wrappers) and
`prog.py` (ctypes loader) so translated functions can be called from
Python on numpy arrays; this only covers functions whose types resolved
concretely (template functions are skipped with a named comment).  The
length of a vector crosses beside the pointer, as `X_len`, where the
function may ask for it (`lengths-asked` in `write-analysis.scm`: all that
is not reading and writing elements by index counts).

The bundled `vendor/rkanren` is mandatory: it is cKanren's constraint
framework over the recursive miniKanren core, and the catalog package
`cKanren` lacks the miniKanren layer this code calls (`nullo`,
`never-pairo`). Do not replace it with the catalog version. The
original cKanren is not in the tree (git history, commit 3c945f9);
nothing may require a `cKanren` collection.

## The Python packages and the benchmarks (any machine)

`notebooks/compare-sklearn.ipynb` is the one-click version on Colab
(the README's badge); keep its cases in step with the package's API.

Everything the README's tables report is reproducible from this tree
with a C++17 compiler, Python 3.10+ and, for the CUDA rows, nvcc plus a
device. Racket is not needed for the packages: the translated C++ under
`python/scm2cpp-learn/src/scm2cpp_learn/_generated/` is committed
(`python/scm2cpp-learn/regenerate.sh` refreshes it and is the only step
that runs the translator). Two kernels are there: `lasso_cov.*`, the
hand-written Gram-route sweep of `lasso-cov.scm` behind `CovLasso` and
everything else, and `derived_cublas/` + `derived_blas/` +
`derived_loops/`, the plain `lasso-design.scm` (X in C order, norms and residual taken inside) translated with
`--derive --cublas` / `--derive --blas` / `--derive` behind
`DerivedLasso`; `setup.py` builds the cuBLAS variant when the toolkit
is there, and the BLAS variant when a CBLAS compiles and links, else
the loop variant; `DerivedLasso(backend=None)` takes cublas when a
device answers, else blas, else loops (`derived_backend()` says
which).  A third library, `classifiers.*`, is `svm-liblinear.scm`,
`svm-smo.scm`, `logistic-l1.scm` and `svr-liblinear.scm` translated
plainly into one, behind `LinearSVM`, `KernelSVM`, `L1LogisticRegression`,
`LinearSVR` and `KernelSVR` (`svm-smo.scm`'s `smo-solve` serves both C-SVC
and epsilon-SVR), and `nmf_cublas/` + `nmf_blas/` + `nmf_loops/` are
`nmf-cd.scm` derived like `lasso-design.scm`, behind `CDNMF`
(`nmf_backend()`); `gramops_blas/` (or `gramops_loops/`) is
`graphical-lasso.scm`, `omp.scm` and `lbfgs-objectives.scm` (scipy's
L-BFGS-B under the logistic and Huber objectives), `gmm.scm`,
`fastica.scm`, `pca.scm` and `ard.scm` with `--blas`, behind
`CDGraphicalLasso`, `GramOMP`, `LBFGSLogisticRegression`,
`LBFGSHuberRegressor`, `EMGaussianMixture`, `ParallelFastICA`,
`CovPCA` and `CovARDRegression`, and `ransac.scm`, `sgd.scm` and
`lars.scm` sit in the classifiers library behind `LinearRANSAC`,
`SGDLinear*` / `SGDPerceptron`, `GramLars` / `GramLassoLars` /
`GramLassoLarsIC` (and the composed `GramLarsCV` / `GramLassoLarsCV`),
`svm-l1.scm` behind `L1LinearSVM` and `theilsen.scm` behind
`WeiszfeldTheilSen`; `lbfgs-objectives.scm` also carries `glm.scm`
(`LBFGSPoissonRegressor`, `LBFGSGammaRegressor`, `LBFGSTweedieRegressor`;
`LBFGSLogisticRegressionCV` and `GramOMPCV` are compositions); gramops
also carries `fscore.scm`, `rfe.scm` and `gram.scm` (`f_regression`,
`f_classif`, `SelectKBest`, `SelectPercentile`, `GramRFE`, and the
Cholesky solve of `GramRidge`), `ridge-gcv.scm` (`GramRidgeCV`) and
`kernel-pca.scm` (`GramKernelPCA`), `lda.scm` (`GramLDA`) and
`truncated-svd.scm` (`GramTruncatedSVD`) and `pls.scm` (`GramPLSRegression`,
`GramPLSCanonical`, `GramCCA`; `GramPLSSVD` uses the same moments),
`fa.scm` (`GramFactorAnalysis`), `linreg.scm` (`GramLinearRegression`),
`quantile.scm` (`FrischNewtonQuantileRegressor`)
and `sparse.scm` (`csr-gram`, on Python threads by blocks of rows, and
`csr-mm`: the scipy.sparse X that `GramLasso`, `GramElasticNet`,
`GramRidge`, `GramLinearRegression` and `GramTruncatedSVD` take), and
`accel_cublas/` is those three and `pca.scm` with `--cublas`, built with
the CUDA toolkit and taken by the wrappers only for large products
(`SCM2CPP_NO_DEVICE=1` keeps them on the CPU); `gpu_cuda/` is
`fastica.scm`, `gmm.scm` and `lbfgs-objectives.scm` translated with
`--cuda`, compiled by nvcc into `libscm2cpp_gpu.so` and taken by
`ParallelFastICA`, `EMGaussianMixture` and the `LBFGS*` classes for a
million entries or more when a device answers; `lagops.*` is
`lag-gram.scm` with `--derive` and nothing else (the moments of a lag
design from running sums, one thread), behind `lag_moments` and
`LagRidge` (a forecaster: `fit(series)`, so no line in
`check-sklearn.py`; `check-wheel.py` has its check); `changepoint.*` is
`changepoint.scm` with `-I y,r` and nothing else (each segment cost a
difference of running sums, one thread), behind `Pelt` and `Binseg`
(the ruptures library's interface: `fit(signal)` then `predict(pen)` /
`predict(n_bkps=..)`, so again `check-wheel.py` and not
`check-sklearn.py`); everything is compiled
at `-O3` with `-fstrict-overflow` (Python's `-fno-strict-overflow` costs
the linear SVM 25%). The classifiers and gramops are translated with `-P
omp` and compiled, as are the loop variants for the products of
`scm2cpp-loops.hpp`, with `-fopenmp` where a probe compiles (not on
Windows, not with `SCM2CPP_NO_OPENMP=1`); `OMP_NUM_THREADS` sets their
threads, one per physical core by default (`scm2cpp::omp_team()` in
`scm2cpp.hpp`, the `num_threads` of every directive; `SCM2CPP_OMP_THREADS`
is the cap). The BLAS variants link Intel MKL where
pkg-config knows `mkl-dynamic-lp64-gomp` (`-DSCM2CPP_MKL`, which makes
`scm2cpp-blas.hpp` include `mkl_cblas.h` / `mkl_lapacke.h`;
`SCM2CPP_NO_MKL=1` skips it), else OpenBLAS with LAPACKE; the suite
itself always uses OpenBLAS.

```console
$ python3 -m venv ~/venv-scm2cpp && . ~/venv-scm2cpp/bin/activate
$ pip install numpy scikit-learn celer skglm       # sklearn is the reference; celer/skglm optional rows
$ pip install python/scm2cpp-learn                 # setup.py runs nvcc on batch_capi.cu when nvcc is on PATH
$ python -c 'import scm2cpp_learn as m; print(m.__version__, m.cuda_available())'
```

Wheels (`py3-none-<platform>`: the extensions are ctypes-loaded
shared libraries, so one build serves every Python) are built by
`.github/workflows/wheels.yml` (cibuildwheel, run by hand: manylinux
x86_64, macOS arm64 (15 or later) and Windows AMD64 (MSVC against
OpenBLAS's release, `SCM2CPP_OPENBLAS_DIR`; setup.py exports the
`scm2cpp_*` wrappers of each `*_capi.cpp`), OpenBLAS bundled, no CUDA,
`python/scm2cpp-learn/check-wheel.py` as the test; then its notebook
job runs the Colab notebook top to bottom on the Linux wheel by
`tools/run-notebook.py`, on a runner with no GPU and no nvidia-smi --
the suite never runs the notebook) and uploaded from here with twine
next to the sdist; the GPU builds come only from the
sdist (`pip install --no-binary scm2cpp-learn scm2cpp-learn`).
`SCM2CPP_NO_CUDA=1` builds without CUDA where nvcc is present.
The package was `scm2cpp-lasso` / `scm2cpp_lasso` up to 0.17.0;
`python/scm2cpp-lasso/` is now the forwarding package under that name
(pure Python, `dependencies = ["scm2cpp-learn>=X"]`, its module replaces
itself in `sys.modules` by `scm2cpp_learn` with a DeprecationWarning),
built here with `python -m build` and uploaded with each release, its
version and dependency bumped to the release's.

Reinstall (`pip install python/scm2cpp-learn`, no `-e`) after any
change under `src/scm2cpp_learn/` -- `batch_capi.cu` is compiled at
install time, for the devices that answer then (`run_nvcc` in `setup.py`), and
`_libfind.py` binds the C entry points by name, so a
stale `libscm2cpp_batch.so` shows up as a missing symbol or a fallback
to the CPU, not as an error.  pip builds in the package's directory and
leaves `build/` (git-ignored) there; an extension is made again when a
file of `_generated/` or `setup.py` is newer (`depends`).  After a change
of the compiler or of a `SCM2CPP_NO_*` variable, remove
`python/scm2cpp-learn/build/`. cuML (`pip install cuml-cu12`, CUDA 12)
installs into the same venv (checked with Python 3.14, cuML 26.08);
`bench/lasso-compare.py` then fills in its row.

The scripts, and which table each feeds ("the README's table" below
now means `docs/benchmarks.md`, or `docs/lasso.md` for the lasso
rows; the README keeps the one-line summary table):

- `bench/lasso-table.py` -- the first table (n=1800, p=200, 4096
  lambdas): residual kernel, covariance kernel warm/cold, GPU, sklearn
  with and without `precompute`.
- `bench/lasso-compare.py [--nobs N] [-p P] [--cv-only]` -- the cold
  grid against sklearn/celer/skglm/cuML, the warm 400-lambda path, and
  the `CovLassoCV` rows (CPU, CUDA, sklearn `LassoCV`); the CV table's
  four shapes are `--cv-only` at (1800,200), (5000,1000),
  (100000,200), (100000,500).
- `bench/multitask-compare.py [--cv] [--nobs N] [-p P] [-t 8]` -- the
  multi-task table (single fits without `--cv`, the CV pair with).
- `bench/cv-grid-designs.py [--nobs N] [-p P] [--spans 1 5 10]` -- the
  GPU designs for a CV grid side by side (replicated cold threads,
  fold-indexed threads, warm runs, one block per problem), kernel time
  alone plus the whole-estimator CPU row; the comparison behind the
  block-per-problem kernel `CovLassoCV` and `CovMultiTaskLassoCV`
  launch.
- `bench/lasso-memory-compare.py` -- peak memory of the Gram route
  against the residual route.
- `bench/ridge-enet-compare.py [--nobs N] [-p P]` -- the elastic-net
  path (`CovLasso` with `l1_ratio=0.5` against `enet_path`) and the
  ridge path (`CovRidge` against `Ridge` per alpha and `RidgeCV`),
  whole calls on one core; the package README's elastic-net/ridge
  table.  `bench/lasso-compare.py --cv-only --l1-ratio 0.5` is the
  `ElasticNetCV` table beside the `LassoCV` one.
- `bench/nmf-compare.py --kernel-dir LABEL=DIR..` -- `nmf-cd.scm`
  plain / `--derive --blas` / `--derive --cublas` against
  `NMF(solver="cd")`; the README's NMF table.
- `bench/glasso-compare.py`, `bench/kmeans-compare.py`,
  `bench/ransac-compare.py --kernel-dir ..` -- `graphical-lasso.scm`,
  `kmeans.scm`, `ransac.scm` against `GraphicalLasso`, `KMeans(lloyd)`
  and `RANSACRegressor` on the same starts / subsets; the README's
  table for each.
- `bench/sgd-omp-lars-compare.py --sgd-dir DIR --omp-dir DIR --lars-dir DIR`
  -- `sgd.scm`, `omp.scm` (`--blas`) and `lars.scm` against
  `SGDClassifier`/`SGDRegressor` (shuffle off), `OrthogonalMatchingPursuit`,
  `Lars`/`LassoLars`; the README's table.
- `bench/lbfgs-compare.py` -- the package's `LBFGSLogisticRegression`
  and `LBFGSHuberRegressor` (`lbfgs.scm` under `logistic-lbfgs.scm` /
  `huber.scm`, `--blas`) against `LogisticRegression` and
  `HuberRegressor`, iterations and coefficients side by side; the
  README's L-BFGS table.
- `bench/gmm-ica-pca-compare.py` -- the package's `EMGaussianMixture`,
  `ParallelFastICA` and `CovPCA` against `GaussianMixture`, `FastICA`
  and `PCA` from the same starts; the README's table.
- `bench/linear-variants-compare.py` -- `SGDPerceptron` and the
  passive-aggressive SGD options, `CovARDRegression` (Gram hoisted and
  not), `GramLassoLarsIC` and `L1LinearSVM` against `Perceptron`,
  `SGDClassifier`/`SGDRegressor` (pa1), `ARDRegression`, `LassoLarsIC`
  and `LinearSVC(penalty="l1")`; the README's table.
- `bench/glm-cv-compare.py` -- the GLMs, `LBFGSLogisticRegressionCV`,
  `GramLarsCV` / `GramLassoLarsCV`, `GramOMPCV` and `WeiszfeldTheilSen`
  against their scikit-learn counterparts; the README's table.
- `bench/select-compare.py` -- `f_regression` (one and many targets),
  `SelectKBest`, `GramRFE` against scikit-learn, and the device Gram
  under `GramLassoLarsIC` / `GramLassoLarsCV` / `CovPCA` against the CPU;
  the README's two tables.
- `bench/eigen-compare.py [--threads 1|all]` -- `GramRidgeCV`
  against `RidgeCV` (cv=None), tall and wide, 3 and 50 alphas, and
  `GramKernelPCA` against `KernelPCA` (rbf with 5 and 50 components,
  linear), `GramLDA` against `LinearDiscriminantAnalysis` (each
  solver) and `GramTruncatedSVD` against `TruncatedSVD` (randomized
  and arpack), the PLS/CCA family against `cross_decomposition`,
  `GramFactorAnalysis` against `FactorAnalysis` (randomized and
  lapack) and `GramLinearRegression` against `LinearRegression`;
  the package README's RidgeCV, KernelPCA, LDA, TruncatedSVD, PLS,
  FactorAnalysis and LinearRegression tables and docs/benchmarks.md's.
- `bench/sparse-compare.py [--threads 1|all]` -- a scipy.sparse X:
  `GramLasso`, `GramElasticNet`, `GramRidge`, `GramLinearRegression`
  and `GramTruncatedSVD` against their scikit-learn counterparts on
  the same CSR matrix; the package README's sparse table.
- `bench/quantile-compare.py [--threads 1|all] [--solver highs|highs-ipm] [--big]` --
  `FrischNewtonQuantileRegressor` against `QuantileRegressor`
  (its default solver, HiGHS's dual simplex, or HiGHS's interior point
  code): objectives, coefficients and fit times; the package README's
  quantile regression table.
- `bench/darts-dtw-compare.py --dir DIR [--quick]` -- the `-M` build of
  `examples/kernel-only/dtw.scm` (DIR; the commands are in the script's
  head) put inside the darts library's dynamic time warping: the cost
  matrix, the path and the multi-grid window, compared with darts' own
  (the cells bit for bit) and timed; docs/benchmarks.md's darts table.
  Needs `pip install darts`.
- `bench/darts-quantile-compare.py [--quick]` --
  `FrischNewtonQuantileRegressor` in the place of `QuantileRegressor`
  inside darts' `LinearRegressionModel(likelihood="quantile")`:
  coefficients, predicted quantiles and fit times; the same section.
  Needs `pip install darts scm2cpp-learn`.
- `bench/lag-ridge-compare.py [--threads N] [--quick]` -- `LagRidge`
  against `Ridge` and `GramRidge` on the window matrix of the same
  series (the making of the matrix included): fit times and the largest
  difference of the forecasts; the package README's lag table and
  docs/benchmarks.md's.
- `bench/changepoint-compare.py [--threads N] [--quick] [--slow-limit N]`
  -- `Pelt` and `Binseg` against ruptures' `Pelt`, `Binseg` and
  `KernelCPD` (linear kernel) on the least-squares cost: times, whether
  the change points agree, the objectives where they do not; the
  package README's change-point tables and docs/benchmarks.md's.
  Needs `pip install ruptures`.
- `bench/cuda-compare.py` -- the `--cuda` build (`libscm2cpp_gpu.so`)
  against the CPU build and scikit-learn: FastICA, the mixture, the
  L-BFGS fits; the README's `--cuda` table.
- `bench/sklearnex-compare.py [--threads 1|all]` -- the package
  against scikit-learn and Intel's sklearnex (imported directly, not
  patched) on LogisticRegression, Ridge, PCA, SVC, SVR and RFE(Ridge):
  one core (`--threads 1`, under `taskset -c 0`) and every core; the
  package README's sklearnex table.  Needs `pip install
  scikit-learn-intelex` in the venv.
- `bench/fast-anything/compare.py` -- the plain numpy lasso and NMF of
  `bench/fast-anything/{lasso,nmf}/app.py`, their fast-anything Rust
  ports (made first by `fast-anything go --agent claude -- python
  app.py` in each folder, which appends the import shim to app.py),
  scikit-learn and the package, each in its own process; the README's
  fast-anything table.  Commit app.py without the shim.
- `bench/sklearn-compat-overhead.py --old DIR --new DIR` -- any two
  package copies against each other (written for what the scikit-learn
  interface cost in 0.14.0; 0.17's speed check against 0.15.1 used it):
  each estimator's fit and predict, in alternating processes; run under
  `taskset -c N`, or with `OMP_NUM_THREADS` etc. set for every core.
- `bench/dbscan-compare.py --kernel-dir LABEL=DIR..` -- `dbscan.scm`
  against `DBSCAN(algorithm="brute")` and the default; the README's
  DBSCAN table.
- `bench/logistic-l1-compare.py --kernel-dir DIR` -- liblinear's L1
  logistic regression written in the subset (`logistic-l1.scm`,
  built with `-M`) against `LogisticRegression(solver="liblinear")`;
  the README's L1 logistic table.
- `bench/bayesian-ridge-compare.py [--shape N,P ..]` --
  `CovBayesianRidge` against `BayesianRidge`, whole fits with
  `sigma_`; the package README's Bayesian ridge table.
- `bench/svm-compare.py --liblinear-dir DIR --kernel-dir DIR.. --dual-dir DIR`
  -- liblinear's solver written in the subset (`svm-liblinear.scm`,
  plain) and the derived linear SVM (`svm-kernel.scm` built with
  `-M`, plain / `--derive --blas` / `--derive --cublas`) against
  `LinearSVC`, and the kernel-form SVM (`svm-dual.scm`) on an RBF
  kernel against `SVC`; the README's SVM tables.

Protocol shared by all of them: BLAS/OpenMP pinned to one thread inside
the scripts, and the process pinned to cores (`taskset -c 0-3 python
bench/...`) so a loaded machine still gives a usable number -- report
the load average with any number taken while other jobs run (the README
figures: i9-10900X, RTX 4090, sklearn 1.9.0). `--best N` where offered
is best-of-N. `run-tests.sh` does not build the package (its
`pymodule-lasso` case is the `-M` wrapper route with the system
`python3`); the package's own checks are
`python/scm2cpp-learn/check-gpu.py`, run in the venv after a reinstall:
every GPU path (`CovLassoCV`, `CovMultiTaskLassoCV`, the cold batches,
the shared-memory fallback) against its CPU path, expected to agree to
1e-14; and `check-derived.py`: `DerivedLasso` against `CovLasso` and
sklearn on a tall and a wide design, expected to agree to 1e-8, with
the whole-call times of the three; and `check-classifiers.py`: the
three classifiers against `LinearSVC`, `SVC` and `LogisticRegression`
on the same problem and stopping rule, expected to agree to 0.5% in
the objective and 98% in the predictions (both sides stop at a
tolerance), with the times the package README's classifier table
reports; and `check-sklearn.py`: scikit-learn's `check_estimator` over
every estimator (expected: every one ok, the expected failures listed
with their reasons in the script; `CHECK_PARAMS` gives the PLS family
`n_components=1` as scikit-learn's own checks do).  `scm2cpp-tfs` has one
of its own, `python/scm2cpp-tfs/check-tfs.py`: every answer against the
design, the windows and the sums written out with numpy, expected to agree
to rounding, for a price and next to a value of 1e8 as well.

The estimators derive from scikit-learn's `BaseEstimator` and mixins
when scikit-learn is installed and from a numpy-only stand-in when it
is not (`_compat.py`); scikit-learn stays an optional dependency.
`__init__` stores its arguments untouched (conversions such as
`float(C)` happen in `fit`), inputs go through `fit_xy` / `fit_x` /
`pred_x`.  They stand by family in `_lasso.py`, `_ridge.py`, `_svm.py` and
so on (section 7 of `FILES.md`), over `_backends.py` (which library a
fit runs on), `_numerics.py` and `_common.py`; `__init__.py` only names
them.  A new estimator goes into its family's module, its name into
`__init__.py` (the import and `__all__`), and gets a line in
`check-sklearn.py`.  A module there may not have the name of an extension
in `setup.py` (`_lagops`, `_changepoint`, ..): Python would import the
library in its place.

## Branches: ja and master

Development happens on the `ja` branch, whose sources carry Japanese
comment lines (`;;[ja] ...`, any number of semicolons). `master` is
generated from it and never edited by hand: `tools/publish-master.sh`
takes the tree of `ja`, deletes those lines from every tracked file
other than Markdown and `vendor/`, runs the whole suite on that tree,
and only if it passes commits it on `master` with a `Ja-Commit:`
trailer naming the `ja` commit. The Japanese documents (`*.ja.md`) are
on both branches. Push both together (`git push origin ja master`),
and only when told to. A `;;[ja]` line is a whole line: never put one
after code on the same line, or the stripping would delete the code.

## Before committing

Every commit, without exception, is preceded by a full `./run-tests.sh`
run on the tree exactly as it will be committed: after the last edit,
before `git commit`, and again if anything changes in between. This
holds for documentation-only and comment-only commits too (a stale
`CASES=` line, a doc-unit example, or a Scribble snippet is text, and
the suite reads text); "the files I touched are not read by the tests"
is not a reason to skip it. Expect PASS=555 FAIL=0 (470 on CI, without a CUDA
device, `cblas.h` and numpy: the `*-cublas` / `*-blas` rounds, their
binding checks and the loader checks are skipped).
A run that has not finished is not a passed run: wait for the
`---- PASS=.. FAIL=..` line. Do not push without being told to.
Comments and identifiers
in committed code are ASCII; `CHANGES.ja.md` is the one exception (it is
the Japanese changelog, and substantive changes get a numbered section
there). New subset features get a case under `probe/` and a line in
`run-tests.sh`'s `CASES=`; a kernel gets a `kernel` line there, which
names its rounds. `scm2cpp-match.scm` carries `module+ test`
submodules (`raco test scm2cpp-match.scm`, the suite's `match-unit`)
for the examples.  The number of a type that is left open
(`Unknown_type1Type`) is counted in each top-level form, and that of a
name that a macro, a `case` or a rewriting makes (`k1`, `arg1`) in each
function (`name-the-made`, `scope.scm`); that of a closure's
struct (`lambda734`) is not, so a check leaves it out.
`scribblings/scm2cpp.scrbl` is the manual of the provided interface
(`read-source-forms`, `scm2cpp-match-list`, ...); its `eval:check`
examples run when it is built (`raco scribble --dest DIR
scribblings/scm2cpp.scrbl`, the suite's `doc-unit`), so a change to
a provided function's behaviour is checked there, and a new provided
function gets a `@defproc` with a checked example. No root
`info.rkt`: it would make the whole tree a collection for `raco
setup`.

## Architecture

`FILES.md` is the inventory: every file's role and the `require`
graph, by stage, with a section on where a change goes.  What follows
is the pipeline, in order (all inside `scm2cpp-file.scm` ->
`scm2cpp-match.scm`):

0. **Include splice** (`scm-include.rkt`) -- a top-level
   `(include "file.scm")` is replaced by that file's text, relative to
   the including file, before anything reads the program. Every reader
   of a source program (the translator, the relational gate's
   `source-forms`, `test-oracle.rkt`, the proposers, the tests) goes
   through `read-source-forms`/`read-source-string`; a new reader must
   too, and a script that copies a kernel elsewhere must copy what it
   includes. A file is spliced once per program: a second include of
   it, direct or through another included file, contributes nothing
   (`lasso-auto.scm` includes `lasso-kernel.scm` and `lasso-cov.scm`,
   which both include `soft-threshold.scm`).
1. **Macro expansion** (`macro-expand.scm`) -- the program's own macros
   (`define-macro`, `defmacro`, `define-syntax`, `define-syntax-rule`)
   and those of the array-and-fold layer (`array-macros.scm`) are opened,
   inside `resolve-scopes` (`scope.scm`), which knows where a name is a
   variable's instead.  A symbol that a macro makes, by `gensym` or as a
   name in the template of a `define-syntax`, is a variable of its own,
   spelled `k1`, `k2`, .. as counted in each function: the C++ of a
   function does not depend on what stands around it.  What a macro wants
   evaluated once it gives a name; one that makes no difference goes again
   (`without-idle-names`), and the loop reads as if written by hand.  `case` and
   quasiquote are opened with them, into `cond` and `list`, so no later pass
   needs a clause for either.  The oracle shares
   the layer's definitions and nothing else of this: Racket expands there.
2. **What C++ would read differently** (`same-in-cxx`, `rewrite-cxx.scm`)
   -- source-to-source passes on the expanded program, each leaving it
   alone unless it has the form in question: a function of the
   program's under a builtin's name (`max` goes by `max_scm` from there
   on, so no later stage has to ask whose it is), an exact fraction (a
   division of ints in C++), a comparison of more than two
   (`comparisons-by-twos`), a second name for a top-level vector, a
   definition that stands after a statement of the top level (C++ gives
   the globals their values before `main` runs), constant arithmetic beyond
   32 bits, a list spelled by `cons` (`list-elements`), a table made in the
   middle of an expression (`tables-by-name`), a name that is defined to be
   a lambda (`functions-by-define`), a lambda called where it
   stands (`lambdas-on-the-spot`: a `let`), a function that hands back
   its own argument or a top-level vector (a copy in C++: the call is
   rewritten to name the vector, by a name given before the call where
   that may put another one in its place; a function that gives one of
   several is left to `held-vectors.scm`, below), a `hash-ref` whose default
   is a vector that has a name (`entries-or-vectors`: a choice between the
   entry and that vector), a copy of a vector made for it, or of
   a choice (`copies-where-made`: that vector, or a choice between copies), a
   second name for a vector given by
   a `define` or
   in the middle of an expression (`names-by-let`: a `let` around what
   uses it, the statements of its value before that; where a loop, or a `let`
   in an arm of a test, chooses the vector, its number comes first and the
   name stands for the vector of that number, `by-number`; an array that is
   chosen has a name before one of its rows is taken, or, where the row is
   stored or given back, the row is chosen, `rows-of-choices`), a vector, row or
   list that a function called replaces while a name still stands for the
   old one, or while `map`, `for-each` or a loop goes through it
   (`keep-replaced-vectors`: the name gets a copy, or, where the
   vector is written as well, or goes on where the name ends, as a value,
   in a closure or by a `set!`, the mark `(scm2cpp-kept V)`, which
   `closure-boxes.scm` makes a box), a vector parameter that is assigned
   (`assigned-parameters`: it gets a variable), `(or A B)` for its value,
   argument order (`order-arguments`: C++ has none, so a value that a later
   argument may change gets a name first; a `let` inside an expression and
   the rounds of a named let are calls too), names
   C++ would spell alike, a local in a lambda spelled like a top-level
   variable, a global defined after its reader.  They run
   between `resolve-scopes` and `unresolve-scopes` (`scope.scm`), where
   every local binding has a symbol of its own: key a table there by
   the symbol, never by `(function . name)`, and make new names with
   `gensym` or `scope-respell`, one that only an analysis uses with
   `scope-mark`: the numbers of `gensym` are in the C++.  Which functions
   `(g x)` may call, `g` being no function's name, is
   `functions-coming-to`'s to answer.
2b. **Pre-pass** (`rewrite-named-let` in `rewrite-forms.scm`, with
   `operator-values` (a builtin that is handed on, `(map car l)`: a lambda
   that calls it), `index-repointed-rows`,
   `assign-convert` (a variable that a closure has and something assigns: a
   cell; a loop's variable gets a new one each round), the two passes of
   `closure-boxes.scm` (below) and
   `one-function-per-vector-shape`, which copies a function called with
   vectors of several element types, one copy per type; the copies are
   written as one C++ template at the very end, on the finished text,
   by `merge-shape-copies` in `shape-templates.scm`, under `-M` too,
   where each C entry calls the template) -- rewrites
   forms so later stages never see them: a named let that calls itself in
   one place, the last thing of a round, becomes a `do` (one that does so at
   several ends is a loop in the emitter, step 5), a loop of one end whose
   variables are an index and numbers becomes a `do` over the index alone with
   the others assigned in its body (`counted-loops.scm`), which is what the
   directives, the kernels and the range folds read, `letrec` of one lambda becomes a named let and one of
   several the definitions of a body, `(delay E)`
   becomes `(make-promise (lambda () E))`, `let*` becomes nested `let`s.
   When a shape misbehaves in inference or emission, first check whether
   it should be normalised away here instead.
3. **Derivation** (`--derive`, `rewrite-derive.scm` over
   `rewrite-raise.scm` / `rewrite-incremental.scm` / `rewrite-driver.scm`)
   runs before step 1, on the source with only the program's own macros
   opened (`expand-own-macros`: one of them may hide a write), because that
   is where a function's `with-arrays` shape declaration still stands. The
   rules know one way to write a loop, `(do ((i 0 (+ i 1))) ((= i n)) ..)`
   with a `set!` for what it adds up, and one name for an array, so the
   program is put into that spelling first (`one-spelling.scm`;
   `probe/derive-spellings.scm` has one descent in twelve spellings):
   named lets, folds, loops from 1, downwards or over several variables
   (one over the rows of a declared matrix even where its rounds depend on
   each other: the rounds keep their order, the rows get numbers that are
   computed, which R11 of `rewrite-raise.scm` names), names for elements
   and for places; and, in a second attempt at a
   function in which no sweep was differenced, the calls of functions that
   are given one of its arrays are opened (`calls` in the log). One more
   way to write a loop is a case for `one-spelling.scm`, not for a rule. A
   function that nothing fired for goes on as it was written. Then loops are
   raised to the array algebra, the scratch vector (the target of an
   `array-dec!`/`row-dec!`, or the increments, by a scaled row) is found, its update is
   differenced into a memo over a hoisted Gram matrix, and the result
   goes back under the same `with-arrays` for the ordinary expansion.
   Restoration of the scratch follows the parameter-liveness pass. The
   derived body is guarded, not unconditional: it runs under
   `(if (< p n) ..)`, p and n being the declared dims of the matrix
   whose rows update the scratch, with the original sweep in the else
   branch -- scikit-learn's `precompute='auto'` rule, derived
   (`guard` in the log; `probe/derive-lasso-wide.scm` is the p > n
   case).  Where the loops tell how many rounds there are at most, the
   guard asks for enough to earn the tables back, `(< p (* 2 iters))` for
   products by loops, 10 times as many columns with the functions of
   `scm2cpp-loops.hpp`, 50 with BLAS (`rounds-tests`, from the cost
   polynomials of the two bodies).  The arrays of a probe are small, and one
   more condition may send all its calls to the sweep as written, whose
   answers are right: `test-sides.rkt` asks that some call of each probe
   takes the derived side of every guard.  A function may have several sweeps (`probe/derive-sweeps.scm`):
   `incrementalize` takes one loop with all its updates of the scratch,
   along as many matrices as there are (`design`), and the driver adds the
   loops behind it along the same ones; a number that is taken off every
   element, an intercept's step, or a multiple of one fixed vector is a
   design with a single direction (`probe/derive-steps.scm`), whose kernels
   are vectors: with the vector of ones, `%1`, which is no array, the sums of the
   rows; a direction may be a product, a row times the weights of its elements
   (`probe/derive-weights.scm`); where all of the scratch is multiplied by a number, in a step or
   between two sweeps, whatever is linear in it is, too (`probe/derive-scaled.scm`), and with it what rounding has
   made wrong in the tables, so these are made anew from the scratch when such an error may have become 1024 times as
   large beside what is right, by the factors or because a sum of squares gets small (`growth-limit`; the statements stand
   in `(%anew V ..)` until `tidy`, which tells the driver and the cost what they are; `probe/derive-digits.scm`); and what an expression is the product of is
   `array-terms.scm`'s to say: a rule never asks for one order or grouping of the
   factors; `derived-in` derives each
   `with-arrays` by itself, in an arm or a loop, too, and `derive-region`
   cuts where two sweeps are to be faster under different tests.  The
   log has the rules of every part in a row.  What a step asks for and a
   table has already, the squared norm of a row, is read from there
   (`read-entries`, `entry` in the log), and a table that the caller sees,
   the norms of the columns, say, is filled from there (`filled-behind`,
   `merge`).  A sweep with a single round
   is not differenced (`outgrows?`).  The function's `with-arrays` may sit inside a `let` that
   allocates the scratch locally; a scratch formed by whole-array
   assignments -- `(array-set! r x)` `(array-dec! r (matmul w (transpose
   ht)))` -- whose memo is the derivation's contraction over it has the
   fill distributed through the memo (`distribute` in the log:
   c = x ht - w g, g the Gram already built), and the local allocation
   then moves to the original branch (`probe/derive-nmf-half.scm`). The scratch may be decremented or incremented (`array-inc!`
   / `row-inc!`, `probe/derive-lasso-inc.scm`), or both in turn;
   it may be a vector, a matrix updated by rows or columns, or
   a tensor updated by fibers (`probe/derive-mt3.scm`: the fold writes
   its products under a nested `with-arrays` that redeclares the
   rank-3 names as the matrices their other axes flatten to). The
   kernels in `examples/kernel-only/` (lasso, enet, mt) derive this way;
   `probe/derive-*.scm` are the suite's cases, translated plainly,
   with `--derive`, with `--derive --blas` and (where a device is)
   `--derive --cublas` against the same oracle.
   Before the differencing, `rewrite-invariant.scm` hoists products of
   loop-invariant arrays: in a loop, `(matmul (transpose A) B)` whose
   operands are arrays the loop never assigns, binds or passes to a
   program function -- or gathers `a[i*k+c] = x[i*p + E(c)]` of such an
   x, declared `(n p)` by some `with-arrays` of the function -- becomes
   a lookup in X'Z, allocated before the loop and formed (as a matmul,
   under a flag) on first use; a gather fill nothing else reads goes
   (`invariant` in the log, `probe/derive-invariant.scm`; ard.scm's
   HOIST 0 derives to its hand-written HOIST 1). Gathers may be of any
   rank (each axis of x a loop variable or an expression of one) and the
   product any `contract`; summed labels must sit on full axes. Then
   `memo-invariant-calls`: a pure call with a loop in it, on invariant
   or filled arrays, becomes `(memo-call M (f ..) KEY ..)` keyed by
   what varies (`(memo-range idx k)` for an index set), the fill moved
   into a helper when nothing else reads it (`memo`; C++
   `scm2cpp::memo_get` in `scm2cpp.hpp`; `probe/memo-call.scm` by
   hand). It works within one function: a product formed in a callee
   of the loop is not seen.
   A rule goes by names, so before any of them `text-tells-all?` asks
   whether the text of the `with-arrays` says all that happens to its
   variables: one that is changed by another name of its vector, in a
   closure or in a function called there (`out-of-sight.scm`, over
   `vector-flow.scm`'s tables of the program as it is without a
   derivation), a name that means two variables or an array declared twice
   with two shapes, and the function stays as it is.  A `with-arrays` further
   in goes to where its array is bound (`declared-where-bound`), so whoever
   sees an array sees its shape; one that a call may not come to, in an arm
   of a test or in a loop, promises nothing outside of that, and is derived
   there by itself -- or with the loop, if each loop around it has a round
   (`promised`, a test that is asked before all others; `first-round` says
   which test, of a `do` that ends by any condition from the first values of
   its variables).  A rule may rely on what `with-arrays` promises, that an array
   has that many elements and that an index written for an axis stays within
   it, and on nothing else: a loop may go over a part of an axis or
   have no round at all, a slice may be empty, and a number that is no
   extent may be 0 or less.  So what is computed before the loops needs
   `tests-for-early`, a table of lags those that `lag-lower` gives with it and the
   size of any table `size-tests`; their tests stand in front of the derived body
   beside the guard.  What is evaluated once, where it was evaluated in each round, may do
   nothing but give a value (`only-a-value?`).  A fill says what an array holds only if it goes over the
   whole of it, and what it is made of must stay the same as long as
   somebody goes by that (`written-in?`).  A new rule asks all this, and
   `tools/random-programs.rkt --kind kernels --mode derive` looks for the one
   that does not.
   The loop nests the differencing hoists are folded to contractions
   (`fold-matmul` in `rewrite-products.scm`, one rule: a nest of
   `range-for`s around a dot product of two views, or around a fiber
   update by a scaled view, becomes `(contract (k ..) (i ..) (a la ..)
   (b lb ..))` -- numpy's einsum, every index named on the axis it
   runs over, with one more operand for each vector of weights; `(row a j ..)` puts the summed index last, `(col a j ..)`
   first). The Gram, the memo build and the restore of every kernel,
   at any rank and with the operands cut either way, are the same
   rule.  A contraction has places for arrays only.  So a number that all terms
   of a sum have goes behind it, but not in an array of the program's own under
   `--derive` alone, whose elements are those of the loops to the last digit
   (`digits?`); and an operand that is made of a row, a row without its mean
   say, is written down in a matrix first (`operand-table`, `operand` in the
   log; `probe/derive-operands.scm`): in front of the loops as long as nothing
   there changes what it is made of (`still-good?`), not under `--cost memory`,
   and only where a product loops over more than the operand itself. `array-macros.scm` expands a contraction to its nest (the
   Gram to the upper triangle plus mirror); `matmul` is its two-index
   sugar for hand-written kernels. `--blas` / `--cublas`
   (`rewrite-blas.scm`, run when `SCM2CPP_BLAS` is set on the source with
   its own macros opened and the array layer's not yet) lower a contraction
   whose summed labels sit at the front or the back of each operand to one
   of five ops that `bindings/cblas-binding.scm` / `bindings/cublas-binding.scm`
   declare through the ordinary custom-binding mechanism --
   `blas-gemm!` (two transposition flags, alpha, beta), `blas-gemv!`,
   `blas-syrk!`, `blas-gemm-batched!` for labels that both
   operands and the target carry in front unsummed (a loop of dgemm,
   `cublasDgemmStridedBatched` on the device; the C++ is
   `scm2cpp-blas.hpp` / `scm2cpp-cublas.hpp`), and `blas-gemm-weighted!`
   for a vector over the summed label beside two matrices (the weights go
   into a copy of one of them; where both are one matrix and no weight is
   negative, their square roots do, and the product is a dsyrk) -- so nothing in the
   emitter matches a loop for BLAS, and no product shape needs code
   of its own: the flags come from where the summed labels sit. Under
   `--derive` alone the same pass runs with `bindings/loops-binding.scm`
   (`blas-mode` is `loops`): the ops are functions of `scm2cpp-loops.hpp`,
   no library, whose every sum is added up in the order of the nest, so the
   digits are the nest's, and only a product that the nest multiplies and
   adds up as they do becomes one (`as-the-nest?`, `term-by-term?`); any
   other stays loops.  Keep both true in a change there: the probe
   `derive-products.scm` compares with loops by hand to the last digit.
   `-S` writes the products as forms, with the guard that loops need
   (`products-as-loops?`).  The models and the tests of the ops are
   `bindings/product-models.scm` and `product-tests.scm`, which every
   binding of them includes. Under
   cuBLAS a matrix the scope only reads is uploaded once at scope
   entry, one it writes (and every materialised operand) is copied at
   the call. Summed labels in the middle of an operand are left as
   the loop nest. A call of a Scheme function the loaded binding has
   an op for becomes that op (`lower-library-calls`, a table in
   `rewrite-blas.scm`; the function has to be the library's, by the names
   of its parameters): `(sym-eigen a v ev e m)` is
   `(lapack-syevd! a v ev m)`, LAPACKE's dsyevd, and `sym-svd.scm`'s
   `(sym-svd a u s vt m n)` is `lapack-gesdd!`, `sym-eigen-top` (the k
largest pairs) `lapack-syevr-top!` (dsyevr) and `sym-eigen-gen`
(A v = lam B v) `lapack-sygvd!` (dsygvd), and gram.scm's `spd-solve`
`lapack-posv!` (dposv) and `spd-solve-rcond` `lapack-posv-rcond!`
(dposv and dpocon's condition estimate), under `--blas`. Calls are lowered, not
definitions: a function the package calls through the C API runs the
Scheme body, so a LAPACK path for it is a Scheme wrapper around the
call (`gram-ridge-solve`); the
   Scheme definition stays, for the oracle and for `--cublas` and the
   plain build. The null-update guard
   (`(if (not (= bnew old)) ..)` around an update by a multiple of
   `bnew - old`) is not inserted by any pass: it is written in the
   source (`lasso-kernel.scm`) and carried through the derivation.
   Test data for derivation checks must be dyadic (integer entries,
   power-of-two norms) so both sides print identical digits; a
   binding-test's data must not be integral (its C++/Racket compare is
   textual, and `14.0` is not `14`).
   A term-pattern rule search (`rewrite-search.scm`, `-R`/`--rules`/
   `--apply-rule`) preceded the derivation and was removed in favour of
   it (CHANGES.ja.md section 78); do not reintroduce pattern rules for
   shapes the derivation should derive.
   `examples/kernel-only/lasso-auto.scm` is the other way to reach
   BLAS: a hand-written kernel that writes its products as `matmul`
   forms from the start (the Gram route for n > p over `cov-descend`,
   `lasso` otherwise, as scikit-learn's `precompute='auto'` chooses)
   and is translated with `--blas`/`--cublas` but not `--derive`
   (the derivation now emits the same branch, so it would only nest a
   redundant guard); `probe/auto-lasso.scm`
   is its case, plain, with `--blas` and with `--cublas`.
4. **Type inference** (`infer-type-from-org-expr` in
   `type-infer-match.scm`) -- alpha-converts (`alpha-conv.scm`), then
   Hindley-Milner (`type-infer-hm.scm`) by default, or the original
   relational inference (rkanren) with `SCM2CPP_RELATIONAL=1`. HM quirks
   that matter: a number's type is a lower bound -- a type variable that
   holds an integer knows the ones that must be as wide (`above`), so a real
   found later reaches all that takes its value -- and each place (a
   variable, a parameter, the elements of a vector) has a type variable of
   its own (`own`): values flow into it (`flow!`), and what they came from
   stays as narrow as it was; the emitter writes what is put in a place at
   the type of the place (`cresult`, `cexp-typed`); a comparison does not
   make an integer a real (`compared!`); a list is a tuple, each element with
   a type of its own, until it is gone through, made by `cons`, `append`,
   `map` or `make-list`, or stands where one of another length does
   (`one-type!`), and `reverse` gives one of either kind (`turned`); a
   vector is one and the same in every place that holds it, so its elements
   have one type there and where it came from (`put!`), while each place
   has a length of its own, none where it is given vectors of several
   (`own-name` for a variable, `elements` for the rows of an array and the
   vectors of a list) or a vector that has none itself in the end, when all
   the calls are read (`close-arguments!`); the empty list, which has a name
   each time by then (`'(none12)`, `empty-lists-by-name`), is a list of what
   the lists have that stand where it does, or the end of a stream
   (`empty-list`); a parameter is a view of what it is handed, the
   elements the same and the length its own (`argument!`), so what a
   function gets elsewhere says nothing of its caller's vector; a
   statement-position `if` does not unify its branches,
   so the return type of a loop whose value is unused stays open (the
   emitter closes those to `void`); element types still open after
   inference default to `double`; an index (of `vector-ref`,
   `vector-set!`, `list-ref`, the length of `make-vector` / `make-list`) is
   unified with `Int`; where inference still finds one floating, it runs
   once more with the variables that index is made of as integers, and
   then that is an error, not a silent truncation; a parameter of a lambda or
   an inner function that nothing says the type of, since nobody calls it, takes
   integers (`settle-taken!`: it cannot be a template), unless the function
   around it is a template that takes that type itself; other unresolved variables
   render as `Unknown_type1Type`, `Unknown_type2Type`, .. and become
   template parameters.
5. **Emission** (`scm2cpp-match-port` in `scm2cpp-match.scm`, one large
   scope) -- per top-level form.  Under `--cuda` (SCM2CPP_PARALLEL=cuda)
   a loop that `loop-independent?` (`loop-dependence.scm`) accepts and whose body is scalars
   and array elements (`cuda-kernel-ok?`) becomes a `__global__`
   kernel defined before its function (`cuda-kernel-code`, launched
   above `cu::min_trip()`, the host loop below), and in every function
   that reaches a device statement (`cuda-active-fns`) each other
   statement is bracketed by `cu::need_host` / `cu::wrote_host`
   (`cuda-wrap`; of a statement with device statements inside, what it
   evaluates itself, `cuda-head`; after a device call in the middle of
   an expression, `cuda-then`; at the end of a loop's body,
   `cuda-loop-end`; around a top-level variable, `cuda-definition`);
   the runtime is `scm2cpp-cuda.hpp`, a registry of
   device mirrors keyed by data pointer (spans carry their length for
   it), so **whatever makes an array must `cu::fresh` it**: a dead
   array's mirror may be at the same address (`cuda-declared`,
   `cu::argument` for one made in an argument list, `make_box` for one
   made in a box, a node of a list for one put into that), and one put into a
   row, a table or a variable is
   marked where it is put (`cuda-put?`), by functions that stay on the host,
   too.  The brackets go by C++ names: a top-level array that
   a called function uses is `::g` where a local variable has its name,
   what a statement writes through a variable is marked before the
   variable is given another box (`cuda-gives-box?`), and what a bracket
   names counts as code after the statement (`with-code-after`): a `let`
   in it that spells a variable so gets a block.
   `SCM2CPP_CUDA_DEBUG=1` synchronises and reports every launch
   and transfer; `SCM2CPP_CUDA_MIN=1` puts every loop on the device,
   which is how a program is tried against Racket. Functions go through `cdeffun`.
   A lambda is an object of a struct of its own (`clambda`), which stands before
   the function.  So is a function that a `let` or a `define` in a body names and
   that nothing assigns, `struct g_fn {..} g(k);`, declared where it stands: a
   struct within the function holds it by that type (`function-objects`), a
   lambda's as a `std::function`.  What takes any function is a `std::function`;
   C++ makes one of such an object where the type of the place is written, and
   where C++ goes by the expression, in an arm of `?:` or for a template, the
   text does (`cfunction`).  A named
   let that asks for its next round only at the end of one (`next-rounds` in
   `rewrite-cxx.scm`) is a loop (`cloop`): its variables are declared before a
   `while`, the one that counts in the head of a `for` (`index-in-head`), and
   where it goes on they get their next values, in an order, or
   through a temporary, in which each reads what it should (`round-steps`);
   where it ends there is a `return`, a `break`, or nothing, where its one end
   is the test of the loop.  (`going-on` writes the test; the passes read one
   through `ends-at`, `write-analysis.scm`: a round goes on `(< i x)`, so the end is
   `(not (< i x))`, which is not `(>= i x)` for a NaN.)  A loop at the
   end of a round may go on with the one around it, by a `break`.  Any other
   named let is a functor struct that calls itself, and so is one that
   `loop-to-be?` gives up: a table changes from round to round, or two variables
   would have one vector.
   What a value needs before it -- the variables of a `let`, the statements of a
   `begin`, a loop with one end -- goes in front of the statement that the value is
   for: each of the three writers of statements (`cstat-semi`, `cstat-ret`,
   `cstat-round`) asks `unnested` first, which makes one such step
   (`let-floating.scm`) and is asked again about what comes of it.  It relies on
   `order-arguments` (`rewrite-cxx.scm`): by then arguments may be evaluated in any
   order.  A `do` whose steps need something before them, or each other's old
   values, is written as a named let (`do-in-rounds`).  What may not be asked for,
   an arm of an `if` inside an expression, a later term of an `and`, stays where it
   is, as does a loop with several ends: a lambda expression called on the spot
   (`cclosure`).  So a new form that holds expressions needs an entry in
   `evaluated-operators`, or its lets stay inside.
   A variable's C++ name comes from `cname` alone.  A `let` is
   written without a block of its own, unless its names, in the block
   (`fn-declared`) or after the `let` (`code-after`), are other variables'
   too; a variable of a `let` or a loop that is spelled like one that the
   first values of its group read is written `x_2` (`names-off-inits!`:
   in C++ the name means the new variable from its own first value on),
   as is a `define` in a body spelled like a parameter; and a top-level
   variable that functions before its definition use is declared `extern`
   above them.  `clambda` looks the loop's type up in the front-end's
   table rather than re-deriving it relationally (the relational
   deriver does not return on deeply nested bodies). Output is indented
   by `astyle` if present.

Cross-cutting analyses.  What the text of the program answers without
types is in `write-analysis.scm`, `vector-flow.scm`,
`loop-dependence.scm` and `held-vectors.scm` (each with a
`module+ test`); what needs the types is
inside `scm2cpp-match.scm`:

- **Mutation summaries** (`compute-mutation-summaries!`,
  `mutation-summary`, `stmt-writes?`, in `write-analysis.scm`): per
  function, which parameter
  indices it writes, as a fixpoint over calls; what is written through an
  array, a list or a table counts as written to the vectors whose boxes
  were put into it, too (`boxes-named`). This drives everything
  const: container parameters a function never writes are emitted
  `const T&`; functor captures the body never writes are `const T&`
  members; a captured `std::function` is held by value, its
  per-parameter constness reconstructed from the summary --
  get this wrong and real functions stop converting to that type.
- **The dependence test** (`loop-independent?`, in
  `loop-dependence.scm`): the one answer behind `-P omp`, `gpu`, `acc` and
  `--cuda` to whether a loop may run in parallel, and with which
  reductions.  It must never accept what it does not understand; a new
  shape gets a check in its `module+ test`, accepted and nearly so.
  Which names may be one vector is a question about the whole program
  (`(define (one!) (set! a b))` makes it so for every loop) and
  `vector-flow.scm`'s to answer (`one-vector`); so is which functions do
  what no table tells, print or call what they are given
  (`fn-acts-unseen`).
- **Containers cross by reference** (`container-type?`): vectors, lists
  and binding-declared types pass by `&` so callee writes reach the
  caller. Streams and integral images are deliberately not in this set
  (temporaries must still bind).
- **Rows bound by a let are the array's rows** (`row-alias-root` in
  `write-analysis.scm`, `clet-binding`): `(let ((row (vector-ref m i))) ..)` is `const T &` or
  `T &` to `m[i]`, and a write through the row counts as a write of `m`
  (mutation summaries, `stmt-writes?`, the parallel-loop test). A row
  re-pointed by `set!` only to rows of the same place, or captured, is
  first rewritten to its index (`index-repointed-rows` in
  `rewrite-forms.scm`, before `assign-convert`), unless that array may get
  another row meanwhile, under this name or any other; one that cannot be a
  reference otherwise -- the name or the array is given another vector,
  the row replaced in scope -- is a copy where nothing can tell, else in a
  box (below).
- **A second name for a vector is no copy** (`name-of-vector`,
  `loop-views`; which names may be one vector is `alias-roots`, in
  `write-analysis.scm`): `(let ((d a)) ..)`, `(let ((d (if c a b))) ..)`,
  a loop's variable that is `a`, then `b`, or the row that a round had a name
  for.  A let's name is a reference,
  or a view (`span`, `cspan`) where the vector came as one; a loop's
  variable that is given vectors from outside the loop is a view
  (`scm2cpp::ref` for an array of constant length); a vector the
  expression makes stands beside the name (`d_made`), and `cowned` makes
  a copy of a view where the vector itself is wanted (returned, stored,
  `vector-copy`).  A write through a name counts as one to every vector
  it may be; the tables are per function, so a question about one
  function names it (`(stmt-writes? e v fn)`), and what stands outside
  every function is `main`'s.  A name that cannot stay with its vector,
  because one of the two is given another, is a copy where neither is
  written afterwards, else both have a box (below).  What a function
  called does to a vector while
  a name stands for it is asked before any of that, by
  `keep-replaced-vectors` in `rewrite-cxx.scm`, on places: `(m 1)` is
  `m`'s row 1, `(m 1 j)` an element of it, and the effect of a function is
  the places it puts something at, those whose vector it puts elsewhere,
  `(m * 1)`, those whose vector it gives on, `(m + 1)`, and those that a
  closure reads that it gives on, `(m & 1)`: that one may be called at any
  time.  Whether two places may have one vector is said by their kin, a
  union over the whole program, not by following every name.
- **A vector that something other than a name holds**
  (`held-vectors.scm`): a table, a list, a promise, a function's value and
  an array of vectors hold the vector itself in Scheme, a copy in C++.
  Where the vector is written, the holder has `scm2cpp::box` handles in it,
  and so has every name that gives it one or takes one from it.  A table, a
  list, a promise and a closure's value get boxes as soon as what comes
  out of them is written; an array, a variable that `set!` gives another
  vector, a loop's variable and a function that gives one of its arguments
  only where a copy would give other results (to be compared by `eq?` with
  a vector that may be the same one counts as well), and so does a variable
  of the top level, a C++ variable of its own -- `(make-vector n row)`, a
  row in two arrays, a row that a name stands for when another takes its
  place -- so that a matrix stays an array of arrays.  A copy is the vector
  itself where no name is used for the original again before that is given
  another one (`done-with?`): two that change places need no box.  An array that no
  name stands for, made where it is used or given by a call, has a symbol
  of its own in the analysis (`made-arrays`); one that has a vector twice
  (`repeated?`), or gets the rows of an array that has (`twice?`), is a
  holder where the vector is written at one place and read at the other.  The question is
  about the program as a whole (which expressions may give one vector, a
  union over calls, holders and variables), and is asked again with more
  holders until no copy is left that matters; so is a function given by its
  name to `map` or `for-each` where boxes are handed on, written as a lambda
  that calls it.  What a function takes out of one holder and puts into
  another is asked about after each call of it as well (`put!`): its caller may
  write the vector then.  `held-vectors` answers per
  binding and per expression (`held-variable?`, `held-gives?`,
  `held-fetch?`, `held-put?`); `closure-boxes.scm` writes the boxes.  A
  function that is itself a value takes and gives none, nor does one that
  the program itself does not call (with `-M` Python calls it): there a
  copy is left, with a warning where one of the two is written, and a write
  through what a call gave back, or after `(set! v w)`, that would be lost
  stops the translation.  A function that takes a box gets no C entry
  under `-M`.
- **A closure that outlives its scope** (`closure-boxes.scm`): a closure
  holds vectors, lists and hash tables by reference, and one that is
  returned, or stored where it stays, would read what is gone.
  `long-lived` finds those, a fixpoint over the program: what the closures
  in a function's result, and in what it puts into variables from outside,
  read, in the words of a call.  `long-lived-vectors` puts that in a box
  beside the name, `(let ((a-box (scm2cpp-box V))) (let ((a (scm2cpp-unbox
  a-box))) ..))`: `a` is a C++ reference, so the loops and calls know no
  box, and the closure holds `a-box`.  Before it `long-lived-closures`
  replaces a call that hands such a vector to a function whose closure
  reads it by the function's body, and makes lambdas of the local functions
  that live on, but functions of the top level (`OUTER-name`, given what
  they read; no C entry under `-M`) of those that make the closures which
  call them, as a stream's loop does, and of those that call one another.
  A function that may put another into the place it is called from is held
  while it runs (`scm2cpp-keep`).  A function whose value is such a vector
  gives the box (`gives`), so that the caller's writes and the closure's are
  one vector's; a vector that is just the function's value, a table of
  closures that read the table, needs none as long as the variable it goes
  to stays (`moved`).  Where a test or a loop chooses between vectors, all of
  them have boxes.  What is in a box goes by the box's name in the analyses
  (`vref-root`, `value-names`).
- **Integral images** (`integral-image.scm`, `integ-*`): `-I` recognises box-sum-from-origin
  nests of any rank (the rank is discovered by peeling loops, not
  declared) and rewrites them to summed-area-table build+query.
  Recognition is strict shape-matching; anything else is silently left
  as a plain loop, so wrong hints cannot break a program.
- **A value kept for later is good while nothing changes what it was made
  of.**  The table of `-I`, and the one that `rewrite-rangefold.scm` forms
  before a loop for the sums in it (by default, no option), ask
  `may-change?` (`vector-flow.scm`) of the code between: may it change the
  array, by any of its names, in a function it calls or by a value it
  calls, as a row of an array or an entry of a table, or give the name
  another array?  A new rewrite that keeps something asks it too;
  `stmt-writes?` alone knows the names in one function.
- **.. and it has the digits that it was made with.**  A sum that is read
  as the difference of two from a table has none of its own behind a NaN,
  an infinity or a number that is far larger: `rewrite-rangefold.scm` has
  the additions that form its table say what they lose (`least`), and a box
  whose sum is not well above that is added up by its loops, unless the
  array is named in `-I`.  The tables of lags (`rewrite-lagsum.scm`, under
  `--derive`) subtract nothing: their running sums start anew inside the
  windows.  Where a value is made of several of those sums, or of running
  sums of them, the table says how large the numbers were that it came
  from, and if one is small beside that the whole fill runs again as it was
  written (`%again!`, `made-again` in `rewrite-driver.scm`).  A new rewrite
  that subtracts asks that, too.
- **Custom bindings** (`custom-binding.scm`, `--binding`): user-declared
  C++ template types and operations, verified two ways (declared model
  against the rule in Racket; model against the real C++ by
  `binding-check.rkt`).

The runtime is a single header, `scm2cpp.hpp`: streams
(`stream_cell<T>`), memoising promises (`promise<F,T>`/`make_promise` --
promises of vectors work, and the copies of a promise, in a closure or in
the copy of a vector, have one state: the body runs once), lists of one
type of element (`list<T>`: `cons`, `cdr` and a copy share the nodes, which
nothing may write),
`integral_image<T,N>`, `make_array` for `(vector ...)` literals. Non-template functions emitted into the header
get `inline` (ODR plus real performance: a non-inlined per-element
helper cost 3x).

Authoring tools that are NOT part of translation (translation stays
deterministic; these propose, verify, and hand back source):
`memo-propose.rkt` (memoisation proposals gated on output equality AND a
growth-rate timing test), `repeat-scan.rkt` (enumerates repeated pure
subexpressions), `block-equiv.scm` (decides whether two blocks compute
the same value: pure block = function of its free variables, loop
indices included). `--llm-hints CMD` is the only model hook in the
translator itself, is off unless given, and only ever supplies `-I`
array names.

Two tools look for what nobody thought of.  `racket
tools/random-programs.rkt 1-100` makes a hundred small programs of each
of thirteen kinds, half of them with a few letters for the names of their
local variables, translates, compiles and runs them, and compares them
with Racket (`--mode omp`: every loop parallel; `--mode gpu`, `acc` or
`thrust`: with the directives of that back end, built for the host;
`--mode cuda`: every loop on the device; `--kind kernels --mode derive`,
or `blas`: the kernels of `tools/random-kernels.rkt`, derived;
`--print --kind arrays 7`: one program, to look at);
`racket tools/random-loops.rkt 1-9000` gives the dependence test random
loops -- over vectors, over the rows of a flat matrix, over vectors of
rows, and in whole programs whose vectors go by several names -- and runs
each one it accepts in several orders.  The suite runs a
few seeds of each, to keep the tools working.  Run them on many after a
change to the translator, and make a case of what they find; after one of
`scm2cpp.hpp` with `--mode cuda` as well, since only that shows what a
kernel does with it.

## The subset, when writing Scheme meant for translation

- No union types: "a vector or `#f`" does not translate, and "a number or
  `#f`" gets a warning (`meet!` in `type-infer-hm.scm`). Use a
  preallocated buffer plus a 0/1 flag.
- Several values are returned as a list, `(list vec num)`, taken apart by
  `car`, `cadr`, .. or `(list-ref l 1)`. A pair whose second part is no
  list, `(cons vec num)`, does not translate, unless that is a promise or a
  function: a stream. A function that Python calls (`-M`) still takes an
  out-parameter.
- `'()` is a list of what the lists have that stand where it does, or the
  end of a stream; beside a number or a vector it does not translate.
- Loops are `do` or named `let`; a loop's non-recursive tail is `#f` by
  convention.
- Arrays are flat with explicit index arithmetic (`(+ (* i n) j)`).
- Multiplying by `(* 1.0 n)` rather than `n` is the idiom for forcing a
  parameter to a floating type when nothing else constrains it. It
  makes n itself double, so where n is also a size or an index write
  `(exact->inexact n)` instead (`docs/failed-approaches.md` lists this
  and the other approaches that were tried and dropped; read it before
  retrying one).
- A name that spells a C++ keyword (`new`, `case`, `int` ..) is
  emitted with the suffix `_scm` (`schlep-symbol` in `schlep-name.scm`,
  `probe/cxx-keywords.scm`); the existing kernels still say `bnew`.
  So is a C library function's name (`rand`) and a namespace of
  `omp.h` (`omp`, `ompx`: GCC 16 declares them, and `scm2cpp.hpp`
  includes `omp.h` under OpenMP), also in the `-M` wrapper and loader:
  `omp.scm`'s `omp` is `omp_scm`, `lib.omp_scm` in the package.  Under
  `--cuda` and `--cublas` so is a type of CUDA's headers (`half`, `dim3`, `int2`).  A
  function or a variable of the top level is `gamma_scm`, `std_scm` under
  any name that the headers have at global scope (`c-global-names`); inside
  a function such a name is itself.  The loader has both, `gamma` and
  `gamma_scm`, `reverse` and `reverse_scm` (a function under a builtin's
  name), and `from_scm` for a word of Python's own (`python-names`).
  A function that std, Boost or `scm2cpp.hpp` has too (`insert`, `find`,
  `fill`: `library-function-names`) keeps its name and is called by
  `::insert(..)` where it is given more than numbers; C++ would look in the
  namespaces of its arguments as well.
- Column-major flat matrices indexed `j*n+i` suit kernels whose sweeps
  touch one column at a time (see `examples/kernel-only/`).
- A definition several programs share is written once and taken by
  `(include "file.scm")`, never copied (`soft-threshold.scm`).
- Memoisation over an integer index is a vector of promises
  (`probe/promise-table.scm`); over anything else it is a hash table
  (`make-hash`/`hash-ref`/`hash-set!`/`hash-has-key?`/`hash-count`,
  `probe/hash-memo.scm`, through the `define-memo` macro of
  `probe/define-memo.scm`, taken by include). `probe/fib.scm` is fib
  both ways side by side; no rewrite finds either (the tabulation
  rule went with the rule search).
- A NaN is what it is in Racket: `max` and `min` give one where either
  argument is one (`max2`, `min2` in `scm2cpp.hpp`), and `(eqv? x +nan.0)`
  asks for it.
- A number is `std::int64_t` or `double`, an exact fraction a double
  (`1/3` is `(1.0/3)`). `quotient`, `remainder`, `modulo`, `even?` and
  the like take a double for the integer it holds (`cexp-int` in the
  emitter casts an operand that is not known to be an integer).
