;; Small programs, one form each: vectors that a promise, a closure or a function gives, and rows that are in more than one place of the arrays.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qb-promise-named: what a promise gives, named and written
(define (qb-promise-named-run) (let ((p (delay (make-vector 2 1.0)))) (let ((v (force p))) (vector-set! v 0 7.0)) (vector-ref (force p) 0)))
(define (qb-promise-named-main) (display (qb-promise-named-run)) (newline) 0)

;; qb-promise-on-the-spot: ... written directly
(define (qb-promise-on-the-spot-run) (let ((p (delay (make-vector 2 1.0)))) (vector-set! (force p) 0 7.0) (vector-ref (force p) 0)))
(define (qb-promise-on-the-spot-main) (display (qb-promise-on-the-spot-run)) (newline) 0)

;; qb-table-of-promises: a table of promises
(define (qb-table-of-promises-run) (let ((tab (make-vector 3 (delay (make-vector 1 0.0))))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! tab i (delay (make-vector 2 (* 1.0 i))))) (let ((v (force (vector-ref tab 1)))) (vector-set! v 0 7.0)) (vector-ref (force (vector-ref tab 1)) 0)))
(define (qb-table-of-promises-main) (display (qb-table-of-promises-run)) (newline) 0)

;; qb-promise-of-a-name: a promise that gives a vector that is there
(define (qb-promise-of-a-name-run) (let* ((a (make-vector 2 1.5)) (p (delay a))) (let ((v (force p))) (vector-set! v 0 7.0)) (vector-ref a 0)))
(define (qb-promise-of-a-name-main) (display (qb-promise-of-a-name-run)) (newline) 0)

;; qb-object: an object with a vector inside
(define (qb-object-make-acc n) (let ((v (make-vector n 0.0))) (lambda (i x) (vector-set! v i (+ x (vector-ref v i))) (vector-ref v i))))
(define (qb-object-run) (let ((a (qb-object-make-acc 3))) (a 0 2.0) (a 1 5.0) (a 0 3.0)))
(define (qb-object-main) (display (qb-object-run)) (newline) 0)

;; qb-object-gives-it: one that gives its vector
(define (qb-object-gives-it-make-get n) (let ((v (make-vector n 1.0))) (lambda () v)))
(define (qb-object-gives-it-run) (let ((get (qb-object-gives-it-make-get 3))) (let ((a (get))) (vector-set! a 0 7.0)) (vector-ref (get) 0)))
(define (qb-object-gives-it-main) (display (qb-object-gives-it-run)) (newline) 0)

;; qb-new-each-time: a closure that gives a new vector
(define (qb-new-each-time-run) (let* ((k 2.0) (mk (lambda (n) (make-vector n k)))) (let ((a (mk 2)) (b (mk 2))) (vector-set! a 0 7.0) (+ (vector-ref a 0) (vector-ref b 0)))))
(define (qb-new-each-time-main) (display (qb-new-each-time-run)) (newline) 0)

;; qb-local-function: a local function that gives a vector from outside
(define (qb-local-function-run) (let ((v (make-vector 2 1.0)) (w (make-vector 2 2.0))) (define (pick c) (if (> c 0) v w)) (vector-set! (pick 1) 0 7.0) (let ((a (pick -1))) (vector-set! a 1 5.0)) (+ (vector-ref v 0) (* 10 (vector-ref w 1)))))
(define (qb-local-function-main) (display (qb-local-function-run)) (newline) 0)

;; qb-for-each-row: vector-for-each over rows, by a function
(define (qb-for-each-row-up! r) (vector-set! r 0 (+ 10.0 (vector-ref r 0))))
(define (qb-for-each-row-run) (let ((m (vector (make-vector 2 1.0) (make-vector 2 2.0)))) (vector-for-each qb-for-each-row-up! m) (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 0))))
(define (qb-for-each-row-main) (display (qb-for-each-row-run)) (newline) 0)

;; qb-mapped-rows: vector-map that hands the rows on
(define (qb-mapped-rows-run) (let* ((m (vector (make-vector 2 1.0) (make-vector 2 2.0))) (k (vector-map (lambda (r) r) m))) (vector-set! (vector-ref k 0) 0 7.0) (vector-ref (vector-ref m 0) 0)))
(define (qb-mapped-rows-main) (display (qb-mapped-rows-run)) (newline) 0)

;; qb-closure-gives: a closure that gives its vector
(define (qb-closure-gives-run)
  (let* ((v (make-vector 2 1.0)) (get (lambda () v)))
    (vector-set! (get) 0 7.0)
    (vector-ref v 0)))
(define (qb-closure-gives-main) (display (qb-closure-gives-run)) (newline) 0)

;; qb-closure-gives-named: the same under a name
(define (qb-closure-gives-named-run)
  (let* ((v (make-vector 2 1.0)) (get (lambda () v)))
    (let ((a (get))) (vector-set! a 0 7.0) (vector-ref v 0))))
(define (qb-closure-gives-named-main) (display (qb-closure-gives-named-run)) (newline) 0)

;; qb-closure-lives-on: a closure that lives on with a table's vector
(define (qb-closure-lives-on-mk h) (let ((row (hash-ref h 1))) (lambda (i) (vector-ref row i))))
(define (qb-closure-lives-on-run) (let ((h (make-hash))) (hash-set! h 1 (vector 1.0 2.0 3.0)) (let ((get (qb-closure-lives-on-mk h))) (+ (get 0) (* 10 (get 2))))))
(define (qb-closure-lives-on-main) (display (qb-closure-lives-on-run)) (newline) 0)

;; qb-closure-writes: ... that writes it
(define (qb-closure-writes-mk h) (let ((row (hash-ref h 1))) (lambda (i x) (vector-set! row i x) (vector-ref row 0))))
(define (qb-closure-writes-run) (let ((h (make-hash))) (hash-set! h 1 (vector 1.0 2.0 3.0)) (let ((put (qb-closure-writes-mk h))) (put 0 5.0) (put 1 6.0) (+ (vector-ref (hash-ref h 1) 0) (* 10 (vector-ref (hash-ref h 1) 1))))))
(define (qb-closure-writes-main) (display (qb-closure-writes-run)) (newline) 0)

;; qb-closure-global: ... the table's own, global
(define qb-closure-global-h (make-hash))
(define (qb-closure-global-mk k) (let ((row (hash-ref qb-closure-global-h k))) (lambda (i) (vector-ref row i))))
(define (qb-closure-global-run) (hash-set! qb-closure-global-h 1 (vector 1.0 2.0 3.0)) (let ((get (qb-closure-global-mk 1))) (vector-set! (hash-ref qb-closure-global-h 1) 0 7.0) (+ (get 0) (* 10 (get 2)))))
(define (qb-closure-global-main) (display (qb-closure-global-run)) (newline) 0)

;; qb-closure-and-table: a vector a closure reads that lives on, put into a table too
(define qb-closure-and-table-h (make-hash))
(define (qb-closure-and-table-mk n) (let ((v (make-vector n 1.0))) (hash-set! qb-closure-and-table-h 1 v) (lambda (i) (vector-ref v i))))
(define (qb-closure-and-table-run) (let ((get (qb-closure-and-table-mk 3))) (vector-set! (hash-ref qb-closure-and-table-h 1) 1 7.0) (+ (get 0) (* 10 (get 1)))))
(define (qb-closure-and-table-main) (display (qb-closure-and-table-run)) (newline) 0)

;; qb-closures-in-a-table: a table of closures over a vector each
(define qb-closures-in-a-table-h (make-hash))
(define (qb-closures-in-a-table-mk k) (let ((v (make-vector 2 (* 1.0 k)))) (lambda (x) (vector-set! v 0 (+ x (vector-ref v 0))) (vector-ref v 0))))
(define (qb-closures-in-a-table-run) (do ((i 0 (+ i 1))) ((= i 3)) (hash-set! qb-closures-in-a-table-h i (qb-closures-in-a-table-mk i))) ((hash-ref qb-closures-in-a-table-h 1) 5.0) ((hash-ref qb-closures-in-a-table-h 1) 2.0))
(define (qb-closures-in-a-table-main) (display (qb-closures-in-a-table-run)) (newline) 0)

