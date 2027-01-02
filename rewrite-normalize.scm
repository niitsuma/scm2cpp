#lang racket
;;;; The normalization half of the fixpoint driver: cost-neutral
;;;; rewrites that expose const folds the improvement rules can then
;;;; table.  Nothing here decides representation; it only changes what
;;;; a fold looks like.
;;;;
;;;; Inlining.  A pure fill loop
;;;;     (range-for (w P) (range-for (i N) (array-set! xd w i E)))
;;;; defines xd elementwise, and a read of xd inside a fold candidate
;;;; may take the definition's place.  A scalar read substitutes
;;;; directly.  A row read (row xd j) needs the element expression
;;;; re-expressed as a whole-vector view, and the existing algebra
;;;; already has the words for it: a shifted read ps[i+c] over extent N
;;;; is (slice ps c (+ c N)), a scalar factor is scale, and +/- carry
;;;; over.  The moving-average column (ps[t] - ps[t-w])/w comes out as
;;;; scale of a difference of two slices.  Only reads whose index is the
;;;; loop variable plus an invariant offset qualify; anything else refuses.
;;;; One form is new, and the lowering's alone, which takes it away again:
;;;; (windows V LO HI N), the N numbers V[LO+k] + .. + V[HI+k-1], is what the
;;;; sum over a window that moves with the element is as a vector.
;;;;
;;;; Distribution.  Inside each fold body, elementwise products
;;;; distribute over +/- and scale pulls out; the sum then pushes
;;;; through what remains.  On the inlined Gram element the four
;;;; lag-sum terms of the covariance kernel's build-S appear, each an
;;;; (array-sum (* (slice ps a ..) (slice ps b ..))) ready for the
;;;; improvement rules to table.  Distribution is exact over the reals
;;;; and reassociates floating point, the same standing the memo rules
;;;; have: same value, different rounding.
;;;;
;;;; The licence to use any of this is numeric, not syntactic: a
;;;; self-test inlines and normalizes a small concrete instance and
;;;; compares against direct evaluation, and every entry point refuses
;;;; when it fails -- the same arrangement the squared-norm catalog
;;;; entry uses.

(require (only-in (file "rewrite-incremental.scm") free-symbols pure? pure-heads)
         (only-in (file "out-of-sight.scm") mentions binders written-in? only-a-value?)
         (only-in (file "sexp-walk.scm") walk-collect subst tree-map))

(provide collect-fill-defs fill-of after-fill inline-normalize inlined normalized normalize-fold elem->vexpr)

;; ---------------- fill-loop definitions ----------------

