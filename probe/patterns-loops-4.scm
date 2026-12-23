;; Small programs, one form each: rows and columns of matrices, strides, reductions, writes through calls (run under -P omp too).
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pd-p-callback-state
(define (pd-p-callback-state-each n g) (do ((i 0 (+ i 1))) ((= i n)) (g i)))
(define (pd-p-callback-state-main) (let ((s 0)) (pd-p-callback-state-each 1000 (lambda (i) (set! s (+ (* 3 (modulo s 1001)) i)))) (display s) (newline)) 0)

;; pd-p-callee-prev
(define (pd-p-callee-prev-upd! v i) (vector-set! v i (+ (vector-ref v i) (vector-ref v (- i 1)))))
(define (pd-p-callee-prev-f v n) (do ((i 1 (+ i 1))) ((= i n)) (pd-p-callee-prev-upd! v i)))
(define (pd-p-callee-prev-main) (let ((v (make-vector 1000 1))) (pd-p-callee-prev-f v 1000) (display (vector-ref v 999)) (newline) (display (vector-ref v 500)) (newline)) 0)

;; pd-p-callee-shift
(define (pd-p-callee-shift-put! v i x) (vector-set! v (+ i 1) x))
(define (pd-p-callee-shift-f v n) (do ((i 0 (+ i 1))) ((= i n)) (pd-p-callee-shift-put! v i (+ 1 (vector-ref v i)))))
(define (pd-p-callee-shift-main) (let ((v (make-vector 1001 0))) (pd-p-callee-shift-f v 1000) (display (vector-ref v 1000)) (newline)) 0)

;; pd-p-compress
(define (pd-p-compress-f v w n) (let ((k 0)) (do ((i 0 (+ i 1))) ((= i n) k) (if (even? (vector-ref v i)) (begin (vector-set! w k (vector-ref v i)) (set! k (+ k 1)))))))
(define (pd-p-compress-main) (let ((v (make-vector 1000 0)) (w (make-vector 1000 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! v i (modulo (* i 7) 101))) (let ((k (pd-p-compress-f v w 1000))) (do ((i 0 (+ i 1))) ((= i k)) (set! s (+ s (* i (vector-ref w i))))) (display k) (newline) (display s) (newline))) 0)

;; pd-p-flat-n
(define (pd-p-flat-n-f v n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((> j n)) (vector-set! v (+ (* i n) j) (+ (* 100 i) j)))))
(define (pd-p-flat-n-main) (let ((v (make-vector 10101 0)) (s 0)) (pd-p-flat-n-f v 100) (do ((i 0 (+ i 1))) ((= i 10001)) (set! s (+ s (* (modulo i 7) (vector-ref v i))))) (display s) (newline)) 0)

;; pd-p-flat-overlap
(define (pd-p-flat-overlap-f v n m) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j m)) (vector-set! v (+ (* i 3) j) (+ (* 100 i) j)))))
(define (pd-p-flat-overlap-main) (let ((v (make-vector 4000 0)) (s 0)) (pd-p-flat-overlap-f v 1000 9) (do ((i 0 (+ i 1))) ((= i 3008)) (set! s (+ s (* (modulo i 7) (vector-ref v i))))) (display s) (newline)) 0)

;; pd-p-float-sum-int-start
(define (pd-p-float-sum-int-start-f n) (let ((s 0)) (do ((i 1 (+ i 1))) ((> i n) s) (set! s (+ s (/ 1.0 i))))))
(define (pd-p-float-sum-int-start-main) (display (pd-p-float-sum-int-start-f 1000)) (newline) 0)

;; pd-p-global-vec-callee
(define pd-p-global-vec-callee-tab (make-vector 1001 1))
(define (pd-p-global-vec-callee-step! i) (vector-set! pd-p-global-vec-callee-tab i (modulo (+ (vector-ref pd-p-global-vec-callee-tab i) (* 2 (vector-ref pd-p-global-vec-callee-tab (- i 1)))) 997)))
(define (pd-p-global-vec-callee-run n) (do ((i 1 (+ i 1))) ((= i n)) (pd-p-global-vec-callee-step! i)))
(define (pd-p-global-vec-callee-main) (pd-p-global-vec-callee-run 1000) (display (vector-ref pd-p-global-vec-callee-tab 999)) (newline) 0)

