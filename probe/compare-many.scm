;; (< a b c) asks for every two that stand side by side, and each of a, b and c may be any expression: one that
;; does something, or takes long, is evaluated once, and all of them are, in order, whatever the first two say.
;;[ja] 3 つ以上を並べた比較。どの位置にも任意の式が来る。関数の呼び出しや副作用のある式も評価は 1 度だけで、先の比較が偽でも、
;;[ja] 残りの式は全部評価される。
(define calls (vector 0 0 0))
(define (say! k v) (vector-set! calls k (+ (* 10 (vector-ref calls k)) 1)) v)
(define (count! n) (set! n (+ n 1)) n)

;; arithmetic, and reading, in the middle and at the end
(define (inside? i j n) (if (< -1 (+ i j) n) 1 0))
(define (ordered v n)
  (do ((i 1 (+ i 1)) (c 0 (if (<= (vector-ref v (- i 1)) (vector-ref v i) (vector-ref v (+ i 1))) (+ c 1) c)))
      ((= i (- n 1)) c)))
(define (four a b) (cond ((< a (* 2 a) (+ a b) (* b b)) 1) ((> (* 2 a) a (- a b) (- 0 b)) 2) ((= a b (+ a 0) (- b 0)) 3) (else 4)))
(define (real-range x) (and (<= 0.0 (* x x) 2.0) (< 0 (/ x 2) 1)))

;; what takes long, or does something: once, and in order
(define (between lo x hi) (if (< (say! 0 lo) (say! 1 x) (say! 2 hi)) 1 0))
(define (rising a)
  (let ((k 0))
    (let ((next! (lambda () (set! k (+ k a)) k)))
      (+ (if (< (next!) (next!) (next!)) 10 20) (if (<= k (next!) k) 1 2)))))
(define (by-root x) (if (< 1 (sqrt x) (exp 1.0)) 1 0))

;; letters and words
(define (letter? c) (char<=? #\a (char-downcase c) #\z))
(define (sorted? a b) (and (string<? a (string-append a "b") b) (string=? a (string-append a "") a)))

;; as the test of a loop, as its value, and as an argument
(define (walk n)
  (do ((i 0 (+ i 1)) (s 0 (+ s i))) ((not (<= 0 (* i i) n)) s)))
(define (walk-calls n)
  (let loop ((i 0) (s 0)) (if (< -1 (say! 0 i) n) (loop (+ i 1) (+ s (if (<= 1 (- i 1) 3) 100 1))) s)))
(define (both a b c) (and (> a 0) (not (< a (+ b 1) c))))

(define-macro (show . xs) `(begin ,@(apply append (map (lambda (x) `((display ,x) (display " "))) xs)) (newline)))
(define (show-calls)
  (show (vector-ref calls 0) (vector-ref calls 1) (vector-ref calls 2))
  (do ((k 0 (+ k 1))) ((= k 3)) (vector-set! calls k 0)))
(define (main)
  (show (inside? 1 2 4) (inside? 1 2 3) (inside? -2 0 4) (inside? -2 1 4))
  (show (ordered (vector 1 2 2 5 4 6 7 8) 8) (ordered (vector 1.5 1.25 1.0 0.5) 4))
  (show (four 1 3) (four 1 2) (four 2 2) (four 3 1) (four 0 0))
  (show (if (real-range 0.5) 1 0) (if (real-range 1.5) 1 0) (if (real-range -0.5) 1 0))
  (show (between 1 2 3) (between 2 1 3) (between 1 3 2)) (show-calls)
  (show (rising 1) (rising -1) (rising 0) (by-root 4) (by-root 9) (by-root 0.5))
  (show (if (letter? #\q) 1 0) (if (letter? #\Q) 1 0) (if (letter? #\1) 1 0) (if (sorted? "a" "b") 1 0) (if (sorted? "b" "a") 1 0))
  (show (walk 50) (walk-calls 7)) (show-calls)
  (show (if (both 1 1 3) 1 0) (if (both 1 2 3) 1 0) (if (both 3 1 9) 1 0))
  0)
(main)
