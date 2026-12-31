#lang racket
;;;; The macros of a program: its own (define-macro, defmacro, define-syntax,
;;;; define-syntax-rule) and the layer of arrays and folds that every program
;;;; has (array-macros.scm).  (expand-macros FORMS) is the program without
;;;; them: each use is replaced by what it stands for, the definitions are
;;;; gone, and all else is as it was written.  LAYER is the macros that are
;;;; there without a definition.  Two forms of the language itself, case and
;;;; quasiquote, go with them, and no later stage has to know those.
;;;;
;;;; A macro is a procedure from a use to a form.  Where a name means the
;;;; macro, and which variable a name of the result means, is scope.scm's to
;;;; say: a symbol that a macro made (by gensym, or a name in the template of
;;;; a define-syntax) is a variable of its own, however it is spelled.
;;[ja] プログラムのマクロの展開。自前の定義と、どのプログラムにもある配列と畳み込みの層
;;[ja] (array-macros.scm)を、使っている所で置き換える。ほかは書かれたまま残す。言語そのものの
;;[ja] case と準クォートもここで開くので、後の段は知らなくてよい。
;;[ja] マクロは「使用の式 -> 式」の手続き。名前がマクロを指すか、結果の中の名前がどの変数を
;;[ja] 指すかは scope.scm が決める。マクロが作った記号(gensym、define-syntax の雛形の名前)は、
;;[ja] 綴りが何であっても、それだけの変数になる。

(provide expand-macros expand-own-macros macro-names)

(require "scope.scm" (only-in "array-macros.scm" layer-macros read-by-with-arrays) (only-in "rewrite-cxx.scm" effects-in))