;; pd-p-hist
(define (pd-p-hist-f v h n) (do ((i 0 (+ i 1))) ((= i n)) (let ((k (vector-ref v i))) (vector-set! h k (+ 1 (vector-ref h k))))))
(define (pd-p-hist-main) (let ((v (make-vector 5000 0)) (h (make-vector 7 0))) (do ((i 0 (+ i 1))) ((= i 5000)) (vector-set! v i (modulo (* i i) 7))) (pd-p-hist-f v h 5000) (display (vector-ref h 0)) (newline) (display (vector-ref h 2)) (newline) (display (vector-ref h 4)) (newline)) 0)

;; pd-p-inner-break
(define (pd-p-inner-break-f v n x) (do ((i 0 (+ i 1))) ((or (= i n) (= (vector-ref v i) x)) i)))
(define (pd-p-inner-break-main) (let ((v (make-vector 1000 0))) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! v i (modulo (* i 7) 101))) (display (pd-p-inner-break-f v 1000 100)) (newline) (display (pd-p-inner-break-f v 1000 200)) (newline)) 0)

;; pd-p-last-value
(define (pd-p-last-value-f v n) (let ((last 0) (cnt 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! last (* 2 (vector-ref v i))) (if (odd? last) (set! cnt (+ cnt 1)))) (+ last cnt)))
(define (pd-p-last-value-main) (let ((v (make-vector 1000 0))) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! v i (modulo (* i 7) 101))) (display (pd-p-last-value-f v 1000)) (newline)) 0)

;; pd-p-let-index
(define (pd-p-let-index-f v n) (do ((i 0 (+ i 1))) ((= i n)) (let* ((j (- n i 1)) (k (+ j 1))) (vector-set! v j (+ 1 (vector-ref v k))))))
(define (pd-p-let-index-main) (let ((v (make-vector 1001 0))) (pd-p-let-index-f v 1000) (display (vector-ref v 0)) (newline)) 0)

;; pd-p-min-index
(define (pd-p-min-index-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (min i 500) i)))
(define (pd-p-min-index-main) (let ((v (make-vector 1000 0))) (pd-p-min-index-f v 1000) (display (vector-ref v 500)) (newline) (display (vector-ref v 499)) (newline)) 0)

;; pd-p-red-and
(define (pd-p-red-and-f v n) (let ((ok #t) (any #f)) (do ((i 0 (+ i 1))) ((= i n)) (set! ok (and ok (> (vector-ref v i) 0))) (set! any (or any (= (vector-ref v i) 500)))) (+ (if ok 1 0) (if any 10 0))))
(define (pd-p-red-and-main) (let ((v (make-vector 1000 0))) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! v i (+ i 1))) (display (pd-p-red-and-f v 1000)) (newline) (vector-set! v 700 0) (display (pd-p-red-and-f v 1000)) (newline)) 0)

;; pd-p-red-max
(define (pd-p-red-max-f v n) (let ((b -1.0) (c 1e9)) (do ((i 0 (+ i 1))) ((= i n)) (set! b (max b (vector-ref v i))) (if (< (vector-ref v i) c) (set! c (vector-ref v i)))) (+ b (* 1000 c))))
(define (pd-p-red-max-main) (let ((v (make-vector 1000 0.0))) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! v i (* 0.5 (+ 3 (modulo (* i 37) 1009))))) (display (pd-p-red-max-f v 1000)) (newline)) 0)

;; pd-p-red-prod-mod
(define (pd-p-red-prod-mod-f n) (let ((r 1)) (do ((i 1 (+ i 1))) ((> i n) r) (set! r (modulo (* r i) 10007)))))
(define (pd-p-red-prod-mod-main) (display (pd-p-red-prod-mod-f 1000)) (newline) 0)

;; pd-p-red-sub
(define (pd-p-red-sub-f v n) (let ((r 100)) (do ((i 0 (+ i 1))) ((= i n) r) (set! r (- (vector-ref v i) r)))))
(define (pd-p-red-sub-main) (let ((v (make-vector 999 0))) (do ((i 0 (+ i 1))) ((= i 999)) (vector-set! v i (* i (modulo i 5)))) (display (pd-p-red-sub-f v 999)) (newline)) 0)

;; pd-p-stride-overlap
(define (pd-p-stride-overlap-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (* 2 i) (+ 1 (vector-ref v i)))))
(define (pd-p-stride-overlap-main) (let ((v (make-vector 4000 1)) (s 0)) (pd-p-stride-overlap-f v 2000) (do ((i 0 (+ i 1))) ((= i 4000)) (set! s (+ s (* (modulo i 13) (vector-ref v i))))) (display s) (newline)) 0)

