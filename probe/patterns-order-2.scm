;; Small programs, one form each: arguments in order through recursion, rows, strings, closures and tables; or with elements and calls.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pq-a-and-call-num
(define (pq-a-and-call-num-sq x) (* x x))
(define (pq-a-and-call-num-f x) (let ((r 0)) (if (and (> x 3) (> (pq-a-and-call-num-sq x) 20)) (set! r 1)) r))
(define (pq-a-and-call-num-main) (display (pq-a-and-call-num-f 5)) (newline) (display (pq-a-and-call-num-f 4)) (newline) 0)

;; pq-a-or-bool-param
(define (pq-a-or-bool-param-f a b) (if (or a (not b)) 1 0))
(define (pq-a-or-bool-param-g a b) (or a b))
(define (pq-a-or-bool-param-main) (display (pq-a-or-bool-param-f #f #t)) (newline) (display (if (pq-a-or-bool-param-g #f #t) 1 0)) (newline) 0)

;; pq-a-or-call-num
(define (pq-a-or-call-num-sq x) (* x x))
(define (pq-a-or-call-num-f x) (or (and (> x 3) (pq-a-or-call-num-sq x)) 1))
(define (pq-a-or-call-num-main) (display (pq-a-or-call-num-f 5)) (newline) (display (pq-a-or-call-num-f 1)) (newline) 0)

;; pq-a-or-nested-let
(define (pq-a-or-nested-let-f x) (let ((y (or (and (< x 0) (- x)) x))) (* y (or (and (> y 5) 5) y))))
(define (pq-a-or-nested-let-main) (display (pq-a-or-nested-let-f -3)) (newline) (display (pq-a-or-nested-let-f 9)) (newline) 0)

;; pq-a-or-param-vec
(define (pq-a-or-param-vec-f v i n) (or (and (< i n) (vector-ref v i)) 0))
(define (pq-a-or-param-vec-main) (display (pq-a-or-param-vec-f (vector 4 5) 1 2)) (newline) (display (pq-a-or-param-vec-f (vector 4 5) 2 2)) (newline) 0)

;; pq-a-or-search
(define (pq-a-or-search-find v x lo hi) (if (>= lo hi) -1 (if (= (vector-ref v lo) x) lo (pq-a-or-search-find v x (+ lo 1) hi))))
(define (pq-a-or-search-f v) (let ((i (pq-a-or-search-find v 7 0 3))) (or (and (>= i 0) i) 99)))
(define (pq-a-or-search-main) (display (pq-a-or-search-f (vector 1 7 3))) (newline) (display (pq-a-or-search-f (vector 1 2 3))) (newline) 0)

;; pq-a-order-hash
(define pq-a-order-hash-h (make-hash))
(define (pq-a-order-hash-cnt! k) (hash-set! pq-a-order-hash-h k (+ 1 (hash-ref pq-a-order-hash-h k 0))) (hash-ref pq-a-order-hash-h k 0))
(define (pq-a-order-hash-main) (display (+ (* 100 (pq-a-order-hash-cnt! 1)) (* 10 (pq-a-order-hash-cnt! 1)) (pq-a-order-hash-cnt! 2))) (newline) (display (hash-count pq-a-order-hash-h)) (newline) 0)

;; pq-a-order-named-let
(define pq-a-order-named-let-n 0)
(define (pq-a-order-named-let-tick) (set! pq-a-order-named-let-n (+ pq-a-order-named-let-n 1)) pq-a-order-named-let-n)
(define (pq-a-order-named-let-main) (display (let loop ((i 0) (acc 0)) (if (= i 3) acc (loop (+ i 1) (+ (* acc 10) (- (* 3 (pq-a-order-named-let-tick)) (pq-a-order-named-let-tick))))))) (newline) 0)

;; pq-a-order-parser
(define pq-a-order-parser-pos 0)
(define (pq-a-order-parser-next s) (let ((c (vector-ref s pq-a-order-parser-pos))) (set! pq-a-order-parser-pos (+ pq-a-order-parser-pos 1)) c))
(define (pq-a-order-parser-expr s) (let ((c (pq-a-order-parser-next s))) (if (< c 10) c (if (= c 10) (+ (pq-a-order-parser-expr s) (pq-a-order-parser-expr s)) (- (pq-a-order-parser-expr s) (pq-a-order-parser-expr s))))))
(define (pq-a-order-parser-main) (display (pq-a-order-parser-expr (vector 11 10 5 3 11 9 4))) (newline) 0)

;; pq-a-order-real-int
(define pq-a-order-real-int-s 0.5)
(define (pq-a-order-real-int-up) (set! pq-a-order-real-int-s (* pq-a-order-real-int-s 2.0)) pq-a-order-real-int-s)
(define (pq-a-order-real-int-main) (display (+ (* 3 (pq-a-order-real-int-up)) (pq-a-order-real-int-up) 1)) (newline) (display (max (pq-a-order-real-int-up) (pq-a-order-real-int-up))) (newline) 0)

;; pq-a-order-rec-vec
(define (pq-a-order-rec-vec-build! v lo hi) (if (>= lo hi) 0 (let ((m (quotient (+ lo hi) 2))) (vector-set! v m (+ (vector-ref v m) 1)) (+ 1 (pq-a-order-rec-vec-build! v lo m) (pq-a-order-rec-vec-build! v (+ m 1) hi)))))
(define (pq-a-order-rec-vec-main) (let ((v (make-vector 10 0))) (display (pq-a-order-rec-vec-build! v 0 10)) (newline) (display (vector-ref v 9)) (newline)) 0)

;; pq-a-order-row-ref
(define (pq-a-order-row-ref-bump! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) (vector-ref v 0))
(define (pq-a-order-row-ref-main) (let ((v (vector 0 10 20 30))) (display (+ (vector-ref v (pq-a-order-row-ref-bump! v)) (* 100 (vector-ref v (pq-a-order-row-ref-bump! v))))) (newline)) 0)

;; pq-a-order-string
(define pq-a-order-string-n 0)
(define (pq-a-order-string-tick) (set! pq-a-order-string-n (+ pq-a-order-string-n 1)) pq-a-order-string-n)
(define (pq-a-order-string-main) (display (string-append (number->string (pq-a-order-string-tick)) "-" (number->string (pq-a-order-string-tick)))) (newline) 0)

;; pq-c-capture-widen
(define (pq-c-capture-widen-each f n) (do ((i 0 (+ i 1))) ((= i n)) (f i)))
(define (pq-c-capture-widen-up g) (g 1) 1)
(define (pq-c-capture-widen-main) (let ((s 0)) (pq-c-capture-widen-each (lambda (i) (set! s (+ s (* 0.5 i)))) 4) (display (+ s (* 10 (pq-c-capture-widen-up (lambda (i) (set! s (+ s i))))) s)) (newline)) 0)

;; pq-c-or-more
(define (pq-c-or-more-sign x) (cond ((< x 0) -1) ((> x 0) 1) (else 0)))
(define (pq-c-or-more-h x) (or (and (not (= x 0)) (pq-c-or-more-sign x)) 9))
(define (pq-c-or-more-main) (display (pq-c-or-more-h -4)) (newline) (display (pq-c-or-more-h 0)) (newline) 0)

;; pq-c-length: the length of a vector, beside an argument that gives the variable another
(define (pq-c-length-pair a b) (+ (* 10 a) b))
(define (pq-c-length-run n) (let ((v (make-vector n 1))) (pq-c-length-pair (begin (set! v (make-vector (+ n 4) 0)) 1) (vector-length v))))
(define (pq-c-length-main) (display (pq-c-length-run 3)) (newline) 0)

;; pq-c-same-name
(define (pq-c-same-name-each f n) (do ((i 0 (+ i 1))) ((= i n)) (f i)))
(define (pq-c-same-name-run n) (let ((s 0)) (pq-c-same-name-each (lambda (i) (set! s (+ s i))) n) s))
(define (pq-c-same-name-integ f a h n) (do ((i 0 (+ i 1)) (s 0 (+ s (* h (f (+ a (* i h))))))) ((= i n) s)))
(define (pq-c-same-name-main) (display (pq-c-same-name-run 4)) (newline) (display (pq-c-same-name-integ (lambda (x) (* x x)) 0.0 0.1 10)) (newline) 0)

;; pq-d-table-vector-first: the vector written is the one that the table had before the value was worked out, by a function, a closure, a promise or on the spot
(define (pq-d-table-vector-first-exchange! t j k) (let ((v (hash-ref t j))) (hash-set! t j (hash-ref t k)) (hash-set! t k v)))
(define (pq-d-table-vector-first-table n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.0)) (hash-set! h 2 (make-vector n 0.0)) h))
(define (pq-d-table-vector-first-seen h) (+ (vector-ref (hash-ref h 1) 0) (* 100.0 (vector-ref (hash-ref h 2) 0)) (* 0.5 (vector-ref (hash-ref h 1) 1))))
(define (pq-d-table-vector-first-first-and! h b) (pq-d-table-vector-first-exchange! h 2 1) b)
(define (pq-d-table-vector-first-f h) (vector-set! (hash-ref h 2) 0 (+ (vector-ref (pq-d-table-vector-first-first-and! h (vector 1.0 2.0)) 1) 0.5)) (pq-d-table-vector-first-seen h))
(define (pq-d-table-vector-first-g h) (let ((g (lambda (x) (pq-d-table-vector-first-exchange! h 2 1) x))) (vector-set! (hash-ref h 2) 0 (g 1.5)) (pq-d-table-vector-first-seen h)))
(define (pq-d-table-vector-first-h h) (let ((p (delay (begin (pq-d-table-vector-first-exchange! h 2 1) 1.5)))) (vector-set! (hash-ref h 2) 0 (force p)) (pq-d-table-vector-first-seen h)))
(define (pq-d-table-vector-first-k h) (vector-set! (hash-ref h 2) 0 (begin (pq-d-table-vector-first-exchange! h 2 1) 1.5)) (pq-d-table-vector-first-seen h))
(define (pq-d-table-vector-first-main) (display (pq-d-table-vector-first-f (pq-d-table-vector-first-table 4))) (display " ") (display (pq-d-table-vector-first-g (pq-d-table-vector-first-table 4))) (display " ") (display (pq-d-table-vector-first-h (pq-d-table-vector-first-table 4))) (display " ") (display (pq-d-table-vector-first-k (pq-d-table-vector-first-table 4))) (newline) 0)

;; pq-d-table-vector-replaced: ... also where the table gets a new one: written, read, filled
(define (pq-d-table-vector-replaced-table n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.0)) (hash-set! h 2 (make-vector n 0.0)) h))
(define (pq-d-table-vector-replaced-seen h) (+ (vector-ref (hash-ref h 1) 0) (* 100.0 (vector-ref (hash-ref h 2) 0)) (* 0.5 (vector-ref (hash-ref h 1) 1))))
(define (pq-d-table-vector-replaced-f h) (let* ((old (hash-ref h 2)) (g (lambda (x) (hash-set! h 2 (make-vector 4 5.0)) x))) (vector-set! (hash-ref h 2) 0 (g 1.5)) (+ (pq-d-table-vector-replaced-seen h) (vector-ref old 0))))
(define (pq-d-table-vector-replaced-g h) (let ((g (lambda (i) (hash-set! h 2 (make-vector 4 5.0)) i))) (vector-set! (hash-ref h 2) 1 7.0) (+ (vector-ref (hash-ref h 2) (g 1)) (pq-d-table-vector-replaced-seen h))))
(define (pq-d-table-vector-replaced-h h) (let* ((old (hash-ref h 2)) (g (lambda (x) (hash-set! h 2 (make-vector 4 5.0)) x))) (vector-fill! (hash-ref h 2) (g 1.5)) (+ (pq-d-table-vector-replaced-seen h) (vector-ref old 3))))
(define (pq-d-table-vector-replaced-main) (display (pq-d-table-vector-replaced-f (pq-d-table-vector-replaced-table 4))) (display " ") (display (pq-d-table-vector-replaced-g (pq-d-table-vector-replaced-table 4))) (display " ") (display (pq-d-table-vector-replaced-h (pq-d-table-vector-replaced-table 4))) (newline) 0)

