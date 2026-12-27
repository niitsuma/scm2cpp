;; Small programs, one form each: a vector handed from one holder to the next, written at the one end and read at the other: rows and names, a holder in a holder, promises and closures in arrays, and one row in every place of an array.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qd-row-row
(define (qd-row-row-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (o (vector (vector 3.0) (vector 4.0)))) (vector-set! o 0 (vector-ref m 0)) (vector-set! (vector-ref o 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-row-back
(define (qd-row-row-back-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (o (vector (vector 3.0) (vector 4.0)))) (vector-set! o 0 (vector-ref m 0)) (vector-set! v 0 5.0) (display (vector-ref (vector-ref o 0) 0)) (newline) 0))

;; qd-three-arrays
(define (qd-three-arrays-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (o (vector (vector 3.0) (vector 4.0))) (q (vector (vector 6.0)))) (vector-set! o 0 (vector-ref m 0)) (vector-set! q 0 (vector-ref o 0)) (vector-set! (vector-ref q 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-table
(define (qd-row-table-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (h (make-hash))) (hash-set! h 0 (vector-ref m 0)) (vector-set! (hash-ref h 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-table-back
(define (qd-row-table-back-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (h (make-hash))) (hash-set! h 0 (vector-ref m 0)) (vector-set! v 0 5.0) (display (vector-ref (hash-ref h 0) 0)) (newline) 0))

;; qd-table-row
(define (qd-table-row-main) (let* ((v (vector 1.0)) (h (make-hash)) (m (vector (vector 0.0) (vector 2.0)))) (hash-set! h 0 v) (vector-set! m 0 (hash-ref h 0)) (vector-set! (vector-ref m 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-table-row-back
(define (qd-table-row-back-main) (let* ((v (vector 1.0)) (h (make-hash)) (m (vector (vector 0.0) (vector 2.0)))) (hash-set! h 0 v) (vector-set! m 0 (hash-ref h 0)) (vector-set! v 0 5.0) (display (vector-ref (vector-ref m 0) 0)) (newline) 0))

;; qd-row-list
(define (qd-row-list-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (l (list (vector-ref m 0) (vector-ref m 1)))) (vector-set! (car l) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-variable
(define (qd-row-variable-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (w (vector 3.0))) (set! w (vector-ref m 0)) (vector-set! w 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-variable-back
(define (qd-row-variable-back-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (w (vector 3.0))) (set! w (vector-ref m 0)) (vector-set! v 0 5.0) (display (vector-ref w 0)) (newline) 0))

;; qd-row-promise
(define (qd-row-promise-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (p (delay (vector-ref m 0)))) (vector-set! (force p) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-by-a-function
(define (qd-row-by-a-function-row m i) (vector-ref m i))
(define (qd-row-by-a-function-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0)))) (vector-set! (qd-row-by-a-function-row m 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-row-by-a-function-named
(define (qd-row-by-a-function-named-row m i) (vector-ref m i))
(define (qd-row-by-a-function-named-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0)))) (let ((d (qd-row-by-a-function-named-row m 0))) (vector-set! d 0 5.0) (display (vector-ref v 0)) (newline) 0)))

;; qd-row-by-a-choice
(define (qd-row-by-a-choice-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0))) (k 0)) (let ((d (if (= k 0) (vector-ref m 0) (vector-ref m 1)))) (vector-set! d 0 5.0) (display (vector-ref v 0)) (newline) 0)))

;; qd-by-functions
(define (qd-by-functions-into! m v) (vector-set! m 0 v) 0)
(define (qd-by-functions-move! o m) (vector-set! o 0 (vector-ref m 0)) 0)
(define (qd-by-functions-put! o x) (vector-set! (vector-ref o 0) 0 x) 0)
(define (qd-by-functions-main) (let* ((v (vector 1.0)) (m (vector (vector 0.0) (vector 2.0))) (o (vector (vector 3.0) (vector 4.0)))) (qd-by-functions-into! m v) (qd-by-functions-move! o m) (qd-by-functions-put! o 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-top-level
(define qd-top-level-v (vector 1.0))
(define qd-top-level-m (vector qd-top-level-v (vector 2.0)))
(define qd-top-level-o (vector (vector 3.0) (vector 4.0)))
(define (qd-top-level-move!) (vector-set! qd-top-level-o 0 (vector-ref qd-top-level-m 0)) 0)
(define (qd-top-level-put! x) (vector-set! (vector-ref qd-top-level-o 0) 0 x) 0)
(define (qd-top-level-main) (qd-top-level-move!) (qd-top-level-put! 5.0) (display (vector-ref qd-top-level-v 0)) (newline) 0)

;; qd-copied-array
(define (qd-copied-array-main) (let* ((m (vector (vector 1.0) (vector 2.0))) (c (vector-copy m)) (o (vector (vector 3.0) (vector 4.0)))) (vector-set! o 0 (vector-ref c 0)) (vector-set! (vector-ref o 0) 0 5.0) (display (vector-ref (vector-ref m 0) 0)) (newline) 0))

;; qd-by-a-loop
(define (qd-by-a-loop-main) (let* ((v (vector 1.0)) (m (vector v (vector 2.0)))) (let ((d (let loop ((i 0)) (if (= i 0) (vector-ref m i) (loop (- i 1)))))) (vector-set! d 0 5.0) (display (vector-ref v 0)) (newline) 0)))

;; qd-variables
(define (qd-variables-main) (let* ((v (vector 1.0)) (a (vector 2.0)) (b (vector 3.0))) (set! a v) (set! b a) (vector-set! b 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-variable-row
(define (qd-variable-row-main) (let* ((v (vector 1.0)) (a (vector 2.0)) (m (vector (vector 3.0)))) (set! a v) (vector-set! m 0 a) (vector-set! (vector-ref m 0) 0 5.0) (display (vector-ref v 0)) (newline) 0))

;; qd-every-place: one row in all four places of an array of the top level, written by its name
(define qd-every-place-size 2)
(define qd-every-place-top-m (make-vector 4 (make-vector qd-every-place-size 0.25)))
(define (qd-every-place-put! v k x) (vector-set! v k x) x)
(define (qd-every-place-f0) (let ((v4 (vector-ref qd-every-place-top-m 2))) (qd-every-place-put! v4 1 9.0)))
(define (qd-every-place-main) (display (qd-every-place-f0)) (newline) (display (vector-ref (vector-ref qd-every-place-top-m 0) 1)) (newline) 0)

;; qd-every-place-list
(define qd-every-place-list-size 2)
(define qd-every-place-list-top-m (make-vector 4 (make-vector qd-every-place-list-size 0.25)))
(define (qd-every-place-list-put! v k x) (vector-set! v k x) x)
(define (qd-every-place-list-f0) (let ((v4 (vector-ref qd-every-place-list-top-m 2))) (let ((l5 (list (make-vector qd-every-place-list-size 1.0) (vector-ref qd-every-place-list-top-m 0)))) (qd-every-place-list-put! v4 1 9.0))))
(define (qd-every-place-list-main) (display (qd-every-place-list-f0)) (newline) (display (vector-ref (vector-ref qd-every-place-list-top-m 0) 1)) (newline) 0)

;; qd-every-place-moved
(define qd-every-place-moved-size 2)
(define qd-every-place-moved-top-m (make-vector 4 (make-vector qd-every-place-moved-size 0.25)))
(define (qd-every-place-moved-put! v k x) (vector-set! v k x) x)
(define (qd-every-place-moved-f0) (let ((v4 (vector-ref qd-every-place-moved-top-m 2))) (qd-every-place-moved-put! v4 1 9.0)))
(define (qd-every-place-moved-f1 m) (vector-set! qd-every-place-moved-top-m 1 (vector-ref m 3)) 1.0)
(define (qd-every-place-moved-main) (let ((m (make-vector 4 (make-vector qd-every-place-moved-size 0.5)))) (display (qd-every-place-moved-f0)) (newline) (display (vector-ref (vector-ref qd-every-place-moved-top-m 0) 1)) (display " ") (display (qd-every-place-moved-f1 m)) (display " ") (display (vector-ref (vector-ref qd-every-place-moved-top-m 1) 1)) (newline) 0))

;; qd-every-place-shown
(define qd-every-place-shown-size 2)
(define qd-every-place-shown-top-m (make-vector 4 (make-vector qd-every-place-shown-size 0.25)))
(define (qd-every-place-shown-digest v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ (* 0.5 s) (vector-ref v i)))) s))
(define (qd-every-place-shown-show-top n) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (qd-every-place-shown-digest (vector-ref qd-every-place-shown-top-m k) n))) (newline))
(define (qd-every-place-shown-put! v k x) (vector-set! v k x) x)
(define (qd-every-place-shown-f0) (let ((v4 (vector-ref qd-every-place-shown-top-m 2))) (qd-every-place-shown-put! v4 1 9.0)))
(define (qd-every-place-shown-main) (display (qd-every-place-shown-f0)) (newline) (qd-every-place-shown-show-top qd-every-place-shown-size) 0)

;; qd-place-given-another
(define qd-place-given-another-size 2)
(define qd-place-given-another-top-m (make-vector 4 (make-vector qd-place-given-another-size 0.25)))
(define (qd-place-given-another-put! v k x) (vector-set! v k x) x)
(define (qd-place-given-another-f0) (let ((v4 (vector-ref qd-place-given-another-top-m 2))) (qd-place-given-another-put! v4 1 9.0)))
(define (qd-place-given-another-f1 m k) (vector-set! qd-place-given-another-top-m k (let ((v15 (vector-ref m 3))) v15)))
(define (qd-place-given-another-main) (let ((m (make-vector 4 (make-vector qd-place-given-another-size 0.5)))) (display (qd-place-given-another-f0)) (newline) (display (vector-ref (vector-ref qd-place-given-another-top-m 0) 1)) (qd-place-given-another-f1 m 1) (newline) 0))

;; qd-place-given-a-row
(define qd-place-given-a-row-size 2)
(define qd-place-given-a-row-top-m (make-vector 4 (make-vector qd-place-given-a-row-size 0.25)))
(define (qd-place-given-a-row-put! v k x) (vector-set! v k x) x)
(define (qd-place-given-a-row-f0) (let ((v4 (vector-ref qd-place-given-a-row-top-m 2))) (qd-place-given-a-row-put! v4 1 9.0)))
(define (qd-place-given-a-row-f1 m k) (vector-set! qd-place-given-a-row-top-m k (vector-ref m 3)))
(define (qd-place-given-a-row-main) (let ((m (make-vector 4 (make-vector qd-place-given-a-row-size 0.5)))) (display (qd-place-given-a-row-f0)) (newline) (display (vector-ref (vector-ref qd-place-given-a-row-top-m 0) 1)) (qd-place-given-a-row-f1 m 1) (newline) 0))

;; qd-every-place-local
(define (qd-every-place-local-main) (let ((m (make-vector 4 (make-vector 2 0.5))) (t (make-vector 4 (make-vector 2 0.25))))
  (let ((v (vector-ref t 2))) (vector-set! v 1 9.0))
  (display (vector-ref (vector-ref t 0) 1)) (newline)
  (vector-set! t 1 (vector-ref m 3))
  (display (vector-ref (vector-ref t 1) 1)) (newline)
  0))

;; qd-written-before-the-loop
(define (qd-written-before-the-loop-main) (let ((m (make-vector 4 (make-vector 2 0.5))) (t (make-vector 4 (make-vector 2 0.25))) (k 1))
  (let ((v (vector-ref t 2))) (vector-set! v 1 9.0))
  (display (vector-ref (vector-ref t 0) 1)) (newline)
  (do ((k 0 (+ k 1))) ((= k 2)) (vector-set! t k (vector-ref m 3)))
  (display (vector-ref (vector-ref t 1) 1)) (newline)
  0))

;; qd-every-place-in-an-array
;; (make-vector n row) evaluates row once: every slot of g is that one
;; vector in Scheme.  Where the array stays in its function, goes to
;; functions that read and write it, capture it in a closure, hand it on
;; or hand it back, or is made by a function and handed back, the
;; translator declares the rows as shared handles and the outputs agree
;; (probe/patterns-shared.scm).  Here the function g is handed to puts
;; the whole array into a slot of an array of arrays, where it is a
;; copy with rows of its own: Racket prints 5.0 and 2.0, C++ 0 and 0,
;; so the translator must warn ("the rows of g come from (make-vector
;; n ..)").  Not an oracle case: the outputs differ by design.
(define (qd-every-place-in-an-array-keep! box g) (vector-set! box 0 g))
(define (qd-every-place-in-an-array-main)
  (let* ((g (make-vector 3 (make-vector 2 0.0)))
         (box (make-vector 2 (make-vector 3 (make-vector 2 1.0)))))
    (vector-set! (vector-ref g 0) 0 5.0)
    (qd-every-place-in-an-array-keep! box g)
    (vector-set! (vector-ref g 1) 1 2.0)
    (display (vector-ref (vector-ref (vector-ref box 0) 2) 0)) (newline)
    (display (vector-ref (vector-ref (vector-ref box 0) 2) 1)) (newline)
    0))

;; qd-lambda-picks
;; a lambda with a name picks a row, which is written at once
(define (qd-lambda-picks-f v) (let ((pick (lambda (c a b) (if c a b)))) (let ((m (vector v (vector 1.0)))) (vector-set! (pick (> (vector-ref v 0) 0.0) (vector-ref m 0) (vector-ref m 1)) 0 5.0) (vector-ref v 0))))
(define (qd-lambda-picks-main) (display (qd-lambda-picks-f (vector 1.0))) (newline) 0)

;; qd-function-picks
;; the same by a function
(define (qd-function-picks-pick c a b) (if c a b))
(define (qd-function-picks-f v) (let ((m (vector v (vector 1.0)))) (vector-set! (qd-function-picks-pick (> (vector-ref v 0) 0.0) (vector-ref m 0) (vector-ref m 1)) 0 5.0) (vector-ref v 0)))
(define (qd-function-picks-main) (display (qd-function-picks-f (vector 1.0))) (newline) 0)

;; qd-lambda-defined
;; the same, the lambda bound by define; and by a let around, named
(define (qd-lambda-defined-f v) (define pick (lambda (c a b) (if c a b))) (let ((m (vector v (vector 1.0)))) (vector-set! (pick (> (vector-ref v 0) 0.0) (vector-ref m 0) (vector-ref m 1)) 0 5.0) (vector-ref v 0)))
(define (qd-lambda-defined-g v) (let ((pick (lambda (c a b) (if c a b)))) (let ((m (vector v (vector 1.0)))) (let ((d (pick (> (vector-ref v 0) 0.0) (vector-ref m 0) (vector-ref m 1)))) (vector-set! d 0 5.0) (vector-ref v 0)))))
(define (qd-lambda-defined-main) (display (qd-lambda-defined-f (vector 1.0))) (newline) (display (qd-lambda-defined-g (vector 1.0))) (newline) 0)

;; qd-lambda-beside
;; nothing but the names of the vectors: a lambda's value written
(define (qd-lambda-beside-f v w) (let ((pick (lambda (c a b) (if c a b)))) (vector-set! (pick (> (vector-ref v 0) 0.0) v w) 0 5.0) (vector-ref v 0)))
(define (qd-lambda-beside-g v w) (let ((pick (lambda (c a b) (if c a b)))) (vector-set! (pick (> (vector-ref v 0) 0.0) v w) 0 5.0) 0))
(define (qd-lambda-beside-main) (let ((a (vector 1.0)) (b (vector 2.0))) (display (qd-lambda-beside-f a b)) (newline) (display (vector-ref a 0)) (newline) (display (qd-lambda-beside-g b a)) (newline) (display (vector-ref b 0)) (newline)) 0)

;; qd-row-and-list
(define (qd-row-and-list-f k y) (let ((n (vector-ref k 3))) (let ((l (list n (make-vector y 1.0)))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (car l) 5))))
(define (qd-row-and-list-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-list-f m n)) (newline) 0))

;; qd-row-and-table
(define (qd-row-and-table-f k y) (let ((n (vector-ref k 3)) (h (make-hash))) (hash-set! h 1 n) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (hash-ref h 1) 5)))
(define (qd-row-and-table-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-table-f m n)) (newline) 0))

;; qd-row-and-promise
(define (qd-row-and-promise-f k y) (let ((n (vector-ref k 3))) (let ((p (delay n))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (force p) 5))))
(define (qd-row-and-promise-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-promise-f m n)) (newline) 0))

;; qd-row-and-list-function
(define (qd-row-and-list-function-g l i) (vector-ref (car l) i))
(define (qd-row-and-list-function-f k y) (let ((n (vector-ref k 3))) (let ((l (list n (make-vector y 1.0)))) (vector-set! (vector-ref k 3) 5 9.0) (qd-row-and-list-function-g l 5))))
(define (qd-row-and-list-function-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-list-function-f m n)) (newline) 0))

