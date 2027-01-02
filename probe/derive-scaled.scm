;;; A descent whose scratch is scaled as a whole: weight decay, a step back into a
;;; ball, a gradient that has the vector itself in it.  A factor of the scratch is one
;;; of everything that is linear in it, so the tables are scaled as well
;;; (rewrite-incremental.scm).  The data are small integers and the numbers powers of
;;; two: both sides print the same digits.
;;[ja] 作業配列を丸ごと定数倍する文が混ざっている降下。重みの減衰、球への射影、自分自身を含む勾配。作業配列を s 倍すると、それについて
;;[ja] 一次のものはすべて s 倍になるので、表も s 倍すればよい。

;; a support vector machine by single rows: the weights decay in every step, and take the row if its margin is small
;;[ja] 1 行ずつのサポートベクトルマシン。重みは毎回減衰し、マージンが小さい行だけを足す。
(define (by-margins x y w eta lam rounds n p)
  (with-arrays ((x (n p)) (y (n)) (w (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (let ((m 0.0))
          (do ((j 0 (+ j 1))) ((= j p))
            (set! m (+ m (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (* (- 1.0 (* eta lam)) (vector-ref w j))))
          (if (< (* (vector-ref y i) m) 1.0)
              (do ((j 0 (+ j 1))) ((= j p))
                (vector-set! w j (+ (vector-ref w j) (* (* eta (vector-ref y i)) (vector-ref x (+ (* i p) j))))))
              0))))))

;; least squares by single rows, the decay and the step in one statement
;;[ja] 1 行ずつの最小二乗。減衰と 1 歩を 1 つの文で書く。
(define (by-rows x y w eta lam rounds n p)
  (with-arrays ((x (n p)) (y (n)) (w (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (let ((m 0.0))
          (do ((j 0 (+ j 1))) ((= j p))
            (set! m (+ m (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (- (vector-ref w j)
                                (* eta (+ (* (- m (vector-ref y i)) (vector-ref x (+ (* i p) j)))
                                          (* lam (vector-ref w j))))))))))))

;; .. and a step back into the ball || w ||^2 <= 4 after each round
;;[ja] 1 周ごとに、球 || w ||^2 <= 4 の中へ戻す。
(define (in-a-ball x y w eta rounds n p)
  (with-arrays ((x (n p)) (y (n)) (w (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (let ((m 0.0))
          (do ((j 0 (+ j 1))) ((= j p))
            (set! m (+ m (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (+ (vector-ref w j) (* (* eta (- (vector-ref y i) m)) (vector-ref x (+ (* i p) j))))))))
      (let ((q 0.0))
        (do ((j 0 (+ j 1))) ((= j p))
          (set! q (+ q (* (vector-ref w j) (vector-ref w j)))))
        (if (> q 4.0)
            (do ((j 0 (+ j 1))) ((= j p))
              (vector-set! w j (/ (vector-ref w j) 2.0)))
            0)))))

;; ridge regression by gradients, which go over all columns before the step: f, the fitted values, shrinks with b, and
;; what the gradient asks for, sum_i x_ij (f_i - y_i), has a part that does not
;;[ja] リッジ回帰の勾配法。当てはめ値 f は係数 b と一緒に縮むが、勾配 sum_i x_ij (f_i - y_i) には縮まない部分 y がある。
(define (fitted x y f b g eta lam rounds n p)
  (with-arrays ((x (p n)) (y (n)) (f (n)) (b (p)) (g (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((s 0.0))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! s (+ s (* (vector-ref x (+ (* j n) i)) (- (vector-ref f i) (vector-ref y i))))))
          (vector-set! g j s)))
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! f i (* (- 1.0 (* eta lam)) (vector-ref f i))))
      (do ((j 0 (+ j 1))) ((= j p))
        (vector-set! b j (- (* (- 1.0 (* eta lam)) (vector-ref b j)) (* eta (vector-ref g j))))
        (do ((i 0 (+ i 1))) ((= i n))
          (vector-set! f i (- (vector-ref f i) (* (* eta (vector-ref g j)) (vector-ref x (+ (* j n) i))))))))))

;; the same by the residual, y - f, which goes back towards y as b shrinks: scaled, and a step along y
;;[ja] 同じことを残差 r = y - f で書く。b が縮むと r は y に近づくので、r の定数倍と、y に沿った 1 歩になる。
(define (towards-y x y r b g eta lam rounds n p)
  (with-arrays ((x (p n)) (y (n)) (r (n)) (b (p)) (g (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((s 0.0))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! s (+ s (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (vector-set! g j s)))
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! r i (+ (* (- 1.0 (* eta lam)) (vector-ref r i)) (* (* eta lam) (vector-ref y i)))))
      (do ((j 0 (+ j 1))) ((= j p))
        (vector-set! b j (+ (* (- 1.0 (* eta lam)) (vector-ref b j)) (* eta (vector-ref g j))))
        (do ((i 0 (+ i 1))) ((= i n))
          (vector-set! r i (- (vector-ref r i) (* (* eta (vector-ref g j)) (vector-ref x (+ (* j n) i))))))))))

;; a row of weights for each class: for each row of x, each of them shrinks and moves, by a number of its own, and after a
;; round all of them shrink, in one loop over all elements
;;[ja] クラスごとに 1 行の重み。x の 1 行ごとに、どのクラスの行も、縮めて、それぞれの歩幅で動かす。1 周ごとに、全部の行を 1 本のループで縮める。
(define (classes x label w eta rounds k n p)
  (with-arrays ((x (n p)) (label (n)) (w (k p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (do ((c 0 (+ c 1))) ((= c k))
          (let ((m 0.0))
            (do ((j 0 (+ j 1))) ((= j p))
              (set! m (+ m (* (vector-ref w (+ (* c p) j)) (vector-ref x (+ (* i p) j))))))
            (let ((d (* eta (- (if (= c (vector-ref label i)) 1.0 0.0) m))))
              (do ((j 0 (+ j 1))) ((= j p))
                (vector-set! w (+ (* c p) j) (+ (* 0.5 (vector-ref w (+ (* c p) j))) (* d (vector-ref x (+ (* i p) j))))))))))
      (do ((i 0 (+ i 1))) ((= i (* k p)))
        (vector-set! w i (* 0.5 (vector-ref w i)))))))

;; a factor of its own for each element is none of the whole: this one stays as it is written
;;[ja] 要素ごとに違う数を掛けるのは、全体の定数倍ではない。これは書かれたままの形で残る。
(define (by-elements x y w d rounds n p)
  (with-arrays ((x (n p)) (y (n)) (w (p)) (d (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (let ((m 0.0))
          (do ((j 0 (+ j 1))) ((= j p))
            (set! m (+ m (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (+ (* (vector-ref d j) (vector-ref w j)) (* (* 0.0625 (- (vector-ref y i) m)) (vector-ref x (+ (* i p) j)))))))))))

;; two descents with a factor between them, and the layer's own forms: the second asks the scratch for the factor and for
;; the step in the statement that changes it, where both are of the scratch as it was before
;;[ja] 2 つの掃引のあいだで定数倍する。配列の層の形で書いたもの。2 つ目の掃引は、倍率と歩幅を、作業配列を変える文の中で作業配列から求める。
;;[ja] どちらも、変える前の値から決まる。
(define (between x r b s rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (j p)
        (let ((d (* 0.125 (array-dot (row x j) r))))
          (vector-set! b j (+ (vector-ref b j) d))
          (array-dec! r (scale d (row x j))))))
    (array-mul! r s)
    (array-set! b (scale s b))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (j p)
        (vector-set! b j (+ (vector-ref b j) (* 0.125 (array-dot (row x j) r))))
        (array-set! r (- (scale (if (> (array-sum (* r r)) 4.0) 0.5 s) r)
                         (scale (* 0.125 (array-dot (row x j) r)) (+ (row x j) (scale 0.5 (row x 0))))))))))

(define (start! v k m)
  (do ((i 0 (+ i 1))) ((= i m))
    (vector-set! v i (exact->inexact (- (remainder (* k (+ i 2)) 5) 2)))))
(define (show v n)
  (do ((i 0 (+ i 1))) ((= i n)) (display (vector-ref v i)) (display " "))
  (newline))

(define (run n p rounds)
  (let ((x (make-vector (* n p) 0.0)) (y (make-vector n 0.0)) (r (make-vector n 0.0)) (w (make-vector p 0.0))
        (b (make-vector p 0.0)) (g (make-vector p 0.0)) (label (make-vector n 0)) (c (make-vector (* 3 p) 0.0)))
    (start! x 3 (* n p)) (start! y 2 n) (start! w 7 p)
    (by-margins x y w 0.25 0.5 rounds n p) (show w p)
    (by-margins x y w 0.5 2.0 rounds n p) (show w p)    ; the factor is 0
    (start! w 4 p)
    (by-rows x y w 0.0625 1.0 rounds n p) (show w p)
    (start! w 9 p)
    (in-a-ball x y w 0.0625 rounds n p) (show w p)
    (start! b 5 p)
    (by-elements x y w b rounds n p) (show w p)
    (start! r 3 n) (start! b 1 p)
    (fitted x y r b g 0.0625 2.0 rounds n p) (show r n) (show b p)
    (start! r 8 n)
    (towards-y x y r b g 0.0625 2.0 rounds n p) (show r n) (show b p)
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! label i (remainder i 3)))
    (start! c 2 (* 3 p))
    (classes x label c 0.125 rounds 3 n p) (show c (* 3 p))
    (start! r 6 n)
    (between x r b 0.5 rounds n p) (show r n) (show b p)))

(define (main)
  (run 3 7 2)
  (run 7 3 2)
  (run 4 4 1)
  (run 2 5 0)
  (run 1 6 3))
(main)
