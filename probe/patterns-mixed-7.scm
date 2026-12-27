;; Small programs, one form each: a top-level variable read and written inside a lambda, large fixed-length local arrays, a vector of strings, functions kept in a vector, vectors as loop state, closures that share a vector, rounding, a vector assigned one of another length, a function handed arrays of several lengths, integers in a vector that later holds reals.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pu-big-1d-local
(define (pu-big-1d-local-main) (let ((v (make-vector 3000000 0.5)) (s 0.0))
  (do ((i 0 (+ i 1))) ((= i 3000000)) (set! s (+ s (vector-ref v i))))
  (display s) (newline)) 0)

;; pu-big-2d-local
(define (pu-big-2d-local-main) (let ((m (make-vector 1500 (make-vector 1500 0.0))))
  (do ((i 0 (+ i 1))) ((= i 1500)) (vector-set! m i (make-vector 1500 0.0)))
  (do ((i 0 (+ i 1))) ((= i 1500)) (do ((j 0 (+ j 1))) ((= j 1500)) (vector-set! (vector-ref m i) j (* 1.0 (+ i j)))))
  (display (vector-ref (vector-ref m 1499) 1499)) (display " ") (display (vector-ref (vector-ref m 0) 1)) (newline)) 0)

;; pu-big-2d-one-row: the same row in every place
(define (pu-big-2d-one-row-main) (let ((m (make-vector 1500 (make-vector 1500 0.0))))
  (do ((i 0 (+ i 1))) ((= i 1500)) (do ((j 0 (+ j 1))) ((= j 1500)) (vector-set! (vector-ref m i) j (* 1.0 (+ i j)))))
  (display (vector-ref (vector-ref m 1499) 1499)) (display " ") (display (vector-ref (vector-ref m 0) 1)) (newline)) 0)

;; pu-big-global
(define pu-big-global-g (make-vector 3000000 0.5))
(define (pu-big-global-main) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i 3000000)) (set! s (+ s (vector-ref pu-big-global-g i)))) (display s) (newline)) 0)

;; pu-big-in-fn
(define (pu-big-in-fn-work k) (let ((v (make-vector 2000000 1)) (s 0)) (do ((i 0 (+ i 1))) ((= i 2000000)) (set! s (+ s (* k (vector-ref v i))))) s))
(define (pu-big-in-fn-deep n) (if (= n 0) (pu-big-in-fn-work 1) (+ 1 (pu-big-in-fn-deep (- n 1)))))
(define (pu-big-in-fn-main) (display (pu-big-in-fn-deep 3)) (newline) 0)

;; pu-big-pass
(define (pu-big-pass-fill! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2 i))))
(define (pu-big-pass-total v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (modulo (vector-ref v i) 7))))))
(define (pu-big-pass-main) (let ((v (make-vector 2500000 0))) (pu-big-pass-fill! v 2500000) (let ((w v)) (vector-set! w 0 5)) (display (pu-big-pass-total v 2500000)) (newline)) 0)

;; pu-cond-val
(define (pu-cond-val-sgn x) (cond ((> x 0) 1) ((< x 0) -1) (else 0)))
(define (pu-cond-val-cls x) (cond ((> x 10) 2.5) ((> x 5) 1) (else 0)))
(define (pu-cond-val-main) (display (+ (pu-cond-val-sgn -4) (pu-cond-val-sgn 9) (pu-cond-val-sgn 0))) (display " ") (display (+ (pu-cond-val-cls 11) (pu-cond-val-cls 7) (pu-cond-val-cls 1))) (newline) 0)

;; pu-do-shadow-param
(define (pu-do-shadow-param-f n v) (let ((g (lambda (k) (do ((n 0 (+ n 1)) (s 0 (+ s (vector-ref v n)))) ((= n k) s))))) (+ n (g 3))))
(define (pu-do-shadow-param-main) (display (pu-do-shadow-param-f 100 (vector 1 2 3 4))) (newline) 0)

;; pu-do-vec-state
(define (pu-do-vec-state-main) (do ((i 0 (+ i 1)) (acc (vector 0 0) acc)) ((= i 5) (display (vector-ref acc 0)) (display " ") (display (vector-ref acc 1)) (newline) 0) (vector-set! acc (modulo i 2) (+ i (vector-ref acc (modulo i 2))))))

