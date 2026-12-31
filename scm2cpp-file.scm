#lang racket

;;usgae 
;;racket scm2c-fileio [-t scm2c.typ]fname 


(require racket/cmdline racket/runtime-path)

;; read-file and write-file used to come from 2htdp/batch-io, which loads the
;; HtDP GUI stack: requiring it initialises GTK, so the translator refused to
;; start on a machine with no display -- a container, a CI runner, a server
;; over ssh -- with "Gtk initialization failed". These two are all that was
;; used of it. write-file returns the path it wrote, as the original did, so
;; the module still reports the two files it produced.
(define (read-file path) (file->string path))
(define (write-file path content)
  (display-to-file content path #:exists 'replace)
  path)

;(require "scm2c.scm")
(require "scm2cpp-match.scm")
(require (only-in "schlep-name.scm" library-function-names c-global-name? schlep-symbol-str))
(require (only-in "alpha-conv.scm" translated-primitives))
;; a source program's (include "file") forms are spliced in as text
;; before anything reads it, so the expander, the hint prompt and the
;; translation all see one program
(require (only-in "scm-include.rkt" read-source-string))


;; Turning a flag off unsets its variable: an empty string is still set,
;; and (getenv ..) reads it as on.
(define (unsetenv name)
  (environment-variables-set! (current-environment-variables)
                              (string->bytes/utf-8 name) #f))
(define verbose-mode (make-parameter #f))
(define profiling-on (make-parameter #f))
(define optimize-level (make-parameter 0))
(define link-flags (make-parameter null))

;; The type file. -t names one; without -t it is scm2c.typ of the current
;; directory when there is one (as it always was), and otherwise the
;; scm2c.typ that ships beside this module -- so the translator also starts
;; from a directory that is not its own (an installed copy behind a wrapper).
(define-runtime-path bundled-type-file "scm2c.typ")
(define type-fname (make-parameter #f))
(define (type-file-path)
  (cond [(type-fname) (type-fname)]
        [(file-exists? "scm2c.typ") "scm2c.typ"]
        [else bundled-type-file]))
;; Parallel back ends. The selected mode is passed to the code generator
;; through the environment, which emits a directive in front of each
;; outermost for loop, or rewrites the loop entirely.
;;   omp    : #pragma omp parallel for num_threads(..)             (CPU cores)
;;   gpu    : #pragma omp target teams distribute parallel for     (offload)
;;   acc    : #pragma acc parallel loop                            (OpenACC)
;;   thrust : rewrite recognised loops as Thrust algorithms
 
(define file-to-compile
  (command-line
   #:program "compiler"
   #:once-each
   [("-v" "--verbose") "Compile with verbose messages"
                       (verbose-mode #t)]
   [("-p" "--profile") "Compile with profiling"
                       (profiling-on #t)]
   #:once-any
   [("-o" "--optimize-1") "Compile with optimization level 1"
                          (optimize-level 1)]
   ["--optimize-2"        (; show help on separate lines
                           "Compile with optimization level 2,"
                           "which includes all of level 1")
                          (optimize-level 2)]
   #:multi
   [("-l" "--link-flags") lf ; flag takes one argument
                          "Add a flag <lf> for the linker"
                          (link-flags (cons lf (link-flags)))]
   [("-t" "--type-file") tf ;type fname
                          "Add a type filename  <tf> "
                          ( type-fname tf)]
   [("-P" "--parallel") mode ; omp / gpu / acc / thrust
                          "Emit parallel code: omp, gpu, acc or thrust"
                          (putenv "SCM2CPP_PARALLEL" mode)]
   [("-I" "--integral-image") names ; "auto", or NAME/NAME:RANK tokens, spaces or commas between
                          "Rewrite box-sum nests over the named arrays (or: auto)"
                          (putenv "SCM2CPP_INTEG" (string-replace names "," " "))]
   [("--derive")          "Derive the covariance form of a coordinate descent from its with-arrays shapes"
                          (putenv "SCM2CPP_DERIVE" "1")]
   [("--cost") obj        ; what the derivation drivers optimise for
                          "Objective for the derivers: speed (default) or memory"
                          (putenv "SCM2CPP_COST" obj)]
   [("--blas")            "Emit the matrix products (matmul) as cblas calls; link with -lopenblas"
                          (putenv "SCM2CPP_BLAS" "cblas")]
   [("--cublas")          "Emit the matrix products (matmul) as cuBLAS calls; link with -lcublas -lcudart"
                          (putenv "SCM2CPP_BLAS" "cublas")]
   [("--cuda")            "Emit parallel loops as CUDA kernels and the products as cuBLAS on device-resident arrays; compile with nvcc, link with -lcublas"
                          (putenv "SCM2CPP_BLAS" "cuda")
                          (putenv "SCM2CPP_PARALLEL" "cuda")]
   [("--binding") bfile   ; a user's custom C++ template binding
                          "Map declared ops onto a user C++ header per <bfile>"
                          (putenv "SCM2CPP_BINDING" bfile)]
   [("-M" "--pymodule")   "Also emit an extern C wrapper and a ctypes loader"
                          (putenv "SCM2CPP_PYMODULE" "1")]
   [("--llm-hints") cmd    ; e.g. --llm-hints "ask-local -n 100"
                          "Run CMD with the source on stdin to propose -I hints"
                          (putenv "SCM2CPP_LLM_HINTS" cmd)]
   [("-S" "--save-scm")   "Also write the rewritten program as <base>.expanded.scm"
                          (putenv "SCM2CPP_SAVE_SCM" "1")]
   ;; The plainest reading of the program: translate it and nothing else.
   ;; Every optimisation here is opt-in already, so this flag is not needed
   ;; to get one -- it is needed to be sure of not getting one, whatever
   ;; else is on the command line or in the environment. That is what the
   ;; readability claim is about, and what to reach for when comparing the
   ;; output against the source or reporting a translation bug.
   [("-N" "--plain")      "Translate only: no rewriting, no offloading, no hints"
                          (putenv "SCM2CPP_PLAIN" "1")]
   ;; Which inference decides the types. The relational one is the original
   ;; implementation, kept because it runs as a relation rather than as a
   ;; function; it settles fewer programs than algorithm W and is slower
   ;; where both succeed. SCM2CPP_RELATIONAL=1 still selects it.
   [("--inference") which  ; hm | relational
                          "Type inference: hm (default) or relational"
                          (cond [(member which '("relational" "rel"))
                                 (putenv "SCM2CPP_RELATIONAL" "1")]
                                [(member which '("hm" "hindley-milner"))
                                 (unsetenv "SCM2CPP_RELATIONAL")]
                                [else
                                 (eprintf "scm2cpp: unknown inference ~a; use hm or relational\n"
                                          which)
                                 (exit 2)])]
   #:args (filename) ; expect one command-line argument: <filename>
   ; return the argument as a filename to compile
   filename))
 


;(display file-to-compile )

;; --plain wins over anything that asked for a rewrite, whichever order the
;; flags came in and whether the request came from the command line or from
;; the environment. It leaves -t, -M and --binding alone: those say what the
;; program means, not how hard to work on it.
(when (getenv "SCM2CPP_PLAIN")
  (for-each unsetenv
            '("SCM2CPP_INTEG" "SCM2CPP_DERIVE"
              "SCM2CPP_PARALLEL" "SCM2CPP_LLM_HINTS"
              "SCM2CPP_COST" "SCM2CPP_BLAS")))

;; The relational gate reads the source as written -- vector forms
;; unexpanded -- so it needs to know which file that is.
(putenv "SCM2CPP_SOURCE_FILE" file-to-compile)


(define file-to-compile-base-name  (substring file-to-compile 0 (- (string-length file-to-compile) 4)))
(define cpp-fname (string-append file-to-compile-base-name ".cpp"))
;; -S asked for the pre-emission Scheme; now that the base name is known,
;; turn the flag into the concrete path the dump goes to.
(when (equal? (getenv "SCM2CPP_SAVE_SCM") "1")
  (putenv "SCM2CPP_SAVE_SCM"
	  (string-append file-to-compile-base-name ".expanded.scm")))
(define hpp-fname (string-append file-to-compile-base-name ".hpp"))

(define base-name (last (regexp-split #rx"/" file-to-compile-base-name)))
;; A hyphen in the file name produced an illegal macro name.
(define header-flag-name
  (string-append
   (regexp-replace* #px"[^A-Za-z0-9_]" (string-upcase base-name) "_")
   "_HPP"))


;; With --llm-hints CMD, CMD is run with the program on its standard input
;; and is expected to print, on standard output, the space-separated names
;; of arrays that -I should be given -- or nothing, if it proposes none.
;; CMD is not part of Scm2Cpp; it is whatever the user points at, typically
;; a wrapper around a locally hosted model. This is entirely optional:
;; without the flag no command is run, and if CMD is missing, not found, or
;; prints nothing, the translation proceeds unhinted. The proposal is only
;; a hint -- an array it names is still rewritten only when the box-sum
;; nest is actually recognised, and the result is expected to be checked
;; by the regression suite like any other build.
(when (and (getenv "SCM2CPP_LLM_HINTS") (not (getenv "SCM2CPP_INTEG")))
  (let* ([prompt (string-append
                  "Below is a Scheme program. Some arrays are written first"
                  " and afterwards only read inside a loop nest that sums,"
                  " for every index i1,...,ik up to the array's own extent"
                  " on each axis, every element from the origin (0,...,0) to"
                  " (i1,...,ik) -- a box sum from the origin, of whatever"
                  " rank k the array has (k=1 for a running total over a"
                  " plain sequence, k=2 for a 2D image, and so on). Reply"
                  " with ONLY the space-separated names of those arrays, or"
                  " an empty reply if there are none. You may optionally"
                  " write NAME:RANK instead of NAME if you are confident of"
                  " the rank. No prose.\n\n"
                  (read-source-string file-to-compile))]
         [words (string-split (getenv "SCM2CPP_LLM_HINTS"))]
         [exe (and (pair? words) (find-executable-path (car words)))]
         [out (if exe
                  (with-output-to-string
                    (lambda ()
                      (parameterize ([current-input-port (open-input-string prompt)])
                        (apply system* exe (cdr words)))))
                  "")]
         [names (filter (lambda (s) (regexp-match? #px"^[a-zA-Z][a-zA-Z0-9!?*<>=+-]*(:[0-9]+)?$" s))
                        (string-split out))])
    (unless exe (eprintf "llm-hints: ~a not found; proceeding unhinted~n" (if (pair? words) (car words) (getenv "SCM2CPP_LLM_HINTS"))))
    (unless (null? names)
      (eprintf "llm-hints: ~a~n" (string-join names " "))
      (putenv "SCM2CPP_INTEG" (string-join names " ")))))

(define result-codes
  (
   ;scmcode2codelist
   scm2cpp-match-list
   (read-source-string file-to-compile)
   (read-file (type-file-path))
   )
)

;#ifndef BOOST_MPI_HPP
;#define BOOST_MPI_HPP
;#endif // BOOST_MPI_HPP

;(display result-codes)

(write-file 
 hpp-fname 
 (string-append "
#ifndef " header-flag-name "
#define " header-flag-name "
"
(car result-codes)
"
#endif // " header-flag-name  "
"
)
)

(write-file 
 cpp-fname
 (string-append "
#include \"" base-name ".hpp\"
// #include \"scm2cpp.hpp\"
"
(cadr result-codes))
)

;; With -M, two more artifacts: an extern "C" wrapper over every collected
;; non-template function whose signature crosses the C ABI -- scalars pass
;; through, boost::array references become element pointers -- and a Python
;; loader that checks shapes and dtypes before handing numpy arrays in.
;; Functions whose signature does not cross (unions, closures, lists) are
;; skipped with a comment, not silently.
(when (getenv "SCM2CPP_PYMODULE")
  (define (scalar-ctype? t) (member t '("int" "std::int64_t" "double" "bool" "void" "float")))
  ;; std::array<double,14400> -> (double 14400 #f); std::vector<double>
  ;; -> (double #f #f), an array whose length the caller supplies rather
  ;; than the type; scm2cpp::span<double> -> (double #f #t), a view the
  ;; wrapper hands the caller's pointer to directly, with the length where
  ;; the function asks for it.  All three are contiguous, so all three
  ;; arrive as an element pointer.
  (define (parse-array t)
    (cond
      [(regexp-match #px"^std::array<\\s*([a-z:_0-9]+)\\s*,\\s*([0-9]+)\\s*>$" t)
       => (lambda (m) (list (cadr m) (string->number (caddr m)) #f))]
      [(regexp-match #px"^scm2cpp::c?span<\\s*([a-z:_0-9]+)\\s*>$" t)
       => (lambda (m) (list (cadr m) #f #t))]
      [(equal? t "scm2cpp::bool_vector") (list "bool" #f #f)]
      [(regexp-match #px"^std::vector<\\s*([a-z:_0-9]+)\\s*>$" t)
       => (lambda (m) (list (cadr m) #f #f))]
      [else #f]))
  (define (np-dtype ct) (case ct [("double") "np.float64"] [("float") "np.float32"]
                              [("int") "np.int32"] [("std::int64_t") "np.int64"] [("bool") "np.bool_"] [else #f]))
  (define (ctypes-scalar ct) (case ct [("double") "ctypes.c_double"] [("float") "ctypes.c_float"]
                               [("int") "ctypes.c_int"] [("std::int64_t") "ctypes.c_int64"] [("bool") "ctypes.c_bool"] [else #f]))
  (define (written-type? t)
    (not (or (regexp-match? #px"^\\s*const\\b" t) (regexp-match? #px"cspan<" t))))
  ;; A name of the program's in the loader: one that Python has as a word of its
  ;; own, or that the loader uses, gets the suffix that C++'s keywords get.
  (define python-names
    (string-split "False None True and as assert async await break class continue def del elif else
                   except finally for from global if import in is lambda nonlocal not or pass raise
                   return try while with yield np ctypes _lib _written"))
  (define (py-name n) (if (member n python-names) (string-append n "_scm") n))
  ;; A function that is NAME_scm because C++ or the translator has a NAME (close,
  ;; reverse; own-functions-apart in rewrite-cxx.scm) has both names in Python.
  (define builtin-names (map schlep-symbol-str translated-primitives))
  (define (both-names? name)
    (and (or (c-global-name? name) (member name builtin-names)) (not (member name python-names))))
  ;; the array N of ET, LEN elements long, as a view
  (define (view-of n et len) (format "scm2cpp::span<~a>(~a, ~a)" et n len))
  (define entries (capi-functions))
  (define lib-name (format "lib~a.so" base-name))
  ;; --cuda: every view parameter takes its length (the device copy
  ;; needs it), and every entry ends with cu::end_call
  (define cuda? (equal? (getenv "SCM2CPP_PARALLEL") "cuda"))
  (define-values (wrappers pyfuncs skipped)
    (for/fold ([ws '()] [ps '()] [sk '()]) ([e entries])
      (let* ([fname (car e)] [ret (cadr e)] [args (caddr e)]
             ;; a function written as a template with its copies: the
             ;; entry keeps its own name and calls the template
             [merged (assoc fname (shape-merged-copies))]
             ;; ::f where a parameter is called f, or std has an f too
             [callee (cond [merged (string-append "::" (cdr merged))]
                           [(or (assoc fname args) (member fname library-function-names)) (string-append "::" fname)]
                           [else fname])]
             ;; X_len, X_v or X_s for the parameter X, s for any, unless a parameter has that name
             [beside (lambda (n what)
                       (let fresh ([m (string-append n what)]) (if (assoc m args) (fresh (string-append m "_")) m)))]
             ;; LEN: the name of the argument that has the array's length, or #f
             [kinds (for/list ([a args])
                      (let ([ct (regexp-replace #px"^const\\s+" (string-trim (cadr a)) "")])
                        (cond [(scalar-ctype? ct) (list 'scalar (car a) ct)]
                              [(parse-array ct)
                               => (match-lambda
                                    [(list et sz view)
                                     (list 'array (car a) et sz view
                                           (and (not sz) (or cuda? (not view) (cadddr a)) (beside (car a) "_len")))])]
                              [else (list 'other (car a) ct)])))])
        (cond
         [(or (not (scalar-ctype? (string-trim ret)))
              (ormap (lambda (k) (eq? (car k) 'other)) kinds))
          (values ws ps (cons fname sk))]
         [else
          (let* ([cargs (string-join
                         (for/list ([k kinds])
                           (match k
                             [`(scalar ,n ,ct) (format "~a ~a" ct n)]
                             [`(array ,n ,et ,_ ,_ ,len)
                              (if len (format "~a* ~a, std::int64_t ~a" et n len) (format "~a* ~a" et n))]))
                         ", ")]
                 ;; A std::vector parameter is rebuilt from the caller's
                 ;; buffer and copied back afterwards, so a function that
                 ;; writes it still writes what the caller passed.
                 ;; a view parameter takes the caller's pointer as it is;
                 ;; only a by-value container needs the copy in and out
                 [dynamic (filter (lambda (k) (and (eq? (car k) 'array)
                                                   (not (cadddr k))
                                                   (not (list-ref k 4))))
                                  kinds)]
                 [pre (apply string-append
                             (for/list ([k dynamic])
                               (match k
                                 [`(array ,n ,et ,_ ,_ ,len)
                                  (format "  ~a ~a(~a, ~a + ~a);\n"
                                          (if (equal? et "bool") "scm2cpp::bool_vector" (format "std::vector<~a>" et))
                                          (beside n "_v") n n len)])))]
                 [post (apply string-append
                              (for/list ([k dynamic])
                                (match k
                                  [`(array ,n ,_ ...)
                                   (format "  std::copy(~a.begin(), ~a.end(), ~a);\n" (beside n "_v") (beside n "_v") n)])))]
                 ;; The template takes its vectors by reference and deduces
                 ;; their types: a view is made here, of the type the copy
                 ;; was written for.
                 [views (if merged
                            (for/list ([k kinds] [a args] #:when (and (eq? (car k) 'array) (list-ref k 4)))
                              (list (cadr k) (regexp-replace #px"^const\\s+" (string-trim (cadr a)) "")))
                            '())]
                 [pre (string-append
                       pre
                       (apply string-append
                              (for/list ([v views])
                                (match (assoc (car v) (map cdr kinds))
                                  [`(,n ,_ ,_ ,_ ,len)
                                   (format "  ~a ~a(~a);\n" (cadr v) (beside n "_s") (if len (format "~a, ~a" n len) n))]))))]
                 [call (string-join
                        (for/list ([k kinds])
                          (match k
                            [`(scalar ,n ,_) n]
                            [`(array ,n ,et ,sz ,view ,len)
                             (cond [(assoc n views) (beside n "_s")]
                                   [view (if len (view-of n et len) n)]
                                   [sz (format "*reinterpret_cast<std::array<~a,~a>*>(~a)" et sz n)]
                                   [else (beside n "_v")])]))
                        ", ")]
                 [w (if (and (null? dynamic) (null? views) (not cuda?))
                        (format "extern \"C\" ~a scm2cpp_~a(~a) {\n  ~a~a(~a);\n}\n"
                                (string-trim ret) fname cargs
                                (if (equal? (string-trim ret) "void") "" "return ")
                                callee call)
                        (format "extern \"C\" ~a scm2cpp_~a(~a) {\n~a  ~a~a(~a);\n~a~a}\n"
                                (string-trim ret) fname cargs pre
                                (if (equal? (string-trim ret) "void") "" (format "~a scm2cpp_r = " (string-trim ret)))
                                callee call (if cuda?
                                    (string-append
                                     (apply string-append
                                            (for/list ([k kinds])
                                              (match k
                                                [`(array ,n ,et ,sz ,view ,len)
                                                 (if (or view sz)
                                                     (let ([s (beside "" "s")])
                                                       (format "  { scm2cpp::span<~a> ~a(~a, ~a); scm2cpp::cu::need_host(~a); }\n" et s n (or sz len) s))
                                                     (format "  scm2cpp::cu::need_host(~a);\n" (beside n "_v")))]
                                                [_ ""])))
                                     (apply string-append
                                            (for/list ([g (capi-arrays)]) (format "  scm2cpp::cu::need_host(::~a);\n" g)))
                                     "  scm2cpp::cu::end_call();\n" post)
                                    post)
                                (if (equal? (string-trim ret) "void") "" "  return scm2cpp_r;\n")))]
                 [pykinds (map (lambda (k) (list* (car k) (py-name (cadr k)) (cddr k))) kinds)]
                 [pyargs (string-join (map cadr pykinds) ", ")]
                 [checks (apply string-append
                                (for/list ([k pykinds] [a args])
                                  (match k
                                    ;; written to: a converted copy would
                                    ;; take the writes and be dropped
                                    [`(array ,n ,et ,sz ,_ ,_)
                                     #:when (written-type? (cadr a))
                                     (string-append
                                      (format "    ~a = _written(~a, ~a, \"~a\")\n" n n (np-dtype et) n)
                                      (if sz (format "    assert ~a.size == ~a, \"~a: expected ~a elements\"\n" n sz n sz) ""))]
                                    [`(array ,n ,et ,sz ,_ ,_)
                                     (if sz
                                         (format "    ~a = np.ascontiguousarray(~a, dtype=~a)\n    assert ~a.size == ~a, \"~a: expected ~a elements\"\n"
                                                 n n (np-dtype et) n sz n sz)
                                         (format "    ~a = np.ascontiguousarray(~a, dtype=~a)\n"
                                                 n n (np-dtype et)))]
                                    [_ ""])))]
                 [callargs (string-join
                            (for/list ([k pykinds])
                              (match k
                                [`(scalar ,n ,_) n]
                                [`(array ,n ,et ,_ ,_ ,len)
                                 (format "~a.ctypes.data_as(ctypes.POINTER(~a))~a" n (ctypes-scalar et) (if len (format ", ~a.size" n) ""))]))
                            ", ")]
                 [argtypes (string-join
                            (for/list ([k kinds])
                              (match k
                                [`(scalar ,_ ,ct) (ctypes-scalar ct)]
                                [`(array ,_ ,et ,_ ,_ ,len)
                                 (format "ctypes.POINTER(~a)~a" (ctypes-scalar et) (if len ", ctypes.c_int64" ""))]))
                            ", ")]
                 [pf (format "_lib.scm2cpp_~a.restype = ~a\n_lib.scm2cpp_~a.argtypes = [~a]\ndef ~a(~a):\n~a    return _lib.scm2cpp_~a(~a)\n~a\n"
                             fname (if (equal? (string-trim ret) "void") "None" (ctypes-scalar (string-trim ret)))
                             fname argtypes
                             (py-name fname) pyargs checks fname callargs
                             (match (regexp-match #px"^(.*)_scm$" fname)
                               [(list _ (? both-names? name)) (format "~a = ~a\n" name fname)]
                               [_ ""]))])
            (values (cons w ws) (cons pf ps) sk))]))))
  (write-file
   (string-append file-to-compile-base-name "_capi.cpp")
   (string-append
    "// extern \"C\" wrappers over the translated functions, for Python and\n"
    "// any other caller that speaks the C ABI. Array parameters arrive as\n"
    "// element pointers: a view parameter takes the pointer as it is, so\n"
    "// the caller's buffer is read and written in place with no copy; a\n"
    "// fixed-extent one is reinterpreted as the std::array the function\n"
    "// expects. The caller guarantees the length either way.\n"
    (if (and (not cuda?) (ormap (lambda (w) (regexp-match? #rx"_len" w)) wrappers))
        (string-append "// X_len is the number of elements of X: it is asked for where the\n"
                       "// function may need it.\n")
        "")
    "// Build (boost includes only if the generated header asks for them,\n"
    "// which a numeric kernel's does not):\n"
    "//   g++ -O2 -std=c++17 -shared -fPIC -I. -o " lib-name " " base-name "_capi.cpp\n"
    "#include \"" base-name ".hpp\"\n#include <vector>\n#include <algorithm>\n"
    ;; for cu::end_call, where nothing in the header is for the device
    (if (and cuda? (not (regexp-match? #rx"scm2cpp-cuda.hpp" (car result-codes)))) "#include \"scm2cpp-cuda.hpp\"\n" "")
    "\n"
    (apply string-append (reverse wrappers))
    (if (null? skipped) ""
        (format "// not exposed (signature does not cross the C ABI): ~a\n"
                (string-join (reverse skipped) ", ")))))
  ;; The loader is meant to be imported, so its file name has to be a
  ;; legal module name: lasso-cov.scm gives lasso_cov.py, not
  ;; lasso-cov.py, which no import statement can name.
  (write-file
   (let-values ([(dir name _) (split-path
                               (string->path file-to-compile-base-name))])
     (let ([mod (string-append
                 (regexp-replace* #px"-" (path->string name) "_") ".py")])
       (if (path? dir) (path->string (build-path dir mod)) mod)))
   (string-append
    "# ctypes loader for " lib-name ", generated alongside it.\n"
    "# Arrays are numpy arrays of the declared dtype; they are made\n"
    "# contiguous on the way in.  One the translated function writes must\n"
    "# already be contiguous and of that dtype: the writes go to it.\n"
    "import ctypes\nimport numpy as np\nfrom pathlib import Path\n\n"
    "_lib = ctypes.CDLL(str(Path(__file__).resolve().parent / \"" lib-name "\"))\n\n"
    "def _written(a, dtype, name):\n"
    "    if not (isinstance(a, np.ndarray) and a.dtype == dtype\n"
    "            and a.flags.c_contiguous and a.flags.writeable):\n"
    "        raise TypeError(name + \" is written in place: pass a writeable, contiguous \"\n"
    "                        + np.dtype(dtype).name + \" array\")\n"
    "    return a\n\n"
    (apply string-append (reverse pyfuncs))))
  (eprintf "pymodule: ~a function(s) exposed~a~n"
           (length wrappers)
           (if (null? skipped) "" (format ", ~a skipped" (length skipped)))))
