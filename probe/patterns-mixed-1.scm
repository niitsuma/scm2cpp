;; Small programs, one form each: names, number types, order of evaluation, loops, small algorithms, sharing.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; al-ack
(define (al-ack-ack m n) (cond ((= m 0) (+ n 1)) ((= n 0) (al-ack-ack (- m 1) 1)) (else (al-ack-ack (- m 1) (al-ack-ack m (- n 1))))))
(define (al-ack-main)
  (display (al-ack-ack 2 3)) (newline)
  0)

;; al-bubble
(define (al-bubble-f v n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j (- n i 1))) (if (> (vector-ref v j) (vector-ref v (+ j 1))) (let ((t (vector-ref v j))) (vector-set! v j (vector-ref v (+ j 1))) (vector-set! v (+ j 1) t))))) (do ((i 0 (+ i 1)) (s 0 (+ (* s 10) (vector-ref v i)))) ((= i n) s)))
(define (al-bubble-main)
  (display (al-bubble-f (vector 5 2 9 1 7) 5)) (newline)
  0)

;; al-floyd
(define (al-floyd-f n) (let ((d (make-vector (* n n) 0))) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! d (+ (* i n) j) (if (= i j) 0 (+ 1 (modulo (* 7 (+ i (* 3 j))) 11)))))) (do ((k 0 (+ k 1))) ((= k n)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (let ((t (+ (vector-ref d (+ (* i n) k)) (vector-ref d (+ (* k n) j))))) (if (< t (vector-ref d (+ (* i n) j))) (vector-set! d (+ (* i n) j) t)))))) (do ((i 0 (+ i 1)) (s 0 (+ s (* i (vector-ref d i))))) ((= i (* n n)) s))))
(define (al-floyd-main)
  (display (al-floyd-f 6)) (newline)
  0)

;; al-hanoi
(define (al-hanoi-h n a b c) (if (= n 0) 0 (+ (al-hanoi-h (- n 1) a c b) 1 (al-hanoi-h (- n 1) c b a))))
(define (al-hanoi-main)
  (display (al-hanoi-h 6 1 2 3)) (newline)
  0)

;; al-insertion
(define (al-insertion-f v n) (do ((i 1 (+ i 1))) ((= i n)) (let ((x (vector-ref v i))) (let loop ((j (- i 1))) (if (and (>= j 0) (> (vector-ref v j) x)) (begin (vector-set! v (+ j 1) (vector-ref v j)) (loop (- j 1))) (vector-set! v (+ j 1) x))))) (do ((i 0 (+ i 1)) (s 0 (+ (* s 10) (vector-ref v i)))) ((= i n) s)))
(define (al-insertion-main)
  (display (al-insertion-f (vector 5 2 9 1 7) 5)) (newline)
  0)

;; al-lcs
(define (al-lcs-f a b n m) (let ((t (make-vector (* (+ n 1) (+ m 1)) 0)) (w (+ m 1))) (do ((i 1 (+ i 1))) ((> i n)) (do ((j 1 (+ j 1))) ((> j m)) (vector-set! t (+ (* i w) j) (if (= (vector-ref a (- i 1)) (vector-ref b (- j 1))) (+ 1 (vector-ref t (+ (* (- i 1) w) (- j 1)))) (max (vector-ref t (+ (* (- i 1) w) j)) (vector-ref t (+ (* i w) (- j 1)))))))) (vector-ref t (+ (* n w) m))))
(define (al-lcs-main)
  (display (al-lcs-f (vector 1 2 3 4 1) (vector 3 4 1 2 1) 5 5)) (newline)
  0)

;; al-matmul
(define (al-matmul-mm a b c n) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j n)) (vector-set! c (+ (* i n) j) (do ((k 0 (+ k 1)) (s 0.0 (+ s (* (vector-ref a (+ (* i n) k)) (vector-ref b (+ (* k n) j)))))) ((= k n) s))))))
(define (al-matmul-f) (let ((c (make-vector 4 0.0))) (al-matmul-mm (vector 1.0 2.0 3.0 4.0) (vector 5.0 6.0 7.0 8.0) c 2) (+ (vector-ref c 1) (* 1000 (vector-ref c 2)))))
(define (al-matmul-main)
  (display (al-matmul-f)) (newline)
  0)

