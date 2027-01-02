#!/bin/bash
# Regression suite. Each program is translated, the result is compiled, the
# executable is run, and its output is compared against what the same program
# prints under Racket; a case passes only if all four succeed.
#
#   ./run-tests.sh [--quick | --part 1 | --part 2 | --only REGEX] [-j N] [RESULT-FILE]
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
# --only REGEX: the checks whose names match (derive-lasso, for one: all
# its rounds), while working on something.
# -j N: that many checks at a time; the default is a processor each, six
# at most.
QUICK=; PART=; ONLY=; JOBS=
usage() { echo "run-tests.sh: $1" >&2; exit 2; }
while [ $# -gt 0 ]; do
    case $1 in
        --quick) QUICK=1; shift;;
        --part) PART=${2:-}; [ "$PART" = 1 ] || [ "$PART" = 2 ] || usage "--part takes 1 or 2"; shift 2;;
        --only) ONLY=${2:-}; [ -n "$ONLY" ] || usage "--only takes a regular expression"; shift 2;;
        -j) JOBS=${2:-}; [ "$JOBS" -ge 1 ] 2>/dev/null || usage "-j takes a number"; shift 2;;
        -*) usage "no option $1";;
        *) break;;
    esac
done
[ -n "$JOBS" ] || { JOBS=$(nproc 2>/dev/null || echo 1); [ "$JOBS" -le 6 ] || JOBS=6; }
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

