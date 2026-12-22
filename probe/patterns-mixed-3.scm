;; Small programs, one form each: names, number types, order of evaluation, loops, small algorithms, sharing.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; sx-hash
(define (sx-hash-f n) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i n)) (hash-set! h (modulo i 3) (+ i (hash-ref h (modulo i 3) 0)))) (hash-ref h 1 0)))
(define (sx-hash-main)
  (display (sx-hash-f 10)) (newline)
  0)

;; sx-if-noelse
(define (sx-if-noelse-f x) (let ((r 0)) (if (> x 0) (set! r 1)) (if (> x 5) (set! r 2)) r))
(define (sx-if-noelse-main)
  (display (sx-if-noelse-f 3)) (newline)
  (display (sx-if-noelse-f 9)) (newline)
  (display (sx-if-noelse-f -1)) (newline)
  0)

;; sx-iife
(define (sx-iife-f x) ((lambda (a b) (+ (* a 10) b)) x (+ x 1)))
(define (sx-iife-main)
  (display (sx-iife-f 3)) (newline)
  0)

;; sx-inner-def-after
(define (sx-inner-def-after-f x) (define y (* x 2)) (define z (+ y 1)) (set! y (+ y z)) (* y z))
(define (sx-inner-def-after-main)
  (display (sx-inner-def-after-f 3)) (newline)
  0)

;; sx-inner-shadow-top
(define (sx-inner-shadow-top-h x) (* x 100))
(define (sx-inner-shadow-top-f x) (define (sx-inner-shadow-top-h y) (+ y 1)) (sx-inner-shadow-top-h x))
(define (sx-inner-shadow-top-g x) (sx-inner-shadow-top-h x))
(define (sx-inner-shadow-top-main)
  (display (sx-inner-shadow-top-f 1)) (newline)
  (display (sx-inner-shadow-top-g 1)) (newline)
  0)

;; sx-letstar-shadow
(define (sx-letstar-shadow-f x) (let* ((x (+ x 1)) (x (* x 2)) (y x)) (+ x y)))
(define (sx-letstar-shadow-main)
  (display (sx-letstar-shadow-f 3)) (newline)
  0)

;; sx-set-ret
(define (sx-set-ret-f) (let ((x 1)) (begin (set! x 2) (set! x (* x 3))) x))
(define (sx-set-ret-main)
  (display (sx-set-ret-f)) (newline)
  0)

;; sx-string-disp
(define (sx-string-disp-f) (display "a\"b\\c\td") (newline) 1)
(define (sx-string-disp-main)
  (display (sx-string-disp-f)) (newline)
  0)

;; sx-unused
(define (sx-unused-f a b) (let ((u (* a 2)) (w 3)) b))
(define (sx-unused-main)
  (display (sx-unused-f 1 2)) (newline)
  0)

;; sx-vec-fill
(define (sx-vec-fill-f n) (let ((v (make-vector n 1))) (vector-fill! v 4) (+ (vector-ref v 0) (vector-length v))))
(define (sx-vec-fill-main)
  (display (sx-vec-fill-f 3)) (newline)
  0)

;; ty-acc-int-init
(define (ty-acc-int-init-f v n) (do ((i 0 (+ i 1)) (s 0 (+ s (* 0.5 (vector-ref v i))))) ((= i n) s)))
(define (ty-acc-int-init-main)
  (display (ty-acc-int-init-f (vector 1 2 3) 3)) (newline)
  0)

;; ty-big-lit-loop
(define (ty-big-lit-loop-lcg s) (modulo (+ (* s 1103515245) 12345) 2147483648))
(define (ty-big-lit-loop-f n) (do ((i 0 (+ i 1)) (s 1 (ty-big-lit-loop-lcg s))) ((= i n) s)))
(define (ty-big-lit-loop-main)
  (display (ty-big-lit-loop-f 20)) (newline)
  0)

;; ty-big
(define (ty-big-f) (* 3000000000 2))
(define (ty-big-g x) (+ x 4294967296))
(define (ty-big-main)
  (display (ty-big-f)) (newline)
  (display (ty-big-g 1)) (newline)
  0)