;; pq-d-table-of-tables: a table that a table or an array has, and the row of a matrix in a table
(define (pq-d-table-of-tables-table n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.0)) (hash-set! h 2 (make-vector n 0.0)) h))
(define (pq-d-table-of-tables-seen h) (+ (vector-ref (hash-ref h 1) 0) (* 100.0 (vector-ref (hash-ref h 2) 0)) (* 0.5 (vector-ref (hash-ref h 1) 1))))
(define (pq-d-table-of-tables-f h) (let ((ts (make-hash)) (o (pq-d-table-of-tables-table 4))) (hash-set! ts 0 h) (let ((g (lambda (v) (hash-set! ts 0 o) v))) (hash-set! (hash-ref ts 0) 1 (g (make-vector 4 3.0)))) (+ (pq-d-table-of-tables-seen h) (* 10.0 (pq-d-table-of-tables-seen o)))))
(define (pq-d-table-of-tables-g h) (let* ((o (pq-d-table-of-tables-table 4)) (ts (vector h o)) (g (lambda (x) (vector-set! ts 0 (vector-ref ts 1)) x))) (vector-set! (hash-ref (vector-ref ts 0) 2) 0 (g 1.5)) (+ (pq-d-table-of-tables-seen h) (* 10.0 (pq-d-table-of-tables-seen o)))))
(define (pq-d-table-of-tables-h h) (let* ((m (vector (make-vector 4 0.0) (make-vector 4 1.0))) (m2 (vector (make-vector 4 2.0) (make-vector 4 3.0))) (hm (make-hash))) (hash-set! hm 0 m) (let ((g (lambda (x) (hash-set! hm 0 m2) x))) (vector-set! (vector-ref (hash-ref hm 0) 1) 0 (g 1.5))) (+ (vector-ref (vector-ref m 1) 0) (* 100.0 (vector-ref (vector-ref m2 1) 0)))))
(define (pq-d-table-of-tables-main) (display (pq-d-table-of-tables-f (pq-d-table-of-tables-table 4))) (display " ") (display (pq-d-table-of-tables-g (pq-d-table-of-tables-table 4))) (display " ") (display (pq-d-table-of-tables-h (pq-d-table-of-tables-table 4))) (newline) 0)

