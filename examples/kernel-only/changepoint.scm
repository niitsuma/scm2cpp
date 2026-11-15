;; Change points of a signal under the least-squares cost, written with
;; the cost as it is defined.
;;
;; The signal is n rows of d values, x[k n + i] the k-th value of row i
;; (one column after another).  A segment [s, t) costs the squared
;; distance of its rows from their mean,
;;
;;   C(s, t) = sum_i r[i] - sum_k (sum_i y[k n + i])^2 / (t - s),
;;
;; i over [s, t), with y the signal and r[i] the squared length of row
;; i (cp-load).  cp-pelt finds the segmentation of least total cost
;; plus PEN a segment, exactly; cp-binseg cuts where the cost falls
;; most, one cut after another.
;;
;; Every sum here is cp-sum over a range of y or r, which the searches
;; never write.  Named to the translator (-I y,r), each becomes the
;; difference of two entries of a table of running sums formed once
;; before the search (rewrite-rangefold.scm), so a cost is d + 1
;; subtractions whatever the length of the segment; without the names
;; the sums are the loops below.  The searches' loops do not count
;; their trips, so the rewrite is not taken unasked.
;;
;; y and r are the searches' own arrays, x copied into the first: a
;; table is as long as its array, and an array handed in through the C
;; interface (-M) arrives as a pointer that does not say how long it
;; is -- the table would be empty and every sum fall back to its loop.
;;[ja] 最小二乗コストの変化点検出を、コストの定義どおりに書いたもの。
;;[ja] 区間の和はどれも cp-sum で、-I y,r を付けて翻訳すると探索の前に
;;[ja] 1 回作る累積和の表の差になる(コスト 1 つが区間長によらず d + 1 回の引き算)。
;;[ja] y と r は探索が自分で持つ配列で、x は y に写す。表の長さは配列の長さで、
;;[ja] C インタフェース(-M)越しの配列は長さを持たないポインタだからである。

;; The sum of v over [lo, hi).
;;[ja] v の [lo, hi) の和。
(define (cp-sum v lo hi)
  (let ((s 0.0))
    (do ((k lo (+ k 1))) ((>= k hi))
      (set! s (+ s (vector-ref v k))))
    s))

;; y = x, and r[i] = the squared length of row i.
;;[ja] y = x、r[i] = 行 i の二乗和。
(define (cp-load x y r n d)
  (do ((i 0 (+ i 1))) ((= i n))
    (let ((s 0.0))
      (do ((k 0 (+ k 1))) ((= k d))
        (let ((v (vector-ref x (+ (* k n) i))))
          (vector-set! y (+ (* k n) i) v)
          (set! s (+ s (* v v)))))
      (vector-set! r i s)))
  0)

;; The cost of all the rows as one segment: taken once, so by its loops.
;;[ja] 全行を 1 区間としたコスト。1 回しか要らないので、和はループのまま。
(define (cp-whole y r n d)
  (let ((p 0.0) (q 0.0))
    (do ((j 0 (+ j 1))) ((= j d))
      (let ((s 0.0))
        (do ((i 0 (+ i 1))) ((= i n))
          (set! s (+ s (vector-ref y (+ (* j n) i)))))
        (set! p (+ p (* s s)))))
    (do ((i 0 (+ i 1))) ((= i n))
      (set! q (+ q (vector-ref r i))))
    (- q (/ p n))))

;; The segmentation of least cost plus PEN a segment (PELT: Killick,
;; Fearnhead and Eckley 2012).  A segment ends at a multiple of JUMP or
;; at n and has at least MINSIZE rows.  f[t] is the least cost of the
;; rows before t, prev[t] where the last segment of that optimum starts.
;; A start s whose f[s] + C(s, t) is above f[t] cannot begin the last
;; segment of an optimum that ends at t + MINSIZE or later (a cut at t
;; would do better), and is left out from there on: kill[k] is the end
;; from which the k-th start in cand is out, val[k] its f[s] + C(s, t).
;; out receives the ends of the segments, the last (n) first; the value
;; is their number.  f, prev, cand, kill and val have n + 1 entries.
;;[ja] コスト + 区間ごとの罰金 PEN が最小の分割(PELT)。区間の終わりは JUMP の
;;[ja] 倍数か n、長さは MINSIZE 以上。f[s] + C(s, t) が f[t] を超えた始点 s は、
;;[ja] t + MINSIZE 以降の終点では最適になりえないので候補から外す(厳密)。
;;[ja] out に区間の終わりを後ろから入れ、その個数を返す。
(define (cp-pelt x f prev cand kill val out n d pen minsize jump)
  (let ((y (make-vector (* n d) 0.0)) (r (make-vector n 0.0))
        (nc 0) (nxt 0) (e0 (* jump (quotient (+ minsize (- jump 1)) jump)))
        (t 0) (done 0) (c 0))
    (cp-load x y r n d)
    (vector-set! f 0 0.0)
    (set! t (if (< e0 n) e0 n))
    (do ((z 0 0)) ((= done 1))
      ;; the starts that have become long enough for this end
      (do ((z2 0 0)) ((> nxt (- t minsize)))
        (vector-set! cand nc nxt)
        (vector-set! kill nc (+ n 1))
        (set! nc (+ nc 1))
        (set! nxt (if (= nxt 0) e0 (+ nxt jump))))
      ;; drop the starts that are out by now
      (let ((m 0))
        (do ((k 0 (+ k 1))) ((= k nc))
          (if (> (vector-ref kill k) t)
              (begin (vector-set! cand m (vector-ref cand k))
                     (vector-set! kill m (vector-ref kill k))
                     (set! m (+ m 1)))
              0))
        (set! nc m))
      (let ((best 1e300) (arg 0))
        (do ((k 0 (+ k 1))) ((= k nc))
          (let ((s (vector-ref cand k)) (p 0.0))
            (do ((j 0 (+ j 1))) ((= j d))
              (let ((sm (cp-sum y (+ (* j n) s) (+ (* j n) t))))
                (set! p (+ p (* sm sm)))))
            (let ((v (+ (vector-ref f s) (- (cp-sum r s t) (/ p (- t s))))))
              (vector-set! val k v)
              (if (< (+ v pen) best)
                  (begin (set! best (+ v pen)) (set! arg s))
                  0))))
        (vector-set! f t best)
        (vector-set! prev t arg)
        (do ((k 0 (+ k 1))) ((= k nc))
          (if (and (> (vector-ref val k) best)
                   (< (+ t minsize) (vector-ref kill k)))
              (vector-set! kill k (+ t minsize))
              0)))
      (if (= t n)
          (set! done 1)
          (set! t (if (< (+ t jump) n) (+ t jump) n))))
    (do ((u n (vector-ref prev u))) ((= u 0))
      (vector-set! out c u)
      (set! c (+ c 1)))
    c))

