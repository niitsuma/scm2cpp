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
;;;;   top-function-forms / top-other-forms   the program, by function
;;;;   param-observable     the written parameters a caller can see
;;;;   lengths-asked        each function -> the parameters whose length it may
;;;;                        ask for (no table here: it is made for the caller)
;;;;
;;;; compute-param-liveness! fills all of them for one program (through
;;;; compute-mutation-summaries!); stmt-writes? and expr-mutated-params
;;;; are the questions put to them.  The emitter has them filled from the
;;;; alpha-converted program, which it works on: each binding has a name of
;;;; its own there, and what is said of a name is said of one variable.
;;[ja] プログラムが何を書き換えるか、その書き込みが誰に見えるか。
;;[ja] C++ を出す前にプログラムの文面から求める表と、それを引く問い合わせ。
;;[ja] compute-param-liveness! が 1 つのプログラムについて全部の表を作る。
;;[ja] 出力器は alpha 変換後のプログラムから表を作る。束縛ごとに名前が違うので、名前 1 つが変数 1 つにあたる。

(require srfi/1)
(require (only-in "rewrite-cxx.scm" vref-root vref-depth puts-another? sexp-has? flatten-symbols value-tails program-forms))
(require (only-in "custom-binding.scm" binding-op? binding-op-mutates binding-op-headers))
(require (only-in "alpha-conv.scm" translated-primitive?))

(provide
 ;; the tables
 mutation-summary row-alias-root
 top-function-forms top-other-forms
 ;; filling them
 compute-param-liveness! compute-mutation-summaries! compute-vector-params! types-by! note-loop!
 ;; the test that ends a loop
 ends-at
 ;; which names are one vector's
 alias-roots row-roots row-arrays value-names value-roots kind-by-type boxes-named boxes-by-call
 ;; the questions
 non-mutating-heads stmt-writes? place-replaced? expr-mutated-params row-alias-ok? vector-use?
 function-written-params function-output-params function-scratch-params
 param-liveness-alist lengths-asked)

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
    quote and or not void delay make-promise
    make-hash hash-ref hash-has-key? hash-count memo-range
    vector-ref list-ref vector-length length car cdr cons list append reverse list-tail make-list
    make-vector vector display newline string-append number->string
    string-length string-ref substring string-copy make-string string-upcase
    string-downcase string<? string>? string=? char->integer integer->char
    char-upcase char-downcase char-alphabetic? char-numeric? char-whitespace?
    string->number error vector-map vector-for-each map for-each
    + - * / remainder quotient modulo max min abs expt
    sqrt sin cos tan exp log atan asin acos floor inexact->exact exact->inexact vector-copy
    zero? even? odd? negative? positive? null? pair?
    < > <= >= = eq? eqv? equal?))

