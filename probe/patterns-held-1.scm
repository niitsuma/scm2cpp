;; Small programs, one form each: vectors that a hash table or a list has, written under a name, in their place or by a function, are the ones that every other name has.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qa-updated-by-name: a vector of a table, updated in place under a name
(define (qa-updated-by-name-run)
  (let ((h (make-hash)))
    (do ((i 0 (+ i 1))) ((= i 3)) (hash-set! h i (make-vector 2 0.0)))
    (do ((k 0 (+ k 1))) ((= k 10))
      (let ((row (hash-ref h (modulo k 3)))) (vector-set! row 0 (+ (vector-ref row 0) 1.0)) (vector-set! row 1 (+ (vector-ref row 1) (* 1.0 k)))))
    (+ (* 100 (vector-ref (hash-ref h 0) 0)) (vector-ref (hash-ref h 1) 1))))
(define (qa-updated-by-name-main) (display (qa-updated-by-name-run)) (newline) 0)

;; qa-used-again: the vector put into the table is used again
(define (qa-used-again-run)
  (let ((h (make-hash)) (v (make-vector 3 1.0)))
    (hash-set! h 7 v)
    (vector-set! v 1 5.0)
    (vector-ref (hash-ref h 7) 1)))
(define (qa-used-again-main) (display (qa-used-again-run)) (newline) 0)

;; qa-two-keys: one vector under two keys
(define (qa-two-keys-run)
  (let ((h (make-hash)))
    (hash-set! h 1 (make-vector 2 1.0))
    (hash-set! h 2 (hash-ref h 1))
    (vector-set! (hash-ref h 1) 0 4.0)
    (vector-ref (hash-ref h 2) 0)))
(define (qa-two-keys-main) (display (qa-two-keys-run)) (newline) 0)

;; qa-handed-back: a table of a function's own, handed back row by row
(define qa-handed-back-h (make-hash))
(define (qa-handed-back-row k) (if (hash-has-key? qa-handed-back-h k) (hash-ref qa-handed-back-h k) (let ((v (make-vector 2 0.0))) (hash-set! qa-handed-back-h k v) v)))
(define (qa-handed-back-main) (let ((a (qa-handed-back-row 1))) (vector-set! a 0 3.0) (display (vector-ref (qa-handed-back-row 1) 0)) (newline) 0))

;; qa-only-read: read only: a copy is as good
(define (qa-only-read-run)
  (let ((h (make-hash)))
    (hash-set! h 1 (make-vector 2 1.5))
    (let ((row (hash-ref h 1))) (+ (vector-ref row 0) (vector-ref row 1)))))
(define (qa-only-read-main) (display (qa-only-read-run)) (newline) 0)

;; qa-replaced-meanwhile: the table gets another vector while a name stands for the old one
(define (qa-replaced-meanwhile-run)
  (let ((h (make-hash)))
    (hash-set! h 1 (make-vector 2 1.5))
    (let ((row (hash-ref h 1))) (hash-set! h 1 (make-vector 2 9.0)) (vector-ref row 0))))
(define (qa-replaced-meanwhile-main) (display (qa-replaced-meanwhile-run)) (newline) 0)

;; qa-in-a-list: a vector of a list, written
(define (qa-in-a-list-run)
  (let* ((l (list (make-vector 2 1.0) (make-vector 2 2.0))) (b (list-ref l 1)))
    (vector-set! b 0 7.0)
    (vector-ref (list-ref l 1) 0)))
(define (qa-in-a-list-main) (display (qa-in-a-list-run)) (newline) 0)

;; qa-on-the-spot: a parameter table, element written directly
(define (qa-on-the-spot-bump! h k) (vector-set! (hash-ref h k) 0 (+ 1.0 (vector-ref (hash-ref h k) 0))))
(define (qa-on-the-spot-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (qa-on-the-spot-bump! h 1) (qa-on-the-spot-bump! h 1) (vector-ref (hash-ref h 1) 0)))
(define (qa-on-the-spot-main) (display (qa-on-the-spot-run)) (newline) 0)

;; qa-top-level: a global table
(define qa-top-level-h (make-hash))
(define (qa-top-level-bump! k) (vector-set! (hash-ref qa-top-level-h k) 0 (+ 1.0 (vector-ref (hash-ref qa-top-level-h k) 0))))
(define (qa-top-level-run) (hash-set! qa-top-level-h 1 (make-vector 2 1.0)) (qa-top-level-bump! 1) (qa-top-level-bump! 1) (vector-ref (hash-ref qa-top-level-h 1) 0))
(define (qa-top-level-main) (display (qa-top-level-run)) (newline) 0)

;; qa-list-element: an element of a list written directly
(define (qa-list-element-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (vector-set! (car l) 0 7.0) (vector-set! (list-ref l 1) 1 5.0) (+ (vector-ref (car l) 0) (* 10 (vector-ref (list-ref l 1) 1)))))
(define (qa-list-element-main) (display (qa-list-element-run)) (newline) 0)

;; qa-by-a-function: handed to a function that writes it
(define (qa-by-a-function-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (vector-set! v i x)))
(define (qa-by-a-function-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (qa-by-a-function-fill! (hash-ref h 1) 3.0) (vector-ref (hash-ref h 1) 1)))
(define (qa-by-a-function-main) (display (qa-by-a-function-run)) (newline) 0)

;; qa-list-by-a-function: the same with a list
(define (qa-list-by-a-function-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (vector-set! v i x)))
(define (qa-list-by-a-function-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (qa-list-by-a-function-fill! (car l) 3.0) (qa-list-by-a-function-fill! (cadr l) 4.0) (+ (vector-ref (car l) 1) (* 10 (vector-ref (list-ref l 1) 1)))))
(define (qa-list-by-a-function-main) (display (qa-list-by-a-function-run)) (newline) 0)

;; qa-filled: vector-fill!
(define (qa-filled-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (vector-fill! (hash-ref h 1) 3.0) (vector-ref (hash-ref h 1) 1)))
(define (qa-filled-main) (display (qa-filled-run)) (newline) 0)

;; qa-cadr: cadr, car of cdr
(define (qa-cadr-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (vector-set! (cadr l) 0 7.0) (vector-set! (car (cdr l)) 1 5.0) (+ (vector-ref (cadr l) 0) (* 10 (vector-ref (list-ref l 1) 1)))))
(define (qa-cadr-main) (display (qa-cadr-run)) (newline) 0)

