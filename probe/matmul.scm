;; The whole-array products of the array algebra, written by hand:
;; every shape (matmul ...) expands, and the matrix-expression forms
;; beside them.  Translated plainly, the products are loop nests; with
;; --blas or --cublas each becomes one call of the binding's op
;; (rewrite-blas.scm), and all three must print what Racket prints.
;; Dyadic data, so the summation orders agree to the last digit.
(define (products a b v g h c r s d t u e w n p q)
  (with-arrays ((a (p n)) (b (q n)) (v (n)) (g (p p)) (h (p q))
                (c (p)) (r (n)) (s (q n)) (d (p q)) (t (n n)) (u (q p))
                (e (q p n)) (w (q p p)))
    (array-set! g (matmul a (transpose a)))    ; gram
    (array-set! t (matmul (transpose a) a))    ; gram of the columns, a read as p rows of n
    (array-dec! c (matmul a v))                ; c -= a v
    (array-set! h (matmul a (transpose b)))    ; a b^T
    (array-set! c (matmul a v))                ; a v
    (array-set! r (matmul (transpose a) c))    ; a^T c  (= zero-fill, then rows)
    (array-dec! r (matmul (transpose a) (- c (scale 0.5 c))))
    (array-set! d (- (scale 0.25 h) h))        ; whole-matrix =
    (array-inc! d h)                           ; whole-matrix +=
    (array-set! s (matmul (transpose d) a))    ; d^T a, a matrix expression below
    (array-dec! s (matmul (transpose (scale 0.5 d)) a))
    (array-mul! d (matmul a (transpose b)))    ; whole-matrix *= a product
    (array-div! c (matmul a v))                ; whole-vector /= a product
    (array-inc! h (matmul g (scale 0.5 d)))    ; h += g d', d' a matrix expression (p x q)
    ;; the contraction form, numpy's einsum, of which matmul is the
    ;; two-index case: the summed label k on both operands, the free
    ;; labels in y's order; the first is a gemm with both operands
    ;; transposed (h read as k x i, g as j x k), which no matmul spells
    (array-set! u (contract (k) (i j) (h k i) (g j k)))     ; u = h^T g
    (array-inc! c (contract (k) (i) (a i k) (v k)))         ; c += a v
    (array-dec! t (contract (k) (i j) (a k i) (a k j)))     ; t -= a^T a
    ;; a label both operands and y carry in front is a batch: w[l] =
    ;; e[l] e[l]^T for each slab l, one strided batched gemm under --blas
    (array-set! w (contract (k) (l i j) (e l i k) (e l j k)))
    0))

;; a product into one of its operands: the operand is what it was before
(define (into-operands g h n p)
  (with-arrays ((g (n n)) (h (p n)))
    (array-set! g (matmul g (transpose g)))    ; g = g g'
    (array-inc! h (matmul h g))                ; h += h g
    (array-set! g (contract (k) (i j) (g k i) (g k j)))     ; g = g' g
    (array-dec! g (matmul (transpose h) h))    ; no operand is written: g -= h' h
    (array-mul! g (matmul g (- g (scale 0.5 g))))
    0))