# The work directory mirrors the tree: a program is translated from a
# copy at its own relative path, under the name of its check (probe/
# fib.scm as $work/probe/fib-rel.scm in the relational round), with the
# files any program includes beside it.  So every check writes files of
# its own, and an include finds its file.
work=${SCM2CPP_WORK:-/tmp/scm2cpp-t}
rm -rf "$work"
mkdir -p "$work"/{verdicts,test-scm-code,test-scm2cpp,bench,long2,probe,examples/kernel-only}
cp examples/kernel-only/*.scm "$work/examples/kernel-only/"
cp probe/define-memo.scm "$work/probe/"

# ---- running the checks ----
# `job NAME CMD ARG..` runs one check in the background, $JOBS at a time.
# What it finds goes to a file of its own through passed / failed /
# skipped, to the terminal and to $OUT as it comes; when all have ended
# $OUT is written again in the order of this script.  A check that reads
# what others wrote is a `late` one: it runs after every job has ended.
passed() { echo "PASS $1" | tee -a "$verdicts" "$OUT"; }              # passed "NAME   detail"
failed() { echo "FAIL($1)   ${2:-}" | tee -a "$verdicts" "$OUT"; }    # failed NAME "why"
skipped() { echo "SKIP $1" | tee -a "$verdicts" "$OUT"; }             # skipped "NAME (why)"
check() {   # check NUMBER NAME CMD ARG..
    local name=$2 began=$SECONDS
    verdicts=$work/verdicts/$(printf %03d "$1"); shift 2
    : > "$verdicts"
    "$@"
    [ -s "$verdicts" ] || failed "$name" "ended without a verdict"
    echo "$((SECONDS-began)) $name" >> "$work/seconds"
}
njobs=0; late=()
job() {
    [[ $1 =~ $ONLY ]] || return 0
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n; done
    njobs=$((njobs+1))
    check $njobs "$@" </dev/null &
}
late() {
    [[ $1 =~ $ONLY ]] || return 0
    njobs=$((njobs+1)); late+=("$njobs $*")
}
finish() {   # wait, the late checks, the totals, the exit status
    local l pass fail
    [ $njobs -gt 0 ] || usage "no check is named like $ONLY"
    wait
    for l in "${late[@]}"; do check $l; done
    cat "$work"/verdicts/* > "$OUT" 2>/dev/null
    pass=$(grep -c '^PASS ' "$OUT"); fail=$(grep -c '^FAIL(' "$OUT")
    echo "----${QUICK:+ quick}${PART:+ part $PART}${ONLY:+ only} PASS=$pass FAIL=$fail" | tee -a "$OUT"
    [ "$fail" -eq 0 ]; exit
}
# Each job has a process group of its own, so that stopping the suite
# stops what the jobs have started too.
set -m
trap 'for p in $(jobs -p); do kill -- -$p 2>/dev/null; done; exit 130' HUP INT TERM

# The checks start Racket some thousand times, and a module that is not
# compiled is compiled in memory every time (16 seconds for one
# translation): once, here.
if ! raco make scm2cpp-file.scm binding-check.rkt test-*.rkt tools/*.rkt >"$work/make.log" 2>&1; then
    verdicts=/dev/null; failed raco-make "$(head -1 "$work/make.log")"; exit 1
fi

# ---- the steps the checks are made of ----
translate() {   # translate SRC LOG FLAG..
    local src=$1 log=$2; shift 2
    timeout "$TIMEOUT" racket scm2cpp-file.scm "$@" -t scm2c.typ "$src" >"$log" 2>&1
}
oracle() { timeout "$TIMEOUT" racket test-oracle.rkt run "$1" >"$2" 2>"$2.log"; }   # oracle SRC OUTPUT
differ() { racket test-oracle.rkt diff "$1" "$2"; }     # differ ORACLE OUTPUT: 0 if they agree, else says where
wrapper() { g++ -O2 -std=c++17 -shared -fPIC -I. -o "$1/lib$2.so" "$1/$2_capi.cpp" "${@:3}"; }   # wrapper DIR NAME LIB..: of -M
need() { local reason=$1; shift; "$@" && return; why=$reason; return 1; }   # need WHY CMD ARG..: else $why says why
none() { ! grep -q "$@"; }
start_of() { head -c 40 "$1" | tr '\n' ' '; }
builds() { echo 'int main(){return 0;}' | g++ "$@" -x c++ - -o /dev/null >/dev/null 2>&1; }      # builds FLAG..: g++ takes them

# What this machine has.
OPENMP=; builds -fopenmp && OPENMP=1
NUMPY=; python3 -c "import numpy" >/dev/null 2>&1 && NUMPY=1
CBLAS=; BLAS_LIBS=
if echo '#include <cblas.h>' | g++ -x c++ -E - >/dev/null 2>&1; then
    # --cflags too: OpenBLAS's own lapacke.h (lapack-syevd!) sits in its include
    # directory, and /usr/include may hold another LAPACKE's
    CBLAS=1; BLAS_LIBS=$(pkg-config --cflags --libs openblas 2>/dev/null || echo -lopenblas)
fi
CUDA_DEVICE=; CUBLAS=; CUBLAS_INC=; CUBLAS_LIBS=
if command -v nvcc >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    CUDA_DEVICE=1; CUDA_HOME=$(dirname "$(dirname "$(command -v nvcc)")")
    if [ -f "$CUDA_HOME/include/cublas_v2.h" ]; then
        CUBLAS=1; CUBLAS_INC="-I$CUDA_HOME/include"
        CUBLAS_LIBS="-L$CUDA_HOME/lib64 -lcublas -lcudart"
    fi
fi
# One program at a time on the device: another process may hold most of
# its memory.
on_device() { ( flock 9; "$@" ) 9>"$work/device.lock"; }

# ---- the unit checks ----
unit() {   # unit NAME: test-NAME.rkt passes
    if racket "test-$1.rkt" >"$work/$1.log" 2>&1; then
        passed "$1-unit"
    else
        failed "$1-unit" "$(tail -1 "$work/$1.log")"
    fi
}
# The inventory (FILES.md, FILES.ja.md) against the tree: every module
# has a row, and each row's requires column is what the module requires.
files_doc() {
    if racket test-files-doc.rkt >"$work/files-doc.log" 2>&1; then
        passed "files-doc"
    else
        failed files-doc "$(tail -1 "$work/files-doc.log")"
    fi
}
# The examples that were comments in scm2cpp-match.scm are its test
# submodule now (sexp-free-var, the Newton sqrt program, an annotated
# one-liner); a translation never instantiates it.
# It makes some 300 translations in one process, which may have 256 files
# open: one that leaves its files open is noticed on every machine.
match_unit() {
    if (ulimit -Sn 256; raco test scm2cpp-match.scm) >"$work/match.log" 2>&1; then
        passed "match-unit"
    else
        failed match-unit "$(grep -m1 -A3 '^FAILURE' "$work/match.log" | tail -1)"
    fi
}
# The Racket-interface manual (scribblings/scm2cpp.scrbl) evaluates its
# examples when it is built, and a checked value that differs fails the
# build; building it is the test of read-source-forms and friends.
doc_unit() {
    if ! racket -l racket/base -l scribble/manual -e '(void)' >/dev/null 2>&1; then
        skipped "doc-unit (no scribble; a minimal Racket)"
    elif raco scribble --dest "$work/doc" scribblings/scm2cpp.scrbl >"$work/doc.log" 2>&1 \
       && [ -s "$work/doc/scm2cpp.html" ]; then
        passed "doc-unit"
    else
        failed doc-unit "$(grep -m1 -A2 'check failed' "$work/doc.log" | tr '\n' ' ')"
    fi
}
# Programs and loops made at random (tools/random-*.rkt): a few of each
# kind, the same ones every time, so that the two tools keep up with the
# translator; and kernels, derived.  Looking for faults takes many more.
at_random() {   # at_random NAME TOOL ARG..: tools/TOOL.rkt finds nothing wrong
    local name=$1 tool=$2; shift 2
    if racket "tools/$tool.rkt" "$@" >"$work/$name.log" 2>&1; then
        passed "$name"
    else
        failed "$name" "$(grep -m1 -v ': ok$' "$work/$name.log")"
    fi
}
if [ "$PART" != 2 ]; then
    for u in liveness incremental internalize precompute normalize lagsum derive sides contract cost raise; do
        job $u-unit unit $u
    done
    # The relational inferencer runs both ways, so the check does too: the types
    # it derives forwards, and the terms it produces from a type backwards.
    # (Minutes of search, so not under --quick.)
    [ -n "$QUICK" ] || job rel-infer-unit unit rel-infer
    job files-doc files_doc
    job match-unit match_unit
    job random-loops at_random random-loops random-loops 1-500
    [ -n "$QUICK" ] || job random-programs at_random random-programs random-programs -j 2 --dir "$work/random" 1-2
    [ -n "$QUICK" ] || job random-kernels at_random random-kernels random-programs -j 2 --dir "$work/random-kernels" \
                           --kind kernels --mode derive 1-6
    [ -n "$QUICK" ] || job random-spellings at_random random-spellings random-programs -j 2 --dir "$work/random-spellings" \
                           --kind spellings --mode derive 1-6
    [ -n "$QUICK" ] || job doc-unit doc_unit
fi

# ---- the programs ----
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
probe/range-fold-digits.scm
probe/let-widen.scm
probe/row-binding.scm
probe/row-index.scm
probe/do-multi.scm
probe/do-nest.scm
probe/let-rebind.scm
probe/forms-misc.scm
probe/forms-more.scm
probe/compare-many.scm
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
probe/forms-misc.scm probe/forms-more.scm probe/compare-many.scm"
if [ -n "$QUICK" ]; then CASES="$FORMS $PATTERNS"; else CASES="$CASES $PATTERNS"; fi

# One program: translate, compile, run, and compare with the oracle.  SFX
# names the round in the label and the work files, FLAGS are the
# translator's, CCFLAGS the compiler's.
program() {   # program SRC SFX FLAGS CCFLAGS
    local src=$1 name f why
    name=$(basename "$src" .scm)$2
    f=$work/$(dirname "$src")/$name
    cp "$src" "$f.scm"
    if ! translate "$f.scm" "$f.log" $3; then
        why=$(grep -vE 'dconf|^$' "$f.log" | grep -m1 -E ':|break')
        failed translate "$name   ${why:0:80}"; return
    fi
    if ! g++ $CXXFLAGS $4 -o "$f.exe" "$f.cpp" >"$f.cc.log" 2>&1; then
        why=$(grep -m1 'error' "$f.cc.log")
        failed compile "$name   ${why:0:80}"; return
    fi
    if ! timeout 120 "$f.exe" >"$f.out" 2>&1; then
        failed run "$name"; return
    fi
    # The oracle: the same program under Racket. A case that prints nothing
    # would compare equal to anything, so that counts as a failure -- it is
    # the hole this step exists to close.
    if ! oracle "$src" "$f.oracle"; then
        why=$(grep -vE 'dconf|^$' "$f.oracle.log" | head -1)
        failed oracle "$name   ${why:0:80}"; return
    fi
    if [ ! -s "$f.oracle" ]; then
        failed "no output" "$name   nothing to compare; make main print its result"; return
    fi
    if ! why=$(differ "$f.oracle" "$f.out"); then
        failed differs "$name   ${why:0:90}"; return
    fi
    passed "$name   output=$(start_of "$f.out")"
}
programs() {   # programs SFX FLAGS CCFLAGS SRC..: a job each
    local sfx=$1 flags=$2 ccflags=$3 src; shift 3
    for src; do job "$(basename "$src" .scm)$sfx" program "$src" "$sfx" "$flags" "$ccflags"; done
}
[ "$PART" = 2 ] || programs "" "" "" $CASES
# The relational inference again on the cases it settles, so that a
# change to it (or to a form both inferences must type -- memo-call,
# hash tables, promises, closures) is tested even though the default
# is Hindley-Milner.  The gate's verdict is on stderr ("relational:
# typed" or refused); a refused program is typed by Hindley-Milner, so
# the round checks that the route translates every case correctly.
# Skipped when the whole suite already runs relational.
if [ -z "${SCM2CPP_RELATIONAL:-}" ] && [ -z "$QUICK" ] && [ "$PART" != 1 ]; then
    programs "-rel" "--inference relational" "" $CASES
fi

# ---- -P omp, the translator's warnings, the range folds, the device back ends ----
# The loop patterns under -P omp are the test of the dependence
# analysis, and it must not refuse everything either: these have a loop
# to run in parallel.
loops_omp_directives() {
    local n
    n=$(cat "$work"/probe/patterns-loops-*-omp.hpp 2>/dev/null | grep -c '#pragma omp parallel for')
    if [ "$n" -ge 10 ]; then
        passed "loops-omp-directives   $n"
    else
        failed loops-omp-directives "$n loops annotated, expected at least 10"
    fi
}
# and / or that may give a number or #f have no C++ type to give it in
# (C++ gives a bool, and 0 is false there): the translator must say so.
# With a number in every case, (or (and (> a 5) a) b), they become an if.
number_truth_warning() {
    printf '%s\n' '(define (g a b) (and (> a b) (* a 1)))' \
                   '(define (h x b) (if (or b x) 1 (+ x 1)))' \
                   '(define (main) (display (if (g 9 3) 1 0)) (display (h 3 (> 1 2))) (newline) 0)' >"$work/number-truth.scm"
    if translate "$work/number-truth.scm" "$work/number-truth.log" \
       && grep -qF 'warning: (and ..) has the number (* a 1) as an operand' "$work/number-truth.log" \
       && grep -qF 'warning: (or ..) has the number x as an operand' "$work/number-truth.log"; then
        passed "number-truth-warning"
    else
        failed number-truth-warning "no warning for a number in and / or"
    fi
}
# A program that needs only the small helpers keeps the minimal runtime.
helpers_minimal() {
    printf '%s\n' '(define (g v) (vector-ref v 0))' \
        '(define (f a b) (+ (modulo a b) (expt a b) (if (integer? a) 1 0) (g (vector 1 2)) (/ (+ a b) (* a b))))' \
        '(define (main) (display (f 7 3)) (newline) 0)' >"$work/helpers.scm"
    if translate "$work/helpers.scm" "$work/helpers.log" \
       && grep -q '^#define SCM2CPP_MINIMAL' "$work/helpers.hpp" \
       && [ "$(grep -oE 'scm2cpp::(modulo|div|expt|is_integer|lv)\b' "$work/helpers.hpp" | sort -u | wc -l)" = 5 ]; then
        passed "helpers-minimal"
    else
        failed helpers-minimal "a helper pulled in the full runtime"
    fi
}
# Functions whose types inference leaves open are templates in the header,
# for a C++ program to call: here one that hands vectors to another, which
# writes them -- a function's value, a choice between two.
template_calls() {
    local f=$work/template-calls
    printf '%s\n' '(define (put! v x y) (vector-set! v 0 2.0) (if (> x y) x y))' \
        '(define (make n) (make-vector n 1.0))' \
        '(define (made n x y) (put! (make n) x y))' \
        '(define (chosen n c x y)' \
        '  (let* ((a (make n)) (m (put! (if c a (make n)) x y)))' \
        '    (if (= (vector-ref a 0) 2.0) m y)))' >"$f.scm"
    printf '%s\n' '#include "template-calls.hpp"' \
        'int main(){ std::cout << made(3,5.5,4.5) << " " << chosen(3,true,8,7) << " " << chosen(3,false,5.5,4.5) << "\n"; }' >"$f-main.cpp"
    if translate "$f.scm" "$f.log" && g++ $CXXFLAGS -o "$f.exe" "$f-main.cpp" >"$f.cc.log" 2>&1 \
       && [ "$("$f.exe")" = "5.5 8 4.5" ]; then
        passed "template-calls"
    else
        failed template-calls "$(grep -m1 error "$f.cc.log" 2>/dev/null | cut -c1-120)"
    fi
}
# How many folds the default run made table reads, and the --plain run.
range_folds() {   # range_folds LABEL PROGRAM NUMBER
    local n m
    n=$(grep -c '^range-fold: ' "$work/probe/$2.log")
    m=$(grep -c '^range-fold: ' "$work/probe/$2-plain.log")
    if [ "$n" = "$3" ] && [ "$m" = 0 ]; then
        passed "$1"
    else
        failed "$1" "$n folds rewritten (expected $3), $m under --plain"
    fi
}
# A function that is a value takes plain vectors, no boxes: what it puts
# into a table is a copy, and the translator must say so when one of the two
# is written; a write through what such a function gives back would be lost,
# and stops the translation.  (Everything else that holds vectors is in
# probe/patterns-held-*.scm, and agrees with Racket.)
copied_vector_warning() {
    printf '%s\n' '(define (keep! h v) (hash-set! h 1 v))' \
                   '(define (call f h v) (f h v))' \
                   '(define (main) (let ((h (make-hash)) (v (make-vector 2 0.0))) (hash-set! h 1 (make-vector 2 1.0))' \
                   '  (call keep! h v) (vector-set! v 0 5.0) (display (vector-ref (hash-ref h 1) 0)) (newline) 0))' >"$work/copied-vector.scm"
    printf '%s\n' '(define (pick v w c) (if c v w))' \
                   '(define (use f v w) (vector-set! (f v w #t) 0 9.0) (vector-ref v 0))' \
                   '(define (main) (display (use pick (make-vector 2 1.0) (make-vector 2 2.0))) (newline) 0)' >"$work/lost-write.scm"
    if translate "$work/copied-vector.scm" "$work/copied-vector.log" \
       && grep -qF 'warning: (hash-set! h 1 v) has a copy of v, one vector in Scheme' "$work/copied-vector.log" \
       && ! translate "$work/lost-write.scm" "$work/lost-write.log" \
       && grep -qF '(f v w #t) returns v, a vector that was there before the call' "$work/lost-write.log"; then
        passed "copied-vector-warning"
    else
        failed copied-vector-warning "nothing said about a vector that C++ copies"
    fi
}
# The device back ends, built for the host: -P gpu (OpenMP target, run
# with OMP_TARGET_OFFLOAD=DISABLED), -P acc (OpenACC, ACC_DEVICE_TYPE=host)
# and -P thrust (Thrust's host system; its headers come with the CUDA
# toolkit, THRUST_INC names another place).  probe/device-modes.scm
# against the Racket oracle; a back end the compiler lacks is skipped.
device_modes() {   # device_modes MODE CCFLAG..
    local mode=$1 f=$work/probe/device-modes-$1; shift
    if ! builds "$@"; then
        skipped "device-modes-$mode (the compiler has no such back end)"; return
    fi
    cp probe/device-modes.scm "$f.scm"
    if oracle probe/device-modes.scm "$f.oracle" \
       && SCM2CPP_OMP_MIN=1 translate "$f.scm" "$f.log" -P $mode \
       && g++ $CXXFLAGS "$@" -o "$f.exe" "$f.cpp" >"$f.cc.log" 2>&1 \
       && OMP_TARGET_OFFLOAD=DISABLED ACC_DEVICE_TYPE=host timeout "$TIMEOUT" "$f.exe" >"$f.out" 2>&1 \
       && differ "$f.oracle" "$f.out" >"$f.diff.log" 2>&1 \
       && { [ $mode != thrust ] || grep -q 'thrust::inclusive_scan' "$f.hpp"; }; then
        passed "device-modes-$mode"
    else
        failed "device-modes-$mode" "$(tail -1 "$f.diff.log" 2>/dev/null | cut -c1-120)"
    fi
}
# A use that a macro refuses stops the translation with the macro's
# message; nothing is written of the program that stands around it.
expansion_error() {
    printf '%s\n' '(define (f v n) (for/sum ((e (in-vector v 0 n))) e))' \
                   '(define (g n) (for/sum ((i n)) i))' \
                   '(define (main) (display (f (vector 1 2 3) 3)) (newline))' >"$work/clause.scm"
    if ! translate "$work/clause.scm" "$work/clause.log" \
       && grep -q 'macro expansion failed: for: a clause is' "$work/clause.log" \
       && [ ! -f "$work/clause.hpp" ]; then
        passed "expansion-error"
    else
        failed expansion-error "a refused form did not stop the translation"
    fi
}
if [ "$PART" != 2 ]; then
    # The same forms under -P omp, on threads: a loop whose iterations read
    # what others write -- through a call, a second name, a global, an index
    # two iterations share -- must stay serial, and SCM2CPP_OMP_MIN=1 puts
    # every loop the analysis accepts on the threads.  The other files keep
    # the default threshold: a parallel sum rounds in another order, and one
    # program compares a sum with ==.
    if [ -n "$OPENMP" ]; then
        for src in $FORMS $PATTERNS; do
            case $src in
                *patterns-loops*) SCM2CPP_OMP_MIN=1 OMP_NUM_THREADS=4 OMP_DYNAMIC=false \
                                      programs "-omp" "-P omp" "-fopenmp" $src;;
                *) OMP_NUM_THREADS=4 programs "-omp" "-P omp" "-fopenmp" $src;;
            esac
        done
        late loops-omp-directives loops_omp_directives
    else
        job patterns-omp skipped "patterns-*-omp (no OpenMP)"
    fi
    job number-truth-warning number_truth_warning
    job helpers-minimal helpers_minimal
    job template-calls template_calls
fi
[ -z "$QUICK" ] || finish
if [ "$PART" != 2 ]; then
    # The range folds (rewrite-rangefold.scm), on by default: probe/range-
    # fold.scm's folds -- for*/sum over a vector of vectors, for/sum+ under
    # a componentwise add, a rank-3 fold in place, a kernel called from a
    # loop, a moving average whose window bounds are expressions and one
    # over (in-range w) at an offset minus the counter -- become reads of
    # tables formed before their loops, where those are seen to add enough
    # (two calls of BOXES, and one each of the next three, do not).  The
    # default run above must name each array ("range-fold: NAME rank K"),
    # --plain none, and both outputs must be the oracle's.  DRIFT writes its
    # array in the loop, and ROWS and SPARSE-ROWS add each element once:
    # these must not be named.
    programs "-plain" "--plain" "" probe/range-fold.scm
    late range-fold-tables range_folds range-fold-tables range-fold 6
    # probe/range-fold-spellings.scm: the same folds spelled other ways --
    # rows read in place, the loops in the other order with the add's
    # operands swapped, a program's own macro over for*/sum, a hand-written
    # do over a window, names for rows and elements, sums of sums (nested do loops each with its own
    # accumulator, and a macro of any rank over nested for/sum at rank 2 and
    # 3) -- are raised to the one sum form and become table reads (eight
    # "range-fold: " lines), none under --plain; DIAGONAL, one counter for
    # two axes, and TRIANGLE, an inner range that depends on the outer
    # counter, stay loops.  Both outputs must be the oracle's.
    programs "-plain" "--plain" "" probe/range-fold-spellings.scm
    # probe/range-fold-digits.scm: windows, boxes and cubes of numbers of
    # which one or two are a NaN, an infinity, 1e18 or 1e308.  Behind such
    # a one the table has no digits for the sum of the others, and the
    # loops must add it up.
    programs "-plain" "--plain" "" probe/range-fold-digits.scm
    late range-fold-digits range_folds range-fold-digits range-fold-digits 4
    # The same two under -P omp (compiled without -fopenmp, so the
    # directives are inert): the tables' nested fills must take the table's
    # element type there too -- a double table's rows came out as
    # std::vector<std::int64_t>, which does not convert.
    programs "-omp" "-P omp" "" probe/range-fold.scm
    job copied-vector-warning copied_vector_warning
    THRUST_INC=${THRUST_INC:-}
    if [ -z "$THRUST_INC" ]; then
        for d in "${CUDA_HOME:-/nonexistent}/include" /opt/cuda/include /usr/local/cuda/include /usr/include; do
            [ -f "$d/thrust/reduce.h" ] && THRUST_INC=$d && break
        done
    fi
    job device-modes-gpu device_modes gpu -fopenmp
    job device-modes-acc device_modes acc -fopenacc
    if [ -n "$THRUST_INC" ]; then
        job device-modes-thrust device_modes thrust -DTHRUST_DEVICE_SYSTEM=THRUST_DEVICE_SYSTEM_CPP "-I$THRUST_INC"
    else
        job device-modes-thrust skipped "device-modes-thrust (the compiler has no such back end)"
    fi
    programs "-omp" "-P omp" "" probe/range-fold-spellings.scm probe/range-fold-digits.scm
    late range-fold-spellings range_folds range-fold-spellings range-fold-spellings 8
    job expansion-error expansion_error
