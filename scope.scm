#lang racket
;;;; Scopes: which binding a name means.
;;;;
;;;; The source-to-source passes that run before type inference used to
;;;; tell variables apart by spelling, each with its own patch for the
;;;; case of two functions using one name.  (resolve-scopes PROG) gives
;;;; every local binding of the expanded program a symbol of its own --
;;;; uninterned, spelled as in the source -- so that between it and
;;;; (unresolve-scopes PROG) eq? on two names is "the same variable",
;;;; and a table kept per name is a table kept per binding.  Top-level
;;;; names and names bound nowhere keep their interned symbol.
;;;;
;;;; unresolve-scopes puts the interned symbols back and checks that
;;;; every name still means the binding it meant: a rewrite that moved an
;;;; expression under another binding of the same spelling would have
;;;; changed the program, and the binding in the way is spelled anew.
;;;;
;;;; A form the resolver does not know is read as an application: every
;;;; symbol in it is looked up.  A binder of such a form is then one
;;;; variable with the binding of that spelling around it, which renames
;;;; consistently and loses only precision.
;;;;
;;;; This is where the binding forms are known, so macro-expand.scm opens a
;;;; program's macros here: resolve-scopes takes a procedure EXPANSION,
;;;; (EXPANSION USE) being what the form USE stands for, or USE itself where
;;;; its head is no macro.  It is asked about every form whose head is not a
;;;; local variable.
;;[ja] スコープ: 名前がどの束縛を指すか。
;;[ja] 型推論の前の書き換えは変数を綴りで区別していて、別の関数の同名変数を
;;[ja] 取り違えないための手当てを処理ごとに持っていた。resolve-scopes は局所の
;;[ja] 束縛ごとに専用のシンボル(綴りは元のまま、intern していない)を割り当てる。
;;[ja] unresolve-scopes までのあいだ、名前の eq? は「同じ変数」を意味する。
;;[ja] 大域の名前と束縛のない名前は元のシンボルのまま。
;;[ja] unresolve-scopes は元のシンボルに戻し、どの名前も同じ束縛を指したままかを
;;[ja] 確かめる。書き換えで式が同じ綴りの別の束縛の下に入っていたら、邪魔になる
;;[ja] 束縛の綴りを変える。
;;[ja] 知らない形は関数呼び出しとして読む(中のシンボルをすべて引く)。
;;[ja] マクロの展開(macro-expand.scm)もここで行う。resolve-scopes に渡した手続きは、先頭が
;;[ja] 局所変数でない式のそれぞれについて、マクロなら展開した式を、そうでなければ式そのものを返す。

(provide resolve-scopes unresolve-scopes name-the-made
         scope-binding scope-local? scope-global scope-spelling scope-respell scope-mark
         scope-function-params defined-names
         (struct-out binding))

