;; Small programs, one form each: vectors that are made in the middle of an expression, by a promise, a call or vector-map, and what the arguments beside them see.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qe-promise-element-top: a promise's vector among the elements of an array, worked out before another one
(define qe-promise-element-top-size 2)
(define qe-promise-element-top-g (make-hash))
(define (qe-promise-element-top-row k) (hash-ref qe-promise-element-top-g k))
(define qe-promise-element-top-top-p (delay (make-vector qe-promise-element-top-size 1.0)))
(define (qe-promise-element-top-f n) (let ((m (vector (make-vector n 0.5) (force qe-promise-element-top-top-p) (hash-ref qe-promise-element-top-g 1)))) (vector-ref (vector-ref m 1) 1)))
(define (qe-promise-element-top-main) (hash-set! qe-promise-element-top-g 1 (make-vector qe-promise-element-top-size 3.0)) (display (qe-promise-element-top-f 2)) (newline) 0)

;; qe-promise-element
(define qe-promise-element-size 2)
(define qe-promise-element-g (make-hash))
(define (qe-promise-element-row k) (hash-ref qe-promise-element-g k))
(define (qe-promise-element-f n) (let* ((p (delay (make-vector n 1.0))) (m (vector (make-vector n 0.5) (force p) (hash-ref qe-promise-element-g 1)))) (vector-ref (vector-ref m 1) 1)))
(define (qe-promise-element-main) (hash-set! qe-promise-element-g 1 (make-vector qe-promise-element-size 3.0)) (display (qe-promise-element-f 2)) (newline) 0)

;; qe-call-element
(define (qe-call-element-made n) (make-vector n 4.0))
(define qe-call-element-size 2)
(define qe-call-element-g (make-hash))
(define (qe-call-element-row k) (hash-ref qe-call-element-g k))
(define (qe-call-element-f n) (let* ((m (vector (make-vector n 0.5) (qe-call-element-made n) (hash-ref qe-call-element-g 1)))) (vector-ref (vector-ref m 1) 1)))
(define (qe-call-element-main) (hash-set! qe-call-element-g 1 (make-vector qe-call-element-size 3.0)) (display (qe-call-element-f 2)) (newline) 0)

;; qe-promise-argument
(define qe-promise-argument-size 2)
(define qe-promise-argument-g (make-hash))
(define (qe-promise-argument-use a b) (+ (vector-ref a 1) (vector-ref b 1)))
(define (qe-promise-argument-f n) (let* ((p (delay (make-vector n 1.0)))) (qe-promise-argument-use (force p) (hash-ref qe-promise-argument-g 1))))
(define (qe-promise-argument-main) (hash-set! qe-promise-argument-g 1 (make-vector qe-promise-argument-size 3.0)) (display (qe-promise-argument-f 2)) (newline) 0)

;; qe-promise-in-list
(define qe-promise-in-list-size 2)
(define qe-promise-in-list-g (make-hash))
(define (qe-promise-in-list-f n) (let* ((p (delay (make-vector n 1.0)))) (let ((l (list (force p) (hash-ref qe-promise-in-list-g 1)))) (vector-ref (car l) 1))))
(define (qe-promise-in-list-main) (hash-set! qe-promise-in-list-g 1 (make-vector qe-promise-in-list-size 3.0)) (display (qe-promise-in-list-f 2)) (newline) 0)

;; qe-promise-written
(define qe-promise-written-size 2)
(define qe-promise-written-g (make-hash))
(define (qe-promise-written-f n) (let* ((p (delay (make-vector n 1.0)))) (let ((l (list (force p) (hash-ref qe-promise-written-g 1)))) (vector-set! (car l) 1 7.0) (vector-ref (force p) 1))))
(define (qe-promise-written-main) (hash-set! qe-promise-written-g 1 (make-vector qe-promise-written-size 3.0)) (display (qe-promise-written-f 2)) (newline) 0)

;; qe-promise-writes: the promise writes the vector that the next argument reads: bound in order
(define qe-promise-writes-size 2)
(define qe-promise-writes-g (make-hash))
(define (qe-promise-writes-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-writes-g 1) 0 9.0) (make-vector n 1.0)))) (m (vector (make-vector n 0.5) (force p) (hash-ref qe-promise-writes-g 1)))) (+ (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref m 2) 0))))
(define (qe-promise-writes-main) (hash-set! qe-promise-writes-g 1 (make-vector qe-promise-writes-size 3.0)) (display (qe-promise-writes-f 2)) (newline) 0)

