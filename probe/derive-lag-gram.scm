;; lag-gram.scm on two series: the products and column sums of two
;; lagged designs written as slice sums, no design formed.  --derive
;; must lower the products to the running sums of each lag (the column
;; sums are left to the range folds) and guard the body by the two cost polynomials
;; (both branches run: the first call is large enough for the derived
;; body, the second takes the loops as written).  The data are dyadic,
;; so the two orders of summation print the same digits.
(include "../examples/kernel-only/lag-gram.scm")

(define (run n wj wk)
  (let* ((a (make-vector (- (+ n wj) 1) 0.0)) (b (make-vector (- (+ n wk) 1) 0.0))
         (g (make-vector (* wj wk) 0.0))
         (sa (make-vector wj 0.0)) (sb (make-vector wk 0.0)))
    (do ((i 0 (+ i 1))) ((= i (- (+ n wj) 1)))
      (vector-set! a i (* 0.25 (remainder (* i 7) 11))))
    (do ((i 0 (+ i 1))) ((= i (- (+ n wk) 1)))
      (vector-set! b i (- (* 0.5 (remainder (* i 5) 7)) 1.0)))
    (lag-gram a b g sa sb n wj wk)
    (do ((s 0 (+ s 1))) ((= s (* wj wk))) (display (vector-ref g s)) (display " "))
    (newline)
    (do ((s 0 (+ s 1))) ((= s wj)) (display (vector-ref sa s)) (display " "))
    (do ((s 0 (+ s 1))) ((= s wk)) (display (vector-ref sb s)) (display " "))
    (newline)))

(define (main)
  (run 30 4 6)
  (run 2 2 1)
  0)
