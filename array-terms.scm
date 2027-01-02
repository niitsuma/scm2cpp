#lang racket
;;;; Products in the array algebra, in whatever way they are written.
;;;;
;;;; A descent with weights asks for sum_i w_i x_ij r_i, and says so in many ways:
;;;;
;;;;   (* (* (row x j) w) r)    (* w (* r (row x j)))    (/ (* (row x j) r) v)    (* (row x j) (/ r v))
;;;;
;;;; the last two where the weights divide; or its step has them, r_i -= d w_i x_ij,
;;;;
;;;;   (scale d (* w (row x j)))    (* (scale d w) (row x j))    (/ (scale d (row x j)) v)
;;;;
;;;; A rule asks here what an expression is the product of, and not for one of these shapes:
;;;;
;;;;   change-in             which array, or which row of it, a form changes, and how;
;;;;   factors               what an expression is the product of, and what it is divided by;
;;;;   quotient-of           such a product as an expression;
;;;;   same-value?           have two expressions one value, whatever the order and the grouping of their
;;;;                         sums and products are?  The digits may differ;
;;;;   amount-and-direction  what an array is changed by as one number times an array;
;;;;   multiples             .. and as a sum of such products;
;;;;   one-number?           is an expression over arrays one number, the same for all elements?
;;;;   extent-of             how many elements has the vector that an expression is?
;;;;[ja] 配列代数の式を、書き方によらず積として読む。重み付きの降下は sum_i w_i x_ij r_i を何通りにも書けるし、重みを更新の側に
;;;;[ja] 掛けることも、割ることもある。規則は個々の形ではなく、ここで「何と何の積か」を聞く。

(provide (struct-out change) change-in change->form
         factors quotient-of same-value? amount-and-direction multiples one-number? extent-of)

