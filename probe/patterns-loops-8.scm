;; Small programs, one form each: loops, on threads under -P omp, over vectors that a closure reads later, and vectors that loops hand on to it.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pj-function-calls-itself: given back by a function that calls itself
(define (pj-function-calls-itself-nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (pj-function-calls-itself-nest (- k 1) v)))
(define (pj-function-calls-itself-mk n) (let ((a (make-vector n 3.0))) (pj-function-calls-itself-nest 2 a)))
(define (pj-function-calls-itself-main) (let ((f (pj-function-calls-itself-mk 4))) (display (f 0)) (newline) 0))

;; pj-loop-variable: a loop's variable
(define (pj-loop-variable-step v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (+ 1.0 (vector-ref v i)))) w))
(define (pj-loop-variable-mk n) (let loop ((k 0) (v (make-vector n 1.0))) (if (= k 3) (lambda (i) (vector-ref v i)) (loop (+ k 1) (pj-loop-variable-step v n)))))
(define (pj-loop-variable-main) (let ((f (pj-loop-variable-mk 4))) (display (f 1)) (newline) 0))

;; pj-change-places: two vectors that change places, one kept
(define (pj-change-places-mk n) (let ((a (make-vector n 1.0)) (b (make-vector n 0.0)))
  (let loop ((k 0) (cur a) (nxt b)) (if (< k 3) (begin (do ((i 0 (+ i 1))) ((= i n)) (vector-set! nxt i (+ 1.0 (* 2.0 (vector-ref cur i))))) (loop (+ k 1) nxt cur)) (lambda (i) (vector-ref cur i))))))
(define (pj-change-places-main) (let ((f (pj-change-places-mk 4))) (display (f 1)) (newline) 0))

;; pj-one-each-round: closures kept from several rounds of a loop
(define (pj-one-each-round-mk n) (let ((fs (make-vector 3 (lambda (i) 0.0)))) (do ((k 0 (+ k 1)) (v (make-vector n 1.0) (let ((w (make-vector n 0.0))) (vector-set! w 0 (+ 1.0 (vector-ref v 0))) w))) ((= k 3) fs) (vector-set! fs k (lambda (i) (vector-ref v i))))))
(define (pj-one-each-round-main) (let ((fs (pj-one-each-round-mk 4))) (display ((vector-ref fs 0) 0)) (display " ") (display ((vector-ref fs 1) 0)) (display " ") (display ((vector-ref fs 2) 0)) (display " ") (display ((vector-ref fs 2) 1)) (newline) 0))

;; pj-nest-global: a function that calls itself, once with a vector of the program's
(define pj-nest-global-g (make-vector 5 6.0))
(define (pj-nest-global-nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (pj-nest-global-nest (- k 1) v)))
(define (pj-nest-global-main) (let ((f (pj-nest-global-nest 2 pj-nest-global-g))) (vector-set! pj-nest-global-g 1 7.0) (display (f 1)) (newline) 0))

;; pj-new-each-call: a function that calls itself with a new vector every time
(define (pj-new-each-call-grow k v n) (if (= k 0) (lambda (i) (vector-ref v i)) (let ((w (make-vector n (exact->inexact k)))) (vector-set! w 0 (+ 1.0 (vector-ref v 0))) (pj-new-each-call-grow (- k 1) w n))))
(define (pj-new-each-call-main) (let ((h (pj-new-each-call-grow 3 (make-vector 4 0.5) 4))) (display (h 0)) (display " ") (display (h 1)) (newline) 0))

;; pj-loop-result: a named let's function given back?  a loop that returns a closure of its argument
(define (pj-loop-result-pick v n) (let loop ((i 0)) (if (= i n) (lambda () -1.0) (if (> (vector-ref v i) 2.0) (lambda () (vector-ref v i)) (loop (+ i 1))))))
(define (pj-loop-result-main) (let* ((a (vector 1.0 2.0 3.0 4.0)) (f (pj-loop-result-pick a 4))) (vector-set! a 2 9.0) (display (f)) (newline) 0))

;; pj-second-name: a loop over a vector that has a box and a second name
(define (pj-second-name-f n) (let ((a (make-vector n 1.0))) (let ((c a)) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! c i (+ 1.0 (vector-ref a (- i 1))))) (lambda (i) (vector-ref a i)))))
(define (pj-second-name-main) (let ((g (pj-second-name-f 20000))) (display (g 19999)) (newline) 0))

