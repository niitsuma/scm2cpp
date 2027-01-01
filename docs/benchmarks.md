# The estimators against scikit-learn

*[Japanese](benchmarks.ja.md)* · [README](../README.md)

Each estimator family measured against scikit-learn: the algorithm, how it was written in the subset, the protocol, and the table the README's summary is drawn from.

## The SVM, measured against sklearn

Four SVM kernels live in `examples/kernel-only/`.
`svm-liblinear.scm` is liblinear's solver for the L1-loss linear SVM,
written out whole: dual coordinate descent with a random order in
every sweep, shrinking, and the projected-gradient stop test. It is
the code scikit-learn's `LinearSVC(loss="hinge", dual=True)` runs.
`svm-kernel.scm` is the same sweep with a fixed order and no
shrinking. `--derive` turns it into the kernel form (a memo
`c = X w` over the kernel matrix `X X'`) under `(if (< n p) ..)`.
`svm-dual.scm` is that kernel form written by hand for any kernel
matrix, so it also runs a nonlinear (RBF) SVM, and `svm-smo.scm` is
libsvm's SMO solver, the one `SVC` runs, written out whole.

Measured with `bench/svm-compare.py` on one core (i9-10900X, RTX 4090
for the cuBLAS row, sklearn 1.9.1, load average about 4.5 from other
jobs). The setting is C = 1 with no intercept, and every linear solver
stops at the same test (projected-gradient span <= 1e-4) or after
1,000 sweeps. The objective is the primal
`1/2 |w|^2 + C sum max(0, 1 - y w.x)`:

| n x p | `svm-liblinear.scm`, plain | `LinearSVC` | ratio | objective (ours / sklearn) | `svm-kernel.scm --derive --cublas` |
|---|---|---|---|---|---|
| 5,000 x 200 | 0.369 s | 0.774 s | 2.1x | 1541.06 / 1541.37 | 0.982 s (n > p: the sweep as written) |
| 100,000 x 200 | 25.9 s | 48.7 s | 1.9x | 34503.5 / 34506.9 | 29.6 s (likewise) |
| 300 x 2,000 | 0.011 s | 0.026 s | 2.4x | 0.08439 / 0.08430 | 0.003 s (kernel form) |
| 2,000 x 20,000 | 0.965 s | 1.998 s | 2.1x | 0.05411 / 0.05400 | 0.256 s (kernel form) |

- **The same algorithm runs about 2x faster than sklearn and reaches
  the same objective.** The gain is in the implementation, not the
  algorithm: liblinear walks every row through its sparse
  `feature_node` list even for dense data, while the translated loop
  is dense and vectorises at `-O3 -march=native`. The kernel is
  translated plainly; `--derive` leaves it alone, because the point a
  step works on is `index[s]`, a let-bound index rather than a loop
  coordinate.
- **Shrinking and random order are part of the algorithm.**
  `svm-kernel.scm` has neither. On tall data it needs as many sweeps,
  each over every point, and ends at a worse objective (1548.32 at
  5,000 x 200). Shrinking alone with a fixed order is worse still: the
  same points are shrunk sweep after sweep and the fit stalls.
- **On wide data the derived kernel form pays on the GPU.** At
  2,000 x 20,000 the cuBLAS build is 7.8x `LinearSVC`. The CPU BLAS
  build is not: 1.049 s against 0.721 s for the sweep as written. A fit
  of 12 sweeps cannot repay an n x n x p kernel matrix, and the guard
  looks only at the shape, not at the number of sweeps.

Nonlinear (RBF, gamma = 1/p, C = 1; accuracy on 2,000 fresh rows; a
K built in numpy is timed in on our side; load average 1.6-3.7). `svm-smo.scm` is libsvm's
solver for C-SVC, written out whole: WSS3 working-set selection,
shrinking with gradient reconstruction, and the bias. It solves SVC's
problem at SVC's tol of 1e-3, over the whole kernel matrix (libsvm
with a cache large enough for every row), so it is compared with
`SVC(kernel='precomputed')` on the same K. `svm-dual.scm` is the
kernel form of `svm-kernel.scm`: no intercept, no shrinking, tol 1e-4.

| n x p | `svm-smo.scm` | `SVC(kernel='precomputed')`, K included | `SVC(kernel='rbf')` | dual objective (ours / SVC) | iterations (ours / SVC) | `svm-dual.scm` |
|---|---|---|---|---|---|---|
| 2,000 x 50 | 0.070 s | 0.078 s | 0.145 s | -1071.2597 / -1071.2597 | 2,291 / 2,274 | 4.71 s |
| 5,000 x 50 | 0.490 s | 0.561 s | 0.957 s | -2622.9261 / -2622.9261 | 5,741 / 5,755 | 38.2 s |
| 10,000 x 50 | 2.08 s | 2.55 s | 4.05 s | -5044.1532 / -5044.1531 | 10,930 / 10,951 | 193.9 s |

**With libsvm's algorithm, the nonlinear SVM is faster than sklearn
too**: 1.1-1.2x `SVC(kernel='precomputed')` on the same K, and about
2x `SVC(kernel='rbf')`, which computes kernel rows on demand through
its cache. The iteration counts and the dual objectives agree, and
so do the test accuracies (0.669 / 0.725 / 0.748 for both). The cost is
memory: the whole n x n kernel matrix (800 MB at n = 10,000), which
`SVC(kernel='rbf')` never holds. `svm-dual.scm` shows what the
algorithm, not the translation, costs: without shrinking and with
every moved alpha updating all n entries of its memo, it is about
50-90x slower.

## L1 logistic regression, measured against sklearn

`examples/kernel-only/logistic-l1.scm` is liblinear's solver for
L1-regularized logistic regression, `solve_l1r_lr` (newGLMNET, Yuan,
Ho and Lin 2011), written out whole. Each Newton iteration builds a
quadratic model of the loss, minimises it plus the L1 term by
coordinate descent (random order, shrinking), and takes a step by
line search; coordinates the gradient holds at zero leave the outer
active set. It is the code `LogisticRegression(l1_ratio=1,
solver="liblinear", fit_intercept=False)` runs, translated plainly.

Measured with `bench/logistic-l1-compare.py`: one core, tol 1e-4, at
most 100 Newton iterations, best of three, sklearn 1.9.1, load
average about 2. Our time includes transposing X into columns, which
liblinear also does inside:

| n x p, C | `logistic-l1.scm` | `LogisticRegression` (liblinear) | ratio | objective (ours / sklearn) | nonzeros | Newton iterations |
|---|---|---|---|---|---|---|
| 1,000 x 50, 1 | 0.003 s | 0.005 s | 1.8x | 229.43158 / 229.43158 | 43 / 43 | 13 / 13 |
| 5,000 x 200, 0.1 | 0.080 s | 0.117 s | 1.5x | 64.465989 / 64.465993 | 74 / 74 | 18 / 16 |
| 20,000 x 500, 0.05 | 1.243 s | 2.361 s | 1.9x | 108.71711 / 108.71713 | 144 / 144 | 19 / 17 |
| 100,000 x 200, 0.05 | 9.508 s | 18.153 s | 1.9x | 324.5394 / 324.53954 | 124 / 124 | 19 / 19 |

It is the SVM's result again: the same algorithm runs about 2x faster
and lands on the same objective and the same support. The gain is the
dense loop, which vectorises, against liblinear's `feature_node`
lists. The iteration counts differ by one or two because the two
random orders are different streams. The loss is not quadratic, so
`--derive` has no Gram form to find here.
`scm2cpp_learn.CovLogistic` solves the same problem by a different
algorithm (a fixed X'X/4 majorizer over the lasso's descent); this
table is the like-for-like one.

