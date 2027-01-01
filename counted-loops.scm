#lang racket
;;;; Loops that count.
;;;;
;;;; A loop over an index that works something out on the way has many spellings:
;;;; a named let, or a do, with a variable for each thing,
;;;;
;;;;   (let loop ((i 0) (s 0.0))
;;;;     (cond ((= i n) s)
;;;;           ((> (vector-ref v i) 0.0) (loop (+ i 1) (+ s (vector-ref v i))))
;;;;           (else (loop (+ i 1) s))))
;;;;
;;;; or a do with the index alone, which assigns the others.  Each becomes the last:
;;;;
;;;;   (let ((s 0.0))
;;;;     (do ((i 0 (+ i 1))) ((= i n))
;;;;       (if (> (vector-ref v i) 0.0) (set! s (+ s (vector-ref v i)))))
;;;;     s)
;;;;
;;;; That is a for in C++, and the one spelling that the passes after this one
;;;; have to know: a range fold (rewrite-rangefold.scm), a sum across the
;;;; iterations of a parallel loop (loop-dependence.scm).
;;;;
;;;; Only numbers and truths become variables that are assigned.  A loop that goes
;;;; on with another vector or list is left to scm2cpp-match.scm (cloop), which
;;;; knows what may be moved and what is a view.  So is one that has several ends, or
;;;; whose next values need each other's old ones, and one in which a closure
;;;; is made that has a variable of the round: it is to keep that one's value.
;;[ja] 添字で数えるループの書き方をそろえる。名前付き let や、変数の多い do で書いた「添字と累計」のループを、
;;[ja] 変数が添字だけの do にし、累計は set! で書く。C++ では普通の for になり、あとの処理(範囲和の表引き、
;;[ja] 並列ループの縮約)が知っている形もこれ 1 つで済む。
;;[ja] set! にするのは数と真偽値だけ。次の回へベクタやリストを渡すループ、終わりが 2 か所以上あるループ、次の値どうしが
;;[ja] 互いの古い値を使うループ、回の変数を持つクロージャを作るループはそのまま残し、出力器が while などで書く。

(require (only-in "rewrite-cxx.scm" next-rounds sexp-has? flatten-symbols map-subexprs program-forms with-forms with-names value-tails
		  names-bound-in boolean-form? plain-numbers arithmetic-heads))
(require (only-in "rewrite-forms.scm" assigned-names))
(require (only-in "scope.scm" resolve-scopes unresolve-scopes))

(provide counted-loops counter in-closures loop-head block-of idle?)

