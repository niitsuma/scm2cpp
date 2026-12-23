;; Small programs, one form each: folds over ranges, globals, strings, integer division, recursion, closures.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pm-rf-box
(define (pm-rf-box-f a m n) (let ((t 0.0)) (do ((i 0 (+ i 1))) ((= i (- m 2))) (do ((j 0 (+ j 1))) ((= j (- n 2))) (let ((s 0.0)) (do ((p i (+ p 1))) ((= p (+ i 3))) (do ((q j (+ q 1))) ((= q (+ j 3))) (set! s (+ s (vector-ref a (+ (* p n) q)))))) (set! t (+ (* 0.9 t) s))))) t))
(define (pm-rf-box-main) (let ((a (make-vector 80 0.0))) (do ((i 0 (+ i 1))) ((= i 80)) (vector-set! a i (* 1.0 (modulo (* i 7) 17)))) (display (pm-rf-box-f a 8 10)) (newline)) 0)

;; pm-rf-cond-inside
(define (pm-rf-cond-inside-f v n) (let ((t 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((> k i)) (if (> (vector-ref v k) (vector-ref v i)) (set! s (+ s (vector-ref v k))))) (set! t (+ t s)))) t))
(define (pm-rf-cond-inside-main) (let ((v (make-vector 12 0.0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 1.0 (modulo (* i 5) 12)))) (display (pm-rf-cond-inside-f v 12)) (newline)) 0)

;; pm-rf-huge-order
(define (pm-rf-huge-order-f v n w) (let ((t 0.0)) (do ((i 5 (+ i 1))) ((> (+ i w) n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k w)) (set! s (+ s (vector-ref v (+ i k))))) (set! t (+ t s)))) t))
(define (pm-rf-huge-order-main) (let ((v (make-vector 40 1e-3))) (vector-set! v 0 1e17) (display (pm-rf-huge-order-f v 40 3)) (newline)) 0)

;; pm-rf-huge-small
(define (pm-rf-huge-small-f v n w) (let ((t 0.0)) (do ((i 0 (+ i 1))) ((> (+ i w) n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k w)) (set! s (+ s (vector-ref v (+ i k))))) (set! t (max t s)))) t))
(define (pm-rf-huge-small-main) (let ((v (make-vector 40 1e-3))) (vector-set! v 0 1e17) (display (- (pm-rf-huge-small-f v 40 3) 1e17)) (newline) (vector-set! v 0 0.0) (display (pm-rf-huge-small-f v 40 3)) (newline)) 0)

;; pm-rf-int
(define (pm-rf-int-f v n) (let ((t 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((s 0)) (do ((k 0 (+ k 1))) ((> k i)) (set! s (+ s (vector-ref v k)))) (set! t (+ t (modulo s 7))))) t))
(define (pm-rf-int-main) (let ((v (make-vector 12 0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 100000 (modulo (* i 5) 12)))) (display (pm-rf-int-f v 12)) (newline)) 0)

;; pm-rf-max-inside
(define (pm-rf-max-inside-f v n) (let ((t 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((m 0.0)) (do ((k 0 (+ k 1))) ((> k i)) (set! m (max m (vector-ref v k)))) (set! t (+ t m)))) t))
(define (pm-rf-max-inside-main) (let ((v (make-vector 12 0.0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 1.0 (modulo (* i 5) 12)))) (display (pm-rf-max-inside-f v 12)) (newline)) 0)

;; pm-rf-outer-changes
(define (pm-rf-outer-changes-g v a b) (let ((s 0.0)) (do ((k a (+ k 1))) ((= k b)) (set! s (+ s (vector-ref v k)))) s))
(define (pm-rf-outer-changes-main) (let ((v (make-vector 10 1.0)) (t 0.0)) (do ((i 0 (+ i 1))) ((= i 10)) (set! t (+ t (pm-rf-outer-changes-g v 0 (+ i 1)))) (vector-set! v 0 (+ 1.0 i))) (display t) (newline)) 0)

