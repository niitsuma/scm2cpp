;; What the ops for the products of the array algebra mean, for
;; binding-check.rkt: cblas-binding.scm, cublas-binding.scm, cuda-binding.scm
;; and loops-binding.scm declare them, and each includes this.  ta = 1 says
;; that a is stored k x m, so that op(a) = a^T, else m x k; tb = 1 says that b
;; is stored n x k, else k x n.
(model blas-gemm!
  (lambda (y a b alpha beta ta tb m n k)
    (do ((i 0 (+ i 1))) ((= i m))
      (do ((j 0 (+ j 1))) ((= j n))
        (vector-set! y (+ (* i n) j)
          (+ (* beta (vector-ref y (+ (* i n) j)))
             (* alpha
                (let loop ((l 0) (s 0.0))
                  (if (= l k) s
                      (loop (+ l 1)
                            (+ s (* (vector-ref a (if (= ta 1) (+ (* l m) i) (+ (* i k) l)))
                                    (vector-ref b (if (= tb 1) (+ (* j k) l) (+ (* l n) j)))))))))))))))
(model blas-gemm-weighted!
  (lambda (y a w b alpha beta ta tb m n k)
    (do ((i 0 (+ i 1))) ((= i m))
      (do ((j 0 (+ j 1))) ((= j n))
        (vector-set! y (+ (* i n) j)
          (+ (* beta (vector-ref y (+ (* i n) j)))
             (* alpha
                (let loop ((l 0) (s 0.0))
                  (if (= l k) s
                      (loop (+ l 1)
                            (+ s (* (* (vector-ref a (if (= ta 1) (+ (* l m) i) (+ (* i k) l))) (vector-ref w l))
                                    (vector-ref b (if (= tb 1) (+ (* j k) l) (+ (* l n) j)))))))))))))))
(model blas-gemm-batched!
  (lambda (y a b alpha beta ta tb m n k batch)
    (do ((l 0 (+ l 1))) ((= l batch))
      (do ((i 0 (+ i 1))) ((= i m))
        (do ((j 0 (+ j 1))) ((= j n))
          (vector-set! y (+ (* l (* m n)) (+ (* i n) j))
            (+ (* beta (vector-ref y (+ (* l (* m n)) (+ (* i n) j))))
               (* alpha
                  (let loop ((q 0) (s 0.0))
                    (if (= q k) s
                        (loop (+ q 1)
                              (+ s (* (vector-ref a (+ (* l (* m k)) (if (= ta 1) (+ (* q m) i) (+ (* i k) q))))
                                      (vector-ref b (+ (* l (* k n)) (if (= tb 1) (+ (* j k) q) (+ (* q n) j)))))))))))))))))
(model blas-gemv!
  (lambda (y a v alpha beta ta m k)
    (do ((i 0 (+ i 1))) ((= i m))
      (vector-set! y i
        (+ (* beta (vector-ref y i))
           (* alpha
              (let loop ((l 0) (s 0.0))
                (if (= l k) s
                    (loop (+ l 1)
                          (+ s (* (vector-ref a (if (= ta 1) (+ (* l m) i) (+ (* i k) l)))
                                  (vector-ref v l))))))))))))
(model blas-syrk!
  (lambda (y a alpha beta ta m k)
    (do ((i 0 (+ i 1))) ((= i m))
      (do ((j 0 (+ j 1))) ((= j m))
        (vector-set! y (+ (* i m) j)
          (+ (* beta (vector-ref y (+ (* i m) j)))
             (* alpha
                (let loop ((l 0) (s 0.0))
                  (if (= l k) s
                      (loop (+ l 1)
                            (+ s (* (vector-ref a (if (= ta 1) (+ (* l m) i) (+ (* i k) l)))
                                    (vector-ref a (if (= ta 1) (+ (* l m) j) (+ (* j k) l)))))))))))))))
