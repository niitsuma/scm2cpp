;; Lasso over moving-average features of several series at once.
;;
;; With m series the design matrix has m*wmax columns, one for each pair of
;; a series c and a window w: X[row][(c,w)] is the mean of the last w values
;; of series c, x_c[t] back to x_c[t-w+1] with t = wmax+row. The covariance
;; form of tfs-lasso-cov.scm carries over unchanged, because a Gram entry
;;
;;   G[(c,w)][(c',w')] = sum_{u<w} sum_{v<w'} S(c,u,c',v) / (w*w')
;;   S(c,u,c',v)       = sum_row x_c[t-u] * x_c'[t-v]
;;
;; still adds up products of two series, now possibly different ones. Fixing
;; the lag makes each S a sum over nobs places in a row as before, so one
;; pass per pair of series gives every entry: O(m^2 * wmax * n) rather than
;; the O(n * (m*wmax)^2) of forming the matrix, the same factor of wmax as in
;; the single-series case, and again nothing is subtracted.
;;
;; The m series are held end to end in one array, series c occupying
;; [c*n, (c+1)*n), because the subset has no arrays of arrays. Column
;; c*wmax + w-1 of G is the pair (c,w).

(include "soft-threshold.scm")

;; S(c,u,c2,v) for v >= u, every pair of series in both orders, which is all
;; of it: S(c,u,c2,v) = S(c2,v,c,u). The sums for one pair are build-S's.
(define (build-S-multi x s n nobs wmax m)
  (let ((run (make-vector wmax 0.0)))
    (with-arrays ((x (m n)) (s (m wmax m wmax)) (run (wmax)))
      (range-for (c m)
        (range-for (c2 m)
          (do ((b wmax (- b nobs)))
              ((<= b 0))
            ;; forward from b: at e the sum for u = wmax+nobs-1-e is complete
            (range-for (d b) (array-set! run d 0.0))
            (range-for (e b (+ b nobs))
              (let ((xe (array-ref x c e))
                    (u (- (+ wmax nobs) (+ e 1))))
                (range-for (d b)
                  (array-inc! run d (* xe (array-ref x c2 (- e d)))))
                (if (< u wmax)
                    (range-for (v u wmax)
                      (array-set! s c u c2 v (array-ref run (- v u))))
                    0)))
            ;; backward from b-1: at e = b-i the sum for u = wmax-e is complete
            (range-for (d b) (array-set! run d 0.0))
            (range-for (i 1 (min b nobs))
              (let* ((e (- b i))
                     (xe (array-ref x c e))
                     (u (- wmax e)))
                (range-for (v u wmax)
                  (let ((d (- v u)))
                    (array-inc! run d (* xe (array-ref x c2 (- e d))))
                    (array-inc! s c u c2 v (array-ref run d)))))))))
      (range-for (c m)
        (range-for (u wmax)
          (range-for (c2 m)
            (range-for (v u)
              (array-set! s c u c2 v (array-ref s c2 v c u))))))
      0)))

;; G = X^T X: the running sums of S along both windows, over their lengths.
(define (build-G-multi x g n nobs wmax m)
  (build-S-multi x g n nobs wmax m)
  (with-arrays ((g (m wmax m wmax)))
    (range-for (c m)
      (range-for (j 1 wmax)
        (range-for (c2 m)
          (range-for (k wmax)
            (array-set! g c j c2 k (+ (array-ref g c (- j 1) c2 k)
                                      (array-ref g c j c2 k)))))))
    (range-for (c m)
      (range-for (j wmax)
        (range-for (c2 m)
          (range-fold ((acc 0.0) (k wmax))
            (let ((sum (+ acc (array-ref g c j c2 k))))
              (array-set! g c j c2 k (/ sum (* (+ j 1.0) (+ k 1.0))))
              sum)))))
    0))

;; X^T y: P(c,u) = sum_row x_c[t-u]*y[row], then its running sum over u,
;; over the length.
(define (build-c-multi x y xty n nobs wmax m)
  (with-arrays ((x (m n)) (xty (m wmax)))
    (range-for (c m)
      (range-for (u wmax) (array-set! xty c u 0.0))
      (range-for (row nobs)
        (let ((t (+ wmax row))
              (yr (vector-ref y row)))
          (range-for (u wmax)
            (array-inc! xty c u (* yr (array-ref x c (- t u)))))))
      (range-fold ((acc 0.0) (j wmax))
        (let ((sum (+ acc (array-ref xty c j))))
          (array-set! xty c j (/ sum (+ j 1.0)))
          sum)))
    0))

;; The sweeps, unchanged: each coordinate is O(p) and touches no observation.
(define (cov-descend-multi g c beta lam iters nobs p)
  (with-arrays ((g (p p)) (c (p)))
    (range-for (sweep iters)
      (range-for (j p)
        (let ((gjj (array-ref g j j))
              (old (vector-ref beta j)))
          (let ((bnew (if (> gjj 0.0)
                          (/ (soft-threshold (+ (array-ref c j) (* old gjj))
                                             (* lam (* 1.0 nobs)))
                             gjj)
                          0.0)))
            (vector-set! beta j bnew)
            (let ((d (- bnew old)))
              (array-dec! c (scale d (row g j))))))))
    0))
