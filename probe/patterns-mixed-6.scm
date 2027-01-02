;; Small programs, one form each: hash tables, infinities, rounding, closures over vectors, swapped vectors and rows.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pr-b-closure-two
(define (pr-b-closure-two-acc n) (lambda (x) (set! n (+ n x)) n))
(define (pr-b-closure-two-main) (let ((a (pr-b-closure-two-acc 10)) (b (pr-b-closure-two-acc 100))) (a 1) (b 1) (a 5) (display (a 0)) (newline) (display (b 0)) (newline)) 0)

;; pr-b-closure-vector
(define (pr-b-closure-vector-mk v) (lambda (i) (* 2 (vector-ref v i))))
(define (pr-b-closure-vector-main) (let* ((v (vector 1 2 3)) (g (pr-b-closure-vector-mk v))) (vector-set! v 1 50) (display (g 1)) (newline)) 0)

;; pr-b-deep-if
(define (pr-b-deep-if-f x) (if (< x 0) (if (< x -10) -2 -1) (if (> x 10) (if (> x 100) 3 2) (if (= x 0) 0 1))))
(define (pr-b-deep-if-main) (display (+ (pr-b-deep-if-f -20) (* 10 (pr-b-deep-if-f -3)) (* 100 (pr-b-deep-if-f 0)) (* 1000 (pr-b-deep-if-f 50)) (* 10000 (pr-b-deep-if-f 500)))) (newline) 0)

;; pr-b-even-real
(define (pr-b-even-real-f n) (if (even? n) (quotient n 2) (+ (* 3 n) 1)))
(define (pr-b-even-real-main) (display (pr-b-even-real-f 6)) (newline) (display (pr-b-even-real-f 7)) (newline) 0)

;; pr-b-exact-round
(define (pr-b-exact-round-main) (display (inexact->exact (round 2.5))) (newline) (display (inexact->exact (round -3.5))) (newline) (display (inexact->exact (truncate -3.7))) (newline) (display (inexact->exact (ceiling 3.2))) (newline) 0)

;; pr-b-expt-big
(define (pr-b-expt-big-f b n) (expt b n))
(define (pr-b-expt-big-main) (display (pr-b-expt-big-f 3 30)) (newline) (display (pr-b-expt-big-f 2 62)) (newline) (display (pr-b-expt-big-f 0.5 3)) (newline) 0)

;; pr-b-gcd-neg
(define (pr-b-gcd-neg-main) (display (gcd 12 -18)) (newline) (display (lcm 4 6)) (newline) (display (gcd 0 5)) (newline) 0)

;; pr-b-hash-iter
(define (pr-b-hash-iter-main) (let ((h (make-hash)) (v (vector 3 1 3 2 3 1))) (do ((i 0 (+ i 1))) ((= i 6)) (hash-set! h (vector-ref v i) (+ 1 (hash-ref h (vector-ref v i) 0)))) (display (hash-ref h 3 0)) (newline) (display (if (hash-has-key? h 9) 1 0)) (newline)) 0)

;; pr-b-hash-param
(define (pr-b-hash-param-add! h k x) (hash-set! h k (+ x (hash-ref h k 0))))
(define (pr-b-hash-param-main) (let ((h (make-hash))) (pr-b-hash-param-add! h 1 5) (pr-b-hash-param-add! h 1 6) (display (hash-ref h 1 0)) (newline)) 0)

;; pr-b-hash-str
(define (pr-b-hash-str-main) (let ((h (make-hash))) (hash-set! h "a" 1.5) (hash-set! h "b" 2) (display (+ (hash-ref h "a" 0) (hash-ref h "b" 0))) (newline)) 0)

;; pr-b-int-of-real
(define (pr-b-int-of-real-f x n) (inexact->exact (floor (* x n))))
(define (pr-b-int-of-real-main) (let ((c (make-vector 4 0))) (do ((i 0 (+ i 1))) ((= i 20)) (let ((k (pr-b-int-of-real-f (/ i 20.0) 4))) (vector-set! c k (+ 1 (vector-ref c k))))) (display (vector-ref c 0)) (newline) (display (vector-ref c 3)) (newline)) 0)

;; pr-b-loop-swap-args
(define (pr-b-loop-swap-args-f n a b) (if (= n 0) (+ (* 100 (vector-ref a 0)) (vector-ref b 0)) (begin (vector-set! b 0 (+ 1 (vector-ref a 0))) (pr-b-loop-swap-args-f (- n 1) b a))))
(define (pr-b-loop-swap-args-main) (display (pr-b-loop-swap-args-f 5 (vector 1) (vector 0))) (newline) 0)

;; pr-b-nan
(define (pr-b-nan-main) (let ((x (- +inf.0 +inf.0))) (display (if (= x x) 1 0)) (newline) (display (if (< x 1.0) 1 0)) (newline) (display (if (> (max 1.0 2.0) x) 1 0)) (newline)) 0)

