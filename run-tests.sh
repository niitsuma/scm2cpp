#!/bin/bash
# Regression suite. Each program is translated, the result is compiled, the
# executable is run, and its output is compared against what the same program
# prints under Racket; a case passes only if all four succeed.
#
# The comparison is what makes this a test of correctness rather than of
# survival: translating and compiling only shows the pipeline still works.
# Scheme is the specification, so there are no expected-output files to keep
# in step -- test-oracle.rkt runs the case and diffs the two outputs, with
# numbers compared to a tolerance because C++ prints six significant digits
# where Racket prints all of them.
#
# The default inference is Hindley-Milner; SCM2CPP_RELATIONAL=1 selects the
# relational route. Both need rkanren -- cKanren's constraint framework
# over the recursive miniKanren core -- which is bundled in vendor/: if the
# caller has not pointed PLTCOLLECTS somewhere and no rkanren collection is
# registered, fall back to the bundled copy, so the suite runs from a fresh
# clone with no setup.
cd "$(dirname "$0")" || exit 1
if [ -z "${PLTCOLLECTS:-}" ] &&
   ! racket -e '(require (only-in rkanren nullo never-pairo))' >/dev/null 2>&1; then
    PLTCOLLECTS="$PWD/vendor:"
fi
: "${PLTCOLLECTS:=}"
export PLTCOLLECTS
TIMEOUT=${TIMEOUT:-300}
# --quick: the unit checks and the probes of small programs only, the
# translator's forms without the kernels and the packages.  This is what
# tools/hooks/pre-commit runs; it does not replace the full suite.
# --part 1 | --part 2: one half of the full suite, for the two CI jobs
# that run side by side (.github/workflows/tests.yml).  1 is the unit
# checks, every case under the default inference, the -P omp round and
# the range folds (whose checks read the default round's logs); 2 is the
# relational round, the kernels, the packages and the bindings.  Every
# check is in exactly one of them; with no option both run.
QUICK=; PART=
case "${1:-}" in
    --quick) QUICK=1; shift;;
    --part) PART=${2:-}; shift 2
            case $PART in 1|2) ;; *) echo "run-tests.sh: --part takes 1 or 2" >&2; exit 2;; esac;;
esac
OUT=${1:-/tmp/scm2cpp-testresult.txt}
: > "$OUT"

# C++17 is the floor for generated code: the closure and optional types
# are std::function and std::optional now, CUDA has compiled C++17 in
# device code since CUDA 11, and Boost.Math (which the full runtime
# drags in) has required C++14 since 1.82 anyway.  Deprecations are
# errors here so that a construct removed from a later standard cannot
# sit in scm2cpp.hpp unnoticed -- std::auto_ptr did exactly that,
# compiling only because libstdc++ still ships it as an extension.
# Override to check another level:  CXXSTD=c++20 ./run-tests.sh
#
# No fused multiply-add: Racket rounds after the product and again after
# the sum, and g++ contracts the two wherever the target has FMA.  Where
# that is the compiler's default (the x86-64-v3 packages of Ubuntu 26.04)
# an iteration stops at another count -- svr-smo at 45 instead of 51 --
# with nothing wrong in the translation.
: "${CXXSTD:=c++17}"
CXXFLAGS="-O2 -ffp-contract=off -std=$CXXSTD -Werror=deprecated-declarations -I. -include boost/operators.hpp -include boost/optional.hpp"

CASES="
test-scm-code/car-test.scm
test-scm-code/comp-test.scm
test-scm-code/delay-test.scm
test-scm-code/stream-test.scm
test-scm2cpp/fact.scm
bench/psumnaive.scm
bench/psumfast.scm
bench/integnaive.scm
bench/integfast.scm
bench/integdata.scm
bench/prefixsum1d.scm
bench/integ3d.scm
bench/integrect.scm
examples/tfs-lasso.scm
bench/sqrttest.scm
bench/nlet.scm
bench/fft.scm
bench/listtest.scm
bench/constest.scm
long2/defdef2.scm
long2/defdef3.scm
probe/letrec.scm
probe/cxx-keywords.scm
probe/higher-order.scm
probe/thunk-arg.scm
probe/global-set.scm
probe/unary-ops.scm
probe/vector-literal.scm
probe/promise-vector.scm
probe/promise-table.scm
probe/hash-memo.scm
probe/memo-call.scm
probe/fib.scm
probe/alias-binding.scm
probe/capture-const.scm
probe/array-fold.scm
probe/matmul.scm
probe/range-fold.scm
probe/range-fold-spellings.scm
probe/let-widen.scm
probe/row-binding.scm
probe/row-index.scm
probe/do-multi.scm
probe/do-nest.scm
probe/let-rebind.scm
probe/forms-misc.scm
probe/forms-more.scm
probe/strings-chars.scm
probe/case-quasi.scm
probe/traversals.scm
probe/own-builtins.scm
probe/closure-state.scm
"
# Small programs, one form each, gathered into a file per subject; every
# program prints its name before its values.
PATTERNS=$(ls probe/patterns-*.scm)
FORMS="probe/do-multi.scm probe/do-nest.scm probe/let-rebind.scm
probe/forms-misc.scm probe/forms-more.scm"
if [ -n "$QUICK" ]; then CASES="$FORMS $PATTERNS"; else CASES="$CASES $PATTERNS"; fi

work=${SCM2CPP_WORK:-/tmp/scm2cpp-t}
rm -rf "$work"; mkdir -p "$work"
pass=0; fail=0

if [ "$PART" != 2 ]; then   # the unit checks, to the matching fi
# Analysis unit checks run before the translation cases: they need no
# compiler and fail fast if an analysis regressed.
if racket test-liveness.rkt >"$work/liveness.log" 2>&1; then
    echo "PASS liveness-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(liveness-unit)   $(tail -1 "$work/liveness.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-incremental.rkt >"$work/incremental.log" 2>&1; then
    echo "PASS incremental-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(incremental-unit)   $(tail -1 "$work/incremental.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-internalize.rkt >"$work/internalize.log" 2>&1; then
    echo "PASS internalize-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(internalize-unit)   $(tail -1 "$work/internalize.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-precompute.rkt >"$work/precompute.log" 2>&1; then
    echo "PASS precompute-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(precompute-unit)   $(tail -1 "$work/precompute.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-normalize.rkt >"$work/normalize.log" 2>&1; then
    echo "PASS normalize-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(normalize-unit)   $(tail -1 "$work/normalize.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-lagsum.rkt >"$work/lagsum.log" 2>&1; then
    echo "PASS lagsum-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(lagsum-unit)   $(tail -1 "$work/lagsum.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-derive.rkt >"$work/derive.log" 2>&1; then
    echo "PASS derive-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(derive-unit)   $(tail -1 "$work/derive.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-contract.rkt >"$work/contract.log" 2>&1; then
    echo "PASS contract-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(contract-unit)   $(tail -1 "$work/contract.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-cost.rkt >"$work/cost.log" 2>&1; then
    echo "PASS cost-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(cost-unit)   $(tail -1 "$work/cost.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
if racket test-raise.rkt >"$work/raise.log" 2>&1; then
    echo "PASS raise-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(raise-unit)   $(tail -1 "$work/raise.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
# The relational inferencer runs both ways, so the check does too: the types
# it derives forwards, and the terms it produces from a type backwards.
# (Minutes of search, so not under --quick.)
if [ -n "$QUICK" ]; then
    :
elif racket test-rel-infer.rkt >"$work/rel-infer.log" 2>&1; then
    echo "PASS rel-infer-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(rel-infer-unit)   $(tail -1 "$work/rel-infer.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
# The inventory (FILES.md, FILES.ja.md) against the tree: every module
# has a row, and each row's requires column is what the module requires.
if racket test-files-doc.rkt >"$work/files-doc.log" 2>&1; then
    echo "PASS files-doc" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(files-doc)   $(tail -1 "$work/files-doc.log")" | tee -a "$OUT"; fail=$((fail+1))
