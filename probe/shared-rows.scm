;; (make-vector n row) evaluates row once: every slot of g is that one
;; vector in Scheme.  Where the array stays in its function, goes to
;; functions that read and write it, capture it in a closure, hand it on
;; or hand it back, or is made by a function and handed back, the
;; translator declares the rows as shared handles and the outputs agree
;; (probe/patterns-shared.scm).  Here the function g is handed to puts
;; the whole array into a slot of an array of arrays, where it is a
;; copy with rows of its own: Racket prints 5.0 and 2.0, C++ 0 and 0,
;; so the translator must warn ("the rows of g come from (make-vector
;; n ..)").  Not an oracle case: the outputs differ by design.
(define (keep! box g) (vector-set! box 0 g))
(define (main)
  (let* ((g (make-vector 3 (make-vector 2 0.0)))
         (box (make-vector 2 (make-vector 3 (make-vector 2 1.0)))))
    (vector-set! (vector-ref g 0) 0 5.0)
    (keep! box g)
    (vector-set! (vector-ref g 1) 1 2.0)
    (display (vector-ref (vector-ref (vector-ref box 0) 2) 0)) (newline)
    (display (vector-ref (vector-ref (vector-ref box 0) 2) 1)) (newline)
    0))
