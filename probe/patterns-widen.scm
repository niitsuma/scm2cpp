;; Small programs, one form each: a number that starts as an integer and meets a real, through functions, closures and vectors; operators as values.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pw-w-acc-lambda
(define (pw-w-acc-lambda-each f n) (do ((i 0 (+ i 1))) ((= i n)) (f i)))
(define (pw-w-acc-lambda-main) (let ((s 0)) (pw-w-acc-lambda-each (lambda (i) (set! s (+ s (* i 0.5)))) 4) (display s) (newline)) 0)

;; pw-w-do-fold
(define (pw-w-do-fold-it f z n) (do ((i 0 (+ i 1)) (a z (f a i))) ((= i n) a)))
(define (pw-w-do-fold-main) (display (pw-w-do-fold-it (lambda (a i) (+ a (* i 0.5))) 0 4)) (newline) 0)

;; pw-w-integ
(define (pw-w-integ-integ f a b n) (let ((h (/ (- b a) n))) (do ((i 0 (+ i 1)) (s 0 (+ s (* h (f (+ a (* i h))))))) ((= i n) s))))
(define (pw-w-integ-main) (display (pw-w-integ-integ (lambda (x) (* x x)) 0.0 1.0 10)) (newline) (display (pw-w-integ-integ (lambda (x) (* x x)) 0 1.0 10)) (newline) 0)

;; pw-w-lambda-half-real
(define (pw-w-lambda-half-real-it f z n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (f a)))))
(define (pw-w-lambda-half-real-main) (display (pw-w-lambda-half-real-it (lambda (a) (+ a 0.5)) 0.0 4)) (newline) 0)

;; pw-w-lambda-half
(define (pw-w-lambda-half-it f z n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (f a)))))
(define (pw-w-lambda-half-main) (display (pw-w-lambda-half-it (lambda (a) (+ a 0.5)) 0 4)) (newline) 0)

;; pw-w-let-int-var
(define (pw-w-let-int-var-f z v n) (let ((a z)) (do ((i 0 (+ i 1))) ((= i n) a) (set! a (+ a (vector-ref v i))))))
(define (pw-w-let-int-var-main) (let ((k 1)) (display (pw-w-let-int-var-f k (make-vector 5 0.3) 5)) (newline)) 0)

;; pw-w-local-hof
(define (pw-w-local-hof-main) (let ((g (lambda (a x) (+ a x)))) (let lp ((i 0) (a 0)) (if (= i 4) (begin (display a) (newline)) (lp (+ i 1) (g a 0.3))))) 0)

;; pw-w-max-by
(define (pw-w-max-by-mx f n) (let lp ((i 1) (b (f 0))) (if (= i n) b (lp (+ i 1) (let ((y (f i))) (if (> y b) y b))))))
(define (pw-w-max-by-main) (display (pw-w-max-by-mx (lambda (i) (if (= i 0) 0 (* i 0.7))) 4)) (newline) 0)

;; pw-w-named-fn
(define (pw-w-named-fn-h a x) (+ a x))
(define (pw-w-named-fn-fold f z v n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (f a (vector-ref v i))))))
(define (pw-w-named-fn-main) (display (pw-w-named-fn-fold pw-w-named-fn-h 0 (make-vector 5 0.3) 5)) (newline) 0)

;; pw-w-newton-loop
(define (pw-w-newton-loop-nt f x n) (let lp ((i 0) (x x)) (if (= i n) x (lp (+ i 1) (- x (/ (f x) 2.0))))))
(define (pw-w-newton-loop-main) (display (pw-w-newton-loop-nt (lambda (x) (- x 2.0)) 1 6)) (newline) 0)

;; pw-w-newton
(define (pw-w-newton-nt f df x n) (if (= n 0) x (pw-w-newton-nt f df (- x (/ (f x) (df x))) (- n 1))))
(define (pw-w-newton-main) (display (pw-w-newton-nt (lambda (x) (- (* x x) 2.0)) (lambda (x) (* 2.0 x)) 1 6)) (newline) 0)

;; pw-w-no-hof
(define (pw-w-no-hof-fold z v n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (+ a (vector-ref v i))))))
(define (pw-w-no-hof-main) (display (pw-w-no-hof-fold 0 (make-vector 5 0.3) 5)) (newline) 0)

