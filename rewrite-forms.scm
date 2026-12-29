#lang racket
;;;; The forms the emitter does not take as they are.
;;;;
;;;; Source-to-source passes that run after same-in-cxx (rewrite-cxx.scm)
;;;; and before inference, in this order:
;;;;
;;;;   operator-values        + or max handed on as a value: a lambda
;;;;   take-int64-elements    the marks note-big-elements left on names
;;;;   lift-letrecs           local functions that close over nothing
;;;;   rewrite-named-let      a tail-recursive named let as a do loop;
;;;;                          case and quasiquote as cond and list
;;;;   index-repointed-rows   a name moved from row to row: its index
;;;;   assign-convert         boxes for captured, assigned variables
;;;;
;;;; and the readers of forms these share with the emitter.
;;[ja] 出力器がそのままでは扱えない形を、推論の前に書き換える処理。
;;[ja] same-in-cxx(rewrite-cxx.scm)のあとに、上の順で動く。

(require srfi/1)
(require "alpha-conv.scm")	; alpha-conv, envinvert
(require "rewrite-cxx.scm")
(require (only-in "type-infer-hm.scm" derive-call-shapes))
(require (only-in "scope.scm" resolve-scopes scope-local?))
(require (only-in "schlep-name.scm" schlep-symbol-str))
;; non-mutating-heads, and which names a scope uses as vectors
(require (only-in "write-analysis.scm" non-mutating-heads vector-use? compute-vector-params!))

(provide one-function-per-vector-shape shape-copy-groups shape-copy-functions operator-values take-int64-elements note-big-elements! lift-letrecs rewrite-named-let
         index-repointed-rows assign-convert
         ;; the names whose elements are 64-bit integers
         int64-elem-names add-int64-elem-names! int64-now int64-elem
         ;; readers of forms the emitter shares
         sexp-free-var sexp-free-var? sexp-occurs? bound-names assigned-names body-defined)

;;[ja] 式 expr をアルファ変換にかけ、その自由変数の名前リストを返す。
;;[ja] 束縛されずに残った変数の一覧を alpha-conv の結果から取り出す。
(define (sexp-free-var expr)
  (let-values ([(expr1 alpha1 free1) (alpha-conv expr)])
    (map car (envinvert free1))))

;;[ja] 式 expr に自由変数が 1 つでもあれば #t を返す述語。
(define (sexp-free-var? expr)
  (pair? (sexp-free-var expr)))

;;;; Rewrite a tail-recursive named let into a do loop before code generation.
;;;; Such a let otherwise becomes a closure structure; as a plain for loop the
;;;; output is readable and later passes such as OpenMP can be applied to it.

