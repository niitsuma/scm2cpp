#lang racket
;;;; The fixpoint driver of the design note: alternate the improvement
;;;; rules over a statement list until none fires.  Nothing here is
;;;; specific to the lasso; the driver tries each rule anywhere it can
;;;; and keeps whatever strictly went through.
;;;;
;;;;   differencing   a loop that admits incrementalize is replaced by
;;;;                  its derived block, which offers no further scratch
;;;;                  update; the sweeps behind it along the same matrix
;;;;                  go into the same block, and one in a loop, or in an
;;;;                  arm, is found there;
;;;;   subset merge   a fill whose table is an index-restricted
;;;;                  instance of another's is dropped, its reads
;;;;                  redirected -- the column norms fold into the
;;;;                  Gram diagonal here; one that the caller sees
;;;;                  is filled from the other instead;
;;;;   normalization  a fill element that inlines to slice views,
;;;;   + lowering     distributes, and lowers to a table of sums for
;;;;                  each lag is rewritten in place, the table built
;;;;                  in a local scope just before it, and a sum that
;;;;                  may have lost its digits made again behind it
;;;;                  (rewrite-lagsum.scm).  The sums of windows alone
;;;;                  are left to rewrite-rangefold.scm.
;;;;
;;;; Each firing deletes a table, removes a scratch traversal, or
;;;; replaces folds by table reads, so the loop descends a cost order
;;;; and the fuel bound is never the thing that stops it.  Rules
;;;; refuse rather than half-fire: a failed lowering leaves its fill
;;;; exactly as written.

(require (only-in (file "rewrite-incremental.scm") incrementalize free-symbols bound-to unchanged)
         (only-in (file "sexp-walk.scm") subst walk-collect)
         (only-in (file "rewrite-precompute.scm")
                  precompute-const table-subset-plan apply-table-merge read-entries has-fold?
                  dead-fill-plan)
         (only-in (file "rewrite-normalize.scm")
                  collect-fill-defs fill-of after-fill inline-normalize inlined normalized normalize-fold)
         (only-in (file "out-of-sight.scm") mentions names-apart? written-vars binders)
         (only-in (file "rewrite-lagsum.scm") lag-lower lowering lowering-tests lowering-reads with-reads with-vectors vector-of vector-of-element)
         (only-in (file "rewrite-contract.scm") contract-axis)
         (only-in (file "rewrite-cost.scm")
                  program-cost program-space poly<? outgrows? poly-eval)
         (only-in (file "rewrite-raise.scm") raise-loops))

(provide derive-fixpoint/log
         try-differencing try-merge try-precompute try-entry try-lower try-dead-fill
         speculation-ok? memory-objective? counts)

