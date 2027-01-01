;; Descents whose coordinates or steps are not the plain ones: from the last coordinate to the
;; first, with numbers that are computed, with the squared norm of a row summed in the step, and
;; with what is not penalized beside them: an intercept, which takes the same off every element
;; of the residual, the first row, a vector that is no row.  --derive differences every one of
;; them; the sizes are such that it pays and that it does not.
;;[ja] 座標の回り方や歩幅が普通と違う座標降下。最後の座標から最初へ向かうもの、座標の番号を計算するもの、行の 2 乗和をその場で
;;[ja] 求めて割るもの。罰則のない項が別にあるもの(残差の全要素から同じ数を引く切片、行列の最初の行、行列の外のベクトル)。
;;[ja] --derive はどれも差分化する。大きさは、得になるものとならないものの両方。

(define (soft z t) (if (> z t) (- z t) (if (< z (- 0.0 t)) (+ z t) 0.0)))

;; from the last coordinate to the first, in every round
(define (backwards x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j (- p 1) (- j 1))) ((< j 0))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; the same by the forms of the layer
(define (by-forms x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j (- p 1) (- j 1))) ((< j 0))
        (let ((old (vector-ref b j)))
          (let ((new (soft (+ old (* 0.0625 (array-sum (* (row x j) r)))) lam)))
            (vector-set! b j new)
            (array-dec! r (scale (- new old) (row x j)))))))))

;; the same as the first, the number of the coordinate being computed wherever it is asked for
(define (computed x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((m 0 (+ m 1))) ((= m p))
        (let ((rho 0.0) (old (vector-ref b (- (- p 1) m))))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* (- (- p 1) m) n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b (- (- p 1) m) new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* (- (- p 1) m) n) i))))))))))))

;; .. by the best step: over the squared norm of the row, which the Gram matrix has
(define (normed x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j (- p 1) (- j 1))) ((< j 0))
        (let ((rho 0.0) (xx 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (do ((i 0 (+ i 1))) ((= i n)) (set! xx (+ xx (* (vector-ref x (+ (* j n) i)) (vector-ref x (+ (* j n) i))))))
          (let ((new (/ (soft (+ rho (* xx old)) lam) xx)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; an intercept, B0: its step is the mean of the residual, more or less
(define (centred x r b b0 lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (let ((s 0.0))
        (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref r i))))
        (let ((d (* 0.125 s)))
          (vector-set! b0 0 (+ (vector-ref b0 0) d))
          (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) d)))))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; the first row, which has a step of its own; the loop over the others begins with 1
(define (first-free x r b lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (let ((s 0.0))
        (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref x i) (vector-ref r i)))))
        (vector-set! b 0 (+ (vector-ref b 0) (* 0.0625 s)))
        (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (* 0.0625 s) (vector-ref x i))))))
      (do ((j 1 (+ j 1))) ((= j p))
        (let ((rho 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i))))))))))))

;; a vector, W, whose coefficient B0 is moved after every one of the others
(define (covariate x r b w b0 lam rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (w (n)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((j 0 (+ j 1))) ((= j p))
        (let ((rho 0.0) (s 0.0) (old (vector-ref b j)))
          (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
          (let ((new (soft (+ old (* 0.0625 rho)) lam)))
            (vector-set! b j new)
            (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (- new old) (vector-ref x (+ (* j n) i)))))))
          (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref w i) (vector-ref r i)))))
          (vector-set! b0 0 (+ (vector-ref b0 0) (* 0.125 s)))
          (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* (* 0.125 s) (vector-ref w i))))))))))

;; M targets, a row of R for each, and an intercept for each of them
(define (targets x r b b0 lam rounds n p m)
  (with-arrays ((x (p n)) (r (m n)) (b (p m)) (b0 (m)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((k 0 (+ k 1))) ((= k m))
        (let ((s 0.0))
          (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref r (+ (* k n) i)))))
          (vector-set! b0 k (+ (vector-ref b0 k) (* 0.125 s)))
          (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r (+ (* k n) i) (- (vector-ref r (+ (* k n) i)) (* 0.125 s)))))
        (do ((j 0 (+ j 1))) ((= j p))
          (let ((rho 0.0) (old (vector-ref b (+ (* j m) k))))
            (do ((i 0 (+ i 1))) ((= i n)) (set! rho (+ rho (* (vector-ref x (+ (* j n) i)) (vector-ref r (+ (* k n) i))))))
            (let ((new (soft (+ old (* 0.0625 rho)) lam)))
              (vector-set! b (+ (* j m) k) new)
              (do ((i 0 (+ i 1))) ((= i n))
                (vector-set! r (+ (* k n) i) (- (vector-ref r (+ (* k n) i)) (* (- new old) (vector-ref x (+ (* j n) i)))))))))))))

(define (show name v l) (display name) (do ((i 0 (+ i 1))) ((= i l)) (display " ") (display (vector-ref v i))) (newline))
(define (fill! v l a k) (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (* 0.5 (exact->inexact (- (remainder (* a (+ i k)) 9) 4))))))
(define (try n p)
  (let ((x (make-vector (* n p) 0.0)) (y (make-vector (* 2 n) 0.0)) (w (make-vector n 0.0)))
    (fill! x (* n p) 7 3) (fill! y (* 2 n) 4 2)
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (if (= (remainder i 3) 1) 0.25 1.0)))
    (do ((k 0 (+ k 1))) ((= k 8))
      (let ((r (vector-copy y)) (b (make-vector (* 2 p) 0.0)) (b0 (make-vector 2 0.0)))
        (vector-set! b 0 0.25)
        (cond ((= k 0) (backwards x r b 0.125 2 n p)) ((= k 1) (computed x r b 0.125 2 n p)) ((= k 2) (normed x r b 0.125 2 n p))
              ((= k 3) (centred x r b b0 0.125 2 n p)) ((= k 4) (first-free x r b 0.125 2 n p)) ((= k 5) (covariate x r b w b0 0.125 2 n p))
              ((= k 6) (targets x r b b0 0.125 2 n p 2)) (else (by-forms x r b 0.125 2 n p)))
        (display k) (show " b" b (* 2 p)) (show "  b0" b0 2) (show "  r" r (* 2 n))))))
(define (main) (try 7 3) (try 2 4) 0)
