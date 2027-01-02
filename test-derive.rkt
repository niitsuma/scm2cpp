#lang racket
;;;; End to end: a naive moving-average lasso, written with no
;;;; knowledge of the covariance update, runs through the fixpoint
;;;; driver.  Differencing produces the memo and the Gram kernel, the
;;;; subset merge folds the column norms into the Gram diagonal, and
;;;; normalization plus lag lowering turn the Gram build into a
;;;; table for each lag, as the hand-written covariance kernel has.
;;;; The derived program must print the naive numbers -- through the
;;;; Racket oracle and through the actual C++ it translates to.

(require (file "rewrite-driver.scm") (only-in (file "rewrite-derive.scm") derive-forms derive-log tidy costs-known)
         (only-in (file "sexp-walk.scm") walk-collect))

;; every rule of the driver is reachable: a program whose only
;; redundancy is a const fold re-evaluated across sweeps -- nothing to
;; difference, merge or lower -- is carried by the precompute rule
;; alone, and by it exactly once
(define scaled
  '((range-for (sweep iters)
      (range-for (j p)
        (vector-set! beta j
                     (+ (vector-ref beta j)
                        (* 0.1 (array-sum (* (row x j) y)))))))))
;; the shapes of the design matrix and of the vectors, which the function declares
(define dims '((x (p nobs))))
(define exts '((ps . n) (y . nobs) (xnorm . p) (resid . nobs)))
(let-values ([(out log) (derive-fixpoint/log scaled 'resid 'beta #:dims dims #:extents exts)])
  (unless (equal? log '(precompute))
    (printf "NG: expected one precompute firing, got ~s\n" log) (exit 1)))
;; where the shape of x is not known, the table is right only if a first sweep
;; reads those rows as well, and the log says so
(let-values ([(out log) (derive-fixpoint/log scaled 'resid 'beta #:extents exts)])
  (unless (equal? log '(precompute (< 0 iters)))
    (printf "NG: a row that nobody declared is read before the sweeps: ~s\n" log) (exit 1)))

;; a sweep that makes its tables anew once in a while has steps of the scratch in it, and products with it: it is not
;; differenced again
(let-values ([(out log) (derive-fixpoint/log '((range-for (sweep iters)
                                                 (range-for (j p)
                                                   (let ((d (* 0.1 (array-sum (* (row x j) resid)))))
                                                     (vector-set! beta j (+ (vector-ref beta j) d))
                                                     (array-dec! resid (scale d (row x j)))))
                                                 (array-div! resid (sqrt (array-sum (* resid resid))))))
                                             'resid 'beta #:dims dims #:extents exts)])
  (unless (and (equal? log '(differencing (pays (< p nobs)))) (= 1 (length (walk-collect (lambda (e) (and (pair? e) (eq? (car e) '%anew))) out))))
    (printf "NG: a sweep that makes its tables anew: ~s\n" log) (exit 1)))

(define stmts
  '((range-for (w p)
      (range-for (i nobs)
        (array-set! x w i (/ (- (vector-ref ps (+ wmax i))
                                (vector-ref ps (- (+ wmax i) (+ w 1))))
                             (* 1.0 (+ w 1))))))
    (range-for (j p)
      (vector-set! xnorm j (array-sum (* (row x j) (row x j)))))
    (range-for (i nobs)
      (vector-set! resid i (vector-ref y i)))
    (range-for (sweep iters)
      (range-for (j p)
        (let ((old (vector-ref beta j)))
          (let ((rho (+ (array-sum (* (row x j) resid))
                        (* old (vector-ref xnorm j)))))
            (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 nobs)))
                           (vector-ref xnorm j))))
              (vector-set! beta j bnew)
              (array-dec! resid (scale (- bnew old) (row x j))))))))))