;; qd-row-and-list-back
(define (qd-row-and-list-back-f k y) (let ((n (vector-ref k 3))) (let ((l (list n (make-vector y 1.0)))) (vector-set! (car l) 5 9.0) (vector-ref (vector-ref k 3) 5))))
(define (qd-row-and-list-back-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-list-back-f m n)) (newline) 0))

;; qd-row-and-table-back
(define (qd-row-and-table-back-f k y) (let ((n (vector-ref k 3)) (h (make-hash))) (hash-set! h 1 n) (vector-set! (hash-ref h 1) 5 9.0) (vector-ref (vector-ref k 3) 5)))
(define (qd-row-and-table-back-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-and-table-back-f m n)) (newline) 0))

;; qd-row-two-deep
(define (qd-row-two-deep-f k y) (let ((n (vector-ref k 3))) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (vector-ref (vector-ref z 0) 0) 5)))))
(define (qd-row-two-deep-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-two-deep-f m n)) (newline) 0))

;; qd-row-two-names
(define (qd-row-two-names-f k y) (let ((n (vector-ref k 3))) (let ((r (vector n (make-vector y 1.0)))) (let ((q (vector-ref k 3))) (vector-set! (vector-ref r 0) 5 9.0) (vector-ref q 5)))))
(define (qd-row-two-names-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-two-names-f m n)) (newline) 0))

