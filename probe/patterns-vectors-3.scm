;; Small programs, one form each: a vector, a row or a list that a function called replaces, while another name still stands for the old one.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pm-parameter
(define pm-parameter-g (make-vector 5 1.0))
(define (pm-parameter-f v) (set! pm-parameter-g (make-vector 5 2.0)) (+ (vector-ref v 0) (* 10.0 (vector-ref pm-parameter-g 1))))
(define (pm-parameter-main) (display (pm-parameter-f pm-parameter-g)) (newline) (display (vector-ref pm-parameter-g 0)) (newline) 0)

;; pm-parameter-n
(define (pm-parameter-n-ramp n x) (let ((v (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* x (+ i 1)))) v))
(define pm-parameter-n-g (pm-parameter-n-ramp 5 1.0))
(define (pm-parameter-n-f v n) (set! pm-parameter-n-g (pm-parameter-n-ramp n 2.0)) (+ (vector-ref v 0) (* 10.0 (vector-ref pm-parameter-n-g 1))))
(define (pm-parameter-n-main) (display (pm-parameter-n-f pm-parameter-n-g 5)) (newline) (display (vector-ref pm-parameter-n-g 0)) (newline) 0)

;; pm-closure-assigns
(define (pm-closure-assigns-ramp n x) (let ((v (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* x (+ i 1)))) v))
(define (pm-closure-assigns-f n) (let ((w (pm-closure-assigns-ramp n 1.0))) (let ((h (lambda (v) (set! w (pm-closure-assigns-ramp n 3.0)) (+ (vector-ref v 0) (* 10.0 (vector-ref w 1)))))) (+ (h w) (vector-ref w 2)))))
(define (pm-closure-assigns-main) (display (pm-closure-assigns-f 5)) (newline) 0)

;; pm-rows-of-parameters
(define (pm-rows-of-parameters-ramp n x) (let ((v (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* x (+ i 1)))) v))
(define (pm-rows-of-parameters-f a m n) (vector-set! m 1 (pm-rows-of-parameters-ramp n 2.0)) (+ (vector-ref a 0) (* 10.0 (vector-ref (vector-ref m 1) 1))))
(define (pm-rows-of-parameters-f2 a m n) (vector-set! m 1 (pm-rows-of-parameters-ramp n (vector-ref a 1))) (vector-ref (vector-ref m 1) 1))
(define (pm-rows-of-parameters-f3 a m n) (+ (pm-rows-of-parameters-f a m n) 1.0))
(define (pm-rows-of-parameters-f4 a m n) (+ (* 3.0 (pm-rows-of-parameters-f a m n)) (vector-ref a 2)))
(define (pm-rows-of-parameters-f5 a m n) (vector-set! a 0 7.0) (vector-set! m 1 (pm-rows-of-parameters-ramp n 5.0)) (vector-set! a 1 8.0) (+ (vector-ref a 0) (vector-ref a 1)))
(define (pm-rows-of-parameters-main) (let* ((n 5) (m (make-vector 3 (make-vector n 0.0))))
 (vector-set! m 1 (pm-rows-of-parameters-ramp n 1.0)) (vector-set! m 2 (pm-rows-of-parameters-ramp n 0.5))
 (display (pm-rows-of-parameters-f (vector-ref m 1) m n)) (display " ") (display (pm-rows-of-parameters-f (vector-ref m 2) m n)) (display " ") (display (pm-rows-of-parameters-f2 (vector-ref m 1) m n)) (display " ")
 (display (pm-rows-of-parameters-f3 (vector-ref m 1) m n)) (display " ") (display (pm-rows-of-parameters-f4 (vector-ref m 1) m n)) (display " ") (display (pm-rows-of-parameters-f5 (vector-ref m 1) m n)) (display " ") (display (pm-rows-of-parameters-f5 (vector-ref m 2) m n))
 (display " ") (display (vector-ref (vector-ref m 1) 0)) (display " ") (display (vector-ref (vector-ref m 2) 0)) (newline) 0))

