;; The loops --cuda emits as kernels, without the products: an elementwise
;; map through a function the device calls, a sum reduction, a loop nest
;; whose outer loop is short and whose inner loop is long (the inner one
;; the kernel, with its own reduction), an int array, and a host statement
;; between device ones (the arrays brought back and marked), and the rows
;; of an array of arrays written on the device through a function and
;; read, written and replaced on the host through the array; and, called
;; from (between n), device calls in the middle of expressions, in the
;; parts of a loop, in closures, and around top-level arrays.  Translated
;; plainly and with --cuda (SCM2CPP_CUDA_MIN 64, so the long loops run on
;; the device and the short ones on the host); the oracle runs the same
;; program.
(define (soft x t) (if (> x t) (- x t) (if (< x (- 0.0 t)) (+ x t) 0.0)))

(define (work x y count n k)
  (let ((z (make-vector n 0.0)) (rowsum (make-vector k 0.0)) (s 0.0) (big 0))
    (do ((i 0 (+ i 1))) ((= i n))
      (vector-set! z i (soft (* 2.0 (vector-ref x i)) 0.25)))
    (do ((i 0 (+ i 1))) ((= i n))
      (set! s (+ s (* (vector-ref z i) (vector-ref y i)))))
    ;; rows of y as k blocks of n / k: a short outer loop, a long inner one
    (do ((c 0 (+ c 1))) ((= c k))
      (let ((acc 0.0) (m (quotient n k)))
        (do ((i 0 (+ i 1))) ((= i m))
          (set! acc (+ acc (vector-ref z (+ (* c m) i)))))
        (vector-set! rowsum c acc)))
    ;; a host statement in between
    (vector-set! z 0 (+ (vector-ref z 0) 100.0))
    (do ((i 0 (+ i 1))) ((= i n))
      (vector-set! count i (if (> (vector-ref z i) 0.0) 1 0)))
    (do ((i 0 (+ i 1))) ((= i n))
      (set! big (+ big (vector-ref count i))))
    (display s) (newline)
    (do ((c 0 (+ c 1))) ((= c k)) (display (vector-ref rowsum c)) (display " "))
    (newline)
    (display (vector-ref z 0)) (display " ") (display big) (newline)
    0))

;; Rows as device arrays: each row goes to scale-row!, whose loop is a
;; kernel; the host reads and writes the rows through m in between, so
;; what the host needs of m it needs of every row (a row read through m
;; used to give the values from before the kernel).
(define (scale-row! v n k)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (row-sum v n)
  (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (grand m k n)
  (let ((s 0.0))
    (do ((i 0 (+ i 1))) ((= i k) s)
      (do ((j 0 (+ j 1))) ((= j n)) (set! s (+ s (vector-ref (vector-ref m i) j)))))))
(define (rows n)
  (let ((m (make-vector 4 (make-vector n 0.0)))
        (w (make-vector n 1.0)))
    (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! m i (make-vector n (+ i 1.0))))
    (do ((i 0 (+ i 1))) ((= i 4)) (scale-row! (vector-ref m i) n (+ i 2.0)))
    (display (grand m 4 n)) (newline)
    (vector-set! (vector-ref m 2) 0 100.0)
    (display (row-sum (vector-ref m 2) n)) (newline)
    (scale-row! (vector-ref m 2) n 0.5)
    (let ((r (vector-ref m 2)))
      (display (vector-ref r 0)) (newline)
      (vector-set! r 1 7.0)
      (scale-row! r n 2.0))
    (display (vector-ref (vector-ref m 2) 1)) (newline)
    (vector-set! m 0 (make-vector n 3.0))
    (scale-row! (vector-ref m 0) n 3.0)
    (scale-row! w n 4.0)
    (vector-set! m 1 w)
    (display (grand m 4 n)) (newline)
    0))

;; What the host does between device statements and in the middle of one:
;; every line of (between) was wrong once, or did not compile.
(define bank (make-vector 512 1.0))     ; a top-level array, on the device too
(define (bank-at i) (vector-ref bank i))
(define (deposit! i) (vector-set! bank i (+ 1.0 (vector-ref bank i))))
(define (twice! v n)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (triple! x y n)
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! y i (* 3.0 (vector-ref x i)))))
(define (put! v k x) (vector-set! v k x) x)
(define (step! v n) (twice! v n) (vector-ref v 0))
;; the function's last statement writes on the host
(define (last-writes! v n)
  (twice! v n)
  (if (> n 3) (vector-set! v 1 50.0) (vector-set! v 2 50.0)))
;; the test of a loop and a step read what the body writes on the device
(define (until v n)
  (do ((it 0 (+ it 1)) (z 0.0 (+ z (vector-ref v 2)))) ((or (= it 9) (> (vector-ref v 3) 30.0)) z)
    (twice! v n)))
;; device calls and host reads and writes in one expression
(define (mixed v n)
  (+ (step! v n) (* 0.5 (vector-ref v 1)) (step! v n) (if (> (row-sum v n) 10.0) (put! v 2 7.0) 0.0)))
;; an inner counter called like the outer loop's bound
(define (shade! x y n)
  (do ((i 0 (+ i 1))) ((= i n))
    (let ((s 0.0))
      (do ((n 0 (+ n 1))) ((= n 3)) (set! s (+ s (vector-ref x n))))
      (vector-set! y i (+ s (vector-ref x i))))))
;; arrays with other names than a let's: made for a call, defined inside a
;; function, assigned in a closure, read by a promise, held in a table
(define (sum-of n x) (row-sum (make-vector n x) n))
(define (inner n)
  (define v (make-vector n 5.0))
  (define (at i) (vector-ref v i))
  (twice! v n)
  (at 3))
