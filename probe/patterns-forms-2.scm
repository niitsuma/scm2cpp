;; Small programs, one form each: let forms, tail calls, accumulators, conversions.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; number-fmt
(define (number-fmt-f x) x)
(define (number-fmt-main)
  (display (number-fmt-f 0.1)) (newline)
  (display (number-fmt-f 100.0)) (newline)
  (display (number-fmt-f 1.5e300)) (newline)
  (display (number-fmt-f 123456789.125)) (newline)
  (display (number-fmt-f 0.000001)) (newline)
  (display (number-fmt-f -0.0)) (newline)
  0)

;; or-val
(define (or-val-f a b) (or (> a 3) (> b 3)))
(define (or-val-g a b) (and (> a 3) (> b 3)))
(define (or-val-main)
  (display (if (or-val-f 1 5) 1 0)) (newline)
  (display (if (or-val-f 1 1) 1 0)) (newline)
  (display (if (or-val-g 5 5) 1 0)) (newline)
  (display (if (or-val-g 5 1) 1 0)) (newline)
  0)

;; quot-neg2
(define (quot-neg2-f a b) (quotient a b))
(define (quot-neg2-g a b) (remainder a b))
(define (quot-neg2-main)
  (display (quot-neg2-f -17 5)) (newline)
  (display (quot-neg2-f 17 -5)) (newline)
  (display (quot-neg2-g -17 5)) (newline)
  (display (quot-neg2-g 17 -5)) (newline)
  0)

;; round-f
(define (round-f-f x) (round x))
(define (round-f-main)
  (display (round-f-f 0.5)) (newline)
  (display (round-f-f 1.5)) (newline)
  (display (round-f-f 2.5)) (newline)
  (display (round-f-f -0.5)) (newline)
  (display (round-f-f -2.5)) (newline)
  (display (round-f-f 2.4)) (newline)
  (display (round-f-f 3.5)) (newline)
  0)

;; set-in-nested
(define (set-in-nested-f n) (let ((a 0) (b 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((t a)) (set! a (+ b i)) (set! b t))) (+ (* 100 a) b)))
(define (set-in-nested-main)
  (display (set-in-nested-f 7)) (newline)
  0)

;; shortcircuit
(define (shortcircuit-f v n i) (if (and (< i n) (> (vector-ref v i) 0)) 1 0))
(define (shortcircuit-g v n i) (if (or (>= i n) (= (vector-ref v i) 0)) 1 0))
(define (shortcircuit-main)
  (display (let ((v (vector 1 0 3))) (+ (shortcircuit-f v 3 0) (* 10 (shortcircuit-f v 3 1)) (* 100 (shortcircuit-f v 3 7)) (* 1000 (shortcircuit-g v 3 7)) (* 10000 (shortcircuit-g v 3 1))))) (newline)
  0)

;; sqrt-int
(define (sqrt-int-f x) (sqrt x))
(define (sqrt-int-main)
  (display (sqrt-int-f 16)) (newline)
  (display (sqrt-int-f 2)) (newline)
  0)

;; string-num
(define (string-num-f n) (string-length (number->string n)))
(define (string-num-main)
  (display (string-num-f 12345)) (newline)
  0)

;; tail-begin
(define (tail-begin-f x) (if (> x 0) (begin (set! x (* x 2)) (+ x 1)) (begin (set! x (- x)) x)))
(define (tail-begin-main)
  (display (tail-begin-f 4)) (newline)
  (display (tail-begin-f -4)) (newline)
  0)

;; trunc-f
(define (trunc-f-f x) (truncate x))
(define (trunc-f-g x) (floor x))
(define (trunc-f-main)
  (display (trunc-f-f 2.7)) (newline)
  (display (trunc-f-f -2.7)) (newline)
  (display (trunc-f-g 2.7)) (newline)
  (display (trunc-f-g -2.7)) (newline)
  0)

;; unless-multi
(define (unless-multi-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (unless (> i 3) (set! r (+ r i)) (set! r (* r 2)))) r))
(define (unless-multi-main)
  (display (unless-multi-f 8)) (newline)
  0)

;; vec-neg-idx-calc
(define (vec-neg-idx-calc-f v n) (do ((i (- n 1) (- i 1)) (s 0 (+ (* s 10) (vector-ref v i)))) ((< i 0) s)))
(define (vec-neg-idx-calc-main)
  (display (let ((v (vector 1 2 3 4))) (vec-neg-idx-calc-f v 4))) (newline)
  0)

;; vec-of-float-int
(define (vec-of-float-int-f n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* i 1.5))) (vector-ref v (- n 1))))
(define (vec-of-float-int-main)
  (display (vec-of-float-int-f 4)) (newline)
  0)