;; pq-d-table-in-a-loop: ... in the body, the step and the test of a do, and in a loop inside an expression
(define (pq-d-table-in-a-loop-exchange! t j k) (let ((v (hash-ref t j))) (hash-set! t j (hash-ref t k)) (hash-set! t k v)))
(define (pq-d-table-in-a-loop-table n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.0)) (hash-set! h 2 (make-vector n 0.0)) h))
(define (pq-d-table-in-a-loop-seen h) (+ (vector-ref (hash-ref h 1) 0) (* 100.0 (vector-ref (hash-ref h 2) 0)) (* 0.5 (vector-ref (hash-ref h 1) 1))))
(define (pq-d-table-in-a-loop-f h) (let ((g (lambda (x) (pq-d-table-in-a-loop-exchange! h 2 1) x))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! (hash-ref h 2) (quotient i 2) (g (+ i 1.5)))) (pq-d-table-in-a-loop-seen h)))
(define (pq-d-table-in-a-loop-g h) (let ((g (lambda (x) (pq-d-table-in-a-loop-exchange! h 2 1) x)) (b (make-vector 4 0.0))) (do ((i 0 (begin (vector-set! (hash-ref h 2) (quotient i 2) (g 1.5)) (+ i 1)))) ((= i 3)) (vector-set! b i 0.5)) (+ (pq-d-table-in-a-loop-seen h) (vector-ref b 2))))
(define (pq-d-table-in-a-loop-h h) (let ((g (lambda (x) (pq-d-table-in-a-loop-exchange! h 2 1) x)) (b (make-vector 4 0.0))) (do ((i 0 (+ i 1))) ((begin (vector-set! (hash-ref h 2) 0 (g (+ i 1.5))) (= i 2))) (vector-set! b i 0.5)) (+ (pq-d-table-in-a-loop-seen h) (vector-ref b 1))))
(define (pq-d-table-in-a-loop-k h) (let ((g (lambda (x) (pq-d-table-in-a-loop-exchange! h 2 1) x))) (+ (let loop ((i 0) (s 0.0)) (if (= i 3) s (loop (begin (vector-set! (hash-ref h 2) (quotient i 2) (g 1.5)) (+ i 1)) (+ s 1.0)))) (pq-d-table-in-a-loop-seen h))))
(define (pq-d-table-in-a-loop-main) (display (pq-d-table-in-a-loop-f (pq-d-table-in-a-loop-table 4))) (display " ") (display (pq-d-table-in-a-loop-g (pq-d-table-in-a-loop-table 4))) (display " ") (display (pq-d-table-in-a-loop-h (pq-d-table-in-a-loop-table 4))) (display " ") (display (pq-d-table-in-a-loop-k (pq-d-table-in-a-loop-table 4))) (newline) 0)

;; pq-d-other-holders-first: the vector of a list whose variable gets another, of a function of the program, under a key that is assigned, one of two
(define (pq-d-other-holders-first-exchange! t j k) (let ((v (hash-ref t j))) (hash-set! t j (hash-ref t k)) (hash-set! t k v)))
(define (pq-d-other-holders-first-table n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.0)) (hash-set! h 2 (make-vector n 0.0)) h))
(define (pq-d-other-holders-first-seen h) (+ (vector-ref (hash-ref h 1) 0) (* 100.0 (vector-ref (hash-ref h 2) 0)) (* 0.5 (vector-ref (hash-ref h 1) 1))))
(define pq-d-other-holders-first-top (pq-d-other-holders-first-table 4))
(define (pq-d-other-holders-first-row k) (hash-ref pq-d-other-holders-first-top k))
(define (pq-d-other-holders-first-f h) (let* ((c (make-vector 4 2.0)) (l (list (hash-ref h 1) c)) (l2 (list c (hash-ref h 1)))) (vector-set! (car l) 0 (begin (set! l l2) 1.5)) (+ (pq-d-other-holders-first-seen h) (vector-ref c 0) (vector-ref (car l) 1))))
(define (pq-d-other-holders-first-g h) (let ((g (lambda (x) (pq-d-other-holders-first-exchange! pq-d-other-holders-first-top 2 1) x))) (vector-set! (pq-d-other-holders-first-row 2) 0 (g 1.5)) (+ (pq-d-other-holders-first-seen pq-d-other-holders-first-top) (pq-d-other-holders-first-seen h))))
(define (pq-d-other-holders-first-h h) (let ((k 2)) (vector-set! (hash-ref h k) 0 (begin (set! k 1) 1.5)) (+ k (pq-d-other-holders-first-seen h))))
(define (pq-d-other-holders-first-k h n) (let ((g (lambda (x) (pq-d-other-holders-first-exchange! h 2 1) x)) (b (make-vector 4 0.0))) (vector-set! (if (> n 3) (hash-ref h 2) b) 0 (g 1.5)) (+ (pq-d-other-holders-first-seen h) (vector-ref b 0))))
(define (pq-d-other-holders-first-main) (display (pq-d-other-holders-first-f (pq-d-other-holders-first-table 4))) (display " ") (display (pq-d-other-holders-first-g (pq-d-other-holders-first-table 4))) (display " ") (display (pq-d-other-holders-first-h (pq-d-other-holders-first-table 4))) (display " ") (display (pq-d-other-holders-first-k (pq-d-other-holders-first-table 4) 4)) (display " ") (display (pq-d-other-holders-first-k (pq-d-other-holders-first-table 4) 2)) (newline) 0)

;; pq-d-let-in-a-step: a let in the middle of what a step of a do computes, where the result of the loop is a statement
(define (pq-d-let-in-a-step-f b) (do ((i 0 (+ i 1)) (s 0.0 (+ s (let ((y (* 0.5 i))) (+ y y))))) ((= i 3) (vector-set! b 1 s)) (vector-set! b 0 0.5)) (vector-ref b 1))
(define (pq-d-let-in-a-step-g b) (let ((g (lambda (x) (vector-set! b 0 7.0) x))) (do ((i 0 (+ i 1)) (s 0.0 (+ s (let ((a (* 2.0 i))) (+ a (g 1.5)))))) ((= i 3) (vector-set! b 1 s)) (vector-set! b 0 0.5)) (+ (vector-ref b 0) (vector-ref b 1))))
(define (pq-d-let-in-a-step-main) (display (pq-d-let-in-a-step-f (make-vector 4 1.0))) (display " ") (display (pq-d-let-in-a-step-g (make-vector 4 1.0))) (newline) 0)