;; qd-row-two-names-written
(define (qd-row-two-names-written-f k y) (let ((n (vector-ref k 3))) (let ((r (vector n (make-vector y 1.0)))) (let ((q (vector-ref k 3))) (vector-set! q 5 9.0) (vector-ref (vector-ref r 0) 5)))))
(define (qd-row-two-names-written-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-two-names-written-f m n)) (newline) 0))

;; qd-row-two-deep-no-name
(define (qd-row-two-deep-no-name-f k y) (let ((r (vector (vector-ref k 3) (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (vector-ref (vector-ref z 0) 0) 5))))
(define (qd-row-two-deep-no-name-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-two-deep-no-name-f m n)) (newline) 0))

;; qd-row-in-an-array-in-a-list
(define (qd-row-in-an-array-in-a-list-f k y) (let ((n (vector-ref k 3))) (let ((r (vector n (make-vector y 1.0)))) (let ((z (list r r))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (vector-ref (car z) 0) 5)))))
(define (qd-row-in-an-array-in-a-list-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-in-an-array-in-a-list-f m n)) (newline) 0))

;; qd-row-two-deep-written
(define (qd-row-two-deep-written-f k y) (let ((n (vector-ref k 3))) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! n 5 9.0) (vector-ref (vector-ref (vector-ref z 0) 0) 5)))))
(define (qd-row-two-deep-written-main) (let* ((n 40) (m (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (* 1.0 i)))) (display (qd-row-two-deep-written-f m n)) (newline) 0))

;; qd-two-deep
(define (qd-two-deep-f n y) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! n 5 9.0) (vector-ref (vector-ref (vector-ref z 0) 0) 5))))
(define (qd-two-deep-main) (let* ((n 40)) (display (qd-two-deep-f (make-vector n 3.0) n)) (newline) 0))

;; qd-two-deep-back
(define (qd-two-deep-back-f n y) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref (vector-ref z 0) 0) 5 9.0) (vector-ref n 5))))
(define (qd-two-deep-back-main) (let* ((n 40)) (display (qd-two-deep-back-f (make-vector n 3.0) n)) (newline) 0))

;; qd-two-deep-side-by-side
(define (qd-two-deep-side-by-side-f n y) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref (vector-ref z 0) 0) 5 9.0) (vector-ref (vector-ref (vector-ref z 1) 0) 5))))
(define (qd-two-deep-side-by-side-main) (let* ((n 40)) (display (qd-two-deep-side-by-side-f (make-vector n 3.0) n)) (newline) 0))

;; qd-two-deep-replaced
(define (qd-two-deep-replaced-f n y) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref z 0) 0 (make-vector y 7.0)) (vector-ref (vector-ref (vector-ref z 1) 0) 5))))
(define (qd-two-deep-replaced-main) (let* ((n 40)) (display (qd-two-deep-replaced-f (make-vector n 3.0) n)) (newline) 0))

;; qd-two-deep-both
(define (qd-two-deep-both-f n y) (let ((r (vector n (make-vector y 1.0)))) (let ((z (vector r r))) (vector-set! (vector-ref z 0) 0 (make-vector y 7.0)) (vector-set! n 5 9.0) (+ (vector-ref n 5) (vector-ref (vector-ref (vector-ref z 1) 0) 5)))))
(define (qd-two-deep-both-main) (let* ((n 40)) (display (qd-two-deep-both-f (make-vector n 3.0) n)) (newline) 0))