;; pw-w-rec-arg-vec
(define (pw-w-rec-arg-vec-f v i a) (if (= i 0) a (pw-w-rec-arg-vec-f v (- i 1) (+ a (vector-ref v i)))))
(define (pw-w-rec-arg-vec-main) (display (pw-w-rec-arg-vec-f (make-vector 5 0.3) 3 0)) (newline) 0)

;; pw-w-rec-arg
(define (pw-w-rec-arg-f i a) (if (= i 0) a (pw-w-rec-arg-f (- i 1) (+ a 0.5))))
(define (pw-w-rec-arg-main) (display (pw-w-rec-arg-f 3 0)) (newline) 0)

;; pw-w-ret-lambda-num
(define (pw-w-ret-lambda-num-deriv f h) (lambda (x) (/ (- (f (+ x h)) (f x)) h)))
(define (pw-w-ret-lambda-num-main) (display ((pw-w-ret-lambda-num-deriv (lambda (x) (* x x)) 0.5) 3)) (newline) 0)

;; pw-w-set-fold
(define (pw-w-set-fold-it f z n) (let ((a z)) (do ((i 0 (+ i 1))) ((= i n) a) (set! a (f a i)))))
(define (pw-w-set-fold-main) (display (pw-w-set-fold-it (lambda (a i) (+ a (* i 0.5))) 0 4)) (newline) 0)

;; pw-w-vec-init
(define (pw-w-vec-init-scan f v n) (let ((o (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n) o) (vector-set! o i (f (vector-ref v i))))))
(define (pw-w-vec-init-main) (display (vector-ref (pw-w-vec-init-scan (lambda (x) (* x x)) (make-vector 5 0.3) 5) 2)) (newline) 0)

;; pw-v-binop-direct
(define (pw-v-binop-direct-ap f a b) (f a b))
(define (pw-v-binop-direct-main) (display (pw-v-binop-direct-ap (lambda (a x) (+ a x)) 1 2.5)) (newline) (display (pw-v-binop-direct-ap (lambda (a x) (* a x)) 2.5 3)) (newline) 0)

;; pw-v-binop-lits-swapped
(define (pw-v-binop-lits-swapped-ap f a b) (f a b))
(define (pw-v-binop-lits-swapped-main) (display (pw-v-binop-lits-swapped-ap (lambda (a x) (- a x)) 1.5 2)) (newline) 0)

;; pw-v-deep-let
(define (pw-v-deep-let-f n) (let ((a 1)) (let ((b (+ a n))) (let ((a (* b 2))) (let ((c (lambda (a) (+ a b)))) (+ (c a) a b))))))
(define (pw-v-deep-let-main) (display (pw-v-deep-let-f 3)) (newline) 0)