;; pj-second-name-read: the other way round
(define (pj-second-name-read-f n) (let ((a (make-vector n 1.0))) (let ((c a)) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1.0 (vector-ref c (- i 1))))) (lambda (i) (vector-ref a i)))))
(define (pj-second-name-read-main) (let ((g (pj-second-name-read-f 20000))) (display (g 19999)) (newline) 0))

;; pj-closure-in-loop: a loop that writes what a closure called in it reads
(define (pj-closure-in-loop-f n) (let ((a (make-vector n 1.0))) (let ((get (lambda (i) (vector-ref a i)))) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1.0 (get (- i 1))))) get)))
(define (pj-closure-in-loop-main) (let ((g (pj-closure-in-loop-f 20000))) (display (g 19999)) (newline) 0))

;; pj-worked-on: plain loops over boxed vectors, sums and independent writes
(define (pj-worked-on-f n k) (let ((a (make-vector n 1.0)) (b (make-vector n 0.5)) (m (make-vector n (make-vector 0 0.0))))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (* 0.5 i)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i (+ (vector-ref a i) (vector-ref b i))))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector k (vector-ref b i))))
  (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j k)) (vector-set! (vector-ref m i) j (+ j (vector-ref (vector-ref m i) j)))))
  (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref b i)))) (lambda (i) (+ s (vector-ref a i) (vector-ref b i) (vector-ref (vector-ref m i) 2))))))
(define (pj-worked-on-main) (let ((g (pj-worked-on-f 5000 3))) (display (g 0)) (display " ") (display (g 4999)) (newline) 0))

;; pj-twice: a box handed to a loop as an argument, two parameters that are one vector
(define (pj-twice-step! d s n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! d i (+ 1.0 (vector-ref s (- i 1))))) 0)
(define (pj-twice-f n) (let ((a (make-vector n 1.0))) (pj-twice-step! a a n) (lambda (i) (vector-ref a i))))
(define (pj-twice-main) (let ((g (pj-twice-f 20000))) (display (g 19999)) (newline) 0))

;; pj-assigned-twice: the closure's variable is assigned: a box by the old rule
(define (pj-assigned-twice-step! d s n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! d i (+ 1.0 (vector-ref s (- i 1))))) 0)
(define (pj-assigned-twice-f n) (let ((a (make-vector n 1.0))) (let ((renew (lambda (k) (set! a (make-vector k 2.0)) 0))) (renew n) (pj-assigned-twice-step! a a n) (vector-ref a (- n 1)))))
(define (pj-assigned-twice-main) (display (pj-assigned-twice-f 20000)) (newline) 0)

;; pj-closure-reads-on: the loop calls a closure that reads the vector it writes
(define (pj-closure-reads-on-mk n) (let ((a (make-vector n 1.0))) (let ((prev (lambda (i) (vector-ref a (- i 1))))) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1.0 (prev i)))) (lambda (i) (+ (prev n) (vector-ref a i))))))
(define (pj-closure-reads-on-main) (let ((g (pj-closure-reads-on-mk 20000))) (display (g 19999)) (newline) 0))

;; pj-box-in-loop: a function that takes a box reads at once what the loop writes
(define (pj-box-in-loop-nest k v i) (if (= k 0) (let ((x (vector-ref v (- i 1)))) (lambda (j) (+ x (vector-ref v j)))) (pj-box-in-loop-nest (- k 1) v i)))
(define (pj-box-in-loop-mk n)
  (let ((a (make-vector n 1.0)) (fs (make-vector n (lambda (j) 0.0))))
    (do ((i 1 (+ i 1))) ((= i n)) (vector-set! fs i (pj-box-in-loop-nest 1 a i)) (vector-set! a i (* 2.0 i)))
    fs))
(define (pj-box-in-loop-main) (let ((fs (pj-box-in-loop-mk 200))) (let ((s 0.0)) (do ((i 1 (+ i 1))) ((= i 200)) (set! s (+ s ((vector-ref fs i) 0)))) (display s) (newline) 0)))

;; pj-filled-by-loop: a loop fills the vector the closure reads after the function is left
(define (pj-filled-by-loop-mk n) (let ((a (make-vector n 1.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (* 2.0 i))) (lambda (i) (vector-ref a i))))
(define (pj-filled-by-loop-main) (let ((g (pj-filled-by-loop-mk 100))) (display (+ (g 7) (g 99))) (newline) 0))

;; pj-scaled: the closure writes, and a loop of another function reads what it is handed back
(define (pj-scaled-scale! v n c) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* c (vector-ref v i)))) 0)
(define (pj-scaled-mk n) (let ((a (make-vector n 1.0))) (pj-scaled-scale! a n 3.0) (lambda (c) (pj-scaled-scale! a n c) (vector-ref a (- n 1)))))
(define (pj-scaled-main) (let ((g (pj-scaled-mk 100))) (display (g 2.0)) (display " ") (display (g 0.5)) (display " ") (display (g 5.0)) (newline) 0))

