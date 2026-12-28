;; Small programs, one form each: one row in two places of an array -- (vector r r), (make-vector n row), a row moved to another place -- written through one place and read through another, in the function that made the array or in a function it is handed to, directly or in a closure (a named let, a lambda); an array handed back by a function, the one it was handed or one it made; a named vector put into a slot, there or by a function, or given to make-vector.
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

;; pr-array-to-function
(define (pr-array-to-function-first-of m) (vector-ref (vector-ref m 0) 0))
(define (pr-array-to-function-bump! m i) (vector-set! (vector-ref m i) 0 (+ 1 (vector-ref (vector-ref m i) 0))))
(define (pr-array-to-function-twice! m i) (pr-array-to-function-bump! m i) (pr-array-to-function-bump! m i))
(define (pr-array-to-function-sum-all m n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i (vector-length m)) s) (do ((j 0 (+ j 1))) ((= j n)) (set! s (+ s (vector-ref (vector-ref m i) j)))))))
(define (pr-array-to-function-go n) (let* ((r (make-vector n 0)) (m (vector r r)) (q (make-vector 3 (make-vector n 1.5))) (p (vector (make-vector n 0) (make-vector n 0)))) (pr-array-to-function-twice! m 1) (pr-array-to-function-bump! p 0) (vector-set! (vector-ref q 0) 1 4.0) (display (pr-array-to-function-first-of m)) (newline) (display (pr-array-to-function-sum-all m n)) (newline) (display (pr-array-to-function-sum-all p n)) (newline) (display (pr-array-to-function-sum-all q n)) (newline) 0))
(define (pr-array-to-function-main) (pr-array-to-function-go 4))

