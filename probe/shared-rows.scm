;; (make-vector n row) evaluates row once: every slot of g is that one
;; vector in Scheme.  Where the array stays in its function, or goes to
;; functions that read and write it, capture it in a closure and hand
;; it on, the translator declares the rows as shared handles and the
;; outputs agree (probe/patterns-shared.scm).  Here the function g is
;; handed to returns it, and what comes back is an array of rows of
;; their own: the rows are copies, Racket prints 5.0 and C++ 0, so the
;; translator must warn ("the rows of g come from (make-vector n ..)").
;; Not an oracle case: the outputs differ by design.
(define (corner g) (vector-set! (vector-ref g 2) 1 1.0) g)
(define (main)
  (let ((g (make-vector 3 (make-vector 2 0.0))))
    (vector-set! (vector-ref g 0) 0 5.0)
    (display (vector-ref (vector-ref (corner g) 1) 0)) (newline)
    0))
