;; Small programs, one form each: a call that returns its argument written as an argument, vectors exchanged with set!, a vector of numbers given its rows later, names bound again inside.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pt-closure-ctr
(define (pt-closure-ctr-mk) (let ((n 0)) (lambda () (set! n (+ n 1)) n)))
(define (pt-closure-ctr-main) (let ((a (pt-closure-ctr-mk)) (b (pt-closure-ctr-mk))) (a) (a) (b) (display (a)) (display (b)) (newline)) 0)

;; pt-copy-ret
(define (pt-copy-ret-cp v) (vector-copy v))
(define (pt-copy-ret-main) (let ((v (make-vector 3 1))) (let ((w (pt-copy-ret-cp v))) (vector-set! w 0 5) (display (vector-ref v 0)) (display (vector-ref w 0)) (newline))) 0)

;; pt-do-shadow
(define pt-do-shadow-a (make-vector 5 2))
(define (pt-do-shadow-s n) (do ((pt-do-shadow-a 0 (+ pt-do-shadow-a 1)) (t 0 (+ t pt-do-shadow-a))) ((= pt-do-shadow-a n) t)))
(define (pt-do-shadow-main) (display (pt-do-shadow-s 5)) (newline) (display (vector-ref pt-do-shadow-a 1)) (newline) 0)

;; pt-float-ret
(define (pt-float-ret-scale! v c n) (do ((i 0 (+ i 1))) ((= i n) v) (vector-set! v i (* c (vector-ref v i)))))
(define (pt-float-ret-main) (let ((v (make-vector 1000 1.5))) (let ((w (pt-float-ret-scale! v 2.0 1000))) (vector-set! w 0 0.25) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i 1000)) (set! s (+ s (vector-ref v i)))) (display s) (newline)))) 0)

;; pt-glob-set
(define pt-glob-set-g (make-vector 3 0))
(define pt-glob-set-cnt 0)
(define (pt-glob-set-bump!) (set! pt-glob-set-cnt (+ pt-glob-set-cnt 1)) (vector-set! pt-glob-set-g 0 pt-glob-set-cnt) pt-glob-set-g)
(define (pt-glob-set-main) (let ((w (pt-glob-set-bump!))) (vector-set! w 1 9) (pt-glob-set-bump!) (display (vector-ref pt-glob-set-g 0)) (display (vector-ref pt-glob-set-g 1)) (display pt-glob-set-cnt) (newline)) 0)

;; pt-inner-def
(define (pt-inner-def-sq x) (* x x))
(define (pt-inner-def-g n) (define (pt-inner-def-sq x) (+ x 1)) (pt-inner-def-sq n))
(define (pt-inner-def-main) (display (pt-inner-def-sq 5)) (newline) (display (pt-inner-def-g 5)) (newline) 0)

;; pt-kw-names
(define (pt-kw-names-f delete auto) (let ((this (+ delete auto)) (union 2) (register 3)) (* this (+ union register))))
(define (pt-kw-names-main) (let ((new 1) (class 2) (template 3) (namespace 4)) (display (pt-kw-names-f new class)) (display (+ template namespace)) (newline)) 0)

;; pt-let-swap
(define (pt-let-swap-main) (let ((x 1) (y 2)) (let ((x y) (y x)) (display x) (display y)) (let* ((x y) (y x)) (display x) (display y)) (newline)) 0)

