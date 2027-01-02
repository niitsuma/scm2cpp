;; Small programs, one form each: sums over the elements of y read from a table, while y changes in another way than by its own name.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.  By default a table is made for the sums that a
;; loop forms again and again (rewrite-rangefold.scm), under -I y,r for a nest
;; that fills another array with them (integral-image.scm).

;; qr-loop-nothing: nothing changes it: a table
(display "qr-loop-nothing") (newline)
(define (qr-loop-nothing-f y s n) (do ((i 0 (+ i 1))) ((= i n))  (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-nothing-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-nothing-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-nothing-f y s n) (qr-loop-nothing-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-nothing-run)

;; qr-loop-by-name: the loop writes it by a second name, one from outside the loop or its own
(display "qr-loop-by-name") (newline)
(define (qr-loop-by-name-f y s n) (let ((d y)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! d i 5.0) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x)))))
(define (qr-loop-by-name-g y s n) (do ((i 0 (+ i 1))) ((= i n)) (let ((d y)) (vector-fill! d (* 1.0 i))) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-by-name-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-by-name-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-by-name-f y s n) (qr-loop-by-name-show s) (qr-loop-by-name-g y s n) (qr-loop-by-name-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-by-name-run)

;; qr-loop-by-call: ... by a function, and by one that this calls
(display "qr-loop-by-call") (newline)
(define (qr-loop-by-call-put! v i) (let ((d v)) (vector-set! d i 5.0)))
(define (qr-loop-by-call-put2! v i) (qr-loop-by-call-put! v i))
(define (qr-loop-by-call-f y s n) (do ((i 0 (+ i 1))) ((= i n)) (qr-loop-by-call-put! y i) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-by-call-g y s n) (do ((i 0 (+ i 1))) ((= i n)) (qr-loop-by-call-put2! y (- 5 i)) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-by-call-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-by-call-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-by-call-f y s n) (qr-loop-by-call-show s) (qr-loop-by-call-g y s n) (qr-loop-by-call-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-by-call-run)

;; qr-loop-by-closure: ... by a function of its own
(display "qr-loop-by-closure") (newline)
(define (qr-loop-by-closure-f y s n) (let ((g (lambda (i) (vector-set! y i 5.0)))) (do ((i 0 (+ i 1))) ((= i n)) (g i) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x)))))
(define (qr-loop-by-closure-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-by-closure-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-by-closure-f y s n) (qr-loop-by-closure-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-by-closure-run)

;; qr-loop-by-parameter: ... by another parameter that is given the same vector; and the vector of the sums is the one summed
(display "qr-loop-by-parameter") (newline)
(define (qr-loop-by-parameter-f y s d n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! d i 5.0) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-by-parameter-g y s n) (do ((i 0 (+ i 1))) ((= i n))  (vector-set! s i (for/sum ((x (in-vector y 0 i))) x))))
(define (qr-loop-by-parameter-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-by-parameter-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-by-parameter-f y s y n) (qr-loop-by-parameter-show s) (vector-set! s 0 1.0) (qr-loop-by-parameter-g s s n) (qr-loop-by-parameter-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-by-parameter-run)

;; qr-loop-by-holder: ... by a row of an array, an element of a list, a table's
(display "qr-loop-by-holder") (newline)
(define (qr-loop-by-holder-f y s n) (let ((m (vector y s))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m 0) i 5.0) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x)))))
(define (qr-loop-by-holder-g y s n) (let ((l (list y s))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (car l) i 2.0) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x)))))
(define (qr-loop-by-holder-h y s n) (let ((t (make-hash))) (hash-set! t 0 y) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (hash-ref t 0) i 3.0) (vector-set! s i (for/sum ((x (in-vector y 0 i))) x)))))
(define (qr-loop-by-holder-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-by-holder-run) (let* ((n 6) (y (make-vector n 1.0)) (s (make-vector n 0.0))) (qr-loop-by-holder-f y s n) (qr-loop-by-holder-show s) (qr-loop-by-holder-g y s n) (qr-loop-by-holder-show s) (qr-loop-by-holder-h y s n) (qr-loop-by-holder-show s) (display (vector-ref y 2))) (newline) 0)
(qr-loop-by-holder-run)

