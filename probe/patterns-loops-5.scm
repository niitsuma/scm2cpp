;; Small programs, one form each: functions that give back a parameter or a row of one, written through afterwards (run under -P omp too).
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pv-ret-chain2
(define (pv-ret-chain2-zero! v n) (do ((i 0 (+ i 1))) ((= i n) v) (vector-set! v i 0)))
(define (pv-ret-chain2-init! v n) (pv-ret-chain2-zero! v n) (vector-set! v 0 1) v)
(define (pv-ret-chain2-prep! v n) (pv-ret-chain2-init! (pv-ret-chain2-zero! v n) n))
(define (pv-ret-chain2-main) (let* ((v (vector 5 5 5)) (w (pv-ret-chain2-prep! v 3))) (vector-set! w 2 8) (display (+ (* 100 (vector-ref v 0)) (* 10 (vector-ref v 1)) (vector-ref v 2))) (newline)) 0)

;; pv-ret-either
(define (pv-ret-either-pick a b c) (if c a b))
(define (pv-ret-either-main) (let ((a (vector 1 2)) (b (vector 3 4))) (display (vector-ref (pv-ret-either-pick a b #t) 1)) (newline) (display (vector-ref (pv-ret-either-pick a b #f) 1)) (newline)) 0)

;; pv-ret-fill-fresh
(define (pv-ret-fill-fresh-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v)) v) (vector-set! v i x)))
(define (pv-ret-fill-fresh-main) (let* ((n 4) (v (pv-ret-fill-fresh-fill! (make-vector n 0) 3)) (k (vector-length v))) (vector-set! v 0 10) (display (+ (vector-ref v 0) (vector-ref v 3) k)) (newline)) 0)

;; pv-ret-fill
(define (pv-ret-fill-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v)) v) (vector-set! v i x)))
(define (pv-ret-fill-sum v) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
(define (pv-ret-fill-main) (let ((v (make-vector 3 1))) (let ((w (pv-ret-fill-fill! v 5))) (vector-set! w 0 100) (display (pv-ret-fill-sum v)) (newline) (display (pv-ret-fill-sum (pv-ret-fill-fill! v 2))) (newline) (pv-ret-fill-fill! v 7) (display (vector-ref v 1)) (newline))) 0)

;; pv-ret-fresh-stays
(define (pv-ret-fresh-stays-mk n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n) v) (vector-set! v i i))))
(define (pv-ret-fresh-stays-twice v n) (let ((w (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* 2 (vector-ref v i))))))
(define (pv-ret-fresh-stays-main) (let* ((a (pv-ret-fresh-stays-mk 4)) (b (pv-ret-fresh-stays-twice a 4))) (vector-set! b 0 7) (display (+ (vector-ref a 0) (vector-ref b 0) (vector-ref b 3))) (newline)) 0)

;; pv-ret-id
(define (pv-ret-id-id v) v)
(define (pv-ret-id-main) (let* ((v (vector 1 2 3)) (w (pv-ret-id-id v))) (vector-set! w 0 9) (display (vector-ref v 0)) (newline)) 0)

;; pv-ret-in-cond
(define (pv-ret-in-cond-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pv-ret-in-cond-f v c) (if c (vector-ref (pv-ret-in-cond-inc! v) 0) (begin (pv-ret-in-cond-inc! v) (pv-ret-in-cond-inc! v) (vector-ref v 0))))
(define (pv-ret-in-cond-main) (let ((v (vector 0))) (display (pv-ret-in-cond-f v #t)) (newline) (display (pv-ret-in-cond-f v #f)) (newline)) 0)

;; pv-ret-named-let
(define (pv-ret-named-let-rev! v n) (let loop ((i 0) (j (- n 1))) (if (>= i j) v (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t) (loop (+ i 1) (- j 1))))))
(define (pv-ret-named-let-main) (let* ((v (vector 1 2 3 4)) (w (pv-ret-named-let-rev! v 4))) (vector-set! w 0 9) (display (+ (* 1000 (vector-ref v 0)) (* 100 (vector-ref v 1)) (* 10 (vector-ref v 2)) (vector-ref v 3))) (newline)) 0)

;; pv-ret-number
(define (pv-ret-number-note! h x) (vector-set! h 0 (+ x (vector-ref h 0))) x)
(define (pv-ret-number-main) (let ((h (vector 0))) (display (+ (pv-ret-number-note! h 3) (pv-ret-number-note! h 4))) (newline) (display (vector-ref h 0)) (newline)) 0)

;; pv-ret-omp
(define (pv-ret-omp-row m i) (vector-ref m i))
(define (pv-ret-omp-f m n) (do ((i 1 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! (pv-ret-omp-row m j) i (+ 1 (vector-ref (pv-ret-omp-row m j) (- i 1)))))))
(define (pv-ret-omp-g m n) (do ((i 0 (+ i 1))) ((= i n)) (let ((r (pv-ret-omp-row m i))) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! r j (+ (* 2 (vector-ref r j)) i))))))
(define (pv-ret-omp-main) (let ((m (make-vector 60 (make-vector 60 0))) (s 0)) (do ((i 0 (+ i 1))) ((= i 60)) (vector-set! m i (make-vector 60 i))) (pv-ret-omp-f m 60) (pv-ret-omp-g m 60) (do ((i 0 (+ i 1))) ((= i 60)) (set! s (+ s (* i (vector-ref (vector-ref m i) 59))))) (display s) (newline)) 0)

;; pv-ret-rec
(define (pv-ret-rec-iota! v i n) (if (= i n) v (begin (vector-set! v i (* i i)) (pv-ret-rec-iota! v (+ i 1) n))))
(define (pv-ret-rec-main) (let* ((v (make-vector 5 0)) (w (pv-ret-rec-iota! v 0 5))) (vector-set! w 1 100) (display (+ (vector-ref v 1) (vector-ref v 4))) (newline)) 0)

;; pv-ret-row-chain
(define (pv-ret-row-chain-row m i) (vector-ref m i))
(define (pv-ret-row-chain-second m) (pv-ret-row-chain-row m 1))
(define (pv-ret-row-chain-cell t i j) (pv-ret-row-chain-row (pv-ret-row-chain-row t i) j))
(define (pv-ret-row-chain-main) (let ((m (vector (vector 1 2) (vector 3 4))) (t (vector (vector (vector 1 2) (vector 3 4)) (vector (vector 5 6) (vector 7 8))))) (vector-set! (pv-ret-row-chain-second m) 1 40) (vector-set! (pv-ret-row-chain-cell t 1 0) 1 60) (display (+ (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref (vector-ref t 1) 0) 1))) (newline)) 0)