;; pt-letrec-eo
(define (pt-letrec-eo-main) (letrec ((ev? (lambda (n) (if (= n 0) #t (od? (- n 1))))) (od? (lambda (n) (if (= n 0) #f (ev? (- n 1)))))) (display (if (ev? 10) 1 0)) (display (if (od? 7) 1 0)) (newline)) 0)

;; pt-nl-shadow
(define (pt-nl-shadow-f v n) (let loop ((n 0) (s 0)) (if (= n 3) (begin (vector-set! v 0 s) v) (loop (+ n 1) (+ s n)))))
(define (pt-nl-shadow-main) (let ((v (make-vector 2 0))) (let ((w (pt-nl-shadow-f v 100))) (vector-set! w 1 4) (display (vector-ref v 0)) (display (vector-ref v 1)) (newline))) 0)

;; pt-ret-arg
(define (pt-ret-arg-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pt-ret-arg-put! v x) (vector-set! v 1 x))
(define (pt-ret-arg-main) (let ((v (make-vector 2 0))) (pt-ret-arg-put! (pt-ret-arg-inc! v) 6) (display (vector-ref v 0)) (display (vector-ref v 1)) (newline)) 0)

;; pt-ret-arg2
(define (pt-ret-arg2-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pt-ret-arg2-main) (let ((v (make-vector 2 0))) (pt-ret-arg2-inc! (pt-ret-arg2-inc! v)) (display (vector-ref v 0)) (newline)) 0)

;; pt-ret-chain
(define (pt-ret-chain-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pt-ret-chain-main) (let ((v (make-vector 2 0))) (let* ((w (pt-ret-chain-inc! v)) (u (pt-ret-chain-inc! w))) (vector-set! u 1 5) (pt-ret-chain-inc! (pt-ret-chain-inc! v)) (display (vector-ref v 0)) (display (vector-ref v 1)) (newline))) 0)

;; pt-ret-if
(define (pt-ret-if-f v k) (if (> k 0) (begin (vector-set! v 0 k) v) (begin (vector-set! v 1 k) v)))
(define (pt-ret-if-main) (let ((v (make-vector 3 0))) (let ((w (pt-ret-if-f v 4))) (vector-set! w 2 8) (pt-ret-if-f v 0) (display (vector-ref v 0)) (display (vector-ref v 1)) (display (vector-ref v 2)) (newline))) 0)

;; pt-ret-in-test
(define (pt-ret-in-test-inc! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) v)
(define (pt-ret-in-test-main) (let ((v (make-vector 1 0))) (do ((i 0 (+ i 1))) ((> (vector-ref (pt-ret-in-test-inc! v) 0) 5)) (display i)) (newline) (display (vector-ref v 0)) (newline)) 0)

;; pt-ret-rec
(define (pt-ret-rec-fill v i n) (if (= i n) v (begin (vector-set! v i (* i i)) (pt-ret-rec-fill v (+ i 1) n))))
(define (pt-ret-rec-main) (let ((v (make-vector 5 0))) (let ((w (pt-ret-rec-fill v 0 5))) (vector-set! w 0 77) (display (vector-ref v 0)) (display " ") (display (vector-ref v 4)) (newline))) 0)

;; pt-row-loops
(define (pt-row-loops-row m i) (vector-ref m i))
(define (pt-row-loops-main) (let ((m (make-vector 300 0)))
  (do ((i 0 (+ i 1))) ((= i 300)) (vector-set! m i (make-vector 300 0)))
  (do ((i 0 (+ i 1))) ((= i 300)) (do ((j 0 (+ j 1))) ((= j 300)) (vector-set! (pt-row-loops-row m i) j (+ i j))))
  (let ((s 0)) (do ((i 0 (+ i 1))) ((= i 300)) (do ((j 0 (+ j 1))) ((= j 300)) (set! s (+ s (vector-ref (pt-row-loops-row m i) j))))) (display s) (newline))) 0)

;; pt-rows-init-f
(define (pt-rows-init-f-main) (let ((m (make-vector 3 #f)))
  (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 3 (* 1.5 i))))
  (display (vector-ref (vector-ref m 2) 1)) (newline)) 0)

;; pt-rows-init-g
(define pt-rows-init-g-m (make-vector 3 0))
(define (pt-rows-init-g-main)
  (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! pt-rows-init-g-m i (vector i (+ i 1))))
  (display (vector-ref (vector-ref pt-rows-init-g-m 2) 1)) (newline) 0)

;; pt-rows-init-n
(define (pt-rows-init-n-mk n k) (let ((m (make-vector n 0)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector k i)))
  m))
(define (pt-rows-init-n-main) (let ((m (pt-rows-init-n-mk 3 4))) (display (vector-ref (vector-ref m 2) 1)) (newline)) 0)

;; pt-rows-init-r
(define (pt-rows-init-r-mk n k x) (let ((m (make-vector n 0)))
  (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector k x)))
  m))
(define (pt-rows-init-r-main) (let ((m (pt-rows-init-r-mk 3 4 2.5))) (vector-set! (vector-ref m 1) 0 0.25) (display (+ (vector-ref (vector-ref m 1) 0) (vector-ref (vector-ref m 2) 1))) (newline)) 0)

;; pt-rows-init-w
(define (pt-rows-init-w-main) (let ((m (make-vector 3 0)))
  (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 4 0)))
  (do ((i 0 (+ i 1))) ((= i 3)) (do ((j 0 (+ j 1))) ((= j 4)) (vector-set! (vector-ref m i) j (* i j))))
  (vector-set! (vector-ref m 0) 3 7)
  (display (+ (vector-ref (vector-ref m 0) 3) (vector-ref (vector-ref m 1) 3) (vector-ref (vector-ref m 2) 3))) (newline)) 0)

;; pt-rows-init0
(define (pt-rows-init0-main) (let ((m (make-vector 3 0)))
  (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector 3 i)))
  (display (vector-ref (vector-ref m 2) 1)) (newline)) 0)

;; pt-same-name-fns
(define (pt-same-name-fns-a v) (let ((t (vector-ref v 0))) (vector-set! v 0 (+ t 1)) v))
(define (pt-same-name-fns-b t) (let ((v (* t 2))) (+ v 1)))
(define (pt-same-name-fns-main) (let ((v (make-vector 1 3)) (t 5)) (pt-same-name-fns-a v) (display (pt-same-name-fns-b t)) (display (vector-ref (pt-same-name-fns-a v) 0)) (newline)) 0)

