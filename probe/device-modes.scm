;; One program for the three device back ends, built for the host:
;; -P gpu (OpenMP target, run with OMP_TARGET_OFFLOAD=DISABLED), -P acc
;; (OpenACC, ACC_DEVICE_TYPE=host) and -P thrust (the host system of
;; Thrust).  A sum and a running sum, which -P thrust writes as
;; thrust::reduce and thrust::inclusive_scan, over the loop's own count
;; and from the accumulator's value; a loop that writes each element; the
;; same functions called with an integer and a real vector; arrays of a
;; fixed length that stay in their function and ones handed to a function.
(define (total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (psum! v sv n start)
  (let ((acc start))
    (do ((i 0 (+ i 1))) ((= i n) acc) (set! acc (+ acc (vector-ref v i))) (vector-set! sv i acc))))
(define (run n)
  (let ((a (make-vector n 1)) (b (make-vector n 0.5)))
    (scale! a n 3) (scale! b n 0.5)
    (display (total a n)) (newline)
    (display (total b (- n 1000))) (newline))
  0)
(define (local-arrays)
  (let ((v (make-vector 1000 2)) (sv (make-vector 1000 0)) (acc 0) (s 0))
    (do ((i 0 (+ i 1))) ((= i 1000)) (set! acc (+ acc (vector-ref v i))) (vector-set! sv i acc))
    (do ((i 0 (+ i 1))) ((= i 500)) (set! s (+ s (vector-ref sv i))))
    (display acc) (newline)
    (display s) (newline)
    (display (vector-ref sv 999)) (newline)
    0))
(define (main)
  (run 2000)
  (local-arrays)
  (let ((v (make-vector 8 1.5)) (sv (make-vector 8 0.0)))
    (display (psum! v sv 6 10.0)) (newline)
    (display (vector-ref sv 0)) (newline)
    (display (vector-ref sv 5)) (newline)
    (display (vector-ref sv 7)) (newline))
  0)