;; pq-d-let-in-an-expression: the values of a let in the middle of an expression, and those of a lambda called on the spot, one after the other
(define pq-d-let-in-an-expression-count 0)
(define (pq-d-let-in-an-expression-tick) (set! pq-d-let-in-an-expression-count (+ pq-d-let-in-an-expression-count 1)) pq-d-let-in-an-expression-count)
(define (pq-d-let-in-an-expression-put! v x) (vector-set! v 0 x) x)
(define (pq-d-let-in-an-expression-f n) (+ n (let ((a (pq-d-let-in-an-expression-tick)) (b (* 2 pq-d-let-in-an-expression-count))) (+ a (* 10 b)))))
(define (pq-d-let-in-an-expression-g w) (* 2 (let ((a (pq-d-let-in-an-expression-put! w 5.0)) (v (make-vector 2 (vector-ref w 0))) (b (pq-d-let-in-an-expression-put! w 7.0)) (c (vector-ref w 0))) (+ a (* 10 b) (* 100 c) (* 1000 (vector-ref v 1))))))
(define (pq-d-let-in-an-expression-h n) (+ n ((lambda (a b) (+ a (* 10 b))) (pq-d-let-in-an-expression-tick) (* 2 pq-d-let-in-an-expression-count))))
(define (pq-d-let-in-an-expression-k n) (if (> (let ((a (pq-d-let-in-an-expression-tick)) (b (* 2 pq-d-let-in-an-expression-count))) (- (* 3 a) b)) n) 10 20))
(define (pq-d-let-in-an-expression-main) (display (pq-d-let-in-an-expression-f 1)) (display " ") (display (pq-d-let-in-an-expression-g (vector 1.0 2.0))) (display " ") (display (pq-d-let-in-an-expression-h 1)) (display " ") (display (pq-d-let-in-an-expression-k 0)) (display " ") (display (pq-d-let-in-an-expression-f 2)) (display " ") (display pq-d-let-in-an-expression-count) (newline) 0)

;; pq-d-loop-that-is-a-function: ... and the first and the next values of a loop that calls itself in the middle of an expression, or in two places
(define pq-d-loop-that-is-a-function-count 0)
(define (pq-d-loop-that-is-a-function-tick) (set! pq-d-loop-that-is-a-function-count (+ pq-d-loop-that-is-a-function-count 1)) pq-d-loop-that-is-a-function-count)
(define (pq-d-loop-that-is-a-function-put! v x) (vector-set! v 0 x) x)
(define (pq-d-loop-that-is-a-function-say x) (display x) (display " ") x)
(define (pq-d-loop-that-is-a-function-f n) (let lp ((i 0) (a 0) (b 0)) (if (> i n) (+ a (* 10 b)) (+ 1 (lp (+ i 1) (pq-d-loop-that-is-a-function-say (+ a i)) (pq-d-loop-that-is-a-function-say (+ b 2)))))))
(define (pq-d-loop-that-is-a-function-g n) (let lp ((i 0) (a (pq-d-loop-that-is-a-function-tick)) (b (* 2 pq-d-loop-that-is-a-function-count))) (if (> i n) (+ a (* 100 b)) (- (lp (+ i 1) (+ a (pq-d-loop-that-is-a-function-tick)) (+ b (* 2 pq-d-loop-that-is-a-function-count))) 1))))
(define (pq-d-loop-that-is-a-function-h n) (let lp ((i 0) (a 0) (b (pq-d-loop-that-is-a-function-tick))) (cond ((> i n) (+ a (* 100 b))) ((even? i) (lp (+ i 1) (+ a (pq-d-loop-that-is-a-function-tick)) (+ b (* 2 pq-d-loop-that-is-a-function-count)))) (else (lp (+ i 2) (+ a pq-d-loop-that-is-a-function-count) (+ b (pq-d-loop-that-is-a-function-tick)))))))
(define (pq-d-loop-that-is-a-function-k w) (let lp ((i 0) (a 0.0) (b 0.0)) (if (= i 3) (+ a (* 100 b)) (+ 0.5 (lp (+ i 1) (pq-d-loop-that-is-a-function-put! w (+ a i)) (+ b (vector-ref w 0)))))))
(define (pq-d-loop-that-is-a-function-tree i a) (let lp ((i i) (a a)) (if (= i 3) (+ a pq-d-loop-that-is-a-function-count) (+ (lp (+ i 1) (+ a (pq-d-loop-that-is-a-function-tick))) (* 2 (lp (+ i 1) (+ a pq-d-loop-that-is-a-function-count)))))))
(define (pq-d-loop-that-is-a-function-main) (display (pq-d-loop-that-is-a-function-f 2)) (display " ") (display (pq-d-loop-that-is-a-function-g 2)) (display " ") (display (pq-d-loop-that-is-a-function-h 5)) (display " ") (display (pq-d-loop-that-is-a-function-k (vector 1.0 2.0))) (display " ") (display (pq-d-loop-that-is-a-function-tree 0 0)) (display " ") (display pq-d-loop-that-is-a-function-count) (newline) 0)

;; pq-d-loop-with-a-row-in-a-box: a loop whose variable may be a row that every place of an array has, and whose steps touch one another
(define (pq-d-loop-with-a-row-in-a-box-put! v x) (vector-set! v 0 x) x)
(define (pq-d-loop-with-a-row-in-a-box-scaled v c n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* c (vector-ref v i))))))
(define (pq-d-loop-with-a-row-in-a-box-f m g n) (let lp ((k 0) (v (if (> n 5) (vector-ref m 1) g)) (a 0.0)) (if (= k 3) a (lp (+ k 1) (pq-d-loop-with-a-row-in-a-box-scaled g 1.5 n) (+ (* 0.5 a) (pq-d-loop-with-a-row-in-a-box-put! v (+ 1.0 a)))))))
(define (pq-d-loop-with-a-row-in-a-box-main) (let* ((n 3) (m (make-vector 2 (make-vector n 2.0))) (g (make-vector n 3.0))) (display (pq-d-loop-with-a-row-in-a-box-f m g n)) (display " ") (display (vector-ref g 0)) (vector-set! (vector-ref m 1) 0 5.0) (display " ") (display (vector-ref (vector-ref m 0) 0)) (newline) 0))

;; pq-d-recursion-by-itself: a local function that uses nothing but itself, called from another one
(define pq-d-recursion-by-itself-count 0)
(define (pq-d-recursion-by-itself-tick) (set! pq-d-recursion-by-itself-count (+ pq-d-recursion-by-itself-count 1)) pq-d-recursion-by-itself-count)
(define (pq-d-recursion-by-itself-f n) (define (go i) (if (= i 0) 0 (+ 1 (go (- i 1))))) (+ n (let ((a (pq-d-recursion-by-itself-tick)) (b 2)) (go (+ a b)))))
(define (pq-d-recursion-by-itself-g n) (let go ((i 3)) (if (< i 1) 0 (+ 1 ((lambda (a) (go (- i a))) 1)))))
(define (pq-d-recursion-by-itself-app h x) (h x))
(define (pq-d-recursion-by-itself-h n) (let go ((i n)) (if (< i 1) 0 (+ 1 (pq-d-recursion-by-itself-app go (- i 1))))))
(define (pq-d-recursion-by-itself-k n) (let go ((i n)) (if (< i 1) 0 (let in ((j 2)) (if (= j 0) (+ 1 (go (- i 1))) (+ 1 (in (- j 1))))))))
(define (pq-d-recursion-by-itself-main) (display (pq-d-recursion-by-itself-f 1)) (display " ") (display (pq-d-recursion-by-itself-g 3)) (display " ") (display (pq-d-recursion-by-itself-h 4)) (display " ") (display (pq-d-recursion-by-itself-k 3)) (display " ") (display pq-d-recursion-by-itself-count) (newline) 0)

