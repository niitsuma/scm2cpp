#lang racket
;;;; Vectors that something other than a name holds.
;;;;
;;;; (hash-set! h k v) puts the vector itself into the table, and
;;;; (hash-ref h k) gives it back.  A C++ container holds a copy, and a name
;;;; for what comes out of it is one more copy:
;;;;
;;;;   (let ((row (hash-ref h k))) (vector-set! row 0 1.0))
;;;;
;;;; would leave the table as it was.  The same goes for the elements of a
;;;; list, for what a promise gives, and for the value of a closure that gives
;;;; a vector it has from outside.  As long as the vector is only read from
;;;; then on, a copy is as good.  Where it is written, the holder has a box
;;;; with the vector in it, and so has every name that gives it one or takes
;;;; one from it: these are the boxes of closure-boxes.scm, which does the
;;;; rewriting.  Here is the question before that: which holders, and which
;;;; names.
;;;;
;;;; An array of vectors holds them too, but C++ has its rows in it, and a
;;;; name for a row is a reference: it needs no box as long as each row is in
;;;; one place.  It gets boxes where a copy would give other results: one
;;;; vector in every place of (make-vector n row), a row that is in a list or
;;;; in a second array as well, or that has a name when another one takes its
;;;; place, if it is written here and read there.
;;[ja] 名前以外のものが持つベクタ。
;;[ja] (hash-set! h k v) は表にベクタそのものを入れ、(hash-ref h k) はそれを返す。C++ の入れ物は写しを
;;[ja] 持ち、取り出したものに名前を付けると写しがもう 1 つできるので、名前を通した書き込みは表に届かない。
;;[ja] リストの要素、promise の値、外のベクタを返すクロージャの値も同じ。入れたあと読むだけなら写しでも
;;[ja] 同じだが、書き込みがあるときは入れ物に箱を持たせ、そこへ渡す名前と受け取る名前にも箱を持たせる
;;[ja] (書き換えは closure-boxes.scm)。このファイルは、どの入れ物と名前に箱が要るかを求める。
;;[ja] ベクタを要素に持つ配列は、行が 1 か所にしか無いうちは箱が要らない(C++ でも行は配列の中にあり、名前は
;;[ja] 参照になる)。同じ行が (make-vector n row) の全要素や別の配列・リストにもあり、片方に書いて他方で読むとき、
;;[ja] また名前の付いた行が差し替えられるときは、写しでは結果が変わるので配列にも箱を持たせる。

(require "rewrite-cxx.scm")
(require (only-in "rewrite-forms.scm" assigned-names))
(require (only-in "custom-binding.scm" binding-op? binding-op-mutates))
(require (only-in "scope.scm" scope-mark))

(provide held-vectors no-held-vectors held-any?
	 held-variables held-variable? held-gives held-gives? held-copied held-copied?
	 held-notes note-form note-vector note-lost
	 held-fetch? held-call? held-put? held-replaced? held-vector? held-inside?)

