# The files, what each is for, and what depends on what

A map of the tree for someone about to change it.  The pipeline
itself is described in `CLAUDE.md` (Architecture) and in `README.md`;
this file is the inventory: every checked-in source file, its role in
one or two lines, and the `require` graph between the Racket modules,
so that a change can be placed and its blast radius seen before it is
made.  Files are grouped by the stage they belong to, in pipeline
order.  The dependency lists are the module `require`s as of the
commit that last touched this file (`grep -n require *.scm *.rkt`
regenerates them).

## 1. The translator: entry point and pipeline

```
scm2cpp-file.scm                          the command line
  |-- scm-include.rkt                     (include "f.scm") splicing; read-source-forms
  `-- scm2cpp-match.scm                   scm2cpp-match-list: the pipeline and the emitter
        |-- macro-expand.scm              the program's macros and array-macros.scm's, opened
        |-- rewrite-derive.scm            --derive: loops -> array algebra -> Gram form -> contract
        |     |-- one-spelling.scm          loops, calls and names as the rules below know them
        |     |-- rewrite-invariant.scm     products of loop-invariant arrays, tabulated once
        |     |-- rewrite-raise.scm         R1-R10, plain loops raised into the algebra
        |     |-- rewrite-driver.scm        the fixpoint over the improvement rules
        |     |     |-- rewrite-incremental.scm   finite differencing (the derivation proper)
        |     |     |-- rewrite-normalize.scm     cost-neutral rewrites exposing folds
        |     |     |-- rewrite-precompute.scm    hoist a loop-invariant fold; fold-of-fold
        |     |     |-- rewrite-lagsum.scm        lag-indexed prefix tables for slice sums
        |     |     |-- rewrite-contract.scm      array contraction of user temporaries
        |     |     |-- rewrite-cost.scm          the polynomial cost model the gates share
        |     |     `-- rewrite-raise.scm
        |     `-- rewrite-incremental.scm
        |-- rewrite-blas.scm              --blas/--cublas: contractions -> gemm / gemv / syrk
        |-- rewrite-rangefold.scm         range folds (for*/sum) -> table reads
        |-- rewrite-cxx.scm               what C++ would read differently -> Scheme that means the same
        |     `-- scope.scm                 which binding a name means
        |-- rewrite-forms.scm             forms the emitter does not take as they are
        |-- closure-boxes.scm             closures that are still there when their scope is left, and boxes
        |     `-- held-vectors.scm          vectors in tables, lists, promises, arrays: which need a box
        |-- counted-loops.scm             a loop with an index and numbers that change -> a do over the index
        |-- let-floating.scm              a let, a begin or a loop inside an expression -> in front of the statement
        |-- write-analysis.scm            what the program writes, and who can see it
        |-- vector-flow.scm               which names may be one vector, over the whole program
        |-- loop-dependence.scm           may the iterations of a loop run in any order
        |-- integral-image.scm            box folds as table reads (-I)
        |-- shape-templates.scm           the copies of a function as one C++ template
        |-- custom-binding.scm            --binding and the bindings/ files
        |-- type-infer-match.scm          the inference front end (HM by default)
        |     |-- type-infer-hm.scm         algorithm W
        |     |-- type-infer-rel-bridge.scm SCM2CPP_RELATIONAL=1: the relational route
        |     |     `-- type-infer-rel.scm    the relational inferencer (rkanren)
        |     `-- (utilities below)
        |-- scm2cpp-function.scm          a definition's name, a variable's template parameter name
        |-- schlep-name.scm / schlep-base.scm   name mangling and declarations (from Schlep)
        `-- alpha-conv.scm, type-symbols.scm, type-infer-util.scm, onlisp.scm,
            slib-plt.scm, list-util.scm, cl-util.scm, alist-util.scm
```

| file | role | requires |
|---|---|---|
| `scm2cpp-file.scm` | The command line.  Parses the flags (`-t`, `-M`, `-I`, `-P`, `--derive`, `--blas`, `--cublas`, `--binding`, `--llm-hints`, `-S`, `-N`, `--inference`), turns each into an environment variable (`SCM2CPP_*`), calls `scm2cpp-match-list` once, writes `<base>.hpp` / `<base>.cpp`, and with `-M` also `<base>_capi.cpp` and `<base>.py`.  `-I` takes its names separated by spaces or by commas.  No rewriting happens here: every optimisation runs inside `scm2cpp-match-list` and is selected by the variables. | `scm2cpp-match.scm`, `alpha-conv`, `schlep-name`, `scm-include.rkt` |
| `scm2cpp-match.scm` | The pipeline and the emitter, one large scope.  `scm2cpp-match-list` = derive-source-maybe -> lower-blas-maybe -> macro expansion -> `same-in-cxx` (`rewrite-cxx.scm`) -> `rewrite-named-let` (the pre-pass) -> `counted-loops` (`counted-loops.scm`) -> `long-lived-closures`, `long-lived-vectors` (`closure-boxes.scm`) -> `assign-convert` (boxes for captured, assigned variables) -> lower-range-folds-maybe -> save-scm-maybe -> `empty-lists-by-name` (`rewrite-cxx.scm`) -> `scm2cpp-match-values` (inference, then C++ per top-level form: `cdeffun`, `clambda`, `cloop` (a named let that is a loop), `cstat`, `cexp`).  The mutation summaries behind constness are `write-analysis.scm`'s; the integral images of `-I` are `integral-image.scm`'s; which loop may run in parallel is `loop-dependence.scm`'s answer.  Also holds the parallel back ends (`-P`, `--cuda`), the minimal-runtime decision, and a `module+ test` (the suite's `match-unit`). | `alist-util`, `list-util`, `schlep-name`, `alpha-conv`, `type-infer-util`, `rewrite-derive`, `rewrite-blas`, `rewrite-rangefold`, `rewrite-cxx`, `rewrite-forms`, `closure-boxes`, `counted-loops`, `one-spelling`, `let-floating`, `write-analysis`, `vector-flow`, `loop-dependence`, `held-vectors`, `shape-templates`, `scope`, `custom-binding`, `type-symbols`, `type-infer-hm`, `type-infer-match`, `scm2cpp-function`, `macro-expand`, `array-macros`, `integral-image`, `sexp-walk`, `out-of-sight` |
| `scm-include.rkt` | `read-source-forms` / `read-source-string`: the one reader of a source program.  Splices a top-level `(include "file.scm")` in place, relative to the including file, once per program.  Every consumer of a program (translator, oracle, relational gate, proposers, tests) goes through it. | -- |
| `macro-expand.scm` | `expand-macros`: the program without its macros, its own (`define-macro`, `defmacro`, `define-syntax`, `define-syntax-rule`) and the layer's (`array-macros.scm`; what the program defines under one of those names has its place).  A macro is a procedure from a use to a form.  `scope.scm` opens the uses, as it knows where a name is a variable's instead, and makes each symbol of a macro's own, by `gensym` or from a template, a variable of its own, spelled `k1`, `k2`, .. in each function; a name for a value that is as good in place goes again (`without-idle-names`).  `case` and quasiquote are opened with them, into `cond` and `list`, and no later stage knows of either.  A use that its macro refuses stops the translation (`macro expansion failed`).  `expand-own-macros` opens the program's own (`macro-names`) and leaves the layer's: what the derivation and the lowering to BLAS calls read; not where one of them has a name that `with-arrays` reads itself (`read-by-with-arrays`: `row`, `scale`, ..), with a note.  Has a `module+ test`. | `scope.scm`, `array-macros.scm`, `rewrite-cxx.scm` (`effects-in`) |
| `array-macros.scm` | The array-and-fold layer, a table of macros (`layer-macros`): `range-for`, `range-fold`, `range-sum`, `for/sum`, `for/fold` and the like, and `with-arrays`, which replaces every form of the algebra inside its body by its loops (`walk`, a clause for each form, over `element` and `place`: the element of an array expression, and where it is stored): `array-ref`/`array-set!`/`array-inc!`/`array-dec!`/`array-mul!`/`array-div!` (cell and elementwise; `*=` and `/=` also by a scalar), `array-sum`/`array-reduce`/`array-dot`, `box` and `sub` (prefix and hyperrectangle sums), `row`, `col`, `slice`, `scale`, `row-inc!`/`row-dec!`, `array-gather!`/`array-permute!`, and the whole-array products `contract` and `matmul`/`transpose` (the Gram expands to the upper triangle plus mirror).  Every program has them, and so has the oracle, but for those that Racket has itself: what an expansion computes is therefore checked here, against a reading of the forms without loops (`module+ test`).  The head comment is the reference. | -- |
| `scm2cpp-function.scm` | Two helpers: the name a definition gives its function, and the C++ template parameter named after a variable (`var-name-to-template-type-name`). | -- |
| `schlep-name.scm` | Name mangling (a C++ keyword and a function of the C library get the suffix `_scm`; `c-global-names`: so does a function or a variable of the top level under any name that the headers have there; `library-function-names`: the names that std and Boost have too), declarations (`declare-names` reads the `-t` type file).  Derived from Aubrey Jaffer's Schlep `scm2c`. | `schlep-base`, `slib-plt` |
| `schlep-base.scm` | The Schlep globals (input/output names, current procedure, output line counter, `report`). | -- |
| `scm2c.typ` | The type-declaration file passed with `-t`: name patterns to C types, Schlep's format. | -- |

### Type inference

| file | role | requires |
|---|---|---|
| `type-infer-match.scm` | The front end: alpha-conversion, then either HM or the relational bridge; converts the result into the environment the emitter reads (`var-env->type`, `type->ctype`). | `rel-util`, `type-infer-rel-bridge`, `alist-util`, `cl-util`, `list-util`, `onlisp`, `alpha-conv`, `type-symbols`, `type-infer-util`, `type-infer-hm`, `type-rel-util` |
| `type-infer-hm.scm` | Hindley-Milner (algorithm W), `derive-type-hm`: same contract as the relational `derive-type`, the default since `--inference hm`. A number's type is a lower bound: a real found later reaches whatever takes the value (`flow!`, `above`).  The empty list is a list of what the lists have that stand where it does, or the end of a stream (`empty-list`). | `type-symbols`, `custom-binding` |
| `type-infer-rel-bridge.scm` | `SCM2CPP_RELATIONAL=1`: runs `type-infer-rel.scm` on the program as read, its own macros expanded and the layer's not (re-reads the source file, hence `SCM2CPP_SOURCE_FILE`), and converts its answer into the emitter's vocabulary. | `type-infer-rel`, `type-symbols`, `scm-include.rkt`, `macro-expand` |
| `type-infer-rel.scm` | The relational type inferencer: a pile of `conde` clauses over rkanren, runs forwards (types from terms) and backwards (terms from types).  Its numeric tower is one `number` type (see its head comment). | rkanren (vendor) |
| `type-infer-util.scm` | The environment machinery both inferencers share: unknown-type variables, environment update, type unification helpers. | `alist-util`, `list-util`, `alpha-conv`, `type-symbols`, `schlep-name`, `rel-util`, `onlisp`, `cl-util` |
| `type-rel-util.scm` | Relational helpers over the numeric type order (`number-typeo`). | `type-symbols` |
| `type-symbols.scm` | The type vocabulary: type symbols, the numeric order, C type names (`ctype-alist`). | -- |
| `alpha-conv.scm` | Alpha-conversion of a program, the statements of the top level gathered into `main` (`extract-main`), the primitive operator signatures (`op-num-num->num`, ...), and the names the translator gives a meaning of its own (`translated-primitives`; with the other builtins `scheme-primitive?`: never a free variable of a lambda). | `schlep-name`, `list-util`, `cl-util` |
| `custom-binding.scm` | User bindings for C++ templates (`--binding`, and the `bindings/` files under `--blas`/`--cublas`): a type constructor for the inference, an operation table for the emitter, a Scheme model per operation, test programs.  Declarations are data. | `type-symbols` |

