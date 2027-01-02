#lang racket
;;;; Three generic improvement rules, factored out of the derivation in
;;;; rewrite-incremental.scm so they can fire anywhere, not only on the
;;;; expression that finite differencing happens to create.
;;;;
;;;; Rule 1, precompute-const: a pure fold evaluated inside a loop, whose
;;;; free variables are all either loop coordinates or untouched by the
;;;; loop, computes the same table of values on every encounter.  Hoist
;;;; it: build the table once, indexed by the coordinates it actually
;;;; uses, and replace every occurrence by a read.  The Gram matrix of
;;;; the covariance-update lasso is one instance -- the const expression
;;;; (array-sum (* (row x k) (row x j))) that finite differencing puts
;;;; into the memo update -- but nothing here knows that; the rule hoists
;;;; any const fold.
;;;;
;;;; Rule 2, table-subset-plan / apply-table-merge: two precomputed
;;;; tables where one's defining expression is an instance of the
;;;; other's at restricted indices are one table.  The classic case is
;;;; the column norms against the Gram matrix: xnorm[j] = x_j . x_j is
;;;; G[j,j], so every read of xnorm can become a diagonal read of G and
;;;; the smaller table need never be built; or, if the caller sees it, is
;;;; filled from the diagonal.  Detection is by index
;;;; substitution: a map from the big table's index variables onto the
;;;; small one's that sends one defining expression to the other.
;;;;
;;;; Rule 3, read-entries: a fold that is an entry of a table which is there
;;;; already is read from it: the squared norm x_j . x_j that a step divides
;;;; by, where G stands, is G[j,j], and no table is built for it.
;;;;
;;;; The rules are cost-gated by construction rather than by a separate
;;;; check: rules 1 and 3 only fire on expressions containing a fold, so one
;;;; O(extent) reduction per visit becomes one read; rule 2 only ever
;;;; deletes a table, or reads it from another.  Under the fixpoint driver (see the design note)
;;;; these alternate with normalization until nothing fires.

(require (only-in (file "rewrite-incremental.scm")
                  coordinates free-symbols pure? pure-heads parts-in tests-for-early axis-length)
         (only-in (file "array-terms.scm") factors same-value? one-number?)
         (only-in (file "out-of-sight.scm") written-vars binders has-value? only-a-value?)
         (only-in (file "sexp-walk.scm") walk-collect subst tree-map))

(provide precompute-const const-candidates
         table-subset-plan apply-table-merge
         read-entries has-fold?
         dead-fill-plan)

;; ---------------- rule 1: hoisting const folds ----------------

