;; Small programs, one form each: loops with a dependence between iterations, or a reduction (run under -P omp too).
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pc-o-alias-closure
(define (pc-o-alias-closure-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-o-alias-closure-ap f v n) (f v v n))
(define (pc-o-alias-closure-main) (let ((a (make-vector 1200 0.0))) (pc-o-alias-closure-ap pc-o-alias-closure-h a 1200) (display (vector-ref a 1199)) (newline)) 0)

;; pc-o-alias-let
(define (pc-o-alias-let-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-o-alias-let-main) (let* ((a (make-vector 1200 0.0)) (c a)) (pc-o-alias-let-h a c 1200) (display (vector-ref a 1199)) (newline)) 0)

;; pc-o-alias-through
(define (pc-o-alias-through-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-o-alias-through-g x y n) (pc-o-alias-through-h x y n))
(define (pc-o-alias-through-main) (let ((a (make-vector 1200 0.0))) (pc-o-alias-through-g a a 1200) (display (vector-ref a 1199)) (newline)) 0)

;; pc-o-argmin-tie
(define (pc-o-argmin-tie-f v n) (let ((k 0) (m (vector-ref v 0))) (do ((i 1 (+ i 1))) ((= i n)) (if (< (vector-ref v i) m) (begin (set! m (vector-ref v i)) (set! k i)))) k))
(define (pc-o-argmin-tie-main) (let ((v (make-vector 3000 0.0))) (do ((i 0 (+ i 1))) ((= i 3000)) (vector-set! v i (* 1.0 (modulo (+ 5 (* i 37)) 101)))) (display (pc-o-argmin-tie-f v 3000)) (newline)) 0)

;; pc-o-cholesky
(define (pc-o-cholesky-ch! a n) (do ((j 0 (+ j 1))) ((= j n)) (let ((d (vector-ref a (+ (* j n) j)))) (do ((k 0 (+ k 1))) ((= k j)) (set! d (- d (* (vector-ref a (+ (* j n) k)) (vector-ref a (+ (* j n) k)))))) (vector-set! a (+ (* j n) j) (sqrt d)) (do ((i (+ j 1) (+ i 1))) ((= i n)) (let ((s (vector-ref a (+ (* i n) j)))) (do ((k 0 (+ k 1))) ((= k j)) (set! s (- s (* (vector-ref a (+ (* i n) k)) (vector-ref a (+ (* j n) k)))))) (vector-set! a (+ (* i n) j) (/ s (vector-ref a (+ (* j n) j)))))))))
(define (pc-o-cholesky-main) (let ((n 20) (t 0.0)) (let ((a (make-vector 400 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! a (+ (* i n) j) (if (= i j) 30.0 (/ 1.0 (+ 1 i j)))))) (pc-o-cholesky-ch! a n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((> j i)) (set! t (+ t (* (+ i 1) (vector-ref a (+ (* i n) j))))))) (display t) (newline))) 0)

;; pc-o-count-while
(define (pc-o-count-while-f v n) (let ((i 0) (s 0)) (let lp () (if (< i n) (begin (set! s (+ s (vector-ref v i))) (set! i (+ i 1)) (lp)))) s))
(define (pc-o-count-while-main) (display (pc-o-count-while-f (make-vector 50 3) 50)) (newline) 0)

;; pc-o-down-dep
(define (pc-o-down-dep-f v n) (do ((i (- n 2) (- i 1))) ((< i 0)) (vector-set! v i (+ (vector-ref v i) (* 0.5 (vector-ref v (+ i 1)))))))
(define (pc-o-down-dep-main) (let ((v (make-vector 300 1.0))) (vector-set! v 299 3.0) (pc-o-down-dep-f v 300) (display (vector-ref v 0)) (newline) (display (vector-ref v 298)) (newline)) 0)