fi
[ "$PART" != 1 ] || finish

# ---- the kernels ----
# Each kernel's probe is translated in several rounds and must print what
# it prints under Racket in every one:
#   plain    as it is
#   derive   --derive; the log on stderr names the function and the rules,
#            and must have the line that says the derivation fired; the
#            products that it makes are calls of scm2cpp-loops.hpp
#   blas     --blas, linked with the CBLAS; the text must have the binding's
#            call (blas_syrk, blas_gemm.., lapack_..) in place of the loops
#   cublas   --cublas, on the device
#   omp      -P omp on four threads, translated with SCM2CPP_OMP_MIN=1 so
#            that every loop the dependence test accepts runs on the threads
#            even on the probes' small data
#   cuda     --cuda: compiled by nvcc, SCM2CPP_CUDA_MIN=1 so that every
#            parallel loop runs on the device
#   tables   -I y,r: the sums over those arrays read from running sums
# A probe called derive-* has --derive in the blas, cublas and omp rounds too.
# (matmul, a program of the first round, has only the lowering rounds
# here.)
have="plain derive tables${CBLAS:+ blas}${CUBLAS:+ cublas cuda}${OPENMP:+ omp}"
kernel() {   # kernel PROBE ROUNDS [DERIVED]: a job of the rounds this machine can run
    local probe=$1 round rounds=
    for round in $2; do case " $have " in *" $round "*) rounds="$rounds $round";; esac; done
    [ -z "$rounds" ] || job "$probe" kernel_rounds "$probe" "$rounds" "${3:-}"
}
kernel_rounds() {   # DERIVED: the line the derivation leaves in the log, after "derive: "
    local probe=$1 rounds=$2 derived=$3 round f why oracle=$work/probe/$1.oracle
    if ! oracle "probe/$probe.scm" "$oracle" || [ ! -s "$oracle" ]; then
        for round in $rounds; do failed "$probe-$round" "oracle: $(head -1 "$oracle.log")"; done
        return
    fi
    for round in $rounds; do
        f=$work/probe/$probe-$round; why=
        cp "probe/$probe.scm" "$f.scm"
        if kernel_round; then
            passed "$probe-$round   output=$(start_of "$f.out")"
        else
            failed "$probe-$round" "${why:0:80}"
        fi
    done
}
kernel_round() {   # one round of kernel_rounds, whose variables it reads; $why says what failed
    local flags= ccflags= libs= device=
    case $round in
        derive) flags=--derive;;
        blas)   flags=--blas; libs=$BLAS_LIBS;;
        cublas) flags=--cublas; ccflags=$CUBLAS_INC; libs=$CUBLAS_LIBS; device=on_device;;
        cuda)   flags=--cuda; libs=-lcublas; device=on_device;;
        omp)    flags="-P omp"; ccflags=-fopenmp;;
        tables) flags="-I y,r";;
    esac
    case $probe-$round in derive-*blas|derive-*-omp) flags="--derive $flags";; esac
    SCM2CPP_OMP_MIN=1 translate "$f.scm" "$f.log" $flags || { why=$(grep -m1 -E 'error|:' "$f.log"); return 1; }
    kernel_shows || return
    if [ $round = cuda ]; then
        nvcc -O2 -std=$CXXSTD -x cu -I. -include boost/operators.hpp -include boost/optional.hpp \
             -Wno-deprecated-gpu-targets -o "$f.exe" "$f.cpp" $libs
    else
        g++ $CXXFLAGS $ccflags -o "$f.exe" "$f.cpp" $libs
    fi >"$f.cc.log" 2>&1 || { why=$(grep -m1 error "$f.cc.log"); return 1; }
    # nvcc only warns of this, and the kernel leaves out what it was to do.  (The members of a struct that C++ makes
    # itself, and a function that is marked for both sides and called on one, may do that.)
    need "a kernel calls what the host alone has" \
         none -E 'calling a .*__host__ function.* from a .*(__global__ function|function\("scm2cpp::[a-z0-9_]*(<[^:]*>)? *"\))' "$f.cc.log" || return
    SCM2CPP_CUDA_MIN=1 OMP_NUM_THREADS=4 $device timeout 120 "$f.exe" >"$f.out" 2>&1 \
        || { why="the program failed: $(tail -1 "$f.out")"; return 1; }
    if [ $probe = lars ]; then
        need "a coefficient that left the path is not exactly zero" grep -q '^residue 0$' "$f.out" || return
    fi
    why=$(differ "$oracle" "$f.out")
}
kernel_shows() {   # what the translator's log and the C++ must show
    local n
    case $flags in
        *--derive*) [ -z "$derived" ] || need "not derived: $derived" grep -q "^derive: $derived" "$f.log" || return;;
    esac
    case $round in
        derive)
            case $derived in *differencing*|*invariant*) need "the products are loops" grep -q 'scm2cpp::loops::' "$f.hpp" || return;; esac;;
        blas|cublas)
            need "no BLAS call" grep -qE 'scm2cpp::(blas_syrk|blas_gem|lapack_)' "$f.hpp" || return;;
        cuda)
            need "no kernel" grep -q '__global__' "$f.hpp" || return;;
        omp)
            n=$(grep -c '#pragma omp parallel for' "$f.hpp")
            need "no loop runs in parallel" [ "$n" -gt 0 ] || return
            need "an omp directive without the runtime's team" \
                 [ "$(grep -cF '#pragma omp parallel for num_threads(scm2cpp::omp_team())' "$f.hpp")" = "$n" ] || return
            none '^#define SCM2CPP_MINIMAL' "${f%-omp}-plain.hpp" ||
                need "-P omp lost the minimal runtime" grep -q '^#define SCM2CPP_MINIMAL' "$f.hpp" || return;;
    esac
    case $probe in
        svm-liblinear)
            need "derived" none '^derive: ' "$f.log" || return;;
        derive-invariant)
            need "DRIFT derived" none '^derive: drift' "$f.log" || return
            [ $round = plain ] || need "MEMO-ROUNDS not memoised" grep -q '^derive: memo-rounds: memo$' "$f.log" || return;;
        derive-spellings)
            [ $round = plain ] || need "a spelling is not derived" [ "$(grep -c '^derive: .* differencing ' "$f.log")" = 12 ] || return;;
        matmul|derive-products)
            case $probe-$round in matmul-derive) n=26;; *-derive) n=21;; *-omp) n=22;; *) n=0;; esac
            need "other products are calls of scm2cpp-loops.hpp" [ "$(grep -o 'scm2cpp::loops::' "$f.hpp" | wc -l)" = $n ] || return;;
        derive-sweeps)
            [ $round = plain ] || need "a sweep is not derived" [ "$(grep '^derive: ' "$f.log" | grep -o differencing | wc -l)" = 9 ] || return
            [ $round = plain ] || need "a table is made again" [ "$(grep -c '^derive: \(path\|halved\): .* precompute merge ' "$f.log")" = 2 ] || return;;
        derive-steps|derive-weights|derive-scaled|derive-digits|derive-operands)
            case $probe in derive-steps|derive-operands) n=8;; derive-weights) n=9;; *) n=7;; esac
            [ $round = plain ] && return
            need "a descent is not derived" [ "$(grep -c '^derive: .* differencing ' "$f.log")" = $n ] || return
            [ $probe != derive-operands ] || need "a product is not one call" \
                [ "$(grep -oE 'scm2cpp::(loops::|blas_)(gemm|gemv|syrk)\(' "$f.hpp" | wc -l)" = 25 ] || return;;
        derive-lag-shapes)
            [ $round = plain ] || need "a table of lags is not made, or one that may not be" [ "$(grep -c '^derive: .* lower ' "$f.log")" = 7 ] || return;;
        changepoint)
            n=5; [ $round = tables ] || n=0
            need "the sums are not table reads under -I alone" [ "$(grep -c '^range-fold: ' "$f.log")" = $n ] || return;;
        patterns-tables)
            need "no table" grep -q 'scm2cpp::integral_image' "$f.hpp" || return
            need "no table of a fold" [ "$(grep -c 'scm2cpp::monoid_table<' "$f.hpp")" = 4 ] || return;;
        sparse)
            need "the row pointers are not int64" grep -q 'cspan<std::int64_t> rp,' "$f.hpp" || return;;
    esac
}
[ -n "$CBLAS" ] || job derive-blas skipped "derive-*-blas (no cblas.h)"
[ -n "$CUBLAS" ] || job derive-cublas skipped "derive-*-cublas (no nvcc, no device or no cublas_v2.h)"
[ -n "$OPENMP" ] || job omp skipped "*-omp (no OpenMP)"

