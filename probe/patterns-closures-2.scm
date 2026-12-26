;; Small programs, one form each: vectors that a function hands back while a closure reads them, and variables of the top level that hold functions.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pl-table-of-functions
(define (pl-table-of-functions-table n)
  (let ((fs (make-vector n (lambda (x) x))))
    (do ((i 1 (+ i 1))) ((= i n))
      (vector-set! fs i (lambda (x) (+ i ((vector-ref fs (- i 1)) x)))))
    fs))
(define (pl-table-of-functions-main)
  (let ((t (pl-table-of-functions-table 5))) (display ((vector-ref t 4) 100)) (display " ") (display ((vector-ref t 2) 100)) (newline) 0))

;; pl-out-of-a-table
(define (pl-out-of-a-table-table n)
  (let ((fs (make-vector n (lambda (x) x))))
    (do ((i 1 (+ i 1))) ((= i n))
      (vector-set! fs i (lambda (x) (+ i ((vector-ref fs (- i 1)) x)))))
    fs))
(define (pl-out-of-a-table-top n) (vector-ref (pl-out-of-a-table-table n) (- n 1)))
(define (pl-out-of-a-table-main)
  (let ((f (pl-out-of-a-table-top 5)) (g (vector-ref (pl-out-of-a-table-table 3) 2))) (display (f 100)) (display " ") (display (g 100)) (newline) 0))

;; pl-table-written
(define (pl-table-written-table n)
  (let ((fs (make-vector n (lambda (x) x))))
    (do ((i 1 (+ i 1))) ((= i n))
      (vector-set! fs i (lambda (x) (+ i ((vector-ref fs (- i 1)) x)))))
    fs))
(define (pl-table-written-main)
  (let ((t (pl-table-written-table 5)))
    (vector-set! t 0 (lambda (x) (* 2 x)))
    (display ((vector-ref t 4) 100)) (newline) 0))

;; pl-table-handed-on
(define (pl-table-handed-on-table n)
  (let ((fs (make-vector n (lambda (x) x))))
    (do ((i 1 (+ i 1))) ((= i n))
      (vector-set! fs i (lambda (x) (+ i ((vector-ref fs (- i 1)) x)))))
    fs))
(define (pl-table-handed-on-last-of n) (let ((t (pl-table-handed-on-table n))) (vector-ref t (- n 1))))
(define (pl-table-handed-on-again n) (let ((t (pl-table-handed-on-table n))) t))
(define (pl-table-handed-on-main)
  (let ((f (pl-table-handed-on-last-of 5)) (t (pl-table-handed-on-again 4))) (display (f 100)) (display " ") (display ((vector-ref t 3) 1)) (newline) 0))

;; pl-written-by-caller
(define pl-written-by-caller-look (lambda (i) 0.0))
(define (pl-written-by-caller-mk n)
  (let ((a (make-vector n 1.5)))
    (set! pl-written-by-caller-look (lambda (i) (vector-ref a i)))
    a))
(define (pl-written-by-caller-main)
  (let ((b (pl-written-by-caller-mk 4)))
    (vector-set! b 2 7.25)
    (display (pl-written-by-caller-look 2)) (display " ") (display (vector-ref b 2)) (newline) 0))

;; pl-written-by-closure
(define pl-written-by-closure-put (lambda (i x) 0))
(define (pl-written-by-closure-mk n)
  (let ((a (make-vector n 1.5)))
    (set! pl-written-by-closure-put (lambda (i x) (vector-set! a i x) 0))
    a))
(define (pl-written-by-closure-main)
  (let ((b (pl-written-by-closure-mk 4)))
    (pl-written-by-closure-put 2 7.25)
    (display (vector-ref b 2)) (newline) 0))

;; pl-called-from-a-vector
(define (pl-called-from-a-vector-mk n)
  (let ((a (make-vector n 1.0)) (fs (make-vector 2 (lambda (k) (lambda (i) 0.0)))))
    (vector-set! fs 0 (lambda (k) (lambda (i) (+ k (vector-ref a i)))))
    ((vector-ref fs 0) 5.0)))
(define (pl-called-from-a-vector-main) (let ((f (pl-called-from-a-vector-mk 4))) (display (f 2)) (newline) 0))

;; pl-through-another-name
(define (pl-through-another-name-mk n)
  (let* ((a (make-vector n 1.5)) (fs (make-vector 2 (lambda (i) 0.0))) (d fs))
    (vector-set! d 0 (lambda (i) (vector-ref a i)))
    (vector-ref fs 0)))