;; pu-fn-in-vec
(define (pu-fn-in-vec-main) (let ((fs (vector (lambda (x) (+ x 1)) (lambda (x) (* x 2)) (lambda (x) (- x 3)))))
  (let ((s 0)) (do ((i 0 (+ i 1))) ((= i 3)) (set! s (+ s ((vector-ref fs i) 10)))) (display s) (newline))) 0)

;; pu-glob-read-lambda
(define pu-glob-read-lambda-scale 2)
(define (pu-glob-read-lambda-main) (let ((f (lambda (x) (* x pu-glob-read-lambda-scale)))) (set! pu-glob-read-lambda-scale 5) (display (f 3)) (newline)) 0)

;; pu-glob-set-lambda
(define pu-glob-set-lambda-total 0)
(define (pu-glob-set-lambda-main) (let ((add! (lambda (x) (set! pu-glob-set-lambda-total (+ pu-glob-set-lambda-total x)))))
  (do ((i 0 (+ i 1))) ((= i 2000)) (add! i))
  (display pu-glob-set-lambda-total) (newline)) 0)

;; pu-glob-shadow-lambda
(define pu-glob-shadow-lambda-total 100)
(define (pu-glob-shadow-lambda-mk pu-glob-shadow-lambda-total) (lambda (x) (+ x pu-glob-shadow-lambda-total)))
(define (pu-glob-shadow-lambda-main) (let ((f (pu-glob-shadow-lambda-mk 7))) (set! pu-glob-shadow-lambda-total 1) (display (f 1)) (display " ") (let ((pu-glob-shadow-lambda-total 50)) (let ((g (lambda () (set! pu-glob-shadow-lambda-total (+ pu-glob-shadow-lambda-total 1)) pu-glob-shadow-lambda-total))) (display (g)) (display (g)))) (display " ") (display pu-glob-shadow-lambda-total) (newline)) 0)

;; pu-glob-vec-lambda
(define pu-glob-vec-lambda-buf (make-vector 3 0))
(define pu-glob-vec-lambda-hits 0)
(define (pu-glob-vec-lambda-main) (let ((put! (lambda (i x) (vector-set! pu-glob-vec-lambda-buf i x) (set! pu-glob-vec-lambda-hits (+ pu-glob-vec-lambda-hits 1)))))
  (put! 0 4) (put! 2 6) (display (+ (vector-ref pu-glob-vec-lambda-buf 0) (vector-ref pu-glob-vec-lambda-buf 2) pu-glob-vec-lambda-hits)) (newline)) 0)

;; pu-inner-mut
(define (pu-inner-mut-run n) (let ((v (make-vector n 0)) (cnt 0))
  (define (put! i x) (vector-set! v i x) (set! cnt (+ cnt 1)))
  (do ((i 0 (+ i 1))) ((= i n)) (put! i (* i i)))
  (+ cnt (vector-ref v (- n 1)))))
(define (pu-inner-mut-main) (display (pu-inner-mut-run 6)) (newline) 0)

;; pu-len-of-ret
(define (pu-len-of-ret-mk n) (make-vector n 7))
(define (pu-len-of-ret-main) (let ((n 0)) (do ((k 1 (+ k 1))) ((= k 5)) (set! n (+ n (vector-length (pu-len-of-ret-mk k))))) (display n) (newline)) 0)

;; pu-letrec-vec
(define (pu-letrec-vec-main) (let ((v (make-vector 6 0)))
  (letrec ((fill (lambda (i) (if (< i 6) (begin (vector-set! v i (if (< i 2) 1 (+ (vector-ref v (- i 1)) (vector-ref v (- i 2))))) (fill (+ i 1))) 0))))
    (fill 0))
  (display (vector-ref v 5)) (newline)) 0)

;; pu-letstar-shadow
(define (pu-letstar-shadow-main) (let* ((x 1) (x (+ x 1)) (x (* x 5)) (v (make-vector x 2)) (v (vector-length v))) (display (+ x v)) (newline)) 0)

;; pu-nested-vec-ret
(define (pu-nested-vec-ret-mk n) (let ((m (make-vector n (make-vector n 0)))) (do ((i 0 (+ i 1))) ((= i n) m) (vector-set! m i (make-vector n i)))))
(define (pu-nested-vec-ret-tr m n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref (vector-ref m i) i))))))
(define (pu-nested-vec-ret-main) (display (pu-nested-vec-ret-tr (pu-nested-vec-ret-mk 5) 5)) (newline) 0)