;; pc-o-gauss-seidel
(define (pc-o-gauss-seidel-f a m n) (do ((i 1 (+ i 1))) ((= i (- m 1))) (do ((j 1 (+ j 1))) ((= j (- n 1))) (vector-set! a (+ (* i n) j) (* 0.25 (+ (vector-ref a (+ (* (- i 1) n) j)) (vector-ref a (+ (* (+ i 1) n) j)) (vector-ref a (+ (* i n) (- j 1))) (vector-ref a (+ (* i n) (+ j 1)))))))))
(define (pc-o-gauss-seidel-main) (let ((a (make-vector 1200 0.0)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 1200)) (vector-set! a i (* 1.0 (modulo (* i 7) 13)))) (pc-o-gauss-seidel-f a 30 40) (pc-o-gauss-seidel-f a 30 40) (do ((i 0 (+ i 1))) ((= i 1200)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pc-o-indirect-read
(define (pc-o-indirect-read-f v ix n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ 1.0 (vector-ref v (vector-ref ix i))))))
(define (pc-o-indirect-read-main) (let ((v (make-vector 2000 0.0)) (ix (make-vector 2000 0)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 2000)) (vector-set! ix i (quotient i 2))) (pc-o-indirect-read-f v ix 2000) (do ((i 0 (+ i 1))) ((= i 2000)) (set! s (+ s (vector-ref v i)))) (display s) (newline)) 0)

;; pc-o-indirect
(define (pc-o-indirect-f v ix n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (vector-ref ix i) (+ (vector-ref v (vector-ref ix i)) 1.0))))
(define (pc-o-indirect-main) (let ((v (make-vector 7 0.0)) (ix (make-vector 7000 0))) (do ((i 0 (+ i 1))) ((= i 7000)) (vector-set! ix i (modulo (* i i) 7))) (pc-o-indirect-f v ix 7000) (do ((i 0 (+ i 1))) ((= i 7)) (display (vector-ref v i)) (newline))) 0)

;; pc-o-int-sum-over
(define (pc-o-int-sum-over-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* i 1000)))) s))
(define (pc-o-int-sum-over-main) (display (pc-o-int-sum-over-f 1000)) (newline) (display (pc-o-int-sum-over-f 5000)) (newline) 0)

;; pc-o-jacobi-same
(define (pc-o-jacobi-same-f a b n) (do ((i 1 (+ i 1))) ((= i (- n 1))) (vector-set! b i (* 0.5 (+ (vector-ref a (- i 1)) (vector-ref a (+ i 1)))))))
(define (pc-o-jacobi-same-main) (let ((a (make-vector 1200 0.0)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 1200)) (vector-set! a i (* 1.0 (modulo (* i 7) 13)))) (pc-o-jacobi-same-f a a 1200) (do ((i 0 (+ i 1))) ((= i 1200)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pc-o-jacobi
(define (pc-o-jacobi-f a b n) (do ((i 1 (+ i 1))) ((= i (- n 1))) (vector-set! b i (* 0.5 (+ (vector-ref a (- i 1)) (vector-ref a (+ i 1)))))))
(define (pc-o-jacobi-main) (let ((a (make-vector 1200 0.0)) (b (make-vector 1200 0.0)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 1200)) (vector-set! a i (* 1.0 (modulo (* i 7) 13)))) (pc-o-jacobi-f a b 1200) (pc-o-jacobi-f b a 1200) (do ((i 0 (+ i 1))) ((= i 1200)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pc-o-last-if
(define (pc-o-last-if-f v n) (let ((k -1)) (do ((i 0 (+ i 1))) ((= i n)) (if (> (vector-ref v i) 90.0) (set! k i))) k))
(define (pc-o-last-if-main) (let ((v (make-vector 3000 0.0))) (do ((i 0 (+ i 1))) ((= i 3000)) (vector-set! v i (* 1.0 (modulo (* i 37) 101)))) (display (pc-o-last-if-f v 3000)) (newline)) 0)

;; pc-o-mod-write
(define (pc-o-mod-write-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (modulo i 10) i)))
(define (pc-o-mod-write-main) (let ((v (make-vector 10 0))) (pc-o-mod-write-f v 5000) (do ((i 0 (+ i 1))) ((= i 10)) (display (vector-ref v i)) (newline))) 0)

;; pc-o-print
(define (pc-o-print-f n) (do ((i 0 (+ i 1))) ((= i n)) (display i) (newline)))
(define (pc-o-print-main) (pc-o-print-f 40) 0)

;; pc-o-quot-index
(define (pc-o-quot-index-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (quotient i 2) (+ (vector-ref v (quotient i 2)) i))))
(define (pc-o-quot-index-main) (let ((v (make-vector 1000 0))) (pc-o-quot-index-f v 2000) (display (vector-ref v 0)) (newline) (display (vector-ref v 999)) (newline) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i 1000)) (set! s (+ s (vector-ref v i)))) (display s) (newline))) 0)

