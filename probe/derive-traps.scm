;; What a derivation has to respect.  --derive keeps values -- X X' before the
;; sweeps, a table before a loop -- and leaves writes out -- the scratch, an array
;; that is read a row at a time.  Each kernel here has something in it that forbids
;; that, or bounds it: an array that is touched by another name, a loop over a part
;; of its axis, a window of no length.  They stay as they are written, in whole or in
;; part; what is named after the thing that is made of it is derived: plain, products,
;; averages, norms, half, lags.  Every kernel is called with extents of 0, too, where
;; no loop has a round.
;;[ja] 導出が守らなければならないこと。--derive は値を取っておき(掃引の前の X X'、ループの前の表)、書き込みを省く
;;[ja] (作業配列、1 行ずつ読まれる配列)。ここのカーネルにはどれも、それを禁じるもの、または範囲を限るものが 1 つある
;;[ja] (別の名前で書かれる配列、軸の一部だけのループ、長さ 0 の窓など)。全体または一部が、書かれたままの形で残る。
;;[ja] 作られるものの名前が付いたもの (plain, products, averages, norms, half, lags) は導出される。長さ 0 の配列でも呼ぶ。

;; X, Z and U are P rows of N, Y is a series of L, TOT is what the kernel gives.
;; The parts of a kernel, each of which may be missing:
;;   (with (V E) ..)          other names, or arrays of its own
;;   (shapes (V (N ..)) ..)   the shapes of these
;;   (first S ..)
;;   (sweeps ROWS S ..)       coordinate descents over ROWS of the rows of X, the
;;                            residual kept in R; S .. after each
;;   (then S ..)
;;   (outside S ..)           after the with-arrays
(define-macro (define-kernel name . parts)
  (let ((part (lambda (key) (let ((p (assq key parts))) (if p (cdr p) '())))))
    `(define (,name x z u r b c d g w y n p q m h l)
       (let ((tot 0.0))
         (let ,(part 'with)
           (with-arrays ((x (p n)) (z (p n)) (u (p n)) (r (n)) (b (p)) (c (p)) (d (p)) (g (p p)) (w (n)) (y (l)) ,@(part 'shapes))
             ,@(part 'first)
             ,@(if (null? (part 'sweeps))
                   '()
                   `((range-for (t 2)
                       (begin
                         (range-for (j ,(car (part 'sweeps)))
                           (let ((rho (array-sum (* (row x j) r))) (old (vector-ref b j)))
                             (let ((new (+ old (* 0.0078125 rho))))
                               (vector-set! b j new)
                               (array-dec! r (scale (- new old) (row x j))))))
                         ,@(cdr (part 'sweeps))))))
             ,@(part 'then))
           ,@(part 'outside))
         tot))))

(define (first v l) (if (> l 0) (vector-ref v 0) 0.0))
(define (touch! v l) (if (> l 0) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) 0))

(define-kernel plain (sweeps p))
(define-kernel products
  (sweeps p)
  (then (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row x j) (row z k))))))))

;; ---- touched by another name, in a closure, in a function that is called ----
(define-kernel x-by-name (with (v x)) (sweeps p (touch! v (* n p))))
(define-kernel x-in-closure (with (f (lambda () (touch! x (* n p))))) (sweeps p (f)))
(define-kernel r-by-name (with (v r)) (sweeps p (set! tot (+ tot (first v n)))))
(define-kernel r-in-closure (with (f (lambda () (first r n)))) (sweeps p (set! tot (+ tot (f)))))
;; read by nobody but a closure of the caller's
(define-kernel r-of-caller (sweeps p))
(define (r-after x z u r b c d g w y n p q m h l)
  (let ((v (make-vector n 1.0)))
    (let ((f (lambda () (first v n))))
      (begin (r-of-caller x z u v b c d g w y n p q m h l) (f)))))
(define top (vector 1.0))
(define (touch-top!) (vector-set! top 0 (+ 1.0 (vector-ref top 0))))
(define-kernel top-in-call
  (then (range-for (t n)
          (begin
            (range-for (j p) (vector-set! c j (+ (vector-ref c j) (* (array-sum (row x j)) (/ 1.0 (vector-ref top 0))))))
            (touch-top!)))))

;; ---- a part of an axis ----
(define-kernel some-directions (sweeps q))
(define-kernel some-of-r (first (range-for (i q) (vector-set! r i (* (vector-ref r i) 2.0)))) (sweeps p))
(define-kernel some-columns
  (first (range-for (j p) (range-for (i q) (vector-set! x (+ (* j n) i) (- (vector-ref x (+ (* j n) i)) (vector-ref w i))))))
  (sweeps p))
(define-kernel triangle
  (sweeps p)
  (then (range-for (j p) (range-for (k (+ j 1)) (array-set! g j k (array-sum (* (row x j) (row x k))))))))

;; ---- a product into one of its operands ----
(define-kernel in-place
  (sweeps p)
  (then (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row g j) (col g k))))))))

;; ---- U is read a row after another, but not made so ----
(define-macro (define-rows name fill . in-round)
  `(define-kernel ,name
     (first ,fill (range-for (k p) (begin (vector-set! c k (array-sum (row u k))) ,@in-round)))
     (sweeps p)))
(define-rows some-of-rows (range-for (j p) (range-for (i q) (array-set! u j i (* 2.0 (array-ref x j i))))))
(define-rows some-rows
  (range-for (j p) (if (> (vector-ref d j) 0.0) (range-for (i n) (array-set! u j i (* 2.0 (array-ref x j i)))) 0)))
(define-rows onto-rows (range-for (j p) (range-for (k p) (range-for (i n) (array-set! u j i (+ (array-ref u j i) (* (array-ref x k i) 1.0)))))))
(define-rows rows-and-lines
  (range-for (j p) (begin (range-for (i n) (array-set! u j i (array-ref x j i))) (display j) (display " made ")))
  (display k) (display " read "))

;; ---- a number that is there before the loop ----
(define-kernel factor-first
  (sweeps p)
  (then (let ((acc 0.0) (f (begin (touch! w n) 3.0)))
          (range-for (i n) (set! acc (+ acc (vector-ref w i))))
          (set! tot (+ (* 100.0 acc) f)))))
(define-kernel one-name-twice
  (sweeps p)
  (then (range-for (k p) (let ((v (vector-ref d k))) (vector-set! c k (for/sum ((k (in-range 0 p))) (* v (vector-ref b k))))))))

;; ---- an array that is not what a loop made it ----
(define-macro (define-averages name extent . between)
  `(define-kernel ,name
     (first
      (range-for (v p)
        (range-for (i ,extent)
          (array-set! u v i (/ (for/sum ((e (in-range (+ v 1)))) (vector-ref y (- (+ p i) e))) (* 1.0 (+ v 1))))))
      ,@between
      (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (row u j) (row u k)))))))))
