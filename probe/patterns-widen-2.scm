;; Small programs, one form each: a number that starts as an integer and turns out to be a real, after the place where it is used, or in one of the places that hold it.
;; Each prints its name and then its values; the names it defines
;; carry the program's name in front.

;; qn-read-before
(display "qn-read-before") (newline)
(define (qn-read-before-f n) (let loop ((i 0) (s 0) (x 0)) (if (= i n) s (loop (+ i 1) (+ s x) (+ x 0.5)))))
(display (qn-read-before-f 3))
(newline)

;; qn-read-before-in-do
(display "qn-read-before-in-do") (newline)
(define (qn-read-before-in-do-f n) (do ((i 0 (+ i 1)) (s 0 (+ s x)) (x 0 (+ x 0.5))) ((= i n) s)))
(display (qn-read-before-in-do-f 3))
(newline)

;; qn-read-before-set
(display "qn-read-before-set") (newline)
(define (qn-read-before-set-f n) (let ((s 0) (x 0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s x)) (set! x (+ x 0.5))) s))
(display (qn-read-before-set-f 3))
(newline)

;; qn-element-later
(display "qn-element-later") (newline)
(define (qn-element-later-g n)
  (let ((v (make-vector 3 0)) (s 0))
    (do ((i 0 (+ i 1)))
        ((= i 3))
      (set! s (+ s (vector-ref v i)))
      (vector-set! v i (* i 0.5))
      (set! s (+ s (vector-ref v i))))
    s))
(display (qn-element-later-g 3))
(newline)

;; qn-one-after-another
(display "qn-one-after-another") (newline)
(define (qn-one-after-another-f n)
  (let ((a 0) (b 0) (c 0))
    (do ((i 0 (+ i 1))) ((= i n)) (set! a (+ a b)) (set! b (+ b c)) (set! c 0.25))
    (+ a (* 100 b))))
(display (qn-one-after-another-f 5))
(newline)

;; qn-five-calls
(display "qn-five-calls") (newline)
(define (qn-five-calls-a n) (+ 1 (qn-five-calls-b n)))
(define (qn-five-calls-b n) (+ 1 (qn-five-calls-c n)))
(define (qn-five-calls-c n) (+ 1 (qn-five-calls-d n)))
(define (qn-five-calls-d n) (+ 1 (qn-five-calls-e n)))
(define (qn-five-calls-e n) (* n 0.5))
(display (qn-five-calls-a 3))
(newline)

;; qn-lambda-of-both
(display "qn-lambda-of-both") (newline)
(define (qn-lambda-of-both-f) (let ((g (lambda (x) (+ x 1)))) (+ (g 2) (g 2.5))))
(display (qn-lambda-of-both-f))
(newline)

;; qn-top-level
(display "qn-top-level") (newline)
(define qn-top-level-s 0)
(define qn-top-level-x 0)
(define (qn-top-level-step!) (set! qn-top-level-s (+ qn-top-level-s qn-top-level-x)) (set! qn-top-level-x (+ qn-top-level-x 0.5)))
(qn-top-level-step!)
(qn-top-level-step!)
(qn-top-level-step!)
(display qn-top-level-s)
(newline)

;; qn-closure-counts
(display "qn-closure-counts") (newline)
(define (qn-closure-counts-f n) (let ((s 0) (x 0)) (for-each (lambda (k) (set! s (+ s x)) (set! x (+ x (* k 0.5)))) (list 1 2 3)) s))
(display (qn-closure-counts-f 3))
(newline)

;; qn-closures-of-one
(display "qn-closures-of-one") (newline)
(define (qn-closures-of-one-f n)
  (let ((x 0) (y 0))
    (let ((add! (lambda () (set! y (+ y x)))) (step! (lambda () (set! x (+ x 0.5)))))
      (step!)
      (add!)
      (step!)
      (add!)
      y)))
(display (qn-closures-of-one-f 3))
(newline)

;; qn-means
(display "qn-means") (newline)
(define (qn-means-f n) (let loop ((i 0) (a 0) (b 1)) (if (= i n) a (loop (+ i 1) b (/ (+ a b) 2)))))
(display (qn-means-f 4))
(newline)

