;; (make-vector n row) evaluates row once: every slot of g is that one
;; vector in Scheme, a copy per slot in C++.  Writing into a row without
;; replacing any shows the difference (Racket prints 5.0, C++ 0), so the
;; translator must warn ("the rows of g come from (make-vector n ..)").
;; Not an oracle case: the outputs differ by design.
(define (main)
  (let ((g (make-vector 3 (make-vector 2 0.0))))
    (vector-set! (vector-ref g 0) 0 5.0)
    (display (vector-ref (vector-ref g 1) 0)) (newline)
    0))
