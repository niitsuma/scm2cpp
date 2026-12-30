;; Small programs, one form each: a variable named like one that its own first value reads, names that end with their block, closures that read a variable given another vector, and top-level variables defined after the functions that use them.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qf-element-of-made: a let's variable named like one in its own value, an element of a vector made on the way
(define (qf-element-of-made-made n x) (make-vector n x))
(define (qf-element-of-made-f n x) (let ((x (vector-ref (qf-element-of-made-made n (* 2.0 x)) 1))) (let ((v (make-vector n 7.0))) (+ x (vector-ref v 0)))))
(define (qf-element-of-made-main) (display (qf-element-of-made-f 3 1.5)) (newline) 0)

;; qf-element-of-rows
(define (qf-element-of-rows-made n x) (make-vector n x))
(define (qf-element-of-rows-f n r) (let ((r (vector-ref (vector (qf-element-of-rows-made n r) (qf-element-of-rows-made n 2.0)) 0))) (let ((v (make-vector n 7.0))) (+ (vector-ref r 1) (vector-ref v 0)))))
(define (qf-element-of-rows-main) (display (qf-element-of-rows-f 3 1.5)) (newline) 0)

;; qf-element-of-made-again
(define (qf-element-of-made-again-made n x) (make-vector n x))
(define (qf-element-of-made-again-f n x) (let* ((x (vector-ref (qf-element-of-made-again-made n x) 1)) (x (+ x 1.0)) (x (vector-ref (qf-element-of-made-again-made n x) 2))) x))
(define (qf-element-of-made-again-main) (display (qf-element-of-made-again-f 3 1.5)) (newline) 0)

;; qf-element-by-a-test
(define (qf-element-by-a-test-made n x) (make-vector n x))
(define (qf-element-by-a-test-f n x) (define h (make-hash)) (hash-set! h 0 x) (let ((x (hash-ref h 0)) (h (make-vector n x))) (+ x (vector-ref h 0))))
(define (qf-element-by-a-test-main) (display (qf-element-by-a-test-f 3 1.5)) (newline) 0)

;; qf-exchanged: swapped: each needs the other's old value
(define (qf-exchanged-f a b) (let ((a b) (b a)) (let ((a (+ a 1.0)) (b (* a 2.0))) (+ (* 10.0 a) b))))
(define (qf-exchanged-g v) (let ((v (vector-ref v 0)) (w (vector-ref v 1))) (vector-set! v 0 5.0) (+ (vector-ref v 0) (vector-ref w 0))))
(define (qf-exchanged-main) (display (qf-exchanged-f 1.0 2.0)) (display " ") (display (qf-exchanged-g (vector (make-vector 2 1.0) (make-vector 2 2.0)))) (newline) 0)

;; qf-old-value: the old value must not change under the name
(define (qf-old-value-f v) (let ((x (vector-ref v 0))) (let ((x (vector-ref v 1)) (y x)) (vector-set! v 1 9.0) (+ x y))))
(define (qf-old-value-g v x) (let ((x (vector-ref v x))) (vector-set! v 0 9.0) (vector-set! v 1 9.0) x))
(define (qf-old-value-main) (display (qf-old-value-f (vector 1.0 2.0))) (display " ") (display (qf-old-value-g (vector 1.0 2.0) 1)) (newline) 0)

;; qf-vector-of-the-old: a vector made from the one of the same name, and written
(define (qf-vector-of-the-old-tripled v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* 3.0 (vector-ref v i))))))
(define (qf-vector-of-the-old-f v n) (let ((v (qf-vector-of-the-old-tripled v n))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ 1.0 (vector-ref v i)))) (vector-ref v 1)))
(define (qf-vector-of-the-old-main) (let ((a (make-vector 4 2.0))) (display (qf-vector-of-the-old-f a 4)) (display " ") (display (vector-ref a 1)) (newline) 0))

;; qf-loop-of-the-old: loops whose variables start from one another's old values
(define (qf-loop-of-the-old-made n x) (make-vector n x))
(define (qf-loop-of-the-old-f n x) (do ((x (vector-ref (qf-loop-of-the-old-made n x) 1) (+ x 1.0)) (y x (* y 2.0)) (i 0 (+ i 1))) ((= i 3) (+ x y))))
(define (qf-loop-of-the-old-g x l) (let ((x (car (list x 2.0))) (l (cdr l))) (+ x (car l))))
(define (qf-loop-of-the-old-main) (display (qf-loop-of-the-old-f 3 1.5)) (display " ") (display (qf-loop-of-the-old-g 1.5 (list 1.0 7.0))) (newline) 0)

;; qf-table-of-the-old
(define (qf-table-of-the-old-f x) (let ((x (if (> x 1.0) (vector-ref (make-vector 5 x) 2) x)) (h (let ((h (make-hash))) (hash-set! h 0 x) h))) (let ((v (make-vector 5 9.0))) (+ x (hash-ref h 0) (vector-ref v 1)))))
(define (qf-table-of-the-old-main) (display (qf-table-of-the-old-f 3.0)) (newline) 0)

