;; Small programs, one form each: one function called with vectors of several element types (integers, reals, vectors), directly, through other functions and through itself.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; px-chain3
(define (px-chain3-f v i) (* 2 (vector-ref v i)))
(define (px-chain3-g v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (px-chain3-f v i))))))
(define (px-chain3-h v n) (+ (px-chain3-g v n) (px-chain3-f v 0)))
(define (px-chain3-main) (display (px-chain3-h (vector 1 2 3) 3)) (newline) (display (px-chain3-h (vector 0.5 0.25) 2)) (newline) (display (px-chain3-g (vector 10 20) 2)) (newline) 0)

;; px-dot-mixed
(define (px-dot-mixed-dot a b n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (* (vector-ref a i) (vector-ref b i)))))))
(define (px-dot-mixed-main) (let ((x (vector 1 2 3)) (y (vector 4 5 6)) (p (vector 0.5 1.5 2.5)) (q (vector 2.0 2.0 2.0))) (display (px-dot-mixed-dot x y 3)) (newline) (display (px-dot-mixed-dot p q 3)) (newline) (display (px-dot-mixed-dot x p 3)) (newline) (display (px-dot-mixed-dot y x 3)) (newline)) 0)

;; px-fn-value
(define (px-fn-value-total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (px-fn-value-twice f x) (f (f x)))
(define (px-fn-value-main) (let ((a (vector 1 2 3)) (b (vector 1.5 2.5))) (display (px-fn-value-total a 3)) (newline) (display (px-fn-value-total b 2)) (newline) (display (px-fn-value-twice (lambda (x) (+ x (px-fn-value-total a 3))) 1)) (newline)) 0)

;; px-fold-only
(define (px-fold-only-fold2 f z v n) (do ((i 0 (+ i 1)) (a z (f a (vector-ref v i)))) ((= i n) a)))
(define (px-fold-only-main) (let ((v (vector 0.5 1.5)) (k 2)) (display (px-fold-only-fold2 (lambda (a x) (+ a x)) 0 v 2)) (newline) (display (px-fold-only-fold2 (lambda (a x) (+ (* k a) x)) 0 (vector 1 2 3) 3)) (newline)) 0)

;; px-globals-two
(define px-globals-two-gi (vector 3 1 2))
(define px-globals-two-gd (vector 0.5 2.5 1.5))
(define (px-globals-two-maxv v n) (let ((m (vector-ref v 0))) (do ((i 1 (+ i 1))) ((= i n) m) (if (> (vector-ref v i) m) (set! m (vector-ref v i)) #f))))
(define (px-globals-two-main) (display (px-globals-two-maxv px-globals-two-gi 3)) (newline) (display (px-globals-two-maxv px-globals-two-gd 3)) (newline) 0)

;; px-inner-loop
(define (px-inner-loop-count-over v n t) (let loop ((i 0) (c 0)) (if (= i n) c (loop (+ i 1) (if (> (vector-ref v i) t) (+ c 1) c)))))
(define (px-inner-loop-mean v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) (/ s n)) (set! s (+ s (vector-ref v i))))))
(define (px-inner-loop-main) (let ((a (vector 5 1 7 3)) (b (vector 0.5 2.5 1.5))) (display (px-inner-loop-count-over a 4 2)) (display (px-inner-loop-count-over b 3 1)) (newline) (display (px-inner-loop-mean a 4)) (newline) (display (px-inner-loop-mean b 3)) (newline)) 0)

;; px-int-vec-real-read
(define (px-int-vec-real-read-f v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (* 0.5 (vector-ref v i))))) ((= i n) s)))
(define (px-int-vec-real-read-main) (let ((n 4)) (let ((ix (make-vector n 0)) (w (make-vector n 1.5))) (vector-set! ix 1 3) (vector-set! w 3 7.5) (display (px-int-vec-real-read-f ix n)) (newline) (display (vector-ref w (vector-ref ix 1))) (newline) (display (px-int-vec-real-read-f w n)) (newline))) 0)

;; px-mutual
(define (px-mutual-evens v i n) (if (>= i n) 0 (+ (vector-ref v i) (px-mutual-odds v (+ i 1) n))))
(define (px-mutual-odds v i n) (if (>= i n) 0 (- (px-mutual-evens v (+ i 1) n) (vector-ref v i))))
(define (px-mutual-main) (let ((a (vector 1 2 3 4 5)) (b (vector 1.5 2.5 3.5))) (display (px-mutual-evens a 0 5)) (newline) (display (px-mutual-evens b 0 3)) (newline) (display (px-mutual-odds a 0 5)) (newline)) 0)