;; pm-global-row
(define pm-global-row-gm (make-vector 3 (make-vector 5 0.0)))
(define (pm-global-row-new-row!) (vector-set! pm-global-row-gm 1 (make-vector 5 2.0)))
(define (pm-global-row-f) (let ((r (vector-ref pm-global-row-gm 1))) (pm-global-row-new-row!) (vector-ref r 0)))
(define (pm-global-row-f2) (let ((r (vector-ref pm-global-row-gm 1))) (vector-set! r 1 5.0) (pm-global-row-new-row!) (+ (vector-ref r 0) (vector-ref r 1))))
(define (pm-global-row-main) (display (pm-global-row-f)) (newline) (vector-set! pm-global-row-gm 1 (make-vector 5 1.0)) (display (pm-global-row-f2)) (newline) 0)

;; pm-let-global
(define pm-let-global-g (make-vector 5 1.0))
(define (pm-let-global-new!) (set! pm-let-global-g (make-vector 5 2.0)))
(define (pm-let-global-f) (let ((h pm-let-global-g)) (pm-let-global-new!) (+ (vector-ref h 0) (* 10.0 (vector-ref pm-let-global-g 0)))))
(define (pm-let-global-f2) (let ((h pm-let-global-g)) (set! pm-let-global-g (make-vector 5 3.0)) (+ (vector-ref h 0) (* 10.0 (vector-ref pm-let-global-g 0)))))
(define (pm-let-global-f3) (let ((h pm-let-global-g)) (vector-set! h 0 6.0) (pm-let-global-new!) (+ (vector-ref h 0) (* 10.0 (vector-ref pm-let-global-g 0)))))
(define (pm-let-global-main) (display (pm-let-global-f)) (newline) (display (pm-let-global-f2)) (newline) (display (pm-let-global-f3)) (newline) 0)

;; pm-let-closure
(define (pm-let-closure-ramp n x) (let ((v (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* x (+ i 1)))) v))
(define (pm-let-closure-f n) (let ((w (pm-let-closure-ramp n 1.0))) (let ((new! (lambda () (set! w (pm-let-closure-ramp n 3.0))))) (let ((h w)) (new!) (+ (vector-ref h 0) (* 10.0 (vector-ref w 1)))))))
(define (pm-let-closure-f2 n) (let ((m (make-vector 3 (pm-let-closure-ramp n 1.0)))) (let ((new! (lambda () (vector-set! m 1 (pm-let-closure-ramp n 3.0))))) (let ((h (vector-ref m 1))) (new!) (+ (vector-ref h 0) (* 10.0 (vector-ref (vector-ref m 1) 1)))))))
(define (pm-let-closure-main) (display (pm-let-closure-f 5)) (newline) (display (pm-let-closure-f2 5)) (newline) 0)

;; pm-named-let: a named let's variable, the global replaced in every round
(define pm-named-let-g (make-vector 4 1.0))
(define (pm-named-let-new! x) (set! pm-named-let-g (make-vector 4 x)))
(define (pm-named-let-f n) (let loop ((i 0) (v pm-named-let-g) (s 0.0)) (if (< i n) (begin (pm-named-let-new! (* 2.0 i)) (loop (+ i 1) v (+ s (vector-ref v 1)))) (+ s (* 100.0 (vector-ref pm-named-let-g 0))))))
(define (pm-named-let-h n) (let loop ((i 0) (v pm-named-let-g)) (if (< i n) (begin (pm-named-let-new! (* 3.0 i)) (+ (vector-ref v 0) (loop (+ i 1) pm-named-let-g))) 0.0)))
(define (pm-named-let-main) (display (pm-named-let-f 3)) (display " ") (display (pm-named-let-h 3)) (newline) 0)

