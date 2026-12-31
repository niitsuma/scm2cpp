#lang racket/base
;;;; The oracle for the regression suite: run a test program under Racket,
;;;; and compare that output with what the translated C++ printed.
;;;;
;;;;   racket test-oracle.rkt run  PROG.scm          print what Racket produces
;;;;   racket test-oracle.rkt diff RACKET.out CPP.out   compare the two
;;;;
;;;; Translating, compiling and running only shows that the pipeline still
;;;; works. Comparing against the same program's meaning in Racket is what
;;;; shows the translation still means the same thing. No expected-output
;;;; files to maintain: Scheme itself is the specification.
;;;;
;;;; `run' evaluates the program in racket/base, with what the subset has
;;;; beside it:
;;;;   - the macros of array-macros.scm that Racket does not have, and
;;;;     define-macro.  Racket expands them, the program's own macros and
;;;;     its own for/sum and for/fold, so a program that uses any of them
;;;;     is a test of macro-expand.scm too;
;;;;   - a one-armed (if c t) is legal, and yields void when c is false;
;;;;   - force accepts a bare thunk, because a user delay macro expands to
;;;;     one, and make-promise takes a thunk and memoises it, matching
;;;;     scm2cpp.hpp rather than R7RS.
;;;;
;;;; `diff' compares token by token, so that printed numbers agree when they
;;;; denote the same value: Racket writes 2.0 and 3.00009155413138 where C++
;;;; writes 2 and 3.00009 (six significant digits by default). Tokens that
;;;; both parse as numbers agree within SCM2CPP_TOL (default 1e-5, relative);
;;;; #t and #f compare equal to 1 and 0, +inf.0 to inf; anything else must
;;;; match exactly.

(require racket/string
         (only-in racket/list partition)
         (only-in racket/promise [force rkt-force] promise?)
         (only-in "scm-include.rkt" read-source-forms)
         (only-in "array-macros.scm" layer-macros))

;;;; ---- the shims the subset assumes -----------------------------------

