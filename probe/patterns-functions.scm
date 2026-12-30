;; Small programs, one form each: local functions and loops that make the closures which call them again, that call one another or one defined after them; builtins as values, (map car l); and functions with a branch that has no value.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qu-generator: a local function that is the rest of a stream
(display "qu-generator") (newline)
(define (qu-generator-steps a k) (define (go x) (cons x (delay (go (+ x k))))) (go a))
(define (qu-generator-upto n) (define (go i) (if (> i n) '() (cons i (lambda () (go (+ i 1)))))) (go 1))
(define (qu-generator-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-generator-show (force (cdr s)) (- n 1)))))
(define (qu-generator-show2 s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-generator-show2 ((cdr s)) (- n 1)))))
(define (qu-generator-run) (qu-generator-show (qu-generator-steps 1.5 0.25) 4) (qu-generator-show2 (qu-generator-upto 3) 9) (qu-generator-show (qu-generator-steps 10 5) 2) (newline) 0)
(qu-generator-run)

;; qu-loop: a named let that is
(display "qu-loop") (newline)
(define (qu-loop-upto n) (let loop ((i 0)) (if (= i n) '() (cons (* i i) (lambda () (loop (+ i 1)))))))
(define qu-loop-nats (let loop ((i 0)) (cons i (lambda () (loop (+ i 1))))))
(define (qu-loop-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-loop-show ((cdr s)) (- n 1)))))
(define (qu-loop-run) (qu-loop-show (qu-loop-upto 4) 9) (qu-loop-show (qu-loop-upto 0) 9) (qu-loop-show qu-loop-nats 5) (newline) 0)
(qu-loop-run)

;; qu-vector: it reads a vector, one of the caller's and one of its own, that is written later
(display "qu-vector") (newline)
(define (qu-vector-cycle v) (define (go i) (cons (vector-ref v i) (lambda () (go (modulo (+ i 1) (vector-length v)))))) (go 0))
(define (qu-vector-mine n) (let ((v (make-vector n 1.5))) (let loop ((i 0)) (if (= i n) '() (cons (vector-ref v i) (lambda () (vector-set! v (modulo (+ i 1) n) (* 2.0 i)) (loop (+ i 1))))))))
(define (qu-vector-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-vector-show ((cdr s)) (- n 1)))))
(define (qu-vector-run) (let* ((v (vector 1.5 2.5 3.5)) (s (qu-vector-cycle v))) (vector-set! v 1 7.25) (qu-vector-show s 4) (vector-set! v 2 9.25) (qu-vector-show s 4)) (qu-vector-show (qu-vector-mine 4) 9) (newline) 0)
(qu-vector-run)

;; qu-cell: it assigns a variable from outside, a parameter, one that two of them share
(display "qu-cell") (newline)
(define (qu-cell-sums n) (let ((c 0)) (define (go i) (if (= i n) '() (cons c (lambda () (set! c (+ c i)) (go (+ i 1)))))) (go 0)))
(define (qu-cell-from c n) (let loop ((i 0)) (if (= i n) '() (cons (+ c i) (lambda () (set! c (+ c i)) (loop (+ i 1)))))))
(define (qu-cell-steps n) (let ((k 1)) (define (go i) (if (>= i n) '() (cons i (lambda () (go (+ i k)))))) (let ((s (go 0))) (set! k 2) s)))
(define (qu-cell-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-cell-show ((cdr s)) (- n 1)))))
(define (qu-cell-run) (qu-cell-show (qu-cell-sums 5) 9) (qu-cell-show (qu-cell-from 3 5) 9) (qu-cell-show (qu-cell-steps 7) 9) (newline) 0)
(qu-cell-run)

;; qu-nested: one inside the other, each goes on with the other
(display "qu-nested") (newline)
(define (qu-nested-items m) (let outer ((i 0)) (if (= i (vector-length m)) '() (let inner ((j 0)) (if (= j 2) (outer (+ i 1)) (cons (vector-ref (vector-ref m i) j) (lambda () (inner (+ j 1)))))))))
(define (qu-nested-pairs n) (define (row i) (define (col j) (if (> j n) (row (+ i 1)) (cons (+ (* 10 i) j) (lambda () (col (+ j 1)))))) (if (> i n) '() (col i))) (row 1))
(define (qu-nested-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-nested-show ((cdr s)) (- n 1)))))
(define (qu-nested-run) (qu-nested-show (qu-nested-items (vector (vector 1.5 2.5) (vector 3.5 4.5))) 9) (qu-nested-show (qu-nested-pairs 3) 9) (newline) 0)
(qu-nested-run)

;; qu-two-streams: with streams for its variables, and with a function that is a value
(display "qu-two-streams") (newline)
(define (qu-two-streams-from a k) (cons a (delay (qu-two-streams-from (+ a k) k))))
(define (qu-two-streams-merge s t) (let go ((s s) (t t)) (cond ((< (car s) (car t)) (cons (car s) (delay (go (force (cdr s)) t)))) ((> (car s) (car t)) (cons (car t) (delay (go s (force (cdr t)))))) (else (cons (car s) (delay (go (force (cdr s)) (force (cdr t)))))))))
(define (qu-two-streams-iterate f x0) (let loop ((x x0)) (cons x (delay (loop (f x))))))
(define (qu-two-streams-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-two-streams-show (force (cdr s)) (- n 1)))))
(define (qu-two-streams-run) (qu-two-streams-show (qu-two-streams-merge (qu-two-streams-from 1 2) (qu-two-streams-from 1 3)) 9) (let ((k 3)) (qu-two-streams-show (qu-two-streams-iterate (lambda (x) (+ x k)) 1) 4) (qu-two-streams-show (qu-two-streams-iterate (lambda (x) (* 2 x)) 1) 5)) (newline) 0)
(qu-two-streams-run)

;; qu-same-name: two of the same name, and a function of the name that would be theirs
(display "qu-same-name") (newline)
(define (qu-same-name-a n) (let loop ((i 0)) (if (= i n) '() (cons i (lambda () (loop (+ i 1)))))))
(define (qu-same-name-b n) (let loop ((i n)) (if (= i 0) '() (cons (* 0.5 i) (lambda () (loop (- i 1)))))))
(define (qu-same-name-a-loop x) (+ x 100))
(define (qu-same-name-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-same-name-show ((cdr s)) (- n 1)))))
(define (qu-same-name-run) (qu-same-name-show (qu-same-name-a 3) 9) (qu-same-name-show (qu-same-name-b 3) 9) (display (qu-same-name-a-loop 1)) (newline) 0)
(qu-same-name-run)

;; qu-as-value: handed on by its name
(display "qu-as-value") (newline)
(define (qu-as-value-upto n) (define (go i) (if (= i n) '() (cons i (lambda () (go (+ i 1)))))) (qu-as-value-call go 0))
(define (qu-as-value-call f x) (f x))
(define (qu-as-value-show s n) (if (or (= n 0) (null? s)) (display "| ") (begin (display (car s)) (display " ") (qu-as-value-show ((cdr s)) (- n 1)))))
(define (qu-as-value-run) (qu-as-value-show (qu-as-value-upto 3) 9) (newline) 0)
(qu-as-value-run)

;; qu-put-away: a closure that is no stream: in a vector, in a variable, one that puts the next in its place
(display "qu-put-away") (newline)
(define qu-put-away-hook (vector (lambda (x) x)))
(define (qu-put-away-install k) (let loop ((i 0)) (vector-set! qu-put-away-hook 0 (lambda (x) (if (> x 9) (begin (loop (+ i 1)) (+ x (* k i))) (+ x i k))))))
(define qu-put-away-state (lambda (x) x))
(define (qu-put-away-arm i k) (set! qu-put-away-state (lambda (x) (qu-put-away-arm (+ i 1) (* 2 k)) (+ (* 100 i) x k))))
(define (qu-put-away-run) (qu-put-away-install 100) (display ((vector-ref qu-put-away-hook 0) 1)) (display " ") (display ((vector-ref qu-put-away-hook 0) 10)) (display " ") (display ((vector-ref qu-put-away-hook 0) 1)) (qu-put-away-arm 1 7) (display " ") (display (qu-put-away-state 5)) (display " ") (display (qu-put-away-state 6)) (newline) 0)
(qu-put-away-run)

;; qu-table-of-promises: promises that force the others of the table
(display "qu-table-of-promises") (newline)
(define (qu-table-of-promises-tab n) (let ((t (make-vector n (delay 0)))) (define (at i) (if (< i 2) i (+ (force (vector-ref t (- i 1))) (force (vector-ref t (- i 2)))))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! t i (delay (at i)))) t))
(define (qu-table-of-promises-run) (display (force (vector-ref (qu-table-of-promises-tab 20) 19))) (newline) 0)
(qu-table-of-promises-run)

;; qu-one-another: local functions that call one another
(display "qu-one-another") (newline)
(define (qu-one-another-f k) (define (ev n) (if (= n 0) k (od (- n 1)))) (define (od n) (if (= n 0) (- 0 k) (ev (- n 1)))) (ev 5))
(define (qu-one-another-g k) (letrec ((ev (lambda (n) (if (= n 0) (lambda () k) (od (- n 1))))) (od (lambda (n) (if (= n 0) (lambda () (- 0 k)) (ev (- n 1)))))) (ev 4)))
(define (qu-one-another-walk v) (define (up i s) (if (= i (vector-length v)) s (down (+ i 1) (+ s (vector-ref v i))))) (define (down i s) (if (= i (vector-length v)) s (up (+ i 1) (- s (vector-ref v i))))) (up 0 0.0))
(define (qu-one-another-run) (display (qu-one-another-f 7)) (display " ") (display ((qu-one-another-g 3))) (display " ") (display (qu-one-another-walk (vector 1.5 2.25 4.5))) (newline) 0)
(qu-one-another-run)

;; qu-later: a local function that calls one defined after it, and reads a variable that is
(display "qu-later") (newline)
(define (qu-later-total v n) (define (all) (* scale (sum 0 0.0))) (define scale 2.5) (define (sum i s) (if (= i n) s (sum (+ i 1) (+ s (at i))))) (define (at i) (vector-ref v i)) (all))
(define (qu-later-run) (display (qu-later-total (vector 1.5 2.5 3.5) 3)) (newline) 0)
(qu-later-run)

;; qu-list-operators: what takes a list apart, handed to map
(display "qu-list-operators") (newline)
(define (qu-list-operators-rows) (list (list 1 2 3) (list 4 5 6)))
(define (qu-list-operators-each l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qu-list-operators-run) (qu-list-operators-each (map car (qu-list-operators-rows))) (for-each qu-list-operators-each (map cdr (qu-list-operators-rows))) (qu-list-operators-each (map cadr (qu-list-operators-rows))) (qu-list-operators-each (map (lambda (l) (car l)) (map cddr (qu-list-operators-rows)))) (for-each (lambda (b) (display (if b 1 0))) (map null? (list '() (list 1)))) (for-each (lambda (b) (display (if b 1 0))) (map pair? (list '() (list 1)))) (newline) 0)
(qu-list-operators-run)

;; qu-display: display and newline
(display "qu-display") (newline)
(define (qu-display-call f) (f))
(define (qu-display-run) (for-each display (list 1 2 3)) (for-each display (list "a" "b")) (vector-for-each display (vector 1.5 2.5)) (qu-display-call newline) (display 7) (newline) 0)
(qu-display-run)

;; qu-folds: cons, append, string-append, the numbers' own
(display "qu-folds") (newline)
(define (qu-folds-left f a l) (if (null? l) a (qu-folds-left f (f a (car l)) (cdr l))))
(define (qu-folds-left-s f a l) (if (null? l) a (qu-folds-left-s f (f a (car l)) (cdr l))))
(define (qu-folds-left-n f a l) (if (null? l) a (qu-folds-left-n f (f a (car l)) (cdr l))))
(define (qu-folds-right f a l) (if (null? l) a (f (car l) (qu-folds-right f a (cdr l)))))
(define (qu-folds-each l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qu-folds-run) (qu-folds-each (qu-folds-right cons '() (list 1 2 3))) (qu-folds-each (qu-folds-left append '() (list (list 1) (list 2 3)))) (display (qu-folds-left-s string-append "x" (list "a" "b"))) (display " ") (display (qu-folds-left-n + 0 (list 1 2 3))) (display " ") (display (qu-folds-left-n max 0 (list 1 5 3))) (newline) 0)
(qu-folds-run)

;; qu-one-argument: of numbers, vectors, strings and promises
(display "qu-one-argument") (newline)
(define (qu-one-argument-each l) (for-each (lambda (x) (display x) (display " ")) l) (display "| "))
(define (qu-one-argument-run) (qu-one-argument-each (map - (list 1 2))) (qu-one-argument-each (map sqrt (list 2.25 6.25))) (for-each display (map number->string (list 1 2))) (qu-one-argument-each (map string-length (list "abc" "d"))) (qu-one-argument-each (map vector-length (list (vector 1 2) (vector 3)))) (qu-one-argument-each (map force (list (delay 1) (delay 2)))) (qu-one-argument-each (map (lambda (x) (+ x 0.25)) (map exact->inexact (list 1 2)))) (newline) 0)
(qu-one-argument-run)

;; qu-copies: vector-copy, whose copies are written; vector-ref
(display "qu-copies") (newline)
(define (qu-copies-at f v i) (f v i))
(define (qu-copies-run) (let* ((a (vector 1.5 2.5)) (l (map vector-copy (list a a)))) (vector-set! (car l) 0 9.25) (display (vector-ref a 0)) (display " ") (display (vector-ref (cadr l) 0)) (display " ") (display (qu-copies-at vector-ref a 1))) (newline) 0)
(qu-copies-run)

;; qu-no-value: a function that gives a value has a branch without one: a loop, display, no
;; clause of cond that holds, a function called that gives nothing
(display "qu-no-value") (newline)
(define (qu-no-value-loop x) (if (> x 0) x (do ((i 0 (+ i 1))) ((= i 3)) (display i))))
(define (qu-no-value-name x) (cond ((= x 1) "one") ((= x 2) "two")))
(define (qu-no-value-row x) (cond ((> x 0) (vector x 2.5)) ((< x 0) (display x))))
(define (qu-no-value-sum v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) (if (> s 3) s (display s)))))
(define (qu-no-value-print x) (display x) (display " "))
(define (qu-no-value-walk g seen s) (define (go v) (if (= 0 (vector-ref seen v)) (begin (vector-set! seen v 1) (qu-no-value-print v) (for-each go (vector-ref g v))) 0)) (go s))
(define (qu-no-value-next x) (let ((y (* x 2))) (if (> y 0) (qu-no-value-print y) (if (< y -5) y (newline)))))
(define (qu-no-value-run) (display (qu-no-value-loop 7)) (display " ") (qu-no-value-loop 0) (display " ") (display (qu-no-value-name 2)) (qu-no-value-name 5) (display " ") (display (vector-ref (qu-no-value-row 1.5) 1)) (display " ") (qu-no-value-row -2) (qu-no-value-row 0) (display " ") (display (qu-no-value-sum (vector 1 2 3) 3)) (display " ") (qu-no-value-sum (vector 1 0 2) 3) (display " | ") (qu-no-value-walk (vector (list 1 2) (list 3) (list 0 3) (list 1)) (make-vector 4 0) 0) (display "| ") (qu-no-value-next 3) (display (qu-no-value-next -4)) (qu-no-value-next 0) 0)
(qu-no-value-run)

;; qu-test-alone: a clause of cond that is a test alone
(display "qu-test-alone") (newline)
(define (qu-test-alone-far? x) (> (* x x) 100))
(define (qu-test-alone-out? x) (cond ((> x 3)) ((qu-test-alone-far? x)) ((= x 0) #t) (else (= x -7))))
(define (qu-test-alone-run) (for-each (lambda (x) (display (if (qu-test-alone-out? x) "y" "n")) (display (if (cond ((qu-test-alone-far? x)) (else (< x 1))) "y " "n "))) (list 5 2 0 -7 -12 11)) (newline) 0)
(qu-test-alone-run)

;; qu-no-names: a lambda without parameters that is called where it stands, a let without names
(display "qu-no-names") (newline)
(define (qu-no-names-lambda a b) (let next ((k 0) (n a)) (if (< k 1) (next (+ k 1) ((lambda () b))) (begin (vector-set! b 0 7.25) (vector-ref n 0)))))
(define (qu-no-names-let a b) (do ((k 0 (+ k 1)) (n a (let () b))) ((= k 1) (vector-set! n 1 8.25) (vector-ref b 1))))
(define (qu-no-names-list a b) (let ((l (list ((lambda () a)) b))) (vector-set! a 0 9.25) (vector-ref (car l) 0)))
(define (qu-no-names-run) (display (qu-no-names-lambda (vector 1.5 2.5) (vector 3.5 4.5))) (display " ") (display (qu-no-names-let (vector 1.5 2.5) (vector 3.5 4.5))) (display " ") (display (qu-no-names-list (vector 1.5 2.5) (vector 3.5 4.5))) (newline) 0)
(qu-no-names-run)
