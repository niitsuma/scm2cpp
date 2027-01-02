#lang racket
;;;; The array-algebra derivation as a translator pass (--derive).
;;;;
;;;; rewrite-driver.scm derives the covariance form of a coordinate
;;;; descent -- raise the loops to the algebra, difference the memoised
;;;; context, merge and lower the tables -- from a statement list, given
;;;; which vectors are scratches (the residual) and which hold
;;;; coefficients, and given the shapes of the arrays.  This module is
;;;; the glue that finds those in a source file so the translator can
;;;; run the derivation without being told:
;;;;
;;;;   shapes      a (with-arrays DECLS BODY ...) in a function body
;;;;               declares them; rank two and up are dims, rank one
;;;;               are extents.  A function without one is left alone:
;;;;               nothing in a flat vector-ref tells the raiser that
;;;;               x[j*n+i] is a row of a p-by-n matrix.
;;;;   scratch     the vector an update site decrements (or increments)
;;;;               by a scaled row -- (array-dec! V (scale D (row X J)))
;;;;               once the loops are raised, or that row times weights -- and the coefficients the vector
;;;;               written at the same coordinate J.  All the scratches
;;;;               are offered at once, and if nothing comes of that each
;;;;               candidate pair; the first the driver differences is
;;;;               kept.
;;;;   place       every with-arrays that is a statement is derived by
;;;;               itself, in an arm of a test or in a loop, too; one in
;;;;               a loop with the loop around it if that can be, for
;;;;               then its tables are made once.  Each has the tests in
;;;;               front of it under which it is the faster one, by the
;;;;               shapes and by the number of rounds, and two
;;;;               sweeps that are so under different tests are two.
;;;;   liveness    the caller says which parameters are outputs; a
;;;;               scratch that is one, or a variable of the top level,
;;;;               or that a statement after the with-arrays reads, is
;;;;               restored at the end, and a fill nothing outside
;;;;               reads is dead.
;;;;   names       the rules go by names.  A body whose arrays are read
;;;;               or written by other names too, or in a function that
;;;;               it calls, is left alone (out-of-sight.scm).
;;;;
;;;; The pass runs on the source as written, before macro expansion,
;;;; because that is where with-arrays still stands: the derived body
;;;; goes back under the same declaration, and the tables the driver
;;;; introduces carry their own nested with-arrays, so the ordinary
;;;; expansion that follows lowers both.  The rules know one spelling of
;;;; a loop, a sum and an index.  derive-program gives them the program
;;;; in that one (one-spelling.scm), and a function that they have no
;;;; use for goes on as it was written.

(require (only-in (file "rewrite-driver.scm") derive-fixpoint/log counts)
         (only-in (file "rewrite-lagsum.scm") never-negative?)
         (only-in (file "rewrite-incremental.scm") free-symbols first-round directions-in)
         (only-in (file "array-terms.scm") factors quotient-of extent-of)
         (only-in (file "rewrite-raise.scm") raise-loops range-fors)
         (only-in (file "out-of-sight.scm")
                  mentions binders names-apart? names-written in-function changed-out-of-sight? used-out-of-sight?
                  written-vars written-in?)
         (only-in (file "sexp-walk.scm") walk-collect)
         (only-in (file "array-macros.scm") layer-macros)
         (only-in (file "rewrite-invariant.scm") hoist-invariant-products memo-invariant-calls)
         (only-in (file "one-spelling.scm") in-one-spelling)
         (only-in (file "rewrite-cost.scm") program-cost poly<? outlays less-than expr->poly)
         (only-in (file "rewrite-blas.scm") blas-mode))

(provide derive-enabled? derive-program derive-forms derive-log side-marks)

(define (derive-enabled?)
  (equal? (getenv "SCM2CPP_DERIVE") "1"))