;; pc-o-random-state
(define pc-o-random-state-st 1)
(define (pc-o-random-state-rnd) (set! pc-o-random-state-st (modulo (* pc-o-random-state-st 16807) 2147483647)) pc-o-random-state-st)
(define (pc-o-random-state-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (pc-o-random-state-rnd))))
(define (pc-o-random-state-main) (let ((v (make-vector 1000 0))) (pc-o-random-state-f v 1000) (display (vector-ref v 0)) (newline) (display (vector-ref v 999)) (newline)) 0)

;; pc-o-red-two-ways
(define (pc-o-red-two-ways-f n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (if (even? i) (set! s (+ s i)) (set! s (* s 0.5)))) s))
(define (pc-o-red-two-ways-main) (display (pc-o-red-two-ways-f 101)) (newline) 0)

;; pc-o-red-used
(define (pc-o-red-used-f v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s 1.0)) (vector-set! v i s)) s))
(define (pc-o-red-used-main) (let ((v (make-vector 500 0.0))) (display (pc-o-red-used-f v 500)) (newline) (display (vector-ref v 499)) (newline) (display (vector-ref v 200)) (newline)) 0)

;; pc-o-return-inner
(define (pc-o-return-inner-f v n) (let ((b 0)) (do ((i 0 (+ i 1))) ((= i n) b) (let ((c 0)) (do ((j 0 (+ j 1))) ((= j 20)) (if (= (vector-ref v j) (modulo i 9)) (set! c (+ c 1)))) (if (> c b) (set! b c))))))
(define (pc-o-return-inner-main) (let ((v (make-vector 20 0))) (do ((i 0 (+ i 1))) ((= i 20)) (vector-set! v i (modulo (* i i) 9))) (display (pc-o-return-inner-f v 500)) (newline)) 0)

;; pc-o-scratch-inside
(define (pc-o-scratch-inside-f n) (let ((o (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (let ((t (make-vector 5 0.0))) (do ((k 0 (+ k 1))) ((= k 5)) (vector-set! t k (* 1.0 (+ i k)))) (do ((k 1 (+ k 1))) ((= k 5)) (vector-set! t k (+ (vector-ref t k) (vector-ref t (- k 1))))) (vector-set! o i (vector-ref t 4)))) (vector-ref o (- n 1))))
(define (pc-o-scratch-inside-main) (display (pc-o-scratch-inside-f 1000)) (newline) 0)

;; pc-o-scratch-vec
(define (pc-o-scratch-vec-f v n) (let ((t (make-vector 4 0.0)) (o (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (do ((k 0 (+ k 1))) ((= k 4)) (vector-set! t k (* (vector-ref v i) (+ k 1)))) (vector-set! o i (+ (vector-ref t 0) (vector-ref t 3)))) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (modulo i 13) (vector-ref o i))))) s)))
(define (pc-o-scratch-vec-main) (let ((v (make-vector 3000 0.0))) (do ((i 0 (+ i 1))) ((= i 3000)) (vector-set! v i (* 1.0 (modulo (* i 37) 101)))) (display (pc-o-scratch-vec-f v 3000)) (newline)) 0)