;; pm-loop-over-rows: a loop's variable that is one row after another, the rows replaced by a function
(define pm-loop-over-rows-gm (make-vector 3 (make-vector 4 0.0)))
(define (pm-loop-over-rows-row! k n x) (vector-set! pm-loop-over-rows-gm k (make-vector 4 x)))
(define (pm-loop-over-rows-f n) (do ((k 0 (+ k 1)) (r (vector-ref pm-loop-over-rows-gm 0) (vector-ref pm-loop-over-rows-gm k)) (s 0.0 (+ (* 10.0 s) (vector-ref r 1)))) ((= k 3) s) (pm-loop-over-rows-row! k n (+ 5.0 k))))
(define (pm-loop-over-rows-main) (let ((n 4)) (pm-loop-over-rows-row! 0 n 1.0) (pm-loop-over-rows-row! 1 n 2.0) (pm-loop-over-rows-row! 2 n 3.0) (display (pm-loop-over-rows-f n)) (display " ") (display (vector-ref (vector-ref pm-loop-over-rows-gm 1) 2)) (newline) 0))

;; pm-two-functions: handed on through two functions, and by a function that calls itself
(define pm-two-functions-g (make-vector 4 1.0))
(define (pm-two-functions-new! x) (set! pm-two-functions-g (make-vector 4 x)))
(define (pm-two-functions-last-of v) (pm-two-functions-new! 7.0) (vector-ref v 3))
(define (pm-two-functions-middle v) (+ 1.0 (pm-two-functions-last-of v)))
(define (pm-two-functions-again v k) (if (> k 0) (begin (pm-two-functions-new! (* 1.0 k)) (pm-two-functions-again v (- k 1))) (vector-ref v 2)))
(define (pm-two-functions-main) (display (pm-two-functions-middle pm-two-functions-g)) (display " ") (display (pm-two-functions-again pm-two-functions-g 3)) (display " ") (display (vector-ref pm-two-functions-g 0)) (display " ") (display (pm-two-functions-middle pm-two-functions-g)) (newline) 0)

;; pm-grows: a buffer that grows
(define pm-grows-buf (make-vector 2 0.0))
(define pm-grows-count 0)
(define (pm-grows-grow!) (let ((old pm-grows-buf) (n (vector-length pm-grows-buf))) (set! pm-grows-buf (make-vector (* 2 n) 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! pm-grows-buf i (vector-ref old i)))))
(define (pm-grows-push! x) (if (= pm-grows-count (vector-length pm-grows-buf)) (pm-grows-grow!)) (vector-set! pm-grows-buf pm-grows-count x) (set! pm-grows-count (+ pm-grows-count 1)))
(define (pm-grows-first-before v) (pm-grows-push! 5.0) (pm-grows-push! 6.0) (pm-grows-push! 7.0) (+ (vector-ref v 0) (* 10.0 (vector-length v))))
(define (pm-grows-main) (pm-grows-push! 1.0) (pm-grows-push! 2.0) (display (pm-grows-first-before pm-grows-buf)) (display " ") (display (vector-length pm-grows-buf)) (display " ") (display (vector-ref pm-grows-buf 4)) (newline) 0)

;; pm-change-places: two buffers that change places
(define pm-change-places-a (make-vector 4 1.0))
(define pm-change-places-b (make-vector 4 2.0))
(define (pm-change-places-swap!) (let ((t pm-change-places-a)) (set! pm-change-places-a pm-change-places-b) (set! pm-change-places-b t)))
(define (pm-change-places-step! u v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ 1.0 (* 2.0 (vector-ref u i))))) (pm-change-places-swap!))
(define (pm-change-places-old-and-new) (let ((cur pm-change-places-a)) (pm-change-places-swap!) (+ (vector-ref cur 0) (* 100.0 (vector-ref pm-change-places-a 0)))))
(define (pm-change-places-main) (pm-change-places-step! pm-change-places-a pm-change-places-b 4) (pm-change-places-step! pm-change-places-a pm-change-places-b 4) (display (vector-ref pm-change-places-a 0)) (display " ") (display (vector-ref pm-change-places-b 0)) (display " ") (display (pm-change-places-old-and-new)) (newline) 0)