;; qe-promise-writes-argument
(define qe-promise-writes-argument-size 2)
(define qe-promise-writes-argument-g (make-hash))
(define (qe-promise-writes-argument-use a b) (+ (vector-ref a 1) (vector-ref b 0)))
(define (qe-promise-writes-argument-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-writes-argument-g 1) 0 9.0) (make-vector n 1.0))))) (qe-promise-writes-argument-use (force p) (vector-copy (hash-ref qe-promise-writes-argument-g 1)))))
(define (qe-promise-writes-argument-main) (hash-set! qe-promise-writes-argument-g 1 (make-vector qe-promise-writes-argument-size 3.0)) (display (qe-promise-writes-argument-f 2)) (newline) 0)

;; qe-promise-writes-list
(define qe-promise-writes-list-size 2)
(define qe-promise-writes-list-g (make-hash))
(define (qe-promise-writes-list-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-writes-list-g 1) 0 9.0) (make-vector n 1.0)))) (l (list (force p) (vector-copy (hash-ref qe-promise-writes-list-g 1))))) (+ (vector-ref (car l) 1) (vector-ref (list-ref l 1) 0))))
(define (qe-promise-writes-list-main) (hash-set! qe-promise-writes-list-g 1 (make-vector qe-promise-writes-list-size 3.0)) (display (qe-promise-writes-list-f 2)) (newline) 0)

;; qe-promise-other-name: the vector of the promise is written afterwards by its other name
(define qe-promise-other-name-size 2)
(define qe-promise-other-name-g (make-hash))
(define qe-promise-other-name-w (make-vector qe-promise-other-name-size 4.0))
(define (qe-promise-other-name-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-other-name-g 1) 0 9.0) qe-promise-other-name-w))) (m (vector (make-vector n 0.5) (force p) (hash-ref qe-promise-other-name-g 1)))) (vector-set! qe-promise-other-name-w 1 6.0) (+ (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref m 2) 0))))
(define (qe-promise-other-name-main) (hash-set! qe-promise-other-name-g 1 (make-vector qe-promise-other-name-size 3.0)) (display (qe-promise-other-name-f 2)) (newline) 0)

;; qe-promise-own-name: .. and by the promise's own
(define qe-promise-own-name-size 2)
(define qe-promise-own-name-g (make-hash))
(define (qe-promise-own-name-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-own-name-g 1) 0 9.0) (make-vector n 1.0)))) (m (vector (make-vector n 0.5) (force p) (hash-ref qe-promise-own-name-g 1)))) (vector-set! (force p) 1 6.0) (+ (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref m 2) 0))))
(define (qe-promise-own-name-main) (hash-set! qe-promise-own-name-g 1 (make-vector qe-promise-own-name-size 3.0)) (display (qe-promise-own-name-f 2)) (newline) 0)

;; qe-promise-numbers: the same without an array: the vector is only read, copied, handed on
(define qe-promise-numbers-size 2)
(define qe-promise-numbers-g (make-hash))
(define (qe-promise-numbers-f n) (let* ((p (delay (begin (vector-set! (hash-ref qe-promise-numbers-g 1) 0 9.0) (make-vector n 1.0)))) (l (vector (vector-ref (force p) 1) (vector-ref (hash-ref qe-promise-numbers-g 1) 0)))) (+ (vector-ref l 0) (vector-ref l 1))))
(define (qe-promise-numbers-main) (hash-set! qe-promise-numbers-g 1 (make-vector qe-promise-numbers-size 3.0)) (display (qe-promise-numbers-f 2)) (newline) 0)

;; qe-call-writes
(define qe-call-writes-size 2)
(define qe-call-writes-g (make-hash))
(define (qe-call-writes-made n) (vector-set! (hash-ref qe-call-writes-g 1) 0 9.0) (make-vector n 1.0))
(define (qe-call-writes-f n) (let* ((m (vector (make-vector n 0.5) (qe-call-writes-made n) (hash-ref qe-call-writes-g 1)))) (+ (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref m 2) 0))))
(define (qe-call-writes-main) (hash-set! qe-call-writes-g 1 (make-vector qe-call-writes-size 3.0)) (display (qe-call-writes-f 2)) (newline) 0)