fi
# The examples that were comments in scm2cpp-match.scm are its test
# submodule now (sexp-free-var, the Newton sqrt program, an annotated
# one-liner); a translation never instantiates it.
if raco test scm2cpp-match.scm >"$work/match.log" 2>&1; then
    echo "PASS match-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(match-unit)   $(grep -m1 -A3 '^FAILURE' "$work/match.log" | tail -1)" | tee -a "$OUT"; fail=$((fail+1))
fi
# The Racket-interface manual (scribblings/scm2cpp.scrbl) evaluates its
# examples when it is built, and a checked value that differs fails the
# build; building it is the test of read-source-forms and friends.
if [ -n "$QUICK" ]; then
    :
elif ! racket -l racket/base -l scribble/manual -e '(void)' >/dev/null 2>&1; then
    echo "SKIP doc-unit (no scribble; a minimal Racket)" | tee -a "$OUT"
elif raco scribble --dest "$work/doc" scribblings/scm2cpp.scrbl >"$work/doc.log" 2>&1 \
   && [ -s "$work/doc/scm2cpp.html" ]; then
    echo "PASS doc-unit" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(doc-unit)   $(grep -m1 -A2 'check failed' "$work/doc.log" | tr '\n' ' ')" | tee -a "$OUT"; fail=$((fail+1))
fi
fi   # the unit checks
# the cases are translated from copies, so what a case includes is
# copied beside them at the same relative path (tfs-lasso.scm includes
# kernel-only/soft-threshold.scm; hash-memo.scm and fib.scm include
# define-memo.scm)
mkdir -p "$work/kernel-only"
cp examples/kernel-only/soft-threshold.scm "$work/kernel-only/"
cp probe/define-memo.scm "$work/"
# One case: translate, compile, run, and compare with the oracle.  $sfx
# names the round in the labels and work files, $infer is passed to the
# translator, $ccflags to the compiler.
run_case() {
    local src=$1 sfx=$2 infer=$3 ccflags=${4:-} base log why
    [ -f "$src" ] || return
    base=$(basename "$src" .scm)$sfx
    cp "$src" "$work/$base.scm"
    log=$work/$base.log

    if ! timeout "$TIMEOUT" racket scm2cpp-file.scm $infer -t scm2c.typ "$work/$base.scm" >"$log" 2>&1; then
        why=$(grep -vE 'dconf|^$' "$log" | grep -m1 -E ':|break')
        echo "FAIL(translate) $base   ${why:0:80}" | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    if ! g++ $CXXFLAGS $ccflags -o "$work/$base.exe" "$work/$base.cpp" >"$work/$base.cc.log" 2>&1; then
        why=$(grep -m1 'error' "$work/$base.cc.log")
        echo "FAIL(compile) $base   ${why:0:80}" | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    if ! timeout 120 "$work/$base.exe" >"$work/$base.out" 2>&1; then
        echo "FAIL(run) $base" | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    # The oracle: the same program under Racket. A case that prints nothing
    # would compare equal to anything, so that counts as a failure -- it is
    # the hole this step exists to close.
    if ! timeout "$TIMEOUT" racket test-oracle.rkt run "$src" \
            >"$work/$base.racket" 2>"$work/$base.racket.log"; then
        why=$(grep -vE 'dconf|^$' "$work/$base.racket.log" | head -1)
        echo "FAIL(oracle) $base   ${why:0:80}" | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    if [ ! -s "$work/$base.racket" ]; then
        echo "FAIL(no output) $base   nothing to compare; make main print its result" \
            | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    if ! why=$(racket test-oracle.rkt diff "$work/$base.racket" "$work/$base.out"); then
        echo "FAIL(differs) $base   ${why:0:90}" | tee -a "$OUT"; fail=$((fail+1)); return
    fi
    echo "PASS $base   output=$(head -c 40 "$work/$base.out" | tr '\n' ' ')" | tee -a "$OUT"
    pass=$((pass+1))
}
if [ "$PART" != 2 ]; then
    for src in $CASES; do
        run_case "$src" "" ""
    done
fi
# The relational inference again on the cases it settles, so that a
# change to it (or to a form both inferences must type -- memo-call,
# hash tables, promises, closures) is tested even though the default
# is Hindley-Milner.  The gate's verdict is on stderr ("relational:
# typed" or refused); a refused program is typed by Hindley-Milner, so
# the round checks that the route translates every case correctly.
# Skipped when the whole suite already runs relational.
if [ -z "${SCM2CPP_RELATIONAL:-}" ] && [ -z "$QUICK" ] && [ "$PART" != 1 ]; then
    for src in $CASES; do
        run_case "$src" "-rel" "--inference relational"
    done
fi
if [ "$PART" != 2 ]; then   # -P omp and the range folds, to the matching fi
# The same forms under -P omp, on threads.  The loop patterns are the
# test of the dependence analysis: a loop whose iterations read what
# others write -- through a call, a second name, a global, an index two
# iterations share -- must stay serial, and SCM2CPP_OMP_MIN=1 puts every
# loop it accepts on the threads.  The other files keep the default
# threshold: a parallel sum rounds in another order, and one program
# compares a sum with ==.
if echo 'int main(){return 0;}' | g++ -fopenmp -x c++ - -o /dev/null >/dev/null 2>&1; then
    for src in $FORMS $PATTERNS; do
        case $src in
            *patterns-loops*) SCM2CPP_OMP_MIN=1 OMP_NUM_THREADS=4 OMP_DYNAMIC=false \
                                  run_case "$src" "-omp" "-P omp" "-fopenmp";;
            *) OMP_NUM_THREADS=4 run_case "$src" "-omp" "-P omp" "-fopenmp";;
        esac
    done
    # and it must not refuse everything: these have a loop to run in parallel
    np=$(cat "$work"/patterns-loops-*-omp.hpp 2>/dev/null | grep -c '#pragma omp parallel for')
    if [ "$np" -ge 10 ]; then
        echo "PASS loops-omp-directives   $np" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(loops-omp-directives) $np loops annotated, expected at least 10" | tee -a "$OUT"; fail=$((fail+1))
    fi
else
    echo "SKIP patterns-*-omp (no OpenMP)" | tee -a "$OUT"
fi
# and / or that may give a number or #f have no C++ type to give it in
# (C++ gives a bool, and 0 is false there): the translator must say so.
# With a number in every case, (or (and (> a 5) a) b), they become an if.
printf '%s\n' '(define (g a b) (and (> a b) (* a 1)))' \
               '(define (h x b) (if (or b x) 1 (+ x 1)))' \
               '(define (main) (display (if (g 9 3) 1 0)) (display (h 3 (> 1 2))) (newline) 0)' >"$work/number-truth.scm"
if racket scm2cpp-file.scm -t scm2c.typ "$work/number-truth.scm" >"$work/number-truth.log" 2>&1 \
   && grep -qF 'warning: (and ..) has the number (* a 1) as an operand' "$work/number-truth.log" \
   && grep -qF 'warning: (or ..) has the number x as an operand' "$work/number-truth.log"; then
    echo "PASS number-truth-warning" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(number-truth-warning) no warning for a number in and / or" | tee -a "$OUT"; fail=$((fail+1))
fi
# A program that needs only the small helpers keeps the minimal runtime.
printf '%s\n' '(define (g v) (vector-ref v 0))' \
    '(define (f a b) (+ (modulo a b) (expt a b) (if (integer? a) 1 0) (g (vector 1 2)) (/ (+ a b) (* a b))))' \
    '(define (main) (display (f 7 3)) (newline) 0)' >"$work/helpers.scm"
if racket scm2cpp-file.scm -t scm2c.typ "$work/helpers.scm" >"$work/helpers.log" 2>&1 \
   && grep -q '^#define SCM2CPP_MINIMAL' "$work/helpers.hpp" \
   && [ "$(grep -oE 'scm2cpp::(modulo|div|expt|is_integer|lv)\b' "$work/helpers.hpp" | sort -u | wc -l)" = 5 ]; then
    echo "PASS helpers-minimal" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(helpers-minimal) a helper pulled in the full runtime" | tee -a "$OUT"; fail=$((fail+1))
