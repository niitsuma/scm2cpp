#lang racket
;;;; Kernels made at random, for random-programs.rkt: functions that say the
;;;; shapes of their arrays and sweep over them, what --derive rewrites.
;;;;
;;;; Every function has the sweep of a coordinate descent, by rows of X or by
;;;; columns, on a scratch vector or on the rows of a scratch matrix, or loops
;;;; that make tables, of a design matrix or of a series, and beside it
;;;; statements that a derivation has to respect: somebody reads the scratch
;;;; again, in another way, a second name, a function or a closure writes what a
;;;; table was made of, a loop goes over a part of an axis.  Half of the functions
;;;; have no such statement, and most of the others none among the loops, so that
;;;; many are derived.  In some the shape of an array is said only around the loops,
;;;; or where a vector is made, or all of them in an arm of a test or in a loop.  There may be two
;;;; sweeps: in one loop or in two, in the arms of a test, along one matrix or two, and a loop that
;;;; starts them again from Y.  The elements of the scratch may have weights, or be what is missing
;;;; from a vector, and what a step goes along is not always the row: it may be without its mean, over a
;;;; number of its own, or squared.  All of the scratch may be multiplied by a
;;;; number, between two sweeps or in a step.
;;;;
;;;; The sizes are small, P below N, for the derived branch to be the one that
;;;; runs, a few times larger, as the tables of a series need, and the numbers are such
;;;; that sums come out exact in any order.
;;[ja] 乱数で作るカーネル。配列の形を宣言し、座標降下の掃引(X の行ごと、または列ごと。作業配列はベクトルか、
;;[ja] 行列の各行)か、設計行列や系列から表を作るループを持つ関数を作る。まわりには、導出が守らなければならない文を
;;[ja] 置く: 作業配列を別の読み方で読む、表の材料を別の名前・関数・クロージャが書く、軸の一部だけを回る、など。
;;[ja] 導出される関数も多く残るように、半分の関数にはそうした文がなく、残りの多くもループの中には置かない。
;;[ja] 配列の形を、ループのまわりか、ベクトルを作る場所だけで、または条件の枝やループの中で宣言する関数もある。
;;[ja] 掃引は 2 つのこともある: 1 つのループの中、続けて 2 つのループ、条件の 2 つの枝、1 つまたは 2 つの行列に沿って、
;;[ja] さらに y からやり直す外側のループの中。作業配列の要素に重みがあること、あるベクトルとの差として使われることもある。1 歩が沿う
;;[ja] のは行そのものとは限らず、平均を引いた行、行ごとの数で割った行、2 乗した行のこともある。作業配列の全体を、掃引のあいだや
;;[ja] 1 歩の中で定数倍することもある。
;;[ja] 大きさは P < N(導出した側の枝が動く)で、ときどき、系列の表が使われるだけの大きさにする。値は足す順序によらず正確に求まるものにしてある。

(require "random-choice.rkt")
(provide kernels kernel-names)

;; What a statement may name: the vectors of N and of P numbers, the scalars
;; that may be set, and the indices, each with what it runs over (n or p).
;; ODD: may a statement do what the text of the loops does not show?
;;[ja] 文の中で使える名前。odd は「文面から見えないこと」(別名、クロージャなど)をしてよいか。
(struct scope (ns ps scalars indices odd))
(define (with s #:n [n #f] #:p [p #f] #:scalar [x #f] #:index [i #f])
  (define (add new old) (if new (cons new old) old))
  (scope (add n (scope-ns s)) (add p (scope-ps s)) (add x (scope-scalars s)) (add i (scope-indices s)) (scope-odd s)))

(define N 5)
(define P 3)
(define by-rows? #t)                    ; is X the P rows of N, or the N rows of P?
(define xk-by-rows? #f)                 ; is XK the 2 rows of N, or the N rows of 2?
(define local '())                      ; the vectors that the function makes itself

(define (size l) (if (eq? l 'n) N P))
(define (vector-of l s) (one-of (if (eq? l 'n) (scope-ns s) (scope-ps s))))
(define (index l s)                     ; an index into a vector of L numbers
  (define is (filter (lambda (i) (or (eq? (cdr i) l) (and (eq? l 'n) (eq? (cdr i) 'p)))) (scope-indices s)))
  (if (or (null? is) (chance 0.4)) (random (size l)) (car (one-of is))))
(define (length-of) (pick 'n 'p))
(define (constant) (pick 0.5 1.0 2.0 -1.0 0.25 3.0))
(define (x-at j i) (if by-rows? `(vector-ref x (+ (* ,j n) ,i)) `(vector-ref x (+ (* ,i p) ,j))))
(define (xk-place a i) (if xk-by-rows? `(+ (* ,a n) ,i) `(+ (* ,i 2) ,a)))
(define (count-to i l . body) `(do ((,i 0 (+ ,i 1))) ((= ,i ,l)) ,@body))
(define (most-of l) (if (chance 0.04) `(- ,l 1) l))      ; the end of a loop over an axis

(define helpers
  '((define (soft z t) (if (> z t) (- z t) (if (< z (- 0.0 t)) (+ z t) 0.0)))
    (define (bump! v k x) (vector-set! v k (+ (vector-ref v k) x)) x)
    (define (halve! v l) (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (* 0.5 (vector-ref v i)))))
    (define (top-bump! k) (vector-set! top k (+ (vector-ref top k) 1.0)) 0.5)
    (define (total v l) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i l)) (set! s (+ s (vector-ref v i)))) s))
    (define (row-total v a l) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i l)) (set! s (+ s (* (exact->inexact (+ i a)) (vector-ref v i))))) s))
    (define (with-top l) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i l)) (set! s (+ s (vector-ref top i)))) s))
    (define (show v l) (do ((i 0 (+ i 1))) ((= i l)) (display " ") (display (vector-ref v i))) (newline))))