;; qn-shifted
(display "qn-shifted") (newline)
(define (qn-shifted-f n) (do ((i 0 (+ i 1)) (a 0 b) (b 0 c) (c 0 d) (d 0 (+ d 0.5))) ((= i n) a)))
(display (qn-shifted-f 6))
(newline)

;; qn-arguments-in-turn
(display "qn-arguments-in-turn") (newline)
(define (qn-arguments-in-turn-g a b c) (if (> a 0) (qn-arguments-in-turn-g (- a 1) c b) b))
(define (qn-arguments-in-turn-f) (qn-arguments-in-turn-g 3 1 0.5))
(display (qn-arguments-in-turn-f))
(newline)

;; qn-in-a-table
(display "qn-in-a-table") (newline)
(define (qn-in-a-table-f n)
  (let ((h (make-hash)) (t 0))
    (hash-set! h 1 0)
    (do ((i 0 (+ i 1))) ((= i n)) (set! t (hash-ref h 1)) (hash-set! h 1 (+ t 0.5)))
    t))
(display (qn-in-a-table-f 4))
(newline)

;; qn-halves
(display "qn-halves") (newline)
(define (qn-halves-f n)
  (let ((lo 0) (hi 1))
    (do ((i 0 (+ i 1))) ((= i n)) (let ((mid (/ (+ lo hi) 2))) (if (> (* mid mid) 0.5) (set! hi mid) (set! lo mid))))
    (+ lo hi)))
(display (qn-halves-f 5))
(newline)

;; qn-one-of-two
(display "qn-one-of-two") (newline)
(define (qn-one-of-two-f n)
  (let ((s 0) (x 0))
    (do ((i 0 (+ i 1))) ((= i n)) (let ((y (if (> i 1) x 2))) (set! s (+ s y))) (set! x (+ x 0.5)))
    s))
(display (qn-one-of-two-f 4))
(newline)

;; qn-index-and-value
(display "qn-index-and-value") (newline)
(define (qn-index-and-value-f x v) (let ((i 0)) (let ((k (+ i 1))) (let ((y i)) (set! y (+ y x)) (+ y (vector-ref v k))))))
(display (qn-index-and-value-f 2.5 (vector 1 2 3 4 5 6 7)))
(newline)

;; qn-index-and-element
(display "qn-index-and-element") (newline)
(define (qn-index-and-element-f x)
  (let ((i 2)) (let ((k (+ i 1)) (v (make-vector 3 i))) (vector-set! v 0 x) (+ (vector-ref v 0) (vector-ref v 1) k))))
(display (qn-index-and-element-f 2.5))
(newline)

;; qn-index-under-a-real
(display "qn-index-under-a-real") (newline)
(define (qn-index-under-a-real-f x v) (let ((g (lambda (i) (if (< i x) (vector-ref v (+ i 1)) 0)))) (+ (g 1) (g 2) (g 3))))
(display (qn-index-under-a-real-f 2.5 (vector 1 2 3 4 5 6 7)))
(newline)

;; qn-index-handed-on
(display "qn-index-handed-on") (newline)
(define (qn-index-handed-on-g i x v) (let ((j (+ i 1))) (if (< i x) (vector-ref v j) 0)))
(define (qn-index-handed-on-f x v) (+ (qn-index-handed-on-g 1 x v) (qn-index-handed-on-g 2 x v) (qn-index-handed-on-g 3 x v)))
(display (qn-index-handed-on-f 2.5 (vector 1 2 3 4 5 6 7)))
(newline)

;; qn-quotients
(display "qn-quotients") (newline)
(define (qn-quotients-f n) (let loop ((k 1) (t 1) (s 0)) (if (> k n) s (loop (+ k 1) (/ t (+ k 1)) (+ s t)))))
(display (qn-quotients-f 5))
(newline)

