;; Lasso over moving-average features by covariance updates.
;;
;; The design matrix is not arbitrary: column j is the moving average of
;; the base series x at window j+1, the mean of x[t], x[t-1], .., x[t-j]
;; with t = wmax+row. Two consequences are used here.
;;
;; First, the Gram matrix G = X^T X and the vector c = X^T y are built from
;; the series rather than from X. Writing
;;
;;   S(u,v) = sum_row x[t-u] * x[t-v]    P(u) = sum_row x[t-u] * y[row]
;;
;; an entry adds them up over its windows,
;;
;;   G[j][k] = sum_{u<=j} sum_{v<=k} S(u,v) / ((j+1)*(k+1))
;;   c[j]    = sum_{u<=j} P(u) / (j+1)
;;
;; which is a running sum along each axis, and fixing the lag d = v-u makes
;; S(u,u+d) the sum of x[s]*x[s-d] over nobs places s in a row, so one pass
;; over the series gives every entry. That is O(n*p) work, not the O(n*p^2)
;; a general Gram matrix costs, and X is never formed.
;;
;; Nothing is subtracted on the way. The same entries are differences of
;; prefix sums, the series' own and those of its products, and that is how
;; they were made here at first; but prefix sums grow with the series while
;; an entry does not. For a price around 100 the coefficients had three
;; digits left after 1800 rows, one after 20,000 and none after 100,000.
;;
;; Second, the solver keeps c = X^T r rather than the residual r itself,
;; so each coordinate step is O(p) and does not touch the n observations.
;; That part is not specific to this design: the sweeps (cov-descend,
;; enet-descend, mt-descend) are lasso-cov.scm, taken here by include,
;; and only the three builders below know about the moving averages.
;;
;; Everything after the preparation is therefore independent of n.
;;
;; NOBS and WMAX are 1 or more, and X has NOBS + WMAX values or more.

(include "lasso-cov.scm")

;; S(u,v) for every pair, as a flat wmax^2 array.
;;
;; For a lag d = v-u it is the sum of x[e]*x[e-d] over nobs places e in a
;; row, wmax-u to wmax-u+nobs-1: as u grows, the sum moves back along the
;; series. The sums that start at b, or up to nobs-1 places before it, all
;; have b or the place before it inside, so each is made of two running sums
;; that start there, one forward and one backward. RUN has those of all lags
;; side by side. Where nobs >= wmax one b serves every sum; fewer rows than
;; columns take more of them, nobs places apart.
(define (build-S x s nobs wmax)
  (let ((run (make-vector wmax 0.0)))
    (do ((b wmax (- b nobs)))
        ((<= b 0))
      ;; forward from b: at e the sum for u = wmax+nobs-1-e is complete
      (do ((d 0 (+ d 1))) ((= d b))
        (vector-set! run d 0.0))
      (do ((e b (+ e 1)))
          ((= e (+ b nobs)))
        (let ((xe (vector-ref x e))
              (u (- (+ wmax nobs) (+ e 1))))
          (do ((d 0 (+ d 1))) ((= d b))
            (vector-set! run d (+ (vector-ref run d)
                                  (* xe (vector-ref x (- e d))))))
          (do ((v u (+ v 1))) ((>= v wmax))
            (vector-set! s (+ (* u wmax) v) (vector-ref run (- v u))))))
      ;; backward from b-1: at e the sum for u = wmax-e is complete
      (do ((d 0 (+ d 1))) ((= d b))
        (vector-set! run d 0.0))
      (do ((e (- b 1) (- e 1)))
          ((or (= e 0) (= e (- b nobs))))
        (let ((xe (vector-ref x e))
              (u (- wmax e)))
          (do ((v u (+ v 1))) ((= v wmax))
            (let ((d (- v u)))
              (vector-set! run d (+ (vector-ref run d)
                                    (* xe (vector-ref x (- e d)))))
              (vector-set! s (+ (* u wmax) v)
                           (+ (vector-ref s (+ (* u wmax) v))
                              (vector-ref run d)))))))))
  ;; S(u,v) = S(v,u)
  (do ((u 1 (+ u 1))) ((>= u wmax))
    (do ((v 0 (+ v 1))) ((= v u))
      (vector-set! s (+ (* u wmax) v) (vector-ref s (+ (* v wmax) u)))))
  0)

;; G = X^T X: the running sums of S along both axes, over the two lengths.
(define (build-G x g nobs wmax)
  (build-S x g nobs wmax)
  (do ((j 1 (+ j 1))) ((>= j wmax))
    (do ((k 0 (+ k 1))) ((= k wmax))
      (vector-set! g (+ (* j wmax) k)
                   (+ (vector-ref g (+ (* (- j 1) wmax) k))
                      (vector-ref g (+ (* j wmax) k))))))
  (do ((j 0 (+ j 1))) ((= j wmax))
    (let ((acc 0.0))
      (do ((k 0 (+ k 1))) ((= k wmax))
        (set! acc (+ acc (vector-ref g (+ (* j wmax) k))))
        (vector-set! g (+ (* j wmax) k) (/ acc (* (+ j 1.0) (+ k 1.0)))))))
  0)

;; c = X^T y: P, then its running sum, over the length.
(define (build-c x y c nobs wmax)
  (do ((u 0 (+ u 1))) ((= u wmax))
    (vector-set! c u 0.0))
  (do ((row 0 (+ row 1))) ((= row nobs))
    (let ((t (+ wmax row))
          (yr (vector-ref y row)))
      (do ((u 0 (+ u 1))) ((= u wmax))
        (vector-set! c u (+ (vector-ref c u) (* yr (vector-ref x (- t u))))))))
  (let ((acc 0.0))
    (do ((j 0 (+ j 1))) ((= j wmax))
      (set! acc (+ acc (vector-ref c j)))
      (vector-set! c j (/ acc (+ j 1.0)))))
  0)