;; pm-all-rows: every row replaced at once
(define (pm-all-rows-fill! m n x) (vector-fill! m (make-vector n x)))
(define (pm-all-rows-f m n) (let ((r (vector-ref m 1))) (pm-all-rows-fill! m n 9.0) (+ (vector-ref r 0) (* 10.0 (vector-ref (vector-ref m 1) 0)))))
(define pm-all-rows-gm (make-vector 3 (make-vector 4 0.5)))
(define (pm-all-rows-all!) (vector-fill! pm-all-rows-gm (make-vector 4 8.0)))
(define (pm-all-rows-h) (let ((r (vector-ref pm-all-rows-gm 2))) (pm-all-rows-all!) (+ (vector-ref r 0) (* 10.0 (vector-ref (vector-ref pm-all-rows-gm 0) 0)))))
(define (pm-all-rows-main) (let* ((n 4) (m (make-vector 3 (make-vector n 2.0)))) (display (pm-all-rows-f m n)) (display " ") (display (pm-all-rows-h)) (newline) 0))

;; pm-through-a-parameter: called through a parameter
(define pm-through-a-parameter-g (make-vector 4 1.0))
(define (pm-through-a-parameter-new! x) (set! pm-through-a-parameter-g (make-vector 4 x)))
(define (pm-through-a-parameter-with-first k v) (k v))
(define (pm-through-a-parameter-f) (pm-through-a-parameter-with-first (lambda (x) (pm-through-a-parameter-new! 7.0) (vector-ref x 0)) pm-through-a-parameter-g))
(define (pm-through-a-parameter-main) (display (pm-through-a-parameter-f)) (display " ") (display (vector-ref pm-through-a-parameter-g 0)) (display " ") (display (pm-through-a-parameter-f)) (newline) 0)

;; pm-another-row: another row than the one that is named
(define pm-another-row-gm (make-vector 4 (make-vector 4 0.0)))
(define (pm-another-row-row! k n x) (vector-set! pm-another-row-gm k (make-vector 4 x)))
(define (pm-another-row-f i n) (let ((r (vector-ref pm-another-row-gm i))) (pm-another-row-row! (+ i 1) n 3.0) (vector-set! r 0 5.0) (+ (vector-ref (vector-ref pm-another-row-gm i) 0) (* 10.0 (vector-ref (vector-ref pm-another-row-gm (+ i 1)) 0)))))
(define (pm-another-row-f0 n) (let ((r (vector-ref pm-another-row-gm 0))) (pm-another-row-row! 3 n 3.5) (vector-set! r 0 6.0) (+ (vector-ref (vector-ref pm-another-row-gm 0) 0) (* 10.0 (vector-ref (vector-ref pm-another-row-gm 3) 0)))))
(define (pm-another-row-main) (let ((n 4)) (do ((k 0 (+ k 1))) ((= k 4)) (pm-another-row-row! k n (* 1.0 k))) (display (pm-another-row-f 1 n)) (display " ") (display (pm-another-row-f0 n)) (newline) 0))

;; pm-written-before: written before it is replaced, read after
(define pm-written-before-g (make-vector 4 1.0))
(define (pm-written-before-new! x) (set! pm-written-before-g (make-vector 4 x)))
(define (pm-written-before-f v) (vector-set! v 0 5.0) (pm-written-before-new! 2.0) (+ (vector-ref v 0) (* 10.0 (vector-ref pm-written-before-g 0))))
(define (pm-written-before-main) (display (pm-written-before-f pm-written-before-g)) (display " ") (display (pm-written-before-f pm-written-before-g)) (newline) 0)

;; pm-in-an-argument: a function called in an argument, after the vector was looked up
(define pm-in-an-argument-g (make-vector 4 1.0))
(define (pm-in-an-argument-new! x) (set! pm-in-an-argument-g (make-vector 4 x)) x)
(define (pm-in-an-argument-get v x) (+ (vector-ref v 0) (* 10.0 x)))
(define (pm-in-an-argument-main) (display (pm-in-an-argument-get pm-in-an-argument-g (pm-in-an-argument-new! 3.0))) (display " ") (display (vector-ref pm-in-an-argument-g (inexact->exact (- (pm-in-an-argument-new! 4.0) 3.0)))) (display " ") (display (+ (vector-ref pm-in-an-argument-g 0) (pm-in-an-argument-new! 6.0) (vector-ref pm-in-an-argument-g 0))) (newline) 0)