### The derivation (`--derive`) and the products (`--blas` / `--cublas`)

| file | role | requires |
|---|---|---|
| `rewrite-derive.scm` | `derive-program`: the functions of a program, each first in the one spelling of `one-spelling.scm`, then, where no sweep was differenced, with the calls opened as well (`calls` in the log); one that no rule has a use for goes on as it was written.  `derive-forms` and both: per function with a `with-arrays` declaration, unless something happens to one of its variables that the text does not show (`text-tells-all?`), put each declaration where its array is bound (`declared-where-bound`), raise the loops, find the scratches, run the driver, then `fold-matmul` the loop nests of the Gram, the memo build and the restore into `(contract ...)` forms (one rule, any rank, either view) and guard the derived body by `(if (< p n) ..)` over the original; each `with-arrays` by itself wherever it stands (`derived-in`): in an arm of a test, with the loop around it if there is one (`promised`: that it has a round), and cut in parts where two sweeps are to be faster under different tests (`derive-region`); a body with no sweep (tables, a Gram) runs the driver's other rules and stands against the original by the two cost polynomials, statically or by `(if (< COST-DERIVED COST-ORIGINAL) ..)` at run time (`cost-tests`; `cost-guard` in the log); in front of either, that no table has a size below 0 (`size-tests`) and that what is computed before the loops is computed in them as well (`tests-for-early`, `rewrite-incremental.scm`); logs which rules fired. | `rewrite-driver`, `rewrite-raise`, `rewrite-incremental`, `rewrite-invariant`, `rewrite-cost`, `sexp-walk`, `rewrite-lagsum`, `out-of-sight`, `array-macros`, `one-spelling` |
| `out-of-sight.scm` | Who touches a variable: by the text of a function (`names-written`, `mentions`, `names-apart?`), and out of sight -- by another name of its vector, in a closure, in a function for which it is a variable of the top level (`changed-out-of-sight?`, `used-out-of-sight?`).  The rules of the derivation go by names, so they ask here before they keep a value or leave out a write.  The answers are `vector-flow.scm`'s, about the program as it goes on without a derivation (`follow-as-is!` in `scm2cpp-match.scm`).  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `write-analysis`, `vector-flow`, `custom-binding`, `sexp-walk` |
| `rewrite-invariant.scm` | `hoist-invariant-products`: in a loop, a product (`matmul` or `contract`) whose operands are arrays the loop never writes, or gathers of them at any rank (`a[v..] = x[u..]`, each axis of x a loop variable or an expression of one), becomes a lookup in a table over the full axes, formed once before the loop's first use (lazily, under a flag); a fill nothing else reads is dropped (`invariant` in the log). `memo-invariant-calls`: a pure call with a loop in it, on invariant or filled arrays, becomes `(memo-call M (f ..) KEY ..)` keyed by what varies (`memo`). Run by `derive-forms` before the differencing. | `sexp-walk`, `out-of-sight` |
| `one-spelling.scm` | `in-one-spelling`: a program as the rules of the derivation read it, whatever its author likes better.  In each function with a `with-arrays`: `for/fold` and a named let are a `do` over the index with `set!` sums (`counted-loops.scm`), and every loop that counts goes from 0 up to `(= i N)`, from whatever number, in whatever direction (if the order makes no difference) and by whatever comparison it was written; the calls of a function that is given one of the arrays are opened, if asked for; another name for an array, one for the start of a row and a place that is moved on in every round are what they stand for; an index has one name for each range, and what may be no number a name of its own.  What a rewrite would change -- a variable that is assigned, an element that is written before it is asked for, a call in the end of a loop -- stays. | `macro-expand`, `array-macros`, `rewrite-forms`, `counted-loops`, `scope`, `rewrite-cxx`, `sexp-walk`, `rewrite-raise`, `rewrite-incremental`, `out-of-sight` |
| `rewrite-raise.scm` | Loop raising R1-R10: the inverse of the macro expansions, applied only where the expansion is exactly what stands there (`do` -> `range-for`, flat index -> `array-ref` when the declared width matches, accumulation -> `array-sum`, self-update -> `array-dec!`/`row-dec!`; R8: a `for/sum` over a window -> `array-sum` of its slice; R10: a loop of several assignments -> one for each). | `rewrite-incremental`, `rewrite-normalize`, `sexp-walk`, `out-of-sight` |
| `rewrite-driver.scm` | `derive-fixpoint/log`: alternate the improvement rules over a statement list until none fires (`try-differencing`: a loop, further in if need be, and the sweeps behind it along the same matrix with it; and `try-prefix`: slice sums of a read-only vector as differences of its prefix sums, the range fold in the algebra); restoration of the scratch after the liveness pass; `lower-replacement`. | `rewrite-incremental`, `rewrite-precompute`, `rewrite-normalize`, `rewrite-lagsum`, `rewrite-contract`, `rewrite-cost`, `rewrite-raise`, `sexp-walk`, `out-of-sight` |
| `sexp-walk.scm` | Small walks over S-expressions the rewrite passes share (`walk-collect`, `subst`, `tree-map`) and index arithmetic (`plus`, `minus`, `unit-offset`).  None knows a form of the language. | -- |
| `rewrite-incremental.scm` | Finite differencing over the array algebra: grow the expression around each read of the scratch vector, difference the update into a memo over a hoisted Gram matrix (`incrementalize`, `degree`, `pure?`), one for each form of the expression (`family`) and a matrix for each pair of a form and a matrix that the scratch is updated along (`design`); which loop variables a table may have an entry for each value of (`coordinates`), and what must hold for a value to be computed before the loops (`tests-for-early`). | `sexp-walk`, `out-of-sight` |
| `rewrite-normalize.scm` | Cost-neutral rewrites (inlining a pure fill, `elem->vexpr`) that expose folds for the other rules. | `rewrite-incremental`, `sexp-walk`, `out-of-sight` |
| `rewrite-precompute.scm` | Two generic rules: hoist a loop-invariant pure fold into a table; read a table that is a part of another, or the same, from that one. | `rewrite-incremental`, `sexp-walk`, `out-of-sight` |
| `rewrite-lagsum.scm` | Slice-product sums answered from one prefix table indexed by lag; a window whose length may be below 0 has a test (`window-sum`, `never-negative?`). | `sexp-walk`, `rewrite-incremental`, `out-of-sight` |
| `rewrite-contract.scm` | Array contraction of a user temporary produced and consumed under one syntactic discipline: each row is made as a whole before any of it is read, and nothing else about the loops depends on their order. | `rewrite-incremental`, `sexp-walk`, `out-of-sight` |
| `rewrite-cost.scm` | The polynomial cost model (`--cost speed` / `memory`) the rule gates compare against; a loop body costing by its own index is summed over it (`sum-over`); whether one program is more work than another whatever the sizes are, and ever more so (`outgrows?`). | `sexp-walk` |
| `rewrite-blas.scm` | `lower-blas-forms`: each `contract` form (and each `matmul`, desugared to one) becomes one call of `blas-gemm!`, `blas-gemv!`, `blas-syrk!` or `blas-gemm-batched!` (leading labels shared by both operands) with the transposition flags read off where the summed labels sit; a product into one of its own operands, or one that its target is multiplied or divided by, is made in a temporary first; under cublas the matrix operands are uploaded once per scope, if nothing changes them there, or per call.  `lower-library-calls`: a call of a Scheme function of `examples/kernel-only/` that the loaded binding has an op for becomes that op (`sym-eigen` as `lapack-syevd!`, LAPACK's dsyevd), the definition staying for the oracle and the builds without it; one of the program's own under that name, whose parameters have other names, stays.  Has a `module+ test`, run with the suite's `match-unit`. | `out-of-sight`, `macro-expand` |
| `rewrite-rangefold.scm` | `lower-range-folds`: on the expanded program, every spelling of a range fold (loops by hand, rows read in place or bound by a let, the loops in any order, sums of sums as nested for/sum or do write them, the macros' expansions) first raised to one sum form `(%range-fold ADD Z V axes ORIG)`, and what is not rewritten put back as `ORIG`; then (by default; `--plain` off, `-I NAME` narrows) a range fold -- a fold under + or a componentwise add (its inverse written as `NAME-inverse`) of a vector, or a vector of vectors to any depth, over one half-open range per axis (the subscript the counter plus or minus an offset), as `for*/sum` and `for/sum+` expand -- inline or as the body of a kernel function, over an array that a loop around it does not change (`may-change?`), becomes an inclusion-exclusion read of a table of origin folds formed before that loop, guarded so a box outside the table takes the loops as written.  Only where the loops between fold and table count, the size of the box is known (where the loop changes it, as it is half way through) and the boxes do not just lie side by side, like the rows of a matrix; the table is formed only when, before the loop, the folds are seen to add 6 times the array's elements for each axis -- else it has no elements.  Integer tables under + are int64. | `sexp-walk`, `write-analysis`, `vector-flow`, `scope`, `rewrite-cost` |
| `rewrite-cxx.scm` | `same-in-cxx`: the source-to-source passes that run first on the expanded program, each writing a form C++ would read differently as Scheme that means the same in both -- a name defined twice at the top level (`defined-once`: refused), a copy of a vector made on the spot, or of a choice (`copies-where-made`), a function of the program's under a builtin's name (`own-functions-apart`), an exact fraction (`fractions-to-doubles`), a second name for a top-level vector (`one-name-per-global`), a definition after a statement of the top level and a `main` the program calls itself (`top-level-in-order`), constant arithmetic beyond 32 bits, a list spelled by `cons`, `cadr` (`list-elements`), a name of the top level for the empty list (`empty-list-by-itself`), a table made in the middle of an expression (`tables-by-name`), a lambda called where it stands (`lambdas-on-the-spot`), a `set!` that changes nothing (`idle-sets-out`), a constant-length vector assigned one of another length (`dynamic-when-resized`), a vector of numbers that is given its rows later (`rows-from-the-start`), a function that hands back its own argument or a top-level vector (`returned-parameters`; one that gives one of several is left to `held-vectors.scm`), a vector that has a name as the default of a `hash-ref` (`entries-or-vectors`: a choice), a vector parameter that is assigned (`assigned-parameters`: it gets a variable), a second name for a vector given by a `define` or inside an expression (`names-by-let`, which makes it a `let`, of a number where a loop or a `let` in an arm chooses the vector: `by-number`), a row of an array that is chosen (it gives the array a name there; elsewhere `rows-of-choices`), a vector, row or list that a function called replaces while a name still stands for the old one, or while `map`, `for-each` or a loop goes through it (`keep-replaced-vectors`: a copy, or the mark `(scm2cpp-kept V)` for a box), a clause of `cond` that is a test alone (`cond-results`), `(or A B)` for its value, argument order (`order-arguments`, over `effects-in`: what evaluating an expression assigns, writes or prints), names C++ would spell alike, a local in a lambda spelled like a top-level variable, a global defined after its reader -- and `note-big-elements` (64-bit elements), and `empty-lists-by-name`, the last of all: a name for each `'()`, under which inference types it.  Has a `module+ test`, run with the suite's `match-unit`. | `scope`, `schlep-name`, `custom-binding`, `alpha-conv` |
| `rewrite-forms.scm` | The source-to-source passes that run after `same-in-cxx` and before inference: `operator-values` (`+`, `max` or `car` handed on as a value), `take-int64-elements` / `note-big-elements!` (the names whose elements are 64-bit), `one-function-per-vector-shape` (a copy of a function for each element type of vector it is called with; the shapes come from `derive-call-shapes` in `type-infer-hm.scm`), `rewrite-named-let` (a named let that calls itself in one place, at its end, as a `do` loop), `index-repointed-rows` (a name moved from row to row of one array, or captured: its index, unless the array may get another row meanwhile), `assign-convert` (boxes for captured, assigned variables, a new one each round for a loop's); and readers of forms the emitter shares (`sexp-free-var`, `bound-names`, `assigned-names`). | `alpha-conv`, `rewrite-cxx`, `write-analysis`, `type-infer-hm`, `scope`, `schlep-name` |
| `closure-boxes.scm` | Closures that are still there when the scope they were made in is left: returned, stored in a variable, a vector or a table from outside, held by another such closure, promises.  `long-lived` finds them and what they read, a fixpoint over the program's functions.  Two passes before inference: `long-lived-closures` (a call that hands a vector to the function whose closure reads it later: the function's body; a local function that lives on: a lambda; one that makes the closures which call it, or that is one of several that call one another: a function of the top level, given what it reads, whose name `lifted-functions` has for `-M`; one that calls a later one: after it) and `long-lived-vectors` (the vector, list or hash table in a `scm2cpp::box` beside its name, held by every copy of the closure).  The second also writes the boxes that `held-vectors.scm` asks for, warns of a copy that can be told from the vector, and stops the translation where a write would be lost.  Has a `module+ test`, run with the suite's `match-unit`. | `held-vectors`, `rewrite-cxx`, `rewrite-forms`, `schlep-name`, `alpha-conv`, `scope` |
| `held-vectors.scm` | Vectors that something other than a name holds: a hash table, a list, a promise, a closure's value, an array of vectors, a variable that `set!` gives another one.  C++ containers hold copies, so where such a vector is written the holder needs boxes, and so does each name that gives it a vector or takes one from it.  `held-vectors` works out which expressions may give one vector (a union over the program's calls, variables and holders), which of them are written, and which copies could be told from the vector; an array of vectors, a loop's variable or a function giving one of its arguments is a holder only where that is so, and the question is asked again until nothing is left.  A copy of a vector that no name is used for again is the vector itself (`done-with?`).  The answers are per binding and expression (`held-variable?`, `held-gives?`, `held-fetch?`, `held-call?`, `held-put?`, `held-replaced?`, `held-copied?`), with notes of the copies nothing can be done about.  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `rewrite-forms`, `custom-binding`, `scope` |
| `shape-templates.scm` | `merge-shape-copies`: on the finished header and source, writes the copies `one-function-per-vector-shape` made of a function as one template over its vector arguments (`template<typename V1, typename T1 = scm2cpp::wider_t<std::int64_t,scm2cpp::elem_t<V1>>>`) when their texts differ only in types and every such type follows from the vectors (`elem_t`, `wider_t`, `held_t` in `scm2cpp.hpp`); calls of a merged function are written `::name` so that argument-dependent lookup cannot pick a `std::` function; a length written out as a number becomes `scm2cpp::len_of<V1>()`; a parameter, a view in the copies and the caller's own container in the template, is written as a view where `scm2cpp::copied` takes it and as an operand of `?:` (`views-written-out`); a group that does not fit stays as its copies.  Under `-M` the C entries stay one per copy and call the template (`scm2cpp-file.scm`, `shape-merged-copies`); with `--cuda` a function that launches a kernel stays as copies; not under `-P gpu`, `acc`, `thrust` | -- |
| `scope.scm` | `resolve-scopes` gives every local binding of a program a symbol of its own (uninterned, spelled as written), so that between it and `unresolve-scopes` a table kept by name is kept by variable; the bindings are in a table (`scope-binding`: kind, owning function, parameter index).  `unresolve-scopes` puts the interned names back and checks that every name still means the binding it meant, respelling a binding that has come in the way.  Given a procedure that opens a macro's use, `resolve-scopes` expands the program on its way (`macro-expand.scm`).  Has a `module+ test`. | -- |
| `counted-loops.scm` | `counted-loops`: a named let, or a `do` of several variables, that has one end, an index and numbers (or truths) that change from round to round, as a `do` over the index with a `set!` in its body for each of the others, `(let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) .. (set! s ..)) s)`.  That is the shape in which `loop-dependence.scm`, the kernels and `rewrite-rangefold.scm` know a loop, and C++ has a `for` for it.  A loop stays as it is where the assignments would need a temporary, where one of its variables is a vector, a list or a box or is held by a closure, and where the end asks for the index.  The sum of an inner loop that starts as that of the outer one is the same variable.  Also what the emitter asks of a loop that it writes itself: which variable counts (`counter`) and the head of a named let (`loop-head`).  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `rewrite-forms`, `scope` |
| `let-floating.scm` | `floated`: a statement with what one of its values needs before it -- the variables of a `let`, the statements of a `begin`, a `do`, a named let that is a loop -- put in front of it, one at a time; only from where a value is asked for in any case, an argument, a test, the first term of an `and`.  C++ has declarations and loops where a statement stands.  The emitter tells it which operators evaluate their arguments, and what is to stay, and gives the variables names that nothing in the statement has (`unnested`, `named-apart` in `scm2cpp-match.scm`).  Has a `module+ test`. | -- |
| `write-analysis.scm` | What the program writes, found on its text before any C++ is written: the mutation summaries (`mutation-summary`: per function, the parameters it may write, a fixpoint over calls; `stmt-writes?`, `expr-mutated-params`), the names a `let` binds to its array's own rows (`row-alias-root`, `row-alias?`), the names that are second ones for a vector -- by `let`, a test, a loop's variable (`second-names`, `alias-roots`) --, parameter liveness (which written parameters a caller can see, by any name, in a closure, or as a row it handed over: `function-output-params`, `function-scratch-params`), and the vectors whose length a function may ask for (`lengths-asked`, for the C entries of `-M`).  `compute-param-liveness!` fills all of them for one program; what the types say of a name (`kind-by-type`: a vector, a number, a box) the emitter hands in (`types-by!`).  The emitter has them made of the program after `alpha-conv.scm`, where each binding has a name of its own; those about second names are kept by the function too (what stands outside every function is `main`'s).  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `custom-binding`, `alpha-conv` |
| `vector-flow.scm` | Which names may be one vector, for the dependence test: `(vector-set! v i (vector-ref u (- i 1)))` must not run on threads if u and v are one, and they may be by an assignment, a call, the rounds of a loop, a table both came out of, in whatever function.  `follow-vectors!` follows the vectors of the whole program after `compute-param-liveness!`, `one-vector` names those a function's name may share its vector with; parameters that get their vectors at one moment are one only if a single call may give them one.  Also what a function does that the loop calling it does not show: the top-level variables it reads and writes (`fn-globals-read`, `fn-globals-written`), whether it forces a promise or calls a function that may be any, or only prints (`fn-acts-unseen`); and `may-change?`: may a piece of code change a vector, by any of its names, there or in what it calls, or give the name another one -- what a table of sums, formed once and read later, has to ask; `may-use?`: or read it.  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `write-analysis`, `alpha-conv`, `custom-binding` |
| `loop-dependence.scm` | The dependence test behind `-P omp`, `gpu`, `acc` and `--cuda`: `loop-independent?` says whether the iterations of a `do` loop may run in any order -- the loop does not move where it starts or ends, every element written provably belongs to its iteration alone, nothing written is read elsewhere, no output, no call that may write what the loop does not show -- and gives the reductions it needs, `(X . +)` or `(X . *)`; what it does not understand counts as a dependence.  It reads the loop's text and the tables of `write-analysis.scm` and `vector-flow.scm`; types only where a row could pass for a number.  `loop-trip-count` and `inner-work` give the back ends the loop's size, and `needs-a-round?` says of a count whether it may be asked for where the loop has no round.  Has a `module+ test`, run with the suite's `match-unit`. | `rewrite-cxx`, `custom-binding`, `write-analysis`, `vector-flow` |
| `integral-image.scm` | The integral-image rewrite (`-I`): a loop nest that fills an array with the fold of another over the box from the origin becomes a table built once and one read per element (`integ-boxsum-nest`), and nests of one sequence over the same array share the table (`with-integ-share-plan`) where nothing from the first to the last changes the array.  How a variable and an expression are written in C++, and what the source calls a variable (for the names given to `-I`), and whether a statement may change an array (`may-change?`), is handed in by the emitter. | -- |
| `bindings/cblas-binding.scm` | The ops above declared for `<cblas.h>` with their Scheme models; the C++ is `scm2cpp-blas.hpp`. | -- |
| `bindings/cublas-binding.scm` | The same ops with the matrix operand on the device (`dmat-upload`); the C++ is `scm2cpp-cublas.hpp`. | -- |
| `bindings/cuda-binding.scm` | The same ops for `--cuda`, on device-resident arrays; the C++ is `scm2cpp-cuda.hpp`. | -- |
| `scratch-internalize.scm` | The liveness pass's consumer: a scratch parameter (written, never read afterwards) leaves the signature and is allocated inside the function.  Checked by `test-internalize.rkt`; not on the default path. | `write-analysis.scm`, `sexp-walk.scm` |
| `block-equiv.scm` | Do two write-free blocks compute the same value?  Used by `repeat-scan.rkt`. | `custom-binding.scm` |

### Utilities (no translator logic)

| file | role | requires |
|---|---|---|
| `list-util.scm` | Tree and list helpers (`map-tree`, `copy-tree`), and stacks: boxed (`stack-push!`, `stack-top`) and in a variable (`lstack-push!`). | -- |
| `alist-util.scm` | Association-list updates (`alist-cons-update`, ...). | -- |
| `cl-util.scm` | Common Lisp's `sublis` (`cl:sublis`). | -- |
| `rel-util.scm` | Relational list helpers over rkanren (`listo`, `memo`, `foldlo`, ...). | `alist-util`, `list-util` |
| `onlisp.scm` | `atom?`, after Paul Graham's On Lisp. | -- |
| `slib-plt.scm` | SLIB's filename patterns (`filename:match??`) and `substring?` for Racket (Aubrey Jaffer). | -- |

## 2. Runtime headers (what the generated code includes)

| file | role |
|---|---|
| `scm2cpp.hpp` | The single runtime header: streams (`stream_cell<T>`), memoising promises (`promise<F,T>`, `make_promise`, `force`; the copies of a promise have one state), `list<T>` (a list with one type of element, whose copies share the nodes), `integral_image<T,N>`, `make_array`, the views `span` / `cspan` (a vector somebody else holds) and `ref` (a name that can be given another array).  Under `SCM2CPP_MINIMAL` (numeric kernels) it is std-only and nvcc takes it. |
| `scm2cpp-blas.hpp` | The four binding ops as cblas calls: `blas_gemm` (dgemm with flags, alpha, beta), `blas_gemv`, `blas_syrk` (dsyrk + mirror), `blas_gemm_batched` (a loop of dgemm over contiguous slabs). |
| `scm2cpp-cublas.hpp` | The same ops as cuBLAS calls over a `device_matrix` uploaded once. |
| `scm2cpp-cuda.hpp` | The `--cuda` runtime: the registry of device mirrors (`dev`, `need_host`, `wrote_dev`, `wrote_host`, `fresh`, `end_call`; `then` and `argument` for a device call in the middle of an expression), the sums of a kernel (`sum_slots`, `sum_block`, `sum_of`), `min_trip`, the products on device arrays, `SCM2CPP_CUDA_DEBUG`. |
| `usage.cpp`, `list-test.cpp`, `equal-test.cpp` | Hand-written examples of the runtime header. |
| `ideal/stream-ideal-new.cpp` | The intended shape of generated code for delayed streams, written by hand. |

## 3. Tests

`run-tests.sh` is the suite (`./run-tests.sh`, expect `PASS=509 FAIL=0`;
437 on CI, which has no CUDA device, no `cblas.h` and no numpy; `--part 1` and
`--part 2` are its two halves, `--only REGEX` the checks whose names match).
Each check is a `job` with files of its own under the work directory, `-j N` of
them at a time; `late` checks read what others wrote and run at the end.  In the
script's order:

1. Analysis unit checks, no compiler: `test-liveness.rkt`,
   `test-incremental.rkt`, `test-internalize.rkt`,
   `test-precompute.rkt`, `test-normalize.rkt`, `test-lagsum.rkt`,
   `test-derive.rkt`, `test-contract.rkt`, `test-cost.rkt`,
   `test-raise.rkt`, `test-rel-infer.rkt` (each requires the module it
   names, see the graph above), `test-files-doc.rkt` (this inventory
   against the tree); `match-unit` (`raco test
   scm2cpp-match.scm`); `doc-unit` (`raco scribble
   scribblings/scm2cpp.scrbl`, whose `eval:check` examples run);
   `random-loops`, `random-programs` and `random-kernels` (with
   `--derive`), a few seeds of the tools below (the last two do compile).
2. The programs (`programs`): those of `CASES=` and the small ones of
   `probe/patterns-*.scm`, each translated, compiled, run, and its
   output diffed by `test-oracle.rkt` against the same program under
   Racket (numbers to a tolerance).  Then the same programs under
   `--inference relational` (`<name>-rel`), and the small ones under
   `-P omp` (`<name>-omp`).
3. What the translator must say or write: the number-truth and
   copied-vector warnings, the minimal runtime, the range folds turned
   into table reads, a refused macro expansion, the device back ends
   (`-P gpu`, `acc`, `thrust`) built for the host.
4. The kernels: one `kernel` line per probe, naming its rounds --
   `plain`, `derive`, `blas` (where `cblas.h` is), `cublas` and `cuda`
   (where nvcc, cuBLAS and a device are), `omp`, `tables` (`-I`); a
   `sweep` is a kernel whose loop `--derive` must difference.
5. The `-M` wrappers from Python (where numpy is), `pymodule-*`:
   `pymodule-lasso` is the moving-average covariance kernel, whose
   `examples/kernel-only/tfs-fast-lasso.py` must land within tolerance
   of sklearn.
6. The CUDA case: the kernel-only covariance lasso through nvcc and
   `cuda/batch-lasso.cu` (where a device is); the translator run from
   another directory.
7. `binding-check.rkt` over every checked-in binding
   (`examples/custom-template/foo-binding.scm`,
   `examples/std-binding/vec-binding.scm`, and the two `bindings/`
   files where their libraries are).

| file | role | requires |
|---|---|---|
| `run-tests.sh` | The suite as above. | everything |
| `tools/publish-master.sh` | Generates `master` from the `ja` branch: the tree of `ja` with every `;;[ja]` comment line deleted (Markdown and `vendor/` untouched), the suite run on it, one commit with a `Ja-Commit:` trailer if it passes. Nothing is pushed. | |
| `tools/hooks/pre-commit` | Runs `./run-tests.sh --quick` on the staged tree, checked out into a temporary directory, and refuses the commit if it fails; a commit without translator files, test programs or suite scripts passes at once. Enable with `git config core.hooksPath tools/hooks`. | |
| `tools/run-notebook.py` | Runs a notebook top to bottom in a fresh kernel (nbclient), failing on the first cell that raises; `wheels.yml`'s notebook job runs `notebooks/compare-sklearn.ipynb` with it on the Linux wheel, on a runner with no GPU. |
| `tools/random-programs.rkt` | Small programs of the subset made at random -- `expressions`, `arrays` that functions share, statements and definitions at the `toplevel`, vectors in `tables`, lists, promises and closures, one inside another in some, one vector `handed` from holder to holder, written at one and read at another, vectors of several `lengths`, of integers and of reals, in one place, `lists` and streams that functions make, take apart and hand on, the named lets of `tools/random-rounds.rkt`, the functions of `tools/random-functions.rkt`, the `nested` values of `tools/random-nested.rkt`, the sums over `ranges` of `tools/random-ranges.rkt`, the `kernels` of `tools/random-kernels.rkt`, and the same kernels in other `spellings` (`tools/random-spellings.rkt`); half of them with a few letters for the names of their local variables, so that one hides another -- translated, compiled, run and compared with Racket by `test-oracle.rkt`; `--mode omp` makes every loop parallel, `--mode gpu`, `acc` and `thrust` translate for the device back ends of `-P` and build for the host, `--mode cuda` puts every loop on the device, `--mode derive` and `--mode blas` translate with `--derive`, the second with `--blas` too.  A seed gives the same program every time.  For after a change to the translator, a hundred of each kind and more. | `scope.scm`, `tools/random-choice.rkt`, `tools/random-functions.rkt`, `tools/random-kernels.rkt`, `tools/random-nested.rkt`, `tools/random-ranges.rkt`, `tools/random-rounds.rkt`, `tools/random-spellings.rkt` |
| `tools/random-rounds.rkt` | The `rounds` of `random-programs.rkt`: named lets in functions, one within another and in the middle of expressions, that ask for their next round in the arms of a `cond`, in a `when`, after a `let` or from a loop within them, a few elsewhere than at the end; and that hand on numbers, vectors, rows of an array, lists, tables, boxes and closures, some changing places. | `tools/random-choice.rkt` |
| `tools/random-functions.rkt` | The `functions` of `random-programs.rkt`: functions as values, which a body names by `let`, `let*`, `letrec` or `define`, or not at all; they take numbers, vectors and functions, and are called, handed on, chosen, put together, given back, assigned, kept in a vector, a list or a table, mapped and called in loops. | `tools/random-choice.rkt` |
| `tools/random-nested.rkt` | The `nested` of `random-programs.rkt`: a `let`, a `begin`, a loop or a `cond` wherever a value can be -- an argument, what a variable, an element or a loop gets, what is returned or printed, a test, an arm of an `if` -- with ten names for all the variables, those of the program's top level among them, and writes to what the same expression reads beside it. | `tools/random-choice.rkt` |
| `tools/random-ranges.rkt` | The `ranges` of `random-programs.rkt`: windows, beginnings, boxes and rows of vectors and matrices, each added up in one of the ways to write a sum, in loops that count up or down, as far as the loop around them says, or that run no round; the ends come from the loops' indices, from names, out of a vector, or from a function that counts its calls, and some loops write the array that they add up.  For the tables of `rewrite-rangefold.scm`. | `tools/random-choice.rkt` |
| `tools/random-kernels.rkt` | The `kernels` of `random-programs.rkt`: functions with a `with-arrays` declaration, in an arm of a test or in a loop in some, that sweep over a design matrix, by rows or by columns, twice or along two of them in some, or make tables of a matrix or a series, and beside that statements that a derivation has to respect -- the scratch read in another way, a source written by another name, by a function or a closure, a loop over a part of an axis. | `tools/random-choice.rkt` |
| `tools/random-spellings.rkt` | The `spellings` of `random-programs.rkt`: the kernels of `tools/random-kernels.rkt` as somebody else would write them.  A `do` with a `set!` becomes a named let, a `for/fold`, a `do` of several variables or one that counts down; elements and the start of a row get names, a place is moved on in every round, a loop becomes a function that is given the arrays.  The program means the same, so `--derive` should do the same to it. | `out-of-sight.scm`, `tools/random-choice.rkt`, `tools/random-kernels.rkt` |
| `tools/random-loops.rkt` | Loops made at random, against `loop-independent?`: one that it accepts is run by Racket in four orders, and arrays and sums must agree.  Loops over vectors (`flat`), the rows of a flat matrix (`rows`) and vectors of rows (`grid`), and whole programs (`names`) whose vectors go by several names, or change places, before the loop, and whose loop calls functions that count, print or call what they are given.  No compiler, a thousand loops a second. | `loop-dependence.scm`, `write-analysis.scm`, `vector-flow.scm`, `tools/random-choice.rkt` |
| `tools/random-choice.rkt` | What those share: choosing with weights, sets of names, and the seeds on the command line. | -- |
| `run-tests-omp.sh` | The same programs translated with `-P omp`, compiled with `-fopenmp`, each run several times; every run must agree with the oracle.  Separate because it needs an OpenMP compiler and doubles the time. | |
| `test-oracle.rkt` | `run PROG.scm` evaluates the program in Racket, which expands its macros and those of the layer that Racket does not have itself; `diff A B` compares outputs with a numeric tolerance. | `scm-include.rkt`, `array-macros.scm` |
| `test-liveness.rkt` | The parameter-liveness pass. | `write-analysis.scm` |
| `test-incremental.rkt` | Finite differencing on fixed inputs. | `rewrite-incremental.scm`, `sexp-walk.scm` |
| `test-internalize.rkt` | Scratch internalisation. | `scratch-internalize.scm` |
| `test-precompute.rkt` | The two precompute rules. | `rewrite-precompute.scm`, `rewrite-driver.scm` |
| `test-normalize.rkt` | The normalization rewrites. | `rewrite-normalize.scm`, `sexp-walk.scm` |
| `test-lagsum.rkt` | The lag-sum tables, on normalized input. | `rewrite-normalize.scm`, `rewrite-lagsum.scm` |
| `test-contract.rkt` | Array contraction, through the driver. | `rewrite-contract.scm`, `rewrite-driver.scm` |
| `test-cost.rkt` | The cost model and the objectives, through the driver. | `rewrite-cost.scm`, `rewrite-driver.scm` |
| `test-files-doc.rkt` | This file and `FILES.ja.md` against the tree: every module has a row, and each row's requires column equals the module's actual `require`s (by file name; names that are not modules of the tree are commentary). | -- |
| `test-derive.rkt` | The driver end to end on the lasso shapes; which parts of a function are derived, and under which tests. | `rewrite-driver.scm`, `rewrite-derive.scm`, `sexp-walk.scm` |
| `test-raise.rkt` | Loop raising, and raised-then-derived against derived-from-the-layer. | `rewrite-raise`, `rewrite-driver`, `rewrite-derive`, `scm-include.rkt`, `sexp-walk` |
| `test-rel-infer.rkt` | The relational inferencer forwards and backwards. | `type-infer-rel.scm`, `scm-include.rkt` |
| `binding-check.rkt` | Runs each binding-test program twice, under the Scheme models and translated against the real header, and compares. | `custom-binding.scm` |
| `verify-tr.rkt` | Turns the inferred types into Typed Racket annotations and type-checks the program there: an independent witness for the HM pass. | `type-infer-match`, `macro-expand`, `scm-include.rkt` |
| `.github/workflows/tests.yml` | CI: Racket, Boost headers, astyle, g++; links the bundled rkanren; runs `./run-tests.sh --part 1` and `--part 2` as two jobs side by side (no CUDA, no cblas, no numpy: PASS=437 in all). | |
| `notebooks/compare-sklearn.ipynb` | The Colab notebook behind the README's "Open in Colab" badge: installs the package (the wheel on a CPU runtime, the sdist with its CUDA builds on a GPU runtime) and times it against scikit-learn -- the lasso grid from zero, LassoCV, L-BFGS logistic regression, RFE(Ridge), LassoLarsIC, the estimators inside GridSearchCV and a Pipeline and, on a device, DerivedLasso -- each checked for agreement. | |
| `.github/workflows/wheels.yml` | The wheels, by hand (`gh workflow run wheels.yml`): cibuildwheel, manylinux x86_64, macOS arm64 and Windows AMD64, one `py3-none` wheel each, OpenBLAS bundled, no CUDA; `check-wheel.py` is the test; the wheels are the run's artifacts. | |
| `makefile` | Builds the hand-written C++ examples of section 2. | |

### Test programs (all read by the suite)

| directory | contents |
|---|---|
| `test-scm-code/` | The original small cases: `car-test`, `comp-test`, `delay-test`, `stream-test` (streams and promises), `def-def` (not in `CASES`). |
| `test-scm2cpp/fact.scm` | Factorial. |
| `long2/defdef{,2,3}.scm` | Nested defines; 2 and 3 are cases. |
| `bench/*.scm` | Cases that double as the README's timing programs: `psumnaive`/`psumfast` and `integnaive`/`integfast`/`integdata`/`integrect`/`integ3d`/`prefixsum1d` (box sums, the `-I` shapes at ranks 1-3), `sqrttest` (Newton), `nlet` (named let), `fft`/`fftrun`, `listtest`, `constest`, `collide` (not a case). |
| `probe/` | One case per subset feature (see each file's head comment): `letrec`, `higher-order`, `thunk-arg`, `global-set`, `unary-ops`, `vector-literal`, `promise-vector`, `promise-table`, `hash-memo` + `define-memo` (included), `fib`, `alias-binding`, `capture-const`, `inner-define` (not a case), `array-fold` (the macro layer), `matmul` (every product shape), `auto-lasso`, `derive-lasso`/`derive-lasso-wide` (p > n: the else branch of the derivation's guard)/`derive-lasso-inc` (the scratch incremented)/`derive-lasso-col` (the design stored n rows of p: column views)/`derive-lasso-design` (`lasso-design.scm`: norms and residual taken inside)/`derive-enet`/`derive-mt`/`derive-mt-col` (every matrix stored n rows: the residual updated a column at a time)/`derive-mt3` (the rank-3 residual, one fiber at a time)/`derive-mt-mixed` (X by rows, the residual by columns: a contraction with both operands transposed)/`derive-svm`, `derive-svm-wide` (the linear SVM, n > p and n < p: the kernel-form branch)/`svm-dual` (the hand-written kernel form, plain)/`svm-liblinear` (liblinear's solver whole, plain and `--derive`, which must not fire)/`svm-smo` (libsvm's SMO solver whole, plain)/`logistic-l1` (liblinear's L1 logistic regression whole, plain)/`svr-liblinear`, `svr-smo` (the epsilon-SVRs, liblinear's and libsvm's, plain)/`derive-traps` (what a derivation has to respect: arrays written out of sight, loops over a part of an axis, extents of 0)/`derive-sweeps` (two sweeps in a function, along one matrix or two, in the arms of a test or in a loop that starts the descent again), `derive-spellings` (one descent written in eleven ways, each of which has to be derived, and functions whose value is that of a loop)/`derive-nmf-half` (NMF's half step: the memo, the Gram and the residual fill distributed through the memo)/`dbscan` (DBSCAN by tiled products, plain)/`graphical-lasso`, `kmeans` (plain and `--blas`)/`ransac` (plain)/`sgd`, `lars` (plain)/`omp` (plain, `--blas` and `-P omp`; its function `omp` is emitted `omp_scm`)/`lbfgs` (L-BFGS-B under the logistic and Huber objectives, plain and `--blas`)/`gmm`, `fastica`, `pca`, `ard` (plain and `--blas`)/`svm-l1` (liblinear's solve_l1r_l2_svc, plain)/`theilsen` (Theil-Sen over given subsets, plain)/`select` (F statistics, RFE, the Gram products; plain and `--blas`)/`cuda-loops` (the kernels `--cuda` emits, without products; plain and `--cuda`)/`cxx-keywords` (names that spell C++ keywords get `_scm`)/`strings-chars` (characters, strings, conversions)/`case-quasi` (`case` and quasiquote through the pre-pass, symbols)/`traversals` (`vector-map`, `vector-for-each`, list `map` / `for-each`, `dynamic-wind`, `error`)/`own-builtins` (a program's own `map`, `error`, `max` .. is the one called: top-level, inner, a parameter, a loop)/`closure-state` (variables a lambda captures and `set!` changes, in a shared box)/`do-multi`, `do-nest`, `let-rebind`, `forms-misc`, `forms-more` (loops, rebinding and builtins that once went wrong)/`patterns-*` (some 2100 small programs, one form each, gathered by subject; `patterns-loops-*` test the dependence analysis under `-P omp`, `patterns-vectors-*` the second names for vectors, and copies of them, `patterns-closures*` the closures that are returned or stored, `patterns-promises` promises under several names, `patterns-held-*` the vectors that tables, lists, promises and arrays hold, `patterns-handed-*` one that goes from holder to holder, `patterns-made-there` those made where they are put or handed on, `patterns-assigned` names and places that are given another vector, `patterns-replaced` what is gone through or has a name while a function called puts another in its place, `patterns-functions` local functions that make the closures which call them or call one another, builtins as values, and functions with a branch that has no value, `patterns-functions-2` functions as values, named by `let`, `define` or not at all, wherever they go, `patterns-lists*` lists, tuples and what gives them, `patterns-empty-lists` the empty list, `patterns-streams` streams, `patterns-rounds` named lets, wherever a round ends and whatever goes on to the next, `patterns-in-front` what a value in the middle of an expression needs before it, `patterns-counted` loops with an index and numbers that change from round to round, `patterns-same-name` variables with one name, `patterns-macros` macros beside variables and functions of their names, `patterns-device` which vector a name means from one statement to the next, under `--cuda` too, `patterns-equal` what `eq?`, `eqv?` and `equal?` say of values that C++ has in two types) (include the kernels under `examples/kernel-only/`). |
| `examples/tfs-lasso.scm` | A case: temporal feature selection on a synthetic series; includes `kernel-only/soft-threshold.scm`. |

## 4. Examples and kernels

| file | role |
|---|---|
| `examples/README.md` | Guide to the examples. |
| `examples/bitrev-permute.scm` | The bit-reversal permutation two ways. |
| `examples/tfs-lasso-reference.py` | numpy reference for the TFS check. |
| `examples/kernel-only/README.md` | The kernels without a `main`, meant to be called from C++/Python. |
| `kernel-only/soft-threshold.scm` | The soft-thresholding operator, included by every lasso kernel (once per program). |
| `kernel-only/lasso-kernel.scm` | Lasso coordinate descent in residual form, with `with-arrays` shapes; the input of `--derive`.  `lasso-kernel.expanded.scm` is its `-S` output. |
| `kernel-only/mt3-kernel.scm` | The multi-task kernel at rank 3: the tasks an nb x nt grid, W p x nb x nt, the residual n x nb x nt, everything stored the numpy way; the probe of the derivation with a tensor scratch. |
| `kernel-only/svm-kernel.scm` | The linear SVM by dual coordinate descent in primal form (liblinear's algorithm, no shrinking), X n rows of p; `--derive` turns it into the kernel-form solver over X X' under `(if (< n p) ..)`. |
| `kernel-only/svm-liblinear.scm` | liblinear's solver for the L1-loss SVM whole (random order, shrinking by index swaps, the projected-gradient stop): what `LinearSVC` runs, written in the subset; `--derive` leaves it alone. |
| `kernel-only/svm-smo.scm` | libsvm's SMO solver whole (`smo-solve`: WSS3 working-set selection, shrinking with gradient reconstruction, the bias rho) over a given kernel matrix, for any linear term and with 2n variables mapped onto n kernel rows; `svm-smo` is C-SVC on it (what `SVC` runs), `svr-smo` epsilon-SVR (what `SVR` runs). |
| `kernel-only/nmf-cd.scm` | NMF by coordinate descent (scikit-learn's `NMF(solver="cd")` iteration) written with the residual; `--derive` gives scikit-learn's `XHt - W HHt` form (the `distribute` rule removes the residual).  Behind `CDNMF`. |
| `kernel-only/dbscan.scm` | DBSCAN by brute-force neighbourhoods, the dot products as tiled `matmul`s, union-find over the core points; scikit-learn's labels exactly, no neighbourhood stored.  Not in the package (not faster). |
| `kernel-only/graphical-lasso.scm` | scikit-learn's `_graphical_lasso` (mode "cd") with `enet_coordinate_descent_gram` inside (the gap-safe rule included), its two matrix-vector products as `matmul`.  Behind `CDGraphicalLasso`. |
| `kernel-only/kmeans.scm` | Lloyd's k-means as `_kmeans_single_lloyd` runs it, the distances by tiled `matmul`s, empty clusters relocated as scikit-learn does.  Not in the package (level with scikit-learn). |
| `kernel-only/ransac.scm` | `RANSACRegressor.fit` around `LinearRegression` over given subsets, scikit-learn's dynamic trial bound.  Behind `LinearRANSAC`. |
| `kernel-only/sgd.scm` | scikit-learn's `_plain_sgd` for the L2 penalty: SGDClassifier's hinge / "optimal" and SGDRegressor's squared error / "invscaling", points in order.  Behind `SGDLinear*`. |
| `kernel-only/omp.scm` | `orthogonal_mp_gram` / `_gram_omp`, X'X and X'y as `matmul`.  Behind `GramOMP`. |
| `kernel-only/lars.scm` | `_lars_path_solver` with a Gram, "lar" and "lasso" (Givens downdate, `min_pos`, the 15-decimal rounding).  Behind `GramLars`, `GramLassoLars`. |
| `kernel-only/lbfgs.scm` | scipy's L-BFGS-B without bounds or with one variable bounded below (the two-loop direction, MINPACK-2's dcsrch/dcstep, the generalized Cauchy point and subspace step for that bound), calling `lbfgs-fg`. |
| `kernel-only/logistic-lbfgs.scm` | `LogisticRegression(solver="lbfgs")`'s objective (binomial and multinomial `LinearModelLoss`), products as `matmul`.  Behind `LBFGSLogisticRegression`. |
| `kernel-only/huber.scm` | `HuberRegressor`'s `_huber_loss_and_gradient`, the scale bounded at 10 eps.  Behind `LBFGSHuberRegressor`. |
| `kernel-only/gmm.scm` | `GaussianMixture(covariance_type="full")` by EM, the start's responsibilities given; products as `matmul`.  Behind `EMGaussianMixture`. |
| `kernel-only/fastica.scm` | `FastICA` at its defaults (parallel, logcosh, unit-variance; the whitening from X'X's eigenvectors).  Behind `ParallelFastICA`. |
| `kernel-only/pca.scm` | `PCA(svd_solver="covariance_eigh")`, svd_flip's signs.  Behind `CovPCA`. |
| `kernel-only/ard.scm` | `ARDRegression` for n >= p (pinvh by `sym-eigen.scm`), the kept Gram formed each iteration or hoisted.  Behind `CovARDRegression`. |
| `kernel-only/glm.scm` | `PoissonRegressor` / `GammaRegressor` / `TweedieRegressor`'s objective for `lbfgs.scm` (included by `lbfgs-objectives.scm`).  Behind `LBFGS*Regressor`. |
| `kernel-only/theilsen.scm` | `TheilSenRegressor`: the subsets' fits (exact, or minimum-norm through `sym-eigen.scm`) and the modified Weiszfeld spatial median.  Behind `WeiszfeldTheilSen`. |
| `kernel-only/fscore.scm` | `f_regression` (many targets in one product) and `f_classif`.  Behind `f_regression`, `f_classif`, `SelectKBest`, `SelectPercentile`. |
| `kernel-only/ridge-gcv.scm` | `RidgeCV`'s leave-one-out errors at every alpha from one eigenproblem (Xc'Xc tall, Xc Xc' wide) and two products.  Behind `GramRidgeCV`; `probe/ridge-gcv.scm` is its case (plain and `--blas`). |
| `kernel-only/kernel-pca.scm` | `KernelPCA`: the kernels over X Y', the centring, the eigenpairs by dsyevr (`sym-eigen-top`), by subspace iteration, or for the linear kernel through Xc'Xc.  Behind `GramKernelPCA`; `probe/kernel-pca.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/lda.scm` | `LinearDiscriminantAnalysis` over the Gram: class means and X'X in one pass, Sw, the svd solver's first SVD as an eigenproblem of D^-1 Sw D^-1, the eigen solver's Sb v = lam Sw v (`sym-eigen-gen`).  Behind `GramLDA`; `probe/lda.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/pls.scm` | `_PLS` (PLSRegression, PLSCanonical, CCA) over Cxx, Cxy, Cyy: NIPALS in modes A and B, both deflations as rank-one updates, the SVD of Cxy.  Behind `GramPLSRegression`, `GramPLSCanonical`, `GramCCA` (and the moments of `GramPLSSVD`); `probe/pls.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/fa.scm` | `FactorAnalysis` over the covariance: each iteration's SVD of Xc / (sqrt(psi) sqrt(n)) taken as the leading k eigenpairs of D^-1 C D^-1 (`sym-eigen-top`, dsyevr), then scikit-learn's updates.  Behind `GramFactorAnalysis`; `probe/fa.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/linreg.scm` | Least squares from the Gram matrix, guarded by the condition of the column-scaled Gram (`linreg-solve`), and the singular values and rank behind it (`linreg-singular`).  Behind `GramLinearRegression`; `probe/linreg.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/quantile.scm` | Quantile regression by the Frisch-Newton interior point method on the dual linear program (`quantile-fn`): each iteration a weighted Gram matrix and Cholesky solves, an L1 penalty as rows of the design; and the square solve that moves the answer to its vertex (`lu-solve`, Gaussian elimination with partial pivoting).  Behind `FrischNewtonQuantileRegressor`; `probe/quantile.scm` is its case (plain, `--blas`, `-P omp`). |
| `kernel-only/sparse.scm` | CSR/CSC products: `csr-gram` (rows of the upper triangle of A'A, for the caller's threads) and `csr-mm` (A B, and A'B on the CSC).  Behind the sparse X of `GramLasso`, `GramElasticNet`, `GramRidge`, `GramLinearRegression` and `GramTruncatedSVD` (whose `tsvd-gram` takes the Gram); `probe/sparse.scm` is its case (plain, `-P omp`). |
| `kernel-only/dtw.scm` | Dynamic time warping, not an estimator: the cost matrix over a window, whole (`dtw-cost`) or only the window's cells (`dtw-cost-packed`), the warp path read back from it (`dtw-path`, `dtw-path-packed`) and the window of the next finer grid of the multi-grid solver (`dtw-expand-window`) -- the cells, the order and the arithmetic of the dtw of the darts library, which `bench/darts-dtw-compare.py` puts it into.  `probe/dtw.scm` is its case (plain). |
| `kernel-only/lag-gram.scm` | The moments of a lag (sliding-window) design, not an estimator: `lag-gram` fills g[j][k] = sum over i < n of a[j+i] b[k+i] and the two vectors of column sums, written as the three loops of the definition.  `--derive` turns the sums into prefix tables and one running sum a lag (`prefix prefix lower cost-guard`), O((n + wj)(wj + wk)) in place of O(n wj wk), behind a run-time comparison of the two costs.  Behind `lag_moments` and `LagRidge`; `probe/derive-lag-gram.scm` is its case (plain and `--derive`, both branches of the guard). |
| `kernel-only/changepoint.scm` | Change points of a series under the least-squares cost, not an estimator: a segment's cost is the sum of its rows' squared lengths less the squared column sums over its length, each sum written as a loop (`cp-sum`).  `cp-pelt` is the dynamic program over ends with pruning (the segmentation of least cost + pen a segment, exact for any `minsize` and `jump`), `cp-binseg` binary segmentation (the cut of largest gain over the segments so far, until a number of cuts, a penalty or a residual stops it).  With `-I y,r` every sum is a difference of two entries of a running sum, so a segment's cost is O(d) whatever its length.  The searches copy the series into arrays of their own (`cp-load`): a table is as long as its array, and an array through the C interface is a pointer without a length.  Behind `Pelt` and `Binseg`; `probe/changepoint.scm` is its case (plain and `-I y,r`). |
| `kernel-only/rfe.scm` | `RFE` around `Ridge` / `LinearRegression` over the Gram, the Cholesky factor downdated (`lars.scm`'s `cholesky-delete`).  Behind `GramRFE`. |
| `kernel-only/gram.scm` | X'X and X'Y alone; with `--cublas` the device Gram of the Gram-route wrappers.  `spd-solve` (Cholesky, dposv under `--blas`), `spd-solve-rcond` (the same with the reciprocal condition number, dposv and dpocon) and `gram-ridge-solve` (G + alpha I, the ridge solve the package calls). |
| `kernel-only/truncated-svd.scm` | `TruncatedSVD` on dense X: the leading pairs of X'X or X X' (`sym-eigen-top`), the transformed data, svd_flip; `tsvd-gram`, the same from a Gram formed elsewhere (a sparse X's).  Behind `GramTruncatedSVD`; `probe/truncated-svd.scm` is its case and `gram-ridge-solve`'s (plain, `--blas`, `-P omp`). |
| `kernel-only/svm-l1.scm` | liblinear's `solve_l1r_l2_svc` (`LinearSVC(penalty="l1")`), X by columns.  Behind `L1LinearSVM`. |
| `kernel-only/sym-eigen.scm` | The symmetric eigenproblem (tred2 + tqli) and `eig-order`; included by `fastica.scm`, `pca.scm`, `ard.scm` and `theilsen.scm`.  Under `--blas` its calls are LAPACK's dsyevd (`lower-library-calls`). |
| `kernel-only/sym-svd.scm` | The thin SVD by one-sided Jacobi (a wide matrix through its transpose), dgesdd's contract; under `--blas` its calls are LAPACK's dgesdd.  `probe/svd.scm` is its case (plain and `--blas`). |
| `kernel-only/lbfgs-objectives.scm` | `lbfgs-fg`, the dispatch to the two objectives; includes the three above.  What a program includes for the L-BFGS fits. |
| `kernel-only/svr-liblinear.scm` | liblinear's linear epsilon-SVR with the L1 loss whole (`solve_l2r_l1l2_svr`: dual coordinate descent, random order, shrinking): what `LinearSVR` runs. |
| `kernel-only/logistic-l1.scm` | liblinear's L1-regularized logistic regression whole (`solve_l1r_lr`, newGLMNET: Newton with line search over a coordinate-descent subproblem, random order, two levels of shrinking), X by columns: what `LogisticRegression(solver="liblinear")` runs. |
| `kernel-only/svm-dual.scm` | The kernel-form SVM by hand: the same sweep over a given K (any kernel), for the nonlinear SVM. |
| `kernel-only/lasso-design.scm` | The same descent over X as numpy holds it (n rows of p), the residual and the column norms taken inside; the kernel behind `DerivedLasso` in `python/scm2cpp-learn` (`--derive` folds the norms into the Gram diagonal). |
| `kernel-only/enet-kernel.scm`, `mt-kernel.scm` | Elastic net and multi-task lasso in residual form; the other two derivation inputs. |
| `kernel-only/lasso-cov.scm` | Coordinate descent by covariance updates over a given Gram matrix, hand-written (`cov-descend`); the kernel behind `CovLasso` in `python/scm2cpp-learn`. |
| `kernel-only/derived-check.py` | The derived `lasso-kernel.scm` against the plain one through the `-M` wrappers (the suite's `pymodule-derived`). |
| `kernel-only/lasso-auto.scm` | scikit-learn's `precompute='auto'` choice by hand: Gram route for n > p, residual route otherwise, products written as `matmul` forms; the reference for what `--derive` now emits (the same branch); translated with `--blas`/`--cublas`, not `--derive`. |
| `kernel-only/tfs-lasso-cov.scm`, `tfs-lasso-cov-multi.scm`, `tfs-lasso-cov-arrays.scm`, `tfs-lasso-fused.scm`, `tfs-predict.scm` | Lasso over moving-average features without forming the design (prefix sums); single series, several series, the array-layer rendering, the fused variant, prediction.  `python/scm2cpp-tfs` ships these. |
| `kernel-only/autocov.scm`, `levinson.scm`, `rolling-minmax.scm` | Autocovariances, Levinson-Durbin, sliding min/max; also shipped by `scm2cpp-tfs`. |
| `kernel-only/tfs-fast-lasso.py`, `tfs-lasso-cov-check.py`, `tfs-lasso-cov-multi-check.py` | Python drivers over the `-M` wrappers; the first is the suite's `pymodule-lasso`. |
| `examples/custom-template/` | `foo.hpp` (a user matrix class), `foo-binding.scm` (how it is seen from Scheme, with models and tests), `matdemo.scm`. |
| `examples/std-binding/` | `vec-binding.scm` (a `std::vector` binding accepted from `binding-propose.rkt`), `vecdemo.scm`. |

## 5. Authoring tools (not part of translation)

| file | role | requires |
|---|---|---|
| `memo-propose.rkt` | Asks a model what to store (a memo, a prefix sum, a Gram) and gates the proposal on output equality and a growth-rate timing test. | `scm-include.rkt` |
| `repeat-scan.rkt` | Lists the side-effect-free subexpressions computed more than once, with dependencies and reach counts. | `block-equiv.scm` |
| `clause-propose.rkt` | Asks a model for missing relational inference clauses (bare signatures) and gates them. | `type-infer-rel.scm`, `scm-include.rkt` |
| `binding-propose.rkt` | Asks a model for a whole binding of a kernel's unknown operations onto a std/boost class, then runs `binding-check`. | `type-infer-rel.scm`, `scm-include.rkt` |
| `--llm-hints CMD` (in `scm2cpp-file.scm`) | The only model hook inside the translator: proposes `-I` array names; wrong names are harmless. | |

## 6. Benchmarks (`bench/`, Python and CUDA)

| file | feeds |
|---|---|
| `bench/lasso-table.py` | README table 1 (n=1800, p=200, 4096 lambdas): residual kernel, covariance kernel warm/cold, GPU, sklearn. |
| `bench/lasso-compare.py` | The cold grid against sklearn/celer/skglm/cuML, the warm path, the `CovLassoCV` rows (`--cv-only`). |
| `bench/multitask-compare.py` | The multi-task table (`--cv` for the CV pair). |
| `bench/cv-grid-designs.py` | The GPU designs for a CV grid side by side (the comparison behind the block-per-problem kernel). |
| `bench/lasso-memory-compare.py` | Peak memory of the Gram route against the residual route; uses `bench/resid-cd.cu` (residual-form descent on the GPU) and the `_generated` kernels. |
| `bench/nmf-compare.py` | `nmf-cd.scm` plain and derived (`--blas`, `--cublas`) against `NMF(solver="cd")` from the same start; the README's NMF table. |
| `bench/glasso-compare.py`, `bench/kmeans-compare.py`, `bench/ransac-compare.py` | `graphical-lasso.scm`, `kmeans.scm`, `ransac.scm` against `GraphicalLasso`, `KMeans(lloyd)`, `RANSACRegressor`; the README's tables. |
| `bench/sgd-omp-lars-compare.py` | `sgd.scm`, `omp.scm`, `lars.scm` against `SGDClassifier`/`SGDRegressor`, `OrthogonalMatchingPursuit`, `Lars`/`LassoLars`; the README's table. |
| `bench/gmm-ica-pca-compare.py` | `EMGaussianMixture`, `ParallelFastICA`, `CovPCA` (the package) against `GaussianMixture`, `FastICA`, `PCA`; the README's table. |
| `bench/linear-variants-compare.py` | `SGDPerceptron`, the pa1 SGD options, `CovARDRegression`, `GramLassoLarsIC`, `L1LinearSVM` against scikit-learn; the README's table. |
| `bench/glm-cv-compare.py` | The GLMs, the CV compositions (`LBFGSLogisticRegressionCV`, `GramLarsCV`, `GramLassoLarsCV`, `GramOMPCV`) and `WeiszfeldTheilSen` against scikit-learn; the README's table. |
| `bench/cuda-compare.py` | The `--cuda` build of FastICA, the mixture and the L-BFGS fits against the CPU build and scikit-learn; the README's `--cuda` table. |
| `bench/eigen-compare.py` | `GramRidgeCV` against `RidgeCV` (tall and wide, 3 and 50 alphas) `GramKernelPCA` against `KernelPCA` (rbf with few and many components, linear) `GramLDA` against `LinearDiscriminantAnalysis` (each solver) `GramTruncatedSVD` against `TruncatedSVD` (randomized and arpack) the PLS/CCA family against `cross_decomposition`, `GramFactorAnalysis` against `FactorAnalysis` (randomized and lapack) and `GramLinearRegression` against `LinearRegression`, `--threads 1` / `all`; the README's RidgeCV, KernelPCA, LDA, TruncatedSVD, PLS, FactorAnalysis and LinearRegression tables. |
| `bench/quantile-compare.py` | `FrischNewtonQuantileRegressor` against `QuantileRegressor` (`--solver`, by default "highs"; "highs-ipm" is HiGHS's interior point code): the objectives, the coefficients, the iterations and the fit times, `--threads 1` / `all`, `--big` for 100,000 rows; the README's quantile regression table. |
| `bench/sparse-compare.py` | A scipy.sparse X: `GramLasso`, `GramElasticNet`, `GramRidge`, `GramLinearRegression` and `GramTruncatedSVD` against `Lasso`, `ElasticNet`, `Ridge`, `LinearRegression` and `TruncatedSVD` (randomized and arpack) on the same CSR matrix, `--threads 1` / `all`; the README's sparse table. |
| `bench/darts-dtw-compare.py` | `kernel-only/dtw.scm` (its `-M` build, `--dir`) inside the darts library: the three functions of `darts.dataprocessing.dtw` that fill the cost matrix, read the path and expand the multi-grid window are replaced, and every case (no window, SakoeChiba, Itakura, multi-grid, `dtw_metric`) is compared with darts' own -- the cells bit for bit -- and timed; docs/benchmarks.md's table.  Needs `pip install darts`. |
| `bench/darts-quantile-compare.py` | `FrischNewtonQuantileRegressor` inside darts' `LinearRegressionModel(likelihood="quantile")` in the place of scikit-learn's `QuantileRegressor` (one assignment to the module's name): the coefficients, the predicted quantiles and the fit times of both; docs/benchmarks.md's table.  Needs `pip install darts scm2cpp-learn`. |
| `bench/lag-ridge-compare.py` | `LagRidge` against `Ridge` and the package's `GramRidge` on the window matrix of the same series (`sliding_window_view`): fit times, the making of the matrix included, and the largest difference of the forecasts; docs/benchmarks.md's table.  `--threads N`, `--quick`. |
| `bench/changepoint-compare.py` | `Pelt` and `Binseg` against the ruptures library on the least-squares cost: its `Pelt` and `Binseg` (the cost from the samples, in Python) and its `KernelCPD` with the linear kernel (the same cost in C over running sums): times, whether the change points are the same, and the objectives where they are not; docs/benchmarks.md's tables.  `--threads N`, `--quick`, `--slow-limit N`.  Needs `pip install ruptures`. |
| `bench/select-compare.py` | `f_regression`, `SelectKBest`, `GramRFE` against scikit-learn; the device Gram against the CPU; the README's tables. |
| `bench/lbfgs-compare.py` | `LBFGSLogisticRegression` and `LBFGSHuberRegressor` (the package) against `LogisticRegression` and `HuberRegressor`; the README's L-BFGS table. |
| `bench/sklearn-compat-overhead.py` | What the scikit-learn interface costs: fit and predict of each estimator, old package against new, alternating processes on one core. |
| `bench/dbscan-compare.py` | `dbscan.scm` against `DBSCAN(algorithm="brute")` and the default; the README's DBSCAN table. |
| `bench/logistic-l1-compare.py` | `logistic-l1.scm` (built with `-M`) against `LogisticRegression(l1_ratio=1, solver="liblinear")`: objective, nonzeros and Newton iterations beside the times. |
| `bench/bayesian-ridge-compare.py` | `CovBayesianRidge` against `BayesianRidge`: whole fits with `sigma_`, one core, the iteration counts and coefficient agreement beside the times. |
| `bench/ridge-enet-compare.py` | The elastic-net path (`CovLasso`, `l1_ratio=0.5`) against `enet_path`, and the ridge path (`CovRidge`) against `Ridge` per alpha and `RidgeCV`; whole calls, one core. |
| `bench/svm-compare.py` | The derived linear SVM (built with `-M`) against `LinearSVC`, and the kernel-form SVM on an RBF kernel against `SVC`; whole calls, one core. |
| `bench/cv-hints-experiment.py` | Does a language model rediscover the CV optimisations? |
| `cuda/batch-lasso.cu` | The standalone batched lasso path over the translated covariance kernel, one thread per lambda (the suite's CUDA case).  `cuda/compare-sklearn.py` times it against sklearn. |

## 7. The Python packages (`python/`)

| file | role |
|---|---|
| `python/README.md`, `README.ja.md` | What the two packages are. |
| `python/PACKAGING.md`, `PACKAGING.ja.md` | From a Scheme kernel to `pip install`: writing for `-M`, the package layout to copy, the suite hook, publishing. |
| `python/generate.sh` | What the packages' `regenerate.sh` share, read by them: `unit` translates some kernels of `examples/kernel-only/` into one library's sources and its loader, side by side with the other units, and `generated` waits for them. |
| `scm2cpp-learn/regenerate.sh`, `scm2cpp-tfs/regenerate.sh` | Make the package's `_generated/` again: a `unit` line per library, naming its kernels and flags.  Needs Racket; the only step that does. |
| `scm2cpp-learn/src/scm2cpp_learn/__init__.py` | The public names (`__all__`), each imported from the module of its family below, and the version; nothing is defined here. |
| `scm2cpp-learn/src/scm2cpp_learn/_backends.py` | The translated libraries through their loaders, and which one a fit runs on: whether a device answers (`cuda_available`), the variants of the derived lasso and NMF (`derived_backend`, `nmf_backend`), the `--cuda` and `--cublas` builds for a large problem (`_gpu_or_cpu`, `_accel`), the batches of `batch_capi.cu` (`_grid_descend`). |
| `scm2cpp-learn/src/scm2cpp_learn/_numerics.py` | What the Gram route shares: X'X and X'y of a dense or a CSR design, centred without a centred copy, and the ridge solve. |
| `scm2cpp-learn/src/scm2cpp_learn/_common.py` | Two-class labels, the seed of the solvers' generator, scikit-learn's folds, and its warning when a fit stops at the iteration cap. |
| `scm2cpp-learn/src/scm2cpp_learn/_lasso.py`, `_group_lasso.py` | `CovLasso`, `CovLassoCV`, `GramLasso`, `GramElasticNet`: the covariance route over the translated `cov_descend` / `enet_descend`; `fit_path_batch`, `bootstrap` and the CV grids go to the GPU through `_grid_descend`.  `DerivedLasso`, `DesignLasso`: X and y in, the derived kernel (`lasso-design.scm --derive` with cuBLAS, CBLAS or loops) does the rest.  The group lasso, and the multi-task lasso and elastic net over `mt_descend`. |
| `scm2cpp-learn/src/scm2cpp_learn/_ridge.py`, `_linear.py`, `_lars.py` | Ridge (a path, one penalty, leave-one-out, Bayesian, ARD); least squares, the quantile loss, RANSAC, Theil-Sen; orthogonal matching pursuit, LARS and the lasso by it, with their choice by cross-validation or an information criterion. |
| `scm2cpp-learn/src/scm2cpp_learn/_logistic.py`, `_glm.py`, `_svm.py`, `_sgd.py` | Logistic regression by L-BFGS, liblinear's steps and majorization; the Poisson, Gamma, Tweedie and Huber losses; liblinear's linear SVMs and libsvm's over a whole kernel matrix; stochastic gradient descent. |
| `scm2cpp-learn/src/scm2cpp_learn/_decomposition.py`, `_pls.py`, `_lda.py`, `_mixture.py`, `_graphical_lasso.py` | NMF (the derived `nmf-cd.scm`), PCA, kernel PCA, truncated SVD, factor analysis, ICA; PLS and CCA; linear discriminant analysis; Gaussian mixtures; the graphical lasso. |
| `scm2cpp-learn/src/scm2cpp_learn/_selection.py`, `_timeseries.py` | F scores, the selectors on them and recursive elimination; lag designs (`lag_moments`, `LagRidge`) and change points (`Pelt`, `Binseg`). |
| `scm2cpp-learn/src/scm2cpp_learn/batch_capi.cu` | The CUDA kernels: `scm2cpp_cv_descend` (one block per problem, fold-indexed Grams; thread fallback), `scm2cpp_batch_descend` (one thread per problem, kept for comparison). |
| `scm2cpp-learn/src/scm2cpp_learn/_generated/` | The translator's output for `lasso-cov.scm` (`lasso_cov.cpp/.hpp`, `_capi.cpp`, `_loader.py`), for `lasso-kernel.scm` with `--derive --cublas` / `--derive --blas` / `--derive` (`derived_cublas/`, `derived_blas/`, `derived_loops/`, one `_loader_derived_*.py` each), for `svm-liblinear.scm` + `svm-smo.scm` + `logistic-l1.scm` + `svr-liblinear.scm` + `ransac.scm` + `sgd.scm` + `lars.scm` + `svm-l1.scm` + `theilsen.scm` in one library (`classifiers.cpp/.hpp`, `_capi.cpp`, `_loader_classifiers.py`), for `nmf-cd.scm` with `--derive --cublas` / `--derive --blas` / `--derive` (`nmf_cublas/`, `nmf_blas/`, `nmf_loops/`, one `_loader_nmf_*.py` each), for `graphical-lasso.scm` + `omp.scm` + `lbfgs-objectives.scm` + `gmm.scm` + `fastica.scm` + `pca.scm` + `ard.scm` + `fscore.scm` + `rfe.scm` + `gram.scm` + `ridge-gcv.scm` + `kernel-pca.scm` + `lda.scm` + `truncated-svd.scm` + `pls.scm` + `fa.scm` + `linreg.scm` + `sparse.scm` + `quantile.scm` with `--blas` / plainly (`gramops_blas/`, `gramops_loops/`), for `fscore.scm` + `rfe.scm` + `pca.scm` + `gram.scm` with `--cublas` (`accel_cublas/`), for `fastica.scm` + `gmm.scm` + `lbfgs-objectives.scm` with `--cuda` (`gpu_cuda/`, compiled by nvcc into `libscm2cpp_gpu.so`), for `lag-gram.scm` with `--derive` (`lagops.cpp/.hpp`, `lagops_capi.cpp`, `_loader_lagops.py`), for `changepoint.scm` with `-I y,r` (`changepoint.cpp/.hpp`, `changepoint_capi.cpp`, `_loader_changepoint.py`), and copies of `scm2cpp.hpp`, `scm2cpp-blas.hpp`, `scm2cpp-cublas.hpp` and `scm2cpp-cuda.hpp`; committed so that pip needs no Racket.  `regenerate.sh` refreshes it. |
| `scm2cpp-learn/src/scm2cpp_learn/_libfind.py` | Locates the built shared libraries and binds the C entry points by name; `derived_backend()` reports which derived variant was built. |
| `scm2cpp-learn/src/scm2cpp_learn/_compat.py` | The scikit-learn interface with scikit-learn optional: `BaseEstimator` and the mixins (scikit-learn's, or a numpy-only stand-in), the input checks `fit_xy` / `fit_x` / `pred_x` (a plain float64 C-ordered array takes a direct path, anything else scikit-learn's `validate_data`), and the tags (`Tagged`). |
| `scm2cpp-lasso/` | The forwarding package under the name used up to 0.17.0: `pyproject.toml` (depends on `scm2cpp-learn`), `src/scm2cpp_lasso/__init__.py` (puts `scm2cpp_learn` in its place in `sys.modules`, with a DeprecationWarning), a README pointing to the new name. |
| `scm2cpp-learn/setup.py`, `pyproject.toml` | Builds the C++ (the derived kernel's cuBLAS variant when the toolkit is there, its BLAS variant when a CBLAS compiles and links, else the loop variant) and, when nvcc is on PATH, `batch_capi.cu`. |
| `scm2cpp-learn/check-wheel.py` | A wheel's smoke test (cibuildwheel's test command): the libraries load, and the two lasso paths, L-BFGS logistic regression, PCA, the kernel SVM and `LagRidge` agree with scikit-learn on a small problem, and `Pelt` and `Binseg` with a search written out in numpy. |
| `scm2cpp-learn/check-gpu.py` | Every GPU path against its CPU path, expected to agree to 1e-12. |
| `scm2cpp-learn/check-classifiers.py` | `LinearSVM`, `KernelSVM`, `LinearSVR`, `KernelSVR`, `L1LogisticRegression` against `LinearSVC`, `SVC`, `LinearSVR`, `SVR`, `LogisticRegression`: objectives, prediction agreement and times; the package README's classifier table. |
| `scm2cpp-learn/check-derived.py` | `DerivedLasso` against `CovLasso` and sklearn, tall and wide, with whole-call times. |
| `scm2cpp-learn/check-sklearn.py` | scikit-learn's `check_estimator` over every estimator, one process each, with the expected failures and their reasons. |
| `scm2cpp-learn/README.md`, `README.ja.md` | The package's own documentation and tables. |
| `scm2cpp-tfs/` | The same layout for the moving-average (TFS) kernels: `autocov`, `levinson`, `rolling_minmax`, `tfs_predict`, `lasso_cov` under `_generated/`; `TemporalLasso` (with `bootstrap_windows`), `TemporalRidge`, `TemporalAR`, `TemporalLogistic`, `TemporalGroupLasso` and the `CovRidge`/`CovGroupLasso` they build on in `__init__.py`; `examples/pandas_demo.py`. |

## 8. Documentation and metadata

| file | role |
|---|---|
| `README.md`, `README.ja.md` | The project: what it does, the tables, the flags, the subset. |
| `CLAUDE.md` | The pipeline in order, the rules for committing, the subset when writing Scheme for translation.  Public. |
| `CHANGES.ja.md` | The numbered changelog (Japanese; with `*.ja.md` and `README.zh.md`, the non-ASCII files). |
| `README.zh.md` | The README's head in Chinese (the tables, replacing a scikit-learn estimator, installing, sklearnex, the first example); the details link to the English `docs/`. |
| `docs/lasso.md`, `docs/benchmarks.md`, `docs/translator.md` (and `.ja.md`) | What the README links to: the lasso in detail; each estimator family against scikit-learn (the tables the README's summary is drawn from); the translator itself -- installing, the command line and options, the subset, the tests, the Typed Racket check, the runtime header. |
| `docs/failed-approaches.md` (and `.ja.md`) | The approaches that were tried and dropped -- what each gave, why it lost, what replaced it, with the CHANGES.ja.md section -- and the cases that still lose. Read before retrying one. |
| `DERIVATION.md`, `DERIVATION.ja.md` | How `DerivedLasso` is derived: every rule on the `--derive --blas` log line for `lasso-design.scm`, in firing order, with permalinks into the code and what each does there. |
| `CONTRIBUTING.md` | How to report a translation failure; what a contribution needs. |
| `scribblings/scm2cpp.scrbl` | The manual of the Racket interface; its examples run at build (`doc-unit`). |
| `joss/paper.md`, `paper.ja.md`, `paper.bib` | The JOSS paper draft. |
| `CITATION.cff`, `LICENSE`, `NOTICE` | Citation metadata, licence, third-party notices (Schlep, SLIB, On Lisp, rkanren). |
| `.gitignore` | Generated `*.cpp/*.hpp` beside sources, build products, venvs. |

## 9. Vendored and external dependencies

| what | where | why |
|---|---|---|
| rkanren | `vendor/rkanren/` | cKanren's constraint framework over the recursive miniKanren core; the relational inferencer and `rel-util.scm` need `nullo`/`never-pairo`, which the catalog `cKanren` lacks.  `raco link --user vendor/rkanren` or `PLTCOLLECTS=$PWD/vendor:`. |
| Boost | system | `boost::function`, `boost::optional`, `boost::array` in the full runtime; the minimal runtime needs none. |
| astyle | system, optional | Indents the generated code; without it the output is one line but compiles. |
| cblas / OpenBLAS, CUDA + cuBLAS | system, optional | `--blas` / `--cublas` and the corresponding suite rounds. |
| numpy, scikit-learn (celer, skglm, cuML optional) | Python venv | The packages and the benchmarks; sklearn is the reference. |

## 10. Where a change goes

- A new subset feature: a case under `probe/`, a line in `CASES=`
  (a kernel: a `kernel` line with its rounds),
  the emission in `scm2cpp-match.scm`, its typing in `type-infer-hm.scm`
  (and a clause in `type-infer-rel.scm` if the relational route should
  keep up).
- A form whose meaning C++ would change: a pass in `rewrite-cxx.scm`,
  in `same-in-cxx`, with a case in its `module+ test` and one under
  `probe/patterns-*.scm`.  Tables there are keyed by the symbols
  themselves (`scope.scm`), not by spelling.
- A question the text of the program answers without types (which
  parameters a function writes, which vectors may be one):
  `write-analysis.scm`, `vector-flow.scm` (which names may be one vector),
  `loop-dependence.scm` (whether a loop may run in parallel) or
  `held-vectors.scm` (whether a copy could be told from the vector), with
  a check in its
  `module+ test`; the emitter asks there instead of walking the program
  again.
- A new rewrite: a `-maybe` function in `scm2cpp-match.scm` next to
  `derive-source-maybe`, a flag in `scm2cpp-file.scm` that sets an
  environment variable, that variable in the `--plain` clearing list,
  a `test-*.rkt` unit check listed in `run-tests.sh`.
- A new product shape for BLAS: a clause of `walk` in `array-macros.scm`, a
  fold pattern in `rewrite-derive.scm` if the derivation writes it, a
  `defop` + model in both `bindings/` files, a case in
  `probe/matmul.scm`.
- A new kernel for Python: the `.scm` under `examples/kernel-only/`,
  its `-M` output under the package's `_generated/` via a `unit` line
  in `regenerate.sh`, the estimator in the module of its family
  (`_linear.py`, `_svm.py`, ..) with its name in `__init__.py`, a line in
  `check-gpu.py` if it has a GPU path.
- A change to a provided Racket function: its `@defproc` example in
  `scribblings/scm2cpp.scrbl`.
- A new or renamed module, or a changed `require`: its row here and in
  `FILES.ja.md` (`test-files-doc.rkt` fails otherwise).
- After any change to the translator, beside the suite:
  `racket tools/random-programs.rkt 1-100`; after one to the dependence
  test, `racket tools/random-loops.rkt 1-9000`.  What they find becomes a
  case under `probe/` or a check in a `module+ test`.