;; qb-assigned-closure-stays: assigned, captured by a closure that stays, and held
(define (qb-assigned-closure-stays-run) (let ((h (make-hash)) (v (make-vector 2 1.0))) (hash-set! h 1 v)
  (let ((g (lambda (x) (vector-set! v 0 x)))) (g 5.0) (set! v (make-vector 2 3.0)) (g 7.0) (hash-set! h 2 v) (vector-set! v 1 8.0)
    (+ (vector-ref (hash-ref h 1) 0) (* 10 (vector-ref (hash-ref h 2) 0)) (* 100 (vector-ref (hash-ref h 2) 1))))))
(define (qb-assigned-closure-stays-main) (display (qb-assigned-closure-stays-run)) (newline) 0)

;; qb-assigned-closure-lives-on: assigned, captured by a closure that lives on, and held
(define (qb-assigned-closure-lives-on-mk h) (let ((v (make-vector 2 1.0))) (hash-set! h 1 v)
  (lambda (x) (vector-set! v 0 (+ x (vector-ref v 0))) (when (> x 4.0) (set! v (make-vector 2 0.0)) (hash-set! h 2 v)) (vector-ref v 0))))
(define (qb-assigned-closure-lives-on-run) (let* ((h (make-hash)) (g (qb-assigned-closure-lives-on-mk h))) (g 1.0) (g 5.0) (g 2.0) (+ (vector-ref (hash-ref h 1) 0) (* 10 (vector-ref (hash-ref h 2) 0)))))
(define (qb-assigned-closure-lives-on-main) (display (qb-assigned-closure-lives-on-run)) (newline) 0)

;; qb-gives-a-row: a closure that gives a row, written on the spot
(define (qb-gives-a-row-run) (let ((m (vector (vector 1.0 2.0) (vector 3.0 4.0)))) (let ((get (lambda (i) (vector-ref m i)))) (vector-set! (get 1) 0 5.0) (vector-ref (vector-ref m 1) 0))))
(define (qb-gives-a-row-main) (display (qb-gives-a-row-run)) (newline) 0)

;; qb-gives-a-row-named: ... under a name
(define (qb-gives-a-row-named-run) (let ((m (vector (vector 1.0 2.0) (vector 3.0 4.0)))) (let ((get (lambda (i) (vector-ref m i)))) (let ((r (get 1))) (vector-set! r 0 5.0) (vector-ref (vector-ref m 1) 0)))))
(define (qb-gives-a-row-named-main) (display (qb-gives-a-row-named-run)) (newline) 0)

;; qb-row-named-array-written: ... the array written while a name has the row
(define (qb-row-named-array-written-run) (let ((m (vector (vector 1.0 2.0) (vector 3.0 4.0)))) (let ((get (lambda (i) (vector-ref m i)))) (let ((r (get 1))) (vector-set! (vector-ref m 1) 0 5.0) (vector-ref r 0)))))
(define (qb-row-named-array-written-main) (display (qb-row-named-array-written-run)) (newline) 0)

;; qb-given-function: a function given back gives a row
(define (qb-given-function-mk m) (lambda (i) (vector-ref m i)))
(define (qb-given-function-run) (let* ((m (vector (vector 1.0 2.0) (vector 3.0 4.0))) (get (qb-given-function-mk m))) (vector-set! (get 1) 0 5.0) (vector-ref (vector-ref m 1) 0)))
(define (qb-given-function-main) (display (qb-given-function-run)) (newline) 0)

;; qb-by-case: a vector by case
(define (qb-by-case-run) (let ((h (make-hash))) (hash-set! h 0 (vector 1.0 2.0)) (hash-set! h 1 (vector 3.0 4.0)) (let ((r (case 1 ((0) (hash-ref h 0)) (else (hash-ref h 1))))) (vector-set! r 0 5.0)) (vector-ref (hash-ref h 1) 0)))
(define (qb-by-case-main) (display (qb-by-case-run)) (newline) 0)

;; qb-by-a-loop: ... by a loop
(define (qb-by-a-loop-run) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i 4)) (hash-set! h i (make-vector 2 (* 1.0 i))))
  (let ((r (let loop ((i 0)) (if (> (vector-ref (hash-ref h i) 0) 1.5) (hash-ref h i) (loop (+ i 1)))))) (vector-set! r 0 50.0)) (vector-ref (hash-ref h 2) 0)))
(define (qb-by-a-loop-main) (display (qb-by-a-loop-run)) (newline) 0)

;; qb-by-do: ... by the end of a do
(define (qb-by-do-run) (let ((h (make-hash))) (do ((i 0 (+ i 1))) ((= i 4)) (hash-set! h i (make-vector 2 (* 1.0 i))))
  (let ((r (do ((i 0 (+ i 1))) ((= i 3) (hash-ref h i))))) (vector-set! r 0 50.0)) (vector-ref (hash-ref h 3) 0)))
(define (qb-by-do-main) (display (qb-by-do-run)) (newline) 0)

;; qb-mapped-keys: vector-map over keys gives the table's vectors
(define (qb-mapped-keys-run) (let ((h (make-hash)) (ks (vector 1 0))) (hash-set! h 0 (vector 1.0 2.0)) (hash-set! h 1 (vector 3.0 4.0)) (let ((m (vector-map (lambda (k) (hash-ref h k)) ks))) (vector-set! (vector-ref m 0) 0 5.0) (vector-ref (hash-ref h 1) 0))))
(define (qb-mapped-keys-main) (display (qb-mapped-keys-run)) (newline) 0)

;; qb-gathered: gathered in an array at the end
(define (qb-gathered-run) (let ((h (make-hash))) (hash-set! h 0 (vector 1.0 2.0)) (hash-set! h 1 (vector 3.0 4.0)) (let ((r (hash-ref h 0))) (vector-set! r 1 7.0)) (let ((m (vector (hash-ref h 0) (hash-ref h 1)))) (+ (vector-ref (vector-ref m 0) 1) (vector-ref (vector-ref m 1) 1)))))
(define (qb-gathered-main) (display (qb-gathered-run)) (newline) 0)

;; qb-searched: a function gives a vector of the table by a loop
(define qb-searched-h (make-hash))
(define (qb-searched-find x) (let loop ((i 0)) (if (= (vector-ref (hash-ref qb-searched-h i) 0) x) (hash-ref qb-searched-h i) (loop (+ i 1)))))
(define (qb-searched-run) (do ((i 0 (+ i 1))) ((= i 4)) (hash-set! qb-searched-h i (make-vector 2 (* 1.0 i)))) (vector-set! (qb-searched-find 2.0) 1 6.0) (let ((r (qb-searched-find 3.0))) (vector-set! r 1 7.0)) (+ (vector-ref (hash-ref qb-searched-h 2) 1) (* 10 (vector-ref (hash-ref qb-searched-h 3) 1))))
(define (qb-searched-main) (display (qb-searched-run)) (newline) 0)

;; qb-list-of-rows: a list of the rows
(define (qb-list-of-rows-run) (let* ((m (vector (vector 1.0 2.0) (vector 3.0 4.0))) (l (list (vector-ref m 1) (vector-ref m 0)))) (vector-set! (car l) 0 5.0) (vector-ref (vector-ref m 1) 0)))
(define (qb-list-of-rows-main) (display (qb-list-of-rows-run)) (newline) 0)

;; qb-by-name-and-mapped: a function used by its name and by vector-map
(define qb-by-name-and-mapped-h (make-hash))
(define (qb-by-name-and-mapped-get k) (hash-ref qb-by-name-and-mapped-h k))
(define (qb-by-name-and-mapped-run) (hash-set! qb-by-name-and-mapped-h 0 (vector 1.0 2.0)) (hash-set! qb-by-name-and-mapped-h 1 (vector 3.0 4.0)) (vector-set! (qb-by-name-and-mapped-get 1) 0 5.0) (let ((m (vector-map qb-by-name-and-mapped-get (vector 1 0)))) (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 1))))
(define (qb-by-name-and-mapped-main) (display (qb-by-name-and-mapped-run)) (newline) 0)

;; qb-name-of-its-own: a closure's value is a vector from outside, by a name of its own
(define (qb-name-of-its-own-run a b)
  (let ((f (lambda () (let ((v b)) (vector-set! a 0 (vector-ref b 1)) v)))
        (h (lambda (k) (let ((u (if (= k 0) a b))) u))))
    (vector-set! (f) 1 7.0)
    (vector-set! (h 0) 1 8.0)
    (let ((w (h 1))) (vector-set! w 0 6.0))
    (+ (vector-ref a 0) (* 10.0 (vector-ref a 1)) (* 100.0 (vector-ref b 0)) (* 1000.0 (vector-ref b 1)))))