# The sweeps --derive differences: residual-form kernels whose bodies
# declare their array shapes.  The derived body runs under a guard,
# (if (< p n) ..) for the lasso, with the sweep as written in the else
# branch.
sweep() {   # sweep NAME [FUNCTION]
    kernel "derive-$1" "plain derive blas cublas" "${2:-$1}: .*differencing.*guard"
}
kernel cuda-loops "plain cuda"        # loops that become device kernels, no products
kernel patterns-device "cuda"         # which vector a name means, where the device has the newest values
sweep lasso                           # coordinate descent, X p rows of n
sweep lasso-wide lasso                # p > n: the guard's else branch
sweep lasso-inc                       # r = X beta - y, r += ..: the memo moved the other way
sweep lasso-col                       # X n rows of p (numpy's C order), the sweeps walk columns: the same
                                      # derivation with the transposes on the other side (X'X by one
                                      # dsyrk, X'r, r -= X d)
sweep lasso-design                    # lasso-design.scm, behind the package's DerivedLasso: the residual and the
                                      # column norms taken inside; the norms are the Gram's diagonal (the merge
                                      # rule) and it prints derive-lasso's digits
sweep enet                            # the elastic net
sweep mt                              # the multi-task lasso
sweep mt-col                          # .. every matrix by columns (the residual n rows of ntask, updated a column
                                      # at a time): memo R'X, Gram X'X, restore R -= X (W - W0) by one dgemm
