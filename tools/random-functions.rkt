#lang racket
;;;; Functions as values, for random-programs.rkt: its kind functions.
;;;;
;;;; A body names functions, by let, let* and letrec, and by define in its two
;;;; spellings.  They take numbers, vectors and functions, read what stands around
;;;; them, and write vectors and variables.  They are called, handed on, some beside a
;;;; vector of any length, chosen, put together, given back, assigned, kept in a vector,
;;;; a list or a table, mapped over vectors and lists, and called in loops.
;;[ja] random-programs.rkt の種類 functions: 関数を値として使うプログラム。let・let*・letrec・define(書き方 2 通り)で
;;[ja] 局所関数を作る。関数は数・ベクタ・関数を受け取り、周りの変数を読み、ベクタや変数を書く。作った関数は、呼ぶ、渡す
;;[ja] (いろいろな長さのベクタと一緒にも)、選ぶ、合成する、返す、代入する、ベクタ・リスト・表に入れる、map に渡す、
;;[ja] ループの中で呼ぶ。

(require "random-choice.rkt")
(provide local-functions)

;; The kinds of names (add, any .. of random-choice.rkt): int, real, bool, vec (four reals),
;; li (a list of integers), cell (a real that set! may change); the functions by what
;; they take and give; vf, lf and tf, a vector, a list and a table (1, 2 -> ..) of functions
;; rr; own, (a variable that is an rr, or the vf or tf, . the scope it was made in).
(define signatures
  (hash 'rr '((real) real) 'ir '((int) real) 'vr '((vec) real) 'rrr '((real real) real) 'nn '(() real)
	'hr '((rr real) real) 'mk '((real) rr) 'pr '((real) bool) 'vv '((vec) vec)))
(define (constant) (pick 0.5 1.0 1.5 2.0 0.25 3.0))
(define sizes 4)                        ; the length of a vector: 4, or n, that is 4 when the program runs