;; A form for a loop that changes the elements of an array, or of a row, a column or a fiber of it, one like the other, as
;; (row-dec! a 3 u) does: PART is array, row or col; HOW is set, inc, dec, mul or div; AT has the numbers of the row, and
;; none for the whole array; and BY is the vector expression, or the number, that the elements are given, or changed by.
;;[ja] 配列の全要素、または 1 つの行・列・ファイバーの全要素を、同じように変える形。part は array、row、col、how は代入(set)か四則演算、
;;[ja] at は行などの番号(配列全体なら空)、by は代入する(足す、掛ける)ベクトルの式か数。
(struct change (part how array at by) #:transparent)
(define changing-heads
  (for*/hasheq ([part '(array row col)] [how '(set inc dec mul div)])
    (values (string->symbol (format "~a-~a!" part how)) (cons part how))))
;; the form E as one, or #f: (array-set! a i x) is for one element
(define (change-in e)
  (match e
    [`(,(? symbol? (app (lambda (h) (hash-ref changing-heads h #f)) (cons part how))) ,(? symbol? a) ,at ... ,x)
     (and (eq? (null? at) (eq? part 'array)) (change part how a at x))]
    [_ #f]))
(define (change->form c)
  (match-define (change part how a at x) c)
  `(,(string->symbol (format "~a-~a!" part how)) ,a ,@at ,x))

;; Is the expression E, which the layer is given where an array may stand, one number?  A name is if no shape is declared for it.
;;[ja] 配列を書ける所に書かれた式 E が、全要素に同じ 1 つの数か。宣言のない名前は数。
(define (one-number? e shapes)
  (match e
    [(? symbol?) (not (assq e shapes))]
    [`(,(or '+ '- '* '/) ,es ...) (andmap (lambda (x) (one-number? x shapes)) es)]
    [`(,(or 'row 'col 'slice 'sub 'box 'scale 'matmul 'contract 'transpose) . ,_) #f]
    [_ #t]))

;; The length of the vector E, which is made of rows, columns and vectors that are declared; #f: it is not, or nobody knows
;;[ja] 宣言された行、列、ベクトルから要素ごとの演算で作ったベクトル E の長さ。そうでないか、分からなければ #f。
(define (extent-of e shapes)
  (define (shape a) (match (assq a shapes) [(list _ ns) ns] [_ '()]))
  (define lengths
    (let walk ([e e])
      (match e
        [(? (lambda (e) (one-number? e shapes))) '()]
        [`(row ,(? symbol? (app shape (list ns ... n))) ,is ...) #:when (= (length is) (length ns)) (list n)]
        [`(col ,(? symbol? (app shape (list n ns ...))) ,is ...) #:when (= (length is) (length ns)) (list n)]
        [(? symbol? (app shape (list n))) (list n)]
        [`(scale ,_ ,u) (walk u)]
        [`(,(or '+ '- '* '/) ,es ...) (append-map walk es)]
        [_ '(#f)])))
  (match (remove-duplicates lengths) [(list n) n] [_ #f]))

;; (OVER . UNDER): E is the product of the expressions OVER, divided by that of UNDER, and none of them is a product.
;; A (scale C V) is one, of a number and an array.
(define (factors e)
  (match e
    [`(,(or '* 'scale) ,es ..1)
     (define parts (map factors es))
     (cons (append-map car parts) (append-map cdr parts))]
    [`(/ ,a ,bs ..1)
     (define parts (map factors bs))
     (cons (append (car (factors a)) (append-map cdr parts)) (append (cdr (factors a)) (append-map car parts)))]
    [(or 1 1.0) '(())]
    [_ (list (list e))]))
(define (quotient-of over under)
  (define (product es) (match es ['() 1.0] [(list e) e] [(list* a b more) (product (cons `(* ,a ,b) more))]))
  (if (null? under) (product over) `(/ ,(product over) ,(product under))))

(define (same-value? a b) (or (equal? a b) (equal? (in-one-order a) (in-one-order b))))
;; E with its products and sums spelled in one way: (* OVER UNDER) and (+ PLUS MINUS), each a sorted list
(define (in-one-order e)
  (define (sorted es) (sort (map in-one-order es) string<? #:key (lambda (x) (format "~s" x)) #:cache-keys? #t))
  (match e
    [`(quote ,_) e]
    [`(array-dot ,u ,v) (in-one-order `(array-sum (* ,u ,v)))]
    [`(,(or '* '/ 'scale) ,_ ..1)
     (match (factors e) [(list (list f)) (in-one-order f)] [(cons over under) (list '* (sorted over) (sorted under))])]
    [`(,(or '+ '-) ,_ ..1)
     (match (terms e) [(list (list t)) (in-one-order t)] [(cons plus minus) (list '+ (sorted plus) (sorted minus))])]
    [(? list?) (map in-one-order e)]
    [_ e]))
;; (PLUS . MINUS): what E is the sum of, and what is taken off
(define (terms e)
  (match e
    [`(+ ,es ..1)
     (define parts (map terms es))
     (cons (append-map car parts) (append-map cdr parts))]
    [`(- ,a) (match (terms a) [(cons plus minus) (cons minus plus)])]
    [`(- ,a ,bs ..1)
     (define parts (map terms bs))
     (cons (append (car (terms a)) (append-map cdr parts)) (append (cdr (terms a)) (append-map car parts)))]
    [_ (list (list e))]))

;; The expression E over arrays as a number times an array, (AMOUNT . DIRECTION).  The direction of a number alone, the same
;; for every element, is the vector of ones, %1; the amount of an array alone is 1.0.
;;[ja] 配列を変える式 E を「数 × 配列」に分ける。数だけなら、向きは全要素が 1 のベクトル %1、配列だけなら、数は 1.0。
(define (amount-and-direction e shapes)
  (define (times a b) (cond [(eqv? a 1.0) b] [(eqv? b 1.0) a] [else `(* ,a ,b)]))
  (define (by u v) (cond [(eq? u '%1) v] [(eq? v '%1) u] [else `(* ,u ,v)]))
  (let split ([e e])
    (match e
      [(? (lambda (e) (one-number? e shapes))) (cons e '%1)]
      [`(scale ,c ,u) #:when (not (one-number? u shapes)) (match (split u) [(cons d v) (cons (times c d) v)])]
      [`(* ,a ,b) (match* ((split a) (split b)) [((cons c u) (cons d v)) (cons (times c d) (by u v))])]
      [`(/ ,a ,b)
       (match* ((split a) (split b))
         [((cons c u) (cons d v)) (cons (if (eqv? d 1.0) c `(/ ,c ,d)) (cond [(eq? v '%1) u] [(eq? u '%1) `(/ 1.0 ,v)] [else `(/ ,u ,v)]))])]
      [_ (cons 1.0 e)])))

;; The expression E over arrays as a sum of numbers times vectors, ((SIGN AMOUNT . VECTOR) ..), the signs being 1 and -1;
;; or #f.  WHOLE? says of a vector, or %1, that it may stay as it is: one that may not has to be a sum itself.
;;[ja] 配列の式 E を「数 × ベクトル」の和に分ける。whole? が認めたベクトルはそれ以上分けない。認めないものは、それ自身が和でなければならない。
(define (multiples e shapes whole?)
  (let/ec give-up
    (let split ([e e] [sign 1] [amount 1.0])
      (match-define (cons c u) (amount-and-direction e shapes))
      (define k (cond [(eqv? amount 1.0) c] [(eqv? c 1.0) amount] [else `(* ,amount ,c)]))
      (match u
        [(? whole?) (list (list* sign k u))]
        [`(+ ,es ..1) (append-map (lambda (e) (split e sign k)) es)]
        [`(- ,e) (split e (- sign) k)]
        [`(- ,e ,es ..1) (append (split e sign k) (append-map (lambda (e) (split e (- sign) k)) es))]
        [_ (give-up #f)]))))

(module+ test
  (require rackunit)
  ;; the forms that change an array
  (for ([form '((array-set! a (scale 2.0 b)) (row-dec! m 1 u) (col-mul! t i 0 2.0) (array-div! a 4.0))]
        [c (list (change 'array 'set 'a '() '(scale 2.0 b)) (change 'row 'dec 'm '(1) 'u) (change 'col 'mul 't '(i 0) 2.0) (change 'array 'div 'a '() 4.0))])
    (check-equal? (change-in form) c)
    (check-equal? (change->form c) form))
  (for ([form '((array-set! a 1 2.0) (row-inc! m u) (vector-set! a 0 1) (array-gather! a b c) (row m 1) ((f a) b) a)]) (check-false (change-in form)))
  (check-equal? (factors '(* (* (row x j) w) (/ r (* v (/ 2.0 u))))) '(((row x j) w r u) v 2.0))
  (check-equal? (factors '(scale 1.0 (/ 1.0 w))) '(() w))
  (check-equal? (factors '(+ a b)) '(((+ a b))))
  (check-equal? (quotient-of '(a b c) '()) '(* (* a b) c))
  (check-equal? (quotient-of '() '(w)) '(/ 1.0 w))
  (check-equal? (quotient-of '(a) '(v w)) '(/ a (* v w)))
  ;; one value
  (define-syntax-rule (check-same [a b] ...) (begin (check-true (same-value? 'a 'b)) ...))
  (define-syntax-rule (check-other [a b] ...) (begin (check-false (same-value? 'a 'b)) ...))
  (check-same [(array-sum (* (* (row x j) w) (row x k))) (array-dot (row x k) (* (row x j) w))]
              [(* x (/ r (* w w))) (/ (/ (* r x) w) w)] [(scale c (- u (+ v w))) (* (- (- u w) v) c)] [(* 1.0 x) x]
              [(/ a (/ b c)) (/ (* a c) b)] [(- a (- b c)) (+ (- c b) a)])
  (check-other [(* x (/ r w)) (* x r)] [(/ x r) (/ r x)] [(- a b) (- b a)] [(* x x) x] [(array-sum (row x j)) (array-sum (row x k))]
               [(vector-ref a i) (vector-ref i a)])
  ;; a number times an array
  (define shapes '((x (p n)) (r (n)) (w (n)) (m (p))))
  (define-syntax-rule (check-split [e a d] ...) (begin (check-equal? (amount-and-direction 'e shapes) '(a . d)) ...))
  (check-split [(scale d (row x j)) d (row x j)] [d d %1] [(row x j) 1.0 (row x j)]
               [(scale d (* w (row x j))) d (* w (row x j))] [(* (scale d w) (row x j)) d (* w (row x j))]
               [(/ (scale d (row x j)) w) d (/ (row x j) w)] [(* (vector-ref m j) (/ (scale 2.0 w) 3.0)) (* (vector-ref m j) (/ 2.0 3.0)) w]
               [(/ d w) d (/ 1.0 w)] [(scale d unknown) 1.0 (scale d unknown)] [(scale d (- (row x j) (vector-ref m j))) d (- (row x j) (vector-ref m j))])
  ;; a sum of such
  (define (split e whole?) (multiples e shapes whole?))
  (define (fixed? u) (match u [(or 'r '%1 `(row x ,_)) #t] [_ #f]))
  (check-equal? (split '(- (scale s r) (scale d (row x j))) fixed?) '((1 s . r) (-1 d . (row x j))))
  (check-equal? (split '(- r (scale 0.5 (- (scale lam r) (* rho (row x j))))) fixed?) '((1 1.0 . r) (-1 (* 0.5 lam) . r) (1 (* 0.5 rho) . (row x j))))
  (check-equal? (split '(- (- r (scale d (row x j))) (* 0.25 d)) fixed?) '((1 1.0 . r) (-1 d . (row x j)) (-1 (* 0.25 d) . %1)))
  (check-equal? (split '(scale d (- (row x j) (row x 0))) pair?) '((1 d . (- (row x j) (row x 0)))))
  (check-false (split '(- (* r w) (scale d (row x j))) fixed?))
  ;; the lengths
  (define-syntax-rule (check-extents [e n] ...) (begin (check-equal? (extent-of 'e shapes) 'n) ...))
  (check-extents [(row x j) n] [(col x i) p] [w n] [(* (scale 2.0 w) (- (row x j) (vector-ref m j))) n] [(* w m) #f] [(* d 2.0) #f] [x #f] [(slice w 0 k) #f]))