sweep mt3                             # .. at rank 3 (the tasks a grid, every array the numpy way): the residual is
                                      # updated a fiber at a time, the memo is nb x nt x p, and the products
                                      # stand in nested scopes that flatten the rank-3 names to matrices
                                      # (R'X by one dgemm, R -= X (W - W0) by another)
sweep mt-mixed                        # .. X p rows of n and the residual n rows of ntask, a row of one against a
                                      # column of the other: a product with both operands transposed, one dgemm
                                      # with both flags set, which no matmul form could spell
# A loop that gathers columns of X and Z (never written in it) and forms
# Xk'Xk, Xk'Zk, Xk'y and X'Z every round; --derive (rewrite-invariant.scm)
# forms X'X, X'Z and X'y once and gathers each round's products from them,
# the fills dropped (`invariant' in the log), and must leave DRIFT, which
# writes X, alone.  CUBE gathers two axes of a rank-3 array and ROWS
# gathers rows (tables X3'y and X X'); MEMO-ROUNDS has its pure calls
# memoised by the values their gathered arguments depend on (`memo' in
# the log, memo-call, scm2cpp.hpp's memo_get).
kernel derive-invariant "plain derive blas cublas" 'subsets: invariant$'
# The linear SVM by dual coordinate descent in primal form (svm-kernel.scm):
# --derive hoists the kernel matrix X X' and memoises x_i . w -- the
# kernel-form solver -- under (if (< n p) ..), the guard the other way
# round from the lasso's; the wide probe runs that branch.  svm-dual is
# the hand-written kernel form on the same data.
sweep svm
sweep svm-wide svm
kernel svm-dual plain
kernel svm-liblinear "plain derive"   # liblinear's solver whole (random order, shrinking by index swaps); --derive
                                      # must leave it alone: its point index is let-bound, not a loop coordinate
kernel svm-smo "plain omp"            # libsvm's SMO solver whole
kernel logistic-l1 plain              # liblinear's L1 logistic regression whole, exp and log included
kernel svr-liblinear plain            # the epsilon-SVRs: liblinear's linear one,
kernel svr-smo "plain omp"            # and libsvm's, through the SMO of svm-smo.scm
sweep nmf-half                        # NMF's half step written with the residual (nmf-cd.scm): memoises R HT over
                                      # HT'HT and distributes the residual fill through it, so R is never
                                      # formed (scikit-learn's XHt - W HHt)
kernel dbscan "plain omp"             # DBSCAN by tiled products
kernel graphical-lasso "plain blas"   # scikit-learn's algorithms with hand-written products, nothing to derive
kernel kmeans "plain blas omp"
kernel ransac plain                   # RANSAC over given subsets
kernel sgd plain                      # SGD, both default set-ups
kernel omp "plain blas omp"           # matching pursuit over the Gram; its function omp is emitted omp_scm: under
                                      # OpenMP the runtime includes omp.h, which declares a namespace omp from
                                      # GCC 16 on
kernel lars plain                     # least angle regression, "lar" and "lasso"
kernel lbfgs "plain blas cuda omp"    # scipy's L-BFGS-B as scikit-learn runs it (More-Thuente search, one entry
                                      # bounded below) under its logistic and Huber objectives
kernel gmm "plain blas cuda omp"      # EM with full covariances
kernel fastica "plain blas cuda omp"  # the parallel FastICA
kernel pca "plain blas cuda omp"      # the covariance's eigenvectors by sym-eigen.scm (dsyevd under --blas, by
                                      # lower-library-calls; in ard and fastica too)
