;; The sums over lagged windows that --derive takes from tables have the digits of the loops.  In a table of a lag there is
;; nothing but the elements of the windows that are asked for, whatever stands elsewhere in the series, and a sum that is what is
;; left of much larger ones is made again as it is written.
;;[ja] --derive がラグの表から作る窓の積和が、ループで足したときと同じ桁を持つことの試験。表に入るのは窓の中の要素だけなので、系列のほかの
;;[ja] 場所に大きな値や NaN があっても影響を受けない。大きな数を引き合った残りになる和は、書かれたとおりに計算し直す。

;; the windows of N elements from each of P places
(define (lagged y g n p)
  (with-arrays ((y ((- (+ n p) 1))) (g (p p)))
    (range-for (j p)
      (range-for (k p)
        (array-set! g j k (array-sum (* (slice y j (+ j n)) (slice y k (+ k n)))))))
    0))
;; .. and of the same windows with those that start up to P later
(define (rolling y g n s p)
  (with-arrays ((y ((+ n (+ s p)))) (g (s p)))
    (range-for (j s)
      (range-for (h p)
        (array-set! g j h (array-sum (* (slice y j (+ j n)) (slice y (+ j h) (+ (+ j h) n)))))))
    0))

;; designs that nobody asks for but the sums: ELEMENT is the one at row I of column W
(define-macro (define-moments name element . more)
  `(define (,name y z g c n p ,@more)
     (let ((x (make-vector (* p n) 0.0)))
       (with-arrays ((y ((+ n (+ p 8)))) (z (n)) (x (p n)) (g (p p)) (c (p)))
         (range-for (w p) (range-for (i n) (array-set! x w i ,element)))
         (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row x j) (row x k))))))
         (range-for (j p) (array-set! c j (array-sum (* (row x j) z))))
         0))))
;; the mean of the W + 1 elements up to one, and from one on, with a window of its own or from running sums
(define-moments means-up-to (/ (array-sum (slice y (- (+ i p) w) (+ (+ i p) 1))) (+ w 1.0)))
(define-moments sums-from (array-sum (slice y i (+ (+ i w) 1))))
(define-moments means-by-sums (/ (- (vector-ref y (+ i p)) (vector-ref y (- (+ i p) (+ w 1)))) (+ w 1.0)))
;; windows of one length, and differences: to the first, at one distance, and at one that only the caller knows
(define-moments sums-of-four (array-sum (slice y (+ i w) (+ (+ i w) 4))))
(define-moments from-the-first (- (vector-ref y (+ i w)) (vector-ref y i)))
(define-moments to-the-first (- (vector-ref y i) (* 1.0 (vector-ref y (+ i w)))))
(define-moments steps (- (vector-ref y (+ (+ i w) 1)) (vector-ref y (+ i w))))
(define-moments apart (- (vector-ref y (+ (+ i w) h)) (vector-ref y (+ i w))) h)
;; the mean of few less the mean of many
(define-moments crossing (- (/ (array-sum (slice y i (+ i 2))) 2.0) (/ (array-sum (slice y i (+ (+ i w) 1))) (+ w 1.0))))

;; ---- the series ----
(define (small t) (- (* 0.25 (remainder (* t 7) 11)) 1.0))
(define (ordinary t) (+ 100.0 (small t)))
(define (high t) (+ 1073741824.0 (small t)))
(define (up-and-down t) (+ (if (even? t) 134217728.0 -134217728.0) (small t)))
(define (running t) (+ 1099511627776.0 (* 16.0 t) (small t)))
(define (behind-a-giant t) (if (= t 0) 1e18 (small t)))
(define (giant-inside t) (if (= t 30) 1e18 (small t)))
(define (behind-no-number t) (if (= t 0) +nan.0 (small t)))
(define (nothing t) 0.0)
(define (series f n) (let ((v (make-vector n 0.0))) (do ((t 0 (+ t 1))) ((= t n) v) (vector-set! v t (f t)))))

;; how many elements of V are no numbers, and the others, each, or from STEP to STEP
(define (show v n step)
  (let ((none 0))
    (do ((i 0 (+ i 1))) ((= i n)) (if (= (vector-ref v i) (vector-ref v i)) 0 (set! none (+ none 1))))
    (display none)
    (do ((i 0 (+ i step))) ((>= i n))
      (if (= (vector-ref v i) (vector-ref v i)) (begin (display " ") (display (vector-ref v i))) 0))
    (newline)))

(define (lags f n p step)
  (let ((y (series f (- (+ n p) 1))) (g (make-vector (* p p) 0.0)))
    (lagged y g n p)
    (show g (* p p) step)))
(define (rolls f n s p step)
  (let ((y (series f (+ n (+ s p)))) (g (make-vector (* s p) 0.0)))
    (rolling y g n s p)
    (show g (* s p) step)))
(define-macro (moments-of . names)
  `(begin
     ,@(map (lambda (name)
              `(begin
                 (display ,(symbol->string name)) (newline)
                 (,name y z g c n p ,@(if (eq? name 'apart) '(3) '()))
                 (show g (* p p) 1)
                 (show c p 1)))
            names)))
(define (moments f n p)
  (let ((y (series f (+ n (+ p 8)))) (z (series small n)) (g (make-vector (* p p) 0.0)) (c (make-vector p 0.0)))
    (moments-of means-up-to sums-from means-by-sums sums-of-four from-the-first to-the-first steps apart crossing)))

(define (main)
  ;; more rows than lags, and less, where the sums of a lag start more than once
  (lags behind-a-giant 64 4 1)
  (lags behind-no-number 64 4 1)
  (lags giant-inside 16 40 37)
  (lags ordinary 16 40 37)
  (rolls behind-a-giant 24 30 5 7)
  (rolls giant-inside 24 30 5 7)
  (rolls small 64 3 5 1)
  (moments ordinary 90 5)
  (moments high 90 5)
  (moments up-and-down 90 5)
  (moments running 90 5)
  (moments behind-a-giant 90 5)
  (moments behind-no-number 90 5)
  (moments nothing 90 5)
  (moments small 3 2)
  (moments small 0 3)
  0)
(main)