(define (qb-name-of-its-own-main) (let ((a (vector 1.0 2.0)) (b (vector 3.0 4.0))) (display (qb-name-of-its-own-run a b)) (display " ") (display (vector-ref b 1)) (newline) 0))

;; qb-loop-with-value: a loop with a value, given a vector made on the spot that it writes
(define (qb-loop-with-value-put! v k x) (vector-set! v k x) x)
(define (qb-loop-with-value-f n) (let next ((k 0) (v (make-vector n 1.5))) (if (< k 3) (next (+ k 1) (make-vector n (* 0.5 k))) (+ (qb-loop-with-value-put! v 1 4.0) (vector-ref v 0)))))
(define (qb-loop-with-value-main) (display (qb-loop-with-value-f 4)) (newline) 0)

;; qb-view-put-away: a view put into a table, consed on a list, given by a promise
(define (qb-view-put-away-keep h v) (hash-set! h 1 v) (vector-ref (hash-ref h 1) 0))
(define (qb-view-put-away-first v) (let ((l (cons v (list (vector 5.0 6.0 7.0))))) (vector-ref (car l) 1)))
(define (qb-view-put-away-later v) (let ((p (delay v))) (vector-ref (force p) 2)))
(define (qb-view-put-away-main) (let ((a (vector 1.0 2.0 3.0)) (h (make-hash))) (display (+ (qb-view-put-away-keep h a) (* 10.0 (qb-view-put-away-first a)) (* 100.0 (qb-view-put-away-later a)))) (newline) 0))

;; qb-call-gives-it: the vector written is what a call gives, which does something first
(define qb-call-gives-it-h (make-hash))
(define (qb-call-gives-it-fresh! k) (let ((v (make-vector 2 1.0))) (hash-set! qb-call-gives-it-h k v) v))
(define (qb-call-gives-it-put! v k x) (vector-set! v k x) x)
(define (qb-call-gives-it-run a)
  (let ((f (lambda () (vector-set! a 0 (* 2.0 (vector-ref a 0))) a)))
    (vector-set! (qb-call-gives-it-fresh! 0) 1 (qb-call-gives-it-put! (hash-ref qb-call-gives-it-h 0) 0 5.0))
    (vector-set! (f) 1 (qb-call-gives-it-put! a 0 3.0))
    (vector-set! (qb-call-gives-it-fresh! 1) 0 (+ 0.5 (vector-ref (hash-ref qb-call-gives-it-h 1) 0)))
    (+ (vector-ref (f) (if (> (qb-call-gives-it-put! a 1 9.0) 0.0) 1 0)) (* 10.0 (vector-ref a 0)))))
(define (qb-call-gives-it-main)
  (let ((a (vector 1.0 2.0)))
    (hash-set! qb-call-gives-it-h 0 (vector 7.0 7.0)) (hash-set! qb-call-gives-it-h 1 (vector 8.0 8.0))
    (display (qb-call-gives-it-run a))
    (do ((k 0 (+ k 1))) ((= k 2)) (display " ") (display (vector-ref (hash-ref qb-call-gives-it-h k) 0)) (display " ") (display (vector-ref (hash-ref qb-call-gives-it-h k) 1)))
    (display " ") (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (newline) 0))

;; qb-several-lengths: vectors of several lengths: in promises, in a table of closures, in a list
(define (qb-several-lengths-run n)
  (let ((ps (make-vector 4 (delay (make-vector 1 0.0)))) (fs (make-hash)))
    (do ((i 0 (+ i 1))) ((= i 3))
      (vector-set! ps i (delay (make-vector (+ i 1) (* 1.0 i))))
      (hash-set! fs i (let ((v (make-vector 2 (* 2.0 i)))) (lambda (k x) (vector-set! v k (+ x (vector-ref v k))) v))))
    (hash-set! fs 3 (let ((v (make-vector 5 0.25))) (lambda (k x) (vector-set! v k (+ x (vector-ref v k))) v)))
    (let ((v (force (vector-ref ps 2)))) (vector-set! v 1 7.0))
    (let ((w ((hash-ref fs 3) 4 1.0))) (vector-set! w 0 9.0))
    (+ (vector-ref (force (vector-ref ps 2)) 1) (vector-length (force (vector-ref ps 2))) (vector-length (force (vector-ref ps 3)))
       (vector-ref ((hash-ref fs 3) 0 0.5) 0) (vector-ref ((hash-ref fs 3) 4 0.0) 4) (vector-ref ((hash-ref fs 1) 1 0.5) 1))))
(define (qb-several-lengths-main) (display (qb-several-lengths-run 3)) (newline) 0)

;; qb-into-an-array: a vector put into an array by a function, and written there
(define (qb-into-an-array-f1 a m n)
  (vector-set! m 2 a)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m 2) i (+ i 3.0)))
  1.0)
(define (qb-into-an-array-main)
  (let* ((n 4) (a (make-vector n 1.0)) (m (make-vector 4 (make-vector n 0.0))))
    (do ((k 0 (+ k 1))) ((= k 4)) (vector-set! m k (make-vector n (* 1.0 k))))
    (display (qb-into-an-array-f1 a m n)) (display " ") (display (vector-ref a 1)) (newline) 0))

;; qb-beside-others: ... with a closure and a table in the same function, which have nothing to do with it
(define qb-beside-others-h (make-hash))
(define (qb-beside-others-f1 a m n)
  (let ((f8 (lambda () (hash-ref qb-beside-others-h 0))))
    (vector-set! m 2 a)
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m 2) i (+ i 3.0))))
  1.0)
(define (qb-beside-others-main)
  (let* ((n 4) (a (make-vector n 1.0)) (m (make-vector 4 (make-vector n 0.0))))
    (hash-set! qb-beside-others-h 0 (make-vector 3 1.0))
    (do ((k 0 (+ k 1))) ((= k 4)) (vector-set! m k (make-vector n (* 1.0 k))))
    (display (qb-beside-others-f1 a m n)) (display " ") (display (vector-ref a 1)) (newline) 0))

;; qb-row-of-another: a row of one array put into another, and written there
(define (qb-row-of-another-main)
  (let* ((n 3) (q (make-vector 2 (make-vector n 1.0))) (m (make-vector 2 (make-vector n 0.0))))
    (do ((k 0 (+ k 1))) ((= k 2)) (vector-set! m k (make-vector n (* 1.0 k))) (vector-set! q k (make-vector n (* 2.0 k))))
    (vector-set! m 1 (vector-ref q 0))
    (vector-set! (vector-ref m 1) 2 7.0)
    (display (vector-ref (vector-ref q 0) 2)) (display " ")
    (vector-set! (vector-ref q 0) 1 8.0)
    (display (vector-ref (vector-ref m 1) 1)) (newline) 0))

;; qb-by-a-function: ... by a function
(define (qb-by-a-function-move! m i q j) (vector-set! m i (vector-ref q j)))
(define (qb-by-a-function-main)
  (let* ((n 3) (q (make-vector 2 (make-vector n 1.0))) (m (make-vector 2 (make-vector n 0.0))))
    (do ((k 0 (+ k 1))) ((= k 2)) (vector-set! m k (make-vector n (* 1.0 k))) (vector-set! q k (make-vector n (* 2.0 k))))
    (qb-by-a-function-move! m 1 q 0)
    (vector-set! (vector-ref m 1) 2 7.0)
    (display (vector-ref (vector-ref q 0) 2)) (display " ")
    (vector-set! (vector-ref q 0) 1 8.0)
    (display (vector-ref (vector-ref m 1) 1)) (newline) 0))

;; qb-one-of-two: the row put into the array is one of two names, both for a vector written later
(define (qb-one-of-two-run a m) (let ((v a)) (vector-set! m 1 (if (> (vector-ref v 0) 4.0) v a))) (vector-set! a 1 1.5) (vector-ref (vector-ref m 1) 1))
(define (qb-one-of-two-main) (let ((m (make-vector 3 (make-vector 2 0.0))) (a (vector 5.0 6.0))) (vector-set! m 0 (vector 1.0 2.0)) (display (qb-one-of-two-run a m)) (newline) 0))

