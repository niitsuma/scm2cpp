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
;;;;              sweep, or is one coordinate -- which becomes the
;;;;              memo's index: the index of a loop, or a variable that
;;;;              the block uses as an index along declared axes and for
;;;;              nothing else, one read from a list of active ones say.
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
;;;; sweeps, and for the lasso context IS the Gram matrix. The updates may
;;;; go along the rows of several matrices, the blocks of a model say, in
;;;; as many loops as there are, up or down: each matrix has a kernel for
;;;; each family, and of two that are each other's transpose the second is
;;;; copied from the first. A number that is taken off every element, the
;;;; step of an intercept, is a multiple of a direction, too, the vector
;;;; of ones, as it may be one of any other vector that stays as it is; its
;;;; kernel in the lasso is the sums of the columns. v is restored
;;;; once at the end from its total movement -- the update coefficients
;;;; summed per direction as the sweep goes (not the coefficients' change,
;;;; which equals it only when the update is by bnew - old exactly; the
;;;; SVM's is (anew - old) y_i) -- and under a scratch verdict from the
;;;; liveness pass the caller may drop that one loop.

(require (only-in (file "sexp-walk.scm") walk-collect subst plus minus)
         (only-in (file "out-of-sight.scm") written-vars binders has-value?))
(provide incrementalize degree
         ;; analysis helpers, shared with rewrite-precompute.scm
         coordinates free-symbols pure? pure-heads may-not-run? first-round bound-to unchanged parts-in tests-for-early axis-length
         update-in update-j one-number?)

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
;; a first round of the LOOPS around it (parts-in), but those
;; over its own coordinates AXES.  So these are the tests to ask before E is
;; evaluated early: none, or some, or #f if it cannot be.  CHANGING are the names
;; that mean nothing, or something else, at the start of the function.
;;[ja] ループの中の式は、一度も計算されないかもしれない(ループが 0 回のときや、(vector-ref w (- j 1)) の前の (> j 0) が
;;[ja] 成り立たないとき)。メモや表は、ループの前に、座標のすべての値について作るので、そこで読む要素が配列の中に
;;[ja] なければならない。宣言された形からどの添字もそう言えるか、元のプログラムも同じ要素を読む(条件の下になく、
;;[ja] まわりのループがどれも 1 回は動く)ときがそうである。その「1 回は動く」を関数の先頭で調べる条件の列を返す。
;;[ja] 条件が要らなければ空、早く計算してはいけなければ #f。
(define (tests-for-early e loops tested? axes coords shapes changing)
  (define tests (for/list ([l (reverse loops)] #:unless (memq (car l) axes)) (cdr l)))
  (cond [(read-inside? e coords shapes) '()]
        [(and (not tested?) (andmap (lambda (ts) (and ts (still? ts changing) (not (sees-element? ts)))) tests)) (remove-duplicates (append* tests))]
        [else #f]))
;; A test that reads an element is for the place of the loop: where nobody comes to that, there may be no such element.
(define (sees-element? e) (pair? (walk-collect (lambda (x) (memq x '(vector-ref array-ref))) e)))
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

;; May E be asked for somewhere else?  It is made of tests, arithmetic and elements of arrays.
(define (askable? e)
  (match e [`(,(or '< '> '<= '>= '= 'not 'and 'or) ,es ...) (andmap askable? es)] [_ (or (boolean? e) (pure? e))]))
;; What variables are where one comes to a place for the first time, ((X . VALUE) ..): E in those values; the ones
;; that E does not change; and the ones that there are where the variables XS are bound to VS, or to nobody knows what.
(define (at-first e firsts) (cond [(assq e firsts) => cdr] [(pair? e) (map (lambda (x) (at-first x firsts)) e)] [else e]))
(define (unchanged firsts e)
  (if (null? firsts) '() (let ([changed (written-vars e)]) (filter (lambda (b) (not (set-member? changed (car b)))) firsts))))
(define (bound-to xs vs firsts)
  (append (for/list ([x xs] [v (or vs '())] #:when (askable? v)) (cons x (at-first v firsts)))
          (filter (lambda (b) (not (memq (car b) xs))) (unchanged firsts vs))))

;; The tests that say in front of the loop E that it has a round: none where that is sure, #f where nobody can
;; say, or it has none.  A do has one if its test says no to the first values of its variables; the body of a named
;; let is evaluated whatever happens.
;;[ja] ループ e が 1 回は回ることを、その前で確かめる条件の列。必ず回るなら空、確かめられないときと、回らないと分かっているときは #f。
;;[ja] do は、変数の最初の値では終わりの条件が成り立たないとき。名前付き let の本体は、必ず 1 回は計算される。
(define comparisons (hasheq '< < '> > '<= <= '>= >= '= =))
(define (first-round e [firsts '()])
  (define (known t)
    (match t [(? boolean?) (if t 'yes 'no)] [`(,(app (lambda (h) (hash-ref comparisons h #f)) (? values h)) ,(? real? a) ,(? real? b)) (known (h a b))] [_ #f]))
  ;; what has to hold for the answer of T to be ANSWER; #f: it never is
  (define (for-answer answer t)
    (define (each ts) (let ([found (map (curry for-answer answer) ts)]) (and (andmap values found) (append* found))))
    (match* (answer t)
      [(_ `(not ,t)) (for-answer (if (eq? answer 'yes) 'no 'yes) t)]
      [('no `(or ,ts ...)) (each ts)]
      [('yes `(and ,ts ...)) (each ts)]
      [(_ _) (match (known t) [#f (list (if (eq? answer 'yes) t `(not ,t)))] [it (and (eq? it answer) '())])]))
  (match e
    [`(range-for (,_ ,n) . ,_) (for-answer 'yes (at-first `(< 0 ,n) firsts))]
    [`(range-for (,_ ,from ,to) . ,_) (for-answer 'yes (at-first `(< ,from ,to) firsts))]
    [`(do ((,vs ,(? askable? froms) . ,_) ...) (,(? askable? test) . ,_) . ,_) (for-answer 'no (at-first test (bound-to vs froms firsts)))]
    [`(let ,(? symbol?) . ,_) '()]
    [_ #f]))
;; The parts of the form E that are evaluated, in their order, each as (PART LOOPS TESTED? FIRSTS), what E itself is given:
;; the loops around it, the innermost first; may a test keep it from running; and what its variables are when one
;; comes to it for the first time, as far as that is known.  A loop is (INDEX . TESTS) with those of
;; first-round, and has the index #f where it is no range-for.  The ends of a range-for are of no interest.  Of the rounds
;; of a range-for each may be asked about, so nothing that changes in it is known.
;;[ja] 式 e の中で計算される部分を、書かれた順に。それぞれに、まわりのループ(添字と、1 回は回ることを確かめる条件)、条件のために
;;[ja] 計算されないことがあるか、そこへ最初に来たときの変数の値(分かるものだけ)を添える。do の終わりの条件は、1 回も回らなくても
;;[ja] 1 度は計算される。range-for は、どの回についても問われるので、その中で変わる変数の値は分からないものとする。
(define (parts-in e loops tested? firsts)
  (define still (unchanged firsts e))
  (define (part x [loops loops] [tested? tested?] [firsts still]) (list x loops tested? firsts))
  (define (inside i tests) (cons (cons i tests) loops))
  (define (one-by-one ss loops firsts)
    (for/fold ([parts '()] [firsts firsts] #:result (reverse parts)) ([s ss])
      (values (cons (list s loops tested? firsts) parts) (unchanged firsts s))))
  (match e
    [`(range-for (,i . ,_) ,ss ...)
     (define around (inside i (first-round e still)))
     (map (lambda (s) (part s around tested? (bound-to (list i) #f still))) ss)]
    [`(do ((,vs ,froms . ,steps) ...) (,test ,results ...) ,ss ...)
     (define around (inside #f (first-round e firsts)))
     (append (append-map (lambda (from step) (cons (part from) (map (lambda (x) (part x around)) step))) froms steps)
             (cons (part test (inside #f '())) (map part results)) (one-by-one ss around (bound-to vs froms firsts)))]
    [`(let ,(? symbol?) ((,vs ,froms) ...) ,ss ...) (append (map part froms) (one-by-one ss (inside #f '()) (bound-to vs froms firsts)))]
    [`(let ((,xs ,vs) ...) ,ss ...) (append (map part vs) (one-by-one ss loops (bound-to xs vs firsts)))]
    [`(let* (,b ,bs ...) ,ss ...) (parts-in `(let (,b) ,@(if (null? bs) ss `((let* ,bs ,@ss)))) loops tested? firsts)]
    [`(,(or 'begin 'with-arrays) ,ss ...) (one-by-one ss loops firsts)]
    [`(quote ,_) '()]
    [(? list?) (map (lambda (x) (part x loops (or tested? (may-not-run? e)))) e)]
    [_ '()]))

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
;; matrix X off V, or off one row of V, or add it,
;; (OP V AT .. (scale AMOUNT (VIEW X J))).  VIEW is row or col: which way the
;; direction is cut from X (a design stored p rows of n updates by a row, one
;; stored n rows of p by a column; the algebra is the same).  Or X is a vector, a
;; direction of its own, and VIEW is whole, (OP V AT .. (scale AMOUNT X)); or there is no X, and all
;; elements change by AMOUNT, (OP V AT .. AMOUNT).  There is no AT
;; where V is a vector, one index where it is a matrix, the row or the column
;; that changes, and more for a tensor updated one fiber at a time.
;;[ja] ループが作業配列 V にしてよいこと。行列 X の行(列)の定数倍を、V(または V の 1 行、1 列、1 ファイバー)から
;;[ja] 引く、または足す。向きは、1 本のベクトル X(VIEW は whole)でもよく、X がなければ、全要素が同じ数だけ変わる(切片の更新)。
(struct update (op at amount view x j))
;; the scratch that E updates, and how, (V . UPDATE), or #f.  SHAPES are those that are declared.
(define (update-in e shapes)
  (match e
    [`(,(and op (or 'array-dec! 'array-inc! 'row-dec! 'row-inc! 'col-dec! 'col-inc!)) ,(? symbol? v) ,(? symbol? at) ... ,change)
     #:when (eq? (null? at) (and (memq op '(array-dec! array-inc!)) #t))
     (match change
       [`(scale ,d (,(and view (or 'row 'col)) ,(? symbol? x) ,(? (lambda (j) (or (symbol? j) (exact-nonnegative-integer? j))) j))) (cons v (update op at d view x j))]
       [`(scale ,d ,(? symbol? x)) (cons v (update op at d 'whole x #f))]
       [(? (lambda (c) (one-number? c shapes))) (cons v (update op at change 'whole #f #f))]
       [_ #f])]
    [_ #f]))
(define (update-of e v shapes) (match (update-in e shapes) [(cons (== v eq?) u) u] [_ #f]))
;; Is the expression E, which the layer is given where an array may stand, one number?  A name is if no shape is declared for it.
;;[ja] 配列を書ける場所の式 e は、1 つの数か。名前は、形が宣言されていなければ数とみなす。
(define (one-number? e shapes)
  (match e
    [(? symbol?) (not (assq e shapes))]
    [`(,(or '+ '- '* '/) ,es ...) (andmap (lambda (x) (one-number? x shapes)) es)]
    [`(,(or 'row 'col 'slice 'sub 'box 'scale 'matmul 'contract 'transpose) . ,_) #f]
    [_ #t]))
(define (adds? op) (and (memq op '(array-inc! row-inc! col-inc!)) #t))
;; array, row or col: what of V an update changes
(define (part-of-v op) (string->symbol (car (string-split (symbol->string op) "-"))))
;; What a sweep updates V along, each direction of the length LENGTH: the COUNT rows, or columns, of a matrix X; or a
;; single one, COUNT is #f then: the vector X, or if that is #f, that of ones, which goes by the name %1.
;; A sweep may have several, one block of coefficients for each.
;;[ja] 更新の向き(長さはどれも LENGTH): 行列 X の COUNT 本の行(列)か、1 本だけ(COUNT は #f)で、ベクトル X か、X が #f なら
;;[ja] 全要素が 1 のベクトル(名前は %1)。1 つのループが、いくつもの行列やベクトルに沿って更新してもよい(係数のブロックごとに 1 つ)。
(struct design (view x count length) #:transparent)
(define (direction d j)
  (match d [(design 'whole x _ _) (or x '%1)] [(design view x _ _) `(,view ,x ,j)]))
;; the axis that the directions are counted on, if there is one, and the index J on it
(define (directions d) (if (design-count d) (list (design-count d)) '()))
(define (at-direction d j) (if (design-count d) (list j) '()))
;; E, in which the vector of ones, which has N elements, is no factor of an array any more, and their sum is their number
(define (without-ones e n shapes)
  (define (array? x) (or (memq x '(%1 %V)) (not (one-number? x shapes))))
  (let walk ([e e])
    (match (if (list? e) (map walk e) e)
      [(or `(* ,x %1) `(* %1 ,x)) #:when (array? x) x]
      [`(array-sum %1) `(* 1.0 ,n)]
      [new new])))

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

;; What contexts that differ in their coordinate alone are values of: TERM has %V for the reading of V and
;; %K for the coordinate, which goes from 0 to EXTENT - 1 (#f: there is none).
(struct family (term extent) #:transparent)
(define (value-of f k r) (subst '%V r (subst '%K k (family-term f)))) ; in this order: R may have %K in it
;; A context: the block E of the sweep, its family, and the index of its value
;; in the family's memo: what the reading is indexed by, and the coordinate.
(struct context (e family index))

;; The maximal contexts in the sweep, in the order they stand in: those of no
;; block around them; and the tests under which their memos may be made.  A
;; block is one when it is
;;   pure,
;;   linear in V, which it reads in one way (READING?),
;;   and made of nothing else that changes, but for one coordinate: a
;;   let-bound scalar (old) is rebound each iteration and stops the growth
;;   just below it.
;; A coordinate is the index of a loop, or one that came from anywhere, an active
;; set say, if it is only used along axes that are declared, all of one length: who asks
;; for the element has read it there, so it is an index of the memo, too.  The same
;; goes for the indices of the reading of V, along the axes FIXED.
;;[ja] ループの中の極大な文脈。純粋で、V について一次で、V の読み方が 1 通りで、ほかに変わるものは座標 1 つだけ、
;;[ja] という式。座標はループの添字か、宣言された軸(長さはどれも同じ)の添字としてだけ使われる変数。後者は表から読んだ
;;[ja] 添字などでもよい: 元のプログラムがそこで行列の要素を読むのだから、メモの添字としても範囲の中にある。
(define (maximal-contexts sweep v reading? fixed shapes changing firsts)
  (define tests '())
  (define coords (coordinates sweep))
  (define bound (binders sweep))
  (define written (written-vars sweep))
  (define (context-of e)
    (and (pair? e) (pure? e) (eqv? 1 (degree e v))
         (let ([r (reading e v reading?)])
           (and r
                (let* ([at (if (pair? r) (cddr r) '())]
                       [e* (subst r '%V e)]
                       [others (free-symbols e*)])
                  (and (set-empty? (set-intersect others written))
                       (match (set->list (set-intersect others bound))
                         ['() (context e (family e* #f) at)]
                         [(list k)
                          (define n (or (axis-length k e* shapes) (hash-ref coords k #f)))
                          (and n (still? n (set-union written bound))
                               (context e (family (subst k '%K e*) n) (append at (list k))))]
                         [_ #f])))))))
  (define found
    (let go ([e sweep] [loops '()] [tested? #f] [firsts firsts])
      (define c (context-of e))
      (define early
        (and c (tests-for-early e loops tested? (context-index c)
                                (for/fold ([h coords]) ([i (context-index c)] [n (append fixed (axes (context-family c)))]) (hash-set h i n))
                                shapes changing)))
      (cond [early (set! tests (append tests early)) (list c)]
            [(update-of e v shapes) => (lambda (u) (go (update-amount u) loops tested? firsts))]
            [else (append-map (lambda (p) (apply go p)) (parts-in e loops tested? firsts))])))
  (values found (remove-duplicates tests)))
(define (axes f) (if (family-extent f) (list (family-extent f)) '()))
;; The length of the axes that E uses K as an index of, if it does nothing else with it, or #f
;;[ja] e が k を、宣言された配列の添字としてだけ使うとき、その軸の長さ(どれも同じとき)。ほかの使い方をしていれば #f。
(define (axis-length k e shapes)
  (define lengths
    (let walk ([e e])
      (define (all is ns) (append-map (lambda (i n) (if (eq? i k) (list n) (walk i))) is ns))
      (define (shape a) (match (assq a shapes) [(list _ ns) ns] [_ #f]))
      (match e
        [(== k eq?) '(#f)]
        [(list (or 'vector-ref 'array-ref) (? symbol? (app shape (? list? ns))) is ...) #:when (= (length is) (length ns)) (all is ns)]
        [(list 'row (? symbol? (app shape (? list? ns))) is ...) #:when (= (+ 1 (length is)) (length ns)) (all is (drop-right ns 1))]
        [(list 'col (? symbol? (app shape (? list? ns))) is ...) #:when (= (+ 1 (length is)) (length ns)) (all is (cdr ns))]
        [(? list?) (append-map walk e)]
        [_ '()])))
  (match (remove-duplicates lengths) [(list n) n] [_ #f]))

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
;; it has to be an update, a context, or the squared norm of the catalog.  SHAPES
;; are those that are declared, (NAME (EXTENT ..)), of vectors, too.  X's says how many
;; directions there are, and V's how many rows a matrix scratch has: the
;; memos and the kernels are made in these sizes, so an index that is in X, or
;; in V, is in them.  RESTORE?: V is read when the sweep is over.  ONLY-IF is
;; given the tests that the result needs (tests-for-early; FIRSTS are what variables are where the sweep stands), and PAYS-IF those under
;; which it is likely to be faster: a memo has one element for each direction where V
;; has one for each of its own.
;;[ja] ループ sweep から作業配列 V を差分化で除いたもの。できなければ #f。V の出てくる場所は、更新、文脈、カタログの
;;[ja] 2 乗ノルムのどれかでなければならない。SHAPES は宣言された形で、X の形が方向の数を、V の形が
;;[ja] (行列の作業配列の)行の数を決める。メモと核はこの大きさで作るので、X や V の中を指す添字は、メモの中も指す。
;;[ja] 正しさに要る条件は ONLY-IF に、速くなる見込みの条件(方向の数 < 長さ)は PAYS-IF に渡す。
(define (incrementalize sweep v shapes #:restore? [restore? #t] #:changing [changing (seteq)] #:firsts [firsts '()] #:only-if [only-if void] #:pays-if [pays-if void])
  (define updates (updates-in sweep v shapes))
  ;; the extents of V that an update leaves alone, and the one that it goes along
  (define-values (fixed along)
    (match* ((remove-duplicates (map (lambda (u) (part-of-v (update-op (car u)))) updates)) (assq v shapes))
      [('(array) #f) (values '() #f)]
      [('(array) (list _ (list n))) (values '() n)]
      [('(row) (list _ ns)) (values (drop-right ns 1) (last ns))]
      [('(col) (list _ ns)) (values (cdr ns) (car ns))]
      [(_ _) (values #f #f)]))
  ;; those with a number of directions before the single ones
  (define-values (several single)
    (partition (lambda (d) (and d (design-count d)))
               (for/list ([vx (remove-duplicates (map (lambda (u) (list (update-view u) (update-x u))) (map car updates)))])
                 (match (cons vx (assq (cadr vx) shapes))
                   [(cons `(row ,_) `(,x (,d0 ,d1))) (design 'row x d0 d1)]
                   [(cons `(col ,_) `(,x (,d0 ,d1))) (design 'col x d1 d0)]
                   [(cons `(whole ,_) `(,x (,n))) (design 'whole x #f n)]
                   [(cons `(whole #f) _) (and along (design 'whole #f #f along))]
                   [_ #f]))))
  (define designs (append several single))
  (define written (written-vars sweep))
  (and (pair? updates) fixed (andmap values designs)
       (null? (cdr (remove-duplicates (append (if along (list along) '()) (map design-length designs)))))
       (not (ormap (lambda (d) (set-member? written (design-x d))) designs))
       (still? (append fixed (append-map directions designs)) (set-union written (binders sweep)))
       (andmap (lambda (u) (= (length (update-at (car u))) (length fixed))) updates)
       ;; a kernel has all the directions in it, so a round has to go along them all, or nearly so; and along a single one again and again
       (for/and ([d designs])
         (for/or ([u updates])
           (and (eq? (update-x (car u)) (design-x d))
                (if (design-count d) (ormap (lambda (m) (nearly? m (design-count d))) (cdr u)) (pair? (cdr u))))))
       (difference sweep v (map car updates) designs fixed restore? shapes changing firsts only-if pays-if)))
;; the updates of V in E, each with the numbers of rounds of the loops around it, #f where that is not known
(define (updates-in e v shapes)
  (let walk ([e e] [rounds '()])
    (define (inside n) (append-map (lambda (s) (walk s (cons n rounds))) e))
    (match e
      [(app (lambda (e) (update-of e v shapes)) (? values u)) (list (cons u rounds))]
      [`(range-for (,_ ,n) . ,_) (inside n)]
      [`(range-for (,_ ,from ,to) . ,_) (inside (minus to from))]
      [(or `(do . ,_) `(let ,(? symbol?) . ,_)) (inside #f)]
      [(? list?) (append-map (lambda (x) (walk x rounds)) e)]
      [_ '()])))
;; M rounds are N, or few less: a loop from 1, or to the last but one
(define (nearly? m n)
  (match m [(== n) #t] [`(- ,(== n) ,(? exact-nonnegative-integer?)) #t] [_ (and (real? m) (real? n) (<= (/ n 2) m n))]))

;; ... the updates being along DESIGNS, all by the row, the column or the whole
;; of V, whose other axes have the extents FIXED
(define (difference sweep v updates designs fixed restore? shapes changing firsts only-if pays-if)
  (define part (part-of-v (update-op (car updates))))
  (define matrix? (pair? fixed))
  (define (reading? e)
    (if matrix?
        (match e [`(,(== part) ,(== v) ,(? symbol? is) ...) (= (length is) (length fixed))] [_ #f])
        (eq? e v)))
  (define-values (ctxs tests) (maximal-contexts sweep v reading? fixed shapes changing firsts))
  ;; the squared norm of V, licensed by the identity's own self-test, for the
  ;; vector shape only.  It rides on the dot products with the directions.
  (define norm `(array-sum (* ,v ,v)))
  (define norms (if (and (not matrix?) (force sq-norm-usable?)) (walk-collect (lambda (e) (equal? e norm)) sweep) '()))
  (define (without e) (without-ones e (design-length (car designs)) shapes))
  (define (dots d) (family (without `(array-sum (* ,(direction d '%K) %V))) (design-count d)))
  (define (same? f g) (and (equal? (family-extent f) (family-extent g)) (comm-equal? (family-term f) (family-term g))))
  (define families (remove-duplicates (append (map context-family ctxs) (if (null? norms) '() (map dots designs))) same?))
  (define (mentions-v e) (length (walk-collect (lambda (y) (eq? y v)) e)))
  (cond
    [(and (pair? ctxs)
          (= (mentions-v sweep)
             (+ (for/sum ([c ctxs]) (mentions-v (context-e c))) (* 2 (length norms)) (length updates))))
     (only-if tests)
     (pays-if (for/list ([ds (group-by design-length designs)])
                (define (how-many d) (or (design-count d) 1))
                `(< ,(for/fold ([n (how-many (car ds))]) ([d (cdr ds)]) (plus n (how-many d))) ,(design-length (car ds)))))
     ;; the memo of each family, and for each design a kernel: what the memo changes by for a step along
     ;; a direction J, a row of the kernel.  A table without axes has one element.
     (define memos (for/list ([f families]) (cons f (gensym 'c))))
     (define (memo f) (cdr (assoc f memos same?)))
     (define (cell is) (if (null? is) '(0) is))
     (define (cells ns) (if (null? ns) '(1) ns))
     (define (memo-shape f) (cells (append fixed (axes f))))
     (define (kernel-shape d f) (append (directions d) (axes f)))
     ;; the element of the kernel for the direction J of D, and the coordinate K
     (define (entry d f j k) (without (value-of f k (direction d j))))
     ;; what the intercept moves by a step along a row is what the product with that row moves by one of the intercept: one kernel
     (define kernels
       (for*/fold ([made '()] #:result (reverse made)) ([d designs] [f families])
         (define shape (kernel-shape d f))
         (define (same-kernel? k)
           (match-define (list d2 f2 _) k)
           (and (<= (length shape) 1) (equal? shape (kernel-shape d2 f2)) (comm-equal? (entry d f '%J '%J) (entry d2 f2 '%J '%J))))
         (cons (list d f (match (findf same-kernel? made) [(list _ _ g) g] [_ (gensym 'g)])) made)))
     (define (kernel d f) (for/first ([k kernels] #:when (and (equal? (car k) d) (same? (cadr k) f))) (caddr k)))
     ;; B0 accumulates the update coefficients per direction -- the scratch's
     ;; total movement -- and the restore replays that sum once.  A matrix
     ;; scratch needs it COUNT by FIXED.
     (define moved (if restore? (for/list ([d designs]) (cons d (gensym 'b0))) '()))
     (define (restoring d) (for/first ([u updates] #:when (and (eq? (update-x u) (design-x d)) (eq? (update-view u) (design-view d)))) (update-op u)))
     (define sq (and (pair? norms) (gensym 'sq)))
     (define jj (gensym 'j))
     (define k1 (gensym 'k))
     (define k2 (gensym 'k))
     (define ts (for/list ([_ fixed]) (gensym 'k)))
     ;; the sweep with its reads from the memos, and its updates made to every family's
     (define (rewritten e)
       (cond [(findf (lambda (c) (equal? (context-e c) e)) ctxs)
              => (lambda (c) `(array-ref ,(memo (context-family c)) ,@(cell (context-index c))))]
             [(and sq (equal? e norm)) `(vector-ref ,sq 0)]
             [(update-of e v shapes) => maintained]
             [(and (list? e) (not (and (pair? e) (eq? (car e) 'quote)))) (map rewritten e)]
             [else e]))
     (define (maintained u)
       (match-define (update op at amount0 view x j) u)
       (define amount (rewritten amount0))
       (define D (findf (lambda (d) (and (eq? (design-x d) x) (eq? (design-view d) view))) designs))
       (define js (at-direction D j))
       (define d (if (and (cheap? amount) (equal? amount amount0)) amount (gensym 'd)))
       (define sign (if (adds? op) 'array-inc! 'array-dec!))
       (define steps
         `(;; the total movement along this direction, for the restore: the sum of
           ;; the update's own coefficients, whatever they are made of
           ,@(for/list ([m moved] #:when (eq? (car m) D))
               (define with (if (eq? (adds? op) (adds? (restoring D))) '+ '-))
               (if matrix?
                   `(array-set! ,(cdr m) ,@js ,@at (,with (array-ref ,(cdr m) ,@js ,@at) ,d))
                   `(vector-set! ,(cdr m) ,@(cell js) (,with (vector-ref ,(cdr m) ,@(cell js)) ,d))))
           ;; the quadratic memo first: it reads the dot memo BEFORE its own update
           ,@(if sq
                 (list `(vector-set! ,sq 0
                          (+ (vector-ref ,sq 0)
                             (+ (* (* ,(if (adds? op) 2.0 -2.0) ,d) (array-ref ,(memo (dots D)) ,@(cell js)))
                                (* (* ,d ,d) (array-ref ,(kernel D (dots D)) ,@(cell (append js js))))))))
                 '())
           ;; an update of one row changes that row of the memo, for every coordinate
           ,@(for/list ([f families])
               (define ks (map (lambda (_) k2) (axes f)))
               (range-fors ks (axes f) `(,sign ,(memo f) ,@(cell (append at ks)) (* (array-ref ,(kernel D f) ,@(cell (append js ks))) ,d))))))
       (if (eq? d amount) `(begin ,@steps) `(let ((,d ,amount)) ,@steps)))
     (define maintained-sweep (rewritten sweep))
     ;; The kernel G[j, k] is the value at k of the family for the direction j: it has no V in it, and hoists
     ;; out of the sweeps.  One that is another one's transpose is copied from that.
     ;;[ja] 核 G[j, k] は、方向 j を V の代わりに入れたときの、族の座標 k での値。V を含まないので、ループの前で 1 度作ればよい。
     ;;[ja] ほかの核の転置になっているもの(2 つの行列の行どうしの内積など)は、そこから写す。
     (define (made d f g before)
       (define at (append (at-direction d k1) (map (lambda (_) k2) (axes f))))
       (define (transposed? other)
         (match-define (list d2 f2 _) other)
         (and (= 2 (length at)) (equal? (axes f) (directions d2)) (equal? (axes f2) (directions d))
              (comm-equal? (entry d f '%J '%K) (entry d2 f2 '%K '%J))))
       (range-fors at (kernel-shape d f)
                   `(array-set! ,g ,@(cell at)
                                ,(cond [(transposed? (list d f g)) (entry d f k2 k1)]
                                       [(findf transposed? before) => (lambda (other) `(array-ref ,(caddr other) ,k2 ,k1))]
                                       [else (entry d f k1 k2)]))))
     ;; restoration: emitted only when someone can see V afterwards
     (define restoration
       (for/list ([m moved])
         (define d (car m))
         (define js (at-direction d jj))
         (define total (if matrix? `(array-ref ,(cdr m) ,@js ,@ts) `(vector-ref ,(cdr m) ,@(cell js))))
         (range-fors (append js ts) (append (directions d) fixed) `(,(restoring d) ,v ,@ts ,(if (design-x d) `(scale ,total ,(direction d jj)) total)))))
     ;; the value of the sweep is that of the block
     (define value (gensym 'value))
     (define own (remove-duplicates kernels #:key caddr))
     (define fills (for/list ([k own] [i (in-naturals)]) (made (car k) (cadr k) (caddr k) (take own i))))
     ;; the ones, where a kernel is made of them after all
     (define ones (if (null? (walk-collect (lambda (x) (eq? x '%1)) fills)) '() (list (gensym 'ones))))
     `(let (,@(for/list ([x ones]) `(,x (make-vector ,(design-length (car designs)) 1.0)))
            ,@(if sq `((,sq (make-vector 1 0.0))) '())
            ,@(for/list ([m moved]) `(,(cdr m) (make-vector (* ,@(cells (append (directions (car m)) fixed))) 0.0)))
            ,@(for/list ([k own]) `(,(caddr k) (make-vector (* ,@(cells (kernel-shape (car k) (cadr k)))) 0.0)))
            ,@(for/list ([m memos]) `(,(cdr m) (make-vector (* ,@(memo-shape (car m))) 0.0))))
        (with-arrays (,@(for/list ([x ones]) `(,x (,(design-length (car designs)))))
                      ,@(for/list ([k own]) `(,(caddr k) ,(cells (kernel-shape (car k) (cadr k)))))
                      ,@(for/list ([m memos]) `(,(cdr m) ,(memo-shape (car m))))
                      ,@(if matrix? (for/list ([m moved]) `(,(cdr m) (,@(directions (car m)) ,@fixed))) '()))
          ,@(if (null? ones) fills (subst '%1 (car ones) fills))
          ;; memos: c_f[t.., k] = C_f,k [V, or its row t..], one loop per axis
          ,@(for/list ([m memos])
              (define f (car m))
              (define ks (map (lambda (_) k1) (axes f)))
              (range-fors (append ts ks) (append fixed (axes f))
                          `(array-set! ,(cdr m) ,@(cell (append ts ks)) ,(value-of f k1 (if matrix? `(,part ,v ,@ts) v)))))
          ,@(if sq (list `(vector-set! ,sq 0 ,norm)) '())
          ,@(cond [(not (has-value? sweep)) `(,maintained-sweep ,@restoration 0)]
                  [(null? restoration) (list maintained-sweep)]
                  [else `((let ((,value ,maintained-sweep)) ,@restoration ,value))])))]
    [else #f]))

;; May AMOUNT be written several times?  Arithmetic may; a call of a function
;; gets a name.
(define (cheap? e)
  (or (symbol? e) (number? e)
      (and (pair? e) (memq (car e) '(+ - * / vector-ref array-ref)) (andmap cheap? (cdr e)))))