;; al-mutual
(define (al-mutual-ev? n) (if (= n 0) #t (al-mutual-od? (- n 1))))
(define (al-mutual-od? n) (if (= n 0) #f (al-mutual-ev? (- n 1))))
(define (al-mutual-f n) (if (al-mutual-ev? n) 1 0))
(define (al-mutual-main)
  (display (al-mutual-f 10)) (newline)
  (display (al-mutual-f 7)) (newline)
  0)

;; al-newton
(define (al-newton-f a) (let loop ((x a) (k 0)) (if (or (= k 50) (< (abs (- (* x x) a)) 1e-12)) x (loop (/ (+ x (/ a x)) 2.0) (+ k 1)))))
(define (al-newton-main)
  (display (al-newton-f 2.0)) (newline)
  (display (al-newton-f 2)) (newline)
  0)

;; al-quick
(define (al-quick-swap! v i j) (let ((t (vector-ref v i))) (vector-set! v i (vector-ref v j)) (vector-set! v j t)))
(define (al-quick-qs v lo hi) (if (< lo hi) (let ((p (vector-ref v hi)) (k lo)) (do ((j lo (+ j 1))) ((= j hi)) (if (< (vector-ref v j) p) (begin (al-quick-swap! v k j) (set! k (+ k 1))))) (al-quick-swap! v k hi) (al-quick-qs v lo (- k 1)) (al-quick-qs v (+ k 1) hi)) 0) 0)
(define (al-quick-f v n) (al-quick-qs v 0 (- n 1)) (do ((i 0 (+ i 1)) (s 0 (+ (* s 10) (vector-ref v i)))) ((= i n) s)))
(define (al-quick-main)
  (display (al-quick-f (vector 5 2 9 1 7 3) 6)) (newline)
  0)

;; ch-compare
(define (ch-compare-f a b) (+ (if (char<? a b) 1 0) (if (char>? a b) 10 0) (if (char<=? a b) 100 0) (if (char>=? a b) 1000 0) (if (char=? a b) 10000 0)))
(define (ch-compare-main)
  (display (ch-compare-f #\a #\b)) (newline)
  (display (ch-compare-f #\b #\a)) (newline)
  (display (ch-compare-f #\c #\c)) (newline)
  0)

;; cl-inexact
(define (cl-inexact-f n) (let ((k 3)) (let ((g (lambda (x) (+ (exact->inexact x) (modulo x k))))) (g n))))
(define (cl-inexact-main)
  (display (* 2 (cl-inexact-f 7))) (newline)
  0)

;; escape-vec
(define (escape-vec-mk a) (let ((w (vector a 2 3)) (k 1)) (if (> a 0) (lambda (i) (vector-ref w i)) (lambda (i) (+ k (vector-ref w i))))))
(define (escape-vec-main) (display ((escape-vec-mk 5) 0)) (newline) 0)

;; escape-vec2
(define (escape-vec2-mk a) (let* ((w (vector a 2 3)) (k 1)) (lambda (i) (+ k (vector-ref w i)))))
(define (escape-vec2-f a) (let ((h (escape-vec2-mk a))) (+ (h 0) (h 1))))
(define (escape-vec2-main) (display (escape-vec2-f 5)) (newline) 0)

;; ev-let
(define ev-let-c 0)
(define (ev-let-tick) (set! ev-let-c (+ ev-let-c 1)) ev-let-c)
(define (ev-let-f) (let ((a (ev-let-tick)) (b (ev-let-tick))) (+ (* 10 a) b)))
(define (ev-let-main)
  (display (ev-let-f)) (newline)
  0)

;; ev-nlet-args
(define ev-nlet-args-c 0)
(define (ev-nlet-args-tick) (set! ev-nlet-args-c (+ ev-nlet-args-c 1)) ev-nlet-args-c)
(define (ev-nlet-args-f) (let loop ((a (ev-nlet-args-tick)) (b (ev-nlet-args-tick)) (i 0)) (if (= i 2) (+ (* 10 a) b) (loop (ev-nlet-args-tick) (ev-nlet-args-tick) (+ i 1)))))
(define (ev-nlet-args-main)
  (display (ev-nlet-args-f)) (newline)
  0)

;; ev-param-set
(define (ev-param-set-g x) (set! x (+ x 1)) x)
(define (ev-param-set-f y) (+ (ev-param-set-g y) y))
(define (ev-param-set-main)
  (display (ev-param-set-f 3)) (newline)
  0)

;; ev-plus
(define ev-plus-c 0)
(define (ev-plus-tick) (set! ev-plus-c (+ ev-plus-c 1)) ev-plus-c)
(define (ev-plus-f) (- (* 10 (ev-plus-tick)) (ev-plus-tick)))
(define (ev-plus-main)
  (display (ev-plus-f)) (newline)
  0)

;; ev-short
(define ev-short-c 0)
(define (ev-short-tick) (set! ev-short-c (+ ev-short-c 1)) #t)
(define (ev-short-f x) (if (and (> x 0) (ev-short-tick)) 1 0) (if (or (> x 0) (ev-short-tick)) 1 0) ev-short-c)
(define (ev-short-main)
  (display (ev-short-f 1)) (newline)
  (display (ev-short-f -1)) (newline)
  0)

;; ev-tail-dep
(define (ev-tail-dep-g a b n) (if (= n 0) (+ (* 1000 a) b) (ev-tail-dep-g (+ a b) a (- n 1))))
(define (ev-tail-dep-main)
  (display (ev-tail-dep-g 1 1 5)) (newline)
  0)

;; ev-tail-param-set
(define (ev-tail-param-set-g n acc) (set! acc (+ acc n)) (if (= n 0) acc (ev-tail-param-set-g (- n 1) acc)))
(define (ev-tail-param-set-main)
  (display (ev-tail-param-set-g 4 0)) (newline)
  0)

;; ev-tail-swap
(define (ev-tail-swap-g a b n) (if (= n 0) (+ (* 10 a) b) (ev-tail-swap-g b a (- n 1))))
(define (ev-tail-swap-main)
  (display (ev-tail-swap-g 1 2 3)) (newline)
  0)

;; ev-vec-self
(define (ev-vec-self-f v) (vector-set! v (vector-ref v 0) (+ (vector-ref v (vector-ref v 0)) 5)) (vector-ref v 1))
(define (ev-vec-self-main)
  (display (ev-vec-self-f (vector 1 2 3))) (newline)
  0)

;; if-widen
(define (if-widen-f c x) (cond ((> c 1) 1) ((> c 0) x) (else 0.5)))
(define (if-widen-g c) (let ((if-widen-r (if (> c 0) 1 2.5))) (* if-widen-r 2)))
(define (if-widen-h c) (* 2 (if (> c 0) 3 1.25)))
(define (if-widen-r n) (if (= n 0) 0 (if (> n 2) (+ 0.5 (if-widen-r (- n 1))) (if-widen-r (- n 1)))))
(define (if-widen-main)
  (display (if-widen-f 2 3)) (newline) (display (if-widen-f 1 3)) (newline) (display (if-widen-f 0 3)) (newline)
  (display (if-widen-g 1)) (newline) (display (if-widen-g 0)) (newline) (display (if-widen-h 0)) (newline) (display (if-widen-h 1)) (newline)
   (display (if-widen-r 5)) (newline) 0)

;; lp-body-changes-var
(define (lp-body-changes-var-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((>= i n) s) (set! s (+ s i)) (if (= i 3) (set! i 5)))))
(define (lp-body-changes-var-main)
  (display (lp-body-changes-var-f 10)) (newline)
  0)

;; lp-bound-changes
(define (lp-bound-changes-f n) (let ((m n) (s 0)) (do ((i 0 (+ i 1))) ((>= i m) s) (set! s (+ s 1)) (if (= i 2) (set! m 5)))))
(define (lp-bound-changes-main)
  (display (lp-bound-changes-f 10)) (newline)
  0)

;; lp-bound-vec
(define (lp-bound-vec-f v) (let ((s 0)) (do ((i 0 (+ i 1))) ((>= i (vector-ref v 0)) s) (vector-set! v 0 (- (vector-ref v 0) 1)) (set! s (+ s 1)))))
(define (lp-bound-vec-main)
  (display (lp-bound-vec-f (vector 10 1))) (newline)
  0)

;; lp-closure-cap
(define (lp-closure-cap-f n) (let ((fs (make-vector 3 0))) (do ((i 0 (+ i 1))) ((= i 3)) (let ((g (lambda (x) (+ x (* i 10))))) (vector-set! fs i (g n)))) (+ (vector-ref fs 0) (vector-ref fs 1) (vector-ref fs 2))))
(define (lp-closure-cap-main)
  (display (lp-closure-cap-f 1)) (newline)
  0)

;; lp-down
(define (lp-down-f v n) (do ((i (- n 1) (- i 1)) (s 0 (+ (* s 10) (vector-ref v i)))) ((< i 0) s)))
(define (lp-down-main)
  (display (lp-down-f (vector 1 2 3) 3)) (newline)
  0)

;; lp-float
(define (lp-float-f) (do ((x 0.0 (+ x 0.25)) (k 0 (+ k 1))) ((>= x 1.0) k)))
(define (lp-float-main)
  (display (lp-float-f)) (newline)
  0)

;; lp-geom
(define (lp-geom-f n) (do ((i 1 (* i 2)) (k 0 (+ k 1))) ((> i n) k)))
(define (lp-geom-main)
  (display (lp-geom-f 1000)) (newline)
  0)

;; lp-nlet-cond-early
(define (lp-nlet-cond-early-f v n x) (let loop ((lo 0) (hi n)) (cond ((>= lo hi) -1) (else (let ((m (quotient (+ lo hi) 2))) (cond ((= (vector-ref v m) x) m) ((< (vector-ref v m) x) (loop (+ m 1) hi)) (else (loop lo m))))))))
(define (lp-nlet-cond-early-main)
  (display (lp-nlet-cond-early-f (vector 1 3 5 7 9) 5 7)) (newline)
  (display (lp-nlet-cond-early-f (vector 1 3 5 7 9) 5 4)) (newline)
  0)

;; lp-nlet-inner-outer
(define (lp-nlet-inner-outer-f n) (let outer ((i 0) (s 0)) (if (= i n) s (let inner ((j 0) (t s)) (if (= j i) (outer (+ i 1) (+ t 1)) (inner (+ j 1) (+ t j)))))))
(define (lp-nlet-inner-outer-main)
  (display (lp-nlet-inner-outer-f 6)) (newline)
  0)

;; lp-nlet-nested
(define (lp-nlet-nested-f n) (let outer ((i 0) (s 0)) (if (= i n) s (outer (+ i 1) (let inner ((j 0) (t s)) (if (= j i) t (inner (+ j 1) (+ t (* i j)))))))))
(define (lp-nlet-nested-main)
  (display (lp-nlet-nested-f 6)) (newline)
  0)

;; lp-nlet-nontail
(define (lp-nlet-nontail-f n) (let loop ((i n)) (if (= i 0) 0 (+ i (loop (- i 1))))))
(define (lp-nlet-nontail-main)
  (display (lp-nlet-nontail-f 10)) (newline)
  0)

(define (main)
  (display "al-ack") (newline)
  (al-ack-main)
  (display "al-bubble") (newline)
  (al-bubble-main)
  (display "al-floyd") (newline)
  (al-floyd-main)
  (display "al-hanoi") (newline)
  (al-hanoi-main)
  (display "al-insertion") (newline)
  (al-insertion-main)
  (display "al-lcs") (newline)
  (al-lcs-main)
  (display "al-matmul") (newline)
  (al-matmul-main)
  (display "al-mutual") (newline)
  (al-mutual-main)
  (display "al-newton") (newline)
  (al-newton-main)
  (display "al-quick") (newline)
  (al-quick-main)
  (display "ch-compare") (newline)
  (ch-compare-main)
  (display "cl-inexact") (newline)
  (cl-inexact-main)
  (display "escape-vec") (newline)
  (escape-vec-main)
  (display "escape-vec2") (newline)
  (escape-vec2-main)
  (display "ev-let") (newline)
  (ev-let-main)
  (display "ev-nlet-args") (newline)
  (ev-nlet-args-main)
  (display "ev-param-set") (newline)
  (ev-param-set-main)
  (display "ev-plus") (newline)
  (ev-plus-main)
  (display "ev-short") (newline)
  (ev-short-main)
  (display "ev-tail-dep") (newline)
  (ev-tail-dep-main)
  (display "ev-tail-param-set") (newline)
  (ev-tail-param-set-main)
  (display "ev-tail-swap") (newline)
  (ev-tail-swap-main)
  (display "ev-vec-self") (newline)
  (ev-vec-self-main)
  (display "if-widen") (newline)
  (if-widen-main)
  (display "lp-body-changes-var") (newline)
  (lp-body-changes-var-main)
  (display "lp-bound-changes") (newline)
  (lp-bound-changes-main)
  (display "lp-bound-vec") (newline)
  (lp-bound-vec-main)
  (display "lp-closure-cap") (newline)
  (lp-closure-cap-main)
  (display "lp-down") (newline)
  (lp-down-main)
  (display "lp-float") (newline)
  (lp-float-main)
  (display "lp-geom") (newline)
  (lp-geom-main)
  (display "lp-nlet-cond-early") (newline)
  (lp-nlet-cond-early-main)
  (display "lp-nlet-inner-outer") (newline)
  (lp-nlet-inner-outer-main)
  (display "lp-nlet-nested") (newline)
  (lp-nlet-nested-main)
  (display "lp-nlet-nontail") (newline)
  (lp-nlet-nontail-main)
  0)