;; qd-array-array
(define (qd-array-array-f0 n y) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! n 5 9.0) (vector-ref (vector-ref (vector-ref c2 0) 0) 5))))
(define (qd-array-array-f1 n y) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! (vector-ref (vector-ref c2 0) 0) 5 9.0) (vector-ref n 5))))
(define (qd-array-array-f2 n y) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! (vector-ref c1 0) 5 9.0) (vector-ref (vector-ref (vector-ref c2 0) 0) 5))))
(define (qd-array-array-f3 n y) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! (vector-ref (vector-ref c2 0) 0) 5 9.0) (vector-ref (vector-ref c1 0) 5))))
(define (qd-array-array-main) (let* ((y 40) )  (display (qd-array-array-f0 (make-vector y 3.0) y)) (newline)  (display (qd-array-array-f1 (make-vector y 3.0) y)) (newline)  (display (qd-array-array-f2 (make-vector y 3.0) y)) (newline)  (display (qd-array-array-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-array-table-of-a-row
(define (qd-array-table-of-a-row-f0 k y) (let ((n (vector-ref k 3))) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (vector-set! n 5 9.0) (vector-ref (vector-ref (hash-ref c2 1) 0) 5)))))
(define (qd-array-table-of-a-row-f1 k y) (let ((n (vector-ref k 3))) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (vector-set! (vector-ref (hash-ref c2 1) 0) 5 9.0) (vector-ref n 5)))))
(define (qd-array-table-of-a-row-f2 k y) (let ((n (vector-ref k 3))) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (vector-set! (vector-ref c1 0) 5 9.0) (vector-ref (vector-ref (hash-ref c2 1) 0) 5)))))
(define (qd-array-table-of-a-row-f3 k y) (let ((n (vector-ref k 3))) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (vector-set! (vector-ref (hash-ref c2 1) 0) 5 9.0) (vector-ref (vector-ref c1 0) 5)))))
(define (qd-array-table-of-a-row-main) (let* ((y 40) (m (make-vector 4 (make-vector y 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-array-table-of-a-row-f0 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-array-table-of-a-row-f1 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-array-table-of-a-row-f2 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-array-table-of-a-row-f3 m y)) (newline) 0))

;; qd-table-promise-top-level
(define qd-table-promise-top-level-g (make-vector 40 3.0))
(define (qd-table-promise-top-level-f0  y) (let ((n qd-table-promise-top-level-g)) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (vector-set! n 5 9.0) (vector-ref (hash-ref (force c2) 1) 5)))))
(define (qd-table-promise-top-level-f1  y) (let ((n qd-table-promise-top-level-g)) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (vector-set! (hash-ref (force c2) 1) 5 9.0) (vector-ref n 5)))))
(define (qd-table-promise-top-level-f2  y) (let ((n qd-table-promise-top-level-g)) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (vector-set! (hash-ref c1 1) 5 9.0) (vector-ref (hash-ref (force c2) 1) 5)))))
(define (qd-table-promise-top-level-f3  y) (let ((n qd-table-promise-top-level-g)) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (vector-set! (hash-ref (force c2) 1) 5 9.0) (vector-ref (hash-ref c1 1) 5)))))
(define (qd-table-promise-top-level-main) (let* ((y 40) ) (vector-fill! qd-table-promise-top-level-g 3.0) (display (qd-table-promise-top-level-f0  y)) (newline) (vector-fill! qd-table-promise-top-level-g 3.0) (display (qd-table-promise-top-level-f1  y)) (newline) (vector-fill! qd-table-promise-top-level-g 3.0) (display (qd-table-promise-top-level-f2  y)) (newline) (vector-fill! qd-table-promise-top-level-g 3.0) (display (qd-table-promise-top-level-f3  y)) (newline) 0))

;; qd-promise-closure-of-an-entry
(define (qd-promise-closure-of-an-entry-f0 h y) (let ((n (hash-ref h 1))) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (vector-set! n 5 9.0) (vector-ref (force (c2)) 5)))))
(define (qd-promise-closure-of-an-entry-f1 h y) (let ((n (hash-ref h 1))) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (vector-set! (force (c2)) 5 9.0) (vector-ref n 5)))))
(define (qd-promise-closure-of-an-entry-f2 h y) (let ((n (hash-ref h 1))) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (vector-set! (force c1) 5 9.0) (vector-ref (force (c2)) 5)))))
(define (qd-promise-closure-of-an-entry-f3 h y) (let ((n (hash-ref h 1))) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (vector-set! (force (c2)) 5 9.0) (vector-ref (force c1) 5)))))
(define (qd-promise-closure-of-an-entry-main) (let* ((y 40) (t (make-hash))) (hash-set! t 1 (make-vector y 3.0)) (display (qd-promise-closure-of-an-entry-f0 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-promise-closure-of-an-entry-f1 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-promise-closure-of-an-entry-f2 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-promise-closure-of-an-entry-f3 t y)) (newline) 0))