;; pw-v-fold-abs
(define (pw-v-fold-abs-red f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (pw-v-fold-abs-main) (display (pw-v-fold-abs-red (lambda (a x) (+ a (abs x))) 0 (make-vector 4 -0.5) 4)) (newline) 0)

;; pw-v-fold-builtin
(define (pw-v-fold-builtin-red f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (pw-v-fold-builtin-main) (display (pw-v-fold-builtin-red + 0 (make-vector 4 0.5) 4)) (newline) 0)

;; pw-v-fold-min-inf
(define (pw-v-fold-min-inf-red f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (pw-v-fold-min-inf-main) (display (pw-v-fold-min-inf-red (lambda (a x) (min a x)) 100 (make-vector 4 0.3) 4)) (newline) (display (pw-v-fold-min-inf-red (lambda (a x) (if (> a x) a x)) 0 (make-vector 4 0.3) 4)) (newline) 0)

;; pw-v-fold-mul
(define (pw-v-fold-mul-red f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (pw-v-fold-mul-main) (display (pw-v-fold-mul-red (lambda (a x) (* a x)) 1 (make-vector 4 0.5) 4)) (newline) 0)

;; pw-v-fold-two-vec
(define (pw-v-fold-two-vec-dot f z u v n) (do ((i 0 (+ i 1)) (a z (f a (* (vector-ref u i) (vector-ref v i))))) ((= i n) a)))
(define (pw-v-fold-two-vec-main) (display (pw-v-fold-two-vec-dot (lambda (a x) (+ a x)) 0 (make-vector 4 0.5) (make-vector 4 0.5) 4)) (newline) 0)

;; pw-v-global-lits
(define pw-v-global-lits-a 1)
(define pw-v-global-lits-b (+ pw-v-global-lits-a 0.5))
(define pw-v-global-lits-c (* pw-v-global-lits-b 2))
(define (pw-v-global-lits-main) (display pw-v-global-lits-b) (newline) (display pw-v-global-lits-c) (newline) 0)

;; pw-v-hash-real
(define (pw-v-hash-real-main) (let ((h (make-hash))) (hash-set! h 1 0.5) (hash-set! h 2 1.5) (display (+ (hash-ref h 1 0) (hash-ref h 2 0) (hash-ref h 3 0))) (newline)) 0)

;; pw-v-hash-widen
(define (pw-v-hash-widen-main) (let ((h (make-hash))) (hash-set! h 1 0) (do ((i 0 (+ i 1))) ((= i 4)) (hash-set! h 1 (+ (hash-ref h 1 0) 0.5))) (display (hash-ref h 1 0)) (newline)) 0)

;; pw-v-if-lambda
(define (pw-v-if-lambda-pick c f g x) (if c (f x) (g x)))
(define (pw-v-if-lambda-main) (display (pw-v-if-lambda-pick #t (lambda (x) (* x 0.5)) (lambda (x) x) 3)) (newline) (display (pw-v-if-lambda-pick #f (lambda (x) (* x 0.5)) (lambda (x) x) 3)) (newline) 0)

;; pw-v-list-param
(define (pw-v-list-param-f vec list) (+ vec list))
(define (pw-v-list-param-main) (display (pw-v-list-param-f 1 2)) (newline) 0)

;; pw-v-names-std
(define (pw-v-names-std-sum v n) (do ((i 0 (+ i 1)) (max 0.0 (+ max (vector-ref v i)))) ((= i n) max)))
(define (pw-v-names-std-count size) (* size 2))
(define (pw-v-names-std-swap end begin2) (- end begin2))
(define (pw-v-names-std-main) (display (pw-v-names-std-sum (make-vector 3 0.5) 3)) (newline) (display (pw-v-names-std-count 4)) (newline) (display (pw-v-names-std-swap 5 3)) (newline) 0)

;; pw-v-plus-nested-call
(define (pw-v-plus-nested-call-add a b) (+ a b))
(define (pw-v-plus-nested-call-g x y) (pw-v-plus-nested-call-add (pw-v-plus-nested-call-add x y) y))
(define (pw-v-plus-nested-call-main) (display (pw-v-plus-nested-call-g 1 0.5)) (newline) 0)

;; pw-v-plus-two-params
(define (pw-v-plus-two-params-add a b) (+ a b))
(define (pw-v-plus-two-params-main) (display (pw-v-plus-two-params-add 1 2.5)) (newline) (display (pw-v-plus-two-params-add 2.5 1)) (newline) (display (pw-v-plus-two-params-add 1 2)) (newline) 0)

;; pw-x-bits
(define (pw-x-bits-pop n) (let lp ((n n) (c 0)) (if (= n 0) c (lp (arithmetic-shift n -1) (+ c (bitwise-and n 1))))))
(define (pw-x-bits-main) (display (pw-x-bits-pop 1023)) (newline) (display (bitwise-not 5)) (newline) (display (bitwise-xor 7 2 1)) (newline) (display (+ 1 (bitwise-ior 8 1))) (newline) (display (arithmetic-shift -9 -1)) (newline) (display (arithmetic-shift 1 40)) (newline) 0)

;; pw-x-op-shadow
(define (pw-x-op-shadow-f max a b) (+ (max a b) 1))
(define (pw-x-op-shadow-add2 min) (* min 2))
(define (pw-x-op-shadow-main) (let ((g (lambda (a b) (- a b)))) (display (pw-x-op-shadow-f g 9 4)) (newline) (display (pw-x-op-shadow-add2 5)) (newline)) 0)

;; pw-x-ops-many
(define (pw-x-ops-many-red f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (pw-x-ops-many-cnt p v n x) (do ((i 0 (+ i 1)) (c 0 (if (p (vector-ref v i) x) (+ c 1) c))) ((= i n) c)))
(define (pw-x-ops-many-main) (let ((v (vector 1.5 2.0 0.5))) (display (pw-x-ops-many-red * 1 v 3)) (newline) (display (pw-x-ops-many-red max 0 v 3)) (newline) (display (pw-x-ops-many-red min 9 v 3)) (newline) (display (pw-x-ops-many-red - 0 v 3)) (newline) (display (pw-x-ops-many-cnt < v 3 1.8)) (newline) (let ((op (if (> 1 0) + *))) (display (op 3 4)) (newline))) 0)

;; pw-x-unary-values
(define (pw-x-unary-values-ap f x) (f x))
(define (pw-x-unary-values-main) (display (pw-x-unary-values-ap sqrt 16.0)) (newline) (display (pw-x-unary-values-ap abs -2.5)) (newline) (display (pw-x-unary-values-ap exp 0.0)) (newline) (display (vector-ref (vector-map sqrt (vector 4.0 9.0)) 1)) (newline) 0)

;; pw-x-vec-widen-2
(define (pw-x-vec-widen-2-st! v n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* x i))))
(define (pw-x-vec-widen-2-g v n x) (pw-x-vec-widen-2-st! v n x))
(define (pw-x-vec-widen-2-main) (let ((n 4)) (let ((v (make-vector n 0)) (w (make-vector n 0))) (pw-x-vec-widen-2-g v n 0.5) (display (vector-ref v 3)) (newline) (vector-set! w 0 7) (display (quotient (vector-ref w 0) 2)) (newline))) 0)

;; pw-x-void-cond
(define (pw-x-void-cond-f n) (let lp ((i 0)) (cond ((= i n) (display "done") (newline)) ((even? i) (display i) (lp (+ i 1))) (else (lp (+ i 1))))))
(define (pw-x-void-cond-main) (pw-x-void-cond-f 5) 0)

;; pw-x-void-loop
(define (pw-x-void-loop-f n) (let lp ((i 0)) (if (= i n) (newline) (begin (display i) (lp (+ i 1))))))
(define (pw-x-void-loop-g n) (if (= n 0) (display "end") (pw-x-void-loop-g (- n 1))))
(define (pw-x-void-loop-main) (pw-x-void-loop-f 4) (pw-x-void-loop-g 3) (newline) (let lp ((i 0) (a 0)) (if (= i 4) (begin (display a) (newline)) (lp (+ i 1) (+ a 0.5)))) 0)

;; pw-x-vv-grow
(define (pw-x-vv-grow-tri n) (let ((m (make-vector n (make-vector 0 0)))) (do ((i 0 (+ i 1))) ((= i n) m) (vector-set! m i (make-vector (+ i 1) i)))))
(define (pw-x-vv-grow-main) (let ((m (pw-x-vv-grow-tri 5)) (s 0)) (do ((i 0 (+ i 1))) ((= i 5)) (do ((j 0 (+ j 1))) ((> j i)) (set! s (+ s (vector-ref (vector-ref m i) j))))) (display s) (newline)) 0)

;; pw-y-int-vec-read-only
(define (pw-y-int-vec-read-only-f v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (* 0.5 (vector-ref v i))))) ((= i n) s)))
(define (pw-y-int-vec-read-only-main) (let ((n 4)) (let ((ix (make-vector n 0)) (w (make-vector n 1.5))) (vector-set! ix 1 3) (vector-set! w 3 7.5) (display (pw-y-int-vec-read-only-f ix n)) (newline) (display (vector-ref w (vector-ref ix 1))) (newline))) 0)

;; pw-y-swap-and-read
(define (pw-y-swap-and-read-f! v n) (let ((t (vector-ref v 0))) (vector-set! v 0 (vector-ref v (- n 1))) (vector-set! v (- n 1) t) (* 0.5 (vector-ref v 0))))
(define (pw-y-swap-and-read-main) (let ((n 4)) (let ((ix (make-vector n 0)) (w (make-vector n 1.5))) (vector-set! ix 3 2) (display (pw-y-swap-and-read-f! ix n)) (newline) (display (vector-ref w (vector-ref ix 0))) (newline))) 0)

;; pw-c-capture-then-set
(define (pw-c-capture-then-set-main) (let ((a 1)) (let ((g (lambda () (* a 10)))) (set! a 5) (display (g)) (newline))) 0)

;; pw-c-curry
(define (pw-c-curry-add a) (lambda (b) (lambda (c) (+ a (* 10 b) (* 100 c)))))
(define (pw-c-curry-main) (display (((pw-c-curry-add 1) 2) 3)) (newline) 0)

;; pw-c-fold-int-init
(define (pw-c-fold-int-init-fold f z v n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (f a (vector-ref v i))))))
(define (pw-c-fold-int-init-main) (display (pw-c-fold-int-init-fold (lambda (a x) (+ a x)) 0 (make-vector 5 0.3) 5)) (newline) 0)

;; pw-c-fold
(define (pw-c-fold-fold f z v n) (let lp ((i 0) (a z)) (if (= i n) a (lp (+ i 1) (f a (vector-ref v i))))))
(define (pw-c-fold-main) (let ((v (make-vector 5 2.0))) (display (pw-c-fold-fold (lambda (a x) (+ a x)) 0.0 v 5)) (newline) (display (pw-c-fold-fold (lambda (a x) (* a x)) 1.0 v 5)) (newline)) 0)

;; pw-c-loop-capture
(define (pw-c-loop-capture-main) (let ((fs (make-vector 3 (lambda (x) x)))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! fs i (lambda (x) (+ x i)))) (display ((vector-ref fs 0) 10)) (newline) (display ((vector-ref fs 2) 10)) (newline)) 0)

