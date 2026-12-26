#lang racket
;;;; What C++ would read differently.
;;;;
;;;; Source-to-source passes over the expanded program, run before
;;;; anything else looks at it: each writes a form whose meaning C++
;;;; would change as Scheme that means the same in both, and leaves a
;;;; program alone unless it has the form in question.  same-in-cxx is
;;;; all of them in order:
;;;;
;;;;   own-functions-apart     a function under a builtin's name, (define (max a b) ..)
;;;;   fold-big-constants      constant arithmetic beyond 32 bits
;;;;   fractions-to-doubles    an exact fraction, 1/3: a division of ints
;;;;   one-name-per-global     a second name for a top-level vector: a copy
;;;;   top-level-in-order      a definition after a statement of the top
;;;;                           level, a main that the program calls
;;;;   dynamic-when-resized    a constant-length vector assigned another length
;;;;   rows-from-the-start     a vector of numbers given rows later
;;;;   returned-parameters     a function handing back its own argument
;;;;   check-written-results   what is left of that, and a vector assigned
;;;;                           to a second name and written: an error
;;;;   names-by-let            a name for a vector that is there already
;;;;   keep-replaced-vectors   ... where a function called puts another one
;;;;   check-assigned-parameters  a vector parameter that is assigned: an error
;;;;   value-or                (or A B) used for its value
;;;;   do-results              several result expressions of a do
;;;;   order-arguments         arguments whose effects touch one another
;;;;   distinct-names          names C++ would spell alike
;;;;   locals-off-globals      a local in a lambda spelled like a global
;;;;   globals-first           a global defined after its reader
;;;;
;;;; and note-big-elements marks the vectors that hold integers beyond
;;;; 32 bits.  They run between resolve-scopes and unresolve-scopes
;;;; (scope.scm): a name is one variable there, so a table kept by name
;;;; is kept by binding.
;;[ja] C++ では意味が変わる書き方を、翻訳の前に同じ意味の Scheme へ直す。
;;[ja] 該当する形がなければプログラムはそのまま。same-in-cxx が全部を順に行う。
;;[ja] 処理は resolve-scopes と unresolve-scopes(scope.scm)のあいだで動くので、
;;[ja] 名前はそのまま 1 つの変数を指す。

(require "scope.scm")
(require "schlep-name.scm")	; schlep-symbol-str: a name as C++ spells it
(require "custom-binding.scm")	; binding-op?: a call into a user's binding
(require (only-in "alpha-conv.scm" scheme-primitive? translated-primitive?))

(provide same-in-cxx note-big-elements
         ;; the passes one by one, for tests
         own-functions-apart fold-big-constants fractions-to-doubles one-name-per-global top-level-in-order dynamic-when-resized rows-from-the-start returned-parameters names-by-let keep-replaced-vectors check-assigned-parameters check-written-results value-or do-results
         order-arguments distinct-names locals-off-globals globals-first
         ;; small readers of forms the translator shares
         vref-root vref-depth fresh-vector? sexp-has? flatten-symbols param-names names-bound-in
         walk-forms map-subexprs program-forms with-forms with-names value-tails vector-variables vector-operators
         list-operators made-list? table-operators made-table?
         vector-flow flow-flows written?)

;; (vector-set! (vector-ref m i) j x) writes m: the root of the chain,
;; and how many levels down
;;[ja] vector-ref の連なりの根と深さ。
(define (vref-root x)
  (match x [(or `(vector-ref ,y ,_) `(scm2cpp-unbox ,y)) (vref-root y)] [_ x]))	; a box goes by its name