(define-averages averages n)
(define-averages averages-touched n (touch! u (* n p)))
(define-averages some-averages q)
;; the products of all pairs of rows, then the norms, which are their diagonal
(define-macro (define-norms name between . outside)
  `(define (,name x z u r b c d g w y n p q m h l)
     (let ((tot 0.0) (gg (make-vector (* p p) 0.0)) (nn (make-vector p 0.0)))
       (with-arrays ((x (p n)) (c (p)) (gg (p p)) (nn (p)))
         (range-for (j p) (range-for (k p) (array-set! gg j k (array-sum (* (row x j) (row x k))))))
         ,@between
         (range-for (j p) (vector-set! nn j (array-sum (* (row x j) (row x j)))))
         (range-for (j p) (vector-set! c j (+ (vector-ref nn j) (vector-ref gg (* j p))))))
       ,@outside
       tot)))
(define-norms norms ())
(define-norms norms-of-others ((touch! x (* n p))))
(define-norms norms-of-old-products ((range-for (j p) (array-set! gg j j 0.0))))
(define-norms norms-outside () (set! tot (first nn p)))
;; The norms are the caller's here, so they stay, and are taken from the diagonal if the products are there by then, of the
;; same rows.  The rows go by numbers from a table.  PRODUCTS and NORMS in STMTS stand for the loops that make them.
(define (backwards p) (let ((v (make-vector p 0))) (do ((i 0 (+ i 1))) ((= i p)) (vector-set! v i (- p (+ i 1)))) v))
(define-macro (define-given-norms name . stmts)
  (let* ((row (lambda (i) `(row x (vector-ref a ,i))))
         (loops `((products (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* ,(row 'j) ,(row 'k)))))))
                  (norms (range-for (j p) (vector-set! c j (array-sum (* ,(row 'j) ,(row 'j)))))))))
    (let ((stmts (let put ((s stmts)) (cond ((assq s loops) => cadr) ((pair? s) (map put s)) (else s)))))
      `(define-kernel ,name
         (with (a (backwards p)) (rounds (make-vector 1 h)))
         (shapes (a (p)) (rounds (1)))
         (then (vector-set! rounds 0 (if (> h 0) (- h 1) 0)) ,@stmts)))))