(define (pl-through-another-name-main) (let ((f (pl-through-another-name-mk 4))) (display (f 2)) (newline) 0))

;; pl-through-a-function
(define (pl-through-a-function-store! v f) (vector-set! v 0 f) 0)
(define (pl-through-a-function-mk n)
  (let ((a (make-vector n 1.5)) (fs (make-vector 2 (lambda (i) 0.0))))
    (pl-through-a-function-store! fs (lambda (i) (vector-ref a i)))
    (vector-ref fs 0)))
(define (pl-through-a-function-main) (let ((f (pl-through-a-function-mk 4))) (display (f 2)) (newline) 0))

;; pl-applied
(define (pl-applied-apply-to f x) (f x))
(define (pl-applied-mk n)
  (let ((a (make-vector n 1.5)))
    (pl-applied-apply-to (lambda (k) (lambda (i) (* k (vector-ref a i)))) 2.0)))
(define (pl-applied-main) (let ((f (pl-applied-mk 4))) (display (f 2)) (newline) 0))

;; pl-top-level
(define pl-top-level-look (lambda (i) 0.0))
(define (pl-top-level-mk n)
  (let ((a (make-vector n 1.5)))
    (set! pl-top-level-look (lambda (i) (vector-ref a i)))
    a))
(define pl-top-level-b (pl-top-level-mk 4))
(define (pl-top-level-main)
  (vector-set! pl-top-level-b 2 7.25)
  (display (pl-top-level-look 2)) (display " ") (display (vector-ref pl-top-level-b 2)) (newline) 0)

;; pl-by-a-test
(define pl-by-a-test-look (lambda (i) 0.0))
(define (pl-by-a-test-mk n c)
  (let ((a (make-vector n 1.5)))
    (set! pl-by-a-test-look (lambda (i) (vector-ref a i)))
    (if (> c 0) a (make-vector n 9.0))))
(define (pl-by-a-test-pass n c) (pl-by-a-test-mk n c))
(define (pl-by-a-test-run c)
  (let ((b (pl-by-a-test-pass 4 c)))
    (vector-set! b 2 7.25)
    (+ (pl-by-a-test-look 2) (vector-ref b 1))))
(define (pl-by-a-test-main) (display (pl-by-a-test-run 1)) (display " ") (display (pl-by-a-test-run 0)) (display " ") (display (vector-ref (pl-by-a-test-mk 3 1) 0)) (display " ") (display (pl-by-a-test-look 1)) (newline) 0)

;; pl-vector-handed-back
(define (pl-vector-handed-back-mk fs n)
  (let ((a (make-vector n 1.5)))
    (vector-set! fs 0 (lambda (i) (vector-ref a i)))
    a))
(define (pl-vector-handed-back-main)
  (let ((fs (make-vector 2 (lambda (i) 0.0))))
    (let ((b (pl-vector-handed-back-mk fs 4))) (vector-set! b 1 3.25) (display ((vector-ref fs 0) 1)) (newline))
    (display ((vector-ref fs 0) 1)) (newline) 0))

;; pl-table-of-closures
(define (pl-table-of-closures-rows n)
  (let ((m (make-vector n 0.0)) (h (make-hash)))
    (hash-set! h 1 (lambda (i) (vector-ref m i)))
    (hash-set! h 2 (lambda (i) (* 2.0 (vector-ref m i))))
    (vector-set! m 1 4.0)
    h))
(define (pl-table-of-closures-main)
  (let ((h (pl-table-of-closures-rows 3))) (display (+ ((hash-ref h 1) 1) ((hash-ref h 2) 1))) (newline) 0))

;; pl-filled-by-a-loop
(define pl-filled-by-a-loop-look (lambda (i) 0.0))
(define (pl-filled-by-a-loop-mk n)
  (let ((a (make-vector n 0.0)))
    (set! pl-filled-by-a-loop-look (lambda (i) (vector-ref a i)))
    (do ((i 0 (+ i 1))) ((= i n) a) (vector-set! a i (* 1.5 i)))))
(define (pl-filled-by-a-loop-run) (let ((b (pl-filled-by-a-loop-mk 4))) (vector-set! b 1 9.25) (+ (pl-filled-by-a-loop-look 1) (pl-filled-by-a-loop-look 3))))
(define (pl-filled-by-a-loop-main) (display (pl-filled-by-a-loop-run)) (display " ") (display (pl-filled-by-a-loop-look 1)) (newline) 0)

