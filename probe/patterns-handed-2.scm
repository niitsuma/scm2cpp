;; Small programs, one form each: loops, lists and literals that stand where a vector is handed on, inside the head of another loop or the argument of a function value.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qj-loop-in-a-loop-begin
(define (qj-loop-in-a-loop-begin-f v u n) (let next ((i 0) (a u)) (if (< i 1) (next (+ i 1) v) (begin (let again ((j 0) (b u)) (if (< j 1) (again (+ j 1) a) (begin (vector-set! v 0 1.5) (vector-ref b 0))))))))
(define (qj-loop-in-a-loop-begin-main) (let ((n 4)) (display (qj-loop-in-a-loop-begin-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-loop-in-a-loop
(define (qj-loop-in-a-loop-f v u n) (let next ((i 0) (a u)) (if (< i 1) (next (+ i 1) v) (let again ((j 0) (b u)) (if (< j 1) (again (+ j 1) a) (begin (vector-set! v 0 1.5) (vector-ref b 0)))))))
(define (qj-loop-in-a-loop-main) (let ((n 4)) (display (qj-loop-in-a-loop-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-loop-in-a-result
(define (qj-loop-in-a-result-f v u n) (do ((i 0 (+ i 1)) (a u v)) ((= i 1) (let again ((j 0) (b u)) (if (< j 1) (again (+ j 1) a) (begin (vector-set! v 0 1.5) (vector-ref b 0)))))))
(define (qj-loop-in-a-result-main) (let ((n 4)) (display (qj-loop-in-a-result-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-do-in-a-result
(define (qj-do-in-a-result-f v u n) (do ((i 0 (+ i 1)) (a u v)) ((= i 1) (do ((j 0 (+ j 1)) (b u a)) ((= j 1) (vector-set! v 0 1.5) (vector-ref b 0))))))
(define (qj-do-in-a-result-main) (let ((n 4)) (display (qj-do-in-a-result-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-loop-in-a-loop-lambda
(define (qj-loop-in-a-loop-lambda-f v u n) (let next ((i 0) (a u)) (if (< i 1) (next (+ i 1) v) (let again ((j 0) (b u)) (if (< j 1) (again (+ j 1) a) (begin ((lambda (z) (vector-set! v 0 z)) 1.0) (vector-ref b 0)))))))
(define (qj-loop-in-a-loop-lambda-main) (let ((n 4)) (display (qj-loop-in-a-loop-lambda-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-loop-in-a-loop-element
(define (qj-loop-in-a-loop-element-f v u n) (let next ((i 0) (a u)) (if (< i 1) (next (+ i 1) v) (let again ((j 0) (s 0.0)) (if (< j 1) (again (+ j 1) (+ s (vector-ref a 0))) (begin ((lambda (z) (vector-set! v 0 z)) 1.0) (+ s (vector-ref v 0))))))))
(define (qj-loop-in-a-loop-element-main) (let ((n 4)) (display (qj-loop-in-a-loop-element-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-lambda-after-a-loop
(define (qj-lambda-after-a-loop-f v u n) (let next ((i 0) (a 1.0)) (if (< i 1) (next (+ i 1) 2.0) (let again ((j 0) (s 0.0)) (if (< j 1) (again (+ j 1) (+ s a)) ((lambda (z) (+ z s)) 1.0))))))
(define (qj-lambda-after-a-loop-main) (let ((n 4)) (display (qj-lambda-after-a-loop-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qj-promise-in-a-loop
(define (qj-promise-in-a-loop-f v u n acc) (let ((p (delay v))) (let next ((i 0) (a u)) (if (< i 1) (next (+ i 1) (force p)) (begin (let again ((j 0) (b u)) (if (< j 1) (again (+ j 1) a) (begin (set! acc (vector-ref b 0)) ((lambda (z) (vector-set! v 0 z)) 1.0) (+ acc (vector-ref b 0))))))))))
(define (qj-promise-in-a-loop-main) (let ((n 4)) (display (qj-promise-in-a-loop-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-numbers-cond
(define (qj-numbers-cond-f n) (let next ((i 0) (a 1.0)) (if (< i 3) (next (+ i 1) (* a 2.0)) (let again ((j 0) (s 0.0)) (cond ((= j 3) s) ((= j 1) (again (+ j 2) s)) (else (again (+ j 1) (+ s a))))))))
(define (qj-numbers-cond-main) (display (qj-numbers-cond-f 4)) (newline) 0)

;; qj-numbers-step
(define (qj-numbers-step-f n) (let next ((i 0) (a 1.0)) (if (< i 3) (next (+ i 1) (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s)))) a)))
(define (qj-numbers-step-main) (display (qj-numbers-step-f 4)) (newline) 0)

;; qj-numbers-three-deep
(define (qj-numbers-three-deep-f n) (let next ((i 0) (a 1.0)) (if (< i 3) (next (+ i 1) (* a 2.0)) (let mid ((k 0) (r 0.0)) (if (< k 2) (mid (+ k 1) (+ r a)) (let again ((j 0) (s r)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))))))))
(define (qj-numbers-three-deep-main) (display (qj-numbers-three-deep-f 4)) (newline) 0)

;; qj-numbers-three-deep-outer
(define (qj-numbers-three-deep-outer-f n) (let next ((i 0) (a 1.0)) (if (< i 3) (next (+ i 1) (* a 2.0)) (let mid ((k 0) (r 0.0)) (if (< k 2) (mid (+ k 1) (+ r 1.0)) (let again ((j 0) (s r)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))))))))
(define (qj-numbers-three-deep-outer-main) (display (qj-numbers-three-deep-outer-f 4)) (newline) 0)

;; qj-numbers-result
(define (qj-numbers-result-f n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((= i 3) (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))))))
(define (qj-numbers-result-main) (display (qj-numbers-result-f 4)) (newline) 0)

;; qj-numbers-result-value
(define (qj-numbers-result-value-f n) (+ 1.0 (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((= i 3) (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s)))))))
(define (qj-numbers-result-value-main) (display (qj-numbers-result-value-f 4)) (newline) 0)

;; qj-numbers-result-cond
(define (qj-numbers-result-cond-f n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((= i 3) (cond ((> a 3.0) (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s)))) (else a)))))
(define (qj-numbers-result-cond-main) (display (qj-numbers-result-cond-f 4)) (newline) 0)

;; qj-numbers-do-step
(define (qj-numbers-do-step-f n) (do ((i 0 (+ i 1)) (a 1.0 (+ a (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s)))))) ((= i 3) a)))
(define (qj-numbers-do-step-main) (display (qj-numbers-do-step-f 4)) (newline) 0)

;; qj-numbers-do-test
(define (qj-numbers-do-test-f n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((> (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))) 20.0) a)))
(define (qj-numbers-do-test-main) (display (qj-numbers-do-test-f 4)) (newline) 0)

;; qj-numbers-assigned
(define (qj-numbers-assigned-f n) (let ((a 1.0)) (do ((i 0 (+ i 1))) ((= i 3) (let again ((j 0) (s 0.0)) (let ((t (+ s a i))) (if (< j 3) (again (+ j 1) t) s)))) (set! a (* a 2.0)))))
(define (qj-numbers-assigned-main) (display (qj-numbers-assigned-f 4)) (newline) 0)

;; qj-heads: loops that stand in the test, the steps, the result or the body of another loop, and read its variables
(define (qj-heads-h0 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) (let again ((j 0) (s 0.0)) (if (< j 3) (again (+ j 1) (+ s a)) s)))))
(define (qj-heads-h1 v u n) (+ 0.5 (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((not (and (< i 5) (< (let again ((j 0) (s 0.0)) (if (< j 3) (again (+ j 1) (+ s (vector-ref w 0))) s)) 9.0))) (+ a (* 1.0 i))))))
(define (qj-heads-h2 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (let again ((j 0) (s 0.0)) (if (< j 3) (again (+ j 1) (+ s a)) s))) u) a)))) (* q 2.0)))
(define (qj-heads-h3 v u n) (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 2) (next (+ i 1) (+ b (let again ((j 0) (s 0.0)) (if (< j 3) (again (+ j 1) (+ s (vector-ref w 0))) s))) u) a))))
(define (qj-heads-h4 v u n) (+ 0.5 (let ((acc 0.0)) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) acc) (set! acc (+ acc (let again ((j 0) (s 0.0)) (let ((t (+ s (vector-ref w 0)))) (if (< j 3) (again (+ j 1) t) s)))))))))
(define (qj-heads-h5 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (if (and (< i 5) (< (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))) 9.0)) (next (+ i 1) (* a 2.0) u) (+ a (* 1.0 i)))))) (* q 2.0)))
(define (qj-heads-h6 v u n) (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (and (< i 5) (< (let again ((j 0) (s 0.0)) (let ((t (+ s (vector-ref w 0)))) (if (< j 3) (again (+ j 1) t) s))) 9.0)) (next (+ i 1) b u) (+ a (* 1.0 i))))))
(define (qj-heads-h7 v u n) (+ 0.5 (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((or (= i 5) (> (let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j 3) (again (+ j 1) t) s))) 9.0)) (+ a (* 1.0 i))))))
(define (qj-heads-h8 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 3) (next (+ i 1) b u) (do ((j 0 (+ j 1)) (s 0.0 (+ s a))) ((= j 3) s))))))) (* q 2.0)))
(define (qj-heads-h9 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) (do ((j 0 (+ j 1)) (s 0.0 (+ s (vector-ref w 0)))) ((= j 3) s)))))
(define (qj-heads-h10 v u n) (+ 0.5 (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((not (and (< i 5) (< (do ((j 0 (+ j 1)) (s 0.0 (+ s a))) ((= j 3) s)) 9.0))) (+ a (* 1.0 i))))))
(define (qj-heads-h11 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (do ((j 0 (+ j 1)) (s 0.0 (+ s (vector-ref w 0)))) ((= j 3) s))) u) a)))) (* q 2.0)))
(define (qj-heads-h12 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((or (= i 5) (> (let ((g (lambda (z) (+ z (vector-ref w 0))))) (g 1.5)) 9.0)) (+ a (* 1.0 i)))))
(define (qj-heads-h13 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (< i 3) (next (+ i 1) (* a 2.0) u) (let ((g (lambda (z) (+ z a)))) (g 1.5))))))
(define (qj-heads-h14 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 3) (next (+ i 1) b u) (let ((g (lambda (z) (+ z (vector-ref w 0))))) (g 1.5))))))) (* q 2.0)))
(define (qj-heads-h15 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) (let ((g (lambda (z) (+ z a)))) (g 1.5)))))
(define (qj-heads-h16 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (cond ((> a 1.0) (+ a 1.0)) (else a))) u) a))))
(define (qj-heads-h17 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 2) (next (+ i 1) (+ b (cond ((> (vector-ref w 0) 1.0) (+ (vector-ref w 0) 1.0)) (else (vector-ref w 0)))) u) a))))) (* q 2.0)))
(define (qj-heads-h18 v u n) (do ((i 0 (+ i 1)) (a 1.0 (+ 1.0 (cond ((> a 1.0) (+ a 1.0)) (else a)))) (w v u)) ((= i 2) a)))
(define (qj-heads-h19 v u n) (+ 0.5 (let ((acc 0.0)) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) acc) (set! acc (+ acc (cond ((> (vector-ref w 0) 1.0) (+ (vector-ref w 0) 1.0)) (else (vector-ref w 0)))))))))
(define (qj-heads-h20 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (and (< i 5) (< (let ((t (* (vector-ref w 0) 2.0))) (+ t (vector-ref w 0))) 9.0)) (next (+ i 1) b u) (+ a (* 1.0 i))))))) (* q 2.0)))
(define (qj-heads-h21 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((or (= i 5) (> (let ((t (* a 2.0))) (+ t a)) 9.0)) (+ a (* 1.0 i)))))
(define (qj-heads-h22 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (< i 3) (next (+ i 1) (* a 2.0) u) (let ((t (* (vector-ref w 0) 2.0))) (+ t (vector-ref w 0)))))))
(define (qj-heads-h23 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 3) (next (+ i 1) b u) (let ((t (* a 2.0))) (+ t a))))))) (* q 2.0)))
(define (qj-heads-h24 v u n) (let ((acc 0.0)) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) acc) (set! acc (+ acc ((lambda (z) (+ z a)) 1.5))))))
(define (qj-heads-h25 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (and (< i 5) (< ((lambda (z) (+ z (vector-ref w 0))) 1.5) 9.0)) (next (+ i 1) (* a 2.0) u) (+ a (* 1.0 i))))))
(define (qj-heads-h26 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (and (< i 5) (< ((lambda (z) (+ z a)) 1.5) 9.0)) (next (+ i 1) b u) (+ a (* 1.0 i))))))) (* q 2.0)))
(define (qj-heads-h27 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((or (= i 5) (> ((lambda (z) (+ z (vector-ref w 0))) 1.5) 9.0)) (+ a (* 1.0 i)))))
(define (qj-heads-h28 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 3) (next (+ i 1) b u) (begin (vector-set! v 1 (vector-ref w 0)) (vector-ref v 1)))))))
(define (qj-heads-h29 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) (begin (vector-set! v 1 a) (vector-ref v 1)))))) (* q 2.0)))
(define (qj-heads-h30 v u n) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((not (and (< i 5) (< (begin (vector-set! v 1 (vector-ref w 0)) (vector-ref v 1)) 9.0))) (+ a (* 1.0 i)))))
(define (qj-heads-h31 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (begin (vector-set! v 1 a) (vector-ref v 1))) u) a))))
(define (qj-heads-h32 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (+ 1.0 (car (map (lambda (r) (+ r a)) (list 1.0 2.0))))) (w v u)) ((= i 2) a)))) (* q 2.0)))
(define (qj-heads-h33 v u n) (let ((acc 0.0)) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) acc) (set! acc (+ acc (car (map (lambda (r) (+ r (vector-ref w 0))) (list 1.0 2.0))))))))
(define (qj-heads-h34 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (if (and (< i 5) (< (car (map (lambda (r) (+ r a)) (list 1.0 2.0))) 9.0)) (next (+ i 1) (* a 2.0) u) (+ a (* 1.0 i))))))
(define (qj-heads-h35 v u n) (let ((q (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (and (< i 5) (< (car (map (lambda (r) (+ r (vector-ref w 0))) (list 1.0 2.0))) 9.0)) (next (+ i 1) b u) (+ a (* 1.0 i))))))) (* q 2.0)))
(define (qj-heads-h36 v u n) (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (let again ((j 0) (s 0.0)) (if (< j 2) (again (+ j 1) (+ s (let in ((k 0) (r 0.0)) (let ((t (+ r (vector-ref w 0)))) (if (< k 2) (in (+ k 1) t) (+ r (* 1.0 j))))))) s))) u) a)))
(define (qj-heads-h37 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 2) (next (+ i 1) (+ b (let again ((j 0) (s 0.0)) (if (< j 2) (again (+ j 1) (+ s (let in ((k 0) (r 0.0)) (let ((t (+ r a))) (if (< k 2) (in (+ k 1) t) (+ r (* 1.0 j))))))) s))) u) a)))))
(define (qj-heads-h38 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (+ 1.0 (let again ((j 0) (s 0.0)) (if (< j 2) (again (+ j 1) (+ s (let in ((k 0) (r 0.0)) (let ((t (+ r (vector-ref w 0)))) (if (< k 2) (in (+ k 1) t) (+ r (* 1.0 j))))))) s)))) (w v u)) ((= i 2) a)))) (* q 2.0)))
(define (qj-heads-h39 v u n) (let ((acc 0.0)) (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((= i 3) acc) (set! acc (+ acc (let again ((j 0) (s 0.0)) (if (< j 2) (again (+ j 1) (+ s (let in ((k 0) (r 0.0)) (let ((t (+ r a))) (if (< k 2) (in (+ k 1) t) (+ r (* 1.0 j))))))) s)))))))
(define (qj-heads-h40 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (and (< i 5) (< (case (if (> a 1.0) 1 2) ((1) (+ a 1.0)) (else a)) 9.0)) (next (+ i 1) b u) (+ a (* 1.0 i)))))))
(define (qj-heads-h41 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((or (= i 5) (> (case (if (> (vector-ref w 0) 1.0) 1 2) ((1) (+ (vector-ref w 0) 1.0)) (else (vector-ref w 0))) 9.0)) (+ a (* 1.0 i)))))) (* q 2.0)))
(define (qj-heads-h42 v u n) (let next ((i 0) (a 1.0) (w v)) (if (< i 3) (next (+ i 1) (* a 2.0) u) (case (if (> a 1.0) 1 2) ((1) (+ a 1.0)) (else a)))))
(define (qj-heads-h43 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 3) (next (+ i 1) b u) (case (if (> (vector-ref w 0) 1.0) 1 2) ((1) (+ (vector-ref w 0) 1.0)) (else (vector-ref w 0))))))))
(define (qj-heads-h44 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (* a 2.0)) (w v u)) ((not (and (< i 5) (< (let go ((k 0)) (if (= k 2) (vector-ref w 0) (+ (vector-ref w 0) (go (+ k 1))))) 9.0))) (+ a (* 1.0 i)))))) (* q 2.0)))
(define (qj-heads-h45 v u n) (let next ((i 0) (a 1.0) (w v)) (if (< i 2) (next (+ i 1) (+ 1.0 (let go ((k 0)) (if (= k 2) a (+ a (go (+ k 1)))))) u) a)))
(define (qj-heads-h46 v u n) (+ 0.5 (let next ((i 0) (a 1.0) (w v)) (let ((b (* a 2.0))) (if (< i 2) (next (+ i 1) (+ b (let go ((k 0)) (if (= k 2) (vector-ref w 0) (+ (vector-ref w 0) (go (+ k 1)))))) u) a)))))
(define (qj-heads-h47 v u n) (let ((q (do ((i 0 (+ i 1)) (a 1.0 (+ 1.0 (let go ((k 0)) (if (= k 2) a (+ a (go (+ k 1))))))) (w v u)) ((= i 2) a)))) (* q 2.0)))
(define (qj-heads-main) (let ((n 4))
  (display (qj-heads-h0 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h1 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h2 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h3 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h4 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h5 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h6 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h7 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h8 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h9 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h10 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h11 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h12 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h13 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h14 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h15 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h16 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h17 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h18 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h19 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h20 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h21 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h22 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h23 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h24 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h25 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h26 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h27 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h28 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h29 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h30 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h31 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h32 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h33 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h34 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h35 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h36 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h37 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h38 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h39 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h40 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h41 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h42 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h43 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h44 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h45 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h46 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  (display (qj-heads-h47 (make-vector n 0.75) (make-vector n 1.25) n)) (newline)
  0))

;; qj-lists-in-an-array
(define (qj-lists-in-an-array-f v u n acc) (let ((a (vector (map (lambda (r) r) (list v u)) (list u u)))) ((lambda (z) (vector-set! (car (vector-ref a 0)) 0 z)) 0.5) (+ acc (vector-ref v 0))))
(define (qj-lists-in-an-array-main) (let ((n 4)) (display (qj-lists-in-an-array-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-lists-in-an-array-function
(define (qj-lists-in-an-array-function-both a b) (vector a b))
(define (qj-lists-in-an-array-function-f v u n acc) (let ((l (list v u)) (m (list u u))) (let ((a (qj-lists-in-an-array-function-both l m))) (vector-set! (car (vector-ref a 0)) 0 0.5) (+ acc (vector-ref v 0)))))
(define (qj-lists-in-an-array-function-main) (let ((n 4)) (display (qj-lists-in-an-array-function-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-lists-in-an-array-mapped
(define (qj-lists-in-an-array-mapped-both a b) (vector a b))
(define (qj-lists-in-an-array-mapped-f v u n acc) (let ((a (qj-lists-in-an-array-mapped-both (map (lambda (r) r) (list v u)) (map (lambda (r) r) (list u u))))) (vector-set! (car (vector-ref a 0)) 0 0.5) (+ acc (vector-ref v 0))))
(define (qj-lists-in-an-array-mapped-main) (let ((n 4)) (display (qj-lists-in-an-array-mapped-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-lists-in-an-array-consed
(define (qj-lists-in-an-array-consed-both a b) (vector a b))
(define (qj-lists-in-an-array-consed-f v u n acc) (let ((a (qj-lists-in-an-array-consed-both (cons v (list u)) (append (list u) (list u))))) (vector-set! (car (vector-ref a 0)) 0 0.5) (+ acc (vector-ref v 0))))
(define (qj-lists-in-an-array-consed-main) (let ((n 4)) (display (qj-lists-in-an-array-consed-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-lists-in-an-array-rest
(define (qj-lists-in-an-array-rest-both a b) (vector a b))
(define (qj-lists-in-an-array-rest-f v u n acc) (let ((l (list u v u))) (let ((a (qj-lists-in-an-array-rest-both (cdr l) (cdr l)))) (vector-set! (car (vector-ref a 0)) 0 0.5) (+ acc (vector-ref v 0)))))
(define (qj-lists-in-an-array-rest-main) (let ((n 4)) (display (qj-lists-in-an-array-rest-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-lists-in-an-array-chosen
(define (qj-lists-in-an-array-chosen-both a b) (vector a b))
(define (qj-lists-in-an-array-chosen-f v u n acc) (let ((a (qj-lists-in-an-array-chosen-both (if (> n 1) (map (lambda (r) r) (list v u)) (list u u)) (cdr (list u v u))))) (vector-set! (car (vector-ref a 0)) 0 0.5) (+ acc (vector-ref v 0))))
(define (qj-lists-in-an-array-chosen-main) (let ((n 4)) (display (qj-lists-in-an-array-chosen-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-closure-in-a-list
(define (qj-closure-in-a-list-f y i n acc) (let ((l (list (lambda () i) (lambda () y)))) (let ((a (list ((car l)) y))) (set! acc (vector-ref i 0)) (vector-fill! ((car l)) 1.0) (vector-set! i 0 1.0) (+ acc (vector-ref i 0)))))
(define (qj-closure-in-a-list-main) (let ((n 4)) (display (qj-closure-in-a-list-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-closure-in-a-list-filled
(define (qj-closure-in-a-list-filled-f y i n acc) (let ((l (list (lambda () i) (lambda () y)))) (vector-fill! ((car l)) 1.0) (+ acc (vector-ref i 1))))
(define (qj-closure-in-a-list-filled-main) (let ((n 4)) (display (qj-closure-in-a-list-filled-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-closure-gives-a-row
(define (qj-closure-gives-a-row-f i y n acc) (let ((l (list (lambda () (vector-ref i 1)) (lambda () y)))) (vector-fill! ((car l)) 1.0) (+ acc (vector-ref (vector-ref i 1) 0))))
(define (qj-closure-gives-a-row-main) (let ((n 4)) (let ((m (vector (make-vector n 0.25) (make-vector n 0.5)))) (display (qj-closure-gives-a-row-f m (make-vector n 0.75) n 0.0)) (newline) 0)))

;; qj-closures-give-rows
(define (qj-closures-give-rows-f i y n acc) (let ((l (list (lambda () (vector-ref i 1)) (lambda () (vector-ref i 0))))) (vector-set! ((car l)) 0 1.0) (+ acc (vector-ref (vector-ref i 1) 0))))
(define (qj-closures-give-rows-main) (let ((n 4)) (let ((m (vector (make-vector n 0.25) (make-vector n 0.5)))) (display (qj-closures-give-rows-f m (make-vector n 0.75) n 0.0)) (newline) 0)))

;; qj-closure-gives-a-row-list
(define (qj-closure-gives-a-row-list-f i y n acc) (let ((l (list (lambda () (vector-ref i 1)) (lambda () y)))) (let ((a (list ((car l)) y))) (vector-set! (car a) 0 1.0) (+ acc (vector-ref (vector-ref i 1) 0)))))
(define (qj-closure-gives-a-row-list-main) (let ((n 4)) (let ((m (vector (make-vector n 0.25) (make-vector n 0.5)))) (display (qj-closure-gives-a-row-list-f m (make-vector n 0.75) n 0.0)) (newline) 0)))

;; qj-closure-gives-a-row-both
(define (qj-closure-gives-a-row-both-f i y n acc) (let ((l (list (lambda () (vector-ref i 1)) (lambda () y)))) (let ((a (list ((car l)) y))) (vector-set! ((car l)) 0 1.0) (vector-set! (vector-ref i 1) 0 1.5) (+ acc (vector-ref (vector-ref i 1) 0)))))
(define (qj-closure-gives-a-row-both-main) (let ((n 4)) (let ((m (vector (make-vector n 0.25) (make-vector n 0.5)))) (display (qj-closure-gives-a-row-both-f m (make-vector n 0.75) n 0.0)) (newline) 0)))

;; qj-closure-gives-a-row-filled
(define (qj-closure-gives-a-row-filled-f i y n acc) (let ((l (list (lambda () (vector-ref i 1)) (lambda () y)))) (vector-fill! ((car l)) 1.0) (vector-set! (vector-ref i 1) 0 1.5) (+ acc (vector-ref (vector-ref i 1) 3))))
(define (qj-closure-gives-a-row-filled-main) (let ((n 4)) (let ((m (vector (make-vector n 0.25) (make-vector n 0.5)))) (display (qj-closure-gives-a-row-filled-f m (make-vector n 0.75) n 0.0)) (newline) 0)))

;; qj-list-made-there-cons
(define (qj-list-made-there-cons-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-cons-f v u n acc) (qj-list-made-there-cons-put (cons v (list u)) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-cons-main) (let ((n 4)) (display (qj-list-made-there-cons-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-map
(define (qj-list-made-there-map-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-map-f v u n acc) (qj-list-made-there-map-put (map (lambda (r) r) (list v u)) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-map-main) (let ((n 4)) (display (qj-list-made-there-map-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-rest
(define (qj-list-made-there-rest-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-rest-f v u n acc) (qj-list-made-there-rest-put (cdr (list u v)) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-rest-main) (let ((n 4)) (display (qj-list-made-there-rest-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-let
(define (qj-list-made-there-let-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-let-f v u n acc) (qj-list-made-there-let-put (let ((l (list v u))) l) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-let-main) (let ((n 4)) (display (qj-list-made-there-let-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-chosen
(define (qj-list-made-there-chosen-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-chosen-f v u n acc) (qj-list-made-there-chosen-put (if (> n 1) (list v u) (cons u (list v))) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-chosen-main) (let ((n 4)) (display (qj-list-made-there-chosen-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-function
(define (qj-list-made-there-function-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-function-g a b) (list a b))
(define (qj-list-made-there-function-f v u n acc) (qj-list-made-there-function-put (qj-list-made-there-function-g v u) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-function-main) (let ((n 4)) (display (qj-list-made-there-function-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-closure
(define (qj-list-made-there-closure-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-closure-f v u n acc) (let ((g (lambda (a b) (list a b)))) (qj-list-made-there-closure-put (g v u) 0 1.0) (+ acc (vector-ref v 0))))
(define (qj-list-made-there-closure-main) (let ((n 4)) (display (qj-list-made-there-closure-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-mapped
(define (qj-list-made-there-mapped-put l k x) (vector-set! (list-ref l k) 0 x))
(define (qj-list-made-there-mapped-f v u n acc) (qj-list-made-there-mapped-put (if (> n 1) (map (lambda (r) r) (list v u)) (list u v)) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-list-made-there-mapped-main) (let ((n 4)) (display (qj-list-made-there-mapped-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-table-made-there
(define (qj-table-made-there-put l k x) (vector-set! (hash-ref l k) 0 x))
(define (qj-table-made-there-g a) (let ((h (make-hash))) (hash-set! h 0 a) h))
(define (qj-table-made-there-f v u n acc) (qj-table-made-there-put (qj-table-made-there-g v) 0 1.0) (+ acc (vector-ref v 0)))
(define (qj-table-made-there-main) (let ((n 4)) (display (qj-table-made-there-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-list-made-there-numbers
(define (qj-list-made-there-numbers-total l) (+ (car l) (list-ref l 1)))
(define (qj-list-made-there-numbers-f v u n acc) (+ (qj-list-made-there-numbers-total (map (lambda (r) (* r 2.0)) (list 1.0 2.0))) (qj-list-made-there-numbers-total (append (list 3.0) (list 4.0))) (qj-list-made-there-numbers-total (cons 5.0 (list 6.0)))))
(define (qj-list-made-there-numbers-main) (let ((n 4)) (display (qj-list-made-there-numbers-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-tables-in-a-list
(define (qj-tables-in-a-list-put l x) (hash-set! (car l) 0 x) (hash-ref (list-ref l 0) 0))
(define (qj-tables-in-a-list-f v u n acc) (let ((h (make-hash)) (g (make-hash))) (+ acc (qj-tables-in-a-list-put (cons h (list g)) 1.5) (qj-tables-in-a-list-put (map (lambda (r) r) (list h g)) 2.5) (hash-ref h 0))))
(define (qj-tables-in-a-list-main) (let ((n 4)) (display (qj-tables-in-a-list-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-literal-two-deep
(define (qj-literal-two-deep-f v u n acc) (let ((a (vector (make-vector 2 u) (make-vector 2 v)))) (vector-set! v 0 1.0) (+ acc (vector-ref u 0))))
(define (qj-literal-two-deep-main) (let ((n 4)) (display (qj-literal-two-deep-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-literal-two-deep-read
(define (qj-literal-two-deep-read-f v u n acc) (let ((a (vector (make-vector 2 u) (make-vector 2 v)))) (vector-set! v 0 1.0) (+ acc (vector-ref (vector-ref (vector-ref a 1) 0) 0))))
(define (qj-literal-two-deep-read-main) (let ((n 4)) (display (qj-literal-two-deep-read-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-literal-two-deep-table
(define (qj-literal-two-deep-table-f v u n acc) (let ((h (make-hash))) (hash-set! h 0 v) (let ((b (hash-ref h 0))) (let ((a (vector (make-vector 2 u) (make-vector 2 b)))) (vector-set! b 0 1.0) (+ acc (vector-ref (vector-ref (vector-ref a 1) 1) 0))))))
(define (qj-literal-two-deep-table-main) (let ((n 4)) (display (qj-literal-two-deep-table-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-literal-mixed
(define (qj-literal-mixed-f v u n acc) (let ((h (make-hash))) (hash-set! h 0 v) (let ((b (hash-ref h 0))) (let ((a (vector (vector u u) (make-vector 2 b)))) (vector-set! b 0 1.0) (+ acc (vector-ref v 0))))))
(define (qj-literal-mixed-main) (let ((n 4)) (display (qj-literal-mixed-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-literal-of-a-row
(define qj-literal-of-a-row-size 4)
(define qj-literal-of-a-row-top-v (make-vector qj-literal-of-a-row-size 0.125))
(define (qj-literal-of-a-row-total i g)
  (do ((y 0 (+ y 1)) (n 0.0 (+ n (vector-ref i y)))) ((= y g) n)))
(define (qj-literal-of-a-row-f19 w_2 g x i l n y v)
  (let ((w_3 (vector w_2 g)))
    (let ((a100 (make-vector 2 g)))
      (vector-set! a100 0 (vector-ref w_3 0))
      (let ((a101
             (vector (make-vector 2 (vector-ref a100 0)) (make-vector 2 g))))
        (vector-fill! (vector-ref a100 0) 2.0)
        (+ v (qj-literal-of-a-row-total w_2 n))))))
(define (qj-literal-of-a-row-main)
  (let ((v_15 4))
    (let ((v_27 (make-vector v_15 0.25))
          (y (make-vector v_15 0.5))
          (a (make-hash))
          (k (make-vector 2 (make-vector v_15 0.0)))
          (l (list (make-vector v_15 1.25) (make-vector v_15 1.75))))
      (vector-fill! qj-literal-of-a-row-top-v 0.125)
      (hash-set! a 1 (make-vector v_15 0.75))
      (vector-set! k 1 (make-vector v_15 0.625))
      (display (qj-literal-of-a-row-f19 v_27 y a k l v_15 (delay v_27) 0.0))
      (for-each
       (lambda (i) (display " ") (display (qj-literal-of-a-row-total i v_15)))
       (list v_27 y (hash-ref a 1) (vector-ref k 1) (car l) qj-literal-of-a-row-top-v))
      (newline))
    0))

;; qj-second-name-to-an-array
(define (qj-second-name-to-an-array-both a b) (vector a b))
(define (qj-second-name-to-an-array-g u k a) (let ((n a)) (let ((m (qj-second-name-to-an-array-both n u))) (vector-set! k 0 1.5) (+ (vector-ref a 0) (vector-ref (vector-ref m 0) 1)))))
(define (qj-second-name-to-an-array-f v u n acc) (+ acc (qj-second-name-to-an-array-g u v v)))
(define (qj-second-name-to-an-array-main) (let ((n 4)) (display (qj-second-name-to-an-array-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-function-of-itself
(define (qj-function-of-itself-both a b) (vector a b))
(define (qj-function-of-itself-g u k a n) (let ((x a)) (let ((m (qj-function-of-itself-both (qj-function-of-itself-both x u) (qj-function-of-itself-both u u)))) (vector-set! k 0 1.5) (+ (vector-ref a 0) (vector-ref (vector-ref (vector-ref m 0) 0) 0)))))
(define (qj-function-of-itself-f v u n acc) (let ((w (if (> n 1) v u))) (+ acc (qj-function-of-itself-g u v w n))))
(define (qj-function-of-itself-main) (let ((n 4)) (display (qj-function-of-itself-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-function-of-functions
(define (qj-function-of-functions-both a b) (vector a b))
(define (qj-function-of-functions-made qj-function-of-functions-g b) (let ((r (make-vector 2 qj-function-of-functions-g))) (vector-set! r 1 b) r))
(define (qj-function-of-functions-g u k a) (let ((n a)) (let ((m (qj-function-of-functions-made (qj-function-of-functions-both n u) (qj-function-of-functions-both u u)))) (vector-set! k 0 1.5) (vector-ref a 0))))
(define (qj-function-of-functions-f v u n acc) (let ((w (if (> n 1) v u))) (+ acc (qj-function-of-functions-g u v w))))
(define (qj-function-of-functions-main) (let ((n 4)) (display (qj-function-of-functions-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-second-name-parameters
(define (qj-second-name-parameters-both a b) (vector a b))
(define (qj-second-name-parameters-g u k a) (let ((n a)) (let ((m (qj-second-name-parameters-both n u))) (vector-set! k 0 1.5) (vector-ref a 0))))
(define (qj-second-name-parameters-f v u n acc) (let ((w (if (> n 1) v u))) (+ acc (qj-second-name-parameters-g u v w))))
(define (qj-second-name-parameters-main) (let ((n 4)) (display (qj-second-name-parameters-f (make-vector n 0.25) (make-vector n 0.5) n 0.0)) (newline) 0))

;; qj-second-name-to-a-value
(define (qj-second-name-to-a-value-use h a) (let ((n a)) (h n)))
(define (qj-second-name-to-a-value-main) (let ((v (vector 1.5 2.5))) (display (qj-second-name-to-a-value-use (lambda (x) (vector-ref x 0)) v)) (newline) 0))

;; qj-second-name-loop
(define (qj-second-name-loop-use h a k) (let loop ((n a) (i 0)) (if (< i k) (loop n (+ i 1)) (h n))))
(define (qj-second-name-loop-main) (let ((v (vector 1.5 2.5))) (qj-second-name-loop-use (lambda (x) (vector-set! x 0 4.5) 0) v 3) (display (vector-ref v 0)) (newline) 0))

;; qj-second-name-chosen
(define (qj-second-name-chosen-use h a b k) (let ((n (if (> k 1) a b))) (h n)))
(define (qj-second-name-chosen-main) (let ((v (vector 1.5 2.5)) (u (vector 3.0 4.0))) (qj-second-name-chosen-use (lambda (x) (vector-set! x 0 4.5) 0) v u 3) (display (vector-ref v 0)) (newline) 0))

;; qj-second-name-of-a-row
(define (qj-second-name-of-a-row-use h m n) (let ((x (vector-ref m 1))) (h x) (vector-ref (vector-ref m 1) 0)))
(define (qj-second-name-of-a-row-main) (let ((n 3)) (let ((m (vector (make-vector n 1.5) (make-vector n 2.5)))) (display (qj-second-name-of-a-row-use (lambda (x) (vector-set! x 0 4.5) 0) m n)) (newline) 0)))

;; qj-value-takes-a-list
(define (qj-value-takes-a-list-use h l) (h l))
(define (qj-value-takes-a-list-main) (let ((n 3)) (display (qj-value-takes-a-list-use (lambda (x) (vector-ref (car x) 0)) (list (make-vector n 1.0)))) (newline) 0))

;; qj-value-takes-a-list-numbers
(define (qj-value-takes-a-list-numbers-use h l) (h l))
(define (qj-value-takes-a-list-numbers-main) (let ((n 3)) (display (qj-value-takes-a-list-numbers-use (lambda (x) (car x)) (list 1.5 2.5))) (newline) 0))

;; qj-value-takes-a-table
(define (qj-value-takes-a-table-use h l) (h l))
(define (qj-value-takes-a-table-main) (let ((n 3)) (display (qj-value-takes-a-table-use (lambda (x) (vector-ref (hash-ref x 0) 0)) (let ((t (make-hash))) (hash-set! t 0 (make-vector n 1.5)) t))) (newline) 0))

;; qj-value-takes-a-promise
(define (qj-value-takes-a-promise-use g n) (let ((p (delay (make-vector n 1.0)))) (g (force p))))
(define (qj-value-takes-a-promise-main) (display (qj-value-takes-a-promise-use (lambda (v) (vector-ref v 0)) 2)) (newline) 0)

;; qj-value-takes-a-mapped-list
(define (qj-value-takes-a-mapped-list-use h l) (h l))
(define (qj-value-takes-a-mapped-list-f v w) (qj-value-takes-a-mapped-list-use (lambda (x) (vector-ref (car x) 0)) (map (lambda (x) x) (list v w))))
(define (qj-value-takes-a-mapped-list-main) (let ((n 3)) (display (qj-value-takes-a-mapped-list-f (make-vector n 1.0) (make-vector n 2.0))) (newline) 0))

;; qj-value-writes-a-list
(define (qj-value-writes-a-list-use h l) (h l))
(define (qj-value-writes-a-list-f v w) (qj-value-writes-a-list-use (lambda (x) (vector-set! (car x) 0 5.0) 0) (map (lambda (x) x) (list v w))) (vector-ref v 0))
(define (qj-value-writes-a-list-main) (let ((n 3)) (display (qj-value-writes-a-list-f (make-vector n 1.0) (make-vector n 2.0))) (newline) 0))

;; qj-value-takes-a-rest
(define (qj-value-takes-a-rest-use h l) (h l))
(define (qj-value-takes-a-rest-f v w) (let ((l (list v w))) (qj-value-takes-a-rest-use (lambda (x) (vector-ref (car x) 0)) (cdr l))))
(define (qj-value-takes-a-rest-main) (let ((n 3)) (display (qj-value-takes-a-rest-f (make-vector n 1.0) (make-vector n 2.0))) (newline) 0))

;; qj-value-takes-a-let
(define (qj-value-takes-a-let-use g n) (g (let ((x 1.5)) (make-vector n x))))
(define (qj-value-takes-a-let-main) (display (qj-value-takes-a-let-use (lambda (v) (vector-ref v 0)) 2)) (newline) 0)

;; qj-value-takes-a-made
(define (qj-value-takes-a-made-mk n) (make-vector n 2.5))
(define (qj-value-takes-a-made-use g n) (g (qj-value-takes-a-made-mk n)))
(define (qj-value-takes-a-made-main) (display (qj-value-takes-a-made-use (lambda (v) (vector-set! v 0 1.5) (vector-ref v 0)) 2)) (newline) 0)

;; qj-value-of-an-array
(define (qj-value-of-an-array-main) (let ((fs (vector (lambda (v) (vector-ref v 0)) (lambda (v) (vector-ref v 1)))) (n 2)) (display ((vector-ref fs 1) (vector-map (lambda (x) (* x 2.0)) (make-vector n 1.5)))) (newline) 0))

;; qj-value-takes-a-mapped
(define (qj-value-takes-a-mapped-use g n) (g (vector-map (lambda (x) (* x 2.0)) (make-vector n 1.5))))
(define (qj-value-takes-a-mapped-main) (display (qj-value-takes-a-mapped-use (lambda (v) (vector-ref v 0)) 2)) (newline) 0)

;; qj-value-takes-one-of-two
(define (qj-value-takes-one-of-two-use g a b n) (g (if (> n 1) a b)))
(define (qj-value-takes-one-of-two-main) (let ((n 2)) (display (qj-value-takes-one-of-two-use (lambda (v) (vector-ref v 0)) (make-vector 3 4.5) (make-vector n 5.5) n))) (newline) 0)

;; qj-value-writes-one-of-two
(define (qj-value-writes-one-of-two-use g a n) (g (if (> n 1) a (make-vector n 1.0))) (vector-ref a 0))
(define (qj-value-writes-one-of-two-main) (let ((n 2)) (display (qj-value-writes-one-of-two-use (lambda (v) (vector-set! v 0 1.0) (vector-ref v 0)) (make-vector n 4.5) n))) (newline) 0)

;; qj-value-writes-one-of-two-constant
(define (qj-value-writes-one-of-two-constant-use g) (let ((a (make-vector 3 4.5)) (b (make-vector 3 5.5))) (g (if (> (vector-ref b 0) 1.0) a b)) (vector-ref a 0)))
(define (qj-value-writes-one-of-two-constant-main) (display (qj-value-writes-one-of-two-constant-use (lambda (v) (vector-set! v 0 1.0) (vector-ref v 0)))) (newline) 0)

;; qj-value-writes-a-new-one-or-not
(define (qj-value-writes-a-new-one-or-not-use g) (let ((a (make-vector 3 4.5)) (b (make-vector 3 5.5))) (g (if (> (vector-ref b 0) 1.0) a (make-vector 3 1.0))) (vector-ref a 0)))
(define (qj-value-writes-a-new-one-or-not-main) (display (qj-value-writes-a-new-one-or-not-use (lambda (v) (vector-set! v 0 1.0) (vector-ref v 0)))) (newline) 0)

;; qj-mapped-row-loop
(define (qj-mapped-row-loop-f v u n) (do ((i 0 (+ i 1)) (a u (vector-ref (vector-map (lambda (r) r) (vector v u)) 0))) ((= i 1) (vector-set! a 0 0.5) (vector-ref v 0))))
(define (qj-mapped-row-loop-main) (let ((n 4)) (display (qj-mapped-row-loop-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row
(define (qj-mapped-row-f v u n) (let ((a (vector-ref (vector-map (lambda (r) r) (vector v u)) 0))) (vector-set! a 0 0.5) (vector-ref v 0)))
(define (qj-mapped-row-main) (let ((n 4)) (display (qj-mapped-row-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-element-loop
(define (qj-mapped-element-loop-f v u n) (do ((i 0 (+ i 1)) (a u (car (map (lambda (r) r) (list v u))))) ((= i 1) (vector-set! a 0 0.5) (vector-ref v 0))))
(define (qj-mapped-element-loop-main) (let ((n 4)) (display (qj-mapped-element-loop-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-assigned
(define (qj-mapped-row-assigned-f v u n) (let ((a u)) (set! a (vector-ref (vector-map (lambda (r) r) (vector v u)) 0)) (vector-set! a 0 0.5) (vector-ref v 0)))
(define (qj-mapped-row-assigned-main) (let ((n 4)) (display (qj-mapped-row-assigned-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-chosen
(define (qj-mapped-row-chosen-f v u n) (let ((a (if (> n 2) (vector-ref (vector-map (lambda (r) r) (vector v u)) 0) u))) (vector-set! a 0 0.5) (vector-ref v 0)))
(define (qj-mapped-row-chosen-main) (let ((n 4)) (display (qj-mapped-row-chosen-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-named
(define (qj-mapped-row-named-f v u n) (do ((i 0 (+ i 1)) (a u (vector-ref (vector-map (lambda (r) (let ((s r)) s)) (vector v u)) 0))) ((= i 1) (vector-set! a 0 0.5) (vector-ref v 0))))
(define (qj-mapped-row-named-main) (let ((n 4)) (display (qj-mapped-row-named-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-function
(define (qj-mapped-row-function-id x) x)
(define (qj-mapped-row-function-f v u n) (do ((i 0 (+ i 1)) (a u (vector-ref (vector-map (lambda (r) (qj-mapped-row-function-id r)) (vector v u)) 0))) ((= i 1) (vector-set! a 0 0.5) (vector-ref v 0))))
(define (qj-mapped-row-function-main) (let ((n 4)) (display (qj-mapped-row-function-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-or-another
(define (qj-mapped-row-or-another-f v u n) (do ((i 0 (+ i 1)) (a u (vector-ref (vector-map (lambda (r) (if (> n 2) r u)) (vector v u)) 0))) ((= i 1) (vector-set! a 0 0.5) (vector-ref v 0))))
(define (qj-mapped-row-or-another-main) (let ((n 4)) (display (qj-mapped-row-or-another-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

;; qj-mapped-row-back
(define (qj-mapped-row-back-f v u n) (let ((m (vector v u))) (do ((i 0 (+ i 1)) (a u (vector-ref (vector-map (lambda (r) r) m) 0))) ((= i 1) (vector-set! a 0 0.5) (vector-ref (vector-ref m 0) 0)))))
(define (qj-mapped-row-back-main) (let ((n 4)) (display (qj-mapped-row-back-f (make-vector n 0.75) (make-vector n 1.25) n)) (newline) 0))

(define (main)
  (display "qj-loop-in-a-loop-begin") (newline)
  (qj-loop-in-a-loop-begin-main)
  (display "qj-loop-in-a-loop") (newline)
  (qj-loop-in-a-loop-main)
  (display "qj-loop-in-a-result") (newline)
  (qj-loop-in-a-result-main)
  (display "qj-do-in-a-result") (newline)
  (qj-do-in-a-result-main)
  (display "qj-loop-in-a-loop-lambda") (newline)
  (qj-loop-in-a-loop-lambda-main)
  (display "qj-loop-in-a-loop-element") (newline)
  (qj-loop-in-a-loop-element-main)
  (display "qj-lambda-after-a-loop") (newline)
  (qj-lambda-after-a-loop-main)
  (display "qj-promise-in-a-loop") (newline)
  (qj-promise-in-a-loop-main)
  (display "qj-numbers-cond") (newline)
  (qj-numbers-cond-main)
  (display "qj-numbers-step") (newline)
  (qj-numbers-step-main)
  (display "qj-numbers-three-deep") (newline)
  (qj-numbers-three-deep-main)
  (display "qj-numbers-three-deep-outer") (newline)
  (qj-numbers-three-deep-outer-main)
  (display "qj-numbers-result") (newline)
  (qj-numbers-result-main)
  (display "qj-numbers-result-value") (newline)
  (qj-numbers-result-value-main)
  (display "qj-numbers-result-cond") (newline)
  (qj-numbers-result-cond-main)
  (display "qj-numbers-do-step") (newline)
  (qj-numbers-do-step-main)
  (display "qj-numbers-do-test") (newline)
  (qj-numbers-do-test-main)
  (display "qj-numbers-assigned") (newline)
  (qj-numbers-assigned-main)
  (display "qj-heads") (newline)
  (qj-heads-main)
  (display "qj-lists-in-an-array") (newline)
  (qj-lists-in-an-array-main)
  (display "qj-lists-in-an-array-function") (newline)
  (qj-lists-in-an-array-function-main)
  (display "qj-lists-in-an-array-mapped") (newline)
  (qj-lists-in-an-array-mapped-main)
  (display "qj-lists-in-an-array-consed") (newline)
  (qj-lists-in-an-array-consed-main)
  (display "qj-lists-in-an-array-rest") (newline)
  (qj-lists-in-an-array-rest-main)
  (display "qj-lists-in-an-array-chosen") (newline)
  (qj-lists-in-an-array-chosen-main)
  (display "qj-closure-in-a-list") (newline)
  (qj-closure-in-a-list-main)
  (display "qj-closure-in-a-list-filled") (newline)
  (qj-closure-in-a-list-filled-main)
  (display "qj-closure-gives-a-row") (newline)
  (qj-closure-gives-a-row-main)
  (display "qj-closures-give-rows") (newline)
  (qj-closures-give-rows-main)
  (display "qj-closure-gives-a-row-list") (newline)
  (qj-closure-gives-a-row-list-main)
  (display "qj-closure-gives-a-row-both") (newline)
  (qj-closure-gives-a-row-both-main)
  (display "qj-closure-gives-a-row-filled") (newline)
  (qj-closure-gives-a-row-filled-main)
  (display "qj-list-made-there-cons") (newline)
  (qj-list-made-there-cons-main)
  (display "qj-list-made-there-map") (newline)
  (qj-list-made-there-map-main)
  (display "qj-list-made-there-rest") (newline)
  (qj-list-made-there-rest-main)
  (display "qj-list-made-there-let") (newline)
  (qj-list-made-there-let-main)
  (display "qj-list-made-there-chosen") (newline)
  (qj-list-made-there-chosen-main)
  (display "qj-list-made-there-function") (newline)
  (qj-list-made-there-function-main)
  (display "qj-list-made-there-closure") (newline)
  (qj-list-made-there-closure-main)
  (display "qj-list-made-there-mapped") (newline)
  (qj-list-made-there-mapped-main)
  (display "qj-table-made-there") (newline)
  (qj-table-made-there-main)
  (display "qj-list-made-there-numbers") (newline)
  (qj-list-made-there-numbers-main)
  (display "qj-tables-in-a-list") (newline)
  (qj-tables-in-a-list-main)
  (display "qj-literal-two-deep") (newline)
  (qj-literal-two-deep-main)
  (display "qj-literal-two-deep-read") (newline)
  (qj-literal-two-deep-read-main)
  (display "qj-literal-two-deep-table") (newline)
  (qj-literal-two-deep-table-main)
  (display "qj-literal-mixed") (newline)
  (qj-literal-mixed-main)
  (display "qj-literal-of-a-row") (newline)
  (qj-literal-of-a-row-main)
  (display "qj-second-name-to-an-array") (newline)
  (qj-second-name-to-an-array-main)
  (display "qj-function-of-itself") (newline)
  (qj-function-of-itself-main)
  (display "qj-function-of-functions") (newline)
  (qj-function-of-functions-main)
  (display "qj-second-name-parameters") (newline)
  (qj-second-name-parameters-main)
  (display "qj-second-name-to-a-value") (newline)
  (qj-second-name-to-a-value-main)
  (display "qj-second-name-loop") (newline)
  (qj-second-name-loop-main)
  (display "qj-second-name-chosen") (newline)
  (qj-second-name-chosen-main)
  (display "qj-second-name-of-a-row") (newline)
  (qj-second-name-of-a-row-main)
  (display "qj-value-takes-a-list") (newline)
  (qj-value-takes-a-list-main)
  (display "qj-value-takes-a-list-numbers") (newline)
  (qj-value-takes-a-list-numbers-main)
  (display "qj-value-takes-a-table") (newline)
  (qj-value-takes-a-table-main)
  (display "qj-value-takes-a-promise") (newline)
  (qj-value-takes-a-promise-main)
  (display "qj-value-takes-a-mapped-list") (newline)
  (qj-value-takes-a-mapped-list-main)
  (display "qj-value-writes-a-list") (newline)
  (qj-value-writes-a-list-main)
  (display "qj-value-takes-a-rest") (newline)
  (qj-value-takes-a-rest-main)
  (display "qj-value-takes-a-let") (newline)
  (qj-value-takes-a-let-main)
  (display "qj-value-takes-a-made") (newline)
  (qj-value-takes-a-made-main)
  (display "qj-value-of-an-array") (newline)
  (qj-value-of-an-array-main)
  (display "qj-value-takes-a-mapped") (newline)
  (qj-value-takes-a-mapped-main)
  (display "qj-value-takes-one-of-two") (newline)
  (qj-value-takes-one-of-two-main)
  (display "qj-value-writes-one-of-two") (newline)
  (qj-value-writes-one-of-two-main)
  (display "qj-value-writes-one-of-two-constant") (newline)
  (qj-value-writes-one-of-two-constant-main)
  (display "qj-value-writes-a-new-one-or-not") (newline)
  (qj-value-writes-a-new-one-or-not-main)
  (display "qj-mapped-row-loop") (newline)
  (qj-mapped-row-loop-main)
  (display "qj-mapped-row") (newline)
  (qj-mapped-row-main)
  (display "qj-mapped-element-loop") (newline)
  (qj-mapped-element-loop-main)
  (display "qj-mapped-row-assigned") (newline)
  (qj-mapped-row-assigned-main)
  (display "qj-mapped-row-chosen") (newline)
  (qj-mapped-row-chosen-main)
  (display "qj-mapped-row-named") (newline)
  (qj-mapped-row-named-main)
  (display "qj-mapped-row-function") (newline)
  (qj-mapped-row-function-main)
  (display "qj-mapped-row-or-another") (newline)
  (qj-mapped-row-or-another-main)
  (display "qj-mapped-row-back") (newline)
  (qj-mapped-row-back-main)
  0)