kernel ard "plain blas derive" 'ard: invariant$'   # ARDRegression, the kept Gram formed each iteration and hoisted:
                                      # --derive must hoist HOIST 0's Gram, X'X once
kernel svm-l1 plain                   # liblinear's solve_l1r_l2_svc
kernel theilsen plain                 # Theil-Sen over given subsets, the spatial median
kernel select "plain blas omp"        # f_regression for two targets, f_classif, RFE around ridge with the Cholesky
                                      # factor downdated, the bare Gram products
kernel svd "plain blas"               # sym-svd.scm, the thin SVD by one-sided Jacobi (dgesdd)
kernel ridge-gcv "plain blas"         # RidgeCV's leave-one-out errors over a tall design's Xc'Xc, a wide one's Xc Xc'
kernel kernel-pca "plain blas omp"    # KernelPCA's kernels, centring, the dense route (dsyevr), subspace iteration
                                      # and the linear kernel through Xc'Xc; sym-eigen-top is a function
                                      # template under --blas: the directive's loop must take g++'s canonical
                                      # increment there
kernel lda "plain blas omp"           # the moments, Sw from X'X, the svd solver's eigenproblem (dsyevd) and the
                                      # eigen solver's generalized one (dsygvd)
kernel truncated-svd "plain blas omp" # TruncatedSVD over X'X and X X' (dsyevr), gram.scm's gram-ridge-solve (dposv)
kernel pls "plain blas omp"           # PLS and CCA over the cross products: both deflations, mode B's pinv from
                                      # dsyevd, the SVD of Cxy by dgesdd
kernel fa "plain blas omp"            # FactorAnalysis over the covariance: each iteration's leading eigenpairs
                                      # (dsyevr) and scikit-learn's updates
kernel linreg "plain blas omp"        # least squares from the Gram, guarded by the scaled Gram's condition (dsyevd),
                                      # and the singular values and rank behind it
kernel quantile "plain blas omp"      # quantile regression by the Frisch-Newton interior point method: each
                                      # iteration's weighted Gram (dsyrk) and Cholesky solves (dposv), an L1
                                      # penalty as rows, a design the Cholesky refuses, the vertex's square
                                      # solve by Gaussian elimination
kernel sparse "plain omp"             # A'A from CSR and CSC in blocks of rows, A A', the sparse-dense products A B
                                      # and A' C; its row pointers are int64 (int64-elements)
kernel dtw plain                      # dynamic time warping: the cost matrix whole and packed over a window, the
                                      # warp path, the window of the multi-grid solver; each line is what the
                                      # dtw of the darts library gives
kernel moving-averages "plain omp cuda"   # what scm2cpp-tfs does with a series: Gram matrix, products with the target
                                      # and fitted values of a design of moving averages, rolling sum, deviation,
                                      # minimum and maximum, each against its definition, for prices, for values
                                      # of 2^40 in front of the windows or among them, and for a NaN
kernel changepoint "plain tables"     # change points under the least-squares cost: the segmentation of least
                                      # penalised cost and binary segmentation, the cost written as sums over the
                                      # segment; -I must turn the five sums into reads of running-sum tables
                                      # formed before the searches (none without it: the searches' loops do not
                                      # count their trips)
kernel patterns-tables tables         # the tables of -I while the array changes in another way than by its name
kernel omp-template "plain omp"       # a directive inside a function template
kernel matmul "derive blas cublas cuda" # every matmul shape the lowering knows, extents of 0 as well
kernel derive-products "plain derive omp" # the products of --derive by scm2cpp-loops.hpp, and which of them stay loops:
                                      # the same numbers as by hand, to the last digit, on several threads, too
kernel auto-lasso "plain blas cublas" # lasso-auto.scm: the Gram route or the residual route by n > p, the products
                                      # matmul forms by hand; never with --derive, which would make both routes
                                      # the Gram route
# No sweep: moving averages as for/sum windows, whose Gram --derive must lower
# to running sums for each lag, under a guard of the two
# cost polynomials (both branches run); the same for a Gram written as
# sums of slice products from the start, with no design array; other designs of
# a series, seven of ten being derived; and the digits
# of such sums, where there are numbers far larger than they are or none at all.
kernel derive-tfs-moments "plain derive" 'tfs-moments: raise lower .*cost-guard$'
kernel derive-lag-gram "plain derive" 'lag-gram: lower cost-guard$'
kernel derive-lag-shapes "plain derive" 'short-and-long: lower precompute dead-fill cost-guard$'
kernel derive-lag-digits "plain derive" 'lagged: lower cost-guard$'
# What a derivation has to respect: arrays written out of sight, loops over a
# part of an axis, extents of 0.  Kernels to be derived in whole, in part or
# not at all, all with the same results.
kernel derive-traps "plain derive blas cublas" 'plain: differencing matmul guard$'
# One descent in twelve spellings, each of which has to be derived.
kernel derive-spellings "plain derive blas cublas" 'with-do: raise differencing matmul guard$'
# Two sweeps in a function, along one matrix or two, in the arms of a test and in a loop that starts the
# descent again: nine of them in seven functions, and the tables of PATH and HALVED stand in front of
# their loops.
kernel derive-sweeps "plain derive blas cublas" 'path: raise differencing precompute merge matmul guard$'
# Backwards, by numbers that are computed, with an intercept, a row or a vector that has a step of its own; the
# squared norm that NORMED divides by comes from the diagonal of the table.
kernel derive-steps "plain derive blas cublas" 'normed: raise differencing entry matmul guard$'
# Weights of the elements: in what a step adds up, in the residual, divided by, around squares, made again
# in every outer round; a residual formed where it is asked for; rows without their means.
kernel derive-weights "plain derive blas cublas" 'in-product: raise differencing matmul guard$'
# All of the scratch times a number, by itself or in one statement with a step: weights that decay, a step back
# into a ball, a gradient that has the vector itself in it.
kernel derive-scaled "plain derive blas cublas" 'by-margins: raise differencing matmul guard$'
# Many rounds in which a vector is given back the length that the steps take from it, or the residual goes to 0: what
# rounding leaves in a table would be all of it in the end, were the tables not made anew in between.
kernel derive-digits "plain derive blas cublas" 'of-length-1: raise differencing matmul guard$'
# Along rows that are made of others: without their means and over their deviations, squared, the difference of
# two; for several targets, or with means that are others in every outer round.  Each is written down in a table,
# and no product stays a nest of loops: 25 calls in eight functions.
kernel derive-operands "plain derive omp blas cublas" 'standardised: raise differencing precompute merge operand matmul guard$'