;; qn-variance
(display "qn-variance") (newline)
(define (qn-variance-mean v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) (/ s n)) (set! s (+ s (vector-ref v i))))))
(define (qn-variance-var v n)
  (let ((m 0) (s 0))
    (set! m (qn-variance-mean v n))
    (do ((i 0 (+ i 1))) ((= i n) (/ s n)) (let ((d (- (vector-ref v i) m))) (set! s (+ s (* d d)))))))
(display (qn-variance-var (vector 1 2 3 4) 4))
(newline)

;; qn-by-turns
(display "qn-by-turns") (newline)
(define (qn-by-turns-g k) (if (= k 0) 0 (qn-by-turns-h (- k 1))))
(define (qn-by-turns-h k) (if (= k 0) 0.5 (qn-by-turns-g (- k 1))))
(display (qn-by-turns-g 3))
(display " ")
(display (qn-by-turns-g 4))
(newline)

;; qn-lambda-replaced
(display "qn-lambda-replaced") (newline)
(define (qn-lambda-replaced-f) (let ((g (lambda (x) (+ x 1)))) (set! g (lambda (y) (* y 2))) (g 2.5)))
(display (qn-lambda-replaced-f))
(newline)

;; qn-lambda-given-a-real
(display "qn-lambda-given-a-real") (newline)
(define (qn-lambda-given-a-real-app h x) (h x))
(define (qn-lambda-given-a-real-f) (qn-lambda-given-a-real-app (lambda (k) (+ k 1)) 2.5))
(display (qn-lambda-given-a-real-f))
(newline)

;; qn-lambdas-given-both
(display "qn-lambdas-given-both") (newline)
(define (qn-lambdas-given-both-app h x) (h x))
(define (qn-lambdas-given-both-f) (+ (qn-lambdas-given-both-app (lambda (k) (+ k 1)) 2) (qn-lambdas-given-both-app (lambda (k) (* k 2)) 2.5)))
(display (qn-lambdas-given-both-f))
(newline)

;; qn-vector-given-back
(display "qn-vector-given-back") (newline)
(define (qn-vector-given-back-mk n) (make-vector n 0))
(define (qn-vector-given-back-f)
  (let ((v (qn-vector-given-back-mk 3)) (s 0)) (do ((k 0 (+ k 1))) ((= k 2)) (set! s (+ s (vector-ref v 0))) (vector-set! v 0 0.5)) s))
(display (qn-vector-given-back-f))
(newline)

;; qn-promise
(display "qn-promise") (newline)
(define (qn-promise-f n) (let ((p (delay (qn-promise-g n)))) (+ (force p) 1)))
(define (qn-promise-g n) (* n 0.5))
(display (qn-promise-f 3))
(newline)

;; qn-row-later
(display "qn-row-later") (newline)
(define (qn-row-later-f n)
  (let ((m (make-vector 2 (vector 0 0))) (s 0))
    (do ((k 0 (+ k 1)))
        ((= k 2))
      (set! s (+ s (vector-ref (vector-ref m 0) 1)))
      (vector-set! m 0 (vector 0 (+ k 0.5))))
    s))
(display (qn-row-later-f 1))
(newline)

;; qn-inner-define
(display "qn-inner-define") (newline)
(define (qn-inner-define-f a) (let ((t 0)) (define (up d) (set! t (+ t d)) t) (up 1) (up a) (up 1)))
(display (qn-inner-define-f 0.5))
(newline)

;; qn-closure-reads
(display "qn-closure-reads") (newline)
(define (qn-closure-reads-f a) (let ((t 0)) (let ((peek (lambda () t))) (let ((u (peek))) (set! t a) (+ u (peek))))))
(display (qn-closure-reads-f 0.5))
(newline)