;; qr-loop-top-level: a vector of the top level that a function called writes
(display "qr-loop-top-level") (newline)
(define qr-loop-top-level-y (make-vector 6 1.0))
(define (qr-loop-top-level-put! i) (vector-set! qr-loop-top-level-y i 5.0))
(define (qr-loop-top-level-f s n) (do ((i 0 (+ i 1))) ((= i n)) (qr-loop-top-level-put! i) (vector-set! s i (for/sum ((x (in-vector qr-loop-top-level-y 0 i))) x))))
(define (qr-loop-top-level-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")))
(define (qr-loop-top-level-run) (let* ((n 6) (s (make-vector n 0.0))) (qr-loop-top-level-f s n) (qr-loop-top-level-show s)) (newline) 0)
(qr-loop-top-level-run)

;; qr-nests-nothing: two nests over one vector that nothing changes
(display "qr-nests-nothing") (newline)
(define (qr-nests-nothing-f y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-nothing-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-nothing-f y s u n))) (newline) 0)
(qr-nests-nothing-run)

;; qr-nests-by-name: written between two nests by a second name, a function, a closure
(display "qr-nests-by-name") (newline)
(define (qr-nests-by-name-put! v x) (vector-set! v 1 x))
(define (qr-nests-by-name-f y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (let ((d y)) (vector-set! d 1 7.0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-by-name-g y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (qr-nests-by-name-put! y 8.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-by-name-h y s u n) (let ((qr-nests-by-name-g (lambda (x) (vector-set! y 1 x)))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (qr-nests-by-name-g 9.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))))))
(define (qr-nests-by-name-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-by-name-f y s u n)) (display " ") (display (qr-nests-by-name-g y s u n)) (display " ") (display (qr-nests-by-name-h y s u n))) (newline) 0)
(qr-nests-by-name-run)

;; qr-nests-by-holder: ... by a row, an element of a list, a table's, a promise's
(display "qr-nests-by-holder") (newline)
(define (qr-nests-by-holder-f m y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-set! (vector-ref m 1) 1 7.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-by-holder-g l y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-set! (cadr l) 1 8.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-by-holder-h t y s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-set! (hash-ref t 1) 1 9.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-by-holder-p y s u n) (let ((q (delay y))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-set! (force q) 1 3.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))))))
(define (qr-nests-by-holder-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-by-holder-f (vector r y) y s u n)) (display " ") (display (qr-nests-by-holder-g (list r y) y s u n)) (display " ") (let ((t (make-hash))) (hash-set! t 1 y) (display (qr-nests-by-holder-h t y s u n))) (display " ") (display (qr-nests-by-holder-p y s u n))) (newline) 0)
(qr-nests-by-holder-run)

;; qr-nests-one-vector: the array that the sums go to is the one summed; a parameter, a second name
(display "qr-nests-one-vector") (newline)
(define (qr-nests-one-vector-f y s n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-ref s (- n 1)))
(define (qr-nests-one-vector-g y n) (let ((s y)) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (vector-ref s (- n 1))))
(define (qr-nests-one-vector-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-one-vector-f y s n)) (display " ") (display (qr-nests-one-vector-f y y n)) (display " ") (display (qr-nests-one-vector-g r n))) (newline) 0)
(qr-nests-one-vector-run)

;; qr-nests-later-in-a-let: a third nest, in a let, an if or a loop, after the vector was written
(display "qr-nests-later-in-a-let") (newline)
(define (qr-nests-later-in-a-let-f y s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (vector-set! y 1 7.0) (let ((k (* 2 n))) (vector-set! w 0 (* 1.0 k)) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc)))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))
(define (qr-nests-later-in-a-let-g y s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (vector-set! y 1 8.0) (if (> n 2) (begin (vector-set! w 0 1.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc))))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))
(define (qr-nests-later-in-a-let-h y s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (do ((j 0 (+ j 1))) ((= j 2)) (vector-set! y 1 (* 1.0 (+ j 5))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc)))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))
(define (qr-nests-later-in-a-let-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-later-in-a-let-f y s u w n)) (display " ") (display (qr-nests-later-in-a-let-g y s u w n)) (display " ") (display (qr-nests-later-in-a-let-h y s u w n))) (newline) 0)
(qr-nests-later-in-a-let-run)