(define fold-heads '(array-sum array-dot array-reduce))

(define (has-fold? e)
  (pair? (walk-collect
          (lambda (x) (and (pair? x) (memq (car x) fold-heads)))
          e)))

;; A fold is not the only thing worth a table: an expensive scalar
;; operation re-evaluated across an outer loop trades tens of cycles
;; for one load, and caching it returns the identical bits -- no
;; reassociation is involved.  The redundancy gate still applies, so
;; a division evaluated once per table entry is left alone.
(define expensive-heads '(/ sqrt))

(define (has-expensive? e)
  (pair? (walk-collect
          (lambda (x) (and (pair? x) (memq (car x) expensive-heads)))
          e)))

;; range-for binders in nesting order, outermost first: the table's
;; axes keep the loop order so the build nest reads naturally.
(define (loop-coord-order e)
  (match e
    [`(range-for (,(? symbol? i) ,_ ...) ,body ...)
     (cons i (append-map loop-coord-order body))]
    [(? list?) (append-map loop-coord-order e)]
    [_ '()]))

;; A subexpression may be precomputed when it is a pure fold and every
;; variable in it is either a coordinate of the loop's (a table axis) or
;; a variable the loop never writes.  A let-bound scalar rebound each
;; iteration admits nothing: it is neither const nor an axis.
(define (const-admissible? e written bound coords)
  (and (pair? e) (pure? e) (or (has-fold? e) (has-expensive? e))
       (for/and ([v (free-symbols e)] #:unless (set-member? pure-heads v))
         (or (hash-has-key? coords v)
             (not (or (set-member? written v) (set-member? bound v)))))))

;; Maximal admissible subtrees: take a node whole when it qualifies,
;; descend otherwise.  Growth-by-maximality mirrors the context search
;; of the differencing pass, with const-ness in place of linearity.
;;
;; The cost gate rides along: a candidate only counts when some
;; enclosing loop is not one over its own axes, so the fold
;; really is re-evaluated across iterations the table would absorb.
;; Without it the rule re-hoists every table build it just emitted --
;; the build loop's fold has exactly its own coordinates -- and the
;; driver would never stop.
;;
;; Each has the tests with it that its table needs (tests-for-early), and is a number: in (scale (array-sum y) d),
;; with an array D, the sum may have a name and not the whole.
(define (const-candidates loop [shapes '()] [changing (seteq)] [firsts '()])
  (define written (written-vars loop))
  ;; an array that LOOP declares, a with-arrays right inside the let that binds
  ;; it, has no shape where the table would stand
  (define bound
    (for/fold ([s (binders loop)]) ([e (walk-collect pair? loop)])
      (match e [`(with-arrays ((,as . ,_) ...) . ,_) (set-union s (list->seteq as))] [_ s])))
  (define coords (coordinates loop))
  (define (redundant? e outer)
    (let ([fv (free-symbols e)])
      (ormap (lambda (o) (not (set-member? fv o))) outer)))
  (define (go e loops tested? firsts)
    (define tests
      (and (const-admissible? e written bound coords) (one-number? e shapes)
           (redundant? e (map car loops))
           (tests-for-early e loops tested? (set->list (free-symbols e)) coords shapes changing)))
    (if tests (list (cons e tests)) (append-map (lambda (p) (apply go p)) (parts-in e loops tested? firsts))))
  (remove-duplicates (go loop '() #f firsts) #:key car))

;; Hoist every candidate: scalars (no coordinate) become let bindings,
;; the rest become tables built by one loop nest per axis.  Returns #f
;; when nothing qualifies, else the rewritten block; ONLY-IF is given the
;; tests that it needs.  FIRSTS are what variables are where LOOP stands.
(define (precompute-const loop [shapes '()] [changing (seteq)] [only-if void] [firsts '()])
  (define coords (coordinates loop))
  ;; one axis per coordinate name: emitted code reuses binder symbols
  ;; across sibling loops, and a duplicated axis would square or cube
  ;; the table while only its diagonal is ever touched
  (define order (remove-duplicates (loop-coord-order loop)))
  (define found (const-candidates loop shapes changing firsts))
  (define cands (map car found))
  (define (axes-of c)
    (filter (lambda (i) (set-member? (free-symbols c) i)) order))
  (only-if (append-map cdr found))
  (and (pair? cands)
       (let* ([infos (for/list ([c cands])
                       (let ([axes (axes-of c)])
                         (list c (gensym 'pc) axes
                               (for/list ([i axes]) (hash-ref coords i)))))]
              [scalars (filter (lambda (i) (null? (caddr i))) infos)]
              [tables  (filter (lambda (i) (pair? (caddr i))) infos)]
              [loop2
               (for/fold ([e loop]) ([i infos])
                 (match-define (list c t axes _) i)
                 (subst c (if (null? axes) t `(array-ref ,t ,@axes)) e))]
              [builds
               (for/list ([i tables])
                 (match-define (list c t axes exts) i)
                 ;; the build binders reuse the coordinate names, so the
                 ;; candidate expression needs no substitution at all
                 (for/fold ([body `(array-set! ,t ,@axes ,c)])
                           ([a (reverse axes)] [x (reverse exts)])
                   `(range-for (,a ,x) ,body)))]
              [body (if (null? tables)
                        `(,loop2)
                        `((with-arrays
                           ,(for/list ([i tables])
                              (list (cadr i) (cadddr i)))
                           ,@builds
                           ,loop2
                           ,@(if (has-value? loop2) '() '(0)))))])
         `(let (,@(for/list ([i scalars]) (list (cadr i) (car i)))
                ,@(for/list ([i tables])
                    (match-define (list _ t _ exts) i)
                    `(,t (make-vector (* ,@exts) 0.0))))
            ,@body))))

;; ---------------- rule 2: merging subset tables ----------------

;; defs: one entry per precomputed table, (name (index ...) (extent ...)
;; expr), the expression written in the entry's own index variables.

(define (index-maps big-idx small-idx)
  (if (null? big-idx)
      '(())
      (for*/list ([m (index-maps (cdr big-idx) small-idx)]
                  [s small-idx])
        (cons (cons (car big-idx) s) m))))

;; For each table whose definition is an instance of a larger table's
;; definition at restricted indices, the plan records which table
;; absorbs it and by which index map.  (xnorm (j) (p) x_j.x_j) against
;; (g (k1 k2) (p p) x_k1.x_k2) yields ((xnorm g ((k1 . j) (k2 . j)))).
;; An axis of the larger one goes as far as the index that is read there.  A table
;; that is the transpose of another is not in it: it has been made to be read along its rows.
;; Of several that have it, it is the one with the most axes: the norms, and a copy of them, are both the Gram's.
;;[ja] ほかの表の転置になっている表は併合しない。行に沿って(メモリの並びの順に)読むために作ったものだから。
;;[ja] 含む表がいくつもあれば、軸のいちばん多いものにする。ノルムも、その写しも、グラム行列の対角である。
(define (table-subset-plan defs)
  (define by-rank (sort defs > #:key (lambda (d) (length (cadr d)))))
  (define absorbed
    (filter values
            (for/list ([small defs])
              (match-define (list sn sidx sexts sexpr) small)
              (for/or ([big by-rank])
                (match-define (list bn bidx bexts bexpr) big)
                (and (not (eq? sn bn))
                     (>= (length bidx) (length sidx))
                     (for/or ([sig (index-maps bidx sidx)])
                       (and (for/and ([s sidx]) (memq s (map cdr sig)))
                            (or (< (length sidx) (length bidx)) (equal? (map cdr sig) sidx))
                            (for/and ([p sig] [n bexts]) (equal? n (list-ref sexts (index-of sidx (cdr p)))))
                            (same-value? sexpr
                                         (for/fold ([e bexpr]) ([p sig])
                                           (subst (car p) (cdr p) e)))
                            (list sn bn sig))))))))
  ;; a table that absorbs another may not itself be merged away: the
  ;; read rewrite targets it by name.  Of two that are the same either may go, and who
  ;; merges them takes the one that it can.
  (define (same? m) (for/or ([m2 absorbed]) (and (eq? (car m2) (cadr m)) (eq? (cadr m2) (car m)))))
  (let ([bigs (map cadr absorbed)])
    (filter (lambda (m) (or (not (memq (car m) bigs)) (same? m))) absorbed)))

;; Rewrite every read of a merged table into the read of its absorber:
;; the index map, inverted positionally, says which of the small read's
;; index expressions feeds each axis of the big table.
(define (apply-table-merge e plan defs)
  (for/fold ([e e]) ([m plan])
    (match-define (list sn bn sig) m)
    (define sidx (cadr (assq sn defs)))
    (define bidx (cadr (assq bn defs)))
    (tree-map
     (lambda (x)
       (match x
         [`(,(or 'vector-ref 'array-ref) ,(== sn) ,as ...)
          #:when (= (length as) (length sidx))
          `(array-ref ,bn
                      ,@(for/list ([b bidx])
                          (list-ref as (index-of sidx (cdr (assq b sig))))))]
         [_ x]))
     e)))

;; ---------------- rule: an entry of a table that is there ----------------

;; E with each fold in it that the table T has, T = ELEM for all its indices IS, read from that: the norm of a row
;; is on the diagonal of the Gram matrix, whatever number the row has.  An index of T is the number of a row, or a
;; column, as long as the axis of T, so the one that is asked for is in T, too.
;;[ja] 式 e の中の総和のうち、表 t の要素になっているものを、表から読む。行の 2 乗和は、その行の番号がどう決まったものでも、グラム行列の
;;[ja] 対角要素である。t の添字は、t の軸と同じ長さの軸に沿って行や列を選ぶものに限るので、読む添字も t の中にある。
(define (read-entries e def shapes)
  (match-define (list t is ns elem) def)
  ;; the indices for which P is E, with those that are known; what is multiplied, or added, may stand in any order
  (define (indices p e known)
    (match* (p e)
      [((? (lambda (p) (memq p is))) _) (match (assq p known) [(cons _ found) (and (equal? found e) known)] [_ (cons (cons p e) known)])]
      [((list (or '* '/ 'scale) _ ...) (list (or '* '/ 'scale) _ ...))
       (match-define (list (cons over under) (cons over2 under2)) (map factors (list p e)))
       (let ([half (paired over over2 known)]) (and half (paired under under2 half)))]
      [((list '+ ps ...) (list '+ es ...)) (paired ps es known)]
      [((cons a b) (cons c d)) (let ([half (indices a c known)]) (and half (indices b d half)))]
      [(_ _) (and (equal? p e) known)]))
  ;; .. for which each of PS is another one of ES
  (define (paired ps es known)
    (match ps
      ['() (and (null? es) known)]
      [(cons p ps) (for/or ([e es]) (let ([half (indices p e known)]) (and half (paired ps (remq e es) half))))]))
  (define (read e)
    (define found (and (pair? e) (eq? (car e) (car elem)) (only-a-value? e) (indices elem e '())))
    (if found `(array-ref ,t ,@(for/list ([i is]) (cdr (assq i found)))) e))
  (if (and (pair? elem) (memq (car elem) fold-heads) (andmap (lambda (i n) (equal? (axis-length i elem shapes) n)) is ns))
      (tree-map read e)
      e))

;; ---------------- rule: dropping dead fills ----------------

;; A fill statement for a: a pure loop nest whose single statement
;; writes a, in the two shapes the layer's fills take.  Purity
;; matters: a fill whose element expression carries a side effect is
;; not removable however unread its target is.
(define (fill-stmt-for? s a)
  (let loop ([s s] [depth 0])
    (match s
      [`(range-for (,_ ,_) ,inner) (loop inner (add1 depth))]
      [`(,(or 'vector-set! 'array-set!) ,(? symbol? x) ,r ...)
       (and (> depth 0) (eq? x a) (andmap pure? r))]
      [_ #f])))

;; Arrays every occurrence of which sits inside one of their own pure
;; fill statements: nothing reads what the fill wrote, so the fill
;; was the array's only effect and can go.  Dropping one fill can
;; orphan the arrays it read, so callers re-plan until nothing dies
;; -- the driver's rounds do exactly that.  live-out names are
;; observable after the statement list -- outputs -- and are never
;; candidates: their fills ARE the effect.
(define (dead-fill-plan stmts live-out)
  ;; a binder position is not a read: the array's name in a let
  ;; binding or a with-arrays declaration says where it lives, not
  ;; that anyone looks at it.  Initializer and extent expressions are
  ;; still walked.
  (define (occurs-outside? a)
    (let go ([e stmts])
      (cond [(fill-stmt-for? e a) #f]
            [(eq? e a) #t]
            [(and (pair? e) (memq (car e) '(let with-arrays))
                  (pair? (cdr e)) (list? (cadr e))
                  (andmap pair? (cadr e)))
             (or (for/or ([b (cadr e)]) (go (cdr b)))
                 (go (cddr e)))]
            [(pair? e) (or (go (car e)) (go (cdr e)))]
            [else #f])))
  (define targets
    (remove-duplicates
     (filter values
             (for/list ([s (walk-collect pair? stmts)])
               (match s
                 [`(,(or 'vector-set! 'array-set!) ,(? symbol? x) ,_ ...) x]
                 [_ #f])))))
  (filter (lambda (a)
            (and (not (memq a live-out))
                 (for/or ([s (walk-collect pair? stmts)])
                   (fill-stmt-for? s a))
                 (not (occurs-outside? a))))
          targets))