;; qa-over-a-list: over a list by a loop, written
(define (qa-over-a-list-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (let loop ((r l)) (if (null? r) 0 (begin (vector-set! (car r) 0 (+ 10.0 (vector-ref (car r) 0))) (loop (cdr r))))) (+ (vector-ref (car l) 0) (vector-ref (cadr l) 0))))
(define (qa-over-a-list-main) (display (qa-over-a-list-run)) (newline) 0)

;; qa-over-a-list-read: over a list by a loop, read
(define (qa-over-a-list-read-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (let loop ((r l) (s 0.0)) (if (null? r) s (loop (cdr r) (+ s (vector-ref (car r) 0)))))))
(define (qa-over-a-list-read-main) (display (qa-over-a-list-read-run)) (newline) 0)

;; qa-longer-list: a longer list from a shorter one
(define (qa-longer-list-run) (let* ((l (list (make-vector 2 1.0))) (m (cons (make-vector 2 2.0) l))) (vector-set! (car l) 0 7.0) (vector-ref (cadr m) 0)))
(define (qa-longer-list-main) (display (qa-longer-list-run)) (newline) 0)

;; qa-for-each: for-each over a list of vectors
(define (qa-for-each-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (for-each (lambda (v) (vector-set! v 0 (+ 10.0 (vector-ref v 0)))) l) (+ (vector-ref (car l) 0) (vector-ref (list-ref l 1) 0))))
(define (qa-for-each-main) (display (qa-for-each-run)) (newline) 0)

;; qa-list-parameter: the list a parameter
(define (qa-list-parameter-bump! l) (let ((v (car l))) (vector-set! v 0 (+ 1.0 (vector-ref v 0)))))
(define (qa-list-parameter-run) (let ((l (list (make-vector 2 1.0) (make-vector 2 2.0)))) (qa-list-parameter-bump! l) (qa-list-parameter-bump! l) (vector-ref (car l) 0)))
(define (qa-list-parameter-main) (display (qa-list-parameter-run)) (newline) 0)

;; qa-name-handed-on: a name handed on
(define (qa-name-handed-on-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (vector-set! v i x)))
(define (qa-name-handed-on-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h 1))) (qa-name-handed-on-fill! row 3.0)) (vector-ref (hash-ref h 1) 1)))
(define (qa-name-handed-on-main) (display (qa-name-handed-on-run)) (newline) 0)

;; qa-defined-name: a define in a body
(define (qa-defined-name-run) (define h (make-hash)) (hash-set! h 1 (make-vector 2 1.0)) (let () (define row (hash-ref h 1)) (vector-set! row 0 3.0)) (vector-ref (hash-ref h 1) 0))
(define (qa-defined-name-main) (display (qa-defined-name-run)) (newline) 0)

;; qa-in-a-loop: written in a loop
(define (qa-in-a-loop-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 4 1.0)) (let ((row (hash-ref h 1))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! row i (* 2.0 i)))) (+ (vector-ref (hash-ref h 1) 3) (vector-ref (hash-ref h 1) 1))))
(define (qa-in-a-loop-main) (display (qa-in-a-loop-run)) (newline) 0)

;; qa-two-names: two names for one vector
(define (qa-two-names-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((a (hash-ref h 1)) (b (hash-ref h 1))) (vector-set! a 0 3.0) (vector-ref b 0))))
(define (qa-two-names-main) (display (qa-two-names-run)) (newline) 0)

;; qa-one-of-two: a name of one of two
(define (qa-one-of-two-run c) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (hash-set! h 2 (make-vector 2 2.0)) (let ((row (if (> c 0) (hash-ref h 1) (hash-ref h 2)))) (vector-set! row 0 9.0)) (+ (vector-ref (hash-ref h 1) 0) (* 10 (vector-ref (hash-ref h 2) 0)))))
(define (qa-one-of-two-main) (display (qa-one-of-two-run 1)) (newline) (display (qa-one-of-two-run -1)) (newline) 0)

;; qa-there-or-new: the vector there, or a new one
(define (qa-there-or-new-run k) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (if (hash-has-key? h k) (hash-ref h k) (make-vector 2 5.0)))) (vector-set! row 0 (+ 9.0 (vector-ref row 0))) (+ (vector-ref row 0) (* 100 (vector-ref (hash-ref h 1) 0))))))
(define (qa-there-or-new-main) (display (qa-there-or-new-run 1)) (newline) (display (qa-there-or-new-run 2)) (newline) 0)

;; qa-other-value: hash-ref with another value
(define (qa-other-value-run k) (let ((h (make-hash)) (z (make-vector 2 5.0))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h k z))) (vector-set! row 0 (+ 9.0 (vector-ref row 0))) (+ (vector-ref z 0) (* 100 (vector-ref (hash-ref h 1) 0))))))
(define (qa-other-value-main) (display (qa-other-value-run 1)) (newline) (display (qa-other-value-run 2)) (newline) 0)

;; qa-matrices: a table of matrices
(define (qa-matrices-run) (let ((h (make-hash))) (hash-set! h 1 (vector (make-vector 2 1.0) (make-vector 2 2.0))) (let ((r (vector-ref (hash-ref h 1) 1))) (vector-set! r 0 7.0)) (let ((m (hash-ref h 1))) (vector-set! (vector-ref m 0) 1 5.0)) (+ (vector-ref (vector-ref (hash-ref h 1) 1) 0) (* 10 (vector-ref (vector-ref (hash-ref h 1) 0) 1)))))
(define (qa-matrices-main) (display (qa-matrices-run)) (newline) 0)

;; qa-array-of-tables: an array of tables
(define (qa-array-of-tables-run) (let ((ts (vector (make-hash) (make-hash)))) (hash-set! (vector-ref ts 1) 5 (make-vector 2 1.0)) (let ((r (hash-ref (vector-ref ts 1) 5))) (vector-set! r 0 7.0)) (vector-ref (hash-ref (vector-ref ts 1) 5) 0)))
(define (qa-array-of-tables-main) (display (qa-array-of-tables-run)) (newline) 0)