;; qf-named-let: a named let whose first values read the outer ones of the same names
(define (qf-named-let-made n x) (make-vector n x))
(define (qf-named-let-f n x) (let loop ((x (vector-ref (qf-named-let-made n x) 1)) (i 0) (n n)) (if (< i n) (loop (+ x (vector-ref (qf-named-let-made n x) i)) (+ i 1) n) x)))
(define (qf-named-let-g n x) (+ 1.0 (let loop ((x (vector-ref (qf-named-let-made n x) 1)) (i 0)) (if (< i n) (loop (+ x (vector-ref (qf-named-let-made n x) i)) (+ i 1)) x))))
(define (qf-named-let-h n x) (let loop ((x (vector-ref (qf-named-let-made n x) 1)) (i 0)) (if (< i n) (+ (loop (vector-ref (qf-named-let-made n (+ x 1.0)) i) (+ i 1)) x) x)))
(define (qf-named-let-main) (display (qf-named-let-f 3 1.5)) (display " ") (display (qf-named-let-g 3 1.5)) (display " ") (display (qf-named-let-h 3 1.5)) (newline) 0)

;; qf-table-list-promise: the same with a table, a list and a promise made on the way
(define (qf-table-list-promise-one x) (let ((h (make-hash))) (hash-set! h 0 x) h))
(define (qf-table-list-promise-f x) (let ((x (hash-ref (qf-table-list-promise-one x) 0)) (y (force (delay (+ x 1.0)))) (z (list-ref (list x 4.0) 1))) (let ((v (make-vector 9 8.0))) (+ x y z (vector-ref v 0)))))
(define (qf-table-list-promise-main) (display (qf-table-list-promise-f 1.5)) (newline) 0)

;; qf-one-of-two: one of two vectors, or one made there, by the name of one of them
(define (qf-one-of-two-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qf-one-of-two-f g w n) (let ((g (if (< (vector-ref g 0) 4.0) (make-vector n 2.0) (if (< (vector-ref g 1) 1.0) g w)))) (vector-set! g 1 7.0) (qf-one-of-two-total g n)))
(define (qf-one-of-two-main) (let* ((n 3) (a (make-vector n 1.0)) (b (make-vector n 5.0)) (c (make-vector n 6.0)))
  (display (qf-one-of-two-f a c n)) (display " ") (display (qf-one-of-two-f b c n)) (display " ") (display (vector-ref c 1)) (display " ") (display (vector-ref a 1)) (newline) 0))

;; qf-one-of-two-constant: the same of constant length, and in a loop's first values
(define qf-one-of-two-constant-g (make-vector 5 3.0))
(define (qf-one-of-two-constant-f k) (let ((qf-one-of-two-constant-g (if (< (vector-ref qf-one-of-two-constant-g k) 4.0) (make-vector 5 2.0) qf-one-of-two-constant-g))) (do ((i 0 (+ i 1))) ((= i 5)) (vector-set! qf-one-of-two-constant-g i (+ 1.0 (vector-ref qf-one-of-two-constant-g i)))) (vector-ref qf-one-of-two-constant-g 1)))
(define (qf-one-of-two-constant-h k) (do ((qf-one-of-two-constant-g (vector-ref qf-one-of-two-constant-g k) (+ qf-one-of-two-constant-g 1.0)) (i 0 (+ i 1))) ((= i 3) qf-one-of-two-constant-g)))
(define (qf-one-of-two-constant-main) (display (qf-one-of-two-constant-f 1)) (display " ") (display (qf-one-of-two-constant-h 2)) (display " ") (display (vector-ref qf-one-of-two-constant-g 1)) (newline) 0)

;; qf-read-by-the-next
(define (qf-read-by-the-next-f n x) (let ((x (* 2.0 x)) (v (make-vector n x))) (+ x (vector-ref v 0))))
(define (qf-read-by-the-next-main) (display (qf-read-by-the-next-f 3 1.5)) (newline) 0)

;; qf-read-by-a-large-one: a large vector, on the heap
(define (qf-read-by-a-large-one-f x) (let ((x (* 2.0 x)) (v (make-vector 200000 x))) (+ x (vector-ref v 0))))
(define (qf-read-by-a-large-one-main) (display (qf-read-by-a-large-one-f 1.5)) (newline) 0)

;; qf-read-in-a-loop: a loop
(define (qf-read-in-a-loop-f n x) (do ((x (* 2.0 x) (+ x 1.0)) (v (make-vector n x) v) (i 0 (+ i 1))) ((= i 2) (+ x (vector-ref v 0)))))
(define (qf-read-in-a-loop-main) (display (qf-read-in-a-loop-f 3 1.5)) (newline) 0)

;; qf-size: the size, and a vector of vectors
(define (qf-size-f n x) (let ((n (+ n 1)) (v (make-vector n x)) (m (make-vector n (make-vector n 1.0)))) (+ n (vector-length v) (vector-length m) (vector-length (vector-ref m 0)))))
(define (qf-size-main) (display (qf-size-f 3 1.5)) (newline) 0)

