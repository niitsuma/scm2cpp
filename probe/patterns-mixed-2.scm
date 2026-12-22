;; Small programs, one form each: names, number types, order of evaluation, loops, small algorithms, sharing.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; lp-nostep
(define (lp-nostep-f n) (do ((i 0 (+ i 1)) (k n)) ((= i 3) k) (set! k (+ k i))))
(define (lp-nostep-main)
  (display (lp-nostep-f 10)) (newline)
  0)

;; lp-step2
(define (lp-step2-f n) (do ((i 0 (+ i 3)) (s 0 (+ s i))) ((>= i n) s)))
(define (lp-step2-main)
  (display (lp-step2-f 10)) (newline)
  0)

;; lp-test-or
(define (lp-test-or-f v n x) (do ((i 0 (+ i 1))) ((or (= i n) (= (vector-ref v i) x)) i)))
(define (lp-test-or-main)
  (display (lp-test-or-f (vector 4 5 6) 3 5)) (newline)
  (display (lp-test-or-f (vector 4 5 6) 3 9)) (newline)
  0)

;; lp-tri
(define (lp-tri-f n) (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n) s) (do ((j i (+ j 1))) ((= j n)) (do ((k i (+ k 1))) ((> k j)) (set! s (+ s (* i k))))))))
(define (lp-tri-main)
  (display (lp-tri-f 7)) (newline)
  0)

;; lp-when-nlet
(define (lp-when-nlet-f v n) (let loop ((i 0)) (when (< i n) (vector-set! v i (* i i)) (loop (+ i 1)))) (vector-ref v (- n 1)))
(define (lp-when-nlet-main)
  (display (lp-when-nlet-f (make-vector 5 0) 5)) (newline)
  0)

;; nm-builtin-var
(define (nm-builtin-var-f max min) (let ((abs (- max min))) (* abs 2)))
(define (nm-builtin-var-main)
  (display (nm-builtin-var-f 9 4)) (newline)
  0)

;; nm-builtin-vec
(define (nm-builtin-vec-f vector n) (do ((list 0 (+ list 1)) (length 0 (+ length (vector-ref vector list)))) ((= list n) length)))
(define (nm-builtin-vec-main)
  (display (nm-builtin-vec-f (vector 1 2 3) 3)) (newline)
  0)

;; nm-collide2
(define (nm-collide2-f x* x+ x) (+ (* 100 x*) (* 10 x+) x))
(define (nm-collide2-main)
  (display (nm-collide2-f 1 2 3)) (newline)
  0)

;; nm-keywords
(define (nm-keywords-f float class new) (let ((double (+ float class)) (auto new)) (+ double auto)))
(define (nm-keywords-main)
  (display (nm-keywords-f 1 2 3)) (newline)
  0)

;; nm-keywords2
(define (nm-keywords2-f this template) (do ((for 0 (+ for 1)) (while this (+ while template))) ((= for 3) while)))
(define (nm-keywords2-main)
  (display (nm-keywords2-f 1 2)) (newline)
  0)

;; nm-same-as-fn
(define (nm-same-as-fn-sq x) (* x x))
(define (nm-same-as-fn-f nm-same-as-fn-sq) (+ nm-same-as-fn-sq 1))
(define (nm-same-as-fn-g x) (let ((nm-same-as-fn-sq (nm-same-as-fn-sq x))) (+ nm-same-as-fn-sq (nm-same-as-fn-sq2 x))))
(define (nm-same-as-fn-sq2 x) (* 2 x))
(define (nm-same-as-fn-main)
  (display (nm-same-as-fn-f 3)) (newline)
  (display (nm-same-as-fn-g 3)) (newline)
  0)

;; nm-std
(define (nm-std-f std scm2cpp) (+ std scm2cpp))
(define (nm-std-main)
  (display (nm-std-f 1 2)) (newline)
  0)

;; nm-suffix-clash
(define (nm-suffix-clash-f x) (let ((x1 10)) (let ((x (+ x 1))) (let ((x1 (+ x x1))) (+ (* 100 x) x1)))))
(define (nm-suffix-clash-main)
  (display (nm-suffix-clash-f 1)) (newline)
  0)

;; sh-closure-escape
(define (sh-closure-escape-mk) (let ((v (make-vector 2 0))) (lambda (x) (vector-set! v 0 (+ (vector-ref v 0) x)) (vector-ref v 0))))
(define (sh-closure-escape-f) (let ((a (sh-closure-escape-mk)) (b (sh-closure-escape-mk))) (a 1) (a 2) (b 5) (+ (* 100 (a 0)) (b 0))))
(define (sh-closure-escape-main)
  (display (sh-closure-escape-f)) (newline)
  0)

;; sh-closure-late
(define (sh-closure-late-f) (let ((x 1)) (let ((g (lambda () x))) (set! x 5) (g))))
(define (sh-closure-late-main)
  (display (sh-closure-late-f)) (newline)
  0)

