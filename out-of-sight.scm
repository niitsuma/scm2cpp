#lang racket
;;;; Who touches a variable: by the text of a function, and out of sight.
;;;;
;;;; A derivation goes by names.  It forms X'X once before a loop because the
;;;; loop writes no X, and leaves out the loop that fills XK because nothing
;;;; reads XK any more.  That much the text of the function shows
;;;; (names-written, mentions).  But the vector of X may have another name, and
;;;; the loop writes that; a closure called there may write X, or a function
;;;; for which X is a variable of the top level.  Two questions are about what
;;;; happens so, out of sight:
;;;;
;;;;   changed-out-of-sight?   may the function change X, but for what its text
;;;;                           does by the name X
;;;;   used-out-of-sight?      ... or read it
;;;;
;;;; They are asked of the whole function, not of a loop in it, so the answer
;;;; is yes a little too often.  It is may-change?'s and may-use?'s
;;;; (vector-flow.scm), and those know the program as it goes on without a
;;;; derivation: its macros open, a box in each place that holds a vector which
;;;; is written elsewhere.  scm2cpp-match.scm fills the tables from that one
;;;; (follow-as-is!) before anything is derived.
;;;;
;;;; Which function is asked about says in-function; where nobody has said, as
;;;; in the rules' unit checks, the text is all there is.
;;[ja] 変数に触れるのは誰か。関数の文面で分かるものと、文面に現れないもの。
;;[ja] 導出は名前で判断する。ループが X を書かないから X'X をループの前で 1 度だけ作り、XK をもう誰も
;;[ja] 読まないから XK を埋めるループを省く。関数の文面から分かるのはそこまで(names-written、mentions)。
;;[ja] しかし X のベクタには別の名前があって、ループはそちらで書くかもしれない。ループの中で呼ぶ
;;[ja] クロージャや、X を大域変数として知る関数が書くこともある。そういう「見えないところ」での変更
;;[ja] (changed-out-of-sight?)と読み書き(used-out-of-sight?)を、ここで答える。
;;[ja] ループごとではなく関数全体について答えるので、「ある」と言いすぎることはある。答えは vector-flow.scm の
;;[ja] may-change? と may-use? のもので、導出をしない場合に通るはずのプログラム(マクロは開かれ、よそで書かれる
;;[ja] ベクタを持つ場所には箱がある)について作った表を使う。表は scm2cpp-match.scm の follow-as-is! が作る。
;;[ja] どの関数についての問いかは in-function が決める。決められていなければ(規則の単体検査など)文面がすべて。

(require (only-in (file "sexp-walk.scm") subst walk-collect)
         (only-in (file "rewrite-cxx.scm") flatten-symbols value-tails)
         (only-in (file "write-analysis.scm") mutation-summary top-function-forms top-other-forms)
         (only-in (file "vector-flow.scm")
                  may-change? may-use? fn-globals-read fn-globals-written fn-acts-unseen calling-heads output-heads)
         (only-in (file "custom-binding.scm") binding-op? binding-op-mutates))

(provide mentions binding-form binders heads-in names-apart? has-value? numbers-in computing-heads names-written
         in-function changed-out-of-sight? used-out-of-sight? written-vars written-in?
         only-computes? only-gives-values? only-a-value? reads-what-changes? read-by-another-name?)

;; ---- by the text ----

