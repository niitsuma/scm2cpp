#lang racket
;;;; Units for the two standalone improvement rules: hoisting const
;;;; folds out of loops, and merging a table whose definition is an
;;;; index-restricted instance of a larger one.  Structural checks say
;;;; the rewrite really happened; the oracle runs say it changed
;;;; nothing observable.

(require (file "rewrite-precompute.scm") (only-in (file "rewrite-driver.scm") try-merge try-entry))

;; ---------------- an entry of a table that is there ----------------

;; G has the products of all the rows of X: one of two rows is read from it, whatever their numbers are, but for one
;; that is asked for twice and is another the second time.  Not if G is over some of the rows, or has those of one alone.
;;[ja] グラム行列 g があれば、2 つの行の積はそこから読む。添字の計算に副作用があるときや、g が一部の行しか持たないときは読まない。
(define (entries e def) (read-entries e def '((x (p n)) (r (n)) (w (n)) (v (n)))))
(define gram '(g (a b) (p p) (array-sum (* (row x a) (row x b)))))
;; .. with weights: of a product that has the same ones, in whatever order; that has none or others is another one
(define weighted '(g (a b) (p p) (array-sum (* (* w (row x a)) (row x b)))))
(for ([c `(((array-sum (* (row x j) (row x j)))                      ,gram (array-ref g j j))
           ((+ 1.0 (array-sum (* (row x (- p k)) (row x 2))))        ,gram (+ 1.0 (array-ref g (- p k) 2)))
           ((array-sum (* (row x (next! s)) (row x j)))              ,gram #f)
           ((array-sum (* (row x j) r))                              ,gram #f)
           ((array-sum (row x j))                                    ,gram #f)
           ((array-sum (* (row x j) (row x j)))                      (g (a b) (q p) (array-sum (* (row x a) (row x b)))) #f)
           ((array-sum (* (row x 2) (row x 2)))                      (h (a) (p) (array-sum (* (row x a) (row x a))))     (array-ref h 2))
           ((array-sum (* (row x 2) (row x 1)))                      (h (a) (p) (array-sum (* (row x a) (row x a))))     #f)
           ((array-sum (* (* (row x j) (row x j)) w))                ,weighted (array-ref g j j))
           ((array-sum (* (row x j) (* (row x 2) w)))                ,weighted (array-ref g j 2))
           ((array-sum (* (row x j) (row x j)))                      ,weighted #f)
           ((array-sum (* (* (row x j) (row x j)) v))                ,weighted #f)
           ((array-sum (/ (* (row x j) (row x j)) w))                ,weighted #f)
           ((array-sum (/ (* (row x j) (row x k)) w))
            (g (a b) (p p) (array-sum (* (row x a) (/ (row x b) w)))) (array-ref g j k)))])
  (define found (entries (car c) (cadr c)))
  (unless (equal? found (or (caddr c) (car c))) (printf "NG: ~s read from ~s: ~s\n" (car c) (cadr c) found) (exit 1)))

;; ---------------- rule 1: the hoist ----------------

;; a const dot inside a sweep: x and y untouched, j the only coordinate
(define loop1
  '(range-for (sweep iters)
     (range-for (j p)
       (vector-set! beta j
                    (+ (vector-ref beta j)
                       (* 0.1 (array-sum (* (row x j) y))))))))
(define h1 (precompute-const loop1))
(unless h1 (printf "NG: const dot not hoisted\n") (exit 1))
;; exactly one fold remains -- the build -- and the loop reads a table
(define (count-folds e)
  (length (regexp-match* #rx"array-sum" (format "~s" e))))
(unless (= 1 (count-folds h1))
  (printf "NG: expected one array-sum after hoist, got ~a\n"
          (count-folds h1))
  (exit 1))

;; maximality: an invariant coefficient hoists with the fold, but a
;; per-iteration scalar stops growth at the fold itself
(define loop1b
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (vector-set! beta j
                      (+ old (* old (array-sum (* (row x j) y)))))))))
(define shapes '((x (p n)) (y (n)) (d (p)) (g (p p))))
(define c1b (map car (const-candidates loop1b shapes)))
(unless (equal? c1b '((array-sum (* (row x j) y))))
  (printf "NG: growth misjudged around a per-iteration scalar: ~s\n" c1b)
  (exit 1))
;; .. and so does a vector: the sum times D is as long as D
(define c1c (map car (const-candidates '(range-for (t n) (array-inc! d (scale (array-sum (col x 0)) d2)) (array-inc! d (* (array-sum y) d2)) (array-mul! d (* 0.5 (array-sum y)))) (cons '(d2 (p)) shapes))))
(unless (equal? c1c '((array-sum (col x 0)) (array-sum y) (* 0.5 (array-sum y))))
  (printf "NG: a vector is taken for a number: ~s\n" c1c)
  (exit 1))

;; refusal: the fold reads an array the loop writes
(define loop2
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((rho (array-sum (* (row x j) resid))))
         (vector-set! beta j rho)
         (array-dec! resid (scale rho (row x j)))))))
(when (precompute-const loop2)
  (printf "NG: a fold over a written array was hoisted\n") (exit 1))

;; refusal: a per-iteration scalar inside the fold admits nothing
(define loop3
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (vector-set! beta j (array-sum (scale old (row x j))))))))
(when (precompute-const loop3)
  (printf "NG: a fold over a rebound scalar was hoisted\n") (exit 1))

;; the cost gate: a fold that is a table build already -- its only
;; enclosing coordinate is its own axis -- must not re-hoist, or the
;; rule would hoist its own emissions forever
(define fill-like
  '(range-for (k p)
     (vector-set! c k (array-sum (* (row x k) y)))))
(when (precompute-const fill-like)
  (printf "NG: a table build was re-hoisted\n") (exit 1))

;; a zero-coordinate fold is classic loop-invariant motion
(define loop4
  '(range-for (sweep iters)
     (range-for (j p)
       (vector-set! beta j (array-sum (* y y))))))
(define h4 (precompute-const loop4))
(unless (and h4 (match h4
                  [`(let ((,_ (array-sum (* y y)))) ,_ ...) #t]
                  [_ #f]))
  (printf "NG: scalar fold not hoisted to a let: ~s\n" h4)
  (exit 1))

;; ---------------- rule 2: the merge ----------------

(define defs
  '((g (k1 k2) (p p) (array-sum (* (row x k1) (row x k2))))
    (xnorm (j) (p) (array-sum (* (row x j) (row x j))))))
(define plan (table-subset-plan defs))
(unless (equal? plan '((xnorm g ((k1 . j) (k2 . j)))))
  (printf "NG: diagonal subset not found: ~s\n" plan) (exit 1))

;; a different base array must not merge
(define defs2
  '((g (k1 k2) (p p) (array-sum (* (row x k1) (row x k2))))
    (znorm (j) (p) (array-sum (* (row z j) (row z j))))))
(unless (null? (table-subset-plan defs2))
  (printf "NG: merged across distinct base arrays\n") (exit 1))
;; nor may a table that goes on further than the axis it would be read off
(unless (null? (table-subset-plan
                '((g (k1 k2) (q q) (array-sum (* (row x k1) (row x k2))))
                  (xnorm (j) (p) (array-sum (* (row x j) (row x j)))))))
  (printf "NG: merged into a smaller table\n") (exit 1))

;; the absorber itself stays: no chain merges away the big table.  Of two that are the same
;; either may go, and the driver takes one
(define defs3
  '((g (k1 k2) (p p) (array-sum (* (row x k1) (row x k2))))
    (g2 (a b) (p p) (array-sum (* (row x a) (row x b))))
    (xnorm (j) (p) (array-sum (* (row x j) (row x j))))))
(let ([p3 (map (lambda (m) (take m 2)) (table-subset-plan defs3))])
  (unless (equal? p3 '((g g2) (g2 g) (xnorm g)))
    (printf "NG: two tables that are the same: ~s\n" p3) (exit 1)))
(let loop ([stmts (append (for/list ([d defs3]) (match d [(list a ks ns e) (foldr (lambda (k n s) `(range-for (,k ,n) ,s)) `(array-set! ,a ,@ks ,e) ks ns)]))
                          '((range-for (j p) (vector-set! out j (+ (array-ref g j j) (array-ref g2 j j) (vector-ref xnorm j))))))]
           [merges 0])
  (match (try-merge stmts '(out) '((g (p p)) (g2 (p p)) (xnorm (p)) (x (p n))))
    [#f (unless (and (= merges 2) (match (last stmts) [`(range-for ,_ (vector-set! out j (+ (array-ref ,a j j) (array-ref ,a j j) (array-ref ,a j j)))) #t] [_ #f]))
          (printf "NG: three tables that one is enough for: ~s\n" stmts) (exit 1))]
    [new (loop new (+ merges 1))]))
;; A table that the caller sees is filled from the other one, behind it, if that one is made whenever this one is and
;; nobody reads this one before.  (Where the other one comes first, it is read-entries' to see.)
(let* ([products '(range-for (a p) (range-for (b p) (array-set! g a b (array-sum (* (row x a) (row x b))))))]
       [norms '(range-for (j p) (vector-set! xnorm j (array-sum (* (row x j) (row x j)))))]
       [from-there '(range-for (j p) (vector-set! xnorm j (array-ref g j j)))]
       [reads '(range-for (j p) (vector-set! out j (vector-ref xnorm j)))]
       [out-too '(range-for (j p) (vector-set! out j (array-sum (* (row x j) (row x j)))))]
       [with-g (lambda ss `(let ((g (make-vector (* p p) 0.0))) (with-arrays ((g (p p))) ,@ss)))])
  (for ([c `(((,norms ,products ,reads) (,products ,from-there ,reads))
             ((,norms (vector-set! out 0 1.0) ,(with-g products reads) 0) ((vector-set! out 0 1.0) ,(with-g products from-there reads) 0))
             ((,norms ,reads ,products) #f)
             ((,norms (let ((first (vector-ref xnorm 0))) ,products (vector-set! out 0 first))) #f)
             ((,norms (if (< 0 s) ,products 0)) #f)
             ((,norms (range-for (t s) ,products)) #f)
             ((,norms (vector-set! x 0 1.0) ,products) #f)
             (((range-for (j s) ,(caddr norms)) ,products) #f)
             ((,products ,norms) #f)
             ((,products ,from-there) #f)
             ;; two that the caller sees: one is made, the other one is a copy of that
             ((,norms ,out-too) ((range-for (j p) (vector-set! out j (array-sum (* (row x j) (row x j))))) (range-for (j p) (vector-set! xnorm j (array-ref out j)))))
             ((,norms ,out-too ,products) (,products (range-for (j p) (vector-set! out j (array-ref g j j))) ,from-there)))])
    (define new (let all ([ss (car c)] [new #f] [fuel 9]) (cond [(zero? fuel) 'no-end] [(try-merge ss '(out xnorm g) '((g (p p)) (xnorm (p)) (x (p n)) (out (p)))) => (lambda (ss) (all ss ss (- fuel 1)))] [else new])))
    (unless (equal? new (cadr c)) (printf "NG: norms that the caller sees, of ~s: ~s\n" (car c) new) (exit 1)))
  ;; the other order: they are read from the products if these are there for certain
  (for ([c `(((,products ,norms) (,products ,from-there))
             ((,products (range-for (t s) ,norms)) (,products (range-for (t s) ,from-there)))
             (((range-for (t s) ,products) ,norms) #f)
             (((if (< 0 s) ,products 0) ,norms) #f))])
    (define new (try-entry (car c) '((x (p n)) (g (p p)) (xnorm (p)))))
    (unless (equal? new (cadr c)) (printf "NG: norms behind the products, of ~s: ~s\n" (car c) new) (exit 1))))
;; a table and its transpose are two: each is read along its rows
(unless (null? (table-subset-plan '((kx (j k) (p p) (array-sum (* (row x j) (row z k)))) (kz (j k) (p p) (array-sum (* (row x k) (row z j)))))))
  (printf "NG: a table merged into its transpose\n") (exit 1))

(define body
  '(range-for (j p)
     (vector-set! out j (* 2.0 (vector-ref xnorm j)))))
(define merged (apply-table-merge body plan defs))
(unless (equal? merged
                '(range-for (j p)
                   (vector-set! out j (* 2.0 (array-ref g j j)))))
  (printf "NG: read rewrite wrong: ~s\n" merged) (exit 1))

;; an expensive scalar operation re-evaluated across an outer loop is
;; worth a table even without a fold: the divisions of a scaled Gram
;; element hoist to two inverse tables, identical bits, loads for
;; divisions
(define gfill
  '(range-for (k1 p)
     (range-for (k2 p)
       (array-set! g k1 k2
                   (* (/ 1.0 (* 1.0 (+ k1 1)))
                      (* (/ 1.0 (* 1.0 (+ k2 1)))
                         (array-ref sf k1 k2)))))))
(unless (equal? (const-candidates gfill)
                '(((/ 1.0 (* 1.0 (+ k1 1)))) ((/ 1.0 (* 1.0 (+ k2 1))))))
  (printf "NG: inverse factors not found: ~s\n" (const-candidates gfill))
  (exit 1))
(unless (precompute-const gfill)
  (printf "NG: inverse hoist refused\n") (exit 1))
;; a division evaluated once per entry saves nothing: the redundancy
;; gate still applies
(when (precompute-const
       '(range-for (k p) (vector-set! c k (/ 1.0 (+ k 1)))))
  (printf "NG: a once-per-entry division was hoisted\n") (exit 1))

;; What the table reads has to be there although no loop has begun: each
;; index is a coordinate over the axis that is declared, or the loops around
;; it are to have a first round.  Under a test that is not enough.
(define (candidates e)
  (const-candidates `(range-for (t iters) (range-for (j p) (vector-set! c j ,e))) shapes (seteq 't 'j 'c 'm)))
(for ([c `(((* 2.0 (/ 1.0 (vector-ref d j)))                  ((* 2.0 (/ 1.0 (vector-ref d j)))))
           ((if (> j 0) (/ 1.0 (vector-ref d j)) 0.0)         ((/ 1.0 (vector-ref d j))))
           ((array-sum (* (row g j) (col g j)))               ((array-sum (* (row g j) (col g j)))))
           ;; an element of y by a coordinate over P, or by a number; a window; an array that nobody declares
           ((/ 1.0 (vector-ref y j))                          ((/ 1.0 (vector-ref y j)) (< 0 iters)))
           ((/ 1.0 (vector-ref y 0))                          ((/ 1.0 (vector-ref y 0)) (< 0 iters) (< 0 p)))
           ((array-sum (slice y j (+ j w)))                   ((array-sum (slice y j (+ j w))) (< 0 iters)))
           ((sqrt (vector-ref unknown j))                     ((sqrt (vector-ref unknown j)) (< 0 iters)))
           ((if (> j 0) (/ 1.0 (vector-ref d (- j 1))) 0.0))
           ((if (< j n) (/ 1.0 (vector-ref y j)) 0.0))
           ((if (< 2 n) (/ 1.0 (vector-ref y 2)) 0.0))
           ((and (> j 0) (> (/ 1.0 (vector-ref y 0)) 2.0))))])
  (unless (equal? (candidates (car c)) (cdr c))
    (printf "NG: ~s gives the tables ~s\n" (car c) (candidates (car c))) (exit 1)))
;; A loop that ends by a condition is one, too: what its rounds and its test ask for again is asked for once, and
;; what it starts from, or gives back, it does not ask for again.
(define (candidates-in-do from test step result)
  (map car (const-candidates `(do ((t 0 (+ t 1)) (go ,from ,step)) ((or (= t iters) ,test) ,result) (range-for (j p) (vector-set! c j go)))
                             shapes (seteq 't 'j 'c 'go 'm))))
(define inverse '(/ 1.0 (vector-ref y 0)))
(for ([c `(((1.0 (< go tol) go 0) ()) ((,inverse (< go tol) go ,inverse) ())
           ((1.0 (< go tol) ,inverse 0) (,inverse)) ((1.0 (< go (array-sum (* y y))) go 0) ((array-sum (* y y)))))])
  (unless (equal? (apply candidates-in-do (car c)) (cadr c))
    (printf "NG: a do with ~s gives the tables ~s\n" (car c) (apply candidates-in-do (car c))) (exit 1)))
(unless (equal? (const-candidates `(do ((t 0 (+ t 1))) ((>= t iters)) (range-for (j p) (vector-set! c j (array-sum (* (row x j) (row x j)))))) shapes (seteq 't 'j 'c))
                '(((array-sum (* (row x j) (row x j))))))
  (printf "NG: the norms in a loop that ends by a condition\n") (exit 1))
;; nor is a first round, where the end of the loop is not known at the start
(unless (null? (const-candidates '(range-for (t m) (vector-set! c t (* (vector-ref c t) (/ 1.0 (vector-ref y 0))))) shapes (seteq 't 'c 'm)))
  (printf "NG: a test that cannot be asked at the start\n") (exit 1))

;; ---------------- rule: dead fills ----------------

(define chain
  '((range-for (i n) (vector-set! a i (* (vector-ref y i) 2.0)))
    (range-for (i n) (vector-set! b i (+ (vector-ref a i) 1.0)))
    (range-for (i n) (vector-set! out i (vector-ref y i)))
    (display (vector-ref out 0))))
;; b is read by nothing; a is still read by b's fill; out is displayed
(unless (equal? (dead-fill-plan chain '()) '(b))
  (printf "NG: dead plan ~s\n" (dead-fill-plan chain '())) (exit 1))
;; with b's fill gone, a dies in the next round
(define chain2 (list (car chain) 0 (caddr chain) (cadddr chain)))
(unless (equal? (dead-fill-plan chain2 '()) '(a))
  (printf "NG: chained death missed\n") (exit 1))
;; an impure fill is not removable however unread its target
(unless (null? (dead-fill-plan
                '((range-for (i n)
                    (vector-set! z i (begin (set! g 1) 0.0))))
                '()))
  (printf "NG: impure fill declared dead\n") (exit 1))
;; rank three dies like rank one: the nest depth is not the point
(unless (equal? (dead-fill-plan
                 '((range-for (u U)
                     (range-for (v V)
                       (range-for (w W)
                         (array-set! t3 u v w 0.0)))))
                 '())
                '(t3))
  (printf "NG: rank-3 dead fill missed\n") (exit 1))
;; a live-out array is the caller's to read: never a candidate
(unless (null? (dead-fill-plan
                '((range-for (i n) (vector-set! outv i 1.0)))
                '(outv)))
  (printf "NG: live-out fill declared dead\n") (exit 1))

;; ---------------- oracle: nothing observable moved ----------------

(define (run-oracle prog)
  (define f (make-temporary-file "pre~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define out (with-output-to-string
                (lambda ()
                  (system* (find-executable-path "racket")
                           "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  out)

;; the hoist: same numbers before and after
(define (hoist-prog body)
  `((define (kern x y beta iters p n)
      (with-arrays ((x (p n)) (y (n)))
        ,body
        0))
    (define (main)
      (let ((p 3) (n 4) (iters 2)
            (x (vector 1.0 2.0 0.0 1.0
                       0.5 -1.0 1.0 0.0
                       2.0 0.0 0.5 -1.0))
            (y (vector 1.0 -1.0 2.0 0.5))
            (beta (make-vector 3 0.0)))
        (kern x y beta iters 3 4)
        (do ((k 0 (+ k 1))) ((= k 3))
          (display (vector-ref beta k)) (display " "))
        (newline)))
    (main)))
(let ([a (run-oracle (hoist-prog loop1))]
      [b (run-oracle (hoist-prog h1))])
  (unless (and (equal? a b) (regexp-match #rx"[0-9]" a))
    (printf "NG: hoist changed output: ~s vs ~s\n" a b) (exit 1)))

;; the merge: kern reads xnorm before, the Gram diagonal after; main
;; builds both tables so the two programs differ only in the read
(define (merge-prog body)
  `((define (kern g xnorm out p)
      (with-arrays ((g (p p)))
        ,body
        0))
    (define (main)
      (let ((p 3) (n 4)
            (x (vector 1.0 2.0 0.0 1.0
                       0.5 -1.0 1.0 0.0
                       2.0 0.0 0.5 -1.0))
            (g (make-vector 9 0.0))
            (xnorm (make-vector 3 0.0))
            (out (make-vector 3 0.0)))
        (with-arrays ((x (p n)) (g (p p)))
          (range-for (k1 p)
            (range-for (k2 p)
              (array-set! g k1 k2
                          (array-sum (* (row x k1) (row x k2))))))
          (range-for (j p)
            (vector-set! xnorm j
                         (array-sum (* (row x j) (row x j))))))
        (kern g xnorm out 3)
        (do ((k 0 (+ k 1))) ((= k 3))
          (display (vector-ref out k)) (display " "))
        (newline)))
    (main)))
(let ([a (run-oracle (merge-prog body))]
      [b (run-oracle (merge-prog merged))])
  (unless (and (equal? a b) (regexp-match #rx"[0-9]" a))
    (printf "NG: merge changed output: ~s vs ~s\n" a b) (exit 1)))

(printf "PASS precompute-unit\n")
