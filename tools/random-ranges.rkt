#lang racket
;;;; Sums over parts of arrays, in loops, for random-programs.rkt: its kind ranges.
;;;;
;;;; A function adds up windows, beginnings, boxes and rows of what it is given.  Each sum
;;;; is written in one of the ways there are to write one, and stands in loops that move a
;;;; window along, that count up, or down, as far as the loop around them says, or that run
;;;; no round.  Where a part
;;;; begins and ends comes from the loops' indices, from what is named on the way, out of a
;;;; vector, or from a function that counts its calls; and now and then a loop writes the
;;;; array that it adds up, by one name or another.  The translator may read such sums from
;;;; a table that it makes before the loop (rewrite-rangefold.scm): it must not come to
;;;; anything there that the program does not come to.  In a loop without a round, and
;;;; behind a test that is false, there are elements that do not exist and divisions by 0.
;;;; The numbers are multiples of 1/4, so the order of the additions does not matter.  In
;;;; some programs each array of reals has a NaN, an infinity or a very large number in it:
;;;; the sums of the others must not suffer from that.
;;[ja] random-programs.rkt の種類 ranges: 配列の一部を、ループの中で何度も足すプログラム。和の書き方はいろいろあり、
;;[ja] 区間の端は、ループの添字、途中で付けた名前、ベクタの要素、呼んだ回数を数える関数などから来る。翻訳器はこういう和を、
;;[ja] ループの手前で作る表から読むことがある(rewrite-rangefold.scm)。そのとき、元のプログラムが計算しないものを計算しては
;;[ja] ならない。それを見るために、1 度も回らないループや成り立たない条件の中に、範囲の外の要素や 0 での割り算も書く。
;;[ja] 数は 1/4 の倍数なので、足す順を変えても和は変わらない。プログラムによっては、実数の配列のどれにも NaN、無限大、非常に大きい数のどれかを混ぜる。
;;[ja] それを含まない和は、そのせいで変わってはならない。

(require "random-choice.rkt")
(provide sums-of-ranges)

;; An integer expression and the least and the largest that it can be: what is
;; read must be there, however the loops around it run.
(struct num (e lo hi))
(define (exactly k) (num k k k))
;; What there is to name: the integers, as nums; the vectors, as (name length type);
;; the matrices, as (name rows columns type); the type is int or real.  The windows that
;; the loops around move along, as (from to length).  WILD?: no round comes here.
(struct env (ints vecs mats windows wild?))
(define (with-int s x lo hi) (struct-copy env s [ints (cons (num x lo hi) (env-ints s))]))

(define helpers
  '((define calls 0)
    (define (asked x) (set! calls (+ calls 1)) x)
    (define (moderate x) (if (and (< -1e6 x) (< x 1e6)) x 7.0))
    (define (poke! a k x) (vector-set! a k (+ (vector-ref a k) x)))))
(define lens-length 6)                  ; lens: a vector of 0 to 4
(define out-length 12)

