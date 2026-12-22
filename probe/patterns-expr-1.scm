;; Small programs, one form each: arithmetic, conditions, local functions and loops.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; abs-sqrt
(define (abs-sqrt-f x) (+ (abs x) (sqrt (* x x)) (abs (- x))))
(define (abs-sqrt-main)
  (display (abs-sqrt-f -3)) (newline)
  (display (abs-sqrt-f 2.5)) (newline)
  0)

;; and-or-val
(define (and-or-val-f a b) (if (or (and (> a 0) (< b 0)) (and (< a 0) (> b 0))) 1 0))
(define (and-or-val-g a b) (if (and (not (= b 0)) (> (quotient a b) 2)) 1 0))
(define (and-or-val-main)
  (display (and-or-val-f 1 -1)) (newline)
  (display (and-or-val-f 1 1)) (newline)
  (display (and-or-val-g 9 0)) (newline)
  (display (and-or-val-g 9 2)) (newline)
  0)

;; begin-val
(define (begin-val-f x) (let ((r 0)) (+ (begin (set! r (+ x 1)) r) (begin (set! r (* r 2)) r))))
(define (begin-val-main)
  (display (begin-val-f 4)) (newline)
  0)

;; bigmul
(define (bigmul-f n) (do ((i 1 (+ i 1)) (p 1 (* p i))) ((> i n) p)))
(define (bigmul-main)
  (display (bigmul-f 20)) (newline)
  0)

;; bool-display
(define (bool-display-f x) (> x 3))
(define (bool-display-main)
  (display (bool-display-f 5)) (newline)
  (display (bool-display-f 1)) (newline)
  (display (not (bool-display-f 5))) (newline)
  0)

;; bubble
(define (bubble-sort! v n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j (- n i 1))) (if (> (vector-ref v j) (vector-ref v (+ j 1))) (let ((t (vector-ref v j))) (vector-set! v j (vector-ref v (+ j 1))) (vector-set! v (+ j 1) t))))))
(define (bubble-f) (let ((v (vector 5 2 9 1 7 3))) (bubble-sort! v 6) (do ((i 0 (+ i 1)) (s 0 (+ (* 10 s) (vector-ref v i)))) ((= i 6) s))))
(define (bubble-main)
  (display (bubble-f)) (newline)
  0)

;; case1
(define (case1-f x) (case x ((1 2 3) 10) ((4) 20) (else 30)))
(define (case1-main)
  (display (+ (case1-f 2) (case1-f 4) (case1-f 9))) (newline)
  0)

;; cond-val
(define (cond-val-sgn x) (cond ((> x 0) 1) ((< x 0) -1) (else 0)))
(define (cond-val-f x) (+ 10 (cond ((> x 5) (* x 2)) ((> x 2) (cond-val-sgn (- x 4))) (else (- x)))))
(define (cond-val-main)
  (display (cond-val-f 7)) (newline)
  (display (cond-val-f 3)) (newline)
  (display (cond-val-f 1)) (newline)
  0)

;; do-2d
(define (do-2d-f n) (let ((m (make-vector (* n n) 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! m (+ (* i n) j) (* (+ i 1) (- j i))))) (do ((k 0 (+ k 1))) ((= k (* n n))) (set! s (+ s (* k (vector-ref m k))))) s))
(define (do-2d-main)
  (display (do-2d-f 5)) (newline)
  0)

;; do-and-test
(define (do-and-test-f v n x) (do ((i 0 (+ i 1))) ((or (= i n) (= (vector-ref v i) x)) i)))
(define (do-and-test-main)
  (display (let ((v (vector 4 8 15 16 23 42))) (+ (* 10 (do-and-test-f v 6 16)) (do-and-test-f v 6 99)))) (newline)
  0)

;; do-cond-body
(define (do-cond-body-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (cond ((= (modulo i 3) 0) (set! r (+ r 1))) ((= (modulo i 3) 1) (set! r (+ r 10))) (else (set! r (+ r 100))))) r))
(define (do-cond-body-main)
  (display (do-cond-body-f 10)) (newline)
  0)

;; do-down
(define (do-down-f n) (let ((r 0)) (do ((i (- n 1) (- i 1))) ((< i 0)) (set! r (+ (* r 2) i))) r))
(define (do-down-main)
  (display (do-down-f 6)) (newline)
  0)