(define (expand-macros forms #:layer [layer layer-macros])
  (define-values (definitions program) (partition macro-definition? forms))
  (define macros (macros-of definitions layer (append-map defined-names program)))
  (define (expansion use)
    (define macro (hash-ref macros (car use) #f))
    (if macro (open macro use) use))
  (cdr (unresolve-scopes (name-the-made (without-idle-names (resolve-scopes (cons 'begin program) expansion))))))

;; FORMS with the program's own macros opened and those of the layer not: what
;; the derivation and the lowering to BLAS calls read.  #f where that cannot
;; be, with a note on stderr that says what is WITHOUT it: with-arrays reads
;; (scale c v) before any macro is opened, and one of the program's called scale
;; would be opened before with-arrays.
;;[ja] プログラム自身のマクロだけを開く。導出と BLAS への置き換えが読む形。with-arrays が自分で読む名前(row、scale など)の
;;[ja] マクロをプログラムが持つときは、先に開くと意味が変わるので、標準エラーに一言書いて #f を返す。
(define (expand-own-macros forms without)
  (define taken (filter (lambda (name) (memq name read-by-with-arrays)) (macro-names forms)))
  (cond [(null? taken) (expand-macros forms #:layer (hasheq))]
        [else (eprintf "scm2cpp: the program has a macro called ~a, a name that with-arrays reads itself: ~a\n" (car taken) without)
              #f]))

(define (open macro use)
  (with-handlers ([exn:fail? (lambda (e) (error 'scm2cpp "macro expansion failed: ~a\n  in ~.s" (exn-message e) use))])
    (macro use)))

(define definers '(define-macro defmacro define-syntax define-syntax-rule))
(define (macro-definition? f) (and (pair? f) (memq (car f) definers) #t))
(define (macro-names forms)
  (for/list ([f forms] #:when (macro-definition? f)) (match (cadr f) [(cons name _) name] [name name])))

;; the names that a top-level form defines
(define (defined-names f)
  (match f
    [(list* 'define (or (cons name _) name) _) (list name)]
    [(list* 'begin fs) (append-map defined-names fs)]
    [_ '()]))

;; What the two forms stand for.  The oracle's Racket has its own, so they are
;; not in the layer.  A name in the result is the builtin's, also where the
;; program has a variable of that name.
;;[ja] 2 つの形が表すもの。判定役の Racket には元からあるので、共有する層には入れない。
(define language-macros
  (hasheq 'case (lambda (use) (case-as-cond use))
          'quasiquote (lambda (use) (as-list (cadr use)))))
(define (builtin name) (string->uninterned-symbol name))

;; (case KEY ((1 a) E) .. (else F)): the key gets a name, unless it is one.  A
;; number compares by =, any other datum by eqv?.
(define (case-as-cond use)
  (match use
    [(list 'case key (and clauses (list (or 'else (? list?)) _ ...)) ..1)
     #:when (not (memq 'else (map car (drop-right clauses 1))))
     (define k (if (symbol? key) key (string->uninterned-symbol "scm2cpp-case-key")))
     (define (same? d)
       (cond [(number? d) (list (builtin "=") k d)]
             [else (list (builtin "eqv?") k (if (symbol? d) `(quote ,d) d))]))
     (define (test data) (match (map same? data) [(list t) t] [ts `(or ,@ts)]))
     (define choice `(cond ,@(map (lambda (c) (cons (if (list? (car c)) (test (car c)) 'else) (cdr c))) clauses)))
     (if (symbol? key) choice `(let ((,k ,key)) ,choice))]
    [_ use]))

;; `(a ,x ,@l): an unquote is the expression, a splice is appended, and
;; anything else is quoted (a number or a string is itself).
(define (as-list q)
  (match q
    [(list 'unquote e) e]
    [(? symbol?) `(quote ,q)]
    ['() ''()]
    [(? list?)
     (define (splice? x) (and (pair? x) (eq? (car x) 'unquote-splicing)))
     (define (one x) (list (builtin "list") (as-list x)))
     (if (ormap splice? q)
         ;; the runtime's append takes two lists, so the parts nest
         (let nest ([parts (map (lambda (x) (if (splice? x) (cadr x) (one x))) q)])
           (if (null? (cdr parts)) (car parts) (list (builtin "append") (car parts) (nest (cdr parts)))))
         (cons (builtin "list") (map as-list q)))]
    [_ q]))

;; name -> macro: the program's own, and those of the layer that it defines
;; nothing in the place of.  What a macro does is Racket's to evaluate.
(define (macros-of definitions layer globals)
  (define macros (hash-copy layer))
  (for ([(name macro) language-macros]) (hash-set! macros name macro))
  (for ([name globals]) (hash-remove! macros name))
  (for ([name definers])
    (hash-set! macros name (lambda (use) (error "a macro is defined at the top level, not inside a form"))))
  (define ns (if (null? definitions) #f (make-base-namespace)))
  (define (value e) (eval e ns))
  (define (on-data expansion) (lambda (use) (apply expansion (cdr use))))
  (define (on-syntax transformer) (by-template transformer ns macros))
  (for ([d definitions])
    (define-values (name macro)
      (match d
        [(or (list* 'define-macro (cons name params) body) (list* 'defmacro name params body))
         (values name (on-data (value `(lambda ,params ,@body))))]
        [(list 'define-macro name expansion) (values name (on-data (value expansion)))]
        [(list 'define-syntax-rule (cons name pattern) template)
         (values name (on-syntax (value `(syntax-rules () [(_ . ,pattern) ,template]))))]
        [(list* 'define-syntax (cons name params) body) (values name (on-syntax (value `(lambda ,params ,@body))))]
        [(list 'define-syntax name transformer) (values name (on-syntax (value transformer)))]))
    (hash-set! macros name macro))
  macros)

;; The macro that a transformer of Racket's is.  A name of the result that
;; is the template's, not the use's, becomes a symbol of its own, but for
;; the names of forms (let, else, a macro), which mean the same everywhere.
;;[ja] Racket の変換手続きをマクロにする。結果の中の、使う側から来たのではない雛形の名前は
;;[ja] 専用の記号にする。ただし構文の名前(let、else、マクロ)はそのまま。
(define ((by-template transformer ns macros) use)
  (define (form? name)
    (or (hash-has-key? macros name)
        (hash-has-key? layer-macros name)
        (with-handlers ([exn:fail:syntax? (lambda (e) #t)] [exn:fail:contract:variable? (lambda (e) #f)])
          (namespace-variable-value name #t #f ns)
          #f)))
  (define own (make-hasheq))
  (define mark (make-syntax-introducer))
  (define given (parameterize ([current-namespace ns]) (namespace-syntax-introduce (datum->syntax #f use))))
  (let walk ([x (mark (transformer (mark given)))])
    (match x
      [(? identifier?)
       (define name (syntax-e x))
       (if (or (bound-identifier=? x (datum->syntax given name)) (form? name))
           name
           (hash-ref! own name (lambda () (string->uninterned-symbol (symbol->string name)))))]
      [(? syntax?) (walk (syntax-e x))]
      [(cons a d) (cons (walk a) (walk d))]
      [_ (syntax->datum (datum->syntax #f x))])))

;; A macro gives a name to whatever it wants evaluated once, and its loops
;; count by names of their own.  A name that makes no difference goes, and the
;; loop is the one that would be written by hand:
;;
;;   (let ((x1 y)) E)                nothing in E changes y, or x1: y for x1
;;   (let ((x1 (- y 1))) E)          and so here, if E has x1 in one place
;;   (do ((k1 0 (+ k1 1))) (T)       nothing in E changes i: i for k1
;;     (let ((i k1)) E))
;;[ja] マクロは、一度だけ評価したい値に名前を付け、ループは自分の変数で数える。
;;[ja] あってもなくても同じ名前は取り除いて、手で書いたのと同じループに戻す。
(define (without-idle-names program)
  (define-values (effects seen-by?) (effects-in program))
  (define instead (make-hasheq))	; a name that goes -> what is in its place
  (define (made? x) (and (symbol? x) (scope-binding x) (not (symbol-interned? (binding-name (scope-binding x))))))
  (define (arithmetic? e)
    (match e
      [(? pair?) (and (memq (car e) '(+ - * quotient vector-length)) (andmap arithmetic? (cdr e)))]
      [_ (or (symbol? e) (number? e))]))
  (define (idle? b body)
    (match b
      [(list (? made? x) (? arithmetic? e))
       (and (or (not (pair? e)) (= 1 (count (lambda (y) (eq? x y)) (flatten body))))
            (not (assigned? x body)) (not (held? x body)) (not (seen-by? e (effects `(begin ,@body)))))]
      [_ #f]))
  (define (scope bindings body)
    (if (and (null? bindings) (= 1 (length body))) (first body) `(let ,bindings ,@body)))
  (let walk ([e program])
    (match e
      [(? symbol?) (hash-ref instead e e)]
      [`(quote ,_) e]
      [`(let ,(? list? bindings) ,body ...) #:when (ormap (lambda (b) (idle? b body)) bindings)
       (define-values (idle kept) (partition (lambda (b) (idle? b body)) bindings))
       (for ([b idle]) (hash-set! instead (first b) (walk (second b))))
       (scope (walk kept) (walk body))]
      [`(do ((,(? made? k) ,lo ,step)) ,test (let (,b ... (,(? symbol? i) ,k) ,c ...) ,body ...)) #:when (not (assigned? i body))
       (hash-set! instead k i)
       (map walk `(do ((,k ,lo ,step)) ,test ,(scope (append b c) body)))]
      [(? list?) (map walk e)]
      [(cons a d) (cons (walk a) (walk d))]
      [_ e])))

(define (assigned? x e)
  (match e
    [`(set! ,y ,v) (or (eq? x y) (assigned? x v))]
    [(cons a d) (or (assigned? x a) (assigned? x d))]
    [_ #f]))
;; by a function that E makes: it may be called when E is done
(define (held? x e)
  (match e
    [(or `(,(or 'lambda 'delay 'cons-stream) . ,_) `(define (,_ . ,_) . ,_) `(let ,(? symbol?) . ,_)) (and (memq x (flatten e)) #t)]
    [(cons a d) (or (held? x a) (held? x d))]
    [_ #f]))

;; PROGRAM, its scopes resolved, with a spelling for each symbol that a macro
;; made: k1, k2, .., counted in each function, so that a function reads the
;; same whatever stands around it.
;;[ja] マクロが作った記号に綴りを付ける(k1、k2、..)。関数ごとに数えるので、ほかの関数が
;;[ja] 変わっても同じ名前になる。
(define (name-the-made program)
  (define taken (list->mutable-seteq (map scope-spelling (filter symbol? (flatten program)))))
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
          [else (scope-respell s (spelling s (binding-owner b)))]))
  (define names (make-hasheq))
  (let walk ([x program])
    (cond [(pair? x) (cons (walk (car x)) (walk (cdr x)))]
          [(symbol? x) (hash-ref! names x (lambda () (named x)))]
          [else x])))

(module+ test
  (require rackunit)
  (define (expanded . forms) (expand-macros forms))
  (define square '(define-macro (sq x) (list '* x x)))
  ;; the layer: names are counted in each function, past those it has
  (define (total f v) `(define (,f ,v n) (for/sum ((e (in-vector ,v 0 n))) e)))
  (define (loop v sum k)
    `(let ((,sum 0))
       (do ((,k 0 (+ ,k 1))) ((>= ,k n)) (let ((e (vector-ref ,v ,k))) (set! ,sum (+ ,sum e))))
       ,sum))
  (check-equal? (expanded (total 'f 'v) (total 'g 'k1))
                `((define (f v n) ,(loop 'v 'sum1 'k2)) (define (g k1 n) ,(loop 'k1 'sum1 'k2))))
  ;; a name for a value stays where the value could be another by the next
  ;; round, and the counter's own where the body assigns the variable; else the
  ;; loop is the one written by hand
  (define (summed clause . body) (expanded `(define (f n v w) (for/sum (,clause) ,@body))))
  (define (as-loop counter lo hi next #:names [names '()] #:reads [reads '()])
    (define step `(set! sum1 (+ sum1 ,next)))
    `((define (f n v w)
        (let ((sum1 0) ,@names)
          (do ((,counter ,lo (+ ,counter 1))) ((>= ,counter ,hi)) ,(if (null? reads) step `(let ,reads ,step)))
          sum1))))
  (check-equal? (summed '(i (in-range (- n 1))) 'i) (as-loop 'i 0 '(- n 1) 'i))
  (check-equal? (summed '(x (in-vector v)) '(* x n)) (as-loop 'k1 0 '(vector-length v) '(* x n) #:reads '((x (vector-ref v k1)))))
  (check-equal? (summed '(i (in-range (- n 1))) '(set! n 9) 'i)
                (as-loop 'i 0 'bound1 '(let () (set! n 9) i) #:names '((bound1 (- n 1)))))
  (check-equal? (summed '(i (in-range (vector-ref w 0))) '(vector-set! w 0 i) 'i)
                (as-loop 'i 0 'bound1 '(let () (vector-set! w 0 i) i) #:names '((bound1 (vector-ref w 0)))))
  (check-equal? (summed '(x (in-vector v)) '(set! v w) 'x)
                (as-loop 'k1 0 '(vector-length vec1) '(let () (set! v w) x) #:names '((vec1 v)) #:reads '((x (vector-ref vec1 k1)))))
  (check-equal? (summed '(i (in-range n)) '(set! i (* i i)) 'i)
                (as-loop 'k1 0 'n '(let () (set! i (* i i)) i) #:reads '((i k1))))
  ;; a function that a macro makes has the value of the time it was made
  (check-equal? (expanded '(define-syntax-rule (constantly e) (let ((t e)) (lambda () t))) '(define (f x) (constantly x)))
                '((define (f x) (let ((t1 x)) (lambda () t1)))))
  ;; ways to define a macro; the place does not matter, the names of the
  ;; program's own functions go before the layer's
  (for ([definition (list square
                          '(define-macro sq (lambda (x) `(* ,x ,x)))
                          '(defmacro sq (x) `(* ,x ,x))
                          '(define-syntax-rule (sq x) (* x x))
                          '(define-syntax sq (syntax-rules () ((_ x) (* x x))))
                          '(define-syntax (sq use) (syntax-case use () ((_ x) #'(* x x)))))])
    (check-equal? (expanded '(define (f a) (sq (+ a 1))) definition) '((define (f a) (* (+ a 1) (+ a 1))))))
  (check-equal? (expanded '(define (range-sum a b) (+ a b)) '(define (f x) (range-sum x 1)))
                '((define (range-sum a b) (+ a b)) (define (f x) (range-sum x 1))))
  ;; a variable by the name of a macro is a variable, a datum a datum
  (for ([same '((define (f sq x) (sq x))
                (define (f x) (define (sq y) (- y 1)) (sq x))
                (define (f x) (let ((sq (lambda (y) (- y 1)))) (sq x)))
                (define (f x) (let sq ((k x)) (if (= k 0) 0 (sq (- k 1)))))
                (define (f x) (eq? x '(sq 2))))])
    (check-equal? (expanded square same) (list same)))
  (check-equal? (expanded square '(define (f x) (case x ((sq) '(sq 2)) (else `(sq ,(sq x) (sq 3))))))
                '((define (f x) (cond ((eqv? x 'sq) '(sq 2)) (else (list 'sq (* x x) (list 'sq 3)))))))
  ;; the key of a case has a name of its own, counted in each function, unless
  ;; it is one; the names in what a form stands for are the builtins'
  (check-equal? (expanded '(define (f x) (case (h x) ((1) 2) (else 3)))
                          '(define (g x) (case (h x) ((4 b) 2) (else (case (k x) ((#\a) 1) (else `()))))))
                '((define (f x) (let ((scm2cpp-case-key1 (h x))) (cond ((= scm2cpp-case-key1 1) 2) (else 3))))
                  (define (g x)
                    (let ((scm2cpp-case-key1 (h x)))
                      (cond ((or (= scm2cpp-case-key1 4) (eqv? scm2cpp-case-key1 'b)) 2)
                            (else (let ((scm2cpp-case-key2 (k x))) (cond ((eqv? scm2cpp-case-key2 #\a) 1) (else '())))))))))
  (check-equal? (expanded '(define (f list l) `(1 ,list ,@l (a "b"))))
                '((define (f list_2 l) (append (list 1) (append (list list_2) (append l (list (list 'a "b"))))))))
  ;; a variable of the template beside one of its name in the use
  (define swap '(define-syntax-rule (swap! a b) (let ((tmp a)) (set! a b) (set! b tmp))))
  (check-equal? (expanded swap '(define (f tmp x) (swap! tmp x)))
                '((define (f tmp x) (let ((tmp1 tmp)) (set! tmp x) (set! x tmp1)))))
  ;; a form that a macro makes once and uses twice: two bindings
  (check-equal? (expanded '(define-macro (doubled x)
                             (let* ((g (gensym 'g)) (e `(let ((,g ,x)) (* ,g ,g)))) `(+ ,e ,e)))
                          '(define (f x) (doubled (- x 1))))
                '((define (f x) (+ (let ((g1 (- x 1))) (* g1 g1)) (let ((g2 (- x 1))) (* g2 g2))))))
  ;; a global or a builtin that the template names, beside a local variable
  ;; of its name
  (check-equal? (expanded '(define-syntax-rule (scaled x) (max 0 (* scale x))) '(define scale 3)
                          '(define (f max scale) (+ max (scaled scale))))
                '((define scale 3) (define (f max_2 scale_2) (+ max_2 (max 0 (* scale scale_2))))))
  ;; definitions that a macro makes
  (check-equal? (expanded '(define-macro (pair a b) `(begin (define ,a 1) (define (,b x) (+ x ,a)))) '(pair p q))
                '((begin (define p 1) (define (q x) (+ x p)))))
  ;; ... also where its first value calls the function of that name
  (check-equal? (expanded '(define-syntax-rule (bigger v) (let ((max (max v 1))) (+ max 2))) '(define (f x) (bigger x)))
                '((define (f x) (let ((max1 (max x 1))) (+ max1 2)))))
  ;; the program's own macros opened and the layer's not: the loops of the
  ;; layer bind the variables of a template, too
  (define (own . forms) (expand-own-macros forms "nothing is derived"))
  (for ([c '(((range-for (k l) e)                                 (range-for (k1 3) (g k)))
             ((range-for (k 1 l) (define i k) (h i e))            (range-for (k1 1 3) (define i1 k1) (h i1 (g k))))
             ((range-sum (k l) (* k e))                           (range-sum (k1 3) (* k1 (g k))))
             ((range-fold ((abs (abs l)) (k l)) (+ abs k e))      (range-fold ((abs1 (abs 3)) (k1 3)) (+ abs1 k1 (g k))))
             ((for/sum ((k (in-range l)) (i (in-range 2))) (* i e)) (for/sum ((k1 (in-range 3)) (i1 (in-range 2))) (* i1 (g k))))
             ((for*/sum ((k (in-range l)) (i (in-range k))) (* i e)) (for*/sum ((k1 (in-range 3)) (i1 (in-range k1))) (* i1 (g k))))
             ((for/fold ((s l)) ((k (in-range s))) (+ s k e))     (for/fold ((s1 3)) ((k1 (in-range s))) (+ s1 k1 (g k))))
             ((for/fold/derived l ((s l)) ((k (in-range l))) (+ s e)) (for/fold/derived 3 ((s1 3)) ((k1 (in-range 3))) (+ s1 (g k))))
             ((for/sum+ #:zero 0 #:add + ((k (in-range l))) (* k e)) (for/sum+ #:zero 0 #:add + ((k1 (in-range 3))) (* k1 (g k)))))])
    (check-equal? (own `(define-syntax-rule (each l e) ,(first c)) '(define (f k) (each 3 (g k)))) `((define (f k) ,(second c)))))
  (check-equal? (own '(define-syntax-rule (each l e) (for/sum ((k (in-range l)) (i (in-range k))) (* i e))) '(define k 5) '(define (f k) (each 3 (g k))))
                '((define k 5) (define (f k_2) (for/sum ((k1 (in-range 3)) (i1 (in-range k))) (* i1 (g k_2))))))
  (check-equal? (own '(define-macro (twice s) `(begin ,s ,s)) '(define (f x) (with-arrays ((x (n))) (twice (array-inc! x (scale 2.0 x))))))
                '((define (f x) (with-arrays ((x (n))) (begin (array-inc! x (scale 2.0 x)) (array-inc! x (scale 2.0 x)))))))
  ;; with-arrays reads (scale 2.0 x) before a macro of that name
  (define notes (open-output-string))
  (check-false (parameterize ([current-error-port notes])
                 (own '(define-macro (scale a b) `(* ,a ,b)) '(define (f x) (with-arrays ((x (n))) (array-inc! x (scale 2.0 x)))))))
  (check-equal? (get-output-string notes)
                "scm2cpp: the program has a macro called scale, a name that with-arrays reads itself: nothing is derived\n")
  ;; what a macro refuses stops the translation
  (check-exn #rx"macro expansion failed: for: a clause is" (lambda () (expanded '(define (f n) (for/sum ((i n)) i)))))
  (check-exn #rx"macro expansion failed: a macro is defined at the top level" (lambda () (expanded `(define (f x) ,square (sq x))))))