;; qf-spelled-alike: names that C++ spells alike
(define (qf-spelled-alike-f n x-y) (let ((x_y (* 2.0 x-y)) (v (make-vector n x-y))) (+ x_y (vector-ref v 0))))
(define (qf-spelled-alike-main) (display (qf-spelled-alike-f 3 1.5)) (newline) 0)

;; qf-exchanged-and-read: two that change places, and a table
(define (qf-exchanged-and-read-f a b n) (let ((a b) (b a) (h (make-hash)) (v (make-vector n a))) (hash-set! h 0 a) (+ (* 10.0 a) b (hash-ref h 0) (vector-ref v 1))))
(define (qf-exchanged-and-read-main) (display (qf-exchanged-and-read-f 1.0 2.0 3)) (newline) 0)

;; qf-constant-length: a constant length
(define (qf-constant-length-f x) (let ((x (* 2.0 x)) (v (make-vector 4 x)) (w (vector x 1.0))) (+ x (vector-ref v 0) (vector-ref w 0))))
(define (qf-constant-length-main) (display (qf-constant-length-f 1.5)) (newline) 0)

;; qf-loops-from-outside: loops whose first value is the variable of the same name outside, one variable and several
(define (qf-loops-from-outside-f v i n) (do ((i i (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (+ i (vector-ref v i)))
(define (qf-loops-from-outside-g i n) (do ((i i (+ i 1)) (s 0.0 (+ s i))) ((= i n) (+ s i))))
(define (qf-loops-from-outside-h i n) (let loop ((i i) (n n) (s 0.0)) (if (= i n) (+ s i) (loop (+ i 1) n (+ s i)))))
(define (qf-loops-from-outside-main) (let ((v (make-vector 9 1.5))) (display (qf-loops-from-outside-f v 2 7)) (display " ") (display (vector-ref v 6)) (display " ") (display (vector-ref v 1)) (display " ") (display (qf-loops-from-outside-g 2 5)) (display " ") (display (qf-loops-from-outside-h 2 5)) (newline) 0))

;; qf-three-deep: three in one another, and side by side; a closure that has the inner one
(define (qf-three-deep-f x) (let ((x (+ x 1.0))) (let ((x (* x 2.0))) (let ((x (- x 3.0)) (y x)) (+ (* 100.0 x) y)))))
(define (qf-three-deep-g x) (+ (let ((x (+ x 1.0))) (* x x)) (let ((x (+ x 2.0))) (* x x)) x))
(define (qf-three-deep-h x) (let ((x (+ x 1.0))) (let ((k (lambda (y) (+ x y)))) (let ((x (* x 5.0))) (+ (k x) x)))))
(define (qf-three-deep-main) (display (qf-three-deep-f 1.0)) (display " ") (display (qf-three-deep-g 1.0)) (display " ") (display (qf-three-deep-h 1.0)) (newline) 0)

;; qf-statements: statements, not values; the same name twice in one body
(define (qf-statements-f v n)
  (let ((n (- n 1))) (vector-set! v n 5.0))
  (let ((n (- n 2))) (vector-set! v n 6.0))
  (let ((x_2 1.0) (x 2.0)) (let ((x (* x 3.0))) (vector-set! v 0 (+ x x_2))))
  (+ (* 100.0 (vector-ref v 0)) (* 10.0 (vector-ref v (- n 1))) (vector-ref v (- n 2))))
(define (qf-statements-main) (display (qf-statements-f (make-vector 6 0.0) 6)) (newline) 0)

;; qf-named-like-a-function: named like a function that its value calls, or like a builtin
(define (qf-named-like-a-function-sq x) (* x x))
(define (qf-named-like-a-function-f x) (let ((qf-named-like-a-function-sq (qf-named-like-a-function-sq x))) (+ qf-named-like-a-function-sq 1.0)))
(define (qf-named-like-a-function-g a b) (let ((max (max a b)) (sqrt (sqrt a)) (abs (abs b))) (+ (* 100.0 max) (* 10.0 sqrt) abs)))
(define (qf-named-like-a-function-h l) (let ((list (cdr l)) (length (vector-length (vector 1 2 3)))) (+ (car list) length)))
(define (qf-named-like-a-function-main) (display (qf-named-like-a-function-f 3.0)) (display " ") (display (qf-named-like-a-function-g 4.0 -2.0)) (display " ") (display (qf-named-like-a-function-h (list 1.0 2.0))) (newline) 0)

;; qf-in-a-parallel-loop: in a parallel loop's body
(define (qf-in-a-parallel-loop-f v w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((x (vector-ref v i)) (k (+ i 1))) (let ((x (* x k)) (y (+ x 1.0))) (vector-set! w i (+ x y))))) (vector-ref w (- n 1)))
(define (qf-in-a-parallel-loop-main) (let* ((n 40) (v (make-vector n 1.5)) (w (make-vector n 0.0))) (display (qf-in-a-parallel-loop-f v w n)) (newline) 0))

;; qf-exchanged-in-a-loop: ... written in the loop under one name only
(define (qf-exchanged-in-a-loop-f x i n) (let ((s 0.0))
  (do ((j 0 (+ j 1)) (k x v) (v i k)) ((= j 3)) (vector-set! k 0 (+ (vector-ref k 0) 10.0)) (set! s (+ s (vector-ref v 0))))
  s))
(define (qf-exchanged-in-a-loop-main) (let ((a (make-vector 3 1.0)) (b (make-vector 3 2.0))) (display (qf-exchanged-in-a-loop-f a b 3)) (display " ") (display (vector-ref a 0)) (display " ") (display (vector-ref b 0)) (newline) 0))

;; qf-three-in-a-ring: ... three of them, the last is written
(define (qf-three-in-a-ring-f x y z n) (let ((s 0.0))
  (do ((j 0 (+ j 1)) (a x b) (b y c) (c z a)) ((= j 4)) (vector-set! c 0 (+ (vector-ref c 0) 10.0)) (set! s (+ s (vector-ref a 0) (* 100.0 (vector-ref b 0)))))
  s))
(define (qf-three-in-a-ring-main) (let ((a (make-vector 3 1.0)) (b (make-vector 3 2.0)) (c (make-vector 3 3.0))) (display (qf-three-in-a-ring-f a b c 3)) (display " ") (display (vector-ref a 0)) (display " ") (display (vector-ref b 0)) (display " ") (display (vector-ref c 0)) (newline) 0))

;; qf-exchanged-names-again: the names of an exchanging loop are other loops' as well, one of them of a vector that is written
(define (qf-exchanged-names-again-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qf-exchanged-names-again-f x i g n) (let ((s 0.0))
  (do ((j 0 (+ j 1)) (k x v) (v i k)) ((= j 3) (set! s (+ (vector-ref k 0) (* 10.0 (vector-ref v 0))))) (qf-exchanged-names-again-twice! x n))
  (do ((j 0 (+ j 1)) (x g g)) ((= j 2)) (set! s (+ s (vector-ref x 0))))
  (do ((j 0 (+ j 1)) (k i i) (g x k)) ((= j 2)) (set! s (+ s (vector-ref g 0))))
  s))
(define (qf-exchanged-names-again-main) (let* ((n 3) (a (make-vector n 1.0)) (b (make-vector n 2.0)) (c (make-vector n 5.0))) (display (qf-exchanged-names-again-f a b c n)) (display " ") (display (vector-ref a 0)) (newline) 0))

;; qf-closure-choice: a variable that a closure has, given a choice of itself and a parameter
(define (qf-closure-choice-f b n k) (define u (make-vector n 1.5)) (define (peek i) (* 0.5 (vector-ref u i))) (set! u (if (< (vector-ref b 0) 30.0) u b)) (+ (peek 1) (vector-ref u k)))
(define (qf-closure-choice-main) (let ((n 3)) (display (qf-closure-choice-f (make-vector n 2.0) n 1)) (newline) 0))

;; qf-closure-choice-other
(define (qf-closure-choice-other-f b n k) (define u (make-vector n 1.5)) (define (peek i) (* 0.5 (vector-ref u i))) (set! u (if (> (vector-ref b 0) 30.0) u b)) (+ (peek 1) (vector-ref u k)))
(define (qf-closure-choice-other-main) (let ((n 3)) (display (qf-closure-choice-other-f (make-vector n 2.0) n 1)) (newline) 0))

;; qf-choice-of-itself: no closure
(define (qf-choice-of-itself-f b n k) (define u (make-vector n 1.5)) (set! u (if (> (vector-ref b 0) 30.0) u b)) (+ (vector-ref u 1) (vector-ref u k)))
(define (qf-choice-of-itself-main) (let ((n 3)) (display (qf-choice-of-itself-f (make-vector n 2.0) n 1)) (newline) 0))

;; qf-lambda-choice: .. and a lambda that has it, so that it is in a box
(define (qf-lambda-choice-f b n k) (let ((u (make-vector n 1.5))) (let ((peek (lambda (i) (* 0.5 (vector-ref u i))))) (set! u (if (> (vector-ref b 0) 30.0) u b)) (+ (peek 1) (vector-ref u k)))))
(define (qf-lambda-choice-main) (let ((n 3)) (display (qf-lambda-choice-f (make-vector n 2.0) n 1)) (newline) 0))

;; qf-local-functions: replaced by one local function, read by another, written by a third
(define (qf-local-functions-f b n k)
  (define u (make-vector n 1.5))
  (define (peek i) (* 0.5 (vector-ref u i)))
  (define (new! x) (set! u (make-vector (* 2 n) x)) x)
  (define (put! i x) (vector-set! u i x) x)
  (let ((s (peek 1))) (new! 4.0) (put! 5 7.0) (+ s (peek 5) (peek 0))))
(define (qf-local-functions-main) (let ((n 3)) (display (qf-local-functions-f (make-vector n 2.0) n 1)) (newline) 0))

;; qf-local-functions-constant: the same of a constant length, of integers, and a loop around
(define (qf-local-functions-constant-f k)
  (define u (vector 1 2 3))
  (define (peek i) (* 2 (vector-ref u i)))
  (do ((i 0 (+ i 1)) (s 0 (+ s (peek i)))) ((= i 3) s) (set! u (vector (peek 0) (peek 1) i))))
(define (qf-local-functions-constant-main) (display (qf-local-functions-constant-f 1)) (newline) 0)

;; qf-parameter-replaced: a parameter that is replaced, read by a local function
(define (qf-parameter-replaced-f u n) (define (peek i) (* 0.5 (vector-ref u i))) (let ((s (peek 1))) (set! u (make-vector (* 2 n) 8.0)) (+ s (peek 4))))
(define (qf-parameter-replaced-main) (let ((n 3)) (display (qf-parameter-replaced-f (make-vector n 2.0) n)) (newline) 0))

;; qf-loop-replaces: a loop that is no tail call, reading what its own body replaces
(define (qf-loop-replaces-f n) (let ((u (make-vector n 1.0))) (let loop ((k 0)) (if (= k 3) 0.0 (begin (set! u (make-vector (* n (+ k 2)) (* 2.0 (vector-ref u 0)))) (+ (loop (+ k 1)) (vector-ref u (- n 1))))))))
(define (qf-loop-replaces-main) (display (qf-loop-replaces-f 3)) (newline) 0)

;; qf-table-after-use: a table of the top level, defined after the function that uses it
(define (qf-table-after-use-f k) (hash-set! qf-table-after-use-h2 k 2.0) (hash-ref qf-table-after-use-h2 k))
(define qf-table-after-use-h2 (make-hash))
(define (qf-table-after-use-main) (display (qf-table-after-use-f 1)) (display " ") (display (hash-count qf-table-after-use-h2)) (newline) 0)

;; qf-table-after-use-read
(define (qf-table-after-use-read-f k) (hash-has-key? qf-table-after-use-read-h2 k))
(define qf-table-after-use-read-h2 (make-hash))
(define (qf-table-after-use-read-main) (hash-set! qf-table-after-use-read-h2 1 2.0) (display (if (qf-table-after-use-read-f 1) 1 0)) (display " ") (display (hash-count qf-table-after-use-read-h2)) (newline) 0)

;; qf-table-of-one-function: used by nobody but one function
(define (qf-table-of-one-function-f k) (hash-set! qf-table-of-one-function-h2 k 2.0) k)
(define qf-table-of-one-function-h2 (make-hash))
(define (qf-table-of-one-function-main) (display (qf-table-of-one-function-f 1)) (newline) 0)

;; qf-list-promise-function: a list, a promise and a closure defined after the function that uses them
(define (qf-list-promise-function-f k) (+ (car qf-list-promise-function-l) (force qf-list-promise-function-p) (qf-list-promise-function-g k)))
(define qf-list-promise-function-l (list 1.0 2.0))
(define qf-list-promise-function-p (delay (+ 1.0 (car qf-list-promise-function-l))))
(define qf-list-promise-function-g (lambda (i) (* 2.0 i)))
(define (qf-list-promise-function-main) (display (qf-list-promise-function-f 1.5)) (newline) 0)

;; qf-table-of-vectors: a table of vectors after its user
(define (qf-table-of-vectors-put! k x) (hash-set! qf-table-of-vectors-h k (make-vector 3 x)))
(define (qf-table-of-vectors-at k) (vector-ref (hash-ref qf-table-of-vectors-h k) 1))
(define qf-table-of-vectors-h (make-hash))
(define (qf-table-of-vectors-main) (qf-table-of-vectors-put! 1 2.0) (vector-set! (hash-ref qf-table-of-vectors-h 1) 1 5.0) (display (qf-table-of-vectors-at 1)) (newline) 0)

;; qf-memo: integers and a memo function
(define (qf-memo-fib n) (if (hash-has-key? qf-memo-memo n) (hash-ref qf-memo-memo n) (let ((v (if (< n 2) n (+ (qf-memo-fib (- n 1)) (qf-memo-fib (- n 2)))))) (hash-set! qf-memo-memo n v) v)))
(define qf-memo-memo (make-hash))
(define (qf-memo-main) (display (qf-memo-fib 30)) (newline) 0)

;; qf-changed-meanwhile: the value of d is worked out after k's, which changes what it reads
(define qf-changed-meanwhile-g (make-vector 3 1.0))
(define (qf-changed-meanwhile-f0 i) (vector-ref qf-changed-meanwhile-g i))
(define (qf-changed-meanwhile-bump! v) (vector-set! v 0 2.0) 1)
(define (qf-changed-meanwhile-f i) (* qf-changed-meanwhile-d i))
(define qf-changed-meanwhile-k (qf-changed-meanwhile-bump! qf-changed-meanwhile-g))
(define qf-changed-meanwhile-d (qf-changed-meanwhile-f0 0))
(define (qf-changed-meanwhile-main) (display (qf-changed-meanwhile-f 1.0)) (display " ") (display qf-changed-meanwhile-k) (newline) 0)

;; qf-numbers-and-rows
(define qf-numbers-and-rows-g (make-vector 3 1.0))
(define (qf-numbers-and-rows-f i) (+ (vector-ref (vector-ref qf-numbers-and-rows-m 0) i) qf-numbers-and-rows-n qf-numbers-and-rows-x))
(define qf-numbers-and-rows-n 40)
(define qf-numbers-and-rows-x (* 0.5 qf-numbers-and-rows-n))
(define qf-numbers-and-rows-m (vector qf-numbers-and-rows-g (make-vector 3 2.0)))
(define (qf-numbers-and-rows-main) (display (qf-numbers-and-rows-f 1)) (newline) 0)

;; qf-filled-by-a-loop: a table filled by a loop, after its user
(define (qf-filled-by-a-loop-f i) (vector-ref qf-filled-by-a-loop-squares i))
(define qf-filled-by-a-loop-squares (let ((v (make-vector 10 0))) (do ((i 0 (+ i 1))) ((= i 10) v) (vector-set! v i (* i i)))))
(define (qf-filled-by-a-loop-main) (display (qf-filled-by-a-loop-f 3)) (newline) 0)

;; qf-statement-between: a statement of the top level between
(define (qf-statement-between-f k) (+ (hash-ref qf-statement-between-h k) (vector-ref qf-statement-between-v 0)))
(define qf-statement-between-h (make-hash))
(hash-set! qf-statement-between-h 1 2.5)
(define qf-statement-between-v (make-vector 4 (hash-ref qf-statement-between-h 1)))
(define (qf-statement-between-main) (display (qf-statement-between-f 1)) (newline) 0)

;; qf-table-replaced: a table that is replaced
(define (qf-table-replaced-f k) (hash-set! qf-table-replaced-h k 1.5) (hash-count qf-table-replaced-h))
(define (qf-table-replaced-new!) (set! qf-table-replaced-h (make-hash)) 0)
(define qf-table-replaced-h (make-hash))
(define (qf-table-replaced-main) (qf-table-replaced-f 1) (qf-table-replaced-f 2) (qf-table-replaced-new!) (display (qf-table-replaced-f 3)) (newline) 0)

;; qf-closure-after-use
(define (qf-closure-after-use-f x) (qf-closure-after-use-twice x))
(define (qf-closure-after-use-scaled c) (lambda (x) (* c x)))
(define qf-closure-after-use-twice (qf-closure-after-use-scaled 2.0))
(define (qf-closure-after-use-main) (display (qf-closure-after-use-f 3.0)) (newline) 0)

;; qf-named-like-a-parameter: in the arm of a choice: after the inner let the name is the parameter's again
(define (qf-named-like-a-parameter-f b n) (let ((s 0.0)) (if (> n 1) (begin (let ((b 2.0)) (set! s (+ s b))) (set! s (+ s (* 10.0 b)))) (set! s b)) s))
(define (qf-named-like-a-parameter-main) (display (qf-named-like-a-parameter-f 1.5 3)) (newline) 0)

;; qf-named-like-one-around-the-loop: in a loop's body
(define (qf-named-like-one-around-the-loop-f v n) (let ((x 3.0) (s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (let ((x (vector-ref v i))) (set! s (+ s x))) (set! s (+ s (* 100.0 x))))))
(define (qf-named-like-one-around-the-loop-main) (display (qf-named-like-one-around-the-loop-f (vector 1.0 2.0 3.0) 3)) (newline) 0)

;; qf-vector-in-a-branch: a vector, written under both names
(define (qf-vector-in-a-branch-f b n) (let ((y 0.0)) (when (> n 1) (let ((b (make-vector n 1.0))) (vector-set! b 0 5.0) (set! y (vector-ref b 0))) (vector-set! b 1 (+ y (vector-ref b 1)))) (+ (vector-ref b 0) (* 10.0 (vector-ref b 1)))))
(define (qf-vector-in-a-branch-main) (display (qf-vector-in-a-branch-f (make-vector 3 2.0) 3)) (newline) 0)

;; qf-define-in-a-let: a definition in the let's body; a let in a let; the use in a later loop
(define (qf-define-in-a-let-f z n) (let ((s 0.0)) (cond ((> n 1) (let ((y 1.0)) (define z (+ y 1.0)) (set! s (+ s z))) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s z)))) (else (set! s z))) s))
(define (qf-define-in-a-let-g x n) (let ((s 0.0)) (when (> n 1) (let ((y 1.0)) (let ((x (+ y 1.0))) (set! s (+ s x))) (set! s (+ s y))) (set! s (+ s (* 10.0 x)))) s))
(define (qf-define-in-a-let-main) (display (qf-define-in-a-let-f 1.5 3)) (display " ") (display (qf-define-in-a-let-g 1.5 3)) (newline) 0)

;; qf-lets-side-by-side: lets side by side in a nested block, and the parameter not used after them
(define (qf-lets-side-by-side-f x n) (let ((s 0.0)) (when (> n 1) (let ((x 1.0)) (set! s (+ s x))) (let ((x 2.0)) (set! s (+ s x)))) s))
(define (qf-lets-side-by-side-main) (display (qf-lets-side-by-side-f 1.5 3)) (newline) 0)

;; qf-in-loops-and-closures: in a closure's body and in a parallel loop
(define (qf-in-loops-and-closures-f v w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((n (* 1.0 i))) (vector-set! w i n)) (vector-set! v i (+ n (vector-ref w i)))) (let ((g (lambda (k) (let ((k (* k 2.0))) (vector-set! v 0 k)) (+ k n)))) (g 1.5)))
(define (qf-in-loops-and-closures-main) (let* ((n 40) (v (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qf-in-loops-and-closures-f v w n)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref v 5)) (newline) 0))