;; pw-c-poly-two-types
(define (pw-c-poly-two-types-tw f x) (f (f x)))
(define (pw-c-poly-two-types-main) (display (pw-c-poly-two-types-tw (lambda (x) (+ x 1)) 5)) (newline) (display (pw-c-poly-two-types-tw (lambda (x) (* x 1.5)) 2.0)) (newline) 0)

;; pw-c-two-share
(define (pw-c-two-share-main) (let ((a 0)) (let ((inc (lambda () (set! a (+ a 1)))) (get (lambda () a))) (inc) (inc) (display (get)) (newline) (display a) (newline))) 0)

;; pw-t-avg-int
(define (pw-t-avg-int-avg v n) (/ (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)) (* 1.0 n)))
(define (pw-t-avg-int-main) (let ((v (make-vector 4 3))) (vector-set! v 0 4) (display (pw-t-avg-int-avg v 4)) (newline)) 0)

;; pw-t-cond-noelse
(define (pw-t-cond-noelse-f x) (let ((r 0)) (cond ((> x 1) (set! r 1.5)) ((> x 0) (set! r 2))) r))
(define (pw-t-cond-noelse-main) (display (pw-t-cond-noelse-f 2)) (newline) (display (pw-t-cond-noelse-f 1)) (newline) (display (pw-t-cond-noelse-f 0)) (newline) 0)

