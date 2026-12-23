;; Small programs, one form each: names that mean different variables in different functions, accessors of top-level vectors, functions that return a top-level vector, aliased arguments under -P omp.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; ps-alias-args
(define (ps-alias-args-shift! a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1 (vector-ref b (- i 1))))))
(define (ps-alias-args-main) (let ((v (make-vector 20000 0))) (ps-alias-args-shift! v v 20000) (display (vector-ref v 19999)) (newline)) 0)

;; ps-alias-let
(define (ps-alias-let-main) (let* ((n 20000) (v (make-vector n 0)) (w v)) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! w i (+ 1 (vector-ref v (- i 1))))) (display (vector-ref v (- n 1))) (newline)) 0)

;; ps-alias-rows
(define (ps-alias-rows-step! a b n) (do ((i 1 (+ i 1))) ((= i n)) (vector-set! a i (+ 1 (vector-ref b (- i 1))))))
(define (ps-alias-rows-main) (let* ((n 20000) (m (make-vector 2 (make-vector n 0)))) (vector-set! m 0 (make-vector n 0)) (ps-alias-rows-step! (vector-ref m 0) (vector-ref m 0) n) (display (vector-ref (vector-ref m 0) (- n 1))) (newline)) 0)

;; ps-either-read
(define (ps-either-read-pick a b c) (if c a b))
(define (ps-either-read-longer a b n) (if (> (vector-ref a 0) n) a b))
(define (ps-either-read-main) (let ((a (vector 1 2)) (b (vector 3 4))) (display (+ (vector-ref (ps-either-read-pick a b #t) 1) (vector-ref (ps-either-read-pick a b #f) 1) (vector-ref (ps-either-read-longer a b 2) 0))) (newline) (let ((c (vector-copy (ps-either-read-longer a b 0)))) (vector-set! c 0 9) (display (+ (vector-ref c 0) (vector-ref a 0))) (newline))) 0)

;; ps-fresh-or-made
(define (ps-fresh-or-made-mk n x) (if (> x 2) (make-vector n x) (let ((v (make-vector n 0))) (vector-set! v 0 x) v)))
(define (ps-fresh-or-made-both a) (let ((v (make-vector 2 a))) (ps-fresh-or-made-mk 2 (vector-ref v 0))))
(define (ps-fresh-or-made-main) (let ((v (ps-fresh-or-made-mk 3 5)) (w (ps-fresh-or-made-mk 3 1)) (u (ps-fresh-or-made-both 4))) (vector-set! v 0 7) (vector-set! w 1 6) (vector-set! u 0 1) (display (+ (vector-ref v 0) (vector-ref v 2) (vector-ref w 0) (vector-ref w 1) (vector-ref u 0) (vector-ref u 1))) (newline)) 0)

;; ps-glob-ret
(define ps-glob-ret-buf (make-vector 4 0))
(define (ps-glob-ret-reset! x) (do ((i 0 (+ i 1))) ((= i 4) ps-glob-ret-buf) (vector-set! ps-glob-ret-buf i x)))
(define (ps-glob-ret-main) (let ((w (ps-glob-ret-reset! 3))) (vector-set! w 0 10) (display (+ (vector-ref ps-glob-ret-buf 0) (vector-ref ps-glob-ret-buf 3))) (newline) (vector-set! (ps-glob-ret-reset! 1) 2 5) (display (+ (vector-ref ps-glob-ret-buf 2) (vector-ref ps-glob-ret-buf 1))) (newline)) 0)

;; ps-glob-row
(define ps-glob-row-grid (vector (vector 1 2) (vector 3 4)))
(define (ps-glob-row-row i) (vector-ref ps-glob-row-grid i))
(define (ps-glob-row-cell i j) (vector-ref (ps-glob-row-row i) j))
(define (ps-glob-row-main) (vector-set! (ps-glob-row-row 1) 0 9) (let ((r (ps-glob-row-row 0))) (vector-set! r 1 7)) (display (+ (ps-glob-row-cell 1 0) (ps-glob-row-cell 0 1))) (newline) 0)

;; ps-glob-shadow
(define ps-glob-shadow-grid (vector (vector 1 2) (vector 3 4)))
(define (ps-glob-shadow-row i) (vector-ref ps-glob-shadow-grid i))
(define (ps-glob-shadow-f ps-glob-shadow-grid) (vector-set! (ps-glob-shadow-row 0) 0 (+ ps-glob-shadow-grid 10)) ps-glob-shadow-grid)
(define (ps-glob-shadow-main) (display (+ (ps-glob-shadow-f 5) (vector-ref (vector-ref ps-glob-shadow-grid 0) 0))) (newline) 0)

;; ps-loop-carry
(define (ps-loop-carry-rev! v n) (let loop ((i 0) (j (- n 1)) (w v)) (if (>= i j) w (let ((t (vector-ref w i))) (vector-set! w i (vector-ref w j)) (vector-set! w j t) (loop (+ i 1) (- j 1) w)))))
(define (ps-loop-carry-main) (let ((v (vector 1 2 3))) (ps-loop-carry-rev! v 3) (display (vector-ref v 0)) (newline)) 0)

;; ps-omp-alias-let2
(define (ps-omp-alias-let2-main) (let* ((n 20000) (a (make-vector n 1)) (b a)) (do ((i 0 (+ i 1))) ((= i (- n 1))) (vector-set! a i (* 2 (vector-ref b (+ i 1))))) (display (+ (vector-ref a 5) (vector-ref a 19990))) (newline)) 0)

;; ps-omp-fresh2
(define (ps-omp-fresh2-main) (let* ((n 20000) (a (make-vector n 0)) (b (make-vector n 1))) (do ((i 0 (+ i 1))) ((= i (- n 1))) (vector-set! a i (* 2 (vector-ref b (+ i 1))))) (display (vector-ref a 5)) (newline)) 0)

;; ps-omp-global2
(define ps-omp-global2-g (make-vector 20000 1))
(define (ps-omp-global2-f a n) (do ((i 0 (+ i 1))) ((= i (- n 1))) (vector-set! a i (* 2 (vector-ref ps-omp-global2-g (+ i 1))))))
(define (ps-omp-global2-main) (ps-omp-global2-f ps-omp-global2-g 20000) (display (+ (vector-ref ps-omp-global2-g 5) (vector-ref ps-omp-global2-g 19990))) (newline) 0)

;; ps-omp-params2
(define (ps-omp-params2-f a b n) (do ((i 0 (+ i 1))) ((= i (- n 1))) (vector-set! a i (* 2 (vector-ref b (+ i 1))))))
(define (ps-omp-params2-main) (let* ((n 20000) (a (make-vector n 1)) (b (make-vector n 1))) (ps-omp-params2-f a b n) (ps-omp-params2-f a a n) (display (+ (vector-ref a 5) (vector-ref a 19990))) (newline)) 0)

;; ps-omp-rows2
(define (ps-omp-rows2-f a b n) (do ((i 0 (+ i 1))) ((= i (- n 1))) (vector-set! a i (* 2 (vector-ref b (+ i 1))))))
(define (ps-omp-rows2-main) (let* ((n 20000) (m (make-vector 2 (make-vector n 1)))) (vector-set! m 1 (make-vector n 1)) (ps-omp-rows2-f (vector-ref m 0) (vector-ref m 0) n) (display (+ (vector-ref (vector-ref m 0) 5) (vector-ref (vector-ref m 0) 19990))) (newline)) 0)

;; ps-ret-place-write
(define (ps-ret-place-write-fill! v x) (do ((i 0 (+ i 1))) ((= i (vector-length v)) v) (vector-set! v i x)))
(define (ps-ret-place-write-main) (let ((v (make-vector 3 1)) (m (vector (vector 1 2 3) (vector 3 4 5)))) (vector-set! (ps-ret-place-write-fill! v 4) 1 9) (vector-fill! (ps-ret-place-write-fill! (vector-ref m 1) 0) 6) (display (+ (vector-ref v 0) (vector-ref v 1) (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 0) 0))) (newline)) 0)

;; ps-same-names
(define (ps-same-names-keep v) (vector-set! v 0 1) v)
(define (ps-same-names-twice v) (* 2 v))
(define (ps-same-names-id x) x)
(define (ps-same-names-main) (let* ((a (vector 0 0)) (b (ps-same-names-keep a)) (x (ps-same-names-id 3))) (vector-set! b 1 5) (display (+ (vector-ref a 0) (vector-ref a 1) (ps-same-names-twice 4) x)) (newline)) 0)

;; ps-set-self
(define (ps-set-self-bump! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (ps-set-self-main) (let ((v (vector 0 0))) (set! v (ps-set-self-bump! v)) (vector-set! v 1 5) (set! v (ps-set-self-bump! v)) (display (+ (vector-ref v 0) (vector-ref v 1))) (newline)) 0)

(define (main)
  (display "ps-alias-args") (newline)
  (ps-alias-args-main)
  (display "ps-alias-let") (newline)
  (ps-alias-let-main)
  (display "ps-alias-rows") (newline)
  (ps-alias-rows-main)
  (display "ps-either-read") (newline)
  (ps-either-read-main)
  (display "ps-fresh-or-made") (newline)
  (ps-fresh-or-made-main)
  (display "ps-glob-ret") (newline)
  (ps-glob-ret-main)
  (display "ps-glob-row") (newline)
  (ps-glob-row-main)
  (display "ps-glob-shadow") (newline)
  (ps-glob-shadow-main)
  (display "ps-loop-carry") (newline)
  (ps-loop-carry-main)
  (display "ps-omp-alias-let2") (newline)
  (ps-omp-alias-let2-main)
  (display "ps-omp-fresh2") (newline)
  (ps-omp-fresh2-main)
  (display "ps-omp-global2") (newline)
  (ps-omp-global2-main)
  (display "ps-omp-params2") (newline)
  (ps-omp-params2-main)
  (display "ps-omp-rows2") (newline)
  (ps-omp-rows2-main)
  (display "ps-ret-place-write") (newline)
  (ps-ret-place-write-main)
  (display "ps-same-names") (newline)
  (ps-same-names-main)
  (display "ps-set-self") (newline)
  (ps-set-self-main)
  0)
