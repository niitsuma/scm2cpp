;; Small programs, one form each: one row in two places of an array -- (vector r r), (make-vector n row), a row moved to another place -- written through one place and read through another.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pr-row-dynamic
(define (pr-row-dynamic-go n) (let* ((r (make-vector n 0.5)) (m (vector r r r))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! (vector-ref m (modulo i 3)) i (* 1.5 i))) (display (vector-ref r (- n 1))) (newline) (display (vector-ref (vector-ref m 2) 1)) (newline)) 0)
(define (pr-row-dynamic-main) (pr-row-dynamic-go 4))

;; pr-row-filled
(define (pr-row-filled-main) (let ((m (make-vector 3 (make-vector 2 0)))) (vector-fill! (vector-ref m 1) 4) (display (vector-ref (vector-ref m 0) 1)) (newline) (vector-set! (vector-ref m 2) 0 6) (display (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 0))) (newline)) 0)

;; pr-row-moved
(define (pr-row-moved-main) (let ((m (vector (vector 1 2) (vector 3 4) (vector 5 6)))) (vector-set! m 0 (vector-ref m 2)) (vector-set! (vector-ref m 2) 0 50) (display (vector-ref (vector-ref m 0) 0)) (newline) (vector-set! m 2 (vector 8 9)) (vector-set! (vector-ref m 2) 1 90) (display (vector-ref (vector-ref m 0) 1)) (display (vector-ref (vector-ref m 2) 1)) (newline)) 0)

;; pr-row-scaled-and-swapped
(define (pr-row-scaled-and-swapped-scale! v n k) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* k (vector-ref v i)))))
(define (pr-row-scaled-and-swapped-main) (let* ((r (vector 1 2 3)) (m (vector r r))) (pr-row-scaled-and-swapped-scale! (vector-ref m 0) 3 2) (display (vector-ref (vector-ref m 1) 2)) (newline) (pr-row-scaled-and-swapped-scale! r 3 5) (display (vector-ref (vector-ref m 0) 0)) (newline) (let ((a (vector (vector 1 2) (vector 3 4)))) (let ((t (vector-ref a 0))) (vector-set! a 0 (vector-ref a 1)) (vector-set! a 1 t)) (vector-set! (vector-ref a 0) 0 30) (display (vector-ref (vector-ref a 1) 0)) (display (vector-ref (vector-ref a 0) 0)) (newline))) 0)

;; pr-row-through-calls
(define (pr-row-through-calls-bump! v i) (vector-set! v i (+ 1 (vector-ref v i))))
(define (pr-row-through-calls-total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (pr-row-through-calls-main) (let* ((r (vector 1.5 2.5)) (q (vector 0.5 0.5)) (m (vector q r r))) (pr-row-through-calls-bump! (vector-ref m 1) 0) (pr-row-through-calls-bump! r 1) (display (pr-row-through-calls-total (vector-ref m 2) 2)) (newline) (let ((row (vector-ref m 1))) (vector-set! row 0 10.0)) (display (vector-ref r 0)) (newline) (display (vector-ref (vector-ref m 0) 0)) (newline)) 0)

;; pr-row-to-view
(define (pr-row-to-view-fill! v n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i x)))
(define (pr-row-to-view-total v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (pr-row-to-view-go n) (let ((m (make-vector 3 (make-vector n 0.0)))) (pr-row-to-view-fill! (vector-ref m 0) n 1.5) (vector-set! (vector-ref m 2) 0 4.0) (display (pr-row-to-view-total (vector-ref m 1) n)) (newline)) 0)
(define (pr-row-to-view-main) (pr-row-to-view-go 4))

;; pr-row-twice-read-only
(define (pr-row-twice-read-only-main) (let* ((r (vector 0 0)) (m (vector r r))) (display (vector-ref (vector-ref m 1) 1)) (newline)) (let ((k (vector (vector 1 2) (vector 3 4)))) (vector-set! k 0 (vector-ref k 1)) (display (vector-ref (vector-ref k 0) 0)) (newline)) 0)

;; pr-row-twice
(define (pr-row-twice-main) (let* ((r (vector 0 0)) (m (vector r r))) (vector-set! (vector-ref m 0) 1 5) (display (vector-ref (vector-ref m 1) 1)) (newline) (vector-set! r 0 7) (display (vector-ref (vector-ref m 0) 0)) (newline)) 0)

;; pr-rows-of-one
(define (pr-rows-of-one-go n) (let ((m (make-vector n (make-vector 2 0.0)))) (vector-set! (vector-ref m 0) 0 1.5) (display (vector-ref (vector-ref m 2) 0)) (newline) (let ((g (make-vector 3 (make-vector 2 0)))) (vector-set! (vector-ref g 1) 1 4) (display (+ (vector-ref (vector-ref g 0) 1) (vector-ref (vector-ref g 2) 1))) (newline))) 0)
(define (pr-rows-of-one-main) (pr-rows-of-one-go 3))

;; pr-rows-replaced
(define (pr-rows-replaced-go n) (let ((m (make-vector n (make-vector 2 0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector 2 i))) (vector-set! (vector-ref m 1) 0 9) (display (vector-ref (vector-ref m 2) 0)) (display (vector-ref (vector-ref m 1) 0)) (newline)) 0)
(define (pr-rows-replaced-main) (pr-rows-replaced-go 3))

(define (main)
  (display "pr-row-dynamic") (newline)
  (pr-row-dynamic-main)
  (display "pr-row-filled") (newline)
  (pr-row-filled-main)
  (display "pr-row-moved") (newline)
  (pr-row-moved-main)
  (display "pr-row-scaled-and-swapped") (newline)
  (pr-row-scaled-and-swapped-main)
  (display "pr-row-through-calls") (newline)
  (pr-row-through-calls-main)
  (display "pr-row-to-view") (newline)
  (pr-row-to-view-main)
  (display "pr-row-twice-read-only") (newline)
  (pr-row-twice-read-only-main)
  (display "pr-row-twice") (newline)
  (pr-row-twice-main)
  (display "pr-rows-of-one") (newline)
  (pr-rows-of-one-main)
  (display "pr-rows-replaced") (newline)
  (pr-rows-replaced-main)
  0)