;; pw-t-exact-int
(define (pw-t-exact-int-f x) (+ 1 (inexact->exact (floor (* x 10)))))
(define (pw-t-exact-int-main) (let ((v (make-vector 40 0))) (vector-set! v (pw-t-exact-int-f 0.35) 9) (display (vector-ref v 4)) (newline)) 0)

;; pw-t-half
(define (pw-t-half-half n) (/ n 2))
(define (pw-t-half-main) (display (exact->inexact (pw-t-half-half 6))) (newline) (display (pw-t-half-half 7.0)) (newline) 0)

;; pw-t-if-int-real-call
(define (pw-t-if-int-real-call-f x) (* x 1.5))
(define (pw-t-if-int-real-call-main) (display (pw-t-if-int-real-call-f 3)) (newline) (display (pw-t-if-int-real-call-f 2.0)) (newline) (display (+ 1 (pw-t-if-int-real-call-f 1))) (newline) 0)

;; pw-t-param-widen
(define (pw-t-param-widen-f a n) (let lp ((i 0) (a a)) (if (= i n) a (lp (+ i 1) (* a 0.5)))))
(define (pw-t-param-widen-main) (display (pw-t-param-widen-f 1 3)) (newline) 0)

;; pw-t-real-index
(define (pw-t-real-index-f n) (let ((c (floor (/ n 2.0)))) (* c 1.0)))
(define (pw-t-real-index-main) (display (pw-t-real-index-f 7)) (newline) (display (quotient 7 2)) (newline) (display (pw-t-real-index-f -7)) (newline) 0)

;; pw-t-set-param-real
(define (pw-t-set-param-real-f a) (set! a (* a 0.5)) a)
(define (pw-t-set-param-real-main) (display (pw-t-set-param-real-f 3)) (newline) 0)