;; A number, from what is there; one element, of a loop over I, is the same.
(define (value d s)
  (define (sub) (value (- d 1) s))
  (define l (length-of))
  (if (or (<= d 0) (chance 0.4))
      (choose [1 (constant)]
              [2 (one-of (scope-scalars s))]
              [4 `(vector-ref ,(vector-of l s) ,(index l s))]
              [1 `(vector-ref g (+ (* ,(index 'p s) p) ,(index 'p s)))]
              [1 (x-at (index 'p s) (index 'n s))])
      (choose [3 `(,(pick '+ '+ '-) ,(sub) ,(sub))]
              [2 `(* ,(pick 0.5 0.25 -1.0) ,(sub))]
              [1 `(if (> ,(sub) ,(constant)) ,(sub) ,(sub))]
              [1 `(total ,(vector-of l s) ,l)]
              [1 `(row-total ,(vector-of l s) ,(index 'p s) ,l)]
              [(if (scope-odd s) 2 0) (pick `(with-top p) `(bump! ,(vector-of l s) ,(index l s) ,(constant)) `(top-bump! ,(index 'p s)))])))
(define (count! e) `(set! tot (+ (* 0.5 tot) ,e)))

;; Loops over whole vectors, and those that make a table.
(define (loop s)
  (define l (length-of))
  (define i (name 'i))
  (define j (name 'j))
  (define acc (name 'acc))
  (define v (vector-of l s))
  (define u (vector-of l s))
  (define vi `(vector-ref ,v ,i))
  (define ui `(vector-ref ,u ,i))
  (define c (vector-of 'p s))
  (define (summed e) `(let ((,acc 0.0)) ,(count-to i (most-of 'n) `(set! ,acc (+ ,acc ,e))) (vector-set! ,c ,j ,acc)))
  ;; a factor, which may count how often it is asked for
  (define (factor x) (if (chance 0.1) `(bump! ,(vector-of l s) ,(index l s) ,(constant)) x))
  (choose
   [2 (count-to i (most-of l) `(vector-set! ,v ,i ,(pick `(* ,(factor 0.5) ,ui) `(* ,vi ,(factor 0.5)) `(- ,vi ,ui) `(+ ,ui ,(one-of (scope-scalars s))) `(+ ,vi (* ,(factor 0.25) ,ui)))))]
   [1 (count-to i l `(vector-set! ,v ,i ,(value 2 (with s #:index (cons i l)))))]
   [2 (count-to i l `(set! tot (+ tot ,(pick ui `(* 0.5 (* ,vi ,ui)) `(* ,(factor (one-of (scope-scalars s))) ,ui)))))]
   ;; an update by a sum that each element asks for, which may be the same for all of them
   [1 (let ([sum (pick `(for/sum ((,j (in-range n))) (vector-ref ,(vector-of 'n s) ,j))
                       `(let ((,acc 0.0)) ,(count-to j 'n `(set! ,acc (+ ,acc ,(x-at (pick 0 '(- p 1)) j)))) ,acc))])
        (count-to i l `(vector-set! ,v ,i (,(pick '+ '-) ,vi (* ,(pick 0.125 ui) ,sum)))))]
   ;; a matrix by one index, all of it or the first elements
   [1 (let ([xi `(vector-ref x ,i)])
        (if (chance 0.5)
            (count-to i (pick 'n 'p '(* p n)) `(vector-set! x ,i ,(pick `(* ,xi 0.5) `(+ ,xi 1.0))))
            (count-to i l (pick `(vector-set! x ,i (+ ,xi ,ui)) `(set! tot (+ tot (* ,xi ,ui)))))))]
   ;; the norms of X, the products of its rows with a vector, and with each other
   [2 (count-to j (most-of 'p) (summed `(* ,(x-at j i) ,(x-at j i))))]
   [1 (count-to j (most-of 'p) (summed `(* ,(x-at j i) (vector-ref ,(vector-of 'n s) ,i))))]
   [1 (let* ([k (name 'k)]
             [m (vector-of 'p s)]       ; numbers of the rows, their means, say
             [at (choose [3 x-at] [2 (lambda (j i) `(- ,(x-at j i) (vector-ref ,m ,j)))] [1 (lambda (j i) `(* (vector-ref ,m ,j) ,(x-at j i)))])]
             [term (choose [4 `(* ,(at j i) ,(at k i))] [1 `(* ,(x-at j i) ,(at k i))] [1 `(* 0.5 (* ,(at j i) ,(at k i)))])])
        (count-to j (most-of 'p) (count-to k (most-of 'p) `(let ((,acc 0.0))
                                         ,(count-to i 'n `(set! ,acc (+ ,acc ,term)))
                                         (vector-set! g (+ (* ,j p) ,k) ,acc)))))]
   ;; the norms and the products of the same rows, which IDX may name, one after the other; the products where one may not come to them
   ;;[ja] 同じ行(番号が idx にあることもある)のノルムと積の表を続けて作る。積のほうは、通らないかもしれない場所で作ることもある。
   [1 (let* ([k (name 'k)]
             [row (choose [3 values] [2 (lambda (j) `(vector-ref idx ,j))] [1 (lambda (j) `(vector-ref idx (remainder ,j 2)))])]
             [dot (lambda (a b set!-it) `(let ((,acc 0.0)) ,(count-to i 'n `(set! ,acc (+ ,acc (* ,(x-at (row a) i) ,(x-at (row b) i))))) ,(set!-it acc)))]
             [norms (count-to j 'p (dot j j (lambda (e) `(vector-set! ,c ,j ,e))))]
             [products (count-to j 'p (count-to k 'p (dot j k (lambda (e) `(vector-set! g (+ (* ,j p) ,k) ,e)))))]
             [there (choose [3 products] [2 (count-to (name 't) (pick 'rounds '(vector-ref idx 1)) products)] [1 `(if (> ,(value 0 s) ,(constant)) ,products ,(count! 0.5))])])
        (pick `(begin ,norms ,there) `(begin ,there ,norms) `(begin ,norms ,(count! `(vector-ref ,c ,(index 'p s))) ,there)))]
   ;; those added to what the table has already, a column of X after another
   [1 (let* ([k (name 'k)] [at `(+ (* ,j p) ,k)])
        (count-to i (most-of 'n)
                  (count-to j 'p (count-to k 'p `(vector-set! g ,at (,(pick '+ '-) (vector-ref g ,at) (* ,(x-at j i) ,(x-at k i))))))))]
   ;; a table by a part of its rows, or of its elements
   [1 (let ([k (name 'k)])
        (count-to j 'p (count-to k (pick 'p `(+ ,j 1) j) `(vector-set! g (+ (* ,j p) ,k) ,(value 1 (with s #:index (cons j 'p)))))
                  `(vector-set! ,c ,j (vector-ref g (+ (* ,j p) ,(pick 0 j `(- p 1)))))))]
   ;; windows, which may be empty
   [2 (let ([k (name 'k)] [w (vector-of 'n s)] [from (vector-of 'n s)])
        (count-to i 'n `(vector-set! ,w ,i (for/sum ((,k ,(pick `(in-range ,i (min n (+ ,i 2))) `(in-range 0 ,i) `(in-range ,i (- n ,i)) `(in-range (min ,i 2) n))))
                                                    (vector-ref ,from ,k)))))]))

(define (statements k d s) (for/list ([_ k]) (statement d s)))
(define (statement d s)
  (define (sub [s s]) (statement (- d 1) s))
  (define l (length-of))
  (define v (vector-of l s))
  (define odd (if (scope-odd s) 1 0))
  (define (named x [s s]) (if (eq? l 'n) (with s #:n x) (with s #:p x)))
  (if (or (<= d 0) (chance 0.5))
      (choose [4 (loop s)]
              [2 `(vector-set! ,v ,(index l s) ,(value 1 s))]
              [2 (count! (value 1 s))]
              [1 `(set! ,(one-of (scope-scalars s)) ,(value 1 s))]
              [1 `(halve! ,v ,l)]
              [1 `(bump! ,v ,(index l s) ,(constant))]
              [odd `(begin (display ,(value 0 s)) (display " "))]
              [odd `(top-bump! ,(index 'p s))])
      (choose
       [2 `(if (> ,(value 1 s) ,(constant)) ,(sub) ,(sub))]
       [2 `(begin ,(sub) ,(sub))]
       [2 (let ([x (name 'z)]) `(let ((,x ,(value 1 s))) ,(sub (with s #:scalar x)) ,(sub (with s #:scalar x))))]
       [1 (let ([j (name 'j)]) (count-to j l (sub (with s #:index (cons j l)))))]
       ;; another name for a vector, or a new one
       [(* 3 odd) (let ([x (name 'v)]) `(let ((,x ,v)) ,(sub (named x)) ,(sub (named x))))]
       [odd (let ([x (name 'v)]) `(let ((,x ,(if (eq? l 'n) '(vector-ref m 0) v))) ,(sub (named x)) ,(sub)))]
       [odd (let ([x (name 'v)]) `(let ((,x (make-vector ,l ,(constant)))) ,(sub (named x)) ,(count! `(total ,x ,l))))]
       ;; .. whose shape is said where it is made
       [1 (let ([x (name 'v)])
            `(let ((,x ,(pick `(make-vector ,l ,(constant)) `(vector-copy ,v))))
               (with-arrays ((,x (,l))) ,(loop (named x)) ,(sub (named x)) ,(count! `(total ,x ,l)))))]
       ;; a function that is made here
       [(* 2 odd) (let ([f (name 'h)] [q (name 'q)])
                    `(let ((,f (lambda (,q) ,(pick `(vector-ref ,v ,q) `(bump! ,v ,q 1.0) `(+ ,(one-of (scope-scalars s)) (vector-ref ,v ,q))))))
                       ,(sub) ,(count! `(,f ,(index l s))) ,(sub)))]
       [odd (let ([f (name 'h)])
              `(let ((,f (lambda () (set! ,(one-of (scope-scalars s)) ,(value 1 s)) 0.5))) ,(sub) ,(count! `(,f)) ,(sub)))]
       ;; a vector that a variable is given
       [(if (null? local) 0 odd) `(set! ,(one-of local) ,(pick `(make-vector n ,(constant)) (vector-of 'n s)))])))

;; One pass over the coordinates J: from the product of the scratch and x_j a
;; new coefficient, and the scratch moved by what that moved.  The scratch is
;; the vector R, with the coefficients B[j], or the two rows A of XK, with
;; G[j, a]; or J is one of the coordinates in IDX, goes from the last to the first, or has a number that is computed.
;;[ja] 座標 j の 1 回り: 作業配列と x_j の積から新しい係数を求め、係数が動いた分だけ作業配列を動かす。作業配列は
;;[ja] ベクトル r(係数は b[j])か、xk の 2 つの行 a(係数は g[j, a])。j は idx にある座標だけのことも、逆順のことも、番号を計算することもある。
(define (sweep r b s d)
  (define j (name 'j))
  (define (pass [j j])
    (if (chance 0.1)
        (by-forms r b j)
        (step-of (lambda (i) `(vector-ref ,r ,i)) (lambda (i e) `(vector-set! ,r ,i ,e)) (list 'vector-ref b j) (lambda (e) `(vector-set! ,b ,j ,e)) j s d)))
  (define t (name 't))
  (choose [7 (count-to j (most-of 'p) (pass))]
          [1 (count-to t 2 `(let ((,j (vector-ref idx ,t))) ,(pass)))]
          [1 `(do ((,j (- p 1) (- ,j 1))) ((< ,j 0)) ,(pass))]
          [1 (count-to t 'p (pass (pick `(- (- p 1) ,t) `(- p (+ ,t 1)))))]
          [1 `(do ((,j 1 (+ ,j 1))) ((= ,j p)) ,(pass))]))
;; The step for the coordinate J by the forms of the array layer
(define (by-forms r b j)
  (define-values (old new) (values (name 'old) (name 'new)))
  (define along (if by-rows? `(row x ,j) `(col x ,j)))
  (define (weighted) (pick along along along `(* w ,along) `(* ,along w)))
  (define part (choose [3 '()] [1 `((* 0.125 (array-sum ,(pick `(sub ,r 0 2) `(slice ,r 1 n) `(slice ,r 0 n 2) `(* (slice w 0 2) (slice ,r 1 3))))))]))
  `(let ((,old (vector-ref ,b ,j)))
     (let ((,new (soft (+ ,old (* 0.125 (array-sum ,(pick `(* ,(weighted) ,r) `(* w ,along ,r) `(* ,(weighted) (- ,r w))))) ,@part) lam)))
       (vector-set! ,b ,j ,new)
       ,(let ([step (pick `(scale (- ,new ,old) ,(weighted)) `(scale (- ,new ,old) ,along) `(* (- ,new ,old) ,(weighted)))])
          (choose [6 `(array-dec! ,r ,step)] [1 `(array-set! ,r (- (scale ,(pick 0.5 'lam) ,r) ,step))] [1 `(begin (array-dec! ,r ,step) (,(pick 'array-mul! 'array-div!) ,r 2.0))])))))
;; What a step adds up for the element I, where the row has X and the scratch R; the element of what the scratch is
;; moved along; and is the sum that of what is missing from the scratch?
;; ROW-AT gives an element of the row of weights that is the scratch's own, if it is one row of several.
;;[ja] 1 歩が要素 i について足し込むもの(x は行の要素、r は作業配列の要素)、作業配列を動かす向きの要素、足し込むのが「足りない分」か。
;;[ja] 作業配列が何行かのうちの 1 行なら、row-at はその行に対応する重みの行の要素。
(define (weighing j s row-at)
  (define v (vector-of 'n s))
  (define w (if (and row-at (chance 0.6)) row-at (lambda (i) `(vector-ref ,v ,i))))
  ;; the element X of row J as one of another row, by numbers of row J alone
  (define number `(vector-ref ,(pick 'b 'c 'c 'c) ,j))
  (define over (pick 2.0 4.0 0.5 `(+ 1.0 (abs ,number))))
  (define other (choose [3 (lambda (x) `(- ,x ,number))]
                        [2 (lambda (x) `(/ (- ,x ,number) ,over))]
                        [1 (lambda (x) `(/ ,x ,over))]
                        [1 (lambda (x) `(* ,number ,x))]
                        [1 (lambda (x) `(* ,x ,x))]))
  (define (plain x r i) (pick `(* ,x ,r) `(* ,x ,r) `(* ,r ,x)))
  (define (row x i) x)
  (choose [12 (values plain row #f)]
          [2 (values (lambda (x r i) (pick `(* ,(w i) (* ,x ,r)) `(* (* ,(w i) ,x) ,r) `(* ,(w i) ,x ,r))) row #f)]
          [2 (values plain (lambda (x i) (pick `(* ,(w i) ,x) `(* ,x ,(w i)))) #f)]
          [1 (values (lambda (x r i) `(/ (* ,x ,r) (+ 1.0 (* ,(w i) ,(w i))))) row #f)]
          [1 (values (lambda (x r i) (pick `(* ,x (- ,(w i) ,r)) `(* ,x (* 0.5 (- ,(w i) ,r))))) row #t)]
          [1 (values (lambda (x r i) (pick `(* 2.0 (* ,x ,r)) `(* ,x ,(pick 2.0 0.5) ,r))) row #f)]
          [3 (values (lambda (x r i) (pick `(* ,(other x) ,r) `(* ,r ,(other x)) `(* 0.5 (* ,(other x) ,r)))) (pick row (lambda (x i) (other x)) (lambda (x i) (other x))) #f)]))
;; A step that is none of the coordinates': the scratch moves by one number, an intercept, or along a vector, or a row
;; that is always the same.
;;[ja] 座標とは別の 1 歩。作業配列の全要素を同じ数だけ動かす(切片)か、決まったベクトルや決まった行に沿って動かす。
(define (free-step at set-at! s [moved at])
  (define-values (i i2 acc) (values (name 'i) (name 'i) (name 'acc)))
  (define v (pick 'w 'y))
  (define along (choose [3 #f] [1 (lambda (i) `(vector-ref ,v ,i))] [1 (lambda (i) (x-at 0 i))]))
  (define change (pick `(* 0.125 ,acc) `(* 0.125 ,acc) `(* 0.125 ,acc) (one-of (scope-scalars s)) 0.5))
  `(let ((,acc 0.0))
     ,(count-to i (most-of 'n) `(set! ,acc (+ ,acc ,(if along `(* ,(along i) ,(at i)) (at i)))))
     ,@(if (chance 0.5) (list (count! acc)) '())
     ,(count-to i2 (most-of 'n) (set-at! i2 `(,(pick '- '- '+) ,(moved i2) ,(if along `(* ,change ,(along i2)) change))))))
;; .. or all of it is multiplied by one number, which may come with a step along a vector, in one statement
;;[ja] 作業配列の全要素を 1 つの数で掛けるか割る。ベクトルに沿った 1 歩と一緒に、1 つの文で書くこともある。
(define (scaling at set-at! s [moved at])
  (define i (name 'i))
  (define r (moved i))
  (define c (choose [6 (pick 0.5 0.5 2.0 -1.0 0.25 0.0 64.0)] [1 (one-of (scope-scalars s))] [1 `(vector-ref ,(vector-of 'p s) ,(index 'p s))] [1 '(- 1.0 (* 0.5 lam))]))
  (count-to i (most-of 'n)
            (set-at! i (choose [3 (pick `(* ,c ,r) `(* ,r ,c))]
                               [1 `(/ ,r ,(pick 2.0 4.0 '(+ 1.0 lam)))]
                               [1 `(- ,r (* ,c ,r))]
                               [2 `(,(pick '+ '-) (* ,c ,r) (* ,(pick 0.5 0.25 'lam) ,(pick `(vector-ref w ,i) `(vector-ref y ,i) (x-at 0 i))))]
                               [1 `(- (* ,c ,r) ,(pick 0.5 (one-of (scope-scalars s))))]))))
;; .. along the two directions of XK, whose coefficients are C's first
(define (sweep-xk r s d)
  (define j (name 'j))
  (count-to j 2 (step-of (lambda (i) `(vector-ref ,r ,i)) (lambda (i e) `(vector-set! ,r ,i ,e))
                         `(vector-ref c ,j) (lambda (e) `(vector-set! c ,j ,e)) j s d #:along (lambda (j i) `(vector-ref xk ,(xk-place j i))))))
;; The rounds of one sweep, or of two
(define (rounds r s d)
  (define (some k) (statements (random k) d s))
  (define (pass) (choose [4 (sweep r 'b s (- d 1))] [2 (sweep r 'c s (- d 1))] [3 (sweep-xk r s (- d 1))]))
  ;; the loop over T that goes on until T is END, or stops as soon as a number that is halved is small: it may have no round
  (define (until t end . ss)
    (define go (name 'go))
    (choose [4 (apply count-to t end ss)]
            [1 `(do ((,t 0 (+ ,t 1))) (,(pick `(>= ,t ,end) `(not (< ,t ,end)))) ,@ss)]
            [1 `(do ((,t 0 (+ ,t 1)) (,go ,(pick 1.0 1.0 0.125) (* 0.5 ,go))) ((or (= ,t ,end) (< ,go 0.25))) ,@ss)]))
  (define (free) (if (chance 0.25) (list ((pick free-step free-step scaling) (lambda (i) `(vector-ref ,r ,i)) (lambda (i e) `(vector-set! ,r ,i ,e)) s)) '()))
  (define (loop . passes) (until (name 't) 'rounds `(begin ,@(some 2) ,@(free) ,@passes ,@(free) ,@(some 2))))
  (define (test) `(> ,(value 1 s) ,(constant)))
  (define (again) (let ([i (name 'i)]) (count-to i 'n `(vector-set! ,r ,i ,(pick `(vector-ref y ,i) `(* 0.5 (vector-ref ,r ,i)))))))
  (choose [7 (list (loop (sweep r 'b s (- d 1))))]
          [2 (list (loop (pass) (pass)))]
          [2 `(,(loop (pass)) ,@(some 2) ,(loop (pass)))]
          [1 (list `(if ,(test) ,(loop (pass)) ,(loop (pass))))]
          [1 (list (loop `(if ,(test) ,(pass) ,(pass))))]
          [2 (list (until (name 't) 2 (again) (loop (pass))))]))
(define (sweep-rows s d)
  (define-values (j a) (values (name 'j) (name 'a)))
  (define read (pick a a a a 0 `(- 1 ,a))) ; the row that the step is made from
  (define place `(+ (* ,j p) ,a))
  (define (at i [a read]) `(vector-ref xk ,(xk-place a i)))
  (define (moved i) (at i a))
  (define (set-at! i e) `(vector-set! xk ,(xk-place a i) ,e))
  (define pass (step-of at set-at! `(vector-ref g ,place) (lambda (e) `(vector-set! g ,place ,e)) j s d moved #:weights (weights-of a)))
  (define (in-rounds . ss) (apply count-to (name 't) 'rounds ss))
  (define sweep (count-to j 'p pass))
  (choose [4 (in-rounds (count-to j 'p (count-to a 2 pass)))]
          [2 (in-rounds (count-to a 2 sweep))]
          [2 (in-rounds (count-to a 2 ((pick free-step free-step scaling) at set-at! s moved) sweep))]
          [1 (in-rounds (count-to j 'p (count-to a 2 pass)) (let ([i (name 'i)]) (count-to i '(* 2 n) `(vector-set! xk ,i (* ,(pick 0.5 '(vector-ref b 0)) (vector-ref xk ,i))))))]
          [2 (count-to a 2 (in-rounds sweep))]
          ;; one of them alone; where there are no rounds, its number may be that of none
          [1 `(let ((,a ,(pick 0 1 '(if (< 0 rounds) 1 1000000)))) ,(in-rounds sweep))]))
;; the weights of row A: TS has two rows of them
(define ((weights-of a) i) `(vector-ref ts (+ (* ,a n) ,i)))
;; ... for one coordinate.  (AT i) is an element of the scratch as it is read,
;; (MOVED i) the one that (SET-AT! i E) gives the value E.
(define (step-of at set-at! old-value set-value! j s d [moved at] #:along [x-at x-at] #:weights [row-at #f])
  (define-values (i i2 rho old new) (values (name 'i) (name 'i) (name 'rho) (name 'old) (name 'new)))
  (define s1 (with (with s #:index (cons j 'p)) #:scalar rho))
  (define (perhaps s p) (if (chance p) (list (if (chance 0.4) (look at j s) (statement d s))) '()))
  (define norm (and (chance 0.15) (name 'q))) ; the step is over the squared norm of the row, which is summed here
  (define step (if norm `(/ (+ (* ,norm ,old) ,rho) (+ 1.0 ,norm)) `(+ ,old (* 0.125 ,rho))))
  (define-values (term along missing?) (weighing j s row-at))
  (define down? (chance 0.7))
  (define change (let ([e (if down? `(- ,new ,old) `(- ,old ,new))]) (pick e e e `(* 0.5 ,e) `(* (vector-ref c ,j) ,e))))
  (define update
    (let ([x (along (x-at j i2) i2)] [r (moved i2)])
      (count-to i2 (most-of 'n) (set-at! i2 `(,(if (eq? down? missing?) '+ '-) ,(if (chance 0.08) `(* ,(pick 0.5 '(- 1.0 lam)) ,r) r) ,(pick `(* ,change ,x) `(* ,x ,change)))))))
  `(let ((,rho ,(pick 0.0 0.0 0.0 `(vector-ref c ,j))) (,old ,old-value))
     ,(count-to i (most-of 'n) `(set! ,rho (+ ,rho ,(term (x-at j i) (at i) i))))
     ,@(perhaps s1 0.25)
     ,(let ([moves `(let ((,new ,(pick `(soft ,step lam) step `(max 0.0 ,step) `(if (> ,rho lam) ,step ,old) `(soft (+ ,rho (* ,old 0.5)) lam))))
                      ,(set-value! new)
                      ,(if (chance 0.6) `(if (not (= ,new ,old)) ,update 0) update)
                      ,@(perhaps (with s1 #:scalar new) 0.25))])
        (if norm `(let ((,norm 0.0)) ,(count-to i 'n `(set! ,norm (+ ,norm (* ,(x-at j i) ,(x-at j i))))) ,moves) moves))))

;; Another reading of the scratch, beside that of the step: its products with
;; other rows of X, or with one, a sum, an element, all of it.
;;[ja] 作業配列の、別の読み方: X のほかの行との積、1 つの行との積、和、要素 1 つ、全体。
(define (look at j s)
  (define-values (k i acc) (values (name 'k) (name 'i) (name 'acc)))
  (define (sum first e use) `(let ((,acc ,first)) ,(count-to i 'n `(set! ,acc (+ ,acc ,e))) ,use))
  (choose
   [4 (count-to k (pick 'p 'p 'p 2 j '(- p 1))
                (sum (pick 0.0 0.0 `(vector-ref b ,k)) `(* ,(x-at k i) ,(at i))
                     `(vector-set! c ,k (+ (* 0.5 (vector-ref c ,k))
                                           ,(pick acc `(* (vector-ref b ,k) ,acc) `(* (vector-ref g (+ (* ,j p) ,k)) ,acc))))))]
   [1 (sum 0.0 `(* ,(x-at (pick 0 j) i) ,(at i)) (count! acc))]
   [2 (sum 0.0 (pick (at i) `(* ,(at i) ,(at i)) `(* (vector-ref y ,i) ,(at i)) `(* (vector-ref w ,i) (* ,(at i) ,(at i)))) (count! acc))]
   [1 (count! (at (index 'n s)))]
   [1 (count-to i 'n `(vector-set! w ,i (+ (* 0.5 (vector-ref w ,i)) ,(at i))))]))

;; Tables made of the series TS: the products of its windows, their sums, their
;; products with a vector; or first the matrix D of the windows, and tables of
;; that.  D is the function's own.  An element of a window is one of TS, or what a few of them make: a
;; difference, a square, the sum of a window of its own.  The sums may have more terms, or fewer, for each J.  For as long as
;; the tables are made one element of TS may be no number, or all may be far from 0, and what they have in
;; common goes again in the sums of differences.
;;[ja] 系列 ts から作る表: 窓どうしの積、窓の和、窓とベクトルの積。または、窓を並べた行列 d を先に作り、d から表を作る。
;;[ja] d は関数自身の配列。窓の要素は ts の要素そのもののほか、差、2 乗、さらに小さい窓の和のこともある。足す項の数が j ごとに変わることもある。
;;[ja] 表を作るあいだだけ、ts の 1 か所が NaN になったり、全体が 0 から遠い値になったりする(差の和では、共通の部分が消えなければならない)。
(define (series s)
  (define-values (j k i acc) (values (name 'j) (name 'k) (name 'i) (name 'acc)))
  (define (sum e use) `(let ((,acc 0.0)) ,(count-to i (choose [9 (most-of 'n)] [1 `(- n ,j)] [1 `(+ ,j 1)]) `(set! ,acc (+ ,acc ,e))) ,use))
  (define (window j i)
    (define at `(vector-ref ts ,(pick `(+ ,i ,j) `(+ ,j ,i))))
    (define t (name 't))
    (define (from-to a b) `(for/sum ((,t (in-range ,a ,b))) (vector-ref ts ,t)))
    (choose [6 at]
            [3 `(- ,at (vector-ref ts ,i))]
            [2 (pick `(- ,at 0.5) `(* ,at ,at) `(- (vector-ref ts (+ (+ ,i ,j) 1)) ,at) `(- (vector-ref ts ,i) ,at))]
            [3 (pick (from-to i `(+ (+ ,i ,j) 1)) (from-to `(- (+ ,i p) ,j) `(+ (+ ,i p) 1)) (from-to `(+ ,i ,j) `(+ (+ ,i ,j) 2)))]
            [1 `(- (vector-ref ts (+ ,i p)) (/ ,(from-to `(- (+ ,i p) ,j) `(+ (+ ,i p) 1)) 2.0))]))
  (define (d j i) `(vector-ref d (+ (* ,j n) ,i)))
  (define (tables at)
    (for/list ([_ (+ 1 (random 3))])
      (choose
       [2 (count-to j (most-of 'p) (count-to k 'p (sum `(* ,(at j i) ,(at k i)) `(vector-set! g (+ (* ,j p) ,k) ,acc))))]
       [1 (count-to j 'p (sum (at j i) `(vector-set! ,(pick 'b 'c) ,j ,acc)))]
       [2 (count-to j 'p (sum `(* ,(at j i) ,(pick `(vector-ref ,(vector-of 'n s) ,i) (at j i))) `(vector-set! ,(pick 'b 'c) ,j ,acc)))]
       [1 (count-to j 'p (count-to i 'n `(vector-set! w ,i (+ (vector-ref w ,i) (* (vector-ref b ,j) ,(at j i))))))]
       [1 (statement 0 s)]
       [1 `(vector-set! ts ,(random N) ,(constant))])))
  (define (all-more x) (count-to i '(* 2 n) `(vector-set! ts ,i (+ (vector-ref ts ,i) ,x))))
  (define made
    (if (chance 0.5)
        (tables window)
        (cons (count-to j (most-of 'p) (count-to i (most-of 'n) `(vector-set! d (+ (* ,j n) ,i) ,(pick (window j i) `(/ ,(window j i) 2.0)))))
              (tables d))))
  (choose [7 made]
          [1 (let ([at (pick 0 0 1 (random N) '(- (* 2 n) 1))]) `((vector-set! ts ,at +nan.0) ,@made (vector-set! ts ,at 1.0)))]
          [1 `(,(all-more 1048576.0) ,@made ,(all-more -1048576.0))]))

;; A matrix U of the function's own, made row by row, and loops that take what
;; they need of a row, one row each time round.
;;[ja] 関数自身の行列 u。行ごとに作り、続くループが 1 回に 1 行ずつ使う。
(define (row-by-row s)
  (define (u j i) `(vector-ref u (+ (* ,j n) ,i)))
  (define (set-u! j i e) `(vector-set! u (+ (* ,j n) ,i) ,e))
  (define (fill)
    (define-values (j i) (values (name 'j) (name 'i)))
    (apply count-to j (most-of 'p)
           (choose [3 (list (count-to i (most-of 'n) (set-u! j i (pick `(* 2.0 ,(x-at j i)) `(+ ,(x-at j i) (vector-ref ,(vector-of 'n s) ,i)) (value 1 (with s #:index (cons j 'p)))))))]
                   [1 (list (set-u! j 0 (x-at j 0)) (count-to i (pick '(- n 1) '(- n 1) '(- n 2)) (set-u! j `(+ ,i 1) `(+ ,(u j i) ,(x-at j `(+ ,i 1))))))]
                   [1 (list (count-to i 'n (set-u! j i `(+ ,(u j i) ,(x-at j i)))))])))
  (define (use)
    (define-values (k i acc) (values (name 'k) (name 'i) (name 'acc)))
    (define row (if (chance 0.06) `(- (- p 1) ,k) k))
    (count-to k (most-of 'p)
              (choose [3 `(let ((,acc 0.0)) ,(count-to i 'n `(set! ,acc (+ ,acc (* ,(u row i) ,(pick `(vector-ref ,(vector-of 'n s) ,i) (u row i) `(vector-ref b ,k))))))
                            (vector-set! ,(pick 'b 'c) ,k ,acc))]
                      [1 (count-to i 'n `(set! tot (+ tot (* (vector-ref b ,k) ,(u row i)))))]
                      [1 (count-to i 'n `(vector-set! w ,i (+ (* 0.5 (vector-ref w ,i)) ,(u row i))))])))
  `(,(fill) ,@(if (chance 0.15) (list (statement 0 s)) '()) ,@(for/list ([_ (+ 1 (random 3))]) (use)) ,@(if (chance 0.1) (list (use)) '())))

;; The scratch is what two rows of TS are beside the products of two rows of
;; coefficients, XK, with X': E, the function's own, a whole array at a time.
;; What E is made of may change before the sweep or be read after it.
;;[ja] 作業配列 e = ts - xk x'(e は関数自身の 2 行、係数は xk の 2 行)を配列の式で作ってから掃引する。
(define (residual s d)
  (define-values (j a) (values (name 'j) (name 'a)))
  (define place `(+ (* ,a p) ,j))
  (define (e-at i) `(vector-ref e (+ (* ,a n) ,i)))
  (define pass (step-of e-at (lambda (i e) `(vector-set! e (+ (* ,a n) ,i) ,e)) `(vector-ref xk ,place) (lambda (v) `(vector-set! xk ,place ,v)) j s d #:weights (weights-of a)))
  (define (perhaps p) (if (chance p) (list (choose [3 `(bump! ,(pick 'ts 'xk 'x 'e) ,(random 4) 1.0)] [2 (statement 0 s)] [1 (count! `(vector-ref e ,(random N)))])) '()))
  `((array-set! e ,(if (chance 0.95) 'ts 'e2)) ,@(perhaps 0.05) (,(pick 'array-dec! 'array-dec! 'array-dec! 'array-inc!) e (matmul xk (transpose x))) ,@(perhaps 0.15)
    ,(if (chance 0.5) (count-to j 'p (count-to a 2 pass)) (count-to a 2 (count-to j 'p pass)))
    ,@(perhaps 0.15)))

;; A product of columns that are gathered every time round, or of X itself,
;; or a call that gives the same each time.
(define (repeated s)
  (define t (name 't))
  (define c (name 'c))
  (define i (name 'i))
  (define s1 (with s #:index (cons t 'p)))
  (define (gather from) (count-to i 'n (count-to c 2 `(vector-set! xk (+ (* ,i 2) ,c) ,(x-at `(vector-ref ,from ,c) i)))))
  (define work
    (choose [2 `((vector-set! idx 0 ,t) (vector-set! idx 1 (remainder (+ ,t 1) p))
                 ,@(if (chance 0.3) (list (statement 0 s1)) '())
                 ,(gather 'idx)
                 ,@(if (chance 0.2) (list `(vector-set! xk ,(random 4) ,(value 0 s1))) '())
                 ,(pick '(with-arrays ((xk (n 2)) (gk (2 2))) (array-set! gk (matmul (transpose xk) xk)))
                        '(with-arrays ((xk (n 2)) (y (n)) (gk (2))) (array-set! gk (matmul (transpose xk) y))))
                 ,(count! '(+ (vector-ref gk 0) (vector-ref gk 1))))]
            [1 (let ([set (pick 'array-set! 'array-set! 'array-inc! 'array-dec!)])
                 (list (if by-rows?
                           `(with-arrays ((x (p n)) (g (p p))) (,set g (matmul x (transpose x))))
                           `(with-arrays ((x (n p)) (g (p p))) (,set g (matmul (transpose x) x))))
                       (count! (value 1 s1))))]
            [1 (list (count! `(row-total ,(vector-of 'n s) ,(pick t 1 `(vector-ref idx 0)) n)))]))
  (apply count-to t 'p (append work (if (chance 0.6) (list (statement 1 s1)) '()))))

;; A vector of the function's own, filled every time round, out of other arrays or what it has in it, and
;; handed to a function: once, or in a loop that changes it before or after that.
;;[ja] 関数自身のベクタ。回ごとに、ほかの配列や自分自身から作り直して、関数に渡す。渡すのは 1 度か、ループの中で、
;;[ja] そこでは前かあとにそのベクタを書き換えることもある。
(define (remade s)
  (define-values (t i u v) (values (name 't) (name 'i) (name 'u) (name 'v)))
  (define-values (vi other) (values `(vector-ref ,v ,i) `(vector-ref ,(vector-of 'n s) ,i)))
  (define asked (count! `(row-total ,v ,(pick t 1) n)))
  (define changed (pick `(bump! ,v ,(random N) ,(constant)) `(vector-set! ,v ,u ,(constant)) `(halve! ,v n)))
  `(let ((,v (make-vector n 1.5)))
     (with-arrays ((,v (n)))
       ,(count-to t 'rounds
                  (count-to i (most-of 'n) `(vector-set! ,v ,i ,(pick other (x-at 1 i) `(- 0.0 ,vi) `(- ,other ,vi) `(* ,vi ,(one-of (scope-scalars s))))))
                  (choose [2 asked] [1 (count-to u 2 changed asked)] [1 (count-to u 2 asked changed)])))))

(define (kernel f d)
  (define kind (choose [6 'rounds] [1 'sweep] [3 'loops] [3 'rows] [3 'series] [2 'local] [2 'residual]))
  (define odd? (chance 0.5))            ; before and after the loops
  (define odd-inside? (and odd? (chance 0.4)))
  (define own? (chance 0.5))            ; is the scratch vector the function's own?
  (set! by-rows? (and (not (eq? kind 'residual)) (chance 0.5)))
  (set! xk-by-rows? (and (memq kind '(rows rounds)) (chance 0.5)))
  (set! local (if own? '(s) '()))
  (define s (scope (append local '(r y w)) '(b c) '(tot aux) '() odd?))
  (define s1 (struct-copy scope s [odd odd-inside?]))
  (define r (if own? 's 'r))
  (define shapes
    `((x ,(if by-rows? '(p n) '(n p))) (r (n)) (y (n)) (w (n)) (b (p)) (c (p)) (g (p p)) (idx (p))
      ,@(if own? '((s (n))) '())
      ,@(match kind
          [(or 'rows 'rounds) `((xk ,(if xk-by-rows? '(2 n) '(n 2))) (ts (2 n)))]
          ['series '((ts ((* 2 n))) (d (p n)))]
          ['local '((u (p n)))]
          ['residual '((ts (2 n)) (xk (2 p)) (e (2 n)) (e2 (n 2)))]
          [_ '()])))
  (define own-arrays (match kind ['series '((d (make-vector (* p n) 0.0)))] ['local '((u (make-vector (* p n) 1.0)))]
                                 ['residual '((e (make-vector (* 2 n) 0.0)) (e2 (make-vector (* n 2) 1.0)))] [_ '()]))
  (define (some k s) (statements (random k) d s))
  (define loops
    (match kind
      ['rounds (rounds r s1 d)]
      ['sweep (list (sweep r 'b s1 (- d 1)))]
      ['rows (list (sweep-rows s1 (- d 1)))]
      ['series (series s1)]
      ['local (let ([rows (row-by-row s1)] [pass (list (sweep r 'b s1 (- d 1)))]) (if (chance 0.7) (append rows pass) (append pass rows)))]
      ['residual (residual s1 (- d 1))]
      ['loops (statements 3 0 s1)]))
  ;; some of the shapes may be said only around the loops
  (define later (if (chance 0.2) (filter (lambda (d) (chance 0.3)) shapes) '()))
  (define with-shapes
    `(with-arrays ,(remove* later shapes)
       ,@(some 3 s1) ,@(if (null? later) loops `((with-arrays ,later ,@loops))) ,@(some 3 s1)))
  ;; where they stand
  (define place
    (choose [8 with-shapes]
            [1 `(if (> lam ,(pick 0.125 -1.0)) ,with-shapes ,(pick 0 (statement 0 s)))]
            [1 `(,(pick 'when 'unless) (> n ,(pick 'p 0)) ,with-shapes)]
            [1 `(cond ((> ,(value 0 s) 4.0) 0) (else ,with-shapes 0))]
            [1 (count-to (name 't) 2 with-shapes)]))
  `(define (,f x y r b c w g m xk gk ts idx lam rounds n p)
     (let ((tot 0.0) (aux 1.0) ,@(if own? '((s (make-vector n 0.0))) '()) ,@own-arrays)
       ,@(if own? (list (count-to 'i 'n '(vector-set! s i (vector-ref y i)))) '())
       ,@(if (chance 0.4) (list (repeated s1)) '())
       ,@(if (chance 0.15) (list (remade s1)) '())
       ,@(if (chance 0.2) (statements 1 d s) '())
       ,place
       ,@(if (chance 0.6) (statements 2 d s) '())
       ,@(if (and (pair? own-arrays) (chance 0.2)) (list (count! `(total ,(caar own-arrays) ,(pick 'n 'p)))) '())
       (+ tot aux))))

;; For with-few-names: the names that it gives, and those it leaves alone.  No
;; function is derived where the name of one of its arrays is bound again.
;;[ja] with-few-names が付ける名前と、付け替えない名前。配列の名前が中で束縛し直される関数は導出されないので、
;;[ja] 配列と引数の名前は残す。
(define kernel-names '(("f" "h" "i" "j" "k" "l" "q" "t" "v" "z") (x y r b c w g m xk gk ts idx lam rounds n p s d u e e2)))

;; COUNT of them, each called twice; every array is printed after a call.
;;[ja] カーネルを count 個。それぞれ 2 回呼び、そのたびに全部の配列を表示する。
(define (kernels count depth)
  (set! P (pick 2 3))
  (set! N (+ P 1 (random 2)))
  (when (chance 0.1) (set! P 5) (set! N 40))    ; enough for the tables of a series
  (define fs (for/list ([k count]) (string->symbol (format "f~a" k))))
  (define definitions (for/list ([f fs]) (kernel f (- depth 1))))
  (define (numbers k) (for/list ([_ k]) (pick 1.0 2.0 -1.0 0.0 0.5 -2.0 1.0)))
  `((define top (vector ,@(for/list ([k (max 6 N)]) (list-ref '(1.0 -1.0 2.0 0.0 1.0 -2.0) (remainder k 6)))))
    ,@helpers
    ,@definitions
    (define (start! v l k) (do ((i 0 (+ i 1))) ((= i l)) (vector-set! v i (exact->inexact (- (remainder (* k (+ i 2)) 7) 3)))))
    (define (main)
      (let ((n ,N) (p ,P)
            (x (vector ,@(numbers (* N P)))) (y (vector ,@(numbers N))) (r (make-vector ,N 0.0)) (w (make-vector ,N 0.0))
            (b (make-vector ,P 0.0)) (c (make-vector ,P 1.0)) (g (make-vector ,(* P P) 0.0)) (m (make-vector 2 (make-vector ,N 1.0)))
            (xk (make-vector ,(* 2 N) 0.0)) (gk (make-vector 4 0.0)) (ts (vector ,@(numbers (* 2 N)))) (idx (make-vector ,P 0)))
        (vector-set! m 0 (make-vector ,N 2.0))
        ,@(append*
           (for*/list ([f fs] [k 2])
             (define ys (if (chance 0.1) 'w 'y)) ; one vector by two names
             `(,@(for/list ([v '(r w y b c g xk)] [l '(n n n p p (* p p) (* 2 n))] [i '(3 4 6 1 8 2 5)]) `(start! ,v ,l ,(+ k i)))
               ,@(if (chance 0.1) '((vector-set! m 0 r)) '())
               (display ,(format "~a " f))
               (display (,f x ,ys r b c w g m xk gk ts idx ,(pick 0.25 0.5 0.0) ,(choose [1 0] [3 1] [6 2] [3 3]) n p))
               (newline)
               ,@(for/list ([v '(r w y b c top)] [l '(n n n p p n)]) `(show ,v ,l))
               (show g (* p p)) (show gk 4) (show (vector-ref m 0) n) (show xk (* 2 n)) (show ts (* 2 n)))))
        0))))
