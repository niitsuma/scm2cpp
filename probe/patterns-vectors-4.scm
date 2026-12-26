;; Small programs, one form each: (vector-copy v) in every place, and vectors made on the spot for a function that writes them.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pn-argument
(define pn-argument-g (make-vector 5 1.0))
(define (pn-argument-put! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (pn-argument-main) (display (pn-argument-put! (vector-copy pn-argument-g))) (display " ") (display (vector-ref pn-argument-g 0)) (newline) 0)

;; pn-argument-n
(define (pn-argument-n-put! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (pn-argument-n-f n) (let ((a (make-vector n 1.0))) (+ (pn-argument-n-put! (vector-copy a)) (* 10.0 (vector-ref a 0)))))
(define (pn-argument-n-f2 a) (+ (pn-argument-n-put! (vector-copy a)) (* 10.0 (vector-ref a 0))))
(define (pn-argument-n-f3 m) (+ (pn-argument-n-put! (vector-copy (vector-ref m 1))) (* 10.0 (vector-ref (vector-ref m 1) 0))))
(define (pn-argument-n-main) (let* ((n 4) (a (make-vector n 2.0)) (m (make-vector 3 (make-vector n 0.0)))) (vector-set! m 1 (make-vector n 3.0)) (display (pn-argument-n-f 5)) (display " ") (display (pn-argument-n-f2 a)) (display " ") (display (pn-argument-n-f3 m)) (newline) 0))

;; pn-argument-returned
(define (pn-argument-returned-sorted v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) v)
(define (pn-argument-returned-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pn-argument-returned-f a n) (pn-argument-returned-total (pn-argument-returned-sorted (vector-copy a) n) n))
(define (pn-argument-returned-main) (let* ((n 4) (a (make-vector n 2.0)) (b (make-vector 4 0.5))) (display (pn-argument-returned-f a n)) (display " ") (display (pn-argument-returned-total a n)) (display " ") (display (pn-argument-returned-total (pn-argument-returned-sorted (vector-copy b) 4) 4)) (display " ") (display (pn-argument-returned-total b 4)) (newline) 0))

;; pn-argument-closure
(define (pn-argument-closure-swap! v) (let ((t (vector-ref v 0))) (vector-set! v 0 (vector-ref v 1)) (vector-set! v 1 t) 0))
(define (pn-argument-closure-f n) (let ((a (make-vector n 1))) (vector-set! a 1 5) (let ((h (lambda (v) (vector-set! v 0 7) (vector-ref v 1)))) (+ (h (vector-copy a)) (pn-argument-closure-swap! (vector-copy a)) (* 100 (vector-ref a 0))))))
(define (pn-argument-closure-main) (display (pn-argument-closure-f 3)) (newline) 0)

;; pn-everywhere
(define (pn-everywhere-put! v) (vector-set! v 0 9.0) (vector-ref v 0))
(define (pn-everywhere-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define pn-everywhere-g (make-vector 4 1.0))
(define (pn-everywhere-f a b n) (+ (pn-everywhere-put! (if (> n 3) (vector-copy a) b)) (* 10.0 (pn-everywhere-total a n)) (* 100.0 (pn-everywhere-total b n))))
(define (pn-everywhere-f2 a b n) (+ (pn-everywhere-put! (if (> n 9) a (vector-copy b))) (* 10.0 (pn-everywhere-total a n)) (* 100.0 (pn-everywhere-total b n))))
(define (pn-everywhere-f3 n) (let ((h (vector-copy pn-everywhere-g))) (vector-set! h 1 3.0) (+ (pn-everywhere-total h n) (* 10.0 (pn-everywhere-total pn-everywhere-g n)))))
(define (pn-everywhere-f4 m n) (let ((k (vector-copy (vector-ref m 1)))) (vector-set! k 1 3.0) (+ (pn-everywhere-total k n) (* 10.0 (pn-everywhere-total (vector-ref m 1) n)) (pn-everywhere-put! (vector-copy (vector-ref m 1))) (* 100.0 (pn-everywhere-total (vector-ref m 1) n)))))
(define (pn-everywhere-f5 a n) (let loop ((i 0) (v (vector-copy a))) (if (< i n) (begin (vector-set! v i 0.5) (loop (+ i 1) v)) (+ (pn-everywhere-total v n) (* 10.0 (pn-everywhere-total a n))))))
(define (pn-everywhere-f6 a n) (do ((i 0 (+ i 1)) (v (vector-copy a))) ((= i n) (+ (pn-everywhere-total v n) (* 10.0 (pn-everywhere-total a n)))) (vector-set! v i 0.25)))
(define (pn-everywhere-f7 a n) (let ((h (lambda (v) (vector-set! v 0 7.0) (pn-everywhere-total v n)))) (+ (h (vector-copy a)) (h (vector-copy pn-everywhere-g)) (* 10.0 (pn-everywhere-total a n)) (* 100.0 (pn-everywhere-total pn-everywhere-g n)))))
(define (pn-everywhere-main) (let* ((n 4) (a (make-vector n 2.0)) (b (make-vector n 0.5)) (m (make-vector 3 (make-vector n 0.0)))) (vector-set! m 1 (make-vector n 3.0))
 (display (pn-everywhere-f a b n)) (display " ") (display (pn-everywhere-f2 a b n)) (display " ") (display (pn-everywhere-f3 n)) (display " ") (display (pn-everywhere-f4 m n)) (display " ") (display (pn-everywhere-f5 a n)) (display " ") (display (pn-everywhere-f6 a n)) (display " ") (display (pn-everywhere-f7 a n)) (display " ") (display (pn-everywhere-total a n)) (display " ") (display (pn-everywhere-total b n)) (newline) 0))

;; pn-shared-rows
(define (pn-shared-rows-put! v) (vector-set! v 0 9) (vector-ref v 0))
(define (pn-shared-rows-f n) (let* ((r (make-vector n 1)) (m (vector r r))) (vector-set! r 1 5) (+ (pn-shared-rows-put! (vector-copy r)) (* 10 (vector-ref r 0)) (* 100 (vector-ref (vector-ref m 1) 1)) (pn-shared-rows-put! (vector-copy (vector-ref m 0))) (* 1000 (vector-ref (vector-ref m 1) 0)))))
(define (pn-shared-rows-g n) (let* ((m (make-vector 3 (make-vector n 1)))) (vector-set! (vector-ref m 0) 0 4) (+ (vector-ref (vector-ref m 1) 0) (let ((c (vector-copy (vector-ref m 1)))) (vector-set! c 0 7) (+ (* 10 (vector-ref c 0)) (* 100 (vector-ref (vector-ref m 2) 0)))) (pn-shared-rows-put! (vector-copy (vector-ref m 2))) (* 1000 (vector-ref (vector-ref m 2) 0)))))
(define (pn-shared-rows-bools n) (let ((b (make-vector n #f))) (vector-set! b 1 #t) (let ((c (vector-copy b))) (vector-set! c 1 #f) (if (vector-ref b 1) (if (vector-ref c 1) 1 2) 3))))
(define (pn-shared-rows-main) (display (pn-shared-rows-f 3)) (display " ") (display (pn-shared-rows-g 3)) (display " ") (display (pn-shared-rows-bools 4)) (newline) 0)

;; pn-named-let
(define (pn-named-let-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pn-named-let-f5 a n) (let loop ((i 0) (v (vector-copy a))) (if (< i n) (begin (vector-set! v i 0.5) (loop (+ i 1) v)) (+ (pn-named-let-total v n) (* 10.0 (pn-named-let-total a n))))))
(define (pn-named-let-f8 n) (let ((a (make-vector n 2.0))) (let loop ((i 0) (v (vector-copy a))) (if (< i n) (begin (vector-set! v i 0.5) (loop (+ i 1) v)) (+ (pn-named-let-total v n) (* 10.0 (pn-named-let-total a n)))))))
(define (pn-named-let-f9 n) (let loop ((i 0) (v (make-vector n 2.0))) (if (< i n) (begin (vector-set! v i 0.5) (loop (+ i 1) v)) (pn-named-let-total v n))))
(define (pn-named-let-main) (let* ((n 4) (a (make-vector n 2.0))) (display (pn-named-let-f5 a n)) (display " ") (display (pn-named-let-f8 n)) (display " ") (display (pn-named-let-f9 n)) (newline) 0))

;; pn-made-for-loop
(define (pn-made-for-loop-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pn-made-for-loop-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ x (* 0.5 i)))) v))
(define (pn-made-for-loop-f1 n) (let loop ((i 0) (v (pn-made-for-loop-ramp n 1.0))) (if (< i n) (begin (vector-set! v i (* 2.0 (vector-ref v i))) (loop (+ i 1) v)) (pn-made-for-loop-total v n))))
(define (pn-made-for-loop-f2 n) (let loop ((i 0) (v (pn-made-for-loop-ramp n 1.0))) (if (< i n) (+ (vector-ref v i) (loop (+ i 1) v)) (pn-made-for-loop-total v n))))
(define (pn-made-for-loop-f3 n) (let loop ((i 0) (v (vector 1.0 2.0 3.0))) (if (< i 3) (begin (vector-set! v i (+ 1.0 (vector-ref v i))) (loop (+ i 1) v)) (pn-made-for-loop-total v 3))))
(define (pn-made-for-loop-f4 n) (let loop ((i 0) (v (if (> n 3) (pn-made-for-loop-ramp n 1.0) (pn-made-for-loop-ramp n 2.0)))) (if (< i n) (begin (vector-set! v i (* 2.0 (vector-ref v i))) (loop (+ i 1) v)) (pn-made-for-loop-total v n))))
(define (pn-made-for-loop-main) (let* ((n 4)) (display (pn-made-for-loop-f1 n)) (display " ") (display (pn-made-for-loop-f2 n)) (display " ") (display (pn-made-for-loop-f3 n)) (display " ") (display (pn-made-for-loop-f4 n)) (newline) 0))

;; pn-made-by-test
(define (pn-made-by-test-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ x (* 0.5 i)))) v))
(define (pn-made-by-test-put! v) (vector-set! v 0 9.0) (+ (vector-ref v 0) (vector-ref v 1)))
(define (pn-made-by-test-get v) (+ (vector-ref v 0) (vector-ref v 1)))
(define (pn-made-by-test-f n) (pn-made-by-test-put! (if (> n 3) (pn-made-by-test-ramp n 1.0) (pn-made-by-test-ramp n 2.0))))
(define (pn-made-by-test-f1 n) (pn-made-by-test-get (if (> n 3) (pn-made-by-test-ramp n 1.0) (pn-made-by-test-ramp n 2.0))))
(define (pn-made-by-test-f2 n) (pn-made-by-test-put! (cond ((> n 5) (pn-made-by-test-ramp n 1.0)) ((> n 3) (make-vector n 2.0)) (else (pn-made-by-test-ramp n 3.0)))))
(define (pn-made-by-test-f3 n) (pn-made-by-test-put! (begin (set! n (+ n 1)) (pn-made-by-test-ramp n 1.0))))
(define (pn-made-by-test-f4 n) (pn-made-by-test-get (cond ((> n 5) (pn-made-by-test-ramp n 1.0)) ((> n 3) (make-vector n 2.0)) (else (pn-made-by-test-ramp n 3.0)))))
(define (pn-made-by-test-main) (let* ((n 4)) (display (pn-made-by-test-f n)) (display " ") (display (pn-made-by-test-f1 n)) (display " ") (display (pn-made-by-test-f2 n)) (display " ") (display (pn-made-by-test-f3 n)) (display " ") (display (pn-made-by-test-f4 n)) (newline) 0))

(define (main)
  (display "pn-argument") (newline)
  (pn-argument-main)
  (display "pn-argument-n") (newline)
  (pn-argument-n-main)
  (display "pn-argument-returned") (newline)
  (pn-argument-returned-main)
  (display "pn-argument-closure") (newline)
  (pn-argument-closure-main)
  (display "pn-everywhere") (newline)
  (pn-everywhere-main)
  (display "pn-shared-rows") (newline)
  (pn-shared-rows-main)
  (display "pn-named-let") (newline)
  (pn-named-let-main)
  (display "pn-made-for-loop") (newline)
  (pn-made-for-loop-main)
  (display "pn-made-by-test") (newline)
  (pn-made-by-test-main)
  0)