;; pl-argument
(define pl-argument-look (lambda (i) 0.0))
(define (pl-argument-mk n) (let ((a (make-vector n 1.5))) (set! pl-argument-look (lambda (i) (vector-ref a i))) a))
(define (pl-argument-bump! v) (vector-set! v 0 5.0) (vector-ref v 1))
(define (pl-argument-run) (+ (pl-argument-bump! (pl-argument-mk 4)) (pl-argument-look 0)))
(define (pl-argument-main) (display (pl-argument-run)) (display " ") (display (pl-argument-look 0)) (newline) 0)

;; pl-loop-variable
(define pl-loop-variable-look (lambda (i) 0.0))
(define (pl-loop-variable-mk n) (let ((a (make-vector n 1.5))) (set! pl-loop-variable-look (lambda (i) (vector-ref a i))) a))
(define (pl-loop-variable-run) (do ((k 0 (+ k 1)) (b (pl-loop-variable-mk 4) b)) ((= k 3) (pl-loop-variable-look 1)) (vector-set! b 1 (+ (vector-ref b 1) 1.0))))
(define (pl-loop-variable-main) (display (pl-loop-variable-run)) (display " ") (display (pl-loop-variable-look 1)) (newline) 0)

;; pl-two-by-a-test
(define pl-two-by-a-test-look (lambda (i) 0.0))
(define (pl-two-by-a-test-mk n) (let ((a (make-vector n 1.5))) (set! pl-two-by-a-test-look (lambda (i) (vector-ref a i))) a))
(define (pl-two-by-a-test-run c) (let ((b (if (> c 0) (pl-two-by-a-test-mk 4) (pl-two-by-a-test-mk 3)))) (vector-set! b 1 6.0) (+ (pl-two-by-a-test-look 1) (pl-two-by-a-test-look 2) (vector-length b))))
(define (pl-two-by-a-test-main) (display (pl-two-by-a-test-run 1)) (display " ") (display (pl-two-by-a-test-run 0)) (newline) 0)

;; pl-local-function
(define pl-local-function-look (lambda (i) 0.0))
(define (pl-local-function-run)
  (define (mk n) (let ((a (make-vector n 1.5))) (set! pl-local-function-look (lambda (i) (vector-ref a i))) a))
  (let ((b (mk 3))) (vector-set! b 1 6.0) (pl-local-function-look 1)))
(define (pl-local-function-main) (display (pl-local-function-run)) (display " ") (display (pl-local-function-look 1)) (newline) 0)

;; pl-hash-table
(define pl-hash-table-count-of (lambda (k) 0))
(define (pl-hash-table-mk) (let ((h (make-hash))) (set! pl-hash-table-count-of (lambda (k) (hash-ref h k 0))) h))
(define (pl-hash-table-run) (let ((t (pl-hash-table-mk))) (hash-set! t 3 4) (hash-set! t 5 1) (+ (pl-hash-table-count-of 3) (pl-hash-table-count-of 4) (hash-count t))))
(define (pl-hash-table-main) (display (pl-hash-table-run)) (display " ") (display (pl-hash-table-count-of 5)) (newline) 0)

;; pl-matrix
(define pl-matrix-at (lambda (i j) 0.0))
(define (pl-matrix-mk n)
  (let ((m (make-vector n (make-vector n 0.0))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i))))
    (set! pl-matrix-at (lambda (i j) (vector-ref (vector-ref m i) j)))
    m))
(define (pl-matrix-run) (let ((q (pl-matrix-mk 3))) (vector-set! (vector-ref q 1) 2 8.5) (+ (pl-matrix-at 1 2) (pl-matrix-at 2 0))))
(define (pl-matrix-main) (display (pl-matrix-run)) (display " ") (display (pl-matrix-at 1 2)) (newline) 0)

;; pl-mapped
(define pl-mapped-look (lambda (i) 0.0))
(define (pl-mapped-mk n) (let ((a (make-vector n 1.5))) (set! pl-mapped-look (lambda (i) (vector-ref a i))) a))
(define (pl-mapped-run) (let ((d (vector-map (lambda (x) (* 2.0 x)) (pl-mapped-mk 4)))) (+ (vector-ref d 1) (pl-mapped-look 0))))
(define (pl-mapped-main) (display (pl-mapped-run)) (display " ") (display (pl-mapped-look 1)) (newline) 0)

