# A kernel with no main

`lasso-kernel.scm` is meant to be called from elsewhere -- Python, or any
C++ of your own -- rather than run on its own. It therefore has no `main`,
and nothing in it says how long its arrays are.

The kernels in this directory share one definition, the soft-thresholding
operator, and each takes it by `(include "soft-threshold.scm")` rather
than by a copy: the translator splices the file in before anything reads
the program, and the path is relative to the file that includes it, so a
kernel copied elsewhere for translation takes `soft-threshold.scm` along
(as `run-tests.sh` and the pip package's `regenerate.sh` do).

Two kinds of file sit here side by side, and the names tell them
apart.  `lasso-kernel.scm`, `enet-kernel.scm`, `mt-kernel.scm` and
`lasso-cov.scm` are the general solvers: they take a design matrix, or
a Gram matrix built from one, and nothing in them says where it came
from; `lasso-auto.scm` chooses between two of them by the shape of
the problem, as scikit-learn's `precompute='auto'` does (below).
Everything prefixed `tfs-` is specific to temporal feature
selection -- a design whose columns are moving averages of one base
series at every window -- and exploits that shape: `tfs-lasso-cov.scm`
builds the Gram matrix from the series without forming the design,
`tfs-lasso-fused.scm` recomputes elements of the design instead of
storing it, `tfs-lasso-cov-multi.scm` does the former for several
series, `tfs-lasso-cov-arrays.scm` is `tfs-lasso-cov.scm` in the array
layer, `tfs-fast-lasso.py` / `tfs-lasso-cov-check.py` /
`tfs-lasso-cov-multi-check.py` call them from Python, and
`tfs-predict.scm`, `autocov.scm`, `levinson.scm`, `rolling-minmax.scm`,
`rolling-sums.scm` are the other series operations the `scm2cpp-tfs`
package ships.

Inference reads the array parameters off how they are used: indexing with
`vector-ref` says the parameter is a vector, and what is done with the
element says the element is a `double`. The extent stays open, so the
parameters come out as `std::vector<double>`, which `-M` can carry across
the C ABI as a pointer and a length:

```console
$ racket scm2cpp-file.scm -t scm2c.typ -M examples/kernel-only/lasso-kernel.scm
$ g++ -O2 -std=c++11 -shared -fPIC -I. -include boost/operators.hpp \
      -include boost/optional.hpp -o liblasso-kernel.so lasso-kernel_capi.cpp
```

```python
import numpy as np, lasso_kernel
beta, resid = np.zeros(p), y.copy()          # the working state, warm-started along the path
lmax = np.abs(X.T @ y).max() / n_obs         # the penalty at which every coefficient is zero
lams = np.geomspace(lmax, 0.01 * lmax, 100)  # the penalties, largest first
betas = np.zeros(100 * p)                    # row l = the fit at lams[l]
lasso_kernel.lasso(xd, beta, resid, xnorm, lams, betas, 30, 1e-8, n_obs, p, 100)
```

The kernel takes a *path* of penalties and warm-starts each fit from
the one before; a single fit is the path of length one (`lams` of one
element, `betas` of `p` cells). Each fit runs at most `iters` sweeps
and stops early after a sweep in which no coordinate moved by more
than `tol` (absolute; `0.0` asks for the exact fixed point, a sweep
that moves nothing and so would move nothing again); the residual
update of a coordinate that did not move is skipped by its own test,
and the derivation below carries both the skip and the stop over to
the Gram form. The path is inside the
kernel rather than in a Python loop around it so that the derivation
can see it: the sweep `--derive` differences is the whole loop over
penalties, so the Gram matrix is built once in front of it and `c =
X'r` is carried across the warm starts -- one O(np^2) build and one
O(np) pass for `c`, then sweeps at O(p^2), and an O(np) pass at the
end to bring the residual current. Against scikit-learn's `Lasso(warm_start=True)`
along the same 50 penalties at 30 sweeps each, both forms agree to
2e-15; on the 1,800 x 200 problem the residual form takes 0.19 s and
the derived Gram form 0.04 s.

The same kernel used by a program that *does* create its arrays with
`make-vector` gets `boost::array<double,N>&` parameters instead: a known
extent is the better answer, and inference prefers it wherever a call
site supplies one. `examples/tfs-lasso.scm` is that case.

Checked against scikit-learn's `Lasso` on the same problem: the
coefficients agree to 5e-11.

This is also the memory-lean lasso: beyond X it keeps one n-vector,
where `lasso-cov.scm` below keeps a p x p Gram matrix.  It is the same
algorithm as scikit-learn's `Lasso(precompute=False)`, and
`bench/lasso-memory-compare.py` measures it against that at equal
sweeps -- the two run neck and neck once the kernel skips the
residual update of a coordinate that did not move (it does) and the
compiler is allowed to reorder the dot product's additions
(`-O3 -march=native -ffast-math`; the strict sequential sum the
translator writes is what scikit-learn's BLAS `ddot` does not have to
respect, and costs 20-30% here).  The numbers are in the main README
under "Trading the speed back for memory".

## tfs-lasso-fused.scm: the design matrix that is never built

In temporal feature selection the design matrix is not arbitrary: column
j is the moving average of one base sequence at window j+1, so

    X[row][j] = (ps[t] - ps[t-w]) / w,   t = wmax + row

is determined by the prefix sums `ps` and the window length. The solver
can recompute an element wherever it needs one and never allocate X at
all -- reading n numbers per sweep where the ordinary form reads n*p.
`tfs-lasso-fused.scm` does that, and agrees with scikit-learn's `Lasso` to
2e-13 on the same problem.

Two lessons from measuring it, both now reflected in the code:

- Dividing by the window once per element costs more than the memory the
  fusion saves. The reciprocal is computed once per column and
  multiplied.
- Reading through a small helper function cost about three times the
  loop it was helping, because generated functions were emitted into the
  header without `inline` and were not expanded. They now carry `inline`,
  which is also what lets the header be included from more than one
  translation unit at all.

Whether the fused form is faster than the materialised one depends on
the machine and the shape of the problem, and this repository has no
measurement worth quoting: the machine available while it was written
never went idle (load above 30 throughout), and repeated runs of the
same case varied by nearly 50%. The claim to take from here is the one
that is not about speed -- the fused form computes the same answer while
using O(n) memory instead of O(n*p).

## lasso-cov.scm and tfs-lasso-cov.scm: the sweeps stop depending on n

`tfs-lasso-fused.scm` avoids building X but still walks all n
observations for every coordinate of every sweep. The covariance
route does not walk them at all after the preparation, by keeping
`c = X'r` instead of the residual `r`: changing `beta[j]` by `d`
changes `c` by `-d*G[:,j]`, so a coordinate step is O(p). The sweeps
that do this -- `cov-descend`, `enet-descend`, `mt-descend` -- are
`lasso-cov.scm`, and know nothing about where `G` and `c` came from;
the pip package `scm2cpp-learn` hands them a Gram matrix computed from
any X.

That needs the Gram matrix `G = X'X`, which for a general design costs
O(n*p^2) to form -- more than the sweeps it saves. For the
moving-average design it does not, and that is what `tfs-lasso-cov.scm`
adds (`build-G` and `build-c`, over `lasso-cov.scm` by include).
Writing `S(u,v)` for the inner product of the series `u` places back with
the series `v` places back,

    G[j][k] = sum_{u<=j} sum_{v<=k} S(u,v) / ((j+1)*(k+1))

is a running sum along each axis, and fixing the lag `d = v-u` makes
`S(u,u+d)` a sum over `nobs` places in a row that moves with `u`, so one
pass per lag yields every entry: O(n*p). `X'y` comes from the same kind of
pass. Measured on its own at n=1800, building the Gram matrix this way
beat forming it from X by 126x at p=50 and 433x at p=200.

Each such sum is made of two running sums that meet inside it. The
difference of two prefix sums would be it as well, and was how these
kernels began; but a prefix sum is as large as everything before it, and
for a price around 100 the coefficients had three digits left after 1,800
rows and none after 100,000 (`probe/moving-averages.scm` compares with the
definition).

Measured end to end from Python on one core, 80 windows and 120 sweeps,
against scikit-learn's `Lasso` on a design made before the clock starts
(`-O3 -march=native`; all three agree to 1e-10 or better):

| n | fused | covariance | scikit-learn |
|---|---|---|---|
| 4,000 | 58.0 ms | **0.34 ms** | 21.8 ms |
| 20,000 | 290.8 ms | **0.93 ms** | 117.9 ms |
| 50,000 | 804.1 ms | **2.41 ms** | 582.2 ms |

The sweeps themselves are under 0.1 ms at every size; what remains is the
O(n*p) preparation. It is one library on one problem, and should be
read as "this shape of problem is bad for a general solver", not as a
general ranking.

`tfs-lasso-cov-check.py` runs the whole pipeline from a raw series and
compares with scikit-learn.

`enet-descend` and `mt-descend` in `lasso-cov.scm` are the elastic net
and the multi-task lasso over the same `G` and `c`.  Their residual
forms -- the programs before the covariance update was written in by
hand -- are `enet-kernel.scm` and `mt-kernel.scm`.  Both derive
with `--derive`, from the shapes each declares at the head of its body:
`enet-kernel.scm` gives `enet-descend`'s step (the L1 share in the
threshold, the L2 share in the denominator, the guarded update of `c`,
the early stop), and on a 400 x 30 problem the derived and the
hand-written coefficients agree to 7e-16.  `mt-kernel.scm` declares
its residual as an `ntask` by `n` matrix updated one row at a time
(`row-dec!` once raised), so the memo is `ntask` by `p`, the row of `W`
that moves updates one row of it, and the restoration at the end walks
the coefficient matrix against a copy taken before the sweeps; the
residual form agrees with `mt-descend` to 9e-16 and runs about 50x
slower at that size, which is the gain the derivation carries over.
The suite's `probe/derive-{lasso,enet,mt}.scm` run each kernel plainly
and derived against the same Racket oracle.  Neither is a rewrite the search
finds by cost: as with the lasso, the Gram matrix is an investment the
source cannot price.

