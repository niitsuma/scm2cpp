;; Small programs, one form each: constants beyond 32 bits, names that C++ spells alike, literals after a minus, lists, strings.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pn-e-assert-sum3d
(define (pn-e-assert-sum3d-mk a b c) (let ((m (make-vector (* a b c) 0.0))) (do ((i 0 (+ i 1))) ((= i a) m) (do ((j 0 (+ j 1))) ((= j b)) (do ((k 0 (+ k 1))) ((= k c)) (vector-set! m (+ k (* c (+ j (* b i)))) (+ (* 1.0 i) (* 0.1 j) (* 0.01 k))))))))
(define (pn-e-assert-sum3d-main) (let ((m (pn-e-assert-sum3d-mk 3 4 5)) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 60)) (set! s (+ s (* i (vector-ref m i))))) (display s) (newline)) 0)

;; pn-e-big-mul
(define (pn-e-big-mul-f a b) (* a b))
(define (pn-e-big-mul-main) (display (pn-e-big-mul-f 100000 100000)) (newline) (display (modulo (* 123456789 987654321) 1000000007)) (newline) 0)

;; pn-e-bool-ret
(define (pn-e-bool-ret-in? x l) (cond ((null? l) #f) ((= x (car l)) #t) (else (pn-e-bool-ret-in? x (cdr l)))))
(define (pn-e-bool-ret-main) (display (if (pn-e-bool-ret-in? 3 (list 1 2 3)) "yes" "no")) (newline) (display (if (pn-e-bool-ret-in? 4 (list 1 2 3)) "yes" "no")) (newline) 0)

;; pn-e-case-sym
(define (pn-e-case-sym-f s) (case s ((add) 1) ((sub mul) 2) (else 3)))
(define (pn-e-case-sym-main) (display (pn-e-case-sym-f 'add)) (newline) (display (pn-e-case-sym-f 'mul)) (newline) (display (pn-e-case-sym-f 'zzz)) (newline) 0)

;; pn-e-dash-names
(define (pn-e-dash-names-a-b x) x)
(define (pn-e-dash-names-a_b x) (* 2 x))
(define (pn-e-dash-names-f x-y x_y) (+ x-y (* 10 x_y)))
(define (pn-e-dash-names-main) (display (+ (pn-e-dash-names-a-b 1) (pn-e-dash-names-a_b 10))) (newline) (display (pn-e-dash-names-f 1 2)) (newline) 0)

;; pn-e-else-real-int
(define (pn-e-else-real-int-f x) (cond ((> x 10) 1) ((> x 5) 0.5) (else 0)))
(define (pn-e-else-real-int-main) (display (+ 0.25 (pn-e-else-real-int-f 11))) (newline) (display (pn-e-else-real-int-f 6)) (newline) (display (+ 0.25 (pn-e-else-real-int-f 1))) (newline) 0)

;; pn-e-exact-floor
(define (pn-e-exact-floor-f x) (inexact->exact (floor x)))
(define (pn-e-exact-floor-main) (let ((v (vector 5 6 7))) (display (vector-ref v (pn-e-exact-floor-f 1.9))) (newline) (display (pn-e-exact-floor-f -1.5)) (newline)) 0)

;; pn-e-lcg
(define (pn-e-lcg-nxt s) (modulo (+ (* s 1103515245) 12345) 2147483648))
(define (pn-e-lcg-main) (let loop ((i 0) (s 1)) (if (= i 20) (begin (display s) (newline)) (loop (+ i 1) (pn-e-lcg-nxt s)))) 0)

;; pn-e-mod-real-neg
(define (pn-e-mod-real-neg-main) (display (modulo -7 3)) (newline) (display (remainder -7 3)) (newline) (display (modulo 7 -3)) (newline) (display (expt 2 10)) (newline) (display (expt 2.0 0.5)) (newline) (display (expt 2 -1.0)) (newline) 0)

;; pn-e-names-runtime
(define (pn-e-names-runtime-f main1 vector1 size data begin1 int1) (+ main1 vector1 size data begin1 int1))
(define (pn-e-names-runtime-g y0 y1 j1 gamma index time) (+ y0 y1 j1 gamma index time))
(define (pn-e-names-runtime-main) (display (pn-e-names-runtime-f 1 2 3 4 5 6)) (newline) (display (pn-e-names-runtime-g 1 2 3 4 5 6)) (newline) 0)

;; pn-e-qmark-names
(define (pn-e-qmark-names-ok? x) (> x 1))
(define (pn-e-qmark-names-ok! x) (+ x 5))
(define (pn-e-qmark-names-ok x) (- x 5))
(define (pn-e-qmark-names-main) (let ((x* 3) (x+ 4) (x 5)) (display (+ x* (* 10 x+) (* 100 x)))) (newline) (display (if (pn-e-qmark-names-ok? 2) (pn-e-qmark-names-ok! 1) (pn-e-qmark-names-ok 1))) (newline) 0)

;; pn-e-quot-real
(define (pn-e-quot-real-f x) (+ (floor x) (truncate x) (ceiling x) (round x)))
(define (pn-e-quot-real-main) (display (pn-e-quot-real-f 2.5)) (newline) (display (pn-e-quot-real-f -2.5)) (newline) (display (abs -3)) (newline) (display (abs -3.25)) (newline) 0)

;; pn-e-string-ops
(define (pn-e-string-ops-main) (let ((s "hello")) (display (substring s 1 3)) (newline) (display (string-ref s 1)) (newline) (display (string-append s "!" "?")) (newline) (display (if (string=? s "hello") 1 0)) (newline) (display (number->string 42)) (newline) (display (string->number "17")) (newline)) 0)

;; pn-e-vec3
(define (pn-e-vec3-mk n) (let ((m (make-vector n (make-vector n (make-vector n 0))))) (do ((i 0 (+ i 1))) ((= i n) m) (let ((r (make-vector n (make-vector n 0)))) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! r j (make-vector n (+ (* 10 i) j)))) (vector-set! m i r)))))
(define (pn-e-vec3-main) (let ((m (pn-e-vec3-mk 4))) (vector-set! (vector-ref (vector-ref m 1) 2) 3 77) (display (vector-ref (vector-ref (vector-ref m 1) 2) 3)) (newline) (display (vector-ref (vector-ref (vector-ref m 1) 2) 2)) (newline) (display (vector-ref (vector-ref (vector-ref m 1) 3) 3)) (newline)) 0)

;; pn-e-vector-map
(define (pn-e-vector-map-main) (let ((v (vector-map (lambda (x) (* 2 x)) (vector 1 2 3)))) (display (vector-ref v 2)) (newline) (display (vector-length v)) (newline)) 0)

;; pn-e-when-unless
(define (pn-e-when-unless-f x) (let ((r 0)) (when (> x 3) (set! r (+ r 1)) (set! r (* r 5))) (unless (> x 3) (set! r 7)) r))
(define (pn-e-when-unless-main) (display (pn-e-when-unless-f 5)) (newline) (display (pn-e-when-unless-f 1)) (newline) 0)

;; pn-v-bool-display
(define (pn-v-bool-display-main) (display (> 2 1)) (newline) (display #f) (newline) (display #\a) (newline) (display "x y") (newline) 0)

;; pn-v-exact-div
(define (pn-v-exact-div-f a b) (/ a b))
(define (pn-v-exact-div-main) (display (pn-v-exact-div-f 6 3)) (newline) (display (pn-v-exact-div-f 7.0 2)) (newline) 0)

;; pn-v-float-eq
(define (pn-v-float-eq-f x) (if (= x 1) 1 (if (eqv? x 2.0) 2 3)))
(define (pn-v-float-eq-main) (display (pn-v-float-eq-f 1.0)) (newline) (display (pn-v-float-eq-f 2.0)) (newline) (display (pn-v-float-eq-f 3.0)) (newline) 0)

;; pn-v-inf
(define (pn-v-inf-f v n) (let ((b +inf.0)) (do ((i 0 (+ i 1))) ((= i n) b) (if (< (vector-ref v i) b) (set! b (vector-ref v i))))))
(define (pn-v-inf-main) (display (pn-v-inf-f (vector 3.5 1.5 2.5) 3)) (newline) 0)

;; pn-v-lit-mul-let
(define (pn-v-lit-mul-let-main) (let ((a 100000) (b 100000)) (display (* a b)) (newline) (display (* a 100000)) (newline)) 0)

;; pn-v-lit-mul
(define (pn-v-lit-mul-main) (display (* 65536 65536)) (newline) (display (+ 2000000000 2000000000)) (newline) (display (- -2000000000 2000000000)) (newline) 0)

;; pn-v-local-named-fn
(define (pn-v-local-named-fn-h x) (+ x 1))
(define (pn-v-local-named-fn-f x) (let ((pn-v-local-named-fn-h (* x 2))) (+ pn-v-local-named-fn-h 1)))
(define (pn-v-local-named-fn-k x) (let ((y (pn-v-local-named-fn-h x))) (let ((pn-v-local-named-fn-h 7)) (+ y pn-v-local-named-fn-h))))
(define (pn-v-local-named-fn-main) (display (pn-v-local-named-fn-f 3)) (newline) (display (pn-v-local-named-fn-k 3)) (newline) 0)

;; pn-v-max-mixed
(define (pn-v-max-mixed-f a b) (max a b))
(define (pn-v-max-mixed-main) (display (pn-v-max-mixed-f 1.5 2.5)) (newline) (display (min 3 2.5)) (newline) (display (+ 0.5 (max 3 2.5))) (newline) 0)

;; pn-v-name-case
(define (pn-v-name-case-f X x) (+ (* 10 X) x))
(define (pn-v-name-case-main) (display (pn-v-name-case-f 1 2)) (newline) 0)

;; pn-v-name-local-dash
(define (pn-v-name-local-dash-main) (let ((a-b 1)) (let ((a_b 2)) (display (+ (* 10 a-b) a_b)) (newline))) 0)

;; pn-v-name-q
(define (pn-v-name-q-f v) (let ((max? 3) (max! 4)) (+ max? (* 10 max!) v)))
(define (pn-v-name-q-main) (display (pn-v-name-q-f 100)) (newline) 0)

;; pn-v-neg-lit
(define (pn-v-neg-lit-f x) (- x -1))
(define (pn-v-neg-lit-main) (display (pn-v-neg-lit-f 3)) (newline) (display (- -3)) (newline) (display (- (- 3))) (newline) (display (* -1 -2 -3)) (newline) 0)

;; pn-v-nested-set-ret
(define (pn-v-nested-set-ret-f n) (let ((a 0) (b 1)) (do ((i 0 (+ i 1))) ((= i n) (pn-v-nested-set-ret-list-pair a b)) (let ((t (+ a b))) (set! a b) (set! b t)))))
(define (pn-v-nested-set-ret-list-pair a b) (+ (* 1000 a) b))
(define (pn-v-nested-set-ret-main) (display (pn-v-nested-set-ret-f 10)) (newline) 0)

;; pn-v-real-display
(define (pn-v-real-display-main) (display 2.0) (newline) (display -0.5) (newline) (display 100000.0) (newline) (display 1.5e20) (newline) (display (/ 0.0 1.0)) (newline) 0)

;; pn-v-redefine-std
(define (pn-v-redefine-std-swap a b) (- b a))
(define (pn-v-redefine-std-find v x) (let loop ((i 0)) (if (= (vector-ref v i) x) i (loop (+ i 1)))))
(define (pn-v-redefine-std-count v n) (* n (vector-length v)))
(define (pn-v-redefine-std-distance a b) (abs (- a b)))
(define (pn-v-redefine-std-main) (display (pn-v-redefine-std-swap 1 5)) (newline) (display (pn-v-redefine-std-find (vector 4 5 6) 6)) (newline) (display (pn-v-redefine-std-count (vector 1 2) 5)) (newline) (display (pn-v-redefine-std-distance 3 9)) (newline) 0)

;; pn-v-shadow-fn
(define (pn-v-shadow-fn-g x) (+ x 1))
(define (pn-v-shadow-fn-f pn-v-shadow-fn-g) (* pn-v-shadow-fn-g 2))
(define (pn-v-shadow-fn-main) (display (+ (pn-v-shadow-fn-f 3) (pn-v-shadow-fn-g 3))) (newline) 0)

;; pn-v-sub-chain
(define (pn-v-sub-chain-main) (display (- 10 1 2 3)) (newline) (display (/ 120.0 2 3 4)) (newline) (display (= 1 1 1)) (newline) (display (< 1 3 2)) (newline) 0)

;; pn-v-unused-result
(define (pn-v-unused-result-f v) (vector-set! v 0 9) (vector-ref v 0))
(define (pn-v-unused-result-main) (let ((v (vector 1 2))) (pn-v-unused-result-f v) (display (vector-ref v 0)) (newline)) 0)

;; pn-v-vec-big-lit
(define (pn-v-vec-big-lit-main) (let ((v (vector 1 3000000000))) (display (vector-ref v 1)) (newline)) 0)

;; pn-x-big-fold
(define (pn-x-big-fold-f x) (+ x (* 4 1000000000)))
(define (pn-x-big-fold-g) (- (* 65536 65536) 4294967290))
(define (pn-x-big-fold-h x) (* x 3000000000))
(define (pn-x-big-fold-main) (display (pn-x-big-fold-f 1)) (newline) (display (pn-x-big-fold-g)) (newline) (display (pn-x-big-fold-h 2)) (newline) (display (* 1.5 (* 100000 100000))) (newline) 0)

;; pn-x-big-vec
(define (pn-x-big-vec-sum v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (pn-x-big-vec-main) (let ((v (vector 1 3000000000 -5))) (display (pn-x-big-vec-sum v 3)) (newline) (vector-set! v 0 (* 100000 100000)) (display (vector-ref v 0)) (newline)) (let ((w (make-vector 3 5000000000))) (display (pn-x-big-vec-sum w 3)) (newline)) 0)

;; pn-x-big-vecset
(define (pn-x-big-vecset-main) (let ((v (make-vector 3 0))) (vector-set! v 1 9999999999) (display (vector-ref v 1)) (newline)) 0)

;; pn-x-display-cmp
(define (pn-x-display-cmp-main) (let ((x 3)) (display (= x 3)) (newline) (display (and (< x 5) (> x 1))) (newline) (display (not (= x 3))) (newline) (display (even? x)) (newline)) 0)

;; pn-x-names
(define (pn-x-names-a->b x) (+ x 1))
(define (pn-x-names-f n-1 n_1 n?) (let ((k! 1) (k? 2) (k 3)) (+ n-1 (* 10 n_1) (* 100 n?) (* 1000 (+ k! k? k)))))
(define (pn-x-names-vec_len v) (vector-length v))
(define (pn-x-names-vec-len v) (* 2 (vector-length v)))
(define (pn-x-names-main) (display (pn-x-names-f 1 2 3)) (newline) (display (pn-x-names-a->b 1)) (newline) (display (+ (pn-x-names-vec-len (vector 1 2)) (pn-x-names-vec_len (vector 1 2 3)))) (newline) 0)

;; pn-x-neg
(define (pn-x-neg-f x y) (- x -1.5 (- y) -2))
(define (pn-x-neg-main) (display (pn-x-neg-f 1 2)) (newline) (display (- 0 -3)) (newline) (display (* 2 -3)) (newline) (display (+ 2 -3)) (newline) 0)

(define (main)
  (display "pn-e-assert-sum3d") (newline)
  (pn-e-assert-sum3d-main)
  (display "pn-e-big-mul") (newline)
  (pn-e-big-mul-main)
  (display "pn-e-bool-ret") (newline)
  (pn-e-bool-ret-main)
  (display "pn-e-case-sym") (newline)
  (pn-e-case-sym-main)
  (display "pn-e-dash-names") (newline)
  (pn-e-dash-names-main)
  (display "pn-e-else-real-int") (newline)
  (pn-e-else-real-int-main)
  (display "pn-e-exact-floor") (newline)
  (pn-e-exact-floor-main)
  (display "pn-e-lcg") (newline)
  (pn-e-lcg-main)
  (display "pn-e-mod-real-neg") (newline)
  (pn-e-mod-real-neg-main)
  (display "pn-e-names-runtime") (newline)
  (pn-e-names-runtime-main)
  (display "pn-e-qmark-names") (newline)
  (pn-e-qmark-names-main)
  (display "pn-e-quot-real") (newline)
  (pn-e-quot-real-main)
  (display "pn-e-string-ops") (newline)
  (pn-e-string-ops-main)
  (display "pn-e-vec3") (newline)
  (pn-e-vec3-main)
  (display "pn-e-vector-map") (newline)
  (pn-e-vector-map-main)
  (display "pn-e-when-unless") (newline)
  (pn-e-when-unless-main)
  (display "pn-v-bool-display") (newline)
  (pn-v-bool-display-main)
  (display "pn-v-exact-div") (newline)
  (pn-v-exact-div-main)
  (display "pn-v-float-eq") (newline)
  (pn-v-float-eq-main)
  (display "pn-v-inf") (newline)
  (pn-v-inf-main)
  (display "pn-v-lit-mul-let") (newline)
  (pn-v-lit-mul-let-main)
  (display "pn-v-lit-mul") (newline)
  (pn-v-lit-mul-main)
  (display "pn-v-local-named-fn") (newline)
  (pn-v-local-named-fn-main)
  (display "pn-v-max-mixed") (newline)
  (pn-v-max-mixed-main)
  (display "pn-v-name-case") (newline)
  (pn-v-name-case-main)
  (display "pn-v-name-local-dash") (newline)
  (pn-v-name-local-dash-main)
  (display "pn-v-name-q") (newline)
  (pn-v-name-q-main)
  (display "pn-v-neg-lit") (newline)
  (pn-v-neg-lit-main)
  (display "pn-v-nested-set-ret") (newline)
  (pn-v-nested-set-ret-main)
  (display "pn-v-real-display") (newline)
  (pn-v-real-display-main)
  (display "pn-v-redefine-std") (newline)
  (pn-v-redefine-std-main)
  (display "pn-v-shadow-fn") (newline)
  (pn-v-shadow-fn-main)
  (display "pn-v-sub-chain") (newline)
  (pn-v-sub-chain-main)
  (display "pn-v-unused-result") (newline)
  (pn-v-unused-result-main)
  (display "pn-v-vec-big-lit") (newline)
  (pn-v-vec-big-lit-main)
  (display "pn-x-big-fold") (newline)
  (pn-x-big-fold-main)
  (display "pn-x-big-vec") (newline)
  (pn-x-big-vec-main)
  (display "pn-x-big-vecset") (newline)
  (pn-x-big-vecset-main)
  (display "pn-x-display-cmp") (newline)
  (pn-x-display-cmp-main)
  (display "pn-x-names") (newline)
  (pn-x-names-main)
  (display "pn-x-neg") (newline)
  (pn-x-neg-main)
  0)