;; pu-real-idx
(define (pu-real-idx-main) (let ((v (make-vector 10 0)) (x 7.9)) (vector-set! v (inexact->exact (floor x)) 3) (vector-set! v (quotient 9 2) 5) (display (+ (vector-ref v 7) (vector-ref v 4))) (newline)) 0)

;; pu-rec-build
(define (pu-rec-build-build n) (if (= n 0) (make-vector 4 1) (let ((v (pu-rec-build-build (- n 1)))) (do ((i 1 (+ i 1))) ((= i 4)) (vector-set! v i (+ (vector-ref v i) (vector-ref v (- i 1))))) v)))
(define (pu-rec-build-main) (let ((v (pu-rec-build-build 5))) (display (vector-ref v 3)) (newline)) 0)

;; pu-str-vec
(define (pu-str-vec-main) (let ((names (vector "a" "bb" "ccc")) (n 0)) (do ((i 0 (+ i 1))) ((= i 3)) (set! n (+ n (string-length (vector-ref names i)))) (display (vector-ref names i))) (display n) (newline)) 0)

;; pu-when-ret
(define (pu-when-ret-f x) (when (> x 0) (display "p")) (unless (> x 0) (display "n")) x)
(define (pu-when-ret-main) (display (+ (pu-when-ret-f 1) (pu-when-ret-f -1))) (newline) 0)

;; pu-alias-reassign
(define (pu-alias-reassign-main) (let ((v (make-vector 3 1))) (let ((w v)) (set! w (make-vector 3 7)) (vector-set! w 0 2) (display (vector-ref w 0)) (display (vector-ref v 0)) (display (vector-ref v 1)) (newline))) 0)

