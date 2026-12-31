#lang racket
;;;; Functions made of named lets, for random-programs.rkt: its kind rounds.
;;;;
;;;; A loop has a counter, or a list that it goes through, and up to four
;;;; other variables: numbers, truths, vectors, lists, tables and closures.  Its
;;;; next round is asked for at the end of an if, a cond, a when, an or, a
;;;; let, a do or of a loop within it, which may go on with the one around it; now
;;;; and then it is no end, and the loop is a function that calls itself.
;;;; Next values read one another, change places, name one vector twice, or are
;;;; made in the round.  Loops stand at the end of a function, among its
;;;; statements, in an expression, and in the tests and next values of others.
;;[ja] random-programs.rkt の種類 rounds: 名前付き let でできた関数。変数は数・真偽・ベクタ・リスト・表・
;;[ja] クロージャ。次の回は if・cond・when・or・let・do や内側のループの最後で求め、内側から外側のループへ
;;[ja] 進むこともある。まれに最後でない所でも求める。次の値は互いを読み、入れ替わり、同じベクタを 2 度渡し、
;;[ja] その回に作ったものも渡す。

(require "random-choice.rkt")
(provide rounds)

;; What there is to name: a hash, kind -> names.  A kind is one of int, real, bool,
;; vec (four reals), li (a list of integers), lv (one of vectors), tab (integer -> real) and
;; fun (of an integer, a real); cell has the reals that set! may change, full
;; the lists that have an element here.
(define (add s kind . names) (hash-update s kind (lambda (l) (append names l)) '()))
(define (all s kind) (hash-ref s kind '()))
(define (any s kind) (one-of (all s kind)))
(define (some s kind weight) (if (null? (all s kind)) 0 weight))
(define (hide s x) (for/hash ([(k l) s]) (values k (remq x l))))
(define (constant) (pick 0.5 1.0 1.5 2.0 0.25 3.0))
(define sizes 4)                        ; the length of a vector: 4, or n, that is 4 when the program runs
(define (index s) (if (chance 0.7) (random 4) `(modulo ,(any s 'int) 4)))

(define (helpers)
  `((define (ramp n x) (let ((v (make-vector ,sizes x))) (do ((i 0 (+ i 1))) ((= i 4)) (vector-set! v i (+ x (* 0.5 i)))) v))
    (define (bump! v x) (vector-set! v 1 (+ (vector-ref v 1) x)) (vector-ref v 1))
    (define (total v) (+ (vector-ref v 0) (* 2.0 (vector-ref v 1)) (* 3.0 (vector-ref v 2)) (* 5.0 (vector-ref v 3))))
    (define (count-to k) (let up ((k k) (l '())) (if (= k 0) l (up (- k 1) (cons k l)))))
    (define (new-table x) (let ((h (make-hash))) (hash-set! h 1 x) h))
    (define (say x) (display x) (display " ") x)))

;; an expression of a kind, D deep at most
(define (expression kind d s)
  (define (e kind) (expression kind (- d 1) s))
  (define deep (if (> d 0) 1 0))
  (case kind
    [(int) (choose [4 (any s 'int)] [2 (random 5)] [(some s 'full 3) `(car ,(any s 'full))]
		   [(* deep 3) `(+ ,(e 'int) ,(e 'int))] [deep `(- ,(e 'int) ,(random 3))] [(* deep 2) `(remainder (* 3 ,(e 'int)) 7)]
		   [deep `(if ,(e 'bool) ,(e 'int) ,(e 'int))] [deep `(length ,(e 'li))] [(* deep 2) (in-between 'int d s)])]
    [(real) (choose [(some s 'real 4) (any s 'real)] [(some s 'cell 2) (any s 'cell)] [2 (constant)] [4 `(vector-ref ,(a-vector 0 s) ,(index s))]
		    [(* deep 4) `(+ ,(e 'real) ,(e 'real))] [(* deep 2) `(* 0.5 ,(e 'real))] [deep `(- ,(e 'real) ,(e 'real))]
		    [deep `(* 0.25 (exact->inexact ,(e 'int)))] [deep `(total ,(a-vector (- d 1) s))] [deep `(bump! ,(a-vector 0 s) ,(e 'real))]
		    [(* deep (some s 'tab 2)) `(hash-ref ,(any s 'tab) ,(random 3) 0.5)] [(* deep (some s 'fun 3)) `(,(any s 'fun) ,(e 'int))]
		    [deep `(if ,(e 'bool) ,(e 'real) ,(e 'real))] [deep `(begin ,(statement (- d 1) s) ,(e 'real))]
		    [deep (let ([z (name 'z)]) `(let ((,z ,(e 'real))) ,(expression 'real (- d 1) (add s 'real z))))]
		    [(* deep 3) (in-between 'real d s)])]
    [(bool) (choose [(some s 'bool 2) (any s 'bool)] [3 `(,(pick '> '<) ,(e* 'real d s) ,(constant))] [3 `(,(pick '> '< '=) ,(e* 'int d s) ,(random 5))]
		    [deep `(not ,(e 'bool))] [deep `(,(pick 'and 'or) ,(e 'bool) ,(e 'bool))] [deep `(even? ,(e 'int))] [deep `(null? ,(e 'li))]
		    [deep (in-between 'bool d s)])]
    [(vec) (a-vector d s)]
    [(li) (choose [(some s 'li 4) (any s 'li)] [1 `(count-to ,(random 4))] [1 (if (zero? d) ''() `(list ,(e 'int) ,(e 'int)))]
		  [(some s 'full 2) `(cdr ,(any s 'full))] [(* deep 3) `(cons ,(e 'int) ,(e 'li))] [deep `(reverse ,(e 'li))] [deep (in-between 'li d s)])]
    [(lv) (choose [(some s 'lv 4) (any s 'lv)] [1 `(list ,(a-vector 0 s))] [(* deep 2) `(cons ,(a-vector (- d 1) s) ,(e 'lv))])]
    [(tab) (choose [(some s 'tab 4) (any s 'tab)] [1 `(new-table ,(e* 'real d s))])]
    [(fun) (choose [(some s 'fun 3) (any s 'fun)]
		   [2 (let ([q (name 'q)]) `(lambda (,q) (+ (vector-ref ,(any s 'vec) (modulo ,q 4)) ,(expression 'real (max 0 (- d 1)) (add (hash-remove s 'cell) 'int q)))))])]))
(define (e* kind d s) (expression kind (max 0 (- d 1)) s))
(define (a-vector d s)
  (choose [6 (any s 'vec)] [1 `(vector-ref m ,(random 3))] [(if (> d 0) 2 0) `(ramp n ,(e* 'real d s))] [(if (> d 0) 1 0) `(vector-copy ,(any s 'vec))]
	  [(if (> d 0) 1 0) `(if ,(e* 'bool d s) ,(any s 'vec) ,(a-vector (- d 1) s))]
	  [(if (> d 0) 1 0) `(begin ,(statement (- d 1) s) ,(any s 'vec))]))
;; a loop in the middle of an expression
(define (in-between kind d s) (loop kind (max 0 (- d 1)) s '()))

(define (statement d s)
  (define (e kind) (e* kind d s))
  (define deep (if (> d 0) 1 0))
  (choose [4 `(vector-set! ,(a-vector 0 s) ,(index s) ,(e 'real))] [2 `(bump! ,(a-vector 0 s) ,(e 'real))] [2 `(begin (say ,(e 'real)) (newline))]
	  [(some s 'cell 3) (let ([c (any s 'cell)]) `(set! ,c (+ (* 0.5 ,c) ,(e 'real))))]
	  [(some s 'own 2) (let ([x (any s 'own)]) `(set! ,x (+ (* 0.5 ,x) ,(constant))))] ; a loop's variable
	  [1 `(vector-set! m ,(random 3) ,(a-vector (- d 1) s))]
	  [(some s 'tab 2) `(hash-set! ,(any s 'tab) ,(random 3) ,(e 'real))]
	  [deep `(if ,(e 'bool) ,(statement (- d 1) s))] [deep `(,(pick 'when 'unless) ,(e 'bool) ,(statement (- d 1) s) ,(statement (- d 1) s))]
	  [deep (let ([j (name 'j)]) `(do ((,j 0 (+ ,j 1))) ((= ,j ,(+ 1 (random 3)))) ,(statement (- d 1) (add s 'int j))))]
	  [(* deep 3) (loop 'none (- d 1) s '())]))
(define (statements k d s) (for/list ([_ (random k)]) (statement d s)))

;; A loop that a round may go on with: what goes on is reached only where its counter is
;; below LIMIT (its list is not empty), by a test at the top of the body (GUARDS? #f) or one
;; at each call.
(struct turn (name counter limit vars kinds kept guards?))
(define (goes-on t) (if (turn-limit t) `(< ,(turn-counter t) ,(turn-limit t)) `(not (null? ,(turn-counter t)))))
(define (over t) (if (turn-limit t) `(>= ,(turn-counter t) ,(turn-limit t)) `(null? ,(turn-counter t))))
(define (next-of t d s)
  (define values
    (for/list ([x (turn-vars t)] [kind (turn-kinds t)])
      (cond [(eq? x (turn-counter t)) (if (turn-limit t) `(+ ,x ,(pick 1 1 1 2)) `(cdr ,x))]
	    [(or (memq x (turn-kept t)) (chance 0.2)) x]
	    [(and (memq kind '(int real)) (chance 0.4)) (if (eq? kind 'int) `(remainder (+ ,x ,(e* 'int d s)) 11) `(+ (* 0.5 ,x) ,(e* 'real d s)))]
	    [else (expression kind d s)])))
  (cons (turn-name t) values))

;; What stands at the end: it gives a value of KIND (none: nobody asks for it), or
;; goes on with one of the loops TURNS around it, the innermost first.
(define (ending kind d s turns)
  (define (stop) (if (eq? kind 'none) (choose [3 (statement 0 s)] [1 (let ([x (any s 'int)]) `(set! acc (+ acc (* 0.5 (exact->inexact ,x)))))]) (e* kind d s)))
  (define (go)
    (define t (if (or (null? (cdr turns)) (chance 0.6)) (car turns) (one-of turns)))
    (define s2 (if (or (turn-limit t) (not (turn-guards? t))) s (add s 'full (turn-counter t))))
    (define call			; at the end of the round, as a rule
      (let ([call (next-of t (min d 2) s2)])
	(match (and (chance 0.04) kind)
	  ['none `(begin ,call ,(statement 0 s))]
	  [(or 'int 'real) `(+ ,(if (eq? kind 'int) 1 (constant)) ,call)]
	  [_ call])))
    (cond [(not (turn-guards? t)) call]
	  [(and (eq? kind 'none) (chance 0.4)) (if (chance 0.5) `(if ,(goes-on t) ,call) `(when ,(goes-on t) ,@(statements 2 0 s) ,call))]
	  [(and (eq? kind 'bool) (chance 0.3)) (if (chance 0.5) `(and ,(goes-on t) ,call) `(or ,(over t) ,call))]
	  [else (if (chance 0.5) `(if ,(goes-on t) ,call ,(stop)) `(if ,(over t) ,(stop) ,call))]))
  (define (last-of) (if (or (null? turns) (chance 0.3)) (stop) (go)))
  (define (more [s s]) (ending kind (- d 1) s turns))
  (if (<= d 0)
      (last-of)
      (choose
       [3 (last-of)]
       [4 `(if ,(e* 'bool d s) ,(more) ,(more))]
       [3 `(cond ,@(for/list ([_ (+ 1 (random 2))]) `(,(e* 'bool d s) ,@(statements 2 (- d 1) s) ,(more))) (else ,@(statements 2 (- d 1) s) ,(more)))]
       [2 `(begin ,(statement (- d 1) s) ,(more))]
       [4 (bound (- d 1) s (lambda (s) (more s)))]
       [(if (eq? kind 'none) 2 0) (let ([c (e* 'bool d s)]) (choose [1 `(if ,c ,(more))] [1 `(when ,c ,@(statements 2 0 s) ,(more))] [1 `(unless ,c ,(more))] [1 `(cond (,c ,(more)) (,(e* 'bool d s) ,(more)))]))]
       [(if (eq? kind 'bool) 3 0) `(,(pick 'and 'or) ,(e* 'bool d s) ,(more))]
       [1 (let ([j (name 'j)] [z (name 'z)])
	    `(do ((,j 0 (+ ,j 1)) (,z ,(constant) (+ (* 0.5 ,z) ,(expression 'real 0 (add s 'int j))))) ((= ,j ,(random 4)) ,(more (add s 'real z)))
	       ,@(statements 2 0 (add s 'int j))))]
       [5 (loop kind (- d 1) s turns)])))
;; names for what the round has, or makes
(define (bound d s use)
  (define kinds (for/list ([_ (+ 1 (random 2))]) (choose [2 'int] [3 'real] [1 'bool] [5 'vec] [2 'li] [1 'fun] [(some s 'tab 1) 'tab] [1 'lv] [(some s 'lv 2) 'of-list])))
  (define names (for/list ([k kinds]) (name (case k [(int) 'k] [(real) 'z] [(bool) 'c] [(vec of-list) 'v] [(li lv) 'l] [(fun) 'f] [else 'h]))))
  (define values (for/list ([k kinds]) (if (eq? k 'of-list) (let ([l (any s 'lv)]) `(if (null? ,l) (ramp n 0.75) (car ,l))) (expression k d s))))
  (define s2 (for/fold ([s s]) ([k kinds] [x names]) (add s (if (eq? k 'of-list) 'vec k) x)))
  (define rest (list (use s2)))
  `(,(pick 'let 'let*) ,(map list names values) ,@(statements 2 d s2) ,@rest))

(define (loop kind d s around)
  (define f (name (pick 'loop 'next 'go)))
  (define by-list? (chance 0.25))
  (define counter (name (if by-list? 'l 'i)))
  (define others (for/list ([_ (random 5)]) (choose [2 'int] [4 'real] [1 'bool] [5 'vec] [2 'li] [1 'tab] [1 'fun] [1 'lv])))
  (define names (for/list ([k others]) (name (case k [(int) 'k] [(real) 's] [(bool) 'c] [(vec) 'x] [(li lv) 'l] [(fun) 'f] [else 'h]))))
  (define place (random (+ 1 (length others))))
  (define (put x l) (append (take l place) (list x) (drop l place)))
  (define firsts (put (if by-list? (choose [1 `(count-to ,(+ 1 (random 4)))] [1 'l0]) (random 2)) (map (lambda (k) (expression k (min d 1) s)) others)))
  (define vars (put counter names))
  (define t (turn f counter (if by-list? #f (+ 1 (random 4))) vars (put (if by-list? 'li 'int) others) (filter (lambda (_) (chance 0.25)) names) (chance 0.3)))
  (define s2
    (let ([s (for/fold ([s (hash-remove s 'own)]) ([k others] [x names]) (add s k x))])
      (add (if by-list? s (add s 'int counter)) 'own)))
  (define own (for/list ([k others] [x names] #:when (and (eq? k 'real) (not (memq x (turn-kept t))))) x))
  (define s3 (if (chance 0.2) (apply add s2 'own own) s2))
  (define turns (cons t around))
  (define rest (ending kind d (if (and by-list? (not (turn-guards? t))) (add s3 'full counter) s3) turns))
  (define (stop) (if (eq? kind 'none) (statement 0 s3) (e* kind d s3)))
  (define body
    (if (turn-guards? t)
	(list rest)
	(choose [3 `((if ,(over t) ,(stop) ,rest))] [2 `((if ,(goes-on t) ,rest ,(stop)))] [2 `((cond (,(over t) ,@(statements 2 0 s3) ,(stop)) (else ,rest)))]
		[1 `(,(statement 0 s3) (if ,(over t) ,(stop) ,rest))]
		[1 (let ([z (name 'z)]) `((let ((,z ,(expression 'real 0 s3))) (if (or ,(over t) (> ,z 90.0)) ,(stop) ,rest))))]
		[(if (eq? kind 'none) 4 0) `((,(pick 'when 'if) ,(goes-on t) ,rest))] [(if (eq? kind 'none) 1 0) `((unless ,(over t) ,rest))]
		[(if (eq? kind 'bool) 3 0) (if (chance 0.5) `((and ,(goes-on t) ,rest)) `((or ,(over t) ,rest)))])))
  (define (helped body)			; a function of the round's own
    (define g (name 'g))
    (define q (name 'q))
    `((define (,g ,q) (+ (vector-ref ,(any s3 'vec) (modulo ,q 4)) ,(expression 'real 1 (add s3 'int q)))) (set! acc (+ (* 0.5 acc) (,g 1))) ,@body))
  `(let ,f ,(map list vars firsts) ,@(if (chance 0.1) (helped body) body)))

(define (rounds count depth)
  (set! sizes (pick 4 'n))
  (define functions
    (for/list ([i count])
      (define f (string->symbol (format "f~a" i)))
      (define kind (pick 'real 'real 'int 'bool 'li 'vec 'none))
      (define s (hash 'int '(n k) 'real '(x) 'vec '(a b) 'li '(l0) 'tab '(h) 'cell '(acc)))
      (define body
	(choose [5 (list (loop kind depth s '()))]
		[2 (list (loop 'none (- depth 1) s '()) (loop kind (- depth 1) s '()))]
		[2 (list (statement (- depth 1) s) (bound (- depth 1) s (lambda (s) (loop kind (- depth 1) s '()))))]))
      (cons kind `(define (,f a b m h n x k l0) (let ((acc 0.0)) ,@body)))))
  `(,@(helpers)
    ,@(map cdr functions)
    (define (show-list l) (let next ((l l)) (if (null? l) (newline) (begin (display (car l)) (display " ") (next (cdr l))))))
    (define (main)
      (let* ((n 4) (m (make-vector 3 (make-vector ,sizes 0.0))) (h (make-hash)))
	,@(append*
	   (for/list ([kf functions] [i (in-naturals)])
	     (match-define (list kind 'define (list f _ ...) _) kf)
	     (define call `(,f ,(if (chance 0.1) 'b 'a) b m h n ,(constant) ,(random 4) ,(pick '(count-to 4) `(list ,@(for/list ([_ (+ 1 (random 4))]) (random 9))))))
	     `((do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (ramp n (* 0.25 i))))
	       (let ((a (ramp n ,(constant))) (b (ramp n ,(constant))))
		 (display ,(format "~a: " f))
		 ,(case kind [(real int) `(display ,call)] [(bool) `(display (if ,call 1 0))] [(li) `(show-list ,call)] [(vec) `(display (total ,call))] [else call])
		 (for-each (lambda (v) (display " ") (display (total v))) (list a b (vector-ref m 0) (vector-ref m 1) (vector-ref m 2)))
		 (display " ") (display (hash-ref h 1 0.5))
		 (newline)))))
	0))))
