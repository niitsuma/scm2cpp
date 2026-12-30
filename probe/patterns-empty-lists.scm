;; Small programs, one form each: the empty list '() as a value.  It has the type of the lists that stand where it does: what is consed onto it, what the other branch gives, what the variable gets later.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qs-recursion: the end of a recursion
(display "qs-recursion") (newline)
(define (qs-recursion-down n) (if (= n 0) '() (cons n (qs-recursion-down (- n 1)))))
(define (qs-recursion-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-recursion-run) (qs-recursion-show (qs-recursion-down 4)) (qs-recursion-show (qs-recursion-down 0)) (newline) 0)
(qs-recursion-run)

;; qs-loop: where a loop starts, and what it gives back
(display "qs-loop") (newline)
(define (qs-loop-rev l) (let loop ((l l) (r '())) (if (null? l) r (loop (cdr l) (cons (car l) r)))))
(define (qs-loop-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-loop-run) (qs-loop-show (qs-loop-rev (list 1.5 2.5 3.5))) (newline) 0)
(qs-loop-run)

;; qs-do-loop: a variable of a do
(display "qs-do-loop") (newline)
(define (qs-do-loop-squares n) (do ((i 0 (+ i 1)) (l '() (cons (* i i) l))) ((= i n) l)))
(define (qs-do-loop-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-do-loop-run) (qs-do-loop-show (qs-do-loop-squares 5)) (qs-do-loop-show (qs-do-loop-squares 0)) (newline) 0)
(qs-do-loop-run)

;; qs-append-by-hand: two lists, one of them empty
(display "qs-append-by-hand") (newline)
(define (qs-append-by-hand-app a b) (if (null? a) b (cons (car a) (qs-append-by-hand-app (cdr a) b))))
(define (qs-append-by-hand-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-append-by-hand-run) (qs-append-by-hand-show (qs-append-by-hand-app (list 1 2) (list 3))) (qs-append-by-hand-show (qs-append-by-hand-app '() (list 4 5))) (qs-append-by-hand-show (qs-append-by-hand-app (list 6) '())) (qs-append-by-hand-show (qs-append-by-hand-app '() '())) (newline) 0)
(qs-append-by-hand-run)

;; qs-append: append of the empty list, and onto it
(display "qs-append") (newline)
(define (qs-append-twice l) (append '() l l '()))
(define (qs-append-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-append-run) (qs-append-show (qs-append-twice (list 1 2))) (qs-append-show (append '() '())) (newline) 0)
(qs-append-run)

;; qs-filter: the function of a filter is a value
(display "qs-filter") (newline)
(define (qs-filter-keep f l) (cond ((null? l) '()) ((f (car l)) (cons (car l) (qs-filter-keep f (cdr l)))) (else (qs-filter-keep f (cdr l)))))
(define (qs-filter-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-filter-run) (let ((k 2)) (qs-filter-show (qs-filter-keep (lambda (x) (> x k)) (list 1 5 2 7)))) (newline) 0)
(qs-filter-run)

;; qs-map: map over it, and to it
(display "qs-map") (newline)
(define (qs-map-dbl l) (map (lambda (x) (* 2 x)) l))
(define (qs-map-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-map-run) (qs-map-show (qs-map-dbl '())) (qs-map-show (qs-map-dbl (list 1 2))) (for-each (lambda (l) (display (if (null? l) 1 0))) (map (lambda (x) (if (> x 1) (list x) '())) (list 1 2 3))) (newline) 0)
(qs-map-run)

;; qs-variable: a variable that starts with it: a stack
(display "qs-variable") (newline)
(define (qs-variable-top s) (car s))
(define (qs-variable-run) (let ((s '())) (set! s (cons 1.5 s)) (set! s (cons 2.5 s)) (display (qs-variable-top s)) (set! s (cdr s)) (display (qs-variable-top s)) (set! s (cdr s)) (display (if (null? s) 1 0))) (newline) 0)
(qs-variable-run)

;; qs-top-level: a variable of the top level, emptied again
(display "qs-top-level") (newline)
(define qs-top-level-acc '())
(define (qs-top-level-push! x) (set! qs-top-level-acc (cons x qs-top-level-acc)))
(define (qs-top-level-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-top-level-run) (qs-top-level-push! 3) (qs-top-level-push! 4) (qs-top-level-show qs-top-level-acc) (set! qs-top-level-acc '()) (qs-top-level-push! 5) (qs-top-level-show qs-top-level-acc) (newline) 0)
(qs-top-level-run)

;; qs-named: a name for it, the end of lists of different things
(display "qs-named") (newline)
(define qs-named-nil '())
(define (qs-named-down n) (if (= n 0) qs-named-nil (cons n (qs-named-down (- n 1)))))
(define (qs-named-words n) (if (= n 0) qs-named-nil (cons (number->string n) (qs-named-words (- n 1)))))
(define (qs-named-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-named-run) (qs-named-show (qs-named-down 3)) (for-each (lambda (s) (display (string-length s))) (qs-named-words 12)) (newline) 0)
(qs-named-run)

;; qs-argument: handed to a function that assigns its parameter
(display "qs-argument") (newline)
(define (qs-argument-push l x) (set! l (cons x l)) l)
(define (qs-argument-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-argument-run) (qs-argument-show (qs-argument-push '() 3)) (qs-argument-show (qs-argument-push (qs-argument-push '() 3) 4)) (newline) 0)
(qs-argument-run)

;; qs-function-value: handed to a function that is a value
(display "qs-function-value") (newline)
(define (qs-function-value-at-none f) (f '()))
(define (qs-function-value-first-of f) (f '() 5))
(define (qs-function-value-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-function-value-run) (qs-function-value-show (qs-function-value-at-none (lambda (l) (cons 1 l)))) (display (qs-function-value-first-of (lambda (l d) (if (null? l) d (car l))))) (newline) 0)
(qs-function-value-run)

;; qs-strings: the end of a list of strings, and of symbols
(display "qs-strings") (newline)
(define (qs-strings-words n) (if (= n 0) '() (cons "w" (qs-strings-words (- n 1)))))
(define (qs-strings-marks n) (if (= n 0) '() (cons (if (even? n) 'even 'odd) (qs-strings-marks (- n 1)))))
(define (qs-strings-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-strings-run) (qs-strings-show (qs-strings-words 3)) (for-each (lambda (s) (display (if (eq? s 'odd) 1 0))) (qs-strings-marks 3)) (newline) 0)
(qs-strings-run)

;; qs-vectors: ... of vectors, which are written through the list
(display "qs-vectors") (newline)
(define (qs-vectors-rows m) (let loop ((i 0) (l '())) (if (= i (vector-length m)) l (loop (+ i 1) (cons (vector-ref m i) l)))))
(define (qs-vectors-run) (let ((m (vector (vector 1.5 2.5) (vector 3.5 4.5)))) (for-each (lambda (r) (vector-set! r 0 (* 2.0 (vector-ref r 0)))) (qs-vectors-rows m)) (display (vector-ref (vector-ref m 0) 0)) (display " ") (display (vector-ref (vector-ref m 1) 0))) (newline) 0)
(qs-vectors-run)

;; qs-made-vectors: ... of vectors made on the way, one written later
(display "qs-made-vectors") (newline)
(define (qs-made-vectors-up n) (if (= n 0) '() (cons (vector n (+ n 0.5)) (qs-made-vectors-up (- n 1)))))
(define (qs-made-vectors-run) (let* ((l (qs-made-vectors-up 3)) (v (car l))) (vector-set! v 1 9.25) (for-each (lambda (r) (display (vector-ref r 1)) (display " ")) l)) (newline) 0)
(qs-made-vectors-run)

;; qs-functions: ... of functions
(display "qs-functions") (newline)
(define (qs-functions-adders n) (if (= n 0) '() (cons (lambda (x) (+ x n)) (qs-functions-adders (- n 1)))))
(define (qs-functions-run) (for-each (lambda (f) (display (f 10)) (display " ")) (qs-functions-adders 3)) (newline) 0)
(qs-functions-run)

;; qs-lists: in a list of lists, quoted or made
(display "qs-lists") (newline)
(define (qs-lists-starts l) (if (null? l) (list '()) (cons l (qs-lists-starts (cdr l)))))
(define (qs-lists-len l) (if (null? l) 0 (+ 1 (qs-lists-len (cdr l)))))
(define (qs-lists-run) (for-each (lambda (l) (display (qs-lists-len l))) (qs-lists-starts (list 7 8 9))) (display " ") (for-each (lambda (l) (display (qs-lists-len l))) '((1 2) () (3))) (newline) 0)
(qs-lists-run)

;; qs-subsets: append and map over lists of lists
(display "qs-subsets") (newline)
(define (qs-subsets-subsets l) (if (null? l) (list '()) (let ((r (qs-subsets-subsets (cdr l)))) (append r (map (lambda (s) (cons (car l) s)) r)))))
(define (qs-subsets-run) (for-each (lambda (s) (for-each (lambda (x) (display x)) s) (display ",")) (qs-subsets-subsets (list 1 2 3))) (newline) 0)
(qs-subsets-run)

;; qs-permutations: a list of lists by way of a function given a function
(display "qs-permutations") (newline)
(define (qs-permutations-without x l) (cond ((null? l) '()) ((= x (car l)) (cdr l)) (else (cons (car l) (qs-permutations-without x (cdr l))))))
(define (qs-permutations-join-map f l) (if (null? l) '() (append (f (car l)) (qs-permutations-join-map f (cdr l)))))
(define (qs-permutations-perms l) (if (null? l) (list '()) (qs-permutations-join-map (lambda (x) (map (lambda (p) (cons x p)) (qs-permutations-perms (qs-permutations-without x l)))) l)))
(define (qs-permutations-run) (for-each (lambda (p) (for-each (lambda (x) (display x)) p) (display " ")) (qs-permutations-perms (list 1 2 3))) (newline) 0)
(qs-permutations-run)

;; qs-sort: a list taken apart and put together
(display "qs-sort") (newline)
(define (qs-sort-merge a b) (cond ((null? a) b) ((null? b) a) ((< (car a) (car b)) (cons (car a) (qs-sort-merge (cdr a) b))) (else (cons (car b) (qs-sort-merge a (cdr b))))))
(define (qs-sort-odds l) (if (null? l) '() (cons (car l) (qs-sort-evens (cdr l)))))
(define (qs-sort-evens l) (if (null? l) '() (qs-sort-odds (cdr l))))
(define (qs-sort-sort l) (if (or (null? l) (null? (cdr l))) l (qs-sort-merge (qs-sort-sort (qs-sort-odds l)) (qs-sort-sort (qs-sort-evens l)))))
(define (qs-sort-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-sort-run) (qs-sort-show (qs-sort-sort (list 5 2 9 1 7 3))) (qs-sort-show (qs-sort-sort (list 4))) (newline) 0)
(qs-sort-run)

;; qs-two-lists: two of them, given back together
(display "qs-two-lists") (newline)
(define (qs-two-lists-split l) (if (null? l) (list '() '()) (let ((r (qs-two-lists-split (cdr l)))) (if (even? (car l)) (list (cons (car l) (car r)) (cadr r)) (list (car r) (cons (car l) (cadr r)))))))
(define (qs-two-lists-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-two-lists-run) (let ((r (qs-two-lists-split (list 1 2 3 4 5)))) (qs-two-lists-show (car r)) (qs-two-lists-show (cadr r))) (newline) 0)
(qs-two-lists-run)

;; qs-queue: a queue that runs empty
(display "qs-queue") (newline)
(define (qs-queue-depths n) (let ((d (make-vector n -1))) (vector-set! d 0 0) (let loop ((q (list 0))) (if (null? q) d (let next ((k 1) (r (cdr q))) (if (> k 2) (loop r) (let ((w (+ (* 2 (car q)) k))) (if (< w n) (begin (vector-set! d w (+ 1 (vector-ref d (car q)))) (next (+ k 1) (append r (list w)))) (next (+ k 1) r)))))))))
(define (qs-queue-run) (let ((d (qs-queue-depths 7))) (do ((i 0 (+ i 1))) ((= i 7)) (display (vector-ref d i)))) (newline) 0)
(qs-queue-run)

;; qs-buckets: the elements of a vector
(display "qs-buckets") (newline)
(define (qs-buckets-fill! b xs) (do ((i 0 (+ i 1))) ((= i (vector-length xs))) (let ((k (modulo (vector-ref xs i) 3))) (vector-set! b k (cons (vector-ref xs i) (vector-ref b k))))))
(define (qs-buckets-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-buckets-run) (let ((b (make-vector 3 '()))) (qs-buckets-fill! b (vector 1 4 6 7)) (qs-buckets-show (vector-ref b 0)) (qs-buckets-show (vector-ref b 1)) (qs-buckets-show (vector-ref b 2))) (newline) 0)
(qs-buckets-run)

;; qs-table: what a table gives where it has nothing
(display "qs-table") (newline)
(define (qs-table-add! h k x) (hash-set! h k (cons x (hash-ref h k '()))))
(define (qs-table-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-table-run) (let ((h (make-hash))) (qs-table-add! h 1 5) (qs-table-add! h 1 6) (qs-table-add! h 2 7) (qs-table-show (hash-ref h 1 '())) (qs-table-show (hash-ref h 2 '())) (qs-table-show (hash-ref h 3 '()))) (newline) 0)
(qs-table-run)

;; qs-closure: in a variable that closures share
(display "qs-closure") (newline)
(define (qs-closure-adder!) (let ((l '())) (lambda (x) (set! l (cons x l)) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))))
(define (qs-closure-run) (let ((add! (qs-closure-adder!)) (more! (qs-closure-adder!))) (display (add! 1)) (display (add! 2)) (display (more! 5)) (display (add! 3))) (newline) 0)
(qs-closure-run)

;; qs-local-function: what a local function gives, with one more in front
(display "qs-local-function") (newline)
(define (qs-local-function-f n) (define (go i) (if (= i n) '() (cons (* i i) (go (+ i 1))))) (cons 100 (go 0)))
(define (qs-local-function-g n) (define r '()) (define (add! x) (set! r (cons x r))) (do ((i 0 (+ i 1))) ((= i n)) (add! (* 0.5 i))) r)
(define (qs-local-function-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-local-function-run) (qs-local-function-show (qs-local-function-f 4)) (for-each (lambda (x) (display (+ x 0.25)) (display " ")) (qs-local-function-g 3)) (newline) 0)
(qs-local-function-run)

;; qs-choice: one of the cases of a cond, a case, an if in a let
(display "qs-choice") (newline)
(define (qs-choice-f n) (case n ((0) '()) ((1 2) (list n)) (else (list n n))))
(define (qs-choice-g n) (let ((l (if (> n 1) (list n 0) '()))) (cons n l)))
(define (qs-choice-h n) (cond ((= n 0) '()) ((= n 1) (list 5)) (else '())))
(define (qs-choice-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-choice-run) (qs-choice-show (qs-choice-f 0)) (qs-choice-show (qs-choice-f 2)) (qs-choice-show (qs-choice-f 3)) (qs-choice-show (qs-choice-g 1)) (qs-choice-show (qs-choice-g 2)) (qs-choice-show (qs-choice-h 0)) (qs-choice-show (qs-choice-h 1)) (newline) 0)
(qs-choice-run)

;; qs-quasi: in a quasiquote
(display "qs-quasi") (newline)
(define (qs-quasi-f n) (if (= n 0) `() `(,n ,@(qs-quasi-f (- n 1)))))
(define (qs-quasi-g n) `((,n) () (,n ,(+ n 1))))
(define (qs-quasi-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-quasi-run) (qs-quasi-show (qs-quasi-f 4)) (for-each (lambda (l) (display (if (null? l) 0 (car l)))) (qs-quasi-g 4)) (newline) 0)
(qs-quasi-run)

;; qs-nothing-in-it: nothing is ever put into it
(display "qs-nothing-in-it") (newline)
(define (qs-nothing-in-it-f l) 7)
(define (qs-nothing-in-it-g) '())
(define (qs-nothing-in-it-run) (display (qs-nothing-in-it-f '())) (let ((l '())) (display (if (null? l) 1 0))) (display (if (null? (qs-nothing-in-it-g)) 1 0)) (display (if (pair? (qs-nothing-in-it-g)) 1 0)) (for-each (lambda (l) (display (if (null? l) 1 0))) (list '() '())) (newline) 0)
(qs-nothing-in-it-run)

;; qs-integers-and-reals: an integer first, a real later
(display "qs-integers-and-reals") (newline)
(define (qs-integers-and-reals-f n) (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons (if (= i 0) 1 (* 1.25 i)) l)))))
(define (qs-integers-and-reals-run) (for-each (lambda (x) (display (+ x 0.5)) (display " ")) (qs-integers-and-reals-f 3)) (let ((l '())) (set! l (cons 2 l)) (set! l (cons 2.5 l)) (display (+ 0.25 (cadr l)))) (newline) 0)
(qs-integers-and-reals-run)

;; qs-wide-integers: integers beyond 32 bits
(display "qs-wide-integers") (newline)
(define (qs-wide-integers-f n) (if (= n 0) '() (cons (* n 5000000000) (qs-wide-integers-f (- n 1)))))
(define (qs-wide-integers-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-wide-integers-run) (qs-wide-integers-show (qs-wide-integers-f 3)) (newline) 0)
(qs-wide-integers-run)

;; qs-compared: eq?, eqv? and equal? to it, null? and pair?
(display "qs-compared") (newline)
(define (qs-compared-len l) (if (eq? l '()) 0 (+ 1 (qs-compared-len (cdr l)))))
(define (qs-compared-len2 l) (if (equal? '() l) 0 (+ 1 (qs-compared-len2 (cdr l)))))
(define (qs-compared-f l) (and (pair? l) (> (car l) 1)))
(define (qs-compared-run) (display (qs-compared-len (list 1 2 3))) (display (qs-compared-len '())) (display (qs-compared-len2 (list 1 2))) (display (if (qs-compared-f '()) 1 0)) (display (if (qs-compared-f (list 2)) 1 0)) (display (if (eqv? (cdr (list 1)) '()) 1 0)) (newline) 0)
(qs-compared-run)

;; qs-rest: cddr and list-tail of a list that ends there
(display "qs-rest") (newline)
(define (qs-rest-third l) (if (null? (cddr l)) 0 (car (cddr l))))
(define (qs-rest-from l k) (if (pair? (list-tail l k)) (car (list-tail l k)) 0))
(define (qs-rest-run) (display (qs-rest-third (list 1 2 3))) (display (qs-rest-third (cons 1 (cons 2 '())))) (display (qs-rest-from (list 1 2 3) 1)) (display (qs-rest-from (list 1 2 3) 3)) (newline) 0)
(qs-rest-run)

;; qs-not-called: in functions that nothing calls: the callers say what the elements are
(display "qs-not-called") (newline)
(define (qs-not-called-none) '())
(define (qs-not-called-rev l) (let loop ((l l) (r '())) (if (null? l) r (loop (cdr l) (cons (car l) r)))))
(define (qs-not-called-each l) (for-each (lambda (x) (display (* 2 x))) l))
(define (qs-not-called-scaled l a) (map (lambda (x) (* a x)) l))
(define (qs-not-called-total l) (if (null? l) 0.0 (+ (car l) (qs-not-called-total (cdr l)))))
(define (qs-not-called-run) (display 1) (newline) 0)
(qs-not-called-run)

;; qs-of-no-vector: one that never has a vector, gone through where its elements go to a list of vectors of one length
(display "qs-of-no-vector") (newline)
(define qs-of-no-vector-top '())
(define (qs-of-no-vector-first l) (if (null? l) (vector 0.5 0.25 0.125) (car l)))
(define (qs-of-no-vector-f n) (if (> n 1) (list (vector 2 0.5 0.25)) qs-of-no-vector-top))
(define (qs-of-no-vector-run) (for-each (lambda (v) (set! qs-of-no-vector-top (cons v qs-of-no-vector-top))) '()) (display (vector-ref (qs-of-no-vector-first qs-of-no-vector-top) 0)) (display " ") (display (vector-ref (car (qs-of-no-vector-f 2)) 1)) (set! qs-of-no-vector-top (list (vector 1.5 2.5 3.5))) (display " ") (display (vector-ref (qs-of-no-vector-first (qs-of-no-vector-f 1)) 2)) (newline) 0)
(qs-of-no-vector-run)

;; qs-no-vector-handed-on: ... or are handed on, to functions that give them or a vector of one length
(display "qs-no-vector-handed-on") (newline)
(define (qs-no-vector-handed-on-keep l) (if (null? l) '() (cons (car l) (qs-no-vector-handed-on-keep (cdr l)))))
(define (qs-no-vector-handed-on-count l) (if (null? l) 0 (+ 1 (qs-no-vector-handed-on-count (cdr l)))))
(define (qs-no-vector-handed-on-one v) (list v))
(define (qs-no-vector-handed-on-first l) (if (null? l) (vector 0.5 0.25 0.125) (car l)))
(define (qs-no-vector-handed-on-turns v) (let loop ((l (qs-no-vector-handed-on-one v)) (k 0)) (if (= k 2) (if (null? l) (vector 1.0 2.0 3.0) (car l)) (loop l (+ k 1)))))
(define (qs-no-vector-handed-on-run)
  (for-each (lambda (v) (display (vector-ref (qs-no-vector-handed-on-turns v) 0))) (qs-no-vector-handed-on-keep '()))
  (display (qs-no-vector-handed-on-count (map (lambda (v) (qs-no-vector-handed-on-first (qs-no-vector-handed-on-one v))) (qs-no-vector-handed-on-keep '())))) (newline) 0)
(qs-no-vector-handed-on-run)

;; qs-from-a-table: what a table has, or the empty list, handed to a function that writes the vectors in it
(display "qs-from-a-table") (newline)
(define qs-from-a-table-tb (make-hash))
(define (qs-from-a-table-keep f l) (cond ((null? l) '()) ((f (car l)) (cons (car l) (qs-from-a-table-keep f (cdr l)))) (else (qs-from-a-table-keep f (cdr l)))))
(define (qs-from-a-table-len l) (if (null? l) 0 (+ 1 (qs-from-a-table-len (cdr l)))))
(define (qs-from-a-table-run) (hash-set! qs-from-a-table-tb 2 (list (vector 1.5 2.5) (vector 0.25 7.5))) (display (qs-from-a-table-len (qs-from-a-table-keep (lambda (v) (> (vector-ref v 0) 0.5)) (hash-ref qs-from-a-table-tb 2 '())))) (display (qs-from-a-table-len (qs-from-a-table-keep (lambda (v) (vector-set! v 0 0.25) (> (vector-ref v 1) 0.5)) (hash-ref qs-from-a-table-tb 1 '())))) (display (qs-from-a-table-len (qs-from-a-table-keep (lambda (v) (vector-set! v 1 0.25) #t) (hash-ref qs-from-a-table-tb 2 '())))) (display " ") (display (vector-ref (car (hash-ref qs-from-a-table-tb 2)) 1)) (newline) 0)
(qs-from-a-table-run)

;; qs-rest-of-a-tuple: the rest of a list whose elements have types of their own, as a list
(display "qs-rest-of-a-tuple") (newline)
(define (qs-rest-of-a-tuple-rest l) (if (null? l) '() (cdr l)))
(define (qs-rest-of-a-tuple-rest2 l) (cdr (cdr l)))
(define (qs-rest-of-a-tuple-show l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qs-rest-of-a-tuple-run) (qs-rest-of-a-tuple-show (qs-rest-of-a-tuple-rest (list 1 2.5 3.5))) (qs-rest-of-a-tuple-show (cdr (cdr (list "a" 2.5 3.5)))) (for-each (lambda (x) (display x)) (cdr (list "a" 7))) (qs-rest-of-a-tuple-show (map (lambda (x) (+ x 0.25)) (cdr (list "a" 2.5)))) (qs-rest-of-a-tuple-show (append (cdr (list "a" 2.5)) (list 9.5))) (qs-rest-of-a-tuple-show (qs-rest-of-a-tuple-rest2 (list "b" 1 2 3))) (let ((r (cdr (list "x" 4 5)))) (set! r (list 6 7 8)) (qs-rest-of-a-tuple-show r)) (display (car (cdr (list "a" 1.5)))) (newline) 0)
(qs-rest-of-a-tuple-run)

;; qs-ends-in-several: a recursion that ends in a list of several vectors
(display "qs-ends-in-several") (newline)
(define (qs-ends-in-several-f v) (let go ((k 0)) (if (>= k 2) (list (vector 3 0.25 1.0) v v) (cons (vector (vector-ref v 1) 2 3) (go (+ k 1))))))
(define (qs-ends-in-several-show-v l) (for-each (lambda (v) (display (vector-ref v 0)) (display " ")) l))
(define (qs-ends-in-several-run) (qs-ends-in-several-show-v (qs-ends-in-several-f (vector 1.5 3.5 1.5))) (newline) 0)
(qs-ends-in-several-run)
