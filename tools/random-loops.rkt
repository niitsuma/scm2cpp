#lang racket
;;;; Loops made at random, against the dependence test.
;;;;
;;;;   racket tools/random-loops.rkt 1-3000                  3000 loops of each kind
;;;;   racket tools/random-loops.rkt --kind rows 1-9000      of one kind
;;;;   racket tools/random-loops.rkt --print --kind rows 7   the loop alone
;;;;
;;;; loop-independent? (loop-dependence.scm) lets the parallel back ends
;;;; run a loop's iterations in any order, so it must never accept a loop
;;;; for which the order matters.  Every loop it accepts is run here, by
;;;; Racket: in its own order, backwards and twice mixed.  Arrays and sums
;;;; must come out the same.  The loops are over vectors (flat), over the
;;;; rows of a flat matrix (rows) and over vectors of rows (grid), in the
;;;; shapes the test knows and in shapes nearly so: another stride, a
;;;; shifted row, a counter with the name of a bound, an index read from
;;;; an array.
;;;;
;;;; A loop that leaves an array or does not end is not compared.  The
;;;; last lines say how many were accepted and how many of those ran.
;;[ja] 乱数で作ったループで依存判定(loop-independent?)を試す道具。並列にしてよいと
;;[ja] 判定されたループを、Racket で元の順、逆順、混ぜた順に実行し、配列と和が同じかを見る。
;;[ja] 判定が知っている形と、それに少しだけ似た形(刻みが違う、行がずれている、など)を作る。

(require "random-choice.rkt"
         (file "../loop-dependence.scm")
         (only-in (file "../write-analysis.scm") compute-param-liveness!))

;;;; ---- the loop ----

