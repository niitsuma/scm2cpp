;; The products on vectors of the host, for binding-check.rkt: included by
;; cblas-binding.scm, cuda-binding.scm and loops-binding.scm.
(binding-test
  (define (main)
    (let ((x (vector 0.5 2.0 3.0 4.0 5.0 6.25))   ; 2 x 3
          (m (vector 1.0 0.5 -1.0 2.0 0.25 -0.5))   ; 3 x 2
          (g (make-vector 4 0.0))
          (gt (make-vector 9 0.0))
          (f (vector 1.0 2.0 3.0 4.0))
          (c (make-vector 2 0.0))
          (r (vector 1.0 1.0 1.0))
          (r2 (vector 1.0 1.0 1.0))
          (d (vector 1.0 -1.0))
          (s (make-vector 4 0.0))
          (st (make-vector 9 0.0))
          (sf (vector 1.0 2.0 3.0 4.0))
          (yb (make-vector 2 0.0)))
      (blas-gemm! g x x 1.0 0.0 0 1 2 2 3)      ; g = x x^T
      (blas-gemm! gt x x 1.0 0.0 1 0 3 3 2)     ; gt = x^T x (x read as 2 rows of 3: ta)
      (blas-gemm! f x m 0.5 1.0 0 0 2 2 3)      ; f += 0.5 x m
      (blas-gemv! c x r 1.0 0.0 0 2 3)          ; c = x r
      (blas-gemv! r2 x d -1.0 1.0 1 3 2)        ; r2 -= x^T d
      (blas-syrk! s x 1.0 0.0 0 2 3)            ; s = x x^T
      (blas-syrk! st x 1.0 0.0 1 3 2)           ; st = x^T x
      (blas-syrk! s x 1.0 0.5 0 2 3)            ; s = x x^T + 0.5 s
      (blas-syrk! sf x 0.5 1.0 0 2 3)           ; sf += 0.5 x x^T, sf not symmetric
      (blas-gemm-batched! yb x m 1.0 0.0 0 0 1 1 3 2)   ; two 1x3 . 3x1 slabs
      (display (vector-ref g 0)) (newline)      ; x x^T: 13.25
      (display (vector-ref g 3)) (newline)      ; 80.0625
      (display (vector-ref gt 0)) (newline)     ; x^T x: 16.25
      (display (vector-ref gt 8)) (newline)     ; 48.0625
      (display (vector-ref f 0)) (newline)      ; f += 0.5 x m: 0.625
      (display (vector-ref f 3)) (newline)      ; 8.4375
      (display (vector-ref c 0)) (newline)      ; x r: 5.5
      (display (vector-ref c 1)) (newline)      ; 15.25
      (display (vector-ref r2 0)) (newline)     ; r2 -= x^T d: 4.5
      (display (vector-ref r2 2)) (newline)     ; 4.25
      (display (vector-ref s 1)) (newline)      ; syrk x x^T, and half of that again: 46.125
      (display (vector-ref st 5)) (newline)     ; syrk x^T x: 37.25
      (display (vector-ref sf 1)) (newline)     ; 2 + 0.5 30.75: 17.375
      (display (vector-ref sf 2)) (newline)     ; 3 + 0.5 30.75: 18.375
      (display (vector-ref yb 0)) (newline)     ; batched: -1.5
      (display (vector-ref yb 1)) (newline)     ; 6.125
      0))
  (main))

;; the products with weights: of one matrix with itself, as a symmetric one where no weight is negative, and of two
(binding-test
  (define (show v n)
    (do ((i 0 (+ i 1))) ((= i n)) (display (+ 0.03125 (vector-ref v i))) (newline)))
  (define (main)
    (let ((x (vector 0.5 1.0 1.5 1.0 0.5 -0.5))     ; 2 x 3
          (m (vector 1.0 0.5 -1.0 2.0 0.25 -0.5))   ; 3 x 2
          (z (vector 1.0 -0.5 2.0 0.5 1.0 1.5))     ; 2 x 3
          (w (vector 0.25 4.0 1.0))
          (w2 (vector 0.25 -4.0))
          (g (make-vector 4 0.0))
          (gt (make-vector 9 0.0))
          (f (vector 1.0 2.0 3.0 4.0))
          (h (make-vector 4 0.0))
          (s (vector 1.0 2.0 2.0 1.0))
          (sf (vector 1.0 2.0 3.0 4.0)))
      (begin
        (blas-gemm-weighted! g x w x 1.0 0.0 0 1 2 2 3)     ; x diag(w) x^T
        (blas-gemm-weighted! gt x w2 x 1.0 0.0 1 0 3 3 2)   ; x^T diag(w2) x
        (blas-gemm-weighted! f x w m 0.5 1.0 0 0 2 2 3)     ; f += 0.5 x diag(w) m
        (blas-gemm-weighted! h x w z 1.0 0.0 0 1 2 2 3)     ; x diag(w) z^T
        (blas-gemm-weighted! s x w x -1.0 1.0 0 1 2 2 3)    ; s -= x diag(w) x^T
        (blas-gemm-weighted! sf x w x 1.0 0.5 0 1 2 2 3))    ; 0.5 sf + x diag(w) x^T, sf not symmetric
      (show g 4) (show gt 9) (show f 4) (show h 4) (show s 4) (show sf 4)
      0))
  (main))
