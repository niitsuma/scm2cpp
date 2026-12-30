;; Small programs, one form each: streams, (cons a (delay rest)) and (cons a (lambda () rest)): with an end, with vectors that change later, of vectors that are written, kept in other things.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qt-end: one that ends in the empty list
(display "qt-end") (newline)
(define (qt-end-upto a b) (if (> a b) '() (cons a (delay (qt-end-upto (+ a 1) b)))))
(define (qt-end-len s) (if (null? s) 0 (+ 1 (qt-end-len (force (cdr s))))))
(define (qt-end-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-end-show (force (cdr s)) (- n 1)))))
(define (qt-end-run) (qt-end-show (qt-end-upto 1 3) 9) (qt-end-show (qt-end-upto 1 9) 2) (qt-end-show (qt-end-upto 2 1) 9) (display (qt-end-len (qt-end-upto 1 5))) (display (if (pair? (qt-end-upto 1 0)) 1 0)) (newline) 0)
(qt-end-run)

;; qt-end-lambda: ... its rest a lambda
(display "qt-end-lambda") (newline)
(define (qt-end-lambda-upto a b) (if (> a b) '() (cons (+ a 0.5) (lambda () (qt-end-lambda-upto (+ a 1) b)))))
(define (qt-end-lambda-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-end-lambda-show ((cdr s)) (- n 1)))))
(define (qt-end-lambda-run) (qt-end-lambda-show (qt-end-lambda-upto 1 3) 9) (qt-end-lambda-show (qt-end-lambda-upto 2 1) 9) (let ((s '())) (display (if (null? s) 1 0)) (set! s (qt-end-lambda-upto 1 2)) (set! s ((cdr s))) (qt-end-lambda-show s 9)) (newline) 0)
(qt-end-lambda-run)

;; qt-vector-changes: what is read of a vector is read when the rest is asked for
(display "qt-vector-changes") (newline)
(define (qt-vector-changes-walk v i) (cons (vector-ref v i) (lambda () (qt-vector-changes-walk v (modulo (+ i 1) (vector-length v))))))
(define (qt-vector-changes-walk2 v i) (if (= i (vector-length v)) '() (cons (vector-ref v i) (delay (qt-vector-changes-walk2 v (+ i 1))))))
(define (qt-vector-changes-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-vector-changes-show ((cdr s)) (- n 1)))))
(define (qt-vector-changes-show2 s) (if (null? s) (display "| ") (begin (display (car s)) (display " ") (qt-vector-changes-show2 (force (cdr s))))))
(define (qt-vector-changes-run) (let* ((v (vector 1.5 2.5 3.5)) (s (qt-vector-changes-walk v 0)) (t (qt-vector-changes-walk2 v 0))) (vector-set! v 2 9.25) (vector-set! v 0 8.25) (qt-vector-changes-show s 5) (vector-set! v 1 7.25) (qt-vector-changes-show2 t)) (newline) 0)
(qt-vector-changes-run)

;; qt-vector-is-gone: the vector is one of the function that made the stream
(display "qt-vector-is-gone") (newline)
(define (qt-vector-is-gone-walk v i) (if (= i (vector-length v)) '() (cons (vector-ref v i) (delay (qt-vector-is-gone-walk v (+ i 1))))))
(define (qt-vector-is-gone-made n) (let ((v (make-vector n 1.5))) (vector-set! v 1 2.5) (qt-vector-is-gone-walk v 0)))
(define (qt-vector-is-gone-made2 n) (let ((v (make-vector n 0.5))) (cons (vector-ref v 0) (lambda () (vector-set! v 1 (* 1.25 n)) (cons (vector-ref v 1) (lambda () '()))))))
(define (qt-vector-is-gone-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-vector-is-gone-show (force (cdr s)) (- n 1)))))
(define (qt-vector-is-gone-show2 s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-vector-is-gone-show2 ((cdr s)) (- n 1)))))
(define (qt-vector-is-gone-run) (qt-vector-is-gone-show (qt-vector-is-gone-made 4) 9) (qt-vector-is-gone-show2 (qt-vector-is-gone-made2 3) 9) (newline) 0)
(qt-vector-is-gone-run)

;; qt-list-changes: a list and a table that the rest reads
(display "qt-list-changes") (newline)
(define (qt-list-changes-f) (let* ((l (list 1 2)) (h (make-hash)) (s (cons 0 (delay (cons (car l) (delay (cons (hash-ref h 1) (delay '())))))))) (hash-set! h 1 5) (set! l (cons 9 l)) s))
(define (qt-list-changes-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-list-changes-show (force (cdr s)) (- n 1)))))
(define (qt-list-changes-run) (qt-list-changes-show (qt-list-changes-f) 9) (newline) 0)
(qt-list-changes-run)

;; qt-statements: a rest with a let, statements, a loop, a choice
(display "qt-statements") (newline)
(define (qt-statements-geo a r) (cons a (lambda () (let ((b (* a r))) (qt-statements-geo b r)))))
(define (qt-statements-noisy a) (cons a (delay (begin (display "!") (qt-statements-noisy (+ a 1))))))
(define (qt-statements-prime? n) (let loop ((d 2)) (cond ((> (* d d) n) #t) ((= 0 (modulo n d)) #f) (else (loop (+ d 1))))))
(define (qt-statements-primes a) (cons a (lambda () (let loop ((b (+ a 1))) (if (qt-statements-prime? b) (qt-statements-primes b) (loop (+ b 1)))))))
(define (qt-statements-down a) (cons a (delay (if (= a 0) '() (qt-statements-down (- a 1))))))
(define (qt-statements-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-statements-show ((cdr s)) (- n 1)))))
(define (qt-statements-show2 s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-statements-show2 (force (cdr s)) (- n 1)))))
(define (qt-statements-run) (qt-statements-show (qt-statements-geo 1.5 2.5) 3) (qt-statements-show2 (qt-statements-noisy 1) 3) (qt-statements-show (qt-statements-primes 2) 6) (qt-statements-show2 (qt-statements-down 2) 9) (newline) 0)
(qt-statements-run)

;; qt-element-of-integers: a head that is an element of a vector of integers
(display "qt-element-of-integers") (newline)
(define (qt-element-of-integers-from a) (cons a (lambda () (qt-element-of-integers-from (+ a 1)))))
(define (qt-element-of-integers-run) (let* ((v (vector 1 2 3)) (s (cons (vector-ref v 0) (lambda () (qt-element-of-integers-from (vector-ref v 1)))))) (vector-set! v 1 7) (display (car s)) (display (car ((cdr s))))) (newline) 0)
(qt-element-of-integers-run)

;; qt-names-itself: streams of the top level whose rest is the stream
(display "qt-names-itself") (newline)
(define qt-names-itself-ones (cons 1 (lambda () qt-names-itself-ones)))
(define (qt-names-itself-add s t) (cons (+ (car s) (car t)) (lambda () (qt-names-itself-add ((cdr s)) ((cdr t))))))
(define qt-names-itself-ints (cons 1 (lambda () (qt-names-itself-add qt-names-itself-ones qt-names-itself-ints))))
(define (qt-names-itself-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-names-itself-show ((cdr s)) (- n 1)))))
(define (qt-names-itself-run) (qt-names-itself-show qt-names-itself-ones 3) (qt-names-itself-show qt-names-itself-ints 5) (newline) 0)
(qt-names-itself-run)

;; qt-worked-out-once: the rest of a delay is worked out once, that of a lambda each time
(display "qt-worked-out-once") (newline)
(define qt-worked-out-once-c 0)
(define (qt-worked-out-once-once a) (if (> a 3) '() (cons a (delay (begin (set! qt-worked-out-once-c (+ qt-worked-out-once-c 1)) (qt-worked-out-once-once (+ a 1)))))))
(define (qt-worked-out-once-each a) (if (> a 3) '() (cons a (lambda () (set! qt-worked-out-once-c (+ qt-worked-out-once-c 1)) (qt-worked-out-once-each (+ a 1))))))
(define (qt-worked-out-once-len s) (if (null? s) 0 (+ 1 (qt-worked-out-once-len (force (cdr s))))))
(define (qt-worked-out-once-len2 s) (if (null? s) 0 (+ 1 (qt-worked-out-once-len2 ((cdr s))))))
(define (qt-worked-out-once-run) (let ((s (qt-worked-out-once-once 1)) (t (qt-worked-out-once-each 1))) (display (qt-worked-out-once-len s)) (display (qt-worked-out-once-len s)) (display qt-worked-out-once-c) (display (qt-worked-out-once-len2 t)) (display (qt-worked-out-once-len2 t)) (display qt-worked-out-once-c)) (newline) 0)
(qt-worked-out-once-run)

;; qt-of-vectors: a vector of the stream is written by its name, or through the stream
(display "qt-of-vectors") (newline)
(define (qt-of-vectors-rows a) (cons (vector a (+ a 0.5)) (lambda () (qt-of-vectors-rows (+ a 1)))))
(define (qt-of-vectors-both v w) (cons v (lambda () (cons w (lambda () '())))))
(define (qt-of-vectors-run) (let* ((s (qt-of-vectors-rows 1)) (v (car s))) (vector-set! v 0 9) (display (vector-ref (car s) 0)) (display (vector-ref (car ((cdr s))) 1))) (let* ((v (vector 1.5 2.5)) (w (vector 3.5 4.5)) (s (qt-of-vectors-both v w))) (vector-set! w 0 7.25) (vector-set! (car s) 1 8.25) (display " ") (display (vector-ref v 1)) (display " ") (display (vector-ref (car ((cdr s))) 0))) (newline) 0)
(qt-of-vectors-run)

;; qt-of-vectors-once: ... of one whose rest is worked out once
(display "qt-of-vectors-once") (newline)
(define (qt-of-vectors-once-rows a) (cons (vector a (+ a 0.5)) (delay (qt-of-vectors-once-rows (+ a 1)))))
(define (qt-of-vectors-once-second s) (car (force (cdr s))))
(define (qt-of-vectors-once-run) (let* ((s (qt-of-vectors-once-rows 1)) (v (qt-of-vectors-once-second s))) (vector-set! v 0 9) (vector-set! (car s) 1 7.25) (display (vector-ref (qt-of-vectors-once-second s) 0)) (display (vector-ref (car s) 1))) (newline) 0)
(qt-of-vectors-once-run)

;; qt-filter: a function that is a value in the rest
(display "qt-filter") (newline)
(define (qt-filter-from a) (cons a (delay (qt-filter-from (+ a 1)))))
(define (qt-filter-keep f s) (if (f (car s)) (cons (car s) (delay (qt-filter-keep f (force (cdr s))))) (qt-filter-keep f (force (cdr s)))))
(define (qt-filter-sieve s) (cons (car s) (delay (qt-filter-sieve (qt-filter-keep (lambda (x) (not (= 0 (modulo x (car s))))) (force (cdr s)))))))
(define (qt-filter-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-filter-show (force (cdr s)) (- n 1)))))
(define (qt-filter-run) (let ((k 3)) (qt-filter-show (qt-filter-keep (lambda (x) (= 1 (modulo x k))) (qt-filter-from 1)) 3)) (qt-filter-show (qt-filter-sieve (qt-filter-from 2)) 7) (newline) 0)
(qt-filter-run)

;; qt-merge: two streams, one ends before the other
(display "qt-merge") (newline)
(define (qt-merge-upto a b k) (if (> a b) '() (cons a (delay (qt-merge-upto (+ a k) b k)))))
(define (qt-merge-merge s t) (cond ((null? s) t) ((null? t) s) ((< (car s) (car t)) (cons (car s) (delay (qt-merge-merge (force (cdr s)) t)))) (else (cons (car t) (delay (qt-merge-merge s (force (cdr t))))))))
(define (qt-merge-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-merge-show (force (cdr s)) (- n 1)))))
(define (qt-merge-run) (qt-merge-show (qt-merge-merge (qt-merge-upto 1 20 5) (qt-merge-upto 2 9 2)) 20) (qt-merge-show (qt-merge-merge '() (qt-merge-upto 1 3 1)) 9) (qt-merge-show (qt-merge-merge (qt-merge-upto 1 3 1) '()) 9) (newline) 0)
(qt-merge-run)

;; qt-kept: in a variable that is assigned, a vector, a table, a list
(display "qt-kept") (newline)
(define (qt-kept-from a) (cons a (lambda () (qt-kept-from (+ a 1)))))
(define (qt-kept-run) (let ((s (qt-kept-from 3))) (do ((i 0 (+ i 1))) ((= i 3)) (display (car s)) (set! s ((cdr s))))) (display " ") (let ((v (vector (qt-kept-from 1) (qt-kept-from 10)))) (vector-set! v 0 ((cdr (vector-ref v 0)))) (display (car (vector-ref v 0))) (display (car (vector-ref v 1)))) (display " ") (let ((h (make-hash))) (hash-set! h 1 (qt-kept-from 5)) (hash-set! h 2 ((cdr (hash-ref h 1)))) (display (car (hash-ref h 1))) (display (car (hash-ref h 2)))) (display " ") (for-each (lambda (s) (display (car ((cdr s))))) (list (qt-kept-from 1) (qt-kept-from 20))) (newline) 0)
(qt-kept-run)

;; qt-next: a closure that takes the next element each time
(display "qt-next") (newline)
(define (qt-next-from a) (cons a (delay (qt-next-from (+ a 1)))))
(define (qt-next-taker s) (lambda () (let ((x (car s))) (set! s (force (cdr s))) x)))
(define (qt-next-run) (let ((next! (qt-next-taker (qt-next-from 4)))) (display (next!)) (display (next!)) (display (+ (next!) 10))) (newline) 0)
(qt-next-run)

;; qt-to-and-from-lists: a list made of a stream, a stream of a list
(display "qt-to-and-from-lists") (newline)
(define (qt-to-and-from-lists-l->s l) (if (null? l) '() (cons (car l) (delay (qt-to-and-from-lists-l->s (cdr l))))))
(define (qt-to-and-from-lists-s->l s) (if (null? s) '() (cons (car s) (qt-to-and-from-lists-s->l (force (cdr s))))))
(define (qt-to-and-from-lists-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qt-to-and-from-lists-show (force (cdr s)) (- n 1)))))
(define (qt-to-and-from-lists-run) (qt-to-and-from-lists-show (qt-to-and-from-lists-l->s (list 1.5 2.5 3.5)) 9) (for-each (lambda (x) (display x) (display " ")) (qt-to-and-from-lists-s->l (qt-to-and-from-lists-l->s (cons 4 (cons 5 '()))))) (newline) 0)
(qt-to-and-from-lists-run)

;; qt-strings: of strings, of lists, of symbols
(display "qt-strings") (newline)
(define (qt-strings-names a) (if (> a 9) '() (cons (number->string (* a a)) (delay (qt-strings-names (+ a 3))))))
(define (qt-strings-starts a) (cons (list a (+ a 1)) (lambda () (qt-strings-starts (+ a 1)))))
(define (qt-strings-signs a) (cons (if (even? a) 'even 'odd) (delay (qt-strings-signs (+ a 1)))))
(define (qt-strings-lens s) (if (null? s) 0 (+ (string-length (car s)) (qt-strings-lens (force (cdr s))))))
(define (qt-strings-run) (display (qt-strings-lens (qt-strings-names 1))) (display (car (qt-strings-names 4))) (let ((s ((cdr (qt-strings-starts 5))))) (display " ") (display (cadr (car s)))) (display (if (eq? (car (force (cdr (qt-strings-signs 2)))) 'odd) 1 0)) (newline) 0)
(qt-strings-run)

;; qt-not-called: functions on streams that nothing calls: the callers say what the elements are
(display "qt-not-called") (newline)
(define (qt-not-called-from a) (cons a (delay (qt-not-called-from (+ a 1)))))
(define (qt-not-called-evens s) (cons (car s) (delay (qt-not-called-evens (force (cdr (force (cdr s))))))))
(define (qt-not-called-doubles a) (cons a (lambda () (qt-not-called-doubles (* 2 a)))))
(define (qt-not-called-run) (display 1) (newline) 0)
(qt-not-called-run)

;; qt-elements-unread: streams of vectors, of integers and of reals, of which nobody reads an element
(display "qt-elements-unread") (newline)
(define (qt-elements-unread-from v) (cons v (delay (qt-elements-unread-from (vector (+ 1.0 (vector-ref v 0)) (vector-ref v 1) 0.25)))))
(define (qt-elements-unread-f s) 0)
(define (qt-elements-unread-g s) 1)
(define (qt-elements-unread-run) (display (qt-elements-unread-f (qt-elements-unread-from (vector 2 1 1.5)))) (display (qt-elements-unread-g (qt-elements-unread-from (vector 1 1 2)))) (newline) 0)
(qt-elements-unread-run)

;; qt-made-on-the-spot: a vector of integers for one of reals, made where a function's body is put
(display "qt-made-on-the-spot") (newline)
(define (qt-made-on-the-spot-from v) (cons v (lambda () (qt-made-on-the-spot-from (vector (+ 1.0 (vector-ref v 0)) (vector-ref v 1))))))
(define (qt-made-on-the-spot-f v k) (qt-made-on-the-spot-from v))
(define (qt-made-on-the-spot-run) (display (vector-ref (car (qt-made-on-the-spot-f (vector 2 3) 8)) 1)) (display " ") (display (vector-ref (car ((cdr (qt-made-on-the-spot-f (vector 1.5 2.5) 8)))) 0)) (newline) 0)
(qt-made-on-the-spot-run)

;; qt-names-in-the-rest: names bound in the expression for the rest
(display "qt-names-in-the-rest") (newline)
(define (qt-names-in-the-rest-f x) (cons 6 (delay (cons (let ((y 2)) (+ x y)) (delay '())))))
(define (qt-names-in-the-rest-g x) (cons 6 (lambda () (cons (let ((y (* 2 x))) (let ((z (+ y 1))) (+ x z))) (lambda () (qt-names-in-the-rest-f x))))))
(define (qt-names-in-the-rest-run) (display (car (force (cdr (qt-names-in-the-rest-f 8))))) (display " ") (display (car ((cdr (qt-names-in-the-rest-g 8))))) (display " ") (display (car (force (cdr ((cdr ((cdr (qt-names-in-the-rest-g 9))))))))) (newline) 0)
(qt-names-in-the-rest-run)

;; qt-same-vector: one vector is the head of each rest, a vector made for the call
(display "qt-same-vector") (newline)
(define (qt-same-vector-one l) (if (null? l) (vector 0.5 0.25) (car l)))
(define (qt-same-vector-steps a) (define (go v k) (cons v (lambda () (go v (+ k 1))))) (go (qt-same-vector-one (list (vector a 2.5))) 0))
(define (qt-same-vector-again v) (cons v (delay (qt-same-vector-again v))))
(define (qt-same-vector-third s) (car ((cdr ((cdr s))))))
(define (qt-same-vector-run) (let ((s (qt-same-vector-steps 1.5))) (display (vector-ref (qt-same-vector-third s) 0)) (vector-set! (car s) 1 7.25) (display (vector-ref (qt-same-vector-third s) 1))) (display " ") (let ((s (qt-same-vector-again (qt-same-vector-one '())))) (display (vector-ref (car (force (cdr (force (cdr s))))) 1))) (newline) 0)
(qt-same-vector-run)
