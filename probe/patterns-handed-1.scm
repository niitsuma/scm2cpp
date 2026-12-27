;; Small programs, one form each: one vector that goes from holder to holder -- a name, a function, an array, a list, a table, a promise, a closure, a loop -- written at one of them and read at another. tools/random-programs.rkt, --kind handed, makes such ones.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qi-copied-array-table
(define (qi-copied-array-table-tabled n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.75)) h))
(define (qi-copied-array-table-go-table-copy-a0 v u h n)
  (let ((t-table-copy-a0x (make-hash))) (hash-set! t-table-copy-a0x 0 v) (let ((m-table-copy-a0y (vector-copy (vector (hash-ref t-table-copy-a0x 0) u)))) (begin (vector-set! (vector-ref m-table-copy-a0y 0) 0 1.5) (vector-ref v 0)))))
(define (qi-copied-array-table-go-table-copy-a1 v u h n)
  (let ((t-table-copy-a1x (make-hash))) (hash-set! t-table-copy-a1x 0 v) (let ((m-table-copy-a1y (vector-copy (vector (hash-ref t-table-copy-a1x 0) u)))) (begin (vector-set! v 0 2.5) (vector-ref (vector-ref m-table-copy-a1y 0) 0)))))
(define (qi-copied-array-table-go-table-copy-b0 v u h n)
  (let ((t-table-copy-b0x (make-hash))) (hash-set! t-table-copy-b0x 0 (hash-ref h 1)) (let ((m-table-copy-b0y (vector-copy (vector (hash-ref t-table-copy-b0x 0) u)))) (begin (vector-set! (vector-ref m-table-copy-b0y 0) 0 1.5) (vector-ref (hash-ref h 1) 0)))))
(define (qi-copied-array-table-go-table-copy-b1 v u h n)
  (let ((t-table-copy-b1x (make-hash))) (hash-set! t-table-copy-b1x 0 (hash-ref h 1)) (let ((m-table-copy-b1y (vector-copy (vector (hash-ref t-table-copy-b1x 0) u)))) (begin (vector-set! (hash-ref h 1) 0 2.5) (vector-ref (vector-ref m-table-copy-b1y 0) 0)))))
(define (qi-copied-array-table-main) (let ((n 4))
  (display (qi-copied-array-table-go-table-copy-a0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-table-tabled n) n)) (newline)
  (display (qi-copied-array-table-go-table-copy-a1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-table-tabled n) n)) (newline)
  (display (qi-copied-array-table-go-table-copy-b0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-table-tabled n) n)) (newline)
  (display (qi-copied-array-table-go-table-copy-b1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-table-tabled n) n)) (newline)
  0))

;; qi-copied-array-mapped
(define (qi-copied-array-mapped-tabled n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.75)) h))
(define (qi-copied-array-mapped-go-lmap-copy-a0 v u h n)
  (let ((l-lmap-copy-a0x (map (lambda (r-lmap-copy-a0x) r-lmap-copy-a0x) (list v u)))) (let ((m-lmap-copy-a0y (vector-copy (vector (car l-lmap-copy-a0x) u)))) (begin (vector-set! (vector-ref m-lmap-copy-a0y 0) 0 1.5) (vector-ref v 0)))))
(define (qi-copied-array-mapped-go-lmap-copy-a1 v u h n)
  (let ((l-lmap-copy-a1x (map (lambda (r-lmap-copy-a1x) r-lmap-copy-a1x) (list v u)))) (let ((m-lmap-copy-a1y (vector-copy (vector (car l-lmap-copy-a1x) u)))) (begin (vector-set! v 0 2.5) (vector-ref (vector-ref m-lmap-copy-a1y 0) 0)))))
(define (qi-copied-array-mapped-go-lmap-copy-b0 v u h n)
  (let ((l-lmap-copy-b0x (map (lambda (r-lmap-copy-b0x) r-lmap-copy-b0x) (list (hash-ref h 1) u)))) (let ((m-lmap-copy-b0y (vector-copy (vector (car l-lmap-copy-b0x) u)))) (begin (vector-set! (vector-ref m-lmap-copy-b0y 0) 0 1.5) (vector-ref (hash-ref h 1) 0)))))
(define (qi-copied-array-mapped-go-lmap-copy-b1 v u h n)
  (let ((l-lmap-copy-b1x (map (lambda (r-lmap-copy-b1x) r-lmap-copy-b1x) (list (hash-ref h 1) u)))) (let ((m-lmap-copy-b1y (vector-copy (vector (car l-lmap-copy-b1x) u)))) (begin (vector-set! (hash-ref h 1) 0 2.5) (vector-ref (vector-ref m-lmap-copy-b1y 0) 0)))))
(define (qi-copied-array-mapped-main) (let ((n 4))
  (display (qi-copied-array-mapped-go-lmap-copy-a0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-mapped-tabled n) n)) (newline)
  (display (qi-copied-array-mapped-go-lmap-copy-a1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-mapped-tabled n) n)) (newline)
  (display (qi-copied-array-mapped-go-lmap-copy-b0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-mapped-tabled n) n)) (newline)
  (display (qi-copied-array-mapped-go-lmap-copy-b1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-mapped-tabled n) n)) (newline)
  0))

