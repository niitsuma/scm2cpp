#lang racket
;;;; Programs of the subset made at random, translated, and compared with
;;;; what they print under Racket.
;;;;
;;;;   racket tools/random-programs.rkt 1-40                         40 programs of each kind
;;;;   racket tools/random-programs.rkt --mode cuda --kind arrays 7  one, every loop on the device
;;;;   racket tools/random-programs.rkt --mode derive --kind kernels 1-40  the kernels, derived
;;;;   racket tools/random-programs.rkt --print --kind toplevel 7    the program alone
;;;;
;;;; The programs of probe/ were written by somebody who had the
;;;; translator in mind.  These put together what nobody thought of: a
;;;; device call between two reads of the array it writes, a double among
;;;; the integers of a vector literal, a definition after an assignment.
;;;; CHANGES.ja.md, sections 221 to 235, 244, 251 and 267 to 271, is what they
;;;; found.  Run some after a change to the translator.
;;;;
;;;; There are thirteen kinds of program.
;;;;   expressions  functions of two integers and two doubles, each one
;;;;                expression: arithmetic, let, set!, cond, case, loops,
;;;;                short vectors, calls of one another
;;;;   arrays       functions that share arrays, a matrix and a top-level
;;;;                vector: loops that may run in parallel, calls that
;;;;                write, rows, closures, statements between them all
;;;;   toplevel     the same statements, and definitions, at the top level
;;;;   tables       functions that share vectors by way of tables, arrays of
;;;;                rows, lists, promises and closures, and write them
;;;;   handed       short functions, each of which hands one vector from
;;;;                holder to holder (a name, a function, an array, a list,
;;;;                a loop ..), writes it at one of them and reads it at
;;;;                another, or asks whether the two are one
;;;;   lengths      functions that hand one another vectors and arrays of
;;;;                rows whose lengths and elements differ
;;;;   lists        functions that make lists and streams, take them apart
;;;;                and hand them on, from the empty list to a list of
;;;;                vectors that is replaced while a loop goes through it
;;;;   rounds       functions made of named lets, which hand on all sorts of
;;;;                things to their next rounds (random-rounds.rkt)
;;;;   functions    functions as values, named by let, define or not at all:
;;;;                handed on, chosen, put together, given back, assigned,
;;;;                kept in vectors, lists and tables (random-functions.rkt)
;;;;   nested       functions whose values need something done before them, a
;;;;                let, a begin or a loop, wherever a value can be, and whose
;;;;                variables share ten names (random-nested.rkt)
;;;;   ranges       functions that add up windows, boxes and rows of arrays in
;;;;                loops, which may become tables (random-ranges.rkt)
;;;;   kernels      functions that declare the shapes of their arrays, sweep
;;;;                over them and make tables of them (random-kernels.rkt)
;;;;   spellings    the same with named lets, for/folds, loops that count
;;;;                down, names for elements and for the place where a row
;;;;                starts, and functions that are given the arrays
;;;;                (random-spellings.rkt)
;;;; and eight ways to run one: plain; omp, translated with -P omp, every
;;;; loop parallel whatever its size; gpu, acc and thrust, with -P, for the
;;;; device back ends, built for the host; cuda, translated with --cuda, every
;;;; loop on the device; derive, with --derive; blas, with --derive --blas.
;;;; The last two are there for the kernels: they leave the others alone.
;;;;
;;;; A seed gives the same program every time.  One line per seed says ok,
;;;; or what failed; the files stay in the directory given by --dir.  A
;;;; program about which the translator warned that a vector is a copy, or
;;;; may be replaced while a name still stands for it, may differ from
;;;; Racket, or stop, and is not counted as a failure.  Nor is a derived one
;;;; whose numbers grow beyond 2^53: a derivation makes sums in another order,
;;;; and they are not exact there.
;;[ja] 乱数で作った小さなプログラムを翻訳して動かし、Racket の答えと比べる道具。種類は 11:
;;[ja] expressions は式だけの関数、arrays は配列を共有する関数、toplevel はトップレベルの文と定義、
;;[ja] tables は表・行の配列・リスト・promise・クロージャを通してベクタを共有する関数、
;;[ja] handed は 1 つのベクタを持ち主から持ち主へ渡し、どれか 1 つで書いて別の所で読む短い関数、
;;[ja] lengths は長さと要素の型の違うベクタや行の配列を渡し合う関数、lists はリストとストリームを作って渡し合う関数、
;;[ja] rounds は名前付き let でできていて、いろいろなものを次の回へ渡す関数、
;;[ja] functions は関数を値として使うもの(let や define で名前を付け、渡す、選ぶ、合成する、返す、代入する、入れ物に入れる)、
;;[ja] nested は値の置き場所に let・begin・ループを書き、変数の名前が 10 個しかない関数、
;;[ja] ranges は配列の窓・箱・行をループの中で足す関数(累積和の表になることがある)、
;;[ja] kernels は配列の形を宣言し、掃引や表作りをする関数(--mode derive と blas は、主にこれのためのもの)。
;;[ja] 動かし方は 8 通り(--mode)。gpu・acc・thrust は、デバイス用の指示を付けて翻訳し、ホスト用にコンパイルする。
;;[ja] 手書きの試験が思い付かない組み合わせを作るためのもので、翻訳器を変えたら各種類を何本か走らせる。

(require "random-choice.rkt" "random-functions.rkt" "random-kernels.rkt" "random-nested.rkt" "random-ranges.rkt" "random-rounds.rkt" "random-spellings.rkt" (only-in "../scope.scm" resolve-scopes unresolve-scopes scope-respell scope-spelling))

;;;; ---- expressions ----

