#lang racket
;;;; Units for the lag-family lowering: the four slice-product sums of
;;;; the normalized Gram element become two-point reads of one
;;;; lag-indexed prefix table, refusals refuse, and the oracle confirms
;;;; the lowered program computes the naive numbers.

(require (file "rewrite-normalize.scm")
         (file "rewrite-lagsum.scm"))

(define fill
  '(range-for (w p)
     (range-for (i nobs)
       (array-set! xd w i
                   (/ (- (vector-ref ps (+ wmax i))
                         (vector-ref ps (- (+ wmax i) (+ w 1))))
                      (* 1.0 (+ w 1)))))))
(define defs (collect-fill-defs (list fill)))
(define norm (inline-normalize '(array-sum (* (row xd j) (row xd k)))
                               defs))
(unless norm (printf "NG: normalization refused\n") (exit 1))

(unless (= 4 (length (lag-terms norm)))
  (printf "NG: expected four lag terms\n") (exit 1))

(define low (lag-lower norm '((ps . n)) '((j . p) (k . p))))
(unless low (printf "NG: lowering refused\n") (exit 1))
(match-define (list decls build rewritten) low)

;; contraction: the only O(n) storage is the one reusable row; the
;; captured tables are compact -- an S-shaped (p p) family and its
;; marginals -- and the lag axis lives only in the build loop
(unless (equal? (cadr (car decls)) '((+ n 1)))
  (printf "NG: row buffer wrong: ~s\n" decls) (exit 1))
(unless (member '(p p) (map cadr (cdr decls)))
  (printf "NG: no S-shaped compact table: ~s\n" decls) (exit 1))
(unless (regexp-match #rx"\\(\\+ \\(\\* 2 p\\) 1\\)" (format "~s" build))
  (printf "NG: lag axis missing from the build\n") (exit 1))
;; no fold survives in the rewritten expression, and no read of the
;; row buffer escapes the build
(when (regexp-match #rx"array-sum" (format "~s" rewritten))
  (printf "NG: a fold survived the lowering\n") (exit 1))
(when (regexp-match (regexp (symbol->string (car (car decls))))
                    (format "~s" rewritten))
  (printf "NG: the row buffer escaped into a read\n") (exit 1))

;; mixed bases are one family per (V, W) pair: the c-initialization
;; shape (slice of ps against a window of y) lowers to a lag table
;; whose guard is the second base's own extent
(define mixed
  '(- (array-sum (* (slice ps wmax (+ wmax nobs)) (slice y 0 (+ 0 nobs))))
      (array-sum (* (slice ps (- wmax (+ k 1)) (+ (- wmax (+ k 1)) nobs))
                    (slice y 0 (+ 0 nobs))))))
(define mlow (lag-lower mixed '((ps . n) (y . nobs)) '((k . p))))
(unless mlow (printf "NG: mixed pair refused\n") (exit 1))
(unless (regexp-match #rx"vector-ref y" (format "~s" (cadr mlow)))
  (printf "NG: mixed build does not read the second base\n") (exit 1))
(unless (regexp-match #rx"nobs" (format "~s" (cadr mlow)))
  (printf "NG: mixed guard ignores the second extent\n") (exit 1))

;; refusals: two different pairs in one expression share no table;
;; unequal window lengths are not one family
(when (lag-lower '(+ (array-sum (* (slice ps 0 4) (slice qs 0 4)))
                     (array-sum (* (slice ps 0 4) (slice zs 0 4))))
                 '((ps . n) (qs . n) (zs . n)) '())
  (printf "NG: two pairs lowered onto one table\n") (exit 1))
(unless (null? (lag-terms '(array-sum (* (slice ps 0 4) (slice ps 1 4)))))
  (printf "NG: unequal windows made a term\n") (exit 1))
;; a sum that only some coordinates ask for, or one by a variable that the
;; element binds, is no entry of a table
(define (product a b) `(array-sum (* (slice ps ,a (+ ,a m)) (slice ps ,b (+ ,b m)))))
(define (terms-in e) (length (lag-terms e)))
(unless (equal? (map terms-in (list (product 'j 'k)
                                    `(+ ,(product 'j 'k) (* 2.0 ,(product 'k 0)))
                                    `(if (> j 0) ,(product '(- j 1) 'k) 0.0)
                                    `(let ((lo (+ j 1))) (+ ,(product 'lo 'k) ,(product 'j 'k)))
                                    `(range-sum (i 2) ,(product 'j 'i))))
                '(1 2 0 1 0))
  (printf "NG: the terms of a test or of a variable of the element's\n") (exit 1))
;; the lags have a first and a last one only where the extents say so: H may
;; be 0 or less, and then 1 is not the first of 1 and H
(define (lowered? a b)
  (and (lag-lower `(+ ,(product 'j a) ,(product 'j b)) '((ps . n)) '((j . p) (k . q))) #t))
(unless (equal? (map lowered? '((+ j 1) (+ j h) (+ j 1) (+ j p) (+ k h)) '((+ j 3) (+ j 1) (+ j p) (+ j q) (+ j h)))
                '(#t #f #t #f #t))
  (printf "NG: lags compared by what is no extent\n") (exit 1))
;; a window of M elements has none where M is not above 0
(for ([counted (list (seteq) (seteq 'm))] [test? '(#t #f)])
  (unless (eq? test? (regexp-match? #rx"if \\(< j \\(\\+ j m\\)\\)" (format "~s" (lag-lower (product 'j 'k) '((ps . n)) '((j . p) (k . q)) counted))))
    (printf "NG: the sum of a window that may be empty\n") (exit 1)))
(define counted (seteq 'n 'p 'j))
(for ([c '((#t 0 3 n (+ n 1) (- (+ j n) j) (- (+ j 1) j) (* n p) (quotient (+ n 1) 2) (max 0 (- n 1)) (- (* 2 n) n) (vector-length m))
           (#f -1 m (- n 1) (- n p) (- 0 n) (* n m) (max m (- n 1)) (min n (- n 1)) (- (+ j m) j) (f n)))]
      #:when #t [e (cdr c)])
  (unless (eq? (never-negative? e counted) (car c))
    (printf "NG: is ~s never negative?\n" e) (exit 1)))

;; ---------------- oracle: naive against lowered ----------------

(define (run-oracle prog)
  (define f (make-temporary-file "lag~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define out (with-output-to-string
                (lambda ()
                  (system* (find-executable-path "racket")
                           "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  out)

(define prog
  `((define (main)
      (let ((wmax 3) (nobs 4) (p 3) (n 8)
            (ps (vector 0.0 1.0 3.0 4.0 8.0 9.0 13.0 15.0))
            (xd (make-vector 12 0.0))
            (g1 (make-vector 9 0.0))
            (g3 (make-vector 9 0.0)))
        (let (,@(for/list ([dcl decls])
                  `(,(car dcl) (make-vector (* ,@(cadr dcl)) 0.0))))
          (with-arrays ((ps (n)) (xd (p nobs)) (g1 (p p)) (g3 (p p))
                        ,@decls)
            ,fill
            (range-for (j p)
              (range-for (k p)
                (array-set! g1 j k
                            (array-sum (* (row xd j) (row xd k))))))
            ,build
            (range-for (j p)
              (range-for (k p)
                (array-set! g3 j k ,rewritten)))
            0))
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g1 t)) (display " "))
        (newline)
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g3 t)) (display " "))
        (newline)))
    (main)))
(define out (run-oracle prog))
(define lines (filter non-empty-string? (string-split out "\n")))
(unless (and (even? (length lines)) (>= (length lines) 2))
  (printf "NG: oracle output malformed: ~s\n" out) (exit 1))
(define (nums l) (map string->number (string-split l)))
(let loop ([ls lines])
  (unless (null? ls)
    (let ([a (nums (car ls))] [b (nums (cadr ls))])
      (unless (and (= 9 (length a)) (andmap number? a) (andmap number? b)
                   (for/and ([x a] [y b])
                     (< (abs (- x y)) (* 1e-9 (max 1.0 (abs x))))))
        (printf "NG: lowering moved a number:\n~a" out) (exit 1)))
    (loop (cddr ls))))

(printf "PASS lagsum-unit\n")
