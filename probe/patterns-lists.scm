;; Small programs, one form each: a list whose elements are computed, are of several types, or are lists, vectors, functions, symbols: made, handed on, returned, gone through, kept in a vector, a table or a closure; quoted lists; symbols as keys; a closure that gives integers where reals are wanted.
;; Each prints its name and then its values; the names it defines
;; carry the program's name in front.

;; qo-append
(display "qo-append") (newline)
(define (qo-append-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-append-sum (cdr l))))))
(define (qo-append-f k x) (qo-append-sum (append (list (* k k) (* x x) 1) (list (* k k) (* x x) 1))))
(display (qo-append-f 5 1.5))
(newline)

;; qo-append-both
(display "qo-append-both") (newline)
(define (qo-append-both-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-append-both-sum (cdr l))))))
(define (qo-append-both-f k x) (qo-append-both-sum (append (list (/ x 2) k 1) (list x 1))))
(display (qo-append-both-f 5 1.5))
(newline)

;; qo-append-three
(display "qo-append-three") (newline)
(define (qo-append-three-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-append-three-sum (cdr l))))))
(define (qo-append-three-f k x) (qo-append-three-sum (append (list k 1) (list 1 2.5 3))))
(display (qo-append-three-f 5 1.5))
(newline)

;; qo-built-in-a-loop
(display "qo-built-in-a-loop") (newline)
(define (qo-built-in-a-loop-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-built-in-a-loop-sum (cdr l))))))
(define (qo-built-in-a-loop-f k x) (let loop ((l (list (* x x))) (r (list 0))) (if (null? l) (qo-built-in-a-loop-sum r) (loop (cdr l) (cons (car l) r)))))
(display (qo-built-in-a-loop-f 5 1.5))
(newline)

;; qo-second
(display "qo-second") (newline)
(define (qo-second-f k x) (car (cdr (list 1 2 3))))
(display (qo-second-f 5 1.5))
(newline)

;; qo-first
(display "qo-first") (newline)
(define (qo-first-f k x) (car (list (* k k))))
(display (qo-first-f 5 1.5))
(newline)

;; qo-cons
(display "qo-cons") (newline)
(define (qo-cons-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-cons-sum (cdr l))))))
(define (qo-cons-f k x) (qo-cons-sum (cons (* x x) (list 1.5 2.5 3.5))))
(display (qo-cons-f 5 1.5))
(newline)

;; qo-first-of-a-cons
(display "qo-first-of-a-cons") (newline)
(define (qo-first-of-a-cons-f k x) (car (cons (* x x) (list (* k k) 2 (+ k 1)))))
(display (qo-first-of-a-cons-f 5 1.5))
(newline)

;; qo-cons-an-integer
(display "qo-cons-an-integer") (newline)
(define (qo-cons-an-integer-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-cons-an-integer-sum (cdr l))))))
(define (qo-cons-an-integer-f k x) (qo-cons-an-integer-sum (cons k (list k x 2))))
(display (qo-cons-an-integer-f 5 1.5))
(newline)

;; qo-for-each
(display "qo-for-each") (newline)
(define (qo-for-each-f k x)
  (let ((s 0.0)) (for-each (lambda (e) (set! s (+ (* 2 s) e))) (list (quotient k 2) (abs k) (sqrt x))) s))
(display (qo-for-each-f 5 1.5))
(newline)

;; qo-one-of-two
(display "qo-one-of-two") (newline)
(define (qo-one-of-two-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-one-of-two-sum (cdr l))))))
(define (qo-one-of-two-f k x) (qo-one-of-two-sum (if (> k 100) (list 1 2) (list 1.5 2 3))))
(display (qo-one-of-two-f 5 1.5))
(newline)

;; qo-one-of-two-named
(display "qo-one-of-two-named") (newline)
(define (qo-one-of-two-named-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-one-of-two-named-sum (cdr l))))))
(define (qo-one-of-two-named-f k x) (let ((l (if (> k 1) (list k 2 k) (list 1 2)))) (qo-one-of-two-named-sum l)))
(display (qo-one-of-two-named-f 5 1.5))
(newline)

;; qo-one-of-two-returned
(display "qo-one-of-two-returned") (newline)
(define (qo-one-of-two-returned-sq z) (* z z))
(define (qo-one-of-two-returned-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-one-of-two-returned-sum (cdr l))))))
(define (qo-one-of-two-returned-mk k x) (if (> k 100) (list 1 2) (list (qo-one-of-two-returned-sq k) 1 (qo-one-of-two-returned-sq x))))
(define (qo-one-of-two-returned-f k x) (qo-one-of-two-returned-sum (qo-one-of-two-returned-mk k x)))
(display (qo-one-of-two-returned-f 5 1.5))
(newline)

;; qo-named
(display "qo-named") (newline)
(define (qo-named-f k x) (let ((l (list 1.5 (* k k) k))) (+ (car l) (* 10 (list-ref l 2)))))
(display (qo-named-f 5 1.5))
(newline)

;; qo-named-and-indexed
(display "qo-named-and-indexed") (newline)
(define (qo-named-and-indexed-f k x) (let ((l (list (* x x) 2.5 (- x 1.0)))) (let ((a (list-ref l 2))) (+ a a))))
(display (qo-named-and-indexed-f 5 1.5))
(newline)

;; qo-gone-through-in-a-loop
(display "qo-gone-through-in-a-loop") (newline)
(define (qo-gone-through-in-a-loop-f k x) (let loop ((l (list x 2.5 x)) (s 0)) (if (null? l) s (loop (cdr l) (+ (* 2 s) (car l))))))
(display (qo-gone-through-in-a-loop-f 5 1.5))
(newline)

