#lang racket
;;;; What the program writes, and who can see it.
;;;;
;;;; Facts about the whole program, found on its text before any C++ is
;;;; written and asked for by the emitter and by the passes before it:
;;;;
;;;;   mutation-summary     each function -> the parameters it may write
;;;;   row-alias-root       the names a let binds to a row of an array
;;;;   second-names         the names a let or a loop gives to a vector that is
;;;;                        there already: another variable's, one of two
;;;;   same-vector          per function, names that may be one vector
;;;;   fn-globals-read / -written   the top-level variables it touches
;;;;   top-function-forms / top-other-forms   the program, by function
;;;;   param-observable     the written parameters a caller can see
;;;;
;;;; compute-param-liveness! fills all of them for one program (through
;;;; compute-mutation-summaries!); stmt-writes? and expr-mutated-params
;;;; are the questions put to them.  The tables are keyed by the names of
;;;; the program as written: the emitter, which works on renamed
;;;; variables, hands its renaming's inverse to set-alias-name-fn!.
;;[ja] プログラムが何を書き換えるか、その書き込みが誰に見えるか。
;;[ja] C++ を出す前にプログラムの文面から求める表と、それを引く問い合わせ。
;;[ja] compute-param-liveness! が 1 つのプログラムについて全部の表を作る。
;;[ja] 表は書かれたとおりの名前で引く(出力器は set-alias-name-fn! に逆の対応を渡す)。

(require srfi/1)
(require (only-in "rewrite-cxx.scm" vref-root vref-depth sexp-has? flatten-symbols))
(require (only-in "custom-binding.scm" binding-op? binding-op-mutates))

(provide
 ;; the tables
 mutation-summary same-vector fn-globals-read fn-globals-written
 top-function-forms top-other-forms
 ;; filling them
 compute-param-liveness! compute-mutation-summaries! compute-vector-params!
 ;; names as written
 set-alias-name-fn! alias-name alias-roots row-roots row-arrays value-names
 ;; the questions
 non-mutating-heads stmt-writes? expr-mutated-params row-alias? row-alias-ok? vector-use?
 function-written-params function-output-params function-scratch-params
 param-liveness-alist)

;;;; ---------------- write-free analysis ----------------
;;;;
;;;; "Write-free" is deliberately not called const. C's const is a promise
;;;; over a binding's whole lifetime, declared up front and enforced by the
;;;; compiler; write-freedom is a fact about one region of the program,
;;;; discovered afterwards by analysis. The same array is typically written
;;;; while it is filled and write-free from then on, a phase change const
;;;; cannot express. Where a whole parameter really is write-free for the
;;;; whole call, that does coincide with const, and the code generator then
;;;; emits the C++ keyword; the region-local notion is the more general one.
;;;;
;;;; mutation-summary maps each top-level function name to the 0-based
;;;; indices of the parameters it may write to -- directly through set!,
;;;; vector-set! and the like, or by passing the parameter on to a call
;;;; that writes it. Computed as a fixpoint from the empty map, which
;;;; terminates because the sets only grow.

;;[ja] 関数名 → その関数が書き込む仮引数の添字集合(不動点で計算)。
(define mutation-summary (make-hasheq))

;; Heads that never write to their arguments. Anything absent from this
;; list and without a summary is assumed to write every argument, so an
;; omission here only makes the analysis more conservative, never wrong.
;;[ja] 引数を書き換えないと分かっている頭部記号の一覧。ここにも
;;[ja] mutation-summary にもない頭部は全引数を書くとみなすので、
;;[ja] 抜けがあっても解析が保守的になるだけで間違いにはならない。
(define non-mutating-heads
  '(let let* letrec letrec* lambda define if cond when unless begin do else
    quote and or not delay make-promise
    make-hash hash-ref hash-has-key? hash-count memo-range
    vector-ref list-ref vector-length length car cdr cons list make-list
    make-vector display newline string-append number->string
    string-length string-ref substring string-copy make-string string-upcase
    string-downcase string<? string>? string=? char->integer integer->char
    char-upcase char-downcase char-alphabetic? char-numeric? char-whitespace?
    string->number error vector-map vector-for-each map for-each
    + - * / remainder quotient modulo max min abs expt
    sqrt sin cos tan exp log atan asin acos floor inexact->exact exact->inexact vector-copy
    zero? even? odd? negative? positive? null? pair?
    < > <= >= = eq? eqv? equal?))

