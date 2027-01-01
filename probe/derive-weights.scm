;; Coordinate descents in which each element of the residual has a weight: in the product that
;; a step asks for, in the residual itself, as a variance that is divided by, in front of a
;; residual that is formed where it is asked for, and around a sum of squares; rows that are
;; centred by their means; weights that are made again in every outer round, from the
;; residual; a row of weights for each target; and one target alone, whose number the caller gives.
;; --derive differences every one of them,
;; the Gram matrix having the weights in it; the sizes are such that it pays and that it does not.
;;[ja] 残差の要素ごとに重みのある座標降下。重みは、歩幅を決める積の中、残差そのもの、割る数(分散)、その場で作る残差の前、
;;[ja] 2 乗和の中にある。ほかに、行から平均を引くもの、外側の反復のたびに残差から重みを作り直すもの(反復重み付き最小二乗)、
;;[ja] 目的変数ごとに重みの行が違うもの、そのうち 1 つだけを番号で選ぶもの。--derive はどれも差分化し、重みはグラム行列の中に入る。
;;[ja] 大きさは、得になるものとならないものの両方。重みは 4 の冪(--blas は平方根を掛ける)。

(define (soft z t) (if (> z t) (- z t) (if (< z (- 0.0 t)) (+ z t) 0.0)))

;; W in the product; the residual has none
(define (in-product x r b w lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref w i) (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.03125 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; the residual has the weights in it, and so has what is taken off it
(define (in-residual x r b w lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let* ((new (soft (+ old (* 0.03125 rho)) lam)) (d (- new old)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* d (* (vector-ref w i) (vector-ref x (+ (* j n) i)))))))))))))

;; by the best step, the variance of each element being given: what is added up is divided by it
(define (by-variance x r b w lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (xx 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! rho (+ rho (/ (* (vector-ref x (+ (* j n) i)) (vector-ref r i)) (vector-ref w i))))
            (set! xx (+ xx (/ (* (vector-ref x (+ (* j n) i)) (vector-ref x (+ (* j n) i))) (vector-ref w i)))))
          (let ((new (/ (soft (+ rho (* xx old)) lam) xx)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; what is kept is the fit, F, and the residual is Y - F
(define (by-fit x y f b w lam rounds n p)
  (with-arrays ((x (p n)) (y (n)) (f (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((g 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! g (+ g (* (vector-ref x (+ (* j n) i)) (* (vector-ref w i) (- (vector-ref f i) (vector-ref y i)))))))
          (let ((new (soft (- old (* 0.03125 g)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! f i (+ (vector-ref f i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; each row without its mean
(define (centred x r b mean lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (mean (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (m (vector-ref mean j)) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (- (vector-ref x (+ (* j n) i)) m) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i) (* (- new old) (- (vector-ref x (+ (* j n) i)) m)))))))))))

;; the weighted sum of squares after every step, which the next one goes by
(define (by-squares x r b w lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (ss 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (* (vector-ref w i) (vector-ref x (+ (* j n) i))) (vector-ref r i)))))
          (do ((i 0 (+ i 1))) ((= i n)) (set! ss (+ ss (* (vector-ref w i) (* (vector-ref r i) (vector-ref r i))))))
          (let ((new (soft (+ old (* 0.03125 rho)) (* lam (if (> ss 8.0) 2.0 1.0)))))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; robust regression by weights that the residual gives in every outer round, A being the curvatures
(define (reweighted x r b w a lam outer rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)) (a (p)))
    (do ((u 0 (+ u 1))) ((= u outer))
      (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (if (> (abs (vector-ref r i)) 1.0) 0.25 1.0)))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((s 0.0))
          (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref w i) (* (vector-ref x (+ (* j n) i)) (vector-ref x (+ (* j n) i)))))))
          (vector-set! a j s)))
      (do ((t 0 (+ t 1))) ((= t rounds))
        (do ((j 0 (+ j 1))) ((= j p))
          (let ((rho 0.0) (old (vector-ref b j)))
            (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref w i) (* (vector-ref x (+ (* j n) i)) (vector-ref r i))))))
            (let ((new (/ (soft (+ rho (* (vector-ref a j) old)) lam) (vector-ref a j))))
              (vector-set! b j new)
              (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i)))))))))))))