;;;; ---------------- what a value is ----------------
;;;;
;;;; A thing stands for all the values that may be one another: a variable's
;;;; and what it is given, a parameter's and the arguments.  CONTENT is what
;;;; its elements are, PARAMS and VALUE are a function's, FUNCTIONS those it
;;;; may be, by name or lambda expression, MAKERS the functions a promise may
;;;; run; MARKS say what has been done with it.
;;[ja] 互いに同じ値になりうるものを 1 つの thing にまとめる(union-find)。content は要素、
;;[ja] params と value は関数の仮引数と値。
(struct thing (age up content params value functions makers marks) #:mutable)
(define things 0)
(define (a-thing params value marks) (set! things (+ things 1)) (thing things #f #f params value '() '() marks))
(define (new-thing . marks) (a-thing #f #f marks))
(define (top t)
  (define u (thing-up t))
  (if u (let ([r (top u)]) (set-thing-up! t r) r) t))
(define (union a b) (remove-duplicates (append a b) eq?))
;; The older one stands for both: a table of things (HOLDERS, WITH-ROWS) goes on
;; answering when an expression made after it, one in the words of a call, joins in.
;;[ja] 代表は古い方にする。表を作ったあとで、呼び出し側の言葉に直した式が加わっても、表が引けるように。
(define (join! a b)
  (let ([a (top a)] [b (top b)])
    (unless (eq? a b)
      (define-values (old new) (if (< (thing-age a) (thing-age b)) (values a b) (values b a)))
      (set-thing-up! new old)
      (set-thing-functions! old (union (thing-functions a) (thing-functions b)))
      (set-thing-makers! old (union (thing-makers a) (thing-makers b)))
      (set-thing-marks! old (union (thing-marks a) (thing-marks b)))
      (define (one-of get put!)
	(define-values (x y) (values (get old) (get new)))
	(cond [(not y) '()] [(not x) (put! old y) '()] [else (list (cons x y))]))
      (define parameters
	(let ([p (thing-params old)] [q (thing-params new)])
	  (cond [(not q) '()]
		[(not p) (set-thing-params! old q) '()]
		[else (when (> (length q) (length p)) (set-thing-params! old q))
		      (for/list ([x p] [y q]) (cons x y))])))
      (for ([p (append (one-of thing-content set-thing-content!) (one-of thing-value set-thing-value!) parameters)])
	(join! (car p) (cdr p))))))
(define (mark! t m) (let ([t (top t)]) (unless (memq m (thing-marks t)) (set-thing-marks! t (cons m (thing-marks t))))))
(define (marked? t . ms) (ormap (lambda (m) (memq m (thing-marks (top t)))) ms))
(define (part! t get put!) (let ([t (top t)]) (or (get t) (let ([p (new-thing)]) (put! t p) p))))
(define (content-of t) (part! t thing-content set-thing-content!))
(define (value-of t) (part! t thing-value set-thing-value!))

;;;; ---------------- the program ----------------

(define (function-form? e) (match e [(or (list* 'lambda _) (list* 'define (cons _ _) _)) #t] [_ #f]))
;; SEE! the expressions of ES, an outer one first; those of a function in them only by its form
(define (walk-own es see!)
  (for ([e es])
    (let walk ([e e])
      (see! e)
      (unless (function-form? e) (map-subexprs (lambda (x) (walk x) x) e)))))

;; The answers.  VARIABLES: those with a box, a table; GIVES: the functions
;; whose value is a box, by name or lambda expression, a table; NOTES: where
;; C++ has a copy all the same; COPIED: the variables of lets and loops that have a copy of what
;; they are given, by a let more than another name, a table.  Of an
;; expression, for itself: does it FETCH a box from its holder,
;; is it a CALL that gives one, does it PUT its vectors into a holder of
;; boxes?  May a call have REPLACED what the table had that its argument is
;; from, before it is done: a box, or a vector without one?  Is a value a
;; VECTOR?  Has the list or array it gives boxes INSIDE?  ANY?: is there
;; anything to do.
(struct held (any? variables gives notes copied fetch call put replaced vector inside))
;; The expression FORM has a copy of VECTOR, and one of the two is written.
;; LOST: a call that gives the vector, when what is written to the copy does
;; not reach it, or #f.
(struct note (form vector lost) #:transparent)
(define no-held-vectors
  (let ([no (lambda _ #f)]) (held #f (make-hasheq) (make-hasheq) '() (make-hasheq) no no no no no no)))
(define (held-copied? H x) (hash-ref (held-copied H) x #f))
(define (held-variable? H x) (hash-ref (held-variables H) x #f))
(define (held-gives? H f) (hash-ref (held-gives H) f #f))
(define (held-fetch? H e) ((held-fetch H) e))
(define (held-call? H e) ((held-call H) e))
(define (held-put? H e) ((held-put H) e))
(define (held-replaced? H e a) ((held-replaced H) e a))
(define (held-vector? H x) ((held-vector H) x))
(define (held-inside? H e) ((held-inside H) e))
;; Of FORMS, which are between resolve-scopes and unresolve-scopes.  An
;; array whose elements are vectors is no holder at first: C++ has its rows
;; in it, and a name for one is a reference.  Where a row is in a holder as
;; well, or a vector from one becomes a row, C++ has a copy; if that would
;; give other results the array is a holder, too, and all begins again.
;; NAMES have a box in any case (what a closure keeps, closure-boxes.scm);
;; the parameters LATER are read by a closure when the function is left.
;;[ja] ベクタを要素に持つ配列は、はじめは入れ物に数えない(行は配列の中にあり、名前は参照になる)。
;;[ja] 行が表やリストにも入り、写しでは結果が変わるときだけ、その配列も入れ物に加えて最初からやり直す。
(define (held-vectors forms [names '()] [later '()])
  (let again ([arrays '()] [names names])
    (define-values (H more-arrays more-names) (held-with forms arrays names later))
    (if (and (null? more-arrays) (null? more-names)) H (again (append more-arrays arrays) (append more-names names)))))
;; ... with the ARRAYS, expressions, among the holders, and boxes for the
;; NAMES; and those that should be there as well
(define (held-with forms arrays names read-later)
  (define variables (make-hasheq))	; name -> thing
  (define seen (make-hasheq))		; expression -> thing
  (define functions (make-hasheq))	; name, or lambda expression -> (params . body)
  (define read-in '())			; ... the last one of the program first
  (define owners (make-hasheq))		; a variable -> the function it is bound in, #f at the top
  (define loops (make-hasheq))		; a named let -> #t
  (define given (make-hasheq))		; a variable -> the expressions it has its value from
  (define streams (make-hasheq))	; the conses that make a stream, and the cdrs that give the rest of one
  (define copied-kinds (make-hasheq))	; a vector-copy of a list or a table -> which of the two
  (define (give! x v) (hash-update! given x (lambda (l) (if (memq v l) l (cons v l))) '()))

  (define (thing-at e)
    (cond [(symbol? e) (hash-ref! variables e new-thing)]
	  [(not (pair? e)) (new-thing)]
	  [(hash-ref seen e #f) => values]
	  [else (define t (thing-of e)) (hash-set! seen e t) t]))
  (define (all! es) (for-each thing-at es))
  (define copies '())			; (an array . one whose rows it has, too) ..
  (define (body! es) (if (pair? es) (last (map thing-at es)) (new-thing)))
  (define (one! ts) (for ([t (if (pair? ts) (cdr ts) '())]) (join! (car ts) t)) (if (pair? ts) (car ts) (new-thing)))
  (define (function! t f ps body)
    (define f-thing (new-thing))
    (hash-set! functions f (cons (param-names ps) body))
    (set! read-in (cons f read-in))
    (set-thing-functions! f-thing (list f))
    (set-thing-params! f-thing (map thing-at (param-names ps)))
    (set-thing-value! f-thing (new-thing))
    (join! t f-thing)
    (join! (value-of t) (body! body)))
  (define (called! t args)		; the value of a call of T
    (define r (new-thing))
    (join! t (a-thing args r '()))
    r)
  (define (holds! t . vs) (for ([v vs]) (join! (content-of t) v)) t)
  (define (made . marks) (apply new-thing marks))
  (define (use e m) (let ([t (thing-at e)]) (mark! t m) t))
  (define (thing-of e)
    (match e
      [(list* 'quote _) (new-thing)]
      [(list* 'define (cons (? symbol? f) ps) body) (function! (thing-at f) f ps body) (new-thing)]
      [(list (or 'define 'set!) (? symbol? x) v) (give! x v) (join! (thing-at x) (thing-at v)) (new-thing)]
      [(list* 'lambda ps body) (let ([t (new-thing)]) (function! t e ps body) t)]
      [(list* 'let (? symbol? f) (list (list xs vs) ...) body)
       (hash-set! loops f #t)
       (for ([x xs] [v vs]) (give! x v) (join! (thing-at x) (thing-at v)))
       (function! (thing-at f) f xs body)
       (value-of (thing-at f))]
      [(list* (or 'let 'let* 'letrec 'letrec*) (list (list xs vs) ...) body)
       (for ([x xs] [v vs]) (give! x v) (join! (thing-at x) (thing-at v)))
       (body! body)]
      [(list* 'do (list (list* xs vss) ...) (cons test results) body)
       (for* ([(x vs) (in-parallel xs vss)] [v vs]) (give! x v) (join! (thing-at x) (thing-at v)))
       (thing-at test)
       (all! body)
       (body! results)]
      [(list 'if c a b) (thing-at c) (one! (list (thing-at a) (thing-at b)))]
      [(list 'cond (? list? cs) ...) (one! (map (lambda (c) (body! (remq* '(else =>) c))) cs))]
      [(list* (or 'begin 'and 'or) es) (if (eq? (car e) 'begin) (body! es) (one! (map thing-at es)))]
      ;; tables
      [(list 'make-hash) (made 'table)]
      [(list* 'hash-ref h k ds) (thing-at k) (let ([t (use h 'table)]) (for ([d ds]) (holds! t (thing-at d))) (content-of t))]
      [(list 'hash-set! h k v) (thing-at k) (holds! (use h 'table) (thing-at v)) (new-thing)]
      [(list* 'memo-call h v ks) (all! ks) (content-of (holds! (use h 'table) (thing-at v)))]
      ;; vectors
      [(list 'vector-ref v i) (thing-at i) (content-of (use v 'vector))]
      [(list 'vector-set! v i x) (thing-at i) (holds! (use v 'vector) (thing-at x)) (new-thing)]
      [(list 'vector-fill! v x) (holds! (use v 'vector) (thing-at x)) (new-thing)]
      [(list 'vector-length v) (use v 'vector) (new-thing)]
      [(list 'make-vector n x) (thing-at n) (holds! (made 'vector) (thing-at x))]
      [(list* 'vector xs) (apply holds! (made 'vector) (map thing-at xs))]
      [(list 'vector-copy v)
       (define kind (hash-ref copied-kinds e 'vector))
       (define-values (t from) (values (made kind) (use v kind)))
       (when (eq? kind 'vector) (set! copies (cons (cons t from) copies)))
       (holds! t (content-of from))]
      ;; lists, and streams: what a stream gives, called, is its rest
      [(list* 'list xs) (apply holds! (made 'list) (map thing-at xs))]
      [(list 'make-list n x) (thing-at n) (holds! (made 'list) (thing-at x))]
      [(list 'cons a d)
       (define rest (thing-at d))
       (cond [(hash-ref streams e #f)
	      (define t (holds! (made 'stream 'list) (thing-at a)))
	      (join! (value-of t) rest)
	      t]
	     [else (mark! rest 'list) (holds! rest (thing-at a))])]
      [(list 'car l) (content-of (use l 'list))]
      [(list 'list-ref l i) (thing-at i) (content-of (use l 'list))]
      [(list 'cdr l) (let ([t (use l 'list)]) (if (hash-ref streams e #f) (value-of t) t))]
      [(list 'list-tail l k) (thing-at k) (use l 'list)]
      [(list 'reverse l) (use l 'list)]
      [(list* 'append ls) (one! (map (lambda (l) (use l 'list)) ls))]
      ;; promises
      [(list 'make-promise f)
       (let ([t (made 'promise)]) (set-thing-makers! t (list f)) (holds! t (value-of (thing-at f))))]
      [(list 'force p) (content-of (use p 'promise))]
      ;; functions handed to a builtin
      [(list* (and h (or 'map 'for-each 'vector-map 'vector-for-each)) f ls)
       (define what (if (memq h '(map for-each)) 'list 'vector))
       (define v (called! (thing-at f) (map (lambda (l) (content-of (use l what))) ls)))
       (if (memq h '(map vector-map)) (holds! (made what) v) (new-thing))]
      [(list 'dynamic-wind a b c) (thing-at a) (thing-at c) (called! (thing-at b) '())]
      [(list 'scm2cpp-kept v) (thing-at v)]
      [(list 'scm2cpp-box v) (holds! (made 'box) (thing-at v))]
      [(list 'scm2cpp-unbox b) (content-of (thing-at b))]
      [(cons (? symbol? h) (? list? args)) #:when (not (called? h)) (all! args) (new-thing)]
      [(cons h (? list? args)) (called! (thing-at h) (map thing-at args))]
      [_ (new-thing)]))
  ;; is H, the head of a form, a function of the program or a variable?
  (define bound (name-table (names-bound-in (cons 'begin forms))))
  (define (called? h) (hash-ref bound h #f))

  ;; Which are the conses that make streams, and the cdrs of such, is seen when
  ;; all is read: a rest that is a function or a promise; so is what is copied,
  ;; which keep-replaced-vectors does with a list or a table, too.  Then once more.
  ;;[ja] どの cons がストリームを作り、どの cdr がその残りを取るか、また vector-copy が写すのがリストや表でないかは、
  ;;[ja] 全部読んで初めて分かる。分かったら読み直す。
  (let read ()
    (all! forms)
    (define found
      (for*/list ([(e _) seen]
		  [what (in-value
			 (match e
			   [(or (list 'cons _ _) (list 'cdr _)) #:when (hash-ref streams e #f) #f]
			   [(list 'cons _ d) (or (marked? (thing-at d) 'promise) (pair? (thing-functions (top (thing-at d)))))]
			   [(list 'cdr l) (marked? (thing-at l) 'stream)]
			   [(list 'vector-copy v) #:when (not (hash-ref copied-kinds e #f)) (findf (lambda (kind) (marked? (thing-at v) kind)) '(list table))]
			   [_ #f]))]
		  #:when what)
	(cons e what)))
    (unless (null? found)
      (for ([e+what found]) (hash-set! (if (memq (cdr e+what) '(list table)) copied-kinds streams) (car e+what) (cdr e+what)))
      (for ([h (list variables seen functions owners loops given)]) (hash-clear! h))
      (set! read-in '())
      (set! copies '())
      (read)))
  (for ([(e _) streams])		; the rest is a stream of the same elements
    (define t (thing-at e))
    (when (marked? t 'stream) (join! t ((if (marked? (value-of t) 'promise) content-of value-of) (value-of t)))))
  ;; no loops; as they stand in the program: a table's order is another one in each run
  (define program-functions (remove-duplicates (filter (lambda (f) (not (hash-ref loops f #f))) (reverse read-in)) eq?))
  (define (vector? e) (marked? (thing-at e) 'vector 'table))
  (define (functions-of e)		; those that E may be
    (match e
      [(? symbol?) #:when (not (called? e)) '()]
      [(or (? symbol?) (? pair?)) (filter (lambda (f) (not (hash-ref loops f #f))) (thing-functions (top (thing-at e))))]
      [_ '()]))
  (define (params-of f) (car (hash-ref functions f)))
  (define (body-of f) (cdr (hash-ref functions f)))
  ;; the calls that E itself makes, (function . arguments) ..; an element
  ;; that a builtin hands on is spelled as a program would
  (define (calls e)
    (define (of h args) (for/list ([f (functions-of h)] #:when (= (length (params-of f)) (length args))) (cons f args)))
    (match e
      [(list* (or 'map 'for-each) f ls) (of f (map (lambda (l) `(car ,l)) ls))]
      [(list* (or 'vector-map 'vector-for-each) f vs) (of f (map (lambda (v) `(vector-ref ,v #f)) vs))]
      [(list 'force p) (append-map (lambda (f) (of f '())) (thing-makers (top (thing-at p))))]
      [(list 'dynamic-wind a b c) (append (of a '()) (of b '()) (of c '()))]
      [(cons h (? list? args)) (of h args)]
      [_ '()]))
  (define (own-forms see!)		; (SEE! e f) for every expression E, in the body of the function F or at the top, #f
    (walk-own forms (lambda (e) (see! e #f)))
    (for ([f program-functions]) (walk-own (body-of f) (lambda (e) (see! e f)))))
  (define parameters (make-hasheq))	; a parameter, no loop's -> its function
  (for* ([f program-functions] [p (params-of f)]) (hash-set! parameters p f) (hash-set! owners p f))
  (define around (make-hasheq))		; a function -> the one that it is defined in
  (own-forms (lambda (e f) (match e [(list* 'lambda _) (hash-set! around e f)] [(list* 'define (cons g _) _) (hash-set! around g f)] [_ (void)])))
  (define (visible? r f)		; is R a parameter of F, or of a function around it?
    (define g (hash-ref parameters r #f))
    (and g (let up ([f f]) (and f (or (eq? f g) (up (hash-ref around f #f)))))))
  (define sites (make-hasheq))		; a function -> (a call of it . the function that is in) ..
  (own-forms (lambda (e f) (for ([c (calls e)]) (hash-update! sites (car c) (lambda (l) (cons (cons e f) l)) '()))))
  (define (parameter? r) (and (hash-ref parameters r #f) #t))
  (define ((seen-in f) r) (visible? r f))
  (define ((own-of f) r) (eq? (hash-ref parameters r #f) f))
  (define handed (make-hasheq))		; ... of a lambda expression that a builtin gives the elements of a list or an array -> #t
  (own-forms
   (lambda (e f)
     (match e
       [(list 'define (? symbol? x) _) (hash-set! owners x f)]
       [(list* (or 'map 'for-each 'vector-map 'vector-for-each) (list* 'lambda (? list? ps) _) _) (for ([p ps]) (hash-set! handed p #t))]
       [(or (list* 'let (? symbol?) (list (list* xs _) ...) _) (list* (or 'let 'let* 'letrec 'letrec* 'do) (list (list* xs _) ...) _))
	(for ([x xs]) (hash-set! owners x f))]
       [_ (void)])
     (match e				; a loop's variables have the next values, too
       [(cons (? symbol? h) (? list? args)) #:when (hash-ref loops h #f) (for ([p (params-of h)] [a args]) (give! p a))]
       [_ (void)])
     (for* ([c (calls e)] [(p a) (in-parallel (params-of (car c)) (cdr c))]) (give! p a))))
  (define (from x) (hash-ref given x '()))
  ;; the variables of a do and its first values, (xs . vs), and those with a step
  (define (first-and-steps xs vss)
    (define (those n) (for/lists (ys vs #:result (cons ys vs)) ([x xs] [l vss] #:when (> (length l) n)) (values x (list-ref l n))))
    (values (those 0) (those 1)))
  (define (in-turn xs vs body see!)	; each of XS given one of VS, before the values after it are worked out
    (for ([x xs] [v vs] [k (in-naturals 1)]) (see! x v (append (drop vs k) body) #f)))
  ;; what E, itself, gives names: (SEE! x v scope g), the forms SCOPE of the
  ;; function G, that E is in if it is #f, see X or may be evaluated after that
  (define (bindings e see!)
    (match e
      [(or (list 'define (? symbol? x) v) (list 'set! (? symbol? x) v)) (see! x v '() #f)]
      [(or (list* 'let (? symbol?) (list (list xs vs) ...) body) (list* (or 'let 'let* 'letrec 'letrec*) (list (list xs vs) ...) body))
       (in-turn xs vs body see!)]
      [(list* 'do (list (list* xs vss) ...) test body)
       (define-values (firsts steps) (first-and-steps xs vss))
       (define round (append (cons test body) (cdr steps)))
       (in-turn (car firsts) (cdr firsts) round see!)
       (in-turn (car steps) (cdr steps) round see!)]
      [(cons (? symbol? h) (? list? args)) #:when (hash-ref loops h #f)
       (in-turn (params-of h) args (body-of h) see!)]
      [_ (void)])
    (for* ([c (calls e)] [(p a) (in-parallel (params-of (car c)) (cdr c))]) (see! p a (body-of (car c)) (car c))))

  ;;;; ---------------- the holders ----------------
  ;; A holder is a table, list or promise that has vectors, or tables, in it,
  ;; a promise of a list, or a function whose value is a vector or a table:
  ;; said by the symbol of its thing.
  (define holders (make-hasheq))	; thing -> symbol
  (define kinds (make-hasheq))		; symbol -> thing
  (define with-rows (make-hasheq))	; the arrays among them, things
  (define (holder-of t kind)
    (define c (top t))
    (define inside (if (eq? kind 'function) (thing-value c) (thing-content c)))
    (and inside (or (marked? inside 'vector 'table) (and (eq? kind 'promise) (marked? inside 'list) (not (marked? inside 'stream))))
	 (case kind
	   [(function) #t]
	   [(vector) (hash-ref with-rows c #f)]
	   [else (and (marked? c kind) (not (marked? c 'vector)))])
	 (hash-ref! holders c (lambda () (let ([s (scope-mark 'holder)]) (hash-set! kinds s c) s)))))
  (let settle ([as (map thing-at arrays)])
    (for ([a as]) (hash-set! with-rows (top a) #t))
    (define (in? a) (hash-ref with-rows (top a) #f))
    (define more (append (for/list ([c copies] #:when (and (in? (car c)) (not (in? (cdr c))))) (cdr c))
			 (for/list ([c copies] #:when (and (in? (cdr c)) (not (in? (car c))))) (car c))))
    (unless (null? more) (settle more)))
  ;; the holder that E, itself, has its value from; #f where it has it from none
  (define (fetched e)
    (match e
      [(list* (or 'hash-ref 'memo-call) h _) (holder-of (thing-at h) 'table)]
      [(list* (or 'car 'list-ref) l _) (holder-of (thing-at l) 'list)]
      [(list 'force p) (holder-of (thing-at p) 'promise)]
      [(list 'vector-ref a _) (holder-of (thing-at a) 'vector)]
      [(cons h (? list?)) #:when (and (or (pair? h) (called? h)) (pair? (functions-of h))) (holder-of (thing-at h) 'function)]
      [_ #f]))
  (define (function-holder? c) (pair? (thing-functions (top (hash-ref kinds c)))))
  (define rows (make-hasheq))
  (define (some-row a d [ref 'vector-ref]) ; an expression for a vector D below A
    (if (zero? d) a (some-row (hash-ref! rows a (lambda () `(,ref ,a #f))) (- d 1))))
  ;; what E, itself, puts where: (holder . value) ..
  (define (put-by e)
    (define (into t kind . vs) (let ([c (holder-of t kind)]) (if c (map (lambda (v) (cons c v)) vs) '())))
    (define (values-of f) (map (lambda (f) (last (body-of f))) (functions-of f)))
    (match e
      [(list 'hash-set! h k v) (into (thing-at h) 'table v)]
      [(list* 'memo-call h v _) (into (thing-at h) 'table v)]
      [(list* 'list xs) (apply into (thing-at e) 'list xs)]
      [(list 'make-list n x) (into (thing-at e) 'list x)]
      [(list 'cons a d) (into (thing-at e) 'list a)]
      [(list 'make-promise f) (apply into (thing-at e) 'promise (values-of f))]
      [(list* 'map f _) (apply into (thing-at e) 'list (values-of f))]
      [(or (list 'vector-set! a _ v) (list 'vector-fill! a v)) (into (thing-at a) 'vector v)]
      [(list 'make-vector _ v) (into (thing-at e) 'vector v)]
      [(list* 'vector vs) (apply into (thing-at e) 'vector vs)]
      [(list 'vector-copy a)
       (define kind (hash-ref copied-kinds e 'vector))
       (into (thing-at e) kind (some-row a 1 (case kind [(vector) 'vector-ref] [(list) 'list-ref] [(table) 'hash-ref])))]
      [(list* 'vector-map f _) (apply into (thing-at e) 'vector (values-of f))]
      [_ '()]))
  (define contents (make-hasheq))	; a holder -> the values put into it
  (define after-it (make-hasheq))	; an expression -> what may be evaluated after it
  (walk-in-order (list (cons 'begin forms)) (lambda (e after) (when (pair? e) (hash-update! after-it e (lambda (l) (append after l)) '()))))
  (define inside-of (make-hasheq))	; ... -> the one it is a part of
  (own-forms (lambda (e f) (map-subexprs (lambda (x) (when (pair? x) (hash-set! inside-of x e)) x) e)))
  ;; what a form around E does itself, when its parts are worked out
  (struct act (form))
  (define acts (make-hasheq))		; the expression -> the one act of it
  (define (act-of e) (hash-ref! acts e (lambda () (act e))))
  (define (acts-around e)
    (let up ([p (hash-ref inside-of e #f)])
      (cond [(or (not p) (function-form? p)) '()]
	    [(or (pair? (targets p)) (pair? (calls p))) (cons (act-of p) (up (hash-ref inside-of p #f)))]
	    [else (up (hash-ref inside-of p #f))])))
  (own-forms (lambda (e f) (for ([p (put-by e)]) (hash-update! contents (car p) (lambda (l) (cons (cdr p) l)) '()))))

  (define assigned (name-table (assigned-names forms)))
  (define again (name-table (assigned-names forms)))	; the variables that set! gives another value, and loops' that are as good as that
  (define past (make-hasheq))		; a variable -> those bound so whose vector it goes on with when they are given another one
  (define boxed (make-hasheq))		; a variable or a holder with a box -> #t
  (define gives (make-hasheq))		; a function whose value is a box -> #t

  ;;;; ---------------- where a vector may be ----------------
  ;; An array of vectors that an expression makes, or a call gives, has no
  ;; name yet: (vector-ref (vector a b) i).  A symbol of its own stands for it.
  ;;[ja] 式がその場で作る、または呼び出しが返す、ベクタの配列。まだ名前が無いので、式ごとの記号で表す。
  (define made-arrays (make-hasheq))	; the expression -> the symbol
  (own-forms
   (lambda (e f)
     (match e
       [(or (list* (or 'vector 'make-vector 'vector-copy 'vector-map) _) (cons (or (? symbol?) (? pair?)) (? list?)))
	#:when (and (or (memq (car e) '(vector make-vector vector-copy vector-map)) (pair? (calls e)))
		    (marked? (thing-at e) 'vector) (marked? (content-of (thing-at e)) 'vector 'table) (not (holder-of (thing-at e) 'vector)))
	(define r (scope-mark 'array))
	(hash-set! made-arrays e r)
	(hash-set! owners r f)]
       [_ (void)])))
  (define (in-place-of t p a) (match t [(== p eq?) a] [(list 'vector-ref x i) (list 'vector-ref (in-place-of x p a) i)] [_ t]))
  (define (in-the-call t c)		; T, in the function called by C, in the words of the call
    (define p (vref-root t))
    (cond [(and (symbol? p) (index-of (params-of (car c)) p eq?)) => (lambda (i) (in-place-of t p (list-ref (cdr c) i)))] [else t]))
  ;; The vector of E may be there: (ROOT . DEPTH) .., ROOT a variable, a
  ;; holder or an array without a name, DEPTH how many vector-refs below it.
  ;; The variables BUT-AT are no places, only what they are given.  Those of
  ;; a parameter go on to the arguments, unless they end there, ENDS?: see
  ;; parameter?, seen-in and own-of.
  ;; SAME?: of those only where C++ has the very vector,
  ;; no copy, by the boxes there are (this once they are known); the value
  ;; of a call is then also where its parameter is, in-call.
  ;; BUT: not by this step, (X . V), what the variable or holder X is given,
  ;; or a form that puts something into an array.
  (define (places e #:but-at [but-at '()] #:ends [ends? (lambda (r) #f)] #:steps [steps +inf.0] #:same? [same? #f] #:but [but #f])
    (define out (make-hash))
    (define seen (if (null? but-at) out (make-hash)))
    (define (but? r v) (and but (eq? (car but) r) (eq? (cdr but) v)))
    (define (at! r d k)
      (unless (or (> d 4) (hash-ref seen (cons r d) #f))
	(hash-set! seen (cons r d) #t)
	(unless (memq r but-at) (hash-set! out (cons r d) #t))
	(when (and (positive? k) (symbol? r))
	  (unless (ends? r)
	    (for ([v (append (from r) (hash-ref contents r '()))] #:unless (but? r v)) (add v d (- k 1) '() r)))
	  (unless same? (add-rows r d k)))))
    (define (add-rows r d k)
      (for ([s (hash-ref row-stores r '())] #:when (and (<= (car s) d) (not (eq? (caddr s) but)))) (add (cadr s) (- d (car s)) (- k 1) '())))
    ;; TO: the variable or the holder that has E's value, or 'box; MADE?: E's
    ;; value is an array made by each call, of which only the rows are elsewhere
    (define (add e d k inside [to #f] #:made? [made? #f])
      (for ([t (value-tails (list e))] #:unless (and same? to (not (shares? to t))))
	(cond [(and (not made?) (hash-ref made-arrays t #f)) => (lambda (r) (at! r d k))])
	(match t
	  [(? symbol?) (at! t d k)]
	  [(list 'vector-ref a _) #:when (not (fetched t)) (add a (+ d 1) k inside)]
	  [(or (list 'make-vector _ xs ...) (list 'vector xs ...))	; what the elements are, in Scheme
	   (unless (or same? (zero? d) (zero? k) (eq? t but)) (for ([x xs] #:when (or (symbol? x) (pair? x))) (add x (- d 1) k inside)))]
	  [(list 'vector-copy a) (unless (or same? (zero? d) (zero? k) (eq? t but)) (add a d k inside))]
	  [(list* 'vector-map _)
	   (unless (or same? (zero? d) (zero? k) (eq? t but))
	     (for* ([c (calls t)] #:unless (memq (car c) inside) [u (value-tails (body-of (car c)))] #:when u)
	       (add (in-the-call u c) (- d 1) k (cons (car c) inside) #:made? #t)))]
	  [(? pair?)
	   (define c (fetched t))
	   (when c (at! c d k))
	   (match t [(list* 'hash-ref _ _ (list other)) (add other d k inside (and to 'box))] [_ (void)])
	   (when (and c (function-holder? c) (or (not same?) (box? t)))
	     (define t0 t)
	     (for ([call (calls t)] #:unless (memq (car call) inside))
	       (define f (car call))
	       (for ([t (value-tails (body-of f))] #:unless (and same? (not (shares? 'box t))))
		 (cond [(and (symbol? t) (index-of (params-of f) t eq?))
			=> (lambda (i)
			     (define a (list-ref (cdr call) i))
			     (unless (but? t a)
			       (hash-set! out (cons (in-call t0 t) d) #t)
			       (add a d k inside (and same? t))))] ; (the argument is the caller's: (f (f x)) is no recursion)
		       [(and (symbol? t) (own-vector? t f) (or same? (not (hash-ref in-rows t #f))))
			(unless (or same? (zero? d) (zero? k))
			  (for ([v (from t)]) (add v d k (cons f inside) #:made? #t))
			  (add-rows t d k))]
		       [(or (symbol? t) (pair? t)) (add t d k (cons f inside) #:made? #t)]))))]
	  [_ (void)])))
    (add e 0 steps '())
    (hash-keys out))
  (define calls-of (make-hasheq))
  (define (in-call e p)			; the vector that the parameter P has by the call E
    (hash-ref! (hash-ref! calls-of e make-hasheq) p (lambda () (scope-mark p))))
  (define (shares? x t)
    (cond [(not t) #f]
	  [(or (eq? x 'box) (hash-ref boxed x #f)) (box? t)]
	  [(or (hash-ref kinds x #f) (hash-ref again x #f) (memq t (hash-ref past x '()))) #f]
	  [else (or (symbol? t) (and (pair? t) (eq? (car t) 'vector-ref) (not (fetched t))) (and (hash-ref parameters x #f) #t))]))
  ;; X, a local of F that is F's value: made there each time and put nowhere
  (define put-away (make-hasheq))
  (define (own-vector? x f)
    (and (eq? (hash-ref owners x #f) f) (not (hash-ref parameters x #f)) (not (hash-ref put-away x #f))
	 (pair? (from x)) (andmap (lambda (v) (andmap fresh-vector? (value-tails (list v)))) (from x))))
  ;; what vector-set! and vector-fill! put below a variable or a holder: a
  ;; name -> (depth value form) ..
  (define row-stores (make-hasheq))
  (define in-rows (make-hasheq))	; a variable whose vector is an element of an array -> #t
  (define (rows! v) (for ([t (value-tails (list v))]) (when (symbol? t) (hash-set! in-rows t #t))))
  (define puts '())			; (array value form) ..
  (own-forms
   (lambda (e f)
     (match e
       [(or (list 'vector-set! a _ v) (list 'vector-fill! a v)) #:when (vector? v) (rows! v) (set! puts (cons (list a v e) puts))]
       [(or (list 'make-vector _ vs ...) (list 'vector vs ...)) (for ([v vs] #:when (and (symbol? v) (vector? v))) (rows! v))]
       [_ (void)])))
  ;; The tables are filled round by round, by what the last round has left: a row
  ;; of an array may be what another one was given.  A table that is read while it
  ;; is filled depends on the order in which it is, another one in each run.
  ;;[ja] 表は 1 周ずつ、前の周の終わりの中身だけを見て埋める。ある配列の行が、別の配列に入れた行のこともある。
  ;;[ja] 埋めながら同じ表を読むと、埋める順番(実行ごとに変わる)で結果が変わる。
  (let settle ([had 0])
    (define found (for*/list ([put puts] [p (places (car put))]) (list* (car p) (+ 1 (cdr p)) (cdr put))))
    (hash-clear! row-stores)
    (for ([s found]) (hash-update! row-stores (car s) (lambda (l) (cons (cdr s) l)) '()))
    (when (> (length found) had) (settle (length found))))
  (for ([x names]) (hash-set! put-away x #t))	; in a closure's box
  (let settle ()				; (what is put away is a place of its own from then on)
    (define found (for*/list ([vs (hash-values contents)] [v vs] [p (places v)] #:unless (hash-ref put-away (car p) #f)) (car p)))
    (for ([x found]) (hash-set! put-away x #t))
    (when (pair? found) (settle)))

  ;;;; ---------------- what is written ----------------
  (define written (make-hasheq))	; a parameter through which a function writes -> how many vector-refs below it
  ;; LOOK, places for one, of E and of what it has in it: an array's rows, and
  ;; what comes out of a table, a list or a promise
  (define elements (make-hasheq))
  (define (below-too look e)
    (let inside ([e e] [k 3])
      (append (look e) (if (zero? k) '() (append-map (lambda (x) (inside x (- k 1))) (elements-of e))))))
  (define (elements-of e)
    (define t (thing-at e))
    (if (and (marked? t 'vector 'table 'list 'promise) (marked? (content-of t) 'vector 'table 'list 'promise))
	(hash-ref! elements e
		   (lambda ()
		     (append (if (marked? t 'vector) (list (some-row e 1)) '())
			     (for/list ([kind '(table list promise)] [x `((hash-ref ,e #f) (car ,e) (force ,e))] #:when (marked? t kind)) x))))
	'()))
  ;; (eq? a b) and eqv? ask whether two vectors are one.  Two that may be
  ;; have to be one in C++ as well where they are in Scheme, as if one were
  ;; written there and the other one read: the two sides, or #f.
  ;;[ja] (eq? a b) は 1 つのベクタかどうかを尋ねる。そうなりうる 2 つは、C++ でも 1 つでなければ
  ;;[ja] ならない。一方に書いて他方を読むのと同じに扱う。その両辺か #f。
  (define (compared e)
    (match e
      [(list (or 'eq? 'eqv?) a b) #:when (and (vector? a) (vector? b) (common-place? (places a) (places b))) (list a b)]
      [_ #f]))
  (define (common-place? ps qs) (for/or ([p ps]) (and (member p qs) #t)))
  (define (targets e)			; the expressions whose vectors E, itself, writes
    (match e
      [(app compared (? pair? sides)) sides]
      [(list* (or 'vector-set! 'vector-fill! 'hash-set!) p _) (list p)]
      [(cons (? symbol? h) (? list? args)) #:when (and (not (called? h)) (binding-op? h))
       (filter-map (lambda (i) (and (< i (length args)) (list-ref args i))) (binding-op-mutates h))]
      [_ (for*/list ([c (calls e)] [(p a) (in-parallel (params-of (car c)) (cdr c))] [d (hash-ref written p '())]) (some-row a d))]))
  (let settle ()
    (define more? #f)
    (own-forms
     (lambda (e f)
       (for* ([t (targets e)] [p (places t #:ends (seen-in f))] #:when (visible? (car p) f))
	 (define ds (hash-ref written (car p) '()))
	 (unless (memv (cdr p) ds)
	   (hash-set! written (car p) (cons (cdr p) ds))
	   (set! more? #t)))))
    (when more? (settle)))

  ;; the holders whose vectors are written in them, or while they have one
  (define shared (make-hasheq))
  (define (of-lists? c)			; a promise of a list: nobody writes that
    (not (or (function-holder? c) (marked? (thing-content (top (hash-ref kinds c))) 'vector 'table))))
  (define (shared! c) (unless (of-lists? c) (hash-set! shared c #t)))
  (define writes '())			; (function . target) of the whole program
  (own-forms (lambda (e f) (for ([t (targets e)]) (set! writes (cons (cons f t) writes)))))
  (for* ([w writes] [p (places (cdr w))]) (when (hash-ref kinds (car p) #f) (shared! (car p))))
  (for ([a (hash-keys with-rows)]) (shared! (holder-of a 'vector)))
  (define (meet? ps qs)			; is something written at one of PS seen at one of QS?
    (for*/or ([p ps] [q qs])
      (and (eq? (car p) (car q)) (>= (cdr p) (cdr q)) (not (and (hash-ref kinds (car p) #f) (function-holder? (car p)))))))
  ;; is V's vector written in what comes after?  A name that is bound anew
  ;; there has another one then.
  (define (written-in? v after)
    (define (look e stop)
      (cond [(act? e) (let ([at (below-too places v)]) (for/or ([t (targets (act-form e))]) (meet? (places t) at)))]
	    [(or (not (pair? e)) (eq? (car e) 'quote) (function-form? e)) #f]
	    [else
	     (define now (append (filter (lambda (x) (not (memq x stop))) (rebound e)) stop))
	     (define at (below-too (lambda (x) (places x #:but-at now)) v))
	     (and (pair? at)
		  (or (for/or ([t (targets e)]) (meet? (places t #:but-at now) at))
		      (let/ec return (map-subexprs (lambda (x) (when (look x now) (return #t)) x) e) #f)))]))
    (ormap (lambda (e) (look e '())) after))
  (define (rebound e)
    (match e
      [(or (list* 'let (? symbol?) (list (list* xs _) ...) _) (list* (or 'let 'let* 'letrec 'letrec* 'do) (list (list* xs _) ...) _)) xs]
      [(list 'define (? symbol? x) _) (list x)]
      [_ '()]))
  ;; ... or by another function that has it, whenever that is called
  (define (written-elsewhere? v f)	; V in the function F
    (define at (below-too (lambda (x) (places x #:ends (seen-in f))) v))
    (for/or ([w writes])
      (meet? (filter (lambda (p) (not (eq? (hash-ref owners (car p) #f) (car w)))) (places (cdr w) #:ends (seen-in (car w)))) at)))
  ;; what is put into a holder, at E; a parameter by each call.  What F has
  ;; from elsewhere, a holder or a variable, is written by those who call F, too:
  ;; (define (first-of l) (list (car l))), (first-of (list v)), and then v
  ;;[ja] 式 E で入れ物に入るもの。仮引数なら、呼び出しごとに調べる。F が別の入れ物や外の変数から取ってきたもの
  ;;[ja] なら、F を呼ぶ側が、呼んだ後で書くこともある。
  (define asked (make-hasheq))		; E -> (C . V) .., a table; the same words in another branch are another E,
  (define (asked? c v e)		; but V may be made anew each time: (car l), what map hands on
    (define of-e (hash-ref! asked e make-hash))
    (begin0 (hash-ref of-e (cons c v) #f) (hash-set! of-e (cons c v) #t)))
  (define (put! c v e f [by '()])	; BY: the call that does it, E, the rest of which comes after it
    (unless (or (hash-ref shared c #f) (asked? c v e))
      (when (or (written-in? v (append by (hash-ref after-it e '()) (acts-around e))) (written-elsewhere? v f)) (shared! c))
      (define at (places v #:ends (seen-in f)))
      (when (and f (ormap (lambda (p) (not (eq? (hash-ref owners (car p) #f) f))) at))
	(for ([s (hash-ref sites f '())]) (put! c v (car s) (cdr s) (list (act-of (car s))))))
      (for ([p at] #:when (parameter? (car p)))
	(define g (hash-ref parameters (car p)))
	(for* ([s (hash-ref sites g '())] [call (calls (car s))] #:when (eq? (car call) g))
	  (put! c (some-row (list-ref (cdr call) (index-of (params-of g) (car p) eq?)) (cdr p)) (car s) (cdr s) (list (act-of (car s))))))))
  (own-forms (lambda (e f) (for ([p (put-by e)]) (put! (car p) (cdr p) e f))))
  ;; ... and a vector from outside that is a function's value, also by a name
  ;; of the function's: its caller has it under a name, or puts it somewhere,
  ;; and it is written meanwhile
  (define (from-outside f)
    (define (outside? x) (and (symbol? x) (called? x) (not (eq? (hash-ref owners x #f) f)) (marked? (thing-at x) 'vector 'table)))
    (remove-duplicates
     (for*/list ([t (value-tails (body-of f))] #:when t [p (places t #:ends (seen-in f))] #:when (and (zero? (cdr p)) (outside? (car p)))) (car p))))
  (define (used-there? e)		; E's value is indexed or measured where it stands
    (match (hash-ref inside-of e #f)
      [(list* (or 'vector-ref 'vector-length 'vector-copy 'vector-set! 'vector-fill! 'hash-ref 'hash-set! 'hash-has-key? 'hash-count) (== e eq?) _) #t]
      [_ #f]))
  (own-forms
   (lambda (e f)
     (define c (and (pair? e) (not (used-there? e)) (fetched e)))
     (when (and c (function-holder? c))
       (for* ([call (calls e)] [v (from-outside (car call))]) (put! c v e f)))))

  ;;;; ---------------- what has a box ----------------
  ;; the variables and holders whose very vector E's value may be
  (define (direct e) (filter-map (lambda (p) (and (zero? (cdr p)) (car p))) (places e #:steps 0)))
  ;; the variables, those of what is called too, whose very vector the value
  ;; of the call T is: with a box, they give that
  (define (given-by t [inside '()])
    (match t
      [(cons h (? list?)) #:when (or (pair? h) (called? h))
       (for*/list ([c (calls t)] #:unless (memq (car c) inside)
		   [t (value-tails (body-of (car c)))]
		   [x (if (symbol? t) (if (own-vector? t (car c)) '() (list t)) (given-by t (cons (car c) inside)))])
	 x)]
      [_ '()]))
  (define takers (make-hasheq))		; ... -> the variables that are given it, no parameters of what is called by name
  (for* ([(x vs) given] #:unless (and (hash-ref parameters x #f) (not (hash-ref handed x #f))) [v vs] [r (direct v)])
    (hash-update! takers r (lambda (l) (cons x l)) '()))
  (define symbols (flatten-symbols forms))
  (define heads (make-hasheq))
  (own-forms (lambda (e f) (match e [(cons (? symbol? h) (? list?)) (hash-update! heads h add1 0)] [_ (void)])))
  (define lambda-names (make-hasheq))	; a lambda expression that is all that a variable is given -> that
  (for ([(x vs) given])
    (match vs [(list (and v (list* 'lambda _))) #:when (not (or (hash-ref again x #f) (hash-ref parameters x #f))) (hash-set! lambda-names v x)] [_ (void)]))
  (define (only-called? f)
    (define x (if (symbol? f) f (hash-ref lambda-names f #f)))
    (and x (= (count (lambda (s) (eq? s x)) symbols) (+ 1 (hash-ref heads x 0)))))
  (define (box-for? r)			; may the variable R have one?
    (define f (hash-ref parameters r #f))
    (cond [(not f) #t]
	  [(hash-ref handed r #f) (andmap (lambda (v) (let ([c (fetched v)]) (and c (hash-ref boxed c #f)))) (from r))]
	  [else (and (only-called? f) (pair? (from r)))]))
  ;; What may have none yet is asked again when others have got theirs: a parameter
  ;; that is given what a list has gets one where the list has boxes, whichever of
  ;; the two comes first here.
  ;;[ja] まだ箱を持てないと分かったものは、ほかに箱が付いた後で、もう一度調べる。リストの要素を受け取る仮引数は、リストの
  ;;[ja] 中が箱なら箱になる。表をたどる順番は実行ごとに変わるので、どちらを先に調べても同じ結果になるようにする。
  (define refused (make-hasheq))
  (define (box! r)
    (cond
      [(hash-ref boxed r #f) (void)]
      [(cond [(hash-ref kinds r #f) (or (function-holder? r) (not (hash-ref shared r #f)))]
	     [else (not (box-for? r))])
       (hash-set! refused r #t)]
      [else
       (hash-set! boxed r #t)
       (hash-remove! refused r)
       (for ([v (append (from r) (hash-ref contents r '()))])
	 (for-each box! (direct v))
	 (for* ([t (value-tails (list v))] [x (given-by t)]) (box! x)))
       (for-each box! (hash-ref takers r '()))]))
  (define (box-refused!)
    (define had (hash-count boxed))
    (for-each box! (hash-keys refused))
    (when (> (hash-count boxed) had) (box-refused!)))
  ;; the expressions V's value comes from, each where it stands; a number, a string or #t is no vector
  (define (tails-of v)
    (append-map (lambda (t) (match t [`(hash-ref ,h ,k ,d) (cons t (tails-of d))] [(or (? symbol?) (? pair?)) (list t)] [_ '()])) (value-tails (list v))))
  (define (box? t)
    (cond [(symbol? t) (hash-ref boxed t #f)]
	  [(not (pair? t)) #f]
	  [(memq (car t) '(map for-each vector-map vector-for-each)) #f] ; what is called gives an element
	  [(ormap (lambda (c) (hash-ref gives (car c) #f)) (calls t)) #t]
	  [else (let ([c (fetched t)]) (and c (hash-ref boxed c #f)))]))
  (for ([c (append (hash-keys shared) names)]) (box! c))
  (for ([(f d) functions] #:when (let ([c (holder-of (thing-at f) 'function)]) (and c (hash-ref shared c #f)))) (for-each box! (from-outside f)))
  (box-refused!)
  (define (call? e)
    (match e
      [(cons h (? list?)) #:when (or (pair? h) (called? h)) (ormap (lambda (f) (hash-ref gives f #f)) (functions-of h))]
      [_ #f]))
  ;; a lambda expression whose value a builtin takes as it is gives no box
  (define plain (make-hasheq))
  (own-forms
   (lambda (e f)
     (match e
       [(or (list* 'vector-map (? pair? g) _) (list 'dynamic-wind _ (? pair? g) _))
	#:when (not (and (eq? (car e) 'vector-map) (holder-of (thing-at e) 'vector)))
	(hash-set! plain g #t)]
       [_ (void)])))
  (let settle ()
    (define more? #f)
    (define (give-box! f) (unless (or (hash-ref loops f #f) (hash-ref plain f #f) (hash-ref gives f #f)) (hash-set! gives f #t) (set! more? #t)))
    (define had (hash-count boxed))
    (for ([(f d) functions] #:when (ormap box? (tails-of (last (cdr d)))))
      (for-each give-box! (if (symbol? f) (functions-of f) (thing-functions (top (thing-at f))))))
    (own-forms
     (lambda (e f)
       (match e
	 [(list* (or 'make-promise 'map 'vector-map) g _)
	  (define c (match (put-by e) [(cons p _) (car p)] [_ #f]))
	  (when c
	    (when (ormap (lambda (f) (hash-ref gives f #f)) (functions-of g)) (hash-set! shared c #t) (box! c))
	    (when (hash-ref boxed c #f) (for-each give-box! (functions-of g))))]
	 [_ (void)])))
    ;; a name for a box that a function gives has it, too, or it would be gone
    (for ([(x vs) given] #:unless (or (hash-ref boxed x #f) (and (hash-ref parameters x #f) (not (hash-ref handed x #f)))))
      (when (for*/or ([v vs] [t (tails-of v)]) (call? t)) (box! x)))
    (box-refused!)
    (when (or more? (> (hash-count boxed) had)) (settle)))
  ;; Is T a row of what is in a box that no name stays with, one of a holder's
  ;; or a function's, or of a variable that set! gives another box?  A choice
  ;; or a loop has a copy of it.  (A let's name for the row itself is a
  ;; reference: closure-boxes.scm gives the array a name before.)
  (define (behind-box? t)
    (match t
      [(list 'vector-ref a _) (or (and (box? a) (or (pair? a) (hash-ref again a #f))) (behind-box? a))]
      [_ #f]))
  (define (in-cell? t)			; ... of a function's variable that is assigned, and that a closure has
    (define r (and (pair? t) (eq? (car t) 'vector-ref) (vref-root t)))
    (and (symbol? r) (hash-ref owners r #f) (cell? r)))
  (define (fetch? e)
    (match e
      [(list* (or 'hash-ref 'memo-call 'car 'list-ref 'force 'vector-ref) _) (let ([c (fetched e)]) (and c (hash-ref boxed c #f)))]
      [_ #f]))
  (define (put? e) (ormap (lambda (p) (hash-ref boxed (car p) #f)) (put-by e)))
  (define (inside? e)
    (define t (thing-at e))
    (ormap (lambda (kind) (let ([c (holder-of t kind)]) (and c (hash-ref boxed c #f)))) '(list vector)))

  ;; the tables that a call of F may put something into
  (define fills (make-hasheq))
  (define called-in (make-hasheq))	; a function -> those it calls
  (own-forms
   (lambda (e f)
     (when f
       (match e
	 [(list* (or 'hash-set! 'memo-call) _) (for ([p (put-by e)]) (hash-update! fills f (lambda (l) (cons (car p) l)) '()))]
	 [_ (void)])
       (for ([c (calls e)]) (hash-update! called-in f (lambda (l) (if (memq (car c) l) l (cons (car c) l))) '())))))
  (define (reached fs)			; the functions FS and all they call
    (let more ([todo fs] [seen '()])
      (cond [(null? todo) seen]
	    [(memq (car todo) seen) (more (cdr todo) seen)]
	    [else (more (append (hash-ref called-in (car todo) '()) (cdr todo)) (cons (car todo) seen))])))
  (define (replaced? e a)
    (match (vref-root a)
      [(and r (list* 'hash-ref _))
       (define c (fetched r))
       (and c (vector? a)
	    (for/or ([f (reached (map car (calls e)))]) (memq c (hash-ref fills f '())))
	    (cond [(hash-ref boxed c #f) 'box] [(marked? (thing-at a) 'vector) 'vector] [else #f]))]
      [_ #f]))

  ;;;; ---------------- what stays a copy ----------------
  ;; A box is made of a copy where the vector has another name that has no
  ;; box: a row of an array, a parameter of a function that is a value.  So
  ;; is an element of an array that is given a vector from a holder.  That
  ;; is as good until one of the two is written and the other one read.
  ;; what C++ calls when the top level is done: main, or any function that the program does not call
  (define entries
    (for/list ([x forms] #:when (match x [(list* 'define (cons f _) _) (null? (hash-ref sites f '()))] [_ #f])) (caadr x)))
  (define (after e f)			; (form . the function it is in) .., after E in F
    (append (map (lambda (x) (cons x f)) (append (hash-ref after-it e '()) (acts-around e)))
	    (if f '() (append-map (lambda (g) (map (lambda (x) (cons x g)) (body-of g))) entries))))
  ;; ... and after the calls of F, which a builtin calls again, going on through
  ;; its list or its array; one that C++ calls hands its arguments back
  (define (goes-through? e) (match e [(list* (or 'map 'for-each 'vector-map 'vector-for-each) _) #t] [_ #f]))
  (define (later e f)
    (define seen (make-hasheq))
    (let from-there ([e e] [f f])
      (append (after e f)
	      (cond [(or (not f) (hash-ref seen f #f)) '()]
		    [else
		     (hash-set! seen f #t)
		     (append (if (memq f entries) `(((begin ,@(params-of f)) . #f)) '())
			     (append-map (lambda (s)
					   (append (if (goes-through? (car s))
						       (append (map (lambda (x) (cons x f)) (body-of f)) (map (lambda (x) (cons x (cdr s))) (cddar s)))
						       '())
						   (from-there (car s) (cdr s))))
					 (hash-ref sites f '())))]))))
  (define called-by (make-hasheq))
  (define (all-called x)		; the functions that the form X calls, and those that they call
    (hash-ref! called-by x
	       (lambda ()
		 (define fs '())
		 (if (act? x)
		     (set! fs (map car (calls (act-form x))))
		     (walk-own (list x) (lambda (e) (set! fs (append (map car (calls e)) fs)))))
		 (reached (remove-duplicates fs eq?)))))
  (define cells (make-hasheq))
  (define (cell? x)			; ... X, which is assigned, with a closure that has it, too: see assign-convert
    (hash-ref! cells x
	       (lambda ()
		 (and (hash-ref assigned x #f)
		      (for/or ([(f d) functions]) (and (pair? f) (not (eq? (hash-ref owners x #f) f)) (sexp-has? (cdr d) (list x))))))))
  ;; A variable that set! gives another vector has one of its own, a copy of
  ;; what it is given; and so has a name for such a variable that goes on
  ;; with the old vector: in SCOPE, or by a function called there, the
  ;; variable is given another one.  (One that a closure has, too, has a
  ;; cell, assign-convert, and any function that is a value may do that as
  ;; far as the emitter sees.)
  (define (given-another? x scope)
    (for/or ([s scope])
      (or (and (not (act? s)) (memq x (assigned-names s)))
	  (for/or ([g (all-called s)]) (memq x (assigned-names (body-of g))))
	  (and (cell? x) (for/or ([y (flatten-symbols (if (act? s) (act-form s) s))]) (and (called? y) (ormap pair? (functions-of y))))))))
  ;; So has a loop's variable that cannot be a view of what it is given, and
  ;; with it those that it gives its vector to, or has one from: the name
  ;; that it is given, or the row, is given another vector in the loop; or it
  ;; has a vector made at a step, and another variable has the one before.
  ;; (loop-views, scm2cpp-match.scm; variables that only hand on vectors the
  ;; loop makes are as good so.)  Of a table there is no view: a do has a copy of
  ;; each that it gives its variable, DO?.
  (define (hands-on! xs firsts scope [do? #f])
    (define (steps x v) (remq v (from x)))
    (define (named? a) (or (symbol? a) (eq? (car a) 'vector-ref)))
    (define vectors (for/hasheq ([x xs] [v firsts] #:when (vector? x)) (values x (cons (tails-of v) (append-map tails-of (steps x v))))))
    (define (arms x) (append (car (hash-ref vectors x)) (cdr (hash-ref vectors x))))
    (define (linked x) (for/list ([(y _) vectors] #:when (or (memq y (arms x)) (memq x (arms y)))) y))
    (define (view? x)
      (and (not (hash-ref again x #f))
	   (not (and do? (marked? (thing-at x) 'table) (ormap (lambda (s) (not (eq? s x))) (steps x (list-ref firsts (index-of xs x eq?))))))
	   (for/and ([a (arms x)] #:unless (memq a xs))
	     (match a
	       [(? symbol?) (not (given-another? a scope))]
	       [(list 'vector-ref _ _) (or (and (fetched a) #t) (not (or (behind-box? a) (in-cell? a) (given-another? (vref-root a) scope) (replaced-in? a scope))))]
	       [_ #t]))
	   (or (andmap named? (cdr (hash-ref vectors x)))
	       (for/and ([y xs] [v firsts] #:unless (eq? y x)) (not (sexp-has? (steps y v) (list x)))))))
    (define (replaced-in? row scope)
      (let/ec return
	(walk-own scope (lambda (e) (match e
				      [(list* (or 'vector-set! 'vector-fill!) a _) #:when (and (eq? (vref-root a) (vref-root row)) (puts-another? e row)) (return #t)]
				      [_ (void)])))
	#f))
    (let each ([left (filter (lambda (x) (hash-ref vectors x #f)) xs)])
      (when (pair? left)
	(define group (let grow ([g (list (car left))]) (let ([more (filter (lambda (y) (not (memq y g))) (append-map linked g))]) (if (null? more) g (grow (remove-duplicates (append more g) eq?))))))
	(unless (andmap view? group) (for ([x group]) (hash-set! again x #t)))
	(each (filter (lambda (x) (not (memq x group))) left)))))
  (own-forms
   (lambda (e f)
     (match e
       [(list* 'let (? symbol?) (list (list xs vs) ...) body) (hands-on! xs vs body)]
       [(list* 'do (list (list* xs vss) ...) test body) (hands-on! xs (map (lambda (l) (if (pair? l) (car l) #f)) vss) (append (list test) body (append-map (lambda (l) (if (pair? l) (cdr l) '())) vss)) #t)]
       [_ (void)])))
  (define (stands! x v scope)
    (for ([t (tails-of v)] #:when (and (symbol? t) (hash-ref again t #f) (given-another? t scope)))
      (hash-update! past x (lambda (l) (if (memq t l) l (cons t l))) '())))
  (own-forms
   (lambda (e f)
     (bindings e (lambda (x v scope g) (stands! x v (match e [(list* 'define _) (map car (after e f))] [_ scope]))))))
  (define (own? x f) (eq? (hash-ref owners x #f) f))	; a variable of F's, or a parameter: another vector at each call
  ;; the places that each function writes itself, none of its own, where
  ;; LOOK, of an expression and the function it is in, says where a vector may be
  (define (effects-by look)
    (define effects (make-hasheq))
    (for ([w writes] #:when (car w))
      (hash-update! effects (car w)
		    (lambda (l) (append (filter (lambda (p) (not (own? (car p) (car w)))) (look (cdr w) (car w))) l))
		    '()))
    effects)
  (define effects (effects-by (lambda (e f) (places e #:ends (own-of f) #:same? #t))))
  ;; what W binds or makes is another vector there, in the next round of a
  ;; loop: XS without it, by the name that ROOT gives
  (define bound-in (make-hasheq))
  (define (made-in w)
    (let walk ([e w])
      (if (and (pair? e) (list? e)) (append (let ([r (hash-ref made-arrays e #f)]) (if r (list r) '())) (append-map walk e)) '())))
  (define (still w xs [root values])
    (define bound (hash-ref! bound-in w (lambda () (name-table (append (names-bound-in w) (made-in w))))))
    (filter (lambda (x) (not (hash-ref bound (root x) #f))) xs))
  (define (written-by-with look effects)	; the places that an expression, itself, writes, with what it calls
    (define memo (make-hasheq))
    (lambda (e)
      (hash-ref! memo e
		 (lambda ()
		   (append (append-map look (targets e))
			   (append-map (lambda (f) (hash-ref effects f '())) (reached (map car (calls e)))))))))
  (define written-by (written-by-with (lambda (t) (places t #:same? #t)) effects))
  (define names-at (make-hasheq))	; the root of a place -> the variables that have it, or have it in them
  (define (names-of r)
    (when (zero? (hash-count names-at))
      (for ([(x t) variables] #:when (marked? t 'vector 'table 'list 'promise))
	(for ([r (remove-duplicates (map car (below-too (lambda (e) (places e #:same? #t)) x)) eq?)]) (hash-update! names-at r (lambda (l) (cons x l)) '())))
      (for* ([(c t) kinds] [(x u) variables] #:when (eq? (top u) (top t))) (hash-update! names-at c (lambda (l) (if (memq x l) l (cons x l))) '())))
    (hash-ref names-at r '()))
  ;; is a vector at the places PS mentioned after W, by a function called
  ;; there, too, or by what W calls?
  (define (read-after? w f ps [names-of names-of])
    (define names (names-by names-of ps))
    (or (for/or ([x (later w f)]) (mentioned? x names))
	(for/or ([g (reached (map car (calls w)))]) (mentioned-by? g names #t))))
  (define (names-by names-of ps) (append-map (lambda (p) (names-of (car p))) ps))
  (define (mentioned-by? g names its?) (sexp-has? (body-of g) (filter (lambda (x) (or (and its? (hash-ref parameters x #f)) (not (own? x g)))) names)))
  (define (mentioned? x names)		; one of NAMES in X, (form . the function it is in), or by a function called there
    (define its? (act? (car x)))	; (its arguments are parameters there)
    (or (and (not its?) (sexp-has? (car x) (still (car x) names)))
	(for/or ([g (all-called (car x))]) (mentioned-by? g names its?))))
  ;; Is the program done with the vector that C++ has at O when it comes to
  ;; FORMS, for no name of that is used before it is given another one?
  ;; Then what was made of it is no copy any more but the vector itself:
  ;; (let ((t a)) (set! a b) (set! b t)) needs no box.
  ;;[ja] forms に来たとき、C++ で o にあるベクタはもう使われないか(どの名前でも使われない、または使われる前に
  ;;[ja] 別のベクタに替わる)。そうなら、それから作ったものは写しではなく、ベクタそのものと同じ。
  (define (done-with? o forms)
    (let next ([forms forms] [names (append-map (lambda (p) (names-of (car p))) (places o #:same? #t))])
      (match forms
	['() #t]
	[(cons (cons (list 'set! (== o eq?) v) f) more) (and (not (mentioned? (cons v f) names)) (next more (remq* (list o) names)))]
	[(cons x more) (and (not (mentioned? x names)) (next more names))])))
  ;; is something at PS written in one of FORMS, (form . the function it is
  ;; in) .., and a vector at QS read after that?  Or is the one compared with
  ;; the other, LOOK-P and LOOK-Q saying where the two sides may be; that
  ;; loses no write, see lost-only.
  (define lost-only (make-parameter #f))
  (define (as-in-cxx t) (places t #:same? #t))
  (define (apart? forms ps qs [written-by written-by] [names-of names-of] [look-p as-in-cxx] [look-q as-in-cxx])
    (define (told-apart? w at)
      (match (compared w)
	[(list a b) #:when (not (lost-only))
	 (or (and (common-place? (look-p a) at) (common-place? (look-q b) qs)) (and (common-place? (look-p b) at) (common-place? (look-q a) qs)))]
	[_ #f]))
    (for/or ([x forms])
      (define (by? w at)
	(or (told-apart? w at)
	    (and (not (compared w)) (meet? (written-by w) at)
		 (or (read-after? w (cdr x) qs names-of)
		     (and (goes-through? w) (mentioned? (cons (cddr w) (cdr x)) (names-by names-of qs))))))) ; (vector-map f v) reads V on after each call
      (match (car x)
	[(act w) (by? w ps)]
	[(? pair? w) (let/ec return (as-evaluated w ps (lambda (w here) (when (by? w here) (return #t)))) #f)]
	[_ #f])))
  ;; (SEE! e left) for the expressions of W, in the order in which they are
  ;; evaluated: what is left of the places PS there.  A name that W binds, or an
  ;; array that it makes, is another one from there on, in the next round of
  ;; a loop.  -> what is left after W, by one of its branches at least
  (define (as-evaluated w ps see!)
    (define (without bs ps) (filter (lambda (p) (not (assq (car p) bs))) ps))
    (define (each es ps) (for/fold ([ps ps]) ([e es]) (at e ps)))
    (define (either . pss) (remove-duplicates (apply append pss)))
    (define (parts b) (if (pair? b) (cdr b) '()))
    (define (at e ps)
      (cond
	[(or (null? ps) (not (pair? e)) (eq? (car e) 'quote) (function-form? e)) ps]
	[else
	 (see! e ps)
	 (define made (hash-ref made-arrays e #f))
	 (define left
	   (match e
	     [(or (list* 'let (? symbol?) (list bs ...) body) (list* (or 'let 'let* 'letrec 'letrec*) (list bs ...) body))
	      (each body (without bs (each (append-map parts bs) ps)))]
	     [(list* 'do (list bs ...) (list test ...) body)
	      (each (append test body (append-map (lambda (b) (if (pair? (parts b)) (cddr b) '())) bs))
		    (without bs (each (filter-map (lambda (b) (and (pair? (parts b)) (cadr b))) bs) ps)))]
	     [(list 'if c arms ...) (let ([ps (at c ps)]) (apply either (if (null? (cdr arms)) ps '()) (map (lambda (a) (at a ps)) arms)))]
	     [(list* 'cond (list (list cs ...) ...))
	      (let next ([cs cs] [ps ps])
		(if (null? cs) ps (let ([ps (at (caar cs) ps)]) (either (each (cdar cs) ps) (next (cdr cs) ps)))))]
	     [(list es ...) (each es ps)]
	     [_ ps]))
	 (if made (without (list (list made)) left) left)]))
    (at w ps))
  ;; ... after E in F, and in BODY, the function G's, first, either way round
  (define (parted? e f ps qs [body '()] [g f])
    (or (written-first? e f ps qs body g) (written-first? e f qs ps body g)))
  (define (written-first? e f ps qs body g) (apart? (forms-after e f body g) ps qs))
  (define (forms-after e f body g) (append (map (lambda (b) (cons b g)) body) (later e f)))
  ;; the vectors with a name that the value of T, one of a value's tails, is
  ;; a copy of in C++: a variable without a box, a row, what a function
  ;; gives of the sort
  (define (originals t [inside '()])
    (match t
      [(? symbol?) (if (and (vector? t) (not (hash-ref boxed t #f))) (list t) '())]
      [(list 'vector-ref _ _)
       (cond [(or (not (vector? t)) (box? t)) '()]
	     [(given-back-in t inside) => (lambda (r) (for*/list ([c (calls-in r)] [o (originals c inside)]) (in-place-of t r o)))]
	     [else (list t)])]
      [(cons h (? list?)) #:when (or (pair? h) (called? h))
       (for*/list ([c (calls t)] #:unless (memq (car c) inside)
		   [t (value-tails (body-of (car c)))] #:when t
		   [o (let from-there ([t t] [seen '()])	; a name of the function's own is what it was given
			(cond [(or (memq t seen) (box? t)) '()]
			      [(and (symbol? t) (eq? (hash-ref owners t #f) (car c)) (not (hash-ref parameters t #f)))
			       (append-map (lambda (v) (append-map (lambda (u) (from-there u (cons t seen))) (tails-of v))) (from t))]
			      [else (originals t (cons (car c) inside))]))]
		   [x (let ([a (in-the-call o c)]) (if (eq? a o) (list o) (names-in a inside)))])
	 x)]
      [_ '()]))
  (define (names-in v inside)		; ... V being an argument: what stands there, and what that is a copy of
    (append-map (lambda (t) (cons t (remove t (originals t inside)))) (tails-of v)))
  ;; the call that T is, or has a row of, if it gives a copy of what has a
  ;; name; or a choice with such a call
  (define (given-back-in t [inside '()])
    (define r (and (pair? t) (vref-root t)))
    (and (pair? r) (ormap (lambda (c) (pair? (originals c inside))) (calls-in r)) r))
  (define (calls-in r)			; ... what stands in the places of R where a value comes from
    (append-map (lambda (t) (match t [(? symbol?) '()] [(list 'vector-ref a _) (calls-in a)] [_ (list t)])) (tails-of r)))
  (define (at c [d 0]) (list (cons c d)))
  (define (given-to e) (for*/list ([(x l) given] [v l] #:when (memq e (value-tails (list v)))) x))

  ;; What is put into arrays.  In the function F, the expression E, or a call
  ;; there that does it, puts the vector that V gives, one at the places FROM,
  ;; at TO, as element I: a number or an expression; all, the one vector as
  ;; every element; each, another as each.  INNER is the store that the call
  ;; C does, #f for one as it is written.  Everything is in F's words: its own
  ;; variables and those outside, and 'value for what F gives.
  (struct store (e f v i from to c inner))
  (define (as-written s) (if (store-inner s) (as-written (store-inner s)) s))
  (define (below ps) (map (lambda (p) (cons (car p) (+ 1 (cdr p)))) ps))
  (define (shifted ps d) (map (lambda (p) (cons (car p) (+ d (cdr p)))) ps))
  (define (here e) (places e #:ends parameter? #:same? #t))
  (define (valued ps f)			; PS, and where F gives them
    (define ts (if f (value-tails (body-of f)) '()))
    (append ps (for/list ([p ps] #:when (memq (car p) ts)) (cons 'value (cdr p)))))
  (define (where e f)			; the places that have the array E makes
    (define p (hash-ref inside-of e #f))
    (valued
     (append
      (cond [(hash-ref made-arrays e #f) => (lambda (r) (list (cons r 0)))] [else '()])
      (map (lambda (x) (cons x 0)) (given-to e))
      (for*/list ([(c vs) contents] #:when (for/or ([v vs]) (memq e (value-tails (list v))))) (cons c 0))
      (if (and f (memq e (value-tails (body-of f)))) (list (cons 'value 0)) '())
      (match p
	[(or (list 'make-vector _ (== e eq?)) (list* 'vector (? (lambda (vs) (memq e vs))))) (below (where p f))]
	[(or (list 'vector-set! a _ (== e eq?)) (list 'vector-fill! a (== e eq?))) (below (here a))]
	[(? pair?) #:when (and (not (function-form? p)) (memq e (value-tails (list p)))) (where p f)]
	[_ '()]))
     f))
  (define (stores-in e f)		; those that E, itself, is
    (define (made is vs) (let ([to (below (where e f))]) (map (lambda (i v) (list to i v)) is vs)))
    (for*/list ([p (match e
		     [(? (lambda (e) (pair? (put-by e)))) '()]
		     [(list 'vector-set! a i v) (list (list (valued (below (here a)) f) i v))]
		     [(list 'vector-fill! a v) (list (list (valued (below (here a)) f) 'all v))]
		     [(list* 'vector vs) (made (range (length vs)) vs)]
		     [(list 'make-vector n v) (made '(all) (list v))]
		     [(list 'vector-copy a) (made '(each) (list `(vector-ref ,a #f)))]
		     [(list* 'vector-map _) (let ([vs (for*/list ([c (calls e)] [t (value-tails (body-of (car c)))] #:when t) (in-the-call t c))]) (made (map (lambda (_) 'each) vs) vs))]
		     [_ '()])]
		[t (value-tails (list (caddr p)))] #:when (and t (vector? t)))
      (store e f t (cadr p) (here t) (car p) #f #f)))
  (define (given-back e f)		; ... and that have what a function called by E gives
    (match e
      [(list* 'vector-map _) (below (where e f))]
      [(list* (or 'map 'for-each 'vector-for-each) _) '()]	; (in the list, a holder: where)
      [_ (where e f)]))
  (define (in-words c x)		; the expression X of the function that the call C calls, in the words of the call
    (define ps (params-of (car c)))
    (with-names (lambda (y) (let ([i (index-of ps y eq?)]) (and i (list-ref (cdr c) i)))) x))
  (define (by-call s c e f)		; the store S as the call C, E in the function F, does it
    (define (outward ps)
      (append-map (lambda (p)
		    (cond [(eq? (car p) 'value) (shifted (given-back e f) (cdr p))]
			  [(index-of (params-of (car c)) (car p) eq?) => (lambda (i) (shifted (here (list-ref (cdr c) i)) (cdr p)))]
			  [(own? (car p) (car c)) '()]
			  [else (list p)])) ps))
    (store e f (in-words c (store-v s)) (in-words c (store-i s)) (outward (store-from s)) (valued (outward (store-to s)) f) c s))
  (define stores			; a function, or #f -> its stores and those of its calls
    (let ([own (make-hasheq)] [all (make-hasheq)])
      (own-forms (lambda (e f) (for ([s (stores-in e f)]) (hash-update! own f (lambda (l) (cons s l)) '()))))
      (define in-calls (make-hasheq))	; a function -> (expression . call) ..
      (own-forms (lambda (e f) (for ([c (calls e)]) (hash-update! in-calls f (lambda (l) (cons (cons e c) l)) '()))))
      (define (of f seen)
	(or (hash-ref all f #f)
	    (let ([l (append (hash-ref own f '())
			     (for*/list ([ec (hash-ref in-calls f '())] #:unless (memq (cadr ec) seen)
					 [s (of (cadr ec) (cons (cadr ec) seen))]
					 [t (in-value (by-call s (cdr ec) (car ec) f))] #:when (pair? (store-to t)))
			       t))])
	      (when (null? (if (null? seen) '() (cdr seen))) (hash-set! all f l))
	      l)))
      (if (zero? (hash-count own))
	  (hasheq)
	  (for/hasheq ([f (cons #f program-functions)]) (values f (of f (list f)))))))
  (define (stores-given e f)		; what the functions that E calls put into the array that E gives, in the words of the call
    (filter (lambda (s) (and (eq? (store-e s) e) (store-inner s) (assq 'value (store-to (store-inner s))))) (hash-ref stores f '())))
  ;; the places that PS are by the names of the callers as well
  (define (full ps) (remove-duplicates (append ps (append-map (lambda (p) (if (eq? (car p) 'value) '() (shifted (places (car p) #:same? #t) (cdr p)))) ps))))
  (define (common? ps qs) (for/or ([p ps]) (and (not (eq? (car p) 'value)) (member p qs) #t)))
  ;; the loops of its function that E comes again with
  (define (loops-around e)
    (let up ([x e] [acc (match e [(list* (or 'for-each 'vector-for-each 'map 'vector-map) _) (list e)] [_ '()])])
      (define p (hash-ref inside-of x #f))
      (cond [(or (not p) (function-form? p)) acc]
	    [else (up p (match p
			  [(or (list* 'do bs _) (list* 'let (? symbol?) bs _)) #:when (not (for/or ([b bs]) (and (pair? (cdr b)) (eq? (cadr b) x)))) (cons p acc)]
			  [_ acc]))])))
  (define (varying loop)		; a test: may the variable have another value in the next round of LOOP?
    (define bound (name-table (names-bound-in loop)))
    (define set (name-table (assigned-names loop)))
    (lambda (x) (or (hash-ref bound x #f) (hash-ref set x #f))))
  (define (steady? v loop)		; does V give the same vector in each round?
    (define varies? (varying loop))
    (let same? ([t v] [k 20] [seen '()])
      (match t
	[(? symbol?)
	 (cond [(memq t seen) #f]
	       [(varies? t) (for*/or ([v (from t)] [u (value-tails (list v))]) (same? u (- k 1) (cons t seen)))]
	       [else #t])]
	[(list 'vector-ref a i) (and i (same? a (- k 1) seen) (not (ormap varies? (flatten-symbols i))))]
	[(? fresh-vector?) #f]
	[(cons h (? list?)) #:when (positive? k) (ormap (lambda (o) (same? o (- k 1) seen)) (originals t))]
	[_ #f])))
  ;; Does T make a vector each time that it is evaluated?  A function does that
  ;; gives what it has made, under a name of its own or none.
  ;;[ja] 式 t は、計算されるたびに新しいベクタを作るか。関数が自分で作ったものを返す場合も同じ。
  (define (new-each-time? t [inside '()])
    (match t
      [(or (? fresh-vector?) (list* 'vector-map _)) #t]
      [(cons h (? list?)) #:when (or (pair? h) (called? h))
       (define cs (calls t))
       (define (new? u f seen)
	 (cond [(not u) #f]
	       [(memq u seen) #t]
	       [(and (symbol? u) (eq? (hash-ref owners u #f) f) (not (parameter? u)))
		(for*/and ([v (from u)] [w (value-tails (list v))]) (new? w f (cons u seen)))]
	       [else (new-each-time? u (cons f inside))]))
       (and (pair? cs) (for*/and ([c cs] #:unless (memq (car c) inside) [u (value-tails (body-of (car c)))]) (new? u (car c) '())))]
      [_ #f]))
  ;; two rows change places, (vector-set! m i (vector-ref m j)) and then
  ;; (vector-set! m j t), t the row that was at i: as good by copies
  (define exchanged (make-hasheq))
  (own-forms
   (lambda (e f)
     (match e
       [(list 'vector-set! a i (list 'vector-ref a2 j))
	#:when (equal? a a2)
	(match (hash-ref after-it e '())
	  [(cons (and next (list 'vector-set! a3 j2 t)) _)
	   #:when (and (equal? a a3) (equal? j j2))
	   (hash-set! exchanged e #t)
	   (when (and (symbol? t) (member (list 'vector-ref a i) (from t))) (hash-set! exchanged next #t))]
	  [_ (void)])]
       [_ (void)])))
  ;; (I A . B) for a loop whose variable I goes from A up to B, by one
  ;;[ja] 変数 I が A から B の手前まで 1 ずつ進むループなら (I A . B)
  (define (counted loop)
    (match loop
      [(list* 'do bs (list* test _) _)
       (define (by i b)
	 (match (and (symbol? i) (not (hash-ref again i #f)) (assq i bs))
	   [(list _ a (or (list '+ (== i eq?) 1) (list '+ 1 (== i eq?)))) (list* i a b)]
	   [_ #f]))
       (match test
	 [(or (list '= i b) (list '>= i b) (list 'not (list '< i b))) (or (by i b) (and (eq? (car test) '=) (by b i)))]
	 [_ #f])]
      [_ #f]))
  (define (after? w e)			; does the form W, or one around it, come after E in the same round?
    (and w (or (and (memq w (hash-ref after-it e '())) #t) (after? (hash-ref inside-of w #f) e))))
  ;; What has got another vector by the store R when the form X that it is in,
  ;; or the body of its function, X #f, has run: (I . #f), the element I, or
  ;; (A . B), all from A up to B.  #f where that is not sure: the store may
  ;; not run, or something is written there first.
  ;;[ja] X を実行し終えたとき、R によって必ず別のベクタに替わっている要素: 1 つなら (I . #f)、
  ;;[ja] A から B の手前までなら (A . B)。必ずとは言えないときや、先に書き込みがあるときは #f。
  (define (replaces r x)
    (define e (store-e r))
    (define to (full (store-to r)))
    (define (top? y) (if x (eq? y x) (let ([p (hash-ref inside-of y #f)]) (or (not p) (function-form? p)))))
    ;; what is written at TO comes after DONE, or is what the round of a loop with I has just put there
    (define (first? done i)
      (define (fine? w)
	(or (eq? w e) (after? w done)
	    (and i (after? w e) (pair? (targets w)) (null? (calls w))
		 (for/and ([t (targets w)]) (let row? ([t t]) (match t [(list 'vector-ref a j) (or (eq? j i) (row? a))] [_ #f]))))))
      (let/ec return
	(walk-own (if x (list x) (body-of (store-f r))) (lambda (w) (when (and (pair? w) (meet? (written-by w) to) (not (fine? w))) (return #f))))
	#t))
    (let up ([y e] [got (cond [(store-inner r) => (lambda (s) (let ([g (replaces s #f)]) (and g (cons (in-words (store-c r) (car g)) (and (cdr g) (in-words (store-c r) (cdr g)))))))]
			      [else (cons (store-i r) #f)])] [done e] [i #f])
      (define p (hash-ref inside-of y #f))
      (cond [(not got) #f]
	    [(top? y) (and (first? done i) got)]
	    [else
	     (match p
	       [(or #f (? function-form?) (list* 'let (? symbol?) _) (list* (or 'cond 'and 'or) _)) #f]
	       [(list* (or 'if 'when 'unless) c _) (and (eq? c y) (up p got done i))]
	       [(list* 'do bs test _)
		(define c (counted p))
		(cond [(or (memq y test) (for/or ([b bs]) (and (pair? (cdr b)) (eq? (cadr b) y)))) (up p got done i)]
		      [(not c) #f]
		      [(and (not (cdr got)) (eq? (car got) (car c))) (up p (cdr c) p (car c))]
		      [(and (exact-integer? (cadr c)) (exact-integer? (cddr c)) (< (cadr c) (cddr c))) (up p got done i)] ; it runs, once at least
		      [else #f])]
	       [_ (up p got done i)])])))
  ;; What comes after S, which puts one vector into every place of an array,
  ;; while two places can have it, and #t if that ends there: each, all but
  ;; LEFT, has got another one, or the array itself, an element of another
  ;; one, is gone so.
  ;;[ja] 配列の全要素に同じベクタを入れる S の後、2 か所以上がそれを持ちうるあいだの文と、
  ;;[ja] その後すべてが別のベクタに替わって共有が終わるなら #t。
  (define (while-shared s [left 1])
    (define forms (after (store-e s) (store-f s)))
    (define n (let places-of ([s s]) (match (store-e s) [_ #:when (store-inner s) (let ([n (places-of (store-inner s))]) (and n (in-words (store-c s) n)))] [(list 'make-vector n _) n] [_ #f])))
    (define to (full (store-to s)))
    (define (enough? got)
      (define numbers (remove-duplicates (for/list ([g got] #:when (and (exact-integer? n) (not (cdr g)) (exact-integer? (car g)) (< -1 (car g) n))) (car g))))
      (or (and (exact-integer? n) (<= (- n (length numbers)) left))
	  (for/or ([g got] #:when (cdr g))
	    (match-define (cons a b) g)
	    (or (and (exact-integer? n) (exact-integer? a) (exact-integer? b) (<= (+ (max a 0) (max 0 (- n b))) left))
		(and (exact-integer? a) (equal? b n) (<= a left))))))
    (define here
      (let next ([todo forms] [got '()] [done '()])
	(cond [(or (not n) (null? todo)) #f]
	      [else
	       (define-values (x g) (values (caar todo) (cdar todo)))
	       (define form (if (act? x) (act-form x) x))
	       (define more
		 (for*/list ([r (hash-ref stores g '())] #:unless (or (memq (store-i r) '(all each)) (eq? (as-written r) (as-written s)))
			     #:when (if (act? x) (eq? (store-e r) form) (let within? ([e (store-e r)]) (and e (or (eq? e form) (within? (hash-ref inside-of e #f))))))
			     #:when (common? (full (store-to r)) to)
			     [m (in-value (replaces r form))] #:when m)
		   m))
	       (if (enough? (append more got)) (reverse done) (next (cdr todo) (append more got) (cons (car todo) done)))])))
    (define ends
      (append (if here (list here) '())
	      (for*/list ([p (hash-ref stores (store-f s) '())] #:when (and (eq? (store-i p) 'all) (eq? (store-v (as-written p)) (store-e (as-written s))))
			  [w (in-value (call-with-values (lambda () (while-shared p 0)) cons))] #:when (cdr w))
		(car w))))
    (if (null? ends) (values forms #f) (values (argmin length ends) #t)))
  (define (over? s)			; ended in the function that S calls
    (define inner (store-inner s))
    (and inner (or (over? inner) (let-values ([(forms ends?) (while-shared inner)]) ends?))))
  ;; May the form E of F, which gives a name to the row T of an array, or
  ;; BODY, where the name is used, put another row there?  The name has the
  ;; old one in Scheme, and C++ a copy.
  (define (outlived? t e f body)
    (define (inside? y) (and y (or (eq? y e) (memq y body) (inside? (hash-ref inside-of y #f)))))
    (match t
      [(list 'vector-ref a i)
       (define to (full (below (here a))))
       (for/or ([s (hash-ref stores f '())])
	 (and (not (eq? (store-e s) e)) (inside? (store-e s)) (may-be-same? i (store-i s)) (common? (full (store-to s)) to)))]
      [_ #f]))
  (define (inner? t v)			; T, what V gives, is a variable of V's own
    (and (symbol? t) (pair? v) (memq t (names-bound-in v)) #t))
  ;; T, given to a name by the expression E of F: has its place another vector after that?
  (define (replaced-later? t e f)
    (define forms (later e f))
    (match t
      [(? symbol?) (and (hash-ref again t #f) (given-another? t (map car forms)))]
      [(list 'vector-ref _ _)
       (and (not (fetched t))
	    (for/or ([g (remove-duplicates (map cdr forms) eq?)])
	      (outlived? t e g (filter-map (lambda (x) (and (eq? (cdr x) g) (car x))) forms))))]
      [_ #f]))
  (define (held-too? t)			; a holder has T's vector as well
    (define at (places t))
    (or (for/or ([p at]) (and (zero? (cdr p)) (hash-ref kinds (car p) #f) (not (function-holder? (car p)))))
	(for*/or ([(c vs) contents] [v vs]) (meet? (places v) at))))
  (define notes '())
  (define arrays-too '())		; those that would have to be holders, for that not to be
  (define names-too '())		; ... and the names that would have to have a box
  ;; X shall have a box: is that new, from the next round on?  All that ask in
  ;; one round have the same answer, whoever is the first.
  ;;[ja] X を箱にする。答えは「この周ではまだ箱でなかったか」で、同じ周のうちは誰が先に聞いても同じ。
  (define (name! x)
    (define new? (not (memq x names)))
    (when (and new? (not (memq x names-too))) (set! names-too (cons x names-too)))
    new?)
  (define (array! a) (let ([t (thing-at a)]) (unless (or (hash-ref with-rows (top t) #f) (not (marked? (content-of t) 'vector 'table))) (set! arrays-too (cons a arrays-too)))))
  (define (rows-of! v [seen '()] #:names? [names? #f])	; ... V is a row of, and so is one that a builtin gives the parameter V, or V is a name for
    (match v
      [(list 'vector-ref a _) (array! a)]
      [(? symbol?) #:when (and (or names? (hash-ref handed v #f)) (not (memq v seen))) (for ([x (from v)] #:when #t [t (tails-of x)]) (rows-of! t (cons v seen) #:names? names?))]
      [(? pair?) (for ([o (originals v)]) (rows-of! o seen #:names? names?))]	; what a function hands back
      [_ (void)]))
  (define copied (make-hasheq))
  (define (note! e v [lost #f])
    (rows-of! v)
    (match e
      [(list* (or 'vector-set! 'vector-fill!) a _) (array! a)]
      [(list* (or 'make-vector 'vector 'vector-map) _) (array! e)]
      [_ (void)])
    (define n (note e v lost))
    (unless (member n notes) (set! notes (cons n notes))))
  (define (hands-back? t) (and (given-back-in t) #t))
  (define (names-given! r)		; may the variables that a call in R gives have a box, one more of them?
    (for*/fold ([more? #f]) ([c (calls-in r)] [x (given-by c)] #:unless (hash-ref boxed x #f)) (or (name! x) more?)))
  ;; A copy that is as good by itself: at TO, of the vector that O gives,
  ;; made by the form E in the function F, by the step BUT (places); BODY, in
  ;; G, comes first.  TO is empty where it is written on the spot, by E.
  ;; ASK! says that it does matter, first?  #f for that: O is done with.
  (struct link (e f body g to o but ask!))
  (define links '())
  (define (link! . parts) (set! links (cons (apply link parts) links)))
  (own-forms
   (lambda (e f)
     ;; T goes to the places PS, by the step BUT, and what the call E gives back is there, or BACK; X may have a box
     (define (copy! t ps but #:from [from e] #:at [here e] #:body [body '()] #:in [g f] #:named [x #f] #:back [back '()])
       (for ([o (originals t)])
	 (define qs (places o #:same? #t))
	 (define (ask! first?)		; FIRST?: is something at these places, after BODY too, written, and O's vector read after that?
	   (unless (or (and (hands-back? t) (eq? (car t) 'vector-ref) (names-given! (given-back-in t))) (and x (name! x)))
	     (note! here o (parameterize ([lost-only #t])
			     (cond [(first? back '()) e]
				   [(and (hands-back? t) (first? ps body)) t]
				   [else #f])))))
	 (cond [(done-with? o (forms-after from f body g)) (link! from f body g (append back ps) o but #f)]
	       [(parted? from f qs (append back ps) body g) (ask! (lambda (ps body) (written-first? from f ps qs body g)))]
	       [else (link! from f body g (append back ps) o but ask!)])))
     (define (named! x v body [g f])	; X, which BODY in the function G has, is given V
       (define from (if (pair? v) v e))
       (define here			; the form that does it, in short
	 (match e
	   [(list* 'let (? symbol? h) _) `(let ,h ((,x ,v)) ..)]
	   [(list* (and h (or 'let 'let* 'letrec 'letrec* 'do)) _) `(,h ((,x ,v)) ..)]
	   [_ e]))
       (define back (if (hash-ref parameters x #f) (at (in-call e x)) '()))
       (define kept? (match v [(list 'scm2cpp-kept _) #t] [_ #f]))
       (define set? (eq? (car e) 'set!))
       (define let? (match e [(list* 'let (? list?) _) #t] [_ #f]))
       (define box? (hash-ref boxed x #f))
       (define own? (and (hash-ref again x #f) (not box?)))
       (define global? (and (not f) (match e [(list 'define (== x eq?) _) #t] [_ #f])))	; a C++ variable of its own
       (define (copy? t)		; is X's vector a copy of T's, for one of the reasons below?
	 (or (hash-ref again x #f) (memq t (hash-ref past x '())) (and (pair? t) (or (chosen? t) (outlived? t e g body)))))
       (define (chosen? t) (or (and (not (eq? t v)) (behind-box? t)) (in-cell? t)))
       (for ([t (tails-of v)] #:when (and (vector? x) (not (eq? t x))))
	 (when (and (not (or box? set? kept? (hash-ref parameters x #f) (and (symbol? v) let?)))
		    (or (symbol? t) (and (pair? t) (eq? (car t) 'vector-ref) (not (fetched t))))
		    (copy? t))
	   (hash-set! copied x #t))
	 ;; C++ has a copy where a variable is given another vector: X itself,
	 ;; or T while X is in use; and of a loop's variable that is the loop's
	 ;; value; and X, defined at the top
	 (when (or own? (and (not box?) (or global? (inner? t v))))
	   (copy! t (at x) (cons x v) #:from from #:at here #:body body #:in g #:named x))
	 (when (and (symbol? t) (not (hash-ref boxed t #f)) (or kept? (memq t (hash-ref past x '()))) (vector? t))
	   (define (ask! first?) (unless (name! t) (note! here t)))
	   ;; (the mark says that a copy would not do: T may be written by a name that only a caller knows)
	   (cond [(and (not kept?) (done-with? t (forms-after from f body g))) (link! from f body g (at x) t (cons x v) #f)]
		 [(or kept? (parted? from f (at t) (at x) body g)) (ask! #f)]
		 [else (link! from f body g (at x) t (cons x v) ask!)]))
	 (match t
	   [(list 'vector-ref a _)
	    ;; a row of an array in a box is a reference in C++, and so is what
	    ;; a builtin hands on; one of a variable's is a copy, and one that is
	    ;; chosen, which is as good if nothing is written
	    #:when (and (vector? t) (vector? x) (not (fetched t)) (or kept? (chosen? t) (outlived? t e g body)))
	    (define (ask! first?) (note! here t))
	    (if (or (and (not kept?) (or (hash-ref handed x #f) (pair? (vref-root a)) (hash-ref boxed (vref-root a) #f)) (outlived? t e g body))
		    (parted? e f (at x) (full (places t #:ends parameter? #:same? #t)) body g))
		(ask! #f)
		(link! e f body g (at x) t (cons x v) ask!))]
	   [_ (void)])
	 (when (or box? (hands-back? t))
	   (copy! t (at x) (cons x v) #:from from #:at here #:body body #:in g #:named (and (not box?) x) #:back back))))
     (for* ([p (put-by e)] #:when (hash-ref boxed (car p) #f) [t (tails-of (cdr p))]) (copy! t (at (car p)) p))
     ;; a loop's variable that may go on with its own vector, (if c (made) x),
     ;; has a copy, made before the steps after this one: do they write it?
     (define (goes-on! xs vs)
       (for ([x xs] [v vs] [k (in-naturals 1)])
	 (when (and (pair? v) (vector? x) (hash-ref again x #f) (not (hash-ref boxed x #f)) (memq x (tails-of v)) (written-in? x (drop vs k)))
	   (unless (name! x) (note! e x)))))
     (match e
       [(list* 'do (list (list* xs vss) ...) _) (let-values ([(_ steps) (first-and-steps xs vss)]) (goes-on! (car steps) (cdr steps)))]
       [(cons (? symbol? h) (? list? args)) #:when (hash-ref loops h #f) (goes-on! (params-of h) args)]
       [_ (void)])
     (bindings e (lambda (x v scope g)
		   ;; a closure has the vector that X was given then
		   (when (and (memq x read-later) (not (hash-ref boxed x #f)) (ormap (lambda (t) (replaced-later? t e f)) (tails-of v)))
		     (unless (name! x) (note! e v)))
		   (when (or (not g) (hash-ref boxed x #f) (hash-ref past x #f) (match v [(list 'scm2cpp-kept _) #t] [_ (ormap (lambda (t) (or (inner? t v) (hands-back? t) (and (hash-ref handed x #f) (pair? t) (outlived? t e g scope)))) (tails-of v))]))
		     (named! x v scope (or g f)))))
     (for ([s (append (stores-in e f) (stores-given e f))] #:unless (hash-ref exchanged e #f))
       (define t (store-v s))
       (define to (full (store-to s)))
       (define made (store-e (as-written s)))	; the form that has the copy, E or one of a function that E calls
       (cond [(or (box? t) (and (held-too? t) (not (hands-back? t))))
	      (define (ask! first?) (note! made t))
	      (if (parted? e f (places t #:same? #t) to) (ask! #f) (link! e f '() f to t made ask!))]
	     [else (copy! t to made #:at made)]))
     ;; an array that a function gives is gone through as a copy: may what is called for an element write it?
     (match e
       [(list* (or 'vector-map 'vector-for-each) _ as)
	(for* ([a as] [r (calls-in a)] [o (originals r)] #:when (meet? (written-by e) (places o #:same? #t)))
	  (unless (names-given! r) (note! e o)))]
       [_ (void)])
     (define sides (compared e))
     (for* ([t (targets e)] [r (calls-in t)] [o (originals r)])
       (define (ask! first?)
	 (unless (names-given! r) (note! e o (and (not sides) (hands-back? r) r))))
       (cond [sides (when (common-place? (places o) (places (if (eq? t (car sides)) (cadr sides) (car sides)))) (ask! #f))]
	     [(read-after? e f (places o #:same? #t)) (ask! #f)]
	     [else (link! e f '() f '() o #f ask!)]))))
  ;; One vector in two places of arrays, or in every place of one: it is
  ;; written in the one and read in the other.  An array that gets the rows
  ;; of one that has a vector twice has it twice as well.
  (for ([f (cons #f program-functions)])
    (define l (hash-ref stores f '()))
    (define (forms-after s) (after (store-e s) (store-f s)))
    (define (noted! s #:rows? [rows? #f]) (let ([s (as-written s)]) (when rows? (rows-of! (store-v s) #:names? #t)) (note! (store-e s) (store-v s))))
    (define moved (filter (lambda (s) (not (hash-ref exchanged (store-e (as-written s)) #f))) l))
    (define (one? r s)			; may R and S put one vector?  Not where one of them makes its own.
      (and (common? (full (store-from r)) (full (store-from s))) (not (new-each-time? (store-v r))) (not (new-each-time? (store-v s)))))
    ;; by S, or by the one that a function called does: one vector again and again; S again and again
    (define (steadily? s) (or (for/or ([loop (loops-around (store-e s))]) (steady? (store-v s) loop)) (and (store-inner s) (steadily? (store-inner s)))))
    (define (repeated? s) (or (eq? (store-i s) 'each) (pair? (loops-around (store-e s))) (and (store-inner s) (repeated? (store-inner s)))))
    (define (still-shared? r s)		; what R puts into every place of an array, when S takes the rows of that?
      (define-values (forms ends?) (while-shared r))
      (define (within? e x) (and e (or (eq? e x) (within? (hash-ref inside-of e #f) x))))
      (and (not (over? r)) (or (not ends?) (for/or ([x forms]) (within? (store-e s) (if (act? (car x)) (act-form (car x)) (car x)))))))
    (define (twice? s [seen '()])	; S, done again and again, takes the rows of an array: may two of them be one vector?
      (define rows (full (append (append-map (lambda (o) (places o #:same? #t)) (originals (store-v s))) (store-from s))))
      (define into (filter (lambda (r) (and (not (eq? r s)) (not (memq r seen)) (common? (full (store-to r)) rows))) moved))
      (and (repeated? s)
	   (or (for/or ([r into]) (if (eq? (store-i r) 'all) (still-shared? r s) (or (steadily? r) (twice? r (cons s seen)))))
	       (let pairs ([rs into])
		 (and (pair? rs) (or (for/or ([r (cdr rs)]) (one? r (car rs))) (pairs (cdr rs))))))))
    (let each ([ss moved])
      (when (pair? ss)
	(define s (car ss))
	(define to (full (store-to s)))
	(when (match (store-i s)
		['all (and (not (over? s)) (let-values ([(forms ends?) (while-shared s)]) (apart? forms to to)))]
		[_ (and (or (steadily? s) (twice? s)) (apart? (forms-after s) to to))])
	  (noted! s #:rows? (not (steadily? s))))
	(for ([r (cdr ss)] #:when (one? r s))
	  (define to2 (full (store-to r)))
	  (define both (filter (lambda (x) (for/or ([y (forms-after r)]) (eq? (car x) (car y)))) (forms-after s)))
	  (when (or (apart? both to to2) (apart? both to2 to)) (noted! s) (noted! r)))
	(each (cdr ss)))))
  ;; Two copies in a row, a vector in an array and the array's row in a
  ;; table, are each as good, where the one's copy is written and the other's
  ;; original read: what is two copies away is to be seen there.  So each that
  ;; is of the same vector or holder as another one, by the roots of their
  ;; places (the one's vector may be inside the other's), is asked once more,
  ;; all the rest being taken for what it is in Scheme, one vector.
  ;;[ja] 写しが 2 つ続くとき(配列に入れたベクタの、その行をさらに表に入れるなど)、1 つずつ見れば問題が
  ;;[ja] なくても、両端で書き込みと読み出しが分かれていれば結果が変わる。そこで、同じベクタや同じ入れ物に関わる
  ;;[ja] 写しは(場所の根で見る。片方のベクタが他方のベクタの中にあることもある)、残りをすべて Scheme どおり
  ;;[ja] 同じベクタとみなして、もう一度調べる。
  (when (and (pair? links) (null? arrays-too) (null? names-too))
    (define everywhere (make-hasheq))
    (define (whence e) (hash-ref! everywhere e (lambda () (places e))))
    (define (common-root? ps qs) (for/or ([p ps]) (and (assq (car p) qs) #t))) ; (a row of a vector of O's is written, too)
    (define (index table key places) (for ([r (remove-duplicates (map car places) eq?)]) (hash-update! table r (lambda (l) (cons key l)) '())))
    (define links-at (make-hasheq))	; the root of a place -> how many links have it on a side: the one's vector may be in the other's
    (define (sides l) (remove-duplicates (map car (append (link-to l) (below-too whence (link-o l)))) eq?))
    (for* ([l links] [r (sides l)]) (hash-update! links-at r add1 0))
    (define in-a-row (filter (lambda (l) (and (link-ask! l) (for/or ([r (sides l)]) (> (hash-ref links-at r) 1)))) (reverse links)))
    (when (pair? in-a-row)
      (define named (make-hasheq))	; the root of a place -> the variables that have it
      (for ([(x t) variables] #:when (marked? t 'vector 'table 'list 'promise)) (index named x (below-too whence x)))
      (define all-effects (effects-by (lambda (e f) (places e #:ends (own-of f)))))
      (define at-copy (written-by-with whence all-effects))
      (for ([l in-a-row])
	(define but (link-but l))
	(define at-o (places (link-o l) #:but but))
	;; the same without this link, of what has something to do with it
	(define (apart e) (if (common-root? (whence e) (whence (link-o l))) (places e #:but but) '()))
	(define at-original (written-by-with apart (effects-by (lambda (e f) (if (common-root? (whence e) at-o) (places e #:ends (own-of f) #:but but) '())))))
	(define (names-at r) (filter (lambda (x) (memq r (map car (below-too apart x)))) (hash-ref named r '())))
	(define (named-at r) (hash-ref named r '()))
	(define (forms body) (forms-after (link-e l) (link-f l) body (link-g l)))
	(define (copy-first? ps body) (apart? (forms body) ps at-o at-copy names-at whence apart))
	(when (if (null? (link-to l))
		  (read-after? (link-e l) (link-f l) at-o names-at)
		  (or (copy-first? (link-to l) (link-body l)) (apart? (forms (link-body l)) at-o (link-to l) at-original named-at apart whence)))
	  ((link-ask! l) copy-first?)))))
  (define any? (positive? (+ (hash-count boxed) (hash-count gives))))
  (own-forms (lambda (e f) (when (and (not any?) (list? e) (pair? e) (ormap (lambda (a) (replaced? e a)) (cdr e))) (set! any? #t))))
  (values (held any? boxed gives (reverse notes) copied fetch? call? put? replaced? vector? inside?) arrays-too names-too))
(define (name-table l) (let ([h (make-hasheq)]) (for ([x l]) (hash-set! h x #t)) h))

(module+ test
  (require rackunit "scope.scm")
  ;; a table of things goes on answering, whatever comes to them
  (let ([a (new-thing 'vector)] [b (new-thing 'table)]) (join! b a) (check-eq? (top b) a) (check-not-false (and (marked? b 'vector) (marked? a 'table))))
  ;; the names with a box, the functions that give one, what stays a copy: #f, nothing to do
  (define (answers . forms)
    (define H (held-vectors forms))
    (and (held-any? H)
	 (list (sort (filter symbol-interned? (hash-keys (held-variables H))) symbol<?) (hash-keys (held-gives H))
	       (map (lambda (n) (cons (note-form n) (note-vector n))) (held-notes H)))))
  (define-syntax-rule (check-held want form ...) (check-equal? (answers 'form ...) want))
  ;; a table: written through a name for what came out of it, or through the
  ;; name of what went in; only read, a copy is as good
  (check-held '((a row) () ())
	      (define (f h k) (let ((row (hash-ref h k))) (vector-set! row 0 1.0) 0))
	      (define (main) (let ((h (make-hash)) (a (make-vector 3 0.0))) (hash-set! h 1 a) (f h 1) (vector-ref a 0))))
  (check-held '((a) () ())
	      (define (main) (let ((h (make-hash)) (a (make-vector 3 0.0))) (hash-set! h 1 a) (vector-set! a 0 1.0) (vector-ref (hash-ref h 1) 0))))
  ;; ... after the one of two statements in the same words, each in a branch of its own
  (check-held '((a) () ())
	      (define (f a c) (let ((h (make-hash))) (if (> c 1) (begin (hash-set! h 1 a) 0.0) (begin (hash-set! h 1 a) (vector-set! a 0 1.0) (vector-ref (hash-ref h 1) 0)))))
	      (define (main) (f (make-vector 3 0.0) 1)))
  (check-held #f
	      (define (f h k) (let ((row (hash-ref h k))) (vector-ref row 0)))
	      (define (main) (let ((h (make-hash)) (a (make-vector 3 0.0))) (vector-set! a 0 1.0) (hash-set! h 1 a) (f h 1))))
  (check-held '((v) () ())
	      (define (made n) (make-vector n 1.0))
	      (define (main) (let ((h (make-hash))) (let ((v (memo-call h (made 3) 3))) (vector-set! v 0 5.0) (vector-ref (memo-call h (made 3) 3) 0)))))
  ;; ... and a table in a table
  (check-held '((g) () ())
	      (define (main) (let ((h (make-hash)) (g (make-hash))) (hash-set! h 0 g) (hash-set! (hash-ref h 0) 3 1.5) (hash-ref g 3))))
  ;; ... and two tables that change places in a do, which has a copy of what it gives a variable;
  ;; one that stays the variable's is no other table's copy, nor is one that a named let hands on
  (check-held '((a b g h) () ())
	      (define (main) (let ((a (make-hash)) (b (make-hash)))
			       (do ((k 0 (+ k 1)) (g a h) (h b g)) ((= k 2)) (hash-set! g k 1.5))
			       (hash-ref a 0))))
  (check-held #f
	      (define (main) (let ((a (make-hash))) (do ((k 0 (+ k 1)) (g a)) ((= k 2)) (hash-set! g k 1.5)) (hash-ref a 0))))
  ;; a list, a promise, the value of a closure, or of one that map calls
  (check-held '((a) () ())
	      (define (f a) (let ((l (list a (make-vector 2 0.0)))) (vector-set! (car l) 0 1.0) (vector-ref a 0)))
	      (define (main) (f (make-vector 2 5.0))))
  (check-held '((a) ((lambda () a)) ())
	      (define (f a) (let ((p (make-promise (lambda () a)))) (vector-set! (force p) 0 1.0) (vector-ref a 0)))
	      (define (main) (f (make-vector 2 5.0))))
  (check-held '((a) ((lambda () a)) ())
	      (define (f a) (let ((g (lambda () a))) (vector-set! (g) 0 1.0) (vector-ref a 0)))
	      (define (main) (f (make-vector 2 5.0))))
  ;; ... a promise of a list, which has a box where a closure reads it later, as all that the promise may be has
  (check-equal? (sort (hash-keys (held-gives (held-vectors '((define p (make-promise (lambda () (list 1.0))))
							     (define (f) (let ((l (list 2.0))) (set! p (make-promise (lambda () l))) (car (force p)))))
							   '(l))))
		      string<? #:key ~s)
		'((lambda () (list 1.0)) (lambda () l)))
  (check-held '((v) ((lambda (v) v)) ())
	      (define (main) (let ((l (list (vector 1.0) (vector 2.0)))) (let ((k (map (lambda (v) v) l))) (vector-set! (car k) 0 5.0) (vector-ref (car l) 0)))))
  (check-held '((v) (last) ())
	      (define (last l) (car (reverse l)))
	      (define (main) (let ((v (vector 1.0))) (vector-set! (last (list (vector 2.0) v)) 0 5.0) (vector-ref v 0))))
  ;; ... and what a function takes out of one of them and puts into another, written by a caller of it
  (check-held '((a) () ())
	      (define (moved s) (list (car s)))
	      (define (f a) (let ((r (moved (list a)))) (vector-set! a 0 1.0) (vector-ref (car r) 0)))
	      (define (main) (f (make-vector 2 5.0))))
  (check-held #f
	      (define (moved s) (list (car s)))
	      (define (f a) (vector-set! a 0 1.0) (let ((r (moved (list a)))) (vector-ref (car r) 0)))
	      (define (main) (f (make-vector 2 5.0))))
  ;; what C++ calls, and a function that is a value, take no box: a copy, and a warning
  (check-held '(() () (((list a (make-vector 2 0.0)) . a)))
	      (define (f a) (let ((l (list a (make-vector 2 0.0)))) (vector-set! (car l) 0 1.0) (vector-ref a 0))))
  (check-held '(() () (((hash-set! h 0 v) . v)))
	      (define h (make-hash))
	      (define (keep! v) (hash-set! h 0 v) 0)
	      (define (use f a) (f a))
	      (define (main) (let ((a (make-vector 3 0.0))) (use keep! a) (vector-set! a 0 1.0) (vector-ref (hash-ref h 0) 0))))
  ;; eq? asks whether two are one: they have to be, if they may be
  (define (asked how . also)
    (answers `(define (same? a b) (eqv? a b)) '(define (use g) (g)) `(define (main) (let ((h (make-hash)) (v (vector 1.0)) (w (vector 1.0))) ,@also (hash-set! h 1 v) ,how))))
  (check-equal? (asked '(eq? v (hash-ref h 1))) '((v) () ()))
  (check-equal? (asked '(same? (hash-ref h 1) v)) '((v) () ()))
  (check-equal? (asked '(eq? (vector-ref m 0) (hash-ref h 1)) '(define m (vector v w))) '((v w) () ()))
  (check-equal? (asked '(eq? v w)) #f)
  (check-equal? (asked '(equal? v (hash-ref h 1))) #f)
  (check-equal? (asked '(use (lambda () (eq? v (hash-ref h 1))))) '((v) () ()))
  ;; what a function gives, one of its arguments: they have boxes if it is written, by a call around it, too
  (define (picked . body)
    (apply answers `((define (pick a b k) (if (= k 1) a b)) (define (bump! u) (vector-set! u 0 5.0) 0)
		     (define (main k) (let ((v (vector 1.0)) (w (vector 2.0))) ,@body)))))
  (check-equal? (picked '(vector-set! (pick v w k) 0 5.0) '(vector-ref v 0)) '((a b v w) (pick) ()))
  (check-equal? (picked '(bump! (pick v w k)) '(vector-ref v 0)) '((a b u v w) (pick) ()))
  (check-equal? (picked '(+ (vector-ref (pick v w k) 0) (vector-ref v 0))) #f)
  ;; ... and a copy is made before the call that it is in writes the vector, or reads the copy
  (define (put-then . body)
    (answers `(define (main) (let ((v (vector 1.0)) (h (make-hash))) (define (bump! u) (vector-set! u 0 5.0) 0) (define (at k) (vector-ref (hash-ref h k) 0)) ,@body))))
  (check-equal? (put-then '(bump! (begin (hash-set! h 0 v) v)) '(vector-ref (hash-ref h 0) 0)) '((v) () ()))
  (check-equal? (put-then '(hash-set! h 0 v) '(at (begin (vector-set! v 0 5.0) 0))) '((v) () ()))
  (check-equal? (put-then '(vector-set! v 0 5.0) '(at (begin (hash-set! h 0 v) 0))) #f)
  ;; one row in every place of an array has a box there, if it is written; not once each place has another one
  (check-held '(() () ()) (define (main) (let ((m (make-vector 3 (make-vector 2 0.0)))) (vector-set! (vector-ref m 0) 1 2.0) (vector-ref (vector-ref m 2) 1))))
  (check-held #f (define (main) (let ((m (make-vector 3 (make-vector 2 0.0)))) (vector-ref (vector-ref m 2) 1))))
  (define (refilled n . body)
    (answers `(define (renew! t n) (do ((k 0 (+ k 1))) ((= k n)) (vector-set! t k (vector 2.0))) 0)
	     `(define (main n)
		(let ((m (make-vector ,n (vector 1.0)))) ,@body (vector-set! (vector-ref m 1) 0 5.0) (vector-ref (vector-ref m 2) 0)))))
  (define (renewed from . test+body) `(do ((k ,from (+ k 1))) (,(car test+body)) ,@(cdr test+body)))
  (define set-k '(vector-set! m k (vector 2.0)))
  (for ([l `((n ,(renewed 0 '(= k n) set-k)) (n (renew! m n)) (4 ,(renewed 1 '(>= k 4) set-k))
	     (3 (vector-set! m 0 (vector 2.0)) (vector-set! m 1 (vector 3.0)))
	     (3 ,(renewed 0 '(= k 3) set-k '(vector-set! (vector-ref m k) 0 4.0))))])
    (check-equal? (apply refilled l) #f))
  ;; ... some have not, or it is not sure, or the one vector is written before
  (for ([l `((4 ,(renewed 0 '(= k 2) set-k)) (n (renew! m 2)) (3 (vector-set! m 0 (vector 2.0)))
	     (3 (if (> n 1) (renew! m 3) 0)) (3 (vector-set! (vector-ref m 0) 0 4.0) (display (vector-ref (vector-ref m 1) 0)) (renew! m 3))
	     (3 ,(renewed 0 '(= k 3) '(vector-set! (vector-ref m k) 0 (+ 1.0 (vector-ref (vector-ref m k) 0))) '(vector-set! m k (vector (vector-ref (vector-ref m k) 0))))))])
    (check-equal? (apply refilled l) '(() () ())))
  ;; ... in one of the top level: written and read by functions that are called later
  (check-held '((r) () ())
	      (define r (vector 1.0 2.0))
	      (define m (make-vector 3 r))
	      (define (main) (vector-set! (vector-ref m 0) 0 5.0) (shown))
	      (define (shown) (vector-ref (vector-ref m 2) 0)))
  ;; a row in two arrays, or in a list as well; two that change places are in one each
  (check-held '((r) () ())
	      (define (main)
		(let ((r (vector 1.0)))
		  (let ((m (vector r (vector 2.0))) (o (vector (vector 3.0) r)))
		    (vector-set! (vector-ref o 1) 0 5.0)
		    (vector-ref (vector-ref m 0) 0)))))
  (check-held '(() () ())
	      (define (main)
		(let ((m (vector (vector 1.0) (vector 2.0))))
		  (let ((l (list (vector-ref m 0)))) (vector-set! (car l) 0 5.0) (vector-ref (vector-ref m 0) 0)))))
  (check-held #f
	      (define (main)
		(let ((m (vector (vector 1.0) (vector 2.0))))
		  (let ((t (vector-ref m 0)))
		    (vector-set! m 0 (vector-ref m 1))
		    (vector-set! m 1 t)
		    (vector-set! (vector-ref m 0) 0 5.0)
		    (vector-ref (vector-ref m 1) 0)))))
  ;; ... what has the mark has a box, whoever writes it: here by p, that only main knows to be the same
  (check-held '((u v x y) ((lambda () v)) ())
	      (define (f p u y) (let next ((i 0) (x u)) (if (< i 1) (next (+ i 1) (scm2cpp-kept y)) (begin (vector-set! (force p) 0 1.0) (vector-ref x 0)))))
	      (define (main) (let ((v (vector 0.25)) (u (vector 0.5))) (f (make-promise (lambda () v)) u v))))
  ;; ... written by what vector-map calls, while that goes on through it
  (define (gone-through . body)
    (answers '(define q (vector (vector 1.0 2.0) (vector 3.0 4.0)))
	     `(define (main) (let ((o (scm2cpp-kept (vector-ref q 0)))) ,@body))))
  (check-equal? (gone-through '(vector-map (lambda (x) (vector-set! (vector-ref q 0) 1 6.5) x) o)) '((o) () ()))
  (check-equal? (gone-through '(vector-map (lambda (x) x) o) '(vector-set! (vector-ref q 0) 1 6.5)) #f)
  ;; two copies in a row, written at the one end and read at the other
  (define (in-a-row . body)
    (answers '(define (pick a b k) (if (= k 1) a b))
	     `(define (main k) (let ((v (vector 1.0)) (h (make-hash))) (let ((m (vector v (vector 2.0)))) ,@body)))))
  (check-equal? (in-a-row '(hash-set! h 0 (vector-ref m 0)) '(vector-set! (hash-ref h 0) 0 5.0) '(vector-ref v 0)) '((v) () ()))
  (check-equal? (in-a-row '(hash-set! h 0 (vector-ref m 0)) '(vector-set! v 0 5.0) '(vector-ref (hash-ref h 0) 0)) '((v) () ()))
  (check-equal? (in-a-row '(hash-set! h 0 (vector-ref m 0)) '(+ (vector-ref v 0) (vector-ref (hash-ref h 0) 0))) #f)
  (check-equal? (in-a-row '(vector-set! (pick (vector-ref m 0) (vector-ref m 1) k) 0 5.0) '(vector-ref v 0)) '((a b v) (pick) ()))
  (check-held '((u v w) () ())
	      (define (main) (let ((v (vector 1.0)) (w (vector 2.0)) (u (vector 3.0))) (set! w v) (set! u w) (vector-set! u 0 5.0) (vector-ref v 0))))
  ;; a holder in a holder: v is in r, and that twice in z
  (define (two-deep z . body)
    (answers `(define (main) (let ((v (vector 1.0))) (let ((r (vector v (vector 2.0)))) (let ((z ,z)) ,@body))))))
  (for ([l '(((vector r r) (vector-ref z 1) (v)) ((list r r) (car z) (r v)) ((make-promise (lambda () r)) (force z) (r v) (lambda () r)))])
    (match-define (list z of-z boxes gives ...) l)
    (define v `(vector-ref ,of-z 0))
    (check-equal? (two-deep z '(vector-set! v 0 5.0) `(vector-ref ,v 0)) (list boxes gives '()))
    (check-equal? (two-deep z `(vector-set! ,v 0 5.0) '(vector-ref v 0)) (list boxes gives '()))
    (check-equal? (two-deep z `(+ (vector-ref v 0) (vector-ref ,v 0))) #f))
  ;; an array of v and w without a name: made where it is used, given by a function, a promise, vector-map
  (define (nameless array body)
    (answers '(define (both a b) (vector a b))
	     `(define (main k) (let ((v (vector 1.0)) (w (vector 2.0))) ,@(body array)))))
  (for ([l '(((vector v w) (v w)) ((both v w) (a b v w)) (((lambda () (vector v w))) (v w)) ((vector-map (lambda (r) r) (vector v w)) (r v w) (lambda (r) r)))])
    (match-define (list array boxes gives ...) l)
    (define v `(vector-ref ,array 0))
    (define (named-at . body) `(let ((x ,array)) ,@body))
    (define with-boxes (list boxes gives '()))
    (check-equal? (nameless array (lambda (a) `((vector-set! ,v 0 5.0) (vector-ref v 0)))) with-boxes)
    (check-equal? (nameless array (lambda (a) `(,(named-at '(vector-set! (vector-ref x 0) 0 5.0) '(vector-ref v 0))))) with-boxes)
    (check-equal? (nameless array (lambda (a) `(,(named-at '(vector-set! v 0 5.0) '(vector-ref (vector-ref x 0) 0))))) with-boxes)
    (check-equal? (nameless array (lambda (a) `((vector-ref ,v 0)))) #f))
  ;; ... a row of the one that a function gives goes into another one: its rows are what it was made of, or had put in
  (for ([made '((vector a c) (let ((m (vector a c))) m) (let ((m (make-vector 2 a))) (vector-set! m 1 c) m) (let ((m (make-vector 2 c))) (vector-set! m 0 a) m))])
    (define (twice . body)
      (answers `(define (both a c) ,made)
	       `(define (main) (let ((v (vector 1.0)) (w (vector 2.0))) (let ((x (both v w))) (let ((y (both (vector-ref x 0) w))) ,@body))))))
    (check-equal? (twice '(vector-set! (vector-ref y 0) 0 5.0) '(vector-ref v 0)) '((a c v w) () ()))
    (check-equal? (twice '(vector-set! v 0 5.0) '(vector-ref (vector-ref y 0) 0)) '((a c v w) () ()))
    (check-equal? (twice '(+ (vector-ref v 0) (vector-ref (vector-ref y 0) 0))) #f))
  ;; ... another one each time a loop comes there: v is written after the copy was read
  (check-equal? (nameless '(vector v w) (lambda (a) `((do ((j 0 (+ j 1))) ((= j 2) 0) (display (vector-ref (vector-ref ,a j) 0)) (vector-set! v 0 5.0))))) #f)
  ;; ... and a row of k is in l: written in the one and read in the other, the rows of k have boxes, too
  (define (row-in-a-list . body)
    (define row (last body))
    (held-fetch? (held-vectors `((define (f k) (let ((n ,row)) (let ((l (list n n))) ,@body))) (define (main) (f (vector (vector 1.0) (vector 2.0)))))) row))
  (check-true (let ([row '(vector-ref k 1)]) (row-in-a-list `(vector-set! ,row 0 5.0) '(vector-ref (car l) 0) row)))
  (check-false (let ([row '(vector-ref k 1)]) (row-in-a-list '(vector-ref (car l) 0) row)))
  ;; a variable that is given another vector: written under one name and read
  ;; under the other, they have boxes; so does a name that keeps the old one
  (check-held '((a b) () ()) (define (main) (let ((a (vector 1.0)) (b (vector 2.0))) (set! a b) (vector-set! b 0 5.0) (vector-ref a 0))))
  (check-held #f (define (main) (let ((a (vector 1.0)) (b (vector 2.0))) (set! a b) (vector-ref a 0))))
  (check-held #f (define (main) (let ((a (vector 1.0)) (b (vector 2.0))) (vector-set! a 0 5.0) (let ((t a)) (set! a b) (set! b t)) (vector-ref b 0))))
  (check-held '((a v) () ())
	      (define (main) (let ((a (vector 1.0))) (let ((v a)) (vector-set! a 0 5.0) (set! a (vector 2.0)) (vector-ref a 0) (vector-ref v 0)))))
  (check-held #f (define (main) (let ((a (vector 1.0))) (let ((v a)) (set! a (vector 2.0)) (vector-set! v 0 5.0) (vector-ref a 0) (vector-ref v 0)))))
  ;; ... nor does a name that is not used again, (set! b v), as long as the
  ;; vector has no other: A, that V stands for; W; a row of M; what a closure
  ;; reads later, or before the name is given another one; P, that the caller knows
  (define (given-on . body)
    (match (answers `(define (f p) (let ((a (vector 1.0)) (b (vector 2.0)) (m (vector (vector 3.0) (vector 3.5)))) ,@body))
		    '(define (main) (let ((q (vector 4.0))) (f q) (vector-ref q 0))))
      [(list names _ _) names]
      [_ '()]))
  (check-equal? (given-on '(let ((v (vector 5.0))) (set! a v)) '(vector-set! a 0 6.0) '(vector-ref a 0)) '())
  (check-equal? (given-on '(set! a (vector 5.0)) '(let ((v a)) (set! b v)) '(vector-set! a 0 6.0) '(vector-ref b 0)) '(a b v))
  (check-equal? (given-on '(let ((v (vector 5.0))) (let ((w v)) (set! a v) (vector-set! w 0 6.0))) '(vector-ref a 0)) '(a v w))
  (check-equal? (given-on '(let ((v (vector 5.0))) (set! b v) (set! a v)) '(vector-set! b 0 6.0) '(vector-ref a 0)) '(a b v))
  (check-equal? (given-on '(let ((v (vector 5.0))) (vector-set! m 1 v) (set! a v)) '(vector-set! a 0 6.0) '(vector-ref (vector-ref m 1) 0)) '(a v))
  (check-equal? (given-on '(let ((v (vector 5.0))) (let ((k (lambda () (vector-ref v 0)))) (set! a v) (vector-set! a 0 6.0) (k)))) '(a v))
  (check-equal? (given-on '(let ((k (lambda () (vector-set! a 0 6.0) (vector (vector-ref b 0))))) (set! a b) (set! b (k)) (vector-ref a 0))) '(a b))
  (check-equal? (given-on '(let ((v p)) (set! a v) (set! v (vector 5.0)) (vector-set! a 0 6.0) (vector-ref v 0))) '(a p q v))
  (check-equal? (given-on '(set! a p) '(let ((v a)) (set! b v)) '(vector-set! b 0 6.0) '(vector-ref b 0)) '(a b p q v))
  ;; ... and three names in a row for an array of vectors, of which a row is written
  (define (rows-given-on . body)
    (match (answers `(define (f p) (let ((a (vector (vector 1.0))) (b (vector (vector 2.0)))) ,@body)) '(define (main) (f (vector (vector 4.0)))))
      [(list names _ _) names]
      [_ '()]))
  (check-equal? (rows-given-on '(set! a p) '(set! b a) '(vector-set! (vector-ref p 0) 0 6.0) '(vector-ref (vector-ref b 0) 0)) '(a b p))
  (check-equal? (rows-given-on '(set! a p) '(let ((v a)) (set! b v)) '(vector-set! (vector-ref b 0) 0 6.0) '(vector-ref (vector-ref p 0) 0)) '(a b p v))
  (check-equal? (rows-given-on '(set! a p) '(set! b a) '(vector-set! (vector-ref b 0) 0 6.0) '(vector-ref (vector-ref b 0) 0)) '())
  ;; ... what a function gives is a copy, and so is a row of that: written by
  ;; the call, one of two or in another one, or while a builtin goes through it
  (check-equal? (picked '(vector-set! (if (= k 2) (pick v w k) (vector 3.0)) 0 5.0) '(vector-ref v 0)) '((a b v w) (pick) ()))
  (check-equal? (picked '(vector-set! (pick (pick v w 1) w k) 0 5.0) '(vector-ref v 0)) '((a b v w) (pick) ()))
  (check-equal? (picked '(vector-for-each (lambda (x) (vector-set! v 0 (+ x 1.0))) (pick v w k)) '(vector-ref v 0)) '((a b v w) (pick) ()))
  (check-equal? (picked '(let ((u (vector 3.0))) (vector-for-each (lambda (x) (vector-set! u 0 (+ x 1.0))) (pick v w k)) (vector-ref v 0))) #f)
  (define (picked-row . body)
    (answers '(define (pick a b k) (if (= k 1) a b))
	     `(define (main k) (let ((m (vector (vector 1.0) (vector 2.0))) (w (vector (vector 3.0) (vector 4.0)))) ,@body (vector-ref (vector-ref m 0) 0)))))
  (check-equal? (picked-row '(let ((y (vector-ref (pick m w k) 0))) (vector-set! y 0 5.0))) '((a b m w) (pick) ()))
  (check-equal? (picked-row '(let ((y (vector-ref (pick m w k) 0))) (vector-set! (vector-ref m 0) 0 5.0) (vector-ref y 0))) '((a b m w) (pick) ()))
  (check-equal? (picked-row '(let ((y (vector-ref (pick m w k) 0))) (vector-ref y 0))) #f)
  (check-equal? (picked-row '(vector-for-each (lambda (r) (vector-set! m 1 r)) (pick m w k))) '((a b m r w) (pick) ()))
  ;; ... of a vector that a promise, a list or a table has, also by a function's value, or of a row of an array made there
  (for ([given '((force p) (car l) (hash-ref h 1) (c) (vector-ref (vector v w) 0))])
    (check-equal? (car (or (picked `(let ((p (make-promise (lambda () v))) (l (list v)) (h (make-hash)))
				      (hash-set! h 1 v)
				      (let ((c (lambda () (hash-ref h 1))))
					(let ((m (vector (pick ,given w k) w))) (vector-set! v 0 5.0) (vector-ref (vector-ref m 0) 0)))))
			   '(#f)))
		  '(a b v w)
		  (format "~s" given)))
  ;; ... and one that a function gives of what it gives itself: no types, but an end
  (check-not-false (answers '(define (at m k) (if (= k 0) m (vector-ref (at m (- k 1)) 0)))
			    '(define (main) (let ((m (vector (vector 1.0)))) (vector-set! (at m 1) 0 5.0) (vector-ref (vector-ref m 0) 0)))))
  ;; ... the row that a builtin hands on has a name there, and its place gets another one
  (check-equal? (picked-row '(vector-for-each (lambda (r) (vector-set! m 0 (vector 7.0)) (vector-set! r 0 5.0)) m)) '((r) () ()))
  (check-equal? (picked-row '(vector-for-each (lambda (r) (vector-set! w 0 (vector 7.0)) (vector-set! r 0 5.0)) m)) #f)
  ;; ... a row that is chosen, or a loop's: of an array in a box, or in a cell, is a copy, too
  (define (boxed-row use) (picked-row `(let ((h (list m w))) (vector-set! (car h) 0 (vector 9.0)) ,use)))
  (check-equal? (boxed-row '(let ((r (if (= k 1) (vector-ref (car h) 0) (vector-ref w 1)))) (vector-set! r 0 5.0))) '((m r w) () ()))
  (check-equal? (boxed-row '(do ((i 0 (+ i 1)) (r (vector-ref (car h) 0) (vector-ref w 1))) ((= i 2)) (vector-set! r 0 5.0))) '((m r w) () ()))
  (define chosen-row '(let ((r (if (= k 1) (vector-ref m 0) (vector-ref w 1)))) (vector-set! r 0 5.0)))
  (check-equal? (picked-row '(for-each (lambda (x) (if (> x 1.5) (set! m w))) (list 1.0 2.0)) chosen-row) '((m r w) () ()))
  (check-equal? (picked-row chosen-row) #f)
  ;; ... what a builtin calls comes again: u is written after v was given it
  (check-held '((u v) () ())
	      (define (main) (let ((v (vector 1.0)) (u (vector 2.0))) (for-each (lambda (x) (vector-set! u 0 x) (set! v u)) (list 1.0 2.0)) (vector-ref v 0))))
  ;; ... a string or #t that it gives is no vector, nor is a number that a loop's variable goes on with
  (check-equal? (picked '(display (pick "ab" "cd" k)) '(let ((s (pick #t (< k 2) k))) (if s 1 2))) #f)
  (check-equal? (picked '(let ((s (pick v 1.5 k))) (vector-ref v 0)) '(do ((i 0 (+ i 1)) (x v 1.5)) ((= i 2) (vector-ref w 0)))) #f)
  ;; ... and a loop's variable that is no view in C++: made at a step, while another one has the vector before
  (define (turning . body) `(define (main) (let ((a (vector 1.0))) (do ((k 0 (+ k 1)) (x a (vector 3.0)) (y a x)) ((= k 3) (vector-ref a 0)) ,@body))))
  (check-equal? (answers (turning '(vector-set! x 0 5.0))) '((a x y) () ()))
  (check-equal? (answers (turning '(vector-ref x 0))) #f)
  (check-held #f (define (main) (let ((a (vector 1.0)) (b (vector 2.0))) (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k 3) (vector-ref a 0)) (vector-set! x 0 5.0)))))
  ;; ... or one that may go on with its own, while a step after that writes it
  (define (going-on next) `(define (main) (let loop ((i 0) (v (vector 1.0)) (x 0.0)) (if (= i 3) (+ x (vector-ref v 0)) (loop (+ i 1) (if (= i 1) (vector 2.0) v) ,next)))))
  (check-equal? (answers (going-on '(begin (vector-set! v 0 x) (+ x 1.0)))) '((v) () ()))
  (check-equal? (answers (going-on '(+ x (vector-ref v 0)))) #f)
  (check-held '((v) () ())
	      (define (main) (do ((i 0 (+ i 1)) (v (vector 1.0) (if (= i 1) (vector 2.0) v)) (x 0.0 (begin (vector-set! v 0 x) (+ x 1.0)))) ((= i 3) (vector-ref v 0)))))
  ;; ... what is a copy, as good
  (check-equal? (sort (hash-keys (held-copied (held-vectors (list (turning '(vector-ref x 0)))))) symbol<?) '(x y))
  (check-equal? (hash-keys (held-copied (held-vectors '((define (f a n) (let go ((k 0) (y a)) (if (< k n) (begin (set! y (make-vector n (vector-ref y 0))) (+ (vector-ref y k) (go (+ k 1) y))) 0.0)))
							(define (main) (f (vector 1.0) 1))))))
		'(y))
  ;; a row with a name, when its place gets another one: written, it is a box's; another place does not matter
  (define (named-row . body) `(define (main) (let ((m (vector (vector 1.0) (vector 2.0)))) (let ((t (vector-ref m 0))) ,@body))))
  (check-equal? (answers (named-row '(vector-set! m 0 (vector 7.0)) '(vector-set! t 0 5.0) '(vector-ref t 0))) '((t) () ()))
  (check-equal? (answers (named-row '(vector-set! m 0 (vector 7.0)) '(vector-ref t 0))) #f)
  (check-equal? (answers (named-row '(vector-set! m 1 (vector 7.0)) '(vector-set! t 0 5.0) '(vector-ref (vector-ref m 0) 0))) #f)
  ;; where the write may be: under a name bound there, in a function called on
  ;; the spot, in one that has the vector by another parameter
  (define (listed . body) `(define (main) (let ((v (vector 1.0)) (w (vector 2.0))) (let ((l (list v w))) ,@body (vector-ref (car l) 0)))))
  (check-equal? (answers (listed '(let ((q v)) (vector-set! q 0 5.0)))) '((q v w) () ()))
  (check-equal? (answers (listed '((lambda (z) (vector-set! v 0 z)) 5.0))) '((v w) () ()))
  (check-equal? (answers (listed '(let ((v (vector 3.0))) (vector-set! v 0 5.0)))) #f)
  (check-held '((a u v) () ())
	      (define (f v u a) (let ((l (list a u))) ((lambda (z) (vector-set! v 0 z)) 5.0) (vector-ref (car l) 0)))
	      (define (main) (let ((v (vector 1.0)) (u (vector 2.0))) (f v u v))))
  (check-held #f
	      (define (f v u a) (let ((l (list a u))) ((lambda (z) (vector-set! v 0 z)) 5.0) (vector-ref (car l) 0)))
	      (define (main) (let ((v (vector 1.0)) (u (vector 2.0))) (f v u u))))
  ;; a copy of an array has the same rows
  (define (copied . body) `(define (main) (let ((v (vector 1.0)) (l (list (vector 2.0)))) (let ((m (vector-copy (vector (car l) v)))) ,@body (vector-ref (car l) 0)))))
  (check-equal? (answers (copied '(vector-set! (vector-ref m 0) 0 5.0))) '((v) () ()))
  (check-equal? (answers (copied '(vector-ref (vector-ref m 0) 0))) #f)
  ;; an array without a name that has one vector twice, given to a function
  ;; that writes one of its rows and reads the other; an array that has the
  ;; rows of such a one, by a copy, a loop, a name, a function
  (define write-and-read '(define (f m) (vector-set! (vector-ref m 1) 0 5.0) (vector-ref (vector-ref m 0) 0)))
  (define (over array . more) (apply answers write-and-read `(define (main) (let ((r (vector 1.0 2.0)) (q (vector 3.0 4.0))) (f ,array))) more))
  (check-equal? (map over '((vector r r) (make-vector 2 r) (vector r q) (vector r (vector-copy r)))) '(((r) () ()) ((r) () ()) #f #f))
  ;; ... not where a function makes each row, but where it gives what it is given, or has kept
  (define made '(define (made x) (let ((v (vector x 0.0))) (vector-set! v 1 x) v)))
  (check-equal? (map (lambda (a) (over a made '(define (again x) (if (> x 2.0) (made x) (again (+ x 1.0))))))
		     '((vector (made 1.0) (made 2.0)) (vector (again 1.0) (again 2.0)) (vector q (made 1.0)) (vector-copy (vector (made 1.0) (made 2.0)))))
		'(#f #f #f #f))
  (check-equal? (over '(vector (same r) (same r)) '(define (same v) v)) '((r v) (same) ()))
  (check-match (over '(vector (kept 1) (kept 1)) '(define h (make-hash)) '(define (kept k) (hash-ref h k)) '(define (keep!) (hash-set! h 1 (vector 1.0)))) (list _ '(kept) _))
  (define (r-boxed? array . more) (match (apply over array more) [(cons xs _) (and (memq 'r xs) #t)] [_ #f]))
  (define (rows-of a)
    (map (lambda (b) (r-boxed? `(let ((a ,a)) ,b) '(define (same v) v) '(define (put! c k w) (vector-set! c k w)) '(define (rows! c d) (do ((k 0 (+ k 1))) ((= k 2)) (put! c k (vector-ref d k))))))
         '((vector-copy a) (vector-map (lambda (x) x) a) (vector-map (lambda (x) (same x)) a)
	   (let ((b (vector (vector 0.0) (vector 0.0)))) (do ((i 0 (+ i 1))) ((= i 2) b) (let ((x (vector-ref a i))) (vector-set! b i x)))) (let ((b (vector (vector 0.0) (vector 0.0)))) (rows! b a) b))))
  (check-equal? (map rows-of '((vector r r) (make-vector 2 r) (vector r q))) '((#t #t #t #t #t) (#t #t #t #t #t) (#f #f #f #f #f)))
  ;; what functions in a list give, one of them a row of an array: that has boxes, too
  (define (given-row . body)
    (held-fetch? (held-vectors `((define (f m v) (let ((l (list (lambda () ,given) (lambda () v)))) ,@body (vector-ref v 0)))
				 (define (main) (f (vector (vector 1.0) (vector 2.0)) (vector 3.0)))))
		 given))
  (define given '(vector-ref m 1))
  (check-true (given-row '(vector-set! ((car l)) 0 5.0) '(display (vector-ref (vector-ref m 1) 0))))
  (check-false (given-row '(display (vector-ref ((car l)) 0))))
  ;; what vector-map hands on is a row of the array that it goes over
  (define (mapped-over array) `(vector-map (lambda (r) r) ,array))
  (define (one-of-them . body) `(define (f v u) (do ((i 0 (+ i 1)) (a u (vector-ref ,(mapped-over '(vector v u)) 0))) ((= i 1) ,@body))))
  (define call-it '(define (main) (f (vector 1.0) (vector 2.0))))
  (check-equal? (answers (one-of-them '(vector-set! a 0 0.5) '(vector-ref v 0)) call-it) '((a r u v) ((lambda (r) r)) ()))
  (check-equal? (answers (one-of-them '(vector-ref a 0)) call-it) '((a u) ((lambda (r) r)) ()))
  ;; a loop's variable, written at its end, when the loop in its step has begun anew; only read there
  (define (rounds . end)
    (answers `(define (f v m) (do ((q 0 (+ q 1)) (a v (let go ((i 0) (r v)) (if (= i 1) r (go (+ i 1) (vector-ref m i)))))) ((= q 2) ,@end)))
	     '(define (main) (let ((v (vector 1.0)) (m (vector (vector 2.0) (vector 3.0)))) (f v m)))))
  (check-equal? (list (rounds '(vector-set! a 0 9.5) '(vector-ref (vector-ref m 0) 0)) (rounds '(vector-ref a 0))) '(((a r v) () ()) #f))
  ;; a variable of the top level is a C++ variable of its own: a choice, a row, a copy, a vector of its own
  (define (defined e . more)
    (apply answers `((define n 1) (define v (vector 1.0)) (define w (vector 2.0)) (define m (vector (vector 1.0) (vector 2.0))) (define a ,e) ,@more)))
  (define values-of-a '((if (> n 0) v w) (vector-ref m n) (vector-copy v) (vector 3.0)))
  (define (reads . xs) (map (lambda (x) `(display (vector-ref ,x 0))) xs))
  (check-equal? (map (lambda (e) (apply defined e '(vector-set! a 0 9.5) (reads 'v '(vector-ref m 1)))) values-of-a) '(((a v w) () ()) ((a) () ()) #f #f))
  (check-equal? (map (lambda (e) (apply defined e (reads 'a 'v '(vector-ref m 1)))) values-of-a) '(#f #f #f #f))
  ;; one answer each time, the notes in the order of the program: the tables have another order then,
  ;; that of the addresses of their symbols, which are new ones each time
  (define (every-time program)
    (define (said e) (with-names scope-spelling e))
    (remove-duplicates
     (for/list ([k 24])
       (define more (build-list k (lambda (i) (gensym))))
       (when (odd? k) (collect-garbage 'minor))
       (define H (held-vectors (cdr (resolve-scopes (cons 'begin (program))))))
       (list (sort (map scope-spelling (filter scope-local? (hash-keys (held-variables H)))) symbol<?)
	     (map (lambda (n) (said (note-form n))) (held-notes H))))))
  (define (copied-in x) `(define (,(gensym 'f) ,x) (let ((m (vector ,x ,x))) (vector-set! (vector-ref m 0) 0 1.0) (vector-ref ,x 0))))
  (check-equal? (every-time (lambda () (map copied-in '(a b c d)))) '((() ((vector a a) (vector b b) (vector c c) (vector d d)))))
  ;; a list, or an array, that gets its own vectors once more, by a loop over it: it comes to an end
  (define (ends? . forms)
    (define th (thread (lambda () (held-vectors (cdr (resolve-scopes (cons 'begin forms)))))))
    (begin0 (and (sync/timeout 20 th) #t) (kill-thread th)))
  (define a-list '(define top (list (vector 1.0 2.0))))
  (define an-array '(define rows (vector (list (vector 3.0)))))
  (check-true (ends? a-list '(define (turn!) (for-each (lambda (x) (set! top (cons x top))) top))))
  (check-true (ends? a-list an-array '(define (turn!) (for-each (lambda (x) (vector-set! rows 0 top) (set! top (cons x top))) top))))
  (check-true (ends? a-list an-array '(define (same l) l)
		     '(define (turn!) (for-each (lambda (x) (vector-set! rows 0 (same top)) (set! top (same (cons x top)))) top)))))