(define-values (derived firing-log)
  (derive-fixpoint/log stmts 'resid 'beta #:restore? #f
                       #:extents exts #:dims dims))

;; the full chain: differencing makes the memo and the Gram; the
;; merge folds the norms into the diagonal; the Gram build lowers to
;; its lag table; the memo initialization lowers to the mixed-base
;; (ps, y) table -- accepted speculatively because it leaves the
;; design matrix unread -- and the dead-fill round then collects the
;; design matrix, the residual copy and the restoration snapshot
;; the precompute firing is the inverse-factor hoist: the lowered
;; Gram element's divisions become two table reads.  The lag tables are for
;; sums that have terms.
(define chain '(differencing merge lower lower precompute merge dead-fill (< 0 nobs) (< 0 p) (pays (< p nobs))))
(unless (equal? firing-log chain)
  (printf "NG: firing log ~s\n" firing-log) (exit 1))

;; the three firings, visible in the result: no read of the small
;; table, one fold, the sum for each lag of the steps of ps and y, and the running sums of the
;; lags of the steps with themselves
(define ds (format "~s" derived))
(unless (not (regexp-match #rx"vector-ref xnorm" ds))
  (printf "NG: column norms not merged into the Gram diagonal\n") (exit 1))
(unless (match (walk-collect (lambda (e) (and (pair? e) (eq? (car e) 'array-sum))) derived) [`((array-sum (* (slice ,_ ,_ ,_) (slice y ,_ ,_)))) #t] [_ #f])
  (printf "NG: a fold survived the full chain\n") (exit 1))
(unless (= 1 (length (regexp-match* #rx"range-for [(]lag" ds)))
  (printf "NG: expected the (ps ps) lag build\n") (exit 1))
;; .. and both tables are looked at before they are used: where a sum has lost its digits, the rows are made, and
;; the products with them, in the box that no rule looks into
(unless (= 2 (length (walk-collect (lambda (e) (match e [`(%again! ,_ ,(box s) . ,_) (pair? (walk-collect (lambda (e) (match e [`(array-sum (* (row . ,_) ,_)) #t] [_ #f])) s))] [_ #f])) derived)))
  (printf "NG: no way back to the products as written\n") (exit 1))
;; the derived program computes without the design matrix at all
(unless (not (regexp-match #rx"row x |array-set! x " ds))
  (printf "NG: the design matrix survived\n") (exit 1))

;; the merge comparison runs modulo normalization: the same norms
;; written through the other doorway -- array-dot instead of a summed
;; product -- must still fold into the Gram diagonal
(let ([stmts2 (for/list ([s stmts])
                (match s
                  [`(range-for (j p) (vector-set! xnorm j ,_))
                   '(range-for (j p)
                      (vector-set! xnorm j
                                   (array-dot (row x j) (row x j))))]
                  [_ s]))])
  (let-values ([(out2 log2)
                (derive-fixpoint/log stmts2 'resid 'beta #:restore? #f
                                     #:extents exts #:dims dims)])
    (unless (equal? log2 chain)
      (printf "NG: dot-doorway firing log ~s\n" log2) (exit 1))
    (when (regexp-match #rx"vector-ref xnorm" (format "~s" out2))
      (printf "NG: dot-doorway norms not merged\n") (exit 1))))

;; ---------------- the program pair ----------------

;; BODY is the program's, or what the driver has made of that

(define (program body)
  `((define (soft-threshold z g)
      (cond ((> z g) (- z g))
            ((< z (- 0.0 g)) (+ z g))
            (else 0.0)))
    (define (main)
      (let ((wmax 3) (nobs 4) (p 3) (n 8) (iters 3) (lam 0.05)
            (ps (vector 0.0 1.0 3.0 4.0 8.0 9.0 13.0 15.0))
            (y (vector 1.0 -1.0 2.0 0.5))
            (x (make-vector 12 0.0))
            (xnorm (make-vector 3 0.0))
            (resid (make-vector 4 0.0))
            (beta (make-vector 3 0.0)))
        (with-arrays ((ps (n)) (x (p nobs)) (resid (nobs)))
          ,@(costs-known (tidy body))
          0)
        (do ((t 0 (+ t 1))) ((= t 3))
          (display (vector-ref beta t)) (display " "))
        (newline)))
    (main)))

(define naive-prog (program stmts))
(define derived-prog (program derived))

(define (run-oracle prog)
  (define f (make-temporary-file "drv~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define out (with-output-to-string
                (lambda ()
                  (system* (find-executable-path "racket")
                           "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  out)

(define (nums s) (map string->number (string-split s)))
(define (close? a b)
  (and (= (length a) (length b)) (andmap number? a) (andmap number? b)
       (for/and ([x a] [y b])
         (< (abs (- x y)) (* 1e-9 (max 1.0 (abs x)))))))

(define naive-lines
  (filter non-empty-string? (string-split (run-oracle naive-prog) "\n")))
(define derived-lines
  (filter non-empty-string? (string-split (run-oracle derived-prog) "\n")))
(unless (and (pair? naive-lines)
             (= (length naive-lines) (length derived-lines))
             (for/and ([a naive-lines] [b derived-lines])
               (close? (nums a) (nums b))))
  (printf "NG: derived program moved a number under the oracle\n~s\n~s\n"
          naive-lines derived-lines)
  (exit 1))

;; ---- the local-scratch shape: is the liveness machinery needed? ----

;; When resid and xnorm are declared and initialized at the head of
;; the kernel itself, scratch-ness is a syntactic fact of the
;; statement list: nothing after the sweep reads resid.  'auto
;; licenses the restore-elision from that fact alone -- the
;; parameter-liveness pass and the internalization pass never run.
(let-values ([(d log) (derive-fixpoint/log stmts 'resid 'beta
                                           #:restore? 'auto
                                           #:extents exts #:dims dims)])
  (unless (equal? log
                  chain)
    (printf "NG: auto firing log ~s\n" log) (exit 1))
  (when (regexp-match #rx"array-dec! resid" (format "~s" d))
    (printf "NG: auto emitted a restoration for a dead scratch\n") (exit 1)))

;; a later read of the scratch forces the restoration back on, and
;; the restored values are the naive ones
(define stmts-observed
  (append stmts '((display (vector-ref resid 0)) (newline))))
;; with the scratch observed, restoration keeps the design matrix
;; alive, so the speculative memo lowering finds nothing newly dead
;; and rolls back: the memo fold stays, and so does x
(define-values (d-obs log-obs)
  (derive-fixpoint/log stmts-observed 'resid 'beta
                       #:restore? 'auto #:extents exts #:dims dims))
(unless (equal? log-obs '(differencing merge lower precompute merge (< 0 nobs) (< 0 p) (pays (< p nobs))))
  (printf "NG: observed firing log ~s\n" log-obs) (exit 1))
(unless (member '(display (vector-ref resid 0)) d-obs)
  (printf "NG: observed read vanished\n") (exit 1))
(unless (regexp-match #rx"array-dec! resid" (format "~s" d-obs))
  (printf "NG: observed scratch lost its restoration\n") (exit 1))
(let ([a (filter non-empty-string?
                 (string-split (run-oracle (program stmts-observed)) "\n"))]
      [b (filter non-empty-string?
                 (string-split (run-oracle (program d-obs)) "\n"))])
  (unless (and (pair? a) (= (length a) (length b))
               (for/and ([x a] [y b]) (close? (nums x) (nums y))))
    (printf "NG: restoration moved a number\n~s\n~s\n" a b) (exit 1)))

;; the function boundary: with the design matrix built outside the
;; derived scope, the lag lowering has no definition to inline --
;; differencing and merge still carry, the Gram build stays naive.
;; Nothing reads the scratch afterwards, so no restore is emitted and
;; nothing is left for dead-fill to collect.
;; Localizing the scratch is free; severing the definition of x from
;; the kernel is not.
(let-values ([(d log) (derive-fixpoint/log (cdr stmts) 'resid 'beta
                                           #:restore? 'auto
                                           #:extents exts #:dims dims)])
  (unless (equal? log '(differencing merge (pays (< p nobs))))
    (printf "NG: boundary firing log ~s\n" log) (exit 1)))

;; the increment: the residual kept as X beta - y, updated by
;; (array-inc! resid ..) and read negated, differences the same way --
;; the memo moves by +G d -- and the observed residual is restored by
;; adding X' times the summed update coefficients back.  With an increment and a decrement of the same
;; scratch in one sweep the restoration goes the way of the first, and the sum has the other's with its sign turned.
(define (inc-stmts update)
  `((range-for (j p)
      (vector-set! xnorm j (array-sum (* (row x j) (row x j)))))
    (range-for (i nobs)
      (vector-set! resid i (- 0.0 (vector-ref y i))))
    (range-for (sweep iters)
      (range-for (j p)
        (let ((old (vector-ref beta j)))
          (let ((rho (- (* old (vector-ref xnorm j))
                        (array-sum (* (row x j) resid)))))
            (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 nobs)))
                           (vector-ref xnorm j))))
              (vector-set! beta j bnew)
              ,@update)))))
    (display (vector-ref resid 0)) (newline)))
(let-values ([(d log) (derive-fixpoint/log
                       (inc-stmts '((array-inc! resid (scale (- bnew old) (row x j)))))
                       'resid 'beta #:restore? 'auto #:dims dims)])
  (unless (memq 'differencing log)
    (printf "NG: increment did not difference: ~s\n" log) (exit 1))
  (unless (and (regexp-match #rx"array-inc! c" (format "~s" d))
               (regexp-match #rx"array-inc! resid" (format "~s" d))
               (not (regexp-match #rx"array-dec!" (format "~s" d))))
    (printf "NG: increment memo or restore went the wrong way\n~s\n" d) (exit 1)))
(let-values ([(d log) (derive-fixpoint/log
                       (inc-stmts '((array-inc! resid (scale (- bnew old) (row x j)))
                                    (array-dec! resid (scale (* 0.5 (- bnew old)) (row x j)))))
                       'resid 'beta #:restore? 'auto #:dims dims)])
  (unless (memq 'differencing log)
    (printf "NG: mixed increment and decrement did not difference: ~s\n" log) (exit 1))
  (unless (and (regexp-match #rx"array-inc! c" (format "~s" d)) (regexp-match #rx"array-dec! c" (format "~s" d))
               (regexp-match #rx"array-inc! resid" (format "~s" d)) (not (regexp-match #rx"array-dec! resid" (format "~s" d))))
    (printf "NG: mixed increment and decrement: the wrong way\n~s\n" d) (exit 1)))

;; dead fills chain through the driver: the unread table goes first,
;; then the table only it was reading
(let-values ([(d log)
              (derive-fixpoint/log
               '((range-for (i n) (vector-set! aa i (* (vector-ref y i) 2.0)))
                 (range-for (i n) (vector-set! bb i (+ (vector-ref aa i) 1.0)))
                 (range-for (i n) (vector-set! outv i (vector-ref y i)))
                 (display (vector-ref outv 0)))
               'resid 'beta)])
  (unless (equal? log '(dead-fill dead-fill))
    (printf "NG: chain firing log ~s\n" log) (exit 1))
  (when (regexp-match #rx"vector-set! aa|vector-set! bb" (format "~s" d))
    (printf "NG: dead fills survived the chain\n") (exit 1)))

;; ---------------- and through the translator ----------------

;; the translator subprocess needs the bundled rkanren when the
;; caller has not registered one -- the same fallback run-tests.sh uses
(unless (getenv "PLTCOLLECTS")
  (putenv "PLTCOLLECTS" (format "~a/vendor:" (current-directory))))

(define workdir (make-temporary-directory "drvcpp~a"))
(define scmfile (build-path workdir "derived.scm"))
;; the oracle program ends with a top-level (main) call; the translator
;; emits that call itself, so the translated source must not carry it
(with-output-to-file scmfile
  (lambda () (for ([s derived-prog]
                   #:unless (equal? s '(main)))
               (writeln s))))
(unless (system* (find-executable-path "racket")
                 "scm2cpp-file.scm" "-t" "scm2c.typ" (path->string scmfile))
  (printf "NG: translation failed\n") (exit 1))
(define cppfile (build-path workdir "derived.cpp"))
;; the .cpp only includes the header; the generated code is the .hpp
(define cpp (file->string (build-path workdir "derived.hpp")))
;; the lag build made it into the C++: a guarded product accumulating
;; into the running sums of a lag
(unless (regexp-match #rx"fore[0-9]+" cpp)
  (printf "NG: no lag table in the C++\n") (exit 1))
;; a numeric kernel earns the minimal runtime: the define is present,
;; no generated line says boost, and the compile below carries none of
;; the forced boost includes the full profile needs
(unless (regexp-match #rx"SCM2CPP_MINIMAL" cpp)
  (printf "NG: kernel not given the minimal runtime\n") (exit 1))
(when (regexp-match #rx"boost" cpp)
  (printf "NG: boost text in a minimal kernel\n") (exit 1))
(define exe (build-path workdir "derived.exe"))
(unless (system (format "g++ -O2 -std=c++17 -I~a -o ~a ~a"
                        (current-directory) exe cppfile))
  (printf "NG: C++ compile failed\n") (exit 1))
(define cppout (with-output-to-string (lambda () (system* exe))))
;; the executable prints at cout's own precision; the suite's numeric
;; diff is the arbiter of whether that matches the oracle, so it is
;; the arbiter here too
(define ofile (build-path workdir "oracle.txt"))
(define cfile (build-path workdir "cpp.txt"))
;; the oracle ran the program once per doorway; the executable ran
;; once, so one doorway's line is the reference
(with-output-to-file ofile
  (lambda () (display (car naive-lines)) (newline)))
(with-output-to-file cfile (lambda () (display cppout)))
(unless (system* (find-executable-path "racket")
                 "test-oracle.rkt" "diff"
                 (path->string ofile) (path->string cfile))
  (printf "NG: C++ output differs\n~s\n~s\n" naive-lines cppout)
  (exit 1))
(delete-directory/files workdir)

;; What stands in front of the derived body, but for the test that it is worth
;; it: no table of it has a number of elements below 0, and no loop that it adds
;; ends below its start; and, where the shapes do not say so, that what is
;; computed before the loops the original computes as well.  Lag sums are made for windows
;; that have elements, and for elements that somebody asks for.
(define (tests-of . body)
  (define decls '((y (n)) (g (p q)) (w (n)) (c (p)) (x (p n)) (r (n)) (b (p))))
  (match (derive-forms `((define (f ,@(map car decls) n p q m h iters) (with-arrays ,decls ,@body))) (lambda (g ps) ps))
    [`((define ,_ (with-arrays ,_ (if ,t ,_ ,_))))
     (filter (lambda (t) (not (match t [`(< p . ,_) #t] [`(< ,(? pair?) ,_) #t] [_ #f]))) (match t [`(and ,ts ...) ts] [_ (list t)]))]
    [_ 'as-it-was]))
(define (lagged a b) `(array-sum (* (slice y ,a (+ ,a m)) (slice y ,b (+ ,b m)))))
(define (sums of) `(range-for (t iters) (range-for (j ,(cadr of)) (vector-set! w j (+ (vector-ref w j) ,(car of))))))
(for ([c `((((< 0 m) (< 0 p) (< 0 q))        (range-for (j p) (range-for (k q) (array-set! g j k ,(lagged 'j 'k)))))
           (as-it-was                        (range-for (j p) (range-for (k q) (array-set! g j k (+ ,(lagged 'j '(+ k h)) ,(lagged 'j 'k))))))
           (((< 0 iters) (<= 0 (- n 1)))     ,(sums '((sqrt (+ 9.0 (vector-ref y j))) (- n 1))))
           (as-it-was                        ,(sums '((if (< j m) (/ 1.0 (vector-ref y j)) 1.0) (- n 1))))
           (as-it-was                        (begin (set! n (- n 1)) ,(sums '((sqrt (+ 9.0 (vector-ref y j))) (- n 1)))))
           ;; a table for these is made by rewrite-rangefold.scm, for any program
           (as-it-was                        (range-for (j p) (vector-set! c j (array-sum (slice y j (+ j m))))))
           ;; the coefficient is read before the sweeps where the memo is formed
           (((< 0 iters))                    (range-for (t iters)
                                               (range-for (j p)
                                                 (let* ((old (vector-ref b j))
                                                        (new (+ old (* (vector-ref w j) (array-sum (* (row x j) r))))))
                                                   (vector-set! b j new)
                                                   (array-dec! r (scale (- new old) (row x j))))))))])
  (unless (equal? (tests-of (cadr c)) (car c))
    (printf "NG: the tests in front of ~s: ~s\n" (cadr c) (tests-of (cadr c))) (exit 1)))

;; The norms of the rows are the diagonal of their products, whichever of the two
;; tables is made first; but not where somebody reads them before the products
;; are there, or after the let of the products, or where a row or a product has
;; another value by then.
(define (rules-for outputs . body)
  (define own-g? (match body [`(,_ ... (let ((g . ,_)) . ,_) ,_ ...) #t] [_ #f]))
  (define decls `((x (p n)) (y (n)) (w (n)) (d (p)) (c (p)) ,@(if own-g? '() '((g (p p)))) (r (n)) (b (p))))
  (derive-forms `((define (f ,@(map car decls) n p s iters) (with-arrays ,decls ,@body))) (lambda (g ps) outputs))
  (match (derive-log) [(list (cons 'f rules)) rules] [_ '()]))
(define products '(range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row x j) (row x k)))))))
(define norms '(range-for (j p) (vector-set! d j (array-sum (* (row x j) (row x j))))))
(define uses '(range-for (j p) (vector-set! c j (+ (vector-ref d j) (array-ref g j 0)))))
(define (copy from) `(range-for (j p) (vector-set! b j ,from)))
(define (with-table . body) `(let ((g (make-vector (* p p) 0.0))) (with-arrays ((g (p p))) ,@body)))
(for ([c `((#t (,products ,norms ,uses)) (#t (,norms ,products ,uses))
           (#t (,(with-table products norms uses))) (#t (,norms ,(with-table products uses)))
           (#f (,(with-table products (copy '(array-ref g j 0))) ,norms ,(copy '(vector-ref d j))))
           (#f (,norms ,(copy '(vector-ref d j)) ,products ,uses))
           (#f (,products (vector-set! x 0 1.0) ,norms ,uses))
           (#f (,products (range-for (j p) (array-set! g j j 0.0)) ,norms ,uses)))])
  (unless (eq? (and (memq 'merge (apply rules-for '(b c) (cadr c))) #t) (car c))
    (printf "NG: the norms ~a the products' diagonal: ~s\n" (if (car c) "are not taken from" "are taken from") (cadr c)) (exit 1)))

;; Where the statements are that are derived, each part under tests of its own.  The value is how many
;; sweeps are differenced, and the tests that are asked: of each part, in the order of the text.
(define (parts-of . body)
  (define new (derive-forms `((define (f x z r b c w n p q m iters) ,@body)) (lambda (g ps) ps)))
  (define (made? e) (pair? (walk-collect (lambda (e) (match e [`(make-vector . ,_) #t] [_ #f])) e)))
  (define (asked e)
    (match e
      [`(if ,t ,(and derived `(begin . ,_)) ,(and original `(begin . ,_))) #:when (and (made? derived) (not (made? original)))
       (list (match t [`(and ,ts ...) ts] [_ (list t)]))]
      [(? list?) (append-map asked e)]
      [_ '()]))
  (unless (null? (walk-collect (lambda (e) (match e [`(if ,_ ,_ ,_ ,_ . ,_) #t] [_ #f])) new)) (printf "NG: an if with too many arms:\n~s\n" new) (exit 1))
  (cons (count (lambda (x) (eq? x 'differencing)) (append-map cdr (derive-log))) (asked new)))
(define ((shapes-of . ds) . ss) `(with-arrays ,(filter (lambda (d) (memq (car d) ds)) '((x (p n)) (z (q n)) (r (n)) (b (p)) (c (q)) (w (n)))) ,@ss))
(define all-declared (shapes-of 'x 'z 'r 'b 'c 'w))
(define (rounds . ss) `(range-for (t iters) ,@ss))
(define (along x b p) `(range-for (j ,p) (let* ((old (vector-ref ,b j)) (new (+ old (* 0.1 (array-sum (* (row ,x j) r)))))) (vector-set! ,b j new) (array-dec! r (scale (- new old) (row ,x j))))))
;; The tables of P rows are worth it where P < N, and if there are rounds enough to make up for them, be they of one loop,
;; of two, or of loops around each other; nothing is asked of rounds that nobody can count.
(let ([x (along 'x 'b 'p)] [z (along 'z 'c 'q)] [again '(range-for (i n) (vector-set! r i (vector-ref w i)))] [x-alone (shapes-of 'x 'r 'b)])
  (for ([c `(;; one after the other in each round; in two loops, each to be faster by itself
             ((1 ((< (+ p q) n) (< (+ p q) (* 2 iters)))) ,(all-declared (rounds x z)))
             ((1 ((< p n) (< p (* 4 iters)))) ,(all-declared (rounds x x)))
             ((2 ((< p n) (< p (* 2 iters))) ((< q n) (< q (* 2 iters)))) ,(all-declared (rounds x) (rounds z)))
             ((1 ((< p n) (< p (* 4 iters)))) ,(all-declared (rounds x) '(vector-set! w 0 1.0) (rounds x)))
             ((1 ((< p n) (< p (+ (* 2 iters) (* 20 m))))) ,(all-declared (rounds x) `(range-for (t 10) (range-for (k m) ,x))))
             ;; .. with a factor of all of r in the rounds, or between the two loops; not by another number for each element
             ((1 ((< p n) (< p (* 2 iters)))) ,(all-declared (rounds x '(array-mul! r 0.5))))
             ((1 ((< p n) (< p (* 4 iters)))) ,(all-declared (rounds x) '(range-for (i n) (vector-set! r i (/ (vector-ref r i) (+ 1.0 m)))) (rounds x)))
             ((2 ((< p n) (< p (* 2 iters)))) ,(all-declared (rounds x) '(array-mul! r w) (rounds x)))
             ;; the arms of a test; what the test has said need not be asked, and may say that there is nothing to win
             ((2 ((< p n) (< p (* 2 iters))) ((< q n) (< q (* 2 iters)))) ,(all-declared `(if (> m 0) ,(rounds x) ,(rounds z))))
             ((2 ((< p n) (< p (* 2 iters))) ((< q n) (< q (* 2 iters)))) ,(all-declared '(vector-set! w 0 1.0) `(if (> m 0) ,(rounds x) ,(rounds z))))
             ((2 ((< p n) (< p (* 2 iters))) ((< q n) (< q (* 2 iters)))) (if (> m 0) ,(all-declared (rounds x) (rounds z)) 0))
             ((2 ((< p n) (< p (* 2 iters))) ((< p n) (< p (* 2 iters)))) (cond ((= m 0) ,(x-alone (rounds x))) ((= m 1) 0) (else ,(x-alone (rounds x)))))
             ((0)                                 (cond ((g m) => (lambda (k) ,(x-alone (rounds x)))) (else 0)))
             ((1 ((< p (* 2 iters))))             (if (> n p) ,(x-alone (rounds x)) 0))
             ((1 ((< p (* 2 iters))))             (unless (or (= m 0) (>= p n)) ,(x-alone (rounds x))))
             ((1)                                 (if (and (> n p) (< p (* 2 iters))) ,(x-alone (rounds x)) 0))
             ((0)                                 (if (> n p) 0 ,(x-alone (rounds x))))
             ((1 ((< p n) (< p (* 2 iters))))     (when (> n p) (set! p (+ p 1)) (let ((k p)) ,(x-alone (rounds x)))))
             ;; declared in a loop, whose tables are made in front of it if it has a round
             ((1 ((< 0 m) (< p n) (< p (* 2 iters m)))) (range-for (h m) ,(all-declared again (rounds x))))
             ((1 ((< 0 m) (not (= 0 q)) (not (< 1.0 m)) (< p n) (< p (* 2 iters m q))))
              (range-for (h m) (do ((k 0 (+ k 1)) (e 1.0 (* 0.5 e))) ((or (= k q) (< e m))) ,(all-declared again (rounds x)))))
             ;; rounds that have an end at the latest, and some that nobody can count
             ((1 ((< p n) (< p (* 2 m))))         ,(all-declared `(do ((k 0 (+ k 1)) (e 1.0 (* 0.5 e))) ((or (< e 0.1) (>= k m))) ,x)))
             ((1 ((< p n)))                       ,(all-declared `(do ((e 1.0 (* 0.5 e))) ((< e 0.1)) ,x)))
             ((1 ((< p n) (< p (* 2 iters))))     (range-for (h m) (if (> h 1) ,(all-declared again (rounds x)) 0)))
             ((1 ((< p n) (< p (* 2 iters))))     (range-for (h m) (let ((x (f h))) ,(x-alone '(vector-set! r 0 1.0) (rounds x)))))
             ;; a single round asks for nothing twice
             ((0)                                 ,(all-declared x))
             ((0)                                 ,(all-declared x '(vector-set! w 0 (vector-ref r 0)) z)))])
    (define found (apply parts-of (cdr c)))
    (unless (equal? found (car c))
      (printf "NG: the parts of ~s:\n~s\n" (cadr c) found) (exit 1))))

;; An array may be declared further in than it is bound, by a with-arrays around
;; the loops that read it.  The declaration goes to where it is bound: to the
;; function's own if it is bound outside of that, right inside the let if not; and a
;; table made of the array stands inside of that.  Where an array
;; has two shapes, or one made of what is bound later, or changes, and where a call
;; may leave the declaration out, one that needs no such array say, the statements under it are derived by themselves.
(define (derived-from . body)
  (match (derive-forms `((define (f x y c u n p s) (with-arrays ((x (p n)) (c (p)) (u (p p))) ,@body))) (lambda (g ps) '(u c)))
    [`((define ,_ (with-arrays ,decls (if ,_ (begin ,ds ...) ,_)))) (cons decls ds)]
    [`((define ,_ (with-arrays ,decls ,ds ...))) (and (pair? (derive-log)) (cons decls ds))]))
(define (dots v) `(range-for (t s) (range-for (j p) (vector-set! c j (+ (vector-ref c j) (array-sum (* (row x j) ,v)))))))
(define (lags v)
  (define (from j) `(slice ,v ,j (- n (- p ,j))))
  `(range-for (j p) (range-for (q p) (array-set! u j q (array-sum (* ,(from 'j) ,(from 'q)))))))
(define (declaring ds . body) `(with-arrays ,ds ,@body))
(for ([loops (list dots lags)])
  (for ([c `((#t ,(declaring '((y (n))) (loops 'y)))
             (#t ,(declaring '((y (n))) (loops 'y)) ,(declaring '((y (n))) (lags 'y)))
             (further-in ,(declaring '((y (n))) (loops 'y)) ,(declaring '((y (s))) (lags 'y)))
             (#f (begin (set! n s) ,(declaring '((y (n))) (loops 'y)))) ; the x of the other n
             (further-in (if (> s 0) ,(declaring '((y (n))) (loops 'y)) 0))
             (further-in (range-for (h s) ,(declaring '((y (n))) (loops 'y))))
             (further-in (let ((k (g n))) ,(declaring '((y (k))) (loops 'y)))))])
    (define d (apply derived-from (cdr c)))
    (define outside? (and d (assq 'y (car d)) #t))
    (unless (match (car c) [#t outside?] ['further-in (and d (not outside?))] [#f (not outside?)])
      (printf "NG: a caller's array declared inside: ~s~n" (cdr c)) (exit 1)))
  (for ([c `((#t (let ((v (vector-copy y))) ,(declaring '((v (n))) (loops 'v))))
             (#t (let ((v (vector-copy y))) (let ((k 1)) ,(declaring '((v (n))) (loops 'v)))))
             (#t (let* ((k 1) (v (vector-copy y)) (z (vector-ref v 0))) ,(declaring '((v (n))) (loops 'v))))
             (further-in (let ((v (vector-copy y))) (let ((k n)) ,(declaring '((v (k))) (loops 'v)))))
             (further-in (let ((v (g y))) (if (> s 0) ,(declaring '((v (n))) (loops 'v)) 0)))
             (#f (let ((h (lambda (v) ,(declaring '((v (n))) (loops 'v))))) (h y))))])
    (define d (derived-from (cadr c)))
    ;; the let of V, the shape of V, and all that is made of it in there
    (define shape-first?
      (let walk ([e d])
        (match e
          [`(let ,(? list? bs) (with-arrays ((v ,_)) ,es ...)) #:when (assq 'v bs) (regexp-match? #rx"make-vector" (format "~s" es))]
          [(? pair?) (or (walk (car e)) (walk (cdr e)))]
          [_ #f])))
    (unless (match (car c) [#t (and d shape-first?)] ['further-in (and d (not shape-first?))] [#f (not d)])
      (printf "NG: an array of its own declared inside: ~s: ~s~n" (cadr c) d) (exit 1))))

;; What multiplies the rows of X in a sum of them is an operand of a contraction if
;; it is an array of the numbers of those rows; one number for all of them, or an
;; element of a matrix that is read by one index, leaves the loop as it is.  So is what
;; else there is in the product, weights say, as one vector; not where the row is in a sum.
(define sweeps
  '(range-for (t iters)
     (range-for (j p)
       (let ((rho (array-sum (* (row x j) r))) (old (vector-ref b j)))
         (let ((new (+ old (* 0.125 rho))))
           (vector-set! b j new)
           (array-dec! r (scale (- new old) (row x j))))))))
(define (contracted? . body)
  (match (derive-forms `((define (f x y w d c g r b n p s iters)
                           (with-arrays ((x (p n)) (y (n)) (w (n)) (d (p)) (c (p)) (g (p p)) (r (n)) (b (p))) ,sweeps ,@body)))
                       (lambda (g ps) ps))
    [`((define ,_ (with-arrays ,_ (if ,_ ,derived ,_))))
     (not (for/and ([s body]) (regexp-match? (regexp-quote (format "~s" s)) (format "~s" derived))))]))
(for ([c '((#t (array-inc! w (scale (vector-ref d k) (row x k)))) (#t (array-dec! w (scale (* 2.0 (vector-ref d k)) (row x k))))
           (#t (array-inc! w (scale (+ s (vector-ref d k)) (row x k))))
           (#f (array-inc! w (scale 1.0 (row x k)))) (#f (array-inc! w (scale s (row x k)))) (#f (array-inc! w (scale (* 2.0 s) (row x k))))
           (#f (array-inc! w (scale (vector-ref g k) (row x k)))) (#f (array-inc! w (scale (vector-ref w k) (row x k))))
           (#t (array-set! c k (array-sum (* y (row x k))))) (#f (array-set! c k (array-sum (* s (row x k)))))
           (#t (array-set! c k (array-sum (* (* w (row x k)) y)))) (#t (array-set! c k (array-sum (* (row x k) (* w (row x 0))))))
           (#t (array-set! c k (array-sum (/ (* (row x k) y) w)))) (#t (array-set! c k (array-sum (* w (row x k) (+ y 1.0)))))
           (#f (array-set! c k (array-sum (* w (- (row x k) y))))) (#f (array-set! c k (array-sum (/ w (row x k))))))])
  (define s `(range-for (k p) ,(cadr c)))
  (unless (eq? (contracted? s) (car c))
    (printf "NG: ~s ~a a contraction\n" s (if (car c) "is not" "is")) (exit 1)))

;; A loop that a rule writes is the array layer's: nothing is derived where the
;; program has something else of that name.
(for ([c `((#t (define (h k) k)) (#f (define (range-for k) k)) (#f (define range-for 3)) (#f (define (h k) (let ((range-for k)) range-for)))
           (#f (define (max a b) a)))])
  (derive-forms `((define (f x r b n p iters) (with-arrays ((x (p n)) (r (n)) (b (p))) ,sweeps)) ,(cadr c)) (lambda (g ps) ps))
  (unless (eq? (pair? (derive-log)) (car c))
    (printf "NG: a sweep is ~a beside ~s\n" (if (car c) "not derived" "derived") (cadr c)) (exit 1)))

(printf "PASS derive-unit\n")