(define (block-of es) (match es [(list e) e] [_ `(begin ,@es)]))
(define (idle? e) (match e [(or '(void) `(quote ,_) (not (? pair?))) #t] [_ #f]))
(define (negated c) (match c [`(not ,x) x] [_ `(not ,c)]))

;; The body ES of the named let NAME by the test that is made before anything else
;; in a round and ends it: (GO-ON END REST) for while (GO-ON) { REST } END, or #f.
;;[ja] 名前付き let の本体を、回の最初にある終わりの条件で分ける: while (go-on) { rest } end。
(define (loop-head name es)
  (define (ends? e) (not (sexp-has? e (list name))))
  (define (all-of h as) (if (null? (cdr as)) (car as) (cons h as)))
  (match es
    [(or `((begin ,es ...)) `((cond (else ,es ...)))) (loop-head name es)]
    [`((if ,c ,(? ends? a) ,b)) (list (negated c) a b)]
    [`((if ,c ,a ,(? ends? b))) (list c b a)]
    [`((if ,c ,a)) (list c '(void) a)]
    [`((when ,c ,as ...)) (list c '(void) (block-of as))]
    [`((unless ,c ,as ...)) (list (negated c) '(void) (block-of as))]
    [`((cond (,c ,(? ends? as) ...) (else ,bs ...))) (list (negated c) (block-of as) (block-of bs))]
    [`((cond (,c ,(? ends? as) ...) ,more ..1)) (list (negated c) (block-of as) `(cond ,@more))]
    [`((cond (,c ,as ...))) (list c '(void) (block-of as))]
    [`((cond (,c ,as ...) (else ,(? ends? bs) ...))) (list c (block-of bs) (block-of as))]
    [`((or ,as ..1 ,e)) (list (negated (all-of 'or as)) #t e)]
    [`((and ,as ..1 ,e)) (list (all-of 'and as) #f e)]
    [_ #f]))

;; The variable of a loop that counts: one of XS that TEST asks for and that changes by the same step
;; at the end of every round, CALLS being the next values of all at each such end: (I . STEP), or #f.
;; (STEADY? X): has the variable X one value from the first round to the last?
;;[ja] ループの添字: 終わりの条件に現れ、どの回の終わりでも同じ歩みで変わる変数。(添字 . 歩み) か #f。
(define (counter xs calls test steady?)
  (define (by? c) (if (symbol? c) (steady? c) (and (real? c) (not (zero? c)))))
  (define (step-of x k)
    (match (remove-duplicates (map (lambda (as) (list-ref as k)) calls))
      [(list (or (list '+ (== x) (? by? c)) (list '+ (? by? c) (== x)))) `(+ ,x ,c)]
      [(list (and s (list '- (== x) (? by?)))) s]
      [_ #f]))
  (for/or ([x xs] [k (in-naturals)] #:when (sexp-has? test (list x))) (let ([s (step-of x k)]) (and s (cons x s)))))

;; The program with every such loop so.
(define (counted-loops prog)
  (define resolved (resolve-scopes prog))
  (define forms (program-forms resolved))
  (define number? (plain-numbers forms))
  (define assigned (make-hasheq))
  (for ([x (assigned-names resolved)]) (hash-set! assigned x #t))
  (define any? #f)
  (define new
    (for/list ([f forms])
      (let convert ([e f])
	(define inner (map-subexprs convert e))	; the loops in it first: one may go on with this one
	(define loop (counted inner number? assigned))
	(when loop (set! any? #t))
	(or loop inner))))
  (if any? (unresolve-scopes (with-forms resolved new)) prog))

;; The loop E, a named let or a do of several variables, as a do of its index; #f where it is to stay.
;; (NUMBER? V): is V plainly one.  ASSIGNED: the names that the program assigns.
(define (counted e number? assigned)
  (match e
    [(list 'let (? symbol? f) (list (list xs vs) ...) es ..1)
     (define calls (next-rounds e))
     (match (and (pair? calls) (loop-head f es))
       [(list go-on end rest) (by-index e xs vs calls go-on end (lambda (put stop) (round-of f xs rest put stop)) number? assigned)]
       [_ #f])]
    [(list 'do (list (list* xs vs stepss) ...) (list test rs ...) es ...)
     #:when (and (pair? xs) (pair? (cdr xs)))
     (define steps (map (lambda (x ss) (if (null? ss) x (car ss))) xs stepss))
     (by-index e xs vs (list steps) (negated test) (if (null? rs) '(void) (block-of rs)) (lambda (put stop) (append es (put steps))) number? assigned)]
    [_ #f]))

;; E has the variables XS, first the values VS, in the next round those of one of
;; CALLS: while (GO-ON) { ROUND } END, where (ROUND PUT STOP) is the statements of a round, (PUT
;; STEPS) in the place of each call, or (STOP).
(define (by-index e xs vs calls go-on end round number? assigned)
  (define (assigned? x) (hash-ref assigned x #f))
  (define inside (names-bound-in e))
  (define (steady? c) (not (or (assigned? c) (memq c inside))))
  (define index (counter xs calls go-on steady?))
  (define i (and index (car index)))
  (define start (and i (for/first ([x xs] [v vs] #:when (eq? x i)) v)))
  (define others (for/list ([x xs] [v vs] #:unless (eq? x i)) (list x v)))
  (define changed			; (X . its next values)
    (for/list ([x xs] [k (in-naturals)] #:unless (eq? x i) [ss (in-value (map (lambda (as) (list-ref as k)) calls))]
	       #:unless (andmap (lambda (s) (eq? s x)) ss))
      (cons x ss)))
  (define closed (in-closures e))
  (define after? (not (or (and (idle? end) (not (symbol? end))) (sexp-has? end (list i))))) ; the end stands after the loop
  (and i (not (assigned? i))
       (or (pair? changed) (not (sexp-has? end (list i)))) ; else i is what it looks for: while (..) i += 1;
       (for/and ([c changed]) (scalar? (car c) (cons (cadr (assq (car c) others)) (cdr c)) e number?))
       (not (ormap (lambda (x) (memq x closed)) (if (eq? (car e) 'do) (map car changed) (cons i (map car changed)))))
       (or (real? start) (and (symbol? start) (not (assigned? start))) (andmap plain? vs)) ; it is evaluated after the others now
       (let/ec return
	 (define (stop) (return #f))
	 (define (put steps) (assignments (for/list ([x xs] [s steps] #:when (and (assq x changed) (not (eq? s x)))) (cons x s)) stop))
	 (define loop `(do ((,i ,start ,(cdr index))) (,(ended-by go-on i) ,@(if (or after? (equal? end '(void))) '() (list end))) ,@(round put stop)))
	 (define es (if after? (list loop end) (list loop)))
	 (if (null? others) (block-of es) `(let ,others ,@es)))))

;; What ends a loop that goes on by GO-ON; a comparison has the index I first.
(define (ended-by go-on i)
  (define turned '((= . =) (< . >) (> . <) (<= . >=) (>= . <=)))
  (define (index-first c)
    (match c
      [(list (? (lambda (h) (assq h turned)) h) a (== i)) #:when (not (eq? a i)) (list (cdr (assq h turned)) i a)]
      [_ c]))
  (match go-on
    [(list 'not c) (index-first c)]
    [_ `(not ,(index-first go-on))]))

;; The names that closures made in E have: a lambda, a promise, a function defined there.
(define (in-closures e)
  (let walk ([e e])
    (match e
      [(list* 'quote _) '()]
      [(or (list* (or 'lambda 'delay 'make-promise 'cons-stream) _) (list* 'define (cons _ _) _)) (flatten-symbols e)]
      [(cons a b) (append (walk a) (walk b))]
      [_ '()])))

;; Is X, which gets the values VS in the loop E, a number all the time, or a truth all the time?
(define (scalar? x vs e number?)
  (define tails (remq* (list x) (append-map (lambda (v) (value-tails (list v))) vs)))
  (define of-numbers
    (append (remq* '(vector-length string-length length hash-count) arithmetic-heads)
	    '(< > <= >= = zero? positive? negative? even? odd?)))
  (define (operand? e)
    (match e
      [(list* 'quote _) #f]
      [(list* (? symbol? h) (? list? as)) #:when (and (memq x as) (memq h of-numbers)) #t]
      [(cons a b) (or (operand? a) (operand? b))]
      [_ #f]))
  (define (other? v)
    (match v
      [(or (? string?) (? char?) #f (list* (or 'quote 'lambda 'vector 'make-vector 'vector-copy 'list 'cons 'append 'make-list 'make-hash) _)) #t]
      [_ #f]))
  (cond [(andmap boolean-form? tails) #t]
	[(ormap (lambda (v) (or (boolean-form? v) (other? v))) tails) #f]
	[else (or (ormap number? tails) (operand? e))]))

;; May V be evaluated earlier or later: does it do nothing, and ask for nothing that a call may change?
(define (plain? v)
  (match v
    [(? symbol?) #t]
    [(list* 'quote _) #t]
    [(list (? symbol? h) as ...) (and (or (memq h arithmetic-heads) (memq h '(vector-ref < > <= >= = not and or if))) (andmap plain? as))]
    [(? pair?) #f]
    [_ #t]))

;; The statements that give each X of PUTS, (X . E), its next value, in an order in which
;; none is asked for that is gone already; (STOP) where there is none.
;;[ja] 次の回の値を入れる set! の並び。後の式がまだ使う変数へは先に入れない。そういう順がなければ (stop)。
(define (assignments puts stop)
  (define ordered
    (let loop ([left puts])
      (define p (findf (lambda (p) (not (sexp-has? (map cdr (remq p left)) (list (car p))))) left))
      (cond [(null? left) '()] [p (cons p (loop (remq p left)))] [else (stop)])))
  (unless (or (equal? ordered puts) (andmap plain? (map cdr puts))) (stop))
  (append-map (lambda (p) (assigned-to (car p) (cdr p))) ordered))
;; (set! s (let ((t s)) S .. t)): what S does to T is done to S, where that has no other use of S
(define (assigned-to x e)
  (match e
    [(list 'let (? list? bs) ss ... (? symbol? y)) #:when (starts-as? y x bs ss) (as-one y x bs ss)]
    [_ (list `(set! ,x ,e))]))
;; Does Y, a variable of (let BS . ES), start as X, which has no use in ES?
(define (starts-as? y x bs es) (and (member (list y x) bs) (not (sexp-has? es (list x))) (not (memq y (in-closures es)))))
;; ... that let, as statements, with X itself in the place of Y
(define (as-one y x bs es)
  (define left (remf (lambda (b) (eq? (car b) y)) bs))
  (define new (with-names (lambda (z) (and (eq? z y) x)) es))
  (if (null? left) new (in-scope '(let) left new)))
;; the statements ES in the let that HEAD and BS begin; where there are none, what its values do
(define (in-scope head bs es)
  (cond [(pair? es) (list `(,@head ,bs ,@es))]
	[(andmap plain? (map cadr bs)) '()]
	[else (list `(,@head ,bs (void)))]))

;; The statements of the round E of the named let F, whose variables are XS.
(define (round-of f xs e put stop)
  (define (round e open)		; OPEN: the loops in E that go on by themselves
    (define (rounds ss l) (append ss (round l open)))
    (define (arm e) (block-of* (round e open)))
    (match e
      [(list (== f) as ...) (put as)]
      [(list (? (lambda (g) (memq g open))) _ ...) (list e)]
      [(list 'begin ss ... l) (rounds ss l)]
      [(list 'let (? list? bs) es ...)
       (match (findf (lambda (b) (and (memq (cadr b) xs) (starts-as? (car b) (cadr b) bs es) (goes-on-as? (car b) (cadr b) es))) bs)
	 [(list y x) (round (block-of (as-one y x bs es)) open)]
	 [_ (in-scope '(let) bs (rounds (drop-right es 1) (last es)))])]
      [(list 'let* (? list? bs) ss ... l) (in-scope '(let*) bs (rounds ss l))]
      [(list 'let (? symbol? g) bs ss ... l) (in-scope `(let ,g) bs (append ss (round l (cons g open))))]
      [(list 'do bs (list test rs ... l) es ...) (list `(do ,bs (,test ,@(rounds rs l)) ,@es))]
      [(list 'if c a b) (chosen c (arm a) (arm b))]
      [(list 'cond (list cs ss ... ls) ...)
       #:when (eq? (last cs) 'else)
       (define arms (map rounds ss ls))
       (match* (cs arms)
	 [((list c _) (list a b)) (chosen c (block-of* a) (block-of* b))]
	 [(_ _) (list `(cond ,@(for/list ([c cs] [a arms] #:unless (and (eq? c 'else) (null? a))) (cons c (if (null? a) '((void)) a)))))])]
      [_ (stop)]))
  ;; does a round in E go on with the variable Y as the next value of X?
  (define (goes-on-as? y x e)
    (match e
      [(list (== f) as ...) (eq? (list-ref as (index-of xs x eq?)) y)]
      [(cons a b) (or (goes-on-as? y x a) (goes-on-as? y x b))]
      [_ #f]))
  (round e '()))
(define (block-of* es) (if (null? es) '(void) (block-of es)))
(define (chosen c a b)			; a choice of two statements, one of which may be none
  (cond [(and (idle? a) (idle? b)) (if (plain? c) '() (list c))]
	[(idle? b) (list `(if ,c ,a))]
	[(idle? a) (list `(if ,(negated c) ,b))]
	[else (list `(if ,c ,a ,b))]))

(module+ test
  (require rackunit)
  (define (loop-of e) (match (counted-loops `(begin (define (f v w n c) ,e))) [`(begin (define ,_ ,x)) x]))
  (define-syntax-rule (check-loop e new) (check-equal? (loop-of 'e) 'new))
  (define-syntax-rule (check-stays e ...) (begin (check-equal? (loop-of 'e) 'e) ...))
  ;; a sum, as a named let, as a do, and from the other end
  (check-loop (let loop ((i 0) (s 0.0)) (if (= i n) s (loop (+ i 1) (+ s (vector-ref v i)))))
	      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
  (check-loop (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= n i) (* 2.0 s)))
	      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) (* 2.0 s)))
  (check-loop (let loop ((s 0.0) (i (- n 1))) (if (>= i 0) (loop (+ s (vector-ref v i)) (- i 1)) s))
	      (let ((s 0.0)) (do ((i (- n 1) (- i 1))) ((not (>= i 0))) (set! s (+ s (vector-ref v i)))) s))
  ;; what ends the loop stays what it is, for an N that is a NaN; where the end asks for the index it is the loop's result
  (check-loop (let loop ((i 0) (s 0.0)) (cond ((> n i) (loop (+ 1 i) (+ s (vector-ref v i)))) (else (/ s i))))
	      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((not (< i n)) (/ s i)) (set! s (+ s (vector-ref v i))))))
  ;; an arm that changes nothing
  (check-loop (let loop ((i 0) (s 0.0)) (if (= i n) s (if (> (vector-ref v i) 0.0) (loop (+ i 1) (+ s (vector-ref v i))) (loop (+ i 1) s))))
	      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (if (> (vector-ref v i) 0.0) (set! s (+ s (vector-ref v i))))) s))
  (check-loop (let loop ((i 0) (s 0) (k 0))
		(cond ((= i n) (+ s k)) ((< i 2) (loop (+ i 1) s k)) ((< i 4) (loop (+ i 1) (+ s i) k)) (else (display i) (loop (+ i 1) s (+ k 1)))))
	      (let ((s 0) (k 0))
		(do ((i 0 (+ i 1))) ((= i n)) (cond ((< i 2) (void)) ((< i 4) (set! s (+ s i))) (else (display i) (set! k (+ k 1)))))
		(+ s k)))
  ;; ... in a let: it goes, but for what its values do
  (check-loop (let loop ((i 0) (s 0)) (cond ((= i n) s) ((< i 2) (let ((x (* 2 i))) (loop (+ i 1) s))) ((< i 4) (let* ((x (read-number))) (loop (+ i 1) s))) (else (let ((x i) (y 3)) (loop (+ i 1) (+ s x))))))
	      (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (cond ((< i 2) (void)) ((< i 4) (let* ((x (read-number))) (void))) (else (let ((x i) (y 3)) (set! s (+ s x)))))) s))
  ;; a loop in the last place of a round, and a variable that goes on as the one around it: one sum
  (check-loop (let outer ((i 0) (s 0)) (if (= i n) s (let inner ((j 0) (t s)) (if (= j i) (outer (+ i 1) t) (inner (+ j 1) (+ t (* i j)))))))
	      (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j i)) (set! s (+ s (* i j))))) s))
  (check-loop (do ((i 0 (+ i 1)) (s 0 (do ((j 0 (+ j 1)) (t s (+ t (* i j)))) ((= j i) t)))) ((= i n) s))
	      (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j i)) (set! s (+ s (* i j))))) s))
  ;; ... but not where the old one is asked for as well
  (check-loop (let outer ((i 0) (s 0)) (if (= i n) s (let inner ((j 0) (t s)) (if (= j i) (outer (+ i 1) t) (inner (+ j 1) (+ t (* s j)))))))
	      (let ((s 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((t s)) (do ((j 0 (+ j 1))) ((= j i)) (set! t (+ t (* s j)))) (set! s t))) s))
  ;; the next values in an order in which none is asked for that is gone; a truth; a variable that stays
  (check-loop (let loop ((i 0) (a 0.0) (b 1.0)) (if (= i n) a (loop (+ i 1) (* 2.0 a) (+ a b))))
	      (let ((a 0.0) (b 1.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! b (+ a b)) (set! a (* 2.0 a))) a))
  (check-loop (let loop ((i 0) (ok #t) (k w)) (if (= i n) ok (loop (+ i 1) (and ok (< (vector-ref v i) (vector-ref k i))) k)))
	      (let ((ok #t) (k w)) (do ((i 0 (+ i 1))) ((= i n)) (set! ok (and ok (< (vector-ref v i) (vector-ref k i))))) ok))
  ;; no variable but the index: what stands after the loop
  (check-loop (let loop ((i 0)) (if (= i n) (vector-ref v 0) (begin (vector-set! v i 1.0) (loop (+ i 1)))))
	      (begin (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i 1.0)) (vector-ref v 0)))
  ;; These stay: each of two is to have the other's old value; two ends; a search; another step in one
  ;; round; the next vector, list or row; a closure that is to keep the round's value; effects that would
  ;; change places; an index that is assigned
  (check-stays (let loop ((i 0) (a 0) (b 1)) (if (= i n) a (loop (+ i 1) b (+ a b))))
	       (let loop ((i 0) (s 0)) (cond ((= i n) s) ((> s 9) -1) (else (loop (+ i 1) (+ s i)))))
	       (let loop ((i 0)) (if (or (= i n) (> (vector-ref v i) 0.0)) i (loop (+ i 1))))
	       (let loop ((i 0) (s 0)) (if (>= i n) s (if (> s 5) (loop (+ i 2) s) (loop (+ i 1) (+ s i)))))
	       (let loop ((i 0) (x v)) (if (= i n) (vector-ref x 0) (loop (+ i 1) w)))
	       (let loop ((i 0) (l '())) (if (= i n) l (loop (+ i 1) (cons i l))))
	       (do ((i 0 (+ i 1)) (r (vector-ref v 0) (vector-ref v i))) ((= i n) (vector-length r)))
	       (let loop ((i 0) (s 0)) (if (= i n) s (begin (vector-set! v i (lambda () s)) (loop (+ i 1) (+ s i)))))
	       (do ((i 0 (+ i 1)) (a 0 (begin (display i) 1)) (b 0 (+ a (begin (display b) 1)))) ((= i n) b))
	       (let loop ((i 0) (s 0)) (if (= i n) s (begin (set! i (+ i 1)) (loop (+ i 1) (+ s i)))))))
