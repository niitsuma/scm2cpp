;; Macros and names: where a name is a macro's and where a variable's, and
;; which variable a name in an expansion means.  Written out, not gathered:
;; the names are the test.

;; used above its definition
(define (nine) (sq 3))
(define-macro (sq x) `(* ,x ,x))

;; the name of a macro as a parameter, a variable, a loop, a function in a body
(define (called sq x) (sq x))
(define (plus-one x) (+ x 1))
(define (bound x)
  (let* ((sq (lambda (z) (+ z 100))) (w (sq x)))
    (do ((i 0 (+ i 1))) ((= i 2) (sq w)) (set! w (sq w)))))
(define (looped n) (let sq ((k n) (s 0)) (if (= k 0) s (sq (- k 1) (+ s k)))))
(define (inner x) (define (sq q) (- q 1)) (+ (sq x) (sq 10)))

;; a function of the program's under the name of a macro of the layer
(define (range-sum a b) (+ (* 10 a) b))

;; in data, the name of a macro is data
(define (in-data s) (if (eq? s 'sq) 1 2))

;; one arm, beside a fold
(define (one-arm v n)
  (define s (for/sum ((e (in-vector v 0 n))) e))
  (if (> s 5) (begin (display "over") (newline)))
  s)

;; the variable of a template is not the one of that name in the use
(define-syntax swap!
  (syntax-rules () ((_ a b) (let ((tmp a)) (set! a b) (set! b tmp)))))
(define (swapped tmp x) (swap! tmp x) (+ (* 10 tmp) x))
(define-syntax first-of
  (syntax-rules () ((_ e) e) ((_ e more ...) (let ((t e)) (if (> t 0) t (first-of more ...))))))
(define (first-positive t n) (first-of (- t n) (- n t) (* t n)))
(define-syntax-rule (sum-of n e) (for/sum ((i (in-range n))) (+ (* 100 i) e)))
(define (sums i n) (sum-of n (sum-of i i)))
(define-syntax-rule (f-of-one e) (let ((plus-one 1)) (+ plus-one e)))
(define (not-the-function x) (f-of-one (plus-one x)))

;; and the function or the builtin that a template names is not the local
;; variable of that name in the use
(define count 0)
(define-syntax-rule (count!) (set! count (+ count 1)))
(define (counted count) (count!) (count!) (* 2 count))
(define-syntax-rule (at-least-0 x) (max 0 x))
(define (over max x) (at-least-0 (- x max)))

;; a name that a macro of data means is the one of the use
(define-macro if-positive
  (lambda (e then else) `(let ((it ,e)) (if (> it 0) ,then ,else))))
(define (tenfold x) (if-positive (- x 2) (* it 10) 0))
(defmacro times (n . body) `(do ((round 0 (+ round 1))) ((= round ,n)) ,@body))
(define (rounds n) (let ((s 0)) (times n (set! s (+ s round))) s))

;; a form that a macro makes once and uses twice has two variables
(define-macro (doubled x)
  (let* ((g (gensym 'g)) (e `(let ((,g ,x)) (* ,g ,g)))) `(+ ,e ,e)))
(define (squares x) (doubled (- x 1)))

;; definitions that a macro makes
(define-macro (define-base base add value)
  `(begin (define ,base ,value) (define (,add x) (+ x ,base))))
(define-base ten add-ten 10)
(define-base two add-two 2)

;; a for loop evaluates its bounds and its vector once, before the accumulator
;; is there; of nested clauses a later one's at each entry.  The body may
;; assign their variables, the loop's own too, and so may what it calls.
(define kept (make-vector 40 1))
(define used 3)
(define (keep! x) (vector-set! kept used x) (set! used (+ used 1)) x)
(define (kept-again) (for/sum ((i (in-range used))) (keep! (+ i (vector-ref kept i)))))
(define-macro (bump! x) `(set! ,x (+ ,x 1)))
(define (bound-moves n) (for/fold ((s 0)) ((i (in-range n))) (bump! n) (if (> s 50) s (+ s 1))))
(define (bound-written v) (for/sum ((i (in-range (vector-ref v 0)))) (vector-set! v 0 1) i))
(define (outer-name acc) (for/fold ((acc 0)) ((i (in-range acc))) (+ acc i)))
(define (counter-moves n) (for/sum ((i (in-range n))) (bump! i) (* i i)))
(define (both-move v) (for/fold ((s 0)) ((i (in-range 10)) (x (in-vector v 1))) (set! i (+ i x)) (+ s i)))
(define (vector-moves v w) (for/sum ((x (in-vector v))) (set! v w) x))
(define (later-bound n) (for*/fold ((acc 1)) ((i (in-range n)) (j (in-range acc))) (+ acc 1)))
(define (no-clause x) (for/fold ((a 1)) () (+ a x)))
;; the end of a loop stands outside of it: its I, and its S, are the function's
(define (own-end v i) (range-for (i i) (vector-set! v i (* 2 (vector-ref v i)))) (range-for (i 1 (+ i 1)) (vector-set! v i (+ 1 (vector-ref v i)))) (vector-ref v i))
(define (own-start s) (range-fold ((s 1) (k s)) (+ s k)))

(define (main)
  (display (nine)) (newline)
  (display (called plus-one 4)) (newline)
  (display (bound 1)) (newline)
  (display (looped 4)) (newline)
  (display (inner 5)) (newline)
  (display (range-sum 2 3)) (newline)
  (display (+ (* 10 (in-data 'sq)) (in-data 'cube))) (newline)
  (display (one-arm (vector 1 2 3) 3)) (newline)
  (display (one-arm (vector 1 2 3) 2)) (newline)
  (display (swapped 1 2)) (newline)
  (display (first-positive 3 5)) (newline)
  (display (first-positive 5 3)) (newline)
  (display (first-positive 4 4)) (newline)
  (display (sums 3 2)) (newline)
  (display (not-the-function 5)) (newline)
  (display (counted 7)) (newline)
  (display count) (newline)
  (display (over 3 10)) (newline)
  (display (over 10 3)) (newline)
  (display (+ (tenfold 5) (tenfold 1))) (newline)
  (display (rounds 5)) (newline)
  (display (squares 4)) (newline)
  (display (+ (* 100 (add-ten 1)) (add-two ten))) (newline)
  (display (kept-again)) (display " ") (display used) (newline)
  (display (bound-moves 5)) (newline)
  (display (bound-written (vector 4 7))) (newline)
  (display (outer-name 5)) (newline)
  (display (counter-moves 4)) (newline)
  (display (both-move (vector 1 2 3))) (newline)
  (display (vector-moves (vector 1 2 3) (vector 10 20 30 40))) (newline)
  (display (later-bound 3)) (newline)
  (display (no-clause 2)) (newline)
  (let ((v (vector 1 2 3 4))) (display (own-end v 2)) (display " ") (display (vector-ref v 1)) (display " ") (display (vector-ref v 3)) (newline))
  (display (own-start 4)) (newline))