;; pm-value-replaces: the value put into a row replaces the row
(define (pm-value-replaces-new-row! m k n) (vector-set! m k (make-vector n 2.0)) 7.0)
(define (pm-value-replaces-main) (let* ((n 5) (m (make-vector 3 (make-vector n 0.0)))) (vector-set! m 1 (make-vector n 1.0)) (vector-set! m 2 (make-vector n 0.5))
 (vector-set! (vector-ref m 1) 0 (pm-value-replaces-new-row! m 1 n)) (vector-set! (vector-ref m 2) 0 (pm-value-replaces-new-row! m 1 n)) (display (vector-ref (vector-ref m 1) 0)) (display " ") (display (vector-ref (vector-ref m 2) 0)) (newline) 0))

;; pm-filled-anew
(define pm-filled-anew-g (make-vector 5 1.0))
(define (pm-filled-anew-renew! n) (set! pm-filled-anew-g (make-vector n 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! pm-filled-anew-g i (* 0.5 i))))
(define (pm-filled-anew-f v n) (pm-filled-anew-renew! n) (+ (vector-ref v 0) (* 10.0 (vector-ref pm-filled-anew-g 3))))
(define (pm-filled-anew-h n) (let ((old pm-filled-anew-g)) (pm-filled-anew-renew! n) (vector-set! pm-filled-anew-g 0 9.0) (+ (vector-ref old 1) (* 10.0 (vector-ref pm-filled-anew-g 0)))))
(define (pm-filled-anew-main) (display (pm-filled-anew-f pm-filled-anew-g 5)) (display " ") (display (pm-filled-anew-h 5)) (newline) 0)

;; pm-in-a-closure
(define pm-in-a-closure-g (make-vector 5 1.0))
(define (pm-in-a-closure-new!) (set! pm-in-a-closure-g (make-vector 5 2.0)))
(define (pm-in-a-closure-main) (let ((v pm-in-a-closure-g)) (let ((get (lambda (i) (vector-ref v i)))) (pm-in-a-closure-new!) (display (get 0)) (display " ") (display (vector-ref pm-in-a-closure-g 0)) (newline) 0)))

;; pm-for-each
(define pm-for-each-g (make-vector 5 1.0))
(define (pm-for-each-f n) (let ((s 0.0)) (vector-for-each (lambda (x) (set! pm-for-each-g (make-vector n 2.0)) (set! s (+ s x))) pm-for-each-g) s))
(define (pm-for-each-main) (display (pm-for-each-f 5)) (newline) 0)

;; pm-list-parameter
(define pm-list-parameter-g (list 1 2 3))
(define (pm-list-parameter-f l) (set! pm-list-parameter-g (cdr pm-list-parameter-g)) (+ (car l) (* 10 (car pm-list-parameter-g))))
(define (pm-list-parameter-main) (display (pm-list-parameter-f pm-list-parameter-g)) (newline) 0)

;; pm-list-let
(define pm-list-let-g (list 1 2 3))
(define (pm-list-let-new!) (set! pm-list-let-g (list 7 8)))
(define (pm-list-let-f) (let ((l pm-list-let-g)) (pm-list-let-new!) (+ (car l) (* 10 (car pm-list-let-g)))))
(define (pm-list-let-main) (display (pm-list-let-f)) (newline) 0)

;; pm-by-a-variable: a top-level variable that holds a function
(define pm-by-a-variable-g (make-vector 5 1.0))
(define (pm-by-a-variable-new-g!) (set! pm-by-a-variable-g (make-vector 5 2.0)) 0)
(define pm-by-a-variable-hook pm-by-a-variable-new-g!)
(define (pm-by-a-variable-f v) (pm-by-a-variable-hook) (vector-ref v 0))
(define (pm-by-a-variable-main) (display (pm-by-a-variable-f pm-by-a-variable-g)) (newline) 0)