fi
if [ -n "$QUICK" ]; then
    echo "---- quick PASS=$pass FAIL=$fail" | tee -a "$OUT"
    [ "$fail" -eq 0 ] || exit 1
    exit 0
fi
# The range folds (rewrite-rangefold.scm), on by default: probe/range-
# fold.scm's folds -- for*/sum over a vector of vectors, for/sum+ under
# a componentwise add, a rank-3 fold in place, a kernel called from a
# loop, a moving average whose window bounds are expressions and one
# over (in-range w) at an offset minus the counter -- become reads of
# tables formed before their loops, guarded by the loops' counts (two
# calls of BOXES fail the guard).  The default run above must name each
# array ("range-fold: NAME rank K"), --plain none, and both outputs must
# be the oracle's.  DRIFT writes its array in the loop and must not be
# named.
run_case probe/range-fold.scm "-plain" "--plain"
if [ -f "$work/range-fold.log" ] && [ -f "$work/range-fold-plain.log" ]; then
    rf=$(grep -c '^range-fold: ' "$work/range-fold.log")
    rp=$(grep -c '^range-fold: ' "$work/range-fold-plain.log")
    if [ "$rf" = 6 ] && [ "$rp" = 0 ]; then
        echo "PASS range-fold-tables" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(range-fold-tables) $rf folds rewritten (expected 6), $rp under --plain" | tee -a "$OUT"; fail=$((fail+1))
    fi
fi
# probe/range-fold-spellings.scm: the same folds spelled other ways --
# rows read in place, the loops in the other order with the add's
# operands swapped, a program's own macro over for*/sum, a hand-written
# do over a window, sums of sums (nested do loops each with its own
# accumulator, and a macro of any rank over nested for/sum at rank 2 and
# 3) -- are raised to the one sum form and become table reads (seven
# "range-fold: " lines), none under --plain; DIAGONAL, one counter for two axes, and TRIANGLE, an
# inner range that depends on the outer counter, stay loops.  Both
# outputs must be the oracle's.
run_case probe/range-fold-spellings.scm "-plain" "--plain"
# The same two under -P omp (compiled without -fopenmp, so the
# directives are inert): the tables' nested fills must take the table's
# element type there too -- a double table's rows came out as
# std::vector<std::int64_t>, which does not convert.
run_case probe/range-fold.scm "-omp" "-P omp"
# probe/shared-rows.scm writes into rows that (make-vector n row) made
# one vector in Scheme, and hands the array to a function that puts it
# into a slot of an array of arrays, so the rows are copies in C++: not
# an oracle case (the outputs differ by design), but the translator must
# say so.  (An array that stays in its function, goes to functions that
# read, write, capture, hand it on or hand it back, or comes back from
# the function that made it, gets shared rows: probe/patterns-shared.scm.)
cp probe/shared-rows.scm "$work/shared-rows.scm"
if racket scm2cpp-file.scm -t scm2c.typ "$work/shared-rows.scm" >"$work/shared-rows.log" 2>&1 \
   && grep -q 'warning: the rows of g come from (make-vector n' "$work/shared-rows.log"; then
    echo "PASS shared-rows-warning" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(shared-rows-warning) no warning for rows shared by make-vector" | tee -a "$OUT"; fail=$((fail+1))
fi
# The device back ends, built for the host: -P gpu (OpenMP target, run
# with OMP_TARGET_OFFLOAD=DISABLED), -P acc (OpenACC, ACC_DEVICE_TYPE=host)
# and -P thrust (Thrust's host system; its headers come with the CUDA
# toolkit, THRUST_INC names another place).  probe/device-modes.scm
# against the Racket oracle; a back end the compiler lacks is skipped.
THRUST_INC=${THRUST_INC:-}
if [ -z "$THRUST_INC" ]; then
    for d in "${CUDA_HOME:-/nonexistent}/include" /opt/cuda/include /usr/local/cuda/include /usr/include; do
        [ -f "$d/thrust/reduce.h" ] && THRUST_INC=$d && break
    done
fi
for dm in gpu acc thrust; do
    case $dm in
        gpu) dflag="-fopenmp";;
        acc) dflag="-fopenacc";;
        thrust) dflag="-DTHRUST_DEVICE_SYSTEM=THRUST_DEVICE_SYSTEM_CPP -I$THRUST_INC";;
    esac
    if { [ $dm = thrust ] && [ -z "$THRUST_INC" ]; } \
       || ! echo 'int main(){return 0;}' | g++ $dflag -x c++ - -o /dev/null >/dev/null 2>&1; then
        echo "SKIP device-modes-$dm (the compiler has no such back end)" | tee -a "$OUT"; continue
    fi
    mkdir -p "$work/dm-$dm"; cp probe/device-modes.scm "$work/dm-$dm/"
    if timeout "$TIMEOUT" racket test-oracle.rkt run probe/device-modes.scm >"$work/dm-$dm/racket.out" 2>"$work/dm-$dm/oracle.log" \
       && SCM2CPP_OMP_MIN=1 timeout "$TIMEOUT" racket scm2cpp-file.scm -P $dm -t scm2c.typ "$work/dm-$dm/device-modes.scm" >"$work/dm-$dm/translate.log" 2>&1 \
       && g++ $CXXFLAGS $dflag -o "$work/dm-$dm/device-modes.exe" "$work/dm-$dm/device-modes.cpp" >"$work/dm-$dm/cc.log" 2>&1 \
       && OMP_TARGET_OFFLOAD=DISABLED ACC_DEVICE_TYPE=host timeout "$TIMEOUT" "$work/dm-$dm/device-modes.exe" >"$work/dm-$dm/cxx.out" 2>&1 \
       && racket test-oracle.rkt diff "$work/dm-$dm/racket.out" "$work/dm-$dm/cxx.out" >"$work/dm-$dm/diff.log" 2>&1 \
       && { [ $dm != thrust ] || grep -q 'thrust::inclusive_scan' "$work/dm-$dm/device-modes.hpp"; }; then
        echo "PASS device-modes-$dm" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(device-modes-$dm)   $(tail -1 "$work/dm-$dm/diff.log" 2>/dev/null | cut -c1-120)" | tee -a "$OUT"; fail=$((fail+1))
    fi
done
run_case probe/range-fold-spellings.scm "-omp" "-P omp"
if [ -f "$work/range-fold-spellings.log" ] && [ -f "$work/range-fold-spellings-plain.log" ]; then
    rf=$(grep -c '^range-fold: ' "$work/range-fold-spellings.log")
    rp=$(grep -c '^range-fold: ' "$work/range-fold-spellings-plain.log")
    if [ "$rf" = 7 ] && [ "$rp" = 0 ]; then
        echo "PASS range-fold-spellings" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(range-fold-spellings) $rf folds rewritten (expected 7), $rp under --plain" | tee -a "$OUT"; fail=$((fail+1))
    fi
fi
# A form the macro expander refuses stops the expansion; the translator
# must stop with the expander's message, not go on with the part of the
# program that came before it (an if with one arm, after a for/sum that
# brings the macro layer in).
printf '%s\n' '(define (f v n) (for/sum ((e (in-vector v 0 n))) e))' \
               '(define (g a) (if (> a 0) (display "pos")))' \
               '(define (main) (display (f (vector 1 2 3) 3)) (newline))' >"$work/one-arm.scm"
if ! timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ "$work/one-arm.scm" >"$work/one-arm.log" 2>&1 \
   && grep -q 'macro expansion failed: .*if: missing an "else" expression' "$work/one-arm.log" \
   && [ ! -f "$work/one-arm.hpp" ]; then
    echo "PASS expansion-error" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(expansion-error)   a refused form did not stop the translation" | tee -a "$OUT"; fail=$((fail+1))
