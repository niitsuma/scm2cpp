;; scm2cpp --save-scm: the program after macro
;; expansion and rewriting, before C++ emission.
(define (soft-threshold z g)
  (cond ((> z g) (- z g)) ((< z (- 0.0 g)) (+ z g)) (else 0.0)))

(define (lasso x beta resid xnorm lams betas iters tol n p nlam)
  (begin
    (if (and (< p n) (< p (* 2 iters nlam)))
      (begin
        (let ((b1 (make-vector p 0.0))
              (g1 (make-vector (* p p) 0.0))
              (c1 (make-vector p 0.0)))
          (begin
            (do ((y1 0 (+ y1 1)))
                ((= y1 p))
              (do ((y2 y1 (+ y2 1)))
                  ((= y2 p))
                (vector-set!
                 g1
                 (+ (* y1 p) y2)
                 (let ((sum1 0.0))
                   (do ((k1 0 (+ k1 1)))
                       ((= k1 n))
                     (set! sum1
                       (+
                        sum1
                        (*
                         (vector-ref x (+ (* y1 n) k1))
                         (vector-ref x (+ (* y2 n) k1))))))
                   sum1))
                (vector-set!
                 g1
                 (+ (* y2 p) y1)
                 (vector-ref g1 (+ (* y1 p) y2)))))
            (do ((y3 0 (+ y3 1)))
                ((= y3 p))
              (vector-set!
               c1
               y3
               (let ((sum2 0.0))
                 (do ((k2 0 (+ k2 1)))
                     ((= k2 n))
                   (set! sum2
                     (+
                      sum2
                      (*
                       (vector-ref x (+ (* y3 n) k2))
                       (vector-ref resid k2)))))
                 sum2)))
            (do ((l 0 (+ l 1)))
                ((= l nlam))
              (let ((lam (vector-ref lams l)))
                (let ((stop 0))
                  (do ((sweep 0 (+ sweep 1)))
                      ((or (= sweep iters) (= stop 1)))
                    (let ((maxmove 0.0))
                      (do ((j 0 (+ j 1)))
                          ((= j p))
                        (let ((rho (vector-ref c1 j))
                              (old (vector-ref beta j)))
                          (set! rho (+ rho (* old (vector-ref xnorm j))))
                          (let ((bnew
                                 (/
                                  (soft-threshold rho (* lam (* 1.0 n)))
                                  (vector-ref xnorm j))))
                            (vector-set! beta j bnew)
                            (if (not (= bnew old))
                              (begin
                                (if (> (- bnew old) maxmove)
                                  (set! maxmove (- bnew old))
                                  0)
                                (if (> (- old bnew) maxmove)
                                  (set! maxmove (- old bnew))
                                  0)
                                (begin
                                  (vector-set!
                                   b1
                                   j
                                   (+ (vector-ref b1 j) (- bnew old)))
                                  (do ((k3 0 (+ k3 1)))
                                      ((= k3 p))
                                    (vector-set!
                                     c1
                                     k3
                                     (-
                                      (vector-ref c1 k3)
                                      (*
                                       (vector-ref g1 (+ (* j p) k3))
                                       (- bnew old)))))))
                              #f))))
                      (if (<= maxmove tol) (set! stop 1) 0))))
                (do ((j 0 (+ j 1)))
                    ((= j p))
                  (vector-set! betas (+ (* l p) j) (vector-ref beta j)))))
            (do ((y4 0 (+ y4 1)))
                ((= y4 n))
              (vector-set!
               resid
               y4
               (-
                (vector-ref resid y4)
                (let ((sum3 0.0))
                  (do ((k4 0 (+ k4 1)))
                      ((= k4 p))
                    (set! sum3
                      (+
                       sum3
                       (* (vector-ref b1 k4) (vector-ref x (+ (* k4 n) y4))))))
                  sum3))))
            0)))
      (begin
        (do ((l 0 (+ l 1)))
            ((= l nlam))
          (let ((lam (vector-ref lams l)))
            (let ((stop 0))
              (do ((sweep 0 (+ sweep 1)))
                  ((or (= sweep iters) (= stop 1)))
                (let ((maxmove 0.0))
                  (do ((j 0 (+ j 1)))
                      ((= j p))
                    (let ((rho 0.0) (old (vector-ref beta j)))
                      (do ((i 0 (+ i 1)))
                          ((= i n))
                        (set! rho
                          (+
                           rho
                           (*
                            (vector-ref x (+ (* j n) i))
                            (vector-ref resid i)))))
                      (set! rho (+ rho (* old (vector-ref xnorm j))))
                      (let ((bnew
                             (/
                              (soft-threshold rho (* lam (* 1.0 n)))
                              (vector-ref xnorm j))))
                        (vector-set! beta j bnew)
                        (if (not (= bnew old))
                          (begin
                            (if (> (- bnew old) maxmove)
                              (set! maxmove (- bnew old))
                              0)
                            (if (> (- old bnew) maxmove)
                              (set! maxmove (- old bnew))
                              0)
                            (do ((i 0 (+ i 1)))
                                ((= i n))
                              (vector-set!
                               resid
                               i
                               (-
                                (vector-ref resid i)
                                (*
                                 (vector-ref x (+ (* j n) i))
                                 (- bnew old))))))
                          #f))))
                  (if (<= maxmove tol) (set! stop 1) 0))))
            (do ((j 0 (+ j 1)))
                ((= j p))
              (vector-set! betas (+ (* l p) j) (vector-ref beta j))))))))
  0)

