;; The moments of two lagged designs, written as they are defined.
;;
;; Row i of the first design is the wj values of the series a from
;; a[i] on, row i of the second the wk values of b from b[i] on, n rows
;; each (a has n + wj - 1 values, b has n + wk - 1).  Their product and
;; their column sums,
;;
;;   g[j][k] = sum_i a[j+i] b[k+i],  sa[j] = sum_i a[j+i],
;;   sb[k] = sum_i b[k+i]            (i over the n rows),
;;
;; are everything a least-squares fit on lagged values needs: with
;; b = a and wk = wj + h, the first wj columns of g are X'X and the
;; other h are X'Y for the h values after each window, so a ridge
;; regression that forecasts h steps from wj lags is one solve of size
;; wj -- and neither design is ever formed.
;;
;; As written this is n wj wk multiply-adds.  --derive reads the
;; column sums off prefix sums of a and b (prefix) and the products off
;; one prefix row per lag k - j, wj + wk - 1 of them, each entry of g
;; a difference of two of its entries (lower): (wj + wk) n in all.
;; The result runs under the two cost polynomials (cost-guard), so a
;; call too small to gain takes the loops as written.
;;[ja] ラグ行列 2 つの積率を定義どおりに書いたもの。--derive が列和を累積和の差に、
;;[ja] 積和をラグごとの累積和 1 行(全部で wj + wk - 1 行)の差に直す。
(define (lag-gram a b g sa sb n wj wk)
  (with-arrays ((a ((- (+ n wj) 1))) (b ((- (+ n wk) 1)))
                (g (wj wk)) (sa (wj)) (sb (wk)))
    (range-for (j wj)
      (array-set! sa j (array-sum (slice a j (+ j n)))))
    (range-for (k wk)
      (array-set! sb k (array-sum (slice b k (+ k n)))))
    (range-for (j wj)
      (range-for (k wk)
        (array-set! g j k (array-sum (* (slice a j (+ j n))
                                        (slice b k (+ k n)))))))
    0))