;; pc-o-state-closure
(define (pc-o-state-closure-f v n) (let ((c 0)) (let ((tick (lambda () (set! c (+ c 1)) c))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (tick))) c)))
(define (pc-o-state-closure-main) (let ((v (make-vector 1000 0))) (display (pc-o-state-closure-f v 1000)) (newline) (display (vector-ref v 500)) (newline)) 0)

;; pc-o-sum-ret-int64
(define (pc-o-sum-ret-int64-f v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (pc-o-sum-ret-int64-main) (display (pc-o-sum-ret-int64-f (make-vector 5000 1000000) 5000)) (newline) 0)

;; pc-o-swap-loop
(define (pc-o-swap-loop-f v n) (do ((i 0 (+ i 1))) ((= i (quotient n 2))) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v (- n i 1))) (vector-set! v (- n i 1) t))))
(define (pc-o-swap-loop-main) (let ((v (make-vector 1001 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 1001)) (vector-set! v i i)) (pc-o-swap-loop-f v 1001) (do ((i 0 (+ i 1))) ((= i 1001)) (set! s (+ s (* (modulo i 7) (vector-ref v i))))) (display s) (newline)) 0)

;; pc-o-swap-over
(define (pc-o-swap-over-f v n) (do ((i 0 (+ i 1))) ((= i n)) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v (- n i 1))) (vector-set! v (- n i 1) t))))
(define (pc-o-swap-over-main) (let ((v (make-vector 1001 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 1001)) (vector-set! v i i)) (pc-o-swap-over-f v 1001) (do ((i 0 (+ i 1))) ((= i 1001)) (set! s (+ s (* (modulo i 7) (vector-ref v i))))) (display s) (newline)) 0)

;; pc-o-triangle-write
(define (pc-o-triangle-write-f a n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j i)) (vector-set! a (+ (* i n) j) (+ 1.0 (vector-ref a (+ (* j n) i)))))))
(define (pc-o-triangle-write-main) (let ((n 40)) (let ((a (make-vector 1600 0.0)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 1600)) (vector-set! a i (* 1.0 (modulo i 11)))) (pc-o-triangle-write-f a n) (do ((i 0 (+ i 1))) ((= i 1600)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline))) 0)

;; pc-o-two-red
(define (pc-o-two-red-f v n) (let ((s 0.0) (m -1e30) (c 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i))) (set! m (max m (vector-ref v i))) (if (> (vector-ref v i) 50.0) (set! c (+ c 1)))) (+ s m c)))
(define (pc-o-two-red-main) (let ((v (make-vector 500 0.0))) (do ((i 0 (+ i 1))) ((= i 500)) (vector-set! v i (* 1.0 (modulo (* i 37) 101)))) (display (pc-o-two-red-f v 500)) (newline)) 0)

;; pc-q-global-value
(define pc-q-global-value-tab (make-vector 1200 0.0))
(define (pc-q-global-value-h b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref pc-q-global-value-tab (- i 1))))))
(define (pc-q-global-value-ap f b n) (f b n))
(define (pc-q-global-value-main) (pc-q-global-value-ap pc-q-global-value-h pc-q-global-value-tab 1200) (display (vector-ref pc-q-global-value-tab 1199)) (newline) 0)

;; pc-q-global
(define pc-q-global-tab (make-vector 1200 0.0))
(define (pc-q-global-h b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref pc-q-global-tab (- i 1))))))
(define (pc-q-global-g b n) (pc-q-global-h b n))
(define (pc-q-global-main) (pc-q-global-g pc-q-global-tab 1200) (display (vector-ref pc-q-global-tab 1199)) (newline) 0)