;; pj-sum-inside: a sum over the vector in its box, in the closure itself
(define (pj-sum-inside-mk n) (let ((a (make-vector n 1.0)) (b (make-vector n 2.0)))
  (lambda (k) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (+ (vector-ref a i) (* k (vector-ref b i)))) (set! s (+ s (vector-ref a i)))) s))))
(define (pj-sum-inside-main) (let ((g (pj-sum-inside-mk 100))) (display (g 1.0)) (display " ") (display (g 2.0)) (newline) 0))

;; pj-rows: rows of a matrix in its box
(define (pj-rows-mk n m) (let ((a (make-vector n (make-vector 0 0.0))))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (make-vector m (* 1.0 i))))
  (do ((i 0 (+ i 1))) ((= i n)) (let ((r (vector-ref a i))) (do ((j 0 (+ j 1))) ((= j m)) (vector-set! r j (+ j (vector-ref r j))))))
  (lambda (i j) (let ((r (vector-ref a i))) (vector-set! r 0 (+ 1.0 (vector-ref r 0))) (+ (vector-ref (vector-ref a i) 0) (vector-ref r j))))))
(define (pj-rows-main) (let ((g (pj-rows-mk 30 40))) (display (g 3 4)) (display " ") (display (g 3 0)) (display " ") (display (g 29 39)) (newline) 0))

;; pj-built-by-rounds: the vector of a loop's variable, a new one each round
(define (pj-built-by-rounds-mk n) (let loop ((k 0) (v (make-vector n 1.0)))
  (if (= k 3) (lambda (i) (vector-ref v i))
    (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (+ k (* 2.0 (vector-ref v i))))) (loop (+ k 1) w)))))
(define (pj-built-by-rounds-main) (let ((g (pj-built-by-rounds-mk 50))) (display (g 0)) (display " ") (display (g 49)) (newline) 0))

;; pj-matrix-replaced: rows of a matrix that a closure replaces
(define (pj-matrix-replaced-f n w)
  (let ((m (make-vector n (make-vector 0 0.0))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector w (* 1.0 i))))
    (let ((renew (lambda (k) (set! m (make-vector k (make-vector w 7.0))) 0)))
      (let ((r (vector-ref m 1))) (renew n) (+ (vector-ref r 0) (* 100 (vector-ref (vector-ref m 1) 0)))))))
(define (pj-matrix-replaced-main) (display (pj-matrix-replaced-f 4 2)) (newline) 0)

;; pj-vector-replaced: a loop over a vector that a closure replaces, before and after
(define (pj-vector-replaced-f n)
  (let ((a (make-vector n 1.0)))
    (let ((renew (lambda (k x) (set! a (make-vector k x)) 0)))
      (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (* 2.0 i)))
      (let ((s (vector-ref a (- n 1))))
        (renew n 3.0)
        (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (+ i (vector-ref a i))))
        (+ s (vector-ref a 1) (vector-ref a (- n 1)))))))
(define (pj-vector-replaced-main) (display (pj-vector-replaced-f 100)) (newline) 0)

;; pj-turns
(define (pj-turns-last-of n a b) (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) (lambda (i) (vector-ref x i)))))
(define (pj-turns-run n) (let* ((x (make-vector n 1.0)) (y (make-vector n 2.0)) (f (pj-turns-last-of 1 x y)) (h (pj-turns-last-of 2 x y))) (+ (f 0) (* 10 (h 0)))))
(define (pj-turns-main) (display (pj-turns-run 3)) (newline) 0)

;; pj-through-two: the vector handed on through a function that is no maker itself
(define (pj-through-two-getter v) (lambda (i) (vector-ref v i)))
(define (pj-through-two-via v k) (pj-through-two-getter v))
(define (pj-through-two-mk n) (pj-through-two-via (make-vector n 6.0) 1))
(define (pj-through-two-main) (let ((f (pj-through-two-mk 4))) (display (f 3)) (newline) 0))

