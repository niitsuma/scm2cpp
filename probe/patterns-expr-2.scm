;; Small programs, one form each: arithmetic, conditions, local functions and loops, exact fractions, vector literals, the top level.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; fractions
;; an exact fraction is a double divided, quoted or not
(define fractions-third 1/3)
(define (fractions-simpson f a b) (* 1/6 (- b a) (+ (f a) (* 4 (f (* 1/2 (+ a b)))) (f b))))
(define (fractions-thirds n) (make-vector n 1/3))
(define (fractions-main)
  (display (* 3.0 fractions-third)) (display " ") (display (fractions-simpson (lambda (x) (* x x)) 0.0 3.0)) (display " ")
  (display (vector-ref (fractions-thirds 4) 2)) (display " ") (display (+ '1/4 0.25)) (display " ") (display (if (< 1/3 1/2) '5 6)) (newline)
  0)

;; int-ops-real
;; n is a double where it meets one; what quotient and remainder take is an integer still
(define (int-ops-real-half n) (* 1.0 n (quotient n 2)))
(define (int-ops-real-digits x) (do ((k x (quotient k 10)) (s 0 (+ s (remainder k 10)))) ((= k 0) s)))
(define (int-ops-real-main)
  (display (int-ops-real-half 7)) (display " ") (display (quotient (floor 7.5) 2)) (display " ")
  (display (modulo (floor -7.5) 3)) (display " ") (display (int-ops-real-digits (floor 1234.5))) (display " ")
  (display (if (even? (round 3.7)) 1 2)) (newline)
  0)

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

;; let-value
;; what a let inside an expression comes to: a quotient of integers is a double, a vector has its place's elements
(define (let-value-half a) (+ 1.5 (let ((b (+ a 1))) (/ b 8))))
(define (let-value-scaled a) (* (let ((b 3)) (/ a b)) 2.0))
(define (let-value-pick k) (+ 0.5 (let ((v (vector 1 2 3)) (w (vector 0.25 0.5 0.75))) (* (vector-ref v k) (vector-ref w k)))))
(define (let-value-main)
  (display (let-value-half 9)) (display " ") (display (let-value-scaled 12)) (display " ")
  (display (let-value-pick 2)) (display " ") (display (* 2.0 (let ((x 4)) (- (/ x 8) 1)))) (newline)
  0)

