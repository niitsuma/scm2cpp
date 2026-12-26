;; Small programs, one form each: statements and definitions of the top level, their loops on threads under -P omp.
;; Each prints its name and then its values; the names it defines
;; carry the program's name in front.

;; pk-values-by-statements
(display "pk-values-by-statements") (newline)
(define pk-values-by-statements-n 6)
(define pk-values-by-statements-g (make-vector pk-values-by-statements-n 1.0))
(define pk-values-by-statements-m (make-vector 3 (make-vector pk-values-by-statements-n 0.0)))
(define (pk-values-by-statements-copy-to! v w pk-values-by-statements-n) (do ((i 0 (+ i 1))) ((= i pk-values-by-statements-n)) (vector-set! v i (vector-ref w i))))
(define (pk-values-by-statements-halve-first! v pk-values-by-statements-n) (vector-set! v 0 (* 0.5 (vector-ref v 0))) (vector-ref v 0))
(define pk-values-by-statements-a (make-vector pk-values-by-statements-n (begin (do ((j 0 (+ j 1))) ((= j 2)) (vector-set! pk-values-by-statements-g j 4.0)) (pk-values-by-statements-halve-first! pk-values-by-statements-g pk-values-by-statements-n))))
(define pk-values-by-statements-b (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i pk-values-by-statements-n)) (set! s (+ s (vector-ref pk-values-by-statements-a i)))) s))
(define pk-values-by-statements-c (if (> pk-values-by-statements-b 3.0) (begin (vector-set! pk-values-by-statements-g 1 9.0) (vector-ref pk-values-by-statements-g 1)) 0.0))
(define pk-values-by-statements-d (or (< pk-values-by-statements-b pk-values-by-statements-c) (> pk-values-by-statements-b 20.0)))
(define pk-values-by-statements-e (make-vector pk-values-by-statements-n (let loop ((i 0) (s 0.0)) (if (< i pk-values-by-statements-n) (loop (+ i 1) (+ s (vector-ref pk-values-by-statements-a i))) s))))
(display (vector-ref pk-values-by-statements-a 2)) (display " ") (display pk-values-by-statements-b) (display " ") (display pk-values-by-statements-c) (display " ") (display (if pk-values-by-statements-d 1 0)) (display " ") (display (vector-ref pk-values-by-statements-e 3)) (newline)

;; pk-values-by-loops
(display "pk-values-by-loops") (newline)
(define pk-values-by-loops-n 6)
(define pk-values-by-loops-g (make-vector pk-values-by-loops-n 1.5))
(define pk-values-by-loops-e (+ 1.0 (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref pk-values-by-loops-g i)))) ((= i pk-values-by-loops-n) s))))
(define pk-values-by-loops-h (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref pk-values-by-loops-g i)))) ((= i pk-values-by-loops-n) s)))
(define pk-values-by-loops-k (or (vector-ref pk-values-by-loops-g 0) 2.0))
(define pk-values-by-loops-l (let ((x (vector-ref pk-values-by-loops-g 0))) (display x) (display " ") (let loop ((i 0) (s 0.0)) (if (< i pk-values-by-loops-n) (loop (+ i 1) (+ s x)) s))))
(display pk-values-by-loops-e) (display " ") (display pk-values-by-loops-h) (display " ") (display pk-values-by-loops-k) (display " ") (display pk-values-by-loops-l) (newline)

;; pk-values-by-names
(display "pk-values-by-names") (newline)
(define pk-values-by-names-n 6)
(define pk-values-by-names-g (make-vector pk-values-by-names-n 1.5))
(define pk-values-by-names-m (make-vector 3 (make-vector pk-values-by-names-n 0.25)))
(define (pk-values-by-names-halve-first! v pk-values-by-names-n) (vector-set! v 0 (* 0.5 (vector-ref v 0))) (vector-ref v 0))
(define pk-values-by-names-a (make-vector pk-values-by-names-n (let ((v (vector-ref pk-values-by-names-m 1))) (pk-values-by-names-halve-first! v pk-values-by-names-n))))
(define pk-values-by-names-b (make-vector pk-values-by-names-n (let ((v (if (> pk-values-by-names-n 3) pk-values-by-names-g (vector-ref pk-values-by-names-m 1)))) (do ((i 0 (+ i 1))) ((= i 2)) (vector-set! v i 3.0)) (pk-values-by-names-halve-first! v pk-values-by-names-n))))
(display (vector-ref pk-values-by-names-a 1)) (display " ") (display (vector-ref pk-values-by-names-b 1)) (display " ") (display (vector-ref pk-values-by-names-g 1)) (newline)