;; qd-every-place-list-of-a-row
(define (qd-every-place-list-of-a-row-f0 k y) (let ((c1 (make-vector 2 (vector-ref k 3)))) (let ((c2 (list c1))) (vector-set! (vector-ref k 3) 5 9.0) (vector-ref (vector-ref (car c2) 1) 5))))
(define (qd-every-place-list-of-a-row-f1 k y) (let ((c1 (make-vector 2 (vector-ref k 3)))) (let ((c2 (list c1))) (vector-set! (vector-ref (car c2) 1) 5 9.0) (vector-ref (vector-ref k 3) 5))))
(define (qd-every-place-list-of-a-row-f2 k y) (let ((c1 (make-vector 2 (vector-ref k 3)))) (let ((c2 (list c1))) (vector-set! (vector-ref c1 1) 5 9.0) (vector-ref (vector-ref (car c2) 1) 5))))
(define (qd-every-place-list-of-a-row-f3 k y) (let ((c1 (make-vector 2 (vector-ref k 3)))) (let ((c2 (list c1))) (vector-set! (vector-ref (car c2) 1) 5 9.0) (vector-ref (vector-ref c1 1) 5))))
(define (qd-every-place-list-of-a-row-main) (let* ((y 40) (m (make-vector 4 (make-vector y 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-every-place-list-of-a-row-f0 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-every-place-list-of-a-row-f1 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-every-place-list-of-a-row-f2 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-every-place-list-of-a-row-f3 m y)) (newline) 0))

;; qd-array-name
(define (qd-array-name-f0 n y) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 c1)) (vector-set! n 5 9.0) (vector-ref (vector-ref c2 0) 5))))
(define (qd-array-name-f1 n y) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 c1)) (vector-set! (vector-ref c2 0) 5 9.0) (vector-ref n 5))))
(define (qd-array-name-f2 n y) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 c1)) (vector-set! (vector-ref c1 0) 5 9.0) (vector-ref (vector-ref c2 0) 5))))
(define (qd-array-name-f3 n y) (let ((c1 (vector n))) (vector-set! c1 0 n) (let ((c2 c1)) (vector-set! (vector-ref c2 0) 5 9.0) (vector-ref (vector-ref c1 0) 5))))
(define (qd-array-name-main) (let* ((y 40) )  (display (qd-array-name-f0 (make-vector y 3.0) y)) (newline)  (display (qd-array-name-f1 (make-vector y 3.0) y)) (newline)  (display (qd-array-name-f2 (make-vector y 3.0) y)) (newline)  (display (qd-array-name-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-closure-array-of-a-row
(define (qd-closure-array-of-a-row-f0 k y) (let ((n (vector-ref k 3))) (let ((c1 (lambda () n))) (let ((c2 (vector c1))) (vector-set! n 5 9.0) (vector-ref ((vector-ref c2 0)) 5)))))
(define (qd-closure-array-of-a-row-f1 k y) (let ((n (vector-ref k 3))) (let ((c1 (lambda () n))) (let ((c2 (vector c1))) (vector-set! ((vector-ref c2 0)) 5 9.0) (vector-ref n 5)))))
(define (qd-closure-array-of-a-row-f2 k y) (let ((n (vector-ref k 3))) (let ((c1 (lambda () n))) (let ((c2 (vector c1))) (vector-set! (c1) 5 9.0) (vector-ref ((vector-ref c2 0)) 5)))))
(define (qd-closure-array-of-a-row-f3 k y) (let ((n (vector-ref k 3))) (let ((c1 (lambda () n))) (let ((c2 (vector c1))) (vector-set! ((vector-ref c2 0)) 5 9.0) (vector-ref (c1) 5)))))
(define (qd-closure-array-of-a-row-main) (let* ((y 40) (m (make-vector 4 (make-vector y 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-closure-array-of-a-row-f0 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-closure-array-of-a-row-f1 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-closure-array-of-a-row-f2 m y)) (newline) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector y (* 1.0 i)))) (display (qd-closure-array-of-a-row-f3 m y)) (newline) 0))

;; qd-list-every-place-top-level
(define qd-list-every-place-top-level-g (make-vector 40 3.0))
(define (qd-list-every-place-top-level-f0  y) (let ((n qd-list-every-place-top-level-g)) (let ((c1 (list n))) (let ((c2 (make-vector 2 c1))) (vector-set! n 5 9.0) (vector-ref (car (vector-ref c2 1)) 5)))))
(define (qd-list-every-place-top-level-f1  y) (let ((n qd-list-every-place-top-level-g)) (let ((c1 (list n))) (let ((c2 (make-vector 2 c1))) (vector-set! (car (vector-ref c2 1)) 5 9.0) (vector-ref n 5)))))
(define (qd-list-every-place-top-level-f2  y) (let ((n qd-list-every-place-top-level-g)) (let ((c1 (list n))) (let ((c2 (make-vector 2 c1))) (vector-set! (car c1) 5 9.0) (vector-ref (car (vector-ref c2 1)) 5)))))
(define (qd-list-every-place-top-level-f3  y) (let ((n qd-list-every-place-top-level-g)) (let ((c1 (list n))) (let ((c2 (make-vector 2 c1))) (vector-set! (car (vector-ref c2 1)) 5 9.0) (vector-ref (car c1) 5)))))
(define (qd-list-every-place-top-level-main) (let* ((y 40) ) (vector-fill! qd-list-every-place-top-level-g 3.0) (display (qd-list-every-place-top-level-f0  y)) (newline) (vector-fill! qd-list-every-place-top-level-g 3.0) (display (qd-list-every-place-top-level-f1  y)) (newline) (vector-fill! qd-list-every-place-top-level-g 3.0) (display (qd-list-every-place-top-level-f2  y)) (newline) (vector-fill! qd-list-every-place-top-level-g 3.0) (display (qd-list-every-place-top-level-f3  y)) (newline) 0))

;; qd-array-array-of-an-entry
(define (qd-array-array-of-an-entry-f0 h y) (let ((n (hash-ref h 1))) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! c2 0 c1) (vector-set! n 5 9.0) (vector-ref (vector-ref (vector-ref c2 0) 0) 5)))))
(define (qd-array-array-of-an-entry-f1 h y) (let ((n (hash-ref h 1))) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! c2 0 c1) (vector-set! (vector-ref (vector-ref c2 0) 0) 5 9.0) (vector-ref n 5)))))
(define (qd-array-array-of-an-entry-f2 h y) (let ((n (hash-ref h 1))) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! c2 0 c1) (vector-set! (vector-ref c1 0) 5 9.0) (vector-ref (vector-ref (vector-ref c2 0) 0) 5)))))
(define (qd-array-array-of-an-entry-f3 h y) (let ((n (hash-ref h 1))) (let ((c1 (vector n))) (let ((c2 (vector c1))) (vector-set! c2 0 c1) (vector-set! (vector-ref (vector-ref c2 0) 0) 5 9.0) (vector-ref (vector-ref c1 0) 5)))))
(define (qd-array-array-of-an-entry-main) (let* ((y 40) (t (make-hash))) (hash-set! t 1 (make-vector y 3.0)) (display (qd-array-array-of-an-entry-f0 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-array-array-of-an-entry-f1 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-array-array-of-an-entry-f2 t y)) (newline) (hash-set! t 1 (make-vector y 3.0)) (display (qd-array-array-of-an-entry-f3 t y)) (newline) 0))