;; qo-made-by-a-function
(display "qo-made-by-a-function") (newline)
(define (qo-made-by-a-function-mk k x) (list x k 2))
(define (qo-made-by-a-function-f k x) (let ((l (qo-made-by-a-function-mk k x))) (list-ref l 2)))
(display (qo-made-by-a-function-f 5 1.5))
(newline)

;; qo-map
(display "qo-map") (newline)
(define (qo-map-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-map-sum (cdr l))))))
(define (qo-map-f k x) (qo-map-sum (map (lambda (e) (* e e)) (list (* k k) (* x x) 1))))
(display (qo-map-f 5 1.5))
(newline)

;; qo-lists-in-a-list
(display "qo-lists-in-a-list") (newline)
(define (qo-lists-in-a-list-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-lists-in-a-list-sum (cdr l))))))
(define (qo-lists-in-a-list-f k x) (let ((l (list (list (/ x 2) k 1) (list 1 2)))) (+ (qo-lists-in-a-list-sum (car l)) (* 100 (qo-lists-in-a-list-sum (car (cdr l)))))))
(display (qo-lists-in-a-list-f 5 1.5))
(newline)

;; qo-printed
(display "qo-printed") (newline)
(define (qo-printed-f k x) (for-each (lambda (e) (display e) (display " ")) (list 1 2.5 3)) 0)
(display (qo-printed-f 5 1.5))
(newline)

;; qo-indexed
(display "qo-indexed") (newline)
(define (qo-indexed-f k x) (list-ref (list (* x x)) 0))
(display (qo-indexed-f 5 1.5))
(newline)

;; qo-assigned
(display "qo-assigned") (newline)
(define (qo-assigned-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-assigned-sum (cdr l))))))
(define (qo-assigned-f k x) (let ((l (list 1 2 3))) (set! l (cdr l)) (qo-assigned-sum l)))
(display (qo-assigned-f 5 1.5))
(newline)

;; qo-assigned-a-longer-one
(display "qo-assigned-a-longer-one") (newline)
(define (qo-assigned-a-longer-one-f k x) (let ((l (list (* k k)))) (set! l (cons (* x x) l)) (car l)))
(display (qo-assigned-a-longer-one-f 5 1.5))
(newline)

;; qo-assigned-one-given
(display "qo-assigned-one-given") (newline)
(define (qo-assigned-one-given-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-assigned-one-given-sum (cdr l))))))
(define (qo-assigned-one-given-f k x) (let ((l (list 1 2))) (set! l (list 1.5 2.5 3.5)) (qo-assigned-one-given-sum l)))
(display (qo-assigned-one-given-f 5 1.5))
(newline)

;; qo-summed
(display "qo-summed") (newline)
(define (qo-summed-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-summed-sum (cdr l))))))
(define (qo-summed-f k x) (qo-summed-sum (list (* k k) 2 (+ k 1))))
(display (qo-summed-f 5 1.5))
(newline)

;; qo-summed-twice
(display "qo-summed-twice") (newline)
(define (qo-summed-twice-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-summed-twice-sum (cdr l))))))
(define (qo-summed-twice-f k x) (+ (* 100 (qo-summed-twice-sum (list k x 2))) (qo-summed-twice-sum (list k 2)) (qo-summed-twice-sum (list x x))))
(display (qo-summed-twice-f 5 1.5))
(newline)

;; qo-two-lists
(display "qo-two-lists") (newline)
(define (qo-two-lists-dot a b) (if (null? a) 0 (+ (* (car a) (car b)) (qo-two-lists-dot (cdr a) (cdr b)))))
(define (qo-two-lists-f k x) (qo-two-lists-dot (list (quotient k 2) (abs k) (sqrt x)) (list (quotient k 2) (abs k) (sqrt x))))
(display (qo-two-lists-f 5 1.5))
(newline)

;; qo-variable
(display "qo-variable") (newline)
(define (qo-variable-sum l) (if (null? l) 0 (+ (car l) (* 2 (qo-variable-sum (cdr l))))))
(define (qo-variable-f k x) (let ((l (list 1.5 2 3)) (m (list 1 k)) (o (list 1.5 x))) (+ (* 100 (qo-variable-sum l)) (qo-variable-sum m) (qo-variable-sum o))))
(display (qo-variable-f 5 1.5))
(newline)

;; qo-lists-in-a-table
(display "qo-lists-in-a-table") (newline)
(define (qo-lists-in-a-table-sum l) (if (null? l) 0 (+ (car l) (qo-lists-in-a-table-sum (cdr l)))))
(define (qo-lists-in-a-table-f)
  (let ((h (make-hash)))
    (hash-set! h 0 (list 1 2))
    (hash-set! h 1 (list 0.5 1.5 2.5))
    (+ (qo-lists-in-a-table-sum (hash-ref h 0)) (* 10 (qo-lists-in-a-table-sum (hash-ref h 1))))))
(display (qo-lists-in-a-table-f))
(newline)

;; qo-lists-in-a-vector
(display "qo-lists-in-a-vector") (newline)
(define (qo-lists-in-a-vector-sum l) (if (null? l) 0 (+ (car l) (qo-lists-in-a-vector-sum (cdr l)))))
(define (qo-lists-in-a-vector-f) (let ((v (vector (list 1 2) (list 0.5 1.5 4)))) (+ (qo-lists-in-a-vector-sum (vector-ref v 0)) (* 10 (qo-lists-in-a-vector-sum (vector-ref v 1))))))
(display (qo-lists-in-a-vector-f))
(newline)