;; The test that ends a do, as those read it that count the rounds: (not (< V B)) and
;; (not (<= V B)) are (>= V B) and (> V B).  In the program they stay what they are, for
;; where B is a NaN the loop is over by the first two and is not by the others.
;;[ja] do を終える条件を、回数を数える側が読む形にする。プログラムの中では元の形のまま(上限が NaN のとき意味が違う)。
(define (ends-at test)
  (match test
    [`(not (< ,v ,b)) `(>= ,v ,b)]
    [`(not (<= ,v ,b)) `(> ,v ,b)]
    [_ test]))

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
;; neither the name nor the array is re-pointed by set!, and no write
;; replaces the row or a row above it.  ROW-ALIAS-ROOT maps each such name
;; to the variable it was read from, so that a write through the row
;; counts as a write of the array: in the mutation summaries (constness),
;; in stmt-writes?, and in the parallel loops' dependence test.  Only names
;; the body uses as a vector are entered (a scalar read out of an array is
;; no alias).
;;[ja] let で取り出した行 (let ((row (vector-ref m i))) ..) は Scheme では m の
;;[ja] 行そのもの。本体の中で参照と共有の違いが見えないとき(名前も配列も set! で
;;[ja] 付け替えず、行やその上の段を差し替える書き込みがない)、出力器は参照で束縛する。
;;[ja] row-alias-root はそうした名前から元の変数への表で、行を通じた書き込みを
;;[ja] 配列への書き込みとして数えるために使う(変更の要約、stmt-writes?、
;;[ja] 並列ループの依存判定)。本体でベクタとして使う名前だけを入れる。
(define row-alias-root (make-hasheq))
;; The other names a vector goes by, (let ((d a)) ..), (let ((d (if c a b)))
;; ..), (do ((cur a nxt) (nxt b cur)) ..): d may be a's vector or b's, cur
;; and nxt either's.  SECOND-NAMES maps each to those variables.
;;[ja] ベクタの別名(let の名前、条件で選んだ名前、ループの変数)から、そのベクタを持ちうる変数への表。
(define second-names (make-hasheq))
;; The named lets, name -> ((function variables . body) ..).  A call of one
;; hands its variables the vectors SECOND-NAMES has them down for, and what
;; writes them is a write through those names: the call is none itself.
;;[ja] 名前付き let の名前。その呼び出しは変数にベクタを渡すだけで(対応は second-names にある)、
;;[ja] 書き込みはその変数を通した書き込みとして数えるので、呼び出し自体は何も書かない。
(define named-lets (make-hasheq))
(define (named-let? f fn) (and fn (assq fn (hash-ref named-lets f '())) #t))
;; ... and LOOP, as which a do of the function FN is written later on (do-in-rounds, scm2cpp-match.scm): XS
;; are the variables of the do, whose vectors SECOND-NAMES has already
;;[ja] do を後から名前付き let に書き直したときの名前を加える。変数は do のものなので second-names はそのままでよい。
(define (note-loop! loop fn xs body) (hash-set! named-lets loop (list (list* fn xs body))))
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
;; X's root and every name between: a write through X writes
;; each of them.  Of the two, ROW-ROOTS follows only the names of rows.
(define (alias-roots x [fn #f]) (roots-through (list row-alias-root second-names) x fn))
(define (row-roots x [fn #f]) (roots-through (list row-alias-root) x fn))
(define (roots-through tables x fn)
  (let loop ([todo (value-roots x)] [seen '()])
    (if (null? todo)
        (reverse seen)
        (let ([r (car todo)])
          (if (memq r seen)
              (loop (cdr todo) seen)
              (loop (append (append-map (lambda (t) (roots-in t r fn)) tables) (cdr todo)) (cons r seen)))))))
(define vector-params (make-hasheq))   ; f -> indices of its vector parameters
;; X is used as a vector in BODY, or as a table, which goes by the same
;; rules: it is, or may be, the one of a read, a length or a write
(define (used-as-vector? body x)
  (define (x? e) (memq x (value-names e)))
  (let walk ([e body])
    (match e
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'vector-length 'vector-set! 'vector-fill! 'vector-copy
              'hash-ref 'hash-set! 'hash-has-key? 'hash-count 'memo-call) ,(? x?) ,_ ...) #t]
      [`(,(or 'vector-map 'vector-for-each) ,_ ,(? x?)) #t]
      [(? pair?) (or (walk (car e)) (walk (cdr e)))]
      [_ #f])))
;; May X, bound to INIT in a let whose body is BODY, be a reference?  Not if
;; BODY puts another row there, or gives one of the two names another vector.
;; What a function called does is not asked for: where one puts another row
;; there while X is in use, keep-replaced-vectors (rewrite-cxx.scm) has seen to it.
(define (row-alias-ok? x init body)
  (define (in-box? e) (match e [`(vector-ref ,y ,_) (in-box? y)] [`(scm2cpp-unbox ,_) #t] [_ #f]))
  (define root (and (pair? init) (eq? (car init) 'vector-ref) (not (in-box? init)) (vref-root init)))
  (and (symbol? root) (not (eq? root x))
       (let walk ([e body])
         (match e
           [`(quote ,_) #t]
           [`(set! ,y ,val) (and (not (memq y (list x root))) (walk val))]
           [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
            (and (not (and (eq? (vref-root tgt) root) (puts-another? e init)))
                 (walk tgt) (andmap walk rest))]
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
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (collect-boxes! forms)
  (for ([form forms])
    (collect-names! (match form [`(define (,(? symbol? f) . ,_) ,_ ...) f] [_ 'main]) form)))
(define (collect-names! fn form)
  (define (also! x es scope)            ; X is given the vectors of ES in turn
    (when (vector-use? scope x) (given! x es)))
  (define (given! x es)
    (for ([n (append-map value-names es)] #:unless (eq? n x))
      (add-roots! (if (symbol? n) second-names row-alias-root) fn x (value-roots n)))
    (boxes-in! x es))
  (define (boxes-in! x es)		; X, or what it leads to, is one of the boxes that ES name, or has them in it
    (match x
      [(? symbol?)
       (when (or (eq? (kind-by-type x) 'box) (holds-boxes? x)) (add-roots! second-names fn x (remq x (append-map boxes-named es))))]
      [`(,(or 'vector-ref 'scm2cpp-unbox 'hash-ref 'list-ref 'car) ,a ,_ ...) (boxes-in! a es)]
      [_ (void)]))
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
                ;; a row that is no reference is a second name all the same
                (cond [(row-alias? x init scope) (add-roots! row-alias-root fn x (list (vref-root init)))]
                      [(match init [`(vector-ref ,_ ,_) #t] [_ #f])
                       (when (vector-use? scope x)
                         (add-roots! second-names fn x (value-roots init))
                         (boxes-in! x (list init)))] ; (vector-ref (vector a-box b-box) i) names no array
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
         (hash-update! named-lets loop (lambda (l) (cons (list* fn xs body) l)) '()))
       (for-each walk inits) (for-each walk body)]
      [`(,(or 'define 'set! 'vector-set! 'vector-fill! 'hash-set!) ,a ,es ...) #:when (list? es)
       (when (pair? es) (boxes-in! a (take-right es 1)))
       (walk a) (for-each walk es)]
      [(? pair?) (walk (car e)) (walk (cdr e))]
      [_ (void)])))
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
;; What the types say that E is, a variable or (vector-ref P i): `vector',
;; which is a list or a table too, `number' or `box'; #f where they do not
;; tell.  The emitter knows; nothing is said without it.
;;[ja] 変数または (vector-ref P i) である E は、型から見て何か。ベクタ(リスト・表も)、数、箱、分からなければ #f。
;;[ja] 答えは出力側が渡す。
(define kind-by-type (lambda (e) #f))
;; ... and whether the variable X, an array, a list, a table or a box with one
;; in it, has boxes in it.
(define holds-boxes? (lambda (x) #f))
(define (types-by! kind [holds? (lambda (x) #f)]) (set! kind-by-type kind) (set! holds-boxes? holds?))
(define (typed-vector? e) (eq? (kind-by-type e) 'vector))
;; The boxes, and what has some in it, that E names other than to take the
;; vector out of a box: the value of E, (vector a-box b-box) say, may have
;; them in it, and what is written through that is written to their vectors.
;;[ja] 式 E の中に箱のまま出てくる変数と、箱の入った入れ物の変数。E の値の中にそれらの箱がありうるので、
;;[ja] E の値を通した書き込みは、その箱のベクタへの書き込みとしても数える。
(define (boxes-named e)
  (match e
    [(? symbol?) (if (or (eq? (kind-by-type e) 'box) (holds-boxes? e)) (list e) '())]
    [`(quote ,_) '()]
    [`(scm2cpp-unbox ,(? symbol? x)) (if (holds-boxes? x) (list x) '())]
    [`(,(? symbol? f) ,es ...) (append (hash-ref boxes-by-call f '()) (append-map boxes-named es))]
    [(? pair?) (append (boxes-named (car e)) (boxes-named (cdr e)))]
    [_ '()]))
;; ... and the top-level ones that a function of the program names so, or one
;; that it calls.
(define boxes-by-call (make-hasheq))
(define (collect-boxes! forms)
  (hash-clear! boxes-by-call)
  (define tops (filter-map (lambda (d) (match d [`(define ,(? symbol? x) ,_) x] [_ #f])) forms))
  (define (found! d)			; is there one more?
    (match d
      [`(define (,f . ,_) ,es ...)
       (define bs (filter (lambda (x) (memq x tops)) (remove-duplicates (append-map boxes-named es))))
       (and (> (length bs) (length (hash-ref boxes-by-call f '()))) (hash-set! boxes-by-call f bs) #t)]
      [_ #f]))
  (let fix () (when (for/fold ([more? #f]) ([d forms]) (or (found! d) more?)) (fix))))
;; X, bound to INIT over SCOPE, is a row of INIT's array that may be a
;; reference and is used as a vector: in SCOPE, or handed to a function of
;; the program whose parameter there is used as one; or is one by its type.
(define (row-alias? x init scope)
  (and (row-alias-ok? x init scope) (or (typed-vector? init) (vector-use? scope x))))
;; ... or given to another name that is used as one, SEEN those asked for
;; already.  One that is only handed to a function not known is no less one.
(define (vector-use? scope x [seen '()])
  (define (given-on? y es form)         ; to Y, bound in FORM, whose values ES are
    (and (symbol? y) (not (eq? y x)) (not (memq y seen))
         (memq x (append-map value-names es))
         (vector-use? form y (cons x seen))))
  (or (typed-vector? x)
      (used-as-vector? scope x)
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
    [`(do ,(? bindings? bs) (,rs ...) ,es ...) (cons bs (append rs es))]
    [`(,(or 'let 'let* 'letrec 'letrec*) ,(? bindings? bs) ,es ...) (cons bs es)]
    [_ #f]))
(define (names-unknown b bs es fn)
  (define known (alias-roots (car b) fn))
  (define more (filter (lambda (e) (and (symbol? e) (not (memq e known)))) (cdr b)))
  (if (and (pair? more) (vector-use? (append (append-map cdr bs) es) (car b))) more '()))
;; What the arguments AS of a call hand over: a variable, a row
;; (vector-ref m i), or either of the two that a test chooses from.
;;[ja] 呼び出しの引数 as が渡すもの。変数、行(ベクタ)の (vector-ref m i)、条件式ならどちらの腕も。
(define (handed-over as) (filter (lambda (n) (or (symbol? n) (typed-vector? n))) (append-map value-names as)))
;; ... and the lists and tables that have the vector E in them: who may write
;; that is not handed something const.  (Where one is written the holder has
;; boxes, and is none here: held-vectors.scm.)
;;[ja] E が、リストや表から取り出したベクタのとき、その入れ物の名前。書くかもしれない引数に渡すなら、入れ物も const にしない。
(define (holders e)
  (match e
    [`(,(or 'car 'list-ref 'hash-ref) ,x ,_ ...) #:when (typed-vector? e) (append (handed-over (list x)) (holders x))]
    [`(vector-ref ,a ,_) #:when (typed-vector? e) (holders a)]
    [`(if ,_ ,a ,b) (append (holders a) (holders b))]
    [`(cond (,_ ,ess ...) ...) (append-map (lambda (es) (if (pair? es) (holders (last es)) '())) ess)]
    [`(,(or 'begin 'let 'let*) ,_ ... ,b) (holders b)]
    [(? pair?) (boxes-named e)]		; made there
    [_ '()]))
;; The members of PARAMS that EXPR, of the function FN, may write to.
;;[ja] 式 expr が書き込む可能性のある仮引数を params の中から集めて返す。
;;[ja] set! や vector-set! などの直接の書き込みに加え、summary 済みの
;;[ja] 関数や binding 宣言の mutates 節を介した間接の書き込みも数える。
;;[ja] 未知の呼び出し先には渡した引数すべてを書くと仮定する。
(define (expr-mutated-params expr params [fn #f])
  (define (those es) (filter (lambda (r) (memq r params)) (append-map (lambda (e) (alias-roots e fn)) es)))
  (define (written a) (those (cons a (holders a))))
  (define (handed as) (those (append (handed-over as) (append-map holders as)))) ; to a callee not known: it may write any of them
  (let walk ([expr expr])
   (match expr
    [`(quote ,_) '()]
    [(or `(lambda ,_ ,es ...) `(define (,_ . ,_) ,es ...)) (append-map walk es)]
    [`(set! ,x ,e)
     (append (if (memq x params) (list x) '())
	     (walk e))]
    [`(,(? (lambda (h) (memq h '(vector-set! vector-fill! set-car! set-cdr! hash-set! memo-call))) _) ,x ,es ...)
     (append (written x)
	     (walk x)
	     (append-map walk es))]
    [(app binding-form (cons bs es))
     (append (append-map (lambda (b) (append (handed (names-unknown b bs es fn)) (append-map walk (cdr b)))) bs)
             (append-map walk es))]
    [`(cond (,ess ...) ...) (append-map walk (append* ess))]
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
			   (if (< i (length args)) (written (list-ref args i)) '()))
			 idxs))]
       ;; A binding-declared operation writes exactly the argument
       ;; positions its mutates clause names; the gate is what backs the
       ;; declaration up.
       [(binding-op? f)
	(append-map (lambda (i)
		      (if (< i (length args)) (written (list-ref args i)) '()))
		    (binding-op-mutates f))]
       [(or (memq f non-mutating-heads) (named-let? f fn)) '()]
       ;; Another builtin writes nothing, either.  Its arguments count for a
       ;; box that is opened: the vector may go on to a callee not known.
       [(translated-primitive? f) (those (handed-over args))]
       ;; Unknown callee -- a closure held in a variable, say: assume it
       ;; writes every parameter it is handed.
       [else (handed args)])
      (append-map walk args))]
    ;; ((vector-ref fs i) v): the value of an expression is called
    [`((,_ ...) ,args ...) (append (handed args) (append-map walk expr))]
    [(? list?) (append-map walk expr)]
    [_ '()])))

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
;;;;     behind the ordered check's back; or in a closure, which reads it
;;;;     whenever it is called; or the caller of the pass says so
;;;;     (ANOTHER-NAME?: vector-flow.scm knows the names a vector goes by);
;;;;   * or the argument is an expression, a row say, unless it makes a vector.
;;;;
;;;; A function that is itself a value, (map f l), is called where no call of
;;;; it stands: everything it writes is observable.
;;;;
;;;; Roots: a program with a main is closed, and main is its one entry;
;;;; every written parameter of main is observable and everything else is
;;;;  reached from call sites. A file without a main is a library -- every
;;;; function is an entry point, every written parameter is an output, and
;;;; the analysis correctly reports nothing exploitable.  So is any file
;;;; under -M.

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
          [(match f [(or `(lambda . ,rest) `(define (,_ . ,_) . ,rest)) rest] [_ #f])
           => (lambda (rest) (for ([x (flatten-symbols rest)]) (hash-set! acc x #t)))]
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
      ;; called from anywhere after this, and again
      [(or `(lambda ,_ ,body ...) `(define (,_ . ,_) ,body ...)) (seq body (append body laters))]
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
(define (compute-param-liveness! prog [another-name? (lambda (g x) #f)])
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
  (define as-values (functions-as-values forms fnames))
  (for ([f (if (and (memq 'main fnames) (not (getenv "SCM2CPP_PYMODULE"))) (cons 'main as-values) fnames)]) ; Python calls them all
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
          (when (and (not (memq i (hash-ref param-observable callee '())))
                     (if (symbol? a) #t (not (makes-vector? a)))
                     (or (not (symbol? a))
                         (hash-ref aliased a #f)
                         (another-name? g a)
                         (ormap (lambda (l) (sexp-has? l (list a))) laters)
                         (let ([j (index-of ps a)])
                           (if j
                               (and (memq j g-obs) #t)
                               (not (hash-ref locals a #f))))))
            (hash-set! param-observable callee
                       (sort (cons i (hash-ref param-observable callee '())) <))
            (set! changed #t)))))
    (when changed (fix))))

;; those of the functions NAMES that FORMS name elsewhere than at the head of a call
;;[ja] 関数のうち、呼び出しの先頭以外の場所で名前が使われるもの(値として渡される関数)。
(define (functions-as-values forms names)
  (define found (make-hasheq))
  (let walk ([e forms])
    (match e
      [(? symbol?) (when (memq e names) (hash-set! found e #t))]
      [`(quote ,_) (void)]
      [`(define (,_ . ,_) ,body ...) (for-each walk body)]
      [`(,(? symbol?) ,args ...) (for-each walk args)]
      [(cons a b) (walk a) (walk b)]
      [_ (void)]))
  (hash-keys found))
(define (makes-vector? e) (match e [`(,(or 'make-vector 'vector 'vector-copy) ,_ ...) #t] [_ #f]))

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
;; Where STMT goes on with a loop around it, what the loop's body writes
;; counts, too: another vector for a variable of the loop is no write then.
;; ASKED: the loops that were looked at; #f, none is.
(define (stmt-writes? stmt v [fn #f] [asked '()])
  (define (one-of? es) (and (memq v (append-map (lambda (e) (alias-roots e fn)) es)) #t))
  (define (written? a) (one-of? (cons a (holders a))))
  (define (handed? as) (one-of? (append (handed-over as) (append-map holders as))))
  (define (goes-on? f as)
    (match (assq fn (hash-ref named-lets f '()))
      [(list* _ xs body)
       #:when (and asked (not (memq f asked)))
       (for/or ([x xs] [a as]) (and (written? a) (stmt-writes? `(begin ,@body) x fn (cons f asked))))]
      [_ #f]))
  (let walk ([stmt stmt])
   (match stmt
    [`(quote ,_) #f]
    [(or `(lambda ,_ ,es ...) `(define (,_ . ,_) ,es ...)) (ormap walk es)] ; a list of parameters is no call
    [`(set! ,x ,e) (or (and (eq? x v) (not (pair? asked))) (walk e))]
    [`(,(? (lambda (h) (memq h '(vector-set! vector-fill! set-car! set-cdr! hash-set!))) _) ,x ,es ...)
     (or (written? x) (walk x) (ormap walk es))]
    [(app binding-form (cons bs es))
     (or (ormap (lambda (b) (or (handed? (names-unknown b bs es fn)) (ormap walk (cdr b)))) bs) (ormap walk es))]
    [`(cond (,ess ...) ...) (ormap walk (append* ess))]
    [`(force ,e) (or (eq? (forced-root e) v) (walk e))]
    [`(,(? symbol? f) ,args ...)
     (or (cond
	  [(hash-ref mutation-summary f #f)
	   => (lambda (idxs)
		(ormap (lambda (i) (and (< i (length args)) (written? (list-ref args i)))) idxs))]
	  [(binding-op? f)
	   (ormap (lambda (i) (and (< i (length args)) (written? (list-ref args i)))) (binding-op-mutates f))]
	  [(memq f non-mutating-heads) #f]
	  [(named-let? f fn) (goes-on? f args)]
	  [(translated-primitive? f) (one-of? (handed-over args))]
	  [else (handed? args)])
	 (ormap walk args))]
    [`((,_ ...) ,args ...) (or (handed? args) (ormap walk stmt))]
    [(? list?) (ormap walk stmt)]
    [_ #f])))
;; May BODY, of the function FN, give the place that E names another vector:
;; a variable by set!, a row by a write of the array it is in, what a table
;; has by a write of the table?  A call that replaces a row or a variable's
;; vector is not asked for: keep-replaced-vectors (rewrite-cxx.scm) has seen
;; to the name there.  ROWS?: are the elements of an expression vectors?
;;[ja] 式 e が指す場所(変数、配列の行、表の要素)に、body が別のベクタを入れることがあるか。
;;[ja] 呼び出した関数がするものは keep-replaced-vectors が先に写しか箱にしているので、ここでは問わない。
(define (place-replaced? e body fn [rows? (lambda (a) #t)])
  (define root (vref-root e))
  (define depth (vref-depth e))
  (define names (if (symbol? root) (alias-roots root fn) '()))
  (match root
    [(? symbol?)
     (let walk ([s body])
       (match s
	 [`(quote ,_) #f]
	 [`(set! ,y ,v) (or (eq? y root) (walk v))]
	 [`(,(or 'vector-set! 'vector-fill!) ,a ,_ ...)
	  #:when (and (if (eq? (vref-root a) root) (puts-another? s e) (<= (+ 1 (vref-depth a)) depth)) (symbol? (vref-root a)) (rows? a)
		      (ormap (lambda (x) (memq x names)) (alias-roots (vref-root a) fn)))
	  #t]
	 [(cons a b) (or (walk a) (walk b))]
	 [_ #f]))]
    [`(,(or 'hash-ref 'memo-call) ,(? symbol? t) ,_ ...) (stmt-writes? `(begin ,@body) t fn)]
    [`(,(or 'hash-ref 'memo-call) ,_ ...) #t]
    [_ #f]))

;;;; ---------------- whose length is asked for ----------------
;;;;
;;;; A vector knows its length in Scheme.  One that comes from outside, from
;;;; Python under -M, is a pointer to its first element, and its length has to
;;;; be handed over beside it if the program may ask for it: by (vector-length
;;;; v), and by all that goes through a vector, copies it or compares it.  So
;;;; the question is put the other way round.  No length is needed for a vector
;;;; of which the function only reads and writes elements, each by its index, or
;;;; that it hands to a function that does no more with it, or to an op of the
;;;; translator's own bindings (--blas, --cublas), which is told the sizes;
;;;; whatever else is done with it, a second name for it included, may ask.
;;[ja] 長さを問われるかもしれないベクタ。
;;[ja] Scheme のベクタは自分の長さを知っているが、外(-M では Python)から来るものは先頭の要素へのポインタなので、
;;[ja] プログラムが長さを問うなら、一緒に渡さなければならない。問うのは vector-length だけではなく、端までたどるもの、
;;[ja] 写すもの、比べるものすべて。そこで逆に、「要らないと分かるもの」だけを数える。要素を添字で読み書きするだけか、
;;[ja] それしかしない関数か、大きさを引数で受け取る --blas / --cublas の演算に渡すだけなら要らない。別の名前を
;;[ja] 付けるだけでも、写しになりうるので要るとする。

;; Each function of PROG -> the indices of the parameters whose length it may
;; ask for: from none on, until no function adds one.  A number is counted in
;; as well; nobody asks for its.
;;[ja] プログラム prog の各関数について、長さを問うかもしれない仮引数の番号。空から始めて、増えなくなるまで繰り返す。
;;[ja] 数の仮引数も入るが、それを尋ねるものはない。
(define (lengths-asked prog)
  (define asked (make-hasheq))
  (define defs
    (filter-map (match-lambda [`(define (,(? symbol? f) ,(? symbol? ps) ...) ,body ...) (list* f ps body)] [_ #f])
                (program-forms prog)))
  (define (told-sizes? f)
    (and (binding-op? f) (ormap (lambda (h) (regexp-match? #rx"^\"scm2cpp-(cu)?blas.hpp\"$" h)) (binding-op-headers f))))
  (define (asks? e x)
    (match e
      [(? symbol?) (eq? e x)]
      [`(quote ,_) #f]
      [`(vector-ref ,(== x) ,i) (asks? i x)]
      [`(vector-set! ,(== x) ,i ,v) (or (asks? i x) (asks? v x))]
      [`(,(? symbol? f) ,args ...) #:when (hash-ref asked f #f)
       (for/or ([a args] [i (in-naturals)])
         (if (eq? a x) (and (memv i (hash-ref asked f)) #t) (asks? a x)))]
      [`(,(? told-sizes?) ,args ...) (for/or ([a args]) (and (not (eq? a x)) (asks? a x)))]
      [(? list?) (ormap (lambda (y) (asks? y x)) e)]
      [(cons a b) (or (asks? a x) (asks? b x))]
      [_ #f]))
  (for ([d defs]) (hash-set! asked (car d) '()))
  (let fix ()
    (define more?
      (for/fold ([more? #f]) ([d defs])
        (match-define (list* f ps body) d)
        (define now (for/list ([p ps] [i (in-naturals)] #:when (ormap (lambda (e) (asks? e p)) body)) i))
        (begin0 (or more? (not (equal? now (hash-ref asked f)))) (hash-set! asked f now))))
    (when more? (fix)))
  asked)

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
  ;; so is one filled at once, and one that a function not known is handed
  (compute-param-liveness!
   '(begin (define (clear! m) (vector-fill! (vector-ref m 0) 0.0))
           (define (each m v f) (f (vector-ref m 0)) (f (vector-ref v 0)) (let ((r (vector-ref m 1))) (f r)))))
  (check-equal? (function-written-params 'clear!) '(0))
  (check-equal? (function-written-params 'each) '())
  (types-by! (lambda (e) (match e [`(vector-ref m ,_) 'vector] [_ #f])))
  (compute-param-liveness! '(begin (define (each m v f) (f (vector-ref m 0)) (f (vector-ref v 0))) (define (one m f) (let ((r (vector-ref m 1))) (f r)))))
  (check-equal? (function-written-params 'each) '(0))
  (check-equal? (function-written-params 'one) '(0))
  ;; ... whatever expression gives the function; a clause of a cond is no call
  (types-by! (lambda (e) (and (member e '(a b (car l) (hash-ref h 1))) 'vector)))
  (compute-param-liveness!
   '(begin (define (one fs a b) (cond ((a) 1) (else ((vector-ref fs 1) a))))
           (define (made a) ((mk 2.0) a))
           ;; the list or table it is in: C++ hands on no const one's
           (define (held g l h k) (g (car l)) (if k (g (hash-ref h 1)) 0))))
  (check-equal? (function-written-params 'one) '(1))
  (check-equal? (function-written-params 'made) '(0))
  (check-equal? (function-written-params 'held) '(1 2))
  (check-not-false (stmt-writes? '(do ((i 0 (+ i 1))) ((= i n) ((vector-ref fs i) a)) 0) 'a))
  (check-not-false (stmt-writes? '(g (hash-ref h 1)) 'h))
  (check-false (stmt-writes? '(cond ((vector-ref a 0) a) (else b)) 'a))
  ;; ... by a second name, too
  (types-by! (lambda (e) (and (memq e '(a b n)) 'vector)))
  (compute-param-liveness! '(begin (define (use h a) (let ((n a)) (h n))) (define (either h a b k) (let ((n (if k a b))) (h n)))))
  (check-equal? (function-written-params 'use) '(1))
  (check-equal? (function-written-params 'either) '(1 2))
  ;; what is written through an array, a list or a table with boxes in it, or
  ;; through a name for what it has, is written to the vectors in those boxes
  (types-by! (lambda (e) (match e [(or 'a-box 'b-box 'k-box 'g-box) 'box] [(or 'm 'l 'h) 'vector] [_ #f]))
             (lambda (x) (and (memq x '(m l h)) #t)))
  (compute-param-liveness!
   '(begin (define g-box (scm2cpp-box (vector 1 2)))
           (define (pair) (list g-box g-box))
           (define (in-array a-box b-box) (let ((m (vector a-box b-box))) (vector-set! (scm2cpp-unbox (vector-ref m 1)) 0 6)))
           (define (in-list a-box b-box) (let ((l (list a-box b-box))) (let ((k-box (list-ref l 1))) (vector-set! (scm2cpp-unbox k-box) 0 6))))
           (define (in-table a-box b-box) (let ((h (make-hash))) (hash-set! h 0 b-box) (vector-set! (scm2cpp-unbox (hash-ref h 0)) 0 6)))
           (define (counted a-box b-box) (let ((m (vector a-box b-box))) (vector-length m)))
           (define (fetched m) (vector-ref (scm2cpp-unbox (vector-ref m 1)) 0))
           (define (listed l) (fetched (vector (list-ref l 0) (scm2cpp-box (vector-copy (scm2cpp-unbox (list-ref l 1)))))))
           (define (longer l) (append (cdr l) (list (scm2cpp-box (vector 1 2)))))
           (define (called k m) (k (scm2cpp-unbox (vector-ref m 1))))
           (define (by-call a-box) (let ((l (pair))) (vector-set! (scm2cpp-unbox (list-ref l 0)) 0 3)))))
  (check-equal? (map function-written-params '(in-array in-list in-table counted fetched listed longer called by-call)) '((0 1) (0 1) (1) () () () () (1) ()))
  (check-equal? (hash-ref boxes-by-call 'pair) '(g-box))
  (check-not-false (stmt-writes? '(vector-set! (scm2cpp-unbox (list-ref l 0)) 0 3) 'g-box 'by-call))
  (check-false (stmt-writes? '(vector-set! (scm2cpp-unbox (list-ref l 0)) 0 3) 'g-box 'in-list))
  ;; ... so a name for what is taken right out of an array that no name stands for
  (compute-param-liveness! '(begin (define (out-of-it a-box b-box) (let ((k-box (vector-ref (vector a-box b-box) 1))) (let ((k (scm2cpp-unbox k-box))) (vector-set! k 0 6))))))
  (check-equal? (alias-roots 'k 'out-of-it) '(k k-box a-box b-box))
  (check-equal? (function-written-params 'out-of-it) '(0 1))
  (types-by! (lambda (e) #f))
  (compute-param-liveness! prog)
  (check-equal? (function-output-params 'scratch!) '(0))
  (check-equal? (function-scratch-params 'scratch!) '(1))
  (check-equal? (map car (param-liveness-alist)) '(both! clear-row! fill! scratch!))
  ;; somebody may read what scratch! leaves in tmp: a closure made before, the
  ;; variable where the argument is a row of it, a caller that has the function
  ;; as a value, or one that has another name for the vector
  (define (outputs . body)
    (compute-param-liveness! `(begin ,(list-ref prog 1) ,(list-ref prog 2) ,(list-ref prog 5) (define (main) (let ((a (make-vector 4 1.0)) (t (make-vector 4 0.0)) (m (vector (vector 1.0) (vector 2.0)))) ,@body (display (vector-ref a 0)))))
                             (lambda (g x) (eq? x 'known)))
    (function-output-params 'scratch!))
  (check-equal? (outputs '(scratch! a t 4)) '(0))
  (check-equal? (outputs '(let ((h (lambda () (vector-ref t 0)))) (scratch! a t 4) (h))) '(0 1))
  (check-equal? (outputs '(scratch! a (vector-ref m 0) 1)) '(0 1))
  (check-equal? (outputs '(scratch! a (make-vector 4 0.0) 4)) '(0))
  (check-equal? (outputs '(let ((g scratch!)) (g a t 4))) '(0 1))
  (check-equal? (outputs '(let ((known t)) (scratch! a known 4))) '(0 1))
  (compute-param-liveness! prog)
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
           (define (unknown h a) (h a))
           (define (one-of-two h a b c) (h (if c a b)))))
  (for ([f '(total clear! hand! choose! rows! unknown one-of-two)] [written '(() (0) (0) (1 2) (0) (1) (1 2))])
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
  (check-false (row-alias-ok? 'r '(vector-ref (scm2cpp-unbox m) 0) '((f) (vector-ref r 0))))
  ;; ... nor is one whose place, or the array, gets another vector; a write
  ;; of its elements, another row replaced, the array handed to a function
  ;; and a function that has the name are no matter
  (define (row-of-m? . body) (row-alias-ok? 'r '(vector-ref m 0) body))
  (check-not-false (row-of-m? '(vector-set! r 0 1.0) '(vector-set! (vector-ref m 0) 1 2.0) '(vector-set! m 1 v) '(f m) '(g (lambda () (vector-ref r 0)))))
  (for ([s '((vector-set! m 0 v) (vector-set! m i v) (vector-fill! m v) (set! m w) (set! r w))])
    (check-false (row-of-m? s)))
  (check-false (row-alias-ok? 'r '(vector-ref (vector-ref m 0) 1) '((vector-set! m 0 v))))
  (check-not-false (row-alias-ok? 'r '(vector-ref (vector-ref m 0) 1) '((vector-set! m 1 v) (vector-set! (vector-ref m 0) 2 v))))
  ;; the parameters whose length may be asked for: by vector-length, by what is
  ;; done with a whole vector, in a closure, too, by a second name, and by a
  ;; function that gets it, two that call each other as well; not where elements are read
  ;; and written alone
  (define (asked . defs)
    (define t (lengths-asked (cons 'begin defs)))
    (for/list ([d defs]) (match d [`(define (,f ,ps ...) ,_ ...) (map (lambda (i) (list-ref ps i)) (hash-ref t f))])))
  (check-equal?
   (asked '(define (total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
          '(define (put! v u ix) (vector-set! v (vector-ref ix 2) (+ (vector-ref u 0) (vector-ref v 1))))
          '(define (hand! v u w) (put! v u u) (put! v v (vector-map abs w)))
          '(define (both a b) (+ (total b) (vector-ref a 0)))
          '(define (named v) (let ((w v)) (vector-ref w 0)))
          '(define (called v u) (let ((g (lambda (i) (vector-ref v i))) (h (lambda () (total u)))) (+ (g 1) (h))))
          '(define (stored v) (begin (set! kept v) 0))
          '(define (handed v g) (g v))
          '(define (even v) (if (vector-ref v 0) 0 (odd v)))
          '(define (odd v) (if (vector-ref v 1) (vector-length v) (even v)))
          '(define (quoted v) (display 'v)))
   '((v) () (w) (b) (v) (u) (v) (v g) (v) (v) ()))
  (check-equal? (hash-ref (lengths-asked '(define (alone v) (vector-fill! v 0.0))) 'alone) '(0))
  ;; a body is no call, though it starts with the name of a function
  (check-equal? (asked '(define (one v) (vector-ref v 0)) '(define (f v) one v)) '(() (v)))
  ;; is the place given another vector: a variable, a row, by a second name of the array, a table's entry
  (compute-param-liveness!
   '(begin (define (f m h v i) (let ((o m)) (vector-set! o i v) (vector-set! m 1 v)) (hash-set! h 0 v))
           (define (entry! h) (hash-set! h 1 (vector 0.0)))))
  (define (replaced? e . body) (and (place-replaced? e body 'f) #t))
  (check-true (replaced? 'v '(begin (display 1) (set! v (vector 1.0)))))
  (check-false (replaced? 'v '(vector-set! v 0 1.0)))
  (check-equal? (map (lambda (s) (replaced? '(vector-ref m 0) s)) '((vector-set! m 0 v) (vector-set! m 1 v) (vector-set! m i v) (vector-set! o 1 v) (vector-set! (vector-ref m 0) 1 2.0)))
                '(#t #f #t #t #f))
  (check-equal? (map (lambda (s) (replaced? '(hash-ref h 0) s)) '((hash-set! h 1 v) (entry! h) (vector-set! (hash-ref h 0) 0 1.0) (hash-count h))) '(#t #t #f #f))
  ;; a loop goes on with a vector, which its body writes, only reads, or puts another one in the place of; the loop in it goes on with r
  (define (goes-on? . write)
    (define outer '(next (+ q 1) r))
    (compute-param-liveness!
     `(begin (define (f v m n) (let next ((q 0) (a v)) (if (< q 2) (let go ((i 0) (r v)) (if (= i n) ,outer (go (+ i 1) (vector-ref m i)))) (begin ,@write 0.0))))))
    (list (stmt-writes? outer 'r 'f) (stmt-writes? outer 'q 'f) (stmt-writes? outer 'r 'f #f)))
  (check-equal? (map goes-on? '((vector-set! a 0 9.5) (display (vector-ref a 0)) (begin (set! a (vector 1.0)) (vector-ref a 0)))) '((#t #f #f) (#f #f #f) (#f #f #f))))
