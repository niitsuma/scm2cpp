#lang racket
;;;; The products in what a derivation writes, as products of whole arrays.
;;;;
;;;; The differencing writes its products cell by cell, loops around a sum.  Given as
;;;; what it is,
;;;;
;;;;   (array-set! g (contract (i) (j k) (x j i) (x k i)))
;;;;
;;;; a product is one call of a library, or of scm2cpp-loops.hpp, and made many times
;;;; as fast (rewrite-blas.scm).  rewrite-derive.scm asks here for
;;;;
;;;;   fold-matmul        the nests of loops that are contractions written as such.  A contraction has a place for
;;;;                      arrays only, so a number that is the same for all terms of a sum is taken out of it, and an
;;;;                      operand that is no array, a row without its mean, is written down in one;
;;;;   distribute-fills   a contraction over a scratch that was filled by a product, as two that do not
;;;;                      need the scratch.
;;[ja] 導出が書いたセルごとの積を、配列どうしの積(縮約)にまとめる。縮約にすれば rewrite-blas.scm が 1 回の呼び出しに下げられる。
;;[ja] 配列でない被演算子(平均を引いた行など)は先に表に書き、和の全項に共通の数は和の外に出す。

(require (only-in (file "rewrite-incremental.scm") free-symbols pure? read-inside?)
         (only-in (file "rewrite-driver.scm") memory-objective?)
         (only-in (file "rewrite-blas.scm") blas-mode)
         (only-in (file "array-terms.scm") factors quotient-of extent-of one-number? same-value? amount-and-direction)
         (only-in (file "out-of-sight.scm") mentions binders written-vars written-in?)
         (only-in (file "sexp-walk.scm") walk-collect subst))
(provide fold-matmul distribute-fills)

;; ---- the contractions ----
;;
;; The differencing writes its products in the algebra one rank below the one they have:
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
;;[ja] 縮約は配列全体についての式で、読むものはすべて書く前に読む。軸の一部だけのループや、書く配列を自分でも
;;[ja] 読むループは、縮約ではない。

;; What the nest of loops KS, over the extents ES, around STMT is: the FORM in its place, the declarations that
;; the operands still need, and the tests under which it is that
(struct folded (form declarations tests))