;; pd-p-stride2
(define (pd-p-stride2-f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v (* 2 i) (+ i 1)) (vector-set! v (+ (* 2 i) 1) (- i))))
(define (pd-p-stride2-main) (let ((v (make-vector 2000 0)) (s 0)) (pd-p-stride2-f v 1000) (do ((i 0 (+ i 1))) ((= i 2000)) (set! s (+ s (* (modulo i 13) (vector-ref v i))))) (display s) (newline)) 0)

;; pd-p-sym-write
(define (pd-p-sym-write-f m n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref m j) i (+ (* 3 i) (vector-ref (vector-ref m i) j))))))
(define (pd-p-sym-write-mk n) (let ((m (make-vector n (make-vector n 0)))) (do ((i 0 (+ i 1))) ((= i n) m) (vector-set! m i (make-vector n i)))))
(define (pd-p-sym-write-main) (let ((m (pd-p-sym-write-mk 60)) (s 0)) (pd-p-sym-write-f m 60) (do ((i 0 (+ i 1))) ((= i 60)) (do ((j 0 (+ j 1))) ((= j 60)) (set! s (+ s (* (modulo (+ i (* 3 j)) 11) (vector-ref (vector-ref m i) j)))))) (display s) (newline)) 0)

;; pd-p-two-counters
(define (pd-p-two-counters-f v w n) (do ((i 0 (+ i 1)) (k 0 (+ k 2))) ((= i n)) (vector-set! w i (vector-ref v k))))
(define (pd-p-two-counters-main) (let ((v (make-vector 2000 0)) (w (make-vector 1000 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 2000)) (vector-set! v i (* i 3))) (pd-p-two-counters-f v w 1000) (do ((i 0 (+ i 1))) ((= i 1000)) (set! s (+ s (* (modulo i 9) (vector-ref w i))))) (display s) (newline)) 0)

;; pd-p-3d
(define (pd-p-3d-f a n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (do ((k 0 (+ k 1))) ((= k n)) (vector-set! (vector-ref (vector-ref a j) i) k (+ 1 (vector-ref (vector-ref (vector-ref a j) (- i 1)) k)))))))
(define (pd-p-3d-mk n) (let ((m (make-vector n (make-vector n (make-vector n 0))))) (do ((i 0 (+ i 1))) ((= i n) m) (let ((r (make-vector n (make-vector n 0)))) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! r j (make-vector n (+ (* 10 i) j)))) (vector-set! m i r)))))
(define (pd-p-3d-main) (let ((m (pd-p-3d-mk 20))) (pd-p-3d-f m 20) (display (vector-ref (vector-ref (vector-ref m 3) 19) 4)) (newline)) 0)