;; SYM: the symbol the program has between resolve and unresolve.
;; NAME: the one it had before: the interned symbol of the source, or SYM
;; itself where a macro or a pass had made one.  KIND: global (a top-level
;; variable), function (a top-level function), param, let (let, let*,
;; letrec, let-values), loop (the name of a named let), do, define (an
;; internal one).  OWNER: the top-level function the binding is in, #f
;; outside any.  FN: for a param, the name of its function -- OWNER's
;; symbol, the symbol of an inner function, or #f for a lambda -- and
;; INDEX its position.  SEQ: the order the bindings are met in.
;;[ja] 束縛 1 つの記録。sym は resolve 後のシンボル、name は元の名前。
(struct binding (sym name kind owner fn index seq) #:transparent)

(define table (make-hasheq))		; sym -> binding
(define spelled (make-hasheq))		; sym -> spelling given later (scope-respell)
(define fn-params (make-hasheq))	; function symbol -> the symbols of its parameters
(define counter 0)

(define (scope-binding s) (hash-ref table s #f))
;; a variable bound inside a function or an expression
(define (scope-local? s)
  (let ([b (hash-ref table s #f)]) (and b (not (memq (binding-kind b) '(global function))) #t)))
;; the kind of a top-level name, #f for anything else
(define (scope-global s)
  (let ([b (hash-ref table s #f)]) (and b (memq (binding-kind b) '(global function)) (binding-kind b))))
(define (scope-function-params f) (hash-ref fn-params f #f))
;; the interned symbol S is written back as
(define (scope-spelling s)
  (cond [(hash-ref spelled s #f) => string->symbol]
        [(scope-local? s) (string->symbol (symbol->string s))]
        [(hash-ref table s #f) => binding-name]
        [else s]))
;; S under another spelling: the symbol to put in its place
;;[ja] 束縛 s の綴りを変えたシンボルを返す(置き換えは呼び出し側が行う)。
(define (scope-respell s str)
  (let ([b (hash-ref table s #f)] [ps (hash-ref fn-params s #f)]
        [u (if (symbol-interned? s) (string->symbol str) (string->uninterned-symbol str))])
    (when b (hash-set! table u (struct-copy binding b [sym u] [name (string->symbol str)])))
    (when ps (hash-set! fn-params u ps))	; a function under another name
    u))

;; A name for an analysis alone: it stands in no program, so it takes none of
;; gensym's numbers.  Those are in the C++, which would be another one at every
;; run where a table's order decides how many such names there are.
;;[ja] 解析の中だけで使う名前。プログラムには出ないので、gensym の番号を使わない(番号は C++ の名前に出る。いくつ作るかが表を
;;[ja] たどる順で変わると、同じプログラムの C++ が翻訳のたびに変わる)。
(define (scope-mark stem) (string->uninterned-symbol (symbol->string stem)))

(define (formals-names ps)
  (cond [(pair? ps) (append (formals-names (car ps)) (formals-names (cdr ps)))]
        [(symbol? ps) (list ps)]
        [else '()]))
;; the names that the defines of a body bind, begins spliced
;;[ja] 本体の define が束縛する名前。begin の中も見る。
(define (defined-names forms)
  (append-map
   (lambda (f)
     (match f
       [(list* 'define (cons (? symbol? n) _) _) (list n)]
       [(list* 'define (? symbol? n) _) (list n)]
       [(list 'define-values (? list? ids) _) (filter symbol? ids)]
       [(list* 'begin (? list? fs)) (defined-names fs)]
       [_ '()]))
   forms))
;; how much stands before the clauses of a for loop: (for/fold ((acc init)) (clause ..) ..)
(define before-clauses
  (hasheq 'for/sum 0 'for*/sum 0 'for/fold 1 'for*/fold 1 'for/fold/derived 2 'for*/fold/derived 2 'for/sum+ 4 'for*/sum+ 4))
(define (binding-list? bs)
  (and (list? bs) (andmap (lambda (b) (and (list? b) (= (length b) 2) (symbol? (car b)))) bs)))

;; The resolver proper.  TAB receives the bindings, PARAMS-TAB each
;; function's parameters.
(define (resolve prog tab params-tab [expansion values])
  (define seq 0)
  (define (record! u name kind owner fn index)
    (set! seq (+ seq 1))
    (hash-set! tab u (binding u name kind owner fn index seq)))
  ;; a symbol of its own for X; one that is already nobody else's (a
  ;; pass's gensym, where it is bound first) is kept
  (define (fresh x kind owner [fn #f] [index #f])
    (let ([u (if (or (symbol-interned? x) (hash-has-key? tab x)) (string->uninterned-symbol (symbol->string x)) x)])
      (record! u x kind owner fn index)
      u))
  (define (extend env xs us) (append (map cons xs us) env))
  ;; what X means here; a symbol that a macro made, and that nothing binds, is
  ;; the program's function, or the builtin, of its spelling
  (define (look x env)
    (define (global? b) (and b (memq (binding-kind b) '(global function))))
    (cond [(assq x env) => cdr]
          [(or (symbol-interned? x) (global? (hash-ref tab x #f))) x]
          [else (string->symbol (symbol->string x))]))
  (define (rename-formals ps env)
    (cond [(pair? ps) (cons (rename-formals (car ps) env) (rename-formals (cdr ps) env))]
          [(symbol? ps) (look ps env)]
          [else ps]))
  (define (bind-formals ps env owner fn)
    (let* ([xs (formals-names ps)]
           [us (for/list ([x xs] [k (in-naturals)]) (fresh x 'param owner fn k))])
      (values (extend env xs us) us)))
  ;; E with the macro at its head opened, and the one that brings; of a
  ;; begin, the forms in it too: they may define names
  (define (opened e env)
    (define new (if (and (pair? e) (symbol? (car e)) (not (assq (car e) env))) (expansion e) e))
    (if (eq? new e) e (opened new env)))
  (define (opened-body forms env)
    (for/list ([f forms])
      (match (opened f env)
        [(list* 'begin (? list? fs)) (cons 'begin (opened-body fs env))]
        [g g])))
  (define (body source env owner)
    (let* ([own (defined-names source)]	; no macros here, whatever their names
           [forms (opened-body source (extend env own own))]
           [xs (remove-duplicates (defined-names forms))]
           [env (extend env xs (map (lambda (x) (fresh x 'define owner)) xs))])
      (map (lambda (f) (in-body f env owner)) forms)))
  ;; a form of a body whose defines are bound already
  (define (in-body f env owner)
    (match f
      [(list* 'begin (? list? fs)) (cons 'begin (map (lambda (g) (in-body g env owner)) fs))]
      [_ (res f env owner)]))
  (define (function header forms env owner)
    ;; HEADER: (name . formals), NAME already in ENV
    (let*-values ([(n) (look (car header) env)]
                  [(env2 us) (bind-formals (cdr header) env owner n)])
      (hash-set! params-tab n us)
      (list* 'define (cons n (rename-formals (cdr header) env2)) (body forms env2 owner))))
  (define (quasi q env owner)
    (match q
      [(list (and h (or 'unquote 'unquote-splicing)) e) (list h (res e env owner))]
      [(? pair?) (cons (quasi (car q) env owner) (quasi (cdr q) env owner))]
      [_ q]))
  (define (res source env owner)
    (define e (opened source env))
    (define (r x) (res x env owner))
    (match e
      [(? symbol?) (look e env)]
      [(? (lambda (x) (not (pair? x)))) e]
      [(list* 'quote _) e]
      [(list 'quasiquote q) (list 'quasiquote (quasi q env owner))]
      [(list* 'define (cons (? symbol? _) _) (? list? forms)) (function (cadr e) forms env owner)]
      [(list 'define (? symbol? x) v) (list 'define (look x env) (r v))]
      [(list 'define-values (? list? ids) v) (list 'define-values (map (lambda (x) (look x env)) ids) (r v))]
      [(list* 'lambda ps (? list? forms))
       (let-values ([(env2 us) (bind-formals ps env owner #f)])
         (list* 'lambda (rename-formals ps env2) (body forms env2 owner)))]
      [(list* 'let (? symbol? n) (? binding-list? bs) (? list? forms))
       (let* ([xs (map car bs)]
              [un (fresh n 'loop owner)]
              [us (for/list ([x xs] [k (in-naturals)]) (fresh x 'param owner un k))]
              [env2 (extend (extend env (list n) (list un)) xs us)])
         (hash-set! params-tab un us)
         (list* 'let un (map (lambda (u b) (list u (r (cadr b)))) us bs) (body forms env2 owner)))]
      [(list* 'let (? binding-list? bs) (? list? forms))
       (let* ([xs (map car bs)] [us (map (lambda (x) (fresh x 'let owner)) xs)])
         (list* 'let (map (lambda (u b) (list u (r (cadr b)))) us bs) (body forms (extend env xs us) owner)))]
      [(list* 'let* (? binding-list? bs) (? list? forms))
       (let loop ([bs bs] [env env] [acc '()])
         (if (null? bs)
             (list* 'let* (reverse acc) (body forms env owner))
             (let ([u (fresh (caar bs) 'let owner)])
               (loop (cdr bs) (extend env (list (caar bs)) (list u))
                     (cons (list u (res (cadar bs) env owner)) acc)))))]
      [(list* (and h (or 'letrec 'letrec*)) (? binding-list? bs) (? list? forms))
       (let* ([xs (map car bs)] [us (map (lambda (x) (fresh x 'let owner)) xs)] [env2 (extend env xs us)])
         (list* h (map (lambda (u b) (list u (res (cadr b) env2 owner))) us bs) (body forms env2 owner)))]
      [(list* (and h (or 'let-values 'let*-values 'let-values*))
              (? (lambda (bs) (and (list? bs) (andmap (lambda (b) (and (list? b) (= (length b) 2))) bs))) bs)
              (? list? forms))
       (let loop ([bs bs] [env2 env] [acc '()])
         (if (null? bs)
             (list* h (reverse acc) (body forms env2 owner))
             (let* ([xs (formals-names (caar bs))]
                    [us (map (lambda (x) (fresh x 'let owner)) xs)]
                    [env3 (extend env2 xs us)])
               (loop (cdr bs) env3
                     (cons (list (rename-formals (caar bs) env3)
                                 (res (cadar bs) (if (eq? h 'let-values) env env2) owner))
                           acc)))))]
      [(list* 'do (? (lambda (bs) (and (list? bs)
                                       (andmap (lambda (b) (and (list? b) (pair? b) (pair? (cdr b)) (symbol? (car b)))) bs)))
                     bs)
              (? list? test) (? list? forms))
       (let* ([xs (map car bs)] [us (map (lambda (x) (fresh x 'do owner)) xs)] [env2 (extend env xs us)])
         (list* 'do
                (map (lambda (u b) (list* u (r (cadr b)) (map (lambda (s) (res s env2 owner)) (cddr b)))) us bs)
                (map (lambda (x) (res x env2 owner)) test)
                (body forms env2 owner)))]
      [(list* 'case x (? list? cs))
       (list* 'case (r x)
              (map (lambda (c) (if (and (pair? c) (list? c)) (cons (car c) (body (cdr c) env owner)) c)) cs))]
      [(list* 'cond (? list? cs))
       (cons 'cond
             (map (lambda (c)
                    (cond [(not (and (pair? c) (list? c))) c]
                          [(memq '=> c) (map (lambda (x) (if (eq? x '=>) x (r x))) c)]
                          [else (cons (if (eq? (car c) 'else) 'else (r (car c))) (body (cdr c) env owner))]))
                  cs))]
      [(list* (and h (or 'when 'unless)) c (? list? forms)) (list* h (r c) (body forms env owner))]
      ;; the loops of the array layer (array-macros.scm), where only the
      ;; program's own macros are opened so far
      [(list* (and h (or 'range-for 'range-sum)) (cons (? symbol? i) (? list? bounds)) (? list? forms))
       #:when (of-the-layer? h env)
       (define u (fresh i 'do owner))
       (list* h (cons u (map r bounds)) (body forms (extend env (list i) (list u)) owner))]
      [`(range-fold ((,(? symbol? acc) ,init) (,(? symbol? i) ,bounds ...)) ,next) #:when (of-the-layer? 'range-fold env)
       (define us (list (fresh acc 'do owner) (fresh i 'do owner)))
       `(range-fold ((,(first us) ,(r init)) (,(second us) ,@(map r bounds))) ,(res next (extend env (list acc i) us) owner))]
      [(cons (? (lambda (h) (hash-has-key? before-clauses h)) h) (? list? parts))
       #:when (and (of-the-layer? h env) (> (length parts) (hash-ref before-clauses h)) (binding-list? (list-ref parts (hash-ref before-clauses h))))
       (define-values (before clauses+body) (split-at parts (hash-ref before-clauses h)))
       (cons h (for-loop (regexp-match? #rx"^for[*]" (symbol->string h)) before (car clauses+body) (cdr clauses+body) env owner))]
      [(list* 'begin (? list? forms)) (cons 'begin (body forms env owner))]
      [(? list?) (map r e)]
      [(cons a d) (cons (r a) (r d))]))
  (define (of-the-layer? h env) (not (or (assq h env) (hash-has-key? tab h)))) ; no name of the program's
  ;; Racket's for loops: the accumulators, which stand last in BEFORE, then the
  ;; variable of each clause; of nested loops a clause sees what is before it
  (define (for-loop nested? before clauses forms env owner)
    (define accs (if (and (pair? before) (binding-list? (last before))) (last before) '()))
    (define as (for/list ([b accs]) (fresh (car b) 'do owner)))
    (define env1 (extend env (map car accs) as))
    (define-values (cs inside)
      (for/fold ([cs '()] [inside env1]) ([c clauses])
        (define x (fresh (car c) 'do owner))
        (values (cons (list x (res (cadr c) (if nested? inside env) owner)) cs) (extend inside (list (car c)) (list x)))))
    (append (map (lambda (x) (if (eq? x accs) (for/list ([a as] [b accs]) (list a (res (cadr b) env owner))) (res x env owner))) before)
            (cons (reverse cs) (body forms inside owner))))
  ;; the top level: its defines are the globals
  (define (top-forms f)
    (match f [(list* 'begin (? list? fs)) (append-map top-forms fs)] [_ (list f)]))
  (define program (car (opened-body (list prog) '())))
  (for ([f (top-forms program)])
    (match f
      [(list* 'define (cons (? symbol? n) _) _) (record! n n 'function #f #f #f)]
      [(list* 'define (? symbol? n) _) (unless (hash-ref tab n #f) (record! n n 'global #f #f #f))]
      [(list 'define-values (? list? ids) _)
       (for ([n ids]) (when (symbol? n) (unless (hash-ref tab n #f) (record! n n 'global #f #f #f))))]
      [_ (void)]))
  (let top ([f program])
    (match f
      [(list* 'begin (? list? fs)) (cons 'begin (map top fs))]
      [(list* 'define (cons (? symbol? n) _) (? list? forms)) (function (cadr f) forms '() n)]
      [_ (res f '() #f)])))

;;[ja] 局所の束縛ごとに専用のシンボルを割り当てたプログラムを返し、表を作り直す。
(define (resolve-scopes prog [expansion values])
  (hash-clear! table)
  (hash-clear! spelled)
  (hash-clear! fn-params)
  (resolve prog table fn-params expansion))

;; PROG, its scopes resolved, with a spelling for each symbol that a macro or
;; a pass has made: k1, k2, .., counted in each function, so that a function
;; reads the same whatever stands around it.  One at the top level is no
;; function's as well.
;;[ja] マクロや書き換えが作った記号に綴りを付ける(k1、k2、..)。関数ごとに数えるので、ほかの関数が
;;[ja] 変わっても同じ名前になる。大域のものの名前は、どの関数でも使わない。
(define (name-the-made prog)
  (define taken (list->mutable-seteq (map scope-spelling (filter symbol? (flatten prog)))))
  (define numbers (make-hash))		; (function . stem) -> the last one given
  (define (spelling s owner)
    (define stem (regexp-replace #px"[0-9]+$" (symbol->string s) ""))
    (let next ([k (+ 1 (hash-ref numbers (cons owner stem) 0))])
      (define name (format "~a~a" stem k))
      (cond [(set-member? taken (string->symbol name)) (next (+ k 1))]
            [else (hash-set! numbers (cons owner stem) k)
                  name])))
  (define (named s)
    (define b (scope-binding s))
    (cond [(not b) (string->symbol (symbol->string s))]	; quoted
          [(symbol-interned? (binding-name b)) s]
          [else
           (define name (spelling s (binding-owner b)))
           (when (scope-global s) (set-add! taken (string->symbol name)))
           (scope-respell s name)]))
  (define names (make-hasheq))
  (define (name! s) (hash-ref! names s (lambda () (named s))))
  (let globals ([x prog])
    (cond [(pair? x) (globals (car x)) (globals (cdr x))]
          [(and (symbol? x) (scope-global x)) (name! x)]))
  (let walk ([x prog])
    (cond [(pair? x) (cons (walk (car x)) (walk (cdr x)))]
          [(symbol? x) (name! x)]
          [else x])))

;; Back to interned symbols.  The result is resolved once more and laid
;; beside PROG: a symbol of PROG must be one binding of the result and
;; the other way round.  Where it is not, an expression has come under
;; another binding of its spelling; that binding gets a spelling no name
;; of the program has, and the check is made again.
;;[ja] 元のシンボルに戻す。戻した結果をもう一度 resolve して元と突き合わせ、
;;[ja] 名前と束縛が 1 対 1 のままかを確かめる。崩れていれば、邪魔な束縛の綴りを
;;[ja] プログラムのどの名前とも違うものに変えてやり直す。
(define (unresolve-scopes prog)
  (define (made? s) (and (symbol? s) (not (symbol-interned? s)) (hash-ref table s #f) #t))
  (define (back e)
    (cond [(made? e) (scope-spelling e)]
          [(pair? e) (cons (back (car e)) (back (cdr e)))]
          [else e]))
  (define (spellings e)
    (let ([h (make-hash)])
      (let walk ([e e])
        (cond [(symbol? e) (hash-set! h (symbol->string (if (made? e) (scope-spelling e) e)) #t)]
              [(pair? e) (walk (car e)) (walk (cdr e))]))
      h))
  (let loop ([tries 0])
    (define out (back prog))
    (define again (resolve out (make-hasheq) (make-hasheq)))
    (define to (make-hasheq))		; symbol of PROG -> symbol of AGAIN
    (define from (make-hasheq))
    (define bad (make-hasheq))
    (let walk ([a prog] [b again])
      (cond [(and (pair? a) (pair? b)) (walk (car a) (car b)) (walk (cdr a) (cdr b))]
            [(and (symbol? a) (symbol? b))
             (let ([b0 (hash-ref to a b)] [a0 (hash-ref from b a)])
               (hash-set! to a b0)
               (hash-set! from b a0)
               (unless (eq? b0 b) (hash-set! bad a #t))
               (unless (eq? a0 a) (hash-set! bad a #t) (hash-set! bad a0 #t)))]
            [else (void)]))
    (define respellable (filter made? (hash-keys bad)))
    (cond
      [(zero? (hash-count bad)) out]
      [(or (null? respellable) (> tries 20))
       (error 'scm2cpp "internal: a rewrite moved ~a out of its scope"
              (sort (map symbol->string (hash-keys bad)) string<?))]
      [else
       (let ([used (spellings prog)])
         (for ([s (sort respellable < #:key (lambda (s) (binding-seq (hash-ref table s))))])
           (let ([base (symbol->string (scope-spelling s))])
             (let pick ([k 2])
               (let ([str (format "~a_~a" base k)])
                 (if (hash-ref used str #f)
                     (pick (+ k 1))
                     (begin (hash-set! used str #t) (hash-set! spelled s str))))))))
       (loop (+ tries 1))])))

(module+ test
  (require rackunit)
  (define (same-spelling? a b)
    (cond [(and (pair? a) (pair? b)) (and (same-spelling? (car a) (car b)) (same-spelling? (cdr a) (cdr b)))]
          [(and (symbol? a) (symbol? b)) (equal? (symbol->string a) (symbol->string b))]
          [else (equal? a b)]))
  ;; two functions' x are two symbols, each bound once
  (let* ([p '(begin (define (f x) (+ x 1)) (define (g x) (let ((x (* x 2))) x)))]
         [r (resolve-scopes p)])
    (check-true (same-spelling? p r))
    (match r
      [`(begin (define (f ,x1) (+ ,x2 1)) (define (g ,x3) (let ((,x4 (* ,x5 2))) ,x6)))
       (check-eq? x1 x2) (check-eq? x3 x5) (check-eq? x4 x6)
       (check-false (eq? x1 x3)) (check-false (eq? x3 x4))
       (check-eq? (binding-kind (scope-binding x3)) 'param)
       (check-eq? (binding-owner (scope-binding x4)) 'g)
       (check-eq? (binding-index (scope-binding x3)) 0)])
    (check-equal? (unresolve-scopes r) p))
  ;; a name for an analysis is one of its own, and takes none of gensym's numbers
  (let ([number (lambda () (string->number (cadr (regexp-match #rx"([0-9]+)$" (symbol->string (gensym 'x))))))])
    (define before (number))
    (define marks (list (scope-mark 'x) (scope-mark 'x)))
    (check-equal? (number) (+ before 1))
    (check-false (or (equal? (car marks) (cadr marks)) (memq 'x marks)))
    (check-equal? (map symbol->string marks) '("x" "x")))
  ;; what a macro or a pass has made is counted in each function, past the names that are there; a global's is no function's
  (let ([g (lambda (s) (string->uninterned-symbol s))])
    (define-values (a b c t) (values (g "arg17") (g "arg18") (g "arg99") (g "table5")))
    (define named (unresolve-scopes (name-the-made (resolve-scopes `(begin (define (f x) (let ((,a x) (,b 2)) (+ ,a ,b))) (define (h arg1) (let ((,c arg1)) ,c)) (define ,t '(,(g "none3"))) (define (k x) (let ((,(g "table7") x)) ,t)))))))
    (check-true (same-spelling? named '(begin (define (f x) (let ((arg2 x) (arg3 2)) (+ arg2 arg3))) (define (h arg1) (let ((arg2 arg1)) arg2)) (define table1 '(none3)) (define (k x) (let ((table2 x)) table1))))
		(format "~s" named)))
  ;; globals and free names keep their symbol; data is not touched
  (let ([r (resolve-scopes '(begin (define n 3) (define (f v) (case v ((n v) (quote v)) (else (vector-ref v n))))))])
    (match r
      [`(begin (define n 3) (define (f ,v) (case ,v2 ((n v) (quote v)) (else (vector-ref ,v3 n)))))
       (check-eq? v v2) (check-eq? v v3) (check-eq? (scope-global 'n) 'global) (check-eq? (scope-global 'f) 'function)]))
  ;; do: the init is outside, the step inside; internal defines cover the body
  (match (resolve-scopes '(define (f i) (define k (g i)) (define (g j) (+ j k)) (do ((i i (+ i 1))) ((= i k) i))))
    [`(define (f ,i) (define ,k (,g ,i1)) (define (,g1 ,j) (+ ,j1 ,k1)) (do ((,i2 ,i3 (+ ,i4 1))) ((= ,i5 ,k2) ,i6)))
     (check-eq? i i1) (check-eq? i i3) (check-eq? i2 i4) (check-eq? i2 i6) (check-false (eq? i i2))
     (check-eq? g g1) (check-eq? k k1) (check-eq? k k2) (check-true (scope-local? g))])
  ;; an expression moved under another binding of its spelling: that
  ;; binding is spelled anew
  (let* ([r (resolve-scopes '(begin (define grid 1) (define (f grid) (h grid))))])
    (match r
      [`(begin ,d (define (f ,g) (h ,g1)))
       (check-equal? (unresolve-scopes `(begin ,d (define (f ,g) (h ,g1 grid))))
                     '(begin (define grid 1) (define (f grid_2) (h grid_2 grid))))])))