;; qb-one-of-two-vectors: ... or is one of two vectors
(define (qb-one-of-two-vectors-run a b m) (vector-set! m 1 (if (> (vector-ref a 0) 4.0) a b)) (vector-set! a 1 1.5) (vector-set! b 1 2.5) (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 1) 1)))
(define (qb-one-of-two-vectors-main) (let ((m (make-vector 3 (make-vector 2 0.0))) (a (vector 5.0 6.0)) (b (vector 3.0 4.0))) (vector-set! m 0 (vector 1.0 2.0)) (display (qb-one-of-two-vectors-run a b m)) (display (qb-one-of-two-vectors-run b a m)) (newline) 0))

;; qb-in-one-function: ... all in one function
(define (qb-in-one-function-main) (let ((m (make-vector 3 (make-vector 2 0.0))) (a (vector 5.0 6.0)) (b (vector 3.0 4.0)))
  (vector-set! m 1 (if (> (vector-ref a 0) 4.0) a b)) (vector-set! a 1 1.5) (vector-set! b 1 2.5) (display (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 1) 1))) (newline) 0))

;; qb-top-level: the array and a row of it at the top level
(define qb-top-level-m (make-vector 3 (make-vector 2 0.0)))
(define (qb-top-level-row k) (vector-ref qb-top-level-m k))
(define (qb-top-level-run a) (vector-set! qb-top-level-m 1 (if (> (vector-ref a 0) 4.0) a (qb-top-level-row 0))) (vector-set! a 1 1.5) (vector-ref (qb-top-level-row 1) 1))
(define (qb-top-level-main) (let ((a (vector 5.0 6.0))) (display (qb-top-level-run a)) (newline) 0))

;; qb-by-cond: a choice among three, by cond; the array made of choices
(define (qb-by-cond-run a b k)
  (let ((m (vector (if (= k 0) a b) (cond ((= k 0) b) ((= k 1) a) (else (make-vector 2 0.5))) (vector 1.0 2.0))))
    (vector-set! a 0 10.0) (vector-set! (vector-ref m 1) 1 20.0)
    (+ (vector-ref (vector-ref m 0) 0) (* 100.0 (vector-ref b 1)) (* 10000.0 (vector-ref a 1)))))
(define (qb-by-cond-main) (display (qb-by-cond-run (vector 5.0 6.0) (vector 3.0 4.0) 0)) (display " ") (display (qb-by-cond-run (vector 5.0 6.0) (vector 3.0 4.0) 1)) (display " ") (display (qb-by-cond-run (vector 5.0 6.0) (vector 3.0 4.0) 2)) (newline) 0)

;; qb-read-afterwards: only read afterwards: the copies stay
(define (qb-read-afterwards-run a b k)
  (let ((m (make-vector 3 (make-vector 2 0.0))))
    (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (if (= (remainder i 2) k) a b)))
    (+ (vector-ref (vector-ref m 0) 0) (* 100.0 (vector-ref (vector-ref m 1) 1)) (* 10000.0 (vector-ref (vector-ref m 2) 1)))))
(define (qb-read-afterwards-main) (display (qb-read-afterwards-run (vector 5.0 6.0) (vector 3.0 4.0) 0)) (display " ") (display (qb-read-afterwards-run (vector 5.0 6.0) (vector 3.0 4.0) 1)) (newline) 0)