;; qo-vector-of-lists-that-grow
(display "qo-vector-of-lists-that-grow") (newline)
(define (qo-vector-of-lists-that-grow-sum l) (if (null? l) 0 (+ (car l) (qo-vector-of-lists-that-grow-sum (cdr l)))))
(define (qo-vector-of-lists-that-grow-f n)
  (let ((adj (make-vector 3 (list 0))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! adj (remainder i 3) (cons (* i 0.5) (vector-ref adj (remainder i 3)))))
    (+ (qo-vector-of-lists-that-grow-sum (vector-ref adj 0)) (* 10 (qo-vector-of-lists-that-grow-sum (vector-ref adj 1))))))
(display (qo-vector-of-lists-that-grow-f 7))
(newline)

;; qo-pushed-by-a-closure
(display "qo-pushed-by-a-closure") (newline)
(define (qo-pushed-by-a-closure-sum l) (if (null? l) 0 (+ (car l) (qo-pushed-by-a-closure-sum (cdr l)))))
(define (qo-pushed-by-a-closure-f) (let ((l (list 1 2))) (let ((push! (lambda (x) (set! l (cons x l))))) (push! 0.5) (push! 3) (qo-pushed-by-a-closure-sum l))))
(display (qo-pushed-by-a-closure-f))
(newline)

;; qo-pairs-gone-through
(display "qo-pairs-gone-through") (newline)
(define (qo-pairs-gone-through-f v)
  (let ((s 0))
    (for-each (lambda (p) (set! s (+ s (* (vector-ref v (car p)) (car (cdr p)))))) (list (list 0 2.5) (list 1 3.5)))
    s))
(display (qo-pairs-gone-through-f (vector 1.0 2.0)))
(newline)

;; qo-of-the-top-level
(display "qo-of-the-top-level") (newline)
(define qo-of-the-top-level-l (list 1 2))
(define (qo-of-the-top-level-sum qo-of-the-top-level-l) (if (null? qo-of-the-top-level-l) 0 (+ (car qo-of-the-top-level-l) (qo-of-the-top-level-sum (cdr qo-of-the-top-level-l)))))
(set! qo-of-the-top-level-l (cons 0.5 qo-of-the-top-level-l))
(display (qo-of-the-top-level-sum qo-of-the-top-level-l))
(newline)

;; qo-append-one-by-one
(display "qo-append-one-by-one") (newline)
(define (qo-append-one-by-one-f) (let ((s 0)) (for-each (lambda (x) (set! s (+ (* 2 s) x))) (append (list 1) (list 0.5 3) (list 2))) s))
(display (qo-append-one-by-one-f))
(newline)

;; qo-returned-and-printed
(display "qo-returned-and-printed") (newline)
(define (qo-returned-and-printed-f n) (let loop ((i 0) (acc (list 0))) (if (= i n) acc (loop (+ i 1) (cons (* 0.5 i) acc)))))
(define (qo-returned-and-printed-show) (for-each (lambda (x) (display x) (display " ")) (qo-returned-and-printed-f 4)) (newline) 0)
(qo-returned-and-printed-show)

;; qo-lengths-by-a-test
(display "qo-lengths-by-a-test") (newline)
(define (qo-lengths-by-a-test-f c) (if c (list 1 2) (list 0.5 1.5 2.5)))
(define (qo-lengths-by-a-test-show)
  (for-each (lambda (x) (display x) (display " ")) (qo-lengths-by-a-test-f #t))
  (for-each (lambda (x) (display x) (display " ")) (qo-lengths-by-a-test-f #f))
  (newline)
  0)
(qo-lengths-by-a-test-show)

;; qo-index-in-the-shorter
(display "qo-index-in-the-shorter") (newline)
(define (qo-index-in-the-shorter-f) (let ((l (list 1 2 3)) (v (vector 5 6 7 8))) (let ((m (cons 0.5 l))) (+ (vector-ref v (car l)) (car m)))))
(display (qo-index-in-the-shorter-f))
(newline)

;; qo-pair-returned
(display "qo-pair-returned") (newline)
(define (qo-pair-returned-minmax a b) (if (< a b) (list a b) (list b a)))
(define (qo-pair-returned-f x y) (let ((r (qo-pair-returned-minmax x y))) (- (car (cdr r)) (car r))))
(display (qo-pair-returned-f 1 2.5))
(display " ")
(display (qo-pair-returned-f 3.5 2))
(newline)

;; qo-count-and-mean
(display "qo-count-and-mean") (newline)
(define (qo-count-and-mean-stats v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i))) (k 0 (+ k 1))) ((= i n) (list k (/ s n)))))
(define (qo-count-and-mean-f v) (let ((r (qo-count-and-mean-stats v 4)) (w (vector 1 2 3 4 5))) (+ (vector-ref w (car r)) (car (cdr r)))))
(display (qo-count-and-mean-f (vector 1 2 3 5)))
(newline)

;; qo-longer-than-a-map
(display "qo-longer-than-a-map") (newline)
(define (qo-longer-than-a-map-f)
  (let ((l (map (lambda (x) (* x 0.5)) (list 1 2 3))))
    (set! l (cons 4 l))
    (let ((s 0)) (for-each (lambda (x) (set! s (+ (* 2 s) x))) l) s)))
(display (qo-longer-than-a-map-f))
(newline)