;; pm-rf-reversed
(define (pm-rf-reversed-f v n) (let ((t 0.0)) (do ((a 0 (+ a 1))) ((= a n)) (do ((b 0 (+ b 1))) ((= b n)) (let ((s 0.0)) (do ((k a (+ k 1))) ((>= k b)) (set! s (+ s (vector-ref v k)))) (set! t (+ (* 0.9 t) s))))) t))
(define (pm-rf-reversed-main) (let ((v (make-vector 12 0.0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 1.0 i))) (display (pm-rf-reversed-f v 12)) (newline)) 0)

;; pm-rf-shift-both
(define (pm-rf-shift-both-f v n w o) (do ((i 0 (+ i 1))) ((> (+ i w) n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k w)) (set! s (+ s (* (vector-ref v (+ i k)) (vector-ref v (+ i k)))))) (vector-set! o i s))))
(define (pm-rf-shift-both-main) (let ((v (make-vector 30 0.0)) (o (make-vector 30 0.0))) (do ((i 0 (+ i 1))) ((= i 30)) (vector-set! v i (* 0.5 (modulo (* 5 i) 12)))) (pm-rf-shift-both-f v 30 4 o) (do ((i 0 (+ i 1))) ((= i 30)) (display (vector-ref o i)) (newline))) 0)

