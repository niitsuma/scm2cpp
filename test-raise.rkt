#lang racket
;;;; Units for loop raising: each rule lifts exactly its inverse
;;;; expansion, the refusals refuse, and a lasso written in plain
;;;; Scheme -- do loops, vector-set!, flat indices -- derives all the
;;;; way to the covariance kernel and prints the naive numbers.

(require (file "rewrite-raise.scm")
         (file "rewrite-driver.scm")
         (only-in (file "rewrite-derive.scm") derive-forms derive-log tidy costs-known)
         (only-in (file "sexp-walk.scm") walk-collect)
         (only-in (file "scm-include.rkt") read-source-forms))

(define dims '((x (p nobs))))
(define exts '((ps . n) (y . nobs) (resid . nobs) (xnorm . p)))

;; R1 + R4: a self-update loop in do form
(define upd
  '((do ((i 0 (+ i 1))) ((= i n))
      (vector-set! r i (- (vector-ref r i) (* d (vector-ref s i)))))))
(unless (equal? (raise-loops upd '() '((r . n) (s . n)))
                '((array-dec! r (scale d s))))
  (printf "NG: update not raised: ~s\n" (raise-loops upd '() '((r . n) (s . n))))
  (exit 1))

;; R4, *= and /=: by a loop-invariant scalar the operand is the scalar
;; itself, by a moving term a vector expression as for += and -=
(let ([mul '((do ((i 0 (+ i 1))) ((= i n))
               (vector-set! r i (* (vector-ref r i) c))))]
      [mul2 '((do ((i 0 (+ i 1))) ((= i n))
                (vector-set! r i (* (vector-ref r i) (vector-ref s i)))))]
      [dv '((do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (/ (vector-ref r i) (* 2.0 (vector-ref s i))))))])
  (unless (equal? (raise-loops mul '() '((r . n)))
                  '((array-mul! r c)))
    (printf "NG: scalar *= not raised: ~s\n" (raise-loops mul '() '((r . n))))
    (exit 1))
  (unless (equal? (raise-loops mul2 '() '((r . n) (s . n)))
                  '((array-mul! r s)))
    (printf "NG: vector *= not raised: ~s\n" (raise-loops mul2 '() '((r . n) (s . n))))
    (exit 1))
  (unless (equal? (raise-loops dv '() '((r . n) (s . n)))
                  '((array-div! r (scale 2.0 s))))
    (printf "NG: /= not raised: ~s\n" (raise-loops dv '() '((r . n) (s . n))))
    (exit 1)))

;; .. but where the number does something besides giving a value it does that once for each element
;;[ja] 値を返すほかに何かする式は、要素ごとにそれをする。ループの外へは出さない。
(for ([loop '((vector-set! r i (* (vector-ref r i) (next! s)))
              (vector-set! r i (- (vector-ref r i) (* (next! s) (vector-ref v i))))
              (vector-set! r i (+ (vector-ref r i) (* (begin (display c) c) (vector-ref v i))))
              (set! total (+ total (* (next! s) (vector-ref v i)))))])
  (define new (raise-loops `((do ((i 0 (+ i 1))) ((= i n)) ,loop)) '() '((r . n) (v . n))))
  (unless (equal? new `((range-for (i n) ,loop)))
    (printf "NG: what has an effect is raised: ~s\n" new) (exit 1)))

;; R4 by a number that is the same for all elements: of a vector, a row, a column.  Not by one that an element
;; is that changes, nor in a loop over some of them alone; a matrix is no vector by one index
;;[ja] 全要素に同じ数を足す・引く更新。途中で変わる要素の値、一部の要素だけのループ、1 つの添字で回る行列は対象にしない。
(for ([c '(((range-for (i nobs) (vector-set! y i (- (vector-ref y i) d)))             ((array-dec! y d)))
           ((range-for (i nobs) (vector-set! y i (+ (* 0.5 d) (vector-ref y i))))     ((array-inc! y (* 0.5 d))))
           ((range-for (i nobs) (array-set! x j i (- (array-ref x j i) d)))           ((row-dec! x j d)))
           ((range-for (j p) (array-set! x j i (+ (array-ref x j i) d)))              ((col-inc! x i d)))
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (next! s))))     #f)
           ;; .. by one number in a product, where a row may be multiplied, too, and all of a matrix by one index
           ((range-for (i nobs) (array-set! x j i (* d (array-ref x j i))))           ((row-mul! x j d)))
           ((range-for (j p) (array-set! x j i (/ (array-ref x j i) d)))              ((col-div! x i d)))
           ((range-for (i (* nobs p)) (vector-set! x i (* (vector-ref x i) d)))       ((array-mul! x d)))
           ((range-for (i (* p nobs)) (vector-set! x i (+ 1.0 (vector-ref x i))))     ((array-inc! x 1.0)))
           ((range-for (i p) (vector-set! x i (* (vector-ref x i) d)))                #f)
           ;; .. and what is no update by one operation gives the array a value in which it stands itself
           ((range-for (i nobs) (vector-set! y i (- d (vector-ref y i))))             ((array-set! y (- d y))))
           ((range-for (i nobs) (vector-set! y i (- (* c (vector-ref y i)) (* d (array-ref x j i))))) ((array-set! y (- (scale c y) (scale d (row x j))))))
           ((range-for (i nobs) (array-set! x j i (- (* c (array-ref x j i)) (vector-ref y i)))) ((row-set! x j (- (scale c (row x j)) y))))
           ((range-for (i nobs) (vector-set! y i (- (* c (vector-ref y i)) (vector-ref y 0)))) #f)
           ((range-for (i nobs) (vector-set! y i (- (* (next! s) (vector-ref y i)) (array-ref x j i)))) #f)
           ((range-for (i m) (vector-set! y i (- d (vector-ref y i))))                #f)
           ((range-for (i m) (vector-set! y i (- (vector-ref y i) d)))                #f)
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (vector-ref y 0)))) #f)
           ;; a number that takes a loop, or more than arithmetic with an element, is computed before the loop that the
           ;; form stands for; that may have no round, and the elements are not there then
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* 0.5 (array-sum (col x 0)))))) #f)
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* (array-sum (col x 0)) (array-ref x j i))))) #f)
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* (sqrt (vector-ref w 0)) (array-ref x j i))))) #f)
           ((range-for (i nobs) (set! q (+ q (* (sqrt (vector-ref w 0)) (array-ref x j i))))) #f)
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* (/ (vector-ref w 0) d) (array-ref x j i))))) ((array-dec! y (scale (/ (vector-ref w 0) d) (row x j)))))
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* (sqrt d) (array-ref x j i))))) ((array-dec! y (scale (sqrt d) (row x j)))))
           ;; R7: the first elements of a matrix, as many as a row has, are that
           ((range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* d (vector-ref x i))))) ((array-dec! y (scale d (row x 0)))))
           ;; R11: a row whose number is computed gets a name for that; not if what it is made of changes on the way
           ((range-for (k p) (let ((c (array-sum (* (row x (- (- p 1) k)) y)))) (array-dec! y (scale c (row x (- (- p 1) k))))))
            ((range-for (k p) (let ((J (- (- p 1) k))) (let ((c (array-sum (* (row x J) y)))) (array-dec! y (scale c (row x J))))))))
           ((range-for (k p) (begin (set! q (+ q 1)) (array-dec! y (scale d (row x (- q k)))))) #f)
           ((range-for (k p) (array-dec! y (scale d (row x (vector-ref s k)))))       #f)
           ;; .. be it one of several vectors
           ((range-for (k p) (array-dec! y (* (row x (- m k)) w d)))                  ((range-for (k p) (let ((J (- m k))) (array-dec! y (* (row x J) w d))))))
           ;; R12: a name for an element is that in the form for a loop, as a number; it stays where something else
           ;; asks for it, and as the number of a row
           ((let ((m (vector-ref s j))) (range-for (i nobs) (vector-set! y i (- (vector-ref y i) (* d (- (array-ref x j i) m))))))
            ((array-dec! y (scale d (- (row x j) (vector-ref s j))))))
           ((let ((m (vector-ref s j)) (d (/ 1.0 (vector-ref y 0)))) (display d) (array-dec! r (scale (* m d) (row x j))))
            ((let ((d (/ 1.0 (vector-ref y 0)))) (display d) (array-dec! r (scale (* (vector-ref s j) (/ 1.0 (vector-ref y 0))) (row x j))))))
           ((let ((k (vector-ref s j))) (array-dec! r (scale 2.0 (row x k))) (array-dec! r k))
            ((let ((k (vector-ref s j))) (array-dec! r (scale 2.0 (row x k))) (array-dec! r (vector-ref s j)))))
           ;; .. not where it may be another element by then, or is computed from something else
           ((let ((old (vector-ref s j))) (vector-set! s j 0.0) (array-dec! r (scale old (row x j)))) #f)
           ((let ((old (vector-ref s j))) (set! j 0) (array-dec! r (scale old (row x j))))            #f)
           ((let ((old (vector-ref s j))) (set! old 0.0) (array-dec! r (scale old (row x j))))        #f)
           ((let ((old (vector-ref s j))) (range-for (j p) (array-dec! r (scale old (row x j)))))     #f)
           ((let ((d (- (vector-ref s j) c))) (array-dec! r (scale d (row x j))))                     #f))])
  (define new (raise-loops (list (car c)) dims exts))
  (define J (match new [`((range-for ,_ (let ((,j ,_)) . ,_))) j] [_ 'J]))
  (unless (equal? new (let walk ([e (cadr c)]) (cond [(eq? e 'J) J] [(pair? e) (cons (walk (car e)) (walk (cdr e)))] [else e])))
    (printf "NG: ~s is raised to ~s\n" (car c) new) (exit 1)))

;; .. and a matrix that is changed by one index stays as it is, unless all its elements change by one number
(for ([loop '((range-for (i nobs) (vector-set! x i (- (vector-ref x i) (vector-ref y i)))) (range-for (i (* p nobs)) (vector-set! x i (* (vector-ref y i) (vector-ref x i))))
              (range-for (i (* p nobs)) (vector-set! x i (- 1.0 (vector-ref x i)))))])
  (when (raise-loops (list loop) dims exts) (printf "NG: ~s is raised: ~s\n" loop (raise-loops (list loop) dims exts)) (exit 1)))

;; R3 + R2: accumulation over a flat row
(define acc
  '((do ((i 0 (+ i 1))) ((= i n))
      (set! rho (+ rho (* (vector-ref x (+ (* j n) i))
                          (vector-ref w i)))))))
(unless (equal? (raise-loops acc '((x (p n))) '((w . n)))
                '((set! rho (+ rho (array-sum (* (row x j) w))))))
  (printf "NG: accumulation not raised: ~s\n"
          (raise-loops acc '((x (p n))) '((w . n))))
  (exit 1))

;; refusals: a stride the algebra has no word for; a self-referencing
;; term; an accumulator whose seed is not the fold's zero
;; the do still becomes range-for, but no vector operation may appear
(let ([r (raise-loops
          '((do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i)
                                  (vector-ref s (* 2 i))))))
          '() '((r . n) (s . n)))])
  (when (and r (regexp-match #rx"array-dec!" (format "~s" r)))
    (printf "NG: strided read raised\n") (exit 1)))
(let ([r (raise-loops
          '((do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i)
                                  (vector-ref r (+ i 1))))))
          '() '((r . n)))])
  (when (and r (regexp-match #rx"array-dec!" (format "~s" r)))
    (printf "NG: self-referencing update raised\n") (exit 1)))
(unless (equal? (raise-loops
                 '((let ((acc 1.0))
                     (set! acc (+ acc (array-sum v)))
                     (display acc)))
                 '() '())
                #f)
  (printf "NG: a nonzero seed folded into its binding\n") (exit 1))

;; ---- the whole road: plain Scheme to the covariance kernel ----

(define raw
  '((do ((w 0 (+ w 1))) ((= w p))
      (do ((i 0 (+ i 1))) ((= i nobs))
        (vector-set! x (+ (* w nobs) i)
                     (/ (- (vector-ref ps (+ wmax i))
                           (vector-ref ps (- (+ wmax i) (+ w 1))))
                        (* 1.0 (+ w 1))))))
    (do ((jj 0 (+ jj 1))) ((= jj p))
      (let ((acc 0.0))
        (do ((i 0 (+ i 1))) ((= i nobs))
          (set! acc (+ acc (* (vector-ref x (+ (* jj nobs) i))
                              (vector-ref x (+ (* jj nobs) i))))))
        (vector-set! xnorm jj acc)))
    (do ((i 0 (+ i 1))) ((= i nobs))
      (vector-set! resid i (vector-ref y i)))
    (do ((sweep 0 (+ sweep 1))) ((= sweep iters))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0)
              (old (vector-ref beta j)))
          (do ((i 0 (+ i 1))) ((= i nobs))
            (set! rho (+ rho (* (vector-ref x (+ (* j nobs) i))
                                (vector-ref resid i)))))
          (set! rho (+ rho (* old (vector-ref xnorm j))))
          (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 nobs)))
                         (vector-ref xnorm j))))
            (vector-set! beta j bnew)
            (do ((i 0 (+ i 1))) ((= i nobs))
              (vector-set! resid i
                           (- (vector-ref resid i)
                              (* (- bnew old)
                                 (vector-ref x (+ (* j nobs) i))))))))))))

(define-values (derived log)
  (derive-fixpoint/log raw 'resid 'beta #:restore? 'auto
                       #:extents exts #:dims dims))
(unless (equal? log
                '(raise differencing merge lower lower precompute merge dead-fill (< 0 nobs) (< 0 p) (pays (< p nobs))))
  (printf "NG: raw firing log ~s\n" log) (exit 1))
(define ds (format "~s" derived))
(when (regexp-match #rx"row x |array-set! x |vector-ref xnorm" ds)
  (printf "NG: raw chain left the design matrix or the norms\n") (exit 1))
;; the sums of steps times y, one for each lag; what is in a box is for a sum that has lost its digits
(unless (= 1 (length (walk-collect (lambda (e) (and (pair? e) (eq? (car e) 'array-sum))) derived)))
  (printf "NG: a fold survived the raw chain\n") (exit 1))

;; and the numbers: the raw program against its derivation
(define (run-oracle prog)
  (define f (make-temporary-file "rse~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define o (with-output-to-string
              (lambda ()
                (system* (find-executable-path "racket")
                         "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  o)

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
          ,@body
          0)
        (do ((t 0 (+ t 1))) ((= t 3))
          (display (vector-ref beta t)) (display " "))
        (newline)))
    (main)))
(define (nums s) (map string->number (string-split s)))
(define (close? a b)
  (and (= (length a) (length b)) (andmap number? a) (andmap number? b)
       (for/and ([u a] [v b])
         (< (abs (- u v)) (* 1e-9 (max 1.0 (abs u)))))))
(let ([a (filter non-empty-string?
                 (string-split (run-oracle (program raw)) "\n"))]
      [b (filter non-empty-string?
                 (string-split (run-oracle (program (costs-known (tidy derived)))) "\n"))])
  (unless (and (pair? a) (= (length a) (length b))
               (for/and ([u a] [v b]) (close? (nums u) (nums v))))
    (printf "NG: raw derivation moved a number\n~s\n~s\n" a b) (exit 1)))

;; The translator pass on the checked-in kernel: --derive reads the
;; shapes off the with-arrays in lasso-kernel.scm, finds resid and beta
;; itself, and must produce the covariance form with the hand-written
;; guard and early stop intact, the coefficient store kept, and the
;; residual restored because the caller reads it.
(define kernel (read-source-forms "examples/kernel-only/lasso-kernel.scm"))
(define derived-kernel (derive-forms kernel (lambda (g ps) ps)))
(define (has? pat forms)
  (pair? (walk-collect (lambda (e) (equal? e pat)) forms)))
(let ([log (assq 'lasso (derive-log))])
  (unless (and log (memq 'differencing (cdr log)))
    (printf "NG: --derive on lasso-kernel.scm logged ~s\n" log) (exit 1)))
(for ([pat '((make-vector (* p p) 0.0)
             (not (= bnew old))
             (set! maxmove (- bnew old))
             (if (<= maxmove tol) (set! stop 1) 0)
             (or (= sweep iters) (= stop 1))
             (array-set! betas l j (vector-ref beta j))
             (< p n))])
  (unless (has? pat derived-kernel)
    (printf "NG: --derive on lasso-kernel.scm lost ~s\n" pat) (exit 1)))
;; The products the derivation writes are contractions: the Gram over
;; (x x), the memo over (x resid), the restore an array-dec! of the
;; scratch by a contraction that reads x.  The operand that is an
;; expression (the coefficient difference) is not a name.
(define (operand-name o) (and (pair? o) (symbol? (car o)) (car o)))
(define (contract-over? e names)
  (match e
    [`(contract ,_ ,_ ,oa ,ob)
     (equal? (sort (filter values (list (operand-name oa) (operand-name ob))) symbol<?)
             (sort names symbol<?))]
    [_ #f]))
(define (has-contract? forms names)
  (pair? (walk-collect (lambda (e) (contract-over? e names)) forms)))
(define (restored-by-contract? forms r)
  (pair? (walk-collect
          (lambda (e) (match e
                        [`(array-dec! ,(== r) (contract ,_ ,_ ,oa ,ob))
                         (or (eq? (operand-name oa) 'x) (eq? (operand-name ob) 'x))]
                        [_ #f]))
          forms)))
(unless (restored-by-contract? derived-kernel 'resid)
  (printf "NG: --derive on lasso-kernel.scm does not restore resid\n") (exit 1))
;; the hoisted Gram build and the memo's build are contractions
(unless (and (has-contract? derived-kernel '(x x)) (has-contract? derived-kernel '(x resid)))
  (printf "NG: --derive on lasso-kernel.scm did not fold the Gram or the memo\n") (exit 1))

;; The same kernel over a design stored n rows of p (probe/derive-lasso-col.scm):
;; the sweep walks columns, (col x j), and the derivation is the same
;; with the transposes on the other side -- Gram X^T X, memo X^T r,
;; restore r -= X d -- under the guard read off the (n p) declaration.
(define derived-col
  (derive-forms (read-source-forms "probe/derive-lasso-col.scm") (lambda (g ps) ps)))
(let ([log (assq 'lasso-col (derive-log))])
  (unless (and log (memq 'differencing (cdr log)) (memq 'matmul (cdr log)) (memq 'guard (cdr log)))
    (printf "NG: --derive on the column layout logged ~s\n" log) (exit 1)))
(unless (and (has? '(< p n) derived-col)
             (has-contract? derived-col '(x x)) (has-contract? derived-col '(x resid)))
  (printf "NG: --derive on the column layout did not produce the guard, the Gram or the memo\n") (exit 1))
(unless (restored-by-contract? derived-col 'resid)
  (printf "NG: --derive on the column layout does not restore resid by X d\n") (exit 1))

;; The multi-task kernel with every matrix stored n rows
;; (probe/derive-mt-col.scm): the residual is updated a column at a
;; time, (col-dec! resid t ..), and restored by R -= X (W - W0), one
;; whole-matrix product with a matrix expression.
(define derived-mt-col
  (derive-forms (read-source-forms "probe/derive-mt-col.scm") (lambda (g ps) ps)))
(let ([log (assq 'mt-col (derive-log))])
  (unless (and log (memq 'differencing (cdr log)) (memq 'matmul (cdr log)) (memq 'guard (cdr log)))
    (printf "NG: --derive on the column-stored multi-task kernel logged ~s\n" log) (exit 1)))
(unless (and (has-contract? derived-mt-col '(x x)) (restored-by-contract? derived-mt-col 'resid))
  (printf "NG: the column-stored multi-task kernel lost its Gram or its restore\n") (exit 1))

;; The multi-task kernel at rank 3 (probe/derive-mt3.scm): the memo is
;; nb x nt x p, the snapshot p x nb x nt, and the memo build and the
;; restore are products under a nested with-arrays whose declarations
;; flatten the rank-3 names to matrices -- resid as n x (nb nt), the
;; memo as (nb nt) x p, w and the snapshot as p x (nb nt).
(define derived-mt3
  (derive-forms (read-source-forms "probe/derive-mt3.scm") (lambda (g ps) ps)))
(let ([log (assq 'mt3 (derive-log))])
  (unless (and log (memq 'differencing (cdr log)) (memq 'matmul (cdr log)) (memq 'guard (cdr log)))
    (printf "NG: --derive on the rank-3 kernel logged ~s\n" log) (exit 1)))
;; the memo over (x resid) names resid on three axes, the summed one
;; in front: (resid k b t)
(unless (and (has-contract? derived-mt3 '(x x))
             (pair? (walk-collect
                     (lambda (e) (match e
                                   [`(contract (,k) ,_ ,oa ,ob)
                                    (or (match oa [`(resid ,(== k) ,_ ,_) #t] [_ #f])
                                        (match ob [`(resid ,(== k) ,_ ,_) #t] [_ #f]))]
                                   [_ #f]))
                     derived-mt3))
             (restored-by-contract? derived-mt3 'resid))
  (printf "NG: the rank-3 kernel's products are not contractions over the fibers\n") (exit 1))

;; The linear SVM (examples/kernel-only/svm-kernel.scm): the primal
;; vector w is the scratch, updated by a scaled row of X and read in
;; dot products with rows of X, so the derivation hoists the kernel
;; matrix X X' (the Gram of the rows), memoises x_i . w, merges the
;; norms x_i . x_i into its diagonal, from where they are copied if the
;; caller reads them, and guards the result by
;; (< n p) -- the kernel form pays when there are fewer observations
;; than features, the other way round from the lasso.
(define (norms-from-diagonal live)
  (walk-collect (lambda (e) (match e [`(range-for (,i n) (,(or 'vector-set! 'array-set!) xnorm ,i (array-ref ,_ ,i ,i))) #t] [_ #f]))
                (derive-forms (read-source-forms "examples/kernel-only/svm-kernel.scm") live)))
(unless (equal? (map length (list (norms-from-diagonal (lambda (g ps) ps)) (norms-from-diagonal (lambda (g ps) (remq 'xnorm ps))))) '(1 0))
  (printf "NG: the SVM's norms, an output, do not come from the kernel matrix\n") (exit 1))
(define derived-svm
  (derive-forms (read-source-forms "examples/kernel-only/svm-kernel.scm") (lambda (g ps) (remq 'xnorm ps))))
(let ([log (assq 'svm (derive-log))])
  (unless (and log (memq 'differencing (cdr log)) (memq 'merge (cdr log)) (memq 'guard (cdr log)))
    (printf "NG: --derive on svm-kernel.scm logged ~s\n" log) (exit 1)))
(unless (and (has? '(< n p) derived-svm)
             (has-contract? derived-svm '(x x))
             (has-contract? derived-svm '(x w))
             (pair? (walk-collect
                     (lambda (e) (match e [`(array-inc! w (contract ,_ ,_ ,_ ,_)) #t] [_ #f]))
                     derived-svm)))
  (printf "NG: the SVM's kernel form lacks its guard, kernel matrix, memo or restore\n") (exit 1))

;; NMF's half step (examples/kernel-only/nmf-cd.scm): the scratch R is a
;; local matrix, formed by whole-array assignments and decremented by a
;; scaled column of HT; the derivation memoises R HT over HT'HT, and the
;; fill distributes through the memo -- c = X HT - W G -- so no
;; contraction of the derived branch reads R, and R is allocated in the
;; original branch only.
(define derived-nmf
  (derive-forms (read-source-forms "examples/kernel-only/nmf-cd.scm") (lambda (g ps) ps)))
(let ([log (assq 'nmf-half (derive-log))])
  (unless (and log (memq 'differencing (cdr log)) (memq 'distribute (cdr log)) (memq 'guard (cdr log)))
    (printf "NG: --derive on nmf-cd.scm logged ~s\n" log) (exit 1)))
(unless (and (has? '(< k p) derived-nmf)
             (has-contract? derived-nmf '(x ht))
             (has-contract? derived-nmf '(ht ht))
             (not (has-contract? derived-nmf '(r ht))))
  (printf "NG: nmf's memo is not X HT - W G over the Gram\n") (exit 1))

;; The elastic net's sweep sits under (let ((stop 0)) ..): differencing
;; enters the let, and the tables stand in front of the sweep loop.
(define derived-enet
  (derive-forms (read-source-forms "examples/kernel-only/enet-kernel.scm")
                (lambda (g ps) ps)))
(unless (memq 'differencing (cdr (or (assq 'enet (derive-log)) '(enet))))
  (printf "NG: --derive on enet-kernel.scm logged ~s\n" (derive-log)) (exit 1))
(unless (pair? (walk-collect
                (lambda (e) (match e
                              [`(let ((stop 0)) (let ,_ ,_ ...)) #t]
                              [_ #f]))
                derived-enet))
  (printf "NG: enet's tables are not in front of its sweep loop\n") (exit 1))
;; The multi-task kernel: a matrix scratch updated a row at a time,
;; restored from the update coefficients summed per (direction, task),
;; as the one product resid -= D^T x.
(define derived-mt
  (derive-forms (read-source-forms "examples/kernel-only/mt-kernel.scm")
                (lambda (g ps) ps)))
(unless (memq 'differencing (cdr (or (assq 'mt (derive-log)) '(mt))))
  (printf "NG: --derive on mt-kernel.scm logged ~s\n" (derive-log)) (exit 1))
(unless (and (has? '(make-vector (* p ntask) 0.0) derived-mt)
             (restored-by-contract? derived-mt 'resid))
  (printf "NG: --derive on mt-kernel.scm does not restore the residual matrix\n")
  (exit 1))

;; Work on loop-invariant data (rewrite-invariant.scm).  SUBSETS gathers
;; columns of X and Z every round and forms their products; --derive
;; forms X'X, X'Z and X'y once, outside the loop, so no fill of xk or zk
;; is left -- where the caller does not read them.  CUBE gathers two axes of
;; a rank-3 array (table X3'y), ROWS
;; gathers rows (table X X').  MEMO-ROUNDS memoises two pure calls, one
;; keyed by the index set its gather read -- the fill moved into a
;; helper the memo calls -- and leaves the writing BUMP alone.  DRIFT
;; writes X in its loop and is left as written.
(define (gather-fills forms)
  (walk-collect (lambda (e) (match e [`(vector-set! ,(or 'xk 'zk) ,_ ...) #t] [_ #f])) forms))
(define (fn-of name forms)
  (for/or ([f forms])
    (match f [`(define (,(== name) ,_ ...) ,_ ...) f] [_ #f])))
(unless (= 2 (length (gather-fills
                      (fn-of 'subsets (derive-forms (read-source-forms "probe/derive-invariant.scm") (lambda (g ps) ps))))))
  (printf "NG: --derive took away the fill of an output\n") (exit 1))
(define derived-inv
  (derive-forms (read-source-forms "probe/derive-invariant.scm") (lambda (g ps) (remq* '(xk zk xk3 xr) ps))))
(unless (equal? (derive-log)
                '((subsets invariant) (cube invariant) (rows invariant) (memo-rounds memo) (memo-columns memo)))
  (printf "NG: --derive on derive-invariant.scm logged ~s\n" (derive-log)) (exit 1))
(define (inv-fn name) (fn-of name derived-inv))
(unless (and (null? (gather-fills (inv-fn 'subsets)))
             (has-contract? (inv-fn 'subsets) '(x x))
             (has-contract? (inv-fn 'subsets) '(x z))
             (has-contract? (inv-fn 'subsets) '(x y))
             (has-contract? (inv-fn 'cube) '(x3 y))
             (has-contract? (inv-fn 'rows) '(x x)))
  (printf "NG: --derive left a gather fill or did not form X'X, X'Z, X'y, X3'y, X X'\n") (exit 1))
(unless (and (has? '(memo-range idx k) (inv-fn 'memo-rounds))
             (inv-fn 'colnorms-miss0)
             (inv-fn 'colnorms-miss1)
             (null? (walk-collect (lambda (e) (match e [`(vector-set! xk ,_ ...) #t] [_ #f]))
                                  (inv-fn 'memo-rounds)))
             (null? (walk-collect (lambda (e) (match e [`(memo-call ,_ (bump ,_ ...) ,_ ...) #t] [_ #f]))
                                  (inv-fn 'memo-rounds))))
  (printf "NG: memo-rounds is not memoised by its index set with the fill moved\n") (exit 1))

;; R8: a for/sum over a window is the array-sum of the slice it
;; covers -- counter plus an offset, offset minus the counter, and an
;; in-vector range -- and anything else stays a for/sum
(define (r8 e) (raise-loops (list e) '() '((ps . n))))
(unless (equal? (r8 '(for/sum ((a (in-range 2 w))) (vector-ref ps (+ c a))))
                '((array-sum (slice ps (+ 2 c) (+ w c)))))
  (printf "NG: R8 up: ~s\n" (r8 '(for/sum ((a (in-range 2 w))) (vector-ref ps (+ c a))))) (exit 1))
(unless (equal? (r8 '(for/sum ((a (in-range w))) (vector-ref ps (- c a))))
                '((array-sum (slice ps (+ (- c w) 1) (+ c 1)))))
  (printf "NG: R8 down: ~s\n" (r8 '(for/sum ((a (in-range w))) (vector-ref ps (- c a))))) (exit 1))
(unless (equal? (r8 '(for/sum ((x (in-vector ps l h))) x))
                '((array-sum (slice ps l h))))
  (printf "NG: R8 in-vector\n") (exit 1))
(when (r8 '(for/sum ((a (in-range w))) (vector-ref ps (* 2 a))))
  (printf "NG: R8 raised a stride-2 read\n") (exit 1))

;; R2, the product and the rest of a flat index in any order, at any rank; not a product alone, which
;; may be anything.  R8, a sum from 0 of any element.  R9.  R10, a loop of several assignments,
;; where every one of them is raised and none asks for what another changes
(define (raised e) (match (raise-loops (list e) '((x (p n)) (t (a b c))) '((r . n) (s . n) (q . p))) [(list new) new] [#f e]))
(define (loop . ss) `(do ((i 0 (+ i 1))) ((= i n)) ,@ss))
(for ([t `(((vector-ref x (+ i (* n j))) (array-ref x j i))
           ((vector-set! x (- (+ i (* j n)) 1) 0.0) (array-set! x j (- i 1) 0.0))
           ((vector-ref t (+ k (* c (+ j (* i b))))) (array-ref t i j k))
           ((vector-ref x (* j n)) (vector-ref x (* j n)))
           ((vector-ref x (- i 1)) (vector-ref x (- i 1)))
           ((range-sum (i n) (* (vector-ref r i) (vector-ref s i))) (array-sum (* r s)))
           ((let ((v (read))) v) (read))
           (,(loop '(set! u (+ u (vector-ref r i))) '(set! v (- v (* (vector-ref r i) (vector-ref s i)))) '(vector-set! s i (+ (vector-ref s i) (* 2.0 (vector-ref r i)))))
            (begin (set! u (+ u (array-sum r))) (set! v (- v (array-sum (* r s)))) (array-inc! s (scale 2.0 r))))
           (,(loop '(set! u (+ u (vector-ref r i))) '(vector-set! r i (* (vector-ref r i) u)))
            (range-for (i n) (set! u (+ u (vector-ref r i))) (vector-set! r i (* (vector-ref r i) u))))
           (,(loop '(set! u (+ u (vector-ref r i))) '(vector-set! q i (read)))
            (range-for (i n) (set! u (+ u (vector-ref r i))) (vector-set! q i (read)))))])
  (unless (equal? (raised (car t)) (cadr t))
    (printf "NG: ~s is raised to ~s\n" (car t) (raised (car t))) (exit 1)))

(printf "PASS raise-unit\n")