;; qn-made-one-of-two
(display "qn-made-one-of-two") (newline)
(define (qn-made-one-of-two-mk n c) (if c (make-vector n 0) (make-vector n 0.5)))
(define (qn-made-one-of-two-f)
  (let ((v (qn-made-one-of-two-mk 3 #t)) (w (qn-made-one-of-two-mk 3 #f))) (vector-set! v 0 0.25) (+ (vector-ref v 0) (vector-ref w 1) (vector-ref v 1))))
(display (qn-made-one-of-two-f))
(newline)

;; qn-rows-made
(display "qn-rows-made") (newline)
(define (qn-rows-made-mk n) (make-vector 2 (make-vector n 0)))
(define (qn-rows-made-f)
  (let ((m (qn-rows-made-mk 3)))
    (vector-set! (vector-ref m 0) 1 0.25)
    (+ (vector-ref (vector-ref m 0) 1) (vector-ref (vector-ref m 1) 2))))
(display (qn-rows-made-f))
(newline)

;; qn-filled-by-a-function
(display "qn-filled-by-a-function") (newline)
(define (qn-filled-by-a-function-fill! v x n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i x)))
(define (qn-filled-by-a-function-f) (let ((v (make-vector 3 0)) (x 0)) (set! x (+ x 0.5)) (qn-filled-by-a-function-fill! v x 3) (vector-ref v 2)))
(define (qn-filled-by-a-function-g) (let ((v (make-vector 3 0))) (qn-filled-by-a-function-fill! v 2 3) (vector-ref v 2)))
(display (qn-filled-by-a-function-f))
(display " ")
(display (qn-filled-by-a-function-g))
(newline)

;; qn-vector-in-a-table
(display "qn-vector-in-a-table") (newline)
(define (qn-vector-in-a-table-f)
  (let ((h (make-hash)) (s 0))
    (hash-set! h 0 (vector 0 0))
    (do ((k 0 (+ k 1)))
        ((= k 3))
      (set! s (+ s (vector-ref (hash-ref h 0) 0)))
      (vector-set! (hash-ref h 0) 0 (+ s 0.5)))
    s))
(display (qn-vector-in-a-table-f))
(newline)

;; qn-composed
(display "qn-composed") (newline)
(define (qn-composed-compose f g) (lambda (x) (f (g x))))
(define (qn-composed-inc k) (+ k 1))
(define (qn-composed-half k) (/ k 2))
(display ((qn-composed-compose qn-composed-inc qn-composed-half) 3))
(display " ")
(display ((qn-composed-compose qn-composed-half qn-composed-inc) 3))
(newline)

;; qn-memo-table
(display "qn-memo-table") (newline)
(define-macro (memo t k e)
  `(let ((kk ,k)) (if (hash-has-key? ,t kk) (hash-ref ,t kk) (begin (hash-set! ,t kk ,e) (hash-ref ,t kk)))))
(define qn-memo-table-table (make-hash))
(define (qn-memo-table-f k) (memo qn-memo-table-table k (if (= k 0) 0 (+ (qn-memo-table-f (- k 1)) 0.5))))
(display (qn-memo-table-f 5))
(newline)

;; qn-smaller
(display "qn-smaller") (newline)
(define (qn-smaller-f a b) (if (< a b) a b))
(display (qn-smaller-f 1 2))
(display " ")
(display (qn-smaller-f 0.5 2))
(display " ")
(display (qn-smaller-f 3 2.5))
(newline)

;; qn-largest
(display "qn-largest") (newline)
(define (qn-largest-scan v n)
  (let ((best 0) (arg 0))
    (do ((i 0 (+ i 1))) ((= i n)) (let ((x (vector-ref v i))) (if (> x best) (begin (set! best x) (set! arg i)))))
    (vector-ref v arg)))
(display (qn-largest-scan (vector 0.5 2.5 1.5) 3))
(display " ")
(display (qn-largest-scan (vector 3 1 2) 3))
(newline)

;; qn-clipped
(display "qn-clipped") (newline)
(define (qn-clipped-clip x lo hi) (max lo (min hi x)))
(define (qn-clipped-f n) (do ((i 0 (+ i 1)) (s 0 (+ s (qn-clipped-clip (* i 0.75) 0 2)))) ((= i n) s)))
(display (qn-clipped-f 5))
(newline)

;; qn-row-written
(display "qn-row-written") (newline)
(define (qn-row-written-f n)
  (let ((y 0) (t 0))
    (do ((i 0 (+ i 1)))
        ((= i n))
      (let ((q (vector (vector 1 2) (vector 3 4))))
        (vector-set! (vector-ref q 1) 0 y)
        (set! t (+ t (vector-ref (vector-ref q 1) 0) (vector-ref (vector-ref q 0) 0))))
      (set! y (+ y 0.25)))
    t))
(display (qn-row-written-f 4))
(newline)

;; qn-rows-of-a-function
(display "qn-rows-of-a-function") (newline)
(define (qn-rows-of-a-function-row a b) (vector a b))
(define (qn-rows-of-a-function-f n)
  (let ((y 0) (t 0))
    (do ((i 0 (+ i 1)))
        ((= i n))
      (let ((q (vector (qn-rows-of-a-function-row 1 2) (qn-rows-of-a-function-row y 3))))
        (set! t (+ t (vector-ref (vector-ref q 1) 0) (vector-ref (vector-ref q 0) 0))))
      (set! y (+ y 0.25)))
    t))
(display (qn-rows-of-a-function-f 4))
(newline)

;; qn-vector-replaced
(display "qn-vector-replaced") (newline)
(define (qn-vector-replaced-f n)
  (let ((v (make-vector n 0.5)))
    (set! v (make-vector n 1))
    (vector-set! v 1 0.25)
    (+ (vector-ref v 0) (vector-ref v 1))))
(display (qn-vector-replaced-f 3))
(newline)

;; qn-vector-replaced-by-one-made
(display "qn-vector-replaced-by-one-made") (newline)
(define (qn-vector-replaced-by-one-made-f n) (let ((v (vector 0.5 1.5))) (if (> n 2) (set! v (vector 1 2))) (vector-ref v 1)))
(display (qn-vector-replaced-by-one-made-f 3))
(display " ")
(display (qn-vector-replaced-by-one-made-f 1))
(newline)

;; qn-vector-of-two
(display "qn-vector-of-two") (newline)
(define (qn-vector-of-two-f n) (let ((v (if (> n 2) (make-vector n 1) (make-vector n 0.5)))) (vector-ref v 0)))
(display (qn-vector-of-two-f 3))
(display " ")
(display (qn-vector-of-two-f 1))
(newline)

;; qn-three-rows
(display "qn-three-rows") (newline)
(define (qn-three-rows-quad a b c) (vector a b c))
(define (qn-three-rows-f n)
  (let ((m (qn-three-rows-quad (make-vector n 0.5) (make-vector n 2) (make-vector n 1))))
    (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 2) 0))))
(display (qn-three-rows-f 3))
(newline)

;; qn-rows-named
(display "qn-rows-named") (newline)
(define (qn-rows-named-f n)
  (let* ((a (make-vector n 0.5)) (b (make-vector n 2)) (m (vector a b)))
    (+ (vector-ref (vector-ref m 0) 0) (vector-ref (vector-ref m 1) 0) (vector-ref b 1))))
(display (qn-rows-named-f 3))
(newline)

;; qn-vector-of-the-top-level
(display "qn-vector-of-the-top-level") (newline)
(define qn-vector-of-the-top-level-g (make-vector 3 0))
(define (qn-vector-of-the-top-level-grow! n) (set! qn-vector-of-the-top-level-g (make-vector n 0)) (vector-set! qn-vector-of-the-top-level-g 0 0.5))
(define (qn-vector-of-the-top-level-f n) (qn-vector-of-the-top-level-grow! n) (+ (vector-ref qn-vector-of-the-top-level-g 0) (vector-length qn-vector-of-the-top-level-g)))
(display (qn-vector-of-the-top-level-f 5))
(newline)

;; qn-vectors-in-a-table
(display "qn-vectors-in-a-table") (newline)
(define (qn-vectors-in-a-table-f n)
  (let ((h (make-hash)))
    (hash-set! h 0 (if (> n 2) (vector 1 2) (vector 0.5 1.5)))
    (hash-set! h 1 (vector 3 4))
    (+ (vector-ref (hash-ref h 0) 0) (vector-ref (hash-ref h 1) 0))))
(display (qn-vectors-in-a-table-f 3))
(display " ")
(display (qn-vectors-in-a-table-f 1))
(newline)

;; qn-vector-of-two-handed
(display "qn-vector-of-two-handed") (newline)
(define (qn-vector-of-two-handed-sum v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) s)))
(define (qn-vector-of-two-handed-f n) (+ (qn-vector-of-two-handed-sum (if (> n 2) (make-vector n 1) (make-vector n 0.5)) n) (qn-vector-of-two-handed-sum (vector 1 2 3) 3)))
(display (qn-vector-of-two-handed-f 3))
(display " ")
(display (qn-vector-of-two-handed-f 1))
(newline)

;; qn-rows-of-two
(display "qn-rows-of-two") (newline)
(define (qn-rows-of-two-rows n)
  (let ((m (make-vector n (make-vector 2 0))))
    (do ((i 0 (+ i 1))) ((= i n) m) (vector-set! m i (if (even? i) (vector i 1) (vector (* 0.5 i) 2))))))
(define (qn-rows-of-two-f n) (let ((m (qn-rows-of-two-rows n))) (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 2) 0))))
(display (qn-rows-of-two-f 3))
(newline)

;; qn-rows-of-two-lengths
(display "qn-rows-of-two-lengths") (newline)
(define (qn-rows-of-two-lengths-ragged) (vector (vector 1 2) (vector 1 2 3)))
(define (qn-rows-of-two-lengths-f)
  (let ((m (qn-rows-of-two-lengths-ragged)))
    (+ (vector-length (vector-ref m 0)) (vector-length (vector-ref m 1)) (vector-ref (vector-ref m 1) 2))))
(display (qn-rows-of-two-lengths-f))
(newline)

;; qn-rows-of-two-lengths-and-types
(display "qn-rows-of-two-lengths-and-types") (newline)
(define (qn-rows-of-two-lengths-and-types-f)
  (let ((m (vector (vector 1 2) (vector 1.5 2 3))))
    (+ (vector-length (vector-ref m 0)) (vector-ref (vector-ref m 0) 1) (vector-ref (vector-ref m 1) 0))))
(display (qn-rows-of-two-lengths-and-types-f))
(newline)

;; qn-index-in-a-vector
(display "qn-index-in-a-vector") (newline)
(define (qn-index-in-a-vector-f v b) (let ((a (vector 0 v b))) (+ (vector-ref a v) (vector-ref a 2))))
(display (qn-index-in-a-vector-f 1 2.5))
(newline)

;; qn-rows-handed-and-written
(display "qn-rows-handed-and-written") (newline)
(define (qn-rows-handed-and-written-f r s)
  (let ((a (vector r s))) (vector-set! (vector-ref a 0) 1 0.5) (+ (vector-ref r 1) (vector-ref (vector-ref a 1) 0))))
(define qn-rows-handed-and-written-v (vector 1 2))
(define qn-rows-handed-and-written-w (vector 3 4))
(display (qn-rows-handed-and-written-f qn-rows-handed-and-written-v qn-rows-handed-and-written-w))
(display " ")
(display (vector-ref qn-rows-handed-and-written-v 1))
(newline)

;; qn-vector-in-turn
(display "qn-vector-in-turn") (newline)
(define (qn-vector-in-turn-f n)
  (let loop ((i 0) (v (make-vector 3 0)))
    (if (= i n) (+ (vector-ref v 0) (vector-ref v 2)) (loop (+ i 1) (make-vector 3 (* 0.5 i))))))
(display (qn-vector-in-turn-f 4))
(newline)

;; qn-rows-in-turn
(display "qn-rows-in-turn") (newline)
(define (qn-rows-in-turn-f n x)
  (let loop ((i 0) (m (vector (vector 0 0) (vector 0 0))))
    (if (= i n) (vector-ref (vector-ref m 1) 0) (loop (+ i 1) (vector (vector i 1) (vector (* x i) 2))))))
(display (qn-rows-in-turn-f 3 0.25))
(newline)
