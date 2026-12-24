;; (make-vector n row) evaluates row once: every slot of g is that one
;; vector in Scheme.  Where the array stays in its function the
;; translator declares the rows as shared handles and the outputs agree
;; (probe/patterns-shared.scm).  Here g is handed whole to a function,
;; whose parameter is an array of rows of their own: the rows are
;; copies, Racket prints 5.0 and C++ 0, so the translator must warn
;; ("the rows of g come from (make-vector n ..)").
;; Not an oracle case: the outputs differ by design.
(define (corner g) (vector-ref (vector-ref g 1) 0))
(define (main)
  (let ((g (make-vector 3 (make-vector 2 0.0))))
    (vector-set! (vector-ref g 0) 0 5.0)
    (display (corner g)) (newline)
    0))