(define (renewed n)
  (let ((v (make-vector n 1.0)))
    (let ((renew! (lambda (x) (set! v (make-vector n x)))))
      (twice! v n) (renew! 7.0) (twice! v n) (vector-ref v 4))))
(define (promised n)
  (let* ((v (make-vector n 1.5)) (p (delay (begin (twice! v n) (vector-ref v 0)))))
    (vector-set! v 0 10.0)
    (+ (force p) (vector-ref v 0) (vector-ref v 1))))
(define (tabled n)
  (let ((h (make-hash)))
    (hash-set! h 1 (make-vector n 1.5))
    (twice! (hash-ref h 1) n) (put! (hash-ref h 1) 0 9.0) (twice! (hash-ref h 1) n)
    (+ (vector-ref (hash-ref h 1) 0) (vector-ref (hash-ref h 1) 1))))
;; max and min on the device, of numbers and of constants, which come first or last; of a NaN, a NaN
(define (clipped! y x n)
  (do ((i 0 (+ i 1))) ((= i n))
    (vector-set! y i (+ (* 100.0 (max 1.0 (vector-ref x i))) (* 10.0 (min (vector-ref x i) 2.0)) (max (vector-ref x i) (vector-ref y i))))))
(define (largest x n)
  (let ((m 0.5)) (do ((i 0 (+ i 1))) ((= i n) m) (set! m (max m (vector-ref x i))))))
;; in a kernel, the numbers that no digits are written for
(define (unwritten! w v n)
  (do ((i 0 (+ i 1))) ((= i n))
    (vector-set! w i (if (< (vector-ref v i) 1.0) +inf.0 (if (< (vector-ref v i) 2.0) -inf.0 +nan.0)))))
(define (kinds! k w n)
  (do ((i 0 (+ i 1))) ((= i n))
    (vector-set! k i (cond ((eqv? (vector-ref w i) +nan.0) 3) ((= (vector-ref w i) +inf.0) 1) ((> (vector-ref w i) -inf.0) 0) (else 2)))))
(define (least v n)
  (let ((m +inf.0)) (do ((i 0 (+ i 1))) ((= i n) m) (if (< (vector-ref v i) m) (set! m (vector-ref v i))))))
;; a function within one of the same name, in a block with a second y: nvcc wrote the first y as ::g_fn::y
(define (within x0 w)
  (let ((y (* 2.0 x0)))
    (define (g x)
      (let ((q (* x y)))
        (define (g z) (+ z x (vector-ref w 0)))
        (let ((r (+ q (g 0.5))))
          (let ((y (* 0.5 r))) (+ r y)))))
    (+ (g x0) (g 1.0))))
;; modulo by a constant on the device; a let inside a kernel's
;; expression; an array of 64-bit elements
(define (wrap! k n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! k i (modulo (- 0 i) 7))))
(define (squares! w v n)
  (do ((i 0 (+ i 1))) ((= i n))
    (vector-set! w i (+ 1.0 (let ((t (* 2.0 (vector-ref v i)))) (* t t))))))
(int64-elements far)
(define (steps! far n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! far i (* i 10000000))))
;; the values of top-level variables: a loop inside the first runs on the
;; device, the second reads what it left there
(define opened (let ((n 512)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! bank i (+ 2.0 (vector-ref bank i)))) n))
(define opening (vector-ref bank 5))
(define (between n)
  (let ((v (make-vector n 1.0)) (w (make-vector n 0.0)) (k (make-vector n 0)) (far (make-vector n 0)))
    (last-writes! v n) (twice! v n)
    (display (vector-ref v 1)) (display " ") (display (until v n)) (display " ") (display (mixed v n)) (display " ")
    (display (vector-ref v 2)) (newline)
    (vector-set! v 0 1.0) (shade! v w n) (display (vector-ref w 0)) (display " ")
    (triple! w w n) (triple! w v n) (display (vector-ref v 5)) (display " ") (display (vector-ref w 5)) (newline)
    (twice! bank n) (deposit! 3) (twice! bank n) (display (bank-at 3)) (display " ") (display (bank-at 4)) (newline)
    (display (sum-of n 1.0)) (display " ") (display (sum-of n 2.0)) (display " ") (display (inner n)) (display " ")
    (display (renewed n)) (display " ") (display (promised n)) (display " ") (display (tabled n)) (newline)
    (wrap! k n) (squares! w bank n) (steps! far n)
    (display (vector-ref k 1)) (display " ") (display (vector-ref k 7)) (display " ") (display (vector-ref w 5)) (display " ")
    (display (vector-ref far 500)) (display " ") (display opened) (display " ") (display opening) (newline)
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 0.25 (remainder i 13))) (vector-set! w i (* 0.125 (remainder i 19))))
    (vector-set! v 40 +nan.0)
    (clipped! w v n)
    (do ((i 30 (+ i 1))) ((= i 46)) (display (vector-ref w i)) (display " "))
    (vector-set! v 40 9.75) (display (largest v n)) (newline)
    (unwritten! w v n) (kinds! k w n)
    (do ((i 36 (+ i 1))) ((= i 52)) (display (vector-ref k i)) (display " "))
    (display (least v n)) (display " ") (display (within 1.5 (vector 0.25 1.0))) (newline)
    0))

(define (main)
  (rows 512)
  (between 512)
  (let ((n 512) (k 4))
    (let ((x (make-vector n 0.0)) (y (make-vector n 0.0)) (count (make-vector n 0)))
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! x i (- (* 0.0078125 (exact->inexact (remainder (* i 37) 128))) 0.5))
        (vector-set! y i (* 0.25 (exact->inexact (remainder i 8)))))
      (work x y count n k))
    0))
