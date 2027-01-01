#lang racket
;;;; Finite differencing over the array algebra: derive the covariance
;;;; update instead of pattern-matching for it.
;;;;
;;;; The first version of this module recognised one fixed read shape,
;;;; (array-sum (* (row X k) v)). This one derives the shape: starting
;;;; from each occurrence of the scratch vector v, the enclosing
;;;; expression is GROWN outward for as long as three conditions hold,
;;;; and the maximal admissible block is the context to memoise.
;;;;
;;;;   pure       the block performs no writes;
;;;;   linear     the block has degree exactly one in v, so it commutes
;;;;              with an affine update: C[v - d*u] = C[v] - d*C[u];
;;;;   invariant  every other free variable is either untouched by the
;;;;              sweep, or is one loop coordinate -- which becomes the
;;;;              memo's index.
;;;;
;;;; Growth stops by itself exactly where it should. It cannot swallow
;;;; (* old (vector-ref xnorm j)) because old is rebound every
;;;; iteration; it refuses (array-sum (* v v)) because the degree is
;;;; two, and (+ (vector-ref w j) (array-sum (* (row x j) v))) because
;;;; that is a sum with a term of degree none; it happily passes through
;;;; an invariant coefficient, so (* 0.5 (array-sum (* (row x j) v)))
;;;; memoises whole. Nothing here matches for a dot product -- the dot is
;;;; just what growth finds in the lasso kernel.
;;;;
;;;; Contexts are then grouped into families by replacing their one
;;;; coordinate and their reading of v with holes; each family gets its
;;;; own memo vector c, initialised from the context itself, read where the
;;;; context stood, and maintained through each update by the
;;;; pushed-through kernel C_k[u_j] -- which is v-free, hoists out of the
;;;; sweeps, and for the lasso context IS the Gram matrix. v is restored
;;;; once at the end from its total movement -- the update coefficients
;;;; summed per direction as the sweep goes (not the coefficients' change,
;;;; which equals it only when the update is by bnew - old exactly; the
;;;; SVM's is (anew - old) y_i) -- and under a scratch verdict from the
;;;; liveness pass the caller may drop that one loop.

(require (only-in (file "sexp-walk.scm") walk-collect subst exchange)
         (only-in (file "out-of-sight.scm") written-vars binders has-value?))
(provide incrementalize degree
         ;; analysis helpers, shared with rewrite-precompute.scm
         coordinates free-symbols pure? pure-heads may-not-run? tests-for-early)

;; ---------------- facts about the sweep ----------------

(define (free-symbols e)
  (for/fold ([s (seteq)])
            ([x (walk-collect symbol? e)])
    (set-add s x)))

;; The coordinates of the loops in E, NAME -> EXTENT: the names that range-fors
;; bind, all of them over one extent, and that stand for nothing else in E.
;; Only these may index a memo or a table.  A let-bound scalar like old is
;; rebound every iteration and can index nothing; and as the rules go by name,
;; not by scope, a name that a let binds somewhere as well -- (let ((i
;; (vector-ref index s))) ..) beside a (range-for (i active) ..) -- is no
;; coordinate either, nor is one that is a variable from outside elsewhere in E.
;; A table is there before E is, so its size may not be what E writes or binds.
;;[ja] E のループの座標。range-for だけが、どれも同じ範囲で束縛し、E の中でほかの意味を持たない名前と、その範囲。
;;[ja] メモや表の添字にできるのはこれだけである。規則はスコープでなく名前で判断するので、よそで let も束縛する名前や、
;;[ja] よそで外の変数を指す名前は座標としない。表は E より前に作るので、大きさが E の書く変数や E の中のループの
;;[ja] 変数で決まるものも除く。
(define (coordinates e)
  (define others (binders e '(range-for)))
  (define changing (set-union (written-vars e) (binders e)))
  (define bounds
    (for/fold ([h (hasheq)]) ([x (walk-collect pair? e)])
      (match x
        [`(range-for (,(? symbol? i) ,ns ...) ,_ ...) (hash-update h i (lambda (l) (cons ns l)) '())]
        [_ h])))
  (for*/hasheq ([(i l) bounds]
                [ns (in-value (remove-duplicates l))]
                #:when (and (= 1 (length ns)) (= 1 (length (car ns))) (still? (caar ns) changing)
                            (not (set-member? others i)) (not (outside-its-loops? i e))))
    (values i (caar ns))))
(define (outside-its-loops? i e)
  (match e
    [(== i eq?) #t]
    [`(quote ,_) #f]
    [`(range-for (,(== i eq?) ,ns ...) ,_ ...) (outside-its-loops? i ns)]
    [(cons a b) (or (outside-its-loops? i a) (outside-its-loops? i b))]
    [_ #f]))
(define (still? e changing) (set-empty? (set-intersect (free-symbols e) changing)))

;; ---------------- the three conditions ----------------

(define pure-heads
  (seteq '+ '- '* '/ 'vector-ref 'array-ref 'array-sum 'array-dot
         'array-reduce 'sub 'slice
         'row 'col 'scale 'range-sum 'min 'max 'abs 'sqrt))

(define (pure? e)
  (cond [(or (symbol? e) (number? e)) #t]
        [(pair? e) (and (symbol? (car e))
                        (set-member? pure-heads (car e))
                        (andmap pure? (cdr e)))]
        [else #f]))

;; What stands in a loop may never be evaluated: a loop may have no round at
;; all, and a test, (> j 0) before (vector-ref w (- j 1)), may say no.  A memo or
;; a table is made of it before the loops, for every value of the coordinates, and
;; what it reads has to be there then.  It is if the declared SHAPES say so of
;; each index, or if the original reads it as well: with no test before E, and
;; a first round of the loops around it, LOOPS, ((I BOUND ..) ..), but those
;; over its own coordinates AXES.  So these are the tests to ask before E is
;; evaluated early: none, or some, or #f if it cannot be.  CHANGING are the names
;; that mean nothing, or something else, at the start of the function.
;;[ja] ループの中の式は、一度も計算されないかもしれない(ループが 0 回のときや、(vector-ref w (- j 1)) の前の (> j 0) が
;;[ja] 成り立たないとき)。メモや表は、ループの前に、座標のすべての値について作るので、そこで読む要素が配列の中に
;;[ja] なければならない。宣言された形からどの添字もそう言えるか、元のプログラムも同じ要素を読む(条件の下になく、
;;[ja] まわりのループがどれも 1 回は動く)ときがそうである。その「1 回は動く」を関数の先頭で調べる条件の列を返す。
;;[ja] 条件が要らなければ空、早く計算してはいけなければ #f。
(define (tests-for-early e loops tested? axes coords shapes changing)
  (define tests
    (remove-duplicates
     (for/list ([l (reverse loops)] #:unless (memq (car l) axes))
       (match (cdr l) [(list n) `(< 0 ,n)] [(list lo hi) `(< ,lo ,hi)]))))
  (cond [(read-inside? e coords shapes) '()]
        [(and (not tested?) (andmap (lambda (t) (still? t changing)) tests))
         (filter (lambda (t) (match t [`(< 0 ,(? number? n)) (<= n 0)] [_ #t])) tests)]
        [else #f]))
(define (read-inside? e coords shapes)
  (define (along? is ns)
    (and (= (length is) (length ns))
         (andmap (lambda (i n) (and (symbol? i) (equal? n (hash-ref coords i #f)))) is ns)))
  (define (shape a) (match (assq a shapes) [(list _ ns) ns] [_ #f]))
  (for/and ([x (walk-collect pair? e)])
    (match x
      [`(,(or 'vector-ref 'array-ref) ,(app shape ns) ,is ...) (and ns (along? is ns))]
      [`(row ,(app shape ns) ,is ...) (and ns (along? is (drop-right ns 1)))]
      [`(col ,(app shape ns) ,is ...) (and ns (along? is (cdr ns)))]
      [`(,(or 'slice 'sub) ,_ ...) #f]
      [_ #t])))
;; May the parts of the form E not be evaluated when it is?  (A range-for has
;; bounds to ask about.)
(define (may-not-run? e)
  (match e
    [`(let ,(? symbol?) ,_ ...) #t]
    [(cons h _) (and (memq h '(if cond when unless and or case do lambda delay cons-stream define
                                for for* for/sum for/fold for/list for/vector range-sum range-fold)) #t)]
    [_ #f]))

;; Degree of E in V: 0, 1, or 'nl. The terms of a sum must have one; a
;; product may carry at most one degree-one factor; scale demands a scalar left.
(define (degree e v)
  (cond
    [(eq? e v) 1]
    [(symbol? e) 0]
    [(number? e) 0]
    [(pair? e)
     (match e
       ;; w + v is a line, but not through 0: C[v - d*u] would take d*w off, too
       [`(,(or '+ '-) ,es ...)
        (match (remove-duplicates (for/list ([x es] #:unless (and (number? x) (zero? x))) (degree x v)))
          [(list d) d]
          ['() 0]
          [_ 'nl])]
       [`(* ,es ...)
        (let ([ds (map (lambda (x) (degree x v)) es)])
          (cond [(ormap (lambda (d) (eq? d 'nl)) ds) 'nl]
                [(> (length (filter (lambda (d) (= d 1)) ds)) 1) 'nl]
                [(ormap (lambda (d) (= d 1)) ds) 1]
                [else 0]))]
       ;; scale is a product: linear when at most one side carries the
       ;; degree, whichever side that is -- a v-dependent scalar times a
       ;; constant vector is as linear as the mirror case
       [`(scale ,c ,u)
        (degree `(* ,c ,u) v)]
       [`(,(or 'array-sum 'range-sum) ,_ ... ,body) (degree body v)]
       ;; a reduction is linear in v only under the additive monoid;
       ;; a product or a max of v-dependent terms does not push through
       [`(array-reduce ,op ,id ,body)
        (cond [(eq? op '+) (degree `(+ ,id ,body) v)]
              [(and (eqv? 0 (degree id v)) (eqv? 0 (degree body v))) 0]
              [else 'nl])]
       [`(array-dot ,a ,b) (degree `(* ,a ,b) v)]
       ;; tensor ACCESS is linear in the tensor: a row of v, or an
       ;; element of v, is a linear function of v -- it is composition
       ;; with a projection, and projections are linear. The indices
       ;; must not involve v: v[v[0]] is not multilinear in v.
       [`(,(or 'row 'col) ,a ,is ...)
        (cond [(not (andmap (lambda (i) (eqv? 0 (degree i v))) is)) 'nl]
              [(eq? a v) 1]
              [else 0])]
       ;; a slice is a projection composed with the view it slices, a
       ;; sub-box read is a family of projections: both linear, indices
       ;; permitting
       [`(slice ,u ,ixs ...)
        (if (andmap (lambda (i) (eqv? 0 (degree i v))) ixs)
            (degree u v) 'nl)]
       [`(sub ,a ,ixs ...)
        (cond [(not (andmap (lambda (i) (eqv? 0 (degree i v))) ixs)) 'nl]
              [(eq? a v) 1]
              [else 0])]
       [`(vector-ref ,a ,i)
        (cond [(not (eqv? 0 (degree i v))) 'nl]
              [(eq? a v) 1]
              [else (degree a v)])]
       [`(array-ref ,a ,is ...)
        (cond [(not (andmap (lambda (i) (eqv? 0 (degree i v))) is)) 'nl]
              [(eq? a v) 1]
              [else (degree a v)])]
       [_ (if (set-member? (free-symbols e) v) 'nl 0)])]
    [else 0]))

;; ---------------- updates ----------------

;; What the sweep may do to the scratch V: take a multiple of a row of a
;; matrix X off V, or off one row of V, or add it, always in one way.  KIND is
;; what the updates of a sweep have in common, (OP VIEW X), VIEW being row or
;; col: which way the direction is cut from X (a design stored p rows of n
;; updates by a row, one stored n rows of p by a column; the algebra is the
;; same).  (OP V AT .. (scale AMOUNT (VIEW X J))) has no AT where V is a
;; vector, one index where it is a matrix, the row or the column that changes,
;; and more for a tensor updated one fiber at a time.
;;[ja] ループが作業配列 V にしてよいこと。行列 X の行(列)の定数倍を、V(または V の 1 行、1 列、1 ファイバー)から
;;[ja] 引く、または足す。1 つのループの中ではどれも同じ形でなければならない。
(struct update (site kind at amount j))
(define (update-of e v)
  (match e
    [`(,(and op (or 'array-dec! 'array-inc! 'row-dec! 'row-inc! 'col-dec! 'col-inc!)) ,(== v) ,(? symbol? at) ...
       (scale ,d (,(and view (or 'row 'col)) ,(? symbol? x) ,(? symbol? j))))
     #:when (eq? (null? at) (and (memq op '(array-dec! array-inc!)) #t))
     (update e (list op view x) at d j)]
    [_ #f]))

;; ---------------- growth ----------------

;; Where E reads V: the one reading that all its mentions of V are, V itself
;; or, for a V that the sweep updates by rows, (row V T ..); else #f.  It has to
;; stand under a fold.  An element of V alone is the identity context, whose
;; memo would be a copy of V.
;;[ja] 式 E が V を読む、ただ 1 つの読み方。V 全体か、(行ごとに更新される V なら)その 1 行。総和の下になければならない。
;;[ja] V の要素 1 つだけの式は恒等写像で、そのメモは V の写しにしかならない。
(define (reading e v reading?)
  (define all
    (let go ([e e] [folded? #f])
      (cond [(reading? e) (list (and folded? e))]
            [(eq? e v) '(#f)]
            [(pair? e)
             (define below? (match (car e)
                              [(or 'array-sum 'array-dot 'array-reduce) #t]
                              [(or 'vector-ref 'array-ref) #f]
                              [_ folded?]))
             (append-map (lambda (x) (go x below?)) e)]
            [else '()])))
  (match (remove-duplicates all) [(list r) r] [_ #f]))

;; A context: the block E of the sweep, what it is a value of, FAMILY, which
;; has %V for the reading of V and %K for the coordinate, and the index of that
;; value in the family's memo: what the reading is indexed by, and the
;; coordinate.
(struct context (e family index))

;; The maximal contexts in the sweep, in the order they stand in: those of no
;; block around them; and the tests under which their memos may be made.  A
;; block is one when it is
;;   pure,
;;   linear in V, which it reads in one way (READING?),
;;   and made of nothing else that changes, but for one coordinate that goes
;;   over the directions, 0 .. P-1: a let-bound scalar (old) is rebound each
;;   iteration and stops the growth just below it.  The reading of V may have
;;   coordinates of its own, over the extents FIXED.
;;[ja] ループの中の極大な文脈。純粋で、V について一次で、V の読み方が 1 通りで、ほかに変わるものは
;;[ja] 方向(0 .. P-1)を動く座標 1 つだけ、という式。V の読み方は、固定の軸の座標を別に持ってよい。
(define (maximal-contexts sweep v reading? fixed P shapes changing)
  (define tests '())
  (define coords (coordinates sweep))
  (define bound (binders sweep))
  (define written (written-vars sweep))
  (define (over? i n) (equal? n (hash-ref coords i #f)))
  (define (context-of e)
    (and (pair? e) (pure? e) (eqv? 1 (degree e v))
         (let ([r (reading e v reading?)])
           (and r
                (let* ([at (if (pair? r) (cddr r) '())]
                       [e* (subst r '%V e)]
                       [others (free-symbols e*)])
                  (match (set->list (set-intersect others bound))
                    [(list k) (and (over? k P) (andmap over? at fixed)
                                   (set-empty? (set-intersect others written))
                                   (context e (subst k '%K e*) (append at (list k))))]
                    [_ #f]))))))
  (define found
    (let go ([e sweep] [loops '()] [tested? #f])
      (define c (context-of e))
      (define early (and c (tests-for-early e loops tested? (context-index c) coords shapes changing)))
      (cond [early (set! tests (append tests early)) (list c)]
            [(or (not (list? e)) (null? e) (eq? (car e) 'quote) (update-of e v)) '()]
            [else (match e
                    [`(range-for (,i ,ns ...) ,ss ...) (append-map (lambda (x) (go x (cons (cons i ns) loops) tested?)) (cons ns ss))]
                    [_ (append-map (lambda (x) (go x loops (or tested? (may-not-run? e)))) e)])])))
  (values found (remove-duplicates tests)))

;; ---------------- the homomorphism catalog ----------------
;;
;; Linearity is the syntactic sufficient condition for a conjugate
;; update; it is not the boundary. A context that is NOT linear may
;; still commute with the affine update through a known identity, and
;; such identities live here as catalog entries: a shape, the conjugate
;; it licenses, and a numeric self-test of the identity itself, run
;; once before the entry may fire -- the same philosophy as the rewrite
;; rules' self-test gate, in miniature.
;;
;; One entry so far: the squared norm. ||v - d u||^2 expands to
;; ||v||^2 - 2 d (u.v) + d^2 (u.u), so a memoised ||v||^2 is maintained
;; from the dot memo the linear machinery already keeps and the Gram
;; diagonal already hoisted -- the quadratic rides on the linear.

(define (sq-norm-identity-holds?)
  (let* ([v (vector 3.0 1.0 2.0 0.0)] [u (vector 1.0 -1.0 1.0 -1.0)]
         [d 0.25]
         [dot (lambda (a b) (for/sum ([x a] [y b]) (* x y)))]
         [v2 (for/vector ([x v] [y u]) (- x (* d y)))]
         [lhs (dot v2 v2)]
         [rhs (+ (dot v v) (* -2.0 d (dot u v)) (* d d (dot u u)))])
    (< (abs (- lhs rhs)) 1e-12)))

(define sq-norm-usable? (delay (sq-norm-identity-holds?)))

;; ---------------- the derivation ----------------

;; Equality modulo commutativity of + and *: what makes the Gram
;; kernel's symmetry provable from its defining expression alone.
(define (comm-equal? a b)
  (or (equal? a b)
      (and (pair? a) (pair? b)
           (or (and (memq (car a) '(+ *)) (eq? (car a) (car b))
                    (= 3 (length a)) (= 3 (length b))
                    (comm-equal? (cadr a) (caddr b))
                    (comm-equal? (caddr a) (cadr b)))
               (and (comm-equal? (car a) (car b))
                    (comm-equal? (cdr a) (cdr b)))))))

(define (range-fors is ns body)
  (foldr (lambda (i n b) `(range-for (,i ,n) ,b)) body is ns))

;; The sweep with its scratch V differenced away, or #f: every mention of V in
;; it has to be an update, a context, or the squared norm of the catalog.  DIMS
;; are the shapes that are declared, (NAME (EXTENT ..)), of vectors, too.  X's says how many
;; directions there are, P, and V's how many rows a matrix scratch has: the
;; memos and the kernels are made in these sizes, so an index that is in X, or
;; in V, is in them.  RESTORE?: V is read when the sweep is over.  ONLY-IF is
;; given the tests that the result needs (tests-for-early).
;;[ja] ループ sweep から作業配列 V を差分化で除いたもの。できなければ #f。V の出てくる場所は、更新、文脈、カタログの
;;[ja] 2 乗ノルムのどれかでなければならない。DIMS は宣言された形で、X の形が方向の数 P を、V の形が
;;[ja] (行列の作業配列の)行の数を決める。メモと核はこの大きさで作るので、X や V の中を指す添字は、メモの中も指す。
(define (incrementalize sweep v dims #:restore? [restore? #t] #:changing [changing (seteq)] #:only-if [only-if void])
  (define updates (filter-map (lambda (e) (update-of e v)) (walk-collect pair? sweep)))
  (match (remove-duplicates (map update-kind updates))
    [(list (list op view x))
     (match* ((assq x dims) (assq v dims) (car (string-split (symbol->string op) "-")))
       [((list _ (list d0 d1)) shape how)
        (define P (if (eq? view 'row) d0 d1))
        (define fixed
          (match* (how shape)
            [("array" (or #f (list _ (list _)))) '()]
            [("row" (list _ ns)) (drop-right ns 1)]
            [("col" (list _ ns)) (cdr ns)]
            [(_ _) #f]))
        (and fixed
             (not (set-member? (written-vars sweep) x))
             (still? (cons P fixed) (set-union (written-vars sweep) (binders sweep)))
             (andmap (lambda (u) (= (length (update-at u)) (length fixed))) updates)
             (difference sweep v updates how fixed P restore? dims changing only-if))]
       [(_ _ _) #f])]
    [_ #f]))

;; ... the updates being all of one kind, by the row, the column or the whole
;; of V (HOW), whose other axes have the extents FIXED
(define (difference sweep v updates how fixed P restore? shapes changing only-if)
  (match-define (list op view x) (update-kind (car updates)))
  (define adds? (and (memq op '(array-inc! row-inc! col-inc!)) #t))
  (define reading?
    (match how
      ["array" (lambda (e) (eq? e v))]
      [_ (define head (string->symbol how))
         (lambda (e) (match e [`(,(== head) ,(== v) ,(? symbol? is) ...) (= (length is) (length fixed))] [_ #f]))]))
  (define-values (ctxs tests) (maximal-contexts sweep v reading? fixed P shapes changing))
  (define families (remove-duplicates (map context-family ctxs)))
  ;; catalog sites: squared-norm reads of V, licensed by the identity's own
  ;; self-test, for the vector shape only.  The norm rides on the dot family of
  ;; the updates' own matrix: that one has to be there.
  (define sq-sites
    (if (force sq-norm-usable?)
        (walk-collect (lambda (e) (equal? e `(array-sum (* ,v ,v)))) sweep)
        '()))
  (define dot-family `(array-sum (* (,view ,x %K) %V)))
  (define (mentions-v e) (length (walk-collect (lambda (y) (eq? y v)) e)))
  (when (getenv "INC_DEBUG")
    (eprintf "contexts=~s sq=~s upd=~a of ~a\n"
             (map context-e ctxs) sq-sites (length updates) (mentions-v sweep)))
  (cond
    [(and (pair? ctxs)
          (= (mentions-v sweep)
             (+ (for/sum ([c ctxs]) (mentions-v (context-e c))) (* 2 (length sq-sites)) (length updates)))
          (or (null? sq-sites) (and (null? fixed) (member dot-family families))))
     (only-if tests)
     (define cs (for/list ([_ families]) (gensym 'c)))
     (define gs (for/list ([_ families]) (gensym 'g)))
     ;; B0 accumulates the update coefficients per direction -- the scratch's
     ;; total movement -- and the restore replays that sum once.  A matrix
     ;; scratch needs it P by FIXED.
     (define b0 (gensym 'b0))
     (define k1 (gensym 'k))
     (define k2 (gensym 'k))
     (define jj (gensym 'j))
     (define kts (for/list ([_ fixed]) (gensym 'k)))
     (define sq (and (pair? sq-sites) (gensym 'sq)))
     (define matrix? (pair? fixed))
     ;; the family's value at K for the reading R of V
     (define (at-k fam k r) (subst '%K k (subst '%V r fam)))
     (define (whole ts) (if matrix? `(,(string->symbol how) ,v ,@ts) v))
     ;; G_f[k1,k2] = G_f[k2,k1] whenever the emitted element is fixed by
     ;; swapping its two coordinates, up to commutativity of the product --
     ;; true for any dot-shaped context.  A symmetric kernel lets the memo
     ;; update read the row instead of the column: the same values
     ;; (multiplication commutes bitwise) laid out in the order they are read
     ;; in, which is what keeps the sweep from thrashing once G outgrows cache.
     (define (symmetric? fam)
       (define e12 (at-k fam '%K1 `(,view ,x %K2)))
       (comm-equal? e12 (exchange '%K1 '%K2 e12)))
     ;; the sweep with its reads from the memos ..
     (define reads
       (for/fold ([e (if sq (subst (car sq-sites) `(vector-ref ,sq 0) sweep) sweep)]) ([c ctxs])
         (subst (context-e c)
                `(array-ref ,(list-ref cs (index-of families (context-family c))) ,@(context-index c))
                e)))
     ;; .. and its updates made to every family's memo
     (define (maintained u)
       (match-define (update _ _ at amount j) u)
       (define d (if (cheap? amount) amount (gensym 'd)))
       (define steps
         `(;; the total movement along this direction, for the restore: the sum of
           ;; the update's own coefficients, whatever they are made of
           ,@(cond [(not restore?) '()]
                   [matrix? (list `(array-set! ,b0 ,j ,@at (+ (array-ref ,b0 ,j ,@at) ,d)))]
                   [else (list `(vector-set! ,b0 ,j (+ (vector-ref ,b0 ,j) ,d)))])
           ;; the quadratic memo first: it reads the dot memo BEFORE its own update
           ,@(if sq
                 (let* ([i (index-of families dot-family)] [cd (list-ref cs i)] [gd (list-ref gs i)])
                   (list `(vector-set! ,sq 0
                            (+ (vector-ref ,sq 0)
                               (+ (* (* ,(if adds? 2.0 -2.0) ,d) (array-ref ,cd ,j))
                                  (* (* ,d ,d) (array-ref ,gd ,j ,j)))))))
                 '())
           ;; an update of one row changes that row of the memo, for every direction
           ,@(for/list ([c cs] [g gs] [fam families])
               `(range-for (,k2 ,P)
                  (,(if adds? 'array-inc! 'array-dec!) ,c ,@at ,k2
                    (* (array-ref ,g ,@(if (symmetric? fam) (list j k2) (list k2 j))) ,d))))))
       (if (eq? d amount) `(begin ,@steps) `(let ((,d ,amount)) ,@steps)))
     (define maintained-sweep
       (for/fold ([e reads]) ([u updates]) (subst (update-site u) (maintained u) e)))
     (define restore-op
       (string->symbol (string-append how (if adds? "-inc!" "-dec!"))))
     ;; restoration: emitted only when someone can see V afterwards
     (define restoration
       (cond [(not restore?) '()]
             [matrix?
              (list (range-fors (cons jj kts) (cons P fixed)
                                `(,restore-op ,v ,@kts (scale (array-ref ,b0 ,jj ,@kts) (,view ,x ,jj)))))]
             [else
              (list `(range-for (,jj ,P) (,restore-op ,v (scale (vector-ref ,b0 ,jj) (,view ,x ,jj)))))]))
     ;; the value of the sweep is that of the block
     (define value (gensym 'value))
     `(let (,@(if sq `((,sq (make-vector 1 0.0))) '())
            (,b0 (make-vector ,(if (and matrix? restore?) `(* ,P ,@fixed) P) 0.0))
            ,@(for/list ([g gs]) `(,g (make-vector (* ,P ,P) 0.0)))
            ,@(for/list ([c cs]) `(,c (make-vector (* ,@fixed ,P) 0.0))))
        (with-arrays (,@(for/list ([g gs]) `(,g (,P ,P)))
                      ,@(for/list ([c cs]) `(,c (,@fixed ,P)))
                      ,@(if (and matrix? restore?) `((,b0 (,P ,@fixed))) '()))
          ;; hoisted kernels: G_f[k1,k2] = C_f applied to the update's direction
          ;; at k2, its coordinate at k1 -- so G never mentions V
          ,@(for/list ([fam families] [g gs])
              (range-fors (list k1 k2) (list P P)
                          `(array-set! ,g ,k1 ,k2 ,(at-k fam k1 `(,view ,x ,k2)))))
          ;; memos: c_f[t.., k] = C_f,k [V, or its row t..], one loop per axis
          ,@(for/list ([fam families] [c cs])
              (define ts (for/list ([_ fixed]) (gensym 'k)))
              (define k (gensym 'k))
              (range-fors (append ts (list k)) (append fixed (list P))
                          `(array-set! ,c ,@ts ,k ,(at-k fam k (whole ts)))))
          ,@(if sq (list `(vector-set! ,sq 0 (array-sum (* ,v ,v)))) '())
          ,@(cond [(not (has-value? sweep)) `(,maintained-sweep ,@restoration 0)]
                  [(null? restoration) (list maintained-sweep)]
                  [else `((let ((,value ,maintained-sweep)) ,@restoration ,value))])))]
    [else #f]))

;; May AMOUNT be written several times?  Arithmetic may; a call of a function
;; gets a name.
(define (cheap? e)
  (or (symbol? e) (number? e)
      (and (pair? e) (memq (car e) '(+ - * / vector-ref array-ref)) (andmap cheap? (cdr e)))))
