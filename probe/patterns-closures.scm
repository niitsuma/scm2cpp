;; Small programs, one form each: closures that are returned or stored, and read a vector, a list or a table of the scope they were made in.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pi-made-by-a-function: a vector another function made
(define (pi-made-by-a-function-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ x (* 0.5 i)))) v))
(define (pi-made-by-a-function-mk n) (let ((a (pi-made-by-a-function-ramp n 1.0))) (lambda (i) (vector-ref a i))))
(define (pi-made-by-a-function-main) (let ((get (pi-made-by-a-function-mk 4)) (get2 (pi-made-by-a-function-mk 5))) (display (get 0)) (display " ") (display (get 1)) (display " ") (display (get2 4)) (newline) 0))

;; pi-made-by-a-test: by a test
(define (pi-made-by-a-test-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ x (* 0.5 i)))) v))
(define (pi-made-by-a-test-mk n) (let ((a (if (> n 4) (pi-made-by-a-test-ramp n 1.0) (make-vector n 2.0)))) (lambda (i) (vector-ref a i))))
(define (pi-made-by-a-test-main) (let ((get (pi-made-by-a-test-mk 4)) (get2 (pi-made-by-a-test-mk 5))) (display (get 0)) (display " ") (display (get2 1)) (newline) 0))

;; pi-made-by-a-define: made by a define, and by a loop
(define (pi-made-by-a-define-mk n) (define a (make-vector n 1.5)) (vector-set! a 1 2.5) (lambda (i) (vector-ref a i)))
(define (pi-made-by-a-define-mk2 n) (let ((a (let ((v (make-vector n 0.5))) (do ((i 0 (+ i 1))) ((= i n) v) (vector-set! v i (* 1.0 i)))))) (lambda (i) (vector-ref a i))))
(define (pi-made-by-a-define-main) (let ((get (pi-made-by-a-define-mk 4)) (get2 (pi-made-by-a-define-mk2 5))) (display (get 0)) (display " ") (display (get 1)) (display " ") (display (get2 3)) (newline) 0))

;; pi-a-list: a list
(define (pi-a-list-mk k) (let ((l (list 1 2 k))) (lambda () (+ (car l) (list-ref l 2)))))
(define (pi-a-list-mk2 l) (let ((r (cdr l))) (lambda () (car r))))
(define (pi-a-list-main) (let ((get (pi-a-list-mk 7)) (get2 (pi-a-list-mk2 (list 1 2 3)))) (display (get)) (display " ") (display (get2)) (newline) 0))

;; pi-named: the closure has a name
(define (pi-named-mk n) (let ((a (make-vector n 1.0))) (let ((h (lambda (i) (vector-ref a i)))) (vector-set! a 0 4.0) h)))
(define (pi-named-mk2 n) (let ((a (make-vector n 1.0))) (define (h i) (vector-ref a i)) (vector-set! a 0 5.0) h))
(define (pi-named-main) (let ((get (pi-named-mk 4)) (get2 (pi-named-mk2 5))) (display (get 0)) (display " ") (display (get2 0)) (newline) 0))

;; pi-an-argument: a parameter, the argument made in the call or local to the caller
(define (pi-an-argument-getter v) (lambda (i) (vector-ref v i)))
(define (pi-an-argument-mk n) (let ((a (make-vector n 3.0))) (pi-an-argument-getter a)))
(define (pi-an-argument-main) (let ((get (pi-an-argument-mk 5)) (get2 (pi-an-argument-getter (make-vector 4 2.0))) (get3 (pi-an-argument-getter (vector 1.0 2.0)))) (display (get 0)) (display " ") (display (get2 1)) (display " ") (display (get3 1)) (newline) 0))

;; pi-closure-of-closure: closures of closures
(define (pi-closure-of-closure-mk n) (let ((a (make-vector n 1.0))) (lambda (k) (vector-set! a 0 (+ k (vector-ref a 0))) (lambda (i) (+ k (vector-ref a i))))))
(define (pi-closure-of-closure-main) (let* ((f (pi-closure-of-closure-mk 4)) (g (f 2.0)) (h (f 3.0))) (display (g 0)) (display " ") (display (h 0)) (display " ") (display (h 1)) (newline) 0))

