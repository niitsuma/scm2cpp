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
;; names of the C++ libraries: a call is looked for in the namespace of the
;; vector's or the list's type as well, where there is one of that name
(define (insert t i k) (vector-set! (car t) i k) (+ k (vector-ref (cadr t) 0)))
(define (data v) (+ 1 (vector-ref v 0)))
(define (end v) (vector-ref v 2))
(define (invoke f a) (+ a (f a)))
(define (front t) (+ (car t) (cadr t)))
(define (count l k) (if (null? l) k (count (cdr l) (+ k (car l)))))
(define (swap a b) (vector-set! a 0 (vector-ref b 1)) (vector-ref b 0))
;; ... of vectors of two element types: a template
(define (fill v w k) (vector-set! v k (vector-ref w 0)) (+ (end v) (vector-ref v 1)))
;; ... and of C, functions and variables of the top level, one the value of a
;; loop: close was the one that takes a file, assert, NAN and M_PI_2 are macros
(define gamma 0.5)
(define M_PI_2 1.5)
(define index (vector 3 1 2))
(define remainder-of (let y1 ((i 0)) (if (< (* i i) 10) (y1 (+ i 1)) i)))
(define (random k) (vector-ref index k))
(define (close k) (+ k 1))
(define (mean v) (/ (+ (vector-ref v 0) (vector-ref v 1) (vector-ref v 2)) 3))
(define (std v) (let ((m (mean v)) (d (lambda (x) (* x x)))) (sqrt (/ (+ (d (- (vector-ref v 0) m)) (d (- (vector-ref v 1) m)) (d (- (vector-ref v 2) m))) 3))))
(define (assert ok k) (if ok k (- k)))
;; ... a local that has the name of what its value is written with in C++
(define (angle y x) (let ((atan2 (atan y x)) (pow (expt x 2.0))) (+ (* 4 atan2) pow)))
;; ... the functions in a variable's value, too; of a loop y, a second y, y1 would be one of C's
(define found-at (let y ((i 0)) (if (= i 3) -1 (if (= (vector-ref index i) 2) i (y (+ i 1))))))
(define sum-of (letrec ((j1 (lambda (i) (if (= i 3) 0 (+ (vector-ref index i) (j1 (+ i 1))))))) (j1 0)))
(define (by-twos f x) (f (f x)))
(define (libraries)
  (let ((t (list (vector 1 2 3) (vector 7))) (a (vector 1.5 2.5 3.5)) (b (vector 4.5 5.5 6.5)) (i (vector 1 2 3)) (j (vector 5 6 7)))
    (display (insert t 0 4)) (display " ") (display (vector-ref (car t) 0)) (display " ") (display (data a)) (display " ") (display (end b)) (display " ")
    (display (invoke (lambda (x) (* 2 x)) 4)) (display " ") (display (front (list 1 2.5))) (display " ") (display (count (list 1 2 3) 0)) (display " ")
    (display (swap a b)) (display " ") (display (vector-ref a 0)) (display " ") (display (fill a b 1)) (display " ") (display (fill i j 1)) (newline)
    (vector-set! index 0 5) (set! gamma (* gamma 2.5)) (display gamma) (display " ") (display (random 0)) (display " ") (display remainder-of) (display " ")
    (display (close 3)) (display " ") (display (by-twos close 3)) (display " ") (display (assert (> gamma 1.0) (close 5))) (display " ")
    (display (let ((NAN 2) (std (std (vector 1.0 4.0 7.0)))) (* NAN std std))) (display " ") (display (angle 0.0 1.5)) (display " ") (display found-at) (display " ") (display sum-of) (display " ") (display (* 4 M_PI_2)) (newline)))
(define (main)
  (display (map (lambda (x) (* x x)) 3)) (display " ") (display (error 21)) (newline)
  (display (total (vector 1.0 2.0 3.5) 3)) (display " ") (display calls) (newline)
  (display (if (even? 3) 1 0)) (display " ") (display (vector-length (vector 1 2))) (display " ") (display (not #t)) (newline)
  (display (tenfold -1.5)) (display " ") (display (take-last (vector 1 2 4) 3)) (newline)
  (display (with-one gcd 10)) (display " ") (display (steps 5)) (display " ") (display (width 3 10)) (display " ") (display (between 3 9)) (newline)
  (display (count-a "banana" 6)) (newline)
  (libraries)
  0)