;; qa-loop-variable: a loop variable that goes over the table
(define (qa-loop-variable-run) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i 3)) (hash-set! h i (make-vector 2 (* 1.0 i)))) (do ((i 0 (+ i 1)) (cur (hash-ref h 0) (hash-ref h (modulo (+ i 1) 3)))) ((= i 3)) (vector-set! cur 1 (+ 10.0 (vector-ref cur 1)))) (+ (vector-ref (hash-ref h 0) 1) (vector-ref (hash-ref h 1) 1) (vector-ref (hash-ref h 2) 1))))
(define (qa-loop-variable-main) (display (qa-loop-variable-run)) (newline) 0)

;; qa-captured: a name captured by a closure
(define (qa-captured-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let* ((row (hash-ref h 1)) (put (lambda (x) (vector-set! row 0 x)))) (put 4.0) (put 6.0)) (vector-ref (hash-ref h 1) 0)))
(define (qa-captured-main) (display (qa-captured-run)) (newline) 0)

;; qa-other-key: another key gets a vector meanwhile
(define (qa-other-key-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h 1))) (hash-set! h 2 (make-vector 2 2.0)) (vector-set! row 0 5.0)) (+ (vector-ref (hash-ref h 1) 0) (vector-ref (hash-ref h 2) 0))))
(define (qa-other-key-main) (display (qa-other-key-run)) (newline) 0)

;; qa-same-key: the same key gets another vector meanwhile
(define (qa-same-key-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h 1))) (hash-set! h 1 (make-vector 2 2.0)) (vector-set! row 0 5.0) (+ (vector-ref row 0) (* 10 (vector-ref (hash-ref h 1) 0))))))
(define (qa-same-key-main) (display (qa-same-key-run)) (newline) 0)

;; qa-table-handed-on: the table is handed to a function that writes in it
(define (qa-table-handed-on-bump! h k) (vector-set! (hash-ref h k) 0 (+ 1.0 (vector-ref (hash-ref h k) 0))))
(define (qa-table-handed-on-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h 1))) (qa-table-handed-on-bump! h 1) (vector-set! row 1 5.0) (+ (vector-ref row 0) (* 10 (vector-ref (hash-ref h 1) 1))))))
(define (qa-table-handed-on-main) (display (qa-table-handed-on-run)) (newline) 0)

;; qa-replaced-by-a-function: ... that puts another vector there
(define (qa-replaced-by-a-function-renew! h k) (hash-set! h k (make-vector 2 8.0)))
(define (qa-replaced-by-a-function-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (let ((row (hash-ref h 1))) (qa-replaced-by-a-function-renew! h 1) (+ (vector-ref row 0) (* 10 (vector-ref (hash-ref h 1) 1))))))
(define (qa-replaced-by-a-function-main) (display (qa-replaced-by-a-function-run)) (newline) 0)

;; qa-replaced-top-level: ... a global table
(define qa-replaced-top-level-h (make-hash))
(define (qa-replaced-top-level-renew! k) (hash-set! qa-replaced-top-level-h k (make-vector 2 8.0)))
(define (qa-replaced-top-level-run) (hash-set! qa-replaced-top-level-h 1 (make-vector 2 1.0)) (let ((row (hash-ref qa-replaced-top-level-h 1))) (qa-replaced-top-level-renew! 1) (+ (vector-ref row 0) (* 10 (vector-ref (hash-ref qa-replaced-top-level-h 1) 1)))))
(define (qa-replaced-top-level-main) (display (qa-replaced-top-level-run)) (newline) 0)

;; qa-run-time-lengths: a name in a function, the table global, run-time lengths
(define qa-run-time-lengths-h (make-hash))
(define (qa-run-time-lengths-bump! k n) (let ((row (hash-ref qa-run-time-lengths-h k))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! row i (+ 1.0 (vector-ref row i))))))
(define (qa-run-time-lengths-run n) (hash-set! qa-run-time-lengths-h 1 (make-vector n 1.0)) (qa-run-time-lengths-bump! 1 n) (qa-run-time-lengths-bump! 1 n) (vector-ref (hash-ref qa-run-time-lengths-h 1) (- n 1)))
(define (qa-run-time-lengths-main) (display (qa-run-time-lengths-run 5)) (newline) 0)

;; qa-keys: string and symbol keys
(define (qa-keys-run) (let ((h (make-hash))) (hash-set! h "a" (make-vector 2 1.0)) (hash-set! h "b" (make-vector 2 2.0)) (let ((a (hash-ref h "a")) (b (hash-ref h "b"))) (vector-set! a 0 (vector-ref b 1)) (vector-set! b 1 9.0)) (+ (vector-ref (hash-ref h "a") 0) (vector-ref (hash-ref h "b") 1))))
(define (qa-keys-main) (display (qa-keys-run)) (newline) 0)

;; qa-exchanged: integers, exchanged
(define (qa-exchanged-run) (let ((h (make-hash))) (hash-set! h 1 (vector 1 2 3)) (let* ((v (hash-ref h 1)) (t (vector-ref v 0))) (vector-set! v 0 (vector-ref v 2)) (vector-set! v 2 t)) (+ (* 100 (vector-ref (hash-ref h 1) 0)) (vector-ref (hash-ref h 1) 2))))
(define (qa-exchanged-main) (display (qa-exchanged-run)) (newline) 0)

;; qa-put-by-a-function: put there by a function
(define (qa-put-by-a-function-put! h k v) (hash-set! h k v))
(define (qa-put-by-a-function-run) (let ((h (make-hash)) (v (make-vector 2 1.0))) (qa-put-by-a-function-put! h 1 v) (vector-set! v 0 6.0) (vector-ref (hash-ref h 1) 0)))
(define (qa-put-by-a-function-main) (display (qa-put-by-a-function-run)) (newline) 0)

;; qa-found-or-made: found or made, by a function, global table
(define qa-found-or-made-h (make-hash))
(define (qa-found-or-made-cell k) (if (hash-has-key? qa-found-or-made-h k) (hash-ref qa-found-or-made-h k) (let ((v (make-vector 2 0.0))) (hash-set! qa-found-or-made-h k v) v)))
(define (qa-found-or-made-add! k x) (let ((c (qa-found-or-made-cell k))) (vector-set! c 0 (+ (vector-ref c 0) x)) (vector-set! c 1 (+ 1.0 (vector-ref c 1)))))
(define (qa-found-or-made-run) (qa-found-or-made-add! 1 2.0) (qa-found-or-made-add! 2 5.0) (qa-found-or-made-add! 1 3.0) (+ (vector-ref (hash-ref qa-found-or-made-h 1) 0) (* 10 (vector-ref (hash-ref qa-found-or-made-h 1) 1)) (* 100 (vector-ref (hash-ref qa-found-or-made-h 2) 0))))
(define (qa-found-or-made-main) (display (qa-found-or-made-run)) (newline) 0)