;; M targets, each with weights of its own: 0 where it has no value
(define (targets x r b w lam rounds n p m)
  (with-arrays ((x (p n)) (r (m n)) (b (m p)) (w (m n)))
    (do ((k 0 (+ k 1))) ((= k m))
      (do ((t 0 (+ t 1))) ((= t rounds))
        (do ((j 0 (+ j 1))) ((= j p))
          (let ((rho 0.0) (old (vector-ref b (+ (* k p) j))))
            (do ((i 0 (+ i 1))) ((= i n))
              (set! rho (+ rho (* (vector-ref w (+ (* k n) i)) (vector-ref x (+ (* j n) i)) (vector-ref r (+ (* k n) i))))))
            (let ((new (soft (+ old (* 0.03125 rho)) lam)))
              (vector-set! b (+ (* k p) j) new)
              (do ((i 0 (+ i 1))) ((= i n))
                (vector-set! r (+ (* k n) i) (- (vector-ref r (+ (* k n) i)) (* (- new old) (vector-ref x (+ (* j n) i)))))))))))))

;; the target K alone; where there are no rounds, K may be the number of none
(define (one-target x r b w lam rounds n p m k)
  (with-arrays ((x (p n)) (r (m n)) (b (p)) (w (m n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! rho (+ rho (* (vector-ref w (+ (* k n) i)) (vector-ref x (+ (* j n) i)) (vector-ref r (+ (* k n) i))))))
          (let ((new (soft (+ old (* 0.03125 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r (+ (* k n) i) (- (vector-ref r (+ (* k n) i)) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

(define (show name v l) (display name) (do ((i 0 (+ i 1))) ((= i l)) (display " ") (display (vector-ref v i))) (newline))
(define (fill! v l a k) (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (* 0.5 (exact->inexact (- (remainder (* a (+ i k)) 9) 4))))))
(define (try n p)
  (let ((x (make-vector (* n p) 0.0)) (y (make-vector (* 2 n) 0.0)) (w (make-vector (* 2 n) 0.0)) (mean (make-vector p 0.0)))
    (fill! x (* n p) 7 3) (fill! y (* 2 n) 4 2) (fill! mean p 5 1)
    (do ((i 0 (+ i 1))) ((= i n))
      (vector-set! w i (if (= (remainder i 3) 1) 0.25 (if (= (remainder i 3) 2) 4.0 1.0)))
      (vector-set! w (+ n i) (if (= (remainder i 4) 1) 0.0 1.0)))
    (do ((k 0 (+ k 1))) ((= k 9))
      (let ((r (vector-copy y)) (b (make-vector (* 2 p) 0.0)) (a (make-vector p 0.0)))
        (vector-set! b 0 0.25)
        (cond ((= k 0) (in-product x r b w 0.125 2 n p)) ((= k 1) (in-residual x r b w 0.125 2 n p)) ((= k 2) (by-variance x r b w 0.125 2 n p))
              ((= k 3) (by-fit x y r b w 0.125 2 n p)) ((= k 4) (centred x r b mean 0.125 2 n p)) ((= k 5) (by-squares x r b w 0.125 2 n p))
              ((= k 6) (reweighted x r b w a 0.125 2 2 n p)) ((= k 7) (targets x r b w 0.125 2 n p 2))
              (else (one-target x r b w 0.125 2 n p 2 1) (one-target x r b w 0.125 0 n p 2 900000000)))
        (display k) (show " b" b (* 2 p)) (show "  r" r (* 2 n))))))
(define (main) (try 7 3) (try 2 4) 0)
