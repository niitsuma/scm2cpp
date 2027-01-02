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
;;;;              under a fold a term without v may stand beside one with
;;;;              it, sum_i x_i (z_i - v_i) say: C[u] is that of the
;;;;              terms with v then;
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
;;;; kernel in the lasso is the sums of the columns. And a direction need
;;;; not be a row as the matrix has it: a residual that carries its weights
;;;; moves along w x_j, and the kernel is the Gram matrix with these
;;;; weights, as it is where they stand in the context. v is restored
;;;; once at the end from its total movement -- the update coefficients
;;;; summed per direction as the sweep goes (not the coefficients' change,
;;;; which equals it only when the update is by bnew - old exactly; the
;;;; SVM's is (anew - old) y_i) -- and under a scratch verdict from the
;;;; liveness pass the caller may drop that one loop.
;;;;
;;;; A sweep may multiply all of v by a number as well, weights that decay
;;;; in every step say. All that is linear in v is multiplied with it then:
;;;; the memos, but for what their terms without v come to, and the
;;;; movements summed so far, beside a running factor for v itself.

(require (only-in (file "sexp-walk.scm") walk-collect subst tree-map plus minus)
         (only-in (file "out-of-sight.scm") written-vars binders has-value?)
         (only-in (file "array-terms.scm") change change-part change-how change-at change-in change->form
                  factors quotient-of same-value? amount-and-direction multiples one-number? extent-of))
(provide incrementalize degree linear-part rest-part
         ;; analysis helpers, shared with rewrite-precompute.scm
         coordinates free-symbols pure? pure-heads may-not-run? first-round bound-to unchanged parts-in tests-for-early read-inside? axis-length
         directions-in)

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

;; Degree of E in V: 0, 1, 'affine or 'nl. The terms of a sum must have one: w + v is a line, but not through 0,
;; 'affine, and that will do under a fold only, where it is known what it moves by (linear-part). A
;; product may carry at most one factor that has V; scale demands a scalar left.
;;[ja] 式 e の V についての次数。V を含まない項との和は 'affine(0 を通らない一次式)で、総和の下でだけ一次として扱う。
(define (degree e v)
  (cond
    [(eq? e v) 1]
    [(symbol? e) 0]
    [(number? e) 0]
    [(pair? e)
     (match e
       [`(,(or '+ '-) ,es ...)
        (match (remove-duplicates (for/list ([x es] #:unless (and (number? x) (zero? x))) (degree x v)))
          [(list d) d]
          ['() 0]
          [ds (if (memq 'nl ds) 'nl 'affine)])]
       [`(* ,es ...)
        (match (filter (lambda (d) (not (eqv? d 0))) (map (lambda (x) (degree x v)) es))
          ['() 0]
          [(list d) d]
          [_ 'nl])]
       ;; what is divided, before it is added up: the sum of a context that is divided is memoised as the sum, whose
       ;; kernel may be symmetric
       [`(/ ,a ,bs ...)
        (cond [(not (andmap (lambda (b) (eqv? 0 (degree b v))) (if (null? bs) (list a) bs))) 'nl]
              [(and (not (eqv? 0 (degree a v))) (pair? (walk-collect (lambda (x) (memq x '(array-sum array-dot array-reduce range-sum))) a))) 'nl]
              [else (degree a v)])]
       ;; scale is a product: linear when at most one side carries the
       ;; degree, whichever side that is -- a v-dependent scalar times a
       ;; constant vector is as linear as the mirror case
       [`(scale ,c ,u)
        (degree `(* ,c ,u) v)]
       [`(,(or 'array-sum 'range-sum) ,_ ... ,body) (match (degree body v) ['affine 1] [d d])]
       ;; a reduction is linear in v only under the additive monoid;
       ;; a product or a max of v-dependent terms does not push through
       [`(array-reduce ,op ,id ,body)
        (cond [(eq? op '+) (degree `(+ ,id (array-sum ,body)) v)]
              [(and (eqv? 0 (degree id v)) (eqv? 0 (degree body v))) 0]
              [else 'nl])]
       [`(array-dot ,a ,b) (degree `(array-sum (* ,a ,b)) v)]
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

;; What E, which has the degree one in V, moves by with V: E without the terms that have no V in them, as (SIGN . TERM).
;; The sign is -1 where V is taken off: the kernel of sum_i x_i (z_i - v_i) is that of sum_i x_i v_i.
;;[ja] V が動いたときに式 e が動く分。V を含まない項を除いた式と符号。符号を外に出すので、z - v の核も v の核と同じになる。
(define (linear-part e v)
  (define (moves? x) (not (eqv? 0 (degree x v))))
  (define (negative p) (cons (- (car p)) (cdr p)))
  (define (part e)
    (match e
      [(? (lambda (e) (not (and (pair? e) (moves? e))))) (cons 1 e)]
      [`(+ ,es ...) (added (map part (filter moves? es)))]
      [`(- ,a) (negative (part a))]
      [`(- ,a ,bs ...) (added (append (map part (filter moves? (list a))) (map (compose negative part) (filter moves? bs))))]
      [_ (define parts (map part e)) (cons (apply * (map car parts)) (map cdr parts))]))
  (define (added parts)
    (define-values (plus minus) (partition (compose positive? car) parts))
    (define (sum parts) (match (map cdr parts) [(list e) e] [es `(+ ,@es)]))
    (cond [(null? minus) (cons 1 (sum plus))] [(null? plus) (cons -1 (sum minus))] [else (cons 1 `(- ,(sum plus) ,@(map cdr minus)))]))
  (part e))

;; What E, whose degree in V is one, or that has terms of degree one, is where V is 0: the terms that have no V in them; or
;; #f, there are none.  There is a clause for every head that `degree' knows.
;;[ja] 一次の式 e から V を含む項を除いたもの(V が 0 のときの値)。なければ #f。degree が知っている頭は、ここでもすべて扱う。
(define (rest-part e v)
  (define (moves? x) (not (eqv? 0 (degree x v))))
  (define (sum es) (match es ['() #f] [(list e) e] [_ `(+ ,@es)]))
  (let rest ([e e])
    (match e
      [(? (lambda (e) (not (moves? e)))) e]
      [`(+ ,es ...) (sum (filter-map rest es))]
      [`(- ,a) (let ([r (rest a)]) (and r `(* -1.0 ,r)))]
      [`(- ,a ,bs ...)
       (match* ((rest a) (filter-map rest bs)) [(r '()) r] [(#f rs) `(* -1.0 ,(sum rs))] [(r rs) `(- ,r ,@rs)])]
      [`(,(and h (or '* '/ 'scale 'array-sum 'array-dot 'array-reduce 'range-sum)) ,es ...)
       (let ([rs (map (lambda (e) (if (moves? e) (rest e) e)) es)]) (and (andmap values rs) (cons h rs)))]
      [(or (== v) `(,_ ,(== v) . ,_)) #f] ; V itself, a row or an element of it
      [`(,(and h (or 'slice 'vector-ref 'array-ref)) ,u ,is ...) (let ([r (rest u)]) (and r `(,h ,r ,@is)))])))

;; ---------------- updates ----------------

;; What the sweep may do to the scratch V: take a multiple of a vector, AMOUNT times DIRECTION, off V, or off one
;; row of V, or add it, FORM being that change (array-terms.scm), and the product may be written in any way.
;; The direction is a row or a column of a matrix (a design stored p rows of n updates by a
;; row, one stored n rows of p by a column; the algebra is the same), or a vector, or is made of them element by
;; element, a row times the weights say; or all elements change by one number, and it is the vector of ones, %1.  The form is
;; of the array where V is a vector, of a row or a column by its number where it is a matrix, and of a fiber by more
;; numbers where V is a tensor.
;;[ja] ループが作業配列 V にしてよいこと。ベクトル(向き)の定数倍を、V(または V の 1 行、1 列、1 ファイバー)から引く、
;;[ja] または足す。積はどう書いてあってもよい。向きは、行列の行か列、1 本のベクトル、それらを要素ごとに組み合わせたもの(行に重みを
;;[ja] 掛けたものなど)で、全要素が同じ数だけ変わる更新(切片)なら、全要素が 1 のベクトル %1。
(struct update (form amount direction))
(define update-part (compose change-part update-form))
(define update-at (compose change-at update-form))
(define (adds? u) (eq? (change-how (update-form u)) 'inc))
;; the update of V that E is, or #f.  SHAPES are those that are declared.
(define (update-of e v shapes)
  (match (change-in e)
    [(and c (change _ (or 'inc 'dec) (== v eq?) (list (? symbol?) ...) by))
     (match-define (cons amount direction) (amount-and-direction by shapes))
     (and (direction? direction v shapes) (update c amount direction))]
    [_ #f]))
(define (direction? u v shapes)
  (and (or (eq? u '%1) (extent-of u shapes)) (pure? u) (not (set-member? (free-symbols u) v))))
;; ... or it may multiply V by one number, or divide it, or one row of it, where the updates are of a row, one column where
;; they are of a column: PART says which.  The change that E is, or #f
;;[ja] V の全要素に 1 つの数を掛けるか、全要素を 1 つの数で割ってもよい。更新が行ごと(part が row)なら、1 行だけでもよい。列ごとなら 1 列だけでも。
(define (scaling-of e v shapes part)
  (match (change-in e)
    [(and c (change (or 'array (== part)) (or 'mul 'div) (== v eq?) (list (? symbol?) ...) by)) (and (one-number? by shapes) c)]
    [_ #f]))
;; What rounding makes wrong in a table stays in it, and no digit of V knows of it.  That is as good as nothing while V is as
;; large as it was.  But where a vector loses some of its length in every step, and is given that back by a factor, which
;; its tables are multiplied by as well, the error in these grows without end; and the sum of the squares of a residual that
;; goes to 0 is nothing but error in the end, and may be less than 0.  So the tables are made anew from V when an error in them may
;; be so many times as large, beside what is right, as it was: when the factors, those since one of them was less than 1, come
;; to that, or a sum of squares is less than that part of the most it has been.
;;[ja] 表に入った丸め誤差は表に残り、V の側には現れない。V の大きさが変わらないうちは無視できるが、そうでない場合が 2 つある。1 歩ごとに少し短くなり、
;;[ja] そのぶんを定数倍で戻されるベクトルでは、表も一緒に定数倍されるので、誤差が際限なく増える。0 に近づく残差の 2 乗和は、しまいには誤差だけになり、
;;[ja] 負にもなる。そこで、表の誤差が正しい値に比べてこの倍率まで大きくなったかもしれないとき、つまり、定数倍の倍率の積(1 より小さくなったら 1 から
;;[ja] 数え直す)がこの値を超えたか、2 乗和がこれまでの最大のこの値分の 1 を下回ったときに、V を復元して表を作り直す。
(define growth-limit 1024.0)
;; Is the factor of the change C a number that makes nothing larger?
(define (no-growth? c)
  (match c
    [(change _ 'mul _ _ (? real? s)) (<= (abs s) 1)]
    [(change _ 'div _ _ (? real? s)) (>= (abs s) 1)]
    [_ #f]))
;; A statement may do both, or go along several directions, (array-set! V (- (scale S V) (scale D U))).  SWEEP with each of these
;; written as one statement for each, which ask for their numbers before the first of them changes V.  A direction is as
;; large as it can be, a sum of vectors, too: but of what changes in the sweep it may have one index in it, no more.
;;[ja] 1 つの文で、定数倍と更新をまとめて行うことも、いくつもの向きに動かすこともある。それを 1 つずつの文に分ける。掛ける数は、最初の文が
;;[ja] V を変える前に計算しておく。向きはなるべく大きくとる(ベクトルの和も 1 つの向き)が、ループの中で変わるものは添字 1 つしか含めない。
(define (one-at-a-time sweep v shapes)
  (define inside (set-union (written-vars sweep) (binders sweep)))
  (define (one? u) (and (direction? u v shapes) (<= (set-count (set-intersect (free-symbols u) inside)) 1)))
  (let walk ([e sweep])
    (match e
      [(app change-in (and c (change _ (or 'set 'inc 'dec) (== v eq?) (list (? symbol?) ...) _))) (or (in-steps c shapes one?) e)]
      [`(quote ,_) e]
      [(? list?) (map walk e)]
      [_ e])))
;; the change C of an array as steps, scaling it first and then along the vectors that are ONE?; #f: it cannot be done, or is one such step
(define (in-steps c shapes one?)
  (match-define (change part how v at by) c)
  (define itself (if (eq? part 'array) v `(,part ,v ,@at)))
  (define (own? t) (equal? (cddr t) itself))
  (define terms (or (multiples by shapes (lambda (u) (or (equal? u itself) (one? u)))) '()))
  (define-values (own others) (partition own? (if (eq? how 'dec) (map (lambda (t) (cons (- (car t)) (cdr t))) terms) terms)))
  (define factor (signed-sum (append (if (eq? how 'set) '() '((1 . 1.0))) (map (lambda (t) (cons (car t) (cadr t))) own))))
  (define steps
    (append (if (eqv? factor 1.0) '() (list (list 'mul factor values)))
            (for/list ([t others])
              (match-define (list* sign amount u) t)
              (list (if (positive? sign) 'inc 'dec) amount (if (eq? u '%1) values (lambda (d) `(scale ,d ,u)))))))
  (define (step s d) (change->form (change part (car s) v at ((caddr s) d))))
  (cond [(or (null? terms) (and (eq? how 'set) (null? own)) (and (pair? others) (null? (cdr terms)) (not (eq? how 'set)))) #f]
        [(null? steps) 0]
        [(null? (cdr steps)) (step (car steps) (cadar steps))]
        [else
         (define names (for/list ([s steps]) (match (cadr s) [(? (lambda (d) (or (symbol? d) (number? d))) d) d] [_ (gensym (if (eq? (car s) 'mul) 's 'd))])))
         `(let ,(for/list ([s steps] [x names] #:unless (equal? x (cadr s))) (list x (cadr s))) ,@(map step steps names))]))
;; the sum of the numbers in TERMS, ((SIGN . NUMBER) ..)
(define (signed-sum terms)
  (define-values (known open) (partition (compose number? cdr) terms))
  (define start (for/sum ([t known]) (* (car t) (cdr t))))
  (define-values (plus minus) (partition (compose positive? car) open))
  (define (by op e ts) (for/fold ([e e]) ([t ts]) (if e `(,op ,e ,(cdr t)) (cdr t))))
  (by '- (or (by '+ (if (and (zero? start) (pair? plus)) #f start) plus) 0.0) minus))
;; The arrays that the statement E changes along directions, and these, (V DIRECTION ..), or #f.  Nothing is known of what changes.
(define (directions-in e shapes)
  (match (change-in e)
    [(change part (and how (or 'set 'inc 'dec)) v (list (? symbol? at) ...) by)
     #:when (or (not (eq? how 'set)) (memq v (flatten by)))
     (define itself (if (eq? part 'array) v `(,part ,v ,@at)))
     (define (found whole?)
       (define us (remove* (list itself) (map cddr (or (multiples by shapes whole?) '()))))
       (and (pair? us) (andmap (lambda (u) (direction? u v shapes)) us) (cons v us)))
     (or (found (lambda (u) #t)) (found (lambda (u) (not (match u [`(,(or '+ '-) . ,_) #t] [_ #f])))))]
    [_ #f]))

;; What a sweep updates V along: DIRECTION, a vector of LENGTH elements, for each of the COUNT values of the index %J
;; in it, the rows of a matrix say; or a single one, without %J, and COUNT is #f.  A sweep may have several, one
;; block of coefficients for each.
;;[ja] 更新の向き(長さはどれも LENGTH)。添字 %J を含む向きは COUNT 本(行列の行など)、含まないものは 1 本だけで COUNT は #f。
;;[ja] 1 つのループが、いくつもの行列やベクトルに沿って更新してもよい(係数のブロックごとに 1 つ)。
(struct design (direction count length) #:transparent)
(define (direction d j) (subst '%J j (design-direction d)))
;; the axis that the directions are counted on, if there is one, and the index J on it
(define (directions d) (if (design-count d) (list (design-count d)) '()))
(define (at-direction d j) (if (design-count d) (list j) '()))
;; Which of DESIGNS has the direction U, and the index of it there, (DESIGN J ..), or #f
(define (place u designs)
  (define indices (remove-duplicates (walk-collect (lambda (x) (or (symbol? x) (exact-nonnegative-integer? x))) u)))
  (for*/or ([d designs] [js (if (design-count d) (map list indices) '(()))])
    (and (same-value? (foldl (lambda (j u) (subst j '%J u)) u js) (design-direction d)) (cons d js))))
;; The designs that have the directions US, those of several directions first, or #f.  Of what changes in the sweep, CHANGING, a
;; direction may have one index in it: one along declared axes, or that of a loop, COORDS.  ALONG is how long V is, or its rows, #f: not known.
(define (designs-of us along shapes changing coords)
  (define all
    (for/list ([u us])
      (define n (if (eq? u '%1) along (extent-of u shapes)))
      (match (set->list (set-intersect (free-symbols u) changing))
        ['() (and n (design u #f n))]
        [(list j) (let ([count (or (axis-length j u shapes) (hash-ref coords j #f))]) (and n count (design (subst j '%J u) count n)))]
        [_ #f])))
  (and (andmap values all)
       (let-values ([(several single) (partition design-count all)])
         (for/fold ([made '()] #:result (reverse made)) ([d (append several single)])
           (if (place (design-direction d) made) made (cons d made))))))
;; E, in which the vector of ones, which has N elements, is no factor of an array any more, and their sum is their number
(define (without-ones e n shapes)
  (define (array? x) (or (memq x '(%1 %V)) (not (one-number? x shapes))))
  (let walk ([e e])
    (match (if (list? e) (map walk e) e)
      [(or `(* ,x %1) `(* %1 ,x)) #:when (array? x) x]
      [`(/ %1 ,x) #:when (array? x) `(/ 1.0 ,x)]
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
(define (value-of term k r) (subst '%V r (subst '%K k term))) ; in this order: R may have %K in it
;; A part of what is made element by element, of (* w (row x j)) in the place of V, is made of the slices of the arrays: the
;; layer knows no other, and a sub of declared arrays only
;;[ja] 要素ごとの演算で作ったベクトルの一部分は、もとの配列それぞれの一部分から作る。配列の層が知っているのは、配列の slice と、
;;[ja] 宣言された名前の sub だけ。
(define (slices-inside e shapes)
  (tree-map (lambda (e)
              (match e
                [(or (list 'slice u is ...) (and (list 'sub u is ...) (list _ _ _ _)))
                 (let inside ([u u])
                   (match u
                     [`(,(and op (or '+ '- '* '/ 'scale)) ,us ...) `(,op ,@(map inside us))]
                     [_ (if (or (eq? u '%1) (not (one-number? u shapes))) `(slice ,u ,@is) u)]))]
                [_ e]))
            e))
;; A context: the block E of the sweep, its family, and the index of its value
;; in the family's memo: what the reading is indexed by, and the coordinate.
(struct context (e family index))

;; What the sweep asks of V: its maximal contexts, in the order they stand in, those of no
;; block around them; its squares; and the tests under which the memos of them and the kernels may be made, #f if they may not.  A
;; block is a context when it is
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
;;[ja] 2 乗和(square)と、メモや核をループの前に作ってよい条件も返す。作ってはいけなければ、条件は #f。
(define (asked-of-v sweep v reading? fixed designs shapes changing firsts)
  (define coords (coordinates sweep))
  (define bound (binders sweep))
  (define written (written-vars sweep))
  ;; what E has in it that changes, apart from the reading R of V
  (define (moving e r) (set->list (set-intersect (free-symbols (subst r '%V e)) (set-union written bound))))
  (define (context-of e)
    (define r (and (pair? e) (pure? e) (eqv? 1 (degree e v)) (reading e v reading?)))
    (define at (if (pair? r) (cddr r) '()))
    (define term (and r (subst r '%V e)))
    (match (if r (moving e r) 'none)
      ['() (context e (family term #f) at)]
      [(list k)
       (define n (and (not (set-member? written k)) (or (axis-length k term shapes) (hash-ref coords k #f))))
       (and n (still? n (set-union written bound)) (context e (family (subst k '%K term) n) (append at (list k))))]
      [_ #f]))
  (define (square-in e)
    (define s (and (null? fixed) (force squares-hold?) (pair? e) (pure? e) (square-of e v)))
    (and s (null? (moving e v)) s))
  (define tests '())
  ;; may E be evaluated before the sweep, for all values of the INDICES, which go over the axes NS?  The loops over those
  ;; need no round, nor do the loops over ROWS: where they have none the table is empty
  (define (early? e indices ns loops tested? [rows '()])
    (define ts (tests-for-early e loops tested? (append rows indices) (for/fold ([h coords]) ([i indices] [n ns]) (hash-set h i n)) shapes changing))
    (when (and ts tests) (set! tests (append tests ts)))
    (and ts #t))
  ;; The memo of a context has all the rows of V in it, and is made of each: (row V T).  The number K of the one that the
  ;; sweep reads may be that of a row of weights as well, and there it is K for all of them.
  ;;[ja] メモは V のすべての行について作る。掃引が読む行の番号 K が重みの行 (row W K) にも使われているときは、そちらは K のままで、
  ;;[ja] K がその軸の中にあるとは限らない(ループが 1 回も回らなければ、元のプログラムはその行を読まない)。
  (define (memo-early? c loops tested?)
    (match-define (context e f index) c)
    (define-values (at k) (split-at index (length fixed)))
    (define ts (map (lambda (_) (gensym 't)) at))
    (define r (reading e v reading?))
    (early? (value-of (family-term f) (if (null? k) '%K (car k)) (if (null? at) r `(,(car r) ,v ,@ts)))
            (append ts k) (append fixed (axes f)) loops tested? at))
  (define-values (contexts squares)
    (partition context?
      (let go ([e sweep] [loops '()] [tested? #f] [firsts firsts])
        (define c (context-of e))
        (define s (and (not c) (square-in e)))
        (cond [(and c (memo-early? c loops tested?)) (list c)]
              [(and s (early? e '() '() loops tested?)) (list s)]
              [(update-of e v shapes)
               => (lambda (u)
                    (match-define (cons d js) (place (update-direction u) designs))
                    (define j (match js [(list (? symbol? j)) j] [_ '%J]))
                    (unless (early? (direction d j) (at-direction d j) (directions d) loops tested?) (set! tests #f))
                    (go (update-amount u) loops tested? firsts))]
              [else (append-map (lambda (p) (apply go p)) (parts-in e loops tested? firsts))]))))
  (values contexts squares (and tests (remove-duplicates tests))))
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
;; diagonal already hoisted -- the quadratic rides on the linear.  So it is with
;; weights, sum_i w_i v_i^2, and with a vector that moves as v does, z - v.

(define (sq-norm-identity-holds?)
  (let* ([v (vector 3.0 1.0 2.0 0.0)] [u (vector 1.0 -1.0 1.0 -1.0)] [w (vector 1.0 0.5 2.0 4.0)]
         [d 0.25]
         [dot (lambda (a b) (for/sum ([x a] [y b] [w w]) (* w x y)))]
         [v2 (for/vector ([x v] [y u]) (- x (* d y)))]
         [lhs (dot v2 v2)]
         [rhs (+ (dot v v) (* -2.0 d (dot u v)) (* d d (dot u u)))])
    (< (abs (- lhs rhs)) 1e-12)))

(define squares-hold? (delay (sq-norm-identity-holds?)))
;; E of the sweep is the sum of the squares of R, the vector V or one that moves by it, or against it where SIGN is -1, times the weights W, #f
;; if there are none
(struct square (e r sign w))
(define (square-of e v)
  (define (moves? x) (not (eqv? 0 (degree x v))))
  (match-define (cons over under) (factors (match e [`(array-sum ,p) p] [`(array-dot ,a ,b) `(* ,a ,b)] [_ 1.0])))
  (define-values (rs ws) (partition moves? over))
  (match rs
    [(list r again) #:when (and (same-value? r again) (not (ormap moves? under)))
     (match (linear-part r v)
       [(cons sign (== v)) (square e r sign (and (pair? (append ws under)) (quotient-of ws under)))]
       [_ #f])]
    [_ #f]))

;; ---------------- the derivation ----------------

(define (range-fors is ns body)
  (foldr (lambda (i n b) `(range-for (,i ,n) ,b)) body is ns))

;; The sweep with its scratch V differenced away, or #f: every mention of V in
;; it has to be an update, a context, or a square of the catalog.  SHAPES
;; are those that are declared, (NAME (EXTENT ..)), of vectors, too.  X's says how many
;; directions there are, and V's how many rows a matrix scratch has: the
;; memos and the kernels are made in these sizes, so an index that is in X, or
;; in V, is in them.  RESTORE?: V is read when the sweep is over.  ONLY-IF is
;; given the tests that the result needs (tests-for-early; FIRSTS are what variables are where the sweep stands), and PAYS-IF those under
;; which it is likely to be faster: a memo has one element for each direction where V
;; has one for each of its own.
;;[ja] ループ sweep から作業配列 V を差分化で除いたもの。できなければ #f。V の出てくる場所は、更新、文脈、カタログの
;;[ja] 2 乗和のどれかでなければならない。SHAPES は宣言された形で、X の形が方向の数を、V の形が
;;[ja] (行列の作業配列の)行の数を決める。メモと核はこの大きさで作るので、X や V の中を指す添字は、メモの中も指す。
;;[ja] 正しさに要る条件は ONLY-IF に、速くなる見込みの条件(方向の数 < 長さ)は PAYS-IF に渡す。
(define (incrementalize sweep0 v shapes #:restore? [restore? #t] #:changing [changing (seteq)] #:firsts [firsts '()] #:only-if [only-if void] #:pays-if [pays-if void])
  (define sweep (if (assq v shapes) (one-at-a-time sweep0 v shapes) sweep0))
  (match (one-fiber sweep v shapes)
    [(list row by-name as-row)
     (define new (incrementalize (by-name sweep) (car row) (cons row shapes) #:restore? restore? #:changing changing #:firsts firsts
                                 #:only-if (compose only-if as-row) #:pays-if (compose pays-if as-row)))
     (and new (as-row new))]
    [_ (incrementalize-whole sweep v shapes restore? changing firsts only-if pays-if)]))
;; A sweep that has to do with one row (column, fiber) of V alone, (row V K) with a K that stays the same, is the
;; sweep of a vector, and its tables are those of one: the shape of that vector, (NAME (N)), and what gives an
;; expression that name for the row, and the row for the name.  Or #f.
;;[ja] ループが V の 1 行だけを使い、行番号 K がループの間に変わらないなら、その行に名前を付けて 1 本のベクトルの掃引とみなす。
;;[ja] 表も 1 行分で済む。行列全体の掃引として扱うと、全部の行の表を作ってしまう。
(define (one-fiber sweep v shapes)
  (define updates (map car (updates-in sweep v shapes)))
  (define inside (set-union (written-vars sweep) (binders sweep)))
  (match* ((remove-duplicates (for/list ([u updates]) (cons (update-part u) (update-at u)))) (assq v shapes))
    [((list (cons part at)) (list _ ns))
     #:when (and (pair? at) (= (length ns) (+ 1 (length at))) (not (ormap (lambda (i) (set-member? inside i)) at)))
     (define name (gensym v))
     (define (by-name e)
       (match e
         [`(,(== part) ,(== v) ,is ...) #:when (equal? is at) name]
         [(app change-in (change (== part) how (== v) (== at) x)) (change->form (change 'array how name '() (by-name x)))]
         [(? list?) (map by-name e)]
         [_ e]))
     (define (as-row e)
       (match e
         [(== name) `(,part ,v ,@at)]
         [(app change-in (change 'array how (== name) '() x)) (change->form (change part how v at (as-row x)))]
         [(? list?) (map as-row e)]
         [_ e]))
     (and (null? (walk-collect (lambda (x) (eq? x v)) (by-name sweep)))
          (list (list name (list (if (eq? part 'row) (last ns) (car ns)))) by-name as-row))]
    [(_ _) #f]))
(define (incrementalize-whole sweep v shapes restore? changing firsts only-if pays-if)
  (define updates (updates-in sweep v shapes))
  ;; the extents of V that an update leaves alone, and the one that it goes along
  (define-values (fixed along)
    (match* ((remove-duplicates (map (compose update-part car) updates)) (assq v shapes))
      [('(array) #f) (values '() #f)]
      [('(array) (list _ (list n))) (values '() n)]
      [('(row) (list _ ns)) (values (drop-right ns 1) (last ns))]
      [('(col) (list _ ns)) (values (cdr ns) (car ns))]
      [(_ _) (values #f #f)]))
  (define inside (set-union (written-vars sweep) (binders sweep)))
  (define designs (and fixed (designs-of (map (compose update-direction car) updates) along shapes inside (coordinates sweep))))
  (and designs (pair? designs)
       (null? (cdr (remove-duplicates (append (if along (list along) '()) (map design-length designs)))))
       (still? (append fixed (append-map directions designs)) inside)
       (andmap (lambda (u) (= (length (update-at (car u))) (length fixed))) updates)
       ;; a kernel has all the directions in it, so a round has to go along them all, or nearly so; and along a single one again and again
       (for/and ([d designs])
         (for/or ([u updates])
           (and (equal? (car (place (update-direction (car u)) designs)) d)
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
  (define part (update-part (car updates)))
  (define scalings (filter-map (lambda (e) (scaling-of e v shapes part)) (walk-collect pair? sweep)))
  (define matrix? (pair? fixed))
  (define (reading? e)
    (if matrix?
        (match e [`(,(== part) ,(== v) ,(? symbol? is) ...) (= (length is) (length fixed))] [_ #f])
        (eq? e v)))
  (define-values (ctxs squares tests) (asked-of-v sweep v reading? fixed designs shapes changing firsts))
  (define (without e) (without-ones e (design-length (car designs)) shapes))
  ;; what the square S moves by with a step along a direction of D: the products of these with its vector
  (define (dots s d)
    (define u (direction d '%K))
    (family (without `(array-sum (* ,(if (square-w s) `(* ,u ,(square-w s)) u) ,(subst v '%V (square-r s))))) (design-count d)))
  (define (same-square? s t) (same-value? (square-e s) (square-e t)))
  (define (same? f g) (and (equal? (family-extent f) (family-extent g)) (same-value? (family-term f) (family-term g))))
  (define families (remove-duplicates (append (map context-family ctxs) (for*/list ([s squares] [d designs]) (dots s d))) same?))
  (define (mentions-v e) (length (walk-collect (lambda (y) (eq? y v)) e)))
  (cond
    [(and (pair? ctxs) tests
          (= (mentions-v sweep)
             (+ (for/sum ([e (append (map context-e ctxs) (map square-e squares))]) (mentions-v e)) (length updates) (length scalings)))
          ;; || z - s v ||^2 takes more than || z - v ||^2 to tell
          (or (null? scalings) (for/and ([s squares]) (eqv? 1 (degree (square-r s) v)))))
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
     ;; the element of the kernel for the direction J of D, and the coordinate K; the memo moves by it, or against it
     (define (moves f) (linear-part (family-term f) '%V))
     (define (entry d f j k) (without (slices-inside (value-of (cdr (moves f)) k (direction d j)) shapes)))
     ;; what the intercept moves by a step along a row is what the product with that row moves by one of the intercept: one
     ;; kernel, as it is for two families that differ in what does not move
     (define kernels
       (for*/fold ([made '()] #:result (reverse made)) ([d designs] [f families])
         (define shape (kernel-shape d f))
         (define (same-kernel? k)
           (match-define (list d2 f2 _) k)
           (and (equal? shape (kernel-shape d2 f2))
                (or (same-value? (entry d f '%J '%K) (entry d2 f2 '%J '%K))
                    (and (<= (length shape) 1) (same-value? (entry d f '%J '%J) (entry d2 f2 '%J '%J))))))
         (cons (list d f (match (findf same-kernel? made) [(list _ _ g) g] [_ (gensym 'g)])) made)))
     (define (kernel d f) (for/first ([k kernels] #:when (and (equal? (car k) d) (same? (cadr k) f))) (caddr k)))
     ;; B0 accumulates the update coefficients per direction -- the scratch's
     ;; total movement -- and the restore replays that sum once.  A matrix
     ;; scratch needs it COUNT by FIXED.
     (define sqs (for/list ([s (remove-duplicates squares same-square?)]) (cons s (gensym 'sq))))
     (define (length-of-v? s) (and (eq? (square-r s) v) (not (square-w s))))
     (define grows? (not (or (andmap no-growth? scalings) (ormap (compose length-of-v? car) sqs))))
     (define recorded? (or restore? grows? (pair? sqs)))
     (define moved (if recorded? (for/list ([d designs]) (cons d (gensym 'b0))) '()))
     (define (restoring d) (for/first ([u updates] #:when (equal? (car (place (update-direction u) designs)) d)) u))
     ;; where V is scaled: what all the factors come to, for each row of V; and what a memo is where V is 0, which a factor leaves as it is
     ;;[ja] V が定数倍されるとき: これまでの倍率の積(V の行ごと)と、V を含まない項のあるメモの、その項の分。この分は V を何倍しても動かない。
     (define grown (and recorded? (pair? scalings) (gensym 's0)))
     ;; .. and what they may have made of an error in the tables since those were made, if no sum of the squares of V tells how large that is
     (define errors (and grows? (gensym 'e0)))
     (define rests
       (for*/list ([f (if (null? scalings) '() families)] [r (in-value (rest-part (family-term f) '%V))] #:when r)
         (list f (lambda (k) (subst '%K k r)) (gensym 'z))))
     (define jj (gensym 'j))
     (define k1 (gensym 'k))
     (define k2 (gensym 'k))
     (define ts (for/list ([_ fixed]) (gensym 'k)))
     ;; PLACE, in LOOPS, ((INDEX . EXTENT) ..), is given what NEW makes of it
     (define (each loops place new)
       (define assign (match place [`(array-ref . ,at-i) `(array-set! ,@at-i ,(new place))] [`(vector-ref . ,at-i) `(vector-set! ,@at-i ,(new place))]))
       (range-fors (map car loops) (map cdr loops) assign))
     (define rows-of-v (map cons ts fixed))
     (define (along ns) (map (lambda (n) (cons k2 n)) ns))
     ;; what has been recorded for the direction D of M, in all rows AT
     (define (recorded m loops at) (if matrix? `(array-ref ,(cdr m) ,@(map car loops) ,@at) `(vector-ref ,(cdr m) ,@(cell (map car loops)))))
     ;; a sum of squares has a second number, the least that it may be and have its digits; where there are weights, it may be less than 0
     (define (size-of s) (if (square-w (car s)) `(abs (vector-ref ,(cdr s) 0)) `(vector-ref ,(cdr s) 0)))
     (define (least-of s) `(* ,(/ growth-limit) ,(size-of s)))
     ;; the memos c_f[t.., k] = C_f,k [V, or its row t..], one loop per axis, and the squares
     (define from-v
       (append
        (for/list ([m memos])
          (define f (car m))
          (define ks (map (lambda (_) k1) (axes f)))
          (range-fors (append ts ks) (append fixed (axes f))
                      `(array-set! ,(cdr m) ,@(cell (append ts ks)) ,(value-of (family-term f) k1 (if matrix? `(,part ,v ,@ts) v)))))
        (append* (for/list ([s sqs]) `((vector-set! ,(cdr s) 0 ,(square-e (car s))) (vector-set! ,(cdr s) 1 ,(least-of s)))))))
     ;; V as it is now, from what it was when the tables were made
     (define restoration
       (append
        (if grown (list (range-fors ts fixed `(let ((,jj (array-ref ,grown ,@(cell ts)))) ,(change->form (change part 'mul v ts jj))))) '())
        (for/list ([m moved])
          (define d (car m))
          (define js (at-direction d jj))
          (define total (if matrix? `(array-ref ,(cdr m) ,@js ,@ts) `(vector-ref ,(cdr m) ,@(cell js))))
          (define u (direction d jj))
          (range-fors (append js ts) (append (directions d) fixed)
                      (change->form (change part (if (adds? (restoring d)) 'inc 'dec) v ts (if (eq? u '%1) total `(scale ,total ,u))))))))
     ;; the same in the middle of the sweep, and the tables from there on
     (define anew
       `(,@restoration
         ,@(if grown (list (each rows-of-v `(array-ref ,grown ,@(cell ts)) (lambda (_) 1.0))) '())
         ,@(for/list ([m moved]) (let ([loops (along (directions (car m)))]) (each (append loops rows-of-v) (recorded m loops ts) (lambda (_) 0.0))))
         ,@(if errors (list (each rows-of-v `(array-ref ,errors ,@(cell ts)) (lambda (_) 1.0))) '())
         ,@from-v))
     ;; the sweep with its reads from the memos, and its updates made to every family's
     (define (rewritten e)
       (cond [(findf (lambda (c) (equal? (context-e c) e)) ctxs)
              => (lambda (c) `(array-ref ,(memo (context-family c)) ,@(cell (context-index c))))]
             [(findf (lambda (s) (equal? (square-e s) e)) squares) => (lambda (s) `(vector-ref ,(cdr (assoc s sqs same-square?)) 0))]
             [(update-of e v shapes) => maintained]
             [(scaling-of e v shapes part) => scaled]
             [(and (list? e) (not (and (pair? e) (eq? (car e) 'quote)))) (map rewritten e)]
             [else e]))
     ;; a factor of V, or of the rows AT of it, is one of everything that is linear in V
     ;;[ja] V(または V の 1 行)の倍率を、V について一次のものすべてに掛ける。2 乗和には 2 度掛ける。
     (define (scaled c)
       (match-define (change _ how _ at by0) c)
       (define by (rewritten by0))
       (define s (if (or (symbol? by) (number? by)) by (gensym 's)))
       (define ((by-factor s) e) `(,(if (eq? how 'mul) '* '/) ,e ,s))
       (define times (by-factor s))
       (define-values (rows over-rows) (if (null? at) (values ts rows-of-v) (values at '())))
       (define steps
         `(,@(if grown (list (each over-rows `(array-ref ,grown ,@(cell rows)) times)) '())
           ,@(for/list ([m moved])
               (define loops (along (directions (car m))))
               (each (append loops over-rows) (recorded m loops rows) times))
           ,@(for*/list ([q sqs] [i 2]) (each '() `(vector-ref ,(cdr q) ,i) (compose times times))) ; (not S*S: S may be an integer, and that too large for one)
           ,@(for/list ([f families])
               (define loops (along (axes f)))
               (define stays (match (assoc f rests same?) [(list _ _ z) `(array-ref ,z ,@(cell (map car loops)))] [_ #f]))
               (each (append over-rows loops) `(array-ref ,(memo f) ,@(cell (append rows (map car loops))))
                     (if stays (lambda (e) `(+ ,stays ,(times `(- ,e ,stays)))) times)))
           ,@(if (or (not errors) (no-growth? c))
                 '()
                 `(,(each over-rows `(array-ref ,errors ,@(cell rows)) (lambda (e) `(max 1.0 ,((by-factor `(abs ,s)) e))))
                   (if (> ,(if (and matrix? (null? at)) `(array-reduce max 1.0 ,errors) `(array-ref ,errors ,@(cell at))) ,growth-limit)
                       (%anew ,v ,@anew)
                       0)))))
       (if (eq? s by) `(begin ,@steps) `(let ((,s ,by)) ,@steps)))
     (define (maintained u)
       (match-define (update (change _ _ _ at _) amount0 along) u)
       (match-define (cons D js) (place along designs))
       (define amount (rewritten amount0))
       (define d (if (and (cheap? amount) (equal? amount amount0)) amount (gensym 'd)))
       (define (with-v? sign) (eq? (adds? u) (positive? sign))) ; does what moves by V, or against it, get more?
       (define steps
         `(;; the total movement along this direction, for the restore: the sum of
           ;; the update's own coefficients, whatever they are made of
           ,@(for/list ([m moved] #:when (equal? (car m) D))
               (define with (if (eq? (adds? u) (adds? (restoring D))) '+ '-))
               (if matrix?
                   `(array-set! ,(cdr m) ,@js ,@at (,with (array-ref ,(cdr m) ,@js ,@at) ,d))
                   `(vector-set! ,(cdr m) ,@(cell js) (,with (vector-ref ,(cdr m) ,@(cell js)) ,d))))
           ;; the quadratic memos first: each reads its dot memo BEFORE that one's own update
           ,@(append*
              (for/list ([s sqs])
                (define f (dots (car s) D))
                `((vector-set! ,(cdr s) 0
                    (+ (vector-ref ,(cdr s) 0)
                       (+ (* (* ,(if (with-v? (square-sign (car s))) 2.0 -2.0) ,d) (array-ref ,(memo f) ,@(cell js)))
                          (* (* ,d ,d) (array-ref ,(kernel D f) ,@(cell (append js js)))))))
                  (vector-set! ,(cdr s) 1 (max (vector-ref ,(cdr s) 1) ,(least-of s))))))
           ;; an update of one row changes that row of the memo, for every coordinate
           ,@(for/list ([f families])
               (define ks (map (lambda (_) k2) (axes f)))
               (range-fors ks (axes f) `(,(if (with-v? (car (moves f))) 'array-inc! 'array-dec!) ,(memo f) ,@(cell (append at ks))
                                         (* (array-ref ,(kernel D f) ,@(cell (append js ks))) ,d))))
           ,@(match (for/list ([s sqs]) `(< ,(size-of s) (vector-ref ,(cdr s) 1)))
               ['() '()]
               [(list lost) `((if ,lost (%anew ,v ,@anew) 0))]
               [losts `((if (or ,@losts) (%anew ,v ,@anew) 0))])))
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
              (same-value? (entry d f '%J '%K) (entry d2 f2 '%K '%J))))
       (range-fors at (kernel-shape d f)
                   `(array-set! ,g ,@(cell at)
                                ,(cond [(transposed? (list d f g)) (entry d f k2 k1)]
                                       [(findf transposed? before) => (lambda (other) `(array-ref ,(caddr other) ,k2 ,k1))]
                                       [else (entry d f k1 k2)]))))
     ;; the restoration behind the sweep: only where someone can see V afterwards
     (define at-the-end (if restore? restoration '()))
     ;; the value of the sweep is that of the block
     (define value (gensym 'value))
     (define own (remove-duplicates kernels #:key caddr))
     (define fills (for/list ([k own] [i (in-naturals)]) (made (car k) (cadr k) (caddr k) (take own i))))
     ;; the ones, where a kernel is made of them after all
     (define ones (if (null? (walk-collect (lambda (x) (eq? x '%1)) fills)) '() (list (gensym 'ones))))
     `(let (,@(for/list ([x ones]) `(,x (make-vector ,(design-length (car designs)) 1.0)))
            ,@(for/list ([s sqs]) `(,(cdr s) (make-vector 2 0.0)))
            ,@(for/list ([x (filter values (list grown errors))]) `(,x (make-vector (* ,@(cells fixed)) 1.0)))
            ,@(for/list ([r rests]) `(,(caddr r) (make-vector (* ,@(cells (axes (car r)))) 0.0)))
            ,@(for/list ([m moved]) `(,(cdr m) (make-vector (* ,@(cells (append (directions (car m)) fixed))) 0.0)))
            ,@(for/list ([k own]) `(,(caddr k) (make-vector (* ,@(cells (kernel-shape (car k) (cadr k)))) 0.0)))
            ,@(for/list ([m memos]) `(,(cdr m) (make-vector (* ,@(memo-shape (car m))) 0.0))))
        (with-arrays (,@(for/list ([x ones]) `(,x (,(design-length (car designs)))))
                      ,@(for/list ([x (filter values (list grown errors))]) `(,x ,(cells fixed)))
                      ,@(for/list ([r rests]) `(,(caddr r) ,(cells (axes (car r)))))
                      ,@(for/list ([k own]) `(,(caddr k) ,(cells (kernel-shape (car k) (cadr k)))))
                      ,@(for/list ([m memos]) `(,(cdr m) ,(memo-shape (car m))))
                      ,@(if matrix? (for/list ([m moved]) `(,(cdr m) (,@(directions (car m)) ,@fixed))) '()))
          ,@(if (null? ones) fills (subst '%1 (car ones) fills))
          ,@from-v
          ,@(for/list ([r rests])
              (match-define (list f at-k z) r)
              (define ks (map (lambda (_) k1) (axes f)))
              (range-fors ks (axes f) `(array-set! ,z ,@(cell ks) ,(at-k k1))))
          ,@(cond [(not (has-value? sweep)) `(,maintained-sweep ,@at-the-end 0)]
                  [(null? at-the-end) (list maintained-sweep)]
                  [else `((let ((,value ,maintained-sweep)) ,@at-the-end ,value))])))]
    [else #f]))

;; May AMOUNT be written several times?  Arithmetic may; a call of a function
;; gets a name.
(define (cheap? e)
  (or (symbol? e) (number? e)
      (and (pair? e) (memq (car e) '(+ - * / vector-ref array-ref)) (andmap cheap? (cdr e)))))
