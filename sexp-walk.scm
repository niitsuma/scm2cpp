#lang racket
;;;; Small walks over S-expressions, and index arithmetic on them, that
;;;; the rewrite passes share.  None knows a form of the language: a
;;;; quoted datum or a binding is walked like anything else, so a pass
;;;; that must tell them apart has a walk of its own.
;;[ja] 書き換えのパスが共有する、S 式の小さな走査と添字の算術。
;;[ja] どれも構文を知らない(quote も束縛も区別しない)ので、区別が要るパスは自前の走査を持つ。

(provide walk-collect subst exchange tree-map plus minus unit-offset)

;; every part of E (E itself, every car and cdr) that F accepts, last
;; one first
;;[ja] e の部分式のうち f が真を返すものを、後ろから順に集める。
(define (walk-collect f e)
  (let loop ([e e] [acc '()])
    (let ([acc (if (f e) (cons e acc) acc)])
      (if (pair? e)
          (loop (cdr e) (loop (car e) acc))
          acc))))

;; E with every part equal to WHAT replaced by FOR
;;[ja] e の中の what と等しい部分をすべて for に置き換える。
(define (subst what for e)
  (cond [(equal? e what) for]
        [(pair? e) (cons (subst what for (car e)) (subst what for (cdr e)))]
        [else e]))

;; E with the names A and B changed for each other
;;[ja] e の中の名前 a と b を入れ替える。束縛もろとも替えるので、片方が内側の別の変数の名前でも取り違えない。
(define (exchange a b e)
  (cond [(eq? e a) b]
        [(eq? e b) a]
        [(pair? e) (cons (exchange a b (car e)) (exchange a b (cdr e)))]
        [else e]))

;; F applied to every form of E, the inner ones first
;;[ja] 内側から順に、すべての式に f を適用する。
(define (tree-map f e)
  (f (if (list? e) (map (lambda (x) (tree-map f x)) e) e)))

;; Index arithmetic, folding numbers: A + B and A - B.
;;[ja] 添字の和と差。数どうしは計算し、0 は消す。
(define (plus a b)
  (cond [(and (number? a) (number? b)) (+ a b)]
        [(eqv? b 0) a] [(eqv? a 0) b]
        [else `(+ ,a ,b)]))
(define (minus a b)
  (cond [(and (number? a) (number? b)) (- a b)]
        [(eqv? b 0) a]
        [(equal? a b) 0]
        [else `(- ,a ,b)]))

;; IX as S*K + D, S = 1 or -1 and D free of K: (S . D), or #f.
;;[ja] 添字 ix を ±k + d(d は k を含まない)の形に分け、(符号 . d) を返す。分けられなければ #f。
(define (unit-offset ix k)
  (define (free? e) (null? (walk-collect (lambda (x) (eq? x k)) e)))
  (cond
    [(eq? ix k) (cons 1 0)]
    [(free? ix) #f]
    [else
     (match ix
       [`(+ ,a ,b)
        (cond [(free? b) (let ([r (unit-offset a k)]) (and r (cons (car r) (plus (cdr r) b))))]
              [(free? a) (let ([r (unit-offset b k)]) (and r (cons (car r) (plus a (cdr r)))))]
              [else #f])]
       [`(- ,a ,b)
        (cond [(free? b) (let ([r (unit-offset a k)]) (and r (cons (car r) (minus (cdr r) b))))]
              [(free? a) (let ([r (unit-offset b k)]) (and r (cons (- (car r)) (minus a (cdr r)))))]
              [else #f])]
       [_ #f])]))

(module+ test
  (require rackunit)
  (check-equal? (walk-collect symbol? '(f a (g a))) '(a g a f))
  (check-equal? (subst '(f x) 'y '(+ (f x) (g (f x)))) '(+ y (g y)))
  (check-equal? (exchange 'i 'j '(range-for (i n) (vector-ref a j))) '(range-for (j n) (vector-ref a i)))
  (check-equal? (tree-map (lambda (e) (if (number? e) (+ e 1) e)) '(+ 1 (* 2 x))) '(+ 2 (* 3 x)))
  (check-equal? (plus 2 3) 5)
  (check-equal? (plus 'a 0) 'a)
  (check-equal? (minus 'a 'a) 0)
  (check-equal? (minus 'a 1) '(- a 1))
  (check-equal? (unit-offset '(+ k 2) 'k) '(1 . 2))
  (check-equal? (unit-offset '(- n (+ k 1)) 'k) '(-1 . (- n 1)))
  (check-false (unit-offset '(* 2 k) 'k))
  (check-false (unit-offset 'n 'k)))