;; ty-bigprod
(define (ty-bigprod-f n) (do ((i 0 (+ i 1)) (s 0 (+ s (* i i i)))) ((= i n) s)))
(define (ty-bigprod-main)
  (display (ty-bigprod-f 3000)) (newline)
  0)

;; ty-div-chain
(define (ty-div-chain-f a b c) (/ a b c))
(define (ty-div-chain-main)
  (display (ty-div-chain-f 12 4 2)) (newline)
  0)

;; ty-exact-cmp
(define (ty-exact-cmp-f x) (if (zero? x) 1 (if (= x 1) 2 3)))
(define (ty-exact-cmp-main)
  (display (ty-exact-cmp-f 0.0)) (newline)
  (display (ty-exact-cmp-f 1)) (newline)
  (display (ty-exact-cmp-f 5)) (newline)
  0)

;; ty-exp-lit
(define (ty-exp-lit-f x) (+ (* x 1e3) 1.5e-1 -2.))
(define (ty-exp-lit-main)
  (display (ty-exp-lit-f 2)) (newline)
  0)

;; ty-floor-idx
(define (ty-floor-idx-f v x) (vector-ref v (inexact->exact (floor x))))
(define (ty-floor-idx-main)
  (display (ty-floor-idx-f (vector 5 6 7) 1.7)) (newline)
  0)

;; ty-idx-quot
(define (ty-idx-quot-f v n) (vector-ref v (quotient n 2)))
(define (ty-idx-quot-main)
  (display (ty-idx-quot-f (vector 5 6 7) 3)) (newline)
  0)

;; ty-if-mixed
(define (ty-if-mixed-f c) (if (> c 0) 1 2.5))
(define (ty-if-mixed-main)
  (display (ty-if-mixed-f 1)) (newline)
  (display (ty-if-mixed-f -1)) (newline)
  0)

;; ty-if-mixed2
(define (ty-if-mixed2-f c x) (+ 0.25 (if (> c 0) x 0)))
(define (ty-if-mixed2-main)
  (display (ty-if-mixed2-f 1 2.5)) (newline)
  (display (ty-if-mixed2-f -1 2.5)) (newline)
  0)

;; ty-minmax-mixed
(define (ty-minmax-mixed-f a b) (+ (max a b) (min a b)))
(define (ty-minmax-mixed-main)
  (display (ty-minmax-mixed-f 1 2.5)) (newline)
  0)

;; ty-nary
(define (ty-nary-f a b c d) (+ (- a b c d) (* a b c d) (/ 24.0 a b c)))
(define (ty-nary-main)
  (display (ty-nary-f 1 2 3 4)) (newline)
  0)

;; ty-neg-qr
(define (ty-neg-qr-f a b) (+ (* 100 (quotient a b)) (* 10 (remainder a b)) (modulo a b)))
(define (ty-neg-qr-main)
  (display (ty-neg-qr-f -7 3)) (newline)
  (display (ty-neg-qr-f 7 -3)) (newline)
  (display (ty-neg-qr-f -7 -3)) (newline)
  0)

;; ty-nlet-widen
(define (ty-nlet-widen-f n) (let loop ((i 0) (s 1)) (if (= i n) s (loop (+ i 1) (* s 1.5)))))
(define (ty-nlet-widen-main)
  (display (ty-nlet-widen-f 3)) (newline)
  0)

;; ty-poly-call
(define (ty-poly-call-sq x) (* x x))
(define (ty-poly-call-main)
  (display (ty-poly-call-sq 3)) (newline)
  (display (ty-poly-call-sq 1.5)) (newline)
  0)

;; ty-rec-mixed
(define (ty-rec-mixed-f n) (if (= n 0) 0 (+ 0.5 (ty-rec-mixed-f (- n 1)))))
(define (ty-rec-mixed-main)
  (display (ty-rec-mixed-f 5)) (newline)
  0)

;; ty-set-widen
(define (ty-set-widen-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s 0.5)))))
(define (ty-set-widen-main)
  (display (ty-set-widen-f 3)) (newline)
  0)