;; pu-bool-vec
(define (pu-bool-vec-main) (let ((seen (make-vector 10 #f)) (n 0)) (do ((i 0 (+ i 3))) ((>= i 10)) (vector-set! seen i #t)) (do ((i 0 (+ i 1))) ((= i 10)) (if (vector-ref seen i) (set! n (+ n 1)))) (display n) (display (if (and (vector-ref seen 3) (not (vector-ref seen 4))) "ok" "no")) (newline)) 0)

;; pu-clos-late-change
(define (pu-clos-late-change-main) (let ((k 1)) (let ((f (lambda (x) (* x k)))) (set! k 10) (display (f 3)) (newline))) 0)

;; pu-clos-loopvar
(define (pu-clos-loopvar-main) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i 4)) (let ((f (lambda (x) (+ x i)))) (set! s (+ s (f 10))))) (display s) (newline)) 0)

;; pu-clos-ret-vec
(define (pu-clos-ret-vec-mk) (let ((st (make-vector 2 0))) (lambda (x) (vector-set! st 0 (+ x (vector-ref st 0))) (vector-set! st 1 (+ 1 (vector-ref st 1))) (+ (vector-ref st 0) (vector-ref st 1)))))
(define (pu-clos-ret-vec-main) (let ((a (pu-clos-ret-vec-mk)) (b (pu-clos-ret-vec-mk))) (a 5) (a 5) (b 1) (display (a 0)) (display " ") (display (b 0)) (newline)) 0)

;; pu-clos-two-share
(define (pu-clos-two-share-main) (let ((v (make-vector 2 0)))
  (let ((put! (lambda (i x) (vector-set! v i x))) (get (lambda (i) (vector-ref v i))))
    (put! 0 5) (vector-set! v 1 6) (display (+ (get 0) (get 1) (vector-ref v 0))) (newline))) 0)

;; pu-do-vec-step
(define (pu-do-vec-step-main) (do ((i 0 (+ i 1)) (v (make-vector 2 0) (make-vector 2 i)) (s 0 (+ s (vector-ref v 0)))) ((= i 5) (display s) (newline) 0)))

;; pu-glob-from-call
(define (pu-glob-from-call-mk n) (let ((v (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n) v) (vector-set! v i (* i i)))))
(define pu-glob-from-call-tab (pu-glob-from-call-mk 6))
(define pu-glob-from-call-top (vector-ref pu-glob-from-call-tab 5))
(define (pu-glob-from-call-main) (display (+ pu-glob-from-call-top (vector-ref pu-glob-from-call-tab 2))) (newline) 0)

;; pu-global-scalar-callee
(define pu-global-scalar-callee-cnt 0)
(define (pu-global-scalar-callee-tick! x) (set! pu-global-scalar-callee-cnt (+ pu-global-scalar-callee-cnt 1)) (* x 2))
(define (pu-global-scalar-callee-main) (let ((v (make-vector 3000 1)) (s 0)) (do ((i 0 (+ i 1))) ((= i 3000)) (set! s (+ s (pu-global-scalar-callee-tick! (vector-ref v i)) pu-global-scalar-callee-cnt))) (display s) (display " ") (display pu-global-scalar-callee-cnt) (newline)) 0)

;; pu-inner-def-rec
(define (pu-inner-def-rec-count-up v n) (define (go i acc) (if (= i n) acc (begin (vector-set! v i acc) (go (+ i 1) (+ acc i))))) (go 0 0))
(define (pu-inner-def-rec-main) (let ((v (make-vector 5 0))) (display (pu-inner-def-rec-count-up v 5)) (display (vector-ref v 4)) (newline)) 0)

;; pu-let-vec-if
(define (pu-let-vec-if-main) (let* ((a (vector 1 2)) (b (vector 3 4)) (c (if (> (vector-ref a 0) 0) a b))) (vector-set! c 0 9) (display (vector-ref a 0)) (display (vector-ref b 0)) (newline)) 0)

;; pu-nested3-capture
(define (pu-nested3-capture-outer a) (define (mid b) (define (inner c) (+ a b c)) (inner (* b 2))) (mid (+ a 1)))
(define (pu-nested3-capture-main) (display (pu-nested3-capture-outer 3)) (newline) 0)

;; pu-param-reassign-scalar
(define (pu-param-reassign-scalar-f n v) (set! n (* n 2)) (vector-set! v 0 n) n)
(define (pu-param-reassign-scalar-main) (let ((v (make-vector 1 0)) (k 5)) (display (pu-param-reassign-scalar-f k v)) (display k) (display (vector-ref v 0)) (newline)) 0)

;; pu-rounding
(define (pu-rounding-main) (display (round 2.5)) (display " ") (display (round 3.5)) (display " ") (display (round -2.5)) (display " ") (display (round 0.5)) (display " ") (display (truncate -2.7)) (display " ") (display (floor -2.5)) (display " ") (display (ceiling 2.1)) (newline) 0)

;; pu-str-loop
(define (pu-str-loop-main) (let ((s "")) (do ((i 0 (+ i 1))) ((= i 4)) (set! s (string-append s (number->string (* i i)) ","))) (display s) (display (string-length s)) (display (if (string=? s "0,1,4,9,") "y" "n")) (newline)) 0)

;; pu-vec-copy-part
(define (pu-vec-copy-part-main) (let* ((v (vector 1 2 3 4 5)) (w (vector-copy v))) (vector-fill! w 7) (vector-set! w 0 (vector-ref v 4)) (display (+ (vector-ref w 0) (vector-ref w 1) (vector-ref v 1))) (newline)) 0)

;; pu-apply-each
(define (pu-apply-each-each! f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (f (vector-ref v i)))))
(define (pu-apply-each-main) (let ((v (vector 1 2 3 4)) (k 3)) (pu-apply-each-each! (lambda (x) (* x k)) v 4) (pu-apply-each-each! (lambda (x) (+ x 0.5)) v 4) (display (vector-ref v 3)) (newline)) 0)

;; pu-glob-realloc
(define pu-glob-realloc-g (make-vector 2 1))
(define (pu-glob-realloc-grow!) (set! pu-glob-realloc-g (make-vector 5 3)))
(define (pu-glob-realloc-main) (pu-glob-realloc-grow!) (vector-set! pu-glob-realloc-g 4 8) (display (+ (vector-length pu-glob-realloc-g) (vector-ref pu-glob-realloc-g 4) (vector-ref pu-glob-realloc-g 0))) (newline) 0)

;; pu-two-lengths-real
(define (pu-two-lengths-real-dot a b n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (* (vector-ref a i) (vector-ref b i)))))))
(define (pu-two-lengths-real-main) (let ((x (vector 1.0 2.0 3.0)) (y (make-vector 4 0.5)) (z (make-vector 4 2.0)))
  (display (+ (pu-two-lengths-real-dot x x 3) (pu-two-lengths-real-dot y z 4))) (newline)) 0)

;; pu-two-lengths
(define (pu-two-lengths-sum v n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))
(define (pu-two-lengths-bump! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ 1 (vector-ref v i)))))
(define (pu-two-lengths-main) (let ((a (vector 1 2 3)) (b (make-vector 5 2)) (c (vector 7 8)))
  (pu-two-lengths-bump! a 3) (pu-two-lengths-bump! b 5) (pu-two-lengths-bump! c 2)
  (display (+ (pu-two-lengths-sum a 3) (pu-two-lengths-sum b 5) (pu-two-lengths-sum c 2) (pu-two-lengths-sum (vector 1 1 1 1) 4))) (newline)) 0)

