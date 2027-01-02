;;; What rounding has made wrong in a table of the derivation stays in it, and is multiplied with it.  Descents in which there would be
;;; nothing else in the table in the end, if it were not made anew from the scratch now and then (growth-limit,
;;; rewrite-incremental.scm).  So the rounds are many here, and the numbers are no small integers.
;;[ja] 導出が保守する表に入った丸め誤差は、表に残り、表と一緒に定数倍される。ときどき作業配列から表を作り直さないと、最後には誤差しか残らない
;;[ja] 降下を集めた。だから周回数が多く、データも小さな整数ではない。

;; The direction that the rows of X have least of: the steps take off w what the rows have, and w, which gets shorter by that, is
;; given its length back after each round.  X has columns of zeros, and w has nothing there; an error in the
;; table of the products X w is as if it had.
;;[ja] 行列 x の行がいちばん含まない方向を求める。1 歩ごとに w から行の成分を引き、短くなった分を 1 周ごとに戻す。x には 0 だけの列があり、w の
;;[ja] そこの要素は 0 のままだが、積 x w の表に入った誤差は、そこに値があるのと同じ働きをする。
(define (of-length-1 x w eta rounds n p)
  (with-arrays ((x (n p)) (w (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (do ((i 0 (+ i 1))) ((= i n))
        (let ((m 0.0))
          (do ((j 0 (+ j 1))) ((= j p))
            (set! m (+ m (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (- (vector-ref w j) (* (* eta m) (vector-ref x (+ (* i p) j))))))))
      (let ((q 0.0))
        (do ((j 0 (+ j 1))) ((= j p))
          (set! q (+ q (* (vector-ref w j) (vector-ref w j)))))
        (let ((s (/ 1.0 (sqrt q))))
          (do ((j 0 (+ j 1))) ((= j p))
            (vector-set! w j (* s (vector-ref w j)))))))))

;; .. after each step, and by a division
;;[ja] 1 歩ごとに、割り算で戻す。
(define (by-steps x w eta rounds n p)
  (with-arrays ((x (n p)) (w (p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (i n)
        (let ((m (array-dot (row x i) w)))
          (array-dec! w (scale (* eta m) (row x i))))
        (let ((l (sqrt (array-dot w w))))
          (array-div! w l))))))

;; .. by a vector of the function's own, which nobody sees in the end: what is left of the length after a round
;;[ja] ベクトルは関数自身のもので、最後にだれも読まない。結果は、1 周で長さが何倍になるか。
(define (left-of-it x u eta rounds n p)
  (let ((w (make-vector p 0.0)) (l 1.0))
    (with-arrays ((x (n p)) (w (p)) (u (p)))
      (array-set! w u)
      (do ((t 0 (+ t 1))) ((= t rounds))
        (array-div! w l)
        (range-for (i n)
          (let ((m (array-dot (row x i) w)))
            (array-dec! w (scale (* eta m) (row x i)))))
        (set! l (sqrt (array-dot w w)))))
    l))

;; .. k of them, the rows of w, by a number of its own for each, which is known: no length is asked for
;;[ja] w の k 本の行それぞれを、分かっている数で伸ばす。長さは求めない。
(define (rows-by-numbers x w f eta rounds k n p)
  (with-arrays ((x (n p)) (w (k p)) (f (k)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (c k)
        (range-for (i n)
          (let ((m (array-dot (row x i) (row w c))))
            (row-dec! w c (scale (* eta m) (row x i)))))
        (row-mul! w c (vector-ref f c))))))

;; .. and all of them by one
;;[ja] k 本とも同じ数で伸ばす。
(define (all-by-one x w s eta rounds k n p)
  (with-arrays ((x (n p)) (w (k p)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (c k)
        (range-for (i n)
          (let ((m (array-dot (row x i) (row w c))))
            (row-dec! w c (scale (* eta m) (row x i))))))
      (array-mul! w s))))

;; Least squares with a solution that leaves nothing: the residual goes to 0.  Its length after each round is what the caller
;; gets, and by weights, some of them less than 0.
;;[ja] 残差が 0 になる解のある最小二乗。呼び出し元には、各周のあとの残差の長さと、重み(負のものもある)を付けた 2 乗和を渡す。
(define (to-nothing x r b v len sum rounds n p)
  (with-arrays ((x (p n)) (r (n)) (b (p)) (v (n)) (len (rounds)) (sum (rounds)))
    (do ((t 0 (+ t 1))) ((= t rounds))
      (range-for (j p)
        (let ((d (/ (array-dot (row x j) r) (array-dot (row x j) (row x j)))))
          (vector-set! b j (+ (vector-ref b j) d))
          (array-dec! r (scale d (row x j)))))
      (vector-set! len t (sqrt (array-dot r r)))
      (vector-set! sum t (array-sum (* v r r))))))

;; .. and what ends the rounds
;;[ja] 残差の長さで周回を終える。
(define (rounds-to x r b tol rounds n p)
  (let ((count 0) (l 1.0))
    (with-arrays ((x (p n)) (r (n)) (b (p)))
      (do ((t 0 (+ t 1))) ((or (= t rounds) (< l tol)))
        (set! count (+ count 1))
        (range-for (j p)
          (let ((d (/ (array-dot (row x j) r) (array-dot (row x j) (row x j)))))
            (vector-set! b j (+ (vector-ref b j) d))
            (array-dec! r (scale d (row x j)))))
        (set! l (sqrt (array-dot r r)))))
    count))

(define (show v n)
  (do ((i 0 (+ i 1))) ((= i n)) (display (vector-ref v i)) (display " "))
  (newline))
;; n rows of p numbers, those behind the first q all 0; and a vector of that kind
(define (start! x w n p q)
  (do ((i 0 (+ i 1))) ((= i n))
    (do ((j 0 (+ j 1))) ((= j p))
      (vector-set! x (+ (* i p) j) (if (< j q) (sin (* 1.7 (+ i 1) (+ j (* 2 i) 3))) 0.0))))
  (do ((j 0 (+ j 1))) ((= j p)) (vector-set! w j (if (< j q) (cos (* 1.0 j)) 0.0))))
(define (directions n p q rounds)
  (let ((x (make-vector (* n p) 0.0)) (w (make-vector p 0.0)) (k (make-vector (* 2 p) 0.0)) (f (make-vector 2 0.0)) (l 1.0))
    (define (both!)
      (do ((j 0 (+ j 1))) ((= j p)) (vector-set! k j (vector-ref w j)) (vector-set! k (+ p j) (* 0.5 (vector-ref w j)))))
    (start! x w n p q)
    (of-length-1 x w 0.0625 rounds n p) (show w p)
    (start! x w n p q)
    (by-steps x w 0.0625 rounds n p) (show w p)
    (start! x w n p q)
    (set! l (left-of-it x w 0.0625 rounds n p)) (display l) (newline)
    (both!) (vector-set! f 0 (/ 1.0 l)) (vector-set! f 1 (/ 1.0 l))
    (rows-by-numbers x k f 0.0625 rounds 2 n p) (show k (* 2 p))
    (both!)
    (all-by-one x k (/ 1.0 l) 0.0625 rounds 2 n p) (show k (* 2 p))))
(define (to-zero n p)
  (let ((x (make-vector (* p n) 0.0)) (r (make-vector n 0.0)) (b (make-vector p 0.0)) (v (make-vector n 1.0)) (len (make-vector 30 0.0)) (sum (make-vector 30 0.0)))
    (define (again!)
      (start! x r p n n)
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! v i (- (* 0.75 (remainder i 3)) 0.5))
        (vector-set! r i 0.0)
        (do ((j 0 (+ j 1))) ((= j p))
          (vector-set! r i (+ (vector-ref r i) (* (+ 1.0 j) (vector-ref x (+ (* j n) i)))))))
      (do ((j 0 (+ j 1))) ((= j p)) (vector-set! b j 0.0)))
    (again!)
    (to-nothing x r b v len sum 30 n p) (show len 11) (show sum 11) (show b p)
    (do ((t 11 (+ t 1))) ((= t 30)) (display (if (< (vector-ref len t) 1e-9) 1 0)))
    (newline)
    (again!) (display (rounds-to x r b 1e-7 1000 n p)) (newline)
    (again!) (display (rounds-to x r b 1e-9 1000 n p)) (newline) (show b p)))
(define (main)
  (directions 6 8 3 20)
  (directions 6 8 3 400)
  (directions 7 4 3 60)
  (to-zero 12 3)
  (to-zero 3 5))
(main)
