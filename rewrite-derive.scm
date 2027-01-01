#lang racket
;;;; The array-algebra derivation as a translator pass (--derive).
;;;;
;;;; rewrite-driver.scm derives the covariance form of a coordinate
;;;; descent -- raise the loops to the algebra, difference the memoised
;;;; context, merge and lower the tables -- from a statement list, given
;;;; which vector is the scratch (the residual) and which holds the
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
;;;;               once the loops are raised -- and the coefficients the vector
;;;;               written at the same coordinate J.  Each candidate
;;;;               pair is offered; the first the driver differences is
;;;;               kept.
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
         (only-in (file "rewrite-incremental.scm") free-symbols)
         (only-in (file "rewrite-raise.scm") raise-loops range-fors)
         (only-in (file "out-of-sight.scm")
                  mentions binders names-apart? names-written in-function changed-out-of-sight? used-out-of-sight?
                  written-vars written-in?)
         (only-in (file "sexp-walk.scm") walk-collect)
         (only-in (file "array-macros.scm") layer-macros)
         (only-in (file "rewrite-invariant.scm") hoist-invariant-products memo-invariant-calls)
         (only-in (file "one-spelling.scm") in-one-spelling)
         (only-in (file "rewrite-cost.scm") program-cost poly<?))

(provide derive-enabled? derive-program derive-forms derive-log)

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
;; of a whole-vector or row decrement by a scaled row of some declared
;; matrix; BETA is any vector written at the update's coordinate.
(define (scratch-candidates raised)
  (define updates
    (filter values
            (for/list ([e (walk-collect pair? raised)])
              (match e
                [`(,(or 'array-dec! 'array-inc!) ,(? symbol? v)
                   (scale ,_ (,(or 'row 'col) ,_ ,(? symbol? j))))
                 (cons v j)]
                [`(,(or 'row-dec! 'row-inc! 'col-dec! 'col-inc!) ,(? symbol? v) ,_ ...
                   (scale ,_ (,(or 'row 'col) ,_ ,(? symbol? j))))
                 (cons v j)]
                [_ #f]))))
  (remove-duplicates
   (for*/list ([u updates]
               [e (walk-collect pair? raised)]
               #:when (match e
                        [`(,(or 'vector-set! 'array-set!) ,(? symbol? b) ,(== (cdr u)) ,_)
                         (not (eq? b (car u)))]
                        ;; the matrix or tensor coefficients of a row,
                        ;; column or fiber update, the direction's index
                        ;; at any axis (W[i,t] for the t-th column of
                        ;; H', say).  The restore sums the update
                        ;; coefficients themselves, so this pairing only
                        ;; picks the scratch out
                        [`(array-set! ,(? symbol? b) ,is ... ,_)
                         (and (memq (cdr u) is) (not (eq? b (car u))))]
                        [_ #f]))
     (cons (car u) (cadr e)))))

;; ---- one function ----

;; The first with-arrays in statement position of BODY, as
;; (values decls wbody after rebuild) where AFTER is what follows it and
;; (rebuild new-decls new-wbody) is BODY with those two of
;; that form replaced; or #f when there is none.  A let whose
;; body holds it is entered, so a kernel may allocate its scratch
;; locally -- (let ((r (make-vector (* n p) 0.0))) (with-arrays ..)) --
;; and a scratch nothing reads after the sweep is then not restored.
(define (find-with-arrays body)
  (let loop ([pre '()] [rest body])
    (cond
      [(null? rest) (values #f #f #f #f)]
      [(match (car rest) [`(with-arrays ,(? list?) ,_ ...) #t] [_ #f])
       (match-define `(with-arrays ,decls ,wbody ...) (car rest))
       (values decls wbody (cdr rest)
               (lambda (decls new)
                 (append (reverse pre)
                         (list `(with-arrays ,decls ,@new))
                         (cdr rest))))]
      [(match (car rest) [`(let ,(? list?) ,_ ...) #t] [_ #f])
       (match-define `(let ,bs ,lbody ...) (car rest))
       (let-values ([(decls wbody after rebuild) (find-with-arrays lbody)])
         (if decls
             (values decls wbody (append after (cdr rest))
                     (lambda (decls new)
                       (append (reverse pre)
                               (list `(let ,bs ,@(rebuild decls new)))
                               (cdr rest))))
             (loop (cons (car rest) pre) (cdr rest))))]
      [else (loop (cons (car rest) pre) (cdr rest))])))

;; Does the text of WBODY, under DECLS, say all that happens to its variables
;; there?  Not if one is changed by another name, or in a function that is
;; called; nor if one that it writes is read so, for a derivation writes less;
;; nor if a name is one variable's here and another's there, or the array of
;; a name in DECLS has another shape somewhere.
;;[ja] with-arrays の本体の文面が、そこで変数に起こることをすべて語っているか。別の名前や呼び出した関数を通して
;;[ja] 変えられる変数、本体が書くのに別の名前などで読まれる変数、内側で別の変数になる名前、途中で形の宣言が
;;[ja] 変わる配列があれば、導出しない。
(define (text-tells-all? wbody decls)
  (define names (remove-duplicates (walk-collect symbol? wbody)))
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
;; stand in.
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
      [`(,(and op (or '+ '- '*)) ,args ...)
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
    (define axes (append* (for/list ([o operands]) (match (assq (car o) dims) [(list _ ns) (map cons (cdr o) ns)] [_ '()]))))
    (define (extents l) (remove-duplicates (for/list ([a axes] #:when (eq? (car a) l)) (cdr a))))
    (and (for/and ([i ks] [n es]) (equal? (extents i) (list n))) (<= (length (extents k)) 1)))
  ;; g[ks..] = sum over the dot product's index of u * v: the memo
  ;; build and the Gram, at any rank
  (define (memo-fold ks es stmt dims)
    (match stmt
      [`(array-set! ,(? symbol? g) ,gks ... (array-sum (* ,u ,v)))
       #:when (and (equal? gks ks) (equal? (rank-of g dims) (length ks)))
       (let* ([k (gensym 'k)] [lu (labels u k dims)] [lv (labels v k dims)])
         (and lu lv (not (memq g (list (car lu) (car lv))))
              (whole-axes? (list (cons g ks) lu lv) ks es k dims)
              (let ([free (filter (lambda (l) (not (eq? l k))) (append (cdr lu) (cdr lv)))])
                (and (same-set? free ks)
                     `(array-set! ,g (contract (,k) ,ks ,lu ,lv))))))]
      [_ #f]))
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
(define (derive-body body callers? params)
  (define-values (decls0 wbody0 after rebuild) (find-with-arrays body))
  (match (and decls0 (text-tells-all? wbody0 decls0) (declared-where-bound wbody0 decls0))
    [#f #f]
    [(list wbody decls)
     (let* ([dims (decl-dims decls)]
            [exts (decl-extents decls)]
            [live (live-names wbody after callers?)]
            ;; a body already in the algebra raises to itself
            [raised (or (raise-loops wbody dims exts) wbody)])
       (and raised
            ;; no sweep to difference (a body that only builds tables,
            ;; a Gram say): the fixpoint's other rules still run, the
            ;; outputs live
            (for/or ([vb (let ([cs (scratch-candidates raised)])
                           (if (null? cs) '((#f . #f)) cs))])
              ;; A scratch that somebody reads later is restored; one
              ;; that nobody does only if the with-arrays itself reads
              ;; it after the sweep, which the driver decides ('auto).
              ;; The coefficients are live whatever the caller sees.
              (define-values (derived log+)
                (derive-fixpoint/log wbody (car vb) (cdr vb)
                                     #:restore? (if (memq (car vb) live) #t 'auto)
                                     #:extents exts #:dims dims
                                     #:live-out (remove-duplicates
                                                 (if (cdr vb) (cons (cdr vb) live) live))))
              (define-values (rounds log) (partition pair? log+))
              (and (pair? (remove 'raise log))
                   (let*-values ([(body mm?) (fold-matmul (tidy derived) decls)]
                                 [(body freed) (distribute-fills body decls)])
                     (define sizes (size-tests body raised dims exts))
                     (define pays
                       (if (car vb)
                           (shape-tests (update-matrix raised (car vb)) dims)
                           (cost-tests body raised dims exts params)))
                     ;; the rules go by names: each must still be where one can see it
                     (and sizes pays (names-apart? body)
                          (cons (sink-bindings (rebuild decls (choice (append sizes rounds pays) body wbody0)) freed)
                                (append log (if mm? '(matmul) '())
                                        (if (pair? freed) '(distribute) '())
                                        (cond [(car vb) '(guard)] [(pair? pays) '(cost-guard)] [else '()])))))))))]))

;; The body: DERIVED where all TESTS hold, ORIGINAL elsewhere
(define (choice tests derived original)
  (match tests
    ['() derived]
    [(list test) `((if ,test (begin ,@derived) (begin ,@original)))]
    [_ `((if (and ,@tests) (begin ,@derived) (begin ,@original)))]))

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
  (define (evaluable? q) (for/and ([m q]) (andmap (lambda (s) (memq s params)) (car m))))
  (cond
    [(poly<? cd co) '()]
    [(poly<? co cd) #f]
    [(and (evaluable? cd) (evaluable? co))
     (define scale (apply lcm 1 (map (lambda (m) (denominator (cdr m))) (append cd co))))
     (define (expr q)
       (define terms (for/list ([m q])
                       (let ([c (* scale (cdr m))])
                         (cond [(null? (car m)) c]
                               [(= c 1) (if (null? (cdar m)) (caar m) `(* ,@(car m)))]
                               [else `(* ,c ,@(car m))]))))
       (cond [(null? terms) 0] [(null? (cdr terms)) (car terms)] [else `(+ ,@terms)]))
     (list `(< ,(expr cd) ,(expr co)))]
    [else #f]))

;; The matrix whose rows (or columns) update scratch V in the raised
;; sweep, as (X . view): X and row of (array-dec! V (scale D (row X J)))
;; or of the increment, X and col when the direction is a column.
(define (update-matrix raised v)
  (for/or ([e (walk-collect pair? raised)])
    (match e
      [`(,(or 'array-dec! 'array-inc!) ,(== v)
         (scale ,_ (,(and view (or 'row 'col)) ,(? symbol? x) ,_)))
       (cons x view)]
      [`(,(or 'row-dec! 'row-inc! 'col-dec! 'col-inc!) ,(== v) ,_ ...
         (scale ,_ (,(and view (or 'row 'col)) ,(? symbol? x) ,_)))
       (cons x view)]
      [_ #f])))

;; The differencing trades the scratch, one direction of X long (N
;; cells, or NTASK by N), for a memo of X times it, one cell per
;; direction (P, or NTASK by P), plus the P-by-P Gram built once.  That
;; pays only when P < N, and P and N are run-time values, so the derived
;; body runs under (if (< P N) DERIVED ORIGINAL) and a wide X keeps the
;; sweep as written.  Which declared extent is which depends on the
;; view: a row of a (p n) matrix is n long and there are p of them; a
;; column of an (n p) one likewise.  This is scikit-learn's
;; precompute='auto' rule, the one lasso-auto.scm writes by hand.
(define (shape-tests x+view dims)
  (match (and x+view (assq (car x+view) dims))
    [`(,_ (,d0 ,d1)) (list (if (eq? (cdr x+view) 'row) `(< ,d0 ,d1) `(< ,d1 ,d0)))]
    [_ '()]))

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