;; A definition is (name (index ...) (extent ...) elem-expr): a straight
;; range-for nest of any rank whose single statement sets name at
;; exactly the nest's binders, in order.  FILL-OF tells whether the statement S
;; is that of the array A: one more loop around it is not, it may have no round.
;;[ja] (fill-of s a) は、文 s が配列 a を埋める充填そのものか。外側にもう 1 つループがあれば、それは 1 回も回らないかもしれないので違う。
(define (fill-of s a) (match (parse-fill s) [(cons (== a) _) #t] [_ #f]))
(define (parse-fill s)
  (let loop ([s s] [is '()] [ns '()])
    (match s
      [`(range-for (,(? symbol? i) ,n) ,inner)
       (loop inner (cons i is) (cons n ns))]
      [`(,(or 'vector-set! 'array-set!) ,(? symbol? a) ,idx ... ,e)
       (and (pair? is)
            (equal? idx (reverse is))
            (pure? e)
            (list a (reverse is) (reverse ns) e))]
      [_ #f])))

;; The definitions in STMTS that hold wherever their array is read: nothing
;; else writes it, everything that mentions it runs after the fill, and
;; there what the element is made of is still the same.
;;[ja] 充填が「定義」になる場合だけを集める。その配列をほかの文が書かず、読む文はすべて充填のあとに動き、
;;[ja] そのあいだ要素の式が読むものが変わらないとき。
(define (collect-fill-defs stmts) (map car (fills-that-define stmts)))
;; what runs after the fill that defines the array A
(define (after-fill stmts a)
  (for/or ([d (fills-that-define stmts)]) (and (eq? (caar d) a) (cdr d))))
(define (fills-that-define stmts)
  (for*/list ([s (statements stmts)] [d (in-value (parse-fill (car s)))] #:when (and d (defines? d (cdr s) stmts)))
    (cons d (cdr s))))
(define (defines? d after stmts)
  (match-define (list a is ns e) d)
  (define bound (binders after))
  (and (= (mentions a stmts) (+ 1 (mentions a after)))
       (zero? (mentions a (cons ns e)))
       (not (written-in? after a))
       (for/and ([x (free-symbols (cons ns e))] #:unless (or (memq x is) (set-member? pure-heads x)))
         (not (or (set-member? bound x) (written-in? after x))))))
;; every statement in the lists of statements of STMTS, with those that run
;; after it whenever it does: what follows in its list and, where that is no
;; loop's and no choice's, in the list around that
;;[ja] 文と、その文が動けば必ずそのあとに来る文の列の組。外側の並びに続くのは、ループの本体や条件の枝でないときだけ。
(define (statements stmts)
  (let walk ([ss stmts] [around '()])
    (match ss
      [(cons s more)
       (define after (append more around))
       (append (list (cons s after))
               (match s
                 [`(begin ,es ...) (walk es after)]
                 [`(,(or 'let 'let* 'with-arrays) ,(? list?) ,es ...) (walk es after)]
                 [`(,(or 'range-for 'when 'unless) ,_ ,es ...) (walk es '())]
                 [`(do ,_ ,_ ,es ...) (walk es '())]
                 [`(if ,_ ,arms ...) (append-map (lambda (e) (walk (list e) '())) arms)]
                 [_ '()])
               (walk more around))]
      [_ '()])))

;; ---------------- shifted reads become slices ----------------

;; The index must be the element variable plus an invariant offset:
;; occurrences of i exactly once, never under a *, /, or the right arm
;; of a -, so the coefficient is one.  The offset is the index with i
;; at zero.
(define (shift-offset idx i)
  (define (occurrences e)
    (length (walk-collect (lambda (x) (eq? x i)) e)))
  (define (coeff-one? e)
    (match e
      [(== i) #t]
      [`(+ ,a ,b) (if (> (occurrences a) 0) (coeff-one? a) (coeff-one? b))]
      [`(- ,a ,b) (and (= 0 (occurrences b)) (coeff-one? a))]
      [_ #f]))
  (define (simp e)
    (match e
      [`(+ ,a 0) (simp a)] [`(+ 0 ,a) (simp a)] [`(- ,a 0) (simp a)]
      [`(,op ,a ,b) `(,op ,(simp a) ,(simp b))]
      [_ e]))
  (and (= 1 (occurrences idx)) (coeff-one? idx)
       (simp (subst i 0 idx))))

;; Element expression to whole-vector view over extent n: reads of the
;; element variable become slices, invariant factors become scale, and the
;; rest of the arithmetic carries through, element by element, with the numbers
;; that are the same for all.  #f whenever a shape outside that language shows up.  DIMS
;; are the declared shapes: a row or a column is as long as its axis, so
;; where n is anything else there is no view.  The factors are evaluated once then, so
;; they may do nothing but give a value.  WINDOWS? is for who knows the form windows.
;;[ja] 要素の式を、長さ n のベクタ全体の式に直す。四則演算は要素ごとの演算として残す。dims は宣言された形。行や列の長さは
;;[ja] 軸の長さなので、n がそれと違うとき(軸の一部だけのループ)はベクタの式にならない。全要素に共通の係数は 1 回しか計算されなく
;;[ja] なるので、副作用があってもならない。
(define (elem->vexpr e i n [dims '()] #:windows? [windows? #f])
  (define (invariant? x) (null? (walk-collect (lambda (y) (eq? y i)) x)))
  (define (whole? v axis) (match (assq v dims) [(list _ (? pair? ns)) (equal? (axis ns) n)] [_ #f]))
  (let go ([e (and (only-a-value? e) e)])
    (match e
      [`(vector-ref ,(? symbol? v) ,idx)
       (let ([c (shift-offset idx i)])
         (and c `(slice ,v ,c (+ ,c ,n))))]
      [`(array-sum (slice ,(? symbol? v) ,lo ,hi)) #:when windows?
       (let ([a (shift-offset lo i)] [b (shift-offset hi i)])
         (and a b `(windows ,v ,a ,b ,n)))]
      ;; a two-axis read whose first index stays put and whose second
      ;; is exactly the element variable is one row of the array
      [`(array-ref ,(? symbol? v) ,js ... ,idx)
       #:when (and (pair? js) (eq? idx i) (andmap invariant? js) (whole? v last))
       `(row ,v ,@js)]
      ;; the first index moving and the rest fixed is one column of a
      ;; matrix (a design stored n rows of p read a column at a time)
      ;; or a fiber of a tensor down its leading axis
      [`(array-ref ,(? symbol? v) ,idx ,js ...)
       #:when (and (pair? js) (eq? idx i) (andmap invariant? js) (whole? v first))
       `(col ,v ,@js)]
      ;; (* a b c) is (* (* a b) c), and (- a) a multiple of a
      [`(,(and op (or '+ '- '* '/)) ,a ,b ,c ,more ...) (go `(,op (,op ,a ,b) ,c ,@more))]
      [`(- ,a) (go `(* -1 ,a))]
      [`(/ ,a) (go `(/ 1.0 ,a))]
      [`(* ,(? invariant? s) ,a) (let ([va (go a)]) (and va `(scale ,s ,va)))]
      [`(* ,a ,(? invariant? s)) (let ([va (go a)]) (and va `(scale ,s ,va)))]
      [`(/ ,a ,(? invariant? s))
       (let ([va (go a)]) (and va `(scale (/ 1.0 ,s) ,va)))]
      [`(,(and op (or '+ '- '/)) ,(? invariant? s) ,a) (let ([va (go a)]) (and va `(,op ,s ,va)))]
      [`(,(and op (or '+ '-)) ,a ,(? invariant? s)) (let ([va (go a)]) (and va `(,op ,va ,s)))]
      ;; both operands move with the element: elementwise
      [`(,(and op (or '+ '- '* '/)) ,a ,b) (let ([va (go a)] [vb (go b)]) (and va vb `(,op ,va ,vb)))]
      [_ #f])))

;; ---------------- inlining reads of defined arrays ----------------

;; A bare array symbol inside a fold body is a whole-vector operand --
;; the scalar positions there are scale's first argument and index
;; expressions, and the walk never descends into either.  When such a
;; symbol has a rank-one fill definition, its whole-vector view takes
;; its place: resid filled by resid[i] = y[i] becomes (slice y 0 n).
;; A definition with no expressible view stays bare; the downstream
;; lowering then refuses and the speculation rolls back, so nothing
;; is poisoned by leaving it.
(define (inline-bare expr defs dims)
  (define (view a)
    (match (assq a defs)
      [(list _ (list i) (list n) el) (elem->vexpr el i n dims #:windows? #t)]
      [_ #f]))
  (define (vex e)
    (match e
      [(? symbol? a) (or (view a) e)]
      [`(scale ,s ,v) `(scale ,s ,(vex v))]
      [`(,(and op (or '+ '- '*)) ,a ,b) `(,op ,(vex a) ,(vex b))]
      [_ e]))
  (tree-map
   (lambda (x)
     (match x
       [`(array-sum ,b) `(array-sum ,(vex b))]
       [`(array-dot ,a ,b) `(array-dot ,(vex a) ,(vex b))]
       [_ x]))
   expr))

;; Replace reads of defined arrays inside EXPR: scalar reads substitute
;; the element expression, row reads substitute its whole-vector view.
;; A row read that cannot be viewed poisons the result (#f): a half
;; inlined fold is not worth normalizing.
(define (inline-defs expr defs dims)
  (define failed #f)
  (define out
    (tree-map
     (lambda (x)
       (match x
         [`(,(or 'vector-ref 'array-ref) ,(? symbol? a) ,idx ...)
          (match (assq a defs)
            [(list _ ivars _ e)
             #:when (= (length ivars) (length idx))
             (for/fold ([r e]) ([v ivars] [ix idx]) (subst v ix r))]
            [_ x])]
         [`(row ,(? symbol? a) ,j)
          (match (assq a defs)
            [(list _ (list w i) (list _ n) e)
             (or (elem->vexpr (subst w j e) i n dims #:windows? #t)
                 (begin (set! failed #t) x))]
            [_ x])]
         [_ x]))
     expr))
  (and (not failed) out))

;; ---------------- distribution ----------------

;; One bottom-up pass of the vector-algebra rules; iterate to fixpoint.
;; The rules only see vexpr shapes -- scale heads, elementwise
;; products, sums pushed over +/- -- so scalar arithmetic elsewhere in
;; the expression is left exactly as written.
(define (norm-step e)
  (tree-map
   (lambda (x)
     (match x
       [`(array-dot ,u ,v) `(array-sum (* ,u ,v))]
       [`(array-sum (+ ,a ,b)) `(+ (array-sum ,a) (array-sum ,b))]
       [`(array-sum (- ,a ,b)) `(- (array-sum ,a) (array-sum ,b))]
       [`(array-sum (scale ,s ,v)) `(* ,s (array-sum ,v))]
       [`(* (scale ,s ,u) ,v) #:when (vexprish? v) `(scale ,s (* ,u ,v))]
       [`(* ,u (scale ,s ,v)) #:when (vexprish? u) `(scale ,s (* ,u ,v))]
       [`(* (- ,a ,b) ,v) #:when (vexprish? v) `(- (* ,a ,v) (* ,b ,v))]
       [`(* ,u (- ,a ,b)) #:when (vexprish? u) `(- (* ,u ,a) (* ,u ,b))]
       [`(* (+ ,a ,b) ,v) #:when (vexprish? v) `(+ (* ,a ,v) (* ,b ,v))]
       [`(* ,u (+ ,a ,b)) #:when (vexprish? u) `(+ (* ,u ,a) (* ,u ,b))]
       [_ x]))
   e))

;; What keeps the product rules off scalar arithmetic: the other factor
;; must be recognizably a vector -- a view, a scale, or arithmetic on
;; such.  A bare symbol is not enough to tell, so bare-symbol products
;; are left alone; the fold shapes the derivation makes always carry a
;; view on at least one side.
(define (vexprish? e)
  (match e
    [`(,(or 'slice 'windows 'row 'col 'sub 'scale) ,_ ...) #t]
    [`(,(or '+ '- '*) ,a ,b) (or (vexprish? a) (vexprish? b))]
    [_ #f]))

(define (normalize-fold e)
  (let loop ([e e] [fuel 200])
    (let ([e2 (norm-step e)])
      (if (or (equal? e2 e) (zero? fuel)) e2 (loop e2 (sub1 fuel))))))

;; ---------------- the numeric licence ----------------

;; Direct evaluation of the algebra subset on Racket vectors, enough to
;; compare a fold against its normalized form on concrete data.
(define (veval e env)
  (define (ref v) (cond [(assq v env) => cdr] [else v]))
  (match e
    [(? number?) e]
    [(? symbol?) (ref e)]
    [`(slice ,v ,lo ,hi)
     (let ([x (veval v env)] [l (veval lo env)] [h (veval hi env)])
       (for/vector ([k (in-range l h)]) (vector-ref x k)))]
    [`(windows ,v ,lo ,hi ,n)
     (let ([x (veval v env)] [l (veval lo env)] [h (veval hi env)])
       (for/vector ([k (veval n env)]) (for/sum ([t (in-range (+ l k) (+ h k))]) (vector-ref x t))))]
    [`(scale ,s ,v)
     (let ([a (veval s env)] [x (veval v env)])
       (vector-map (lambda (t) (* a t)) x))]
    [`(array-sum ,v) (for/sum ([t (veval v env)]) t)]
    [`(vector-ref ,v ,i) (vector-ref (veval v env) (veval i env))]
    [`(,(and op (or '+ '- '* '/)) ,a ,b)
     (let ([x (veval a env)] [y (veval b env)]
           [f (case op [(+) +] [(-) -] [(*) *] [(/) /])])
       (if (and (vector? x) (vector? y))
           (vector-map f x y)
           (f x y)))]))

;; The self-test: a two-column moving-average design over a concrete
;; prefix-sum vector, and over one of prices, each element the sum of a
;; window; the naive dot of two rows against the inlined,
;; normalized fold.  Exact over the reals, reassociated in floating
;; point, so the comparison carries a tolerance.
(define normalize-usable?
  (delay
    (with-handlers ([(lambda _ #t) (lambda _ #f)])
      (for/and ([times-w+1 '((- (vector-ref ps (+ 3 i)) (vector-ref ps (- (+ 3 i) (+ w 1))))
                             (array-sum (slice ps (- (+ 3 i) w) (+ (+ 3 i) 1))))])
        (let* ([ps #(0.0 1.0 3.0 4.0 8.0 9.0 13.0 15.0)]
               [nobs 4]
               [elem `(/ ,times-w+1 (* 1.0 (+ w 1)))]
               [defs (list (list 'xd '(w i) (list 4 nobs) elem))]
               [naive
                (lambda (j k)
                  (for/sum ([i (in-range nobs)])
                    (* (veval (subst 'i i (subst 'w j elem))
                              `((ps . ,ps)))
                       (veval (subst 'i i (subst 'w k elem))
                              `((ps . ,ps))))))]
               ;; the licence must not force itself: build the normalized
               ;; form from the parts, not through the gated entry point
               [inl (inlined '(array-sum (* (row xd j) (row xd k))) defs)]
               [norm (and inl (normalize-fold inl))])
          (and norm
               (for*/and ([j (in-range 3)] [k (in-range 3)])
                 (let ([a (naive j k)]
                       [b (veval norm `((ps . ,ps) (j . ,j) (k . ,k)))])
                   (< (abs (- a b)) (* 1e-9 (max 1.0 (abs a))))))))))))

;; EXPR with what the definitions cover in the place of the arrays they
;; define; #f where a row cannot become a view.
(define (inlined expr defs [dims '()])
  (inline-defs (inline-bare expr defs dims) defs dims))

;; The entry point: inline what the definitions cover, distribute, and
;; only under the licence.  #f refuses -- unknown read shapes, a row
;; that cannot become a view, or a failed self-test.
(define (inline-normalize expr defs [dims '()])
  (let ([e (inlined expr defs dims)])
    (and e (normalized e expr))))
;; E distributed; EXPR is what it was before the rows were in their place
(define (normalized e [expr e])
  (let ([out (normalize-fold e)])
    (and (or (equal? expr out) (force normalize-usable?))
         out)))
