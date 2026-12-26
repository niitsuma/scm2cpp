;; Small programs, one form each: a second name for a vector -- by let, define, a test, a loop or a closure -- and vectors made in their place.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pf-loop-turns
(define (pf-loop-turns-bump v k) (vector-set! v 0 (+ (vector-ref v 0) k)) 1)
(define (pf-loop-turns-f a b) (let loop ((k 0) (cur a) (nxt b) (s 0)) (if (< k 3) (loop (+ k 1) nxt cur (+ s (pf-loop-turns-bump cur k))) (+ s (vector-ref cur 0)))))
(define (pf-loop-turns-main) (let* ((v (make-vector 3 1.0)) (w (make-vector 3 10.0))) (display (pf-loop-turns-f v w)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-loop-turns-n
(define (pf-loop-turns-n-bump v k) (vector-set! v 0 (+ (vector-ref v 0) k)) 1)
(define (pf-loop-turns-n-f a b) (let loop ((k 0) (cur a) (nxt b) (s 0)) (if (< k 3) (loop (+ k 1) nxt cur (+ s (pf-loop-turns-n-bump cur k))) (+ s (vector-ref cur 0)))))
(define (pf-loop-turns-n-main) (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 10.0))) (display (pf-loop-turns-n-f v w)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-step-writes
(define (pf-step-writes-f a) (let loop ((k 0) (cur a)) (if (< k 3) (loop (+ k 1) (begin (vector-set! cur k 7.0) cur)) (vector-ref cur 0))))
(define (pf-step-writes-main) (let* ((v (make-vector 3 1.0))) (display (pf-step-writes-f v)) (display " ") (display (vector-ref v 2)) (newline) 0))

;; pf-loop-rows
(define (pf-loop-rows-main) (let* ((m (vector (vector 1.0 2.0) (vector 3.0 4.0))))
  (do ((k 0 (+ k 1)) (row (vector-ref m 0) (vector-ref m 1))) ((= k 2) (display (vector-ref row 0))) (vector-set! row 0 (+ 5.0 k)))
  (display " ") (display (vector-ref (vector-ref m 0) 0)) (display " ") (display (vector-ref (vector-ref m 1) 0)) (newline) 0))

;; pf-inner-name
(define (pf-inner-name-f w) (define a w) (vector-set! a 0 9.0) (vector-ref w 0))
(define (pf-inner-name-main) (let* ((w (make-vector 3 2.0))) (display (pf-inner-name-f w)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-inner-choice
(define (pf-inner-choice-f w k) (define a (if (= k 0) w (vector 1.0 2.0 3.0))) (vector-set! a 0 9.0) (vector-ref w 0))
(define (pf-inner-choice-main) (let* ((w (make-vector 3 2.0))) (display (pf-inner-choice-f w 1)) (display " ") (display (pf-inner-choice-f w 0)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-inner-row
(define (pf-inner-row-f m) (define r (vector-ref m 1)) (vector-set! r 0 9.0) (vector-ref (vector-ref m 1) 0))
(define (pf-inner-row-main) (let* ((m (vector (vector 1.0 2.0) (vector 3.0 4.0)))) (display (pf-inner-row-f m)) (newline) 0))

;; pf-inner-closure
(define (pf-inner-closure-f w k n)
  (let () (define (ka a) (vector-set! a 0 9.0) (vector-ref a 1)) (if (= k 0) (ka w) (ka (make-vector n 5.0)))))
(define (pf-inner-closure-main) (let* ((n 3) (w (make-vector n 2.0))) (display (pf-inner-closure-f w 0 n)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-inner-closure-f w 1 n)) (newline) 0))

;; pf-choice-closure
(define (pf-choice-closure-f w k)
  (let ((ka (lambda (a) (vector-set! a 0 9.0) (vector-ref a 1))))
    (if (= k 0) (ka w) (ka (vector 1.0 2.0 3.0)))))
(define (pf-choice-closure-main) (let* ((w (make-vector 3 2.0))) (display (pf-choice-closure-f w 0)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-choice-closure-f w 1)) (newline) 0))

;; pf-closure-sums
(define (pf-closure-sums-f w k n)
  (let ((s 0.0))
    (let ((ka (lambda (a) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref a i))) (vector-set! a i 0.5)))))
      (if (= k 0) (ka w) (ka (make-vector n 5.0))))
    s))
(define (pf-closure-sums-main) (let* ((n 3) (w (make-vector n 2.0))) (display (pf-closure-sums-f w 0 n)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-closure-sums-f w 1 n)) (newline) 0))

;; pf-letrec-value
(define (pf-letrec-value-f w k n)
  (+ 1.0 (letrec ((ka (lambda (a) (vector-set! a 0 9.0) (vector-ref a 1)))) (if (= k 0) (ka w) (ka (make-vector n 5.0))))))
(define (pf-letrec-value-main) (let* ((n 3) (w (make-vector n 2.0))) (display (pf-letrec-value-f w 0 n)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-letrec-value-f w 1 n)) (newline) 0))

;; pf-loop-result
(define (pf-loop-result-step! src dst n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! dst i (* 0.5 (vector-ref src i)))))
(define (pf-loop-result-run v w n) (let loop ((k 0) (cur v) (nxt w)) (if (= k 3) cur (begin (pf-loop-result-step! cur nxt n) (loop (+ k 1) nxt cur)))))
(define (pf-loop-result-main) (let* ((n 3) (v (make-vector n 8.0)) (w (make-vector n 0.0)))
  (display (vector-ref (pf-loop-result-run v w n) 1))
  (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-choice-kept
(define (pf-choice-kept-f c a b) (let ((d (if c a b))) (vector-set! a 1 9.0) (vector-ref d 1)))
(define (pf-choice-kept-main) (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 2.0))) (display (pf-choice-kept-f #t v w)) (display " ") (display (pf-choice-kept-f #f v w)) (newline) 0))

;; pf-choice-argument
(define (pf-choice-argument-step! src dst n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! dst i (* 0.5 (vector-ref src i)))))
(define (pf-choice-argument-main)
  (let* ((n 3) (steps 3) (v (make-vector n 8.0)) (w (make-vector n 0.0)))
    (do ((k 0 (+ k 1))) ((= k steps))
      (pf-choice-argument-step! (if (even? k) v w) (if (even? k) w v) n))
    (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-cond-made
(define (pf-cond-made-f w k) (let ((a (cond ((= k 0) w) ((= k 1) (vector 1.0 2.0 3.0)) (else (make-vector 3 5.0))))) (vector-set! a 0 9.0) (vector-ref a 1)))
(define (pf-cond-made-main) (let* ((w (make-vector 3 2.0))) (display (pf-cond-made-f w 0)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-cond-made-f w 1)) (display " ") (display (pf-cond-made-f w 2)) (newline) 0))

;; pf-choice-value
(define (pf-choice-value-f w k) (+ 1.0 (let ((a (if (= k 0) w (vector 1.0 2.0 3.0)))) (vector-set! a 0 9.0) (vector-ref a 1))))
(define (pf-choice-value-main) (let* ((w (make-vector 3 2.0))) (display (pf-choice-value-f w 0)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-choice-value-f w 1)) (newline) 0))

;; pf-choice-global-rows
(define pf-choice-global-rows-m (make-vector 2 (make-vector 3 0.0)))
(define (pf-choice-global-rows-main)
  (vector-set! pf-choice-global-rows-m 0 (make-vector 3 1.0)) (vector-set! pf-choice-global-rows-m 1 (make-vector 3 2.0))
  (let ((k 1))
    (let ((d (if (= k 1) (vector-ref pf-choice-global-rows-m 0) (vector-ref pf-choice-global-rows-m 1)))) (vector-set! d 0 9.0) (display (vector-ref (vector-ref pf-choice-global-rows-m 0) 0)))
    (newline) 0))

;; pf-loop-made
(define (pf-loop-made-next x n) (let ((y (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) y) (vector-set! y i (* 0.5 (vector-ref x i))))))
(define (pf-loop-made-f x0 n) (do ((k 0 (+ k 1)) (x x0 (pf-loop-made-next x n))) ((= k 3) (vector-ref x 0))))
(define (pf-loop-made-main) (let* ((n 3) (w (make-vector n 8.0))) (display (pf-loop-made-f w n)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-loop-made-result
(define (pf-loop-made-result-next x n) (let ((y (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) y) (vector-set! y i (* 0.5 (vector-ref x i))))))
(define (pf-loop-made-result-f x0 n) (let loop ((k 0) (x x0)) (if (= k 3) x (loop (+ k 1) (pf-loop-made-result-next x n)))))
(define (pf-loop-made-result-main) (let* ((n 3) (w (make-vector n 8.0))) (display (vector-ref (pf-loop-made-result-f w n) 1)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-loop-best
(define (pf-loop-best-main) (let* ((v (vector 1 2 3)) (w (vector 4 5 6)))
 (let loop ((k 0) (best v)) (if (< k 3) (loop (+ k 1) (if (> (vector-ref w k) (vector-ref best k)) w best)) (begin (vector-set! best 0 9) (display (vector-ref w 0)))))
 (display " ") (display (vector-ref v 0)) (newline) 0))

;; pf-loop-each-row
(define (pf-loop-each-row-main) (let* ((m (make-vector 3 (make-vector 2 0))))
 (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 2 i)))
 (do ((i 0 (+ i 1)) (row (vector-ref m 0) (vector-ref m i))) ((= i 3)) (vector-set! row 1 (+ 10 i)))
 (do ((i 0 (+ i 1))) ((= i 3)) (display (vector-ref (vector-ref m i) 0)) (display " ") (display (vector-ref (vector-ref m i) 1)) (display " ")) (newline) 0))

;; pf-matrices-turn: two matrices that take turns, one of them made for the loop
(define (pf-matrices-turn-relax! src dst n)
  (do ((i 1 (+ i 1))) ((= i (- n 1)))
    (do ((j 1 (+ j 1))) ((= j (- n 1)))
      (vector-set! (vector-ref dst i) j (* 0.25 (+ (vector-ref (vector-ref src (- i 1)) j) (vector-ref (vector-ref src (+ i 1)) j)
                                                  (vector-ref (vector-ref src i) (- j 1)) (vector-ref (vector-ref src i) (+ j 1))))))))
(define (pf-matrices-turn-solve a n steps)
  (let ((b (make-vector n (make-vector n 0.0))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i (vector-copy (vector-ref a i))))
    (do ((k 0 (+ k 1)) (cur a nxt) (nxt b cur)) ((= k steps) (vector-ref (vector-ref cur 1) 1))
      (pf-matrices-turn-relax! cur nxt n))))
(define (pf-matrices-turn-main)
  (let* ((n 4) (m (make-vector n (make-vector n 0.0))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i))))
    (display (pf-matrices-turn-solve m n 3)) (display " ") (display (vector-ref (vector-ref m 1) 1)) (newline) 0))

;; pf-steps-read: the vector made at each step is read by another variable's step
(define (pf-steps-read-next x n) (let ((y (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) y) (vector-set! y i (* 0.5 (vector-ref x i))))))
(define (pf-steps-read-f x0 n) (do ((k 0 (+ k 1)) (x x0 (pf-steps-read-next x n)) (s 0.0 (+ s (vector-ref x 0)))) ((= k 3) (+ s (vector-ref x 0)))))
(define (pf-steps-read-g x0 n) (do ((k 0 (+ k 1)) (x x0 (pf-steps-read-next x n)) (old x0 x)) ((= k 3) (+ (vector-ref old 0) (vector-ref x 0)))))
(define (pf-steps-read-main) (let* ((n 3) (w (make-vector n 8.0))) (display (pf-steps-read-f w n)) (display " ") (display (pf-steps-read-g w n)) (display " ") (display (vector-ref w 0)) (newline) 0))

;; pf-loop-closures: a closure in the loop captures the loop's vector
(define (pf-loop-closures-f a b n)
  (do ((k 0 (+ k 1)) (cur a nxt) (nxt b cur)) ((= k 3) (vector-ref cur 0))
    (let ((t 1.0))
      (define (bump i) (vector-set! cur i (+ t (vector-ref cur i))))
      (do ((i 0 (+ i 1))) ((= i n)) (bump i)))))
(define (pf-loop-closures-g a b)
  (let ((r 0.0))
    (do ((k 0 (+ k 1)) (cur a nxt) (nxt b cur)) ((= k 3) r)
      (let ((s (let loop ((i 0) (acc 0.0)) (if (< i 3) (loop (+ i 1) (+ acc (vector-ref cur i))) acc))))
        (set! r (+ r s))))))
(define (pf-loop-closures-main) (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 5.0)) (p (vector 1.0 2.0 3.0)) (q (vector 4.0 5.0 6.0)))
  (display (pf-loop-closures-f v w n)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (display " ") (display (pf-loop-closures-g p q)) (display " ") (display (pf-loop-closures-g v w)) (newline) 0))

;; pf-choice-places: a choice in argument position, in a vector-ref, in a vector-set!
(define (pf-choice-places-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pf-choice-places-total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (pf-choice-places-f c a n) (+ (pf-choice-places-bump! (if c a (make-vector n 5.0))) (pf-choice-places-total (if c a (make-vector n 7.0)) n) (vector-ref (if c a (make-vector n 9.0)) 1)))
(define (pf-choice-places-g c a) (+ (pf-choice-places-bump! (if c a (vector 1.0 2.0))) (vector-ref (if c a (vector 3.0 4.0)) 1)))
(define (pf-choice-places-h c a b) (vector-set! (if c a b) 0 3.0) (vector-length (if c a b)))
(define (pf-choice-places-main) (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 5.0)) (p (vector 1.0 2.0)))
  (display (pf-choice-places-f #t v n)) (display " ") (display (pf-choice-places-f #f v n)) (display " ") (display (pf-choice-places-g #t p)) (display " ") (display (pf-choice-places-g #f p)) (display " ")
  (display (pf-choice-places-h #f v w)) (display " ") (display (vector-ref v 0)) (display " ") (display (vector-ref w 0)) (display " ") (display (vector-ref p 0)) (newline) 0))

;; pf-largest-row: a loop over rows, the one kept being the largest
(define (pf-largest-row-norm r n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (* (vector-ref r i) (vector-ref r i))))) ((= i n) s)))
(define (pf-largest-row-clear-largest! m rows n)
  (let loop ((i 1) (best (vector-ref m 0)))
    (if (= i rows)
        (do ((j 0 (+ j 1))) ((= j n)) (vector-set! best j 0.0))
        (loop (+ i 1) (if (> (pf-largest-row-norm (vector-ref m i) n) (pf-largest-row-norm best n)) (vector-ref m i) best)))))
(define (pf-largest-row-main)
  (let* ((n 2) (m (make-vector 3 (make-vector n 0.0))))
    (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector n (* 1.0 (modulo (* 2 (+ i 1)) 5)))))
    (pf-largest-row-clear-largest! m 3 n)
    (do ((i 0 (+ i 1))) ((= i 3)) (display (vector-ref (vector-ref m i) 0)) (display " ")) (newline) 0))

;; pf-globals-turn: a top-level vector and one that is assigned
(define pf-globals-turn-g (make-vector 3 1.0))
(define pf-globals-turn-h (make-vector 3 2.0))
(define (pf-globals-turn-pick k) (let ((d (if (= k 0) pf-globals-turn-g pf-globals-turn-h))) (vector-set! d 0 9.0) (+ (vector-ref pf-globals-turn-g 0) (vector-ref pf-globals-turn-h 0))))
(define (pf-globals-turn-turn n) (do ((k 0 (+ k 1)) (a pf-globals-turn-g b) (b pf-globals-turn-h a)) ((= k n) (vector-ref a 0)) (vector-set! a 1 (+ (vector-ref a 1) (vector-ref b 1)))))
(define (pf-globals-turn-main) (display (pf-globals-turn-pick 0)) (display " ") (display (pf-globals-turn-pick 1)) (display " ") (display (pf-globals-turn-turn 3)) (display " ") (display (vector-ref pf-globals-turn-g 1)) (display " ") (display (vector-ref pf-globals-turn-h 1)) (newline) 0)

;; pf-same-name: names in a let whose own name is that of the vector outside
(define (pf-same-name-f a c n) (let ((a (if c a (make-vector n 7.0)))) (vector-set! a 0 9.0) (vector-ref a 1)))
(define (pf-same-name-g a c) (let ((a (if c a (vector 7.0 8.0)))) (vector-set! a 0 9.0) (vector-ref a 1)))
(define (pf-same-name-h a n) (do ((a a a) (k 0 (+ k 1))) ((= k n) (vector-ref a 0)) (vector-set! a 0 (+ 1.0 (vector-ref a 0)))))
(define (pf-same-name-main) (let* ((n 3) (v (make-vector n 1.0)) (p (vector 1.0 2.0)))
  (display (pf-same-name-f v #t n)) (display " ") (display (pf-same-name-f v #f n)) (display " ") (display (vector-ref v 0)) (display " ")
  (display (pf-same-name-g p #t)) (display " ") (display (pf-same-name-g p #f)) (display " ") (display (vector-ref p 0)) (display " ") (display (pf-same-name-h v n)) (display " ") (display (vector-ref v 0)) (newline) 0))

;; pf-last-of-begin: a vector that is there, as the last thing of a begin or a let, handed on
(define (pf-last-of-begin-bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0))
(define (pf-last-of-begin-f w k) (+ (pf-last-of-begin-bump! (begin (vector-set! w 1 7.0) w)) (pf-last-of-begin-bump! (let ((j k)) (vector-set! w 2 (* 1.0 j)) w))))
(define (pf-last-of-begin-g w k) (vector-set! (begin (vector-set! w 1 (* 2.0 k)) w) 0 3.0) (vector-ref (let ((j k)) (vector-set! w 2 (* 1.0 j)) w) 0))
(define (pf-last-of-begin-h w c) (pf-last-of-begin-bump! (if c (begin (vector-set! w 1 5.0) w) (vector 1.0 2.0 3.0))))
(define (pf-last-of-begin-main) (let* ((n 3) (a (make-vector n 1.0)) (b (vector 1.0 2.0 3.0)))
  (display (pf-last-of-begin-f a 4)) (display " ") (display (vector-ref a 0)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref a 2)) (display " ")
  (display (pf-last-of-begin-g b 5.0)) (display " ") (display (vector-ref b 0)) (display " ") (display (vector-ref b 1)) (display " ") (display (vector-ref b 2)) (display " ")
  (display (pf-last-of-begin-h b #t)) (display " ") (display (pf-last-of-begin-h b #f)) (display " ") (display (vector-ref b 0)) (newline) 0))

;; pf-own-names: a function's own name w beside another function's w
(define (pf-own-names-rename v) (let ((w v)) (vector-set! w 0 9.0) (vector-ref w 1)))
(define (pf-own-names-twice v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* 2.0 (vector-ref v i))))))
(define (pf-own-names-row-sum m i n) (let ((r (vector-ref m i))) (do ((j 0 (+ j 1)) (s 0.0 (+ s (vector-ref r j)))) ((= j n) s))))
(define (pf-own-names-own r n) (let ((m (make-vector n 1.0))) (vector-set! m 0 (vector-ref r 0)) (vector-ref m 0)))
(define (pf-own-names-main) (let* ((n 3) (v (make-vector n 4.0)) (m (make-vector 2 (make-vector n 1.0))))
  (display (pf-own-names-rename v)) (display " ") (display (vector-ref (pf-own-names-twice v n) 0)) (display " ") (display (pf-own-names-row-sum m 1 n)) (display " ") (display (pf-own-names-own v n)) (newline) 0))

;; pf-let-read: a let on the spot that only reads what it is given
(define (pf-let-read-f m a) (* 2.0 (let ((r (vector-ref m 0)) (s 1.0)) (+ s (vector-ref r 1) (vector-ref a 0)))))
(define (pf-let-read-g a) (+ 1.0 (let ((b a) (k 2)) (* (vector-ref b 0) k))))
(define (pf-let-read-h a) (+ 1.0 (let ((b a) (k 2)) (vector-set! b 0 (* 1.0 k)) (vector-ref a 0))))
(define (pf-let-read-main) (let* ((n 3) (v (make-vector n 4.0)) (p (vector 1.0 2.0)) (m (make-vector 2 (make-vector n 1.5))))
  (display (pf-let-read-f m v)) (display " ") (display (pf-let-read-g v)) (display " ") (display (pf-let-read-g p)) (display " ") (display (pf-let-read-h v)) (display " ") (display (pf-let-read-h p)) (display " ") (display (vector-ref v 0)) (newline) 0))

(define (main)
  (display "pf-loop-turns") (newline)
  (pf-loop-turns-main)
  (display "pf-loop-turns-n") (newline)
  (pf-loop-turns-n-main)
  (display "pf-step-writes") (newline)
  (pf-step-writes-main)
  (display "pf-loop-rows") (newline)
  (pf-loop-rows-main)
  (display "pf-inner-name") (newline)
  (pf-inner-name-main)
  (display "pf-inner-choice") (newline)
  (pf-inner-choice-main)
  (display "pf-inner-row") (newline)
  (pf-inner-row-main)
  (display "pf-inner-closure") (newline)
  (pf-inner-closure-main)
  (display "pf-choice-closure") (newline)
  (pf-choice-closure-main)
  (display "pf-closure-sums") (newline)
  (pf-closure-sums-main)
  (display "pf-letrec-value") (newline)
  (pf-letrec-value-main)
  (display "pf-loop-result") (newline)
  (pf-loop-result-main)
  (display "pf-choice-kept") (newline)
  (pf-choice-kept-main)
  (display "pf-choice-argument") (newline)
  (pf-choice-argument-main)
  (display "pf-cond-made") (newline)
  (pf-cond-made-main)
  (display "pf-choice-value") (newline)
  (pf-choice-value-main)
  (display "pf-choice-global-rows") (newline)
  (pf-choice-global-rows-main)
  (display "pf-loop-made") (newline)
  (pf-loop-made-main)
  (display "pf-loop-made-result") (newline)
  (pf-loop-made-result-main)
  (display "pf-loop-best") (newline)
  (pf-loop-best-main)
  (display "pf-loop-each-row") (newline)
  (pf-loop-each-row-main)
  (display "pf-matrices-turn") (newline)
  (pf-matrices-turn-main)
  (display "pf-steps-read") (newline)
  (pf-steps-read-main)
  (display "pf-loop-closures") (newline)
  (pf-loop-closures-main)
  (display "pf-choice-places") (newline)
  (pf-choice-places-main)
  (display "pf-largest-row") (newline)
  (pf-largest-row-main)
  (display "pf-globals-turn") (newline)
  (pf-globals-turn-main)
  (display "pf-same-name") (newline)
  (pf-same-name-main)
  (display "pf-last-of-begin") (newline)
  (pf-last-of-begin-main)
  (display "pf-own-names") (newline)
  (pf-own-names-main)
  (display "pf-let-read") (newline)
  (pf-let-read-main)
  0)