;;[ja] 記号 name が式 expr のどこかに現れるかを木全体を走査して返す。
;;[ja] ループ本体に再帰名が残っていないことの確認などに使う。
(define (sexp-occurs? name expr)
  (cond [(eq? name expr) #t]
	[(pair? expr) (or (sexp-occurs? name (car expr))
			  (sexp-occurs? name (cdr expr)))]
	[else #f]))

;; Is this of the form (NAME arg ...)?
;;[ja] expr が名前 name をちょうど n-args 個の引数で呼ぶ形かを返す。
;;[ja] 名前付き let の自己末尾呼び出しを見つけるための述語。
(define (self-call? name expr n-args)
  (and (pair? expr) (eq? (car expr) name) (list? expr)
       (= (length (cdr expr)) n-args)))

;;[ja] 自己末尾再帰だけの名前付き let を do ループ式に書き換える。
;;[ja] 認識できる形なら do 式を、そうでなければ #f を返し、呼び出し側は
;;[ja] #f のとき従来通りクロージャ構造体として出力する。
(define (named-let->do name vars inits body)
  (define n (length vars))
  ;;[ja] 再帰呼び出しの引数 steps から do の束縛部 (v init step) を組む。
  (define (bindings steps) (map (lambda (v i s) (list v i s)) vars inits steps))
  ;;[ja] 与えられた式のどれにもループ名 name が現れないことを確かめる。
  ;;[ja] 末尾以外に再帰があると do には直せないので、その検出用。
  (define (clean? . exprs) (not (ormap (lambda (e) (sexp-occurs? name e)) exprs)))
  (match body
    ;; A value-returning named let may appear in expression position, whereas
    ;; do is only handled in statement position; leave those to the closure path.
    ;; Argument-less loop: (let NAME () (if TEST (begin STMT ... (NAME))))
    ;; -- with or without a literal else, the same liberty the
    ;; argument-carrying entry below already takes.
    [(list (list 'if test (list 'begin stmts ... (? (lambda (c) (self-call? name c 0)) _))
		 else ...))
     (and (= n 0)
	  (andmap (lambda (e) (or (number? e) (boolean? e) (string? e))) else)
	  (<= (length else) 1)
	  (apply clean? test stmts)
	  `(do () ((not ,test) ,(if (null? else) 0 (car else))) ,@stmts))]
    ;; (let NAME () (when TEST STMT ... (NAME)))
    [(list (list 'when test stmts ... (? (lambda (c) (self-call? name c 0)) _)))
     (and (= n 0) (apply clean? test stmts)
	  `(do () ((not ,test) 0) ,@stmts))]
    ;; (let NAME () (cond (TEST STMT ... (NAME))))
    [(list (list 'cond (list test stmts ... (? (lambda (c) (self-call? name c 0)) _))))
     (and (= n 0) (apply clean? test stmts)
	  `(do () ((not ,test) 0) ,@stmts))]
    ;;[ja] do-while 形: (let NAME () STMT ... (cond (TEST (NAME))))
    ;;[ja] — 本体を必ず 1 回実行し、末尾の TEST が立つ間繰り返す。
    ;;[ja] R5RS の do は本体の後に step を評価するので、番兵 g を
    ;;[ja] #t で始めて step で TEST に置き換えれば同じ意味になる
    ;;[ja] (fft の bit-reversal ループがこの形)。if/when 版も同様。
    [(list stmts ... (list 'cond (list test (? (lambda (c) (self-call? name c 0)) _))))
     (and (= n 0) (pair? stmts) (apply clean? test stmts)
	  (let ([g (gensym 'go)])
	    `(do ((,g #t ,test)) ((not ,g) 0) ,@stmts)))]
    [(list stmts ... (list 'when test (? (lambda (c) (self-call? name c 0)) _)))
     (and (= n 0) (pair? stmts) (apply clean? test stmts)
	  (let ([g (gensym 'go)])
	    `(do ((,g #t ,test)) ((not ,g) 0) ,@stmts)))]
    [(list stmts ... (list 'if test (? (lambda (c) (self-call? name c 0)) _)))
     (and (= n 0) (pair? stmts) (apply clean? test stmts)
	  (let ([g (gensym 'go)])
	    `(do ((,g #t ,test)) ((not ,g) 0) ,@stmts)))]
    ;; The same loop carrying variables:
    ;;   (let NAME ((v init) ...) (if TEST (begin STMT ... (NAME step ...)) ELSE))
    ;; The counted loop every program in this subset writes. Without this the
    ;; name stayed a self-referencing functor and each iteration was a call,
    ;; where a do becomes a plain for -- on the QAP solver, whose inner loops
    ;; are all of this shape, not one for reached the output.
    ;;
    ;; ELSE is restricted to a literal (or absent). A do is emitted in
    ;; statement position, so a loop whose result is used has to stay a
    ;; closure; a literal else is the mark of a loop run for its effects.
    ;; The step expressions become the do's steps, which are evaluated
    ;; against the old values exactly as the recursive call's arguments are.
    [(list (list 'if test (list 'begin stmts ... (? (lambda (c) (self-call? name c n)) call))
		 else ...))
     (and (> n 0)
	  (andmap (lambda (e) (or (number? e) (boolean? e) (string? e))) else)
	  (<= (length else) 1)
	  (apply clean? test (append stmts (cdr call)))
	  `(do ,(bindings (cdr call))
	       ((not ,test) ,(if (null? else) 0 (car else)))
	     ,@stmts))]
    ;; The same with a single statement and no begin.
    [(list (list 'if test (list 'begin (? (lambda (c) (self-call? name c n)) call))
		 else ...))
     (and (> n 0)
	  (andmap (lambda (e) (or (number? e) (boolean? e) (string? e))) else)
	  (<= (length else) 1)
	  (apply clean? test (cdr call))
	  `(do ,(bindings (cdr call))
	       ((not ,test) ,(if (null? else) 0 (car else)))))]
    [_ #f]))

;; (letrec ((F (lambda (p ...) BODY))) (F arg ...)) is equivalent to a named
;; let, which is already generated as a self-referencing closure structure.
;;[ja] lambda 1 つだけの letrec をそれと同値な名前付き let に直す。
;;[ja] 該当しない形なら #f を返す。
(define (letrec->named-let expr)
  (match expr
    [(list 'letrec (list (list f (list 'lambda (list ps ...) fbody ...)))
	   (list g args ...))
     (and (symbol? f) (eq? f g) (= (length ps) (length args))
	  `(let ,f ,(map list ps args) ,@fbody))]
    [_ #f]))

;;[ja] 型推論と出力の前に走る前処理パス。式全体を再帰的にたどり、
;;[ja] delay を make-promise に、let* を入れ子の let に、letrec を名前付き
;;[ja] let に、自己末尾再帰の名前付き let を do に正規化して返す。
;;[ja] quote の中身には触れない。
;; (int64-elements name ..) markers (array-macros.scm): taken out of
;; the program, their names kept for emission (int64-elem).
;;[ja] (int64-elements 名前 ..) の印をプログラムから取り除き、名前を
;;[ja] 出力側(int64-elem)のために覚えておく。
(define int64-elem-names '())
(define (add-int64-elem-names! names) (set! int64-elem-names (append names int64-elem-names)))
;; Set while a marked array's declaration or vector-set! is emitted, so
;; int-elem keeps std::int64_t for its rows too (nested make-vector fills).
(define int64-now (make-parameter #f))
;; (letrec ((f (lambda ..)) (g (lambda ..))) body ..) with two or more
;; lambdas that call each other: a closure's struct cannot name one
;; defined after it.  When every lambda is closed -- it reads nothing but
;; the letrec's own names and top-level ones -- they are top-level
;; functions under another name, and are lifted there (OUTER-f, OUTER-g)
;; before the function they stood in.  A lambda that reads a local of the
;; enclosing function is left where it is.
;;[ja] 互いに呼び合う lambda が 2 つ以上の letrec。どの lambda も letrec 自身の名前と
;;[ja] トップレベルの名前しか読まないなら、トップレベルの関数に持ち上げる。
(define (lift-letrecs prog)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (define top-names
    (append-map (lambda (f)
		  (match f
		    [`(define (,n ,_ ...) ,_ ...) (list n)]
		    [`(define ,(? symbol? n) ,_) (list n)]
		    [_ '()]))
		forms))
  (define taken top-names)
  (define (fresh outer n)
    (let loop ([c (string->symbol (format "~a-~a" outer n))] [k 2])
      (if (memq c taken)
	  (loop (string->symbol (format "~a-~a~a" outer n k)) (+ k 1))
	  (begin (set! taken (cons c taken)) c))))
  (define (subst e al)
    (cond [(symbol? e) (cond [(assq e al) => cdr] [else e])]
	  [(and (pair? e) (eq? (car e) 'quote)) e]
	  [(pair? e) (cons (subst (car e) al) (subst (cdr e) al))]
	  [else e]))
  (define lifted '())
  (define (walk outer e)
    (match e
      [`(quote ,_) e]
      [`(letrec ((,(? symbol? ns) (lambda ,pss ,bodies ...)) ..2) ,body ...)
       #:when (and (andmap list? pss)
		   ;; none of the names is bound again inside
		   (null? (filter (lambda (b) (memq b ns))
				  (append (append-map bound-names bodies)
					  (apply append pss)
					  (append-map bound-names body))))
		   (andmap (lambda (ps bd)
			     (andmap (lambda (v) (or (memq v ns) (memq v top-names)))
				     (sexp-free-var `(lambda ,ps ,@bd))))
			   pss bodies))
       (let* ([al (map (lambda (n) (cons n (fresh outer n))) ns)])
	 (for ([n ns] [ps pss] [bd bodies])
	   (set! lifted
		 (cons `(define (,(cdr (assq n al)) ,@ps) ,@(walk outer (subst bd al)))
		       lifted)))
	 (let ([b (walk outer (subst body al))])
	   (if (null? (cdr b)) (car b) `(begin ,@b))))]
      [(? pair?) (cons (walk outer (car e)) (walk outer (cdr e)))]
      [_ e]))
  (define out
    (append-map
     (lambda (f)
       (match f
	 [`(define (,n ,ps ...) ,body ...)
	  (set! lifted '())
	  (let ([b (walk n body)])
	    (append (reverse lifted) (list `(define (,n ,@ps) ,@b))))]
	 [_ (list f)]))
     forms))
  (match prog [`(begin ,_ ...) `(begin ,@out)] [_ (if (null? (cdr out)) (car out) `(begin ,@out))]))
;; The vectors a literal beyond 32 bits is put into (rewrite-cxx.scm)
;; are marked the same way.
(define (note-big-elements! prog)
  (let-values ([(p names) (note-big-elements prog)])
    (set! int64-elem-names (append names int64-elem-names))
    p))
(define (take-int64-elements prog)
  (set! int64-elem-names '())
  (let walk ([f prog])
    (match f
      [`(begin ,fs ...)
       `(begin ,@(for/list ([g fs]
                            #:unless (match g
                                       [`(quote (int64-elements ,ns ...))
                                        (set! int64-elem-names (append ns int64-elem-names))
                                        #t]
                                       [_ #f]))
                   (walk g)))]
      [_ f])))
;; A C++ container type T of variable V with int elements, written with
;; std::int64_t ones when V is named in an int64-elements marker.
(define (int64-elem v t)
  (if (memq v int64-elem-names)
      (regexp-replace #px"^((?:const )?(?:std::vector|std::array|scm2cpp::c?span)<)int([,>])" t
                      "\\1std::int64_t\\2")
      t))

;; A fresh name for the key a case binds once.
(define case-key-counter 0)
(define (case-key-name!)
  (set! case-key-counter (+ case-key-counter 1))
  (string->symbol (format "scm2cpp-case-key~a" case-key-counter)))

;; The list a quasiquoted template builds, as list / append / quote.
(define (quasi->list q)
  (match q
    [(list 'unquote e) e]
    [(? list?)
     (if (ormap (lambda (x) (and (pair? x) (eq? (car x) 'unquote-splicing))) q)
         ;; the runtime's append takes two lists, so the parts nest
         (let nest ([parts (for/list ([x q])
                             (if (and (pair? x) (eq? (car x) 'unquote-splicing))
                                 (cadr x)
                                 `(list ,(quasi->list x))))])
           (if (null? (cdr parts)) (car parts) `(append ,(car parts) ,(nest (cdr parts)))))
         `(list ,@(map quasi->list q)))]
    [(? symbol?) `(quote ,q)]
    [_ q]))

;; The names that case makes are counted in each form of the top level: the
;; C++ of a function does not depend on what stands around it.
;;[ja] case の作る名前の番号は、トップレベルの形ごとに 1 から数える。前にある関数が変わっても、その関数の C++ は変わらない。
(define (rewrite-named-let prog)
  (define (form f) (set! case-key-counter 0) (normalize f))
  (match prog
    [(list 'begin forms ...) (cons 'begin (map form forms))]
    [_ (form prog)]))

(define (normalize expr)
  (match expr
    [(list 'quote _ ...) expr]
    ;; R5RS delay, opened into the promise machinery the runtime already
    ;; has: make_promise memoises and force calls through. This runs after
    ;; user macro expansion, so a file that defines its own delay macro --
    ;; the stream tests do -- never presents a bare delay here.
    [(list 'delay body ...)
     `(make-promise (lambda () ,@(map normalize body)))]
    ;; let* as nested lets, here so that neither inference nor emission
    ;; ever sees it. Both lacked a clause and fell through to the
    ;; application path, which read a binding pair (n 6) as the call n(6).
    [(list 'let* (list bindings ...) body ...)
     (normalize
      (if (null? bindings)
	  `(let () ,@body)
	  (let nest ([bs bindings])
	    (if (null? (cdr bs))
		`(let (,(car bs)) ,@body)
		`(let (,(car bs)) ,(nest (cdr bs)))))))]
    ;; case as a cond over the key, bound once.  Only a well-formed case
    ;; is taken -- at least one clause, each a datum list or else -- so
    ;; a binding pair (case 0.0) of a variable spelled case is left
    ;; alone.  A number datum compares by =, anything else by eqv?.
    [(list* 'case key (and clauses (list (list (or 'else (? list?)) _ ...) ..1)))
     #:when (for/and ([c clauses] [i (in-naturals)])
              (or (list? (car c)) (= i (- (length clauses) 1))))
     (define k (if (symbol? key) key (case-key-name!)))
     (define (test d) (if (number? d) `(= ,k ,d) `(eqv? ,k ,(if (symbol? d) `(quote ,d) d))))
     (define body
       `(cond ,@(for/list ([c clauses])
                  (if (eq? (car c) 'else)
                      c
                      (cons (let ([ts (map test (car c))])
                              (if (= (length ts) 1) (car ts) `(or ,@ts)))
                            (cdr c))))))
     (normalize (if (symbol? key) body `(let ((,k ,key)) ,body)))]
    ;; Quasiquote as the list it builds: an unquote is the expression, a
    ;; splice is appended, anything else is quoted (a number or a string
    ;; is itself).  A file with no macros of its own reaches here with
    ;; the quasiquote unexpanded.
    [(list 'quasiquote q) (normalize (quasi->list q))]
    [(list 'letrec _ ...)
     (let ([rewritten (letrec->named-let (map normalize expr))])
       (or (and rewritten (normalize rewritten))
	   ;; functions called anywhere in the body: definitions at its head
	   (match expr
	     [`(letrec ((,(? symbol? fs) (lambda ,pss ,bodies ...)) ...) ,body ...)
	      (normalize `(let () ,@(map (lambda (f ps b) `(define (,f . ,ps) ,@b)) fs pss bodies) ,@body))]
	     [_ (map normalize expr)])))]
    ;;[ja] 値位置ループの正規化: 再帰呼び出しが else 側にある
    ;;[ja] (if TEST FINAL (NAME step...)) を枝交換で (if (not TEST) CALL FINAL)
    ;;[ja] に直す。出力器の IIFE-while 経路は then 側の再帰しか受けないため。
    [(list 'let (? symbol? name) (list (list vars inits) ...)
	   (list 'if test final (and call (list (? symbol? f) _ ...))))
     #:when (and (eq? f name)
		 (= (length (cdr call)) (length vars))
		 (not (sexp-occurs? name test))
		 (not (sexp-occurs? name final))
		 (not (ormap (lambda (e) (sexp-occurs? name e)) (cdr call))))
     (normalize
      `(let ,name ,(map list vars inits) (if (not ,test) ,call ,final)))]
    [(list 'let (? symbol? name) (list (list vars inits) ...) body ...)
     (let* ([inits* (map normalize inits)]
	    [body*  (map normalize body)])
       (or (named-let->do name vars inits* body*)
	   `(let ,name ,(map list vars inits*) ,@body*)))]
    [(? list?) (map normalize expr)]
    [_ expr]))

;;;; ---------------- a row named by its index ----------------
;;;;
;; A row bound by a let that the let's body re-points with set! or
;; captures in a lambda cannot be a C++ reference (a reference does not
;; re-point; a capture copies it).  When every re-pointing takes a row of
;; the same array at the same place -- (set! row (vector-ref P e)) with the
;; P the row was read through -- and nothing in the body can tell a row
;; from its place (P's names are not assigned or rebound, the array is not
;; re-pointed, handed whole to a call, nor has one of those rows replaced),
;; the row is its index: (let ((row (vector-ref P e0))) ..) becomes
;; (let ((row-index e0)) ..), (set! row (vector-ref P e)) becomes
;; (set! row-index e), and every other use of row is (vector-ref P
;; row-index), so writes through it reach the array as in Scheme.
;;[ja] let で取り出した行を本体が set! で付け替えるか lambda で捕まえると、
;;[ja] C++ の参照にはできない(参照は付け替えられず、捕まえるとコピーになる)。
;;[ja] 付け替えがすべて同じ配列の同じ位置の行 (set! row (vector-ref P e)) で、
;;[ja] 本体の中で行と位置を区別できない(P の名前を代入・再束縛しない、配列を
;;[ja] 付け替えない・まるごと渡さない・名前が指すどの行も差し替えない)なら、行を添字で表す。
(define (index-row? x init scope)
  (match init
    [`(vector-ref ,P ,_)
     (define root (vref-root init))
     (define pnames (flatten-symbols P))
     (define rows			; those that x is, one after the other
       (let of ([e scope])
         (match e
           [`(quote ,_) '()]
           [`(set! ,(== x) ,(and v `(vector-ref ,_ ,_))) (list v)]
           [(? pair?) (append (of (car e)) (of (cdr e)))]
           [_ '()])))
     (and (symbol? root) (not (eq? root x))
          (sexp-has? scope (list x))
          ;; a row, not a scalar read out of the array: used as a vector
          (vector-use? scope x)
          (not (memq x (bound-names scope)))
          (not (ormap (lambda (n) (memq n (append (assigned-names scope) (bound-names scope))))
                      (remq* '(vector-ref) pnames)))
          ;; worth it: re-pointed or captured
          (or (memq x (assigned-names scope))
              (let cap ([e scope])
                (match e
                  [`(quote ,_) #f]
                  [`(lambda ,_ ...) (sexp-has? e (list x))]
                  [(? pair?) (or (cap (car e)) (cap (cdr e)))]
                  [_ #f])))
          (let walk ([e scope])
            (match e
              [`(quote ,_) #t]
              [`(set! ,(== x) ,v)
               (match v
                 [`(vector-ref ,P2 ,ek) (and (equal? P2 P) (walk ek))]
                 [_ #f])]
              [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
               (and (not (and (eq? (vref-root tgt) root) (ormap (lambda (row) (puts-another? e row)) (cons init rows))))
                    (walk tgt) (andmap walk rest))]
              [`(,(? symbol? f) ,args ...)
               #:when (not (memq f non-mutating-heads))
               (and (not (memq root args)) (andmap walk args))]
              [(? pair?) (and (walk (car e)) (walk (cdr e)))]
              [_ #t])))]
    [_ #f]))
(define (index-subst e x xi P)
  (let sub ([e e])
    (match e
      [`(quote ,_) e]
      [(== x) `(vector-ref ,P ,xi)]
      [`(set! ,(== x) (vector-ref ,_ ,ek)) `(set! ,xi ,(sub ek))]
      [(? pair?) (cons (sub (car e)) (sub (cdr e)))]
      [_ e])))
(define (index-repointed-rows prog)
  (compute-vector-params! prog)
  (define taken (flatten-symbols prog))
  (define (fresh x)
    (let loop ([k 0])
      (let ([n (string->symbol (if (= k 0) (format "~a-index" x) (format "~a-index~a" x k)))])
        (if (memq n taken) (loop (+ k 1)) (begin (set! taken (cons n taken)) n)))))
  (let rw ([e prog])
    (match e
      [`(quote ,_) e]
      [`(,(and L (or 'let 'let*)) ,(? list? bs) ,body ...)
       #:when (andmap (lambda (b) (and (pair? b) (symbol? (car b)) (pair? (cdr b)))) bs)
       (let loop ([bs (map (lambda (b) (list (car b) (rw (cadr b)))) bs)]
                  [body (map rw body)] [done '()])
         (if (null? bs)
             `(,L ,(reverse done) ,@body)
             (let* ([b (car bs)] [x (car b)] [init (cadr b)]
                    [later (if (eq? L 'let*) (cdr bs) '())]
                    [scope (append (map cadr later) body)])
               (if (index-row? x init scope)
                   (let* ([xi (fresh x)] [P (cadr init)]
                          [bs2 (if (eq? L 'let*)
                                   (map (lambda (b2) (list (car b2) (index-subst (cadr b2) x xi P))) (cdr bs))
                                   (cdr bs))])
                     (loop bs2 (map (lambda (f) (index-subst f x xi P)) body)
                           (cons (list xi (caddr init)) done)))
                   (loop (cdr bs) body (cons b done))))))]
      [(? pair?) (cons (rw (car e)) (rw (cdr e)))]
      [_ e])))

;;;; ---------------- assignment conversion ----------------
;;;;
;;;; A closure struct holds its captures by value, so a variable that a
;;;; lambda captures and that set! changes -- a counter, an accumulator
;;;; written from vector-for-each -- had two copies, and each side saw only
;;;; its own writes.  Such a variable is put in a box here: the binding
;;;; holds (scm2cpp-box v), a read is (scm2cpp-unbox x), a set! is
;;;; (scm2cpp-set-box! x v), and the C++ box shares one heap cell between
;;;; every copy.  Only explicit lambdas count as capturing: named lets,
;;;; do loops and internal function defines take their free variables by
;;;; reference already, so the loops keep their plain variables.
;;;; Top-level variables are C++ globals and need no box.
;;[ja] 代入変換。lambda が捕まえ、かつ set! される変数だけを箱に入れる。
;;[ja] 名前付き let、do、内部の関数 define は参照で捕まえるので対象外。

(define (binds? ps x)
  (cond [(symbol? ps) (eq? ps x)]
        [(pair? ps) (or (eq? (car ps) x) (binds? (cdr ps) x))]
        [else #f]))
;; Names an internal body defines, functions and variables alike.
(define (body-defined body)
  (for/list ([f body]
             #:when (match f [(list 'define (or (? symbol?) (cons (? symbol?) _)) _ ...) #t] [_ #f]))
    (if (pair? (cadr f)) (caadr f) (cadr f))))

;; Is x, free in the body forms, both assigned somewhere and used inside a lambda?
(define (needs-box? x body [defined-here #f])
  (define assigned #f)
  (define captured #f)
  ;; DEFINED-HERE: x is one of this body's own internal defines, which
  ;; is the binding asked about, not a shadowing one.
  (define (walk-body body lam? [own #f])
    (unless (and (not own) (memq x (body-defined body)))
      (for ([b body]) (walk b lam?))))
  (define (walk e lam?)
    (match e
      [(? symbol?) (when (and lam? (eq? e x)) (set! captured #t))]
      [(list 'quote _) (void)]
      [(list 'set! (? symbol? y) v)
       (when (eq? y x) (set! assigned #t) (when lam? (set! captured #t)))
       (walk v lam?)]
      [(list* 'lambda ps body) (unless (binds? ps x) (walk-body body #t))]
      [(list* 'define (cons f ps) body)
       (unless (or (eq? f x) (binds? ps x)) (walk-body body lam?))]
      [(list 'define (? symbol?) v) (walk v lam?)]
      [(list* 'let (? symbol? name) (list (list ys vs) ...) body)
       (for ([v vs]) (walk v lam?))
       (unless (or (eq? name x) (memq x ys)) (walk-body body lam?))]
      [(list* 'let (list (list ys vs) ...) body)
       (for ([v vs]) (walk v lam?))
       (unless (memq x ys) (walk-body body lam?))]
      [(list* 'letrec (list (list ys vs) ...) body)
       (unless (memq x ys) (for ([v vs]) (walk v lam?)) (walk-body body lam?))]
      [(list* 'do (list (list ys inits steps ...) ...) test-res body)
       (for ([i inits]) (walk i lam?))
       (unless (memq x ys)
         (for ([s (apply append steps)]) (walk s lam?))
         (walk test-res lam?)
         (walk-body body lam?))]
      [(? list?) (for ([y e]) (walk y lam?))]
      [_ (void)]))
  (walk-body body #f defined-here)
  (and assigned captured))

;; the names E binds, and those it assigns
(define (bound-names e)
  (match e
    [`(quote ,_) '()]
    [`(,(or 'let 'let* 'letrec 'letrec*) ,(? symbol? n) ,(? list? bs) ,body ...)
     (append (list n) (filter-map (lambda (b) (and (pair? b) (car b))) bs)
             (append-map bound-names bs) (append-map bound-names body))]
    [`(,(or 'let 'let* 'letrec 'letrec*) ,(? list? bs) ,body ...)
     (append (filter-map (lambda (b) (and (pair? b) (car b))) bs)
             (append-map bound-names bs) (append-map bound-names body))]
    [`(do ,(? list? bs) ,rest ...)
     (append (filter-map (lambda (b) (and (pair? b) (car b))) bs)
             (append-map bound-names bs) (append-map bound-names rest))]
    [`(lambda ,ps ,body ...)
     (append (let loop ([p ps]) (cond [(pair? p) (cons (car p) (loop (cdr p)))]
                                      [(symbol? p) (list p)] [else '()]))
             (append-map bound-names body))]
    [`(define (,f ,ps ...) ,body ...) (append (cons f ps) (append-map bound-names body))]
    [`(define ,(? symbol? x) ,v) (cons x (bound-names v))]
    [(? pair?) (append (bound-names (car e)) (bound-names (cdr e)))]
    [_ '()]))
(define (assigned-names e)
  (match e
    [`(quote ,_) '()]
    [`(set! ,(? symbol? x) ,v) (cons x (assigned-names v))]
    [(? pair?) (append (assigned-names (car e)) (assigned-names (cdr e)))]
    [_ '()]))
;; What the rest of the translator reads by name, written so that it can:
;;   - an operator handed over as a value, (fold + 0 v n), becomes a
;;     lambda calling it: the C++ operator has no name to pass;
;;   - rows that start empty, (make-vector n (make-vector 0 x)), get an
;;     extent that is not a literal, so that the rows are std::vector
;;     and longer ones can be stored in their place.
;; What is called or handed on under an operator's name here is the
;; operator: a function of the program's has another name by now
;; (own-functions-apart in rewrite-cxx.scm).
;;[ja] 演算子の扱いをそろえる: 値として渡した演算子は lambda で包み、長さ 0 で始まる行は
;;[ja] 可変長にする。演算子と同じ名前の自前の関数は、ここより前に別の名前になっている。
(define binary-operators '(+ - * / max min < > <= >= = quotient remainder modulo expt gcd lcm
			   bitwise-and bitwise-ior bitwise-xor arithmetic-shift))
(define unary-operators '(sqrt abs exp log sin cos tan atan floor ceiling round truncate
			  even? odd? zero? positive? negative? not))
(define (operator-values prog)
  ;; ENV: the names bound around E, an operator's among them a variable
  (define (walks es env) (map (lambda (e) (walk e env)) es))
  (define (body es env) (walks es (append (body-defined es) env)))
  (define (walk e env)
    (match e
      [(? symbol?)
       (cond [(memq e env) e]
	     [(memq e binary-operators)
	      (let ([a (gensym 'opa)] [b (gensym 'opb)]) `(lambda (,a ,b) (,e ,a ,b)))]
	     [(memq e unary-operators) (let ([a (gensym 'opa)]) `(lambda (,a) (,e ,a)))]
	     [else e])]
      [(list 'quote _) e]
      [(list* 'lambda ps es) `(lambda ,ps ,@(body es (append (param-names ps) env)))]
      [(list* 'define (cons f ps) es) `(define (,f . ,ps) ,@(body es (append (param-names ps) env)))]
      [(list 'define (? symbol? y) v) `(define ,y ,(walk v env))]
      [(list* 'let (? symbol? name) (list (list ys vs) ...) es)
       `(let ,name ,(map list ys (walks vs env)) ,@(body es (append ys env)))]
      [(list* 'let* (list (list ys vs) ...) es)
       `(let* ,(for/list ([y ys] [v vs] [k (in-naturals)]) (list y (walk v (append (take ys k) env))))
	  ,@(body es (append ys env)))]
      [(list* (and h (or 'let 'letrec)) (list (list ys vs) ...) es)
       (let ([in (append ys env)])
	 `(,h ,(map list ys (walks vs (if (eq? h 'letrec) in env))) ,@(body es in)))]
      [(list* 'do (list (list ys inits steps ...) ...) test es)
       (let ([in (append ys env)])
	 `(do ,(map (lambda (y i s) (list* y (walk i env) (walks s in))) ys inits steps)
	      ,(walks test in) ,@(walks es in)))]
      [(list* 'case x clauses)
       `(case ,(walk x env) ,@(map (lambda (c) (cons (car c) (walks (cdr c) env))) clauses))]
      [`(make-vector ,n (make-vector 0 ,x))
       `(make-vector ,(walk n env) (make-vector (+ 0 0) ,(walk x env)))]
      [(cons (? symbol? h) (? list? args)) (cons h (walks args env))]
      [(? list?) (walks e env)]
      [_ e]))
  (if (list? prog) (walk prog (body-defined prog)) prog))

(define (assign-convert prog)
  ;; boxed: alist from a variable to the name of its box
  (define (unbind names boxed)
    (filter (lambda (kv) (not (memq (car kv) names))) boxed))
  (define (conv-body body boxed)
    (let* ([defs (body-defined body)]
           [inner (unbind defs boxed)]
           [need (for/list ([f body]
                            #:when (match f [(list 'define (? symbol? y) _) (needs-box? y body #t)] [_ #f]))
                   (cadr f))]
           [boxed2 (append (map (lambda (y) (cons y y)) need) inner)])
      (for/list ([f body])
        (match f
          [(list 'define (? symbol? y) v)
           #:when (memq y need)
           `(define ,y (scm2cpp-box ,(conv v boxed2)))]
          [_ (conv f boxed2)]))))
  ;; Parameters that need a box are rebound to one under a fresh name.
  (define (conv-params ps body boxed)
    (let* ([inner (unbind (param-names ps) boxed)]
           [need (filter (lambda (p) (needs-box? p body)) (param-names ps))]
           [fresh (map (lambda (p) (cons p (gensym (format "~a-box" p)))) need)]
           [body2 (conv-body body (append fresh inner))])
      (if (null? fresh)
          body2
          `((let ,(map (lambda (kv) `(,(cdr kv) (scm2cpp-box ,(car kv)))) fresh) ,@body2)))))
  (define (conv e boxed)
    (match e
      [(? symbol?) (cond [(assq e boxed) => (lambda (kv) `(scm2cpp-unbox ,(cdr kv)))] [else e])]
      [(list 'quote _) e]
      [(list 'set! (? symbol? y) v)
       (cond [(assq y boxed) => (lambda (kv) `(scm2cpp-set-box! ,(cdr kv) ,(conv v boxed)))]
             [else `(set! ,y ,(conv v boxed))])]
      [(list* 'lambda ps body) `(lambda ,ps ,@(conv-params ps body boxed))]
      [(list* 'define (cons f ps) body)
       `(define (,f . ,ps) ,@(conv-params ps body (unbind (list f) boxed)))]
      [(list 'define (? symbol? y) v) `(define ,y ,(conv v boxed))]
      [(list* 'let (? symbol? name) (list (list ys vs) ...) body)
       `(let ,name ,(map (lambda (y v) (list y (conv v boxed))) ys vs)
          ,@(conv-body body (unbind (cons name ys) boxed)))]
      [(list* 'let (list (list ys vs) ...) body)
       (let* ([need (filter (lambda (y) (needs-box? y body)) ys)]
              [inner (append (map (lambda (y) (cons y y)) need) (unbind ys boxed))])
         `(let ,(for/list ([y ys] [v vs])
                  (let ([v2 (conv v boxed)]) (list y (if (memq y need) `(scm2cpp-box ,v2) v2))))
            ,@(conv-body body inner)))]
      [(list* 'letrec (list (list ys vs) ...) body)
       (let ([inner (unbind ys boxed)])
         `(letrec ,(map (lambda (y v) (list y (conv v inner))) ys vs) ,@(conv-body body inner)))]
      [(list* 'do (list (list ys inits steps ...) ...) test-res body)
       (let ([inner (unbind ys boxed)])
         `(do ,(for/list ([y ys] [i inits] [s steps])
                 `(,y ,(conv i boxed) ,@(map (lambda (x) (conv x inner)) s)))
              ,(conv test-res inner)
            ,@(conv-body body inner)))]
      [(? list?) (map (lambda (x) (conv x boxed)) e)]
      [_ e]))
  (match prog
    [(list 'begin forms ...) `(begin ,@(map (lambda (f) (conv f '())) forms))]
    [_ (conv prog '())]))


;;;; ---------------- one function per shape of vector argument ----------------

;; A function takes its parameter types from its calls, one type each.
;; Called with a vector of integers and with a vector of reals -- or of
;; vectors -- it got the first caller's type and the other call did not
;; compile:
;;
;;   (define (sum v n) ..)   (sum (vector 1 2 3) 3)   (sum (make-vector 4 2.5) 4)
;;
;; The calls are grouped by the shapes of the vectors they hand over
;; (element types, nested; lengths are not looked at -- an open extent
;; takes any).  The first shape keeps the function; each other shape gets
;; a copy of the definition, sum_2, and its calls are pointed at the copy.
;; (The first is the one the inference meets first, callers before callees.)
;; Every copy is then inferred on its own, so a local the element type
;; reaches -- the running sum above -- is an integer in one and a real in
;; the other.  A copy calls further functions with its own shapes, so the
;; step repeats until no function is called with two.  A function that
;; calls itself reaches the copy already made for that shape.
;;[ja] 要素の型が違うベクタで呼ばれる関数を、形ごとに複製して呼び出しを振り分ける。
;;[ja] 複製ごとに推論されるので、中の変数の型も呼び出しごとに決まる。食い違いがなければ何もしない。

;; For the emitter, which writes the copies as one template where it can
;; (shape-templates.scm); both in the names C++ gets:
;;   (shape-copy-groups)     ((function copy ...) ...) of the last program
;;   (shape-copy-functions)  its top-level functions
;; A name that is also a local somewhere in the program is in neither, nor
;; is a group one of whose names is read as a value (handed on, stored):
;; the template's calls are written ::name, which has to be the function.
(define copy-groups '())
(define copy-functions '())
(define (shape-copy-groups) copy-groups)
(define (shape-copy-functions) copy-functions)
(define (note-copy-groups! forms origin)
  (define spell schlep-symbol-str)
  (define locals				; the C++ names of the locals, or #f
    (with-handlers ([exn:fail? (lambda (_) #f)])
      (let ([h (make-hash)])
        (for ([s (flatten-symbols (resolve-scopes (cons 'begin forms)))] #:when (scope-local? s))
          (hash-set! h (spell s) #t))
        h)))
  (define value-read (make-hasheq))
  (let walk ([e forms] [head? #f])
    (cond [(symbol? e) (unless head? (hash-set! value-read e #t))]
          [(and (pair? e) (eq? (car e) 'quote)) (void)]
          [(pair? e)
           (match e
             [`(define (,_ ,_ ...) ,body ...) (for ([b body]) (walk b #f))]
             [_ (walk (car e) #t)
                (let loop ([x (cdr e)]) (when (pair? x) (walk (car x) #f) (loop (cdr x))))])]))
  (define functions
    (for/list ([f forms] #:when (match f [`(define (,(? symbol?) ,_ ...) ,_ ...) #t] [_ #f])) (caadr f)))
  (cond
    [(not locals) (set! copy-groups '()) (set! copy-functions '())]
    [else
     (set! copy-functions
           (for/list ([f functions] #:unless (hash-ref locals (spell f) #f)) (spell f)))
     (set! copy-groups
           (for*/list ([f (remove-duplicates (hash-values origin))]
                       [g (in-value (cons f (sort (for/list ([(c o) origin] #:when (eq? o f)) c)
                                                  (lambda (a b) (string<? (symbol->string a) (symbol->string b))))))]
                       #:unless (for/or ([n g]) (or (hash-ref value-read n #f)
                                                    (not (member (spell n) copy-functions)))))
             (map spell g)))]))

(define (one-function-per-vector-shape prog)
  (define made (make-hash))		; (origin . shape) -> name
  (define origin (make-hasheq))		; copy -> the function it was copied from
  (define (origin-of f) (hash-ref origin f f))
  (define (top-functions forms)
    (for/list ([f forms] #:when (match f [`(define (,(? symbol?) ,_ ...) ,_ ...) #t] [_ #f])) (caadr f)))
  (define (copy t) (if (pair? t) (cons (copy (car t)) (copy (cdr t))) t))
  (define (step forms)
    (define funs (top-functions forms))
    ;; by the name C++ gets: rev!_2 and rev_2 are one name there
    (define used (let ([h (make-hash)]) (for ([s (flatten-symbols forms)]) (hash-set! h (schlep-symbol-str s) #t)) h))
    (define (fresh-name f)
      (let loop ([k 2])
        (let* ([n (string->symbol (format "~a_~a" f k))] [c (schlep-symbol-str n)])
          (if (hash-ref used c #f) (loop (+ k 1)) (begin (hash-set! used c #t) n)))))
    ;; the calls in the order of the text, so the first shape is the first written
    (define-values (firsts shaped) (derive-call-shapes (cons 'begin forms)))
    (define shape-of (let ([h (make-hasheq)])
                       (for ([c shaped]) (hash-set! h (cdr c) (cdar c)))
                       h))
    (define calls '())			; (function shape call), last first
    (let walk ([e forms])
      (when (pair? e)
        (when (and (symbol? (car e)) (memq (car e) funs) (hash-ref shape-of e #f))
          (set! calls (cons (list (car e) (hash-ref shape-of e) e) calls)))
        (unless (eq? (car e) 'quote)
          (let loop ([x e]) (when (pair? x) (walk (car x)) (loop (cdr x)))))))
    (set! calls (reverse calls))
    (define renamed (make-hasheq))	; call -> the name to call
    (define copies '())			; (function . copy name), to define
    (for ([f funs])
      (let* ([mine (filter (lambda (c) (eq? (car c) f)) calls)]
             [shapes (remove-duplicates (map cadr mine))])
        (when (> (length shapes) 1)
          ;; the shape this name stands for: the one it was made for, or
          ;; the one the inference took for it (its first call)
          (let ([keep (or (for/first ([(k v) made] #:when (eq? v f)) (cdr k))
                          (cond [(assq f firsts) => cdr] [else (car shapes)]))])
            (hash-ref! made (cons (origin-of f) keep) f)
            (for ([c mine] #:unless (equal? (cadr c) keep))
              (let* ([key (cons (origin-of f) (cadr c))]
                     [name (or (hash-ref made key #f)
                               (let ([n (fresh-name (origin-of f))])
                                 (hash-set! made key n) (hash-set! origin n (origin-of f))
                                 (set! copies (cons (cons f n) copies))
                                 n))])
                (hash-set! renamed (caddr c) name)))))))
    (cond
      [(zero? (hash-count renamed)) #f]
      [else
       (define (point e)
         (cond [(not (pair? e)) e]
               [(eq? (car e) 'quote) e]
               [(hash-ref renamed e #f) => (lambda (n) (cons n (map point (cdr e))))]
               [else (let loop ([x e]) (if (pair? x) (cons (point (car x)) (loop (cdr x))) x))]))
       (append*
        (for/list ([f forms])
          (match f
            [`(define (,(? symbol? name) ,ps ...) ,body ...)
             ;; the copies are of the definition as written, calls not yet moved:
             ;; each copy's calls are sorted by its own shapes in the next step.
             ;; Only a call of itself is the copy's from the start (the next
             ;; step moves it again if it hands over another shape).
             (cons (point f)
                   (for/list ([c (reverse copies)] #:when (eq? (car c) name))
                     (define (self e)
                       (cond [(not (pair? e)) e]
                             [(eq? (car e) 'quote) e]
                             [else (let ([e2 (let loop ([x e]) (if (pair? x) (cons (self (car x)) (loop (cdr x))) x))])
                                     (if (eq? (car e2) name) (cons (cdr c) (cdr e2)) e2))]))
                     ;; not when the name is also read some other way
                     ;; (handed on as a value, or a local of that spelling)
                     (define heads (let count ([e body])
                                     (cond [(not (pair? e)) 0]
                                           [(eq? (car e) 'quote) 0]
                                           [else (+ (if (eq? (car e) name) 1 0)
                                                    (let loop ([x e]) (if (pair? x) (+ (count (car x)) (loop (cdr x))) 0)))])))
                     (define reads (length (filter (lambda (x) (eq? x name)) (flatten-symbols body))))
                     `(define (,(cdr c) ,@(copy ps)) ,@(if (= heads reads) (map self body) (copy body)))))]
            [_ (list (point f))])))]))
  (match prog
    [`(begin ,forms ...)
     (let loop ([forms forms] [n 0])
       (let ([next (and (< n 12) (step forms))])
         (cond [next (loop next (+ n 1))]
               [else (note-copy-groups! forms origin) (cons 'begin forms)])))]
    [_ (set! copy-groups '()) (set! copy-functions '()) prog]))

(module+ test
  (require rackunit)
  ;; an operator handed on is a lambda; a variable under its name is not
  (check-match (operator-values '(begin (define (f v n) (fold + 0 v n)) (define (g) (each abs))))
               `(begin (define (f v n) (fold (lambda (,a ,b) (+ ,a ,b)) 0 v n)) (define (g) (each (lambda (,c) (abs ,c))))))
  (check-match (operator-values '(define (f max) (let* ((a (g max)) (min 1) (b (g min))) (do ((abs 0 (+ abs 1))) ((g abs)) (g max exp)))))
               `(define (f max) (let* ((a (g max)) (min 1) (b (g min))) (do ((abs 0 (+ abs 1))) ((g abs)) (g max (lambda (,c) (exp ,c)))))))
  (let ([p '(begin (define max 3) (define (f) (define min 1) (g max min)))]) (check-equal? (operator-values p) p))
  ;; functions a letrec binds are definitions at the head of its body
  (check-equal? (rewrite-named-let '(letrec ((even (lambda (n) (if (= n 0) 1 (odd (- n 1))))) (odd (lambda (n) (if (= n 0) 0 (even (- n 1)))))) (+ (even k) 1)))
                '(let () (define (even n) (if (= n 0) 1 (odd (- n 1)))) (define (odd n) (if (= n 0) 0 (even (- n 1)))) (+ (even k) 1)))
  ;; rows that start empty have no constant length
  (check-equal? (operator-values '(define (f n) (make-vector n (make-vector 0 1.5)))) '(define (f n) (make-vector n (make-vector (+ 0 0) 1.5))))
  ;; a row's name that is given other rows of its place is an index, unless one
  ;; of those rows is replaced; another one does not matter
  (define (index-of-row? j . body)
    (define p `(define (f m i v) (let ((r (vector-ref m 0))) (set! r (vector-ref m ,j)) ,@body (vector-set! r 0 1.0))))
    (define q (index-repointed-rows p))
    (unless (equal? q p)
      (check-match q `(define (f m i v) (let ((,k 0)) (set! ,k ,(== j)) ,(== (car (append body '(#f)))) ... (vector-set! (vector-ref m ,k) 0 1.0)))))
    (not (equal? q p)))
  (check-true (index-of-row? 'i))
  (check-true (index-of-row? 2 '(vector-set! m 1 v)))
  (check-false (index-of-row? 2 '(vector-set! m 2 v)))
  (check-false (index-of-row? 2 '(vector-set! m 0 v)))
  (check-false (index-of-row? 'i '(vector-set! m 1 v)))
  ;; one shape: nothing is copied
  (let ([p '(begin (define (sum v n) (vector-ref v 0))
                   (define (main) (+ (sum (vector 1 2 3) 3) (sum (vector 4 5) 2))))])
    (check-equal? (one-function-per-vector-shape p) p))
  ;; integers and reals: a copy for the second shape
  (check-equal?
   (one-function-per-vector-shape
    '(begin (define (sum v n) (vector-ref v 0))
            (define (main) (+ (sum (vector 1 2 3) 3) (sum (vector 0.5 1.5) 2)))))
   '(begin (define (sum v n) (vector-ref v 0))
           (define (sum_2 v n) (vector-ref v 0))
           (define (main) (+ (sum (vector 1 2 3) 3) (sum_2 (vector 0.5 1.5) 2)))))
  ;; the copy calls the copy of what it calls, and itself
  (check-equal?
   (one-function-per-vector-shape
    '(begin (define (get v i) (vector-ref v i))
            (define (sumr v i n) (if (= i n) 0 (+ (get v i) (sumr v (+ i 1) n))))
            (define (main) (+ (sumr (vector 1 2 3) 0 3) (sumr (vector 0.5 1.5) 0 2)))))
   '(begin (define (get v i) (vector-ref v i))
           (define (get_2 v i) (vector-ref v i))
           (define (sumr v i n) (if (= i n) 0 (+ (get v i) (sumr v (+ i 1) n))))
           (define (sumr_2 v i n) (if (= i n) 0 (+ (get_2 v i) (sumr_2 v (+ i 1) n))))
           (define (main) (+ (sumr (vector 1 2 3) 0 3) (sumr_2 (vector 0.5 1.5) 0 2)))))
  ;; a name already taken is passed over
  (check-equal?
   (one-function-per-vector-shape
    '(begin (define (f v) (vector-ref v 0))
            (define (f_2 x) x)
            (define (main) (+ (f (vector 1 2)) (f (vector (vector 1 2))) (f_2 1)))))
   '(begin (define (f v) (vector-ref v 0))
           (define (f_3 v) (vector-ref v 0))
           (define (f_2 x) x)
           (define (main) (+ (f (vector 1 2)) (f_3 (vector (vector 1 2))) (f_2 1)))))
  ;; the parameters of a function nothing calls: what each call's
  ;; arguments are is read from the body of the function called (idx
  ;; follows itmp, an index; y follows tmp, written with a real)
  (check-equal?
   (one-function-per-vector-shape
    '(begin (define (copy! dst src n) (vector-set! dst 0 (vector-ref src 0)))
            (define (kern y idx tmp itmp n)
              (copy! itmp idx n)
              (copy! tmp y n)
              (vector-set! tmp 0 (* 0.5 (vector-ref y (vector-ref itmp 0)))))))
   '(begin (define (copy! dst src n) (vector-set! dst 0 (vector-ref src 0)))
           (define (copy!_2 dst src n) (vector-set! dst 0 (vector-ref src 0)))
           (define (kern y idx tmp itmp n)
             (copy! itmp idx n)
             (copy!_2 tmp y n)
             (vector-set! tmp 0 (* 0.5 (vector-ref y (vector-ref itmp 0)))))))
  ;; a number of another type beside the vector stays with its own call
  (check-equal?
   (one-function-per-vector-shape
    '(begin (define (add! v k) (vector-set! v 0 (+ k (vector-ref v 0))))
            (define (main) (let ((t (vector 1 2)) (u (vector 0.5 1.5)))
                             (add! t 1) (add! u 0.5) (vector-ref u (vector-ref t 0))))))
   '(begin (define (add! v k) (vector-set! v 0 (+ k (vector-ref v 0))))
           (define (add!_2 v k) (vector-set! v 0 (+ k (vector-ref v 0))))
           (define (main) (let ((t (vector 1 2)) (u (vector 0.5 1.5)))
                            (add! t 1) (add!_2 u 0.5) (vector-ref u (vector-ref t 0))))))
  ;; the names for the values of cases are counted in each form of the top level
  (check-equal? (rewrite-named-let '(begin (define (f x) (case (h x) ((1) 2) (else 3))) (define (g x) (case (h x) ((4 5) 2) (else 6)))))
                '(begin (define (f x) (let ((scm2cpp-case-key1 (h x))) (cond ((= scm2cpp-case-key1 1) 2) (else 3))))
                        (define (g x) (let ((scm2cpp-case-key1 (h x))) (cond ((or (= scm2cpp-case-key1 4) (= scm2cpp-case-key1 5)) 2) (else 6)))))))
