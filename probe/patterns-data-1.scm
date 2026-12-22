;; Small programs, one form each: vectors, lists, strings, closures and globals.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; adder
(define (adder-make-adder k) (lambda (x) (+ x k)))
(define (adder-f) (let ((a3 (adder-make-adder 3)) (a10 (adder-make-adder 10))) (+ (a3 1) (a10 1))))
(define (adder-main)
  (display (adder-f)) (newline)
  0)

;; args-many
(define (args-many-f a b c d e g h) (+ a (* 2 b) (* 3 c) (* 4 d) (* 5 e) (* 6 g) (* 7 h)))
(define (args-many-main)
  (display (args-many-f 1 2 3 4 5 6 7)) (newline)
  0)

;; bool-acc
(define (bool-acc-f v n) (do ((i 0 (+ i 1)) (ok #t (and ok (> (vector-ref v i) 0)))) ((= i n) ok)))
(define (bool-acc-main)
  (display (let ((v (vector 1 2 3))) (if (bool-acc-f v 3) 1 0))) (newline)
  (display (let ((w (vector 1 -2 3))) (if (bool-acc-f w 3) 1 0))) (newline)
  0)

;; bool-vec
(define (bool-vec-sieve n) (let ((p (make-vector (+ n 1) #t)) (c 0)) (do ((i 2 (+ i 1))) ((> i n)) (when (vector-ref p i) (set! c (+ c 1)) (do ((j (* i i) (+ j i))) ((> j n)) (vector-set! p j #f)))) c))
(define (bool-vec-main)
  (display (bool-vec-sieve 100)) (newline)
  0)

;; char-ops
(define (char-ops-f c) (integer->char (+ (char->integer c) 1)))
(define (char-ops-g c) (if (char-alphabetic? c) 1 0))
(define (char-ops-main)
  (display (char-ops-f #\a)) (newline)
  (display (char-ops-g #\a)) (newline)
  (display (char-ops-g #\1)) (newline)
  0)

;; compose1
(define (compose1-compose2 compose1-f g) (lambda (x) (compose1-f (g x))))
(define (compose1-inc x) (+ x 1))
(define (compose1-dbl x) (* x 2))
(define (compose1-f x) ((compose1-compose2 compose1-inc compose1-dbl) x))
(define (compose1-main)
  (display (compose1-f 5)) (newline)
  0)

;; cond-fall
(define (cond-fall-f x) (cond ((> x 10) 1) ((> x 5) 2) ((> x 0) 3) (else 4)))
(define (cond-fall-main)
  (display (+ (* 1000 (cond-fall-f 11)) (* 100 (cond-fall-f 6)) (* 10 (cond-fall-f 1)) (cond-fall-f -1))) (newline)
  0)

;; counter
(define (counter-make-counter) (let ((c 0)) (lambda () (set! c (+ c 1)) c)))
(define (counter-f) (let ((a (counter-make-counter)) (b (counter-make-counter))) (a) (a) (b) (+ (* 10 (a)) (b))))
(define (counter-main)
  (display (counter-f)) (newline)
  0)

;; exact-float-cmp
(define (exact-float-cmp-f a b) (+ (if (= a b) 1 0) (if (< a b) 10 0)))
(define (exact-float-cmp-main)
  (display (exact-float-cmp-f 2 2.0)) (newline)
  (display (exact-float-cmp-f 2 2.5)) (newline)
  0)

;; float-eq
(define (float-eq-f) (let ((x 0.0)) (do ((i 0 (+ i 1))) ((= i 10)) (set! x (+ x 0.1))) (if (= x 1.0) 1 0)))
(define (float-eq-main)
  (display (float-eq-f)) (newline)
  0)

;; global-float
(define global-float-scale 2.5)
(define (global-float-f x) (* x global-float-scale))
(define (global-float-main)
  (display (global-float-f 4)) (newline)
  0)

;; global-set
(define global-set-cnt 0)
(define (global-set-tick!) (set! global-set-cnt (+ global-set-cnt 1)) global-set-cnt)
(define (global-set-f) (global-set-tick!) (global-set-tick!) (+ (global-set-tick!) global-set-cnt))
(define (global-set-main)
  (display (global-set-f)) (newline)
  0)

;; global-vec
(define global-vec-tab (make-vector 5 0))
(define (global-vec-fill!) (do ((i 0 (+ i 1))) ((= i 5)) (vector-set! global-vec-tab i (* i i))))
(define (global-vec-f) (global-vec-fill!) (+ (vector-ref global-vec-tab 4) (vector-ref global-vec-tab 2)))
(define (global-vec-main)
  (display (global-vec-f)) (newline)
  0)

;; hof-fold
(define (hof-fold-fold hof-fold-f acc v n) (do ((i 0 (+ i 1)) (a acc (hof-fold-f a (vector-ref v i)))) ((= i n) a)))
(define (hof-fold-f) (let ((v (vector 1 2 3 4))) (+ (hof-fold-fold (lambda (a x) (+ a x)) 0 v 4) (hof-fold-fold (lambda (a x) (* a x)) 1 v 4))))
(define (hof-fold-main)
  (display (hof-fold-f)) (newline)
  0)

;; inner-def-closure
(define (inner-def-closure-f a n) (define (step x) (+ (* x a) 1)) (do ((i 0 (+ i 1)) (x 0 (step x))) ((= i n) x)))
(define (inner-def-closure-main)
  (display (inner-def-closure-f 2 6)) (newline)
  0)

;; inner-def-rec
(define (inner-def-rec-f n) (define (fact k) (if (= k 0) 1 (* k (fact (- k 1))))) (+ (fact n) (fact 3)))
(define (inner-def-rec-main)
  (display (inner-def-rec-f 5)) (newline)
  0)

;; inner-def-two
(define (inner-def-two-f x) (define (a y) (+ y 1)) (define (b y) (* (a y) 2)) (b (a x)))
(define (inner-def-two-main)
  (display (inner-def-two-f 3)) (newline)
  0)

;; int-neg-loop
(define (int-neg-loop-f a b) (let ((s 0)) (do ((i a (+ i 1))) ((> i b)) (set! s (+ s (* i i i)))) s))
(define (int-neg-loop-main)
  (display (int-neg-loop-f -3 2)) (newline)
  0)

;; int-widen
(define (int-widen-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s i))) (/ s 2)))
(define (int-widen-g n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s i))) (* s 0.5)))
(define (int-widen-main)
  (display (int-widen-f 5)) (newline)
  (display (int-widen-g 4)) (newline)
  0)

;; lambda-in-loop
(define (lambda-in-loop-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((add (lambda (x) (set! s (+ s x i))))) (add 1) (add 2))) s))
(define (lambda-in-loop-main)
  (display (lambda-in-loop-f 4)) (newline)
  0)

;; list-float
(define (list-float-mean l) (let loop ((p l) (s 0.0) (k 0)) (if (null? p) (/ s k) (loop (cdr p) (+ s (car p)) (+ k 1)))))
(define (list-float-main)
  (display (list-float-mean (list 1.0 2.0 4.5))) (newline)
  0)

;; list-foreach
(define (list-foreach-f l) (let ((s 0)) (for-each (lambda (x) (set! s (+ s (* x 2)))) l) s))
(define (list-foreach-main)
  (display (list-foreach-f (list 1 2 3))) (newline)
  0)

;; list-map-lambda
(define (list-map-lambda-sum l) (if (null? l) 0 (+ (car l) (list-map-lambda-sum (cdr l)))))
(define (list-map-lambda-f k) (list-map-lambda-sum (map (lambda (x) (+ x k)) (list 1 2 3))))
(define (list-map-lambda-main)
  (display (list-map-lambda-f 10)) (newline)
  0)

;; list-map
(define (list-map-sq x) (* x x))
(define (list-map-sum l) (if (null? l) 0 (+ (car l) (list-map-sum (cdr l)))))
(define (list-map-f) (list-map-sum (map list-map-sq (list 1 2 3 4))))
(define (list-map-main)
  (display (list-map-f)) (newline)
  0)

;; list-max
(define (list-max-lmax l) (let loop ((p (cdr l)) (m (car l))) (if (null? p) m (loop (cdr p) (if (> (car p) m) (car p) m)))))
(define (list-max-main)
  (display (list-max-lmax (list 3 9 2 7))) (newline)
  0)

;; max-acc
(define (max-acc-f v n) (let ((m (vector-ref v 0))) (do ((i 1 (+ i 1))) ((= i n)) (set! m (max m (vector-ref v i)))) m))
(define (max-acc-main)
  (display (let ((v (vector 2.5 9.25 3.0))) (max-acc-f v 3))) (newline)
  0)

(define (main)
  (display "adder") (newline)
  (adder-main)
  (display "args-many") (newline)
  (args-many-main)
  (display "bool-acc") (newline)
  (bool-acc-main)
  (display "bool-vec") (newline)
  (bool-vec-main)
  (display "char-ops") (newline)
  (char-ops-main)
  (display "compose1") (newline)
  (compose1-main)
  (display "cond-fall") (newline)
  (cond-fall-main)
  (display "counter") (newline)
  (counter-main)
  (display "exact-float-cmp") (newline)
  (exact-float-cmp-main)
  (display "float-eq") (newline)
  (float-eq-main)
  (display "global-float") (newline)
  (global-float-main)
  (display "global-set") (newline)
  (global-set-main)
  (display "global-vec") (newline)
  (global-vec-main)
  (display "hof-fold") (newline)
  (hof-fold-main)
  (display "inner-def-closure") (newline)
  (inner-def-closure-main)
  (display "inner-def-rec") (newline)
  (inner-def-rec-main)
  (display "inner-def-two") (newline)
  (inner-def-two-main)
  (display "int-neg-loop") (newline)
  (int-neg-loop-main)
  (display "int-widen") (newline)
  (int-widen-main)
  (display "lambda-in-loop") (newline)
  (lambda-in-loop-main)
  (display "list-float") (newline)
  (list-float-main)
  (display "list-foreach") (newline)
  (list-foreach-main)
  (display "list-map-lambda") (newline)
  (list-map-lambda-main)
  (display "list-map") (newline)
  (list-map-main)
  (display "list-max") (newline)
  (list-max-main)
  (display "max-acc") (newline)
  (max-acc-main)
  0)