;; pi-two-vectors: two closures over one vector
(define (pi-two-vectors-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pi-two-vectors-mk n) (let ((a (make-vector n 1.0)) (b (make-vector n 2.0))) (lambda (i x) (vector-set! a i x) (set! b (make-vector n x)) (+ (pi-two-vectors-total a n) (pi-two-vectors-total b n)))))
(define (pi-two-vectors-main) (let ((put (pi-two-vectors-mk 4))) (display (put 0 5.0)) (display " ") (display (put 1 2.0)) (newline) 0))

;; pi-a-table: a hash table
(define (pi-a-table-mk) (let ((h (make-hash))) (lambda (k) (if (hash-has-key? h k) (hash-ref h k 0) (begin (hash-set! h k (* k k)) (- 0 (* k k)))))))
(define (pi-a-table-main) (let ((f (pi-a-table-mk))) (display (f 3)) (display " ") (display (f 3)) (display " ") (display (f 4)) (newline) 0))

;; pi-stored: stored, not returned
(define pi-stored-hook (lambda (i) 0.0))
(define (pi-stored-set-up! n) (let ((a (make-vector n 2.5))) (vector-set! a 1 3.5) (set! pi-stored-hook (lambda (i) (vector-ref a i))) 0))
(define (pi-stored-main) (pi-stored-set-up! 4) (display (pi-stored-hook 0)) (display " ") (display (pi-stored-hook 1)) (newline) 0)

;; pi-in-a-vector: several in a vector
(define (pi-in-a-vector-mk n) (let ((a (make-vector n 2.5))) (vector (lambda (i) (vector-ref a i)) (lambda (i) (* 2.0 (vector-ref a i))))))
(define (pi-in-a-vector-main) (let ((v (pi-in-a-vector-mk 4))) (display ((vector-ref v 0) 0)) (display " ") (display ((vector-ref v 1) 1)) (newline) 0))

;; pi-composed: made in a loop
(define (pi-composed-compose f g) (lambda (x) (f (g x))))
(define (pi-composed-mk n) (let ((a (make-vector n 2.0))) (pi-composed-compose (lambda (x) (+ x (vector-ref a 1))) (lambda (x) (* x (vector-ref a 0))))))
(define (pi-composed-main) (let ((f (pi-composed-mk 4))) (display (f 3.0)) (newline) 0))

;; pi-a-promise: a promise
(define (pi-a-promise-mk n) (let ((a (make-vector n 2.0))) (delay (+ (vector-ref a 0) (vector-ref a 1)))))
(define (pi-a-promise-main) (let ((p (pi-a-promise-mk 4))) (display (force p)) (display " ") (display (force p)) (newline) 0))

;; pi-table-renewed: a table given to a variable again, with a closure and without
(define (pi-table-renewed-f n) (let ((h (make-hash))) (hash-set! h 1 n) (let ((a (hash-ref h 1 0))) (set! h (make-hash)) (+ (* 10 a) (hash-count h)))))
(define (pi-table-renewed-g n) (let* ((h (make-hash)) (put (lambda (k v) (hash-set! h k v) 0)) (clear (lambda () (set! h (make-hash)) 0))) (put 1 n) (put 2 n) (let ((a (hash-count h))) (clear) (put 3 n) (+ (* 10 a) (hash-count h)))))
(define (pi-table-renewed-main) (display (pi-table-renewed-f 7)) (display " ") (display (pi-table-renewed-g 5)) (newline) 0)

;; pi-table-replaced
(define pi-table-replaced-g (make-hash))
(define (pi-table-replaced-f h) (set! pi-table-replaced-g (make-hash)) (hash-set! pi-table-replaced-g 1 5) (hash-ref h 1 0))
(define (pi-table-replaced-main) (hash-set! pi-table-replaced-g 1 3) (display (pi-table-replaced-f pi-table-replaced-g)) (display (hash-ref pi-table-replaced-g 1 0)) (newline) 0)

