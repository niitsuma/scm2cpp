#lang racket
;;;; A program in the one spelling that --derive reads.
;;;;
;;;; The rules of the derivation know a loop that counts, a sum that is assigned to, and an
;;;; array by its own name.  A kernel may say the same in other ways:
;;;;
;;;;   (let loop ((i 0) (k (* j n)) (s 0.0))
;;;;     (if (= i n) s (loop (+ i 1) (+ k 1) (+ s (* (vector-ref x k) (vector-ref r i))))))
;;;;   (for/fold ((s 0.0)) ((i (in-range n))) (+ s (* (vector-ref x (+ offset i)) (vector-ref r i))))
;;;;   (dot-of-row x j r n)
;;;;
;;;; (in-one-spelling FORMS) gives every function that declares shapes the first spelling:
;;;;
;;;;   (let ((s 0.0))
;;;;     (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref x (+ (* j n) i)) (vector-ref r i)))))
;;;;     s)
;;;;
;;;;   loops      for/fold is a do, a named let or a do of several variables one of the index
;;;;              (counted-loops.scm), from 0 up to what the index is = to, whatever its first value
;;;;              is, its direction, and the comparison that ends it;
;;;;   calls      of a function that is given one of the arrays, or knows one, are opened;
;;;;   names      another name for a variable is that variable, one for a place in an array
;;;;              the place, and a place that is moved on in every round one reckoned from the index;
;;;;   elements   of a vector are read by vector-ref and assigned by vector-set!, whatever its declaration
;;;;              would allow, (array-ref r i) say;
;;;;   spellings  no name stands for two variables where both can be seen, nor, in a loop,
;;;;              for the indices of two that have different ends.
;;;;
;;;; The program does what it did.  A function that the derivation has no use for goes on as it
;;;; was written (rewrite-derive.scm).
;;[ja] --derive が読む 1 通りの書き方に、プログラムをそろえる。
;;[ja] 導出の規則が知っているのは、添字で数えるループ、set! で足し込む和、本来の名前で呼ばれる配列だけ。名前付き let、
;;[ja] for/fold、添字以外の変数を持つ do、行の先頭の位置に付けた名前、1 回ごとに進める位置、配列を渡す補助関数の呼び出し、
;;[ja] array-ref で読むベクトルの要素は、どれも同じことの別の書き方なので、先に直しておく。意味は変わらない。導出されなかった
;;[ja] 関数は、書かれたままの形で先へ進む。

(require (only-in "macro-expand.scm" expand-macros) (only-in "array-macros.scm" layer-macros)
         (only-in "rewrite-forms.scm" rewrite-named-let assigned-names) (only-in "counted-loops.scm" counted-loops in-closures)
         (only-in "scope.scm" resolve-scopes unresolve-scopes scope-respell scope-spelling scope-local? scope-global)
         (only-in "rewrite-cxx.scm" sexp-has? with-names flatten-symbols)
         (only-in "sexp-walk.scm" walk-collect tree-map plus minus)
         (only-in "rewrite-raise.scm" by-themselves?) (only-in "rewrite-incremental.scm" pure?)
         (only-in "out-of-sight.scm" binding-form heads-in names-written numbers-in))

(provide in-one-spelling)

