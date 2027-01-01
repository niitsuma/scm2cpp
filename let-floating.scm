#lang racket
;;;; What an expression does before it has its value, in front of the statement.
;;;;
;;;; C++ has declarations and loops where a statement stands, and not in the
;;;; middle of an expression.  What a let, a begin or a do in one has before its
;;;; value therefore goes to the front of the statement (let-floating, as
;;;; compilers of functional languages call it):
;;;;
;;;;   (set! x (+ 1.0 (let ((y (* 2.0 a))) (* y y))))
;;;;     ->  (let ((y (* 2.0 a))) (set! x (+ 1.0 (* y y))))
;;;;
;;;;   double y = (2.0*a);
;;;;   x = (1.0+(y*y));
;;;;
;;;; Only from a place whose value is asked for in any case: an argument, the test
;;;; of an if, the first part of an and; not from an arm of an if, or a step of a
;;;; loop.  In what order the arguments are evaluated makes no difference by then
;;;; (order-arguments, rewrite-cxx.scm), and every variable has a name of its own.
;;;; What stays in the expression is a closure called on the spot
;;;; (scm2cpp-match.scm).
;;[ja] 式が値を出す前にすること(let の変数、begin の文、do のループ)を、文の前に出す。C++ では宣言やループは文の
;;[ja] 位置にしか書けないため。外へ出すのは、値が必ず求められる場所(引数、if の条件、and の最初の項)にあるものだけで、
;;[ja] if の枝やループの歩みの中のものは出さない。このときには引数をどの順で評価しても結果は同じで(rewrite-cxx.scm の
;;[ja] order-arguments)、変数の名前は 1 つずつ違う。式の中に残ったものは、その場で呼ぶクロージャになる。

(provide floated)

