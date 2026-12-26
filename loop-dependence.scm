#lang racket
;;;; May the iterations of a loop run in any order?
;;;;
;;;; The dependence test behind the parallel back ends: under -P omp, gpu
;;;; and acc a do loop it accepts gets a directive (parallel-pragma in
;;;; scm2cpp-match.scm), under --cuda it becomes a kernel.  The test
;;;; needs no types: it reads the text of the loop, and the tables of
;;;; write-analysis.scm for what the rest of the program does.
;;;;
;;;; Which loop is annotated is decided here rather than by taking the
;;;; outermost one, which is a guess and not an analysis: on a coordinate
;;;; descent the outermost loop is the sweep, whose iterations read what
;;;; the one before wrote, and annotating it produces a data race -- wrong
;;;; answers that differ from run to run, with no diagnostic.  The test is
;;;; conservative in one direction only.  A loop is accepted only when
;;;; every write it makes provably lands somewhere no other iteration of
;;;; that loop touches; anything the analysis does not understand counts
;;;; as a dependence.  So a loop that could have been parallel may be left
;;;; alone, but an unsafe one is not annotated.
;;;;
;;;; Whether an accepted loop is worth the threads is the back ends'
;;;; decision; loop-trip-count and inner-work give them its size.
;;[ja] ループの各反復を任意の順で実行できるか。並列化の各方式が使う依存判定。
;;[ja] 型は要らない。ループの文面と、プログラムの残りについての write-analysis.scm の
;;[ja] 表だけを見る。分からないものはすべて依存と数えるので、並列にできるループを
;;[ja] 見逃すことはあっても、危ないループを通すことはない。

(require (only-in "rewrite-cxx.scm" vref-root vref-depth sexp-has? flatten-symbols))
(require (only-in "custom-binding.scm" binding-op?))
(require "write-analysis.scm")

(provide loop-independent? scalars-written loop-trip-count inner-work)

;; the names a let or do binds: BS its list of bindings
(define (names-bound bs) (filter-map (lambda (b) (and (pair? b) (car b))) bs))

;;;; ---------------- what the loop reads and writes ----------------