;; qa-found-or-made-there: found or made, on the spot
(define (qa-found-or-made-there-run) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i 7)) (let* ((k (modulo i 3)) (c (if (hash-has-key? h k) (hash-ref h k) (let ((v (make-vector 2 0.0))) (hash-set! h k v) v)))) (vector-set! c 0 (+ (vector-ref c 0) i)))) (+ (vector-ref (hash-ref h 0) 0) (* 100 (vector-ref (hash-ref h 1) 0)))))
(define (qa-found-or-made-there-main) (display (qa-found-or-made-there-run)) (newline) 0)

;; qa-missing-put: put there if missing, then named
(define (qa-missing-put-run) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i 7)) (let ((k (modulo i 3))) (if (not (hash-has-key? h k)) (hash-set! h k (make-vector 2 0.0))) (let ((c (hash-ref h k))) (vector-set! c 0 (+ (vector-ref c 0) i))))) (+ (vector-ref (hash-ref h 0) 0) (* 100 (vector-ref (hash-ref h 1) 0)))))
(define (qa-missing-put-main) (display (qa-missing-put-run)) (newline) 0)

;; qa-global-vector: a global vector put there
(define qa-global-vector-g (make-vector 2 1.0))
(define (qa-global-vector-run) (let ((h (make-hash))) (hash-set! h 1 qa-global-vector-g) (vector-set! qa-global-vector-g 0 6.0) (vector-ref (hash-ref h 1) 0)))
(define (qa-global-vector-main) (display (qa-global-vector-run)) (newline) 0)

;; qa-row-of-an-array: a row of an array put there
(define (qa-row-of-an-array-run) (let ((h (make-hash)) (m (vector (make-vector 2 1.0) (make-vector 2 2.0)))) (hash-set! h 1 (vector-ref m 1)) (vector-set! (vector-ref m 1) 0 6.0) (vector-ref (hash-ref h 1) 0)))
(define (qa-row-of-an-array-main) (display (qa-row-of-an-array-run)) (newline) 0)

;; qa-two-tables: one vector in two tables
(define (qa-two-tables-run) (let ((h (make-hash)) (g (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (hash-set! g 5 (hash-ref h 1)) (vector-set! (hash-ref g 5) 0 6.0) (vector-ref (hash-ref h 1) 0)))
(define (qa-two-tables-main) (display (qa-two-tables-run)) (newline) 0)

;; qa-into-an-array: from the table into an array
(define (qa-into-an-array-run) (let ((h (make-hash)) (m (make-vector 2 (vector 0.0 0.0)))) (hash-set! h 1 (vector 1.0 2.0)) (vector-set! m 1 (hash-ref h 1)) (vector-set! (hash-ref h 1) 0 6.0) (vector-ref (vector-ref m 1) 0)))
(define (qa-into-an-array-main) (display (qa-into-an-array-run)) (newline) 0)

;; qa-filled-first: filled, put away, read again
(define (qa-filled-first-run) (let ((h (make-hash))) (let ((v (make-vector 2 0.0))) (vector-set! v 0 5.0) (hash-set! h 1 v) (+ (vector-ref v 0) (vector-ref (hash-ref h 1) 0)))))
(define (qa-filled-first-main) (display (qa-filled-first-run)) (newline) 0)

;; qa-buffer: a buffer put away again and again
(define (qa-buffer-run) (let ((h (make-hash)) (v (make-vector 2 0.0))) (do ((k 0 (+ k 1))) ((= k 3)) (vector-set! v 0 (* 1.0 k)) (hash-set! h k v)) (+ (vector-ref (hash-ref h 0) 0) (* 10 (vector-ref (hash-ref h 2) 0)))))
(define (qa-buffer-main) (display (qa-buffer-run)) (newline) 0)

;; qa-memoised: memoised vectors, only read
(define qa-memoised-memo (make-hash))
(define (qa-memoised-row n) (if (hash-has-key? qa-memoised-memo n) (hash-ref qa-memoised-memo n) (let ((v (make-vector 3 (* 1.0 n)))) (vector-set! v 0 1.0) (hash-set! qa-memoised-memo n v) v)))
(define (qa-memoised-run) (let ((a (qa-memoised-row 3)) (b (qa-memoised-row 3))) (+ (vector-ref a 0) (vector-ref b 1) (vector-ref (qa-memoised-row 4) 2))))
(define (qa-memoised-main) (display (qa-memoised-run)) (newline) 0)

;; qa-two-lengths: two lengths in one table, read
(define (qa-two-lengths-run) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 1.0)) (hash-set! h 2 (make-vector 3 2.0)) (+ (vector-length (hash-ref h 1)) (* 10 (vector-length (hash-ref h 2))) (vector-ref (hash-ref h 2) 2))))
(define (qa-two-lengths-main) (display (qa-two-lengths-run)) (newline) 0)

;; qa-a-run-time-length: ... one of a length known at run time
(define (qa-a-run-time-length-run n) (let ((h (make-hash))) (hash-set! h 1 (vector 1.0 2.0)) (hash-set! h 2 (make-vector n 3.0)) (+ (vector-length (hash-ref h 1)) (* 10 (vector-length (hash-ref h 2))) (vector-ref (hash-ref h 2) 2))))
(define (qa-a-run-time-length-main) (display (qa-a-run-time-length-run 4)) (newline) 0)

;; qa-names-of-two-lengths: ... names of two lengths
(define (qa-names-of-two-lengths-run n) (let ((h (make-hash)) (a (make-vector 2 1.0)) (b (make-vector n 2.0))) (hash-set! h 1 a) (hash-set! h 2 b) (+ (vector-length (hash-ref h 1)) (* 10 (vector-length (hash-ref h 2))) (vector-ref (hash-ref h 2) 2))))
(define (qa-names-of-two-lengths-main) (display (qa-names-of-two-lengths-run 4)) (newline) 0)

;; qa-table-of-tables: a table of tables
(define (qa-table-of-tables-run) (let ((h (make-hash))) (hash-set! h 1 (make-hash)) (hash-set! (hash-ref h 1) 5 2.5) (let ((t (hash-ref h 1))) (hash-set! t 6 3.5)) (+ (hash-ref (hash-ref h 1) 5) (hash-count (hash-ref h 1)))))
(define (qa-table-of-tables-main) (display (qa-table-of-tables-run)) (newline) 0)