;; pj-rounds: a vector built round by round, the closure at the end
(define (pj-rounds-iterate n rounds)
  (let loop ((k 0) (v (make-vector n 1.0)))
    (if (= k rounds) (lambda (i) (vector-ref v i))
      (let ((w (make-vector n 0.0)))
        (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (+ (vector-ref v i) (vector-ref v (- (- n 1) i)))))
        (loop (+ k 1) w)))))
(define (pj-rounds-main) (let ((f (pj-rounds-iterate 5 3)) (h (pj-rounds-iterate 4 0))) (display (f 2)) (display " ") (display (h 0)) (newline) 0))

;; pj-from-functions: ... and by a function of the program that takes and gives vectors
(define (pj-from-functions-doubled v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (* 2.0 (vector-ref v i)))) w))
(define (pj-from-functions-mk n) (let ((a (make-vector n 1.0))) (let ((b (pj-from-functions-doubled a n))) (let ((c (pj-from-functions-doubled b n))) (lambda (i) (+ (vector-ref a i) (vector-ref c i)))))))
(define (pj-from-functions-main) (let ((f (pj-from-functions-mk 4))) (display (f 3)) (newline) 0))

;; pj-loop-and-set: the loop's variable is also given another vector by set!
(define (pj-loop-and-set-mk n)
  (let loop ((k 0) (v (make-vector n 1.0)))
    (if (= k 2) (lambda (i) (vector-ref v i))
      (begin (if (= k 1) (set! v (make-vector n 5.0))) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (loop (+ k 1) (vector-copy v))))))
(define (pj-loop-and-set-main) (let ((f (pj-loop-and-set-mk 4))) (display (f 0)) (display " ") (display (f 3)) (newline) 0))

;; pj-chosen-inside: a loop inside the closure, over two vectors in boxes, and a third by a second name
(define (pj-chosen-inside-mk n)
  (let ((a (make-vector n 1.0)) (b (make-vector n 2.0)))
    (let ((c (if (> n 3) a b)))
      (lambda (k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! c i (+ (vector-ref a i) (* k (vector-ref b i))))) (+ (vector-ref a 0) (* 100 (vector-ref b 0)))))))
(define (pj-chosen-inside-main) (let ((f (pj-chosen-inside-mk 4)) (h (pj-chosen-inside-mk 3))) (display (f 1.0)) (display " ") (display (f 1.0)) (display " ") (display (h 1.0)) (display " ") (display (h 1.0)) (newline) 0))

(define (main)
  (display "pj-function-calls-itself") (newline)
  (pj-function-calls-itself-main)
  (display "pj-loop-variable") (newline)
  (pj-loop-variable-main)
  (display "pj-change-places") (newline)
  (pj-change-places-main)
  (display "pj-one-each-round") (newline)
  (pj-one-each-round-main)
  (display "pj-nest-global") (newline)
  (pj-nest-global-main)
  (display "pj-new-each-call") (newline)
  (pj-new-each-call-main)
  (display "pj-loop-result") (newline)
  (pj-loop-result-main)
  (display "pj-second-name") (newline)
  (pj-second-name-main)
  (display "pj-second-name-read") (newline)
  (pj-second-name-read-main)
  (display "pj-closure-in-loop") (newline)
  (pj-closure-in-loop-main)
  (display "pj-worked-on") (newline)
  (pj-worked-on-main)
  (display "pj-twice") (newline)
  (pj-twice-main)
  (display "pj-assigned-twice") (newline)
  (pj-assigned-twice-main)
  (display "pj-closure-reads-on") (newline)
  (pj-closure-reads-on-main)
  (display "pj-box-in-loop") (newline)
  (pj-box-in-loop-main)
  (display "pj-filled-by-loop") (newline)
  (pj-filled-by-loop-main)
  (display "pj-scaled") (newline)
  (pj-scaled-main)
  (display "pj-sum-inside") (newline)
  (pj-sum-inside-main)
  (display "pj-rows") (newline)
  (pj-rows-main)
  (display "pj-built-by-rounds") (newline)
  (pj-built-by-rounds-main)
  (display "pj-matrix-replaced") (newline)
  (pj-matrix-replaced-main)
  (display "pj-vector-replaced") (newline)
  (pj-vector-replaced-main)
  (display "pj-turns") (newline)
  (pj-turns-main)
  (display "pj-through-two") (newline)
  (pj-through-two-main)
  (display "pj-rounds") (newline)
  (pj-rounds-main)
  (display "pj-from-functions") (newline)
  (pj-from-functions-main)
  (display "pj-loop-and-set") (newline)
  (pj-loop-and-set-main)
  (display "pj-chosen-inside") (newline)
  (pj-chosen-inside-main)
  0)