;; an integer expression, D deep at most
(define (an-integer s d)
  (define (again) (an-integer s (- d 1)))
  (define deep (if (> d 0) 1 0))
  (define (two op lo hi) (let ([a (again)] [b (again)]) (num `(,op ,(num-e a) ,(num-e b)) (lo a b) (hi a b))))
  (choose [7 (one-of (env-ints s))]
          [2 (exactly (random 6))]
          [(* deep 4) (two '+ (lambda (a b) (+ (num-lo a) (num-lo b))) (lambda (a b) (+ (num-hi a) (num-hi b))))]
          [(* deep 3) (two '- (lambda (a b) (- (num-lo a) (num-hi b))) (lambda (a b) (- (num-hi a) (num-lo b))))]
          [deep (two 'max (lambda (a b) (max (num-lo a) (num-lo b))) (lambda (a b) (max (num-hi a) (num-hi b))))]
          [deep (two 'min (lambda (a b) (min (num-lo a) (num-lo b))) (lambda (a b) (min (num-hi a) (num-hi b))))]
          [deep (let ([a (again)] [k (+ 2 (random 2))]) (num `(quotient ,(num-e a) ,k) (quotient (num-lo a) k) (quotient (num-hi a) k)))]
          [deep (let ([a (again)]) (num `(* 2 ,(num-e a)) (* 2 (num-lo a)) (* 2 (num-hi a))))]
          [deep (let ([v (one-of (env-vecs s))]) (num `(vector-length ,(first v)) (second v) (second v)))]
          [(* 2 deep) (num `(vector-ref lens ,(num-e (between 0 (- lens-length 1) s))) 0 4)]
          [deep (let ([a (again)]) (num `(asked ,(num-e a)) (num-lo a) (num-hi a)))]
          [(if (env-wild? s) 4 0) (num (pick '(vector-ref lens 100000000) '(quotient 20 z) '(vector-length (vector-ref m 100000000))) 1 4)]))
;; ... from LO to HI
(define (between lo hi s)
  (let loop ([tries 15])
    (define a (an-integer s 2))
    (cond [(<= lo (num-lo a) (num-hi a) hi) a]
          [(> tries 0) (loop (- tries 1))]
          [(chance 0.5) (num `(max ,lo (min ,hi ,(num-e a))) lo hi)]
          [else (exactly (+ lo (random (+ 1 (- hi lo)))))])))

;; A part of 0 .. LENGTH: (INSIDE LO HI ORDERED? S), LO and HI expressions, LO not
;; above HI if ORDERED?, in the scope S; the names that it takes stand around the result.
(define (a-range length s inside)
  (define windows (filter (lambda (w) (= (third w) length)) (env-windows s)))
  (choose
   [(if (null? windows) 0 12) (match (one-of windows) [(list lo hi _) (inside lo hi #t s)])]
   [6 (let* ([lo (between 0 length s)] [w (between 0 (- length (num-hi lo)) s)]) ; a window
        (inside (num-e lo) (if (eqv? 0 (num-e lo)) (num-e w) `(+ ,(num-e lo) ,(num-e w))) #t s))]
   [3 (inside 0 (num-e (between 0 length s)) #t s)]
   [1 (inside (num-e (between 0 length s)) length #t s)]
   [1 (inside 0 length #t s)]
   [2 (let* ([k (random (+ 1 length))] [lo (between 0 k s)] [hi (between k length s)]) (inside (num-e lo) (num-e hi) #t s))]
   [3 (let* ([lo (name 'lo)] [hi (name 'hi)] [a (an-integer s 2)] [b (an-integer s 2)] ; clipped
             [s2 (with-int s lo (max 0 (num-lo a)) (max 0 (num-hi a)))] [s2 (with-int s2 hi (min length (num-lo b)) (min length (num-hi b)))])
        `(let* ((,lo (max 0 ,(num-e a))) (,hi (min ,length ,(num-e b)))) ,(inside lo hi #f s2)))]
   [2 (let* ([h (name 'h)] [a (between 0 length s)] [s2 (with-int s h (num-lo a) (num-hi a))] [rest (- length (num-hi a))]) ; a name for an end
        (define-values (lo hi) (if (chance 0.5) (values 0 h) (values h (let ([w (between 0 rest s2)]) `(+ ,h ,(num-e w))))))
        (if (chance 0.6)
            `(let ((,h ,(num-e a))) ,(inside lo hi #t s2))
            `(let () (define ,h ,(num-e a)) ,(inside lo hi #t s2))))]))

;; the sum of (AT K) for K from LO to HI, from the value ZERO
(define (a-sum lo hi ordered? at zero)
  (define-values (k a loop end) (values (name 'k) (name 's) (name 'sum) (if ordered? (pick '= '>=) '>=)))
  (define (+x x) (if (chance 0.8) `(+ ,a ,x) `(+ ,x ,a)))
  (choose [3 `(let ,loop ((,k ,lo) (,a ,zero)) (if (,end ,k ,hi) ,a (,loop (+ ,k 1) ,(+x (at k)))))]
          [1 `(let ,loop ((,k ,lo) (,a ,zero)) (if (< ,k ,hi) (,loop (+ ,k 1) ,(+x (at k))) ,a))]
          [2 `(do ((,k ,lo (+ ,k 1)) (,a ,zero ,(+x (at k)))) ((,end ,k ,hi) ,a))]
          [3 `(let ((,a ,zero)) (do ((,k ,lo (+ ,k 1))) ((,end ,k ,hi)) (set! ,a ,(+x (at k)))) ,a)]
          [2 `(for/sum ((,k (in-range ,lo ,hi))) ,(at k))]
          [1 `(for/fold ((,a ,zero)) ((,k (in-range ,lo ,hi))) ,(+x (at k)))]))
(define (zero type) (if (eq? type 'int) 0 0.0))

;; Are there elements that are no numbers, or far too large?  The sums that they are in count as 7 then (MODERATE), so that
;; what is made of all the sums still tells about the others.
(define strange? (make-parameter #f))
(define strange-numbers '(+nan.0 +inf.0 -inf.0 1e18 1e300))

;; a sum over a part of a vector, or of a matrix; TYPE of its elements
(define (sum-of-part type s)
  (if (and (strange?) (eq? type 'real)) `(moderate ,(plain-sum-of-part type s)) (plain-sum-of-part type s)))
(define (plain-sum-of-part type s)
  (define (of-type l) (filter (lambda (a) (eq? (last a) type)) l))
  (if (chance 0.55)
      (match (one-of (of-type (env-vecs s)))
        [(list v length _)
         (a-range length s
           (lambda (lo hi ordered? s)
             (choose [3 (a-sum lo hi ordered? (lambda (k) `(vector-ref ,v ,k)) (zero type))]
                     [1 (let ([a (name 's)] [k (name 'k)] [x (if (chance 0.5) v (name 'x))]) ; a name for the element, that of the vector in some
                          `(let ((,a ,(zero type)))
                             (do ((,k ,lo (+ ,k 1))) ((,(if ordered? '= '>=) ,k ,hi)) (let ((,x (vector-ref ,v ,k))) (set! ,a (+ ,a ,x))))
                             ,a))]
                     [1 `(,(if (eq? type 'int) 'sum-i 'sum-r) ,v ,lo ,hi)]
                     [1 (let ([d (num-e (an-integer s 1))]) ; the subscript K + D, or D - K
                          (if (chance 0.5)
                              (a-sum `(- ,lo ,d) `(- ,hi ,d) ordered? (lambda (k) `(vector-ref ,v (+ ,k ,d))) (zero type))
                              (a-sum `(+ (- ,d ,hi) 1) `(+ (- ,d ,lo) 1) ordered? (lambda (k) `(vector-ref ,v (- ,d ,k))) (zero type))))]
                     [1 (a-sum lo hi ordered? (lambda (k) (pick `(* 2 (vector-ref ,v ,k)) `(* (vector-ref ,v ,k) (vector-ref ,v ,k)))) (zero type))])))])
      (match (one-of (of-type (env-mats s)))
        [(list m rows columns _)
         (a-range rows s
           (lambda (r0 r1 by-rows? s)
             (a-range columns s
               (lambda (c0 c1 by-columns? s) (sum-of-box m r0 r1 by-rows? c0 c1 by-columns? type)))))])))
(define (sum-of-box m r0 r1 by-rows? c0 c1 by-columns? type)
  (define z (zero type))
  (define (rows at [z z]) (a-sum r0 r1 by-rows? at z))
  (define (columns at [z z]) (a-sum c0 c1 by-columns? at z))
  (define (at r c) `(vector-ref (vector-ref ,m ,r) ,c))
  (define-values (r c a b row) (values (name 'r) (name 'c) (name 's) (name 't) (name 'row)))
  (choose [2 (rows (lambda (r) (columns (lambda (c) (at r c)))))]
          [1 (columns (lambda (c) (rows (lambda (r) (at r c)))))]
          [1 (rows (lambda (r) `(let ((,row (vector-ref ,m ,r))) ,(columns (lambda (c) `(vector-ref ,row ,c))))))]
          [1 `(,(if (eq? type 'int) 'box-i 'box-r) ,m ,r0 ,r1 ,c0 ,c1)]
          [2 `(for*/sum ((,r (in-range ,r0 ,r1)) (,c (in-range ,c0 ,c1))) ,(at r c))]
          [3 `(let ((,a ,z))           ; one variable for all
                ,(let ([by-row `(do ((,r ,r0 (+ ,r 1))) ((>= ,r ,r1)))] [by-column `(do ((,c ,c0 (+ ,c 1))) ((>= ,c ,c1)))] [add `(set! ,a (+ ,a ,(at r c)))])
                   (if (chance 0.6) `(,@by-row (,@by-column ,add)) `(,@by-column (,@by-row ,add))))
                ,a)]
          [2 `(let outer ((,r ,r0) (,a ,z)) ; each loop hands it to the next
                (if (>= ,r ,r1) ,a (outer (+ ,r 1) (let inner ((,c ,c0) (,b ,a)) (if (>= ,c ,c1) ,b (inner (+ ,c 1) (+ ,b ,(at r c))))))))]))

;; a loop around what INSIDE makes, a list of statements, in its scope
(define (a-loop s inside)
  (define-values (i go lo) (values (name 'i) (name 'go) (between 0 3 s)))
  (define hi (between (+ (num-hi lo) (pick 0 4 4)) (+ 16 (num-hi lo)) s))
  (define end (if (chance 0.15) `(asked ,(num-e hi)) (num-e hi)))
  (define (body) (inside (with-int s i (num-lo lo) (max (num-lo lo) (- (num-hi hi) 1)))))
  (choose [8 (match-let* ([(num n length _) (one-of (take-right (env-ints s) 3))] ; a window from one end to the other
                          [w (between 1 (max 1 (quotient length (pick 1 2 2))) s)]
                          [s2 (with-int s i 0 (- length (num-lo w)))]
                          [body (inside (struct-copy env s2 [windows (cons (list i `(+ ,i ,(num-e w)) length) (env-windows s))]))])
               (choose [3 `(do ((,i 0 (+ ,i 1))) ((> (+ ,i ,(num-e w)) ,n)) ,@body)]
                       [1 `(do ((,i 0 (+ ,i 1))) ((= ,i (- (+ ,n 1) ,(num-e w)))) ,@body)]
                       [1 `(let ,go ((,i 0)) (if (<= (+ ,i ,(num-e w)) ,n) (begin ,@body (,go (+ ,i 1)))))]))]
          [6 `(do ((,i ,(num-e lo) (+ ,i 1))) ((,(pick '= '= '>=) ,i ,end)) ,@(body))]
          [2 `(let ,go ((,i ,(num-e lo))) (if (< ,i ,end) (begin ,@(body) (,go (+ ,i 1)))))]
          [1 `(do ((,i (- ,(num-e hi) 1) (- ,i 1))) ((< ,i ,(num-e lo))) ,@(body))]
          [1 `(do ((,i ,(num-e lo) (+ ,i 2))) ((>= ,i ,end)) ,@(body))]
          [2 (let ([s (struct-copy env (with-int s i 0 3) [wild? #t])]) ; no round
               `(do ((,i 0 (+ ,i 1))) ((= ,i z)) ,@(inside s)))]))

(define (statement d s)
  (define (more [s s]) (for/list ([_ (+ 1 (random 2))]) (statement (- d 1) s)))
  (define deep (if (> d 0) 1 0))
  (define (add-up type) (let ([t (if (eq? type 'int) 'ti 'tr)]) `(set! ,t (+ ,t ,(sum-of-part type s)))))
  (define (a-write)
    (match-define (list v length type) (one-of (env-vecs s)))
    (define k (num-e (between 0 (- length 1) s)))
    (define x (if (eq? type 'int) (random 4) (pick 0.25 0.5 1.5)))
    (choose [2 `(vector-set! ,v ,k ,x)] [1 `(poke! ,v ,k ,x)] [1 (let ([a (name 'a)]) `(let ((,a ,v)) (vector-set! ,a ,k ,x)))]))
  (choose [(if (> d 1) 2 6) (add-up 'real)]
          [(if (> d 1) 2 6) (add-up 'int)]
          [2 `(vector-set! out ,(num-e (between 0 (- out-length 1) s)) ,(sum-of-part 'real s))]
          [(if (chance 0.3) 1 0) (a-write)]
          [(* 9 deep) (a-loop s more)]
          [deep `(if (> ,(num-e (an-integer s 1)) ,(random 4)) (begin ,@(more)))]
          [deep `(if (> z 0) (begin ,@(more (struct-copy env s [wild? #t]))))]
          [(* 2 deep) (let ([h (name 'h)] [a (an-integer s 2)])
                        (define inside (more (with-int s h (num-lo a) (num-hi a))))
                        (if (chance 0.6) `(let ((,h ,(num-e a))) ,@inside) `(let () (define ,h ,(num-e a)) ,@inside)))]
          [deep (match-let ([(list m rows columns type) (one-of (env-mats s))] [row (name 'row)]) ; a row is a vector
                  `(let ((,row (vector-ref ,m ,(num-e (between 0 (- rows 1) s)))))
                     ,@(more (struct-copy env s [vecs (cons (list row columns type) (env-vecs s))]))))]))

(define (sums-of-ranges count depth)
  (parameterize ([strange? (chance 0.25)]) (program count depth)))
(define (program count depth)
  (define-values (n rows columns) (values (pick 10 12 16) (pick 4 6 8) (pick 5 7 9)))
  (define (helper type)
    (define (called i r) (if (eq? type 'int) i r))
    (define (element-of a) (lambda (k) `(vector-ref ,a ,k)))
    `((define (,(called 'sum-i 'sum-r) a lo hi) ,(a-sum 'lo 'hi #f (element-of 'a) (zero type)))
      (define (,(called 'box-i 'box-r) a r0 r1 c0 c1) ,(a-sum 'r0 'r1 #f (lambda (r) (a-sum 'c0 'c1 #f (element-of `(vector-ref a ,r)) (zero type))) (zero type)))))
  (define inside
    (env (list (num 'w 1 4) (num 'n n n) (num 'nr rows rows) (num 'nc columns columns)) ; the lengths last
         `((iv ,n int) (rv ,n real)) `((im ,rows ,columns int) (m ,rows ,columns real)) '() #f))
  (define fs
    (for/list ([i count])
      `(define (,(string->symbol (format "f~a" i)) iv rv im m lens out n nr nc w z)
         (let ((ti 0) (tr 0.0))
           ,(a-loop inside (lambda (s) (for/list ([_ (+ 1 (random 2))]) (statement (- depth 1) s))))
           (display ti) (display " ") (display tr) (display " ")
           tr))))
  (define (filled kind length element)
    `(let ((a (make-vector ,length ,(if (eq? kind 'int) 0 0.0)))) (do ((i 0 (+ i 1))) ((= i ,length)) (vector-set! a i ,element)) a))
  (define (matrix kind element)
    `(let ((b (make-vector ,rows (make-vector ,columns ,(if (eq? kind 'int) 0 0.0)))))
       (do ((j 0 (+ j 1))) ((= j ,rows)) (vector-set! b j ,(filled kind columns element)))
       b))
  ;; one in the first half of each array of reals, so that there are sums behind it, and perhaps another one
  (define strange-places
    (if (strange?)
        (let ([early (lambda (l) (random (quotient l 2)))] [put (lambda (v i) `(vector-set! ,v ,i ,(one-of strange-numbers)))])
          `(,(put 'rv (early n)) ,(put `(vector-ref m ,(early rows)) (early columns))
            ,@(if (chance 0.3) (list (if (chance 0.5) (put 'rv (random n)) (put `(vector-ref m ,(random rows)) (random columns)))) '())))
        '()))
  `(,@helpers ,@(helper 'int) ,@(helper 'real)
    ,@fs
    (define (main)
      (let* ((iv ,(filled 'int n '(remainder (* i 7) 13))) (rv ,(filled 'real n '(* 0.25 (remainder (* i 5) 11))))
             (im ,(matrix 'int '(remainder (+ (* i 3) (* j 5)) 7))) (m ,(matrix 'real '(* 0.5 (remainder (+ i (* j 4)) 9))))
             (lens ,(filled 'int lens-length '(remainder (* i 3) 5))) (out ,(filled 'real out-length '(* 0.25 i))))
        ,@strange-places
        ,@(append*
           (for/list ([f fs])
             `((display (,(caadr f) iv rv im m lens out ,n ,rows ,columns ,(+ 1 (random 4)) 0))
               (display " ") (display (sum-r out 0 ,out-length)) (newline))))
        (display calls) (newline)
        0))))