## lasso-auto.scm: the Gram route or the residual route, by n against p

scikit-learn's `lasso_path(precompute='auto')` builds the Gram matrix
when there are more observations than features and carries the
residual otherwise, and `lasso-auto.scm` is that choice written by
hand over the two kernels above: `n > p` builds `G = X X'` and
`c = X r`, runs `cov-descend` of `lasso-cov.scm` over them along the
path, and brings the residual current at the end from the
coefficients' total movement; `n <= p` calls `lasso` of
`lasso-kernel.scm`.  Both kernels are taken by include -- each of
them includes `soft-threshold.scm`, and a file already spliced into a
program is spliced once, so the two sit side by side -- and the file
is the choice and the Gram preparation, nothing else.

The three products are written as the array layer's `matmul` forms
from the start, the same three the derivation writes into
`lasso-kernel.scm` (`lasso-kernel.expanded.scm`), so `--blas` and
`--cublas` replace each by one library call here as they do there,
and the plain translation expands them to loops.  What the file must
*not* be given is `--derive`: the derivation would turn the residual
route into the Gram route as well, and the residual route is kept
exactly where `n <= p`, where the O(np^2) Gram build is not paid for
by the O(p^2) sweeps it buys.  So this is the shape for a kernel
whose author knows which products want BLAS: write them as products,
ask for the lowering, and leave the derivation to the kernels that
were written without them.

