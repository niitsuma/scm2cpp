;; A row bound by a let that the body re-points with set!, or captures in
;; a lambda, cannot be a C++ reference; it is rewritten to its index
;; (index-repointed-rows), so that writes through it reach the array as
;; they do in Scheme.  REPOINT-WRITE writes m's row 0, re-points to row 1
;; and writes that; CAPTURE-WRITE writes row 2 from a closure.  Both used
;; to write a copy, and m kept its old values.
(define (repoint-write m)
  (let ((row (vector-ref m 0)))
    (vector-set! row 0 1.5)
    (set! row (vector-ref m 1))
    (vector-set! row 0 2.5)
    (vector-ref row 1)))
(define (capture-write m)
  (let ((row (vector-ref m 2)))
    (let ((f (lambda (k) (vector-set! row k 7.0))))
      (f 1)
      (vector-ref row 1))))
(define (main)
  (let ((m (make-vector 3 (make-vector 2 0.0))))
    (do ((i 0 (+ i 1))) ((= i 3))
      (let ((r (make-vector 2 0.0)))
        (vector-set! r 1 (* 1.0 i))
        (vector-set! m i r)))
    (display (repoint-write m)) (newline)
    (display (vector-ref (vector-ref m 0) 0)) (newline)
    (display (vector-ref (vector-ref m 1) 0)) (newline)
    (display (capture-write m)) (newline)
    (display (vector-ref (vector-ref m 2) 1)) (newline)
    0))