(define (walk-sites e)
  (let loop ([e e] [acc '()])
    (let ([acc (if (pair? e) (cons e acc) acc)])
      (if (pair? e)
          (loop (cdr e) (loop (car e) acc))
          acc))))

;; ---- differencing: the first statement incrementalize accepts ----

;; V is the scratch vector, or a list of them: each is tried where the ones
;; before it have nothing.  (RESTORE? V) may be #t, #f, or 'auto.  Auto decides from the statement
;; list alone: restoration is owed exactly when some later statement
;; still reads the scratch vector.  For a kernel that declares its
;; scratch locally and never looks at it after the sweep -- the
;; recommended shape -- this is a syntactic fact, and no
;; interprocedural liveness is involved.  The parameter-liveness pass
;; remains the licence for kernels that do expose the scratch in
;; their signature.
;; Only sweep-shaped statements are offered: a range-for, a do loop or a
;; named let.  Any other form in statement position is entered and its
;; statements offered in turn, so a kernel whose sweep sits under a
;; (let ((stop 0)) ..) derives too, with the tables built in front of
;; the sweep loop, not in front of the let; and so is a loop that is none itself, whose sweeps
;; then have a memo in each of its rounds.  The derived block is a
;; let, and must be -- with restoration on it contains a memo context
;; and an update of the scratch vector, which is exactly the shape
;; differencing looks for, and re-differencing its own emission
;; regresses forever.  The head test is this rule's instance of sealing
;; rule output against re-application: the let itself is no loop,
;; and its statements each lack one half of the shape (the fills read
;; the scratch but do not update it, the restoration updates it but
;; does not read it, the sweep no longer mentions it).  A sweep that restores it in between and makes the tables
;; anew has both, and is known by the marker of that, (%anew V STATEMENT ..).
;; Sweeps that stand one after the other along the same directions are one: they have the kernel, and the
;; memo, in common.  A block that outgrows the sweep is none: that of a
;; single round, say, in which nothing is asked for twice.
;;[ja] V は作業配列(複数ならリスト)。文の並びの中のループを順に試し、ループでない文や、そのままでは差分化できない
;;[ja] ループは中の文を試す。同じ行列に沿った掃引が並んでいれば、核とメモを共有する 1 つの掃引として扱う。どんな大きさでも
;;[ja] 元より手間が増え、その差も大きさとともに開くもの(1 回しか回らない掃引など)は採らない。
(define (try-differencing stmts v shapes restore? [changing (seteq)] [only-if void] [pays-if void])
  ;; one that binds V is the loop around it, and has another V in every round
  (define (read-in? v es) (for/or ([e es]) (and (not (set-member? (binders e) v)) (positive? (mentions v e)))))
  (define (sweep? s) (match s [`(,(or 'range-for 'do) . ,_) #t] [`(let ,(? symbol?) . ,_) #t] [_ #f]))
  (define (done? v ss) (pair? (walk-collect (lambda (e) (match e [`(%anew ,of . ,_) (positive? (mentions v of))] [_ #f])) ss)))
  ;; the statements SS differenced together, as (BLOCK TESTS PAYS), or #f
  (define (block ss v after firsts)
    (define tests '()) (define pays '())
    (define new
      (and (not (done? v ss))
           (incrementalize (match ss [(list s) s] [_ `(begin ,@ss)]) v shapes #:changing changing #:firsts firsts
                           #:restore? (match (restore? v) ['auto (read-in? v after)] [r r])
                           #:only-if (lambda (ts) (set! tests ts)) #:pays-if (lambda (ts) (set! pays ts)))))
    (define (cost ss) (program-cost ss shapes '() #:loops #t))
    (and new (set-empty? (set-intersect (free-symbols pays) changing)) (not (outgrows? (cost (list new)) (cost ss)))
         (list new tests pays)))
  (define (differenced ss after firsts)
    (and (sweep? (car ss))
         (for/or ([v (if (list? v) v (list v))])
           (define one (block (list (car ss)) v (append (cdr ss) after) firsts))
           ;; the sweeps of V that come next, and what stands behind them.  Between two of them nothing may have to do with V, but for
           ;; a statement that changes it, a factor of all of it say
           (define rows
             (let loop ([k 1] [more (cdr ss)])
               (match more
                 ['() '()]
                 [(cons s more) (cond [(zero? (mentions v s)) (loop (+ k 1) more)]
                                      [(not (set-member? (written-vars s) v)) '()]
                                      [(sweep? s) (cons (+ k 1) (loop (+ k 1) more))]
                                      [else (loop (+ k 1) more)])])))
           (define together
             (and one (for/or ([k (reverse rows)])
                        (define all (block (take ss k) v (append (drop ss k) after) firsts))
                        (and all (equal? (caddr all) (caddr one)) (cons all (drop ss k))))))
           (match (or together (and one (cons one (cdr ss))))
             [(cons (list new tests pays) more) (only-if tests) (pays-if pays) (cons new more)]
             [_ #f]))))
  (and v (not (null? v)) (first-rewritten stmts differenced #:loops? #t)))

;; STMTS with the first statement that F has another for replaced by that one,
;; or #f.  The statements of a let, a begin or a with-arrays are offered after
;; the form itself, and if LOOPS? so are those of a loop and the arms of a test.  F is given the list that
;; starts with the statement, what runs after that, and FIRSTS, what variables are whenever one comes to it, and
;; gives the list in its place, or #f.
;;[ja] 文の並びのうち、f が別の文を返す最初の文をそれに置き換えたもの。なければ #f。let、begin、with-arrays の
;;[ja] 中の文も(loops? ならループの中と条件の枝の文も)、その式自身のあとに順に試す。f には、その文から始まる並び、
;;[ja] そのあとに動く文、そこへ来るたびに変数が持っている値(分かるものだけ)を渡す。ループの中の文のあとには、ループ全体が
;;[ja] もう一度動く。
(define (first-rewritten stmts f [after '()] [firsts '()] #:loops? [loops? #f])
  (match stmts
    ['() #f]
    [(cons s more)
     (define later (append more after))
     (define (inside head ss [later later] [firsts firsts]) (let ([new (first-rewritten ss f later firsts #:loops? loops?)]) (and new (append head new))))
     (define (in-round xs head ss) (inside head ss (cons s later) (bound-to xs #f (unchanged firsts s))))
     ;; an arm, or another place for one statement
     (define (arm e) (let ([new (inside '() (list e))]) (and new (match new [(list e) e] [_ `(begin ,@new)]))))
     (cond [(f stmts after firsts)]
           [(match s
              [`(let ,(and bs `((,xs ,vs) ...)) ,ss ...) (inside (list 'let bs) ss later (bound-to xs vs firsts))]
              [`(with-arrays ,ds ,ss ...) (inside (list 'with-arrays ds) ss)]
              [`(begin ,ss ...) (inside '(begin) ss)]
              [(? (lambda (_) (not loops?))) #f]
              [(or `(do ,(and bs `((,xs . ,_) ...)) ,x ,ss ...) `(let ,(? symbol? bs) ,(and x `((,xs . ,_) ...)) ,ss ...)) (in-round xs (list (car s) bs x) ss)]
              [`(range-for ,b ,ss ...) (in-round (list (car b)) (list 'range-for b) ss)]
              [`(,(or 'when 'unless) ,c ,ss ...) (inside (list (car s) c) ss)]
              [`(if ,c ,a ,b) (cond [(arm a) => (lambda (a) `(if ,c ,a ,b))] [(arm b) => (lambda (b) `(if ,c ,a ,b))] [else #f])]
              [_ #f])
            => (lambda (new) (cons new more))]
           [(first-rewritten more f after (unchanged firsts s) #:loops? loops?) => (lambda (new) (cons s new))]
           [else #f])]))

;; ---- the fills that say what an array is ----

;; The declarations that STMTS see: DIMS, the function's own, and those of the
;; with-arrays in them, which are the tables of rules that have fired.
(define (declared stmts dims)
  (append dims (append-map (lambda (e) (match e [`(with-arrays ,(? list? ds) . ,_) ds] [_ '()])) (walk-collect pair? stmts))))
;; The definitions in STMTS (collect-fill-defs) of whole arrays: what is read
;; beyond the part that a fill covers was there before it.
;;[ja] 配列全体を埋める充填だけが定義になる。一部だけ埋める充填では、残りの要素は前からの値のまま。
(define (whole-fills stmts dims)
  (define shapes (declared stmts dims))
  (for/list ([d (collect-fill-defs stmts)] #:when (match (assq (car d) shapes) [(list _ ns) (equal? ns (caddr d))] [_ #f])) d))

;; ---- subset merge, with the merged fills dropped ----

;; The comparison runs modulo normalization: each definition is
;; inlined and distributed before the subset search, so two fills that
;; write the same table through different doorways -- array-dot
;; against array-sum of a product, or a read of a defined array
;; against its unfolded form -- still recognize each other.  Only the
;; comparison sees the normalized text; the program keeps its own,
;; which is why this costs nothing and cannot oscillate.  Extra driver
;; rounds could never recover these merges: the rules are functions of
;; the program text, so a zero-firing round is already the fixpoint.
(define (normal-defs stmts dims)
  (define raw (whole-fills stmts dims))
  (for/list ([d raw])
    (match-define (list name idx exts expr) d)
    (define others (filter (lambda (o) (not (eq? (car o) name))) raw))
    (list name idx exts
          (or (inline-normalize expr others dims) (normalize-fold expr)))))

;; a loop that does nothing but fill one of the arrays NAMES, as often as it likes
(define (fills? s names)
  (let loop ([s s] [depth 0])
    (match s
      [`(range-for (,_ ,_) ,inner) (loop inner (add1 depth))]
      [`(,(or 'vector-set! 'array-set!) ,(? symbol? a) ,_ ...)
       (and (> depth 0) (memq a names) #t)]
      [_ #f])))

(define (drop-fills e names)
  (let go ([e e])
    (cond [(fills? e names) 0]
          [(list? e) (map go e)]
          [else e])))

;; E without the table X that nobody reads any more, where it is made there
;;[ja] だれも読まなくなった表 x を、e の中で作っているなら、その束縛と宣言を除く。
(define (without-table x e)
  (define (block head ds ss) (if (null? ds) `(begin ,@ss) `(,head ,ds ,@ss)))
  (let go ([e e])
    (match e
      [`(let ,(? list? bs) ,ss ...)
       #:when (match (assq x bs) [(list _ `(make-vector . ,_)) #t] [_ #f])
       (block 'let (filter (lambda (b) (not (eq? (car b) x))) bs)
              (let without ([e ss])
                (match e
                  [`(with-arrays ,(? list? ds) ,ss ...) #:when (assq x ds) (block 'with-arrays (filter (lambda (d) (not (eq? (car d) x))) ds) (without ss))]
                  [(? list?) (map without e)]
                  [_ e])))]
      [(? list?) (map go e)]
      [_ e])))

;; STMTS with the fill of the table SMALL, sums, behind that of BIG, where each element
;; is one of BIG's, ELEM; or #f, if that one is not made further down, whenever this one is
;;[ja] 表 small の充填(総和)を、もう一方の表 big の充填のすぐ後ろへ移し、要素を big から読むようにする。big がそれより後で必ず作られるの
;;[ja] でなければ #f。
(define (filled-behind stmts small big elem)
  (define (with-elem s) (match s [`(range-for ,b ,s) `(range-for ,b ,(with-elem s))] [(list set a is ... _) `(,set ,a ,@is ,elem)]))
  (define (behind ss table f) (first-rewritten ss (lambda (ss after firsts) (and (fill-of (car ss) table) (f (car ss) (cdr ss))))))
  (behind stmts small (lambda (s ss) (and (has-fold? s) (behind ss big (lambda (b ss) (list* b (with-elem s) ss)))))))

;; A table that somebody reads when the statements are over stays, filled from the other one.
;; One that is read before the other table is there, where nobody sees that
;; one (it is bound by a let that is over), or as a whole, stays as it is.
;;[ja] 文の並びが終わったあとで読まれる表は残し、もう一方の表から埋める。もう一方の表ができる前や、それを束縛する let の外で読まれる表、
;;[ja] 丸ごと渡される表は、元のまま残す。
(define (try-merge stmts [live-out '()] [dims '()])
  (define defs (normal-defs stmts dims))
  (for/fold ([merged #f]) ([m (table-subset-plan defs)])
    (match-define (list small big _) m)
    (define now (or merged stmts))
    (define (read-there e) (apply-table-merge e (list m) defs))
    (define stays? (memq small live-out))
    (define-values (after-small after-big) (values (after-fill now small) (after-fill now big)))
    (define new
      (and after-small after-big		; the other one may be gone by now, or read this one
           (<= (mentions small after-small) (mentions small after-big))
           (if stays?
               (filled-behind now small big (read-there `(array-ref ,small ,@(cadr (assq small defs)))))
               (drop-fills (read-there now) (list small)))))
    (cond [(not (and new (or stays? (zero? (mentions small new))) (names-apart? new))) merged]
          [stays? new]
          [else (without-table small new)])))

;; ---- const folds hoisted out of their loops ----

;; precompute-const carries its own cost gate -- only a fold
;; re-evaluated across iterations its table would absorb fires -- so
;; the driver may offer it every statement every round without
;; re-hoisting the builds it already emitted.
(define (try-precompute stmts [shapes '()] [changing (seteq)] [only-if void])
  (first-rewritten stmts (lambda (ss after firsts) (let ([new (and (pair? (car ss)) (precompute-const (car ss) shapes changing only-if firsts))]) (and new (cons new (cdr ss)))))))

;; ---- what a table has already ----

;; A fold behind the fill of a table that has it, in the same list of statements, is read from there
(define (try-entry stmts shapes)
  (define defs (whole-fills stmts shapes))
  (first-rewritten stmts #:loops? #t
                   (lambda (ss after firsts)
                     (for/or ([d defs] #:when (fill-of (car ss) (car d)))
                       (define more (read-entries (cdr ss) d shapes))
                       (and (not (equal? more (cdr ss))) (cons (car ss) more))))))

;; ---- normalization + lag lowering on a fill element ----

;; Both fill shapes lower the same way; they differ in the licence.
;; A rank-two fill replaces extent-many folds per table row, so a
;; successful lowering is kept outright.  A rank-one fill is not
;; locally profitable -- the table costs about what the folds did --
;; and is kept speculatively: only when the rewrite leaves some fill
;; with no reader, so the dead-fill rule collects it next round, does
;; the candidate stand; otherwise it rolls back.  This is the
;; enabling-credit acceptance of the design note in its smallest form.
(define (lower-replacement low vectors fill behind)
  (match-define (lowering tables build _ _) low)
  (define made (for/list ([d vectors]) (match-define (vector-of name n _ _) d) (list name (list n))))
  `(let ,(for/list ([d (append made tables)]) `(,(car d) (make-vector ,(size-of (cadr d)) 0.0)))
     (with-arrays ,(append made tables)
       ,@(for/list ([d vectors]) (match-define (vector-of name n t e) d) `(range-for (,t ,n) (array-set! ,name ,t ,e)))
       ,build
       ,fill
       ,@behind
       0)))
(define (size-of extents) (match extents [(list n) n] [ns `(* ,@ns)]))

;; The speculative licence, in three layers.  With concrete sizes the
;; unified cost polynomial decides outright: both programs are
;; cleaned of dead fills and the candidate must cost strictly less.
;; Without sizes the symbolic comparison decides where it can --
;; every extent at least one -- and where it is silent, the old
;; enabling test stands: the candidate must leave some fill NEWLY
;; unread, one that was not already dead before it.
;; SCM2CPP_COST=memory flips the objective order: allocated cells
;; decide, and the time comparison below becomes the tiebreak. The
;; default is the time-first behaviour, unchanged.
(define (memory-objective?)
  (equal? (getenv "SCM2CPP_COST") "memory"))

(define (speculation-ok? stmts cand live-out dims base-exts sizes)
  (define (cleanup s)
    (let loop ([s s])
      (cond [(try-dead-fill s live-out) => loop] [else s])))
  (define cls (cleanup stmts))
  (define clc (cleanup cand))
  (define cs (program-cost cls dims base-exts))
  (define cc (program-cost clc dims base-exts))
  (define (time-decides)
    (cond
      [(and sizes (poly-eval cc sizes) (poly-eval cs sizes))
       (< (poly-eval cc sizes) (poly-eval cs sizes))]
      [(poly<? cc cs) #t]
      [(poly<? cs cc) #f]
      [else (pair? (remove* (dead-fill-plan stmts live-out)
                            (dead-fill-plan cand live-out)))]))
  (if (not (memory-objective?))
      (time-decides)
      (let ([ss (program-space cls dims base-exts)]
            [sc (program-space clc dims base-exts)])
        (cond
          [(and sizes (poly-eval sc sizes) (poly-eval ss sizes))
           (cond [(< (poly-eval sc sizes) (poly-eval ss sizes)) #t]
                 [(> (poly-eval sc sizes) (poly-eval ss sizes)) #f]
                 [else (time-decides)])]
          [(poly<? sc ss) #t]
          [(poly<? ss sc) #f]
          [else (time-decides)]))))

(define (try-lower stmts base-exts live-out dims sizes [changing (seteq)] [only-if void])
  (define ds (whole-fills stmts (shapes-of dims base-exts)))
  (define counted (counts stmts base-exts dims))
  (define (attempt site elem coord-exts rebuild speculative?)
    (define a-name (car rebuild))
    (define others (filter (lambda (d) (not (eq? (car d) a-name))) ds))
    ;; the element with the rows it reads in their place, and the differences in those as vectors
    (define in-place (inlined elem others dims))
    (define-values (with-names vectors) (if in-place (with-vectors in-place base-exts coord-exts counted) (values #f '())))
    (define norm (and with-names (normalized with-names)))
    (define exts (append (for/list ([d vectors]) (match-define (vector-of name n _ _) d) (cons name n)) base-exts))
    ;; A rank-two fill is lowered whether or not inlining changed
    ;; its element: one written as sums of slice products from the
    ;; start (lag-gram.scm, no design array at all) is as much a lag
    ;; table as one that reads a design.  The speculative site (a
    ;; vector fill) keeps the old test, which is what stops it from
    ;; lowering its own result again.
    ;;[ja] 階数 2 の充填は、インライン展開で要素が変わらなくても下げる。
    ;;[ja] 最初からスライス積の和で書かれた充填(lag-gram.scm、設計行列
    ;;[ja] なし)も、設計行列を読む充填と同じくラグ表だからである。
    ;;[ja] 投機的な箇所(ベクトルの充填)は従来の判定のまま。
    (define low (and norm (or (not speculative?) (not (equal? norm elem))) (lag-lower norm exts coord-exts counted)))
    (define doubts (and low (in-doubt with-names low)))
    (and doubts
         (let ([new (with-reads norm low)])
           (and (not (asks-for? 'windows new))
                (set-empty? (set-intersect (free-symbols (lowering-tests low)) changing))
                ;; the tables are made before the fill, and the fill may have to be done again: of no array that it changes
                (not (asks-for? a-name (if (null? doubts) (append (map vector-of-element vectors) (map car (lowering-reads low))) elem)))
                (let* ([behind (if (null? doubts) '() (list (made-again a-name doubts coord-exts ((cdr rebuild) elem) (read-by elem norm others))))]
                       [cand (subst site (lower-replacement low vectors ((cdr rebuild) new) behind) stmts)])
                  ;; what was inlined may be seen elsewhere only
                  (and (names-apart? cand)
                       (or (not speculative?)
                           (speculation-ok? stmts cand live-out dims base-exts sizes))
                       (begin (only-if (lowering-tests low)) cand)))))))
  (for/or ([site (walk-sites stmts)])
    (match site
      [`(range-for (,(? symbol? w) ,P)
          (range-for (,(? symbol? i) ,N)
            (array-set! ,(? symbol? a) ,w2 ,i2 ,elem)))
       #:when (and (eq? w w2) (eq? i i2))
       (attempt site elem (list (cons w P) (cons i N))
                (cons a (lambda (e)
                          `(range-for (,w ,P)
                             (range-for (,i ,N)
                               (array-set! ,a ,w ,i ,e)))))
                #f)]
      [`(range-for (,(? symbol? k) ,P)
          (,(and setter (or 'array-set! 'vector-set!))
           ,(? symbol? a) ,k2 ,elem))
       #:when (eq? k k2)
       (attempt site elem (list (cons k P))
                (cons a (lambda (e)
                          `(range-for (,k ,P) (,setter ,a ,k ,e))))
                #t)]
      [_ #f])))
(define (asks-for? x e) (pair? (walk-collect (lambda (y) (eq? y x)) e)))

;; ---- .. and what it is good for ----

;; A sum over products of differences is made of several lag sums, and one over products of window sums of a sum of those: where these are
;; large beside what is left of them, that has their rounding for its digits.  So somebody has to see that it is large enough: the
;; list of (VALUE . SIZE) for the sums in the element E, its rows in place, that are no longer one sum of products,
;; SIZE being as large as what VALUE has been added up from.  #f where that cannot be told.
;;[ja] 差の積の総和はラグの和いくつかの加減になり、窓の和の積の総和はラグの和を足し上げたものになる。足すものに比べて結果が小さければ、残るのは
;;[ja] 丸め誤差である。そこで、積の和 1 つではなくなった総和について、(値 . 足したものの大きさ) の並びを返す。値が小さすぎないかは実行時に
;;[ja] 調べる。大きさが分からなければ #f。
(define (in-doubt e low)
  (define (folds e) (match e [`(,(or 'array-sum 'array-dot) . ,_) (list e)] [(? pair?) (append (folds (car e)) (folds (cdr e)))] [_ '()]))
  (define (read-for e) (assoc e (lowering-reads low)))
  (define (number? e) (null? (folds e)))
  ;; what is multiplied by a number has the digits that it had
  (define (bare e) (match e [`(* ,(? number?) ,a) (bare a)] [_ e]))
  (define (size e)
    (match e
      [(app read-for (list _ _ size)) size]
      [`(,(or '+ '-) ,a ,b) (let ([a (size a)] [b (size b)]) (and a b `(+ ,a ,b)))]
      [`(* ,(? number? s) ,a) (let ([a (size a)]) (and a `(* (abs ,s) ,a)))]
      [_ #f]))
  (define (one-sum? e) (match (read-for e) [(list _ read size) (equal? size `(abs ,read))] [_ #f]))
  (define found
    (for*/list ([f (remove-duplicates (folds e))] [n (in-value (bare (normalize-fold f)))]
                #:unless (or (one-sum? n) (equal? n (with-reads n low))))
      (cons (with-reads n low) (size n))))
  (and (andmap cdr found) found))

;; A value is good if it is no less than 2^-23 of what it was added up from: 30 bits of the 53 are left then.  The sums
;; of rewrite-rangefold.scm, which have to be 2^30 times as large as what an addition has lost, are held to the same.
(define least-part (expt 2.0 -23))

;; The statement that looks at the DOUBTS about the elements of A, and makes A again as it was written, by FILL, if there is one that is
;; not good, or no number: with the rows that FILL reads, the definitions ROWS, made there, for nobody else may need them.  No rule is to
;; see those statements, only the names in them: until TIDY they are in a box, (%again! A BOX NAME ..).
;;[ja] 疑いのある値を全要素について調べ、桁の足りないもの(NaN も)が 1 つでもあれば、配列 a を元の書き方(fill)で計算し直す文。fill が読む行は、
;;[ja] ほかに読む人がいなければもう無いので、その場で作る。規則には中の文を見せず、中で使う名前だけを見せる。そのため tidy までは箱に
;;[ja] 入れて (%again! a 箱 名前 ..) と書く。
(define (made-again a doubts coord-exts fill rows)
  (define lost (gensym 'lost))
  (define tests (remove-duplicates (for/list ([d doubts]) `(>= (abs ,(car d)) (* ,least-part ,(cdr d))))))
  (define again
    (match rows
      ['() fill]
      [_ `(let ,(for/list ([d rows]) `(,(car d) (make-vector ,(size-of (caddr d)) 0.0)))
            (with-arrays ,(for/list ([d rows]) (list (car d) (caddr d)))
              ,@(for/list ([d rows])
                  (match-define (list x is ns e) d)
                  (for/foldr ([s `(array-set! ,x ,@is ,e)]) ([i is] [n ns]) `(range-for (,i ,n) ,s)))
              ,fill
              0))]))
  ;; each name that it binds is another one
  (define bound (sort (set->list (binders again)) symbol<?))
  (define hidden (for/fold ([s again]) ([x bound]) (subst x (gensym x) s)))
  ;; the variables in E: all names but those that a list starts with
  (define (variables e) (match e [(? symbol?) (list e)] [(cons a es) (append (if (symbol? a) '() (variables a)) (append-map variables es))] [_ '()]))
  `(let ((,lost 0))
     ,(for/foldr ([s `(if ,(match tests [(list t) t] [_ `(and ,@tests)]) 0 (set! ,lost 1))]) ([c coord-exts]) `(range-for (,(car c) ,(cdr c)) ,s))
     (if (= ,lost 1) (%again! ,a ,(box hidden) ,@(remq* (cons a bound) (remove-duplicates (variables again)))) 0)))
;; the definitions in DEFS that E asks for and its form NORM does not
(define (read-by e norm defs) (filter (lambda (d) (and (asks-for? (car d) e) (not (asks-for? (car d) norm)))) defs))

;; ---- fills nothing reads ----

(define (try-dead-fill stmts live-out)
  (let ([plan (dead-fill-plan stmts live-out)])
    (and (pair? plan) (drop-fills stmts plan))))

;; The names in STMTS that are never negative: a loop's counter and an extent,
;; if nothing gives the name another value.
;;[ja] STMTS の中で負にならない名前。ループのカウンタと軸の長さのうち、ほかの値を持つことのないもの。
(define (counts stmts base-exts dims)
  (define named
    (for/fold ([s (list->seteq (filter symbol? (flatten (list (map cdr base-exts) (map cdr dims)))))]) ([e (walk-collect pair? stmts)])
      (match e [`(range-for (,(? symbol? i) ,n) ,_ ...) (set-union (set-add s i) (if (symbol? n) (seteq n) (seteq)))] [_ s])))
  (set-subtract named (written-vars stmts) (binders stmts '(range-for))))

;; The declarations of matrices and tensors, and those of vectors, as one list
(define (shapes-of dims exts) (append dims (for/list ([e exts]) (list (car e) (list (cdr e))))))

;; The rank-one extents the body itself declares (the tables rules
;; built, in their with-arrays), added to the function's own: a later
;; rule reads slices of them.
(define (nested-extents stmts)
  (for*/list ([e (walk-collect pair? stmts)]
              #:when (and (eq? (car e) 'with-arrays) (pair? (cdr e)) (list? (cadr e)))
              [d (cadr e)]
              #:when (and (pair? d) (pair? (cdr d)) (list? (cadr d)) (= 1 (length (cadr d)))))
    (cons (car d) (car (cadr d)))))

;; ---- the loop ----

;; Every round offers every rule; the loop ends only when a full
;; round fires nothing, which is the fixpoint itself -- a first round
;; with no firing means the program already was one.  The log names
;; each firing in order, so a caller can see which rules carried a
;; derivation and which had nothing to do.  After those it has the
;; tests that must hold at the start of the function for the result to be right, (< 0 ITERS) say, and, as
;; (pays (< P N)), those under which the differenced sweeps are to be faster than they were.
;;[ja] 記録には、働いた規則の名前のあとに、関数の先頭で成り立っていなければならない条件を並べる。結果が正しいためのもの
;;[ja] ((< 0 iters) など)と、差分化した掃引が元より速いためのもの((pays (< p n)) の形)。
(define (derive-fixpoint/log stmts v beta
                             #:restore? [restore? #t]
                             #:extents [base-exts '()]
                             #:live-out [live-out #f]
                             #:dims [dims '()]
                             #:sizes [sizes #f])
  (define outs (or live-out (list beta)))
  (define base-exts0 base-exts)
  (define changing (set-union (binders stmts) (written-vars stmts)))
  (define tests '())
  (define (only-if ts) (set! tests (remove-duplicates (append tests ts))))
  (define pays '())
  (define (pays-if ts) (set! pays (remove-duplicates (append pays (for/list ([t ts]) `(pays ,t))))))
  (let loop ([stmts stmts] [fired '()] [fuel 20])
    (define (fire tag s) (loop s (cons tag fired) (sub1 fuel)))
    (define base-exts (remove-duplicates (append base-exts0 (nested-extents stmts))
                                         #:key car))
    (define shapes (shapes-of dims base-exts))
    (cond [(zero? fuel) (values stmts (append (reverse fired) tests pays))]
          [(raise-loops stmts dims base-exts)
           => (lambda (s) (fire 'raise s))]
          [(try-differencing stmts v shapes (if (procedure? restore?) restore? (lambda (_) restore?)) changing only-if pays-if)
           => (lambda (s) (fire 'differencing s))]
          [(try-merge stmts outs shapes) => (lambda (s) (fire 'merge s))]
          [(try-precompute stmts (declared stmts shapes) changing only-if) => (lambda (s) (fire 'precompute s))]
          [(try-entry stmts (declared stmts shapes)) => (lambda (s) (fire 'entry s))]
          [(try-lower stmts base-exts outs dims sizes changing only-if)
           => (lambda (s) (fire 'lower s))]
          [(contract-axis stmts dims outs) => (lambda (s) (fire 'contract s))]
          [(try-dead-fill stmts outs) => (lambda (s) (fire 'dead-fill s))]
          [else (values stmts (append (reverse fired) tests pays))])))