;; FORMS, whose own macros are open, in one spelling, form by form; the functions OPEN with the
;; calls in them opened as well.
(define (in-one-spelling forms [open '()])
  (define folds (for/hasheq ([name '(for/fold for*/fold for/fold/derived for*/fold/derived range-fold)]) (values name (hash-ref layer-macros name))))
  (define counted (counted-loops (rewrite-named-let (cons 'begin (expand-macros forms #:layer folds)))))
  (define program (cdr (resolve-scopes counted)))
  (define functions
    (for/hasheq ([f program] #:when (match f [`(define (,(? symbol?) . ,_) . ,_) #t] [_ #f])) (values (caadr f) (cons (cdadr f) (cddr f)))))
  (define never (list->seteq (assigned-names program))) ; what no name may stand for: a variable that is assigned
  (define (plain f)
    (match f
      [`(define (,(? symbol? g) . ,_) . ,_) #:when (sexp-has? f '(with-arrays))
       (define f1 (if (memq g open) (with-calls-open f functions never) f))
       (define never1 (set-union never (list->seteq (assigned-names f1)))) ; those of the opened functions, too
       (for/fold ([f f1] #:result (spelled-apart f)) ([rule (list elements-of-vectors loops-from-0 without-names reckoned-places without-names)]) (rule f never1))]
      [_ f]))
  (cdr (unresolve-scopes (cons 'begin (map plain program)))))

(define (block es) (match es [(list e) e] [_ `(begin ,@es)]))
;; What is left of a let, (let LEFT . ES): without variables, its statements among those around it (parts-by)
(define spliced (make-weak-hasheq))
(define (let-of left es)
  (cond [(pair? left) `(let ,left ,@es)]
        [else (define e (block es)) (when (eq? (car e) 'begin) (hash-set! spliced e #t)) e]))
;; E with F done to its parts
(define (parts-by f e)
  (define (all es) (append-map (lambda (e) (define new (f e)) (if (hash-ref spliced new #f) (cdr new) (list new))) es))
  (match e
    [`(quote ,_) e]
    [`(begin ,es ...) `(begin ,@(all es))]
    [`(do ,bs ,end ,es ...) `(do ,(f bs) ,(f end) ,@(all es))]
    [`(,(and h (or 'define 'lambda 'let 'let* 'letrec 'letrec* 'with-arrays 'range-for 'when 'unless)) ,x ,es ...) `(,h ,(f x) ,@(all es))]
    [(? list?) (map f e)]
    [_ e]))
;; (V ES) -> does the variable V of the function F keep its value while the parts ES of F run?  NEVER: those that
;; are assigned, somewhere in the program
(define (steady f never)
  (define closed (in-closures (cddr f)))
  (lambda (v es) (or (not (set-member? never v)) (and (scope-local? v) (not (memq v closed)) (not (memq v (assigned-names es)))))))
(define (local-functions f)		; those made by a define inside of F, name -> (params . body)
  (for/hasheq ([e (walk-collect pair? (cddr f))] #:when (match e [`(define (,(? symbol?) . ,_) . ,_) #t] [_ #f])) (values (caadr e) (cons (cdadr e) (cddr e)))))
(define (declarations e)
  (append-map (lambda (x) (match x [`(with-arrays ,(? list? ds) . ,_) ds] [_ '()])) (walk-collect pair? e)))

;; ---- calls ----

;; The function F with the calls opened of those FUNCTIONS, name -> (params . body), and of its own
;; that an array is given to whose shape F declares, or that know one.  A call stays where the function
;; may come to itself, makes one, or declares another shape.  A number, and a variable that keeps its value,
;; stands in the place of the parameter; any other argument, and one for a parameter that is assigned,
;; gets a name.
;;[ja] 形を宣言した配列を渡す(または中で使う)関数の呼び出しを、その本体に置き換える。自分に戻ってくる関数、関数を
;;[ja] 作る関数、別の形を宣言する関数の呼び出しは残す。引数は、数と、その間に値の変わらない変数なら、そのまま仮引数の場所に
;;[ja] 置き、ほかは名前を付ける。
(define (with-calls-open f functions never)
  (define own (local-functions f))
  (define shapes (declarations f))
  (define declared (map car shapes))
  (define steady? (steady f never))
  (define room 4000)			; how much the function may grow
  (define (known g) (or (hash-ref own g #f) (hash-ref functions g #f)))
  (define (comes-to-itself? g)
    (let from ([seen '()] [new (flatten-symbols (known g))])
      (match new
        ['() #f]
        [(cons (== g) _) #t]
        [(cons x more) (if (or (memq x seen) (not (known x))) (from seen more) (from (cons x seen) (append (flatten-symbols (known x)) more)))])))
  (define (opened g args)		; the call (G . ARGS) as an expression, or #f
    (match (known g)
      [(cons (? list? ps) body)
       (define size (length (flatten body)))
       (and (pair? body) (andmap symbol? ps) (= (length ps) (length args)) (<= size room) (not (comes-to-itself? g))
            (or (ormap (lambda (a) (memq a declared)) args) (and (hash-has-key? own g) (sexp-has? body declared)))
            (not (sexp-has? body '(define lambda delay make-promise cons-stream letrec letrec* quote)))
            (let ()
              (define new (make-hasheq))
              (for ([x (remove-duplicates (append-map (lambda (e) (match (binding-form e) [(cons bs _) (map car bs)] [_ '()])) (walk-collect pair? body)))] #:when (scope-local? x))
                (hash-set! new x (scope-respell x (symbol->string (scope-spelling x)))))
              (define bindings
                (for*/list ([(p a) (in-parallel ps args)]
                            #:unless (and (or (symbol? a) (number? a)) (not (set-member? never p)) (or (number? a) (steady? a args))
                                          (begin (hash-set! new p a) #t)))
                  (define name (scope-respell p (symbol->string (scope-spelling p))))
                  (hash-set! new p name)
                  (when (set-member? never p) (set! never (set-add never name)))
                  (list name a)))
              (define (placed e) (match e [(? symbol?) (hash-ref new e e)] [`(quote ,_) e] [(cons a b) (cons (placed a) (placed b))] [_ e]))
              (define statements (undeclared (placed body)))
              (and statements
                   (begin (set! room (- room size))
                          (if (null? bindings) (block statements) `(let ,bindings ,@statements))))))]
      [_ #f]))
  ;; the statements ES without the with-arrays that say what F says, or #f
  (define (undeclared es)
    (let/ec return
      (let walk ([es es])
        (append-map (lambda (e)
                      (match e
                        [`(with-arrays ,ds ,ss ...) (if (andmap (lambda (d) (member d shapes)) ds) (walk ss) (return #f))]
                        [`(quote ,_) (list e)]
                        [(? list?) (list (map (lambda (x) (block (walk (list x)))) e))]
                        [_ (list e)]))
                    es))))
  (define new
    (let walk ([e f])
      (match e
        [`(quote ,_) e]
        [`(define ,head ,es ...) `(define ,head ,@(map walk es))]
        [(list (? symbol? g) args ...) (match (opened g args) [#f (cons g (map walk args))] [new (walk new)])]
        [(? list?) (map walk e)]
        [_ e])))
  ;; a function of its own that nobody calls any more is gone
  (let clean ([e new])
    (match e
      [`(quote ,_) e]
      [(? list?) (for/list ([x e] #:unless (match x [`(define (,(? symbol? g) . ,_) . ,_) (and (hash-has-key? own g) (= 1 (length (walk-collect (lambda (y) (eq? y g)) new))))] [_ #f]))
                   (clean x))]
      [_ e])))

;; ---- elements ----

;; F with the elements of what is declared as a vector read by vector-ref, and assigned by vector-set!
(define (elements-of-vectors f never)
  (define vectors (for/seteq ([d (declarations f)] #:when (= 1 (length (cadr d)))) (car d)))
  (define (one? a) (set-member? vectors a))
  (tree-map (lambda (e)
              (match e
                [`(array-ref ,(? one? a) ,i) `(vector-ref ,a ,i)]
                [`(array-set! ,(? one? a) ,i ,v) `(vector-set! ,a ,i ,v)]
                [`(array-inc! ,(? one? a) ,(? pure? i) ,v) `(vector-set! ,a ,i (+ (vector-ref ,a ,i) ,v))]
                [`(array-dec! ,(? one? a) ,(? pure? i) ,v) `(vector-set! ,a ,i (- (vector-ref ,a ,i) ,v))]
                [_ e]))
            f))

;; ---- loops ----

;; F with each loop that counts as (do ((i 0 (+ i 1))) ((= i N)) ..): a range-for, one from 1, one whose end is
;; written by another comparison, and one that counts down.  Where the order of its rounds makes a difference the index
;; of that becomes N - 1 - i, and one from 1 that ends nobody knows where has N - 1 rounds and the index i + 1; but
;; this is done to those alone that go over the rows of a matrix.
;; Where a loop has a result, that stands after it, and what is no statement is gone.
;;[ja] 添字で数えるループを、すべて 0 から上へ数えて (= i N) で終わる do にする。range-for、1 から始まるもの、ほかの比較で終わりを書いたもの、
;;[ja] 逆順のものも。回る順序が結果に関係する逆順のループは、添字を N - 1 - i に書き換え、終わりの N が 1 以上か分からない 1 からのループは、
;;[ja] 添字を i + 1 に書き換えて N - 1 回にする。この 2 つは、行列の行(列)を 1 本ずつ使うループにだけする。
;;[ja] ループの結果の式はループの後ろに置き、文の並びの中の「ただの値」は消す。
(define (loops-from-0 f never)
  (define matrices
    (for*/seteq ([e (walk-collect pair? f)] [d (match e [`(with-arrays ,(? list? ds) . ,_) ds] [_ '()])] #:when (pair? (cdr (cadr d)))) (car d)))
  ;; do the statements SS go along a row, or a column, whose number has I in it?  By a loop, or by a form for one.
  (define (row-number? i ss)
    (define (by-number? reads e) (match e [`(,(? (lambda (h) (memq h reads))) ,(? symbol? a) ,is ...) (and (set-member? matrices a) (sexp-has? is (list i)))] [_ #f]))
    (for/or ([e (walk-collect pair? ss)])
      (or (by-number? '(row col) e)
          (and (memq (car e) '(do range-for)) (ormap (lambda (x) (by-number? '(vector-ref array-ref) x)) (walk-collect pair? e))))))
  (define (extents ds) (filter (lambda (n) (not (sexp-has? n (set->list never)))) (append-map cadr ds)))
  ;; the shapes that the statements ES say whatever happens
  (define (said es)
    (append-map (lambda (e) (match e
                              [`(with-arrays ,ds ,es ...) (append ds (said es))]
                              [`(,(or 'let 'let*) ,(? list?) ,es ...) (said es)]
                              [`(begin ,es ...) (said es)]
                              [_ '()]))
                es))
  (let walk ([e f] [known (extents (said (cddr f)))])
    (define (count? n) (or (exact-nonnegative-integer? n) (and (member n known) #t)))
    (define inside (match e [`(with-arrays ,ds . ,_) (append (extents ds) known)] [_ known]))
    (match (without-idle (parts-by (lambda (x) (walk x inside)) e))
      [`(range-for (,i ,n) ,ss ..1) `(do ((,i 0 (+ ,i 1))) ((= ,i ,n)) ,@(or (assignments ss) ss))]
      [(and loop `(do ((,(? symbol? i) ,from ,step)) (,test ,results ...) ,body ...))
       (match (and (not (set-member? never i)) (rounds-of i from step test count?))
         [(list N k end down?)
          (define ss (map (lambda (s) (moved s i k)) body))
          (define round (assignments ss))
          (define turned? (and down? (not (and round (by-themselves? round i)))))
          (define (with-i e es) (with-names (lambda (x) (and (eq? x i) e)) es))
          (cond [(or (and (or turned? (not (or (zero? k) (count? N)))) (not (row-number? i ss))) (and (sexp-has? results (list i)) (not (pure? end)))) loop]
                [else (let-of '() `((do ((,i 0 (+ ,i 1))) ((= ,i ,N)) ,@(if turned? (with-i (minus (minus N 1) i) ss) (or round ss))) ,@(with-i end results)))])]
         [_ loop])]
      [`(,(and h (or 'for/sum 'for*/sum 'range-sum)) ,clauses ,v) `(,h ,clauses ,(plain-value v))]
      [new new])))

;; The form E without the statements in it that do nothing: what is a value alone, and not E's
(define (without-idle e)
  (define (idle? s) (or (symbol? s) (number? s) (boolean? s) (equal? s '(void))))
  (define (busy es) (filter (lambda (s) (not (idle? s))) es))
  (match e
    [`(do ,bs ,end ,es ...) `(do ,bs ,end ,@(busy es))]
    [`(range-for ,b ,es ..1) (match (busy es) ['() e] [new `(range-for ,b ,@new)])]
    [`(,(and h (or 'let 'let* 'letrec 'letrec* 'with-arrays 'lambda 'when 'unless 'define)) ,x ,es ..1 ,l) `(,h ,x ,@(busy es) ,l)]
    [`(begin ,es ..1 ,l) (match (busy es) ['() l] [new `(begin ,@new ,l)])]
    [_ e]))

;; The statements SS of a loop as assignments alone, each of those in a let with what the variables are in
;; their places; or #f.
;;[ja] ループの文の並びを、代入だけの並びにする。let の中の代入は、変数をその値の式に置き換えて外へ出す。できなければ #f。
(define (assignments ss)
  (define all
    (for/list ([s ss])
      (match s
        [`(begin ,ss ...) (assignments ss)]
        [`(let ((,(? symbol? xs) ,vs) ..1) ,ss ..1) (let ([new (assignments ss)]) (and new (pair? new) (opened xs vs new #t)))]
        [`(,(and h (or 'set! 'vector-set! 'array-set!)) ,to ..1 ,v) (list `(,h ,@to ,(plain-value v)))]
        [_ #f])))
  (and (andmap values all) (append* all)))
;; The value E without the lets in it that can go
(define (plain-value e)
  (tree-map (lambda (e) (match e [`(let ((,(? symbol? xs) ,vs) ..1) ,r) (or (opened xs vs r #f) e)] [_ e])) e))
;; R, an expression or the assignments ((SETTER TO .. VALUE) ..), with the values VS in the places of the variables XS;
;; #f where that is not the same, or one that is more than an element would be computed again: nothing that
;; VS have may be changed before R asks for it.
;;[ja] r の中の変数 xs を、その値の式 vs に置き換えたもの。要素でない式は、1 回しか読まれないときだけ置き換える。vs の読むものが、
;;[ja] r の途中で書き換えられるなら #f(最後の代入の書き先は、読んだあとに書くのでかまわない)。
(define (opened xs vs r assignments?)
  (define (element? v) (match v [(or (? symbol?) (? number?) `(,(or 'vector-ref 'array-ref) . ,_)) #t] [_ #f]))
  (define asked (if assignments? (map cddr r) r))
  (define changed (append (if assignments? (map cadr (drop-right r 1)) '()) (set->list (names-written asked))))
  (and (andmap pure? vs)
       ;; a function may change anything
       (for/and ([h (if assignments? (append-map heads-in (append* asked)) (heads-in asked))]) (and h (not (scope-local? h)) (not (scope-global h))))
       (for/and ([x xs] [v vs]) (and (or (<= (times x r) 1) (element? v)) (not (sexp-has? v changed))))
       (not (ormap (lambda (x) (memq x xs)) (append (if assignments? (map cadr r) '()) changed)))
       (with-names (lambda (y) (for/first ([x xs] [v vs] #:when (eq? x y)) v)) r)))

;; The rounds of (do ((I FROM STEP)) (TEST ..) ..), or #f: (N K END DOWN?).  There are N, in the
;; one of the number R, 0 .. N-1, I is R + K, and END when the loop is over; DOWN? it goes from
;; the last to the first.  (COUNT? N): N is never below 0, nor a fraction.  Every comparison says
;; where the loop ends then; where that is not known (= I N) alone does, from 1 as from 0.
;;[ja] ループの回 (回数 N、番号 r の回での添字は r + K、終わったときの添字の値、逆順か)。N が負でも小数でもないと
;;[ja] 分かっていれば、終わりの条件はどの比較でもよい。分からなければ (= i N) だけ(0 からでも 1 からでも)。
(define (rounds-of i from step test count?)
  (define (comparison t)
    (match t
      [`(not (not ,t)) (comparison t)]
      [`(not (,(and h (or '< '> '<= '>=)) ,a ,b))
       (comparison (list (cdr (assq h '((< . >=) (> . <=) (<= . >) (>= . <)))) a b))]
      [`(,(and h (or '= '< '> '<= '>=)) ,a ,(== i eq?))
       #:when (not (eq? a i))
       (list (cdr (assq h '((= . =) (< . >) (> . <) (<= . >=) (>= . <=)))) i a)]
      [_ t]))
  (define (less-one e) (match e [`(- ,n 1) n] [(? exact-integer?) (+ e 1)] [_ #f]))
  (define (one-more e) (match e [(or `(+ ,n 1) `(+ 1 ,n)) n] [(? exact-integer?) (- e 1)] [_ #f]))
  (define (rounds n k end down?) (and n (count? n) (list n k end down?)))
  (match (list step from (comparison test))
    [`((+ . ,(or `(,(== i eq?) 1) `(1 ,(== i eq?)))) 0 (= ,(== i eq?) ,n)) (list n 0 n #f)]
    [`((+ . ,(or `(,(== i eq?) 1) `(1 ,(== i eq?)))) ,first (,h ,(== i eq?) ,n))
     (match* (first h)
       [(0 '>=) (rounds n 0 n #f)]
       [(0 '>) (rounds (less-one n) 0 (less-one n) #f)]
       [(1 '>) (rounds n 1 `(+ ,n 1) #f)]
       [(1 '>=) (rounds (one-more n) 1 n #f)]
       [(1 '=) (list (or (one-more n) `(- ,n 1)) 1 n #f)]
       [(_ _) #f])]
    [`(,(or `(- ,(== i eq?) 1) `(+ ,(== i eq?) -1) `(+ -1 ,(== i eq?))) ,last (,h ,(== i eq?) ,end))
     (match* (h end)
       [('< 0) (rounds (less-one last) 0 -1 #t)]
       [((or '= '<=) -1) (rounds (less-one last) 0 -1 #t)]
       [((or '= '<=) 0) (rounds last 1 0 #t)]
       [('< 1) (rounds last 1 0 #t)]
       [(_ _) #f])]
    [_ #f]))

;; E with I + K in the place of the number I
(define (moved e i k)
  (define (on d) (cond [(zero? d) i] [(positive? d) `(+ ,i ,d)] [else `(- ,i ,(- d))]))
  (if (zero? k)
      e
      (let walk ([e e])
        (match e
          [(== i eq?) (on k)]
          [(or `(+ ,(== i eq?) ,(? exact-integer? d)) `(+ ,(? exact-integer? d) ,(== i eq?))) (on (+ k d))]
          [`(- ,(== i eq?) ,(? exact-integer? d)) (on (- k d))]
          [`(quote ,_) e]
          [(? list?) (map walk e)]
          [_ e]))))

;; ---- names ----

;; Arithmetic of integers that stay what they are in a round, for those who know that it is an index
(define (place? e never)
  (match e
    [(? symbol?) (not (set-member? never e))]
    [`(,(or '+ '- '*) ,es ..1) (andmap (lambda (x) (place? x never)) es)]
    [_ (exact-integer? e)]))
(define index-heads '(vector-ref vector-set! array-ref array-set! array-inc! array-dec!))
;; the indices of the elements that E reads and writes
(define (indices e)
  (append-map (lambda (x) (match x
                            [`(,(or 'vector-ref 'array-ref) ,_ ,is ...) is]
                            [`(,(? (lambda (h) (memq h index-heads))) ,_ ,is ... ,_) is]
                            [_ '()]))
              (walk-collect pair? e)))
(define (times x e) (count (lambda (y) (eq? y x)) (flatten-symbols e)))
;; Is every X in E in an index?
(define (only-index? x e) (and (positive? (times x e)) (= (times x e) (times x (indices-once e)))))
;; ... those that are in no other index
(define (indices-once e)
  (match e
    [`(quote ,_) '()]
    [`(,(or 'vector-ref 'array-ref) ,a ,is ...) (append is (indices-once a))]
    [`(,(? (lambda (h) (memq h index-heads))) ,a ,is ... ,v) (append is (indices-once a) (indices-once v))]
    [(cons a b) (append (indices-once a) (indices-once b))]
    [_ '()]))

;; F without the second names of a variable, and the names of places in an array.  NEVER: the variables that are
;; assigned, here or in another function.
;;[ja] 変数に付けた別の名前と、配列の中の位置に付けた名前を、元の式に置き換える。
(define (without-names f never)
  (define steady? (steady f never))
  (let walk ([e f])
    (match (parts-by walk e)
      [`(let ,(? list? bs) ,es ...)
       (define closed (in-closures es))
       (define-values (gone kept)
         (partition (lambda (b)
                      (match-define (list x v) b)
                      (and (not (set-member? never x)) (not (memq x closed)) (not (ormap (lambda (e) (match e [`(define . ,_) #t] [_ #f])) es))
                           (match v
                             [(? symbol?) (and (scope-local? v) (steady? v es))]
                             [_ (and (place? v never) (only-index? x es))])))
                    bs))
       (if (null? gone) `(let ,bs ,@es) (let-of kept (with-names (lambda (x) (match (assq x gone) [(list _ v) v] [_ #f])) es)))]
      [new new])))

;; F with the places reckoned from the indices of the loops that are moved on by the same in every round:
;;   (let ((k 0)) (do ((j 0 (+ j 1))) ((= j p)) (do ((i 0 (+ i 1))) ((= i n)) .. (vector-ref x k) .. (set! k (+ k 1)))))
;; reads (vector-ref x (+ (* j n) i)).
;;[ja] 1 回ごとに同じだけ進める位置 k を、ループの添字から計算する式に直す。
(define (reckoned-places f never)
  (define (product a b) (cond [(eqv? a 1) b] [(eqv? b 1) a] [(or (eqv? a 0) (eqv? b 0)) 0] [else `(* ,a ,b)]))
  ;; The statements ES without their assignments to K, which is V before them, and what it is after them: (ES . V);
  ;; of a V that nobody could say, #f.  Or #f.
  (define (reckoned k es v)
    (let/ec return
      (define (fail) (return #f))
      (define (put e) (cond [(zero? (times k e)) e] [v (with-names (lambda (x) (and (eq? x k) v)) e)] [else (fail)]))
      (define new
        (append*
         (for/list ([e es])
           (match e
             [(? (lambda (e) (not (memq k (assigned-names e))))) (list (put e))]
             [(or `(set! ,(== k) (+ ,(== k) ,c)) `(set! ,(== k) (+ ,c ,(== k))))
              #:when (and (place? c never) (zero? (times k c)))
              (set! v (and v (plus v c)))
              '()]
             [`(set! ,(== k) (- ,(== k) ,c))
              #:when (and (place? c never) (zero? (times k c)))
              (set! v (and v (minus v c)))
              '()]
             [`(begin ,ss ...) (match (reckoned k ss v) [(cons ss new-v) (set! v new-v) ss] [_ (fail)])]
             [`(let ,(? list? bs) ,ss ...)
              #:when (not (memq k (assigned-names bs)))
              (define inits (map put bs))
              (match (reckoned k ss v)
                [(cons ss new-v) (set! v (and new-v (not (sexp-has? new-v (map car bs))) new-v)) (if (null? ss) '() (list `(let ,inits ,@ss)))]
                [_ (fail)])]
             [`(do ((,i ,(? exact-integer? from) (+ ,i2 1))) (,test ,rs ...) ,ss ...)
              #:when (and v (eq? i i2) (zero? (times k (cons test rs))))
              (define by		; what a round adds to K
                (match (reckoned k ss k) [(cons _ after) (match after [(or `(+ ,(== k) ,d) `(+ ,(== k) ,d)) d] [(== k) 0] [_ #f])] [_ #f]))
              (unless (and by (place? by never) (not (sexp-has? by (list* i k (append-map (lambda (x) (match (binding-form x) [(cons bs _) (map car bs)] [_ '()])) (walk-collect pair? ss)))))) (fail))
              (define ss* (car (or (reckoned k ss (plus v (product (minus i from) by))) (fail))))
              (define end (match test [`(= ,(== i) ,n) n] [_ #f]))
              (set! v (and end (place? end never) (plus v (product (minus end from) by))))
              (list `(do ((,i ,from (+ ,i 1))) (,test ,@rs) ,@ss*))]
             [_ (fail)]))))
      (cons new v)))
  (let walk ([e f])
    (match (parts-by walk e)
      [`(let ,(? list? bs) ,es ...)
       (define closed (in-closures es))
       (define-values (left new)
         (for/fold ([left '()] [es es]) ([b bs])
           (match-define (list k v) b)
           (define without
             (and (memq k (assigned-names es)) (place? v never) (not (memq k closed)) (sexp-has? (indices es) (list k))
                  (reckoned k es v)))
           (if without (values left (car without)) (values (append left (list b)) es))))
       (let-of left new)]
      [new new])))

;; ---- spellings ----

;; F with other spellings where one name would stand for two variables: of a variable that is bound where
;; one of the same name can be seen, and, in a loop, of two loops of which one goes over other numbers, or of
;; a loop and a variable that is none.  A variable that may be no number does not share its name with any other,
;; nor with the index of a loop: what happens out of sight is asked by the name (out-of-sight.scm).
;;[ja] 同じ綴りが 2 つの変数を指すところの綴りを変える: 同じ名前の変数が見えている場所で束縛される変数と、1 つのループの中の、
;;[ja] 範囲の違うループの添字どうし、ループの添字とそうでない変数。範囲の同じ並んだループの添字は、同じ綴りのままにする。
;;[ja] 数だと言い切れない変数は、ほかの変数ともループの添字とも名前を分ける(見えないところで変わるかどうかは、名前ごとに調べるため)。
(define (spelled-apart f)
  (define used (list->mutable-seteq (map scope-spelling (flatten-symbols f))))
  (define globals (list->seteq (filter (lambda (x) (not (scope-local? x))) (flatten-symbols f))))
  (define new (make-hasheq))		; the variable -> its symbol with another spelling
  (define (now x) (scope-spelling (hash-ref new x x)))
  ;; what the variable X of the form E goes over, in which X itself is called i
  (define (range-of x e)
    (match (with-names (lambda (y) (and (eq? y x) 'i)) (if (loop? e) (list* (car e) (cadr e) (take (cddr e) (if (eq? (car e) 'do) 1 0))) '()))
      [`(do ((,_ ,from ,step)) (,test . ,_) . ,_)
       (list from step (match test [(or `(not (,_ ,a ,b)) `(,_ ,a ,b)) (if (eq? a 'i) b (if (eq? b 'i) a test))] [_ test]))]
      [(or `(,(or 'for/sum 'for*/sum) ((i (in-range ,n))) . ,_) `(,(or 'range-for 'range-sum) (,_ ,n) . ,_)) (list 0 '(+ i 1) n)]
      [_ #f]))
  (define (loop? e) (match e [`(,(or 'do 'range-for 'for/sum 'for*/sum 'range-sum) . ,_) #t] [`(let ,(? symbol?) . ,_) #t] [_ #f]))
  ;; may a variable S that is no loop's be something else than a number, and is the name bound again, or a loop's?
  (define numbers (match (with-names (lambda (x) (and (scope-local? x) (scope-spelling x))) f) [`(define (,_ . ,ps) . ,body) (numbers-in body (flatten ps))]))
  (define ranges			; a name -> what the variables that have it go over
    (for*/fold ([h (hasheq)]) ([e (walk-collect pair? (cddr f))] [b (in-value (binding-form e))] #:when b [x (map car (car b))] #:when (scope-local? x))
      (hash-update h (scope-spelling x) (lambda (l) (cons (range-of x e) l)) '())))
  (define bound (mutable-seteq))	; the names that have been bound so far
  (define (shared? s) (and (not (set-member? numbers s)) (or (set-member? bound s) (ormap values (hash-ref ranges s '())))))
  ;; X, which goes over OVER, is bound where VISIBLE are; IN-LOOP: the variables of the loop around it all so
  ;; far, spelling -> ((spelling now, what it goes over, variables) ..), or #f
  (define (bind! x over visible in-loop)
    (define s (scope-spelling x))
    (define (seen? y) (or (set-member? globals y) (ormap (lambda (v) (eq? (now v) y)) visible)))
    (define groups (if in-loop (hash-ref in-loop s '()) '()))
    (define apart? (and (not over) (shared? s)))
    (define mine (and (not apart?) (findf (lambda (g) (and (equal? (cadr g) over) (not (seen? (car g))))) groups)))
    (define y
      (cond [mine (car mine)]
            [(and (null? groups) (not (seen? s)) (not apart?)) s]
            [else (for*/first ([k (in-naturals 2)] [y (in-value (string->symbol (format "~a_~a" s k)))] #:unless (set-member? used y)) y)]))
    (set-add! used y)
    (set-add! bound s)
    (unless (eq? y s) (hash-set! new x (scope-respell x (symbol->string y))))
    (when in-loop (hash-set! in-loop s (cons (list y over) (remq mine groups)))))
  (match-define `(define (,_ . ,ps) . ,body) f)
  (let walk ([e body] [visible (filter symbol? (flatten ps))] [in-loop #f])
    (match e
      [`(quote ,_) (void)]
      [(app binding-form (cons bs es))
       (define around (or in-loop (and (loop? e) (make-hasheq))))
       (define xs (filter scope-local? (map car bs)))
       (for ([x xs]) (bind! x (range-of x e) visible around))
       (for ([x es]) (walk x (append xs visible) around))]
      [(cons a b) (walk a visible in-loop) (walk b visible in-loop)]
      [_ (void)]))
  (with-names (lambda (x) (hash-ref new x #f)) f))

(module+ test
  (require rackunit)
  ;; the statement E of a function that declares X, R and B, in a program with the functions MORE
  (define (spelled e open more)
    (match (in-one-spelling `((define (f x r b n p m lam) (with-arrays ((x (p n)) (r (n)) (b (p))) ,e)) ,@more) open)
      [`((define ,_ (with-arrays ,_ ,es ...)) . ,_) es]))
  (define-syntax-rule (check-spelled e new ...) (check-equal? (spelled 'e '() '()) '(new ...)))
  (define-syntax-rule (check-stays e ...) (begin (check-equal? (spelled 'e '() '()) '(e)) ...))
  ;; elements: a vector's by vector-ref and vector-set!; a matrix's, and the whole of an array, stay
  (check-spelled (do ((i 0 (+ i 1))) ((= i n)) (array-set! r i (+ (array-ref r i) (array-ref x m i))) (array-dec! r i (array-ref b m)))
                 (do ((i 0 (+ i 1))) ((= i n))
                   (vector-set! r i (+ (vector-ref r i) (array-ref x m i)))
                   (vector-set! r i (- (vector-ref r i) (vector-ref b m)))))
  (check-stays (array-set! r (scale 2.0 r)) (array-inc! x 0 m 1.0))
  ;; loops: with another variable, which is a sum or a place; over a fold; from 1, to another end, downwards
  (check-spelled (range-for (j p) (vector-set! b j (let loop ((i 0) (k (* j n)) (s 0.0)) (if (= i n) s (loop (+ i 1) (+ k 1) (+ s (* (vector-ref x k) (vector-ref r i))))))))
                 (do ((j 0 (+ j 1))) ((= j p))
                   (vector-set! b j (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref x (+ (* j n) i)) (vector-ref r i))))) s))))
  (check-spelled (for/fold ((s 0.0)) ((i (in-range n))) (+ s (vector-ref r i)))
                 (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref r i)))) s))
  (check-spelled (do ((i 1 (+ i 1))) ((> i n)) (vector-set! r (- i 1) 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i 0.0)))
  (check-spelled (do ((i 0 (+ i 1))) ((not (< i n)) i) (vector-set! r i 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i 0.0)) n)
  (check-spelled (let loop ((i (- n 1))) (when (>= i 0) (vector-set! r i (* 2.0 (vector-ref r i))) (loop (- i 1))))
                 (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (* 2.0 (vector-ref r i)))))
  ;; ... over the rows of a matrix, where the order matters, by the index N - 1 - i; from 1 to an end that may be below it
  (check-spelled (do ((j (- p 1) (- j 1))) ((< j 0)) (range-for (i n) (vector-set! r i (- (vector-ref r i) (vector-ref x (+ (* j n) i))))) (vector-set! b j (vector-ref r 0)))
                 (do ((j 0 (+ j 1))) ((= j p))
                   (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (vector-ref x (+ (* (- (- p 1) j) n) i)))))
                   (vector-set! b (- (- p 1) j) (vector-ref r 0))))
  (check-spelled (do ((j (- p 1) (- j 1))) ((< j 0)) (array-dec! r (scale (vector-ref r 0) (row x j))))
                 (do ((j 0 (+ j 1))) ((= j p)) (array-dec! r (scale (vector-ref r 0) (row x (- (- p 1) j))))))
  (check-spelled (do ((j 1 (+ j 1))) ((= j p) j) (range-for (i n) (vector-set! r i (- (vector-ref r i) (vector-ref x (+ (* j n) i))))))
                 (do ((j 0 (+ j 1))) ((= j (- p 1))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (vector-ref x (+ (* (+ j 1) n) i))))))
                 p)
  ;; ... not where the order matters, nor where the end may be below 0, or is a call whose value is asked for again
  (check-stays (do ((i (- n 1) (- i 1))) ((= i 0)) (vector-set! r i (vector-ref r (- i 1))))
               (do ((j (- p 1) (- j 1))) ((< j 0)) (vector-set! b j (vector-ref b (+ j 1))))
               (do ((j 1 (+ j 1))) ((= j m)) (vector-set! b j (vector-ref b (- j 1))))
               (do ((i 0 (+ i 1))) ((>= i m)) (vector-set! r i 0.0))
               (do ((i 0 (+ i 1))) ((= i (read)) i) (vector-set! r i 0.0)))
  ;; names: of an array, of the place where a row starts, of an element; a place that is moved on
  (check-spelled (let ((v r)) (range-for (j p) (let ((start (* j n)) (d (vector-ref b j))) (range-for (i n) (let ((e (vector-ref v i)) (k (+ start i))) (vector-set! v i (- e (* d (vector-ref x k)))))))))
                 (do ((j 0 (+ j 1))) ((= j p))
                   (let ((d (vector-ref b j))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! r i (- (vector-ref r i) (* d (vector-ref x (+ (* j n) i)))))))))
  (check-spelled (let ((k 0)) (range-for (j p) (range-for (i n) (vector-set! x k 0.0) (set! k (+ k 1)))))
                 (do ((j 0 (+ j 1))) ((= j p)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! x (+ (* j n) i) 0.0))))
  ;; ... that stay: one not moved on in every round, or as the value of something else; an element that changes before it is
  ;; asked for; an array with another value later
  (check-stays (let ((k 0)) (do ((i 0 (+ i 1))) ((= i n)) (if (> (vector-ref r i) 0.0) (begin (vector-set! r k (vector-ref r i)) (set! k (+ k 1))))) k)
               (let ((k 0)) (do ((i 0 (+ i 1))) ((= i n)) (let ((d (begin (set! k (+ k 1)) 1.0))) (display d) (vector-set! x k d))))
               (do ((i 0 (+ i 1))) ((= i n)) (let ((e (vector-ref r 0))) (vector-set! r i 0.0) (vector-set! r 1 e)))
               (let ((v r)) (set! r b) (vector-set! v 0 1.0)))
  ;; calls: an argument in the place of the parameter; one that is no name; a parameter that is assigned
  (define-syntax-rule (check-calls (def ...) (e new ...) ...)
    (let ([more '(def ...)]) (check-equal? (spelled 'e '(f) more) '(new ...)) ...))
  (check-calls ((define (dot x r j n) (let ((s 0.0)) (range-for (i n) (set! s (+ s (* (vector-ref x (+ (* j n) i)) (vector-ref r i))))) s))
                (define (clear! v k) (do () ((= k 0)) (set! k (- k 1)) (vector-set! v k 0.0)))
                (define (again v k) (if (= k 0) 0 (again v (- k 1))))
                (define (soft z t) (if (> z t) (- z t) 0.0))
                (define top 0)
                (define (next!) (set! top (+ top 1)) 1.0))
               ((vector-set! b 0 (dot x r m n))
                (vector-set! b 0 (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref x (+ (* m n) i)) (vector-ref r i))))) s)))
               ((set! lam (dot x r (+ m 1) n))
                (set! lam (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (* (vector-ref x (+ (* (+ m 1) n) i)) (vector-ref r i))))) s)))
               ((clear! r n) (let ((k n)) (do () ((= k 0)) (set! k (- k 1)) (vector-set! r k 0.0))))
               ;; it comes to itself; no array is given
               ((again r 3) (again r 3))
               ((soft lam 1.0) (soft lam 1.0))
               ;; a place that another function moves
               ((let ((k (* 2 top))) (vector-set! r 0 (next!)) (vector-set! r k 0.0)) (let ((k (* 2 top))) (vector-set! r 0 (next!)) (vector-set! r k 0.0))))
  ;; spellings: two ends in one loop
  (check-spelled (range-for (j p) (range-for (i j) (vector-set! b i 0.0)) (range-for (i n) (vector-set! r i 0.0)) (range-for (i n) (vector-set! r i 1.0)))
                 (do ((j 0 (+ j 1))) ((= j p))
                   (do ((i 0 (+ i 1))) ((= i j)) (vector-set! b i 0.0))
                   (do ((i_2 0 (+ i_2 1))) ((= i_2 n)) (vector-set! r i_2 0.0))
                   (do ((i_2 0 (+ i_2 1))) ((= i_2 n)) (vector-set! r i_2 1.0))))
  ;; ... and a name that is bound twice, to what may be no number
  (check-spelled (begin (range-for (i n) (let ((k (g i))) (vector-set! b 0 k))) (range-for (k p) (vector-set! b k 0.0)))
                 (begin (do ((i 0 (+ i 1))) ((= i n)) (let ((k_2 (g i))) (vector-set! b 0 k_2))) (do ((k 0 (+ k 1))) ((= k p)) (vector-set! b k 0.0))))
  (check-spelled (begin (let ((d (g 1))) (vector-set! b 0 d)) (let ((d (g 2)) (e (g 3))) (vector-set! b 1 d) (vector-set! b 2 e)) (let ((k 2)) (set! k 3) (vector-set! b k 0.0)) (let ((k 3)) (set! k 4) (vector-set! b k 0.0)))
                 (begin (let ((d (g 1))) (vector-set! b 0 d))
                        (let ((d_2 (g 2)) (e (g 3))) (vector-set! b 1 d_2) (vector-set! b 2 e))
                        (let ((k 2)) (set! k 3) (vector-set! b k 0.0))
                        (let ((k 3)) (set! k 4) (vector-set! b k 0.0))))
  ;; a function that declares no shape is nobody's business
  (check-equal? (in-one-spelling '((define (g v n) (range-for (i n) (vector-set! v i 0.0))))) '((define (g v n) (range-for (i n) (vector-set! v i 0.0))))))