;; pm-rf-start-nonzero
(define (pm-rf-start-nonzero-f v lo n) (let ((t 0.0)) (do ((i lo (+ i 1))) ((= i n)) (let ((s 1.5)) (do ((k lo (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) (set! t (+ t (* i s))))) t))
(define (pm-rf-start-nonzero-main) (let ((v (make-vector 12 0.0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 1.0 i))) (display (pm-rf-start-nonzero-f v 3 12)) (newline)) 0)

;; pm-rf-vec-changes
(define (pm-rf-vec-changes-f v n) (let ((t 0.0)) (do ((i 1 (+ i 1))) ((= i n)) (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) (vector-set! v i s) (set! t (+ t s)))) t))
(define (pm-rf-vec-changes-main) (display (pm-rf-vec-changes-f (make-vector 10 1.0) 10)) (newline) 0)

;; pm-g-global-real-int
(define pm-g-global-real-int-acc 0)
(define (pm-g-global-real-int-add x) (set! pm-g-global-real-int-acc (+ pm-g-global-real-int-acc x)))
(define (pm-g-global-real-int-main) (pm-g-global-real-int-add 1.5) (pm-g-global-real-int-add 2.5) (pm-g-global-real-int-add 0.25) (display pm-g-global-real-int-acc) (newline) 0)

;; pm-g-global-shadow
(define pm-g-global-shadow-x 10)
(define (pm-g-global-shadow-f pm-g-global-shadow-x) (+ pm-g-global-shadow-x 1))
(define (pm-g-global-shadow-g) (let ((pm-g-global-shadow-x (+ pm-g-global-shadow-x 1))) (* pm-g-global-shadow-x 2)))
(define (pm-g-global-shadow-main) (display (pm-g-global-shadow-f 1)) (newline) (display (pm-g-global-shadow-g)) (newline) (display pm-g-global-shadow-x) (newline) 0)

;; pm-g-global-vec
(define pm-g-global-vec-tab (make-vector 5 0))
(define (pm-g-global-vec-fill n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! pm-g-global-vec-tab i (* i i))))
(define (pm-g-global-vec-main) (pm-g-global-vec-fill 5) (display (vector-ref pm-g-global-vec-tab 4)) (newline) (display (vector-length pm-g-global-vec-tab)) (newline) 0)

;; pm-s-char-loop
(define (pm-s-char-loop-cnt s c) (do ((i 0 (+ i 1)) (k 0 (if (char=? (string-ref s i) c) (+ k 1) k))) ((= i (string-length s)) k)))
(define (pm-s-char-loop-main) (display (pm-s-char-loop-cnt "banana" #\a)) (newline) (display (pm-s-char-loop-cnt "" #\a)) (newline) 0)

;; pm-s-cmp
(define (pm-s-cmp-main) (display (if (string=? "ab" (string-append "a" "b")) 1 0)) (newline) (display (if (string<? "ab" "b") 1 0)) (newline) 0)

;; pm-s-parse
(define (pm-s-parse-p s) (let lp ((i 0) (a 0)) (if (= i (string-length s)) a (lp (+ i 1) (+ (* a 10) (- (char->integer (string-ref s i)) 48))))))
(define (pm-s-parse-main) (display (pm-s-parse-p "12034")) (newline) 0)

;; pm-ackermann
(define (pm-ackermann-a m n) (cond ((= m 0) (+ n 1)) ((= n 0) (pm-ackermann-a (- m 1) 1)) (else (pm-ackermann-a (- m 1) (pm-ackermann-a m (- n 1))))))
(define (pm-ackermann-main) (display (pm-ackermann-a 2 3)) (newline) 0)

;; pm-atan2
(define (pm-atan2-main) (display (atan 1.0 -1.0)) (newline) (display (atan -1)) (newline) (display (atan 1 2)) (newline) 0)

;; pm-begin-value
(define (pm-begin-value-f x) (+ (begin (set! x (+ x 1)) x) (begin (set! x (* x 2)) 10)))
(define (pm-begin-value-main) (display (pm-begin-value-f 5)) (newline) 0)

;; pm-big-int
(define (pm-big-int-f n) (do ((i 0 (+ i 1)) (s 1 (modulo (* s 48271) 2147483647))) ((= i n) s)))
(define (pm-big-int-main) (display (pm-big-int-f 10)) (newline) (display (pm-big-int-f 1000)) (newline) 0)

;; pm-bubble
(define (pm-bubble-srt! v n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j (- n i 1))) (if (> (vector-ref v j) (vector-ref v (+ j 1))) (let ((t (vector-ref v j))) (vector-set! v j (vector-ref v (+ j 1))) (vector-set! v (+ j 1) t))))))
(define (pm-bubble-main) (let ((v (make-vector 9 0))) (do ((i 0 (+ i 1))) ((= i 9)) (vector-set! v i (modulo (* i 7) 9))) (pm-bubble-srt! v 9) (do ((i 0 (+ i 1))) ((= i 9)) (display (vector-ref v i)) (newline))) 0)

;; pm-case-many
(define (pm-case-many-f x) (case x ((1 2 3) 10) ((4) (display "four") (newline) 20) (else 30)))
(define (pm-case-many-main) (display (pm-case-many-f 2)) (newline) (display (pm-case-many-f 4)) (newline) (display (pm-case-many-f 9)) (newline) 0)

;; pm-chain-compare
(define (pm-chain-compare-f a b c) (cond ((< a b c) 1) ((= a b c) 2) ((>= a b c) 3) (else 4)))
(define (pm-chain-compare-main) (display (pm-chain-compare-f 1 2 3)) (newline) (display (pm-chain-compare-f 2 2 2)) (newline) (display (pm-chain-compare-f 3 2 2)) (newline) (display (pm-chain-compare-f 1 3 2)) (newline) 0)

;; pm-closure-counter
(define (pm-closure-counter-mk n) (let ((c n)) (lambda () (set! c (+ c 1)) c)))
(define (pm-closure-counter-main) (let ((a (pm-closure-counter-mk 0)) (b (pm-closure-counter-mk 10))) (a) (a) (b) (display (a)) (newline) (display (b)) (newline)) 0)

;; pm-compose
(define (pm-compose-comp f g) (lambda (x) (f (g x))))
(define (pm-compose-main) (let ((h (pm-compose-comp (lambda (x) (* x 2.0)) (lambda (x) (+ x 1.0))))) (display (h 3.0)) (newline) (display (h -1.0)) (newline)) 0)

;; pm-cond-arrow-else
(define (pm-cond-arrow-else-f x) (cond ((< x 0) -1) ((= x 0) 0) ((< x 10) (let ((y (* x 2))) (+ y 1))) (else 100)))
(define (pm-cond-arrow-else-main) (display (pm-cond-arrow-else-f -3)) (newline) (display (pm-cond-arrow-else-f 0)) (newline) (display (pm-cond-arrow-else-f 4)) (newline) (display (pm-cond-arrow-else-f 11)) (newline) 0)

;; pm-copy-independent
(define (pm-copy-independent-main) (let* ((a (make-vector 3 1.0)) (b (vector-copy a))) (vector-set! b 0 5.0) (display (vector-ref a 0)) (newline) (display (vector-ref b 0)) (newline)) 0)

;; pm-do-and-end
(define (pm-do-and-end-f v n) (do ((i 0 (+ i 1))) ((or (= i n) (> (vector-ref v i) 3.0)) i)))
(define (pm-do-and-end-main) (let ((v (make-vector 6 0.0))) (display (pm-do-and-end-f v 6)) (newline) (vector-set! v 2 7.0) (display (pm-do-and-end-f v 6)) (newline)) 0)

;; pm-empty-range-fold
(define (pm-empty-range-fold-f v lo hi) (do ((i lo (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((>= i hi) s)))
(define (pm-empty-range-fold-main) (let ((v (make-vector 10 0.0)) (t 0.0)) (do ((i 0 (+ i 1))) ((= i 10)) (vector-set! v i (* 1.0 i i))) (do ((a 0 (+ a 1))) ((= a 10)) (do ((b 0 (+ b 1))) ((= b 11)) (set! t (+ (* 0.5 t) (pm-empty-range-fold-f v a b))))) (display t) (newline) (display (pm-empty-range-fold-f v 5 2)) (newline)) 0)

;; pm-expt-forms
(define (pm-expt-forms-main) (display (expt 2 10)) (newline) (display (expt 2.0 0.5)) (newline) (display (expt 2 -1.0)) (newline) (display (expt -2.0 3)) (newline) 0)

;; pm-fact-20
(define (pm-fact-20-f n) (if (= n 0) 1 (* n (pm-fact-20-f (- n 1)))))
(define (pm-fact-20-main) (display (pm-fact-20-f 10)) (newline) (display (pm-fact-20-f 20)) (newline) 0)

;; pm-floor-neg
(define (pm-floor-neg-f x) (inexact->exact (floor x)))
(define (pm-floor-neg-main) (display (pm-floor-neg-f -2.5)) (newline) (display (pm-floor-neg-f 2.5)) (newline) (display (inexact->exact (truncate -2.5))) (newline) (display (inexact->exact (round 3.5))) (newline) 0)

;; pm-gcd-rec
(define (pm-gcd-rec-g a b) (if (= b 0) a (pm-gcd-rec-g b (modulo a b))))
(define (pm-gcd-rec-main) (display (pm-gcd-rec-g 1071 462)) (newline) (display (pm-gcd-rec-g 17 0)) (newline) 0)

;; pm-hash-loop
(define (pm-hash-loop-main) (let ((h (make-hash)) (s 0)) (do ((i 0 (+ i 1))) ((= i 20)) (hash-set! h (modulo i 7) (+ i (hash-ref h (modulo i 7) 0)))) (do ((k 0 (+ k 1))) ((= k 7)) (set! s (+ (* 2 s) (hash-ref h k 0)))) (display s) (newline)) 0)

;; pm-inner-after-expr
(define (pm-inner-after-expr-f x) (define y (* x 2)) (define (g z) (+ y z)) (define w (g 3)) (* w y))
(define (pm-inner-after-expr-main) (display (pm-inner-after-expr-f 5)) (newline) 0)

;; pm-let-same-name
(define (pm-let-same-name-f x) (let* ((x (+ x 1)) (x (* x 2)) (x (- x 3))) (let ((x (* x x)) (y x)) (+ x y))))
(define (pm-let-same-name-main) (display (pm-let-same-name-f 4)) (newline) 0)

;; pm-mutual
(define (pm-mutual-ev n) (if (= n 0) #t (pm-mutual-od (- n 1))))
(define (pm-mutual-od n) (if (= n 0) #f (pm-mutual-ev (- n 1))))
(define (pm-mutual-main) (display (if (pm-mutual-ev 10) 1 0)) (newline) (display (if (pm-mutual-od 10) 1 0)) (newline) 0)

;; pm-neg-div
(define (pm-neg-div-f a b) (+ (* 10000 (quotient a b)) (* 100 (remainder a b)) (modulo a b)))
(define (pm-neg-div-main) (display (pm-neg-div-f -7 2)) (newline) (display (pm-neg-div-f 7 -2)) (newline) (display (pm-neg-div-f -7 -2)) (newline) (display (modulo -1 5)) (newline) 0)

;; pm-nested-named
(define (pm-nested-named-f n) (let o ((i 0) (s 0)) (if (= i n) s (o (+ i 1) (let q ((j 0) (t s)) (if (> j i) t (q (+ j 1) (+ t (* i j)))))))))
(define (pm-nested-named-main) (display (pm-nested-named-f 6)) (newline) 0)

;; pm-nontail-named
(define (pm-nontail-named-f v n) (let lp ((i 0)) (if (= i n) 0.0 (+ (vector-ref v i) (* 2.0 (lp (+ i 1)))))))
(define (pm-nontail-named-main) (display (pm-nontail-named-f (make-vector 5 1.5) 5)) (newline) 0)

;; pm-not-eq
(define (pm-not-eq-f a b) (if (not (= a b)) (if (not (and (> a 1) (< b 3))) 1 2) 3))
(define (pm-not-eq-main) (display (pm-not-eq-f 1 1)) (newline) (display (pm-not-eq-f 2 1)) (newline) (display (pm-not-eq-f 0 1)) (newline) 0)

;; pm-param-set
(define (pm-param-set-f x) (set! x (+ x 1)) (* x 2))
(define (pm-param-set-g v x) (set! x (vector-ref v 0)) (vector-set! v 0 (+ x 1.0)) x)
(define (pm-param-set-main) (let ((a 5) (v (make-vector 2 3.5))) (display (pm-param-set-f a)) (newline) (display a) (newline) (display (pm-param-set-g v 1.0)) (newline) (display (vector-ref v 0)) (newline)) 0)

;; pm-precision
(define (pm-precision-main) (display (/ 1.0 3.0)) (newline) (display (* 1e10 1.5)) (newline) (display 1e-7) (newline) (display (sqrt 2)) (newline) (display (exp 1)) (newline) 0)

;; pm-range-min-window
(define (pm-range-min-window-f v n w o) (do ((i 0 (+ i 1))) ((= i n)) (let ((m -1e30)) (do ((j (max 0 (- i w)) (+ j 1))) ((> j i)) (if (> (vector-ref v j) m) (set! m (vector-ref v j)))) (vector-set! o i m))))
(define (pm-range-min-window-main) (let ((v (make-vector 12 0.0)) (o (make-vector 12 0.0))) (do ((i 0 (+ i 1))) ((= i 12)) (vector-set! v i (* 1.0 (modulo (* 5 i) 12)))) (pm-range-min-window-f v 12 3 o) (do ((i 0 (+ i 1))) ((= i 12)) (display (vector-ref o i)) (newline))) 0)

;; pm-sqrt-int
(define (pm-sqrt-int-f n) (sqrt n))
(define (pm-sqrt-int-main) (display (pm-sqrt-int-f 16)) (newline) (display (+ 1 (pm-sqrt-int-f 9))) (newline) (display (pm-sqrt-int-f 2)) (newline) 0)

;; pm-string-build
(define (pm-string-build-f n) (let lp ((i 0) (s "")) (if (= i n) s (lp (+ i 1) (string-append s (number->string i) ",")))))
(define (pm-string-build-main) (display (pm-string-build-f 5)) (newline) (display (string-length (pm-string-build-f 12))) (newline) 0)

;; pm-sum-squares-int
(define (pm-sum-squares-int-f n) (do ((i 0 (+ i 1)) (s 0 (+ s (* i i)))) ((= i n) s)))
(define (pm-sum-squares-int-main) (display (pm-sum-squares-int-f 100)) (newline) (display (pm-sum-squares-int-f 5000)) (newline) 0)

;; pm-swap-do
(define (pm-swap-do-f n) (do ((a 0 b) (b 1 (+ a b)) (i 0 (+ i 1))) ((= i n) a)))
(define (pm-swap-do-main) (display (pm-swap-do-f 10)) (newline) (display (pm-swap-do-f 40)) (newline) 0)

;; pm-swap-elems
(define (pm-swap-elems-sw! v i j) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t)))
(define (pm-swap-elems-main) (let ((v (make-vector 4 0))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! v i (* 10 i))) (pm-swap-elems-sw! v 0 3) (do ((i 0 (+ i 1))) ((= i 4)) (display (vector-ref v i)) (newline))) 0)

;; pm-unary-minus
(define (pm-unary-minus-f x y) (+ (- x) (- (- y)) (- x y 1) (- (* x y))))
(define (pm-unary-minus-main) (display (pm-unary-minus-f 3 4)) (newline) (display (pm-unary-minus-f 1.5 2.0)) (newline) 0)

(define (main)
  (display "pm-rf-box") (newline)
  (pm-rf-box-main)
  (display "pm-rf-cond-inside") (newline)
  (pm-rf-cond-inside-main)
  (display "pm-rf-huge-order") (newline)
  (pm-rf-huge-order-main)
  (display "pm-rf-huge-small") (newline)
  (pm-rf-huge-small-main)
  (display "pm-rf-int") (newline)
  (pm-rf-int-main)
  (display "pm-rf-max-inside") (newline)
  (pm-rf-max-inside-main)
  (display "pm-rf-outer-changes") (newline)
  (pm-rf-outer-changes-main)
  (display "pm-rf-reversed") (newline)
  (pm-rf-reversed-main)
  (display "pm-rf-shift-both") (newline)
  (pm-rf-shift-both-main)
  (display "pm-rf-start-nonzero") (newline)
  (pm-rf-start-nonzero-main)
  (display "pm-rf-vec-changes") (newline)
  (pm-rf-vec-changes-main)
  (display "pm-g-global-real-int") (newline)
  (pm-g-global-real-int-main)
  (display "pm-g-global-shadow") (newline)
  (pm-g-global-shadow-main)
  (display "pm-g-global-vec") (newline)
  (pm-g-global-vec-main)
  (display "pm-s-char-loop") (newline)
  (pm-s-char-loop-main)
  (display "pm-s-cmp") (newline)
  (pm-s-cmp-main)
  (display "pm-s-parse") (newline)
  (pm-s-parse-main)
  (display "pm-ackermann") (newline)
  (pm-ackermann-main)
  (display "pm-atan2") (newline)
  (pm-atan2-main)
  (display "pm-begin-value") (newline)
  (pm-begin-value-main)
  (display "pm-big-int") (newline)
  (pm-big-int-main)
  (display "pm-bubble") (newline)
  (pm-bubble-main)
  (display "pm-case-many") (newline)
  (pm-case-many-main)
  (display "pm-chain-compare") (newline)
  (pm-chain-compare-main)
  (display "pm-closure-counter") (newline)
  (pm-closure-counter-main)
  (display "pm-compose") (newline)
  (pm-compose-main)
  (display "pm-cond-arrow-else") (newline)
  (pm-cond-arrow-else-main)
  (display "pm-copy-independent") (newline)
  (pm-copy-independent-main)
  (display "pm-do-and-end") (newline)
  (pm-do-and-end-main)
  (display "pm-empty-range-fold") (newline)
  (pm-empty-range-fold-main)
  (display "pm-expt-forms") (newline)
  (pm-expt-forms-main)
  (display "pm-fact-20") (newline)
  (pm-fact-20-main)
  (display "pm-floor-neg") (newline)
  (pm-floor-neg-main)
  (display "pm-gcd-rec") (newline)
  (pm-gcd-rec-main)
  (display "pm-hash-loop") (newline)
  (pm-hash-loop-main)
  (display "pm-inner-after-expr") (newline)
  (pm-inner-after-expr-main)
  (display "pm-let-same-name") (newline)
  (pm-let-same-name-main)
  (display "pm-mutual") (newline)
  (pm-mutual-main)
  (display "pm-neg-div") (newline)
  (pm-neg-div-main)
  (display "pm-nested-named") (newline)
  (pm-nested-named-main)
  (display "pm-nontail-named") (newline)
  (pm-nontail-named-main)
  (display "pm-not-eq") (newline)
  (pm-not-eq-main)
  (display "pm-param-set") (newline)
  (pm-param-set-main)
  (display "pm-precision") (newline)
  (pm-precision-main)
  (display "pm-range-min-window") (newline)
  (pm-range-min-window-main)
  (display "pm-sqrt-int") (newline)
  (pm-sqrt-int-main)
  (display "pm-string-build") (newline)
  (pm-string-build-main)
  (display "pm-sum-squares-int") (newline)
  (pm-sum-squares-int-main)
  (display "pm-swap-do") (newline)
  (pm-swap-do-main)
  (display "pm-swap-elems") (newline)
  (pm-swap-elems-main)
  (display "pm-unary-minus") (newline)
  (pm-unary-minus-main)
  0)
