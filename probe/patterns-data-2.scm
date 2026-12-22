;; Small programs, one form each: vectors, lists, strings, closures and globals.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; neg-quot
(define (neg-quot-mid lo hi) (+ lo (quotient (- hi lo) 2)))
(define (neg-quot-main)
  (display (neg-quot-mid -7 2)) (newline)
  (display (neg-quot-mid 3 10)) (newline)
  0)

;; nested-fn-calls
(define (nested-fn-calls-a x) (+ x 1))
(define (nested-fn-calls-b x) (* (nested-fn-calls-a x) (nested-fn-calls-a (nested-fn-calls-a x))))
(define (nested-fn-calls-cc x) (- (nested-fn-calls-b (nested-fn-calls-a x)) (nested-fn-calls-a (nested-fn-calls-b x))))
(define (nested-fn-calls-main)
  (display (nested-fn-calls-cc 3)) (newline)
  0)

;; nlet-deep
(define (nlet-deep-f n) (let loop ((i 0) (s 0)) (cond ((= i n) s) ((even? i) (loop (+ i 1) (+ s i))) (else (loop (+ i 1) (- s 1))))))
(define (nlet-deep-main)
  (display (nlet-deep-f 1000000)) (newline)
  0)

;; not-num
(define (not-num-f x) (if (not (= x 0)) 1 0))
(define (not-num-g b) (not b))
(define (not-num-main)
  (display (not-num-f 0)) (newline)
  (display (not-num-f 3)) (newline)
  (display (not-num-g #f)) (newline)
  (display (not-num-g #t)) (newline)
  0)

;; pow2
(define (pow2-f n) (do ((i 0 (+ i 1)) (p 1 (* p 2))) ((= i n) p)))
(define (pow2-main)
  (display (pow2-f 62)) (newline)
  0)

;; reg-nocap
(define (reg-nocap-h y) (* y 3))
(define (reg-nocap-f x) (define (g y) (reg-nocap-h (+ y 1))) (g (g x)))
(define (reg-nocap-k x) (let ((g (lambda (y) (reg-nocap-h (+ y 1))))) (g (g x))))
(define (reg-nocap-main) (display (reg-nocap-f 2)) (newline) (display (reg-nocap-k 2)) (newline) 0)

;; shared-cap
(define (shared-cap-f) (let ((n 0)) (let ((inc (lambda () (set! n (+ n 1)))) (get (lambda () n))) (inc) (inc) (inc) (get))))
(define (shared-cap-main)
  (display (shared-cap-f)) (newline)
  0)

;; sqrt-loop
(define (sqrt-loop-norm v n) (sqrt (do ((i 0 (+ i 1)) (s 0.0 (+ s (* (vector-ref v i) (vector-ref v i))))) ((= i n) s))))
(define (sqrt-loop-main)
  (display (let ((v (vector 3.0 4.0))) (sqrt-loop-norm v 2))) (newline)
  0)

;; str-cmp
(define (str-cmp-f a b) (+ (if (string=? a b) 1 0) (if (string<? a b) 10 0)))
(define (str-cmp-main)
  (display (str-cmp-f "abc" "abd")) (newline)
  (display (str-cmp-f "x" "x")) (newline)
  0)

;; str-loop
(define (str-loop-count-a s) (do ((i 0 (+ i 1)) (c 0 (if (char=? (string-ref s i) #\a) (+ c 1) c))) ((= i (string-length s)) c)))
(define (str-loop-main)
  (display (str-loop-count-a "banana")) (newline)
  0)

;; str-num
(define (str-num-f n) (string-append "n=" (number->string n)))
(define (str-num-main)
  (display (str-num-f 42)) (newline)
  0)

;; str-ops
(define (str-ops-f s) (string-append (substring s 0 2) "-" (substring s 2 (string-length s))))
(define (str-ops-main)
  (display (str-ops-f "hello")) (newline)
  0)

;; sum-kahan
(define (sum-kahan-f n) (let ((s 0.0) (c 0.0)) (do ((i 1 (+ i 1))) ((> i n)) (let* ((y (- (/ 1.0 i) c)) (t (+ s y))) (set! c (- (- t s) y)) (set! s t))) s))
(define (sum-kahan-main)
  (display (sum-kahan-f 1000)) (newline)
  0)

;; sym-case
(define (sym-case-f s x) (case s ((add) (+ x 1)) ((mul) (* x 2)) (else x)))
(define (sym-case-main)
  (display (sym-case-f 'add 5)) (newline)
  (display (sym-case-f 'mul 5)) (newline)
  (display (sym-case-f 'q 5)) (newline)
  0)

;; sym-eq
(define (sym-eq-f s) (cond ((eq? s 'add) 1) ((eq? s 'mul) 2) (else 0)))
(define (sym-eq-main)
  (display (sym-eq-f 'add)) (newline)
  (display (sym-eq-f 'mul)) (newline)
  (display (sym-eq-f 'zzz)) (newline)
  0)

;; tail-deep
(define (tail-deep-count n acc) (if (= n 0) acc (tail-deep-count (- n 1) (+ acc 2))))
(define (tail-deep-main)
  (display (tail-deep-count 1000000 0)) (newline)
  0)

;; vec-2d-pass
(define (vec-2d-pass-tr m n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (vector-ref m i) i)))) ((= i n) s)))
(define (vec-2d-pass-f n) (let ((m (make-vector n (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i)))) (vec-2d-pass-tr m n)))
(define (vec-2d-pass-main)
  (display (vec-2d-pass-f 4)) (newline)
  0)

;; vec-2d
(define (vec-2d-f n) (let ((m (make-vector n (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n 0.0)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref m i) j (* 1.0 (+ i (* 10 j)))))) (+ (vector-ref (vector-ref m 1) 2) (vector-ref (vector-ref m 2) 1))))
(define (vec-2d-main)
  (display (vec-2d-f 3)) (newline)
  0)

;; vec-alias-fn
(define (vec-alias-fn-bump! v) (vector-set! v 0 (+ (vector-ref v 0) 1)))
(define (vec-alias-fn-f) (let ((a (vector 1 2))) (vec-alias-fn-bump! a) (vec-alias-fn-bump! a) (let ((b a)) (vec-alias-fn-bump! b) (vector-ref a 0))))
(define (vec-alias-fn-main)
  (display (vec-alias-fn-f)) (newline)
  0)

;; vec-copy-indep
(define (vec-copy-indep-f) (let ((a (vector 1 2 3))) (let ((b (vector-copy a))) (vector-set! b 0 9) (+ (* 10 (vector-ref a 0)) (vector-ref b 0)))))
(define (vec-copy-indep-main)
  (display (vec-copy-indep-f)) (newline)
  0)

;; vec-empty
(define (vec-empty-f n) (let ((v (make-vector n 1))) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s))))
(define (vec-empty-main)
  (display (vec-empty-f 0)) (newline)
  (display (vec-empty-f 3)) (newline)
  0)

;; vec-growsum
(define (vec-growsum-prefix! v n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (vector-ref v (- i 1))))))
(define (vec-growsum-f n) (let ((v (make-vector n 1))) (vec-growsum-prefix! v n) (vec-growsum-prefix! v n) (vector-ref v (- n 1))))
(define (vec-growsum-main)
  (display (vec-growsum-f 6)) (newline)
  0)

;; vec-ret-two
(define (vec-ret-two-mk n x) (make-vector n x))
(define (vec-ret-two-f) (let ((a (vec-ret-two-mk 3 1)) (b (vec-ret-two-mk 3 2))) (vector-set! a 0 7) (+ (vector-ref a 0) (vector-ref b 0))))
(define (vec-ret-two-main)
  (display (vec-ret-two-f)) (newline)
  0)

;; vec-swap-loop
(define (vec-swap-loop-f n) (let ((a (make-vector n 0)) (b (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i i) (vector-set! b i (* 2 i))) (do ((k 0 (+ k 1))) ((= k 3)) (let ((t a)) (set! a b) (set! b t))) (+ (* 10 (vector-ref a 2)) (vector-ref b 2))))
(define (vec-swap-loop-main)
  (display (vec-swap-loop-f 4)) (newline)
  0)

;; void-fn
(define (void-fn-set-all! v n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i x)))
(define (void-fn-f) (let ((v (make-vector 3 0))) (void-fn-set-all! v 3 4) (void-fn-set-all! v 2 5) (+ (* 100 (vector-ref v 0)) (* 10 (vector-ref v 1)) (vector-ref v 2))))
(define (void-fn-main)
  (display (void-fn-f)) (newline)
  0)

(define (main)
  (display "neg-quot") (newline)
  (neg-quot-main)
  (display "nested-fn-calls") (newline)
  (nested-fn-calls-main)
  (display "nlet-deep") (newline)
  (nlet-deep-main)
  (display "not-num") (newline)
  (not-num-main)
  (display "pow2") (newline)
  (pow2-main)
  (display "reg-nocap") (newline)
  (reg-nocap-main)
  (display "shared-cap") (newline)
  (shared-cap-main)
  (display "sqrt-loop") (newline)
  (sqrt-loop-main)
  (display "str-cmp") (newline)
  (str-cmp-main)
  (display "str-loop") (newline)
  (str-loop-main)
  (display "str-num") (newline)
  (str-num-main)
  (display "str-ops") (newline)
  (str-ops-main)
  (display "sum-kahan") (newline)
  (sum-kahan-main)
  (display "sym-case") (newline)
  (sym-case-main)
  (display "sym-eq") (newline)
  (sym-eq-main)
  (display "tail-deep") (newline)
  (tail-deep-main)
  (display "vec-2d-pass") (newline)
  (vec-2d-pass-main)
  (display "vec-2d") (newline)
  (vec-2d-main)
  (display "vec-alias-fn") (newline)
  (vec-alias-fn-main)
  (display "vec-copy-indep") (newline)
  (vec-copy-indep-main)
  (display "vec-empty") (newline)
  (vec-empty-main)
  (display "vec-growsum") (newline)
  (vec-growsum-main)
  (display "vec-ret-two") (newline)
  (vec-ret-two-main)
  (display "vec-swap-loop") (newline)
  (vec-swap-loop-main)
  (display "void-fn") (newline)
  (void-fn-main)
  0)
