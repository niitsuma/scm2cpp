#lang racket
;;;; Loop raising: the front door of the driver.  Everything after the
;;;; differencing pass speaks the array algebra -- array-dec!,
;;;; array-sum, row -- but a kernel a person writes in plain Scheme
;;;; says do, vector-set! and flat indices.  This pass lifts the plain
;;;; text into the algebra, so the derivation no longer requires its
;;;; input to have been written in the layer.
;;;;
;;;; Every rule is the inverse of an expansion the layer's macros
;;;; perform, applied only where the expansion is exactly what stands
;;;; there, so raising is value-identical bit for bit: the raised
;;;; forms expand back to the same loops in the same order.  The one
;;;; place that needs care is the accumulator seed -- a fold seeded
;;;; with the same 0.0 the accumulator started from IS the original
;;;; sum, so the binding takes the fold directly and no 0.0 + x is
;;;; ever introduced.
;;;;
;;;;   R1  a counting do becomes range-for;
;;;;   R2  a flat index w*N + i, in any order, becomes a two-axis
;;;;       access, licensed by the declared dims;
;;;;   R3  an accumulation loop (acc + term, or acc - term) becomes a
;;;;       fold of the element view;
;;;;   R4  a self-update loop becomes array-inc!/array-dec! of it, or
;;;;       row-inc!/row-dec! when it walks one row of a declared matrix,
;;;;       col-inc!/col-dec! when it walks one column;
;;;;       a *= or /= loop becomes array-mul!/array-div!, whose operand
;;;;       may be a plain scalar as well as a vector expression;
;;;;   R5  an accumulator initialized to zero and bumped once folds
;;;;       into its own binding;
;;;;   R6  a binding read exactly once disappears into the fill around
;;;;       it;
;;;;   R7  a slice spanning a vector's whole declared extent is the
;;;;       vector, licensed by the extents table;
;;;;   R8  a for/sum over a window -- (in-vector V lo hi), or (in-range
;;;;       a b) reading V at the counter plus or minus an offset --
;;;;       becomes array-sum of the slice it covers.  Read downwards
;;;;       (offset minus the counter) the order of the additions
;;;;       changes: rounding-level for doubles, here and in a sum
;;;;       that counts down; the other rules are bit for bit.  A sum
;;;;       from 0 to an end of any element is an array-sum, too;
;;;;   R9  a let that gives back its one variable is that value;
;;;;   R10 a loop of several assignments is a loop for each, where all of
;;;;       these are raised and none asks for what another changes.
;;;;
;;;; Rules apply bottom-up to a fixpoint; one driver firing raises
;;;; everything there is to raise.

(require (only-in (file "rewrite-incremental.scm") pure?)
         (only-in (file "out-of-sight.scm") names-written binders only-a-value?)
         (only-in (file "sexp-walk.scm")
                  walk-collect subst tree-map plus minus unit-offset)
         (only-in (file "rewrite-normalize.scm") elem->vexpr))

(provide raise-loops range-fors
         ;; for one-spelling.scm
         by-themselves?)

(define (occurrences e v)
  (length (walk-collect (lambda (x) (eq? x v)) e)))