The package carries these solvers: `scm2cpp_learn.LinearSVM`,
`KernelSVM` and `L1LogisticRegression` are `svm-liblinear.scm`,
`svm-smo.scm` and `logistic-l1.scm` translated into one library, and
`LinearSVR` and `KernelSVR` the epsilon-SVRs beside them
(`svr-liblinear.scm`, liblinear's; and libsvm's, through the same SMO
in `svm-smo.scm`, whose solver takes any linear term and maps 2n
variables onto the n kernel rows), with
scikit-learn's interface (`fit`, `predict`, `decision_function`); the
package README has their table, measured through the package.

## NMF, derived, measured against sklearn

`examples/kernel-only/nmf-cd.scm` writes scikit-learn's
`NMF(solver="cd")` iteration the plain way. Each half step forms the
residual R = X - W H and sweeps the coordinates of one factor,
moving R along a column of the other: no Gram matrix anywhere.
`--derive` finds R as the scratch, memoises R H' over the hoisted
H H', and then distributes the fill through the memo
(`R H' = X H' - W (H H')`, a rule added for this kernel), so R is never
formed. The result is the form scikit-learn's
`_update_coordinate_descent` builds by hand, `XHt - W HHt`, and
`--blas` / `--cublas` hand its products to (cu)BLAS
(`derive: nmf-half: raise differencing matmul distribute guard`).

Measured with `bench/nmf-compare.py`: scikit-learn
`NMF(solver="cd", init="custom")` from the same W and H, tol 1e-4, at
most 200 iterations, one core, load average under 2:

| n x p, k | sklearn | `nmf-cd.scm` plain | `--derive --blas` | `--derive --cublas` | iterations (all) | max \|W - W_sklearn\| |
|---|---|---|---|---|---|---|
| 1,000 x 500, 10 | 0.246 s | 4.57 s | 0.202 s (1.22x) | 0.645 s | 200 | 1.2e-12 |
| 5,000 x 2,000, 20 | 10.68 s | - | 8.09 s (1.32x) | 6.75 s (1.58x) | 200 | 2.5e-13 |
| 20,000 x 1,000, 30 | 29.04 s | - | 20.72 s (1.40x) | 16.38 s (1.77x) | 200 | 8.9e-13 |

The derivation takes the plain kernel from 20x slower than
scikit-learn to 1.2-1.8x faster, with the same iterates to 1e-12. The
package carries it as `scm2cpp_learn.CDNMF` (the three variants, as for
`DerivedLasso`).

## DBSCAN, measured against sklearn

`examples/kernel-only/dbscan.scm` is DBSCAN by brute-force
neighbourhoods, the dot products by tiled matrix products (256 x 1024
tiles, kept in cache). It makes three passes over the tiles: neighbour
counts, a union-find over the core points, and border points to the
cluster with the smallest root. It stores no neighbourhood, and its
labels are scikit-learn's exactly: clusters are numbered by their
smallest core point, as `dbscan_inner` starts them.
`bench/dbscan-compare.py`, one core:

| n x p | sklearn `brute` | sklearn default | `dbscan.scm --blas` | `--cublas` | labels identical |
|---|---|---|---|---|---|
| 5,000 x 2 | 0.054 s | 0.017 s | 0.079 s | 0.343 s | yes |
| 20,000 x 2 | 0.622 s | 0.079 s | 1.067 s | 2.665 s | yes |
| 5,000 x 32 | 0.062 s | 0.061 s | 0.111 s | 0.217 s | yes |
| 20,000 x 32 | 0.964 s | 0.969 s | 1.757 s | 3.184 s | yes |

**This one is not faster.** scikit-learn's brute search stores the
neighbourhoods and walks the n^2 distances once; this kernel stores
nothing and walks them twice (once to count, once to join). Per pass it
is level with scikit-learn, so overall it runs at about half the speed.
In two dimensions scikit-learn's default tree is 8x faster still. The
cuBLAS build is slower again, because only the product runs on the
device: the threshold test stays on the host, and every tile comes back
across the bus. A fused distance-and-threshold kernel on the device is
what would pay, and the translator emits BLAS calls, not device code.
DBSCAN is therefore not in the package.

## GraphicalLasso, KMeans and RANSAC, measured against sklearn

Three more of scikit-learn's algorithms, each written out whole in the
subset and translated plainly, with no derivation. Where a product
matters it is written as `matmul`, so `--blas` hands it to BLAS as
numpy would. All three give scikit-learn's results: the same iteration
or trial counts, and the same labels, inliers, precision or
coefficients to 1e-14. One core throughout.

**GraphicalLasso** (`examples/kernel-only/graphical-lasso.scm`):
`_graphical_lasso` in mode "cd" with `enet_coordinate_descent_gram`
inside it, the gap-safe rule included. `bench/glasso-compare.py`
uses an AR(1) design with n = 20p, alpha 0.1 and 100 iterations on
both sides:

| p | sklearn | plain | `--blas` |
|---|---|---|---|
| 50 | 0.302 s | 0.0167 s (18.1x) | 0.0066 s (45.5x) |
| 100 | 0.639 s | 0.148 s (4.3x) | 0.0436 s (14.7x) |
| 200 | 1.69 s | 1.36 s (1.2x) | 0.292 s (5.8x) |
| 400 | 7.74 s | 11.4 s (0.7x) | 3.32 s (2.3x) |
| 800 | 43.3 s | 92.9 s (0.5x) | 33.9 s (1.3x) |

For small p the gain is Python's: scikit-learn calls its Cython inner
solver once per column and does the bookkeeping in numpy, while here the
whole loop is C++. For large p the work is two matrix-vector products
per column. As loops they are reductions, which the compiler may not
reorder and so cannot vectorise, and the plain build falls behind; as
`matmul` under `--blas` they are dgemv, as in scikit-learn.

**KMeans** (`examples/kernel-only/kmeans.scm`): Lloyd's algorithm as
`_kmeans_single_lloyd` runs it, the distances `|c|^2 - 2 x.c` by tiled
products. `bench/kmeans-compare.py` starts both sides from the same k
points:

| n x p, k | sklearn | `--blas` | `--cublas` |
|---|---|---|---|
| 10,000 x 20, 8 | 0.021 s | 0.010 s (2.1x) | 0.256 s |
| 100,000 x 20, 16 | 0.346 s | 0.394 s (0.88x) | 1.49 s |
| 100,000 x 100, 32 | 1.26 s | 1.21 s (1.04x) | 2.42 s |
| 200,000 x 50, 64 | 3.41 s | 3.33 s (1.02x) | 7.55 s |

**Level with scikit-learn**: its Lloyd step is already Cython over BLAS,
so the same algorithm has nothing left to gain. The cuBLAS build loses,
because each small tile crosses the bus. KMeans is not in the package.

**RANSAC** (`examples/kernel-only/ransac.scm`): `RANSACRegressor.fit`
around `LinearRegression`, given the subsets scikit-learn draws (the
package draws them the same way). `bench/ransac-compare.py`, with
max_trials 1000:

| n x p, outliers | sklearn | `ransac.scm` | trials (both) |
|---|---|---|---|
| 1,000 x 3, 20% | 0.0155 s | 0.0128 s (1.2x) | 9 |
| 10,000 x 5, 40% | 0.0944 s | 0.0321 s (2.9x) | 98 |
| 100,000 x 10, 30% | 0.270 s | 0.160 s (1.7x) | 97 |
| 20,000 x 20, 50% | 1.23 s | 0.508 s (2.4x) | 1,000 |