;; pr-b-nan-max: a NaN on either side of max and min, and one among the elements of a vector; eqv? and equal? find it
;;[ja] max と min のどちら側に NaN があっても、結果は NaN。ベクトルの要素に 1 つ混ざっていても同じ。eqv? と equal? は NaN どうしを等しいとみなす。
(define (pr-b-nan-max-top v n) (let loop ((i 1) (m (vector-ref v 0))) (if (= i n) m (loop (+ i 1) (max m (vector-ref v i))))))
(define (pr-b-nan-max-clip x lo hi) (min (max x lo) hi))
(define (pr-b-nan-max-main)
  (let ((x (- +inf.0 +inf.0)))
    (display (max 0 x)) (newline) (display (max x 0)) (newline) (display (min 1.0 x)) (newline) (display (min x 1.0)) (newline)
    (display (pr-b-nan-max-top (vector 1.0 x 3.0) 3)) (newline) (display (pr-b-nan-max-top (vector x 1.0 3.0) 3)) (newline)
    (display (pr-b-nan-max-clip x 0.0 2.0)) (newline) (display (pr-b-nan-max-clip 3.0 0.0 x)) (newline) (display (pr-b-nan-max-clip 3.0 0.0 2.0)) (newline)
    (display (for/fold ((m 0.0)) ((i (in-range 4))) (min m (if (= i 1) x (* 1.0 i))))) (newline)
    (display (eqv? x +nan.0)) (display " ") (display (eqv? 1.0 +nan.0)) (display " ") (display (= x x)) (newline)
    (display (equal? (vector 1.0 x) (vector 1.0 x))) (display " ") (display (equal? (vector 1.0 x) (vector x 1.0))) (newline)) 0)

;; pr-b-row-swap
(define (pr-b-row-swap-main) (let ((m (vector (vector 1 2) (vector 3 4)))) (let ((t (vector-ref m 0))) (vector-set! m 0 (vector-ref m 1)) (vector-set! m 1 t)) (display (+ (* 1000 (vector-ref (vector-ref m 0) 0)) (vector-ref (vector-ref m 1) 1))) (newline)) 0)

;; pr-b-shadow-builtin-local
(define (pr-b-shadow-builtin-local-f list) (+ (vector-ref list 0) 1))
(define (pr-b-shadow-builtin-local-g length max) (+ length max))
(define (pr-b-shadow-builtin-local-main) (display (pr-b-shadow-builtin-local-f (vector 4 5))) (newline) (display (pr-b-shadow-builtin-local-g 1 2)) (newline) 0)

;; pr-b-string-loop
(define (pr-b-string-loop-count s c) (let loop ((i 0) (n 0)) (if (= i (string-length s)) n (loop (+ i 1) (if (char=? (string-ref s i) c) (+ n 1) n)))))
(define (pr-b-string-loop-main) (display (pr-b-string-loop-count "banana" #\a)) (newline) (display (if (string<? "ab" "b") 1 0)) (newline) 0)

;; pr-b-swap-vectors
(define (pr-b-swap-vectors-f n) (let ((a (make-vector 3 1)) (b (make-vector 3 2))) (do ((i 0 (+ i 1))) ((= i n)) (let ((t a)) (set! a b) (set! b t)) (vector-set! a 0 (+ i 10))) (+ (* 100 (vector-ref a 0)) (vector-ref b 0))))
(define (pr-b-swap-vectors-main) (display (pr-b-swap-vectors-f 3)) (newline) 0)

;; pr-b-tail-many
(define (pr-b-tail-many-loop n a) (if (= n 0) a (pr-b-tail-many-loop (- n 1) (modulo (+ (* a 31) n) 1000003))))
(define (pr-b-tail-many-main) (display (pr-b-tail-many-loop 1000000 7)) (newline) 0)

;; pr-b-vector-fill-row
(define (pr-b-vector-fill-row-main) (let ((m (make-vector 2 (make-vector 2 0)))) (vector-set! m 0 (make-vector 2 1)) (vector-set! m 1 (make-vector 2 2)) (vector-fill! (vector-ref m 0) 8) (display (+ (vector-ref (vector-ref m 0) 1) (vector-ref (vector-ref m 1) 1))) (newline)) 0)

;; pr-b-vector-in-if
(define (pr-b-vector-in-if-f c) (let* ((a (vector 1 2)) (b (vector 3 4)) (v (if c a b))) (vector-set! v 0 7) (+ (* 10 (vector-ref a 0)) (vector-ref b 0))))
(define (pr-b-vector-in-if-main) (display (pr-b-vector-in-if-f #t)) (newline) (display (pr-b-vector-in-if-f #f)) (newline) 0)

(define (main)
  (display "pr-b-closure-two") (newline)
  (pr-b-closure-two-main)
  (display "pr-b-closure-vector") (newline)
  (pr-b-closure-vector-main)
  (display "pr-b-deep-if") (newline)
  (pr-b-deep-if-main)
  (display "pr-b-even-real") (newline)
  (pr-b-even-real-main)
  (display "pr-b-exact-round") (newline)
  (pr-b-exact-round-main)
  (display "pr-b-expt-big") (newline)
  (pr-b-expt-big-main)
  (display "pr-b-gcd-neg") (newline)
  (pr-b-gcd-neg-main)
  (display "pr-b-hash-iter") (newline)
  (pr-b-hash-iter-main)
  (display "pr-b-hash-param") (newline)
  (pr-b-hash-param-main)
  (display "pr-b-hash-str") (newline)
  (pr-b-hash-str-main)
  (display "pr-b-int-of-real") (newline)
  (pr-b-int-of-real-main)
  (display "pr-b-loop-swap-args") (newline)
  (pr-b-loop-swap-args-main)
  (display "pr-b-nan") (newline)
  (pr-b-nan-main)
  (display "pr-b-nan-max") (newline)
  (pr-b-nan-max-main)
  (display "pr-b-row-swap") (newline)
  (pr-b-row-swap-main)
  (display "pr-b-shadow-builtin-local") (newline)
  (pr-b-shadow-builtin-local-main)
  (display "pr-b-string-loop") (newline)
  (pr-b-string-loop-main)
  (display "pr-b-swap-vectors") (newline)
  (pr-b-swap-vectors-main)
  (display "pr-b-tail-many") (newline)
  (pr-b-tail-many-main)
  (display "pr-b-vector-fill-row") (newline)
  (pr-b-vector-fill-row-main)
  (display "pr-b-vector-in-if") (newline)
  (pr-b-vector-in-if-main)
  0)
