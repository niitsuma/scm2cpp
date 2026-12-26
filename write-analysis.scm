#lang racket
;;;; What the program writes, and who can see it.
;;;;
;;;; Facts about the whole program, found on its text before any C++ is
;;;; written and asked for by the emitter and by the passes before it:
;;;;
;;;;   mutation-summary     each function -> the parameters it may write
;;;;   row-alias-root       the names a let binds to a row of an array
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
 mutation-summary row-alias-root same-vector fn-globals-read fn-globals-written
 top-function-forms top-other-forms
 ;; filling them
 compute-param-liveness! compute-mutation-summaries! compute-vector-params!
 ;; names as written
 set-alias-name-fn! alias-name alias-roots
 ;; the questions
 non-mutating-heads stmt-writes? expr-mutated-params row-alias? vector-use?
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
;; tab. Left out of the write analysis, a promise reached through a
;; const capture or parameter went to force's const overload, which
;; forces a copy -- correct value, no memoisation, and a table of
;; promises silently exponential. The variable a force reaches is the
;; root of its argument's access path.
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
(define row-alias-root (make-hasheq))   ; name -> roots (a name may be bound in several lets)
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
;; X's root and every name between, as written: a write through X writes
;; each of them
(define (alias-roots x)
  (let loop ([r (alias-name (vref-root x))] [seen '()])
    (cond [(memq r seen) '()]
          [(and (symbol? r) (hash-ref row-alias-root r #f))
           => (lambda (rs) (remove-duplicates
                            (cons r (append-map (lambda (s) (loop s (cons r seen))) rs))))]
          [else (list r)])))
(define vector-params (make-hasheq))   ; f -> indices of its vector parameters
;; X is used as a vector in BODY: the vector of a read, a length or a write
(define (used-as-vector? body x)
  (let walk ([e body])
    (match e
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'vector-length 'vector-set! 'vector-fill!) ,(== x) ,_ ...) #t]
      [(? pair?) (or (walk (car e)) (walk (cdr e)))]
      [_ #f])))
;; May X, bound to INIT in a let whose body is BODY, be a reference?
(define (row-alias-ok? x init body)
  (define root (and (pair? init) (eq? (car init) 'vector-ref) (vref-root init)))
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
;; Every such binding of PROG into row-alias-root.  A name counts as a
;; vector when the body uses it as one, or hands it to a function of the
;; program whose parameter there is used as one.
(define (collect-row-aliases! prog)
  (hash-clear! row-alias-root)
  (compute-vector-params! prog)
  (let walk ([e prog])
    (match e
      [`(quote ,_) (void)]
      [`(,(or 'let 'let*) ,(? list? bs) ,body ...)
       (let loop ([bs bs])
         (unless (null? bs)
           (match (car bs)
             [`(,(? symbol? x) ,init)
              (let ([scope (append (map (lambda (b) (if (pair? b) (cadr b) b)) (cdr bs)) body)])
                (when (row-alias? x init scope)
                  (hash-update! row-alias-root x
                                (lambda (rs) (remove-duplicates (cons (vref-root init) rs)))
                                '())))]
             [_ (void)])
           (loop (cdr bs))))
       (for-each walk bs) (for-each walk body)]
      [(? pair?) (walk (car e)) (walk (cdr e))]
      [_ (void)])))
;; vector-params: each function of PROG -> the indices of the parameters
;; its body uses as vectors
(define (compute-vector-params! prog)
  (hash-clear! vector-params)
  (for ([d (match prog [`(begin ,fs ...) fs] [_ (list prog)])])
    (match d
      [`(define (,(? symbol? f) ,ps ...) ,body ...)
       (hash-set! vector-params f
                  (for/list ([p ps] [i (in-naturals)]
                             #:when (and (symbol? p) (used-as-vector? body p)))
                    i))]
      [_ (void)])))
;; X, bound to INIT over SCOPE, is a row of INIT's array that may be a
;; reference and is used as a vector: in SCOPE, or handed to a function of
;; the program whose parameter there is used as one.
(define (row-alias? x init scope)
  (and (row-alias-ok? x init scope) (vector-use? scope x)))
(define (vector-use? scope x)
    (or (used-as-vector? scope x)
        (let walk ([e scope])
          (match e
            [`(quote ,_) #f]
            [`(,(? symbol? f) ,args ...)
             #:when (hash-ref vector-params f #f)
             (or (for/or ([a args] [i (in-naturals)])
                   (and (eq? a x) (memv i (hash-ref vector-params f)) #t))
                 (ormap walk args))]
            [(? pair?) (or (walk (car e)) (walk (cdr e)))]
            [_ #f]))))
;; The members of PARAMS that EXPR may write to.
;;[ja] 式 expr が書き込む可能性のある仮引数を params の中から集めて返す。
;;[ja] set! や vector-set! などの直接の書き込みに加え、summary 済みの
;;[ja] 関数や binding 宣言の mutates 節を介した間接の書き込みも数える。
;;[ja] 未知の呼び出し先には渡した引数すべてを書くと仮定する。
(define (expr-mutated-params expr params)
  (match expr
    [`(quote ,_) '()]
    [`(set! ,x ,e)
     (append (if (memq x params) (list x) '())
	     (expr-mutated-params e params))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set! memo-call))) _) ,x ,es ...)
     (append (filter (lambda (r) (memq r params)) (alias-roots x))
	     (expr-mutated-params x params)
	     (append-map (lambda (e) (expr-mutated-params e params)) es))]
    [`(force ,e)
     (let ([r (forced-root e)])
       (append (if (and r (memq r params)) (list r) '())
	       (expr-mutated-params e params)))]
    [`(,(? symbol? f) ,args ...)
     (append
      (cond
       [(hash-ref mutation-summary f #f)
	=> (lambda (idxs)
	     (append-map (lambda (i)
			   (if (< i (length args))
				(filter (lambda (r) (memq r params)) (alias-roots (list-ref args i)))
				'()))
			 idxs))]
       ;; A binding-declared operation writes exactly the argument
       ;; positions its mutates clause names; the gate is what backs the
       ;; declaration up.
       [(binding-op? f)
	(append-map (lambda (i)
		      (if (< i (length args))
			   (filter (lambda (r) (memq r params)) (alias-roots (list-ref args i)))
			   '()))
		    (binding-op-mutates f))]
       [(memq f non-mutating-heads) '()]
       ;; Unknown callee -- a closure held in a variable, say: assume it
       ;; writes every parameter it is handed.
       [else (filter (lambda (a) (and (symbol? a) (memq a params)))
                     (append-map (lambda (a) (if (symbol? a) (alias-roots a) (list a))) args))])
      (append-map (lambda (e) (expr-mutated-params e params)) args))]
    [(? list?) (append-map (lambda (e) (expr-mutated-params e params)) expr)]
    [_ '()]))

;; Two facts the parallel loops' dependence test needs beyond a loop's
;; own text, both on the names as written.
;;
;; same-vector: per function, pairs of names that may be one vector: a
;; let, do or named-let variable and the name (or either arm of the if)
;; it starts from, and two parameters some call may pass one vector to:
;; the same name, two names of the caller's that may be one vector, or a
;; name and a global the callee mentions.
;; fn-globals: each function -> the top-level variables it mentions,
;; and the ones it assigns or may write into, calls included.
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
      [`(vector-ref ,_ ,_) (let ([r (vref-root a)]) (if (symbol? r) (list r) '()))]
      [`(if ,_ ,x ,y) (append (vector-names x) (vector-names y))]
      [_ '()]))
  (define (site! f h args) (set! sites (cons (list f h (map vector-names args)) sites)))
  (define (bound-names e)
    (match e
      [`(quote ,_) '()]
      [`(lambda ,ps ,b ...) (append (flatten-symbols ps) (append-map bound-names b))]
      [`(define (,f . ,ps) ,b ...) (append (flatten-symbols ps) (list f) (append-map bound-names b))]
      [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,b ...)
       (append (filter-map (lambda (x) (and (pair? x) (car x))) bs)
               (append-map bound-names bs) (append-map bound-names b))]
      [`(let ,(? symbol? n) ,(? list? bs) ,b ...)
       (append (filter-map (lambda (x) (and (pair? x) (car x))) bs)
               (append-map bound-names bs) (append-map bound-names b))]
      [(? list?) (append-map bound-names e)]
      [_ '()]))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,ps) ,_ ...) (hash-set! params f ps)]
      [_ (void)]))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,_) ,body ...)
       (define (start! b)
         (match b
           [`(,(? symbol? x) ,init ,_ ...)
            (let arm ([i init])
              (match i
                [(? symbol?) (pair! f x i)]
                [`(if ,_ ,a ,b) (arm a) (arm b)]
                [_ (void)]))]
           [_ (void)]))
       (let ([syms (remove-duplicates (flatten-symbols body))])
         (hash-set! calls f (filter (lambda (s) (hash-has-key? params s)) syms))
         (note! fn-globals-read f (filter (lambda (s) (memq s globals)) syms)))
       (define bound (bound-names d))
       (let walk ([e body])
         (match e
           [`(quote ,_) (void)]
           [`(,(or 'let 'let* 'letrec) ,(? symbol?) ,(? list? bs) ,_ ...) (for-each start! bs)]
           [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,_ ...) (for-each start! bs)]
           [`(set! ,(? symbol? x) ,v)
            (when (symbol? v) (pair! f x v))
            (when (memq x globals) (note! fn-globals-written f (list x)))]
           [`(,(? symbol? h) ,args ...)
            ;; a call that may write an argument, or a write form: the
            ;; global it reaches
            (unless (memq h non-mutating-heads)
              (note! fn-globals-written f
                     (filter (lambda (g) (memq g globals)) (map vref-root args))))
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
                                  (append-map (lambda (y) (hash-ref row-alias-root y '())) seen)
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
			(append-map (lambda (e) (expr-mutated-params e ps)) body))]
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

;; Does STMT possibly write V? The per-name direction of the same walk,
;; used to establish that V is write-free across a span of statements.
;;[ja] 文 stmt が変数 v を書き込む可能性があるかを返す。
;;[ja] expr-mutated-params と同じ走査を、変数 1 つに絞った向きで行う。
;;[ja] ある区間で v が書き込みなしであることを示すために使う。
;; (vector-set! (vector-ref m i) j x) writes m: the root of the chain
;; (vref-root, rewrite-cxx.scm)
(define (stmt-writes? stmt v)
  (match stmt
    [`(quote ,_) #f]
    [`(set! ,x ,e) (or (eq? x v) (stmt-writes? e v))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set!))) _) ,x ,es ...)
     (or (memq (alias-name v) (alias-roots x)) (stmt-writes? x v) (ormap (lambda (e) (stmt-writes? e v)) es))]
    [`(force ,e) (or (eq? (forced-root e) v) (stmt-writes? e v))]
    [`(,(? symbol? f) ,args ...)
     (or (cond
	  [(hash-ref mutation-summary f #f)
	   => (lambda (idxs)
		(ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (alias-roots (list-ref args i)))))
		       idxs))]
	  [(binding-op? f)
	   (ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (alias-roots (list-ref args i)))))
		  (binding-op-mutates f))]
	  [(memq f non-mutating-heads) #f]
	  [else (and (memq (alias-name v) (append-map alias-roots (filter symbol? args))) #t)])
	 (ormap (lambda (e) (stmt-writes? e v)) args))]
    [(? list?) (ormap (lambda (e) (stmt-writes? e v)) stmt)]
    [_ #f]))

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
  (check-equal? (hash-ref row-alias-root 'row #f) '(m))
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
  (check-equal? (alias-roots 'k) '(k)))