;; qr-nests-twice-in-a-block: two times two nests, the second two in a let; and in the function of a let
(display "qr-nests-twice-in-a-block") (newline)
(define (qr-nests-twice-in-a-block-f y s u w z n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (vector-set! y 1 7.0) (let ((k 1)) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! z i acc)))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))
(define (qr-nests-twice-in-a-block-g y s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (vector-set! y 1 8.0) (let ((qr-nests-twice-in-a-block-g (lambda (q) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc))) (vector-ref w (- n 1))))) (+ (qr-nests-twice-in-a-block-g 1) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))))
(define (qr-nests-twice-in-a-block-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (let ((z (make-vector n 0.0))) (display (qr-nests-twice-in-a-block-f y s u w z n))) (display " ") (display (qr-nests-twice-in-a-block-g y s u w n))) (newline) 0)
(qr-nests-twice-in-a-block-run)

;; qr-nests-another-vector: the name is given another vector between the two, or is another one's in a let
(display "qr-nests-another-vector") (newline)
(define (qr-nests-another-vector-f y r s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (set! y r) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-another-vector-g y r s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (let ((y r)) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! w i acc)))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1))) (* 10000.0 (vector-ref w (- n 1)))))
(define (qr-nests-another-vector-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-another-vector-f y r s u n)) (display " ") (display (qr-nests-another-vector-g y r s u w n))) (newline) 0)
(qr-nests-another-vector-run)

;; qr-nests-length-changed: the number of elements is another one from the first nest to the second
(display "qr-nests-length-changed") (newline)
(define (qr-nests-length-changed-f y s u n) (let ((m n)) (do ((i 0 (+ i 1))) ((= i m)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! s i acc))) (set! m (- m 1)) (do ((i 0 (+ i 1))) ((= i m)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 2))))))
(define (qr-nests-length-changed-run) (let* ((n 5) (y (make-vector n 1.0)) (r (make-vector n 2.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0))) (display (qr-nests-length-changed-f y s u n))) (newline) 0)
(qr-nests-length-changed-run)

;; qr-nests-top-level: a vector of the top level that a function called between them writes
(display "qr-nests-top-level") (newline)
(define qr-nests-top-level-y (make-vector 5 1.0))
(define (qr-nests-top-level-put! x) (vector-set! qr-nests-top-level-y 1 x))
(define (qr-nests-top-level-f s u n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref qr-nests-top-level-y k)))) (vector-set! s i acc))) (qr-nests-top-level-put! 7.0) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 0.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (+ acc (vector-ref qr-nests-top-level-y k)))) (vector-set! u i acc))) (+ (vector-ref s (- n 1)) (* 100.0 (vector-ref u (- n 1)))))
(define (qr-nests-top-level-run) (let* ((n 5) (s (make-vector n 0.0)) (u (make-vector n 0.0))) (display (qr-nests-top-level-f s u n))) (newline) 0)
(qr-nests-top-level-run)

;; qr-nests-other-folds: the greatest, the least and the product up to each element, and over a part of a matrix: a table that takes any operator; a NaN stays one
;;[ja] 最大、最小、積。引き算で戻せない演算なので、表は積分画像でなく monoid_table になる。NaN が混ざったところから先は NaN。
(display "qr-nests-other-folds") (newline)
(define (qr-nests-other-folds-f y s u w n) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc -inf.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (max acc (vector-ref y k)))) (vector-set! s i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc +inf.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (min acc (vector-ref y k)))) (vector-set! u i acc))) (do ((i 0 (+ i 1))) ((= i n)) (let ((acc 1.0)) (do ((k 0 (+ k 1))) ((= k (+ i 1))) (set! acc (* acc (vector-ref y k)))) (vector-set! w i acc))) 0)
(define (qr-nests-other-folds-g r s n m) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j m)) (let ((acc -inf.0)) (do ((a 0 (+ a 1))) ((= a (+ i 1))) (do ((b 0 (+ b 1))) ((= b (+ j 1))) (set! acc (max acc (vector-ref r (+ (* a m) b)))))) (vector-set! s (+ (* i m) j) acc)))) 0)
(define (qr-nests-other-folds-show v) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (display (vector-ref v i)) (display " ")) (newline))
(define (qr-nests-other-folds-run) (let* ((n 5) (y (vector 3.0 5.0 0.5 +nan.0 7.0)) (r (vector 1.0 2.0 0.5 3.0 +nan.0 1.0)) (s (make-vector n 0.0)) (u (make-vector n 0.0)) (w (make-vector n 0.0)) (z (make-vector 6 0.0))) (qr-nests-other-folds-f y s u w n) (qr-nests-other-folds-show s) (qr-nests-other-folds-show u) (qr-nests-other-folds-show w) (qr-nests-other-folds-g r z 2 3) (qr-nests-other-folds-show z)) 0)
(qr-nests-other-folds-run)