;; pw-t-vec-widen-callee
(define (pw-t-vec-widen-callee-st! v i x) (vector-set! v i x))
(define (pw-t-vec-widen-callee-main) (let ((v (make-vector 3 0))) (pw-t-vec-widen-callee-st! v 1 2.5) (display (vector-ref v 1)) (newline)) 0)

;; pw-t-vec-widen
(define (pw-t-vec-widen-f n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (/ i 4.0))) v))
(define (pw-t-vec-widen-main) (let ((v (pw-t-vec-widen-f 5))) (display (vector-ref v 1)) (newline) (display (vector-ref v 3)) (newline)) 0)

;; pw-bit-ops
(define (pw-bit-ops-f a b) (+ (bitwise-and a b) (* 100 (bitwise-ior a b)) (* 10000 (bitwise-xor a b)) (arithmetic-shift a 3) (arithmetic-shift a -1)))
(define (pw-bit-ops-main) (display (pw-bit-ops-f 12 10)) (newline) 0)

;; pw-vec-of-vec
(define (pw-vec-of-vec-f n) (let ((m (make-vector n (make-vector 0 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i)))) (vector-set! (vector-ref m 1) 0 9.0) (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 2) 0))))
(define (pw-vec-of-vec-main) (display (pw-vec-of-vec-f 4)) (newline) 0)

;; pw-int-then-real
(define (pw-int-then-real-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s 0.5))) s))
(define (pw-int-then-real-main) (display (pw-int-then-real-f 5)) (newline) 0)

