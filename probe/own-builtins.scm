;; A program's own definition of a name the translator knows is the one
;; called: a top-level function, an inner one, a parameter, a named let.
;; Such a function goes by another spelling before anything reads the
;; program (own-functions-apart in rewrite-cxx.scm).
(define (map f n) (+ (f n) 100))
(define (error x) (* x 2))
;; one with an effect, which the builtin does not have
(define calls 0)
(define (max a b) (set! calls (+ calls 1)) (+ a b))
(define (total v n)
  (let ((m 0.0))
    (do ((i 0 (+ i 1))) ((= i n) m) (set! m (max m (vector-ref v i))))))
(define (even? n) (= n 3))
(define (vector-length v) 7)
(define (not x) (if x 5 6))
;; an inner one, and two that a lambda calls
(define (tenfold x) (define (abs y) (* y 10.0)) (abs x))
(define (take-last v n)
  (define (last v) (vector-ref v (- n 1)))
  (define (take a) (* 2 a))
  (let ((g (lambda (x) (+ (take x) (last v))))) (g 2)))
;; a parameter, and a function handed on under the builtin's name
(define (with-one min a) (min a 1))
(define (gcd a b) (- a b))
;; a loop
(define (steps n) (let round ((i 0) (s 0)) (if (= i n) s (round (+ i 1) (+ s i)))))
;; an inner one that is only handed on
(define (between a b) (define (max x y) (- y x)) (apart max a b))
(define (apart f a b) (f a b))
;; never called: the type of its result stays open
(define (twice g a) (g (g a)))
;; not called, the name is a variable like any other
(define (width min abs) (- abs min))
;; characters compared in a lambda, which has nothing to capture
(define (count-a s n)
  (let ((f (lambda (c) (if (char=? c #\a) 1 0))))
    (let loop ((i 0) (k 0)) (if (= i n) k (loop (+ i 1) (+ k (f (string-ref s i))))))))
(define (main)
  (display (map (lambda (x) (* x x)) 3)) (display " ") (display (error 21)) (newline)
  (display (total (vector 1.0 2.0 3.5) 3)) (display " ") (display calls) (newline)
  (display (if (even? 3) 1 0)) (display " ") (display (vector-length (vector 1 2))) (display " ") (display (not #t)) (newline)
  (display (tenfold -1.5)) (display " ") (display (take-last (vector 1 2 4) 3)) (newline)
  (display (with-one gcd 10)) (display " ") (display (steps 5)) (display " ") (display (width 3 10)) (display " ") (display (between 3 9)) (newline)
  (display (count-a "banana" 6)) (newline)
  0)