fi
fi   # -P omp and the range folds
if [ "$PART" = 1 ]; then
    echo "---- part 1 PASS=$pass FAIL=$fail" | tee -a "$OUT"
    [ "$fail" -eq 0 ] || exit 1
    exit 0
fi
# The derivation (--derive): the derive-* probes include the plain
# residual-form kernels (lasso, elastic net, multi-task), whose bodies
# declare their array shapes.  Translated as is and translated with
# --derive each must print the same numbers as the Racket oracle, and
# the derivation must have fired (the log on stderr names the function
# and the rules).  The probes include their kernels by a relative
# path, so the copy mirrors the tree.  Where a CBLAS header is
# installed, a third round translates with --derive --blas, must emit
# the binding's Gram call (scm2cpp::blas_gram, one dsyrk) in place of
# the loop nest, and links the BLAS; where a CUDA toolchain with
# cuBLAS and a device are present, a fourth does the same with
# --cublas.  probe/matmul.scm, the plain case of the whole-array
# products (every matmul shape the lowering knows), is translated
# with --blas and --cublas in the same rounds.  probe/auto-lasso.scm
# (lasso-auto.scm: the Gram route or the residual route by n > p, the
# products written as matmul forms by hand) is translated plainly,
# with --blas and with --cublas but never with --derive, which would
# make both routes the Gram route; the two blas rounds must find the
# Gram call as the derived kernels' do.  The derivation emits its own
# such branch: the derived body runs under (if (< p n) ..) with the
# sweep as written in the else branch, and probe/derive-lasso-wide.scm
# (p > n) checks that branch in the derived translations, and
# probe/derive-lasso-inc.scm the increment (r = X beta - y, r += ..),
# which differences like the decrement with the memo moved the other
# way, and probe/derive-lasso-col.scm the design stored n rows of p
# (numpy's C order), whose sweeps walk columns: the same derivation
# with the transposes on the other side (X'X by one dsyrk, X'r, r -= X d).
# probe/derive-mt-col.scm is the multi-task kernel with every matrix
# stored that way (the residual n rows of ntask, updated a column at
# a time): memo R'X, Gram X'X, restore R -= X (W - W0) by one dgemm.
# probe/derive-lasso-design.scm is lasso-design.scm, the kernel behind the
# package's DerivedLasso: X in C order, the residual and the column
# norms taken inside; the derivation must fold the norms into the
# Gram diagonal (the merge rule) and still print derive-lasso's digits.
# probe/derive-mt3.scm is the multi-task kernel at rank 3 (the tasks a
# grid, every array stored the numpy way): the residual is updated one
# fiber at a time, the memo is nb x nt x p, and the products stand in
# nested scopes that flatten the rank-3 names to matrices (R'X by one
# dgemm, R -= X (W - W0) by another).  probe/derive-mt-mixed.scm has X
# p rows of n and the residual n rows of ntask -- a row of one against
# a column of the other, the memo a product with both operands
# transposed: the derivation writes contractions, so this is one dgemm
# with both flags set, which no matmul form could spell.
# probe/derive-invariant.scm: a loop that gathers columns of X and Z
# (never written in it) and forms Xk'Xk, Xk'Zk, Xk'y and X'Z every
# round; --derive (rewrite-invariant.scm) forms X'X, X'Z and X'y once
# and gathers each round's products from them, the fills dropped
# (`invariant` in the log), and must leave DRIFT, which writes X,
# alone.  CUBE gathers two axes of a rank-3 array and ROWS gathers
# rows (tables X3'y and X X'); MEMO-ROUNDS has its pure calls memoised
# by the values their gathered arguments depend on (`memo` in the log,
# memo-call, scm2cpp.hpp's memo_get).
# probe/derive-svm.scm and derive-svm-wide.scm: the linear SVM by dual
# coordinate descent in primal form (svm-kernel.scm); --derive hoists
# the kernel matrix X X' and memoises x_i . w -- the kernel-form
# solver -- under (if (< n p) ..), the guard the other way round from
# the lasso's; the wide probe runs that branch.  probe/svm-dual.scm is
# the hand-written kernel form on the same data, plain only.
# probe/svm-liblinear.scm is liblinear's solver whole (random order,
# shrinking by index swaps), plain and with --derive, which must leave
# it alone: its point index is let-bound, not a loop coordinate.
# probe/svm-smo.scm is libsvm's SMO solver whole (svm-smo.scm), plain.
# probe/logistic-l1.scm is liblinear's L1 logistic regression whole
# (logistic-l1.scm, exp and log included), plain.
# probe/svr-liblinear.scm and svr-smo.scm are the epsilon-SVRs, liblinear's
# linear one and libsvm's through the SMO of svm-smo.scm, plain.
# probe/derive-nmf-half.scm is NMF's half step written with the residual
# (nmf-cd.scm); --derive memoises R HT over HT'HT and distributes the
# residual fill through it, so R is never formed (scikit-learn's
# XHt - W HHt).  probe/dbscan.scm is DBSCAN by tiled products, plain.
# probe/graphical-lasso.scm and kmeans.scm are scikit-learn's algorithms
# with hand-written products, plain and --blas (no derivation);
# probe/ransac.scm is RANSAC over given subsets, plain.  probe/sgd.scm
# (SGD, both default set-ups) and lars.scm (least angle regression,
# "lar" and "lasso") are plain; omp.scm (matching pursuit over the Gram)
# is plain, --blas and -P omp (its function omp is emitted omp_scm: under
# OpenMP the runtime includes omp.h, which declares a namespace omp from
# GCC 16 on).  probe/lbfgs.scm is scipy's L-BFGS-B as
# scikit-learn runs it (lbfgs.scm, More-Thuente search, one entry bounded
# below) under its logistic and Huber objectives, plain and --blas.
# probe/gmm.scm (EM with full covariances), fastica.scm (the parallel
# FastICA) and pca.scm (the covariance's eigenvectors by
# sym-eigen.scm) are scikit-learn's, plain and --blas.  probe/ard.scm
# (ARDRegression, the kept Gram formed each iteration and hoisted) is
# plain, --blas and --derive (which must hoist HOIST 0's Gram, X'X once:
# `invariant` in the log); svm-l1.scm (liblinear's solve_l1r_l2_svc) plain.
# probe/theilsen.scm (Theil-Sen over given subsets, the spatial median)
# is plain.  With a device, probe/cuda-loops.scm (kernels without
# products) and the fastica, gmm, pca and lbfgs probes also run --cuda:
# compiled by nvcc, SCM2CPP_CUDA_MIN=1 so that every parallel loop runs
# on the device, against the same oracle.  probe/select.scm (f_regression for two targets, f_classif,
# RFE around ridge with the Cholesky factor downdated, the bare Gram
# products) is plain and --blas.  probe/svd.scm (sym-svd.scm, the thin
# SVD by one-sided Jacobi) is plain and --blas, where the call is
# LAPACK's dgesdd (lower-library-calls; sym-eigen.scm likewise becomes
# dsyevd in the pca, ard and fastica --blas rounds).  probe/ridge-gcv.scm
# (RidgeCV's leave-one-out errors over a tall design's Xc'Xc and a wide
# one's Xc Xc') is plain and --blas.  probe/kernel-pca.scm (KernelPCA's
# kernels, centring, the dense route -- dsyevr under --blas -- subspace
# iteration and the linear kernel through Xc'Xc) is plain, --blas and
# -P omp (whose sym-eigen-top is a function template under --blas: the
# directive's loop must take g++'s canonical increment there).
# probe/lda.scm (the moments, Sw from X'X, the svd solver's eigenproblem
# -- dsyevd -- and the eigen solver's generalized one -- dsygvd) is
# plain, --blas and -P omp.  probe/pls.scm (PLS and CCA over the
# cross products: both deflations, mode B's pinv from dsyevd, the SVD of
# Cxy by dgesdd) is plain, --blas and -P omp.  probe/truncated-svd.scm (TruncatedSVD over
# X'X and X X' -- dsyevr -- and gram.scm's gram-ridge-solve -- dposv)
# is plain, --blas and -P omp.  probe/fa.scm (FactorAnalysis over the
# covariance: each iteration's leading eigenpairs -- dsyevr -- and
# scikit-learn's updates) and probe/linreg.scm (least squares from the
# Gram, guarded by the scaled Gram's condition -- dsyevd -- and the
# singular values and rank behind it) are plain, --blas and -P omp.
# probe/quantile.scm (quantile regression by the Frisch-Newton interior
# point method: each iteration's weighted Gram -- dsyrk -- and Cholesky
# solves -- dposv -- with an L1 penalty as rows, a design the Cholesky
# refuses, and the vertex's square solve by Gaussian elimination) is
# plain, --blas and -P omp.
# probe/sparse.scm (A'A from CSR and CSC in blocks of rows, A A', and
# the sparse-dense products A B and A' C) is plain and -P omp; its row
# pointers are int64 (int64-elements), checked in the signature.
# probe/dtw.scm (dynamic time warping: the cost matrix whole and packed
# over a window, the warp path, the window of the multi-grid solver;
# each line is what the dtw of the darts library gives) is plain.
# probe/changepoint.scm (change points under the least-squares cost:
# the segmentation of least penalised cost and binary segmentation, the
# cost written as sums over the segment) is plain and "tables": -I y,r
# must turn the five sums into reads of running-sum tables formed
# before the searches ("range-fold: " five times, none without -I: the
# searches' loops do not count their trips), and print the same.
mkdir -p "$work/dl/examples/kernel-only" "$work/dl/probe"
cp examples/kernel-only/lasso-kernel.scm examples/kernel-only/enet-kernel.scm \
   examples/kernel-only/mt-kernel.scm examples/kernel-only/soft-threshold.scm \
   examples/kernel-only/lasso-cov.scm examples/kernel-only/lasso-auto.scm \
   examples/kernel-only/lasso-design.scm examples/kernel-only/mt3-kernel.scm \
   examples/kernel-only/svm-kernel.scm examples/kernel-only/svm-dual.scm \
   examples/kernel-only/svm-liblinear.scm examples/kernel-only/svm-smo.scm \
   examples/kernel-only/logistic-l1.scm examples/kernel-only/svr-liblinear.scm \
   examples/kernel-only/nmf-cd.scm examples/kernel-only/dbscan.scm \
   examples/kernel-only/graphical-lasso.scm examples/kernel-only/kmeans.scm \
   examples/kernel-only/ransac.scm examples/kernel-only/sgd.scm \
   examples/kernel-only/omp.scm examples/kernel-only/lars.scm \
   examples/kernel-only/lbfgs.scm examples/kernel-only/lbfgs-objectives.scm \
   examples/kernel-only/logistic-lbfgs.scm examples/kernel-only/huber.scm \
   examples/kernel-only/gmm.scm examples/kernel-only/fastica.scm \
   examples/kernel-only/pca.scm examples/kernel-only/sym-eigen.scm examples/kernel-only/sym-svd.scm \
   examples/kernel-only/ard.scm examples/kernel-only/svm-l1.scm \
   examples/kernel-only/glm.scm examples/kernel-only/theilsen.scm \
   examples/kernel-only/fscore.scm examples/kernel-only/rfe.scm examples/kernel-only/gram.scm \
   examples/kernel-only/ridge-gcv.scm examples/kernel-only/kernel-pca.scm examples/kernel-only/lda.scm \
   examples/kernel-only/truncated-svd.scm examples/kernel-only/pls.scm \
   examples/kernel-only/fa.scm examples/kernel-only/linreg.scm examples/kernel-only/sparse.scm \
   examples/kernel-only/quantile.scm examples/kernel-only/dtw.scm \
   examples/kernel-only/lag-gram.scm examples/kernel-only/changepoint.scm \
   "$work/dl/examples/kernel-only/"
