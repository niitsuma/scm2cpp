#lang racket

(provide 
 scm2cpp-match-port
 scm2cpp-match-values
 scm2cpp-match-list
 capi-functions
 shape-merged-copies
 compute-param-liveness!
 function-written-params function-output-params function-scratch-params
 param-liveness-alist
)

;;;; Signatures of the translated top-level functions, collected during
;;;; code generation for the optional C-API/Python output: one entry
;;;;   (fname ret-ctype ((param-name param-ctype by-ref?) ...))
;;;; per non-template function. Template functions cannot cross extern "C"
;;;; and are left out.
;;[ja] -M 用: extern "C" ラッパにする関数の署名の蓄積(テンプレート関数は除く)。
(define capi-function-list '())
;;[ja] 収集済みの C-API 用シグネチャを、定義順に並べ直して返す。
(define (capi-functions) (reverse capi-function-list))
;;[ja] 収集リストを空に戻す。翻訳のたびに呼んで前回分を捨てる。
(define (capi-reset!) (set! capi-function-list '()))
;;[ja] 1 関数分のシグネチャ entry を収集リストの先頭に積む。
(define (capi-add! entry) (set! capi-function-list (cons entry capi-function-list)))

;; The functions merge-shape-copies wrote as one template in the last
;; translation: (name-in-C++ . the template's name), the function that
;; gave the template its name included.  A C entry for one of them calls
;; the template.
;;[ja] 直前の翻訳でテンプレート 1 つにまとめられた関数: (C++ での名前 . テンプレートの名前)。
(define shape-merged-list '())
(define (shape-merged-copies) shape-merged-list)
;; An array whose rows are scm2cpp::shared handles, handed to a function:
;; the function takes that parameter under a type of its own (a template
;; parameter), so it reads and writes the caller's rows whichever way the
;; caller holds them.  The need is found while the caller is written,
;; and whether the function can take it while the function is written,
;; so the text is written again until nothing changes:
;;   granted  function -> the indices of the parameters taken this way
;;   refused  (function . index) the function cannot take this way
;;[ja] 行を共有する配列を関数に渡す形。受ける仮引数だけをテンプレート引数にする。
;;[ja] 必要は呼ぶ側を書くとき、可否は受ける側を書くときに分かるので、変化がなくなるまで書き直す。
(define shared-param-granted (make-hasheq))
(define shared-param-refused (make-hash))
(define shared-param-changed #f)
(define (shared-param-ok? f i)
  (cond [(hash-ref shared-param-refused (cons f i) #f) #f]
        [(memv i (hash-ref shared-param-granted f '())) #t]
        [else (hash-set! shared-param-granted f (cons i (hash-ref shared-param-granted f '())))
              (set! shared-param-changed #t)
              #t]))
;; A function that makes such an array and returns it: the type it is
;; held by is the function's return type, and each caller's name for the
;; result is declared with it.  function -> the type's text, found while
;; the function is written and used from the next writing on.
;;[ja] 行を共有する配列を作って返す関数。宣言した型を戻り値の型にし、呼ぶ側の名前もその型で宣言する。
(define shared-return-types (make-hasheq))
(define (shared-return-set! f t)
  (unless (equal? (hash-ref shared-return-types f #f) t)
    (if t (hash-set! shared-return-types f t) (hash-remove! shared-return-types f))
    (set! shared-param-changed #t)))
(define (shared-param-refuse! f i)
  (hash-set! shared-param-refused (cons f i) #t)
  (hash-set! shared-param-granted f (remv i (hash-ref shared-param-granted f '())))
  (set! shared-param-changed #t))
;; the text of the program, written until the parameters above settle;
;; what a discarded writing printed is discarded with it
(define (emit-settled forms)
  (hash-clear! shared-param-granted)
  (hash-clear! shared-param-refused)
  (hash-clear! shared-return-types)
  (let loop ([k 0])
    (set! shared-param-changed #f)
    (let* ([out (open-output-string)] [err (open-output-string)]
           [flush (lambda ()
                    (write-string (get-output-string out))
                    (write-string (get-output-string err) (current-error-port)))])
      (let-values ([(h c)
                    (with-handlers ([(lambda (e) #t) (lambda (e) (flush) (raise e))])
                      (parameterize ([current-output-port out] [current-error-port err])
                        (scm2cpp-match-values forms)))])
        (cond [(and shared-param-changed (< k 40)) (loop (+ k 1))]
              [else (flush) (values h c)])))))

(require srfi/1)
(require srfi/14)
(require mzlib/defmacro)
(require racket/pretty)
(require racket/file)

(require "alist-util.scm")
(require "cl-util.scm")
(require "list-util.scm")
(require "onlisp.scm")

;(require "./cl2scm/bsort.scm")



(require "schlep-name.scm")
(require "alpha-conv.scm")
(require "type-infer-util.scm")

(require "depend-analysis.scm")
(require "rewrite-derive.scm")
(require "rewrite-blas.scm")
(require "rewrite-rangefold.scm")
(require "rewrite-cxx.scm")
(require "rewrite-forms.scm")
(require "custom-binding.scm")

;; ;; type= match
;;;;(require "type-infer-match.scm")

;; ;;type= ck
(require "type-symbols.scm")


;(require "type-infer-rel.scm")
(require "type-infer-match.scm")
(require (only-in "type-infer-hm.scm" derive-type-hm))
(require (only-in "shape-templates.scm" merge-shape-copies))

;; ;;  type=racklog
;(require racklog)
;(require "schelog-util.scm")
;(require "type-infer.scm")
;(require "schlep-out.scm")


(require "scm2cpp-function.scm")


(require "scheme-macro-parser.rkt")




;;[ja] Scheme の組み込み関数名から、対応する C++ 側の関数名への対応表。
;;[ja] ここに載っている名前は呼び出し出力時にそのまま置き換えられる。
(define cpp-function-name-correspond-alist
  '(
    (eq? . "scm2cpp::is_eq")
    (eqv? . "scm2cpp::is_eqv")
    (equal? . "scm2cpp::is_equal")
    (cons . "scm2cpp::cons")
    (car . "scm2cpp::car")
    (cdr . "scm2cpp::cdr")
    (append . "scm2cpp::append")
    (list-ref . "scm2cpp::list_ref")
    (list-tail . "scm2cpp::list_tail")
    ;; An unqualified abs resolves to the integer version from <cstdlib>.
    (abs . "std::abs")
    ;; Characters, strings, conversions, and the vector traversals:
    ;; the runtime's versions in scm2cpp.hpp.
    (string-length . "scm2cpp::string_length")
    (string-ref . "scm2cpp::string_ref")
    (substring . "scm2cpp::substring")
    (string-copy . "scm2cpp::string_copy")
    (make-string . "scm2cpp::make_string")
    (string-upcase . "scm2cpp::string_upcase")
    (string-downcase . "scm2cpp::string_downcase")
    (string-append . "scm2cpp::string_append")
    (string=? . "scm2cpp::string_eq")
    (symbol->string . "scm2cpp::sym_name")
    (string->symbol . "scm2cpp::sym_intern")
    (string<? . "scm2cpp::string_lt")
    (string>? . "scm2cpp::string_gt")
    (char->integer . "scm2cpp::char_to_integer")
    (integer->char . "scm2cpp::integer_to_char")
    (char-upcase . "scm2cpp::char_upcase")
    (char-downcase . "scm2cpp::char_downcase")
    (char-alphabetic? . "scm2cpp::is_char_alphabetic")
    (char-numeric? . "scm2cpp::is_char_numeric")
    (char-whitespace? . "scm2cpp::is_char_whitespace")
    (number->string . "scm2cpp::number_to_string")
    (string->number . "scm2cpp::string_to_number")
    (error . "scm2cpp::error")
    (dynamic-wind . "scm2cpp::dynamic_wind")
    (vector-map . "scm2cpp::vector_map")
    (map . "scm2cpp::list_map")
    (for-each . "scm2cpp::list_for_each")
    (vector-for-each . "scm2cpp::vector_for_each")
    (vector-fill! . "scm2cpp::vector_fill")
    ;; the boxes assign-convert puts around captured, assigned variables
    (scm2cpp-box . "scm2cpp::make_box")
    (scm2cpp-unbox . "scm2cpp::unbox")
    (scm2cpp-set-box! . "scm2cpp::set_box")
    ;(set-car! . "scm2cpp::set_car")
))

;;[ja] 関数名 f が対応表に載っているかを返す。載っていれば対応の組を返す。
;; A program's own top-level definition of a name in the table wins:
;; (define (map f n) ..) is called as map, not as the runtime's list_map.
;; a fixed-length array of more elements than this is made on the heap
(define large-array-elements 100000)
(define program-defined-names (make-hasheq))
(define global-variable-names (make-hasheq))	; top-level variables, not functions
(define (note-defined-names! expr)
  (hash-clear! program-defined-names)
  (hash-clear! global-variable-names)
  (match expr
    [(list 'begin forms ...)
     (for ([f forms])
       (match f
         [(list 'define (list (? symbol? n) _ ...) _ ...) (hash-set! program-defined-names n #t)]
         [(list 'define (? symbol? n) v ...)
          (hash-set! program-defined-names n #t)
          (unless (match v [(list (list* 'lambda _)) #t] [_ #f]) (hash-set! global-variable-names n #t))]
         [_ (void)]))]
    [_ (void)])
  expr)
(define (cpp-function-name-correspond-alist? f)
  (and (not (hash-ref program-defined-names f #f))
       (assoc f cpp-function-name-correspond-alist)))


;;[ja] 対応表から関数名 f に対応する C++ 側の名前文字列を取り出す。
;;[ja] 載っていることを確認してから呼ぶ前提。
(define (cpp-function-name-in-correspond-alist f)
  (cdr (assoc f cpp-function-name-correspond-alist)))

;; The examples that used to sit here as comments, run by
;; `raco test scm2cpp-match.scm'; a translation never instantiates
;; the submodule.  Only checks whose answer is fixed live in one: an
;; example whose output carries a numbered template type stays a
;; comment (the number is a counter).
(module+ test
  (require rackunit)
  (check-equal? (sexp-free-var '(let ((x 1) (y 3)) (+ x y))) '())
  (check-equal? (sexp-free-var '(let ((x 1) (y 3)) (+ x z))) '(z))
  (check-equal? (sexp-free-var '(let ((x 1) (y 3)) (+ x z u w))) '(w u z))
  (check-true (sexp-free-var? '(let ((x 1) (y 3)) (+ x z u w))))
  (check-false (sexp-free-var? '(let ((x 1) (y 3)) (+ x y))))
  (check-equal? (cdr (assoc 'eq? cpp-function-name-correspond-alist))
                "scm2cpp::is_eq")
  (check-false (assoc 'bbb cpp-function-name-correspond-alist)))


;; A row bound by a let that the let's body re-points with set! or
;; captures in a lambda cannot be a C++ reference (a reference does not
;; re-point; a capture copies it).  When every re-pointing takes a row of
;; the same array at the same place -- (set! row (vector-ref P e)) with the
;; P the row was read through -- and nothing in the body can tell a row
;; from its place (P's names are not assigned or rebound, the array is not
;; re-pointed, handed whole to a call, nor has that row replaced), the row
;; is its index: (let ((row (vector-ref P e0))) ..) becomes
;; (let ((row-index e0)) ..), (set! row (vector-ref P e)) becomes
;; (set! row-index e), and every other use of row is (vector-ref P
;; row-index), so writes through it reach the array as in Scheme.
;;[ja] let で取り出した行を本体が set! で付け替えるか lambda で捕まえると、
;;[ja] C++ の参照にはできない(参照は付け替えられず、捕まえるとコピーになる)。
;;[ja] 付け替えがすべて同じ配列の同じ位置の行 (set! row (vector-ref P e)) で、
;;[ja] 本体の中で行と位置を区別できない(P の名前を代入・再束縛しない、配列を
;;[ja] 付け替えない・まるごと渡さない・その行を差し替えない)なら、行を添字で表す。
(define (index-row? x init scope)
  (match init
    [`(vector-ref ,P ,_)
     (define root (vref-root init))
     (define depth (vref-depth init))
     (define pnames (flatten-symbols P))
     (and (symbol? root) (not (eq? root x))
          (sexp-has? scope (list x))
          ;; a row, not a scalar read out of the array: used as a vector
          (vector-use? scope x)
          (not (memq x (bound-names scope)))
          (not (ormap (lambda (n) (memq n (append (assigned-names scope) (bound-names scope))))
                      (remq* '(vector-ref) pnames)))
          ;; worth it: re-pointed or captured
          (or (memq x (assigned-names scope))
              (let cap ([e scope])
                (match e
                  [`(quote ,_) #f]
                  [`(lambda ,_ ...) (sexp-has? e (list x))]
                  [(? pair?) (or (cap (car e)) (cap (cdr e)))]
                  [_ #f])))
          (let walk ([e scope])
            (match e
              [`(quote ,_) #t]
              [`(set! ,(== x) ,v)
               (match v
                 [`(vector-ref ,P2 ,ek) (and (equal? P2 P) (walk ek))]
                 [_ #f])]
              [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
               (and (not (and (eq? (vref-root tgt) root)
                              (<= (+ 1 (vref-depth tgt)) depth)))
                    (walk tgt) (andmap walk rest))]
              [`(,(? symbol? f) ,args ...)
               #:when (not (memq f non-mutating-heads))
               (and (not (memq root args)) (andmap walk args))]
              [(? pair?) (and (walk (car e)) (walk (cdr e)))]
              [_ #t])))]
    [_ #f]))
(define (index-subst e x xi P)
  (let sub ([e e])
    (match e
      [`(quote ,_) e]
      [(== x) `(vector-ref ,P ,xi)]
      [`(set! ,(== x) (vector-ref ,_ ,ek)) `(set! ,xi ,(sub ek))]
      [(? pair?) (cons (sub (car e)) (sub (cdr e)))]
      [_ e])))
(define (index-repointed-rows prog)
  (compute-vector-params! prog)
  (define taken (flatten-symbols prog))
  (define (fresh x)
    (let loop ([k 0])
      (let ([n (string->symbol (if (= k 0) (format "~a-index" x) (format "~a-index~a" x k)))])
        (if (memq n taken) (loop (+ k 1)) (begin (set! taken (cons n taken)) n)))))
  (let rw ([e prog])
    (match e
      [`(quote ,_) e]
      [`(,(and L (or 'let 'let*)) ,(? list? bs) ,body ...)
       #:when (andmap (lambda (b) (and (pair? b) (symbol? (car b)) (pair? (cdr b)))) bs)
       (let loop ([bs (map (lambda (b) (list (car b) (rw (cadr b)))) bs)]
                  [body (map rw body)] [done '()])
         (if (null? bs)
             `(,L ,(reverse done) ,@body)
             (let* ([b (car bs)] [x (car b)] [init (cadr b)]
                    [later (if (eq? L 'let*) (cdr bs) '())]
                    [scope (append (map cadr later) body)])
               (if (index-row? x init scope)
                   (let* ([xi (fresh x)] [P (cadr init)]
                          [bs2 (if (eq? L 'let*)
                                   (map (lambda (b2) (list (car b2) (index-subst (cadr b2) x xi P))) (cdr bs))
                                   (cdr bs))])
                     (loop bs2 (map (lambda (f) (index-subst f x xi P)) body)
                           (cons (list xi (caddr init)) done)))
                   (loop (cdr bs) body (cons b done))))))]
      [(? pair?) (cons (rw (car e)) (rw (cdr e)))]
      [_ e])))


;;;; ---------------- write-free analysis ----------------
;;;;
;;;; "Write-free" is deliberately not called const. C's const is a promise
;;;; over a binding's whole lifetime, declared up front and enforced by the
;;;; compiler; write-freedom is a fact about one region of the program,
;;;; discovered afterwards by analysis. The same array is typically written
;;;; while it is filled and write-free from then on, a phase change const
;;;; cannot express. Where a whole parameter really is write-free for the
;;;; whole call, that does coincide with const, and the code generator then
;;;; emits the C++ keyword; the region-local notion is the more general one.
;;;;
;;;; mutation-summary maps each top-level function name to the 0-based
;;;; indices of the parameters it may write to -- directly through set!,
;;;; vector-set! and the like, or by passing the parameter on to a call
;;;; that writes it. Computed as a fixpoint from the empty map, which
;;;; terminates because the sets only grow.

;;[ja] 関数名 → その関数が書き込む仮引数の添字集合(不動点で計算)。
(define mutation-summary (make-hasheq))
;; A closure does not capture a top-level function: the function is in
;; scope wherever the closure's struct is, and a capture would be a
;; std::function member bound to a temporary.
;;[ja] クロージャはトップレベルの関数を捕獲しない(struct の中からそのまま呼べる)。
;; Nor a top-level variable: it is a C++ global, read and written where
;; it is.  A captured copy went stale, and a set! in the closure wrote
;; the copy.  (locals-off-globals keeps a local from being taken for one.)
;;[ja] トップレベルの変数も捕獲しない(C++ の大域変数をそのまま読み書きする)。
(define (captured-name? v) (not (or (hash-has-key? mutation-summary v) (hash-ref global-variable-names v #f))))

;; Heads that never write to their arguments. Anything absent from this
;; list and without a summary is assumed to write every argument, so an
;; omission here only makes the analysis more conservative, never wrong.
;;[ja] 引数を書き換えないと分かっている頭部記号の一覧。ここにも
;;[ja] mutation-summary にもない頭部は全引数を書くとみなすので、
;;[ja] 抜けがあっても解析が保守的になるだけで間違いにはならない。
(define non-mutating-heads
  '(let let* letrec letrec* lambda define if cond when unless begin do else
    quote and or not delay make-promise
    make-hash hash-ref hash-has-key? hash-count memo-range
    vector-ref list-ref vector-length length car cdr cons list make-list
    make-vector display newline string-append number->string
    string-length string-ref substring string-copy make-string string-upcase
    string-downcase string<? string>? string=? char->integer integer->char
    char-upcase char-downcase char-alphabetic? char-numeric? char-whitespace?
    string->number error vector-map vector-for-each map for-each
    + - * / remainder quotient modulo max min abs expt
    sqrt sin cos tan exp log atan asin acos floor inexact->exact exact->inexact vector-copy
    zero? even? odd? negative? positive? null? pair?
    < > <= >= = eq? eqv? equal?))

;; Forcing a promise writes it: the runtime's promise memoises into
;; itself, so (force p) mutates p, and (force (vector-ref tab i)) mutates
;; tab. Left out of the write analysis, a promise reached through a
;; const capture or parameter went to force's const overload, which
;; forces a copy -- correct value, no memoisation, and a table of
;; promises silently exponential. The variable a force reaches is the
;; root of its argument's access path.
;;[ja] force の引数 e がたどるアクセス経路の根にある変数を返す。
;;[ja] vector-ref や car などを剥がして根の記号に至れなければ #f。
;;[ja] 実行時の promise は自分自身にメモ化するので force は書き込み扱い。
(define (forced-root e)
  (match e
    [(? symbol? v) v]
    [`(,(? (lambda (h) (memq h '(vector-ref list-ref car cdr))) _) ,x ,_ ...)
     (forced-root x)]
    [_ #f]))

;; Rows bound by a let, (let ((row (vector-ref m i))) ..), are m's own rows
;; in Scheme, and the emitter binds them as references (clet-binding) when
;; nothing in the let's body can tell a reference from Scheme's sharing:
;; the name is never re-pointed by set! nor captured by a lambda, the
;; array is never re-pointed nor handed whole to a call, and no write
;; replaces the row or a row above it.  ROW-ALIAS-ROOT maps each such name
;; to the variable it was read from, so that a write through the row
;; counts as a write of the array: in the mutation summaries (constness),
;; in stmt-writes?, and in the parallel loops' dependence test.  Only names
;; the body uses as a vector are entered (a scalar read out of an array is
;; no alias).
;;[ja] let で取り出した行 (let ((row (vector-ref m i))) ..) は Scheme では m の
;;[ja] 行そのもの。本体の中で参照と共有の違いが見えないとき(名前を set! で
;;[ja] 付け替えない、lambda で捕まえない、配列を付け替えない・まるごと渡さない、
;;[ja] 行やその上の段を差し替える書き込みがない)、出力器は参照で束縛する。
;;[ja] row-alias-root はそうした名前から元の変数への表で、行を通じた書き込みを
;;[ja] 配列への書き込みとして数えるために使う(変更の要約、stmt-writes?、
;;[ja] 並列ループの依存判定)。本体でベクタとして使う名前だけを入れる。
(define row-alias-root (make-hasheq))   ; name -> roots (a name may be bound in several lets)
;; The table is keyed by the names of the program as written; the emitter
;; works on renamed variables (row -> row1), and sets ALIAS-NAME-FN to its
;; renaming's inverse, so that both sides of every lookup and comparison
;; below are names as written.
;;[ja] 表は書かれたとおりの名前で引く。出力器は名前を付け替えた変数
;;[ja] (row -> row1)を扱うので、alias-name-fn に付け替えの逆(orgn)を
;;[ja] 入れ、引くときも比べるときも元の名前にそろえる。
(define alias-name-fn (lambda (x) x))
(define (alias-name x) (if (symbol? x) (alias-name-fn x) x))
;; X's root and every name between, as written: a write through X writes
;; each of them
(define (alias-roots x)
  (let loop ([r (alias-name (vref-root x))] [seen '()])
    (cond [(memq r seen) '()]
          [(and (symbol? r) (hash-ref row-alias-root r #f))
           => (lambda (rs) (remove-duplicates
                            (cons r (append-map (lambda (s) (loop s (cons r seen))) rs))))]
          [else (list r)])))
(define vector-params (make-hasheq))   ; f -> indices of its vector parameters
;; X is used as a vector in BODY: the vector of a read, a length or a write
(define (used-as-vector? body x)
  (let walk ([e body])
    (match e
      [`(quote ,_) #f]
      [`(,(or 'vector-ref 'vector-length 'vector-set! 'vector-fill!) ,(== x) ,_ ...) #t]
      [(? pair?) (or (walk (car e)) (walk (cdr e)))]
      [_ #f])))
;; May X, bound to INIT in a let whose body is BODY, be a reference?
(define (row-alias-ok? x init body)
  (define root (and (pair? init) (eq? (car init) 'vector-ref) (vref-root init)))
  (define depth (vref-depth init))
  (and (symbol? root) (>= depth 1) (not (eq? root x))
       (let walk ([e body])
         (match e
           [`(quote ,_) #t]
           [`(set! ,y ,val) (and (not (memq y (list x root))) (walk val))]
           [`(lambda ,_ ...) (not (sexp-has? e (list x)))]
           [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
            ;; (vector-set! TGT i v) replaces level depth(TGT)+1 under
            ;; TGT's root: the row itself or one above it when that is
            ;; at most the row's depth
            (and (not (and (eq? (vref-root tgt) root)
                           (<= (+ 1 (vref-depth tgt)) depth)))
                 (not (eq? tgt root))
                 (walk tgt) (andmap walk rest))]
           [`(,(? symbol? f) ,args ...)
            #:when (not (memq f non-mutating-heads))
            (and (not (memq root args)) (andmap walk args))]
           [(? pair?) (and (walk (car e)) (walk (cdr e)))]
           [_ #t]))))
;; Every such binding of PROG into row-alias-root.  A name counts as a
;; vector when the body uses it as one, or hands it to a function of the
;; program whose parameter there is used as one.
(define (collect-row-aliases! prog)
  (hash-clear! row-alias-root)
  (compute-vector-params! prog)
  (let walk ([e prog])
    (match e
      [`(quote ,_) (void)]
      [`(,(or 'let 'let*) ,(? list? bs) ,body ...)
       (let loop ([bs bs])
         (unless (null? bs)
           (match (car bs)
             [`(,(? symbol? x) ,init)
              (let ([scope (append (map (lambda (b) (if (pair? b) (cadr b) b)) (cdr bs)) body)])
                (when (row-alias? x init scope)
                  (hash-update! row-alias-root x
                                (lambda (rs) (remove-duplicates (cons (vref-root init) rs)))
                                '())))]
             [_ (void)])
           (loop (cdr bs))))
       (for-each walk bs) (for-each walk body)]
      [(? pair?) (walk (car e)) (walk (cdr e))]
      [_ (void)])))
;; vector-params: each function of PROG -> the indices of the parameters
;; its body uses as vectors
(define (compute-vector-params! prog)
  (hash-clear! vector-params)
  (for ([d (match prog [`(begin ,fs ...) fs] [_ (list prog)])])
    (match d
      [`(define (,(? symbol? f) ,ps ...) ,body ...)
       (hash-set! vector-params f
                  (for/list ([p ps] [i (in-naturals)]
                             #:when (and (symbol? p) (used-as-vector? body p)))
                    i))]
      [_ (void)])))
;; X, bound to INIT over SCOPE, is a row of INIT's array that may be a
;; reference and is used as a vector: in SCOPE, or handed to a function of
;; the program whose parameter there is used as one.
(define (row-alias? x init scope)
  (and (row-alias-ok? x init scope) (vector-use? scope x)))
(define (vector-use? scope x)
    (or (used-as-vector? scope x)
        (let walk ([e scope])
          (match e
            [`(quote ,_) #f]
            [`(,(? symbol? f) ,args ...)
             #:when (hash-ref vector-params f #f)
             (or (for/or ([a args] [i (in-naturals)])
                   (and (eq? a x) (memv i (hash-ref vector-params f)) #t))
                 (ormap walk args))]
            [(? pair?) (or (walk (car e)) (walk (cdr e)))]
            [_ #f]))))
;; The members of PARAMS that EXPR may write to.
;;[ja] 式 expr が書き込む可能性のある仮引数を params の中から集めて返す。
;;[ja] set! や vector-set! などの直接の書き込みに加え、summary 済みの
;;[ja] 関数や binding 宣言の mutates 節を介した間接の書き込みも数える。
;;[ja] 未知の呼び出し先には渡した引数すべてを書くと仮定する。
(define (expr-mutated-params expr params)
  (match expr
    [`(quote ,_) '()]
    [`(set! ,x ,e)
     (append (if (memq x params) (list x) '())
	     (expr-mutated-params e params))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set! memo-call))) _) ,x ,es ...)
     (append (filter (lambda (r) (memq r params)) (alias-roots x))
	     (expr-mutated-params x params)
	     (append-map (lambda (e) (expr-mutated-params e params)) es))]
    [`(force ,e)
     (let ([r (forced-root e)])
       (append (if (and r (memq r params)) (list r) '())
	       (expr-mutated-params e params)))]
    [`(,(? symbol? f) ,args ...)
     (append
      (cond
       [(hash-ref mutation-summary f #f)
	=> (lambda (idxs)
	     (append-map (lambda (i)
			   (if (< i (length args))
				(filter (lambda (r) (memq r params)) (alias-roots (list-ref args i)))
				'()))
			 idxs))]
       ;; A binding-declared operation writes exactly the argument
       ;; positions its mutates clause names; the gate is what backs the
       ;; declaration up.
       [(binding-op? f)
	(append-map (lambda (i)
		      (if (< i (length args))
			   (filter (lambda (r) (memq r params)) (alias-roots (list-ref args i)))
			   '()))
		    (binding-op-mutates f))]
       [(memq f non-mutating-heads) '()]
       ;; Unknown callee -- a closure held in a variable, say: assume it
       ;; writes every parameter it is handed.
       [else (filter (lambda (a) (and (symbol? a) (memq a params)))
                     (append-map (lambda (a) (if (symbol? a) (alias-roots a) (list a))) args))])
      (append-map (lambda (e) (expr-mutated-params e params)) args))]
    [(? list?) (append-map (lambda (e) (expr-mutated-params e params)) expr)]
    [_ '()]))

;; Two facts the parallel loops' dependence test needs beyond a loop's
;; own text, both on the names as written.
;;
;; same-vector: per function, pairs of names that may be one vector: a
;; let, do or named-let variable and the name (or either arm of the if)
;; it starts from, and two parameters some call may pass one vector to:
;; the same name, two names of the caller's that may be one vector, or a
;; name and a global the callee mentions.
;; fn-globals: each function -> the top-level variables it mentions,
;; and the ones it assigns or may write into, calls included.
;;[ja] 並列ループの依存判定が、ループの本文の外から必要とする 2 つの事実。
;;[ja] same-vector: 関数ごとの、同じベクタかもしれない名前の組(let や do の
;;[ja] 変数とその初期値、同じベクタかもしれない 2 つを渡す呼び出しがある仮引数。
;;[ja] 呼び出し元での別名、大域変数、関数の値を通した呼び出しも数える)。
;;[ja] fn-globals-*: 関数が(呼び出し先も含めて)触る大域変数と、書く大域変数。
(define same-vector (make-hasheq))      ; f -> list of (name . name)
(define fn-globals-read (make-hasheq))
(define fn-globals-written (make-hasheq))
(define (collect-shared-names! prog)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (define globals
    (filter-map (lambda (f) (match f [`(define ,(? symbol? x) ,_) x] [_ #f])) forms))
  (define params (make-hasheq))
  (define calls (make-hasheq))
  (hash-clear! same-vector)
  (hash-clear! fn-globals-read)
  (hash-clear! fn-globals-written)
  (define (pair! f a b) (hash-update! same-vector f (lambda (l) (cons (cons a b) l)) '()))
  (define (note! t f xs) (hash-update! t f (lambda (l) (remove-duplicates (append xs l))) '()))
  ;; calls: (caller callee args), the callee #f or a local name when it is
  ;; a function value; inner: (function . parameters) of every lambda
  (define sites '())
  (define inner '())
  (define (vector-names a)
    (match a
      [(? symbol?) (list a)]
      [`(vector-ref ,_ ,_) (let ([r (vref-root a)]) (if (symbol? r) (list r) '()))]
      [`(if ,_ ,x ,y) (append (vector-names x) (vector-names y))]
      [_ '()]))
  (define (site! f h args) (set! sites (cons (list f h (map vector-names args)) sites)))
  (define (bound-names e)
    (match e
      [`(quote ,_) '()]
      [`(lambda ,ps ,b ...) (append (flatten-symbols ps) (append-map bound-names b))]
      [`(define (,f . ,ps) ,b ...) (append (flatten-symbols ps) (list f) (append-map bound-names b))]
      [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,b ...)
       (append (filter-map (lambda (x) (and (pair? x) (car x))) bs)
               (append-map bound-names bs) (append-map bound-names b))]
      [`(let ,(? symbol? n) ,(? list? bs) ,b ...)
       (append (filter-map (lambda (x) (and (pair? x) (car x))) bs)
               (append-map bound-names bs) (append-map bound-names b))]
      [(? list?) (append-map bound-names e)]
      [_ '()]))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,ps) ,_ ...) (hash-set! params f ps)]
      [_ (void)]))
  (for ([d forms])
    (match d
      [`(define (,(? symbol? f) . ,_) ,body ...)
       (define (start! b)
         (match b
           [`(,(? symbol? x) ,init ,_ ...)
            (let arm ([i init])
              (match i
                [(? symbol?) (pair! f x i)]
                [`(if ,_ ,a ,b) (arm a) (arm b)]
                [_ (void)]))]
           [_ (void)]))
       (let ([syms (remove-duplicates (flatten-symbols body))])
         (hash-set! calls f (filter (lambda (s) (hash-has-key? params s)) syms))
         (note! fn-globals-read f (filter (lambda (s) (memq s globals)) syms)))
       (define bound (bound-names d))
       (let walk ([e body])
         (match e
           [`(quote ,_) (void)]
           [`(,(or 'let 'let* 'letrec) ,(? symbol?) ,(? list? bs) ,_ ...) (for-each start! bs)]
           [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,_ ...) (for-each start! bs)]
           [`(set! ,(? symbol? x) ,v)
            (when (symbol? v) (pair! f x v))
            (when (memq x globals) (note! fn-globals-written f (list x)))]
           [`(,(? symbol? h) ,args ...)
            ;; a call that may write an argument, or a write form: the
            ;; global it reaches
            (unless (memq h non-mutating-heads)
              (note! fn-globals-written f
                     (filter (lambda (g) (memq g globals)) (map vref-root args))))
            (when (or (hash-has-key? params h) (memq h bound) (memq h globals))
              (site! f h args))]
           [`((,_ ...) ,args ...) (site! f #f args)]
           [_ (void)])
         ;; a lambda, or a function defined inside: its parameters may be
         ;; handed what it captures
         (match e
           [(or `(lambda ,(? list? ps) ,b ...) `(define (,(? symbol?) . ,(? list? ps)) ,b ...))
            (set! inner (cons (cons f ps) inner))
            (let ([free (filter (lambda (x) (and (memq x bound) (not (memq x ps)) (used-as-vector? b x)))
                                (remove-duplicates (flatten-symbols b)))])
              (for* ([p ps] #:when (used-as-vector? b p) [x free]) (pair! f p x)))]
           [_ (void)])
         (when (pair? e) (walk (car e)) (walk (cdr e))))]
      [_ (void)]))
  ;; The parameters a call may pass one vector to, until nothing is
  ;; added: a pair found for a caller makes pairs for its callees.  A call
  ;; of a function value may reach every function used as a value, and
  ;; every lambda, of as many parameters.
  (define values-used
    (let ([seen (make-hasheq)])
      (let walk ([e (map (lambda (d) (match d [`(define ,_ ,b ...) b] [_ d])) forms)] [head? #f])
        (cond [(symbol? e) (when (and (not head?) (hash-has-key? params e)) (hash-set! seen e #t))]
              [(pair? e) (let loop ([e e] [head? #t])
                           (when (pair? e) (walk (car e) head?) (loop (cdr e) #f)))]
              [else (void)]))
      (hash-keys seen)))
  (define (add! f a b)
    (let ([l (hash-ref same-vector f '())])
      (cond [(or (eq? a b) (member (cons a b) l) (member (cons b a) l)) #f]
            [else (pair! f a b) #t])))
  (let fix ()
    (define changed #f)
    (define classes (make-hash))
    (define (class-of f x)
      (hash-ref! classes (cons f x)
        (lambda ()
          (let grow ([seen (list x)])
            (let ([more (remove-duplicates
                         (filter (lambda (y) (not (memq y seen)))
                                 (append
                                  (append-map (lambda (y) (hash-ref row-alias-root y '())) seen)
                                  (append-map (lambda (p)
                                                (cond [(memq (car p) seen) (list (cdr p))]
                                                      [(memq (cdr p) seen) (list (car p))]
                                                      [else '()]))
                                              (hash-ref same-vector f '())))))])
              (if (null? more) seen (grow (append more seen))))))))
    (for ([s sites])
      (match-define (list f h args) s)
      (define n (length args))
      (define cs (map (lambda (names) (append-map (lambda (x) (class-of f x)) names)) args))
      (define targets
        (cond [(and h (hash-ref params h #f)) => (lambda (ps) (list (cons h ps)))]
              [else (append (map (lambda (g) (cons g (hash-ref params g))) values-used) inner)]))
      (for ([t targets] #:when (and (list? (cdr t)) (= (length (cdr t)) n)))
        (for ([p (cdr t)] [c cs] [i (in-naturals)] #:when (pair? c))
          (for ([x c] #:when (memq x globals))
            (when (add! (car t) p x) (set! changed #t)))
          (for ([q (cdr t)] [d cs] [j (in-naturals)]
                #:when (and (< i j) (ormap (lambda (x) (memq x d)) c)))
            (when (add! (car t) p q) (set! changed #t))))))
    (when changed (fix)))
  ;; what the callees touch
  (let fix ()
    (define changed #f)
    (for* ([(f cs) calls] [c cs] [t (list fn-globals-read fn-globals-written)])
      (define old (hash-ref t f '()))
      (note! t f (hash-ref t c '()))
      (unless (= (length old) (length (hash-ref t f '()))) (set! changed #t)))
    (when changed (fix))))

;;[ja] プログラム中の各トップレベル関数について、書き込む可能性のある
;;[ja] 仮引数の添字集合を mutation-summary に計算して入れる。空の表から
;;[ja] 始めて変化がなくなるまで繰り返す不動点計算で、集合は増えるだけ
;;[ja] なので必ず停止する。
;; the definition of each top-level function, by name
(define top-function-forms (make-hasheq))
;; the program's other top-level forms
(define top-other-forms '())
(define (compute-mutation-summaries! prog)
  (collect-row-aliases! prog)
  (collect-shared-names! prog)
  (hash-clear! mutation-summary)
  (let ([defs (filter (lambda (f) (match f [`(define (,_ ,_ ...) ,_ ...) #t] [_ #f]))
		      (match prog [`(begin ,forms ...) forms] [_ (list prog)]))])
    (hash-clear! top-function-forms)
    (set! top-other-forms
	  (filter (lambda (f) (not (memq f defs)))
		  (match prog [`(begin ,forms ...) forms] [_ (list prog)])))
    (for ([d defs])
      (match d [`(define (,f ,_ ...) ,_ ...)
                (hash-set! mutation-summary f '())
                (hash-set! top-function-forms f d)]))
    (let fix ()
      (let ([changed #f])
	(for ([d defs])
	  (match d
	    [`(define (,f ,ps ...) ,body ...)
	     (let* ([m (remove-duplicates
			(append-map (lambda (e) (expr-mutated-params e ps)) body))]
		    [idxs (sort (filter-map (lambda (x) (index-of ps x)) m) <)])
	       (unless (equal? idxs (hash-ref mutation-summary f))
		 (set! changed #t)
		 (hash-set! mutation-summary f idxs)))]))
	(when changed (fix))))))

;;;; ---------------- parameter liveness ----------------
;;;;
;;;; mutation-summary says which parameters a function MAY WRITE; this pass
;;;; says which of those writes anyone can SEE. A written parameter whose
;;;; final contents no caller ever reads is not an output but a workspace
;;;; the caller happens to be allocating -- build-S's q and cs are the
;;;; standing examples -- and a rewrite is free to treat it as internal:
;;;; allocate it inside, drop the final restoration the derivation
;;;; performs for visibility, shrink the ABI. The --derive hook
;;;; (derive-source-maybe) consumes it: a scratch that is not an output
;;;; is left unrestored.
;;;;
;;;; The computation mirrors the mutation fixpoint, one level up: a write
;;;; is observable if, at some call site, the argument it lands in is
;;;; still wanted afterwards. "Wanted" is decided per call site, in the
;;;; caller:
;;;;
;;;;   * the argument variable occurs in a form that may still evaluate
;;;;     after the call -- computed against evaluation order, with every
;;;;     enclosing loop's whole body counted as after (the next iteration
;;;;     sees it, and a repeated call reads what the previous one wrote);
;;;;   * or the argument is a parameter of the caller whose own index is
;;;;     already observable -- the fixpoint step, sets only grow;
;;;;   * or the argument is neither a parameter nor locally bound, i.e. a
;;;;     global someone else can read;
;;;;   * or the variable is aliased: it occurs somewhere whose immediate
;;;;     parent is not a call to a known head, e.g. as a bare let-binding
;;;;     right-hand side, and from then on a second name can read it
;;;;     behind the ordered check's back.
;;;;
;;;; Roots: a program with a main is closed, and main is its one entry;
;;;; every written parameter of main is observable and everything else is
;;;;  reached from call sites. A file without a main is a library -- every
;;;; function is an entry point, every written parameter is an output, and
;;;; the analysis correctly reports nothing exploitable.

;;[ja] 関数名 → 書き込みが呼び出し側から「見える」仮引数の添字集合。
;;[ja] mutation-summary の部分集合。--derive の復元判定が使う。
(define param-observable (make-hasheq))

;; Heads whose plain arguments cannot smuggle a vector past the ordered
;; check: calls to translated functions (they appear in mutation-summary)
;; and primitives that read or write elements without retaining their
;; argument. cons and list retain; a binding pair is not a call at all;
;; both therefore fall through to the alias rule.
;;[ja] 頭部 h の直下に置かれた引数が別名を作らないと言えるかを返す。
;;[ja] 翻訳済み関数の呼び出しと、引数を保持しない基本操作だけを認める。
;;[ja] cons や list は引数を保持するので含めない。
(define (alias-benign-head? h)
  (or (hash-has-key? mutation-summary h)
      (memq h '(vector-ref vector-length vector-set! display write newline
                hash-ref hash-set! hash-has-key? hash-count memo-call memo-range
                let let* letrec do if cond when unless begin and or not else
                + - * / remainder quotient modulo max min abs expt sqrt
                sin cos tan exp log floor exact->inexact
                < > <= >= = zero? even? odd? negative? positive?
                eq? eqv? equal?))))

;; Symbols in BODY with at least one occurrence in a non-benign position.
;;[ja] body の中で、別名を作りうる位置に一度でも現れた記号の集合を
;;[ja] ハッシュ表として返す。そうした変数は順序に基づく生存判定を
;;[ja] すり抜けて別名から読まれうるので、常に観測可能とみなす。
(define (aliased-symbols body)
  (define acc (make-hasheq))
  ;;[ja] 式 f を走査し、benign? が偽の位置にある記号を acc に記録する。
  ;;[ja] 頭部が良性なら直下の引数は良性、そうでなければ非良性として下る。
  (define (walk f benign?)
    (cond [(symbol? f) (unless benign? (hash-set! acc f #t))]
          [(and (pair? f) (eq? (car f) 'quote)) (void)]
          [(pair? f)
           (let ([b (and (symbol? (car f)) (alias-benign-head? (car f)))])
             ;; the head position itself is a reference only for calls
             (for ([sub (cdr f)]) (walk sub b))
             (unless (symbol? (car f)) (walk (car f) #f)))]
          [else (void)]))
  (for ([f body]) (walk f #f))
  acc)

;; Symbols bound by let, let*, do or a named let anywhere in BODY.
;;[ja] body 内のどこかで let 系や do、名前付き let によって束縛される
;;[ja] 記号の集合をハッシュ表として返す。仮引数でも局所変数でもない
;;[ja] 記号を大域変数と判定するために使う。
(define (locally-bound-symbols body)
  (define acc (make-hasheq))
  ;;[ja] 束縛の組 b の変数名を acc に登録する。
  (define (bind! b) (when (and (pair? b) (symbol? (car b)))
                      (hash-set! acc (car b) #t)))
  ;;[ja] 式 f を再帰的にたどり、束縛形に出会うたびに bind! を呼ぶ。
  (define (walk f)
    (match f
      [`(quote ,_) (void)]
      [`(let ,(? symbol? nm) ,bs ,body ...)
       (hash-set! acc nm #t) (for-each bind! bs) (for-each walk (append (map cdr bs) body))]
      [`(,(or 'let 'let* 'letrec) ,bs ,body ...)
       (for-each bind! bs) (for-each walk (append (append-map cdr bs) body))]
      [`(do ,bs ,_ ,body ...)
       (for-each bind! bs) (for-each walk (append (append-map cdr bs) (cdr f)))]
      [(? list?) (for-each walk f)]
      [_ (void)]))
  (for ([f body]) (walk f))
  acc)

;; Every call to a translated function inside FORMS, in evaluation order,
;; each with the forms that may still evaluate after it. Loops contribute
;; their whole recurring part as "after" for everything inside them.
;;[ja] body 中にある翻訳済み関数への呼び出しを評価順に集め、それぞれに
;;[ja] 「その後にまだ評価されうる式の列」を添えたリストを返す。
;;[ja] ループの中では繰り返し部分全体を後続として数える。
(define (collect-call-sites body)
  (define out '())
  ;;[ja] 呼び出し call とその後続式 laters の組を結果に積む。
  (define (visit call laters) (set! out (cons (cons call laters) out)))
  ;;[ja] 式列 forms を順に処理する。各式の後続は列の残りと laters。
  (define (seq forms laters)
    (let loop ([fs forms])
      (unless (null? fs)
        (form (car fs) (append (cdr fs) laters))
        (loop (cdr fs)))))
  ;;[ja] 1 つの式 f を形ごとに分解し、部分式へ適切な後続 laters を
  ;;[ja] 付けて下る。翻訳済み関数の呼び出しに達したら visit する。
  (define (form f laters)
    (match f
      [`(quote ,_) (void)]
      [`(let ,(? symbol? _) ,bs ,body ...)
       ;; value-position loop: its whole body may run again
       (let ([cycle body])
         (seq (map cadr (filter pair? bs)) (append cycle laters))
         (for ([b body]) (form b (append cycle laters))))]
      [`(,(or 'let 'let* 'letrec) ,bs ,body ...)
       (seq (map cadr (filter (lambda (b) (and (pair? b) (pair? (cdr b)))) bs))
            (append body laters))
       (seq body laters)]
      [`(do ,bs (,test ,res ...) ,body ...)
       (let* ([inits (map cadr (filter (lambda (b) (and (pair? b) (pair? (cdr b)))) bs))]
              [steps (append-map cddr (filter pair? bs))]
              [cycle (append (list test) res body steps)])
         (seq inits (append cycle laters))
         (for ([c cycle]) (form c (append cycle laters))))]
      [`(if ,c ,t) (form c (cons t laters)) (form t laters)]
      [`(if ,c ,t ,e) (form c (list* t e laters)) (form t laters) (form e laters)]
      [`(,(or 'when 'unless) ,c ,body ...)
       (form c (append body laters)) (seq body laters)]
      [`(cond ,clauses ...)
       (let loop ([cs clauses])
         (unless (null? cs)
           (let* ([cl (car cs)] [rest (append-map (lambda (x) x) (cdr cs))])
             (when (pair? cl)
               (if (eq? (car cl) 'else)
                   (seq (cdr cl) laters)
                   (begin (form (car cl) (append (cdr cl) rest laters))
                          (seq (cdr cl) laters)))))
           (loop (cdr cs))))]
      [`(,(or 'begin 'and 'or) ,body ...) (seq body laters)]
      [`(,(? symbol? h) ,args ...)
       (seq args laters)
       (when (hash-has-key? mutation-summary h) (visit f laters))]
      [(? list?) (seq f laters)]
      [_ (void)]))
  (seq body '())
  out)

;;[ja] 各関数の書き込み仮引数のうち、どれかの呼び出し元から結果が
;;[ja] 読まれうるものの添字集合を param-observable に計算して入れる。
;;[ja] main があればそれだけを根とし、なければ全関数を入口とみなす。
;;[ja] 呼び出し地点ごとの生存判定を不動点として繰り返す。
(define (compute-param-liveness! prog)
  (compute-mutation-summaries! prog)
  (hash-clear! param-observable)
  (define forms (match prog [`(begin ,fs ...) fs] [_ (list prog)]))
  (define defs
    (filter (lambda (f) (match f [`(define (,_ ,_ ...) ,_ ...) #t] [_ #f])) forms))
  (define others
    (filter (lambda (f) (match f [`(define ,_ ...) #f] [_ #t])) forms))
  (define fnames
    (map (lambda (d) (match d [`(define (,f ,_ ...) ,_ ...) f])) defs))
  (for ([f fnames]) (hash-set! param-observable f '()))
  (for ([f (if (memq 'main fnames) '(main) fnames)])
    (hash-set! param-observable f (hash-ref mutation-summary f '())))
  ;; static per-function facts, computed once
  (define contexts
    (append
     (for/list ([d defs])
       (match d
         [`(define (,g ,ps ...) ,body ...)
          (list g ps (locally-bound-symbols body) (aliased-symbols body)
                (collect-call-sites body))]))
     ;; top-level expressions: a pseudo-caller with no parameters and no
     ;; locals, so every vector it hands over is global and observable
     (if (null? others)
         '()
         (list (list '#%top '() (make-hasheq) (make-hasheq)
                     (collect-call-sites others))))))
  (let fix ()
    (define changed #f)
    (for ([ctx contexts])
      (match-define (list g ps locals aliased sites) ctx)
      (define g-obs (hash-ref param-observable g '()))
      (for ([site sites])
        (match-define (cons call laters) site)
        (define callee (car call))
        (define written (hash-ref mutation-summary callee '()))
        (for ([i written])
          (define a (and (< i (length (cdr call))) (list-ref (cdr call) i)))
          (when (and (symbol? a)
                     (not (memq i (hash-ref param-observable callee '())))
                     (or (hash-ref aliased a #f)
                         (ormap (lambda (l) (sexp-occurs? a l)) laters)
                         (let ([j (index-of ps a)])
                           (if j
                               (and (memq j g-obs) #t)
                               (not (hash-ref locals a #f))))))
            (hash-set! param-observable callee
                       (sort (cons i (hash-ref param-observable callee '())) <))
            (set! changed #t)))))
    (when changed (fix))))

;;[ja] 関数 f が書き込みうる仮引数の添字リストを返す。
(define (function-written-params f) (hash-ref mutation-summary f '()))
;;[ja] 関数 f の書き込みのうち呼び出し元から観測される仮引数の添字を返す。
(define (function-output-params f)  (hash-ref param-observable f '()))
;;[ja] 関数 f が書き込むが誰にも読まれない、作業領域扱いの仮引数の
;;[ja] 添字を返す。書き込み集合から観測可能な集合を引いたもの。
(define (function-scratch-params f)
  (filter (lambda (i) (not (memq i (function-output-params f))))
          (function-written-params f)))
;;[ja] 書き込みのある全関数について (名前 出力添字 作業領域添字) を
;;[ja] 名前順に並べた連想リストを返す。外部から解析結果を見るための窓口。
(define (param-liveness-alist)
  (sort (for/list ([(f w) (in-hash mutation-summary)]
                   #:unless (null? w))
          (list f (function-output-params f) (function-scratch-params f)))
        symbol<? #:key car))

;; Does STMT possibly write V? The per-name direction of the same walk,
;; used to establish that V is write-free across a span of statements.
;;[ja] 文 stmt が変数 v を書き込む可能性があるかを返す。
;;[ja] expr-mutated-params と同じ走査を、変数 1 つに絞った向きで行う。
;;[ja] ある区間で v が書き込みなしであることを示すために使う。
;; (vector-set! (vector-ref m i) j x) writes m: the root of the chain
;; (vref-root, rewrite-cxx.scm)
(define (stmt-writes? stmt v)
  (match stmt
    [`(quote ,_) #f]
    [`(set! ,x ,e) (or (eq? x v) (stmt-writes? e v))]
    [`(,(? (lambda (h) (memq h '(vector-set! set-car! set-cdr! hash-set!))) _) ,x ,es ...)
     (or (memq (alias-name v) (alias-roots x)) (stmt-writes? x v) (ormap (lambda (e) (stmt-writes? e v)) es))]
    [`(force ,e) (or (eq? (forced-root e) v) (stmt-writes? e v))]
    [`(,(? symbol? f) ,args ...)
     (or (cond
	  [(hash-ref mutation-summary f #f)
	   => (lambda (idxs)
		(ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (alias-roots (list-ref args i)))))
		       idxs))]
	  [(binding-op? f)
	   (ormap (lambda (i) (and (< i (length args)) (memq (alias-name v) (alias-roots (list-ref args i)))))
		  (binding-op-mutates f))]
	  [(memq f non-mutating-heads) #f]
	  [else (and (memq (alias-name v) (append-map alias-roots (filter symbol? args))) #t)])
	 (ormap (lambda (e) (stmt-writes? e v)) args))]
    [(? list?) (ormap (lambda (e) (stmt-writes? e v)) stmt)]
    [_ #f]))

;;[ja] ============================================================
;;[ja] 翻訳の本体(このファイルの大半は この 1 関数の内部定義)。
;;[ja] expr-org(展開済み begin 式)を受け、ヘッダ用/本体用の 2 つの
;;[ja] ポートへ C++ を書き出す。おおまかな内部地図:
;;[ja]   ・pre-cexp/post-cexp — 「式の前後に置くべき文」のスコープ別
;;[ja]     スタック。C++ の式の中に文を書けないので、named let から
;;[ja]     作った struct 定義などを一旦ここへ積み、文境界で吐き出す。
;;[ja]   ・infer-type-from-org-expr — α 変換+依存解析+型推論の呼び口
;;[ja]     (type-infer-match.scm 側。HM / relational の分岐もそこ)
;;[ja]   ・ctype/cpptype/sexp->cpptype — 推論結果の型 → C++ 型文字列
;;[ja]   ・cexp — 式の翻訳(値になるもの)
;;[ja]   ・cstat/cstat-ret — 文の翻訳(値を捨てる/return を付ける)
;;[ja]   ・clambda — λ・named let をクロージャ struct へ
;;[ja]   ・cdefs/cdeffun — トップレベル define(署名・テンプレート判定・
;;[ja]     SCM2CPP_FN 付与・-M 用の capi-add! もここ)
;;[ja] ============================================================
(define (scm2cpp-match-port expr-org
			    port-h port-c
			    )
  ;;[ja] 略記: str-a = string-append、str-j = string-join。
  (define str-a string-append)
  (define str-j string-join)
  ;;[ja] 既定の出力先。本体用ポートに向ける。
  (define port-o port-c)
  ;;[ja] 文字列 str を既定の出力ポート port-o へ書く。
  (define (pout str) (display str port-o))
  ;;[ja] 文字列 str をヘッダ用ポート port-h へ書く。
  (define (hout str) (display str port-h))
  ;;[ja] 文字列 str を本体用ポート port-c へ書く。
  (define (cout str) (display str port-c))
  ;;[ja] str の末尾にセミコロンと改行を付けてヘッダ用ポートへ書く。
  (define (hout-semi str) (fprintf port-h "~a;~n" str))
  ;;[ja] スコープごとの「式の前に置く文」「後に置く文」のスタック。
  ;;[ja] 深さは scope-level と同期し、inc-lv / dec-lv で積み降ろす。
  (define pre-cexp  (list->stack (list "")))
  (define post-cexp (list->stack (list "")))
  ;;[ja] 「今の式の前に置くべき文」を、スコープスタック pre-cexp の
  ;;[ja] 深さ lv の段に文字列として追記する。
  (define (add-pre-cexp  str [lv 0])  (stack-set-apply! pre-cexp  lv (lambda (x) (str-a x str)))) ;; (set! pre-cexp (str-a pre-cexp str)))
  ;;[ja] add-pre-cexp のセミコロンと改行を付ける版。
  (define (add-pre-cexp-semi str [lv 0])  (add-pre-cexp  (format "~a;~n" str) lv))
  ;;[ja] 「今の式の後に置くべき文」を post-cexp の深さ lv の段に追記する。
  (define (add-post-cexp str [lv 0])  (stack-set-apply! post-cexp lv (lambda (x) (str-a x str))))
  ;;[ja] add-post-cexp のセミコロンと改行を付ける版。
  (define (add-post-cexp-semi str [lv 0]) (add-post-cexp (format "~a;~n" str) lv))
  ;;[ja] 今のスコープの深さ。pre-cexp / post-cexp の段数に一致する。
  (define scope-level 0)
  ;;[ja] スコープを 1 段深くし、pre-cexp と post-cexp に新しい段を積む。
  ;;[ja] str0 と str1 はその段の初期文字列。
  (define (inc-lv [str0 ""] [str1 ""])
    (set! scope-level (+ scope-level 1))
    (stack-push! str0 pre-cexp )
    (stack-push! str1 post-cexp))
  ;;[ja] スコープを 1 段抜け、その段に溜まった後置文と前置文を
  ;;[ja] この順の 2 値で返す。呼び出し側がそれを文境界に吐き出す。
  (define (dec-lv)
    (set! scope-level (+ scope-level 1))
    (values
     (stack-pop! post-cexp)
     (stack-pop! pre-cexp)))
  ;;[ja] inc-lv してから body を評価するマクロ。
  (define-macro (begin-inc-lv . body)
   `(begin 
      (inc-lv)
      ,@body))
  ;;[ja] body を評価した後に dec-lv を呼び、body の値を返すマクロ。
  (define-macro (begin-dec-lv . body)
   (let ((begin-dev-lv-last-ret (gensym)))
     `(let ((,begin-dev-lv-last-ret (begin ,@body)))
	(dec-lv)
	,begin-dev-lv-last-ret
	)))
  ;;[ja] inc-lv、body の評価、dec-lv をこの順で行い body の値を返すマクロ。
  (define-macro (begin-inc-dev-lv . body)
   (let ((begin-inc-dev-lv-last-ret (gensym)))
     `(let ((,begin-inc-dev-lv-last-ret (begin-inc-lv ,@body)))
	(dec-lv)
	,begin-inc-dev-lv-last-ret
	)))
  ;;;; Parallel back ends, selected through SCM2CPP_PARALLEL.
  ;;;;
  ;;;; Because a named let and a do loop are emitted as an ordinary for loop
  ;;;; rather than as a closure, a directive placed in front of it is enough to
  ;;;; hand the loop to OpenMP, to an offload target or to OpenACC.
  ;;;;
  ;;;; Which loop gets it is decided by the test below rather than by taking
  ;;;; the outermost one, which is a guess and not an analysis: on a
  ;;;; coordinate descent the outermost loop is the sweep, whose iterations
  ;;;; read what the one before wrote, and annotating it produces a data race
  ;;;; -- wrong answers that differ from run to run, with no diagnostic. The
  ;;;; test is conservative in one direction only. A loop is annotated only
  ;;;; when every write it makes provably lands somewhere no other iteration
  ;;;; of that loop touches; anything the analysis does not understand counts
  ;;;; as a dependence. So a loop that could have been parallel may be left
  ;;;; alone, but an unsafe one is not annotated.
  ;;;; in-parallel-loop records whether generation is already inside an
  ;;;; annotated loop, since nesting a second directive inside the first
  ;;;; oversubscribes rather than helps.
  ;;[ja] 既に並列指示を付けたループの内側を生成中なら #t(入れ子は付けない)。
  (define in-parallel-loop #f)

  ;;[ja] 記号 s が式 e のどこかに現れるかを返す。
  ;;[ja] ループ変数への言及を調べるための小さな走査。
  (define (sym-in? s e)
    (cond [(eq? s e) #t]
          [(pair? e) (or (sym-in? s (car e)) (sym-in? s (cdr e)))]
          [else #f]))

  ;; The bound of every counted loop inside E, as written: (do ((k 0 ...))
  ;; ((= k p)) ...) contributes p. Used to recognise a row-major index.
  ;;[ja] 式 e の中にある計数 do ループの上限式をすべて集めて返す。
  ;;[ja] 行優先の添字 i*S+j の S が内側ループの上限と一致するかの判定に使う。
  (define (inner-loop-bounds e)
    (cond
      [(not (pair? e)) '()]
      [(and (eq? (car e) 'do) (pair? (cdr e)) (pair? (cddr e)))
       (append (match (car (caddr e))
                 [`(= ,_ ,b) (list b)]
                 [_ '()])
               (inner-loop-bounds (cdr e)))]
      [else (append (inner-loop-bounds (car e)) (inner-loop-bounds (cdr e)))]))

  ;; Does IDX name a different element for every value of VAR? Two shapes are
  ;; recognised: the index is the variable itself, and the row-major
  ;; (+ (* VAR S) REST) where REST does not mention VAR and S is the extent
  ;; an inner loop runs to -- which is what makes the rows disjoint.
  ;;[ja] 添字式 idx がループ変数 var の値ごとに別々の要素を指すかを返す。
  ;;[ja] 認めるのは var そのものと、行優先の (+ (* var S) rest) で S が
  ;;[ja] 内側ループの上限 bounds に含まれ rest に var が出ない形だけ。
  (define (index-injective? idx var bounds)
    (match idx
      [(? symbol? s) (eq? s var)]
      [`(+ (* ,a ,b) ,rest)
       #:when (and (not (sym-in? var rest))
                   (or (and (eq? a var) (member b bounds))
                       (and (eq? b var) (member a bounds))))
       #t]
      ;; an offset that does not mention VAR, plus VAR: (+ (* c n) i)
      [`(+ ,off ,(? symbol? s)) #:when (and (eq? s var) (not (sym-in? var off))) #t]
      [`(+ ,(? symbol? s) ,off) #:when (and (eq? s var) (not (sym-in? var off))) #t]
      [_ #f]))

  ;; Every (vector-set! V IDX _) and (set! X _) in E, with the scalars that
  ;; are bound inside E left out: those are private to one iteration.
  ;;[ja] 式 e 内の vector-set! と set! による書き込みを列挙して返す。
  ;;[ja] 各要素は (vec V IDX) か (scalar X 文) の形。e の内側で束縛された
  ;;[ja] スカラーは反復ごとに私有なので local に積んで除外する。
  (define (loop-writes e local)
    (match e
      [`(vector-set! ,v ,idx ,val)
       (append (list (list 'vec v idx)) (loop-writes val local))]
      [`(set! ,(? symbol? x) ,val)
       (append (if (memq x local) '() (list (list 'scalar x e)))
               (loop-writes val local))]
      [`(let ,(? list? bs) ,body ...)
       (let ([local* (append (filter-map (lambda (b) (and (pair? b) (car b))) bs) local)])
         (append (append-map (lambda (b) (if (pair? b) (loop-writes (cadr b) local) '())) bs)
                 (append-map (lambda (x) (loop-writes x local*)) body)))]
      [`(do ,(? list? bs) ,pred ,body ...)
       (let ([local* (append (filter-map (lambda (b) (and (pair? b) (car b))) bs) local)])
         (append-map (lambda (x) (loop-writes x local*)) body))]
      [(? list?) (append-map (lambda (x) (loop-writes x local)) e)]
      [_ '()]))

  ;; Every (vector-ref V IDX) in E.
  ;;[ja] 式 e 内の vector-ref をすべて (V IDX) の組として列挙して返す。
  ;; An element of a row, (vector-ref (vector-ref m j) i), is one read:
  ;; its row is not listed on its own, only the row's index is searched.
  (define (loop-reads e)
    (define (row-reads v)
      (match v [`(vector-ref ,w ,idx) (append (row-reads w) (loop-reads idx))] [_ '()]))
    (match e
      [`(vector-ref ,v ,idx) (cons (list v idx) (append (row-reads v) (loop-reads idx)))]
      [`(vector-set! ,v ,idx ,x) (append (row-reads v) (loop-reads idx) (loop-reads x))]
      [(? list?) (append-map loop-reads e)]
      [_ '()]))

  ;; Is X used anywhere other than as the accumulator of its own updates?
  ;; This is what separates a reduction from a scan. Both write the scalar
  ;; the same way; the scan also *reads* the running value -- (vector-set! s
  ;; i acc) -- and so needs the sum of the iterations before it, which a
  ;; reduction's per-thread partial is not. Annotating one as the other is
  ;; silent and wrong: a prefix sum came out as one thread's share.
  ;;[ja] スカラー x が、自分自身を更新する set! 以外の場所で読まれて
  ;;[ja] いるかを返す。読まれていればスキャンであって縮約ではないので、
  ;;[ja] reduction 節として扱ってはいけない。
  (define (used-outside-updates? x e)
    (cond
      [(and (pair? e) (eq? (car e) 'set!) (pair? (cdr e)) (eq? (cadr e) x))
       (match (caddr e)
         [`(,_ ,a ,b) (or (and (not (eq? a x)) (used-outside-updates? x a))
                          (and (not (eq? b x)) (used-outside-updates? x b)))]
         [other (used-outside-updates? x other)])]
      [(eq? e x) #t]
      [(pair? e) (or (used-outside-updates? x (car e))
                     (used-outside-updates? x (cdr e)))]
      [else #f]))

  ;; A scalar written only as (set! X (+ X E)), and never read apart from
  ;; that, is a sum reduction, and the directive can carry it instead of the
  ;; loop being rejected for it.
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

  ;; Effects whose order is part of the answer even though no memory is
  ;; shared. Writing to a stream is the case here: a loop that prints one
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
  ;; this analysis never sees, so a loop containing one is left alone. The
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

  ;; The names of the function being emitted that may be the vector X,
  ;; X included, as written.
  (define current-top-fn #f)
  (define (vector-class x)
    (let ([pairs (hash-ref same-vector current-top-fn '())])
      (let grow ([seen (alias-roots x)])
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
      (define (names bs) (filter-map (lambda (b) (and (pair? b) (car b))) bs))
      (match e
	[(? symbol?) (hit? e)]
	[(? (lambda (x) (not (pair? x)))) #f]
	[`(quote ,_) #f]
	[`(,(or 'vector-ref 'vector-length 'vector-set!) ,(? symbol?) ,rest ...) (all rest)]
	[`(,(or 'let 'let* 'letrec) ,(? list? bs) ,body ...)
	 (or (all (append-map (lambda (b) (if (pair? b) (cdr b) '())) bs))
	     (all body (append (names bs) local)))]
	;; a named let calls itself, and is walked like a loop
	[`(let ,(? symbol? f) ,(? list? bs) ,body ...)
	 (or (all (append-map (lambda (b) (if (pair? b) (cdr b) '())) bs))
	     (all body (cons (cons 'loop f) (append (names bs) local))))]
	[`(,(or 'let 'lambda 'delay 'make-promise) ,_ ...) #t]
	[`(do ,(? list? bs) ,pred ,body ...)
	 (let ([l (append (names bs) local)])
	   (or (all (append-map (lambda (b) (if (pair? b) (cdr b) '())) bs) l)
	       (all pred l) (all body l)))]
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
  (define loop-safe-heads
    '(vector vector-set! round truncate ceiling gcd lcm integer? modulo else
      bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift))

  ;; Can two writes into one vector, each landing on its own element per
  ;; iteration, meet across iterations?  Not when the index is the same,
  ;; nor when both stay in the iteration's own row of one stride.
  ;; and not VAR and (+ VAR BOUND).
  (define (writes-apart? i1 i2 var bound)
    (define (up? i)
      (and bound (or (equal? i `(+ ,var ,bound)) (equal? i `(+ ,bound ,var)))))
    (define (stride i)
      (match i
	[`(+ (* ,a ,b) ,_) (cond [(eq? a var) b] [(eq? b var) a] [else #f])]
	[_ #f]))
    (or (equal? i1 i2)
	(and (eq? i1 var) (up? i2))
	(and (eq? i2 var) (up? i1))
	(and (stride i1) (equal? (stride i1) (stride i2)))))

  ;; the names bound or assigned inside E: not the same in every iteration
  (define (varying-names e)
    (match e
      [`(,(or 'let 'let* 'letrec 'do) ,(? list? bs) ,rest ...)
       (append (filter-map (lambda (b) (and (pair? b) (car b))) bs)
	       (append-map varying-names bs) (append-map varying-names rest))]
      [`(set! ,(? symbol? x) ,v) (cons x (varying-names v))]
      [(? list?) (append-map varying-names e)]
      [_ '()]))

  ;; Can the loop over VAR with body E run its iterations in any order?
  ;; Returns #f, or the list of reduction clauses needed (possibly empty).
  ;;[ja] ループ変数 var、本体 e のループの各反復を任意の順で実行できるか
  ;;[ja] を判定する。入出力や不明な書き込みがなく、書く要素が反復ごとに
  ;;[ja] 単射で、書いた配列を別添字で読まず、反復をまたぐスカラーが
  ;;[ja] 縮約に限られるとき、必要な reduction 節の文字列リストを返す。
  ;; BOUND: the expression B when the loop runs VAR from 0 up to B, else
  ;; #f.  It tells (+ (* j B) VAR) apart for every j, and VAR from
  ;; (+ VAR B).
  (define (loop-bound bindings pred)
    (match (list bindings pred)
      [(list (list* (list v 0 `(+ ,v2 1)) _) (cons `(,(or '= '>=) ,v3 ,b) _))
       (and (eq? v v2) (eq? v v3) b)]
      [_ #f]))
  (define (loop-independent? var e [bound #f])
    (let* ([bounds (inner-loop-bounds e)]
           [bound (and bound (not (sexp-has? bound (cons var (varying-names e)))) bound)]
           [writes (loop-writes e '())]
           [vec-writes (filter (lambda (w) (eq? (car w) 'vec)) writes)]
           [scalar-names (remove-duplicates
                          (map cadr (filter (lambda (w) (eq? (car w) 'scalar)) writes)))]
           [reductions (map (lambda (x)
                              (cons x (and (not (used-outside-updates? x e))
                                           (reduction-op writes x))))
                            scalar-names)])
      (and
       ;; Order-observable effects, and writes this analysis cannot see.
       (not (does-io? e))
       (not (calls-mutating-function? e))
       (not (hidden-access? e (remove-duplicates
			       (append-map (lambda (w) (vector-class (cadr w))) vec-writes))))
       ;; OFF in (+ OFF VAR) must be one value for the whole loop: with
       ;; an inner loop's counter there, (+ i j) is one element for
       ;; several i.
       (let ([varying (varying-names e)])
	 (andmap (lambda (w)
		   (match (caddr w)
		     ;; REST is taken for a place in the row, but not a
		     ;; multiple of something that varies: (* 2 j) leaves it
		     [`(+ (* ,a ,b) ,rest)
		      #:when (or (and (eq? a var) (member b bounds))
				 (and (eq? b var) (member a bounds)))
		      (let in-row ([t rest])
			(match t
			  [`(+ ,x ,y) (and (in-row x) (in-row y))]
			  [`(* ,_ ...) (not (ormap (lambda (x) (memq x varying)) (flatten-symbols t)))]
			  [_ #t]))]
		     [`(+ ,a ,b)
		      (let ([varies? (lambda (t)
				       (ormap (lambda (x) (memq x varying)) (flatten-symbols t)))])
			;; a term that varies must be a multiple of BOUND
			(let term ([t (if (eq? b var) a b)])
			  (or (not (varies? t))
			      (match t
				[`(+ ,x ,y) (and (term x) (term y))]
				[`(* ,x ,y) (and bound (not (varies? bound))
						 (or (equal? x bound) (equal? y bound)))]
				[_ #f]))))]
		     [_ #t]))
		 vec-writes))
       ;; Two writes into one vector must not meet either.
       (andmap (lambda (w1)
		 (let ([c (vector-class (cadr w1))])
		   (andmap (lambda (w2)
			     (or (eq? w1 w2)
				 (not (memq (alias-name (vref-root (cadr w2))) c))
				 (writes-apart? (caddr w1) (caddr w2) var bound)))
			   vec-writes)))
	       vec-writes)
       ;; A row bound by a let is its array's row (row-alias-root): a
       ;; write through it, or a write to an array whose rows the loop
       ;; reads through one, is a write this test cannot place.
       (let ([aliases (filter (lambda (x) (hash-ref row-alias-root x #f))
                              (remove-duplicates (map alias-name (flatten-symbols e))))])
         (or (null? aliases)
             (let ([roots (append-map alias-roots aliases)])
               (not (ormap (lambda (w)
                             (let ([v (cadr w)])
                               (or (memq (alias-name (vref-root v)) aliases)
                                   (ormap (lambda (r) (memq r roots)) (alias-roots v)))))
                           vec-writes)))))
       ;; Every element written must belong to this iteration alone.
       (andmap (lambda (w) (index-injective? (caddr w) var bounds)) vec-writes)
       ;; And an array this loop writes must not be read at some other index,
       ;; which would be another iteration's element.
       (andmap (lambda (r)
                 (let ([v (car r)] [idx (cadr r)])
                   (andmap (lambda (w) (or (and (not (eq? (cadr w) v))
						;; two rows of one array may be one row
						(not (and (or (pair? v) (pair? (cadr w)))
							  (eq? (vref-root v) (vref-root (cadr w)))))
						(not (memq (alias-name (vref-root v))
							   (remq (alias-name (vref-root (cadr w)))
								 (vector-class (cadr w))))))
                                           ;; the last index tells the iterations
                                           ;; apart, whichever row it is in
                                           (and (eq? (vref-root v) (vref-root (cadr w)))
						(= (vref-depth v) (vref-depth (cadr w)))
						(equal? (caddr w) idx))))
                           vec-writes)))
               (loop-reads e))
       ;; A scalar carried across iterations is a dependence unless it is a
       ;; reduction the directive can express.
       (andmap cdr reductions)
       (map (lambda (r) (format "reduction(~a:~a)" (cdr r) (cname (car r)))) reductions))))

  ;; How many iterations, as written, for the profitability guard. A loop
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
         (append (filter-map (lambda (b) (and (pair? b) (car b))) bs) (append-map binders rest))]
        [(? list?) (append-map binders e)]
        [_ '()]))
    (define (first-loop e)
      (match e
        [`(do ,(? list? bs) ,(? pair? pred) ,_ ...) (loop-trip-count bs pred)]
        [`(let ,(? list? _) ,rest ...) (ormap first-loop rest)]
        [`(begin ,rest ...) (ormap first-loop rest)]
        [_ #f]))
    (let ([w (ormap first-loop body)] [bound (cons var (binders body))])
      (if (and w (not (ormap (lambda (s) (sym-in? s w)) bound))) w 1)))

  ;; Threads are not free: spawning them costs microseconds and a short loop
  ;; is over in nanoseconds. When the count is a literal the decision is made
  ;; here; when it is a variable the pragma carries an if clause and the
  ;; runtime decides, which is the only way to serve one kernel called with
  ;; both a hundred and a hundred thousand columns.
  ;;[ja] 並列化する価値があるとみなす最小反復回数を返す。
  ;; The default is the work of a 256 x 256 loop nest: below it the
  ;; fork costs more than it saves once the cores are busy (a loop of
  ;; 5000 run every SMO iteration took the fit from 0.4 s to 43 s on a
  ;; loaded machine at 1024).
  ;;[ja] 環境変数 SCM2CPP_OMP_MIN で上書きでき、既定は 65536(256 x 256 の仕事量)。
  (define (omp-min-trip)
    (let ([s (getenv "SCM2CPP_OMP_MIN")])
      (or (and s (string->number s)) 65536)))

  ;;[ja] do ループの直前に置く並列化ディレクティブの文字列を返す。
  ;;[ja] SCM2CPP_PARALLEL が omp/gpu/acc のいずれかで、既に並列ループの
  ;;[ja] 内側でなく、loop-independent? が通り、反復回数が閾値以上のとき
  ;;[ja] だけ非空。回数が変数なら if 節を付けて実行時に判断させる。
  ;;[ja] omp では if 節の代わりに条件の C 式を返し、呼び出し側がループを 2 通り書く。
;;[ja] omp の指示には num_threads(scm2cpp::omp_team()) を付ける。チームは
  ;;[ja] 物理コア数まで(scm2cpp.hpp、CHANGES.ja.md 172)。
  ;; Returns (cons DIRECTIVE COND): DIRECTIVE the line to put before the
  ;; loop ("" for none), COND #f or the C condition under which the
  ;; directive pays.  For omp the condition is not an if clause: a loop
  ;; under a directive whose if is false still runs through the outlined
  ;; function, its reductions through memory, and that cost a serial PCA
  ;; a fifth of its time; the caller writes the loop twice instead,
  ;; if (COND) { directive loop } else { loop }.
  (define (parallel-pragma bindings pred body)
    (let ([m (getenv "SCM2CPP_PARALLEL")])
      (if (or in-parallel-loop (not m) (string=? m "thrust") (not (pair? bindings)))
          (cons "" #f)
          (let* ([var (car (car bindings))]
                 [carried (filter (lambda (b) (sym-in? (car b) (caddr b)))
                                  (cdr bindings))]
                 [clauses (and (null? carried) (loop-independent? var `(begin ,@body) (loop-bound bindings pred)))]
                 [trip (loop-trip-count bindings pred)]
                 [inner (inner-work var body)]
                 [work (cond [(not trip) #f]
                             [(equal? inner 1) trip]
                             [(and (number? trip) (number? inner)) (* trip inner)]
                             [else `(* ,trip ,inner)])])
            (cond
              [(not clauses) (cons "" #f)]
              ;; a count it cannot read gets no directive: an unguarded one
              ;; forks threads for every call, however short the loop
              [(not work) (cons "" #f)]
              [(and (number? work) (< work (omp-min-trip))) (cons "" #f)]
              [else
               (let* ([cnd (and (not (number? work))
                                (format "~a > ~a" (cexp work) (omp-min-trip)))]
                      [guard (if (or (not cnd) (string=? m "omp")) "" (format " if(~a)" cnd))]
                      [extra (if (null? clauses) "" (string-append " " (string-join clauses " ")))]
                      [dir (cond
                             ;; the team is the runtime's (scm2cpp.hpp): OpenMP's own
                             ;; default, one thread per logical CPU, loses to one
                             ;; per physical core as soon as the machine is busy
                             [(string=? m "omp") "#pragma omp parallel for num_threads(scm2cpp::omp_team())"]
                             [(string=? m "gpu") "#pragma omp target teams distribute parallel for"]
                             [(string=? m "acc") "#pragma acc parallel loop"]
                             [else #f])])
                 (if dir
                     (cons (format "~n~a~a~a~n" dir extra guard) (and (string=? m "omp") cnd))
                     (cons "" #f)))])))))
;;;; --cuda (SCM2CPP_PARALLEL=cuda): a loop the dependence test above
  ;;;; accepts, whose body only computes on scalars and array elements, is
  ;;;; emitted as a CUDA kernel -- one thread per iteration, a sum reduction
  ;;;; through atomicAdd -- launched when the trip count reaches
  ;;;; scm2cpp::cu::min_trip(), the host loop otherwise.  Arrays live on the
  ;;;; device across statements (scm2cpp-cuda.hpp): a device statement takes
  ;;;; cu::dev(a) and marks what it writes; in a function that reaches a
  ;;;; device statement, every other statement is bracketed by
  ;;;; cu::need_host for the arrays it mentions and cu::wrote_host for the
  ;;;; ones it may write.  A statement that only contains device statements
  ;;;; (a loop around them, a call to such a function) is not bracketed as
  ;;;; a whole: its parts are.
  ;;[ja] --cuda: 依存解析を通り、本体がスカラーと配列要素だけを計算するループを
  ;;[ja] CUDA カーネルとして出す(1 反復 1 スレッド、和の縮約は atomicAdd)。
  ;;[ja] 配列は文をまたいでデバイスに置き、ホストの文の前後で同期する。
  (define (cuda-mode?) (equal? (getenv "SCM2CPP_PARALLEL") "cuda"))
  (define cuda-sync-active #f)
  (define in-cuda-kernel #f)
  (define cuda-suppress #f)
  ;; the loop bodies being emitted as their host fallback, by identity
  (define cuda-host-forced (make-hasheq))
  (define cuda-kernel-count 0)
  (define cuda-device-ops '(blas-gemm! blas-gemv! blas-syrk! blas-gemm-batched!))
  (define cuda-scalar-ops
    '(+ - * / < > <= >= = not and or abs sqrt exp log sin cos tan atan floor expt
      exact->inexact inexact->exact remainder quotient modulo max min zero? negative?
      positive? if begin cond when unless else let do set! vector-ref vector-set!))

  ;; The program's functions, by name: (params . body).
  (define cuda-fn-table
    (let ([h (make-hasheq)])
      (for ([f (match expr-org [`(begin ,fs ...) fs] [_ (list expr-org)])])
        (match f
          [`(define (,F ,ps ...) ,body ...) (hash-set! h F (cons ps body))]
          [_ (void)]))
      h))

  ;; Only scalars and array elements, the operations the device has, and
  ;; calls to functions in DEV.
  (define (cuda-kernel-ok? e dev)
    (match e
      [(? number?) #t]
      [(? boolean?) #t]
      [(? symbol?) #t]
      [`(vector-ref ,(? symbol?) ,i) (cuda-kernel-ok? i dev)]
      [`(vector-set! ,(? symbol?) ,i ,v) (and (cuda-kernel-ok? i dev) (cuda-kernel-ok? v dev))]
      [`(set! ,(? symbol?) ,v) (cuda-kernel-ok? v dev)]
      [`(let ,(? list? bs) ,body ...)
       (and (andmap (lambda (b) (and (pair? b) (pair? (cdr b))
                                     (not (and (pair? (cadr b))
                                               (memq (car (cadr b)) '(make-vector make-list vector))))
                                     (cuda-kernel-ok? (cadr b) dev)))
                    bs)
            (andmap (lambda (x) (cuda-kernel-ok? x dev)) body))]
      [`(do ,(? list? bs) ,pred ,body ...)
       (and (andmap (lambda (b) (and (pair? b) (andmap (lambda (x) (cuda-kernel-ok? x dev)) (cdr b)))) bs)
            (andmap (lambda (x) (cuda-kernel-ok? x dev)) pred)
            (andmap (lambda (x) (cuda-kernel-ok? x dev)) body))]
      [`(,(? symbol? f) ,args ...)
       (and (or (memq f cuda-scalar-ops) (memq f dev))
            (andmap (lambda (x) (cuda-kernel-ok? x dev)) args))]
      [_ #f]))

  ;; A function the device may call: its parameters are never indexed or
  ;; passed on as arrays, and its body is kernel material.
  (define (cuda-uses-as-array? p e)
    (match e
      [`(,(or 'vector-ref 'vector-set! 'vector-length) ,(? symbol? v) ,_ ...) (or (eq? v p) (ormap (lambda (x) (cuda-uses-as-array? p x)) (cddr e)))]
      [(? pair?) (ormap (lambda (x) (cuda-uses-as-array? p x)) e)]
      [_ #f]))
  (define cuda-device-fns-cache #f)
  (define (cuda-device-fns)
    (or cuda-device-fns-cache
        (let loop ([dev '()])
          (let ([new (for/list ([(F d) cuda-fn-table]
                                #:when (and (not (memq F dev))
                                            (not (eq? F 'main))
                                            (not (ormap (lambda (p) (cuda-uses-as-array? p (cdr d))) (car d)))
                                            (andmap (lambda (x) (cuda-kernel-ok? x (cons F dev))) (cdr d))))
                       F)])
            (if (null? new)
                (begin (set! cuda-device-fns-cache dev) dev)
                (loop (append new dev)))))))

  ;; The shape a kernel takes: one counted variable, (= v N) or (>= v N).
  (define (cuda-loop-shape bindings pred)
    (match (list bindings pred)
      [(list (list (list v start `(+ ,v2 1))) (list `(,(or '= '>=) ,v3 ,N)))
       #:when (and (eq? v v2) (eq? v v3))
       (list v start N)]
      [_ #f]))

  ;; The scalars written in E that E does not bind: its reductions.
  (define (cuda-reductions e)
    (remove-duplicates
     (map cadr (filter (lambda (w) (eq? (car w) 'scalar)) (loop-writes e '())))))

  ;; The syntactic part of the test, usable on the source (no types).
  (define (cuda-kernel-shape? bindings pred E)
    (let ([sh (cuda-loop-shape bindings pred)])
      (and sh
           (not (and (number? (caddr sh)) (< (caddr sh) 4096)))
           (cuda-kernel-ok? `(begin ,@E) (cuda-device-fns))
           (let ([body `(begin ,@E)])
             (and (loop-independent? (car sh) body (loop-bound bindings pred))
                  (andmap (lambda (x) (eq? (reduction-op (loop-writes body '()) x) '+))
                          (cuda-reductions body)))))))

  ;; A function that reaches a device statement: a product of the array
  ;; algebra, a kernel loop, or a call to such a function.
  (define (cuda-has-device? e active)
    (match e
      [`(,(? symbol? f) ,args ...)
       #:when (or (memq f cuda-device-ops) (memq f active))
       #t]
      [`(do ,(? list? bs) ,(? list? pred) ,E ...)
       (or (cuda-kernel-shape? bs pred E) (ormap (lambda (x) (cuda-has-device? x active)) E))]
      [(? pair?) (ormap (lambda (x) (cuda-has-device? x active)) e)]
      [_ #f]))
  (define cuda-active-cache #f)
  (define (cuda-active-fns)
    (or cuda-active-cache
        (let loop ([act '()])
          (let ([new (for/list ([(F d) cuda-fn-table]
                                #:when (and (not (memq F act))
                                            (ormap (lambda (x) (cuda-has-device? x act)) (cdr d))))
                       F)])
            (if (null? new)
                (begin (set! cuda-active-cache act) act)
                (loop (append new act)))))))

  ;; The free symbols of E (not bound inside it), call heads left out.
  (define (cuda-free-syms e bound)
    (match e
      [(? symbol? s) (if (memq s bound) '() (list s))]
      [`(let ,(? list? bs) ,body ...)
       (let ([nb (append (filter-map (lambda (b) (and (pair? b) (car b))) bs) bound)])
         (append (append-map (lambda (b) (if (pair? b) (cuda-free-syms (cadr b) bound) '())) bs)
                 (append-map (lambda (x) (cuda-free-syms x nb)) body)))]
      [`(do ,(? list? bs) ,pred ,body ...)
       (let ([nb (append (filter-map (lambda (b) (and (pair? b) (car b))) bs) bound)])
         (append (append-map (lambda (b) (if (pair? b) (cuda-free-syms (cadr b) bound) '())) bs)
                 (append-map (lambda (b) (if (and (pair? b) (pair? (cddr b))) (cuda-free-syms (caddr b) nb) '())) bs)
                 (append-map (lambda (x) (cuda-free-syms x nb)) pred)
                 (append-map (lambda (x) (cuda-free-syms x nb)) body)))]
      [`(quote ,_) '()]
      [`(,(? symbol? f) ,args ...) (append-map (lambda (x) (cuda-free-syms x bound)) args)]
      [(? pair?) (append-map (lambda (x) (cuda-free-syms x bound)) e)]
      [_ '()]))

  (define (cuda-type v)
    (with-handlers ([(lambda (x) #t) (lambda (x) #f)]) (vtype v)))
  (define (cuda-array? v)
    (let ([t (cuda-type v)]) (and t (container-type? t))))
  (define (cuda-elem-cpptype v)
    (match (cuda-type v)
      [`(,(or 'make-vector 'make-list) ,_ ,T) (let ([c (cpptype-elem T)]) (and (member c '("double" "int")) c))]
      [_ #f]))
  (define (cuda-scalar-cpptype v)
    (let ([t (cuda-type v)])
      (and t (not (container-type? t))
           (let ([c (cpptype t)]) (and (member c '("double" "int" "long" "std::int64_t" "bool")) c)))))

  ;; The arrays E mentions and the ones it may write (vector-set! targets,
  ;; and the arguments a called function's mutation summary says it writes).
  (define (cuda-arrays-in e)
    (remove-duplicates (filter cuda-array? (cuda-free-syms e '()))))
  (define (row-root x)		; m of m, (vector-ref m i), (vector-ref (vector-ref m i) j)
    (match x
      [(? symbol?) x]
      [`(vector-ref ,y ,_) (row-root y)]
      [_ #f]))
  (define (cuda-written-in e)
    (remove-duplicates
     (filter cuda-array?
             (let walk ([e e])
               (match e
                 ;; a write to a row is a write to the array that holds it
                 [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
                  #:when (row-root tgt)
                  (cons (row-root tgt) (append (walk tgt) (append-map walk rest)))]
                 [`(,(? symbol? f) ,args ...)
                  (append (let ([idx (hash-ref mutation-summary f '())])
                            (filter-map (lambda (i) (and (< i (length args)) (row-root (list-ref args i))))
                                        idx))
                          (append-map walk args))]
                 [(? pair?) (append-map walk e)]
                 [_ '()])))))

  ;; The kernel plan of a loop, or #f: (v start N arrays written scalars reductions).
  (define cuda-plan-cache (make-hasheq))
  (define (cuda-kernel-plan bindings pred E)
    (and (cuda-mode?) (not in-cuda-kernel) (not cuda-suppress) (not in-parallel-loop)
         (not (hash-ref cuda-host-forced E #f))
         (cuda-kernel-shape? bindings pred E)
         (let* ([sh (cuda-loop-shape bindings pred)]
                [v (car sh)]
                [body `(begin ,@E)]
                [reds (cuda-reductions body)]
                [free (remove-duplicates
                       (filter (lambda (s) (not (or (eq? s v) (memq s reds)
                                                    (hash-ref cuda-fn-table s #f))))
                               (cuda-free-syms body '())))]
                [arrays (filter cuda-array? free)]
                [scalars (filter (lambda (s) (not (cuda-array? s))) free)])
           (and (andmap cuda-elem-cpptype arrays)
                (andmap cuda-scalar-cpptype scalars)
                (andmap (lambda (r) (equal? (cuda-scalar-cpptype r) "double")) reds)
                (cuda-scalar-cpptype v)
                (list v (cadr sh) (caddr sh) arrays (cuda-written-in body) scalars reds)))))

  (define (cuda-calls str-fn vs)
    (apply str-a (map (lambda (a) (format "scm2cpp::cu::~a(~a);~n" str-fn (cname a))) vs)))

  ;; The kernel for the loop of PLAN (its definition goes before the
  ;; function), and the launch, with the host loop below the threshold.
  (define (cuda-kernel-code plan bindings pred E host-loop-thunk)
    (match plan
      [(list v start N arrays written scalars reds)
       (c-includes-add "\"scm2cpp-cuda.hpp\"")
       (set! cuda-kernel-count (+ cuda-kernel-count 1))
       (let* ([kname (format "scm2cpp_k~a" cuda-kernel-count)]
              [params (append
                       (map (lambda (a) (format "~a~a* ~a" (if (memq a written) "" "const ")
                                                (cuda-elem-cpptype a) (cname a)))
                            arrays)
                       (map (lambda (s) (format "~a ~a" (cuda-scalar-cpptype s) (cname s))) scalars))]
              [kbody (let ([saved-k in-cuda-kernel] [saved-p in-parallel-loop] [saved-s cuda-sync-active])
                       (set! in-cuda-kernel #t) (set! in-parallel-loop #t) (set! cuda-sync-active #f)
                       (let ([r (cstat-semi `(begin ,@E))])
                         (set! in-cuda-kernel saved-k) (set! in-parallel-loop saved-p)
                         (set! cuda-sync-active saved-s)
                         r))]
              [kdef (format "static __global__ void ~a(long scm2cpp_cnt, ~a scm2cpp_lo~a, double* scm2cpp_red) {~n  long scm2cpp_t = blockIdx.x * (long)blockDim.x + threadIdx.x;~n  if (scm2cpp_t >= scm2cpp_cnt) return;~n  ~a ~a = scm2cpp_lo + (~a)scm2cpp_t;~n~a  {~a}~n~a}~n"
                            kname (cuda-scalar-cpptype v)
                            (apply str-a (map (lambda (x) (str-a ", " x)) params))
                            (cuda-scalar-cpptype v) (cname v) (cuda-scalar-cpptype v)
                            (apply str-a (map (lambda (r) (format "  double ~a = 0.0;~n" (cname r))) reds))
                            kbody
                            (apply str-a (for/list ([r reds] [k (in-naturals)])
                                           (format "  scm2cpp::cu::atomic_add(scm2cpp_red + ~a, ~a);~n" k (cname r)))))]
              [args (append (map (lambda (a) (format "scm2cpp::cu::dev(~a)" (cname a))) arrays)
                            (map cname scalars))])
         (add-pre-cfun kdef)
         (format "{ long scm2cpp_cnt = (long)(~a) - (long)(~a);~nif (scm2cpp_cnt >= scm2cpp::cu::min_trip()) {~ndouble* scm2cpp_red = scm2cpp::cu::reduction_slots(~a);~n~a<<<(unsigned)((scm2cpp_cnt + 255) / 256), 256>>>(scm2cpp_cnt, ~a~a, scm2cpp_red);~nscm2cpp::cu::launched(\"~a\");~n~a~a} else {~n~a~a~a}~n}"
                 (cexp N) (cexp start) (max 1 (length reds))
                 kname (cexp start) (apply str-a (map (lambda (x) (str-a ", " x)) args)) kname
                 (cuda-calls "wrote_dev" written)
                 (apply str-a (for/list ([r reds] [k (in-naturals)])
                                (format "~a = ~a + scm2cpp::cu::reduction_value(scm2cpp_red, ~a);~n"
                                        (cname r) (cname r) k)))
                 ;; the host loop: bracketed as a whole when nothing in it
                 ;; runs on the device, statement by statement otherwise
                 ;; (an inner loop may still be a kernel)
                 (let ([inner-dev (begin (hash-set! cuda-host-forced E #t)
                                         (begin0 (ormap cuda-contains-device? E)
                                                 (hash-remove! cuda-host-forced E)))])
                   (if inner-dev "" (cuda-calls "need_host" arrays)))
                 (host-loop-thunk)
                 (if (begin (hash-set! cuda-host-forced E #t)
                            (begin0 (ormap cuda-contains-device? E)
                                    (hash-remove! cuda-host-forced E)))
                     ""
                     (cuda-calls "wrote_host" written))))]))

  ;; How a statement takes part in a device function.
  (define (cuda-device-stmt? s)
    (match s
      [`(,(? symbol? f) ,_ ...) #:when (memq f cuda-device-ops) #t]
      [`(do ,(? list? bs) ,(? list? pred) ,E ...) (and (cuda-kernel-plan bs pred E) #t)]
      [_ #f]))
  (define (cuda-contains-device? s)
    (or (cuda-device-stmt? s)
        (match s
          [`(,(? symbol? f) ,args ...)
           #:when (memq f (cuda-active-fns))
           #t]
          [(? pair?) (ormap cuda-contains-device? s)]
          [_ #f])))
  ;; The parts of a statement that run on the host before its body.
  (define (cuda-header-arrays s)
    (match s
      [`(let ,(? list? bs) ,_ ...) (cuda-arrays-in (map (lambda (b) (if (pair? b) (cadr b) b)) bs))]
      [`(do ,(? list? bs) ,pred ,_ ...) (cuda-arrays-in (list bs pred))]
      [`(if ,c ,_ ...) (cuda-arrays-in c)]
      [`(,(or 'when 'unless) ,c ,_ ...) (cuda-arrays-in c)]
      [_ '()]))
  ;; Bracket the statement S, whose translation THUNK produces; TAIL says
  ;; it is the function's last (nothing may follow a return).
  (define (cuda-wrap s thunk tail)
    (cond
      [(not (and (cuda-mode?) cuda-sync-active (not in-cuda-kernel))) (thunk)]
      [(cuda-device-stmt? s) (thunk)]
      [(cuda-contains-device? s)
       (str-a (cuda-calls "need_host" (cuda-header-arrays s)) (thunk))]
      [else
       (c-includes-add "\"scm2cpp-cuda.hpp\"")
       (let* ([arrs (cuda-arrays-in s)]
              [wr (if tail '() (filter (lambda (a) (memq a arrs)) (cuda-written-in s)))]
              [pre (cuda-calls "need_host" arrs)])
         (set! cuda-sync-active #f)
         (let ([r (thunk)])
           (set! cuda-sync-active #t)
           (str-a pre r (cuda-calls "wrote_host" wr))))]))

  ;;;; The Thrust back end does not annotate the loop but replaces it. Two
  ;;;; shapes are recognised, both written as an accumulator over a vector:
  ;;;; a running sum written back elementwise is a scan, and one that is not
  ;;;; written back is a reduction.
  ;;[ja] 環境変数 SCM2CPP_PARALLEL が thrust に設定されているかを返す。
  (define (thrust-mode?) (equal? (getenv "SCM2CPP_PARALLEL") "thrust"))
  ;; the vectors that are handed whole to something: neither device
  ;; vectors (thrust) nor plain arrays (gpu), but what the functions take
  (define thrust-host-vars (make-hasheq))
  ;;;; The integral-image rewrite, selected through SCM2CPP_INTEG.
  ;;;;
  ;;;; The value is either "auto", applying the rewrite wherever a box-sum
  ;;;; nest of any rank is recognised, or a space-separated list of NAME or
  ;;;; NAME:RANK tokens naming the arrays it may be applied to. NAME alone
  ;;;; matches at whichever rank the nest is actually found; NAME:RANK
  ;;;; additionally asserts what that rank ought to be, and is rejected if
  ;;;; the nest found does not match it. The names are hints: they may be
  ;;;; written by hand, or proposed by a language model (--llm-hints), and a
  ;;;; hint on an array whose loop nest does not match the shape is simply
  ;;;; never used. The rewrite is valid when every write to the array
  ;;;; precedes the nest, which the recogniser cannot see; that is what the
  ;;;; hint asserts.
  ;;[ja] 環境変数 SCM2CPP_INTEG を読んで積分画像化のヒントを返す。
  ;;[ja] 未設定なら空リスト、auto なら記号 auto、それ以外は
  ;;[ja] (配列名 . 階数か#f) の連想リスト。
  (define (integ-hints)
    (let ([m (getenv "SCM2CPP_INTEG")])
      (cond [(not m) '()]
	    [(string=? m "auto") 'auto]
	    [else (map (lambda (tok)
			 (let ([parts (string-split tok ":")])
			   (cons (string->symbol (car parts))
				 (and (pair? (cdr parts)) (string->number (cadr parts))))))
		       (string-split m))])))
  ;; The hint names arrays as they appear in the source, but by the time
  ;; the nest is matched alpha conversion may have renamed the symbol (a
  ;; local x alongside some function's parameter x, say), so compare on the
  ;; original name that orgn recovers.
  ;;[ja] 配列 v の階数 rank の入れ子に積分画像化を適用してよいかを返す。
  ;;[ja] auto なら常に真。名前指定なら α 変換前の元の名前でも照合し、
  ;;[ja] 階数が指定されていればそれも一致することを要求する。
  (define (integ-hinted? v rank)
    (let ([h (integ-hints)])
      (cond [(eq? h 'auto) #t]
	    [(list? h) (let ([e (or (assq v h) (assq (orgn v) h))])
			 (and e (or (not (cdr e)) (= (cdr e) rank))))]
	    [else #f])))
  ;; The element type for the template argument, taken from the literal that
  ;; initialises the accumulator: an exact zero accumulates ints, an inexact
  ;; one doubles.
  ;;[ja] 累積変数の初期リテラル z から表の要素型を決める。
  ;;[ja] 非正確な実数なら double、それ以外は int。
  (define (integ-elem-type z)
    (if (and (real? z) (inexact? z)) "double" "int"))
  ;; The rank-n box-sum-from-origin nest, generalising
  ;;   (do ((i 0 (+ i 1))) ((= i n))
  ;;     (do ((j 0 (+ j 1))) ((= j n))
  ;;       (let ((acc 0))
  ;;         (do ((a 0 (+ a 1))) ((= a (+ i 1)))
  ;;           (do ((b 0 (+ b 1))) ((= b (+ j 1)))
  ;;             (set! acc (+ acc (vector-ref v (+ (* a n) b))))))
  ;;         (vector-set! s (+ (* i n) j) acc))))
  ;; to n output loops (i, j, ...) and n matching accumulation loops (a, b,
  ;; ...), one pair per axis, each accumulation loop k bounded by (+ Ik 1)
  ;; where Ik is the output loop at the same position. n is discovered from
  ;; the nest itself, not told to the recogniser: peeling stops as soon as
  ;; the (let ((acc 0)) ...) at the centre is found. The two axes need not
  ;; share a size; only that v and s are indexed by the same row-major
  ;; flattening of the same n indices with the same per-axis sizes.
  ;;
  ;; Peel one output loop layer; returns (values I N body) or (values #f #f #f).
  ;;[ja] 出力側の do ループを 1 層剥がし、ループ変数・上限・本体の 3 値を
  ;;[ja] 返す。0 から 1 ずつ増やして = で止まる 1 変数の形だけを認める。
  (define (integ-peel-output expr)
    (match expr
      [`(do ((,I 0 (+ ,I2 1))) ((= ,I3 ,N)) ,B)
       #:when (and (eq? I I2) (eq? I I3))
       (values I N B)]
      [_ (values #f #f #f)]))
  ;; Peel one accumulation loop bounded by (+ IK 1); returns (values A body) or (values #f #f).
  ;;[ja] 累積側の do ループを 1 層剥がす。上限が対応する出力ループ変数
  ;;[ja] IK に 1 を足した形であることを要求し、ループ変数と本体を返す。
  (define (integ-peel-accum expr IK)
    (match expr
      [`(do ((,A 0 (+ ,A2 1))) ((= ,A3 (+ ,IK2 1))) ,B)
       #:when (and (eq? A A2) (eq? A A3) (eq? IK2 IK))
       (values A B)]
      [_ (values #f #f)]))
  ;; Peel one accumulation loop per entry of Is, in the same order; returns
  ;; (values (list A ...) final-form) or (values #f #f).
  ;;[ja] 出力ループ変数の列 Is と同じ順に累積ループを 1 層ずつ剥がし、
  ;;[ja] 累積ループ変数の列と最内の式を返す。途中で形が崩れれば #f #f。
  (define (integ-peel-accums body Is)
    (if (null? Is)
	(values '() body)
	(let-values ([(A rest) (integ-peel-accum body (car Is))])
	  (if (not A) (values #f #f)
	      (let-values ([(As final) (integ-peel-accums rest (cdr Is))])
		(if (not As) (values #f #f) (values (cons A As) final)))))))
  ;; The operator catalogue: which folds may take the table route at
  ;; all, what identity each demands at the centre, which C++ tag
  ;; carries it, and which class it falls in. + keeps the historical
  ;; integral_image emission; every other catalogued operator goes
  ;; through monoid_table, whose prefix read needs no inverse -- which
  ;; is exactly why the origin-anchored box form is answerable for any
  ;; of these, while inclusion-exclusion over arbitrary boxes would
  ;; demand the group and stays with +.
  ;;[ja] 表経路に乗せられる畳み込み演算子の目録。各行は
  ;;[ja] 演算子、初期値が単位元かを判定する述語、C++ 側のタグ、分類。
  ;;[ja] + だけは従来の integral_image、他は monoid_table で出力する。
  (define integ-op-catalog
    ;; op    identity-ok?                      C++ tag      class
    `((+    ,(lambda (z) (and (real? z) (zero? z)))          #f     group)
      (*    ,(lambda (z) (and (real? z) (= z 1)))            "mt_mul" monoid)
      (min  ,(lambda (z) (and (real? z) (infinite? z)
                              (positive? z)))                "mt_min" idempotent)
      (max  ,(lambda (z) (and (real? z) (infinite? z)
                              (negative? z)))                "mt_max" idempotent)))
  ;;[ja] 演算子 op の目録行を返す。載っていなければ #f。
  (define (integ-op-entry op) (assq op integ-op-catalog))
  ;; identity literal, printable in C++
  ;;[ja] 単位元リテラル z を C++ で書ける文字列にする。
  ;;[ja] 無限大は numeric_limits で表し、それ以外は数を文字列化する。
  (define (integ-id-cexp z)
    (cond [(and (real? z) (infinite? z))
           (if (positive? z)
               "(std::numeric_limits<double>::infinity())"
               "(-std::numeric_limits<double>::infinity())")]
          [else (number->string z)]))
  ;; Peel output loops until the (let ((acc 0)) accum-nest vector-set!) at
  ;; the centre is found; returns (values Is Ns acc-var zero-lit accum-nest
  ;; vector-set!-form) or six #f if the nest never bottoms out that way.
  ;;[ja] 出力ループを中心の (let ((acc 初期値)) 累積入れ子 vector-set!)
  ;;[ja] に当たるまで剥がし続け、階数を入れ子自身から発見する。
  ;;[ja] 出力変数列、上限列、累積変数、初期値、累積入れ子、書き込み形の
  ;;[ja] 6 値を返し、その形で底に着かなければ 6 つの #f を返す。
  (define (integ-discover expr)
    (let loop ([e expr] [Is '()] [Ns '()])
      (match e
	[`(let ((,ACC ,(? number? Z))) ,ACCNEST ,VSET)
	 ;; the seed literal is the fold's identity; which values are
	 ;; legitimate depends on the operator, checked in match-nest
	 ;; once the operator is known
	 #:when (and (real? Z) (pair? Is))
	 (values (reverse Is) (reverse Ns) ACC Z ACCNEST VSET)]
	[_
	 (let-values ([(I N body) (integ-peel-output e)])
	   (if (not I) (values #f #f #f #f #f #f)
	       (loop body (cons I Is) (cons N Ns))))])))
  ;; Row-major flattening of VARS over per-axis sizes DIMS, as an s-expression
  ;; matched against the source's own index expression: (v1*d2+v2)*d3+v3 ...
  ;;[ja] 添字変数列 vars と軸ごとの大きさ dims から、行優先の平坦化
  ;;[ja] 添字を S 式として組み立てる。原始プログラムの添字式と equal?
  ;;[ja] で照合するために使う。
  (define (integ-flatten vars dims)
    (let loop ([acc (car vars)] [vs (cdr vars)] [ds (cdr dims)])
      (if (null? vs) acc
	  (loop `(+ (* ,acc ,(car ds)) ,(car vs)) (cdr vs) (cdr ds)))))
  ;; The same flattening, rendered as C++ text over already-formatted operands.
  ;;[ja] integ-flatten と同じ平坦化を、整形済みの C++ 文字列に対して行う。
  (define (integ-cexp-flatten vars dims)
    (let loop ([acc (car vars)] [vs (cdr vars)] [ds (cdr dims)])
      (if (null? vs) acc
	  (loop (format "(~a*~a+~a)" acc (car ds) (car vs)) (cdr vs) (cdr ds)))))
  ;; Pure shape test: (values V S Is Ns Z OP) when EXPR is a box-fold
  ;; nest under a catalogued operator whose centre seed is that
  ;; operator's identity; six #f otherwise. No hint check and no include
  ;; emission, so the share planner below can probe statements without
  ;; side effects.
  ;;[ja] 式 expr が目録にある演算子による原点固定の箱畳み込み入れ子か
  ;;[ja] を副作用なしに判定する。入力配列 V、出力配列 S、出力変数列、
  ;;[ja] 上限列、初期値、演算子の 6 値を返し、違えば 6 つの #f を返す。
  ;;[ja] 入出力が同じ配列なら書き潰した要素を読むので対象外にする。
  (define (integ-match-nest expr)
    (let-values ([(Is Ns ACC Z ACCNEST VSET) (integ-discover expr)])
      (if (not Is)
	  (values #f #f #f #f #f #f)
	  (let-values ([(As final) (integ-peel-accums ACCNEST Is)])
	    (if (not As)
		(values #f #f #f #f #f #f)
		(match (list final VSET)
		  [(list `(set! ,ACC2 (,OP ,ACC3 (vector-ref ,V ,IDX)))
			 `(vector-set! ,S ,OIDX ,ACC4))
		   #:when (and (eq? ACC2 ACC) (eq? ACC3 ACC) (eq? ACC4 ACC)
			       (symbol? V) (symbol? S)
			       (symbol? OP)
			       ;; the operator must be catalogued and the
			       ;; seed must be ITS identity: a + fold
			       ;; seeded with 1.0 is a different program
			       (let ([e (integ-op-entry OP)])
				 (and e ((cadr e) Z)))
			       ;; With the same array as source and
			       ;; destination the nest reads cells it has
			       ;; already overwritten; a snapshot changes
			       ;; the meaning, so no rewrite.
			       (not (eq? V S))
			       (equal? IDX (integ-flatten As Ns))
			       (equal? OIDX (integ-flatten Is Ns)))
		   (values V S Is Ns Z OP)]
		  [_ (values #f #f #f #f #f #f)]))))))
  ;;;; Sharing one table among sibling nests. When several statements of one
  ;;;; sequence are box-sum nests over the same array with the same extents,
  ;;;; and the span from the first to the last is write-free for that array,
  ;;;; a single snapshot serves them all: the first nest declares and builds
  ;;;; the table, without braces so it lives to the end of the enclosing
  ;;;; scope, and the later nests only query it. integ-share-plan holds the
  ;;;; decision while the sequence is being emitted; entries are pushed on
  ;;;; entry to the sequence and popped on the way out, so nested sequences
  ;;;; shadow naturally, as do the identically named C++ declarations.
  ;;[ja] -I の表共有の決定。配列名 → (表名 階数 構築済みか)。列の
  ;;[ja] 出力に入るとき積み、出るとき降ろす。
  (define integ-share-plan '())  ; alist V -> (vector table-name rank built?)
  ;;[ja] 文の列 Es の中で同じ配列・同じ演算子・同じ大きさの箱畳み込み
  ;;[ja] 入れ子が 2 つ以上あり、最初から最後までの区間でその配列への
  ;;[ja] 書き込みがなければ、1 つの表を共有する計画を立てて返す。
  ;;[ja] 返り値は (配列 . 演算子) から (vector 表名 階数 構築済み?) への
  ;;[ja] 連想リスト。大きさが異なる要求が混じる配列は共有しない。
  (define (integ-plan-sequence Es)
    (let* ([nests (filter values
			  (for/list ([e Es] [i (in-naturals)])
			    (let-values ([(V S Is Ns Z OP) (integ-match-nest e)])
			      (and V (list i (list V (length Is) Ns OP))))))]
	   [keys (remove-duplicates (map cadr nests))]
	   [cands
	    (filter-map
	     (lambda (key)
	       (let* ([v (car key)] [rank (cadr key)] [op (cadddr key)]
		      [idxs (filter-map (lambda (n) (and (equal? (cadr n) key) (car n)))
					nests)])
		 (and (>= (length idxs) 2)
		      (integ-hinted? v rank)
		      (let ([lo (apply min idxs)] [hi (apply max idxs)])
			(for/and ([e Es] [i (in-naturals)])
			  (or (< i lo) (> i hi) (memq i idxs)
			      (not (stmt-writes? e v)))))
		      ;; two folds under different operators must not
		      ;; share one table, so the key and the C++ name
		      ;; both carry the operator
		      (cons (cons v op)
			    (vector (format "scm2cpp_ii_~a~a" (cname v)
					    (if (eq? op '+) ""
						(format "_~a" (cname op))))
				    rank #f)))))
	     keys)])
      ;; The same (array, operator) wanted at two different extents
      ;; cannot share one name; leave such an array to the per-nest path.
      (filter (lambda (c)
		(= 1 (length (filter (lambda (d) (equal? (car d) (car c))) cands))))
	      cands)))
  ;;[ja] 認識済みの箱畳み込み入れ子を、表の構築と問い合わせループの
  ;;[ja] C++ 文字列に変換して返す。+ なら integral_image の query、
  ;;[ja] 他の演算子なら monoid_table の prefix を使う。共有計画に
  ;;[ja] 載っていれば最初の入れ子だけ構築し、以後は問い合わせのみ出す。
  (define (integ-emit V S Is Ns Z OP)
    (let* ([n (length Is)]
	   [cis (map cname Is)] [cns (map cexp Ns)]
	   [cv (cname V)] [cs (cname S)] [et (integ-elem-type Z)]
	   [zeros (map (lambda (_) "0") cis)]
	   [loops (string-join
		   (map (lambda (ci cn) (format "for (int ~a = 0; ~a < ~a; ~a++)" ci ci cn ci))
			cis cns)
		   "\n")]
	   [share (assoc (cons V OP) integ-share-plan)]
	   [tname (if share (vector-ref (cdr share) 0) "scm2cpp_ii")]
	   [tag (caddr (integ-op-entry OP))]        ; C++ tag, #f for +
	   [queries
	    (if (eq? OP '+)
		(format (string-append
			 "~a {~n"
			 "const int scm2cpp_lo[~a] = { ~a };~n"
			 "const int scm2cpp_hi[~a] = { ~a };~n"
			 "~a[ ~a ] = ~a.query(scm2cpp_lo, scm2cpp_hi);~n"
			 "}")
			loops
			n (string-join zeros ", ") n (string-join cis ", ")
			cs (integ-cexp-flatten cis cns) tname)
		;; the origin-anchored fold is a single table read: no
		;; inverse, hence any catalogued monoid
		(format (string-append
			 "~a {~n"
			 "const int scm2cpp_hi[~a] = { ~a };~n"
			 "~a[ ~a ] = ~a.prefix(scm2cpp_hi);~n"
			 "}")
			loops
			n (string-join cis ", ")
			cs (integ-cexp-flatten cis cns) tname))]
	   [build
	    (if (eq? OP '+)
		(format (string-append
			 "scm2cpp::integral_image<~a,~a> ~a;~n"
			 "{ const int scm2cpp_dims[~a] = { ~a };~n"
			 "~a.build(~a, scm2cpp_dims); }~n")
			et n tname n (string-join (map (lambda (c) (format "int(~a)" c)) cns) ", ") tname cv)
		(format (string-append
			 "scm2cpp::monoid_table<~a,~a,scm2cpp::~a<~a>> ~a;~n"
			 "{ const int scm2cpp_dims[~a] = { ~a };~n"
			 "~a.build(~a, scm2cpp_dims, ~a); }~n")
			et n tag et tname
			n (string-join (map (lambda (c) (format "int(~a)" c)) cns) ", ")
			tname cv (integ-id-cexp Z)))])
      (cond
       [(and share (vector-ref (cdr share) 2))
	;; already built earlier in this write-free span; query only
	queries]
       [share
	(vector-set! (cdr share) 2 #t)
	(str-a build queries)]
       [else (str-a "{ " build queries " }")])))
  ;;[ja] 文 expr が箱畳み込み入れ子でヒントも許していれば、必要な
  ;;[ja] include を登録したうえで積分画像版の C++ 文字列を返す。
  ;;[ja] そうでなければ #f を返し、通常の for ループ出力に任せる。
  (define (integ-boxsum-nest expr)
    (let-values ([(V S Is Ns Z OP) (integ-match-nest expr)])
      (and V (integ-hinted? V (length Is))
	   (begin
	     (c-includes-adds (list "<vector>" "\"scm2cpp.hpp\""))
	     (integ-emit V S Is Ns Z OP)))))
  ;; (do ((i 0 (+ i 1))) ((= i N) _) (set! acc (+ acc (vector-ref v i)))
  ;;                                 (vector-set! sv i acc))
  ;;[ja] do ループが「累積和を要素ごとに書き戻す」スキャンの形なら
  ;;[ja] (入力配列 . 出力配列) を返し、違えば #f。
  (define (thrust-scan bindings pred E)
    (match (list bindings pred E)
      [(list (list (list i 0 `(+ ,i2 1)))
	     (list `(= ,i3 ,n) _ ...)
	     (list `(set! ,acc (+ ,acc2 (vector-ref ,v ,i4)))
		   `(vector-set! ,sv ,i5 ,acc3)))
       (and (eq? i i2) (eq? i i3) (eq? i i4) (eq? i i5)
	    (eq? acc acc2) (eq? acc acc3)
	    (list v sv n acc))]
      [_ #f]))
  ;; (do ((i 0 (+ i 1))) ((= i N) _) (set! acc (+ acc (vector-ref v i))))
  ;;[ja] do ループが配列の総和を取るだけの縮約の形なら
  ;;[ja] (入力配列 . 累積変数) を返し、違えば #f。
  (define (thrust-reduce bindings pred E)
    (match (list bindings pred E)
      [(list (list (list i 0 `(+ ,i2 1)))
	     (list `(= ,i3 ,n) _ ...)
	     (list `(set! ,acc (+ ,acc2 (vector-ref ,v ,i4)))))
       (and (eq? i i2) (eq? i i3) (eq? i i4) (eq? acc acc2)
	    (list v acc n))]
      [_ #f]))
  ;; Returns the replacement expression, or #f to fall through to a for loop.
  ;;[ja] thrust モードで do ループがスキャンか縮約に一致すれば、
  ;;[ja] 必要な include を登録して thrust の呼び出し文字列を返す。
  ;;[ja] 一致しなければ #f を返し、通常の for ループに落とす。
  (define (thrust-loop bindings pred E)
    (and (thrust-mode?)
	 (let ([sc (thrust-scan bindings pred E)])
	   (if sc
	       (begin
		 (c-includes-adds (list "<thrust/scan.h>" "<thrust/device_vector.h>"
					"<thrust/transform.h>" "<thrust/functional.h>"
					"<thrust/iterator/constant_iterator.h>"))
		 ;; the loop's own count, not the container's length; the
		 ;; sum starts from what the accumulator holds and ends in it
		 (let ([v (cname (car sc))] [sv (cname (cadr sc))] [n (cexp (caddr sc))]
		       [acc (cname (cadddr sc))])
		   (format "if((~a)>0){ thrust::inclusive_scan(~a.begin(),~a.begin()+(~a),~a.begin()); if(~a!=0) thrust::transform(~a.begin(),~a.begin()+(~a),thrust::make_constant_iterator(~a),~a.begin(),thrust::plus<decltype(~a)>()); ~a = ~a[(~a)-1]; }"
			   n v v n sv acc sv sv n acc sv acc acc sv n)))
	       (let ([rd (thrust-reduce bindings pred E)])
		 (and rd
		      (begin
			(c-includes-adds (list "<thrust/reduce.h>" "<thrust/device_vector.h>"))
			(format "~a = thrust::reduce(~a.begin(),~a.begin()+(~a),~a)"
				(cname (cadr rd)) (cname (car rd)) (cname (car rd))
				(cexp (caddr rd)) (cname (cadr rd))))))))))
  ;;[ja] 今の関数の前後に置く C++ 文字列(functor struct の定義など)。
  (define pre-cfun "")
  (define post-cfun "")
  ;;[ja] 今出力中の関数の直前に置くべき C++ 文字列 str を pre-cfun に
  ;;[ja] 追記する。関数の外に出す struct 定義などがここに溜まる。
  (define (add-pre-cfun str) (set! pre-cfun (str-a pre-cfun str)))
  ;;[ja] add-pre-cfun のセミコロンと改行を付ける版。
  (define (add-pre-cfun-semi str) (add-pre-cfun (format "~a;~n" str))) 
  ;;[ja] 今の関数のテンプレート仮引数の候補(未刈り込み)。
  (define current-template-vars '())  
  ;; current-template-vars holds unpruned candidates; this holds the
  ;; template parameter names the enclosing function actually declares,
  ;; which is what decides whether such a name is a type inside its body.
  ;;[ja] 今の関数が実際に宣言するテンプレート仮引数名。本体の中で
  ;;[ja] その名前が型かどうかを決めるのはこちら。
  (define current-template-names '())
  ;;[ja] 上の各名前に対応する型。
  (define current-template-types '())  
  ;;[ja] ヘッダ先頭に出す #include の一覧(c-includes-adds で追加)。
  (define c-includes '())
  ;; Forward declarations, emitted together at the head of the header so that
  ;; a function may call one defined later.
  ;;[ja] 前方宣言の一覧。後で定義される関数を先に呼べるようヘッダ先頭へ。
  (define c-fwd-decls '())
  ;;[ja] 前方宣言の文字列 str をヘッダ先頭にまとめて出す一覧に追加する。
  (define (c-fwd-decl-add str)
    (set! c-fwd-decls (append c-fwd-decls (list str))))
  ;;[ja] include 対象の文字列 str を重複なしで c-includes に追加する。
  (define (c-includes-add str)
    (set! c-includes (lset-union equal? c-includes (list str))))
  ;;[ja] c-includes-add のリスト版。複数の include をまとめて登録する。
  (define (c-includes-adds lst)
    (set! c-includes (lset-union equal? c-includes lst)))
  ;; (define-values (expr-alpha env-alpha env-free)  
  ;;   (alpha-conv (list 'begin expr-org)))
  ;; (define env-alpha-inv (envinvert env-alpha))
  ;; (define env-free-inv ( envinvert env-free))
  ;; (define env-init-type (alpha-free->type-env env-alpha-inv env-free-inv))
  ;; (define env-ret-type (%which (Env Ret) (%derive-type expr-alpha Ret env-init-type Env )))
  ;; (define env-type
  ;;   (if env-ret-type
  ;; 	(reduce-unknown-type (cdr (assq 'Env env-ret-type)))
  ;; 	#f))
  ;;[ja] 型推論の呼び口。大域の型環境、全体の返り値型、未知型の一覧、
  ;;[ja] α 変換済みの式、α 変換と自由変数の逆写像をまとめて受け取る。
  (define-values (env-type-global gloal-ret-type unknown-type-list expr-alpha env-alpha-inv env-free-inv)   (infer-type-from-org-expr expr-org ))
  ;;[ja] 局所の型環境。関数に入るたびに大域環境から派生させる。
  (define env-type-local env-type-global)

  ;;[ja] トップレベルで定義された大域変数の一覧。
  (define top-level-global-vars (expr-type->global-vars expr-alpha env-type-global))
  ;(define top-level-functions-undef-types-alist      (functions-undef-types-alist expr-alpha env-type-global unknown-type-list top-level-global-vars))
  ;;[ja] 各トップレベル関数について、その仮引数に束縛された未確定型と
  ;;[ja] 自由変数由来の未確定型を並べた連想リスト。関数適用時に
  ;;[ja] テンプレート実引数を明示するかどうかの判断に使う。
  (define function-free-type-variable-bind-free-alist (functions-undef-types-alist expr-alpha env-type-global unknown-type-list top-level-global-vars))
  ;;[ja] 上の連想リストに現れる未確定型をすべて平らに並べたもの。
  (define free-type-variables (flatten (map (lambda (kv) (append (cadr kv) (caddr kv)))    function-free-type-variable-bind-free-alist)))
  (display (list 'free-type-variables free-type-variables))(newline)

  ;; (define free-type-variables-template-name-alist (map (lambda (v) (display v)(cons v (var-name-to-template-type-name (cname v)))) free-type-variables))
  ;; (display (list 'free-type-variables-template-name-alist free-type-variables-template-name-alist))(newline)


  ;(display (list env-type-global gloal-ret-type unknown-type-list expr-alpha env-alpha-inv env-free-inv))(newline)

  ;;[ja] α 変換後の変数名 v を、原始プログラムでの元の名前に戻す。
  (define (orgn v) (env2-rename v env-alpha-inv env-free-inv))
  (set! alias-name-fn orgn)
  ;;[ja] 変数 v の元の名前を C++ の識別子として使える文字列にする。
  (define (cname v) (schlep-symbol-str (orgn v)))
  ;(define (vtype v) (var-env->type v env-type-local))
  ;;[ja] 変数 v の推論済みの直接型を現在の型環境から引く。
  (define (vtype v) (var-env->direct-type v env-type-local))



  ;;[ja] 変数 v の型が確定していない、つまりテンプレート仮引数になる
  ;;[ja] 型変数のままかを返す。
  (define (non-fix-type? v)  (var-non-fix-type? v env-type-local))
  ;;[ja] 式 expr-local の型を返す。記号なら型環境を引き、それ以外は
  ;;[ja] 現在の環境のもとで返り値型を手早く導出する。
  (define (expr->type expr-local)
    (cond 
     [(symbol? expr-local) (vtype expr-local)]
     [else (quick-derive-return-type expr-local env-type-local)
      ;; (let*-values
      ;; 	  (
      ;; 	   ;; [(expr-alpha-loc env-alpha-loc env-free-loc) (alpha-conv expr-local)]
      ;; 	   [(type1 ret1 unk1) (derive-type expr-local env-type-local)])
      ;;   ;(display (list "expr->type1" expr-local ret1))
      ;; 	ret1
      ;; 	)
      ]))
  ;; (define (expr->expand-type expr-local)  
  ;;   (cond
  ;;    [(symbol? expr-local)       
  ;;   ;(expand-type 
  ;;    (expr->type expr-local) env-type-local)
  ;; )
  
  ;; Template parameter names are derived from the variable name, so two
  ;; distinct type variables from different scopes could collide and be
  ;; conflated. Assign per type variable and disambiguate on collision.
  ;;[ja] 型変数 → テンプレート仮引数名、および使用済みの名前の集合。
  ;;[ja] 変数名由来の名前が別スコープで衝突したら番号で区別する。
  (define tvar-name-table (make-hasheq))
  (define tvar-name-used (make-hash))
  ;;[ja] 型変数 v に対応するテンプレート仮引数名を返す。変数名から
  ;;[ja] 作った基本名が既に別の型変数に使われていれば番号を付けて
  ;;[ja] 区別し、同じ型変数には常に同じ名前を返すよう表に記憶する。
  (define (tvar-name v)
    (hash-ref!
     tvar-name-table v
     (lambda ()
       (let ([base (var-name-to-template-type-name (cname v))])
	 (let loop ([n 1])
	   (let ([cand (if (= n 1) base (format "~a~a" base n))])
	     (if (hash-ref tvar-name-used cand #f)
		 (loop (+ n 1))
		 (begin (hash-set! tvar-name-used cand #t) cand))))))))
    ;;[ja] 変数 v の C++ 型名。型が確定していなければテンプレート仮引数名
  ;;[ja] (tvar-name)へ。直接型が union 等の複合なら cpptype に委ねる
  ;;[ja] (数値 union は最も広い数値型へ潰れる — C++ の算術変換と同じ)。
(define (ctype v)
    (if (non-fix-type? v)
	;; A variable can be non-fixed and still carry a compound direct
	;; type. The relational inference gives a named let's counter one:
	;; seeded from a parameter of unknown type and updated by
	;; arithmetic, it comes out as a union of that type variable with
	;; Int rather than as either alone. tvar-name names a template
	;; parameter and needs a symbol, so a compound type goes to
	;; cpptype instead, where a union of numeric types and type
	;; variables collapses to its widest numeric member -- which is
	;; what C++ arithmetic conversion would do to it anyway.
	(let ([t (vtype v)])
	  (if (symbol? t) (tvar-name t) (cpptype t)))
	(type->ctype (vtype v))
	))
  ;; number-type-order-list runs from narrow to wide; take the widest.
  ;;[ja] 数値型の集合 ts のうち、number-type-order-list で最も広い型を返す。
  (define (widest-number-type ts)
    (let loop ([rest number-type-order-list] [found #f])
      (cond [(null? rest) found]
	    [(memq (car rest) ts) (loop (cdr rest) (car rest))]
	    [else (loop (cdr rest) found)])))
  ;;[ja] m が既知の型記号ではない記号、つまり型変数かを返す。
  (define (type-variable? m) (and (symbol? m) (not (memq m type-symbols))))
  ;;[ja] union の要素列 E が数値型と型変数だけからなり、数値型を少なくとも
  ;;[ja] 1 つ含むかを返す。真なら最も広い数値型 1 つに潰せる。
  (define (numeric-collapsible-union? E)
    (and (pair? (filter number-type? E))
	 (andmap (lambda (m) (or (number-type? m) (type-variable? m))) E)))
  ;;[ja] union 型の要素列 E を C++ 型文字列にする。Void を含めば void、
  ;;[ja] 数値型と型変数だけなら最も広い数値型、未解決の型を含む要素が
  ;;[ja] あり別に素の型変数があればその型変数のテンプレート名、
  ;;[ja] それ以外は boost::variant を縮めた型にする。
  (define (cppuniontype E)
    ;; A union that includes a path yielding no value is used in statement
    ;; position; emit void.
    (if (memq Void E)
	(type->ctype Void)
    ;; A union of numeric types and type variables collapses to the widest
    ;; numeric type, which is what C++ arithmetic conversion does anyway.
    (if (numeric-collapsible-union? E)
	(cpptype (widest-number-type (filter number-type? E)))
	;; A member that still contains an unresolved type has no C++
	;; spelling at all, so a variant over it would not compile. If
	;; another member is a plain type variable, that one absorbs the
	;; union: a template parameter is precisely the statement that the
	;; type is settled by the call site rather than here.
	(let ([unresolved? (lambda (m) (ormap (lambda (x)
						(unknown-type? x unknown-type-list))
					      (flatten (list m))))]
	      [tv (findf type-variable? E)])
	  (if (and tv (ormap unresolved? E))
	      (tvar-name tv)
	      (begin
		(c-includes-add "\"scm2cpp.hpp\"" )
		(format
		 "typename scm2cpp::make_variant_shrink_over< boost::mpl::vector< ~a > >::type "
		 (string-join (map cpptype E) ","))))))))
  ;;[ja] 引数位置の型 t を C++ 型文字列にする。未知型と数値の union は
  ;;[ja] その型変数のテンプレート名にし、それ以外は cpptype に委ねる。
  (define (cpptype-arg t)
    (cond 
     [(type-unknown->number-any-union-type? t unknown-type-list) => (lambda (v) (tvar-name v))  ]
     [else (cpptype t) ]))
  ;;[ja] 型 S 式 → C++ 型文字列の本体。make-vector の長さがリテラルなら
  ;;[ja] std::array<T,N>、そうでなければ std::vector<T>。scm2cpp-stream は
  ;;[ja] scm2cpp::stream_cell<T>。union は cppuniontype で処理。
  ;; Integers: a scalar -- an index, a length, a loop variable, an
  ;; integer parameter or result -- is std::int64_t (ctype-alist), so no
  ;; index arithmetic overflows at 2^31; an element of an integer array
  ;; stays int, so index arrays keep their size and numpy's int32.
  (define (int-elem c) (if (and (equal? c "std::int64_t") (not (int64-now))) "int" c))
  ;; The C++ type of a run-time length vector of elements E.  A vector of
  ;; booleans is the runtime's bool_vector, one byte each: std::vector<bool>
  ;; packs 64 into a word, so two threads writing different elements write
  ;; the same word, and it has no element pointer to make a view from.
  ;;[ja] 要素型 E の可変長ベクタの C++ 型。論理値は 1 要素 1 バイトの
  ;;[ja] bool_vector にする。std::vector<bool> は 64 要素を 1 語に詰めるので、
  ;;[ja] 別々の要素への書き込みがスレッド間でぶつかり、ビューも作れない。
  (define (vector-of e)
    (cond [(equal? e "bool") (c-includes-add "\"scm2cpp.hpp\"") "scm2cpp::bool_vector"]
          [else (format "std::vector<~a>" e)]))
  (define (vector-of-match t)
    (if (equal? t "scm2cpp::bool_vector") (list t "bool")
        (regexp-match #px"^std::vector<(.+)>$" t)))
  (define (cpptype-elem t) (int-elem (cpptype t)))
  (define (sexp->cpptype-elem e) (int-elem (sexp->cpptype e)))
  (define (cpptype t);;type->cpptype
    ;(display (list "cpptype0 " t))(newline)
    (cond
     ;[(symbol? t) (ctype t)]
     [(member t unknown-type-list) (tvar-name t)]
     [(optional-union-type? t) => (lambda (x)
                                    (c-includes-add "<optional>")
                                    (format "std::optional<~a>" (cpptype x)  ))]
     [(type-unknown->number-any-union-type? t unknown-type-list) => (lambda (v) (tvar-name v))  ]
     [(symbol? t)  (type->ctype t)]
      
     ;[(type-unknown->number-any-union-type? t unknown-type-list) => (lambda (v) (tvar-name v))  ]
     [else
      (match 
       t
     ;[(? symbol? X)  (ctype X)]
       [`(,(? union-symbol? U) ,E ...) 
	;(if  (pair? (lset-intersection eq? E unknown-type-list))
	(let* ([var-types (lset-intersection eq? E unknown-type-list)]
	       ;; vtype returns a symbol when the type is unresolved, but
	       ;; lset-union requires lists.
	       [var-type-lists (map (lambda (v) (let ([t (vtype v)]) (if (list? t) t (list t)))) var-types)]
	       [E-subtrected
	       (lset-difference equal? E
				(apply lset-union (cons eq? var-type-lists)))])
	  (if (pair? (lset-intersection eq? E-subtrected number-type-order-list))
	      (let  ([ts (lset-difference eq? E-subtrected (list Number))])
		(if ( = 1 (length ts))
		    (cpptype (car ts))		  
		    (cppuniontype ts)))
	      ;(cppuniontype E)
	      (cppuniontype (lset-difference eq?  E (list Number)) )
	      )
	  ;; (cppuniontype e))
	  )
       	]

     [`(lambda ,params ,ret)
      (c-includes-adds (list "<functional>" "<algorithm>"))
      ;; The return may itself be compound -- a promise of a vector gives
      ;; (lambda () (make-vector n T)) -- and ctype only knows scalar
      ;; symbols, so compounds go back through cpptype.
      ;;
      ;; Container parameters are references, matching how every emitted
      ;; function takes its containers; without the & here a real function
      ;; such as mset(vector<double>&,...) does not convert to the
      ;; boost::function type, and a converting wrapper would copy the
      ;; array and lose the writes.
      (format "std::function< ~a ( ~a ) >"
	      (if (pair? ret) (cpptype ret) (ctype ret))
	      (string-join (map (lambda (p)
				  (if (container-type? p)
				      (format "~a &" (cpptype p))
				      (cpptype p)))
				params)
			   ","))
      ]
     [`(make-vector ,(? number? N) ,V) 
      (c-includes-add "<array>" )
      (format "std::array<~a,~a>" (cpptype-elem V) N  )]
     [`(make-vector ,N ,V) 
      (c-includes-add "<vector>" )
      (vector-of (cpptype-elem V))]
     [`(make-list ,(? number? N) ,V) 
      (c-includes-add "<array>" )
      (format "std::array<~a,~a>" (cpptype-elem V) N  )]
     [`(make-list ,N ,V) 
      (c-includes-add "<vector>" )
      (vector-of (cpptype-elem V))]
     [`(vector ,params ... )
      (let ((tps (map cpptype-elem params))) 
	(if (list-all-equal? tps)
	    (begin 
	      (c-includes-add "<array>")
	      (format "std::array<~a,~a>" (cpptype (car tps)) (length params))
	      )
	  (begin
	    (c-includes-add "<boost/fusion/include/vector.hpp>")
	    (format "boost::fusion::vector<~a>" (string-join tps ",")))))
      ]
     ;; The nominal recursive type; scm2cpp::stream_cell<T> in the runtime.
     [`(scm2cpp-stream ,T)
      (c-includes-adds (list "<functional>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::stream_cell< ~a >" (cpptype T))]
     ;; A variable assign-convert boxed: one shared cell.
     [`(scm2cpp-box ,T)
      (c-includes-add "\"scm2cpp.hpp\"")
      (format "scm2cpp::box< ~a >" (cpptype T))]
     ;; A hash table. unordered_map needs a std::hash for the key, which
     ;; the standard supplies for numbers and strings; a key that is
     ;; itself a container gets the ordered map, whose comparison the
     ;; containers already have.
     [`(hash ,K ,V)
      (if (container-type? K)
	  (begin (c-includes-add "<map>")
		 (format "std::map< ~a,~a >" (cpptype K) (cpptype V)))
	  (begin (c-includes-add "<unordered_map>")
		 (format "std::unordered_map< ~a,~a >" (cpptype K) (cpptype V))))]
     ;; The summed-area representation, for an array whose reads are box sums.
     [`(integral-image ,T ,(? number? R))
      (c-includes-adds (list "<vector>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::integral_image< ~a,~a >" (cpptype T) R)]
     ;; A type constructor a user binding declared: its C++ spelling, with
     ;; the declared header pulled into the include list.
     [`(,(? binding-type? BT) ,BTARGS ...)
      (c-includes-add (binding-type-header BT))
      (apply format (binding-type-cpp BT) (map cpptype BTARGS))]
     [`(list ,params ... )
      (if (list-all-equal? params)
	  (begin
	    (c-includes-add "<list>")
	    (format "std::list< ~a >" (cpptype (car params))))
	  (begin 
	    (c-includes-add "<boost/fusion/include/list.hpp>")
	    (format "boost::fusion::list< ~a >" (string-join (map cpptype params) ","))))
      ]
     ;; An unrecognised compound type whose head is an unknown type is treated
     ;; as a template parameter. Unknown types made on another path are not in
     ;; unknown-type-list, so match on the name.
     [(list (? (lambda (x)
		 (and (symbol? x)
		      (or (memq x unknown-type-list)
			  (regexp-match? #px"^Unknown-Type" (symbol->string x))))) U) _ ...)
      (tvar-name U)]
     [_ 
      ;; (let*-values
      ;; 	  (
      ;; 	   ;; [(expr-alpha-loc env-alpha-loc env-free-loc) (alpha-conv expr-local)]
      ;; 	   [(type1 ret1 unk1) (derive-type t env-type-local)])
	(ctype t ) ]
     ) ]))
  ;;[ja] 引数式 e の C++ 型文字列を返す。型が複合でその中に e 自身が
  ;;[ja] 要素として含まれていれば型変数扱いでテンプレート名を返し、
  ;;[ja] そうでなければ sexp->cpptype に委ねる。
  (define (sarg->cpptype e) 
    (let ([t (expr->type e)])
    ;(cpptype-arg (expr->type e))
      (display (list 'sarg->cpptype e t))(newline)
      (if (pair? t)
	(cond
	 [(member e t) (tvar-name e) ]
	 [else	(sexp->cpptype e t)]
	 )
	(sexp->cpptype e t))
    ))

  ;;[ja] 「式 e の型」を C++ 型文字列で。expr->type は非シンボルに対して
  ;;[ja] 関係的な quick-derive を走らせ得るので純粋な表引きではない点に注意。
  (define (sexp->cpptype e [t-ret NoType])
    ;(display (list 'sexp->cpptype e))(newline)
    (let ([t (if (eq? t-ret NoType)
		 (expr->type e) t-ret)])
      (display (list 'sexp->cpptype e t))(newline)
      (cond
       [(assoc t ctype-alist) => cdr]
       [(eq? t e) (cpptype-arg t)]
       ;; t is not necessarily a list; member requires one.
       [(and (list? t) (member e t)) (cpptype-arg t)]
       [else (cpptype t)];;(expand-type (expr->type e) env-type-local)
       )))
  ;; Scheme vectors, lists and the like are shared mutable objects: a
  ;; function that calls vector-set! on a parameter is expected, by Scheme's
  ;; own semantics, to mutate the very vector the caller passed in. Passing
  ;; such a parameter by C++ value instead copies it, so the mutation is
  ;; invisible to the caller -- silently, since the code still compiles and
  ;; runs, just computing nothing the caller can see. Container-typed
  ;; parameters are therefore always passed by reference, independently of
  ;; ref-flag, which still governs the unrelated case of a closure's
  ;; captured free variables.
  ;; Only the types actually written to via vector-set!/set-car!-style
  ;; mutation need reference passing. Streams and integral images are read
  ;; through car/cdr/query rather than mutated in place once built, are
  ;; sometimes passed as the temporary result of another call (stream_cdr's
  ;; return value, for instance), and a non-const reference parameter cannot
  ;; bind to a temporary; forcing one here broke exactly that call.
  ;;[ja] 型 t が参照渡しにすべきコンテナかを返す。vector、list、hash と
  ;;[ja] binding 宣言の型が該当し、stream や integral-image はわざと
  ;;[ja] 含めない。一時オブジェクトを非 const 参照に束縛できないため。
  (define (container-type? t)
    (and (pair? t)
	 (or (memq (car t) '(make-vector make-list vector list hash))
	     ;; A binding-declared type is a shared object like a vector: a
	     ;; function given one and told to write it must write the
	     ;; caller's, so it crosses by reference as well.
	     (binding-type? (car t)))))
  ;; The element type of a vector declared as (X (make-vector N V)). It is
  ;; derived from the fill V, except when V is a promise: the quick
  ;; derivation has no rule for make-promise and answered with a fresh
  ;; unknown name, while inference did settle X's type -- a promise of T
  ;; is a (lambda () T) there, spelled std::function<T()>, and a
  ;; std::function holding the runtime's promise still memoises as long
  ;; as it is forced in place, which the write analysis now ensures.
  ;;[ja] (X (make-vector N V)) と宣言された配列の要素型を C++ 文字列で
  ;;[ja] 返す。通常は初期値 V の型だが、V が make-promise のときは
  ;;[ja] 手早い導出が答えられないので、推論済みの X の型から要素型を取る。
  ;; The element type is the one inference gave X -- a (make-vector n 0)
  ;; later filled with doubles is a vector of doubles -- and the fill
  ;; value's own type only when inference has nothing settled.
  (define (vector-elem-cpptype X V)
    (match (list V (expr->type X))
      [`((make-promise ,_) (,(or 'make-vector 'make-list) ,_ ,T)) (cpptype-elem T)]
      [`(,_ (make-vector ,_ ,(? settled-elem-type? T))) (cpptype-elem T)]
      [_ (sexp->cpptype-elem V)]))
  (define (settled-elem-type? T)
    (or (and (assoc T ctype-alist) #t) (and (pair? T) (eq? (car T) 'make-vector)
                                    (settled-elem-type? (caddr T)))))
  ;; A fill value that is itself a make-vector, written at element type T
  ;; (nested tables: the inner literal 0 would make each row int).
  ;; Under thrust and gpu a vector is another representation; omp keeps
  ;; the serial one, so the typed fill applies there too (without it a
  ;; nested fill took its literal's type: a double table's rows were
  ;; std::vector<std::int64_t>, which does not convert).
  ;;[ja] thrust と gpu ではベクタの表現が別。omp は逐次と同じ表現なので
  ;;[ja] 型付きの埋め込みを使う(使わないと入れ子の埋め込みがリテラルの型に
  ;;[ja] なり、double の表の行が std::vector<std::int64_t> になって変換できない)。
  (define (serial-vectors?)
    (not (member (getenv "SCM2CPP_PARALLEL") '("thrust" "gpu" "acc"))))
  (define (cexp-typed V T)
    (match (list V T)
      [`((make-vector ,(? number? N) ,V2) (make-vector ,_ ,(? settled-elem-type? T2)))
       #:when (serial-vectors?)
       (c-includes-adds (list "<array>" "\"scm2cpp.hpp\""))
       (format "scm2cpp::filled_array<~a,~a>(~a)" (cpptype-elem T2) N (cexp-typed V2 T2))]
      [`((make-vector ,N ,V2) (make-vector ,_ ,(? settled-elem-type? T2)))
       #:when (serial-vectors?)
       (c-includes-add "<vector>")
       (format "~a(~a,~a)" (vector-of (cpptype-elem T2)) (cexp N) (cexp-typed V2 T2))]
      [_ (cexp V)]))
  (define (elem-type-of X)
    (match (expr->type X) [`(make-vector ,_ ,T) T] [_ #f]))
  ;; Same computation as sarg->cpptype, but also reports whether the type is
  ;; a container, both read off the one expr->type call. expr->type re-runs
  ;; relational inference against whatever constraint state is current, so a
  ;; second, separate call for the same variable is not guaranteed to see
  ;; the same type as the first -- it is not a pure lookup.
  ;;[ja] sarg->cpptype と同じ計算に加え、その型がコンテナかどうかも
  ;;[ja] 2 値目で返す。binding 宣言の型なら記号 binding を返し、参照渡し
  ;;[ja] ではあるが span への書き換え対象からは外す。expr->type は純粋な
  ;;[ja] 表引きではないので、1 回の呼び出しから両方を読み取る。
  ;; The type a variable is declared with where that is not the type
  ;; inferred for it: an array whose rows are shared handles, and a
  ;; parameter whose type is a template parameter of its function
  ;; (shared-vars, below).  A closure that captures one holds it by
  ;; this type.  shared-template-names: the parameters among them, by
  ;; the template parameter's name.
  ;;[ja] 推論された型と違う型で宣言した変数(行が共有ハンドルの配列、型がテンプレート引数の仮引数)の
  ;;[ja] 宣言の型。捕まえるクロージャのメンバはこの型で持つ。
  (define shared-decl-types (make-hasheq))
  (define shared-template-names (make-hasheq))
  ;; the template parameters a closure written outside its function
  ;; has to have, for the captured parameters of such a type
  (define (captured-template-names frees)
    (delete-duplicates
     (for*/list ([x frees] [n (in-value (hash-ref shared-template-names x #f))] #:when n) n)))
  (define (sarg->cpptype/ref e)
    (let ([t (expr->type e)])
      (values
       (if (pair? t)
	   (cond [(member e t) (tvar-name e)]
		 [else (sexp->cpptype e t)])
	   (sexp->cpptype e t))
       ;; 'binding still counts as a container (truthy: crosses by
       ;; reference) but is exempt from the span rewrite below: a binding
       ;; type that happens to spell std::vector is the library's class,
       ;; not the translator's dynamic array, and a span view would not
       ;; have its operations.
       (if (and (pair? t) (binding-type? (car t)))
	   'binding
	   (container-type? t)))))
  ;; MUTATED, when given, lists the parameters the function may write to,
  ;; from the mutation summary; a container parameter not among them is
  ;; write-free for the whole call, which is the one case where the
  ;; region-local notion coincides with C++ const, so the keyword is
  ;; emitted. A const reference also accepts a temporary argument, which a
  ;; plain reference does not.
  ;; The most recent call's per-parameter information, for the C-API
  ;; collector in cdeffun: computed here, in the same expr->type pass that
  ;; decides the signature, so nothing is derived twice.
  ;;[ja] 直近に処理した呼び出しの仮引数ごとの情報。cdeffun の C-API
  ;;[ja] 収集が読む(署名を決めたのと同じ expr->type の通過で得る)。
  (define last-cargs-info '())
  ;; The C++ type of a function-valued variable, with each container
  ;; parameter's constness taken from what the function actually writes.
  ;; Falls back to the plain rendering when the summary has no entry.
  ;;[ja] 関数値を持つ変数 v の std::function 型文字列を返す。コンテナ引数
  ;;[ja] の const は mutation-summary に従って付ける。v の型が lambda 型
  ;;[ja] でなければ #f を返し、呼び出し側は通常の型に落とす。
  (define (funtype-cpp v)
    (let ([ft (vtype v)])
      (and (pair? ft) (eq? (car ft) 'lambda)
	   (let* ([idxs (hash-ref mutation-summary v #f)]
		  [ps (cadr ft)]
		  [rt (last ft)]
		  [pstr (string-join
			 (for/list ([pt ps] [i (in-naturals)])
			   (cond
			    [(not (container-type? pt)) (cpptype pt)]
			    [(and idxs (not (memq i idxs)))
			     (format "const ~a &" (cpptype pt))]
			    [else (format "~a &" (cpptype pt))]))
			 ",")])
	     (format "std::function< ~a ( ~a ) >"
		     (if (pair? rt) (cpptype rt) (ctype rt))
		     pstr)))))
  ;;[ja] 仮引数リスト → C++ 引数宣言文字列。コンテナ型は常に参照渡し
  ;;[ja] (Scheme の vector は共有可変なので、値渡しでは書き込みが
  ;;[ja] 呼び出し元に見えなくなる)。mutated に載らない引数は const。
  (define (svars->cargs vars ref-flag [mutated #f])
    ;(display (list "svars->cargs " vars ref-flag))(newline)
    (let*-values ([(ctypes refs)
		   (let loop ([vs vars] [cts '()] [rfs '()])
		     (if (null? vs)
			 (values (reverse cts) (reverse rfs))
			 (let-values ([(ct rf) (sarg->cpptype/ref (car vs))])
			   (loop (cdr vs) (cons ct cts) (cons rf rfs)))))]
		  [(cvars) (map cname vars)])
      ;; The type a parameter is actually declared with -- span for a
      ;; dynamic-extent array, the plain type otherwise -- decided once
      ;; and used both for the signature and for what the C ABI wrapper
      ;; is told, so the wrapper hands a view its pointer instead of
      ;; rebuilding a container around it.
      (let* ([decl-types
	      (map (lambda (t r orig)
		     (let* ([t (int64-elem (orgn orig) (or (funtype-cpp orig) t))]
			    [sp (and (not (eq? r 'binding))
				     (vector-of-match t))])
		       (cond
			[(hash-ref shared-decl-types orig #f) => values]
			[(and sp r mutated (not (memq orig mutated)))
			 (c-includes-add "\"scm2cpp.hpp\"")
			 (format "scm2cpp::cspan<~a>" (cadr sp))]
			[(and sp (or ref-flag r))
			 (c-includes-add "\"scm2cpp.hpp\"")
			 (format "scm2cpp::span<~a>" (cadr sp))]
			[else t])))
		   ctypes refs vars)])
	(set! last-cargs-info (map list cvars decl-types refs))
	(string-join
	 (map (lambda (t v r orig)
		(cond
		 [(hash-ref shared-decl-types orig #f) (format " ~a & ~a " t v)]
		 [(regexp-match? #px"^scm2cpp::c?span<" t) (format " ~a ~a " t v)]
		 [(and r mutated (not (memq orig mutated)))
		  (format " const ~a & ~a " t v)]
		 [(or ref-flag r) (format " ~a & ~a " t v)]
		 [else (format " ~a  ~a " t v)]))
	      decl-types cvars refs vars)
	 " , "))))
  ;;[ja] 変数列 vars を C++ 名に直してコンマ区切りで並べた文字列を返す。
  ;;[ja] 呼び出しや初期化で実引数として渡すときに使う。
  (define (svars->crefs vars) (string-join (map cname vars) " , "))  
  ;;[ja] 変数列 vars をクロージャ struct のメンバ宣言の並びにして返す。
  ;;[ja] const と参照の付け方は svars->cargs と同じ規則で、コンストラクタ
  ;;[ja] 引数とメンバの型が常に一致するようにしている。
  (define (svars->cdefs vars ref-flag [mutated #f]) ;return str : int a; float b; ...
    ;; The same constness rule as svars->cargs, so a member and the
    ;; constructor argument that initialises it always agree: a container
    ;; the body never writes is held as a const reference, which accepts
    ;; the caller's const and non-const alike.
    (apply string-append
	   (map (lambda (v)
		  (let-values ([(t r) (sarg->cpptype/ref v)])
		    (let* ([t (int64-elem (orgn v) (or (funtype-cpp v) t))]
			   [sp (and (not (eq? r 'binding))
			            (vector-of-match t))])
		      (cond
		       [(hash-ref shared-decl-types v #f)
			=> (lambda (d) (format "~a & ~a;~n" d (cname v)))]
		       [(and sp r mutated (not (memq v mutated)))
			(format "scm2cpp::cspan<~a> ~a;~n" (cadr sp) (cname v))]
		       [(and sp (or ref-flag r))
			(format "scm2cpp::span<~a> ~a;~n" (cadr sp) (cname v))]
		       [(and r mutated (not (memq v mutated)))
			(format "const ~a & ~a;~n" t (cname v))]
		       [(or ref-flag r) (format "~a & ~a;~n" t (cname v))]
		       [else (format "~a  ~a;~n" t (cname v))]))))
		vars)))
  ;;[ja] 変数列 vars からコンストラクタのメンバ初期化子リスト
  ;;[ja] :a(a),b(b) の文字列を作る。空なら空文字列。
  (define (svars->cinit vars)
    (let* ((cvars (map cname vars)))
      (if (null? vars)
	  ""
	  (string-append ":" (string-join (map (lambda (v) (format "~a(~a) " v v )) cvars) ",")))))

  ;;[ja] types->ctemplatedef の別名。
  (define (svars->ctemplatedef vars)(types->ctemplatedef vars))
  ;;[ja] 型変数列 vars から template< typename A, ... > の前置文字列を
  ;;[ja] 作る。同じ名前が 2 度出ると C++ として不正なので重複を除く。
  (define (types->ctemplatedef vars)
    ;; A name appearing twice is not legal C++, so remove duplicates.
    (let ([names (delete-duplicates (map tvar-name vars))])
      (types->ctemplatedef-names names)))
  ;;[ja] テンプレート仮引数名の列 names から template< ... > の文字列を
  ;;[ja] 作る。空なら空文字列を返し、非テンプレート関数になる。
  (define (types->ctemplatedef-names names)
    (if (null? names) ""
	(format "template< ~a > "
		(str-j (map (lambda (n) (format "typename ~a" n)) names) ","))))
  ;; A parameter that does not occur in the signature cannot be deduced, and
  ;; the function cannot be called at all. Keep only those that are used.
  ;; The occurrence test needs pregexp: regexp does not interpret \\b.
  ;;[ja] 型変数列 vars のテンプレート名のうち、署名文字列 signature-str
  ;;[ja] に単語として現れるものだけを返す。署名に出ない仮引数は推論
  ;;[ja] できず、その関数を呼べなくなるため。
  (define (types->ctemplatedef-used-names vars signature-str)
    (let ([names (delete-duplicates (map tvar-name vars))])
      (filter (lambda (n) (regexp-match? (pregexp (string-append "\\b" (regexp-quote n) "\\b"))
					 signature-str))
	      names)))
  ;;[ja] 署名に実際に現れる型変数だけで template< ... > 前置文字列を作る。
  (define (types->ctemplatedef-used vars signature-str)
    (types->ctemplatedef-names (types->ctemplatedef-used-names vars signature-str)))
  ;;[ja] λ/named let → operator() を持つ struct。自由変数はメンバとして
  ;;[ja] 捕獲(参照 or 値は free-ref-flag)。再帰用に自分自身も参照で持つ。
  ;;[ja] 返り値型は前段推論の結果を使い、無ければここで導出。
  (define (clambda expr lambda-name lambda-obj-name free-ref-flag)
    ;; Only the lambda's return type is wanted here. When the functor has a
    ;; name -- every named let does -- the front-end inference already
    ;; typed that name, and re-deriving the whole body relationally is not
    ;; just wasted work: on a deeply nested loop body the relational
    ;; search does not come back (the 335-line QAP core sat in one such
    ;; call for over nine minutes). Look the name up first; derive only
    ;; for the anonymous shapes, whose bodies are the small wrappers.
    (let-values ([(type1 lambda-type1 unk1)
		  (let* ([known (and lambda-obj-name (vtype lambda-obj-name))]
			 ;; Only when the front end settled the return
			 ;; type. A loop whose result the program never
			 ;; uses can be left open there (fft's bit-reverse
			 ;; loop is one), and the relational pass is what
			 ;; resolves those -- skipping it would emit the
			 ;; unknown's name as a C++ type.
			 [settled?
			  (lambda (t)
			    (or (pair? t)
				(and (symbol? t)
				     (regexp-match?
				      #px"^(Double|Int|Bool|Void|Char|String|Number|Float)"
				      (symbol->string t)))))])
		    (cond
		      [(and (pair? known) (eq? (car known) 'lambda)
			    (settled? (last known)))
		       (values known known '())]
		      ;; An open return means the loop's value is never
		      ;; used -- the front end's statement-position if
		      ;; does not unify its branches, so nothing pinned
		      ;; it. Close it to void: the tails may be #f or a
		      ;; call to a void function, and only void accepts
		      ;; both once cexp-ret drops the value. The
		      ;; relational deriver is not consulted: on large
		      ;; bodies it does not come back, and what it
		      ;; leaves open it renders as unknown-type names.
		      [(and (pair? known) (eq? (car known) 'lambda))
		       (let ([closed (append (drop-right known 1) (list Void))])
			 (values closed closed '()))]
		      ;; The older deriver has no rules for the runtime's
		      ;; string, traversal and box functions and leaves the
		      ;; return open; Hindley-Milner, which has them, is
		      ;; asked then, and its answer taken when settled.
		      [else
		       (let-values ([(t lt u) (derive-type expr env-type-local)])
			 (if (and (pair? lt) (eq? (car lt) 'lambda) (settled? (last lt)))
			     (values t lt u)
			     (let-values ([(he ht hu) (derive-type-hm expr env-type-local)])
			       (if (and (pair? ht) (eq? (car ht) 'lambda) (settled? (last ht)))
				   (values ht ht '())
				   (values t lt u)))))]))])
      (let* ((freevars (filter captured-name? (sexp-free-var expr ))) 
	     (lambda-ret-type (last lambda-type1)) 
	     ( cdef-lambda-obj "")
	     ;; A struct whose name equals the object's clashes with the member,
	     ;; which is not legal C++. lambda-obj-name is #f for anonymous ones.
	     ( c-lambda-name (let* ([n (cname lambda-name)]
				    [o (and lambda-obj-name (cname lambda-obj-name))])
			       (if (and o (string=? n o)) (string-append n "_fn") n)))
	     ;; Which captures the body writes; the rest may be const.
	     ( written-frees (filter (lambda (v) (stmt-writes? expr v)) freevars))
	     ( c-local-defs (svars->cdefs freevars free-ref-flag written-frees))
	     ( c-local-init-args '())
	     ( c-init-args (svars->cargs freevars free-ref-flag written-frees))
	     )
	;(newline)(display (list 'clambda lambda-obj-name freevars  expr ))(newline)
      (when 
       lambda-obj-name 
       (begin
	 ;; (set! freevars (lset-difference equal?  freevars (list lambda-obj-name))) 
	 ;; with nothing captured, "name()" would declare a function
	 (set! cdef-lambda-obj (if (null? freevars)
				   (cname lambda-obj-name)
				   (format "~a(~a)" (cname lambda-obj-name) (svars->crefs freevars))))
	 (set! c-local-init-args
	       (map (lambda (x)
		      (let ([tstr (if (equal? x lambda-obj-name)
				      c-lambda-name
				      (sexp->cpptype x))])
			(cond
			  [(hash-ref shared-decl-types x #f)
			   => (lambda (d) (format "~a & ~a" d (cname x)))]
			  ;; A captured function arrives as a fresh
			  ;; boost::function temporary, and a temporary
			  ;; cannot bind to a non-const reference; hold
			  ;; those by value -- copying one is cheap. The
			  ;; parameter constness must mirror the real
			  ;; function's: a container it never writes is a
			  ;; const reference there, and the boost::function
			  ;; type has to say so or a const argument will
			  ;; not go through.
			  [(regexp-match? #px"^std::function" tstr)
			   (let* ([ft (vtype x)]
				  [idxs (hash-ref mutation-summary x #f)]
				  [ps (if (and (pair? ft) (eq? (car ft) 'lambda))
					  (cadr ft) '())]
				  [rt (if (and (pair? ft) (eq? (car ft) 'lambda))
					  (last ft) #f)]
				  [pstr
				   (string-join
				    (for/list ([pt ps] [i (in-naturals)])
				      (cond
					[(not (container-type? pt)) (cpptype pt)]
					[(and idxs (not (memq i idxs)))
					 (format "const ~a &" (cpptype pt))]
					[else (format "~a &" (cpptype pt))]))
				    ",")])
			     (if rt
				 (format "std::function< ~a ( ~a ) > ~a"
					 (if (pair? rt) (cpptype rt) (ctype rt))
					 pstr (cname x))
				 (format "~a ~a" tstr (cname x))))]
			  ;; A box is a handle: a copy shares the cell, and
			  ;; holding it by value lets the closure outlive
			  ;; the scope that made it.
			  [(regexp-match? #px"^scm2cpp::box<" tstr)
			   (format "~a ~a" tstr (cname x))]
			  ;; A dynamic array may be a parameter of the
			  ;; enclosing function, which is declared a span:
			  ;; a view takes that and a vector alike, where a
			  ;; reference to std::vector did not take the span.
			  ;;[ja] 動的配列は外側の関数の仮引数(span)かもしれないので、ビューで持つ。
			  [(and (not (equal? x lambda-obj-name))
				(vector-of-match tstr)
				(not (equal? tstr "scm2cpp::bool_vector"))
				(not (let ([t (vtype x)]) (and (pair? t) (binding-type? (car t)))))
				(not (memq x (assigned-names expr))))
			   (c-includes-add "\"scm2cpp.hpp\"")
			   (format "scm2cpp::~a<~a> ~a" (if (stmt-writes? expr x) "span" "cspan")
				   (cadr (vector-of-match tstr)) (cname x))]
			  ;; A container the body never writes may well
			  ;; arrive as somebody's const reference; a
			  ;; const-qualified member accepts either.
			  [(and (not (equal? x lambda-obj-name))
				(container-type? (vtype x))
				(not (stmt-writes? expr x)))
			   (format "const ~a & ~a" tstr (cname x))]
			  [else (format "~a & ~a" tstr (cname x))])))
		    freevars))	      
	 (set! c-local-defs  (str-a  (str-j c-local-init-args (format ";~n")) (format ";~n")))
	 (set! c-init-args  (str-j c-local-init-args (format " , ")))
	 ))
	;(newline)(display (list 'clambda1 lambda-obj-name freevars  expr ))(newline)
      (match
       expr
       [`(lambda ,params ,E ... ) 
	;(display (list 'clambda expr E))(newline)
	(format "~n struct ~a { ~n ~a  ~a(~a)~a {} ~n ~a operator()(~a ) ~n { ~a } } ~a " 
		c-lambda-name
		;(svars->cdefs freevars free-ref-flag) 
		c-local-defs
		c-lambda-name c-init-args (svars->cinit freevars) 		
		;(sexp->cpptype lambda-ret-type)  
		(cpptype lambda-ret-type)  
		(svars->cargs params #false) 
		(begin-inc-dev-lv
		 (let ([was current-fn-ret-void])
		   (set! current-fn-ret-void (equal? (cpptype lambda-ret-type) "void"))
		   (let ([body (with-fn-declared params (lambda () (cstat-ret (cons 'begin E))))])
		     (set! current-fn-ret-void was)
		     body))) cdef-lambda-obj )
	]
       ))))

  ;;[ja] cexp の補助で、局所的に α 変換して自由変数を求めてから訳す
  ;;[ja] 式の担当。値位置の cond と let はクロージャ struct にして前置文
  ;;[ja] に積み、lambda はヘッダか関数前置に出し、値を持つ名前付き let
  ;;[ja] は即時呼び出し lambda の中の while に、その他の名前付き let は
  ;;[ja] 自己参照する functor に、残りは関数適用として訳す。
  (define (cexp-with-local-analysis expr-local [t-ref NoType])
    (let*-values
	([(expr-alpha-loc env-alpha-loc env-free-loc) (alpha-conv expr-local)]
	 ;[(type1 ret1 unk1) (derive-type expr-local env-type-local)]
	 )
      (let* ((alpha1env  (envinvert env-alpha-loc)) 
	    (free1env (envinvert env-free-loc))
	    (vars1 (map car alpha1env))
	    (freevars1 (filter captured-name? (map car free1env))))
	;(display (list alpha1env type1))
	;(display (list "cexp-with-local-analysis " vars1 freevars1  expr-local))(newline)
	(match 
	 expr-local
	 [`(cond ,E ...)
	  (let ((lambda-name  (gensym 'cond) ))
	    (add-pre-cexp-semi
	     (clambda `(lambda () ,expr-local) lambda-name #false #true))
	    (str-a (cname lambda-name)
	 	   "(" (str-j (map cname freevars1) ",")")"
	 	   "()"))]
	 ;; A do where a value is wanted: the loop in a closure called on
	 ;; the spot, where it is a function's tail and returns its result.
	 [`(do ,(? list? _) ,(? pair? _) ,_ ...)
	  (let ((lambda-name  (gensym 'do) ))
	    (add-pre-cexp-semi
	     (clambda `(lambda () ,expr-local) lambda-name #false #true))
	    (str-a (cname lambda-name)
	 	   "(" (str-j (map cname freevars1) ",")")"
	 	   "()"))]
	 [`(let (,V ... ) ,E ...)
	  (let* ((lambda-name  (gensym 'let) )
		 (as-lambda (cons 'lambda (cons (map car V) E)))
		 ;; The constructor call must list exactly the captures the
		 ;; struct declares, and clambda derives those from the let
		 ;; recast as a lambda -- not from the enclosing expression's
		 ;; free variables, which can be a strict superset. With the
		 ;; superset the two disagreed and the constructor call had
		 ;; the wrong arity; every case that compiled before is one
		 ;; where the two computations coincided.
		 (own-frees (filter captured-name? (sexp-free-var as-lambda))))
	    (add-pre-cexp-semi
	     (clambda as-lambda lambda-name #false #true)
	     )
	    (str-a (cname lambda-name)
		   "(" (str-j (map cname own-frees) ",")")"
		   "(" (str-j (map cexp-arg (map cadr V)) ",")")"))
	  ]
	 [`(let ((,L (lambda ,params ,E ... ))),L)
	  (let* ((lambda-name L )
		 (tvars (lset-intersection eq? current-template-vars  (append vars1 freevars1)))
		 (snames (captured-template-names freevars1)))
	    (if (and (null? current-template-vars) (null? snames))
		(hout-semi
		 (clambda expr-local lambda-name #false #false))
		(add-pre-cfun-semi
		 (str-a 
		  (types->ctemplatedef-names (append (delete-duplicates (map tvar-name tvars)) snames))
		  (clambda expr-local lambda-name #false #false))))
	    (str-a (cname lambda-name)
		   (if (and (null? tvars) (null? snames)) ""
		       (format "< ~a >" (str-j (append (map sexp->cpptype tvars) snames) ",")))
		   "(" (str-j (map cname freevars1) ",")")"))]
	 [`(lambda ,params ,E ... ) 	  
	  (let* ((lambda-name  (gensym 'lambda) )
		 (tvars (lset-intersection eq? current-template-vars  (append vars1 freevars1)))
		 (snames (captured-template-names freevars1)))
	    (if (and (null? current-template-vars) (null? snames))
		(hout-semi
		 (clambda expr-local lambda-name #false #false))
		(add-pre-cfun-semi
		 (str-a 
		  (types->ctemplatedef-names (append (delete-duplicates (map tvar-name tvars)) snames))
		  (clambda expr-local lambda-name #false #false))))
	    (str-a (cname lambda-name)
		   (if (and (null? tvars) (null? snames)) ""
		       (format "< ~a >" (str-j (append (map sexp->cpptype tvars) snames) ",")))
		   "(" (str-j (map cname freevars1) ",")")")
	    )
	  ]
	 ;; The accumulator loop, in whatever position:
	 ;;   (let NAME ((v init) ...) (if TEST (NAME step ...) FINAL))
	 ;; A while inside an immediately-invoked lambda gives it a value, so
	 ;; the result-carrying loops the statement-position do cannot take --
	 ;; every Sinkhorn-style reduction is one -- stop being recursive
	 ;; functors, where each iteration was a call. The steps land in
	 ;; temporaries first, so that each is computed against the old values
	 ;; exactly as the recursive call's arguments are; FINAL may be any
	 ;; expression free of NAME, including a call to an enclosing loop.
	 ;; When the loop's type is void -- FINAL there for its effect, an
	 ;; mset! ending a reduction -- FINAL is emitted as a statement, since
	 ;; return with a void operand is not C++.
	 [`(let ,(? symbol? NAME) ((,VS ,IS) ...) (if ,TEST ,CALL ,FINAL))
	  #:when (and (pair? VS)
		      (pair? CALL) (eq? (car CALL) NAME)
		      (= (length (cdr CALL)) (length VS))
		      (not (sexp-occurs? NAME TEST))
		      (not (ormap (lambda (e) (sexp-occurs? NAME e)) (cdr CALL)))
		      (not (sexp-occurs? NAME FINAL))
		      (andmap (lambda (v)
				(let ([t (vtype v)])
				  (or (pair? t)
				      (and (symbol? t)
					   (regexp-match? #px"^(Double|Int|Bool|Char|String|Number|Float)"
							  (symbol->string t))))))
			      VS))
	  (let* ([ret-t (let ([ft (vtype NAME)])
			  (if (and (pair? ft) (eq? (car ft) 'lambda)) (last ft) #f))]
		 [ret-c (if ret-t (sexp->cpptype ret-t) "double")]
		 [tmps (map (lambda (v) (gensym (string->symbol (format "~a_next" (cname v))))) VS)])
	    (string-append
	     (format "([&]() -> ~a { " ret-c)
	     ;; an init may read the outer variable of a loop variable's
	     ;; name: every init is evaluated before any is declared
	     (if (mentions-cname? IS (map cname VS))
		 (string-append
		  (apply string-append
			 (map (lambda (v i) (format "auto ~a_nl_init = ~a; " (cname v) (cexp i)))
			      VS IS))
		  (apply string-append
			 (map (lambda (v) (format "~a ~a = ~a_nl_init; " (sexp->cpptype v) (cname v) (cname v)))
			      VS)))
		 (apply string-append
			(map (lambda (v i) (format "~a ~a = ~a; " (sexp->cpptype v) (cname v) (cexp i)))
			     VS IS)))
	     (format "while (~a) { " (cexp TEST))
	     (apply string-append
		    (map (lambda (tmp v stp) (format "~a ~a = ~a; " (sexp->cpptype v) (cname tmp) (cexp stp)))
			 tmps VS (cdr CALL)))
	     (apply string-append
		    (map (lambda (v tmp) (format "~a = ~a; " (cname v) (cname tmp))) VS tmps))
	     "} "
	     (if (equal? ret-c "void")
		 (format "~a ; })()" (cexp FINAL))
		 (format "return ~a; })()" (cexp FINAL)))))]
	 [`(let ,(? symbol? v) (,V ...) ,E ... )  ;;named let
	  ;(display (list 'cexp-named-let v V E))(newline)
	  (set! env-alpha-inv (alist-cons-update v v env-alpha-inv))
	  (let ((lambda-name (gensym v ))
		(lambda-obj-name  v )
		;;(varnexts (map (lambda (e) `(set! ,(car e) ,(caddr e)   )) V))
		)
	    (add-pre-cexp-semi
	     (clambda
	      (cons 'lambda (cons (map car V) E))
	      lambda-name lambda-obj-name #true)
	     )
            ;(display (list 'cexp-named-let1 v V E lambda-obj-name freevars1 ))(newline)
	    (str-a 
	     (cname lambda-obj-name)	     
		   ;; "(" (str-j (map cname 
		   ;; 		   ;(lset-difference equal?  freevars1 (list lambda-obj-name)) 
                   ;;                ;(remove lambda-obj-name freevars1)
                   ;;                 freevars1
                   ;;                ) ",")")"
		   "(" (str-j (map cexp (map cadr V)) ",")")"))
	  ]
	 [`(,E0 ,Es ...) 
	  ;(display (list 'cexp-funcall E0 Es (null? Es) ))(newline)
	  (display (list 'cexp-funcall E0 Es  ))(newline)

	  (if (and (symbol? E0) (assoc E0 function-free-type-variable-bind-free-alist) 
		   (or (pair? (cadr (assoc E0 function-free-type-variable-bind-free-alist)))
		       (pair? (caddr (assoc E0 function-free-type-variable-bind-free-alist)))) )
	      (let ([E0-cstr (if (symbol? E0) (cname E0) (cexp E0))]
		    [E0-type (expr->type E0)]
	  	    [env-type-local-old env-type-local]
	  	    [unknown-type-list-old unknown-type-list])
	  	(match 
	  	 E0-type
	  	 [`(lambda ,Params ,Ret)		     		  
	  	  (let*-values 
		      ([(Es-types) (map expr->type Es)]
		       [(e0-type-free) (assoc E0 function-free-type-variable-bind-free-alist)]
		       [(e0-a-type)  (cadr e0-type-free) ]
		       [(e0-f-type)  (caddr e0-type-free) ]
		       [(types-correspond env-type-local-new unknown-typed-list-total-new)
			(env-type-match-partial-specialization	Params Es-types env-type-local  unknown-type-list)]
		       [(E0-type-a-specialization) (map (lambda (v) (aif (assoc v types-correspond) (cdr it) #f))  e0-a-type)]
		       [(E0-type-f-specialization) (map (lambda (v) (aif (assoc v types-correspond) (cdr it) #f))  e0-f-type)])
		    (set! env-type-local env-type-local-new)
		    (set! unknown-type-list unknown-typed-list-total-new)
		    (let* ([a-resolved? (andmap string? E0-type-a-specialization)]
			   [f-resolved? (andmap string? E0-type-f-specialization)]
			   [E0-cstr1
			    ;; When an argument cannot be resolved, omit the explicit
			    ;; template argument list and let C++ deduce it from the call.
			    (cond
			     [(null? e0-f-type)
			      (if a-resolved?
				  (str-a E0-cstr "<" (str-j E0-type-a-specialization ",") ">")
				  E0-cstr)]
			     [(and a-resolved? f-resolved?)
			      (str-a E0-cstr "<" (str-j E0-type-f-specialization ",") ">().operator()<" (str-j E0-type-a-specialization ",") ">")]
			     [f-resolved?
			      (str-a E0-cstr "<" (str-j E0-type-f-specialization ",") ">().operator()")]
			     [else E0-cstr])]
			   [ret
			;(str-a E0-cstr1 "(" (str-j (map cexp-cond-cast Es Params) ",") ")")
			    (str-a E0-cstr1 "(" (str-j (map cexp-arg Es) ",") ")")
			    ])
		      (set! env-type-local env-type-local-old)
		      (set! unknown-type-list unknown-type-list-old )
		      ret) )]
		 [ _  (str-a E0-cstr "(" (str-j (map cexp-arg Es) ",") ")")]
	  	 ))
	(let ([E0-cstr (if (symbol? E0) (cname E0) (cexp E0))])
	    (if (null? Es)
		(str-a E0-cstr  "()")
		;(str-a E0-cstr "(" (str-j (map cexp-arg Es) ",") ")")

		(let ([E0-type (expr->type E0)])
		  (match 
		   E0-type
		   [`(lambda ,Params ,Ret)		     
		    (str-a
		     E0-cstr
		     "("
		     (str-j 
		      (map (lambda (e p) (if (fresh-container? e) (cexp-arg e) (cexp-cond-cast e p))) Es Params) 
		      ",") ")" )]
		   [ _ 
		    (str-a E0-cstr "(" (str-j (map cexp-arg Es) ",") ")")]
		   ))
		))
	)]
	  
	 [_ 
	  (error "unknown-expression in scm2cpp" expr-local)
	  (format " error_in_gen_cexp ~a " expr-local) ]
	 ))))

  ;;[ja] 式 expr-local を訳し、型 t-cast への変換で包んだ文字列を返す。
  ;;[ja] Number なら get_number、optional なら optional_attach、
  ;;[ja] それ以外は C++ の関数形式キャストを使う。
  ;; An argument that is a vector or list made on the spot is a
  ;; temporary, and a parameter that is written through is a non-const
  ;; reference, which a temporary cannot bind.  scm2cpp::lv hands it
  ;; over as an lvalue; it lives to the end of the call's expression.
  ;;[ja] その場で作ったベクタ・リストを引数に渡すとき、一時オブジェクトを
  ;;[ja] 左辺値として渡す(呼び出しの式の終わりまで生きている)。
  (define (fresh-container? e)
    (and (pair? e) (memq (car e) '(vector make-vector list vector-copy)) #t))
  (define (cexp-arg e)
    (if (fresh-container? e) (format "scm2cpp::lv(~a)" (cexp e)) (cexp e)))
  (define (cexp-with-cast expr-local t-cast)
    (cond
     [(eq? t-cast Number)  (format "scm2cpp::get_number(~a)" (cexp expr-local))]
     [(optional-union-type? t-cast) => (lambda (X) (format "scm2cpp::optional_attach(~a)" (cexp expr-local)))]
     [ else (str-a (cpptype t-cast) "(" (cexp expr-local) ")" )]
     ))

  ;;[ja] 式 expr-local の型が期待される型 t-ref と一致すればそのまま訳し、
  ;;[ja] 違えば cexp-with-cast で変換を挟む。t-ref が Number で式が数値型
  ;;[ja] か数値になりうる未知型なら変換は不要とみなす。
  ;; A vector argument where a vector of another spelling is expected
  ;; (a fixed-size array for a runtime-sized one, or the reverse) is
  ;; passed as it is: the parameter is a span or a reference, which binds
  ;; either, while a functional cast would build a temporary -- one a
  ;; mutable parameter cannot bind, and whose writes the caller would
  ;; never see.
  ;;[ja] ベクタ引数の型が仮引数のベクタ型と綴りだけ違う(固定長配列と実行時長)
  ;;[ja] ときは包まずに渡す。キャストは一時オブジェクトを作り、書き込み先の
  ;;[ja] 仮引数には束縛できず、書き込みも呼び出し側に戻らないため。
  (define (vector-type? t)
    (and (pair? t) (memq (car t) '(make-vector vector)) #t))
  (define (cexp-cond-cast expr-local t-ref)
   (let ([te (expr->type expr-local)])
     (if (or (eq? te t-ref) (equal? te t-ref) 
	     ;(lset= equal? t-ref te) (lset= eq? t-ref te)
	     (and (vector-type? te) (vector-type? t-ref)))
	 (cexp expr-local)
	 (if (and (eq? t-ref Number)
		  (or (number-type? te)
		      (type-unknown->number-any-union-type? te unknown-type-list))) 
	     (cexp expr-local)
	     (cexp-with-cast expr-local t-ref)))))

  ;;[ja] 数値として使われる式 e を訳す。変数なら Number への条件付き
  ;;[ja] 変換を通し、それ以外はそのまま cexp に渡す。
  (define (cexp-num e) 
    ;;(cexp e)
    (if (symbol? e)  
    	(cexp-cond-cast e Number)
    	(cexp e))
    )
    
  ;; An index expression. A product of two or more non-literal factors is
  ;; computed in long long: the flat-array offset i*p+j of an n x p matrix
  ;; overflows int once n*p passes 2^31 (50000 x 50000, 20 GB of doubles),
  ;; while every factor still fits. Only the arithmetic changes -- sums and
  ;; differences keep their form, with their products widened -- and each
  ;; factor keeps its own type, so nothing outside the subscript is affected.
  (define (cexp-index e)
    (match e
      [`(,(? (lambda (o) (memq o '(+ -))) op) ,a ,b ,cs ...)
       (string-append "(" (string-join (map cexp-index (list* a b cs)) (symbol->string op)) ")")]
      [`(* ,a ,b ,cs ...)
       #:when (>= (length (filter (lambda (x) (not (number? x))) (list* a b cs))) 2)
       (let ([f (cexp-num a)])
         (string-append "((long long)" (if (symbol? a) f (string-append "(" f ")"))
                        "*" (string-join (map cexp-num (cons b cs)) "*") ")"))]
      [_ (cexp e)]))

  ;;[ja] 式の翻訳。match の巨大 cond。リテラル・変数・算術・vector-ref・
  ;;[ja] if(値位置)・let(束縛→ 先行文として積む)・関数適用など。
  ;;[ja] 「式の中に文が要る」場面は add-pre-cexp で外へ逃がす。
  ;; the declaration or a vector-set! of an int64-elements array: its
  ;; integer elements, at every depth, are std::int64_t
  ;; an integer literal, or a variable whose type is an integer's
  (define (exact-int-operand? e)
    (cond [(exact-integer? e) #t]
	  [(symbol? e) (let ([t (vtype e)])
			 (and (symbol? t) (regexp-match? #rx"^Int" (symbol->string t))))]
	  [else #f]))
  ;; and / or over a number: Scheme takes every number as true and gives
  ;; back the operand, C++ gives a bool and takes 0 as false.  Said at
  ;; translation, since the types are settled.
  (define (plainly-number? e)
    (match e
      [(? number?) #t]
      [(? symbol? x) (let ([t (vtype x)])
		       (and (symbol? t) (regexp-match? #rx"^(Double|Float|Int)" (symbol->string t))))]
      [`(,(or '+ '- '* '/ 'quotient 'remainder 'modulo 'max 'min 'abs 'expt 'sqrt) ,_ ...) #t]
      [_ #f]))
  (define (warn-numeric-truth op es)
    (when (ormap plainly-number? es)
      (eprintf "warning: (~a ..) has the number ~s as an operand: Scheme takes every number as true and returns the operand, C++ gives a bool and takes 0 as false~n"
	       op (let ([e (car (filter plainly-number? es))]) (if (symbol? e) (orgn e) e)))))
  ;; the characters of a string or character literal, as C++ writes them
  (define (c-escape s)
    (apply string-append
	   (for/list ([c s])
	     (case c
	       [(#\\) "\\\\"] [(#\") "\\\""] [(#\') "\\'"]
	       [(#\newline) "\\n"] [(#\tab) "\\t"] [(#\return) "\\r"]
	       [else (string c)]))))
  ;; an expression whose value is a double on the face of it
  (define (plainly-double? e)
    (match e
      [(? real? x) (inexact? x)]
      [(? symbol? x) (let ([t (vtype x)])
		       (and (symbol? t) (regexp-match? #rx"^(Double|Float)" (symbol->string t))))]
      [`(vector-ref ,v ,_)
       (let ([r (let root ([v v]) (match v [`(vector-ref ,w ,_) (root w)] [_ v]))])
	 (and (symbol? r)
	      (regexp-match? #rx"double" (format "~a" (sexp->cpptype r)))))]
      [`(,(or '/ 'exact->inexact 'sqrt 'exp 'log 'sin 'cos 'tan 'atan 'floor 'ceiling 'round 'truncate) ,_ ...) #t]
      [`(,(or '+ '- '* 'max 'min 'abs 'expt) ,xs ...) (ormap plainly-double? xs)]
      [_ #f]))
  (define (cexp expr [t-ref NoType])
    (if (and (not (int64-now))
             (match expr
               [`(,(or 'define 'vector-set!) ,X ,_ ...)
                (let ([r (vref-root X)])
                  (and (symbol? r) (memq (orgn r) int64-elem-names) #t))]
               [_ #f]))
        (parameterize ([int64-now #t]) (cexp-main expr t-ref))
        (cexp-main expr t-ref)))
  (define (cexp-main expr [t-ref NoType])
    ;(display (list "cexp " expr )) (newline)   
    (match
     expr
     ;; An operation a user binding declared: emit its C++ template over the
     ;; translated operands. At the head of the match for the same reason as
     ;; the stream clauses below -- later clauses match calls first.
     [`(,(? binding-op? BOP) ,BARGS ...)
      (for ([h (binding-op-headers BOP)]) (c-includes-add h))
      (apply format (binding-op-cpp BOP) (map (lambda (a) (cexp a)) BARGS))]
     ;; (cons a (delay b)) is a stream; wrap b in a C++11 lambda so it stays
     ;; delayed. Alpha conversion wraps an anonymous lambda as
     ;; (let ((L (lambda () ...))) L), so accept that shape too. This must sit
     ;; at the head of the match: a local-analysis variant and the function
     ;; name table both match cons first.
     [`(cons ,A (let ((,L (lambda () ,B ...))) ,L2))
      #:when (eq? L L2)
      (c-includes-adds (list "<functional>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::make_stream(~a,[=]() { return ~a; })"
	      (cexp A)
	      (cexp (if (= 1 (length B)) (car B) (cons 'begin B))))]
     [`(cons ,A (lambda () ,B ...))
      (c-includes-adds (list "<functional>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::make_stream(~a,[=]() { return ~a; })"
	      (cexp A)
	      (cexp (if (= 1 (length B)) (car B) (cons 'begin B))))]
     [(? boolean? X) (if (equal? X #t) "true" "false" ) ]
     ;; Scheme prints infinities as +inf.0/-inf.0, which C++ cannot
     ;; read back; NaN likewise. Every other number keeps its printed
     ;; form.
     [(? number? X)
      (cond [(and (real? X) (infinite? X))
             (if (positive? X)
                 "(std::numeric_limits<double>::infinity())"
                 "(-std::numeric_limits<double>::infinity())")]
            [(and (real? X) (nan? X))
             "(std::numeric_limits<double>::quiet_NaN())"]
            [else (number->string X)]) ]
     [(? string? X) (string-append "\"" (c-escape X) "\"")]
     [(? char? X)   (string-append "'" (c-escape (string X)) "'")]

     [(? symbol? X)  (cname X)]
      ;; (if (eq? t-ref NoType)  (cname X)
      ;; 	  (let ([tx (vtype X)])	
      ;; 	    (if (equal? t-ref tx) (cname X)
      ;; 		(str-a (cpptyp t-ref) "(" (cname X) ")"))))]


     ;; Parenthesised, unlike the arithmetic default below: an operand
     ;; embedded in a further expression (e.g. (* 1.0 (remainder x n))) needs
     ;; its own precedence protected, since % and * bind at the same level
     ;; and are left-associative in C++, so an unparenthesised "a % b" folds
     ;; into a surrounding "c*a % b" as (c*a) % b rather than c*(a % b).
     [`(quotient ,N ,M) (format "(~a / ~a)"  (cexp-num  N) (cexp-num  M))  ]
     ;; remainder had no rule and fell through to the binary default.
     [`(remainder ,N ,M) (format "(~a % ~a)" (cexp-num  N) (cexp-num  M))  ]
     ;; modulo takes the sign of the divisor, where % takes the
     ;; dividend's: (modulo -17 5) is 3 and -17 % 5 is -2.
     [`(modulo ,N ,M) (format "scm2cpp::modulo(~a, ~a)" (cexp-num  N) (cexp-num  M))  ]
     [`(atan ,X ,Y) (c-includes-add "<math.h>") (format "atan2(~a , ~a)"  (cexp-num  X) (cexp-num Y))  ]
     [`(abs ,X) (c-includes-add "<cmath>") (format "std::abs(~a)" (cexp-num  X)) ]
     [`(floor ,X) (c-includes-add "<cmath>") (format "std::floor(~a)" (cexp-num X)) ]
     [`(ceiling ,X) (c-includes-add "<cmath>") (format "std::ceil(~a)" (cexp-num X)) ]
     ;; round is to even on a tie, as Scheme's ((round 2.5) is 2.0):
     ;; nearbyint in the default rounding mode, not C's round
     [`(round ,X) (c-includes-add "<cmath>") (format "std::nearbyint(~a)" (cexp-num X)) ]
     [`(truncate ,X) (c-includes-add "<cmath>") (format "std::trunc(~a)" (cexp-num X)) ]
     [`(gcd ,X ,Y) (c-includes-add "<numeric>") (format "std::gcd(~a, ~a)" (cexp-num X) (cexp-num Y)) ]
     [`(lcm ,X ,Y) (c-includes-add "<numeric>") (format "std::lcm(~a, ~a)" (cexp-num X) (cexp-num Y)) ]
     [`(,(and op (or 'bitwise-and 'bitwise-ior 'bitwise-xor)) ,X ,Ys ...)
      (string-append "(" (string-join (map (lambda (a) (format "(~a)" (cexp-num a))) (cons X Ys))
				      (case op [(bitwise-and) " & "] [(bitwise-ior) " | "] [else " ^ "]))
		     ")") ]
     [`(bitwise-not ,X) (format "(~~(~a))" (cexp-num X)) ]
     [`(arithmetic-shift ,X ,K) (format "scm2cpp::shift(~a, ~a)" (cexp-num X) (cexp-num K)) ]
     [`(integer? ,X) (format "scm2cpp::is_integer(~a)" (cexp-num X)) ]
     ;; (expt x y) is the C library's pow, as numerical code written in C
     ;; calls it (scikit-learn's invscaling step, eta0 / pow(t, power_t))
     ;; Two integers: the exact power, as Scheme's (scm2cpp::expt).
     [`(expt ,(? exact-int-operand? X) ,(? exact-int-operand? Y))
      (format "scm2cpp::expt(~a, ~a)" (cexp-num X) (cexp-num Y)) ]
     [`(expt ,X ,Y) (c-includes-add "<cmath>") (format "std::pow(~a, ~a)" (cexp-num X) (cexp-num Y)) ]
     ;; Truncation toward zero matches R5RS only for non-negative values,
     ;; which is what (inexact->exact (floor x)) feeds it.
     [`(inexact->exact ,X) (format "std::int64_t(~a)" (cexp-num X)) ]
     ;; (exact->inexact n) is the conversion to double; unlike (* 1.0 n)
     ;; it leaves the type of n alone (a float-op in type-infer-hm.scm)
     [`(exact->inexact ,X) (format "double(~a)" (cexp-num X)) ]
     ;; C++ containers copy by value; the copy IS the expression.
     [`(vector-copy ,X) (format "(~a)" (cexp X)) ]
     [`(max ,X ,Y) (format "scm2cpp::max2( ~a , ~a )" (cexp-num X) (cexp-num Y)) ]
     [`(min ,X ,Y) (format "scm2cpp::min2( ~a , ~a )" (cexp-num X) (cexp-num Y)) ]
     ;; three or more: folded from the left
     [`(max ,X ,Y ,Z ,R ...) (cexp `(max (max ,X ,Y) ,Z ,@R))]
     [`(min ,X ,Y ,Z ,R ...) (cexp `(min (min ,X ,Y) ,Z ,@R))]
     [ (list (? op-float->float? Op) X) (c-includes-add "<math.h>") (format "~a(~a)" Op (cexp X ))  ]
     [`(not ,X) (format "!(~a)" (cexp X)) ]
     ;; and and or become the C++ short-circuit operators, so the operands are
     ;; evaluated in the same order and only as far as needed.  With no operand
     ;; Scheme gives #t and #f respectively.
     [`(and) "true"]
     [`(or)  "false"]
     [`(and ,E ...) (warn-numeric-truth 'and E) (format "(~a)" (string-join (map cexp E) " && "))]
     [`(or  ,E ...) (warn-numeric-truth 'or E) (format "(~a)" (string-join (map cexp E) " || "))]
     [`(,(and op (or 'char=? 'char<? 'char>? 'char<=? 'char>=?)) ,X ,Y)
      (format "(~a ~a ~a)" (cexp X)
	      (case op [(char=?) "=="] [(char<?) "<"] [(char>?) ">"] [(char<=?) "<="] [else ">="])
	      (cexp Y))]
     [`(zero? ,X) (format "(~a == 0 )" (cexp-num  X)) ]
     [`(positive? ,X) (format "(~a > 0 )" (cexp-num  X)) ]
     [`(negative? ,X) (format "(~a < 0 )" (cexp-num  X)) ]
     [`(even? ,X) (format "(~a % 2 == 0 )" (cexp-num  X)) ]
     [`(odd? ,X) (format "(~a % 2 != 0 )" (cexp-num  X)) ]
     ;; (< a b c): every neighbouring pair.  The middle operands are
     ;; written twice, so only names and constants; anything else is left
     ;; to fail as before rather than be evaluated twice.
     [`( ,(? op-num-num-bool? Op) ,X ,Y ,Z ,R ...)
      #:when (andmap (lambda (e) (not (pair? e))) (cons Y (cons Z R)))
      (let ([xs (cons X (cons Y (cons Z R)))])
	(cexp `(and ,@(map (lambda (a b) (list Op a b)) (drop-right xs 1) (cdr xs)))))]
     ;; begin where a value is wanted: the forms in order, the last
     ;; form's value, by value (a closure called on the spot)
     [`(begin ,E) (cexp E)]
     ;; ending in output it has no value to return (a stream has no copy)
     [`(begin ,E1 ,Es ... ,(and L (list* (or 'display 'newline) _)))
      (format "([&]{ ~a; }())" (string-join (map cexp (append (list E1) Es (list L))) "; "))]
     [`(begin ,E1 ,E2 ,R ...)
      (let ([es (cons E1 (cons E2 R))])
	(format "([&]{ ~a; return ~a; }())"
		(string-join (map cexp (drop-right es 1)) "; ") (cexp (last es))))]
     ;; One argument is a separate case.  The variadic clause below joins the
     ;; operands with the operator, and string-join emits no separator when the
     ;; list holds a single element, so (- x) came out as (x): the negation was
     ;; dropped and no error was reported.  A one-argument + or * is indeed the
     ;; argument itself, but - negates and / takes the reciprocal.
     ;; Two integers: the inferencer types (/ a b) as a double, and C++
     ;; would divide as integers and truncate.  Scheme's value is the
     ;; exact fraction; the double is its value.
     [`(/ ,(? exact-int-operand? X) ,(? exact-int-operand? Y))
      (format "(double(~a)/~a)" (cexp-num X) (cexp-num Y))]
     ;; Neither operand is plainly a double (a sum of integers over a
     ;; count, say): scm2cpp::div divides integers as doubles and
     ;; anything else as / does.
     [`(/ ,X ,Y)
      #:when (not (or (plainly-double? X) (plainly-double? Y)))
      (format "scm2cpp::div(~a, ~a)" (cexp-num X) (cexp-num Y))]
     ;; (/ a b c) divides twice: two at a time, by the rules above
     [`(/ ,X ,Y ,Z ,R ...) (cexp `(/ (/ ,X ,Y) ,Z ,@R))]
     [`(- ,X) (format "(-(~a))" (cexp-num X))]
     [`(/ ,X) (format "(1.0/(~a))" (cexp-num X))]
     [`( ,(? op-num-num-num? Op) ,V-list ...)
      (string-append "("
		     ;; (- x -1): x--1 is a decrement
		     (string-join (for/list ([v V-list] [i (in-naturals)])
				    (let ([s (cexp-num v)])
				      (if (and (eq? Op '-) (> i 0) (regexp-match? #rx"^-" s)) (format "(~a)" s) s)))
				  (symbol->string Op)) ")")]
     [`( ,(? op-num-num-bool? Op) ,X ,Y) 
      (when (equal? Op '=) (set! Op '==))
      (format "~a ~a ~a" (cexp X) Op (cexp Y))]
     ;; [`(lambda ,params ,E ... ) 
     ;;  (clambda expr (gensym 'lambda) #false #false) ]
     [`(set! ,X ,Y) (format "~a = ~a" (cexp X) (cexp Y) )]
     ;; << binds tighter than a comparison
     [`(display ,(and X (list (? op-num-num-bool? _) _ _)))
      (c-includes-add "<iostream>") (format "std::cout << (~a)" (cexp X))]
     [`(display ,X)  (c-includes-add "<iostream>") (format "std::cout << ~a" (cexp X))]
     ['(newline)  (c-includes-add "<iostream>") (format "std::cout << std::endl") ]
     [`(vector-ref ,X ,N) (format "~a[~a]"  (cexp X) (cexp-index N))] 
     [`(vector-set! ,X ,N ,V)(format "~a[ ~a ] = ~a " (cexp X)(cexp-index N)
				     (cexp-typed V (elem-type-of X)))]
     [`(vector-length ,X)
      (let ((x (
		;expr->expand-type
		expr->type
		X)))
	;(display (list 'vec-len-cexp X x))(newline)
	(match 
	 x
	 [`(make-vector ,N ,V)
	  (cond [(number? N) (format "~a" N)]
		;; any other extent -- left open by inference, or an
		;; expression of some caller's names, out of scope here:
		;; ask the container
		[else (format "std::int64_t((~a).size())" (cexp X))])]
	 [`(vector ,E ...) (format "~a" (length E))]
	 [ _ (format "std::int64_t((~a).size())" (cexp X))  ]))]	    
     ;; [`(make-vector ,N1 ,V1)]
     ;; [`(make-vector ,N ,V)  `(make-vector ,N ,(inf V)  )]
     [`(if ,E1 ,E2 ,E3)	(format "( ( ~a ) ? (~a) : (~a) )" (cexp E1) (cexp E2) (cexp E3)) ]
     [`(cond (,X ,E) ...)
      ;(display (list 'cond-cexp X E))(newline)
     	(format 
     	 "( ~a )"
     	 (str-j 
     	  (append
     	   (map
     	    (lambda (x y)(format "( ~a ) ? ( ~a )" (cexp x)(cexp y))) 
     	    (drop-right X 1) (drop-right E 1) )
     	   (list (apply str-a
     	    (cons (format "( ~a )" (cexp (last E)))
     		  (make-list (- (length E) 1) ")")))))
     	  " : ( "))]
     [(or `(define ,(? symbol? X) (make-vector ,(? number? N) ,V))
	  `(define ,(? symbol? X) (make-list ,(? number? N) ,V)))
      ;;(display (list "def make vec " X N V expr)) (newline)(display (list (cpptype (expr->type V) ) (cpptype (expand-type X env-type-local) ))) (newline)
      ;; The vector representation follows the back end. Thrust needs the data
      ;; in device memory, and offloading a boost::array is not portable, so
      ;; under gpu a plain array is emitted and filled by a loop.
      (cond
       ;; one handed whole to a function stays a host array: the
       ;; function's parameter is a host array or a view
       [(and (equal? (getenv "SCM2CPP_PARALLEL") "thrust")
	     (not (hash-ref thrust-host-vars X #f)))
	(c-includes-add "<thrust/device_vector.h>")
	(format "thrust::device_vector<~a> ~a(~a,~a)"
		(vector-elem-cpptype X V) (cexp X) N (cexp V))]
       [(and (equal? (getenv "SCM2CPP_PARALLEL") "gpu")
	     (not (hash-ref thrust-host-vars X #f)))
	(format "~a ~a[~a]; for(int scm2cpp_i=0;scm2cpp_i<~a;scm2cpp_i++) ~a[scm2cpp_i]=~a"
		(vector-elem-cpptype X V) (cexp X) N N (cexp X) (cexp V))]
       ;; A large one does not fit the stack (8 MB by default; the
       ;; program died at the declaration): it is made on the heap and
       ;; named by a reference, the type as before.
       ;;[ja] 大きな固定長配列はスタックに入らないので、ヒープに確保して参照で名前を付ける。
       [(and (not (hash-ref global-variable-names X #f))	; a global is not on the stack
	     (> (* N (let count ([v V])
		  (match v
		    [`(make-vector ,(? exact-nonnegative-integer? k) ,w) (* k (count w))]
		    [`(vector ,es ...) (length es)]
		    [_ 1])))
		large-array-elements))
	(c-includes-adds (list "<array>" "<memory>" "\"scm2cpp.hpp\""))
	(let ([t (format "std::array<~a,~a>" (vector-elem-cpptype X V) N)] [x (cexp X)])
	  (format "std::unique_ptr<~a> ~a_heap(new ~a); ~a& ~a = *~a_heap; ~a.fill(~a)"
		  t x t t x x x (cexp-typed V (elem-type-of X))))]
       [else
	(c-includes-adds (list "<array>" "\"scm2cpp.hpp\""))
	(format "std::array<~a,~a> ~a = scm2cpp::filled_array<~a,~a>(~a)"
		(vector-elem-cpptype X V) N (cexp X)
		(vector-elem-cpptype X V) N (cexp-typed V (elem-type-of X)) )])
      ]
     [(or 
       `(define ,(? symbol? X) (make-vector ,N ,V))
       `(define ,(? symbol? X) (make-list ,N ,V)))
      (c-includes-add "<vector>")
      ;; N is an expression here, not a literal, and must be translated;
      ;; it reached the output as a raw s-expression before.
      (format "~a ~a(~a,~a)" (vector-of (vector-elem-cpptype X V)) (cexp X) (cexp N)
	      (cexp-typed V (elem-type-of X)))]
     [(or `(make-vector ,(? number? N) ,V)
	  `(make-list ,(? number? N) ,V))
      (c-includes-adds (list "<array>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::filled_array<~a,~a>(~a)"  (sexp->cpptype-elem V) N (cexp V) )]
     [(or
       `(make-vector ,N ,V)
       `(make-list ,N ,V))
      (c-includes-add "<vector>")
      ;; The extent is an expression -- (* n n) reaches here from a
      ;; make-vector in return position -- so it must go through cexp;
      ;; written raw it comes out as prefix Scheme inside the C++.
      (format "~a(~a,~a)" (vector-of (sexp->cpptype-elem V)) (cexp N) (cexp V))]
     ;; A (vector e ...) literal. Inference already types it as a
     ;; fixed-extent array of the first element's type; the runtime's
     ;; make_array builds that boost::array in one expression, casting
     ;; the later elements to the first one's type. Before this clause
     ;; the literal fell through to the call path and came out as the
     ;; undefined function vector(...).
     [`(vector ,E1 ,Es ...)
      (c-includes-adds (list "<boost/array.hpp>" "\"scm2cpp.hpp\""))
      ;; integer elements are int (cpptype-elem): name it, or the
      ;; std::int64_t scalars would make an array of int64
      (format "scm2cpp::make_array~a(~a)"
	      (cond [(string? E1) "<std::string>"]	; not const char*
		    [(not (equal? (sexp->cpptype E1) "std::int64_t")) ""]
		    [(ormap plainly-double? Es) "<double>"]
		    [(int64-now) "<std::int64_t>"]
		    [else "<int>"])
	      (string-join (map cexp (cons E1 Es)) ","))]
     ;; Build a (list e ...) value. std::list rather than std::vector, because
     ;; uniform_sequence_to_boost_ptr_sequence_view maps a vector to
     ;; ptr_vector, which has no push_front, so cons would not compile.
     [`(list ,params ...)
      (let ([ts (map (lambda (p) (sexp->cpptype p)) params)])
	(cond
	 [(null? params)
	  (c-includes-add "<list>")
	  "std::list<int>()"]
	 [(list-all-equal? ts)
	  (c-includes-add "<list>")
	  (format "std::list<~a>{~a}" (car ts) (str-j (map cexp params) ","))]
	 [else
	  (c-includes-add "<boost/fusion/include/list.hpp>")
	  (format "boost::fusion::make_list(~a)" (str-j (map cexp params) ","))]))]
     ;; Hash tables. A table is declared empty from its inferred type;
     ;; (make-hash) has no type of its own, so it only appears as an
     ;; initialiser. hash-ref with no default is .at(), which throws
     ;; where Racket raises; with a default it is a count() test, one
     ;; lookup more than a find() would cost but readable.
     [`(define ,(? symbol? X) (make-hash))
      (format "~a ~a" (sexp->cpptype X) (cexp X))]
     [`(hash-ref ,H ,K) (format "~a.at(~a)" (cexp H) (cexp K))]
     [`(hash-ref ,H ,K ,D)
      (format "( ~a.count(~a) ? ~a.at(~a) : (~a) )" (cexp H) (cexp K) (cexp H) (cexp K) (cexp D))]
     [`(hash-set! ,H ,K ,V) (format "~a[ ~a ] = ~a " (cexp H) (cexp K) (cexp V))]
     [`(hash-has-key? ,H ,K) (format "( ~a.count(~a) > 0 )" (cexp H) (cexp K))]
     [`(hash-count ,H) (format "(std::int64_t)~a.size()" (cexp H))]
     ;; A memoised call (scm2cpp.hpp's memo_get): E runs only when the
     ;; key -- scalars, and (memo-range V N) for V's first N elements --
     ;; is not in the table yet.
     [`(memo-call ,M ,E ,ks ...)
      (format "scm2cpp::memo_get(~a, scm2cpp::memo_key()~a.str(), [&]() { return ~a; })"
              (cexp M)
              (apply string-append
                     (for/list ([k ks])
                       (match k
                         [`(memo-range ,V ,N) (format ".add_range(~a, ~a)" (cexp V) (cexp N))]
                         [_ (format ".add(~a)" (cexp k))])))
              (cexp E))]
     ;; A vector of integer literals whose elements a later write makes
     ;; real is an array of double: the literal says so too (it was
     ;; make_array<int>, which does not convert).
     ;;[ja] 整数の定数で作ったベクタに後から実数を書く場合、配列は double なので定数側も合わせる。
     [`(define ,(? symbol? X) (vector ,E1 ,Es ...))
      #:when (and (let ([t (elem-type-of X)]) (and t (equal? (cpptype-elem t) "double")))
		  (equal? (sexp->cpptype E1) "std::int64_t")
		  (not (ormap plainly-double? Es)))
      (c-includes-adds (list "<boost/array.hpp>" "\"scm2cpp.hpp\""))
      (format "~a ~a = scm2cpp::make_array<double>(~a)" (sexp->cpptype X) (cexp X)
	      (string-join (map cexp (cons E1 Es)) ","))]
     [`(define ,(? symbol? X) ,E)
      ;; A local whose type the inference did not settle has no name to be
      ;; declared with: the type is either an unknown that never got
      ;; resolved, or a template parameter belonging to some other
      ;; function and not in scope here. The initializer knows, so let it
      ;; say -- auto rather than decltype(auto), because this is a value
      ;; declaration and decltype(auto) would bind a reference wherever
      ;; the initializer happens to be an lvalue, aliasing what the
      ;; current emission copies.
      (let* ([t (sexp->cpptype X)]
	     ;; Template parameter names are the variable's own name with
	     ;; Type appended, so a bare one of that shape which the
	     ;; enclosing function does not declare belongs to another
	     ;; function and is not a type here. A rendering that still
	     ;; carries an unresolved type is not a type anywhere.
	     [in-scope current-template-names]
	     [unresolved?
	      (and (string? t)
		   (or (regexp-match? #px"\\bUnknown" t)
		       (and (regexp-match? #px"^[A-Za-z_][A-Za-z0-9_]*Type[0-9]*$"
					   (string-trim t))
			    (not (member (string-trim t) in-scope)))))])
	(format "~a ~a = ~a" (if unresolved? "auto" t) (cexp X) (cexp E))) ]
     [`(quote ,(? symbol? X) ) (format  "scm2cpp::symbol(\"~a\")" X) ]

     [`( ,(? cpp-function-name-correspond-alist? f) ,E ... )
      ;(display (list f E))(newline) 
      (format "~a (~a)" 
	      (cpp-function-name-in-correspond-alist f)
	      (string-join (map cexp E) " , "))
     	      ;(map cexp E)
      ]

     [_ (cexp-with-local-analysis expr t-ref)]
     ))
  ;; Does the body ever make V name a different object than its initialiser?
  ;; (set! V INIT) is the redundant self-assignment the FFT benchmark writes
  ;; and leaves V an alias; (set! V SOMETHING-ELSE) would not.
  ;;[ja] 本体 expr の中に、変数 v を初期化子 init 以外のものに付け替える
  ;;[ja] set! があるかを返す。(set! v init) という自己代入は別名関係を
  ;;[ja] 保つので数えない。参照束縛にしてよいかの判定に使う。
  (define (set!-repoints? expr v init)
    (cond
      [(and (pair? expr) (eq? (car expr) 'set!)
	    (pair? (cdr expr)) (eq? (cadr expr) v))
       (not (and (pair? (cddr expr)) (eq? (caddr expr) init)))]
      [(pair? expr) (or (set!-repoints? (car expr) v init)
			(set!-repoints? (cdr expr) v init))]
      [else #f]))

  ;; A let binding whose initialiser is another container variable is an alias
  ;; in Scheme: after (let ((ar areal)) ...) the two names denote one vector,
  ;; so a vector-set! through ar is visible through areal and to the caller.
  ;; Declaring a fresh container and copying loses every such write -- the FFT
  ;; benchmark transformed a copy and returned its input untouched. Bind a
  ;; reference instead. That is sound while the name is never re-pointed:
  ;; Scheme's set! would rebind the name, where assignment through a reference
  ;; would overwrite the aliased object, so that case keeps the copy.
  ;; The copy that case falls back to is not what Scheme means either: after
  ;; (set! v w) a write through v hits w's vector, where the copy keeps them
  ;; apart. Faithful emission would need a pointer, since a C++ reference
  ;; cannot be re-pointed, and every use of the name would have to
  ;; dereference. Until that exists, say so rather than emit a silent
  ;; divergence -- the FFT benchmark spent years passing while returning its
  ;; input, which is what silence costs.
  ;;[ja] let の束縛 1 つを C++ の宣言文字列にする。初期化子が別のコンテナ
  ;;[ja] 変数で、本体中で付け替えられないなら参照として束縛し、Scheme の
  ;;[ja] 別名の意味を保つ。付け替えがある場合はコピーになるので警告を
  ;;[ja] 出してから通常の define として訳す。
  ;; A row read out of an array, (let ((row (vector-ref m i))) ..), is the
  ;; same vector as m's row in Scheme; declared by value it is a copy of
  ;; the whole row each time the let runs (for/sum's in-vector clauses bind
  ;; rows this way, and a box sum ran 4x slower for it).  It is bound as a
  ;; const reference when that cannot be told from the copy: the body uses
  ;; the row only as the vector of vector-ref / vector-length, and uses the
  ;; array it came from only that way too (no write, no call, no set!, no
  ;; capture), so neither side changes while the reference lives.
  ;;[ja] 配列から取り出した行 (let ((row (vector-ref m i))) ..) は Scheme では
  ;;[ja] m の行そのもの。値で宣言すると let のたびに行をまるごとコピーする
  ;;[ja] (for/sum の in-vector が行をこう束縛し、箱の和が 4 倍遅かった)。
  ;;[ja] 本体が行も元の配列も vector-ref / vector-length の配列としてしか
  ;;[ja] 使わない(書かない、渡さない、set! しない、捕まえない)ときだけ、
  ;;[ja] コピーと区別できないので const 参照で束縛する。
  (define (ref-chain-root e)
    (match e
      [`(vector-ref ,(? symbol? s) ,_) s]
      [`(vector-ref ,s ,_) (ref-chain-root s)]
      [_ #f]))
  (define (read-only-in? body names)
    (let walk ([e body])
      (match e
        [(? symbol?) (not (memq e names))]
        [`(quote ,_) #t]
        ;; bindings: the inits are read; a name bound to a read of the row
        ;; or the array may itself be a row of it, so it is guarded too
        [`(,(or 'let 'let*) ,(? symbol?) ,(? list? bs) ,body ...)
         (and (andmap (lambda (b) (and (pair? b) (pair? (cdr b)) (walk (cadr b)))) bs)
              (read-only-in? body (append (guarded bs names) names)))]
        [`(,(or 'let 'let*) ,(? list? bs) ,body ...)
         (and (andmap (lambda (b) (and (pair? b) (pair? (cdr b)) (walk (cadr b)))) bs)
              (read-only-in? body (append (guarded bs names) names)))]
        [`(do ,(? list? bs) ,test ,body ...)
         (and (andmap (lambda (b) (and (pair? b) (andmap walk (cdr b)))) bs)
              (read-only-in? (cons test body) (append (guarded bs names) names)))]
        [`(,(or 'vector-ref 'vector-length) ,(? symbol? s) ,rest ...)
         (andmap walk rest)]
        [`(lambda ,_ ...) (not (sexp-mentions? e names))]
        [`(set! ,x ,val)
         (and (not (memq x names))
              (not (and (sexp-mentions? val names) (container-type? (vtype x))))
              (walk val))]
        ;; a write into the row or the array, or the row handed to anything
        ;; but arithmetic and the reads, ends it
        [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
         (and (not (sexp-mentions? tgt names)) (andmap walk rest))]
        [`(,(? symbol? f) ,args ...)
         #:when (and (not (memq f '(vector-ref vector-length + - * / quotient remainder
                                    modulo min max abs sqrt exp log expt floor
                                    = < > <= >= not and or if when unless cond begin
                                    let let* do display newline)))
                     (ormap (lambda (a) (and (pair? a) (eq? (car a) 'vector-ref)
                                             (sexp-mentions? a names)))
                            args))
         #f]
        [(? pair?) (and (walk (car e)) (let tail ([r (cdr e)])
                                         (cond [(pair? r) (and (walk (car r)) (tail (cdr r)))]
                                               [(null? r) #t]
                                               [else (walk r)])))]
        [_ #t])))
  (define (guarded bs names)
    (for/list ([b bs] #:when (and (pair? b) (pair? (cdr b)) (symbol? (car b))
                                  (sexp-mentions? (cadr b) names)
                                  (container-type? (vtype (car b)))))
      (car b)))
  (define (sexp-mentions? e names)
    (cond [(symbol? e) (and (memq e names) #t)]
          [(pair? e) (or (sexp-mentions? (car e) names) (sexp-mentions? (cdr e) names))]
          [else #f]))
  ;; The C++ names declared so far in the function being emitted: its
  ;; parameters, then every let and do variable as it is reached.  A
  ;; renamed variable (alpha conversion: a -> a1) is emitted under its
  ;; original name, and a let is emitted into the block it stands in, so
  ;; a let that binds a name of this list again would redeclare it; such
  ;; a let gets a block of its own.  Branches and loop bodies start a
  ;; list of their own (in-c-block); elsewhere a name of a block that
  ;; has since closed costs a pair of braces and nothing else.
  ;;[ja] 出力中の関数でこれまでに宣言した C++ の名前。同じ名前をもう一度
  ;;[ja] 束縛する let は自分のブロックに入れる。
  ;; Run thunk with no pre-statements pending and put the pending ones
  ;; back afterwards: for a statement emitted inside another whose own
  ;; pre-statements (closures of its header's expressions) are still
  ;; waiting to go before it.
  (define (keep-pre-cexp thunk)
    (let ([pending (stack-top pre-cexp)])
      (stack-set! pre-cexp 0 "")
      (let ([r (thunk)])
	(stack-set! pre-cexp 0 (str-a pending (stack-top pre-cexp)))
	r)))
  (define fn-declared '())
  ;; thunk emits the inside of a C++ block of its own ({ .. } of a
  ;; branch or of a loop body): names declared outside may be declared
  ;; again there, except the ones in keep (a for's own variables), and
  ;; what it declares is gone when it closes.
  (define (in-c-block thunk [keep '()])
    (let ([saved fn-declared])
      (set! fn-declared keep)
      (let ([r (thunk)])
	(set! fn-declared saved)
	r)))
  (define (with-fn-declared params thunk)
    (let ([saved fn-declared])
      (set! fn-declared
	    (let loop ([p params])
	      (cond [(pair? p) (cons (cname (car p)) (loop (cdr p)))]
		    [(symbol? p) (list (cname p))]
		    [else '()])))
      (let ([r (thunk)])
	(set! fn-declared saved)
	r)))
  ;; does e mention a variable that is emitted under one of these names
  (define (mentions-cname? e cnames)
    (cond [(symbol? e) (and (member (cname e) cnames) #t)]
	  [(pair? e) (or (mentions-cname? (car e) cnames) (mentions-cname? (cdr e) cnames))]
	  [else #f]))
  ;; "type name = init" (the text of a declaration) with the init moved
  ;; into a temporary declared before every variable of the group: the
  ;; pair (temporary's declaration . the declaration reading it).  A
  ;; text of another shape is left as it is.
  (define (init-through-temp decl name sfx)
    (let ([m (regexp-match #rx"^(.*?) = (.*)$" decl)])
      (if (and m (not (regexp-match? #rx";" decl)))
	  (cons (format "auto && ~a~a = ~a;" name sfx (caddr m))
		(format "~a = ~a~a" (cadr m) name sfx))
	  (cons "" decl))))
  ;; One row in two places.  A Scheme vector put into two places is one
  ;; vector, and C++ would hold a copy in each.  Where that can be seen
  ;; -- the row is written -- the array's rows (and the name the row
  ;; came under) are declared as scm2cpp::shared handles, which copy as
  ;; Scheme does.  This is done for an array that stays in the function:
  ;; read, written and measured, nothing else; one that is handed on or
  ;; captured keeps its copies and the warning.
  ;;   'rows-same  (make-vector n row), rows written and none replaced
  ;;   'rows-list  (vector .. r ..) with r a handle
  ;;   'rows-own   rows moved by (vector-set! m i (vector-ref m j))
  ;;   'handle     r, a fresh vector that goes into such a (vector ..)
  ;;[ja] 1 本の行が 2 か所にある形。行に書き込みがあって違いが見えるとき、行(と行の元の名前)を
  ;;[ja] scm2cpp::shared(コピーが同じベクタを指すハンドル)で宣言する。関数の中に閉じた配列だけ。
  (define shared-vars (make-hasheq))
  (define (row-writes v body)		; -> a row's element written?, a row replaced?
    (define vn (alias-name v))
    (let walk ([e body] [ew #f] [rp #f])
      (match e
        [`(quote ,_) (values ew rp)]
        [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
         (let-values ([(ew2 rp2)
                       (for/fold ([ew ew] [rp rp]) ([x (cons tgt rest)]) (walk x ew rp))])
           (cond [(and (symbol? tgt) (eq? (alias-name tgt) vn)) (values ew2 #t)]
                 [(memq vn (alias-roots tgt)) (values #t rp2)]
                 [else (values ew2 rp2)]))]
        [(? pair?) (let-values ([(a b) (walk (car e) ew rp)]) (walk (cdr e) a b))]
        [_ (values ew rp)])))
  ;; an element of v written in body: by vector-set!, or by a function
  ;; that writes the parameter v (or a row of v) is handed to
  (define (elements-written? v body)
    (define vn (alias-name v))
    (define (rooted? x) (and (memq vn (alias-roots x)) #t))
    (let walk ([e body])
      (match e
        [`(quote ,_) #f]
        [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
         (or (and (not (and (symbol? tgt) (eq? (alias-name tgt) vn) (nested-rows? v))) (rooted? tgt))
             (ormap walk (cons tgt rest)))]
        [`(,(? symbol? f) ,args ...)
         #:when (hash-ref mutation-summary f #f)
         (or (for/or ([i (hash-ref mutation-summary f)])
               (and (< i (length args)) (rooted? (list-ref args i))))
             (ormap walk args))]
        [(? pair?) (and (list? e) (ormap walk e))]
        [_ #f])))
  ;; the variable a function's body ends with, bound by a let the body ends with
  (define (tail-bound-var body)
    (and (pair? body) (list? body)
         (match (last body)
           [`(,(or 'let 'let*) (,(? pair? bs) ...) ,es ...)
            #:when (pair? es)
            (let ([t (last es)])
              (if (and (symbol? t) (assq t bs)) t (tail-bound-var es)))]
           [`(begin ,es ...) (tail-bound-var es)]
           [_ #f])))
  ;; body without v as the value it ends with
  (define (drop-tail-var body v)
    (cond [(not (and (pair? body) (list? body))) body]
          [else
           (let ([t (last body)] [front (drop-right body 1)])
             (match t
               [(== v eq?) front]
               [`(,(and k (or 'let 'let*)) (,(? pair? bs) ...) ,es ...)
                (append front (list `(,k ,bs ,@(drop-tail-var es v))))]
               [`(begin ,es ...) (append front (list `(begin ,@(drop-tail-var es v))))]
               [_ body]))]))
  ;; every call of F in the program is held by a name used as rows-local?
  ;; allows, or indexed where it stands; and there is such a call
  (define (return-held-ok? F)
    (define calls 0)
    (define (walk e)
      (match e
        [`(quote ,_) #t]
        [(? symbol?) (not (eq? e F))]
        [`(,(or 'vector-ref 'vector-length) (,(== F eq?) ,args ...) ,rest ...)
         (set! calls (+ calls 1))
         (and (andmap walk args) (andmap walk rest))]
        [`(,(and k (or 'let 'let*)) (,(? pair? bs) ...) ,es ...)
         #:when (ormap (lambda (b) (match b [`(,(? symbol?) (,(== F eq?) ,_ ...)) #t] [_ #f])) bs)
         (let loop ([bs bs])
           (cond [(null? bs) (andmap walk es)]
                 [else
                  (match (car bs)
                    [`(,(? symbol? h) (,(== F eq?) ,args ...))
                     (set! calls (+ calls 1))
                     (and (andmap walk args)
                          (rows-local? h (if (eq? k 'let) es (append (map cdr (cdr bs)) es)))
                          (loop (cdr bs)))]
                    [`(,_ ,init) (and (walk init) (loop (cdr bs)))]
                    [_ #f])]))]
        [(? pair?) (and (walk (car e)) (walk (cdr e)))]
        [_ #t]))
    (set! rows-local-asking #t)
    (begin0
      (and (for/and ([(g d) top-function-forms])
             (match d
               [`(define (,_ ,_ ...) ,body ...) (walk body)]
               [_ #t]))
           (walk top-other-forms)
           (> calls 0))
      (set! rows-local-asking #f)))
  (define return-candidate #f)
  (define rows-local-asking #f)
  (define (rows-local? v body0)		; v only read, written and measured
    (define body (if (and return-candidate (eq? v return-candidate)) (drop-tail-var body0 v) body0))
    (let walk ([e body])
      (match e
        [`(quote ,_) #t]
        [(? symbol?) (not (eq? e v))]
        [`(,(or 'vector-ref 'vector-length) ,(== v eq?) ,rest ...) (andmap walk rest)]
        [`(vector-set! ,(== v eq?) ,rest ...) (andmap walk rest)]
        ;; what a call that returns its argument was rewritten to
        [`(,(or 'vector-ref 'vector-length) (begin ,pre ... ,(== v eq?)) ,rest ...)
         (and (andmap walk pre) (andmap walk rest))]
        ;; a second name for it, used the same way
        [`(,(and k (or 'let 'let*)) (,(? pair? bs) ...) ,es ...)
         #:when (ormap (lambda (b) (match b [`(,(? symbol?) ,(== v eq?)) #t] [_ #f])) bs)
         (let loop ([bs bs])
           (cond [(null? bs) (andmap walk es)]
                 [else
                  (match (car bs)
                    [`(,(? symbol? h) ,(== v eq?))
                     (and (rows-local? h (if (eq? k 'let) es (append (map cdr (cdr bs)) es)))
                          (loop (cdr bs)))]
                    [`(,_ ,init) (and (walk init) (loop (cdr bs)))]
                    [_ #f])]))]
        ;; a closure holds it by the type it is declared with (shared-decl-types)
        [`(lambda ,_ ,es ...) (andmap walk es)]
        ;; handed to a function of the program, which then takes it as it is held
        [`(,(? symbol? f) ,args ...)
         #:when (and (shared-here?) (hash-has-key? mutation-summary f) (memq v args))
         (for/and ([a args] [i (in-naturals)])
           (cond [(not (eq? a v)) (walk a)]
                 ;; asked only: nothing is granted while a question is put
                 [rows-local-asking (not (hash-ref shared-param-refused (cons f i) #f))]
                 [else (shared-param-ok? f i)]))]
        [(? pair?) (and (walk (car e)) (walk (cdr e)))]
        [_ #t])))
  (define (count-mentions e x)
    (cond [(eq? e x) 1]
          [(pair? e) (+ (count-mentions (car e) x) (count-mentions (cdr e) x))]
          [else 0]))
  (define (fresh-row? e) (match e [`(,(or 'make-vector 'vector) ,_ ...) #t] [_ #f]))
  (define (nested-rows? v)
    (match (vtype v)
      [`(make-vector ,_ ,T) (and (container-type? T)
                                 (not (match T [`(make-vector ,_ ,T2) (container-type? T2)] [_ #f])))]
      [_ #f]))
  ;; (vector-set! m i (vector-ref m j)) that is no exchange of two rows
  (define (moves-row? v body)
    (let walk ([e body])
      (and (pair? e) (list? e)
           (or (for/or ([x e] [next (append (cdr e) (list #f))])
                 (match x
                   [`(vector-set! ,(== v eq?) ,_ (vector-ref ,(== v eq?) ,j))
                    (not (match next [`(vector-set! ,(== v eq?) ,(== j) ,_) #t] [_ #f]))]
                   [_ #f]))
               (ormap walk e)))))
  ;; v handed to a function of the program that moves a row of that parameter
  (define (moved-by-call? v body)
    (let walk ([e body])
      (match e
        [`(quote ,_) #f]
        [`(,(? symbol? f) ,args ...)
         #:when (and (hash-has-key? mutation-summary f) (memq v args))
         (or (for/or ([a args] [i (in-naturals)])
               (and (eq? a v) (param-moves-row? f i '())))
             (ormap walk args))]
        [(? pair?) (and (list? e) (ormap walk e))]
        [_ #f])))
  (define (param-moves-row? f i seen)
    (define d (hash-ref top-function-forms f #f))
    (and d (not (member (cons f i) seen))
         (match d
           [`(define (,_ ,ps ...) ,body ...)
            (and (< i (length ps))
                 (let ([p (list-ref ps i)] [seen (cons (cons f i) seen)])
                   (or (moves-row? p body)
                       (let walk ([e body])
                         (match e
                           [`(quote ,_) #f]
                           [`(,(? symbol? g) ,args ...)
                            #:when (and (hash-has-key? top-function-forms g) (memq p args))
                            (or (for/or ([a args] [j (in-naturals)])
                                  (and (eq? a p) (param-moves-row? g j seen)))
                                (ormap walk args))]
                           [(? pair?) (and (list? e) (ormap walk e))]
                           [_ #f])))))]
           [_ #f])))
  ;; (array row #f #f) for each (vector-set! array i row) of two names in
  ;; body, and (array row f j) for each call of a function f of the
  ;; program that does this with the two parameters; j is the row's index
  (define (row-stores body)
    (let walk ([e body] [acc '()])
      (match e
        [`(quote ,_) acc]
        [`(vector-set! ,(? symbol? m) ,i ,(? symbol? x)) (walk i (cons (list m x #f #f) acc))]
        [`(,(? symbol? f) ,args ...)
         #:when (hash-has-key? top-function-forms f)
         (let ([acc (for*/fold ([acc acc]) ([(a i) (in-indexed args)] [(b j) (in-indexed args)])
                      (if (and (symbol? a) (symbol? b) (not (= i j)) (param-stores-row? f i j '()))
                          (cons (list a b f j) acc)
                          acc))])
           (for/fold ([acc acc]) ([a args]) (walk a acc)))]
        [(? pair?) (if (list? e) (for/fold ([acc acc]) ([x e]) (walk x acc)) acc)]
        [_ acc])))
  (define (param-stores-row? f i j seen)
    (define d (hash-ref top-function-forms f #f))
    (and d (not (member (list f i j) seen))
         (match d
           [`(define (,_ ,ps ...) ,body ...)
            (and (< i (length ps)) (< j (length ps))
                 (let ([pm (list-ref ps i)] [pr (list-ref ps j)] [seen (cons (list f i j) seen)])
                   (and (symbol? pm) (symbol? pr)
                        (let walk ([e body])
                          (match e
                            [`(quote ,_) #f]
                            [`(vector-set! ,(== pm eq?) ,_ ,(== pr eq?)) #t]
                            [`(,(? symbol? g) ,args ...)
                             #:when (hash-has-key? top-function-forms g)
                             (or (for*/or ([(a k) (in-indexed args)] [(b l) (in-indexed args)])
                                   (and (eq? a pm) (eq? b pr) (not (= k l))
                                        (param-stores-row? g k l seen)))
                                 (ormap walk args))]
                            [(? pair?) (and (list? e) (ormap walk e))]
                            [_ #f])))))]
           [_ #f])))
  ;; x, put into a slot somewhere in the forms, is seen again: named
  ;; after the store, or stored inside a loop (so into several slots).
  ;; A vector made, filled and put away once is no shared vector.
  (define (used-after-store? x forms)
    (define (stores? f) (ormap (lambda (s) (eq? (cadr s) x)) (row-stores (list f))))
    (define (loop? f)
      (match f
        [`(do ,_ ...) #t]
        [`(let ,(? symbol?) ,_ ...) #t]
        [`(,(or 'for-each 'vector-for-each 'map) ,_ ...) #t]
        [_ #f]))
    (let seq ([fs forms])
      (cond [(not (pair? fs)) #f]
            [(and (pair? (car fs)) (list? (car fs)) (stores? (car fs)))
             (let ([f (car fs)])
               (or (> (count-mentions (cdr fs) x) 0)
                   (loop? f)
                   (seq (cdr f))
                   (seq (cdr fs))))]
            [else (seq (cdr fs))])))
  ;; (init . scope) of the let in body that binds x
  (define (let-scope-of x body)
    (let find ([e body])
      (match e
        [`(quote ,_) #f]
        [`(,(and k (or 'let 'let*)) (,(? pair? bs) ...) ,es ...)
         (or (let loop ([bs bs])
               (cond [(null? bs) #f]
                     [(and (eq? (caar bs) x) (pair? (cdar bs)))
                      (cons (cadar bs) (if (eq? k 'let) es (append (map cdr (cdr bs)) es)))]
                     [else (loop (cdr bs))]))
             (ormap find (cdr e)))]
        [(? pair?) (and (list? e) (ormap find e))]
        [_ #f])))
  (define (shared-here?)		; not where the arrays go to a device
    (not (member (getenv "SCM2CPP_PARALLEL") '("cuda" "gpu" "acc" "thrust"))))
  (define (shared-kind v init body)
    (define (decide ok text)
      (cond [(and ok (shared-here?)) #t]
            [else (eprintf "warning: ~a~n" text) #f]))
    (cond
      [(not (container-type? (vtype v))) #f]
      ;; the name of a row that goes into (vector .. r ..)
      [(and (fresh-row? init) (not (nested-rows? v))
            (let find ([e body])
              (match e
                [`(let ,(? list? bs) ,es ...)
                 (or (for/or ([b bs])
                       (match b
                         [(or `(,(? symbol? m) (vector ,xs ...))
                              `(,(? symbol? m) (make-vector ,_ ,xs ...)))
                          #:when (memq v xs)
                          (and (> (count-mentions body v) 1)
                               (or (elements-written? m es) (elements-written? v es))
                               (cons m es))]
                         [_ #f]))
                     (ormap find (cdr e)))]
                [(? pair?) (and (list? e) (ormap find e))]
                [_ #f])))
       => (lambda (found)
            (and (decide (rows-local? (car found) (cdr found))
                         (format "(vector ..) holds ~a, which is used again: one shared vector in Scheme but a copy per place in C++, and it is written: the results can differ"
                                 (cname v)))
                 'handle))]
      ;; a named vector put into a slot of an array, and used again
      [(and (fresh-row? init) (not (nested-rows? v))
            (let ([st (filter (lambda (s) (eq? (cadr s) v)) (row-stores body))])
              (and (pair? st) st)))
       => (lambda (st)
            (define (callee-ok?)
              (for/and ([s st]) (or (not (caddr s)) (shared-param-ok? (caddr s) (cadddr s)))))
            (define (text m)
              (format "~a is put into a slot of ~a and used again: one shared vector in Scheme but a copy in C++, and it is written: the results can differ"
                      (cname v) (cname m)))
            (define m (car (car st)))
            (cond
              [(for/or ([s st]) (memq (hash-ref shared-vars (car s) #f) '(rows-same rows-list rows-own)))
               (and (decide (callee-ok?) (text m)) 'handle)]
              [(not (used-after-store? v body)) #f]
              [else
               (let ([sc (let-scope-of m body)])
                 (cond
                   [(and sc (fresh-row? (car sc)))
                    (and (or (elements-written? m (cdr sc)) (elements-written? v body))
                         (decide (and (rows-local? m (cdr sc)) (callee-ok?)) (text m))
                         'handle)]
                   [else (and (elements-written? v body) (decide #f (text m)) #f)]))]))]
      ;; (vector r r) that is no array bound by let: handed on as it is made
      [(and (fresh-row? init) (not (nested-rows? v))
            (let find ([e body])
              (match e
                [`(vector ,xs ...) #:when (> (length (filter (lambda (x) (eq? x v)) xs)) 1) #t]
                [(? pair?) (and (list? e) (ormap find e))]
                [_ #f]))
            (elements-written? v body))
       (decide #f (format "(vector ..) holds ~a more than once, one shared vector in Scheme but a copy per place in C++, and it is written: the results can differ" (cname v)))]
      [(not (nested-rows? v)) #f]
      [else
       (or
        (match init
          [`(make-vector ,_ ,(? symbol? row))
           #:when (eq? (hash-ref shared-vars row #f) 'handle)
           'rows-same]
          [`(make-vector ,_ ,(? (lambda (r) (or (pair? r) (symbol? r))) row))
           (let-values ([(ew rp) (row-writes v body)])
             (and (or ew (elements-written? v body)) (not rp)
                  (decide (rows-local? v body)
                          (format "the rows of ~a come from (make-vector n ~s), one shared vector in Scheme but a copy per row in C++, and are written without being replaced: the results can differ"
                                  (cname v) row))
                  'rows-same))]
          [`(vector ,xs ...)
           #:when (ormap (lambda (x) (and (symbol? x) (eq? (hash-ref shared-vars x #f) 'handle))) xs)
           'rows-list]
          [_ #f])
        ;; a named vector that is used again put into a slot
        (and (fresh-row? init)
             (for/or ([s (row-stores body)])
               (and (eq? (car s) v)
                    (let ([x (cadr s)])
                      (or (eq? (hash-ref shared-vars x #f) 'handle)
                          (let ([sc (let-scope-of x body)])
                            (and sc (fresh-row? (car sc))
                                 (used-after-store? x (cdr sc))
                                 (or (elements-written? v body) (elements-written? x (cdr sc)))))))))
             (decide (rows-local? v body)
                     (format "a vector that is used again is put into a slot of ~a, one shared vector in Scheme but a copy in C++, and it is written: the results can differ"
                             (cname v)))
             (match init [`(make-vector ,_ ,(? pair?)) 'rows-same] [_ 'rows-own]))
        ;; a row put in a second place; also by a function the array is handed to
        (and (fresh-row? init)
             (or (moves-row? v body) (moved-by-call? v body))
             (elements-written? v body)
             (decide (rows-local? v body)
                     (format "a row of ~a is put in a second place, one shared vector in Scheme but a copy in C++, and the rows are written: the results can differ"
                             (cname v)))
             'rows-own))]))
  ;; "std::array<Row,N>" or "std::vector<Row>" -> (Row . the type with shared rows)
  (define (shared-rows-type t)
    (cond
      [(regexp-match #px"^std::array<(.*),([0-9]+)>$" t)
       => (lambda (m) (cons (cadr m) (format "std::array<scm2cpp::shared<~a>,~a>" (cadr m) (caddr m))))]
      [(regexp-match #px"^std::vector<(.*)>$" t)
       => (lambda (m) (cons (cadr m) (format "std::vector<scm2cpp::shared<~a>>" (cadr m))))]
      [else #f]))
  (define (shared-declaration kind v init)
    (let* ([name (cname v)]
           [decl (cexp `(define ,v ,init))]
           [m1 (regexp-match (pregexp (string-append "^(.*?) " (regexp-quote name) " = (.*)$")) decl)]
           [m2 (and (not m1) (regexp-match (pregexp (string-append "^(.*?) " (regexp-quote name) "\\((.*)\\)$")) decl))]
           [t (and (or m1 m2) (string-trim (cadr (or m1 m2))))]
           [value (cond [m1 (caddr m1)] [m2 (format "~a(~a)" t (caddr m2))] [else #f])]
           [rows (and t (shared-rows-type t))])
      (cond
        [(or (not value) (regexp-match? #rx";" decl)) #f]
        [(eq? kind 'handle) (format "scm2cpp::shared<~a> ~a = ~a" t name value)]
        [(not rows) #f]
        ;; std::vector<Row> m(n, row): the one row made a handle, n copies of the handle
        [(and (eq? kind 'rows-same) m2) (format "~a ~a(~a)" (cdr rows) name (caddr m2))]
        ;; std::array: every slot the one handle the row's name holds
        [(and (eq? kind 'rows-same)
              (match init
                [`(make-vector ,_ ,(? symbol? r)) (eq? (hash-ref shared-vars r #f) 'handle)]
                [_ #f]))
         (format "~a ~a = scm2cpp::filled_rows<~a>(~a)" (cdr rows) name (cdr rows) (cexp (caddr init)))]
        [(eq? kind 'rows-list)
         (format "~a ~a = ~a ~a ~a" (cdr rows) name
                 (if (regexp-match? #rx"^std::array" t) "{{" "{")
                 (string-join (map (lambda (x) (format "scm2cpp::shared<~a>(~a)" (car rows) (cexp x))) (cdr init)) ", ")
                 (if (regexp-match? #rx"^std::array" t) "}}" "}"))]
        [else
         (format "~a ~a = scm2cpp::~a<~a>(~a)" (cdr rows) name
                 (if (eq? kind 'rows-same) "same_rows" "own_rows") (cdr rows) value)])))
  (define (clet-binding v init body)
    (when (and (member (getenv "SCM2CPP_PARALLEL") '("thrust" "gpu"))
               (not (let walk ([e body])
                      (match e
                        [`(quote ,_) #t]
                        [(? symbol?) (not (eq? e v))]
                        [`(,(or 'vector-ref 'vector-set! 'vector-length) ,(== v eq?) ,rest ...)
                         (andmap walk rest)]
                        [(? pair?) (and (walk (car e)) (walk (cdr e)))]
                        [_ #t]))))
      (hash-set! thrust-host-vars v #t))
    (let* ([kind (shared-kind v init body)]
           [decl (and kind (shared-declaration kind v init))])
      (cond [(and (pair? init) (symbol? (car init)) (shared-here?)
                  (hash-ref shared-return-types (car init) #f)
                  (rows-local? v body)
                  (hash-ref shared-return-types (car init) #f))
             => (lambda (t)
                  (hash-set! shared-vars v 'rows-own)
                  (hash-set! shared-decl-types v t)
                  (format "~a ~a = ~a" t (cname v) (cexp init)))]
            [decl (hash-set! shared-vars v kind)
                  (cond [(regexp-match (pregexp (string-append "^(.*?) " (regexp-quote (cname v)) "[ (]")) decl)
                         => (lambda (m) (hash-set! shared-decl-types v (cadr m)))])
                  decl]
            [else (clet-binding-plain v init body)])))
  (define (clet-binding-plain v init body)
    (cond
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v))
            (ref-chain-root init)
            (read-only-in? body (list v (ref-chain-root init))))
       (format "const ~a & ~a = ~a" (sexp->cpptype v) (cname v) (cexp init))]
      ;; written through, or handed on: the array's own row, as in Scheme
      ;; (const when nothing writes through it)
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v))
            (row-alias? v init body))
       (format "~a~a & ~a = ~a"
               (if (stmt-writes? body v) "" "const ")
               (sexp->cpptype v) (cname v) (cexp init))]
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v)))
       (let ([kind (match init
                     [`(vector-ref ,(? symbol? m) ,_) (hash-ref shared-vars m #f)]
                     [_ #f])]
             [warn (lambda ()
                     (eprintf "warning: ~a is a copy of a row of ~a: it is re-pointed, captured, or the array is re-pointed, handed whole to a call or has the row replaced in its scope, where Scheme would share the row~n"
                              (cname v) (cexp (vref-root init))))])
         (cond
           ;; a row of an array with shared rows: the name is one more handle
           [(memq kind '(rows-same rows-list rows-own))
            (hash-set! shared-vars v 'handle)
            (hash-set! shared-decl-types v (format "scm2cpp::shared<~a>" (sexp->cpptype v)))
            (format "scm2cpp::shared<~a> ~a = ~a" (sexp->cpptype v) (cname v) (cexp init))]
           ;; of a parameter that takes the array as the caller holds it:
           ;; a handle where the rows are shared, a copy where they are not
           [(eq? kind 'param)
            (warn)
            (format "auto ~a = ~a" (cname v) (cexp init))]
           [else (warn) (cexp `(define ,v ,init))]))]
      ;; The other name is assigned in the scope -- the swap
      ;; (let ((t a)) (set! a b) (set! b t)) -- so a reference to it
      ;; would see the new contents: the copy is what t must keep.
      ;; one of two vectors, by a test: a reference to the one chosen
      [(match init
	 [`(if ,_ ,(? symbol? a) ,(? symbol? b))
	  (and (container-type? (vtype v))
	       (equal? (sexp->cpptype a) (sexp->cpptype b))
	       (equal? (sexp->cpptype a) (sexp->cpptype v))
	       (not (ormap (lambda (x) (set!-repoints? body x (gensym))) (list v a b))))]
	 [_ #f])
       (format "~a~a & ~a = ~a" (if (stmt-writes? body v) "" "const ")
	       (sexp->cpptype v) (cname v)
	       (format "(~a) ? ~a : ~a" (cexp (cadr init)) (cexp (caddr init)) (cexp (cadddr init))))]
      [(and (symbol? init)
	    (container-type? (vtype v))
	    (set!-repoints? body init (gensym)))
       (cexp `(define ,v ,init))]
      ;; a second name for an array held with shared rows: by the same type
      [(and (symbol? init)
	    (container-type? (vtype v))
	    (memq (hash-ref shared-vars init #f) '(rows-same rows-list rows-own param))
	    (hash-ref shared-decl-types init #f)
	    (not (set!-repoints? body v init)))
       (hash-set! shared-vars v (hash-ref shared-vars init))
       (hash-set! shared-decl-types v (hash-ref shared-decl-types init))
       (cond [(hash-ref shared-template-names init #f)
	      => (lambda (n) (hash-set! shared-template-names v n))])
       (format "~a & ~a = ~a" (hash-ref shared-decl-types init) (cname v) (cexp init))]
      [(and (symbol? init)
	    (container-type? (vtype v))
	    (not (set!-repoints? body v init)))
       (format "~a & ~a = ~a" (sexp->cpptype v) (cname v) (cexp init))]
      [else
       (when (and (symbol? init) (container-type? (vtype v)))
	 (eprintf "warning: ~a is bound to the container ~a and then re-pointed by set!; C++ assignment copies contents where Scheme rebinds the name, so writes through ~a after the set! will not be seen through the other name~n"
		  (cname v) (cexp init) (cname v)))
       ;; --cuda: a fresh array may sit where a dead one's mirror is
       (if (and (cuda-mode?) (not in-cuda-kernel) (container-type? (vtype v)))
           (begin (c-includes-add "\"scm2cpp-cuda.hpp\"")
                  (format "~a; scm2cpp::cu::fresh(~a)" (cexp `(define ,v ,init)) (cname v)))
           (cexp `(define ,v ,init)))]))

  ;;[ja] 文の翻訳。display/newline/set!/vector-set!/do ループ・
  ;;[ja] 文位置の if などはここ。cexp と違い値を作らない形を許す。
  (define (cstat expr
		 [cterm-stat cstat-semi]  ;cstat-ret
		 [cterm-exp cexp] ;cexp-ret
		 )
    ;(display (list "cstat "  (length (unbox pre-cexp)) expr (cadr (unbox pre-cexp))  ))(newline)
    (match 	 
     expr
     [(or `(cond ,E ...) `(begin (cond ,E ...))) 
      (let* ((clauses (drop-right E 1))
	     (last-clause  (last E))
	     (cond-cexp-fn (lambda (x) (cexp (car x))))
	     (cconds (map cond-cexp-fn clauses))	     
	     (clast 
	      (match 
	       last-clause
	       [`(else ,E1 ... ) 
		(begin-inc-lv
		 (str-a "{"(in-c-block (lambda () (cterm-stat `(begin . ,E1)))) "}"))]
	       [ _ (format "if(~a){~a}" (cexp (car last-clause))
			   (begin-inc-lv
			    (in-c-block (lambda () (cterm-stat `(begin . ,(cdr last-clause)))))
			    )
			   )
		   ])))
	(begin-dec-lv
	 ;(display (list "cstat-cond " cconds ))(newline)
	 (str-j 
	  (append
	   (map (lambda (c x)(format "if(~a){~a}" c (in-c-block (lambda () (cterm-stat `(begin . ,(cdr x))))))) cconds clauses)
	   (list clast))
	  " else ")))]
     [(or `(if ,E1 ,E2 ,E3) `(begin (if ,E1 ,E2 ,E3)))	
      (format "if( ~a ) { ~a } else { ~a }" 
	      (cexp E1) (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat E2))))  (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat E3)))) )]
     [(or `(if ,E1 ,E2)  `(begin (if ,E1 ,E2)) `(when ,E1 ,E2) `(begin (when ,E1 ,E2)))
      (format "if( ~a ){~a}" (cexp E1) (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat E2)))) ) ]
     [(or `(unless ,E1 ,E2) `(begin (unless ,E1 ,E2)))
      (format "if( ~a ){}else{~a}" (cexp E1) (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat E2))) )) ]
     [`(begin ,E ...)
      ;(begin-inc-dev-lv
      (let* ([saved integ-share-plan]
	     [plan (integ-plan-sequence E)])
	(set! integ-share-plan (append plan saved))
	(let ([r (str-a
		  (apply str-a (map cstat-semi (drop-right E 1)))
		  ;; (cexp-ret (last E))
		  (cterm-stat (last E)))])
	  (set! integ-share-plan saved)
	  r))]
     ;; [`(begin ,E ...) (cstat-semi expr)]
     [`(define (,F ,params ...) ,E ... ) 
      (clambda 
       (cons 'lambda (cons params E))
       F F #false)]
     ;; A closure is a value: in a function's tail it is what the
     ;; function returns, so it goes through the tail emitter (return)
     ;; like any other tail expression.
     [`(let ((,L (lambda ,params ,E ... ))),L)
      (cterm-exp expr)]
     [`(let (,V ... ) ,E ...)
      (let* ((cn (map (lambda (e) (cname (car e))) V))
	     ;; an init reads the outer variable of a name bound here
	     (self (mentions-cname? (map cadr V) cn))
	     (wrap (or self (ormap (lambda (c) (member c fn-declared)) cn)))
	     (cvarsinit (map (lambda (e) (clet-binding (car e) (cadr e) E)) V))
	     (temps (if self
			(map (lambda (c n) (init-through-temp c n "_let_init")) cvarsinit cn)
			'()))
	     (cvarsinit (if self (map cdr temps) cvarsinit)))
	(if wrap
	    (str-a "{"
		   (if self (str-a (apply str-a (map car temps)) "{") "")
		   (str-j cvarsinit ";") ";"
		   (begin-inc-dev-lv
		    (in-c-block (lambda () (cterm-stat `(begin . ,E))) cn))
		   (if self "}" "")
		   "}")
	    (begin
	      (set! fn-declared (append cn fn-declared))
	      (str-a (str-j cvarsinit ";") ";"
		     (begin-inc-dev-lv 	       
		      (cterm-stat `(begin . ,E)))))))]
     [`(do  ,bindings ,pred ,E ... )
      #:when (cuda-kernel-plan bindings pred E)
      (cuda-kernel-code (cuda-kernel-plan bindings pred E) bindings pred E
                        (lambda ()
                          (let ([ss cuda-sync-active])
                            (hash-set! cuda-host-forced E #t)
                            ;; statement-level brackets inside only when an
                            ;; inner statement runs on the device
                            (unless (ormap cuda-contains-device? E) (set! cuda-sync-active #f))
                            (let ([r (cstat expr cterm-stat cterm-exp)])
                              (hash-remove! cuda-host-forced E)
                              (set! cuda-sync-active ss)
                              r))))]
     [`(do  ,bindings ,pred ,E ... )
      ;(display (list 'do-cpp bindings pred E))(newline)	(format "for( ~a ;;~a )" (str-j cvarsinit ",") (str-j cvarsnext ","))
      (let* ((ii (integ-boxsum-nest expr))
	    (thr (and (not ii) (thrust-loop bindings pred E)))
	    ;; More than one variable: C++ declares one type in the head of
	    ;; a for, and steps one variable after another where Scheme
	    ;; steps them all from the old values.  Such a loop declares
	    ;; its variables in a block around the for, and where a step
	    ;; reads another of the variables, every new value goes
	    ;; through a temporary first.  An init that reads the outer
	    ;; variable of a loop variable's name is likewise evaluated
	    ;; before any of them is declared.  No directive on these.
	    ;; A loop that is a statement and whose result expression does
	    ;; something (a set!, a call) runs that expression once after
	    ;; the loop, where the variables are still in scope: the same
	    ;; block.
	    (tail-stat (and (equal? cterm-stat cstat-semi)
			    (pair? (cdr pred))
			    (pair? (cadr pred))
			    (not (equal? (cadr pred) '(void)))))
	    ;; With one variable that the result expression does not read,
	    ;; the loop keeps its usual form (and its directive) and the
	    ;; expression simply follows it.
	    (tail-after (and tail-stat
			     (pair? bindings) (null? (cdr bindings))
			     (not (mentions-cname? (cadr pred) (list (cname (caar bindings)))))))
	    (multi (or (and tail-stat (not tail-after))
		       (and (pair? bindings) (pair? (cdr bindings)))))
	    (stepped (filter (lambda (e) (pair? (cddr e))) bindings))
	    (cross (and multi
			(ormap (lambda (e)
				 (sexp-mentions? (caddr e) (remq (car e) (map car bindings))))
			       stepped)))
	    (pplan (if multi (cons "" #f) (parallel-pragma bindings pred E)))
	    (prag (car pplan))
	    (cvarsinit (map (lambda (e) (cexp `(define ,(car e) ,(cadr e)))) bindings))
	    (do-tmp (lambda (e) (format "~a_do_next" (cexp (car e)))))
	    ;; by the C++ name: alpha conversion may have renamed the inner
	    ;; variable (a -> a1), and both are emitted as a
	    (shadow (mentions-cname? (map cadr bindings)
				     (map (lambda (e) (cname (car e))) bindings)))
	    (do-temps (if shadow
			  (map (lambda (c e) (init-through-temp c (cname (car e)) "_do_init"))
			       cvarsinit bindings)
			  '()))
	    (do-shadow-pre (apply str-a (map car do-temps)))
	    (cvarsinit (if shadow (map cdr do-temps) cvarsinit))
	    (do-cn (map (lambda (e) (cname (car e))) bindings))
	    (do-pre (if multi
			(str-a do-shadow-pre
			       (if shadow "{" "")
			       (apply str-a (map (lambda (c) (str-a c ";")) cvarsinit))
			       (if cross
				   (apply str-a (map (lambda (e)
						       (format "decltype(~a) ~a = ~a;"
							       (cexp (car e)) (do-tmp e) (cexp (car e))))
						     stepped))
				   ""))
			#f))
	    (do-head (if multi "" (str-j cvarsinit ",")))
	    ;; under a directive the step is OpenMP's canonical v += s: g++
	    ;; refuses v = (v+s), the plain form, inside a function template
	    (cvarsnext (if cross
			   (append (map (lambda (e) (format "~a = ~a" (do-tmp e) (cexp (caddr e))))
					stepped)
				   (map (lambda (e) (format "~a = ~a" (cexp (car e)) (do-tmp e)))
					stepped))
			   (map (lambda (e)
				  (match (list prag (caddr e))
				    [(list (not "") `(+ ,(== (car e)) ,s))
				     (format "~a += ~a" (cexp (car e)) (cexp s))]
				    [_ (cexp `(set! ,(car e) ,(caddr e)))]))
				stepped)))
	    ;; under a directive the test is OpenMP's canonical form (i < n,
	    ;; i <= n), which MSVC requires and which the counts the
	    ;; directive was granted on (loop-trip-count) imply
	    (cend (match (list prag (car pred))
			 [(list (not "") `(,(or '= '>=) ,v ,b)) (format "~a < ~a" (cexp v) (cexp b))]
			 [(list (not "") `(> ,v ,b)) (format "~a <= ~a" (cexp v) (cexp b))]
			 [(list _ `(not ,X)) (cexp X)]
			 [_ (str-a "!(" (cexp (car pred)) ")")]))
	    (cret (if ( >  (length pred) 1)
		      (cexp (cadr pred)) ""))
	    (outer in-parallel-loop)
	    ;; The body is generated with the flag set only if this loop was
	    ;; actually annotated, so that a nested loop does not get a second
	    ;; directive -- but does get its chance when this one was rejected.
	    (cb (begin
		  (set! in-parallel-loop (or outer (not (equal? prag ""))))
		  (let ([r (if (null? E) ""
			       (begin-inc-dev-lv
				(str-a "{" (in-c-block (lambda () (cstat-semi `(begin . ,E))) do-cn) "}")))])
		    (set! in-parallel-loop outer)
		    r))))
	(if ii ii
	;; the call is the whole statement; the loop's result follows it
	(if thr (str-a thr ";" (if (and (pair? (cdr pred)) (not (equal? (cadr pred) '(void))))
				   (cterm-stat (cadr pred))
				   ""))
	(if multi
	    (str-a "{" do-pre
		   (if (or (equal? cterm-stat cstat-semi) ( <  (length pred) 2))
		       (str-a (format "for( ; ~a ; ~a )" cend (str-j cvarsnext ","))
			      (if (equal? cb "") "{}" cb)
			      (if tail-stat (cstat-semi (cadr pred)) ""))
		       (str-a
			(format "for( ;; ~a )" (str-j cvarsnext ","))
			(format "if( ~a ){ ~a }else{ ~a }  " (cexp (car pred)) (keep-pre-cexp (lambda () (in-c-block (lambda () (cterm-stat (cadr pred)))))) (begin-inc-dev-lv (in-c-block (lambda () (cstat-semi `(begin . ,E))))))))
		   (if shadow "}}" "}"))
	(str-a
	 (if shadow (str-a "{" do-shadow-pre) "")
	(if (or (equal? cterm-stat cstat-semi) ( <  (length pred) 2))
	    (let ([loop (lambda (test)
			  (format "for( ~a ; ~a ; ~a )" do-head test (str-j cvarsnext ",")))])
	      (if (cdr pplan)
		  ;; the directive only where it pays; the else branch is
		  ;; the plain loop the compiler optimises as serial code
		  (str-a "if( " (cdr pplan) " ) {" prag (loop cend) cb "} else {"
			 (loop cend) cb "}"
			 (if tail-after (cstat-semi (cadr pred)) ""))
		  (str-a prag (loop cend) (if (and tail-after (equal? cb "")) "{}" cb)
			 (if tail-after (cstat-semi (cadr pred)) ""))))
	    (str-a 
	     (format "for( ~a ;; ~a )" do-head (str-j cvarsnext ","))
	     (format "if( ~a ){ ~a }else{ ~a }  " (cexp (car pred)) (keep-pre-cexp (lambda () (in-c-block (lambda () (cterm-stat (cadr pred)))))) (begin-inc-dev-lv (in-c-block (lambda () (cstat-semi `(begin . ,E))))))))
	 (if shadow "}" ""))))))]
     [_ (cterm-exp  expr)]
     ))
  ;; Set around each function body: a void function must not return a
  ;; value, so its tail expression is emitted as a bare statement.
  ;;[ja] 今の関数が void なら #t。末尾の式を return にせず素の文で出す。
  (define current-fn-ret-void #f)
  ;;[ja] 関数本体の末尾の式 expr を訳し、溜まっていた前置文を前に付けて
  ;;[ja] return 文にする。void 関数のときは return を付けず素の文にする。
  ;;[ja] 前置文を吐いた後は pre-cexp の最上段を空に戻す。
  (define (cexp-ret expr)
    ;(display (list "cexp-ret "  (length (unbox pre-cexp)) expr (cadr (unbox pre-cexp))  ))(newline)
    (let* ((o (cexp expr))
	   (o2 (if current-fn-ret-void
		   (format "~a ~a ;" (stack-top pre-cexp) o)
		   (format "~a return ~a ;" (stack-top pre-cexp) o))))
      (stack-set! pre-cexp 0 "") 
      o2))
  ;;[ja] 式 expr を文として訳し、前置文を前に付けてセミコロンと改行で
  ;;[ja] 閉じる。begin は各文を順に処理し、その列に対して積分画像の表
  ;;[ja] 共有計画を立ててから訳す。前置文は吐いた後に空に戻す。
  (define (cstat-semi expr)
    ;(display (list "cstat-semi "  (length (unbox pre-cexp)) expr (cadr (unbox pre-cexp))  ))(newline)
    (match 
     expr
     [`(begin ,E ...)
      (let* ([saved integ-share-plan]
	     [plan (integ-plan-sequence E)])
	(set! integ-share-plan (append plan saved))
	(let ([r (apply string-append (map cstat-semi E))])
	  (set! integ-share-plan saved)
	  r))]
     [ _
       (cuda-wrap
        expr
        (lambda ()
          (let* ((o (cstat expr))
                 (o2 (format "~a ~a " (stack-top pre-cexp) o)))
            (stack-set! pre-cexp 0 "")
            (format "~a ;~n" o2)))
        #f)]))
  ;;[ja] 関数本体の末尾に置く文として expr を訳す。cstat に終端処理
  ;;[ja] として cstat-ret と cexp-ret を渡し、最後に評価される式に
  ;;[ja] return が付くようにする。前置文を前に付けてから空に戻す。
  (define (cstat-ret expr)
    ;(display (list "cstat-ret "  (length (unbox pre-cexp)) expr (cadr (unbox pre-cexp))  ))(newline)
    (define (go)
      (let* ((o (cstat expr cstat-ret cexp-ret))
             (o2 (format "~a ~a" (stack-top pre-cexp) o)))
        (stack-set! pre-cexp 0 "")
        o2))
    (if (and (pair? expr) (eq? (car expr) 'begin))
        (go)
        (cuda-wrap expr go #t)))

      ;(cstat expr cstat-ret cexp-ret))
  ;;[ja] トップレベル形の振り分け: (define (f ...) ...) → cdeffun、
  ;;[ja] (define x e) → 大域変数宣言、それ以外 → 文として main 相当へ。
  (define (cdefs expr)
    ;(display (list "cdefs " expr))(newline)
    (match 
     expr	 
     [`(define (,params ...) ,E ... ) (cdeffun expr)]
     ;; Global definitions must precede the function bodies, which go to the
     ;; header; writing them to the source file inverts the declaration order.
     [`(define ,(? symbol? X) ,E)
      (set! port-o port-h)
      (pout (cstat-semi expr))]
     [_
      ;(display (list "cdefs last " expr))(newline)
      (set! port-o port-c)
      (pout (cstat-semi expr))]))
  ;;[ja] 関数定義の翻訳の要所。流れ:
  ;;[ja]   1. 返り値型 lambda-ret-type を環境から取得
  ;;[ja]   2. current-template-vars/-types — 未確定型 → テンプレート仮引数
  ;;[ja]      候補。署名文字列に実際に現れた名前だけが template<...> に残る
  ;;[ja]   3. 返り値が未確定で引数から推論不能なら decltype(auto)
  ;;[ja]      (再帰関数には効かないのでその場合はテンプレートのまま)
  ;;[ja]   4. 非テンプレートなら inline を付けヘッダへ、capi-add! で
  ;;[ja]      -M ラッパ候補に登録。デバイス安全な本体なら SCM2CPP_FN
  ;;[ja]      (nvcc 下で __host__ __device__)を前置
  ;;[ja]   5. 本体は cstat-ret(最後の式に return を付ける)
  (define (cdeffun expr)
    (display (list "cdeffun0 " expr))(newline)
    (hout (format "~n"))     (cout (format "~n"))
    ;(display (list 'cdeffun1  expr (function-name expr) (vtype (function-name expr) )))(newline)
    (let-values ([(expr1 alpha1 free1)  (alpha-conv expr)])
      ;(display (list 'cdeffun2  expr1 alpha1 free1 ))(newline)
      (let* ((free1inv ( envinvert free1))
	     (alpha1inv ( envinvert alpha1))
	     (freevars (map car free1inv))
	     (vars1  (map car alpha1inv))
	     (t-vars1  (filter non-fix-type? vars1))	     
	     (lambda-ret-type
	      (last (cdr (vtype (function-name expr) ))))
	     [all-vars-return2 (append 	vars1 freevars (list lambda-ret-type))]
	     [all-vars-return1 (append 	vars1          (list lambda-ret-type))]
	     )
	;(display (list 'cdeffun3 t-vars1))(newline)
	(display (list 'all-vars-return1 all-vars-return1))(newline)
	(set! current-template-vars	       
		(remove-duplicates
		 (if (non-fix-type? lambda-ret-type)
		     (append (list lambda-ret-type )  t-vars1)
		     t-vars1))
		)
	(set! current-template-types
	      (vars-typeenv-unknown->unknown-types all-vars-return1 env-type-local unknown-type-list))

	;(display (list 'cdeffun2 lambda-ret-type ))(newline)
	;(display (list 'cdeffun2 lambda-ret-type  (sexp->cpptype lambda-ret-type)))(newline)
	(match
      	 expr
      	 [`(define (,F ,params ...) ,E ... )
          ;(display (list "def params0 " F  params lambda-ret-type E))
	  ;(display (list "def params "  params lambda-ret-type (sexp->cpptype lambda-ret-type)))
	  (if (null?  current-template-vars) (set! port-o port-c) (set! port-o port-h))
	  (let* (;; the parameters that take an array with shared rows as
		 ;; the caller holds it (shared-param-granted): each one's
		 ;; type becomes a template parameter of the function.  One
		 ;; that the body does more with than read, write and hand
		 ;; on the same way is refused, and the text written again.
		 ;;[ja] 行を共有する配列をそのまま受ける仮引数。型をテンプレート引数にする。
		 (shared-ps
		  (for/list ([i (sort (hash-ref shared-param-granted F '()) <)]
			     #:when (let ([ok (and (< i (length params))
						   (not (equal? (cname F) "main"))
						   (let ([p (list-ref params i)])
						     (and (symbol? p)
							  (or (and (nested-rows? p) (rows-local? p E))
							      ;; a vector the body puts into a slot of another parameter
							      (and (match (vtype p)
								     [`(make-vector ,_ ,T) (not (container-type? T))]
								     [_ #f])
								   (for/or ([k (in-range (length params))])
								     (param-stores-row? F k i '())))))))])
				      (unless ok (shared-param-refuse! F i))
				      ok))
		    (list-ref params i)))
		 (shared-port (begin (hash-clear! shared-decl-types)
				     (hash-clear! shared-template-names)
				     (unless (null? shared-ps) (set! port-o port-h))))
		 (shared-names
		  (let ([taken (map cname params)])
		    (for/list ([p shared-ps] [k (in-naturals 1)])
		      (let loop ([n (format "M~a" k)])
			(if (member n taken) (loop (string-append n "_")) n)))))
		 (mutated-params
		  ;; The parameters this function may write, by name; the
		  ;; summary stores indices so that alpha renaming cannot
		  ;; desynchronise it. A function absent from the summary
		  ;; (renamed, say) yields #f -- no const information --
		  ;; rather than an empty list, which would claim that
		  ;; nothing is written.
		  (let ([idxs (hash-ref mutation-summary F #f)])
		    (and idxs
			 (filter-map (lambda (i) (and (< i (length params)) (list-ref params i)))
				     idxs))))
		 (cargs-cstr
		  (let* ([text (svars->cargs params #false mutated-params)]
			 [pieces (string-split text " , " #:trim? #f)])
		    (cond
		      [(null? shared-ps) text]
		      [(not (= (length pieces) (length params)))
		       (for ([p shared-ps])
			 (shared-param-refuse! F (index-of params p)))
		       text]
		      [else
		       (string-join
			(for/list ([piece pieces] [p params])
			  (cond [(index-of shared-ps p)
				 => (lambda (k)
				      (format " ~a~a & ~a "
					      (if (and mutated-params (not (memq p mutated-params))) "const " "")
					      (list-ref shared-names k) (cname p)))]
				[else piece]))
			" , ")])))
		 ;; A return type the inference did not settle used to become
		 ;; a template parameter like any other unsettled type. In
		 ;; return position that does not work: the parameter appears
		 ;; nowhere in the arguments, so the call site cannot deduce
		 ;; it and cannot name it either -- the emitted caller wrote a
		 ;; type that is not in scope there. C++ has the right feature
		 ;; for this position, so use it: decltype(auto) lets the body
		 ;; settle the type, and preserves the value category exactly
		 ;; where a plain auto would strip a reference and copy.
		 ;; Deducible cases -- the return type also appears among the
		 ;; parameters -- keep the template parameter, which works.
		 (ret-cstr
		  (let ([r (or (hash-ref shared-return-types F #f) (cpptype lambda-ret-type))])
		    (if (and (non-fix-type? lambda-ret-type)
			     (not (equal? (cname F) "main"))
			     (string? r)
			     (not (regexp-match?
				   (pregexp (string-append "\\b" (regexp-quote (string-trim r)) "\\b"))
				   cargs-cstr)))
			"decltype(auto)"
			;; the integer result of main is the process status
			(if (and (equal? (cname F) "main") (equal? r "std::int64_t")) "int" r))))
		 (func-def-cstr (format "~a \n ~a(~a)"  ret-cstr (cname F) cargs-cstr))
		 ;; Whether the function is a template is decided by the same
		 ;; string the output uses: current-template-vars still holds
		 ;; unpruned candidates at this point.
		 (ctemplatedef
		  (types->ctemplatedef-names
		   (append (types->ctemplatedef-used-names current-template-types func-def-cstr)
			   (if (null? shared-ps) '() shared-names))))
		 ;; Recorded before the body is emitted, which is what reads it.
		 (template-names-here
		  (set! current-template-names
			(types->ctemplatedef-used-names current-template-types func-def-cstr)))
		 ;; A function whose return type the body settles has no
		 ;; spelling to put in a C header, so it stays out of the C
		 ;; API rather than being exported under a wrong one.
		 (capi-entry
		  (when (and (string=? "" (string-trim ctemplatedef))
			     (not (equal? ret-cstr "decltype(auto)"))
			     (not (hash-ref shared-return-types F #f))
			     (not (equal? (cname F) "main")))
		    (capi-add! (list (cname F) (cpptype lambda-ret-type) last-cargs-info))))
		 ;; A non-template function is defined in the header, so it
		 ;; needs inline: without it the definition has external
		 ;; linkage and including the header from a second translation
		 ;; unit is a duplicate symbol, and the compiler is also less
		 ;; willing to expand the call. A small helper called once per
		 ;; array element cost three times the loop it was helping when
		 ;; it was not expanded. main is exempt -- it may not be inline.
		 (inline-kw (if (and (string=? "" (string-trim ctemplatedef))
				     (not (equal? (cname F) "main")))
				"inline " ""))
		 (body-cstr
		  (begin
		    (inc-lv)
		    (set! current-fn-ret-void (equal? (cpptype lambda-ret-type) "void"))
		    (set! cuda-sync-active (and (cuda-mode?) (memq F (cuda-active-fns)) #t))
		    (set! current-top-fn (alias-name F))
		    (hash-clear! shared-vars)
		    (for ([p shared-ps] [n shared-names])
		      (hash-set! shared-vars p 'param)
		      (hash-set! shared-template-names p n)
		      (hash-set! shared-decl-types p
				 (if (and mutated-params (not (memq p mutated-params)))
				     (string-append "const " n) n)))
		    (set! return-candidate
			  (let ([c (tail-bound-var E)])
			    (and c (shared-here?) (not (equal? (cname F) "main"))
				 (return-held-ok? F) c)))
		    (let ([body (with-fn-declared params (lambda () (cstat-ret (cons 'begin E))))]) ;;func body
		      (shared-return-set!
		       F (and return-candidate
			      (memq (hash-ref shared-vars return-candidate #f) '(rows-same rows-list rows-own))
			      (hash-ref shared-decl-types return-candidate #f)))
		      (set! return-candidate #f)
		      (set! current-fn-ret-void #f)
		      (set! cuda-sync-active #f)
		      body)))
		 ;; A function whose signature and body stay inside the
		 ;; device-safe subset -- no streams, no containers, no
		 ;; closures, no runtime tables backed by std::vector --
		 ;; is marked SCM2CPP_FN: __host__ __device__ under nvcc,
		 ;; nothing anywhere else.  main and templates are never
		 ;; marked.
		 (device-kw
		  (if (and (string=? "" (string-trim ctemplatedef))
			   (not (equal? (cname F) "main"))
			   (not (regexp-match?
				 #px"std::cout|std::cerr|std::endl|std::vector|std::string|std::list|std::map|std::function|make_promise|integral_image|monoid_table|\\bnew\\b|\\bdelete\\b|<<<|scm2cpp::cu::"
				 (string-append func-def-cstr body-cstr))))
		      "SCM2CPP_FN " ""))
		 (cfunstr	    
		  (format 
		   "\n ~a \n ~a~a~a \n {~a}" 
		   ctemplatedef
		   device-kw
		   inline-kw
		   func-def-cstr 
		   body-cstr))
		 (cfunstr2 (str-a pre-cfun cfunstr)))
	    ;(display (list "cdeffun3"  current-template-vars))(newline)
	    (dec-lv)
	    (c-fwd-decl-add
	     (format "~a~a~a;~n"
		     ctemplatedef
		     device-kw
		     func-def-cstr))
	    (set! pre-cfun "")
	    (pout cfunstr2)
	    )	
	  ]
	 [_ 
	  ;; (error "unknown-expression in scm2cpp-def" expr)
	  (cstat-semi expr)
	  ;(format " error_in_gen_cexp-def ~a " expr) 
	  ]
	 )))
    )

  (c-includes-add "\"scm2cpp.hpp\"" )


					;(cstat expr-alpha)
  ;(display (list 'expr-alpha expr-alpha)) (newline)
  ;; (display env-alpha-inv)
  ;; (display env-free-inv)
  ;; (display env-init-type )
  ;(display env-type) (newline)
  ;; (define (tmpf a b)  (display env-type-local) (+ a b))
  ;; (display (tmpf 1 10)) 
  ;; (cexp-with-local-analysis  '(let ((z (lambda (x127 y128) (+ x127 y128)))) (lambda (u v) x (+ u v))))

  ;;(cdeffun expr-alpha)
  ;; (cdeffun (cadr expr-alpha))  
  ;; (when env-ret-type 
  
  ;; A user binding, if SCM2CPP_BINDING names one, and the BLAS binding
  ;; under --blas -- loaded before the mutation summaries, which consult
  ;; the ops' mutates declarations.
  (load-binding!)
  (when (blas-binding-path) (load-binding! (blas-binding-path)))

  ;; Which function may write which parameter, needed both for the const
  ;; parameters below and for the write-free spans the sharing of
  ;; summed-area tables depends on; the liveness pass recomputes those
  ;; summaries and then classifies each written parameter as output or
  ;; scratch. Nothing downstream consumes the classification yet.
  (compute-param-liveness! expr-org)

  (capi-reset!)

  (map
   cdefs (cdr expr-alpha))

  ;(string-append 
  (string-append
   (apply string-append
	  (map (lambda (x)
		 (list->string (append (string->list "#include" ) '(#\tab) (string->list  x ) '(#\newline))))
	       c-includes))
   (format "~n")
   (apply string-append c-fwd-decls))
           
  )




					;(display 
					;(declare-names  (call-with-input-file "scm2c.typ" read))
					; ) 

;(define scmcode '(define (f x) y ))

;;[ja] 展開済みの S 式 scmcode を scm2cpp-match-port に渡し、ヘッダと
;;[ja] 本体の C++ を文字列として受け取って 2 値で返す。生成された文字列が
;;[ja] 最小ランタイムの範囲に収まると判定できたときだけ、boost の include
;;[ja] を落として SCM2CPP_MINIMAL を定義した include 部を先頭に付ける。
(define (scm2cpp-match-values scmcode)
  (let* ((cppcode "")
         (hppcode "")
	 (includes "")
	 )
    (set! 
     hppcode 
     (call-with-output-string 
      (lambda (port-h)
	(set! cppcode
	      (call-with-output-string       
	       (lambda (port-c)
		 (set! includes
		 (scm2cpp-match-port scmcode port-h port-c))))))))
    ;; A program gets the minimal runtime -- boost includes dropped,
    ;; scm2cpp.hpp gated down to what a numeric kernel touches, which
    ;; is what still compiles where boost cannot follow, CUDA first
    ;; among them -- only when the generated text provably stays
    ;; inside that section: no boost token, no list machinery, and
    ;; every scm2cpp:: reference on the minimal whitelist (or defined
    ;; by a loaded binding's own header, as the BLAS ops are).
    ;;[ja] 最小ランタイムの範囲内で使ってよい scm2cpp:: 名の許可一覧。
    (define minimal-names
      '("make_array" "filled_array" "integral_image" "monoid_table"
        "mt_add" "mt_mul" "mt_min" "mt_max" "span" "cspan" "bool_vector" "min" "max"  ; min2 max2, read without the digit
        "modulo" "div" "expt" "shift" "is_integer" "lv" "elem_t" "wider_t" "held_t" "len_of" "shared" "same_rows" "own_rows"  ; arithmetic helpers beside min2 max2
        "omp_team"))  ; the team size on every omp directive; defined above the gate
    ;;[ja] 生成テキスト txt が最小ランタイムだけで足りるかを返す。
    ;;[ja] boost、list や map、std::function、make_promise が出ず、
    ;;[ja] scm2cpp:: の参照がすべて許可一覧に載っていれば真。
    (define (minimal-text? txt)
      (and (not (regexp-match? #rx"boost" txt))
           ;; closures and promises call into the full runtime without
           ;; a scm2cpp:: prefix, so their type and builder are
           ;; disqualifiers in their own right
           (not (regexp-match? #rx"std::list|std::map|std::function|make_promise"
                               txt))
           (for/and ([m (regexp-match* #rx"scm2cpp::([A-Za-z_]+)" txt
                                       #:match-select cadr)])
             (or (member m minimal-names) (member m (binding-cpp-names))))))
    (when (and (minimal-text? hppcode) (minimal-text? cppcode))
      (set! includes
            (string-append
             "#define SCM2CPP_MINIMAL
"
             (string-join
              (filter (lambda (l) (not (regexp-match? #rx"boost" l)))
                      (string-split includes "
"))
              "
")
             "
")))
    (set! hppcode  (string-append includes hppcode ))
  (values hppcode cppcode)))

;;[ja] C++ 文字列 cppcode-str を astyle で整形して返す。呼び出しごとに
;;[ja] 一時ファイルを作るので、翻訳が並行して走っても互いの出力を
;;[ja] 読み違えない。
(define (cpp-code-string-indent cppcode-str)
  ;; A fixed shared path here meant concurrent translations (as when
  ;; run-tests.sh and a manual invocation overlap) could each overwrite the
  ;; other's file mid-astyle-run, so one process could read back the other's
  ;; program. A fresh temporary file per call avoids that.
  ;; A directory of its own, not only a name: astyle renames the file to
  ;; write the new one, and in that moment another translation could
  ;; take the name (it then ended with "file exists").
  (let* ([dir (make-temporary-file "scm2cpp-indent~a" 'directory)]
	 [tmp (build-path dir "code.cpp")])
    (display-to-file cppcode-str tmp #:exists 'replace)
    (port->string (car (process (format "astyle ~a" tmp))))
    (let ([result (file->string tmp)])
      (delete-directory/files dir)
      result)))

;; (define tmp-cppstr
;; "
;; template< typename XType >  double f( XType  x  ,  double  y ) {
;;  struct let127 { 
;;  double  &  y;
;;   let127( double  &  y ):y(y)  {} 
;;  double operator()( int  v  ,  double  u  ) 
;;  {  u = 20  ;
;;     v =  \"aaaaa\"
;;  return (u+y) ; } }  ;
;;  return (10+let127(y)(3,10)) ;}
;; ")
;; (display (cpp-code-string-indent tmp-cppstr))



;;[ja] ============================================================
;;[ja] 外部入口。ソース文字列と型注釈文字列を受け、
;;[ja] (ヘッダ文字列 本体文字列 "") を返す。パイプラインは:
;;[ja]   1. declare-names        — 型注釈(.typ)を環境に登録
;;[ja]   1b. derive-source-maybe (--derive 時)— 配列代数による導出
;;[ja]   2. macro-expand         — ユーザ define-macro と配列マクロを展開
;;[ja]   3. rewrite-named-let    — 末尾再帰の名前付き let → do ループ形へ
;;[ja]   4. scm2cpp-match-values — 下の巨大関数で型推論+ C++ 生成
;;[ja]   5. astyle 整形(cpp-code-string-indent)
;;[ja] ============================================================
;;[ja] --save-scm の実装。SCM2CPP_SAVE_SCM にパスが入っていれば、
;;[ja] 「導出 + マクロ展開 + named-let 書き換え」を通った直後の
;;[ja] プログラム — C++ になる直前の Scheme — をそこへ書き出す。
;; With SCM2CPP_SAVE_SCM=<path>, the program is written there as Scheme
;; at the moment it is about to become C++: user and array macros
;; expanded, tail-recursive named lets already loops, the derivation
;; (when enabled) applied. What the file holds is a program the
;; translator itself accepts again, so a derived kernel can be read,
;; kept, edited, and re-translated -- the paper's re-express-as-Scheme
;; workflow, mechanised. The identity is the point: translating the
;; saved file must give the same C++ as the run that saved it.
(define (save-scm-maybe expr)
  (let ([path (getenv "SCM2CPP_SAVE_SCM")])
    (when (and path (non-empty-string? path))
      (call-with-output-file path #:exists 'replace
	(lambda (out)
	  (fprintf out ";; scm2cpp --save-scm: the program after macro~n")
	  (fprintf out ";; expansion and rewriting, before C++ emission.~n")
	  (for ([form (if (and (pair? expr) (eq? (car expr) 'begin))
			  (cdr expr) (list expr))])
	    (pretty-write form out)
	    (newline out)))))
    expr))

;; -I on the expanded program: a range fold -- the fold of a vector or
;; a vector of vectors over one range per axis, as for*/sum writes it --
;; over an array a loop around it does not write becomes a read of a
;; table formed before the loop (rewrite-rangefold.scm).  The hints are
;; -I's: auto, or NAME / NAME:RANK.  Each rewritten fold is reported on
;; stderr as "range-fold: NAME rank K".
;;[ja] -I の範囲畳み込み: 展開後のプログラムで、周りのループが書かない
;;[ja] 配列の範囲和(for*/sum の形)を、ループの手前で作る累積表の
;;[ja] 包除原理による読み出しに置き換える(rewrite-rangefold.scm)。
(define (lower-range-folds-maybe prog)
  (let ([m (or (getenv "SCM2CPP_INTEG") "auto")])
    (if (getenv "SCM2CPP_PLAIN")
        prog
        (let* ([hints (and (not (string=? m "auto"))
                           (map (lambda (tok)
                                  (let ([parts (string-split tok ":")])
                                    (cons (string->symbol (car parts))
                                          (and (pair? (cdr parts))
                                               (string->number (cadr parts))))))
                                (string-split m)))]
               [hinted? (lambda (v rank)
                          (or (not hints)
                              (let ([e (assq v hints)])
                                (and e (or (not (cdr e)) (= (cdr e) rank))))))])
          (let-values ([(out done tabs) (lower-range-folds prog hinted? (not hints))])
            (for ([d done])
              (eprintf "range-fold: ~a rank ~a\n" (car d) (cadr d)))
            ;; integer tables in int64: prefix sums outgrow the elements
            (add-int64-elem-names! tabs)
            out)))))

;;[ja] --derive の実装。SCM2CPP_DERIVE=1 のとき、マクロ展開前のソース
;;[ja] 文字列を読み直し、各関数の with-arrays 宣言から配列の形を取って
;;[ja] 座標降下の残差更新を差分化(rewrite-derive.scm)し、導出後の
;;[ja] プログラムを文字列に戻す。どの仮引数が出力かは展開後の
;;[ja] プログラムに生存解析(compute-param-liveness!)をかけて決める:
;;[ja] 出力である作業ベクトルは最後に復元され、そうでなければ省く。
;;[ja] 何かが導出された関数ごとに "derive: f: raise differencing" を
;;[ja] 標準エラーに報告する。無効時はソース文字列をそのまま返す。
;; With --derive the source is read before macro expansion -- that is
;; where the with-arrays declarations still stand -- and each function
;; that declares its shapes is offered to the derivation.  Which of its
;; parameters are outputs comes from the liveness pass over the
;; expanded program, so a residual the caller reads is restored and one
;; nobody reads is not.  The derived program then takes the ordinary
;; road: expansion lowers the array forms the derivation wrote.
(define (derive-source-maybe src)
  (cond
    [(not (derive-enabled?)) src]
    [else
     (define forms
       (call-with-input-string src
         (lambda (p) (let loop ([acc '()])
                       (let ([f (read p)])
                         (if (eof-object? f) (reverse acc) (loop (cons f acc))))))))
     (cond
       ;; nothing declares a shape: the source goes on untouched (not
       ;; even re-printed, so the plain translation is byte-identical)
       [(not (memq 'with-arrays (flatten forms))) src]
       [else
        (compute-param-liveness!
         (rewrite-named-let
          (call-with-input-string
           (string-append "(begin " (scheme-code-string-macro-expand src) ")")
           (lambda (p) (read p)))))
        (define (outputs g ps)
          (for/list ([i (function-output-params g)] #:when (< i (length ps)))
            (list-ref ps i)))
        (define derived (derive-forms forms outputs))
        (for ([entry (derive-log)])
          (eprintf "derive: ~a: ~a\n" (car entry)
                   (string-join (map symbol->string (cdr entry)) " ")))
        (call-with-output-string
         (lambda (out)
           (for ([f derived]) (pretty-write f out) (newline out))))])]))

;;[ja] 翻訳の外部入口。上の [ja] の段階 1 から 5 をこの順に実行し、
;;[ja] 整形済みのヘッダ文字列と本体文字列と空文字列のリストを返す。
;;[ja] 呼ぶたびに宣言表と未知型リストを空にしてから始める。
;;[ja] --blas / --cublas: 導出直後・展開前に、matmul 形を束縛の宣言する
;;[ja] BLAS 演算の呼び出しへ置換する (rewrite-blas.scm)。
;; With SCM2CPP_BLAS set, the matrix products (written by the
;; derivation or by hand) become calls of the ops the BLAS binding
;; declares, before the expansion would lower them to loops.  The
;; binding is loaded here so the pass knows which ops it declares.
;; Calls of the Scheme functions the binding has an op for become that
;; op first (lower-library-calls: sym-eigen as LAPACK's dsyevd).
(define (lower-blas-maybe src)
  (cond
    [(not (blas-mode)) src]
    [else
     (load-binding! (blas-binding-path))
     (define forms
       (call-with-input-string src
         (lambda (p) (let loop ([acc '()])
                       (let ([f (read p)])
                         (if (eof-object? f) (reverse acc) (loop (cons f acc))))))))
     (define called (lower-library-calls forms binding-op?))
     (define products? (or (memq 'matmul (flatten called)) (memq 'contract (flatten called))))
     (if (and (not products?) (equal? called forms))
         src
         (call-with-output-string
          (lambda (out)
            (for ([f (if products? (lower-blas-forms called binding-op?) called)])
              (pretty-write f out) (newline out)))))]))

(define (scm2cpp-match-list scmcode-pre-expand-macro-str declarationstr )
  ;;(display (scheme-code-string-macro-expand scmcode-pre-expand-macro-str))
  (set!declarations '())
  (set!unknown-type-list '())
   ;(declare-names declarationstr)
  (declare-names 
   (call-with-input-string 
    declarationstr
    (lambda (p) (read p)))) 
  (call-with-values 
      (lambda ()
	(emit-settled
	 (save-scm-maybe
	 (lower-range-folds-maybe
	 (note-defined-names!
	 (one-function-per-vector-shape	; a copy per element type of vector argument

	 (assign-convert
	 (index-repointed-rows
	 (rewrite-named-let
	  (lift-letrecs
	  (note-big-elements!
	  (take-int64-elements
	  (operator-values
	  (same-in-cxx
	  (call-with-input-string 
	  (string-append 
	   "(begin "
	   ;;scmcodestr
	   ;;scmcode-pre-expand-macro-str	   
	   (scheme-code-string-macro-expand
	    (lower-blas-maybe
	     (derive-source-maybe scmcode-pre-expand-macro-str)))
	  ")")
	   (lambda (p) (read p)))))))))))))))))
    (lambda (h c)
      (let ([h (cpp-code-string-indent h)] [c (cpp-code-string-indent c)])
	;; The copies one-function-per-vector-shape made, as one template
	;; where their texts allow it.  Not for the device back ends (a
	;; container would cross into device code where the copies take
	;; a view).  With -M the C entries stay one per copy and call the
	;; template (scm2cpp-file.scm).
	;;[ja] 形ごとの複製を、文面が許す範囲でテンプレート 1 つにまとめる(デバイス向けは除く)。
	;;[ja] -M では C の入口は複製ごとに残り、テンプレートを呼ぶ。
	(set! shape-merged-list '())
	(if (or (member (getenv "SCM2CPP_PARALLEL") '("gpu" "acc" "thrust"))
		(null? (shape-copy-groups)))
	    (list h c "")
	    (let-values ([(h2 c2 merged)
			  (merge-shape-copies h c (shape-copy-groups) (shape-copy-functions))])
	      (set! shape-merged-list
		    (append* (for/list ([g (shape-copy-groups)] #:when (member (car g) merged))
			       (map (lambda (n) (cons n (car g))) g))))
	      (list h2 c2 ""))))))
  )



;;[ja] 対話的な確認用。S 式 scmcode を begin で包んで翻訳し、
;;[ja] ヘッダと本体をそのまま標準出力に表示する。
(define (scm2cpp-match-display scmcode)
  (call-with-values 
      (lambda ()(scm2cpp-match-values `(begin ,scmcode))) 
    (lambda (h c) 
      (display h) (newline) 
      (display c) (newline)))
  )



;; ;(define tmp-exp (s-read "fft.sc"))
;; (define tmp-exp (s-read "fft-sub1.scm"))
;; ;(set! tmp-exp (cons 'begin tmp-exp))


;; (define tmp-exp-str (with-output-to-string  (lambda () (map display tmp-exp))))
;; ;;(display tmp-exp-str) (newline)


;; (define tmp-exp-str
;; (cond ((not (= n (let loop ((i m) (p 1)) ;Qobi
;; 		    (if (zero? i) p (loop (- i 1) (* 2 p))))))
;; 	 (display 'aaaa)
;; 	 (newline)))
;; )

;; (define tmp-exp-str
;; "
;; (define (f)
;;     (set! x 2)
;;     (cond
;;      ( 
;;       (not 
;;        (= n 
;; 	  (let loop ((i m) (p 1)) 
;; 	    (if (zero? i) p (loop (- i 1) (* 2 p))))
;;        ))
;;     x)
;;      )
;; )
;; "
;; ;; "(define (f x y) 
;; ;;     (if (> x y) 100 3))"
;; )

;; (define tmp-exp-str
;;   "(if z x y)"
;; )


;; ;; ;(define tmp-exp-str  "(+ x 3)")
;; ;(define tmp-exp-str  "(define (f x) x)")
;; (define tmp-exp-str  "(define (f x) (+ 1 x))")
;; ;(define tmp-exp-str  "(define (f x y) (+ y x))")


;; (the annotated one-liner is checked in the test submodule below)

;;[ja] 試験用の Scheme ソース文字列。平方根をニュートン法で求める
;;[ja] 小さなプログラムで、下の test サブモジュールから使う。
;;[ja] 中の define 群は文字列の一部であり、この翻訳器の関数ではない。
(define tmp-exp-str
"
(define (sqrt-double x)
  (sqrt-iter-double 1.0 x))


(define (sqrt-iter-double guess x)
  (if (good-enough? guess x)
      guess
      (sqrt-iter-double (improve guess x)
                 x)))


(define (good-enough? guess x)
  (< (abs (- (square guess) x)) 0.001))


(define (improve guess x)
  (average guess (/ x guess)))


(define (average x y)
  (/ (+ x y) 2.0))


(define (square x) (* x x))


(display (sqrt-double 9.0) )

;; (define (main )
;;    (display (sqrt-double 9) )
;;    ;(display (sqrt-double 8) )
;;    (newline)
;;    0
;; )

")


;; Whole-program translation of the two strings above, checked on
;; the C++ the translator returns (the debug trace it prints on the
;; way is swallowed).  Every type here resolves concretely, so the
;; text is the same on every run.
(module+ test
  ;; the tests of the modules this file is built on run with its own
  (require (submod "scope.scm" test) (submod "rewrite-cxx.scm" test)
	   (submod "rewrite-forms.scm" test) (submod "shape-templates.scm" test)))
(module+ test
  (define (translate src types)
    (parameterize ([current-output-port (open-output-string)])
      (scm2cpp-match-list src types)))
  (define sqrt-out (apply string-append (translate tmp-exp-str "()")))
  (for ([sig '("double *\n *sqrt_double\\( *double +x *\\)"
               "double *\n *sqrt_iter_double\\( *double +guess *, *double +x *\\)"
               "bool *\n *good_enough_P\\( *double +guess *, *double +x *\\)"
               "double *\n *improve\\( *double +guess *, *double +x *\\)"
               "double *\n *average\\( *double +x *, *double +y *\\)"
               "double *\n *square\\( *double +x *\\)"
               "int *\n *main\\(\\)")])
    (check-regexp-match (pregexp sig) sqrt-out))
  (check-regexp-match #px"std::abs\\(\\(square\\(guess\\)-x\\)\\) < 0\\.001" sqrt-out)
  (check-regexp-match #px"std::cout << sqrt_double\\(9\\.0\\)" sqrt-out)
  (define one-out
    (apply string-append
           (translate "(define (f x) (+ 1 x))" "((\"*int\" int) (\"main\" int))")))
  (check-regexp-match #px"std::int64_t *\n *f\\( *std::int64_t +x *\\)" one-out)
  (check-regexp-match #px"return \\(1\\+x\\)" one-out)
  ;; a form given directly: the literal 10 fixes every type
  (define shown
    (with-output-to-string
      (lambda () (scm2cpp-match-display '(define (f x) (set! y 10) (+ y x))))))
  (check-regexp-match #px"std::int64_t *\n *f\\( *std::int64_t +x *\\)" shown)
  (check-regexp-match #px"y = 10 *;" shown)
  (check-regexp-match #px"return \\(y\\+x\\)" shown)
  ;; An index is an integer: ci, read only to index v, gets int elements
  ;; (an integer scalar such as k is std::int64_t, an element stays int)
  ;; rather than the double that open element types default to; and an index
  ;; that inference finds floating is refused rather than truncated.
  (define gather-out
    (apply string-append
           (translate "(define (g v ci k) (+ 1.0 (vector-ref v (vector-ref ci k))))" "()")))
  (check-regexp-match #px"cspan<double> v, +scm2cpp::cspan<int> ci, +std::int64_t +k" gather-out)
  (check-exn #rx"index or length is inferred floating"
             (lambda ()
               (translate "(define (h v i) (vector-ref v (* 0.5 i)))" "()")))
  ;; the offset i*p+j is computed in long long; the factors keep their types
  (check-regexp-match
   #px"x\\[\\(\\(\\(long long\\)i\\*p\\)\\+j\\)\\]"
   (apply string-append
          (translate "(define (g x i p j) (+ 1.0 (vector-ref x (+ (* i p) j))))" "()"))))










;; ;; "(define (f x y) 
;; ;;     (if (> x y) #t #f)) "


;; ;; "(define (f x y) 
;; ;;     (+ 10 (cond 
;; ;;      ((> x y) (set! x 2) 3) 
;; ;;      ((< x y) (set! x 2) 10)
;; ;;      (else (set! x 2) 1))))"

;; ;; "(define (f x y) 
;; ;;     (cond 
;; ;;      ((> x y) (set! x 2) 3) 
;; ;;      ((< x y) (set! x 2) 10)
;; ;;      (else (set! x 2) 1)))"

;; ;; "(define (f) 
;; ;;   (define v (make-vector 3 12.0))
;; ;;   )"

;; ;; "(define (f) 
;; ;;   (make-vector 3 12.0))
;; ;;   "


;; ;; "(define (f) 
;; ;;   (define v (make-vector 3 12.0))
;; ;;   (vector-set! v 2 2.0)
;; ;;   (vector-ref v 3)  
;; ;;   v
;; ;; )"


;; ;; "(define (f x y)
;; ;;    (define (h u v) (* u v))
;; ;;     (+ 10 (let ( (v (+ x 3)) (u (* 10 y))) 
;; ;;       (set! u 20)  
;; ;;       (+ x y))
;; ;;     )
;; ;;     (if (> x y) x y)
;; ;;     (+ 10 (if (> x y) x y))
;; ;;     (cond 
;; ;;      ((> x y) (set! x 2) 3) 
;; ;;      ((< x y) (set! x 2) 10)) 
;; ;;     (+ 20 (cond 
;; ;;      ((> x y) 3) 
;; ;;      ((< x y) 10)
;; ;;      (else 1)))
;; ;;     (+ (f 3 5) (h x y) (g x y) )
;; ;;  )
;; ;; (define (g x y)       (+ x y))
;; ;; (define (main)(f 1 2)  0)
;; ;; "

;; ;;" (define (f x y) 
;; ;;    (define (h u v) (* u v))
;; ;;     (+ 10 (let ( (v (+ x 3)) (u (* 10 y))) 
;; ;;       (set! u 20)  
;; ;;       (+ x y))
;; ;;     )
;; ;;     (if (> x y) x y)
;; ;;     (+ 10 (if (> x y) x y))
;; ;;     (cond 
;; ;;      ((> x y) (set! x 2) 3) 
;; ;;      ((< x y) (set! x 2) 10)) 
;; ;;     (+ 20 (cond 
;; ;;      ((> x y) (set! x 2) 3) 
;; ;;      ((< x y) (set! x 2) 10)
;; ;;      (else (set! x 2) 1)))
;; ;;     (+ (f 3 5) (h x y) (g x y) )
;; ;;  )
;; ;; (define (g x y)       (+ x y))
;; ;; (define (main)(f 1 2)  0)
;; ;; "
;;  "
;; (
;;  (\"*int\" int) 
;;  (\"main\" int) 
;; )
;; "
;; )
;; )

					;(curry scm2cpp-match-values '(define (f x) (+ x y)))

;; (scm2cpp-match-display '(define (f x y) (set! u 20)  (+ x y)))

;; (scm2cpp-match-display 
;;  '(define (f x y) 
;;     (+ 10 (let ( (v (+ x 3)) (u (* 10 y))) 
;;       (set! u 20)  
;;       (+ x y))
;;     )
;;  ))

;; (scm2cpp-match-display 
;;  '(define (f x y) 
;;     (+ 10 (let ( (v 3) (u 10)) 
;;       (set! u 20)  
;;       (+ u y))
;;     )
;;  ))

;; (scm2cpp-match-display 
;;  '(define (f x y) 
;;     (+  10 lambda (x y) (+ x y)) 13)  
;;     )
;;  )

;; (scm2cpp-match-display 
;;  '(define (f x y) 
;;     (let ((z (lambda (x y) (+ x y))) )
;;       (lambda (u v) x (+ u v))
;;     ;0
;;     )))





;; (scm2cpp-match-display '(define (f x) (set! y 10) (+ y x )))
;;   -- checked in the test submodule after tmp-exp-str; the ones
;;   above it stay comments: their parameters are unconstrained, so
;;   their output carries a numbered template type

					;(display (scm2cpp-match '(let ((x u)(y 2))(set! z 19) (+ v 29 ))))
					;(scm2cpp-match '(let ((x 20)(y 2))(set! x 19)) )

					;(alpha-free->type-env '((a-int . a-int )) '((b-int . b-int ))) 
					;(scm2cpp-match 'x)
					;(scm2cpp-match '(+ x-int y-int 10 ))
					;(scm2cpp-match '(> x-int y-int ))
					;(scm2cpp-match '(set! v (+ x-int y-int 10 )))
					;(scm2cpp-match '(if (> x y ) (set! x 20 ) (set! y 30)))
					;(display (scm2cpp-match '(if (> x y ) (begin (set! x 20 ) (set! y 30) )  (set! y 1 )))) 
					;(display (scm2cpp-match '(begin (set! x 20 ) (set! y 30))))

					;(scm2cpp-match '(lambda (x) (+ x 10)))
					;(display (scm2cpp-match '(lambda (x) (+ x y))))
					;(display (scm2cpp-match '(define (f x) (+ x y))))
					;(display (scm2cpp-match '(define (f) (+ x y))))

					;(display "aa")
					;(newline)
					;(string-join '("one" "two" "three" "four") " potato ")







					;(scm2cpp-match '(define (f x-int y-int ) (display x) (display y) (+ x-int y-int )) )






;; (define %cpp-expression 
;;   (%rel 
;;    ( Exp O  O1  O2 Op OOp
;;      Pre Post S1 S2 S3 
;;      Clauses Body 
;;      X Y Z A B A-list V-list F
;;      XX YY 
;;      Tmp
;;      )
;;    [( X Y) (%string? X)  (%is Y (string-append "\"" X  "\"")) ] 
;;    [( X Y) (%number? X) (%is Y (number->string X)) ] 
;;    [( X Z) (%char? X) (%is Y (string X)) (%cpp-expression Y Z) ]
;;    [( X O) (%symbol? X)  (%is O (symbol->string X))  ]

;;    [( `(,Op ,X ,Y )  O) 
;;     (%member Op op-num-num-num) 
;;     (%cpp-expression X XX)
;;     (%cpp-expression Y YY)
;;     (%cpp-expression Op OOp)
;;     (%is O (string-append "(" XX OOp YY ")")) 
;;     ]

;;    ;; [( `(,Op . ( ,X . ( ,Y . ,Z )))  O) 
;;    ;;  (%member Op op-num-num-num) 
;;    ;;  (%cpp-expression    )
;;    ;;  (%cpp-expression Y YY)
;;    ;;  (%cpp-expression Op OOp)
;;    ;;  (%is O (string-append "(" XX OOp YY ")")) 
;;    ;;  ]

;;    ))

;; (%which (O) ( %cpp-expression "aaaa"    O))
;; (%which (O) ( %cpp-expression #\newline O))
;; (%which (O) ( %cpp-expression 12        O))
;; (%which (O) ( %cpp-expression 'a        O))
;; (%which (O) ( %cpp-expression '(+ a (* b 6 ))        O))


;; (define (cpp-expr expr)
;;   (match
;;    expr
;;    [(? number? X) (number->string X) ]
;;    [(? string? X) (string-append "\"" X  "\"") ]
;;    [(? char? X)   (string-append "'" (string expr)  "'") ]   
;;    [(? symbol? X) (symbol->string X)  ]
;;    [`( ,(? op-num-num-num? Op) ,V-list ...) 
;;     (string-append 
;;      "("
;;      (string-join (map cpp-expr V-list) (symbol->string Op))
;;      ")")
;;     ]

;;    ;; [_ ('else expr)]
;;    )
;; )

;; ;; ;(constant? 12)
;; ;; (cpp-expr "aaaa")
;; ;; (cpp-expr 'a)
;; ;; (cpp-expr 12)
;; ;; (number? 12)
;; ;; (char? #\newline)
;; ;; (cpp-expr  #\newline )
;; ;; (cpp-expr  (string #\newline ))
;; ;; (cpp-expr '(+ a (* b 6 )) ) 



;; ;; (define %scm2cpp-str
;; ;;   (%rel 
;; ;;    ( Exp Alpha Free Type Out
;; ;;      Pre Post S1 S2 S3 
;; ;;      Clauses Body 
;; ;;      X Y Z A B A-list V-list F
;; ;;      Tmp
;; ;;      )
;; ;;    [( X Alpha Free Type Y) (%string? X)  (%is Y (string-append "\"" X  "\"")) ] 
;; ;;    [( X Alpha Free Type Y) (%number? X) (%is Y (number->string X)) ] 
;; ;;    [( X Alpha Free Type Z) (%char? X) (%is Y (string X)) (%scm2cpp-str Y Alpha Free Type Z) ]
;; ;;    ))

;; ;; (%which (O) ( %scm2cpp-str "aaaa"    null null null O))
;; ;; (%which (O) ( %scm2cpp-str #\newline null null null O))
;; ;; (%which (O) ( %scm2cpp-str 12        null null null O))




;; (define (cpp-stat expr)
;;   (match 
;;    expr
;;    [ `(set ,X ,Y)  (format "~a = ~a " X (cpp-expr Y))]

;;    ))

;; (cpp-stat '(set x (+ a 12 (* 2 b))))

;; (let* (
;;        (lambda-name (gensym 'lambda))
;;        (lambda-obj-name (gensym lambda-name))
;;        )

;;   (format 
;; "struct ~a{ ~a{} void operator()(){
;; return x
;; }   
;; }~a
;; " lambda-name lambda-name lambda-obj-name)
;; )