;; Every (vector-set! V IDX _) and (set! X _) in E, as (vec V IDX) and
;; (scalar X FORM), with the scalars that are bound inside E left out:
;; those are private to one iteration.
;;[ja] 式 e 内の vector-set! と set! による書き込みを列挙して返す。
;;[ja] 各要素は (vec V IDX) か (scalar X 文) の形。e の内側で束縛された
;;[ja] スカラーは反復ごとに私有なので local に積んで除外する。
(define (loop-writes e [local '()])
  (match e
    [`(vector-set! ,v ,idx ,val)
     (append (list (list 'vec v idx)) (loop-writes val local))]
    [`(set! ,(? symbol? x) ,val)
     (append (if (memq x local) '() (list (list 'scalar x e)))
             (loop-writes val local))]
    [`(let ,(? list? bs) ,body ...)
     (let ([local* (append (names-bound bs) local)])
       (append (append-map (lambda (b) (if (pair? b) (loop-writes (cadr b) local) '())) bs)
               (append-map (lambda (x) (loop-writes x local*)) body)))]
    [`(do ,(? list? bs) ,pred ,body ...)
     (let ([local* (append (names-bound bs) local)])
       (append-map (lambda (x) (loop-writes x local*)) body))]
    [(? list?) (append-map (lambda (x) (loop-writes x local)) e)]
    [_ '()]))

(define (scalars-in writes)
  (remove-duplicates (map cadr (filter (lambda (w) (eq? (car w) 'scalar)) writes))))
;; The scalars written in E that E does not bind.
;;[ja] e の中で書き込まれる、e が束縛していないスカラー。
(define (scalars-written e) (scalars-in (loop-writes e)))

;; Every (vector-ref V IDX) in E, as (V IDX).  An element of a row,
;; (vector-ref (vector-ref m j) i), is one read: its row is not listed on
;; its own, only the row's index is searched.
;;[ja] 式 e 内の vector-ref をすべて (V IDX) の組として列挙して返す。
(define (loop-reads e)
  (define (row-reads v)
    (match v [`(vector-ref ,w ,idx) (append (row-reads w) (loop-reads idx))] [_ '()]))
  (match e
    [`(vector-ref ,v ,idx) (cons (list v idx) (append (row-reads v) (loop-reads idx)))]
    [`(vector-set! ,v ,idx ,x) (append (row-reads v) (loop-reads idx) (loop-reads x))]
    [(? list?) (append-map loop-reads e)]
    [_ '()]))

;; What the names bound inside E range over, as (NAME KIND EXPR): the
;; counter of a loop that runs through 0 .. END-1, whole or in part, up or
;; down, is (J below END); a name a let gives E is (K is E).  A name that
;; is neither, or assigned as well, is (X any #f).  Used to recognise a
;; row-major index.
;;[ja] 式 e の中で束縛される名前が取る値を (名前 種類 式) で集める。0〜END-1 を動く
;;[ja] ループ変数は (j below END)、let の名前は (k is 式)、分からないものは (x any #f)。
;;[ja] 行優先の添字 i*S+j で、j が行 i の中に収まるかの判定に使う。
(define (inner-names e)
  (define (from-zero? s) (not (and (real? s) (negative? s))))
  (define (counter j start step test)
    (match (list step test)
      [`((+ ,(== j) ,(? exact-positive-integer?)) (,(or '= '>=) ,(== j) ,end)) #:when (from-zero? start) `(,j below ,end)]
      [`(,(or `(- ,(== j) 1) `(+ ,(== j) -1)) ,(or `(< ,(== j) 0) `(= ,(== j) -1)))
       (match start [`(- ,end 1) `(,j below ,end)] [_ `(,j any #f)])]
      [_ `(,j any #f)]))
  (match e
    [`(do ,(? list? bs) ,test ,body ...)
     (append (for/list ([b bs] #:when (pair? b))
               (match b [`(,j ,start ,step) (counter j start step (car test))] [_ `(,(car b) any #f)]))
             (append-map inner-names (append (map cdr (filter pair? bs)) test body)))]
    [`(let ,(? list? bs) ,body ...)
     (append (for/list ([b bs] #:when (pair? b)) `(,(car b) is ,(cadr b)))
             (append-map inner-names (append (map cdr (filter pair? bs)) body)))]
    [`(set! ,(? symbol? x) ,v) (cons `(,x any #f) (inner-names v))]
    [(? list?) (append-map inner-names e)]
    [_ '()]))

;; The names bound or assigned inside E, a local function's parameters and
;; a named let's variables too: not the same in every iteration.
;;[ja] e の中で束縛または代入される名前(局所関数の引数、名前付き let の変数も)。
;;[ja] 反復ごとに値が変わりうる。
(define (varying-names e)
  (match e
    [`(,(or 'let 'let* 'letrec 'letrec* 'do) ,(? list? bs) ,rest ...)
     (append (names-bound bs) (append-map varying-names bs) (append-map varying-names rest))]
    [`(let ,(? symbol? f) ,(? list? bs) ,rest ...)
     (cons f (varying-names `(let ,bs . ,rest)))]
    [`(,(or 'lambda 'let-values 'let*-values 'define) ,bound ,rest ...)
     (append (flatten-symbols bound) (append-map varying-names rest))]
    [`(set! ,(? symbol? x) ,v) (cons x (varying-names v))]
    [(? list?) (append-map varying-names e)]
    [_ '()]))

;;;; ---------------- one element per iteration ----------------

;; Does IDX name a different element for every value of VAR?  Two shapes
;; are recognised: the variable itself, alone or plus an offset that does
;; not mention it, and the row-major (+ (* VAR S) REST) where REST does
;; not mention VAR and S is the extent an inner loop runs to (BOUNDS) --
;; which is what makes the rows disjoint.
;;[ja] 添字式 idx がループ変数 var の値ごとに別々の要素を指すかを返す。
;;[ja] 認めるのは var そのもの(var を含まない項を足してもよい)と、行優先の
;;[ja] (+ (* var S) rest) で S が内側ループの上限 bounds に含まれ rest に var が
;;[ja] 出ない形だけ。
(define (index-injective? idx var bounds)
  (define (free? e) (not (sexp-has? e (list var))))
  (match idx
    [(? symbol? s) (eq? s var)]
    [`(+ (* ,a ,b) ,rest)
     #:when (and (free? rest)
                 (or (and (eq? a var) (member b bounds))
                     (and (eq? b var) (member a bounds))))
     #t]
    [`(+ ,off ,(? symbol? s)) #:when (and (eq? s var) (free? off)) #t]
    [`(+ ,(? symbol? s) ,off) #:when (and (eq? s var) (free? off)) #t]
    [_ #f]))

;; IDX as a place in the row of VAR, (+ (* VAR STRIDE) REST): the stride
;; and the rest, or #f.
(define (row-major idx var)
  (match idx
    [`(+ (* ,(== var) ,s) ,rest) (cons s rest)]
    [`(+ (* ,s ,(== var)) ,rest) (cons s rest)]
    [_ #f]))

;; Can two writes into one vector, each landing on its own element per
;; iteration, stay apart across iterations?  Yes when the index is the
;; same, when the two are VAR and (+ VAR BOUND), and when both stay in the
;; iteration's own row of one stride, shifted alike: (WINDOW REST STRIDE)
;; is by how much a write's row is shifted, or `one' for a single place,
;; which is taken for one of the row itself (a column of the matrix).
;;[ja] 1 つのベクタへの 2 つの書き込みが、反復をまたいで同じ要素に当たらないか。
(define (writes-apart? i1 i2 var bound window)
  (define (up? i)
    (and bound (or (equal? i `(+ ,var ,bound)) (equal? i `(+ ,bound ,var)))))
  (or (equal? i1 i2)
      (and (eq? i1 var) (up? i2))
      (and (eq? i2 var) (up? i1))
      (match (list (row-major i1 var) (row-major i2 var))
        [`((,s . ,r1) (,s . ,r2))
         (let ([w1 (window r1 s)] [w2 (window r2 s)])
           (define (column? a b) (and (eq? a 'one) (memv b '(one 0)) #t))
           (and w1 w2 (or (equal? w1 w2) (column? w1 w2) (column? w2 w1))))]
        [_ #f])))

;;;; ---------------- reductions ----------------

;; Is X used anywhere other than as the accumulator of its own updates?
;; This is what separates a reduction from a scan.  Both write the scalar
;; the same way; the scan also *reads* the running value -- (vector-set! s
;; i acc) -- and so needs the sum of the iterations before it, which a
;; reduction's per-thread partial is not.  Annotating one as the other is
;; silent and wrong: a prefix sum came out as one thread's share.  So is
;; (+ x x), which reads the running value as its increment.
;;[ja] スカラー x が、自分自身を更新する set! 以外の場所で読まれて
;;[ja] いるかを返す。読まれていればスキャンであって縮約ではないので、
;;[ja] reduction 節として扱ってはいけない。
(define (used-outside-updates? x e)
  (cond
    [(and (pair? e) (eq? (car e) 'set!) (pair? (cdr e)) (eq? (cadr e) x))
     (match (caddr e)
       [(or (list _ (== x) increment) (list _ increment (== x)))
        (used-outside-updates? x increment)]
       [other (used-outside-updates? x other)])]
    [(eq? e x) #t]
    [(pair? e) (or (used-outside-updates? x (car e))
                   (used-outside-updates? x (cdr e)))]
    [else #f]))

;; A scalar written only as (set! X (+ X E)), and never read apart from
;; that, is a sum reduction, and the directive can carry it instead of the
;; loop being rejected for it; a product likewise.
;;[ja] 書き込み一覧 writes の中でスカラー x への更新がすべて
;;[ja] (set! x (+ x E)) か (set! x (* x E)) の形で揃っていれば、
;;[ja] その演算子記号 + か * を返す。揃わなければ #f。
(define (reduction-op writes x)
  (let ([ws (filter (lambda (w) (and (eq? (car w) 'scalar) (eq? (cadr w) x))) writes)])
    (and (pair? ws)
         (let ([ops (map (lambda (w)
                           (match (caddr w)
                             [`(set! ,_ (+ ,a ,_)) (and (eq? a x) '+)]
                             [`(set! ,_ (+ ,_ ,a)) (and (eq? a x) '+)]
                             [`(set! ,_ (* ,a ,_)) (and (eq? a x) '*)]
                             [`(set! ,_ (* ,_ ,a)) (and (eq? a x) '*)]
                             [_ #f]))
                         ws)])
           (and (andmap (lambda (o) (eq? o (car ops))) ops) (car ops))))))

;;;; ---------------- effects the loop's own reads and writes do not show ----------------

;; Effects whose order is part of the answer even though no memory is
;; shared.  Writing to a stream is the case here: a loop that prints one
;; line per iteration produces its lines interleaved when the iterations
;; run at once, which is wrong however sound the data dependences are.
;;[ja] 式 e が display や newline などの出力を含むかを返す。
;;[ja] 出力の順序は答えの一部なので、含むループは並列化しない。
(define (does-io? e)
  (cond
    [(and (pair? e) (memq (car e) '(display write newline write-string print))) #t]
    [(pair? e) (or (does-io? (car e)) (does-io? (cdr e)))]
    [else #f]))

;; A call to a function that writes through a parameter can reach memory
;; this analysis never sees, so a loop containing one is left alone.  The
;; mutation summary already records which parameters each function writes;
;; a name absent from it is a primitive, which writes nothing.
;;[ja] 式 e が、仮引数を通して書き込む翻訳済み関数の呼び出しを含むか
;;[ja] を返す。この解析の目に見えないメモリへ届きうるので、含む
;;[ja] ループは並列化の対象から外す。
(define (calls-mutating-function? e)
  (cond
    [(and (pair? e) (symbol? (car e))
          (pair? (hash-ref mutation-summary (car e) '()))) #t]
    [(pair? e) (or (calls-mutating-function? (car e))
                   (calls-mutating-function? (cdr e)))]
    [else #f]))

;; The names of the function FN that may be the vector X, X included, as
;; written.  FN is #f outside every function, in the value of a definition.
;;[ja] 関数 fn の中で、ベクタ x と同じものかもしれない名前(x 自身を含む)。
(define (vector-class fn x)
  (let ([pairs (hash-ref same-vector (or fn 'main) '())])
    (let grow ([seen (row-roots x fn)])
      (let ([more (filter-map (lambda (p)
                                (cond [(and (memq (car p) seen) (not (memq (cdr p) seen))) (cdr p)]
                                      [(and (memq (cdr p) seen) (not (memq (car p) seen))) (car p)]
                                      [else #f]))
                              pairs)])
        (if (null? more) seen (grow (remove-duplicates (append more seen))))))))

;; Does E reach the vectors WRITTEN (names as written) other than by an
;; element read or write in its own text -- by handing one whole to a
;; call, through a function that reads it as a global -- or call what
;; may write memory this test does not see?  A head that is neither a
;; primitive nor a function of the program is a closure: it may do
;; anything.
;;[ja] 式 e が、書き込み先のベクタに要素の読み書き以外の形で触れるか
;;[ja] (まるごと関数に渡す、大域変数として読む関数を呼ぶ)、または大域変数を
;;[ja] 書く関数や中身の分からないクロージャを呼ぶかを返す。
(define (hidden-access? e written)
  (define (hit? x) (and (symbol? x) (memq (alias-name x) written) #t))
  (let walk ([e e] [local '()])
    (define (all es [l local]) (ormap (lambda (x) (walk x l)) es))
    (define (values-of bs) (append-map (lambda (b) (if (pair? b) (cdr b) '())) bs))
    (match e
      [(? symbol?) (hit? e)]
      [(? (lambda (x) (not (pair? x)))) #f]
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'vector-length 'vector-set!) ,(? symbol?) ,rest ...) (all rest)]
      [`(,(or 'let 'let* 'letrec) ,(? list? bs) ,body ...)
       (or (all (values-of bs))
           (all body (append (names-bound bs) local)))]
      ;; a named let calls itself, and is walked like a loop
      [`(let ,(? symbol? f) ,(? list? bs) ,body ...)
       (or (all (values-of bs))
           (all body (cons (cons 'loop f) (append (names-bound bs) local))))]
      [`(,(or 'let 'lambda 'delay 'make-promise) ,_ ...) #t]
      [`(do ,(? list? bs) ,pred ,body ...)
       (let ([l (append (names-bound bs) local)])
         (or (all (values-of bs) l) (all pred l) (all body l)))]
      [`(cond ,clauses ...) (ormap all clauses)]
      [`(set! ,_ ,v) (walk v local)]
      [`(,(or 'vector-fill! 'vector-copy) ,(? symbol? x) ,rest ...)
       (or (not (memq x local)) (all rest))]
      [`(,(? symbol? h) ,args ...)
       (or (all args)
           (cond [(hash-has-key? mutation-summary (alias-name h))
                  (or (pair? (hash-ref fn-globals-written (alias-name h) '()))
                      (ormap (lambda (g) (memq g written))
                             (hash-ref fn-globals-read (alias-name h) '())))]
                 [(member (cons 'loop h) local) #f]
                 [(memq h loop-safe-heads) #f]
                 [(memq h non-mutating-heads) #f]
                 [(binding-op? h) #f]
                 [else #t]))]
      [(? list?) (all e)]
      [_ #t])))
;; heads that write nothing the loop does not show, beside non-mutating-heads
(define loop-safe-heads
  '(vector vector-set! round truncate ceiling gcd lcm integer? modulo else
    bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift))

;;;; ---------------- the test ----------------

;; The expression B when a loop with these bindings and this end test runs
;; its variable from 0 up to B by ones, else #f.
;;[ja] ループが変数を 0 から B まで 1 ずつ進めるとき、その式 B。それ以外は #f。
(define (loop-bound bindings pred)
  (match (list bindings pred)
    [(list (list* (list v 0 `(+ ,v2 1)) _) (cons `(,(or '= '>=) ,v3 ,b) _))
     (and (eq? v v2) (eq? v v3) b)]
    [_ #f]))

;; Can the loop (do BINDINGS PRED . BODY) of one variable, in the
;; function FN (its name as written), run its iterations in any order?
;; Returns #f, or the reductions the loop needs, (X . OP) with OP + or *,
;; possibly none.
;;[ja] 関数 fn(書かれたとおりの名前)の中の、変数が 1 つのループの各反復を任意の順で
;;[ja] 実行できるか。入出力や不明な書き込みがなく、ループが自分の終わりを動かさず、書く
;;[ja] 要素が反復ごとに単射で、書いた配列を別の添字で読まず、反復をまたぐスカラーが縮約に
;;[ja] 限られるとき、必要な縮約 (X . 演算子) のリスト(空もある)を返す。だめなら #f。
(define (loop-independent? fn bindings pred body)
  (define var (caar bindings))
  (define test (car pred))
  (define e `(begin ,@body))
  (define varying (varying-names e))
  (define (varies? t) (sexp-has? t varying))
  ;; one value for the whole loop: strides and extents must be
  (define (steady? t) (not (sexp-has? t (cons var varying))))
  ;; the loop's own bound tells (+ (* j BOUND) VAR) apart for every j,
  ;; and VAR from (+ VAR BOUND); an inner loop's, (+ (* VAR BOUND) j)
  (define bound (let ([b (loop-bound bindings pred)]) (and b (steady? b) b)))
  (define names (inner-names e))
  (define bounds (filter-map (lambda (n) (match n [`(,_ below ,b) (and (steady? b) b)] [_ #f])) names))
  (define writes (loop-writes e))
  (define vec-writes (filter (lambda (w) (eq? (car w) 'vec)) writes))
  (define reductions
    (map (lambda (x) (cons x (and (not (used-outside-updates? x e)) (reduction-op writes x))))
         (scalars-in writes)))
  (define (root-name v) (alias-name (vref-root v)))
  (define (class-of w) (vector-class fn (cadr w)))
  (define (every-write ok?) (andmap ok? vec-writes))
  (define written (remove-duplicates (append-map class-of vec-writes)))

  ;; The iterations are counted before the first one runs, so the loop
  ;; must not move its own end: the test reads nothing the body writes.
  (define (end-stays?)
    (and (steady? (remq* (list var) (flatten-symbols test)))
         (not (hidden-access? test written))
         (andmap (lambda (r) (not (memq (root-name (car r)) written))) (loop-reads test))))

  ;; Where (+ (* VAR STRIDE) T) lies: `one' for one value of T for the
  ;; whole loop, the same place of every row; 0 for a place in VAR's row; C
  ;; for a place in it plus C, all rows shifted alike; or #f.  A counter
  ;; must end at the stride, or at VAR where the stride is VAR's own end (a
  ;; triangle).  (* 2 j) may leave the row, and an index read from an array
  ;; or handed back by a function may be anything.
  (define (window t stride)
    (define (ends-there? end)
      (or (equal? end stride)
          (and (equal? stride bound) (member end (list var `(+ ,var 1))) #t)))
    (define (every-range x ok?)
      (let ([ranges (filter (lambda (n) (eq? (car n) x)) names)])
        (and (pair? ranges) (andmap ok? ranges))))
    (define (place? t)
      (match t
        [(? symbol? x) (every-range x (match-lambda [`(,_ below ,end) (ends-there? end)]
                                                    [`(,_ is ,v) (or (steady? v) (place? v))]
                                                    [_ #f]))]
        [`(modulo ,_ ,b) (equal? b stride)]
        ;; a remainder is below zero where its operand is
        [`(remainder ,(? symbol? x) ,b) (and (equal? b stride) (every-range x (lambda (n) (eq? (cadr n) 'below))))]
        [_ #f]))
    (cond [(not (varies? t)) 'one]
          [(place? t) 0]
          [else (match t
                  [`(+ ,c ,p) (cond [(and (steady? c) (place? p)) c]
                                    [(and (steady? p) (place? c)) p]
                                    [else #f])]
                  [_ #f])]))
  ;; OFF in (+ OFF VAR) must be one value for the whole loop: with an
  ;; inner loop's counter there, (+ i j) is one element for several i.
  (define (one-offset? w)
    (match (caddr w)
      [`(+ (* ,a ,b) ,rest)
       #:when (or (and (eq? a var) (member b bounds))
                  (and (eq? b var) (member a bounds)))
       (window rest (if (eq? a var) b a))]
      ;; a term that varies must be a multiple of BOUND
      [`(+ ,a ,b)
       (let term ([t (if (eq? b var) a b)])
         (or (not (varies? t))
             (match t
               [`(+ ,x ,y) (and (term x) (term y))]
               [`(* ,x ,y) (and bound (or (equal? x bound) (equal? y bound)))]
               [_ #f])))]
      [_ #t]))
  ;; Two writes into one vector must not meet.
  (define (apart-from-others? w1)
    (let ([c (class-of w1)])
      (every-write (lambda (w2)
                     (or (eq? w1 w2)
                         (not (memq (root-name (cadr w2)) c))
                         (writes-apart? (caddr w1) (caddr w2) var bound window))))))
  ;; A row bound by a let is its array's row (row-alias-root): a write
  ;; through it, or a write to an array whose rows the loop reads through
  ;; one, is a write this test cannot place.
  (define (rows-by-name-untouched?)
    (let ([aliases (filter (lambda (x) (pair? (row-arrays x fn)))
                           (remove-duplicates (map alias-name (flatten-symbols e))))])
      (or (null? aliases)
          (let ([roots (append-map (lambda (x) (row-roots x fn)) aliases)])
            (every-write (lambda (w)
                           (not (or (memq (root-name (cadr w)) aliases)
                                    (ormap (lambda (r) (memq r roots)) (row-roots (cadr w) fn))))))))))
  ;; An array the loop writes must not be read at some other index, which
  ;; would be another iteration's element.
  (define (reads-own-element? r)
    (match-define (list v idx) r)
    (define (other-vector? w)
      (define u (cadr w))
      (and (not (eq? u v))
           ;; two rows of one array may be one row
           (not (and (or (pair? v) (pair? u)) (eq? (vref-root v) (vref-root u))))
           (not (memq (root-name v) (remq (root-name u) (class-of w))))))
    ;; the last index tells the iterations apart, whichever row it is in
    (define (same-element? w)
      (define u (cadr w))
      (and (eq? (vref-root v) (vref-root u)) (= (vref-depth v) (vref-depth u)) (equal? (caddr w) idx)))
    (every-write (lambda (w) (or (other-vector? w) (same-element? w)))))

  (and (not (does-io? (cons test e)))
       (not (calls-mutating-function? (cons test e)))
       (not (hidden-access? e written))
       (end-stays?)
       (every-write one-offset?)
       (every-write apart-from-others?)
       (rows-by-name-untouched?)
       ;; Every element written must belong to this iteration alone.
       (every-write (lambda (w) (index-injective? (caddr w) var bounds)))
       (andmap reads-own-element? (loop-reads e))
       ;; A scalar carried across iterations is a dependence unless it is a
       ;; reduction the directive can express.
       (andmap cdr reductions)
       reductions))

;;;; ---------------- its size ----------------

;; How many iterations, as written, for the profitability guard.  A loop
;; that does not start at zero counts as bound minus start.
;;[ja] do の束縛 bindings と終了条件 pred から、書かれた通りの反復回数
;;[ja] を表す式を返す。1 変数を 1 ずつ増やし = で止める形だけ認め、
;;[ja] それ以外は #f。並列化の採算判定に使う。
(define (loop-trip-count bindings pred)
  (define (from start bound)
    (if (equal? start 0) bound `(- ,bound ,start)))
  (match (list bindings (car pred))
    [(list (list (list v start `(+ ,v2 1))) `(,(or '= '>=) ,v3 ,bound))
     (and (eq? v v2) (eq? v v3) (from start bound))]
    ;; (> k l): the last iteration is k = l
    [(list (list (list v start `(+ ,v2 1))) `(> ,v3 ,bound))
     (and (eq? v v2) (eq? v v3) (from start `(+ ,bound 1)))]
    [_ #f]))

;; The work of one iteration, for the same guard: the trip count of a
;; counted loop directly in the body, when that count can be evaluated
;; before the loop (it mentions neither VAR nor a name bound inside
;; the body), else 1.  Without it a loop over the rows of a p x p
;; matrix counts as p, not p*p, and stays serial at p = 500.
;;[ja] 1 反復の仕事量の見積り: 本体の直下の計数ループの反復回数(ループの前で
;;[ja] 評価できる、つまり var も本体内で束縛された名前も含まないとき)、なければ 1。
(define (inner-work var body)
  (define (binders e)
    (match e
      [`(,(or 'let 'do) ,(? list? bs) ,rest ...)
       (append (names-bound bs) (append-map binders rest))]
      [(? list?) (append-map binders e)]
      [_ '()]))
  (define (first-loop e)
    (match e
      [`(do ,(? list? bs) ,(? pair? pred) ,_ ...) (loop-trip-count bs pred)]
      [`(let ,(? list? _) ,rest ...) (ormap first-loop rest)]
      [`(begin ,rest ...) (ormap first-loop rest)]
      [_ #f]))
  (let ([w (ormap first-loop body)])
    (if (and w (not (sexp-has? w (cons var (binders body))))) w 1)))

(module+ test
  (require rackunit)
  ;; the first do loop of F in PROG, asked about
  (define (verdict prog f)
    (compute-param-liveness! prog)
    (define (first-do e)
      (match e
        [`(do ,_ ...) e]
        [(cons a b) (or (first-do a) (first-do b))]
        [_ #f]))
    (match (first-do (hash-ref top-function-forms f))
      [`(do ,(and bs `((,i . ,_) . ,_)) ,pred ,body ...)
       (loop-independent? f bs pred body)]))
  ;; the loop over i from 0 up to END with this body, in a program with
  ;; a function that writes its vector, one that does not, and one that
  ;; reads a global vector
  (define (over-i-to end . body)
    (verdict `(begin
                (define tab (make-vector 9 0.0))
                (define (put! v k) (vector-set! v k 1.0))
                (define (get v k) (* 2.0 (vector-ref v k)))
                (define (look k) (vector-ref tab k))
                (define (f x y a n m g)
                  (let ((s 0.0) (p 1.0)) (do ((i 0 (+ i 1))) ((= i ,end)) ,@body))))
             'f))
  (define (over-i . body) (apply over-i-to 'n body))
  (define x_i '(vector-ref x i))
  ;; its own element of y, from any element of x
  (check-equal? (over-i `(vector-set! y i (+ ,x_i (vector-ref x 0)))) '())
  (check-equal? (over-i '(vector-set! y (+ m i) (vector-ref x i))) '())
  ;; one element of y for every iteration, another iteration's element
  (check-false (over-i `(vector-set! y 0 ,x_i)))
  (check-false (over-i '(vector-set! y i (vector-ref y (- i 1)))))
  (check-equal? (over-i `(vector-set! y i (+ (vector-ref y i) ,x_i))) '())
  ;; two writes into one vector: half a vector apart, or not
  (check-equal? (over-i `(vector-set! y i ,x_i) `(vector-set! y (+ i n) ,x_i)) '())
  (check-false (over-i `(vector-set! y i ,x_i) `(vector-set! y (+ i m) ,x_i)))
  ;; a row of a flat matrix; (+ i j) meets (+ i' j'); a column needs the
  ;; stride to be the loop's own bound
  (define (over-j idx)
    (over-i `(do ((j 0 (+ j 1))) ((= j m)) (vector-set! a ,idx 0.0))))
  (check-equal? (over-j '(+ (* i m) j)) '())
  (check-false (over-j '(+ i j)))
  (check-equal? (over-j '(+ (* j n) i)) '())
  (check-false (over-j '(+ (* j m) i)))
  ;; ... which must stay in its row: a counter that ends elsewhere, though
  ;; another loop runs to the stride, or that is shifted
  (define (in-row end place)
    (over-i `(do ((j 0 (+ j 1))) ((= j ,end)) (vector-set! a (+ (* i m) ,place) 0.0))
            '(do ((k 0 (+ k 1))) ((= k m)) (vector-set! x (+ (* i m) k) 0.0))))
  (check-equal? (in-row 'm 'j) '())
  (check-equal? (in-row 'g '(remainder j m)) '())
  (check-false (in-row 'g 'j))
  ;; all rows shifted alike, or two writes shifted by different amounts
  (check-equal? (in-row 'm '(+ j 1)) '())
  (check-false (over-i '(do ((j 0 (+ j 1))) ((= j m))
                          (vector-set! a (+ (* i m) (+ j 1)) 0.0) (vector-set! a (+ (* i m) j) 1.0))))
  (check-false (over-i '(vector-set! a (+ (* i m) 0) 0.0)
                       '(do ((j 0 (+ j 1))) ((= j m)) (vector-set! a (+ (* i m) (+ j 1)) 1.0))))
  (check-equal? (over-i '(vector-set! a (+ (* i m) g) 0.0)
                        '(do ((j 0 (+ j 1))) ((= j m)) (vector-set! a (+ (* i m) j) 1.0))) '())
  (check-false (in-row 'm '(* 2 j)))
  (check-false (in-row 'm '(vector-ref y j)))
  (check-false (in-row 'm '(look j)))
  (check-equal? (in-row 'g '(modulo (- j n) m)) '())
  (check-false (in-row 'g '(remainder (- j n) m)))
  ;; the counter may run down, or by twos, and may have another name
  (define (beside-row . body)
    (apply over-i '(do ((k 0 (+ k 1))) ((= k m)) (vector-set! x (+ (* i m) k) 0.0)) body))
  (define (down from) `(do ((j ,from (- j 1))) ((< j 0)) (vector-set! a (+ (* i m) j) 0.0)))
  (define (by-twos end) `(do ((j 0 (+ j 2))) ((>= j ,end)) (vector-set! a (+ (* i m) j) 0.0)))
  (define (named v) `(do ((j 0 (+ j 1))) ((= j m)) (let ((r ,v)) (vector-set! a (+ (* i m) r) 0.0))))
  (for ([body (list (down '(- m 1)) (by-twos 'm) (named 'j))])
    (check-equal? (beside-row body) '()))
  (for ([body (list (down 'm) (by-twos 'g) (named '(* 2 j)) (named '(look j)) (named '(- n i)))])
    (check-false (beside-row body)))
  ;; the parameter of a local function, of a loop that is no tail call
  ;; two vectors that take turns are two, but either may be the one the
  ;; loop also has under its first name; a name of another function's is
  ;; another variable
  (define (turning body)
    (verdict `(begin (define (g x y) (let ((nxt x) (cur y)) (vector-set! nxt 0 (vector-ref cur 1))))
                     (define (f a b n) (let loop ((k 0) (cur a) (nxt b)) (if (< k 9) (begin (do ((i 0 (+ i 1))) ((= i n)) ,body) (loop (+ k 1) nxt cur)) 0)))
                     (define (main) (let ((v (make-vector 9 1.0)) (w (make-vector 9 2.0))) (f v w 8))))
             'f))
  (check-equal? (turning '(vector-set! nxt i (+ (vector-ref cur i) (vector-ref cur (+ i 1))))) '())
  (check-false (turning '(vector-set! nxt i (+ (vector-ref cur i) (vector-ref a (+ i 1))))))
  (check-false (turning '(vector-set! nxt i (vector-ref nxt (+ i 1)))))
  ;; a statement of the top level, and one vector in two parameters there
  (define (at-the-top second)
    (define prog
      `(begin (define g (make-vector 9 1.0)) (define h (make-vector 9 1.0))
              (define (rev! a b n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! a i (vector-ref b (- n i)))))
              (rev! g ,second 8)
              (let ((v g)) (do ((i 0 (+ i 1))) ((= i 8)) (vector-set! v i (vector-ref ,second (- 8 i)))))))
    (list (verdict prog 'rev!) (loop-independent? #f '((i 0 (+ i 1))) '((= i 8)) `((vector-set! v i (vector-ref ,second (- 8 i)))))))
  (check-equal? (at-the-top 'g) '(#f #f))
  (check-equal? (at-the-top 'h) '(() ()))
  (check-false (beside-row '(let ((put (lambda (r) (vector-set! a (+ (* i m) r) 0.0))))
                              (do ((j 0 (+ j 1))) ((= j g)) (put j)))))
  (check-false (beside-row '(let next ((r 0))
                              (if (< r g) (begin (vector-set! a (+ (* i m) r) 0.0) (+ 1 (next (+ r 1)))) 0))))
  (check-false (beside-row '(let ((r 0))
                              (do ((j 0 (+ j 1))) ((= j g))
                                (vector-set! a (+ (* i m) r) 0.0) (set! r (+ r 1))))))
  ;; ... and one stride for every row
  (check-false (over-i `(let ((k (- n i)))
                          (do ((j 0 (+ j 1))) ((= j k)) (vector-set! a (+ (* i k) j) 0.0)))))
  (check-false (over-i `(do ((j 0 (+ j 1))) ((= j (- n i))) (vector-set! a (+ (* i (- n i)) j) 0.0))))
  ;; an end the loop itself moves: an element it writes, a sum it keeps
  (check-equal? (over-i-to '(vector-ref x 0) `(vector-set! y i ,x_i)) '())
  (check-false (over-i-to '(vector-ref y 0) `(vector-set! y i ,x_i)))
  (check-false (over-i-to '(get y 0) `(vector-set! y i ,x_i)))
  (check-false (over-i-to 'm '(set! m (+ m -1))))
  (check-equal? (over-i-to '(vector-length y) `(vector-set! y i ,x_i)) '())
  ;; reductions, and a scan, which reads the running value
  (check-equal? (over-i `(set! s (+ s ,x_i)) `(set! p (* p ,x_i))) '((s . +) (p . *)))
  (check-false (over-i `(set! s (+ s ,x_i)) '(vector-set! y i s)))
  (check-false (over-i `(set! s ,x_i)))
  (check-false (over-i '(set! s (+ s s))))
  (check-false (over-i `(set! p (* (+ p ,x_i) p))))
  (check-equal? (over-i `(let ((t ,x_i)) (set! t (* t t)) (vector-set! y i t))) '())
  (check-equal? (scalars-written '(begin (set! s 1) (let ((t 0)) (set! t 2) (set! s t)))) '(s))
  ;; output, and calls: of a function that writes, of one that reads, of
  ;; a closure; a vector the loop writes handed on whole; a global one
  ;; written here and read by the function called
  (check-false (over-i `(display ,x_i)))
  (check-false (over-i '(put! y i)))
  (check-equal? (over-i '(vector-set! y i (get x i))) '())
  (check-false (over-i '(vector-set! y i (get y i))))
  (check-false (over-i '(vector-set! y i (g i))))
  (check-equal? (over-i '(vector-set! y i (look i))) '())
  (check-false (over-i '(vector-set! tab i (look i))))
  ;; two names of one vector: by a let, and by a call that passes one
  ;; vector twice -- to this function, not to another with the same names
  (define shift '(do ((i 0 (+ i 1))) ((= i n)) (vector-set! y i (vector-ref x (+ i 1)))))
  (check-false (verdict `(begin (define (f x n) (let ((y x)) ,shift))) 'f))
  (define two `(begin (define (f x y n) ,shift) (define (h x y n) ,shift)
                      (define (main) (let ((u (make-vector 9 0.0)) (w (make-vector 9 0.0)))
                                       (f u u 8) (h u w 8)))))
  (check-false (verdict two 'f))
  (check-equal? (verdict two 'h) '())
  ;; ... also where that one is in a box, twice by one name or by two
  (check-false (verdict `(begin (define (f x y n) ,shift)
                                (define (main) (let ((u (scm2cpp-box (make-vector 9 0.0)))) (f (scm2cpp-unbox u) (scm2cpp-unbox u) 8))))
                        'f))
  (check-false (verdict `(begin (define (f b n) (let ((x (scm2cpp-unbox b)) (y (scm2cpp-unbox b))) ,shift))) 'f))
  (check-equal? (verdict `(begin (define (f b c n) (let ((x (scm2cpp-unbox b)) (y (scm2cpp-unbox c))) ,shift))) 'f) '())
  ;; a row bound by a let is a row of its array
  (check-false (verdict '(begin (define (f m n)
                                  (do ((i 0 (+ i 1))) ((= i n))
                                    (let ((row (vector-ref m 0))) (vector-set! row i 1.0)))))
                        'f))
  ;; the size of a loop
  (check-equal? (loop-bound '((i 0 (+ i 1))) '((= i n))) 'n)
  (check-false (loop-bound '((i 1 (+ i 1))) '((= i n))))
  (check-equal? (loop-trip-count '((i 1 (+ i 1))) '((= i n))) '(- n 1))
  (check-equal? (loop-trip-count '((i 0 (+ i 1))) '((> i n))) '(+ n 1))
  (check-false (loop-trip-count '((i 0 (+ i 2))) '((= i n))))
  (check-equal? (inner-work 'i '((do ((j 0 (+ j 1))) ((= j m)) (vector-set! a j 0.0)))) 'm)
  (check-equal? (inner-work 'i '((do ((j 0 (+ j 1))) ((= j i)) (vector-set! a j 0.0)))) 1))