;; qa-vector-of-tables: a vector of tables, one named
(define (qa-vector-of-tables-run) (let ((ts (vector (make-hash) (make-hash)))) (let ((t (vector-ref ts 1))) (hash-set! t 6 3.5)) (hash-count (vector-ref ts 1))))
(define (qa-vector-of-tables-main) (display (qa-vector-of-tables-run)) (newline) 0)

;; qa-numbers-beside: a table of numbers beside one of vectors
(define (qa-numbers-beside-run) (let ((h (make-hash)) (c (make-hash))) (hash-set! c 1 5) (hash-set! h 1 (make-vector 2 1.0)) (hash-set! c 1 (+ 1 (hash-ref c 1))) (let ((r (hash-ref h 1))) (vector-set! r 0 (* 1.0 (hash-ref c 1)))) (+ (vector-ref (hash-ref h 1) 0) (hash-ref c 1))))
(define (qa-numbers-beside-main) (display (qa-numbers-beside-run)) (newline) 0)

;; qa-one-by-one: a vector of a table, each element from the one before
(define (qa-one-by-one-run n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 1.0))
  (do ((i 1 (+ i 1))) ((= i n)) (vector-set! (hash-ref h 1) i (+ 1.0 (vector-ref (hash-ref h 1) (- i 1)))))
  (vector-ref (hash-ref h 1) (- n 1))))
(define (qa-one-by-one-main) (display (qa-one-by-one-run 5000)) (newline) 0)

;; qa-name-and-table: ... under a name and through the table
(define (qa-name-and-table-run n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 1.0))
  (let ((row (hash-ref h 1))) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! row i (+ 1.0 (vector-ref (hash-ref h 1) (- i 1))))))
  (vector-ref (hash-ref h 1) (- n 1))))
(define (qa-name-and-table-main) (display (qa-name-and-table-run 5000)) (newline) 0)

;; qa-two-names-handed-on: ... the two handed to a function
(define (qa-two-names-handed-on-shift! a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1.0 (vector-ref b (- i 1))))))
(define (qa-two-names-handed-on-run n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 1.0))
  (let ((a (hash-ref h 1)) (b (hash-ref h 1))) (qa-two-names-handed-on-shift! a b n))
  (vector-ref (hash-ref h 1) (- n 1))))
(define (qa-two-names-handed-on-main) (display (qa-two-names-handed-on-run 5000)) (newline) 0)

;; qa-writes-by-a-call: a loop that calls a function that writes in the table
(define (qa-writes-by-a-call-bump! h k) (let ((row (hash-ref h k))) (vector-set! row 0 (+ 1.0 (vector-ref row 0)))))
(define (qa-writes-by-a-call-run n) (let ((h (make-hash))) (hash-set! h 1 (make-vector 2 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (qa-writes-by-a-call-bump! h 1)) (vector-ref (hash-ref h 1) 0)))
(define (qa-writes-by-a-call-main) (display (qa-writes-by-a-call-run 5000)) (newline) 0)

;; qa-another-vector: another vector filled from one of the table: any order will do
(define (qa-another-vector-run n) (let ((h (make-hash)) (v (make-vector n 1.0))) (hash-set! h 1 (make-vector n 3.0))
  (let ((a (hash-ref h 1))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ 1.0 (vector-ref a i)))) (vector-set! a 0 9.0))
  (+ (vector-ref v (- n 1)) (vector-ref (hash-ref h 1) 0))))
(define (qa-another-vector-main) (display (qa-another-vector-run 5000)) (newline) 0)

;; qa-global-replaced: a variable of the top level, put into a table, then given a new vector
(define qa-global-replaced-h (make-hash))
(define qa-global-replaced-cur (make-vector 2 0.0))
(define (qa-global-replaced-save! k) (hash-set! qa-global-replaced-h k qa-global-replaced-cur) 0)
(define (qa-global-replaced-next!) (set! qa-global-replaced-cur (make-vector 2 0.0)) 0)
(define (qa-global-replaced-run) (qa-global-replaced-save! 1) (vector-set! qa-global-replaced-cur 0 5.0) (qa-global-replaced-next!) (vector-set! qa-global-replaced-cur 0 7.0) (qa-global-replaced-save! 2) (vector-set! qa-global-replaced-cur 1 8.0)
  (+ (vector-ref (hash-ref qa-global-replaced-h 1) 0) (* 10 (vector-ref (hash-ref qa-global-replaced-h 2) 0)) (* 100 (vector-ref (hash-ref qa-global-replaced-h 2) 1))))
(define (qa-global-replaced-main) (display (qa-global-replaced-run)) (newline) 0)

;; qa-row-by-name: from the table into an array, written by its name
(define (qa-row-by-name-run) (let ((h (make-hash)) (m (make-vector 2 (vector 0.0 0.0)))) (hash-set! h 1 (vector 1.0 2.0))
  (let ((row (hash-ref h 1))) (vector-set! m 1 row) (vector-set! row 0 6.0) (+ (vector-ref (vector-ref m 1) 0) (* 10 (vector-ref (hash-ref h 1) 0))))))
(define (qa-row-by-name-main) (display (qa-row-by-name-run)) (newline) 0)

;; qa-row-in-array: ... written in the array
(define (qa-row-in-array-run) (let ((h (make-hash)) (m (make-vector 2 (vector 0.0 0.0)))) (hash-set! h 1 (vector 1.0 2.0))
  (let ((row (hash-ref h 1))) (vector-set! m 1 row) (vector-set! (vector-ref m 1) 0 6.0) (+ (vector-ref row 0) (* 10 (vector-ref (hash-ref h 1) 0))))))
(define (qa-row-in-array-main) (display (qa-row-in-array-run)) (newline) 0)

;; qa-new-in-a-loop: given a new one in a loop
(define (qa-new-in-a-loop-run) (let ((h (make-hash)) (v (make-vector 2 0.0)))
  (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! v 0 (* 1.0 i)) (hash-set! h i v) (vector-set! v 1 (* 2.0 i)) (when (= 1 (modulo i 2)) (set! v (make-vector 2 0.0))))
  (+ (vector-ref (hash-ref h 0) 0) (* 10 (vector-ref (hash-ref h 1) 1)) (* 100 (vector-ref (hash-ref h 2) 0)))))