;; do-float
(define (do-float-f n) (let ((r 0.0)) (do ((x 0.0 (+ x 0.25))) ((>= x n)) (set! r (+ r (* x x)))) r))
(define (do-float-main)
  (display (do-float-f 3.0)) (newline)
  0)

;; do-if-body
(define (do-if-body-f n) (let ((e 0) (o 0)) (do ((i 0 (+ i 1))) ((= i n)) (if (even? i) (set! e (+ e i)) (set! o (+ o i)))) (- (* 100 e) o)))
(define (do-if-body-main)
  (display (do-if-body-f 11)) (newline)
  0)

;; do-inner-bound
(define (do-inner-bound-f n) (let ((r 0)) (do ((i 1 (+ i 1))) ((> i n)) (do ((j 0 (+ j i))) ((>= j (* i i))) (set! r (+ r j)))) r))
(define (do-inner-bound-main)
  (display (do-inner-bound-f 9)) (newline)
  0)

;; do-nostep
(define (do-nostep-f n) (let ((r 0)) (do ((i 0)) ((>= i n)) (set! r (+ r i)) (set! i (+ i 2))) r))
(define (do-nostep-main)
  (display (do-nostep-f 9)) (newline)
  0)

;; do-novars
(define (do-novars-f n) (let ((i 0) (r 1)) (do () ((>= i n)) (set! r (* r 2)) (set! i (+ i 1))) r))
(define (do-novars-main)
  (display (do-novars-f 10)) (newline)
  0)

;; do-step2
(define (do-step2-f n) (let ((r 0)) (do ((i 0 (+ i 3))) ((>= i n)) (set! r (+ r i))) r))
(define (do-step2-main)
  (display (do-step2-f 20)) (newline)
  0)

;; do-testfirst
(define (do-testfirst-f n) (do ((i 0 (+ i 1)) (s 100 (+ s i))) ((>= i n) (+ s i))))
(define (do-testfirst-main)
  (display (do-testfirst-f 0)) (newline)
  (display (do-testfirst-f 5)) (newline)
  0)

;; do-tri
(define (do-tri-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j i (+ j 1))) ((= j n)) (do ((k j (+ k 1))) ((= k n)) (set! r (+ r (* i j) k))))) r))
(define (do-tri-main)
  (display (do-tri-f 7)) (newline)
  0)

;; do-vec-acc
(define (do-vec-acc-f v n) (do ((i 0 (+ i 1)) (mx (vector-ref v 0) (if (> (vector-ref v i) mx) (vector-ref v i) mx)) (mi 0 (if (> (vector-ref v i) mx) i mi))) ((= i n) (+ (* 100 mi) mx))))
(define (do-vec-acc-main)
  (display (do-vec-acc-f (vector 3 9 2 9 11 5) 6)) (newline)
  0)

;; do-when
(define (do-when-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (when (> i 3) (set! r (+ r i)) (set! r (* r 2))) (unless (> i 3) (set! r (+ r 1)))) r))
(define (do-when-main)
  (display (do-when-f 8)) (newline)
  0)

;; do-zero
(define (do-zero-f n) (let ((r 7)) (do ((i 0 (+ i 1))) ((>= i n)) (set! r (+ r i))) r))
(define (do-zero-main)
  (display (do-zero-f 0)) (newline)
  (display (do-zero-f -3)) (newline)
  (display (do-zero-f 4)) (newline)
  0)

;; exact-conv
(define (exact-conv-f x) (inexact->exact (floor (* x 3.7))))
(define (exact-conv-g n) (exact->inexact (* n n)))
(define (exact-conv-main)
  (display (exact-conv-f 4)) (newline)
  (display (exact-conv-g 7)) (newline)
  0)

;; expt1
(define (expt1-f a b) (expt a b))
(define (expt1-main)
  (display (expt1-f 2 10)) (newline)
  (display (expt1-f 2.0 0.5)) (newline)
  (display (expt1-f 3 0)) (newline)
  (display (expt1-f 2.0 -2)) (newline)
  0)

;; float-print
(define (float-print-f x) (/ x 3.0))
(define (float-print-main)
  (display (float-print-f 1.0)) (newline)
  (display (float-print-f 6.0)) (newline)
  (display (float-print-f 1e10)) (newline)
  (display (float-print-f 1e-7)) (newline)
  (display (* 1.0 100000000)) (newline)
  0)