;; qf-named-like-a-captured-one: a closure's variable of the same name as a let inside its body
(define (qf-named-like-a-captured-one-f v n) (let ((g (lambda (k) (let ((n 2.0)) (vector-set! v 0 (+ n k))) (+ k n)))) (+ (g 1.0) (* 100.0 (vector-ref v 0)))))
(define (qf-named-like-a-captured-one-h v n) (define (g k) (let ((n 2.0)) (vector-set! v 0 (+ n k))) (+ k n)) (+ (g 1.0) (* 100.0 (vector-ref v 0))))
(define (qf-named-like-a-captured-one-main) (display (qf-named-like-a-captured-one-f (make-vector 3 0.0) 7)) (display " ") (display (qf-named-like-a-captured-one-h (make-vector 3 0.0) 7)) (newline) 0)

;; qf-let-like-a-local-function: a local function, then a let of its name
(define (qf-let-like-a-local-function-f x n) (define (k i) (* 2.0 i)) (define a (k x)) (let ((k 5.0) (a (+ a 1.0))) (+ k a n)))
(define (qf-let-like-a-local-function-main) (display (qf-let-like-a-local-function-f 1.5 2)) (newline) 0)

;; qf-define-like-a-parameter: a definition with a parameter's name
(define (qf-define-like-a-parameter-f k n) (define v (make-vector n 1.0)) (define (g k) (* k 2.0)) (+ (g (vector-ref v 0)) k))
(define (qf-define-like-a-parameter-h x n) (define (g y) (define x (* y 3.0)) (+ x y)) (+ (g 1.0) x))
(define (qf-define-like-a-parameter-p n k) (define k (make-vector n 1.5)) (vector-ref k 1))
(define (qf-define-like-a-parameter-main) (display (qf-define-like-a-parameter-f 1.5 3)) (display " ") (display (qf-define-like-a-parameter-h 1.5 3)) (display " ") (display (qf-define-like-a-parameter-p 3 7)) (newline) 0)