;; qe-made-by-a-let: a vector made on the way in an expression, an element of an array
(define qe-made-by-a-let-size 2)
(define (qe-made-by-a-let-f n) (let ((m (vector (make-vector n 0.5) (let ((v (make-vector n 2.0))) (vector-set! v 0 7.0) v)))) (vector-ref (vector-ref m 1) 0)))
(define (qe-made-by-a-let-main) (display (qe-made-by-a-let-f qe-made-by-a-let-size)) (newline) 0)

;; qe-to-a-writer-promise: arguments that are made on the way, to a function that writes its parameter
(define qe-to-a-writer-promise-size 3)
(define (qe-to-a-writer-promise-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-promise-f n) (let ((p (delay (make-vector n 1.5)))) (qe-to-a-writer-promise-first! (force p) n)))
(define (qe-to-a-writer-promise-main) (display (qe-to-a-writer-promise-f qe-to-a-writer-promise-size)) (newline) 0)

;; qe-to-a-writer-mapped
(define qe-to-a-writer-mapped-size 3)
(define (qe-to-a-writer-mapped-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-mapped-f n a) (qe-to-a-writer-mapped-first! (vector-map (lambda (x) (+ x 1.0)) a) n))
(define (qe-to-a-writer-mapped-main) (display (qe-to-a-writer-mapped-f qe-to-a-writer-mapped-size (make-vector qe-to-a-writer-mapped-size 2.0))) (newline) 0)

;; qe-to-a-writer-missing
(define qe-to-a-writer-missing-size 3)
(define (qe-to-a-writer-missing-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-missing-f n h) (qe-to-a-writer-missing-first! (hash-ref h 1 (make-vector n 4.0)) n))
(define (qe-to-a-writer-missing-main) (let ((h (make-hash))) (hash-set! h 0 (make-vector qe-to-a-writer-missing-size 2.0)) (display (qe-to-a-writer-missing-f qe-to-a-writer-missing-size h)) (newline) 0))

;; qe-to-a-writer-list
(define qe-to-a-writer-list-size 3)
(define (qe-to-a-writer-list-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-list-f n) (qe-to-a-writer-list-first! (car (list (make-vector n 1.0))) n))
(define (qe-to-a-writer-list-main) (display (qe-to-a-writer-list-f qe-to-a-writer-list-size)) (newline) 0)

;; qe-to-a-writer-row
(define qe-to-a-writer-row-size 3)
(define (qe-to-a-writer-row-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-row-f n) (qe-to-a-writer-row-first! (vector-ref (vector (make-vector n 1.0) (make-vector n 2.0)) 1) n))
(define (qe-to-a-writer-row-main) (display (qe-to-a-writer-row-f qe-to-a-writer-row-size)) (newline) 0)

;; qe-to-a-writer-choice
(define qe-to-a-writer-choice-size 3)
(define (qe-to-a-writer-choice-first! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))
(define (qe-to-a-writer-choice-f n) (let ((p (delay (make-vector n 1.5)))) (+ (qe-to-a-writer-choice-first! (if (> n 2) (force p) (make-vector n 1.0)) n) (qe-to-a-writer-choice-first! (begin (display "x ") (force p)) n))))
(define (qe-to-a-writer-choice-main) (display (qe-to-a-writer-choice-f qe-to-a-writer-choice-size)) (newline) 0)

;; qe-mapped-argument
(define qe-mapped-argument-size 3)
(define (qe-mapped-argument-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-argument-f n a) (qe-mapped-argument-total (vector-map (lambda (x) (+ x 1.0)) a) n))
(define (qe-mapped-argument-main) (display (qe-mapped-argument-f qe-mapped-argument-size (make-vector qe-mapped-argument-size 2.0))) (newline) 0)

;; qe-mapped-named
(define qe-mapped-named-size 3)
(define (qe-mapped-named-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-named-f n a) (let ((w (vector-map (lambda (x) (+ x 1.0)) a))) (qe-mapped-named-total w n)))
(define (qe-mapped-named-main) (display (qe-mapped-named-f qe-mapped-named-size (make-vector qe-mapped-named-size 2.0))) (newline) 0)

;; qe-mapped-copy
(define qe-mapped-copy-size 3)
(define (qe-mapped-copy-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-copy-f n a) (qe-mapped-copy-total (vector-map (lambda (x) (+ x 1.0)) (vector-copy a)) n))
(define (qe-mapped-copy-main) (display (qe-mapped-copy-f qe-mapped-copy-size (make-vector qe-mapped-copy-size 2.0))) (newline) 0)