;; What fired, per function, in the last program derived: an alist
;; (fname . log) for the report on stderr and for tests.
(define derive-log (make-parameter '()))

;; ---- shapes from with-arrays ----

(define (decl-dims decls)
  (for/list ([d decls] #:when (>= (length (cadr d)) 2))
    (list (car d) (cadr d))))

(define (decl-extents decls)
  (for/list ([d decls] #:when (= (length (cadr d)) 1))
    (cons (car d) (car (cadr d)))))

;; ---- the scratch and the coefficients, read off the raised sweep ----

;; Candidate (v . beta) pairs, in order of appearance.  V is the target
;; of an update that the differencing knows (directions-in), with the shapes DECLS;
;; BETA is any vector written at a coordinate of the update's direction, or #f if there is none.
(define (scratch-candidates raised decls)
  (define updates
    (for*/list ([e (walk-collect pair? raised)] [found (in-value (directions-in e decls))] #:when found)
      (cons (car found) (append-map indices (cdr found)))))
  (define pairs
    (for*/list ([u updates]
               [e (walk-collect pair? raised)]
               #:when (match e
                        [`(,(or 'vector-set! 'array-set!) ,(? symbol? b) ,i ,_)
                         (and (memq i (cdr u)) (not (eq? b (car u))))]
                        ;; the matrix or tensor coefficients of a row,
                        ;; column or fiber update, the direction's index
                        ;; at any axis (W[i,t] for the t-th column of
                        ;; H', say).  The restore sums the update
                        ;; coefficients themselves, so this pairing only
                        ;; picks the scratch out
                        [`(array-set! ,(? symbol? b) ,is ... ,_)
                         (and (pair? (set-intersect (cdr u) is)) (not (eq? b (car u))))]
                        [_ #f]))
     (cons (car u) (cadr e))))
  (remove-duplicates (append pairs (for/list ([u updates] #:unless (assq (car u) pairs)) (cons (car u) #f)))))
;; the names that the rows and columns in the direction U are numbered by
(define (indices u)
  (append-map (lambda (e) (match e [`(,(or 'row 'col) ,_ ,is ...) (filter symbol? is)] [_ '()])) (walk-collect pair? u)))

;; ---- one function ----

;; Does the text of WBODY, under DECLS, say all that happens to its variables
;; there?  Not if one is changed by another name, or in a function that is
;; called; nor if one that it writes is read so, for a derivation writes less;
;; nor if a name is one variable's here and another's there, or the array of
;; a name in DECLS has another shape somewhere.
;;[ja] with-arrays の本体の文面が、そこで変数に起こることをすべて語っているか。別の名前や呼び出した関数を通して
;;[ja] 変えられる変数、本体が書くのに別の名前などで読まれる変数、内側で別の変数になる名前、途中で形の宣言が
;;[ja] 変わる配列があれば、導出しない。
(define (text-tells-all? wbody decls)
  (define names (remove-duplicates (walk-collect symbol? (cons decls wbody))))
  (define written (names-written wbody))
  (define bound (binders wbody))
  (define shapes (append-map (lambda (e) (match e [`(with-arrays ,(? list? ds) . ,_) ds] [_ '()])) (walk-collect pair? wbody)))
  (and (names-apart? wbody)
       (not (or (ormap changed-out-of-sight? names)
                (ormap (lambda (x) (and (set-member? written x) (used-out-of-sight? x))) names)
                (ormap (lambda (d) (or (set-member? bound (car d))
                                       (match (assq (car d) shapes) [#f #f] [again (not (equal? again d))])))
                       decls)))))
;; A with-arrays may stand further in than the array is bound that it declares.
;; A rule that knows the shape could then write an expression of whole arrays, or
;; put a table, where nobody has said it.  So the declarations go to where the
;; arrays are bound, and whoever sees one sees its shape: to DECLS if that is
;; outside of WBODY, else right inside the let.  The value is the two of them, or
;; #f where that cannot be: one name has two shapes, there is a variable in the
;; shape that is bound only later or changes, or the with-arrays stands in an arm
;; of a test or in a loop.  It says nothing in a call that does not come there: the
;; array may be a vector of one element that is given where none is needed.
;;[ja] with-arrays は、配列を束縛する場所より内側にも書ける。そのままでは、形を知っている規則が、宣言の届かない場所に
;;[ja] 配列の式や表を置くことがある。そこで宣言を束縛の場所へ移し、配列が見えるところでは必ず形も見えるようにする:
;;[ja] wbody の外で束縛されるなら decls へ、中ならその let のすぐ内側へ。1 つの名前に形が 2 つあるとき、形の式の変数が
;;[ja] もっと内側で束縛されるか変わるとき、with-arrays が if の腕やループの中にあるときは #f。そこへ来ない呼び出しでは
;;[ja] 何も約束していない(使わない引数として長さ 1 のベクタが渡されることがある)。
(define (declared-where-bound wbody decls)
  (define (declarations e)
    (append-map (lambda (x) (match x [`(with-arrays ,(? list? ds) . ,_) ds] [_ '()])) (walk-collect pair? e)))
  ;; .. of those that the statements ES come to whatever happens
  (define (reached es)
    (append-map (lambda (e)
                  (match e
                    [`(with-arrays ,(? list? ds) ,es ...) (append ds (reached es))]
                    [`(,(or 'let 'let*) ,(? list?) ,es ...) (reached es)]
                    [`(begin ,es ...) (reached es)]
                    [_ '()]))
                es))
  ;; the shape of D says the same all over E
  (define (lasting? d e)
    (define later (binders e))
    (for/and ([x (free-symbols (cadr d))]) (not (or (set-member? later x) (written-in? wbody x)))))
  (define bound (binders wbody))
  (define outside (filter (lambda (d) (not (set-member? bound (car d)))) (reached wbody)))
  (define all (remove-duplicates (append decls outside)))
  (let/ec return
    (define (need! t) (unless t (return #f)))
    ;; E with the declarations KNOWN around it
    (define (walk e known)
      (match e
        [`(let ,(? list? bs) ,es ...)
         (define here (remove-duplicates (filter (lambda (d) (assq (car d) bs)) (reached es))))
         (need! (andmap (lambda (d) (lasting? d es)) here))
         (define body (walk-all es (append here known)))
         `(let ,(walk bs known) ,@(if (null? here) body `((with-arrays ,here ,@body))))]
        [`(let* (,b ,bs ...) ,es ...)
         #:when (ormap (lambda (d) (assq (car d) (cons b bs))) (declarations es))
         (walk `(let (,b) ,@(if (null? bs) es `((let* ,bs ,@es)))) known)]
        [`(with-arrays ,(? list? ds) ,es ...)
         (need! (andmap (lambda (d) (member d known)) ds))
         `(begin ,@(walk-all es known))]
        [(? list?) (map (lambda (x) (walk x known)) e)]
        [_ e]))
    ;; .. and what a with-arrays had in it as statements of the list ES itself
    (define (walk-all es known)
      (append-map (lambda (e) (match (walk e known) [`(begin ,ss ...) #:when (eq? (car e) 'with-arrays) ss] [new (list new)])) es))
    (need! (not (check-duplicates (remove-duplicates (append all (declarations wbody))) #:key car)))
    (need! (andmap (lambda (d) (lasting? d wbody)) (remove* decls outside)))
    (list (walk-all wbody all) all)))
;; What WBODY writes and somebody may read when it is over: the caller, or
;; AFTER, the statements that follow it.
(define (live-names wbody after callers?)
  (for/list ([x (names-written wbody)] #:when (or (callers? x) (positive? (mentions x after)))) x))

;; (* p) for a rank-one table's cell count is what the driver writes;
;; the emitter wants the plain operand.
(define (tidy e)
  (match e
    [`(* ,x) (tidy x)]
    [(? pair?) (map tidy e)]
    [_ e]))

;; ---- the contractions ----
;;
;; The differencing writes its products cell by cell, in the algebra
;; one rank below the one they have:
;;   (range-for (k1 P) (range-for (k2 P)
;;     (array-set! G k1 k2 (array-sum (* (row X k1) (row X k2))))))
;;   (range-for (k P) (array-set! C k (array-sum (* (row X k) V))))
;;   (range-for (j P) (array-dec! R (scale E(j) (row X j))))
;; and the matrix and tensor shapes of the same, with more loops and
;; more fixed indices.  Each is one contraction -- numpy's einsum --
;; once every loop index, and the index the dot product sums over, is
;; named on the axis it runs over: the memo above is
;;   (array-set! C (contract (i) (k) (X k i) (V i)))
;; and folding it so is what lets --blas hand it to one BLAS call; the
;; algebra is unchanged, only spelled at its rank.  A view says which
;; axis the dot product runs over -- (row a j ..) is a along its last
;; axis with the others fixed, (col a j ..) along its first -- and
;; the two operands may be cut either way; a tensor scratch's fibers
;; are no different from a matrix's rows.  The contraction carries the
;; labels, and the lowering reads off where the summed ones sit which
;; call it is.  The coefficient D of the restore is E with the loop
;; indices taken out -- (vector-ref V j) is V -- so it may name a
;; vector the scope did not declare (the saved coefficients, say);
;; those get a declaration on the nested with-arrays whose body they
;; stand in.  What is in the product and has no index of the loops,
;; weights say, is one operand: (contract (i) (j k) (X j i) (W i) (X k i)).
;;
;; A contraction is about whole arrays, all of them read before any is
;; written: a loop over a part of an axis is none, nor is one whose
;; target stands among what it reads.
;; Returns the folded body and whether anything folded.
;;[ja] 縮約は配列全体についての式で、読むものはすべて書く前に読む。軸の一部だけのループや、書く配列を自分でも
;;[ja] 読むループは、縮約ではない。
(define (fold-matmul e outer-decls)
  (define fired #f)
  (define outer-names (map car outer-decls))
  ;; E with the indices KS removed, as a vector (one index) or matrix
  ;; (two) expression, or #f; the arrays it indexed are collected in
  ;; USED.  A matrix that is read by one index is none of them.
  (define (deindex e ks used dims)
    (match e
      [`(,(or 'vector-ref 'array-ref) ,(? symbol? v) ,is ...)
       #:when (and (equal? is ks) (memv (rank-of v dims) (list #f (length ks))))
       (set-box! used (cons v (unbox used))) v]
      [(? number?) e]
      [(? symbol?) (and (not (memq e ks)) e)]
      [`(,(and op (or '+ '- '* '/)) ,args ...)
       (let ([ds (map (lambda (a) (deindex a ks used dims)) args)])
         (and (andmap values ds) `(,op ,@ds)))]
      [_ #f]))
  ;; a nest of single-statement range-fors: its indices, their
  ;; extents, and the statement inside
  (define (peel e)
    (let loop ([e e] [ks '()] [es '()])
      (match e
        [`(range-for (,(? symbol? k) ,n) ,body) (loop body (cons k ks) (cons n es))]
        [_ (values (reverse ks) (reverse es) e)])))
  (define (rank-of a dims) (let ([d (assq a dims)]) (and d (length (cadr d)))))
  ;; an operand of a dot product as the contraction names it, (a l ..):
  ;; a view of a declared array with K on the axis it runs along, or a
  ;; bare vector, which is (a K); a name that is no declared one is a number
  (define (labels o k dims)
    (match o
      [`(row ,(? symbol? a) ,(? symbol? js) ...)
       #:when (equal? (rank-of a dims) (+ 1 (length js)))
       `(,a ,@js ,k)]
      [`(col ,(? symbol? a) ,(? symbol? js) ...)
       #:when (equal? (rank-of a dims) (+ 1 (length js)))
       `(,a ,k ,@js)]
      [(? symbol? a) (and (equal? (rank-of a dims) 1) `(,a ,k))]
      [_ #f]))
  (define (same-set? a b)
    (and (= (length a) (length b))
         (equal? (sort a symbol<?) (sort b symbol<?))))
  ;; do the loops KS, of the extents ES, go over whole axes of these
  ;; operands, and is an index K that no loop has one extent long?
  (define (whole-axes? operands ks es k dims)
    (define (shape a) (match (assq a dims) [(list _ ns) ns] [_ (cond [(extent-of a dims) => list] [else #f])]))
    (define axes (append* (for/list ([o operands]) (let ([ns (shape (car o))]) (if ns (map cons (cdr o) ns) '())))))
    (define (extents l) (remove-duplicates (for/list ([a axes] #:when (eq? (car a) l)) (cdr a))))
    (and (for/and ([i ks] [n es]) (equal? (extents i) (list n))) (<= (length (extents k)) 1)))
  ;; g[ks..] = sum over the dot product's index of a product: the memo
  ;; build and the Gram, at any rank
  (define (memo-fold ks es stmt dims)
    (match stmt
      [`(array-set! ,(? symbol? g) ,gks ... (array-sum ,product))
       #:when (and (equal? gks ks) (equal? (rank-of g dims) (length ks)) (zero? (mentions g product)))
       (let* ([k (gensym 'k)] [operands (operands-of product ks k dims)])
         (and operands
              (same-set? (remq* (list k) (append-map cdr operands)) ks)
              (whole-axes? (cons (cons g ks) operands) ks es k dims)
              `(array-set! ,g (contract (,k) ,ks ,@operands))))]
      [_ #f]))
  ;; The PRODUCT of vectors as the operands of a contraction, or #f: each factor with an index of the loops KS, and
  ;; the rest as one vector, first if its first factor is, else second: between two matrices, as the ops take weights.
  ;;[ja] ベクトルの積を縮約の被演算子に分ける。ループの添字を持つ因子は 1 つずつ、残り(重みなど)はまとめて 1 本のベクトルとして。
  ;;[ja] 重みは先頭か、2 枚の行列の間に置く(積の演算が掛ける順と同じ)。
  (define (operands-of product ks k dims)
    (match-define (cons over under) (factors product))
    (define (rest? e) (andmap (lambda (i) (zero? (mentions i e))) ks))
    (define-values (others views) (partition rest? over))
    (define rest (quotient-of others under))
    (define weights (if (and (null? others) (null? under)) '() (list (and (andmap rest? under) (extent-of rest dims) (list rest k)))))
    (define matrices (for/list ([e views]) (labels e k dims)))
    (define-values (before after) (split-at matrices (if (or (null? matrices) (rest? (car over))) 0 1)))
    (define operands (append before weights after))
    (and (pair? operands) (pair? (cdr operands)) (andmap values operands) operands))
  ;; the restore: the fibers of r at kts.. -= d[ks..] * (view x js..)
  ;; over the loops ks.., js.. being the summed indices; a d that is one
  ;; number for all of them is no operand
  (define (restore-fold ks es stmt dims extra)
    (match stmt
      [`(,(and op (or 'array-dec! 'array-inc! 'row-dec! 'row-inc! 'col-dec! 'col-inc!))
         ,(? symbol? r) ,kts ... (scale ,ex ,xv))
       #:when (and (andmap (lambda (t) (memq t ks)) kts)
                   (= (length kts) (length (remove-duplicates kts))))
       (let* ([i (gensym 'i)]
              [lx (labels xv i dims)]
              [summed (filter (lambda (l) (not (memq l kts))) ks)]
              [js (and lx (filter (lambda (l) (not (eq? l i))) (cdr lx)))]
              [used (box '())]
              [d (deindex ex ks used dims)]
              [lr (match op
                    [(or 'array-dec! 'array-inc!) `(,r ,i)]
                    [(or 'row-dec! 'row-inc!) `(,r ,@kts ,i)]
                    [_ `(,r ,i ,@kts)])])
         (and lx d (pair? (unbox used)) (pair? summed) (same-set? js summed)
              (equal? (rank-of r dims)
                      (+ 1 (length kts)))
              (not (memq r (cons (car lx) (unbox used))))
              (whole-axes? (list* lr lx (for/list ([v (unbox used)]) (cons v ks))) ks es i dims)
              (let ([op2 (if (memq op '(array-dec! row-dec! col-dec!)) 'array-dec! 'array-inc!)])
                (set-box! extra (append (for/list ([v (unbox used)]) (list v es))
                                        (unbox extra)))
                `(,op2 ,r (contract ,summed ,(cdr lr) (,d ,@ks) ,lx)))))]
      [_ #f]))
  (define (walk e dims extra)
    (match e
      [`(with-arrays ,decls ,body ...)
       (let* ([inner (append (for/list ([d decls]) (list (car d) (cadr d))) dims)]
              [ext (box '())]
              [body2 (map (lambda (b) (walk b inner ext)) body)]
              [declared (append (map car decls) (map car dims) outer-names)]
              [new (for/list ([d (reverse (unbox ext))]
                              #:unless (memq (car d) declared))
                     d)])
         `(with-arrays ,(append decls (remove-duplicates new)) ,@body2))]
      [`(range-for (,(? symbol? _) ,_) ,_)
       (let-values ([(ks es stmt) (peel e)])
         (let ([r (or (memo-fold ks es stmt dims) (restore-fold ks es stmt dims extra))])
           (cond [r (set! fired #t) r]
                 [else (map (lambda (s) (walk s dims extra)) e)])))]
      [(? pair?) (map (lambda (s) (walk s dims extra)) e)]
      [_ e]))
  (define out (walk e (for/list ([d outer-decls]) (list (car d) (cadr d))) (box '())))
  (values out fired))

;; ---- a residual fill distributed through the memo ----
;;
;; A kernel that forms its scratch by whole-array assignments and then
;; sweeps it -- NMF's half step:
;;   (array-set! r x) (array-dec! r (matmul w (transpose ht)))
;; -- reaches the derivation's memo as a contraction over r,
;;   (array-set! c (contract (s) (i t) (r i s) (v s t))),
;; and r is read nowhere else in the derived body.  The contraction is
;; linear in r, so it distributes over the fill:
;;   c = contract(x, v) - contract(w ht', v),
;; and the second term is w times (contract (s) (u t) (ht s u) (v s t)),
;; a table the derivation has already built when v is ht -- the Gram.
;; So the memo becomes x v - w g, two products that never touch r, and
;; the fill is dead: scikit-learn's XHt - W HHt.  The rule fires only
;; when the table is there before the memo (same operands, labels
;; renamed) and nothing that runs from the fill to the memo writes r, x,
;; w or ht, or, once it is made, what the table is made of.  R has to
;; have X's shape: a whole-array assignment copies element by element.
;; Returns the body and the names no longer read.
;;[ja] 残差 r = x - w ht' の充填を、記憶 c = r v に分配する(c = x v - w g、g はもう作ってある Gram)。
;;[ja] 充填から記憶までに動く文が r、x、w、ht を書かず、表 g ができたあとにその材料が変わらないときだけ。
(define (contract-key c)
  ;; a contraction's operands, labels renamed by role: free labels by
  ;; their position in the result, summed ones by first appearance
  (match c
    [`(contract ,ks ,ys ,oa ,ob)
     (define (ren l)
       (cond [(index-of ys l) => (lambda (i) (string->symbol (format "Y~a" i)))]
             [(index-of ks l) => (lambda (i) (string->symbol (format "K~a" i)))]
             [else l]))
     (sort (list (map ren oa) (map ren ob))
           (lambda (a b) (string<? (format "~s" a) (format "~s" b))))]
    [_ #f]))

;; STMT with its memo over R rewritten for the fill r = x - w b', or #f.  DONE
;; is what runs before STMT, from the fill on, the last form first.
(define (memo-of-fill stmt r x w b [done '()])
  (define (untouched? names es) (not (for*/or ([e es] [v names]) (written-in? e v))))
  (match stmt
    [`(,(and head (or 'let 'with-arrays)) ,bs ,ss ...)
     (define new (memo-of-fill `(begin ,@ss) r x w b (cons bs done)))
     (and new `(,head ,bs ,@(cdr new)))]
    [`(begin ,ss ...)
     (let loop ([ss ss] [before '()])
       (match ss
         ['() #f]
         [(cons s more)
          (define new (memo-of-fill s r x w b (append before done)))
          (if new `(begin ,@(reverse before) ,new ,@more) (loop more (cons s before)))]))]
    [`(array-set! ,(? symbol? c) (contract (,s) (,i ,t) (,(== r) ,i ,s) (,(? symbol? v) ,s ,t)))
     (define u (gensym 'u))
     (define key (contract-key `(contract (,s) (,u ,t) (,b ,s ,u) (,v ,s ,t))))
     ;; the table, and what runs after it
     (define-values (after from) (splitf-at done (lambda (e) (match e [`(array-set! ,(? symbol?) ,e2) (not (equal? (contract-key e2) key))] [_ #t]))))
     (match from
       [(cons `(array-set! ,g ,_) _)
        #:when (and (not (memq c (list x w b v g))) (untouched? (list r x w b) done) (untouched? (list g b v) after))
        `(begin (array-set! ,c (contract (,s) (,i ,t) (,x ,i ,s) (,v ,s ,t)))
                (array-dec! ,c (contract (,u) (,i ,t) (,w ,i ,u) (,g ,u ,t))))]
       [_ #f])]
    [_ #f]))

(define (distribute-fills body decls)
  (define freed '())
  (define (shape a) (match (assq a decls) [(list _ ns) ns] [_ #f]))
  (define (walk e)
    (match e
      [(list-rest (? (lambda (h) (memq h '(begin let with-arrays range-for)))) _)
       (let loop ([pre '()] [rest (map walk e)])
         (match rest
           [(list* `(array-set! ,(? symbol? r) ,(? symbol? x))
                   `(array-dec! ,(? symbol? r2) (matmul ,(? symbol? w) (transpose ,(? symbol? b))))
                   next more)
            #:when (and (eq? r r2) (shape r) (equal? (shape r) (shape x)))
            (let ([new (memo-of-fill next r x w b)])
              (if (and new (zero? (mentions r new)) (zero? (mentions r more)))
                  (begin (set! freed (cons r freed))
                         (append (reverse pre) (cons new more)))
                  (loop (cons (car rest) pre) (cdr rest))))]
           [(cons a d) (loop (cons a pre) d)]
           ['() (reverse pre)]))]
      [(? pair?) (map walk e)]
      [_ e]))
  ;; the body is a statement list itself, walked as a begin's
  (define out (cdr (walk `(begin ,@body))))
  (values out freed))

;; After the guard: a let-bound scratch the derived branch no longer
;; reads is allocated in the original branch only.
(define (sink-bindings body freed)
  (define (in-derived? v e) (pair? (walk-collect (lambda (x) (eq? x v)) e)))
  (let go ([e body])
    (match e
      [`(let ,bs (with-arrays ,decls (if ,c (begin ,d ...) (begin ,o ...))))
       (let* ([moved (filter (lambda (b) (and (memq (car b) freed)
                                              (not (in-derived? (car b) d))))
                             bs)]
              [kept (filter (lambda (b) (not (memq b moved))) bs)])
         (if (null? moved)
             e
             (let ([inner `(with-arrays ,decls
                             (if ,c (begin ,@d) (let ,moved (begin ,@o))))])
               (if (null? kept) inner `(let ,kept ,inner)))))]
      [(? pair?) (map go e)]
      [_ e])))

;; Derive one function body.  CALLERS? says of a variable whether a caller
;; reads its final contents.  Returns the new body and the
;; firing log, or #f when nothing but the raising fired.
;;
;; Every with-arrays that is a statement is derived by itself, under a test of its own: in a
;; let, so that a kernel may allocate its scratch locally (one that nothing reads later is not
;; restored), in an arm of a test, or further in where one is not derived as a whole.  One in
;; a loop has the whole loop in it, if that can be: the tables are made once.
;;[ja] 関数の本体を導出する。文の位置にある with-arrays は、let の中、条件の枝のどれも、それぞれ自分の条件の下で導出する。
;;[ja] 全体としては導出できない with-arrays なら、その中にある with-arrays を試す。ループの中にある with-arrays は、できれば
;;[ja] ループごと導出する(表を作るのが 1 度で済む)。
(define (derive-body body callers? params)
  (define found (derived-in body (place callers? '() '() params '())))
  (and (pair? (result-log found)) (cons (sink-bindings (result-statements found) (result-freed found)) (result-log found))))

;; Where statements stand: (CALLERS? X) says whether a caller reads what X has at the end of the
;; function; KNOWN are the declarations around them; AFTER runs when they are over, for those
;; in a loop the loop itself; a test may ask for the variables VARS; and FACTS are the
;; answers of the tests around them, each (TEST . ANSWER).
;;[ja] 文の並びが置かれている場所。まわりの宣言 known、そのあとで動く文 after(ループの中ならループ自身も)、条件式に使える変数 vars、
;;[ja] まわりの条件文から分かっている答え facts。
(struct place (callers? known after vars facts))
(define (before ss at) (struct-copy place at [after (append ss (place-after at))]))
;; .. in the arm SS of TEST, which has said ANSWER
(define (told test answer ss at)
  (define (facts test answer)
    (match test
      [`(not ,t) (facts t (not answer))]
      [`(and ,ts ...) #:when answer (append-map (lambda (t) (facts t #t)) ts)]
      [`(or ,ts ...) #:when (not answer) (append-map (lambda (t) (facts t #f)) ts)]
      [`(> ,a ,b) (facts `(< ,b ,a) answer)]
      [`(>= ,a ,b) (facts `(< ,a ,b) (not answer))]
      [`(<= ,a ,b) (facts `(< ,b ,a) (not answer))]
      [`(< ,_ ,_) #:when (still? test ss) (list (cons test answer))]
      [_ '()]))
  (struct-copy place at [facts (append (facts test answer) (place-facts at))]))
;; E says the same before the statements SS and all over them
(define (still? e ss) (set-empty? (set-intersect (free-symbols e) (set-union (binders ss) (written-vars ss)))))

;; What became of a list of statements: the new ones, the rules that have fired, and the
;; arrays that they made needless
(struct result (statements log freed))
(define (joined rs) (result (append-map result-statements rs) (append-map result-log rs) (append-map result-freed rs)))
(define (inside f r) (result (list (f (result-statements r))) (result-log r) (result-freed r)))
;; .. as one statement, for the arm of an if
(define (as-one r) (if (= 1 (length (result-statements r))) r (inside (lambda (ss) `(begin ,@ss)) r)))
(define (swept r) (count (lambda (x) (eq? x 'differencing)) (result-log r)))
(define (if-swept r) (and r (positive? (swept r)) r))

;; The statements SS, which stand at AT, derived
(define (derived-in ss at)
  (joined (for/list ([s ss] [k (in-naturals 1)]) (derived s (before (drop ss k) at)))))
(define (derived s at)
  (define (as head ss [at at]) (inside (lambda (new) (append head new)) (derived-in ss at)))
  ;; the loop S under the declarations that are in it, and else its statements
  (define (loop head ss)
    (or (match (promised s) [(cons '() _) #f] [(cons ds tests) (if-swept (derive-region ds (list s) at tests))])
        (as head ss (before (list s) at))))
  (match s
    [`(with-arrays ,(? list? ds) ,ss ...)
     (define whole (derive-region ds ss at))
     ;; what DS says holds further in where nothing in it is another variable's or has another value
     (define (holds? d) (and (not (set-member? (binders ss) (car d))) (still? (cadr d) ss)))
     (define (parts) (as (list 'with-arrays ds) ss (struct-copy place at [known (append (filter holds? ds) (place-known at))])))
     (or (if-swept whole) (let ([parts (parts)]) (or (if-swept parts) whole parts)))]
    [`(,(or 'let 'let*) ,(? list? bs) ,ss ...) (as (list (car s) bs) ss (struct-copy place at [vars (append (map car bs) (place-vars at))]))]
    [`(begin ,ss ...) (as '(begin) ss)]
    [`(,(or 'when 'unless) ,c ,ss ...) (as (list (car s) c) ss (told c (eq? (car s) 'when) ss at))]
    [`(if ,c ,arms ...)
     (inside (lambda (new) `(if ,c ,@new)) (joined (for/list ([a arms] [yes? '(#t #f)]) (as-one (derived a (told c yes? a at))))))]
    [`(cond (,cs ,(and ess (not '=>)) ...) ...)
     (inside (lambda (new) `(cond ,@new))
             (joined (for/list ([c cs] [es ess] [k (in-naturals)])
                       (as (list c) es (told c #t es (for/fold ([at at]) ([no (take cs k)]) (told no #f (append cs es) at)))))))]
    [`(range-for ,b ,ss ...) (loop (list 'range-for b) ss)]
    [`(,(or 'do 'let) ,bs ,x ,ss ...) (loop (list (car s) bs x) ss)]
    [_ (result (list s) '() '())]))

;; The declarations in the loop S that hold outside of it, too, for their arrays are those of
;; outside and the shapes say the same in every round; and the tests that are to be asked first, for a declaration
;; that nobody comes to promises nothing: each loop around it has a round.  (DECLARATIONS TEST ..)
;;[ja] ループ s の中の宣言のうち、ループの外でも成り立つもの(配列がループの外のもので、形の式がループの中で変わらない)と、
;;[ja] 先に調べておく条件。そこへ来なければ宣言は何も約束しないので、まわりのループがどれも 1 回は動くことを調べる。
(define (promised s)
  ;; PROMISES, each (DECLARATION TEST ..), that say the same outside of E
  (define (lasting promises e)
    (define bound (binders e))
    (define changed (set-union bound (written-vars e)))
    (define (assigned? x) (pair? (walk-collect (lambda (e) (match e [`(set! ,(== x) ,_) #t] [_ #f])) e)))
    (for/list ([p promises] #:unless (or (set-member? bound (caar p)) (assigned? (caar p))
                                         (not (set-empty? (set-intersect (free-symbols (cons (cadar p) (cdr p))) changed)))))
      p))
  (define (by ss) (append-map one ss))
  (define (one s)
    (define (rounds ss)
      (define asked (first-round s))
      (if asked (for/list ([p (lasting (by ss) s)]) (cons (car p) (append asked (cdr p)))) '()))
    (match s
      [`(with-arrays ,(? list? ds) ,ss ...) (append (map list ds) (by ss))]
      [`(,(or 'let 'let*) ,(? list? bs) ,ss ...) (lasting (by ss) `(let ,bs))]
      [`(begin ,ss ...) (by ss)]
      [`(,(or 'range-for 'do) ,_ ,ss ...) (rounds ss)]
      [_ '()]))
  (define all (remove-duplicates (one s)))
  (cons (remove-duplicates (map car all)) (remove-duplicates (append-map cdr all))))

;; The statement (with-arrays DS . SS), which stands at AT, derived, or #f; the tests FIRST are asked before all
;; others.  Sweeps that are to be faster each under a test of its own do not wait for each other: the
;; statements are split behind the first that is differenced, and a test, or a let, with the sweeps further in is
;; entered; but no loop, which may have its tables in front of it.
;;[ja] with-arrays の文を導出する。できなければ #f。速くなる条件が違う掃引が並んでいるときは、片方の条件が成り立たないために
;;[ja] 両方とも元のままになることのないよう、最初の掃引の後ろで文の並びを分ける。条件文や let の中に掃引があるなら、その中へ入る。
;;[ja] ただしループには入らない。その前に作った表が使えなくなる。
(define (derive-region ds ss at [first '()])
  (define (region ss) `(with-arrays ,ds ,@ss))
  (define (arm e) (if (pair? e) (region (list e)) e))
  ;; the one statement with the declarations further in; they stay around it for what it asks, or binds, itself
  (define (further-in)
    (define new
      (match ss
        [(list `(,(and h (or 'let 'let* 'when 'unless)) ,(? pair? x) ,ss ...)) `(,h ,x ,(region ss))]
        [(list `(begin ,ss ...)) `(begin ,(region ss))]
        [(list `(if ,c ,arms ...)) `(if ,c ,@(map arm arms))]
        [(list `(cond (,cs ,(and ess (not '=>)) ...) ...)) `(cond ,@(for/list ([c cs] [es ess]) `(,c ,@(map arm es))))]
        [_ #f]))
    (and new (inside region (derived new at))))
  ;; the statements up to the first K, and those behind them
  (define (parted k first?)
    (define front (derived (region (take ss k)) (before (drop ss k) at)))
    (and (first? front) (joined (list front (derived (region (drop ss k)) at)))))
  (define (split)
    (define last-one (- (length ss) 1))
    (or (for/or ([k (in-range 1 (+ last-one 1))]) (parted k if-swept))
        (and (> last-one 0) (parted last-one values))))
  (define arms (match ss [(list `(,(or 'if 'when 'unless 'cond) . ,_)) (further-in)] [_ #f]))
  (or (if-swept arms)
      (match (derive-statements ss ds at first)
        ;; a sweep that is none in its own arm is there for the calls that it would not be faster in
        [(cons whole _) #:when (and arms (if-swept whole)) (and (pair? (result-log arms)) arms)]
        [(cons whole (list _ _ _ ...)) #:when (null? first)
         (define parts (or (split) (and (not arms) (further-in))))
         (if (and parts (>= (swept parts) (swept whole))) parts whole)]
        [(cons whole _) whole]
        [_ #f])))

;; The statements SS under the declarations DS derived together: a result, and the tests
;; under which the sweeps of them are faster; or #f.  The tests FIRST are asked before all others.
(define (derive-statements ss ds at first)
  (match-define (place callers? known after vars facts) at)
  (define decls0 (remove-duplicates (append ds known)))
  (define (answer t) (match (assoc t facts) [(cons _ yes?) (if yes? 'yes 'no)] [_ #f]))
  (match (and (text-tells-all? ss decls0) (declared-where-bound ss decls0))
    [#f #f]
    [(list wbody decls)
     (let* ([dims (decl-dims decls)]
            [exts (decl-extents decls)]
            [live (live-names wbody after callers?)]
            ;; a body already in the algebra raises to itself
            [raised (or (raise-loops wbody dims exts) wbody)]
            [candidates (scratch-candidates raised decls)])
       ;; no sweep to difference (a body that only builds tables,
       ;; a Gram say): the fixpoint's other rules still run, the
       ;; outputs live.  Else every scratch vector there is, each with the first
       ;; of its coefficients, or if that leads nowhere each pair alone.
       (for/or ([cs (if (null? candidates) '(()) (cons (remove-duplicates candidates #:key car) (map list candidates)))])
         ;; A scratch that somebody reads later is restored; one
         ;; that nobody does only if the with-arrays itself reads
         ;; it after the sweep, which the driver decides ('auto).
         ;; The coefficients are live whatever the caller sees.
         (define-values (derived log+)
           (derive-fixpoint/log wbody (remove-duplicates (map car cs)) #f
                                #:restore? (lambda (v) (if (memq v live) #t 'auto))
                                #:extents exts #:dims dims
                                #:live-out (remove-duplicates (append (filter-map cdr cs) live))))
         ;; the tests that the rules ask for, and what has fired
         (define-values (asked log) (partition pair? log+))
         (define-values (faster tests) (partition (lambda (t) (eq? (car t) 'pays)) asked))
         (define swept? (memq 'differencing log))
         (and (pair? (remove 'raise log))
              (let*-values ([(body mm?) (fold-matmul (tidy derived) decls)]
                            [(body freed) (distribute-fills body decls)])
                (define sizes (size-tests body raised dims exts))
                (define pays (if swept? (map cadr faster) (cost-tests body raised dims exts vars)))
                (define rounds (if swept? (rounds-tests derived body raised (map cadr faster) dims exts vars) '()))
                ;; the rules go by names: each must still be where one can see it
                (and sizes pays (names-apart? body)
                     (let ([all (append first sizes tests pays rounds)])
                       (and (not (memq 'no (map answer all)))
                            (cons (result (list `(with-arrays ,decls ,@(choice (filter (lambda (t) (not (answer t))) all) body ss)))
                                          (append log (if mm? '(matmul) '())
                                                  (if (pair? freed) '(distribute) '())
                                                  (cond [swept? '(guard)] [(pair? pays) '(cost-guard)] [else '()]))
                                          freed)
                                  pays))))))))]))

;; The body: DERIVED where all TESTS hold, ORIGINAL elsewhere.  (side-marks) has the statements that stand in front
;; of either, for who wants to know which of them a program comes to (test-sides.rkt)
;;[ja] 条件がすべて成り立てば導出した本体、そうでなければ元の本体。side-marks は、どちらを通ったかを調べる試験(test-sides.rkt)が
;;[ja] それぞれの前に置く文。
(define side-marks (make-parameter (lambda (derived?) '())))
(define (choice tests derived original)
  (define (sides test) `((if ,test (begin ,@((side-marks) #t) ,@derived) (begin ,@((side-marks) #f) ,@original))))
  (match tests ['() derived] [(list test) (sides test)] [_ (sides `(and ,@tests))]))

;; A table is made, and filled, before the loops that read it, which may not
;; run at all: (range-for (t n) (range-for (j (- n 1)) ..)) is nothing where n
;; is 0, and a table over j has n - 1 elements then.  So the derived body is for
;; the calls in which the extents of its tables, and the ends of the loops that
;; the rules have added, are not below 0; #f if that cannot be asked at the
;; start of the function.
;;[ja] 表は、それを読むループの前に作る。そのループは 1 回も動かないかもしれない((range-for (t n) (range-for (j (- n 1)) ..))
;;[ja] は n = 0 なら何もしない)が、表の大きさ n - 1 は負になってしまう。そこで、表の軸の長さと、規則が足したループの
;;[ja] 終わりが負でない呼び出しにだけ、導出した本体を使う。関数の先頭で調べられなければ #f。
(define (size-tests derived raised dims exts)
  (define counted (counts derived exts dims))
  (define changing (set-union (binders derived) (written-vars derived)))
  (define (ends stmts) (filter-map (lambda (e) (match e [`(range-for (,_ ,n) . ,_) n] [_ #f])) (walk-collect pair? stmts)))
  (define tables
    (append-map (lambda (e) (match e
                              [`(with-arrays ,(? list? ds) . ,_)
                               (append-map cadr (filter (lambda (d) (zero? (mentions (car d) raised))) ds))]
                              [_ '()]))
                (walk-collect pair? derived)))
  (define doubtful
    (filter (lambda (n) (not (never-negative? n counted)))
            (remove-duplicates (append tables (remove* (ends raised) (ends derived))))))
  (and (andmap (lambda (n) (set-empty? (set-intersect (free-symbols n) changing))) doubtful)
       (for/list ([n doubtful]) `(<= 0 ,n))))

;; A body with no sweep to difference (tables built, a Gram say) was
;; derived by rules some of which are kept on an undecided comparison
;; (the prefix sums: their table is as long as the base vector, which
;; nothing relates to the fills' extents).  Here the whole derived body
;; stands against the original: kept when its cost polynomial is the
;; smaller for every size, dropped when it is the larger, and otherwise
;; both are emitted under (if (< COST-DERIVED COST-ORIGINAL) ..), the
;; polynomials evaluated at run time -- when every symbol in them is a
;; parameter of the function; when not, the original stays.  The
;; original is costed raised (the same values, in the algebra the cost
;; model reads: a for/sum window is an array-sum of a slice) and
;; emitted as written.  Returns the tests, or #f.
(define (cost-tests derived raised dims exts params)
  (define cd (program-cost derived dims exts))
  (define co (program-cost raised dims exts))
  (cond
    [(poly<? cd co) '()]
    [(poly<? co cd) #f]
    [(and (evaluable? cd params) (evaluable? co params)) (list (less-than cd co))]
    [else #f]))
(define (evaluable? q vars) (for/and ([m q]) (andmap (lambda (s) (memq s vars)) (car m))))

;; The products that the sweeps of DERIVED read are made before them, P*P*N steps of work for P rows of N, and a round
;; of the sweep that they make short had 2*P*N: they are worth it after P/2 rounds, be those counted by one loop
;; or by several around each other.  The tests that ask for so many, (< P (* 2 ITERS)), beside the tests PAYS; none where nobody
;; can say how many there may be, as in a loop that goes on until something holds, if that says nothing of ITERS.  BLAS makes a
;; product in a fraction of the time, and so do the loops of scm2cpp-loops.hpp.  BODY is DERIVED with its products as contractions; one that is none stays a loop.
;;[ja] 掃引の前に作る積の表は p*p*n の手間がかかり、それで短くなる掃引は 1 周が 2*p*n なので、p/2 周より多く回らなければ
;;[ja] 取り戻せない。その条件 (< p (* 2 iters))。周の数は、ループが重なっていれば全部の積で、途中で終わるかもしれないループなら上限。
;;[ja] 条件だけで終わるループのように、上限も分からないときは付けない。BLAS や scm2cpp-loops.hpp で作る積は、ループの何分の 1 かの時間で済む。
(define (rounds-tests derived body raised pays dims exts vars)
  (define (cost ss) (program-cost ss dims exts #:loops #t))
  (define (sizes e) (for/list ([t (expr->poly e)] #:when (positive? (cdr t))) (car t)))
  (define less (append* (for/list ([t pays]) (match (sizes (caddr t)) [(list n) (for/list ([m (sizes (cadr t))]) (cons m n))] [_ '()]))))
  (define by-loops?
    (pair? (walk-collect (lambda (e) (match e [`(range-for ,_ (range-for ,_ (array-set! ,_ ,_ ... (array-sum ,_)))) #t] [_ #f])) body)))
  ;; how much faster than a sum that waits for each of its terms: with one thread, and more with several
  (define gain (if by-loops? 1 (match (blas-mode) [#f 1] ['loops 10] ['cblas 50] [_ 100])))
  (for/list ([o (outlays (cost derived) (cost raised) less)]
             #:when (and (evaluable? (car o) vars) (evaluable? (cdr o) vars)))
    (less-than (car o) (for/list ([t (cdr o)]) (cons (car t) (* gain (cdr t)))))))

;; ---- the file ----

;; The program FORMS, whose own macros are open, with every function derived
;; that can be.  (FOLLOWED PROGRAM) fills the tables that out-of-sight.scm asks
;; with what PROGRAM does, and gives what derive-forms takes as OUTPUT-PARAMS.
;; A function is read in the one spelling of the rules; if no sweep of it is
;; differenced, with the calls opened, too, that it gives its arrays to: not
;; before, for what a pure function gives may be kept as it is (rewrite-invariant.scm).
;; One that no rule has a use for stays as it was written.
;;[ja] プログラムの関数を、導出できるものはすべて導出する。規則には書き方をそろえた形(one-spelling.scm)を読ませ、それで掃引が
;;[ja] 差分化されない関数は、配列を渡している呼び出しも開いてもう一度試す。先に開かないのは、純粋な関数の値なら、呼び出しのまま
;;[ja] 表に覚えておく規則があるため。どの規則も働かなかった関数は、書かれたままの形で返す。
(define (derive-program forms followed)
  (define taken (list->mutable-seteq (walk-collect symbol? forms)))
  (define (attempt program [which (lambda (f) #t)]) (derive-each program (followed program) #t taken which))
  (define (differenced? new) (and (memq 'differencing (car new)) #t))
  (define (declares? f) (match f [`(define (,(? symbol?) . ,_) . ,_) (pair? (walk-collect (lambda (x) (eq? x 'with-arrays)) f))] [_ #f]))
  (cond
    [(names-of-rules? forms) (derive-log '()) forms]
    [else
     (define plain (in-one-spelling forms))
     (define first-try (attempt plain))
     (define left (for/list ([f forms] [new first-try] #:when (and (declares? f) (not (differenced? new)))) (caadr f)))
     (define opened (if (null? left) plain (in-one-spelling forms left)))
     (define second-try
       (if (equal? opened plain)
           first-try
           (for/list ([new (attempt opened (lambda (f) (memq (caadr f) left)))])
             (if (pair? (car new)) (cons (cons 'calls (car new)) (cdr new)) new))))
     (together (for/list ([f forms] [a first-try] [b second-try])
                 (or (findf differenced? (list a b)) (findf (lambda (new) (pair? (car new))) (list a b)) (list '() f))))]))
;; FORMS is the program as the rules read it; OUTPUT-PARAMS maps a function name and
;; its parameter list to the parameters that are outputs.  Functions
;; that do not derive are returned as they were.  The text is all there is.
(define (derive-forms forms output-params)
  (cond [(names-of-rules? forms) (derive-log '()) forms]
        [else (together (derive-each forms output-params #f (list->mutable-seteq (walk-collect symbol? forms))))]))
;; The program of which NEWS has, for each form, (LOG FORM ..)
(define (together news)
  (derive-log (for/list ([new news] #:when (pair? (car new))) (cons (caadr (last new)) (car new))))
  (append-map cdr news))
;; What the rules write has the forms of the array layer in it, and a few
;; others: where one of the names is the program's own, it means that.
;;[ja] 規則が書き出す式には、配列の層の形などの名前が入る。プログラムがその名前の変数や関数を持つなら、意味が変わるので導出しない。
(define (names-of-rules? forms)
  (for/or ([x (binders forms)]) (or (hash-has-key? layer-macros x) (memq x '(memo-call memo-range make-vector vector-length max)))))

;; For each of FORMS what has fired, and the forms in its place, (LOG FORM ..),
;; the function itself the last.  FOLLOWED?: the tables that out-of-sight.scm
;; asks are of these FORMS.  TAKEN: the names that no new function may have.
;; (WHICH F): is the function F to be derived?
(define (derive-each forms output-params followed? taken [which (lambda (f) #t)])
  (define defs
    (for/hasheq ([f forms]
                 #:when (match f [`(define (,(? symbol?) ,_ ...) ,_ ...) #t] [_ #f]))
      (values (caadr f) f)))
  ;; STEM and the first number that make a name nobody in the program has, nor a
  ;; function made before
  (define (new-name stem)
    (define name (for*/first ([i (in-naturals)] [x (in-value (string->symbol (format "~a~a" stem i)))] #:unless (set-member? taken x)) x))
    (set-add! taken name)
    name)
  (for/list ([f forms])
    (match f
      [`(define (,(? symbol? g) ,(? symbol? ps) ...) ,body0 ...)
       #:when (which f)
       (define outputs (output-params g ps))
       (define own (set-union (list->seteq ps) (binders body0)))
       ;; an output, or a variable of the top level
       (define (callers? x) (and (or (memq x outputs) (not (set-member? own x))) #t))
       (define (derived)
         ;; work on loop-invariant data first (rewrite-invariant.scm):
         ;; products tabulated, then pure costly calls memoised; the
         ;; differencing then runs on what is left
         (define-values (body1 inv?) (hoist-invariant-products body0 defs callers?))
         (define-values (body memo? helpers) (memo-invariant-calls body1 defs g new-name))
         (define pre (append (if inv? '(invariant) '()) (if memo? '(memo) '())))
         (match (derive-body (range-fors body) callers? ps)
           [(cons new-body log) `(,(append pre log) ,@helpers (define (,g ,@ps) ,@new-body))]
           [_ (if (pair? pre) `(,pre ,@helpers (define (,g ,@ps) ,@body)) (list '() f))]))
       (if followed? (in-function g ps body0 forms derived) (derived))]
      [_ (list '() f)])))