;; pd-p-col-diag
(define (pd-p-col-diag-f m n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 1 (+ j 1))) ((= j n)) (vector-set! (vector-ref m j) i (+ 1 (vector-ref (vector-ref m i) j))))))
(define (pd-p-col-diag-main) (let ((m (make-vector 60 (make-vector 60 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 60)) (vector-set! m i (make-vector 60 i))) (pd-p-col-diag-f m 60) (do ((i 0 (+ i 1))) ((= i 60)) (set! s (+ s (* i (vector-ref (vector-ref m i) (- 59 i)))))) (display s) (newline)) 0)

;; pd-p-col-prev
(define (pd-p-col-prev-f m n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref m j) i (+ 1 (vector-ref (vector-ref m j) (- i 1)))))))
(define (pd-p-col-prev-main) (let ((m (make-vector 60 (make-vector 60 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 60)) (vector-set! m i (make-vector 60 i))) (pd-p-col-prev-f m 60) (do ((i 0 (+ i 1))) ((= i 60)) (set! s (+ s (* i (vector-ref (vector-ref m i) 59))))) (display s) (newline)) 0)

;; pd-p-flat-sym
(define (pd-p-flat-sym-f a n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! a (+ (* j n) i) (+ i (vector-ref a (+ (* i n) j)))))))
(define (pd-p-flat-sym-main) (let ((a (make-vector 2500 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 2500)) (vector-set! a i i)) (pd-p-flat-sym-f a 50) (do ((i 0 (+ i 1))) ((= i 2500)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pd-p-flat-upper
(define (pd-p-flat-upper-f a n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j (+ i 1) (+ j 1))) ((= j n)) (vector-set! a (+ (* j n) i) (vector-ref a (+ (* i n) j))))))
(define (pd-p-flat-upper-main) (let ((a (make-vector 2500 0)) (s 0)) (do ((i 0 (+ i 1))) ((= i 2500)) (vector-set! a i i)) (pd-p-flat-upper-f a 50) (do ((i 0 (+ i 1))) ((= i 2500)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pd-p-lu
(define (pd-p-lu-f a n) (do ((k 0 (+ k 1))) ((= k n)) (do ((i (+ k 1) (+ i 1))) ((= i n)) (let ((c (/ (vector-ref a (+ (* i n) k)) (vector-ref a (+ (* k n) k))))) (vector-set! a (+ (* i n) k) c) (do ((j (+ k 1) (+ j 1))) ((= j n)) (vector-set! a (+ (* i n) j) (- (vector-ref a (+ (* i n) j)) (* c (vector-ref a (+ (* k n) j))))))))))
(define (pd-p-lu-main) (let* ((n 30) (a (make-vector 900 0.0)) (p 1.0)) (do ((i 0 (+ i 1))) ((= i 900)) (vector-set! a i (* 0.1 (modulo (* i 37) 11)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a (+ (* i n) i) 40.0)) (pd-p-lu-f a n) (do ((i 0 (+ i 1))) ((= i n)) (set! p (* p (/ (vector-ref a (+ (* i n) i)) 40.0)))) (display p) (newline)) 0)

;; pd-p-neg-stride
(define (pd-p-neg-stride-f a n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a (* i i) (+ i (vector-ref a i)))))
(define (pd-p-neg-stride-main) (let ((a (make-vector 10000 1)) (s 0)) (pd-p-neg-stride-f a 100) (do ((i 0 (+ i 1))) ((= i 10000)) (set! s (+ s (* (modulo i 7) (vector-ref a i))))) (display s) (newline)) 0)

;; pd-p-row-other
(define (pd-p-row-other-f m n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m 0) i (+ i (vector-ref (vector-ref m (modulo i 2)) (quotient i 2))))))
(define (pd-p-row-other-main) (let ((m (make-vector 2 (make-vector 1000 0))) (s 0)) (vector-set! m 0 (make-vector 1000 1)) (vector-set! m 1 (make-vector 1000 2)) (pd-p-row-other-f m 1000) (do ((i 0 (+ i 1))) ((= i 1000)) (set! s (+ s (* (modulo i 7) (vector-ref (vector-ref m 0) i))))) (display s) (newline)) 0)

;; pd-p-transpose
(define (pd-p-transpose-f m n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j (+ i 1) (+ j 1))) ((= j n)) (let ((t (vector-ref (vector-ref m i) j))) (vector-set! (vector-ref m i) j (vector-ref (vector-ref m j) i)) (vector-set! (vector-ref m j) i t)))))
(define (pd-p-transpose-mk n) (let ((m (make-vector n (make-vector n 0)))) (do ((i 0 (+ i 1))) ((= i n) m) (let ((r (make-vector n 0))) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! r j (+ (* 100 i) j))) (vector-set! m i r)))))
(define (pd-p-transpose-main) (let ((m (pd-p-transpose-mk 60)) (s 0)) (pd-p-transpose-f m 60) (do ((i 0 (+ i 1))) ((= i 60)) (do ((j 0 (+ j 1))) ((= j 60)) (set! s (+ s (* (modulo (+ i (* 3 j)) 11) (vector-ref (vector-ref m i) j)))))) (display s) (newline)) 0)