;; The names that a form binds, each with what it is given at first, or later
;; in a loop, (NAME VALUE ..), and all but the names; or #f
;;[ja] 式が束縛する名前と与える値の組 (名前 値 ..) の並びと、名前を除いた残りの部分式。束縛しない式なら #f。
(define (binding-form e)
  (define (pairs bs) (filter-map (lambda (b) (match b [(cons (? symbol? x) (? list? vs)) b] [(? symbol? x) (list x)] [_ #f])) bs))
  (define (rests bs) (append-map (lambda (b) (if (pair? b) (cdr b) '())) bs))
  (match e
    [`(let ,(? symbol? loop) ,(? list? bs) ,es ...) (cons (cons (list loop) (pairs bs)) (append (rests bs) es))]
    [`(,(or 'for/fold 'for*/fold 'range-fold) ,(? list? bs) ,(? list? cs) ,es ...)
     (cons (pairs (append bs cs)) (append (rests bs) (rests cs) es))]
    [`(,(or 'let 'let* 'letrec 'letrec* 'do 'range-fold 'for/sum 'for*/sum 'for/sum+ 'for*/sum+) ,(? list? bs) ,es ...)
     (cons (pairs bs) (append (rests bs) es))]
    [`(,(or 'range-for 'range-sum) (,(? symbol? i) ,bounds ...) ,es ...) (cons `((,i 0)) (append bounds es))]
    [`(contract ,(? list? summed) ,(? list? free) ,es ...) (cons (map list (append summed free)) es)]
    [`(define ,(? symbol? x) ,v) (cons `((,x ,v)) (list v))]
    [`(,(or 'lambda 'define) ,ps ,es ...) (cons (map list (flatten-symbols ps)) es)]
    [_ #f]))

;; every binding somewhere in E, but by forms with a head among BUT, and the
;; names, each as often as it is bound
(define (bindings-in e [but '()])
  (append-map (lambda (x) (cond [(memq (car x) but) '()] [(binding-form x) => car] [else '()])) (walk-collect pair? e)))
(define (names-bound e [but '()]) (map car (bindings-in e but)))
;; the names bound in E, but by forms with a head among BUT
(define (binders e [but '()]) (list->seteq (names-bound e but)))

;; Does every name in E stand for one variable, wherever one can see it?  None
;; is bound where a variable of that name is already, one of E's own or one
;; that E has from outside.  Two loops side by side may both go by i.
;;[ja] e のどの場所でも、1 つの名前が指す変数は 1 つか。同じ名前の変数が見えている場所で、その名前をもう一度
;;[ja] 束縛していないか(見えている変数には、e の外から来るものも含む)。並んだ 2 つのループがどちらも i を使うのはよい。
(define (names-apart? e)
  (define bound (binders e))
  (let walk ([e e] [scope (seteq)])
    (match e
      [(? symbol? x) (or (set-member? scope x) (not (set-member? bound x)))]
      [`(quote ,_) #t]
      [(app binding-form (cons bs es))
       (define names (map car bs))
       (define inside (set-union scope (list->seteq names)))
       (and (not (check-duplicates names)) (not (ormap (lambda (x) (set-member? scope x)) names))
            (for/and ([x es]) (walk x inside)))]
      [(cons a b) (and (walk a scope) (walk b scope))]
      [_ #t])))

;; Has the statement S a value that somebody may ask for?  An assignment has none, nor a loop that
;; does not say what it is; and the 0 that ends a block which a rule has written says that it has none.
;; A function of the program, whatever it is called, may have one.
;;[ja] 文 s は、だれかが使うかもしれない値を持つか。代入と、結果の式を書いていないループは持たない。規則が書くブロックの最後の
;;[ja] 0 は「値なし」の印である。プログラム自身の関数は、名前が ! で終わっていても、値を返すかもしれない。
(define (has-value? s)
  (define (own? h) (and (asked) (or (set-member? (sight-functions (asked)) h) (set-member? (sight-all (asked)) h))))
  ;; GOES-ON: the loops around S, a call of which is the next round
  (let value? ([s s] [goes-on '()])
    (define (any? es) (ormap (lambda (e) (value? e goes-on)) es))
    (match s
      [`(do ,_ (,_ ,rs ...) ,_ ...) (and (pair? rs) (any? (take-right rs 1)))]
      [`(let ,(? symbol? f) ,_ ,_ ... ,e) (value? e (cons f goes-on))]
      [`(,(or 'let 'let* 'letrec 'letrec* 'with-arrays) ,(? list?) ,_ ... ,e) (any? (list e))]
      [`(begin ,_ ... ,e) (any? (list e))]
      [`(,(or 'if 'when 'unless) ,_ ,es ...) (any? es)]
      [`(cond (,_ ,ess ...) ...) (for/or ([es ess]) (or (null? es) (any? (take-right es 1))))]
      [`(,(? symbol? h) ,_ ...)
       (and (not (memq h goes-on))
            (or (own? h) (not (or (eq? h 'range-for) (regexp-match? #rx"!$" (symbol->string h)) (equal? s '(void))))))]
      [_ (not (eqv? s 0))])))

;; How often E mentions X, but where it binds X or declares its shape
;;[ja] e の中に x が何回出てくるか。束縛する場所と、with-arrays の宣言は数えない。
(define (mentions x e)
  (define (all es) (for/sum ([e es]) (mentions x e)))
  (match e
    [(== x eq?) 1]
    [`(quote ,_) 0]
    [`(with-arrays ,(? list? ds) ,es ...) (+ (all (append-map cdr ds)) (all es))]
    [(app binding-form (cons _ es)) (all es)]
    [(cons a b) (+ (mentions x a) (mentions x b))]
    [_ 0]))

;; The names that stand for a number in E, the body of a function with the
;; parameters PS.  A variable has one type, so to be added to something, to be
;; an index, or to be given what is computed, once is enough, and so is to be
;; given what such a variable has, or to be given to one.  Of a name that is
;; bound twice every binding has to give it a number.  What a with-arrays
;; declares is an array of numbers, which the algebra adds as a whole.
;;[ja] 数だと分かる名前。変数の型は 1 つなので、1 か所で計算に使われるか、添字になるか、計算した値を入れられて
;;[ja] いれば十分。そういう変数の値を入れられるか、そういう変数に値を入れている場合も同じ。2 か所で束縛される
;;[ja] 名前は、どちらの束縛も数を与えるときだけ。with-arrays が宣言した名前は数の配列で、代数では配列のまま足されるので除く。
(define (numbers-in e [ps '()])
  (define forms (walk-collect pair? e))
  (define declared (append* (for/list ([x forms]) (match x [`(with-arrays ((,as . ,_) ...) . ,_) as] [_ '()]))))
  (define bindings
    (for/list ([b (append (map list ps) (bindings-in e))]) (cons (car b) (append-map (lambda (v) (value-tails (list v))) (cdr b)))))
  (define sets (filter-map (lambda (x) (match x [`(set! ,(? symbol? x) ,v) (cons x (value-tails (list v)))] [_ #f])) forms))
  (define-values (several single) (partition (lambda (bs) (pair? (cdr bs))) (group-by car bindings)))
  (define twice (map caar several))
  (define (variable? x) (and (symbol? x) (not (memq x declared)) (not (memq x twice))))
  (define used
    (for*/seteq ([x forms]
                 [y (match x
                      [`(,(? (lambda (h) (memq h computing-heads))) ,es ...) es]
                      [`(,(or 'vector-ref 'array-ref 'list-ref 'row 'col) ,_ ,is ...) is]
                      [`(,(or 'vector-set! 'array-set!) ,_ ,is ... ,_) is]
                      [`(range-for (,_ ,ns ...) ,_ ...) ns]
                      [`(make-vector ,n ,_ ...) (list n)]
                      [_ '()])]
                 #:when (variable? y))
      y))
  (let grow ([numbers used])
    (define (number-given? b)
      (ormap (match-lambda [(? number?) #t]
                           [`(,(or 'vector-ref 'array-ref) ,a . ,_) (and (memq a declared) #t)]
                           [`(,h . ,_) (and (memq h (append '(in-range for/sum for*/sum range-sum) computing-heads)) #t)]
                           [t (set-member? numbers t)])
             (cdr b)))
    (define more
      (append (append* (for/list ([b (append (append* single) sets)] #:when (and (variable? (car b)) (or (set-member? numbers (car b)) (number-given? b))))
                         (cons (car b) (filter variable? (cdr b)))))
              (filter-map (lambda (bs) (and (andmap number-given? bs) (not (memq (caar bs) declared)) (caar bs))) several)))
    (define all (set-union numbers (list->seteq more)))
    (if (= (set-count all) (set-count numbers)) numbers (grow all))))
(define computing-heads
  '(+ - * / < > <= >= = abs min max sqrt exp log expt sin cos tan atan quotient remainder modulo floor ceiling round truncate
    zero? positive? negative? even? odd? exact->inexact inexact->exact))

;; The names that E writes, by its text: the variable of a set!, the first
;; argument of any other form or call whose name ends in "!", what a function
;; of the program writes of its arguments, and an operation of a binding.
;;[ja] 文面から分かる、e が書く名前: set! の変数、名前が ! で終わる形の第 1 引数、プログラムの関数や
;;[ja] 束縛の演算が書く引数。
(define (names-written e)
  (for*/seteq ([x (walk-collect pair? e)] #:when (and (symbol? (car x)) (list? x))
               [i (arguments-written (car x))] #:when (< i (length (cdr x)))
               [name (vector-names (list-ref (cdr x) i))])
    name))
(define (arguments-written h)
  (cond [(hash-ref mutation-summary h #f)]
        [(binding-op? h) (binding-op-mutates h)]
        ;; a function of the program that goes by another name later: any
        [(and (asked) (set-member? (sight-functions (asked)) h)) (range 99)]
        [(or (eq? h 'memo-call) (regexp-match? #rx"!$" (symbol->string h))) '(0)]
        [else '()]))
;; whose vector, or row, an argument is
(define (vector-names e)
  (match e
    [(? symbol?) (list e)]
    [`(,(or 'vector-ref 'array-ref 'row 'col 'slice) ,a ,_ ...) (vector-names a)]
    [_ (flatten-symbols e)]))

;; ---- out of sight ----

;; The function asked about: its name, its body as it goes on without a
;; derivation (#f: it is not there by that name), the program's functions, and
;; what its text as read says of its variables: all of them, those of the top
;; level, the numbers, those that are bound twice, those that a function made
;; in it mentions, and assigns.  And the answers so far.
(struct sight (name body functions all top numbers twice inside assigned changed used))
(define asked (make-parameter #f))

;; The value of THUNK, the questions being about the function F, of the
;; parameters PS and the body BODY, in the program FORMS, as read.
;;[ja] thunk を実行する。その間の問いは、読んだままのプログラム forms の関数 f(仮引数 ps、本体 body)についてのもの。
(define (in-function f ps body forms thunk)
  (define settled (hash-ref top-function-forms f #f))
  (define own (append ps (names-bound body)))
  (define top (for/seteq ([d forms] #:when (match d [`(define ,(? symbol?) . ,_) #t] [_ #f])) (cadr d)))
  (define functions (for/seteq ([d forms] #:when (match d [`(define (,(? symbol?) . ,_) . ,_) #t] [_ #f])) (caadr d)))
  (define-values (inside assigned) (names-in-functions body))
  (parameterize ([asked (sight f (and settled (cons 'begin (cddr settled))) functions
                               (set-union top (list->seteq own)) (set-subtract top (list->seteq own))
                               (numbers-in body ps) (list->seteq (filter-map check-duplicates (group-by values own))) inside assigned
                               (make-hasheq) (make-hasheq))])
    (thunk)))

;; What the functions made in E mention, and what they assign, but for those
;; called where they are made: the text does not show when they run.
;;[ja] e の中で作られる関数に出てくる名前と、そこで代入される名前。作ったその場で呼ばれるものは除く。
;;[ja] いつ動くかが文面では分からない。
(define (names-in-functions e)
  (define functions
    (let walk ([e e])
      (match e
        [`(quote ,_) '()]
        [(or `((lambda ,_ ,es ...) ,as ...) `(,(? (lambda (h) (memq h calling-heads))) (lambda ,_ ,es ...) ,as ...))
         (append-map walk (append es as))]
        [(or `(define (,_ . ,_) ,es ...) `(lambda ,_ ,es ...) `(delay ,es ...) `(make-promise ,es ...)) es]
        [`(cons-stream ,a ,es ...) (append (walk a) es)]
        [(? list?) (append-map walk e)]
        [_ '()])))
  (values (list->seteq (flatten-symbols functions))
          (for/seteq ([x (walk-collect pair? functions)] #:when (match x [`(set! ,(? symbol?) ,_) #t] [_ #f])) (cadr x))))

(define (changed-out-of-sight? x) (out-of-sight? x may-change? fn-globals-written sight-assigned sight-changed))
(define (used-out-of-sight? x) (out-of-sight? x may-use? fn-globals-read sight-inside sight-used))
(define (out-of-sight? x may? in-functions inside answers)
  (define s (asked))
  (define (ask)
    (define body (sight-body s))
    (define f (sight-name s))
    (define (here? set) (set-member? (set s) x))
    (cond [(not body) #t]
          ;; the variable itself, given another number
          [(and (here? sight-numbers) (or (not (here? sight-top)) (known? x)))
           (or (here? inside)
               (and (here? sight-top) (or (anything-called? f) (ormap (lambda (g) (memq x (hash-ref in-functions g '()))) (flatten-symbols body))) #t))]
          [(or (not (known? x)) (here? sight-twice)) #t]
          [(here? sight-inside) (may? body x f)]
          [else (may? (but-by-name body x) x f)]))
  ;; the program as it goes on may have another name for it
  (define (known? x)
    (or (positive? (mentions x (sight-body s)))
        (and (memq x (names-bound (sight-body s))) #t)
        (and (memq x (flatten-symbols (cadr (hash-ref top-function-forms (sight-name s))))) #t)
        (ormap (lambda (d) (match d [`(define ,(== x eq?) . ,_) #t] [_ #f])) top-other-forms)))
  (and s (set-member? (sight-all s) x) (hash-ref! (answers s) x ask)))
(define (anything-called? f) (eq? (hash-ref fn-acts-unseen f #f) #t))
;; BODY with what it does by the name X, which is in sight, done to another
(define (but-by-name body x) (subst x (string->uninterned-symbol (symbol->string x)) body))
;; May the function G read the vector of its variable X, but by that name?  The
;; liveness pass (write-analysis.scm) asks it of what a call was given.
;;[ja] 関数 g は、変数 x のベクタを、x 以外の名前を通して読むことがあるか。生存解析が、呼び出しに渡したベクタについて問う。
(define (read-by-another-name? g x)
  (match (hash-ref top-function-forms g #f)
    [`(define ,_ ,body ...) (may-use? (but-by-name (cons 'begin body) x) x g)]
    [_ #t]))

;; Is X one that E may give another value, or whose vector it may change?
;;[ja] 式 e が動くと、x の値やベクタの中身が変わることがあるか。文面で分かるものと、見えないところで変わるもの。
(define (written-in? e x) (or (set-member? (names-written e) x) (changed-out-of-sight? x)))
;; ... and all such names in E
(define (written-vars e)
  (set-union (names-written e) (for/seteq ([x (remove-duplicates (flatten-symbols e))] #:when (changed-out-of-sight? x)) x)))

;; Does the function G of the program do no more than give a value?  It writes
;; into no argument of its and into no variable of the top level, prints
;; nothing, and calls no function that may be anything.
;;[ja] プログラムの関数 g は値を返すだけか。引数にも大域変数にも書かず、出力もせず、中身の分からない関数も呼ばない。
(define (only-computes? g)
  (or (not (asked))
      (and (equal? (hash-ref mutation-summary g #f) '())
           (null? (hash-ref fn-globals-written g '()))
           (not (hash-ref fn-acts-unseen g #f)))))
;; ... and so does everything that E calls, none of it a variable, which may be
;; any function
;;[ja] 式 e の中の呼び出しは、どれも値を返すだけか。変数を関数として呼ぶ形は、何をするか分からないので「いいえ」。
(define (only-gives-values? e)
  (for/and ([h (heads-in e)])
    (not (or (not h) (memq h output-heads)
             (and (asked) (set-member? (sight-all (asked)) h))
             (and (hash-has-key? mutation-summary h) (not (only-computes? h)))))))
;; Is a value all that there is of E, so that it may be evaluated once where it was evaluated in each round?
;;[ja] 式 e は値を返すだけで、ほかに何も起こさないか。そうなら、何回計算しても 1 回計算しても同じである。
(define (only-a-value? e) (and (only-gives-values? e) (subset? (names-written e) (binders e))))
;; the first word of each form and call in E, #f for one of what an expression gives
(define (heads-in e)
  (match e
    [`(quote ,_) '()]
    [`(with-arrays ,_ ,es ...) (append-map heads-in es)]
    [`(cond ,(? list? clauses) ...) (append-map heads-in (append* clauses))]
    [`(do ,bs ,(? list? end) ,es ...) (append-map heads-in (append (cdr (binding-form `(do ,bs))) end es))]
    [(app binding-form (cons _ es)) (append-map heads-in es)]
    [`(,h ,es ...) (append (if (symbol? h) (list h) (cons #f (heads-in h))) (append-map heads-in es))]
    [_ '()]))
;; May something that G reads without being given it change while E runs, a
;; part of the function asked about: a variable of the top level, or a vector
;; that a list or a table has?
;;[ja] g が引数でなく読むもの(大域変数、リストや表が持つベクタ)が、いまの関数の一部 e の間に変わることがあるか。
(define (reads-what-changes? g e)
  (define s (asked))
  (and s
       (for/or ([x (hash-ref fn-globals-read g '())])
         (or (not (sight-body s)) (set-member? (names-written e) x) (may-change? (sight-body s) x (sight-name s))))))

(module+ test
  (require rackunit (only-in (file "write-analysis.scm") compute-param-liveness!) (only-in (file "vector-flow.scm") follow-vectors!))
  ;; ---- the text
  (check-equal? (mentions 'x '(let ((x (f x))) (with-arrays ((x (n)) (y (x))) (vector-set! x 0 'x)))) 3)
  (check-equal? (mentions 'i '(range-for (i n) (vector-ref a i))) 1)
  (check-equal? (binders '(let loop ((i 0)) (do ((j 0 (+ j 1))) ((= j n)) (for/fold ((s 0)) ((k v)) (lambda (x . y) (f z)))))) (seteq 'loop 'i 'j 's 'k 'x 'y))
  (check-equal? (binders '(range-for (i n) (range-sum (j n) (vector-ref a j))) '(range-for)) (seteq 'j))
  ;; one variable to a name: loops side by side may share one, not one loop in
  ;; another, nor a loop and what comes from outside
  (for ([e '((begin (range-for (i n) (f i)) (range-for (i p) (f i))) (begin 'i (range-for (i n) (f i))) (let ((s 0.0)) (range-for (i n) (set! s (+ s i))) s)
             (range-for (j p) (vector-set! c j (contract (i) () (x j i) (y i)))))])
    (check-true (names-apart? e)))
  (for ([e '((range-for (i n) (range-for (i p) (f i))) (begin (range-for (i n) (f i)) (g i)) (let ((n 2)) (let ((n (+ n 1))) n)) (let* ((a 1) (a 2)) a)
             (range-for (j p) (contract (i) (j) (x j i) (y i))) (do ((i 0 (+ i 1))) ((= i n)) (f (lambda (i) i))))])
    (check-false (names-apart? e)))
  ;; a value: of a loop, a block, an arm; none of an assignment; that of a function of the program
  (check-equal? (map has-value? '((do ((i 0 (+ i 1))) ((= i n) i)) (begin (f) s) (if a (set! b 1) (g)) (let loop ((i 0)) (if (= i n) i (loop (+ i 1))))
                                  (do ((i 0 (+ i 1))) ((= i n)) (f i)) (let ((s 0)) (set! s 1)) (array-inc! a b) 0))
                '(#t #t #t #t #f #f #f #f))
  ;; ... none of a loop that ends where an arm is missing; that of a clause, its test if it has nothing else
  (check-equal? (map has-value? '((let loop ((i 0)) (if (< i n) (begin (f i) (loop (+ i 1))))) (let loop ((i 0)) (when (< i n) (loop (+ i 1))))
                                  (cond (a (set! b 1)) (else 0)) (cond (a (set! b 1)) ((g b))) (cond (a (set! b 1) b) (else 0))))
                '(#f #f #f #t #t))
  (check-equal? (in-function 'f '(v) '((note! v 1)) '((define (note! v k) k) (define (f v) (note! v 1))) (lambda () (map has-value? '((note! v 1) (vector-set! v 0 1.0)))))
                '(#t #f))
  ;; numbers: what is computed with, an index, what is given to such a variable or gets its value
  (check-equal? (numbers-in '(let ((a (vector-ref v i)) (b c)) (set! d (+ a 1)) (set! d e) (make-vector n 0.0) b)) (seteq 'a 'i 'd 'e 'n))
  (check-equal? (numbers-in '(begin (let ((q 1.0)) (f q)) (let ((q (g))) (f q)))) (seteq))
  (check-equal? (numbers-in '(begin (let ((q 1.0)) (f q)) (let ((q (* 2 r))) (f q)))) (seteq 'q 'r))
  (check-equal? (numbers-in '(with-arrays ((x (n))) (array-set! x (+ x 1.0)) (let ((z (vector-ref x 0))) (f z)))) (seteq 'z))
  (check-equal? (numbers-in '(let ((a (for/sum ((i (in-range n))) (g i))) (b (g 1))) (f a b))) (seteq 'a 'i))
  (check-equal? (names-written '(begin (set! a 1) (vector-set! b 0 1) (vector-set! (row m 1) 0 1) (array-inc! c d) (memo-call t (f u) 1) (f w))) (seteq 'a 'b 'm 'c 't))
  ;; ---- out of sight: those of the names XS for which WHICH holds in the
  ;; first function of FORMS, a program
  (define (of-names which xs f . forms)
    (define prog `(begin ,f ,@forms))
    (compute-param-liveness! prog)
    (follow-vectors! prog)
    (match-define `(define (,g . ,ps) . ,body) f)
    (in-function g ps body (cons f forms) (lambda () (filter which xs))))
  ;; another name for the vector; a closure; a number that one sets
  (define (f . body) `(define (f x y k) ,@body))
  (define (changed . body) (of-names changed-out-of-sight? '(x y k) (apply f body)))
  (define (used . body) (of-names used-out-of-sight? '(x y k) (apply f body)))
  (check-equal? (changed '(vector-set! x 0 1.0)) '())
  (check-equal? (changed '(let ((d x)) (vector-set! d 0 1.0) (vector-ref x 0))) '(x))
  (check-equal? (used '(let ((d x)) (vector-set! x 0 1.0) (vector-ref d 0))) '(x))
  (check-equal? (changed '(let ((d (vector-copy x))) (vector-set! d 0 1.0) (vector-ref x 0))) '())
  (check-equal? (changed '(let ((h (lambda (i) (vector-set! y i 1.0)))) (h 0) (vector-ref y k))) '(y))
  (check-equal? (used '(let ((h (lambda (i) (vector-ref y i)))) (vector-set! y 0 (h (+ k 1))))) '(y))
  (check-equal? (changed '(let ((h (lambda () (set! k 2)))) (h) (vector-ref y (+ k 1)))) '(k))
  ;; a variable of the top level, in a function that is called
  (define (with-g which body)
    (of-names which '(g x) `(define (f x) (vector-set! x 0 1.0) (h) (+ (vector-ref x 0) (vector-ref g 0))) `(define (h) ,body) '(define g (vector 1.0 2.0)) '(define (main) (f (vector 1.0 2.0)))))
  (check-equal? (with-g changed-out-of-sight? '(vector-set! g 1 2.0)) '(g))
  (check-equal? (with-g changed-out-of-sight? '(vector-ref g 1)) '())
  (check-equal? (with-g used-out-of-sight? '(vector-ref g 1)) '(g))
  ;; ... that a caller gives the function as an argument, too
  (check-equal? (of-names changed-out-of-sight? '(x) '(define (f x) (h) (vector-ref x 0)) '(define g (vector 1.0 2.0)) '(define (h) (vector-set! g 0 2.0)) '(define (main) (f g))) '(x))
  ;; the function as asked: a call that does more than give a value
  (define (only? . body) (equal? '(k) (of-names (lambda (_) (only-gives-values? `(begin ,@body))) '(k) '(define (f x y k) (total x) (clear! y) (say k))
                                                '(define (total v) (vector-ref v 0)) '(define (clear! v) (vector-set! v 0 0.0)) '(define (say k) (display k)))))
  (check-equal? (map only? '((total x) (clear! y) (say k) (display k) (vector-set! x 0 1.0))) '(#t #f #f #f #t))
  ;; ... or that may do anything: a variable is called, and not where one gets its value or is a clause of a test
  (check-equal? (map only? '((k 1) (cond ((k 1) 2) (else 3)) (do ((x (k 1) 2)) (#t 0)) ((car k) 1))) '(#f #f #f #f))
  (check-equal? (map only? '((let ((k 1)) k) (do ((k 0 (+ k 1))) ((= k 3)) (total x)) (cond (k 2) (else 3)) (range-for (k 3) (total x)) 'k '(k 1))) '(#t #t #t #t #t #t))
  ;; ... and what an expression does besides, but to variables of its own
  (check-equal? (map only-a-value? '((* 2.0 (f a)) (let ((s 0.0)) (set! s (+ s a)) s) (begin (set! a 1.0) a) (next! v) (begin (display a) a)))
                '(#t #t #f #f #f))
  (check-true (written-in? '(let ((d 1)) (set! e d)) 'e))
  (check-false (written-in? '(let ((d 1)) (set! e d)) 'd)))