# ---- the -M wrappers, from Python ----
# The Python path runs where numpy is: the moving-average covariance
# kernel is translated with -M, the wrapper built without any boost
# include, and examples/kernel-only/tfs-fast-lasso.py must select the
# two windows its target was built from and land within tolerance of
# sklearn.
pymodule_lasso() {
    local d=$work/py/lasso; mkdir -p "$d"
    cp examples/kernel-only/{tfs-lasso-cov.scm,lasso-cov.scm,soft-threshold.scm,tfs-fast-lasso.py} "$d/"
    if translate "$d/tfs-lasso-cov.scm" "$d/log" -M \
       && wrapper "$d" tfs-lasso-cov >>"$d/log" 2>&1 \
       && (cd "$d" && timeout 300 python3 tfs-fast-lasso.py) >>"$d/log" 2>&1 \
       && grep -q "5, 20" "$d/log" \
       && grep -q "objective gap" "$d/log"; then
        passed "pymodule-lasso   $(grep -m1 'scm2cpp path' "$d/log")"
    else
        failed pymodule-lasso "$(tail -1 "$d/log")"
    fi
}
# The derived kernel through the -M wrappers, as the scm2cpp-learn
# package calls it (DerivedLasso): lasso-kernel.scm translated plainly
# and with --derive (--derive --blas where cblas.h is), both with -M,
# must give the same path on a random design, tall and wide
# (examples/kernel-only/derived-check.py).  The derive probes above
# check the same on dyadic data; this checks the std::vector
# signature and the BLAS link that the package relies on.
pymodule_derived() {
    local d=$work/py/derived flags="--derive${CBLAS:+ --blas}" v
    for v in plain derived; do
        mkdir -p "$d/$v"
        cp examples/kernel-only/lasso-kernel.scm "$d/$v/lasso_kernel.scm"
        cp examples/kernel-only/soft-threshold.scm "$d/$v/"
    done
    if translate "$d/plain/lasso_kernel.scm" "$d/log" -M \
       && translate "$d/derived/lasso_kernel.scm" "$d/log" $flags -M \
       && wrapper "$d/plain" lasso_kernel >>"$d/log" 2>&1 \
       && wrapper "$d/derived" lasso_kernel $BLAS_LIBS >>"$d/log" 2>&1 \
       && timeout 300 python3 examples/kernel-only/derived-check.py "$d/plain" "$d/derived" >>"$d/log" 2>&1; then
        passed "pymodule-derived (${flags#--})   $(tail -1 "$d/log")"
    else
        failed pymodule-derived "$(tail -1 "$d/log")"
    fi
}
# A small program through its wrapper: `module_of NAME UNIT FLAG..'
# translates the program on standard input as UNIT.scm with -M, in
# $work/py/NAME, and `calls NAME UNIT [FLAG..]` builds the wrapper and runs
# the Python on standard input beside it.
module_of() {
    local d=$work/py/$1 unit=$2; shift 2
    mkdir -p "$d"; cat > "$d/$unit.scm"
    translate "$d/$unit.scm" "$d/log" -M "$@"
}
calls() {
    local d=$work/py/$1
    wrapper "$d" "$2" "${@:3}" >>"$d/log" 2>&1 &&
        (cd "$d" && { echo 'import sys; sys.path.insert(0, "."); import numpy as np'; cat; } | python3 -) >>"$d/log" 2>&1
}
verdict() {   # verdict NAME WHY: by the status of the command before
    if [ $? = 0 ]; then passed "pymodule-$1"; else failed "pymodule-$1" "$(tail -1 "$work/py/$1/log")"; fi
}
# The loader and arrays it cannot pass as they are: one the function only
# reads is converted (data's has a constant length), one it writes is
# refused -- the writes would go to the converted copy and be lost.  std has
# a data of an array too, and the parameter of size hides the function: the
# entries call ::data, ::size.  close is C's, reverse a builtin's: close_scm and
# reverse_scm in C++, both names in Python, which has words of its own: is, from,
# and np of the loader's.
pymodule_written() {
    module_of written written <<'SCM' && calls written written <<'PY'
(define (scale! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (data v) (+ 1 (vector-ref v 0)))
(define (size size) (+ size 1))
(define (close k) (+ k 2))
(define (reverse x) (- 0.5 x))
(define (is from np) (+ from (vector-ref np 0)))
(define (max2 v w) (if (> (vector-ref v 0) (vector-ref w 0)) v w))
(define (larger v w) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref (max2 v w) 1))
(define (main) (reverse (data (vector 1.5 2.5))))
SCM
import written
assert written.data(np.array([1.5, 2.5])) == written.data([1.5, 2]) == 2.5 and written.size(3) == 4
assert written.close(3) == written.close_scm(3) == 5
assert written.reverse(1.5) == written.reverse_scm(1.5) == -1.0
assert written.is_scm(1.5, [2.0]) == written.is_scm(from_scm=1.5, np_scm=[2.0]) == 3.5
assert written.larger(np.array([1.5, 7.0]), np.array([2.0, 8.0])) == 7.0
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
    verdict written
}
# Copies of a function written as one template: the C entries stay
# one per copy, each calling the template with the vector types the
# copy was made for.
pymodule_templates() {
    local f=$work/py/templates/shapes
    module_of templates shapes <<'SCM' \
        && [ "$(grep -c '^template<typename V1' $f.hpp)" = 8 ] \
        && grep -q '::total(v_s, n)' ${f}_capi.cpp \
        && calls templates shapes <<'PY'
(define (total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (swap! v i j) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t)))
(define (rev! v n) (do ((i 0 (+ i 1)) (j (- n 1) (- j 1))) ((>= i j)) (swap! v i j)))
(define (both x n)
  (let ((c (vector 1 2 3)) (d (make-vector n 0.5)))
    (scale! c 3 2) (scale! d n 0.5) (rev! c 3) (rev! d n)
    (vector-set! x 0 (total d n))
    (+ (vector-ref x 0) (total c 3))))
SCM
import shapes
x = np.zeros(4)
assert shapes.both(x, 4) == 13.0 and x[0] == 1.0
a = np.array([1, 2, 3], dtype=np.int32)
shapes.scale(a, 3, 5)
assert list(a) == [5, 10, 15] and shapes.total_2(a, 3) == 30
shapes.rev(a, 3)
assert list(a) == [15, 10, 5]
d = np.array([1.5, 2.5])
shapes.scale_2(d, 2, 2.0)
assert list(d) == [3.0, 5.0] and shapes.total(d, 2) == 8.0
PY
    verdict templates
}
# An entry's array beside an array of constant length: x and c go
# to the same two functions, and x took c's length (an array of
# exactly three) -- the caller's five elements were read as three.
# (c holds integers, so the two functions are a copy each for it,
# and those copies' own C entries take its three elements.)
ENTRY='
(define (total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (both x n)
  (let ((c (vector 1 2 3)))
    (scale! c 3 2) (scale! x n 0.5)
    (+ (total x n) (total c 3))))'
pymodule_entry_length() {
    local f=$work/py/entry-length/entry
    module_of entry-length entry <<<"$ENTRY" \
        && grep -q '^both( scm2cpp::span<double> x,' $f.hpp \
        && ! grep -A2 '^extern "C" double scm2cpp_both' ${f}_capi.cpp | grep -q 'reinterpret_cast' \
        && calls entry-length entry <<'PY'
import entry
x = np.array([1.0, 2.0, 3.0, 4.0, 5.0])
assert entry.both(x, 5) == 19.5 and list(x) == [0.5, 1.0, 1.5, 2.0, 2.5]
PY
    verdict entry-length
}
# Two arrays of an entry through one function, one of integers (it
# is an index) and one of reals: the function is a copy per element
# type (one template), where the two used to be one type and the
# translation stopped on a floating index.  The entry of the
# previous test keeps its open length under --inference relational.
pymodule_entry_elements() {
    local d=$work/py/entry-elements
    module_of entry-elements entry --inference relational <<<"$ENTRY" \
        && grep -q '^both( scm2cpp::span<double> x,' $d/entry.hpp \
        && module_of entry-elements elems <<'SCM' \
        && grep -q '^kern( scm2cpp::cspan<double> y,  scm2cpp::cspan<int> idx,' $d/elems.hpp \
        && calls entry-elements elems <<'PY'
(define (copy! dst src n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! dst i (vector-ref src i))))
(define (kern y idx tmp itmp n)
  (copy! itmp idx n)
  (copy! tmp y n)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! tmp i (* 0.5 (vector-ref y (vector-ref itmp i)))))
  0)