;; a nest of single-statement range-fors: its indices, their
;; extents, and the statement inside
(define (peel e)
  (let loop ([e e] [ks '()] [es '()])
    (match e
      [`(range-for (,(? symbol? k) ,n) ,body) (loop body (cons k ks) (cons n es))]
      [_ (values (reverse ks) (reverse es) e)])))
(define (nest ks es stmt) (for/foldr ([body stmt]) ([k ks] [n es]) `(range-for (,k ,n) ,body)))
(define (indices-in e ks) (filter (lambda (k) (positive? (mentions k e))) ks))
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

;; The PRODUCT of vectors as the operands of a contraction, or #f: each factor with an index of the loops KS, and
;; the rest as one vector, first if its first factor is, else second: between two matrices, as the ops take weights.
;; In front of them stands the number that is the same for all terms, (AMOUNT . OPERANDS); one that has no index goes with the weights, if there are any.
;;[ja] ベクトルの積を縮約の被演算子に分ける。ループの添字を持つ因子は 1 つずつ、残り(重みなど)はまとめて 1 本のベクトルとして。
;;[ja] 重みは先頭か、2 枚の行列の間に置く(積の演算が掛ける順と同じ)。全項に共通の数は、別に先頭に付けて返す。
(define (operands-of product ks k dims)
  (match-define (cons over under) (factors product))
  (define (rest? e) (null? (indices-in e ks)))
  (define weighted? (ormap (lambda (e) (and (rest? e) (not (one-number? e dims)))) (append over under)))
  (define (amount? e) (and (one-number? e dims) (not (and weighted? (rest? e)))))
  (define-values (numbers vectors) (partition amount? over))
  (define-values (divisors below) (partition amount? under))
  (define-values (others views) (partition rest? vectors))
  (define rest (quotient-of others below))
  (define weights (if (and (null? others) (null? below)) '() (list (and (andmap rest? below) (extent-of rest dims) (list rest k)))))
  (define matrices (for/list ([e views]) (labels e k dims)))
  (define-values (before after) (split-at matrices (if (or (null? matrices) (rest? (car vectors))) 0 1)))
  (define operands (append before weights after))
  (cons (quotient-of numbers divisors) (and (pair? operands) (pair? (cdr operands)) (andmap values operands) operands)))

;; The statements E, under the declarations OUTER-DECLS, with their contractions written as such.  (MADE? G): is G a
;; table that the derivation has made, of which nobody knows the digits?  The values: the statements, the rules that
;; have fired, and the tests that are to be asked in front of the statements.
(define (fold-matmul e outer-decls [made? (lambda (g) #f)])
  (define fired (mutable-seteq))
  (define asked '())
  (define outer-names (map car outer-decls))
  (define changing (set-union (binders e) (written-vars e)))
  (define library? (memq (blas-mode) '(cblas cublas cuda)))
  (define tables? (and (blas-mode) (not (memory-objective?))))
  ;; are the sums in G to have the digits that the loops give them?  In an array of the program's own they are, and in a
  ;; table that such an array is filled from
  (define shown
    (walk-collect (lambda (s) (match s [`(,(or 'array-set! 'vector-set!) ,a ,_ ... (,(or 'array-ref 'vector-ref) ,_ . ,_)) (not (made? a))] [_ #f])) e))
  (define (digits? g) (not (or library? (and (made? g) (for/and ([s shown]) (not (eq? g (cadr (last s)))))))))

  (define (fold ks es stmt dims) (or (memo-fold ks es stmt dims) (restore-fold ks es stmt dims)))
  ;; g[ks..] = sum over the dot product's index of a product: the memo
  ;; build and the Gram, at any rank
  (define (memo-fold ks es stmt dims)
    (match stmt
      [`(array-set! ,(? symbol? g) ,gks ... (array-sum ,product))
       #:when (and (equal? gks ks) (equal? (rank-of g dims) (length ks)) (zero? (mentions g product)))
       (define k (gensym 'k))
       (match-define (cons amount operands) (operands-of product ks k dims))
       (and operands
            (same-set? (remq* (list k) (append-map cdr operands)) ks)
            (whole-axes? (cons (cons g ks) operands) ks es k dims)
            (times amount g ks es (extent-of product dims) `(array-set! ,g (contract (,k) ,ks ,@operands))))]
      [_ #f]))
  ;; SUM makes the elements of G, sums of N terms, and each is still to be multiplied by AMOUNT, which
  ;; was in every term: nothing, where there was none, be AMOUNT what it may
  ;;[ja] 和を作ってから、全項に共通だった数を掛ける。項が 1 つもなければ元はこの数を見ないので、項があることを先に訊く。
  (define (times amount g ks es n sum)
    (define indexed? (pair? (indices-in amount ks)))
    (define multiplied (if indexed? (nest ks es `(array-mul! ,g ,@ks ,amount)) `(array-mul! ,g ,amount)))
    (cond [(eqv? amount 1.0) (folded sum '() '())]
          [(or (digits? g) (not (pure? amount))) #f]
          [(constant? amount) (folded `(begin ,sum ,multiplied) '() '())]
          [(set-empty? (set-intersect (free-symbols n) changing)) (folded `(begin ,sum ,multiplied) '() `((< 0 ,n)))]
          [else #f]))
  ;; the restore: the fibers of r at kts.. -= d[ks..] * (view x js..)
  ;; over the loops ks.., js.. being the summed indices; a d that is one
  ;; number for all of them is no operand
  (define (restore-fold ks es stmt dims)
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
                (folded `(,op2 ,r (contract ,summed ,(cdr lr) (,d ,@ks) ,lx)) (for/list ([v (unbox used)]) (list v es)) '()))))]
      [_ #f]))

  ;; E with what it has of nests as contractions; EXTRA collects the declarations of their operands, and TABLES has
  ;; the operands that are written down
  (define (walk e dims extra tables)
    (define (all ss [dims dims] [extra extra]) (walk-all ss dims extra tables))
    (match e
      [`(with-arrays ,decls ,body ...)
       (let* ([ext (box '())]
              [body2 (all body (append (for/list ([d decls]) (list (car d) (cadr d))) dims) ext)]
              [declared (append (map car decls) (map car dims) outer-names)]
              [new (for/list ([d (reverse (unbox ext))]
                              #:unless (memq (car d) declared))
                     d)])
         `(with-arrays ,(append decls (remove-duplicates new)) ,@body2))]
      [`(range-for (,(? symbol? k) ,n) ,body)
       (let-values ([(ks es stmt) (peel e)])
         (match (or (fold ks es stmt dims)
                    (let ([new (by-name stmt ks dims (lambda (v is) (written-down v is tables)))]) (and new (fold ks es new dims))))
           [(folded form declarations tests)
            (set-add! fired 'matmul)
            (set-box! extra (append declarations (unbox extra)))
            (set! asked (append asked tests))
            form]
           [_ `(range-for (,k ,n) ,@(all (list body)))]))]
      [`(range-for ,b ,ss ...) `(range-for ,b ,@(all ss))]
      [`(begin ,ss ...) `(begin ,@(all ss))]
      [`(,(and head (or 'when 'unless)) ,c ,ss ...) `(,head ,c ,@(all ss))]
      [`(let ,(? list? bs) ,ss ...) `(let ,(walk bs dims extra tables) ,@(all ss))]
      [`(if ,c ,arms ...) `(if ,c ,@(append-map (lambda (a) (all (list a))) arms))]
      [(? pair?) (map (lambda (s) (walk s dims extra tables)) e)]
      [_ e]))
  ;; .. and a list of statements.  A table stands in front of the first that needs it, and around all that follow: as
  ;; long as what it was made of stays the same, they read it, too.
  (define (walk-all ss dims extra tables)
    (match ss
      ['() '()]
      [(cons s more)
       (define old (filter (lambda (t) (still-good? t s)) tables))
       (define new (if tables? (operands-to-write s dims old) '()))
       (define-values (good here) (values (append new old) (append (map declaration new) dims)))
       (define done (cons (walk s here extra good) (walk-all more here extra good)))
       (cond [(null? new) done]
             [else (set-add! fired 'operand) (list (behind new dims done))])]))

  ;; ---- the operands that are no arrays ----
  ;;
  ;; A descent may go along rows that are no rows of an array: without their means, (- (row x k) (vector-ref m k)),
  ;; by their weights, (* (row x k) (row z k)).  The sums over two of them are P*P*N steps, and there is no call
  ;; for them.  Written down they are an array, (row d k), and that takes P*N steps and as many numbers in the memory.
  ;; The products are made of it then, the Gram, the memo and the restoration alike.
  ;;
  ;; It is worth it where a nest has loops beside those that number the operand; one that has none is as
  ;; long as the writing down, and only reads what is there.  What the operand is made of has to be there where it
  ;; is written down, in front of the nest, or of the loops around the nest, which may have no round: its
  ;; indices stay within what is declared (read-inside?), or the nest itself asks for all of it.
  ;;[ja] 配列でない被演算子(平均を引いた行 (- (row x k) (vector-ref m k)) など)は、先に 1 枚の表 d に書いて (row d k) とする。
  ;;[ja] グラム行列も記憶も残差の復元も、その表から作れる。手間は P*N だけで、P*P*N の積が 1 回の呼び出しになる。
  ;;[ja] 表を作るのは、被演算子の添字のほかにもループがある入れ子のためだけ。作る場所で材料が読めること、そのあと変わらないことを確かめる。

  ;; STMT in the loops KS with every operand an array, or #f: for one that is none, V with the indices IS, (NAMED V IS) is
  ;; asked.  All factors of a product that have the same indices are one operand; where the digits count, all that stand
  ;; together, as they stand.
  (define (by-name stmt ks dims named)
    (define (name v is) (if (labels v 'i dims) v (and (pair? is) (named v is))))
    (define (in-place e)
      (match e
        [`(* ,a ,b) #:when (not (equal? (indices-in a ks) (indices-in b ks))) (let ([a (in-place a)] [b (in-place b)]) (and a b `(* ,a ,b)))]
        [_ (match (indices-in e ks) ['() e] [is (name e is)])]))
    (match stmt
      [`(array-set! ,g ,is ... (array-sum ,product)) #:when (digits? g) (match (in-place product) [#f #f] [new `(array-set! ,g ,@is (array-sum ,new))])]
      [`(array-set! ,g ,is ... (array-sum ,product))
       (match-define (cons over under) (factors product))
       (define (operand f) (and (not (one-number? f dims)) (match (indices-in f ks) ['() #f] [is is])))
       (define views
         (for/list ([is (remove-duplicates (filter-map operand (append over under)))])
           (define-values (a b) (apply values (for/list ([es (list over under)]) (filter (lambda (f) (equal? (operand f) is)) es))))
           (cons is (name (quotient-of a b) is))))
       (and (pair? views) (andmap cdr views)
            (let loop ([es over] [left views] [new '()])
              (match es
                ['() `(array-set! ,g ,@is (array-sum ,(quotient-of (append (reverse new) (map cdr left)) (filter-not operand under))))]
                [(cons (app operand (? values is)) es)
                 (define view (assoc is left))
                 (loop es (remq view left) (if view (cons (cdr view) new) new))]
                [(cons e es) (loop es left (cons e new))])))]
      [`(,(or 'array-dec! 'array-inc! 'row-dec! 'row-inc! 'col-dec! 'col-inc!) ,r ,is ... (scale ,ex ,xv))
       (match-define (cons amount v) (amount-and-direction xv dims))
       (define view (name v (indices-in v ks)))
       (and view `(,(car stmt) ,r ,@is (scale ,(if (eqv? amount 1.0) ex `(* ,ex ,amount)) ,view)))]
      [_ #f]))

  ;; the tables to be made in front of the statement S, for which its nests are products of arrays, KNOWN being there
  (define (operands-to-write s dims known)
    (define changed (set-union (written-vars s) (binders s)))
    (define (movable? v is) (set-empty? (set-intersect (set-subtract (free-symbols v) (list->seteq is)) changed)))
    (let look ([e s] [dims (append (map declaration known) dims)] [new '()])
      (define (all ss [dims dims]) (for/fold ([new new]) ([s ss]) (look s dims new)))
      (match e
        [`(with-arrays ,ds ,ss ...) (all ss (append (for/list ([d ds]) (list (car d) (cadr d))) dims))]
        [`(begin ,ss ...) (all ss)]
        [`(let ,(? list?) ,ss ...) (all ss)]
        [`(range-for (,(? symbol?) ,_) ,body)
         (define-values (ks es stmt) (peel e))
         (define wanted new)
         (define (named v is)
           (or (written-down v is (append wanted known))
               (match (and (movable? v is) (operand-table v is ks es dims (eq? e s)))
                 [#f #f]
                 [t (set! wanted (cons t wanted)) (view-of t is)])))
         (define (with-shapes ts) (append (map declaration ts) dims))
         (cond [(fold ks es stmt dims) new]
               [(match (by-name stmt ks dims named) [#f #f] [by-name (fold ks es by-name (with-shapes wanted))]) wanted]
               [else (all (list body))])]
        [`(range-for ,_ ,ss ...) (all ss)]
        [_ new])))

  (define out (walk-all e (for/list ([d outer-decls]) (list (car d) (cadr d))) (box '()) '()))
  (values out (filter (lambda (rule) (set-member? fired rule)) '(operand matmul)) (remove-duplicates asked)))

(define (constant? e) (match e [(? number?) #t] [`(,(or '+ '- '* '/) ,es ...) (andmap constant? es)] [_ #f]))

;; The array NAME, of the shape SHAPE, in which the operand VALUE is written down, MARKS standing in it for the
;; indices; its rows are the operands, or its columns, as PART says, row or col
(struct table (name shape part value marks))
(define (declaration t) (list (table-name t) (table-shape t)))
(define (view-of t is) `(,(table-part t) ,(table-name t) ,@is))
(define (renamed e from to) (for/fold ([e e]) ([a from] [b to]) (subst a b e)))
;; the operand V with the indices IS, if one of TABLES has it
(define (written-down v is tables)
  (for/first ([t tables] #:when (and (= (length is) (length (table-marks t))) (same-value? (renamed v is (table-marks t)) (table-value t))))
    (view-of t is)))
(define (still-good? t s) (not (for/or ([x (free-symbols (table-value t))]) (written-in? s x))))

;; The table for the operand V, with the indices IS, of a nest KS over the extents ES; #f if it cannot be made where V is
;; not asked for, IN-FRONT? saying that it is in front of the nest itself, or is not worth it
(define (operand-table v is ks es dims in-front?)
  (define (extents which?) (for/list ([k ks] [n es] #:when (which? (memq k is))) n))
  (define-values (own others) (values (extents values) (extents not)))
  (define n (extent-of v dims))
  (define by-columns? (match (walk-collect (lambda (e) (match e [`(,(or 'row 'col) . ,is2) (pair? (indices-in is2 is))] [_ #f])) v) [(list _ ... `(col . ,_)) #t] [_ #f]))
  (and n (pair? others) (not (and (andmap number? others) (< (apply * others) 4)))
       (pure? v) (null? (walk-collect (lambda (x) (memq x '(array-sum array-dot array-reduce range-sum))) v))
       (or (read-inside? v (for/hasheq ([i is] [n own]) (values i n)) dims) (and in-front? (subset? others own)))
       (let ([marks (map gensym is)])
         (table (gensym 'd) (if by-columns? (cons n own) (append own (list n))) (if by-columns? 'col 'row) (renamed v is marks) marks))))

;; The statements DONE behind the making of the tables NEW.  They have a scope of their own, in which the tables are only read: a
;; device gets them once (rewrite-blas.scm).
(define (behind new dims done)
  (define (filled t)
    (define-values (ks i) (values (map (lambda (m) (gensym 'k)) (table-marks t)) (gensym 'i)))
    (define at (if (eq? (table-part t) 'col) (cons i ks) (append ks (list i))))
    (nest at (table-shape t) `(array-set! ,(table-name t) ,@at ,(element (renamed (table-value t) (table-marks t) ks) i dims))))
  `(let ,(for/list ([t new]) `(,(table-name t) (make-vector (* ,@(table-shape t)) 0.0)))
     (with-arrays ,(map declaration new)
       ,@(map filled new)
       (with-arrays () ,@done))))
;; the element I of the vector that the expression E is
(define (element e i dims)
  (match e
    [(? (lambda (e) (one-number? e dims))) e]
    [(? symbol?) `(array-ref ,e ,i)]
    [`(row ,a ,js ...) `(array-ref ,a ,@js ,i)]
    [`(col ,a ,js ...) `(array-ref ,a ,i ,@js)]
    [`(,op ,es ...) (cons (if (eq? op 'scale) '* op) (map (lambda (e) (element e i dims)) es))]))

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

(module+ test
  (require rackunit)
  ;; what becomes of the statements ES, which rules fire, and what is to be asked first; the names that are made are numbered
  ;; in the order in which they come.  G, C and D are tables of the derivation if they are in MADE.
  (define shapes '((x (p n)) (z (p n)) (t (n p)) (r (n)) (e (q n)) (m (p)) (s (p)) (b (p)) (g (p p)) (c (p)) (d (p q)) (h (q q)) (idx (q))))
  (define (folds es #:env [env '(#"SCM2CPP_DERIVE" #"1")] #:made [made '(g c d)])
    (define-values (out rules tests)
      (parameterize ([current-environment-variables (apply make-environment-variables env)])
        (fold-matmul es shapes (lambda (a) (memq a made)))))
    (define seen (make-hasheq))
    (define (numbered e)
      (match e
        [(cons a b) (let ([a (numbered a)]) (cons a (numbered b)))]
        [(and (? symbol?) (not (? symbol-interned?)))
         (hash-ref! seen e (lambda () (string->symbol (format "~a~a" (regexp-replace #px"[0-9]+$" (symbol->string e) "") (+ 1 (hash-count seen))))))]
        [_ e]))
    (append (list rules tests) (numbered out)))
  (define (stays es #:env [env '(#"SCM2CPP_DERIVE" #"1")] #:made [made '(g c d)]) (check-equal? (folds es #:env env #:made made) (list* '() '() es)))
  (define library '(#"SCM2CPP_DERIVE" #"1" #"SCM2CPP_BLAS" #"cblas"))
  ;; a product of two rows in loops over both, of one with R, and R without the rows
  (define (gram a b) `(range-for (j p) (range-for (k p) (array-set! g j k (array-sum (* ,a ,b))))))
  (define (memo a) `(range-for (k p) (array-set! c k (array-sum (* ,a r)))))
  (define (restoration a) `(range-for (j p) (array-dec! r (scale (vector-ref b j) ,a))))

  ;; ---- products of arrays
  (check-equal? (folds (list (gram '(row x j) '(row x k)) (memo '(col t k)) (restoration '(row x j))))
                '((matmul) () (array-set! g (contract (k1) (j k) (x j k1) (x k k1))) (array-set! c (contract (k2) (k) (t k2 k) (r k2)))
                           (array-dec! r (contract (j) (i3) (b j) (x j i3)))))
  (stays '((range-for (j p) (range-for (k j) (array-set! g j k (array-sum (* (row x j) (row x k))))))))
  (stays '((range-for (j p) (range-for (k p) (array-set! g k j (array-sum (* (row x j) (row z k))))))))
  ;; a number of all the terms goes behind the sum, if the sum has terms; or to the weights
  (check-equal? (folds (list (gram '(row x j) '(scale 2.0 (row x k)))))
                '((matmul) () (begin (array-set! g (contract (k1) (j k) (x j k1) (x k k1))) (array-mul! g 2.0))))
  (check-equal? (folds (list (memo '(/ (row x k) (vector-ref s k)))))
                '((matmul) ((< 0 n)) (begin (array-set! c (contract (k1) (k) (x k k1) (r k1))) (range-for (k p) (array-mul! c k (/ 1.0 (vector-ref s k)))))))
  (check-equal? (folds (list (memo '(scale 2.0 (row x k))))) '((matmul) () (array-set! c (contract (k1) (k) ((* 2.0 r) k1) (x k k1)))))
  (check-equal? (folds (list (restoration '(scale (vector-ref s j) (row x j))))) '((matmul) () (array-dec! r (contract (j) (i1) ((* b s) j) (x j i1)))))
  (stays (list (gram '(row x j) '(scale (f k) (row x k)))))
  ;; .. but not where the loops have promised their digits
  (define tenths (gram 0.1 '(* (row x j) (row x k))))
  (stays (list tenths) #:made '())
  (stays (list tenths '(range-for (j p) (vector-set! b j (array-ref g j j)))))
  (check-equal? (car (folds (list tenths) #:made '() #:env library)) '(matmul))

  ;; ---- operands that are no arrays
  (define (centred k) `(- (row x ,k) (vector-ref m ,k)))
  (define descent (list (gram (centred 'j) (centred 'k)) (memo (centred 'k)) (restoration (centred 'j))))
  (define (with-table . ss)
    `((operand matmul) ()
      (let ((d1 (make-vector (* p n) 0.0)))
        (with-arrays ((d1 (p n)))
          (range-for (k2 p) (range-for (i3 n) (array-set! d1 k2 i3 (- (array-ref x k2 i3) (vector-ref m k2)))))
          (with-arrays () ,@ss)))))
  (check-equal? (folds descent)
                (with-table '(array-set! g (contract (k4) (j k) (d1 j k4) (d1 k k4))) '(array-set! c (contract (k5) (k) (d1 k k5) (r k5)))
                            '(array-dec! r (contract (j) (i6) (b j) (d1 j i6)))))
  ;; the digits are those of the loops, for anybody's G: what has one index is written down as it stands
  (define (over-s k) `(/ ,(centred k) (vector-ref s ,k)))
  (check-equal? (folds (list (gram (over-s 'j) (over-s 'k))) #:made '())
                '((operand matmul) ()
                  (let ((d1 (make-vector (* p n) 0.0)))
                    (with-arrays ((d1 (p n)))
                      (range-for (k2 p) (range-for (i3 n) (array-set! d1 k2 i3 (/ (- (array-ref x k2 i3) (vector-ref m k2)) (vector-ref s k2)))))
                      (with-arrays () (array-set! g (contract (k4) (j k) (d1 j k4) (d1 k k4))))))))
  (check-equal? (folds (list (gram '(row x j) '(scale 0.1 (row x k)))) #:made '())
                '((operand matmul) ()
                  (let ((d1 (make-vector (* p n) 0.0)))
                    (with-arrays ((d1 (p n)))
                      (range-for (k2 p) (range-for (i3 n) (array-set! d1 k2 i3 (* 0.1 (array-ref x k2 i3)))))
                      (with-arrays () (array-set! g (contract (k4) (j k) (x j k4) (d1 k k4))))))))
  ;; the table stands in front of loops that do not change what it is made of
  (check-equal? (folds `((range-for (i rounds) ,@(take descent 2) (vector-set! r 0 1.0))))
                (with-table '(range-for (i rounds) (array-set! g (contract (k4) (j k) (d1 j k4) (d1 k k4))) (array-set! c (contract (k5) (k) (d1 k k5) (r k5)))
                                        (vector-set! r 0 1.0))))
  (check-match (folds `((range-for (i rounds) ,(first descent) (vector-set! m 0 1.0)))) `((operand matmul) () (range-for (i rounds) (let . ,_))))
  ;; .. and is good until it is changed
  (check-equal? (folds (list (first descent) '(vector-set! m 0 1.0) (second descent)))
                (with-table '(array-set! g (contract (k4) (j k) (d1 j k4) (d1 k k4))) '(vector-set! m 0 1.0) (second descent)))
  ;; columns, over a number of their own; the product of two rows, which has two factors; one operand that is a row as it is
  (check-equal? (folds (list (gram '(/ (- (col t j) (vector-ref m j)) (vector-ref s j)) '(- (col t k) (vector-ref m k)))))
                '((operand matmul) ((< 0 n))
                  (let ((d1 (make-vector (* n p) 0.0)))
                    (with-arrays ((d1 (n p)))
                      (range-for (i2 n) (range-for (k3 p) (array-set! d1 i2 k3 (- (array-ref t i2 k3) (vector-ref m k3)))))
                      (with-arrays ()
                        (begin (array-set! g (contract (k4) (j k) (d1 k4 j) (d1 k4 k)))
                               (range-for (j p) (range-for (k p) (array-mul! g j k (/ 1.0 (vector-ref s j)))))))))))
  (check-equal? (folds (list (gram '(row x j) '(* (row x k) (row z k)))))
                '((operand matmul) ()
                  (let ((d1 (make-vector (* p n) 0.0)))
                    (with-arrays ((d1 (p n)))
                      (range-for (k2 p) (range-for (i3 n) (array-set! d1 k2 i3 (* (array-ref x k2 i3) (array-ref z k2 i3)))))
                      (with-arrays () (array-set! g (contract (k4) (j k) (x j k4) (d1 k k4))))))))
  ;; not worth it: no loop beside its own, or one of few rounds; the products are loops anyway; the memory counts
  (stays (rest descent))
  (stays '((range-for (k p) (range-for (a 2) (array-set! d k a (array-sum (* (- (row x k) (vector-ref m k)) (row e a))))))))
  (stays descent #:env '())
  (stays descent #:env '(#"SCM2CPP_DERIVE" #"1" #"SCM2CPP_COST" #"memory"))
  ;; a row of which nobody knows that it is there: not to be had in front if the loop beside it may have no round, but where
  ;; the nest itself asks for all of them, yes, if in front of that nest only
  (define (gathered k) `(row x (vector-ref idx ,k)))
  (define gathers `(range-for (a q) (range-for (k q) (array-set! h a k (array-sum (* ,(gathered 'a) ,(gathered 'k)))))))
  (stays `((range-for (j p) (range-for (a q) (array-set! d j a (array-sum (* (row z j) ,(gathered 'a))))))))
  (check-match (folds (list gathers)) `((operand matmul) () (let . ,_)))
  (check-match (folds `((range-for (i rounds) ,gathers (vector-set! r 0 1.0)))) `((operand matmul) () (range-for (i rounds) (let . ,_) . ,_))))
