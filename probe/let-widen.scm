;; A let in expression position whose variable takes both a double and an
;; integer: the relational inference that types such a let used to call
;; its failure value with an argument (rel-util.scm, =<=force) and stop
;; the translator.  DOUBLE-THEN-INT assigns 0 to a double, RESET-AND-ADD
;; resets a partial to 0 and adds doubles, and TRIANGLE nests two for/sum
;; (from the integer 0, over doubles) whose inner range depends on the
;; outer counter, so they are not one sum and stay nested lets.
(define (double-then-int n)
  (let ((tot 0.0))
    (do ((i 0 (+ i 1))) ((= i n))
      (set! tot (+ tot (let ((s 0.5)) (set! s 0) s))))
    tot))
(define (reset-and-add n)
  (let ((tot 0.0))
    (do ((i 0 (+ i 1))) ((= i n))
      (set! tot (+ tot (let ((s 0))
                         (do ((r 0 (+ r 1))) ((>= r 2))
                           (set! s 0)
                           (set! s (+ s 1.5)))
                         s))))
    tot))
(define (triangle m n)
  (let ((tot 0.0))
    (do ((k 0 (+ k 1))) ((= k 3))
      (set! tot (+ tot (for/sum ((r (in-range n)))
                         (for/sum ((c (in-range (+ r 1))))
                           (vector-ref (vector-ref m r) c))))))
    tot))
(define (main)
  (let ((m (make-vector 6 (make-vector 6 0.0))))
    (do ((i 0 (+ i 1))) ((= i 6))
      (let ((row (make-vector 6 0.0)))
        (do ((j 0 (+ j 1))) ((= j 6)) (vector-set! row j (* 0.5 (+ i j))))
        (vector-set! m i row)))
    (display (double-then-int 4)) (newline)
    (display (reset-and-add 4)) (newline)
    (display (triangle m 6)) (newline)
    0))