;; qf-define-in-lets: a let's variable and a definition in its body; two lets side by side
(define (qf-define-in-lets-f x) (+ (let ((y (* x 2.0))) (define z (+ y 1.0)) (* z y)) (let ((z x)) (define y (+ z 5.0)) (* z y))))
(define (qf-define-in-lets-g x) (let ((y (* x 2.0))) (define y (+ x 1.0)) (* x y)))
(define (qf-define-in-lets-h v) (let ((y 1.0)) (define (z i) (vector-set! v i y)) (z 0)) (let ((y 2.0)) (define (z i) (vector-set! v i y)) (z 1)) (+ (vector-ref v 0) (* 10.0 (vector-ref v 1))))
(define (qf-define-in-lets-main) (display (qf-define-in-lets-f 1.5)) (display " ") (display (qf-define-in-lets-g 1.5)) (display " ") (display (qf-define-in-lets-h (make-vector 3 0.0))) (newline) 0)

;; qf-define-in-branches: in the arms of a choice, and in a loop's body
(define (qf-define-in-branches-f x n) (define s 0.0) (cond ((> x 1.0) (let () (define s (* x 2.0)) (+ s n))) (else (let () (define s (* x 4.0)) (- s n)))))
(define (qf-define-in-branches-g n) (define s 0.0) (do ((i 0 (+ i 1))) ((= i n) s) (let ((t (* 2 i))) (define (s2 k) (+ k t)) (set! s (+ s (s2 1))))))
(define (qf-define-in-branches-main) (display (qf-define-in-branches-f 1.5 2)) (display " ") (display (qf-define-in-branches-f 0.5 2)) (display " ") (display (qf-define-in-branches-g 4)) (newline) 0)