;; pm-by-one-of-two: ... given two lambdas, the first of which replaces the vector
(define pm-by-one-of-two-g (make-vector 5 1.0))
(define pm-by-one-of-two-hook (lambda (k) (set! pm-by-one-of-two-g (make-vector 5 2.0)) k))
(define (pm-by-one-of-two-calm!) (set! pm-by-one-of-two-hook (lambda (k) (+ k 1))) 0)
(define (pm-by-one-of-two-f v) (pm-by-one-of-two-hook 1) (vector-ref v 0))
(define (pm-by-one-of-two-main) (display (pm-by-one-of-two-f pm-by-one-of-two-g)) (display " ") (pm-by-one-of-two-calm!) (display (pm-by-one-of-two-f pm-by-one-of-two-g)) (newline) 0)

;; pm-read-by-a-promise: a promise that reads the old vector
(define pm-read-by-a-promise-g (make-vector 5 1.0))
(define (pm-read-by-a-promise-new-g! x) (set! pm-read-by-a-promise-g (make-vector 5 x)) 0)
(define (pm-read-by-a-promise-f v) (let ((p (delay (+ (vector-ref v 0) 1.0)))) (pm-read-by-a-promise-new-g! 3.0) (+ (force p) (vector-ref pm-read-by-a-promise-g 0))))
(define (pm-read-by-a-promise-main) (display (pm-read-by-a-promise-f pm-read-by-a-promise-g)) (newline) 0)

;; pm-by-a-choice: chosen by a test in the call
(define pm-by-a-choice-g (make-vector 5 1.0))
(define (pm-by-a-choice-new-g! x) (set! pm-by-a-choice-g (make-vector 5 x)) 0)
(define (pm-by-a-choice-keep! x) 0)
(define (pm-by-a-choice-f v k) ((if (> k 0) pm-by-a-choice-new-g! pm-by-a-choice-keep!) 2.0) (vector-ref v 0))
(define (pm-by-a-choice-main) (display (pm-by-a-choice-f pm-by-a-choice-g 1)) (display " ") (display (pm-by-a-choice-f pm-by-a-choice-g 0)) (newline) 0)

(define (main)
  (display "pm-parameter") (newline)
  (pm-parameter-main)
  (display "pm-parameter-n") (newline)
  (pm-parameter-n-main)
  (display "pm-closure-assigns") (newline)
  (pm-closure-assigns-main)
  (display "pm-rows-of-parameters") (newline)
  (pm-rows-of-parameters-main)
  (display "pm-global-row") (newline)
  (pm-global-row-main)
  (display "pm-let-global") (newline)
  (pm-let-global-main)
  (display "pm-let-closure") (newline)
  (pm-let-closure-main)
  (display "pm-named-let") (newline)
  (pm-named-let-main)
  (display "pm-loop-over-rows") (newline)
  (pm-loop-over-rows-main)
  (display "pm-two-functions") (newline)
  (pm-two-functions-main)
  (display "pm-grows") (newline)
  (pm-grows-main)
  (display "pm-change-places") (newline)
  (pm-change-places-main)
  (display "pm-all-rows") (newline)
  (pm-all-rows-main)
  (display "pm-through-a-parameter") (newline)
  (pm-through-a-parameter-main)
  (display "pm-another-row") (newline)
  (pm-another-row-main)
  (display "pm-written-before") (newline)
  (pm-written-before-main)
  (display "pm-in-an-argument") (newline)
  (pm-in-an-argument-main)
  (display "pm-value-replaces") (newline)
  (pm-value-replaces-main)
  (display "pm-filled-anew") (newline)
  (pm-filled-anew-main)
  (display "pm-in-a-closure") (newline)
  (pm-in-a-closure-main)
  (display "pm-for-each") (newline)
  (pm-for-each-main)
  (display "pm-list-parameter") (newline)
  (pm-list-parameter-main)
  (display "pm-list-let") (newline)
  (pm-list-let-main)
  (display "pm-by-a-variable") (newline)
  (pm-by-a-variable-main)
  (display "pm-by-one-of-two") (newline)
  (pm-by-one-of-two-main)
  (display "pm-read-by-a-promise") (newline)
  (pm-read-by-a-promise-main)
  (display "pm-by-a-choice") (newline)
  (pm-by-a-choice-main)
  0)