;; The statement E with the first let, begin or do that may leave it in front; #f
;; where there is none.  (ARGUMENTS H): how many of the arguments of H are
;; evaluated in any case, #f where H is no operator or function.  (STAYS? X H): is
;; X, an argument of H, to stay?  K makes the statement of what takes the place of
;; E, which is no statement itself but a value, an argument of H, where H is given.
;; (ROUNDS E): the named let E as (GO-ON ROUND END) where it is a loop that C++
;; writes so, while (GO-ON) { ROUND } END, #f for any other.
;;[ja] 文 E から、外へ出せる最初の let・begin・do を前に出した文。なければ #f。(arguments h) は h の引数のうち必ず
;;[ja] 評価されるものの数(h が演算子でも関数でもなければ #f)。(stays? x h) は、h の引数 x を残すか。
;;[ja] h を渡すと、E は文ではなく h の引数の値で、k がその値から文を作る。(rounds e) は、名前付き let が
;;[ja] while (go-on) { round } end と書けるループなら (go-on round end)、でなければ #f。
(define (floated e arguments stays? rounds [k values] [h #f])
  (define (out e k h)
    (match e
      [(or (? (lambda (e) (not (pair? e)))) (? (lambda (e) (stays? e h)))) #f]
      [(list 'let (? list? bs) ss ... x) `(let ,bs ,@ss ,(k x))]
      [(list 'begin x) (out x k h)]
      [(list 'begin ss ... x) `(begin ,@ss ,(k x))]
      [(list 'do bs (list test x) es ...)
       (if (mentions? x (map car bs)) `(do ,bs (,test ,(k x)) ,@es) `(begin (do ,bs (,test) ,@es) ,(k x)))]
      [(list* 'let (? symbol? f) bs _)
       (match (rounds e) [(list go-on round x) `(let ,f ,bs (if ,go-on ,round ,(k x)))] [_ #f])]
      [_ (inside e k)]))
  (define (inside e k)
    (match e
      [(list* (and h (or 'if 'when 'unless 'and 'or)) c es) (out c (lambda (c) (k `(,h ,c ,@es))) h)]
      [(list* 'cond (cons c es) more) (out c (lambda (c) (k `(cond (,c ,@es) ,@more))) 'cond)]
      [(cons (? symbol? h) (? list? es))
       (define n (arguments h))
       (and n (let-values ([(asked others) (if (< n (length es)) (split-at es n) (values es '()))])
		(first-of asked (lambda (asked) (k `(,h ,@asked ,@others))) h)))]
      [(cons (? pair?) (? list?)) (first-of e k #f)]
      [_ #f]))
  (define (first-of es k h)
    (let loop ([before '()] [es es])
      (and (pair? es)
	   (or (out (car es) (lambda (x) (k (append (reverse before) (cons x (cdr es))))) h)
	       (loop (cons (car es) before) (cdr es))))))
  (if h (out e k h) (inside e k)))
(define (mentions? e xs) (if (pair? e) (or (mentions? (car e) xs) (mentions? (cdr e) xs)) (and (memq e xs) #t)))

(module+ test
  (require rackunit)
  (define (arguments h) (case h [(lambda quote define memo-call) #f] [(hash-ref) 2] [else +inf.0]))
  (define (rounds e) (match e [`(let ,_ ,_ (if ,c ,x (,f ,as ...))) `((not ,c) (,f ,@as) ,x)] [_ #f]))
  (define (f e [stays? (lambda (x h) #f)]) (floated e arguments stays? rounds))
  ;; the variables of a let, the statements of a begin, a loop
  (check-equal? (f '(set! x (+ 1.0 (let ((y (* 2.0 a))) (* y y))))) '(let ((y (* 2.0 a))) (set! x (+ 1.0 (* y y)))))
  (check-equal? (f '(display (g (begin (set! k 1) k) 2))) '(begin (set! k 1) (display (g k 2))))
  (check-equal? (f '(vector-set! v i (do ((j 0 (+ j 1))) ((= j n) s) (set! s (+ s 1)))))
		'(begin (do ((j 0 (+ j 1))) ((= j n)) (set! s (+ s 1))) (vector-set! v i s)))
  (check-equal? (f '(g (do ((j 0 (+ j 1)) (s 0 (+ s j))) ((= j n) s)))) '(do ((j 0 (+ j 1)) (s 0 (+ s j))) ((= j n) (g s))))
  (check-equal? (f '(set! x (+ 1 (let loop ((j 0) (s 0)) (if (= j n) s (loop (+ j 1) (+ s j)))))))
		'(let loop ((j 0) (s 0)) (if (not (= j n)) (loop (+ j 1) (+ s j)) (set! x (+ 1 s)))))
  (check-false (f '(g (let loop ((j 0)) (cond ((= j n) 1) ((h j) 2) (else (loop (+ j 1))))))))
  ;; the first of several, and the next one in what comes of it
  (check-equal? (f '(* (let ((a 1)) a) (let ((b 2)) b))) '(let ((a 1)) (* a (let ((b 2)) b))))
  (check-equal? (f '(* a (let ((b 2)) b))) '(let ((b 2)) (* a b)))
  ;; what is asked for in any case, and what is not
  (check-equal? (f '(if (< (let ((a 1)) a) n) (g 1) (h (let ((b 2)) b)))) '(let ((a 1)) (if (< a n) (g 1) (h (let ((b 2)) b)))))
  (check-false (f '(if (< a n) (g (let ((b 2)) b)) 0)))
  (check-equal? (f '(g (and (let ((a 1)) (> a k)) q))) '(let ((a 1)) (g (and (> a k) q))))
  (check-false (f '(g (and q (let ((a 1)) (> a k))))))
  (check-equal? (f '(cond ((let ((a 1)) (> a k)) 1) ((let ((b 1)) (> b k)) 2))) '(let ((a 1)) (cond ((> a k) 1) ((let ((b 1)) (> b k)) 2))))
  (check-equal? (f '(hash-ref h (let ((a 1)) a) 0)) '(let ((a 1)) (hash-ref h a 0)))
  (check-false (f '(hash-ref h k (let ((a 1)) a))))
  (check-false (f '(g (lambda (x) (let ((a 1)) a)) (memo-call m (let ((a 1)) a)))))
  ;; a let itself is a statement already
  (check-false (f '(let ((a 1)) (g a))))
  ;; the function that is called, and one that stays
  (check-equal? (f '((let ((a 1)) (g a)) 2)) '(let ((a 1)) ((g a) 2)))
  (check-false (f '(set! x (let ((a 1)) a)) (lambda (x h) (eq? h 'set!))))
  ;; a value, of which K makes a statement
  (check-equal? (floated '(let ((a 1)) (+ a 1)) arguments (lambda (x h) #f) rounds (lambda (v) `(let ((x ,v)) (g x))) 'let) '(let ((a 1)) (let ((x (+ a 1))) (g x)))))