;; pv-ret-row-flat-elem
(define (pv-ret-row-flat-elem-at a i j n) (vector-ref a (+ (* i n) j)))
(define (pv-ret-row-flat-elem-row m i) (vector-ref m i))
(define (pv-ret-row-flat-elem-main) (let ((a (vector 1 2 3 4)) (m (vector (vector 5 6) (vector 7 8)))) (display (+ (pv-ret-row-flat-elem-at a 1 0 2) (vector-ref (pv-ret-row-flat-elem-row m 1) 1))) (newline)) 0)

;; pv-ret-row-let
(define (pv-ret-row-let-row m i) (vector-ref m i))
(define (pv-ret-row-let-main) (let ((m (make-vector 3 (make-vector 2 0)))) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 2 i))) (let ((r (pv-ret-row-let-row m 2))) (vector-set! r 0 50) (vector-set! r 1 (+ 1 (vector-ref r 0)))) (display (+ (vector-ref (vector-ref m 2) 0) (vector-ref (vector-ref m 2) 1))) (newline)) 0)

;; pv-ret-row-pass
(define (pv-ret-row-pass-row m i) (vector-ref m i))
(define (pv-ret-row-pass-scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (pv-ret-row-pass-main) (let ((m (vector (vector 1 2) (vector 3 4)))) (pv-ret-row-pass-scale! (pv-ret-row-pass-row m 1) 2 10) (display (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 1) 1) (vector-ref (vector-ref m 0) 0))) (newline)) 0)

;; pv-ret-row
(define (pv-ret-row-row m i) (vector-ref m i))
(define (pv-ret-row-main) (let ((m (vector (vector 1 2) (vector 3 4)))) (vector-set! (pv-ret-row-row m 1) 0 9) (display (vector-ref (vector-ref m 1) 0)) (newline) (display (vector-ref (pv-ret-row-row m 0) 1)) (newline)) 0)

;; pv-ret-shadow
(define (pv-ret-shadow-row m i) (vector-ref m i))
(define (pv-ret-shadow-g pv-ret-shadow-row) (+ pv-ret-shadow-row 1))
(define (pv-ret-shadow-main) (let ((m (vector (vector 1 2) (vector 3 4)))) (display (+ (pv-ret-shadow-g 4) (vector-ref (pv-ret-shadow-row m 1) 0))) (newline)) 0)

;; pv-ret-two-lets
(define (pv-ret-two-lets-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pv-ret-two-lets-main) (let ((a (vector 1)) (b (vector 10))) (let ((x (pv-ret-two-lets-inc! a)) (y (pv-ret-two-lets-inc! b)) (z 5)) (vector-set! x 0 (+ z (vector-ref y 0))) (display (+ (* 100 (vector-ref a 0)) (vector-ref b 0))) (newline))) 0)

(define (main)
  (display "pv-ret-chain2") (newline)
  (pv-ret-chain2-main)
  (display "pv-ret-either") (newline)
  (pv-ret-either-main)
  (display "pv-ret-fill-fresh") (newline)
  (pv-ret-fill-fresh-main)
  (display "pv-ret-fill") (newline)
  (pv-ret-fill-main)
  (display "pv-ret-fresh-stays") (newline)
  (pv-ret-fresh-stays-main)
  (display "pv-ret-id") (newline)
  (pv-ret-id-main)
  (display "pv-ret-in-cond") (newline)
  (pv-ret-in-cond-main)
  (display "pv-ret-named-let") (newline)
  (pv-ret-named-let-main)
  (display "pv-ret-number") (newline)
  (pv-ret-number-main)
  (display "pv-ret-omp") (newline)
  (pv-ret-omp-main)
  (display "pv-ret-rec") (newline)
  (pv-ret-rec-main)
  (display "pv-ret-row-chain") (newline)
  (pv-ret-row-chain-main)
  (display "pv-ret-row-flat-elem") (newline)
  (pv-ret-row-flat-elem-main)
  (display "pv-ret-row-let") (newline)
  (pv-ret-row-let-main)
  (display "pv-ret-row-pass") (newline)
  (pv-ret-row-pass-main)
  (display "pv-ret-row") (newline)
  (pv-ret-row-main)
  (display "pv-ret-shadow") (newline)
  (pv-ret-shadow-main)
  (display "pv-ret-two-lets") (newline)
  (pv-ret-two-lets-main)
  0)