;; I is the loop's own variable, N, M and K are sizes, S and P a sum and
;; a product.  INNER: the counters of the loops inside, the nearest first;
;; SCALARS: what a let binds inside.
(define kind (make-parameter "flat"))
(define arrays '(x x y y a a tab))

(define (index inner)
  (if (and (equal? (kind) "rows") (pair? inner) (chance 0.85))
      (row-index (car inner))
      (flat-index inner)))
(define (flat-index inner)
  (define nested (if (null? inner) 0 1))
  (choose
   [2 'i]
   [1 `(+ i ,(pick 1 2 'n 'm 'k))]
   [1 `(+ ,(pick 1 'n 'm 'k) i)]
   [1 `(vector-ref ,(pick 'q 'q 'x) ,(pick 'i 'k))]
   [(- 1 nested) (pick `(* i ,(pick 2 'm 'n)) '(- n i) 0 'k 1)]
   [nested `(+ (* i ,(pick 'm 'm 'n 'k 3)) ,(term inner))]
   [nested `(+ (* ,(pick 'm 'n 3) i) ,(term inner))]
   [nested `(+ (* ,(term inner) ,(pick 'n 'm 'k)) i)]
   [nested `(+ ,(term inner) i)]
   [nested (term inner)]))
(define (term inner)
  (choose [3 (one-of inner)] [1 `(+ ,(one-of inner) 1)] [1 'k] [1 0] [1 `(* 2 ,(one-of inner))]))
;; a place in row I, or in column I, of a matrix with rows of M (or N)
(define (row-index j)
  (define s (pick 'm 'm 'm 'n))
  (define (in-row rest) (if (chance 0.1) `(+ (* ,s i) ,rest) `(+ (* i ,s) ,rest)))
  (choose
   [3 (in-row j)]
   [1 (in-row (pick 'k 0))]
   [3 (in-row (pick `(remainder ,j ,s) `(modulo ,j ,s) `(remainder ,j n)))]
   [3 (in-row (pick `(quotient ,j 2) `(+ ,j 1) `(+ ,j k) `(vector-ref q ,j)))]
   [1 `(- (+ (* i ,s) ,s) ,j)]
   [3 (pick `(+ (* ,j n) i) `(+ (* ,j n) i) `(+ (* ,j ,s) i) `(+ i (* n ,j)))]
   [2 (pick `(+ i (+ (* ,j n) 0)) `(+ (+ i (* ,j n)) k) `(+ i ,j))]))

(define (expression inner scalars depth)
  (define (sub) (expression inner scalars (- depth 1)))
  (define (simple)
    (pick 'i 1 2 'n 's (if (null? inner) 'k (one-of inner)) (if (null? scalars) 3 (one-of scalars))))
  (if (= depth 0)
      (simple)
      (choose [2 (simple)]
              [2 `(vector-ref ,(one-of arrays) ,(index inner))]
              [3 `(,(pick '+ '* '-) ,(sub) ,(sub))]
              [1 `(get ,(one-of arrays) ,(index inner))]
              [1 `(look ,(index inner))])))

(define (statement inner scalars depth)
  (define (value [depth 1]) (expression inner scalars depth))
  (define nested (if (> depth 0) 1 0))
  (choose
   [3 `(vector-set! ,(one-of arrays) ,(index inner) ,(value 2))]
   [1 (let ([x (pick 's 'p)]) `(set! ,x (,(if (eq? x 's) '+ '*) ,@(mixed (list x (value))))))]
   [1 `(set! ,(if (null? scalars) 's (one-of scalars)) ,(value))]
   [1 `(if (> ,(value) ,(value)) ,(statement inner scalars 0) ,(statement inner scalars 0))]
   [(- 1 nested) `(vector-set! y i ,(value))]
   [(- 1 nested) `(put! ,(one-of arrays) ,(index inner) ,(value))]
   ;; a counter or a let may take the name of a size
   [nested (let ([j (pick (name 'j) 'j 'n 'k)])
             `(do ((,j ,(pick 0 0 0 1 'k 'i) (+ ,j 1))) ((= ,j ,(pick 'm 'm 'n 3 'k)))
                ,(statement (cons j inner) scalars (- depth 1))))]
   [nested (let* ([t (pick (name 't) 'm 'n 's)] [scalars (cons t scalars)])
             `(let ((,t ,(value)))
                ,(statement inner scalars (- depth 1))
                ,(statement inner scalars (- depth 1))))]))

;; A pass over a row, its counter kept in one of the ways Scheme has.
(define (row-statement)
  (define j (name 'j))
  (define r (name 'r))
  (define end (pick 'm 'm 'm 'n))
  (define (body x) (statement (list x) '() 1))
  (define (over start test step)
    `(do ((,j ,start ,step)) (,test)
       ,(if (chance 0.25)
            `(let ((,r ,(pick j j `(+ ,j 1) `(+ 0 ,j) 'k `(remainder ,j m) '(- n i) 'i '(* 2 i) `(- ,j i)))) ,(body r))
            (body j))
       ,@(if (chance 0.4) (list (body j)) '())))
  (choose
   [2 (over (pick 0 0 0 1) `(= ,j ,end) `(+ ,j 1))]
   [1 (over (pick 0 0 1) `(>= ,j ,end) `(+ ,j 2))]
   [1 (over (pick '(- m 1) '(- m 1) 'm '(- n 1)) `(< ,j 0) `(- ,j 1))]
   [1 `(let ((,r 0)) (do ((,j 0 (+ ,j 1))) ((= ,j ,end)) ,(body r) (set! ,r (+ ,r 1))))]
   [1 `(let ((f (lambda (,r) ,(body r)))) (do ((,j 0 (+ ,j 1))) ((= ,j ,end)) (f ,j)))]
   [1 `(let next ((,r 0)) (if (< ,r ,end) (begin ,(body r) (+ 1 (next (+ ,r 1)))) 0))]))

;; G and H are vectors of rows, now and then the same one.
(define (grid-statement inner depth)
  (define (counter) (if (null? inner) 'k (car inner)))
  (define (row) `(vector-ref ,(pick 'g 'g 'h) ,(pick 'i 'i 'i (counter) 'k '(+ i 1) 0)))
  (define (column) (pick 'i 'i (counter) (counter) 'k '(+ i 1) (if (null? inner) 0 `(+ ,(car inner) 1))))
  (define (value)
    (choose [2 `(vector-ref ,(row) ,(column))] [1 (pick '(+ i 1) 's)] [1 `(vector-ref x ,(column))] [1 `(get ,(row) ,(column))]))
  (define (with-row f) (let ([r (name 'r)]) `(let ((,r ,(row))) ,(f r))))
  (choose
   [1 `(vector-set! ,(row) ,(column) ,(value))]
   [1 `(vector-set! ,(row) ,(column) (+ ,(value) ,(value)))]
   [1 (with-row (lambda (r) `(vector-set! ,(if (chance 0.5) r (row)) ,(column) (+ (vector-ref ,r ,(column)) ,(value)))))]
   [1 (with-row (lambda (r) `(vector-set! x ,(column) (+ (vector-ref ,r ,(column)) 1))))]
   [1 `(vector-set! x ,(column) ,(value))]
   [1 `(set! s (+ s ,(value)))]
   [1 `(put! ,(row) ,(column) ,(value))]
   [2 (if (= depth 0)
          `(vector-set! ,(row) ,(column) 1)
          (let* ([j (name 'j)] [body (lambda () (grid-statement (list j) (- depth 1)))])
            `(do ((,j 0 (+ ,j 1))) ((= ,j ,(pick 'm 'n))) ,(body) ,@(if (chance 0.3) (list (body)) '()))))]))

(define kinds
  (hash "flat" (lambda () (statement '() '() 2))
        "rows" (lambda () (if (chance 0.8) (row-statement) (statement '() '() 2)))
        "grid" (lambda () (grid-statement '() 2))))
(define (random-loop)
  `(do ((i ,(pick 0 0 0 1 'k) (+ i 1)))
       (,(choose [3 '(= i n)] [2 (pick '(>= i n) '(>= i m) '(> i n) '(= i m))]
                 ;; an end the loop itself may move
                 [1 (pick '(= i (vector-ref x 0)) '(>= i (vector-ref y k)) '(>= i s))]))
     ,@(for/list ([_ (pick 1 2)]) ((hash-ref kinds (kind))))))

;;;; ---- what the test says ----

(define helpers
  '((define (get v j) (vector-ref v j))
    (define (look j) (vector-ref tab j))
    (define (put! v j e) (vector-set! v j e))))
;; The loop in a function of a whole program, for the tables of
;; write-analysis.scm.  SAME: the call gives one array for two parameters.
(define (accepted? loop same?)
  (define second (cond [(not same?) '(w h1)] [(equal? (kind) "grid") '(w g1)] [else '(u h1)]))
  (compute-param-liveness!
   `(begin
      (define tab (make-vector 260 0))
      ,@helpers
      (define (f x y a q g h n m k) (let ((s 0) (p 1)) ,loop (+ s p)))
      (define (main)
        (let ((u (make-vector 260 0)) (w (make-vector 260 0)) (z (make-vector 260 0)) (q (make-vector 260 0))
              (g1 (make-vector 24 (make-vector 24 0))) (h1 (make-vector 24 (make-vector 24 0))))
          (do ((i 0 (+ i 1))) ((= i 24))
            (vector-set! g1 i (make-vector 24 0))
            (vector-set! h1 i (make-vector 24 0)))
          (f u ,(first second) z q g1 ,(cadr second) 5 4 2)))))
  (match loop
    [`(do ,bindings ,end ,body ...)
     (and (loop-trip-count bindings end) (loop-independent? 'f bindings end body))]))

;;;; ---- what the loop does ----

(define ns (make-base-namespace))
(define most-turns 60)
;; E with an end to every loop in it: one made at random may have none.
(define (bounded e)
  (match e
    [`(do ((,j ,start ,step)) (,test) ,body ...)
     `(let again ((,j ,start) (turns 0))
        (when (> turns ,most-turns) (error "a loop without end"))
        (unless ,test ,@(map bounded body) (again ,step (+ turns 1))))]
    [(? list?) (map bounded e)]
    [_ e]))
;; The iterations counted first and then run in the order ORDER puts them
;; in, as the parallel back ends do it.
(define (reordered loop)
  (match loop
    [`(do ((i ,start ,step)) (,test) ,body ...)
     `(for-each (lambda (i) ,@(map bounded body))
                (order (let next ((i ,start) (before '()))
                         (when (> (length before) ,most-turns) (error "a loop without end"))
                         (if ,test (reverse before) (next ,step (cons i before))))))]))

;; Sums and arrays after the loop; ORDER #f: as it is written.
(define (outcome loop order sizes same?)
  (define (numbers f) (build-vector 260 f))
  (define (matrix c)
    (build-vector 24 (lambda (i) (build-vector 24 (lambda (j) (modulo (+ (* c i) (* 3 j) 1) 19))))))
  (define x (numbers (lambda (j) (modulo (+ 3 (* j 7)) 11))))
  (define y (if (and same? (not (equal? (kind) "grid"))) x (numbers (lambda (j) (modulo (* j 5) 13)))))
  (define a (numbers (lambda (j) (modulo (* j j) 17))))
  (define tab (numbers add1))
  (define q (numbers (lambda (j) (modulo (* j 3) 4))))
  (define g (matrix 5))
  (define h (if (and same? (equal? (kind) "grid")) g (matrix 7)))
  (define f
    (eval `(lambda (x y a tab q g h order n m k)
             ,@helpers
             (define s 0)
             (define p 1)
             ,(if order (reordered loop) (bounded loop))
             (list s p))
          ns))
  (list (apply f x y a tab q g h order sizes) x y a tab g h))
;; the same, or #f for a loop that stops with an error
(define (outcome/f . args)
  (with-handlers ([exn:fail? (lambda (e) #f)]) (apply outcome args)))

;; The loops of these seeds; true if no accepted one depends on its order.
(define (check seeds)
  (define-values (accepted ran wrong) (values 0 0 0))
  (for ([seed seeds])
    (start-with! seed)
    (define loop (random-loop))
    (define same? (chance 0.25))
    (when (accepted? loop same?)
      (set! accepted (+ accepted 1))
      (define sizes (list (+ 4 (random 5)) (+ 4 (random 3)) (+ 1 (random 3)))) ; n m k
      (define expected (outcome/f loop #f sizes same?))
      (when expected
        (set! ran (+ ran 1))
        (unless (for/and ([order (list reverse mixed mixed)]) (equal? (outcome/f loop order sizes same?) expected))
          (set! wrong (+ wrong 1))
          (printf "~a ~a: the order matters, n m k = ~a~a\n" (kind) seed sizes (if same? ", one array twice" ""))
          (pretty-write loop)))))
  (printf "---- ~a: ~a loops, ~a accepted, ~a run, ~a wrong\n" (kind) (length seeds) accepted ran wrong)
  (= wrong 0))

(module+ main
  (define only-print? #f)
  (define chosen (sort (hash-keys kinds) string<?))
  (command-line
   #:program "random-loops.rkt"
   #:once-each
   [("--kind") k "flat, rows or grid; else all three" (set! chosen (list (known k kinds)))]
   [("--print") "write the loops and stop" (set! only-print? #t)]
   #:args seed
   (define seeds (append-map seeds-of (if (null? seed) '("1-1000") seed)))
   (define results
     (for/list ([k chosen])
       (parameterize ([kind k])
         (if only-print?
             (for ([seed seeds]) (start-with! seed) (pretty-write (random-loop)))
             (check seeds)))))
   (exit (if (memq #f results) 1 0))))