;; pk-row-in-loop
(display "pk-row-in-loop") (newline)
(define pk-row-in-loop-n 6)
(define pk-row-in-loop-m (make-vector 3 (make-vector pk-row-in-loop-n 0.25)))
(define (pk-row-in-loop-ramp pk-row-in-loop-n x) (let ((v (make-vector pk-row-in-loop-n x))) (do ((i 0 (+ i 1))) ((= i pk-row-in-loop-n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(vector-set! pk-row-in-loop-m 2 (make-vector pk-row-in-loop-n 1.0))
(do ((j 0 (+ j 1)) (v (vector-ref pk-row-in-loop-m 2) w) (w (pk-row-in-loop-ramp pk-row-in-loop-n 0.25) v)) ((= j 3)) (do ((i 0 (+ i 1))) ((= i pk-row-in-loop-n)) (vector-set! w i (+ 1.0 (* 0.5 (vector-ref w i))))))
(define (pk-row-in-loop-f pk-row-in-loop-m pk-row-in-loop-n) (do ((j 0 (+ j 1)) (v (vector-ref pk-row-in-loop-m 2) w) (w (pk-row-in-loop-ramp pk-row-in-loop-n 0.25) v)) ((= j 3)) (do ((i 0 (+ i 1))) ((= i pk-row-in-loop-n)) (vector-set! w i (+ 1.0 (* 0.5 (vector-ref w i)))))))
(pk-row-in-loop-f pk-row-in-loop-m pk-row-in-loop-n)
(display (vector-ref (vector-ref pk-row-in-loop-m 2) 3)) (newline)

;; pk-loops
(display "pk-loops") (newline)
(define pk-loops-n 8)
(define pk-loops-g (make-vector pk-loops-n 1.0))
(do ((i 0 (+ i 1))) ((= i pk-loops-n)) (vector-set! pk-loops-g i (* 1.0 i)))
(let ((v pk-loops-g)) (do ((i 0 (+ i 1))) ((= i pk-loops-n)) (vector-set! v i (vector-ref pk-loops-g (- pk-loops-n 1 i)))))
(define (pk-loops-rev! a b pk-loops-n) (do ((i 0 (+ i 1))) ((= i pk-loops-n)) (vector-set! a i (+ 1.0 (vector-ref b (- pk-loops-n 1 i))))))
(pk-loops-rev! pk-loops-g pk-loops-g pk-loops-n)
(define (pk-loops-show v pk-loops-n) (do ((i 0 (+ i 1))) ((= i pk-loops-n)) (display (vector-ref v i)) (display " ")))
(pk-loops-show pk-loops-g pk-loops-n) (newline)

;; pk-choice-of-lengths
(display "pk-choice-of-lengths") (newline)
(define pk-choice-of-lengths-n 6)
(define pk-choice-of-lengths-g (make-vector 6 1.0))
(define pk-choice-of-lengths-acc 0.0)
(define (pk-choice-of-lengths-ramp pk-choice-of-lengths-n x) (let ((v (make-vector pk-choice-of-lengths-n x))) (do ((i 0 (+ i 1))) ((= i pk-choice-of-lengths-n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (pk-choice-of-lengths-copy-to! v w pk-choice-of-lengths-n) (do ((i 0 (+ i 1))) ((= i pk-choice-of-lengths-n)) (vector-set! v i (vector-ref w i))))
(define pk-choice-of-lengths-a1 (make-vector pk-choice-of-lengths-n 2.0))
(pk-choice-of-lengths-copy-to! pk-choice-of-lengths-a1 pk-choice-of-lengths-g pk-choice-of-lengths-n)
(let ((v25 (if (> pk-choice-of-lengths-acc 4.0) pk-choice-of-lengths-a1 (pk-choice-of-lengths-ramp pk-choice-of-lengths-n 3.0)))) (pk-choice-of-lengths-copy-to! pk-choice-of-lengths-a1 v25 pk-choice-of-lengths-n) (vector-set! pk-choice-of-lengths-a1 0 (vector-ref v25 1)))
(display (vector-ref pk-choice-of-lengths-a1 0)) (display " ") (display (vector-ref pk-choice-of-lengths-a1 5)) (newline)

;; pk-lambdas
(display "pk-lambdas") (newline)
(define pk-lambdas-n 4)
(define pk-lambdas-g (make-vector 4 1.0))
(define pk-lambdas-acc 0.5)
(define pk-lambdas-a (make-vector pk-lambdas-n (let ((h (lambda (q) (+ q pk-lambdas-acc)))) (h 2.0))))
(define pk-lambdas-b (let ((h (lambda (q) (vector-set! pk-lambdas-g 0 q) (+ q pk-lambdas-acc)))) (h 2.0)))
(define pk-lambdas-c (+ 1.0 (let ((h (lambda (q) (* q pk-lambdas-acc))) (k 2.0)) (vector-set! pk-lambdas-g 1 9.0) (h k))))
(define (pk-lambdas-f x) (* x 2.0))
(define pk-lambdas-d (make-vector pk-lambdas-n (pk-lambdas-f (let ((h (lambda (q) (* q pk-lambdas-acc)))) (h (h 4.0))))))
(display (vector-ref pk-lambdas-a 1)) (display " ") (display pk-lambdas-b) (display " ") (display pk-lambdas-c) (display " ") (display (vector-ref pk-lambdas-d 1)) (display " ") (display (vector-ref pk-lambdas-g 0)) (display " ") (display (vector-ref pk-lambdas-g 1)) (newline)

;; pk-local-like-global
(display "pk-local-like-global") (newline)
(define pk-local-like-global-g (make-vector 3 1.0))
(define pk-local-like-global-g2 (make-vector 3 0.5))
(define pk-local-like-global-x0 1.5)
(define pk-local-like-global-x 1.0)
(let ((pk-local-like-global-g2 (if (< pk-local-like-global-x0 4.0) (make-vector 3 2.0) pk-local-like-global-g))) (vector-set! pk-local-like-global-g2 0 8.0))
(let ((pk-local-like-global-g2 pk-local-like-global-g)) (vector-set! pk-local-like-global-g2 1 7.0))
(let ((pk-local-like-global-g2 (make-vector 3 6.0))) (vector-set! pk-local-like-global-g2 1 5.0))
(let ((pk-local-like-global-x 3.0)) (set! pk-local-like-global-x 4.0))
(display (vector-ref pk-local-like-global-g2 0)) (display " ") (display (vector-ref pk-local-like-global-g2 1)) (display " ") (display (vector-ref pk-local-like-global-g 1)) (display " ") (display pk-local-like-global-x) (newline)

;; pk-read-of-choice
(display "pk-read-of-choice") (newline)
(define pk-read-of-choice-n 40)
(define pk-read-of-choice-g (make-vector 40 1.0))
(define pk-read-of-choice-g2 (make-vector 40 2.0))
(define pk-read-of-choice-a (make-vector pk-read-of-choice-n 0.25))
(define pk-read-of-choice-acc 0.0)
(define (pk-read-of-choice-copy-to! v w pk-read-of-choice-n) (do ((i 0 (+ i 1))) ((= i pk-read-of-choice-n)) (vector-set! v i (vector-ref w i))))
(let ((h (if (> pk-read-of-choice-acc 1.0) pk-read-of-choice-g pk-read-of-choice-g2))) (pk-read-of-choice-copy-to! pk-read-of-choice-a h pk-read-of-choice-n) (set! pk-read-of-choice-acc (+ pk-read-of-choice-acc (vector-ref h 1))))
(pk-read-of-choice-copy-to! pk-read-of-choice-a pk-read-of-choice-a pk-read-of-choice-n)
(display pk-read-of-choice-acc) (newline)

;; pk-turns
(display "pk-turns") (newline)
(define pk-turns-n 6)
(define pk-turns-a (make-vector pk-turns-n 1.0))
(define (pk-turns-ramp pk-turns-n x) (let ((v (make-vector pk-turns-n x))) (do ((i 0 (+ i 1))) ((= i pk-turns-n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (pk-turns-twice! v pk-turns-n) (do ((i 0 (+ i 1))) ((= i pk-turns-n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (pk-turns-total v pk-turns-n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i pk-turns-n)) (set! s (+ s (vector-ref v i)))) s))
(define pk-turns-acc 0.0)
(do ((j 0 (+ j 1)) (v pk-turns-a w) (w (pk-turns-ramp pk-turns-n 0.25) v)) ((= j 3)) (pk-turns-twice! pk-turns-a pk-turns-n) (let ((x v)) (pk-turns-twice! x pk-turns-n) (set! pk-turns-acc (+ pk-turns-acc (pk-turns-total x pk-turns-n)))))
(display pk-turns-acc) (display " ") (display (pk-turns-total pk-turns-a pk-turns-n)) (newline)

;; pk-turns-unread
(display "pk-turns-unread") (newline)
(define pk-turns-unread-n 6)
(define pk-turns-unread-a (make-vector pk-turns-unread-n 1.0))
(define (pk-turns-unread-ramp pk-turns-unread-n x) (let ((v (make-vector pk-turns-unread-n x))) (do ((i 0 (+ i 1))) ((= i pk-turns-unread-n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (pk-turns-unread-twice! v pk-turns-unread-n) (do ((i 0 (+ i 1))) ((= i pk-turns-unread-n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (pk-turns-unread-total v pk-turns-unread-n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i pk-turns-unread-n)) (set! s (+ s (vector-ref v i)))) s))
(do ((j 0 (+ j 1)) (v pk-turns-unread-a w) (w (pk-turns-unread-ramp pk-turns-unread-n 0.25) v)) ((= j 3)) (pk-turns-unread-twice! pk-turns-unread-a pk-turns-unread-n) (let ((s 1.0)) (define x (let ((t 2.0)) (pk-turns-unread-twice! pk-turns-unread-a pk-turns-unread-n) v)) (vector-set! pk-turns-unread-a 1 s)))
(define pk-turns-unread-g (make-vector 6 1.0))
(do ((j 0 (+ j 1)) (v pk-turns-unread-g w) (w (make-vector 6 0.5) v)) ((= j 3)) (pk-turns-unread-twice! pk-turns-unread-g pk-turns-unread-n) (let ((s 1.0)) (define x (let ((t 2.0)) (pk-turns-unread-twice! pk-turns-unread-g pk-turns-unread-n) v)) (vector-set! pk-turns-unread-g 1 s)))
(display (pk-turns-unread-total pk-turns-unread-a pk-turns-unread-n)) (display " ") (display (pk-turns-unread-total pk-turns-unread-g pk-turns-unread-n)) (newline)

;; pk-replaced-by-call: the statements of the top level
(display "pk-replaced-by-call") (newline)
(define pk-replaced-by-call-g (make-vector 4 1.0))
(define (pk-replaced-by-call-new! x) (set! pk-replaced-by-call-g (make-vector 4 x)))
(define (pk-replaced-by-call-f v) (pk-replaced-by-call-new! 5.0) (vector-ref v 1))
(display (pk-replaced-by-call-f pk-replaced-by-call-g)) (display " ")
(let ((v pk-replaced-by-call-g)) (pk-replaced-by-call-new! 6.0) (display (vector-ref v 1)) (display " ") (display (vector-ref pk-replaced-by-call-g 1)))
(newline)
