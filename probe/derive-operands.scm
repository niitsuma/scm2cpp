;; Descents along what is no row of an array, but made of one: columns without their means and over
;; their deviations, which are taken first; rows without their means, for several targets at a time, or
;; only in what a step asks for, or with means that change between the rounds; the squares of a row, and the
;; difference of two; a row over a number of its own, and a gradient with its 2 in the sum.
;; --derive multiplies such rows with each other, and a product is a product of arrays: it
;; writes the rows down in a table first (operand in the log), and a number that all terms of a sum have
;; goes behind the sum.  The last function has the covariances of the rows by hand beside a descent.
;; The sizes are such that it pays and that it does not.
;;[ja] 配列の行そのものではなく、行から作ったものに沿う座標降下の例題。平均を引いて標準偏差で割った列、平均を引いた行(目的変数が
;;[ja] 複数、1 歩の積だけ、平均が途中で変わる)、2 乗した行、2 つの行の差、行ごとの数で割った行、和の中に 2 がある勾配。
;;[ja] --derive は、そうした行を先に 1 枚の表に書いてから掛け合わせ、全項に共通の数は和の外に出す。

(define (soft z t) (if (> z t) (- z t) (if (< z (- 0.0 t)) (+ z t) 0.0)))

;; X has an observation in each row; M and S get the means and the deviations of its columns
(define (standardised x r b m s lam rounds n p)
  (with-arrays ((x (n p)) (r (n)) (b (p)) (m (p)) (s (p)))
    (do ((j 0 (+ j 1))) ((= j p))
      (let ((sum 0.0) (squares 0.0))
        (do ((i 0 (+ i 1))) ((= i n)) (set! sum (+ sum (vector-ref x (+ (* i p) j)))))
        (vector-set! m j (/ sum (exact->inexact n)))
        (do ((i 0 (+ i 1))) ((= i n))
          (set! squares (+ squares (* (- (vector-ref x (+ (* i p) j)) (vector-ref m j)) (- (vector-ref x (+ (* i p) j)) (vector-ref m j))))))
        (vector-set! s j (sqrt (/ squares (exact->inexact n))))))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! rho (+ rho (* (/ (- (vector-ref x (+ (* i p) j)) (vector-ref m j)) (vector-ref s j)) (vector-ref r i)))))
          (let ((new (soft (+ old (/ rho (exact->inexact n))) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i) (* (- new old) (/ (- (vector-ref x (+ (* i p) j)) (vector-ref m j)) (vector-ref s j))))))))))))

;; M targets, one after the other for each row
(define (targets x r b mean lam rounds n p m)
  (with-arrays ((x (p n)) (r (m n)) (b (p m)) (mean (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (do ((k 0 (+ k 1))) ((= k m))
          (let ((rho 0.0) (old (vector-ref b (+ (* j m) k))))
            (do ((i 0 (+ i 1))) ((= i n))
              (set! rho (+ rho (* (- (vector-ref x (+ (* j n) i)) (vector-ref mean j)) (vector-ref r (+ (* k n) i))))))
            (let ((new (soft (+ old (* 0.0625 rho)) lam)))
              (vector-set! b (+ (* j m) k) new)
              (do ((i 0 (+ i 1))) ((= i n))
                (vector-set! r (+ (* k n) i)
                             (- (vector-ref r (+ (* k n) i)) (* (- new old) (- (vector-ref x (+ (* j n) i)) (vector-ref mean j)))))))))))))

;; the residual has no mean, so a step may ask for the row without one; what it takes off is the row
(define (one-sided x r b mean lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (mean (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref r i) (- (vector-ref x (+ (* j n) i)) (vector-ref mean j))))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; the means are others in every outer round, and the table is made again
(define (moving x r b mean lam outer rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (mean (p)))
    (do ((u 0 (+ u 1))) ((= u outer))
      (do ((t 0 (+ t 1))) ((= t rounds))
        (do ((j 0 (+ j 1))) ((= j p))
          (let ((rho 0.0) (old (vector-ref b j)))
            (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (- (vector-ref x (+ (* j n) i)) (vector-ref mean j)) (vector-ref r i)))))
            (let ((new (soft (+ old (* 0.0625 rho)) lam)))
              (vector-set! b j new)
              (do ((i 0 (+ i 1))) ((= i n))
                (vector-set! r i (- (vector-ref r i) (* (- new old) (- (vector-ref x (+ (* j n) i)) (vector-ref mean j))))))))))
      (do ((j 0 (+ j 1))) ((= j p)) (vector-set! mean j (* 0.5 (vector-ref mean j)))))))

