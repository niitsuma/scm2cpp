;; Small programs, one form each: arithmetic, conditions, local functions and loops.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; lambda-set
(define (lambda-set-f n) (let ((c 0)) (let ((inc (lambda () (set! c (+ c 1))))) (do ((i 0 (+ i 1))) ((= i n)) (inc)) c)))
(define (lambda-set-main)
  (display (lambda-set-f 6)) (newline)
  0)

;; let-body-seq
(define (let-body-seq-f v) (let ((a (vector-ref v 0))) (vector-set! v 0 (vector-ref v 1)) (vector-set! v 1 a)) (let ((a (vector-ref v 1))) (vector-set! v 2 (+ a (vector-ref v 0)))) (+ (* 100 (vector-ref v 0)) (* 10 (vector-ref v 1)) (vector-ref v 2)))
(define (let-body-seq-main)
  (display (let-body-seq-f (vector 1 2 0))) (newline)
  0)

;; let-in-arg-loop
(define (let-in-arg-loop-f n) (let ((r 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! r (+ r (let ((t (* i i))) (if (even? t) t (- t)))))) r))
(define (let-in-arg-loop-main)
  (display (let-in-arg-loop-f 9)) (newline)
  0)

;; let-in-expr
(define (let-in-expr-f x) (+ (let ((a (* x 2))) (* a a)) (let ((a (+ x 1)) (b 2)) (* a b))))
(define (let-in-expr-main)
  (display (let-in-expr-f 3)) (newline)
  0)

;; let-star
(define (let-star-f x) (let* ((a (+ x 1)) (b (* a 2)) (a (+ a b)) (c (- a b))) (+ a (* 10 b) (* 100 c))))
(define (let-star-main)
  (display (let-star-f 3)) (newline)
  0)

;; let-types
(define (let-types-f x) (let ((a 1)) (let ((a 2.5)) (let ((a (> a 2.0))) (if a (* x 2) x)))))
(define (let-types-main)
  (display (let-types-f 21)) (newline)
  0)

;; letrec1
(define (letrec1-f n) (letrec ((ev (lambda (k) (if (= k 0) 1 (od (- k 1))))) (od (lambda (k) (if (= k 0) 0 (ev (- k 1)))))) (ev n)))
(define (letrec1-main)
  (display (letrec1-f 10)) (newline)
  (display (letrec1-f 7)) (newline)
  0)

;; list-loop
(define (list-loop-f l) (do ((p l (cdr p)) (s 0 (+ s (car p))) (k 0 (+ k 1))) ((null? p) (+ (* 100 k) s))))
(define (list-loop-main)
  (display (list-loop-f (list 3 4 5))) (newline)
  0)

;; list-sum
(define (list-sum-sum l) (if (null? l) 0 (+ (car l) (list-sum-sum (cdr l)))))
(define (list-sum-f) (list-sum-sum (list 1 2 3 4 5)))
(define (list-sum-main)
  (display (list-sum-f)) (newline)
  0)

;; minmax
(define (minmax-f a b c) (+ (max a b c) (min a b c)))
(define (minmax-main)
  (display (minmax-f 3 9 4)) (newline)
  (display (minmax-f 1.5 2 0.25)) (newline)
  0)