;; pc-q-if-arms
(define (pc-q-if-arms-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-q-if-arms-g x y c n) (pc-q-if-arms-h (if c x y) y n))
(define (pc-q-if-arms-main) (let ((a (make-vector 1200 0.0)) (b (make-vector 1200 0.0))) (pc-q-if-arms-g b a #f 1200) (display (vector-ref a 1199)) (newline)) 0)

;; pc-q-inner-define
(define (pc-q-inner-define-f v n) (define (h a b) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1)))))) (h v v) (vector-ref v (- n 1)))
(define (pc-q-inner-define-main) (display (pc-q-inner-define-f (make-vector 1200 0.0) 1200)) (newline) 0)

;; pc-q-lambda-capture
(define (pc-q-lambda-capture-main) (let ((n 1200)) (let ((v (make-vector n 0.0))) (let ((h (lambda (b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref v (- i 1)))))))) (h v 1200) (display (vector-ref v 1199)) (newline)))) 0)

;; pc-q-lambda
(define (pc-q-lambda-main) (let ((n 1200)) (let ((a (make-vector n 0.0)) (h (lambda (a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1)))))))) (h a a 1200) (display (vector-ref a 1199)) (newline))) 0)

;; pc-q-row-let
(define (pc-q-row-let-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-q-row-let-main) (let ((k 3) (n 1200)) (let ((m (make-vector k (make-vector n 0.0)))) (let ((r (vector-ref m 1))) (pc-q-row-let-h r r n)) (display (vector-ref (vector-ref m 1) 1199)) (newline))) 0)

;; pc-q-row
(define (pc-q-row-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-q-row-main) (let ((k 3) (n 1200)) (let ((m (make-vector k (make-vector n 0.0)))) (pc-q-row-h (vector-ref m 1) (vector-ref m (- k 2)) n) (display (vector-ref (vector-ref m 1) 1199)) (newline))) 0)

;; pc-q-three-deep
(define (pc-q-three-deep-h a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! b i (+ 1.0 (vector-ref a (- i 1))))))
(define (pc-q-three-deep-g1 n x y) (pc-q-three-deep-h x y n))
(define (pc-q-three-deep-g2 y n x) (pc-q-three-deep-g1 n x y))
(define (pc-q-three-deep-main) (let ((a (make-vector 1200 0.0))) (pc-q-three-deep-g2 a 1200 a) (display (vector-ref a 1199)) (newline)) 0)

;; pc-down-loop
(define (pc-down-loop-f n) (let ((v (make-vector n 0)) (s 0)) (do ((i (- n 1) (- i 1))) ((< i 0)) (vector-set! v i (* i i))) (do ((i (- n 1) (- i 2))) ((< i 0) s) (set! s (+ (* 3 s) (vector-ref v i))) (set! s (modulo s 10007)))))
(define (pc-down-loop-main) (display (pc-down-loop-f 10)) (newline) (display (pc-down-loop-f 1)) (newline) (display (pc-down-loop-f 0)) (newline) 0)

;; pc-step-two
(define (pc-step-two-f v n) (do ((i 0 (+ i 2))) ((>= i n)) (vector-set! v i (+ 1.5 (vector-ref v i)))) (do ((i 1 (+ i 2))) ((>= i n)) (vector-set! v i (* 2.0 (vector-ref v (- i 1))))))
(define (pc-step-two-main) (let ((v (make-vector 9 1.0))) (pc-step-two-f v 9) (do ((i 0 (+ i 1))) ((= i 9)) (display (vector-ref v i)) (newline))) 0)

;; pc-bound-changes
(define (pc-bound-changes-f n) (let ((m n) (c 0)) (do ((i 0 (+ i 1))) ((>= i m) c) (if (= 0 (modulo i 3)) (set! m (- m 1))) (set! c (+ c i)))))
(define (pc-bound-changes-main) (display (pc-bound-changes-f 20)) (newline) (display (pc-bound-changes-f 3)) (newline) 0)

