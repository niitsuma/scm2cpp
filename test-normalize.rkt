#lang racket
;;;; Units for the normalization pass: fill-loop definitions are found,
;;;; row reads inline to slice views, distribution exposes the four
;;;; lag sums of the Gram element, refusals refuse, and the oracle
;;;; confirms the normalized fold computes the naive numbers.

(require (file "rewrite-normalize.scm")
         (only-in (file "sexp-walk.scm") walk-collect))

;; the moving-average fill, in the fold layer's own words
(define fill
  '(range-for (w p)
     (range-for (i nobs)
       (array-set! xd w i
                   (/ (- (vector-ref ps (+ wmax i))
                         (vector-ref ps (- (+ wmax i) (+ w 1))))
                      (* 1.0 (+ w 1)))))))
(define defs (collect-fill-defs (list fill)))
(unless (and (= 1 (length defs)) (eq? 'xd (caar defs)))
  (printf "NG: fill definition not collected: ~s\n" defs) (exit 1))

;; a rank-1 fill and a rejected impure fill
(define more
  (collect-fill-defs
   '((range-for (t n) (vector-set! q t (* (vector-ref ps t) 2.0)))
     (range-for (t n) (vector-set! r t (begin (set! z 1) 0.0))))))
(unless (equal? (map car more) '(q))
  (printf "NG: rank-1/impure fills misjudged: ~s\n" (map car more))
  (exit 1))

;; A fill says what the array is where every reader runs after it, nothing
;; else writes the array, and what its elements are made of stays the same.
(define u-fill '(range-for (i n) (vector-set! u i (* q (vector-ref y i)))))
(define u-read '(range-for (i n) (vector-set! w i (vector-ref u i))))
(define (defined . stmts) (map car (collect-fill-defs stmts)))
(for ([c `(((u w) ,u-fill ,u-read)
           ((u w) ,u-fill (range-for (t 2) (begin (display t) (newline))) ,u-read)
           ((u w) (let ((s 0.0)) ,u-fill (set! s (vector-ref u 0)) (display s)) ,u-read)
           (()    ,u-read ,u-fill)                                         ; read before, and w is made of the old u
           ((w)   ,u-fill (vector-set! u 0 1.0) ,u-read)                   ; one element is another
           ((w)   ,u-fill (vector-set! y 0 1.0) ,u-read)                   ; y is
           (()    ,u-fill (array-inc! y w) (set! s (array-sum u)))
           ((w)   ,u-fill (set! q 2.0) ,u-read)
           ((w)   ,u-fill (let ((q 2.0)) (set! s (* q (vector-ref u 0)))) (range-for (i n) (vector-set! w i 1.0))) ; q means another there
           ((w)   (range-for (t 2) ,u-fill) ,u-read)                       ; in a loop that may not run
           ((w)   (if (> q 0.0) ,u-fill 0) ,u-read)
           ((w)   (range-for (i n) (vector-set! u i (+ 1.0 (vector-ref u i)))) ,u-read))])
  (unless (equal? (remq* '(s) (sort (remove-duplicates (append (apply defined (cdr c)) '())) symbol<?)) (car c))
    (printf "NG: ~s defines ~s\n" (cdr c) (apply defined (cdr c))) (exit 1)))
;; the elements of a loop are a whole row or column only if it goes over all
;; of the axis that is declared
(for ([c '(((array-ref x j i) n (row x j)) ((array-ref x i j) p (col x j))
           ((array-ref x j i) m #f) ((array-ref x i j) n #f) ((array-ref x i i) n #f)
           ((vector-ref y (+ i 2)) m (slice y 2 (+ 2 m))) ((* 2.0 (vector-ref y (- i j))) n (scale 2.0 (slice y (- 0 j) (+ (- 0 j) n)))))])
  (define v (elem->vexpr (car c) 'i (cadr c) '((x (p n)))))
  (unless (equal? v (caddr c))
    (printf "NG: ~s over ~s is ~s\n" (car c) (cadr c) v) (exit 1)))

;; .. and the sums of windows that go along with it a vector of such sums, for who knows that form
(for ([c '(((array-sum (slice y (+ i 1) (+ i (+ 1 w)))) (windows y 1 (+ 1 w) n))
           ((/ (array-sum (slice y (- (+ i p) w) (+ i p))) (* 1.0 w)) (scale (/ 1.0 (* 1.0 w)) (windows y (- p w) p n)))
           ((- (vector-ref y i) (array-sum (slice y i (+ 2 i)))) (- (slice y 0 (+ 0 n)) (windows y 0 2 n)))
           ((array-sum (slice y 0 (+ i 1))) #f)			; a window that grows with the element
           ((array-sum (* (slice y i (+ i w)) (slice z i (+ i w)))) #f))])
  (define v (elem->vexpr (car c) 'i 'n '() #:windows? #t))
  (unless (and (equal? v (cadr c)) (not (elem->vexpr (car c) 'i 'n '())))
    (printf "NG: ~s is ~s\n" (car c) v) (exit 1)))

;; the Gram element: four lag sums over slices of ps, nothing else
(define norm (inline-normalize '(array-sum (* (row xd j) (row xd k))) defs))
(unless norm (printf "NG: gram element refused\n") (exit 1))
(define sums
  (walk-collect (lambda (x) (and (pair? x) (eq? (car x) 'array-sum))) norm))
(unless (and (= 4 (length sums))
             (for/and ([s sums])
               (match s
                 [`(array-sum (* (slice ps ,_ ,_) (slice ps ,_ ,_))) #t]
                 [_ #f])))
  (printf "NG: expected four slice-product sums: ~s\n" sums) (exit 1))

;; ranks beyond two are the same discipline: a rank-three fill is
;; collected and its scalar reads substitute
(define d3 (collect-fill-defs
            '((range-for (u U)
                (range-for (v V)
                  (range-for (w W)
                    (array-set! t3 u v w
                                (* (vector-ref q u)
                                   (* (vector-ref q v) (vector-ref q w))))))))))
(unless (and (= 1 (length d3)) (equal? (cadr (car d3)) '(u v w)))
  (printf "NG: rank-3 fill not collected: ~s\n" d3) (exit 1))
(unless (equal? (inline-normalize '(+ 0.0 (array-ref t3 a b c)) d3)
                '(+ 0.0 (* (vector-ref q a)
                           (* (vector-ref q b) (vector-ref q c)))))
  (printf "NG: rank-3 scalar inline wrong\n") (exit 1))

;; a bare defined array inside a fold body is a whole-vector operand:
;; resid filled from y becomes a slice of y, and distribution then
;; exposes mixed-base slice products -- those of the products with a target
(define bdefs
  (append defs
          (collect-fill-defs
           '((range-for (i nobs)
               (vector-set! resid i (vector-ref y i)))))))
(define bnorm
  (inline-normalize '(array-sum (* (row xd j) resid)) bdefs))
(unless bnorm (printf "NG: bare inline refused\n") (exit 1))
(define bsums
  (walk-collect (lambda (x) (and (pair? x) (eq? (car x) 'array-sum))) bnorm))
(unless (and (= 2 (length bsums))
             (for/and ([s bsums])
               (match s
                 [`(array-sum (* (slice ps ,_ ,_) (slice y ,_ ,_))) #t]
                 [_ #f])))
  (printf "NG: expected two mixed slice products: ~s\n" bsums) (exit 1))

;; refusals: a stretched index and a negated index have no slice view
(for ([bad '((vector-ref ps (* 2 i)) (vector-ref ps (- wmax i)))])
  (let ([d (list (list 'xb '(w i) '(p nobs) bad))])
    (when (inline-normalize '(array-sum (* (row xb j) (row xb k))) d)
      (printf "NG: unviewable index accepted: ~s\n" bad) (exit 1))))

;; scalar reads substitute directly, nonlinear elements included
(define d2 '((qq (t) (n) (* (vector-ref ps t) (vector-ref ps t)))))
(unless (equal? (inline-normalize '(+ 1.0 (vector-ref qq a)) d2)
                '(+ 1.0 (* (vector-ref ps a) (vector-ref ps a))))
  (printf "NG: scalar inline wrong\n") (exit 1))

;; ---------------- oracle: naive against normalized ----------------

(define (run-oracle prog)
  (define f (make-temporary-file "nrm~a.scm"))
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
            (g2 (make-vector 9 0.0)))
        (with-arrays ((ps (n)) (xd (p nobs)) (g1 (p p)) (g2 (p p)))
          ,fill
          (range-for (j p)
            (range-for (k p)
              (array-set! g1 j k
                          (array-sum (* (row xd j) (row xd k))))))
          (range-for (j p)
            (range-for (k p)
              (array-set! g2 j k ,norm))))
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g1 t)) (display " "))
        (newline)
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g2 t)) (display " "))
        (newline)))
    (main)))
(define out (run-oracle prog))
;; the oracle runs the program once per doorway, so the naive and
;; normalized lines arrive in pairs; every pair must agree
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
        (printf "NG: normalized fold moved a number:\n~a" out) (exit 1)))
    (loop (cddr ls))))

(printf "PASS normalize-unit\n")