;; mutual
(define (mutual-ev? n) (if (= n 0) #t (mutual-od? (- n 1))))
(define (mutual-od? n) (if (= n 0) #f (mutual-ev? (- n 1))))
(define (mutual-main)
  (display (if (mutual-ev? 10) 1 0)) (newline)
  (display (if (mutual-od? 7) 1 0)) (newline)
  0)

;; nested-if
(define (nested-if-f a b c) (if (> a b) (if (> a c) a c) (if (> b c) b c)))
(define (nested-if-main)
  (display (nested-if-f 3 9 4)) (newline)
  (display (nested-if-f 9 3 4)) (newline)
  (display (nested-if-f 1 2 3)) (newline)
  0)

;; nlet-acc
(define (nlet-acc-f n) (let loop ((i 0) (acc 1)) (if (= i n) acc (loop (+ i 1) (* acc 2)))))
(define (nlet-acc-main)
  (display (nlet-acc-f 12)) (newline)
  0)

;; nlet-cond
(define (nlet-cond-collatz n) (let loop ((x n) (k 0)) (cond ((= x 1) k) ((even? x) (loop (quotient x 2) (+ k 1))) (else (loop (+ (* 3 x) 1) (+ k 1))))))
(define (nlet-cond-main)
  (display (nlet-cond-collatz 27)) (newline)
  0)

;; nlet-float
(define (nlet-float-newton x) (let loop ((g 1.0) (k 0)) (if (= k 30) g (loop (* 0.5 (+ g (/ x g))) (+ k 1)))))
(define (nlet-float-main)
  (display (nlet-float-newton 2.0)) (newline)
  0)

;; nlet-nested
(define (nlet-nested-f n) (let outer ((i 0) (r 0)) (if (= i n) r (outer (+ i 1) (let inner ((j 0) (s r)) (if (= j i) s (inner (+ j 1) (+ s j i))))))))
(define (nlet-nested-main)
  (display (nlet-nested-f 6)) (newline)
  0)

;; nlet-nontail
(define (nlet-nontail-f n) (let loop ((i n)) (if (= i 0) 0 (+ i (loop (- i 1))))))
(define (nlet-nontail-main)
  (display (nlet-nontail-f 20)) (newline)
  0)

;; nlet-shadow
(define (nlet-shadow-f n) (let ((i 5)) (let loop ((i i) (r 0)) (if (>= i n) r (loop (+ i 1) (+ r i))))))
(define (nlet-shadow-main)
  (display (nlet-shadow-f 9)) (newline)
  0)

;; nlet-swap
(define (nlet-swap-f n) (let loop ((i 0) (a 1) (b 2)) (if (= i n) (+ (* 10 a) b) (loop (+ i 1) b a))))
(define (nlet-swap-main)
  (display (nlet-swap-f 5)) (newline)
  0)

;; pred-num
(define (pred-num-f x) (+ (if (zero? x) 1 0) (if (positive? x) 10 0) (if (negative? x) 100 0) (if (odd? x) 1000 0) (if (even? x) 10000 0)))
(define (pred-num-main)
  (display (pred-num-f 0)) (newline)
  (display (pred-num-f 7)) (newline)
  (display (pred-num-f -4)) (newline)
  0)

;; quot-neg
(define (quot-neg-f a b) (+ (* 10000 (quotient a b)) (* 100 (remainder a b)) (modulo a b)))
(define (quot-neg-main)
  (display (quot-neg-f 17 5)) (newline)
  (display (quot-neg-f -17 5)) (newline)
  (display (quot-neg-f 17 -5)) (newline)
  (display (quot-neg-f -17 -5)) (newline)
  0)

;; recur
(define (recur-fib n) (if (< n 2) n (+ (recur-fib (- n 1)) (recur-fib (- n 2)))))
(define (recur-ack m n) (cond ((= m 0) (+ n 1)) ((= n 0) (recur-ack (- m 1) 1)) (else (recur-ack (- m 1) (recur-ack m (- n 1))))))
(define (recur-main)
  (display (recur-fib 20)) (newline)
  (display (recur-ack 2 3)) (newline)
  0)

;; round-even
(define (round-even-f x) (round x))
(define (round-even-main)
  (display (round-even-f 0.5)) (newline)
  (display (round-even-f 1.5)) (newline)
  (display (round-even-f 2.5)) (newline)
  (display (round-even-f -0.5)) (newline)
  (display (round-even-f -1.5)) (newline)
  (display (round-even-f 2.4)) (newline)
  0)

;; set-param
(define (set-param-f a b) (set! a (+ a b)) (set! b (- a b)) (set! a (- a b)) (- (* 10 a) b))
(define (set-param-main)
  (display (set-param-f 3 8)) (newline)
  0)

;; str1
(define (str1-f s) (string-length s))
(define (str1-g a b) (string-append a b))
(define (str1-main)
  (display (str1-f "hello")) (newline)
  (display (str1-g "ab" "cd")) (newline)
  0)

;; trig
(define (trig-f x) (+ (sin x) (cos x) (exp x) (log (+ x 2.0)) (atan x 2.0)))
(define (trig-main)
  (display (trig-f 0.5)) (newline)
  0)

;; vec-copy-alias
(define (vec-copy-alias-f n) (let ((a (make-vector n 1)) (b (make-vector n 2))) (vector-set! a 0 5) (let ((c a)) (vector-set! c 1 7) (+ (vector-ref a 1) (vector-ref b 1) (vector-ref c 0)))))
(define (vec-copy-alias-main)
  (display (vec-copy-alias-f 3)) (newline)
  0)

;; vec-fill
(define (vec-fill-f n) (let ((v (make-vector n 0.0))) (vector-fill! v 2.5) (vector-set! v 1 1.0) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s))))
(define (vec-fill-main)
  (display (vec-fill-f 4)) (newline)
  0)

;; vec-ret
(define (vec-ret-mk n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* i i))) v))
(define (vec-ret-f n) (let ((v (vec-ret-mk n))) (+ (vector-ref v (- n 1)) (vector-length v))))
(define (vec-ret-main)
  (display (vec-ret-f 6)) (newline)
  0)