;; qe-mapped-in-main
(define qe-mapped-in-main-size 3)
(define (qe-mapped-in-main-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-in-main-main) (let ((a (make-vector qe-mapped-in-main-size 2.0))) (display (qe-mapped-in-main-total (vector-map (lambda (x) (+ x 1.0)) a) qe-mapped-in-main-size)) (newline) 0))

;; qe-mapped-integers
(define (qe-mapped-integers-total v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-integers-main) (let ((a (vector 1 2 3))) (display (qe-mapped-integers-total (vector-map (lambda (x) (* x x)) a) 3)) (newline) 0))

;; qe-mapped-rows
(define qe-mapped-rows-size 3)
(define (qe-mapped-rows-rows m n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (vector-ref m i) 1)))) ((= i n) s)))
(define (qe-mapped-rows-main) (let ((m (vector (make-vector qe-mapped-rows-size 1.0) (make-vector qe-mapped-rows-size 2.0)))) (display (qe-mapped-rows-rows (vector-map (lambda (r) (vector-copy r)) m) 2)) (newline) 0))

;; qe-mapped-length
(define qe-mapped-length-size 3)
(define (qe-mapped-length-first v) (vector-ref v 0))
(define (qe-mapped-length-main) (let ((h (make-hash)) (a (make-vector qe-mapped-length-size 2.0))) (hash-set! h 0 (vector-map (lambda (x) (+ x 1.0)) a)) (display (qe-mapped-length-first (hash-ref h 0))) (display " ") (display (vector-length (vector-map (lambda (x) (+ x 1.0)) a))) (newline) 0))

;; qe-mapped-in-table
(define qe-mapped-in-table-size 3)
(define (qe-mapped-in-table-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-in-table-first v) (vector-ref v 0))
(define (qe-mapped-in-table-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-in-table-main) (let ((h (make-hash)) (a (make-vector qe-mapped-in-table-size 2.0))) (hash-set! h 0 (vector-map (lambda (x) (* 2.0 x)) a)) (display (qe-mapped-in-table-first (hash-ref h 0))) (newline) 0))

;; qe-mapped-in-table-written
(define qe-mapped-in-table-written-size 3)
(define (qe-mapped-in-table-written-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-in-table-written-first v) (vector-ref v 0))
(define (qe-mapped-in-table-written-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-in-table-written-main) (let ((h (make-hash)) (a (make-vector qe-mapped-in-table-written-size 2.0))) (hash-set! h 0 (vector-map (lambda (x) (* 2.0 x)) a)) (vector-set! (hash-ref h 0) 0 5.0) (display (qe-mapped-in-table-written-first (hash-ref h 0))) (newline) 0))

;; qe-mapped-in-list
(define qe-mapped-in-list-size 3)
(define (qe-mapped-in-list-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-in-list-first v) (vector-ref v 0))
(define (qe-mapped-in-list-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-in-list-main) (let* ((a (make-vector qe-mapped-in-list-size 2.0)) (l (list (vector-map (lambda (x) (* 2.0 x)) a) a))) (display (qe-mapped-in-list-first (car l))) (newline) 0))

;; qe-mapped-in-list-written
(define qe-mapped-in-list-written-size 3)
(define (qe-mapped-in-list-written-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-in-list-written-first v) (vector-ref v 0))
(define (qe-mapped-in-list-written-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-in-list-written-main) (let* ((a (make-vector qe-mapped-in-list-written-size 2.0)) (l (list (vector-map (lambda (x) (* 2.0 x)) a) a))) (vector-set! (car l) 0 5.0) (vector-set! a 0 1.0) (display (qe-mapped-in-list-written-first (car l))) (display " ") (display (qe-mapped-in-list-written-first (list-ref l 1))) (newline) 0))

;; qe-mapped-in-array
(define qe-mapped-in-array-size 3)
(define (qe-mapped-in-array-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-in-array-first v) (vector-ref v 0))
(define (qe-mapped-in-array-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-in-array-main) (let* ((a (make-vector qe-mapped-in-array-size 2.0)) (m (vector (vector-map (lambda (x) (* 2.0 x)) a) a))) (display (qe-mapped-in-array-first (vector-ref m 0))) (newline) 0))