;; sh-closure-vec
(define (sh-closure-vec-f) (let ((v (vector 1 2))) (let ((s (lambda (x) (vector-set! v 0 x)))) (s 7) (vector-ref v 0))))
(define (sh-closure-vec-main)
  (display (sh-closure-vec-f)) (newline)
  0)

;; sh-elem-tmp
(define (sh-elem-tmp-f) (let ((v (vector 1 2))) (let ((t (vector-ref v 0))) (vector-set! v 0 (vector-ref v 1)) (vector-set! v 1 t) (+ (* 10 (vector-ref v 0)) (vector-ref v 1)))))
(define (sh-elem-tmp-main)
  (display (sh-elem-tmp-f)) (newline)
  0)

;; sh-global-param
(define sh-global-param-g (vector 1 2 3))
(define (sh-global-param-h v) (vector-set! sh-global-param-g 0 8) (vector-ref v 0))
(define (sh-global-param-f) (sh-global-param-h sh-global-param-g))
(define (sh-global-param-main)
  (display (sh-global-param-f)) (newline)
  0)

;; sh-if-alias
(define (sh-if-alias-f c) (let ((a (vector 1 2)) (b (vector 3 4))) (let ((t (if (> c 0) a b))) (vector-set! t 0 9) (+ (* 10 (vector-ref a 0)) (vector-ref b 0)))))
(define (sh-if-alias-main)
  (display (sh-if-alias-f 1)) (newline)
  (display (sh-if-alias-f -1)) (newline)
  0)

;; sh-nlet-vec
(define (sh-nlet-vec-f n) (let ((a (vector 0 1)) (b (vector 5 6))) (let loop ((x a) (y b) (i 0)) (if (= i n) (+ (* 10 (vector-ref x 0)) (vector-ref y 0)) (begin (vector-set! x 0 (+ (vector-ref x 0) 1)) (loop y x (+ i 1)))))))
(define (sh-nlet-vec-main)
  (display (sh-nlet-vec-f 3)) (newline)
  0)

;; sh-param-alias
(define (sh-param-alias-g a b) (vector-set! a 0 5) (vector-ref b 0))
(define (sh-param-alias-f) (let ((v (vector 1 2))) (sh-param-alias-g v v)))
(define (sh-param-alias-main)
  (display (sh-param-alias-f)) (newline)
  0)

;; sh-row-alias
(define (sh-row-alias-f) (let ((m (vector (vector 1 2) (vector 3 4)))) (let ((r (vector-ref m 1))) (vector-set! r 0 9) (vector-ref (vector-ref m 1) 0))))
(define (sh-row-alias-main)
  (display (sh-row-alias-f)) (newline)
  0)

;; sh-row-swap
(define (sh-row-swap-f) (let ((m (vector (vector 1 2) (vector 3 4)))) (let ((r (vector-ref m 0))) (vector-set! m 0 (vector-ref m 1)) (vector-set! m 1 r) (+ (* 10 (vector-ref (vector-ref m 0) 0)) (vector-ref (vector-ref m 1) 0)))))
(define (sh-row-swap-main)
  (display (sh-row-swap-f)) (newline)
  0)

;; sh-set-global
(define sh-set-global-g (vector 1 2 3))
(define (sh-set-global-f) (let ((v sh-set-global-g)) (vector-set! v 1 9) (vector-ref sh-set-global-g 1)))
(define (sh-set-global-main)
  (display (sh-set-global-f)) (newline)
  0)

