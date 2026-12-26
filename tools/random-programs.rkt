#lang racket
;;;; Programs of the subset made at random, translated, and compared with
;;;; what they print under Racket.
;;;;
;;;;   racket tools/random-programs.rkt 1-40                         40 programs of each kind
;;;;   racket tools/random-programs.rkt --mode cuda --kind arrays 7  one, every loop on the device
;;;;   racket tools/random-programs.rkt --print --kind toplevel 7    the program alone
;;;;
;;;; The programs of probe/ were written by somebody who had the
;;;; translator in mind.  These put together what nobody thought of: a
;;;; device call between two reads of the array it writes, a double among
;;;; the integers of a vector literal, a definition after an assignment.
;;;; CHANGES.ja.md, sections 221 to 223, is what they found.  Run some
;;;; after a change to the translator.
;;;;
;;;; There are three kinds of program.
;;;;   expressions  functions of two integers and two doubles, each one
;;;;                expression: arithmetic, let, set!, cond, case, loops,
;;;;                short vectors, calls of one another
;;;;   arrays       functions that share arrays, a matrix and a top-level
;;;;                vector: loops that may run in parallel, calls that
;;;;                write, rows, closures, statements between them all
;;;;   toplevel     the same statements, and definitions, at the top level
;;;; and three ways to run one: plain; omp, translated with -P omp, every
;;;; loop parallel whatever its size; cuda, translated with --cuda, every
;;;; loop on the device.
;;;;
;;;; A seed gives the same program every time.  One line per seed says ok,
;;;; or what failed; the files stay in the directory given by --dir.  A
;;;; program about which the translator warned that a vector is a copy, or
;;;; may be replaced while a name still stands for it, may differ from
;;;; Racket, or stop, and is not counted as a failure.
;;[ja] 乱数で作った小さなプログラムを翻訳して動かし、Racket の答えと比べる道具。種類は 3 つ:
;;[ja] expressions は式だけの関数、arrays は配列を共有する関数、toplevel はトップレベルの文と定義。
;;[ja] 手書きの試験が思い付かない組み合わせを作るためのもので、翻訳器を変えたら各種類を何本か走らせる。

(require "random-choice.rkt")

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
             [1 `(,(pick 'and 'or) ,(sub 'bool) ,(sub 'bool))]
             [1 `(not ,(sub 'bool))]
             [1 `(,(pick 'even? 'odd? 'zero? 'positive? 'negative?) ,(sub 'int))]
             [1 `(zero? ,(number))]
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
           `(let ((,w (make-vector n ,(constant))))
              ,(sub (with-new w))
              (set! ,w (ramp n ,(value 1 s)))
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
  (define-values (forms s)
    (for/fold ([forms '()] [s (scope '(g g2 g) '(x0 acc) '(k0) '())]
               #:result (values (reverse forms) s))
              ([_ (* 2 count)])
      (choose
       [2 (values (cons (statement (- depth 1) s) forms) s)]
       [1 (let ([x (name 'x)]) (values (cons `(define ,x ,(value 2 s)) forms) (with s #:scalar x)))]
       [1 (let ([a (name 'a)])
            (values (cons `(define ,a (,(pick 'make-vector 'ramp) n ,(value 1 s))) forms) (with s #:array a)))])))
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

;;;; ---- one program from the kind and the seed ----

(define kinds (hash "expressions" expressions "arrays" arrays "toplevel" toplevel))
(define (program kind seed count depth)
  (start-with! seed)
  ((hash-ref kinds kind) count depth))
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
(define modes
  (hash "plain" (cons '() g++)
        "omp"   (cons '("-P" "omp") `(,@g++ "-fopenmp"))
        "cuda"  (cons '("--cuda") nvcc)))
(define includes (list (format "-I~a" root) "-include" "boost/operators.hpp" "-include" "boost/optional.hpp"))

;; The program in BASE.scm translated, compiled, run and compared: "ok",
;; or what went wrong and the first line about it.
;;[ja] 1 本を翻訳・コンパイル・実行して比べる。合えば "ok"、違えば何が起きたかと、その最初の行。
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
  (for/and ([r runs]) (member (unbox (second r)) '("ok" "differs as warned"))))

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
   [("--kind") k "expressions, arrays or toplevel; else all three" (set! chosen (list (known k kinds)))]
   [("--mode") m "plain (the default), omp or cuda" (set! mode (known m modes))]
   [("--print") "write the programs and stop" (set! only-print? #t)]
   [("--count") n "functions, or pairs of top-level forms, in a program (8)" (set! count (natural n))]
   [("--depth") n "how deep they nest (3)" (set! depth (natural n))]
   [("-j") n "programs at a time (one per processor, at most 6)" (set! jobs (natural n))]
   [("--dir") d "where the files go (scm2cpp-random in the temporary directory)" (set! dir (path->complete-path d))]
   #:args seed
   (define seeds (append-map seeds-of (if (null? seed) '("1-10") seed)))
   (cond [only-print? (for* ([kind chosen] [seed seeds]) (write-program (program kind seed count depth)))]
         [else (exit (if (check chosen seeds mode count depth jobs dir) 0 1))])))
