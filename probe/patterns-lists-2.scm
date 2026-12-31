;; Small programs, one form each: a list whose length is asked, that is turned round, that has one value many times over, or that a test chooses between lists of several types.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qx-length: the length of a literal, of the empty list, of what other operations give
(display "qx-length") (newline)
(define (qx-length-say x) (display x) (display " "))
(define (qx-length-f l) (qx-length-say (length l)) (qx-length-say (length (cdr l))) (qx-length-say (length (append l l))) (qx-length-say (length (cons 1.5 l))) (qx-length-say (length (map (lambda (x) (* 2 x)) l))) (qx-length-say (length (list-tail l 2))))
(define (qx-length-run) (qx-length-say (length (list 1 2 3))) (qx-length-say (length '())) (qx-length-f (list 1.5 2.5 3.5)) (qx-length-say (length (list (list 1 2) (list 3)))) (qx-length-say (length (list "a" "b"))) (newline) 0)
(qx-length-run)

;; qx-length-at-work: as a size, an index, an end, a divisor, in a test
(display "qx-length-at-work") (newline)
(define (qx-length-at-work-say x) (display x) (display " "))
(define (qx-length-at-work-mean l) (/ (qx-length-at-work-apply-sum l) (length l)))
(define (qx-length-at-work-apply-sum l) (if (null? l) 0.0 (+ (car l) (qx-length-at-work-apply-sum (cdr l)))))
(define (qx-length-at-work-as-vector l) (let ((v (make-vector (length l) 0.0))) (do ((i 0 (+ i 1)) (r l (cdr r))) ((= i (length l)) v) (vector-set! v i (car r)))))
(define (qx-length-at-work-last l) (list-ref l (- (length l) 1)))
(define (qx-length-at-work-long? l) (and (> (length l) 2) (< (length l) 9)))
(define (qx-length-at-work-run) (let ((l (list 1.5 2.5 5.0))) (qx-length-at-work-say (qx-length-at-work-mean l)) (qx-length-at-work-say (vector-ref (qx-length-at-work-as-vector l) 2)) (qx-length-at-work-say (vector-length (qx-length-at-work-as-vector l))) (qx-length-at-work-say (qx-length-at-work-last l)) (qx-length-at-work-say (if (qx-length-at-work-long? l) 1 0)) (qx-length-at-work-say (if (qx-length-at-work-long? (cdr l)) 1 0)) (qx-length-at-work-say (/ 1.0 (length l))) (qx-length-at-work-say (quotient 7 (length l)))) (newline) 0)
(qx-length-at-work-run)

;; qx-or: the value of an or
(display "qx-or") (newline)
(define qx-or-h (make-hash))
(define (qx-or-say x) (display x) (display " "))
(define (qx-or-f c l) (or (and c (length l)) 0))
(define (qx-or-g c) (or (and c (hash-count qx-or-h)) 7))
(define (qx-or-run) (hash-set! qx-or-h 1 2.5) (qx-or-say (qx-or-f #t (list 1 2 3))) (qx-or-say (qx-or-f #f (list 1 2 3))) (qx-or-say (qx-or-g #t)) (qx-or-say (qx-or-g #f)) (newline) 0)
(qx-or-run)

;; qx-reverse: turned round: integers, reals, strings, characters, the empty list
(display "qx-reverse") (newline)
(define (qx-reverse-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qx-reverse-run) (qx-reverse-show (reverse (list 1 2 3))) (qx-reverse-show (reverse (list 1.5 2 3))) (for-each display (reverse (list "a" "b" "c"))) (for-each display (reverse (list #\x #\y))) (qx-reverse-show (reverse '())) (qx-reverse-show (append (reverse '()) (list 2))) (qx-reverse-show (cons 7 (reverse (cdr (list 1 2 3))))) (newline) 0)
(qx-reverse-run)

;; qx-taken-from: an element of the turned list at once
(display "qx-taken-from") (newline)
(define (qx-taken-from-say x) (display x) (display " "))
(define (qx-taken-from-last l) (car (reverse l)))
(define (qx-taken-from-but-last l) (reverse (cdr (reverse l))))
(define (qx-taken-from-run) (qx-taken-from-say (qx-taken-from-last (list 1 2 3))) (qx-taken-from-say (qx-taken-from-last (cdr (list 1 2 3)))) (qx-taken-from-say (length (qx-taken-from-but-last (list 1 2 3)))) (qx-taken-from-say (qx-taken-from-last (qx-taken-from-but-last (list 1 2 3)))) (qx-taken-from-say (cadr (reverse (list 1.5 2.5 3.5)))) (qx-taken-from-say (list-ref (reverse (list 1.5 2.5 3.5)) 2)) (newline) 0)
(qx-taken-from-run)

;; qx-accumulated: what a loop has put in front of each other
(display "qx-accumulated") (newline)
(define (qx-accumulated-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qx-accumulated-squares n) (let loop ((i 0) (acc '())) (if (= i n) (reverse acc) (loop (+ i 1) (cons (* i i) acc)))))
(define (qx-accumulated-keep p l) (let loop ((l l) (acc '())) (cond ((null? l) (reverse acc)) ((p (car l)) (loop (cdr l) (cons (car l) acc))) (else (loop (cdr l) acc)))))
(define (qx-accumulated-digits n) (let ((acc '())) (do ((n n (quotient n 10))) ((= n 0) (reverse acc)) (set! acc (cons (remainder n 10) acc)))))
(define (qx-accumulated-run) (qx-accumulated-show (qx-accumulated-squares 6)) (qx-accumulated-show (qx-accumulated-keep even? (qx-accumulated-squares 7))) (qx-accumulated-show (qx-accumulated-digits 9012)) (display (length (qx-accumulated-keep odd? (qx-accumulated-squares 10)))) (newline) 0)
(qx-accumulated-run)

;; qx-palindrome: compared with itself
(display "qx-palindrome") (newline)
(define (qx-palindrome-same? l) (equal? l (reverse l)))
(define (qx-palindrome-run) (display (if (qx-palindrome-same? (list 1 2 1)) 1 0)) (display (if (qx-palindrome-same? (list 1 2)) 1 0)) (display (if (equal? (reverse (list 1.0 2.0)) (list 2.0 1.0)) 1 0)) (newline) 0)
(qx-palindrome-run)

;; qx-its-vectors: the vectors of the turned list are the first one's: written by a name, by either list
(display "qx-its-vectors") (newline)
(define (qx-its-vectors-say x) (display x) (display " "))
(define (qx-its-vectors-f v w) (let* ((l (list v w)) (r (reverse l))) (vector-set! v 0 9.5) (vector-set! (car r) 1 8.5) (vector-set! (list-ref l 0) 1 7.5) (qx-its-vectors-say (vector-ref (cadr r) 0)) (qx-its-vectors-say (vector-ref w 1)) (qx-its-vectors-say (vector-ref v 1)) (qx-its-vectors-say (vector-ref (cadr r) 1))))
(define (qx-its-vectors-run) (let ((v (vector 1.5 2.5)) (w (vector 3.5 4.5))) (qx-its-vectors-f v w) (qx-its-vectors-say (vector-ref v 0)) (qx-its-vectors-say (vector-ref w 1))) (newline) 0)
(qx-its-vectors-run)

;; qx-given-back: the last vector of a list, which a function gives and its caller writes
(display "qx-given-back") (newline)
(define (qx-given-back-say x) (display x) (display " "))
(define (qx-given-back-last l) (car (reverse l)))
(define (qx-given-back-turned l) (reverse l))
(define (qx-given-back-run) (let* ((v (vector 1.5 2.5)) (l (list (vector 3.5 4.5) v))) (vector-set! (qx-given-back-last l) 0 9.5) (qx-given-back-say (vector-ref v 0)) (vector-set! (car (qx-given-back-turned (cons v l))) 1 8.5) (qx-given-back-say (vector-ref v 1)) (qx-given-back-say (vector-ref (qx-given-back-last (list-tail l 1)) 1))) (newline) 0)
(qx-given-back-run)

;; qx-replaced: a vector of it that an array is given another one for; a variable that is given it turned
(display "qx-replaced") (newline)
(define qx-replaced-m (vector (vector 1.5 2.5) (vector 3.5 4.5)))
(define qx-replaced-l (list (vector 1.5 2.5) (vector 3.5 4.5)))
(define (qx-replaced-say x) (display x) (display " "))
(define (qx-replaced-put!) (vector-set! qx-replaced-m 0 (vector 0.5 0.25)) 0)
(define (qx-replaced-turn!) (set! qx-replaced-l (reverse qx-replaced-l)) 0)
(define (qx-replaced-run) (let ((r (reverse (list (vector-ref qx-replaced-m 0) (vector-ref qx-replaced-m 1))))) (qx-replaced-put!) (qx-replaced-say (vector-ref (cadr r) 0)) (vector-set! (car r) 0 7.5) (qx-replaced-say (vector-ref (vector-ref qx-replaced-m 1) 0)) (qx-replaced-say (vector-ref (vector-ref qx-replaced-m 0) 0))) (let ((x (car qx-replaced-l))) (qx-replaced-turn!) (vector-set! x 0 6.5) (qx-replaced-say (vector-ref (car (reverse qx-replaced-l)) 0)) (qx-replaced-say (vector-ref (car qx-replaced-l) 0)) (qx-replaced-turn!) (qx-replaced-say (vector-ref (car qx-replaced-l) 0))) (newline) 0)
(qx-replaced-run)

;; qx-while-gone-through: a list that is given another value while its length and its elements are asked
(display "qx-while-gone-through") (newline)
(define qx-while-gone-through-l (list 1 2 3))
(define (qx-while-gone-through-say x) (display x) (display " "))
(define (qx-while-gone-through-grow!) (set! qx-while-gone-through-l (cons 9 qx-while-gone-through-l)) 10)
(define (qx-while-gone-through-run) (qx-while-gone-through-say (+ (length qx-while-gone-through-l) (qx-while-gone-through-grow!) (length qx-while-gone-through-l))) (qx-while-gone-through-say (+ (car (reverse qx-while-gone-through-l)) (* 100 (length qx-while-gone-through-l)))) (qx-while-gone-through-say (list-ref (reverse qx-while-gone-through-l) (- (qx-while-gone-through-grow!) 7))) (for-each (lambda (x) (set! qx-while-gone-through-l (cons x qx-while-gone-through-l)) (qx-while-gone-through-say (length qx-while-gone-through-l))) (reverse qx-while-gone-through-l)) (qx-while-gone-through-say (car qx-while-gone-through-l)) (newline) 0)
(qx-while-gone-through-run)

;; qx-tuple: of elements of several types: its length, turned round, one more in front, two joined
(display "qx-tuple") (newline)
(define (qx-tuple-gap) (display " "))
(define (qx-tuple-f x) (let* ((p (list x 2 "ab")) (r (reverse p)) (q (cons "c" p)) (j (append p (list 7 "d")))) (display (length p)) (qx-tuple-gap) (display (car r)) (qx-tuple-gap) (display (list-ref r 1)) (qx-tuple-gap) (display (list-ref r 2)) (qx-tuple-gap) (display (car q)) (qx-tuple-gap) (display (list-ref q 3)) (qx-tuple-gap) (display (length q)) (qx-tuple-gap) (display (list-ref j 3)) (qx-tuple-gap) (display (list-ref j 4)) (qx-tuple-gap) (display (length (append p p))) (qx-tuple-gap)))
(define (qx-tuple-run) (qx-tuple-f 1.5) (qx-tuple-f 0.25) (newline) 0)
(qx-tuple-run)

;; qx-tuple-with-a-vector: ... with a vector in it, written by its name and by the turned one
(display "qx-tuple-with-a-vector") (newline)
(define (qx-tuple-with-a-vector-say x) (display x) (display " "))
(define (qx-tuple-with-a-vector-f v) (let* ((p (list v 2)) (r (reverse p))) (vector-set! v 0 9.5) (qx-tuple-with-a-vector-say (vector-ref (cadr r) 0)) (vector-set! (cadr r) 1 8.5) (qx-tuple-with-a-vector-say (vector-ref v 1)) (qx-tuple-with-a-vector-say (vector-ref (car p) 1)) (qx-tuple-with-a-vector-say (car r))))
(define (qx-tuple-with-a-vector-run) (qx-tuple-with-a-vector-f (vector 1.5 2.5)) (newline) 0)
(qx-tuple-with-a-vector-run)

;; qx-chosen: a test chooses between a list of integers and one of reals, for each of the operators
(display "qx-chosen") (newline)
(define (qx-chosen-say x) (display x) (display " "))
(define (qx-chosen-show l) (for-each (lambda (x) (qx-chosen-say (* 1.0 x))) l) (display "| "))
(define (qx-chosen-f c) (qx-chosen-say (length (if c (list 1 2) (list 1.5)))) (qx-chosen-show (reverse (if c (list 1 2) (list 1.5)))) (qx-chosen-say (* 2 (car (if c (list 1 2) (list 1.5))))) (qx-chosen-show (cdr (if c (list 1 2) (list 1.5 2.5 3.5)))) (qx-chosen-say (if (null? (if c (list 1 2) (list 1.5))) 1 0)) (qx-chosen-say (* 2 (list-ref (if c (list 1 2) (list 1.5 2.5)) 1))) (qx-chosen-show (list-tail (if c (list 1 2) (list 1.5 2.5 3.5)) 1)) (qx-chosen-show (append (if c (list 1 2) (list 1.5)) (list 3))) (qx-chosen-show (cons 7 (if c (list 1 2) (list 1.5)))) (qx-chosen-show (map (lambda (x) (* 2.0 x)) (if c (list 1 2) (list 1.5)))) (qx-chosen-show (if c (list 1 2) (list 1.5))) (newline))
(define (qx-chosen-g c) (length (cond (c (list 1 2)) ((> 2 1) (list 1.5)) (else (list 1 2 3 4)))))
(define (qx-chosen-h c) (let ((l (if c (list 1 2) (list 1.5)))) (qx-chosen-show l) (length l)))
(define (qx-chosen-run) (qx-chosen-f #t) (qx-chosen-f #f) (qx-chosen-say (qx-chosen-g #t)) (qx-chosen-say (qx-chosen-g #f)) (qx-chosen-say (qx-chosen-h #t)) (qx-chosen-say (qx-chosen-h #f)) (newline) 0)
(qx-chosen-run)

;; qx-make-list: one value many times over: a number, a string, none at all; joined, longer by one, chosen
(display "qx-make-list") (newline)
(define (qx-make-list-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qx-make-list-total l) (if (null? l) 0.0 (+ (car l) (qx-make-list-total (cdr l)))))
(define (qx-make-list-f n) (let ((l (make-list n 7))) (qx-make-list-show l) (qx-make-list-show (cdr l)) (qx-make-list-show (append l (list 1 2))) (qx-make-list-show (reverse (cons 3 l))) (qx-make-list-show (map (lambda (x) (+ x 1)) l)) (display (+ (length l) (car l) (list-ref l 0)))))
(define (qx-make-list-g c) (qx-make-list-total (if c (make-list 2 1) (list 1.5 2.5))))
(define (qx-make-list-run) (qx-make-list-f 3) (qx-make-list-f 1) (qx-make-list-show (make-list 0 1)) (display (length (make-list 5 0.5))) (for-each display (make-list 2 "ab")) (display " ") (display (qx-make-list-g #t)) (display " ") (display (qx-make-list-g #f)) (newline) 0)
(qx-make-list-run)

;; qx-make-list-of-one-vector: ... which is one and the same
(display "qx-make-list-of-one-vector") (newline)
(define (qx-make-list-of-one-vector-say x) (display x) (display " "))
(define (qx-make-list-of-one-vector-run) (let* ((v (vector 1.5 2.5)) (l (make-list 3 v))) (vector-set! (car l) 0 9.5) (qx-make-list-of-one-vector-say (vector-ref (list-ref l 2) 0)) (qx-make-list-of-one-vector-say (vector-ref v 0)) (vector-set! v 1 8.5) (qx-make-list-of-one-vector-say (vector-ref (car (reverse l)) 1))) (newline) 0)
(qx-make-list-of-one-vector-run)

;; qx-vectors-of-several-types: integers into a turned list of vectors of reals, and a vector of another length
(display "qx-vectors-of-several-types") (newline)
(define qx-vectors-of-several-types-l (list (vector 1.5 2.5 3.5)))
(define (qx-vectors-of-several-types-say x) (display x) (display " "))
(define (qx-vectors-of-several-types-run) (qx-vectors-of-several-types-say (vector-ref (car (reverse (cons (vector 1 2 3) qx-vectors-of-several-types-l))) 1)) (qx-vectors-of-several-types-say (vector-ref (car (append (list (vector 1 2)) qx-vectors-of-several-types-l)) 1)) (qx-vectors-of-several-types-say (vector-ref (cadr (reverse (cons (vector 1 2) qx-vectors-of-several-types-l))) 1)) (for-each (lambda (v) (qx-vectors-of-several-types-say (vector-ref v 0))) (reverse (list (vector 1 2) (vector 1.5 2.5 3.5)))) (for-each (lambda (qx-vectors-of-several-types-l) (qx-vectors-of-several-types-say (length qx-vectors-of-several-types-l)) (qx-vectors-of-several-types-say (* 1.0 (car qx-vectors-of-several-types-l)))) (reverse (list (list 1 2) (list 1.5) (make-list 3 2)))) (newline) 0)
(qx-vectors-of-several-types-run)

;; qx-own: functions of the program under these names, which call themselves
(display "qx-own") (newline)
(define (qx-own-length l) (if (null? l) 100 (+ 1 (qx-own-length (cdr l)))))
(define (qx-own-reverse l acc) (if (null? l) acc (qx-own-reverse (cdr l) (cons (car l) acc))))
(define (qx-own-run) (display (qx-own-length (list 1 2 3))) (display " ") (for-each display (qx-own-reverse (list 1 2 3) '())) (newline) 0)
(qx-own-run)

;; qx-own-variable: ... and a variable, a parameter
(display "qx-own-variable") (newline)
(define (qx-own-variable-f length reverse) (+ length (* 2 reverse)))
(define (qx-own-variable-g l) (let ((length (length l))) (+ length 1)))
(define (qx-own-variable-run) (display (qx-own-variable-f 3 4)) (display (qx-own-variable-g (list 1 2))) (newline) 0)
(qx-own-variable-run)

;; qx-handed-on: handed on by name
(display "qx-handed-on") (newline)
(define (qx-handed-on-say x) (display x) (display " "))
(define (qx-handed-on-on f l) (f l))
(define (qx-handed-on-each f ll) (map f ll))
(define (qx-handed-on-run) (let ((ll (list (list 1 2 3) (list 4 5) (list 6)))) (for-each qx-handed-on-say (map length ll)) (for-each (lambda (l) (for-each qx-handed-on-say l)) (qx-handed-on-each reverse (reverse ll))) (qx-handed-on-say (qx-handed-on-on length (list 1.5 2.5))) (let ((g reverse)) (qx-handed-on-say (car (g (list 1 2)))))) (newline) 0)
(qx-handed-on-run)

;; qx-functions: a list of functions turned round
(display "qx-functions") (newline)
(define (qx-functions-say x) (display x) (display " "))
(define (qx-functions-run) (let* ((fs (list (lambda (x) (+ x 1)) (lambda (x) (* x 10)))) (r (reverse fs))) (qx-functions-say ((car r) 5)) (qx-functions-say ((cadr r) 5)) (qx-functions-say (length fs)) (for-each (lambda (f) (qx-functions-say (f 2))) r)) (newline) 0)
(qx-functions-run)

;; qx-kept: in a table, an array, a promise, a closure
(display "qx-kept") (newline)
(define qx-kept-h (make-hash))
(define (qx-kept-say x) (display x) (display " "))
(define (qx-kept-run) (hash-set! qx-kept-h 1 (list 1 2 3)) (hash-set! qx-kept-h 2 (reverse (hash-ref qx-kept-h 1))) (hash-set! qx-kept-h 1 (cdr (hash-ref qx-kept-h 1))) (qx-kept-say (car (hash-ref qx-kept-h 2))) (qx-kept-say (length (hash-ref qx-kept-h 1))) (qx-kept-say (length (hash-ref qx-kept-h 2))) (let ((v (make-vector 3 '()))) (do ((i 0 (+ i 1))) ((= i 7)) (vector-set! v (modulo i 3) (cons i (vector-ref v (modulo i 3))))) (do ((j 0 (+ j 1))) ((= j 3)) (vector-set! v j (reverse (vector-ref v j))) (qx-kept-say (length (vector-ref v j))) (qx-kept-say (car (vector-ref v j))))) (let* ((l (list 1.5 2.5)) (p (delay (reverse l))) (g (lambda (k) (* k (length l))))) (qx-kept-say (car (force p))) (qx-kept-say (g 3))) (newline) 0)
(qx-kept-run)

;; qx-from-a-stream: the first of a stream, turned round
(display "qx-from-a-stream") (newline)
(define (qx-from-a-stream-say x) (display x) (display " "))
(define (qx-from-a-stream-from n) (cons n (delay (qx-from-a-stream-from (+ n 1)))))
(define (qx-from-a-stream-taken s n) (if (= n 0) '() (cons (car s) (qx-from-a-stream-taken (force (cdr s)) (- n 1)))))
(define (qx-from-a-stream-run) (let ((l (qx-from-a-stream-taken (qx-from-a-stream-from 1) 5))) (qx-from-a-stream-say (length l)) (qx-from-a-stream-say (car (reverse l)))) (newline) 0)
(qx-from-a-stream-run)

;; qx-in-a-loop: in the body of a loop that fills a vector
(display "qx-in-a-loop") (newline)
(define (qx-in-a-loop-say x) (display x) (display " "))
(define (qx-in-a-loop-run) (let* ((l (list 1.0 2.0 3.0)) (v (make-vector 100 0.0))) (do ((i 0 (+ i 1))) ((= i 100)) (vector-set! v i (* (length l) (+ i (car (reverse l)))))) (qx-in-a-loop-say (vector-ref v 99)) (qx-in-a-loop-say (vector-ref v 0))) (newline) 0)
(qx-in-a-loop-run)

;; qx-not-called: functions that nothing calls
(display "qx-not-called") (newline)
(define (qx-not-called-count l) (length l))
(define (qx-not-called-last l) (car (reverse l)))
(define (qx-not-called-turned l) (reverse l))
(define (qx-not-called-twice l m) (append (reverse l) m))
(define (qx-not-called-many n x) (make-list n x))
(define (qx-not-called-run) (display 1) (newline) 0)
(qx-not-called-run)