DERIVE_MODES="plain derive"; BLAS_LIBS=
if echo '#include <cblas.h>' | g++ -x c++ -E - >/dev/null 2>&1; then
    DERIVE_MODES="$DERIVE_MODES blas"
    # --cflags too: OpenBLAS's own lapacke.h (lapack-syevd!) sits in its include
    # directory, and /usr/include may hold another LAPACKE's
    BLAS_LIBS=$(pkg-config --cflags --libs openblas 2>/dev/null || echo -lopenblas)
else
    echo "SKIP derive-*-blas (no cblas.h)" | tee -a "$OUT"
fi
CUDA_HOME=; CUBLAS_INC=; CUBLAS_LIBS=
if command -v nvcc >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    CUDA_HOME=$(dirname "$(dirname "$(command -v nvcc)")")
fi
if [ -n "$CUDA_HOME" ] && [ -f "$CUDA_HOME/include/cublas_v2.h" ]; then
    DERIVE_MODES="$DERIVE_MODES cublas"
    CUDA_MODE=cuda
    CUBLAS_INC="-I$CUDA_HOME/include"
    CUBLAS_LIBS="-L$CUDA_HOME/lib64 -lcublas -lcudart"
else
    echo "SKIP derive-*-cublas (no nvcc, no device or no cublas_v2.h)" | tee -a "$OUT"
fi
CUDA_MODE=${CUDA_MODE:-}
# -P omp where the compiler has OpenMP: translated with SCM2CPP_OMP_MIN=1
# so that every loop the dependence test accepts runs on the threads
# even on the probes' small data, four of them, against the same oracle
OMP_MODE=
if echo 'int main(){return 0;}' | g++ -fopenmp -x c++ - -o /dev/null >/dev/null 2>&1; then
    OMP_MODE=omp
else
    echo "SKIP *-omp (no OpenMP)" | tee -a "$OUT"