;; qb-second-place
;; a row of a parameter put in a second place, by a function; written afterwards
(define (qb-second-place-dup! m) (vector-set! m 0 (vector-ref m 1)) (vector-ref (vector-ref m 0) 0))
(define (qb-second-place-main)
  (let ((m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (display (qb-second-place-dup! m)) (newline)
    (vector-set! (vector-ref m 1) 0 9.0)
    (display (vector-ref (vector-ref m 0) 0)) (newline))
  0)

;; qb-parameter-twice
;; one parameter in two places of a vector
(define (qb-parameter-twice-twice r) (let ((m (vector r r))) (vector-set! (vector-ref m 0) 0 7.0) (vector-ref (vector-ref m 1) 0)))
(define (qb-parameter-twice-main)
  (let ((a (vector 1.0 2.0)))
    (display (qb-parameter-twice-twice a)) (newline)
    (display (vector-ref a 0)) (newline))
  0)

;; qb-written-before
;; one parameter in two places, the parameter written before, never after
(define (qb-written-before-twice r) (vector-set! r 1 5.0) (let ((m (vector r r))) (+ (vector-ref (vector-ref m 0) 1) (vector-ref (vector-ref m 1) 0))))
(define (qb-written-before-main)
  (let ((a (vector 1.0 2.0)))
    (display (qb-written-before-twice a)) (newline)
    (display (vector-ref a 1)) (newline))
  0)

;; qb-rows-exchanged
;; two rows change places in a function
(define (qb-rows-exchanged-swap! m i j) (let ((t (vector-ref m i))) (vector-set! m i (vector-ref m j)) (vector-set! m j t)))
(define (qb-rows-exchanged-main)
  (let ((m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (qb-rows-exchanged-swap! m 0 1)
    (vector-set! (vector-ref m 0) 0 9.0)
    (display (vector-ref (vector-ref m 0) 0)) (display " ") (display (vector-ref (vector-ref m 1) 0)) (newline))
  0)

;; qb-moved
;; a row moved within a top-level array, and written through the other place
(define qb-moved-g (vector (vector 1 2) (vector 3 4) (vector 5 6)))
(define (qb-moved-shift!) (vector-set! qb-moved-g 0 (vector-ref qb-moved-g 1)) (vector-set! qb-moved-g 1 (vector-ref qb-moved-g 2)))
(define (qb-moved-main)
  (qb-moved-shift!)
  (vector-set! (vector-ref qb-moved-g 2) 0 50)
  (display (vector-ref (vector-ref qb-moved-g 1) 0)) (display " ") (display (vector-ref (vector-ref qb-moved-g 0) 0)) (newline)
  0)

;; qb-every-place
;; many places, one row in all of them
(define (qb-every-place-main)
  (let ((m (make-vector 2000000 (make-vector 2 0.0))))
    (do ((i 0 (+ i 1))) ((= i 2000000)) (vector-set! (vector-ref m i) 0 (+ 1.0 (vector-ref (vector-ref m 0) 0))))
    (display (vector-ref (vector-ref m 1999999) 0)) (newline))
  0)

;; qb-every-place-top
;; the same for a variable of the top level
(define qb-every-place-top-m (make-vector 2000000 (make-vector 2 0.0)))
(define (qb-every-place-top-main)
  (do ((i 0 (+ i 1))) ((= i 2000000)) (vector-set! (vector-ref qb-every-place-top-m i) 0 (+ 1.0 (vector-ref (vector-ref qb-every-place-top-m 0) 0))))
  (display (vector-ref (vector-ref qb-every-place-top-m 1999999) 0)) (newline)
  0)

;; qb-list-top
;; a vector of the top level in a list of the top level, twice
(define qb-list-top-v (vector 1.0 2.0))
(define qb-list-top-l (list qb-list-top-v qb-list-top-v))
(define (qb-list-top-main)
  (vector-set! qb-list-top-v 0 5.0)
  (display (vector-ref (car qb-list-top-l) 0)) (display " ")
  (vector-set! (cadr qb-list-top-l) 1 7.0) (display (vector-ref qb-list-top-v 1)) (display " ") (display (vector-ref (car qb-list-top-l) 1)) (newline)
  0)

;; qb-array-top
;; an array of the top level made of named vectors
(define qb-array-top-v (vector 1.0 2.0))
(define qb-array-top-w (vector 3.0 4.0))
(define qb-array-top-m (vector qb-array-top-v qb-array-top-w qb-array-top-v))
(define (qb-array-top-main)
  (vector-set! qb-array-top-v 0 5.0)
  (display (vector-ref (vector-ref qb-array-top-m 0) 0)) (display " ")
  (vector-set! (vector-ref qb-array-top-m 2) 1 7.0) (display (vector-ref qb-array-top-v 1)) (display " ") (display (vector-ref (vector-ref qb-array-top-m 0) 1)) (newline)
  0)

;; qb-made-top
;; made by a function, the variable is of the top level
(define (qb-made-top-rows n) (make-vector n (make-vector 2 0.0)))
(define qb-made-top-m (qb-made-top-rows 3))
(define (qb-made-top-put! i x) (vector-set! (vector-ref qb-made-top-m i) 0 x))
(define (qb-made-top-main)
  (qb-made-top-put! 1 4.0)
  (display (vector-ref (vector-ref qb-made-top-m 0) 0)) (display " ") (display (vector-ref (vector-ref qb-made-top-m 2) 0)) (newline)
  0)

;; qb-promise-top
;; a table of the top level, filled by main, and a promise
(define qb-promise-top-v (vector 1.0 2.0))
(define qb-promise-top-h (make-hash))
(define qb-promise-top-p (delay qb-promise-top-v))
(define (qb-promise-top-main)
  (hash-set! qb-promise-top-h 0 qb-promise-top-v)
  (vector-set! qb-promise-top-v 0 5.0)
  (display (vector-ref (hash-ref qb-promise-top-h 0) 0)) (display " ")
  (vector-set! (force qb-promise-top-p) 1 7.0) (display (vector-ref qb-promise-top-v 1)) (display " ") (display (vector-ref (hash-ref qb-promise-top-h 0) 1)) (newline)
  0)

;; qb-rows-top
;; a second array of the top level with the rows of the first
(define qb-rows-top-a (vector (vector 1.0 2.0) (vector 3.0 4.0)))
(define qb-rows-top-b (vector (vector-ref qb-rows-top-a 1) (vector-ref qb-rows-top-a 0)))
(define (qb-rows-top-main)
  (vector-set! (vector-ref qb-rows-top-a 0) 0 5.0)
  (display (vector-ref (vector-ref qb-rows-top-b 1) 0)) (display " ")
  (vector-set! (vector-ref qb-rows-top-b 0) 1 7.0) (display (vector-ref (vector-ref qb-rows-top-a 1) 1)) (newline)
  0)

;; qb-named-top
;; a named vector of the top level in every place of an array of the top level
(define qb-named-top-v (make-vector 4 0.5))
(define qb-named-top-m (make-vector 3 qb-named-top-v))
(define (qb-named-top-main)
  (vector-set! qb-named-top-v 1 3.0)
  (display (vector-ref (vector-ref qb-named-top-m 2) 1)) (newline)
  0)

;; qb-named-top-function
;; ... written in a function
(define qb-named-top-function-v (make-vector 4 0.5))
(define qb-named-top-function-m (make-vector 3 qb-named-top-function-v))
(define (qb-named-top-function-f x) (vector-set! qb-named-top-function-v 1 x) (+ x 1.0))
(define (qb-named-top-function-show n) (do ((k 0 (+ k 1))) ((= k n)) (display (vector-ref (vector-ref qb-named-top-function-m k) 1)) (display " ")))
(define (qb-named-top-function-main)
  (qb-named-top-function-show 3) (display (qb-named-top-function-f 3.0)) (display " ") (qb-named-top-function-show 3) (newline)
  0)

;; qb-named-array-local
;; ... the array is of a function
(define qb-named-array-local-v (make-vector 4 0.5))
(define (qb-named-array-local-f m x) (vector-set! qb-named-array-local-v 1 x) (vector-ref (vector-ref m 2) 1))
(define (qb-named-array-local-main)
  (let ((m (make-vector 3 qb-named-array-local-v)))
    (display (qb-named-array-local-f m 3.0)) (display " ") (display (vector-ref (vector-ref m 0) 1)) (newline))
  0)

;; qb-named-local
;; ... and the names are of the function
(define (qb-named-local-f m v x) (vector-set! v 1 x) (vector-ref (vector-ref m 2) 1))
(define (qb-named-local-main)
  (let* ((v (make-vector 4 0.5)) (m (make-vector 3 v)))
    (display (qb-named-local-f m v 3.0)) (display " ") (display (vector-ref (vector-ref m 0) 1)) (newline))
  0)

;; qb-in-two-functions
;; one expression in two places, by a macro: a function on the device and one of the host
(define-macro (both qb-in-two-functions-f g x n) `(begin (,qb-in-two-functions-f ,x ,n) (,g ,x ,n)))
(define (qb-in-two-functions-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qb-in-two-functions-digest v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ (* 0.5 s) (vector-ref v i)))) s))
(define (qb-in-two-functions-f a n)
  (let ((p (delay a)))
    (display (both qb-in-two-functions-twice! qb-in-two-functions-digest (force p) n)) (display " ")
    (display (both qb-in-two-functions-twice! qb-in-two-functions-digest (force p) n)) (display " ")
    (both qb-in-two-functions-digest qb-in-two-functions-twice! (force p) n)
    (vector-ref (force p) 3)))
(define (qb-in-two-functions-main)
  (let* ((n 4) (a (make-vector n 1.0)))
    (vector-set! a 1 3.0)
    (display (qb-in-two-functions-f a n)) (display " ") (display (vector-ref a 1)) (newline))
  0)

;; qb-one-of-its-arguments
;; a function gives one of its arguments, a row or a vector of the top level, by a test; what it gives is written
(define qb-one-of-its-arguments-g1 (vector 1.0 2.0))
(define qb-one-of-its-arguments-g2 (vector 3.0 4.0))
(define (qb-one-of-its-arguments-pick a b k) (if (= k 1) a b))
(define (qb-one-of-its-arguments-top k) (if (> k 0) qb-one-of-its-arguments-g1 qb-one-of-its-arguments-g2))
(define (qb-one-of-its-arguments-row m k) (if (> k 1) (vector-ref m 1) (vector-ref m 0)))
(define (qb-one-of-its-arguments-through a b k) (let ((c (qb-one-of-its-arguments-pick a b k))) (vector-set! c 1 0.5) c))
(define (qb-one-of-its-arguments-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (qb-one-of-its-arguments-show v) (display (vector-ref v 0)) (display " ") (display (vector-ref v 1)) (display " "))
(define (qb-one-of-its-arguments-main)
  (let* ((n 2) (a (make-vector n 10.0)) (b (make-vector n 20.0)) (m (vector (vector 30.0 31.0) (vector 40.0 41.0))))
    (vector-set! (qb-one-of-its-arguments-pick a b 1) 0 9.0) (qb-one-of-its-arguments-show a) (qb-one-of-its-arguments-show b) (newline)
    (let ((d (qb-one-of-its-arguments-pick a b 2))) (vector-set! d 0 8.0) (qb-one-of-its-arguments-show b) (vector-set! b 1 7.0) (qb-one-of-its-arguments-show d)) (newline)
    (vector-set! (qb-one-of-its-arguments-top 0) 1 5.0) (vector-set! (qb-one-of-its-arguments-top 1) 0 6.0) (qb-one-of-its-arguments-show qb-one-of-its-arguments-g1) (qb-one-of-its-arguments-show qb-one-of-its-arguments-g2) (newline)
    (vector-set! (qb-one-of-its-arguments-row m 2) 0 6.5) (qb-one-of-its-arguments-show (vector-ref m 1)) (qb-one-of-its-arguments-show (qb-one-of-its-arguments-row m 0)) (newline)
    (display (qb-one-of-its-arguments-bump! (qb-one-of-its-arguments-pick a b 2))) (display " ") (display (qb-one-of-its-arguments-bump! (qb-one-of-its-arguments-through a b 1))) (display " ") (qb-one-of-its-arguments-show a) (qb-one-of-its-arguments-show b) (newline)
    (let ((e (qb-one-of-its-arguments-through (qb-one-of-its-arguments-row m 0) (qb-one-of-its-arguments-top 1) 2)) (f (qb-one-of-its-arguments-through (qb-one-of-its-arguments-row m 0) (qb-one-of-its-arguments-top 1) 1))) (vector-set! e 0 0.25) (vector-set! f 0 0.75) (qb-one-of-its-arguments-show qb-one-of-its-arguments-g1) (qb-one-of-its-arguments-show (vector-ref m 0)) (newline))
    0))

;; qb-one-of-two-local
;; the same by local functions and lambdas, and by a function that another one is handed
(define (qb-one-of-two-local-twice-at! f k) (vector-set! (f k) 0 (* 2.0 (vector-ref (f k) 0))) (vector-ref (f k) 0))
(define (qb-one-of-two-local-run n)
  (let ((a (make-vector n 1.5)) (b (make-vector n 2.5)))
    (define (which k) (if (= k 0) a b))
    (let ((other (lambda (k) (if (= k 0) b a))))
      (vector-set! (which 0) 1 4.0)
      (let ((x (other 0))) (vector-set! x 1 5.0) (vector-set! (other 1) 0 6.0))
      (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref b 0)) (display " ") (display (vector-ref b 1)) (newline)
      (display (qb-one-of-two-local-twice-at! other 0)) (display " ") (display (qb-one-of-two-local-twice-at! other 1)) (display " ") (display (vector-ref (which 0) 0)) (display " ") (display (vector-ref b 0)) (newline))))
(define (qb-one-of-two-local-main) (qb-one-of-two-local-run 3) 0)

;; qb-one-of-two-read
;; what is given back is only read, or nobody else has it: as before
(define (qb-one-of-two-read-pick a b k) (if (= k 1) a b))
(define (qb-one-of-two-read-made n k) (let ((v (make-vector n (* 1.0 k)))) (if (= k 1) v (make-vector n 9.0))))
(define (qb-one-of-two-read-sum v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qb-one-of-two-read-main)
  (let* ((n 4) (a (make-vector n 1.0)) (b (make-vector n 2.0)))
    (vector-set! a 1 5.0)
    (display (qb-one-of-two-read-sum (qb-one-of-two-read-pick a b 1) n)) (display " ") (display (vector-ref (qb-one-of-two-read-pick a b 2) 3)) (display " ")
    (let ((v (qb-one-of-two-read-made n 1)) (w (qb-one-of-two-read-made n 2))) (vector-set! v 0 3.0) (vector-set! w 0 4.0) (display (qb-one-of-two-read-sum v n)) (display " ") (display (qb-one-of-two-read-sum w n)))
    (newline) 0))

;; qb-argument-by-a-loop
;; a function's value is one of its arguments, by a loop with a body of several forms; the caller writes it
(define (qb-argument-by-a-loop-last-of a b n) (let loop ((k 0) (x a) (y b)) (if (= k n) x (begin (vector-set! x 0 (* 1.0 k)) (loop (+ k 1) y x)))))
(define (qb-argument-by-a-loop-one-of a b n) (let loop ((k 0) (x a) (y b)) (cond ((= k n) x) ((= k 5) (vector-set! y 1 2.5) y) (else (let ((z 0.5)) (vector-set! x 0 (+ z k)) (loop (+ k 1) y x))))))
(define (qb-argument-by-a-loop-show a b) (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref b 0)) (display " ") (display (vector-ref b 1)) (newline))
(define (qb-argument-by-a-loop-main)
  (let* ((n 3) (v (make-vector n 4.0)) (w (make-vector n 5.0)))
    (let ((r (qb-argument-by-a-loop-last-of v w 3))) (vector-set! r 1 7.0) (qb-argument-by-a-loop-show v w) (vector-set! w 0 8.0) (qb-argument-by-a-loop-show r r))
    (let ((r (qb-argument-by-a-loop-one-of v w 7))) (vector-set! r 1 9.0) (qb-argument-by-a-loop-show v w) (vector-set! v 0 1.0) (vector-set! w 0 2.0) (qb-argument-by-a-loop-show r r))
    (vector-set! (qb-argument-by-a-loop-last-of v w 2) 1 0.25)
    (qb-argument-by-a-loop-show v w)
    0))

;; qb-argument-named
(define (qb-argument-named-pick a b k) (if (= k 1) a b))
(define (qb-argument-named-main)
  (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 2.0)))
    (let ((d (qb-argument-named-pick v w 1))) (vector-set! d 0 9.0) (display (vector-ref v 0)))
    (newline) 0))

;; qb-given-and-put-away
(define qb-given-and-put-away-look (lambda (i) 0.0))
(define (qb-given-and-put-away-mk n) (let ((a (make-vector n 1.5))) (set! qb-given-and-put-away-look (lambda (i) (vector-ref a i))) a))
(define (qb-given-and-put-away-run n) (let ((rows (make-vector n (make-vector n 0.0)))) (vector-set! rows 0 (qb-given-and-put-away-mk 2)) (vector-set! (vector-ref rows 0) 1 9.0) (qb-given-and-put-away-look 1)))
(define (qb-given-and-put-away-main) (display (qb-given-and-put-away-run 2)) (newline) 0)

;; qb-written-by-the-call-around
;; what a call does itself comes after its arguments: it writes a vector that an argument has put into a table, given to a variable, or made a row
(define (qb-written-by-the-call-around-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) 0)
(define (qb-written-by-the-call-around-one)
  (let ((h (make-hash)) (v (make-vector 2 1.0)))
    (qb-written-by-the-call-around-bump! (begin (hash-set! h 0 v) v))
    (display (vector-ref (hash-ref h 0) 0)) (display " ")))
(define (qb-written-by-the-call-around-two)
  (let ((v (make-vector 2 1.0)) (w (make-vector 2 5.0)))
    (qb-written-by-the-call-around-bump! (begin (set! w v) v))
    (display (vector-ref w 0)) (display " ")))
(define (qb-written-by-the-call-around-three)
  (let ((v (make-vector 2 1.0)) (m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (qb-written-by-the-call-around-bump! (begin (vector-set! m 0 v) v))
    (display (vector-ref (vector-ref m 0) 0)) (display " ")))
(define (qb-written-by-the-call-around-four)
  (let ((v (make-vector 2 1.0)) (m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (vector-set! (begin (vector-set! m 0 v) v) 0 9.0)
    (display (vector-ref (vector-ref m 0) 0)) (newline)))
(define (qb-written-by-the-call-around-main) (qb-written-by-the-call-around-one) (qb-written-by-the-call-around-two) (qb-written-by-the-call-around-three) (qb-written-by-the-call-around-four) 0)

;; qb-read-by-the-call-around
;; ... or reads what an argument has written, or replaced
(define qb-read-by-the-call-around-g (vector 1.0 2.0))
(define (qb-read-by-the-call-around-new!) (set! qb-read-by-the-call-around-g (vector 7.0 8.0)) 0)
(define (qb-read-by-the-call-around-one)
  (let ((v (make-vector 2 1.0)))
    (let ((l (list v (vector 4.0 5.0))))
      (define (total k) (+ k (vector-ref (car l) 0)))
      (display (total (begin (vector-set! v 0 9.0) 0.5))) (display " "))))
(define (qb-read-by-the-call-around-two)
  (let ((d qb-read-by-the-call-around-g))
    (define (of k) (vector-ref d k))
    (display (of (qb-read-by-the-call-around-new!))) (display " ") (display (vector-ref qb-read-by-the-call-around-g 0)) (display " ")))
(define (qb-read-by-the-call-around-three)
  (let ((v (make-vector 2 1.0)) (m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
    (define (sum k) (+ k (vector-ref (vector-ref m 0) 0)))
    (vector-set! m 0 v)
    (display (sum (begin (vector-set! v 0 9.0) 0.5))) (newline)))
(define (qb-read-by-the-call-around-main) (qb-read-by-the-call-around-one) (qb-read-by-the-call-around-two) (qb-read-by-the-call-around-three) 0)

;; qb-named-lambda
;; a helper written as a lambda with a name: it puts its argument into a table, a list, an array; gives one of its arguments; writes what it is given
(define (qb-named-lambda-main)
  (let ((h (make-hash)) (a (make-vector 2 1.0)) (b (make-vector 2 2.0)) (m (vector (vector 0.0 0.0) (vector 0.5 0.5))))
    (let ((put! (lambda (k v) (hash-set! h k v) 0)) (row! (lambda (i v) (vector-set! m i v) 0)) (pick (lambda (x y k) (if (= k 0) x y))))
      (put! 0 a) (put! 1 b)
      (vector-set! a 0 5.0) (vector-set! (hash-ref h 1) 1 6.0)
      (display (vector-ref (hash-ref h 0) 0)) (display " ") (display (vector-ref b 1)) (display " ")
      (row! 0 a) (vector-set! (vector-ref m 0) 1 7.0) (display (vector-ref a 1)) (display " ")
      (vector-set! (pick a b 1) 0 8.0) (display (vector-ref b 0)) (display " ")
      (let ((c (pick a b 0))) (vector-set! c 0 9.0)) (display (vector-ref a 0)) (newline))
    0))

;; qb-named-lambda-top
;; ... of the top level, or that gives its parameter another vector
(define qb-named-lambda-top-h (make-hash))
(define qb-named-lambda-top-put! (lambda (k v) (hash-set! qb-named-lambda-top-h k v) 0))
(define (qb-named-lambda-top-g a n)
  (let ((f (lambda (v) (vector-set! v 0 9.0) (set! v (make-vector n 2.0)) (vector-set! v 1 4.0) (+ (vector-ref v 0) (vector-ref v 1)))))
    (display (f a)) (display " ") (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (display " ")))
(define (qb-named-lambda-top-main)
  (let ((a (make-vector 3 1.0)))
    (qb-named-lambda-top-g a 3) (qb-named-lambda-top-put! 4 a) (vector-set! a 2 0.25) (display (vector-ref (hash-ref qb-named-lambda-top-h 4) 2)) (newline) 0))

;; qb-closure-keeps-the-old
;; a closure that a function made has the vector it was given, when its place gets another one: a variable, a row, an entry of a table
(define qb-closure-keeps-the-old-g (make-vector 5 1.0))
(define qb-closure-keeps-the-old-m (vector (vector 1.0 2.0) (vector 3.0 4.0)))
(define qb-closure-keeps-the-old-hook (lambda (i) 0.0))
(define (qb-closure-keeps-the-old-new!) (set! qb-closure-keeps-the-old-g (make-vector 5 2.0)))
(define (qb-closure-keeps-the-old-getter v) (lambda (i) (vector-ref v i)))
(define (qb-closure-keeps-the-old-hook! v k) (set! qb-closure-keeps-the-old-hook (lambda (i) (+ k (vector-ref v i)))) 0)
(define (qb-closure-keeps-the-old-counter v) (lambda (i) (vector-set! v i (+ 1.0 (vector-ref v i))) (vector-ref v i)))
(define (qb-closure-keeps-the-old-local n)
  (let ((a (make-vector n 6.0)))
    (let ((get (qb-closure-keeps-the-old-getter a)) (count (qb-closure-keeps-the-old-counter a)))
      (vector-set! a 1 7.0)
      (display (get 1)) (display " ")
      (set! a (make-vector n 8.0))
      (display (count 1)) (display " ") (display (get 1)) (display " ") (display (vector-ref a 1)) (newline))))
(define (qb-closure-keeps-the-old-main)
  (let ((get (qb-closure-keeps-the-old-getter qb-closure-keeps-the-old-g)) (row (qb-closure-keeps-the-old-getter (vector-ref qb-closure-keeps-the-old-m 0))) (same (qb-closure-keeps-the-old-getter (vector-ref qb-closure-keeps-the-old-m 1))) (h (make-hash)))
    (hash-set! h 0 (vector 5.0 6.0))
    (let ((of-table (qb-closure-keeps-the-old-getter (hash-ref h 0))))
      (qb-closure-keeps-the-old-hook! qb-closure-keeps-the-old-g 0.5)
      (qb-closure-keeps-the-old-new!)
      (vector-set! qb-closure-keeps-the-old-m 0 (vector 7.0 8.0))
      (vector-set! (vector-ref qb-closure-keeps-the-old-m 1) 0 9.0)
      (hash-set! h 0 (vector 0.0 0.0))
      (display (get 0)) (display " ") (display (vector-ref qb-closure-keeps-the-old-g 0)) (display " ") (display (row 1)) (display " ") (display (same 0)) (display " ")
      (display (of-table 1)) (display " ") (display (qb-closure-keeps-the-old-hook 2)) (newline))
    (qb-closure-keeps-the-old-local 3)
    0))

;; qb-closure-keeps-the-old-top
(define qb-closure-keeps-the-old-top-g (make-vector 5 1.0))
(define (qb-closure-keeps-the-old-top-new!) (set! qb-closure-keeps-the-old-top-g (make-vector 5 2.0)))
(define (qb-closure-keeps-the-old-top-getter v) (lambda (i) (vector-ref v i)))
(define (qb-closure-keeps-the-old-top-main) (let ((get (qb-closure-keeps-the-old-top-getter qb-closure-keeps-the-old-top-g))) (qb-closure-keeps-the-old-top-new!) (display (get 0)) (display " ") (display (vector-ref qb-closure-keeps-the-old-top-g 0)) (newline) 0))

;; qb-read-when-gone: a stream, its rest a function of nothing
(define (qb-read-when-gone-from v i) (cons (vector-ref v i) (lambda () (qb-read-when-gone-from v (+ i 1)))))
(define (qb-read-when-gone-mk n) (let ((a (make-vector n 2.0))) (vector-set! a 1 3.0) (qb-read-when-gone-from a 0)))
(define qb-read-when-gone-g (vector 1.5 2.5 3.5))
(define (qb-read-when-gone-main) (let ((s (qb-read-when-gone-mk 4)) (t (qb-read-when-gone-from qb-read-when-gone-g 0))) (display (car s)) (display " ") (display (car ((cdr s)))) (display " ") (display (car ((cdr t)))) (newline) 0))

;; qb-read-when-gone-too: a choice between a vector that is there and one made on the spot
(define (qb-read-when-gone-too-size) 3)
(define qb-read-when-gone-too-g (make-vector (qb-read-when-gone-too-size) 1.0))
(define (qb-read-when-gone-too-mk c n) (let ((d (if c qb-read-when-gone-too-g (make-vector n 4.0)))) (lambda (i) (vector-ref d i))))
(define (qb-read-when-gone-too-main) (let ((f (qb-read-when-gone-too-mk #t 3)) (h (qb-read-when-gone-too-mk #f 3))) (vector-set! qb-read-when-gone-too-g 1 7.0) (display (f 1)) (display " ") (display (h 1)) (newline) 0))

;; qb-closures-of-the-top
;; a closure that lives on reads a vector of the top level, or one of the caller's, by turns
(define qb-closures-of-the-top-g (vector 1.0 2.0 3.0))
(define (qb-closures-of-the-top-reader v i) (lambda (k) (vector-ref v (+ i k))))
(define (qb-closures-of-the-top-one-of c n) (let ((d (if c qb-closures-of-the-top-g (make-vector n 4.0)))) (lambda (i) (vector-ref d i))))
(define (qb-closures-of-the-top-deep k v) (if (= k 0) (lambda (i) (vector-set! v i (+ 1.0 (vector-ref v i))) (vector-ref v i)) (qb-closures-of-the-top-deep (- k 1) v)))
(define (qb-closures-of-the-top-main)
  (let* ((n 3) (a (make-vector n 0.5)) (f (qb-closures-of-the-top-one-of #t n)) (h (qb-closures-of-the-top-one-of #f n)) (r (qb-closures-of-the-top-reader qb-closures-of-the-top-g 1)) (s (qb-closures-of-the-top-reader a 0)) (p (qb-closures-of-the-top-deep 2 qb-closures-of-the-top-g)) (q (qb-closures-of-the-top-deep 1 a)))
    (vector-set! qb-closures-of-the-top-g 1 7.0) (vector-set! a 2 8.0)
    (display (f 1)) (display " ") (display (h 1)) (display " ") (display (r 0)) (display " ") (display (s 2)) (newline)
    (display (p 1)) (display " ") (display (q 2)) (display " ") (display (vector-ref qb-closures-of-the-top-g 1)) (display " ") (display (vector-ref a 2)) (display " ") (display (f 1)) (newline)
    0))

;; qb-loop-value-named: the value of a loop that is a vector of before it, as a name and as an argument
(define (qb-loop-value-named-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (qb-loop-value-named-f w) (let ((d (do ((i 0 (+ i 1))) ((= i 3) w) (vector-set! w i (* 1.0 i))))) (vector-set! d 1 9.0) (vector-ref w 1)))
(define (qb-loop-value-named-g w) (qb-loop-value-named-bump! (do ((i 0 (+ i 1))) ((= i 3) w) (vector-set! w i (* 2.0 i)))))
(define (qb-loop-value-named-h a b n) (let ((d (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) x) (vector-set! x 0 (* 1.0 k))))) (vector-set! d 2 7.0) (+ (vector-ref a 2) (* 10.0 (vector-ref b 2)))))
(define (qb-loop-value-named-main) (let* ((n 3) (v (make-vector n 4.0)) (p (vector 1.0 2.0 3.0)) (q (vector 4.0 5.0 6.0)))
  (display (qb-loop-value-named-f v)) (display " ") (display (qb-loop-value-named-g v)) (display " ") (display (vector-ref v 0)) (display " ") (display (qb-loop-value-named-f p)) (display " ") (display (qb-loop-value-named-g p)) (display " ") (display (vector-ref p 0)) (display " ") (display (qb-loop-value-named-h p q 3)) (newline) 0))

;; qb-loop-value-no-tail
;; a loop whose value is its variable, or made of the next round's value, which is no tail
(define (qb-loop-value-no-tail-next x n) (let ((y (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) y) (vector-set! y i (* 0.5 (vector-ref x i))))))
(define (qb-loop-value-no-tail-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qb-loop-value-no-tail-rounds x0 n m) (let ((v (let loop ((k 0) (x x0)) (if (= k m) x (qb-loop-value-no-tail-next (loop (+ k 1) x) n))))) (vector-set! v 0 5.0) (qb-loop-value-no-tail-total v n)))
(define (qb-loop-value-no-tail-sum-of x0 n) (let ((v (let loop ((k 0) (x x0)) (if (= k 2) x (begin (vector-set! x k (+ 1.0 (vector-ref (loop (+ k 1) x) 0))) x))))) (vector-set! v 3 5.0) (qb-loop-value-no-tail-total v n)))
(define (qb-loop-value-no-tail-main)
  (let* ((n 4) (w (make-vector n 8.0)))
    (vector-set! w 1 16.0)
    (display (qb-loop-value-no-tail-rounds w n 3)) (display " ") (display (vector-ref w 0)) (display " ")
    (display (qb-loop-value-no-tail-rounds w n 0)) (display " ") (display (vector-ref w 0)) (display " ")
    (display (qb-loop-value-no-tail-sum-of w n)) (display " ") (display (vector-ref w 3)) (newline) 0))

(define (main)
  (display "qb-promise-named") (newline)
  (qb-promise-named-main)
  (display "qb-promise-on-the-spot") (newline)
  (qb-promise-on-the-spot-main)
  (display "qb-table-of-promises") (newline)
  (qb-table-of-promises-main)
  (display "qb-promise-of-a-name") (newline)
  (qb-promise-of-a-name-main)
  (display "qb-object") (newline)
  (qb-object-main)
  (display "qb-object-gives-it") (newline)
  (qb-object-gives-it-main)
  (display "qb-new-each-time") (newline)
  (qb-new-each-time-main)
  (display "qb-local-function") (newline)
  (qb-local-function-main)
  (display "qb-for-each-row") (newline)
  (qb-for-each-row-main)
  (display "qb-mapped-rows") (newline)
  (qb-mapped-rows-main)
  (display "qb-closure-gives") (newline)
  (qb-closure-gives-main)
  (display "qb-closure-gives-named") (newline)
  (qb-closure-gives-named-main)
  (display "qb-closure-lives-on") (newline)
  (qb-closure-lives-on-main)
  (display "qb-closure-writes") (newline)
  (qb-closure-writes-main)
  (display "qb-closure-global") (newline)
  (qb-closure-global-main)
  (display "qb-closure-and-table") (newline)
  (qb-closure-and-table-main)
  (display "qb-closures-in-a-table") (newline)
  (qb-closures-in-a-table-main)
  (display "qb-assigned-closure-stays") (newline)
  (qb-assigned-closure-stays-main)
  (display "qb-assigned-closure-lives-on") (newline)
  (qb-assigned-closure-lives-on-main)
  (display "qb-gives-a-row") (newline)
  (qb-gives-a-row-main)
  (display "qb-gives-a-row-named") (newline)
  (qb-gives-a-row-named-main)
  (display "qb-row-named-array-written") (newline)
  (qb-row-named-array-written-main)
  (display "qb-given-function") (newline)
  (qb-given-function-main)
  (display "qb-by-case") (newline)
  (qb-by-case-main)
  (display "qb-by-a-loop") (newline)
  (qb-by-a-loop-main)
  (display "qb-by-do") (newline)
  (qb-by-do-main)
  (display "qb-mapped-keys") (newline)
  (qb-mapped-keys-main)
  (display "qb-gathered") (newline)
  (qb-gathered-main)
  (display "qb-searched") (newline)
  (qb-searched-main)
  (display "qb-list-of-rows") (newline)
  (qb-list-of-rows-main)
  (display "qb-by-name-and-mapped") (newline)
  (qb-by-name-and-mapped-main)
  (display "qb-name-of-its-own") (newline)
  (qb-name-of-its-own-main)
  (display "qb-loop-with-value") (newline)
  (qb-loop-with-value-main)
  (display "qb-view-put-away") (newline)
  (qb-view-put-away-main)
  (display "qb-call-gives-it") (newline)
  (qb-call-gives-it-main)
  (display "qb-several-lengths") (newline)
  (qb-several-lengths-main)
  (display "qb-into-an-array") (newline)
  (qb-into-an-array-main)
  (display "qb-beside-others") (newline)
  (qb-beside-others-main)
  (display "qb-row-of-another") (newline)
  (qb-row-of-another-main)
  (display "qb-by-a-function") (newline)
  (qb-by-a-function-main)
  (display "qb-one-of-two") (newline)
  (qb-one-of-two-main)
  (display "qb-one-of-two-vectors") (newline)
  (qb-one-of-two-vectors-main)
  (display "qb-in-one-function") (newline)
  (qb-in-one-function-main)
  (display "qb-top-level") (newline)
  (qb-top-level-main)
  (display "qb-by-cond") (newline)
  (qb-by-cond-main)
  (display "qb-read-afterwards") (newline)
  (qb-read-afterwards-main)
  (display "qb-second-place") (newline)
  (qb-second-place-main)
  (display "qb-parameter-twice") (newline)
  (qb-parameter-twice-main)
  (display "qb-written-before") (newline)
  (qb-written-before-main)
  (display "qb-rows-exchanged") (newline)
  (qb-rows-exchanged-main)
  (display "qb-moved") (newline)
  (qb-moved-main)
  (display "qb-every-place") (newline)
  (qb-every-place-main)
  (display "qb-every-place-top") (newline)
  (qb-every-place-top-main)
  (display "qb-list-top") (newline)
  (qb-list-top-main)
  (display "qb-array-top") (newline)
  (qb-array-top-main)
  (display "qb-made-top") (newline)
  (qb-made-top-main)
  (display "qb-promise-top") (newline)
  (qb-promise-top-main)
  (display "qb-rows-top") (newline)
  (qb-rows-top-main)
  (display "qb-named-top") (newline)
  (qb-named-top-main)
  (display "qb-named-top-function") (newline)
  (qb-named-top-function-main)
  (display "qb-named-array-local") (newline)
  (qb-named-array-local-main)
  (display "qb-named-local") (newline)
  (qb-named-local-main)
  (display "qb-in-two-functions") (newline)
  (qb-in-two-functions-main)
  (display "qb-one-of-its-arguments") (newline)
  (qb-one-of-its-arguments-main)
  (display "qb-one-of-two-local") (newline)
  (qb-one-of-two-local-main)
  (display "qb-one-of-two-read") (newline)
  (qb-one-of-two-read-main)
  (display "qb-argument-by-a-loop") (newline)
  (qb-argument-by-a-loop-main)
  (display "qb-argument-named") (newline)
  (qb-argument-named-main)
  (display "qb-given-and-put-away") (newline)
  (qb-given-and-put-away-main)
  (display "qb-written-by-the-call-around") (newline)
  (qb-written-by-the-call-around-main)
  (display "qb-read-by-the-call-around") (newline)
  (qb-read-by-the-call-around-main)
  (display "qb-named-lambda") (newline)
  (qb-named-lambda-main)
  (display "qb-named-lambda-top") (newline)
  (qb-named-lambda-top-main)
  (display "qb-closure-keeps-the-old") (newline)
  (qb-closure-keeps-the-old-main)
  (display "qb-closure-keeps-the-old-top") (newline)
  (qb-closure-keeps-the-old-top-main)
  (display "qb-read-when-gone") (newline)
  (qb-read-when-gone-main)
  (display "qb-read-when-gone-too") (newline)
  (qb-read-when-gone-too-main)
  (display "qb-closures-of-the-top") (newline)
  (qb-closures-of-the-top-main)
  (display "qb-loop-value-named") (newline)
  (qb-loop-value-named-main)
  (display "qb-loop-value-no-tail") (newline)
  (qb-loop-value-no-tail-main)
  0)