;; pq-d-row-in-a-loop-head: a row or a vector handed to a function, by a step or the test of a do, beside an argument that writes something
(define (pq-d-row-in-a-loop-head-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-row-in-a-loop-head-fill! v z) (vector-fill! v (* 0.5 z)) z)
(define (pq-d-row-in-a-loop-head-f m a) (do ((i 0 (+ i 1)) (x 0.0 (+ x (pq-d-row-in-a-loop-head-fill! (vector-ref m 1) (begin (vector-set! a 1 (+ 1.0 i)) (pq-d-row-in-a-loop-head-total a)))))) ((= i 2) x)))
(define (pq-d-row-in-a-loop-head-g m a) (do ((i 0 (+ i 1)) (x 0.0 (let ((r (vector-ref m i))) (pq-d-row-in-a-loop-head-fill! (vector-ref m 1) (begin (vector-set! r 0 7.0) (+ x (pq-d-row-in-a-loop-head-total r))))))) ((= i 2) x)))
(define (pq-d-row-in-a-loop-head-h m a) (do ((i 0 (+ i 1))) ((> (pq-d-row-in-a-loop-head-fill! (vector-ref m 1) (begin (vector-set! a 1 (+ 1.0 i)) (pq-d-row-in-a-loop-head-total a))) 7.0) i) (vector-set! a 0 (+ 0.5 (vector-ref a 0)))))
(define (pq-d-row-in-a-loop-head-main) (let ((m (vector (make-vector 3 2.0) (make-vector 3 1.0))) (a (vector 1.5 0.25))) (for-each (lambda (f) (display (f m a)) (display " ") (display (pq-d-row-in-a-loop-head-total (vector-ref m 1))) (display " ")) (list pq-d-row-in-a-loop-head-f pq-d-row-in-a-loop-head-g pq-d-row-in-a-loop-head-h)) (newline) 0))

;; pq-d-loop-that-hands-its-vector-on: a loop variable that goes on with its own vector, or with a new one by a test, while a later step writes it; two that change places
(define (pq-d-loop-that-hands-its-vector-on-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-loop-that-hands-its-vector-on-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-loop-that-hands-its-vector-on-f n) (let loop ((i 0) (v (vector 1.0 2.0)) (x 0.0)) (if (= i n) x (loop (+ i 1) v (+ x (pq-d-loop-that-hands-its-vector-on-bump! v))))))
(define (pq-d-loop-that-hands-its-vector-on-g n) (do ((i 0 (+ i 1)) (v (make-vector n 1.0) v) (x 0.0 (+ x (pq-d-loop-that-hands-its-vector-on-bump! v)))) ((= i n) (+ x (* 10.0 (pq-d-loop-that-hands-its-vector-on-total v))))))
(define (pq-d-loop-that-hands-its-vector-on-h n) (let loop ((i 0) (v (make-vector n 1.0)) (x 0.0)) (if (= i 4) (+ x (* 10.0 (pq-d-loop-that-hands-its-vector-on-total v))) (loop (+ i 1) (if (= i 1) (make-vector n 2.0) v) (+ x (pq-d-loop-that-hands-its-vector-on-bump! v))))))
(define (pq-d-loop-that-hands-its-vector-on-k n) (do ((i 0 (+ i 1)) (v (make-vector n 1.0) w) (w (make-vector n 5.0) v) (x 0.0 (+ (* 2.0 x) (pq-d-loop-that-hands-its-vector-on-bump! v)))) ((= i 3) (+ x (* 100.0 (pq-d-loop-that-hands-its-vector-on-total v)) (pq-d-loop-that-hands-its-vector-on-total w)))))
(define (pq-d-loop-that-hands-its-vector-on-m a n) (let go ((k 0) (y a)) (if (< k n) (begin (set! y (make-vector n (* 2.0 (vector-ref y 0)))) (+ (vector-ref y k) (go (+ k 1) (if (= k 1) (make-vector n 0.5) y)))) 0.0)))
(define (pq-d-loop-that-hands-its-vector-on-main) (for-each (lambda (f) (display (f 3)) (display " ")) (list pq-d-loop-that-hands-its-vector-on-f pq-d-loop-that-hands-its-vector-on-g pq-d-loop-that-hands-its-vector-on-h pq-d-loop-that-hands-its-vector-on-k)) (display (pq-d-loop-that-hands-its-vector-on-m (make-vector 3 1.0) 3)) (newline) 0)

;; pq-d-row-put-back: a row that is replaced while a parameter or a name still has it, and then put back, or put into two places
(define (pq-d-row-put-back-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-row-put-back-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-row-put-back-f c a) (vector-set! c 0 (vector-ref c 1)) (vector-set! c 1 a) (vector-set! a 0 9.0) (+ (pq-d-row-put-back-total (vector-ref c 1)) (* 100.0 (pq-d-row-put-back-total (vector-ref c 0)))))
(define (pq-d-row-put-back-g c n) (let ((a (vector-ref c 0))) (vector-fill! c (vector-copy a)) (pq-d-row-put-back-bump! (vector-ref c 1)) (vector-set! c 1 a) (pq-d-row-put-back-bump! a) (+ (pq-d-row-put-back-total (vector-ref c 1)) (* 100.0 (pq-d-row-put-back-total (vector-ref c 0))))))
(define (pq-d-row-put-back-main) (let ((m (vector (vector 3.0 0.25) (vector 0.25 1.0 2.0))) (k (vector (vector 3.0 0.25) (vector 0.25 1.0)))) (display (pq-d-row-put-back-f m (vector-ref m 0))) (display " ") (display (pq-d-row-put-back-total (vector-ref m 0))) (display " ") (display (pq-d-row-put-back-g k 2)) (display " ") (display (pq-d-row-put-back-total (vector-ref k 0))) (newline) 0))

(define (main)
  (display "pq-a-and-call-num") (newline)
  (pq-a-and-call-num-main)
  (display "pq-a-or-bool-param") (newline)
  (pq-a-or-bool-param-main)
  (display "pq-a-or-call-num") (newline)
  (pq-a-or-call-num-main)
  (display "pq-a-or-nested-let") (newline)
  (pq-a-or-nested-let-main)
  (display "pq-a-or-param-vec") (newline)
  (pq-a-or-param-vec-main)
  (display "pq-a-or-search") (newline)
  (pq-a-or-search-main)
  (display "pq-a-order-hash") (newline)
  (pq-a-order-hash-main)
  (display "pq-a-order-named-let") (newline)
  (pq-a-order-named-let-main)
  (display "pq-a-order-parser") (newline)
  (pq-a-order-parser-main)
  (display "pq-a-order-real-int") (newline)
  (pq-a-order-real-int-main)
  (display "pq-a-order-rec-vec") (newline)
  (pq-a-order-rec-vec-main)
  (display "pq-a-order-row-ref") (newline)
  (pq-a-order-row-ref-main)
  (display "pq-a-order-string") (newline)
  (pq-a-order-string-main)
  (display "pq-c-capture-widen") (newline)
  (pq-c-capture-widen-main)
  (display "pq-c-or-more") (newline)
  (pq-c-or-more-main)
  (display "pq-c-length") (newline)
  (pq-c-length-main)
  (display "pq-c-same-name") (newline)
  (pq-c-same-name-main)
  (display "pq-d-table-vector-first") (newline)
  (pq-d-table-vector-first-main)
  (display "pq-d-table-vector-replaced") (newline)
  (pq-d-table-vector-replaced-main)
  (display "pq-d-table-of-tables") (newline)
  (pq-d-table-of-tables-main)
  (display "pq-d-table-in-a-loop") (newline)
  (pq-d-table-in-a-loop-main)
  (display "pq-d-other-holders-first") (newline)
  (pq-d-other-holders-first-main)
  (display "pq-d-let-in-a-step") (newline)
  (pq-d-let-in-a-step-main)
  (display "pq-d-let-in-an-expression") (newline)
  (pq-d-let-in-an-expression-main)
  (display "pq-d-loop-that-is-a-function") (newline)
  (pq-d-loop-that-is-a-function-main)
  (display "pq-d-loop-with-a-row-in-a-box") (newline)
  (pq-d-loop-with-a-row-in-a-box-main)
  (display "pq-d-recursion-by-itself") (newline)
  (pq-d-recursion-by-itself-main)
  (display "pq-d-row-in-a-loop-head") (newline)
  (pq-d-row-in-a-loop-head-main)
  (display "pq-d-loop-that-hands-its-vector-on") (newline)
  (pq-d-loop-that-hands-its-vector-on-main)
  (display "pq-d-row-put-back") (newline)
  (pq-d-row-put-back-main)
  0)