fi
# probe/derive-tfs-moments.scm has no sweep: its moving averages are
# for/sum windows, and --derive must read them off prefix sums, lower
# the Gram to lag tables and guard the body by the two cost polynomials
# (both branches run: plain and derive only).  probe/derive-lag-gram.scm
# is the same for a Gram written as sums of slice products from the
# start, with no design array: two prefix tables, then the lag table.
for dk in cuda-loops lasso lasso-wide lasso-inc lasso-col lasso-design enet mt mt-col mt3 mt-mixed invariant svm svm-wide svm-dual svm-liblinear svm-smo logistic-l1 svr-liblinear svr-smo nmf-half dbscan graphical-lasso kmeans ransac sgd omp lars lbfgs gmm fastica pca ard svm-l1 theilsen select svd ridge-gcv kernel-pca lda truncated-svd pls fa linreg quantile sparse dtw changepoint omp-template matmul auto tfs-moments lag-gram; do
    if [ $dk = matmul ]; then
        # already a plain case above; only the lowering rounds here
        dbase=matmul; modes=$(echo "$DERIVE_MODES" | tr ' ' '\n' | grep -E '^(blas|cublas)$' | tr '\n' ' ')
        [ -n "$modes" ] || continue
    elif [ $dk = auto ]; then
        dbase=auto-lasso; modes=$(echo "$DERIVE_MODES" | grep -o 'plain\|blas\|cublas' | tr '\n' ' ')
    elif [ $dk = svm-dual ]; then
        # the hand-written kernel form, plain only: it must print what
        # the derived svm prints on the same data (probe/svm-dual.scm)
        dbase=svm-dual; modes=plain
    elif [ $dk = svm-liblinear ]; then
        dbase=svm-liblinear; modes="plain derive"
    elif [ $dk = svm-smo ]; then
        dbase=svm-smo; modes="plain $OMP_MODE"
    elif [ $dk = omp-template ]; then
        # a directive inside a function template (probe/omp-template.scm)
        dbase=$dk; modes="plain $OMP_MODE"
    elif [ $dk = changepoint ]; then
        # the sums as loops, and as table reads under -I
        dbase=$dk; modes="plain tables"
    elif [ $dk = cuda-loops ]; then
        # the kernels alone: plain, and --cuda where a device is
        dbase=$dk; modes="plain $CUDA_MODE"
    elif [ $dk = graphical-lasso ] || [ $dk = kmeans ] || [ $dk = omp ] || [ $dk = lbfgs ] \
         || [ $dk = gmm ] || [ $dk = fastica ] || [ $dk = pca ] || [ $dk = ard ] || [ $dk = select ] || [ $dk = svd ] || [ $dk = ridge-gcv ] || [ $dk = kernel-pca ] || [ $dk = lda ] || [ $dk = truncated-svd ] || [ $dk = pls ] || [ $dk = fa ] || [ $dk = linreg ] || [ $dk = quantile ]; then
        # hand-written products, no derivation: plain and --blas (and
        # --cuda for the four whose loops become kernels)
        dbase=$dk; modes=$(echo "$DERIVE_MODES" | tr ' ' '\n' | grep -E '^(plain|blas)$' | tr '\n' ' ')
        case $dk in lbfgs|gmm|fastica|pca) modes="$modes $CUDA_MODE $OMP_MODE";; ard) modes="$modes derive";;
                    kmeans|omp|select|kernel-pca|lda|truncated-svd|pls|fa|linreg|quantile) modes="$modes $OMP_MODE";; esac
    elif [ $dk = logistic-l1 ] || [ $dk = svr-liblinear ] || [ $dk = svr-smo ] || [ $dk = dbscan ] || [ $dk = ransac ] || [ $dk = sgd ] || [ $dk = lars ] || [ $dk = svm-l1 ] || [ $dk = theilsen ] || [ $dk = sparse ] || [ $dk = dtw ]; then
        dbase=$dk; modes=plain
        case $dk in svr-smo|dbscan|sparse) modes="plain $OMP_MODE";; esac
    else
        dbase=derive-$dk; modes=$DERIVE_MODES
        # no sweep: prefix sums and lag tables under a run-time cost guard
        case $dk in tfs-moments|lag-gram) modes="plain derive";; esac
    fi
    cp "probe/$dbase.scm" "$work/dl/probe/"
    if ! timeout "$TIMEOUT" racket test-oracle.rkt run "probe/$dbase.scm" \
           >"$work/dl/$dbase.racket" 2>"$work/dl/$dbase.oracle.log" \
       || [ ! -s "$work/dl/$dbase.racket" ]; then
        echo "FAIL($dbase oracle)   $(head -1 "$work/dl/$dbase.oracle.log")" | tee -a "$OUT"
        fail=$((fail+$(echo $modes | wc -w))); continue
    fi
    dmin=0   # 1 when the plain translation got the minimal runtime: -P omp must keep it
    for mode in $modes; do
        case $mode in
            plain) dflag=; dlibs=; dinc=;;
            derive) dflag=--derive; dlibs=; dinc=;;
            blas) dflag=--blas; dlibs=$BLAS_LIBS; dinc=;;
            cublas) dflag=--cublas; dlibs=$CUBLAS_LIBS; dinc=$CUBLAS_INC;;
            cuda) dflag=--cuda; dlibs=-lcublas; dinc=;;
            omp) dflag="-P omp"; dlibs=; dinc=-fopenmp;;
            tables) dflag="-I y,r"; dlibs=; dinc=;;
        esac
        nodrv=0; case $dk in cuda-loops|matmul|auto|graphical-lasso|kmeans|omp|lbfgs|gmm|fastica|pca|ard|select|svd|ridge-gcv|kernel-pca|lda|truncated-svd|pls|fa|linreg|quantile|omp-template|changepoint) nodrv=1;; esac
        [ $nodrv = 1 ] || [ $mode = plain ] || [ $mode = derive ] || [ $mode = omp ] || dflag="--derive $dflag"
        dlog=$work/dl/$dbase.$mode.log; why=
        want="^derive: ${dk%-wide}: .*differencing.*guard"
        case $dk in invariant) want='^derive: subsets: invariant$';; ard) want='^derive: ard: invariant$';;
                    tfs-moments) want='^derive: tfs-moments: raise prefix lower .*cost-guard$';;
                    lag-gram) want='^derive: lag-gram: prefix prefix lower cost-guard$';; esac
        if SCM2CPP_OMP_MIN=1 timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ $dflag \
               "$work/dl/probe/$dbase.scm" >"$dlog" 2>&1 \
           && { { [ $nodrv = 1 ] && [ $mode != derive ]; } || [ $mode = plain ] || [ $mode = omp ] || [ $dk = svm-liblinear ] || grep -q "$want" "$dlog"; } \
           && { [ $dk != svm-liblinear ] || ! grep -q "^derive: " "$dlog"; } \
           && { [ $dk != invariant ] || { ! grep -q "^derive: drift" "$dlog" && { [ $mode = plain ] || grep -q '^derive: memo-rounds: memo$' "$dlog"; }; }; } \
           && { [ $dk != changepoint ] || { why="the sums are not table reads under -I alone"; [ "$(grep -c '^range-fold: ' "$dlog")" = "$([ $mode = tables ] && echo 5 || echo 0)" ] && why=; }; } \
           && { [ $mode = plain ] || [ $mode = derive ] || [ $mode = cuda ] || [ $mode = omp ] || [ $mode = tables ] || grep -q "scm2cpp::blas_syrk\|scm2cpp::blas_gem\|scm2cpp::lapack_" "$work/dl/probe/$dbase.hpp"; } \
           && { [ $mode != plain ] || { dmin=0; ! grep -q '^#define SCM2CPP_MINIMAL' "$work/dl/probe/$dbase.hpp" || dmin=1; }; } \
           && { [ $mode != omp ] || { why="an omp directive without the runtime's team"; grep -q "#pragma omp parallel for num_threads(scm2cpp::omp_team())" "$work/dl/probe/$dbase.hpp" && ! grep "#pragma omp parallel for" "$work/dl/probe/$dbase.hpp" | grep -qv "num_threads(scm2cpp::omp_team())" && why=; }; } \
           && { [ $mode != omp ] || [ $dmin != 1 ] || { why="-P omp lost the minimal runtime"; grep -q '^#define SCM2CPP_MINIMAL' "$work/dl/probe/$dbase.hpp" && why=; }; } \
           && { [ $dk != sparse ] || grep -q "cspan<std::int64_t> rp," "$work/dl/probe/$dbase.hpp"; } \
           && { [ $mode != cuda ] || grep -q "__global__" "$work/dl/probe/$dbase.hpp"; } \
           && if [ $mode = cuda ]; then
                  nvcc -O2 -std=$CXXSTD -x cu -I. -include boost/operators.hpp -include boost/optional.hpp \
                       -Wno-deprecated-gpu-targets -o "$work/dl/$dbase.$mode.exe" "$work/dl/probe/$dbase.cpp" \
                       $dlibs >"$work/dl/$dbase.$mode.cc.log" 2>&1
              else
                  g++ $CXXFLAGS $dinc -o "$work/dl/$dbase.$mode.exe" "$work/dl/probe/$dbase.cpp" \
                      $dlibs >"$work/dl/$dbase.$mode.cc.log" 2>&1
              fi \
           && SCM2CPP_CUDA_MIN=1 OMP_NUM_THREADS=4 timeout 120 "$work/dl/$dbase.$mode.exe" >"$work/dl/$dbase.$mode.out" 2>&1 \
           && { [ $dk != lars ] || { why="a coefficient that left the path is not exactly zero"; grep -q '^residue 0$' "$work/dl/$dbase.$mode.out" && why=; }; } \
           && why=$(racket test-oracle.rkt diff "$work/dl/$dbase.racket" "$work/dl/$dbase.$mode.out"); then
            echo "PASS $dbase-$mode   output=$(head -c 40 "$work/dl/$dbase.$mode.out" | tr '\n' ' ')" | tee -a "$OUT"
            pass=$((pass+1))
        else
            why=${why:-$(grep -m1 -E 'error|:' "$dlog" "$work/dl/$dbase.$mode.cc.log" 2>/dev/null | head -1)}
            echo "FAIL($dbase-$mode)   ${why:0:80}" | tee -a "$OUT"
            fail=$((fail+1))
        fi
    done