;; pl-two-callers
(define pl-two-callers-look (lambda (i) 0.0))
(define (pl-two-callers-mk n) (let ((a (make-vector n 1.5))) (set! pl-two-callers-look (lambda (i) (vector-ref a i))) a))
(define pl-two-callers-b (pl-two-callers-mk 4))
(define (pl-two-callers-run) (let ((c (pl-two-callers-mk 2))) (vector-set! c 0 4.0) (pl-two-callers-look 0)))
(define (pl-two-callers-main) (vector-set! pl-two-callers-b 0 3.0) (display (pl-two-callers-look 0)) (display " ") (display (pl-two-callers-run)) (display " ") (display (vector-ref pl-two-callers-b 0)) (newline) 0)

;; pl-second-name
(define pl-second-name-look (lambda (i) 0.0))
(define (pl-second-name-mk n) (let ((a (make-vector n 1.5))) (set! pl-second-name-look (lambda (i) (vector-ref a i))) a))
(define (pl-second-name-run) (let* ((b (pl-second-name-mk 4)) (c b)) (vector-set! c 1 8.0) (+ (pl-second-name-look 1) (vector-ref b 1))))
(define (pl-second-name-main) (display (pl-second-name-run)) (display " ") (display (pl-second-name-look 1)) (newline) 0)

;; pl-calls-itself
(define pl-calls-itself-look (lambda (i) 0.0))
(define (pl-calls-itself-mk k n) (if (= k 0) (let ((a (make-vector n 1.5))) (set! pl-calls-itself-look (lambda (i) (vector-ref a i))) a) (pl-calls-itself-mk (- k 1) (+ n 1))))
(define (pl-calls-itself-run) (let ((b (pl-calls-itself-mk 3 1))) (vector-set! b 3 8.0) (+ (pl-calls-itself-look 3) (vector-length b))))
(define (pl-calls-itself-main) (display (pl-calls-itself-run)) (display " ") (display (pl-calls-itself-look 3)) (newline) 0)

;; pl-two-types
(define (pl-two-types-mk n x)
  (let ((a (make-vector n x)))
    (lambda (i) (vector-ref a i))))
(define (pl-two-types-keep v n x) (let ((a (make-vector n x))) (vector-set! v 0 (lambda (i) (vector-ref a i))) a))
(define (pl-two-types-run)
  (let ((w (make-vector 1 (lambda (i) 0.0))))
    (let ((b (pl-two-types-keep w 3 2.5)))
      (vector-set! b 1 7.5)
      ((vector-ref w 0) 1))))
(define (pl-two-types-main) (let ((f (pl-two-types-mk 2 1)) (g (pl-two-types-mk 2 0.5))) (display (+ (f 0) (g 1)))) (display " ") (display (pl-two-types-run)) (newline) 0)

;; pl-not-taken
(define pl-not-taken-look (lambda (i) 0.0))
(define (pl-not-taken-mk n) (let ((a (make-vector n 1.5))) (set! pl-not-taken-look (lambda (i) (vector-ref a i))) a))
(define (pl-not-taken-run) (pl-not-taken-mk 3) (pl-not-taken-look 2))
(define (pl-not-taken-main) (display (pl-not-taken-run)) (display " ") (display (begin (pl-not-taken-mk 2) (pl-not-taken-look 0))) (newline) 0)

;; pl-let-in-let
(define pl-let-in-let-look (lambda (i) 0.0))
(define (pl-let-in-let-run)
  (let ((t (let ((a (make-vector 3 1.0))) (set! pl-let-in-let-look (lambda (i) (vector-ref a i))) a)))
    (vector-set! t 0 2.5) (pl-let-in-let-look 0)))
(define (pl-let-in-let-main) (display (pl-let-in-let-run)) (display " ") (display (pl-let-in-let-look 0)) (newline) 0)

;; pl-fixed-length
(define pl-fixed-length-hook (lambda (i) 0.0))
(define (pl-fixed-length-mk) (let ((a (make-vector 4 1.5))) (set! pl-fixed-length-hook (lambda (i) (vector-ref a i))) a))
(define pl-fixed-length-b (pl-fixed-length-mk))
(define (pl-fixed-length-main) (vector-set! pl-fixed-length-b 1 3.0) (display (pl-fixed-length-hook 1)) (newline) 0)

