;; The binding --cuda loads: the ops of bindings/cblas-binding.scm, the
;; same signatures and models, on device-resident arrays
;; (scm2cpp-cuda.hpp's scm2cpp::cu::blas_*, every operand through
;; cu::dev and the result marked as the device's).  Every array is
;; flat and row-major; a contraction whose summed axes sit at the
;; front or the back of each operand is one call over the matrices
;; the other axes flatten to.
;;
;;   (blas-gemm! y a b al be ta tb m n k)   y (m x n) = al op(a) op(b) + be y
;;   (blas-gemv! y a v al be ta m k)        y (m) = al op(a) v + be y
;;   (blas-syrk! y a al be ta m k)          y (m x m) = al op(a) op(a)^T + be y  (dsyrk + mirror;
;;                                            dgemm where be is not 0)
;;   (blas-gemm-weighted! y a w b al be ta tb m n k)
;;                                          y (m x n) = al op(a) diag(w) op(b) + be y, the sum over
;;                                          the k terms with the weights w; half the work where b is a
;;   (blas-gemm-batched! y a b al be ta tb m n k batch)
;;                                          the gemm over batch contiguous slabs
;;                                          (a contraction with leading labels
;;                                          shared by both operands and y)
;;
;; ta = 1 says a is stored k x m (so op(a) = a^T), else m x k; tb = 1
;; says b is stored n x k, else k x n.
(defop blas-gemm!
  (sig ((vector double) (vector double) (vector double) double double int int int int int) void)
  (cpp "scm2cpp::cu::blas_gemm(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-cuda.hpp\""))
(defop blas-gemv!
  (sig ((vector double) (vector double) (vector double) double double int int int) void)
  (cpp "scm2cpp::cu::blas_gemv(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-cuda.hpp\""))
(defop blas-syrk!
  (sig ((vector double) (vector double) double double int int int) void)
  (cpp "scm2cpp::cu::blas_syrk(~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-cuda.hpp\""))
(defop blas-gemm-weighted!
  (sig ((vector double) (vector double) (vector double) (vector double) double double int int int int int) void)
  (cpp "scm2cpp::cu::blas_gemm_weighted(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-cuda.hpp\""))
(defop blas-gemm-batched!
  (sig ((vector double) (vector double) (vector double) double double int int int int int int) void)
  (cpp "scm2cpp::cu::blas_gemm_batched(~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a, ~a)")
  (mutates 0)
  (header "\"scm2cpp-cuda.hpp\""))

(include "product-models.scm")
(include "product-tests.scm")
