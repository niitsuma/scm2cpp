;; Small programs, one form each: promises: tables of them, and one promise under several names, whose body runs once.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; py-table-in-a-function
(define (py-table-in-a-function-lazy-fib n)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2))))))))
    (force (vector-ref tab n))))
(define (py-table-in-a-function-main)
  (do ((k 0 (+ k 1)) (s 0 (+ s (py-table-in-a-function-lazy-fib 40)))) ((= k 200) (display s) (newline)))
  0)

;; py-table-handed-back
(define (py-table-handed-back-lazy-table n tick)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (begin (vector-set! tick 0 (+ (vector-ref tick 0) 1))
                                       (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2)))))))))
    tab))
(define (py-table-handed-back-main)
  (let* ((tick (make-vector 1 0)) (t (py-table-handed-back-lazy-table 30 tick)))
    (display (force (vector-ref t 30))) (display " ") (display (force (vector-ref t 29))) (display " ") (display (vector-ref tick 0)) (newline)
    0))

;; py-over-a-vector
(define (py-over-a-vector-later n tick)
  (let ((a (make-vector n 2)))
    (delay (begin (vector-set! tick 0 (+ (vector-ref tick 0) 1)) (+ (vector-ref a 0) (vector-ref a (- n 1)))))))
(define (py-over-a-vector-main)
  (let* ((tick (make-vector 1 0)) (p (py-over-a-vector-later 5 tick)) (q p))
    (display (+ (force p) (force q) (force p))) (display " ") (display (vector-ref tick 0)) (newline)
    0))

;; py-functions-over-functions
(define (py-functions-over-functions-table n)
  (let ((fs (make-vector n (lambda (x) x))))
    (do ((i 1 (+ i 1))) ((= i n))
      (vector-set! fs i (lambda (x) (+ i ((vector-ref fs (- i 1)) x)))))
    (vector-ref fs (- n 1))))
(define (py-functions-over-functions-main)
  (let ((f (py-functions-over-functions-table 5))) (display (f 100)) (newline) 0))

;; py-two-names
(define (py-two-names-main)
  (let* ((tick (make-vector 1 0))
         (p (delay (begin (vector-set! tick 0 (+ (vector-ref tick 0) 1)) 7)))
         (q p))
    (display (+ (force p) (force q) (force p))) (display " ") (display (vector-ref tick 0)) (newline)
    0))

;; py-copied-vector
(define py-copied-vector-tick (make-vector 1 0))
(define (py-copied-vector-use p) (+ (force p) (force p)))
(define (py-copied-vector-main)
  (let ((v (make-vector 3 (delay (begin (vector-set! py-copied-vector-tick 0 (+ (vector-ref py-copied-vector-tick 0) 1)) 7)))))
    (let ((w (vector-copy v)))
      (display (+ (force (vector-ref v 0)) (force (vector-ref v 1)) (force (vector-ref w 0)) (py-copied-vector-use (vector-ref v 2)))) (display " ") (display (vector-ref py-copied-vector-tick 0)) (newline)
      0)))

;; py-in-a-closure
(define py-in-a-closure-tick (make-vector 1 0))
(define (py-in-a-closure-later k) (delay (begin (vector-set! py-in-a-closure-tick 0 (+ (vector-ref py-in-a-closure-tick 0) 1)) (* k 2))))
(define (py-in-a-closure-twice p) (lambda () (+ (force p) (force p))))
(define (py-in-a-closure-main)
  (let* ((p (py-in-a-closure-later 4)) (f (py-in-a-closure-twice p)))
    (display (+ (force p) (f) (f))) (display " ") (display (vector-ref py-in-a-closure-tick 0)) (newline)
    0))

;; py-over-promises
(define py-over-promises-tick (make-vector 1 0))
(define (py-over-promises-main)
  (let* ((a (delay (begin (vector-set! py-over-promises-tick 0 (+ (vector-ref py-over-promises-tick 0) 1)) 5)))
         (b (delay (+ (force a) 1)))
         (c (delay (+ (force a) (force b)))))
    (display (+ (force c) (force b) (force a))) (display " ") (display (vector-ref py-over-promises-tick 0)) (newline)
    0))

;; py-table-top-level
(define (py-table-top-level-lazy-table n)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2))))))))
    tab))
(define (py-table-top-level-fib n) (force (vector-ref (py-table-top-level-lazy-table n) n)))
(define py-table-top-level-t (py-table-top-level-lazy-table 25))
(define (py-table-top-level-main)
  (display (py-table-top-level-fib 30)) (display " ") (display (force (vector-ref py-table-top-level-t 25))) (display " ") (display (force (vector-ref py-table-top-level-t 24))) (newline) 0)

