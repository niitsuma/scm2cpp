;; Small programs, one form each: arguments that affect one another, or and and used for their value.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; po4-e-and-value
(define (po4-e-and-value-f a b) (let ((r (and a b))) (if r 1 0)))
(define (po4-e-and-value-main) (display (po4-e-and-value-f #t #f)) (newline) (display (po4-e-and-value-f #t #t)) (newline) 0)

;; po4-e-or-value
(define (po4-e-or-value-f x) (or (and (> x 3) (* x 2)) 100))
(define (po4-e-or-value-main) (display (po4-e-or-value-f 5)) (newline) (display (po4-e-or-value-f 1)) (newline) 0)

;; po4-e-order-args
(define po4-e-order-args-c 0)
(define (po4-e-order-args-tick) (set! po4-e-order-args-c (+ po4-e-order-args-c 1)) po4-e-order-args-c)
(define (po4-e-order-args-main) (let* ((a (po4-e-order-args-tick)) (b (po4-e-order-args-tick))) (display (- (* 10 a) b)) (newline)) (display (+ (* 100 (po4-e-order-args-tick)) (* 10 (po4-e-order-args-tick)) (po4-e-order-args-tick))) (newline) 0)

;; po4-e-order-call
(define po4-e-order-call-c 0)
(define (po4-e-order-call-tick) (set! po4-e-order-call-c (+ po4-e-order-call-c 1)) po4-e-order-call-c)
(define (po4-e-order-call-g a b d) (+ (* 100 a) (* 10 b) d))
(define (po4-e-order-call-main) (display (po4-e-order-call-g (po4-e-order-call-tick) (po4-e-order-call-tick) (po4-e-order-call-tick))) (newline) (let ((v (vector (po4-e-order-call-tick) (po4-e-order-call-tick)))) (display (vector-ref v 0)) (newline)) 0)

;; po4-e-order-let
(define po4-e-order-let-c 0)
(define (po4-e-order-let-tick) (set! po4-e-order-let-c (+ po4-e-order-let-c 1)) po4-e-order-let-c)
(define (po4-e-order-let-main) (let ((a (po4-e-order-let-tick)) (b (po4-e-order-let-tick)) (d (po4-e-order-let-tick))) (display (+ (* 100 a) (* 10 b) d)) (newline)) (let loop ((i 0) (a (po4-e-order-let-tick)) (b (po4-e-order-let-tick))) (if (< i 2) (loop (+ i 1) (po4-e-order-let-tick) (po4-e-order-let-tick)) (begin (display (+ (* 100 a) b)) (newline)))) 0)

;; po4-v-do-closure-each
(define (po4-v-do-closure-each-f n) (let ((fs (make-vector 3 (lambda () 0)))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! fs i (lambda () (* i 10)))) (+ ((vector-ref fs 1)) ((vector-ref fs 2)) n)))
(define (po4-v-do-closure-each-main) (display (po4-v-do-closure-each-f 1)) (newline) 0)

;; po4-v-do-result-multi
(define (po4-v-do-result-multi-f n) (do ((i 0 (+ i 1)) (s 0 (+ s i))) ((= i n) (set! s (* s 2)) (+ s 1))))
(define (po4-v-do-result-multi-main) (display (po4-v-do-result-multi-f 5)) (newline) 0)

;; po4-v-or-chain
(define (po4-v-or-chain-f x y) (or (and (> x 0) x) (and (> y 0) y) -1))
(define (po4-v-or-chain-main) (display (po4-v-or-chain-f 5 6)) (newline) (display (po4-v-or-chain-f -5 6)) (newline) (display (po4-v-or-chain-f -5 -6)) (newline) 0)

;; po4-v-or-default
(define (po4-v-or-default-f x) (let ((r (or (if (> x 3) x #f) 9))) (+ r 1)))
(define (po4-v-or-default-main) (display (po4-v-or-default-f 7)) (newline) (display (po4-v-or-default-f 1)) (newline) 0)

;; po4-v-order-closure
(define (po4-v-order-closure-main) (let* ((n 0) (nx (lambda () (set! n (+ n 1)) n)) (g (lambda (a b) (- (* 10 a) b)))) (display (g (nx) (nx))) (newline)) 0)

;; po4-v-order-inner-set
(define (po4-v-order-inner-set-f x) (+ x (begin (set! x (* x 2)) x) x))
(define (po4-v-order-inner-set-main) (display (po4-v-order-inner-set-f 3)) (newline) 0)

;; po4-v-order-ops
(define po4-v-order-ops-c 0)
(define (po4-v-order-ops-tick) (set! po4-v-order-ops-c (+ po4-v-order-ops-c 1)) po4-v-order-ops-c)
(define (po4-v-order-ops-main) (display (- (po4-v-order-ops-tick) (* 10 (po4-v-order-ops-tick)))) (newline) (display (+ (* 100 (po4-v-order-ops-tick)) (po4-v-order-ops-tick))) (newline) (display (if (< (po4-v-order-ops-tick) (po4-v-order-ops-tick)) 1 0)) (newline) (display (max (* 10 (po4-v-order-ops-tick)) (po4-v-order-ops-tick))) (newline) 0)

;; po4-v-order-rand
(define po4-v-order-rand-seed 1)
(define (po4-v-order-rand-rnd) (set! po4-v-order-rand-seed (modulo (+ (* po4-v-order-rand-seed 1103) 12345) 65536)) po4-v-order-rand-seed)
(define (po4-v-order-rand-g a b) (- a b))
(define (po4-v-order-rand-main) (display (po4-v-order-rand-g (po4-v-order-rand-rnd) (po4-v-order-rand-rnd))) (newline) (display (+ (* 2 (po4-v-order-rand-rnd)) (po4-v-order-rand-rnd))) (newline) 0)

;; po4-v-order-vset
(define po4-v-order-vset-c 0)
(define (po4-v-order-vset-tick) (set! po4-v-order-vset-c (+ po4-v-order-vset-c 1)) po4-v-order-vset-c)
(define (po4-v-order-vset-main) (let ((v (make-vector 9 0))) (vector-set! v (po4-v-order-vset-tick) (po4-v-order-vset-tick)) (display (vector-ref v 1)) (newline) (display (vector-ref v 2)) (newline)) 0)

;; po4-o-and-arm
(define po4-o-and-arm-c 0)
(define (po4-o-and-arm-tick) (set! po4-o-and-arm-c (+ po4-o-and-arm-c 1)) po4-o-and-arm-c)
(define (po4-o-and-arm-g a b) (- (* 10 a) b))
(define (po4-o-and-arm-f x) (if (and (> x 0) (> (po4-o-and-arm-g (po4-o-and-arm-tick) (po4-o-and-arm-tick)) 100)) 1 2))
(define (po4-o-and-arm-main) (display (po4-o-and-arm-f 0)) (newline) (display po4-o-and-arm-c) (newline) (display (po4-o-and-arm-f 1)) (newline) (display po4-o-and-arm-c) (newline) 0)

;; po4-o-boxmuller
(define po4-o-boxmuller-seed 1)
(define (po4-o-boxmuller-rnd) (set! po4-o-boxmuller-seed (modulo (+ (* po4-o-boxmuller-seed 1103515245) 12345) 2147483648)) (/ (+ po4-o-boxmuller-seed 1.0) 2147483649.0))
(define (po4-o-boxmuller-normal) (* (sqrt (* -2.0 (log (po4-o-boxmuller-rnd)))) (cos (* 6.283185307179586 (po4-o-boxmuller-rnd)))))
(define (po4-o-boxmuller-main) (display (po4-o-boxmuller-normal)) (newline) (display (+ (* 3.0 (po4-o-boxmuller-normal)) (po4-o-boxmuller-normal))) (newline) 0)

;; po4-o-cond-test
(define po4-o-cond-test-c 0)
(define (po4-o-cond-test-tick) (set! po4-o-cond-test-c (+ po4-o-cond-test-c 1)) po4-o-cond-test-c)
(define (po4-o-cond-test-g a b) (- (* 10 a) b))
(define (po4-o-cond-test-f x) (cond ((> x 5) 1) ((> (po4-o-cond-test-g (po4-o-cond-test-tick) (po4-o-cond-test-tick)) 7) po4-o-cond-test-c) (else (po4-o-cond-test-g (po4-o-cond-test-tick) (po4-o-cond-test-tick)))))
(define (po4-o-cond-test-main) (display (po4-o-cond-test-f 9)) (newline) (display po4-o-cond-test-c) (newline) (display (po4-o-cond-test-f 1)) (newline) (display po4-o-cond-test-c) (newline) 0)

;; po4-o-do-step
(define po4-o-do-step-c 0)
(define (po4-o-do-step-tick) (set! po4-o-do-step-c (+ po4-o-do-step-c 1)) po4-o-do-step-c)
(define (po4-o-do-step-g a b) (- (* 10 a) b))
(define (po4-o-do-step-main) (do ((i 0 (+ i 1)) (s 0 (+ s (po4-o-do-step-g (po4-o-do-step-tick) (po4-o-do-step-tick))))) ((= i 5) (display s) (newline))) (display po4-o-do-step-c) (newline) 0)

;; po4-o-do-test
(define po4-o-do-test-c 0)
(define (po4-o-do-test-tick) (set! po4-o-do-test-c (+ po4-o-do-test-c 1)) po4-o-do-test-c)
(define (po4-o-do-test-g a b) (- (* 10 a) b))
(define (po4-o-do-test-main) (do ((i 0 (+ i 1))) ((> (po4-o-do-test-g (po4-o-do-test-tick) (po4-o-do-test-tick)) 60) (display i) (newline)) (set! po4-o-do-test-c (+ po4-o-do-test-c 1))) (display po4-o-do-test-c) (newline) 0)

;; po4-o-hof
(define (po4-o-hof-twice f x) (+ (* 10 (f x)) (f (+ x 1))))
(define (po4-o-hof-main) (let ((n 0)) (display (po4-o-hof-twice (lambda (x) (set! n (+ n x)) n) 3)) (newline)) (display (po4-o-hof-twice (lambda (x) (* x x)) 3)) (newline) 0)

;; po4-o-if-arm
(define po4-o-if-arm-c 0)
(define (po4-o-if-arm-tick) (set! po4-o-if-arm-c (+ po4-o-if-arm-c 1)) po4-o-if-arm-c)
(define (po4-o-if-arm-g a b) (- (* 10 a) b))
(define (po4-o-if-arm-f x) (if (> x 0) (po4-o-if-arm-g (po4-o-if-arm-tick) (po4-o-if-arm-tick)) 7))
(define (po4-o-if-arm-main) (display (po4-o-if-arm-f 0)) (newline) (display po4-o-if-arm-c) (newline) (display (po4-o-if-arm-f 1)) (newline) (display po4-o-if-arm-c) (newline) 0)

;; po4-o-in-loop-body
(define po4-o-in-loop-body-c 0)
(define (po4-o-in-loop-body-tick) (set! po4-o-in-loop-body-c (+ po4-o-in-loop-body-c 1)) po4-o-in-loop-body-c)
(define (po4-o-in-loop-body-main) (let ((v (make-vector 6 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! v (- (po4-o-in-loop-body-tick) 1) (* 2 (po4-o-in-loop-body-tick)))) (do ((i 0 (+ i 1))) ((= i 6)) (set! s (+ (* 10 s) (vector-ref v i)))) (display s) (newline)) 0)

;; po4-o-memo-fib
(define po4-o-memo-fib-tab (make-vector 60 -1))
(define (po4-o-memo-fib-fib n) (if (< n 2) n (if (>= (vector-ref po4-o-memo-fib-tab n) 0) (vector-ref po4-o-memo-fib-tab n) (let ((r (+ (po4-o-memo-fib-fib (- n 1)) (po4-o-memo-fib-fib (- n 2))))) (vector-set! po4-o-memo-fib-tab n r) r))))
(define (po4-o-memo-fib-main) (display (po4-o-memo-fib-fib 40)) (newline) 0)

;; po4-o-real-rng
(define po4-o-real-rng-seed 1)
(define (po4-o-real-rng-rnd) (set! po4-o-real-rng-seed (modulo (+ (* po4-o-real-rng-seed 1103515245) 12345) 2147483648)) (/ po4-o-real-rng-seed 2147483648.0))
(define (po4-o-real-rng-main) (let loop ((i 0) (k 0)) (if (= i 1000) (begin (display k) (newline)) (let ((x (- (po4-o-real-rng-rnd) (* 2.0 (po4-o-real-rng-rnd))))) (loop (+ i 1) (if (> x 0.0) (+ k 1) k))))) 0)

;; po4-o-recur-tree
(define po4-o-recur-tree-cnt 0)
(define (po4-o-recur-tree-walk d) (set! po4-o-recur-tree-cnt (+ po4-o-recur-tree-cnt 1)) (if (= d 0) po4-o-recur-tree-cnt (- (po4-o-recur-tree-walk (- d 1)) (po4-o-recur-tree-walk (- d 1)))))
(define (po4-o-recur-tree-main) (display (po4-o-recur-tree-walk 6)) (newline) (display po4-o-recur-tree-cnt) (newline) 0)

;; po4-o-row-place
(define (po4-o-row-place-bump! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) (vector-ref v 0))
(define (po4-o-row-place-put! r i x) (vector-set! r i x))
(define (po4-o-row-place-main) (let ((m (make-vector 3 (make-vector 4 0))) (v (vector 0 0))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 4 i))) (po4-o-row-place-put! (vector-ref m (po4-o-row-place-bump! v)) (po4-o-row-place-bump! v) 9) (vector-set! (vector-ref m (vector-ref v 0)) (vector-ref v 0) (po4-o-row-place-bump! v)) (display (vector-ref (vector-ref m 1) 2)) (newline) (display (vector-ref (vector-ref m 2) 2)) (newline)) 0)

;; po4-o-vec-arg
(define (po4-o-vec-arg-bump! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) (vector-ref v 0))
(define (po4-o-vec-arg-f v) (+ (* 100 (vector-ref v 0)) (* 10 (po4-o-vec-arg-bump! v)) (vector-ref v 0)))
(define (po4-o-vec-arg-main) (let ((v (vector 1 2))) (display (po4-o-vec-arg-f v)) (newline)) 0)

;; po4-x-do-results
(define (po4-x-do-results-main) (let ((v (make-vector 3 0))) (display (do ((i 0 (+ i 1)) (s 0.5 (+ s i))) ((= i 4) (vector-set! v 0 7) (display "end") (newline) (* s 2)))) (newline) (display (vector-ref v 0)) (newline)) 0)

;; po4-x-or-call
(define (po4-x-or-call-sq x) (* x x))
(define (po4-x-or-call-f x) (or (and (> x 3) x) (po4-x-or-call-sq x)))
(define (po4-x-or-call-main) (display (po4-x-or-call-f 7)) (newline) (display (po4-x-or-call-f 2)) (newline) 0)

;; po4-x-or-forms
(define (po4-x-or-forms-f x y) (+ 1 (or (if (> x 3) x #f) (and (> y 2) (< y 9) (* y 2)) (- x y))))
(define (po4-x-or-forms-g x) (let ((r (or (and (= x 0) 0) 5))) r))
(define (po4-x-or-forms-h x) (if (or (> x 3) (< x 0)) 1 0))
(define (po4-x-or-forms-main) (display (po4-x-or-forms-f 5 1)) (newline) (display (po4-x-or-forms-f 1 5)) (newline) (display (po4-x-or-forms-f 1 1)) (newline) (display (po4-x-or-forms-g 0)) (newline) (display (po4-x-or-forms-g 1)) (newline) (display (po4-x-or-forms-h 4)) (newline) (display (po4-x-or-forms-h 1)) (newline) 0)

;; po4-x-or-real
(define (po4-x-or-real-f x) (or (and (> x 0.5) (* x 2.0)) 0.25))
(define (po4-x-or-real-main) (display (po4-x-or-real-f 1.0)) (newline) (display (po4-x-or-real-f 0.1)) (newline) 0)

;; po4-x-or-ret-bool
(define (po4-x-or-ret-bool-f x) (or (> x 3) (= x 0)))
(define (po4-x-or-ret-bool-main) (display (if (po4-x-or-ret-bool-f 0) 1 0)) (newline) (display (if (po4-x-or-ret-bool-f 1) 1 0)) (newline) 0)

(define (main)
  (display "po4-e-and-value") (newline)
  (po4-e-and-value-main)
  (display "po4-e-or-value") (newline)
  (po4-e-or-value-main)
  (display "po4-e-order-args") (newline)
  (po4-e-order-args-main)
  (display "po4-e-order-call") (newline)
  (po4-e-order-call-main)
  (display "po4-e-order-let") (newline)
  (po4-e-order-let-main)
  (display "po4-v-do-closure-each") (newline)
  (po4-v-do-closure-each-main)
  (display "po4-v-do-result-multi") (newline)
  (po4-v-do-result-multi-main)
  (display "po4-v-or-chain") (newline)
  (po4-v-or-chain-main)
  (display "po4-v-or-default") (newline)
  (po4-v-or-default-main)
  (display "po4-v-order-closure") (newline)
  (po4-v-order-closure-main)
  (display "po4-v-order-inner-set") (newline)
  (po4-v-order-inner-set-main)
  (display "po4-v-order-ops") (newline)
  (po4-v-order-ops-main)
  (display "po4-v-order-rand") (newline)
  (po4-v-order-rand-main)
  (display "po4-v-order-vset") (newline)
  (po4-v-order-vset-main)
  (display "po4-o-and-arm") (newline)
  (po4-o-and-arm-main)
  (display "po4-o-boxmuller") (newline)
  (po4-o-boxmuller-main)
  (display "po4-o-cond-test") (newline)
  (po4-o-cond-test-main)
  (display "po4-o-do-step") (newline)
  (po4-o-do-step-main)
  (display "po4-o-do-test") (newline)
  (po4-o-do-test-main)
  (display "po4-o-hof") (newline)
  (po4-o-hof-main)
  (display "po4-o-if-arm") (newline)
  (po4-o-if-arm-main)
  (display "po4-o-in-loop-body") (newline)
  (po4-o-in-loop-body-main)
  (display "po4-o-memo-fib") (newline)
  (po4-o-memo-fib-main)
  (display "po4-o-real-rng") (newline)
  (po4-o-real-rng-main)
  (display "po4-o-recur-tree") (newline)
  (po4-o-recur-tree-main)
  (display "po4-o-row-place") (newline)
  (po4-o-row-place-main)
  (display "po4-o-vec-arg") (newline)
  (po4-o-vec-arg-main)
  (display "po4-x-do-results") (newline)
  (po4-x-do-results-main)
  (display "po4-x-or-call") (newline)
  (po4-x-or-call-main)
  (display "po4-x-or-forms") (newline)
  (po4-x-or-forms-main)
  (display "po4-x-or-real") (newline)
  (po4-x-or-real-main)
  (display "po4-x-or-ret-bool") (newline)
  (po4-x-or-ret-bool-main)
  0)
