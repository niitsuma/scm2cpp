;; Prediction for a moving-average design, without the design.
;;
;; The fitted values are X beta, and column j of X is the mean of the last
;; j+1 observations. Adding up the coefficients of all windows that reach
;; back u places,
;;
;;   h[u] = sum_{j>=u} beta[j] / (j+1)
;;
;; makes a row of X beta a sum over the values themselves, h[u] * x[t-u]
;; with t = wmax+row. Forming X to multiply by it would cost O(n p) space;
;; this costs one pass over the rows for each u, and none for those behind
;; the longest window with a coefficient, where h is zero. No number is
;; taken from another: window means read as differences of prefix sums would
;; lose the digits that the prefix sums grow by.
;;
;; The rows go by 1024 at a time, which stay in the cache over the passes.
;;
;; X is the base series, BETA the p coefficients, YHAT the NOBS fitted
;; values. Row r reads the values up to WMAX + r, so every index stays
;; inside X.

(define (tfs-predict x beta yhat nobs wmax p)
  (let ((h (make-vector p 0.0))
        (acc 0.0))
    (do ((u (- p 1) (- u 1)))
        ((< u 0))
      (set! acc (+ acc (/ (vector-ref beta u) (+ u 1.0))))
      (vector-set! h u acc))
    (do ((from 0 (+ from 1024)))
        ((>= from nobs))
      (let ((to (min (+ from 1024) nobs)))
        (do ((r from (+ r 1))) ((= r to))
          (vector-set! yhat r 0.0))
        (do ((u 0 (+ u 1)))
            ((= u p))
          (let ((hu (vector-ref h u)))
            (if (= hu 0.0)
                0
                (do ((r from (+ r 1))) ((= r to))
                  (vector-set! yhat r
                               (+ (vector-ref yhat r)
                                  (* hu (vector-ref x (- (+ wmax r) u)))))))))))
    0))