;; qe-mapped-row-stored
(define qe-mapped-row-stored-size 3)
(define (qe-mapped-row-stored-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-row-stored-first v) (vector-ref v 0))
(define (qe-mapped-row-stored-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-row-stored-main) (let* ((a (make-vector qe-mapped-row-stored-size 2.0)) (m (make-vector 2 a))) (vector-set! m 0 (vector-map (lambda (x) (* 2.0 x)) a)) (display (qe-mapped-row-stored-first (vector-ref m 0))) (newline) 0))

;; qe-mapped-promise
(define qe-mapped-promise-size 3)
(define (qe-mapped-promise-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-promise-first v) (vector-ref v 0))
(define (qe-mapped-promise-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-promise-main) (let* ((a (make-vector qe-mapped-promise-size 2.0)) (p (delay (vector-map (lambda (x) (* 2.0 x)) a)))) (display (qe-mapped-promise-first (force p))) (newline) 0))

;; qe-mapped-promise-written
(define qe-mapped-promise-written-size 3)
(define (qe-mapped-promise-written-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-promise-written-first v) (vector-ref v 0))
(define (qe-mapped-promise-written-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-promise-written-main) (let* ((a (make-vector qe-mapped-promise-written-size 2.0)) (p (delay (vector-map (lambda (x) (* 2.0 x)) a)))) (vector-set! (force p) 0 5.0) (display (qe-mapped-promise-written-first (force p))) (newline) 0))

;; qe-mapped-by-function
(define qe-mapped-by-function-size 3)
(define (qe-mapped-by-function-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-by-function-first v) (vector-ref v 0))
(define (qe-mapped-by-function-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-by-function-main) (let* ((a (make-vector qe-mapped-by-function-size 2.0)) (b (qe-mapped-by-function-inc a))) (display (qe-mapped-by-function-first (qe-mapped-by-function-inc b))) (display " ") (display (qe-mapped-by-function-first! (qe-mapped-by-function-inc b))) (newline) 0))

;; qe-mapped-or-there
(define qe-mapped-or-there-size 3)
(define (qe-mapped-or-there-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-or-there-first v) (vector-ref v 0))
(define (qe-mapped-or-there-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-or-there-main) (let* ((a (make-vector qe-mapped-or-there-size 2.0)) (b (if (> (vector-ref a 0) 1.0) (vector-map (lambda (x) (* 2.0 x)) a) a))) (display (qe-mapped-or-there-first b)) (newline) 0))

;; qe-mapped-assigned
(define qe-mapped-assigned-size 3)
(define (qe-mapped-assigned-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-assigned-first v) (vector-ref v 0))
(define (qe-mapped-assigned-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-assigned-main) (let* ((a (make-vector qe-mapped-assigned-size 2.0)) (b a)) (set! b (vector-map (lambda (x) (* 2.0 x)) a)) (vector-set! b 0 5.0) (display (qe-mapped-assigned-first b)) (display " ") (display (qe-mapped-assigned-first a)) (newline) 0))

;; qe-mapped-choice-argument
(define qe-mapped-choice-argument-size 3)
(define (qe-mapped-choice-argument-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-choice-argument-first v) (vector-ref v 0))
(define (qe-mapped-choice-argument-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-choice-argument-main) (let* ((a (make-vector qe-mapped-choice-argument-size 2.0))) (display (qe-mapped-choice-argument-first (if (> (vector-ref a 0) 1.0) (vector-map (lambda (x) (* 2.0 x)) a) a))) (newline) 0))

;; qe-mapped-each-step
(define qe-mapped-each-step-size 3)
(define (qe-mapped-each-step-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-each-step-first v) (vector-ref v 0))
(define (qe-mapped-each-step-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-each-step-main) (let* ((a (make-vector qe-mapped-each-step-size 2.0))) (display (do ((i 0 (+ i 1)) (v a (vector-map (lambda (x) (+ x 1.0)) v))) ((= i 3) (qe-mapped-each-step-first v)))) (newline) 0))

;; qe-mapped-places
(define qe-mapped-places-size 3)
(define (qe-mapped-places-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-places-first v) (vector-ref v 0))
(define (qe-mapped-places-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-places-main) (let* ((a (make-vector qe-mapped-places-size 2.0))) (display (vector-length (vector-map (lambda (x) (* 2.0 x)) a))) (display " ") (display (vector-ref (vector-map (lambda (x) (* 2.0 x)) a) 1)) (display " ") (display (qe-mapped-places-first (vector-copy (vector-map (lambda (x) (* 2.0 x)) a)))) (newline) 0))