;; pi-write-and-read: two closures in a vector, one vector between them
(define (pi-write-and-read-mk n) (let ((a (make-vector n 0))) (vector (lambda (i x) (vector-set! a i x) x) (lambda (i x) (+ x (vector-ref a i))))))
(define (pi-write-and-read-main) (let ((v (pi-write-and-read-mk 4)) (w (pi-write-and-read-mk 5))) ((vector-ref v 0) 2 7) (display ((vector-ref v 1) 2 100)) (display " ") (display ((vector-ref w 1) 2 100)) (newline) 0))

;; pi-stored-by-a-function: put into a global by a function that is handed the vector
(define pi-stored-by-a-function-hook (lambda (i) 0.0))
(define (pi-stored-by-a-function-set-hook! v) (set! pi-stored-by-a-function-hook (lambda (i) (vector-ref v i))) 0)
(define (pi-stored-by-a-function-start n) (let ((a (make-vector n 1.5))) (pi-stored-by-a-function-set-hook! a) (vector-set! a 0 9.0) 0))
(define (pi-stored-by-a-function-main) (pi-stored-by-a-function-start 4) (display (pi-stored-by-a-function-hook 0)) (display " ") (display (pi-stored-by-a-function-hook 1)) (newline) 0)

;; pi-let-in-let: two vectors, one let in the other
(define (pi-let-in-let-mk n) (let ((a (make-vector n 1.0))) (let ((b (make-vector n 2.0)) (k 3.0)) (vector-set! b 1 5.0) (lambda (i) (+ k (vector-ref a i) (vector-ref b i))))))
(define (pi-let-in-let-main) (let ((f (pi-let-in-let-mk 3))) (display (f 0)) (display " ") (display (f 1)) (newline) 0))

;; pi-a-matrix: a matrix, a row of it
(define (pi-a-matrix-mk n) (let ((m (make-vector n (make-vector 0 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i)))) (lambda (i j) (vector-ref (vector-ref m i) j))))
(define (pi-a-matrix-row n k) (let ((m (make-vector n (make-vector 0 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 2.0 i)))) (let ((r (vector-ref m k))) (lambda (j) (vector-ref r j)))))
(define (pi-a-matrix-main) (let ((f (pi-a-matrix-mk 3)) (g (pi-a-matrix-row 4 3))) (display (f 0 1)) (display " ") (display (f 2 1)) (display " ") (display (g 2)) (newline) 0))

;; pi-worked-on: everything done to the vector in the function that makes the closure
(define (pi-worked-on-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pi-worked-on-fill! v n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ x i))) 0)
(define (pi-worked-on-mk n) (let ((a (make-vector n 1.0)) (b (make-vector n 0.0))) (pi-worked-on-fill! a n 2.0) (vector-fill! b 4.0) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i (* (vector-ref a i) (vector-ref b i))))
  (let ((s (pi-worked-on-total b (vector-length b)))) (lambda (i) (+ s (pi-worked-on-total a n) (vector-ref b i))))))
(define (pi-worked-on-main) (let ((f (pi-worked-on-mk 5))) (display (f 0)) (display " ") (display (f 4)) (newline) 0))

;; pi-first-argument: a function and its first argument
(define (pi-first-argument-dot v w n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref v i) (vector-ref w i))))) s))
(define (pi-first-argument-with f v n) (lambda (w) (f v w n)))
(define (pi-first-argument-mk n) (let ((a (make-vector n 2.0))) (vector-set! a 0 5.0) (pi-first-argument-with pi-first-argument-dot a n)))
(define (pi-first-argument-main) (let ((f (pi-first-argument-mk 3)) (w (vector 1.0 2.0 3.0))) (display (f w)) (newline) 0))