;; pc-body-sets-index
(define (pc-body-sets-index-f n) (do ((i 0 (+ i 1)) (c 0 (+ c 1))) ((>= i n) c) (if (= 0 (modulo i 4)) (set! i (+ i 2)))))
(define (pc-body-sets-index-main) (display (pc-body-sets-index-f 20)) (newline) (display (pc-body-sets-index-f 0)) (newline) 0)

;; pc-triangular
(define (pc-triangular-f v n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j i (+ j 1))) ((= j n)) (vector-set! v (+ (* i n) j) (* 1.0 (+ i (* 2 j)))) (vector-set! v (+ (* j n) i) (* 1.0 (+ i (* 2 j)))))))
(define (pc-triangular-main) (let ((v (make-vector 36 0.0)) (s 0.0)) (pc-triangular-f v 6) (do ((i 0 (+ i 1))) ((= i 36)) (set! s (+ s (* (+ 1 i) (vector-ref v i))))) (display s) (newline)) 0)

;; pc-early-exit
(define (pc-early-exit-fnd v n x) (let lp ((i 0)) (cond ((= i n) -1) ((= (vector-ref v i) x) i) (else (lp (+ i 1))))))
(define (pc-early-exit-main) (let ((v (make-vector 6 0))) (vector-set! v 4 7) (display (pc-early-exit-fnd v 6 7)) (newline) (display (pc-early-exit-fnd v 6 8)) (newline)) 0)