;; pd-p-warshall
(define (pd-p-warshall-f d n) (do ((k 0 (+ k 1))) ((= k n)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (let ((t (+ (vector-ref (vector-ref d i) k) (vector-ref (vector-ref d k) j)))) (if (< t (vector-ref (vector-ref d i) j)) (vector-set! (vector-ref d i) j t)))))))
(define (pd-p-warshall-main) (let ((d (make-vector 40 (make-vector 40 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 40)) (let ((r (make-vector 40 0))) (do ((j 0 (+ j 1))) ((= j 40)) (vector-set! r j (+ 1 (modulo (* (+ i 3) (+ j 7) 31) 97)))) (vector-set! d i r))) (pd-p-warshall-f d 40) (do ((i 0 (+ i 1))) ((= i 40)) (do ((j 0 (+ j 1))) ((= j 40)) (set! s (+ s (* (+ i 1) (vector-ref (vector-ref d i) j)))))) (display s) (newline)) 0)

;; pd-p-col-let
(define (pd-p-col-let-f m n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (let ((r (vector-ref m j))) (vector-set! r i (+ 1 (vector-ref r (- i 1))))))))
(define (pd-p-col-let-main) (let ((m (make-vector 60 (make-vector 60 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 60)) (vector-set! m i (make-vector 60 i))) (pd-p-col-let-f m 60) (do ((i 0 (+ i 1))) ((= i 60)) (set! s (+ s (* i (vector-ref (vector-ref m i) 59))))) (display s) (newline)) 0)

;; pd-p-col-ok
(define (pd-p-col-ok-f m w n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref m j) i (+ (* 2 (vector-ref (vector-ref m j) i)) (vector-ref (vector-ref w i) j))))))
(define (pd-p-col-ok-mk n) (let ((m (make-vector n (make-vector n 0)))) (do ((i 0 (+ i 1))) ((= i n) m) (vector-set! m i (make-vector n i)))))
(define (pd-p-col-ok-main) (let ((m (pd-p-col-ok-mk 60)) (w (pd-p-col-ok-mk 60)) (s 0)) (pd-p-col-ok-f m w 60) (do ((i 0 (+ i 1))) ((= i 60)) (do ((j 0 (+ j 1))) ((= j 60)) (set! s (+ s (* (modulo (+ i (* 3 j)) 11) (vector-ref (vector-ref m i) j)))))) (display s) (newline)) 0)

;; pd-p-prev-row
(define (pd-p-prev-row-f m n k) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j k)) (vector-set! (vector-ref m i) j (+ (vector-ref (vector-ref m (- i 1)) j) (vector-ref (vector-ref m i) j))))) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 1 (+ j 1))) ((= j k)) (vector-set! (vector-ref m i) j (+ (vector-ref (vector-ref m i) (- j 1)) (vector-ref (vector-ref m i) j))))))
(define (pd-p-prev-row-main) (let ((m (make-vector 5 (make-vector 3000 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 5)) (let ((r (make-vector 3000 0))) (do ((j 0 (+ j 1))) ((= j 3000)) (vector-set! r j (modulo (+ i (* 7 j)) 5))) (vector-set! m i r))) (pd-p-prev-row-f m 5 3000) (do ((j 0 (+ j 1))) ((= j 3000)) (set! s (+ s (* (modulo j 7) (vector-ref (vector-ref m 4) j))))) (display s) (newline)) 0)

;; pd-p-rangefold-wide
(define (pd-p-rangefold-wide-box m nr nc w) (let ((best 0)) (do ((i 0 (+ i 1))) ((> (+ i w) nr) best) (do ((j 0 (+ j 1))) ((> (+ j w) nc)) (let ((s 0)) (do ((a i (+ a 1))) ((= a (+ i w))) (do ((b j (+ b 1))) ((= b (+ j w))) (set! s (+ s (vector-ref (vector-ref m a) b))))) (if (> s best) (set! best s)))))))
(define (pd-p-rangefold-wide-main) (let ((m (make-vector 6 (make-vector 2000 0)))) (do ((i 0 (+ i 1))) ((= i 6)) (let ((r (make-vector 2000 0))) (do ((j 0 (+ j 1))) ((= j 2000)) (vector-set! r j (modulo (* (+ i 3) (+ j 11)) 17))) (vector-set! m i r))) (display (pd-p-rangefold-wide-box m 6 2000 3)) (newline)) 0)

;; pd-p-row-index-read
(define (pd-p-row-index-read-f p m n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! p i (vector-ref (vector-ref m (vector-ref p (- n i 1))) 0))))
(define (pd-p-row-index-read-main) (let ((p (make-vector 1000 0)) (m (make-vector 10 (make-vector 2 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 10)) (vector-set! m i (make-vector 2 (modulo (+ (* 3 i) 1) 10)))) (do ((i 0 (+ i 1))) ((= i 1000)) (vector-set! p i (modulo (* i 7) 10))) (pd-p-row-index-read-f p m 1000) (do ((i 0 (+ i 1))) ((= i 1000)) (set! s (+ s (* (modulo i 7) (vector-ref p i))))) (display s) (newline)) 0)

;; pd-p-row-pass
(define (pd-p-row-pass-dot a b n) (do ((k 0 (+ k 1)) (s 0 (+ s (* (vector-ref a k) (vector-ref b k))))) ((= k n) s)))
(define (pd-p-row-pass-f m x n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref m j) i (modulo (+ i (pd-p-row-pass-dot (vector-ref m j) x n)) 1009)))))
(define (pd-p-row-pass-main) (let ((m (make-vector 40 (make-vector 40 0))) (x (make-vector 40 1)) (s 0)) (do ((i 0 (+ i 1))) ((= i 40)) (vector-set! m i (make-vector 40 i))) (pd-p-row-pass-f m x 40) (do ((i 0 (+ i 1))) ((= i 40)) (set! s (+ s (* i (vector-ref (vector-ref m i) 39))))) (display s) (newline)) 0)

