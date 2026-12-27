;; Small programs, one form each: eq?, eqv? and equal? of what C++ has in two types: an integer of an array and one of a variable, a vector and a view of it, a text and a literal; and eq? of a vector that a table, a list, an array, a promise or a function gives.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qk-int-eqv
(define (qk-int-eqv-f x) (if (eqv? x 2) 1 0))
(define (qk-int-eqv-main) (display (qk-int-eqv-f 2)) (display (qk-int-eqv-f 3)) (newline) 0)

;; qk-int-equal
(define (qk-int-equal-f x) (if (equal? x 2) 1 0))
(define (qk-int-equal-main) (display (qk-int-equal-f 2)) (display (qk-int-equal-f 3)) (newline) 0)

;; qk-int-eq
(define (qk-int-eq-f x) (if (eq? x 2) 1 0))
(define (qk-int-eq-main) (display (qk-int-eq-f 2)) (display (qk-int-eq-f 3)) (newline) 0)

;; qk-int-fact
(define (qk-int-fact-fact n) (if (eqv? n 0) 1 (* n (qk-int-fact-fact (- n 1)))))
(define (qk-int-fact-main) (display (qk-int-fact-fact 5)) (newline) 0)

;; qk-int-loop
(define (qk-int-loop-f n) (let loop ((i 0) (s 0)) (if (equal? i n) s (loop (+ i 1) (+ s i)))))
(define (qk-int-loop-main) (display (qk-int-loop-f 5)) (newline) 0)

;; qk-int-remainder
(define (qk-int-remainder-f n) (do ((i 0 (+ i 1)) (c 0 (if (eqv? (remainder i 3) 0) (+ c 1) c))) ((= i n) c)))
(define (qk-int-remainder-main) (display (qk-int-remainder-f 10)) (newline) 0)

;; qk-int-length
(define (qk-int-length-f v) (if (eqv? (vector-length v) 3) 1 0))
(define (qk-int-length-main) (display (qk-int-length-f (vector 1.0 2.0 3.0))) (newline) 0)

;; qk-real
(define (qk-real-f x) (if (eqv? x 2.0) 1 0))
(define (qk-real-main) (display (qk-real-f (sqrt 4.0))) (newline) 0)

;; qk-int-count
(define (qk-int-count-f h) (if (eqv? (hash-count h) 1) 1 0))
(define (qk-int-count-main) (let ((h (make-hash))) (hash-set! h 1 2.0) (display (qk-int-count-f h)) (newline) 0))

;; qk-element-eqv
(define (qk-element-eqv-f v k) (if (eqv? (vector-ref v 0) k) 1 0))
(define (qk-element-eqv-main) (let ((v (vector 3 4))) (display (qk-element-eqv-f v 3)) (display (qk-element-eqv-f v 4)) (newline) 0))

;; qk-element-eq
(define (qk-element-eq-f v k) (if (eq? (vector-ref v 0) k) 1 0))
(define (qk-element-eq-main) (let ((v (vector 3 4))) (display (qk-element-eq-f v 3)) (display (qk-element-eq-f v 4)) (newline) 0))

;; qk-element-equal
(define (qk-element-equal-f v k) (if (equal? (vector-ref v 0) k) 1 0))
(define (qk-element-equal-main) (let ((v (vector 3 4))) (display (qk-element-equal-f v 3)) (display (qk-element-equal-f v 4)) (newline) 0))

;; qk-element-loop
(define (qk-element-loop-f v n) (do ((i 0 (+ i 1)) (c 0 (if (eqv? (vector-ref v i) i) (+ c 1) c))) ((= i n) c)))
(define (qk-element-loop-main) (let ((v (vector 0 4 2))) (display (qk-element-loop-f v 3)) (newline) 0))

;; qk-element-literal
(define (qk-element-literal-f v k) (if (equal? (vector-ref v 0) 3) 1 0))
(define (qk-element-literal-main) (let ((v (vector 3 4))) (display (qk-element-literal-f v 3)) (newline) 0))

;; qk-element-case
(define (qk-element-case-f v) (case (vector-ref v 0) ((3) 1) ((4) 2) (else 0)))
(define (qk-element-case-main) (let ((v (vector 3 4))) (display (qk-element-case-f v)) (newline) 0))

;; qk-int-made
(define (qk-int-made-f x y) (if (eqv? x y) 1 0))
(define (qk-int-made-main) (display (qk-int-made-f 3 3)) (display (qk-int-made-f 3 (quotient 7 2))) (display (qk-int-made-f (string-length "abc") 3)) (newline) 0)