(define (qa-new-in-a-loop-main) (display (qa-new-in-a-loop-run)) (newline) 0)

;; qa-consed: a list made by cons in a loop, its vectors written
(define (qa-consed-run) (let ((l (list (make-vector 2 0.0)))) (do ((i 1 (+ i 1))) ((= i 4)) (set! l (cons (make-vector 2 (* 1.0 i)) l)))
  (vector-set! (car l) 0 9.0) (let ((r (list-ref l 2))) (vector-set! r 1 5.0)) (+ (vector-ref (list-ref l 0) 0) (* 10 (vector-ref (list-ref l 2) 1)))))
(define (qa-consed-main) (display (qa-consed-run)) (newline) 0)

;; qa-names-swapped: two names taken in a loop, swapped
(define (qa-names-swapped-run) (let ((h (make-hash))) (hash-set! h 0 (make-vector 3 1.0)) (hash-set! h 1 (make-vector 3 2.0))
  (do ((k 0 (+ k 1)) (a (hash-ref h 0) b) (b (hash-ref h 1) a)) ((= k 5)) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! b i (+ (vector-ref a i) (vector-ref b i)))))
  (+ (vector-ref (hash-ref h 0) 1) (* 100 (vector-ref (hash-ref h 1) 2)))))
(define (qa-names-swapped-main) (display (qa-names-swapped-run)) (newline) 0)

;; qa-put-away: filled, put away, read
(define (qa-put-away-run n) (let ((h (make-hash))) (do ((k 0 (+ k 1))) ((= k 3)) (let ((v (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (* 1.0 i) (if (> k 0) (vector-ref (hash-ref h (- k 1)) i) 0.0)))) (hash-set! h k v)))
  (vector-ref (hash-ref h 2) (- n 1))))
(define (qa-put-away-main) (display (qa-put-away-run 2000)) (newline) 0)

;; qa-one-expression: a vector found or made, in one expression
(define qa-one-expression-h (make-hash))
(define (qa-one-expression-run) (do ((i 0 (+ i 1))) ((= i 6)) (let ((v (if (hash-has-key? qa-one-expression-h (modulo i 2)) (hash-ref qa-one-expression-h (modulo i 2)) (make-vector 2 0.0)))) (vector-set! v 0 (+ (* 1.0 i) (vector-ref v 0))) (hash-set! qa-one-expression-h (modulo i 2) v)))
  (+ (vector-ref (hash-ref qa-one-expression-h 0) 0) (* 10 (vector-ref (hash-ref qa-one-expression-h 1) 0))))
(define (qa-one-expression-main) (display (qa-one-expression-run)) (newline) 0)