(define (helpers)
  `((define (ramp n x) (let ((v (make-vector ,sizes x))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! v i (+ x (* 0.5 i)))) v))
    (define (total v) (+ (vector-ref v 0) (* 2.0 (vector-ref v 1)) (* 3.0 (vector-ref v 2)) (* 5.0 (vector-ref v 3))))
    (define (bump! v x) (vector-set! v 1 (+ (vector-ref v 1) x)) (vector-ref v 1))
    (define (say x) (display x) (display " ") x)
    (define (half x) (* 0.5 x))
    (define (neg x) (- 1.0 x))
    (define (adder k) (lambda (x) (+ x k)))
    (define (compose f g) (lambda (x) (f (g x))))
    (define (twice f x) (f (f x)))
    (define (sum f k) (do ((i 0 (+ i 1)) (s 0.0 (+ s (f i)))) ((= i k) s)))
    (define (head v) (vector-ref v 0))
    (define (on f v) (f v))
    (define (over f v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (f (vector-ref v i))))) ((= i (vector-length v)) s)))))

;; an expression of a kind, D deep at most
(define (expression kind d s)
  (define (e kind) (expression kind (max 0 (- d 1)) s))
  (define deep (if (> d 0) 1 0))
  (case kind
    [(int) (choose [(some s 'int 4) (any s 'int)] [2 (random 4)] [deep `(+ ,(e 'int) ,(random 3))] [deep `(if ,(e 'bool) ,(e 'int) ,(e 'int))])]
    [(real) (choose [(some s 'real 4) (any s 'real)] [(some s 'cell 2) (any s 'cell)] [2 (constant)] [2 `(vector-ref ,(any s 'vec) ,(random 4))]
		    [(* deep 3) `(+ ,(e 'real) ,(e 'real))] [(* deep 2) `(* 0.5 ,(e 'real))] [deep `(- ,(e 'real) (exact->inexact ,(e 'int)))]
		    [deep `(if ,(e 'bool) ,(e 'real) ,(e 'real))] [deep `(begin ,(statement (- d 1) s) ,(e 'real))]
		    [(* deep 2) `(let () ,@(body 'real (- d 1) s))] [deep `(force (delay ,(e 'real)))]
		    [(* deep 14) (call 'real d s)])]
    [(bool) (choose [3 `(,(pick '> '<) ,(e 'real) ,(constant))] [1 `(= ,(e 'int) ,(random 4))] [deep `(not ,(e 'bool))] [(* deep 2) (call 'bool d s)])]
    [(vec) (choose [5 (any s 'vec)] [deep `(ramp n ,(e 'real))] [(* deep 2) `(vector-map ,(function 'rr (- d 1) s) ,(e 'vec))] [deep (call 'vec d s)]
		   [deep `(if ,(e 'bool) ,(any s 'vec) ,(any s 'vec))])]
    [(li) (choose [(some s 'li 3) (any s 'li)] [1 `(list ,(e 'int) ,(e 'int))])]
    [(vf) `(vector ,(function 'rr d s) ,(function 'rr d s))]
    [(lf) `(list ,(function 'rr d s) ,(function 'rr d s))]
    [(tf) `(let ((h (make-hash))) (hash-set! h 1 ,(function 'rr d s)) (hash-set! h 2 ,(function 'rr d s)) h)]
    [else (function kind d s)]))

;; a call that gives a value of KIND
(define (call kind d s)
  (define (given kinds) (arguments kinds (max 0 (- d 1)) s))
  (define (of kind) (cons (function kind (max 0 (- d 1)) s) (given (first (hash-ref signatures kind)))))
  (case kind
    [(real) (choose [4 (of 'rr)] [2 (of 'ir)] [2 (of 'vr)] [2 (of 'rrr)] [1 (of 'nn)] [2 (of 'hr)] [1 (list (of 'mk) (constant))]
		    [2 `(twice ,@(given '(rr real)))] [2 `(sum ,@(given '(ir)) ,(pick 4 'n 2))] [1 `(total ,@(given '(vec)))]
		    [1 `(bump! ,(any s 'vec) ,@(given '(real)))] [2 (with-a-vector (max 0 (- d 1)) s)])]
    [(bool) (of 'pr)]
    [(vec) (of 'vv)]))

;; a function and a vector for it, of any length, of integers or of reals: ON calls the
;; one with the other, OVER calls it with each element
(define (with-a-vector d s)
  (define n (+ 2 (random 3)))
  (define element (if (chance 0.5) (lambda () (random 5)) constant))
  (define v `(vector ,@(for/list ([_ n]) (element))))
  (define-values (g w) (values (name 'g) (name 'w)))
  (define f `(lambda (,w) ,@(if (chance 0.3) `((vector-set! ,w ,(random n) ,(element))) '())
	       (+ (vector-ref ,w ,(random n)) ,(expression 'real d s))))
  (choose [3 `(on ,f ,v)] [1 `(on head ,v)] [2 `(let ((,g ,f)) (on ,g ,v))] [2 `(over ,(function 'rr d s) ,v)]))

(define (arguments kinds d s) (for/list ([k kinds]) (if (hash-has-key? signatures k) (function k d s) (expression k d s))))
;; the function F called, and what it gives printed
(define (shown kind f s)
  (define call (cons f (arguments (first (hash-ref signatures kind)) 1 s)))
  `(begin (say ,(case kind [(mk) (list call (constant))] [(pr) `(if ,call 1 0)] [(vv) `(total ,call)] [else call])) (newline)))

;; a function of a kind, by a name or not
(define (function kind d s)
  (define (f kind) (function kind (max 0 (- d 1)) s))
  (define (e kind) (expression kind (max 0 (- d 1)) s))
  (define deep (if (> d 0) 1 0))
  (define rr? (if (eq? kind 'rr) 1 0))
  (choose [(some s kind 6) (any s kind)] [3 (a-lambda kind (- d 1) s)] [rr? (pick 'half 'neg)]
	  [deep `(if ,(e 'bool) ,(f kind) ,(f kind))] [deep `(cond (,(e 'bool) ,(f kind)) (,(e 'bool) ,(f kind)) (else ,(f kind)))]
	  [deep (let ([z (name 'z)]) `(let ((,z ,(e 'real))) ,(a-lambda kind (- d 1) (add s 'real z))))]
	  [(* deep rr?) `(adder ,(e 'real))] [(* deep rr?) `(compose ,(f 'rr) ,(f 'rr))]
	  [(* deep rr? (some s 'mk 2)) `(,(any s 'mk) ,(e 'real))]
	  [(* rr? (some s 'vf 2)) `(vector-ref ,(any s 'vf) ,(random 2))] [(* rr? (some s 'lf 2)) (list (pick 'car 'cadr) (any s 'lf))]
	  [(* rr? (some s 'tf 2)) `(hash-ref ,(any s 'tf) ,(+ 1 (random 2)))]))
(define (a-lambda kind d s)
  (match-define (list takes gives) (hash-ref signatures kind))
  (define ps (for/list ([t takes]) (name (case t [(real) 'x] [(int) 'i] [(vec) 'v] [else 'f]))))
  (define inside (for/fold ([s s]) ([t takes] [p ps]) (add s t p)))
  (if (<= d 0)
      `(lambda ,ps ,(expression gives (if (and (pair? takes) (chance 0.8)) 1 0) (if (pair? takes) (only inside gives (car takes) (car ps)) inside)))
      `(lambda ,ps ,@(if (chance 0.3) (body gives (- d 1) inside) `(,@(statements 2 (- d 1) inside) ,(expression gives d inside))))))
;; ... a short one uses what it is given, as a rule
(define (only s gives t p) (if (and (eq? gives t) (chance 0.7)) (hash-set s t (list p)) s))

(define (statement d s)
  (define (e kind) (expression kind (max 0 (- d 1)) s))
  (define deep (if (> d 0) 1 0))
  (define j (name 'j))
  (choose [3 `(vector-set! ,(any s 'vec) ,(random 4) ,(e 'real))] [2 `(begin (say ,(e 'real)) (newline))] [1 `(bump! ,(any s 'vec) ,(e 'real))]
	  [(some s 'cell 3) (let ([c (any s 'cell)]) `(set! ,c (+ (* 0.5 ,c) ,(e 'real))))]
	  [(some s 'own 3) (match (any s 'own)
			     [(list 'rr x around) `(set! ,x ,(function 'rr (max 0 (- d 1)) around))]
			     [(list 'vf x around) `(vector-set! ,x ,(random 2) ,(function 'rr (max 0 (- d 1)) around))]
			     [(list 'tf x around) `(hash-set! ,x ,(+ 1 (random 2)) ,(function 'rr (max 0 (- d 1)) around))])]
	  [deep `(for-each ,(let ([x (name 'k)]) `(lambda (,x) ,(statement (- d 1) (add s 'int x)))) ,(e 'li))]
	  [deep `(vector-for-each ,(let ([x (name 'x)]) `(lambda (,x) ,(statement (- d 1) (add s 'real x)))) ,(any s 'vec))]
	  [deep `(if ,(e 'bool) ,(statement (- d 1) s))]
	  [(* deep 2) `(do ((,j 0 (+ ,j 1))) ((= ,j 4)) (vector-set! ,(any s 'vec) ,j ,(expression 'real (- d 1) (add s 'int j))))]
	  [deep `(do ((,j 0 (+ ,j 1))) ((= ,j ,(+ 1 (random 3)))) ,(statement (- d 1) (add s 'int j)))]
	  [deep `(let () ,@(body 'none (- d 1) s))]))
(define (statements k d s) (for/list ([_ (random k)]) (statement d s)))

;; The forms of a body, which gives a value of KIND (none: nobody asks for it): names for
;; functions and other things, some statements, a value.  Most of what it names is
;; called: MADE has these, (kind . name).
(define (body kind d s [made '()])
  (define (end s)
    (define calls (for/list ([m (reverse made)] #:when (chance 0.6)) (shown (car m) (cdr m) s)))
    `(,@(statements 2 (max 0 d) s) ,@calls ,@(if (eq? kind 'none) (list (statement (max 0 d) s)) `(,@(statements 2 0 s) ,(expression kind (max 1 d) s)))))
  (define (more s . new) (body kind (- d 1) s (append new made)))
  (define kinds (for/list ([_ (+ 1 (random 3))]) (choose [4 'rr] [3 'ir] [2 'vr] [2 'rrr] [2 'nn] [2 'hr] [1 'mk] [1 'pr] [1 'vv])))
  (define names (for/list ([_ kinds]) (name (pick 'f 'g 'h))))
  (define (known s) (for/fold ([s s]) ([k kinds] [x names]) (add s k x)))
  (define new (map cons kinds names))
  (define (values-in s) (for/list ([k kinds]) (if (chance 0.8) (a-lambda k (- d 1) s) (function k d s))))
  (define i (name 'i))
  (if (< d 0)
      (end s)
      (choose
       [1 (end s)]
       [5 `((let ,(map list names (values-in s)) ,@(apply more (known s) new)))]
       [2 (let-values ([(bs s) (for/fold ([bs '()] [s s]) ([k kinds] [x names]) (values (cons (list x (a-lambda k (- d 1) s)) bs) (add s k x)))])
	    `((let* ,(reverse bs) ,@(apply more s new))))]
       [5 (let-values ([(ds s)
			(for/fold ([ds '()] [s s]) ([k kinds] [x names])
			  (match-define `(lambda ,ps ,es ...) (a-lambda k (- d 1) s))
			  (values (cons (if (chance 0.6) `(define (,x ,@ps) ,@es) `(define ,x (lambda ,ps ,@es))) ds) (add s k x)))])
	    `(,@(reverse ds) ,@(apply more s new)))]
       ;; one that calls itself, two that call one another
       [1 (let* ([f (car names)] [z (name 'z)] [s2 (add s 'real z)] [again `(,f (- ,i 1) ,(expression 'real 1 s2))]
		 [def `((,i ,z) (if (< ,i 1) ,(expression 'real 0 s2) ,(if (chance 0.5) again `(+ 0.5 ,again))))])
	    `((letrec ((,f (lambda ,@def))) ,@(more (add s 'real `(,f ,(random 4) ,(constant)))))))]
       [1 (let* ([f (name 'f)] [g (name 'g)] [x (expression 'real 1 (add s 'int i))])
	    (define (to h) `(if (< ,i 1) ,x (+ 0.25 (,h (- ,i 1)))))
	    `((define (,f ,i) ,(to g)) ,(if (chance 0.5) `(define (,g ,i) ,(to f)) `(define ,g (lambda (,i) ,(to f)))) ,@(more (add s 'ir f g) (cons 'ir f) (cons 'ir g))))]
       ;; a variable that gets other functions, or a place that has some
       [2 (let ([f (name 'f)]) `((let ((,f ,(function 'rr d s))) ,@(more (add (add s 'rr f) 'own (list 'rr f s)) (cons 'rr f)))))]
       [3 (let ([k (pick 'vf 'lf 'tf)] [x (name 'l)])
	    `((let ((,x ,(expression k (- d 1) s))) ,@(more (if (eq? k 'lf) (add s k x) (add (add s k x) 'own (list k x s)))))))]
       [1 (let ([c (name 'c)]) `((let ((,c ,(expression 'real 0 s))) ,@(more (add s 'cell c)))))]
       ;; a loop that hands a function on
       [1 (let* ([f (name 'f)] [x (name 'x)] [y (name 'y)] [s2 (add s 'rr f)])
	    `((let loop ((,i 0) (,f ,(function 'rr 0 s)) (,x ,(expression 'real 0 s)))
		(if (< ,i 3)
		    (loop (+ ,i 1) (lambda (,y) (+ (* 0.5 (,f ,y)) ,(expression 'real 0 (add s 'real x y)))) (,f ,x))
		    ,(if (eq? kind 'none) (statement 0 s2) (expression kind (max 0 (- d 1)) s2))))))])))

(define (local-functions count depth)
  (set! sizes (pick 4 'n))
  (define kinds (for/list ([i count]) (pick 'real 'real 'real 'bool 'rr)))
  (define scope (hash 'int '(n k) 'real '(x) 'vec '(a b) 'li '(l) 'rr '(g) 'ir '(p) 'cell '(acc)))
  (define fs
    (for/list ([i count] [kind kinds])
      `(define (,(string->symbol (format "f~a" i)) a b n x k l g p) (let ((acc 0.0)) ,@(body kind (- depth 1) scope)))))
  (define outside (hash 'int '(n) 'vec '(a b) 'li '() 'rr '() 'ir '()))
  `(,@(helpers)
    ,@fs
    (define (main)
      (let* ((n 4))
	,@(append*
	   (for/list ([i count] [kind kinds])
	     (define called `(,(string->symbol (format "f~a" i)) a b n ,(constant) ,(random 4) (list 1 ,(random 4)) ,(function 'rr 1 outside) ,(a-lambda 'ir 0 outside)))
	     `((let ((a (ramp n ,(constant))) (b (ramp n ,(constant))))
		 (display ,(format "f~a: " i))
		 ,(case kind [(real) `(display ,called)] [(bool) `(display (if ,called 1 0))] [(rr) `(let ((h ,called)) (display (h 1.5)) (display " ") (display (h 0.5)))])
		 (display " ") (display (total a)) (display " ") (display (total b))
		 (newline)))))
	0))))
