;; Small programs, one form each: let forms, tail calls, accumulators, conversions.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; abs-int
(define (abs-int-f x) (abs x))
(define (abs-int-main)
  (display (abs-int-f -7)) (newline)
  (display (abs-int-f 7)) (newline)
  0)

;; arith-nary
(define (arith-nary-f a b c d) (- a b c d))
(define (arith-nary-g a b c) (/ a b c))
(define (arith-nary-h a) (- a))
(define (arith-nary-k a) (/ a))
(define (arith-nary-main)
  (display (arith-nary-f 100 1 2 3)) (newline)
  (display (arith-nary-g 60.0 2.0 3.0)) (newline)
  (display (arith-nary-h 5)) (newline)
  (display (arith-nary-k 4.0)) (newline)
  0)

;; char1
(define (char1-f c) (char->integer c))
(define (char1-g s i) (char->integer (string-ref s i)))
(define (char1-main)
  (display (char1-f #\A)) (newline)
  (display (char1-g "hello" 1)) (newline)
  0)

;; closure-loopvar
(define (closure-loopvar-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((g (lambda (x) (+ x i)))) (set! s (+ s (g 10))))) s))
(define (closure-loopvar-main)
  (display (closure-loopvar-f 4)) (newline)
  0)

;; cmp-chain
(define (cmp-chain-f a b c) (if (< a b c) 1 0))
(define (cmp-chain-g a b c) (if (= a b c) 1 0))
(define (cmp-chain-h a b c) (if (<= a b c) 1 0))
(define (cmp-chain-main)
  (display (cmp-chain-f 1 2 3)) (newline)
  (display (cmp-chain-f 1 3 2)) (newline)
  (display (cmp-chain-f 3 2 1)) (newline)
  (display (cmp-chain-g 2 2 2)) (newline)
  (display (cmp-chain-g 2 2 3)) (newline)
  (display (cmp-chain-h 1 1 2)) (newline)
  (display (cmp-chain-h 2 1 2)) (newline)
  0)

;; cond-arrow-else
(define (cond-arrow-else-f x) (cond ((< x 0) (set! x (- x)) (* x 2)) ((= x 0) 0) (else (set! x (+ x 1)) (* x 3))))
(define (cond-arrow-else-main)
  (display (cond-arrow-else-f -4)) (newline)
  (display (cond-arrow-else-f 0)) (newline)
  (display (cond-arrow-else-f 4)) (newline)
  0)

;; cond-noelse
(define (cond-noelse-f x) (let ((r 0)) (cond ((> x 5) (set! r 1)) ((> x 2) (set! r 2))) r))
(define (cond-noelse-main)
  (display (cond-noelse-f 9)) (newline)
  (display (cond-noelse-f 3)) (newline)
  (display (cond-noelse-f 0)) (newline)
  0)

;; deep-expr
(define (deep-expr-f a b c) (+ (* a (- b c)) (/ (+ a b) (- c 0.5)) (* (- a) (- (- b)) (+ c))))
(define (deep-expr-main)
  (display (deep-expr-f 2 3 4)) (newline)
  0)

;; display-mix
(define (display-mix-f) (display 1) (display " ") (display 2.5) (display " ") (display "x") (newline) 0)
(define (display-mix-main)
  (display (display-mix-f)) (newline)
  0)

;; div-int-exact
(define (div-int-exact-f a b) (/ a b))
(define (div-int-exact-main)
  (display (div-int-exact-f 8 2)) (newline)
  (display (div-int-exact-f 9 3)) (newline)
  0)

;; div-int-frac
(define (div-int-frac-f a b) (exact->inexact (/ a b)))
(define (div-int-frac-main)
  (display (div-int-frac-f 7 2)) (newline)
  (display (div-int-frac-f 1 3)) (newline)
  0)

;; div-mixed
(define (div-mixed-f a n) (/ a n))
(define (div-mixed-mean v n) (/ (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)) n))
(define (div-mixed-main)
  (display (div-mixed-f 7.0 2)) (newline)
  (display (let ((v (vector 1 2 4))) (exact->inexact (div-mixed-mean v 3)))) (newline)
  0)

;; do-in-nlet
(define (do-in-nlet-f n) (let loop ((i 0) (r 0)) (if (= i n) r (loop (+ i 1) (+ r (do ((j 0 (+ j 1)) (s 0 (+ s j))) ((> j i) s)))))))
(define (do-in-nlet-main)
  (display (do-in-nlet-f 6)) (newline)
  0)

;; eqv-equal
(define (eqv-equal-f a b) (+ (if (eqv? a b) 1 0) (if (equal? a b) 10 0)))
(define (eqv-equal-main)
  (display (eqv-equal-f 3 3)) (newline)
  (display (eqv-equal-f 3 4)) (newline)
  0)

;; exact-big
(define (exact-big-f n) (* n n n))
(define (exact-big-main)
  (display (exact-big-f 2000000)) (newline)
  0)