;; when-multi
(define (when-multi-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (when (> i 3) (set! r (+ r i)) (set! r (* r 2)))) r))
(define (when-multi-main)
  (display (when-multi-f 8)) (newline)
  0)

;; e1
(define (e1-f x) (cond ((= x 0) 0) (else (set! x (+ x 1)) (* x 3))))
(define (e1-main)
  (display (e1-f 4)) (newline)
  0)

;; e2
(define (e2-f x) (cond ((= x 0) 0) (else (set! x (+ x 2)) (* x 3))))
(define (e2-main)
  (display (e2-f 4)) (newline)
  0)

;; e3
(define (e3-f x) (cond ((= x 0) 0) (#t (set! x (+ x 1)) (* x 3))))
(define (e3-main)
  (display (e3-f 4)) (newline)
  0)

;; e4
(define (e4-f x) (if (= x 0) 0 (begin (set! x (+ x 1)) (* x 3))))
(define (e4-main)
  (display (e4-f 4)) (newline)
  0)

;; e5
(define (e5-f x y) (cond ((= x 0) 0) (else (set! y (+ x 1)) (* y 3))))
(define (e5-main)
  (display (e5-f 4 0)) (newline)
  0)

;; e6
(define (e6-f x) (cond ((= x 0) 0) (else (display x) (newline) (* x 3))))
(define (e6-main)
  (display (e6-f 4)) (newline)
  0)

;; e7
(define (e7-f x) (cond ((= x 0) 0) ((> x 100) 1) (else (set! x (+ x 1)) (set! x (* x 2)) (* x 3))))
(define (e7-main)
  (display (e7-f 4)) (newline)
  0)

;; main-let-stmt
(define (main-let-stmt-s v n) (do ((i 0 (+ i 1)) (a 0 (+ a (vector-ref v i)))) ((= i n) a)))
(define (main-let-stmt-t) (let ((v (vector 1 2 3))) (display (main-let-stmt-s v 3)) (newline) 0))
(define (main-let-stmt-main)
  (display (main-let-stmt-t)) (newline)
  0)

;; xlet-call-vec
(define (xlet-call-vec-s v n) (do ((i 0 (+ i 1)) (a 0 (+ a (vector-ref v i)))) ((= i n) a)))
(define (xlet-call-vec-f n) (+ 1 (let ((v (make-vector n 2))) (xlet-call-vec-s v n))))
(define (xlet-call-vec-main)
  (display (xlet-call-vec-f 4)) (newline)
  0)

;; xlet-call
(define (xlet-call-g x) (* x 2))
(define (xlet-call-f x) (+ 1 (let ((t (xlet-call-g x))) (xlet-call-g (+ t 1)))))
(define (xlet-call-main)
  (display (xlet-call-f 3)) (newline)
  0)

;; xlet-main-vec
(define (xlet-main-vec-s v n) (do ((i 0 (+ i 1)) (a 0 (+ a (vector-ref v i)))) ((= i n) a)))
(define (xlet-main-vec-main)
  (display (let ((v (vector 1 2 3))) (xlet-main-vec-s v 3))) (newline)
  0)

;; xlet-main
(define (xlet-main-g x) (* x 2))
(define (xlet-main-main)
  (display (let ((t 5)) (xlet-main-g t))) (newline)
  0)

;; ab
(define (ab-f x) (abs x))
(define (ab-g x) (abs x))
(define (ab-main)
  (display (ab-f -7)) (newline)
  (display (ab-f 7)) (newline)
  (display (ab-g -2.5)) (newline)
  0)

;; dv
(define (dv-f a b) (/ a b))
(define (dv-g a b) (exact->inexact (/ a b)))
(define (dv-mean v n) (/ (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)) n))
(define (dv-m2 n) (let ((v (make-vector n 3))) (vector-set! v 0 4) (* 1.0 (dv-mean v n))))
(define (dv-main)
  (display (dv-f 8 2)) (newline)
  (display (dv-g 7 2)) (newline)
  (display (dv-g 1 3)) (newline)
  (display (dv-m2 2)) (newline)
  0)

;; ex-ff
(define (ex-ff-f a b) (expt a b))
(define (ex-ff-main)
  (display (ex-ff-f 2.0 0.5)) (newline)
  (display (ex-ff-f 2.0 -2.0)) (newline)
  0)

;; ex-fi
(define (ex-fi-f a n) (expt a n))
(define (ex-fi-main)
  (display (ex-fi-f 1.5 3)) (newline)
  (display (ex-fi-f 2.0 10)) (newline)
  0)

;; ex-ii
(define (ex-ii-f a b) (expt a b))
(define (ex-ii-main)
  (display (ex-ii-f 2 10)) (newline)
  (display (ex-ii-f 3 0)) (newline)
  (display (ex-ii-f -2 3)) (newline)
  (display (ex-ii-f 7 20)) (newline)
  0)

;; ex-in
(define (ex-in-f n) (let ((s 0)) (do ((j 0 (+ j 1))) ((= j n)) (set! s (+ s (expt 2 j)))) s))
(define (ex-in-g x) (* 2.0 (expt x 2)))
(define (ex-in-h n) (expt (+ n 1) 2))
(define (ex-in-main)
  (display (ex-in-f 10)) (newline)
  (display (ex-in-g 1.5)) (newline)
  (display (ex-in-h 4)) (newline)
  0)

;; gl
(define (gl-f a b) (+ (* 1000 (gcd a b)) (lcm a b)))
(define (gl-main)
  (display (gl-f 12 18)) (newline)
  (display (gl-f -12 18)) (newline)
  0)

;; intp
(define (intp-f x) (if (integer? x) 1 0))
(define (intp-g x) (if (integer? x) 1 0))
(define (intp-main)
  (display (intp-f 3)) (newline)
  (display (intp-g 2.5)) (newline)
  (display (intp-g 4.0)) (newline)
  0)

;; rnd
(define (rnd-f x) (round x))
(define (rnd-main)
  (display (rnd-f 0.5)) (newline)
  (display (rnd-f 1.5)) (newline)
  (display (rnd-f 2.5)) (newline)
  (display (rnd-f -0.5)) (newline)
  (display (rnd-f -2.5)) (newline)
  (display (rnd-f 2.4)) (newline)
  (display (rnd-f 3.5)) (newline)
  (display (rnd-f -3.7)) (newline)
  0)

;; toint
(define (toint-f x) (inexact->exact (floor x)))
(define (toint-g x) (inexact->exact (round x)))
(define (toint-h x) (inexact->exact (truncate x)))
(define (toint-main)
  (display (toint-f -2.5)) (newline)
  (display (toint-g -2.5)) (newline)
  (display (toint-g 3.5)) (newline)
  (display (toint-h -2.5)) (newline)
  (display (toint-f 7.9)) (newline)
  0)

;; trc
(define (trc-f x) (truncate x))
(define (trc-g x) (ceiling x))
(define (trc-main)
  (display (trc-f 2.7)) (newline)
  (display (trc-f -2.7)) (newline)
  (display (trc-g 2.2)) (newline)
  (display (trc-g -2.2)) (newline)
  0)

(define (main)
  (display "number-fmt") (newline)
  (number-fmt-main)
  (display "or-val") (newline)
  (or-val-main)
  (display "quot-neg2") (newline)
  (quot-neg2-main)
  (display "round-f") (newline)
  (round-f-main)
  (display "set-in-nested") (newline)
  (set-in-nested-main)
  (display "shortcircuit") (newline)
  (shortcircuit-main)
  (display "sqrt-int") (newline)
  (sqrt-int-main)
  (display "string-num") (newline)
  (string-num-main)
  (display "tail-begin") (newline)
  (tail-begin-main)
  (display "trunc-f") (newline)
  (trunc-f-main)
  (display "unless-multi") (newline)
  (unless-multi-main)
  (display "vec-neg-idx-calc") (newline)
  (vec-neg-idx-calc-main)
  (display "vec-of-float-int") (newline)
  (vec-of-float-int-main)
  (display "when-multi") (newline)
  (when-multi-main)
  (display "e1") (newline)
  (e1-main)
  (display "e2") (newline)
  (e2-main)
  (display "e3") (newline)
  (e3-main)
  (display "e4") (newline)
  (e4-main)
  (display "e5") (newline)
  (e5-main)
  (display "e6") (newline)
  (e6-main)
  (display "e7") (newline)
  (e7-main)
  (display "main-let-stmt") (newline)
  (main-let-stmt-main)
  (display "xlet-call-vec") (newline)
  (xlet-call-vec-main)
  (display "xlet-call") (newline)
  (xlet-call-main)
  (display "xlet-main-vec") (newline)
  (xlet-main-vec-main)
  (display "xlet-main") (newline)
  (xlet-main-main)
  (display "ab") (newline)
  (ab-main)
  (display "dv") (newline)
  (dv-main)
  (display "ex-ff") (newline)
  (ex-ff-main)
  (display "ex-fi") (newline)
  (ex-fi-main)
  (display "ex-ii") (newline)
  (ex-ii-main)
  (display "ex-in") (newline)
  (ex-in-main)
  (display "gl") (newline)
  (gl-main)
  (display "intp") (newline)
  (intp-main)
  (display "rnd") (newline)
  (rnd-main)
  (display "toint") (newline)
  (toint-main)
  (display "trc") (newline)
  (trc-main)
  0)