;; qe-mapped-by-closure
(define qe-mapped-by-closure-size 3)
(define (qe-mapped-by-closure-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-by-closure-first v) (vector-ref v 0))
(define (qe-mapped-by-closure-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (qe-mapped-by-closure-main) (let* ((a (make-vector qe-mapped-by-closure-size 2.0)) (f (lambda () (vector-map (lambda (x) (* 2.0 x)) a)))) (display (qe-mapped-by-closure-first (f))) (newline) 0))

;; qe-mapped-from-rows
(define qe-mapped-from-rows-size 3)
(define (qe-mapped-from-rows-inc v) (vector-map (lambda (x) (+ x 1.0)) v))
(define (qe-mapped-from-rows-first v) (vector-ref v 0))
(define (qe-mapped-from-rows-first! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define qe-mapped-from-rows-m (make-vector 2 (make-vector qe-mapped-from-rows-size 1.0)))
(define (qe-mapped-from-rows-main) (let ((r (vector-map (lambda (v) (vector-ref v 0)) qe-mapped-from-rows-m))) (display (qe-mapped-from-rows-first r)) (display " ") (display (qe-mapped-from-rows-first (vector-map (lambda (v) (vector-ref v 0)) qe-mapped-from-rows-m))) (newline) 0))

;; qe-mapped-in-mapped: a map inside a map, and one in the function of a map
(define qe-mapped-in-mapped-size 3)
(define (qe-mapped-in-mapped-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qe-mapped-in-mapped-main)
  (let* ((a (make-vector qe-mapped-in-mapped-size 2.0))
         (b (vector-map (lambda (x) (+ x 1.0)) (vector-map (lambda (x) (* 3.0 x)) a)))
         (c (vector-map (lambda (x) (+ x (qe-mapped-in-mapped-total (vector-map (lambda (y) (* x y)) a) qe-mapped-in-mapped-size))) b)))
    (display (vector-ref b 1)) (display " ") (display (vector-ref c 2)) (newline) 0))

;; qe-mapped-counted: every element is worked out, though one is read
(define qe-mapped-counted-size 3)
(define qe-mapped-counted-count 0)
(define (qe-mapped-counted-main)
  (let* ((a (make-vector qe-mapped-counted-size 2.0)) (x (vector-ref (vector-map (lambda (x) (set! qe-mapped-counted-count (+ qe-mapped-counted-count 1)) (+ x 1.0)) a) 1)))
    (display x) (display " ") (display qe-mapped-counted-count) (newline) 0))

;; qe-mapped-integers-rows: integers, and rows
(define (qe-mapped-integers-rows-sum v) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (qe-mapped-integers-rows-main)
  (let* ((a (vector 1 2 3)) (m (vector (vector 1 2) (vector 3 4))))
    (display (qe-mapped-integers-rows-sum (vector-map (lambda (x) (* x x)) a))) (display " ")
    (display (qe-mapped-integers-rows-sum (vector-map (lambda (r) (vector-ref r 1)) m))) (display " ")
    (display (vector-ref (vector-ref (vector-map (lambda (r) (vector-map (lambda (x) (+ x 1)) r)) m) 1) 0)) (newline) 0))

;; qe-element-of-made: an element of a vector that a function gives, bound to a name
(define qe-element-of-made-size 3)
(define (qe-element-of-made-made n) (make-vector n 4.0))
(define (qe-element-of-made-main) (let ((x (vector-ref (qe-element-of-made-made qe-element-of-made-size) 1)) (y (vector-ref (vector 1.5 2.5) 1)) (z (vector-ref (vector-copy (qe-element-of-made-made qe-element-of-made-size)) 2))) (display (+ x y)) (display " ") (display z) (newline) 0))

;; qe-row-of-made: .. and a row of one
(define qe-row-of-made-size 3)
(define (qe-row-of-made-rows n) (vector (make-vector n 4.0) (make-vector n 5.0)))
(define (qe-row-of-made-main) (let ((r (vector-ref (qe-row-of-made-rows qe-row-of-made-size) 1))) (display (vector-ref r 1)) (let ((s (vector-ref (vector-copy (qe-row-of-made-rows qe-row-of-made-size)) 0))) (vector-set! s 0 1.5) (display " ") (display (vector-ref s 0))) (newline) 0))

(define (main)
  (display "qe-promise-element-top") (newline)
  (qe-promise-element-top-main)
  (display "qe-promise-element") (newline)
  (qe-promise-element-main)
  (display "qe-call-element") (newline)
  (qe-call-element-main)
  (display "qe-promise-argument") (newline)
  (qe-promise-argument-main)
  (display "qe-promise-in-list") (newline)
  (qe-promise-in-list-main)
  (display "qe-promise-written") (newline)
  (qe-promise-written-main)
  (display "qe-promise-writes") (newline)
  (qe-promise-writes-main)
  (display "qe-promise-writes-argument") (newline)
  (qe-promise-writes-argument-main)
  (display "qe-promise-writes-list") (newline)
  (qe-promise-writes-list-main)
  (display "qe-promise-other-name") (newline)
  (qe-promise-other-name-main)
  (display "qe-promise-own-name") (newline)
  (qe-promise-own-name-main)
  (display "qe-promise-numbers") (newline)
  (qe-promise-numbers-main)
  (display "qe-call-writes") (newline)
  (qe-call-writes-main)
  (display "qe-made-by-a-let") (newline)
  (qe-made-by-a-let-main)
  (display "qe-to-a-writer-promise") (newline)
  (qe-to-a-writer-promise-main)
  (display "qe-to-a-writer-mapped") (newline)
  (qe-to-a-writer-mapped-main)
  (display "qe-to-a-writer-missing") (newline)
  (qe-to-a-writer-missing-main)
  (display "qe-to-a-writer-list") (newline)
  (qe-to-a-writer-list-main)
  (display "qe-to-a-writer-row") (newline)
  (qe-to-a-writer-row-main)
  (display "qe-to-a-writer-choice") (newline)
  (qe-to-a-writer-choice-main)
  (display "qe-mapped-argument") (newline)
  (qe-mapped-argument-main)
  (display "qe-mapped-named") (newline)
  (qe-mapped-named-main)
  (display "qe-mapped-copy") (newline)
  (qe-mapped-copy-main)
  (display "qe-mapped-in-main") (newline)
  (qe-mapped-in-main-main)
  (display "qe-mapped-integers") (newline)
  (qe-mapped-integers-main)
  (display "qe-mapped-rows") (newline)
  (qe-mapped-rows-main)
  (display "qe-mapped-length") (newline)
  (qe-mapped-length-main)
  (display "qe-mapped-in-table") (newline)
  (qe-mapped-in-table-main)
  (display "qe-mapped-in-table-written") (newline)
  (qe-mapped-in-table-written-main)
  (display "qe-mapped-in-list") (newline)
  (qe-mapped-in-list-main)
  (display "qe-mapped-in-list-written") (newline)
  (qe-mapped-in-list-written-main)
  (display "qe-mapped-in-array") (newline)
  (qe-mapped-in-array-main)
  (display "qe-mapped-row-stored") (newline)
  (qe-mapped-row-stored-main)
  (display "qe-mapped-promise") (newline)
  (qe-mapped-promise-main)
  (display "qe-mapped-promise-written") (newline)
  (qe-mapped-promise-written-main)
  (display "qe-mapped-by-function") (newline)
  (qe-mapped-by-function-main)
  (display "qe-mapped-or-there") (newline)
  (qe-mapped-or-there-main)
  (display "qe-mapped-assigned") (newline)
  (qe-mapped-assigned-main)
  (display "qe-mapped-choice-argument") (newline)
  (qe-mapped-choice-argument-main)
  (display "qe-mapped-each-step") (newline)
  (qe-mapped-each-step-main)
  (display "qe-mapped-places") (newline)
  (qe-mapped-places-main)
  (display "qe-mapped-by-closure") (newline)
  (qe-mapped-by-closure-main)
  (display "qe-mapped-from-rows") (newline)
  (qe-mapped-from-rows-main)
  (display "qe-mapped-in-mapped") (newline)
  (qe-mapped-in-mapped-main)
  (display "qe-mapped-counted") (newline)
  (qe-mapped-counted-main)
  (display "qe-mapped-integers-rows") (newline)
  (qe-mapped-integers-rows-main)
  (display "qe-element-of-made") (newline)
  (qe-element-of-made-main)
  (display "qe-row-of-made") (newline)
  (qe-row-of-made-main)
  0)