Against `lasso_path(precompute='auto')` the coefficients agree to
1.5e-10 on both routes, from 1,800 x 200 to 2,000 x 20,000; the
times are in the main README beside the derived kernel's.  The suite
runs `probe/auto-lasso.scm` -- both routes on small dyadic data --
plainly, with `--blas` and with `--cublas` against the Racket oracle,
and the two lowering rounds must find the Gram call in the output.

### What was tried and did not pay

GPU: the fused kernel was also written in CUDA with `ps` and the residual
resident on the device. It loses badly below n = 100,000 -- coordinate
descent is sequential in j, so every coordinate costs two kernel launches
and one scalar readback -- and wins over the *fused CPU* version above
it (36x at n = 2,000,000). Against the covariance version it loses at
every size measured, because that one stops touching the n observations
altogether. The lesson is that the win came from the algorithm, not the
device.

## tfs-lasso-cov-multi.scm: several series, one target

The same construction with m series instead of one. The design matrix now
has m*wmax columns, one per pair of a series and a window, and a Gram
entry adds up inner products of two series that may be different ones:

    G[(c,w)][(c',w')] = sum_{u<w} sum_{v<w'} S(c,u,c',v) / (w*w')

Fixing the lag makes each a sum that moves along the series exactly as
before, so one pass per (series pair, lag) gives every entry:
O(m^2*wmax*n) against the O(n*(m*wmax)^2) of forming the matrix -- the
same factor of wmax the single-series case saves.

All series are held end to end in one array, series c
occupying [c*n, (c+1)*n), because the subset has no arrays of arrays.

```python
x = np.concatenate(xs)
tfs_lasso_cov_multi.build_G_multi(x, g, n, nobs, wmax, m)
tfs_lasso_cov_multi.build_c_multi(x, y, c, n, nobs, wmax, m)
tfs_lasso_cov_multi.cov_descend_multi(g, c, beta, lam, sweeps, nobs, p)
```

Given three series where only series 0 at window 5 and series 2 at
window 9 generate the target, it recovers both with the other coefficients
two to three orders of magnitude smaller, and agrees with scikit-learn to
2e-12. `tfs-lasso-cov-multi-check.py` runs that check.

On one core, as above, 200 sweeps:

| series | wmax | columns | n | scm2cpp | scikit-learn |
|---|---|---|---|---|---|
| 3 | 12 | 36 | 400 | 0.18 ms | 2.0 ms |
| 5 | 20 | 100 | 2,000 | 1.2 ms | 20.6 ms |
| 8 | 20 | 160 | 4,000 | 3.7 ms | 74.4 ms |

One caution about the subset, met while writing this: a loop variable
named c alongside a parameter named c in another function was renamed
into a collision by alpha conversion, and the generated loop declared its
index as a vector. Distinct names for loop indices avoid it.