;; pr-array-rows-by-function
(define (pr-array-rows-by-function-fill-row! row n x) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! row j x)))
(define (pr-array-rows-by-function-fill-one! m i n x) (pr-array-rows-by-function-fill-row! (vector-ref m i) n x))
(define (pr-array-rows-by-function-down! m i n) (if (>= i 0) (begin (vector-set! (vector-ref m i) 0 (+ i (vector-ref (vector-ref m i) 0))) (pr-array-rows-by-function-down! m (- i 1) n))))
(define (pr-array-rows-by-function-total m k n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i k) s) (let ((row (vector-ref m i))) (do ((j 0 (+ j 1))) ((= j n)) (set! s (+ s (vector-ref row j))))))))
(define (pr-array-rows-by-function-go n) (let ((g (make-vector 4 (make-vector n 0.0))) (h (make-vector 4 (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! h i (make-vector n 1.0))) (pr-array-rows-by-function-fill-one! g 2 n 2.5) (pr-array-rows-by-function-fill-one! h 2 n 2.5) (pr-array-rows-by-function-down! g 3 n) (pr-array-rows-by-function-down! h 3 n) (display (pr-array-rows-by-function-total g 4 n)) (newline) (display (pr-array-rows-by-function-total h 4 n)) (newline) (vector-set! h 0 (vector-ref h 2)) (vector-set! (vector-ref h 0) 1 9.0) (display (pr-array-rows-by-function-total h 4 n)) (newline) 0))
(define (pr-array-rows-by-function-main) (pr-array-rows-by-function-go 3))

;; pr-array-rows-moved-by-function
(define (pr-array-rows-moved-by-function-swap-rows! m i j) (let ((t (vector-ref m i))) (vector-set! m i (vector-ref m j)) (vector-set! m j t)))
(define (pr-array-rows-moved-by-function-copy-row! m i j) (vector-set! m i (vector-ref m j)))
(define (pr-array-rows-moved-by-function-set-at! m i j x) (vector-set! (vector-ref m i) j x))
(define (pr-array-rows-moved-by-function-show m k n) (do ((i 0 (+ i 1))) ((= i k)) (do ((j 0 (+ j 1))) ((= j n)) (display (vector-ref (vector-ref m i) j)) (display " ")) (newline)))
(define (pr-array-rows-moved-by-function-main) (let* ((a (vector 1 2 3)) (m (vector a (vector 4 5 6) a))) (pr-array-rows-moved-by-function-set-at! m 0 0 10) (pr-array-rows-moved-by-function-show m 3 3) (pr-array-rows-moved-by-function-swap-rows! m 0 1) (pr-array-rows-moved-by-function-set-at! m 1 1 20) (pr-array-rows-moved-by-function-show m 3 3) (pr-array-rows-moved-by-function-copy-row! m 0 2) (pr-array-rows-moved-by-function-set-at! m 0 2 30) (pr-array-rows-moved-by-function-show m 3 3) (display (vector-ref a 2)) (newline) 0))

;; pr-array-captured
(define (pr-array-captured-sum-all m n k) (let loop ((i 0) (s 0)) (if (= i n) s (loop (+ i 1) (let inner ((j 0) (t s)) (if (= j k) t (inner (+ j 1) (+ t (vector-ref (vector-ref m i) j)))))))))
(define (pr-array-captured-bump-all! m n) (let loop ((i 0)) (when (< i n) (vector-set! (vector-ref m i) 0 (+ 1 (vector-ref (vector-ref m i) 0))) (loop (+ i 1)))))
(define (pr-array-captured-tally m) (let ((get (lambda (i j) (vector-ref (vector-ref m i) j)))) (+ (get 0 0) (get 1 0) (get 0 1))))
(define (pr-array-captured-main) (let* ((r (vector 1 2 3)) (m (vector r r))) (pr-array-captured-bump-all! m 2) (display (pr-array-captured-sum-all m 2 3)) (newline) (display (pr-array-captured-tally m)) (newline) (display (vector-ref r 0)) (newline) 0))

;; pr-array-captured-here
(define (pr-array-captured-here-main) (let* ((r (vector 1 2 3)) (m (vector r r))) (let loop ((i 0)) (when (< i 2) (vector-set! (vector-ref m i) 0 (+ 5 (vector-ref (vector-ref m i) 0))) (loop (+ i 1)))) (let ((get (lambda (i j) (vector-ref (vector-ref m i) j))) (put! (lambda (i j x) (vector-set! (vector-ref m i) j x)))) (put! 1 2 40) (display (+ (get 0 0) (get 0 2))) (newline)) (display (vector-ref r 0)) (display " ") (display (vector-ref r 2)) (newline) 0))

;; pr-array-returned
(define (pr-array-returned-corner g) (vector-set! (vector-ref g 2) 1 1.0) g)
(define (pr-array-returned-pass g k) (if (> k 0) g g))
(define (pr-array-returned-main) (let ((g (make-vector 3 (make-vector 2 0.0)))) (vector-set! (vector-ref g 0) 0 5.0) (display (vector-ref (vector-ref (pr-array-returned-corner g) 1) 0)) (newline) (let ((h (pr-array-returned-corner g))) (vector-set! (vector-ref h 1) 1 7.0) (display (vector-ref (vector-ref g 0) 1)) (newline)) (let ((k (pr-array-returned-pass g 1))) (vector-set! (vector-ref k 2) 0 2.5) (display (vector-ref (vector-ref g 1) 0)) (newline)) 0))

;; pr-array-made-and-returned
(define (pr-array-made-and-returned-mk n) (let ((g (make-vector n (make-vector 2 0.0)))) (vector-set! (vector-ref g 0) 0 5.0) g))
(define (pr-array-made-and-returned-mk2 n) (let* ((row (make-vector 2 0.0)) (g (make-vector n row))) (vector-set! row 1 1.0) g))
(define (pr-array-made-and-returned-bump! m i) (vector-set! (vector-ref m i) 1 (+ 1.0 (vector-ref (vector-ref m i) 1))))
(define (pr-array-made-and-returned-show h) (display (vector-ref (vector-ref h 2) 0)) (newline))
(define (pr-array-made-and-returned-main) (let* ((h (pr-array-made-and-returned-mk 3)) (k h) (q (pr-array-made-and-returned-mk2 3))) (vector-set! (vector-ref h 1) 1 7.0) (pr-array-made-and-returned-show h) (pr-array-made-and-returned-bump! h 1) (pr-array-made-and-returned-bump! k 2) (pr-array-made-and-returned-bump! q 0) (let loop ((i 0)) (when (< i 3) (display (vector-ref (vector-ref h i) 1)) (display " ") (display (vector-ref (vector-ref q i) 1)) (newline) (loop (+ i 1)))) (display (vector-ref (vector-ref (pr-array-made-and-returned-mk 2) 1) 0)) (newline) (display (vector-length (pr-array-made-and-returned-mk 4))) (newline) 0))

;; pr-row-stored
(define (pr-row-stored-go n) (let* ((r (make-vector n 0.5)) (m (make-vector n (make-vector n 0.0)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i r)) (vector-set! r 2 3.0) (vector-set! (vector-ref m 1) 0 4.0) (display (vector-ref (vector-ref m 3) 2)) (display " ") (display (vector-ref r 0)) (newline) 0))
(define (pr-row-stored-main) (let* ((r (vector 1 2 3)) (m (vector (vector 0 0 0) (vector 0 0 0)))) (vector-set! m 0 r) (vector-set! r 0 9) (display (vector-ref (vector-ref m 0) 0)) (newline) (vector-set! (vector-ref m 0) 1 8) (display (vector-ref r 1)) (newline)) (let ((m (make-vector 3 (make-vector 2 0)))) (let ((r (vector 4 5))) (vector-set! m 0 r) (vector-set! r 1 9) (vector-set! (vector-ref m 1) 0 7) (display (vector-ref (vector-ref m 0) 1)) (display (vector-ref (vector-ref m 2) 0)) (display (vector-ref r 0)) (newline))) (pr-row-stored-go 4))

;; pr-row-stored-by-function
(define (pr-row-stored-by-function-put! m i r) (vector-set! m i r))
(define (pr-row-stored-by-function-fill-rows! m r n) (let loop ((i 0)) (when (< i n) (pr-row-stored-by-function-put! m i r) (loop (+ i 1)))))
(define (pr-row-stored-by-function-sum2 m) (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 0)))
(define (pr-row-stored-by-function-go n) (let* ((r (make-vector n 1)) (m (make-vector n (make-vector n 0)))) (pr-row-stored-by-function-fill-rows! m r n) (vector-set! r 1 5) (display (vector-ref (vector-ref m 2) 1)) (newline) (vector-set! (vector-ref m 0) 2 6) (display (vector-ref r 2)) (newline) 0))
(define (pr-row-stored-by-function-main) (let* ((r (vector 1 2 3)) (m (vector (vector 0 0 0) (vector 0 0 0))) (q (vector (vector 5 5 5) (vector 6 6 6))) (s (vector 7 7 7))) (pr-row-stored-by-function-put! m 0 r) (pr-row-stored-by-function-put! q 1 s) (vector-set! r 0 9) (display (pr-row-stored-by-function-sum2 m)) (newline) (display (pr-row-stored-by-function-sum2 q)) (newline)) (pr-row-stored-by-function-go 3))

;; pr-row-named-in-make-vector
(define (pr-row-named-in-make-vector-main) (let* ((row (vector 1 2)) (g (make-vector 3 row)) (n 4) (w (make-vector n 0.5)) (d (make-vector n w))) (vector-set! row 0 8) (vector-set! (vector-ref g 1) 1 9) (display (vector-ref (vector-ref g 2) 0)) (display (vector-ref row 1)) (newline) (vector-set! (vector-ref d 3) 0 2.5) (display (vector-ref w 0)) (newline) 0))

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
  (display "pr-array-to-function") (newline)
  (pr-array-to-function-main)
  (display "pr-array-rows-by-function") (newline)
  (pr-array-rows-by-function-main)
  (display "pr-array-rows-moved-by-function") (newline)
  (pr-array-rows-moved-by-function-main)
  (display "pr-array-captured") (newline)
  (pr-array-captured-main)
  (display "pr-array-captured-here") (newline)
  (pr-array-captured-here-main)
  (display "pr-array-returned") (newline)
  (pr-array-returned-main)
  (display "pr-array-made-and-returned") (newline)
  (pr-array-made-and-returned-main)
  (display "pr-row-stored") (newline)
  (pr-row-stored-main)
  (display "pr-row-stored-by-function") (newline)
  (pr-row-stored-by-function-main)
  (display "pr-row-named-in-make-vector") (newline)
  (pr-row-named-in-make-vector-main)
  0)

;; pr-array-given: an array without a name, given to a function that writes one row and reads the other; also chosen by a test, from a list, in the middle of an expression
(display "pr-array-given") (newline)
(define (pr-array-given-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-array-given-g m x) (pr-array-given-f m x))
(define (pr-array-given-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (display (pr-array-given-f (vector r r) 7.0)) (display " ") (display (pr-array-given-g (vector r r) 8.0)) (display " ") (display (pr-array-given-f (vector q r) 9.0)) (display " ") (display (pr-array-given-f (if (> (vector-ref r 0) 0.0) (vector r r) (vector q q)) 2.0)) (display " ") (display (pr-array-given-f (list-ref (list (vector r r) (vector q q)) 1) 3.0)) (display " ") (display (+ (pr-array-given-f (vector r r) 4.0) (pr-array-given-f (vector q q) 5.0)))) (newline) 0)
(pr-array-given-run)

;; pr-array-given-three-rows: three rows, of which two are one or all
(display "pr-array-given-three-rows") (newline)
(define (pr-array-given-three-rows-f m x) (vector-set! (vector-ref m 0) 0 x) (+ (vector-ref (vector-ref m 1) 0) (* 10.0 (vector-ref (vector-ref m 2) 0))))
(define (pr-array-given-three-rows-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (display (pr-array-given-three-rows-f (vector r q r) 7.0)) (display " ") (display (pr-array-given-three-rows-f (vector r r q) 6.0)) (display " ") (display (pr-array-given-three-rows-f (vector r r r) 5.0)) (display " ") (display (pr-array-given-three-rows-f (vector q r r) 4.0))) (newline) 0)
(pr-array-given-three-rows-run)

;; pr-array-given-by-a-closure: what a closure gives, and a vector made in each round of a loop
(display "pr-array-given-by-a-closure") (newline)
(define (pr-array-given-by-a-closure-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-array-given-by-a-closure-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (let ((g (lambda () (vector r r)))) (display (pr-array-given-by-a-closure-f (g) 7.0))) (do ((i 0 (+ i 1))) ((= i 3)) (let ((t (make-vector 2 (* 1.0 i)))) (display " ") (display (pr-array-given-by-a-closure-f (vector t t) (+ i 7.0)))))) (newline) 0)
(pr-array-given-by-a-closure-run)

;; pr-array-in-an-array: arrays of arrays, both with the row
(display "pr-array-in-an-array") (newline)
(define (pr-array-in-an-array-f z x) (vector-set! (vector-ref (vector-ref z 1) 0) 0 x) (vector-ref (vector-ref (vector-ref z 0) 0) 0))
(define (pr-array-in-an-array-pair r) (vector r r))
(define (pr-array-in-an-array-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (display (pr-array-in-an-array-f (vector (vector r) (vector r)) 7.0)) (display " ") (display (pr-array-in-an-array-f (vector (pr-array-in-an-array-pair r) (pr-array-in-an-array-pair r)) 8.0)) (display " ") (display (pr-array-in-an-array-f (vector (pr-array-in-an-array-pair r) (pr-array-in-an-array-pair q)) 9.0))) (newline) 0)
(pr-array-in-an-array-run)

;; pr-rows-of-another-array: an array that has the rows of another one, in which one vector is every row: by vector-copy, by vector-map with a lambda and with a function's name
(display "pr-rows-of-another-array") (newline)
(define (pr-rows-of-another-array-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-rows-of-another-array-same v) v)
(define (pr-rows-of-another-array-marked! v) (vector-set! v 1 3.0) v)
(define (pr-rows-of-another-array-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (let ((a (vector r r)) (b (make-vector 2 q))) (display (pr-rows-of-another-array-f (vector-copy a) 7.0)) (display " ") (display (pr-rows-of-another-array-f (vector-map (lambda (v) v) a) 8.0)) (display " ") (display (pr-rows-of-another-array-f (vector-map pr-rows-of-another-array-same b) 9.0)) (display " ") (display (pr-rows-of-another-array-f (vector-map pr-rows-of-another-array-marked! b) 4.0)) (display " ") (display (vector-ref (vector-ref b 0) 0)) (display " ") (display (pr-rows-of-another-array-f (vector-copy (vector r q)) 5.0)) (display " ") (display (pr-rows-of-another-array-f (vector-map pr-rows-of-another-array-same (vector r q)) 6.0)))) (newline) 0)
(pr-rows-of-another-array-run)

;; pr-rows-of-another-array-by-a-loop: ... by a loop, a name for the row in it, a function, a function for each row
(display "pr-rows-of-another-array-by-a-loop") (newline)
(define (pr-rows-of-another-array-by-a-loop-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-rows-of-another-array-by-a-loop-rows! b a n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i (vector-ref a i))))
(define (pr-rows-of-another-array-by-a-loop-put! b i v) (vector-set! b i v))
(define (pr-rows-of-another-array-by-a-loop-row a i) (vector-ref a i))
(define (pr-rows-of-another-array-by-a-loop-rows-by-put! b a n) (do ((i 0 (+ i 1))) ((= i n)) (pr-rows-of-another-array-by-a-loop-put! b i (pr-rows-of-another-array-by-a-loop-row a i))))
(define (pr-rows-of-another-array-by-a-loop-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (let ((a (vector r r)) (b (vector q q)) (c (vector q q)) (d (vector q q)) (e (vector q q))) (do ((i 0 (+ i 1))) ((= i 2)) (vector-set! b i (vector-ref a i))) (do ((i 0 (+ i 1))) ((= i 2)) (let ((v (vector-ref a i))) (vector-set! c i v))) (pr-rows-of-another-array-by-a-loop-rows! d a 2) (pr-rows-of-another-array-by-a-loop-rows-by-put! e a 2) (display (pr-rows-of-another-array-by-a-loop-f b 7.0)) (display " ") (display (pr-rows-of-another-array-by-a-loop-f c 8.0)) (display " ") (display (pr-rows-of-another-array-by-a-loop-f d 9.0)) (display " ") (display (pr-rows-of-another-array-by-a-loop-f e 4.0)))) (newline) 0)
(pr-rows-of-another-array-by-a-loop-run)