;; pu-vec-grow
(define (pu-vec-grow-main) (let ((v (make-vector 2 1)))
  (do ((k 0 (+ k 1))) ((= k 3))
    (let ((w (make-vector (* 2 (vector-length v)) 0)))
      (do ((i 0 (+ i 1))) ((= i (vector-length v))) (vector-set! w i (vector-ref v i)))
      (set! v w)))
  (display (vector-length v)) (display (vector-ref v 1)) (newline)) 0)

(define (main)
  (display "pu-big-1d-local") (newline)
  (pu-big-1d-local-main)
  (display "pu-big-2d-local") (newline)
  (pu-big-2d-local-main)
  (display "pu-big-2d-one-row") (newline)
  (pu-big-2d-one-row-main)
  (display "pu-big-global") (newline)
  (pu-big-global-main)
  (display "pu-big-in-fn") (newline)
  (pu-big-in-fn-main)
  (display "pu-big-pass") (newline)
  (pu-big-pass-main)
  (display "pu-cond-val") (newline)
  (pu-cond-val-main)
  (display "pu-do-shadow-param") (newline)
  (pu-do-shadow-param-main)
  (display "pu-do-vec-state") (newline)
  (pu-do-vec-state-main)
  (display "pu-fn-in-vec") (newline)
  (pu-fn-in-vec-main)
  (display "pu-glob-read-lambda") (newline)
  (pu-glob-read-lambda-main)
  (display "pu-glob-set-lambda") (newline)
  (pu-glob-set-lambda-main)
  (display "pu-glob-shadow-lambda") (newline)
  (pu-glob-shadow-lambda-main)
  (display "pu-glob-vec-lambda") (newline)
  (pu-glob-vec-lambda-main)
  (display "pu-inner-mut") (newline)
  (pu-inner-mut-main)
  (display "pu-len-of-ret") (newline)
  (pu-len-of-ret-main)
  (display "pu-letrec-vec") (newline)
  (pu-letrec-vec-main)
  (display "pu-letstar-shadow") (newline)
  (pu-letstar-shadow-main)
  (display "pu-nested-vec-ret") (newline)
  (pu-nested-vec-ret-main)
  (display "pu-real-idx") (newline)
  (pu-real-idx-main)
  (display "pu-rec-build") (newline)
  (pu-rec-build-main)
  (display "pu-str-vec") (newline)
  (pu-str-vec-main)
  (display "pu-when-ret") (newline)
  (pu-when-ret-main)
  (display "pu-alias-reassign") (newline)
  (pu-alias-reassign-main)
  (display "pu-bool-vec") (newline)
  (pu-bool-vec-main)
  (display "pu-clos-late-change") (newline)
  (pu-clos-late-change-main)
  (display "pu-clos-loopvar") (newline)
  (pu-clos-loopvar-main)
  (display "pu-clos-ret-vec") (newline)
  (pu-clos-ret-vec-main)
  (display "pu-clos-two-share") (newline)
  (pu-clos-two-share-main)
  (display "pu-do-vec-step") (newline)
  (pu-do-vec-step-main)
  (display "pu-glob-from-call") (newline)
  (pu-glob-from-call-main)
  (display "pu-global-scalar-callee") (newline)
  (pu-global-scalar-callee-main)
  (display "pu-inner-def-rec") (newline)
  (pu-inner-def-rec-main)
  (display "pu-let-vec-if") (newline)
  (pu-let-vec-if-main)
  (display "pu-nested3-capture") (newline)
  (pu-nested3-capture-main)
  (display "pu-param-reassign-scalar") (newline)
  (pu-param-reassign-scalar-main)
  (display "pu-rounding") (newline)
  (pu-rounding-main)
  (display "pu-str-loop") (newline)
  (pu-str-loop-main)
  (display "pu-vec-copy-part") (newline)
  (pu-vec-copy-part-main)
  (display "pu-apply-each") (newline)
  (pu-apply-each-main)
  (display "pu-glob-realloc") (newline)
  (pu-glob-realloc-main)
  (display "pu-two-lengths-real") (newline)
  (pu-two-lengths-real-main)
  (display "pu-two-lengths") (newline)
  (pu-two-lengths-main)
  (display "pu-vec-grow") (newline)
  (pu-vec-grow-main)
  0)
