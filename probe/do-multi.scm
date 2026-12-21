;; do-multi, a do with more than one variable: variables of two types,
;; a step that reads another variable (Scheme steps them all from the
;; old values: the Fibonacci pair, a swap), a variable without a step,
;; an init that reads the outer variable of the same name, the loop in
;; a function's tail with its result, and one nested in another.
(define (powers n)
  (let ((acc 0))
    (do ((j 0 (+ j 1)) (s 1 (* s 2))) ((= j n))
      (set! acc (+ acc s)))
    acc))

(define (fill v n)
  (do ((j 0 (+ j 1)) (s 1.5 (* s 2.0))) ((= j n))
    (vector-set! v j s)))

(define (fib n)
  (do ((i 0 (+ i 1)) (a 0 b) (b 1 (+ a b))) ((= i n) a)))

(define (swaps n)
  (let ((r 0))
    (do ((i 0 (+ i 1)) (a 1 b) (b 2 a)) ((= i n))
      (set! r (+ (* 10 r) a)))
    r))

(define (fixed n)
  (let ((r 0))
    (do ((i 0 (+ i 1)) (k 7)) ((= i n))
      (set! r (+ r k)))
    r))

(define (outer-name n)
  (let ((j 5) (r 0))
    (do ((j 0 (+ j 1)) (s j (+ s 1))) ((= j n))
      (set! r (+ r s)))
    r))

(define (nested n)
  (let ((r 0))
    (do ((i 0 (+ i 1)) (w 1 (* w 3))) ((= i n))
      (do ((j 0 (+ j 1)) (u w (+ u i))) ((= j n))
        (set! r (+ r u))))
    r))

(define (main)
  (let ((v (make-vector 4 0.0)))
    (fill v 4)
    (display (powers 5)) (newline)
    (display (vector-ref v 3)) (newline)
    (display (fib 20)) (newline)
    (display (swaps 5)) (newline)
    (display (fixed 4)) (newline)
    (display (outer-name 3)) (newline)
    (display (nested 4)) (newline)
    0))