;; vec-swap-fn
(define (vec-swap-fn-swap! v i j) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t)))
(define (vec-swap-fn-rev! v n) (do ((i 0 (+ i 1)) (j (- n 1) (- j 1))) ((>= i j)) (vec-swap-fn-swap! v i j)))
(define (vec-swap-fn-f) (let ((v (vector 1 2 3 4 5))) (vec-swap-fn-rev! v 5) (+ (* 10000 (vector-ref v 0)) (* 1000 (vector-ref v 1)) (* 100 (vector-ref v 2)) (* 10 (vector-ref v 3)) (vector-ref v 4))))
(define (vec-swap-fn-main)
  (display (vec-swap-fn-f)) (newline)
  0)

;; vec2
(define (vec2-f n) (let ((m (make-vector n (make-vector n 0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n i))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m i) i (* 10 i))) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref (vector-ref m i) i) (vector-ref (vector-ref m i) 0)))) ((= i n) s))))
(define (vec2-main)
  (display (vec2-f 4)) (newline)
  0)

;; while-like
(define (while-like-gcd2 a b) (do () ((= b 0) a) (let ((t (modulo a b))) (set! a b) (set! b t))))
(define (while-like-main)
  (display (while-like-gcd2 1071 462)) (newline)
  0)

(define (main)
  (display "lambda-set") (newline)
  (lambda-set-main)
  (display "let-body-seq") (newline)
  (let-body-seq-main)
  (display "let-in-arg-loop") (newline)
  (let-in-arg-loop-main)
  (display "let-in-expr") (newline)
  (let-in-expr-main)
  (display "let-star") (newline)
  (let-star-main)
  (display "let-types") (newline)
  (let-types-main)
  (display "letrec1") (newline)
  (letrec1-main)
  (display "list-loop") (newline)
  (list-loop-main)
  (display "list-sum") (newline)
  (list-sum-main)
  (display "minmax") (newline)
  (minmax-main)
  (display "mutual") (newline)
  (mutual-main)
  (display "nested-if") (newline)
  (nested-if-main)
  (display "nlet-acc") (newline)
  (nlet-acc-main)
  (display "nlet-cond") (newline)
  (nlet-cond-main)
  (display "nlet-float") (newline)
  (nlet-float-main)
  (display "nlet-nested") (newline)
  (nlet-nested-main)
  (display "nlet-nontail") (newline)
  (nlet-nontail-main)
  (display "nlet-shadow") (newline)
  (nlet-shadow-main)
  (display "nlet-swap") (newline)
  (nlet-swap-main)
  (display "pred-num") (newline)
  (pred-num-main)
  (display "quot-neg") (newline)
  (quot-neg-main)
  (display "recur") (newline)
  (recur-main)
  (display "round-even") (newline)
  (round-even-main)
  (display "set-param") (newline)
  (set-param-main)
  (display "str1") (newline)
  (str1-main)
  (display "trig") (newline)
  (trig-main)
  (display "vec-copy-alias") (newline)
  (vec-copy-alias-main)
  (display "vec-fill") (newline)
  (vec-fill-main)
  (display "vec-ret") (newline)
  (vec-ret-main)
  (display "vec-swap-fn") (newline)
  (vec-swap-fn-main)
  (display "vec2") (newline)
  (vec2-main)
  (display "while-like") (newline)
  (while-like-main)
  0)