(define-given-norms given-norms products norms)
(define-given-norms given-norms-first norms products)
(define-given-norms given-norms-of-others products (touch! x (* n p)) norms)
(define-given-norms given-norms-maybe (range-for (t (vector-ref rounds 0)) products) norms)
(define-given-norms given-norms-in-arm (if (> h 0) products 0) norms)
;; the sweeps are made with those products too, and have a table of them no longer than that
(define-kernel norms-after
  (sweeps p)
  (then (range-for (t 3) (range-for (j p) (vector-set! c j (+ (vector-ref c j) (array-sum (* (row x j) (row x j)))))))))
;; a vector that is there from its let on, and so are the tables made of it
(define-kernel copied
  (then (let ((v (vector-copy r)))
          (with-arrays ((v (n)))
            (range-for (t 3) (range-for (j p) (vector-set! c j (+ (vector-ref c j) (array-sum (* (row x j) v))))))
            (range-for (j p) (vector-set! b j (array-sum (slice v j (- n (- p j))))))))))
;; one half of a factorisation, X by the product of U, P rows of Q, and Z, N of them
(define-macro (define-half name . between)
  `(define (,name x z u r b c d g w y n p q m h l)
     (let ((tot 0.0) (s (make-vector (* n p) 0.0)))
       (with-arrays ((x (p n)) (u (p q)) (z (n q)) (s (p n)))
         (array-set! s x)
         (array-dec! s (matmul u (transpose z)))
         (let ((step 0.0078125))
           ,@between
           (range-for (t q)
             (range-for (i p)
               (let ((rho (array-sum (* (row s i) (col z t)))) (old (array-ref u i t)))
                 (let ((new (+ old (* step rho))))
                   (array-set! u i t new)
                   (set! tot (+ tot rho))
                   (row-dec! s i (scale (- new old) (col z t)))))))))
       tot)))
(define-half half)
(define-half half-touched (touch! u (* p q)))

;; ---- windows of a series: none, or of no length, or where a test says ----
(define-kernel lags
  (then (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (slice y j (+ j m)) (slice y k (+ k m)))))))))
(define-kernel lag-given
  (then (range-for (j p) (range-for (k p)
          (array-set! g j k (array-sum (* (slice y (+ j 2) (+ (+ j 2) m)) (slice y (+ (+ j 2) h) (+ (+ (+ j 2) h) m)))))))))
(define-kernel lags-if
  (then (range-for (j p) (range-for (k p)
          (array-set! g j k (if (> j 0) (array-sum (* (slice y (- j 1) (+ (- j 1) m)) (slice y k (+ k m)))) 0.5))))))
;; .. behind a sweep, each window as long as the series lasts
(define-kernel lags-to-the-end
  (sweeps p)
  (then (range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* (slice w j (- n (- p j))) (slice w k (- n (- p k))))))))))
(define-kernel windows
  (then (range-for (t 4) (range-for (j p)
          (vector-set! c j (+ (vector-ref c j) (array-sum (slice y 0 h)) (array-sum (slice y j (+ j h)))))))))

;; ---- nothing there to be read before the loops, or a table of no size ----
(define-kernel first-row
  (then (range-for (t n) (range-for (j p)
          (vector-set! c j (+ (vector-ref c j) (* (array-sum (row x 0)) (/ 1.0 (+ 8.0 (vector-ref d 0))))))))))
;; times an element of D, which is no number that is the same for all: the sum alone is
(define-kernel first-row-by-d
  (sweeps p)
  (then (range-for (j p) (vector-set! c j (+ (vector-ref c j) (* (vector-ref d j) (array-sum (row x 0))))))))
(define-kernel last-row-by-d
  (sweeps p)
  (then (range-for (t n) (range-for (j p) (vector-set! c j (- (vector-ref c j) (* (array-sum (row x (- p 1))) (vector-ref d j))))))))
(define-kernel all-but-one
  (then (range-for (t n) (range-for (j (- n 1)) (vector-set! w j (+ (vector-ref w j) (/ 1.0 (+ 8.0 (vector-ref r j)))))))))
(define-kernel where-there-is-one
  (then (range-for (t 4) (range-for (j p)
          (vector-set! c j (+ (vector-ref c j) (if (< j n) (/ 1.0 (+ 8.0 (vector-ref r j))) 0.5)))))))

(define (fresh! v l k)
  (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (exact->inexact (- (remainder (* k (+ i 2)) 7) 3)))))
(define (digest v l)
  (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i l)) (set! s (+ s (* (+ 1.0 (remainder i 5)) (vector-ref v i))))) (display " ") (display s)))
(define-macro (try . names) `(begin ,@(map (lambda (f) `(try-one ,(symbol->string f) ,f)) names)))
(define-macro (try-one name f)
  `(begin
     (fresh! x (* n p) 1) (fresh! z (* n p) 2) (fresh! u (* n p) 3) (fresh! r n 4) (fresh! b p 5) (fresh! c p 6) (fresh! d p 1)
     (fresh! g (* p p) 2) (fresh! w n 3) (fresh! y l 4)
     (display ,name) (display " ")
     (let ((tot (,f x z u r b c d g w y n p q m h l)))
       (display tot) (digest x (* n p)) (digest u (* n p)) (digest r n) (digest b p) (digest c p) (digest g (* p p)) (digest w n) (newline))))
(define (run n p q m h)
  (let ((l (+ n (+ m (+ p 4)))))
    (let ((x (make-vector (* n p) 0.0)) (z (make-vector (* n p) 0.0)) (u (make-vector (* n p) 0.0)) (r (make-vector n 0.0)) (b (make-vector p 0.0))
          (c (make-vector p 0.0)) (d (make-vector p 0.0)) (g (make-vector (* p p) 0.0)) (w (make-vector n 0.0)) (y (make-vector l 0.0)))
      (try plain products x-by-name x-in-closure r-by-name r-in-closure r-after top-in-call)
      (try some-directions some-of-r some-columns triangle in-place)
      (try some-of-rows some-rows onto-rows rows-and-lines factor-first one-name-twice)
      (try averages averages-touched some-averages norms norms-of-others norms-of-old-products norms-outside norms-after copied half half-touched)
      (try given-norms given-norms-first given-norms-of-others given-norms-maybe given-norms-in-arm)
      (try lags lag-given lags-if lags-to-the-end windows)
      (try first-row first-row-by-d last-row-by-d all-but-one where-there-is-one)
      0)))

(define (main)
  (run 6 3 2 2 0)
  (run 30 8 5 20 -1)
  (run 30 8 5 40 3)
  (run 0 3 0 0 -2)
  (run 6 0 0 2 2)
  0)
(main)