;; py-table-through-two
(define (py-table-through-two-lazy-table n)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2))))))))
    tab))
(define (py-table-through-two-table n) (py-table-through-two-lazy-table n))
(define (py-table-through-two-cell n) (let ((t (py-table-through-two-table n))) (vector-ref t n)))
(define (py-table-through-two-main) (let ((p (py-table-through-two-cell 20)) (t (py-table-through-two-table 10))) (display (force p)) (display " ") (display (force (vector-ref t 10))) (newline) 0))

;; py-table-assigned
(define (py-table-assigned-lazy-table n)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2))))))))
    tab))
(define py-table-assigned-t (py-table-assigned-lazy-table 1))
(define (py-table-assigned-init! n) (set! py-table-assigned-t (py-table-assigned-lazy-table n)) 0)
(define (py-table-assigned-main) (py-table-assigned-init! 20) (display (force (vector-ref py-table-assigned-t 20))) (newline) 0)

;; py-table-of-tables
(define (py-table-of-tables-lazy-table n)
  (let ((tab (make-vector (+ n 1) (delay 0))))
    (do ((i 0 (+ i 1))) ((= i (+ n 1)))
      (vector-set! tab i (delay (if (< i 2) i (+ (force (vector-ref tab (- i 1))) (force (vector-ref tab (- i 2))))))))
    tab))
(define (py-table-of-tables-run m)
  (let ((ts (make-vector m (make-vector m (delay 0)))))
    (do ((k 0 (+ k 1))) ((= k m)) (vector-set! ts k (py-table-of-tables-lazy-table (+ k 5))))
    (+ (force (vector-ref (vector-ref ts 0) 5)) (force (vector-ref (vector-ref ts 2) 7)))))
(define (py-table-of-tables-main) (display (py-table-of-tables-run 3)) (newline) 0)

;; py-chain
(define py-chain-tick (make-vector 1 0))
(define (py-chain-chain n)
  (let ((p (make-vector (+ n 1) (delay 1))))
    (do ((i 1 (+ i 1))) ((> i n))
      (let ((q (vector-ref p (- i 1))))
        (vector-set! p i (delay (begin (vector-set! py-chain-tick 0 (+ (vector-ref py-chain-tick 0) 1)) (+ (force q) (force q)))))))
    (vector-ref p n)))
(define (py-chain-main) (display (force (py-chain-chain 20))) (display " ") (display (vector-ref py-chain-tick 0)) (newline) 0)

;; py-top-level
(define py-top-level-count (make-vector 1 0))
(define py-top-level-p (delay (begin (vector-set! py-top-level-count 0 (+ (vector-ref py-top-level-count 0) 1)) (* 6 7))))
(define (py-top-level-ask) (force py-top-level-p))
(define (py-top-level-main) (let ((q py-top-level-p) (f (lambda () (+ 1 (force py-top-level-p))))) (display (+ (py-top-level-ask) (force q) (f) (force py-top-level-p))) (display " ") (display (vector-ref py-top-level-count 0)) (newline) 0))

;; py-of-a-vector
(define (py-of-a-vector-rows n) (let ((v (make-vector n 1.5))) (delay (begin (vector-set! v 0 9.0) v))))
(define (py-of-a-vector-main) (let* ((p (py-of-a-vector-rows 3)) (q p) (a (force p))) (display (+ (vector-ref a 0) (vector-ref (force q) 1))) (newline) 0))

(define (main)
  (display "py-table-in-a-function") (newline)
  (py-table-in-a-function-main)
  (display "py-table-handed-back") (newline)
  (py-table-handed-back-main)
  (display "py-over-a-vector") (newline)
  (py-over-a-vector-main)
  (display "py-functions-over-functions") (newline)
  (py-functions-over-functions-main)
  (display "py-two-names") (newline)
  (py-two-names-main)
  (display "py-copied-vector") (newline)
  (py-copied-vector-main)
  (display "py-in-a-closure") (newline)
  (py-in-a-closure-main)
  (display "py-over-promises") (newline)
  (py-over-promises-main)
  (display "py-table-top-level") (newline)
  (py-table-top-level-main)
  (display "py-table-through-two") (newline)
  (py-table-through-two-main)
  (display "py-table-assigned") (newline)
  (py-table-assigned-main)
  (display "py-table-of-tables") (newline)
  (py-table-of-tables-main)
  (display "py-chain") (newline)
  (py-chain-main)
  (display "py-top-level") (newline)
  (py-top-level-main)
  (display "py-of-a-vector") (newline)
  (py-of-a-vector-main)
  0)