done
# The Python path runs where numpy is: the moving-average covariance
# kernel is translated with -M, the wrapper built without any boost
# include, and examples/kernel-only/tfs-fast-lasso.py must select the
# two windows its target was built from and land within tolerance of
# sklearn.
if python3 -c "import numpy" >/dev/null 2>&1; then
    cp examples/kernel-only/tfs-lasso-cov.scm "$work/tfs-lasso-cov.scm"
    cp examples/kernel-only/lasso-cov.scm "$work/lasso-cov.scm"             # included by the kernel,
    cp examples/kernel-only/soft-threshold.scm "$work/soft-threshold.scm"   # and by that in turn
    cp examples/kernel-only/tfs-fast-lasso.py "$work/tfs-fast-lasso.py"
    if timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ -M \
           "$work/tfs-lasso-cov.scm" >"$work/py.log" 2>&1 \
       && g++ -O2 -std=c++17 -shared -fPIC -I. \
              -o "$work/libtfs-lasso-cov.so" "$work/tfs-lasso-cov_capi.cpp" \
              >>"$work/py.log" 2>&1 \
       && (cd "$work" && timeout 300 python3 tfs-fast-lasso.py) \
              >>"$work/py.log" 2>&1 \
       && grep -q "5, 20" "$work/py.log" \
       && grep -q "objective gap" "$work/py.log"; then
        echo "PASS pymodule-lasso   $(grep -m1 'scm2cpp path' "$work/py.log")" | tee -a "$OUT"
        pass=$((pass+1))
    else
        echo "FAIL(pymodule-lasso)   $(tail -1 "$work/py.log")" | tee -a "$OUT"
        fail=$((fail+1))
    fi
else
    echo "SKIP pymodule-lasso (no numpy)" | tee -a "$OUT"
fi
# The derived kernel through the -M wrappers, as the scm2cpp-learn
# package calls it (DerivedLasso): lasso-kernel.scm translated plainly
# and with --derive (--derive --blas where cblas.h is), both with -M,
# must give the same path on a random design, tall and wide
# (examples/kernel-only/derived-check.py).  The derive probes above
# check the same on dyadic data; this checks the std::vector
# signature and the BLAS link that the package relies on.
if python3 -c "import numpy" >/dev/null 2>&1; then
    dmode=derive; dlibs=; [ -n "$BLAS_LIBS" ] && { dmode="derive --blas"; dlibs=$BLAS_LIBS; }
    for v in plain derived; do
        mkdir -p "$work/dm/$v"
        cp examples/kernel-only/lasso-kernel.scm "$work/dm/$v/lasso_kernel.scm"
        cp examples/kernel-only/soft-threshold.scm "$work/dm/$v/"
    done
    if timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ -M \
           "$work/dm/plain/lasso_kernel.scm" >"$work/dm.log" 2>&1 \
       && timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ --$dmode -M \
           "$work/dm/derived/lasso_kernel.scm" >>"$work/dm.log" 2>&1 \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/dm/plain/liblasso_kernel.so" \
              "$work/dm/plain/lasso_kernel_capi.cpp" >>"$work/dm.log" 2>&1 \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/dm/derived/liblasso_kernel.so" \
              "$work/dm/derived/lasso_kernel_capi.cpp" $dlibs >>"$work/dm.log" 2>&1 \
       && timeout 300 python3 examples/kernel-only/derived-check.py \
              "$work/dm/plain" "$work/dm/derived" >>"$work/dm.log" 2>&1; then
        echo "PASS pymodule-derived ($dmode)   $(tail -1 "$work/dm.log")" | tee -a "$OUT"
        pass=$((pass+1))
    else
        echo "FAIL(pymodule-derived)   $(tail -1 "$work/dm.log")" | tee -a "$OUT"
        fail=$((fail+1))
    fi
else
    echo "SKIP pymodule-derived (no numpy)" | tee -a "$OUT"
fi
# The loader and arrays it cannot pass as they are: one the function only
# reads is converted, one it writes is refused -- the writes would go to
# the converted copy and be lost.
if python3 -c "import numpy" >/dev/null 2>&1; then
    mkdir -p "$work/wr"
    printf '%s\n' \
        '(define (scale! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))' \
        '(define (total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))' \
        >"$work/wr/written.scm"
    if racket scm2cpp-file.scm -t scm2c.typ -M "$work/wr/written.scm" >"$work/wr.log" 2>&1 \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/wr/libwritten.so" \
              "$work/wr/written_capi.cpp" >>"$work/wr.log" 2>&1 \
       && (cd "$work/wr" && python3 - <<'PY') >>"$work/wr.log" 2>&1; then
import sys; sys.path.insert(0, ".")
import numpy as np, written
a = np.ones(4)
written.scale(a, 4)
assert (a == 2).all()
for b in (np.ones(4, "f4"), np.ones(4, int), np.ones(8)[::2], [1.0] * 4):
    assert written.total(b, 4) == 4.0
    try:
        written.scale(b, 4)
    except TypeError:
        continue
    raise SystemExit("accepted")
PY
        echo "PASS pymodule-written" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(pymodule-written)   $(tail -1 "$work/wr.log")" | tee -a "$OUT"; fail=$((fail+1))
    fi
    # Copies of a function written as one template: the C entries stay
    # one per copy, each calling the template with the vector types the
    # copy was made for.
    mkdir -p "$work/tp"
    printf '%s\n' \
        '(define (total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))' \
        '(define (scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))' \
        '(define (both x n)' \
        '  (let ((c (vector 1 2 3)) (d (make-vector n 0.5)))' \
        '    (scale! c 3 2) (scale! d n 0.5)' \
        '    (vector-set! x 0 (total d n))' \
        '    (+ (vector-ref x 0) (total c 3))))' \
        >"$work/tp/shapes.scm"
    if racket scm2cpp-file.scm -t scm2c.typ -M "$work/tp/shapes.scm" >"$work/tp.log" 2>&1 \
       && [ "$(grep -c '^template<typename V1' "$work/tp/shapes.hpp")" = 4 ] \
       && grep -q '::total(v_s, n)' "$work/tp/shapes_capi.cpp" \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/tp/libshapes.so" \
              "$work/tp/shapes_capi.cpp" >>"$work/tp.log" 2>&1 \
       && (cd "$work/tp" && python3 - <<'PY') >>"$work/tp.log" 2>&1; then
import sys; sys.path.insert(0, ".")
import numpy as np, shapes
x = np.zeros(4)
assert shapes.both(x, 4) == 13.0 and x[0] == 1.0
a = np.array([1, 2, 3], dtype=np.int32)
shapes.scale(a, 3, 5)
assert list(a) == [5, 10, 15] and shapes.total_2(a, 3) == 30
d = np.array([1.5, 2.5])
shapes.scale_2(d, 2, 2.0)
assert list(d) == [3.0, 5.0] and shapes.total(d, 2) == 8.0
PY
        echo "PASS pymodule-templates" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(pymodule-templates)   $(tail -1 "$work/tp.log")" | tee -a "$OUT"; fail=$((fail+1))
    fi
    # An entry's array beside an array of constant length: x and c go
    # to the same two functions, and x took c's length (an array of
    # exactly three) -- the caller's five elements were read as three.
    # (c holds integers, so the two functions are a copy each for it,
    # and those copies' own C entries take its three elements.)
    mkdir -p "$work/el"
    printf '%s\n' \
        '(define (total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))' \
        '(define (scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))' \
        '(define (both x n)' \
        '  (let ((c (vector 1 2 3)))' \
        '    (scale! c 3 2) (scale! x n 0.5)' \
        '    (+ (total x n) (total c 3))))' \
        >"$work/el/entry.scm"
    if racket scm2cpp-file.scm -t scm2c.typ -M "$work/el/entry.scm" >"$work/el.log" 2>&1 \
       && grep -q '^both( scm2cpp::span<double> x,' "$work/el/entry.hpp" \
       && ! grep -A2 '^extern "C" double scm2cpp_both' "$work/el/entry_capi.cpp" | grep -q 'reinterpret_cast' \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/el/libentry.so" \
              "$work/el/entry_capi.cpp" >>"$work/el.log" 2>&1 \
       && (cd "$work/el" && python3 - <<'PY') >>"$work/el.log" 2>&1; then
