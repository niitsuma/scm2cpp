;; Small programs, one form each: lists of many elements, which cons, cdr, append and a name share and do not copy, and eq? of lists.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.  With a copy at every step they
;; would not come to an end.

;; qy-built: made by cons in a loop, turned round, gone through by cdr
(display "qy-built") (newline)
(define (qy-built-count-up n) (let loop ((i 0) (l '())) (if (= i n) (reverse l) (loop (+ i 1) (cons i l)))))
(define (qy-built-total l) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))
(define (qy-built-by-do l) (do ((r l (cdr r)) (s 0.0 (+ s (* 0.5 (car r))))) ((null? r) s)))
(define (qy-built-run) (let ((l (qy-built-count-up 200000))) (display (qy-built-total l)) (display " ") (display (qy-built-by-do l)) (display " ") (display (length l)) (display " ") (display (qy-built-total (map (lambda (x) (* 2 x)) l)))) (newline) 0)
(qy-built-run)

;; qy-by-calls: by functions that call themselves for every element
(display "qy-by-calls") (newline)
(define (qy-by-calls-down n) (if (= n 0) '() (cons n (qy-by-calls-down (- n 1)))))
(define (qy-by-calls-total l) (if (null? l) 0 (+ (car l) (qy-by-calls-total (cdr l)))))
(define (qy-by-calls-evens l) (cond ((null? l) '()) ((even? (car l)) (cons (car l) (qy-by-calls-evens (cdr l)))) (else (qy-by-calls-evens (cdr l)))))
(define (qy-by-calls-run) (let ((l (qy-by-calls-down 10000))) (display (qy-by-calls-total l)) (display " ") (display (qy-by-calls-total (qy-by-calls-evens l))) (display " ") (display (length (qy-by-calls-evens l)))) (newline) 0)
(qy-by-calls-run)

;; qy-stack: a variable that has a list with one element more, or less
(display "qy-stack") (newline)
(define (qy-stack-run)
  (let ((stack '()) (s 0))
    (do ((i 0 (+ i 1))) ((= i 100000)) (set! stack (cons i stack)) (when (= 0 (modulo i 3)) (set! s (+ s (car stack))) (set! stack (cdr stack))))
    (display s) (display " ") (display (length stack))
    (do () ((null? stack)) (set! s (- s (car stack))) (set! stack (cdr stack)))
    (display " ") (display s) (newline) 0))
(qy-stack-run)

;; qy-groups: the lists of a table and of an array, which grow
(display "qy-groups") (newline)
(define (qy-groups-total l) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))
(define (qy-groups-run)
  (let ((h (make-hash)) (v (make-vector 4 '())))
    (do ((i 0 (+ i 1))) ((= i 60000)) (hash-set! h (modulo i 7) (cons i (hash-ref h (modulo i 7) '()))) (vector-set! v (modulo i 4) (cons (* 2 i) (vector-ref v (modulo i 4)))))
    (do ((k 0 (+ k 1))) ((= k 7)) (display (qy-groups-total (hash-ref h k))) (display " "))
    (do ((k 0 (+ k 1))) ((= k 4)) (display (length (vector-ref v k))) (display " ") (display (car (vector-ref v k))) (display " "))
    (newline) 0))
(qy-groups-run)

;; qy-vectors: a list of vectors, one of which is written by its own name
(display "qy-vectors") (newline)
(define (qy-vectors-made n) (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons (vector (* 1.0 i) 0.5 2.0) l)))))
(define (qy-vectors-firsts l) (let loop ((l l) (s 0.0)) (if (null? l) s (loop (cdr l) (+ s (vector-ref (car l) 0))))))
(define (qy-vectors-run)
  (let* ((w (vector 100.0 1.0 1.0)) (l (cons w (qy-vectors-made 50000))) (more (cons (vector 1.5 2.5 3.5) (cdr l))))
    (display (qy-vectors-firsts l)) (display " ") (vector-set! w 0 200.0) (display (qy-vectors-firsts l)) (display " ") (display (qy-vectors-firsts more)) (display " ")
    (for-each (lambda (v) (vector-set! v 0 (+ 1.0 (vector-ref v 0)))) (cdr more)) (display (qy-vectors-firsts l)) (display " ") (display (vector-ref w 0)) (newline) 0))
(qy-vectors-run)

;; qy-ends: append and list-tail, over and over, with one long list behind
(display "qy-ends") (newline)
(define (qy-ends-count-up n) (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons i l)))))
(define (qy-ends-run)
  (let ((l (qy-ends-count-up 50000)) (s 0))
    (do ((i 0 (+ i 1))) ((= i 50000)) (set! s (+ s (length (append (list i i) l)) (car (list-tail (cons i l) (modulo i 5))))))
    (display s) (display " ") (display (length (append l l))) (display " ") (display (car (list-tail (append l l) 50001))) (newline) 0))
(qy-ends-run)

;; qy-graph: what can be reached in a graph, by lists of the ends of its edges and a stack
(display "qy-graph") (newline)
(define (qy-graph-reach next n)
  (let ((seen (make-vector n 0)))
    (let loop ((stack (list 0)) (k 0))
      (cond ((null? stack) k)
            ((= 1 (vector-ref seen (car stack))) (loop (cdr stack) k))
            (else (vector-set! seen (car stack) 1) (loop (append (vector-ref next (car stack)) (cdr stack)) (+ k 1)))))))
(define (qy-graph-run)
  (let* ((n 4000) (next (make-vector n '())))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! next i (list (modulo (* 3 i) n) (modulo (+ i 2) n))))
    (display (qy-graph-reach next n)) (display " ") (vector-set! next 0 (cons 1 (vector-ref next 0))) (display (qy-graph-reach next n)) (newline) 0))
(qy-graph-run)

;; qy-sorted: merge sort
(display "qy-sorted") (newline)
(define (qy-sorted-merge a b) (cond ((null? a) b) ((null? b) a) ((< (car b) (car a)) (cons (car b) (qy-sorted-merge a (cdr b)))) (else (cons (car a) (qy-sorted-merge (cdr a) b)))))
(define (qy-sorted-first l k) (if (= k 0) '() (cons (car l) (qy-sorted-first (cdr l) (- k 1)))))
(define (qy-sorted-sort l) (let ((n (length l))) (if (< n 2) l (let ((k (quotient n 2))) (qy-sorted-merge (qy-sorted-sort (qy-sorted-first l k)) (qy-sorted-sort (list-tail l k)))))))
(define (qy-sorted-numbers n) (let loop ((i 0) (x 1.0) (l '())) (if (= i n) l (loop (+ i 1) (let ((y (* x 1.75))) (if (> y 1000.0) (- y 999.5) y)) (cons x l)))))
(define (qy-sorted-up? l) (or (null? l) (null? (cdr l)) (and (<= (car l) (cadr l)) (qy-sorted-up? (cdr l)))))
(define (qy-sorted-run) (let* ((l (qy-sorted-numbers 8000)) (s (qy-sorted-sort l))) (display (if (qy-sorted-up? s) 1 0)) (display (if (qy-sorted-up? l) 1 0)) (display " ") (display (length s)) (display " ") (display (car s)) (display " ") (display (list-ref s 4000)) (display " ") (display (list-ref s 7999)) (newline) 0))
(qy-sorted-run)

;; qy-kept: a long list that a closure, a promise and a list of lists have, while its name gets another one
(display "qy-kept") (newline)
(define (qy-kept-count-up n) (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons i l)))))
(define (qy-kept-run)
  (let* ((l (qy-kept-count-up 40000)) (at (lambda (i) (list-ref l i))) (p (delay (cdr l))) (ll (list l (cdr l) (list 1 2))) (s 0))
    (do ((i 0 (+ i 1))) ((= i 20000)) (set! s (+ s (at (modulo i 3)) (length (force p)) (length (car ll)))) (set! ll (cons (cdr (car ll)) (cdr ll))))
    (display s) (display " ") (display (length (car ll))) (display " ") (display (car (car ll))) (display " ") (set! l (list 7 8)) (display (at 1)) (display " ") (display (length (force p))) (newline) 0))
(qy-kept-run)

;; qy-shared-loop: a loop whose rounds go through one list each from another element on
(display "qy-shared-loop") (newline)
(define (qy-shared-loop-total l) (let loop ((l l) (s 0.0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))
(define (qy-shared-loop-f l v) (do ((i 0 (+ i 1))) ((= i (vector-length v)) v) (vector-set! v i (+ (qy-shared-loop-total (list-tail l i)) (car (cons (* 1.0 i) l))))))
(define (qy-shared-loop-run) (let ((v (qy-shared-loop-f (map (lambda (x) (* 0.5 x)) (make-list 300 3)) (make-vector 300 0.0)))) (display (vector-ref v 0)) (display " ") (display (vector-ref v 299)) (display " ") (display (vector-ref v 150))) (newline) 0)
(qy-shared-loop-run)

;; qy-one: eq? of lists, by names, ends, tables and arrays
(display "qy-one") (newline)
(define (qy-one-yes x) (display (if x 1 0)))
(define (qy-one-same? a b) (eq? a b))
(define qy-one-top (list 1.5 2.5 3.5))
(define (qy-one-pick c l m) (if c l m))
(define (qy-one-from l x) (cond ((null? l) l) ((= (car l) x) l) (else (qy-one-from (cdr l) x))))
(define (qy-one-run)
  (let* ((l (list 1 2 3)) (m l) (k (list 1 2 3)) (r (cons 0 l)) (v (vector l k)) (h (make-hash)))
    (hash-set! h 1 l) (hash-set! h 2 k)
    (qy-one-yes (eq? l m)) (qy-one-yes (eq? l k)) (qy-one-yes (equal? l k)) (qy-one-yes (eq? (cdr r) l)) (qy-one-yes (eq? (cdr l) (cdr m))) (qy-one-yes (eq? (cdr l) (cdr k)))
    (qy-one-yes (qy-one-same? l l)) (qy-one-yes (qy-one-same? l k)) (qy-one-yes (qy-one-same? (cddr l) (list-tail l 2))) (qy-one-yes (eq? (list-tail l 3) '())) (display " ")
    (qy-one-yes (eq? (vector-ref v 0) l)) (qy-one-yes (eq? (vector-ref v 1) l)) (qy-one-yes (eq? (hash-ref h 1) l)) (qy-one-yes (eq? (hash-ref h 2) l)) (qy-one-yes (eqv? (hash-ref h 2) k)) (display " ")
    (qy-one-yes (eq? (qy-one-pick (= (car l) 1) l k) l)) (qy-one-yes (eq? (qy-one-pick (= (car l) 2) l k) l)) (qy-one-yes (eq? (list-tail (append k l) 3) l)) (qy-one-yes (eq? (append k l) l))
    (qy-one-yes (eq? (reverse (reverse l)) l)) (qy-one-yes (eq? (append '() l) l)) (qy-one-yes (eq? (map (lambda (x) x) l) l)) (display " ")
    (qy-one-yes (eq? qy-one-top (qy-one-from qy-one-top 1.5))) (qy-one-yes (eq? (qy-one-from qy-one-top 2.5) (cdr qy-one-top))) (qy-one-yes (eq? (qy-one-from qy-one-top 9.5) '())) (display " ")
    (set! m (cdr l)) (qy-one-yes (eq? m l)) (qy-one-yes (eq? m (cdr l))) (set! m (cons 1 m)) (qy-one-yes (eq? m l)) (qy-one-yes (equal? m l)) (qy-one-yes (eq? (cdr m) (cdr l))) (newline) 0))
(qy-one-run)

;; qy-keys: lists as the keys of tables, of numbers, of strings, of symbols, of lists, and lists of several types
(display "qy-keys") (newline)
(define (qy-keys-say x) (display x) (display " "))
(define (qy-keys-count-up n) (let loop ((i 0) (l '())) (if (= i n) (reverse l) (loop (+ i 1) (cons i l)))))
(define-syntax-rule (qy-keys-tally ls) (let ((h (make-hash))) (for-each (lambda (l) (hash-set! h l (+ 1 (hash-ref h l 0)))) ls) h))
(define (qy-keys-lengths n) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i n)) (hash-set! h (qy-keys-count-up i) i)) h))
(define qy-keys-ways-table (make-hash))
(define (qy-keys-ways l t)
  (if (hash-has-key? qy-keys-ways-table (cons t l)) (hash-ref qy-keys-ways-table (cons t l))
      (let ((r (cond ((= t 0) 1) ((or (< t 0) (null? l)) 0) (else (+ (qy-keys-ways (cdr l) t) (qy-keys-ways l (- t (car l)))))))) (hash-set! qy-keys-ways-table (cons t l) r) r)))
(define (qy-keys-run)
  (let ((h (qy-keys-lengths 6)) (r (qy-keys-tally (list (list 1.5) (list 1.5 2) (cons 1.5 '()) '() (list 1.5 2.5))))
        (s (qy-keys-tally (list (list "a" "b") (list "b") (list "a" "b") (list "ab")))) (y (qy-keys-tally (list (list 'a 'b) (list 'b) (cons 'a (list 'b)))))
        (l (qy-keys-tally (list (list (list 1 2) (list 3)) (list (list 1) (list 2 3)) (list (list 1 2) (list 3))))) (m (qy-keys-tally (list (list "a" 1) (list "b" 1) (list "a" 1)))))
    (qy-keys-say (hash-ref h (list 0 1 2) 9)) (qy-keys-say (hash-ref h (list 0 2) 9)) (qy-keys-say (hash-ref h '() 9)) (qy-keys-say (hash-ref h (cons 0 (cons 1 '())) 9)) (qy-keys-say (hash-count h))
    (qy-keys-say (hash-ref r (list 1.5) 0)) (qy-keys-say (hash-ref r (list 1.5 2) 0)) (qy-keys-say (hash-ref r '() 0)) (qy-keys-say (hash-count r))
    (qy-keys-say (hash-ref s (list "a" "b") 0)) (qy-keys-say (hash-ref s (list "ab") 0)) (qy-keys-say (hash-count s)) (qy-keys-say (hash-ref y (list 'a 'b) 0)) (qy-keys-say (hash-count y))
    (qy-keys-say (hash-ref l (list (list 1 2) (list 3)) 0)) (qy-keys-say (hash-ref l (list (list 1 2 3)) 0)) (qy-keys-say (hash-count l)) (qy-keys-say (hash-ref m (list "a" 1) 0)) (qy-keys-say (hash-count m))
    (qy-keys-say (if (equal? h (qy-keys-lengths 6)) 1 0)) (qy-keys-say (if (equal? h (qy-keys-lengths 5)) 1 0)) (qy-keys-say (qy-keys-ways (list 50 25 10 5 1) 100)) (qy-keys-say (hash-count qy-keys-ways-table)) (newline) 0))
(qy-keys-run)
