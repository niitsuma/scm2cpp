#lang racket
;;;; The kernels of random-kernels.rkt said in other words, for random-programs.rkt.
;;;;
;;;; What one writes with a do and a set!, another writes with a named let, a for/fold or a do of
;;;; several variables, with names for the elements that are read and for the place where a row starts,
;;;; or with a function that is given the arrays.  A derivation has to see the same in all of them
;;;; (one-spelling.scm), and where it does not, the program has to go on as it was.
;;[ja] random-kernels.rkt のカーネルを、別の書き方に直したもの。do と set! で書かれたループを、名前付き let、for/fold、
;;[ja] 変数が複数の do、逆順のループに、要素や行の先頭に名前を付けた形に、配列を渡す補助関数に直す。意味は変わらない。
;;[ja] 導出はどの書き方でも同じ結果になるはずで、ならない場合も、プログラムの答えは変わってはならない。

(require "random-choice.rkt" "random-kernels.rkt" (only-in "../out-of-sight.scm" binders))
(provide respelled spelled-kernels)

(define (spelled-kernels count depth) (respelled (kernels count depth)))

(define lifted '())			; the functions that loops have become
;; FORMS with the loops of each function in some other spelling
(define (respelled forms)
  (append-map (lambda (f)
                (set! lifted '())
                (define new (match f
                              [`(define (,(and g (not 'main)) . ,ps) . ,es) `(define (,g . ,ps) ,@(map spelled es))]
                              [_ f]))
                (append (reverse lifted) (list new)))
              forms))

(define (free? x e) (not (memq x (flatten e))))
;; only elements and arithmetic: in any order, any number of times
(define (pure? e)
  (match e
    [(or (? symbol?) (? number?)) #t]
    [`(,(or '+ '- '* 'vector-ref) ,es ...) (andmap pure? es)]
    [_ #f]))

(define (spelled e)
  (match e
    [`(quote ,_) e]
    [`(with-arrays ,ds ,es ...) `(with-arrays ,ds ,@(map spelled es))]
    ;; a sum: a let variable that a loop right inside of the let adds to
    [`(let ,(? list? bs) (do ((,i 0 (+ ,i2 1))) ((= ,_ ,l)) (set! ,acc (+ ,acc2 ,t))) ,es ...)
     #:when (and (pair? es) (eq? acc acc2) (assq acc bs) (pure? t) (andmap (lambda (b) (free? (car b) (list t l))) bs) (chance 0.8))
     (define first (cadr (assq acc bs)))
     (define sum (sum-of i l (renamed-places t) first))
     `(let ,(for/list ([b bs]) (if (eq? (car b) acc) (list acc sum) (list (car b) (spelled (cadr b))))) ,@(map spelled es))]
    [`(do ((,i 0 (+ ,_ 1))) ((= ,_ ,l)) ,es ...)
     (define body (renamed-places (map spelled es)))
     (define e (with-offsets i l (if (chance 0.3) (with-elements i body) body)))
     (if (and (chance 0.15) (liftable? e i)) (function-of e) e)]
    [`(,(? symbol? h) ,es ...) (cons h (map spelled es))]
    [(? list?) (map spelled e)]
    [_ e]))

;; The loop over I, 0 .. L-1, with the statements ES
(define (loop i l es)
  (define go (name 'loop))
  (define next (pick `(+ ,i 1) `(+ ,i 1) `(+ 1 ,i)))
  (define last? (pick `(= ,i ,l) `(>= ,i ,l) `(not (< ,i ,l)) `(= ,l ,i)))
  (define more? (pick `(< ,i ,l) `(> ,l ,i) `(not (= ,i ,l)) `(< ,i ,l)))
  (define backward? (match es [`((vector-set! ,v ,j ,e)) (and (eq? i j) (pure? e) (or (free? v e) (equal? 1 (count (lambda (x) (eq? x v)) (flatten e)))) (no-neighbour? v i e))] [_ #f]))
  (choose
   [3 `(do ((,i 0 ,next)) (,last?) ,@es)]
   [1 `(do ((,i 0 ,next)) (,last? ,(pick 0 #t l)) ,@es)]
   [2 `(let ,go ((,i 0)) (if ,more? (begin ,@es (,go ,next)) ,@(pick '() '(0))))]
   [1 `(let ,go ((,i 0)) (if ,last? 0 (begin ,@es (,go ,next))))]
   [1 `(let ,go ((,i 0)) (when ,more? ,@es (,go ,next)))]
   [1 `(let ,go ((,i 0)) (unless ,last? ,@es (,go ,next)))]
   [1 `(let ,go ((,i 0)) (cond (,last? 0) (else ,@es (,go ,next))))]
   [2 `(range-for (,i ,l) ,@es)]
   [(if backward? 2 0) (pick `(do ((,i (- ,l 1) (- ,i 1))) ((< ,i 0)) ,@es) `(let ,go ((,i (- ,l 1))) (when (>= ,i 0) ,@es (,go (- ,i 1)))))]))
;; is V read at I alone, or not at all?
(define (no-neighbour? v i e)
  (let walk ([e e]) (match e [`(vector-ref ,(== v) ,ix) (eq? ix i)] [(? list?) (andmap walk e)] [_ #t])))

;; FIRST and the T of all I added up, as an expression
(define (sum-of i l t first)
  (define-values (s go) (values (name 's) (name 'loop)))
  (define t2 (if (chance 0.3) (let ([new (with-elements i `((+ ,s ,t)))]) (car new)) `(+ ,s ,t)))
  (define (assigned) (match t2 [`(let ,bs ,v) `(let ,bs (set! ,s ,v))] [v `(set! ,s ,v)]))
  (define e
    (choose
     [2 `(let ((,s ,first)) ,(with-offsets i l (list (assigned))) ,s)]
     [3 `(let ,go ((,i 0) (,s ,first)) (if ,(pick `(= ,i ,l) `(>= ,i ,l)) ,s (,go (+ ,i 1) ,t2)))]
     [1 `(let ,go ((,i 0) (,s ,first)) (if (< ,i ,l) (,go (+ ,i 1) ,t2) ,s))]
     [2 `(do ((,i 0 (+ ,i 1)) (,s ,first ,t2)) ((= ,i ,l) ,s))]
     [2 `(for/fold ((,s ,first)) ((,i (in-range ,l))) ,t2)]
     [(if (and (equal? first 0.0) (memq l '(n p))) 2 0) `(for/sum ((,i (in-range ,l))) ,t)]
     [1 `(do ((,i (- ,l 1) (- ,i 1)) (,s ,first ,t2)) ((< ,i 0) ,s))]))
  (if (chance 0.25) (function-of e) e))

;; The places (+ (* j n) i) in E with the sums and the products turned
(define (renamed-places e)
  (match e
    [`(,(and h (or 'vector-ref 'vector-set!)) ,v (+ (* ,j ,n) ,i) ,es ...)
     #:when (andmap (lambda (x) (or (symbol? x) (number? x))) (list j n i))
     (define row (pick `(* ,j ,n) `(* ,j ,n) `(* ,n ,j)))
     `(,h ,v ,(pick `(+ ,row ,i) `(+ ,row ,i) `(+ ,i ,row)) ,@(map renamed-places es))]
    [`(quote ,_) e]
    [(? list?) (map renamed-places e)]
    [_ e]))

;; The loop over I with the statements ES; a row in them may start at a place with a name, or be gone
;; through by a place that is moved on
(define (with-offsets i l es)
  (define rows
    (remove-duplicates
     (let walk ([e es])
       (match e
         [(or `(+ ,(and row `(* ,a ,b)) ,(== i)) `(+ ,(== i) ,(and row `(* ,a ,b))))
          #:when (and (andmap (lambda (x) (or (symbol? x) (number? x))) (list a b)) (not (memq i row))) (list (cons e row))]
         [(? list?) (append-map walk e)]
         [_ '()]))))
  (define bound (binders es))
  (define free-rows (filter (lambda (r) (not (ormap (lambda (x) (set-member? bound x)) (cdr r)))) rows))
  (define (put new e) (let walk ([e e]) (cond [(equal? e (car (car free-rows))) new] [(list? e) (map walk e)] [else e])))
  (cond
    [(or (null? free-rows) (chance 0.6)) (loop i l es)]
    [(chance 0.5) (define off (name 'z)) `(let ((,off ,(cdr (car free-rows)))) ,(loop i l (put (pick `(+ ,off ,i) `(+ ,i ,off)) es)))]
    [else
     (define k (name 'k))
     (define new (put k es))
     (pick `(let ((,k ,(cdr (car free-rows)))) (do ((,i 0 (+ ,i 1))) ((= ,i ,l)) ,@new (set! ,k (+ ,k 1))))
           `(do ((,i 0 (+ ,i 1)) (,k ,(cdr (car free-rows)) (+ ,k 1))) ((= ,i ,l)) ,@new))]))

;; The one assignment, or value, of ES with names for the elements that it reads at I
(define (with-elements i es)
  (match es
    [(list e)
     (define value (match e [`(vector-set! ,_ ,_ ,v) v] [`(set! ,_ ,v) v] [_ e]))
     (define (elements e) (match e [`(vector-ref ,_ ,ix) (if (free? i ix) '() (list e))] [(? list?) (append-map elements e)] [_ '()]))
     (define reads (if (and (pure? value) (not (memq (if (pair? e) (car e) e) '(let do if begin)))) (remove-duplicates (elements value)) '()))
     (cond
       [(null? reads) es]
       [else
        (define names (for/list ([r reads]) (name 'e)))
        (define new (let walk ([v value]) (cond [(index-of reads v) => (lambda (k) (list-ref names k))] [(list? v) (map walk v)] [else v])))
        (list `(let ,(map list names reads) ,(match e [`(vector-set! ,v ,ix ,_) `(vector-set! ,v ,ix ,new)] [`(set! ,x ,_) `(set! ,x ,new)] [_ new])))])]
    [_ es]))

;; The expression E as a call of a function of its own, which is given all that E names
(define words '(let do if begin when unless cond else not set! vector-set! vector-ref + - * < > <= >= = range-for for/fold for/sum in-range with-arrays
                max min exact->inexact remainder))
(define (free-names e)
  (define (walk e bound)
    (match e
      [(? symbol?) (if (or (memq e words) (memq e bound)) '() (list e))]
      [`(let ,(? symbol? f) ,bs ,es ...) (append (walk (map cadr bs) bound) (walk es (cons f (append (map car bs) bound))))]
      [`(let ,bs ,es ...) (append (walk (map cadr bs) bound) (walk es (append (map car bs) bound)))]
      [`(do ,bs ,es ...) (append (walk (map cadr bs) bound) (walk (cons (map cddr bs) es) (append (map car bs) bound)))]
      [`(range-for (,i ,l) ,es ...) (append (walk l bound) (walk es (cons i bound)))]
      [`(for/sum ((,i ,r)) ,es ...) (append (walk r bound) (walk es (cons i bound)))]
      [`(for/fold ((,s ,z)) ((,i ,r)) ,es ...) (append (walk z bound) (walk r bound) (walk es (list* i s bound)))]
      [(? pair?) (append (walk (car e) bound) (walk (cdr e) bound))]
      [_ '()]))
  (remove-duplicates (walk e '())))
(define (liftable? e i)			; nothing but elements are assigned, and by nobody else
  (define known (append words (free-names e)))
  (and (null? (let walk ([e e]) (match e [`(set! ,x . ,_) (if (memq x (free-names `(begin ,@(cdr e)))) (list x) '())] [(? pair?) (append (walk (car e)) (walk (cdr e)))] [_ '()])))
       (andmap (lambda (x) (or (not (symbol? x)) (not (memq x '(total row-total soft bump! halve! top-bump! with-top show display newline lambda make-vector vector-copy array-set! array-dec! array-inc! matmul transpose top)))))
               (flatten e))))
(define (function-of e)
  (define f (name 'h))
  (define args (free-names e))
  (set! lifted (cons `(define (,f ,@args) ,e) lifted))
  `(,f ,@args))