(define shims
  '(begin
     ;; (if c t) is a legal statement in the subset; Racket demands an else.
     (define-syntax if
       (syntax-rules ()
         [(_ c t) (rkt-if c t (void))]
         [(_ c t e) (rkt-if c t e)]))
     ;; A user delay macro expands to a bare lambda; the pre-pass expands a
     ;; bare (delay E) to (make-promise (lambda () E)). scm2cpp.hpp's promise
     ;; memoises a thunk, so mirror that rather than R7RS make-promise.
     (define (make-promise th)
       (if (procedure? th)
           (let ([done #f] [val #f])
             (lambda ()
               (unless done (set! val (th)) (set! done #t))
               val))
           th))
     ;; A bare (delay E), which the pre-pass turns into the above. Racket's
     ;; own delay would build a promise this force also accepts, but not the
     ;; memoising thunk the header actually emits, so shadow it.
     (define-syntax-rule (delay e ...) (make-promise (lambda () e ...)))
     (define (force x)
       (cond [(procedure? x) (x)]
             [(promise? x) (rkt-force x)]
             [else x]))
     ;; (memo-call M E KEY ...): E once per distinct key, as
     ;; scm2cpp.hpp's memo_get; (memo-range V N) keys by V's first N
     ;; elements.
     (define (memo-range v n) (for/list ([i (in-range n)]) (vector-ref v i)))
     (define-syntax-rule (memo-call m e k ...)
       (let ([key (list k ...)])
         (if (hash-has-key? m key)
             (hash-ref m key)
             (let ([v e]) (hash-set! m key v) v))))
     ;; R7RS's vector-for-each, which racket/vector does not provide.
     (define (vector-for-each f v)
       (for ([x (in-vector v)]) (f x)))))

(define (run-program path)
  (define-values (macros program) (partition macro-definition? (read-source-forms path)))
  (define ns (make-base-namespace))
  (parameterize ([current-namespace ns])
    (namespace-require 'racket/vector)
    (namespace-require '(only racket/list make-list))
    (namespace-require '(rename racket/base rkt-if if))
    ;; a macro of the program's runs at phase 1
    (namespace-require '(for-syntax racket/base))
    (namespace-require 'mzlib/defmacro)
    ;; Injected rather than required, so that the program's own force may
    ;; shadow the one here without a module-level clash.
    (namespace-set-variable-value! 'rkt-force rkt-force #t ns)
    (namespace-set-variable-value! 'promise? promise? #t ns)
    (define racket-has (namespace-mapped-symbols ns))
    (define program-has (map defined-name program))
    (for ([(name expansion) layer-macros]
          #:unless (or (memq name racket-has) (memq name program-has)))
      (eval `(define-macro ,name ,(lambda arguments (expansion (cons name arguments))))))
    (eval shims)
    ;; a function of the program's under a builtin's name is that one in its own
    ;; body, too, and in what stands above it
    (define own (filter (lambda (f) (memq f racket-has)) (map defined-function program)))
    (eval `(define-values ,own (values ,@(map not own))))
    ;; a macro may be used above its definition
    (for-each eval macros)
    (for-each eval program)
    ;; a program that does not call its main itself has it called, as C++ does
    (when (and (memq 'main program-has) (not (member '(main) program)))
      (void (eval '(main))))))

(define (macro-definition? form)
  (and (pair? form) (memq (car form) '(define-macro defmacro define-syntax define-syntax-rule)) #t))

;; the name a top-level form defines, #f if it defines none
(define (defined-name form)
  (and (pair? form) (eq? (car form) 'define)
       (if (pair? (cadr form)) (caadr form) (cadr form))))

;; ... and #f as well if that is no function
(define (defined-function form)
  (and (defined-name form)
       (or (pair? (cadr form)) (and (pair? (caddr form)) (eq? (caaddr form) 'lambda)))
       (defined-name form)))

;;;; ---- comparing the two outputs --------------------------------------

(define tol
  (let ([s (getenv "SCM2CPP_TOL")])
    (or (and s (string->number s)) 1e-5)))

(define (normalise t)
  (cond [(string=? t "#t") "1"]
        [(string=? t "#f") "0"]
        [(member t '("+inf.0" "-inf.0")) (if (string-prefix? t "-") "-inf" "inf")]
        [(member t '("+nan.0" "-nan")) "nan"]
        [else t]))

;; A token need not be a bare number: tfs-lasso prints beta_hat=0.000436075.
;; Split it into the literal text between numbers and the numbers themselves,
;; so the text must match exactly while the numbers only have to agree.
(define number-rx
  #px"[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?(?:/[0-9]+)?")

(define (segments s)
  (let loop ([pos 0] [acc '()])
    (define m (regexp-match-positions number-rx s pos))
    (cond
      [(not m) (reverse (cons (substring s pos) acc))]
      [else
       (define start (caar m))
       (define end (cdar m))
       (loop end (list* (cons 'num (substring s start end))
                        (substring s pos start)
                        acc))])))

(define (numbers-agree? a b)
  (define x (string->number a))
  (define y (string->number b))
  (and x y (real? x) (real? y)
       (let ([x (exact->inexact x)] [y (exact->inexact y)])
         (<= (abs (- x y)) (* tol (max 1.0 (abs x) (abs y)))))))

(define (token=? a b)
  (let ([a (normalise a)] [b (normalise b)])
    (or (string=? a b)
        (let ([sa (segments a)] [sb (segments b)])
          (and (= (length sa) (length sb))
               (for/and ([u sa] [v sb])
                 (cond [(and (pair? u) (pair? v)) (numbers-agree? (cdr u) (cdr v))]
                       [(and (string? u) (string? v)) (string=? u v)]
                       [else #f])))))))

(define (lines-of path)
  (for/list ([l (in-list (string-split (file->string* path) "\n"))])
    (string-split l)))

(define (file->string* path)
  (call-with-input-file path (lambda (in) (port->string* in))))

(define (port->string* in)
  (let loop ([acc '()])
    (define l (read-line in 'any))
    (if (eof-object? l)
        (string-join (reverse acc) "\n")
        (loop (cons l acc)))))

;; Returns #f when equal, otherwise a sentence saying where they part.
(define (compare a-path b-path)
  (define a (lines-of a-path))
  (define b (lines-of b-path))
  (cond
    [(not (= (length a) (length b)))
     (format "line count ~a vs ~a" (length a) (length b))]
    [else
     (for/or ([la a] [lb b] [n (in-naturals 1)])
       (cond
         [(not (= (length la) (length lb)))
          (format "line ~a: ~a tokens vs ~a" n (length la) (length lb))]
         [else
          (for/or ([ta la] [tb lb] [k (in-naturals 1)])
            (and (not (token=? ta tb))
                 (format "line ~a token ~a: racket ~a / c++ ~a" n k ta tb)))]))]))

;;;; ---- entry point -----------------------------------------------------

(define args (current-command-line-arguments))
(when (zero? (vector-length args))
  (eprintf "usage: test-oracle.rkt run PROG.scm | diff RACKET.out CPP.out\n")
  (exit 2))

(case (vector-ref args 0)
  [("run") (run-program (vector-ref args 1))]
  [("diff")
   (define why (compare (vector-ref args 1) (vector-ref args 2)))
   (when why (printf "~a\n" why) (exit 1))]
  [else (eprintf "unknown mode: ~a\n" (vector-ref args 0)) (exit 2)])