(define (vref-depth x)
  (match x [`(vector-ref ,y ,_) (+ 1 (vref-depth y))] [_ 0]))
;; a vector made on the spot
(define (fresh-vector? v)
  (match v [`(,(or 'vector 'make-vector 'vector-copy) ,_ ...) #t] [_ #f]))
(define (sexp-has? e names)
  (cond [(symbol? e) (and (memq e names) #t)]
        [(pair? e) (or (sexp-has? (car e) names) (sexp-has? (cdr e) names))]
        [else #f]))
;; every symbol of E, in order, once per occurrence
(define (flatten-symbols e)
  (cond [(symbol? e) (list e)]
        [(pair? e) (append (flatten-symbols (car e)) (flatten-symbols (cdr e)))]
        [else '()]))
;; the names of a parameter list, a rest parameter included
(define (param-names ps)
  (cond [(symbol? ps) (list ps)]
        [(pair? ps) (cons (car ps) (param-names (cdr ps)))]
        [else '()]))


;; F over the subexpressions of E that are evaluated, binding names and
;; quoted data left as they are.
(define (map-subexprs f e)
  (define (fs es) (map (lambda (x) (f x)) es))
  (define (binds bs) (map (lambda (b) (if (pair? b) (cons (car b) (fs (cdr b))) b)) bs))
  (match e
    [(list* 'quote _) e]
    [(list* 'quasiquote _) e]
    [(list* (and h (or 'lambda 'define)) ps (? list? body)) (list* h ps (fs body))]
    [(list* 'let (? symbol? n) (? list? bs) (? list? body)) (list* 'let n (binds bs) (fs body))]
    [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) (? list? body))
     (list* h (binds bs) (fs body))]
    [(list* 'do (? list? bs) (? list? test) (? list? body)) (list* 'do (binds bs) (fs test) (fs body))]
    [(list* 'cond (? list? cs))
     (cons 'cond (map (lambda (c) (if (list? c) (map (lambda (x) (if (memq x '(else =>)) x (f x))) c) c)) cs))]
    [(list* 'case x (? list? cs))
     (list* 'case (f x) (map (lambda (c) (if (list? c) (cons (car c) (map (lambda (y) (if (eq? y '=>) y (f y))) (cdr c))) c)) cs))]
    [(cons (? symbol? h) (? list? args)) (cons h (fs args))]
    [(? list?) (fs e)]
    [_ e]))
(define (program-forms prog) (match prog [(list 'begin fs ...) fs] [_ (list prog)]))
(define (with-forms prog fs) (match prog [(list* 'begin _) (cons 'begin fs)] [_ (if (= 1 (length fs)) (car fs) (cons 'begin fs))]))
;; the functions of the program: name -> (params . body)
(define (program-functions forms)
  (define defs (make-hasheq))
  (for ([f forms])
    (match f
      [(list* 'define (cons (? symbol? n) (? list? ps)) (? pair? body))
       #:when (andmap symbol? ps)
       (hash-set! defs n (cons ps body))]
      [_ (void)]))
  defs)
(define (all-symbols e)
  (let ([h (make-hasheq)])
    (let walk ([e e]) (cond [(symbol? e) (hash-set! h e #t)] [(pair? e) (walk (car e)) (walk (cdr e))]))
    h))
;; every name bound anywhere in E, E's own define included
(define (names-bound-in e)
  (define acc '())
  (define (add! x) (when (symbol? x) (set! acc (cons x acc))))
  (define (params! ps) (cond [(pair? ps) (add! (car ps)) (params! (cdr ps))] [else (add! ps)]))
  (define (binds! bs) (for ([b bs]) (when (pair? b) (add! (car b)))))
  (let walk ([e e])
    (match e
      [(list* 'define ps _) (params! ps)]
      [(list* 'lambda ps _) (params! ps)]
      [(list* 'let (? symbol? n) (? list? bs) _) (add! n) (binds! bs)]
      [(list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _) (binds! bs)]
      [_ (void)])
    (map-subexprs (lambda (x) (walk x) x) e)
    (void))
  (remove-duplicates (reverse acc)))

;; E with other symbols: where (NEW X) is a symbol it stands for X.
;; Quoted data and the data of a case stay.
;;[ja] 名前を付け替えた式。(new x) がシンボルなら x の代わりにそれを書く。引用データはそのまま。
(define (with-names new e)
  (let walk ([e e])
    (match e
      [(? symbol?) (or (new e) e)]
      [(list* 'quote _) e]
      [(list* 'case x (? list? cs))
       (list* 'case (walk x) (map (lambda (c) (if (pair? c) (cons (car c) (walk (cdr c))) c)) cs))]
      [(cons a b) (cons (walk a) (walk b))]
      [_ e])))
;; PROG with every variable (WHICH X) picks under the spelling (AS X),
;; or that with a number where C++ would read it as another name of the
;; program.
(define (respelled prog which as)
  (define used (make-hash))
  (for ([x (hash-keys (all-symbols prog))]) (hash-set! used (schlep-symbol-str (scope-spelling x)) #t))
  (define names (make-hasheq))
  (define (new x)
    (and (which x)
	 (hash-ref! names x
		    (lambda ()
		      (define base (as x))
		      (let loop ([k 2] [s base])
			(cond [(hash-ref used s #f) (loop (+ k 1) (format "~a_~a" base k))]
			      [else (hash-set! used s #t) (scope-respell x s)]))))))
  (with-names new prog))

;; A function of the program's under the name of a builtin,
;;   (define (max a b) (- a b)),
;; top-level, local or a parameter, is what (max x y) means there; but
;; every later stage reads the builtin, and gave its value without a
;; word.  A local that is called, and a function that is called or handed
;; on, goes by another name, max_scm.
;;[ja] 組み込みと同じ名前の関数をプログラムが定義したとき(大域、局所、仮引数)、呼び出しはその関数を
;;[ja] 指すのに、以降の段階はどれも組み込みと読み、黙って組み込みの値を出していた。呼ばれる名前と
;;[ja] 値として渡される大域関数を max_scm のように改める。
(define (own-functions-apart prog)
  (define apart (make-hasheq))		; the symbol -> #t
  (define (look! x)
    (when (symbol? x)
      (let ([name (scope-spelling x)])
	(when (if (scope-local? x) (scheme-primitive? name) (and (scope-global x) (translated-primitive? name)))
	  (hash-set! apart x #t)))))
  (let walk ([e prog])
    (match e
      [(? symbol?) (when (or (eq? (scope-global e) 'function) (scope-function-params e)) (look! e))]
      [(cons h _) (look! h)]
      [_ (void)])
    (map-subexprs (lambda (x) (walk x) x) e)
    (void))
  (respelled prog (lambda (x) (hash-ref apart x #f)) (lambda (x) (format "~a_scm" (schlep-symbol-str (scope-spelling x))))))

;; Constant arithmetic that leaves 32 bits is done here: two literals are
;; ints to C++, and their product wrapped.
;;[ja] 32 ビットに収まらない定数どうしの計算はここで済ませる。
(define (int32? n) (<= -2147483648 n 2147483647))
(define (fold-big-constants e)
  (let ([e (map-subexprs fold-big-constants e)])
    (match e
      [(list (and op (or '+ '- '*)) (? exact-integer? a) (? exact-integer? b) ...)
       (let* ([f (case op [(+) +] [(-) -] [else *])]
	      [partial (let loop ([x a] [ys b] [acc '()])
			 (if (null? ys) acc (let ([y (f x (car ys))]) (loop y (cdr ys) (cons y acc)))))])
	 (if (andmap int32? partial) e (apply f a b)))]
      [_ e])))

;; An exact fraction is a double divided: C++ reads 1/3 as a division of
;; ints, 0.  C++ has no exact fractions, so what is computed with one is a
;; double here, as the quotient of two integers is.  A number quoted, '5,
;; is the number.
;;[ja] 正確な分数 1/3 は (/ 1.0 3) と書く。C++ では 1/3 が整数の割り算で 0 になる。
;;[ja] 引用した数 '5 はその数。
(define (fractions-to-doubles e)
  (match e
    [(? number?)
     (cond [(or (not (rational? e)) (inexact? e) (integer? e)) e]
	   [(< (max (abs (numerator e)) (denominator e)) (expt 2 53)) ; both doubles exactly
	    `(/ ,(exact->inexact (numerator e)) ,(denominator e))]
	   [else (exact->inexact e)])]
    [`(quote ,(? number? n)) (fractions-to-doubles n)]
    [_ (map-subexprs fractions-to-doubles e)]))

;; what a form of the top level defines, or #f
(define (own-name f) (match f [(list* 'define (cons (? symbol? n) _) _) n] [(list* 'define (? symbol? n) _) n] [_ #f]))
;; the names some set! of E assigns
(define (assigned-names e)
  (let ([h (make-hasheq)])
    (let walk ([e e])
      (match e [(list 'set! (? symbol? x) _) (hash-set! h x #t)] [(list* 'quote _) (void)] [_ (void)])
      (when (pair? e) (walk (car e)) (walk (cdr e))))
    h))
;; E with X written as V, quoted data left
(define (put-for x v e)
  (let walk ([e e])
    (cond [(eq? e x) v]
	  [(and (pair? e) (eq? (car e) 'quote)) e]
	  [(pair? e) (cons (walk (car e)) (walk (cdr e)))]
	  [else e])))

;; A second name for a top-level vector, (define w v), or for a row of
;; one, (define r (vector-ref m 1)), is that vector, where a C++ global
;; would be a copy of it: the program is written with the first name.
;; Not where one of the two is assigned, and a row only where r is seen
;; to be a vector and m keeps its rows, being indexed and nothing else.
;;[ja] 大域ベクタの別名 (define w v) や行の別名 (define r (vector-ref m 1)) は、C++ の大域変数
;;[ja] では写しになるので、元の名前で書く。どちらかが代入されるとき、m の行が入れ替わり
;;[ja] うるときは対象にしない。
(define (one-name-per-global prog)
  (define assigned (assigned-names prog))
  (define (steady? x) (not (hash-ref assigned x #f)))
  (define (uses e x)			; how X is used: at, slot (a slot set), whole
    (let walk ([e e])
      (match e
	[(? symbol?) (if (eq? e x) '(whole) '())]
	[(list 'quote _) '()]
	[(list 'define (== x) v) (walk v)]
	[(list (or 'vector-ref 'vector-length) (== x) es ...) (cons 'at (append-map walk es))]
	[(list 'vector-set! (== x) es ...) (cons 'slot (append-map walk es))]
	[(cons a b) (let args ([us (walk a)] [b b]) (if (pair? b) (args (append us (walk (car b))) (cdr b)) (append us (walk b))))]
	[_ '()])))
  (let loop ([fs (program-forms prog)] [seen '()] [variables '()])
    (match fs
      ['() (if (= (length seen) (length (program-forms prog))) prog (with-forms prog (reverse seen)))]
      [(cons (and f `(define ,(? symbol? w) ,v)) more)
       (define others (append seen more))
       (define second?
	 (and (steady? w)
	      (match v
		[(? symbol?) (and (memq v variables) (steady? v))]
		[`(vector-ref ,(? symbol? m) ,(? exact-integer?))
		 (and (memq m variables) (steady? m)
		      (pair? (remq* '(whole) (uses others w)))
		      (andmap (lambda (u) (eq? u 'at)) (uses others m)))]
		[_ #f])))
       (if second?
	   (loop (put-for w v more) (put-for w v seen) variables)
	   (loop more (cons f seen) (cons w variables)))]
      [(cons f more) (loop more (cons f seen) variables)])))

;; C++ gives the globals their values, then runs main, and the statements
;; of the top level are put in main (extract-main, alpha-conv.scm).  A
;; definition after such a statement takes the statements since the last
;; one with it, unless its value is made of constants:
;;   (set! x 5) (define y (+ x 1))
;; is
;;   (define (y-value) (set! x 5) (+ x 1)) (define y (y-value))
;; main is C++'s own, to be called by nobody: a program that calls its
;; main in another way than by one (main) after the definitions gets it
;; under the name main-program.  And (define f (lambda ..)) is a function.
;;[ja] C++ は大域変数の値を決めてから main を動かし、トップレベルの文は main に入る。文より後の
;;[ja] 定義は、値が定数だけで決まらなければ、そこまでの文を値の計算に含める。main は C++ が呼ぶ
;;[ja] ものなので、プログラムが別の形で呼ぶときは main-program という関数にする。
(define (top-level-in-order prog)
  (define assigned (assigned-names prog))
  (define forms
    (map (lambda (f)
	   (match f
	     [`(define ,(? symbol? n) (lambda ,ps ,body ..1)) #:when (not (hash-ref assigned n #f)) `(define (,n . ,ps) ,@body)]
	     [_ f]))
	 (program-forms prog)))
  (define tops (filter-map own-name forms))
  (define used (all-symbols prog))
  (define (fresh base)
    (let ([s (string->symbol base)])
      (cond [(hash-ref used s #f) (fresh (string-append base "-2"))]
	    [else (hash-set! used s #t) s])))
  (define constants (make-hasheq))	; the globals that are one number from the start on
  (define (constant? v)
    (match v
      [(? symbol?) (hash-ref constants v #f)]
      [(list 'quote _) #t]
      [(list (and op (or '+ '- '* '/ 'sqrt 'exp 'log 'abs 'max 'min 'quotient 'remainder 'modulo 'expt)) es ...)
       (and (not (memq op tops)) (andmap constant? es))]
      [_ (not (pair? v))]))
  (define (early? v)			; the same value before the statements as after them?
    (match v
      [(list* (or 'lambda 'delay 'make-promise) _) #t]
      [(list (or 'vector 'make-vector 'list 'make-list 'make-hash) es ...) (andmap early? es)]
      [_ (constant? v)]))
  (define (definition? f) (and (pair? f) (memq (car f) '(define define-values define-record-type quote)) #t)) ; quote: a mark, '(int64-elements v)
  ;; a statement inside an expression is a C++ lambda, which has nothing
  ;; to capture outside a function
  (define (statement-in? v)
    (match v
      [(list* 'begin _) #t]
      [(list* (or 'quote 'lambda 'delay 'make-promise) _) #f]
      [(list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _)
       (ormap (lambda (b) (and (list? b) (>= (length b) 2) (statement-in? (cadr b)))) bs)]
      [(list es ...) (ormap statement-in? es)]
      [_ #f]))
  (define-values (definitions statements)
    (let loop ([fs forms] [defs '()] [waiting '()])
      (match fs
	['() (values (reverse defs) (reverse waiting))]
	[(cons `(define ,(? symbol? x) (begin ,ss ..1 ,v)) more)
	 (loop (cons `(define ,x ,v) more) defs (append (reverse ss) waiting))]
	[(cons (and f `(define ,(? symbol? x) ,v)) more)
	 (when (and (constant? v) (not (hash-ref assigned x #f))) (hash-set! constants x #t))
	 (if (or (early? v) (and (null? waiting) (not (statement-in? v))))
	     (loop more (cons f defs) waiting)
	     (let ([first (fresh (format "~a-value" x))])
	       (loop more (list* `(define ,x (,first)) `(define (,first) ,@(reverse waiting) ,v) defs) '())))]
	[(cons (? definition? f) more) (loop more (cons f defs) waiting)]
	[(cons f more) (loop more defs (cons f waiting))])))
  ;; the calls of main: one, by the last statements, is C++'s
  (define (mentions e) (cond [(eq? e 'main) 1] [(pair? e) (if (eq? (car e) 'quote) 0 (+ (mentions (car e)) (mentions (cdr e))))] [else 0]))
  (define own? (and (memq 'main tops) #t))
  (define again? (and own? (> (- (mentions definitions) 1) 0)))
  (define twice? (and own? (> (mentions statements) (if (member '(main) statements) 1 0))))
  (define ordered
    (cond [(or again? twice?)
	   (let ([other (fresh "main-program")])
	     (append (put-for 'main other definitions)
		     (put-for 'main other statements)
		     (if (member '(main) forms) '() (list (list other)))))]
	  [else (append definitions statements)]))
  (cond [(equal? ordered (program-forms prog)) prog]
	;; nothing moved but statements among the definitions: as it was
	[else (with-forms prog (if (and (null? statements) (or again? twice?) (member '(main) forms)) (append ordered (list '(define (main) 0))) ordered))]))

;; The names of the vectors an integer literal beyond 32 bits is put
;; into, and of the parameters they are passed to: their elements are
;; 64-bit ones.
;;[ja] 32 ビットに収まらない整数定数を入れるベクタ(と、それを渡す先の
;;[ja] 仮引数)の名前。要素を 64 ビットにする。
;; Returns the program and the new names of the vectors.
(define (note-big-elements prog)
  (define new-names '())
  (let ([p (unresolve-scopes (big-elements (resolve-scopes prog) (lambda (ns) (set! new-names ns))))])
    (values p new-names)))
(define (big-elements prog names!)
  (define (big? x) (and (exact-integer? x) (not (int32? x))))
  (define (big-init? v)
    (match v
      [(list 'vector es ...) (ormap big? es)]
      [(list 'make-vector _ x) (or (big? x) (big-init? x))]
      [_ #f]))
  (define forms (program-forms prog))
  (define names (make-hasheq))		; the variables, each a binding of its own
  (define params (make-hasheq))
  (define changed #f)
  (define (noted? k) (hash-ref names k #f))
  (define (note! k) (when (symbol? k) (unless (noted? k) (hash-set! names k #t) (set! changed #t))))
  (define (bound! x v)			; X is V's vector, or that of one of V's arms
    (for ([t (value-tails (list v))])
      (cond [(symbol? t) (cond [(noted? t) (note! x)] [(noted? x) (note! t)])]
	    [(big-init? t) (note! x)])))
  (define (scan e)
    (match e
      [(list 'define (? symbol? x) v) (when (big-init? v) (note! x))]
      [(list* (or 'let 'let* 'letrec 'do) (? list? bs) _)
       (for* ([b bs] #:when (and (pair? b) (symbol? (car b)) (list? b)) [v (cdr b)]) (bound! (car b) v))]
      [(list* 'let (? symbol? loop) (list (list (? symbol? xs) vs) ...) _)
       (hash-set! params loop xs)
       (for ([x xs] [v vs]) (bound! x v))]
      [(list 'vector-set! v _ x)
       (when (and (big? x) (symbol? (vref-root v))) (note! (vref-root v)))]
      [(list* (? symbol? g) args)
       (let ([ps (hash-ref params g #f)])
	 (when (and ps (list? args) (= (length ps) (length args)))
	   (for ([p ps] [a args]) (bound! p a))))]
      [_ (void)])
    (map-subexprs (lambda (x) (scan x) x) e)
    (void))
  (for ([f forms])
    (match f [(list* 'define (cons n (? list? ps)) _) (hash-set! params n ps)] [_ (void)]))
  (let loop () (set! changed #f) (for-each scan forms) (when changed (loop)))
  (cond
    [(zero? (hash-count names)) prog]
    [else
     ;; the mark is by spelling: each variable gets one no other name has
     (define taken (make-hash))
     (for ([s (hash-keys (all-symbols prog))]) (hash-set! taken (symbol->string s) #t))
     (define (own-name x)
       (let loop ([k 1])
	 (let ([s (format "~a_i64~a" x (if (= k 1) "" k))])
	   (if (hash-ref taken s #f) (loop (+ k 1)) (begin (hash-set! taken s #t) (string->symbol s))))))
     (define (order x)			; the globals first, then as the bindings come
       (let ([b (scope-binding x)])
	 (list (if (scope-local? x) 1 0) (if b (binding-seq b) 0) (symbol->string x))))
     (define al
       (for/list ([x (sort (hash-keys names)
			   (lambda (a b)
			     (let loop ([a (order a)] [b (order b)])
			       (cond [(null? a) #f]
				     [(equal? (car a) (car b)) (loop (cdr a) (cdr b))]
				     [(string? (car a)) (string<? (car a) (car b))]
				     [else (< (car a) (car b))]))))])
	 (cons x (own-name x))))
     (names! (map cdr al))
     (with-names (lambda (x) (cond [(assq x al) => cdr] [else #f])) prog)]))

;; the expressions a body's value comes from; #f: none to name
;;[ja] 本体の値になりうる式の一覧(名前で言えないものは #f)。
(define (value-tails body)
  (let t ([e (last body)])
	(match e
	  [(list 'if _ a b) (append (t a) (t b))]
	  [(list* 'cond cs)
	   (if (and (list? cs) (pair? cs)
		    (andmap (lambda (c) (and (list? c) (pair? c) (pair? (cdr c)) (not (memq '=> c)))) cs)
		    (eq? (car (last cs)) 'else))
	       (append-map (lambda (c) (t (last c))) cs)
	       (list #f))]
	  [(list* 'begin (? pair? b)) #:when (list? b) (t (last b))]
	  [(list* 'let (? symbol? _) (? list? _) (? pair? b)) #:when (list? b) (t (last b))]
	  [(list* (or 'let 'let* 'letrec) (? list? _) (? pair? b)) #:when (list? b) (t (last b))]
	  [(list* 'do (? list? _) (list _ rs ..1) _) (t (last rs))]
	  [(list* (or 'when 'unless 'case 'set! 'vector-set! 'display 'newline) _) (list #f)]
	  [_ (list e)])))

;; A function that gives back one of its parameters gives back that
;; very vector in Scheme; a C++ function returns a copy, and a write to
;; what it returned was lost.  Two kinds are rewritten at their calls,
;; after which the names involved are aliases the rest of the translator
;; knows (references, mutation summaries, the parallel-loop test):
;;   - an accessor, whose body is a parameter or a row of one,
;;       (define (row m i) (vector-ref m i))
;;     is replaced by that expression: (row m 1) -> (vector-ref m 1);
;;   - a function that works on a parameter and then returns it,
;;       (define (fill! v x) (do ..) v)
;;     returns 0 instead, and a call whose value is used names the
;;     argument: (let ((w (fill! v x))) ..) -> (fill! v x) (let ((w v)) ..).
;; Only where vectors are involved, as far as the names tell; the
;; rewriting is the same program for any value.
;;[ja] 引数をそのまま返す関数。Scheme では同じベクタだが、C++ の関数は写しを返す。
;;[ja] 引数(やその行)を返すだけの関数は呼び出しをその式に置き換え、処理のあとで
;;[ja] 引数を返す関数は 0 を返すようにして、値を使う呼び出しでは引数の名前を使う。
(define (returned-parameters prog)
  (let loop ([p prog] [k 6])
    (let ([q (name-returned-vectors p)])
      (if (or (equal? p q) (= k 0)) q (loop q (- k 1))))))

;; What one round knows of the program's functions:
;;   defs       name -> (params . body)
;;   accessors  name -> (params . path), the calls to be read in place
;;   places     name -> (param . K) or (global . G), the vector handed back
;;   called     those of PLACES that a call was rewritten for
(struct returns (defs accessors places called))

(define (name-returned-vectors prog)    ; one round
  (define forms (program-forms prog))
  (define defs (program-functions forms))
  (define vectors (vector-variables forms defs))
  (define accessors (accessors-of-vectors forms defs vectors))
  (define places (returned-places forms defs vectors))
  (define called (make-hasheq))
  (define R (returns defs accessors places called))
  ;; a first pass finds the functions that are called at all: one never
  ;; called is an entry point, and keeps what it returns
  (for ([f forms]) (by-name R f #f))
  (for ([f (hash-keys places)]) (unless (hash-ref called f #f) (hash-remove! places f)))
  (if (and (zero? (hash-count places)) (zero? (hash-count accessors)))
      prog
      (with-forms prog
        (for/list ([f forms])
          (match (by-name R f #f)
            [(list* 'define (cons (? symbol? n) ps) body)
             #:when (hash-ref places n #f)
             `(define (,n . ,ps)
                ,@(zero-tails body (match (hash-ref places n)
                                     [(cons 'param k) (list-ref ps k)]
                                     [(cons 'global g) g])))]
            [g g])))))

;; The variables that hold vectors, as far as the forms around them
;; tell: name -> #t.  It only decides whether to rewrite.  An expression
;; is as good as any it may come from: (vector-set! (if c a b) i x) says
;; that a and b are vectors.
(define vector-operators '(vector-ref vector-set! vector-length vector-fill! vector-copy))
;; (or lists, by their OPERATORS and what makes one)
(define (vector-variables forms defs [operators vector-operators] [fresh? fresh-vector?])
  (define vectors (make-hasheq))
  (define (v? x) (and (symbol? x) (hash-ref vectors x #f)))
  (define (v! x) (when (symbol? x) (hash-set! vectors x #t)))
  (define (tails e) (if (pair? e) (value-tails (list e)) (list e)))
  (define (bound-to! x v)               ; X is bound or set to V's value
    (for ([v (tails v)])
      (cond [(fresh? v) (v! x)]
            [(symbol? v) (cond [(v? v) (v! x)] [(v? x) (v! v)])])))
  (define (scan e)
    (match e
      [(list* 'quote _) (void)]
      [(list* (? (lambda (h) (memq h operators)) _) x _) (for-each v! (tails x))]
      [(list (or 'define 'set!) (? symbol? x) v) (bound-to! x v)]
      [(or (list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _)
           (list* 'let (? symbol? _) (? list? bs) _))
       (for ([b bs]) (match b [(list* (? symbol? x) v _) (bound-to! x v)] [_ (void)]))]
      [(list* (? symbol? g) (? list? args))
       (let ([d (hash-ref defs g #f)])
         (when (and d (= (length (car d)) (length args)))
           (for ([p (car d)] [a args]) (when (symbol? p) (bound-to! p a)))))]
      [_ (void)])
    (when (and (pair? e) (not (eq? (car e) 'quote))) (scan (car e)) (scan (cdr e))))
  (let loop ()
    (define n (hash-count vectors))
    (scan forms)
    (unless (= n (hash-count vectors)) (loop)))
  vectors)

;; An accessor's body is a path: a parameter or a top-level variable, or
;; a row of one.
(define index-operators '(+ - * quotient remainder modulo min max))
(define (global-var? x) (and (symbol? x) (eq? (scope-global x) 'global)))
(define (path? e ps)
  (define (index? i)
    (match i
      [(? exact-integer?) #t]
      [(? symbol?) (or (and (memq i ps) #t) (global-var? i))]
      [(list (? (lambda (o) (memq o index-operators)) _) xs ...) (andmap index? xs)]
      [_ #f]))
  (match e
    [(? symbol?) (or (and (memq e ps) #t) (global-var? e))]
    [(list 'vector-ref p i) (and (path? p ps) (index? i))]
    [_ #f]))
(define (accessor f defs)               ; (params . path) or #f
  (match (hash-ref defs f #f)
    [(list ps body)
     #:when (and (not (ormap (lambda (p) (memq p (cons 'vector-ref index-operators))) ps)) (path? body ps))
     (cons ps body)]
    [_ #f]))
;; the accessors that some call reads a vector by
(define (accessors-of-vectors forms defs vectors)
  (define found (make-hasheq))
  (define (v? x) (and (symbol? x) (hash-ref vectors x #f)))
  (define (call? e) (and (pair? e) (symbol? (car e)) (accessor (car e) defs) #t))
  (define (found! f) (hash-set! found f (accessor f defs)))
  (for ([(f d) defs])
    (when (accessor f defs)
      (let ([root (vref-root (cadr d))])
        (when (and (v? root) (or (symbol? (cadr d)) (global-var? root))) (found! f)))))
  (let walk ([e forms])
    (match e
      [(list* 'quote _) (void)]
      [(list* (? (lambda (h) (memq h vector-operators)) _) (? call? c) _) (found! (car c))]
      [(list (? symbol? x) (? call? c)) #:when (v? x) (found! (car c))]
      [(list 'define (? symbol? x) (? call? c)) #:when (v? x) (found! (car c))]
      [(list 'define (cons _ _) (? call? c)) (found! (car c))]
      [_ (void)])
    (match e
      [(list* (? symbol? g) (? list? args))
       (let ([d (hash-ref defs g #f)])
         (when (and d (= (length (car d)) (length args)))
           (for ([p (car d)] [a args]) (when (and (v? p) (call? a)) (found! (car a))))))]
      [_ (void)])
    (when (and (pair? e) (not (eq? (car e) 'quote))) (walk (car e)) (walk (cdr e))))
  found)
;; the path of accessor D with ARGS for its parameters, or #f: an
;; argument that is an expression has to stand there exactly once
(define (read-in-place d args)
  (define ps (car d))
  (define path (cdr d))
  (define (occurrences p e)
    (cond [(eq? e p) 1] [(pair? e) (+ (occurrences p (car e)) (occurrences p (cdr e)))] [else 0]))
  (and (= (length ps) (length args))
       (andmap (lambda (p a) (or (symbol? a) (number? a) (= 1 (occurrences p path)))) ps args)
       (let sub ([e path])
         (cond [(symbol? e) (cond [(assq e (map cons ps args)) => cdr] [else e])]
               [(pair? e) (cons (sub (car e)) (sub (cdr e)))]
               [else e]))))

;; The functions that hand back a parameter, or a top-level vector,
;; after working on it: name -> (param . K) or (global . G).
(define (returned-places forms defs vectors)
  (define as-value (names-as-values forms))
  (define (v? x) (hash-ref vectors x #f))
  (define (place f)
    (define ps (car (hash-ref defs f)))
    (define body (cdr (hash-ref defs f)))
    (define tails (value-tails body))
    (define loops (loop-names body))
    (define (all-tails? x k)   ; every tail is X, a loop's call, or F's own call handing X on
      (andmap (lambda (t)
                (or (eq? t x)
                    (match t
                      [(list* (? symbol? h) (? list? args))
                       (or (and (memq h loops) #t)
                           (and (eq? h f) (= (length args) (length ps))
                                (or (not k) (eq? (list-ref args k) x))))]
                      [_ #f])))
              tails))
    (and (andmap values tails)
         (not (accessor f defs))
         (not (hash-ref as-value f #f))
         (or (for/or ([p ps] [k (in-naturals)])
               (and (memq p tails) (v? p) (all-tails? p k)
                    (not (memq p (names-bound-in `(begin ,@body))))
                    (not (hash-ref (assigned-names body) p #f))
                    (cons 'param k)))
             (for/or ([g tails])
               (and (global-var? g) (v? g) (all-tails? g #f) (cons 'global g))))))
  (define places (make-hasheq))
  (for ([(f _) defs]) (let ([p (place f)]) (when p (hash-set! places f p))))
  places)
;; the functions used for their value, not only called
(define (names-as-values forms)
  (define as-value (make-hasheq))
  (for ([f forms])
    (let walk ([e (match f [(list* 'define (cons _ _) b) b] [_ f])])
      (when (and (pair? e) (not (eq? (car e) 'quote)))
        (for ([x (if (list? e) (cdr e) '())]) (when (symbol? x) (hash-set! as-value x #t)))
        (let each ([e e]) (when (pair? e) (walk (car e)) (each (cdr e)))))))
  as-value)
(define (loop-names e)                  ; the named lets of E
  (cond [(or (not (pair? e)) (eq? (car e) 'quote)) '()]
        [else (append (match e [(list* 'let (? symbol? n) _) (list n)] [_ '()])
                      (loop-names (car e)) (loop-names (cdr e)))]))
;; BODY returning 0 where it returned the variable P
(define (zero-tails body p)
  (define (at-end es) (append (drop-right es 1) (list (zero (last es)))))
  (define (zero e)
    (match e
      [(list 'if c a b) `(if ,c ,(zero a) ,(zero b))]
      [(list* 'cond cs) `(cond ,@(map at-end cs))]
      [(list* 'begin b) `(begin ,@(at-end b))]
      [(list* 'let (? symbol? n) bs b) `(let ,n ,bs ,@(at-end b))]
      [(list* (and h (or 'let 'let* 'letrec)) (? list? bs) b) `(,h ,bs ,@(at-end b))]
      [(list* 'do bs (list c rs ..1) b) `(do ,bs (,c ,@(at-end rs)) ,@b)]
      [_ (if (eq? e p) 0 e)]))
  (at-end body))

;; The rewriting: E with every such call naming its vector.  STMT?: the
;; value of E is not used.
(define (by-name R e stmt?)
  (define (val x) (by-name R x #f))
  (define (seq es stmt?)
    (if (null? es)
        '()
        (append (map (lambda (x) (by-name R x #t)) (drop-right es 1)) (list (by-name R (last es) stmt?)))))
  (define (binds bs)
    (map (lambda (b) (if (and (pair? b) (pair? (cdr b))) (list* (car b) (val (cadr b)) (map val (cddr b))) b)) bs))
  (match e
    [(? atom?) e]
    [(list* (or 'quote 'quasiquote) _) e]
    [(list* 'define (cons n ps) (? list? body)) `(define (,n . ,ps) ,@(seq body #f))]
    [(list 'define (? symbol? x) v) `(define ,x ,(val v))]
    [(list* 'lambda ps (? list? body)) `(lambda ,ps ,@(seq body #f))]
    [(list* 'let (? symbol? n) (? list? bs) (? list? body)) `(let ,n ,(binds bs) ,@(seq body stmt?))]
    [(list* (and h (or 'let 'let*)) (? list? bs) (? list? body))
     (cond [(binding-by-name R h bs body) => (lambda (e) (by-name R e stmt?))]
           [else `(,h ,(binds bs) ,@(seq body stmt?))])]
    [(list* (and h (or 'letrec 'letrec*)) (? list? bs) (? list? body)) `(,h ,(binds bs) ,@(seq body stmt?))]
    [(list* 'do (? list? bs) (cons t (? list? rs)) (? list? body))
     `(do ,(binds bs) (,(val t) ,@(seq rs stmt?)) ,@(map (lambda (x) (by-name R x #t)) body))]
    [(list* 'begin (? list? es)) `(begin ,@(seq es stmt?))]
    [(list 'if c a b) `(if ,(val c) ,(by-name R a stmt?) ,(by-name R b stmt?))]
    [(list 'if c a) `(if ,(val c) ,(by-name R a stmt?))]
    [(list* (and h (or 'when 'unless)) c (? list? es)) `(,h ,(val c) ,@(seq es stmt?))]
    [(list* 'cond (? list? cs))
     `(cond ,@(map (lambda (c)
                     (cond [(not (and (list? c) (pair? c))) c]
                           [(memq '=> c) (map val c)]
                           [else (cons (if (eq? (car c) 'else) 'else (val (car c))) (seq (cdr c) stmt?))]))
                   cs))]
    [(list* 'case x (? list? cs))
     `(case ,(val x) ,@(map (lambda (c) (if (and (list? c) (pair? c)) (cons (car c) (seq (cdr c) stmt?)) c)) cs))]
    ;; a write into what such a call returns: the call, then the write
    [(list* (and op (or 'vector-set! 'vector-fill!)) (app (lambda (p) (call-in-place R p)) (cons call p)) (? list? rest))
     (hash-set! (returns-called R) (car call) #t)
     `(begin ,(by-name R call #t) ,(by-name R `(,op ,p ,@rest) stmt?))]
    [(list* (? symbol? h) (? list? args)) (call-by-name R h (map val args) stmt?)]
    [(? list?) (map val e)]
    [_ e]))

;; does the call (F ARGS ..) hand back a vector that has a name?
(define (hands-back? R f args)
  (and (hash-ref (returns-places R) f #f)
       (= (length args) (length (car (hash-ref (returns-defs R) f))))))
(define (place-of R f args)             ; the expression for that vector
  (match (hash-ref (returns-places R) f)
    [(cons 'param k) (list-ref args k)]
    [(cons 'global g) g]))
;; may the expression be written where the call stood? it has no effect
(define (pure-place? e)
  (match e
    [(? symbol?) #t]
    [(list 'vector-ref p i) (and (pure-place? p) (pure-index? i))]
    [_ #f]))
(define (pure-index? i)
  (match i
    [(or (? exact-integer?) (? symbol?)) #t]
    [(list (? (lambda (o) (memq o index-operators)) _) xs ...) (andmap pure-index? xs)]
    [_ #f]))
(define (atom? x) (not (pair? x)))

;; P is such a call, or an element of one: the pair of the call and P
;; with the vector in the call's place; else #f.
(define (call-in-place R p)
  (match p
    [(list 'vector-ref q i)
     (match (and (pure-index? i) (call-in-place R q))
       [(cons call q) (cons call `(vector-ref ,q ,i))]
       [_ #f])]
    [(list* (? symbol? f) (? list? args))
     #:when (and (hands-back? R f args) (pure-place? (place-of R f args)))
     (cons p (place-of R f args))]
    [_ #f]))

;; (H ((w (f a ..)) ..) BODY ..), H let or let*, with f handing back a:
;; the call first, then w is a.  #f where no binding is such a call.
(define (binding-by-name R h bs body)
  (define (such-a-call? b)
    (match (cadr b)
      [(list* (? symbol? f) (? list? args))
       #:when (hands-back? R f args)
       (match (hash-ref (returns-places R) f)
         [(cons 'global _) #t]
         [(cons 'param k)
          (or (pure-place? (list-ref args k))
              ;; a vector made for the call: bound first
              (and (fresh-vector? (list-ref args k))
                   (andmap atom? (list-set args k 0))
                   (not (memq (car b) args))))])]
      [_ #f]))
  (define names (filter-map (lambda (b) (and (pair? b) (car b))) bs))
  (define i
    (and (andmap (lambda (b) (and (list? b) (= (length b) 2))) bs)
         (or (eq? h 'let*) (not (sexp-has? (map cadr bs) names)))
         (index-where bs such-a-call?)))
  (and i
       (match-let ([(list w (and call (cons f args))) (list-ref bs i)]
                   [before (take bs i)]
                   [after (drop bs (+ i 1))])
         (define a (place-of R f args))
         (hash-set! (returns-called R) f #t)
         (cond
           [(pure-place? a)
            (let ([inner `(,h ((,w ,a) ,@after) ,@body)])
              (if (null? before) `(begin ,call ,inner) `(,h ,before ,call ,inner)))]
           [else
            (let ([call (cons f (list-set args (cdr (hash-ref (returns-places R) f)) w))])
              `(,h (,@before (,w ,a)) ,call ,@(if (null? after) body `((,h ,after ,@body)))))]))))

;; The call (H ARGS ..), its arguments rewritten already.  Where its value
;; is used and H hands back a vector: the call, then that vector.
(define (call-by-name R h args stmt?)
  (define place (hash-ref (returns-places R) h #f))
  (when place (hash-set! (returns-called R) h #t))
  (cond
    [(and (not stmt?) (hands-back? R h args))
     (match place
       [(cons 'global g) `(begin (,h ,@args) ,g)]
       [(cons 'param k)
        (match (list-ref args k)
          [(? symbol? a) `(begin (,h ,@args) ,a)]
          ;; the argument is such a call itself: (begin (g v) v)
          [(list 'begin ss ... (? symbol? x))
           #:when (andmap atom? (list-set args k 0))
           `(begin ,@ss (,h ,@(list-set args k x)) ,x)]
          [a (let ([t (gensym 'ret)])
               `(let ((,t ,a)) (,h ,@(list-set args k t)) ,t))])])]
    [(and (not place) (hash-ref (returns-accessors R) h #f))
     => (lambda (d) (or (read-in-place d args) (cons h args)))]
    [else (arguments-by-name R h args)]))
;; (h (begin (g v) v) ..), an argument that was such a call: the call
;; first, and h is handed the vector by name
(define (arguments-by-name R h args)
  (define (call-then-name? a)
    (match a
      [(list 'begin (list* (? symbol? gs) _) ... (? symbol? _))
       (andmap (lambda (g) (hash-ref (returns-places R) g #f)) gs)]
      [_ #f]))
  (if (and (hash-ref (returns-defs R) h #f)
           (ormap call-then-name? args)
           (andmap (lambda (a) (or (atom? a) (call-then-name? a))) args))
      `(begin ,@(append-map (lambda (a) (if (pair? a) (drop-right (cdr a) 1) '())) args)
              (,h ,@(map (lambda (a) (if (pair? a) (last a) a)) args)))
      (cons h args)))

;; A second name for a vector that is there already is bound by a let
;; that says nothing else, the form the emitter makes a reference of, and
;; a vector handed on is named where it is handed on.  A definition inside
;; a function would be a vector of its own in C++, and what a closure for
;; (begin S .. w), a let or a loop gives back is a copy:
;;   (define a w) B ..               ->  (let ((a w)) B ..)
;;   (let ((a (begin S .. w))) B ..) ->  (begin S .. (let ((a w)) B ..))
;;   (f x (begin S .. w))            ->  (begin S .. (f x w))
;; W a variable, a row or a choice of them.  What was evaluated before the
;; statements still is.  A name is one variable here, so nothing is
;; captured by what moves.
;;[ja] もうあるベクタに付ける 2 つ目の名前は、それだけを書いた let で束縛し(出力器が参照に
;;[ja] する形)、引数に渡すベクタはその場で名前で書く。関数の中の (define a w) や、文を実行してから
;;[ja] w を返す式(begin、let、do)の値は、C++ では写しになる。
(define (names-by-let prog)
  (define forms (program-forms prog))
  (define defs (program-functions forms))
  (define vectors (vector-variables forms defs))
  (define assigned (assigned-names forms))
  (define (vector-name? x) (hash-ref vectors x #f))
  (define (names-vector? v)             ; is V's value one that is there, at least by one arm?
    (ormap (lambda (t) (match t [(or (? symbol?) (list 'vector-ref _ _)) #t] [_ #f])) (value-tails (list v))))
  ;; E as (WRAP . VALUE): WRAP puts a form where its value stands, after
  ;; the statements E runs first; #f where it runs none.  What a loop comes
  ;; to stands after the loop; where that is a name of the loop's own, the
  ;; form goes to the loop's end, if it is a USE of the value.
  (define (opened e use?)
    (define (then wrap v)
      (match (opened v use?) [(cons w v2) (cons (lambda (x) (wrap (w x))) v2)] [_ (cons wrap v)]))
    (define (loop v ending)               ; ENDING: the loop with a form at its end
      (cond [(not (sexp-has? v (names-bound-in e))) (then (lambda (x) (in-begin (list (ending #f)) x)) v)]
            [use? (then ending v)]
            [else #f]))
    (match e
      [(list 'begin ss ..1 v) (then (lambda (x) (in-begin ss x)) v)]
      [(list (and h (or 'let 'let*)) (? list? bs) ss ... v) (then (lambda (x) `(,h ,bs ,@ss ,x)) v)]
      [(list* 'do (? list? bs) (list test rs ... v) es)
       (loop v (lambda (x) `(do ,bs (,test ,@rs ,@(if x (list x) '())) ,@es)))]
      [(list* 'let (? symbol? n) (? list? bs) es)
       (match (loop-ends n es) [(cons (list v) ending) (loop v (lambda (x) `(let ,n ,bs ,@(ending x))))] [_ #f])]
      [_ #f]))
  ;; what a named let N of the body ES comes to, and the body with another
  ;; form there; #f where N is more than a loop
  (define (loop-ends n es)
    (define found '())
    (define (end es x) (append (drop-right es 1) (list (at (last es) x))))
    (define (at e x)
      (match e
        [(list 'if c a b) `(if ,c ,(at a x) ,(at b x))]
        [(list 'cond (list cs bs ..1) ... (list 'else b ..1))
         #:when (not (memq '=> (append* bs)))
         `(cond ,@(map (lambda (c b) (cons c (end b x))) cs bs) (else ,@(end b x)))]
        [(list 'begin es ..1) (cons 'begin (end es x))]
        [(list (and h (or 'let 'let* 'letrec)) (? list? bs) es ..1) (list* h bs (end es x))]
        [(list* (== n) _) e]
        [_ (set! found (cons e found)) x]))
    (define ends (begin (end es #f) found))
    (and (not (sexp-has? ends (list n)))
         (cons ends (lambda (x) (end es x)))))
  (define (in-begin ss x) (match x [(list 'begin es ...) `(begin ,@ss ,@es)] [_ `(begin ,@ss ,x)]))
  (define (inert? e) (if (symbol? e) (not (hash-ref assigned e #f)) (or (not (pair? e)) (eq? (car e) 'quote))))
  ;; (BUILD ES), ES evaluated in order, the I-th a vector where (PLACE? I),
  ;; with the statements of the first such one before it; #f: none has any
  (define (floated es place? build [use? #f])
    (define k (for/first ([e es] [i (in-naturals)] #:when (and (place? i) (names-vector? e) (opened e use?))) i))
    (and k
         (match-let ([(cons wrap v) (opened (list-ref es k) use?)])
           (define before (take es k))
           (define names (map (lambda (e) (if (inert? e) #f (gensym 'arg))) before))
           (foldr (lambda (e n form) (if n `(let ((,n ,e)) ,form) form))
                  (wrap (build (append (map (lambda (e n) (or n e)) before names) (cons v (drop es (+ k 1))))))
                  before names))))
  (define (bound-vectors bs) (lambda (i) (vector-name? (car (list-ref bs i)))))
  (define (rebound bs es) (map (lambda (b e) (list* (car b) e (cddr b))) bs es))
  (define (bindings? bs) (andmap (lambda (b) (match b [(list* (? symbol?) _ _) #t] [_ #f])) bs))
  (define (once e)                      ; one such place of E's own, or #f
    (match e
      [(list* 'let* (? list? (? pair? (? bindings? bs))) es)
       (define-values (before at) (splitf-at bs (lambda (b) (not (and (vector-name? (car b)) (names-vector? (cadr b)) (opened (cadr b) #f))))))
       (and (pair? at)
            (let ([form (floated (list (cadar at)) (lambda (i) #t) (lambda (v) `(let* (,(list (caar at) (car v)) ,@(cdr at)) ,@es)))])
              (if (null? before) form `(let* ,before ,form))))]
      [(list* 'let (? list? (? bindings? bs)) es)
       (floated (map cadr bs) (bound-vectors bs) (lambda (vs) `(let ,(rebound bs vs) ,@es)))]
      [(list* 'let (? symbol? loop) (? list? (? bindings? bs)) es)
       (floated (map cadr bs) (bound-vectors bs) (lambda (vs) `(let ,loop ,(rebound bs vs) ,@es)))]
      [(list* 'do (? list? (? bindings? bs)) es)
       (floated (map cadr bs) (bound-vectors bs) (lambda (vs) `(do ,(rebound bs vs) ,@es)))]
      [(list* (? symbol? f) (? list? args))
       (define params (match (hash-ref defs f #f) [(cons (? list? ps) _) ps] [_ '()]))
       (floated args
                (lambda (i) (if (memq f vector-operators) (= i 0) (and (< i (length params)) (vector-name? (list-ref params i)))))
                (lambda (vs) (cons f vs))
                #t)]
      [_ #f]))
  (define (body es)
    (let loop ([es es] [before '()])
      (match es
        ['() '()]
        [(cons (list 'define (? symbol? x) v) (? pair? rest))
         #:when (and (vector-name? x) (names-vector? v) (not (sexp-has? before (list x))))
         (body (list `(let ((,x ,v)) ,@rest)))]
        [(cons e rest)
         (append (match (walk e)
                   [(list 'begin ss ...) #:when (not (and (pair? e) (eq? (car e) 'begin))) ss]
                   [x (list x)])
                 (loop rest (cons e before)))])))
  (define (binds bs) (map (lambda (b) (if (pair? b) (cons (car b) (map walk (cdr b))) b)) bs))
  (define (walk e)
    (define w
      (match e
        [(list* (or 'quote 'quasiquote) _) e]
        [(list* (and h (or 'lambda 'define)) (and ps (or (? pair?) '())) (? pair? es)) (list* h ps (body es))]
        [(list* 'let (? symbol? n) (? list? bs) (? list? es)) (list* 'let n (binds bs) (body es))]
        [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) (? list? es)) (list* h (binds bs) (body es))]
        [_ (map-subexprs walk e)]))
    (match (once w) [#f w] [floated (walk floated)]))
  (with-forms prog (map walk forms)))

;; A name stands for the vector there was when it was bound.  After
;;   (define (f v) (set! g (make-vector 5 2.0)) (vector-ref v 0)) .. (f g)
;; has given g another one, v is the old one in Scheme; C++ has that no
;; more, and v shows the new one or nothing.  The same goes for a row where
;; a function called puts another row, for a list and a hash table.  The
;; name gets a
;; copy: (f (vector-copy g)).  Where the vector is written as well while the
;; name is in use a copy is not the same, and a warning says so.
;;   A place is (X . PATH): X's vector at (x), m's row i at (m i), element j
;; of that at (m i j); an index is a number or a name nobody assigns, else
;; #f.  What a function does is a list of the places it puts something at.
;; Done at a vector's place, or above it, that replaces the vector; done
;; below, it writes it.
;;[ja] 名前は、束縛したときにあったベクタを指す。呼び出した関数がその変数や行に別のベクタを
;;[ja] 入れると、Scheme の名前は前のベクタのままだが、C++ には前のベクタがもうない。
;;[ja] そこで名前には写しを渡す。名前を使っているあいだに書き込みもあれば、写しでは同じに
;;[ja] ならないので警告する。
;;[ja] 場所は (変数 . 添字の列) で表し、関数がすることは「どの場所に何かを入れるか」の一覧で表す。
;;[ja] ベクタの場所かその上に入れれば差し替え、下に入れれば書き込みになる。
(define (keep-replaced-vectors prog)
  (define-values (next copied?) (keep-replaced-vector prog))
  (if copied? (keep-replaced-vectors next) next))
;; ... one name, and whether there was one
(define (keep-replaced-vector prog)
  (define forms (program-forms prog))
  (define assigned (assigned-names forms))
  (define vectors (vector-variables forms (program-functions forms)))
  (define lists (vector-variables forms (program-functions forms) list-operators made-list?))
  (define tables (vector-variables forms (program-functions forms) table-operators made-table?))
  (define functions (make-hasheq))      ; name -> (params . body); a lambda without one gets one here
  (define lambdas (make-hasheq))        ; ... and is found by it: the expression -> the name
  (define as-value (names-as-values forms))
  (define given (make-hasheq))          ; a variable -> the expressions it has its value from
  (define passed (make-hasheq))         ; a parameter -> the arguments, likewise
  (define (gives! table x v)
    (when (symbol? x) (hash-update! table x (lambda (l) (append (filter pair-or-name? (value-tails (list v))) l)) '())))
  (define (pair-or-name? t) (or (symbol? t) (pair? t)))
  (define (function! f ps body) (hash-set! functions f (cons ps body)))
  (define (binds! x v)
    (match v
      [(list* 'lambda (? list? ps) body) #:when (not (or (hash-ref functions x #f) (hash-ref given x #f)))
       (hash-set! lambdas v x) (function! x ps body)]
      [_ (gives! given x v)]))
  (define (closure! e ps body)
    (unless (hash-ref lambdas e #f)
      (let ([f (gensym 'lambda)]) (hash-set! lambdas e f) (hash-set! as-value f #t) (function! f ps body))))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* 'define (cons (? symbol? f) (? list? ps)) body) (function! f ps body)]
        [(list (or 'define 'set!) (? symbol? x) v) (binds! x v)]
        [(list* 'let (? symbol? f) (list (list xs vs) ...) body)
         (function! f xs body)
         (for ([x xs] [v vs]) (gives! given x v))]
        [(list* (or 'let 'let* 'letrec 'letrec* 'do) (list (list* xs vss) ...) _)
         (for* ([(x vs) (in-parallel xs vss)] [v vs]) (binds! x v))]
        [(list* 'lambda (? list? ps) body) (closure! e ps body)]
        [(list 'delay v) (closure! e '() (list v))]
        [_ (void)])))
  (define (params f) (car (hash-ref functions f)))
  (define (body-of f) (cdr (hash-ref functions f)))
  (define (loop? h) (let ([b (scope-binding h)]) (and b (eq? (binding-kind b) 'loop))))
  ;; the function that H is, a name or an expression; #f where that is open
  (define (function-of h) (or (hash-ref lambdas h #f) (and (hash-ref functions h #f) (not (hash-ref given h #f)) h)))
  ;; the calls, as (function . arguments), that evaluating (H ARGS ..) makes;
  ;; where it is open which function, of any that is a value
  (define (calls h args)
    (define (of h args)
      (define n (length args))
      (map (lambda (f) (cons f args))
           (cond [(function-of h) => list]
                 [else (for/list ([(f d) functions] #:when (and (hash-ref as-value f #f) (= n (length (car d))))) f)])))
    (cond [(and (memq h '(vector-map vector-for-each map for-each)) (pair? args))
           (of (car args) (map (lambda (a) `(vector-ref ,a #f)) (cdr args)))]
          [(eq? h 'force) (of h '())]
          [(or (pair? h) (hash-ref functions h #f) (hash-ref given h #f) (scope-local? h)) (of h args)]
          [else '()]))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* h (? list? args))
         (for ([c (calls h args)])
           (for ([p (params (car c))] [a (cdr c)]) (gives! (if (loop? (car c)) given passed) p a)))]
        [_ (void)])))

  ;; the place E spells, or what stands at PATH below it: of a choice, all
  (define (index j) (and (or (exact-integer? j) (and (symbol? j) (not (hash-ref assigned j #f)))) j))
  (define (spelled e path)
    (append-map (lambda (t)
                  (match t
                    [(? symbol?) (list (cons t path))]
                    [(list 'vector-ref a j) (spelled a (cons (index j) path))]
                    [_ '()]))
                (value-tails (list e))))
  ;; ... with those the vector has under other names, all that a variable is given; ALL?: a parameter, too
  (define ((places all?) e path)
    (define seen (make-hash))
    (let add ([ps (spelled e path)])
      (for ([p ps] #:unless (or (hash-ref seen p #f) (> (length p) 5)))
        (hash-set! seen p #t)
        (define from (append (hash-ref given (car p) '()) (if all? (hash-ref passed (car p) '()) '())))
        (add (append-map (lambda (v) (spelled v (cdr p))) from))))
    (hash-keys seen))
  (define (sure-place e path)           ; ... only where there is no doubt which it is
    (if (and (= 1 (length (value-tails (list e)))) (andmap values path)) (filter (lambda (p) (andmap values (cdr p))) (spelled e path)) '()))
  ;; is place A at P, or above it?  SAME? compares two indices
  (define (above? a p same?)
    (and (eq? (car a) (car p))
         (let loop ([a (cdr a)] [p (cdr p)])
           (or (null? a) (and (pair? p) (same? (car a) (car p)) (loop (cdr a) (cdr p)))))))
  (define (may-be-same? i j) (not (and (number? i) (number? j) (not (= i j)))))
  (define (surely-same? i j) (and i (eqv? i j)))
  (define (below? p a same?) (and (> (length p) (length a)) (above? a p same?)))

  ;; what E itself does, its parts left out: (WHERE e path) gives the places,
  ;; (OF-FUNCTION f) what a function called does
  (define (done-by e where of-function)
    (match e
      [(list 'set! (? symbol? x) v) (if (equal? (value-tails (list v)) (list x)) '() (list (list x)))]
      [(list 'vector-set! a i _) (where a (list (index i)))]
      [(or (list 'vector-fill! a _) (list 'hash-set! a _ _)) (where a (list #f))]
      [(list* h (? list? args))
       (if (and (symbol? h) (binding-op? h))
           (append-map (lambda (a) (where a (list #f))) args)
           (append-map (lambda (c) (for-caller (of-function (car c)) (params (car c)) (cdr c) where)) (calls h args)))]
      [_ '()]))
  ;; DONE by a function, as the one who calls it with ARGS says it
  (define (for-caller done ps args where)
    (define (argument p) (let ([k (index-of ps p eq?)]) (and k (< k (length args)) (list-ref args k))))
    (append-map (lambda (d)
                  (define path (map (lambda (i) (if (memq i ps) (index (argument i)) i)) (cdr d)))
                  (cond [(not (memq (car d) ps)) (list (cons (car d) path))]
                        [(and (pair? path) (argument (car d))) => (lambda (a) (where a path))]
                        [else '()]))    ; the parameter itself: the caller does not see that
                done))
  ;; What evaluating ES does, by calls too.  What is put below a place that
  ;; surely has another vector by then does not reach the old one.  THEN gets
  ;; that, and the places that surely have another vector afterwards.
  (define (done-in es all? [then (lambda (done gone) done)])
    (define out (make-hash))
    (define (walk-all es gone) (for/fold ([gone gone]) ([e es]) (walk e gone)))
    ;; (its vectors are looked up before the rest is worked out: GONE is as
    ;; it was before the parts of E, NOW as it is after them)
    (define (itself e gone now)
      (define new (if (null? gone) '() (filter (lambda (p) (ormap (lambda (g) (below? p g surely-same?)) gone)) (done-by e spelled effect))))
      (for ([d (done-by e (places all?) effect)] #:unless (member d new)) (hash-set! out d #t))
      (define sure
        (match e
          [(list* (or 'set! 'vector-set!) _) (done-by e sure-place effect)]
          [(list* h _) #:when (function-of h) (done-by e sure-place sure-effect)]
          [_ '()]))
      (append sure now))
    (define (walk e gone)
      (match e
        [(or (? (lambda (e) (not (pair? e)))) (list* (or 'quote 'lambda 'delay) _) (list* 'define (cons _ _) _)) gone]
        [(list* 'let (? symbol? n) (list (list xs vs) ...) _) (itself (cons n vs) gone (walk-all vs gone))]
        [(list* (or 'let 'let* 'letrec 'letrec*) (list (list xs vs) ...) body) (walk-all body (walk-all vs gone))]
        [(list* 'do (list (list* xs vss) ...) (cons test results) body)
         (define begun (walk test (walk-all (map car vss) gone)))
         (walk-all (append-map cdr vss) (walk-all body begun))
         (walk-all results begun)]
        [(list 'if c a b) (let* ([gone (walk c gone)] [a (walk a gone)] [b (walk b gone)]) (filter (lambda (p) (member p b)) a))]
        [(list* (or 'if 'when 'unless) c rest) (let ([gone (walk c gone)]) (walk-all rest gone) gone)]
        [(list* 'case c clauses) (let ([gone (walk c gone)]) (for ([c clauses]) (walk-all (cdr c) gone)) gone)]
        [(list* 'cond clauses) (for ([c clauses]) (walk-all c gone)) gone]
        [(list* h (? list? parts)) (itself e gone (walk-all (if (pair? h) e parts) gone))]
        [_ gone]))
    (define gone (walk-all es '()))
    (then (hash-keys out) gone))
  ;; What a call of a function does, and what it surely does, both without
  ;; what the caller cannot see
  (define effects (make-hasheq))
  (define sure-effects (make-hasheq))
  (define (effect f) (hash-ref effects f '()))
  (define (sure-effect f) (hash-ref sure-effects f '()))
  (define (settle! table part)
    (define more?
      (for/fold ([more? #f]) ([(f d) functions])
        (define own (names-bound-in (cons 'begin (cdr d))))
        (define seen (filter (lambda (p) (not (or (memq (car p) own) (and (null? (cdr p)) (memq (car p) (car d))))))
                             (done-in (cdr d) #f part)))
        (define new (map (lambda (p) (cons (car p) (map (lambda (i) (if (memq i own) #f i)) (cdr p)))) seen))
        (define old (hash-ref table f '()))
        (define all (remove-duplicates (append old new)))
        (hash-set! table f all)
        (or more? (> (length all) (length old)))))
    (when more? (settle! table part)))
  (settle! sure-effects (lambda (done gone) (filter (lambda (p) (andmap values (cdr p))) gone)))
  (settle! effects (lambda (done gone) done))

  ;; what is done in the forms SCOPE before X is used once more; by calls
  ;; only, where CALLS?: what stands there itself is the emitter's to see
  (define (done-before-use x scope calls? all?)
    (define out (make-hash))
    (walk-in-order (list (cons 'begin scope))
      (lambda (e after)
        (unless (and calls? (match e [(list* (or 'set! 'vector-set! 'vector-fill!) _) #t] [_ #f]))
          (define done (done-by e (places all?) effect))
          (when (and (pair? done) (ormap (lambda (a) (uses? x a)) after))
            (for ([d done]) (hash-set! out d #t))))))
    (hash-keys out))
  (define (uses? x e)                   ; ... in a closure E names, too
    (let look ([todo (list e)] [seen '()])
      (and (pair? todo)
           (or (reads? x (car todo))
               (let ([fs (filter (lambda (f) (and (not (memq f seen)) (scope-local? f) (or (hash-ref functions f #f) (hash-ref given f #f))))
                                 (remove-duplicates (flatten-symbols (car todo)) eq?))])
                 (look (append (map (lambda (f) (if (hash-ref functions f #f) (body-of f) (filter (lambda (v) (hash-ref lambdas v #f)) (hash-ref given f)))) fs)
                               (cdr todo))
                       (append fs seen)))))))
  (define risks (make-hasheq))          ; a parameter -> what its function does before using it again
  (define (risk f p) (hash-ref! risks p (lambda () (done-before-use p (body-of f) (loop? f) #f))))

  (define copied? #f)
  (define found? #f)
  ;; V, the value the name X gets: BEFORE is done while X is still to be used,
  ;; DURING in all of X's life.  HOW a round goes: 'exact at the first name of
  ;; a vector, 'later at any, 'changed a copy with a warning, 'left a warning
  (define (kept how x v before during)
    (define at ((places #t) v '()))
    (define done (if copied? '() (before)))
    (define (replaced? same?) (for*/or ([p at] [d done]) (above? d p same?)))
    (define (copy) (set! copied? #t) `(vector-copy ,v))
    (cond
      [(not (replaced? may-be-same?)) v]
      [else
       (set! found? #t)
       (define first? (let ([own (map car (spelled v '()))]) (andmap (lambda (p) (memq (car p) own)) at)))
       (define written? (for*/or ([p at] [d (during)]) (below? d p may-be-same?)))
       (case how
         [(exact) (if (and first? (not written?)) (copy) v)]
         [(later) (if written? v (copy))]
         [(changed)
          (cond [(and first? (replaced? surely-same?))
                 (eprintf "warning: ~a is a copy of ~a, one vector in Scheme: a function called puts another vector there meanwhile, and one of them is written: the results can differ~n" x (said v))
                 (copy)]
                [else v])]
         [else
          (eprintf "warning: ~a stands for ~a, where a function called may put another vector meanwhile: Scheme goes on with the old one, C++ has it no more, and the results can differ~n" x (said v))
          v])]))
  (define (said v)
    (match v
      [(? symbol?) (~a (scope-spelling v))]
      [(list 'vector-ref _ _) (format "a row of ~a" (scope-spelling (vref-root v)))]
      [_ (string-join (map said (filter names-vector? (value-tails (list v)))) " or ")]))
  (define (names-vector? v) (ormap (lambda (t) (match t [(or (? symbol?) (list 'vector-ref _ _)) #t] [_ #f])) (value-tails (list v))))
  (define (vector-name? x) (or (hash-ref vectors x #f) (hash-ref lists x #f) (hash-ref tables x #f)))
  (define (blurred done xs) (map (lambda (d) (cons (car d) (map (lambda (i) (if (memq i xs) #f i)) (cdr d)))) done))
  ;; X gets V by a let or a do, whose variables XS change from round to round;
  ;; LATER: the values of the other names, SCOPE: the forms that see X
  (define (bound how x v later scope [xs '()])
    (if (and (vector-name? x) (names-vector? v))
        (kept how (scope-spelling x) v
              (lambda ()
                (define all (blurred (done-in (append later scope) #t) xs))
                (define at ((places #t) v '()))
                (if (for*/or ([p at] [d all]) (above? d p may-be-same?))
                    (blurred (append (if (ormap (lambda (e) (uses? x e)) scope) (done-in later #t) '()) (done-before-use x scope #t #t)) xs)
                    '()))
              (lambda () (blurred (done-in (append later scope) #t) xs)))
        v))
  (define (arguments how h args)
    (define cs (calls h args))
    (for/list ([a args] [k (in-naturals)])
      (define (by-each what) (append-map (lambda (c) (for-caller (what (car c)) (params (car c)) args (places #t))) cs))
      (define ps (filter-map (lambda (c) (and (< k (length (params (car c)))) (cons (car c) (list-ref (params (car c)) k)))) cs))
      (define later (lambda () (done-in (drop args (+ k 1)) #t)))
      (if (and (ormap (lambda (p) (vector-name? (cdr p))) ps) (names-vector? a))
          (kept how (format "~a of ~a" (scope-spelling (cdar ps)) (scope-spelling (caar ps))) a
                (lambda () (append (later) (if (for*/or ([p ((places #t) a '())] [d (by-each effect)]) (above? d p may-be-same?))
                                               (by-each (lambda (f) (risk f (list-ref (params f) k))))
                                               '())))
                (lambda () (append (later) (by-each effect))))
          a)))
  (define (with-names-kept how)
    (define (here e)
      (match e
        [(list* 'let (? symbol? h) (list (list xs vs) ...) body) (list* 'let h (map list xs (arguments how h vs)) body)]
        [(list* 'let (list (list xs vs) ...) body)
         (list* 'let (for/list ([x xs] [v vs] [k (in-naturals 1)]) (list x (bound how x v (drop vs k) body))) body)]
        [(list* 'let* (list (list xs vs) ...) body)
         (list* 'let* (for/list ([x xs] [v vs] [k (in-naturals 1)]) (list x (bound how x v '() (append (drop vs k) body)))) body)]
        [(list* 'do (list (list* xs vss) ...) test body)
         (define round `((do () (#f) ,@test ,@body ,@(append-map cdr vss))))
         (list* 'do
                (for/list ([x xs] [vs vss] [k (in-naturals 1)])
                  (list* x (bound how x (car vs) (map car (drop vss k)) round xs) (map (lambda (v) (bound how x v '() round xs)) (cdr vs))))
                test body)]
        ;; the vector is looked up before the index and the value are worked out
        [(list* (and h (or 'vector-ref 'vector-set! 'vector-fill!)) (? names-vector? a) rest)
         (define (then) (done-in rest #t))
         (define (itself) (append (done-by e (places #t) effect) (then)))
         (list* h (kept how (format "what a ~a is given" h) a then itself) rest)]
        [(list* (and h (or 'vector-map 'vector-for-each)) f as)
         (define (then) (done-by e (places #t) effect))
         (list* h f (map (lambda (a) (if (names-vector? a) (kept how (format "what a ~a is given" h) a then then) a)) as))]
        [(list* h (? list? args)) #:when (and (not (eq? h 'force)) (pair? (calls h args))) (cons h (arguments how h args))]
        [_ e]))
    (map (lambda (f) (let walk ([e f]) (if copied? e (map-subexprs walk (here e))))) forms))
  (let round ([hows '(exact later changed left)])
    (define kept (with-names-kept (car hows)))
    (cond [copied? (values (with-forms prog kept) #t)]
          [(or (not found?) (null? (cdr hows))) (values prog #f)]
          [else (round (cdr hows))])))
(define list-operators '(car cdr cadr cddr caddr null? pair? length list-ref list-tail reverse append))
(define (made-list? v) (match v [(list* (or 'list 'cons 'make-list 'reverse 'append 'cdr 'cddr 'list-tail) _) #t] [_ #f]))
(define table-operators '(hash-ref hash-set! hash-has-key? hash-count))
(define (made-table? v) (equal? v '(make-hash)))

;; What the rewriting above leaves: a call that hands back a vector
;; that was there before it -- one of two arguments, a row picked by a
;; test -- is a copy in C++, and a write through it would be lost
;; without a word.  The translation stops there instead.  A variable
;; counts as written when a vector-set! or vector-fill! reaches it,
;; under its own name, a row's, an alias's, or a parameter's it is
;; handed to; that is exact because a name is one variable here.
;;[ja] 上の書き換えで扱えなかった形。呼び出しが元からあるベクタ(2 つの引数の
;;[ja] どちらか、条件で選んだ行など)を返すと C++ では写しになり、それを通した
;;[ja] 書き込みは黙って失われる。その場合は翻訳を止める。
(define (check-written-results prog)
  (define forms (program-forms prog))
  (define F (vector-flow forms))
  (check-written-calls forms F)
  (check-shared-assignments forms F)
  (warn-row-in-two-places forms F)
  (warn-vector-twice forms F)
  prog)

;; How vectors pass between the variables of the program:
;;   init     a variable bound once -> its expression
;;   varying  the variables assigned, or a loop's
;;   flows    a variable -> those its vector, or a row of it, is handed on to
;;   sources  a variable -> those whose vector it may be
;;   written  the variables some vector-set! or vector-fill! names
;;   indexed  the variables some vector-ref or vector-length names
(struct flow (init varying flows sources written indexed))
(define (vector-flow forms)
  (define F (flow (make-hasheq) (make-hasheq) (make-hasheq) (make-hasheq) (make-hasheq) (make-hasheq)))
  (define (also! table x y) (hash-update! table x (lambda (l) (cons y l)) '()))
  (define (hand! e to)                  ; the vector E is TO's too
    (when (symbol? to)
      (let ([x (row-root e)]) (when x (also! (flow-flows F) x to)))
      (when (symbol? e) (also! (flow-sources F) to e))))
  (define (varying! x) (hash-set! (flow-varying F) x #t))
  (define (init! x v) (hash-set! (flow-init F) x v))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* (or 'vector-set! 'vector-fill!) p _)
         (let ([x (row-root p)]) (when x (hash-set! (flow-written F) x #t)))]
        [(list* (or 'vector-ref 'vector-length) (? symbol? x) _) (hash-set! (flow-indexed F) x #t)]
        [(list 'set! (? symbol? x) v) (varying! x) (hand! v x)]
        [(list 'define (? symbol? x) v) (init! x v) (hand! v x)]
        [(or (list* 'let (? symbol? _) (? list? bs) _) (list* 'do (? list? bs) _))
         (for ([b bs])
           (match b
             [(list* (? symbol? x) v steps) (varying! x) (for ([s (cons v steps)]) (hand! s x))]
             [_ (void)]))]
        [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _)
         (for ([b bs]) (match b [(list (? symbol? x) v) (init! x v) (hand! v x)] [_ (void)]))]
        [(list* (? symbol? h) (? list? args)) (for ([p (params-for h args)] [a args]) (hand! a p))]
        [_ (void)])))
  F)
;; SEE! every expression of the program, an outer one first
(define (walk-forms forms see!)
  (let walk ([e (cons 'begin forms)])
    (see! e)
    (map-subexprs (lambda (x) (walk x) x) e)
    (void)))
(define (row-root e) (match (vref-root e) [(? symbol? x) x] [_ #f]))
;; the parameters ARGS are handed to by a call of H, a function of the
;; program; none otherwise
(define (params-for h args)
  (let ([ps (scope-function-params h)])
    (if (and ps (= (length ps) (length args))) ps '())))
(define (reaches? F table x)            ; X, or what its vector is handed on to, is in TABLE
  (let loop ([x x] [seen '()])
    (or (hash-ref table x #f)
        (and (not (memq x seen))
             (ormap (lambda (y) (loop y (cons x seen))) (hash-ref (flow-flows F) x '()))))))
(define (written? F x) (reaches? F (flow-written F) x))
(define (written-above? F y)            ; Y, or a variable its vector came from, is written
  (let loop ([todo (list y)] [seen '()])
    (cond [(null? todo) #f]
          [(memq (car todo) seen) (loop (cdr todo) seen)]
          [(written? F (car todo)) #t]
          [else (loop (append (hash-ref (flow-sources F) (car todo) '()) (cdr todo)) (cons (car todo) seen))])))

;; The places the vector of a call may be when it was there before the
;; call, as a function of the call and the parameters PS of the function
;; it is written in; () when the call makes its vector.
(define (old-place-finder forms F)
  (define defs (program-functions forms))
  ;; What the vector of E is: fresh (made by E), (old . PLACE) (there
  ;; before, PLACE the expression naming it or #f), (param . K) inside
  ;; the function being summed up, or #f when E does not tell.
  (define summaries (make-hasheq))
  (define (summary f)
    (hash-ref! summaries f
               (lambda ()
                 (hash-set! summaries f '())    ; a call of itself adds nothing
                 (let ([d (hash-ref defs f)])
                   (remove-duplicates
                    (append-map (lambda (t) (if t (items t (car d) #t) (list #f))) (value-tails (cdr d))))))))
  (define (given-from x)		; every variable whose vector X may be
    (let loop ([todo (list x)] [seen '()])
      (cond [(null? todo) (remq x seen)]
            [(memq (car todo) seen) (loop (cdr todo) seen)]
            [else (loop (append (hash-ref (flow-sources F) (car todo) '()) (cdr todo)) (cons (car todo) seen))])))
  ;; PS: the parameters of the function E is in.  RESULT?: E is what
  ;; that function returns, where a local it made is a fresh vector;
  ;; anywhere else a variable is a vector that is there already.
  (define (items e ps result?)
    (match e
      [(? symbol?)
       (cond [(index-of ps e) => (lambda (k) (list (cons 'param k)))]
             [(eq? (scope-global e) 'global) (list (cons 'old e))]
             [(not result?) (list (cons 'old e))]
             ;; assigned, or a loop's: any of those it is given
             [(hash-ref (flow-varying F) e #f)
              (cons #f (append-map (lambda (y) (if (or (index-of ps y) (eq? (scope-global y) 'global)) (items y ps #t) '()))
                                   (given-from e)))]
             [(hash-ref (flow-init F) e #f) => (lambda (v) (items v ps #t))]
             [else (list #f)])]
      [(list 'vector-ref _ _) (list (cons 'old e))]
      [(? fresh-vector?) (list 'fresh)]
      [(list* (? symbol? g) (? list? args))
       #:when (let ([d (hash-ref defs g #f)]) (and d (= (length (car d)) (length args))))
       (append-map (lambda (it)
                     (match it
                       [(cons 'param k) (items (list-ref args k) ps result?)]
                       [_ (list it)]))
                   (summary g))]
      [(list* (or 'if 'cond 'begin 'let 'let* 'letrec 'do) _)
       (append-map (lambda (t) (if t (items t ps result?) (list #f))) (value-tails (list e)))]
      [_ (list #f)]))
  (lambda (e ps)
    (match e
      [(list* (? symbol? g) _)
       #:when (hash-ref defs g #f)
       (filter-map (lambda (it)
                     (match it
                       [(cons 'param k) (list-ref ps k)]
                       [(cons 'old place) (or place #t)]
                       [_ #f]))
                   (items e ps #f))]
      [_ '()])))

;; Stops where a call's vector was there before the call and is written
;; through what the call gave back.
(define (check-written-calls forms F)
  (define old-places (old-place-finder forms F))
  (define (stop! call what)
    (error 'scm2cpp
           "~a returns a vector that was there before the call (an argument, a top-level vector or a row); C++ returns a copy of it, and ~a would not reach the vector. Name the vector itself there, or write (vector-copy (~a ..)) if a copy is meant."
           (car call) what (car call)))
  (define (check e ps)
    (define (old? e) (pair? (old-places e ps)))
    (match e
      [(list* (and op (or 'vector-set! 'vector-fill!)) p _)
       (let ([root (vref-root p)]) (when (old? root) (stop! root (format "the ~a into ~s" op root))))]
      [(or (list 'define (? symbol? x) v) (list 'set! (? symbol? x) v))
       (when (and (old? v) (written? F x)
                  ;; (set! v (f v)) with f handing v back is v
                  (not (and (eq? (car e) 'set!) (andmap (lambda (pl) (eq? pl x)) (old-places v ps)))))
         (stop! v (format "the writes through ~a" x)))]
      [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _)
       (for ([b bs])
         (match b
           [(list (? symbol? x) v)
            (when (and (old? v) (written? F x)) (stop! v (format "the writes through ~a" x)))]
           [_ (void)]))]
      [(list* (? symbol? h) (? list? args))
       (for ([p (params-for h args)] [a args])
         (when (and (old? a) (written? F p)) (stop! a (format "what ~a writes into its ~a" h p))))]
      [_ (void)])
    (map-subexprs (lambda (x) (check x ps) x) e)
    (void))
  (for ([f forms])
    (match f
      [(list* 'define (cons (? symbol? n) (? list? ps)) body) (check `(begin ,@body) (filter symbol? ps))]
      [_ (check f '())])))

;; (set! w v), v a vector that is there already: one vector under two
;; names in Scheme, and C++ assigns a copy.  It stops the translation
;; when a write could tell the two apart: W or V is written, or
;; whatever V was handed from.  Exchanging two vectors through a
;; third name is the same either way and passes: V is assigned by the
;; very next form, or is a local of its own that is not read again.
(define (check-shared-assignments forms F)
  (define (init x) (hash-ref (flow-init F) x #f))
  (define bound-after (make-hasheq))    ; a local -> what followed its binding form
  (define (own-copy? y)                 ; a let's name that C++ makes a value of its own
    (let ([b (scope-binding y)] [v (init y)])
      (and b (memq (binding-kind b) '(let define)) v (not (hash-ref (flow-varying F) y #f))
           (or (fresh-vector? v) (and (symbol? v) (hash-ref (flow-varying F) v #f))))))
  (define (dead? y after)
    (let ([stop (hash-ref bound-after y '())])
      (let loop ([a after])
        (cond [(or (null? a) (eq? a stop)) #t]
              [(reads? y (car a)) #f]
              [else (loop (cdr a))]))))
  (define (assigned-next? y after)
    (and (pair? after) (match (car after) [(list 'set! (== y eq?) z) (not (reads? y z))] [_ #f])))
  (define (check! x v after)
    (for ([t (value-tails (list v))])
      (match t
        [(? symbol? y)
         #:when (and (not (eq? x y)) (not (eq? (init x) y))     ; (let ((w v)) .. (set! w v))
                     (or (written? F x) (written-above? F y))
                     (not (assigned-next? y after))
                     (not (and (own-copy? y) (dead? y after))))
         (error 'scm2cpp
                "(set! ~a ~a) makes ~a the vector ~a in Scheme, and a write through either name reaches both; C++ assigns a copy. Write (set! ~a (vector-copy ~a)) if a copy is meant, or bind the name with let where it is to be the same vector."
                x y x y x y)]
        [(list 'vector-ref a _)
         ;; a name bound to a row and moved to another row of the same
         ;; array is rewritten to its index later (index-repointed-rows)
         #:when (and (not (match (init x) [(list 'vector-ref p _) (equal? p a)] [_ #f]))
                     (or (written? F x)
                         (and (reaches? F (flow-indexed F) x) (let ([r (row-root t)]) (and r (written-above? F r))))))
         (error 'scm2cpp
                "(set! ~a ~s) makes ~a that row in Scheme, and a write through either reaches both; C++ assigns a copy. Bind the row with let where it is used, or write (vector-copy ..) if a copy is meant."
                x t x)]
        [_ (void)])))
  (walk-in-order forms
    (lambda (e after)
      (match e
        [(list 'set! (? symbol? x) v) (check! x v after)]
        [(or (list* 'let (? symbol? _) (? list? bs) _) (list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _))
         (for ([b bs]) (when (and (pair? b) (symbol? (car b))) (hash-set! bound-after (car b) after)))]
        [_ (void)]))))
(define (reads? y e)
  (match e
    [(? symbol?) (eq? e y)]
    [(list* 'quote _) #f]
    [(list 'set! (? symbol?) v) (reads? y v)]
    [(? pair?) (or (reads? y (car e)) (reads? y (cdr e)))]
    [_ #f]))
;; (SEE! e after) for every expression of the program, an outer one first,
;; AFTER what may be evaluated after it, the next first: forms, the vectors
;; that an expression around it has the names of already, and all of a loop
;; or lambda around it, which may come round again.
;;[ja] 式を外側から順に回り、それぞれの「後で評価されうるもの」を添えて see! に渡す。
;;[ja] 後の式、先に評価された引数が指すベクタの名前、周りのループや lambda の全体が入る。
(define (walk-in-order forms see!)
  (define (taken e) (filter (lambda (t) (or (symbol? t) (and (pair? t) (eq? (car t) 'vector-ref)))) (value-tails (list e))))
  (define (walk-seq es after)
    (when (pair? es)
      (walk (car es) (append (cdr es) after))
      (walk-seq (cdr es) after)))
  (define (walk-parts es after [had '()]) ; their values are used together at the end
    (when (pair? es)
      (walk (car es) (append (cdr es) had after))
      (walk-parts (cdr es) after (append (taken (car es)) had))))
  (define (firsts bs) (filter-map (lambda (b) (and (pair? b) (pair? (cdr b)) (cadr b))) bs))
  (define (steps bs) (append-map (lambda (b) (if (and (pair? b) (pair? (cdr b))) (cddr b) '())) bs))
  (define (walk e after)
    (see! e after)
    (match e
      [(list* 'quote _) (void)]
      [(list* 'define (cons _ _) (? list? body)) (walk-seq body '())]
      [(list* (and h (or 'lambda 'delay)) (? list? parts)) (walk-seq (if (eq? h 'lambda) (cdr parts) parts) (cons e after))]
      [(list* 'let (? symbol? _) (? list? bs) (? list? body))
       (let ([again (cons (cons 'begin body) after)])
         (walk-parts (firsts bs) again)
         (walk-seq body again))]
      [(list* 'do (? list? bs) (? list? test) (? list? body))
       (let ([again (cons `(begin ,@test ,@body ,@(steps bs)) after)])
         (walk-parts (firsts bs) again)
         (when (pair? test) (walk (car test) again) (walk-seq (cdr test) after))
         (walk-seq body again)
         (walk-parts (steps bs) again))]
      [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) (? list? body))
       (walk-parts (firsts bs) (append body after))
       (walk-seq body after)]
      [(list* 'begin (? list? es)) (walk-seq es after)]
      [(list* (or 'when 'unless) c (? list? es)) (walk c (append es after)) (walk-seq es after)]
      [(list* 'if c (? list? branches)) (walk c (append branches after)) (for ([b branches]) (walk b after))]
      [(list* 'cond (? list? cs))
       (let loop ([cs cs])
         (match cs
           [(cons (? list? (? pair? c)) rest)
            (define body (filter (lambda (x) (not (eq? x '=>))) (cdr c)))
            (unless (eq? (car c) 'else) (walk (car c) (append body rest after)))
            (walk-seq body after)
            (loop rest)]
           [_ (void)]))]
      [(list* 'case x (list (list* _ (? list? bodies)) ...))
       (walk x (append (append* bodies) after))
       (for ([b bodies]) (walk-seq (remq '=> b) after))]
      [(list 'set! _ v) (walk v after)]
      [(? list?) (walk-parts e after)]
      [_ (void)]))
  (for ([f forms]) (walk f '())))

;; (vector-set! m i (vector-ref m j)), rows: one vector in two places
;; in Scheme, a copy in C++.  Exchanging two rows -- the next form
;; writes place j -- is the same either way.
(define (warn-row-in-two-places forms F)
  (define nested (make-hasheq))         ; arrays read or written two levels down
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* (or 'vector-ref 'vector-set!) (list 'vector-ref (? symbol? m) _) _) (hash-set! nested m #t)]
        [_ (void)])))
  (define (see-pair! e next)            ; two forms that stand one after the other
    (match e
      [(list 'vector-set! (? symbol? m) _ (list 'vector-ref from j))
       #:when (and (eq? from m) (hash-ref nested m #f)
                   ;; an array made in the function is the emitter's (shared rows)
                   (not (fresh-vector? (hash-ref (flow-init F) m #f)))
                   (not (match next [(list 'vector-set! (== m eq?) (== j) _) #t] [_ #f])))
       (eprintf "warning: ~s puts one row of ~a in two places, one shared vector in Scheme but a copy in C++: if one of them is written afterwards, the results differ~n"
                e (scope-spelling m))]
      [_ (void)]))
  (walk-forms forms
    (lambda (e)
      (when (and (pair? e) (list? e))
        (for ([x e] [next (append (cdr e) (list #f))]) (see-pair! x next))))))

;; (vector r r): one vector in two rows in Scheme, two copies in C++.
;; A row made in the function is the emitter's (shared rows).
(define (warn-vector-twice forms F)
  (define (warn-of? x)
    (and (symbol? x) (written? F x) (not (fresh-vector? (hash-ref (flow-init F) x #f)))))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* 'vector (? list? es))
         (let ([dup (check-duplicates (filter warn-of? es) eq?)])
           (when dup
             (eprintf "warning: ~s holds ~a more than once, one shared vector in Scheme but a copy per place in C++: if one of them is written, the results differ~n"
                      e dup)))]
        [_ (void)]))))

;; A parameter is a reference in C++ when it is a vector, and
;;   (define (f v) (set! v (make-vector 3 9)) ..)
;; assigned the caller's vector, where Scheme only gives the name another
;; one; nothing said so.  A reference cannot be given another vector, so
;; the translation stops, for a parameter the body both assigns and uses
;; as a vector.  (set! v (f v)) with f handing v back is v, and passes.
;;[ja] ベクタの仮引数は C++ では参照なので、仮引数への set! が呼び出し側のベクタを
;;[ja] 黙って書き換えていた。参照は付け替えられないので、翻訳を止める。
(define (check-assigned-parameters prog)
  (define (check! f p body)
    (let ([bad #f] [vec? #f])
      (let walk ([e body])
	(match e
	  [(list* 'quote _) (void)]
	  [(list 'set! (? symbol? q) v)
	   (when (and (eq? q p) (not (andmap (lambda (t) (eq? t p)) (value-tails (list v))))) (set! bad e))
	   (walk v)]
	  [(list* (or 'vector-ref 'vector-set! 'vector-length 'vector-fill!) (? symbol? q) rest)
	   (when (eq? q p) (set! vec? #t))
	   (walk rest)]
	  [(? pair?) (walk (car e)) (walk (cdr e))]
	  [_ (void)]))
      (when (and bad vec?)
	(error 'scm2cpp
	       "~s in ~a assigns a parameter that is a vector: the name gets another vector in Scheme, but C++ passes a vector by reference and would overwrite the caller's. Bind a new name with let for the other vector."
	       (let strip ([e bad]) (cond [(symbol? e) (scope-spelling e)] [(pair? e) (cons (strip (car e)) (strip (cdr e)))] [else e]))
	       (scope-spelling f)))))
  (let walk ([e prog])
    (match e
      [(list* 'define (cons (? symbol? n) (? list? ps)) (? pair? body))
       (for ([p ps]) (when (symbol? p) (check! n p body)))]
      [_ (void)])
    (map-subexprs (lambda (x) (walk x) x) e)
    (void))
  prog)

;; A vector made with a constant length is a std::array, whose length
;; is part of its type, and
;;   (let ((v (make-vector 2 1))) .. (set! v (make-vector (* 2 n) 0)) ..)
;; assigned it an array of another type.  A variable that is assigned a
;; vector of another length, or of a length not known here, is made a
;; std::vector from the start: its length is written (+ 0 2), which the
;; translator does not take for a constant.  So is a variable assigned
;; to or from such a one.
;;[ja] 定数長で作ったベクタは std::array(長さが型の一部)になる。別の長さの
;;[ja] ベクタを代入される変数は、最初から std::vector になるように直す。
(define (dynamic-when-resized prog)
  (define fixed (make-hasheq))		; x -> its constant length
  (define dynamic (make-hasheq))
  (define made (make-hasheq))		; made with a length that is no constant
  (define links '())			; (x . y): assigned one to the other
  (define (note! x v)
    (when (symbol? x)
      (match v
	[(list 'make-vector (? exact-nonnegative-integer? n) _) (hash-set! fixed x n)]
	[(list 'make-vector _ _) (hash-set! dynamic x #t) (hash-set! made x #t)]
	[_ (void)])))
  (define assigns '())			; (x . a tail of the value)
  (let walk ([e prog])
    (match e
      [(list 'define (? symbol? x) v) (note! x v)]
      [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _)
       (for ([b bs]) (match b [(list x v) (note! x v)] [_ (void)]))]
      [(list 'set! (? symbol? x) v)
       (for ([t (value-tails (list v))]) (set! assigns (cons (cons x t) assigns)))]
      [_ (void)])
    (map-subexprs (lambda (x) (walk x) x) e)
    (void))
  (if (or (null? assigns) (zero? (hash-count fixed)))
      prog
      (let ()
	(for ([a assigns])
	  (match a
	    [(cons x (list 'make-vector n _))
	     (when (and (hash-ref fixed x #f) (not (equal? n (hash-ref fixed x)))) (hash-set! dynamic x #t))]
	    [(cons x (list 'vector es ...))
	     (when (and (hash-ref fixed x #f) (not (= (length es) (hash-ref fixed x)))) (hash-set! dynamic x #t))]
	    [(cons x (or (? symbol? y) (list 'vector-copy (? symbol? y))))
	     (set! links (cons (cons x y) links))]
	    [_ (void)]))
	(let loop ()
	  (define n (hash-count dynamic))
	  (for ([l links])
	    (define (known? x) (or (hash-ref fixed x #f) (hash-ref made x #f)))
	    (when (and (known? (car l)) (known? (cdr l))
		       (or (hash-ref dynamic (car l) #f) (hash-ref dynamic (cdr l) #f)
			   (not (equal? (hash-ref fixed (car l) #f) (hash-ref fixed (cdr l) #f)))))
	      (hash-set! dynamic (car l) #t) (hash-set! dynamic (cdr l) #t)))
	  (unless (= n (hash-count dynamic)) (loop)))
	(define (init x v)
	  (if (and (symbol? x) (hash-ref dynamic x #f) (hash-ref fixed x #f))
	      (match v [(list 'make-vector n f) `(make-vector (+ 0 ,n) ,f)] [_ v])
	      v))
	(if (not (for/or ([(x _) fixed]) (hash-ref dynamic x #f)))
	    prog
	    (let rw ([e prog])
	      (match e
		[(list 'define (? symbol? x) v) `(define ,x ,(init x (rw v)))]
		[(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) (? list? body))
		 `(,h ,(map (lambda (b) (match b [(list x v) (list x (init x (rw v)))] [_ b])) bs) ,@(map rw body))]
		;; what it is assigned is a std::vector too
		[(list 'set! (? symbol? x) (list 'make-vector (? exact-nonnegative-integer? n) f))
		 #:when (and (hash-ref dynamic x #f) (or (hash-ref fixed x #f) (hash-ref made x #f)))
		 `(set! ,x (make-vector (+ 0 ,n) ,(rw f)))]
		[_ (map-subexprs rw e)]))))))

;; A vector made of a number or #f and then given its rows one by one,
;;   (let ((m (make-vector n 0))) .. (vector-set! m i (make-vector k 0.0)) ..)
;; holds numbers at first and vectors later; a C++ vector holds one
;; kind.  It is made of rows from the start:
;;   (let ((m (make-vector n (make-vector k 0.0)))) ..)
;; where every whole element written is a vector made on the spot and
;; the size of the first of them can be read where m is made (a
;; number, a top-level variable, a parameter never assigned).  The
;; filler is the row's own when that is a literal, else a zero, a real
;; one when the row's elements are plainly real.
;;[ja] 数や #f で作ってから行を 1 本ずつ入れるベクタは、C++ では要素の型が
;;[ja] 途中で変わってしまう。最初から行で作る形に直す。
(define real-heads '(/ sqrt exp log sin cos tan atan exact->inexact))
(define (rows-from-the-start prog)
  (define forms (program-forms prog))
  (define made (make-hasheq))		; m -> (N F) of its (make-vector N F)
  (define rows (make-hasheq))		; m -> the whole elements written, #f for one that is no fresh vector
  (define assigned (make-hasheq))
  (define (note! x v)
    (match v
      [(list 'make-vector n (or (? number?) #f)) (when (symbol? x) (hash-set! made x v))]
      [_ (void)]))
  (let walk ([e (cons 'begin forms)])
    (match e
      [(list 'set! (? symbol? x) _) (hash-set! assigned x #t)]
      [(list 'define (? symbol? x) v) (note! x v)]
      [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _)
       (for ([b bs]) (match b [(list x v) (note! x v)] [_ (void)]))]
      [(or (list* 'let (? symbol? _) (? list? bs) _) (list* 'do (? list? bs) _))
       (for ([b bs]) (when (and (pair? b) (symbol? (car b))) (hash-set! assigned (car b) #t)))]
      [(list 'vector-set! (? symbol? m) _ r)
       (hash-update! rows m (lambda (l) (cons (and (match r [(list (or 'vector 'make-vector) _ ...) #t] [_ #f]) r) l)) '())]
      [_ (void)])
    (map-subexprs (lambda (x) (walk x) x) e)
    (void))
  (define (real? e)
    (cond [(flonum? e) #t]
	  [(pair? e) (or (and (memq (car e) real-heads) #t) (ormap real? (filter (lambda (x) (or (pair? x) (number? x))) e)))]
	  [else #f]))
  (define (zero-of es) (if (ormap real? es) 0.0 0))
  (define (readable? k m)		; K can be read where M is made
    (or (exact-nonnegative-integer? k)
	(and (symbol? k) (not (hash-ref assigned k #f))
	     (let ([b (scope-binding k)] [bm (scope-binding m)])
	       (and b bm
		    (or (eq? (binding-kind b) 'global)
			(and (eq? (binding-kind b) 'param) (binding-owner bm)
			     (eq? (binding-owner b) (binding-owner bm)) (eq? (binding-fn b) (binding-owner b)))))))))
  (define (row-for m)
    (let ([rs (reverse (hash-ref rows m '()))])
      (and (pair? rs) (andmap values rs) (not (hash-ref assigned m #f)) (hash-ref made m #f)
	   (match (car rs)
	     [(list 'make-vector k c) (and (readable? k m) `(make-vector ,k ,(if (number? c) c (zero-of (list c)))))]
	     [(list 'make-vector k) (and (readable? k m) `(make-vector ,k 0))]
	     [(list 'vector es ..1) `(make-vector ,(length es) ,(if (andmap number? es) (if (ormap flonum? es) (exact->inexact (car es)) (car es)) (zero-of es)))]
	     [_ #f]))))
  (define (init x v)
    (let ([r (and (symbol? x) (equal? (hash-ref made x #f) v) (row-for x))])
      (if r `(make-vector ,(cadr v) ,r) v)))
  (if (zero? (hash-count rows))
      prog
      (with-forms prog
	(for/list ([f forms])
	  (let rw ([e f])
	    (match e
	      [(list 'define (? symbol? x) v) `(define ,x ,(init x (rw v)))]
	      [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) (? list? body))
	       `(,h ,(map (lambda (b) (match b [(list x v) (list x (init x (rw v)))] [_ b])) bs) ,@(map rw body))]
	      [_ (map-subexprs rw e)]))))))

;; (or A B) wanted for its value, where the operands are numbers (or #f):
;; C++'s || gives a bool.  Written with if instead:
;;   (or (and (> x 3) (* x 2)) 100)  ->  (if (> x 3) (* x 2) 100)
;; Left alone where an operand's truth is not known from its form.
;;[ja] 値として使う or は、C++ の || では真偽値になってしまうので if に直す。
(define arithmetic-heads
  '(+ - * / quotient remainder modulo max min abs expt sqrt exp log sin cos tan atan floor ceiling
    round truncate exact->inexact inexact->exact gcd lcm vector-length string-length
    bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift))
(define (value-or prog)
  ;; the functions whose every result is plainly a number
  (define numeric-fns (make-hasheq))
  (define (numeric-result? e)
    (match e
      [(? number?) #t]
      [(list 'if _ a b) (and (numeric-result? a) (numeric-result? b))]
      [(list 'cond (list _ _ ... zs) ..1)
       (and (eq? (car (last (cdr e))) 'else) (andmap numeric-result? zs))]
      [(list* (or 'let 'let* 'letrec) (? list? _) (? pair? b)) (numeric-result? (last b))]
      [(list* 'begin (? pair? b)) (numeric-result? (last b))]
      [(list* (? symbol? h) _) (or (and (memq h arithmetic-heads) #t) (hash-ref numeric-fns h #f))]
      [_ #f]))
  (let loop ()
    (define n (hash-count numeric-fns))
    (for ([f (program-forms prog)])
      (match f
	[(list 'define (cons (? symbol? g) _) _ ... z) (when (numeric-result? z) (hash-set! numeric-fns g #t))]
	[_ (void)]))
    (unless (= n (hash-count numeric-fns)) (loop)))
  (define (numeric-names form)
    (define h (make-hasheq))
    (let walk ([e form])
      (match e
	[(list* 'quote _) (void)]
	[(list* (? symbol? op) (? list? args))
	 #:when (or (memq op arithmetic-heads) (memq op '(< > <= >= = zero? positive? negative? even? odd?)))
	 (for ([a args]) (when (symbol? a) (hash-set! h a #t)))]
	[_ (void)])
      (when (pair? e) (walk (car e)) (walk (cdr e))))
    h)
  (define (convert form)
    (define nums (numeric-names form))
    (define (solid? e)
      (match e
	[(? number?) #t] [(? string?) #t]
	[(? symbol?) (hash-ref nums e #f)]
	[(list 'if _ a b) (and (solid? a) (solid? b))]
	[(list* (? symbol? h) _) (or (and (memq h arithmetic-heads) #t) (hash-ref numeric-fns h #f))]
	[_ #f]))
    (define (boolean-form? e)
      (match e
	[(? boolean?) #t]
	[(list* (or 'and 'or 'not '< '> '<= '>= '= 'zero? 'positive? 'negative? 'even? 'odd? 'eq? 'eqv? 'equal?
		    'null? 'pair? 'char=? 'string=? 'hash-has-key?) _) #t]
	[_ #f]))
    ;; E's value when it is true, else FAIL; #f when E does not tell
    (define (either e fail)
      (match e
	[#f fail]
	[(? solid?) e]
	;; an element beside a number: a number too
	[(list 'vector-ref _ _) (and (solid? fail) e)]
	[(list 'and cs ... v)
	 (let ([r (either v fail)])
	   (and r (cond [(null? cs) r]
			[else `(if ,(if (null? (cdr cs)) (car cs) `(and ,@cs)) ,r ,fail)])))]
	[(list 'if c a b)
	 (let ([a (either a fail)] [b (either b fail)]) (and a b `(if ,c ,a ,b)))]
	[(list 'or es ... z) (let ([z (either z fail)]) (and z (chain es z)))]
	[_ #f]))
    (define (chain es z)
      (for/fold ([z z]) ([e (reverse es)]) (and z (either e z))))
    ;; the value of E is wanted (TEST? #f), or only its truth
    (define (walk e test?)
      (define (sub x) (walk x #f))
      (match e
	[(list 'or es ... z)
	 #:when (and (not test?) (pair? es) (not (boolean-form? z)) (chain es z))
	 (sub (chain es z))]
	[(list* (and h (or 'and 'or)) es)
	 #:when (list? es)
	 (if (or test? (null? es))
	     (cons h (map (lambda (x) (walk x #t)) es))
	     (cons h (append (map (lambda (x) (walk x (eq? h 'and))) (drop-right es 1)) (list (sub (last es))))))]
	[(list 'not x) `(not ,(walk x #t))]
	[(list* 'if c es) #:when (list? es) `(if ,(walk c #t) ,@(map (lambda (x) (walk x test?)) es))]
	[(list* (and h (or 'when 'unless)) c es) #:when (list? es) `(,h ,(walk c #t) ,@(map sub es))]
	[(list* 'cond cs)
	 #:when (and (list? cs) (andmap (lambda (c) (and (pair? c) (list? c))) cs))
	 `(cond ,@(map (lambda (c)
			 (cons (cond [(eq? (car c) 'else) 'else]
				     [else (walk (car c) (and (pair? (cdr c)) (not (eq? (cadr c) '=>))))])
			       (map (lambda (x) (if (eq? x '=>) x (sub x))) (cdr c)))) cs))]
	[(list* 'do (? list? bs) (cons t rs) body)
	 #:when (and (list? rs) (list? body))
	 `(do ,(map (lambda (b) (if (pair? b) (cons (car b) (map sub (cdr b))) b)) bs)
	      (,(walk t #t) ,@(map sub rs)) ,@(map sub body))]
	[_ (map-subexprs sub e)]))
    (walk form #f))
  (with-forms prog (map convert (program-forms prog))))

;; (do (..) (test E1 .. En)): one result expression, a begin
;;[ja] do の結果部が複数の式なら begin 1 つにまとめる。
(define (do-results e)
  (match (map-subexprs do-results e)
    [(list* 'do bs (list t r1 r2 rs ...) body) `(do ,bs (,t (begin ,r1 ,r2 ,@rs)) ,@body)]
    [x x]))

;; Scheme (Racket) evaluates arguments from left to right; C++ leaves the
;; order open, and evaluates the right side of an assignment first.  A
;; call whose arguments affect one another gets them bound in order:
;;   (g (tick) (tick))  ->  (let* ((a (tick)) (b (tick))) (g a b))
;; Effects are the variables an expression assigns, %vec for a write
;; into a container it did not make, %io for output.
;;[ja] 引数の評価順。C++ では不定なので、副作用が互いに影響する引数だけ
;;[ja] let* で左から順に束縛する。影響しなければ何も変えない。
(define (order-arguments prog)
  (define table (make-hasheq))		; function name -> effects
  (define closure-effects '())
  (define bodies '())			; (name-or-#f ps body), every function of the program
  (define bound (make-hasheq))
  (define forms (program-forms prog))
  (define (fn! n ps body) (set! bodies (cons (list n ps body) bodies)))
  (define (collect e)
    (match e
      [(list* 'define (cons (? symbol? n) ps) body) (fn! n ps body)]
      [(list* 'define (? symbol? n) (list (list* 'lambda ps body))) (fn! n ps body)]
      [(list* 'let (? symbol? n) (? list? bs) body) (fn! n (map car (filter pair? bs)) body)]
      [(list* (or 'let 'let* 'letrec) (? list? bs) _)
       (for ([b bs]) (match b [(list n (list* 'lambda ps body)) (fn! n ps body)] [_ (void)]))]
      [(list* 'lambda ps body) (fn! #f ps body)]
      [_ (void)])
    (map-subexprs (lambda (x) (collect x) x) e)
    (void))
  (define (union a b) (remove-duplicates (append a b)))
  (define (fresh-names e)
    (define acc '())
    (let walk ([e e])
      (match e
	[(list* (or 'let 'let* 'letrec) (? list? bs) _)
	 (for ([b bs]) (match b [(list x (? fresh-vector?)) (set! acc (cons x acc))] [_ (void)]))]
	[(list 'define (? symbol? x) (? fresh-vector?)) (set! acc (cons x acc))]
	[_ (void)])
      (map-subexprs (lambda (x) (walk x) x) e)
      (void))
    acc)
  (define (effects e)
    (define fresh (fresh-names e))
    (define local (names-bound-in e))
    (define acc '())
    (define (add! xs) (set! acc (union xs acc)))
    (let walk ([e e])
      (match e
	[(list* 'lambda _) (void)]
	[(list* 'define (cons _ _) _) (void)]
	[_
	 (match e
	   [(list 'set! x _) (add! (list x))]
	   [(list* (or 'vector-set! 'vector-fill! 'vector-map! 'set-car! 'set-cdr! 'hash-set! 'mat-set!) x _)
	    (unless (memq (vref-root x) fresh) (add! '(%vec)))]
	   [(list* (or 'display 'newline 'write 'print 'error) _) (add! '(%io))]
	   [(list* 'force _) (add! closure-effects)]
	   [(list* (? pair?) _) (add! closure-effects)]
	   [(list* (? symbol? h) _)
	    (cond [(hash-ref table h #f) => add!]
		  [(binding-op? h) (add! '(%vec))])
	    (when (hash-ref bound h #f) (add! closure-effects))]
	   [_ (void)])
	 (map-subexprs (lambda (x) (walk x) x) e)
	 (void)]))
    (filter (lambda (x) (not (memq x local))) acc))
  (define (seen-by? e eff)		; does E's value depend on EFF?
    (match e
      [(? symbol?) (and (memq e eff) #t)]
      [(? (lambda (x) (not (pair? x)))) #f]
      [(list* (or 'quote 'lambda 'vector-length) _) #f]
      [(list* (or 'vector-ref 'list-ref 'car 'cdr 'hash-ref 'hash-count 'hash-has-key? 'string-ref 'vector-copy) es)
       (or (and (memq '%vec eff) #t) (ormap (lambda (x) (seen-by? x eff)) es))]
      [(list* (? symbol? h) es)
       (or (and (or (hash-has-key? table h) (hash-ref bound h #f)) #t)
	   (and (list? es) (ormap (lambda (x) (seen-by? x eff)) es)))]
      [_ #t]))
  (define not-a-call
    '(quote quasiquote lambda define let let* letrec letrec* do cond case if when unless begin and or not set!
      delay force make-promise display newline memo-call memo-range cons-stream))
  ;; HEADER?: inside a step or the test of a do, where the statements a
  ;; let* needs have no place: a begin with defines, one C++ expression
  (define (in-order e loops [header? #f])
    (match e
      [(list* 'let (? symbol? n) _) (map-subexprs (lambda (x) (in-order x (cons n loops) header?)) e)]
      [(list* 'do (? list? bs) (cons t rs) (? list? body))
       #:when (list? rs)
       `(do ,(map (lambda (b)
		    (if (and (pair? b) (pair? (cdr b)))
			(list* (car b) (in-order (cadr b) loops header?)
			       (map (lambda (x) (in-order x loops #t)) (cddr b)))
			b)) bs)
	    (,(in-order t loops #t) ,@(map (lambda (x) (in-order x loops header?)) rs))
	  ,@(map (lambda (x) (in-order x loops header?)) body))]
      ;; the row written, (vector-set! (vector-ref m i) j x): its index
      ;; is evaluated before J and X
      [(list (and h (or 'vector-set! 'vector-fill!)) (list 'vector-ref m i) rest ...)
       #:when (let ([effs (map effects rest)])
		(ormap (lambda (eff) (and (pair? (remq '%io eff)) (seen-by? i (remq '%io eff)))) effs))
       (let ([a (gensym 'arg)])
	 (in-order (if header?
		       `(begin (define ,a ,i) (,h (vector-ref ,m ,a) ,@rest))
		       `(let* ((,a ,i)) (,h (vector-ref ,m ,a) ,@rest)))
		   loops header?))]
      [(list* (? symbol? h) (? list? args))
       #:when (and (pair? args) (pair? (cdr args)) (not (memq h not-a-call)))
       (let* ([args (map (lambda (x) (in-order x loops header?)) args)]
	      [effs (map effects args)]
	      [n (length args)]
	      ;; the vector written is a place, not a value
	      [place? (lambda (i) (and (= i 0) (memq h '(vector-set! vector-ref hash-set! hash-ref vector-fill!)) #t))]
	      [need? (lambda (i)
		       (and (not (place? i))
			    (for/or ([ej effs] [j n] #:unless (= i j))
			      (and (pair? ej)
				   (or (pair? (list-ref effs i))
				       (and (pair? (remq '%io ej)) (seen-by? (list-ref args i) (remq '%io ej))))))))])
	 (cond
	   [(or (memq h loops) (andmap null? effs) (not (ormap need? (range n)))) (cons h args)]
	   [else
	    (let* ([lst (apply max (filter (lambda (i) (pair? (list-ref effs i))) (range n)))]
		   [bs (for/list ([a args] [i n]
				  #:when (and (<= i lst) (not (place? i))
					      (or (pair? (list-ref effs i)) (need? i))))
			 (cons i (list (gensym 'arg) a)))])
	      (if (null? bs)
		  (cons h args)
		  (let ([call `(,h ,@(for/list ([a args] [i n]) (cond [(assv i bs) => cadr] [else a])))])
		    (if header?
			`(begin ,@(map (lambda (b) (cons 'define (cdr b))) bs) ,call)
			`(let* ,(map cdr bs) ,call)))))]))]
      [_ (map-subexprs (lambda (x) (in-order x loops header?)) e)]))
  (for-each collect forms)
  (for* ([f forms] [x (names-bound-in f)]) (hash-set! bound x #t))
  ;; a top-level function's own name is no closure
  (for ([f forms]) (match f [(list* 'define (cons n _) _) (hash-remove! bound n)] [_ (void)]))
  (for ([b bodies]) (when (car b) (hash-set! table (car b) '())))
  (define values-used
    (let ([h (make-hasheq)])
      (for ([f forms])
	(let walk ([e f])
	  (map-subexprs (lambda (x) (if (symbol? x) (hash-set! h x #t) (walk x)) x) e)
	  (void)))
      h))
  (let loop ()
    (define before (list (hash-copy table) closure-effects))
    (for ([b bodies])
      (let ([eff (effects `(let ,(map (lambda (p) (list p 0)) (param-names (cadr b))) ,@(caddr b)))])
	(when (car b) (hash-update! table (car b) (lambda (o) (union eff o))))
	(when (or (not (car b)) (hash-ref values-used (car b) #f))
	  (set! closure-effects (union eff closure-effects)))))
    (unless (and (= (length closure-effects) (length (cadr before)))
		 (for/and ([(k v) table]) (= (length v) (length (hash-ref (car before) k)))))
      (loop)))
  (if (and (null? closure-effects) (for/and ([(k v) table]) (null? v))
	   (not (sexp-has? prog '(set! vector-set! hash-set!))))
      prog
      (with-forms prog (map (lambda (f) (in-order f '())) forms))))

;; Two names of one function, or one of them the program's, that C++
;; would spell alike -- a-b and a_b, ok and ok! -- and functions named
;; like one of <math.h>: the later one gets another name.
;;[ja] C++ で同じ綴りになる名前(a-b と a_b など)と、<math.h> の関数と同名の
;;[ja] 関数を改名する。
(define math-h-functions
  '(gamma lgamma tgamma j0 j1 jn y0 y1 yn erf erfc cbrt hypot fma fmin fmax fmod fdim logb scalb
    significand drem remquo ldexp frexp modf ilogb pow pow10 exp2 exp10 expm1 log2 log10 log1p rint
    sinh cosh tanh asinh acosh atanh))
(define (distinct-names prog)
  (define forms (program-forms prog))
  (define (own-name f) (match f [(list* 'define (cons (? symbol? n) _) _) n] [(list* 'define (? symbol? n) _) n] [_ #f]))
  (define functions (filter-map (lambda (f) (match f [(list* 'define (cons (? symbol? n) _) _) n] [_ #f])) forms))
  (define tops (filter-map own-name forms))
  (define used (make-hash))
  (for ([x (hash-keys (all-symbols prog))]) (hash-set! used (schlep-symbol-str x) #t))
  ;; this pass is about spellings: the source's name -> its new one
  (define renamed (make-hasheq))
  (define (rename! x base)
    (unless (hash-ref renamed x #f)
      (let loop ([k 2] [s base])
	(if (hash-ref used s #f)
	    (loop (+ k 1) (format "~a_~a" base k))
	    (begin (hash-set! used s #t) (hash-set! renamed x s))))))
  (for ([n functions]) (when (memq n math-h-functions) (rename! n (format "~a_scm" n))))
  (define (clash! names)
    (define groups (make-hash))
    (for ([x names]) (hash-update! groups (schlep-symbol-str x) (lambda (l) (if (memq x l) l (append l (list x)))) '()))
    (for ([(s xs) groups] #:when (pair? (cdr xs)))
      (let ([keep (or (findf (lambda (x) (memq x tops)) xs)
		      (findf (lambda (x) (equal? (symbol->string x) s)) xs) (car xs))])
	(for ([x xs] #:unless (eq? x keep)) (rename! x (format "~a_2" s))))))
  (for ([f forms]) (clash! (map scope-spelling (append tops (names-bound-in f)))))
  (define memo (make-hasheq))		; each binding's new symbol
  (define (new x)
    (let ([s (hash-ref renamed (scope-spelling x) #f)])
      (and s (hash-ref! memo x (lambda () (scope-respell x s))))))
  (with-names new prog))

;; A lambda reads and writes a top-level variable where it is, not a
;; copy taken when the closure was made (the translator leaves such a
;; name out of the captures).  A local of the same spelling inside a
;; lambda would then be taken for it, so that local gets another name:
;;   (define total 0)
;;   (define (f total) (lambda (x) (+ x total)))  ->  (define (f total_2) (lambda (x) (+ x total_2)))
;;[ja] ラムダの中の大域変数は捕獲せずそのまま読み書きする。同じ綴りの局所変数が
;;[ja] ラムダの中にあると取り違えるので、その局所変数を改名する。
(define (locals-off-globals prog)
  (define forms (program-forms prog))
  (define globals (make-hasheq))
  (for ([f forms]) (match f [(list* 'define (? symbol? n) _) (hash-set! globals (scope-spelling n) #t)] [_ (void)]))
  (define marked (make-hasheq))
  (let walk ([e prog] [in? #f])
    (cond [(symbol? e) (when (and in? (scope-local? e) (hash-ref globals (scope-spelling e) #f)) (hash-set! marked e #t))]
	  [(and (pair? e) (eq? (car e) 'quote)) (void)]
	  [(pair? e) (let ([in? (or in? (eq? (car e) 'lambda))]) (walk (car e) in?) (walk (cdr e) in?))]
	  [else (void)]))
  ;; (the plain spelling is the global's own, so the first free is NAME_2)
  (respelled prog (lambda (x) (hash-ref marked x #f)) (lambda (x) (schlep-symbol-str (scope-spelling x)))))

;; A global defined after a function that reads it goes before the
;; first one that does, where its value is made of constants, globals
;; and functions defined by then: main's text would stand before the
;; declaration.
;;[ja] 使う関数より後ろで定義された大域変数は、値がそこまでに定義されたもの
;;[ja] だけで決まるなら、最初に読む関数の前へ移す。
(define (globals-first prog)
  (define ops '(+ - * / vector make-vector sqrt exp log abs max min quotient remainder modulo expt))
  (define (own f) (match f [(list* 'define (cons n _) _) n] [(list* 'define n _) n] [_ #f]))
  (define (free-in f tops)		; the top-level names F mentions
    (let ([syms (all-symbols (match f [(list* 'define _ b) b] [_ f]))]
	  [local (match f [(list* 'define (cons _ ps) b) (names-bound-in `(lambda ,ps ,@b))] [_ '()])])
      (filter (lambda (s) (and (memq s tops) (not (memq s local)))) (hash-keys syms))))
  (define (pure-value? v tops)
    (andmap (lambda (s) (or (memq s ops) (memq s tops))) (hash-keys (all-symbols v))))
  (define tops0 (filter-map own (program-forms prog)))
  (define assigned
    (let ([h (make-hasheq)])
      (let walk ([e (program-forms prog)])
	(match e [(list 'set! (? symbol? x) _) (hash-set! h x #t)] [_ (void)])
	(when (pair? e) (walk (car e)) (walk (cdr e))))
      h))
  ;; everything the functions FS reach
  (define (reach fs forms)
    (let grow ([seen fs])
      (let ([more (remove-duplicates
		   (append seen (append-map (lambda (n) (let ([f (findf (lambda (g) (eq? (own g) n)) forms)])
							  (if f (free-in f tops0) '()))) seen)))])
	(if (= (length more) (length seen)) seen (grow more)))))
  (define (step forms)
    (define (missing d early)
      (filter (lambda (n) (or (hash-ref assigned n #f) (not (memq n early))))
	      (reach (free-in d tops0) forms)))
    (define (movable? d)
      (match d
	[(list 'define (? symbol? _) v) (pure-value? v tops0)]
	[_ #f]))
    (define (move d at) (append (take forms at) (list d) (remq d (drop forms at))))
    (for/or ([d forms] [i (in-naturals)] #:when (movable? d))
      (let* ([prev (take forms i)]
	     [at (index-where prev (lambda (g) (memq (cadr d) (free-in g tops0))))])
	(and at
	     (andmap (lambda (g) (and (pair? g) (eq? (car g) 'define))) prev)
	     (let* ([early (filter-map own (take forms at))] [ms (missing d early)])
	       (if (null? ms)
		   (move d at)
		   ;; what it is made of first
		   (for/or ([m prev])
		     (and (memq (own m) ms) (movable? m) (null? (missing m early)) (move m at)))))))))
  (define forms
    (let loop ([forms (program-forms prog)] [k 200])
      (let ([next (and (> k 0) (step forms))]) (if next (loop next (- k 1)) forms))))
  (if (equal? forms (program-forms prog)) prog (with-forms prog forms)))

;; All of them, between resolve-scopes and unresolve-scopes (scope.scm):
;; a name is one variable there, whatever another function calls its own.
;;[ja] 上の書き換えをまとめて行う。そのあいだ名前は束縛ごとに別のシンボル。
(define (same-in-cxx prog)
  (unresolve-scopes
   (globals-first (locals-off-globals (distinct-names (order-arguments (do-results (value-or (check-written-results (check-assigned-parameters (keep-replaced-vectors (names-by-let (returned-parameters (rows-from-the-start (dynamic-when-resized (top-level-in-order (one-name-per-global (fractions-to-doubles (fold-big-constants (own-functions-apart
     (resolve-scopes prog)))))))))))))))))))))

(module+ test
  (require rackunit)
  (define (run src) (same-in-cxx src))
  ;; nothing to do: the program comes back as it was
  (let ([p '(begin (define (f x) (+ x 1)) (define (main) (display (f 2)) 0))])
    (check-equal? (run p) p))
  ;; a function under a builtin's name goes by its own: top-level, inner,
  ;; a parameter that is called, a loop; a variable of that name stays
  (check-equal? (run '(begin (define (abs x) (* x 2.0)) (define (f x) (abs (abs x)))))
                '(begin (define (abs_scm x) (* x 2.0)) (define (f x) (abs_scm (abs_scm x)))))
  (check-equal? (run '(begin (define (f x) (define (even? k) (= k 1)) (even? x)) (define (g n) (even? n))))
                '(begin (define (f x) (define (even_P_scm k) (= k 1)) (even_P_scm x)) (define (g n) (even? n))))
  (check-equal? (run '(begin (define (f v n max) (let min ((i 0) (list 0)) (if (= i n) (+ list max) (min (+ i 1) (+ list (vector-ref v i))))))))
                '(begin (define (f v n max) (let min_scm ((i 0) (list 0)) (if (= i n) (+ list max) (min_scm (+ i 1) (+ list (vector-ref v i))))))))
  (check-equal? (run '(begin (define (gcd a b) (+ a b)) (define gcd_scm 5) (define (f h) (h 1 2)) (define (g) (f gcd))))
                '(begin (define (gcd_scm_2 a b) (+ a b)) (define gcd_scm 5) (define (f h) (h 1 2)) (define (g) (f gcd_scm_2))))
  (check-equal? (run '(begin (define (f h) (h 1 2)) (define (g) (define (max a b) (- a b)) (f max)) (define (k) (f max))))
                '(begin (define (f h) (h 1 2)) (define (g) (define (max_scm a b) (- a b)) (f max_scm)) (define (k) (f max))))
  ;; ... a top-level name the translator has no meaning for stays too
  (let ([p '(begin (define (count v) (vector-length v)) (define (f v) (count v)))]) (check-equal? (run p) p))
  ;; a fraction, wherever a value stands; a quoted list stays
  (check-equal? (run '(begin (define (f x) (* 1/3 x)) (define (main) (display (f -5/4)) (display '7) (display '(1/2)) 0)))
                '(begin (define (f x) (* (/ 1.0 3) x)) (define (main) (display (f (/ -5.0 4))) (display 7) (display '(1/2)) 0)))
  ;; a second name for a top-level vector, or for a row, is the vector
  (check-equal? (run '(begin (define (f) (+ 1 (vector-ref w 0))) (define v (vector 1 2)) (define w v) (vector-set! w 0 5) (display (f))))
                '(begin (define v (vector 1 2)) (define (f) (+ 1 (vector-ref v 0))) (vector-set! v 0 5) (display (f))))
  (check-equal? (run '(begin (define m (vector (vector 1 2) (vector 3 4))) (define r (vector-ref m 1)) (vector-set! r 0 5)))
                '(begin (define m (vector (vector 1 2) (vector 3 4))) (vector-set! (vector-ref m 1) 0 5)))
  ;; ... not a number read there, a row of rows that move, a name assigned
  (for ([p '((begin (define v (vector 1 2)) (define x (vector-ref v 0)) (vector-set! v 0 5) (display x))
             (begin (define m (vector (vector 1 2) (vector 3 4))) (define r (vector-ref m 1)) (vector-set! m 1 (vector 5 6)) (display (vector-ref r 0)))
             (begin (define n 1) (define k n) (set! n 5) (display k)))])
    (check-equal? (one-name-per-global p) p))
  ;; the statements before a definition are run before it, where that can be told
  (check-equal? (run '(begin (define x 1) (set! x 5) (define n 10) (define v (make-vector (* n 2) 0.0)) (define y (+ x n)) (display y)))
                '(begin (define x 1) (define n 10) (define v (make-vector (* n 2) 0.0))
                        (define (y-value) (set! x 5) (+ x n)) (define y (y-value)) (display y)))
  (check-equal? (run '(begin (define a (+ 1 (begin (display "a") 2))) (define b (begin (display "b") 3)) (define (main) (display b) 0)))
                '(begin (define (a-value) (+ 1 (begin (display "a") 2))) (define a (a-value)) (define b 3) (define (main) (display b) 0) (display "b")))
  ;; main is called once, by C++
  (let ([p '(begin (define (main) (display 1) 0) (main))]) (check-equal? (run p) p))
  (check-equal? (run '(begin (define main (lambda () (display 1) 0)) (define (again) (main)) (again)))
                '(begin (define (main-program) (display 1) 0) (define (again) (main-program)) (again) (main-program)))
  (check-equal? (run '(begin (define (f) 2) (define (main) (display 1) 0) (main) (define k (f))))
                '(begin (define (f) 2) (define (main-program) (display 1) 0)
                        (define (k-value) (main-program) (f)) (define k (k-value)) (define (main) 0)))
  ;; a second name for a vector is bound by a let, statements before it
  (check-equal? (run '(begin (define (f w k) (define n 2) (define a (if (= k n) w (vector-ref m 1))) (define s 1.0) (vector-set! a 0 s) s)))
                '(begin (define (f w k) (define n 2) (let ((a (if (= k n) w (vector-ref m 1)))) (define s 1.0) (vector-set! a 0 s) s))))
  (check-equal? (run '(begin (define (f w) (+ 1 (let ((k 3) (a (let ((j 1)) (vector-set! w j 7.0) w)) (n (vector-ref w 1))) (vector-ref a n))))))
                '(begin (define (f w) (+ 1 (let ((j 1)) (vector-set! w j 7.0) (let ((k 3) (a w) (n (vector-ref w 1))) (vector-ref a n)))))))
  (check-equal? (run '(begin (define (f w) (let* ((a (do ((i 0 (+ i 1))) ((= i 3) w) (vector-set! w i 1.0))) (n (vector-ref a 1))) (vector-set! a n 2.0) 0))))
                '(begin (define (f w) (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! w i 1.0)) (let* ((a w) (n (vector-ref a 1))) (vector-set! a n 2.0) 0))))
  ;; a vector is handed on by its name, what stands before it evaluated first
  (check-equal? (run '(begin (define (g x v) (vector-set! v 0 x)) (define (f w k) (vector-ref (vector-ref (begin (g 1.0 w) w) k) 1) (g k (begin (display 1) w)) k)))
                '(begin (define (g x v) (vector-set! v 0 x)) (define (f w k) (g 1.0 w) (vector-ref (vector-ref w k) 1) (display 1) (g k w) k)))
  (check-match (run '(begin (define (g x v) (vector-set! v 0 x)) (define (f w) (g (vector-ref w 0) (let ((j 1)) (vector-set! w j 7.0) w)) 0)))
               `(begin ,_ (define (f w) (let ((,arg (vector-ref w 0))) (let ((j 1)) (vector-set! w j 7.0) (g ,arg w))) 0)))
  ;; ... not a number, a vector made there, or one the definitions before it use
  (for ([p '((begin (define (f v) (define s (vector-ref v 0)) (define u (make-vector 3 s)) (let ((x (begin (vector-set! v 0 1) (vector-ref v 1)))) (+ x (vector-ref u 0)))))
             (begin (define (f v) (define (g i) (vector-ref a i)) (define a v) (g (vector-ref a 0)))))])
    (check-equal? (run p) p))
  ;; a function called gives a variable, or a row's place, another vector
  ;; while a name stands for the old one: the name gets a copy
  (define (kept . forms) (cdr (run (cons 'begin forms))))
  (define (warned . forms)
    (define said (open-output-string))
    (parameterize ([current-error-port said]) (run (cons 'begin forms)))
    (map (lambda (l) (car (regexp-match #rx"^warning: .*(is a copy of|stands for) [^,]*" l)))
         (filter (lambda (l) (regexp-match? #rx"another vector" l)) (string-split (get-output-string said) "\n"))))
  (define-syntax-rule (check-kept (before ...) after ...) (check-equal? (kept 'before ...) '(after ...)))
  (define new-g '(define (new! x) (set! g (make-vector 5 x))))
  (check-equal? (kept '(define g (make-vector 5 1.0)) new-g
                      '(define (f v) (new! 2.0) (vector-ref v 0))
                      '(define (h) (f g))
                      '(define (k) (let ((v g)) (new! 3.0) (vector-ref v 0)))
                      ;; not used again, or a number read before it
                      '(define (k2) (let ((v g)) (vector-set! v 0 1.0) (new! 3.0)))
                      '(define (k3) (let ((x (vector-ref g 0))) (new! 3.0) x)))
                `((define g (make-vector 5 1.0)) ,new-g
                  (define (f v) (new! 2.0) (vector-ref v 0))
                  (define (h) (f (vector-copy g)))
                  (define (k) (let ((v (vector-copy g))) (new! 3.0) (vector-ref v 0)))
                  (define (k2) (let ((v g)) (vector-set! v 0 1.0) (new! 3.0)))
                  (define (k3) (let ((x (vector-ref g 0))) (new! 3.0) x))))
  ;; ... a row, unless another one is replaced, or one it was put into before
  (check-kept ((define m (make-vector 3 (make-vector 5 0.0)))
               (define (row! m k) (vector-set! m k (make-vector 5 2.0)) (vector-set! (vector-ref m k) 0 1.0))
               (define (f) (let ((r (vector-ref m 1)) (s (vector-ref m 2))) (row! m 1) (+ (vector-ref r 0) (vector-ref s 0)))))
              (define m (make-vector 3 (make-vector 5 0.0)))
              (define (row! m k) (vector-set! m k (make-vector 5 2.0)) (vector-set! (vector-ref m k) 0 1.0))
              (define (f) (let ((r (vector-copy (vector-ref m 1))) (s (vector-ref m 2))) (row! m 1) (+ (vector-ref r 0) (vector-ref s 0)))))
  ;; ... in a loop, a closure, an index; a list
  (check-kept ((define (f w l)
                 (let ((new! (lambda () (set! w (make-vector 3 7.0)) (set! l (list 1 2)))))
                   (do ((k 0 (+ k 1)) (x w)) ((= k 2)) (new!) (vector-ref x 0))
                   (let loop ((k 0) (x w)) (if (< k 2) (begin (new!) (loop (+ k 1) x)) (vector-ref x 0)))
                   (let ((x w)) (let ((get (lambda () (vector-ref x 0)))) (new!) (get)))
                   (vector-ref w (begin (new!) 1))
                   (let ((x l)) (new!) (car x)))))
              (define (f w l)
                (let ((new! (lambda () (set! w (make-vector 3 7.0)) (set! l (list 1 2)))))
                  (do ((k 0 (+ k 1)) (x (vector-copy w))) ((= k 2)) (new!) (vector-ref x 0))
                  (let loop ((k 0) (x (vector-copy w))) (if (< k 2) (begin (new!) (loop (+ k 1) x)) (vector-ref x 0)))
                  (let ((x (vector-copy w))) (let ((get (lambda () (vector-ref x 0)))) (new!) (get)))
                  (vector-ref (vector-copy w) (begin (new!) 1))
                  (let ((x (vector-copy l))) (new!) (car x)))))
  ;; ... by a function that a variable or a test gives; read by a promise
  (check-equal? (kept '(define g (make-vector 5 1.0)) new-g '(define hook new!)
                      '(define (f v c) ((if c new! hook) 2.0) (vector-ref v 0))
                      '(define (h v) (let ((p (delay (vector-ref v 0)))) (hook 3.0) (force p)))
                      '(define (k c) (f g c) (h g)))
                `((define g (make-vector 5 1.0)) ,new-g (define hook new!)
                  (define (f v c) ((if c new! hook) 2.0) (vector-ref v 0))
                  (define (h v) (let ((p (delay (vector-ref v 0)))) (hook 3.0) (force p)))
                  (define (k c) (f (vector-copy g) c) (h (vector-copy g)))))
  ;; ... and where the vector is written as well, a warning
  (check-equal? (warned '(define m (make-vector 3 (make-vector 5 0.0))) '(define g (make-vector 5 1.0)) new-g
                        '(define (row! k) (vector-set! m k (make-vector 5 2.0)))
                        '(define (f v) (vector-set! v 0 5.0) (new! 2.0) (vector-ref v 0))
                        '(define (h i) (f g) (let ((r (vector-ref m i))) (row! (+ i 1)) (vector-set! r 0 5.0) 0))
                        '(define (k) (let ((r (vector-ref m 0))) (row! 1) (vector-set! r 0 5.0) 0)))
                '("warning: v of f is a copy of g" "warning: r stands for a row of m"))
  ;; an accessor is read in place, a top-level vector's too
  (check-equal? (run '(begin (define g (vector (vector 1 2) (vector 3 4)))
                             (define (row i) (vector-ref g i))
                             (define (main) (vector-set! (row 1) 0 9) 0)))
                '(begin (define g (vector (vector 1 2) (vector 3 4)))
                        (define (row i) (vector-ref g i))
                        (define (main) (vector-set! (vector-ref g 1) 0 9) 0)))
  ;; ... and a local of that spelling makes way
  (check-equal? (run '(begin (define g (vector (vector 1 2) (vector 3 4)))
                             (define (row i) (vector-ref g i))
                             (define (f g) (vector-set! (row 0) 0 g) g)))
                '(begin (define g (vector (vector 1 2) (vector 3 4)))
                        (define (row i) (vector-ref g i))
                        (define (f g_2) (vector-set! (vector-ref g 0) 0 g_2) g_2)))
  ;; a function that returns its argument after working on it
  (check-equal? (run '(begin (define (inc! v) (vector-set! v 0 1) v)
                             (define (main) (let ((a (vector 0))) (let ((w (inc! a))) (vector-set! w 0 5)) 0))))
                '(begin (define (inc! v) (vector-set! v 0 1) 0)
                        (define (main) (let ((a (vector 0))) (begin (inc! a) (let ((w a)) (vector-set! w 0 5))) 0))))
  ;; the v of another function is another variable: a number stays one
  (check-equal? (run '(begin (define (keep v) (vector-set! v 0 1) v)
                             (define (id v) v)
                             (define (main) (let ((a (vector 0))) (keep a) (display (id 3)) 0))))
                '(begin (define (keep v) (vector-set! v 0 1) 0)
                        (define (id v) v)
                        (define (main) (let ((a (vector 0))) (keep a) (display (id 3)) 0))))
  ;; one of two arguments: a copy in C++, so a write through it stops
  ;; the translation; a read does not
  (check-exn #rx"pick returns a vector that was there before"
             (lambda () (run '(begin (define (pick a b c) (if c a b))
                                     (define (main) (let ((a (vector 1)) (b (vector 2))) (vector-set! (pick a b #t) 0 9) 0))))))
  (check-not-exn
   (lambda () (run '(begin (define (pick a b c) (if c a b))
                           (define (main) (let ((a (vector 1)) (b (vector 2))) (display (vector-ref (pick a b #t) 0)) 0))))))
  ;; such a call written as an argument: the call first, then the name
  (check-equal? (run '(begin (define (inc! v) (vector-set! v 0 1) v)
                             (define (put! v x) (vector-set! v 1 x))
                             (define (main) (let ((a (vector 0 0))) (inc! (inc! a)) (put! (inc! a) 6) 0))))
                '(begin (define (inc! v) (vector-set! v 0 1) 0)
                        (define (put! v x) (vector-set! v 1 x))
                        (define (main) (let ((a (vector 0 0))) (begin (inc! a) (inc! a)) (begin (inc! a) (put! a 6)) 0))))
  ;; a vector assigned to another name is one vector in Scheme and a
  ;; copy in C++: an error when a write could tell
  (check-exn #rx"makes w the vector v in Scheme"
             (lambda () (run '(begin (define (main) (let ((v (vector 0)) (w (vector 1))) (set! w v) (vector-set! v 0 5) (vector-ref w 0)))))))
  (check-exn #rx"makes r that row in Scheme"
             (lambda () (run '(begin (define (main) (let ((m (vector (vector 1) (vector 2))) (r (vector 0))) (set! r (vector-ref m 1)) (vector-set! r 0 9) 0))))))
  ;; ... two vectors exchanged, numbers, and a row moved along its array pass
  (check-not-exn
   (lambda () (run '(begin (define (main) (let ((a (vector 1)) (b (vector 2))) (vector-set! a 0 3) (let ((t a)) (set! a b) (set! b t)) (vector-ref a 0)))))))
  (check-not-exn
   (lambda () (run '(begin (define (main) (let ((v (vector 1 2)) (s 0) (best 0)) (vector-set! v 0 3) (set! s (vector-ref v 0)) (set! best s) best))))))
  (check-not-exn
   (lambda () (run '(begin (define (main) (let ((m (vector (vector 1) (vector 2)))) (let ((r (vector-ref m 0))) (set! r (vector-ref m 1)) (vector-set! r 0 9)) 0))))))
  ;; a vector of numbers given its rows later is made of rows
  (check-equal? (run '(begin (define (mk n k) (let ((m (make-vector n 0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector k 1.5))) (vector-length m)))))
                '(begin (define (mk n k) (let ((m (make-vector n (make-vector k 1.5)))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! m i (make-vector k 1.5))) (vector-length m)))))
  ;; a local inside a lambda spelled like a top-level variable makes way
  (check-equal? (run '(begin (define total 0)
                             (define (mk total) (lambda (x) (+ x total)))
                             (define (bump! x) (set! total (+ total x)))))
                '(begin (define total 0)
                        (define (mk total_2) (lambda (x) (+ x total_2)))
                        (define (bump! x) (set! total (+ total x)))))
  ;; a vector parameter given another vector would overwrite the caller's
  (check-exn #rx"assigns a parameter that is a vector"
             (lambda () (run '(begin (define (f v) (set! v (make-vector 3 9)) (vector-ref v 0))))))
  (check-not-exn
   (lambda () (run '(begin (define (f n v) (set! n (* n 2)) (vector-set! v 0 n) n)))))
  ;; a constant-length vector assigned one of another length is dynamic
  (check-equal? (run '(begin (define (main) (let ((v (make-vector 2 1))) (set! v (make-vector 5 0)) (vector-length v)))))
                '(begin (define (main) (let ((v (make-vector (+ 0 2) 1))) (set! v (make-vector (+ 0 5) 0)) (vector-length v)))))
  (let ([p '(begin (define (main) (let ((v (make-vector 2 1))) (set! v (make-vector 2 0)) (vector-length v))))])
    (check-equal? (run p) p))
  ;; a builtin is not the local that another function calls the same
  (check-equal? (run '(begin (define (f max a) (max a 1))
                             (define (g a b) (+ (min a b) (max a b)))))
                '(begin (define (f max_scm a) (max_scm a 1))
                        (define (g a b) (+ (min a b) (max a b)))))
  ;; marks for 64-bit elements, one per variable
  (let-values ([(p names) (note-big-elements
                           '(begin (define (f) (let ((v (vector 1 5000000000))) (vector-ref v 1)))
                                   (define (g) (let ((v (vector 1 2))) (vector-ref v 1)))))])
    (check-equal? names '(v_i64))
    (check-equal? p '(begin (define (f) (let ((v_i64 (vector 1 5000000000))) (vector-ref v_i64 1)))
                            (define (g) (let ((v (vector 1 2))) (vector-ref v 1)))))))