SCM
import elems
y = np.array([10.0, 20.0, 30.0, 40.0]); idx = np.array([3, 2, 1, 0], dtype=np.int32)
tmp = np.zeros(4); itmp = np.zeros(4, dtype=np.int32)
assert elems.kern(y, idx, tmp, itmp, 4) == 0
assert list(tmp) == [20.0, 15.0, 10.0, 5.0] and list(itmp) == [3, 2, 1, 0]
PY
    verdict entry-elements
}
# The length of an array from Python: what the function asks for by
# vector-length, or by going through the array, copying, comparing or filling
# it, itself or in a function that it hands the array to.  It was 0, and so was
# the sum.  A function that only indexes has the pointer alone, as the kernels
# have, with --blas and --derive, too, whose products are told the sizes.
pymodule_lengths() {
    local d=$work/py/lengths
    gram_of_sizes --blas && gram_of_sizes --derive \
        && module_of lengths measured <<<"$MEASURED" \
        && grep -q '^extern "C" double scm2cpp_first(double\* v, std::int64_t n) {' $d/measured_capi.cpp \
        && calls lengths measured $CXXFLAGS <<<"$MEASURED_CALLS" \
        && module_of lengths measured -P omp <<<"$MEASURED" \
        && calls lengths measured $CXXFLAGS -fopenmp <<<"$MEASURED_CALLS"
    verdict lengths
}
gram_of_sizes() {
    module_of lengths kernel "$1" <<'SCM' || return
(define (gram x g n p) (with-arrays ((x (n p)) (g (p p))) (array-set! g (matmul (transpose x) x)) 0))
SCM
    grep -q '^extern "C" std::int64_t scm2cpp_gram(double\* x, double\* g, std::int64_t n, std::int64_t p) {' $work/py/lengths/kernel_capi.cpp
}
MEASURED='
(define (total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (first v n) (* 1.0 (vector-ref v (- n n))))
(define (hand v v-len) (+ (first v 1) (* 100.0 (total v-len))))
(define (doubled v) (total (vector-map (lambda (x) (* 2.0 x)) v)))
(define (walked v) (let ((s 0.0)) (vector-for-each (lambda (x) (set! s (+ (* 10.0 s) x))) v) s))
(define (longer a b) (let ((c (if (> (vector-length a) (vector-length b)) a b))) (+ 0.5 (vector-ref c 0) (vector-length c))))
(define (same a b) (if (equal? a b) (* 1.0 (vector-ref a 0)) -9.0))
(define (zero! v) (vector-fill! v 0.0))
(define (apart v) (let ((w (vector-copy v))) (vector-set! w 0 9.0) (+ (total w) (* 100.0 (vector-ref v 0)))))
(define (ends v) (let ((last (lambda () (vector-ref v (- (vector-length v) 1))))) (+ (last) (vector-ref v 0))))
(define (kept v) (let ((h (make-hash))) (hash-set! h 1 v) (+ 0.5 (vector-ref v 0) (vector-length (hash-ref h 1)))))
(define (picked v ix) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v (vector-ref ix i))))) ((= i (vector-length ix)) s)))
(define (count-up! c) (do ((i 0 (+ i 1))) ((= i (vector-length c)) (vector-length c)) (vector-set! c i (quotient i 2))))'
MEASURED_CALLS='
import measured as m
for a in ([1.5, 2.0, 3.0], [1.5, 2.0, 3.0, 4.0], [5.0]):
    v = np.array(a); n = len(a); s = sum(a)
    assert m.total(v) == m.total(a) == s and m.first(v, n) == a[0] and m.hand(v, v) == a[0] + 100 * s
    assert m.doubled(v) == 2 * s and m.walked(v) == sum(x * 10.0 ** (n - 1 - i) for i, x in enumerate(a))
    assert m.longer(v, np.zeros(2)) == m.longer(np.zeros(2), v) == (a[0] + n if n > 2 else 2) + 0.5
    assert m.same(v, a) == a[0] and m.same(v, a + [0.0]) == -9.0
    assert m.apart(v) == 9.0 + s - a[0] + 100 * a[0] and m.ends(v) == a[-1] + a[0] and m.kept(v) == a[0] + n + 0.5
    assert m.picked(v, np.array([0] * n + [n - 1], dtype=np.int32)) == n * a[0] + a[-1]
    m.zero(v)
    assert list(v) == [0.0] * n
c = np.array([9] * 5, dtype=np.int32)
assert m.count_up(c) == 5 and list(c) == [0, 0, 1, 1, 2]
assert m.total(np.ones((3, 4))) == 12.0 and m.total(np.zeros(0)) == 0.0'
for m in lasso derived written templates entry-length entry-elements lengths; do
    if [ -n "$NUMPY" ]; then
        job pymodule-$m pymodule_${m//-/_}
    else
        job pymodule-$m skipped "pymodule-$m (no numpy)"
    fi
done

# ---- the device, the current directory, the bindings ----
# The CUDA path runs only where a toolchain and a device exist: the
# kernel-only covariance lasso is translated, compiled by nvcc through
# the minimal runtime, and a small batched lambda path must agree with
# the same functions run on the host.
cuda_batch() {
    local d=$work/cuda-batch; mkdir -p "$d"
    cp examples/kernel-only/tfs-lasso-cov.scm "$d/cuda-lasso-cov.scm"
    cp examples/kernel-only/{lasso-cov.scm,soft-threshold.scm} "$d/"
    sed 's/tfs-lasso-cov.hpp/cuda-lasso-cov.hpp/' cuda/batch-lasso.cu >"$d/batch-lasso.cu"
    if translate "$d/cuda-lasso-cov.scm" "$d/log" \
       && nvcc -O2 -std=c++17 -I. -I"$d" -DLBATCH=512 -DLITERS=20 "$d/batch-lasso.cu" -o "$d/batch-lasso" \
               -Wno-deprecated-gpu-targets -diag-suppress 174 >>"$d/log" 2>&1 \
       && on_device timeout 300 "$d/batch-lasso" >>"$d/log" 2>&1; then
        passed "cuda-batch   $(grep -o 'speedup=[0-9.]*x' "$d/log" | tail -1)"
    else
        failed cuda-batch "$(tail -1 "$d/log")"
    fi
}
if [ -n "$CUDA_DEVICE" ]; then job cuda-batch cuda_batch
else job cuda-batch skipped "cuda-batch (no nvcc or no device)"; fi
# The translator must start from a directory that is not its own: without
# -t it reads the scm2c.typ beside scm2cpp-file.scm when the current
# directory has none (an installed copy is always run this way), and the
# files it writes must be the ones the in-tree run with -t writes.
outside_cwd() {
    local d=$work/outside here=$PWD
    mkdir -p "$d/ref"
    cp examples/bitrev-permute.scm "$d/br.scm"
    cp examples/bitrev-permute.scm "$d/ref/br.scm"
    if translate "$d/ref/br.scm" "$d/ref.log" \
       && (cd "$d" && timeout "$TIMEOUT" racket "$here/scm2cpp-file.scm" br.scm >"$d/out.log" 2>&1) \
       && cmp -s "$d/br.cpp" "$d/ref/br.cpp" \
       && cmp -s "$d/br.hpp" "$d/ref/br.hpp"; then
        passed "outside-cwd (bundled scm2c.typ)"
    else
        failed outside-cwd "$(grep -v dconf "$d/out.log" 2>/dev/null | head -1)"
    fi
}
job outside-cwd outside_cwd
# Every checked-in binding must still agree with its models: this is the
# case that catches the span rewrite eating a binding type that happens
# to spell std::vector (the parameter became a view with none of the
# class's operations).  The BLAS bindings --blas/--cublas load are
# checked the same way where their libraries are (the models are the
# products in Scheme; the C++ is the cblas / cuBLAS call).
binding() {   # binding FILE ARG..: of binding-check.rkt
    local file=$1 name run; shift
    name=$(basename "$file")
    case $name in cublas-*) run=on_device;; esac
    if $run timeout "$TIMEOUT" racket binding-check.rkt -I "$(dirname "$file")" "$@" "$file" >"$work/$name.log" 2>&1; then
        passed "binding-check $name"
    else
        failed "binding-check $name" "$(tail -1 "$work/$name.log")"
    fi
}
job binding-foo binding examples/custom-template/foo-binding.scm
job binding-vec binding examples/std-binding/vec-binding.scm
job binding-loops binding bindings/loops-binding.scm
[ -z "$CBLAS" ] || job binding-cblas binding bindings/cblas-binding.scm -l "$BLAS_LIBS"
[ -z "$CUBLAS" ] || job binding-cublas binding bindings/cublas-binding.scm -I "$CUDA_HOME/include" -l "$CUBLAS_LIBS"
finish
