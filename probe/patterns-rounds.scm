;; Small programs, one form each: named lets that ask for their next round
;; at the end of one, in every place where that can be, and what they hand on.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.  As functions that call themselves
;; the long ones would run out of stack.

;; rd-long: 200000 rounds by a cond, a when, a let, an or, and a loop within a loop
(display "rd-long") (newline)
(define (rd-long-up n) (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons (- n i) l)))))
(define (rd-long-split l k) (let loop ((l l) (few '()) (many '())) (cond ((null? l) (+ (length few) (* 10 (length many)))) ((< (modulo (car l) 7) k) (loop (cdr l) (cons (car l) few) many)) (else (loop (cdr l) few (cons (car l) many))))))
(define (rd-long-sum l) (let loop ((l l) (s 0.0)) (if (null? l) s (let ((x (* 0.5 (car l))) (more (cdr l))) (if (even? (car l)) (loop more (+ s x)) (loop more (- s 0.5)))))))
(define (rd-long-any l k) (let loop ((l l)) (if (null? l) #f (or (= (car l) k) (loop (cdr l))))))
(define (rd-long-all l k) (let loop ((l l)) (or (null? l) (and (< (car l) k) (loop (cdr l))))))
(define (rd-long-pairs l) (let next ((l l) (runs 0)) (if (null? l) runs (let skip ((m (cdr l)) (k 1)) (if (or (null? m) (= k 3)) (next m (+ runs 1)) (skip (cdr m) (+ k 1)))))))
(define (rd-long-run)
  (let ((l (rd-long-up 200000)))
    (display (rd-long-split l 3)) (display " ") (display (rd-long-sum l)) (display " ") (display (if (rd-long-any l 199999) 1 0)) (display (if (rd-long-any l -1) 1 0))
    (display (if (rd-long-all l 200001) 1 0)) (display (if (rd-long-all l 200000) 1 0)) (display " ") (display (rd-long-pairs l)) (newline) 0))
(rd-long-run)

;; rd-within: a loop in a loop, that goes on with the one around it, or ends both
(display "rd-within") (newline)
(define (rd-within-find m n x) (let row ((i 0)) (if (= i n) -1 (let col ((j 0)) (cond ((= j n) (row (+ i 1))) ((= (vector-ref m (+ (* i n) j)) x) (+ (* 10 i) j)) (else (col (+ j 1))))))))
(define (rd-within-say m n x) (let row ((i 0)) (when (< i n) (let col ((j 0)) (cond ((= j n) (row (+ i 1))) ((= (vector-ref m (+ (* i n) j)) x) (display "at ") (display i) (display " ") (display j)) (else (col (+ j 1))))))) (display ".") 0)
(define (rd-within-deep n) (let a ((i 0) (s 0)) (if (= i n) s (let b ((j 0) (s s)) (if (= j n) (a (+ i 1) s) (let c ((k 0) (s s)) (cond ((= k n) (b (+ j 1) s)) ((> s 400) (- s)) (else (c (+ k 1) (+ s (* i j k)))))))))))
(define (rd-within-run)
  (let ((m (vector 1 2 3 4 5 6 7 8 9)))
    (display (rd-within-find m 3 6)) (display " ") (display (rd-within-find m 3 10)) (display " ") (rd-within-say m 3 8) (rd-within-say m 3 0) (display " ")
    (display (rd-within-deep 5)) (display " ") (display (rd-within-deep 6)) (newline) 0))
(rd-within-run)

;; rd-places: next values that read one another, or change places
(display "rd-places") (newline)
(define (rd-places-fib n) (let loop ((a 0) (b 1) (i 0)) (if (= i n) a (loop b (+ a b) (+ i 1)))))
(define (rd-places-gcd a b) (let loop ((a a) (b b)) (if (= b 0) a (loop b (modulo a b)))))
(define (rd-places-turn n) (let loop ((a 1.5) (b 2) (c 3.25) (d 4) (i 0)) (if (= i n) (+ a (* 10 b) (* 100 c) (* 1000 d)) (loop c d a b (+ i 1)))))
(define (rd-places-once x n) (let ((k 0)) (define (up!) (set! k (+ k 1)) k) (let loop ((a (up!)) (b 0) (i 0)) (if (= i n) (+ (* 100 a) b x) (loop (+ b (up!)) a (+ i 1))))))
(define (rd-places-run)
  (display (rd-places-fib 40)) (display " ") (display (rd-places-gcd 1071 462)) (display " ") (display (rd-places-turn 3)) (display " ") (display (rd-places-turn 4)) (display " ") (display (rd-places-once 0.5 5)) (newline) 0)
(rd-places-run)

;; rd-vectors: one made in the round, two that change places, a row by the name the round has for it, the best so far
(display "rd-vectors") (newline)
(define (rd-vectors-half v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (* 0.5 (+ (vector-ref v i) (vector-ref v (modulo (+ i 1) n)))))) w))
(define (rd-vectors-rest n) (let loop ((v (vector 8.0 0.0 0.0 4.0)) (k 0)) (let ((w (rd-vectors-half v 4))) (if (= k n) (vector-ref w 0) (loop w (+ k 1))))))
(define (rd-vectors-turns a b n) (let loop ((k 0) (from a) (to b)) (if (= k n) (vector-ref from 1) (let ((x from) (y to)) (do ((i 1 (+ i 1))) ((= i 3)) (vector-set! y i (+ (vector-ref x (- i 1)) (vector-ref x (+ i 1))))) (loop (+ k 1) y x)))))
(define (rd-vectors-table a n b m)
  (let ((d (make-vector (+ n 1) (make-vector (+ m 1) 0))))
    (do ((i 0 (+ i 1))) ((> i n)) (vector-set! d i (make-vector (+ m 1) 0)))
    (do ((j 0 (+ j 1))) ((> j m)) (vector-set! (vector-ref d 0) j j))
    (let loop ((i 1) (up (vector-ref d 0)))
      (if (> i n) (vector-ref up m)
	  (let ((row (vector-ref d i)))
	    (vector-set! row 0 i)
	    (do ((j 1 (+ j 1))) ((> j m))
	      (vector-set! row j (min (+ 1 (vector-ref up j)) (+ 1 (vector-ref row (- j 1))) (+ (vector-ref up (- j 1)) (if (= (vector-ref a (- i 1)) (vector-ref b (- j 1))) 0 1)))))
	    (loop (+ i 1) row))))))
(define (rd-vectors-best m n) (let loop ((i 1) (b (vector-ref m 0))) (if (= i n) (vector-ref b 1) (let ((r (vector-ref m i))) (loop (+ i 1) (if (> (vector-ref r 0) (vector-ref b 0)) r b))))))
(define (rd-vectors-run)
  (display (rd-vectors-rest 5)) (display " ") (display (rd-vectors-turns (vector 1 2 3 4) (vector 1 0 0 4) 5)) (display " ")
  (display (rd-vectors-table (vector 1 2 3 4 5) 5 (vector 1 3 4 4 6 7) 6)) (display " ") (display (rd-vectors-best (vector (vector 1.0 2.0) (vector 5.0 6.5) (vector 3.0 4.0)) 3)) (newline) 0)
(rd-vectors-run)

;; rd-closures: a closure of a round reads that round's list or vector, whenever it is called
(display "rd-closures") (newline)
(define (rd-closures-last l) (let loop ((f (lambda () 0)) (l l)) (cond ((null? l) (f)) ((> (car l) 1) (loop (lambda () (car l)) (cdr l))) (else (loop f (cdr l))))))
(define (rd-closures-before n) (let loop ((f (lambda () 0)) (v (vector 1 2 3)) (k 0)) (if (= k n) (f) (loop (lambda () (vector-ref v 0)) (vector (+ 1 (vector-ref v 0)) 0 0) (+ k 1)))))
(define (rd-closures-chain n) (let loop ((i 0) (f (lambda (x) x))) (cond ((= i n) (f 1)) ((even? i) (loop (+ i 1) (lambda (x) (+ i (f x))))) (else (loop (+ i 1) (lambda (x) (* 2 (f x))))))))
(define (rd-closures-run) (display (rd-closures-last (list 1 5 3 1))) (display " ") (display (rd-closures-before 3)) (display " ") (display (rd-closures-chain 7)) (newline) 0)
(rd-closures-run)

;; rd-tables: two tables that change places from round to round, and next values that see what those before them did
(display "rd-tables") (newline)
(define (rd-tables-turns n) (let ((a (make-hash)) (b (make-hash))) (hash-set! a 100 1) (hash-set! b 100 1) (let loop ((i 0) (h a) (g b)) (if (< i n) (loop (begin (hash-set! h i i) (+ i 1)) g h) (+ (hash-count a) (* 10 (hash-count b)))))))
(define (rd-tables-by-do n) (let ((a (make-hash)) (b (make-hash))) (hash-set! a 100 1) (hash-set! b 100 1) (do ((i 0 (+ i 1)) (h a g) (g b h)) ((= i n) (+ (hash-count a) (* 10 (hash-count b)))) (hash-set! h i i))))
(define (rd-tables-order n)
  (let ((a (make-hash)) (b (make-hash)) (k 0))
    (define (up!) (set! k (+ k 1)) k)
    (hash-set! a 100 1) (hash-set! b 100 1)
    (+ 1 (let loop ((i (up!)) (j (* 100 (up!))) (h a) (g b))
	   (if (< i n) (loop (begin (hash-set! h i k) (+ i (up!))) (+ j (* 10 (up!))) g h) (+ j (* 1000 (hash-count a)) (* 10000 (hash-count b))))))))
(define (rd-tables-run) (display (rd-tables-turns 5)) (display " ") (display (rd-tables-by-do 5)) (display " ") (display (rd-tables-order 9)) (newline) 0)
(rd-tables-run)

;; rd-open: what the loop gives has any type
(display "rd-open") (newline)
(define (rd-open-pick n x y) (let loop ((i 0)) (cond ((= i n) x) ((> i 10) y) (else (loop (+ i 1))))))
(define (rd-open-swing n x y) (let loop ((i 0) (a x) (b y)) (if (= i n) a (loop (+ i 1) b a))))
(define (rd-open-run) (display (rd-open-pick 3 1.5 2.5)) (display " ") (display (rd-open-pick 30 1.5 2.5)) (display " ") (display (rd-open-swing 3 1 2)) (newline) 0)
(rd-open-run)

;; rd-middle: a loop in an expression, a test, a next value and an argument
(display "rd-middle") (newline)
(define (rd-middle-digits n) (let loop ((n n) (k 0)) (if (< n 10) (+ k 1) (loop (quotient n 10) (+ k 1)))))
(define (rd-middle-test v n x) (if (let loop ((i 0)) (cond ((= i n) #f) ((= (vector-ref v i) x) #t) (else (loop (+ i 1))))) (* 2.0 x) (- x)))
(define (rd-middle-next v n) (let loop ((i 0) (s 1.0)) (if (= i n) s (loop (+ i 1) (+ s (* 2.0 (let up ((j 0) (p 0.0)) (if (> j i) p (up (+ j 1) (+ p (vector-ref v j)))))))))))
(define (rd-middle-run)
  (let ((v (vector 1.0 2.0 4.0)))
    (display (+ 1 (* 2 (rd-middle-digits 123456)))) (display " ") (display (rd-middle-test v 3 4.0)) (display " ") (display (rd-middle-test v 3 5.0)) (display " ") (display (rd-middle-next v 3)) (display " ")
    (display (max (let loop ((i 0) (m 0.0)) (if (= i 3) m (loop (+ i 1) (max m (vector-ref v i))))) (let loop ((i 0) (s 0.5)) (if (= i 3) s (loop (+ i 1) (+ s (vector-ref v i))))))) (newline) 0))
(rd-middle-run)

;; rd-boxes: a function that gives a row, the vector it was handed, or one that a loop chooses after something was done
(display "rd-boxes") (newline)
(define (rd-boxes-up! v x) (vector-set! v 1 (+ (vector-ref v 1) x)) (vector-ref v 1))
(define (rd-boxes-one a b m c)
  (vector-set! m 0 b)
  (cond ((> c 0) (vector-set! b 2 1.0) (if (> c 2) (begin (rd-boxes-up! a 1.0) a) (let go ((x a) (i 1)) (if (>= i 3) a (if (> i c) x (go x (+ i 1)))))))
	(else (rd-boxes-up! a (vector-ref b 1)) b)))
(define (rd-boxes-sum v) (+ (vector-ref v 0) (* 2.0 (vector-ref v 1)) (* 4.0 (vector-ref v 2))))
(define (rd-boxes-run c)
  (let ((a (vector 1.5 2.5 3.5)) (b (vector 0.5 0.25 4.0)) (m (vector (vector 0.0 0.0 0.0) (vector 1.0 1.0 1.0))))
    (display (rd-boxes-sum (rd-boxes-one a b m c)))
    (for-each (lambda (v) (display " ") (display (rd-boxes-sum v))) (list a b (vector-ref m 0) (vector-ref m 1))) (newline) 0))
(rd-boxes-run 3)
(rd-boxes-run 1)

;; rd-nobody: nobody asks for the value: that of a call at one end of the loop makes no argument nothing;
;; what a loop gives is a let of a variable spelled like the loop's; a function is handed on, and never called
(display "rd-nobody") (newline)
(define (rd-nobody-put! b x) (vector-set! b 1 (+ (vector-ref b 1) x)) x)
(define (rd-nobody-until b x n) (let go ((k 0)) (when (< k n) (cond ((> k 1) (rd-nobody-put! b x)) (else (go (+ k 1)))))) (vector-ref b 1))
(define (rd-nobody-steps b n) (let go ((k n)) (unless (= k 0) (vector-set! b 0 (+ k (* 2.0 (vector-ref b 0)))) (if (= k 2) (vector-set! b 2 7.5) (go (- k 1))))) (+ (vector-ref b 0) (vector-ref b 2)))
(define (rd-nobody-names b n) (do ((k 0 (+ k 1)) (x 0.25 (+ (* 0.5 x) 1.0))) ((= k n) (let ((k (list 1.5 2.5))) (vector-set! b 1 (+ x (car k))))) (vector-set! b 2 x)) (+ (vector-ref b 1) (vector-ref b 2)))
(define (rd-nobody-calls b n) (let go ((f (lambda (q) (vector-ref b (modulo q 3)))) (k 0) (s 0.5)) (if (< k n) (go (lambda (q) (if (even? q) s 0.0)) (+ k 1) (+ s (vector-ref b k))) s)))
(define (rd-nobody-run) (let ((b (vector 0.5 1.5 2.5))) (display (rd-nobody-until b 2.25 3)) (display " ") (display (rd-nobody-until b 2.25 1)) (display " ") (display (rd-nobody-steps b 4)) (display " ") (display (rd-nobody-names b 3)) (display " ") (display (rd-nobody-calls b 3)) (newline) 0))
(rd-nobody-run)