;; a kernel that a macro of the program's own makes
(define-macro (define-product name . statement)
  `(define (,name y a b m n k) (with-arrays ((y (m n)) (a (m k)) (b (k n))) ,@statement 0)))
(define-product product (array-set! y (matmul a b)))
(define-product add-product (array-inc! y (matmul a b)))
;; a gram added to a matrix that is not symmetric: neither is what comes out
(define (onto-any g h p q)
  (with-arrays ((g (p p)) (h (p q)))
    (array-inc! g (matmul h (transpose h)))
    (array-dec! g (contract (k) (i j) (g i k) (g j k)))
    0))

;; products whose terms have weights: a vector, no element of which is negative
;; or some are, or what is made of vectors; a matrix with itself (the summed
;; label in front or at the back), onto what is symmetric and what is not, and with
;; another one.  Two vectors and a matrix are a matrix and one vector.
;;[ja] 項に重みの付いた積。重みはベクトル(負の要素がないもの、あるもの)やベクトルから作ったもの。
;;[ja] 同じ行列どうし(対称な行列に足す、対称でない行列に足す)と、別の行列との積。ベクトル 2 つと行列 1 つは、行列とベクトルの積になる。
(define (weighted a b v z g h c t n p q)
  (with-arrays ((a (p n)) (b (q n)) (v (n)) (z (n)) (g (p p)) (h (p q)) (c (p)) (t (n n)))
    (array-inc! g (contract (k) (i j) (a i k) (z k) (a j k)))
    (array-set! c (contract (k) (i) (z k) (a i k) (v k)))
    (array-dec! h (contract (k) (i j) (a i k) (b j k) ((/ 1.0 z) k)))
    (array-set! g (contract (k) (i j) (v k) (a i k) (a j k)))
    (array-dec! g (contract (k) (i j) (a i k) (a j k) (z k)))
    (array-set! t (contract (k) (i j) (a k i) (c k) (a k j)))
    (array-inc! t (contract (k) (i j) ((* c c) k) (a k i) (a k j)))
    0))

;; all again on arrays of N, P and Q that have values in them already: with no
;; terms to sum, or no elements to give, a product is what is left of its target
(define (fill! v len k)
  (do ((i 0 (+ i 1))) ((= i len)) (vector-set! v i (* 0.25 (- (remainder (* k (+ i 3)) 11) 5)))))
(define (digest v len)
  (let ((s 0.0))
    (do ((i 0 (+ i 1))) ((= i len)) (set! s (+ s (* (+ 1.0 (remainder i 5)) (vector-ref v i)))))
    (display s) (display " ")))
(define (of-size n p q)
  (let ((a (make-vector (* p n) 0.0)) (b (make-vector (* q n) 0.0)) (v (make-vector n 0.0)) (e (make-vector (* q (* p n)) 0.0))
        (g (make-vector (* p p) 0.0)) (h (make-vector (* p q) 0.0)) (c (make-vector p 0.0)) (r (make-vector n 0.0)) (s (make-vector (* q n) 0.0))
        (d (make-vector (* p q) 0.0)) (t (make-vector (* n n) 0.0)) (u (make-vector (* q p) 0.0)) (w (make-vector (* q (* p p)) 0.0))
        (z (make-vector n 1.0)))
    (fill! a (* p n) 2) (fill! b (* q n) 3) (fill! v n 4) (fill! e (* q (* p n)) 5)
    (fill! g (* p p) 6) (fill! h (* p q) 7) (fill! c p 8) (fill! r n 9) (fill! s (* q n) 1)
    (fill! d (* p q) 2) (fill! t (* n n) 3) (fill! u (* q p) 4) (fill! w (* q (* p p)) 5)
    (products a b v g h c r s d t u e w n p q)
    (digest g (* p p)) (digest h (* p q)) (digest c p) (digest r n) (digest s (* q n))
    (digest d (* p q)) (digest t (* n n)) (digest u (* q p)) (digest w (* q (* p p)))
    (into-operands t a n p)
    (digest t (* n n)) (digest a (* p n))
    (product a h s p n q)
    (digest a (* p n))
    (add-product a h s p n q)
    (digest a (* p n))
    (fill! g (* p p) 7)
    (onto-any g h p q)
    (digest g (* p p))
    (fill! a (* p n) 3) (fill! g (* p p) 7)
    (do ((i 0 (+ i 3))) ((>= i n)) (vector-set! z i 0.25))
    (do ((i 1 (+ i 3))) ((>= i n)) (vector-set! z i 4.0))
    (weighted a b v z g h c t n p q)
    (digest g (* p p)) (digest h (* p q)) (digest c p) (digest t (* n n))
    (newline)))

(define (main)
  (let ((n 4) (p 3) (q 2)
        (a (vector 1.0 2.0 0.0 -1.0
                   0.5 -0.5 1.0 0.25
                   0.0 1.0 -2.0 0.5))
        (b (vector 2.0 0.0 -1.0 1.0
                   0.5 1.0 0.5 -2.0))
        (v (vector 1.0 -1.0 2.0 0.5))
        (g (make-vector 9 0.0))
        (h (make-vector 6 0.0))
        (c (make-vector 3 0.0))
        (r (make-vector 4 0.0))
        (s (make-vector 8 0.0))
        (d (make-vector 6 0.0))
        (t (make-vector 16 0.0))
        (u (make-vector 6 0.0))
        ;; two slabs of 3 x 4: a, and a with its middle row negated
        (e (vector 1.0 2.0 0.0 -1.0  0.5 -0.5 1.0 0.25  0.0 1.0 -2.0 0.5
                   1.0 2.0 0.0 -1.0  -0.5 0.5 -1.0 -0.25  0.0 1.0 -2.0 0.5))
        (w (make-vector 18 0.0)))
    (products a b v g h c r s d t u e w n p q)
    (do ((i 0 (+ i 1))) ((= i 9)) (display (vector-ref g i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 6)) (display (vector-ref h i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 3)) (display (vector-ref c i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 4)) (display (vector-ref r i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 8)) (display (vector-ref s i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 6)) (display (vector-ref d i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 16)) (display (vector-ref t i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 6)) (display (vector-ref u i)) (display " "))
    (newline)
    (do ((i 0 (+ i 1))) ((= i 18)) (display (vector-ref w i)) (display " "))
    (newline)
    (let ((g (vector 0.5 1.0 0.25 -0.5)) (h (vector 1.0 0.0 0.5 0.5 -1.0 0.0)))
      (into-operands g h 2 3)
      (do ((i 0 (+ i 1))) ((= i 4)) (display (vector-ref g i)) (display " "))
      (newline)
      (do ((i 0 (+ i 1))) ((= i 6)) (display (vector-ref h i)) (display " "))
      (newline))
    (of-size 0 3 2) (of-size 4 0 2) (of-size 4 3 0) (of-size 0 0 0)
    (of-size 1 3 2) (of-size 4 1 2) (of-size 4 3 1) (of-size 1 1 1) (of-size 5 3 2)
    0))