;; Binary segmentation.  The rows start as one segment; each round cuts
;; the segment whose best cut lowers the cost most (the lower segment
;; when two tie) at that cut.  A cut of [a, b) is at a plus a multiple
;; of JUMP with MINSIZE rows on either side, the last such when several
;; lower the cost alike; it lowers the cost by
;;
;;   |S(a, m)|^2 / (m - a) + |S(m, b)|^2 / (b - m) - |S(a, b)|^2 / (b - a)
;;
;; with S the sums of the columns, so r is needed only for the cost of
;; the rows as one segment.  The rounds stop after NBKPS cuts, when no
;; segment can be cut, when the best cut lowers the cost by PEN or
;; less, or when the cost that is left is EPS or less.  out
;; receives the cuts and gain what each lowered, in the order made; the
;; value is their number.  sa, sb, sm, sg hold the segments (start, end,
;; best cut or -1, what it lowers; -2 for a cut not looked for yet) and
;; need NBKPS + 1 entries, at most n.
;;[ja] 二分割法。毎回、最良の切れ目でコストが最も下がる区間をその切れ目で切る。
;;[ja] 切れ目は a + JUMP の倍数で両側 MINSIZE 行以上。NBKPS 回切るか、切れる区間が
;;[ja] 無くなるか、下がり幅が PEN 以下か、残りコストが EPS 以下で止まる。
;;[ja] out に切れ目、gain に下がり幅を切った順に入れ、回数を返す。
(define (cp-binseg x sa sb sm sg out gain n d nbkps pen eps minsize jump)
  (let ((y (make-vector (* n d) 0.0)) (r (make-vector n 0.0))
        (ns 1) (nb 0) (done 0) (res 0.0)
        (e0 (* jump (quotient (+ minsize (- jump 1)) jump))))
    (cp-load x y r n d)
    (set! res (cp-whole y r n d))
    (vector-set! sa 0 0)
    (vector-set! sb 0 n)
    (vector-set! sm 0 -2)
    (vector-set! sg 0 0.0)
    (do ((z 0 0)) ((= done 1))
      ;; the best cut of each segment that has none yet
      (do ((q 0 (+ q 1))) ((= q ns))
        (if (= (vector-ref sm q) -2)
            (let ((a (vector-ref sa q)) (b (vector-ref sb q))
                  (bm -1) (bg 0.0) (whole 0.0))
              (do ((j 0 (+ j 1))) ((= j d))
                (let ((s (cp-sum y (+ (* j n) a) (+ (* j n) b))))
                  (set! whole (+ whole (* s s)))))
              (set! whole (/ whole (- b a)))
              (do ((m (+ a e0) (+ m jump))) ((> (+ m minsize) b))
                (let ((pl 0.0) (pr 0.0))
                  (do ((j 0 (+ j 1))) ((= j d))
                    (let ((sl (cp-sum y (+ (* j n) a) (+ (* j n) m)))
                          (sr (cp-sum y (+ (* j n) m) (+ (* j n) b))))
                      (set! pl (+ pl (* sl sl)))
                      (set! pr (+ pr (* sr sr)))))
                  (let ((g (- (+ (/ pl (- m a)) (/ pr (- b m))) whole)))
                    (if (or (= bm -1) (>= g bg))
                        (begin (set! bg g) (set! bm m))
                        0))))
              (vector-set! sm q bm)
              (vector-set! sg q bg))
            0))
      ;; the segment to cut
      (let ((bq 0) (bg (vector-ref sg 0)))
        (do ((q 1 (+ q 1))) ((= q ns))
          (if (or (> (vector-ref sg q) bg)
                  (and (= (vector-ref sg q) bg)
                       (< (vector-ref sa q) (vector-ref sa bq))))
              (begin (set! bq q) (set! bg (vector-ref sg q)))
              0))
        (if (and (>= (vector-ref sm bq) 0) (< nb nbkps) (> bg pen) (> res eps))
            (let ((m (vector-ref sm bq)) (b (vector-ref sb bq)))
              (vector-set! out nb m)
              (vector-set! gain nb bg)
              (set! nb (+ nb 1))
              (set! res (- res bg))
              (vector-set! sb bq m)
              (vector-set! sm bq -2)
              (vector-set! sa ns m)
              (vector-set! sb ns b)
              (vector-set! sm ns -2)
              (vector-set! sg ns 0.0)
              (set! ns (+ ns 1)))
            (set! done 1))))
    nb))
