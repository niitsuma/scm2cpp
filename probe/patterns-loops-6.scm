;; Small programs, one form each: loops over arrays as numeric code writes them (run under -P omp too): a temporary set outside the loop, products, indirect writes, a running maximum with its index, prefix sums, a named let that leaves early over a parameter, folds that carry their value, a loop that moves its own end, rows written past their end.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pv-argmax
(define (pv-argmax-main) (let* ((n 30000) (x (make-vector n 0)) (best -1) (bi -1))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! x i (modulo (* i 7919) 10007)))
  (do ((i 0 (+ i 1))) ((= i n)) (if (> (vector-ref x i) best) (begin (set! best (vector-ref x i)) (set! bi i))))
  (display best) (display " ") (display bi) (newline)) 0)

;; pv-callee-global-buf
(define pv-callee-global-buf-buf (make-vector 8 0.0))
(define (pv-callee-global-buf-work x) (do ((k 0 (+ k 1))) ((= k 8)) (vector-set! pv-callee-global-buf-buf k (* x (+ k 1)))) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k 8) s) (set! s (+ s (vector-ref pv-callee-global-buf-buf k))))))
(define (pv-callee-global-buf-main) (let* ((n 5000) (out (make-vector n 0.0)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! out i (pv-callee-global-buf-work (* 1.0 i))))
  (display (vector-ref out 4999)) (display " ") (display (vector-ref out 17)) (newline)) 0)

;; pv-carried-fold
;; s = s + s and p = p * p carry the value on; a sum written s last does not
(define (pv-carried-fold-doubled n) (let ((s 1.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s s))) s))
(define (pv-carried-fold-squared n) (let ((p 1.5)) (do ((i 0 (+ i 1))) ((= i n)) (set! p (* p p))) p))
(define (pv-carried-fold-total x n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ (vector-ref x i) s))) s))
(define (pv-carried-fold-main) (let ((x (make-vector 4000 0.5)))
  (display (pv-carried-fold-doubled 10)) (display " ") (display (pv-carried-fold-squared 4)) (display " ")
  (display (pv-carried-fold-total x 4000)) (newline)) 0)

;; pv-col-update
(define (pv-col-update-main) (let* ((n 200) (m (make-vector n (make-vector n 0.0))))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector n (* 1.0 i))))
  (do ((j 1 (+ j 1))) ((= j n)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m i) j (+ (vector-ref (vector-ref m i) j) (vector-ref (vector-ref m i) (- j 1))))))
  (display (vector-ref (vector-ref m 3) (- n 1))) (newline)) 0)

;; pv-count-cond
(define (pv-count-cond-main) (let* ((n 60000) (c 0) (z 0.0))
  (do ((i 0 (+ i 1))) ((= i n)) (if (= 0 (modulo i 3)) (set! c (+ c 1)) (set! z (+ z 0.5))))
  (display c) (display " ") (display z) (newline)) 0)

;; pv-end-moves
;; the loop's own end is an element it writes, a variable it lowers
(define (pv-end-moves-fill! v) (do ((i 0 (+ i 1))) ((= i (vector-ref v 0))) (vector-set! v i 7)))
(define (pv-end-moves-ones v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
(define (pv-end-moves-shrink n) (let ((m n)) (do ((i 0 (+ i 1))) ((>= i m)) (set! m (+ m -1))) m))
(define (pv-end-moves-main) (let ((v (make-vector 1000 1)))
  (vector-set! v 0 900)
  (pv-end-moves-fill! v)
  (display (pv-end-moves-ones v 1000)) (display " ") (display (pv-end-moves-shrink 1000)) (newline)) 0)

;; pv-hist-indirect
(define (pv-hist-indirect-main) (let* ((n 50000) (x (make-vector n 0)) (h (make-vector 7 0)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! x i (modulo (* i 13) 7)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! h (vector-ref x i) (+ 1 (vector-ref h (vector-ref x i)))))
  (display (vector-ref h 0)) (display " ") (display (vector-ref h 6)) (newline)) 0)

;; pv-inner-acc-outer
(define (pv-inner-acc-outer-main) (let* ((n 300) (m (make-vector n (make-vector n 1.0))) (r (make-vector n 0.0)) (tot 0.0))
  (do ((i 0 (+ i 1))) ((= i n)) (let ((row (vector-ref m i))) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! r i (+ (vector-ref r i) (* (vector-ref row j) (+ i 1))))) (set! tot (+ tot (vector-ref r i)))))
  (display tot) (newline)) 0)

;; pv-lambda-in-loop
(define (pv-lambda-in-loop-main) (let* ((n 5000) (out (make-vector n 0)) (k 3))
  (let ((f (lambda (x) (+ (* x k) 1))))
    (do ((i 0 (+ i 1))) ((= i n)) (vector-set! out i (f i))))
  (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref out i)))) (display s) (newline))) 0)