;; floor-trunc
(define (floor-trunc-f x) (+ (* 100 (floor x)) (* 10 (ceiling x)) (truncate x)))
(define (floor-trunc-main)
  (display (floor-trunc-f 2.7)) (newline)
  (display (floor-trunc-f -2.7)) (newline)
  0)

;; global-var
(define global-var-k 10)
(define global-var-total 0)
(define (global-var-f n) (do ((i 0 (+ i 1))) ((= i n)) (set! global-var-total (+ global-var-total (* global-var-k i)))) global-var-total)
(define (global-var-main)
  (display (global-var-f 4)) (newline)
  (display (global-var-f 2)) (newline)
  0)

;; if-mixed
(define (if-mixed-f x) (* 2 (if (> x 0) 1 2.5)))
(define (if-mixed-main)
  (display (if-mixed-f 1)) (newline)
  (display (if-mixed-f -1)) (newline)
  0)

;; inner-define
(define (inner-define-f x) (define y (* x 2)) (define (g z) (+ z y)) (g (g x)))
(define (inner-define-main)
  (display (inner-define-f 5)) (newline)
  0)

;; int-div
(define (int-div-f a b) (/ a b))
(define (int-div-main)
  (display (int-div-f 7.0 2)) (newline)
  (display (int-div-f 9 3)) (newline)
  (display (exact->inexact (int-div-f 7 2))) (newline)
  0)

;; lambda-arg
(define (lambda-arg-apply2 g x) (g (g x)))
(define (lambda-arg-f x) (lambda-arg-apply2 (lambda (y) (* y 3)) x))
(define (lambda-arg-main)
  (display (lambda-arg-f 2)) (newline)
  0)

;; lambda-cap
(define (lambda-cap-f n) (let ((k 3)) (let ((add (lambda (x) (+ x k)))) (do ((i 0 (+ i 1)) (s 0 (+ s (add i)))) ((= i n) s)))))
(define (lambda-cap-main)
  (display (lambda-cap-f 5)) (newline)
  0)

(define (main)
  (display "abs-sqrt") (newline)
  (abs-sqrt-main)
  (display "and-or-val") (newline)
  (and-or-val-main)
  (display "begin-val") (newline)
  (begin-val-main)
  (display "bigmul") (newline)
  (bigmul-main)
  (display "bool-display") (newline)
  (bool-display-main)
  (display "bubble") (newline)
  (bubble-main)
  (display "case1") (newline)
  (case1-main)
  (display "cond-val") (newline)
  (cond-val-main)
  (display "do-2d") (newline)
  (do-2d-main)
  (display "do-and-test") (newline)
  (do-and-test-main)
  (display "do-cond-body") (newline)
  (do-cond-body-main)
  (display "do-down") (newline)
  (do-down-main)
  (display "do-float") (newline)
  (do-float-main)
  (display "do-if-body") (newline)
  (do-if-body-main)
  (display "do-inner-bound") (newline)
  (do-inner-bound-main)
  (display "do-nostep") (newline)
  (do-nostep-main)
  (display "do-novars") (newline)
  (do-novars-main)
  (display "do-step2") (newline)
  (do-step2-main)
  (display "do-testfirst") (newline)
  (do-testfirst-main)
  (display "do-tri") (newline)
  (do-tri-main)
  (display "do-vec-acc") (newline)
  (do-vec-acc-main)
  (display "do-when") (newline)
  (do-when-main)
  (display "do-zero") (newline)
  (do-zero-main)
  (display "exact-conv") (newline)
  (exact-conv-main)
  (display "expt1") (newline)
  (expt1-main)
  (display "float-print") (newline)
  (float-print-main)
  (display "floor-trunc") (newline)
  (floor-trunc-main)
  (display "global-var") (newline)
  (global-var-main)
  (display "if-mixed") (newline)
  (if-mixed-main)
  (display "inner-define") (newline)
  (inner-define-main)
  (display "int-div") (newline)
  (int-div-main)
  (display "lambda-arg") (newline)
  (lambda-arg-main)
  (display "lambda-cap") (newline)
  (lambda-cap-main)
  0)