;; pr-one-row-again-and-again: a function that puts one vector into every place, itself or by another one
(display "pr-one-row-again-and-again") (newline)
(define (pr-one-row-again-and-again-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-one-row-again-and-again-put-all! b r n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i r)))
(define (pr-one-row-again-and-again-both! b r n) (pr-one-row-again-and-again-put-all! b r n))
(define (pr-one-row-again-and-again-filled r q n) (let ((b (make-vector n q))) (pr-one-row-again-and-again-put-all! b r n) b))
(define (pr-one-row-again-and-again-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (let ((b (make-vector 2 (make-vector 3 0.0))) (c (vector q q))) (pr-one-row-again-and-again-put-all! b r 2) (pr-one-row-again-and-again-both! c r 2) (display (pr-one-row-again-and-again-f b 7.0)) (display " ") (display (pr-one-row-again-and-again-f c 8.0)) (display " ") (display (pr-one-row-again-and-again-f (pr-one-row-again-and-again-filled r q 2) 9.0)))) (newline) 0)
(pr-one-row-again-and-again-run)

;; pr-array-of-another-length: an array of rows in two places that is given another one, of another length
(display "pr-array-of-another-length") (newline)
(define (pr-array-of-another-length-f m x) (vector-set! (vector-ref m 1) 0 x) (vector-ref (vector-ref m 0) 0))
(define (pr-array-of-another-length-filled r n) (make-vector n r))
(define (pr-array-of-another-length-run) (let ((r (make-vector 3 1.0)) (q (make-vector 3 2.0))) (vector-set! q 1 0.5) (let ((b (vector q q))) (display (pr-array-of-another-length-f b 7.0)) (set! b (pr-array-of-another-length-filled r 3)) (display " ") (display (pr-array-of-another-length-f b 8.0)) (display " ") (display (vector-ref (vector-ref b 2) 0)))) (newline) 0)
(pr-array-of-another-length-run)

;; pr-array-by-map-of-a-made-one: an array without a name, by vector-map from one that has what a function made of the vectors
(display "pr-array-by-map-of-a-made-one") (newline)
(define (pr-array-by-map-of-a-made-one-made a b) (vector a b))
(define (pr-array-by-map-of-a-made-one-written z) (vector-set! (vector-ref (vector-ref z 0) 0) 0 5.5) 0)
(define (pr-array-by-map-of-a-made-one-f v w) (begin (pr-array-by-map-of-a-made-one-written (vector-map (lambda (r) r) (vector (pr-array-by-map-of-a-made-one-made v w)))) (vector-ref v 0)))
(define (pr-array-by-map-of-a-made-one-run) (display (pr-array-by-map-of-a-made-one-f (make-vector 4 0.25) (make-vector 4 0.5))) (newline))
(pr-array-by-map-of-a-made-one-run)