;; qk-real-literal
(define (qk-real-literal-f x) (if (eqv? x 2.0) 1 0))
(define (qk-real-literal-main) (display (qk-real-literal-f 2.0)) (display (qk-real-literal-f 1.0)) (newline) 0)

;; qk-real-element
(define (qk-real-element-f v x) (if (eqv? (vector-ref v 0) x) 1 0))
(define (qk-real-element-main) (display (qk-real-element-f (vector 2.0 1.0) 2.0)) (newline) 0)

;; qk-entry
(define (qk-entry-f h k) (if (eqv? (hash-ref h k) k) 1 0))
(define (qk-entry-main) (let ((h (make-hash))) (hash-set! h 2 2) (display (qk-entry-f h 2)) (newline) 0))

;; qk-char
(define (qk-char-f c) (if (eqv? c #\a) 1 0))
(define (qk-char-main) (display (qk-char-f #\a)) (display (qk-char-f (string-ref "bc" 0))) (newline) 0)

;; qk-bool
(define (qk-bool-f b c) (if (eq? b c) 1 0))
(define (qk-bool-main) (let ((v (make-vector 2 #t))) (display (qk-bool-f (vector-ref v 0) #t)) (display (qk-bool-f #f (vector-ref v 1))) (newline) 0))

;; qk-kinds
(define (qk-kinds-main) (display (if (equal? 2 2.0) 1 0)) (display (if (eqv? 2 2.0) 1 0)) (display (if (equal? #t 1) 1 0)) (newline) 0)

;; qk-int-choice
(define (qk-int-choice-f b) (if (equal? (if #f b b) (modulo b 10)) 1 0))
(define (qk-int-choice-main) (display (qk-int-choice-f 1)) (newline) 0)

;; qk-int-choice-2
(define (qk-int-choice-2-f b) (if (equal? (if (> b 0) b 2) (modulo b 10)) 1 0))
(define (qk-int-choice-2-main) (display (qk-int-choice-2-f 1)) (newline) 0)

;; qk-int-modulo
(define (qk-int-modulo-f b) (if (eqv? (modulo b 10) b) 1 0))
(define (qk-int-modulo-main) (display (qk-int-modulo-f 1)) (newline) 0)

;; qk-int-and-real
(define (qk-int-and-real-f n) (if (eqv? n 2.0) 1 0))
(define (qk-int-and-real-main) (display (qk-int-and-real-f 2)) (newline) 0)

;; qk-int-and-real-element
(define (qk-int-and-real-element-f n v) (vector-set! v 0 n) (+ (if (equal? (vector-ref v 0) 2.0) 1 0) (if (eqv? 2.0 n) 10 0)))
(define (qk-int-and-real-element-main) (display (qk-int-and-real-element-f 2 (vector 1 2))) (newline) 0)

;; qk-real-parameter
(define (qk-real-parameter-f x) (if (equal? x 0.0) 1 0))
(define (qk-real-parameter-main) (display (qk-real-parameter-f 0.0)) (display (qk-real-parameter-f 1.5)) (newline) 0)

;; qk-real-parameters
(define (qk-real-parameters-f x y) (if (eqv? x y) 1 0))
(define (qk-real-parameters-main) (display (qk-real-parameters-f 1.5 1.5)) (display (qk-real-parameters-f 1.5 2.5)) (newline) 0)

;; qk-real-count
(define (qk-real-count-count v k n) (do ((i 0 (+ i 1)) (c 0 (if (equal? (vector-ref v i) k) (+ c 1) c))) ((= i n) c)))
(define (qk-real-count-main) (display (qk-real-count-count (vector 1.0 2.0 1.0) 1.0 3)) (newline) 0)

;; qk-int-and-length
(define (qk-int-and-length-f k n) (let ((v (make-vector n 0.0))) (if (eqv? k n) (vector-ref v 0) 1.5)))
(define (qk-int-and-length-main) (display (qk-int-and-length-f 3 3)) (display " ") (display (qk-int-and-length-f 2 3)) (newline) 0)

;; qk-int-zero
(define (qk-int-zero-f x) (if (eqv? x 0) 0 (/ 1.0 x)))
(define (qk-int-zero-main) (display (qk-int-zero-f 0)) (display " ") (display (qk-int-zero-f 4)) (newline) 0)

;; qk-int-found
(define (qk-int-found-index-of v x n) (let loop ((i 0)) (if (= i n) -1 (if (equal? (vector-ref v i) x) i (loop (+ i 1))))))
(define (qk-int-found-main) (display (qk-int-found-index-of (vector 5 6 7) 7 3)) (display (qk-int-found-index-of (vector 5 6 7) 8 3)) (newline) 0)

;; qk-int-case
(define (qk-int-case-f x) (case x ((1 2) 10) ((3) 20) (else 30)))
(define (qk-int-case-main) (display (qk-int-case-f 1)) (display (qk-int-case-f 3)) (display (qk-int-case-f 9)) (newline) 0)

;; qk-symbol
(define (qk-symbol-f s) (if (eq? s 'up) 1 0))
(define (qk-symbol-main) (display (qk-symbol-f 'up)) (display (qk-symbol-f 'down)) (newline) 0)

;; qk-symbol-let
(define (qk-symbol-let-main) (let ((s 'up)) (display (if (eq? s 'up) 1 0)) (display (if (eqv? s 'down) 1 0)) (display (if (equal? s 'up) 1 0)) (newline) 0))

;; qk-symbol-cond
(define (qk-symbol-cond-f s x) (cond ((eq? s 'add) (+ x 1.0)) ((eq? s 'double) (* 2.0 x)) (else x)))
(define (qk-symbol-cond-main) (display (qk-symbol-cond-f 'add 1.5)) (display " ") (display (qk-symbol-cond-f 'double 1.5)) (display " ") (display (qk-symbol-cond-f 'none 1.5)) (newline) 0)

;; qk-symbol-element
(define (qk-symbol-element-f v) (let loop ((i 0) (c 0)) (if (= i 3) c (loop (+ i 1) (if (eq? (vector-ref v i) 'a) (+ c 1) c)))))
(define (qk-symbol-element-main) (display (qk-symbol-element-f (vector 'a 'b 'a))) (newline) 0)

;; qk-char-case
(define (qk-char-case-f c) (case c ((#\a #\b) 1) ((#\c) 2) (else 3)))
(define (qk-char-case-main) (display (qk-char-case-f #\a)) (display (qk-char-case-f #\c)) (display (qk-char-case-f #\z)) (newline) 0)

;; qk-symbol-case
(define (qk-symbol-case-f s) (case s ((up) 1) ((down) 2) (else 3)))
(define (qk-symbol-case-main) (display (qk-symbol-case-f 'up)) (display (qk-symbol-case-f 'down)) (display (qk-symbol-case-f 'z)) (newline) 0)

;; qk-text-parameter
(define (qk-text-parameter-f s) (if (equal? s "up") 1 (if (string=? s "down") 2 3)))
(define (qk-text-parameter-main) (display (qk-text-parameter-f "up")) (display (qk-text-parameter-f "down")) (display (qk-text-parameter-f "x")) (newline) 0)

;; qk-text-made
(define (qk-text-made-f a b) (if (equal? a b) 1 0))
(define (qk-text-made-main) (display (qk-text-made-f "ab" (string-append "a" "b"))) (display (qk-text-made-f "ab" "c")) (newline) 0)

;; qk-text
(define (qk-text-f s) (if (equal? s "abc") 1 0))
(define (qk-text-main) (display (qk-text-f "abc")) (display (qk-text-f (string-append "a" "bc"))) (display (qk-text-f "x")) (newline) 0)

;; qk-text-literal
(define (qk-text-literal-main) (let ((s (string-append "a" "bc"))) (display (if (equal? s "abc") 1 0)) (display (if (equal? "abc" s) 1 0)) (newline) 0))

;; qk-empty-eq
(define (qk-empty-eq-f l) (if (eq? l '()) 1 0))
(define (qk-empty-eq-main) (display (qk-empty-eq-f (cdr (list 1.0)))) (display (qk-empty-eq-f (list 1.0))) (newline) 0)

;; qk-empty-equal
(define (qk-empty-equal-f l) (if (equal? l '()) 1 0))
(define (qk-empty-equal-main) (display (qk-empty-equal-f (cdr (list 1.0)))) (display (qk-empty-equal-f (list 1.0))) (newline) 0)

;; qk-empty-eqv
(define (qk-empty-eqv-f l) (if (eqv? l '()) 1 0))
(define (qk-empty-eqv-main) (display (qk-empty-eqv-f (cdr (list 1.0)))) (display (qk-empty-eqv-f (list 1.0))) (newline) 0)

;; qk-empty-recursion
(define (qk-empty-recursion-len l) (if (eq? l '()) 0 (+ 1 (qk-empty-recursion-len (cdr l)))))
(define (qk-empty-recursion-main) (display (qk-empty-recursion-len (list 1.0 2.0 3.0))) (newline) 0)

;; qk-vectors
(define (qk-vectors-main) (let ((v (vector 1.0 2.0)) (w (vector 1.0 2.0))) (display (if (equal? v w) 1 0)) (display (if (eqv? v w) 1 0)) (newline) 0))

;; qk-views
(define (qk-views-same a b) (if (equal? a b) 1 0))
(define (qk-views-main) (let ((n 3)) (let ((v (make-vector n 1.0)) (w (make-vector n 1.0))) (display (qk-views-same v w)) (vector-set! v 0 2.0) (display (qk-views-same v w)) (newline) 0)))

;; qk-vector-and-literal
(define (qk-vector-and-literal-main) (let ((n 3)) (let ((v (make-vector n 1.0)) (w (vector 1.0 1.0 1.0))) (display (if (equal? v w) 1 0)) (newline) 0)))

;; qk-view-written
(define (qk-view-written-same a b) (vector-set! b 0 1.0) (if (equal? a b) 1 0))
(define (qk-view-written-main) (let ((n 3)) (let ((v (make-vector n 1.0)) (w (make-vector n 1.0))) (display (qk-view-written-same v w)) (newline) 0)))

;; qk-entry-and-made
(define (qk-entry-and-made-main) (let ((h (make-hash)) (n 3)) (hash-set! h 1 (make-vector n 1.0)) (display (if (equal? (hash-ref h 1) (make-vector n 1.0)) 1 0)) (newline) 0))

;; qk-vector-parameters
(define (qk-vector-parameters-f a b) (if (equal? a b) 1 0))
(define (qk-vector-parameters-main) (display (qk-vector-parameters-f (vector 1 2) (vector 1 2))) (display (qk-vector-parameters-f (vector 1 2) (vector 1 3))) (newline) 0)

;; qk-matrices
(define (qk-matrices-main) (let ((n 3)) (let ((m (make-vector n (make-vector n 1.0))) (k (make-vector n (make-vector n 1.0)))) (display (if (equal? m k) 1 0)) (display (if (equal? (vector-ref m 0) (vector-ref k 1)) 1 0)) (newline) 0)))

;; qk-list-elements
(define (qk-list-elements-main) (let ((n 3)) (let ((l (list (make-vector n 1.0) (make-vector n 2.0)))) (display (if (equal? (car l) (car (cdr l))) 1 0)) (display (if (equal? (car l) (make-vector n 1.0)) 1 0)) (newline) 0)))

;; qk-entry-written
(define (qk-entry-written-f v) (let ((h (make-hash))) (hash-set! h 1 v) (vector-set! v 0 5.0) (if (equal? v (hash-ref h 1)) 1 0)))
(define (qk-entry-written-main) (display (qk-entry-written-f (make-vector 3 1.0))) (newline) 0)

;; qk-row-and-view
(define (qk-row-and-view-same a b) (if (equal? a b) 1 0))
(define (qk-row-and-view-main) (let ((n 3)) (let ((m (make-vector n (make-vector n 1.0))) (v (make-vector n 1.0))) (display (qk-row-and-view-same (vector-ref m 1) v)) (display (qk-row-and-view-same v v)) (newline) 0)))

;; qk-row-found
(define (qk-row-found-find v m n) (let loop ((i 0)) (if (= i n) -1 (if (equal? v (vector-ref m i)) i (loop (+ i 1))))))
(define (qk-row-found-main) (let ((n 3)) (let ((m (make-vector n (make-vector n 1.0)))) (vector-set! m 1 (make-vector n 2.0)) (display (qk-row-found-find (make-vector n 2.0) m n)) (newline) 0)))

;; qk-literals
(define (qk-literals-main) (let ((n 3)) (display (if (equal? (vector 1.0 2.0) (vector 1.0 2.0)) 1 0)) (display (if (equal? (list 1 2) (list 1 2)) 1 0)) (display (if (equal? (list 1 2) (list 1 3)) 1 0)) (newline) 0))

;; qk-int-vectors
(define (qk-int-vectors-f v w) (if (equal? v w) 1 0))
(define (qk-int-vectors-main) (let ((v (vector 3 4)) (w (vector 3 4))) (display (qk-int-vectors-f v w)) (vector-set! v 0 5) (display (qk-int-vectors-f v w)) (newline) 0))

;; qk-bool-vectors
(define (qk-bool-vectors-f v w) (if (equal? v w) 1 0))
(define (qk-bool-vectors-main) (let ((v (make-vector 2 #t)) (w (make-vector 2 #t))) (display (qk-bool-vectors-f v w)) (newline) 0))

;; qk-int-vector-literal
(define (qk-int-vector-literal-f n) (let ((v (make-vector n 1))) (if (equal? v (vector 1 1 1)) 1 0)))
(define (qk-int-vector-literal-main) (display (qk-int-vector-literal-f 3)) (newline) 0)

;; qk-lists
(define (qk-lists-f l k) (if (equal? l k) 1 0))
(define (qk-lists-main) (display (qk-lists-f (list 1.0 2.0) (list 1.0 2.0))) (display (qk-lists-f (list 1.0) (list 1.0 2.0))) (newline) 0)

;; qk-lists-of-one
(define (qk-lists-of-one-main) (let ((v (make-vector 2 0.0)) (l (list 1.0))) (display (if (equal? (list v v) (list v v)) 1 0)) (newline) 0))

;; qk-tables
(define (qk-tables-main) (let ((h (make-hash)) (g (make-hash))) (hash-set! h 1 2.0) (hash-set! g 1 2.0) (display (if (equal? h g) 1 0)) (hash-set! g 2 2.0) (display (if (equal? h g) 1 0)) (newline) 0))

;; qk-tables-written
(define (qk-tables-written-main) (let ((h (make-hash)) (g (make-hash)) (v (make-vector 2 1.0))) (hash-set! h 1 v) (hash-set! g 1 v) (vector-set! (hash-ref h 1) 0 5.0) (display (if (equal? h g) 1 0)) (newline) 0))

;; qk-lists-written
(define (qk-lists-written-main) (let ((v (make-vector 2 1.0))) (let ((l (list v v)) (k (list v (make-vector 2 1.0)))) (display (if (equal? l k) 1 0)) (vector-set! v 0 5.0) (display (if (equal? l k) 1 0)) (display (vector-ref (car l) 0)) (newline) 0)))

;; qk-arrays-written
(define (qk-arrays-written-main) (let ((v (make-vector 2 1.0))) (let ((m (vector v v)) (k (vector v (make-vector 2 1.0)))) (display (if (equal? m k) 1 0)) (vector-set! v 0 5.0) (display (if (equal? m k) 1 0)) (display (vector-ref (vector-ref m 0) 0)) (newline) 0)))

;; qk-one-vector
(define (qk-one-vector-main) (let ((v (vector 1.0 2.0)) (w (vector 1.0 2.0))) (display (if (eq? v v) 1 0)) (display (if (eq? v w) 1 0)) (newline) 0))

;; qk-one-parameter
(define (qk-one-parameter-f v w) (if (eq? v w) 1 0))
(define (qk-one-parameter-main) (let ((v (vector 1.0 2.0)) (w (vector 1.0 2.0))) (display (qk-one-parameter-f v v)) (display (qk-one-parameter-f v w)) (newline) 0))

;; qk-one-every-place
(define (qk-one-every-place-main) (let ((m (make-vector 3 (vector 1.0 2.0)))) (display (if (eq? (vector-ref m 0) (vector-ref m 1)) 1 0)) (newline) 0))

;; qk-one-two-rows
(define (qk-one-two-rows-main) (let ((m (vector (vector 1.0 2.0) (vector 1.0 2.0)))) (display (if (eq? (vector-ref m 0) (vector-ref m 1)) 1 0)) (newline) 0))

;; qk-one-table
(define (qk-one-table-main) (let ((h (make-hash)) (g (make-hash))) (display (if (eq? h g) 1 0)) (display (if (eq? h h) 1 0)) (newline) 0))

;; qk-one-second-name
(define (qk-one-second-name-main) (let* ((v (vector 1.0 2.0)) (w v)) (display (if (eq? v w) 1 0)) (vector-set! w 0 3.0) (display (if (eq? v w) 1 0)) (newline) 0))

;; qk-one-view
(define (qk-one-view-same a b) (if (eq? a b) 1 0))
(define (qk-one-view-main) (let ((n 3)) (let ((v (make-vector n 1.0)) (w (make-vector n 1.0))) (display (qk-one-view-same v w)) (display (qk-one-view-same v v)) (newline) 0)))

;; qk-one-view-written
(define (qk-one-view-written-same a b) (vector-set! b 0 1.0) (if (eq? a b) 1 0))
(define (qk-one-view-written-main) (let ((n 3)) (let ((v (make-vector n 1.0)) (w (make-vector n 1.0))) (display (qk-one-view-written-same v w)) (display (qk-one-view-written-same v v)) (newline) 0)))

;; qk-one-eqv
(define (qk-one-eqv-f v w) (if (eqv? v w) 1 0))
(define (qk-one-eqv-main) (let ((v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (display (qk-one-eqv-f v v)) (display (qk-one-eqv-f v w)) (newline) 0))

;; qk-one-array
(define (qk-one-array-f m k) (if (eq? m k) 1 0))
(define (qk-one-array-main) (let ((m (make-vector 3 (make-vector 3 1.0))) (k (make-vector 3 (make-vector 3 1.0)))) (display (qk-one-array-f m m)) (display (qk-one-array-f m k)) (newline) 0))

;; qk-one-copied
(define (qk-one-copied-f v) (let ((w (vector-copy v))) (if (eq? w v) 1 0)))
(define (qk-one-copied-main) (display (qk-one-copied-f (make-vector 3 1.0))) (newline) 0)

;; qk-one-entry
(define (qk-one-entry-main) (let ((h (make-hash)) (v (vector 1.0 2.0))) (hash-set! h 1 v) (display (if (eq? v (hash-ref h 1)) 1 0)) (newline) 0))

;; qk-one-entry-written
(define (qk-one-entry-written-main) (let ((h (make-hash)) (v (vector 1.0 2.0))) (hash-set! h 1 v) (vector-set! v 0 5.0) (display (vector-ref (hash-ref h 1) 0)) (display " ") (display (if (eq? v (hash-ref h 1)) 1 0)) (newline) 0))

;; qk-one-by-a-function
(define (qk-one-by-a-function-same? a b) (eq? a b))
(define (qk-one-by-a-function-main) (let ((h (make-hash)) (v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (hash-set! h 1 v) (display (if (qk-one-by-a-function-same? v (hash-ref h 1)) 1 0)) (display (if (qk-one-by-a-function-same? w (hash-ref h 1)) 1 0)) (newline) 0))

;; qk-one-two-steps
(define (qk-one-two-steps-f v n) (let ((m (make-vector n (make-vector n 0.0))) (h (make-hash))) (vector-set! m 0 v) (hash-set! h 1 (vector-ref m 0)) (if (eq? v (hash-ref h 1)) 1 0)))
(define (qk-one-two-steps-main) (display (qk-one-two-steps-f (make-vector 3 1.0) 3)) (newline) 0)

;; qk-one-given-back
(define (qk-one-given-back-pick v w k) (if (= k 0) v w))
(define (qk-one-given-back-f v w k) (if (eq? (qk-one-given-back-pick v w k) v) 1 0))
(define (qk-one-given-back-main) (let ((v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (display (qk-one-given-back-f v w 0)) (display (qk-one-given-back-f v w 1)) (newline) 0))

;; qk-one-assigned
(define (qk-one-assigned-f v w) (let ((x v)) (set! x w) (if (eq? x w) 1 0)))
(define (qk-one-assigned-main) (display (qk-one-assigned-f (make-vector 3 1.0) (make-vector 3 1.0))) (newline) 0)

;; qk-one-loop
(define (qk-one-loop-f v w) (do ((a v w) (i 0 (+ i 1))) ((= i 1) (if (eq? a w) 1 0))))
(define (qk-one-loop-main) (display (qk-one-loop-f (make-vector 3 1.0) (make-vector 3 1.0))) (newline) 0)

;; qk-one-promise
(define (qk-one-promise-f v) (let ((p (delay v))) (if (eq? (force p) v) 1 0)))
(define (qk-one-promise-main) (display (qk-one-promise-f (make-vector 3 1.0))) (newline) 0)

;; qk-one-closure
(define (qk-one-closure-f v) (let ((g (lambda () v))) (if (eq? (g) v) 1 0)))
(define (qk-one-closure-main) (display (qk-one-closure-f (make-vector 3 1.0))) (newline) 0)

;; qk-one-list-element
(define (qk-one-list-element-f v w) (let ((l (list v w))) (+ (if (eq? (car l) v) 1 0) (if (eq? (car l) w) 10 0))))
(define (qk-one-list-element-main) (display (qk-one-list-element-f (make-vector 3 1.0) (make-vector 3 1.0))) (newline) 0)

;; qk-one-table-top-level
(define qk-one-table-top-level-g (make-hash))
(define (qk-one-table-top-level-same h) (if (eq? h qk-one-table-top-level-g) 1 0))
(define (qk-one-table-top-level-main) (let ((h (make-hash))) (hash-set! qk-one-table-top-level-g 1 1.0) (hash-set! h 1 1.0) (display (qk-one-table-top-level-same qk-one-table-top-level-g)) (display (qk-one-table-top-level-same h)) (newline) 0))

;; qk-one-in-place
(define (qk-one-in-place-add! x y n) (if (eq? x y) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! y i (* 2.0 (vector-ref y i)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! y i (+ 0.5 (vector-ref x i) (vector-ref y i))))))
(define (qk-one-in-place-main) (let ((v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (qk-one-in-place-add! v v 3) (display (vector-ref v 0)) (display " ") (qk-one-in-place-add! v w 3) (display (vector-ref w 0)) (newline) 0))

;; qk-one-table-in-a-table
(define (qk-one-table-in-a-table-main) (let ((h (make-hash)) (g (make-hash))) (hash-set! g 5 1.5) (hash-set! h 0 g) (display (if (eq? (hash-ref h 0) g) 1 0)) (newline) 0))

;; qk-one-found
(define (qk-one-found-find v m n) (let loop ((i 0)) (if (= i n) -1 (if (eq? v (vector-ref m i)) i (loop (+ i 1))))))
(define (qk-one-found-main) (let ((u (make-vector 3 1.0)) (v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (display (qk-one-found-find v (vector u v w) 3)) (newline) 0))

;; qk-one-rows
(define (qk-one-rows-f m n) (let ((c 0)) (do ((i 0 (+ i 1))) ((= i n) c) (do ((j 0 (+ j 1))) ((= j n)) (if (eq? (vector-ref m i) (vector-ref m j)) (set! c (+ c 1)))))))
(define (qk-one-rows-main) (let ((v (make-vector 3 1.0)) (w (make-vector 3 1.0))) (display (qk-one-rows-f (vector v w v) 3)) (display (qk-one-rows-f (make-vector 3 v) 3)) (newline) 0))

(define (main)
  (display "qk-int-eqv") (newline)
  (qk-int-eqv-main)
  (display "qk-int-equal") (newline)
  (qk-int-equal-main)
  (display "qk-int-eq") (newline)
  (qk-int-eq-main)
  (display "qk-int-fact") (newline)
  (qk-int-fact-main)
  (display "qk-int-loop") (newline)
  (qk-int-loop-main)
  (display "qk-int-remainder") (newline)
  (qk-int-remainder-main)
  (display "qk-int-length") (newline)
  (qk-int-length-main)
  (display "qk-real") (newline)
  (qk-real-main)
  (display "qk-int-count") (newline)
  (qk-int-count-main)
  (display "qk-element-eqv") (newline)
  (qk-element-eqv-main)
  (display "qk-element-eq") (newline)
  (qk-element-eq-main)
  (display "qk-element-equal") (newline)
  (qk-element-equal-main)
  (display "qk-element-loop") (newline)
  (qk-element-loop-main)
  (display "qk-element-literal") (newline)
  (qk-element-literal-main)
  (display "qk-element-case") (newline)
  (qk-element-case-main)
  (display "qk-int-made") (newline)
  (qk-int-made-main)
  (display "qk-real-literal") (newline)
  (qk-real-literal-main)
  (display "qk-real-element") (newline)
  (qk-real-element-main)
  (display "qk-entry") (newline)
  (qk-entry-main)
  (display "qk-char") (newline)
  (qk-char-main)
  (display "qk-bool") (newline)
  (qk-bool-main)
  (display "qk-kinds") (newline)
  (qk-kinds-main)
  (display "qk-int-choice") (newline)
  (qk-int-choice-main)
  (display "qk-int-choice-2") (newline)
  (qk-int-choice-2-main)
  (display "qk-int-modulo") (newline)
  (qk-int-modulo-main)
  (display "qk-int-and-real") (newline)
  (qk-int-and-real-main)
  (display "qk-int-and-real-element") (newline)
  (qk-int-and-real-element-main)
  (display "qk-real-parameter") (newline)
  (qk-real-parameter-main)
  (display "qk-real-parameters") (newline)
  (qk-real-parameters-main)
  (display "qk-real-count") (newline)
  (qk-real-count-main)
  (display "qk-int-and-length") (newline)
  (qk-int-and-length-main)
  (display "qk-int-zero") (newline)
  (qk-int-zero-main)
  (display "qk-int-found") (newline)
  (qk-int-found-main)
  (display "qk-int-case") (newline)
  (qk-int-case-main)
  (display "qk-symbol") (newline)
  (qk-symbol-main)
  (display "qk-symbol-let") (newline)
  (qk-symbol-let-main)
  (display "qk-symbol-cond") (newline)
  (qk-symbol-cond-main)
  (display "qk-symbol-element") (newline)
  (qk-symbol-element-main)
  (display "qk-char-case") (newline)
  (qk-char-case-main)
  (display "qk-symbol-case") (newline)
  (qk-symbol-case-main)
  (display "qk-text-parameter") (newline)
  (qk-text-parameter-main)
  (display "qk-text-made") (newline)
  (qk-text-made-main)
  (display "qk-text") (newline)
  (qk-text-main)
  (display "qk-text-literal") (newline)
  (qk-text-literal-main)
  (display "qk-empty-eq") (newline)
  (qk-empty-eq-main)
  (display "qk-empty-equal") (newline)
  (qk-empty-equal-main)
  (display "qk-empty-eqv") (newline)
  (qk-empty-eqv-main)
  (display "qk-empty-recursion") (newline)
  (qk-empty-recursion-main)
  (display "qk-vectors") (newline)
  (qk-vectors-main)
  (display "qk-views") (newline)
  (qk-views-main)
  (display "qk-vector-and-literal") (newline)
  (qk-vector-and-literal-main)
  (display "qk-view-written") (newline)
  (qk-view-written-main)
  (display "qk-entry-and-made") (newline)
  (qk-entry-and-made-main)
  (display "qk-vector-parameters") (newline)
  (qk-vector-parameters-main)
  (display "qk-matrices") (newline)
  (qk-matrices-main)
  (display "qk-list-elements") (newline)
  (qk-list-elements-main)
  (display "qk-entry-written") (newline)
  (qk-entry-written-main)
  (display "qk-row-and-view") (newline)
  (qk-row-and-view-main)
  (display "qk-row-found") (newline)
  (qk-row-found-main)
  (display "qk-literals") (newline)
  (qk-literals-main)
  (display "qk-int-vectors") (newline)
  (qk-int-vectors-main)
  (display "qk-bool-vectors") (newline)
  (qk-bool-vectors-main)
  (display "qk-int-vector-literal") (newline)
  (qk-int-vector-literal-main)
  (display "qk-lists") (newline)
  (qk-lists-main)
  (display "qk-lists-of-one") (newline)
  (qk-lists-of-one-main)
  (display "qk-tables") (newline)
  (qk-tables-main)
  (display "qk-tables-written") (newline)
  (qk-tables-written-main)
  (display "qk-lists-written") (newline)
  (qk-lists-written-main)
  (display "qk-arrays-written") (newline)
  (qk-arrays-written-main)
  (display "qk-one-vector") (newline)
  (qk-one-vector-main)
  (display "qk-one-parameter") (newline)
  (qk-one-parameter-main)
  (display "qk-one-every-place") (newline)
  (qk-one-every-place-main)
  (display "qk-one-two-rows") (newline)
  (qk-one-two-rows-main)
  (display "qk-one-table") (newline)
  (qk-one-table-main)
  (display "qk-one-second-name") (newline)
  (qk-one-second-name-main)
  (display "qk-one-view") (newline)
  (qk-one-view-main)
  (display "qk-one-view-written") (newline)
  (qk-one-view-written-main)
  (display "qk-one-eqv") (newline)
  (qk-one-eqv-main)
  (display "qk-one-array") (newline)
  (qk-one-array-main)
  (display "qk-one-copied") (newline)
  (qk-one-copied-main)
  (display "qk-one-entry") (newline)
  (qk-one-entry-main)
  (display "qk-one-entry-written") (newline)
  (qk-one-entry-written-main)
  (display "qk-one-by-a-function") (newline)
  (qk-one-by-a-function-main)
  (display "qk-one-two-steps") (newline)
  (qk-one-two-steps-main)
  (display "qk-one-given-back") (newline)
  (qk-one-given-back-main)
  (display "qk-one-assigned") (newline)
  (qk-one-assigned-main)
  (display "qk-one-loop") (newline)
  (qk-one-loop-main)
  (display "qk-one-promise") (newline)
  (qk-one-promise-main)
  (display "qk-one-closure") (newline)
  (qk-one-closure-main)
  (display "qk-one-list-element") (newline)
  (qk-one-list-element-main)
  (display "qk-one-table-top-level") (newline)
  (qk-one-table-top-level-main)
  (display "qk-one-in-place") (newline)
  (qk-one-in-place-main)
  (display "qk-one-table-in-a-table") (newline)
  (qk-one-table-in-a-table-main)
  (display "qk-one-found") (newline)
  (qk-one-found-main)
  (display "qk-one-rows") (newline)
  (qk-one-rows-main)
  0)