;; qo-number-and-string
(display "qo-number-and-string") (newline)
(define (qo-number-and-string-g l) (+ (car l) (* 10 (string-length (car (cdr l))))))
(define (qo-number-and-string-f) (let ((l (list 1 "ab"))) (+ (qo-number-and-string-g l) (qo-number-and-string-g (list 0.5 "abc")))))
(display (qo-number-and-string-f))
(newline)

;; qo-pair-swapped
(display "qo-pair-swapped") (newline)
(define (qo-pair-swapped-swap l) (list (car (cdr l)) (car l)))
(define (qo-pair-swapped-f) (let ((r (qo-pair-swapped-swap (list 1 2.5)))) (+ (car r) (* 10 (car (cdr r))))))
(display (qo-pair-swapped-f))
(newline)

;; qo-pairs-with-strings
(display "qo-pairs-with-strings") (newline)
(define (qo-pairs-with-strings-f n)
  (let ((s 0))
    (for-each
     (lambda (p) (set! s (+ s (* (car p) (string-length (car (cdr p)))))))
     (list (list 1 "a") (list 2.5 "bc")))
    s))
(display (qo-pairs-with-strings-f 1))
(newline)

;; qo-pair-in-front
(display "qo-pair-in-front") (newline)
(define (qo-pair-in-front-f n)
  (let ((l (list (list 1 "a") (list 2 "bc"))))
    (set! l (cons (list 0.5 "def") l))
    (let ((s 0)) (for-each (lambda (p) (set! s (+ s (* (car p) (string-length (car (cdr p))))))) l) s)))
(display (qo-pair-in-front-f 1))
(newline)

;; qo-pairs-in-a-loop
(display "qo-pairs-in-a-loop") (newline)
(define (qo-pairs-in-a-loop-f n)
  (let loop ((i 0) (acc (list (list 0 0.5))))
    (if (= i n) (car (cdr (car acc))) (loop (+ i 1) (cons (list i (* i 1.5)) acc)))))
(display (qo-pairs-in-a-loop-f 4))
(newline)

;; qo-pairs-appended
(display "qo-pairs-appended") (newline)
(define (qo-pairs-appended-f n) (append (list (list 1 0.5)) (list (list 2 1.5) (list 3 2.5))))
(define (qo-pairs-appended-show)
  (for-each (lambda (p) (display (car p)) (display ":") (display (car (cdr p))) (display " ")) (qo-pairs-appended-f 1))
  (newline)
  0)
(qo-pairs-appended-show)

;; qo-pairs-by-recursion
(display "qo-pairs-by-recursion") (newline)
(define (qo-pairs-by-recursion-f l) (if (null? l) 0 (+ (* (car (car l)) (car (cdr (car l)))) (qo-pairs-by-recursion-f (cdr l)))))
(define (qo-pairs-by-recursion-show) (display (qo-pairs-by-recursion-f (list (list 1 0.5) (list 2 1.5)))) (newline) 0)
(qo-pairs-by-recursion-show)

;; qo-pair-by-cond
(display "qo-pair-by-cond") (newline)
(define (qo-pair-by-cond-f c) (cond ((= c 0) (list 1 "a")) ((= c 1) (list 2.5 "bcd")) (else (begin (display "e") (list 3 "z")))))
(define (qo-pair-by-cond-show) (do ((i 0 (+ i 1))) ((= i 3)) (let ((p (qo-pair-by-cond-f i))) (display (car p)) (display (car (cdr p))))) (newline) 0)
(qo-pair-by-cond-show)