;; pq-d-vector-put-after-a-write: a vector put into an array or a list, or stored in one, beside an argument that writes it: the array has what is written
(display "pq-d-vector-put-after-a-write") (newline)
(define (pq-d-vector-put-after-a-write-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-vector-put-after-a-write-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-vector-put-after-a-write-g x m) (+ x (* 10.0 (pq-d-vector-put-after-a-write-total (vector-ref m 1)))))
(define (pq-d-vector-put-after-a-write-h m x) (+ x (* 10.0 (pq-d-vector-put-after-a-write-total (vector-ref m 1)))))
(define (pq-d-vector-put-after-a-write-l x l) (+ x (* 10.0 (pq-d-vector-put-after-a-write-total (cadr l)))))
(define (pq-d-vector-put-after-a-write-f a n) (let ((p (pq-d-vector-put-after-a-write-g (pq-d-vector-put-after-a-write-bump! a) (make-vector 2 a))) (q (pq-d-vector-put-after-a-write-h (vector a a) (pq-d-vector-put-after-a-write-bump! a))) (r (pq-d-vector-put-after-a-write-l (pq-d-vector-put-after-a-write-bump! a) (list a a))) (s (pq-d-vector-put-after-a-write-l (pq-d-vector-put-after-a-write-bump! a) (cons a (list a))))) (list p q r s)))
(define (pq-d-vector-put-after-a-write-s a b) (let ((m (vector a a)) (t (list (pq-d-vector-put-after-a-write-bump! a) (vector a a)))) (vector-set! m (inexact->exact (floor (- (pq-d-vector-put-after-a-write-bump! b) 5.0))) b) (+ (pq-d-vector-put-after-a-write-total (vector-ref m 1)) (* 10.0 (pq-d-vector-put-after-a-write-total (vector-ref (cadr t) 0))) (* 100.0 (car t)))))
(define (pq-d-vector-put-after-a-write-run) (display (car (pq-d-vector-put-after-a-write-f (vector 1.0 2.5 0.5) 3))) (display " ") (display (cadr (pq-d-vector-put-after-a-write-f (vector 1.0 2.5 0.5) 3))) (display " ") (display (caddr (pq-d-vector-put-after-a-write-f (vector 1.0 2.5 0.5) 3))) (display " ") (display (cadddr (pq-d-vector-put-after-a-write-f (vector 1.0 2.5 0.5) 3))) (display " ") (display (pq-d-vector-put-after-a-write-s (vector 1.0 2.5) (vector 5.0 6.0))) (newline) 0)
(pq-d-vector-put-after-a-write-run)

;; pq-d-function-called-at-once: what the function given to map or vector-map reads and writes, beside another argument
(display "pq-d-function-called-at-once") (newline)
(define (pq-d-function-called-at-once-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-function-called-at-once-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-function-called-at-once-g x v) (+ x (* 10.0 (pq-d-function-called-at-once-total v))))
(define (pq-d-function-called-at-once-h v x) (+ x (* 10.0 (pq-d-function-called-at-once-total v))))
(define (pq-d-function-called-at-once-f a) (+ (pq-d-function-called-at-once-g (pq-d-function-called-at-once-bump! a) (vector-map (lambda (k) (* k (vector-ref a 0))) (vector 1 2))) (pq-d-function-called-at-once-g (vector-ref a 0) (vector-map (lambda (k) (+ k (pq-d-function-called-at-once-bump! a))) (vector 1 2))) (pq-d-function-called-at-once-h (vector-map (lambda (k) (+ k (pq-d-function-called-at-once-bump! a))) (vector 1 2)) (vector-ref a 0))))
(define (pq-d-function-called-at-once-m a) (let ((s 0.5)) (+ (* 100.0 s) (car (map (lambda (k) (set! s (+ s k (pq-d-function-called-at-once-bump! a))) s) (list 1 2))) (* 10.0 s))))
(define (pq-d-function-called-at-once-run) (display (pq-d-function-called-at-once-f (vector 1.0 2.5 0.5))) (display " ") (display (pq-d-function-called-at-once-m (vector 1.0 2.5 0.5))) (newline) 0)
(pq-d-function-called-at-once-run)

;; pq-d-loop-handed-what-was-written: ... beside the next values of a loop that is a function, which is called with an array or a list of the vector written
(display "pq-d-loop-handed-what-was-written") (newline)
(define (pq-d-loop-handed-what-was-written-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-loop-handed-what-was-written-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-loop-handed-what-was-written-both m) (+ (* 10.0 (pq-d-loop-handed-what-was-written-total (vector-ref m 0))) (pq-d-loop-handed-what-was-written-total (vector-ref m 1))))
(define (pq-d-loop-handed-what-was-written-f a) (let go ((i 0) (x 0.0) (y (vector (vector-copy a) a))) (if (= i 2) x (+ (pq-d-loop-handed-what-was-written-both y) (go (+ i 1) (+ x (pq-d-loop-handed-what-was-written-bump! a)) (vector (vector-copy a) a))))))
(define (pq-d-loop-handed-what-was-written-g a) (+ 1.0 (let go ((i 0) (y (append (list a) (list a))) (x 0.0)) (if (= i 2) (+ x (* 10.0 (pq-d-loop-handed-what-was-written-total (cadr y)))) (+ 0.5 (go (+ i 1) (append (list a) (list a)) (+ x (pq-d-loop-handed-what-was-written-bump! a))))))))
(define (pq-d-loop-handed-what-was-written-run) (display (pq-d-loop-handed-what-was-written-f (vector 1.0 2.5 0.5))) (display " ") (display (pq-d-loop-handed-what-was-written-g (vector 1.0 2.5 0.5))) (newline) 0)
(pq-d-loop-handed-what-was-written-run)

