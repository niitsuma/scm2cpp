# The translator

*[Japanese](translator.ja.md)* · [README](../README.md)

Building and running the translator itself: requirements, the command line and its options, the Scheme subset it accepts, the test suite, the Typed Racket cross-check and the runtime header.  The Python package needs none of this.

## Installation

This is the translator (the Python package alone needs none of it;
see [Installing](../README.md#installing) in the README).  Requirements:

- [Racket](https://racket-lang.org/) 8.x
- [Boost](https://www.boost.org/) headers
- [astyle](http://astyle.sourceforge.net/) - the generated code is indented by
  this external program; without it the output is emitted on a single line
- a C++17 compiler for the generated code.  The regression suite compiles at
  C++17, because Boost.Math has required C++14 since Boost 1.82 and the
  runtime header includes it; `CXXSTD=c++20 ./run-tests.sh` also passes
- optional: CUDA toolkit, for `-P gpu` and `-P thrust`
- optional: Python 3 with numpy, to use the `-M` output

The miniKanren the translator runs on is **not** a separate
requirement: it is bundled as `vendor/rkanren` and registered by the
second command below. See "About the bundled rkanren" if you want to
know what it is.

```console
$ sudo apt-get install racket astyle libboost-all-dev g++
$ git clone https://github.com/niitsuma/scm2cpp.git
$ cd scm2cpp
$ raco link --user vendor/rkanren        # once; no PLTCOLLECTS needed
$ ./run-tests.sh                         # should report PASS=509 FAIL=0 (437 without the CUDA toolkit, cblas.h and numpy)
```

If you would rather not register a collection, set `PLTCOLLECTS` instead
of running `raco link` -- the trailing colon is required:

```console
$ export PLTCOLLECTS=$PWD/vendor:
```

### About the bundled rkanren

Some of the translator's utility modules are relational and load their
miniKanren even on the Hindley-Milner path, so a miniKanren is needed
for any translation -- and not the one `raco pkg install cKanren` gives
you, whose module re-exports only a constraint core without the layer
this code calls (`nullo`, `never-pairo` and others). `vendor/rkanren`
is that cKanren -- Alvis, Willcock, Carter, Byrd and Friedman's
constraint framework, under its own MIT notice in the directory -- with
its core exchanged for the recursive-miniKanren one: walk and
occurs-check are cycle-safe, unification is equi-recursive, and a
self-referential binding is annotated `(==> x t)` rather than refused
(Niitsuma, Computacion y Sistemas 22(4), 2018). The framework around
that core is untouched, and the original unmodified library is kept in
git history (commit 3c945f9) rather than in the tree.
`vendor/mk-recursive` is the same change applied to plain miniKanren;
the relational type inference runs on it.

## Usage

```console
$ racket scm2cpp-file.scm -t scm2c.typ sample.scm
$ g++ -std=c++17 -I. -include boost/operators.hpp -include boost/optional.hpp \
      -o sample sample.cpp
$ ./sample
```

`scm2cpp-file.scm` writes `sample.hpp` and `sample.cpp`.

### Options

| option | meaning |
|---|---|
| `-t FILE` | type annotation file (see `scm2c.typ`). Without `-t`: `scm2c.typ` of the current directory if there is one, otherwise the one beside `scm2cpp-file.scm` |
| `-P omp` | emit `#pragma omp parallel for` on the outermost loop whose iterations are shown to be independent (see "Where the directive goes") |
| `-P gpu` | emit OpenMP target-offload directives; a fixed-length array that a `let` makes and that is only read and written element by element, not handed on or kept by a closure, becomes a plain array |
| `-P acc` | emit OpenACC directives |
| `-P thrust` | rewrite recognised loops (a sum, a running sum) as Thrust algorithms; a fixed-length array of numbers becomes a `thrust::device_vector` where `-P gpu` makes it a plain array |
| `-I NAMES` | rewrite box-sum-from-origin loop nests over the named arrays as summed-area-table queries. NAMES is tokens separated by spaces or commas (`-I "v w"`, `-I v,w`), each `NAME` or `NAME:RANK`, or `auto`. The rank (1 for a running total, 2 for an image, and so on) is discovered from the nest itself; `:RANK` only asserts what it should be and rejects the rewrite if it disagrees. A sum over a range of a named array (see `--plain`) is read from a table whether or not it is known to pay, and whatever digits that has: naming an array says that its elements are numbers, none of them so large that the others are lost beside it |
| `--cost OBJ` | what the derivation drivers optimise for: `speed` (default) or `memory`.  Under `memory` the allocated cells decide first and the time cost only breaks ties -- a candidate that trades a table for a loop, profitable to the clock, is then a loss and is left alone |
| `--blas` | emit the contractions (`contract`, numpy's einsum: the Gram the derivation hoists, the memo, the restore, and whatever a hand-written kernel spells as `matmul`) as CBLAS calls -- one `dgemm`, `dgemv` or `dsyrk` each, the transposition flags read off where the summed index sits in each operand, a batch of slabs as a loop of `dgemm` (one `cublasDgemmStridedBatched` under `--cublas`) -- through the binding `bindings/cblas-binding.scm`, the same custom-binding mechanism a user's own C++ goes through, so the three ops are declared, modelled and checked like any other.  The generated header includes `scm2cpp-blas.hpp`; link with `-lopenblas` (or your CBLAS).  Off, each product is a nest of loops, or with `--derive` a call of the translator's own header (see there), so a program never depends on BLAS unless asked; an operand that is an expression is materialised first, and a contraction whose summed index sits in the middle of an operand is left to expand.  A call of `sym-eigen`, `sym-eigen-top`, `sym-eigen-gen`, `sym-svd`, `spd-solve` or `spd-solve-rcond` of `examples/kernel-only/` becomes one of LAPACK (`dsyevd`, `dsyevr`, `dsygvd`, `dgesdd`, `dposv`); a function of your own under such a name, with parameters of other names than those, is called as it is |
| `--cublas` | the same products as cuBLAS calls through `bindings/cublas-binding.scm`: a matrix the function only reads is uploaded once at the head of its `with-arrays` scope (`dmat-upload`), one it writes is copied at each call, and each op runs on the device and copies its result back.  The header includes `scm2cpp-cublas.hpp`; compile with the CUDA include path and link `-lcublas -lcudart` (a plain host compiler suffices; nothing is a kernel).  Worth it only when the product dominates -- the copies are the price |
| `--cuda` | emit every loop the dependence test accepts as parallel (each iteration writes its own elements, a carried scalar is a sum) and whose body computes only on scalars and array elements as a CUDA kernel, one thread per iteration (a sum is added up in each block of 256 threads, and the blocks' sums on the host, in the same order at every run), launched when the trip count reaches `SCM2CPP_CUDA_MIN` (default 4096) with the host loop below it; the products go to cuBLAS on device arrays (`bindings/cuda-binding.scm`).  Arrays stay on the device across statements: a device statement uploads what the device does not have, a host statement first downloads what the host does not have and then marks what it wrote (`scm2cpp-cuda.hpp`), so an iteration whose host part touches only small arrays never moves the large ones.  This holds wherever the device statement stands: in a function called in the middle of an expression, in a closure or a promise, in the value of a top-level variable.  (Rows that Scheme shares are copies here, with a warning.)  Compile with `nvcc -x cu`, link `-lcublas`; `-M` wrappers take each view's length and bring the caller's arrays, and the top-level ones, back before they return |
| `--derive` | derive the covariance form of a coordinate descent from the array shapes its function declares (`with-arrays` at the head of the body: rank two are matrices, rank one are vectors). The residual sweeps are raised to the array algebra, the scratch vector's update (a decrement or an increment) is differenced into a memo maintained by a hoisted Gram matrix, and the residual is restored at the end when the caller reads it (the liveness pass decides). The derived body runs under `(if (< p n) ..)`, p and n read off the declared shape of the matrix whose rows (or columns) update the scratch, with the sweep as written in the else branch: scikit-learn's `precompute='auto'` rule. Where the loops tell how many rounds there are at most, the guard asks for enough of them as well: made one term after the other, the table is the work of p/2 rounds of the sweep, `(and (< p n) (< p (* 2 iters)))`. The products are calls of `scm2cpp-loops.hpp`, a header of the translator's own that is some ten times as fast and needs no library, so the test is `(< p (* 20 iters))`; `--blas` and `--cublas` are 50 and 100 times as fast. These functions have many sums on their way at once, but add up each of them in the order of the loops, so that an element is the same number to the last digit (compile with `-ffp-contract=off` where the machine has fused multiply-adds); with `-fopenmp` a large product is shared among the threads. A `matmul` or `contract` that the function has itself becomes such a call as well; a product whose factors stand in another order than these functions multiply in (weights as the last one), or that is summed over two labels, stays a nest of loops. A function may have as many sweeps as it likes: in one loop or in several, in the arms of a test, along one matrix or along two, the blocks of a model say (the guard is `(< (+ p q) n)` then), over all coordinates or over those in a list, there and back or only back, with coordinates whose numbers are computed. What is updated beside the rows is a row of its own: an intercept, which takes the same number off every element of the residual (its products are the sums of the rows), or a vector that is no row of the matrix (a covariate that is not penalized, say). The elements of the residual may have weights, in the product that a step asks for, in the residual itself and in what is taken off it, or as variances that are divided by: the tables are the products with the weights in them, made again where the weights are, in every outer round of a fit by reweighting say. The residual may be formed where it is asked for, `y - f`, the sweep keeping the fit `f`, and the rows may be taken without their means, `x[j*n+i] - m[j]`, over a number of their own, squared, or as the difference of two. In the tables that are made here, a number that all terms of a sum have goes behind it, and rows that are made of others are written down in a matrix first (`operand` in the log), so that every product is one of two arrays; the matrix is made once as long as nothing changes that it is made of. It takes as much room as the design; under `--cost memory` there is none, and these products stay loops. All of the residual may be multiplied by a number, in a step or between two sweeps, and one statement may do that and move it along several rows: weights that decay, a step back into a ball, a gradient that has the vector itself in it. The tables are linear in the residual and are multiplied with it. So is what rounding has made wrong in them, and beside a residual that goes to 0 it is no small error any more: where it may have become a thousand times as large as it was, the residual is restored and the tables are made from it anew. The squared norm of a row that a step divides by is read from the diagonal of the table (`entry` in the log). Parts that are to be faster under different conditions have a guard each, and what a test around a sweep has asked is not asked again. A matrix that is gone over once is left as it is: its products would cost more than they save. The scratch may be a vector, a matrix updated a row or a column at a time, or a tensor updated a fiber at a time (its products are written over the matrices the other axes flatten to). The design may be stored either way: p rows of n (`x[j*n+i]`, the sweep walks a row) or n rows of p (`x[i*p+j]`, numpy's C order, the sweep walks a column, `(col x j)`); the products come out with the transposes on the other side (`x' x`, `x' r`, `r -= x d`) and lower to the same BLAS calls. Before that, a product of arrays a loop never writes -- `(matmul (transpose xk) xk)` over columns the loop gathers from such an X, `xk[i,c] = x[i, idx[c]]` -- is formed once as X'X and gathered by the indices instead (`invariant` in the log; see below). The declared shapes are taken at their word: the array has that many elements, and an index written for an axis stays within it. The numbers in a matrix are taken to be finite: a column with a NaN that the program leaves out by a test still has its part in the restoration of the residual, multiplied by 0, and that is a NaN. A `with-arrays` further in, around the loops that use a work array say, counts from where the array is bound. One in an arm of an `if` says nothing about a call that does not come there: it counts for that arm, whose sweeps are derived by themselves. One in a loop counts for the whole loop if the loop has a round, which is asked first; the tables then stand in front of the loop and are made once, be it a loop that counts or one that goes on until something holds (a penalty that is halved until it is small, say). What the text of the function does not show -- the matrix or the scratch goes by a second name, a closure or a function called there changes it or reads it -- is looked up in the whole program, and such a function is left as it is. The derived body also gives way to the original in a call in which one of its tables would have a size below 0, or in which it would compute before the loops what the original, whose loops have no round there, never does. How the loops are written makes no difference: a named `let`, a `for/fold`, a `do` of several variables, a loop from 1 or one that counts down, names for elements and for the place where a row starts, and functions that are given the arrays are put into one spelling first, `do` over an index from 0 with `set!` (`calls` in the log: functions were opened); a function that nothing is derived for is translated as it was written. The program's own macros are opened first, so that nothing is hidden in them; a program that has one under a name that `with-arrays` reads itself (`row`, `scale`, ..) is not derived, and a note on stderr says so. A function without a declaration is left alone; a program without one translates byte-identically. `derive: NAME: raise differencing` on stderr reports what fired; `-S` saves the derived program as Scheme, its products as forms and its guard as loops would need it |
| `--binding FILE` | map declared operations onto a user-supplied C++ header per FILE; see `examples/custom-template/` |
| `-M` | besides the executable sources, emit `NAME_capi.cpp` (extern "C" wrappers) and `NAME.py` (a ctypes loader), so the translated functions can be called from Python on numpy arrays |
| `-N`, `--plain` | translate only: no rewriting, no directives, no hints, whatever else is given. Without it one rewriting is on from the start: a sum over a range (`for/sum`, or a loop that adds up) that a loop around it asks for again and again is read from a table of running sums, where that pays. The additions are made in another order then, so the last digit of a sum of reals may differ; a sum that the table has too few digits for, behind a NaN, an infinity, or a number beside which it is next to nothing, is added up by its loop |
| `-S`, `--save-scm` | also write the program as it is after the rewriting, in `NAME.expanded.scm` |
| `--llm-hints CMD` | run CMD with the source on stdin; its stdout is taken as space-separated array names for `-I`. Off unless given -- CMD is not part of Scm2Cpp, typically a wrapper around a locally hosted model |

Environment variables:

| variable | meaning |
|---|---|
| `SCM2CPP_RELATIONAL=1` | relational type inference (also `--inference relational`): the recursive-miniKanren typing relation as a gate: it says on stderr whether it typed the program, and Hindley-Milner realises the types either way (the gate's budget: `SCM2CPP_REL_BUDGET` seconds, default 60) |
| `SCM2CPP_INTEG` | same as `-I` |
| `SCM2CPP_LLM_HINTS` | same as `--llm-hints` |
| `PLTCOLLECTS` | where to find rkanren |

### Where the directive goes

`-P omp`, `-P gpu` and `-P acc` do not simply annotate the outermost loop.
Each candidate is tested for a loop-carried dependence, outermost first, and
the directive goes on the first loop that passes; if none does, the function
is left serial. The test is conservative in one direction: it annotates a
loop only when every write it makes provably lands where no other iteration
of that loop touches, so a loop that could have run in parallel may be left
alone, but one that cannot is not annotated.

What counts as provable:

- every `vector-set!` index is injective in the loop variable -- the index is
  the variable itself, or the row-major `(+ (* i S) rest)` where `rest` does
  not mention `i` and `S` is the extent an inner loop runs to, which is what
  makes the rows disjoint;
- an array the loop writes is not read at some other index, which would be
  another iteration's element.  Two names count as one array wherever the
  program may have made them so: by an assignment or a call, by the rounds
  of a loop, by a table, a list or an array that both came out of, in
  whatever function that happens;
- the functions the loop calls do nothing that the loop does not show: one
  that prints, forces a promise, counts in a top-level variable, or calls
  a function it was given and that may be any, keeps the loop serial;
- where the loop starts and ends, which every thread works out for itself,
  nothing of this kind is done, and nothing is read that the loop writes;
- a scalar assigned in the loop is either bound inside it, and so private, or
  is only ever updated as `(set! acc (+ acc E))`, in which case the directive
  carries `reduction(+:acc)` instead of the loop being rejected.

On a coordinate descent, for instance, the sweep loop is rejected because a
sweep reads what the one before wrote, the coordinate loop is rejected
because it writes the whole of `c` and reads one element of it, and the
directive lands on the innermost update. A prefix sum, which reads `cs[i]`
and writes `cs[i+1]`, is rejected at every level and stays serial.

Threads are not free, so an annotated loop also carries a guard on its
work: `#pragma omp parallel for if((p*p) > 65536)` for a loop over p rows
each running an inner loop of p, `if(n > 65536)` for a flat one (the
inner count is used when it can be evaluated before the loop; one that
divides or reads an element comes after `n > 0 &&`, since a loop without a
round may have neither the divisor nor the element). A loop
whose work is a literal below the threshold is left unannotated, and so
is a loop whose trip count cannot be read from its test (`=`, `>=` or `>`
on a variable stepped by one, the other side an integer): without a count
there is no guard, and an unguarded directive forks threads on every call
however short the loop.
The threshold is `SCM2CPP_OMP_MIN` (default 65536, the work of a 256 x 256
nest; at 1024 a loop of 5000 run every SMO iteration took a fit from
0.4 s to 43 s on a loaded machine); the point of deciding at runtime is
that one translated kernel may be called with a hundred columns and with
a hundred thousand. Under a directive the loop test is written in
OpenMP's canonical form (`i < n`, `k <= l`), which MSVC and OpenACC
require, and the step as `i += 1` (g++ refuses `i = (i+1)` under a directive inside a
function template, `probe/omp-template.scm`). A
guard that is decided at runtime is not an `if` clause: the loop is
written twice, `if (work > min) { #pragma omp parallel for .. } else
{ .. }`, because a loop under a directive whose `if` is false still runs
through the outlined function with its reductions in memory, and that
cost a serial PCA a fifth of its time.

Every directive also carries `num_threads(scm2cpp::omp_team())`
(`scm2cpp.hpp`). The team is what OpenMP would give
(`omp_get_max_threads()`, so `OMP_NUM_THREADS`, `omp_set_num_threads`
and threadpoolctl all count), but no more than one thread per physical
core when nothing was asked for; OpenMP's own default is one per
logical CPU. With libgomp's waiting threads spinning, that default
falls apart as soon as anything else runs on the machine: on 10 cores
with two threads each, a LARS path of 600 steps over 3000 columns took
0.21 s on 10 threads, and 1.2 s on 20 with the machine otherwise
moderately busy, 3.9 s with four more busy processes. `SCM2CPP_OMP_THREADS=n` sets
the cap in place of the physical cores, and with `OMP_NUM_THREADS` set
there is no cap: the number asked for is the team. The physical cores
are counted on Linux (the distinct sibling lists of the CPUs the
process may run on); elsewhere there is no cap. On a machine whose
cores are all busy with other work, `OMP_WAIT_POLICY=passive` (read
when libgomp is loaded, so set it before the process starts) makes
waiting threads sleep instead of spin. With the machine otherwise idle
that is slower (0.34 s for the same path), and it is the setting that
held its time with ten other busy processes: 0.31 s, where the spinning
team of 10 took between 0.3 s and 1.2 s.

`./run-tests-omp.sh` checks this the way `run-tests.sh` checks the serial
output: it translates with `-P omp`, compiles with `-fopenmp`, and compares
the result with Racket, several runs per case, since a race need not lose
every time. `run-tests.sh` has an omp round of its own over the kernels
(the SMO solvers, PCA, the mixture, FastICA, L-BFGS, k-means, the F
statistics, DBSCAN), translated with `SCM2CPP_OMP_MIN=1` so that every
accepted loop runs on four threads.

### The integral-image rewrite and `--llm-hints`

`-I` rewrites a loop nest that computes, for every index `i1,...,ik` up to
an array's own extent on each axis, the sum of the array over the box from
the origin `(0,...,0)` to `(i1,...,ik)` -- an O(n^(2k)) computation for rank
`k` -- into one O(n^k) build of a summed-area table followed by O(n^k)
queries. The rank is not given; it is discovered from how many axes the
nest actually has, so the same option covers a running total over a plain
sequence (`k=1`), a 2D image (`k=2`), a 3D volume, and so on, over square or
rectangular extents alike. It fires only when that exact shape is
recognised, so naming the wrong array, or one whose nest does not match,
just leaves the code unchanged; naming a rank that disagrees with what is
actually found (`v:2` on a nest with three axes) likewise leaves it
unchanged:

```console
$ racket scm2cpp-file.scm -t scm2c.typ -I v sample.scm       # hint by hand
$ racket scm2cpp-file.scm -t scm2c.typ -I "v w" sample.scm   # more than one
$ racket scm2cpp-file.scm -t scm2c.typ -I v:2 sample.scm     # assert the rank
$ racket scm2cpp-file.scm -t scm2c.typ -I auto sample.scm    # try every array
```

`--llm-hints` proposes the `-I` argument instead of requiring it by hand.
CMD is run with the program's source on standard input and is expected to
print, on standard output, the space-separated names (optionally `NAME:RANK`)
of arrays it believes are only read through box sums from the origin -- or
nothing. CMD is any command that speaks that contract; Scm2Cpp does not
ship one. A one-line wrapper around an OpenAI-compatible endpoint is enough:

```python
#!/usr/bin/env python3
# llm-hint-cmd -- reads the source on stdin, prints array names on stdout
import sys
from openai import OpenAI

client = OpenAI(base_url="http://localhost:4000/v1", api_key="...")
resp = client.chat.completions.create(
    model="qwen3.6",
    messages=[
        {"role": "system", "content":
         "Some arrays are written first and afterwards only read inside a "
         "loop nest that sums, for every index up to the array's own extent "
         "on each axis, every element from the origin to that index -- a "
         "box sum from the origin, of whatever rank the array has. Reply "
         "with ONLY the space-separated names of those arrays, or nothing."},
        {"role": "user", "content": sys.stdin.read()},
    ],
    max_tokens=100,
)
print(resp.choices[0].message.content)
```

```console
$ racket scm2cpp-file.scm -t scm2c.typ --llm-hints ./llm-hint-cmd sample.scm
$ racket scm2cpp-file.scm -t scm2c.typ --llm-hints "ask-local -n 100" sample.scm
```

When several statements of one sequence are box-sum nests over the same
array and the analysis can show that nothing between them changes that
array -- by its name or another one, as a row of an array or an entry of a
table it was put into, in a function called, or by giving the name another
array -- one table is built at the first nest and shared by the rest. A write in between simply keeps the nests
separate, each with its own table. The same per-function write analysis
also marks container parameters a function never writes as `const ... &`
in the generated signature.

If CMD is not found, or prints nothing usable, translation proceeds as
though `--llm-hints` had not been given. In either case the proposal is
only ever a hint: an array it names is rewritten only when the box-sum
shape is actually recognised, so a wrong proposal changes nothing, and the
result is expected to be checked like any other build -- `./run-tests.sh`
translates, compiles and runs every regression case regardless of which
options were used to generate it.
### Proposing what to store: `repeat-scan.rkt` and `memo-propose.rkt`

`repeat-scan.rkt` does the part that can be done exactly. A subexpression
with no side effects is a function of its free variables, so two
occurrences agree whenever those variables do -- loop indices included.
It lists every repeated side-effect-free subexpression with what it
depends on, separating the variables that change from one iteration to
the next from the rest, and with `-c CMD` asks a model which are worth a
table. Finding the repeats is mechanical; deciding which to store
depends on how the loops nest and how large the table would be, and that
is the judgement worth asking for. Asked of a lasso over moving
averages, a local model declined every candidate, reasoning that a table
of 30x600 entries costs more to fill than the arithmetic it saves --
which measurement had already borne out. Its limit is the level it works
at: a naive quadratic prefix sum has no repeated subexpression at all,
because the waste there is overlapping ranges rather than a repeated
expression.

`memo-propose.rkt` asks a different question: not "rewrite this shape"
but "what should be stored so that repeated work is shared". It runs the
conversation in stages -- what to keep, then whether the program's own
structure makes keeping it affordable, then the rewritten program -- and
holds the answer to two gates. The first is the familiar one: it must
print what the original printed. The second times the program at several
sizes and requires the cost to grow markedly more slowly, because a
proposal here can be perfectly correct and no faster at all, and only a
timing gate can tell:

```console
$ racket memo-propose.rkt -c "ask-local -n 900" -s "400=400,1600,3200" \
    -o faster.scm kernel.scm
  original: (1.0 5.6 38.5)  (grew 37.4-fold)
  proposed: (0.4 0.4 0.5)   (grew 1.2-fold)
memo-propose: accepted -> faster.scm
```

`-s NAME=A,B,C` names a literal in the program to vary. The second gate
earns its keep: a rewrite that dutifully stores every partial sum in a
table and then recomputes them anyway passes the answer check and is
refused here, told that its cost still grows like the original's.

### Compiling the generated code

| setting | compiler invocation |
|---|---|
| default | `g++ -std=c++17 -include boost/operators.hpp -include boost/optional.hpp` |
| `-P omp` | add `-fopenmp` |
| `-P gpu` | add `-fopenmp -foffload=nvptx-none -fcf-protection=none -fno-stack-protector` |
| `-P thrust` | compile with `nvcc -O2` |

## Supported subset

`define`, `lambda`, `let`, named `let`, `letrec`, `if`, `cond`, `when`,
`unless`, `begin`, `do`, `set!`, macros (`define-macro`, `define-syntax`),
`vector-ref`, `vector-set!`, `vector-length`, `make-vector`, `list`,
`make-list`, `list-ref`, `list-tail`, `length`, `reverse`, `car`, `cdr`,
`cons`, `'()`, `null?`, `pair?`, `append`, `map`, `for-each`, `display`, `newline`,
`string-append`, `not`, `zero?`, the numeric operators and comparisons, the
usual transcendental functions, `delay`/`force` and delayed streams,
`make-hash`, `hash-ref`, `hash-set!`, `hash-has-key?`, `hash-count`.  One that
takes a fixed number of arguments may be handed on by its name, `(map car
rows)`, `(fold + 0 l)`: it is written as a lambda that calls it.

A macro is defined at the top level, before or after its uses:
`define-macro` in both its spellings, `defmacro`, `define-syntax` with
`syntax-rules` or a procedure, `define-syntax-rule`.  Where a parameter, a
local variable or an inner function has a macro's name, that name is not
the macro; and a variable that the template of a `define-syntax` makes is
not the one of its name in the use (`probe/patterns-macros.scm`).

Also `case` and quasiquote (opened with the macros into `cond` over
the key bound once and into `list` / `append`), quoted symbols and lists,
`symbol->string`, `string->symbol`, `error`, `dynamic-wind`,
`vector-map`, `vector-for-each`, `vector-fill!`, and `map` /
`for-each` over one list; and the characters and strings:
`string-length`, `string-ref`, `substring`, `string-copy`,
`make-string`, `string-upcase`, `string-downcase`, `string=?`,
`string<?`, `string>?`, `char->integer`, `integer->char`,
`char-upcase`, `char-downcase`, `char-alphabetic?`, `char-numeric?`,
`char-whitespace?`, `number->string`, `string->number`
(`probe/strings-chars.scm`, `probe/case-quasi.scm`,
`probe/traversals.scm`).  These are functions of `scm2cpp.hpp` over
`char` and `std::string`.  A program's own function under one of these
names, or under any other the translator knows (`max`, `not`), is the
one called, be it top-level, an inner one, a parameter or a named let;
the C++ calls it `max_scm` (`probe/own-builtins.scm`).  A symbol
is `scm2cpp::symbol`, its name's 64-bit hash computed at compile time
for a literal, so `eq?` on symbols and a `case` over them compare
integers.  `eq?`, `eqv?` and `equal?` compare numbers by their values: an
integer is an `std::int64_t` as a variable and an `int` as an element of an
array.  `equal?` goes through vectors, lists, tables and strings, element
by element; `eq?` of two vectors asks whether they are one, out of whatever
table, list or array they come (`probe/patterns-equal.scm`), and so does
that of two lists (`probe/patterns-lists-3.scm`).  Two questions C++ cannot
answer, and a warning says so: whether a variable that is a double was a real
in Scheme (`(eqv? n x)` is true of 2 and 2.0), and whether two lists are one
whose elements have several types (such a list is a value, a copy wherever it
is put).  `string->number` yields a double, NaN where Scheme yields
`#f`.  A NaN is taken as in Racket: `max` and `min` give one where either
argument is one, and `(eqv? x +nan.0)` asks whether x is.  Strings are values -- a function receives a copy -- so
`string-set!` is not provided.  `error` throws `std::runtime_error`
with the message and irritants; `dynamic-wind` runs its after thunk
from a guard's destructor, on return or on an exception.

A number is a `std::int64_t` or a `double`.  An exact fraction is a
double, as what `/` makes of two integers is: `1/3` is written
`(1.0/3)`, not C++'s integer division.  `quotient`, `remainder`,
`modulo` and the other integer operations take a double for the
integer it holds, so `(quotient 7.0 2)` is 3; what they return is an
integer.  A `(vector ..)` literal with one double in it holds doubles
only, and so do all the rows of a literal matrix
(`probe/patterns-expr-2.scm`).  A variable that starts as an integer and
is given a real anywhere, in a later turn of its loop or by a function
called, is a double from the start, and so is whatever is given its
value; what an integer variable gives a real one stays an integer where
it was, and can still be an index there
(`probe/patterns-widen-2.scm`).

A vector is a `std::array<double,3>` where its length is a constant, else a
`std::vector<double>`.  A variable, a row, an entry of a table or the value
of a function that is given vectors of several lengths holds a
`std::vector`: a vector grows by `(set! v (push v x))`, and the rows of an
array may have a length each.  A vector is one and the same wherever it is
put, so its elements have one type in all those places: a vector of integers
that stands beside one of reals anywhere holds doubles.  A vector and what is
no vector, `#f` or 0, do not go into one place; an array that gets its rows
later starts with the empty vector, `(vector)`, in them
(`probe/patterns-lengths.scm`).  The same goes for a number and `#f`, as in
`(if (find x v) ..)` where `find` gives an index or `#f`, for a number and a
character, and for a number and a string: C++ has one type for the place,
turns the one into the other or does not compile, and a warning says so,
unless nobody takes the value, as that of an `if` among the statements of a
body.

A list that `map`, `for-each` or a loop goes through, that `cons`,
`append` or `make-list` makes, or that stands where one of another length
does, has one type of element, `scm2cpp::list<T>`: doubles, as soon as one of
the elements is a real.  A list that is only taken apart, by `car`, `cdr` or
`(list-ref l 1)`, may hold a number, a string and a vector side by side
(`boost::fusion::list`), and is a way to return several values; its `cdr`
is a list with one type of element where it is kept, returned or gone
through, so `(cdr (list "a" 1 2.5))` is one of doubles.  `cons` onto a list
of integers makes a new list, of doubles if need be, and the old one keeps its
integers.  `reverse` gives a new list, too, whose vectors are those of the
old one; that of a list with a string and a number in it holds the two the
other way round.  Such a list that is gone through all the same gets a
warning, and C++ that does not compile (`probe/patterns-lists.scm`,
`probe/patterns-lists-2.scm`).

A list with one type of element shares its elements with the lists made from
it, as in Scheme: `(cons x l)` has `l` itself behind `x`, `(cdr l)` is what
stands behind the first of `l`, and another name, a parameter or a table gets
the list, not a copy of it.  `cons`, `cdr` and `length` take no longer where
the list is longer, and `append` copies all but its last list
(`probe/patterns-lists-3.scm`).

A `do` is a loop in C++, and so is a named `let` that asks for its next round only
at the end of one -- in an arm of an `if` or a `cond`, last in a `when`, a `let` or
a `begin`, or from another loop that stands there.  It is a `for` if one of its
variables counts:

```scheme
(define (dot a b n)
  (let loop ((i 0) (s 0.0))
    (if (= i n) s (loop (+ i 1) (+ s (* (vector-ref a i) (vector-ref b i)))))))
```

```cpp
double s = 0.0;
for( std::int64_t i = 0 ; i < n ; i += 1 ) {
    s = (s+(a[i]*b[i]));
}
return s ;
```

The text is the same for a `do` with two variables, and for a `do` over `i` with
`(set! s ..)` in it: a loop with one end, an index, and numbers that change from
round to round has one shape inside the translator (`counted-loops.scm`), so all of
them get the directives of `-P` and the tables of range folds
(`probe/patterns-counted.scm`).  `(= i n)` is written `i < n` where `i` goes there by
ones and `n` stays the same; from above `n`, the loop would not end in Scheme.

Where no variable counts, the loop is a `while`:

```scheme
(let loop ((l l) (few '()) (many '()))
  (cond ((null? l) (list few many))
        ((< (car l) k) (loop (cdr l) (cons (car l) few) many))
        (else (loop (cdr l) few (cons (car l) many)))))
```

Such a loop goes through a list of any length (`probe/patterns-rounds.scm`).  A
function that calls itself for every element needs the stack for all of them,
and so does a named `let` that does something with what its next round gives,
`(+ 1 (loop (cdr l)))`, which is such a function in C++; the usual 8 MB are
enough for some 50,000.

C++ has declarations and loops where a statement stands, and not in the middle
of an expression.  What a value needs before it -- the variables of a `let`, the
statements of a `begin`, a loop -- therefore stands in front of the statement
that the value is for:

```scheme
(define (spread a b n)
  (/ (do ((i 0 (+ i 1))
          (s 0.0 (+ s (let ((d (- (vector-ref a i) (vector-ref b i)))) (* d d)))))
         ((= i n) s))
     (let ((m (- n 1))) (* 2.0 m))))
```

```cpp
double s = 0.0;
for( std::int64_t i = 0 ; i < n ; i += 1 ) {
    double d = (a[i]-b[i]);
    s = (s+(d*d));
}
std::int64_t m = (n-1);
return (s/(2.0*m)) ;
```

The order is that of Scheme.  Where the arguments beside it would tell the
difference they have variables of their own, `arg1`, `arg2`.  What may not be
asked for stays in the expression -- in an arm of an `if` that is part of one,
behind the first term of an `and` -- and so do a loop that ends in several
places and a `let` whose value is a vector that it has made: each is a C++
lambda expression there, called on the spot (`probe/patterns-in-front.scm`).

A function of the top level is a C++ function.  One that a `let` or a `define`
in a body names is an object of a struct of its own, declared where it stands,
and so is a lambda without a name:

```scheme
(define (total v k)
  (let ((g (lambda (i) (* k (vector-ref v i)))))
    (+ (g 0) (g 1))))
```

```cpp
struct g_fn {
    scm2cpp::cspan<double> v;
    double  k;
    g_fn( scm2cpp::cspan<double> v,  double  k ):v(v),k(k)  {}
    double operator()( std::int64_t  i  )
    {
        return (k*v[i]) ;
    }
} g(v, k) ;
return (g(0)+g(1)) ;
```

A place that takes any function -- a parameter, the elements of an array of
functions, a variable that is given another function later -- is a
`std::function` (`probe/patterns-functions-2.scm`).

The empty list `'()` is a list of what the lists have that stand where it
does: of integers in `(if (= n 0) '() (cons n (down (- n 1))))`, of reals
for a variable that starts as `'()` and is given `(cons 1.5 l)` later.  One
that nothing is ever put into is a list of reals.  A global name for it,
`(define nil '())`, is a list of something else in each place it stands in.
Beside a number or a vector the empty list gets a warning, and C++ that does
not compile (`probe/patterns-empty-lists.scm`).

A `cons` onto a promise or a function without parameters makes a stream,
`scm2cpp::stream_cell<T>`.  The rest of `(cons i (delay (from (+ i 1))))` is
`(force (cdr s))`, and is worked out once; that of `(cons i (lambda () (from
(+ i 1))))` is `((cdr s))`, and is worked out each time.  `'()` is the end of
a stream (`probe/patterns-streams.scm`).

C++ runs `main`, and the statements of the top level run there.  A
program may define `main` and leave it at that, or call `(main)` itself;
the body then stands where the call is, among the other statements.
C++ gives the global variables their values before `main` runs, so the
statements that stand before a definition whose value could depend on
them are run as part of that value (`double y = y_value();`).

A closure captures by value, so a variable that a `lambda` captures
and that `set!` changes is put in a box by a pass before inference
(assignment conversion): one heap cell, `scm2cpp::box<T>`, shared by
the defining scope, the closure and every copy of it.  A counter made
by `(let ((n 0)) (lambda () (set! n (+ n 1)) n))` keeps its count, and
an accumulator written from `vector-for-each` is seen afterwards
(`probe/closure-state.scm`).  Only explicit lambdas count: named lets,
`do` loops and internal function defines hold their free variables by
reference already, so the variables of a loop stay plain, except one that a
`lambda` in the loop assigns, `(for-each (lambda (x) (set! sum (+ sum x))) l)`:
it has a cell, a new one in each round, as in Scheme
(`probe/patterns-replaced.scm`).

A vector, a list or a hash table is captured by reference, which is right
as long as the scope it was made in lasts.  A closure that is returned, or
stored where it stays -- in a global, in a vector or a table from outside,
in a promise -- lives on after that, so what it reads is in a box, too.

```scheme
(define (mk n)
  (let ((a (make-vector n 0.0)))
    (fill! a n)
    (lambda (i) (vector-ref a i))))
```

```cpp
scm2cpp::box< std::vector<double> > a_box = scm2cpp::make_box (std::vector<double>(n,0.0));
std::vector<double> & a = scm2cpp::unbox (a_box);
fill(a,n)  ;
```

To the loops and the functions called `a` is a vector like any other; the
closure holds `a_box`, and so does every copy of it.  Two closures over one
vector have the same box, a loop whose variable a closure reads afterwards
hands the box on, and so does a function that calls itself.  A function
that returns the vector returns the box: what its caller writes, the
closure reads.  Where the vector is an argument, `(getter (make-vector 4
2.0))`, the call is replaced by the function's body.  A vector that is
there in any case, a global or the caller's, is read where it is, and
where a test or a loop chooses between such a vector and one made there,
both are in boxes (`probe/patterns-closures.scm`,
`probe/patterns-closures-2.scm`).

A local function that such a closure calls is a lambda, and the closure has
a copy of it.  A function or a loop that makes the closures which call it is
a function of the top level instead, and is given what it reads:

```scheme
(define (upto n)
  (let loop ((i 0))
    (if (= i n) '() (cons i (lambda () (loop (+ i 1)))))))
```

```cpp
scm2cpp::stream_cell< std::int64_t > upto_loop( std::int64_t n, std::int64_t i )
{
    if( i == n ) {
        return scm2cpp::stream_cell< std::int64_t >()  ;
    } else {
        return scm2cpp::make_stream(i,[=]() {
            return upto_loop(n,std::int64_t((i+1)))  ;
        })  ;
    }
}
```

So are local functions that call one another, wherever they are used: C++
knows none in a body that is defined later.  One that reads a loop's variable
that changes, or a vector or list that `set!` gives another, stays where it
is, with a warning (`probe/patterns-functions.scm`).

A table of closures or promises that read the table itself needs no box as
long as it stays in its function, or is what the function returns: C++
makes it where it goes.  In a box, the table and its closures hold one
another, and it is never freed.

Not supported: continuations, general tail-call elimination, arbitrary
heap-allocated recursive data beyond the provided list and stream types, and
the parts of R7RS outside the above.  A function made by `define` that calls
itself in tail position, or two that call each other, do not grow the stack
only when the C++ compiler turns the calls into jumps, which g++ does at `-O2`
and above; a loop written as a named `let` is one in any case.

A promise is a memoising callable, and a vector of promises is a lazy
table: `(make-vector n (delay 0))` filled with `(delay ..)` cells whose
bodies force other cells is dynamic programming in dependency order,
each body run once (`probe/promise-table.scm`). A promise under several
names -- a second variable, in a closure, in the copy of a vector -- is
one promise: its copies share one state (`probe/patterns-promises.scm`).
Forcing counts as a write, so a loop that forces a promise does not run on
threads, and a table of promises is captured by mutable reference.

A hash table holds one key type and one value type, both inferred from
its uses: `(make-hash)` becomes `std::unordered_map<K,V>`, or
`std::map<K,V>` when the key is itself a container. `hash-ref` with a
default is `count ? at : default`, `hash-has-key?` is `count > 0`,
`hash-count` is `size`. A default that is a function, `(hash-ref memo n
(lambda () ..))`, is what is in it, worked out where there is no entry.
A default that is a vector with a name is that vector, not a copy: what is
written through `(hash-ref h k v)` is written to `v` where there is no entry.
Tables cross function calls by reference like
vectors, and `hash-set!` counts as a write. This is memoisation for a
function whose argument is not a small integer index: the table grows
with the calls actually made (`probe/hash-memo.scm` memoises the
Collatz step count over sparse arguments, and keeps a string-keyed
tally). The `define-memo` macro is ordinary `define-macro` source,
`probe/define-memo.scm`, taken by include; note that the memoised
body's statements must stay in statement position, since a
`(begin ..)` bound by `let` would have to become a C++ expression.
`probe/fib.scm` has the two idioms side by side on the one function
everyone knows -- `fib-memo` through the hash table, `fib-lazy`
through a vector of promises -- each body run 41 times for fib(40),
in Racket and in the C++.  Neither is found by a rewrite: the rule
that once turned a tree recursion into a table-filling loop went with
the rule search, and the two shapes are what the subset offers in its
place.

A top-level `(include "file.scm")` stands for the forms of that file, as
Racket's `include` does: the path is relative to the file the form is
written in, and the included file may include others. The splice is
textual and happens before anything reads the program, so the
translator, the oracle, the proposers and `-S` all see one program;
`-M`'s Python loader and the generated C++ do not know the difference.
The lasso kernels under `examples/` share their `soft-threshold` this
way (`examples/kernel-only/soft-threshold.scm`) rather than by copy.
A file is spliced once per program: a second include of it, direct or
through another included file, contributes nothing, so two kernels
that each include `soft-threshold.scm` can themselves be included
side by side (`examples/kernel-only/lasso-auto.scm` takes
`lasso-kernel.scm` and `lasso-cov.scm`).

A Scheme value is mapped to a C++ object of a definite type, and one
consequence is worth stating. A second name for a vector is no copy: with
`(let ((d a)) ..)`, `(let ((d (if c a b))) ..)` or a loop whose variable is
`a`, then `b`, a write through one name is seen through the other. The C++
name is a reference, or a view -- `scm2cpp::span`, `cspan` or `ref`, which
can be given another vector at the next step of a loop.  What chooses the
vector may be a test, a `case`, a loop or a `let` in an arm, and what is chosen
an array of which a row is taken, `(let ((r (vector-ref (if c m k) 1))) ..)`.
In an arm, though, a row of an array that a table, a list or a promise has,
`(if c (vector-ref m 1) (vector-ref (hash-ref h k) 1))`, is a copy, and a
warning says so where one of the two is written
(`probe/patterns-handed-3.scm`).

The same goes for a vector that a table, a list, a promise, a closure or
an array of vectors holds. A C++ container would have a copy of it, so
where the vector is written, what the container has are boxes, the handles
that closures use, and so do the names that put a vector in or take one
out:

```scheme
(define (count! h k)
  (let ((row (hash-ref h k)))
    (vector-set! row 0 (+ (vector-ref row 0) 1.0))))
```

```cpp
void count( const std::unordered_map< std::int64_t,scm2cpp::box< std::vector<double> > > & h, std::int64_t k )
{
    scm2cpp::box< std::vector<double> > row_box = h.at(k);
    std::vector<double> & row = scm2cpp::unbox (row_box);
    row[ 0 ] = (row[0]+1.0)   ;
}
```

Boxes cost an allocation and an indirection, and are there only where a
copy would give another answer. A table whose vectors are only read holds
the vectors. An array of vectors holds them too, and a name for a row is a
reference, unless a row is in two places -- `(make-vector n row)` puts one
vector everywhere, `(vector v w)` two that have names already -- or has a
name when another one takes its place. After
`(set! v w)` the two names are one vector: they are boxes if one of them is
written while the other is still read, else `v` gets a copy
(`probe/patterns-held-1.scm` to `-4.scm`, `probe/patterns-handed-1.scm`,
`probe/patterns-assigned.scm`).

What a name stands for, and what `map`, `for-each` or a loop goes through,
stays the vector, the list or the table that it was when a function called
puts another in its place: a copy, or a box where it is written, or where it
goes on after the name -- as the value of a function, in a closure, a list or
a table -- and may be.  A function that puts another into its own place, a
variable, an array or a table, runs to its end
(`probe/patterns-replaced.scm`).

A function that is itself a value, handed on or chosen by a test, takes
and gives plain vectors, and so does one that nothing in the program calls:
with `-M`, Python does. A vector that such a function puts into a table is
copied, and a warning says so if one of the two is written afterwards. A
write that would be lost, through what such a call gives back, stops the
translation; the message names the call and the vector. Write
`(vector-copy ..)` if a copy is meant. A function that takes a box gets no
C entry under `-M`.

### The array and fold layer

Every program has a set of macros without defining them --
`array-macros.scm` is the authoritative reference -- and a macro or a
function that it does define under one of their names takes that one's
place.  Storage stays
one flat vector per array and every subscript one affine expression, so
the generated C++ is the loop nest the flat kernels write by hand, and
the updating forms expand to exactly the shapes the derivation
(`--derive`) raises -- writing a sweep with them never hides the
algebra from it.

| form | meaning |
|------|---------|
| `(range-for (i n) body ...)`, `(range-for (i a b) body ...)` | loop `i = 0..n-1`, or `a..b-1`. Where the loop ends is written outside of it, here and in the next two: an `i` in `n` is not the loop's own |
| `(range-fold ((acc init) (i n)) e)` | fold; `e` yields the next `acc` |
| `(range-sum (i n) e)` | sum of `e`, an unnamed fold |
| `(with-arrays ((a (d0 d1 ...)) ...) body ...)` | declare flat arrays with their shapes: a promise, which `--derive` relies on, that each has that many elements and that an index written for an axis stays within it |
| `(array-ref a i j)`, `(array-set! a i j v)` | row-major subscript; value last, as in SRFI 25 |
| `(array-inc! a i j e)`, `(array-dec! a i j e)` | `a[i,j] += e` / `-= e` |
| `(array-inc! y e)`, `(array-dec! y e)` | elementwise `y += e` / `-= e` for a vector expression or a scalar `e` |
| `(array-mul! a i j e)`, `(array-div! a i j e)` | `a[i,j] *= e` / `/= e` |
| `(array-mul! y e)`, `(array-div! y e)` | elementwise `y *= e` / `/= e` for a vector expression or a scalar `e` (a 2-D `y` with a matrix expression or a scalar likewise); with a `(matmul a b)` the product is formed in a temporary of `y`'s shape first, and `--blas` / `--cublas` lower that product as they lower `array-set!`'s |
| `(array-sum e)` | sum of a vector expression, or of all the elements of a matrix expression |
| `(array-reduce op id e)` | the same fold under `+` `*` `min` `max` with identity `id` |
| `(array-set! s i j (array-sum (box v i j)))` | prefix box sum: `s[i,j]` gets the fold of `v` over `[0,i]x[0,j]` |
| `(array-sum (sub a lo1 hi1 ...))` | sum over the hyperrectangle -- numpy's `a[lo1:hi1, ...].sum()` |
| `(array-dot u v)` | `(array-sum (* u v))` |
| `(array-gather! dst src idx)` | `dst[i] = src[idx[i]]` -- numpy's `dst = src[idx]`; iterations independent, so `-P omp` parallelises them |
| `(array-permute! a idx)` | `a = a[idx]` in place, through a temporary |
| `(row-inc! a i e)`, `(row-dec! a i e)` | row `i` of 2-D `a`, `+= e` / `-= e`, `e` a vector expression or a scalar; with more indices, `(row-dec! a i j e)`, the fiber `a[i,j,:]` of a rank-3 `a`; `row-set!`, `row-mul!`, `row-div!` for `=`, `*=`, `/=` |
| `(col-inc! a j e)`, `(col-dec! a j e)` | column `j` of 2-D `a`, `+= e` / `-= e` (strided); `(col-dec! a j k e)`, the fiber `a[:,j,k]`; likewise `col-set!`, `col-mul!`, `col-div!` |
| `(array-set! y e)` | `y = e` for a vector expression `e`; for a 2-D `y` and a matrix expression `e`, the whole matrix (`array-inc!`/`array-dec!` likewise, and with a scalar) |
| `(array-set! g (matmul x (transpose x)))` | the Gram `g = x x'` over the rows of 2-D `x`, numpy's `x @ x.T`; expands to the upper triangle plus its mirror.  `(matmul a (transpose b))` and `(matmul a b)` are the general products |
| `(array-set! c (matmul x v))` | `c = x v` for a vector `v` -- each row's dot product |
| `(array-dec! r (matmul (transpose x) d))` | `r -= x' d` for a vector `d`, a sum of scaled rows (`array-inc!`, `array-set!` likewise); with a matrix expression `d`, `r -= d' x` row by row |
| `(array-set! g (matmul (transpose x) x))` | the Gram of the *columns*, `g = x' x`, for an `x` declared `(n p)` -- the design stored n rows of p, numpy's C order; `(array-dec! r (matmul x d))` is the matching `r -= x d`, for a vector `d` or a matrix expression `d` (the matrix residual stored n rows of T) |
| `(array-set! y (contract (k ..) (i ..) (a la ..) (b lb ..)))` | the contraction, numpy's einsum: `y[i ..] = sum over k .. of a * b`, each operand's axes labelled in order (`(x k i)` is `x` with the summed index on its first axis); `a`, `b` a declared name of any rank or an expression over such names of one shape; `array-inc!` / `array-dec!` for `+=` / `-=`.  Every `matmul` above is a two-index contraction, and this is what `--derive` writes: `(contract (i) (k1 k2) (x k1 i) (x k2 i))` is the Gram, with the operands cut either way and at any rank.  A product may have more than two operands: `(contract (i) (k1 k2) (x k1 i) (w i) (x k2 i))` is the Gram with weights, `x diag(w) x'`.  A label that both operands and `y` carry in front, unsummed, is a batch (`(contract (k) (l i j) (e l i k) (e l j k))`: one product per slab `l`) |

A *vector expression* is a declared 1-D name, `(row a j)` (array-curry
at expansion time) or `(col a j)` (the column, strided) -- with more indices, `(row a i j)` / `(col a j k)`, a fiber of a rank-3 array along its last / first axis -- a `(slice u lo hi)` or `(slice u lo hi step)` --
numpy's `u[lo:hi:step]` with the half-open interval -- `(+ - *)` over
vector expressions with scalars broadcasting, or `(scale c v)`, the
scalar multiple named as such.  A *matrix expression* is a declared
2-D name or `(+ - *)` and `(scale c m)` over such.  The expression
tree stays visible until expansion, so the derivation can act on the
algebra: `y -= coef*u` is `(array-dec! y (scale coef u))`, not a fused
primitive hiding its own structure.

A form is evaluated as numpy evaluates it: the right side is what it was
before the array on the left is given anything.  `(array-div! u (vector-ref
u 0))` divides all of `u` by one number, `(row-inc! g 1 (col g 0))` adds
the column as it stood, `(array-set! g (matmul g g))` is the square of `g`.
Where a loop would read elements that it has already written, the right side
is made in an array of its own first; `(array-inc! u (scale c v))` needs
none.  An index, or a number in an expression, is evaluated once, whatever it
calls, and so are the bounds and the vector of a `for` clause.  Two names are
taken for two arrays, as BLAS takes them.

The `matmul` forms are what the
derivation writes for the products it hoists, and what `--blas` /
`--cublas` replace by one library call each (the loop nest is the
meaning; the call is the same product from a library).

### Idioms the subset expects

- No union types: "a vector or `#f`" does not translate, and "a number or
  `#f`" gets a warning: 0 is false in C++.  Use a preallocated buffer plus a
  0/1 flag, or a number that stands for no value, -1.
- Several values are returned as a list, `(list vec num)`, taken apart by
  `car`, `cadr`, .. or `(list-ref l 1)`.  A pair whose second part is no
  list, `(cons vec num)`, does not translate, unless that is a promise or a
  function: a stream.
- A function that gives a value may have a branch without one,
  `(if (> x 0) x (display x))`: it gives something of its type there
  (`return {};`), where Scheme leaves open what.
- Loops are `do` or named `let`; a loop's non-recursive tail is `#f`
  by convention.
- Plain arrays are flat with explicit index arithmetic
  (`(+ (* i n) j)`) -- or use the array layer above, which expands to
  the same thing.
- Multiplying by `(* 1.0 n)` rather than `n` is the idiom for forcing
  a parameter to a floating type when nothing else constrains it.
- A name that spells a C++ keyword (`new`, `case`, `int` ..) is
  emitted with the suffix `_scm`: `new` becomes `new_scm`. So is one
  that spells a C library function the headers declare (`rand`,
  `time` ..) or a namespace of `omp.h` (`omp`, `ompx`), in the C++, in
  the `-M` wrapper (`scm2cpp_omp_scm`) and in its Python loader; under
  `--cuda` and `--cublas` also one of a type of CUDA's headers (`half`,
  `dim3`, `int2` ..).  A function or a variable of the top level gets the suffix
  under every name that the headers have at global scope: `gamma`,
  `index`, `close`, `std` ..; inside a function such a name is as good as
  any, and the Python loader has both, `index` and `index_scm`.  There
  a word of Python's own gets the suffix, too (`from`, `is`).  A
  function whose name std or Boost has as well (`insert`, `find`, `fill`
  ..) keeps it, and is called by `::insert(..)` where it is given more
  than numbers: C++ would take theirs, for a list or a vector.

## Tests

```console
$ raco link --user vendor/rkanren    # once, if you have not already
$ ./run-tests.sh                     # reports PASS=509 FAIL=0 (fewer without cuBLAS, cblas.h, numpy or OpenMP); exits non-zero on any failure
$ TIMEOUT=600 ./run-tests.sh -j 4 /tmp/result.txt # longer budget, four checks at a time, chosen log
$ ./run-tests.sh --only derive-lasso # the checks whose names match
$ ./run-tests.sh --quick             # the unit checks and the small programs
$ racket tools/random-programs.rkt 1-100 # not the suite: programs made at random, each compared with Racket
```

The suite's checks are the programs listed in `CASES=` and the small ones
of `probe/patterns-*.scm`, the same programs under the relational
inference, the small ones under `-P omp`, the kernels' probes in the
rounds their lines name (plain, `--derive`, `--blas`, `--cublas`,
`--cuda`, `-P omp`), the `-M` wrappers called from Python, the bindings,
and the unit tests.  Each program is translated, compiled,
run, and then **its output is compared against what the same program
prints under Racket**. All four steps
must succeed. The first three only show that the pipeline still works; the
comparison is what shows the translation still means what the Scheme means.

Scheme is the specification, so there are no expected-output files to drift out
of date. `test-oracle.rkt` supplies both halves and can be used on its own:

```console
$ racket test-oracle.rkt run bench/sqrttest.scm        # what Racket prints
$ racket test-oracle.rkt diff racket.out cpp.out       # compare two outputs
```

It evaluates the program in `racket/base`, with what the subset has beside
that: `define-macro`, the array and fold layer (`for/sum` and the like are
Racket's own there), a one-armed `(if c t)`, a `force` that accepts a bare
thunk, and a `make-promise` that takes a thunk and memoises it as
`scm2cpp.hpp` does. Racket expands the macros. Numbers are compared to a relative
tolerance (`SCM2CPP_TOL`, default `1e-5`) because C++ prints six significant
digits where Racket prints all of them -- `2.0` and `2`, or
`3.00009155413138` and `3.00009`, agree; everything else must match exactly.
A number embedded in a larger token (`beta_hat=0.000436075`) is compared as a
number, with the surrounding text matched literally.

The same suite runs on GitHub Actions (`.github/workflows/tests.yml`) on every
push and pull request, by way of the install steps above, so a break in those
instructions shows up there rather than in a reader's first ten minutes.

A case whose `main` prints nothing fails as `FAIL(no output)`: there would be
nothing to compare, and a case that compares equal to anything is the hole
this step exists to close.

Two consequences worth knowing when writing a new case. Scheme integers are
unbounded and C++ `std::int64_t` is not, so arithmetic that overflows 64 bits
(32 bits for an element of an integer array, which stays `int` unless the
array is named in an `(int64-elements name ..)` marker) makes the
two sides disagree -- by design, and the suite now says so instead of passing
(this is why the sample generators use small multipliers). And a program whose
run time is dominated by a long benchmark loop will be slow under the
interpreter, since the oracle executes the whole program.

### Binding a user's C++ template (`--binding`)

A binding file declares how a header of the user's own is seen from
Scheme: a type constructor for the inference, one entry per operation for
the code generator, a pure Scheme model of each operation, and a test.
With it, `(mat-ref m r j)` translates to `m.at(r,j)`, `m` is typed
`foo::Matrix< double >`, and the header joins the includes; the Scheme
program never mentions C++. Loading a binding executes nothing -- the
declarations are data, and the models run only inside the checking gate:

```console
$ racket binding-check.rkt -I examples/custom-template \
    examples/custom-template/foo-binding.scm
```

runs every `binding-test` twice, once in Racket over the models and once
translated against the real header, compiled and executed, and compares
the output. What the models assert about the header is thereby checked
by running both, to the same standard the derivation is held to; a
header that stores column-major while the model says row-major is caught
as a printed disagreement. `examples/custom-template/` is a complete
worked example.

### Calling the translated functions from Python (`-M`)

`-M` emits two more artifacts next to the usual pair: `NAME_capi.cpp`,
an `extern "C"` wrapper over every translated non-template function --
scalars pass through, array parameters become element pointers
-- and `NAME.py`, a ctypes loader that checks each numpy array's dtype
and size against the declared signature before handing it in. Arrays a
function mutates are mutated in place, so coefficients written by a
solver land in the caller's array:

```console
$ racket scm2cpp-file.scm -t scm2c.typ -M kernel.scm
$ g++ -O2 -std=c++17 -shared -fPIC -I. -o libkernel.so kernel_capi.cpp
$ python3 -c 'import kernel; kernel.lasso(x, beta, resid, xnorm, 0.02, 20000, 360, 40)'
```

A parameter whose extent no call site pins down comes out as a view
(`scm2cpp::span<double>`, or `cspan` where it is only read) and crosses as
a pointer. Its length, `std::int64_t X_len`, follows where the function may
ask for it: by `vector-length`, by going through the whole vector
(`vector-map`, `vector-for-each`), by copying, comparing or filling it, by
giving it a second name, or by handing it to a function that does any of
these. The loader passes it, the number of elements of the numpy array; a
caller in C has to. A kernel that gets its sizes as arguments and only
indexes keeps the plain pointer. One that a caller in the program makes
with a constant length, `(vector 1.0 2.0 3.0)`, is a
`std::array<double,N>`: it crosses as a pointer alone, and the loader takes
arrays of that length only. A kernel written to be called from outside,
with no `main` of its own, therefore needs no annotation to be exposed --
see `examples/kernel-only/`. Functions whose signature still does not
cross -- unions, closures, lists -- are skipped and named in a comment
rather than silently. On the
worked example the kernel called this way agrees with scikit-learn's
Lasso to 5e-11.

With `-P omp` the arrays of one call are taken to be different ones,
unless the program itself calls the function with one array for two
parameters: a loop that writes the one and reads the other runs on
threads. Do not pass one numpy array for both, or two that overlap.

## Verifying the inference against Typed Racket

The Hindley-Milner pass and the emitter are one implementation; a bug
there produces wrong C++ with no independent witness. `verify-tr.rkt`
turns the inferred types into Typed Racket annotations, writes the
program out as a `typed/racket` module, and lets a second, unrelated
type checker read it:

```console
$ racket verify-tr.rkt prog.scm
OK: Typed Racket agrees (Real level)
```

The check runs at the Real level of the numeric tower, deliberately.
Typed Racket types `(* 2.5 i)` as `Real`, not `Flonum`, and it is right:
Racket's exact zero survives multiplication by a float, so the Flonum
level genuinely does not describe the program's Racket semantics. What
is verified is the structure -- what is a function and what it takes,
what is a vector and of what, where a value is discarded -- and the
int-against-double decision stays with the inference pass, which the
C++ needs it from. A binding pair misread as an application, an argument
list of the wrong length, a scalar where a vector was meant: Typed
Racket rejects all of these outright, which is precisely the class of
front-end bug that once slipped through.

Of the 37 programs in the suite's `CASES=`, 36 check, under either
inference (Hindley-Milner, the default, or `SCM2CPP_RELATIONAL=1`, whose
types Hindley-Milner realises).  The one that does not uses delayed
streams, which have no ground Typed Racket rendering here and are
declared out of scope.  (`--keep` keeps
the generated module beside the source for inspection.)  Hash tables
are rendered as `Mutable-HashTable` -- a `hash-ref` default is handed
over as a thunk, the only failure result Typed Racket types -- and
`memo-call` / `memo-range` have shims, the table keyed by a string as
the C++ keys it by the key's bytes.

## The runtime header

`scm2cpp.hpp` can also be used on its own, without the translator. It gives
Lisp operators over the usual C++ containers, so that `car`, `cdr`, `cons` and
`list-ref` apply to

    scm2cpp::list    std::vector    std::list    std::array    boost::fusion::list

with `std::pair` treated as a cons cell; `append`, `length` and `reverse` take
a `scm2cpp::list` or a `boost::fusion::list`. `eq?`, `eqv?`, `equal?`, `quote`
and the symbol operations are provided as well. `eq?` compares numbers by their
values, whatever their types, and other things by where they are; a vector
is where its elements are, so that a view of it is the same vector, and a list
is where its first element is:

```cpp
template<typename A, typename B> bool one_thing(const A & x, const B & y){
  if constexpr (number_type<A>::value && number_type<B>::value) return x == y;
  else if constexpr (vector_type<A>::value && vector_type<B>::value)
    return static_cast<const void*>(x.data()) == static_cast<const void*>(y.data());
  else if constexpr (uniform_list_type<A>::value && uniform_list_type<B>::value)
    return static_cast<const void*>(x.begin().p) == static_cast<const void*>(y.begin().p);
  else return static_cast<const void*>(std::addressof(x)) == static_cast<const void*>(std::addressof(y));}
```

`scm2cpp::list<T>` is a chain of nodes that are never written, each with a count
of what has it (`std::shared_ptr`).  `cons` and `cdr` of one share the nodes;
those of a vector, an array or a `std::list` copy the elements into a new
one.  A copy of a list is a pointer and the length, so passing it by value
costs next to nothing, and it may go to several threads.

A numeric program gets a smaller header still. When the generated text
stays inside the numeric subset -- no closures, no lists, no promises --
the translator defines `SCM2CPP_MINIMAL`, and the header is then std-only
and compiles with no boost include at all, which is what lets nvcc take
it.

See `usage.cpp`, `list-test.cpp` and `equal-test.cpp` for worked examples.