;; pl-fixed-table
(define (pl-fixed-table-tab) (let ((t (make-vector 3 (lambda () 0)))) (vector-set! t 1 (lambda () (vector-length t))) (vector-set! t 2 (lambda () (+ 1 ((vector-ref t 1))))) t))
(define pl-fixed-table-g (pl-fixed-table-tab))
(define (pl-fixed-table-use t) ((vector-ref t 2)))
(define (pl-fixed-table-main) (let ((t (let ((u (pl-fixed-table-tab))) (vector-set! u 0 (lambda () 5)) u))) (display (+ (pl-fixed-table-use t) (pl-fixed-table-use pl-fixed-table-g) ((vector-ref t 0)))) (newline) 0))

;; pl-fixed-by-a-test
(define (pl-fixed-by-a-test-tab c) (if c (let ((t (make-vector 3 (lambda () 4)))) (vector-set! t 1 (lambda () (+ 1 ((vector-ref t 0))))) t)
                      (let ((s (make-vector 3 (lambda () 1)))) (vector-set! s 1 (lambda () (+ 10 ((vector-ref s 0))))) s)))
(define (pl-fixed-by-a-test-main) (let ((t (pl-fixed-by-a-test-tab #t)) (s (pl-fixed-by-a-test-tab #f))) (display (+ ((vector-ref t 1)) ((vector-ref s 1)))) (newline) 0))

;; pl-fixed-top-level
(define pl-fixed-top-level-hook (lambda (i) 0.0))
(define (pl-fixed-top-level-mk c) (if c (let ((a (make-vector 4 1.5))) (set! pl-fixed-top-level-hook (lambda (i) (vector-ref a i))) a)
                     (let ((b (make-vector 4 2.5))) (set! pl-fixed-top-level-hook (lambda (i) (+ 1.0 (vector-ref b i)))) b)))
(define pl-fixed-top-level-g (pl-fixed-top-level-mk #t))
(define (pl-fixed-top-level-main) (vector-set! pl-fixed-top-level-g 1 3.0) (display (pl-fixed-top-level-hook 1)) (newline) 0)

;; pl-fixed-through-two
(define pl-fixed-through-two-hook (lambda (i) 0.0))
(define (pl-fixed-through-two-mk c) (let ((a (make-vector 4 1.5))) (set! pl-fixed-through-two-hook (lambda (i) (vector-ref a i))) (if c (vector-set! a 2 1.0) #f) a))
(define (pl-fixed-through-two-via c) (let ((x (pl-fixed-through-two-mk c))) (vector-set! x 0 7.0) x))
(define pl-fixed-through-two-g (pl-fixed-through-two-via #t))
(define (pl-fixed-through-two-main) (vector-set! pl-fixed-through-two-g 1 3.0) (display (+ (pl-fixed-through-two-hook 1) (pl-fixed-through-two-hook 0))) (newline) 0)

;; pl-assigned-by-a-function
(define pl-assigned-by-a-function-hook (lambda (x) x))
(define (pl-assigned-by-a-function-run)
  (define (put k) (set! pl-assigned-by-a-function-hook (lambda (x) (* k x))) 0)
  (put 3)
  (pl-assigned-by-a-function-hook 5))
(define (pl-assigned-by-a-function-main) (display (pl-assigned-by-a-function-run)) (display " ") (display (pl-assigned-by-a-function-hook 7)) (newline) 0)

;; pl-assigned-by-a-lambda
(define pl-assigned-by-a-lambda-hook (lambda (x) x))
(define (pl-assigned-by-a-lambda-run)
  (let ((put (lambda (k) (set! pl-assigned-by-a-lambda-hook (lambda (x) (* k x))) 0)))
    (put 3)
    (pl-assigned-by-a-lambda-hook 5)))
(define (pl-assigned-by-a-lambda-main) (display (pl-assigned-by-a-lambda-run)) (display " ") (display (pl-assigned-by-a-lambda-hook 7)) (newline) 0)

;; pl-read-by-a-closure
(define pl-read-by-a-closure-hook (lambda (x) x))
(define (pl-read-by-a-closure-later) (lambda (x) (pl-read-by-a-closure-hook x)))
(define (pl-read-by-a-closure-main)
  (let ((f (pl-read-by-a-closure-later)))
    (display (f 4)) (display " ")
    (set! pl-read-by-a-closure-hook (lambda (x) (* 10 x)))
    (display (f 4)) (newline) 0))

;; pl-read-by-a-function
(define pl-read-by-a-function-hook (lambda (x) x))
(define (pl-read-by-a-function-main)
  (define (f x) (pl-read-by-a-function-hook x))
  (display (f 4)) (display " ")
  (set! pl-read-by-a-function-hook (lambda (x) (* 10 x)))
  (display (f 4)) (newline) 0)

;; pl-read-by-loops
(define pl-read-by-loops-square (lambda (x) (* x x)))
(define (pl-read-by-loops-sum-of f n) (do ((i 0 (+ i 1)) (s 0 (+ s (f i)))) ((= i n) s)))
(define (pl-read-by-loops-main)
  (display (pl-read-by-loops-sum-of pl-read-by-loops-square 4)) (display " ")
  (display (pl-read-by-loops-sum-of (lambda (x) (+ 1 (pl-read-by-loops-square x))) 4)) (display " ")
  (let loop ((i 0)) (if (< i 2) (begin (display (pl-read-by-loops-square i)) (display " ") (loop (+ i 1))) #f))
  (newline) 0)

;; pl-assigned-in-a-loop
(define pl-assigned-in-a-loop-hook (lambda (x) x))
(define (pl-assigned-in-a-loop-main)
  (vector-for-each (lambda (k) (set! pl-assigned-in-a-loop-hook (lambda (x) (+ k x)))) (vector 1 2 3))
  (display (pl-assigned-in-a-loop-hook 10)) (newline) 0)

(define (main)
  (display "pl-table-of-functions") (newline)
  (pl-table-of-functions-main)
  (display "pl-out-of-a-table") (newline)
  (pl-out-of-a-table-main)
  (display "pl-table-written") (newline)
  (pl-table-written-main)
  (display "pl-table-handed-on") (newline)
  (pl-table-handed-on-main)
  (display "pl-written-by-caller") (newline)
  (pl-written-by-caller-main)
  (display "pl-written-by-closure") (newline)
  (pl-written-by-closure-main)
  (display "pl-called-from-a-vector") (newline)
  (pl-called-from-a-vector-main)
  (display "pl-through-another-name") (newline)
  (pl-through-another-name-main)
  (display "pl-through-a-function") (newline)
  (pl-through-a-function-main)
  (display "pl-applied") (newline)
  (pl-applied-main)
  (display "pl-top-level") (newline)
  (pl-top-level-main)
  (display "pl-by-a-test") (newline)
  (pl-by-a-test-main)
  (display "pl-vector-handed-back") (newline)
  (pl-vector-handed-back-main)
  (display "pl-table-of-closures") (newline)
  (pl-table-of-closures-main)
  (display "pl-filled-by-a-loop") (newline)
  (pl-filled-by-a-loop-main)
  (display "pl-argument") (newline)
  (pl-argument-main)
  (display "pl-loop-variable") (newline)
  (pl-loop-variable-main)
  (display "pl-two-by-a-test") (newline)
  (pl-two-by-a-test-main)
  (display "pl-local-function") (newline)
  (pl-local-function-main)
  (display "pl-hash-table") (newline)
  (pl-hash-table-main)
  (display "pl-matrix") (newline)
  (pl-matrix-main)
  (display "pl-mapped") (newline)
  (pl-mapped-main)
  (display "pl-two-callers") (newline)
  (pl-two-callers-main)
  (display "pl-second-name") (newline)
  (pl-second-name-main)
  (display "pl-calls-itself") (newline)
  (pl-calls-itself-main)
  (display "pl-two-types") (newline)
  (pl-two-types-main)
  (display "pl-not-taken") (newline)
  (pl-not-taken-main)
  (display "pl-let-in-let") (newline)
  (pl-let-in-let-main)
  (display "pl-fixed-length") (newline)
  (pl-fixed-length-main)
  (display "pl-fixed-table") (newline)
  (pl-fixed-table-main)
  (display "pl-fixed-by-a-test") (newline)
  (pl-fixed-by-a-test-main)
  (display "pl-fixed-top-level") (newline)
  (pl-fixed-top-level-main)
  (display "pl-fixed-through-two") (newline)
  (pl-fixed-through-two-main)
  (display "pl-assigned-by-a-function") (newline)
  (pl-assigned-by-a-function-main)
  (display "pl-assigned-by-a-lambda") (newline)
  (pl-assigned-by-a-lambda-main)
  (display "pl-read-by-a-closure") (newline)
  (pl-read-by-a-closure-main)
  (display "pl-read-by-a-function") (newline)
  (pl-read-by-a-function-main)
  (display "pl-read-by-loops") (newline)
  (pl-read-by-loops-main)
  (display "pl-assigned-in-a-loop") (newline)
  (pl-assigned-in-a-loop-main)
  0)
