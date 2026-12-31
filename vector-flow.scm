#lang racket
;;;; Which names may be one vector.
;;;;
;;;; A loop may run on threads if no round of it reads what another writes
;;;; (loop-dependence.scm), and (vector-set! v i (vector-ref u (- i 1))) does
;;;; just that if u and v are one vector.  They may be by a let, an
;;;; assignment, a call, the variables of a loop, a table both came out of,
;;;; and by any of those in another function: (define (one!) (set! a b)).
;;;;
;;;; follow-vectors! finds for a whole program where every vector goes, and
;;;; one-vector says which names of a function may be the vector of one name.
;;;; It does so without types: a name that is no vector has a class as well,
;;;; which nobody asks for.  What it finds is over two tables.
;;;;
;;;;   same-vector   names that may be one vector: a let's name, or a row's
;;;;                 (row-alias-root), and what it is given; a variable and
;;;;                 what it is assigned; two parameters that one call may
;;;;                 give one vector
;;;;   given         what a call may give a parameter, or a loop its variable.
;;;;                 The parameters of a function, the variables of a loop, are
;;;;                 a group: they get their vectors at the same moment, so two
;;;;                 of them are not one because each has, at some time, what
;;;;                 the variable a has.  If the two may be one at such a
;;;;                 moment, that is a pair of same-vector.
;;;;
;;;; What is said of two variables of the top level holds in every function.
;;;; What tables, lists, promises and arrays of boxes have, and what functions
;;;; hand back in a box, goes by one name, in-holders: any two of those vectors
;;;; may be one.  It counts as a variable of the top level.
;;;;
;;;;   fn-globals-read / -written   the top-level variables a function
;;;;                 mentions, and those it assigns or may write into, the
;;;;                 functions it calls included
;;;;   fn-acts-unseen   the functions that do what no table tells: they
;;;;                 force a promise, or call a function value that may be
;;;;                 anything, or name a function that does (#t), or they do
;;;;                 no more than print (prints)
;;;;
;;;; may-change? is the question that a value kept for later has to ask, a
;;;; table of sums (rewrite-rangefold.scm, integral-image.scm): does this code
;;;; leave that vector as it is?  may-use? asks whether it reads it or changes it,
;;;; as whoever leaves out a write must (out-of-sight.scm).
;;;; The statements of the top level, and the values of its definitions, are
;;;; main's in all of these.  The tables of write-analysis.scm come first
;;;; (compute-param-liveness!).
;;[ja] どの名前とどの名前が同じベクタかもしれないか。
;;[ja] ループをスレッドで回してよいのは、ある回が読むものを別の回が書かないときに限る。v[i] = u[i-1] は、
;;[ja] u と v が同じベクタならまさにそれにあたる。同じになる道は let、代入、呼び出し、ループの変数、同じ表から
;;[ja] 取り出した場合など。別の関数の中の (set! a b) でも同じになる。
;;[ja] follow-vectors! がプログラム全体でベクタの行き先をたどり、one-vector が関数の中の 1 つの名前について
;;[ja] 「同じベクタかもしれない名前」を答える。型は使わない。
;;[ja] same-vector: 同じかもしれない名前の組(let の名前と与えたもの、代入先と代入元、1 回の呼び出しで同じベクタを
;;[ja] 渡されるかもしれない 2 つの仮引数)。
;;[ja] given: 呼び出しが仮引数に、ループがその変数に与えるもの。1 つの関数の仮引数、1 つのループの変数は「組」で、
;;[ja] 同時にベクタを受け取る。だから、それぞれが「いつか」変数 a のベクタを持つというだけでは、組の 2 つは同じに
;;[ja] ならない。同時に同じになりうるときは same-vector に入る。
;;[ja] 大域変数どうしの関係はどの関数でも成り立つ。表・リスト・promise・箱の配列が持つベクタと、関数が箱で返す
;;[ja] ベクタは、どの 2 つも同じかもしれないので、まとめて in-holders という 1 つの名前で呼び、大域変数として扱う。
;;[ja] fn-globals-*: 関数が(呼び出し先も含めて)触る大域変数と、書く大域変数。
;;[ja] fn-acts-unseen: 表に出ないことをする関数。promise の force と、中身の分からない関数値の呼び出しは #t、出力だけなら prints。
;;[ja] may-change?: この式はあのベクタを書き換えることがあるか。あとで使うために取っておく値(和の表)が問う。
;;[ja] may-use?: この式はあのベクタを読むか書くことがあるか。書き込みを省くとき(out-of-sight.scm)に問う。
;;[ja] トップレベルの文と定義の値は main のものとする。write-analysis.scm の表が先に要る。

(require (only-in "rewrite-cxx.scm" vref-root sexp-has? flatten-symbols value-tails map-subexprs program-forms names-bound-in arithmetic-heads))
(require (only-in "write-analysis.scm" row-alias-root row-roots alias-roots value-names value-roots non-mutating-heads kind-by-type
                  stmt-writes? mutation-summary top-function-forms top-other-forms))
(require (only-in "custom-binding.scm" binding-op?))
(require (only-in "alpha-conv.scm" translated-primitive?))

(provide follow-vectors! one-vector may-change? may-use? in-holders fn-globals-read fn-globals-written fn-acts-unseen output-heads calling-heads)

(define in-holders '|what a holder has|)
(define same-vector (make-hasheq))      ; function, or #t for every function -> name -> names
(define given (make-hasheq))            ; function -> name -> (group . name) ..
(define fn-globals-read (make-hasheq))
(define fn-globals-written (make-hasheq))
(define fn-acts-unseen (make-hasheq))   ; function -> #t, or prints
(define classes (make-hash))            ; (function . name) -> what ONE-VECTOR found
(define (near table f x) (hash-ref (hash-ref table f #hasheq()) x '()))
(define output-heads '(display write newline write-string print))
(define calling-heads '(map for-each vector-map vector-for-each)) ; they call their first argument

;; The names in the function F that may be the vector X at some time, X
;; included: along the pairs, and through one group once.
;;[ja] 関数 f の中で、ベクタ x と同じものかもしれない名前(x 自身を含む)。組の関係をたどり、同じ組は 1 度だけ通る。
(define (one-vector f x) (hash-ref! classes (cons f x) (lambda () (names-beside f x '()))))
;; ... through none of the groups of THROUGH
(define (names-beside f x through)
  (define seen (make-hasheq))           ; name -> the lists of groups it was reached through
  (define found '())
  (let reach ([x x] [through through])
    (define before (hash-ref seen x '()))
    (unless (ormap (lambda (gs) (andmap (lambda (g) (memq g through)) gs)) before)
      (when (null? before) (set! found (cons x found)))
      ;; a name reached in many ways may be reached in any
      (let ([through (if (> (length before) 3) '() through)])
        (hash-set! seen x (cons through before))
        (for* ([t (list f #t)] [y (near same-vector t x)]) (reach y through))
        (for ([g (near given f x)] #:unless (memq (car g) through)) (reach (cdr g) (cons (car g) through))))))
  (reverse found))

;; May E, in the function F, change the vector X, or give the name X another?
;; By one of the vector's names, in a function that E calls, in one of F's own
;; that E calls as a value, or in one that may be anything.
;;[ja] 関数 f の中の式 e が、ベクタ x を書き換えるか、名前 x に別のベクタを入れることがあるか。別の名前を通した
;;[ja] 書き込みも、呼び出した関数がする書き込みも数える。中身の分からない関数を呼ぶなら、あるとする。
(define (may-change? e x f) (may? e x f (lambda (e y) (stmt-writes? e y f)) fn-globals-written))
;; ... or read it, or hand it on
;;[ja] ... あるいは、読んだり、ほかへ渡したりすることがあるか。
(define (may-use? e x f) (may? e x f named-in? fn-globals-read))
(define (may? e x f in-text? in-functions)
  (define names (remove-duplicates (append-map (lambda (r) (one-vector f r)) (row-roots x f))))
  (define (program-function? g) (hash-has-key? mutation-summary g))
  (define (function-does? g)
    (or (eq? (hash-ref fn-acts-unseen g #f) #t)
        (ormap (lambda (y) (memq y names)) (hash-ref in-functions g '()))))
  (define (text-does? e)
    (or (ormap (lambda (y) (in-text? e y)) names)
        (and (memq in-holders names) (in-text? (held-by-name e) in-holders))
        (ormap function-does? (filter program-function? (flatten-symbols e)))))
  (and (or (text-does? e)
           (and (calls-a-value? e program-function?)
                (or (eq? (hash-ref fn-acts-unseen f #f) #t)
                    (ormap text-does? (functions-inside (append (cddr (hash-ref top-function-forms f '(define ()))) (if (eq? f 'main) top-other-forms '())))))))
       #t))
;; Does E name Y, other than to bind it?
(define (named-in? e y)
  (define (in? es) (ormap (lambda (e) (named-in? e y)) es))
  (match e
    [`(quote ,_) #f]
    [(or `(,(or 'let 'let* 'letrec) ((,_ ,vs) ...) ,es ...) `(let ,(? symbol?) ((,_ ,vs) ...) ,es ...)) (or (in? vs) (in? es))]
    [`(do ((,_ ,vs ...) ...) ,es ...) (or (in? (append* vs)) (in? es))]
    [`(,(or 'lambda 'define) ,_ ,es ...) (in? es)]
    [(cons a b) (or (named-in? a y) (named-in? b y))]
    [_ (eq? e y)]))
;; E with IN-HOLDERS for each vector that comes out of a holder there
(define (held-by-name e)
  (match e
    [`(quote ,_) e]
    [`(scm2cpp-unbox ,(? pair?)) in-holders]
    [(cons a b) (cons (held-by-name a) (held-by-name b))]
    [_ e]))
;; Does E call what is neither a function of the program, nor a loop of E's, nor
;; known to the translator?
(define (calls-a-value? e program-function?)
  (let walk ([e e] [loops '()])
    (define (all es) (ormap (lambda (x) (walk x loops)) es))
    (match e
      [`(quote ,_) #f]
      [`(let ,(? symbol? loop) ((,_ ,inits) ...) ,body ...)
       (or (all inits) (ormap (lambda (x) (walk x (cons loop loops))) body))]
      [`(,(or 'let 'let* 'letrec) ((,_ ,inits) ...) ,body ...) (or (all inits) (all body))]
      [`(do ((,_ ,vs ...) ...) ,test ,body ...) (or (all (append* vs)) (all test) (all body))]
      [`(cond ,clauses ...) (ormap all clauses)]
      [(or `(lambda ,_ ,body ...) `(define (,_ . ,_) ,body ...)) (all body)]
      [`(,(or 'define 'set!) ,_ ,v) (walk v loops)]
      [`(,(? (lambda (h) (memq h calling-heads))) ,g ,es ...)
       (or (if (symbol? g) (not (program-function? g)) (walk g loops)) (all es))]
      [`(,(? symbol? h) ,es ...)
       (or (eq? h 'force)
           (not (or (memq h loops) (program-function? h) (translated-primitive? h) (memq h non-mutating-heads) (binding-op? h)))
           (all es))]
      [`((lambda ,_ ,body ...) ,es ...) (or (all body) (all es))]
      [(cons (? pair?) _) #t]
      [_ #f])))
;; the lambdas, local functions and named lets in E, of one inside another both
(define (functions-inside e)
  (match e
    [`(quote ,_) '()]
    [(or `(lambda ,_ ,body ...) `(define (,_ . ,_) ,body ...) `(let ,(? symbol?) ,_ ,body ...))
     (cons (cons 'begin body) (append-map functions-inside body))]
    [(cons a b) (append (functions-inside a) (functions-inside b))]
    [_ '()]))

;; The variables that take each other's vectors in E, (let ((t a)) (set! a b)
;; (set! b t) REST ..), and REST, which has no t; or #f.  No two of them are
;; one vector for that, but what else had the vector of one has that of
;; another then.
;;[ja] e が変数どうしのベクタを入れ替える let なら、その変数の並びと、残りの本体。入れ替えのせいで 2 つが同じ
;;[ja] ベクタになることはないが、その 1 つと同じベクタだった別の名前は、入れ替えのあとは別の 1 つと同じになる。
(define (exchanged e)
  (match e
    [`(let ((,(? symbol? ts) ,(? symbol? vs)) ...) (set! ,(? symbol? xs) ,(? symbol? ys)) ..1 ,rest ...)
     (define (had x has) (cond [(assq x has) => cdr] [else x]))
     (define has (for/fold ([has (map cons ts vs)]) ([x xs] [y ys]) (cons (cons x (had y has)) has)))
     (define all (remove* ts (remove-duplicates xs)))
     (define now (map (lambda (x) (had x has)) all))
     (and (pair? all) (not (sexp-has? rest ts)) (not (check-duplicates now)) (andmap (lambda (x) (memq x all)) now) (cons all rest))]
    [_ #f]))

;; E with (scm2cpp-keep B), a box that only lives longer for it, as B
(define (without-keeps e)
  (match e [`(scm2cpp-keep ,b) (without-keeps b)] [(cons a b) (cons (without-keeps a) (without-keeps b))] [_ e]))

;; Fills the tables for the program PROG.
;;[ja] プログラム prog について表を作る。まず式を 1 度歩いて出来事(呼び出し、代入、しまうこと、入れ替え)を集め、
;;[ja] 次に、何も増えなくなるまでベクタの行き先をたどる。
(define (follow-vectors! prog)
  (define forms (map without-keeps (program-forms prog)))
  (for ([t (list same-vector given fn-globals-read fn-globals-written fn-acts-unseen classes)]) (hash-clear! t))
  (define (note! t f xs) (hash-update! t f (lambda (l) (remove-duplicates (append xs l))) '()))

  ;;;; ---- the names ----
  (define globals (make-hasheq))        ; the variables of the top level
  (define boxes (make-hash))            ; (function, #f for the top level . a variable that is a box there)
  ;; the name of a function, or loop -> (where . what) ..: the function it is
  ;; bound in, #f for the top level, and what it stands for there, (function .
  ;; parameters) or a name.  Two functions may each have a loop of one name.
  ;;[ja] 関数やループの名前 -> (どの関数の中での名前か . それが表すもの)。トップレベルなら #f。
  ;;[ja] 同じ名前のループが 2 つの関数にそれぞれあってよい。
  (define callable (make-hasheq))
  (define anything (make-hash))         ; (function . a variable bound in it that may stand for any function), as a parameter may
  (define assigned (make-hasheq))       ; the variables given something later
  (define handed (make-hasheq))         ; the names that stand elsewhere than at the head of a call
  (define (global? x) (hash-ref globals x #f))
  (define (top? x) (or (eq? x in-holders) (global? x)))
  (define (box? f x) (or (hash-ref boxes (cons f x) #f) (hash-ref boxes (cons #f x) #f) (eq? (kind-by-type x) 'box)))
  (define (stands-for! name where what) (hash-update! callable name (lambda (l) (cons (cons where what) l)) '()))
  (define (stood-for name where) (filter-map (lambda (e) (and (eq? (car e) where) (cdr e))) (hash-ref callable name '())))
  (define (anything! f xs) (for ([x (flatten-symbols xs)]) (hash-set! anything (cons f x) #t)))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,ps) ,_ ...) (stands-for! f #f (cons f ps)) (anything! f ps)]
      [`(define ,(? symbol? x) ,_) (hash-set! globals x #t)]
      [_ (void)]))
  (define functions (cons 'main (remq 'main (remove-duplicates (filter-map (match-lambda [`(define (,(? symbol? f) . ,_) ,_ ...) f] [_ #f]) forms) eq?))))
  (define (function? f) (memq f functions))
  (for ([d forms])
    (define f (match d [`(define (,(? symbol? f) . ,_) ,_ ...) f] [_ 'main]))
    (define locals (names-bound-in d))
    (let find ([e d])
      (match e
        [`(scm2cpp-unbox ,(? symbol? b)) (hash-set! boxes (cons (and (or (memq b locals) (not (global? b))) f) b) #t)]
        [(cons a b) (find a) (find b)]
        [_ (void)])))
  ;; The vectors that E may be, given to X, a variable of the function F: the
  ;; variables that have them, an array for its row, and IN-HOLDERS where a
  ;; box is from somewhere else.  What is computed is a number.
  (define (from-holder f x e)
    (define (elsewhere? e boxed?)       ; e is a box, or a vector
      (ormap (match-lambda
               [`(scm2cpp-unbox ,b) (elsewhere? b #t)]
               [`(,(or 'scm2cpp-box (? (lambda (h) (memq h arithmetic-heads)))) . ,_) #f]
               [`(vector-ref ,v ,_) (or boxed? (elsewhere? v #f))]
               [t (and boxed? (pair? t))])
             (value-tails (list e))))
    (if (elsewhere? e (and x (box? f x))) (list in-holders) '()))
  (define (argument-names f x e) (append (value-roots e) (from-holder f x e)))
  ;; ... for a variable; a row that is no reference is a copy
  (define (value-variables f x e) (remq x (remove-duplicates (append (filter symbol? (value-names e)) (from-holder f x e)))))

  ;;;; ---- what happens to vectors ----
  (define calls '())                    ; (function callee . its arguments for the parameters PS)
  (define kept '())                     ; (function variable . names): what a variable, or a holder, gets
  (define exchanges '())                ; (function . variables)
  (define touched '())                  ; (function . names): what a call may write
  (define lambdas '())                  ; (function . parameters)
  (define uses (make-hasheq))           ; function -> the functions it names
  (define (near! t f x e)
    (define names (hash-ref! t f make-hasheq))
    (define l (hash-ref names x '()))
    (unless (member e l) (hash-set! names x (cons e l)) (set! changed? #t)))
  (define changed? #f)
  (define (one! f a b)
    (define where (if (and (top? a) (top? b)) #t f))
    (unless (eq? a b) (near! same-vector where a b) (near! same-vector where b a)))
  (define (give! f group p x) (near! given f p (cons group x)) (near! given f x (cons group p)))
  (for* ([(x l) row-alias-root] [e l]) (one! (car e) x (cdr e)))
  ;; X, bound in WHERE, has the value of V, in the function F: a lambda's
  ;; name, perhaps
  (define (name-function! x where f v)
    (define ts (map (match-lambda [`(lambda ,ps . ,_) (cons f ps)] [(? symbol? y) y] [_ #f]) (value-tails (list v))))
    (cond [(and (pair? ts) (andmap values ts)) (for ([t ts]) (stands-for! x where t))]
          [where (anything! where x)]))

  (define (read-form! f body local?)
    (define (call! h args-for) (set! calls (cons (list* f h args-for) calls)))
    (define (keep! x names) (unless (null? names) (set! kept (cons (list* f x names) kept))))
    ;; the value of E goes into a holder, or back to whoever called
    (define (put! e) (keep! in-holders (filter (lambda (t) (and (symbol? t) (box? f t))) (value-tails (list e)))))
    (define (start! x v)
      (name-function! x f f v)
      (for ([y (value-variables f x v)]) (one! f x y)))
    ;; the variables XS of a loop get the values of ES at once
    (define (start-loop! xs es) (call! (cons f xs) (lambda (ps) es)))
    ;; variables of the top level that change places, or local ones; of the
    ;; two kinds together each is taken to get the other's
    (define (turned e)
      (define x (exchanged e))
      (and x (let ([tops (filter global? (car x))]) (or (null? tops) (= (length tops) (length (car x))))) x))
    (define (walk e)
      (match e
        [(app turned (cons xs rest))
         (set! exchanges (cons (cons f xs) exchanges))
         (note! fn-globals-written f (filter global? xs))
         (for-each walk rest)]
        [_ (look! e) (map-subexprs (lambda (x) (walk x) x) e) (void)]))
    (define (look! e)
      (match e
        [(? symbol?) (hash-set! handed e #t)]
        [`(quote ,_) (void)]
        [`(let ,(? symbol? loop) ((,(? symbol? xs) ,inits) ...) ,_ ...)
         (stands-for! loop f (cons f xs))
         (anything! f xs)
         (start-loop! xs inits)]
        [`(do ((,(? symbol? xs) ,inits ,steps ...) ...) ,_ ...)
         (anything! f xs)
         (start-loop! xs inits)
         (start-loop! xs (for/list ([x xs] [s steps]) (if (pair? s) (car s) x)))]
        [`(,(or 'let 'let* 'letrec) ((,(? symbol? xs) ,vs) ...) ,_ ...) (for-each start! xs vs)]
        [`(define ,(? symbol? x) ,v) (start! x v)]
        [(or `(lambda ,ps ,_ ... ,v) `(define (,(? symbol?) . ,ps) ,_ ... ,v))
         (set! lambdas (cons (cons f ps) lambdas))
         (anything! f ps)
         (when (eq? (car e) 'define) (stands-for! (caadr e) f (cons f ps)))
         (put! v)]
        [`(,(or 'set! 'scm2cpp-set-box!) ,(? symbol? x) ,v)
         (hash-set! assigned x #t)
         (keep! x (value-variables f x v))
         (when (global? x) (note! fn-globals-written f (list x)))]
        [`(,(? symbol? h) ,args ...)
         (cond [(or (pair? (stood-for h #f)) (local? h) (global? h)) (call! h (lambda (ps) args))]
               ;; it calls what it is handed, as a binding's op may, with the
               ;; other arguments, or with what is in them
               [(or (memq h calling-heads) (not (translated-primitive? h)))
                (define any `(cond ,@(map (lambda (a) `(else ,a)) args) (else (scm2cpp-unbox (an element)))))
                (for* ([a (if (memq h calling-heads) (take args 1) args)] [t (value-tails (list a))] #:when t)
                  (call! t (lambda (ps) (map (lambda (p) any) ps))))]
               [(eq? h 'force) (hash-set! fn-acts-unseen f #t)]
               [(memq h output-heads) (hash-ref! fn-acts-unseen f 'prints)])
         ;; a call that may write an argument, or a write form
         (unless (memq h non-mutating-heads)
           (set! touched (cons (cons f (append-map (lambda (a) (argument-names f #f a)) args)) touched))
           (note! fn-globals-written f (filter global? (append-map (lambda (a) (alias-roots a f)) args))))
         (match e
           [(or `(hash-set! ,_ ,_ ,v) `(hash-ref ,_ ,_ ,v) `(vector-set! ,_ ,_ ,v) `(memo-call ,_ ,v ,_ ...) `(cons ,v ,_)
                `(make-list ,_ ,v) `(make-vector ,_ ,v) `(vector-fill! ,_ ,v))
            (put! v)]
           [`(,(or 'list 'vector) ,vs ...) (for-each put! vs)]
           [`(scm2cpp-unbox ,(? pair?)) (note! fn-globals-read f (list in-holders))]
           [_ (void)])]
        [`(,(? pair? h) ,args ...)
         (for ([t (value-tails (list h))]) (call! t (lambda (ps) args)))]
        [_ (void)]))
    (let ([syms (remove-duplicates (flatten-symbols body))])
      (note! uses f (filter function? syms))
      (note! fn-globals-read f (filter global? syms)))
    (for-each walk body)
    (put! (last body)))
  (for ([d forms])
    (define locals (names-bound-in d))
    (define (local? x) (memq x locals))
    (match d
      [`(define (,(? symbol? f) . ,_) ,body ..1) (read-form! f body local?)]
      [`(define ,(? symbol? x) ,v)
       ;; a box, or the name of what is in one; anything else is a copy
       (define names (value-variables #f x v))
       (when (or (box? #f x) (memq in-holders names) (ormap (lambda (y) (box? #f y)) names)) (set! kept (cons (list* 'main x names) kept)))
       (name-function! x #f 'main v)
       (read-form! 'main (list v) local?)]
      [_ (read-form! 'main (list d) local?)]))

  ;;;; ---- where it goes ----
  ;; The functions that the name H stands for in the function F, (function .
  ;; parameters) each; #f for a function value that may be anything: any
  ;; function, or lambda, that is not only called by its name.
  ;;[ja] 関数 f の中で、名前 h が表す関数。何でもありうるなら #f。
  (define (meant h f [through '()])
    (define ts (append (stood-for h f) (stood-for h #f)))
    (cond [(memq h through) '()]
          [(or (null? ts) (hash-ref assigned h #f) (hash-ref anything (cons f h) #f)) #f]
          [else (define all (map (lambda (t) (if (symbol? t) (meant t f (cons h through)) (list t))) ts))
                (and (andmap values all) (append* all))]))
  (define (functions-of es) (filter pair? (map cdr es)))
  (define named (list->seteq (map cdr (functions-of (append* (hash-values callable))))))
  (define anyone
    (append (filter (lambda (l) (not (set-member? named (cdr l)))) lambdas)
            (append* (for/list ([(name es) callable] #:when (or (hash-ref handed name #f) (hash-ref assigned name #f))) (functions-of es)))))
  ;; those that a call of H in F may reach: a name, a lambda, a loop
  (define (reached h f)
    (match h
      [(? symbol?) (or (meant h f) anyone)]
      [`(lambda ,ps . ,_) (filter (lambda (l) (eq? (cdr l) ps)) lambdas)]
      [(cons (? symbol?) (? list?)) #:when (memq (car h) functions) (list h)]
      [_ anyone]))
  ;; one of the program's functions, not a loop or a lambda in it
  (define (program-function? t) (ormap (lambda (c) (and (pair? c) (eq? (cdr c) (cdr t)))) (stood-for (car t) #f)))
  ;; Is what H does, called in F, in F's text, or a function's named there?
  (define (shown? f h)
    (match h
      [(? symbol?) (define ts (meant h f))
                   (and ts (andmap (lambda (t) (or (eq? (car t) f) (and (program-function? t) (memq (car t) (hash-ref uses f '()))))) ts))]
      [`(lambda . ,_) #t]
      [(cons g _) (eq? g f)]
      [_ #f]))
  (for ([c calls] #:unless (shown? (car c) (cadr c))) (hash-set! fn-acts-unseen (car c) #t))
  ;; each call as (function targets . the names of each argument)
  (define sites
    (append*
     (for/list ([c calls])
       (match-define (list* f h args-for) c)
       (define targets (filter (lambda (t) (and (list? (cdr t)) (= (length (cdr t)) (length (args-for (cdr t)))))) (reached h f)))
       (for/list ([ts (group-by (lambda (t) (map (lambda (p) (box? (car t) p)) (cdr t))) targets)])
         (match-define (cons g ps) (car ts))
         (list* f ts (map (lambda (p e) (argument-names g p e)) ps (args-for ps)))))))
  (define (class-of f names) (remove-duplicates (append-map (lambda (x) (one-vector f x)) names) eq?))
  ;; one name of the top level for those that may be one vector
  (define heads (make-hasheq))
  (define (head? x)
    (eq? x (hash-ref! heads x (lambda () (first (sort (one-vector #t x) symbol<?))))))
  ;; the variables of the top level, and holders, that G puts the vector of its parameter P into
  (define places (make-hash))
  (define (put-into g ps p)
    (hash-ref! places (cons g p) (lambda () (filter (lambda (x) (and (top? x) (head? x))) (names-beside g p (list ps))))))
  ;; what the variable X of a loop had when another was given its vector
  (define (had f x) (append (near same-vector f x) (map cdr (near given f x))))
  ;; the lambdas that another function calls, and what each function hands to others
  (define called-elsewhere
    (remove-duplicates (for*/list ([s sites] [t (cadr s)] #:when (and (not (eq? (car s) (car t))) (memf (lambda (l) (eq? (cdr l) (cdr t))) lambdas))) t)))
  (define (handed-out f)
    (append* (for/list ([s sites] #:when (and (eq? (car s) f) (ormap (lambda (t) (not (eq? (car t) f))) (cadr s)))) (append* (cddr s)))))
  (for* ([k kept] [y (cddr k)]) (one! (car k) (cadr k) y))
  (let fix ()
    (set! changed? #f)
    (for ([t (list classes heads places)]) (hash-clear! t))
    (for ([s sites])
      (match-define (list* f targets args) s)
      (define cs (map (lambda (names) (class-of f names)) args))
      ;; the arguments that may be one vector
      (define twins
        (for*/list ([(c i) (in-indexed cs)] [(names j) (in-indexed args)] #:when (and (< i j) (ormap (lambda (x) (memq x c)) names)))
          (cons i j)))
      (for ([t targets])
        (match-define (cons g ps) t)
        (cond
          ;; a loop, or a lambda, of F itself: F's names are names there
          [(and (eq? f g) (not (program-function? t)))
           (for* ([(p names) (in-parallel ps args)] [n names] [x (if (memq n ps) (had f n) (list n))] #:unless (memq x ps))
             (give! g ps p x))]
          ;; another function knows the variables of the top level alone; where
          ;; it puts what it is given, it is for F, too
          [else
           (for ([p ps] [c cs] [names args])
             (for ([x (in-list c)] #:when (and (top? x) (head? x))) (give! g ps p x))
             (for* ([x (put-into g ps p)] [y names]) (one! f x y)))])
        (for ([ij twins]) (one! g (list-ref ps (car ij)) (list-ref ps (cdr ij))))))
    ;; a lambda that another function calls may be given what F hands out
    (for* ([l called-elsewhere] [x (handed-out (car l))] #:unless (memq x (cdr l)) [p (cdr l)]) (give! (car l) (cdr l) p x))
    ;; what a variable of the top level, or a holder, is given it has in every function
    (for* ([k kept] #:when (top? (cadr k)) [y (class-of (car k) (cddr k))] #:when (and (top? y) (head? y)))
      (one! #t (cadr k) y))
    ;; variables that change places: what is said of one is said of the others
    (for* ([e exchanges] [f (if (global? (cadr e)) (cons #t functions) (list (car e)))] [x (cdr e)] [y (cdr e)] #:unless (eq? x y))
      (for ([z (near same-vector f x)]) (one! f y z))
      (for ([g (near given f x)])
        (if (memq x (car g)) (one! f y (cdr g)) (give! f (car g) (cdr g) y))))
    (when changed? (fix)))

  ;;;; ---- what a call of a function does ----
  ;; What it does to the vectors that it is given shows where it is called, so
  ;; one that comes out of a holder counts for the function that takes it out.
  ;;[ja] 引数で受け取ったベクタにすることは、呼び出す側に現れる。入れ物から出したベクタを渡すなら、読み書きは
  ;;[ja] 取り出して渡した側の関数のものとする。
  (define (parameters f) (map cdr (filter pair? (stood-for f #f))))
  (for ([f functions])
    (define own (parameters f))
    (when (or (pair? (near same-vector f in-holders)) (ormap (lambda (g) (not (memq (car g) own))) (near given f in-holders)))
      (note! fn-globals-read f (list in-holders))))
  (for ([t touched] #:when (ormap (lambda (x) (memq in-holders (names-beside (car t) x (parameters (car t))))) (cdr t)))
    (note! fn-globals-written (car t) (list in-holders)))
  (for* ([s sites] [t (cadr s)] #:when (program-function? t) [(names i) (in-indexed (cddr s))] #:when (memq in-holders names))
    (note! fn-globals-read (car s) (list in-holders))
    (when (memv i (hash-ref mutation-summary (car t) (list i))) (note! fn-globals-written (car s) (list in-holders))))
  (let fix ()
    (define more? #f)
    (for* ([(f gs) uses] [g gs])
      (for ([t (list fn-globals-read fn-globals-written)])
        (define old (hash-ref t f '()))
        (note! t f (hash-ref t g '()))
        (unless (= (length old) (length (hash-ref t f '()))) (set! more? #t)))
      (define does (hash-ref fn-acts-unseen g #f))
      (when (and does (not (memq (hash-ref fn-acts-unseen f #f) (list #t does))))
        (hash-set! fn-acts-unseen f does)
        (set! more? #t)))
    (when more? (fix))))

(module+ test
  (require rackunit (only-in "write-analysis.scm" compute-param-liveness! types-by!))
  (define (follow! . forms)
    (define prog `(begin ,@forms))
    (compute-param-liveness! prog)
    (follow-vectors! prog))
  (define (one? f x y) (and (memq y (one-vector f x)) #t))
  (define new '(make-vector 9 0.0))
  (define new-box `(scm2cpp-box ,new))
  ;; a let's name, a row, a choice, an assignment; not a copy
  (follow! '(define (f m a b c k)
              (let ((d a) (r (vector-ref m 1)) (e (vector-copy a)) (g (if (< k 3) b c)))
                (vector-set! d 0 (vector-ref r 0)) (vector-set! e 0 (vector-ref g 0)) (set! k a))))
  (check-equal? (map (lambda (x y) (one? 'f x y)) '(d r e g g b k d) '(a m a b c c d k)) '(#t #t #f #t #t #t #t #t))
  (check-false (one? 'f 'a 'm))
  ;; two parameters: one vector if a call gives them one, not because each has
  ;; A at some time; a name of the caller's is none here
  (define (calls . cs)
    (follow! `(define a ,new) `(define b ,new) '(define (g u v) (h v u)) '(define (h x y) (vector-set! x 0 (vector-ref y 0)))
             `(define (main) (let ((c ,new)) ,@cs 0))))
  (calls '(g a b) '(g b a) '(g a c))
  (check-equal? (map (lambda (x y) (one? 'g x y)) '(u u u v u) '(v a b b c)) '(#f #t #t #t #f))
  (check-equal? (list (one? 'h 'x 'y) (one? 'h 'x 'a)) '(#f #t))
  (calls '(g a b) '(let ((d c)) (g c d)))
  (check-equal? (list (one? 'g 'u 'v) (one? 'h 'x 'y)) '(#t #t))
  ;; the variables of a loop, likewise: X and Y take turns, Z and W; but V
  ;; has what U had when that is B's for the second time
  (follow! '(define (f a b n)
              (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n)) (vector-set! x 0 1.0))
              (let turn ((k 0) (z a) (w b)) (if (< k n) (begin (vector-set! w 0 1.0) (turn (+ k 1) w z)) 0))
              (do ((k 0 (+ k 1)) (u a b) (v b u)) ((= k n)) (vector-set! u 0 1.0))))
  (check-equal? (map (lambda (x y) (one? 'f x y)) '(x x x y x z z u) '(y a b a z w b v)) '(#f #t #t #t #t #f #t #t))
  (follow! '(define (f a b n) (do ((k 0 (+ k 1)) (x a b) (y b)) ((= k n)) (vector-set! x 0 1.0))))
  (check-true (one? 'f 'x 'y))
  ;; two variables of the top level by what one function does; variables
  ;; that change places are as many vectors, but D has what A had
  (define (elsewhere way . more)
    (apply follow! `(define a ,new-box) `(define b ,new-box) `(define c ,new-box) '(define h (make-hash))
           `(define (way!) ,way) '(define (g u) (vector-set! u 0 1.0)) '(define (main) (way!) (g (scm2cpp-unbox a)) (g (scm2cpp-unbox b)) 0) more))
  (for ([way '((set! a b) (begin (set! a c) (set! b c)) (begin (hash-set! h 0 b) (set! a (hash-ref h 0))) (let ((t a)) (set! b t)))])
    (elsewhere way)
    (check-equal? (list (one? 'main 'a 'b) (one? 'g 'u 'b)) '(#t #t)))
  (for ([way '((set! a (scm2cpp-box (vector-copy (scm2cpp-unbox b)))) (let ((t a)) (set! a b) (set! b t)) (let ((t a)) (set! a b) (set! b c) (set! c t) 0))])
    (elsewhere way)
    (check-false (one? 'main 'a 'b)))
  (elsewhere '(let ((t a)) (set! a b) (set! b t)) '(define (keep!) (let ((d a)) (way!) (vector-set! (scm2cpp-unbox d) 0 1.0))))
  (check-equal? (list (one? 'keep! 'd 'a) (one? 'keep! 'd 'b) (one? 'keep! 'd 'c)) '(#t #t #f))
  ;; ... a let whose own variable is given another vector exchanges nothing
  (follow! '(define (f a b) (let ((t a)) (set! t b) (vector-set! a 0 1.0))))
  (check-equal? (map (lambda (x) (one? 'f 't x)) '(a b)) '(#t #t))
  ;; what is done with a parameter is done with the caller's vector, a
  ;; caller's of that, and one of the caller's names for it
  (types-by! (lambda (e) (and (memq e '(x y)) 'box)))
  (elsewhere '0 '(define (put! v) (set! a v)) '(define (two! w) (put! w)) '(define (pick x y) (if (> 1 0) x y))
             `(define (f) (let ((p ,new-box) (q ,new-box) (r ,new-box)) (let ((s p)) (two! p) (let ((z (pick q r))) (g (scm2cpp-unbox z)))))))
  (check-equal? (map (lambda (x y) (one? 'f x y)) '(p s p z z q) '(a a q q r a)) '(#t #t #f #t #t #f))
  (types-by! (lambda (e) #f))
  ;; a lambda gets what it is called with: here, by another function, by a
  ;; builtin; one that is called by its name alone gets nothing else
  (follow! '(define (call fn v) (fn v)) '(define b (make-vector 9 0.0))
           '(define (f a c l)
              (let ((g (lambda (x y) (vector-set! x 0 (vector-ref y 0)))) (k (lambda (z) (vector-set! z 0 1.0))) (e (lambda (u w) (vector-set! u 0 (vector-ref w 0)))))
                (g a c) (call k a) (call (lambda (o) 0) b) (for-each e l l))))
  (check-equal? (map (lambda (x y) (one? 'f x y)) '(x y x z o u x) '(a c y a b w z)) '(#t #t #f #t #t #t #t))
  (check-equal? (list (one? 'f 'x 'b) (one? 'f 'z 'b) (one? 'f 'u in-holders)) '(#f #t #t))
  ;; tables, lists, promises, results in a box: of two vectors from there
  ;; nobody knows that they are not one; who takes one out, or has it taken
  ;; out, does so to all of them, but not who is given it
  (follow! '(define (f h l) (let ((a-box (hash-ref h 0)) (b-box (car l))) (let ((a (scm2cpp-unbox a-box)) (b (scm2cpp-unbox b-box))) (g a b))))
           '(define (g a b) (vector-set! a 0 (vector-ref b 1)))
           `(define (k n) (let ((c ,new) (d ,new)) (g c c) (g c d)))
           '(define (get h i) (vector-ref (scm2cpp-unbox (hash-ref h 0)) i))
           '(define (size h) (hash-count h)) '(define (main) 0))
  (check-equal? (list (one? 'f 'a 'b) (one? 'f 'a-box in-holders) (one? 'g 'b in-holders) (one? 'g 'a 'b) (one? 'k 'c 'd)) '(#t #t #t #t #f))
  (define (touching fs)                 ; which of them read what a holder has, and which write it
    (for/list ([t (list fn-globals-read fn-globals-written)]) (filter (lambda (f) (memq in-holders (hash-ref t f '()))) fs)))
  (check-equal? (touching '(f g get size)) '((f get) (f)))
  (follow! '(define (sum v) (vector-ref v 0)) '(define (clear! v) (vector-set! v 0 0.0)) '(define (later! v) (clear! v))
           '(define (sums l) (map sum l)) '(define (all! l) (for-each later! l)) '(define (by-all! l) (all! l))
           '(define (tree! v l) (vector-set! v 0 0.0) (for-each tree! l l)) '(define (main) (tree! (make-vector 3 0.0) (list)) 0)
           '(define (rows! v n) (do ((r v (scm2cpp-unbox (hash-ref h 0))) (k 0 (+ k 1))) ((= k n)) (vector-set! r 0 0.0)))
           '(define (puts! b) (hash-set! h 0 b) (vector-set! (scm2cpp-unbox b) 0 0.0)) '(define h (make-hash)))
  (check-equal? (touching '(sum clear! later! sums all! by-all! tree! rows! puts!)) '((sums all! by-all! tree! rows! puts!) (all! by-all! tree! rows! puts!)))
  ;; a name is one of the function's that it is in: a loop, a box
  (follow! '(define (f a) (let loop ((k 0)) (if (< k 3) (loop (+ k 1)) 0))) '(define (g a) (let loop ((k 0)) (if (< k 3) (loop (+ k 1)) 0)))
           '(define (h loop) (loop 0)) '(define (sum k) (+ k 1)) '(define (i a) (let sum ((k 0)) (if (< k 3) (sum (+ k 1)) 0)) (sum 0)))
  (check-equal? (hash-keys fn-acts-unseen) '(h))
  (follow! '(define (f l) (let ((s (car l)) (c (scm2cpp-box 0.0))) (vector-set! (scm2cpp-unbox s) 0 1.0) (scm2cpp-set-box! c (+ (scm2cpp-unbox c) 1.0))))
           '(define (g l v) (let ((s (car l)) (c 0.0)) (set! c (car l)) (vector-ref (scm2cpp-unbox (car l)) 0))))
  (check-equal? (list (one? 'f 's in-holders) (one? 'f 'c in-holders) (one? 'g 's in-holders) (one? 'g 'c in-holders)) '(#t #f #f #f))
  ;; the variables of the top level that a function touches, and the
  ;; functions it calls
  (follow! '(define t (make-vector 9 0)) '(define s 0) '(define (put! i) (vector-set! t i 1) s) '(define (both i) (put! i)) '(define (count!) (set! s (+ s 1))))
  (check-equal? (map (lambda (f) (list (sort (hash-ref fn-globals-read f '()) symbol<?) (hash-ref fn-globals-written f '()))) '(put! both count!)) '(((s t) (t)) ((s t) (t)) ((s) (s))))
  ;; what no table tells: output, promises, a function value that may be
  ;; anything, and those who name one that does such a thing; not a lambda
  ;; of the function's own, or one of the program's functions, by any name
  (follow! '(define g (make)) '(define (make) (lambda () 0)) '(define (sq x) (* x x))
           '(define (prints) (newline)) '(define (forces p) (force p)) '(define (calls k) (k)) '(define (calls-row v) ((vector-ref v 0))) '(define (calls-global) (g))
           '(define (maps k l) (map k l)) '(define (changed) (let ((c (lambda () 0))) (set! c g) (c))) '(define (through l) (maps sq l)) '(define (hands l) (for-each prints l))
           '(define (own l) (let ((k (lambda (x) (sq x)))) (let ((m (if (> 1 0) k sq))) (map m l) (map (let ((n (lambda (x) x))) n) l) (+ (k 1) (m 2) ((lambda (x) x) 3)))))
           '(define (loops n) (let turn ((k 0)) (if (< k n) (+ 1 (turn (+ k 1))) 0))))
  (check-equal? (sort (hash-keys fn-acts-unseen) symbol<?) '(calls calls-global calls-row changed forces hands maps prints through))
  (check-equal? (map (lambda (f) (hash-ref fn-acts-unseen f)) '(prints hands forces calls-global)) '(prints prints #t #t))
  ;; may a statement of F change its vector A?  By another name, in what it
  ;; calls; a copy, another vector, a vector that is only read or printed are none
  (define (changing x statements . forms)
    (apply follow! forms)
    (map (lambda (e) (may-change? e x 'f)) statements))
  (define (in-body params . statements)
    (changing 'a statements `(define (f ,@params) ,@statements) '(define top (make-vector 9 0.0)) '(define (put! v) (vector-set! v 0 1.0)) '(define (sum v) (vector-ref v 0))
              '(define (second! u v) (put! v) (sum u)) '(define (put-top!) (vector-set! top 0 1.0)) '(define (main) (f top (make-vector 9 0.0)))))
  (check-equal? (in-body '(a b) '(vector-set! b 0 (vector-ref a 0)) '(let ((d (vector-copy a))) (vector-set! d 0 1.0)) '(put! b) '(second! a b) '(display (sum a))) '(#f #f #f #f #f))
  (check-equal? (in-body '(a b) '(vector-set! a 0 1.0) '(vector-fill! a 0.0) '(let ((d a)) (vector-set! d 0 1.0)) '(put! a) '(second! b a) '(put-top!)) '(#t #t #t #t #t #t))
  (check-equal? (in-body '(a b) '(set! a (make-vector 9 1.0)) '(vector-set! b 0 1.0)) '(#t #f))
  ;; ... in a function of F's own, as far as those write it; in one that may be anything, a promise
  (define (by-value . statements)
    (changing 'a statements `(define (f a b) (let ((w (lambda (i) (vector-set! a i 1.0)))) ,@statements)) '(define (sum v) (vector-ref v 0))))
  (check-equal? (by-value '(w 0) '(for-each w (list 1 2)) '(sum a) '(let go ((i 0)) (if (< i 3) (go (+ i 1)) (sum b)))) '(#t #t #f #f))
  (check-equal? (changing 'a '((r 0)) '(define (f a) (let ((r (lambda (i) (vector-ref a i)))) (r 0)))) '(#f))
  (check-equal? (changing 'a '((k 0) (vector-ref a 0)) '(define (f a k) (k 0) (vector-ref a 0))) '(#t #f))
  (check-equal? (changing 'a '((force p)) '(define (f a p) (force p) (vector-ref a 0))) '(#t))
  ;; ... and one from a table may be any other from there
  (check-equal? (changing 'a '((vector-set! b 0 1.0) (vector-ref b 0) (vector-set! c 0 1.0))
                          '(define (f h c) (let ((a-box (hash-ref h 0)) (b-box (hash-ref h 1))) (let ((a (scm2cpp-unbox a-box)) (b (scm2cpp-unbox b-box))) (vector-set! b 0 1.0) (vector-ref b 0) (vector-set! c 0 1.0)))))
                '(#t #f #f))
  ;; may it read A, or hand it on: by another name, in what it calls
  (define (using . statements)
    (follow! `(define (f a b k) (let ((d a) (look (lambda (i) (vector-ref a i)))) ,@statements)) '(define top (make-vector 9 0.0))
             '(define (sum v) (vector-ref v 0)) '(define (sum-top) (vector-ref top 0)) '(define (main) (f top (make-vector 9 0.0) 1)))
    (map (lambda (e) (may-use? e 'a 'f)) statements))
  (check-equal? (using '(vector-set! b 0 1.0) '(sum b) '(vector-ref d 0) '(sum d) '(sum-top) '(look 0) '(vector-set! a 0 1.0)) '(#f #f #t #t #t #t #t))
  ;; many loops over the same vectors: an answer in time, too many names
  ;; rather than too few
  (follow! `(define (f a b)
              ,(for/fold ([e '(vector-set! x0 0 1.0)]) ([i 16])
                 (define (v s j) (string->symbol (format "~a~a" s j)))
                 `(do ((,(v 'k i) 0 (+ ,(v 'k i) 1)) (,(v 'x i) ,(if (= i 15) 'a (v 'x (+ i 1))) ,(v 'y i)) (,(v 'y i) ,(if (= i 15) 'b (v 'y (+ i 1))) ,(v 'x i))) ((= ,(v 'k i) 3)) ,e))))
  (check-equal? (list (one? 'f 'x0 'a) (one? 'f 'x0 'b)) '(#t #t)))