;; px-nested-rows
(define (px-nested-rows-fill! v n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i x)))
(define (px-nested-rows-main) (let ((a (make-vector 3 0)) (b (make-vector 2 0.0)) (m (vector (make-vector 2 0) (make-vector 2 0)))) (px-nested-rows-fill! a 3 7) (px-nested-rows-fill! b 2 1.5) (px-nested-rows-fill! (vector-ref m 1) 2 9) (display (vector-ref a 2)) (display (vector-ref b 1)) (display (vector-ref (vector-ref m 1) 0)) (display (vector-ref (vector-ref m 0) 0)) (newline)) 0)

;; px-rec-two
(define (px-rec-two-sumr v i n) (if (= i n) 0 (+ (vector-ref v i) (px-rec-two-sumr v (+ i 1) n))))
(define (px-rec-two-main) (display (px-rec-two-sumr (vector 1 2 3) 0 3)) (newline) (display (px-rec-two-sumr (vector 0.5 1.5 2.5 3.5) 0 4)) (newline) 0)

;; px-same-shape-lengths
(define (px-same-shape-lengths-total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (px-same-shape-lengths-main) (display (px-same-shape-lengths-total (vector 1 2 3) 3)) (display (px-same-shape-lengths-total (vector 1 2 3 4 5) 5)) (display (px-same-shape-lengths-total (make-vector 7 2) 7)) (newline) 0)

;; px-scale-write
(define (px-scale-write-scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (px-scale-write-total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (px-scale-write-main) (let ((a (vector 1 2 3)) (b (vector 0.5 0.25 0.125 1.0))) (px-scale-write-scale! a 3 2) (px-scale-write-scale! b 4 2) (display (px-scale-write-total a 3)) (newline) (display (px-scale-write-total b 4)) (newline) (display (vector-ref a 2)) (newline)) 0)

;; px-swap-fn
(define (px-swap-fn-swap! v i j) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t)))
(define (px-swap-fn-rev! v n) (do ((i 0 (+ i 1)) (j (- n 1) (- j 1))) ((>= i j)) (px-swap-fn-swap! v i j)))
(define (px-swap-fn-main) (let ((v (vector 1 2 3 4 5)) (m (vector (vector 1 2) (vector 3 4) (vector 5 6)))) (px-swap-fn-rev! v 5) (px-swap-fn-rev! m 3) (display (vector-ref v 0)) (display (vector-ref v 4)) (display (vector-ref (vector-ref m 0) 1)) (display (vector-ref (vector-ref m 2) 0)) (newline)) 0)

;; px-three-shapes
(define (px-three-shapes-first v) (vector-ref v 0))
(define (px-three-shapes-len2 v) (+ (vector-length v) (vector-length v)))
(define (px-three-shapes-main) (let ((a (vector 4 5 6)) (b (vector 1.25 2.5)) (m (vector (vector 7 8) (vector 9 10)))) (display (px-three-shapes-first a)) (newline) (display (px-three-shapes-first b)) (newline) (display (vector-ref (px-three-shapes-first m) 1)) (newline) (display (px-three-shapes-len2 a)) (display (px-three-shapes-len2 b)) (display (px-three-shapes-len2 m)) (newline)) 0)

;; px-vec-arg-fresh
(define (px-vec-arg-fresh-sum v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (px-vec-arg-fresh-main) (display (px-vec-arg-fresh-sum (vector 1 2 3) 3)) (display (px-vec-arg-fresh-sum (make-vector 4 2.5) 4)) (newline) 0)

(define (main)
  (display "px-chain3") (newline)
  (px-chain3-main)
  (display "px-dot-mixed") (newline)
  (px-dot-mixed-main)
  (display "px-fn-value") (newline)
  (px-fn-value-main)
  (display "px-fold-only") (newline)
  (px-fold-only-main)
  (display "px-globals-two") (newline)
  (px-globals-two-main)
  (display "px-inner-loop") (newline)
  (px-inner-loop-main)
  (display "px-int-vec-real-read") (newline)
  (px-int-vec-real-read-main)
  (display "px-mutual") (newline)
  (px-mutual-main)
  (display "px-nested-rows") (newline)
  (px-nested-rows-main)
  (display "px-rec-two") (newline)
  (px-rec-two-main)
  (display "px-same-shape-lengths") (newline)
  (px-same-shape-lengths-main)
  (display "px-scale-write") (newline)
  (px-scale-write-main)
  (display "px-swap-fn") (newline)
  (px-swap-fn-main)
  (display "px-three-shapes") (newline)
  (px-three-shapes-main)
  (display "px-vec-arg-fresh") (newline)
  (px-vec-arg-fresh-main)
  0)
