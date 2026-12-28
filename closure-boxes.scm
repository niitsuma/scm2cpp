#lang racket
;;;; Closures that are still there when the scope they were made in is left.
;;;;
;;;; A closure is a C++ struct.  A lambda's holds numbers and functions by
;;;; value, and vectors, lists and hash tables by reference; the struct of
;;;; a function defined in a body holds everything by reference.  That is
;;;; right while the scope lasts.  A closure that is given back, or put
;;;; where it stays, would read what is gone:
;;;;
;;;;   (define (memo) (let ((h (make-hash))) (lambda (k) .. h ..)))
;;;;
;;;; Two source-to-source passes, before inference:
;;;;
;;;;   long-lived-closures   the local functions such a closure needs are
;;;;                         lambdas; a vector handed to the function that
;;;;                         makes it is a variable
;;;;   long-lived-vectors    what it reads is in a box, a heap cell that
;;;;                         every copy of the closure holds
;;;;
;;;; The second writes the boxes that held-vectors.scm asks for as well: of
;;;; vectors that tables, lists, promises and arrays hold, or two names share.
;;[ja] 作られたスコープが終わったあとも残るクロージャ。
;;[ja] クロージャは C++ の構造体で、lambda は数と関数を値で、ベクタ・リスト・ハッシュ表を参照で
;;[ja] 持つ。本体の中で define した関数は何でも参照で持つ。スコープが終わらないあいだはそれで
;;[ja] 正しいが、返されたり外に置かれたりしたクロージャは、消えたものを読むことになる。
;;[ja] 型推論の前の 2 つの処理が直す。
;;[ja] 2 つ目の処理は、held-vectors.scm が求める箱も書く(表・リスト・promise・配列が持つベクタ、2 つの名前が
;;[ja] 共有するベクタ)。

(require "rewrite-cxx.scm")
(require (only-in "rewrite-forms.scm" body-defined assigned-names))
(require (only-in "alpha-conv.scm" translated-primitive?))
(require (only-in "scope.scm" resolve-scopes unresolve-scopes scope-local? scope-spelling scope-respell))
(require "held-vectors.scm")

(provide long-lived-closures long-lived-vectors)