;; qd-three-deep-array
(define (qd-three-deep-array-f0 n y) (let ((c1 (vector n))) (let ((c2 (list c1))) (let ((c3 (make-hash))) (hash-set! c3 1 c2) (vector-set! n 5 9.0) (vector-ref (vector-ref (car (hash-ref c3 1)) 0) 5)))))
(define (qd-three-deep-array-f1 n y) (let ((c1 (vector n))) (let ((c2 (list c1))) (let ((c3 (make-hash))) (hash-set! c3 1 c2) (vector-set! (vector-ref (car (hash-ref c3 1)) 0) 5 9.0) (vector-ref n 5)))))
(define (qd-three-deep-array-f2 n y) (let ((c1 (vector n))) (let ((c2 (list c1))) (let ((c3 (make-hash))) (hash-set! c3 1 c2) (vector-set! (vector-ref (car c2) 0) 5 9.0) (vector-ref (vector-ref (car (hash-ref c3 1)) 0) 5)))))
(define (qd-three-deep-array-f3 n y) (let ((c1 (vector n))) (let ((c2 (list c1))) (let ((c3 (make-hash))) (hash-set! c3 1 c2) (vector-set! (vector-ref (car (hash-ref c3 1)) 0) 5 9.0) (vector-ref (vector-ref (car c2) 0) 5)))))
(define (qd-three-deep-array-main) (let* ((y 40)) (display (qd-three-deep-array-f0 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-array-f1 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-array-f2 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-array-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-three-deep-table
(define (qd-three-deep-table-f0 n y) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (let ((c3 (list c2))) (vector-set! n 5 9.0) (vector-ref (hash-ref (force (car c3)) 1) 5)))))
(define (qd-three-deep-table-f1 n y) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (let ((c3 (list c2))) (vector-set! (hash-ref (force (car c3)) 1) 5 9.0) (vector-ref n 5)))))
(define (qd-three-deep-table-f2 n y) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (let ((c3 (list c2))) (vector-set! (hash-ref (force c2) 1) 5 9.0) (vector-ref (hash-ref (force (car c3)) 1) 5)))))
(define (qd-three-deep-table-f3 n y) (let ((c1 (make-hash))) (hash-set! c1 1 n) (let ((c2 (delay c1))) (let ((c3 (list c2))) (vector-set! (hash-ref (force (car c3)) 1) 5 9.0) (vector-ref (hash-ref (force c2) 1) 5)))))
(define (qd-three-deep-table-main) (let* ((y 40)) (display (qd-three-deep-table-f0 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-table-f1 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-table-f2 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-table-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-three-deep-promise
(define (qd-three-deep-promise-f0 n y) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! n 5 9.0) (vector-ref (force ((vector-ref c3 0))) 5)))))
(define (qd-three-deep-promise-f1 n y) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (force ((vector-ref c3 0))) 5 9.0) (vector-ref n 5)))))
(define (qd-three-deep-promise-f2 n y) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (force (c2)) 5 9.0) (vector-ref (force ((vector-ref c3 0))) 5)))))
(define (qd-three-deep-promise-f3 n y) (let ((c1 (delay n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (force ((vector-ref c3 0))) 5 9.0) (vector-ref (force (c2)) 5)))))
(define (qd-three-deep-promise-main) (let* ((y 40)) (display (qd-three-deep-promise-f0 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-promise-f1 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-promise-f2 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-promise-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-three-deep-closure
(define (qd-three-deep-closure-f0 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! n 5 9.0) (vector-ref (((vector-ref c3 0))) 5)))))
(define (qd-three-deep-closure-f1 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (((vector-ref c3 0))) 5 9.0) (vector-ref n 5)))))
(define (qd-three-deep-closure-f2 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! ((c2)) 5 9.0) (vector-ref (((vector-ref c3 0))) 5)))))
(define (qd-three-deep-closure-f3 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (((vector-ref c3 0))) 5 9.0) (vector-ref ((c2)) 5)))))
(define (qd-three-deep-closure-main) (let* ((y 40)) (display (qd-three-deep-closure-f0 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-closure-f1 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-closure-f2 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-closure-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-three-deep-list
(define (qd-three-deep-list-f0 n y) (let ((c1 (list n))) (let ((c2 (list c1))) (let ((c3 (list c2))) (vector-set! n 5 9.0) (vector-ref (car (car (car c3))) 5)))))
(define (qd-three-deep-list-f1 n y) (let ((c1 (list n))) (let ((c2 (list c1))) (let ((c3 (list c2))) (vector-set! (car (car (car c3))) 5 9.0) (vector-ref n 5)))))
(define (qd-three-deep-list-f2 n y) (let ((c1 (list n))) (let ((c2 (list c1))) (let ((c3 (list c2))) (vector-set! (car (car c2)) 5 9.0) (vector-ref (car (car (car c3))) 5)))))
(define (qd-three-deep-list-f3 n y) (let ((c1 (list n))) (let ((c2 (list c1))) (let ((c3 (list c2))) (vector-set! (car (car (car c3))) 5 9.0) (vector-ref (car (car c2)) 5)))))
(define (qd-three-deep-list-main) (let* ((y 40)) (display (qd-three-deep-list-f0 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-list-f1 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-list-f2 (make-vector y 3.0) y)) (newline) (display (qd-three-deep-list-f3 (make-vector y 3.0) y)) (newline) 0))

;; qd-functions-array-table
(define (qd-functions-array-table-w! c) (vector-set! (vector-ref (hash-ref c 1) 0) 5 9.0) 0)
(define (qd-functions-array-table-r c) (vector-ref (vector-ref (hash-ref c 1) 0) 5))
(define (qd-functions-array-table-f0 n) (let ((c1 (vector n))) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (qd-functions-array-table-w! c2) (vector-ref n 5))))
(define (qd-functions-array-table-f1 n) (let ((c1 (vector n))) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (vector-set! n 5 8.0) (qd-functions-array-table-r c2))))
(define (qd-functions-array-table-f2 n) (let ((c1 (vector n))) (let ((c2 (make-hash))) (hash-set! c2 1 c1) (qd-functions-array-table-w! c2) (qd-functions-array-table-r c2))))
(define (qd-functions-array-table-f3 n) (let ((c1 (vector n))) (let ((c2 (make-hash))) (hash-set! c2 1 c1) 0)) (vector-ref n 5))
(define (qd-functions-array-table-main) (let* ((y 40) (v (make-vector y 1.0)) (u (make-vector y 2.0))) (display (qd-functions-array-table-f0 v)) (newline) (display (vector-ref v 5)) (newline) (display (qd-functions-array-table-f1 u)) (newline) (display (vector-ref u 5)) (newline) (display (qd-functions-array-table-f2 (make-vector y 4.0))) (newline) (display (qd-functions-array-table-f3 v)) (newline) 0))

;; qd-functions-promise-list
(define (qd-functions-promise-list-w! c) (vector-set! (force (car c)) 5 9.0) 0)
(define (qd-functions-promise-list-r c) (vector-ref (force (car c)) 5))
(define (qd-functions-promise-list-f0 n) (let ((c1 (delay n))) (let ((c2 (list c1))) (qd-functions-promise-list-w! c2) (vector-ref n 5))))
(define (qd-functions-promise-list-f1 n) (let ((c1 (delay n))) (let ((c2 (list c1))) (vector-set! n 5 8.0) (qd-functions-promise-list-r c2))))
(define (qd-functions-promise-list-f2 n) (let ((c1 (delay n))) (let ((c2 (list c1))) (qd-functions-promise-list-w! c2) (qd-functions-promise-list-r c2))))
(define (qd-functions-promise-list-f3 n) (let ((c1 (delay n))) (let ((c2 (list c1))) 0)) (vector-ref n 5))
(define (qd-functions-promise-list-main) (let* ((y 40) (v (make-vector y 1.0)) (u (make-vector y 2.0))) (display (qd-functions-promise-list-f0 v)) (newline) (display (vector-ref v 5)) (newline) (display (qd-functions-promise-list-f1 u)) (newline) (display (vector-ref u 5)) (newline) (display (qd-functions-promise-list-f2 (make-vector y 4.0))) (newline) (display (qd-functions-promise-list-f3 v)) (newline) 0))

;; qd-functions-closure-promise
(define (qd-functions-closure-promise-w! c) (vector-set! ((force c)) 5 9.0) 0)
(define (qd-functions-closure-promise-r c) (vector-ref ((force c)) 5))
(define (qd-functions-closure-promise-f0 n) (let ((c1 (lambda () n))) (let ((c2 (delay c1))) (qd-functions-closure-promise-w! c2) (vector-ref n 5))))
(define (qd-functions-closure-promise-f1 n) (let ((c1 (lambda () n))) (let ((c2 (delay c1))) (vector-set! n 5 8.0) (qd-functions-closure-promise-r c2))))
(define (qd-functions-closure-promise-f2 n) (let ((c1 (lambda () n))) (let ((c2 (delay c1))) (qd-functions-closure-promise-w! c2) (qd-functions-closure-promise-r c2))))
(define (qd-functions-closure-promise-f3 n) (let ((c1 (lambda () n))) (let ((c2 (delay c1))) 0)) (vector-ref n 5))
(define (qd-functions-closure-promise-main) (let* ((y 40) (v (make-vector y 1.0)) (u (make-vector y 2.0))) (display (qd-functions-closure-promise-f0 v)) (newline) (display (vector-ref v 5)) (newline) (display (qd-functions-closure-promise-f1 u)) (newline) (display (vector-ref u 5)) (newline) (display (qd-functions-closure-promise-f2 (make-vector y 4.0))) (newline) (display (qd-functions-closure-promise-f3 v)) (newline) 0))

;; qd-kept-array
(define (qd-kept-array-put! t n) (let ((c1 (vector n))) (hash-set! t 1 c1) 0))
(define (qd-kept-array-r t) (let ((c (hash-ref t 1))) (vector-ref (vector-ref c 0) 5)))
(define (qd-kept-array-w! t) (let ((c (hash-ref t 1))) (vector-set! (vector-ref c 0) 5 9.0) 0))
(define (qd-kept-array-main) (let* ((y 40) (v (make-vector y 1.0)) (t (make-hash))) (qd-kept-array-put! t v) (vector-set! v 5 7.0) (display (qd-kept-array-r t)) (newline) (qd-kept-array-w! t) (display (vector-ref v 5)) (newline) 0))

;; qd-kept-list
(define (qd-kept-list-put! t n) (let ((c1 (list n))) (vector-set! t 0 c1) 0))
(define (qd-kept-list-r t) (let ((c (vector-ref t 0))) (vector-ref (car c) 5)))
(define (qd-kept-list-w! t) (let ((c (vector-ref t 0))) (vector-set! (car c) 5 9.0) 0))
(define (qd-kept-list-main) (let* ((y 40) (v (make-vector y 1.0)) (t (vector (list (make-vector y 0.0))))) (qd-kept-list-put! t v) (vector-set! v 5 7.0) (display (qd-kept-list-r t)) (newline) (qd-kept-list-w! t) (display (vector-ref v 5)) (newline) 0))

;; qd-kept-table
(define (qd-kept-table-put! t n) (let ((c1 (make-hash))) (hash-set! c1 1 n) (hash-set! t 1 c1) 0))
(define (qd-kept-table-r t) (let ((c (hash-ref t 1))) (vector-ref (hash-ref c 1) 5)))
(define (qd-kept-table-w! t) (let ((c (hash-ref t 1))) (vector-set! (hash-ref c 1) 5 9.0) 0))
(define (qd-kept-table-main) (let* ((y 40) (v (make-vector y 1.0)) (t (make-hash))) (qd-kept-table-put! t v) (vector-set! v 5 7.0) (display (qd-kept-table-r t)) (newline) (qd-kept-table-w! t) (display (vector-ref v 5)) (newline) 0))

;; qd-kept-promise
(define (qd-kept-promise-put! t n) (let ((c1 (delay n))) (vector-set! t 0 c1) 0))
(define (qd-kept-promise-r t) (let ((c (vector-ref t 0))) (vector-ref (force c) 5)))
(define (qd-kept-promise-w! t) (let ((c (vector-ref t 0))) (vector-set! (force c) 5 9.0) 0))
(define (qd-kept-promise-main) (let* ((y 40) (v (make-vector y 1.0)) (t (vector (delay (make-vector y 0.0))))) (qd-kept-promise-put! t v) (vector-set! v 5 7.0) (display (qd-kept-promise-r t)) (newline) (qd-kept-promise-w! t) (display (vector-ref v 5)) (newline) 0))

;; qd-kept-closure
(define (qd-kept-closure-put! t n) (let ((c1 (lambda () n))) (hash-set! t 1 c1) 0))
(define (qd-kept-closure-r t) (let ((c (hash-ref t 1))) (vector-ref (c) 5)))
(define (qd-kept-closure-w! t) (let ((c (hash-ref t 1))) (vector-set! (c) 5 9.0) 0))
(define (qd-kept-closure-main) (let* ((y 40) (v (make-vector y 1.0)) (t (make-hash))) (qd-kept-closure-put! t v) (vector-set! v 5 7.0) (display (qd-kept-closure-r t)) (newline) (qd-kept-closure-w! t) (display (vector-ref v 5)) (newline) 0))

;; qd-closure-of-a-closure
(define (qd-closure-of-a-closure-f1 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-ref (((vector-ref c3 0))) 5)))))
(define (qd-closure-of-a-closure-main) (let* ((y 40)) (display (qd-closure-of-a-closure-f1 (make-vector y 3.0) y)) (newline) 0))

