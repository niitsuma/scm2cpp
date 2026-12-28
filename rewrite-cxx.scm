#lang racket
;;;; What C++ would read differently.
;;;;
;;;; Source-to-source passes over the expanded program, run before
;;;; anything else looks at it: each writes a form whose meaning C++
;;;; would change as Scheme that means the same in both, and leaves a
;;;; program alone unless it has the form in question.  same-in-cxx is
;;;; all of them in order:
;;;;
;;;;   defined-once            a name the top level defines twice: refused
;;;;   own-functions-apart     a function under a builtin's name, (define (max a b) ..)
;;;;   fold-big-constants      constant arithmetic beyond 32 bits
;;;;   fractions-to-doubles    an exact fraction, 1/3: a division of ints
;;;;   one-name-per-global     a second name for a top-level vector: a copy
;;;;   top-level-in-order      a definition after a statement of the top
;;;;                           level, a main that the program calls
;;;;   dynamic-when-resized    a constant-length vector assigned another length
;;;;   rows-from-the-start     a vector of numbers given rows later
;;;;   idle-sets-out           (set! x x), or a second (set! x a): no other vector for x
;;;;   returned-parameters     a function handing back its own argument
;;;;   copies-where-made       a copy of a vector made on the spot, or of a choice
;;;;   names-by-let            a name for a vector that is there already
;;;;   keep-replaced-vectors   ... where a function called puts another one
;;;;   assigned-parameters     a vector parameter that is assigned: a variable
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
         list-elements tables-by-name idle-sets-out own-functions-apart fold-big-constants fractions-to-doubles one-name-per-global top-level-in-order dynamic-when-resized rows-from-the-start returned-parameters names-by-let keep-replaced-vectors assigned-parameters moving-assignments value-or do-results
         by-rounds? order-arguments effects-in distinct-names locals-off-globals globals-first
         ;; small readers of forms the translator shares
         vref-root vref-depth may-be-same? puts-another? fresh-vector? sexp-has? flatten-symbols param-names names-bound-in
         walk-forms walk-in-order map-subexprs program-forms with-forms with-names value-tails vector-variables vector-operators
         list-operators made-list? table-operators made-table?)

;; (vector-set! (vector-ref m i) j x) writes m: the root of the chain,
;; and how many levels down
;;[ja] vector-ref の連なりの根と深さ。
(define (vref-root x)
  (match x [(or `(vector-ref ,y ,_) `(scm2cpp-unbox ,y)) (vref-root y)] [_ x]))	; a box goes by its name