;; qf-let-like-a-loop: a let's variable named like a loop before it in the block, in C++ a function object there
(define (qf-let-like-a-loop-put! v k x) (vector-set! v k x) x)
(define (qf-let-like-a-loop-f v n) (let ((s 0.0)) (let a ((i 0) (w v)) (if (< i 2) (begin (vector-set! w i 1.5) (a (+ i 1) (make-vector n 3.0))) (qf-let-like-a-loop-put! w 1 2.0))) (let ((a (make-vector n 0.5))) (set! s (+ s (vector-ref a 0)))) (let ((a 2.0)) (+ s a (vector-ref v 0)))))
(define (qf-let-like-a-loop-main) (display (qf-let-like-a-loop-f (make-vector 4 0.25) 4)) (newline) 0)

(define (main)
  (display "qf-element-of-made") (newline)
  (qf-element-of-made-main)
  (display "qf-element-of-rows") (newline)
  (qf-element-of-rows-main)
  (display "qf-element-of-made-again") (newline)
  (qf-element-of-made-again-main)
  (display "qf-element-by-a-test") (newline)
  (qf-element-by-a-test-main)
  (display "qf-exchanged") (newline)
  (qf-exchanged-main)
  (display "qf-old-value") (newline)
  (qf-old-value-main)
  (display "qf-vector-of-the-old") (newline)
  (qf-vector-of-the-old-main)
  (display "qf-loop-of-the-old") (newline)
  (qf-loop-of-the-old-main)
  (display "qf-table-of-the-old") (newline)
  (qf-table-of-the-old-main)
  (display "qf-named-let") (newline)
  (qf-named-let-main)
  (display "qf-table-list-promise") (newline)
  (qf-table-list-promise-main)
  (display "qf-one-of-two") (newline)
  (qf-one-of-two-main)
  (display "qf-one-of-two-constant") (newline)
  (qf-one-of-two-constant-main)
  (display "qf-read-by-the-next") (newline)
  (qf-read-by-the-next-main)
  (display "qf-read-by-a-large-one") (newline)
  (qf-read-by-a-large-one-main)
  (display "qf-read-in-a-loop") (newline)
  (qf-read-in-a-loop-main)
  (display "qf-size") (newline)
  (qf-size-main)
  (display "qf-spelled-alike") (newline)
  (qf-spelled-alike-main)
  (display "qf-exchanged-and-read") (newline)
  (qf-exchanged-and-read-main)
  (display "qf-constant-length") (newline)
  (qf-constant-length-main)
  (display "qf-loops-from-outside") (newline)
  (qf-loops-from-outside-main)
  (display "qf-three-deep") (newline)
  (qf-three-deep-main)
  (display "qf-statements") (newline)
  (qf-statements-main)
  (display "qf-named-like-a-function") (newline)
  (qf-named-like-a-function-main)
  (display "qf-in-a-parallel-loop") (newline)
  (qf-in-a-parallel-loop-main)
  (display "qf-exchanged-in-a-loop") (newline)
  (qf-exchanged-in-a-loop-main)
  (display "qf-three-in-a-ring") (newline)
  (qf-three-in-a-ring-main)
  (display "qf-exchanged-names-again") (newline)
  (qf-exchanged-names-again-main)
  (display "qf-closure-choice") (newline)
  (qf-closure-choice-main)
  (display "qf-closure-choice-other") (newline)
  (qf-closure-choice-other-main)
  (display "qf-choice-of-itself") (newline)
  (qf-choice-of-itself-main)
  (display "qf-lambda-choice") (newline)
  (qf-lambda-choice-main)
  (display "qf-local-functions") (newline)
  (qf-local-functions-main)
  (display "qf-local-functions-constant") (newline)
  (qf-local-functions-constant-main)
  (display "qf-parameter-replaced") (newline)
  (qf-parameter-replaced-main)
  (display "qf-loop-replaces") (newline)
  (qf-loop-replaces-main)
  (display "qf-table-after-use") (newline)
  (qf-table-after-use-main)
  (display "qf-table-after-use-read") (newline)
  (qf-table-after-use-read-main)
  (display "qf-table-of-one-function") (newline)
  (qf-table-of-one-function-main)
  (display "qf-list-promise-function") (newline)
  (qf-list-promise-function-main)
  (display "qf-table-of-vectors") (newline)
  (qf-table-of-vectors-main)
  (display "qf-memo") (newline)
  (qf-memo-main)
  (display "qf-changed-meanwhile") (newline)
  (qf-changed-meanwhile-main)
  (display "qf-numbers-and-rows") (newline)
  (qf-numbers-and-rows-main)
  (display "qf-filled-by-a-loop") (newline)
  (qf-filled-by-a-loop-main)
  (display "qf-statement-between") (newline)
  (qf-statement-between-main)
  (display "qf-table-replaced") (newline)
  (qf-table-replaced-main)
  (display "qf-closure-after-use") (newline)
  (qf-closure-after-use-main)
  (display "qf-named-like-a-parameter") (newline)
  (qf-named-like-a-parameter-main)
  (display "qf-named-like-one-around-the-loop") (newline)
  (qf-named-like-one-around-the-loop-main)
  (display "qf-vector-in-a-branch") (newline)
  (qf-vector-in-a-branch-main)
  (display "qf-define-in-a-let") (newline)
  (qf-define-in-a-let-main)
  (display "qf-lets-side-by-side") (newline)
  (qf-lets-side-by-side-main)
  (display "qf-in-loops-and-closures") (newline)
  (qf-in-loops-and-closures-main)
  (display "qf-named-like-a-captured-one") (newline)
  (qf-named-like-a-captured-one-main)
  (display "qf-let-like-a-local-function") (newline)
  (qf-let-like-a-local-function-main)
  (display "qf-define-like-a-parameter") (newline)
  (qf-define-like-a-parameter-main)
  (display "qf-define-in-lets") (newline)
  (qf-define-in-lets-main)
  (display "qf-define-in-branches") (newline)
  (qf-define-in-branches-main)
  (display "qf-let-like-a-loop") (newline)
  (qf-let-like-a-loop-main)
  0)