;; qd-closures-in-two-functions
(define (qd-closures-in-two-functions-f1 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! (((vector-ref c3 0))) 5 9.0) (vector-ref n 5)))))
(define (qd-closures-in-two-functions-f2 n y) (let ((c1 (lambda () n))) (let ((c2 (lambda () c1))) (let ((c3 (vector c2))) (vector-set! ((c2)) 5 9.0) (vector-ref (((vector-ref c3 0))) 5)))))
(define (qd-closures-in-two-functions-main) (let* ((y 40)) (display (qd-closures-in-two-functions-f1 (make-vector y 3.0) y)) (newline) (display (qd-closures-in-two-functions-f2 (make-vector y 3.0) y)) (newline) 0))

;; qd-promises-in-an-array
(define (qd-promises-in-an-array-f x) (* x 2.0))
(define (qd-promises-in-an-array-main) (let* ((a 1.5) (t (vector (delay (qd-promises-in-an-array-f a)) (delay (qd-promises-in-an-array-f 2.5))))) (display (force (vector-ref t 0))) (newline) (display (force (vector-ref t 1))) (newline) 0))

;; qd-promises-handed-on
(define (qd-promises-handed-on-use t) (force (vector-ref t 0)))
(define (qd-promises-handed-on-main) (let* ((a 1.5) (t (vector (delay (* a 2.0))))) (display (qd-promises-handed-on-use t)) (newline) (display (force (vector-ref t 0))) (newline) 0))

;; qd-promise-replaced
(define (qd-promise-replaced-main) (let* ((a 1.5) (t (vector (delay (* a 2.0))))) (display (force (vector-ref t 0))) (newline) (vector-set! t 0 (delay (* a 3.0))) (display (force (vector-ref t 0))) (newline) 0))

;; qd-promise-replaced-by-a-function
(define (qd-promise-replaced-by-a-function-put! t b) (vector-set! t 0 (delay (* b 3.0))) 0)
(define (qd-promise-replaced-by-a-function-main) (let* ((a 1.5) (t (vector (delay (* a 2.0))))) (display (force (vector-ref t 0))) (newline) (qd-promise-replaced-by-a-function-put! t 4.0) (display (force (vector-ref t 0))) (newline) 0))

;; qd-promises-top-level
(define qd-promises-top-level-g (vector (delay 2.0) (delay 3.0)))
(define (qd-promises-top-level-main) (display (force (vector-ref qd-promises-top-level-g 0))) (newline) (display (force (vector-ref qd-promises-top-level-g 1))) (newline) 0)

;; qd-promises-argument
(define (qd-promises-argument-use t) (+ (force (vector-ref t 0)) (force (vector-ref t 1))))
(define (qd-promises-argument-main) (let* ((a 1.5)) (display (qd-promises-argument-use (vector (delay (* a 2.0)) (delay (+ a 1.0))))) (newline) 0))

;; qd-promises-of-vectors
(define (qd-promises-of-vectors-main) (let* ((n 4) (t (vector (delay (make-vector n 1.5)) (delay (make-vector n 2.5))))) (vector-set! (force (vector-ref t 0)) 1 7.0) (display (vector-ref (force (vector-ref t 0)) 1)) (display " ") (display (vector-ref (force (vector-ref t 1)) 1)) (newline) 0))

;; qd-promise-by-name-and-new
(define (qd-promise-by-name-and-new-main) (let* ((a 2) (p (delay (* a 2))) (t (vector p (delay (* a 3))))) (display (force (vector-ref t 0))) (display " ") (display (force (vector-ref t 1))) (newline) 0))