;; str-escape
(define (str-escape-main) (display "it's \"q\" \\ ") (newline) (display #\') (newline) 0)

;; sx-begin-empty-loop
(define (sx-begin-empty-loop-f n) (do ((i 0 (+ i 1))) ((= i n) i)))
(define (sx-begin-empty-loop-main)
  (display (sx-begin-empty-loop-f 5)) (newline)
  0)

;; sx-bool-eq
(define (sx-bool-eq-f a b) (if (eq? (> a 0) (> b 0)) 1 0))
(define (sx-bool-eq-main)
  (display (sx-bool-eq-f 1 2)) (newline)
  (display (sx-bool-eq-f 1 -2)) (newline)
  0)

;; sx-bool-ops
(define (sx-bool-ops-f a b) (if (and (not (> a b)) (or (< a 0) (= b 3))) 1 0))
(define (sx-bool-ops-main)
  (display (sx-bool-ops-f 1 3)) (newline)
  (display (sx-bool-ops-f 4 3)) (newline)
  (display (sx-bool-ops-f -1 0)) (newline)
  0)

;; sx-case
(define (sx-case-f x) (case x ((1 2 3) 10) ((4) 20) (else 30)))
(define (sx-case-main)
  (display (sx-case-f 2)) (newline)
  (display (sx-case-f 4)) (newline)
  (display (sx-case-f 9)) (newline)
  0)

;; sx-cond-noelse
(define (sx-cond-noelse-f a) (let ((r 7)) (cond ((> a 5) (set! r 1)) ((> a 0) (set! r 2))) r))
(define (sx-cond-noelse-main)
  (display (sx-cond-noelse-f 9)) (newline)
  (display (sx-cond-noelse-f 3)) (newline)
  (display (sx-cond-noelse-f -1)) (newline)
  0)

;; sx-curry
(define (sx-curry-add a) (lambda (b) (lambda (c) (+ a (* 10 b) (* 100 c)))))
(define (sx-curry-f) (((sx-curry-add 1) 2) 3))
(define (sx-curry-main)
  (display (sx-curry-f)) (newline)
  0)

;; sx-dangling-else
(define (sx-dangling-else-f a b) (let ((r 0)) (if (> a 0) (if (> b 0) (set! r 1)) (set! r 2)) r))
(define (sx-dangling-else-main)
  (display (sx-dangling-else-f 1 1)) (newline)
  (display (sx-dangling-else-f 1 -1)) (newline)
  (display (sx-dangling-else-f -1 1)) (newline)
  0)

;; sx-disp-types
(define (sx-disp-types-f) (display #\x) (display 'sym) (display -3) (display 2.5) (newline) 1)
(define (sx-disp-types-main)
  (display (sx-disp-types-f)) (newline)
  0)

;; sx-fn-in-if
(define (sx-fn-in-if-inc x) (+ x 1))
(define (sx-fn-in-if-dec x) (- x 1))
(define (sx-fn-in-if-f c x) ((if (> c 0) sx-fn-in-if-inc sx-fn-in-if-dec) x))
(define (sx-fn-in-if-main)
  (display (sx-fn-in-if-f 1 5)) (newline)
  (display (sx-fn-in-if-f -1 5)) (newline)
  0)

;; sx-fn-var
(define (sx-fn-var-inc x) (+ x 1))
(define (sx-fn-var-dec x) (- x 1))
(define (sx-fn-var-f c x) (let ((g (if (> c 0) sx-fn-var-inc sx-fn-var-dec))) (g (g x))))
(define (sx-fn-var-main)
  (display (sx-fn-var-f 1 5)) (newline)
  (display (sx-fn-var-f -1 5)) (newline)
  0)

(define (main)
  (display "lp-nostep") (newline)
  (lp-nostep-main)
  (display "lp-step2") (newline)
  (lp-step2-main)
  (display "lp-test-or") (newline)
  (lp-test-or-main)
  (display "lp-tri") (newline)
  (lp-tri-main)
  (display "lp-when-nlet") (newline)
  (lp-when-nlet-main)
  (display "nm-builtin-var") (newline)
  (nm-builtin-var-main)
  (display "nm-builtin-vec") (newline)
  (nm-builtin-vec-main)
  (display "nm-collide2") (newline)
  (nm-collide2-main)
  (display "nm-keywords") (newline)
  (nm-keywords-main)
  (display "nm-keywords2") (newline)
  (nm-keywords2-main)
  (display "nm-same-as-fn") (newline)
  (nm-same-as-fn-main)
  (display "nm-std") (newline)
  (nm-std-main)
  (display "nm-suffix-clash") (newline)
  (nm-suffix-clash-main)
  (display "sh-closure-escape") (newline)
  (sh-closure-escape-main)
  (display "sh-closure-late") (newline)
  (sh-closure-late-main)
  (display "sh-closure-vec") (newline)
  (sh-closure-vec-main)
  (display "sh-elem-tmp") (newline)
  (sh-elem-tmp-main)
  (display "sh-global-param") (newline)
  (sh-global-param-main)
  (display "sh-if-alias") (newline)
  (sh-if-alias-main)
  (display "sh-nlet-vec") (newline)
  (sh-nlet-vec-main)
  (display "sh-param-alias") (newline)
  (sh-param-alias-main)
  (display "sh-row-alias") (newline)
  (sh-row-alias-main)
  (display "sh-row-swap") (newline)
  (sh-row-swap-main)
  (display "sh-set-global") (newline)
  (sh-set-global-main)
  (display "str-escape") (newline)
  (str-escape-main)
  (display "sx-begin-empty-loop") (newline)
  (sx-begin-empty-loop-main)
  (display "sx-bool-eq") (newline)
  (sx-bool-eq-main)
  (display "sx-bool-ops") (newline)
  (sx-bool-ops-main)
  (display "sx-case") (newline)
  (sx-case-main)
  (display "sx-cond-noelse") (newline)
  (sx-cond-noelse-main)
  (display "sx-curry") (newline)
  (sx-curry-main)
  (display "sx-dangling-else") (newline)
  (sx-dangling-else-main)
  (display "sx-disp-types") (newline)
  (sx-disp-types-main)
  (display "sx-fn-in-if") (newline)
  (sx-fn-in-if-main)
  (display "sx-fn-var") (newline)
  (sx-fn-var-main)
  0)
