;;; Sums over windows and boxes, from a table of running sums (rewrite-rangefold.scm), of arrays with a NaN, an infinity or
;;; numbers beside which the others are nothing.  A running sum behind one of these knows nothing of an ordinary window
;;; any more, which the loops would add up without coming near it: there the loops have to.
;;[ja] NaN、無限大、ほかに比べてけた違いに大きい数の混ざった配列で、窓や箱の和を累積和の表から求める。そういう数の後ろでは、累積和に
;;[ja] ふつうの数の桁が残っていない。窓そのものにその数が入っていなくても、表からは正しい和が出ないので、ループで足さなければならない。
(define (windows y s n w)
  (do ((i 0 (+ i 1))) ((> (+ i w) n))
    (vector-set! s i (for/sum ((x (in-vector y i (+ i w)))) x))))

(define (boxes m s n w)
  (do ((i 0 (+ i 1))) ((> (+ i w) n))
    (do ((j 0 (+ j 1))) ((> (+ j w) n))
      (vector-set! s (+ (* i n) j) (for*/sum ((row (in-vector m i (+ i w))) (x (in-vector row j (+ j w)))) x)))))

(define (cubes t s n w)
  (do ((i 0 (+ i 1))) ((> (+ i w) n))
    (do ((j 0 (+ j 1))) ((> (+ j w) n))
      (do ((k 0 (+ k 1))) ((> (+ k w) n))
        (vector-set! s (+ (* (+ (* i n) j) n) k)
                     (for*/sum ((m (in-vector t i (+ i w))) (row (in-vector m j (+ j w))) (x (in-vector row k (+ k w)))) x))))))

;; two sums at a time: one may have its digits where the other has not
;;[ja] 2 つの和を一緒に求める。片方だけ桁がなくなることもある。
(define (v+ a b)
  (vector (+ (vector-ref a 0) (vector-ref b 0)) (+ (vector-ref a 1) (vector-ref b 1))))
(define (pairs ps sums n w)
  (do ((i 0 (+ i 1))) ((> (+ i w) n))
    (vector-set! sums i (for/sum+ #:zero (vector 0.0 0.0) #:add v+ ((x (in-vector ps i (+ i w)))) x))))

(define (show s n)
  (do ((i 0 (+ i 1))) ((= i n)) (display (vector-ref s i)) (display " "))
  (newline))
(define (tenth i) (* 0.125 (+ 1 (remainder (* 3 i) 5))))

;; A and B at the places P and Q of a vector, and of the last axis, or of the others, of the arrays of arrays, which are as they were after that
;;[ja] 2 つの数を、ベクタの p 番目と q 番目に、行列などでは最後の軸の向きと、ほかの軸の向きに並べて置く。終わったら元に戻す。
(define (with-numbers a b p q)
  (let ((y (make-vector 40 0.0)) (ps (make-vector 40 (vector 0.0 0.0))) (s (make-vector 40 0.0)) (sums (make-vector 40 (vector 0.0 0.0))))
    (do ((i 0 (+ i 1))) ((= i 40))
      (vector-set! y i (tenth i))
      (vector-set! ps i (vector (tenth i) (* 2.0 (tenth i)))))
    (vector-set! y p a) (vector-set! y q b)
    (windows y s 40 10) (show s 31)
    (vector-set! ps p (vector a 1.0)) (vector-set! ps q (vector 1.0 b))
    (pairs ps sums 40 10)
    (do ((i 0 (+ i 1))) ((= i 31)) (vector-set! s i (vector-ref (vector-ref sums i) 0))) (show s 31)
    (do ((i 0 (+ i 1))) ((= i 31)) (vector-set! s i (vector-ref (vector-ref sums i) 1))) (show s 31)))
(define (in-rows a b)
  (let ((m (make-vector 12 (make-vector 12 0.0))) (s (make-vector 144 0.0)))
    (do ((i 0 (+ i 1))) ((= i 12))
      (vector-set! m i (make-vector 12 0.0))
      (do ((j 0 (+ j 1))) ((= j 12)) (vector-set! (vector-ref m i) j (tenth (+ i j)))))
    (vector-set! (vector-ref m 4) 4 a) (vector-set! (vector-ref m 4) 5 b)
    (boxes m s 12 6) (show s 84)
    (vector-set! (vector-ref m 4) 5 0.5) (vector-set! (vector-ref m 5) 4 b)
    (boxes m s 12 6) (show s 84)))
(define (in-planes a b)
  (let ((t (make-vector 10 (make-vector 10 (make-vector 10 0.0)))) (s (make-vector 1000 0.0)))
    (do ((i 0 (+ i 1))) ((= i 10))
      (vector-set! t i (make-vector 10 (make-vector 10 0.0)))
      (do ((j 0 (+ j 1))) ((= j 10))
        (vector-set! (vector-ref t i) j (make-vector 10 0.0))
        (do ((k 0 (+ k 1))) ((= k 10)) (vector-set! (vector-ref (vector-ref t i) j) k (tenth (+ i (+ j k)))))))
    (vector-set! (vector-ref (vector-ref t 3) 3) 3 a) (vector-set! (vector-ref (vector-ref t 4) 3) 3 b)
    (cubes t s 10 5) (show s 60) (show s 600)))

(define (main)
  (let ((nan (/ 0.0 0.0)) (inf (/ 1.0 0.0)))
    (with-numbers 0.25 0.5 11 12)
    (with-numbers nan 0.5 11 12)
    (with-numbers 0.25 (- inf) 11 12)
    (with-numbers 1e18 0.5 11 12)
    (with-numbers 1e18 -1e18 11 12)
    (with-numbers 1e308 1e308 11 25)
    (in-rows nan 0.5) (in-rows inf (- inf)) (in-rows 1e18 -1e18) (in-rows 1e308 1e308)
    (in-planes nan 0.5) (in-planes 1e18 -1e18)))
(main)
