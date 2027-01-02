;; The covariance-update lasso of tfs-lasso-cov.scm, written against a small
;; array-and-fold layer instead of flat subscripts and set! accumulators.
;;
;; The layer is the built-in macro set of array-macros.scm -- range-for,
;; range-fold, range-sum, with-arrays and the whole-vector forms -- which
;; the translator's pre-pass and the test oracle both seed from that one
;; file, so what either of them sees is exactly the flat-vector program
;; of tfs-lasso-cov.scm, and the generated C++ is the same loop nest with the
;; same arithmetic in the same order.

(include "soft-threshold.scm")

;; S(u,v) for every pair: x[e]*x[e-d], d = v-u, summed over nobs places e in
;; a row, as a sum forward from b and one backward from b-1.
(define (build-S x s nobs wmax)
  (let ((run (make-vector wmax 0.0)))
    (with-arrays ((s (wmax wmax)) (run (wmax)))
      (do ((b wmax (- b nobs)))
          ((<= b 0))
        ;; forward from b: at e the sum for u = wmax+nobs-1-e is complete
        (range-for (d b) (array-set! run d 0.0))
        (range-for (e b (+ b nobs))
          (let ((xe (vector-ref x e))
                (u (- (+ wmax nobs) (+ e 1))))
            (range-for (d b)
              (array-inc! run d (* xe (vector-ref x (- e d)))))
            (if (< u wmax)
                (range-for (v u wmax)
                  (array-set! s u v (array-ref run (- v u))))
                0)))
        ;; backward from b-1: at e = b-i the sum for u = wmax-e is complete
        (range-for (d b) (array-set! run d 0.0))
        (range-for (i 1 (min b nobs))
          (let* ((e (- b i))
                 (xe (vector-ref x e))
                 (u (- wmax e)))
            (range-for (v u wmax)
              (let ((d (- v u)))
                (array-inc! run d (* xe (vector-ref x (- e d))))
                (array-inc! s u v (array-ref run d)))))))
      ;; S(u,v) = S(v,u)
      (range-for (u wmax)
        (range-for (v u)
          (array-set! s u v (array-ref s v u))))
      0)))

;; G = X^T X: the running sums of S along both axes, over the two lengths.
(define (build-G x g nobs wmax)
  (build-S x g nobs wmax)
  (with-arrays ((g (wmax wmax)))
    (range-for (j 1 wmax)
      (range-for (k wmax)
        (array-set! g j k (+ (array-ref g (- j 1) k) (array-ref g j k)))))
    (range-for (j wmax)
      (range-fold ((acc 0.0) (k wmax))
        (let ((sum (+ acc (array-ref g j k))))
          (array-set! g j k (/ sum (* (+ j 1.0) (+ k 1.0))))
          sum)))
    0))

;; c = X^T y: P(u) = sum_row x[t-u]*y[row], then its running sum, over the
;; length.
(define (build-c x y c nobs wmax)
  (with-arrays ((c (wmax)))
    (range-for (u wmax) (array-set! c u 0.0))
    (range-for (row nobs)
      (let ((t (+ wmax row))
            (yr (vector-ref y row)))
        (range-for (u wmax)
          (array-inc! c u (* yr (vector-ref x (- t u)))))))
    (range-fold ((acc 0.0) (j wmax))
      (let ((sum (+ acc (array-ref c j))))
        (array-set! c j (/ sum (+ j 1.0)))
        sum))
    0))

;; The sweeps.  The moved flag was a set! in the flat kernel; here it is
;; the accumulator of the coordinate fold, and the early exit reads it.
(define (cov-descend g c beta lam iters nobs p)
  (with-arrays ((g (p p)) (c (p)))
    (let ((stop 0))
      (do ((sweep 0 (+ sweep 1)))
          ((or (= sweep iters) (= stop 1)))
        (let ((moved
               (range-fold ((m 0) (j p))
                 (let ((gjj (array-ref g j j))
                       (old (vector-ref beta j)))
                   (let ((bnew (if (> gjj 0.0)
                                   (/ (soft-threshold
                                       (+ (array-ref c j) (* old gjj))
                                       (* lam (* 1.0 nobs)))
                                      gjj)
                                   0.0)))
                     (vector-set! beta j bnew)
                     (let ((d (- bnew old)))
                       (if (= d 0.0)
                           m
                           (begin
                             (array-dec! c (scale d (row g j)))
                             1))))))))
          (if (= moved 0) (set! stop 1) 0))))
    0))