;; qa-consed-up
;; lists spelled out by cons, of vectors that are written, of numbers, handed on; and one made longer
(define (qa-consed-up-sum l) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))
(define (qa-consed-up-halve! l) (for-each (lambda (v) (vector-set! v 0 (* 0.5 (vector-ref v 0)))) l) 0)
(define (qa-consed-up-main)
  (let* ((v (make-vector 2 1.0)) (w (make-vector 2 8.0)) (l (cons v (cons w '()))) (k (cons 4 (cons 5 (cons 6 '())))) (one (cons v '())))
    (vector-set! v 1 7.0) (qa-consed-up-halve! l)
    (display (vector-ref (car one) 1)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (display " ")
    (vector-set! (car (cdr l)) 1 3.0) (display (vector-ref w 1)) (display " ")
    (display (qa-consed-up-sum k)) (display " ") (display (qa-consed-up-sum (cons 10 k))) (display " ") (display (qa-consed-up-sum (cons 1 '()))) (newline) 0))

;; qa-walked-by-its-name
(define (qa-walked-by-its-name-sum l) (let loop ((l l) (s 0)) (if (null? l) s (loop (cdr l) (+ s (car l))))))
(define (qa-walked-by-its-name-main) (let ((k (list 4 5 6))) (display (qa-walked-by-its-name-sum k)) (newline) 0))

;; qa-consed-number
(define (qa-consed-number-sum l) (let loop ((r l) (s 0)) (if (null? r) s (loop (cdr r) (+ s (car r))))))
(define (qa-consed-number-main) (let ((k (list 4 5 6))) (display (qa-consed-number-sum (cons 10 k))) (newline) 0))

;; qa-one-consed: over a list of vectors
(define (qa-one-consed-run)
  (let ((l (cons (make-vector 2 1.0) (cons (make-vector 2 2.0) '()))))
    (for-each (lambda (v) (vector-set! v 0 (+ 10.0 (vector-ref v 0)))) l)
    (+ (vector-ref (car l) 0) (vector-ref (list-ref l 1) 0))))
(define (qa-one-consed-main) (display (qa-one-consed-run)) (newline) 0)

;; qa-consed-to-a-list: a vector put into a list and used again
(define (qa-consed-to-a-list-run)
  (let* ((v (make-vector 2 1.0)) (l (cons v '())))
    (vector-set! v 0 7.0)
    (vector-ref (car l) 0)))
(define (qa-consed-to-a-list-main) (display (qa-consed-to-a-list-run)) (newline) 0)

;; qa-one-of-two-lists
;; a list and a table that a function gives, one of two
(define (qa-one-of-two-lists-pick a b k) (if (= k 1) a b))
(define (qa-one-of-two-lists-of l k) (if (= k 0) (car l) (list-ref l 1)))
(define (qa-one-of-two-lists-table t u k) (if (> k 0) t u))
(define (qa-one-of-two-lists-main)
  (let ((l (list (vector 1.0 2.0) (vector 3.0 4.0))) (t (make-hash)) (u (make-hash)))
    (vector-set! (qa-one-of-two-lists-of l 0) 0 5.0) (vector-set! (qa-one-of-two-lists-of l 1) 1 6.0)
    (display (vector-ref (car l) 0)) (display " ") (display (vector-ref (cadr l) 1)) (display " ")
    (hash-set! t 0 1.0) (hash-set! u 0 2.0)
    (hash-set! (qa-one-of-two-lists-table t u 1) 1 7.0) (let ((v (qa-one-of-two-lists-table t u 0))) (hash-set! v 1 8.0))
    (display (hash-ref t 1)) (display " ") (display (hash-ref u 1)) (display " ") (display (hash-count t)) (newline)
    (let ((r (qa-one-of-two-lists-pick (car l) (cadr l) 2))) (vector-set! r 0 9.0) (display (vector-ref (cadr l) 0)) (newline))
    0))

;; qa-loop-value-put-away
;; a loop's value is one of its variables: named, handed on, put into a table, given back
(define (qa-loop-value-put-away-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (qa-loop-value-put-away-named a b n) (let ((d (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) x) (vector-set! x 0 (* 1.0 k))))) (vector-set! d 1 7.0) (+ (vector-ref a 1) (* 10.0 (vector-ref b 1)))))
(define (qa-loop-value-put-away-handed a b n) (qa-loop-value-put-away-bump! (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) x) (vector-set! x 0 (* 1.0 k)))))
(define (qa-loop-value-put-away-kept h a b n) (hash-set! h n (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) y) (vector-set! x 1 (* 2.0 k)))) (vector-set! (hash-ref h n) 0 6.5) 0)
(define (qa-loop-value-put-away-read-only a b n) (let ((d (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) x) (vector-set! x 0 (* 1.0 k))))) (vector-ref d 0)))
(define (qa-loop-value-put-away-show a b) (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref b 0)) (display " ") (display (vector-ref b 1)) (newline))
(define (qa-loop-value-put-away-main)
  (let ((n 3) (h (make-hash)) (v (vector 1.0 2.0)) (w (vector 3.0 4.0)))
    (display (qa-loop-value-put-away-named v w n)) (newline) (qa-loop-value-put-away-show v w)
    (display (qa-loop-value-put-away-handed v w n)) (newline) (qa-loop-value-put-away-show v w)
    (qa-loop-value-put-away-kept h v w 2) (qa-loop-value-put-away-kept h v w 3) (qa-loop-value-put-away-show v w)
    (vector-set! v 1 0.5) (display (vector-ref (hash-ref h 2) 1)) (display " ") (display (vector-ref (hash-ref h 3) 1)) (newline)
    (display (qa-loop-value-put-away-read-only v w 4)) (newline)
    0))

;; qa-numbers-walked: a list of numbers walked by a loop with a value
(define (qa-numbers-walked-sum l) (let loop ((r l) (s 0.0)) (if (null? r) s (loop (cdr r) (+ s (car r))))))
(define (qa-numbers-walked-main) (display (qa-numbers-walked-sum (list 1.0 2.0 3.5))) (newline) 0)

;; qa-walked-by-itself: ... by a function that calls itself
(define (qa-walked-by-itself-sum l) (if (null? l) 0.0 (+ (car l) (qa-walked-by-itself-sum (cdr l)))))
(define (qa-walked-by-itself-main) (display (qa-walked-by-itself-sum (list 1.0 2.0 3.5))) (newline) 0)

;; qa-walked-by-do: ... by a do loop
(define (qa-walked-by-do-sum l) (do ((r l (cdr r)) (s 0.0 (+ s (car r)))) ((null? r) s)))
(define (qa-walked-by-do-main) (display (qa-walked-by-do-sum (list 1.0 2.0 3.5))) (newline) 0)

;; qa-written-on-the-way: a list of vectors, written on the way
(define (qa-written-on-the-way-up! l) (let loop ((r l) (s 0.0)) (if (null? r) s (begin (vector-set! (car r) 0 (+ 10.0 (vector-ref (car r) 0))) (loop (cdr r) (+ s (vector-ref (car r) 0)))))))
(define (qa-written-on-the-way-main) (let ((l (list (vector 1.0 2.0) (vector 3.5 4.0)))) (display (qa-written-on-the-way-up! l)) (display " ") (display (vector-ref (car l) 0)) (display " ") (display (vector-ref (list-ref l 1) 0)) (newline) 0))

;; qa-made-in-place: tables made where they are used: put into a table, a list, an array, handed to a function, given back
(define (qa-made-in-place-put! t k x) (hash-set! t k x) t)
(define (qa-made-in-place-fresh k) (if (> k 1) (make-hash) (qa-made-in-place-put! (make-hash) 0 (* 1.0 k))))
(define (qa-made-in-place-run n)
  (let ((h (make-hash)) (l (list (make-hash) (make-hash))) (m (vector (make-hash) (make-hash))))
    (do ((k 0 (+ k 1))) ((= k n))
      (hash-set! h k (make-hash))
      (hash-set! (hash-ref h k) 7 (* 1.5 k)))
    (hash-set! (list-ref l 1) 3 2.5)
    (hash-set! (vector-ref m 1) 4 3.5)
    (let ((a (hash-ref h 1)) (b (list-ref l 1)) (c (vector-ref m 1)) (d (qa-made-in-place-fresh 1)))
      (hash-set! a 8 10.0) (hash-set! b 9 20.0) (hash-set! c 9 30.0) (hash-set! d 1 40.0)
      (hash-set! h 5 (qa-made-in-place-fresh 1)))
    (+ (hash-ref (hash-ref h 1) 8) (hash-ref (list-ref l 1) 9) (hash-ref (vector-ref m 1) 9)
       (hash-ref (hash-ref h 5) 0) (* 100.0 (hash-count (hash-ref h 1))) (* 1000.0 (hash-count (car l)))
       (hash-count (qa-made-in-place-fresh 2)))))
(define (qa-made-in-place-main) (display (qa-made-in-place-run 3)) (newline) 0)

;; qa-one-table-twice: one table under two names, in a table of tables
(define qa-one-table-twice-h (make-hash))
(define (qa-one-table-twice-tab k) (if (hash-has-key? qa-one-table-twice-h k) (hash-ref qa-one-table-twice-h k) (begin (hash-set! qa-one-table-twice-h k (make-hash)) (hash-ref qa-one-table-twice-h k))))
(define (qa-one-table-twice-count! k w) (let ((t (qa-one-table-twice-tab k))) (hash-set! t w (+ 1 (if (hash-has-key? t w) (hash-ref t w) 0)))))
(define (qa-one-table-twice-main)
  (do ((i 0 (+ i 1))) ((= i 20)) (qa-one-table-twice-count! (remainder i 3) (remainder i 4)))
  (do ((k 0 (+ k 1))) ((= k 3)) (display (hash-count (qa-one-table-twice-tab k))) (display " ") (display (hash-ref (qa-one-table-twice-tab k) 1)) (display " "))
  (newline) 0)

(define (main)
  (display "qa-updated-by-name") (newline)
  (qa-updated-by-name-main)
  (display "qa-used-again") (newline)
  (qa-used-again-main)
  (display "qa-two-keys") (newline)
  (qa-two-keys-main)
  (display "qa-handed-back") (newline)
  (qa-handed-back-main)
  (display "qa-only-read") (newline)
  (qa-only-read-main)
  (display "qa-replaced-meanwhile") (newline)
  (qa-replaced-meanwhile-main)
  (display "qa-in-a-list") (newline)
  (qa-in-a-list-main)
  (display "qa-on-the-spot") (newline)
  (qa-on-the-spot-main)
  (display "qa-top-level") (newline)
  (qa-top-level-main)
  (display "qa-list-element") (newline)
  (qa-list-element-main)
  (display "qa-by-a-function") (newline)
  (qa-by-a-function-main)
  (display "qa-list-by-a-function") (newline)
  (qa-list-by-a-function-main)
  (display "qa-filled") (newline)
  (qa-filled-main)
  (display "qa-cadr") (newline)
  (qa-cadr-main)
  (display "qa-over-a-list") (newline)
  (qa-over-a-list-main)
  (display "qa-over-a-list-read") (newline)
  (qa-over-a-list-read-main)
  (display "qa-longer-list") (newline)
  (qa-longer-list-main)
  (display "qa-for-each") (newline)
  (qa-for-each-main)
  (display "qa-list-parameter") (newline)
  (qa-list-parameter-main)
  (display "qa-name-handed-on") (newline)
  (qa-name-handed-on-main)
  (display "qa-defined-name") (newline)
  (qa-defined-name-main)
  (display "qa-in-a-loop") (newline)
  (qa-in-a-loop-main)
  (display "qa-two-names") (newline)
  (qa-two-names-main)
  (display "qa-one-of-two") (newline)
  (qa-one-of-two-main)
  (display "qa-there-or-new") (newline)
  (qa-there-or-new-main)
  (display "qa-other-value") (newline)
  (qa-other-value-main)
  (display "qa-matrices") (newline)
  (qa-matrices-main)
  (display "qa-array-of-tables") (newline)
  (qa-array-of-tables-main)
  (display "qa-loop-variable") (newline)
  (qa-loop-variable-main)
  (display "qa-captured") (newline)
  (qa-captured-main)
  (display "qa-other-key") (newline)
  (qa-other-key-main)
  (display "qa-same-key") (newline)
  (qa-same-key-main)
  (display "qa-table-handed-on") (newline)
  (qa-table-handed-on-main)
  (display "qa-replaced-by-a-function") (newline)
  (qa-replaced-by-a-function-main)
  (display "qa-replaced-top-level") (newline)
  (qa-replaced-top-level-main)
  (display "qa-run-time-lengths") (newline)
  (qa-run-time-lengths-main)
  (display "qa-keys") (newline)
  (qa-keys-main)
  (display "qa-exchanged") (newline)
  (qa-exchanged-main)
  (display "qa-put-by-a-function") (newline)
  (qa-put-by-a-function-main)
  (display "qa-found-or-made") (newline)
  (qa-found-or-made-main)
  (display "qa-found-or-made-there") (newline)
  (qa-found-or-made-there-main)
  (display "qa-missing-put") (newline)
  (qa-missing-put-main)
  (display "qa-global-vector") (newline)
  (qa-global-vector-main)
  (display "qa-row-of-an-array") (newline)
  (qa-row-of-an-array-main)
  (display "qa-two-tables") (newline)
  (qa-two-tables-main)
  (display "qa-into-an-array") (newline)
  (qa-into-an-array-main)
  (display "qa-filled-first") (newline)
  (qa-filled-first-main)
  (display "qa-buffer") (newline)
  (qa-buffer-main)
  (display "qa-memoised") (newline)
  (qa-memoised-main)
  (display "qa-two-lengths") (newline)
  (qa-two-lengths-main)
  (display "qa-a-run-time-length") (newline)
  (qa-a-run-time-length-main)
  (display "qa-names-of-two-lengths") (newline)
  (qa-names-of-two-lengths-main)
  (display "qa-table-of-tables") (newline)
  (qa-table-of-tables-main)
  (display "qa-vector-of-tables") (newline)
  (qa-vector-of-tables-main)
  (display "qa-numbers-beside") (newline)
  (qa-numbers-beside-main)
  (display "qa-one-by-one") (newline)
  (qa-one-by-one-main)
  (display "qa-name-and-table") (newline)
  (qa-name-and-table-main)
  (display "qa-two-names-handed-on") (newline)
  (qa-two-names-handed-on-main)
  (display "qa-writes-by-a-call") (newline)
  (qa-writes-by-a-call-main)
  (display "qa-another-vector") (newline)
  (qa-another-vector-main)
  (display "qa-global-replaced") (newline)
  (qa-global-replaced-main)
  (display "qa-row-by-name") (newline)
  (qa-row-by-name-main)
  (display "qa-row-in-array") (newline)
  (qa-row-in-array-main)
  (display "qa-new-in-a-loop") (newline)
  (qa-new-in-a-loop-main)
  (display "qa-consed") (newline)
  (qa-consed-main)
  (display "qa-names-swapped") (newline)
  (qa-names-swapped-main)
  (display "qa-put-away") (newline)
  (qa-put-away-main)
  (display "qa-one-expression") (newline)
  (qa-one-expression-main)
  (display "qa-consed-up") (newline)
  (qa-consed-up-main)
  (display "qa-walked-by-its-name") (newline)
  (qa-walked-by-its-name-main)
  (display "qa-consed-number") (newline)
  (qa-consed-number-main)
  (display "qa-one-consed") (newline)
  (qa-one-consed-main)
  (display "qa-consed-to-a-list") (newline)
  (qa-consed-to-a-list-main)
  (display "qa-one-of-two-lists") (newline)
  (qa-one-of-two-lists-main)
  (display "qa-loop-value-put-away") (newline)
  (qa-loop-value-put-away-main)
  (display "qa-numbers-walked") (newline)
  (qa-numbers-walked-main)
  (display "qa-walked-by-itself") (newline)
  (qa-walked-by-itself-main)
  (display "qa-walked-by-do") (newline)
  (qa-walked-by-do-main)
  (display "qa-written-on-the-way") (newline)
  (qa-written-on-the-way-main)
  (display "qa-made-in-place") (newline)
  (qa-made-in-place-main)
  (display "qa-one-table-twice") (newline)
  (qa-one-table-twice-main)
  0)