import sys; sys.path.insert(0, ".")
import numpy as np, entry
x = np.array([1.0, 2.0, 3.0, 4.0, 5.0])
assert entry.both(x, 5) == 19.5 and list(x) == [0.5, 1.0, 1.5, 2.0, 2.5]
PY
        echo "PASS pymodule-entry-length" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(pymodule-entry-length)   $(tail -1 "$work/el.log")" | tee -a "$OUT"; fail=$((fail+1))
    fi
    # Two arrays of an entry through one function, one of integers (it
    # is an index) and one of reals: the function is a copy per element
    # type (one template), where the two used to be one type and the
    # translation stopped on a floating index.  The entry of the
    # previous test keeps its open length under --inference relational.
    mkdir -p "$work/ee" "$work/eer"
    printf '%s\n' \
        '(define (copy! dst src n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! dst i (vector-ref src i))))' \
        '(define (kern y idx tmp itmp n)' \
        '  (copy! itmp idx n)' \
        '  (copy! tmp y n)' \
        '  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! tmp i (* 0.5 (vector-ref y (vector-ref itmp i)))))' \
        '  0)' \
        >"$work/ee/elems.scm"
    cp "$work/el/entry.scm" "$work/eer/entry.scm"
    if racket scm2cpp-file.scm -t scm2c.typ -M "$work/ee/elems.scm" >"$work/ee.log" 2>&1 \
       && grep -q '^kern( scm2cpp::cspan<double> y,  scm2cpp::cspan<int> idx,' "$work/ee/elems.hpp" \
       && racket scm2cpp-file.scm --inference relational -t scm2c.typ -M "$work/eer/entry.scm" >>"$work/ee.log" 2>&1 \
       && grep -q '^both( scm2cpp::span<double> x,' "$work/eer/entry.hpp" \
       && g++ -O2 -std=c++17 -shared -fPIC -I. -o "$work/ee/libelems.so" \
              "$work/ee/elems_capi.cpp" >>"$work/ee.log" 2>&1 \
       && (cd "$work/ee" && python3 - <<'PY') >>"$work/ee.log" 2>&1; then
import sys; sys.path.insert(0, ".")
import numpy as np, elems
y = np.array([10.0, 20.0, 30.0, 40.0]); idx = np.array([3, 2, 1, 0], dtype=np.int32)
tmp = np.zeros(4); itmp = np.zeros(4, dtype=np.int32)
assert elems.kern(y, idx, tmp, itmp, 4) == 0
assert list(tmp) == [20.0, 15.0, 10.0, 5.0] and list(itmp) == [3, 2, 1, 0]
PY
        echo "PASS pymodule-entry-elements" | tee -a "$OUT"; pass=$((pass+1))
    else
        echo "FAIL(pymodule-entry-elements)   $(tail -1 "$work/ee.log")" | tee -a "$OUT"; fail=$((fail+1))
    fi
else
    echo "SKIP pymodule-written (no numpy)" | tee -a "$OUT"
fi
# The CUDA path runs only where a toolchain and a device exist: the
# kernel-only covariance lasso is translated, compiled by nvcc through
# the minimal runtime, and a small batched lambda path must agree with
# the same functions run on the host.
if command -v nvcc >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    cp examples/kernel-only/tfs-lasso-cov.scm "$work/cuda-lasso-cov.scm"
    cp examples/kernel-only/lasso-cov.scm "$work/lasso-cov.scm"
    cp examples/kernel-only/soft-threshold.scm "$work/soft-threshold.scm"
    if timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ \
           "$work/cuda-lasso-cov.scm" >"$work/cuda.log" 2>&1 \
       && sed 's/tfs-lasso-cov.hpp/cuda-lasso-cov.hpp/' cuda/batch-lasso.cu \
              >"$work/batch-lasso.cu" \
       && nvcc -O2 -std=c++17 -I. -I"$work" -DLBATCH=512 -DLITERS=20 \
               "$work/batch-lasso.cu" -o "$work/batch-lasso" \
               -Wno-deprecated-gpu-targets -diag-suppress 174 \
               >>"$work/cuda.log" 2>&1 \
       && timeout 300 "$work/batch-lasso" >>"$work/cuda.log" 2>&1; then
        echo "PASS cuda-batch   $(grep -o 'speedup=[0-9.]*x' "$work/cuda.log" | tail -1)" | tee -a "$OUT"
        pass=$((pass+1))
    else
        echo "FAIL(cuda-batch)   $(tail -1 "$work/cuda.log")" | tee -a "$OUT"
        fail=$((fail+1))
    fi
else
    echo "SKIP cuda-batch (no nvcc or no device)" | tee -a "$OUT"
fi
# The translator must start from a directory that is not its own: without
# -t it reads the scm2c.typ beside scm2cpp-file.scm when the current
# directory has none (an installed copy is always run this way), and the
# files it writes must be the ones the in-tree run with -t writes.
mkdir -p "$work/outside/ref"
cp examples/bitrev-permute.scm "$work/outside/br.scm"
cp examples/bitrev-permute.scm "$work/outside/ref/br.scm"
here=$PWD
if timeout "$TIMEOUT" racket scm2cpp-file.scm -t scm2c.typ "$work/outside/ref/br.scm" \
       >"$work/outside/ref.log" 2>&1 \
   && (cd "$work/outside" && timeout "$TIMEOUT" racket "$here/scm2cpp-file.scm" br.scm \
       >"$work/outside/out.log" 2>&1) \
   && cmp -s "$work/outside/br.cpp" "$work/outside/ref/br.cpp" \
   && cmp -s "$work/outside/br.hpp" "$work/outside/ref/br.hpp"; then
    echo "PASS outside-cwd (bundled scm2c.typ)" | tee -a "$OUT"; pass=$((pass+1))
else
    echo "FAIL(outside-cwd)   $(grep -v dconf "$work/outside/out.log" 2>/dev/null | head -1)" | tee -a "$OUT"
    fail=$((fail+1))
fi
# Every checked-in binding must still agree with its models: this is the
# case that catches the span rewrite eating a binding type that happens
# to spell std::vector (the parameter became a view with none of the
# class's operations).  The BLAS bindings --blas/--cublas load are
# checked the same way where their libraries are (the models are the
# products in Scheme; the C++ is the cblas / cuBLAS call).
BIND_CASES="examples/custom-template/foo-binding.scm examples/std-binding/vec-binding.scm"
[ -z "$BLAS_LIBS" ] || BIND_CASES="$BIND_CASES bindings/cblas-binding.scm"
[ -z "$CUBLAS_LIBS" ] || BIND_CASES="$BIND_CASES bindings/cublas-binding.scm"
for bind in $BIND_CASES; do
    bdir=$(dirname "$bind"); bopts=()
    case $bind in
        bindings/cblas-*)  bopts=(-l "$BLAS_LIBS");;
        bindings/cublas-*) bopts=(-I "$CUDA_HOME/include" -l "$CUBLAS_LIBS");;
    esac
    if timeout "$TIMEOUT" racket binding-check.rkt -I "$bdir" "${bopts[@]}" "$bind" \
           >"$work/bind.log" 2>&1; then
        echo "PASS binding-check $(basename "$bind")" | tee -a "$OUT"
        pass=$((pass+1))
    else
        echo "FAIL(binding-check $(basename "$bind"))   $(tail -1 "$work/bind.log")" | tee -a "$OUT"
        fail=$((fail+1))
    fi
done
echo "----${PART:+ part $PART} PASS=$pass FAIL=$fail" | tee -a "$OUT"
[ "$fail" -eq 0 ] || exit 1