;; pi-table-of-hooks: a table of hooks
(define pi-table-of-hooks-hooks (make-vector 2 (lambda (x) 0.0)))
(define (pi-table-of-hooks-add-hook! k f) (vector-set! pi-table-of-hooks-hooks k f) 0)
(define (pi-table-of-hooks-start n) (let ((a (make-vector n 1.5))) (vector-set! a 1 2.5) (pi-table-of-hooks-add-hook! 0 (lambda (x) (+ x (vector-ref a 0)))) (pi-table-of-hooks-add-hook! 1 (lambda (x) (* x (vector-ref a 1)))) 0))
(define (pi-table-of-hooks-main) (pi-table-of-hooks-start 4) (display ((vector-ref pi-table-of-hooks-hooks 0) 1.0)) (display " ") (display ((vector-ref pi-table-of-hooks-hooks 1) 2.0)) (newline) 0)

;; pi-two-functions: through two functions
(define (pi-two-functions-getter v) (lambda (i) (vector-ref v i)))
(define (pi-two-functions-getter2 v k) (vector-set! v 0 k) (pi-two-functions-getter v))
(define (pi-two-functions-mk n) (let ((a (make-vector n 3.0))) (pi-two-functions-getter2 a 8.0)))
(define (pi-two-functions-main) (let ((f (pi-two-functions-mk 4)) (g (pi-two-functions-getter2 (make-vector 5 1.0) 6.0))) (display (f 0)) (display " ") (display (f 1)) (display " ") (display (g 0)) (display " ") (display (g 1)) (newline) 0))

;; pi-a-row: a row of a local matrix, handed over
(define (pi-a-row-getter v) (lambda (i) (vector-ref v i)))
(define (pi-a-row-mk n k) (let ((m (make-vector n (make-vector 0 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 2.0 i)))) (pi-a-row-getter (vector-ref m k))))
(define (pi-a-row-main) (let ((f (pi-a-row-mk 4 3))) (display (f 0)) (newline) 0))

;; pi-stays-written: a closure over the argument, which is written afterwards: nothing may be copied
(define (pi-stays-written-getter v) (lambda (i) (vector-ref v i)))
(define pi-stays-written-g (make-vector 4 1.0))
(define (pi-stays-written-f v) (let ((get (pi-stays-written-getter v))) (vector-set! v 0 7.0) (get 0)))
(define (pi-stays-written-main) (let* ((n 4) (a (make-vector n 1.0)) (get (pi-stays-written-getter a)) (get2 (pi-stays-written-getter pi-stays-written-g))) (vector-set! a 1 5.0) (vector-set! pi-stays-written-g 1 6.0) (display (get 1)) (display " ") (display (get2 1)) (display " ") (display (pi-stays-written-f a)) (newline) 0))

;; pi-memo-list: a memo with a list, a counter beside a vector
(define (pi-memo-list-mk n) (let ((seen (list 0)) (count 0) (a (make-vector n 0))) (lambda (x) (set! seen (cons x seen)) (set! count (+ count 1)) (vector-set! a (modulo x n) x) (+ (* 100 count) (* 10 (car seen)) (vector-ref a (modulo x n))))))
(define (pi-memo-list-main) (let ((f (pi-memo-list-mk 3)) (g (pi-memo-list-mk 4))) (display (f 5)) (display " ") (display (f 7)) (display " ") (display (g 2)) (newline) 0))

;; pi-from-vector-map: closures from vector-map and from a loop
(define (pi-from-vector-map-mk n) (let ((a (make-vector n 2.0))) (vector-set! a 1 3.0) (vector-map (lambda (k) (lambda (x) (* x k (vector-ref a 1)))) (vector 1.0 2.0))))
(define (pi-from-vector-map-main) (let ((v (pi-from-vector-map-mk 3))) (display ((vector-ref v 0) 1.0)) (display " ") (display ((vector-ref v 1) 1.0)) (newline) 0))

;; pi-made-by-a-closure: a closure of a closure's argument
(define (pi-made-by-a-closure-mk n) (let ((of (lambda (v) (lambda (i) (vector-ref v i))))) (let ((a (make-vector n 3.0))) (of a))))
(define (pi-made-by-a-closure-main) (let ((f (pi-made-by-a-closure-mk 4))) (display (f 0)) (newline) 0))

