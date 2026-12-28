;; Small programs, one form each: arguments in order through recursion, rows, strings and closures; or with elements and calls.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; pq-a-and-call-num
(define (pq-a-and-call-num-sq x) (* x x))
(define (pq-a-and-call-num-f x) (let ((r 0)) (if (and (> x 3) (> (pq-a-and-call-num-sq x) 20)) (set! r 1)) r))
(define (pq-a-and-call-num-main) (display (pq-a-and-call-num-f 5)) (newline) (display (pq-a-and-call-num-f 4)) (newline) 0)

;; pq-a-or-bool-param
(define (pq-a-or-bool-param-f a b) (if (or a (not b)) 1 0))
(define (pq-a-or-bool-param-g a b) (or a b))
(define (pq-a-or-bool-param-main) (display (pq-a-or-bool-param-f #f #t)) (newline) (display (if (pq-a-or-bool-param-g #f #t) 1 0)) (newline) 0)

;; pq-a-or-call-num
(define (pq-a-or-call-num-sq x) (* x x))
(define (pq-a-or-call-num-f x) (or (and (> x 3) (pq-a-or-call-num-sq x)) 1))
(define (pq-a-or-call-num-main) (display (pq-a-or-call-num-f 5)) (newline) (display (pq-a-or-call-num-f 1)) (newline) 0)

;; pq-a-or-nested-let
(define (pq-a-or-nested-let-f x) (let ((y (or (and (< x 0) (- x)) x))) (* y (or (and (> y 5) 5) y))))
(define (pq-a-or-nested-let-main) (display (pq-a-or-nested-let-f -3)) (newline) (display (pq-a-or-nested-let-f 9)) (newline) 0)

;; pq-a-or-param-vec
(define (pq-a-or-param-vec-f v i n) (or (and (< i n) (vector-ref v i)) 0))
(define (pq-a-or-param-vec-main) (display (pq-a-or-param-vec-f (vector 4 5) 1 2)) (newline) (display (pq-a-or-param-vec-f (vector 4 5) 2 2)) (newline) 0)

;; pq-a-or-search
(define (pq-a-or-search-find v x lo hi) (if (>= lo hi) -1 (if (= (vector-ref v lo) x) lo (pq-a-or-search-find v x (+ lo 1) hi))))
(define (pq-a-or-search-f v) (let ((i (pq-a-or-search-find v 7 0 3))) (or (and (>= i 0) i) 99)))
(define (pq-a-or-search-main) (display (pq-a-or-search-f (vector 1 7 3))) (newline) (display (pq-a-or-search-f (vector 1 2 3))) (newline) 0)

;; pq-a-order-hash
(define pq-a-order-hash-h (make-hash))
(define (pq-a-order-hash-cnt! k) (hash-set! pq-a-order-hash-h k (+ 1 (hash-ref pq-a-order-hash-h k 0))) (hash-ref pq-a-order-hash-h k 0))
(define (pq-a-order-hash-main) (display (+ (* 100 (pq-a-order-hash-cnt! 1)) (* 10 (pq-a-order-hash-cnt! 1)) (pq-a-order-hash-cnt! 2))) (newline) (display (hash-count pq-a-order-hash-h)) (newline) 0)

;; pq-a-order-named-let
(define pq-a-order-named-let-n 0)
(define (pq-a-order-named-let-tick) (set! pq-a-order-named-let-n (+ pq-a-order-named-let-n 1)) pq-a-order-named-let-n)
(define (pq-a-order-named-let-main) (display (let loop ((i 0) (acc 0)) (if (= i 3) acc (loop (+ i 1) (+ (* acc 10) (- (* 3 (pq-a-order-named-let-tick)) (pq-a-order-named-let-tick))))))) (newline) 0)

;; pq-a-order-parser
(define pq-a-order-parser-pos 0)
(define (pq-a-order-parser-next s) (let ((c (vector-ref s pq-a-order-parser-pos))) (set! pq-a-order-parser-pos (+ pq-a-order-parser-pos 1)) c))
(define (pq-a-order-parser-expr s) (let ((c (pq-a-order-parser-next s))) (if (< c 10) c (if (= c 10) (+ (pq-a-order-parser-expr s) (pq-a-order-parser-expr s)) (- (pq-a-order-parser-expr s) (pq-a-order-parser-expr s))))))
(define (pq-a-order-parser-main) (display (pq-a-order-parser-expr (vector 11 10 5 3 11 9 4))) (newline) 0)

;; pq-a-order-real-int
(define pq-a-order-real-int-s 0.5)
(define (pq-a-order-real-int-up) (set! pq-a-order-real-int-s (* pq-a-order-real-int-s 2.0)) pq-a-order-real-int-s)
(define (pq-a-order-real-int-main) (display (+ (* 3 (pq-a-order-real-int-up)) (pq-a-order-real-int-up) 1)) (newline) (display (max (pq-a-order-real-int-up) (pq-a-order-real-int-up))) (newline) 0)

;; pq-a-order-rec-vec
(define (pq-a-order-rec-vec-build! v lo hi) (if (>= lo hi) 0 (let ((m (quotient (+ lo hi) 2))) (vector-set! v m (+ (vector-ref v m) 1)) (+ 1 (pq-a-order-rec-vec-build! v lo m) (pq-a-order-rec-vec-build! v (+ m 1) hi)))))
(define (pq-a-order-rec-vec-main) (let ((v (make-vector 10 0))) (display (pq-a-order-rec-vec-build! v 0 10)) (newline) (display (vector-ref v 9)) (newline)) 0)

;; pq-a-order-row-ref
(define (pq-a-order-row-ref-bump! v) (vector-set! v 0 (+ 1 (vector-ref v 0))) (vector-ref v 0))
(define (pq-a-order-row-ref-main) (let ((v (vector 0 10 20 30))) (display (+ (vector-ref v (pq-a-order-row-ref-bump! v)) (* 100 (vector-ref v (pq-a-order-row-ref-bump! v))))) (newline)) 0)

;; pq-a-order-string
(define pq-a-order-string-n 0)
(define (pq-a-order-string-tick) (set! pq-a-order-string-n (+ pq-a-order-string-n 1)) pq-a-order-string-n)
(define (pq-a-order-string-main) (display (string-append (number->string (pq-a-order-string-tick)) "-" (number->string (pq-a-order-string-tick)))) (newline) 0)

;; pq-c-capture-widen
(define (pq-c-capture-widen-each f n) (do ((i 0 (+ i 1))) ((= i n)) (f i)))
(define (pq-c-capture-widen-up g) (g 1) 1)
(define (pq-c-capture-widen-main) (let ((s 0)) (pq-c-capture-widen-each (lambda (i) (set! s (+ s (* 0.5 i)))) 4) (display (+ s (* 10 (pq-c-capture-widen-up (lambda (i) (set! s (+ s i))))) s)) (newline)) 0)

;; pq-c-or-more
(define (pq-c-or-more-sign x) (cond ((< x 0) -1) ((> x 0) 1) (else 0)))
(define (pq-c-or-more-h x) (or (and (not (= x 0)) (pq-c-or-more-sign x)) 9))
(define (pq-c-or-more-main) (display (pq-c-or-more-h -4)) (newline) (display (pq-c-or-more-h 0)) (newline) 0)

;; pq-c-length: the length of a vector, beside an argument that gives the variable another
(define (pq-c-length-pair a b) (+ (* 10 a) b))
(define (pq-c-length-run n) (let ((v (make-vector n 1))) (pq-c-length-pair (begin (set! v (make-vector (+ n 4) 0)) 1) (vector-length v))))
(define (pq-c-length-main) (display (pq-c-length-run 3)) (newline) 0)

;; pq-c-same-name
(define (pq-c-same-name-each f n) (do ((i 0 (+ i 1))) ((= i n)) (f i)))
(define (pq-c-same-name-run n) (let ((s 0)) (pq-c-same-name-each (lambda (i) (set! s (+ s i))) n) s))
(define (pq-c-same-name-integ f a h n) (do ((i 0 (+ i 1)) (s 0 (+ s (* h (f (+ a (* i h))))))) ((= i n) s)))
(define (pq-c-same-name-main) (display (pq-c-same-name-run 4)) (newline) (display (pq-c-same-name-integ (lambda (x) (* x x)) 0.0 0.1 10)) (newline) 0)

(define (main)
  (display "pq-a-and-call-num") (newline)
  (pq-a-and-call-num-main)
  (display "pq-a-or-bool-param") (newline)
  (pq-a-or-bool-param-main)
  (display "pq-a-or-call-num") (newline)
  (pq-a-or-call-num-main)
  (display "pq-a-or-nested-let") (newline)
  (pq-a-or-nested-let-main)
  (display "pq-a-or-param-vec") (newline)
  (pq-a-or-param-vec-main)
  (display "pq-a-or-search") (newline)
  (pq-a-or-search-main)
  (display "pq-a-order-hash") (newline)
  (pq-a-order-hash-main)
  (display "pq-a-order-named-let") (newline)
  (pq-a-order-named-let-main)
  (display "pq-a-order-parser") (newline)
  (pq-a-order-parser-main)
  (display "pq-a-order-real-int") (newline)
  (pq-a-order-real-int-main)
  (display "pq-a-order-rec-vec") (newline)
  (pq-a-order-rec-vec-main)
  (display "pq-a-order-row-ref") (newline)
  (pq-a-order-row-ref-main)
  (display "pq-a-order-string") (newline)
  (pq-a-order-string-main)
  (display "pq-c-capture-widen") (newline)
  (pq-c-capture-widen-main)
  (display "pq-c-or-more") (newline)
  (pq-c-or-more-main)
  (display "pq-c-length") (newline)
  (pq-c-length-main)
  (display "pq-c-same-name") (newline)
  (pq-c-same-name-main)
  0)