;; exact-pred
(define (exact-pred-f x) (if (integer? x) 1 0))
(define (exact-pred-main)
  (display (exact-pred-f 3)) (newline)
  (display (exact-pred-f 2.5)) (newline)
  0)

;; expt-ff
(define (expt-ff-f a b) (expt a b))
(define (expt-ff-main)
  (display (expt-ff-f 2.0 0.5)) (newline)
  (display (expt-ff-f 2.0 -2.0)) (newline)
  0)

;; expt-fi
(define (expt-fi-f a n) (expt a n))
(define (expt-fi-main)
  (display (expt-fi-f 1.5 3)) (newline)
  (display (expt-fi-f 2.0 10)) (newline)
  0)

;; expt-ii
(define (expt-ii-f a b) (expt a b))
(define (expt-ii-main)
  (display (expt-ii-f 2 10)) (newline)
  (display (expt-ii-f 3 0)) (newline)
  (display (expt-ii-f -2 3)) (newline)
  0)

;; floor-int
(define (floor-int-f x) (inexact->exact (floor x)))
(define (floor-int-g x) (inexact->exact (round x)))
(define (floor-int-h x) (inexact->exact (truncate x)))
(define (floor-int-main)
  (display (floor-int-f -2.5)) (newline)
  (display (floor-int-g -2.5)) (newline)
  (display (floor-int-g 3.5)) (newline)
  (display (floor-int-h -2.5)) (newline)
  (display (floor-int-f 7.9)) (newline)
  0)

;; fn-as-arg
(define (fn-as-arg-sq x) (* x x))
(define (fn-as-arg-sum-f g n) (do ((i 0 (+ i 1)) (s 0 (+ s (g i)))) ((= i n) s)))
(define (fn-as-arg-main)
  (display (fn-as-arg-sum-f fn-as-arg-sq 5)) (newline)
  0)

;; gcd-lcm
(define (gcd-lcm-f a b) (+ (* 1000 (gcd a b)) (lcm a b)))
(define (gcd-lcm-main)
  (display (gcd-lcm-f 12 18)) (newline)
  0)

;; if-begin
(define (if-begin-f n) (let ((r 0) (q 0)) (do ((i 0 (+ i 1))) ((= i n)) (if (> i 3) (begin (set! r (+ r i)) (set! q (+ q 1))) (begin (set! r (- r 1)) (set! q (+ q 10))))) (+ (* 100 r) q)))
(define (if-begin-main)
  (display (if-begin-f 8)) (newline)
  0)

;; if-noelse-val
(define (if-noelse-val-f v n) (let ((c 0)) (do ((i 0 (+ i 1))) ((= i n)) (if (> (vector-ref v i) 2) (set! c (+ c 1)))) c))
(define (if-noelse-val-main)
  (display (let ((v (vector 1 5 2 7 3))) (if-noelse-val-f v 5))) (newline)
  0)

;; int-acc-float
(define (int-acc-float-f n) (do ((i 0 (+ i 1)) (s 0 (+ s (/ 1.0 (+ i 1))))) ((= i n) s)))
(define (int-acc-float-main)
  (display (int-acc-float-f 4)) (newline)
  0)

;; int-avg
(define (int-avg-mid lo hi) (quotient (+ lo hi) 2))
(define (int-avg-bs v n x) (let loop ((lo 0) (hi (- n 1))) (if (> lo hi) -1 (let ((m (int-avg-mid lo hi))) (cond ((= (vector-ref v m) x) m) ((< (vector-ref v m) x) (loop (+ m 1) hi)) (else (loop lo (- m 1))))))))
(define (int-avg-main)
  (display (let ((v (vector 1 3 5 7 9 11))) (+ (* 10 (int-avg-bs v 6 9)) (int-avg-bs v 6 4)))) (newline)
  0)

;; int-float-mix
(define (int-float-mix-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* i 0.5)))) s))
(define (int-float-mix-main)
  (display (int-float-mix-f 5)) (newline)
  0)

;; min-int
(define (min-int-f a b) (+ (* 10 (min a b)) (max a b)))
(define (min-int-main)
  (display (min-int-f 3 8)) (newline)
  (display (min-int-f -3 -8)) (newline)
  0)

;; minmax-mix
(define (minmax-mix-f a b) (max a b))
(define (minmax-mix-main)
  (display (minmax-mix-f 1 2.5)) (newline)
  (display (minmax-mix-f 3 2.5)) (newline)
  0)

;; mod-float
(define (mod-float-f a b) (- a (* b (floor (/ a b)))))
(define (mod-float-main)
  (display (mod-float-f -7.5 2.0)) (newline)
  (display (mod-float-f 7.5 2.0)) (newline)
  0)

;; mod-idx
(define (mod-idx-f v n k) (do ((i 0 (+ i 1)) (s 0 (+ s (* (+ i 1) (vector-ref v (modulo (- i k) n)))))) ((= i n) s)))
(define (mod-idx-main)
  (display (let ((v (vector 1 2 3 4 5))) (mod-idx-f v 5 2))) (newline)
  0)