The gain is again the per-trial Python and validation scikit-learn pays.
The package carries `CDGraphicalLasso` and `LinearRANSAC`.

## SGD, OMP and LARS, measured against sklearn

The last three, written out whole and translated plainly:
`examples/kernel-only/sgd.scm` (`_plain_sgd`: SGDClassifier's hinge
with the "optimal" rate, and SGDRegressor's squared error with
"invscaling", the weight vector kept as a scale times a vector),
`omp.scm` (`orthogonal_mp_gram` / `_gram_omp`), and `lars.scm`
(`_lars_path_solver` with a Gram, for "lar" and "lasso", the Cholesky
downdate by Givens rotations included). `bench/sgd-omp-lars-compare.py`
runs each against scikit-learn on the same data, one core:

| estimator, n x p | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| SGDClassifier, 10,000 x 20 | 0.018 s | 0.005 s | 3.3x | 30 / 30 epochs, weights identical |
| SGDClassifier, 100,000 x 50 | 0.159 s | 0.101 s | 1.6x | identical |
| SGDClassifier, 50,000 x 500 | 2.24 s | 2.08 s | 1.1x | identical |
| SGDRegressor, 100,000 x 50 | 0.114 s | 0.090 s | 1.3x | identical |
| OrthogonalMatchingPursuit, 2,000 x 100 | 0.004 s | 0.001 s | 2.8x | same columns, coef to 3e-15 |
| OrthogonalMatchingPursuit, 20,000 x 1,000 | 0.381 s | 0.350 s | 1.1x | coef to 3e-15 |
| Lars, 2,000 x 100 | 0.004 s | 0.001 s | 3.8x | 20 / 20 steps, coef to 1e-15 |
| Lars, 20,000 x 1,000 | 0.465 s | 0.352 s | 1.3x | 200 / 200 steps, coef to 5e-15 |
| LassoLars, 2,000 x 100 | 0.006 s | 0.001 s | 5.0x | 38 / 38 steps, coef to 2e-15 |
| LassoLars, 20,000 x 1,000 | 0.404 s | 0.333 s | 1.2x | 104 / 104 steps, coef to 4e-15 |

SGD runs with `shuffle=False` on both sides, and the weights are then
bit-identical. scikit-learn's shuffling draws from its own xorshift
generator, which the subset, having no bit operations, does not
reproduce. The gains are again scikit-learn's per-step Python, and they
shrink as the compiled work grows. On paths where variables leave the
lasso, `LassoLars` still agrees step for step. Two translator fixes came
out of these kernels: `(expt x y)` is now emitted as `std::pow`, and
alpha-conversion's fresh names avoid every symbol of the program, where
they used to avoid only the names bound so far. The package carries all
five as `SGDLinearClassifier`, `SGDLinearRegressor`, `GramOMP`,
`GramLars` and `GramLassoLars`.

## L2 logistic regression and the Huber regressor (L-BFGS), measured against sklearn

scikit-learn's default `LogisticRegression` and its `HuberRegressor`
both hand their objective to scipy's L-BFGS-B. Both are written out
whole: `examples/kernel-only/lbfgs.scm` is L-BFGS-B as it runs for
them (the direction from ten pairs, MINPACK-2's More-Thuente line
search with L-BFGS-B's constants, its stopping tests and restarts; for
one variable bounded below, as the Huber scale is, the generalized
Cauchy point and the subspace step that L-BFGS-B takes), and
`logistic-lbfgs.scm` / `huber.scm` are the objectives and gradients
(`LinearModelLoss` with the binomial or multinomial loss,
`_huber_loss_and_gradient`), their products written as `matmul` and
translated with `--blas`. `bench/lbfgs-compare.py`, one core
(load ~1.5):

| estimator, n x p (classes) | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| LogisticRegression, 500 x 20 (2) | 0.0021 s | 0.0003 s | 8.3x | 8 / 8 iterations, coef to 2e-16 |
| LogisticRegression, 5,000 x 100 (2) | 0.0081 s | 0.0048 s | 1.7x | 10 / 10, 2e-16 |
| LogisticRegression, 5,000 x 100 (5) | 0.0262 s | 0.0152 s | 1.7x | 15 / 15, 4e-14 |
| LogisticRegression, 50,000 x 200 (2) | 0.223 s | 0.207 s | 1.1x | 11 / 11, 1e-15 |
| LogisticRegression, 50,000 x 200 (5) | 0.662 s | 0.569 s | 1.2x | 17 / 17, 1e-13 |
| HuberRegressor, 500 x 20 | 0.0043 s | 0.0002 s | 18x | 15 / 15, 2e-16 |
| HuberRegressor, 5,000 x 100 | 0.0305 s | 0.0098 s | 3.1x | 16 / 16, 2e-16 |
| HuberRegressor, 50,000 x 200 | 1.170 s | 0.464 s | 2.5x | 16 / 16, 1e-15 |
| HuberRegressor, 200,000 x 100 | 1.708 s | 0.653 s | 2.6x | 12 / 12, 1e-15 |

The iterations agree one for one, and so do the coefficients to
rounding: the line search tries the same steps. A large binary logistic
problem is two matrix-vector products per evaluation on both sides, so
the ratio there is near 1. The Huber regressor gains more because
scikit-learn slices the inliers and the outliers into new arrays at
every evaluation. Two runtime and translator changes came with these
kernels. `blas_gemm` in `scm2cpp-blas.hpp` now calls dgemv when m or n
is 1 at run time (one class of a logistic regression): OpenBLAS's
dgemm with a unit dimension cost a third more. And `(exact->inexact
n)` is now emitted as `double(n)`; unlike `(* 1.0 n)`, it leaves the
type of `n` alone. The package carries both as `LBFGSLogisticRegression`
and `LBFGSHuberRegressor`.

## The Gaussian mixture, FastICA and PCA, measured against sklearn