;; pq-d-copy-of-one-just-made: a copy of a vector that was made for it, also through a function that hands its argument back: that vector, at the type of its place
(display "pq-d-copy-of-one-just-made") (newline)
(define (pq-d-copy-of-one-just-made-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-copy-of-one-just-made-same v) v)
(define (pq-d-copy-of-one-just-made-f m k) (vector-set! m 1 (vector-copy (pq-d-copy-of-one-just-made-same (make-vector k 3)))) (let ((x (vector-copy (pq-d-copy-of-one-just-made-same (make-vector k 1))))) (set! x (vector 0.5 1.5)) (+ (pq-d-copy-of-one-just-made-total x) (pq-d-copy-of-one-just-made-total (vector-ref m 1)) (pq-d-copy-of-one-just-made-total (vector-copy (pq-d-copy-of-one-just-made-same (make-vector 4 2)))))))
(define (pq-d-copy-of-one-just-made-run) (display (pq-d-copy-of-one-just-made-f (vector (vector 0.5 1.5) (vector 2.0 1.0)) 3)) (newline) 0)
(pq-d-copy-of-one-just-made-run)

;; pq-d-written-through-one-made-here: an argument that writes a vector through an array, a row in a row, a list or a table that it makes for itself, or through a name of its own, beside one that reads the vector
(display "pq-d-written-through-one-made-here") (newline)
(define (pq-d-written-through-one-made-here-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-written-through-one-made-here-put! v x) (vector-set! v 1 x) x)
(define (pq-d-written-through-one-made-here-g x y) (+ (* 10.0 x) y))
(define (pq-d-written-through-one-made-here-w! a x) (let ((i (make-vector 2 a))) (vector-set! (vector-ref i 1) 1 x) 1.0))
(define (pq-d-written-through-one-made-here-f a) (+ (* 100.0 (vector-ref a 1)) (let ((i (make-vector 2 a))) (vector-set! (vector-ref i 1) 1 5.0) 1.0)))
(define (pq-d-written-through-one-made-here-h a b) (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((i (vector (vector b a) (vector a b)))) (vector-set! (vector-ref (vector-ref i 0) 1) 1 6.0) (pq-d-written-through-one-made-here-total b))))
(define (pq-d-written-through-one-made-here-l a) (pq-d-written-through-one-made-here-g (vector-ref a 1) (let ((i (vector (vector 0.0 0.0) (vector 0.0 0.0)))) (vector-set! i 1 a) (pq-d-written-through-one-made-here-put! (vector-ref i 1) 7.0))))
(define (pq-d-written-through-one-made-here-m a b) (+ (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((l (list b a))) (vector-set! (cadr l) 1 8.0) 1.0)) (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((h (make-hash))) (hash-set! h 1 a) (vector-set! (hash-ref h 1) 1 9.0) 1.0))))
(define (pq-d-written-through-one-made-here-c a) (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((r (vector-ref (make-vector 2 a) 0))) (do ((k 0 (+ k 1))) ((= k 2)) (vector-set! r k 3.0)) 1.0)))
(define (pq-d-written-through-one-made-here-s a) (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((i (make-vector 2 0.0))) (set! i a) (vector-set! i 1 4.0) 1.0)))
(define (pq-d-written-through-one-made-here-o a) (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (let ((i (vector (vector 0.0 1.0) (vector 2.0 3.0)))) (vector-set! (vector-ref i 1) 1 (vector-ref a 1)) (pq-d-written-through-one-made-here-total (vector-ref i 1)))))
(define (pq-d-written-through-one-made-here-run) (let ((a (vector 1.0 2.5)) (b (vector 3.0 0.5))) (display (pq-d-written-through-one-made-here-f a)) (display " ") (display (pq-d-written-through-one-made-here-h a b)) (display " ") (display (pq-d-written-through-one-made-here-l a)) (display " ") (display (pq-d-written-through-one-made-here-m a b)) (display " ") (display (pq-d-written-through-one-made-here-c a)) (display " ") (display (pq-d-written-through-one-made-here-o a)) (display " ") (display (pq-d-written-through-one-made-here-s a)) (display " ") (display (pq-d-written-through-one-made-here-g (pq-d-written-through-one-made-here-total a) (pq-d-written-through-one-made-here-w! a 2.0))) (display " ") (display (pq-d-written-through-one-made-here-total a)) (display " ") (display (pq-d-written-through-one-made-here-total b)) (newline) 0))
(pq-d-written-through-one-made-here-run)

;; pq-d-array-only-read: a loop that is a function is handed an array, or a list, of a vector written elsewhere, made for each round, and what takes it only reads
(display "pq-d-array-only-read") (newline)
(define (pq-d-array-only-read-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pq-d-array-only-read-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pq-d-array-only-read-sum m) (do ((i 0 (+ i 1)) (s 0.0 (+ s (* (+ i 1) (pq-d-array-only-read-total (vector-ref m i)))))) ((= i (vector-length m)) s)))
(define (pq-d-array-only-read-both l) (+ (pq-d-array-only-read-total (car l)) (* 2.0 (pq-d-array-only-read-total (cadr l)))))
(define (pq-d-array-only-read-f a) (+ 1.0 (let go ((i 0) (y (vector (vector-copy a) a)) (x 0.0)) (if (= i 2) (+ x (* 10.0 (pq-d-array-only-read-sum y))) (+ 0.5 (go (+ i 1) (vector (vector-copy a) a) (+ x (pq-d-array-only-read-bump! a))))))))
(define (pq-d-array-only-read-g a) (+ 1.0 (let go ((i 0) (y (list (vector-copy a) a)) (x 0.0)) (if (= i 2) (+ x (* 10.0 (pq-d-array-only-read-both y))) (+ 0.5 (go (+ i 1) (list (vector-copy a) a) (+ x (pq-d-array-only-read-bump! a))))))))
(define (pq-d-array-only-read-run) (let ((a (vector 1.0 2.5 0.5))) (display (pq-d-array-only-read-f a)) (display " ") (display (pq-d-array-only-read-g a)) (display " ") (display (pq-d-array-only-read-total a)) (newline) 0))
(pq-d-array-only-read-run)