;; neg-zero
(define (neg-zero-f x) (* x -1.0))
(define (neg-zero-main)
  (display (neg-zero-f 2.0)) (newline)
  0)

;; nlet-in-do
(define (nlet-in-do-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! r (+ r (let loop ((j 0) (s 0)) (if (> j i) s (loop (+ j 1) (+ s j))))))) r))
(define (nlet-in-do-main)
  (display (nlet-in-do-f 6)) (newline)
  0)

;; nlet-shadow2
(define (nlet-shadow2-f a n) (let loop ((a (* a 2)) (n n) (r 0)) (if (= n 0) (+ r a) (loop (+ a 1) (- n 1) (+ r a)))))
(define (nlet-shadow2-main)
  (display (nlet-shadow2-f 3 4)) (newline)
  0)

;; nlet-stmt
(define (nlet-stmt-f v n) (let loop ((i 0)) (if (< i n) (begin (vector-set! v i (* i i)) (loop (+ i 1))))) (vector-ref v (- n 1)))
(define (nlet-stmt-main)
  (display (let ((v (make-vector 5 0))) (nlet-stmt-f v 5))) (newline)
  0)

;; nlet-two
(define (nlet-two-f n) (+ (let loop ((i 0) (s 0)) (if (= i n) s (loop (+ i 1) (+ s i)))) (let loop ((i 0) (s 1)) (if (= i n) s (loop (+ i 1) (* s 2))))))
(define (nlet-two-main)
  (display (nlet-two-f 5)) (newline)
  0)

;; nlet-vec
(define (nlet-vec-f v n) (let loop ((i 0) (best 0)) (if (= i n) best (loop (+ i 1) (if (> (vector-ref v i) (vector-ref v best)) i best)))))
(define (nlet-vec-main)
  (display (let ((v (vector 3 9 2 11 5))) (nlet-vec-f v 5))) (newline)
  0)

;; not-eq
(define (not-eq-f a b) (if (not (= a b)) (if (eq? a b) 1 2) 3))
(define (not-eq-main)
  (display (not-eq-f 1 2)) (newline)
  (display (not-eq-f 2 2)) (newline)
  0)

(define (main)
  (display "abs-int") (newline)
  (abs-int-main)
  (display "arith-nary") (newline)
  (arith-nary-main)
  (display "char1") (newline)
  (char1-main)
  (display "closure-loopvar") (newline)
  (closure-loopvar-main)
  (display "cmp-chain") (newline)
  (cmp-chain-main)
  (display "cond-arrow-else") (newline)
  (cond-arrow-else-main)
  (display "cond-noelse") (newline)
  (cond-noelse-main)
  (display "deep-expr") (newline)
  (deep-expr-main)
  (display "display-mix") (newline)
  (display-mix-main)
  (display "div-int-exact") (newline)
  (div-int-exact-main)
  (display "div-int-frac") (newline)
  (div-int-frac-main)
  (display "div-mixed") (newline)
  (div-mixed-main)
  (display "do-in-nlet") (newline)
  (do-in-nlet-main)
  (display "eqv-equal") (newline)
  (eqv-equal-main)
  (display "exact-big") (newline)
  (exact-big-main)
  (display "exact-pred") (newline)
  (exact-pred-main)
  (display "expt-ff") (newline)
  (expt-ff-main)
  (display "expt-fi") (newline)
  (expt-fi-main)
  (display "expt-ii") (newline)
  (expt-ii-main)
  (display "floor-int") (newline)
  (floor-int-main)
  (display "fn-as-arg") (newline)
  (fn-as-arg-main)
  (display "gcd-lcm") (newline)
  (gcd-lcm-main)
  (display "if-begin") (newline)
  (if-begin-main)
  (display "if-noelse-val") (newline)
  (if-noelse-val-main)
  (display "int-acc-float") (newline)
  (int-acc-float-main)
  (display "int-avg") (newline)
  (int-avg-main)
  (display "int-float-mix") (newline)
  (int-float-mix-main)
  (display "min-int") (newline)
  (min-int-main)
  (display "minmax-mix") (newline)
  (minmax-mix-main)
  (display "mod-float") (newline)
  (mod-float-main)
  (display "mod-idx") (newline)
  (mod-idx-main)
  (display "neg-zero") (newline)
  (neg-zero-main)
  (display "nlet-in-do") (newline)
  (nlet-in-do-main)
  (display "nlet-shadow2") (newline)
  (nlet-shadow2-main)
  (display "nlet-stmt") (newline)
  (nlet-stmt-main)
  (display "nlet-two") (newline)
  (nlet-two-main)
  (display "nlet-vec") (newline)
  (nlet-vec-main)
  (display "not-eq") (newline)
  (not-eq-main)
  0)