;; pi-one-of-two: one of two vectors
(define (pi-one-of-two-mk n c) (let ((a (make-vector n 3.0)) (b (make-vector n 4.0))) (let ((d (if (> c 0) a b))) (vector-set! a 1 7.0) (lambda (i) (vector-ref d i)))))
(define (pi-one-of-two-main) (let ((f (pi-one-of-two-mk 4 1)) (g (pi-one-of-two-mk 4 0))) (display (f 1)) (display " ") (display (g 1)) (newline) 0))

;; pi-one-made-there: one of two, the other made there
(define (pi-one-made-there-mk n c) (let ((a (make-vector n 3.0))) (let ((d (if (> c 0) a (make-vector n 5.0)))) (vector-set! a 1 7.0) (lambda (i) (vector-ref d i)))))
(define (pi-one-made-there-main) (let ((f (pi-one-made-there-mk 4 1)) (g (pi-one-made-there-mk 4 0))) (display (f 1)) (display " ") (display (g 1)) (newline) 0))

;; pi-local-counter: a local function given back, over a counter
(define (pi-local-counter-mk) (let ((n 0)) (define (next) (set! n (+ n 1)) n) next))
(define (pi-local-counter-main) (let ((f (pi-local-counter-mk)) (g (pi-local-counter-mk))) (f) (f) (g) (display (f)) (display " ") (display (g)) (newline) 0))

;; pi-local-function: a local function given back, over a vector
(define (pi-local-function-mk n) (let ((a (make-vector n 2.5))) (define (get i) (vector-ref a i)) (vector-set! a 1 4.5) get))
(define (pi-local-function-main) (let ((f (pi-local-function-mk 3))) (display (f 0)) (display " ") (display (f 1)) (newline) 0))

;; pi-calls-local: a closure that calls a local function over a vector
(define (pi-calls-local-mk n) (let ((a (make-vector n 2.5))) (define (get i) (vector-ref a i)) (lambda (i) (* 2.0 (get i)))))
(define (pi-calls-local-main) (let ((f (pi-calls-local-mk 3))) (display (f 0)) (display " ") (display (f 1)) (newline) 0))

;; pi-calls-counter: a closure that calls a local function over a counter
(define (pi-calls-counter-mk) (let ((n 0)) (define (next) (set! n (+ n 1)) n) (lambda (k) (+ k (next)))))
(define (pi-calls-counter-main) (let ((f (pi-calls-counter-mk)) (g (pi-calls-counter-mk))) (f 1) (f 2) (g 5) (display (f 10)) (display " ") (display (g 10)) (newline) 0))

;; pi-over-a-promise: a closure over a promise
(define (pi-over-a-promise-mk n) (let ((p (delay (* 2.0 n)))) (lambda (x) (+ x (force p)))))
(define (pi-over-a-promise-main) (let ((f (pi-over-a-promise-mk 3))) (display (f 0.5)) (display " ") (display (f 1.5)) (newline) 0))

;; pi-in-a-table: closures in a hash table
(define pi-in-a-table-table (make-hash))
(define (pi-in-a-table-add! k n) (let ((a (make-vector n (* 1.0 k)))) (vector-set! a 0 0.5) (hash-set! pi-in-a-table-table k (lambda (i) (vector-ref a i))) 0))
(define (pi-in-a-table-main) (pi-in-a-table-add! 1 3) (pi-in-a-table-add! 2 4) (display ((hash-ref pi-in-a-table-table 1) 1)) (display " ") (display ((hash-ref pi-in-a-table-table 2) 0)) (display " ") (display ((hash-ref pi-in-a-table-table 2) 2)) (newline) 0)

;; pi-in-a-list: closures in a list
(define (pi-in-a-list-mk n) (let ((a (make-vector n 2.0))) (vector-set! a 1 3.0) (list (lambda (i) (vector-ref a i)) (lambda (i) (* 2.0 (vector-ref a i))))))
(define (pi-in-a-list-main) (let ((l (pi-in-a-list-mk 3))) (display ((car l) 1)) (display " ") (display ((car (cdr l)) 0)) (newline) 0))

