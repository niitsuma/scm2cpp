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
;;;; an array.  The fourth kind (names) is a whole program: vectors that go
;;;; by several names, or change places, before the loop, and functions that
;;;; the loop calls which count, print or call what they are given.
;;;;
;;;; A loop that leaves an array or does not end is not compared.  The
;;;; last lines say how many were accepted and how many of those ran.
;;[ja] 乱数で作ったループで依存判定(loop-independent?)を試す道具。並列にしてよいと
;;[ja] 判定されたループを、Racket で元の順、逆順、混ぜた順に実行し、配列と和が同じかを見る。
;;[ja] 判定が知っている形と、それに少しだけ似た形(刻みが違う、行がずれている、など)を作る。
;;[ja] 種類 names はプログラム全体を作る。ベクタがループの前に別の名前を持ったり入れ替わったりし、ループが
;;[ja] 呼ぶ関数は数えたり出力したり、渡された関数を呼んだりする。

(require "random-choice.rkt"
         (file "../loop-dependence.scm")
         (only-in (file "../write-analysis.scm") compute-param-liveness! types-by!)
         (only-in (file "../vector-flow.scm") follow-vectors!))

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
;; write-analysis.scm and vector-flow.scm.  SAME: the call gives one array
;; for two parameters.
(define (accepted? loop same?)
  (define second (cond [(not same?) '(w h1)] [(equal? (kind) "grid") '(w g1)] [else '(u h1)]))
  (define prog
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
  (accepted-in? prog loop))
;; What the types would tell: G and H are vectors of rows, ROWS has boxes.
(define (kind-of e)
  (match e
    [`(vector-ref ,(or 'g 'h) ,_) 'vector]
    [`(vector-ref rows ,_) #f]
    [`(vector-ref ,_ ,_) 'number]
    [(or 'i 'j 'n 'm 'k 's) 'number]
    [_ (and (memq e boxes) 'box)]))
(define (accepted-in? prog loop)
  (types-by! kind-of)
  (compute-param-liveness! prog)
  (follow-vectors! prog)
  (match loop
    [`(do ,bindings ,end ,body ...)
     (and (loop-trip-count bindings end) (loop-independent? 'f bindings end body))]))

;;;; ---- what the loop does ----

(define ns (make-base-namespace))
(define most-turns 60)
;; (set! n (* n n)) at every turn: the number would fill the memory long before the turns are
;; over.  The remainder does not, and is the same in whatever order the factors come.
(define (product . es) (remainder (apply * es) (expt 10 60)))
(namespace-set-variable-value! '* product #t ns)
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

;;;; ---- vectors by many names ----

;; The program as the back ends see it: a vector that more than one place
;; has is in a box (closure-boxes.scm), which G1, G2 and G3 of the top level,
;; the table H, the array ROWS, F's parameter B and MAIN's U-BOX and W-BOX
;; have.  In Racket a box is a box.
;;[ja] 並列化の各方式が見る形のプログラム。何か所かが持つベクタは箱に入っていて、トップレベルの g1〜g3、
;;[ja] 表 h、配列 rows、f の引数 b、main の u-box と w-box が箱を持つ。Racket でも箱は箱として動く。
(define boxes '(g1 g2 g3 b z-box u-box w-box))
(define (vector-in b) `(scm2cpp-unbox ,b))
(define (some-box) (pick 'g1 'g1 'g2 'g2 'g3))
;; a statement that gives a box to another name; AT-HAND: a box beside those
;; of the top level, or #f
(define (box-moves at-hand)
  (define from (if (and at-hand (chance 0.5)) at-hand (some-box)))
  (define to (some-box))
  (choose
   [3 `(set! ,to ,from)]
   [1 `(set! ,to (if (> k 1) ,from ,(some-box)))]
   [2 (let ([other (pick 'g1 'g2 'g3)]) `(let ((t ,to)) (set! ,to ,other) (set! ,other t)))]
   [1 `(let ((t g1)) (set! g1 g2) (set! g2 g3) (set! g3 t))]
   [2 `(begin (hash-set! h ,(pick 0 1) ,from) (set! ,to (hash-ref h ,(pick 0 1))))]
   [1 `(vector-set! rows ,(pick 0 1) ,from)]
   [1 `(set! ,to (vector-ref rows ,(pick 0 1)))]
   [1 `(set! ,to (car (list ,from ,to)))]
   [2 `(set! ,to (scm2cpp-box (vector-copy ,(vector-in from))))]
   [2 0]))
(define functions
  '((define (get v j) (vector-ref v j))
    (define (put! v j e) (vector-set! v j e))
    (define (look j) (vector-ref tab j))
    (define (look-g1 j) (vector-ref (scm2cpp-unbox g1) j))
    (define (look-h j) (vector-ref (scm2cpp-unbox (hash-ref h 0)) j))
    (define (square j) (* j j))
    (define (count! j) (set! total (+ total j)) total)
    (define (so-far) total)
    (define (say j) (display j) j)
    (define (call fn j) (fn j))
    (define (call-first fn) (fn 1))
    (define (all-of fn l) (car (map fn l)))
    (define (each-of fn l) (for-each fn l) 1)))
;; the loop's body: VS the names of vectors there
(define (place) (choose [4 'i] [2 '(- i 1)] [1 '(+ i 1)] [1 (pick 0 'k)]))
(define (value vs depth)
  (define (sub) (value vs (- depth 1)))
  (choose
   [3 `(vector-ref ,(one-of vs) ,(place))]
   [2 (pick 'i 1 'k)]
   [(if (> depth 0) 3 0) `(+ ,(sub) ,(sub))]
   [1 `(get ,(one-of vs) ,(place))]
   [1 `(,(pick 'look 'look-g1 'look-h) ,(place))]
   [1 (pick '(so-far) '(square i) '(count! i) '(say i))]
   [1 (pick '(call square i) '(call count! i) '(call-first count!) '(call-first square) '(call-first say))]
   [1 `(,(pick 'all-of 'each-of) ,(pick 'square 'count! 'say) (list i 1))]
   [1 `(car (map ,(pick 'square 'square 'count! 'say) (list i)))]))
(define (step vs depth)
  (define (value* [d 1]) (value vs d))
  (choose
   [6 `(vector-set! ,(one-of vs) ,(if (chance 0.9) 'i (place)) ,(value* 2))]
   [1 `(set! ,(pick 's 's 'total) (+ ,(pick 's 'total) ,(value*)))]
   [1 `(put! ,(one-of vs) i ,(value*))]
   [(if (> depth 0) 3 0)
    (let ([w (name 'w)])
      `(let ((,w ,(pick (one-of vs) (one-of vs) `(if (> i ,(pick 'k 4)) ,(one-of vs) ,(one-of vs)) '(make-vector 20 i) `(vector-copy ,(one-of vs)))))
         ,@(if (chance 0.3) `((vector-fill! ,(pick w w (one-of vs)) i)) '())
         ,(step (list* w w vs) (- depth 1))))]))
(define (loop-over vs)
  `(do ((i 1 (+ i 1))) ((= i n)) ,@(for/list ([_ (pick 1 1 2)]) (step vs 2))))
;; FORM around the loop, which it has as HERE: names from outside, and
;; perhaps rounds whose variables take each other's vectors
(define (names-around)
  (define (outside) (pick 'x 'y 'x 'y (vector-in (some-box)) (vector-in 'b)))
  (define z
    (choose [3 `(let ((z ,(outside))) here)]
            [1 `(let ((z (if (> k 1) ,(outside) ,(outside)))) here)]
            [2 `(let ((z-box ,(pick '(hash-ref h 0) '(hash-ref h 1) '(vector-ref rows 0) (some-box)))) (let ((z (scm2cpp-unbox z-box))) here))]))
  (define (next) (pick 'p 'q 'q 'z 'x '(if (> r 0) p q)))
  (if (chance 0.5)
      (values z '(x y z z))
      (values (subst z `(do ((r 0 (+ r 1)) (p ,(pick 'x 'z) ,(next)) (q ,(pick 'y 'z) ,(next))) ((= r 3)) here)) '(p p q q x z))))
(define (subst e new) (match e ['here new] [(cons a b) (cons (subst a new) (subst b new))] [_ e]))

;; (the program . its loop)
(define (random-names)
  (define-values (around vs) (names-around))
  (define loop (loop-over vs))
  (define before (box-moves 'b))
  (define by-a-function? (chance 0.3))
  (define (argument) (vector-in (pick 'u-box 'w-box 'u-box 'w-box (some-box))))
  (define (new c) `(scm2cpp-box (numbers ,c)))
  (cons
   `(begin
      (define tab (make-vector 20 3))
      (define total 0)
      (define g1 ,(new 3)) (define g2 ,(new 5)) (define g3 ,(new 7))
      (define h (make-hash))
      (define rows (vector g2 g3))
      ,@functions
      (define (move! b k) ,before 0)
      (define (move-top! k) ,(box-moves #f) 0)
      (define (f x y b n k) (let ((s 0)) ,(if by-a-function? '(move! b k) before) ,(subst around loop) s))
      (define (main)
        (let ((u-box ,(new 2)) (w-box ,(new 4)) (k ,(pick 1 2)))
          (hash-set! h 0 ,(pick 'u-box 'g1 'g2)) (hash-set! h 1 ,(pick 'w-box 'g1 'g3))
          ,(box-moves 'u-box)
          (move-top! k)
          (f ,(argument) ,(argument) ,(pick 'u-box 'w-box (some-box)) 9 k))))
   loop))
(define (names-outcome prog loop order)
  (define printed (open-output-string))
  (define run
    (eval `(lambda (order numbers scm2cpp-box scm2cpp-unbox vector-copy)
             ,@(cdr (subst-loop prog loop (if order (reordered loop) loop)))
             (list (main) total g1 g2 g3 rows h))
          ns))
  (define result
    (parameterize ([current-output-port printed])
      (run order (lambda (c) (build-vector 20 (lambda (j) (modulo (* c (+ j 1)) 23)))) box unbox vector-copy)))
  (list result (get-output-string printed)))
(define (subst-loop e loop new)
  (cond [(eq? e loop) new] [(pair? e) (cons (subst-loop (car e) loop new) (subst-loop (cdr e) loop new))] [else e]))

;; The loops of these seeds; true if no accepted one depends on its order.
(define (check seeds)
  (define-values (accepted ran wrong) (values 0 0 0))
  ;; RUN the loop in an order, or as it stands; SAY what it is
  (define (try run say)
    (define (outcome order) (with-handlers ([exn:fail? (lambda (e) #f)]) (run order)))
    (set! accepted (+ accepted 1))
    (define expected (outcome #f))
    (when expected
      (set! ran (+ ran 1))
      (unless (for/and ([order (list reverse mixed mixed)]) (equal? (outcome order) expected))
        (set! wrong (+ wrong 1))
        (say))))
  (for ([seed seeds])
    (start-with! seed)
    (cond
      [(equal? (kind) "names")
       (match-define (cons prog loop) (random-names))
       (when (accepted-in? prog loop)
         (try (lambda (order) (names-outcome prog loop order))
              (lambda () (printf "names ~a: the order matters\n" seed) (pretty-write prog))))]
      [else
       (define loop (random-loop))
       (define same? (chance 0.25))
       (when (accepted? loop same?)
         (define sizes (list (+ 4 (random 5)) (+ 4 (random 3)) (+ 1 (random 3)))) ; n m k
         (try (lambda (order) (outcome loop order sizes same?))
              (lambda ()
                (printf "~a ~a: the order matters, n m k = ~a~a\n" (kind) seed sizes (if same? ", one array twice" ""))
                (pretty-write loop))))]))
  (printf "---- ~a: ~a loops, ~a accepted, ~a run, ~a wrong\n" (kind) (length seeds) accepted ran wrong)
  (= wrong 0))

(module+ main
  (define only-print? #f)
  (define all (hash-set kinds "names" random-names))
  (define chosen (sort (hash-keys all) string<?))
  (command-line
   #:program "random-loops.rkt"
   #:once-each
   [("--kind") k "flat, rows, grid or names; else all four" (set! chosen (list (known k all)))]
   [("--print") "write the loops and stop" (set! only-print? #t)]
   #:args seed
   (define seeds (append-map seeds-of (if (null? seed) '("1-1000") seed)))
   (define results
     (for/list ([k chosen])
       (parameterize ([kind k])
         (if only-print?
             (for ([seed seeds]) (start-with! seed) (pretty-write (if (equal? k "names") (car (random-names)) (random-loop))))
             (check seeds)))))
   (exit (if (memq #f results) 1 0))))