;; qi-copied-array-promise
(define (qi-copied-array-promise-tabled n) (let ((h (make-hash))) (hash-set! h 1 (make-vector n 0.75)) h))
(define (qi-copied-array-promise-go-promise-copy-a0 v u h n)
  (let ((p-promise-copy-a0x (delay v))) (let ((m-promise-copy-a0y (vector-copy (vector (force p-promise-copy-a0x) u)))) (begin (vector-set! (vector-ref m-promise-copy-a0y 0) 0 1.5) (vector-ref v 0)))))
(define (qi-copied-array-promise-go-promise-copy-a1 v u h n)
  (let ((p-promise-copy-a1x (delay v))) (let ((m-promise-copy-a1y (vector-copy (vector (force p-promise-copy-a1x) u)))) (begin (vector-set! v 0 2.5) (vector-ref (vector-ref m-promise-copy-a1y 0) 0)))))
(define (qi-copied-array-promise-go-promise-copy-b0 v u h n)
  (let ((p-promise-copy-b0x (delay (hash-ref h 1)))) (let ((m-promise-copy-b0y (vector-copy (vector (force p-promise-copy-b0x) u)))) (begin (vector-set! (vector-ref m-promise-copy-b0y 0) 0 1.5) (vector-ref (hash-ref h 1) 0)))))
(define (qi-copied-array-promise-go-promise-copy-b1 v u h n)
  (let ((p-promise-copy-b1x (delay (hash-ref h 1)))) (let ((m-promise-copy-b1y (vector-copy (vector (force p-promise-copy-b1x) u)))) (begin (vector-set! (hash-ref h 1) 0 2.5) (vector-ref (vector-ref m-promise-copy-b1y 0) 0)))))
(define (qi-copied-array-promise-main) (let ((n 4))
  (display (qi-copied-array-promise-go-promise-copy-a0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-promise-tabled n) n)) (newline)
  (display (qi-copied-array-promise-go-promise-copy-a1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-promise-tabled n) n)) (newline)
  (display (qi-copied-array-promise-go-promise-copy-b0 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-promise-tabled n) n)) (newline)
  (display (qi-copied-array-promise-go-promise-copy-b1 (make-vector n 0.25) (make-vector n 0.5) (qi-copied-array-promise-tabled n) n)) (newline)
  0))

;; qi-copied-array-named
(define (qi-copied-array-named-go v u n)
  (let ((l (list v u)))
    (let ((k (vector (car l) u))) (let ((m (vector-copy k))) (vector-set! (vector-ref m 0) 0 1.5) (vector-ref v 0)))))