Three more of scikit-learn's estimators written out whole and translated
with `--blas`: `examples/kernel-only/gmm.scm` (`GaussianMixture` with
full covariances: the M step's means and covariances as products, the
Cholesky and precision factors, the E step through X U - mu U, the stop
on the lower bound), `fastica.scm` (`FastICA` at its defaults: the
whitening from the eigenvectors of X'X, signed as scikit-learn signs
X's singular vectors, the parallel iteration, the symmetric
decorrelation) and `pca.scm` (`PCA` by the covariance's eigenvectors,
the solver scikit-learn's "auto" picks for a tall design). The last two
share `sym-eigen.scm`: Householder reduction to tridiagonal form and the
implicit QL iteration, written in the subset. `bench/gmm-ica-pca-compare.py`,
one core, the same starts on both sides (random_state 0):

| estimator, n x p | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| GaussianMixture, 2,000 x 5 (4 components) | 0.0078 s | 0.0032 s | 2.4x | 3 / 3 iterations, 4e-16 |
| GaussianMixture, 20,000 x 10 (8) | 0.125 s | 0.058 s | 2.1x | 3 / 3, 9e-16 |
| GaussianMixture, 20,000 x 10 (8, overlapping) | 0.288 s | 0.137 s | 2.1x | 9 / 9, 5e-15 |
| GaussianMixture, 100,000 x 20 (5) | 1.011 s | 0.618 s | 1.6x | 4 / 4, 1e-14 |
| FastICA, 5,000 x 8 | 0.0116 s | 0.0085 s | 1.4x | 27 / 27, 6e-13 |
| FastICA, 50,000 x 10 | 0.083 s | 0.075 s | 1.1x | 17 / 17, 3e-13 |
| FastICA, 100,000 x 30 | 1.059 s | 0.741 s | 1.4x | 21 / 21, 3e-11 |
| PCA, 1,000 x 10 | 0.0005 s | 0.0001 s | 4.2x | 6e-15 |
| PCA, 10,000 x 50 | 0.0021 s | 0.0015 s | 1.3x | 4e-13 |
| PCA, 100,000 x 50 | 0.0214 s | 0.0150 s | 1.4x | 4e-14 |
| PCA, 20,000 x 200 | 0.0270 s | 0.0331 s | 0.8x | 2e-13 |
| PCA, 50,000 x 500 | 0.248 s | 0.406 s | 0.6x | 3e-12 |

The mixture's time includes the KMeans start on both sides (the package
runs scikit-learn's own KMeans for it). PCA is where the subset loses:
past a hundred or so features the eigenproblem dominates, and LAPACK's
blocked divide-and-conquer `dsyevd` beats the unblocked QL iteration.
A first version with Jacobi rotations was 14x slower at 500 features.
FastICA computes tanh as 1 - 2 / (e^2x + 1). The C library's `tanh`
does not vectorise and made the whole fit 0.6x of scikit-learn's. The
package carries the three as `EMGaussianMixture`, `ParallelFastICA`
and `CovPCA`.

## Perceptron, passive-aggressive, ARD, LassoLarsIC and the L1 linear SVM

Five more, each scikit-learn's own algorithm in the subset:

- `sgd.scm` now takes scikit-learn's other `_plain_sgd` options: the
  perceptron's hinge (threshold 0), the epsilon-insensitive loss, the
  "constant" step, the passive-aggressive steps "pa1" / "pa2", and no
  penalty. That covers `Perceptron` and what scikit-learn 1.8 replaced
  `PassiveAggressiveClassifier` / `PassiveAggressiveRegressor` with.
- `ard.scm` is `ARDRegression` for n >= p. Each iteration takes scipy's
  `pinvh` of diag(lambda) + alpha G over the kept features, with the
  eigenproblem from `sym-eigen.scm`. scikit-learn forms the kept
  features' Gram from X every iteration. A flag takes it from X'X,
  formed once, instead. That is the loop-invariant product moved out of
  the loop, by hand, and the table shows both.
- `lars.scm` records the path as `lars_path(return_path=True)` returns
  it. `LassoLarsIC` picks a knot on that path by scikit-learn's
  criterion. The package computes the residual sums from the Gram
  (|y - Xc|^2 = y'y - 2c'X'y + c'Gc) rather than from X at every knot.
- `svm-l1.scm` is liblinear's `solve_l1r_l2_svc`, what
  `LinearSVC(penalty="l1", dual=False)` runs. Its random coordinate order
  comes from a different generator than liblinear's, so it agrees to
  the tolerance rather than to rounding.

`bench/linear-variants-compare.py`, one core, SGD with `shuffle=False`:

| estimator, n x p | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| Perceptron, 10,000 x 20 | 0.0043 s | 0.0014 s | 3.0x | 8 / 8 epochs, identical |
| Perceptron, 100,000 x 50 | 0.0785 s | 0.0516 s | 1.5x | identical |
| SGDClassifier pa1, 10,000 x 20 | 0.0056 s | 0.0026 s | 2.2x | 9 / 9, identical |
| SGDRegressor epsilon-insensitive pa1, 100,000 x 50 | 0.112 s | 0.091 s | 1.2x | 7 / 7, identical |
| ARDRegression, 20,000 x 100 | 0.054 s | 0.034 s | 1.6x | 3 / 3, 1e-14 |
| ARDRegression, Gram hoisted, 20,000 x 100 | 0.054 s | 0.018 s | 3.1x | 3 / 3, 1e-14 |
| ARDRegression, Gram hoisted, 100,000 x 200 | 0.697 s | 0.235 s | 3.0x | 3 / 3, 8e-14 |
| LassoLarsIC (aic), 5,000 x 100 | 0.041 s | 0.0049 s | 8.3x | 100 / 100 steps, 9e-16 |
| LassoLarsIC (aic), 200,000 x 100 | 2.867 s | 0.141 s | 20x | 100 / 100, 6e-16 |
| LinearSVC l1, 5,000 x 100 | 0.779 s | 0.699 s | 1.1x | objective to 4e-7 |
| LinearSVC l1, 100,000 x 50 | 4.837 s | 3.189 s | 1.5x | objective to 8e-8 |

LassoLarsIC gains the most. scikit-learn evaluates its criterion with an
n x knots product and an SVD least squares, and the Gram already holds
the same numbers. With these, every candidate listed earlier is in. The
package carries them as `SGDPerceptron`, the new options of
`SGDLinearClassifier` / `SGDLinearRegressor`, `CovARDRegression`,
`GramLassoLarsIC` and `L1LinearSVM`.

## GLMs, the cross-validated estimators and Theil-Sen

- `examples/kernel-only/glm.scm` is a third objective for `lbfgs.scm`.
  It covers `PoissonRegressor`, `GammaRegressor` and `TweedieRegressor`
  (the half deviances with the log link, power 0 with the identity
  link), each started where scikit-learn starts it.
- The cross-validated estimators are compositions in the package:
  - `LogisticRegressionCV` uses the Cs path, warm-started per fold.
  - `LarsCV` / `LassoLarsCV` use LARS paths interpolated onto the union
    of the folds' alphas.
  - `OrthogonalMatchingPursuitCV` uses `omp.scm`, which now records its
    path too.

  The folds are dealt as `KFold` / `StratifiedKFold` deal them without
  shuffling. In LarsCV the test error comes from the test fold's Gram.
- `theilsen.scm` is `TheilSenRegressor`: every subset's fit (an exact
  solve, or gelss's minimum-norm fit for a singular subset), then the
  spatial median by the modified Weiszfeld iteration.

`bench/glm-cv-compare.py`, one core:

| estimator, n x p | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| PoissonRegressor (alpha 1e-3), 2,000 x 20 | 0.0022 s | 0.0004 s | 6.0x | 8 / 8 iterations, 2e-16 |
| GammaRegressor (alpha 1e-3), 50,000 x 100 | 0.0719 s | 0.0647 s | 1.1x | 7 / 7, 1e-15 |
| TweedieRegressor (power 1.5), 50,000 x 100 | 0.0740 s | 0.0654 s | 1.1x | 7 / 7, 9e-16 |
| LogisticRegressionCV, 2,000 x 20 | 0.0816 s | 0.0124 s | 6.6x | same C, 2e-16 |
| LogisticRegressionCV, 20,000 x 50 (3 classes) | 0.617 s | 0.389 s | 1.6x | same C, 1e-11 |
| LarsCV, 2,000 x 50 | 0.0348 s | 0.0053 s | 6.6x | same alpha, 4e-16 |
| LassoLarsCV, 50,000 x 200 | 1.297 s | 0.593 s | 2.2x | same alpha, 7e-16 |
| OrthogonalMatchingPursuitCV, 50,000 x 200 | 1.416 s | 0.517 s | 2.7x | same k, 3e-16 |
| TheilSenRegressor, 1,000 x 5 | 0.309 s | 0.192 s | 1.6x | 5 / 5, 4e-15 |
| TheilSenRegressor, 5,000 x 10 | 0.885 s | 0.669 s | 1.3x | 5 / 5, 3e-15 |

The large GLM fits are two matrix-vector products per evaluation on
both sides, so they come out at 1.1x. Most of TheilSen's time, on both
sides, goes to drawing the 10,000 subsets with
`RandomState.choice`. That drawing is kept so that the subsets are
scikit-learn's. The fits and the median take 8 ms against scikit-learn's
roughly 200 ms. The package carries these as `LBFGSPoissonRegressor`,
`LBFGSGammaRegressor`, `LBFGSTweedieRegressor`,
`LBFGSLogisticRegressionCV`, `GramLarsCV`, `GramLassoLarsCV`,
`GramOMPCV` and `WeiszfeldTheilSen`.

## Feature selection by F statistics and RFE, and the device's Gram

- `examples/kernel-only/fscore.scm` is scikit-learn's `f_regression`
  (through `r_regression`) and `f_classif` (`f_oneway`). Many targets go
  in one call, so X'Y is a single product; with `--cublas` it runs on the
  device. scikit-learn takes one target per call.
- `rfe.scm` is `RFE` around `Ridge` / `LinearRegression`. The centred
  Gram is formed once, and its Cholesky factor once. Each dropped
  feature is taken out of the factor by plane rotations (`lars.scm`'s
  `cholesky_delete`), and each round ranks by coef^2 in a stable order.
  scikit-learn refits from X every round.
- `gram.scm` is the bare X'X and X'Y. The package builds it, with
  `fscore.scm`, `rfe.scm` and `pca.scm`, as one `--cublas` library. The
  Gram-route wrappers use it when a device answers and the product is
  large.

`bench/select-compare.py`, one core plus an RTX 4090:

| call, n x p | sklearn | ours | ratio | agreement |
|---|---|---|---|---|
| f_regression, 100,000 x 500, 1 target | 0.152 s | 0.078 s | 1.9x | F to 3e-15 |
| f_regression, 20,000 x 1,000, 100 targets (device) | 6.07 s | 0.125 s | 49x | F to 2e-14 |
| f_regression, 100,000 x 200, 200 targets (device) | 12.7 s | 0.399 s | 32x | F to 8e-14 |
| SelectKBest(f_classif), 100,000 x 500 | 0.448 s | 0.100 s | 4.5x | same features |
| RFE(Ridge), 5,000 x 100 | 0.245 s | 0.0031 s | 80x | same ranking, coef to 2e-15 |
| RFE(Ridge), 50,000 x 300 | 38.7 s | 0.157 s | 246x | same ranking, 1e-14 |
| RFE(LinearRegression), 20,000 x 500 | 167 s | 0.160 s | 1,047x | same ranking, 1e-14 |

| Gram on the device, n x p | sklearn | ours, CPU | ours, device |
|---|---|---|---|
| LassoLarsIC, 100,000 x 300 | 3.44 s | 0.289 s | 0.201 s |
| LassoLarsCV, 100,000 x 300 | 3.98 s | 1.97 s | 1.53 s |
| PCA, 200,000 x 300 | 0.427 s | 0.421 s | 0.245 s |

RFE's thousandfold gain is the refit avoided: one Gram and one factor
replace p fits from X. The device helps only where one product
dominates. That holds for many targets in f_regression, a large Gram
(LassoLarsIC, PCA's covariance) and nothing else. At 100 features, or
when the folds' copies of X dominate, the CPU time is unchanged. The
estimators whose loops run between products (the mixture, FastICA,
the L-BFGS fits) gain at most 15% on the device. Their elementwise
work stays on the host, and the matrices it writes cross the bus at
every product. The package carries `f_regression`, `f_classif`,
`SelectKBest`, `SelectPercentile` and `GramRFE`, and the device Gram
under `GramLassoLarsIC`, `GramLarsCV`, `GramLassoLarsCV`, `GramLars`,
`GramLassoLars` and `CovPCA`.

## GPU kernels from the translator (`--cuda`)

`--cuda` turns the loops of an ordinary kernel into CUDA kernels. It
uses the dependence test the translator already had for its OpenMP
annotation: every element a loop writes belongs to one iteration, and
a scalar carried across iterations is a sum. So the source needs no
annotation. Each such loop whose body computes only on scalars and
array elements becomes a `__global__` function, one thread per
iteration. A sum is added up in each block of 256 threads, and the
blocks' sums on the host. Below `SCM2CPP_CUDA_MIN` iterations the host
loop runs instead.

What makes this pay is that the arrays stay on the device. The
runtime (`scm2cpp-cuda.hpp`) keeps, for every array a device statement
has touched, a device copy and two flags:

- a kernel or a cuBLAS product uploads only what the device lacks;
- a host statement downloads only what the host lacks, and then marks
  what it wrote.

The translator places those calls statement by statement. An
iteration whose host part touches only small arrays (FastICA's
k x k decorrelation, L-BFGS's direction) therefore never moves the
large ones.

The package carries FastICA, the Gaussian mixture and the L-BFGS fits
translated this way. It takes that build when a device answers and the
problem has a million entries or more. `bench/cuda-compare.py`: one
core against an RTX 4090, the same Scheme as the CPU build.

| estimator, n x p | sklearn | ours, CPU | ours, `--cuda` | ratio to sklearn | agreement |
|---|---|---|---|---|---|
| LogisticRegression, 200,000 x 100 | 0.494 s | 0.289 s | 0.034 s | 14.5x | 6 / 6 / 6 iterations, 2e-15 |
| PoissonRegressor, 200,000 x 100 | 0.371 s | 0.335 s | 0.036 s | 10.4x | 8 / 8 / 8, 1e-15 |
| HuberRegressor, 200,000 x 100 | 2.020 s | 0.725 s | 0.093 s | 21.8x | 14 / 14 / 14, 2e-16 |
| LogisticRegressionCV, 200,000 x 100 | 5.50 s | 5.15 s | 1.86 s | 3.0x | same C, 1e-10 |
| FastICA, 200,000 x 20 | 3.223 s | 2.544 s | 0.479 s | 6.7x | 59 / 59 / 59, 1e-6 |
| GaussianMixture (8), 200,000 x 20 | 1.723 s | 1.053 s | 0.562 s | 3.1x | 2 / 2 / 2, 4e-16 |

The device sums in another order, so the results differ from the CPU
build's in the last digits, more for FastICA, whose iteration
amplifies them. The iteration counts do not change. LogisticRegressionCV
gains least: each of its fifty fits uploads its fold again.

## Loop-invariant products, derived

A loop that forms a product of columns it gathers from an array it
never writes recomputes entries of one fixed table. ARD's iteration
forms the kept features' Gram from X, `gk = Xk'Xk` with
`xk[i,c] = x[i, idx[c]]`, and each entry is `(X'X)[idx[r], idx[c]]`.
The gathered columns are invariant data under an operation that costs
nothing next to the product, an index lookup. So the inner products can
be taken over X itself, once, and the lookup applied to the result.

`--derive` now does this before the differencing
(`rewrite-invariant.scm`, `invariant` in the log). An array is
invariant in a loop when the loop neither assigns it, binds it, nor
passes it bare to a function of the program. An operand of
`(matmul (transpose A) B)` in the loop is either such an array or a
gather of one, found earlier in the same statement list with nothing
in between writing what it reads. The gathered array must be declared
`(n p)` by a `with-arrays` of the function, which makes the gathered
index a column. The table `X'Z` is allocated before the loop and formed
on its first use, as a `matmul` again, so `--blas` makes it one
`dsyrk`, `dgemm` or `dgemv`. The product becomes the gather
`gk[r,c] = T[idx[r], idx[c]]`, and the fill of `xk` goes when nothing
else in the loop reads it. Two different bases (`Xk'Zk`), a vector on
the right (`Xk'y`) and a product of the whole arrays are the same rule
(`probe/derive-invariant.scm`).

The fill may be of any rank: a nest of counting loops
`a[v1,..,vr] = x[u1,..,ur]`, each axis of x indexed by a loop variable
itself (a full axis) or by an expression of exactly one of them (a
gathered axis), as in `x[i1, e1(c1), e2(c2), i2]`. The product may be
any `contract` as well as the `matmul` forms. A summed label must sit
on a full axis: a sum over gathered rows depends on the whole index
set, not on each index, so no table lookup gives it. The table carries
every free axis at its full extent (`probe/derive-invariant.scm`
gathers two axes of a rank-3 array, and rows, `x[ridx[c], j]`, whose
table is X X').

What no contraction spells is memoised instead. A call `f(op(X, p1),
p2)` of a pure function with a loop in it, inside a loop that leaves X
alone, becomes `(memo-call M (f ..) KEY ..)`: a table from the key to
the value, allocated before the loop, so `f` runs once per distinct
key (`memo` in the log). The key is what varies: the scalar arguments,
and for an array argument filled in the loop from invariant data, the
values the fill depends on. An index array read as `idx[c]` over a
loop of k enters as `(memo-range idx k)`. When the filled array is a
local nothing else reads, the fill moves into the miss path. The C++ is
`scm2cpp::memo_get` over an `std::unordered_map` from the key's bytes
(`scm2cpp.hpp`). `memo-call` can also be written by hand
(`probe/memo-call.scm`).

`ard.scm`'s HOIST 0 is scikit-learn's form, the Gram from X each
iteration. With `--derive --blas` it comes out as the HOIST 1 written
by hand: `ard` with `-M`, one core, tol 1e-8, load average 1.4:

| n x p (iterations) | HOIST 0, `--blas` | HOIST 0, `--derive --blas` | HOIST 1 by hand, `--blas` |
|---|---|---|---|
| 5,000 x 100 (28) | 0.046 s | 0.023 s | 0.021 s |
| 20,000 x 200 (14) | 0.267 s | 0.122 s | 0.109 s |
| 20,000 x 400 (18) | 1.124 s | 0.650 s | 0.607 s |

The coefficients agree with HOIST 0's to 1e-15. The remaining gap is the
first iteration, which forms X'X where HOIST 1 had it before the loop.
The trade is a p x p product once for an n k^2 one per iteration. It
pays from the second iteration when k is near p, and no guard is
derived for a loop whose k starts much smaller than p.

## RidgeCV from one eigenproblem

`GramRidgeCV` against scikit-learn's `RidgeCV` (`cv=None`, its
leave-one-out by generalised cross-validation), from
`bench/eigen-compare.py` (`--threads 1` under `taskset -c 0`, and
`--threads all`; the MKL build, load average 1.5, best of three). X is
Gaussian plus one, y ten columns of it plus noise; both choose the same
alpha and the coefficients agree to 2e-13.

| case | scikit-learn `RidgeCV` | `GramRidgeCV` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 200,000 x 200, 3 alphas | 2.04 s | 0.80 s | 2.6x | 3.6x |
| 200,000 x 200, 50 alphas | 26.6 s | 0.96 s | 27.7x | 29.0x |
| 20,000 x 500, 50 alphas | 9.64 s | 0.33 s | 28.9x | 29.2x |
| 2,000 x 5,000, 50 alphas | 3.16 s | 1.47 s | 2.1x | 4.5x |

One eigenproblem serves every alpha on both sides; the difference is
what an alpha costs after it. scikit-learn takes, per alpha, a pass of
numpy over the n x p factor; `ridge-gcv.scm` forms every alpha's
diag H and fitted values as two products, (Z o Z) W and Z (R o W), so
50 alphas cost about what 3 do. With 3 alphas the gap is the
factorisation: X'X by dsyrk and dsyevd on p x p against the SVD of the
n x p design. The wide case is the n x n eigenproblem of Xc Xc' on
both sides, which is most of either time.

## KernelPCA by subspace iteration

`GramKernelPCA` against scikit-learn's `KernelPCA` from
`bench/eigen-compare.py` (the MKL build, load average 1.3, best of
three; X Gaussian, gamma 1/p). Both sides form the kernel and centre
it in well under a tenth of the time; the eigenproblem is the rest.

| case | scikit-learn `KernelPCA` | `GramKernelPCA` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| rbf, 3,000 x 20, 5 components | 1.11 s (ARPACK) | 0.35 s (subspace) | 3.2x | 3.0x |
| rbf, 6,000 x 20, 5 components | 4.63 s (ARPACK) | 1.33 s (subspace) | 3.5x | 4.2x |
| rbf, 3,000 x 20, 50 components | 3.48 s (dense) | 3.63 s (dense) | 1.0x | 1.2x |
| linear, 5,000 x 50, 10 components | 19.8 s (ARPACK on 5,000 x 5,000) | 0.002 s (X'X) | 10,000x | 2,100x |

With five components scikit-learn's ARPACK multiplies the n x n matrix
by one vector at a time, which reads the whole matrix for every product;
subspace iteration multiplies it by 30 columns at once (one dgemm), and
on this kernel, whose leading values fall slowly (the fifth is 0.92 of
the first), 15 steps reach residuals of 1e-12. The block size is the
lever: 13 columns took 235 steps. With 50 components both sides call
dsyevr on the same index range, and 100 columns of subspace iteration
lost to it (6.2 s to 3.6 s on one core), so the package keeps it to the
range where scikit-learn takes ARPACK. The linear row compares an
n x n eigenproblem with a p x p one.

## LDA from the Gram matrix

`GramLDA` against scikit-learn's `LinearDiscriminantAnalysis` from
`bench/eigen-compare.py` (the MKL build, load average 2.1-2.8, best of
three; X Gaussian with the class shifting every feature by 0.1). The
coefficients agree to 4e-13 and the predictions exactly.

| case | scikit-learn | `GramLDA` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| svd (default), 200,000 x 100, 5 classes | 4.80 s | 0.092 s | 52x | 35x |
| svd, 50,000 x 500, 10 classes | 4.07 s | 0.25 s | 16x | 14x |
| lsqr, 200,000 x 100, 5 classes | 0.42 s | 0.089 s | 4.7x | 8.9x |
| eigen, 200,000 x 100, 5 classes | 0.56 s | 0.094 s | 6.0x | 12x |

scikit-learn's default solver centres a copy of the n x p design per
class, scales it and takes its SVD (LAPACK's dgesdd on 200,000 x 100);
`GramLDA` reads the design once for the class means and X'X and solves
a p x p eigenproblem, which gives the same right singular vectors and
values. lsqr and eigen form per-class covariances and the total one
from the design (three passes of products over it) where the package
forms one Gram.

## TruncatedSVD from the Gram matrix

`GramTruncatedSVD` against scikit-learn's `TruncatedSVD`, its default
randomized solver and its exact arpack one, from `bench/eigen-compare.py`
(the MKL build, load average 1.8-3.0, best of three; X Gaussian with
column scales falling linearly from 3 to 0.2). The package's components
agree with arpack's to 5e-13; randomized's differ from both by up to 1.3
on this spectrum, whose values fall slowly.

| case | scikit-learn | `GramTruncatedSVD` | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| 200,000 x 100, 10 components, randomized | 1.16 s | 0.22 s | 5.4x | 7.0x |
| 200,000 x 100, 10 components, arpack | 4.46 s | 0.22 s | 20x | 25x |
| 50,000 x 500, 20 components, randomized | 1.27 s | 0.39 s | 3.3x | 5.1x |
| 50,000 x 500, 20 components, arpack | 10.1 s | 0.41 s | 24x | 21x |
| 5,000 x 2,000, 20 components, randomized | 0.46 s | 0.96 s | 0.5x | 3.5x |
| 5,000 x 2,000, 20 components, arpack | 5.17 s | 1.01 s | 5.1x | 9.1x |

The package forms X'X once (dsyrk) and asks dsyevr for the leading
pairs; arpack multiplies by X and X' a vector at a time, and randomized
takes a few products with a block plus QR and a small SVD. With 2,000
features and 20 components, randomized's products are cheaper than the
exact route's O(n p^2 + p^3), and on one core it is faster.

## PLS and CCA over the cross products

The package's `GramPLSRegression`, `GramPLSCanonical`, `GramCCA` and
`GramPLSSVD` against scikit-learn's `cross_decomposition`, from
`bench/eigen-compare.py` (the MKL build, load average 2.5-3.8, best of
three; Y = 0.1 X B plus noise). Weights agree to 1e-13 and the iteration
counts are the same.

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

scikit-learn's NIPALS multiplies the n x p and n x q blocks by a vector
twice per power iteration and deflates both blocks per component, so
its cost grows with n times the iterations; the package reads the rows
once, for X'X, X'Y and Y'Y, and works on those. CCA is the extreme:
scikit-learn takes the pseudo-inverse of each deflated block (an SVD of
n x p) per component, the package an eigenproblem of p x p.

## FactorAnalysis over the covariance

The package's `GramFactorAnalysis` against scikit-learn's `FactorAnalysis`
(`bench/eigen-compare.py`, the MKL build, best of two; load average 10 to
16 from other jobs). Each of scikit-learn's iterations is an SVD of the
n x p matrix Xc / (sqrt(psi) sqrt(n)); the package forms C = Xc'Xc / n
once and takes the same answer as the top eigenpairs of D^-1 C D^-1
(p x p, dsyevr). It matches `svd_method="lapack"` to 1e-13 with the same
iterations, and scikit-learn's default `"randomized"` to that one's
approximation (1e-6 in the noise variances here).

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| FactorAnalysis(randomized), 200,000 x 100, 10 factors | 7.06 s | 0.11 s | 62x | 56x |
| FactorAnalysis(lapack), 200,000 x 100, 10 factors | 28.4 s | 0.10 s | 286x | 219x |
| FactorAnalysis(randomized), 50,000 x 500, 20 factors | 4.37 s | 0.33 s | 13x | 28x |
| FactorAnalysis(lapack), 50,000 x 500, 20 factors | 22.0 s | 0.33 s | 67x | 106x |

## LinearRegression from the Gram matrix

The package's `GramLinearRegression` against `LinearRegression` (as
above). scikit-learn runs LAPACK's gelsd on the n x p design; the
package forms Xc'Xc and Xc'y in one pass and solves the column-scaled
normal equations by Cholesky, taking that answer only when dpocon's
condition estimate is at most 1e6 (relative error near 1e-10) and the
design has full rank, else falling back to gelsd. The coefficients
agree to 1e-13.

| case | scikit-learn | package | ratio, one core | ratio, 20 cores |
|---|---|---|---|---|
| LinearRegression, 500,000 x 100 | 7.25 s | 0.39 s | 19x | 19x |
| LinearRegression, 200,000 x 500 | 10.9 s | 1.15 s | 9.5x | 50x |
| LinearRegression, 200,000 x 100, 10 targets | 2.83 s | 0.17 s | 17x | 18x |
| LinearRegression, 20,000 x 2,000 | 12.3 s | 1.41 s | 8.7x | 123x |

## QuantileRegressor by an interior point method

The package's `FrischNewtonQuantileRegressor` against `QuantileRegressor`,
from `bench/quantile-compare.py` (`--threads 1` under `taskset`, and
`--threads all`; the MKL build, scikit-learn 1.9.1, load average 3-8,
best of three, one run where scikit-learn takes more than 5 s). X is
Gaussian and y a linear model with Student t(3) noise. Both minimise
the mean check loss plus alpha times the L1 norm of the coefficients.
scikit-learn hands that linear program to HiGHS through scipy's
`linprog`, and its default `solver="highs"` runs the dual simplex;
`examples/kernel-only/quantile.scm` is the Frisch-Newton interior
point method of Portnoy and Koenker (1997) on the dual program, one
weighted Gram matrix (dsyrk) and a Cholesky solve (dposv) per
iteration, 16 to 43 iterations in these rows. The iterate is then
moved to its vertex by one square solve, so the coefficients are a
simplex code's: in every row the objectives agree to 4e-16 of their
value and the coefficients to 5e-14. The times are those on one core.

Against the default solver:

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

The simplex's time grows faster than linearly in the rows (0.12 s,
2.0 s, 27.8 s for 1,000, 5,000 and 20,000 of them), the kernel's
linearly (0.002 s, 0.012 s, 0.058 s): its iteration is a dsyrk over
the rows and a p x p Cholesky, and the iterations do not grow with the
rows (23 at 20,000 x 100 and at 100,000 x 100). scikit-learn's times
barely change with the cores (225 s and 28 s for 20,000 x 100, quantile
0.5), so the 20-core ratios are the dsyrk on threads.

## Sparse X through the Gram matrix

`GramLasso`, `GramElasticNet`, `GramRidge`, `GramLinearRegression` and
`GramTruncatedSVD` on a scipy.sparse CSR X against their scikit-learn
counterparts (`bench/sparse-compare.py`, the MKL build, best of two;
load average 10 to 29). X'X comes from each row's outer product
(`csr-gram`, blocks of rows on threads), 10x scipy's own X.T @ X at
200,000 x 200; the rest is the dense fit, so the answers are exact
where scikit-learn's sparse Ridge (sparse_cg) and LinearRegression
(lsqr) stop at their tolerances.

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

The Gram route pays p^2 memory and a p^3 solve or eigenproblem whatever
the sparsity; scikit-learn's iterative sparse solvers pay a few passes
over the nonzeros. It wins at a few hundred columns and for
TruncatedSVD against arpack, and loses at thousands of columns with few
nonzeros per row.

## Ridge on the lags of a series

The package's `LagRidge` against `Ridge(alpha=1)` on the window matrix
(numpy's `sliding_window_view`; the time to make the matrix included)
and against the package's own `GramRidge` on the same matrix, from
`bench/lag-ridge-compare.py` (one thread on both sides, the package as
pip builds it, load average about 8, best of three, one run of the
matrix routes where the windows hold more than 2e7 values). The series are
synthetic -- a trend, periods of 24 and 168, autoregressive noise -- at
the lengths of the hourly and the 15-minute ETT files; 720 lags and 720
horizons is the long-horizon setting of the forecasting benchmarks.
Row i of the design is `y[i:i+L]` and its target the next H values, so
every entry of X'X and X'Y is a sum of products `y[t] * y[t+d]` over a
run of t. `examples/kernel-only/lag-gram.scm` writes those sums as
three loops, and `--derive` answers each from the running sum of its
lag (`prefix prefix lower cost-guard` in the log): O(T (2L + H)) a
channel where the matrix route pays O(T L (L + H)), and no window is
formed.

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
the last 200 windows, relative to the largest value forecast: the same
ridge, the intercept not penalised, every horizon a target. `GramRidge`
gains little over `Ridge` here because both spend their time forming
X'X and X'Y from the T x L matrix; `LagRidge` never has the matrix.
The ratio grows with the lags and the horizons (the matrix route's
cost is their product, the kernel's their sum). With four threads, on
the same loaded machine, `Ridge` took 0.05 to 3.0 s over these rows,
no better than with one. The kernel has one thread; seven channels are
seven calls of it.

## Change points of a series

The package's `Pelt` and `Binseg` against the
[ruptures](https://github.com/deepcharles/ruptures) library (1.1.9) on
the least-squares cost (ruptures' `"l2"`: a segment costs the squared
distance of its samples from their mean), from
`bench/changepoint-compare.py` (one thread, the package as pip builds
it, load average about 17 from other jobs; the package's times are
the best of five, `KernelCPD`'s of three, ruptures' `Pelt` one run, its
`Binseg` the best of three and one run at 100,000 samples). The signals
are piecewise constant -- levels drawn with scale 3, noise of scale 1
on top, the change points at multiples of 10 -- and the penalty is
3 d log n.

`examples/kernel-only/changepoint.scm` writes the two searches with
each cost as it is defined, the sums over the segment as loops. Named
to the translator (`-I y,r`), each sum becomes the difference of two
entries of a running sum formed once before the search, so a cost is
d + 1 subtractions whatever the segment's length. ruptures' `Pelt` and
`Binseg` take each cost from the samples (numpy's `var` over the slice,
one call a candidate, from Python); its `KernelCPD` with the linear
kernel is the same cost in C over running sums, PELT with `jump` fixed
at 1 -- the like-for-like reference.

The segmentation of least cost plus the penalty a change point:
ruptures' `Pelt` and `Pelt` at `min_size=2, jump=5`, then `KernelCPD`
and `Pelt` at `min_size=2, jump=1`.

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

"same" is whether the two return the same change points: they do in
every row. The ratios over ruptures' `Pelt` (1,611x to 3,124x) and
`Binseg` (508x to 17,907x) are the price of a Python call and a pass over
the samples for every candidate; against `KernelCPD`, which reads
running sums from compiled code as the kernel does, `Pelt` is
2.2x to 3.1x faster. With few change points (5 in 20,000) the pruning
has little to remove and every PELT takes longer (ruptures' 55.4 s,
the package's 0.0177 s). ruptures' `Pelt` was not run at 100,000 samples.

`Pelt` drops a start only from the first end at which a cut there has
become possible, which keeps the result the optimum for every
`min_size` and `jump`: on 1,475 random signals of 3 to 119 samples
(`min_size` 1 to 8, `jump` 1 to 7) it returned the change points and
the objective of the dynamic program without pruning in every one.
ruptures' `Pelt`, on 1,471 signals drawn the same way, returned a
segmentation of higher objective in 17 (by up to 1.5%) and never one
of lower. `Binseg` made ruptures' cuts in 1,373 of 1,373, equal gains
included, and both classes refuse the parameters ruptures refuses.

## Inside darts: dynamic time warping and the quantile linear model

Two kernels put inside the [darts](https://github.com/unit8co/darts)
time series library (0.48.1) from outside, by assigning to names of its
modules; darts itself is not changed. One core on both sides
(i9-10900X, Python 3.14, numpy 2.5.4, scikit-learn 1.7.2, load average
about 2 from other jobs), one run each.

**Dynamic time warping.** `darts.dataprocessing.dtw.dtw()` (also behind
`darts.metrics.dtw_metric`) fills the cost matrix of the alignment one
cell at a time in Python. `examples/kernel-only/dtw.scm` is that
recurrence -- the same cells in the same order with the same
arithmetic -- together with the path read back from the matrix and the
window of the next finer grid of the multi-grid solver.
`bench/darts-dtw-compare.py` loads its `-M` build, replaces the three
module functions that do this work and leaves the rest of darts as it
is: `dtw()`, `DTWAlignment`, the windows, the metric. A call the kernel
does not cover (a distance function of the caller's own, for one) goes
to darts' own loop. The times are those of the alignment, its distance
and its path:

| case | n x m | darts | kernel | ratio |
|---|---|---|---|---|
| no window, 1 component | 1,500 x 1,400 | 1.90 s | 0.0113 s | 168x |
| no window, 3 components | 800 x 900 | 2.94 s | 0.0045 s | 648x |
| `SakoeChiba(100)` | 6,000 x 6,000 | 2.33 s | 0.0094 s | 248x |
| `SakoeChiba(20)`, 2 components | 4,000 x 4,010 | 0.88 s | 0.0024 s | 369x |
| `Itakura(2)` | 1,500 x 1,500 | 1.43 s | 0.0042 s | 341x |
| `multi_grid_radius=10` | 20,000 x 19,000 | 3.88 s | 0.0208 s | 187x |
| `multi_grid_radius=0` | 20,000 x 20,000 | 0.80 s | 0.0142 s | 57x |
| `dtw_metric`, no window | 1,500 x 1,500 | 2.06 s | 0.0123 s | 167x |

Without a window darts keeps the matrix in float64, and the kernel's
matrix is that matrix bit for bit, with the same path and the same
metric. Under a window narrower than half the grid darts keeps the
cells in an array of single-precision floats, where the kernel keeps
doubles: its cells are bit for bit those of darts' own loop run over an
array of doubles, and against darts as it is the distance differs in
the seventh digit (1.2e-6 to 3.7e-7 of its value) and a few steps of
the path fall on the other side of a tie (none to 12 of 7,638). The
multi-grid solver takes each grid's window from the path of the
coarser one, so there such a step moves the window too: at radius 0
the distances differ by 1.7e-3 of their value and 28 of 30,186 steps.

**The quantile linear model.**
`LinearRegressionModel(likelihood="quantile")` fits a scikit-learn
`QuantileRegressor` for every quantile and, through
`MultiOutputRegressor`, for every step of the output chunk, each a
linear program for HiGHS. It takes the class from its own module when
`fit()` runs, so one assignment puts the interior point kernel of the
[section above](#quantileregressor-by-an-interior-point-method) there
(`bench/darts-quantile-compare.py`; the PyPI wheel of scm2cpp-learn
0.23.0):

```python
import darts.models.forecasting.linear_regression_model as lrm
import scm2cpp_learn

lrm.QuantileRegressor = scm2cpp_learn.FrischNewtonQuantileRegressor
model = lrm.LinearRegressionModel(lags=24, likelihood="quantile",
                                  quantiles=[0.1, 0.5, 0.9], alpha=0.0)
```

The times are those of `model.fit(series)` whole, the lagged features
included, for the quantiles 0.1, 0.5 and 0.9:

| series, lags, output chunk | fits | darts with scikit-learn | with the package | ratio |
|---|---|---|---|---|
| 5,000, 24 lags, 1 step, alpha 1 (the default) | 3 | 2.09 s | 0.092 s | 23x |
| 5,000, 24 lags, 1 step, alpha 0 | 3 | 5.60 s | 0.043 s | 130x |
| 5,000, 24 lags, 12 steps, alpha 0 | 36 | 66.5 s | 0.49 s | 137x |
| 2,000, 168 lags, 1 step, alpha 0 | 3 | 6.72 s | 0.17 s | 39x |
| 20,000, 24 lags, 1 step, alpha 0 | 3 | 84.8 s | 0.25 s | 334x |

The coefficients and intercepts of all the regressors agree to 4e-13,
and the predicted quantiles to 5e-15 of the largest value.