;; pw-do-int-init-real
(define (pw-do-int-init-real-f v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (pw-do-int-init-real-main) (display (pw-do-int-init-real-f (make-vector 5 0.3) 5)) (newline) 0)

;; pw-min-max-mix
(define (pw-min-max-mix-f a b) (+ (min a b) (max a b 1)))
(define (pw-min-max-mix-main) (display (pw-min-max-mix-f 3 2.5)) (newline) (display (min 4 2 8)) (newline) (display (max 1.5 -2.0)) (newline) 0)

;; pw-i-loop-from-index: a loop's variable that starts from an index and turns real
(define (pw-i-loop-from-index-f v n) (let ((s (vector-ref v n))) (let loop ((n n) (k 0)) (if (= k 3) (+ s n) (loop (/ n 2.0) (+ k 1))))))
(define (pw-i-loop-from-index-g v n) (let ((r (let loop ((m n) (k 0)) (if (= k 3) m (loop (/ m 2.0) (+ k 1)))))) (+ r (vector-ref v n))))
(define (pw-i-loop-from-index-h v n) (let ((s (vector-ref v n))) (do ((m n (* m 0.5)) (k 0 (+ k 1))) ((= k 2) (+ s m)))))
(define (pw-i-loop-from-index-in-a-loop v n) (let loop ((i 0) (s 0.0)) (if (= i n) s (loop (+ i 1) (+ s (let inner ((i i) (k 0)) (if (= k 2) (+ i (vector-ref v k)) (inner (/ i 4.0) (+ k 1)))))))))
(define (pw-i-loop-from-index-sums v n) (let ((w (make-vector n 1.5))) (let loop ((x n) (i 0)) (if (= i n) (+ x (vector-ref w 0)) (loop (- x (vector-ref v i)) (+ i 1))))))
(define (pw-i-loop-from-index-main) (let ((v (vector 1.5 2.5 3.5 4.5)))
  (display (pw-i-loop-from-index-f v 2)) (newline) (display (pw-i-loop-from-index-g v 3)) (newline) (display (pw-i-loop-from-index-h v 1)) (newline) (display (pw-i-loop-from-index-in-a-loop v 4)) (newline) (display (pw-i-loop-from-index-sums v 4)) (newline)) 0)

;; pw-i-index-handed-on: an index handed to a function that takes a real
(define (pw-i-index-handed-on-half x) (* x 0.5))
(define (pw-i-index-handed-on-f v n) (let ((a (pw-i-index-handed-on-half n))) (+ a (vector-ref v n))))
(define (pw-i-index-handed-on-g v n k) (let ((a (pw-i-index-handed-on-third (+ n k)))) (+ a (vector-ref v (+ n k)))))
(define (pw-i-index-handed-on-third x) (/ x 4.0))
(define (pw-i-index-handed-on-h v n) (let ((k (quotient n 2))) (+ (pw-i-index-handed-on-half k) (pw-i-index-handed-on-half n) (vector-ref v k) (vector-ref v (- n k)))))
(define pw-i-index-handed-on-top 3)
(define (pw-i-index-handed-on-t v) (let ((m pw-i-index-handed-on-top)) (set! m (pw-i-index-handed-on-half m)) (+ m (vector-ref v pw-i-index-handed-on-top))))
(define (pw-i-index-handed-on-main) (let ((v (vector 1.5 2.5 3.5 4.5)))
  (display (pw-i-index-handed-on-f v 2)) (newline) (display (pw-i-index-handed-on-g v 2 1)) (newline) (display (pw-i-index-handed-on-h v 3)) (newline) (display (pw-i-index-handed-on-t v)) (newline)) 0)

;; pw-i-index-then-real: a variable that starts from an index and is given reals
(define (pw-i-index-then-real-f v n) (let ((s (vector-ref v n)) (m n)) (set! m (* m 0.5)) (+ s m)))
(define (pw-i-index-then-real-g v n) (let ((m n) (s 0.0)) (do ((i 0 (+ i 1))) ((= i 2)) (set! s (+ s m)) (set! m (* m 0.5))) (+ s (vector-ref v n))))
(define (pw-i-index-then-real-h v n) (let* ((d (/ n 2.0)) (m n)) (set! m (+ m d)) (+ m (vector-ref v (- n 1)))))
(define (pw-i-index-then-real-main) (let ((v (vector 1.5 2.5 3.5 4.5)))
  (display (pw-i-index-then-real-f v 2)) (newline) (display (pw-i-index-then-real-g v 3)) (newline) (display (pw-i-index-then-real-h v 3)) (newline)) 0)

;; pw-i-loop-named-like-real: a loop's variable that has the name of the real it starts from
(define (pw-i-loop-named-like-real-f x) (let loop ((x x) (k 0)) (if (= k 2) x (loop (+ x 1) (+ k 1)))))
(define (pw-i-loop-named-like-real-g x n) (do ((x x (+ x 2)) (n n (- n 1))) ((= n 0) x)))
(define (pw-i-loop-named-like-real-main) (display (pw-i-loop-named-like-real-f 1.5)) (newline) (display (pw-i-loop-named-like-real-g 0.25 3)) (newline) 0)

(define (main)
  (display "pw-w-acc-lambda") (newline)
  (pw-w-acc-lambda-main)
  (display "pw-w-do-fold") (newline)
  (pw-w-do-fold-main)
  (display "pw-w-integ") (newline)
  (pw-w-integ-main)
  (display "pw-w-lambda-half-real") (newline)
  (pw-w-lambda-half-real-main)
  (display "pw-w-lambda-half") (newline)
  (pw-w-lambda-half-main)
  (display "pw-w-let-int-var") (newline)
  (pw-w-let-int-var-main)
  (display "pw-w-local-hof") (newline)
  (pw-w-local-hof-main)
  (display "pw-w-max-by") (newline)
  (pw-w-max-by-main)
  (display "pw-w-named-fn") (newline)
  (pw-w-named-fn-main)
  (display "pw-w-newton-loop") (newline)
  (pw-w-newton-loop-main)
  (display "pw-w-newton") (newline)
  (pw-w-newton-main)
  (display "pw-w-no-hof") (newline)
  (pw-w-no-hof-main)
  (display "pw-w-rec-arg-vec") (newline)
  (pw-w-rec-arg-vec-main)
  (display "pw-w-rec-arg") (newline)
  (pw-w-rec-arg-main)
  (display "pw-w-ret-lambda-num") (newline)
  (pw-w-ret-lambda-num-main)
  (display "pw-w-set-fold") (newline)
  (pw-w-set-fold-main)
  (display "pw-w-vec-init") (newline)
  (pw-w-vec-init-main)
  (display "pw-v-binop-direct") (newline)
  (pw-v-binop-direct-main)
  (display "pw-v-binop-lits-swapped") (newline)
  (pw-v-binop-lits-swapped-main)
  (display "pw-v-deep-let") (newline)
  (pw-v-deep-let-main)
  (display "pw-v-fold-abs") (newline)
  (pw-v-fold-abs-main)
  (display "pw-v-fold-builtin") (newline)
  (pw-v-fold-builtin-main)
  (display "pw-v-fold-min-inf") (newline)
  (pw-v-fold-min-inf-main)
  (display "pw-v-fold-mul") (newline)
  (pw-v-fold-mul-main)
  (display "pw-v-fold-two-vec") (newline)
  (pw-v-fold-two-vec-main)
  (display "pw-v-global-lits") (newline)
  (pw-v-global-lits-main)
  (display "pw-v-hash-real") (newline)
  (pw-v-hash-real-main)
  (display "pw-v-hash-widen") (newline)
  (pw-v-hash-widen-main)
  (display "pw-v-if-lambda") (newline)
  (pw-v-if-lambda-main)
  (display "pw-v-list-param") (newline)
  (pw-v-list-param-main)
  (display "pw-v-names-std") (newline)
  (pw-v-names-std-main)
  (display "pw-v-plus-nested-call") (newline)
  (pw-v-plus-nested-call-main)
  (display "pw-v-plus-two-params") (newline)
  (pw-v-plus-two-params-main)
  (display "pw-x-bits") (newline)
  (pw-x-bits-main)
  (display "pw-x-op-shadow") (newline)
  (pw-x-op-shadow-main)
  (display "pw-x-ops-many") (newline)
  (pw-x-ops-many-main)
  (display "pw-x-unary-values") (newline)
  (pw-x-unary-values-main)
  (display "pw-x-vec-widen-2") (newline)
  (pw-x-vec-widen-2-main)
  (display "pw-x-void-cond") (newline)
  (pw-x-void-cond-main)
  (display "pw-x-void-loop") (newline)
  (pw-x-void-loop-main)
  (display "pw-x-vv-grow") (newline)
  (pw-x-vv-grow-main)
  (display "pw-y-int-vec-read-only") (newline)
  (pw-y-int-vec-read-only-main)
  (display "pw-y-swap-and-read") (newline)
  (pw-y-swap-and-read-main)
  (display "pw-c-capture-then-set") (newline)
  (pw-c-capture-then-set-main)
  (display "pw-c-curry") (newline)
  (pw-c-curry-main)
  (display "pw-c-fold-int-init") (newline)
  (pw-c-fold-int-init-main)
  (display "pw-c-fold") (newline)
  (pw-c-fold-main)
  (display "pw-c-loop-capture") (newline)
  (pw-c-loop-capture-main)
  (display "pw-c-poly-two-types") (newline)
  (pw-c-poly-two-types-main)
  (display "pw-c-two-share") (newline)
  (pw-c-two-share-main)
  (display "pw-t-avg-int") (newline)
  (pw-t-avg-int-main)
  (display "pw-t-cond-noelse") (newline)
  (pw-t-cond-noelse-main)
  (display "pw-t-exact-int") (newline)
  (pw-t-exact-int-main)
  (display "pw-t-half") (newline)
  (pw-t-half-main)
  (display "pw-t-if-int-real-call") (newline)
  (pw-t-if-int-real-call-main)
  (display "pw-t-param-widen") (newline)
  (pw-t-param-widen-main)
  (display "pw-t-real-index") (newline)
  (pw-t-real-index-main)
  (display "pw-t-set-param-real") (newline)
  (pw-t-set-param-real-main)
  (display "pw-t-vec-widen-callee") (newline)
  (pw-t-vec-widen-callee-main)
  (display "pw-t-vec-widen") (newline)
  (pw-t-vec-widen-main)
  (display "pw-bit-ops") (newline)
  (pw-bit-ops-main)
  (display "pw-vec-of-vec") (newline)
  (pw-vec-of-vec-main)
  (display "pw-int-then-real") (newline)
  (pw-int-then-real-main)
  (display "pw-do-int-init-real") (newline)
  (pw-do-int-init-real-main)
  (display "pw-min-max-mix") (newline)
  (pw-min-max-mix-main)
  (display "pw-i-loop-from-index") (newline)
  (pw-i-loop-from-index-main)
  (display "pw-i-index-handed-on") (newline)
  (pw-i-index-handed-on-main)
  (display "pw-i-index-then-real") (newline)
  (pw-i-index-then-real-main)
  (display "pw-i-loop-named-like-real") (newline)
  (pw-i-loop-named-like-real-main)
  0)