;; pi-holds-closure: a closure held by a closure
(define (pi-holds-closure-mk n) (let ((a (make-vector n 2.0))) (let ((g (lambda (i) (vector-ref a i)))) (vector-set! a 1 3.0) (lambda (x) (+ x (g 1))))))
(define (pi-holds-closure-main) (let ((f (pi-holds-closure-mk 3))) (display (f 1.0)) (newline) 0))

;; pi-composed-vectors: composed
(define (pi-composed-vectors-compose f g) (lambda (x) (f (g x))))
(define (pi-composed-vectors-mk n) (let ((a (make-vector n 2.0)) (b (make-vector n 1))) (vector-set! b 0 2) (vector-set! a 2 7.0) (pi-composed-vectors-compose (lambda (i) (vector-ref a i)) (lambda (i) (vector-ref b i)))))
(define (pi-composed-vectors-main) (let ((f (pi-composed-vectors-mk 3))) (display (f 0)) (display " ") (display (f 1)) (newline) 0))

;; pi-in-a-vector-given: a closure in a vector handed over
(define (pi-in-a-vector-given-add! t k n) (let ((a (make-vector n (exact->inexact k)))) (vector-set! a 0 0.5) (vector-set! t k (lambda (i) (vector-ref a i))) 0))
(define (pi-in-a-vector-given-main) (let ((t (make-vector 3 (lambda (i) 0.0)))) (pi-in-a-vector-given-add! t 1 3) (pi-in-a-vector-given-add! t 2 4) (display ((vector-ref t 0) 1)) (display " ") (display ((vector-ref t 1) 1)) (display " ") (display ((vector-ref t 2) 0)) (newline) 0))

;; pi-top-level: a global closure from a let of the top level
(define pi-top-level-next (let ((n 0) (seen (make-vector 4 0))) (lambda () (set! n (+ n 1)) (vector-set! seen n (* n n)) (vector-ref seen n))))
(define pi-top-level-get (let ((a (vector 1.5 2.5 3.5))) (lambda (i) (vector-ref a i))))
(define (pi-top-level-main) (pi-top-level-next) (pi-top-level-next) (display (pi-top-level-next)) (display " ") (display (pi-top-level-get 1)) (newline) 0)

;; pi-local-memo: a memo in a hash table, recursive
(define (pi-local-memo-mk) (let ((h (make-hash))) (define (fib n) (cond ((< n 2) n) ((hash-has-key? h n) (hash-ref h n)) (else (let ((v (+ (fib (- n 1)) (fib (- n 2))))) (hash-set! h n v) v)))) fib))
(define (pi-local-memo-main) (let ((f (pi-local-memo-mk))) (display (f 30)) (newline) 0))

;; pi-one-of-two-given
(define (pi-one-of-two-given-pick c a b) (let ((d (if c a b))) (lambda (i) (vector-ref d i))))
(define (pi-one-of-two-given-run n) (let* ((x (make-vector n 1.0)) (y (make-vector n 2.0)) (f (pi-one-of-two-given-pick (> n 2) x y)) (h (pi-one-of-two-given-pick (> n 9) x y))) (vector-set! y 0 7.0) (+ (f 0) (* 10 (h 0)))))
(define (pi-one-of-two-given-main) (display (pi-one-of-two-given-run 3)) (newline) 0)

;; pi-second-name
(define (pi-second-name-mk v) (let ((d v)) (vector-set! d 0 5.0) (lambda (i) (vector-ref d i))))
(define pi-second-name-g (vector 1.0 2.0 3.0))
(define (pi-second-name-main) (let ((f (pi-second-name-mk pi-second-name-g))) (vector-set! pi-second-name-g 1 7.0) (display (f 0)) (display " ") (display (f 1)) (newline) 0))