;; the slice V[S*K + D] covers as K runs over [LO, HI)
(define (window-slice v ix k lo hi)
  (match (unit-offset ix k)
    [(cons 1 d) `(slice ,v ,(plus lo d) ,(plus hi d))]
    [(cons -1 d) `(slice ,v ,(plus (minus d hi) 1) ,(plus (minus d lo) 1))]
    [_ #f]))

;; ---- R10: assignments that do not need each other ----

;; What a statement of a loop over I gives a value to: a variable (X), or the element of an array
;; that is the round's own, (A INDEX ..); and what it is given.  Else #f.
;;[ja] ループの文が値を入れるもの: 変数 (x) か、その回だけが触る要素 (a 添字 ..)。と、入れる値。
(define (target-of s i)
  (match s
    [`(set! ,(? symbol? x) ,v) (cons (list x) v)]
    [`(,(or 'vector-set! 'array-set!) ,(? symbol? a) ,is ... ,v)
     (and (memq i is) (zero? (occurrences (remq i is) i)) (cons (cons a is) v))]
    [_ #f]))
;; Does E ask for X but by reading the element (X INDEX ..)?
(define (asks-otherwise? e to)
  (match-define (cons x is) to)
  (let walk ([e e])
    (match e
      [(== x eq?) #t]
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'array-ref) ,(== x eq?) ,js ...) #:when (and (pair? is) (equal? js is)) #f]
      [(? pair?) (or (walk (car e)) (walk (cdr e)))]
      [_ #f])))
;; May the statements SS of a loop over I be done for every I first, one after another, and in any
;; order of the I?  Each gives a value to something of its own, an element, or a sum, and no other
;; one asks for that, but for an element that the same round has given its value or is going to.
;;[ja] ループの文を 1 つずつ別のループにし、どの順に回ってもよいか。各文が書くのは、その回だけの要素か、足し込む和で、
;;[ja] ほかの文がそれを使うのは、同じ回の同じ要素を読むときだけ。
(define (by-themselves? ss i)
  (define targets (map (lambda (s) (target-of s i)) ss))
  (and (andmap values targets)
       (not (check-duplicates (map caar targets)))
       (for/and ([t targets] [s ss])
         (match-define (cons to v) t)
         (and (pure? v)
              (if (null? (cdr to))
                  (match v
                    [(or `(+ ,(== (car to) eq?) ,d) `(+ ,d ,(== (car to) eq?)) `(- ,(== (car to) eq?) ,d)) (zero? (occurrences d (car to)))]
                    [_ #f])
                  (not (asks-otherwise? v to)))
              (for/and ([other ss] #:unless (eq? other s))
                (not (match other
                       [`(,_ ,_ ,is ... ,w) (or (asks-otherwise? w to) (ormap (lambda (x) (asks-otherwise? x to)) is))])))))))

;; ---- R2: a flat index ----

;; IX as W*N + R, (W R), of a place in an array whose rows have N elements; #f if it is not
;; written as the sum of such products and what is the place in the row.
;;[ja] 平坦な添字を W*N + R に分ける。積と、行の中の位置との和として書かれていなければ #f。
(define (row-and-rest ix N)
  (define (factors e) (match e [`(* ,es ...) (append-map factors es)] [_ (list e)]))
  (define ns (factors N))
  ;; what is left of the factors FS without those of N, none of which has to be the last
  (define (others fs)
    (define left (for/fold ([fs (reverse fs)]) ([n ns]) (and fs (member n fs) (remove n fs))))
    (and (pair? left) (match left [(list f) f] [_ `(* ,@(reverse left))])))
  (define (rows? e) (match e [`(* ,_ ...) (and (others (factors e)) #t)] [`(,(or '+ '-) ,es ...) (ormap rows? es)] [_ #f]))
  (define (parts e)
    (match e
      [(? (lambda (e) (not (rows? e)))) (list 0 e)]
      [`(* ,_ ...) (list (others (factors e)) 0)]
      [`(+ ,es ...) (for/fold ([sum '(0 0)]) ([p (map parts es)]) (and sum p (map plus sum p)))]
      [`(- ,a ,b) #:when (not (rows? b)) (match (parts a) [(list w r) (list w (minus r b))] [_ #f])]
      [_ #f]))
  (match (match ix [`(* . ,_) #f] [_ (parts ix)])
    [(list w r) (and (not (equal? w 0)) (not (match r [(? number?) (< r 0)] [`(- 0 ,_) #t] [_ #f])) (list w r))]
    [_ #f]))

;; ---- the rules ----

;; (an end that moves with the index is none that a range-for could have)
(define (counting-do? e)
  (match e [`(do ((,(? symbol? i) 0 (+ ,i2 1))) ((= ,i3 ,N)) ,_ ...) (and (eq? i i2) (eq? i i3) (not (memq i (flatten N))))] [_ #f]))
(define (range-for-of e) (match e [`(do ((,i . ,_)) ((= ,_ ,N)) ,body ...) `(range-for (,i ,N) ,@body)]))
;; E with R1 alone: the loops as the algebra has them
(define (range-fors e) (tree-map (lambda (e) (if (counting-do? e) (range-for-of e) e)) e))

(define (raise-step e dims base-exts)
  ;; the trailing and the leading extent of a declared array of rank
  ;; two or more: the width of a row, the height of a column
  (define (row-width a)
    (cond [(assq a dims)
           => (lambda (d) (and (<= 2 (length (cadr d))) (last (cadr d))))]
          [else #f]))
  (define (col-height a)
    (cond [(assq a dims)
           => (lambda (d) (and (<= 2 (length (cadr d))) (car (cadr d))))]
          [else #f]))
  (define (rank a)
    (cond [(assq a dims) => (lambda (d) (length (cadr d)))] [else #f]))
  ;; R2 at rank three and up: once the trailing axis is split off, the
  ;; composite index that is left, w*D + i, splits against the next
  ;; axis in -- D is the extent of axis (rank - 1 - REST), REST the number of
  ;; indices behind it -- until every axis has its own index
  (define (next-axis a ix rest)
    (let ([r (rank a)])
      (and r (< (+ rest 1) r)
           (row-and-rest ix (list-ref (cadr (assq a dims)) (- r 1 rest))))))
  (match e
    ;; R1: the counting do
    [(? counting-do?) (range-for-of e)]
    ;; R2: flat indices
    [`(vector-ref ,(? symbol? a) ,(? pair? ix))
     #:when (and (row-width a) (row-and-rest ix (row-width a)))
     `(array-ref ,a ,@(row-and-rest ix (row-width a)))]
    [`(vector-set! ,(? symbol? a) ,(? pair? ix) ,v)
     #:when (and (row-width a) (row-and-rest ix (row-width a)))
     `(array-set! ,a ,@(row-and-rest ix (row-width a)) ,v)]
    [`(array-ref ,(? symbol? a) ,(? pair? ix) ,rest ...)
     #:when (next-axis a ix (length rest))
     `(array-ref ,a ,@(next-axis a ix (length rest)) ,@rest)]
    [`(array-set! ,(? symbol? a) ,(? pair? ix) ,rest ... ,val)
     #:when (next-axis a ix (length rest))
     `(array-set! ,a ,@(next-axis a ix (length rest)) ,@rest ,val)]
    ;; R10: a loop of several assignments
    [`(range-for (,(? symbol? i) ,N) ,ss ..2)
     #:when (by-themselves? ss i)
     (define loops (for/list ([s ss]) `(range-for (,i ,N) ,s)))
     (define raised (map (lambda (l) (raise-step l dims base-exts)) loops))
     (if (ormap equal? raised loops) e `(begin ,@raised))]
    ;; R3: accumulation
    ;; acc - term accumulates the other way: acc - (array-sum view)
    [`(range-for (,(? symbol? i) ,N)
        (set! ,(? symbol? acc) ,rhs))
     #:when (match rhs
              [`(+ ,a ,b) (or (eq? a acc) (eq? b acc))]
              [`(- ,a ,_) (eq? a acc)]
              [_ #f])
     (let*-values ([(op term) (match rhs
                                [`(+ ,a ,b) (values '+ (if (eq? a acc) b a))]
                                [`(- ,_ ,b) (values '- b)])]
                   ;; the end of the loop, too, is evaluated each time round
                   [(v) (and (zero? (occurrences (list term N) acc))
                             (elem->vexpr term i N dims))])
       (if v `(set! ,acc (,op ,acc (array-sum ,v))) e))]
    ;; R4: self-update
    [`(range-for (,(? symbol? i) ,N)
        (vector-set! ,(? symbol? a) ,i2 ,rhs))
     #:when (eq? i i2)
     (let-values
         ([(op term)
           (match rhs
             [`(- (vector-ref ,a2 ,i3) ,t)
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-dec! t)]
             [`(+ (vector-ref ,a2 ,i3) ,t)
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-inc! t)]
             [`(+ ,t (vector-ref ,a2 ,i3))
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-inc! t)]
             [`(* (vector-ref ,a2 ,i3) ,t)
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-mul! t)]
             [`(* ,t (vector-ref ,a2 ,i3))
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-mul! t)]
             [`(/ (vector-ref ,a2 ,i3) ,t)
              #:when (and (eq? a2 a) (eq? i3 i))
              (values 'array-div! t)]
             [_ (values #f #f)])])
       (cond
         ;; (a matrix that is gone through by one index is no vector)
         [(not (and op (not (rank a)) (zero? (occurrences (list term N) a)))) e]
         ;; *= and /= by a loop-invariant scalar: the expansion takes
         ;; the scalar itself, so no vector view is needed, and has a
         ;; loop over the whole of A
         [(and (memq op '(array-mul! array-div!))
               (zero? (occurrences term i)) (only-a-value? term))
          (if (equal? (assq a base-exts) (cons a N)) `(,op ,a ,term) e)]
         [else
          (let ([v (elem->vexpr term i N dims)])
            (if v `(,op ,a ,v) e))]))]
    ;; R4, the row shape: a[ts..,i] <- a[ts..,i] -+ term along the
    ;; trailing axis, the other indices fixed, once R2 has read the
    ;; flat index as axes: a row of a matrix, a fiber of a tensor
    [`(range-for (,(? symbol? i) ,N)
        (array-set! ,(? symbol? a) ,ts ... ,i2 ,rhs))
     #:when (and (eq? i i2) (pair? ts) (not (memq i ts))
                 (equal? (row-width a) N) (equal? (rank a) (+ 1 (length ts))))
     (let-values
         ([(op term)
           (match rhs
             [`(- (array-ref ,a2 ,ts2 ... ,i3) ,u)
              #:when (and (eq? a2 a) (equal? ts2 ts) (eq? i3 i))
              (values 'row-dec! u)]
             [`(+ (array-ref ,a2 ,ts2 ... ,i3) ,u)
              #:when (and (eq? a2 a) (equal? ts2 ts) (eq? i3 i))
              (values 'row-inc! u)]
             [`(+ ,u (array-ref ,a2 ,ts2 ... ,i3))
              #:when (and (eq? a2 a) (equal? ts2 ts) (eq? i3 i))
              (values 'row-inc! u)]
             [_ (values #f #f)])])
       (if (and op (zero? (occurrences (list term N) a)))
           (let ([v (elem->vexpr term i N dims)])
             (if v `(,op ,a ,@ts ,v) e))
           e))]
    ;; R4, the column shape: a[i,ts..] <- a[i,ts..] -+ term down the
    ;; leading axis over the declared height, the other indices fixed
    [`(range-for (,(? symbol? i) ,N)
        (array-set! ,(? symbol? a) ,i2 ,ts ... ,rhs))
     #:when (and (eq? i i2) (pair? ts) (not (memq i ts))
                 (equal? (col-height a) N) (equal? (rank a) (+ 1 (length ts))))
     (let-values
         ([(op term)
           (match rhs
             [`(- (array-ref ,a2 ,i3 ,ts2 ...) ,u)
              #:when (and (eq? a2 a) (eq? i3 i) (equal? ts2 ts))
              (values 'col-dec! u)]
             [`(+ (array-ref ,a2 ,i3 ,ts2 ...) ,u)
              #:when (and (eq? a2 a) (eq? i3 i) (equal? ts2 ts))
              (values 'col-inc! u)]
             [`(+ ,u (array-ref ,a2 ,i3 ,ts2 ...))
              #:when (and (eq? a2 a) (eq? i3 i) (equal? ts2 ts))
              (values 'col-inc! u)]
             [_ (values #f #f)])])
       (if (and op (zero? (occurrences (list term N) a)))
           (let ([v (elem->vexpr term i N dims)])
             (if v `(,op ,a ,@ts ,v) e))
           e))]
    ;; R5: the accumulator folds into its binding.  The seed must be
    ;; the fold's own zero and the folded value must not read any
    ;; sibling binder -- let binds in parallel -- nor what the value of
    ;; one writes.
    [`(let ,binds (set! ,(? symbol? acc) (+ ,acc2 ,S)) ,body ...)
     #:when (and (eq? acc acc2)
                 (assq acc binds)
                 (member (cadr (assq acc binds)) '(0.0 0))
                 (pure? S)
                 (zero? (occurrences S acc))
                 (for/and ([b binds])
                   (zero? (occurrences S (car b))))
                 (for/and ([x (names-written (map cadr binds))])
                   (zero? (occurrences S x))))
     `(let ,(for/list ([b binds])
              (if (eq? (car b) acc) (list acc S) b))
        ,@body)]
    ;; R6: a binding the fill reads once
    [`(let ((,(? symbol? v) ,E))
        (,(and setter (or 'vector-set! 'array-set!)) ,a ,r ...))
     #:when (and (pure? E)
                 (= 1 (occurrences (cons setter r) v))
                 ;; binder name plus that one read and nothing else
                 (= 2 (occurrences e v))
                 ;; E is read later then, and nothing beside it changes it,
                 ;; or has a variable of its own by a name in it
                 (for/and ([x (set-union (names-written r) (binders r))]) (zero? (occurrences E x))))
     `(,setter ,a ,@(map (lambda (x) (subst v E x)) r))]
    ;; R9: a let for its value
    [`(let ((,(? symbol? v) ,E)) ,v2) #:when (eq? v v2) E]
    ;; R8: a for/sum over a window
    [`(for/sum ((,(? symbol? x) (in-vector ,(? symbol? v) ,lo ,hi))) ,x2)
     #:when (and (eq? x x2) (zero? (occurrences (list lo hi) x)))
     `(array-sum (slice ,v ,lo ,hi))]
    [`(for/sum ((,(? symbol? k) (in-range ,bs ...))) (,(or 'vector-ref 'array-ref) ,(? symbol? v) ,ix))
     #:when (and (<= 1 (length bs) 2) (zero? (occurrences bs k)) (not (eq? v k)) (only-a-value? ix))
     (let* ([lo (if (= (length bs) 2) (car bs) 0)]
            [hi (last bs)]
            [sl (window-slice v ix k lo hi)])
       (if sl `(array-sum ,sl) e))]
    ;; ... and a sum from 0 of any element
    [(or `(for/sum ((,(? symbol? k) ,(or `(in-range ,n) `(in-range 0 ,n)))) ,t) `(range-sum (,(? symbol? k) ,n) ,t))
     #:when (zero? (occurrences n k))
     (define v (elem->vexpr t k n dims))
     (if v `(array-sum ,v) e)]
    ;; R7: the whole-extent slice
    [`(slice ,(? symbol? a) 0 (+ 0 ,N))
     #:when (cond [(assq a base-exts) => (lambda (b) (equal? (cdr b) N))]
                  [else #f])
     a]
    [_ e]))

;; Everything raisable, raised: iterate the rules to a fixpoint and
;; report #f when nothing moved, so the driver's firing is exactly
;; "the program was not yet in the algebra".
(define (raise-loops stmts dims base-exts)
  (let loop ([s stmts] [fuel 50])
    (let ([s2 (tree-map (lambda (e) (raise-step e dims base-exts)) s)])
      (cond [(equal? s2 s) (and (not (equal? s stmts)) s)]
            [(zero? fuel) s2]
            [else (loop s2 (sub1 fuel))]))))
