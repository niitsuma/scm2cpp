#lang racket
;;;; Values that need something done before them, for random-programs.rkt: its kind nested.
;;;;
;;;; A let, a begin, a loop or a cond stands where a value does: an argument, what a
;;;; variable, an element or a loop gets, what is returned or printed, a test, an arm of
;;;; an if.  The variables they make have the names of those around them, of parameters
;;;; and of top-level variables, for there are ten names in all; and they write what
;;;; stands beside them in the same expression.
;;[ja] random-programs.rkt の種類 nested: 値の置き場所に let・begin・ループ・cond を書くプログラム。置き場所は、引数、
;;[ja] 代入・宣言・ループの初期値、返り値、表示、条件、if の枝。変数の名前は 10 個の綴りからだけ選ぶので、周りの変数・
;;[ja] 引数・トップレベルの変数と同じ名前になる。同じ式の隣で読まれる変数やベクタへの書き込みもする。

(require "random-choice.rkt")
(provide nested-values)

;; What there is to name: (name . kind) .., the innermost first.  The kinds are int, real,
;; bool, vec (four reals), index (an integer that only its loop changes) and later
;; (a name that the same body defines further on).
(define letters '(x y z s t i k v w acc))
(define (letters-for k) (take (mixed letters) k))
(define (bind env xs kinds) (append (map cons xs kinds) env))
(define (called env . kinds) (for/list ([b (remove-duplicates env #:key car)] #:when (memq (cdr b) kinds)) (car b)))
(define (constant) (pick 0.5 1.0 1.5 2.0 0.25 3.0))
(define (a-kind) (pick 'real 'real 'real 'real 'int 'vec 'bool))

(define helpers
  '((define (half x) (* 0.5 x))
    (define (say x) (display x) (display " ") x)
    (define (total v) (+ (vector-ref v 0) (* 2.0 (vector-ref v 1)) (* 3.0 (vector-ref v 2)) (* 5.0 (vector-ref v 3))))
    (define (bump! v x) (vector-set! v 1 (+ (* 0.5 (vector-ref v 1)) x)) (vector-ref v 1))
    (define (mix x v k) (+ x (vector-ref v (modulo k 4))))))

;; an expression of a kind, D deep at most
(define (value kind d env)
  (define (v kind) (value kind (- d 1) env))
  (define deep (if (> d 0) 1 0))
  (define-values (ints reals bools vecs) (values (called env 'int 'index) (called env 'real) (called env 'bool) (called env 'vec)))
  (define (if-any l weight) (if (null? l) 0 weight))
  (case kind
    [(real) (choose [(if-any reals 5) (one-of reals)] [2 (constant)] [(if-any vecs 2) `(vector-ref ,(one-of vecs) ,(place d env))]
		    [(* deep 4) `(+ ,(v 'real) ,(v 'real))] [(* deep 2) `(- ,(v 'real) ,(v 'real))] [deep `(+ ,(v 'real) ,(v 'real) ,(v 'real))]
		    [(* deep 2) `(* 0.5 ,(v 'real))] [deep `(exact->inexact ,(v 'int))] [deep `(if ,(v 'bool) ,(v 'real) ,(v 'real))]
		    [deep `(half ,(v 'real))] [deep `(say ,(v 'real))] [deep `(bump! ,(v 'vec) ,(v 'real))] [deep `(total ,(v 'vec))]
		    [deep `(mix ,(v 'real) ,(v 'vec) ,(v 'int))] [(* deep 12) (nested 'real (- d 1) env)])]
    [(int) (choose [(if-any ints 5) (one-of ints)] [2 (random 4)] [deep `(+ ,(v 'int) ,(v 'int))] [deep `(if ,(v 'bool) ,(v 'int) ,(v 'int))]
		   [deep `(vector-length ,(v 'vec))] [(* deep 4) (nested 'int (- d 1) env)])]
    [(bool) (choose [(if-any bools 3) (one-of bools)] [2 `(,(pick '> '<) ,(v 'real) ,(constant))] [1 `(= ,(v 'int) ,(random 3))]
		    [deep `(,(pick 'and 'or) ,(v 'bool) ,(v 'bool))] [deep `(not ,(v 'bool))] [(* deep 4) (nested 'bool (- d 1) env)])]
    [(vec) (choose [(if-any vecs 5) (one-of vecs)] [1 `(vector ,@(for/list ([_ 4]) (constant)))] [deep `(vector ,@(for/list ([_ 4]) (v 'real)))]
		   [deep `(make-vector ,(pick 4 'n) ,(v 'real))] [(* deep 4) (nested 'vec (- d 1) env)])]))
(define (place d env) (if (chance 0.5) (random 4) `(modulo ,(value 'int (- d 1) env) 4)))

;; one that needs something first
(define (nested kind d env)
  (choose [7 (a-let d env (lambda (env) (body kind d env)))]
	  [3 `(begin ,@(statements d env) ,(statement d env) ,(value kind d env))]
	  [4 (a-do d env (lambda (env) `(,@(if (chance 0.2) (list (statement d env)) '()) ,(value kind d env))))]
	  [2 (let* ([xs (letters-for 2)] [inside (bind env xs '(index real))])
	       (match-define (list i s) xs)
	       `(let loop ((,i 0) (,s ,(value 'real d env)))
		  (if (< ,i ,(random 4)) ,(let ([next `(loop (+ ,i 1) ,(value 'real d inside))]) (if (chance 0.3) `(begin ,(statement d inside) ,next) next))
		      ,(value kind d inside))))]
	  [2 `(cond (,(value 'bool d env) ,(value kind d env)) (,(value 'bool d env) ,@(statements d env) ,(value kind d env)) (else ,(value kind d env)))]
	  [1 `(case ,(value 'int d env) ((0 2) ,(value kind d env)) ((1) ,@(statements d env) ,(value kind d env)) (else ,(value kind d env)))]
	  [1 `(if ,(value 'bool d env) ,(value kind d env) ,(value kind d env))]
	  [2 `(let () ,@(defines kind d env))]))

;; a let or a let* of one to three variables; INSIDE makes its body
(define (a-let d env inside)
  (define xs (letters-for (+ 1 (random 3))))
  (define kinds (for/list ([_ xs]) (a-kind)))
  (if (chance 0.7)
      `(let ,(for/list ([x xs] [k kinds]) (list x (value k d env))) ,@(inside (bind env xs kinds)))
      (let-values ([(bs env) (for/fold ([bs '()] [env env]) ([x xs] [k kinds]) (values (cons (list x (value k d env)) bs) (bind env (list x) (list k))))])
	`(let* ,(reverse bs) ,@(inside env)))))
(define (a-do d env results)
  (define xs (letters-for (+ 1 (random 3))))
  (define kinds (cons 'index (for/list ([_ (cdr xs)]) (pick 'real 'real 'int))))
  (define inside (bind env xs kinds))
  `(do ((,(car xs) 0 (+ ,(car xs) 1)) ,@(for/list ([x (cdr xs)] [k (cdr kinds)]) (list x (value k d env) (if (eq? k 'int) `(modulo ,(value k d inside) 5) (value k d inside)))))
       ((= ,(car xs) ,(random 4)) ,@(results inside))
     ,@(statements d inside)))
;; the forms of a body that gives a value of KIND
(define (body kind d env) (if (chance 0.2) (defines kind d env) `(,@(statements d env) ,(value kind d env))))
(define (defines kind d env)
  (define xs (letters-for (+ 1 (random 3))))
  (define kinds (for/list ([_ xs]) (a-kind)))
  (let loop ([ds '()] [xs xs] [kinds kinds] [env (bind env xs (map (lambda (x) 'later) xs))])
    (if (null? xs)
	`(,@(reverse ds) ,@(statements d env) ,(value kind d env))
	(loop (append (if (chance 0.3) (list (statement d env)) '()) (list `(define ,(car xs) ,(value (car kinds) d env))) ds)
	      (cdr xs) (cdr kinds) (bind env (list (car xs)) (list (car kinds)))))))

(define (statement d env)
  (define (v kind) (value kind (- d 1) env))
  (define (s) (statement (- d 1) env))
  (define deep (if (> d 0) 1 0))
  (define-values (ints reals vecs) (values (called env 'int) (called env 'real) (called env 'vec)))
  (define (if-any l weight) (if (null? l) 0 weight))
  (choose [(if-any reals 5) `(set! ,(one-of reals) ,(v 'real))] [(if-any ints 2) `(set! ,(one-of ints) (modulo ,(v 'int) 5))]
	  [(if-any vecs 5) `(vector-set! ,(one-of vecs) ,(place d env) ,(v 'real))] [1 `(begin (display ,(v 'real)) (display " "))]
	  [(* deep (if-any vecs 1)) `(bump! ,(one-of vecs) ,(v 'real))] [(* deep (if-any vecs 1)) `(vector-fill! ,(one-of vecs) ,(v 'real))]
	  [deep `(if ,(v 'bool) ,(s) ,(s))] [deep `(if ,(v 'bool) ,(s))] [deep `(when ,(v 'bool) ,(s) ,(s))] [deep `(cond (,(v 'bool) ,(s)) (,(v 'bool) ,(s) ,(s)))]
	  [(* deep 2) (a-do (- d 1) env (lambda (env) (if (chance 0.5) (list (statement (- d 1) env)) '())))]
	  [(* deep 3) (a-let (- d 1) env (lambda (env) `(,@(statements (- d 1) env) ,(statement (- d 1) env))))]
	  [deep `(begin ,(s) ,(s))]))
(define (statements d env) (for/list ([_ (random 3)]) (statement d env)))

(define (nested-values count depth)
  (define tops (letters-for 3))		; two reals and a vector at the top level
  (define outside (bind '() tops '(real real vec)))
  (define fs
    (for/list ([i count])
      (define ps (letters-for (+ 3 (random 2))))
      (define kinds (take '(real vec vec int) (length ps)))
      (define kind (a-kind))
      (list (string->symbol (format "f~a" i)) ps kinds kind (body kind (- depth 1) (bind outside ps kinds)))))
  (define (at-top d) (value 'real d outside))
  (define (without-n e) (match e ['n 4] [(? list?) (map without-n e)] [_ e])) ; n is a parameter of each function
  `(,@helpers
    (define ,(first tops) ,(constant))
    (define ,(third tops) (vector ,@(for/list ([_ 4]) (constant))))
    (define ,(second tops) ,(without-n (value 'real 2 (bind '() (list (first tops) (third tops)) '(real vec)))))
    ,@(for/list ([f fs]) (match-define (list name ps _ _ es) f) `(define (,name ,@ps n) ,@es))
    ,@(without-n (for/list ([_ (random 3)]) (statement 2 outside)))
    (define (main)
      (let* ((n 4))
	,@(append*
	   (for/list ([f fs])
	     (match-define (list name ps kinds kind _) f)
	     (define call `(,name ,@(for/list ([k kinds] [a '(#f p q #f)]) (case k [(real) (constant)] [(int) (random 4)] [else a])) n))
	     `((let ((p (vector ,@(for/list ([_ 4]) (constant)))) (q (make-vector n ,(constant))))
		 (display ,(format "~a: " name))
		 (display ,(case kind [(bool) `(if ,call 1 0)] [(vec) `(total ,call)] [else call]))
		 (display " ") (display (total p)) (display " ") (display (total q))
		 (newline)))))
	(display ,(first tops)) (display " ") (display ,(second tops)) (display " ") (display (total ,(third tops))) (newline)
	0))))