;; An environment is a list of (name . type), a type one of int, real,
;; bool, (vector int LENGTH) and (vector real LENGTH).
;;[ja] 型を決めて式を作る。環境は (名前 . 型) の列。
(define functions '())                  ; (name . type) of those made so far

(define (literal t)
  (case t
    [(int) (- (random 21) 6)]
    [(real) (pick 0.5 1.5 2.0 -1.25 3.75 -2.5 7.0 0.25 10.0 -0.5)]
    [(bool) (pick #t #f)]))
(define (divisor t)
  (let ([v (literal t)]) (if (zero? v) 3 v)))
(define (atom t env)
  (define scalars (for/list ([b env] #:when (equal? (cdr b) t)) (car b)))
  (define vectors (for/list ([b env] #:when (match (cdr b) [`(vector ,e ,_) (eq? e t)] [_ #f])) b))
  (cond
    [(and (pair? scalars) (chance 0.7)) (one-of scalars)]
    [(and (pair? vectors) (chance 0.5))
     (match (one-of vectors) [`(,v vector ,_ ,k) `(vector-ref ,v ,(random k))])]
    [else (literal t)]))

(define (expression t d env)
  (define (sub t) (expression t (- d 1) env))
  (define (number) (sub (pick 'int 'real)))
  (cond
    [(or (<= d 0) (chance 0.12)) (atom t env)]
    [(eq? t 'bool)
     (choose [3 `(,(pick '< '> '<= '>= '=) ,(number) ,(number))]
             [1 `(,(pick '< '> '<= '>= '=) ,(number) ,(number) ,(number) ,@(if (chance 0.2) (list (number)) '()))]
             [1 `(,(pick 'and 'or) ,(sub 'bool) ,(sub 'bool))]
             [1 `(not ,(sub 'bool))]
             [1 `(,(pick 'even? 'odd? 'zero? 'positive? 'negative?) ,(sub 'int))]
             [1 `(zero? ,(number))]
             [1 `(,(pick '< '> '<= '>= '=) ,(number) ,(pick +inf.0 -inf.0))]
             [1 `(,(pick 'eqv? 'equal? 'eq?) ,(sub 'int) ,(sub 'int))]
             [1 `(if ,(sub 'bool) ,(sub 'bool) ,(sub 'bool))])]
    [(chance 0.5) (compound t d env)]
    [(eq? t 'int)
     (choose [3 `(,(pick '+ '+ '-) ,(sub 'int) ,(sub 'int))]
             [1 `(* ,(sub 'int) ,(sub 'int))]
             [1 `(+ ,(sub 'int) ,(sub 'int) ,(sub 'int))]
             [3 `(,(pick 'quotient 'remainder 'modulo) ,(sub 'int) ,(divisor 'int))]
             [1 `(,(pick 'abs '-) ,(sub 'int))]
             [1 `(,(pick 'min 'max 'gcd) ,(sub 'int) ,(sub 'int))]
             [1 `(expt ,(pick 2 3 -2) ,(random 5))]
             [1 `(inexact->exact (,(pick 'floor 'round 'truncate 'ceiling) ,(sub 'real)))]
             [1 `(vector-length ,(car (short-vector (pick 'int 'real) d env)))])]
    [else
     (choose [3 `(,(pick '+ '+ '-) ,(sub 'real) ,(number))]
             [1 `(- ,(number) ,(sub 'real))]
             [1 `(* ,(sub 'real) ,(number))]
             [1 `(* 1.0 ,(sub 'int))]
             [1 `(/ ,(number) ,(divisor (pick 'int 'real)))]
             [1 `(/ ,(sub 'int) ,(divisor 'int))]
             [1 (pick 1/2 1/3 -3/4 5/2)]
             [1 `(,(pick 'floor 'round 'truncate 'ceiling 'abs) ,(sub 'real))]
             [1 `(quotient (,(pick 'floor 'round) ,(sub 'real)) ,(divisor 'int))]
             [1 `(,(pick 'min 'max) ,(sub 'real) ,(number))]
             [1 `(,@(pick '(min +inf.0) '(max -inf.0)) ,(sub 'real))]
             [1 `(sqrt (abs ,(number)))]
             [1 `(exact->inexact ,(number))]
             [2 (helper-call d env)])]))

;; What an integer and a double can both be the value of.
(define (compound t d env)
  (define (sub t [env env]) (expression t (- d 1) env))
  (define zero (if (eq? t 'int) 0 0.0))
  (choose
   [1 `(if ,(sub 'bool) ,(sub t) ,(sub t))]
   [1 `(cond (,(sub 'bool) ,(sub t)) (,(sub 'bool) ,(sub t)) (else ,(sub t)))]
   [1 `(case ,(sub 'int) ((0 1 2) ,(sub t)) ((3 4) ,(sub t)) (else ,(sub t)))]
   [2 (let* ([t1 (pick 'int 'real 'bool)] [x (name 'v)] [env (cons (cons x t1) env)])
        `(let ((,x ,(sub t1))) ,(sub t env)))]
   [1 (let* ([t1 (pick 'int 'real 'bool)] [t2 (pick 'int 'real)] [x (name 'v)] [y (name 'v)]
             [env1 (cons (cons x t1) env)])
        `(let* ((,x ,(sub t1)) (,y ,(sub t2 env1))) ,(sub t (cons (cons y t2) env1))))]
   [1 (let* ([x (name 'v)] [env (cons (cons x t) env)])
        `(let ((,x ,(sub t)))
           ,(choose [1 `(set! ,x ,(sub t env))]
                    [1 `(if ,(sub 'bool env) (set! ,x ,(sub t env)))]
                    [1 `(when ,(sub 'bool env) (set! ,x ,(sub t env)))])
           ,(sub t env)))]
   [1 (let ([i (name 'i)] [s (name 's)])
        `(do ((,i 0 (+ ,i 1)) (,s ,zero (+ ,s ,(expression t (min 2 (- d 1)) (cons (cons i 'int) env)))))
             ((= ,i ,(+ 1 (random 5))) ,s)))]
   [1 (let ([i (name 'i)] [s (name 's)] [next (name 'loop)])
        `(let ,next ((,i 0) (,s ,(expression t (min 1 (- d 1)) env)))
           (if (< ,i ,(+ 1 (random 4)))
               (,next (+ ,i 1) ,(expression t (min 2 (- d 1)) (list* (cons i 'int) (cons s t) env)))
               ,s)))]
   [2 (match-let* ([v (name 'a)] [(list e k) (short-vector t d env)] [inner (cons `(,v vector ,t ,k) env)])
        (choose [1 `(let ((,v ,e)) ,(sub t inner))]
                [1 `(let ((,v ,e)) (vector-set! ,v ,(random k) ,(sub t inner)) ,(sub t inner))]
                [1 (let ([i (name 'i)] [s (name 's)])
                     `(let ((,v ,e))
                        (do ((,i 0 (+ ,i 1)) (,s ,zero (+ ,s (vector-ref ,v ,i)))) ((= ,i ,k) ,s))))]))]
   [2 (let ([fs (for/list ([f functions] #:when (eq? (cdr f) t)) (car f))]
            [arg (lambda (t) (expression t (min 1 (- d 1)) env))])
        (if (null? fs)
            (atom t env)
            `(,(one-of fs) ,(arg 'int) ,(arg 'int) ,(arg 'real) ,(arg 'real))))]))

;; (E LENGTH): a literal, of doubles with integers among them, or a filled one.
(define (short-vector t d env)
  (define k (+ 1 (random 4)))
  (define (element t) (expression t (min 1 (- d 1)) env))
  (define real-at (random k))
  (list (if (chance 0.6)
            `(vector ,@(for/list ([i k])
                         (element (if (or (eq? t 'int) (= i real-at)) t (pick 'int 'real)))))
            `(make-vector ,k ,(element t)))
        k))
(define vector-helpers
  '((define (sum-of v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
    (define (scale! v n c) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* c (vector-ref v i)))))
    (define (tripled v n)
      (let ((w (make-vector n 0.0)))
        (do ((i 0 (+ i 1))) ((= i n) w) (vector-set! w i (* 3 (vector-ref v i))))))))
(define (helper-call d env)
  (match-define (list e k) (short-vector 'real d env))
  (define v (name 'a))
  (choose [1 `(sum-of ,e ,k)]
          [1 `(let ((,v ,e)) (scale! ,v ,k ,(expression 'real (min 1 (- d 1)) env)) (sum-of ,v ,k))]
          [1 `(let ((,v (tripled ,e ,k))) (+ (vector-ref ,v 0) (sum-of ,v ,k)))]))

;; COUNT functions, each kept only if Racket gives it a value of moderate
;; size for two lists of arguments, and a main that prints those values.
;;[ja] Racket で計算して、値がほどよい大きさになる関数だけを残す。
(define (expressions count depth)
  (define ns (make-base-namespace))
  (define (value e) (eval e ns))
  (define (moderate? v)
    (or (boolean? v)
        (and (rational? v) (< (abs v) 1e8) (or (zero? v) (> (abs v) 1e-6)))))
  (for-each value vector-helpers)
  (set! functions '())
  (define-values (definitions calls)
    (for/fold ([definitions '()] [calls '()]) ([k count])
      (define f (string->symbol (format "f~a" k)))
      (let try ()
        (define t (pick 'int 'int 'real 'real 'bool))
        (define definition
          `(define (,f a b x y)
             ,(expression t (+ depth (random 3)) '((a . int) (b . int) (x . real) (y . real)))))
        (define call
          (for/list ([_ 2])
            `(,f ,(- (random 15) 4) ,(- (random 15) 4) ,(literal 'real) ,(literal 'real))))
        (cond
          [(with-handlers ([exn:fail? (lambda (e) #f)])
             (value definition)
             (andmap (lambda (c) (moderate? (value c))) call))
           (set! functions (cons (cons f t) functions))
           (values (cons definition definitions) (append (reverse call) calls))]
          [else (try)]))))
  `(,@vector-helpers
    ,@(reverse definitions)
    (define (main)
      ,@(append* (for/list ([c (reverse calls)])
                   `((display ,(format "~a " (car c))) (display ,c) (newline))))
      0)))

;;;; ---- arrays, and the top level ----

;; What a statement may name: arrays of n doubles, scalars, indices below
;; n, and functions of an index.
;;[ja] 文の中で使える名前: 長さ n の配列、スカラー、添字、添字を取る関数。
(struct scope (arrays scalars indices functions))
(define (with s #:array [a #f] #:scalar [x #f] #:index [i #f] #:function [f #f])
  (define (add new old) (cond [(not new) old] [(list? new) (append new old)] [else (cons new old)]))
  (scope (add a (scope-arrays s)) (add x (scope-scalars s)) (add i (scope-indices s)) (add f (scope-functions s))))

(define earlier '())                    ; the functions a new one may call
(define names-change? #f)               ; may set! give any name of an array another one?
(define (array s) (if (chance 0.1) `(vector-ref m ,(random 3)) (one-of (scope-arrays s))))
(define (scalar s) (one-of (scope-scalars s)))
(define (index s) (if (chance 0.5) (random 40) (one-of (scope-indices s))))
(define (constant) (pick 0.5 1.0 1.5 2.0 0.25 3.0))

(define array-helpers
  '((define g (make-vector 40 1.0))
    (define (twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
    (define (shade! v w n x)
      (do ((i 0 (+ i 1))) ((= i n))
        (vector-set! v i (+ (* 0.25 (vector-ref v i)) (* 0.5 (vector-ref w i)) x))))
    (define (copy-to! v w n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (vector-ref w i))))
    (define (g-shade! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! g i (+ (* 0.5 (vector-ref g i)) x))))
    (define (halve-first! v n)
      (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 0.5 (vector-ref v i))))
      (vector-ref v 0))
    (define (total v n)
      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s))
    ;; the order of the elements counts here, so this one is not a parallel sum
    (define (digest v n)
      (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ (* 0.5 s) (vector-ref v i)))) s))
    (define (ramp n x)
      (let ((v (make-vector n x)))
        (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i))))
        v))
    (define (put! v k x) (vector-set! v k x) x)
    (define (get v k) (vector-ref v k))
    (define (g-put! k x) (vector-set! g k x) (* 0.5 x))
    (define (g-get k) (vector-ref g k))))

(define (test d s) `(,(pick '> '<) ,(value (- d 1) s) ,(pick 1.0 4.0 10.0 30.0)))

;; An array by more than a name: one of two by a test, perhaps one made
;; there, or what a statement or a loop runs before.  The two have a
;; length that is a constant (their names begin with g) or both have not:
;; C++ has no one type for a choice of the others.
;;[ja] 名前だけでは済まない配列: 条件で選ぶ、その場で作る、文やループを実行してから名前を返す。
;;[ja] 選ぶ 2 つは、長さが定数のもの(名前が g で始まる)同士か、そうでないもの同士にする。
(define (constant-length? a) (and (symbol? a) (char=? #\g (string-ref (symbol->string a) 0))))
(define (like a s)                      ; another of A's kind
  (one-of (cons a (filter (lambda (b) (eq? (constant-length? a) (constant-length? b))) (scope-arrays s)))))
(define (name-for a [other 'v]) (name (if (constant-length? a) 'g other)))
(define (an-array d s [a (array s)])
  (define (made) (if (constant-length? a) `(make-vector 40 ,(constant)) (pick `(ramp n ,(constant)) `(make-vector n ,(constant)))))
  (choose [2 a]
          [2 `(if ,(test 1 s) ,a ,(like a s))]
          [1 `(if ,(test 1 s) ,a ,(made))]
          [1 `(cond (,(test 1 s) ,(made)) (,(test 1 s) ,a) (else ,(like a s)))]
          ;; by a let in an arm, or by a loop
          [1 (let ([x (name 's)]) `(if ,(test 1 s) (let ((,x ,(value 0 s))) (if (> ,x ,(constant)) ,a ,(like a s))) ,(like a s)))]
          [1 (let* ([j (name 'j)] [next (name 'next)] [row `(vector-ref m ,j)])
               (define-values (t found) (if (constant-length? a) (values (test 1 s) (like a s)) (values `(> (vector-ref ,row ,(index s)) ,(constant)) row)))
               `(let ,next ((,j 0)) (if (= ,j 3) ,a (if ,t ,found (,next (+ ,j 1))))))]
          [1 `(begin ,(statement (- d 1) s) ,a)]
          [1 (let ([x (name 's)]) `(let ((,x ,(value 0 s))) ,(statement (- d 1) (with s #:scalar x)) ,a))]
          [1 (let ([j (name 'j)]) `(do ((,j 0 (+ ,j 1))) ((= ,j 2) ,a) ,(statement (- d 1) (with s #:index j))))]))

;; An expression with a double value; it may write arrays on the way.
(define (value d s)
  (define (sub) (value (- d 1) s))
  (if (or (<= d 0) (chance 0.3))
      (choose [1 (constant)] [1 (scalar s)] [2 `(vector-ref ,(array s) ,(index s))] [1 `(g-get ,(index s))])
      (choose
       [3 `(,(pick '+ '+ '-) ,(sub) ,(sub))]
       [1 `(* 0.5 ,(sub))]
       [2 `(* 0.125 (total ,(array s) n))]
       [1 `(* 0.125 (total (ramp n ,(constant)) n))]
       [1 `(digest ,(array s) n)]
       [1 `(halve-first! ,(array s) n)]
       [1 `(put! ,(array s) ,(index s) ,(sub))]
       [1 `(g-put! ,(index s) ,(sub))]
       [1 `(get ,(array s) ,(index s))]
       [1 `(,(pick 'digest 'halve-first!) ,(an-array d s) n)]
       [1 `(vector-ref ,(an-array d s) ,(index s))]
       [1 `(if ,(test d s) ,(sub) ,(sub))]
       [1 (let ([x (name 's)]) `(let ((,x ,(sub))) ,(value (- d 1) (with s #:scalar x))))]
       [1 (let* ([x (name 's)] [s1 (with s #:scalar x)])
            `(let ((,x ,(sub))) ,(statement (- d 1) s1) ,(value (- d 1) s1)))]
       [1 (if (null? earlier)
              `(g-get 3)
              `(* 0.25 (,(one-of earlier) ,(array s) ,(array s) m n ,(sub) ,(index s))))]
       [1 (if (null? (scope-functions s))
              `(get ,(array s) ,(index s))
              `(,(one-of (scope-functions s)) ,(index s)))])))

;; A loop over a whole array, most of them parallel.
(define (loop s)
  (define i (name 'i))
  (define v (array s))
  (define vi `(vector-ref ,v ,i))
  (define (over . body) `(do ((,i 0 (+ ,i 1))) ((= ,i n)) ,@body))
  (choose
   [2 (over `(vector-set! ,v ,i (+ (* 0.5 ,vi) ,(scalar s))))]
   [2 (over `(vector-set! ,v ,i (+ (* 0.25 (vector-ref ,(array s) ,i)) (* 0.25 (vector-ref ,(array s) ,i)))))]
   [1 (over `(vector-set! ,v ,i (if (> ,vi 8.0) (* 0.125 ,vi) (+ 0.5 (vector-ref ,(array s) ,i)))))]
   [1 (over `(vector-set! ,v ,i (if (< ,vi +inf.0) (max -inf.0 (* 0.5 ,vi)) ,(scalar s))))]
   [1 (let ([t (name 't)])
        (over `(let ((,t (* 0.5 ,vi)))
                 (if (> ,t 2.0) (vector-set! ,v ,i (+ ,t 0.25)) (vector-set! ,v ,i (- 1.5 ,t))))))]
   [1 (let ([t (name 't)] [j (name 'j)])
        (over `(let ((,t 0.0))
                 (do ((,j 0 (+ ,j 1))) ((= ,j 3)) (set! ,t (+ ,t (* 0.125 ,vi))))
                 (vector-set! ,v ,i (+ ,t ,(constant))))))]
   [1 (over `(cond ((< ,vi 1.0) (vector-set! ,v ,i (+ ,(scalar s) ,vi)))
                   ((> ,vi 20.0) (vector-set! ,v ,i 0.5))
                   (else (vector-set! ,v ,i (* 0.75 ,vi)))))]
   [1 (let ([t (name 't)])
        `(let ((,t 0.0)) ,(over `(set! ,t (+ ,t (* 0.125 ,vi)))) (set! acc (+ acc ,t))))]))

(define (statements k d s) (for/list ([_ k]) (statement d s)))
(define (statement d s)
  (define (count! e) `(set! acc (+ acc ,e)))
  (define (sub [s s]) (statement (- d 1) s))
  (define (two [s s]) (statements 2 (- d 1) s))
  (define (at v) `(vector-ref ,v ,(index s)))
  ;; a new array is worth using: it stands twice among the names
  (define (with-new w) (with s #:array (list w w)))
  (cond
    [(or (<= d 0) (chance 0.3))
     (choose [4 (loop s)]
             [1 `(twice! ,(array s) n)]
             [1 `(shade! ,(array s) ,(array s) n ,(scalar s))]
             [1 `(copy-to! ,(array s) ,(array s) n)]
             [1 `(g-shade! n ,(constant))]
             [2 `(vector-set! ,(array s) ,(index s) ,(value 1 s))])]
    [else
     (choose
      [2 `(vector-set! ,(array s) ,(index s) ,(value d s))]
      [1 `(set! acc (+ (* 0.5 acc) ,(value d s)))]
      [1 `(vector-set! m ,(random 3) (make-vector n ,(constant)))]
      [(if names-change? 2 0)
       (let ([a (one-of (scope-arrays s))]) `(set! ,a ,(an-array d s a)))]
      [1 `(begin ,@(two))]
      [1 `(if ,(test d s) ,(sub) ,(sub))]
      [1 `(,(pick 'when 'unless) ,(test d s) ,@(two))]
      [1 `(cond (,(test d s) ,(sub)) (,(test d s) ,@(two)) (else ,(sub)))]
      [1 (let ([x (name 's)] [y (name 's)])
           `(let ((,x ,(value (- d 1) s)) (,y ,(value (- d 1) s))) ,@(two (with s #:scalar (list x y)))))]
      [1 (let* ([x (name 's)] [y (name 's)] [s1 (with s #:scalar x)])
           `(let* ((,x ,(value (- d 1) s)) (,y (+ ,x ,(value (- d 1) s1)))) ,@(two (with s1 #:scalar y))))]
      ;; loops of a few turns, the test of one reading an array
      [1 (let ([j (name 'j)])
           `(do ((,j 0 (+ ,j 1))) ((or (= ,j 3) (> ,(at (array s)) ,(pick 6.0 20.0)))) ,@(two (with s #:index j))))]
      [1 (let ([j (name 'j)])
           `(do ((,j 0 (+ ,j 1))) ((>= ,j (if (> ,(at (array s)) 3.0) 2 3))) ,(sub (with s #:index j))))]
      [1 (let ([j (name 'j)] [z (name 'z)])
           `(let ((,z 0.0))
              (do ((,j 0 (+ ,j 1)) (z 0.0 (+ z (vector-ref ,(array s) ,j)))) ((= ,j 4) (set! ,z z))
                ,(sub (with s #:index j)))
              ,(count! `(* 0.25 ,z))))]
      [1 (let ([j (name 'j)] [next (name 'next)])
           `(let ,next ((,j 0)) (if (< ,j 3) (begin ,(sub (with s #:index j)) (,next (+ ,j 1))) #f)))]
      ;; arrays that are made, named again and given another value
      [1 (let ([w (name 'w)])
           `(let ((,w ,(pick `(make-vector n ,(value 1 s)) `(ramp n ,(constant)))))
              ,@(two (with-new w))
              ,(count! (at w))))]
      [1 (let ([r (name 'r)]) `(let ((,r (vector-ref m ,(random 3)))) ,@(two (with-new r))))]
      [1 `(vector-set! ,(an-array d s) ,(index s) ,(constant))]
      [2 (let* ([a (array s)] [v (name-for a)]) `(let ((,v ,(an-array d s a))) ,@(two (with-new v))))]
      ;; (not under the name of the top-level g2, which the value may mean)
      [1 (let* ([a (array s)] [v (let new () (let ([v (name-for a)]) (if (eq? v 'g2) (new) v)))] [x (name 's)])
           `(let ((,x ,(value 0 s))) (define ,v ,(an-array 1 s a)) ,@(two (with (with-new v) #:scalar x))))]
      ;; arrays that a loop hands from one name to another
      [1 (let* ([a (array s)] [j (name 'j)] [v (name-for a)] [w (name-for a 'w)] [s1 (with s #:array (list v w v w) #:index j)]
                [made (if (constant-length? a) `(make-vector 40 ,(constant)) `(ramp n ,(constant)))])
           `(do ((,j 0 (+ ,j 1)) (,v ,a ,w) (,w ,(pick (like a s) made) ,v)) ((= ,j 3)) ,@(two s1)))]
      [1 (let* ([a (array s)] [j (name 'j)] [v (name-for a)] [w (name-for a 'w)] [next (name 'next)]
                [s1 (with s #:array (list v w v w) #:index j)])
           `(let ,next ((,j 0) (,v ,a) (,w ,(like a s)))
              (if (< ,j 3)
                  (begin ,(sub s1) (,next (+ ,j 1) ,(pick w `(if ,(test 1 s1) ,v ,w) (if (constant-length? a) v `(vector-ref m ,j))) ,v))
                  (put! ,v ,(index s) 1.0))))]
      [1 (let* ([a (array s)] [j (name 'j)] [v (name-for a)] [s1 (with s #:array (list v v) #:index j)])
           `(do ((,j 0 (+ ,j 1)) (,v ,a ,(if (constant-length? a) `(make-vector 40 (vector-ref ,v ,j)) `(ramp n (* 0.5 (vector-ref ,v ,j))))))
                ((= ,j 3) ,(count! `(vector-ref ,v 1)))
              ,(sub s1)))]
      [1 (let ([w (name 'w)])
           `(let ((,w ,(pick `(make-vector n ,(constant)) `(vector-ref m ,(random 3)))))
              ,(sub (with-new w))
              (set! ,w ,(pick `(ramp n ,(value 1 s)) `(vector-ref m ,(random 3))))
              ,(sub (with-new w))
              ,(count! (at w))))]
      ;; functions that capture arrays
      [1 (let ([f (name 'h)] [q (name 'q)])
           `(let ((,f (lambda (,q)
                        ,(pick `(* 0.5 (vector-ref ,(array s) ,q)) `(put! ,(array s) ,q 1.25)))))
              ,@(statements 3 (- d 1) (with s #:function f))))]
      [1 (let ([w (name 'w)] [f (name 'h)] [q (name 'q)])
           `(let ((,w (make-vector n ,(constant))))
              (let ((,f (lambda (,q) (set! ,w (ramp n (* 0.5 (vector-ref ,w ,q)))) (vector-ref ,w ,q))))
                ,(count! `(,f ,(index s)))
                ,(sub (with-new w))
                ,(count! `(+ (,f ,(index s)) ,(at w))))))])]))

;;[ja] 配列を共有する関数を COUNT 個。各呼び出しの後に、値とすべての配列の要約を表示する。
(define (arrays count depth)
  (set! earlier '())
  (set! names-change? (chance 0.25))
  (define definitions
    (for/list ([k count])
      (define f (string->symbol (format "f~a" k)))
      (define inner? (chance 0.4))      ; an array and a function defined inside
      (define s (scope (if inner? '(a b u u) '(a b)) '(x acc) '(k) (if inner? '(peek) '())))
      (begin0
        `(define (,f a b m n x k)
           ,@(if inner?
                 '((define u (make-vector n 1.5)) (define (peek i) (* 0.5 (vector-ref u i))))
                 '())
           (let ((acc 0.0)) ,@(statements 3 depth s) (+ acc ,(value 2 s))))
        (set! earlier (cons f earlier)))))
  `(,@array-helpers
    ,@definitions
    (define (main)
      (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 0.5)) (m (make-vector 3 (make-vector n 0.0))))
        (do ((i 0 (+ i 1))) ((= i 3)) (vector-set! m i (make-vector n (* 1.0 i))))
        ,@(append*
           (for/list ([f (reverse earlier)] [k (in-naturals)])
             `((do ((i 0 (+ i 1))) ((= i n))
                 (vector-set! a i (* 0.125 (remainder (+ i ,k) 17)))
                 (vector-set! b i (- 3.0 (* 0.0625 i))))
               (display ,(format "~a " f))
               (display (,f a ,(if (chance 0.15) 'a 'b) m n ,(constant) ,(random 40)))
               ,@(append* (for/list ([v '(a b g (vector-ref m 0) (vector-ref m 2))])
                            `((display " ") (display (digest ,v n)))))
               (newline))))
        0))))

;; 2 COUNT statements and definitions in turn, then every variable.
;;[ja] トップレベルに文と定義を交互に並べ、最後に全部の変数を表示する。
(define (toplevel count depth)
  (set! earlier '())
  (set! names-change? (chance 0.25))
  (define-values (forms s)
    (for/fold ([forms '()] [s (scope '(g g2 g) '(x0 acc) '(k0) '())]
               #:result (values (reverse forms) s))
              ([_ (* 2 count)])
      (choose
       [2 (values (cons (statement (- depth 1) s) forms) s)]
       [1 (let ([x (name 'x)]) (values (cons `(define ,x ,(value 2 s)) forms) (with s #:scalar x)))]
       [1 (let ([a (name 'a)])
            (values (cons `(define ,a (,(pick 'make-vector 'ramp) n ,(value 1 s))) forms) (with s #:array a)))]
       [1 (let* ([old (array s)] [a (name (if (constant-length? old) 'ga 'a))]) ; another name
            (values (cons `(define ,a ,(an-array 1 s old)) forms) (with s #:array a)))])))
  `((define n 40)
    ,@array-helpers
    (define g2 (make-vector 40 0.5))
    (define m (make-vector 3 (make-vector n 0.0)))
    (define acc 0.0) (define x0 1.5) (define k0 5)
    (vector-set! m 0 (make-vector n 1.0)) (vector-set! m 1 (make-vector n 2.0)) (vector-set! m 2 (make-vector n 0.25))
    ,@forms
    ,@(append* (for/list ([x (append (scope-scalars s)
                                     (map (lambda (a) `(digest ,a n)) (remove-duplicates (scope-arrays s))))])
                 `((display ,x) (display " "))))
    (newline)))

;;;; ---- tables ----

;; Vectors that something other than a name has: tables with the keys 0 to
;; 3 (h, an argument, and g, of the top level), arrays of four rows (m, an
;; argument), lists of three, promises, functions without arguments.  One
;; vector may be in several of them, and is written through any, or by a
;; function of a number that captures its name.  Some programs have a vector,
;; an array, a list and a promise of the top level as well, and in some
;; there are holders of arrays and of tables: a vector is two or three deep
;; in them.  What there is to name: a table of names by kind.
;;[ja] 名前以外のものが持つベクタ: 表、配列の配列、リスト、promise、引数の無い関数。
;;[ja] 同じベクタがいくつもの場所にあり、どこからでも書かれる。配列や表を持つ入れ物が加わる
;;[ja] プログラムもあり、そこではベクタが 2 段、3 段の中にある。
(define (add s kind . names) (hash-update s kind (lambda (l) (append names l)) '()))
(define (any s kind) (one-of (hash-ref s kind)))
(define (some s kind weight) (if (null? (hash-ref s kind '())) 0 weight))
(define (key s) (if (or (zero? (some s 'key 1)) (chance 0.5)) (random 4) (any s 'key)))

(define table-helpers
  '((define g (make-hash))
    (define (digest v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ (* 0.5 s) (vector-ref v i)))) s))
    (define (twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
    (define (shade! v w n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (* 0.25 (vector-ref v i)) (* 0.5 (vector-ref w i)) x))))
    (define (ramp n x)
      (let ((v (make-vector n x)))
        (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i))))
        v))
    (define (row k) (hash-ref g k))
    (define (filed! t k v) (hash-set! t k v) v)
    (define (renewed! t k n x) (let ((v (make-vector n x))) (hash-set! t k v) v))
    (define (exchange! t j k) (let ((v (hash-ref t j))) (hash-set! t j (hash-ref t k)) (hash-set! t k v)))
    (define (keeper v) (lambda () v))
    (define (promised v) (delay v))
    (define (put! v k x) (vector-set! v k x) x)
    (define (by-list! m k l v n x) (vector-set! m k (make-vector n x)) (vector-set! (car l) 7 (* 2.0 x)) (vector-ref v 7))
    (define (by-array! t k o v n x) (hash-set! t k (make-vector n x)) (vector-set! (vector-ref o 1) 7 (* 2.0 x)) (vector-ref v 7))
    (define (start! a b m h n x)
      (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (+ x (* 0.25 i))) (vector-set! b i (- 3.0 (* 0.0625 i))))
      (do ((k 0 (+ k 1))) ((= k 4))
        (vector-set! m k (ramp n (+ x k)))
        (hash-set! h k (ramp n (- x k)))
        (hash-set! g k (make-vector n (* x k)))))
    (define (show a b m h n)
      (display " ") (display (digest a n)) (display " ") (display (digest b n))
      (do ((k 0 (+ k 1))) ((= k 4))
        (display " ") (display (digest (vector-ref m k) n))
        (display " ") (display (digest (hash-ref h k) n))
        (display " ") (display (digest (hash-ref g k) n)))
      (newline))))

;; The four rows of an array.  With holders of arrays, the arrays of a
;; program are all of a constant length or all of one that is known when it
;; runs: std::array and std::vector, which one holder cannot both have.
;;[ja] 行が 4 つの配列。配列を持つ入れ物があるプログラムでは、長さが定数のものと実行時に決まる
;;[ja] ものを混ぜない(C++ の型が違い、1 つの入れ物には入らない)。
(define lengths 'either)
(define (array-of rows)
  (cond [(eq? lengths 'run-time) `(four ,@rows (quotient n 10))]
        [else `(,(pick 'vector 'vector 'quad) ,@rows)]))
(define (array-filled size row)
  (case lengths
    [(either) `(make-vector 4 ,row)]
    [(constant) `(vector ,@(make-list 4 row))]
    [else `(make-vector (quotient ,size 10) ,row)]))
(define (array-helpers-of-rows)
  (if (eq? lengths 'run-time)
      '((define (four a b c d k)
          (let ((m (make-vector k a))) (vector-set! m 1 b) (vector-set! m 2 c) (vector-set! m 3 d) m)))
      '((define (quad a b c d) (vector a b c d)))))
;; the same vectors in an array, or in a list, of its own
(define (mapped how x) (let ([r (name 'r)]) `(,how (lambda (,r) ,r) ,x)))
(define (new-array s)
  (choose [4 (array-of (for/list ([_ 4]) (vector-to-keep 0 s)))]
          [1 `(vector-copy ,(some-array s))]
          [1 (mapped 'vector-map (some-array s))]))
(define (new-list s)
  (choose [3 `(list ,@(for/list ([_ 3]) (vector-to-keep 0 s)))]
          [(some s 'list 1) (mapped 'map (any s 'list))]))

;; an array, a table that is there: by its name, or in a holder of such, which has two
(define nested? #f)
(define (some-array s) (one-of-kind s 'array))
(define (some-table s) (one-of-kind s 'table))
(define (one-of-kind s kind)
  (define (held how) (string->symbol (format "~a of ~as" how kind)))
  (define (from how form) (let ([k (held how)]) (list (some s k 2) (lambda () (form (any s k))))))
  (define ways
    (list (list 4 (lambda () (any s kind)))
          (from 'vector (lambda (x) `(vector-ref ,x ,(random 2))))
          (from 'list (lambda (x) (pick `(car ,x) `(car (cdr ,x)))))
          (from 'promise (lambda (x) `(force ,x)))
          (from 'function list)
          (from 'table (lambda (x) `(hash-ref ,x ,(random 2))))))
  (let next ([r (random (apply + (map car ways)))] [ways ways])
    (if (< r (caar ways)) ((cadar ways)) (next (- r (caar ways)) (cdr ways)))))
(define (a-vector d s)                  ; one that is there
  (define (sub) (a-vector (- d 1) s))
  (define deep (if (> d 0) 1 0))
  (choose [4 (any s 'vector)]
          [4 `(hash-ref ,(some-table s) ,(key s))]
          [(if nested? 3 1) `(vector-ref ,(some-array s) ,(key s))]
          [1 `(row ,(key s))]
          [(some s 'list 2) (let ([l (any s 'list)]) (pick `(car ,l) `(car (cdr ,l)) `(list-ref ,l ,(random 3))))]
          [(some s 'promise 2) `(force ,(any s 'promise))]
          [(some s 'function 2) `(,(any s 'function))]
          [deep `(if ,(truth s) ,(sub) ,(sub))]
          [deep `(begin ,(change (- d 1) s) ,(sub))]
          [deep `(filed! ,(some-table s) ,(key s) (hash-ref ,(some-table s) ,(key s)))]
          [deep `(renewed! ,(some-table s) ,(key s) n ,(constant))]
          [deep (let ([v (name 'v)]) `(let ((,v ,(sub))) ,(change (- d 1) (add s 'vector v v)) ,v))]))
(define (vector-to-keep d s)            ; ... or a new one
  (if (chance 0.35)
      (choose [2 `(make-vector n ,(constant))]
              [1 `(ramp n ,(constant))]
              [1 `(vector-copy ,(a-vector 0 s))]
              [1 `(if ,(truth s) ,(a-vector 0 s) (begin ,(change 0 s) (make-vector n ,(constant))))])
      (a-vector d s)))
;; what set! gives a name, with the number X to make it of
(define (another-vector x s) (if (chance 0.3) `(ramp n ,x) (vector-to-keep 0 s)))
(define (amount s)
  (choose [2 (constant)] [1 'x] [3 `(vector-ref ,(a-vector 0 s) ,(random 40))] [1 `(* 0.125 (digest ,(vector-to-keep 0 s) n))]
          [1 `(put! ,(a-vector 0 s) ,(random 40) ,(constant))]
          [1 (by-two-names s)]))
;; a function that gives a place another vector while one of its arguments is
;; the vector from there, and writes that by a holder made for the call
;;[ja] 引数のベクタの元の場所に別のベクタを入れ、前のベクタには、引数の場所で作った入れ物から書く関数を呼ぶ。
(define (by-two-names s)
  (define array? (chance 0.5))
  (define place `(,(if array? (some-array s) (some-table s)) ,(key s)))
  (define (one) (if (chance 0.7) (cons (if array? 'vector-ref 'hash-ref) place) (a-vector 0 s)))
  (define holder (if array? `(list ,(one) ,(one)) (array-of (list (one) (one) (one) (one)))))
  `(,(if array? 'by-list! 'by-array!) ,@place ,holder ,(one) n ,(constant)))
(define (truth s) `(,(pick '> '<) (vector-ref ,(a-vector 0 s) ,(random 40)) ,(pick 1.0 4.0 10.0)))

;; A vector handed from one holder to the next, two or three times, then
;; written where one of them has it and read where another has: with a copy
;; at any step the two would be different vectors.
;;[ja] 1 つのベクタを持ち主から持ち主へ 2、3 回渡し、どれかの場所で書いて、別の場所で読む。
(define (handed-on s)
  (define k (random 40))
  (define (new) `(make-vector n ,(constant)))
  (let next ([steps (pick 2 2 3)] [e (a-vector 0 s)] [places '()] [s s])
    (define all (cons e places))        ; expressions for it
    (define (then e s) (next (- steps 1) e all s))
    (define (in-new kind prefix make e) ; a holder made here; E: the vector, given the holder's name
      (let ([x (name prefix)]) `(let ((,x ,(make))) ,(then (e x) (add s kind x)))))
    (define (put form e) `(begin ,form ,(then e s))) ; .. or one that is there
    (if (zero? steps)
        `(begin ,@(if (chance 0.3) (list (change 0 s)) '())
                (vector-set! ,(one-of all) ,k ,(amount s))
                (set! acc (+ acc (vector-ref ,(one-of all) ,k))))
        (choose
         [2 (in-new 'vector 'v (lambda () e) values)]
         [2 (in-new 'array 'm (lambda () (array-of (list e (new) (new) (new)))) (lambda (m) `(vector-ref ,m 0)))]
         [1 (in-new 'list 'l (lambda () `(list ,e ,(new) ,(new))) (lambda (l) `(car ,l)))]
         [1 (in-new 'promise 'p (lambda () `(delay ,e)) (lambda (p) `(force ,p)))]
         [1 (in-new 'function 'f (lambda () `(lambda () ,e)) list)]
         [1 (let ([v (name 'v)]) `(let ((,v ,(new))) (set! ,v ,e) ,(then v (add s 'vector v))))]
         [2 (let ([h (some-table s)] [k (random 4)]) (put `(hash-set! ,h ,k ,e) `(hash-ref ,h ,k)))]
         [2 (let ([m (some-array s)] [k (random 4)]) (put `(vector-set! ,m ,k ,e) `(vector-ref ,m ,k)))]))))

;; A holder with arrays or tables in it, or another name for one of those,
;; and what USE, of the names there are then, makes of it.
;;[ja] 配列や表を持つ入れ物(または配列・表の別名)を作り、それを使う文を続ける。
(define (holder-of-holders use s)
  (define kind (pick 'array 'array 'table))
  (define (held how) (string->symbol (format "~a of ~as" how kind)))
  (define (one)
    (cond [(chance 0.7) (one-of-kind s kind)]
          [(eq? kind 'array) (new-array s)]
          [else (any s 'table)]))
  (define x (name (if (eq? kind 'array) 'z 't)))
  (define (with kind form) `(let ((,x ,form)) ,@(use (add s kind x x))))
  (choose [2 (with (held 'vector) `(vector ,(one) ,(one)))]
          [2 (with (held 'list) `(list ,(one) ,(one)))]
          [1 (with (held 'promise) `(delay ,(one)))]
          [1 (with (held 'function) `(lambda () ,(one)))]
          [1 `(let ((,x (make-hash))) (hash-set! ,x 0 ,(one)) (hash-set! ,x 1 ,(one)) ,@(use (add s (held 'table) x x)))]
          [2 (with kind (one))]))

;; A statement that writes a vector, or puts one somewhere.
(define (change d s)
  (define (sub [s s]) (change (- d 1) s))
  (define (two [s s]) (list (sub s) (sub s)))
  (define (with-new kind prefix make)   ; a name with a value of the KIND, and what uses it
    (let ([x (name prefix)]) `(let ((,x ,(make))) ,@(two (add s kind x x)))))
  (cond
    [(or (<= d 0) (chance 0.3))
     (choose [5 `(vector-set! ,(a-vector 1 s) ,(random 40) ,(amount s))]
             [3 `(hash-set! ,(some-table s) ,(key s) ,(vector-to-keep 1 s))]
             [1 `(vector-set! ,(some-array s) ,(key s) ,(vector-to-keep 1 s))]
             [(if names-change? 1 0) `(vector-fill! ,(some-array s) ,(vector-to-keep 0 s))]
             [(some s '|vector of arrays| 1) `(vector-set! ,(any s '|vector of arrays|) ,(random 2) ,(some-array s))]
             [(some s '|table of arrays| 1) `(hash-set! ,(any s '|table of arrays|) ,(random 2) ,(some-array s))]
             [(some s '|vector of tables| 1) `(vector-set! ,(any s '|vector of tables|) ,(random 2) ,(some-table s))]
             [(some s '|table of tables| 1) `(hash-set! ,(any s '|table of tables|) ,(random 2) ,(some-table s))]
             [1 `(twice! ,(a-vector 1 s) n)]
             [1 `(shade! ,(a-vector 0 s) ,(a-vector 0 s) n ,(amount s))]
             [1 `(exchange! ,(some-table s) ,(key s) ,(key s))]
             [(some s 'writer 3) `(,(any s 'writer) ,(amount s))]
             [(if names-change? 2 0) `(set! ,(any s 'vector) ,(vector-to-keep 1 s))]
             [1 `(set! acc (+ acc ,(amount s)))]
             [1 (let ([i (name 'i)] [v (a-vector 0 s)] [w (a-vector 0 s)])
                  `(do ((,i 0 (+ ,i 1))) ((= ,i n)) (vector-set! ,v ,i (+ (* 0.5 (vector-ref ,w ,i)) ,(constant)))))])]
    [else
     (choose
      [4 (with-new 'vector 'v (lambda () (vector-to-keep (- d 1) s)))]
      [1 (let* ([v (name 'v)] [s1 (add s 'vector v v)])
           `(let ((,v ,(vector-to-keep 0 s)))
              ,(sub s1)
              (set! ,v ,(another-vector (amount s) s))
              ,(sub s1)))]
      ;; a function that captures a vector's name, and may give it another one
      [2 (let* ([v (name 'v)] [f (name 'w)] [y (name 'y)] [used (two (add (add s 'vector v v) 'writer f f))]
                [body `(,@(if (chance 0.5) `((set! ,v ,(another-vector y s))) '())
                        ,(pick `(vector-set! ,v ,(random 40) ,y) `(hash-set! ,(some-table s) ,(key s) ,v) `(twice! ,v n))
                        (+ ,y ,(constant)))])
           `(let ((,v ,(vector-to-keep 0 s)))
              ,@(if (chance 0.5) `((define (,f ,y) ,@body) ,@used) `((let ((,f (lambda (,y) ,@body))) ,@used)))
              (set! acc (+ acc (vector-ref ,v ,(random 40))))))]
      [1 (let ([t (name 't)] [k (name 'k)])
           `(let ((,t (make-hash)))
              ,(pick `(do ((,k 0 (+ ,k 1))) ((= ,k 4)) (hash-set! ,t ,k ,(vector-to-keep 0 (add s 'key k))))
                     `(begin ,@(for/list ([k 4]) `(hash-set! ,t ,k ,(vector-to-keep 0 s)))))
              ,@(two (add s 'table t t))))]
      [2 (handed-on s)]
      [(if nested? 4 0) (holder-of-holders two s)]
      [1 (with-new 'array 'm (lambda () (new-array s)))]
      [1 (with-new 'list 'l (lambda () (new-list s)))]
      [1 (with-new 'promise 'p (lambda () `(delay ,(vector-to-keep (- d 1) s))))]
      [1 (with-new 'function 'f (lambda () `(lambda () ,(vector-to-keep (- d 1) s))))]
      ;; ... that keeps a name whose scope has ended
      [1 (let ([kind (pick 'promise 'function)] [v (name 'v)] [e (a-vector 0 s)])
           (define kept (if (eq? kind 'promise) `(delay ,v) `(lambda () ,v)))
           (with-new kind 'f (lambda () (pick `(let ((,v ,e)) ,kept) `(,(if (eq? kind 'promise) 'promised 'keeper) ,e)))))]
      [1 `(if ,(truth s) ,(sub) ,(sub))]
      [1 `(when ,(truth s) ,@(two))]
      [2 (let ([k (name 'k)]) `(do ((,k 0 (+ ,k 1))) ((= ,k 4)) ,@(two (add s 'key k k))))]
      ;; a loop that hands a vector on
      [1 (let* ([k (name 'k)] [v (name 'v)] [s1 (add s 'vector v v)])
           `(do ((,k 0 (+ ,k 1)) (,v ,(vector-to-keep 0 s) ,(vector-to-keep 0 s1))) ((= ,k 3)) ,(sub (add s1 'key k))))]
      [1 (let* ([k (name 'k)] [v (name 'v)] [next (name 'next)] [s1 (add s 'vector v v)])
           `(let ,next ((,k 0) (,v ,(vector-to-keep 0 s)))
              (if (< ,k 3)
                  (begin ,(sub (add s1 'key k)) (,next (+ ,k 1) ,(vector-to-keep 0 s1)))
                  (put! ,v ,(random 40) 1.0))))]
      ;; a walk through a vector, or through the vectors of an array or a list, which may get others meanwhile
      [2 (let ([v (name 'v)] [x (name 'x)])
           `(let ((,v (vector-map (lambda (,x) ,(sub) (+ ,x ,(constant))) ,(a-vector 0 s)))) ,@(two (add s 'vector v v))))]
      [1 (let ([v (name 'v)] [listed? (and (positive? (some s 'list 1)) (chance 0.5))])
           `(,(if listed? 'for-each 'vector-for-each) (lambda (,v) ,@(two (add s 'vector v v))) ,(if listed? (any s 'list) (some-array s))))]
      ;; ... and one in an expression
      [1 (let* ([k (name 'k)] [v (name 'v)] [next (name 'next)] [s1 (add (add s 'vector v v) 'key k)])
           (define (after-use e) (if (chance 0.3) e `(begin ,(if (chance 0.6) `(twice! ,v n) (change 0 s1)) ,e)))
           `(set! acc (+ acc (let ,next ((,k 0) (,v ,(vector-to-keep 0 s)))
                               (if (= ,k 3)
                                   ,(after-use `(digest ,v n))
                                   (,next (+ ,k 1) ,(after-use (vector-to-keep 0 s1))))))))])]))

;;[ja] 関数を COUNT 個。呼び出すたびに表と配列を作り直し、後で全部の要約を表示する。表の中のベクタに
;;[ja] 書いてもう一度表示するので、どことどこが同じベクタかも答えに出る。
;; those of the top level: the definitions, and the names by kind
(define (top-level-holders s)
  (define (new) `(make-vector size ,(constant)))
  (define (one) (if (chance 0.6) 'top-v (new)))
  (values
   `((define size 40)
     (define top-v ,(new))
     (define top-m ,(if (or (eq? lengths 'run-time) (chance 0.5)) (array-filled 'size (one)) `(vector ,(one) ,(new) ,(one) ,(one))))
     (define top-l (list ,(one) ,(new) ,(one)))
     (define top-p (delay ,(one)))
     (define (show-top n)
       (display " ") (display (digest top-v n)) (display " ") (display (digest (force top-p) n))
       (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (digest (vector-ref top-m k) n)))
       (do ((k 0 (+ k 1))) ((= k 3)) (display " ") (display (digest (list-ref top-l k) n)))
       (newline)))
   (for/fold ([s s]) ([x '((vector top-v) (array top-m) (list top-l) (promise top-p))])
     (apply add s x))))
(define (tables count depth)
  (define s0 (hash 'vector '(a b) 'table '(h h g) 'array '(m)))
  (set! names-change? (chance 0.3))
  (set! nested? (chance 0.4))
  (set! lengths (if nested? (pick 'constant 'run-time) 'either))
  (define top? (chance 0.4))
  (define-values (top s) (if top? (top-level-holders s0) (values '() s0)))
  (define definitions
    (for/list ([k count])
      `(define (,(string->symbol (format "f~a" k)) a b m h n x)
         (let ((acc 0.0)) ,@(for/list ([_ 3]) (change depth s)) (+ acc ,(amount s))))))
  `(,@table-helpers
    ,@(array-helpers-of-rows)
    ,@top
    ,@definitions
    (define (main)
      (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 0.5)) (m ,(array-filled 'n '(make-vector n 0.0))) (h (make-hash)))
        ,@(append*
           (for/list ([d definitions])
             (define f (caadr d))
             `((start! a b m h n ,(constant))
               (display ,(format "~a " f))
               (display (,f a b m h n ,(constant)))
               (show a b m h n)
               ,@(if top? '((show-top n)) '())
               (vector-set! (hash-ref h ,(random 4)) 39 50.0)
               (vector-set! (hash-ref g ,(random 4)) 38 70.0)
               (show a b m h n))))
        0))))

;;;; ---- one vector handed on ----

;; Each function takes a vector from somewhere and hands it on, two to four
;; times, each time by another way: a name, an element of an array or a
;; list, an entry of a table, a promise, a loop's variable, an argument.  It
;; writes the vector at one of these places and reads it at another, and
;; does nothing else, or asks whether two of them have one vector: what
;; differs says which ways do.
;;[ja] 1 つのベクタを、名前・配列・リスト・表・promise・ループの変数・引数などを通して 2〜4 回渡し、その
;;[ja] どこかで書いて別のどこかで読むだけの関数。2 か所が同じベクタかを eq? で尋ねることもある。答えが違えば、
;;[ja] どの渡し方の組み合わせが悪いかがすぐ分かる。
(define helpers '())
(define (helper prefix params . body)   ; a function of the program, by its name
  (define f (name prefix))
  (set! helpers (cons `(define (,f ,@params) ,@body) helpers))
  f)
;; Something that holds vectors: what makes one of X and U, and where X is
;; in the holder H.
(define (some-holder)
  (define ((element k) h) `(vector-ref ,h ,k))
  (define (first h) `(car ,h))
  (choose
   [2 (values (lambda (x u) `(vector ,x ,u)) (element 0))]
   [1 (values (lambda (x u) `(vector ,u ,x)) (element 1))]
   [1 (values (lambda (x u) `(make-vector 2 ,x)) (element 1))]
   [1 (values (lambda (x u) `(vector-copy (vector ,x ,u))) (element 0))]
   [1 (values (lambda (x u) `(vector-map (lambda (r) r) (vector ,x ,u))) (element 0))]
   [1 (let ([f (helper 'both '(a b) '(vector a b))]) (values (lambda (x u) `(,f ,x ,u)) (element 0)))]
   [1 (let ([f (helper 'made '(a b) '(let ((m (make-vector 2 a))) (vector-set! m 1 b) m))]) (values (lambda (x u) `(,f ,x ,u)) (element 0)))]
   [2 (values (lambda (x u) `(list ,x ,u)) first)]
   [1 (values (lambda (x u) `(cons ,u (list ,x))) (lambda (h) `(list-ref ,h 1)))]
   [1 (values (lambda (x u) `(map (lambda (r) r) (list ,x ,u))) first)]
   [1 (let ([f (helper 'filed '(a) '(let ((t (make-hash))) (hash-set! t 0 a) t))]) (values (lambda (x u) `(,f ,x)) (lambda (h) `(hash-ref ,h 0))))]
   [1 (values (lambda (x u) `(delay ,x)) (lambda (h) `(force ,h)))]
   [1 (values (lambda (x u) `(lambda () ,x)) (lambda (h) `(,h)))]
   [1 (let ([f (helper 'keeper '(a) '(lambda () a))]) (values (lambda (x u) `(,f ,x)) (lambda (h) `(,h))))]
   [1 (let ([q (name 'q)]) (values (lambda (x u) `(let ((,q ,x)) (delay ,q))) (lambda (h) `(force ,h))))]))
;; One way on for the vector X: where it is then, the variables there are,
;; and what puts the forms that come after into it.
(define (way-on x names)
  (define a (name 'a))
  (define (by-name place around) (values place (cons a names) around))
  (choose
   [2 (by-name a (lambda (es) `(let ((,a ,x)) ,@es)))]
   [7 (let-values ([(make at) (some-holder)]) (by-name (at a) (lambda (es) `(let ((,a ,(make x 'u))) ,@es))))]
   [1 (let-values ([(make at) (some-holder)]) (values (at (make x 'u)) names (lambda (es) `(begin ,@es))))]
   [1 (let-values ([(make at) (some-holder)] [(outside at-outside) (some-holder)])
        (by-name (at (at-outside a)) (lambda (es) `(let ((,a ,(outside (make x 'u) (make 'u 'u)))) ,@es))))]
   [1 (by-name `(hash-ref ,a 0) (lambda (es) `(let ((,a (make-hash))) (hash-set! ,a 0 ,x) ,@es)))]
   [1 (by-name `(vector-ref ,a 0) (lambda (es) `(let ((,a (make-vector 2 u))) (vector-set! ,a 0 ,x) ,@es)))]
   [1 (by-name a (lambda (es) `(let ((,a (make-vector n 0.0))) (set! ,a ,x) ,@es)))]
   [1 (let ([f (helper 'one '(a b n) '(if (> n 1) a b))]) (values `(,f ,x u n) names (lambda (es) `(begin ,@es))))]
   [1 (by-name a (lambda (es) `(let ((,a (if (> n 1) ,x u))) ,@es)))]
   [1 (let ([i (name 'i)]) (by-name a (lambda (es) `(do ((,i 0 (+ ,i 1)) (,a u ,x)) ((= ,i 1) ,@es)))))]
   [1 (let ([i (name 'i)] [next (name 'next)]) (by-name a (lambda (es) `(let ,next ((,i 0) (,a u)) (if (< ,i 1) (,next (+ ,i 1) ,x) (begin ,@es))))))]
   [2 (by-name a (lambda (es) `(,(apply helper 'rest `(,@names ,a) es) ,@names ,x)))]))
(define (written-at p)
  (define c (constant))
  (choose
   [3 `(vector-set! ,p 0 ,c)]
   [1 `(put! ,p ,c)]
   [1 `(vector-fill! ,p ,c)]
   [1 (let ([j (name 'j)]) `(do ((,j 0 (+ ,j 1))) ((= ,j n)) (vector-set! ,p ,j ,c)))]
   [1 (let ([q (name 'q)]) `(let ((,q ,p)) (vector-set! ,q 0 ,c)))]
   [1 (let ([z (name 'z)]) `((lambda (,z) (vector-set! ,p 0 ,z)) ,c))]
   [1 (let ([w (name 'w)] [z (name 'z)]) `(let ((,w (lambda (,z) (vector-set! ,p 0 ,z)))) (,w ,c)))]
   [1 `(when (> n 2) (vector-set! ,p 0 ,c))]))
(define (read-at p)
  (choose
   [3 `(vector-ref ,p 0)]
   [1 `(first-of ,p)]
   [1 `(total ,p n)]
   [1 (let ([q (name 'q)]) `(let ((,q ,p)) (vector-ref ,q 0)))]
   [1 (let ([z (name 'z)]) `((lambda (,z) (+ ,z (vector-ref ,p 0))) 0.125))]))
(define (handed count depth)
  (set! helpers '())
  (define given '(v u h m l n p acc))
  (define functions
    (for/list ([k count])
      (define-values (places names arounds)
        (for/fold ([places (list (pick 'v 'v '(hash-ref h 1) '(vector-ref m 1) '(car l) '(force p) 'top-v))] [names given] [arounds '()]) ([_ (+ 2 (random depth))])
          (define-values (place more around) (way-on (car places) names))
          (values (cons place places) more (cons around arounds))))
      (define ends (list (first places) (last places)))
      (define here (if (chance 0.5) (one-of places) (one-of ends)))
      (define there (one-of (remove here (if (chance 0.5) places ends))))
      (define acts
        `(,@(if (chance 0.4) `((set! acc ,(read-at there))) '())
          ,(written-at here)
          ,@(if (chance 0.3) (list (written-at (one-of places))) '())
          (+ acc ,(read-at there)
             ,@(if (chance 0.3) `((if (,(pick 'eq? 'eq? 'eqv? 'equal?) ,(one-of places) ,(pick 'u 'v (one-of places))) 8.0 0.0)) '()))))
      `(define (,(string->symbol (format "f~a" k)) ,@given) ,@(for/fold ([es acts]) ([around arounds]) (list (around es))))))
  `((define size 4)
    (define top-v (make-vector size 0.125))
    (define (put! v c) (vector-set! v 0 c) 0)
    (define (first-of v) (vector-ref v 0))
    (define (total v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))
    ,@(reverse helpers)
    ,@functions
    (define (main)
      (let ((n 4))
        ,@(for/list ([f functions])
            `(let ((v (make-vector n 0.25)) (u (make-vector n 0.5)) (h (make-hash)) (m (make-vector 2 (make-vector n 0.0))) (l (list (make-vector n 1.25) (make-vector n 1.75))))
               (vector-fill! top-v 0.125)
               (hash-set! h 1 (make-vector n 0.75))
               (vector-set! m 1 (make-vector n 0.625))
               (display (,(caadr f) v u h m l n (delay v) 0.0))
               (for-each (lambda (x) (display " ") (display (total x n))) (list v u (hash-ref h 1) (vector-ref m 1) (car l) top-v))
               (newline)))
        0))))

;;;; ---- vectors of several lengths ----

;; Functions that hand vectors and arrays of rows to one another: of constant
;; lengths and of lengths known only when the program runs, made of integers and
;; of reals, all to the same few functions, which stand in any order.  A vector
;; may have two to four elements wherever it goes, and one more by (longer v x).
;;[ja] 長さが定数のものと実行時に決まるもの、整数で作ったものと実数で作ったもののベクタや行の配列を、
;;[ja] 同じ関数どうしで渡し合うプログラム。関数の並ぶ順もまちまち。長さはどこでも 2〜4(longer で 1 つ伸びる)。
(define signatures '())                 ; ((function KIND ..) ..), a kind one of vec, rows, real
(define (a-vec d s)                     ; what gives a vector
  (define (sub) (a-vec (- d 1) s))
  (define there (some s 'vec 4))
  (choose
   [there (any s 'vec)]
   [(some s 'rows 4) `(vector-ref ,(any s 'rows) ,(random 2))]
   [(if (> d 0) 1 0) `(if ,(comparison s) ,(sub) ,(sub))]
   [(if (> d 0) 1 0) `(vector-copy ,(sub))]
   [(if (> d 0) 1 0) `(same ,(sub))]
   [(if (and (> d 0) (pair? (hash-ref s 'rows))) 1 0) `(row-of ,(any s 'rows) ,(random 2))]
   [(if (> d 0) 1 0) `(longer ,(sub) ,(constant))]
   [(if (> d 0) 1 0) `(scaled ,(sub) ,(constant))]
   [(- 5 there) (new-vec)]))
(define (new-vec)
  (define k (+ 2 (random 3)))
  (choose
   [3 `(vector ,@(for/list ([_ k]) (constant)))]
   [2 `(vector ,@(for/list ([_ k]) (random 9)))]
   [1 `(make-vector ,k ,(constant))]
   [2 `(make-vector n ,(constant))]
   [1 `(make-vector n ,(random 9))]))
(define (some-rows d s)                 ; ... and an array of them
  (choose
   [(some s 'rows 3) (any s 'rows)]
   [4 `(vector ,(a-vec d s) ,(a-vec d s))]
   [1 `(vector ,(a-vec d s) ,(a-vec d s) ,(a-vec d s))]
   [1 `(make-vector 2 ,(a-vec d s))]))
(define (comparison s) `(,(pick '> '<) ,(a-real 0 s) ,(pick 1.0 2.0 4.0 8.0)))
(define (a-real d s)
  (define (sub [s s]) (a-real (- d 1) s))
  (define deep (if (> d 0) 1 0))
  (choose
   [2 `(vector-ref ,(a-vec 0 s) ,(random 2))]
   [2 `(total ,(a-vec (- d 1) s))]
   [1 `(vector-length ,(a-vec (- d 1) s))]
   [(some s 'real 1) (any s 'real)]
   [deep `(+ ,(sub) (* 0.5 ,(sub)))]
   [deep `(dot ,(a-vec (- d 1) s) ,(a-vec (- d 1) s))]
   [(* 4 deep (if (null? signatures) 0 1)) (call-of (one-of signatures) (- d 1) s)]
   [(* 2 deep) (let ([v (name 'v)]) `(let ((,v ,(a-vec (- d 1) s))) ,@(some-acts (- d 1) (add s 'vec v) (list v)) ,(sub (add s 'vec v))))]
   [(* 2 deep) (let ([m (name 'm)]) `(let ((,m ,(some-rows (- d 1) s))) ,@(some-acts (- d 1) (add s 'rows m) '()) ,(sub (add s 'rows m))))]
   [(* 2 deep (some s 'rows 1))         ; over the rows
    (let ([i (name 'i)] [x (name 'x)] [r (name 'r)] [m (any s 'rows)])
      `(do ((,i 0 (+ ,i 1)) (,x 0.0 (+ (* 0.5 ,x) (let ((,r (vector-ref ,m ,i))) ,(sub (add s 'vec r)))))) ((= ,i (vector-length ,m)) ,x)))]
   [deep                                ; a loop's variable, one vector after another
    (let ([i (name 'i)] [x (name 'x)] [r (name 'r)] [next (name 'next)])
      (define in (add s 'vec r))
      `(let ,next ((,i 0) (,r ,(a-vec (- d 1) s)) (,x 0.0))
         (if (= ,i 3) ,x (,next (+ ,i 1) ,(a-vec (- d 1) in) (+ (* 0.5 ,x) ,(sub in))))))]))
(define (call-of signature d s)
  (cons (car signature)
        (append (for/list ([kind (cdr signature)])
                  (case kind [(vec) (a-vec d s)] [(rows) (some-rows d s)] [else (a-real d s)]))
                '(n))))
(define (some-acts d s names)           ; statements; NAMES may be given another vector
  (for/list ([_ (random 3)])
    (choose
     [2 `(vector-set! ,(a-vec 0 s) ,(random 2) ,(a-real d s))]
     [1 `(scale! ,(a-vec 0 s) ,(constant))]
     [1 `(vector-fill! ,(a-vec 0 s) ,(constant))]
     [(some s 'rows 2) `(vector-set! ,(any s 'rows) ,(random 2) ,(a-vec d s))]
     [(some s 'rows 1) `(vector-fill! ,(any s 'rows) ,(a-vec d s))]
     [(if (null? names) 0 2) `(set! ,(one-of names) ,(a-vec d s))])))
(define (several-lengths count depth)
  (set! signatures '())
  (define functions
    (for/list ([k count])
      (define f (string->symbol (format "f~a" k)))
      (define kinds (cons (pick 'vec 'rows) (for/list ([_ (random 3)]) (pick 'vec 'vec 'rows 'real))))
      (define names (for/list ([kind kinds]) (name (case kind [(vec) 'a] [(rows) 'c] [else 'z]))))
      (define s (for/fold ([s (hash 'vec '() 'rows '() 'real '())]) ([kind kinds] [n names]) (add s kind n)))
      (begin0 `(define (,f ,@names n) ,@(some-acts 1 s '()) ,(a-real depth s))
              (set! signatures (cons (cons f kinds) signatures)))))
  (define helpers
    '((define (total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s)))
      (define (dot v w)
        (do ((i 0 (+ i 1)) (s 0.0 (+ s (* (vector-ref v i) (vector-ref w i))))) ((or (= i (vector-length v)) (= i (vector-length w))) s)))
      (define (scale! v c) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (vector-set! v i (* c (vector-ref v i)))))
      (define (same v) v)
      (define (row-of m i) (vector-ref m i))
      (define (longer v x)
        (let ((w (make-vector (+ (vector-length v) 1) x)))
          (do ((i 0 (+ i 1))) ((= i (vector-length v)) w) (vector-set! w i (vector-ref v i)))))
      (define (scaled v c)
        (let ((w (make-vector (vector-length v) 0.0)))
          (do ((i 0 (+ i 1))) ((= i (vector-length v)) w) (vector-set! w i (* c (vector-ref v i))))))))
  `(,@(mixed (append helpers functions))
    (define (main)
      (let ((n 3))
        ,@(for/list ([f (reverse signatures)])
            `(let ((u ,(new-vec)) (w ,(new-vec)) (q (vector ,(new-vec) ,(new-vec))))
               (display ,(call-of f 0 (hash 'vec '(u w) 'rows '(q) 'real '())))
               (for-each (lambda (x) (display " ") (display (total x))) (list u w (vector-ref q 0) (vector-ref q 1)))
               (newline)))
        0))))

;;;; ---- lists and streams ----

;; Functions that make lists and streams, take them apart and hand them on: of
;; integers, of reals and of vectors of three reals.  Lists begin and end as
;; '(), are made by recursion, by loops, by map, by local functions that call
;; one another, and stand in variables of the top level, in a table and in a
;; vector, where a function called may put others while they are gone through.
;; A stream's rest is (delay E) in one program and (lambda () E) in another.
;; The kinds: i, r and v are an integer, a real and a vector, li a list of
;; integers, si a stream of them, and so on.
;;[ja] 整数・実数・長さ 3 のベクタのリストとストリームを作り、ほどき、渡し合う関数。リストは '() で始まるか終わり、
;;[ja] 再帰、ループ、map、互いに呼び合う局所関数で作る。大域変数・表・ベクタに入れたリストは、たどっているあいだに
;;[ja] 呼び出した関数が差し替えることもある。ストリームの残りは、プログラムごとに (delay E) か (lambda () E) で書く。
(define rest-by 'delay)
(define (later e) (if (eq? rest-by 'delay) `(delay ,e) `(lambda () ,e)))
(define (rest-of e) (if (eq? rest-by 'delay) `(force (cdr ,e)) `((cdr ,e))))
(define (kind-of prefix t) (string->symbol (format "~a~a" prefix t)))
(define (with-type base t) (string->symbol (format "~a-~a" base t)))   ; the helper for elements of the type T

(define (of-kind kind d s)
  (case kind
    [(i r v) (an-element kind d s)]
    [(li lr lv) (a-list (type-in kind) d s)]
    [else (a-stream (type-in kind) d s)]))
(define (type-in kind) (string->symbol (substring (symbol->string kind) 1)))
(define (few s) (choose [3 (+ 1 (random 4))] [(some s 'i 1) `(modulo ,(any s 'i) 4)]))   ; how many elements
(define (list-test s)
  (choose
   [2 `(,(pick '< '>) ,(an-element 'i 0 s) ,(random 9))]
   [1 `(,(pick 'null? 'pair?) ,(a-list (pick 'i 'r 'v) 0 s))]
   [1 `(> (length ,(a-list (pick 'i 'r 'v) 0 s)) ,(random 3))]
   [1 `(even? ,(an-element 'i 0 s))]))
;; a call of one of the functions made so far whose value is of the KIND
(define (calls-for kind weight) (if (findf (lambda (g) (eq? (cadr g) kind)) signatures) weight 0))
(define (call-for kind d s)
  (match-define (list* f _ kinds) (one-of (filter (lambda (g) (eq? (cadr g) kind)) signatures)))
  (cons f (map (lambda (kind) (of-kind kind (- d 1) s)) kinds)))

(define (an-element t d s)
  (define (sub [t t]) (an-element t (- d 1) s))
  (define (items [t t]) (a-list t (- d 1) s))
  (define deep (if (> d 0) 1 0))
  (define x (name 'x))
  (define a (name 'a))
  (define (fold t) `(fold ,(pick 'max '+ `(lambda (,x ,a) (+ ,x (* 0.5 ,a)))) ,(if (eq? t 'i) 0 0.0) ,(items t)))
  (choose
   [(some s t 5) (any s t)]
   [3 (case t [(i) (random 9)] [(r) (constant)] [(v) `(vector ,(sub 'r) ,(constant) ,(constant))])]
   [(* 2 deep) `(,(with-type 'first t) ,(items))]
   [deep `(,(with-type 'first-of-stream t) ,(a-stream t (- d 1) s))]
   [(calls-for t (* 2 deep)) (call-for t d s)]
   [(* 2 deep) `(let ((,x ,(sub))) ,@(list-acts 1 (- d 1) (add s t x)) ,(an-element t (- d 1) (add s t x)))]
   [(if (eq? t 'v) 0 (* 2 deep)) `(+ ,(sub) ,(sub))]
   [(if (eq? t 'v) 0 (* 2 deep)) `(,(with-type 'sum t) ,(items))]
   [(if (eq? t 'i) deep 0) `(,(let ([t (pick 'i 'r 'v)]) (with-type 'count t)) ,(items (pick 'i)))]
   [(if (eq? t 'i) (* 2 deep) 0) `(length ,(items (pick 'i 'r 'v)))]
   [deep (pick `(car (reverse (cons ,(sub) ,(items)))) `(list-ref (append ,(items) (list ,(sub) ,(sub))) ,(random 2)))]
   [(if (eq? t 'r) deep 0) `(vector-ref ,(sub 'v) ,(random 3))]))

(define (a-list t d s)
  (define (sub [s s]) (a-list t (- d 1) s))
  (define (item [s s] [t t]) (an-element t (- d 1) s))
  (define deep (if (> d 0) 1 0))
  (define-values (x k acc go og) (values (name 'x) (name 'k) (name 'acc) (name 'go) (name 'og)))
  (define in (add s 'i k))
  (choose
   [(some s (kind-of 'l t) 5) (any s (kind-of 'l t))]
   [2 `(quote ())]
   [2 `(list ,@(for/list ([_ (+ 1 (random 3))]) (an-element t 0 s)))]
   [1 (pick `(hash-ref ,(with-type 'table t) ,(random 3) '()) `(vector-ref ,(with-type 'lists t) ,(random 2)))]
   [(* 3 deep) `(cons ,(item) ,(sub))]
   [deep `(append ,(sub) ,(sub))]
   [(* 2 deep) `(if ,(list-test s) ,(sub) ,(sub))]
   [deep `(,(with-type 'rest t) ,(sub))]
   [deep `(,(with-type 'reversed t) ,(sub))]
   [(* 2 deep) `(reverse ,(sub))]
   [deep `(list-tail (cons ,(item) (cons ,(item) ,(sub))) ,(random 3))]
   [deep `(make-list ,(few s) ,(item))]
   [(* 2 deep) `(,(with-type 'take t) ,(a-stream t (- d 1) s) ,(few s))]
   [(calls-for (kind-of 'l t) (* 3 deep)) (call-for (kind-of 'l t) d s)]
   [(* 2 deep) (let ([t2 (pick 'i 'r 'v)])
                 `(map (lambda (,x) ,@(list-acts 1 0 (add s t2 x)) ,(item (add s t2 x))) ,(a-list t2 (- d 1) s)))]
   [(if (eq? t 'v) 0 deep) `(map - ,(sub))]
   [deep `(,(with-type 'keep t) (lambda (,x) ,(list-test (add s t x))) ,(sub))]
   [(* 2 deep) `(let ,go ((,k 0) (,acc ,(pick ''() (sub)))) (if (>= ,k ,(few s)) ,acc (,go (+ ,k 1) (cons ,(item (add in (kind-of 'l t) acc)) ,acc))))]
   [(* 2 deep) `(let ,go ((,k 0)) (if (>= ,k ,(few s)) ,(pick ''() (sub)) (cons ,(item in) (,go (+ ,k 1)))))]
   [(* 2 deep) `(let ((,acc '())) (do ((,k 0 (+ ,k 1))) ((>= ,k ,(few s))) (set! ,acc (cons ,(item (add in (kind-of 'l t) acc)) ,acc))) ,acc)]
   [deep `(let ()
            (define (,go ,k) (if (<= ,k 0) '() (cons ,(item in) (,og (- ,k 1)))))
            (define (,og ,k) (if (<= ,k 0) '() (cons ,(item in) (,go (- ,k 1)))))
            (,go ,(few s)))]
   [(* 2 deep) `(let ((,acc ,(sub))) ,@(list-acts 2 (- d 1) (add s (kind-of 'l t) acc)) ,(sub (add s (kind-of 'l t) acc)))]))

(define (a-stream t d s)
  (define (sub [s s]) (a-stream t (- d 1) s))
  (define (item [s s] [d (- d 1)]) (an-element t d s))
  (define deep (if (> d 0) 1 0))
  (define-values (x k n go z) (values (name 'x) (name 'k) (name 'n) (name 'go) (name 'z)))
  (define in (add s 'i k))
  (choose
   [(some s (kind-of 's t) 5) (any s (kind-of 's t))]
   [2 `(,(with-type 'from t) ,(an-element t 0 s))]
   [(* 2 deep) `(cons ,(item) ,(later (sub)))]
   [deep `(cons ,(item) ,(later ''()))]
   [deep `(if ,(list-test s) ,(sub) ,(sub))]
   [deep `(if ,(list-test s) '() ,(sub))]
   [(calls-for (kind-of 's t) (* 2 deep)) (call-for (kind-of 's t) d s)]
   [(* 2 deep) `(let ,go ((,k ,(random 3))) (cons ,(item in 0) ,(later `(,go (+ ,k 1)))))]
   [(* 2 deep) `(let ,go ((,k 0)) (if (>= ,k ,(+ 1 (random 4))) '() (cons ,(item in 0) ,(later `(,go (+ ,k 1))))))]
   [(* 2 deep) `(let () (define (,go ,x ,k) (cons ,x ,(later `(,go ,(item (add in t x) 0) (+ ,k 1))))) (,go ,(item) 0))]
   [(* 2 deep) (let ([t2 (pick 'i 'r)])
                 `(let ,go ((,z ,(a-stream t2 (- d 1) s)))
                    (if (null? ,z) '() (let ((,x (car ,z))) (cons ,(item (add s t2 x) 0) ,(later `(,go ,(rest-of z))))))))]
   [deep `(let ((,n ,(an-element 'i 0 s))) (let ,go ((,k 0)) (set! ,n (+ ,n 1)) (cons ,(item (add in 'i n) 0) ,(later `(,go (+ ,k 1))))))]
   [deep `(let ((,z ,(sub))) ,(sub (add s (kind-of 's t) z)))]))

;; Statements: a list, or a vector in one, gives way to another.  Not more
;; than six elements stay where they are kept, so that nothing grows without end.
(define (list-acts most d s)
  (for/list ([_ (random (+ most 1))])
    (define t (pick 'i 'r 'v))
    (define (short) `(,(with-type 'short t) ,(a-list t d s)))
    (define x (name 'x))
    (choose
     [2 `(set! ,(with-type 'top t) ,(short))]
     [1 `(hash-set! ,(with-type 'table t) ,(random 3) ,(short))]
     [1 `(vector-set! ,(with-type 'lists t) ,(random 2) ,(short))]
     [2 `(vector-set! ,(an-element 'v 0 s) ,(random 3) ,(an-element 'r 0 s))]
     [(if (> d 0) 2 0) `(for-each (lambda (,x) ,@(list-acts 1 0 (add s t x)) (set! ,(with-type 'top t) (,(with-type 'short t) (cons ,x ,(with-type 'top t))))) ,(a-list t (- d 1) s))]
     [(if (> d 0) 1 0) `(for-each (lambda (,x) (vector-set! ,x ,(random 3) ,(an-element 'r 0 (add s 'v x)))) ,(a-list 'v (- d 1) s))])))

(define (list-helpers t zero)
  (define (h base) (with-type base t))
  (define next (case t [(i) '(+ x 1)] [(r) '(* 0.5 x)] [(v) '(vector (+ 1.0 (vector-ref x 0)) (vector-ref x 1) 0.25)]))
  (define seen (if (eq? t 'v) '((display (vector-ref x 0)) (display " ") (display (vector-ref x 1))) '((display x))))
  `((define (,(h 'first) l) (if (null? l) ,zero (car l)))
    (define (,(h 'rest) l) (if (null? l) '() (cdr l)))
    (define (,(h 'count) l) (if (null? l) 0 (+ 1 (,(h 'count) (cdr l)))))
    (define (,(h 'reversed) l) (let loop ((l l) (acc '())) (if (null? l) acc (loop (cdr l) (cons (car l) acc)))))
    (define (,(h 'keep) f l) (cond ((null? l) '()) ((f (car l)) (cons (car l) (,(h 'keep) f (cdr l)))) (else (,(h 'keep) f (cdr l)))))
    (define (,(h 'short) l) (let loop ((l l) (k 0)) (if (or (null? l) (= k 6)) '() (cons (car l) (loop (cdr l) (+ k 1))))))
    (define (,(h 'show) l) (for-each (lambda (x) ,@seen (display " ")) l) (display "| "))
    (define (,(h 'from) x) (cons x ,(later `(,(h 'from) ,next))))
    (define (,(h 'first-of-stream) z) (if (null? z) ,zero (car z)))
    (define (,(h 'take) z n) (if (or (null? z) (<= n 0)) '() (cons (car z) (,(h 'take) ,(rest-of 'z) (- n 1)))))
    ,@(if (eq? t 'v) '() `((define (,(h 'sum) l) (do ((l l (cdr l)) (s ,zero (+ s (car l)))) ((null? l) s)))))))
(define (lists count depth)
  (set! signatures '())
  (set! rest-by (pick 'delay 'lambda))
  (define zeros '((i 0) (r 0.0) (v (vector 0.5 0.25 0.125))))
  (define top (for/fold ([s (hash)]) ([t '(i r v)]) (hash-set* s t '() (kind-of 'l t) (list (with-type 'top t)) (kind-of 's t) '())))
  (define functions
    (for/list ([k count])
      (define f (string->symbol (format "f~a" k)))
      (define result (pick 'i 'r 'li 'lr 'lv 'si 'sr 'sv))
      (define kinds (for/list ([_ (+ 1 (random 2))]) (pick 'i 'r 'v 'li 'lr 'lv 'si 'sr 'sv)))
      (define names (for/list ([kind kinds]) (name (case kind [(i r) 'n] [(v) 'v] [(li lr lv) 'l] [else 'z]))))
      (define s (for/fold ([s top]) ([kind kinds] [n names]) (add s kind n)))
      (begin0 `(define (,f ,@names) ,@(list-acts 1 1 s) ,(of-kind result depth s))
              (set! signatures (cons (list* f result kinds) signatures)))))
  (define (fresh kind)
    (case kind
      [(i) (random 9)]
      [(r) (constant)]
      [(v) `(vector ,(constant) ,(constant) ,(constant))]
      [(li lr lv) (pick ''() `(list ,@(for/list ([_ 3]) (fresh (type-in kind)))))]
      [else `(,(with-type 'from (type-in kind)) ,(fresh (type-in kind)))]))
  `((define (fold f a l) (if (null? l) a (fold f (f (car l) a) (cdr l))))
    ,@(append-map (lambda (z)
                    (define t (car z))
                    `(,@(list-helpers t (cadr z))
                      (define ,(with-type 'top t) '())
                      (define ,(with-type 'table t) (make-hash))
                      (define ,(with-type 'lists t) (vector '() (list ,(fresh t))))))
                  zeros)
    ,@functions
    (define (main)
      ,@(append-map (lambda (g)
                      (match-define (list* f result kinds) g)
                      (define call `(,f ,@(map fresh kinds)))
                      (define t (if (memq result '(i r v)) result (type-in result)))
                      `(,@(for*/list ([t '(i r v)] #:when (chance 0.5)) `(set! ,(with-type 'top t) ,(fresh (kind-of 'l t))))
                        ,(case result
                           [(i r) `(begin (display ,call) (display " | "))]
                           [(v) `(display (vector-ref ,call 0))]
                           [(li lr lv) `(,(with-type 'show t) ,call)]
                           [else `(,(with-type 'show t) (,(with-type 'take t) ,call 5))])
                        ,@(for/list ([t '(i r v)]) `(,(with-type 'show t) ,(with-type 'top t)))
                        (,(with-type 'show t) (hash-ref ,(with-type 'table t) ,(random 3) '()))
                        (,(with-type 'show t) (vector-ref ,(with-type 'lists t) ,(random 2)))
                        (newline)))
                    (reverse signatures))
      0)))

;;;; ---- one name for several variables ----

;; The program with the names of most of its local variables out of a few,
;; so that one stands in the scope of another of its name, and its first
;; value reads that one.  Every name means the variable it meant
;; (unresolve-scopes sees to it): the program does what it did.  Variables
;; with a name among KEPT keep it.
;;[ja] 局所変数のほとんどを少数の綴りから付け直したプログラム。同じ名前の変数が入れ子になり、
;;[ja] 初期値が外側の同名変数を読む形ができる。どの名前がどの変数を指すかは変わらないので、
;;[ja] 答えも変わらない。kept にある名前の変数は、そのまま。
(define (with-few-names p [names '("a" "b" "g" "i" "k" "n" "v" "w" "x" "y")] [kept '()])
  (define renamed (make-hasheq))
  (define (defined body)
    (append-map (lambda (f)
                  (match f
                    [(list* 'define (cons n _) _) (list n)]
                    [(list* 'define n _) (list n)]
                    [(list* 'begin fs) (defined fs)]
                    [_ '()]))
                body))
  (define (bound e)                     ; the variables of one form, and those its body defines
    (match e
      [(or (list* 'define (cons _ ps) body) (list* 'lambda ps body)) (append ps (defined body))]
      [(list* 'let (? symbol? n) (list (list xs _) ...) body) (append (cons n xs) (defined body))]
      [(list* (or 'let 'let*) (list (list xs _) ...) body) (append xs (defined body))]
      [(list* 'do (list (list xs _ ...) ...) _) xs]
      [_ '()]))
  (define forms (resolve-scopes `(begin ,@p)))
  (let walk ([e forms])
    (when (and (pair? e) (not (eq? (car e) 'quote)))
      (for ([x (bound e)] [name (mixed names)])
        (when (and (chance 0.8) (not (memq (scope-spelling x) kept))) (hash-set! renamed x (scope-respell x name))))
      (walk (car e))
      (walk (cdr e))))
  (cdr (unresolve-scopes
        (let walk ([e forms])
          (cond [(pair? e) (cons (walk (car e)) (walk (cdr e)))]
                [else (hash-ref renamed e e)])))))

;; The program with some of its whole reals written as integers, 0 for 0.0, as
;; one does by hand: variables and vectors that start as integers and come to
;; hold reals.
;;[ja] 整数値の実数のいくつかを、手で書くときのように整数で書いたプログラム(0.0 を 0 と書く)。
;;[ja] 整数で始まり、後から実数が入る変数やベクタができる。
(define (with-whole-numbers p)
  (cond [(pair? p) (cons (with-whole-numbers (car p)) (with-whole-numbers (cdr p)))]
        [(and (flonum? p) (< (abs p) 1e15) (= p (floor p)) (chance 0.5)) (inexact->exact p)]
        [else p]))

;;;; ---- one program from the kind and the seed ----

(define kinds (hash "expressions" expressions "arrays" arrays "toplevel" toplevel "tables" tables "handed" handed "lengths" several-lengths "lists" lists
                    "kernels" kernels "spellings" spelled-kernels "rounds" rounds "functions" local-functions "nested" nested-values "ranges" sums-of-ranges))
(define (program kind seed count depth)
  (start-with! seed)
  (let* ([p ((hash-ref kinds kind) count depth)]
         [p (cond [(equal? kind "nested") p] ; its names are few as they are
                  [(chance 0.5) (apply with-few-names p (if (member kind '("kernels" "spellings")) kernel-names '()))]
                  [else p])])
    (if (chance 0.5) (with-whole-numbers p) p)))
(define (write-program p) (for ([f p]) (pretty-write f)))

;;;; ---- translated, run, compared ----

(define root (simplify-path (build-path (path-only (path->complete-path (find-system-path 'run-file))) 'up)))
(define racket (find-executable-path (find-system-path 'exec-file)))
(define (append-line file line) (with-output-to-file file #:exists 'append (lambda () (displayln line))))

;; PROGRAM with ARGS, its output in the file OUT and what it complains
;; about in OUT.err; true if it ended well, in time.
(define (run out seconds program . args)
  (define err (string-append out ".err"))
  (define-values (p _stdout stdin _stderr)
    (call-with-output-file out #:exists 'truncate
      (lambda (o)
        (call-with-output-file err #:exists 'truncate
          (lambda (e)
            (parameterize ([current-directory root])
              (apply subprocess o #f e program args)))))))
  (close-output-port stdin)
  (unless (sync/timeout seconds p)
    (subprocess-kill p #t)
    (subprocess-wait p)
    (append-line err (format "stopped after ~a seconds" seconds)))
  (eqv? 0 (subprocess-status p)))
;; the first line of FILE that matches RX, without its directories
(define (first-line file rx)
  (regexp-replace #px"^/\\S*/" (or (findf (lambda (l) (regexp-match? rx l)) (file->lines file)) "") ""))

;; the translator's flags and the compiler's command, by mode
;;[ja] 動かし方ごとの、翻訳の旗とコンパイルの命令。
(define g++ '("g++" "-O1" "-w" "-std=c++17" "-ffp-contract=off"))
(define nvcc '("nvcc" "-O1" "-w" "-std=c++17" "-x" "cu" "-Wno-deprecated-gpu-targets" "-lcublas"))
;; OpenBLAS's headers may be in a directory of their own, beside another BLAS's
(define openblas
  (let ([found (with-output-to-string (lambda () (parameterize ([current-error-port (open-output-nowhere)]) (system "pkg-config --cflags --libs openblas"))))])
    (if (string=? found "") '("-lopenblas") (string-split found))))
;; Thrust's headers come with the CUDA toolkit
(define thrust
  (cons "-DTHRUST_DEVICE_SYSTEM=THRUST_DEVICE_SYSTEM_CPP"
        (for/list ([d '("/opt/cuda/include" "/usr/local/cuda/include")] #:when (directory-exists? (string-append d "/thrust"))) (string-append "-I" d))))
(define modes
  (hash "plain" (cons '() g++)
        "omp"   (cons '("-P" "omp") `(,@g++ "-fopenmp"))
        "gpu"   (cons '("-P" "gpu") `(,@g++ "-fopenmp"))
        "acc"   (cons '("-P" "acc") `(,@g++ "-O2" "-fopenacc")) ; at -O1 g++ 14 makes an endless loop of a std::array's fill
        "thrust" (cons '("-P" "thrust") `(,@g++ ,@thrust))
        "cuda"  (cons '("--cuda") nvcc)
        "derive" (cons '("--derive") g++)
        "blas"   (cons '("--derive" "--blas") `(,@g++ "-Wl,--no-as-needed" ,@openblas))))
(define includes (list (format "-I~a" root) "-include" "boost/operators.hpp" "-include" "boost/optional.hpp"))

;; The program in BASE.scm translated, compiled, run and compared: "ok",
;; or what went wrong and the first line about it.
;;[ja] 1 本を翻訳・コンパイル・実行して比べる。合えば "ok"、違えば何が起きたかと、その最初の行。
(define (derived? mode) (member mode '("derive" "blas")))
(define (too-large? file)               ; is there a number in it beyond 2^53?
  (for/or ([w (string-split (file->string file))]) (let ([x (string->number w)]) (and (real? x) (> (abs x) (expt 2.0 53))))))
(define (verdict base mode)
  (match-define (list-rest flags compiler options) (hash-ref modes mode))
  (define (file extension) (string-append base extension))
  (define (says what file [rx #rx"."]) (values what (first-line file rx)))
  (define (warned? rx) (not (string=? "" (first-line (file ".log.err") rx))))
  (cond
    [(not (apply run (file ".log") 300 racket "scm2cpp-file.scm" `(,@flags "-t" "scm2c.typ" ,(file ".scm"))))
     (says "not translated" (file ".log.err"))]
    [(not (apply run (file ".cc") 600 (find-executable-path compiler)
                 `(,@options ,@includes "-o" ,(file ".exe") ,(file ".cpp"))))
     (says "does not compile" (file ".cc.err") #rx"error|undefined|stopped")]
    [(not (run (file ".want") 120 racket "test-oracle.rkt" "run" (file ".scm")))
     (says "stops under Racket" (file ".want.err"))]
    [(not (run (file ".out") 60 (file ".exe")))
     (says (if (warned? #rx"^warning.*may put another vector") "differs as warned" "stops") (file ".out.err"))]
    [(run (file ".diff") 60 racket "test-oracle.rkt" "diff" (file ".want") (file ".out"))
     (values "ok" "")]
    [(and (derived? mode) (too-large? (file ".want"))) (says "too large to tell" (file ".diff"))]
    [else
     (says (if (warned? #rx"^warning.*(cop(y|ies)|may put another vector)") "differs as warned" "differs") (file ".diff"))]))

;; Every kind with every seed, JOBS at a time; true if all is well.
(define (check kinds seeds mode count depth jobs dir)
  (unless (find-executable-path (cadr (hash-ref modes mode)))
    (raise-user-error 'random-programs "no ~a here" (cadr (hash-ref modes mode))))
  (unless (with-handlers ([exn:fail? (lambda (e) #f)]) (collection-path "rkanren"))
    (putenv "PLTCOLLECTS" (format "~a:" (build-path root "vendor"))))
  ;; every loop is parallel, or on the device, whatever its size
  (for ([v '("SCM2CPP_OMP_MIN" "SCM2CPP_CUDA_MIN")]) (putenv v "1"))
  (putenv "OMP_TARGET_OFFLOAD" "DISABLED")
  (putenv "ACC_DEVICE_TYPE" "host")
  (unless (getenv "OMP_NUM_THREADS") (putenv "OMP_NUM_THREADS" "4"))
  (putenv "LC_ALL" "C")                 ; the compiler complains in English
  (parameterize ([current-directory root])
    (unless (system* racket "-l-" "raco" "make" "scm2cpp-file.scm" "test-oracle.rkt")
      (raise-user-error 'random-programs "the translator does not compile")))
  (make-directory* dir)
  (file-stream-buffer-mode (current-output-port) 'line)
  (define turn (make-semaphore jobs))
  (define runs                          ; (kind verdict thread) ..
    (for*/list ([kind kinds] [seed seeds])
      (define base (path->string (build-path dir (format "~a-~a-~a" kind seed mode))))
      (with-output-to-file (string-append base ".scm") #:exists 'truncate
        (lambda () (write-program (program kind seed count depth))))
      (define result (box "not tried"))
      (list kind result
            (thread
             (lambda ()
               (call-with-semaphore turn
                 (lambda ()
                   (define-values (what why) (verdict base mode))
                   (set-box! result what)
                   (printf "~a ~a: ~a~a\n" kind seed what (if (string=? why "") "" (format ": ~a" why))))))))))
  (for ([r runs]) (thread-wait (third r)))
  (for ([kind kinds])
    (define verdicts (for/list ([r runs] #:when (equal? kind (first r))) (unbox (second r))))
    (printf "---- ~a, ~a: ~a\n" kind mode
            (string-join (for/list ([g (sort (group-by values verdicts) > #:key length)])
                           (format "~a ~a" (length g) (car g)))
                         ", ")))
  (for/and ([r runs]) (member (unbox (second r)) '("ok" "differs as warned" "too large to tell"))))

;;;; ---- the command line ----

(module+ main
  (define chosen (sort (hash-keys kinds) string<?))
  (define mode "plain")
  (define only-print? #f)
  (define count 8)
  (define depth 3)
  (define jobs (min 6 (processor-count)))
  (define dir (build-path (find-system-path 'temp-dir) "scm2cpp-random"))
  (command-line
   #:program "random-programs.rkt"
   #:once-each
   [("--kind") k "expressions, arrays, toplevel, tables, handed, lengths, lists, rounds, functions, nested, ranges, kernels or spellings; else all thirteen" (set! chosen (list (known k kinds)))]
   [("--mode") m "plain (the default), omp, gpu, acc, thrust, cuda, derive or blas" (set! mode (known m modes))]
   [("--print") "write the programs and stop" (set! only-print? #t)]
   [("--count") n "functions, or pairs of top-level forms, in a program (8)" (set! count (natural n))]
   [("--depth") n "how deep they nest (3)" (set! depth (natural n))]
   [("-j") n "programs at a time (one per processor, at most 6)" (set! jobs (natural n))]
   [("--dir") d "where the files go (scm2cpp-random in the temporary directory)" (set! dir (path->complete-path d))]
   #:args seed
   (define seeds (append-map seeds-of (if (null? seed) '("1-10") seed)))
   (cond [only-print? (for* ([kind chosen] [seed seeds]) (write-program (program kind seed count depth)))]
         [else (exit (if (check chosen seeds mode count depth jobs dir) 0 1))])))