;; pv-long-rows
;; a counter that runs past the row's end writes the next row's elements too
(define (pv-long-rows-fill! a n m len)
  (do ((i 0 (+ i 1))) ((= i n))
    (do ((j 0 (+ j 1))) ((= j m)) (vector-set! a (+ (* i m) j) 0.0))
    (do ((j 0 (+ j 1))) ((= j len)) (vector-set! a (+ (* i m) j) (+ i (* 0.001 j))))))
(define (pv-long-rows-main) (let* ((n 400) (m 5) (a (make-vector (+ (* n m) m) 0.0)) (s 0.0))
  (pv-long-rows-fill! a n m (+ m 3))
  (do ((k 0 (+ k 1))) ((= k (* n m))) (set! s (+ s (* (vector-ref a k) (+ 1 (remainder k 7))))))
  (display s) (newline)) 0)

;; pv-matmul3
(define (pv-matmul3-main) (let* ((n 60) (a (make-vector (* n n) 0.0)) (b (make-vector (* n n) 0.0)) (c (make-vector (* n n) 0.0)))
  (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! a (+ (* i n) j) (* 1.0 (+ i j))) (vector-set! b (+ (* i n) j) (* 1.0 (- i j)))))
  (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k n)) (set! s (+ s (* (vector-ref a (+ (* i n) k)) (vector-ref b (+ (* k n) j)))))) (vector-set! c (+ (* i n) j) s))))
  (display (vector-ref c (+ (* 7 n) 11))) (display " ") (display (vector-ref c (- (* n n) 1))) (newline)) 0)

;; pv-nested-break
(define (pv-nested-break-first-over v n lim) (let loop ((i 0)) (cond ((= i n) -1) ((> (vector-ref v i) lim) i) (else (loop (+ i 1))))))
(define (pv-nested-break-main) (let* ((n 3000) (v (make-vector n 0)) (out (make-vector 50 0)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (modulo (* i 37) 1000)))
  (do ((k 0 (+ k 1))) ((= k 50)) (vector-set! out k (pv-nested-break-first-over v n (* k 19))))
  (display (+ (vector-ref out 0) (vector-ref out 49) (vector-ref out 25))) (newline)) 0)

;; pv-prefix
(define (pv-prefix-main) (let* ((n 40000) (x (make-vector n 1)) (p (make-vector n 0)))
  (vector-set! p 0 (vector-ref x 0))
  (do ((i 1 (+ i 1))) ((= i n)) (vector-set! p i (+ (vector-ref p (- i 1)) (vector-ref x i))))
  (display (vector-ref p (- n 1))) (newline)) 0)

;; pv-stencil-inplace
(define (pv-stencil-inplace-main) (let* ((n 20000) (u (make-vector n 1.0)))
  (vector-set! u 0 0.0)
  (do ((t 0 (+ t 1))) ((= t 3)) (do ((i 1 (+ i 1))) ((= i (- n 1))) (vector-set! u i (* 0.5 (+ (vector-ref u (- i 1)) (vector-ref u (+ i 1)))))))
  (display (vector-ref u 1)) (display " ") (display (vector-ref u 5)) (newline)) 0)

;; pv-tmp-outside
(define (pv-tmp-outside-main) (let ((n 4000) (t 0.0)) (let ((a (make-vector n 1.5)) (b (make-vector n 0.0)))
  (do ((i 0 (+ i 1))) ((= i n)) (set! t (* 2.0 (vector-ref a i))) (vector-set! b i (+ t i)))
  (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref b i)))) (display s) (display " ") (display t) (newline)))) 0)

(define (main)
  (display "pv-argmax") (newline)
  (pv-argmax-main)
  (display "pv-callee-global-buf") (newline)
  (pv-callee-global-buf-main)
  (display "pv-carried-fold") (newline)
  (pv-carried-fold-main)
  (display "pv-col-update") (newline)
  (pv-col-update-main)
  (display "pv-count-cond") (newline)
  (pv-count-cond-main)
  (display "pv-end-moves") (newline)
  (pv-end-moves-main)
  (display "pv-hist-indirect") (newline)
  (pv-hist-indirect-main)
  (display "pv-inner-acc-outer") (newline)
  (pv-inner-acc-outer-main)
  (display "pv-lambda-in-loop") (newline)
  (pv-lambda-in-loop-main)
  (display "pv-long-rows") (newline)
  (pv-long-rows-main)
  (display "pv-matmul3") (newline)
  (pv-matmul3-main)
  (display "pv-nested-break") (newline)
  (pv-nested-break-main)
  (display "pv-prefix") (newline)
  (pv-prefix-main)
  (display "pv-stencil-inplace") (newline)
  (pv-stencil-inplace-main)
  (display "pv-tmp-outside") (newline)
  (pv-tmp-outside-main)
  0)