;; Forcing a promise writes it: the runtime's promise memoises into
;; itself, so (force p) mutates p, and (force (vector-ref tab i)) mutates
;; tab: no loop that forces one runs on threads, and none is reached
;; through a const name. The variable a force reaches is the root of its
;; argument's access path.
;;[ja] force の引数 e がたどるアクセス経路の根にある変数を返す。
;;[ja] vector-ref や car などを剥がして根の記号に至れなければ #f。
;;[ja] 実行時の promise は自分自身にメモ化するので force は書き込み扱い。
(define (forced-root e)
  (match e
    [(? symbol? v) v]
    [`(,(? (lambda (h) (memq h '(vector-ref list-ref car cdr))) _) ,x ,_ ...)
     (forced-root x)]
    [_ #f]))

;; Rows bound by a let, (let ((row (vector-ref m i))) ..), are m's own rows
;; in Scheme, and the emitter binds them as references (clet-binding) when
;; nothing in the let's body can tell a reference from Scheme's sharing:
;; the name is never re-pointed by set! nor captured by a lambda, the
;; array is never re-pointed nor handed whole to a call, and no write
;; replaces the row or a row above it.  ROW-ALIAS-ROOT maps each such name
;; to the variable it was read from, so that a write through the row
;; counts as a write of the array: in the mutation summaries (constness),
;; in stmt-writes?, and in the parallel loops' dependence test.  Only names
;; the body uses as a vector are entered (a scalar read out of an array is
;; no alias).
;;[ja] let で取り出した行 (let ((row (vector-ref m i))) ..) は Scheme では m の
;;[ja] 行そのもの。本体の中で参照と共有の違いが見えないとき(名前を set! で
;;[ja] 付け替えない、lambda で捕まえない、配列を付け替えない・まるごと渡さない、
;;[ja] 行やその上の段を差し替える書き込みがない)、出力器は参照で束縛する。
;;[ja] row-alias-root はそうした名前から元の変数への表で、行を通じた書き込みを
;;[ja] 配列への書き込みとして数えるために使う(変更の要約、stmt-writes?、
;;[ja] 並列ループの依存判定)。本体でベクタとして使う名前だけを入れる。
(define row-alias-root (make-hasheq))
;; The table is keyed by the names of the program as written; the emitter
;; works on renamed variables (row -> row1), and sets ALIAS-NAME-FN to its
;; renaming's inverse, so that both sides of every lookup and comparison
;; below are names as written.
;;[ja] 表は書かれたとおりの名前で引く。出力器は名前を付け替えた変数
;;[ja] (row -> row1)を扱うので、alias-name-fn に付け替えの逆(orgn)を
;;[ja] 入れ、引くときも比べるときも元の名前にそろえる。
(define alias-name-fn (lambda (x) x))
(define (set-alias-name-fn! f) (set! alias-name-fn f))
(define (alias-name x) (if (symbol? x) (alias-name-fn x) x))
;; The other names a vector goes by, (let ((d a)) ..), (let ((d (if c a b)))
;; ..), (do ((cur a nxt) (nxt b cur)) ..): d may be a's vector or b's, cur
;; and nxt either's.  SECOND-NAMES maps each to those variables.
;;[ja] ベクタの別名(let の名前、条件で選んだ名前、ループの変数)から、そのベクタを持ちうる変数への表。
(define second-names (make-hasheq))
;; The named lets, name -> functions.  A call of one hands its variables
;; the vectors SECOND-NAMES has them down for, and what writes them is a
;; write through those names: the call is none itself.
;;[ja] 名前付き let の名前。その呼び出しは変数にベクタを渡すだけで(対応は second-names にある)、
;;[ja] 書き込みはその変数を通した書き込みとして数えるので、呼び出し自体は何も書かない。
(define named-lets (make-hasheq))
(define (named-let? f fn) (and fn (memq fn (hash-ref named-lets (alias-name f) '())) #t))
;; Either table: name -> ((function . variable) ..), a name being bound in
;; several lets, and in several functions, where it is another variable.
;; What stands outside every function is main's, where C++ has it.  A
;; question that does not say which function it is about, FN, gets what any
;; of them has.
;;[ja] どちらの表も 名前 -> ((関数 . 変数) ..)。同じ名前でも関数が違えば別の変数なので、
;;[ja] 関数ごとに分ける。関数の外の文は、C++ では main に入るので main のものとする。
;;[ja] どの関数の話か分からない問い合わせ(fn が #f)には全部を返す。
(define (roots-in table x fn)
  (filter-map (lambda (e) (and (or (not fn) (eq? (car e) fn)) (cdr e))) (hash-ref table x '())))
(define (add-roots! table fn x roots)
  (hash-update! table x (lambda (l) (remove-duplicates (append (map (lambda (r) (cons fn r)) roots) l))) '()))
;; the arrays X, a name bound by a let to a row, is a row of
(define (row-arrays x [fn #f]) (roots-in row-alias-root x fn))
;; What the value of E is where that has a name: a variable or a row,
;; (vector-ref P i), of a choice every arm's; nothing for what E makes
(define (value-names e)
  (match e
    [(? symbol?) (list e)]
    [`(vector-ref ,_ ,_) (list e)]
    [`(scm2cpp-unbox ,b) (value-names b)]
    [`(if ,_ ,a ,b) (append (value-names a) (value-names b))]
    [`(cond (,_ ,ess ...) ...) (append-map (lambda (es) (if (pair? es) (value-names (last es)) '())) ess)]
    [`(do ,_ (,_ ,_ ... ,r) ,_ ...) (value-names r)]
    [`(,(or 'begin 'let 'let* 'letrec) ,_ ... ,b) (value-names b)]
    [_ '()]))
;; ... and the variables whose vectors, or rows of them, those are
(define (value-roots e)
  (append-map (lambda (n) (if (symbol? n) (list n) (value-roots (vref-root n)))) (value-names e)))
;; X's root and every name between, as written: a write through X writes
;; each of them.  Of the two, ROW-ROOTS follows only the names of rows.
(define (alias-roots x [fn #f]) (roots-through (list row-alias-root second-names) x fn))
(define (row-roots x [fn #f]) (roots-through (list row-alias-root) x fn))
(define (roots-through tables x fn)
  (let loop ([todo (value-roots x)] [seen '()])
    (if (null? todo)
        (reverse seen)
        (let ([r (alias-name (car todo))])
          (if (memq r seen)
              (loop (cdr todo) seen)
              (loop (append (append-map (lambda (t) (roots-in t r fn)) tables) (cdr todo)) (cons r seen)))))))
(define vector-params (make-hasheq))   ; f -> indices of its vector parameters
;; X is used as a vector in BODY: it is, or may be, the vector of a read, a
;; length or a write
(define (used-as-vector? body x)
  (define (x? e) (memq x (value-names e)))
  (let walk ([e body])
    (match e
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'vector-length 'vector-set! 'vector-fill! 'vector-copy) ,(? x?) ,_ ...) #t]
      [`(,(or 'vector-map 'vector-for-each) ,_ ,(? x?)) #t]
      [(? pair?) (or (walk (car e)) (walk (cdr e)))]
      [_ #f])))
;; May X, bound to INIT in a let whose body is BODY, be a reference?
(define (row-alias-ok? x init body)
  (define (in-box? e) (match e [`(vector-ref ,y ,_) (in-box? y)] [`(scm2cpp-unbox ,_) #t] [_ #f]))
  (define root (and (pair? init) (eq? (car init) 'vector-ref) (not (in-box? init)) (vref-root init)))
  (define depth (vref-depth init))
  (and (symbol? root) (>= depth 1) (not (eq? root x))
       (let walk ([e body])
         (match e
           [`(quote ,_) #t]
           [`(set! ,y ,val) (and (not (memq y (list x root))) (walk val))]
           [`(lambda ,_ ...) (not (sexp-has? e (list x)))]
           [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
            ;; (vector-set! TGT i v) replaces level depth(TGT)+1 under
            ;; TGT's root: the row itself or one above it when that is
            ;; at most the row's depth
            (and (not (and (eq? (vref-root tgt) root)
                           (<= (+ 1 (vref-depth tgt)) depth)))
                 (not (eq? tgt root))
                 (walk tgt) (andmap walk rest))]
           [`(,(? symbol? f) ,args ...)
            #:when (not (memq f non-mutating-heads))
            (and (not (memq root args)) (andmap walk args))]
           [(? pair?) (and (walk (car e)) (walk (cdr e)))]
           [_ #t]))))
;; Every such binding of PROG into row-alias-root, and the other names of
;; its vectors into second-names.  A name counts as a vector when the
;; body uses it as one, or hands it to a function of the program whose
;; parameter there is used as one.
(define (collect-row-aliases! prog)
  (hash-clear! row-alias-root)
  (hash-clear! second-names)
  (hash-clear! named-lets)
  (compute-vector-params! prog)
  (for ([form (match prog [`(begin ,fs ...) fs] [_ (list prog)])])
    (collect-names! (match form [`(define (,(? symbol? f) . ,_) ,_ ...) f] [_ 'main]) form)))
(define (collect-names! fn form)
  (define (also! x es scope)            ; X is given the vectors of ES in turn
    (when (vector-use? scope x) (given! x es)))
  (define (given! x es)
    (for ([n (append-map value-names es)] #:unless (eq? n x))
      (add-roots! (if (symbol? n) second-names row-alias-root) fn x (value-roots n))))
  ;; the variables XS of a loop, each given ESS: one that only hands its
  ;; vector on to another, or takes it from there, holds vectors as well
  (define (loop-given! xs ess scope)
    (define (linked? x y) (or (memq y (append-map value-names (cdr (assq x given)))) (memq x (append-map value-names (cdr (assq y given))))))
    (define given (map cons xs ess))
    (let grow ([vs (filter (lambda (x) (vector-use? scope x)) xs)])
      (define more (filter (lambda (x) (and (not (memq x vs)) (ormap (lambda (v) (linked? x v)) vs))) xs))
      (if (null? more)
          (for ([x vs]) (given! x (cdr (assq x given))))
          (grow (append vs more)))))
  (let walk ([e form])
    (match e
      [`(quote ,_) (void)]
      [`(,(or 'let 'let*) ,(? list? bs) ,body ...)
       (let loop ([bs bs])
         (unless (null? bs)
           (match (car bs)
             [`(,(? symbol? x) ,init)
              (let ([scope (append (map (lambda (b) (if (pair? b) (cadr b) b)) (cdr bs)) body)])
                ;; a row that is no reference is a second name all the same: where
                ;; the let is a call on the spot, C++ hands it the row itself
                (cond [(row-alias? x init scope) (add-roots! row-alias-root fn x (list (vref-root init)))]
                      [(match init [`(vector-ref ,_ ,_) #t] [_ #f])
                       (when (vector-use? scope x) (add-roots! second-names fn x (value-roots init)))]
                      [else (also! x (list init) scope)]))]
             [_ (void)])
           (loop (cdr bs))))
       (for-each walk bs) (for-each walk body)]
      [`(do ,(? list? bs) ,test ,body ...)
       (let ([bs (filter (lambda (b) (and (pair? b) (symbol? (car b)) (list? b))) bs)])
         (loop-given! (map car bs) (map cdr bs) (cons test body)))
       (for-each walk bs) (walk test) (for-each walk body)]
      [`(let ,(? symbol? loop) ((,(? symbol? xs) ,inits) ...) ,body ...)
       (loop-given! xs (loop-arguments loop inits body) body)
       ;; (one name for a loop and for something else: not known)
       (when (= 1 (count (lambda (x) (eq? x loop)) (bound-names form)))
         (hash-update! named-lets loop (lambda (l) (cons fn l)) '()))
       (for-each walk inits) (for-each walk body)]
      [(? pair?) (walk (car e)) (walk (cdr e))]
      [_ (void)])))
;; E without its calls of LOOP
(define (drop-calls loop e)
  (cond [(and (pair? e) (eq? (car e) loop)) #f]
        [(pair? e) (cons (drop-calls loop (car e)) (drop-calls loop (cdr e)))]
        [else e]))
;; the names bound in E, each as often as it is
(define (bound-names e)
  (match e
    [`(quote ,_) '()]
    [`(lambda ,ps ,b ...) (append (flatten-symbols ps) (append-map bound-names b))]
    [`(define (,f . ,ps) ,b ...) (append (flatten-symbols ps) (list f) (append-map bound-names b))]
    [`(define ,(? symbol? x) ,v) (cons x (bound-names v))]
    [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,b ...)
     (append (filter-map (lambda (x) (and (pair? x) (car x))) bs)
             (append-map bound-names bs) (append-map bound-names b))]
    [`(let ,(? symbol? n) ,(? list? bs) ,b ...)
     (append (list n) (filter-map (lambda (x) (and (pair? x) (car x))) bs)
             (append-map bound-names bs) (append-map bound-names b))]
    [(? list?) (append-map bound-names e)]
    [_ '()]))
;; what each variable of the named let LOOP is given: its first value,
;; and that argument of every call of LOOP in BODY
(define (loop-arguments loop inits body)
  (define calls
    (let find ([e body])
      (match e
        [`(quote ,_) '()]
        [`(,(== loop) ,args ...) (append (if (= (length args) (length inits)) (list args) '()) (find args))]
        [(? pair?) (append (find (car e)) (find (cdr e)))]
        [_ '()])))
  (for/list ([i inits] [k (in-naturals)]) (cons i (map (lambda (args) (list-ref args k)) calls))))
;; vector-params: each function of PROG -> the indices of the parameters
;; its body uses as vectors
(define (compute-vector-params! prog)
  (hash-clear! vector-params)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  ;; again while one more is found: a parameter may only be handed on
  (let fix ()
    (define found
      (for/list ([d forms])
        (match d
          [`(define (,(? symbol? f) ,ps ...) ,body ...)
           (cons f (for/list ([p ps] [i (in-naturals)] #:when (and (symbol? p) (vector-use? body p))) i))]
          [_ #f])))
    (unless (for/and ([d found]) (or (not d) (equal? (cdr d) (hash-ref vector-params (car d) #f))))
      (for ([d found] #:when d) (hash-set! vector-params (car d) (cdr d)))
      (fix))))
;; X, bound to INIT over SCOPE, is a row of INIT's array that may be a
;; reference and is used as a vector: in SCOPE, or handed to a function of
;; the program whose parameter there is used as one.
(define (row-alias? x init scope)
  (and (row-alias-ok? x init scope) (vector-use? scope x)))
;; ... or given to another name that is used as one, SEEN those asked for already
(define (vector-use? scope x [seen '()])
  (define (given-on? y es form)         ; to Y, bound in FORM, whose values ES are
    (and (symbol? y) (not (eq? y x)) (not (memq y seen))
         (memq x (append-map value-names es))
         (vector-use? form y (cons x seen))))
  (or (used-as-vector? scope x)
      (let walk ([e scope])
        (define (parts) (or (walk (car e)) (walk (cdr e))))
        (match e
          [`(quote ,_) #f]
          [`(,(? symbol? f) ,args ...)
           #:when (hash-ref vector-params f #f)
           (or (for/or ([a args] [i (in-naturals)])
                 (and (memq x (value-names a)) (memv i (hash-ref vector-params f)) #t))
               (ormap walk args))]
          [`(let ,(? symbol? loop) ((,xs ,inits) ...) ,body ...)
           (or (for/or ([y xs] [es (loop-arguments loop inits body)]) (given-on? y es e)) (parts))]
          [`(,(or 'let 'let* 'letrec 'do) ,(? bindings? bs) ,_ ...)
           (or (for/or ([b bs]) (given-on? (car b) (cdr b) e)) (parts))]
          [`(,(or 'define 'set!) ,(? symbol? y) ,v) (or (given-on? y (list v) scope) (walk v))]
          [(? pair?) (parts)]
          [_ #f]))))
(define (bindings? bs) (and (list? bs) (andmap (lambda (b) (and (list? b) (pair? b) (symbol? (car b)))) bs)))
;; A let, do or named let as (BINDINGS . the other forms), else #f.  A
;; binding (d a) is no call of d: what is written through d counts as
;; written to a, the tables above having d as a name of a's.  NAMES-UNKNOWN:
;; the variables a binding gives its name to that the tables do not know of,
;; though the forms SCOPE use the name as a vector.
;;[ja] let・do・名前付き let を (束縛 . 残りの形) に分ける。束縛 (d a) は d の呼び出しではない。
;;[ja] d を通した書き込みは、上の表に d が a の別名として載っているので a への書き込みと数える。
(define (binding-form e)
  (match e
    [`(let ,(? symbol?) ,(? bindings? bs) ,es ...) (cons bs es)]
    [`(,(or 'let 'let* 'letrec 'letrec* 'do) ,(? bindings? bs) ,es ...) (cons bs es)]
    [_ #f]))
(define (names-unknown b bs es fn)
  (define known (alias-roots (car b) fn))
  (define more (filter (lambda (e) (and (symbol? e) (not (memq (alias-name e) known)))) (cdr b)))
  (if (and (pair? more) (vector-use? (append (append-map cdr bs) es) (car b))) more '()))
;; The members of PARAMS that EXPR, of the function FN, may write to.
;;[ja] 式 expr が書き込む可能性のある仮引数を params の中から集めて返す。
;;[ja] set! や vector-set! などの直接の書き込みに加え、summary 済みの
;;[ja] 関数や binding 宣言の mutates 節を介した間接の書き込みも数える。
;;[ja] 未知の呼び出し先には渡した引数すべてを書くと仮定する。
(define (expr-mutated-params expr params [fn #f])
  (define (roots x) (alias-roots x fn))
  (define (handed as)                   ; to a callee not known: it may write any of them
    (filter (lambda (a) (and (symbol? a) (memq a params)))
            (append-map (lambda (a) (if (symbol? a) (roots a) (list a))) as)))
  (let walk ([expr expr])
   (match expr
    [`(quote ,_) '()]
    [(or `(lambda ,_ ,es ...) `(define (,_ . ,_) ,es ...)) (append-map walk es)]
    [`(set! ,x ,e)
     (append (if (memq x params) (list x) '())
	     (walk e))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set! memo-call))) _) ,x ,es ...)
     (append (filter (lambda (r) (memq r params)) (roots x))
	     (walk x)
	     (append-map walk es))]
    [(app binding-form (cons bs es))
     (append (append-map (lambda (b) (append (handed (names-unknown b bs es fn)) (append-map walk (cdr b)))) bs)
             (append-map walk es))]
    [`(force ,e)
     (let ([r (forced-root e)])
       (append (if (and r (memq r params)) (list r) '())
	       (walk e)))]
    [`(,(? symbol? f) ,args ...)
     (append
      (cond
       [(hash-ref mutation-summary f #f)
	=> (lambda (idxs)
	     (append-map (lambda (i)
			   (if (< i (length args))
				(filter (lambda (r) (memq r params)) (roots (list-ref args i)))
				'()))
			 idxs))]
       ;; A binding-declared operation writes exactly the argument
       ;; positions its mutates clause names; the gate is what backs the
       ;; declaration up.
       [(binding-op? f)
	(append-map (lambda (i)
		      (if (< i (length args))
			   (filter (lambda (r) (memq r params)) (roots (list-ref args i)))
			   '()))
		    (binding-op-mutates f))]
       [(or (memq f non-mutating-heads) (named-let? f fn)) '()]
       ;; Unknown callee -- a closure held in a variable, say: assume it
       ;; writes every parameter it is handed.
       [else (handed args)])
      (append-map walk args))]
    [(? list?) (append-map walk expr)]
    [_ '()])))

;; Two facts the parallel loops' dependence test needs beyond a loop's
;; own text, both on the names as written.
;;
;; same-vector: per function, pairs of names that may be one vector: a
;; let, do or named-let variable and the name (or either arm of the if)
;; it is given, first or later, and two parameters some call may pass one vector to:
;; the same name, two names of the caller's that may be one vector, or a
;; name and a global the callee mentions.
;; fn-globals: each function -> the top-level variables it mentions,
;; and the ones it assigns or may write into, calls included.
;; The statements of the top level, and the values of its definitions, are
;; main's in both.
;;[ja] 並列ループの依存判定が、ループの本文の外から必要とする 2 つの事実。
;;[ja] same-vector: 関数ごとの、同じベクタかもしれない名前の組(let や do の
;;[ja] 変数とその初期値、同じベクタかもしれない 2 つを渡す呼び出しがある仮引数。
;;[ja] 呼び出し元での別名、大域変数、関数の値を通した呼び出しも数える)。
;;[ja] fn-globals-*: 関数が(呼び出し先も含めて)触る大域変数と、書く大域変数。
(define same-vector (make-hasheq))      ; f -> list of (name . name)
(define fn-globals-read (make-hasheq))
(define fn-globals-written (make-hasheq))
(define (collect-shared-names! prog)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (define globals
    (filter-map (lambda (f) (match f [`(define ,(? symbol? x) ,_) x] [_ #f])) forms))
  (define params (make-hasheq))
  (define calls (make-hasheq))
  (hash-clear! same-vector)
  (hash-clear! fn-globals-read)
  (hash-clear! fn-globals-written)
  (define (pair! f a b) (hash-update! same-vector f (lambda (l) (cons (cons a b) l)) '()))
  (define (note! t f xs) (hash-update! t f (lambda (l) (remove-duplicates (append xs l))) '()))
  ;; calls: (caller callee args), the callee #f or a local name when it is
  ;; a function value; inner: (function . parameters) of every lambda
  (define sites '())
  (define inner '())
  (define (vector-names a)
    (match a
      [(? symbol?) (list a)]
      [`(,(or 'vector-ref 'scm2cpp-unbox) ,_ ,_ ...) (let ([r (vref-root a)]) (if (symbol? r) (list r) '()))]
      [`(if ,_ ,x ,y) (append (vector-names x) (vector-names y))]
      [_ '()]))
  (define (site! f h args) (set! sites (cons (list f h (map vector-names args)) sites)))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,ps) ,_ ...) (hash-set! params f ps)]
      [_ (void)]))
  (for ([d forms])
    (match (match d [`(define ,(? symbol?) ,v) `(define (main) ,v)] [`(define (,_ . ,_) ,_ ...) d] [_ `(define (main) ,d)])
      [`(define (,(? symbol? f) . ,_) ,body ...)
       (define (whole e) (filter symbol? (value-names e)))      ; rows are row-alias-root's
       (define (start! b)
         (match b
           [`(,(? symbol? x) ,init ,_ ...) (for ([y (whole init)] #:unless (eq? x y)) (pair! f x y))]
           [_ (void)]))
       ;; The variables XS of a loop, each given the values of ES in turn.
       ;; Two that take turns, (do ((cur a nxt) (nxt b cur)) ..), are never
       ;; one vector unless a and b are; but either may be a, which counts
       ;; where the loop's body has a of its own accord.
       (define (start-loop! xs ess body)
         (define given (for/list ([x xs] [es ess]) (cons x (remq x (remove-duplicates (append-map whole es))))))
         (define (of x) (cdr (assq x given)))
         (for ([x xs])
           (define turns
             (let grow ([seen (list x)])
               (let ([more (remove-duplicates (filter (lambda (y) (and (memq y xs) (not (memq y seen)))) (append-map of seen)))])
                 (if (null? more) seen (grow (append more seen))))))
           (define (outside ys) (filter (lambda (y) (not (memq y xs))) ys))
           (define others (outside (append-map of turns)))
           (for ([y (if (ormap (lambda (y) (or (memq y globals) (sexp-has? body (list y)))) others)
                        (append (remq x turns) others)
                        (outside (of x)))])
             (pair! f x y))))
       (let ([syms (remove-duplicates (flatten-symbols body))])
         (note! calls f (filter (lambda (s) (hash-has-key? params s)) syms))
         (note! fn-globals-read f (filter (lambda (s) (memq s globals)) syms)))
       (define bound (bound-names d))
       (let walk ([e body])
         (match e
           [`(quote ,_) (void)]
           [`(let ,(? symbol? loop) ((,(? symbol? xs) ,inits) ...) ,b ...)
            (start-loop! xs (loop-arguments loop inits b) (drop-calls loop b))]
           [`(do ((,(? symbol? xs) ,ess ...) ...) ,b ...) (start-loop! xs ess b)]
           [`(,(or 'let 'let* 'letrec) ,(? list? bs) ,_ ...) (for-each start! bs)]
           [`(set! ,(? symbol? x) ,v)
            (when (symbol? v) (pair! f x v))
            (when (memq x globals) (note! fn-globals-written f (list x)))]
           [`(,(? symbol? h) ,args ...)
            ;; a call that may write an argument, or a write form: the
            ;; global it reaches
            (unless (memq h non-mutating-heads)
              (note! fn-globals-written f
                     (filter (lambda (g) (memq g globals)) (append-map (lambda (a) (alias-roots a f)) args))))
            (when (or (hash-has-key? params h) (memq h bound) (memq h globals))
              (site! f h args))]
           [`((,_ ...) ,args ...) (site! f #f args)]
           [_ (void)])
         ;; a lambda, or a function defined inside: its parameters may be
         ;; handed what it captures
         (match e
           [(or `(lambda ,(? list? ps) ,b ...) `(define (,(? symbol?) . ,(? list? ps)) ,b ...))
            (set! inner (cons (cons f ps) inner))
            (let ([free (filter (lambda (x) (and (memq x bound) (not (memq x ps)) (used-as-vector? b x)))
                                (remove-duplicates (flatten-symbols b)))])
              (for* ([p ps] #:when (used-as-vector? b p) [x free]) (pair! f p x)))]
           [_ (void)])
         (when (pair? e) (walk (car e)) (walk (cdr e))))]
      [_ (void)]))
  ;; The parameters a call may pass one vector to, until nothing is
  ;; added: a pair found for a caller makes pairs for its callees.  A call
  ;; of a function value may reach every function used as a value, and
  ;; every lambda, of as many parameters.
  (define values-used
    (let ([seen (make-hasheq)])
      (let walk ([e (map (lambda (d) (match d [`(define ,_ ,b ...) b] [_ d])) forms)] [head? #f])
        (cond [(symbol? e) (when (and (not head?) (hash-has-key? params e)) (hash-set! seen e #t))]
              [(pair? e) (let loop ([e e] [head? #t])
                           (when (pair? e) (walk (car e) head?) (loop (cdr e) #f)))]
              [else (void)]))
      (hash-keys seen)))
  (define (add! f a b)
    (let ([l (hash-ref same-vector f '())])
      (cond [(or (eq? a b) (member (cons a b) l) (member (cons b a) l)) #f]
            [else (pair! f a b) #t])))
  (let fix ()
    (define changed #f)
    (define classes (make-hash))
    (define (class-of f x)
      (hash-ref! classes (cons f x)
        (lambda ()
          (let grow ([seen (list x)])
            (let ([more (remove-duplicates
                         (filter (lambda (y) (not (memq y seen)))
                                 (append
                                  (append-map (lambda (y) (row-arrays y f)) seen)
                                  (append-map (lambda (p)
                                                (cond [(memq (car p) seen) (list (cdr p))]
                                                      [(memq (cdr p) seen) (list (car p))]
                                                      [else '()]))
                                              (hash-ref same-vector f '())))))])
              (if (null? more) seen (grow (append more seen))))))))
    (for ([s sites])
      (match-define (list f h args) s)
      (define n (length args))
      (define cs (map (lambda (names) (append-map (lambda (x) (class-of f x)) names)) args))
      (define targets
        (cond [(and h (hash-ref params h #f)) => (lambda (ps) (list (cons h ps)))]
              [else (append (map (lambda (g) (cons g (hash-ref params g))) values-used) inner)]))
      (for ([t targets] #:when (and (list? (cdr t)) (= (length (cdr t)) n)))
        (for ([p (cdr t)] [c cs] [i (in-naturals)] #:when (pair? c))
          (for ([x c] #:when (memq x globals))
            (when (add! (car t) p x) (set! changed #t)))
          (for ([q (cdr t)] [d cs] [j (in-naturals)]
                #:when (and (< i j) (ormap (lambda (x) (memq x d)) c)))
            (when (add! (car t) p q) (set! changed #t))))))
    (when changed (fix)))
  ;; what the callees touch
  (let fix ()
    (define changed #f)
    (for* ([(f cs) calls] [c cs] [t (list fn-globals-read fn-globals-written)])
      (define old (hash-ref t f '()))
      (note! t f (hash-ref t c '()))
      (unless (= (length old) (length (hash-ref t f '()))) (set! changed #t)))
    (when changed (fix))))

;;[ja] プログラム中の各トップレベル関数について、書き込む可能性のある
;;[ja] 仮引数の添字集合を mutation-summary に計算して入れる。空の表から
;;[ja] 始めて変化がなくなるまで繰り返す不動点計算で、集合は増えるだけ
;;[ja] なので必ず停止する。
;; the definition of each top-level function, by name
(define top-function-forms (make-hasheq))
;; the program's other top-level forms
(define top-other-forms '())
(define (compute-mutation-summaries! prog)
  (collect-row-aliases! prog)
  (collect-shared-names! prog)
  (hash-clear! mutation-summary)
  (let ([defs (filter (lambda (f) (match f [`(define (,_ ,_ ...) ,_ ...) #t] [_ #f]))
		      (match prog [`(begin ,forms ...) forms] [_ (list prog)]))])
    (hash-clear! top-function-forms)
    (set! top-other-forms
	  (filter (lambda (f) (not (memq f defs)))
		  (match prog [`(begin ,forms ...) forms] [_ (list prog)])))
    (for ([d defs])
      (match d [`(define (,f ,_ ...) ,_ ...)
                (hash-set! mutation-summary f '())
                (hash-set! top-function-forms f d)]))
    (let fix ()
      (let ([changed #f])
	(for ([d defs])
	  (match d
	    [`(define (,f ,ps ...) ,body ...)
	     (let* ([m (remove-duplicates
			(append-map (lambda (e) (expr-mutated-params e ps f)) body))]
		    [idxs (sort (filter-map (lambda (x) (index-of ps x)) m) <)])
	       (unless (equal? idxs (hash-ref mutation-summary f))
		 (set! changed #t)
		 (hash-set! mutation-summary f idxs)))]))
	(when changed (fix))))))

;;;; ---------------- parameter liveness ----------------
;;;;
;;;; mutation-summary says which parameters a function MAY WRITE; this pass
;;;; says which of those writes anyone can SEE. A written parameter whose
;;;; final contents no caller ever reads is not an output but a workspace
;;;; the caller happens to be allocating -- build-S's q and cs are the
;;;; standing examples -- and a rewrite is free to treat it as internal:
;;;; allocate it inside, drop the final restoration the derivation
;;;; performs for visibility, shrink the ABI. The --derive hook
;;;; (derive-source-maybe) consumes it: a scratch that is not an output
;;;; is left unrestored.
;;;;
;;;; The computation mirrors the mutation fixpoint, one level up: a write
;;;; is observable if, at some call site, the argument it lands in is
;;;; still wanted afterwards. "Wanted" is decided per call site, in the
;;;; caller:
;;;;
;;;;   * the argument variable occurs in a form that may still evaluate
;;;;     after the call -- computed against evaluation order, with every
;;;;     enclosing loop's whole body counted as after (the next iteration
;;;;     sees it, and a repeated call reads what the previous one wrote);
;;;;   * or the argument is a parameter of the caller whose own index is
;;;;     already observable -- the fixpoint step, sets only grow;
;;;;   * or the argument is neither a parameter nor locally bound, i.e. a
;;;;     global someone else can read;
;;;;   * or the variable is aliased: it occurs somewhere whose immediate
;;;;     parent is not a call to a known head, e.g. as a bare let-binding
;;;;     right-hand side, and from then on a second name can read it
;;;;     behind the ordered check's back.
;;;;
;;;; Roots: a program with a main is closed, and main is its one entry;
;;;; every written parameter of main is observable and everything else is
;;;;  reached from call sites. A file without a main is a library -- every
;;;; function is an entry point, every written parameter is an output, and
;;;; the analysis correctly reports nothing exploitable.

;;[ja] 関数名 → 書き込みが呼び出し側から「見える」仮引数の添字集合。
;;[ja] mutation-summary の部分集合。--derive の復元判定が使う。
(define param-observable (make-hasheq))

;; Heads whose plain arguments cannot smuggle a vector past the ordered
;; check: calls to translated functions (they appear in mutation-summary)
;; and primitives that read or write elements without retaining their
;; argument. cons and list retain; a binding pair is not a call at all;
;; both therefore fall through to the alias rule.
;;[ja] 頭部 h の直下に置かれた引数が別名を作らないと言えるかを返す。
;;[ja] 翻訳済み関数の呼び出しと、引数を保持しない基本操作だけを認める。
;;[ja] cons や list は引数を保持するので含めない。
(define (alias-benign-head? h)
  (or (hash-has-key? mutation-summary h)
      (memq h '(vector-ref vector-length vector-set! display write newline
                hash-ref hash-set! hash-has-key? hash-count memo-call memo-range
                let let* letrec do if cond when unless begin and or not else
                + - * / remainder quotient modulo max min abs expt sqrt
                sin cos tan exp log floor exact->inexact
                < > <= >= = zero? even? odd? negative? positive?
                eq? eqv? equal?))))

;; Symbols in BODY with at least one occurrence in a non-benign position.
;;[ja] body の中で、別名を作りうる位置に一度でも現れた記号の集合を
;;[ja] ハッシュ表として返す。そうした変数は順序に基づく生存判定を
;;[ja] すり抜けて別名から読まれうるので、常に観測可能とみなす。
(define (aliased-symbols body)
  (define acc (make-hasheq))
  ;;[ja] 式 f を走査し、benign? が偽の位置にある記号を acc に記録する。
  ;;[ja] 頭部が良性なら直下の引数は良性、そうでなければ非良性として下る。
  (define (walk f benign?)
    (cond [(symbol? f) (unless benign? (hash-set! acc f #t))]
          [(and (pair? f) (eq? (car f) 'quote)) (void)]
          [(pair? f)
           (let ([b (and (symbol? (car f)) (alias-benign-head? (car f)))])
             ;; the head position itself is a reference only for calls
             (for ([sub (cdr f)]) (walk sub b))
             (unless (symbol? (car f)) (walk (car f) #f)))]
          [else (void)]))
  (for ([f body]) (walk f #f))
  acc)

;; Symbols bound by let, let*, do or a named let anywhere in BODY.
;;[ja] body 内のどこかで let 系や do、名前付き let によって束縛される
;;[ja] 記号の集合をハッシュ表として返す。仮引数でも局所変数でもない
;;[ja] 記号を大域変数と判定するために使う。
(define (locally-bound-symbols body)
  (define acc (make-hasheq))
  ;;[ja] 束縛の組 b の変数名を acc に登録する。
  (define (bind! b) (when (and (pair? b) (symbol? (car b)))
                      (hash-set! acc (car b) #t)))
  ;;[ja] 式 f を再帰的にたどり、束縛形に出会うたびに bind! を呼ぶ。
  (define (walk f)
    (match f
      [`(quote ,_) (void)]
      [`(let ,(? symbol? nm) ,bs ,body ...)
       (hash-set! acc nm #t) (for-each bind! bs) (for-each walk (append (map cdr bs) body))]
      [`(,(or 'let 'let* 'letrec) ,bs ,body ...)
       (for-each bind! bs) (for-each walk (append (append-map cdr bs) body))]
      [`(do ,bs ,_ ,body ...)
       (for-each bind! bs) (for-each walk (append (append-map cdr bs) (cdr f)))]
      [(? list?) (for-each walk f)]
      [_ (void)]))
  (for ([f body]) (walk f))
  acc)

;; Every call to a translated function inside FORMS, in evaluation order,
;; each with the forms that may still evaluate after it. Loops contribute
;; their whole recurring part as "after" for everything inside them.
;;[ja] body 中にある翻訳済み関数への呼び出しを評価順に集め、それぞれに
;;[ja] 「その後にまだ評価されうる式の列」を添えたリストを返す。
;;[ja] ループの中では繰り返し部分全体を後続として数える。
(define (collect-call-sites body)
  (define out '())
  ;;[ja] 呼び出し call とその後続式 laters の組を結果に積む。
  (define (visit call laters) (set! out (cons (cons call laters) out)))
  ;;[ja] 式列 forms を順に処理する。各式の後続は列の残りと laters。
  (define (seq forms laters)
    (let loop ([fs forms])
      (unless (null? fs)
        (form (car fs) (append (cdr fs) laters))
        (loop (cdr fs)))))
  ;;[ja] 1 つの式 f を形ごとに分解し、部分式へ適切な後続 laters を
  ;;[ja] 付けて下る。翻訳済み関数の呼び出しに達したら visit する。
  (define (form f laters)
    (match f
      [`(quote ,_) (void)]
      [`(let ,(? symbol? _) ,bs ,body ...)
       ;; value-position loop: its whole body may run again
       (let ([cycle body])
         (seq (map cadr (filter pair? bs)) (append cycle laters))
         (for ([b body]) (form b (append cycle laters))))]
      [`(,(or 'let 'let* 'letrec) ,bs ,body ...)
       (seq (map cadr (filter (lambda (b) (and (pair? b) (pair? (cdr b)))) bs))
            (append body laters))
       (seq body laters)]
      [`(do ,bs (,test ,res ...) ,body ...)
       (let* ([inits (map cadr (filter (lambda (b) (and (pair? b) (pair? (cdr b)))) bs))]
              [steps (append-map cddr (filter pair? bs))]
              [cycle (append (list test) res body steps)])
         (seq inits (append cycle laters))
         (for ([c cycle]) (form c (append cycle laters))))]
      [`(if ,c ,t) (form c (cons t laters)) (form t laters)]
      [`(if ,c ,t ,e) (form c (list* t e laters)) (form t laters) (form e laters)]
      [`(,(or 'when 'unless) ,c ,body ...)
       (form c (append body laters)) (seq body laters)]
      [`(cond ,clauses ...)
       (let loop ([cs clauses])
         (unless (null? cs)
           (let* ([cl (car cs)] [rest (append-map (lambda (x) x) (cdr cs))])
             (when (pair? cl)
               (if (eq? (car cl) 'else)
                   (seq (cdr cl) laters)
                   (begin (form (car cl) (append (cdr cl) rest laters))
                          (seq (cdr cl) laters)))))
           (loop (cdr cs))))]
      [`(,(or 'begin 'and 'or) ,body ...) (seq body laters)]
      [`(,(? symbol? h) ,args ...)
       (seq args laters)
       (when (hash-has-key? mutation-summary h) (visit f laters))]
      [(? list?) (seq f laters)]
      [_ (void)]))
  (seq body '())
  out)

;;[ja] 各関数の書き込み仮引数のうち、どれかの呼び出し元から結果が
;;[ja] 読まれうるものの添字集合を param-observable に計算して入れる。
;;[ja] main があればそれだけを根とし、なければ全関数を入口とみなす。
;;[ja] 呼び出し地点ごとの生存判定を不動点として繰り返す。
(define (compute-param-liveness! prog)
  (compute-mutation-summaries! prog)
  (hash-clear! param-observable)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (define defs
    (filter (lambda (f) (match f [`(define (,_ ,_ ...) ,_ ...) #t] [_ #f])) forms))
  (define others
    (filter (lambda (f) (match f [`(define ,_ ...) #f] [_ #t])) forms))
  (define fnames
    (map (lambda (d) (match d [`(define (,f ,_ ...) ,_ ...) f])) defs))
  (for ([f fnames]) (hash-set! param-observable f '()))
  (for ([f (if (memq 'main fnames) '(main) fnames)])
    (hash-set! param-observable f (hash-ref mutation-summary f '())))
  ;; static per-function facts, computed once
  (define contexts
    (append
     (for/list ([d defs])
       (match d
         [`(define (,g ,ps ...) ,body ...)
          (list g ps (locally-bound-symbols body) (aliased-symbols body)
                (collect-call-sites body))]))
     ;; top-level expressions: a pseudo-caller with no parameters and no
     ;; locals, so every vector it hands over is global and observable
     (if (null? others)
         '()
         (list (list '#%top '() (make-hasheq) (make-hasheq)
                     (collect-call-sites others))))))
  (let fix ()
    (define changed #f)
    (for ([ctx contexts])
      (match-define (list g ps locals aliased sites) ctx)
      (define g-obs (hash-ref param-observable g '()))
      (for ([site sites])
        (match-define (cons call laters) site)
        (define callee (car call))
        (define written (hash-ref mutation-summary callee '()))
        (for ([i written])
          (define a (and (< i (length (cdr call))) (list-ref (cdr call) i)))
          (when (and (symbol? a)
                     (not (memq i (hash-ref param-observable callee '())))
                     (or (hash-ref aliased a #f)
                         (ormap (lambda (l) (sexp-has? l (list a))) laters)
                         (let ([j (index-of ps a)])
                           (if j
                               (and (memq j g-obs) #t)
                               (not (hash-ref locals a #f))))))
            (hash-set! param-observable callee
                       (sort (cons i (hash-ref param-observable callee '())) <))
            (set! changed #t)))))
    (when changed (fix))))

;;[ja] 関数 f が書き込みうる仮引数の添字リストを返す。
(define (function-written-params f) (hash-ref mutation-summary f '()))
;;[ja] 関数 f の書き込みのうち呼び出し元から観測される仮引数の添字を返す。
(define (function-output-params f)  (hash-ref param-observable f '()))
;;[ja] 関数 f が書き込むが誰にも読まれない、作業領域扱いの仮引数の
;;[ja] 添字を返す。書き込み集合から観測可能な集合を引いたもの。
(define (function-scratch-params f)
  (filter (lambda (i) (not (memq i (function-output-params f))))
          (function-written-params f)))
;;[ja] 書き込みのある全関数について (名前 出力添字 作業領域添字) を
;;[ja] 名前順に並べた連想リストを返す。外部から解析結果を見るための窓口。
(define (param-liveness-alist)
  (sort (for/list ([(f w) (in-hash mutation-summary)]
                   #:unless (null? w))
          (list f (function-output-params f) (function-scratch-params f)))
        symbol<? #:key car))

;; Does STMT, of the function FN, possibly write V? The per-name direction of the same walk,
;; used to establish that V is write-free across a span of statements.
;;[ja] 文 stmt が変数 v を書き込む可能性があるかを返す。
;;[ja] expr-mutated-params と同じ走査を、変数 1 つに絞った向きで行う。
;;[ja] ある区間で v が書き込みなしであることを示すために使う。
;; (vector-set! (vector-ref m i) j x) writes m: the root of the chain
;; (vref-root, rewrite-cxx.scm)
(define (stmt-writes? stmt v [fn #f])
  (define (roots x) (alias-roots x fn))
  (define (handed? as) (and (memq (alias-name v) (append-map roots (filter symbol? as))) #t))
  (let walk ([stmt stmt])
   (match stmt
    [`(quote ,_) #f]
    [(or `(lambda ,_ ,es ...) `(define (,_ . ,_) ,es ...)) (ormap walk es)] ; a list of parameters is no call
    [`(set! ,x ,e) (or (eq? x v) (walk e))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set!))) _) ,x ,es ...)
     (or (memq (alias-name v) (roots x)) (walk x) (ormap walk es))]
    [(app binding-form (cons bs es))
     (or (ormap (lambda (b) (or (handed? (names-unknown b bs es fn)) (ormap walk (cdr b)))) bs) (ormap walk es))]
    [`(force ,e) (or (eq? (forced-root e) v) (walk e))]
    [`(,(? symbol? f) ,args ...)
     (or (cond
	  [(hash-ref mutation-summary f #f)
	   => (lambda (idxs)
		(ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (roots (list-ref args i)))))
		       idxs))]
	  [(binding-op? f)
	   (ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (roots (list-ref args i)))))
		  (binding-op-mutates f))]
	  [(or (memq f non-mutating-heads) (named-let? f fn)) #f]
	  [else (handed? args)])
	 (ormap walk args))]
    [(? list?) (ormap walk stmt)]
    [_ #f])))

(module+ test
  (require rackunit)
  ;; fill! writes its first parameter and total writes none; both! writes a
  ;; through fill!; a row bound by a let is its array's row, so clear-row!
  ;; writes m; scratch! writes both of its vectors, and no caller reads tmp
  ;; afterwards
  (define prog
    '(begin
       (define (fill! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i 0.0)))
       (define (total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
       (define (both! a b n) (fill! a n) (total b n))
       (define (clear-row! m i n) (let ((row (vector-ref m i))) (fill! row n)))
       (define (scratch! out tmp n) (fill! tmp n) (vector-set! out 0 (total tmp n)))
       (define (main)
         (let ((a (make-vector 4 1.0)) (b (make-vector 4 2.0)) (t (make-vector 4 0.0)))
           (both! a b 4)
           (scratch! a t 4)
           (display (vector-ref a 0))))))
  (compute-param-liveness! prog)
  (check-equal? (function-written-params 'fill!) '(0))
  (check-equal? (function-written-params 'total) '())
  (check-equal? (function-written-params 'both!) '(0))
  (check-equal? (row-arrays 'row) '(m))
  (check-equal? (function-written-params 'clear-row!) '(0))
  (check-equal? (function-written-params 'scratch!) '(0 1))
  (check-equal? (function-output-params 'scratch!) '(0))
  (check-equal? (function-scratch-params 'scratch!) '(1))
  (check-equal? (map car (param-liveness-alist)) '(both! clear-row! fill! scratch!))
  (check-equal? (expr-mutated-params '(begin (fill! a 4) (total b 4)) '(a b)) '(a))
  (check-not-false (stmt-writes? '(fill! a 4) 'a))
  (check-false (stmt-writes? '(total a 4) 'a))
  ;; a write into a row is a write of the array, not of another name
  (check-not-false (stmt-writes? '(vector-set! (vector-ref m 0) 1 2.0) 'm))
  (check-false (stmt-writes? '(vector-set! (vector-ref m 0) 1 2.0) 'k))
  ;; a call of something unknown may write whatever it is handed
  (check-not-false (stmt-writes? '(g a) 'a))
  (check-equal? (hash-ref top-function-forms 'total #f) (list-ref prog 2))
  (check-equal? top-other-forms '())
  ;; the names as written: the emitter's renaming is undone before a lookup
  (set-alias-name-fn! (lambda (x) (if (eq? x 'row7) 'row x)))
  (check-equal? (alias-roots 'row7) '(row m))
  (set-alias-name-fn! (lambda (x) x))
  (check-equal? (alias-roots '(vector-ref row 2)) '(row m))
  (check-equal? (alias-roots 'k) '(k))
  ;; a name is one function's: w is v in copy-name!, a vector of its own in
  ;; twice, which writes no parameter
  (compute-param-liveness!
   '(begin (define (copy-name! v) (let ((w v)) (vector-set! w 0 1.0) w))
           (define (twice v n) (let ((w (make-vector n 0.0))) (vector-set! w 0 (vector-ref v 0)) w))))
  (check-equal? (function-written-params 'copy-name!) '(0))
  (check-equal? (function-written-params 'twice) '())
  (check-equal? (alias-roots 'w 'copy-name!) '(w v))
  (check-equal? (alias-roots 'w 'twice) '(w))
  (check-equal? (alias-roots 'w) '(w v))
  ;; two names that take turns: a write through one reaches what either was
  ;; given, the second named in the loop's head alone
  (compute-param-liveness!
   '(begin (define (turns a b n) (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) 0) (vector-set! x 0 1.0)))))
  (check-equal? (function-written-params 'turns) '(0 1))
  (check-equal? (alias-roots 'x 'turns) '(x y b a))
  ;; a call of a loop writes nothing itself: what its variables are given
  ;; is written where they are, and by what they are handed on to
  (compute-param-liveness!
   '(begin (define (total a n) (let go ((i 0) (w a)) (if (< i n) (+ (vector-ref w i) (go (+ i 1) w)) 0.0)))
           (define (clear! a n) (let go ((i 0) (w a)) (if (< i n) (begin (vector-set! w i 0.0) (go (+ i 1) w)) 0.0)))
           (define (hand! v) (put! v))
           (define (put! v) (vector-set! v 0 1.0))
           (define (choose! c a b) (let ((d (cond (c a) (else (display 1) b)))) (hand! d) (vector-ref b 1)))
           (define (rows! m k) (do ((i 0 (+ i 1)) (r (vector-ref m 0) (vector-ref m i))) ((= i k)) (vector-set! r 0 1.0)))
           (define (unknown h a) (h a))))
  (for ([f '(total clear! hand! choose! rows! unknown)] [written '(() (0) (0) (1 2) (0) (1))])
    (check-equal? (function-written-params f) written))
  (check-equal? (value-names '(if c (begin (f) a) (do ((i 0 (+ i 1))) ((= i 3) (vector-ref m i))))) '(a (vector-ref m i)))
  ;; the statements of the top level are main's
  (compute-param-liveness! '(begin (define g (make-vector 3 0)) (define h g) (let ((d g)) (vector-set! d 0 1)) (define (f a) a)))
  (check-equal? (alias-roots 'd 'main) '(d g))
  (check-equal? (alias-roots 'd 'f) '(d))
  ;; what is in a box goes by the name of the box
  (compute-param-liveness!
   '(begin (define (put! v) (vector-set! v 0 1.0))
           (define (clear! b) (let ((v (scm2cpp-unbox b))) (put! v)))
           (define (main) (let ((a (scm2cpp-box (make-vector 3 0.0)))) (put! (scm2cpp-unbox a)) (clear! a)))))
  (check-equal? (function-written-params 'clear!) '(0))
  (check-equal? (alias-roots 'v 'clear!) '(v b))
  (check-equal? (alias-roots '(vector-ref (scm2cpp-unbox a) 1) 'main) '(a))
  ;; a row of what is in a box, which a closure may give another matrix, is no reference
  (check-not-false (row-alias-ok? 'r '(vector-ref m (scm2cpp-unbox k)) '((f) (vector-ref r 0))))
  (check-false (row-alias-ok? 'r '(vector-ref (scm2cpp-unbox m) 0) '((f) (vector-ref r 0)))))