;; a lambda, or a function defined in a body, somewhere in PROG
(define (closures? prog)
  (define (defines-one? e)
    (match e
      [(list* 'define (cons _ _) _) #t]
      [(cons a b) (or (defines-one? a) (defines-one? b))]
      [_ #f]))
  (or (sexp-has? prog '(lambda))
      (ormap (lambda (f) (match f [(list* 'define _ body) (defines-one? body)] [_ (defines-one? f)]))
	     (program-forms prog))))

;;;; ---------------- which closures live on ----------------
;;;;
;;;; Those in the scope's value, those that are put into a variable from
;;;; outside, by the scope itself or by a function it calls, and every
;;;; closure that one of these calls.  A promise is a closure.
;;[ja] 残るのは、スコープの値に入るもの、外の変数に入るもの(呼び出した関数が入れるものも)、
;;[ja] それらが呼ぶもの。promise もクロージャ。

(define (name-set l) (let ([h (make-hasheq)]) (for ([x l]) (hash-set! h x #t)) h))
;; the builtins whose value holds what their arguments hold
(define carriers '(vector list cons append make-vector make-list vector-copy scm2cpp-kept vector-ref
		   list-ref list-tail car cdr hash-ref make-promise))
;; the variable the statement E gives something, and what: (x . v), or #f
(define (put e)
  (match e
    [(list 'set! (? symbol? x) v) (cons x v)]
    [(list (or 'vector-set! 'vector-fill! 'hash-set!) (app vref-root (? symbol? x)) _ ... v) (cons x v)]
    [_ #f]))

;; the expressions V's value may come from by a test, each where its box is
;; made, or one that has a box, (BOXED? e)
(define (choices v boxed?)
  (define (of v) (choices v boxed?))
  (match v
    [`(if ,_ ,a ,b) (append (of a) (of b))]
    [`(hash-ref ,h ,k ,d) (cons `(hash-ref ,h ,k) (of d))]
    [(list 'cond (list _ ..1 es) ... (list 'else _ ... e)) (append (append-map of es) (of e))]
    [(or (list 'begin _ ... e) (list 'scm2cpp-kept e)) (of e)]
    [(or (list 'let (? list?) _ ... e) (list* 'do _ (list _ _ ... e) _)) (let ([l (of e)]) (if (ormap boxed? l) l (list v)))]
    [(list 'let (? symbol? f) _ _ ... e)	; not the loop's next round
     (let ([l (filter (lambda (t) (not (and (pair? t) (eq? (car t) f)))) (of e))]) (if (ormap boxed? l) l (list v)))]
    [_ (list v)]))
;; Of FORMS, which are between resolve-scopes and unresolve-scopes:
;;   BOXED  the variables to box, a table;
;;   GIVES  the functions whose value is then a box, a table;
;;   KEPT   the local functions that live on, a table;
;;   CALLS  the calls to replace, each with the function's (params . body);
;;   NOTES  (x . how), what is read after it is gone and cannot be helped;
;;   LATER  the parameters that a closure reads when the function is left.
;; H: the boxes that what holds vectors asks for (held-vectors).
(define (long-lived forms [H no-held-vectors])
  (define (add! table x v) (hash-update! table x (lambda (l) (cons v l)) '()))
  (define functions (make-hasheq))	; name, or lambda expression -> (params . body)
  (define bound (make-hasheq))		; variable -> what it is bound to: a loop's to the next ones, too, a parameter to the arguments
  (define given (make-hasheq))		; variable, no parameter -> that, what it is set to, what is put into it
  (define loops (make-hasheq))		; a named let -> #t
  (define turning (make-hasheq))	; a variable of a loop -> #t
  (define (bind! x vs turns?)
    (for ([v vs]) (add! bound x v) (add! given x v))
    (when turns? (hash-set! turning x #t)))
  (define (function! f ps body) (hash-set! functions f (cons (param-names ps) body)))
  (define (function? f) (hash-ref functions f #f))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* 'lambda ps body) (function! e ps body)]
        [(list* 'define (cons (? symbol? f) ps) body) (function! f ps body)]
        [(list 'define (? symbol? x) v) (bind! x (list v) #f)]
        [(list* 'let (? symbol? f) (list (list xs vs) ...) body)
         (function! f xs body)
         (hash-set! loops f #t)
         (for ([x xs] [v vs]) (bind! x (list v) #t))]
        [(list* (and h (or 'let 'let* 'letrec 'letrec* 'do)) (list (list* xs vss) ...) _)
         (for ([x xs] [vs vss]) (bind! x vs (eq? h 'do)))]
        [(app put (cons x v)) (add! given x v)]
        [_ (void)])))
  (define heads (make-hasheq))		; how often a name is called
  (walk-forms forms
    (lambda (e)
      (match e
        [(cons (? symbol? f) (? list? args))
	 (define ps (car (hash-ref functions f '(()))))
	 (hash-update! heads f add1 0)
	 (when (= (length ps) (length args))
	   (for ([p ps] [a args]) (if (hash-ref loops f #f) (bind! p (list a) #t) (add! bound p a))))]
        [_ (void)])))
  (define times (make-hasheq))		; how often it stands in the program
  (for ([s (flatten-symbols forms)]) (hash-update! times s add1 0))
  (define (only-called? f) (and (symbol? f) (= (hash-ref times f 0) (+ 1 (hash-ref heads f 0)))))
  (define parameters (make-hasheq))	; ... of a function, no loop's -> the function
  (for ([(f d) functions] #:unless (hash-ref loops f #f)) (for ([p (car d)]) (hash-set! parameters p f)))

  ;; Tables, filled until nothing changes; the entries are lists of
  ;; variables and functions.
  (define names (make-hasheq))		; x -> the variables whose vectors x's value may be
  (define holds (make-hasheq))		; x -> the closures in x's value, and what they read
  (define reads (make-hasheq))		; f -> what a closure of f reads
  (define results (make-hasheq))	; f -> the closures in its result, and what they read
  (define puts (make-hasheq))		; f -> (to . what), .. in what it puts into variables from outside
  (define acts (make-hasheq))		; a parameter -> the functions it may be; #f among them where that is open
  (define (of table x) (hash-ref table x '()))
  (define own (make-hasheq))		; f -> the names bound in its body, a table
  (define free (make-hasheq))		; f -> the local names it has from outside
  (for ([(f d) functions])
    (define inner (name-set (names-bound-in (cons 'begin (cdr d)))))
    (hash-set! own f inner)
    (hash-set! free f (filter (lambda (s) (and (scope-local? s) (not (hash-ref inner s #f)) (not (memq s (car d)))))
			      (remove-duplicates (flatten-symbols (cdr d)) eq?))))
  ;; the closures in a parameter's value: said by a name of its own
  (define contents (make-hasheq))	; parameter -> that name
  (define whose (make-hasheq))		; and back
  (define (contents-of x) (hash-ref! contents x (lambda () (let ([s (gensym x)]) (hash-set! whose s x) s))))
  (define (named-by e)			; the variables whose vectors E's value may be
    (append-map (lambda (t) (match (vref-root t) [(? symbol? x) (cons x (of names x))] [_ '()])) (value-tails (list e))))
  (define (held e)			; the closures in E's value, and what they read
    (define tails (value-tails (list e)))
    (match e
      [(? function?) (cons e (of reads e))]
      [(? symbol?) (if (hash-ref parameters e #f) (cons (contents-of e) (of holds e)) (of holds e))]
      [(or (? (lambda (e) (not (pair? e)))) (list* (or 'quote 'define) _)) '()]
      [_ #:when (not (and (= 1 (length tails)) (eq? (car tails) e))) (append-map held tails)]
      [(list* 'do _) '()]
      [(list 'force p) (held-by-call p '())]
      [(list* (or 'map 'vector-map) f as)
       (append (held-by-call f (map (lambda (a) `(vector-ref ,a 0)) as)) (append-map held as))]
      [(list* 'hash-ref table _) (held table)]
      [(list* (? (lambda (h) (memq h carriers))) args) (append-map held args)]
      [(list* h args) (held-by-call h args)]))
  ;; the functions that H, the head of a call, may be; #f among them where that is open
  (define (functions-of h)
    (define (from y)
      (cond [(function? y) (list y)]
	    [(hash-ref whose y #f) => (lambda (p) (if (only-called? (hash-ref parameters p)) (of acts p) (cons #f (of acts p))))]
	    [else '()]))
    (cond [(function? h) (list h)]
	  [(and (symbol? h) (not (hash-ref parameters h #f)) (not (hash-ref given h #f)) (not (translated-primitive? h))) '(#f)]
	  [else (remove-duplicates (append-map from (held h)) eq?)]))
  (define (held-by-call h args)
    (define fs (functions-of h))
    (append (append-map (lambda (f) (append-map (lambda (x) (as-called x f args)) (of results f))) (filter values fs))
	    (if (memq #f fs) (append (held h) (append-map held args)) '())))
  ;; what E, itself, puts into variables: (to . what), ..
  (define pairs (make-hasheq))		; ... each pair made once
  (define (into to y) (hash-ref! (hash-ref! pairs to make-hasheq) y (lambda () (cons to y))))
  (define (put-by e)
    (match e
      [(app put (cons x v)) (map (lambda (y) (into x y)) (held v))]
      [(cons h (? list? args))
       (for*/list ([f (functions-of h)] #:when f
		   [p (of puts f)]
		   [to (cond [(argument (car p) f args) => named-by] [else (list (car p))])]
		   [y (as-called (cdr p) f args)])
	 (into to y))]
      [_ '()]))
  ;; X, said of F, in the words of a call of it
  (define (argument x f args)
    (let ([k (index-of (car (hash-ref functions f)) x eq?)]) (and k (< k (length args)) (list-ref args k))))
  (define (as-called x f args)
    (cond [(argument x f args) => (lambda (a) (append (named-by a) (held a)))]
	  [(argument (hash-ref whose x #f) f args) => held]
	  [else (list x)]))
  (define (put-in body inner)		; what BODY puts into variables that are not INNER's
    (define out '())
    (walk-forms body
      (lambda (e)
	(for* ([p (put-by e)] [to (cons (car p) (of names (car p)))] #:unless (hash-ref inner to #f))
	  (set! out (cons (into to (cdr p)) out)))))
    out)
  (let settle ()
    (define more? #f)
    (define (grow! table x l)
      (define had (of table x))
      (define all (remove-duplicates (append had l) eq?))
      (unless (= (length all) (length had)) (set! more? #t) (hash-set! table x all)))
    (for ([(x vs) given])
      (grow! names x (append-map named-by vs))
      (grow! holds x (append-map held vs)))
    (for ([p (in-list (hash-keys parameters))]) (grow! acts p (append-map functions-of (of bound p))))
    (for ([(f d) functions])
      (grow! reads f (append (of free f)
			     (append-map (lambda (s) (append (of names s) (if (function? s) (of reads s) (of holds s))))
					 (of free f))))
      (grow! results f (append-map held (value-tails (cdr d))))
      (grow! puts f (put-in (cdr d) (hash-ref own f))))
    (for ([p (put-in forms (make-hasheq))]) (grow! holds (car p) (list (cdr p))))
    (when more? (settle)))

  ;; what is still read when the forms SCOPE, which see the variables XS,
  ;; are left; the values VS of these may have put something somewhere, too
  (define (left scope xs [vs '()])
    (append (held (last scope))
	    (map cdr (put-in (append vs scope) (name-set (append xs (names-bound-in (cons 'begin scope))))))))
  ;; the variables that hold vectors, lists or hash tables
  (define containers
    (name-set (append-map (lambda (ops made?) (hash-keys (vector-variables forms functions ops made?)))
			  (list vector-operators list-operators table-operators)
			  (list fresh-vector? made-list? made-table?))))
  (define (container? x) (hash-ref containers x #f))
  ;; is V's value a vector of its own, not one that has another name?  What
  ;; a table or a list holds without a box is a copy
  (define (made? v)
    (define inside (names-bound-in v))
    (andmap (lambda (t) (match t [(? symbol?) (memq t inside)] [(list* (or 'vector-ref 'quote) _) #f] [_ (pair? t)]))
	    (value-tails (list v))))
  ;; The variables of a scope in E, or in a function E calls, whose very
  ;; vector E's value is.
  (define (called t) (match t [(cons h (? list? _)) (filter values (functions-of h))] [_ '()]))
  (define body-of (let ([known (make-hasheq)]) (lambda (f) (hash-ref! known f (lambda () (cons 'begin (cdr (hash-ref functions f))))))))
  (define inner-tails			; the variables of E's own scopes that E's value is, and the functions that give it
    (let ([known (make-hasheq)])
      (lambda (e)
	(hash-ref! known e
	  (lambda ()
	    (define inside (names-bound-in e))
	    (append-map (lambda (t) (if (symbol? t) (if (memq t inside) (list t) '()) (called t))) (value-tails (list e))))))))
  (define (brought e)
    (define seen (make-hasheq))
    (let from ([e e])
      (append-map (lambda (x)
		    (cond [(hash-ref seen x #f) '()]
			  [else
			   (hash-set! seen x #t)
			   (define more (if (function? x) (from (body-of x)) (append-map from (of bound x))))
			   (if (and (not (function? x)) (or (container? x) (pair? more))) (cons x more) more)]))
		  (inner-tails e))))

  (define notes '())
  (define (note! x how) (unless (assq x notes) (set! notes (cons (cons x how) notes))))
  (define kept (make-hasheq))
  (define (body! scope)
    (define locals (filter values (map (lambda (f) (match f [(list* 'define (cons g (? list?)) _) g] [_ #f])) scope)))
    (define after (if (pair? locals) (left scope '()) '()))
    (for ([g locals] #:when (memq g after))
      (if (memq g (append (of results g) (map cdr (of puts g))))
	  (note! g "a closure calls ~a after it is gone, where Scheme keeps it: it makes closures that call it; define it at the top level")
	  (hash-set! kept g #t))))

  ;; READ: the variables whose vectors a closure reads when they are gone;
  ;; WANTED: those, the ones that give such a variable its vector, and the
  ;; ones that such a vector is handed on to.
  (define again (name-set (assigned-names forms)))
  (define takers (make-hasheq))		; variable -> those of other scopes that are given its vector
  (for* ([(t vs) bound] #:unless (hash-ref parameters t #f) [v vs] [y (brought v)]) (add! takers y t))
  (define read '())
  (define wanted (make-hasheq))
  (define (want! x [taker? #f])
    (when (and (or taker? (scope-local? x)) (not (hash-ref wanted x #f)))
      (hash-set! wanted x #t)
      (for ([t (of takers x)]) (want! t #t))
      (for* ([v (of bound x)] [c (choices v (lambda (y) (hash-ref wanted y #f)))]) (when (symbol? c) (want! c)))))
  (define (read! xs) (set! read (append read xs)) (for-each want! xs))
  ;; A scope whose value is the vector itself hands it on, with the closures
  ;; in it, and those have it as long as the variable that it goes to has:
  ;; in C++ it is made where it goes (one of several by a test is not).
  (define moved (make-hasheq))		; the variables whose vectors are handed on so -> #t
  (define home (make-hasheq))		; the expressions whose values go to such a variable, or are a scope's value -> #t
  (define (home! v) (for ([t (cons v (value-tails (list v)))]) (hash-set! home t #t)))
  (define (variables! xs scope)
    (define ys (append-map (lambda (x) (let ([from (append-map brought (of bound x))])
					 (if (or (container? x) (pair? from)) (list (cons x from)) '())))
			   xs))
    (when (pair? ys)
      (define after (left scope xs (append-map (lambda (x) (of bound x)) (map car ys))))
      (define tails (remove-duplicates (value-tails scope) eq?))
      (for* ([l ys] [y l] #:when (memq y after))
	(if (equal? tails (list (car l))) (hash-set! moved y #t) (read! (list y))))))
  (walk-forms forms
    (lambda (e)
      (match e
        [(list* 'let (? symbol?) (list (list xs _) ...) scope) (variables! xs scope) (body! scope)]
        [(list* (or 'let 'let*) (list (list xs vs) ...) scope)
	 (for ([x xs] [v vs] #:unless (hash-ref again x #f)) (home! v))
	 (variables! xs scope)
	 (body! scope)]
        [(list* 'do (list (list* xs _) ...) test scope) (variables! xs (append scope test))]
	[(list 'define (? symbol? x) v) #:when (not (hash-ref again x #f)) (home! v)]
        [(or (list* 'define (cons _ _) scope) (list* 'lambda _ scope)) (body! scope)]
        [_ (void)])
      (match e
        [(or (list* 'define (cons _ _) scope) (list* 'lambda _ scope) (list* 'let (? symbol?) _ scope) (list* 'let _ scope))
	 (home! (last scope))
	 (for ([f scope]) (match f [(list 'define (? symbol? x) _) (variables! (list x) scope)] [_ (void)]))]
        [_ (void)])))
  ;; Where no variable gets such a vector, it is gone when the closures
  ;; that read it are no part of the value any more, or it is read later.
  (define around (make-hasheq))		; expression -> the one it is a part of
  (walk-forms forms (lambda (e) (map-subexprs (lambda (s) (when (pair? s) (hash-set! around s e)) s) e)))
  (define (gone? y e)
    (or (memq y (map cdr (put-in (list e) (name-set (names-bound-in e)))))
	(and (memq y (held e)) (or (hash-ref home e #f) (match (hash-ref around e #f) [#f #f] [e (gone? y e)])))))
  (when (positive? (hash-count moved))
    (for ([(f d) functions] #:unless (or (only-called? f) (hash-ref loops f #f)))	; called by who knows whom
      (read! (filter (lambda (y) (hash-ref moved y #f)) (brought (body-of f)))))
    (walk-forms forms
      (lambda (e)
	(when (and (pair? e) (not (hash-ref home e #f)) (not (function? e)))
	  (for ([y (brought e)] #:when (and (hash-ref moved y #f) (gone? y e))) (read! (list y)))))))
  ;; ... and the parameters of a function that calls itself, which are given
  ;; a vector again and again, like a loop's variables
  (define (later-of f) (append (of results f) (map cdr (of puts f))))
  (define (calls-itself? f) (sexp-has? (cdr (hash-ref functions f)) (list f)))
  (define (passing? a) (or (made? a) (ormap (lambda (x) (hash-ref wanted x #f)) (named-by a))))
  (for ([(f d) functions] #:when (and (symbol? f) (not (hash-ref loops f #f)) (calls-itself? f)))
    (define later (later-of f))
    (read! (filter (lambda (p) (and (memq p later) (container? p) (ormap (lambda (a) (and (not (eq? a p)) (passing? a))) (of bound p)))) (car d))))

  ;; A variable that is wanted has a box if each vector it is given has one,
  ;; or is made on the spot; given vectors by set!, it has one of its own.
  (define boxed (hash-copy wanted))
  (for ([x (in-hash-keys (held-variables H))]) (hash-set! boxed x #t))
  (define (boxed? x) (hash-ref boxed x #f))
  (define (box-for? x)
    (define f (hash-ref parameters x #f))
    (or (held-variable? H x)
	(and (or (not f) (and (only-called? f) (pair? (of bound x))))
	     (or (scope-local? x) (not (hash-ref again x #f)))
	     (for*/and ([v (of bound x)] [c (if (hash-ref again x #f) (list v) (choices v boxed?))])
	       (if (symbol? c) (and (boxed? c) (not (hash-ref again x #f)) (not (hash-ref again c #f))) (made? c))))))
  (let narrow ()
    (define out (filter (lambda (x) (not (box-for? x))) (hash-keys boxed)))
    (for ([x out]) (hash-remove! boxed x))
    (when (pair? out) (narrow)))
  ;; without one it is fine where it only names what is there in any case
  (for ([x (remove-duplicates read eq?)] #:unless (boxed? x))
    (define f (hash-ref parameters x #f))
    (when (or f (hash-ref turning x #f)
	      (for/or ([v (of bound x)])
		(or (ormap boxed? (named-by v)) (ormap (lambda (c) (and (pair? c) (made? c))) (choices v boxed?)))))
      (note! x (string-append
		"a closure reads ~a after it is gone, where Scheme keeps it: "
		(if (and f (not (only-called? f)))
		    (format "~a is handed on; let the closure read a copy" (if (symbol? f) (scope-spelling f) "the function"))
		    "it may be one of several vectors; let the closure read a copy")))))
  ;; A function whose value is a vector that has a box gives the box.
  (define gives (make-hasheq))
  (define (box? c)
    (or (held-fetch? H c) (held-call? H c)
	(if (symbol? c) (boxed? c) (match c [(cons (? symbol? f) _) (hash-ref gives f #f)] [_ #f]))))
  (let more ()
    (define new
      (for/list ([(f d) functions]
		 #:when (and (only-called? f) (not (hash-ref loops f #f)) (not (hash-ref gives f #f))
			     (let ([cs (choices (last (cdr d)) box?)])
			       (and (ormap box? cs) (andmap (lambda (c) (or (box? c) (and (pair? c) (made? c)))) cs)))))
	f))
    (for ([f new]) (hash-set! gives f #t))
    (when (pair? new) (more)))
  ;; ... and where it cannot, or no box can take it, there are two vectors:
  ;; held-vectors has asked whether that is the same

  ;; A call that hands such a vector to the function whose closure reads
  ;; it, unless what it gives back is called on the spot.
  (define calls (make-hasheq))
  (define on-the-spot (make-hasheq))
  (walk-forms forms (lambda (e) (match e [(cons (? pair? c) _) (hash-set! on-the-spot c #t)] [_ (void)])))
  (define (call! e f args)
    (define d (hash-ref functions f))
    (define (passing? a) (or (made? a) (ormap boxed? (named-by a))))
    (define later (later-of f))
    (when (and (= (length (car d)) (length args))
	       (not (calls-itself? f))
	       (for/or ([p (car d)] [a args]) (and (memq p later) (container? p) (passing? a))))
      (hash-set! calls e d)))
  (walk-forms forms
    (lambda (e)
      (match e
        [(cons (? symbol? h) (? list? args)) #:when (not (hash-ref on-the-spot e #f))
	 (match (functions-of h) [(list (? values f)) (call! e f args)] [_ (void)])]
        [_ (void)])))
  (define later
    (for*/list ([(f d) functions] #:unless (hash-ref loops f #f) [l (in-value (later-of f))] [p (car d)] #:when (and (memq p l) (container? p))) p))
  (values boxed gives kept calls (reverse notes) later))

;; E with a symbol of its own for each of the names OWN
(define (renewed own e)
  (define new (make-hasheq))
  (for ([s own]) (hash-set! new s (scope-respell s (symbol->string (scope-spelling s)))))
  (with-names (lambda (s) (hash-ref new s #f)) e))

;; The calls first, one at a time, then the local functions.
(define (long-lived-closures prog)
  (define replaced (make-hasheq))	; the functions whose calls became their bodies
  (define (first-call calls forms)	; FORMS with one call replaced
    (define done? #f)
    (map (lambda (f)
	   (let walk ([e f])
	     (cond [done? e]
		   [(hash-ref calls e #f)
		    => (lambda (d)
			 (set! done? #t)
			 (hash-set! replaced (car e) #t)
			 (define new (renewed (append (car d) (names-bound-in (cons 'begin (cdr d)))) (cons 'let d)))
			 `(let ,(map list (cadr new) (cdr e)) ,@(cddr new)))]
		   [else (map-subexprs walk e)])))
	 forms))
  (define (settled forms)
    (let-values ([(boxed gives kept calls notes later) (long-lived forms)])
      (cond [(positive? (hash-count calls)) (settled (first-call calls forms))]
	    [(positive? (hash-count kept)) (settled (as-lambdas forms kept))]
	    [else forms])))
  (if (closures? prog)
      (let* ([forms (program-forms (resolve-scopes prog))] [next (settled forms)])
	(if (eq? next forms) prog (unresolve-scopes (with-forms prog (without replaced next)))))
      prog))

;; FORMS without those of the FUNCTIONS that nobody calls any more: they
;; have no types.
(define (without functions forms)
  (define (times x e) (count (lambda (s) (eq? s x)) (flatten-symbols e)))
  (define (left-over? x whole) (and (hash-ref functions x #f) (= (times x forms) (times x whole))))
  (define (stays? f)
    (match f
      [(list* 'define (cons x _) _) (not (left-over? x f))]
      [(list (? symbol? x) (list* 'lambda _)) (not (left-over? x f))]
      [_ #t]))
  (define (walk e)
    (match (map-subexprs walk e)
      [(list* 'let (? list? bs) body) (list* 'let (filter stays? bs) (filter stays? body))]
      [(list* (and h (or 'define 'lambda)) ps body) (list* h ps (filter stays? body))]
      [e e]))
  (define next (if (zero? (hash-count functions)) forms (filter stays? (map walk forms))))
  (if (= (length (flatten-symbols next)) (length (flatten-symbols forms))) forms (without functions next)))

;; The local functions KEPT as lambdas, which hold numbers by value:
;; (define (f x) ..) is (define f (lambda (x) ..)).  One that calls itself
;; is a lambda around its definition, and so are several that call one
;; another.  Each stands after the definitions that it reads.
;;[ja] 残る局所関数を lambda にする。自分を呼ぶものは、定義ごと lambda で包む。
(define (as-lambdas forms kept)
  (define (scope body)
    (define here (filter-map (lambda (f) (match f [(list* 'define (cons (? symbol? g) (? list?)) _) (cons g f)] [_ #f])) body))
    (define (calls g) (filter (lambda (h) (assq h here)) (remove-duplicates (flatten-symbols (cddr (cdr (assq g here)))) eq?)))
    (define (reached g)			; from G, G itself only if it is called again
      (let more ([todo (calls g)] [seen '()])
	(cond [(null? todo) seen]
	      [(memq (car todo) seen) (more (cdr todo) seen)]
	      [else (more (append (calls (car todo)) (cdr todo)) (cons (car todo) seen))])))
    (define (as-lambda g)
      (match-define (list* 'define (cons _ ps) forms) (cdr (assq g here)))
      (define round (filter (lambda (h) (memq g (reached h))) (reached g)))
      `(define ,g
	 (lambda ,ps
	   ,@(if (null? round)
		 forms
		 (let ([all `(begin ,@(map (lambda (h) (cdr (assq h here))) round) (,g ,@ps))])
		   (match (renewed (names-bound-in all) (cons g all))
		     [(list* g2 'begin defs) (append (drop-right defs 1) `((,g2 ,@ps)))]))))))
    (let place ([todo body] [waiting '()] [done '()])
      (define (ready? f)		; nothing it reads is defined later
	(not (sexp-has? (caddr f) (append (body-defined todo) (map cadr (remq f waiting))))))
      (cond [(findf ready? waiting) => (lambda (f) (place todo (remq f waiting) (cons f done)))]
	    [(null? todo) (reverse (append waiting done))]
	    [else
	     (match (car todo)
	       [(list* 'define (cons (? (lambda (g) (hash-ref kept g #f)) g) (? list?)) _)
		(place (cdr todo) (append waiting (list (as-lambda g))) done)]
	       [f (place (cdr todo) waiting (cons f done))])])))
  (define (walk e)
    (match (map-subexprs walk e)
      [(list* 'let (? symbol? n) bs body) (list* 'let n bs (scope body))]
      [(list* (and h (or 'define 'lambda 'let 'let*)) (and ps (or (? pair?) (? null?))) body) (list* h ps (scope body))]
      [e e]))
  (map walk forms))

;;;; ---------------- the boxes ----------------
;;;;
;;;;   (let ((a (make-vector n 0.0))) .. (lambda (i) (vector-ref a i)))
;;;;
;;;; becomes
;;;;
;;;;   (let ((a-box (scm2cpp-box (make-vector n 0.0))))
;;;;     (let ((a (scm2cpp-unbox a-box)))
;;;;       .. (lambda (i) (let ((a (scm2cpp-unbox a-box))) (vector-ref a i)))))
;;;;
;;;; a is a C++ reference, a vector like any other to the loops and to the
;;;; functions called, and the lambda holds the box.  So with a loop's
;;;; variable, and with a parameter: the loop, or the function, takes the
;;;; box.  A variable that set! gives another vector is its box, and each
;;;; use of it (scm2cpp-unbox a).  A function whose value is the vector
;;;; gives the box, so that what the caller writes reaches the closure.
;;[ja] 箱。変数 a は箱の中身への C++ の参照なので、ループや呼び出す関数からは普通のベクタに
;;[ja] 見える。クロージャは箱を持つ。ループの変数や仮引数でも同じで、箱を受け取る。set! で別の
;;[ja] ベクタが入る変数は、変数そのものが箱で、使うところがすべて (scm2cpp-unbox a) になる。
;;[ja] ベクタを返す関数は箱を返すので、呼び出した側の書き込みもクロージャに見える。
(define (long-lived-vectors prog)
  (define resolved (resolve-scopes prog))
  (define forms (program-forms resolved))
  (define no-vectors			; a variable that is assigned is the closures' cell, no vector's; and the functions
    (let ([h (name-set (assigned-names forms))])
      (walk-forms forms (lambda (e) (match e [(list* 'define (cons f _) _) (hash-set! h f #t)] [_ (void)])))
      h))
  (define H				; ... the boxes that closures ask for among them
    (if (closures? prog)
	(let-values ([(boxed gives kept calls notes later) (long-lived forms)])
	  (held-vectors forms (filter (lambda (x) (not (hash-ref no-vectors x #f))) (append (hash-keys boxed) (map car notes))) later))
	(held-vectors forms)))
  (define by-lambda (if (held-any? H) (handed-by-lambda H forms) forms))
  (if (eq? by-lambda forms)
      (boxes-written prog resolved forms H)
      (long-lived-vectors (unresolve-scopes (with-forms resolved by-lambda)))))
;; A function that a builtin is given by name takes no box from it, and may
;; give one where the builtin takes the vector itself.  Where H has boxes for
;; what it is handed, or for what it gives, the builtin is given
;; (lambda (x) (f x)): f is called by the program alone then, and takes
;; what x has.
;;[ja] map などに名前で渡された関数は箱を受け取れないので、箱が関わるところは (lambda (x) (f x)) にしてから解析し直す。
(define (handed-by-lambda H forms)
  (define changed? #f)
  (define (called f n)
    (define xs (build-list n (lambda (_) (gensym 'x))))
    (set! changed? #t)
    `(lambda ,xs (,f ,@xs)))
  (define (walk e)
    (match e
      [(list (and h (or 'map 'for-each 'vector-map 'vector-for-each)) (? symbol? f) vs ...)
       #:when (or (held-gives? H f) (ormap (lambda (v) (held-inside? H v)) vs))
       `(,h ,(called f (length vs)) ,@(map walk vs))]
      [(list 'dynamic-wind a (? symbol? f) c) #:when (held-gives? H f) `(dynamic-wind ,(walk a) ,(called f 0) ,(walk c))]
      [_ (map-subexprs walk e)]))
  (define new (map walk forms))
  (if changed? new forms))
(define (boxes-written prog resolved forms H)
  (define-values (boxed gives kept calls notes later)
    (if (or (held-any? H) (closures? prog)) (long-lived forms H) (values (make-hasheq) (make-hasheq) #f #f '() '())))
  (define (said e)			; as it was written; which row of an array a builtin hands on is not known
    (let row ([e (with-names scope-spelling e)])
      (match e [(list 'vector-ref v #f) `(vector-ref ,(row v) ..)] [(cons a b) (cons (row a) (row b))] [_ e])))
  (for ([n (held-notes H)])
    (define v (said (note-vector n)))
    (match* ((said (note-form n)) (said (note-lost n)))
      [(_ (? pair? call))
       (error 'scm2cpp
	      "~s returns ~s, a vector that was there before the call; C++ returns a copy of it, which a write does not go beyond. Name the vector itself there, or write (vector-copy ~s) if a copy is meant."
	      call v call)]
      [((and e (list 'set! x _)) _)
       (error 'scm2cpp
	      "~s makes ~a the vector ~s in Scheme, and a write through either name reaches both; C++ assigns a copy. Write (set! ~a (vector-copy ~s)) if a copy is meant, or bind the name with let where it is to be the same vector."
	      e x v x v)]
      [(e _) (eprintf "warning: ~s has a copy of ~s, one vector in Scheme: one of the two is written afterwards~a, and the results can differ~n"
		      e v (if (sexp-has? prog '(eq? eqv?)) ", or compared with the other by eq?" ""))]))
  (for ([n notes])
    (eprintf (string-append "warning: " (cdr n) "~n") (scope-spelling (car n))))
  (if (and (zero? (hash-count boxed)) (not (held-any? H)) (zero? (hash-count (held-copied H))) (not (sexp-has? prog '(scm2cpp-kept))))
      prog
      (unresolve-scopes (with-forms resolved (with-boxes boxed gives H forms)))))
(define (with-boxes boxed gives H forms)
  (define again (name-set (assigned-names forms)))
  (define boxes (make-hasheq))		; variable -> its box: itself, or one that stands beside it
  (define taking (make-hasheq))		; loops and functions that are given boxes -> their parameters
  (define loops (make-hasheq))		; a named let -> #t
  (define box-loops (make-hasheq))	; ... whose value is a box -> #t
  (define (boxed? x) (hash-ref boxed x #f))
  (define (box x) (hash-ref! boxes x (lambda () (if (hash-ref again x #f) x (scope-respell x (format "~a-box" (scope-spelling x)))))))
  (define (alone? x) (and (boxed? x) (eq? x (box x))))
  (define (beside? x) (and (boxed? x) (not (alone? x))))
  (define (takes! f ps) (when (ormap (lambda (p) (or (boxed? p) (held-copied? H p))) ps) (hash-set! taking f ps)))
  ;; ((define x v) f ..) becomes ((let ((x v)) f ..)), unless a form before
  ;; it reads x, or what is defined after
  (walk-forms forms
    (lambda (e)
      (match e
        [(or (list* 'let (? symbol? f) (list (list ps _) ...) _) (list* 'define (cons (? symbol? f) (? list? ps)) _))
	 (takes! f ps)]
	[(or (list 'define (? symbol? f) (list* 'lambda (? list? ps) _)))
	 (takes! f ps)]
	[(list* (or 'let 'let* 'letrec 'letrec*) (list (list xs vs) ...) _)
	 (for ([x xs] [v vs]) (match v [(list* 'lambda (? list? ps) _) (takes! x ps)] [_ (void)]))]
        [_ (void)])
      (match e [(list* 'let (? symbol? f) _) (hash-set! loops f #t)] [_ (void)])
      (when (list? e)
	(for ([f e] [k (in-naturals)])
	  (match f
	    [(list 'define (? boxed? x) _) #:when (sexp-has? (take e k) (body-defined (drop e k))) (hash-set! boxes x x)]
	    [_ (void)])))))
  ;; BODY with the plain names, those it uses, of the XS that have a box beside them
  (define (named xs body)
    (define ys (filter (lambda (x) (and (beside? x) (sexp-has? body (list x)))) xs))
    (if (null? ys) body `((let ,(map (lambda (y) `(,y (scm2cpp-unbox ,(box y)))) ys) ,@body))))
  (define (unnamed xs e) (with-names (lambda (s) (and (memq s xs) (beside? s) `(scm2cpp-unbox ,(box s)))) e))
  (define (binding x) (if (boxed? x) (box x) x))
  (define (given x v) (cond [(boxed? x) (box-of v)] [(held-copied? H x) (copied v)] [else (conv v)]))
  (define (gives? e) (or (held-call? H e) (match e [(cons (? symbol? f) _) (hash-ref gives f #f)] [_ #f])))
  (define (box? e) (if (symbol? e) (boxed? e) (or (gives? e) (held-fetch? H e))))
  (define (next-round? e) (match e [(cons (? symbol? f) _) (hash-ref loops f #f)] [_ #f]))
  (define (box-or-round? e) (or (box? e) (next-round? e)))
  (define (box-of v)			; the box of the vector V gives
    (match v
      [(? symbol?) #:when (boxed? v) (box v)]
      [(? gives?) (call v)]
      [(? fetch?) (fetch v)]
      [(? next-round?) (call v)]
      [(list 'scm2cpp-kept v) (box-of v)]
      [(or (? symbol?) (list 'vector-ref _ _)) `(scm2cpp-box (vector-copy ,(conv v)))]
      [_ #:when (not (ormap box-or-round? (choices v box-or-round?))) `(scm2cpp-box ,(open-extent (conv v)))]
      [_ (by-arms v box-of)]))
  (define (by-arms v of)		; V with (OF e) for each expression E its value may come from
    (match v
      [`(if ,c ,a ,b) `(if ,(conv c) ,(of a) ,(of b))]
      [(list* 'cond cs) `(cond ,@(map (lambda (c) (append (map conv (drop-right c 1)) (list (of (last c))))) cs))]
      [(list 'begin ss ... e) `(begin ,@(map conv ss) ,(of e))]
      [(list* (or 'let 'do) _) (conv v of)]))
  (define (copied v)			; a vector of its own with what V gives
    (match v
      [(or (? symbol?) (list 'vector-ref _ _)) `(vector-copy ,(conv v))]
      [(list* (or 'if 'cond 'begin 'let 'do) _) (by-arms v copied)]
      [_ (conv v)]))
  (define (call e)			; a function may take boxes
    (match-define (cons f args) e)
    (cons (if (pair? f) (conv f) f)
	  (for/list ([a args] [c (match (hash-ref taking f #f) [#f (map conv args)] [ps (map given ps args)])])
	    (case (held-replaced? H e a) [(box) (keep c)] [(vector) `(vector-copy ,c)] [else c]))))
  ;; C stands for a box in a table that the function called may give
  ;; another one: this one stays until the call is done
  (define (keep c)
    (match c
      [(list 'scm2cpp-unbox b) `(scm2cpp-unbox (scm2cpp-keep ,b))]
      [(list 'vector-ref v i) `(vector-ref ,(keep v) ,i)]
      [_ `(scm2cpp-keep ,c)]))
  (define (keeps? e) (and (list? e) (pair? e) (ormap (lambda (a) (held-replaced? H e a)) (cdr e))))
  ;; (let (.. (x (vector-ref E i)) ..) body), E a box's vector, x a row of
  ;; it: E has a name first, and x is a reference to the row
  (define (row-of-box? x v)
    (and (not (boxed? x)) (held-vector? H x)
	 (match v [(list 'vector-ref _ _) (let ([r (vref-root v)]) (and (pair? r) (or (gives? r) (fetch? r))))] [_ #f])))
  (define (array-named xs vs body)
    (define k (index-where (map cons xs vs) (lambda (b) (row-of-box? (car b) (cdr b)))))
    (define x (list-ref xs k))
    (define v (list-ref vs k))
    (define a (scope-respell x (format "~a-array" (scope-spelling x))))
    (hash-set! boxed a #t)
    (define bs (map list xs (list-set vs k (let in ([v v]) (match v [(list 'vector-ref w i) `(vector-ref ,(in w) ,i)] [_ a])))))
    (define named `(let ((,a ,(vref-root v))) (let ,(drop bs k) ,@body)))
    (if (zero? k) named `(let ,(take bs k) ,named)))
  ;; the box that a table, a list or a promise has for a vector, and what puts one there
  (define (fetch? e) (held-fetch? H e))
  (define (fetch e)
    (match e
      [(list 'hash-ref h k d) `(hash-ref ,(conv h) ,(conv k) ,(box-of d))]
      [(list 'memo-call h v ks ...) `(memo-call ,(conv h) ,(box-of v) ,@ks)]
      [_ (map-subexprs conv e)]))
  (define (put? e)
    (match e [(list* (or 'hash-set! 'list 'make-list 'cons 'vector-set! 'vector-fill! 'make-vector 'vector) _) (held-put? H e)] [_ #f]))
  (define (put e)
    (match e
      [(list 'vector-set! a i v) `(vector-set! ,(conv a) ,(conv i) ,(box-of v))]
      [(list 'vector-fill! a v) `(vector-fill! ,(conv a) ,(box-of v))]
      [(list 'make-vector n v) `(make-vector ,(conv n) ,(box-of v))]
      [(list* 'vector vs) (cons 'vector (map box-of vs))]
      [(list 'hash-set! h k v) `(hash-set! ,(conv h) ,(conv k) ,(box-of v))]
      [(list* 'list vs) (cons 'list (map box-of vs))]
      [(list 'make-list n v) `(make-list ,(conv n) ,(box-of v))]
      [(list 'cons v l) `(cons ,(box-of v) ,(conv l))]))
  ;; two boxes that one parameter takes are of one type: std::vector
  (define (open-extent v)
    (match v [(list 'make-vector (? number? n) x) #:when (positive? (hash-count taking)) `(make-vector (+ ,n 0) ,x)] [_ v]))
  (define (body-of forms [result conv])
    (let next ([fs forms])
      (match fs
	['() '()]
	[(list e) (list (result e))]
	[(cons (list 'define (? boxed? x) v) rest)
	 (if (alone? x)
	     (cons `(define ,x ,(box-of v)) (next rest))
	     `((let ((,(box x) ,(box-of v))) ,@(named (list x) (next rest)))))]
	[(cons f rest) (cons (conv f) (next rest))])))
  (define (reads-here ps body)		; the variables with boxes that a lambda with these parameters and this BODY reads itself
    (define inside (name-set (append ps (names-bound-in (cons 'begin body)))))
    (define out '())
    (let walk ([e body])
      (match e
	[(? symbol?) (when (and (beside? e) (scope-local? e) (not (hash-ref inside e #f)) (not (memq e out))) (set! out (cons e out)))]
	[(list* (or 'lambda 'quote) _) (void)]
	[(cons a b) (walk a) (walk b)]
	[_ (void)]))
    (reverse out))
  (define (conv e [result conv])
    (match e
      [(? symbol?) (if (alone? e) `(scm2cpp-unbox ,e) e)]
      ;; what a table holds may have two names: the variable gets that very box
      [(list 'set! (? symbol? x) v)
       (cond [(not (alone? x)) `(set! ,x ,(conv v))]
	     [(held-variable? H x) `(set! ,x ,(box-of v))]
	     [else `(scm2cpp-set-box! ,x ,(conv v))])]
      [(list* 'lambda ps body)
       (define xs (reads-here (param-names ps) body))
       (define new (named xs (named (param-names ps) (body-of body (if (held-gives? H e) box-of conv)))))
       `(lambda ,(if (list? ps) (map binding ps) ps) ,@(cdr (renewed xs (cons 'begin new))))]
      [(list* 'define (cons f (? list? ps)) body)
       `(define (,f ,@(map binding ps)) ,@(named ps (body-of body (if (or (hash-ref gives f #f) (held-gives? H f)) box-of conv))))]
      [(list* 'let (? symbol? f) (list (list xs vs) ...) body)
       (when (eq? result box-of) (hash-set! box-loops f #t))
       `(let ,f ,(map (lambda (x v) (list (binding x) (given x v))) xs vs)
	  ,@((if (by-rounds? e) unnamed named) xs (body-of body result)))]	; a loop stays one
      [(list* 'let (list (list xs vs) ...) body)
       #:when (ormap row-of-box? xs vs)
       (conv (array-named xs vs body) result)]
      [(list* 'let (list (list xs vs) ...) body)
       `(let ,(map (lambda (x v) (list (binding x) (given x v))) xs vs) ,@(named xs (body-of body result)))]
      [(list* 'do (list (list* xs vss) ...) (cons test rs) body)
       `(do ,(map (lambda (x vs) (cons (binding x) (unnamed xs (map (lambda (v) (given x v)) vs)))) xs vss)
	    ,(unnamed xs (cons (conv test) (body-of rs result)))
	  ,@(named xs (map conv body)))]
      [(list 'scm2cpp-kept v)		; the place may be given another vector while this one is in use
       (if (ormap box? (choices v box?)) `(scm2cpp-unbox (scm2cpp-keep ,(box-of v))) `(vector-copy ,(conv v)))]
      [(or (? gives?) (cons (? (lambda (f) (and (symbol? f) (hash-ref box-loops f #f)))) (? list?))) `(scm2cpp-unbox ,(call e))]
      [(? fetch?) `(scm2cpp-unbox ,(fetch e))]
      [(? put?) (put e)]
      [(cons (? symbol? f) (? list? _)) #:when (hash-ref taking f #f) (call e)]	; (a loop's next round, too)
      [(? keeps?) (call e)]
      [_ (map-subexprs conv e)]))
  (append-map (lambda (f)		; a variable of the top level: its box before it
		(match f
		  [(list 'define (? symbol? x) v)
		   #:when (boxed? x)
		   (if (alone? x) `((define ,x ,(box-of v))) `((define ,(box x) ,(box-of v)) (define ,x (scm2cpp-unbox ,(box x)))))]
		  [_ (list (conv f))]))
	      forms))

(module+ test
  (require rackunit)
  (define (converted p) (long-lived-vectors (long-lived-closures p)))
  (define (warned p) (let ([o (open-output-string)]) (parameterize ([current-error-port o]) (converted p)) (get-output-string o)))
  ;; a vector that the closure given back reads; one whose closure stays has no box
  (check-equal? (converted '(define (mk n) (let ((a (make-vector n 0.0))) (fill! a) (lambda (i) (vector-ref a i)))))
                '(define (mk n) (let ((a-box (scm2cpp-box (make-vector n 0.0))))
				  (let ((a (scm2cpp-unbox a-box)))
				    (fill! a)
				    (lambda (i) (let ((a (scm2cpp-unbox a-box))) (vector-ref a i)))))))
  (let ([p '(define (f n) (let ((a (make-vector n 0.0))) (let ((g (lambda (i) (vector-ref a i)))) (g 0))))])
    (check-equal? (converted p) p))
  ;; put into a variable of the top level, or into a vector handed over
  (check-equal? (converted '(begin (define hook (lambda (k) 0))
				   (define (start) (let ((h (make-hash))) (set! hook (lambda (k) (hash-ref h k))) 0))))
                '(begin (define hook (lambda (k) 0))
			(define (start) (let ((h-box (scm2cpp-box (make-hash))))
					  (set! hook (lambda (k) (let ((h (scm2cpp-unbox h-box))) (hash-ref h k))))
					  0))))
  (check-true (sexp-has? (converted '(define (add! t n) (let ((a (make-vector n 1.0))) (vector-set! t 0 (lambda (i) (vector-ref a i))) 0)))
			 '(scm2cpp-box)))
  ;; given another vector by set!: the variable is the box
  (check-equal? (converted '(define (mk n) (let ((a (make-vector n 0.0))) (lambda (x) (set! a (make-vector n x)) (vector-ref a 0)))))
                '(define (mk n) (let ((a (scm2cpp-box (make-vector n 0.0))))
				  (lambda (x) (scm2cpp-set-box! a (make-vector n x)) (vector-ref (scm2cpp-unbox a) 0)))))
  ;; a second name has the same box; of two by a test, that one's
  (check-equal? (converted '(define (mk n) (let ((a (make-vector n 0.0))) (let ((d a)) (lambda (i) (vector-ref d i))))))
                '(define (mk n) (let ((a-box (scm2cpp-box (make-vector n 0.0))))
				  (let ((d-box a-box))
				    (lambda (i) (let ((d (scm2cpp-unbox d-box))) (vector-ref d i)))))))
  (check-true (sexp-has? (converted '(define (mk c a) (let ((a (vector-copy a)) (b (vector 1.0))) (let ((d (if c a b))) (lambda (i) (+ (vector-ref a i) (vector-ref b i) (vector-ref d i)))))))
			 '(d-box)))
  ;; a closure in a closure: each has the box; and a definition in a body
  (check-equal? (converted '(define (mk) (define a (vector 1.0 2.0)) (lambda (i) (lambda (x) (vector-set! a i x) (vector-ref a 0)))))
                '(define (mk) (let ((a-box (scm2cpp-box (vector 1.0 2.0))))
				(lambda (i) (lambda (x) (let ((a (scm2cpp-unbox a-box))) (vector-set! a i x) (vector-ref a 0)))))))
  ;; the vector is an argument: the function's body in place of the call
  (check-equal? (long-lived-closures '(begin (define (getter v) (lambda (i) (vector-ref v i)))
					     (define (main) (let ((get (getter (make-vector 4 2.0)))) (get 1)))))
                '(begin (define (main) (let ((get (let ((v (make-vector 4 2.0))) (lambda (i) (vector-ref v i))))) (get 1)))))
  (let ([p '(begin (define g (make-vector 4 2.0))
		   (define (getter v) (lambda (i) (vector-ref v i)))
		   (define (main) (let ((get (getter g))) (get 1))))])
    (check-equal? (converted p) p))
  ;; one that calls itself takes the box, and so does a loop
  (check-equal? (converted '(begin (define (nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (nest (- k 1) v)))
				   (define (mk n) (let ((a (make-vector n 3.0))) (nest 2 a)))))
                '(begin (define (nest k v-box)
			  (if (= k 0) (lambda (i) (let ((v (scm2cpp-unbox v-box))) (vector-ref v i))) (nest (- k 1) v-box)))
			(define (mk n) (let ((a-box (scm2cpp-box (make-vector n 3.0)))) (nest 2 a-box)))))
  (check-equal? (converted '(define (mk n) (do ((k 0 (+ k 1)) (v (make-vector n 1.0) (step v))) ((= k 3) (lambda (i) (vector-ref v i))) (fill! v))))
                '(define (mk n) (do ((k 0 (+ k 1)) (v-box (scm2cpp-box (make-vector n 1.0)) (scm2cpp-box (step (scm2cpp-unbox v-box)))))
				    ((= k 3) (lambda (i) (let ((v (scm2cpp-unbox v-box))) (vector-ref v i))))
				  (let ((v (scm2cpp-unbox v-box))) (fill! v)))))
  ;; a local function given back is a lambda; around its definition, if it calls itself
  (check-equal? (converted '(define (mk) (let ((n 0)) (define (next) (set! n (+ n 1)) n) next)))
                '(define (mk) (let ((n 0)) (define next (lambda () (set! n (+ n 1)) n)) next)))
  (check-equal? (converted '(define (mk c) (define (up k) (if (= k 0) c (+ 1 (up (- k 1))))) up))
                '(define (mk c) (define up (lambda (k) (define (up k) (if (= k 0) c (+ 1 (up (- k 1))))) (up k))) up))
  (let ([p '(define (f c) (define (up k) (if (= k 0) c (+ 1 (up (- k 1))))) (up 3))]) (check-equal? (converted p) p))
  ;; ... after what it reads
  (check-match (converted '(define (mk c) (define (f x) (* 2 (g x))) (define (g x) (+ x c)) f))
	       `(define (mk c) (define g ,_) (define f ,_) f))
  ;; a function whose value is such a vector gives the box, to a variable of
  ;; the top level, too
  (define (of-hook . more)
    `(begin (define hook (lambda (i) 0.0))
	    (define (mk n) (let ((a (make-vector n 1.5))) (set! hook (lambda (i) (vector-ref a i))) a))
	    ,@more))
  (check-equal? (converted (of-hook '(define (run) (let ((b (mk 4))) (vector-set! b 1 3.0) (hook 1)))))
		'(begin (define hook (lambda (i) 0.0))
			(define (mk n) (let ((a-box (scm2cpp-box (make-vector n 1.5))))
					 (set! hook (lambda (i) (let ((a (scm2cpp-unbox a-box))) (vector-ref a i))))
					 a-box))
			(define (run) (let ((b-box (mk 4))) (let ((b (scm2cpp-unbox b-box))) (vector-set! b 1 3.0) (hook 1))))))
  (check-match (converted '(begin (define hook (lambda (i) 0.0))
				  (define (mk c) (if c (let ((a (vector 1.5))) (set! hook (lambda (i) (vector-ref a i))) a) (vector 0.5)))
				  (define b (mk #t))
				  (define (main) (vector-set! b 0 3.0) (hook 0))))
	       `(begin ,_ (define (mk c) (if c (let ((a-box ,_)) ,_ a-box) (scm2cpp-box (vector 0.5))))
		       (define b-box (mk #t)) (define b (scm2cpp-unbox b-box)) (define (main) (vector-set! b 0 3.0) (hook 0))))
  ;; ... unless the vector only goes to a variable that stays as long as the
  ;; closures; and a table whose closures stay in the function has none
  (for ([p (list (of-hook '(define b (mk 4)) '(define (main) (vector-set! b 1 3.0) (hook 1)))
		 '(begin (define (tab n) (let ((t (make-vector n (lambda () 0)))) (vector-set! t 0 (lambda () (vector-length t))) t))
			 (define (main) (let ((t (tab 3))) ((vector-ref t 0)))))
		 '(define (sum n)
		    (let ((t (make-vector n (delay 0))))
		      (do ((i 1 (+ i 1))) ((= i n)) (vector-set! t i (delay (+ i (force (vector-ref t (- i 1)))))))
		      (force (vector-ref t (- n 1))))))])
    (check-equal? (converted p) p))
  ;; stored by a function, through another name
  (check-true (sexp-has? (converted '(begin (define (put! v f) (vector-set! v 0 f) 0)
					    (define (run n)
					      (let ((t (make-vector 1 (lambda (i) 0.0))))
						(let ((u t) (b (make-vector n 1.0))) (put! u (lambda (i) (vector-ref b i))))
						((vector-ref t 0) 1)))))
			 '(b-box)))
  ;; ... to one that has another vector first
  (check-equal? (last (converted (of-hook '(define (run) (let ((b (make-vector 4 0.0))) (set! b (mk 4)) (vector-set! b 1 3.0) (hook 1))))))
		'(define (run) (let ((b (scm2cpp-box (make-vector 4 0.0)))) (set! b (mk 4)) (vector-set! (scm2cpp-unbox b) 1 3.0) (hook 1))))
  ;; ... by a function whose closure reads several vectors: each has a box
  (check-equal? (converted '(begin (define g (vector 1.0 2.0))
				   (define (nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (nest (- k 1) v)))
				   (define (main) (let ((f (nest 1 g)) (h (nest 1 (make-vector 2 0.5)))) (+ (f 0) (h 0))))))
		'(begin (define g-box (scm2cpp-box (vector 1.0 2.0)))
			(define g (scm2cpp-unbox g-box))
			(define (nest k v-box)
			  (if (= k 0) (lambda (i) (let ((v (scm2cpp-unbox v-box))) (vector-ref v i))) (nest (- k 1) v-box)))
			(define (main) (let ((f (nest 1 g-box)) (h (nest 1 (scm2cpp-box (make-vector (+ 2 0) 0.5))))) (+ (f 0) (h 0))))))
  ;; ... unless the function is a value, whose parameters are as they are
  (check-regexp-match "reads v after it is gone.*nest is handed on"
    (warned '(begin (define (nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (nest (- k 1) v)))
		    (define (use f) ((f 1 (vector 1.0)) 0))
		    (define (main) (let ((h (nest 1 (make-vector 2 0.5)))) (use nest) (h 0))))))
  (check-equal? (warned '(begin (define g (vector 1.0 2.0))
				(define (nest k v) (if (= k 0) (lambda (i) (vector-ref v i)) (nest (- k 1) v)))
				(define (main) (let ((f (nest 1 g))) (f 0)))))
		"")

  ;; what a table, a list, a promise or an array has in it (held-vectors.scm says which)
  (define-syntax-rule (check-boxes from to) (check-equal? (converted 'from) 'to))
  (check-boxes (begin (define (f h k) (let ((row (hash-ref h k))) (vector-set! row 0 1.0) 0))
		      (define (main) (let ((h (make-hash)) (a (make-vector 3 0.0))) (hash-set! h 1 a) (f h 1) (vector-ref a 0))))
	       (begin (define (f h k) (let ((row-box (hash-ref h k))) (let ((row (scm2cpp-unbox row-box))) (vector-set! row 0 1.0) 0)))
		      (define (main)
			(let ((h (make-hash)) (a-box (scm2cpp-box (make-vector 3 0.0))))
			  (let ((a (scm2cpp-unbox a-box))) (hash-set! h 1 a-box) (f h 1) (vector-ref a 0))))))
  (check-boxes (define (main)
		 (let ((a (vector 1.0)))
		   (let ((l (list a (vector 3.0)))) (vector-set! (car l) 0 5.0) (for-each (lambda (v) (vector-set! v 0 0.0)) l) (vector-ref a 0))))
	       (define (main)
		 (let ((a-box (scm2cpp-box (vector 1.0))))
		   (let ((a (scm2cpp-unbox a-box)))
		     (let ((l (list a-box (scm2cpp-box (vector 3.0)))))
		       (vector-set! (scm2cpp-unbox (car l)) 0 5.0)
		       (for-each (lambda (v-box) (let ((v (scm2cpp-unbox v-box))) (vector-set! v 0 0.0))) l)
		       (vector-ref a 0))))))
  (check-boxes (define (main) (let ((a (vector 1.0))) (let ((p (make-promise (lambda () a)))) (vector-set! (force p) 0 5.0) (vector-ref a 0))))
	       (define (main)
		 (let ((a-box (scm2cpp-box (vector 1.0))))
		   (let ((a (scm2cpp-unbox a-box)))
		     (let ((p (make-promise (lambda () a-box)))) (vector-set! (scm2cpp-unbox (force p)) 0 5.0) (vector-ref a 0))))))
  (check-boxes (define (main n) (let ((m (make-vector n (make-vector 2 0.0)))) (vector-set! (vector-ref m 0) 1 2.0) (vector-ref (vector-ref m 1) 1)))
	       (define (main n)
		 (let ((m (make-vector n (scm2cpp-box (make-vector 2 0.0)))))
		   (vector-set! (scm2cpp-unbox (vector-ref m 0)) 1 2.0)
		   (vector-ref (scm2cpp-unbox (vector-ref m 1)) 1))))
  ;; given another vector by set!, a variable has another box, and the table keeps the old one
  (check-boxes (define (main)
		 (let ((h (make-hash)) (a (vector 1.0)))
		   (hash-set! h 0 a) (set! a (vector 2.0)) (hash-set! h 1 a) (vector-set! a 0 3.0) (vector-ref (hash-ref h 1) 0)))
	       (define (main)
		 (let ((h (make-hash)) (a (scm2cpp-box (vector 1.0))))
		   (hash-set! h 0 a) (set! a (scm2cpp-box (vector 2.0))) (hash-set! h 1 a) (vector-set! (scm2cpp-unbox a) 0 3.0)
		   (vector-ref (scm2cpp-unbox (hash-ref h 1)) 0))))
  ;; an entry replaced by the function it is given to stays until the call is done
  (check-match (converted '(begin (define h (make-hash))
				  (define (renew! v k) (hash-set! h k (vector 9.0)) (vector-set! v 0 1.0) (vector-ref v 0))
				  (define (main) (hash-set! h 0 (vector 1.0)) (renew! (hash-ref h 0) 0))))
	       `(begin ,_ ,_ (define (main) ,_ (renew! (scm2cpp-unbox (scm2cpp-keep (hash-ref h 0))) 0))))
  ;; so does a row that keep-replaced-vectors has marked: the box, or a copy where that is as good
  (define (marked . body)
    (last (converted `(begin (define m (vector (vector 1.0) (vector 2.0)))
			     (define (put! k) (vector-set! m k (vector 9.0)) 0)
			     (define (f k) (let ((r (scm2cpp-kept (vector-ref m k)))) ,@body (vector-ref r 0)))))))
  (check-equal? (marked '(put! k)) '(define (f k) (let ((r (vector-copy (vector-ref m k)))) (put! k) (vector-ref r 0))))
  (check-equal? (marked '(put! k) '(vector-set! r 0 3.0))
		'(define (f k) (let ((r-box (vector-ref m k))) (let ((r (scm2cpp-unbox r-box))) (put! k) (vector-set! r 0 3.0) (vector-ref r 0)))))
  ;; a local function has a box for a parameter, too, and one that is not in
  ;; use when it is given a closure's vector; a loop gives the one of its variable
  (check-boxes (define (main)
		 (let ((h (make-hash)) (a (vector 1.0)))
		   (let ((put! (lambda (v) (hash-set! h 0 v) 0))) (put! a) (vector-set! (hash-ref h 0) 0 2.0) (vector-ref a 0))))
	       (define (main)
		 (let ((h (make-hash)) (a-box (scm2cpp-box (vector 1.0))))
		   (let ((a (scm2cpp-unbox a-box)))
		     (let ((put! (lambda (v-box) (hash-set! h 0 v-box) 0)))
		       (put! a-box) (vector-set! (scm2cpp-unbox (hash-ref h 0)) 0 2.0) (vector-ref a 0))))))
  (check-boxes (define (f n)
		 (let ((a (vector 1.0)) (b (vector 2.0)))
		   (let ((d (let loop ((k 0) (x a) (y b)) (if (= k n) x (let ((r (loop (+ k 1) y x))) (vector-set! r 0 3.0) r)))))
		     (vector-set! d 0 4.0)
		     (+ (vector-ref a 0) (vector-ref b 0)))))
	       (define (f n)
		 (let ((a-box (scm2cpp-box (vector 1.0))) (b-box (scm2cpp-box (vector 2.0))))
		   (let ((a (scm2cpp-unbox a-box)) (b (scm2cpp-unbox b-box)))
		     (let ((d-box (let loop ((k 0) (x-box a-box) (y-box b-box))
				    (if (= k n)
					x-box
					(let ((r-box (loop (+ k 1) y-box x-box))) (let ((r (scm2cpp-unbox r-box))) (vector-set! r 0 3.0) r-box))))))
		       (let ((d (scm2cpp-unbox d-box))) (vector-set! d 0 4.0) (+ (vector-ref a 0) (vector-ref b 0))))))))
  ;; a closure goes on with the entry that it was given when the table has another one: a copy, as nothing writes it
  (check-boxes (begin (define h (make-hash))
		      (define (reader v) (lambda (i) (vector-ref v i)))
		      (define (main) (hash-set! h 0 (vector 1.0)) (let ((r (reader (hash-ref h 0)))) (hash-set! h 0 (vector 2.0)) (r 0))))
	       (begin (define h (make-hash))
		      (define (main)
			(hash-set! h 0 (vector 1.0))
			(let ((r (let ((v-box (scm2cpp-box (hash-ref h 0)))) (lambda (i) (let ((v (scm2cpp-unbox v-box))) (vector-ref v i))))))
			  (hash-set! h 0 (vector 2.0))
			  (r 0)))))
  ;; a local function that its closures call has no box: that is said
  (check-regexp-match "a closure calls next after it is gone"
    (warned '(define (mk n) (let ((a (make-vector n 1.5))) (define (next k) (lambda (i) (if (< i 1) (vector-ref a k) ((next (+ k 1)) (- i 1))))) (next 0)))))
  ;; a function that a builtin is given by name is called by a lambda expression, and has boxes
  (let ([mapped '(begin (define (same v) v)
			(define (f a) (let ((b (vector-map same a))) (vector-set! (vector-ref b 0) 0 5.0) (vector-ref (vector-ref a 0) 0)))
			(define (main) (f (vector (vector 1.0) (vector 2.0)))))])
    (check-equal? (warned mapped) "")
    (check-true (sexp-has? (converted mapped) '(lambda)))
    (check-false (sexp-has? (converted (with-names (lambda (x) (and (eq? x 'vector-set!) 'max)) mapped)) '(lambda))))
  ;; ... and what stays a copy is said
  (check-regexp-match "[(]list a [(]vector 3.0[)][)] has a copy of a, one vector in Scheme"
    (warned '(define (f a) (let ((l (list a (vector 3.0)))) (vector-set! (car l) 0 1.0) (vector-ref a 0)))))
  ;; ... and stops the translation where a write to it would be lost
  (define (picked . body) (converted `(begin (define (pick a b k) (if (= k 1) a b)) (define (f v w k) ,@body))))
  (define-syntax-rule (check-stops e ...) (check-exn #rx"[(]pick v w k[)] returns v, a vector that was there before the call" (lambda () (picked 'e ...))))
  (check-stops (vector-set! (pick v w k) 0 1.0) (vector-ref w 0))
  (check-stops (let ((d (pick v w k))) (vector-set! d 0 1.0)) 0)
  (check-equal? (last (picked '(vector-ref (pick v w k) 0))) '(define (f v w k) (vector-ref (pick v w k) 0)))
  ;; ... as by a variable that is given one: if a write could tell
  (define (given-by-c++ use) `(define (f v) (let ((w (vector 0.0))) (vector-set! w 0 2.0) (set! w v) ,use)))
  (check-exn #rx"[(]set! w v[)] makes w the vector v in Scheme" (lambda () (converted (given-by-c++ '(begin (vector-set! w 0 5.0) (vector-ref v 0))))))
  (check-equal? (warned (given-by-c++ '(+ (vector-ref w 0) (vector-ref v 0)))) ""))