;; pd-p-sym-param
(define (pd-p-sym-param-f a b n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (vector-ref a j) i (+ i (vector-ref (vector-ref b i) j))))))
(define (pd-p-sym-param-main) (let ((m (make-vector 60 (make-vector 60 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 60)) (vector-set! m i (make-vector 60 i))) (pd-p-sym-param-f m m 60) (do ((i 0 (+ i 1))) ((= i 60)) (do ((j 0 (+ j 1))) ((= j 60)) (set! s (+ s (* (modulo (+ i (* 3 j)) 11) (vector-ref (vector-ref m i) j)))))) (display s) (newline)) 0)

(define (main)
  (display "pd-p-callback-state") (newline)
  (pd-p-callback-state-main)
  (display "pd-p-callee-prev") (newline)
  (pd-p-callee-prev-main)
  (display "pd-p-callee-shift") (newline)
  (pd-p-callee-shift-main)
  (display "pd-p-compress") (newline)
  (pd-p-compress-main)
  (display "pd-p-flat-n") (newline)
  (pd-p-flat-n-main)
  (display "pd-p-flat-overlap") (newline)
  (pd-p-flat-overlap-main)
  (display "pd-p-float-sum-int-start") (newline)
  (pd-p-float-sum-int-start-main)
  (display "pd-p-global-vec-callee") (newline)
  (pd-p-global-vec-callee-main)
  (display "pd-p-hist") (newline)
  (pd-p-hist-main)
  (display "pd-p-inner-break") (newline)
  (pd-p-inner-break-main)
  (display "pd-p-last-value") (newline)
  (pd-p-last-value-main)
  (display "pd-p-let-index") (newline)
  (pd-p-let-index-main)
  (display "pd-p-min-index") (newline)
  (pd-p-min-index-main)
  (display "pd-p-red-and") (newline)
  (pd-p-red-and-main)
  (display "pd-p-red-max") (newline)
  (pd-p-red-max-main)
  (display "pd-p-red-prod-mod") (newline)
  (pd-p-red-prod-mod-main)
  (display "pd-p-red-sub") (newline)
  (pd-p-red-sub-main)
  (display "pd-p-stride-overlap") (newline)
  (pd-p-stride-overlap-main)
  (display "pd-p-stride2") (newline)
  (pd-p-stride2-main)
  (display "pd-p-sym-write") (newline)
  (pd-p-sym-write-main)
  (display "pd-p-two-counters") (newline)
  (pd-p-two-counters-main)
  (display "pd-p-3d") (newline)
  (pd-p-3d-main)
  (display "pd-p-col-diag") (newline)
  (pd-p-col-diag-main)
  (display "pd-p-col-prev") (newline)
  (pd-p-col-prev-main)
  (display "pd-p-flat-sym") (newline)
  (pd-p-flat-sym-main)
  (display "pd-p-flat-upper") (newline)
  (pd-p-flat-upper-main)
  (display "pd-p-lu") (newline)
  (pd-p-lu-main)
  (display "pd-p-neg-stride") (newline)
  (pd-p-neg-stride-main)
  (display "pd-p-row-other") (newline)
  (pd-p-row-other-main)
  (display "pd-p-transpose") (newline)
  (pd-p-transpose-main)
  (display "pd-p-warshall") (newline)
  (pd-p-warshall-main)
  (display "pd-p-col-let") (newline)
  (pd-p-col-let-main)
  (display "pd-p-col-ok") (newline)
  (pd-p-col-ok-main)
  (display "pd-p-prev-row") (newline)
  (pd-p-prev-row-main)
  (display "pd-p-rangefold-wide") (newline)
  (pd-p-rangefold-wide-main)
  (display "pd-p-row-index-read") (newline)
  (pd-p-row-index-read-main)
  (display "pd-p-row-pass") (newline)
  (pd-p-row-pass-main)
  (display "pd-p-sym-param") (newline)
  (pd-p-sym-param-main)
  0)
