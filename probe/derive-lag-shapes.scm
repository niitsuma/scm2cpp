;; Designs of a series that --derive takes the moments of from a table for each lag, and some that it may not.
;; An element may be made of several places of the series, as long as they move together; a window may grow with a coordinate, or
;; reach to the end of the series.
;;[ja] --derive がラグごとの表から積率を作る、系列の設計行列のいろいろな形と、そうしてはいけない形。要素は系列の数か所から作られていてもよい
;;[ja] (一緒に動くなら)。窓は、座標とともに伸びても、系列の端まで届いてもよい。

(define-macro (define-design name element)
  `(define (,name y z g n p mean)
     (let ((x (make-vector (* p n) 0.0)))
       (with-arrays ((y ((+ n (+ p 8)))) (z ((+ n (+ p 8)))) (x (p n)) (g (p p)))
         (range-for (w p) (range-for (i n) (array-set! x w i ,element)))
         (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row x j) (row x k))))))
         0))))
(define-design off-the-mean (- (vector-ref y (+ i w)) mean))
(define-design squares (* (vector-ref y (+ i w)) (vector-ref y (+ w i))))
(define-design of-two-series (+ (* 0.5 (vector-ref y (+ i w))) (/ (vector-ref z (+ (+ i w) 3)) 2.0)))
(define-design short-and-long (- (/ (array-sum (slice y (+ i w) (+ (+ i w) 2))) 2.0) (/ (array-sum (slice y (+ i w) (+ (+ i w) 4))) 4.0)))
(define-design of-two-places (* (vector-ref y (+ i w)) (vector-ref z i)))	; these do not move together

;; the moments of all rows up to one, for each of them
(define (growing y g n p)
  (with-arrays ((y ((+ n (+ p 8)))) (g (n p)))
    (range-for (e n) (range-for (k p) (array-set! g e k (array-sum (* (slice y 0 (+ e 1)) (slice y k (+ k (+ e 1))))))))
    0))
;; .. and of as many as the series has
(define (to-the-end y g n p)
  (with-arrays ((y (n)) (g (p p)))
    (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (slice y j (- n k)) (slice y k (- n j)))))))
    0))

;; what is taken off is made by the first element, or for each: no vector of it can be made before
(define (off-the-corner y g n p)
  (with-arrays ((y ((+ n p))) (g (p p)))
    (range-for (j p) (range-for (k p)
      (array-set! g j k (array-sum (* (- (slice y j (+ j n)) (array-ref g 0 0)) (- (slice y k (+ k n)) (array-ref g 0 0)))))))
    0))
(define (off-a-number y g n p)
  (with-arrays ((y ((+ n p))) (g (p p)))
    (range-for (j p) (range-for (k p)
      (array-set! g j k (let ((b (+ j k))) (array-sum (* (- (slice y j (+ j n)) b) (- (slice y k (+ k n)) b)))))))
    0))
;; .. or is another one each time round
(define (off-the-last y g n p)
  (with-arrays ((y ((+ n p))) (g (p p)))
    (let ((m 0.5))
      (range-for (r 3)
        (set! m (+ m (* 0.25 r)))
        (range-for (j p) (range-for (k p)
          (array-set! g j k (+ (* 0.5 (array-ref g j k)) (array-sum (* (- (slice y j (+ j n)) m) (- (slice y k (+ k n)) m)))))))))
    0))

(define (series n k) (let ((v (make-vector n 0.0))) (do ((t 0 (+ t 1))) ((= t n) v) (vector-set! v t (- (* 0.25 (remainder (* t k) 11)) 1.0)))))
(define (show g n step) (do ((i 0 (+ i step))) ((>= i n)) (display (vector-ref g i)) (display " ")) (newline))
(define-macro (each name call size step) `(begin (display ,(symbol->string name)) (newline) ,call (show g ,size ,step)))
(define-macro (designs . names) `(begin ,@(map (lambda (f) `(each ,f (,f y z g n p 0.25) (* p p) 1)) names)))
(define (try n p step)
  (let ((y (series (+ n (+ p 8)) 7)) (z (series (+ n (+ p 8)) 5)) (g (make-vector (* p (+ n p)) 1.0)))
    (designs off-the-mean squares of-two-series short-and-long of-two-places)
    (each growing (growing y g n p) (* n p) step)
    (each to-the-end (to-the-end y g n p) (* p p) 1)
    (each off-the-corner (off-the-corner y g n p) (* p p) 1)
    (each off-a-number (off-a-number y g n p) (* p p) 1)
    (each off-the-last (off-the-last y g n p) (* p p) 1)
    0))
(define (main)
  (try 80 6 29)
  (try 3 2 1)		; too small for tables
  (try 1 3 1)
  0)
(main)