;; qo-pair-chosen-handed-on
(display "qo-pair-chosen-handed-on") (newline)
(define (qo-pair-chosen-handed-on-g p) (string-append (car (cdr p)) (if (< (car p) 2) "<" ">")))
(define (qo-pair-chosen-handed-on-f c) (qo-pair-chosen-handed-on-g (if c (list 1 "a") (list 2.5 "bcd"))))
(define (qo-pair-chosen-handed-on-show) (display (qo-pair-chosen-handed-on-f #t)) (display (qo-pair-chosen-handed-on-f #f)) (newline) 0)
(qo-pair-chosen-handed-on-show)

;; qo-pairs-in-a-table
(display "qo-pairs-in-a-table") (newline)
(define (qo-pairs-in-a-table-f n)
  (let ((h (make-hash)))
    (hash-set! h "a" (list 1 "x"))
    (hash-set! h "b" (list 0.5 "yy"))
    (+ (car (hash-ref h "a")) (car (hash-ref h "b")) (string-length (car (cdr (hash-ref h "b")))))))
(display (qo-pairs-in-a-table-f 1))
(newline)

;; qo-pairs-in-a-vector
(display "qo-pairs-in-a-vector") (newline)
(define (qo-pairs-in-a-vector-f n)
  (let ((v (make-vector n (list 0 ""))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (list (* i 0.5) "ab")))
    (+ (car (vector-ref v 3)) (string-length (car (cdr (vector-ref v 2)))))))
(display (qo-pairs-in-a-vector-f 4))
(newline)

;; qo-pair-in-a-closure
(display "qo-pair-in-a-closure") (newline)
(define (qo-pair-in-a-closure-mk n) (let ((l (list n "a"))) (lambda (x) (set! l (list (+ x (car l)) "bcd")) (car l))))
(define (qo-pair-in-a-closure-show) (let ((g (qo-pair-in-a-closure-mk 1))) (g 0.5) (display (g 0.25)) (newline)) 0)
(qo-pair-in-a-closure-show)

;; qo-vector-and-number
(display "qo-vector-and-number") (newline)
(define (qo-vector-and-number-g l) (+ (vector-ref (car l) 0) (car (cdr l))))
(define (qo-vector-and-number-f n) (+ (qo-vector-and-number-g (list (vector 1 2) 7)) (qo-vector-and-number-g (list (vector 3 4) 0.5))))
(display (qo-vector-and-number-f 4))
(newline)

;; qo-pairs-by-map
(display "qo-pairs-by-map") (newline)
(define (qo-pairs-by-map-f n)
  (let ((l (list 1 2 3)))
    (let ((k (map (lambda (x) (list x (* x x))) l)))
      (let ((s 0)) (for-each (lambda (p) (set! s (+ s (* (car p) (car (cdr p)))))) k) s))))
(display (qo-pairs-by-map-f 4))
(newline)

;; qo-lists-of-three-lengths
(display "qo-lists-of-three-lengths") (newline)
(define (qo-lists-of-three-lengths-f n)
  (let ((l (list (list 1 2) (list 3 4 5) (list 0.5))))
    (let ((s 0)) (for-each (lambda (p) (for-each (lambda (x) (set! s (+ (* 2 s) x))) p)) l) s)))
(display (qo-lists-of-three-lengths-f 4))
(newline)

;; qo-strings-added
(display "qo-strings-added") (newline)
(define (qo-strings-added-f l) (if (null? l) 0 (+ (string-length (car l)) (qo-strings-added-f (cdr l)))))
(define (qo-strings-added-g s) (let ((l (list "ab" "cde"))) (set! l (cons "xx" l)) (set! l (append l (list s))) (qo-strings-added-f l)))
(display (qo-strings-added-g "wxyz"))
(newline)

;; qo-integer-and-real-vectors
(display "qo-integer-and-real-vectors") (newline)
(define (qo-integer-and-real-vectors-f)
  (let ((l (list (vector 1 2) (vector 3 4))))
    (let ((s 0)) (for-each (lambda (v) (set! s (+ s (vector-ref v 1)))) (cons (vector 0.5 1.5) l)) s)))
(display (qo-integer-and-real-vectors-f))
(newline)

;; qo-equal-pairs
(display "qo-equal-pairs") (newline)
(define (qo-equal-pairs-f) (let ((l (list 1 2.5))) (if (equal? l (list 1 2.5)) 1 0)))
(display (qo-equal-pairs-f))
(newline)

;; qo-quoted-pairs-gone-through
(display "qo-quoted-pairs-gone-through") (newline)
(define (qo-quoted-pairs-gone-through-f) (let ((s 0)) (for-each (lambda (p) (set! s (+ s (* (car p) (car (cdr p)))))) '((1 2) (3 4.5))) s))
(display (qo-quoted-pairs-gone-through-f))
(newline)

;; qo-quoted-symbols
(display "qo-quoted-symbols") (newline)
(define (qo-quoted-symbols-f k) (let ((n 0)) (for-each (lambda (s) (if (eq? s k) (set! n (+ n 1)))) '(a b a)) n))
(display (qo-quoted-symbols-f 'a))
(newline)

;; qo-quoted-at-the-top
(display "qo-quoted-at-the-top") (newline)
(define qo-quoted-at-the-top-tbl '(1/2 3/4 5))
(define (qo-quoted-at-the-top-f l) (if (null? l) 0 (+ (car l) (qo-quoted-at-the-top-f (cdr l)))))
(display (qo-quoted-at-the-top-f qo-quoted-at-the-top-tbl))
(newline)

;; qo-quoted-and-longer
(display "qo-quoted-and-longer") (newline)
(define (qo-quoted-and-longer-f) (let ((l '(1 2 3))) (set! l (cons 0.5 l)) (+ (car l) (cadr l) (caddr l))))
(display (qo-quoted-and-longer-f))
(newline)

;; qo-four-kinds-returned
(display "qo-four-kinds-returned") (newline)
(define (qo-four-kinds-returned-f x n) (let ((v (make-vector n x))) (vector-set! v 0 2.0) (list v (> x 1.0) "ok" n)))
(define (qo-four-kinds-returned-g n)
  (let ((r (qo-four-kinds-returned-f 1.5 n)))
    (if (list-ref r 1) (+ (vector-ref (list-ref r 0) 1) (string-length (list-ref r 2)) (list-ref r 3)) 0.0)))
(display (qo-four-kinds-returned-g 4))
(newline)

;; qo-two-numbers-returned
(display "qo-two-numbers-returned") (newline)
(define (qo-two-numbers-returned-minmax v n)
  (let loop ((i 1) (lo (vector-ref v 0)) (hi (vector-ref v 0)))
    (if (= i n) (list lo hi) (loop (+ i 1) (min lo (vector-ref v i)) (max hi (vector-ref v i))))))
(define (qo-two-numbers-returned-show) (let ((r (qo-two-numbers-returned-minmax (vector 3.5 1.25 7.0) 3))) (display (- (list-ref r 1) (list-ref r 0))) (newline)) 0)
(qo-two-numbers-returned-show)

;; qo-vector-and-count-returned
(display "qo-vector-and-count-returned") (newline)
(define (qo-vector-and-count-returned-split v n)
  (let ((a (make-vector n 0.0)) (k 0))
    (do ((i 0 (+ i 1)))
        ((= i n))
      (if (> (vector-ref v i) 1.0) (begin (vector-set! a k (vector-ref v i)) (set! k (+ k 1)))))
    (list a k)))
(define (qo-vector-and-count-returned-show)
  (let* ((r (qo-vector-and-count-returned-split (vector 3.5 0.25 7.0) 3)) (a (car r)) (k (cadr r)) (s 0))
    (do ((i 0 (+ i 1))) ((= i k)) (set! s (+ s (vector-ref a i))))
    (display s)
    (display " ")
    (display k)
    (newline))
  0)
(qo-vector-and-count-returned-show)

;; qo-vector-in-a-pair-written
(display "qo-vector-in-a-pair-written") (newline)
(define (qo-vector-in-a-pair-written-f n)
  (let ((a (make-vector n 0.0)) (k 0)) (let ((r (list a k))) (vector-set! (car r) 0 1.5) (+ k (vector-ref a 0)))))
(define (qo-vector-in-a-pair-written-show) (display (qo-vector-in-a-pair-written-f 3)) (newline) 0)
(qo-vector-in-a-pair-written-show)

;; qo-vector-of-a-pair-written
(display "qo-vector-of-a-pair-written") (newline)
(define (qo-vector-of-a-pair-written-f a k) (list a k))
(define (qo-vector-of-a-pair-written-show)
  (let* ((v (make-vector 3 0.5)) (r (qo-vector-of-a-pair-written-f v 2)))
    (vector-set! v 0 1.5)
    (display (+ (vector-ref (car r) 0) (cadr r)))
    (newline))
  0)
(qo-vector-of-a-pair-written-show)

;; qo-vector-string-vector-number
(display "qo-vector-string-vector-number") (newline)
(define (qo-vector-string-vector-number-f n) (let ((a (make-vector n 0.0)) (b (make-vector n 1)) (s "xy")) (list a s b 2.5)))
(define (qo-vector-string-vector-number-show)
  (let* ((r (qo-vector-string-vector-number-f 3)) (a (car r)) (s (cadr r)) (b (caddr r)))
    (vector-set! b 1 7)
    (display (+ (vector-ref a 0) (string-length s) (vector-ref b 1) (vector-ref (list-ref r 2) 1) (list-ref r 3)))
    (newline))
  0)
(qo-vector-string-vector-number-show)

;; qo-table-and-key
(display "qo-table-and-key") (newline)
(define (qo-table-and-key-f n) (let ((h (make-hash)) (k 3)) (hash-set! h k 2.5) (list h k)))
(define (qo-table-and-key-show)
  (let* ((r (qo-table-and-key-f 3)) (h (car r)) (k (cadr r)))
    (hash-set! h 4 1.5)
    (display (+ (hash-ref h k) (hash-ref (car r) 4)))
    (newline))
  0)
(qo-table-and-key-show)

;; qo-pair-from-step-to-step
(display "qo-pair-from-step-to-step") (newline)
(define (qo-pair-from-step-to-step-step st) (let ((v (car st)) (i (cadr st))) (vector-set! v i (+ 1.0 (vector-ref v i))) (list v (+ i 1))))
(define (qo-pair-from-step-to-step-show)
  (let loop ((k 0) (st (list (make-vector 4 0.0) 0)))
    (if (= k 3) (begin (display (+ (vector-ref (car st) 2) (cadr st))) (newline)) (loop (+ k 1) (qo-pair-from-step-to-step-step st))))
  0)
(qo-pair-from-step-to-step-show)

;; qo-list-and-function-chosen
(display "qo-list-and-function-chosen") (newline)
(define (qo-list-and-function-chosen-g n x)
  (let ((r (if (> n 2) (list (list 1 2.5 n) (lambda (y) (+ y x))) (list (list n 1 2) (lambda (y) (* y 3.0))))))
    (+ (+ (car (car r)) (cadr (car r))) ((cadr r) 1.0))))
(define (qo-list-and-function-chosen-show) (display (qo-list-and-function-chosen-g 3 1.5)) (newline) 0)
(qo-list-and-function-chosen-show)

;; qo-list-and-table-assigned
(display "qo-list-and-table-assigned") (newline)
(define (qo-list-and-table-assigned-g n x)
  (let ((r (list (list 1 2.5 n) (let ((h (make-hash))) (hash-set! h 1 x) h))) (s 0))
    (set! s (+ s (+ (car (car r)) (cadr (car r)))))
    (set! r (list (list n 1 2) (let ((h (make-hash))) (hash-set! h 1 4.0) h)))
    (+ s (+ (car (car r)) (cadr (car r))) (hash-ref (cadr r) 1))))
(define (qo-list-and-table-assigned-show) (display (qo-list-and-table-assigned-g 3 1.5)) (newline) 0)
(qo-list-and-table-assigned-show)

;; qo-symbol-and-number-in-a-table
(display "qo-symbol-and-number-in-a-table") (newline)
(define (qo-symbol-and-number-in-a-table-g n x)
  (let ((h (make-hash)))
    (hash-set! h 0 (list 'red x))
    (hash-set! h 1 (list 'blue (* x x)))
    (let ((r (hash-ref h 1))) (+ (if (eq? (car (hash-ref h 0)) 'red) 10 20) (* 2 (cadr r))))))
(define (qo-symbol-and-number-in-a-table-show) (display (qo-symbol-and-number-in-a-table-g 3 1.5)) (newline) 0)
(qo-symbol-and-number-in-a-table-show)

;; qo-vector-of-functions
(display "qo-vector-of-functions") (newline)
(define (qo-vector-of-functions-sq x) (* x x))
(define (qo-vector-of-functions-show)
  (let ((v (vector sqrt qo-vector-of-functions-sq)))
    (display ((vector-ref v 0) 4.0))
    (display " ")
    (display ((vector-ref v 1) 3.0))
    (newline))
  0)
(qo-vector-of-functions-show)

;; qo-table-of-symbols
(display "qo-table-of-symbols") (newline)
(define (qo-table-of-symbols-f k) (let ((h (make-hash))) (hash-set! h 1 'red) (hash-set! h 2 'blue) (if (eq? (hash-ref h k) 'red) 10 20)))
(display (qo-table-of-symbols-f 1))
(display (qo-table-of-symbols-f 2))
(newline)

;; qo-vector-of-lambdas
(display "qo-vector-of-lambdas") (newline)
(define (qo-vector-of-lambdas-f n)
  (let ((v (vector (lambda (x) (+ x 1)) (lambda (x) (* x 0.5))))) (+ ((vector-ref v 0) n) ((vector-ref v 1) n))))
(display (qo-vector-of-lambdas-f 3))
(newline)

;; qo-list-of-functions
(display "qo-list-of-functions") (newline)
(define (qo-list-of-functions-sum l) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s ((car l) 2.0))))))
(define (qo-list-of-functions-f n) (qo-list-of-functions-sum (list (lambda (x) (+ x n)) sqrt (lambda (x) (* x x)))))
(display (qo-list-of-functions-f 3))
(newline)

;; qo-functions-composed
(display "qo-functions-composed") (newline)
(define (qo-functions-composed-compose fs) (lambda (x) (let loop ((l fs) (y x)) (if (null? l) y (loop (cdr l) ((car l) y))))))
(display ((qo-functions-composed-compose (list (lambda (a) (+ a 1)) (lambda (a) (* a 0.5)))) 4))
(newline)

;; qo-counted-by-symbol
(display "qo-counted-by-symbol") (newline)
(define (qo-counted-by-symbol-count-in names k)
  (let ((h (make-hash))) (for-each (lambda (s) (hash-set! h s (+ 1 (hash-ref h s 0)))) names) (hash-ref h k)))
(display (qo-counted-by-symbol-count-in '(a b a c a) 'a))
(newline)

;; qo-symbols-of-two-lengths
(display "qo-symbols-of-two-lengths") (newline)
(define (qo-symbols-of-two-lengths-f c)
  (let ((l (if c (list 'a 'b) (list 'c 'd 'e))))
    (let loop ((l l) (n 0)) (if (null? l) n (loop (cdr l) (+ n (if (eq? (car l) 'd) 10 1)))))))
(display (qo-symbols-of-two-lengths-f #t))
(display " ")
(display (qo-symbols-of-two-lengths-f #f))
(newline)

;; qo-vector-of-symbols
(display "qo-vector-of-symbols") (newline)
(define (qo-vector-of-symbols-step s) (if (eq? s 'red) 'green (if (eq? s 'green) 'yellow 'red)))
(define (qo-vector-of-symbols-f n)
  (let ((v (make-vector 4 'red)))
    (do ((i 1 (+ i 1))) ((= i 4)) (vector-set! v i (qo-vector-of-symbols-step (vector-ref v (- i 1)))))
    (vector-ref v n)))
(display (qo-vector-of-symbols-f 2))
(newline)

;; qo-filled-by-a-loop
(display "qo-filled-by-a-loop") (newline)
(define (qo-filled-by-a-loop-f n)
  (let ((a (make-vector n 0.0)) (k 0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (* 0.5 i))) (list a (* 2 n))))
(define (qo-filled-by-a-loop-sum v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (qo-filled-by-a-loop-show)
  (let* ((r (qo-filled-by-a-loop-f 300)) (a (car r)))
    (display (qo-filled-by-a-loop-sum a 300))
    (display " ")
    (do ((i 0 (+ i 1))) ((= i 300)) (vector-set! a i (+ 1.0 (vector-ref a i))))
    (display (qo-filled-by-a-loop-sum (car r) 300))
    (display " ")
    (display (cadr r))
    (newline))
  0)
(qo-filled-by-a-loop-show)

;; qo-stepped-by-a-loop
(display "qo-stepped-by-a-loop") (newline)
(define (qo-stepped-by-a-loop-step st n)
  (let ((v (car st)) (c (cadr st)))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ c (vector-ref v i))))
    (list v (* 0.5 c))))
(define (qo-stepped-by-a-loop-sum v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (qo-stepped-by-a-loop-show)
  (let loop ((k 0) (st (list (make-vector 200 0.0) 1.0)))
    (if (= k 4)
      (begin (display (qo-stepped-by-a-loop-sum (car st) 200)) (display " ") (display (cadr st)) (newline))
      (loop (+ k 1) (qo-stepped-by-a-loop-step st 200))))
  0)
(qo-stepped-by-a-loop-show)

;; qo-pair-of-vectors-swapped
(display "qo-pair-of-vectors-swapped") (newline)
(define (qo-pair-of-vectors-swapped-smooth! a b n)
  (do ((i 1 (+ i 1))) ((= i (- n 1))) (vector-set! b i (* 0.5 (+ (vector-ref a (- i 1)) (vector-ref a (+ i 1)))))))
(define (qo-pair-of-vectors-swapped-f n rounds)
  (let ((a (make-vector n 1.0)) (b (make-vector n 1.0)))
    (vector-set! a 0 9.0)
    (vector-set! b 0 9.0)
    (let loop ((k 0) (st (list a b)))
      (if (= k rounds)
        (vector-ref (car st) 2)
        (begin (qo-pair-of-vectors-swapped-smooth! (car st) (cadr st) n) (loop (+ k 1) (list (cadr st) (car st))))))))
(display (qo-pair-of-vectors-swapped-f 50 1))
(display " ")
(display (qo-pair-of-vectors-swapped-f 50 2))
(display " ")
(display (qo-pair-of-vectors-swapped-f 50 5))
(newline)

;; qo-model-of-three-parts
(display "qo-model-of-three-parts") (newline)
(define (qo-model-of-three-parts-model p)
  (let ((w (make-vector p 0.0))) (do ((j 0 (+ j 1))) ((= j p)) (vector-set! w j (+ 1.0 j))) (list w 0.25 p)))
(define (qo-model-of-three-parts-predict m x n)
  (let ((w (car m)) (b (cadr m)) (p (caddr m)) (y (make-vector n 0.0)))
    (do ((i 0 (+ i 1)))
        ((= i n))
      (let ((s b))
        (do ((j 0 (+ j 1))) ((= j p)) (set! s (+ s (* (vector-ref w j) (vector-ref x (+ (* i p) j))))))
        (vector-set! y i s)))
    y))
(define (qo-model-of-three-parts-show)
  (let* ((x (make-vector 400 0.5)) (y (qo-model-of-three-parts-predict (qo-model-of-three-parts-model 4) x 100)))
    (display (vector-ref y 0))
    (display " ")
    (display (vector-ref y 99))
    (newline))
  0)
(qo-model-of-three-parts-show)

;; qo-vector-from-a-closure
(display "qo-vector-from-a-closure") (newline)
(define (qo-vector-from-a-closure-f n)
  (let ((g (lambda () (make-vector n 2))) (m (make-vector 2 (make-vector n 0.5))))
    (vector-set! m 1 (g))
    (vector-set! (vector-ref m 1) 0 0.25)
    (+ (vector-ref (vector-ref m 1) 0) (vector-ref (g) 1))))
(define (qo-vector-from-a-closure-show) (display (qo-vector-from-a-closure-f 3)) (newline) 0)
(qo-vector-from-a-closure-show)

;; qo-vector-from-a-closure-in-a-table
(display "qo-vector-from-a-closure-in-a-table") (newline)
(define (qo-vector-from-a-closure-in-a-table-f n)
  (let ((g (lambda (k) (let ((v (make-vector n 1))) (vector-set! v k 3) v))) (h (make-hash)))
    (hash-set! h 0 (make-vector n 0.5))
    (hash-set! h 1 (g 1))
    (vector-set! (hash-ref h 1) 0 0.75)
    (+ (vector-ref (hash-ref h 1) 0) (vector-ref (g 2) 2) (vector-ref (hash-ref h 1) 1))))
(define (qo-vector-from-a-closure-in-a-table-show) (display (qo-vector-from-a-closure-in-a-table-f 3)) (newline) 0)
(qo-vector-from-a-closure-in-a-table-show)

;; qo-vector-that-a-closure-replaces
(display "qo-vector-that-a-closure-replaces") (newline)
(define (qo-vector-that-a-closure-replaces-f b n)
  (let ((v b))
    (let ((g (lambda (x) (set! v (make-vector n x)) 0)))
      (let ((s (vector-ref v 0))) (g 2.0) (+ s (* 10 (vector-ref v 0)))))))
(define (qo-vector-that-a-closure-replaces-show)
  (let ((a (make-vector 3 0.25)) (b (make-vector 4 2.5))) (display (qo-vector-that-a-closure-replaces-f a 3)) (display " ") (display (qo-vector-that-a-closure-replaces-f b 4)))
  (newline)
  0)
(qo-vector-that-a-closure-replaces-show)

;; qo-cons-onto-a-parameter
(display "qo-cons-onto-a-parameter") (newline)
(define (qo-cons-onto-a-parameter-show l) (let ((s 0.0)) (for-each (lambda (e) (set! s (+ (* 10.0 s) e))) l) s))
(define (qo-cons-onto-a-parameter-longer l n) (cons n l))
(define (qo-cons-onto-a-parameter-f l n) (let ((k (cons n l)) (m (vector (cons 1 l) (cons 2 l))) (h (make-hash))) (hash-set! h 1 (cons 3 l)) (+ (qo-cons-onto-a-parameter-show (cons n l)) (qo-cons-onto-a-parameter-show k) (qo-cons-onto-a-parameter-show (qo-cons-onto-a-parameter-longer l n)) (qo-cons-onto-a-parameter-show (vector-ref m 1)) (qo-cons-onto-a-parameter-show (hash-ref h 1)))))
(define (qo-cons-onto-a-parameter-run) (display (qo-cons-onto-a-parameter-f (list 4 5 6) 3)) (display " ") (display (qo-cons-onto-a-parameter-f (list 1 2) 9)) (newline) 0)
(qo-cons-onto-a-parameter-run)

;; qo-functions-by-name
(display "qo-functions-by-name") (newline)
(define (qo-functions-by-name-half x) (* 0.5 x))
(define (qo-functions-by-name-neg x) (- 0.0 x))
(define (qo-functions-by-name-f n x) (let ((v (vector qo-functions-by-name-half qo-functions-by-name-neg)) (w (vector (if (> n 2) qo-functions-by-name-neg qo-functions-by-name-half) qo-functions-by-name-half)) (t (list qo-functions-by-name-half n)) (l (list qo-functions-by-name-neg qo-functions-by-name-neg))) (set! l (cons qo-functions-by-name-half l)) (+ ((vector-ref v 0) x) (* 10.0 ((vector-ref w 0) x)) ((car t) (cadr t)) (* 100.0 ((car l) x)) ((cadr l) x))))
(define (qo-functions-by-name-run) (display (qo-functions-by-name-f 3 2.5)) (display " ") (display (qo-functions-by-name-f 1 7.0)) (newline) 0)
(qo-functions-by-name-run)