;; pt-set-fresh
(define (pt-set-fresh-main) (let ((a (make-vector 2 1))) (set! a (make-vector 2 5)) (vector-set! a 0 3) (display (vector-ref a 0)) (display (vector-ref a 1)) (newline)) 0)

;; pt-set-pingpong
(define (pt-set-pingpong-step! src dst n) (do ((i 1 (+ i 1))) ((= i (- n 1))) (vector-set! dst i (+ (vector-ref src (- i 1)) (vector-ref src (+ i 1))))))
(define (pt-set-pingpong-main) (let ((a (make-vector 8 1)) (b (make-vector 8 0)))
  (do ((k 0 (+ k 1))) ((= k 3)) (pt-set-pingpong-step! a b 8) (let ((t a)) (set! a b) (set! b t)))
  (display (vector-ref a 3)) (display " ") (display (vector-ref b 3)) (newline)) 0)

;; pt-set-swap
(define (pt-set-swap-main) (let ((a (make-vector 2 1)) (b (make-vector 2 2))) (let ((t a)) (set! a b) (set! b t)) (display (vector-ref a 0)) (display (vector-ref b 0)) (newline)) 0)

;; pt-shadow-let
(define pt-shadow-let-v (make-vector 4 1))
(define (pt-shadow-let-f pt-shadow-let-v) (let ((pt-shadow-let-v (make-vector 3 7))) (vector-set! pt-shadow-let-v 0 9) (vector-ref pt-shadow-let-v 0)))
(define (pt-shadow-let-main) (display (pt-shadow-let-f pt-shadow-let-v)) (newline) (display (vector-ref pt-shadow-let-v 0)) (newline) 0)

;; pt-two-rows
(define (pt-two-rows-row m i) (vector-ref m i))
(define (pt-two-rows-swap! m i j n) (do ((k 0 (+ k 1))) ((= k n)) (let ((t (vector-ref (pt-two-rows-row m i) k))) (vector-set! (pt-two-rows-row m i) k (vector-ref (pt-two-rows-row m j) k)) (vector-set! (pt-two-rows-row m j) k t))))
(define (pt-two-rows-main) (let ((m (vector (vector 1 2 3) (vector 4 5 6)))) (pt-two-rows-swap! m 0 1 3) (display (vector-ref (pt-two-rows-row m 0) 0)) (display (vector-ref (pt-two-rows-row m 1) 2)) (newline)) 0)

(define (main)
  (display "pt-closure-ctr") (newline)
  (pt-closure-ctr-main)
  (display "pt-copy-ret") (newline)
  (pt-copy-ret-main)
  (display "pt-do-shadow") (newline)
  (pt-do-shadow-main)
  (display "pt-float-ret") (newline)
  (pt-float-ret-main)
  (display "pt-glob-set") (newline)
  (pt-glob-set-main)
  (display "pt-inner-def") (newline)
  (pt-inner-def-main)
  (display "pt-kw-names") (newline)
  (pt-kw-names-main)
  (display "pt-let-swap") (newline)
  (pt-let-swap-main)
  (display "pt-letrec-eo") (newline)
  (pt-letrec-eo-main)
  (display "pt-nl-shadow") (newline)
  (pt-nl-shadow-main)
  (display "pt-ret-arg") (newline)
  (pt-ret-arg-main)
  (display "pt-ret-arg2") (newline)
  (pt-ret-arg2-main)
  (display "pt-ret-chain") (newline)
  (pt-ret-chain-main)
  (display "pt-ret-if") (newline)
  (pt-ret-if-main)
  (display "pt-ret-in-test") (newline)
  (pt-ret-in-test-main)
  (display "pt-ret-rec") (newline)
  (pt-ret-rec-main)
  (display "pt-row-loops") (newline)
  (pt-row-loops-main)
  (display "pt-rows-init-f") (newline)
  (pt-rows-init-f-main)
  (display "pt-rows-init-g") (newline)
  (pt-rows-init-g-main)
  (display "pt-rows-init-n") (newline)
  (pt-rows-init-n-main)
  (display "pt-rows-init-r") (newline)
  (pt-rows-init-r-main)
  (display "pt-rows-init-w") (newline)
  (pt-rows-init-w-main)
  (display "pt-rows-init0") (newline)
  (pt-rows-init0-main)
  (display "pt-same-name-fns") (newline)
  (pt-same-name-fns-main)
  (display "pt-set-fresh") (newline)
  (pt-set-fresh-main)
  (display "pt-set-pingpong") (newline)
  (pt-set-pingpong-main)
  (display "pt-set-swap") (newline)
  (pt-set-swap-main)
  (display "pt-shadow-let") (newline)
  (pt-shadow-let-main)
  (display "pt-two-rows") (newline)
  (pt-two-rows-main)
  0)