(define (qi-copied-array-named-main) (let ((n 4)) (display (qi-copied-array-named-go (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-second-name
(define (qi-second-name-go v u) (let ((m (vector v u))) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (vector-ref m 0) 0)))
(define (qi-second-name-main) (let ((n 4)) (display (qi-second-name-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-inner-let-array
(define (qi-inner-let-array-both a b) (vector a b))
(define (qi-inner-let-array-go v u) (let ((m (qi-inner-let-array-both v u))) (let ((z 4.0)) (vector-set! v 0 z)) (vector-ref (vector-ref m 0) 0)))
(define (qi-inner-let-array-main) (let ((n 4)) (display (qi-inner-let-array-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-inner-let-promise
(define (qi-inner-let-promise-go v u) (let ((p (make-promise (lambda () v)))) (let ((m (vector (force p) u))) (let ((z 4.0)) (vector-set! v 0 z)) (vector-ref (vector-ref m 0) 0))))
(define (qi-inner-let-promise-main) (let ((n 4)) (display (qi-inner-let-promise-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-inner-let-list
(define (qi-inner-let-list-go v u) (let ((l (list v u))) (let ((z 4.0)) (vector-set! v 0 z)) (vector-ref (car l) 0)))
(define (qi-inner-let-list-main) (let ((n 4)) (display (qi-inner-let-list-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-lambda-called
(define (qi-lambda-called-go v u n) (let ((acc 0.0)) (let ((l (list v u))) ((lambda (z) (vector-set! v 0 z)) 4.0) (+ acc (vector-ref (car l) 0)))))
(define (qi-lambda-called-main) (let ((n 4)) (display (qi-lambda-called-go (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-second-name-table
(define (qi-second-name-table-go v u) (let ((h (make-hash))) (hash-set! h 0 v) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (hash-ref h 0) 0)))
(define (qi-second-name-table-main) (let ((n 4)) (display (qi-second-name-table-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-second-name-promise
(define (qi-second-name-promise-go v u) (let ((p (delay v))) (vector-ref (force p) 0) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (force p) 0)))
(define (qi-second-name-promise-main) (let ((n 4)) (display (qi-second-name-promise-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-of-a-row
(define (qi-promise-of-a-row-both a b) (vector a b))
(define (qi-promise-of-a-row-go v u) (let ((m (qi-promise-of-a-row-both v u))) (let ((p (delay (vector-ref m 0)))) ((lambda (z) (vector-set! v 0 z)) 4.0) (vector-ref (force p) 0))))
(define (qi-promise-of-a-row-main) (let ((n 4)) (display (qi-promise-of-a-row-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-of-a-row-kept
(define (qi-promise-of-a-row-kept-both a b) (vector a b))
(define (qi-promise-of-a-row-kept-go v u) (let ((acc 0.0) (pp (delay v))) (let ((m (qi-promise-of-a-row-kept-both v u))) (let ((p (delay (vector-ref m 0)))) ((lambda (z) (vector-set! v 0 z)) 4.0) (+ acc (vector-ref (force p) 0))))))
(define (qi-promise-of-a-row-kept-main) (let ((n 4)) (display (qi-promise-of-a-row-kept-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-beside
(define (qi-promise-beside-go v u) (let ((pp (delay v))) (let ((m (vector v u))) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (vector-ref m 0) 0))))
(define (qi-promise-beside-main) (let ((n 4)) (display (qi-promise-beside-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-beside-named
(define (qi-promise-beside-named-go v u) (let ((pp (delay v))) (let ((m (vector v u))) (let ((q v)) (vector-set! q 0 2.5)) (let ((q (vector-ref m 0))) (vector-ref q 0)))))
(define (qi-promise-beside-named-main) (let ((n 4)) (display (qi-promise-beside-named-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-into-an-array
(define (qi-promise-into-an-array-both a b) (vector a b))
(define (qi-promise-into-an-array-go v u) (let ((acc 0.0) (pp (delay v))) (let ((p (delay v))) (let ((m (qi-promise-into-an-array-both (force p) u))) (let ((q v)) (vector-set! q 0 2.5)) (+ acc (let ((q (vector-ref m 0))) (vector-ref q 0)))))))
(define (qi-promise-into-an-array-main) (let ((n 4)) (display (qi-promise-into-an-array-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-promise-into-an-array-read
(define (qi-promise-into-an-array-read-both a b) (vector a b))
(define (qi-promise-into-an-array-read-go v u) (let ((p (delay v))) (let ((m (qi-promise-into-an-array-read-both (force p) u))) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (vector-ref m 0) 0))))
(define (qi-promise-into-an-array-read-main) (let ((n 4)) (display (qi-promise-into-an-array-read-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-list-into-an-array
(define (qi-list-into-an-array-go v u) (let ((l (list v u))) (let ((m (vector (car l) u))) (let ((q v)) (vector-set! q 0 2.5)) (let ((q (vector-ref m 0))) (vector-ref q 0)))))
(define (qi-list-into-an-array-main) (let ((n 4)) (display (qi-list-into-an-array-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-list-by-a-function
(define (qi-list-by-a-function-both a b) (vector a b))
(define (qi-list-by-a-function-go v u) (let ((l (list v u))) (let ((m (qi-list-by-a-function-both (car l) u))) (vector-set! v 0 2.5) (vector-ref (vector-ref m 0) 0))))
(define (qi-list-by-a-function-main) (let ((n 4)) (display (qi-list-by-a-function-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-list-by-a-function-written
(define (qi-list-by-a-function-written-both a b) (vector a b))
(define (qi-list-by-a-function-written-go v u) (let ((l (list v u))) (let ((m (qi-list-by-a-function-written-both (car l) u))) (vector-set! (car l) 0 2.5) (vector-ref (vector-ref m 0) 0))))
(define (qi-list-by-a-function-written-main) (let ((n 4)) (display (qi-list-by-a-function-written-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-list-by-a-function-back
(define (qi-list-by-a-function-back-both a b) (vector a b))
(define (qi-list-by-a-function-back-go v u) (let ((l (list v u))) (let ((m (qi-list-by-a-function-back-both (car l) u))) (vector-set! (vector-ref m 0) 0 2.5) (vector-ref (car l) 0))))
(define (qi-list-by-a-function-back-main) (let ((n 4)) (display (qi-list-by-a-function-back-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-table-into-an-array
(define (qi-table-into-an-array-go v u) (let ((h (make-hash))) (hash-set! h 0 v) (let ((m (vector (hash-ref h 0) u))) (let ((q v)) (vector-set! q 0 2.5)) (vector-ref (vector-ref m 0) 0))))
(define (qi-table-into-an-array-main) (let ((n 4)) (display (qi-table-into-an-array-go (make-vector n 0.25) (make-vector n 0.5))) (newline) 0))

;; qi-picked-out-of-an-array
(define (qi-picked-out-of-an-array-pick a b n) (if (> n 1) a b))
(define (qi-picked-out-of-an-array-go v u ll n) (let ((l (list (car ll) u))) ((lambda (z) (vector-set! (car ll) 0 z)) 4.0) (vector-ref (qi-picked-out-of-an-array-pick (vector-ref (vector (car l) u) 0) u n) 0)))
(define (qi-picked-out-of-an-array-main) (let ((n 4)) (display (qi-picked-out-of-an-array-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-picked-element
(define (qi-picked-element-pick a b n) (if (> n 1) a b))
(define (qi-picked-element-go v u ll n) (let ((l (list (car ll) u))) ((lambda (z) (vector-set! (car ll) 0 z)) 4.0) (vector-ref (qi-picked-element-pick (car l) u n) 0)))
(define (qi-picked-element-main) (let ((n 4)) (display (qi-picked-element-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-picked-promise
(define (qi-picked-promise-pick a b n) (if (> n 1) a b))
(define (qi-picked-promise-go v u ll n) (let ((p (delay (car ll)))) (let ((l (list (qi-picked-promise-pick (force p) u n) u))) ((lambda (z) (vector-set! (car ll) 0 z)) 1.5) (vector-ref (car l) 0))))
(define (qi-picked-promise-main) (let ((n 4)) (display (qi-picked-promise-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-array-by-a-function
(define (qi-array-by-a-function-made a b) (let ((m (make-vector 2 a))) (vector-set! m 1 b) m))
(define (qi-array-by-a-function-go v u ll n) (let ((x (vector (car ll) u))) (let ((y (qi-array-by-a-function-made (vector-ref x 0) u))) (let ((l (list (vector-ref y 0) u))) ((lambda (z) (vector-set! (car ll) 0 z)) 1.5) (vector-ref (car l) 0)))))
(define (qi-array-by-a-function-main) (let ((n 4)) (display (qi-array-by-a-function-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-array-by-a-function-list
(define (qi-array-by-a-function-list-made a b) (let ((m (make-vector 2 a))) (vector-set! m 1 b) m))
(define (qi-array-by-a-function-list-go v u ll n) (let ((y (qi-array-by-a-function-list-made (car ll) u))) (let ((l (list (vector-ref y 0) u))) ((lambda (z) (vector-set! (car ll) 0 z)) 1.5) (vector-ref (car l) 0))))
(define (qi-array-by-a-function-list-main) (let ((n 4)) (display (qi-array-by-a-function-list-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-mapped-table-table
(define (qi-mapped-table-table-go v u ll n) (let ((m (vector-map (lambda (r) r) (vector (car ll) u)))) (let ((t (make-hash))) (hash-set! t 0 (vector-ref m 0)) (let ((s (make-hash))) (hash-set! s 0 (hash-ref t 0)) ((lambda (z) (vector-set! (car ll) 0 z)) 4.0) (vector-ref (hash-ref s 0) 0)))))
(define (qi-mapped-table-table-main) (let ((n 4)) (display (qi-mapped-table-table-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-table-into-a-row
(define (qi-table-into-a-row-go v u ll n) (let ((t (make-hash))) (hash-set! t 0 (car ll)) (let ((m (make-vector 2 u))) (vector-set! m 0 (vector-ref (vector (hash-ref t 0) u) 0)) ((lambda (z) (vector-set! (car ll) 0 z)) 2.5) (vector-ref (vector-ref m 0) 0))))
(define (qi-table-into-a-row-main) (let ((n 4)) (display (qi-table-into-a-row-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-put-by-a-function-top-level
(define qi-put-by-a-function-top-level-h (make-hash))
(define qi-put-by-a-function-top-level-g (make-vector 4 0.5))
(define (qi-put-by-a-function-top-level-f x) (vector-set! qi-put-by-a-function-top-level-g 0 x) (hash-set! qi-put-by-a-function-top-level-h 0 qi-put-by-a-function-top-level-g) 0)
(define (qi-put-by-a-function-top-level-go v u ll n) (hash-set! qi-put-by-a-function-top-level-h 0 v) (qi-put-by-a-function-top-level-f 1.5) (let ((r (vector-ref (hash-ref qi-put-by-a-function-top-level-h 0) 0))) (qi-put-by-a-function-top-level-f 2.5) (+ r (vector-ref (hash-ref qi-put-by-a-function-top-level-h 0) 0))))
(define (qi-put-by-a-function-top-level-main) (let ((n 4)) (display (qi-put-by-a-function-top-level-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-put-the-first-time
(define qi-put-the-first-time-h (make-hash))
(define qi-put-the-first-time-g (make-vector 4 0.5))
(define (qi-put-the-first-time-f x) (vector-set! qi-put-the-first-time-g 0 x) (when (< x 2.0) (hash-set! qi-put-the-first-time-h 0 qi-put-the-first-time-g)) 0)
(define (qi-put-the-first-time-go v u ll n) (hash-set! qi-put-the-first-time-h 0 v) (qi-put-the-first-time-f 1.5) (let ((r (vector-ref (hash-ref qi-put-the-first-time-h 0) 0))) (qi-put-the-first-time-f 2.5) (+ r (vector-ref (hash-ref qi-put-the-first-time-h 0) 0))))
(define (qi-put-the-first-time-main) (let ((n 4)) (display (qi-put-the-first-time-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-put-the-first-time-argument
(define (qi-put-the-first-time-argument-f h g x) (vector-set! g 0 x) (when (< x 2.0) (hash-set! h 0 g)) 0)
(define (qi-put-the-first-time-argument-go v u ll n) (let ((h (make-hash))) (hash-set! h 0 v) (qi-put-the-first-time-argument-f h u 1.5) (let ((r (vector-ref (hash-ref h 0) 0))) (qi-put-the-first-time-argument-f h u 2.5) (+ r (vector-ref (hash-ref h 0) 0)))))
(define (qi-put-the-first-time-argument-main) (let ((n 4)) (display (qi-put-the-first-time-argument-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-put-in-a-round
(define (qi-put-in-a-round-go v u ll n) (let ((h (make-hash))) (hash-set! h 0 v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (hash-ref h 0) 0)))) ((= i 3) s) (vector-set! u 0 (* 1.0 i)) (when (= i 0) (hash-set! h 0 u)))))
(define (qi-put-in-a-round-main) (let ((n 4)) (display (qi-put-in-a-round-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-put-in-a-round-element
(define (qi-put-in-a-round-element-go v u ll n) (let ((h (make-hash))) (hash-set! h 0 v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (hash-ref h 0) 0)))) ((= i 3) s) (vector-set! (car ll) 0 (* 1.0 i)) (when (= i 0) (hash-set! h 0 (car ll))))))
(define (qi-put-in-a-round-element-main) (let ((n 4)) (display (qi-put-in-a-round-element-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) n)) (newline) 0))

;; qi-row-filled
(define (qi-row-filled-go v u ll mm n) (vector-fill! (vector-ref mm 1) 2.5) (vector-ref (vector-ref mm 1) 0))
(define (qi-row-filled-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-filled-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-filled-old-name
(define (qi-row-filled-old-name-go v u ll mm n) (let ((a (vector-ref mm 1))) (let ((b (make-vector n 0.0))) (set! b a) (vector-fill! (vector-ref mm 1) 2.5) (vector-ref b 0))))
(define (qi-row-filled-old-name-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-filled-old-name-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-given-to-a-name
(define (qi-row-given-to-a-name-go v u ll mm n) (let ((a (vector-ref mm 1))) (let ((b (make-vector n 0.0))) (set! b a) (vector-set! b 0 2.5) (vector-ref a 0))))
(define (qi-row-given-to-a-name-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-given-to-a-name-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-picked
(define (qi-every-place-picked-pick a b n) (if (> n 1) a b))
(define (qi-every-place-picked-go v u ll mm n) (let ((m (make-vector 2 (qi-every-place-picked-pick (car ll) u n)))) (let ((r (vector-ref m 1))) (vector-set! (car ll) 0 1.5) (vector-ref r 0))))
(define (qi-every-place-picked-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-picked-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-picked-loop
(define (qi-every-place-picked-loop-pick a b n) (if (> n 1) a b))
(define (qi-every-place-picked-loop-go v u ll mm n) (let ((m (make-vector 2 (qi-every-place-picked-loop-pick (car ll) u n)))) (do ((i 0 (+ i 1)) (a u (vector-ref m 1))) ((= i 1) (vector-set! (car ll) 0 1.5) (vector-ref a 0)))))
(define (qi-every-place-picked-loop-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-picked-loop-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-loop
(define (qi-every-place-loop-go v u ll mm n) (let ((m (make-vector 2 (car ll)))) (do ((i 0 (+ i 1)) (a u (vector-ref m 1))) ((= i 1) (vector-set! (car ll) 0 1.5) (vector-ref a 0)))))
(define (qi-every-place-loop-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-loop-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-loop-variable
(define (qi-every-place-loop-variable-go v u ll mm n) (let ((m (make-vector 2 v))) (do ((i 0 (+ i 1)) (a u (vector-ref m 1))) ((= i 1) (vector-set! v 0 1.5) (vector-ref a 0)))))
(define (qi-every-place-loop-variable-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-loop-variable-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-of-a-row-mapped
(define (qi-every-place-of-a-row-mapped-go v u ll mm n) (let ((l (map (lambda (r) r) (list (vector-ref mm 1) u)))) (let ((m (make-vector 2 (car l)))) ((lambda (z) (vector-set! (vector-ref (vector (vector-ref m 1) u) 0) 0 z)) 1.5) (vector-ref (vector-ref mm 1) 0))))
(define (qi-every-place-of-a-row-mapped-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-of-a-row-mapped-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-every-place-of-a-row
(define (qi-every-place-of-a-row-go v u ll mm n) (let ((m (make-vector 2 (vector-ref mm 1)))) ((lambda (z) (vector-set! (vector-ref (vector (vector-ref m 1) u) 0) 0 z)) 1.5) (vector-ref (vector-ref mm 1) 0)))
(define (qi-every-place-of-a-row-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-every-place-of-a-row-go (make-vector n 0.25) (make-vector n 0.5) (list (make-vector n 1.25) (make-vector n 1.75)) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-to-a-value
(define (qi-row-to-a-value-go f mm n) (f (vector-ref mm 1)) (vector-ref (vector-ref mm 1) 0))
(define (qi-row-to-a-value-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-to-a-value-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-to-a-value-and-read
(define (qi-row-to-a-value-and-read-go f mm n) (+ (f (vector-ref mm 1)) (vector-ref (vector-ref mm 1) 0)))
(define (qi-row-to-a-value-and-read-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-to-a-value-and-read-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-named-to-a-value
(define (qi-row-named-to-a-value-go f mm n) (let ((r (vector-ref mm 1))) (f r) (vector-ref (vector-ref mm 1) 0)))
(define (qi-row-named-to-a-value-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-named-to-a-value-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-to-one-of-two
(define (qi-row-to-one-of-two-go f mm n) (let ((g (if (> n 2) f (lambda (r) 1.0)))) (g (vector-ref mm 1))) (vector-ref (vector-ref mm 1) 0))
(define (qi-row-to-one-of-two-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-to-one-of-two-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-rows-in-a-loop
(define (qi-rows-in-a-loop-go f mm n) (do ((i 0 (+ i 1))) ((= i 2)) (f (vector-ref mm i))) (vector-ref (vector-ref mm 1) 0))
(define (qi-rows-in-a-loop-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-rows-in-a-loop-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-rows-for-each
(define (qi-rows-for-each-go f mm n) (vector-for-each f mm) (vector-ref (vector-ref mm 1) 0))
(define (qi-rows-for-each-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-rows-for-each-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-rows-for-each-lambda
(define (qi-rows-for-each-lambda-go f mm n) (vector-for-each (lambda (r) (vector-fill! r 3.0)) mm) (vector-ref (vector-ref mm 1) 0))
(define (qi-rows-for-each-lambda-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-rows-for-each-lambda-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-filled-by-a-function
(define (qi-row-filled-by-a-function-clear! m i) (vector-fill! (vector-ref m i) 0.125))
(define (qi-row-filled-by-a-function-go f mm n) (qi-row-filled-by-a-function-clear! mm 1) (vector-ref (vector-ref mm 1) 0))
(define (qi-row-filled-by-a-function-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-filled-by-a-function-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-row-filled-by-a-closure
(define (qi-row-filled-by-a-closure-go f mm n) (let ((g (lambda (i) (vector-fill! (vector-ref mm i) 0.125)))) (g 1) (vector-ref (vector-ref mm 1) 0)))
(define (qi-row-filled-by-a-closure-main) (let ((n 4)) (let ((mm (make-vector 2 (make-vector n 0.0)))) (vector-set! mm 0 (make-vector n 0.375)) (vector-set! mm 1 (make-vector n 0.625)) (display (qi-row-filled-by-a-closure-go (lambda (r) (vector-set! r 0 9.0) 0.5) mm n)) (newline) (display (vector-ref (vector-ref mm 1) 0)) (newline) 0)))

;; qi-array-and-its-row
(define (qi-array-and-its-row-rest b u n g) (let ((k (list g u))) (let ((w (cons u (list (car k))))) (let ((c (lambda (v) (vector-set! (vector-ref b 1) 0 v)))) (c 3.0)) (vector-ref (list-ref w 1) 0))))
(define (qi-array-and-its-row-f v u n) (let ((a (make-vector 2 v))) (qi-array-and-its-row-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-row-main) (let ((n 4)) (display (qi-array-and-its-row-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-row-list
(define (qi-array-and-its-row-list-rest b u n g) (let ((k (list g u))) (let ((c (lambda (v) (vector-set! (vector-ref b 1) 0 v)))) (c 3.0)) (vector-ref (car k) 0)))
(define (qi-array-and-its-row-list-f v u n) (let ((a (make-vector 2 v))) (qi-array-and-its-row-list-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-row-list-main) (let ((n 4)) (display (qi-array-and-its-row-list-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-row-written
(define (qi-array-and-its-row-written-rest b u n g) (let ((k (list g u))) (vector-set! (vector-ref b 1) 0 3.0) (vector-ref (car k) 0)))
(define (qi-array-and-its-row-written-f v u n) (let ((a (make-vector 2 v))) (qi-array-and-its-row-written-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-row-written-main) (let ((n 4)) (display (qi-array-and-its-row-written-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-row-plain
(define (qi-array-and-its-row-plain-rest b u n g) (vector-set! (vector-ref b 1) 0 3.0) (vector-ref g 0))
(define (qi-array-and-its-row-plain-f v u n) (let ((a (make-vector 2 v))) (qi-array-and-its-row-plain-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-row-plain-main) (let ((n 4)) (display (qi-array-and-its-row-plain-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-row-twice
(define (qi-array-and-its-row-twice-rest b u n g) (let ((k (list g u))) (let ((w (cons u (list (car k))))) (vector-set! (vector-ref b 1) 0 3.0) (vector-ref (list-ref w 1) 0))))
(define (qi-array-and-its-row-twice-f v u n) (let ((a (vector v u))) (qi-array-and-its-row-twice-rest a u n (vector-ref a 0))))
(define (qi-array-and-its-row-twice-main) (let ((n 4)) (display (qi-array-and-its-row-twice-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-last-row
(define (qi-array-and-its-last-row-rest b u n g) (let ((k (list g u))) (vector-set! (vector-ref b 1) 0 3.0) (vector-ref (car k) 0)))
(define (qi-array-and-its-last-row-f v u n) (let ((a (vector u v))) (qi-array-and-its-last-row-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-last-row-main) (let ((n 4)) (display (qi-array-and-its-last-row-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-list-and-its-element
(define (qi-list-and-its-element-rest b u n g) (let ((k (list g u))) (vector-set! (car b) 0 3.0) (vector-ref (car k) 0)))
(define (qi-list-and-its-element-f v u n) (let ((a (list v u))) (qi-list-and-its-element-rest a u n (car a))))
(define (qi-list-and-its-element-main) (let ((n 4)) (display (qi-list-and-its-element-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-list-and-its-element-array
(define (qi-list-and-its-element-array-rest b u n g) (let ((k (vector g u))) (vector-set! (car b) 0 3.0) (vector-ref (vector-ref k 0) 0)))
(define (qi-list-and-its-element-array-f v u n) (let ((a (list v u))) (qi-list-and-its-element-array-rest a u n (car a))))
(define (qi-list-and-its-element-array-main) (let ((n 4)) (display (qi-list-and-its-element-array-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-array-and-its-row-array
(define (qi-array-and-its-row-array-rest b u n g) (let ((k (vector g u))) (vector-set! (vector-ref b 1) 0 3.0) (vector-ref (vector-ref k 0) 0)))
(define (qi-array-and-its-row-array-f v u n) (let ((a (vector u v))) (qi-array-and-its-row-array-rest a u n (vector-ref a 1))))
(define (qi-array-and-its-row-array-main) (let ((n 4)) (display (qi-array-and-its-row-array-f (make-vector n 0.25) (make-vector n 0.5) n)) (newline) 0))

;; qi-every-place-filled
(define (qi-every-place-filled-f n) (let ((m (make-vector 4 (make-vector n 0.0)))) (vector-fill! m (make-vector n 1.0)) (vector-set! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-main) (display (qi-every-place-filled-f 3)) (newline) 0)

;; qi-every-place-filled-written-by
(define (qi-every-place-filled-written-by-put! v k x) (vector-set! v k x) x)
(define (qi-every-place-filled-written-by-f n) (let ((m (make-vector 4 (make-vector n 0.0)))) (vector-fill! m (make-vector n 1.0)) (qi-every-place-filled-written-by-put! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-written-by-main) (display (qi-every-place-filled-written-by-f 3)) (newline) 0)

;; qi-every-place-filled-named
(define (qi-every-place-filled-named-f n) (let ((m (make-vector 4 (make-vector n 0.0))) (v (make-vector n 1.0))) (vector-fill! m v) (vector-set! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-named-main) (display (qi-every-place-filled-named-f 3)) (newline) 0)

;; qi-every-place-filled-by
(define (qi-every-place-filled-by-fill! m v) (vector-fill! m v))
(define (qi-every-place-filled-by-f n) (let ((m (make-vector 4 (make-vector n 0.0)))) (qi-every-place-filled-by-fill! m (make-vector n 1.0)) (vector-set! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-by-main) (display (qi-every-place-filled-by-f 3)) (newline) 0)

;; qi-every-place-in-a-table
(define (qi-every-place-in-a-table-f n) (let ((h (make-hash))) (hash-set! h 0 (make-vector 4 (make-vector n 1.0))) (vector-set! (vector-ref (hash-ref h 0) 1) 0 5.0) (vector-ref (vector-ref (hash-ref h 0) 2) 0)))
(define (qi-every-place-in-a-table-main) (display (qi-every-place-in-a-table-f 3)) (newline) 0)

;; qi-every-place-by-a-function
(define (qi-every-place-by-a-function-g n) (make-vector n (make-vector 2 1.0)))
(define (qi-every-place-by-a-function-main) (let ((m (qi-every-place-by-a-function-g 3))) (vector-set! (vector-ref m 1) 0 5.0) (display (vector-ref (vector-ref m 2) 0)) (newline) 0))

;; qi-every-place-filled-made
(define (qi-every-place-filled-made-made n) (make-vector n 1.0))
(define (qi-every-place-filled-made-f n) (let ((m (make-vector n (make-vector n 0.0)))) (vector-fill! m (qi-every-place-filled-made-made n)) (vector-set! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-made-main) (display (qi-every-place-filled-made-f 3)) (newline) 0)

;; qi-every-place-filled-chosen
(define (qi-every-place-filled-chosen-f n) (let ((m (make-vector n (make-vector n 0.0)))) (vector-fill! m (if (> n 2) (make-vector n 1.0) (make-vector n 2.0))) (vector-set! (vector-ref m 0) 1 5.0) (vector-ref (vector-ref m 2) 1)))
(define (qi-every-place-filled-chosen-main) (display (qi-every-place-filled-chosen-f 3)) (newline) 0)

;; qi-every-place-a-table
(define (qi-every-place-a-table-f n) (let ((m (make-vector n (make-hash)))) (vector-fill! m (make-hash)) (hash-set! (vector-ref m 0) 1 2.5) (hash-ref (vector-ref m 2) 1 0.5)))
(define (qi-every-place-a-table-main) (display (qi-every-place-a-table-f 3)) (newline) 0)

;; qi-every-place-an-array
(define (qi-every-place-an-array-f n) (let ((m (make-vector n (make-vector 2 (make-vector 2 0.0))))) (vector-fill! m (make-vector 2 (make-vector 2 1.0))) (vector-set! (vector-ref (vector-ref m 0) 1) 0 5.0) (vector-ref (vector-ref (vector-ref m 2) 0) 0)))
(define (qi-every-place-an-array-main) (display (qi-every-place-an-array-f 3)) (newline) 0)

(define (main)
  (display "qi-copied-array-table") (newline)
  (qi-copied-array-table-main)
  (display "qi-copied-array-mapped") (newline)
  (qi-copied-array-mapped-main)
  (display "qi-copied-array-promise") (newline)
  (qi-copied-array-promise-main)
  (display "qi-copied-array-named") (newline)
  (qi-copied-array-named-main)
  (display "qi-second-name") (newline)
  (qi-second-name-main)
  (display "qi-inner-let-array") (newline)
  (qi-inner-let-array-main)
  (display "qi-inner-let-promise") (newline)
  (qi-inner-let-promise-main)
  (display "qi-inner-let-list") (newline)
  (qi-inner-let-list-main)
  (display "qi-lambda-called") (newline)
  (qi-lambda-called-main)
  (display "qi-second-name-table") (newline)
  (qi-second-name-table-main)
  (display "qi-second-name-promise") (newline)
  (qi-second-name-promise-main)
  (display "qi-promise-of-a-row") (newline)
  (qi-promise-of-a-row-main)
  (display "qi-promise-of-a-row-kept") (newline)
  (qi-promise-of-a-row-kept-main)
  (display "qi-promise-beside") (newline)
  (qi-promise-beside-main)
  (display "qi-promise-beside-named") (newline)
  (qi-promise-beside-named-main)
  (display "qi-promise-into-an-array") (newline)
  (qi-promise-into-an-array-main)
  (display "qi-promise-into-an-array-read") (newline)
  (qi-promise-into-an-array-read-main)
  (display "qi-list-into-an-array") (newline)
  (qi-list-into-an-array-main)
  (display "qi-list-by-a-function") (newline)
  (qi-list-by-a-function-main)
  (display "qi-list-by-a-function-written") (newline)
  (qi-list-by-a-function-written-main)
  (display "qi-list-by-a-function-back") (newline)
  (qi-list-by-a-function-back-main)
  (display "qi-table-into-an-array") (newline)
  (qi-table-into-an-array-main)
  (display "qi-picked-out-of-an-array") (newline)
  (qi-picked-out-of-an-array-main)
  (display "qi-picked-element") (newline)
  (qi-picked-element-main)
  (display "qi-picked-promise") (newline)
  (qi-picked-promise-main)
  (display "qi-array-by-a-function") (newline)
  (qi-array-by-a-function-main)
  (display "qi-array-by-a-function-list") (newline)
  (qi-array-by-a-function-list-main)
  (display "qi-mapped-table-table") (newline)
  (qi-mapped-table-table-main)
  (display "qi-table-into-a-row") (newline)
  (qi-table-into-a-row-main)
  (display "qi-put-by-a-function-top-level") (newline)
  (qi-put-by-a-function-top-level-main)
  (display "qi-put-the-first-time") (newline)
  (qi-put-the-first-time-main)
  (display "qi-put-the-first-time-argument") (newline)
  (qi-put-the-first-time-argument-main)
  (display "qi-put-in-a-round") (newline)
  (qi-put-in-a-round-main)
  (display "qi-put-in-a-round-element") (newline)
  (qi-put-in-a-round-element-main)
  (display "qi-row-filled") (newline)
  (qi-row-filled-main)
  (display "qi-row-filled-old-name") (newline)
  (qi-row-filled-old-name-main)
  (display "qi-row-given-to-a-name") (newline)
  (qi-row-given-to-a-name-main)
  (display "qi-every-place-picked") (newline)
  (qi-every-place-picked-main)
  (display "qi-every-place-picked-loop") (newline)
  (qi-every-place-picked-loop-main)
  (display "qi-every-place-loop") (newline)
  (qi-every-place-loop-main)
  (display "qi-every-place-loop-variable") (newline)
  (qi-every-place-loop-variable-main)
  (display "qi-every-place-of-a-row-mapped") (newline)
  (qi-every-place-of-a-row-mapped-main)
  (display "qi-every-place-of-a-row") (newline)
  (qi-every-place-of-a-row-main)
  (display "qi-row-to-a-value") (newline)
  (qi-row-to-a-value-main)
  (display "qi-row-to-a-value-and-read") (newline)
  (qi-row-to-a-value-and-read-main)
  (display "qi-row-named-to-a-value") (newline)
  (qi-row-named-to-a-value-main)
  (display "qi-row-to-one-of-two") (newline)
  (qi-row-to-one-of-two-main)
  (display "qi-rows-in-a-loop") (newline)
  (qi-rows-in-a-loop-main)
  (display "qi-rows-for-each") (newline)
  (qi-rows-for-each-main)
  (display "qi-rows-for-each-lambda") (newline)
  (qi-rows-for-each-lambda-main)
  (display "qi-row-filled-by-a-function") (newline)
  (qi-row-filled-by-a-function-main)
  (display "qi-row-filled-by-a-closure") (newline)
  (qi-row-filled-by-a-closure-main)
  (display "qi-array-and-its-row") (newline)
  (qi-array-and-its-row-main)
  (display "qi-array-and-its-row-list") (newline)
  (qi-array-and-its-row-list-main)
  (display "qi-array-and-its-row-written") (newline)
  (qi-array-and-its-row-written-main)
  (display "qi-array-and-its-row-plain") (newline)
  (qi-array-and-its-row-plain-main)
  (display "qi-array-and-its-row-twice") (newline)
  (qi-array-and-its-row-twice-main)
  (display "qi-array-and-its-last-row") (newline)
  (qi-array-and-its-last-row-main)
  (display "qi-list-and-its-element") (newline)
  (qi-list-and-its-element-main)
  (display "qi-list-and-its-element-array") (newline)
  (qi-list-and-its-element-array-main)
  (display "qi-array-and-its-row-array") (newline)
  (qi-array-and-its-row-array-main)
  (display "qi-every-place-filled") (newline)
  (qi-every-place-filled-main)
  (display "qi-every-place-filled-written-by") (newline)
  (qi-every-place-filled-written-by-main)
  (display "qi-every-place-filled-named") (newline)
  (qi-every-place-filled-named-main)
  (display "qi-every-place-filled-by") (newline)
  (qi-every-place-filled-by-main)
  (display "qi-every-place-in-a-table") (newline)
  (qi-every-place-in-a-table-main)
  (display "qi-every-place-by-a-function") (newline)
  (qi-every-place-by-a-function-main)
  (display "qi-every-place-filled-made") (newline)
  (qi-every-place-filled-made-main)
  (display "qi-every-place-filled-chosen") (newline)
  (qi-every-place-filled-chosen-main)
  (display "qi-every-place-a-table") (newline)
  (qi-every-place-a-table-main)
  (display "qi-every-place-an-array") (newline)
  (qi-every-place-an-array-main)
  0)