;; pq-d-read-before-the-write: all of a vector is read by equal? or vector-map, a promise is forced, or a vector goes into an array, before a later argument or a later value of the let writes it or puts another into its place
(display "pq-d-read-before-the-write") (newline)
(define pq-d-read-before-the-write-kept (vector 1.5 2.5))
(define (pq-d-read-before-the-write-total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (* (+ i 1) (vector-ref v i))))) ((= i (vector-length v)) s)))
(define (pq-d-read-before-the-write-both v x) (+ (pq-d-read-before-the-write-total v) (* 100.0 x)))
(define (pq-d-read-before-the-write-bump! v) (vector-set! v 1 9.5) 1.0)
(define (pq-d-read-before-the-write-new-row! m) (vector-set! m 1 (vector 0.5 6.5 7.5)) 2.0)
(define (pq-d-read-before-the-write-new! x) (set! pq-d-read-before-the-write-kept (vector x 1.0)) 1.0)
(define (pq-d-read-before-the-write-f v) (pq-d-read-before-the-write-both (vector-map (lambda (x) (* 2.0 x)) v) (pq-d-read-before-the-write-bump! v)))
(define (pq-d-read-before-the-write-g v w) (+ (if (equal? v w) 1.0 2.0) (* 10.0 (pq-d-read-before-the-write-bump! v))))
(define (pq-d-read-before-the-write-h v) (pq-d-read-before-the-write-both (vector 0.5 1.5) (+ (force (delay (vector-ref v 1))) (pq-d-read-before-the-write-bump! v))))
(define (pq-d-read-before-the-write-k m) (let ((p (delay (vector-ref m 1)))) (vector-set! (force p) 0 (pq-d-read-before-the-write-new-row! m)) (+ (pq-d-read-before-the-write-total (vector-ref m 1)) (* 100.0 (pq-d-read-before-the-write-total (force p))))))
(define (pq-d-read-before-the-write-l) (let ((z (vector pq-d-read-before-the-write-kept (vector (pq-d-read-before-the-write-new! 4.5) 2.0)))) (+ (pq-d-read-before-the-write-total (vector-ref z 0)) (* 100.0 (pq-d-read-before-the-write-total (vector-ref z 1))))))
(define (pq-d-read-before-the-write-n v w) (let ((a (if (> (vector-ref v 0) 3.0) (vector 1.0 2.0) w)) (x (begin (vector-set! w 1 0.25) 1.0))) (+ (pq-d-read-before-the-write-total a) (* 100.0 x))))
(define (pq-d-read-before-the-write-run)
  (let ((v (vector 1.5 2.5 3.5)) (m (vector (vector 1.0 2.0 3.0) (vector 4.0 5.0 6.0))))
    (display (pq-d-read-before-the-write-f v)) (display " ") (display (pq-d-read-before-the-write-g (vector 1.5 2.5) (vector 1.5 2.5))) (display " ") (display (pq-d-read-before-the-write-h (vector 1.5 2.5))) (display " ") (display (pq-d-read-before-the-write-k m)) (display " ")
    (display (pq-d-read-before-the-write-l)) (display " ") (display (pq-d-read-before-the-write-total pq-d-read-before-the-write-kept)) (display " ") (display (pq-d-read-before-the-write-n v (vector 3.0 4.0))) (newline) 0))
(pq-d-read-before-the-write-run)

;; pq-d-entry-or-default: (hash-ref h k d), where the key or the default does something, each once, and a default that is a function, called where there is no entry
(display "pq-d-entry-or-default") (newline)
(define pq-d-entry-or-default-n 0)
(define (pq-d-entry-or-default-next!) (set! pq-d-entry-or-default-n (+ pq-d-entry-or-default-n 1)) pq-d-entry-or-default-n)
(define pq-d-entry-or-default-memo (make-hash))
(define (pq-d-entry-or-default-fib k)
  (hash-ref pq-d-entry-or-default-memo k
            (lambda ()
              (let ((v (if (< k 2) k (+ (pq-d-entry-or-default-fib (- k 1)) (pq-d-entry-or-default-fib (- k 2))))))
                (pq-d-entry-or-default-next!)
                (hash-set! pq-d-entry-or-default-memo k v)
                v))))
(define (pq-d-entry-or-default-row m i n) (hash-ref m i (lambda () (define v (make-vector n 0.5)) (hash-set! m i v) v)))
(define (pq-d-entry-or-default-run)
  (let ((h (make-hash)) (m (make-hash)))
    (hash-set! h 1 10) (hash-set! h 2 20)
    (display (hash-ref h (pq-d-entry-or-default-next!) 0)) (display " ") (display pq-d-entry-or-default-n) (display " ")
    (display (hash-ref h 1 (pq-d-entry-or-default-next!))) (display " ") (display pq-d-entry-or-default-n) (display " ")
    (display (hash-ref h (pq-d-entry-or-default-next!) (pq-d-entry-or-default-next!))) (display " ")
    (display (pq-d-entry-or-default-fib 40)) (display " ") (display pq-d-entry-or-default-n) (display " ") (display (hash-count pq-d-entry-or-default-memo)) (display " ")
    (vector-set! (pq-d-entry-or-default-row m 3 2) 1 9.5)
    (display (vector-ref (pq-d-entry-or-default-row m 3 2) 1)) (display " ") (display (vector-ref (pq-d-entry-or-default-row m 4 2) 1)) (display " ") (display (hash-count m)))
  (newline) 0)
(pq-d-entry-or-default-run)

;; pq-d-replaced-entry-or-default: a function is given a table's entry, or another table where there is none, and puts another one there
(display "pq-d-replaced-entry-or-default") (newline)
(define (pq-d-replaced-entry-or-default-pair a b) (let ((h (make-hash))) (hash-set! h 0 a) (hash-set! h 1 b) h))
(define pq-d-replaced-entry-or-default-t (make-hash))
(define pq-d-replaced-entry-or-default-z (pq-d-replaced-entry-or-default-pair 5 6))
(define (pq-d-replaced-entry-or-default-f p)
  (hash-set! pq-d-replaced-entry-or-default-t 1 (pq-d-replaced-entry-or-default-pair 7 8))
  (display (+ (* 10 (hash-ref p 0)) (hash-ref p 1))) (display " ") 0)
(define (pq-d-replaced-entry-or-default-run)
  (hash-set! pq-d-replaced-entry-or-default-t 1 (pq-d-replaced-entry-or-default-pair 1 2))
  (pq-d-replaced-entry-or-default-f (hash-ref pq-d-replaced-entry-or-default-t 1 pq-d-replaced-entry-or-default-z))
  (pq-d-replaced-entry-or-default-f (hash-ref pq-d-replaced-entry-or-default-t 1 pq-d-replaced-entry-or-default-z))
  (pq-d-replaced-entry-or-default-f (hash-ref pq-d-replaced-entry-or-default-t 2 pq-d-replaced-entry-or-default-z))
  (newline) 0)
(pq-d-replaced-entry-or-default-run)

;; pq-d-vector-for-no-entry: a vector that has a name stands for an entry that is not there, and is written: by a function, where it is chosen, in another table
(display "pq-d-vector-for-no-entry") (newline)
(define pq-d-vector-for-no-entry-z (vector 0.5 6.0))
(define (pq-d-vector-for-no-entry-put! v x) (vector-set! v 0 x) (vector-ref pq-d-vector-for-no-entry-z 0))
(define (pq-d-vector-for-no-entry-run)
  (let ((h (make-hash)) (g (make-hash)) (m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (hash-set! h 1 (vector 1.5 2.5))
    (display (pq-d-vector-for-no-entry-put! (hash-ref h 5 pq-d-vector-for-no-entry-z) 0.25)) (display " ")
    (display (pq-d-vector-for-no-entry-put! (hash-ref h 1 pq-d-vector-for-no-entry-z) 0.75)) (display " ")
    (display (vector-ref (hash-ref h 1) 0)) (display " ")
    (vector-set! (hash-ref h 5 (vector-ref m 1)) 1 8.5) (display (vector-ref (vector-ref m 1) 1)) (display " ")
    (hash-set! g 2 (hash-ref h 5 pq-d-vector-for-no-entry-z)) (vector-set! (hash-ref g 2) 1 9.5)
    (display (vector-ref pq-d-vector-for-no-entry-z 1)))
  (newline) 0)
(pq-d-vector-for-no-entry-run)