(define (vref-depth x)
  (match x [`(vector-ref ,y ,_) (+ 1 (vref-depth y))] [_ 0]))
(define (vref-path x)			; the indexes on the way
  (match x [`(vector-ref ,y ,i) (append (vref-path y) (list i))] [`(scm2cpp-unbox ,y) (vref-path y)] [_ '()]))
(define (may-be-same? i j) (not (and (number? i) (number? j) (not (= i j)))))	; two indexes
;; Does the statement S, (vector-set! A I V) or (vector-fill! A V), put
;; another vector at the place P of the same root, or at one above it?
;; (vector-set! m 1 v) leaves (vector-ref m 0) where it is.
;;[ja] 文 S が場所 P(根は同じ)か、その上の場所に別のベクタを入れるか。添字が違う数なら別の場所。
(define (puts-another? s p)
  (match-define (list* head a rest) s)
  (and (<= (+ 1 (vref-depth a)) (vref-depth p))
       (for/and ([i (append (vref-path a) (if (eq? head 'vector-set!) (list (car rest)) '()))] [j (vref-path p)])
	 (may-be-same? i j))))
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

;; A second definition of a name at the top level gives the variable another
;; value in Scheme; C++ has one definition of a name, and no pass below
;; expects two.
;;[ja] 同じ名前の 2 つ目の定義は、Scheme では代入になる。C++ には無いので、はっきり断る。
(define (defined-once prog)
  (define twice
    (check-duplicates (filter-map (lambda (f) (match f [(list* 'define (or (cons (? symbol? n) _) (? symbol? n)) _) n] [_ #f])) (program-forms prog))))
  (when twice (error 'scm2cpp "~a is defined twice; one of the two needs another name" twice))
  prog)

;; (cadr l) is (list-ref l 1), and so on, unless the program has a function
;; of that name; a list spelled out by cons, (cons a (cons b '())), or
;; quoted, '(1 2 x), is (list a b), (list 1 2 'x); and (eq? l '()) asks
;; (null? l).  Any other '() is a list of nothing knows what, and stops
;; the translation.
;;[ja] cadr などは list-ref / list-tail で書く(プログラムが自分で定義していなければ)。
;;[ja] (cons a (cons b '())) は (list a b) と、'(1 2 x) は (list 1 2 'x) と、(eq? l '()) は (null? l) と書く。
;;[ja] それ以外の '() は、何のリストか分からないので翻訳を止める。
(define (list-elements e)
  (define (as op k) (lambda (l) `(,op ,l ,k)))
  (define (quoted d) (cond [(pair? d) (cons 'list (map quoted d))] [(or (symbol? d) (null? d)) `(quote ,d)] [else d]))
  (define short (hash 'cadr (as 'list-ref 1) 'caddr (as 'list-ref 2) 'cadddr (as 'list-ref 3) 'cddr (as 'list-tail 2) 'cdddr (as 'list-tail 3)))
  (define (walk e)
    (match (map-subexprs walk e)
      [(list (? symbol? h) l) #:when (and (hash-ref short h #f) (not (scope-global h))) ((hash-ref short h) l)]
      [(list 'quote (? pair? d)) #:when (and (list? d) (not (eq? (car d) 'int64-elements))) (quoted d)] ; (that is a mark)
      [(list 'cons a ''()) (list 'list a)]
      [(list 'cons a (list* 'list bs)) (list* 'list a bs)]
      [(or (list (or 'eq? 'eqv? 'equal?) l ''()) (list (or 'eq? 'eqv? 'equal?) ''() l)) (list 'null? l)]
      ['(list) ''()]
      [e e]))
  (define (typed! e around)
    (when (equal? e ''())
      (error 'scm2cpp "the empty list is a value in ~.s, and C++ has no type for its elements; let the list begin with an element" around))
    (map-subexprs (lambda (x) (typed! x e)) e)
    e)
  (typed! (walk e) e))

;; A table has no type of its own in C++: one that is made in the middle of
;; an expression gets a name, for inference to type.
;;[ja] 式の途中で作る表には名前を付ける(C++ では (make-hash) だけでは型が決まらない)。
(define (tables-by-name e)
  (define (init e) (if (equal? e '(make-hash)) e (walk e)))
  (define (binds bs) (map (lambda (b) (if (and (list? b) (= (length b) 2)) (list (car b) (init (cadr b))) (map walk b))) bs))
  (define (walk e)
    (match e
      ['(make-hash) (let ([t (gensym 'table)]) `(let ((,t (make-hash))) ,t))]
      [(list (and h (or 'define 'set!)) (? symbol? x) v) (list h x (init v))]
      [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) body) #:when (list? body) `(,h ,(binds bs) ,@(map walk body))]
      [_ (map-subexprs walk e)]))
  (walk e))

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
	  [(list 'scm2cpp-kept v) (t v)]	; a word of keep-replaced-vectors
	  [_ (list e)])))

;; A function that gives back one of its parameters gives back that
;; very vector in Scheme; a C++ function returns a copy, and a write to
;; what it returned was lost.  Two kinds are rewritten at their calls,
;; after which the names involved are aliases the rest of the translator
;; knows (references, mutation summaries, the parallel-loop test):
;;   - an accessor, whose body is a parameter or a row of one,
;;       (define (row m i) (vector-ref m i))
;;     is replaced by that expression: (row m 1) -> (vector-ref m 1), and so
;;     is a local one, whose path may start at any variable that it reads;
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
  (define local (local-functions forms))
  (define all (hash-copy defs))
  (for ([(f d) local]) (hash-set! all f d))
  (define accessors (accessors-of-vectors forms all vectors))
  (define places (returned-places forms defs vectors))
  (define called (make-hasheq))
  (define R (returns defs accessors places called))
  ;; a first pass finds the functions that are called at all: one never
  ;; called is an entry point, and keeps what it returns
  (for ([f forms]) (by-name R f #f))
  (for ([f (hash-keys places)]) (unless (hash-ref called f #f) (hash-remove! places f)))
  (define (local-accessor? f) (and (hash-ref accessors f #f) (hash-ref local f #f) #t))
  (if (and (zero? (hash-count places)) (zero? (hash-count accessors)))
      prog
      (with-forms prog
        (without-unused local-accessor?
          (for/list ([f forms])
            (match (by-name R f #f)
              [(list* 'define (cons (? symbol? n) ps) body)
               #:when (hash-ref places n #f)
               `(define (,n . ,ps)
                  ,@(zero-tails body (match (hash-ref places n)
                                       [(cons 'param k) (list-ref ps k)]
                                       [(cons 'global g) g])))]
              [g g]))))))

;; The functions defined inside others, by a define, a let or a letrec,
;; and never assigned: name -> (params . body).
(define (local-functions forms)
  (define found (make-hasheq))
  (define assigned (assigned-names forms))
  (define (found! f ps body)
    (when (and (scope-local? f) (list? ps) (andmap symbol? ps) (pair? body) (not (hash-ref assigned f #f)))
      (hash-set! found f (cons ps body))))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* 'define (cons (? symbol? f) ps) body) (found! f ps body)]
        [(list 'define (? symbol? f) (list* 'lambda ps body)) (found! f ps body)]
        [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _)
         (for ([b bs]) (match b [(list (? symbol? f) (list* 'lambda ps body)) (found! f ps body)] [_ (void)]))]
        [_ (void)])))
  found)
;; FORMS without the definitions of the local functions for which GOES? holds and that
;; nothing calls any more: they have no types
(define (without-unused goes? forms)
  (define times (make-hasheq))
  (for ([s (flatten-symbols forms)]) (hash-update! times s add1 0))
  (define (unused? f) (and (goes? f) (= 1 (hash-ref times f 0))))
  (define (stays? e)
    (match e
      [(or (list* 'define (cons (? symbol? f) _) _) (list 'define (? symbol? f) _) (list (? symbol? f) (list* 'lambda _))) (not (unused? f))]
      [_ #t]))
  (if (for/or ([(f _) times]) (unused? f))
      (let walk ([e forms])
        (match e
          [(list* 'quote _) e]
          [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) body)
           (list* h (map walk (filter stays? bs)) (map walk (filter stays? body)))]
          [(? list?) (map walk (filter stays? e))]
          [_ e]))
      forms))

;; The variables that hold vectors, as far as the forms around them
;; tell: name -> how many levels of them, 1 a vector, 2 one whose elements are
;; vectors, .. (4 stands for more).  It only decides whether to rewrite.  An
;; expression is as good as any it may come from: (vector-set! (if c a b) i x)
;; says that a and b are vectors, (vector-ref (f v) i) that what f gives is
;; one; and (total (vector-ref m i)) that m's elements are.
;;[ja] ベクタを持つ変数の表。値は段数で、1 はベクタ、2 はベクタを要素に持つベクタ。
(define vector-operators '(vector-ref vector-set! vector-length vector-fill! vector-copy))
;; (or lists, by their OPERATORS and what makes one: a level, whatever is in them)
(define (vector-variables forms defs [operators vector-operators] [fresh? fresh-vector?])
  (define arrays? (eq? operators vector-operators))
  (define levels (make-hasheq))
  (define more? #f)
  (define loops (make-hasheq))		; a named let -> its variables
  (define results (for/hasheq ([(g _) defs]) (values g (gensym 'gives)))) ; a function -> a name for what it gives
  (define (level x) (hash-ref levels x 0))
  (define (tails e)
    (for/list ([t (if (pair? e) (value-tails (list e)) (list e))])
      (match t [(cons (? symbol? g) _) (hash-ref results g t)] [_ t])))
  (define (depth e)			; the levels of E's value, as far as they are known
    (for/fold ([n 0]) ([t (tails e)])
      (max n (match t
	       [(? symbol?) (level t)]
	       [(list 'vector-ref a _) #:when arrays? (- (depth a) 1)]
	       [(or (list* 'vector vs) (list* 'make-vector _ vs)) #:when arrays? (+ 1 (apply max 0 (map depth vs)))]
	       [(list 'vector-copy v) #:when arrays? (max 1 (depth v))]
	       [(? fresh?) 1]
	       [_ 0]))))
  (define (holds! e n)			; E's value has N of them at least
    (when (<= 1 n 4)
      (for ([t (tails e)])
	(match t
	  [(? symbol?) (when (> n (level t)) (hash-set! levels t n) (set! more? #t))]
	  [(list 'vector-ref a _) #:when arrays? (holds! a (+ n 1))]
	  [(or (list* 'vector vs) (list* 'make-vector _ vs)) #:when arrays? (for ([v vs]) (holds! v (- n 1)))]
	  [(list 'vector-copy v) #:when arrays? (holds! v n)]
	  [_ (void)]))))
  (define (put! a v)			; V becomes an element of A
    (define n (max 0 (- (depth a) 1) (depth v)))
    (holds! a (+ n 1))
    (holds! v n))
  (define (bound-to! x v)               ; X is bound or set to V's value
    (when (symbol? x)
      (define n (max (level x) (depth v)))
      (holds! x n)
      (holds! v n)))
  (define (scan e)
    (match e
      [(list* 'quote _) (void)]
      [(or (list 'vector-set! a _ v) (list 'vector-fill! a v)) #:when arrays? (put! a v)]
      [(list* (? (lambda (h) (memq h operators)) _) x _) (holds! x 1)]
      [(list (or 'define 'set!) (? symbol? x) v) (bound-to! x v)]
      [(list* 'define (cons (? symbol? g) _) body) #:when (hash-ref results g #f) (bound-to! (hash-ref results g) (cons 'begin body))]
      [(or (list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _)
           (list* 'let (? symbol? _) (? list? bs) _))
       (when (symbol? (cadr e)) (hash-set! loops (cadr e) (map (lambda (b) (if (pair? b) (car b) b)) bs)))
       (for* ([b bs] #:when (and (pair? b) (list? b)) [v (cdr b)]) (bound-to! (car b) v))]
      [(list* (? symbol? g) (? list? args))
       (define ps (cond [(hash-ref defs g #f) => car] [else (hash-ref loops g '())]))
       (when (= (length ps) (length args)) (for-each bound-to! ps args))]
      [_ (void)])
    (when (and (pair? e) (not (eq? (car e) 'quote))) (scan (car e)) (scan (cdr e))))
  (let loop ()
    (set! more? #f)
    (scan forms)
    (when more? (loop)))
  levels)

;; An accessor's body is a path: a parameter or another variable, or a row
;; of one.
(define index-operators '(+ - * quotient remainder modulo min max))
(define (global-var? x) (and (symbol? x) (eq? (scope-global x) 'global)))
(define (path? e ps)
  (define (variable? x) (or (and (memq x ps) #t) (global-var? x) (scope-local? x)))
  (define (index? i)
    (match i
      [(? exact-integer?) #t]
      [(? symbol?) (variable? i)]
      [(list (? (lambda (o) (memq o index-operators)) _) xs ...) (andmap index? xs)]
      [_ #f]))
  (match e
    [(? symbol?) (variable? e)]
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
        (when (and (v? root) (or (symbol? (cadr d)) (global-var? root))) (found! f)))))	; a path of one vector is a vector, or so it may be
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

;; A copy of a vector made on the spot is as good as that vector, and a copy
;; of one or the other is one copy or the other, each of its own type in C++:
;;   (vector-copy (if c a (vector 1 2)))  ->  (if c (vector-copy a) (vector 1 2))
;;[ja] その場で作ったベクタの写しは、そのベクタでよい。どちらかを選んだものの写しは、写しのどちらかを選ぶ形にする。
(define (copies-where-made prog)
  (define (copy v)
    (define (last-copied es) (append (drop-right es 1) (list (copy (last es)))))
    (match v
      [(or (? fresh-vector?) (list* 'vector-map _)) v]
      [(list 'if c a b) `(if ,c ,(copy a) ,(copy b))]
      [(list 'cond (list cs ess ..1) ... (list 'else es ..1)) #:when (not (memq '=> (append* ess)))
       `(cond ,@(map (lambda (c es) (cons c (last-copied es))) cs ess) (else ,@(last-copied es)))]
      [(list 'begin es ..1) (cons 'begin (last-copied es))]
      [(list (and h (or 'let 'let* 'letrec)) (? list? bs) es ..1) (list* h bs (last-copied es))]
      [_ `(vector-copy ,v)]))
  (define (walk e) (match (map-subexprs walk e) [(list 'vector-copy v) (copy v)] [w w]))
  (define forms (program-forms prog))
  (if (sexp-has? forms '(vector-copy)) (with-forms prog (map walk forms)) prog))

;; (set! x E) where E comes to x itself changes nothing: E is evaluated,
;; and that is all.  Taken for a variable that is given another vector, x
;; would be a copy of what it names.  So with (let ((x a)) .. (set! x a) ..),
;; where nothing but a, which is never assigned, is given to x.
;;[ja] 値が x 自身になる (set! x E) は何も変えない。E を評価するだけにする。
;;[ja] x に入るのがいつも同じ変数 a で、a に代入がないときの (set! x a) も同じ。
(define (idle-sets-out prog)
  (define forms (program-forms prog))
  (define assigned (assigned-names forms))
  (define given (make-hasheq))          ; a variable of a let or a define -> the values that this and every set! give it
  (when (positive? (hash-count assigned))
    (define (give! x v) (when (hash-ref assigned x #f) (hash-update! given x (lambda (l) (cons v l)) '())))
    (walk-forms forms
      (lambda (e)
        (match e
          [(list 'define (? symbol? x) v) (give! x v)]
          [(list* (or 'let 'let* 'letrec 'letrec*) (list (list xs vs) ...) _) (for-each give! xs vs)]
          [_ (void)])))
    (walk-forms forms
      (lambda (e)
        (match e
          [(list 'set! (? symbol? x) v) #:when (hash-ref given x #f) (give! x v)]
          [_ (void)]))))
  (define only                          ; a variable -> the one that it is a name for all the time, or #f
    (for/hasheq ([(x vs) given])
      (define others (remq* (list x) (append-map (lambda (v) (value-tails (list v))) vs)))
      (values x (and (pair? others) (symbol? (car others)) (andmap (lambda (y) (eq? y (car others))) others)
                     (not (hash-ref assigned (car others) #f)) (car others)))))
  (define (idle x v)                    ; the names that E comes to, if they are x's vector, or number, already
    (define loops (loop-names v))
    (define tails (filter (lambda (t) (not (and (pair? t) (memq (car t) loops)))) (value-tails (list v))))
    (define names (remove-duplicates tails eq?))
    (and (andmap (lambda (t) (or (eq? t x) (and t (eq? t (hash-ref only x #f))))) names) names))
  (define (statements es) (append (filter pair? (drop-right es 1)) (take-right es 1))) ; without those that do nothing
  (define (walk e)
    (match (map-subexprs walk e)
      [(list 'set! (? symbol? x) v)
       #:when (idle x v)
       (for/fold ([v v]) ([y (idle x v)]) (car (zero-tails (list v) y)))]
      [(list* 'let (? symbol? n) bs (? pair? body)) `(let ,n ,bs ,@(statements body))]
      [(list* (and h (or 'let 'let* 'letrec 'lambda 'define)) bs (? pair? body)) `(,h ,bs ,@(statements body))]
      [(list* 'begin (? pair? body)) `(begin ,@(statements body))]
      [w w]))
  (with-forms prog (map walk forms)))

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
;; W a variable, a row, what a table, a list, a promise or a function gives,
;; or a choice of them; F a function of the program or a named let that takes a
;; vector or a table there, or a function that is a value, whose parameters are
;; C++ references that take no copy.
;; What was evaluated before the statements still is.
;; A name is one variable here, so nothing is captured by what moves.
;;[ja] もうあるベクタに付ける 2 つ目の名前は、それだけを書いた let で束縛し(出力器が参照に
;;[ja] する形)、引数に渡すベクタはその場で名前で書く。関数の中の (define a w) や、文を実行してから
;;[ja] w を返す式(begin、let、do)の値は、C++ では写しになる。
(define (names-by-let prog)
  (define forms (program-forms prog))
  (define defs (program-functions forms))
  (define vectors (vector-variables forms defs))
  (define tables (vector-variables forms defs table-operators made-table?))
  (define lists (vector-variables forms defs list-operators made-list?))
  (define assigned (assigned-names forms))
  (define (vector-name? x) (or (hash-ref vectors x #f) (hash-ref tables x #f)))
  (define bound (make-hasheq))
  (for ([x (names-bound-in (cons 'begin forms))]) (hash-set! bound x #t))
  (define rounds (make-hasheq))         ; a named let that is a function in C++, not a loop -> its variables
  (walk-forms forms
              (lambda (e)
                (match e
                  [(list 'let (? symbol? n) (list (list* xs _) ...) _ ...)
                   (hash-remove! bound n)
                   (unless (by-rounds? e) (hash-set! rounds n xs))]
                  [_ (void)])))
  (define (names-vector? v)             ; is V's value one that is there, at least by one arm?
    (ormap (lambda (t)
             (match t
               [(or (? symbol?) (list* (or 'vector-ref 'hash-ref 'memo-call 'car 'list-ref 'force) _)) #t]
               [(cons f _) (or (pair? f) (hash-ref bound f #f))]        ; a function may hand on what is there; a loop's next round is no value
               [_ #f]))
           (value-tails (list v))))
  ;; may V's value be a vector, a table or a list, as far as the names tell?
  (define (holds-one? v)
    (ormap (lambda (t) (or (not (symbol? t)) (vector-name? t) (hash-ref lists t #f))) (value-tails (list v))))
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
      [(cons (? (lambda (f) (or (pair? f) (and (hash-ref bound f #f) (hash-ref assigned f #f))))) (? list? _))
       (floated e (lambda (i) (and (> i 0) (holds-one? (list-ref e i)))) values #t)] ; the function is evaluated first
      [(list* (? symbol? f) (? list? args))
       (define params (match (hash-ref defs f #f) [(cons (? list? ps) _) ps] [_ (hash-ref rounds f '())]))
       (floated args
                (lambda (i)
                  (cond [(or (memq f vector-operators) (memq f table-operators)) (= i 0)]
                        [(pair? params) (and (< i (length params)) (vector-name? (list-ref params i)))]
                        [else (and (hash-ref bound f #f) (holds-one? (list-ref args i)))]))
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
;; a function called puts another row, for a list and a hash table.  The name
;; gets a copy: (f (vector-copy g)).  Where the vector is written as well
;; while the name is in use a copy is not the same, and there (scm2cpp-kept V)
;; says that V's place may be given another vector while the name is in use:
;; long-lived-vectors (closure-boxes.scm) makes that a box's handle, or a
;; copy where that is as good after all.
;;   A place is (X . PATH): X's vector at (x), m's row i at (m i), element j
;; of that at (m i j); an index is a number or a name nobody assigns, else
;; #f.  What a function does is a list of the places it puts something at.
;; Done at a vector's place, or above it, that replaces the vector; done
;; below, it writes it.  (X * . PATH) says that the vector at (X . PATH) is
;; put into another one, a list or a table as well: it may be written there.
;;[ja] 名前は、束縛したときにあったベクタを指す。呼び出した関数がその変数や行に別のベクタを
;;[ja] 入れると、Scheme の名前は前のベクタのままだが、C++ には前のベクタがもうない。
;;[ja] そこで名前には写しを渡す。名前を使っているあいだに書き込みもあれば、写しでは同じに
;;[ja] ならない。そこは (scm2cpp-kept V) と書いておき、箱にするか写しでよいかは後の
;;[ja] long-lived-vectors(closure-boxes.scm)が決める。
;;[ja] 場所は (変数 . 添字の列) で表し、関数がすることは「どの場所に何かを入れるか」の一覧で表す。
;;[ja] ベクタの場所かその上に入れれば差し替え、下に入れれば書き込みになる。(変数 * . 添字の列) は、そこの
;;[ja] ベクタが別の配列・リスト・表にも入ったことを表す。そちらで書かれるかもしれない。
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
    (and (eq? (car a) (car p)) (not (elsewhere? a))
         (let loop ([a (cdr a)] [p (cdr p)])
           (or (null? a) (and (pair? p) (same? (car a) (car p)) (loop (cdr a) (cdr p)))))))
  (define (elsewhere? p) (and (pair? (cdr p)) (eq? (cadr p) '*)))
  (define (elsewhere ps) (map (lambda (p) (list* (car p) '* (cdr p))) (filter (lambda (p) (not (elsewhere? p))) ps)))
  (define (known-vector? t) (and (symbol? (vref-root t)) (> (hash-ref vectors (vref-root t) 0) (vref-depth t))))
  (define (surely-same? i j) (and i (eqv? i j)))
  (define (below? p a same?) (and (> (length p) (length a)) (above? a p same?)))

  ;; what E itself does, its parts left out: (WHERE e path) gives the places,
  ;; (OF-FUNCTION f) what a function called does
  (define (done-by e where of-function)
    (define (put-elsewhere v) (elsewhere (append-map (lambda (t) (if (and t (known-vector? t)) (where t '()) '())) (value-tails (list v)))))
    (match e
      [(list 'set! (? symbol? x) v) (if (equal? (value-tails (list v)) (list x)) '() (list (list x)))]
      [(list 'vector-set! a i v) (append (put-elsewhere v) (where a (list (index i))))]
      [(or (list 'vector-fill! a v) (list 'hash-set! a _ v)) (append (put-elsewhere v) (where a (list #f)))]
      [(list* (or 'vector 'make-vector 'list 'make-list 'cons) vs) (append-map put-elsewhere vs)]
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
                        [(elsewhere? d) (let ([a (argument (car d))]) (if a (elsewhere (where a (cdr path))) '()))]
                        [(and (pair? path) (argument (car d))) => (lambda (a) (where a path))]
                        [else '()]))    ; the parameter itself: the caller does not see that
                done))
  ;; Is the vector T gives surely new, or one that has a name?  One out of a
  ;; table, a list or a function may be the vector that was there already.
  (define (another? t) (or (not (pair? t)) (fresh-vector? t) (made-list? t) (made-table? t) (pair? (spelled t '()))))
  ;; What evaluating ES does, by calls too.  What is put below a place that
  ;; surely has another vector by then does not reach the old one.  THEN gets
  ;; that, and the places that surely have another vector afterwards.
  (define (done-in es all? [then (lambda (done gone) done)])
    (define out (make-hash))
    (define (walk-all es gone) (for/fold ([gone gone]) ([e es]) (walk e gone)))
    ;; (its vectors are looked up before the rest is worked out: GONE is as
    ;; it was before the parts of E, NOW as it is after them)
    (define (itself e gone now)
      (define (new? p)
        (define q (if (elsewhere? p) (cons (car p) (cddr p)) p))
        (ormap (lambda (g) (or (below? q g surely-same?) (and (elsewhere? p) (above? g q surely-same?)))) gone))
      (define new (if (null? gone) '() (filter new? (done-by e spelled effect))))
      (for ([d (done-by e (places all?) effect)] #:unless (member d new)) (hash-set! out d #t))
      (define sure
        (match e
          [(list (or 'set! 'vector-set!) _ ... v) (if (andmap another? (value-tails (list v))) (done-by e sure-place effect) '())]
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
  ;; V, the value that a name gets: BEFORE is done while the name is still to
  ;; be used, DURING in all of its life.  HOW a round goes: 'exact at the first
  ;; name of a vector, 'later at any, 'boxes where a copy is not the same.
  ;; AT: where V's vector is
  (define (kept how v before during [at ((places #t) v '())])
    (define done (match v [(list 'scm2cpp-kept _) '()] [_ (if copied? '() (before))]))
    (define (now as) (set! copied? #t) (list as v))
    (cond
      [(not (for*/or ([p at] [d done]) (above? d p may-be-same?))) v]
      [else
       (set! found? #t)
       (define first? (let ([own (map car (spelled v '()))]) (andmap (lambda (p) (memq (car p) own)) at)))
       (define (written-by? d p)
         (if (elsewhere? d)
             (let ([d (cons (car d) (cddr d))]) (or (above? d p may-be-same?) (above? p d may-be-same?)))
             (below? d p may-be-same?)))
       (define written? (for*/or ([p at] [d (during)]) (written-by? d p)))
       (case how
         [(exact) (if (and first? (not written?)) (now 'vector-copy) v)]
         [(later) (if written? v (now 'vector-copy))]
         [else (now 'scm2cpp-kept)])]))
  (define (names-vector? v) (ormap (lambda (t) (match t [(or (? symbol?) (list 'vector-ref _ _)) #t] [_ #f])) (value-tails (list v))))
  (define (vector-name? x) (or (hash-ref vectors x #f) (hash-ref lists x #f) (hash-ref tables x #f)))
  (define (blurred done xs) (map (lambda (d) (cons (car d) (map (lambda (i) (if (memq i xs) #f i)) (cdr d)))) done))
  ;; X gets V by a let or a do, whose variables XS change from round to round;
  ;; LATER: the values of the other names, SCOPE: the forms that see X
  (define (bound how x v later scope [xs '()])
    (if (and (vector-name? x) (names-vector? v))
        (kept how v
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
          (kept how a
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
         (match (kept how a then itself (if (symbol? a) (spelled a '()) ((places #t) a '()))) ; (a name of its own has been asked about)
           [(and v (list 'scm2cpp-kept _)) #:when (not (eq? h 'vector-ref)) ; C++ works the value out first
            (let ([old (gensym 'old)]) `(let ((,old ,v)) (,h ,old ,@rest)))]
           [v (list* h v rest)])]
        [(list* (and h (or 'vector-map 'vector-for-each)) f as)
         (define (then) (done-by e (places #t) effect))
         (list* h f (map (lambda (a) (if (names-vector? a) (kept how a then then) a)) as))]
        [(list* h (? list? args)) #:when (and (not (eq? h 'force)) (pair? (calls h args))) (cons h (arguments how h args))]
        [_ e]))
    (map (lambda (f) (let walk ([e f]) (if copied? e (map-subexprs walk (here e))))) forms))
  (let round ([hows '(exact later boxes)])
    (define kept (with-names-kept (car hows)))
    (cond [copied? (values (with-forms prog kept) #t)]
          [(or (not found?) (null? (cdr hows))) (values prog #f)]
          [else (round (cdr hows))])))
(define list-operators '(car cdr cadr cddr caddr null? pair? length list-ref list-tail reverse append))
(define (made-list? v) (match v [(list* (or 'list 'cons 'make-list 'reverse 'append 'cdr 'cddr 'list-tail) _) #t] [_ #f]))
(define table-operators '(hash-ref hash-set! hash-has-key? hash-count))
(define (made-table? v) (equal? v '(make-hash)))

;; SEE! every expression of the program, an outer one first
(define (walk-forms forms see!)
  (let walk ([e (cons 'begin forms)])
    (see! e)
    (map-subexprs (lambda (x) (walk x) x) e)
    (void)))
;; (set! x y), y a vector that is there already: one vector under two
;; names in Scheme, and C++ assigns a copy.  Here are those where that is
;; as good, whatever is written then, for the program is done with the name
;; Y: it is assigned by the very next form, or is a local with a vector of
;; its own that is not read again.  Two vectors change places so, through a
;; third name.  (held-vectors.scm asks about the others, and has a box
;; where one is needed.)
;;[ja] (set! x y) で、y が前からあるベクタのとき、C++ では写しになる。y をもう使わないなら(すぐ次の文で
;;[ja] 別のものを代入するか、自分のベクタを持つ局所変数で後から読まないなら)、何が書かれても写しで同じ。
;;[ja] 3 つ目の名前を使った入れ替えがこれに当たる。ほかは held-vectors.scm が調べ、必要なら箱にする。
(define (moving-assignments forms)
  (define found '())
  (define first-value (make-hasheq))    ; a variable of a let or a define -> the expression it is bound to
  (define varying (make-hasheq))        ; the variables assigned, and those of loops
  (walk-forms forms
    (lambda (e)
      (match e
        [(list 'set! x _) (hash-set! varying x #t)]
        [(list 'define (? symbol? x) v) (hash-set! first-value x v)]
        [(or (list* 'let (? symbol? _) (? list? bs) _) (list* 'do (? list? bs) _)) (for ([b bs] #:when (pair? b)) (hash-set! varying (car b) #t))]
        [(list* (or 'let 'let* 'letrec 'letrec*) (? list? bs) _) (for ([b bs]) (match b [(list x v) (hash-set! first-value x v)] [_ (void)]))]
        [_ (void)])))
  (define bound-after (make-hasheq))    ; a local -> what followed its binding form
  (define (own-vector? y)               ; does C++ make it a value of its own?
    (let ([b (scope-binding y)] [v (hash-ref first-value y #f)])
      (and b (memq (binding-kind b) '(let define)) v (not (hash-ref varying y #f))
           (or (fresh-vector? v) (and (symbol? v) (hash-ref varying v #f))))))
  (define (dead? y after)
    (let ([stop (hash-ref bound-after y '())])
      (let loop ([a after])
        (cond [(or (null? a) (eq? a stop)) #t]
              [(reads? y (car a)) #f]
              [else (loop (cdr a))]))))
  (define (assigned-next? y after)
    (and (pair? after) (match (car after) [(list 'set! (== y eq?) z) (not (reads? y z))] [_ #f])))
  (define (moves? x t after)            ; or no copy at all
    (cond [(symbol? t) (or (eq? x t) (assigned-next? t after) (and (own-vector? t) (dead? t after)))]
          [else (not (pair? t))]))
  (walk-in-order forms
    (lambda (e after)
      (match e
        [(list 'set! (? symbol? x) v)
         (when (andmap (lambda (t) (moves? x t after)) (value-tails (list v))) (set! found (cons e found)))]
        [(or (list* 'let (? symbol? _) (? list? bs) _) (list* (or 'let 'let* 'letrec 'letrec* 'do) (? list? bs) _))
         (for ([b bs]) (when (and (pair? b) (symbol? (car b))) (hash-set! bound-after (car b) after)))]
        [_ (void)])))
  found)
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

;; A parameter is a reference in C++ when it is a vector, a list or a
;; hash table, and
;;   (define (f v) (set! v (make-vector 3 9)) ..)
;; would assign to the caller's, where Scheme only gives the name another
;; one.  Such a parameter gets a variable for a second name,
;;   (define (f v-given) (let ((v v-given)) (set! v (make-vector 3 9)) ..))
;; and whether that may be a copy is asked later (held-vectors.scm).
;; (set! v (f v)) with f handing v back is v.
;;[ja] ベクタ・リスト・ハッシュ表の仮引数は C++ では参照なので、仮引数への set! は呼び出し側の
;;[ja] ものを書き換えてしまう。別の変数で受け直す形にする。それが写しでよいかは後で
;;[ja] held-vectors.scm が調べる。
(define (assigned-parameters prog)
  (define forms (program-forms prog))
  (define assigned (assigned-names forms))
  (define containers			; those that are vectors, lists or hash tables
    (if (zero? (hash-count assigned))
	'()
	(for/list ([ops (list vector-operators list-operators table-operators)] [made? (list fresh-vector? made-list? made-table?)])
	  (vector-variables forms (program-functions forms) ops made?))))
  (define (own-name? p) (and (hash-ref assigned p #f) (ormap (lambda (t) (hash-ref t p #f)) containers)))
  (define (with-own-names ps body)	; -> (parameters . body)
    (define given (for/hasheq ([p (param-names ps)] #:when (own-name? p)) (values p (scope-respell p (format "~a-given" (scope-spelling p))))))
    (if (zero? (hash-count given))
	(cons ps body)
	(cons (with-names (lambda (p) (hash-ref given p #f)) ps)
	      `((let ,(for/list ([p (param-names ps)] #:when (hash-ref given p #f)) (list p (hash-ref given p))) ,@body)))))
  (define (walk e)
    (match (map-subexprs walk e)
      [(list* 'define (cons (? symbol? f) (? list? ps)) (? pair? body))
       (match-define (cons ps2 body2) (with-own-names ps body))
       `(define (,f ,@ps2) ,@body2)]
      [(list* 'lambda (? list? ps) (? pair? body)) (match-let ([(cons ps2 body2) (with-own-names ps body)]) `(lambda ,ps2 ,@body2))]
      [w w]))
  (if (for/or ([t containers]) (for/or ([(x _) t]) (hash-ref assigned x #f))) (with-forms prog (map walk forms)) prog))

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

;; What evaluating an expression of PROG does that another one can see: the
;; variables it assigns, %vec for a write into a container it did not make,
;; with %table where that is a hash table, %io for output.  Two procedures:
;; (effects E) is the list of these, what the functions called do included,
;; and (seen-by? E EFFECTS) asks whether E may have another value after them.
;;[ja] 式の評価が残す影響。(effects E) は、代入する変数、自分で作ったのではない配列などへの
;;[ja] 書き込み(%vec、表なら %table も)、出力(%io)の一覧で、呼ぶ関数の分も含む。(seen-by? E EFFECTS) は、
;;[ja] その影響で E の値が変わりうるか。
(define (effects-in prog)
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
      [(list 'delay v) (fn! #f '() (list v))]
      [_ (void)])
    (map-subexprs (lambda (x) (collect x) x) e)
    (void))
  (define (union a b) (remove-duplicates (append a b)))
  ;; the vectors that E makes for its own names, (name depth value first?) ..: what
  ;; the name is given, 0, first by its binding, and what is put into it as an
  ;; element, 1, ..
  (define (made-in e)
    (define acc '())
    (define (add! x depth v [first? #f]) (set! acc (cons (list x depth v first?) acc)))
    (let walk ([e e])
      (match e
	[(list* (or 'let 'let* 'letrec) (? list? bs) _)
	 (for ([b bs]) (match b [(list x (? fresh-vector? v)) (add! x 0 v #t)] [_ (void)]))]
	[(list 'define (? symbol? x) (? fresh-vector? v)) (add! x 0 v #t)]
	[(list 'set! x v) (add! x 0 v)]
	[(or (list 'vector-set! a _ v) (list 'vector-fill! a v)) (add! (vref-root a) (+ 1 (vref-depth a)) v)]
	[_ (void)])
      (map-subexprs (lambda (x) (walk x) x) e)
      (void))
    acc)
  ;; Is the vector X, a name or a row, one of those, MADE?  A row is where every
  ;; one that is put there was made for it: (let ((m (vector a b))) ..) has a and b.
  ;;[ja] 名前か行 X が、その式の中で作られたベクタか。行は、そこに入るものがすべてその場で作られたときだけ。
  (define (made-here? x made)
    (define (new? v depth)		; does V make all, down to the vectors DEPTH deep in it?
      (and (fresh-vector? v)
	   (or (zero? depth)
	       (match v
		 [(list* 'vector vs) (andmap (lambda (v) (new? v (- depth 1))) vs)]
		 [(list 'make-vector _ v) (new? v (- depth 1))]
		 [_ #f]))))
    (define puts (filter (lambda (m) (eq? (car m) (vref-root x))) made))
    (define depth (vref-depth x))
    (and (ormap cadddr puts)
	 (for/and ([m puts] #:when (<= (cadr m) depth)) (new? (caddr m) (- depth (cadr m))))))
  (define (calls-at-once? h) (memq h '(map for-each vector-map vector-for-each)))
  (define (effects e)
    (define made (made-in e))
    (define local (names-bound-in e))
    (define acc '())
    (define (add! xs) (set! acc (union xs acc)))
    (let walk ([e e])
      (match e
	[(list* (or 'lambda 'delay) _) (void)]
	[(list* 'define (cons _ _) _) (void)]
	[_
	 (match e
	   [(list 'set! x _) (add! (list x))]
	   [(list* (or 'vector-set! 'vector-fill! 'vector-map! 'set-car! 'set-cdr! 'hash-set! 'mat-set!) x _)
	    (unless (made-here? x made) (add! (if (eq? (car e) 'hash-set!) '(%vec %table) '(%vec))))]
	   [(list* (or 'display 'newline 'write 'print 'error) _) (add! '(%io))]
	   [(list* 'force _) (add! closure-effects)]
	   [(list* (? calls-at-once?) (list* 'lambda _ body) _) (for-each walk body)]
	   [(list* (? calls-at-once?) f _) (add! (if (symbol? f) (hash-ref table f closure-effects) closure-effects))]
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
      [(list* (or 'quote 'lambda 'delay) _) #f]
      [(list 'vector-length (? symbol? v)) (seen-by? v eff)]
      [(list* (or 'vector-ref 'list-ref 'car 'cdr 'hash-ref 'hash-count 'hash-has-key? 'string-ref 'vector-copy 'scm2cpp-kept) es)
       (or (and (memq '%vec eff) #t) (ormap (lambda (x) (seen-by? x eff)) es))]
      [(list* (? calls-at-once?) (list* 'lambda _ body) es) (ormap (lambda (x) (seen-by? x eff)) (append body es))]
      [(list* (? symbol? h) es)
       (or (and (or (hash-has-key? table h) (hash-ref bound h #f) (calls-at-once? h)) #t)
	   (and (list? es) (ormap (lambda (x) (seen-by? x eff)) es)))]
      [_ #t]))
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
  (values effects seen-by?))

;; A named let of which C++ makes a loop: it is called again in one place, the
;; last thing of a round, and works out the new values one after the other.
;; Any other is a function, and its calls are calls.
;;[ja] C++ でループになる名前付き let か。次の回の呼び出しが 1 か所だけで、回の最後にあるもの。
;;[ja] それ以外は再帰する関数になる。
(define (by-rounds? e)
  (match e
    [(list 'let (? symbol? f) (list (list xs _) ...) (list 'if test arms ...))
     (define (free? x) (not (sexp-has? x (list f))))
     (define (again? x) (and (list? x) (pair? x) (eq? (car x) f) (= (length (cdr x)) (length xs)) (free? (cdr x))))
     (define (literal? x) (or (number? x) (boolean? x) (string? x)))
     (and (free? test)
	  (match arms
	    [(or (list (? again?) (? free?)) (list (? free?) (? again?))) #t]
	    [(list (list 'begin (? free?) ... (? again?)) (? literal?) ...) #t]
	    [_ #f]))]
    [_ #f]))

;; Scheme (Racket) evaluates arguments from left to right; C++ leaves the
;; order open, and evaluates the right side of an assignment first.  A
;; call whose arguments affect one another gets them bound in order:
;;   (g (tick) (tick))  ->  (let* ((a (tick)) (b (tick))) (g a b))
;;[ja] 引数の評価順。C++ では不定なので、副作用が互いに影響する引数だけ
;;[ja] let* で左から順に束縛する。影響しなければ何も変えない。
(define (order-arguments prog)
  (define-values (effects seen-by?) (effects-in prog))
  (define not-a-call
    '(quote quasiquote lambda define let let* letrec letrec* do cond case if when unless begin and or not set!
      delay force make-promise display newline memo-call memo-range cons-stream))
  ;; A vector or a table that a table, a list or a function gives: may X be
  ;; another one after EFF?  (keep-replaced-vectors has seen to the variables
  ;; and the rows.)  What is written into a vector changes no table.
  ;;[ja] 表・リスト・関数から取り出すベクタや表 X が、影響 EFF の後では別のものになりうるか。
  (define (another-after? x eff)
    (define changes (remq '%io (if (or (memq '%table eff) (sexp-has? x '(vector-ref))) eff (remq '%vec eff))))
    (and (pair? x) (not (symbol? (vref-root x))) (not (fresh-vector? x)) (null? (effects x)) (pair? changes) (seen-by? x changes)))
  ;; Has the Ith of ARGS, which do what EFFS says, to be evaluated in its turn,
  ;; as what it does or its value depends on another one?
  (define (order-matters? args effs i)
    (for/or ([eff effs] [j (in-naturals)] #:unless (= i j))
      (define changes (remq '%io eff))
      (and (pair? eff) (or (pair? (list-ref effs i)) (and (pair? changes) (seen-by? (list-ref args i) changes))))))
  ;; ... or after all that writes a vector, as it gets a copy of one (copies?)?
  (define (after-writes? args effs i put?)
    (and (copies? (list-ref args i) put?)
	 (for/or ([eff effs] [j (in-naturals)] #:unless (= i j)) (memq '%vec eff))))
  ;; What the call CALL makes of ARGS has in the place of each argument that has
  ;; to be evaluated before the call a name.  (PLACE? i): the Ith is no value.
  ;; HEADER?: inside a step or the test of a do, where numbers get their names
  ;; by a begin with defines, one C++ expression; a define would make a copy
  ;; of a vector that is there already.  (HOLDS? i): the Ith may be a vector.
  ;; (PUT? i): it goes into an array, a list or a table.
  ;;[ja] 呼び出し CALL の引数のうち、順に評価しておくべきものに名前を付ける。
  (define (called call args header? [place? (lambda (i) #f)] [holds? (lambda (i) #t)] [put? (lambda (i) #f)])
    (define effs (map effects args))
    (define (matters? i) (and (not (place? i)) (order-matters? args effs i)))
    (define late? (for/or ([i (length args)]) (and (not (matters? i)) (after-writes? args effs i (put? i)))))
    (define after				; from there on nothing is left to be seen
      (if late? (length args) (for/last ([eff effs] [i (in-naturals 1)] #:when (pair? eff)) i)))
    (define names
      (if (or late? (ormap matters? (range (length args))))
	  (for/list ([eff effs] [i (in-naturals)])
	    (and (< i after) (not (place? i)) (or (pair? eff) (matters? i)) (gensym 'arg)))
	  (map (lambda (_) #f) args)))
    (define bs (for/list ([x names] [a args] #:when x) (list x a)))
    (define e (call (map (lambda (x a) (or x a)) names args)))
    (cond [(null? bs) e]
	  [(and header? (not (for/or ([x names] [a args] [i (in-naturals)]) (and x (holds? i) (names-vector? a)))))
	   `(begin ,@(map (lambda (b) (cons 'define b)) bs) ,e)]
	  [else `(let* ,bs ,e)]))
  ;; Is V's value one that is there already, if it is a vector?
  (define (names-vector? v)
    (for/or ([t (value-tails (list v))])
      (match t
	[(or (? symbol?) (list* (or 'vector-ref 'hash-ref 'memo-call 'car 'cadr 'caddr 'list-ref 'force) _)) #t]
	[(cons f _) (or (pair? f) (hash-ref functions f #f) (scope-local? f))]
	[_ #f])))
  (define functions (program-functions (program-forms prog)))
  (define vectors (vector-variables (program-forms prog) functions))
  (define lists (vector-variables (program-forms prog) functions list-operators made-list?))
  ;; Does X, or with PUT? the place it goes to, get a copy of a vector that has a
  ;; name?  In Scheme an array, a list and a table have the vector itself; in C++
  ;; they have a copy, or a box where held-vectors.scm finds that one is needed,
  ;; and what is written before X is evaluated has to be in it:
  ;;   (g (bump! v) (vector v v))  ->  (let* ((x (bump! v))) (g x (vector v v)))
  ;;[ja] X を評価すると、名前のあるベクタの写しができるか。Scheme の配列・リスト・表はベクタそのものを持つが、
  ;;[ja] C++ では写し(必要なら held-vectors.scm が箱にする)なので、先に書かれる値は先に書いておく。
  (define (copies? x put?)
    (match x
      [(? symbol?) (and put? (or (hash-ref vectors x #f) (hash-ref lists x #f)) #t)]
      [(list* (? puts-all?) es) (ormap (lambda (e) (copies? e #t)) es)]
      [(list* (or 'map 'vector-map) (list 'lambda _ _ ... e) _) (copies? e #t)]
      [(list 'if _ a b) (or (copies? a put?) (copies? b put?))]
      [(list* 'begin es) (copies? (last es) put?)]
      [_ #f]))				; (of a call, seen-by? says it)
  (define (puts-all? h) (memq h '(vector make-vector list make-list cons append)))
  ;; ... and may the Ith argument of a call of H be one?
  (define (takes-vector? h i)
    (match (hash-ref functions h #f)
      [(cons ps _) (and (< i (length ps)) (hash-ref vectors (list-ref ps i) #f))]
      [_ (not (memq h (append arithmetic-heads '(= < > <= >= zero? even? odd? negative? positive?))))]))
  ;; Is F, called, a variable's function or an array's or a table's, not one that
  ;; a call has just given?
  (define (may-be-replaced? f)
    (match f
      [(? symbol?) (not (or (memq f not-a-call) (hash-ref functions f #f)))]
      [(cons (? symbol? h) _) (not (or (memq h '(lambda let let* letrec)) (hash-ref functions h #f) (scope-local? h)))]
      [_ #f]))
  ;; LOOPS: those of which C++ makes loops (by-rounds?).  BLOCK?: E is one of
  ;; the statements of a body, where the names of a let are declarations, one
  ;; after the other
  (define (in-order e loops [header? #f] [block? #f])
    (define (sub x) (in-order x loops header?))
    (define (statements es) (map (lambda (x) (in-order x loops header? #t)) es))
    (match e
      [(? by-rounds?) (map-subexprs (lambda (x) (in-order x (cons (cadr e) loops) header?)) e)]
      ;; the first values of a named let that is a function in C++, or those of
      ;; a let in the middle of an expression, are the arguments of a call too
      [(list* 'let (? symbol? n) (list (list xs vs) ...) body)
       (called (lambda (vs) `(let ,n ,(map list xs vs) ,@(map sub body))) (map sub vs) header? (lambda (i) #f)
	       (lambda (i) (hash-ref vectors (list-ref xs i) #f)))]
      [(or (list* 'let (list (list xs vs) ...) body) (cons (list* 'lambda (? list? xs) body) (? list? vs)))
       #:when (and (not (and block? (eq? (car e) 'let))) (= (length xs) (length vs))
		   (let ([effs (map effects vs)])
		     (for/or ([i (length vs)]) (or (order-matters? vs effs i) (after-writes? vs effs i #f)))))
       (sub (car (foldr (lambda (x v es) `((let ((,x ,v)) ,@es))) body xs vs)))]
      [(list* (and h (or 'let 'let* 'letrec 'letrec*)) (? list? bs) (? list? body))
       `(,h ,(map (lambda (b) (if (pair? b) (cons (car b) (map sub (cdr b))) b)) bs) ,@(statements body))]
      [(list* (and h (or 'define 'lambda)) (? list? ps) (? list? body)) `(,h ,ps ,@(statements body))]
      [(cons 'begin (? list? es)) #:when block? (cons 'begin (statements es))]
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
      ;; ... and the vector that is written or read is fetched before the rest
      ;; (a let in any case: a define would make a copy)
      [(list (and h (or 'vector-ref 'vector-set! 'vector-fill! 'hash-ref 'hash-set! 'hash-has-key?)) x rest ...)
       #:when (another-after? x (append-map effects rest))
       (let ([a (gensym 'arg)]) (in-order `(let ((,a ,x)) (,h ,a ,@rest)) loops header?))]
      ;; ... and so is the function called, where an argument gives its place another
      [(cons (? may-be-replaced? f) (? list? args))
       #:when (let ([changes (remq '%io (append-map effects args))]) (and (pair? changes) (seen-by? f changes)))
       (let ([a (gensym 'arg)]) (in-order `(let ((,a ,f)) (,a ,@args)) loops header?))]
      [(list* (? symbol? h) (? list? args))
       #:when (and (pair? args) (pair? (cdr args)) (not (memq h not-a-call)))
       (define given (map sub args))
       ;; the vector written is a place, not a value; the one that a call
       ;; gives, which does something, has a name like any other argument
       (define (place? i)
	 (and (= i 0) (memq h '(vector-set! vector-ref hash-set! hash-ref vector-fill!)) (null? (effects (car given)))))
       (define (put? i)
	 (or (puts-all? h) (and (memq h '(vector-set! vector-fill! hash-set!)) (= i (- (length args) 1)))))
       (if (memq h loops) (cons h given) (called (lambda (args) (cons h args)) given header? place? (lambda (i) (takes-vector? h i)) put?))]
      [_ (map-subexprs sub e)]))
  (with-forms prog (map (lambda (f) (in-order f '() #f #t)) (program-forms prog))))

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
;; and functions defined by then, and no other definition that it passes
;; may change what it reads.  (One that stays is declared, extern, at the
;; head of the C++: cdefs in scm2cpp-match.scm.)
;;[ja] 使う関数より後ろで定義された大域変数は、値がそこまでに定義されたもの
;;[ja] だけで決まり、間の定義がそれを変えないなら、最初に読む関数の前へ移す。
;;[ja] (移さないものは C++ の先頭で extern と宣言する)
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
  (define functions (filter-map (lambda (f) (match f [(list* 'define (cons n _) _) n] [_ #f])) (program-forms prog)))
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
    ;; may D be worked out before the definitions PASSED?
    (define (as-good? d passed)
      (or (null? (free-in d tops0))
	  (not (for/or ([g passed]) (match g [(list 'define (? symbol?) v) (ormap (lambda (n) (memq n functions)) (hash-keys (all-symbols v)))] [_ #f])))))
    (define (move d at) (append (take forms at) (list d) (remq d (drop forms at))))
    (for/or ([d forms] [i (in-naturals)] #:when (movable? d))
      (let* ([prev (take forms i)]
	     [at (index-where prev (lambda (g) (memq (cadr d) (free-in g tops0))))])
	(and at
	     (andmap (lambda (g) (and (pair? g) (eq? (car g) 'define))) prev)
	     (let* ([early (filter-map own (take forms at))] [ms (missing d early)])
	       (if (null? ms)
		   (and (as-good? d (drop prev at)) (move d at))
		   ;; what it is made of first
		   (for/or ([m prev] [k (in-naturals)])
		     (and (memq (own m) ms) (movable? m) (null? (missing m early)) (> k at) (as-good? m (drop (take prev k) at)) (move m at)))))))))
  (define forms
    (let loop ([forms (program-forms prog)] [k 200])
      (let ([next (and (> k 0) (step forms))]) (if next (loop next (- k 1)) forms))))
  (if (equal? forms (program-forms prog)) prog (with-forms prog forms)))

;; All of them, between resolve-scopes and unresolve-scopes (scope.scm):
;; a name is one variable there, whatever another function calls its own.
;;[ja] 上の書き換えをまとめて行う。そのあいだ名前は束縛ごとに別のシンボル。
(define (same-in-cxx prog)
  (define passes
    (list defined-once list-elements idle-sets-out tables-by-name own-functions-apart fold-big-constants fractions-to-doubles
          one-name-per-global top-level-in-order dynamic-when-resized rows-from-the-start returned-parameters copies-where-made idle-sets-out
          names-by-let keep-replaced-vectors assigned-parameters value-or do-results order-arguments
          distinct-names locals-off-globals globals-first))
  (unresolve-scopes (for/fold ([p (resolve-scopes prog)]) ([pass passes]) (pass p))))

(module+ test
  (require rackunit)
  (define (run src) (same-in-cxx src))
  ;; nothing to do: the program comes back as it was
  (let ([p '(begin (define (f x) (+ x 1)) (define (main) (display (f 2)) 0))])
    (check-equal? (run p) p))
  ;; what puts another vector at a place, by the indexes: there or above it
  (for ([s '((vector-set! m 0 v) (vector-set! m i v) (vector-fill! m v) (vector-set! (vector-ref m 0) 1 v) (vector-fill! (vector-ref m j) v))]
        [there? '(#t #t #t #t #t)]
        [above? '(#t #t #t #f #f)])
    (check-equal? (puts-another? s '(vector-ref (vector-ref m 0) 1)) there?)
    (check-equal? (puts-another? s '(vector-ref m 0)) above?))
  (for ([s '((vector-set! m 1 v) (vector-set! (vector-ref m 0) 2 v) (vector-set! (vector-ref m 1) 1 v) (vector-fill! (vector-ref m 1) v))])
    (check-false (puts-another? s '(vector-ref (vector-ref m 0) 1))))
  ;; what an argument writes: an array that it makes for itself is nobody else's, but
  ;; the vectors that it puts there are
  (let-values ([(effects seen-by?) (effects-in '(begin))])
    (for ([e '((let ((m (make-vector 2 a))) (vector-set! (vector-ref m 1) 0 x) 1)
               (let ((m (vector b a))) (vector-fill! (vector-ref m 1) x) 1)
               (let ((m (vector (vector b a) (vector a b)))) (vector-set! (vector-ref (vector-ref m 0) 1) 0 x) 1)
               (let ((m (vector (vector 1 2) (vector 3 4)))) (vector-set! m 1 a) (vector-set! (vector-ref m 1) 0 x) 1)
               (let ((v (vector 1 2))) (set! v a) (vector-set! v 0 x) 1)
               (let ((v a)) (vector-set! v 0 x) (set! v (vector 1 2)) 1))])
      (check-equal? (effects e) '(%vec)))
    (for ([e '((let ((m (make-vector 2 a))) (vector-set! m 1 b) 1)
               (let ((m (vector (vector 1 2) (vector 3 4)))) (vector-set! (vector-ref m 1) 0 x) 1)
               (let ((v (vector 1 2))) (set! v (make-vector 3 x)) (vector-set! v 0 x) 1))])
      (check-equal? (effects e) '())))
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
  ;; an element of a list by its place, unless the name is the program's; a
  ;; table made in the middle of an expression has a name
  (check-equal? (run '(begin (define (f l) (+ (cadr l) (caddr l) (car (cddr l)) (length (cdddr l))))))
                '(begin (define (f l) (+ (list-ref l 1) (list-ref l 2) (car (list-tail l 2)) (length (list-tail l 3))))))
  (let ([p '(begin (define (cadr l) (car l)) (define (f l) (cadr l)))]) (check-equal? (run p) p))
  (check-equal? (run '(begin (define (f a) (cons a (cons 2.0 '()))) (define (g l) (cons 1.0 (cons 2.0 l)))))
                '(begin (define (f a) (list a 2.0)) (define (g l) (cons 1.0 (cons 2.0 l)))))
  (check-equal? (run '(begin '(int64-elements v) (define (f) '(1 (x "a") 1/2)) (define (g) 'x)))
                '(begin '(int64-elements v) (define (f) (list 1 (list 'x "a") (/ 1.0 2))) (define (g) 'x)))
  (check-exn #rx"f is defined twice" (lambda () (run '(begin (define (f x) x) (define a 1) (define (f) a)))))
  (check-exn #rx"the empty list is a value in .if .null. l. .quote ... l., and" (lambda () (run '(define (f l) (if (null? l) '() l)))))
  (check-equal? (run '(begin (define (f l) (if (eq? l '()) 0 (if (equal? '() (cdr l)) 1 2)))))
                '(begin (define (f l) (if (null? l) 0 (if (null? (cdr l)) 1 2)))))
  (check-match (run '(begin (define (f h) (define t (make-hash)) (hash-set! h 0 (make-hash)) (hash-count t))))
               `(begin (define (f h) (define t (make-hash)) (hash-set! h 0 (let ((,x (make-hash))) ,x)) (hash-count t))))
  ;; a fraction, wherever a value stands, in a quoted list too
  (check-equal? (run '(begin (define (f x) (* 1/3 x)) (define (main) (display (f -5/4)) (display '7) (display '(1/2)) 0)))
                '(begin (define (f x) (* (/ 1.0 3) x)) (define (main) (display (f (/ -5.0 4))) (display 7) (display (list (/ 1.0 2))) 0)))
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
  ;; ... to a function that is a value, whatever expression gives it, and to a
  ;; loop that is a function in C++ too; a loop's next values stay in its steps
  (check-match (run '(begin (define (f w fs k) (let ((g (vector-ref fs 0))) (g (begin (vector-set! w 0 7.0) w)) ((vector-ref fs k) (vector-ref w 1) (begin (vector-set! w 0 8.0) w))))))
               `(begin (define (f w fs k) (let ((g (vector-ref fs 0))) (vector-set! w 0 7.0) (g w)
                                            (let ((,h (vector-ref fs k))) (let ((,x (vector-ref w 1))) (begin (vector-set! w 0 8.0) (,h ,x w))))))))
  (let ([again '(go (+ i 1) (begin (vector-set! w i 1.0) w))])
    (define (body e) (match (last (run `(begin (define (f w u n) (let go ((i 0) (v u)) (if (= i n) (vector-ref v 0) ,e)))))) [`(define ,_ (let go ,_ (if ,_ ,_ ,b))) b]))
    (check-equal? (body again) again)
    (check-match (body `(+ 1.0 ,again)) `(+ 1.0 (let ((,j (+ i 1))) (begin (vector-set! w i 1.0) (go ,j w))))))
  (check-equal? (run '(begin (define (put! h) (hash-set! h 1 2)) (define (f h l g) (put! (begin (display 1) h)) (g (begin (display 2) l)) (car l))))
                '(begin (define (put! h) (hash-set! h 1 2)) (define (f h l g) (display 1) (put! h) (display 2) (g l) (car l))))
  ;; the variables that hold vectors, by what is done with them: how many
  ;; levels of vectors, also through a function's value, a row, an array made
  (define (levels . forms)
    (define found (vector-variables forms (program-functions forms)))
    (sort (for/list ([(x n) found] #:when (symbol-interned? x)) (list x n)) symbol<? #:key car))
  (check-equal? (levels '(define (total v) (vector-ref v 0)) '(define (f m a k i) (vector-set! m 0 a) (+ k (total (vector-ref m i))))) '((a 1) (m 2) (v 1)))
  (check-equal? (levels '(define (row m i) (vector-ref m i)) '(define (f m w) (let ((r (row m 1)) (x (vector-ref w 0))) (vector-set! r 0 x) x))) '((m 2) (r 1) (w 1)))
  (check-equal? (levels '(define (f n) (let ((c (vector (make-vector n 1.0) (vector 2.0)))) (let go ((d c) (i 0)) (if (= i n) 0 (go d (+ i 1))))))) '((c 2) (d 2)))
  ;; what an argument reads is read before the next one, a promise or a
  ;; function called, writes it
  (check-match (run '(begin (define (f v p) (+ (vector-ref v 0) (force p))) (define (g v) (f v (delay (begin (vector-set! v 0 5.0) 2.0))))))
               `(begin (define (f v p) (let* ((,a (vector-ref v 0)) (,b (force p))) (+ ,a ,b))) ,_))
  (let ([p '(begin (define (f v p) (+ (vector-ref v 0) (force p))) (define (g v) (f v (delay 2.0))))]) (check-equal? (run p) p))
  ;; ... the length of a vector, too, if its variable is given another one
  (define (with-length-first . body)
    (last (run `(begin (define w (vector 1 2)) (define (change! n) ,@body n) (define (f n) (+ (vector-length w) (change! n)))))))
  (check-match (with-length-first '(set! w (make-vector n 0)))
               `(define (f n) (let* ((,a (vector-length w)) (,b (change! n))) (+ ,a ,b))))
  (check-equal? (with-length-first '(vector-set! w 0 n)) '(define (f n) (+ (vector-length w) (change! n))))
  ;; ... in a step or the test of a do as well: a vector that is there already
  ;; gets its name by a let*, no define, which would be a copy; a number by a define
  (let ([put! '(define (put! v x) (vector-set! v 0 x) x)])
    (define (step e) (match (last (run `(begin ,put! (define (f m a n) (do ((i 0 (+ i 1)) (x 0.0 (+ x ,e))) ((= i n) x)))))) [`(define ,_ (do (,_ (x 0.0 (+ x ,s))) . ,_)) s]))
    (check-match (step '(put! (vector-ref m 1) (begin (vector-set! a 0 1.0) (vector-ref a 1))))
                 `(let* ((,r (vector-ref m 1)) (,y (begin (vector-set! a 0 1.0) (vector-ref a 1)))) (put! ,r ,y)))
    (check-match (step '(- (vector-ref a 0) (put! a 2.0))) `(begin (define ,x (vector-ref a 0)) (define ,y (put! a 2.0)) (- ,x ,y))))
  ;; ... the values that a let in the middle of an expression starts with, or a
  ;; named let that is a function in C++, one that calls itself in two places;
  ;; those of a loop are worked out one after the other there
  (let ([tick '(begin (define n 0) (define (tick) (set! n (+ n 1)) n))])
    (define (first-values e) (last (run (append tick `((define (f k) (+ 1 ,e)))))))
    (check-match (first-values '(let ((a (tick)) (b (tick))) (- a b)))
                 `(define (f k) (+ 1 (let ((,a (tick))) (let ((,b (tick))) (- ,a ,b))))))
    (check-match (first-values '(let lp ((a (tick)) (b (tick))) (cond ((> a k) b) ((= a 2) (lp (+ a 1) b)) (else (lp (+ a 2) b)))))
                 `(define (f k) (+ 1 (let* ((,x (tick)) (,y (tick))) (let lp ((a ,x) (b ,y)) ,_ ...)))))
    (for ([e '((let ((a (tick)) (b 2)) (- a b)) (let lp ((a (tick)) (b (tick))) (if (> a k) b (lp (+ a 1) b))))])
      (check-equal? (first-values e) `(define (f k) (+ 1 ,e)))))
  (for ([e '((let lp ((i 0)) (if (= i n) s (lp (+ i 1)))) (let lp ((i 0)) (if (= i n) (lp (+ i 1)) s)) (let lp ((i 0)) (if (< i n) (begin (f i) (lp (+ i 1))) #f))
             (let lp ((i 0)) (if (= i n) s (+ 1 (lp (+ i 1))))) (let lp ((i 0)) (cond ((= i n) s) (else (lp (+ i 1))))) (let lp ((i 0)) (if (= i n) s (begin (f i) (lp (+ i 1)))))
             (let ((i 0)) (if (= i n) s (f (+ i 1)))))]
        [loop? '(#t #t #t #f #f #f #f)])
    (check-equal? (by-rounds? e) loop? (~s e)))
  ;; ... the vector that a table has is fetched first, if the value may put
  ;; another one there; not for a value that only writes into some vector
  (let ([replace! '(define (replace! h) (hash-set! h 1 (vector 2.0)) 1.5)] [put! '(define (put! v) (vector-set! v 0 2.0) 1.5)])
    (check-match (run `(begin ,replace! (define (f h) (vector-set! (hash-ref h 1) 0 (replace! h)) 0)))
                 `(begin ,_ (define (f h) (let ((,a (hash-ref h 1))) (vector-set! ,a 0 (replace! h))) 0)))
    (let ([p `(begin ,put! (define (f h v) (vector-set! (hash-ref h 1) 0 (put! v)) 0))]) (check-equal? (run p) p)))
  ;; ... a vector that goes into an array, a list or a table is copied there,
  ;; which has to be after another argument has written it
  (let ([put! '(define (put! v) (vector-set! v 0 2.0) 1)])
    (define (body e) (match (last (run `(begin ,put! (define (g x y) 0) (define (f a m k) ,e)))) [`(define ,_ ,b) b]))
    (for ([e '((g (put! a) (vector a k)) (g (make-vector 2 a) (put! a)) (list a (put! a)) (vector-set! m (put! a) a) (g (put! a) (vector-map (lambda (i) a) (vector 1 2))))]
	  [with (list (lambda (x) `(g ,x (vector a k))) (lambda (x) `(g (make-vector 2 a) ,x)) (lambda (x) `(list a ,x)) (lambda (x) `(vector-set! m ,x a))
		      (lambda (x) `(g ,x (vector-map (lambda (i) a) (vector 1 2)))))])
      (match (body e)
	[`(let* ((,x (put! a))) ,after) (check-equal? after (with x))]
	[other (check-equal? other `(let* ((x ,(with 'x)))))]))
    (for ([e '((g (put! a) (vector k 2.0)) (g (put! a) a) (vector-set! m k (put! a)))]) (check-equal? (body e) e)))
  ;; ... the function called is fetched before all of them, which matters where
  ;; one gives its place another
  (let ([more '((define (half x) (* 0.5 x)) (define (put! fs x) (vector-set! fs 0 half) x))])
    (define (body e) (match (last (run `(begin ,@more (define (f g fs w k) ,e)))) [`(define ,_ ,b) b]))
    (check-match (body '(g (begin (set! g half) 3.0))) `(let ((,h g)) (,h (begin (set! g half) 3.0))))
    (check-match (body '((vector-ref fs k) (put! fs 3.0))) `(let ((,h (vector-ref fs k))) (,h (put! fs 3.0))))
    (check-match (body '(g (begin (set! g half) (vector-set! w 0 7.0) w))) `(let ((,h g)) (begin (set! g half) (vector-set! w 0 7.0) (,h w))))
    (for ([e '((g (begin (display 1) 3.0)) ((vector-ref fs k) (* 2.0 k)) (half (put! fs 3.0)))]) (check-equal? (body e) e)))
  ;; what evaluating an expression does, and what may have another value then
  (let-values ([(effects seen-by?)
                (effects-in '(begin (define count 0) (define (tick) (set! count (+ count 1)) count) (define (put v) (vector-set! v 0 1))
                                    (define (show x) (display x) x) (define (more x) (+ x 1))))])
    (for ([e '((tick) (put v) (show 1) (more 2) (set! v w) (let ((v 1)) (set! v 2)) (let ((u (vector 1))) (vector-set! u 0 2)) (lambda () (tick)) (hash-set! h 1 2)
	        (map (lambda (i) (+ i (tick))) l) (vector-map put m))]
          [does '((count) (%vec) (%io) () (v) () () () (%vec %table) (count) (%vec))])
      (check-equal? (effects e) does (~s e)))
    (for ([does '((count) (v) (%vec))]
          [seen '((count (more count) (vector-ref v count)) (v (+ (vector-length v) 1) (vector-ref v 0)) ((vector-ref v 0) (vector-copy v) (map (lambda (i) (vector-ref v i)) l) (vector-map more w)))]
          [not-seen '((v (+ v 1) (vector-ref v 0) (lambda () count) 2) (count (* w 2) (vector-ref w 0)) (v (vector-length v) (* count 2) (map (lambda (i) (* 2 i)) l)))])
      (for ([e seen]) (check-true (seen-by? e does) (~s e does)))
      (for ([e not-seen]) (check-false (seen-by? e does) (~s e does)))))
  ;; a variable goes before the function that reads it, unless a definition
  ;; that it would pass may change what its value reads
  (check-equal? (run '(begin (define (f i) (* d i)) (define c 2.0) (define d (* c 3.0))))
                '(begin (define c 2.0) (define d (* c 3.0)) (define (f i) (* d i))))
  (let ([g '((define g (vector 1.0)) (define (at i) (+ 1.0 (vector-ref g i))) (define (bump! v) (vector-set! v 0 2.0) 1) (define (f i) (* d i)))])
    (check-equal? (run `(begin ,@g (define k 5) (define d (at 0)))) `(begin ,@(take g 3) (define d (at 0)) ,(last g) (define k 5)))
    (check-equal? (run `(begin ,@g (define k (bump! g)) (define d (at 0)))) `(begin ,@g (define k (bump! g)) (define d (at 0))))
    (check-equal? (run `(begin ,@g (define k (bump! g)) (define d 2.0))) `(begin ,@(take g 3) (define d 2.0) ,(last g) (define k (bump! g)))))
  ;; ... and what a table, a list or a promise gives; but the vector that a
  ;; call gives to be written has a name when what it is given is computed
  (check-equal? (run '(begin (define (f h p) (define r (hash-ref h 1)) (let ((q (begin (display 1) (force p)))) (vector-set! r 0 1.0) (vector-ref q 0)))))
                '(begin (define (f h p) (let ((r (hash-ref h 1))) (display 1) (let ((q (force p))) (vector-set! r 0 1.0) (vector-ref q 0))))))
  (check-match (run '(begin (define h (make-hash)) (define (row! k) (hash-set! h k (vector 1.0)) (hash-ref h k)) (define (g) (display 1) 2.0)
                            (define (f) (vector-set! (row! 1) 0 (g)) 0)))
               `(begin ,_ ,_ ,_ (define (f) (let* ((,a (row! 1)) (,b (g))) (vector-set! ,a 0 ,b)) 0)))
  ;; ... not a number, a vector made there, or one the definitions before it use
  (for ([p '((begin (define (f v) (define s (vector-ref v 0)) (define u (make-vector 3 s)) (let ((x (begin (vector-set! v 0 1) (vector-ref v 1)))) (+ x (vector-ref u 0)))))
             (begin (define (f v) (define (g i) (vector-ref a i)) (define a v) (g (vector-ref a 0)))))])
    (check-equal? (run p) p))
  ;; a function called gives a variable, or a row's place, another vector
  ;; while a name stands for the old one: the name gets a copy
  (define (kept . forms) (cdr (run (cons 'begin forms))))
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
              (define (f w-given l-given)
                (let ((w w-given) (l l-given))
                  (let ((new! (lambda () (set! w (make-vector 3 7.0)) (set! l (list 1 2)))))
                    (do ((k 0 (+ k 1)) (x (vector-copy w))) ((= k 2)) (new!) (vector-ref x 0))
                    (let loop ((k 0) (x (vector-copy w))) (if (< k 2) (begin (new!) (loop (+ k 1) x)) (vector-ref x 0)))
                    (let ((x (vector-copy w))) (let ((get (lambda () (vector-ref x 0)))) (new!) (get)))
                    (vector-ref (vector-copy w) (begin (new!) 1))
                    (let ((x (vector-copy l))) (new!) (car x))))))
  ;; ... by a function that a variable or a test gives; read by a promise
  (check-equal? (kept '(define g (make-vector 5 1.0)) new-g '(define hook new!)
                      '(define (f v c) ((if c new! hook) 2.0) (vector-ref v 0))
                      '(define (h v) (let ((p (delay (vector-ref v 0)))) (hook 3.0) (force p)))
                      '(define (k c) (f g c) (h g)))
                `((define g (make-vector 5 1.0)) ,new-g (define hook new!)
                  (define (f v c) ((if c new! hook) 2.0) (vector-ref v 0))
                  (define (h v) (let ((p (delay (vector-ref v 0)))) (hook 3.0) (force p)))
                  (define (k c) (f (vector-copy g) c) (h (vector-copy g)))))
  ;; ... and where the vector is written as well, it is marked, for a box or
  ;; a copy (closure-boxes.scm); one that is written itself has a name
  (check-kept ((define m (make-vector 3 (make-vector 5 0.0)))
               (define g (make-vector 5 1.0))
               (define (new! x) (set! g (make-vector 5 x)) x)
               (define (row! k) (vector-set! m k (make-vector 5 2.0)))
               (define (f v) (vector-set! v 0 5.0) (new! 2.0) (vector-ref v 0))
               (define (h i) (f g) (let ((r (vector-ref m i))) (row! (+ i 1)) (vector-set! r 0 5.0) 0))
               (define (k) (let ((r (vector-ref m 0))) (row! 1) (vector-set! r 0 5.0) 0)))
              (define m (make-vector 3 (make-vector 5 0.0)))
              (define g (make-vector 5 1.0))
              (define (new! x) (set! g (make-vector 5 x)) x)
              (define (row! k) (vector-set! m k (make-vector 5 2.0)))
              (define (f v) (vector-set! v 0 5.0) (new! 2.0) (vector-ref v 0))
              (define (h i) (f (scm2cpp-kept g)) (let ((r (scm2cpp-kept (vector-ref m i)))) (row! (+ i 1)) (vector-set! r 0 5.0) 0))
              (define (k) (let ((r (vector-ref m 0))) (row! 1) (vector-set! r 0 5.0) 0)))
  ;; ... written, it may be, under another name, if it was put somewhere else too
  (define (row-gone mark . body)
    (last (kept '(define (gone! c) (vector-set! c 0 (vector 1.0)) 0) `(define (f c) (let ((a ,(mark '(vector-ref c 0)))) (gone! c) ,@body (vector-ref a 0))))))
  (for ([body '(((vector-set! c 1 a) (vector-set! (vector-ref c 1) 0 5.0)) ((vector-set! (vector-ref c 1) 0 5.0)))] [mark '(scm2cpp-kept vector-copy)])
    (check-equal? (apply row-gone values body) (apply row-gone (lambda (v) (list mark v)) body)))
  (check-match (last (kept '(define g (make-vector 5 1.0)) '(define (new! x) (set! g (make-vector 5 x)) x) '(define (f) (vector-set! g 0 (new! 2.0)) 0)))
               `(define (f) (let ((,old (scm2cpp-kept g))) (vector-set! ,old 0 (new! 2.0))) 0))
  ;; ... written through the name that gets another one, if that may be the old one
  (for ([v '((hash-ref h k) (vector 2.0))] [mark '(scm2cpp-kept vector-copy)])
    (define (f old)
      `(define (f h k) (let ((v (vector 1.5))) (define (next! u) (set! v ,v) (vector-set! v 0 u) u) (next! 1.0) (let ((w ,old)) (next! 2.0) (vector-ref w 0)))))
    (check-equal? (last (kept (f 'v))) (f (list mark 'v))))
  ;; a copy of what is made there is that; of one or the other, one copy or the other
  (check-equal? (run '(begin (define (f c a) (vector-copy (if c a (vector 1 2)))) (define (g a) (vector-copy (let ((b (vector-ref a 0))) (display 1) b)))))
                '(begin (define (f c a) (if c (vector-copy a) (vector 1 2))) (define (g a) (let ((b (vector-ref a 0))) (display 1) (vector-copy b)))))
  (check-equal? (run '(begin (define (f c a) (vector-copy (cond ((= c 1) (make-vector 3 0)) ((= c 2) a) (else (vector-map abs a)))))))
                '(begin (define (f c a) (cond ((= c 1) (make-vector 3 0)) ((= c 2) (vector-copy a)) (else (vector-map abs a))))))
  ;; ... where a function only hands it on, too
  (check-equal? (run '(begin (define (same v) v) (define (f n) (vector-copy (same (make-vector n 3)))) (define (g a) (vector-copy (same a)))))
                '(begin (define (same v) v) (define (f n) (make-vector n 3)) (define (g a) (vector-copy a))))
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
  ;; ... and a local function that is one, and goes with its last call
  (check-equal? (run '(begin (define (f m k) (define (row i) (vector-ref m i)) (vector-set! (row k) 0 1.0) (vector-ref (row 0) 0))))
                '(begin (define (f m k) (vector-set! (vector-ref m k) 0 1.0) (vector-ref (vector-ref m 0) 0))))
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
  ;; one of two arguments: that is for held-vectors.scm
  (let ([p '(begin (define (pick a b c) (if c a b))
                   (define (main) (let ((a (vector 1)) (b (vector 2))) (vector-set! (pick a b #t) 0 9) 0)))])
    (check-equal? (run p) p))
  ;; such a call written as an argument: the call first, then the name
  (check-equal? (run '(begin (define (inc! v) (vector-set! v 0 1) v)
                             (define (put! v x) (vector-set! v 1 x))
                             (define (main) (let ((a (vector 0 0))) (inc! (inc! a)) (put! (inc! a) 6) 0))))
                '(begin (define (inc! v) (vector-set! v 0 1) 0)
                        (define (put! v x) (vector-set! v 1 x))
                        (define (main) (let ((a (vector 0 0))) (begin (inc! a) (inc! a)) (begin (inc! a) (put! a 6)) 0))))
  ;; a vector assigned to another name is one vector in Scheme and a copy
  ;; in C++: as good where the old name is done with, as when two vectors
  ;; change places
  (define (unresolved es) (map (lambda (e) (with-names scope-spelling e)) es))
  (define-syntax-rule (check-moving-in-main want e ...)
    (check-equal? (unresolved (moving-assignments (program-forms (resolve-scopes '(begin (define (main) e ...)))))) 'want))
  (check-moving-in-main () (let ((v (vector 0)) (w (vector 1))) (set! w v) (vector-set! v 0 5) (vector-ref w 0)))
  (check-moving-in-main () (let ((m (vector (vector 1) (vector 2))) (r (vector 0))) (set! r (vector-ref m 1)) (vector-set! r 0 9) 0))
  (check-moving-in-main ((set! b t) (set! a b)) (let ((a (vector 1)) (b (vector 2))) (vector-set! a 0 3) (let ((t a)) (set! a b) (set! b t)) (vector-ref a 0)))
  (check-moving-in-main ((set! a b)) (let ((a (vector 1)) (b (vector 2))) (vector-set! a 0 3) (let ((t a)) (set! a b) (set! b t) (vector-set! t 0 4)) (vector-ref b 0)))
  ;; ... and one that changes nothing is none: what is evaluated stays
  (check-equal? (run '(begin (define (f a k) (set! a a) (set! a (if (< k 1) a (begin (vector-set! a k 1.0) a))) (vector-set! a 0 2.0) a)))
                '(begin (define (f a k) (if (< k 1) 0 (begin (vector-set! a k 1.0) 0)) (vector-set! a 0 2.0) a)))
  ;; ... so where a variable is given one and the same other one each time, unless that is given another vector
  (check-equal? (run '(begin (define (f v w) (let ((a v) (b w)) (set! a v) (set! b v) (vector-set! a 0 2.0) (vector-ref b 0)))))
                '(begin (define (f v w) (let ((a v) (b w)) (set! b v) (vector-set! a 0 2.0) (vector-ref b 0)))))
  (check-equal? (unresolved (cdr (idle-sets-out (resolve-scopes '(begin (define (f v w) (let ((a v)) (set! v w) (set! a v) (vector-ref a 0))))))))
                '((define (f v w) (let ((a v)) (set! v w) (set! a v) (vector-ref a 0)))))
  (check-equal? (unresolved (cdr (idle-sets-out (resolve-scopes '(begin (define (f v . r) (set! r v) (vector-ref r 0)))))))
                '((define (f v . r) (set! r v) (vector-ref r 0))))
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
  ;; a vector parameter given another vector would overwrite the caller's: a
  ;; variable of its own; so of a lambda, and a list
  (check-equal? (run '(begin (define (f v) (set! v (make-vector 3 9)) (vector-ref v 0))))
                '(begin (define (f v-given) (let ((v v-given)) (set! v (make-vector 3 9)) (vector-ref v 0)))))
  (check-equal? (run '(begin (define (f g l) (set! l (cdr l)) (g (lambda (h k) (set! h (make-hash)) (hash-set! h k (car l)) k)))))
                '(begin (define (f g l-given) (let ((l l-given)) (set! l (cdr l)) (g (lambda (h-given k) (let ((h h-given)) (set! h (make-hash)) (hash-set! h k (car l)) k)))))))
  (let ([p '(begin (define (f n v) (set! n (* n 2)) (vector-set! v 0 n) n))]) (check-equal? (run p) p))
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
