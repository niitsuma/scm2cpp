;; The binding that --derive loads where no library is named: the products of
;; the array algebra (rewrite-blas.scm) as calls of scm2cpp-loops.hpp, which
;; adds an element up in the order of the nest that array-macros.scm writes for
;; the same product.  So a program prints the same digits with these ops as with
;; the nest, and its types are the same: what is written is an array of doubles,
;; what is read has elements of any type (number), and the sizes are what the
;; ends of the loops would be (size).
;;
;;   (blas-gemm! y a b al be ta tb m n k)   y (m x n) = al op(a) op(b) + be y
;;   (blas-gemv! y a v al be ta m k)        y (m) = al op(a) v + be y
;;   (blas-syrk! y a al be ta m k)          y (m x m) = al op(a) op(a)^T + be y
;;   (blas-gemm-weighted! y a w b al be ta tb m n k)
;;                                          y (m x n) = al op(a) diag(w) op(b) + be y
;;   (blas-syrk-weighted! y a w al be ta m k)
;;                                          y (m x m) = al op(a) diag(w) op(a)^T + be y: one half, and its mirror
;;   (blas-gemm-batched! y a b al be ta tb m n k batch)
;;                                          the first for batch matrices that follow each other
;;
;; ta = 1 says a is stored k x m (so op(a) = a^T), else m x k; tb = 1
;; says b is stored n x k, else k x n.
(defop blas-gemm!
  (sig ((vector double) (vector number) (vector number) double double int int size size size) void)
  (cpp "scm2cpp::loops::gemm(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))
(defop blas-gemv!
  (sig ((vector double) (vector number) (vector number) double double int size size) void)
  (cpp "scm2cpp::loops::gemv(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))
(defop blas-syrk!
  (sig ((vector double) (vector number) double double int size size) void)
  (cpp "scm2cpp::loops::syrk(~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))
(defop blas-gemm-weighted!
  (sig ((vector double) (vector number) (vector number) (vector number) double double int int size size size) void)
  (cpp "scm2cpp::loops::gemm_weighted(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))
(defop blas-syrk-weighted!
  (sig ((vector double) (vector number) (vector number) double double int size size) void)
  (cpp "scm2cpp::loops::syrk_weighted(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))
(defop blas-gemm-batched!
  (sig ((vector double) (vector number) (vector number) double double int int size size size size) void)
  (cpp "scm2cpp::loops::gemm_batched(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-loops.hpp\""))

(include "product-models.scm")
(model blas-syrk-weighted!
  (lambda (y a w alpha beta ta m k) (blas-gemm-weighted! y a w a alpha beta ta (- 1 ta) m m k)))
(include "product-tests.scm")

;; arrays of integers, which one is an index all the same
(binding-test
  (define (main)
    (let ((x (vector 1 2 0 2 1 1))	; 2 x 3
          (w (vector 2 0 1))
          (y (make-vector 4 0.125))
          (v (make-vector 2 0.5)))
      (blas-gemm-weighted! y x w x 1.0 1.0 0 1 2 2 3)
      (blas-syrk-weighted! y x w -1.0 0.5 0 2 3)
      (blas-gemv! v x w -1.0 1.0 0 2 3)
      (do ((i 0 (+ i 1))) ((= i 3)) (display (vector-ref y (vector-ref x i))) (newline))
      (do ((i 0 (+ i 1))) ((= i 2)) (display (vector-ref v i)) (newline))
      0))
  (main))