;; pc-o-heads: where a loop starts and ends is worked out as often as it says, though threads share the rounds
(define pc-o-heads-asked 0)
(define (pc-o-heads-ask x) (set! pc-o-heads-asked (+ pc-o-heads-asked 1)) x)
(define (pc-o-heads-from v n) (let ((s 0.0)) (do ((i (pc-o-heads-ask 0) (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (pc-o-heads-from-it v n) (do ((i (- (pc-o-heads-ask n) n) (+ i 1))) ((= i n) (vector-ref v (- n 1))) (vector-set! v i 1.5)))
(define (pc-o-heads-to v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i (pc-o-heads-ask n)) s) (set! s (+ s (vector-ref v i))))))
(define (pc-o-heads-own v n) (do ((i (vector-ref v 0) (+ i 1))) ((= i n) (+ (vector-ref v 0) (vector-ref v (- n 1)))) (vector-set! v i 2)))
;; ... and what a loop inside counts to, for the size of a round, only if there is one: 2/0 here, or an element of nothing
(define (pc-o-heads-none m n z) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (do ((j 0 (+ j 1))) ((= j (quotient 2 z))) (set! s (+ s (vector-ref (vector-ref m i) j)))))))
(define (pc-o-heads-empty v k n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (do ((j 0 (+ j 1))) ((= j (vector-ref k 0))) (set! s (+ s (vector-ref v j)))))))
(define (pc-o-heads-inside m w n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (let () (define k (+ w w)) (do ((j (- k 3) (+ j 1))) ((= j k)) (set! s (+ s (vector-ref (vector-ref m i) j))))))))
(define (pc-o-heads-main)
  (let ((v (make-vector 40 0.5)) (k (make-vector 40 0)) (m (make-vector 3 (make-vector 4 0.25))))
    (display (pc-o-heads-from v 40)) (display " ") (display pc-o-heads-asked) (display " ") (display (pc-o-heads-from-it v 40)) (display " ") (display pc-o-heads-asked) (display " ")
    (display (pc-o-heads-to v 40)) (display " ") (display pc-o-heads-asked) (display " ") (display (pc-o-heads-own k 40)) (display " ")
    (display (let ((zero (- pc-o-heads-asked 43))) (pc-o-heads-none m zero zero))) (display " ") (display (pc-o-heads-none m 3 1)) (display " ") (display (pc-o-heads-empty v (make-vector (- (length '(1)) 1) 3) 0)) (display " ") (display (pc-o-heads-empty v (vector 3) 3)) (display " ") (display (pc-o-heads-inside m 2 3)) (newline)) 0)

(define (main)
  (display "pc-o-alias-closure") (newline)
  (pc-o-alias-closure-main)
  (display "pc-o-alias-let") (newline)
  (pc-o-alias-let-main)
  (display "pc-o-alias-through") (newline)
  (pc-o-alias-through-main)
  (display "pc-o-argmin-tie") (newline)
  (pc-o-argmin-tie-main)
  (display "pc-o-cholesky") (newline)
  (pc-o-cholesky-main)
  (display "pc-o-count-while") (newline)
  (pc-o-count-while-main)
  (display "pc-o-down-dep") (newline)
  (pc-o-down-dep-main)
  (display "pc-o-gauss-seidel") (newline)
  (pc-o-gauss-seidel-main)
  (display "pc-o-indirect-read") (newline)
  (pc-o-indirect-read-main)
  (display "pc-o-indirect") (newline)
  (pc-o-indirect-main)
  (display "pc-o-int-sum-over") (newline)
  (pc-o-int-sum-over-main)
  (display "pc-o-jacobi-same") (newline)
  (pc-o-jacobi-same-main)
  (display "pc-o-jacobi") (newline)
  (pc-o-jacobi-main)
  (display "pc-o-last-if") (newline)
  (pc-o-last-if-main)
  (display "pc-o-mod-write") (newline)
  (pc-o-mod-write-main)
  (display "pc-o-print") (newline)
  (pc-o-print-main)
  (display "pc-o-quot-index") (newline)
  (pc-o-quot-index-main)
  (display "pc-o-random-state") (newline)
  (pc-o-random-state-main)
  (display "pc-o-red-two-ways") (newline)
  (pc-o-red-two-ways-main)
  (display "pc-o-red-used") (newline)
  (pc-o-red-used-main)
  (display "pc-o-return-inner") (newline)
  (pc-o-return-inner-main)
  (display "pc-o-scratch-inside") (newline)
  (pc-o-scratch-inside-main)
  (display "pc-o-scratch-vec") (newline)
  (pc-o-scratch-vec-main)
  (display "pc-o-state-closure") (newline)
  (pc-o-state-closure-main)
  (display "pc-o-sum-ret-int64") (newline)
  (pc-o-sum-ret-int64-main)
  (display "pc-o-swap-loop") (newline)
  (pc-o-swap-loop-main)
  (display "pc-o-swap-over") (newline)
  (pc-o-swap-over-main)
  (display "pc-o-triangle-write") (newline)
  (pc-o-triangle-write-main)
  (display "pc-o-two-red") (newline)
  (pc-o-two-red-main)
  (display "pc-q-global-value") (newline)
  (pc-q-global-value-main)
  (display "pc-q-global") (newline)
  (pc-q-global-main)
  (display "pc-q-if-arms") (newline)
  (pc-q-if-arms-main)
  (display "pc-q-inner-define") (newline)
  (pc-q-inner-define-main)
  (display "pc-q-lambda-capture") (newline)
  (pc-q-lambda-capture-main)
  (display "pc-q-lambda") (newline)
  (pc-q-lambda-main)
  (display "pc-q-row-let") (newline)
  (pc-q-row-let-main)
  (display "pc-q-row") (newline)
  (pc-q-row-main)
  (display "pc-q-three-deep") (newline)
  (pc-q-three-deep-main)
  (display "pc-down-loop") (newline)
  (pc-down-loop-main)
  (display "pc-step-two") (newline)
  (pc-step-two-main)
  (display "pc-bound-changes") (newline)
  (pc-bound-changes-main)
  (display "pc-body-sets-index") (newline)
  (pc-body-sets-index-main)
  (display "pc-triangular") (newline)
  (pc-triangular-main)
  (display "pc-early-exit") (newline)
  (pc-early-exit-main)
  (display "pc-o-heads") (newline)
  (pc-o-heads-main)
  0)