;; the squares of the rows
(define (squares x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! rho (+ rho (* (* (vector-ref x (+ (* j n) i)) (vector-ref x (+ (* j n) i))) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.03125 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i) (* (- new old) (* (vector-ref x (+ (* j n) i)) (vector-ref x (+ (* j n) i)))))))))))))

;; the rows of X beside those of Z
(define (differences x z r b lam rounds n p)
  (with-arrays ((x (p n)) (z (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (- (vector-ref x (+ (* j n) i)) (vector-ref z (+ (* j n) i))) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.03125 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i) (* (- new old) (- (vector-ref x (+ (* j n) i)) (vector-ref z (+ (* j n) i)))))))))))))

;; a row over a number of its own: the product of two rows needs no table
(define (scaled x r b s lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (s (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (/ (vector-ref x (+ (* j n) i)) (vector-ref s j)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n))
              (vector-set! r i (- (vector-ref r i) (* (- new old) (/ (vector-ref x (+ (* j n) i)) (vector-ref s j))))))))))))

;; the gradient of the squares, 2 x'r, and G has the covariances of the rows, by hand
(define (gradient x r b mean g lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (mean (p)) (g (p p)))
    (do ((j 0 (+ j 1))) ((= j p))
      (do ((k 0 (+ k 1))) ((= k p))
        (let ((s 0.0))
          (do ((i 0 (+ i 1))) ((= i n))
            (set! s (+ s (* (- (vector-ref x (+ (* j n) i)) (vector-ref mean j)) (- (vector-ref x (+ (* k n) i)) (vector-ref mean k))))))
          (vector-set! g (+ (* j p) k) s))))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* 2.0 (* (vector-ref x (+ (* j n) i)) (vector-ref r i))))))
          (let ((new (soft (+ old (* 0.03125 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

(define (show name v l) (display name) (do ((i 0 (+ i 1))) ((= i l)) (display " ") (display (vector-ref v i))) (newline))
(define (fill! v l a k) (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (* 0.5 (exact->inexact (- (remainder (* a (+ i k)) 9) 4))))))
;; the columns have N/2 elements above their mean and as many below, all of them as far from it
(define (columns! x n p)
  (do ((j 0 (+ j 1))) ((= j p))
    (let ((mean (* 0.5 (- j 1))) (deviation (if (= j 0) 2.0 (if (= j 1) 0.5 1.0))))
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! x (+ (* i p) j) (if (< (remainder (+ (* i (+ (* 2 j) 3)) j) n) (quotient n 2)) (+ mean deviation) (- mean deviation)))))))
(define (try n p)
  (let ((x (make-vector (* n p) 0.0)) (xt (make-vector (* n p) 0.0)) (z (make-vector (* n p) 0.0)) (y (make-vector (* 2 n) 0.0))
        (mean (make-vector p 0.0)) (g (make-vector (* p p) 0.0)))
    (fill! x (* n p) 7 3) (fill! z (* n p) 5 2) (fill! y (* 2 n) 4 2)
    (columns! xt n p)
    (do ((k 0 (+ k 1))) ((= k 8))
      (let ((r (vector-copy y)) (b (make-vector (* 2 p) 0.0)) (s (make-vector p 0.0)))
        (vector-set! b 0 0.25)
        (fill! mean p 5 1)
        (do ((j 0 (+ j 1))) ((= j p)) (vector-set! s j (if (= j 1) 4.0 2.0)))
        (cond ((= k 0) (standardised xt r b mean s 0.125 2 n p)) ((= k 1) (targets x r b mean 0.125 2 n p 2)) ((= k 2) (one-sided x r b mean 0.125 2 n p))
              ((= k 3) (moving x r b mean 0.125 2 2 n p)) ((= k 4) (squares x r b 0.125 2 n p)) ((= k 5) (differences x z r b 0.125 2 n p))
              ((= k 6) (scaled x r b s 0.125 2 n p)) (else (gradient x r b mean g 0.125 2 n p)))
        (display k) (show " b" b (* 2 p)) (show "  r" r (* 2 n)) (show "  m" mean p) (show "  s" s p)))
    (show "g" g (* p p))))
(define (main) (try 8 3) (try 2 3) 0)