;; ty-sqrt-int
(define (ty-sqrt-int-f n) (sqrt n))
(define (ty-sqrt-int-main)
  (display (ty-sqrt-int-f 2)) (newline)
  (display (ty-sqrt-int-f 9)) (newline)
  0)

;; ty-sub-unary
(define (ty-sub-unary-f x) (- (- x) (- 0 x) 1))
(define (ty-sub-unary-g x) (/ x))
(define (ty-sub-unary-main)
  (display (ty-sub-unary-f 3)) (newline)
  (display (ty-sub-unary-g 4.0)) (newline)
  0)

;; ty-transc
(define (ty-transc-f x) (+ (exp x) (log (+ x 1)) (sin x) (cos x) (atan x) (tan x)))
(define (ty-transc-g y x) (atan y x))
(define (ty-transc-main)
  (display (ty-transc-f 1)) (newline)
  (display (ty-transc-g 1 -1)) (newline)
  0)

;; ty-vec-int-init
(define (ty-vec-int-init-f n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (/ i 4.0))) (vector-ref v 1)))
(define (ty-vec-int-init-main)
  (display (ty-vec-int-init-f 3)) (newline)
  0)

;; ty-vec-mixed-lit
(define (ty-vec-mixed-lit-f v) (+ (vector-ref v 0) (vector-ref v 1)))
(define (ty-vec-mixed-lit-main)
  (display (ty-vec-mixed-lit-f (vector 1 2.5))) (newline)
  0)

(define (main)
  (display "sx-hash") (newline)
  (sx-hash-main)
  (display "sx-if-noelse") (newline)
  (sx-if-noelse-main)
  (display "sx-iife") (newline)
  (sx-iife-main)
  (display "sx-inner-def-after") (newline)
  (sx-inner-def-after-main)
  (display "sx-inner-shadow-top") (newline)
  (sx-inner-shadow-top-main)
  (display "sx-letstar-shadow") (newline)
  (sx-letstar-shadow-main)
  (display "sx-set-ret") (newline)
  (sx-set-ret-main)
  (display "sx-string-disp") (newline)
  (sx-string-disp-main)
  (display "sx-unused") (newline)
  (sx-unused-main)
  (display "sx-vec-fill") (newline)
  (sx-vec-fill-main)
  (display "ty-acc-int-init") (newline)
  (ty-acc-int-init-main)
  (display "ty-big-lit-loop") (newline)
  (ty-big-lit-loop-main)
  (display "ty-big") (newline)
  (ty-big-main)
  (display "ty-bigprod") (newline)
  (ty-bigprod-main)
  (display "ty-div-chain") (newline)
  (ty-div-chain-main)
  (display "ty-exact-cmp") (newline)
  (ty-exact-cmp-main)
  (display "ty-exp-lit") (newline)
  (ty-exp-lit-main)
  (display "ty-floor-idx") (newline)
  (ty-floor-idx-main)
  (display "ty-idx-quot") (newline)
  (ty-idx-quot-main)
  (display "ty-if-mixed") (newline)
  (ty-if-mixed-main)
  (display "ty-if-mixed2") (newline)
  (ty-if-mixed2-main)
  (display "ty-minmax-mixed") (newline)
  (ty-minmax-mixed-main)
  (display "ty-nary") (newline)
  (ty-nary-main)
  (display "ty-neg-qr") (newline)
  (ty-neg-qr-main)
  (display "ty-nlet-widen") (newline)
  (ty-nlet-widen-main)
  (display "ty-poly-call") (newline)
  (ty-poly-call-main)
  (display "ty-rec-mixed") (newline)
  (ty-rec-mixed-main)
  (display "ty-set-widen") (newline)
  (ty-set-widen-main)
  (display "ty-sqrt-int") (newline)
  (ty-sqrt-int-main)
  (display "ty-sub-unary") (newline)
  (ty-sub-unary-main)
  (display "ty-transc") (newline)
  (ty-transc-main)
  (display "ty-vec-int-init") (newline)
  (ty-vec-int-init-main)
  (display "ty-vec-mixed-lit") (newline)
  (ty-vec-mixed-lit-main)
  0)