;; qd-promises-two-deep
(define (qd-promises-two-deep-main) (let* ((a 2) (t (vector (vector (delay (* a 2)) (delay (* a 3)))))) (display (force (vector-ref (vector-ref t 0) 0))) (display " ") (display (force (vector-ref (vector-ref t 0) 1))) (newline) 0))

(define (main)
  (display "qd-row-row") (newline)
  (qd-row-row-main)
  (display "qd-row-row-back") (newline)
  (qd-row-row-back-main)
  (display "qd-three-arrays") (newline)
  (qd-three-arrays-main)
  (display "qd-row-table") (newline)
  (qd-row-table-main)
  (display "qd-row-table-back") (newline)
  (qd-row-table-back-main)
  (display "qd-table-row") (newline)
  (qd-table-row-main)
  (display "qd-table-row-back") (newline)
  (qd-table-row-back-main)
  (display "qd-row-list") (newline)
  (qd-row-list-main)
  (display "qd-row-variable") (newline)
  (qd-row-variable-main)
  (display "qd-row-variable-back") (newline)
  (qd-row-variable-back-main)
  (display "qd-row-promise") (newline)
  (qd-row-promise-main)
  (display "qd-row-by-a-function") (newline)
  (qd-row-by-a-function-main)
  (display "qd-row-by-a-function-named") (newline)
  (qd-row-by-a-function-named-main)
  (display "qd-row-by-a-choice") (newline)
  (qd-row-by-a-choice-main)
  (display "qd-by-functions") (newline)
  (qd-by-functions-main)
  (display "qd-top-level") (newline)
  (qd-top-level-main)
  (display "qd-copied-array") (newline)
  (qd-copied-array-main)
  (display "qd-by-a-loop") (newline)
  (qd-by-a-loop-main)
  (display "qd-variables") (newline)
  (qd-variables-main)
  (display "qd-variable-row") (newline)
  (qd-variable-row-main)
  (display "qd-every-place") (newline)
  (qd-every-place-main)
  (display "qd-every-place-list") (newline)
  (qd-every-place-list-main)
  (display "qd-every-place-moved") (newline)
  (qd-every-place-moved-main)
  (display "qd-every-place-shown") (newline)
  (qd-every-place-shown-main)
  (display "qd-place-given-another") (newline)
  (qd-place-given-another-main)
  (display "qd-place-given-a-row") (newline)
  (qd-place-given-a-row-main)
  (display "qd-every-place-local") (newline)
  (qd-every-place-local-main)
  (display "qd-written-before-the-loop") (newline)
  (qd-written-before-the-loop-main)
  (display "qd-every-place-in-an-array") (newline)
  (qd-every-place-in-an-array-main)
  (display "qd-lambda-picks") (newline)
  (qd-lambda-picks-main)
  (display "qd-function-picks") (newline)
  (qd-function-picks-main)
  (display "qd-lambda-defined") (newline)
  (qd-lambda-defined-main)
  (display "qd-lambda-beside") (newline)
  (qd-lambda-beside-main)
  (display "qd-row-and-list") (newline)
  (qd-row-and-list-main)
  (display "qd-row-and-table") (newline)
  (qd-row-and-table-main)
  (display "qd-row-and-promise") (newline)
  (qd-row-and-promise-main)
  (display "qd-row-and-list-function") (newline)
  (qd-row-and-list-function-main)
  (display "qd-row-and-list-back") (newline)
  (qd-row-and-list-back-main)
  (display "qd-row-and-table-back") (newline)
  (qd-row-and-table-back-main)
  (display "qd-row-two-deep") (newline)
  (qd-row-two-deep-main)
  (display "qd-row-two-names") (newline)
  (qd-row-two-names-main)
  (display "qd-row-two-names-written") (newline)
  (qd-row-two-names-written-main)
  (display "qd-row-two-deep-no-name") (newline)
  (qd-row-two-deep-no-name-main)
  (display "qd-row-in-an-array-in-a-list") (newline)
  (qd-row-in-an-array-in-a-list-main)
  (display "qd-row-two-deep-written") (newline)
  (qd-row-two-deep-written-main)
  (display "qd-two-deep") (newline)
  (qd-two-deep-main)
  (display "qd-two-deep-back") (newline)
  (qd-two-deep-back-main)
  (display "qd-two-deep-side-by-side") (newline)
  (qd-two-deep-side-by-side-main)
  (display "qd-two-deep-replaced") (newline)
  (qd-two-deep-replaced-main)
  (display "qd-two-deep-both") (newline)
  (qd-two-deep-both-main)
  (display "qd-array-array") (newline)
  (qd-array-array-main)
  (display "qd-array-table-of-a-row") (newline)
  (qd-array-table-of-a-row-main)
  (display "qd-table-promise-top-level") (newline)
  (qd-table-promise-top-level-main)
  (display "qd-promise-closure-of-an-entry") (newline)
  (qd-promise-closure-of-an-entry-main)
  (display "qd-every-place-list-of-a-row") (newline)
  (qd-every-place-list-of-a-row-main)
  (display "qd-array-name") (newline)
  (qd-array-name-main)
  (display "qd-closure-array-of-a-row") (newline)
  (qd-closure-array-of-a-row-main)
  (display "qd-list-every-place-top-level") (newline)
  (qd-list-every-place-top-level-main)
  (display "qd-array-array-of-an-entry") (newline)
  (qd-array-array-of-an-entry-main)
  (display "qd-three-deep-array") (newline)
  (qd-three-deep-array-main)
  (display "qd-three-deep-table") (newline)
  (qd-three-deep-table-main)
  (display "qd-three-deep-promise") (newline)
  (qd-three-deep-promise-main)
  (display "qd-three-deep-closure") (newline)
  (qd-three-deep-closure-main)
  (display "qd-three-deep-list") (newline)
  (qd-three-deep-list-main)
  (display "qd-functions-array-table") (newline)
  (qd-functions-array-table-main)
  (display "qd-functions-promise-list") (newline)
  (qd-functions-promise-list-main)
  (display "qd-functions-closure-promise") (newline)
  (qd-functions-closure-promise-main)
  (display "qd-kept-array") (newline)
  (qd-kept-array-main)
  (display "qd-kept-list") (newline)
  (qd-kept-list-main)
  (display "qd-kept-table") (newline)
  (qd-kept-table-main)
  (display "qd-kept-promise") (newline)
  (qd-kept-promise-main)
  (display "qd-kept-closure") (newline)
  (qd-kept-closure-main)
  (display "qd-closure-of-a-closure") (newline)
  (qd-closure-of-a-closure-main)
  (display "qd-closures-in-two-functions") (newline)
  (qd-closures-in-two-functions-main)
  (display "qd-promises-in-an-array") (newline)
  (qd-promises-in-an-array-main)
  (display "qd-promises-handed-on") (newline)
  (qd-promises-handed-on-main)
  (display "qd-promise-replaced") (newline)
  (qd-promise-replaced-main)
  (display "qd-promise-replaced-by-a-function") (newline)
  (qd-promise-replaced-by-a-function-main)
  (display "qd-promises-top-level") (newline)
  (qd-promises-top-level-main)
  (display "qd-promises-argument") (newline)
  (qd-promises-argument-main)
  (display "qd-promises-of-vectors") (newline)
  (qd-promises-of-vectors-main)
  (display "qd-promise-by-name-and-new") (newline)
  (qd-promise-by-name-and-new-main)
  (display "qd-promises-two-deep") (newline)
  (qd-promises-two-deep-main)
  0)