;; pi-read-before: a definition that a function before it reads
(define (pi-read-before-mk n)
  (define (first) (vector-ref a 0))
  (define a (make-vector n 3.0))
  (lambda (x) (vector-set! a 0 x) (+ (first) (vector-ref a 1))))
(define (pi-read-before-main) (let ((f (pi-read-before-mk 4))) (display (f 1.0)) (display " ") (display (f 5.0)) (newline) 0))

(define (main)
  (display "pi-made-by-a-function") (newline)
  (pi-made-by-a-function-main)
  (display "pi-made-by-a-test") (newline)
  (pi-made-by-a-test-main)
  (display "pi-made-by-a-define") (newline)
  (pi-made-by-a-define-main)
  (display "pi-a-list") (newline)
  (pi-a-list-main)
  (display "pi-named") (newline)
  (pi-named-main)
  (display "pi-an-argument") (newline)
  (pi-an-argument-main)
  (display "pi-closure-of-closure") (newline)
  (pi-closure-of-closure-main)
  (display "pi-two-vectors") (newline)
  (pi-two-vectors-main)
  (display "pi-a-table") (newline)
  (pi-a-table-main)
  (display "pi-stored") (newline)
  (pi-stored-main)
  (display "pi-in-a-vector") (newline)
  (pi-in-a-vector-main)
  (display "pi-composed") (newline)
  (pi-composed-main)
  (display "pi-a-promise") (newline)
  (pi-a-promise-main)
  (display "pi-table-renewed") (newline)
  (pi-table-renewed-main)
  (display "pi-table-replaced") (newline)
  (pi-table-replaced-main)
  (display "pi-write-and-read") (newline)
  (pi-write-and-read-main)
  (display "pi-stored-by-a-function") (newline)
  (pi-stored-by-a-function-main)
  (display "pi-let-in-let") (newline)
  (pi-let-in-let-main)
  (display "pi-a-matrix") (newline)
  (pi-a-matrix-main)
  (display "pi-worked-on") (newline)
  (pi-worked-on-main)
  (display "pi-first-argument") (newline)
  (pi-first-argument-main)
  (display "pi-table-of-hooks") (newline)
  (pi-table-of-hooks-main)
  (display "pi-two-functions") (newline)
  (pi-two-functions-main)
  (display "pi-a-row") (newline)
  (pi-a-row-main)
  (display "pi-stays-written") (newline)
  (pi-stays-written-main)
  (display "pi-memo-list") (newline)
  (pi-memo-list-main)
  (display "pi-from-vector-map") (newline)
  (pi-from-vector-map-main)
  (display "pi-made-by-a-closure") (newline)
  (pi-made-by-a-closure-main)
  (display "pi-one-of-two") (newline)
  (pi-one-of-two-main)
  (display "pi-one-made-there") (newline)
  (pi-one-made-there-main)
  (display "pi-local-counter") (newline)
  (pi-local-counter-main)
  (display "pi-local-function") (newline)
  (pi-local-function-main)
  (display "pi-calls-local") (newline)
  (pi-calls-local-main)
  (display "pi-calls-counter") (newline)
  (pi-calls-counter-main)
  (display "pi-over-a-promise") (newline)
  (pi-over-a-promise-main)
  (display "pi-in-a-table") (newline)
  (pi-in-a-table-main)
  (display "pi-in-a-list") (newline)
  (pi-in-a-list-main)
  (display "pi-holds-closure") (newline)
  (pi-holds-closure-main)
  (display "pi-composed-vectors") (newline)
  (pi-composed-vectors-main)
  (display "pi-in-a-vector-given") (newline)
  (pi-in-a-vector-given-main)
  (display "pi-top-level") (newline)
  (pi-top-level-main)
  (display "pi-local-memo") (newline)
  (pi-local-memo-main)
  (display "pi-one-of-two-given") (newline)
  (pi-one-of-two-given-main)
  (display "pi-second-name") (newline)
  (pi-second-name-main)
  (display "pi-read-before") (newline)
  (pi-read-before-main)
  0)