;; let-local-fn
;; a let inside an expression that calls a function defined in the function
(define (let-local-fn-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (let-local-fn-f n)
  (define u (make-vector n 1.5))
  (define (peek i) (* 0.5 (vector-ref u i)))
  (+ (if (< (- (let-local-fn-bump! u) (peek 0)) 1.0) 100.0 200.0) (let ((x (peek 1)) (y (peek 2))) (set! x (+ x y)) (+ x (peek 0)))))
(define (let-local-fn-main)
  (display (let-local-fn-f 4)) (newline)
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

;; top-level
;; statements of the top level between the definitions run in their order; w is v, and r a row of m
(define top-level-x 1)
(define top-level-v (make-vector 4 1))
(define top-level-w top-level-v)
(define top-level-m (vector (vector 1 2) (vector 3 4)))
(define top-level-r (vector-ref top-level-m 1))
(define top-level-first (vector-ref top-level-v 0))
(define top-level-twice (lambda (x) (* 2 x)))
(define (top-level-fill! a n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (* i i))))
(set! top-level-x 5)
(top-level-fill! top-level-w 4)
(vector-set! top-level-r 0 9)
(define top-level-y (+ top-level-x 1))
(define top-level-sum (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref top-level-v i)))) ((= i 4) s)))
(define top-level-z (begin (set! top-level-x 7) (top-level-twice top-level-x)))
(define (top-level-main)
  (display top-level-y) (display " ") (display top-level-sum) (display " ") (display top-level-z) (display " ")
  (display top-level-first) (display " ") (display (vector-ref (vector-ref top-level-m 1) 0)) (display " ")
  (display (top-level-twice 1.5)) (newline)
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

;; vec-lengths
;; vectors of constant length and of one known when the program runs, to the same parameters in either order, and after another function has seen both
(define vec-lengths-n 4)
(define (vec-lengths-copy! v w n)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (vector-ref w i))))
(define (vec-lengths-sum v n)
  (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (vec-lengths-last v n) (vector-ref v (- n 1)))
(define (vec-lengths-main)
  (let ((a (make-vector 4 1.5)) (b (make-vector vec-lengths-n 0.25)) (c (make-vector 4 2.0)))
    (display (vec-lengths-last c 4)) (display " ")
    (vec-lengths-copy! a b 2) (vec-lengths-copy! a c 1)
    (display (vec-lengths-sum b 4)) (display " ") (display (vec-lengths-sum a 4)) (display " ")
    (display (vec-lengths-last b 4)) (newline)
    0))

;; vec-lit-mixed
;; the numbers of a literal, its rows included, are doubles where one of them is
(define (vec-lit-mixed-scale x) (* 2.5 x))
(define (vec-lit-mixed-trace m n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (vector-ref m i) i)))) ((= i n) s)))
(define (vec-lit-mixed-sum v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (vec-lit-mixed-fill n k) (make-vector n (+ k 1)))
(define (vec-lit-mixed-main)
  (let ((m (vector (vector 1 0) (vector 0 0.5))))
    (display (vec-lit-mixed-trace m 2)) (display " ")
    (display (vec-lit-mixed-trace (vector (vector 1 2) (vector 1 (vec-lit-mixed-scale 1.5))) 2)) (display " ")
    (display (vector-ref (vector 1 (vec-lit-mixed-scale 1.5)) 1)) (display " ")
    (display (vec-lit-mixed-sum (vector (vector-length m) 2.5) 2)) (display " ")
    (display (vec-lit-mixed-sum (make-vector 3 (* 2 (vec-lit-mixed-scale 1.5))) 3)) (display " ")
    (display (vector-ref (vec-lit-mixed-fill 4 6) 3)) (newline))
  0)

;; vec-ret
(define (vec-ret-mk n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* i i))) v))
(define (vec-ret-f n) (let ((v (vec-ret-mk n))) (+ (vector-ref v (- n 1)) (vector-length v))))
(define (vec-ret-main)
  (display (vec-ret-f 6)) (newline)
  0)

;; vec-ret-arg
;; a vector a function hands back goes straight to one that writes into it, of a constant length and not
(define (vec-ret-arg-three x) (let ((w (make-vector 3 x))) (vector-set! w 1 0.5) w))
(define (vec-ret-arg-tripled v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* 3 (vector-ref v i))))))
(define (vec-ret-arg-scale! v c) (vector-set! v 0 (* c (vector-ref v 0))) (+ (vector-ref v 0) (vector-ref v 1)))
(define (vec-ret-arg-main)
  (display (vec-ret-arg-scale! (vec-ret-arg-three 1.5) 2.0)) (display " ")
  (display (vec-ret-arg-scale! (vec-ret-arg-tripled (vector 1 2 3) 3) 2.0)) (display " ")
  (display (+ 1 (let ((v (vec-ret-arg-three 2.0))) (vec-ret-arg-scale! v 3.0)))) (newline)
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
  (display "fractions") (newline)
  (fractions-main)
  (display "int-ops-real") (newline)
  (int-ops-real-main)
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
  (display "let-value") (newline)
  (let-value-main)
  (display "let-local-fn") (newline)
  (let-local-fn-main)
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
  (display "top-level") (newline)
  (top-level-main)
  (display "trig") (newline)
  (trig-main)
  (display "vec-copy-alias") (newline)
  (vec-copy-alias-main)
  (display "vec-fill") (newline)
  (vec-fill-main)
  (display "vec-lengths") (newline)
  (vec-lengths-main)
  (display "vec-lit-mixed") (newline)
  (vec-lit-mixed-main)
  (display "vec-ret") (newline)
  (vec-ret-main)
  (display "vec-ret-arg") (newline)
  (vec-ret-arg-main)
  (display "vec-swap-fn") (newline)
  (vec-swap-fn-main)
  (display "vec2") (newline)
  (vec2-main)
  (display "while-like") (newline)
  (while-like-main)
  0)
;; the program calls its main itself, as Scheme programs do
(main)
