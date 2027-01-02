#lang racket

(provide 
 scm2cpp-match-port
 scm2cpp-match-values
 scm2cpp-match-list
 capi-functions
 capi-arrays
 shape-merged-copies
)

;;;; Signatures of the translated top-level functions, collected during
;;;; code generation for the optional C-API/Python output: one entry
;;;;   (fname ret-ctype ((param-name param-ctype by-ref? length?) ...))
;;;; per non-template function. Template functions cannot cross extern "C"
;;;; and are left out.  LENGTH?: may the function ask how long the vector
;;;; is that it gets there (lengths-asked, write-analysis.scm)?
;;[ja] -M 用: extern "C" ラッパにする関数の署名の蓄積(テンプレート関数は除く)。
;;[ja] length? は、その引数で受け取るベクタの長さを、関数が問うかもしれないか。
(define capi-function-list '())
;;[ja] 収集済みの C-API 用シグネチャを、定義順に並べ直して返す。
(define (capi-functions) (reverse capi-function-list))
;; The top-level arrays, by their C++ names, in reverse: under --cuda an
;; entry brings them back to the host before it returns, as it does the
;; caller's, and so does the definition of a variable (cuda-definition).
;;[ja] 大域の配列の C++ 名(定義と逆の順)。--cuda のラッパが呼び出しの終わりに、変数の定義が
;;[ja] その終わりに、ホストへ戻す。
(define capi-array-list '())
(define (capi-arrays) (reverse capi-array-list))
;;[ja] 収集リストを空に戻す。翻訳のたびに呼んで前回分を捨てる。
(define (capi-reset!) (set! capi-function-list '()) (set! capi-array-list '()))
;;[ja] 1 関数分のシグネチャ entry を収集リストの先頭に積む。
(define (capi-add! entry) (set! capi-function-list (cons entry capi-function-list)))

;; The functions merge-shape-copies wrote as one template in the last
;; translation: (name-in-C++ . the template's name), the function that
;; gave the template its name included.  A C entry for one of them calls
;; the template.
;;[ja] 直前の翻訳でテンプレート 1 つにまとめられた関数: (C++ での名前 . テンプレートの名前)。
(define shape-merged-list '())
(define (shape-merged-copies) shape-merged-list)

(require srfi/1)
(require mzlib/defmacro)
(require racket/pretty)
(require racket/file)

(require "alist-util.scm")
(require "list-util.scm")

;(require "./cl2scm/bsort.scm")



(require "schlep-name.scm")
(require "alpha-conv.scm")
(require "type-infer-util.scm")

(require "rewrite-derive.scm")
(require "rewrite-blas.scm")
(require "rewrite-rangefold.scm")
(require "rewrite-cxx.scm")
(require "rewrite-forms.scm")
(require "closure-boxes.scm")	; long-lived-closures, long-lived-vectors
(require "write-analysis.scm")
(require "vector-flow.scm")
(require (only-in "out-of-sight.scm" read-by-another-name?))
(require "let-floating.scm")
(require "counted-loops.scm")
(require (only-in "scope.scm" defined-names))
(require (only-in "type-infer-hm.scm" whole-indexes?))
(require "loop-dependence.scm")
(require "integral-image.scm")
(require "custom-binding.scm")

;; ;; type= match
;;;;(require "type-infer-match.scm")

;; ;;type= ck
(require "type-symbols.scm")


;(require "type-infer-rel.scm")
(require "type-infer-match.scm")
(require (only-in "shape-templates.scm" merge-shape-copies))

;; ;;  type=racklog
;(require racklog)
;(require "schelog-util.scm")
;(require "type-infer.scm")
;(require "schlep-out.scm")


(require "scm2cpp-function.scm")


(require "macro-expand.scm")




;;[ja] Scheme の組み込み関数名から、対応する C++ 側の関数名への対応表。
;;[ja] ここに載っている名前は呼び出し出力時にそのまま置き換えられる。
(define cpp-function-name-correspond-alist
  '(
    (eq? . "scm2cpp::is_eq")
    (eqv? . "scm2cpp::is_eqv")
    (equal? . "scm2cpp::is_equal")
    (null? . "scm2cpp::is_null")
    (pair? . "scm2cpp::is_pair")
    (cons . "scm2cpp::cons")
    (car . "scm2cpp::car")
    (cdr . "scm2cpp::cdr")
    (append . "scm2cpp::append")
    (list-ref . "scm2cpp::list_ref")
    (list-tail . "scm2cpp::list_tail")
    (length . "scm2cpp::length")
    (reverse . "scm2cpp::reverse")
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
    (scm2cpp-keep . "scm2cpp::keep")
    (scm2cpp-set-box! . "scm2cpp::set_box")
    ;(set-car! . "scm2cpp::set_car")
))

;; a fixed-length array of more elements than this is made on the heap
(define large-array-elements 100000)
(define global-variable-names (make-hasheq))	; the top-level variables
(define (note-global-variables! expr)
  (hash-clear! global-variable-names)
  (match expr
    [(list 'begin forms ...)
     (for ([f forms])
       (match f
         [(list 'define (? symbol? n) _ ...) (hash-set! global-variable-names n #t)]
         [_ (void)]))]
    [_ (void)])
  expr)
;; The table's entry for F, or #f.  (A function of the program's under
;; one of these names has another by now: own-functions-apart in
;; rewrite-cxx.scm.)
;;[ja] 関数名 f が対応表に載っているかを返す。載っていれば対応の組を返す。
(define (cpp-function-name-correspond-alist? f)
  (assoc f cpp-function-name-correspond-alist))


;;[ja] 対応表から関数名 f に対応する C++ 側の名前文字列を取り出す。
;;[ja] 載っていることを確認してから呼ぶ前提。
(define (cpp-function-name-in-correspond-alist f)
  (cdr (assoc f cpp-function-name-correspond-alist)))

;; The examples that used to sit here as comments, run by
;; `raco test scm2cpp-match.scm'; a translation never instantiates
;; the submodule.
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




;; A closure does not capture a top-level function: the function is in
;; scope wherever the closure's struct is, and a capture would be a
;; std::function member bound to a temporary.
;;[ja] クロージャはトップレベルの関数を捕獲しない(struct の中からそのまま呼べる)。
;; Nor a top-level variable: it is a C++ global, read and written where
;; it is.  A captured copy went stale, and a set! in the closure wrote
;; the copy.  (locals-off-globals keeps a local from being taken for one.)
;;[ja] トップレベルの変数も捕獲しない(C++ の大域変数をそのまま読み書きする)。
(define (captured-name? v) (not (or (hash-has-key? mutation-summary v) (hash-ref global-variable-names v #f))))

;; The back end the loops are written for (-P, SCM2CPP_PARALLEL): is it
;; one of MODES?
;;[ja] -P で選んだ並列方式(SCM2CPP_PARALLEL)が、挙げたもののどれかか。
(define (parallel-mode? . modes)
  (and (member (getenv "SCM2CPP_PARALLEL") modes) #t))

;; S, a statement.  One that starts with a closure's call, NAME(x)(y), is
;; a declaration to C++, an x of the type NAME, and nothing would be
;; called; in brackets it is the call.
;;[ja] NAME(x)(y) で始まる文は C++ では「NAME 型の変数 x の宣言」と読まれ、
;;[ja] 呼び出しにならないので、かっこで囲む。
(define (as-statement s) (if (regexp-match? #px"^\\s*\\w+\\(\\s*\\w+\\s*\\)\\(" s) (string-append "(" s ")") s))
;; TEXT, a definition's outside every function: a closure there has
;; nothing to capture, and C++ takes no [&] or [=].  One inside its braces
;; may, but the braces of T<..> {a, b} are no closure's.
;;[ja] 関数の外の定義の文面。そこのクロージャは捕獲するものがなく、[&] や [=] は C++ で誤りになる。
(define (captures-nothing text)
  (define open '())                     ; the braces around a place, #t: of a body
  (define head? #f)                     ; is the next one that of the closure just begun?
  (regexp-replace* #px"\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|\\[[&=]\\]|> *[{]|[{}]" text
                   (lambda (t)
                     (match t
                       [(regexp #rx"{$") (set! open (cons (or head? (equal? t "{")) open)) (set! head? #f) t]
                       ["}" (set! open (if (pair? open) (cdr open) '())) t]
                       [(or "[&]" "[=]") #:when (not (memq #t open)) (set! head? #t) "[]"]
                       [_ t]))))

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
  ;;;; hand the loop to OpenMP, to an offload target or to OpenACC.  Which
  ;;;; loop may have one is loop-dependence.scm's answer (loop-independent?);
  ;;;; whether it pays is decided here.
  ;;;; in-parallel-loop records whether generation is already inside an
  ;;;; annotated loop, since nesting a second directive inside the first
  ;;;; oversubscribes rather than helps.
  ;;[ja] 既に並列指示を付けたループの内側を生成中なら #t(入れ子は付けない)。
  (define in-parallel-loop #f)
  ;; The closures that the statement being written is inside of, the innermost first, each (KIND . ITSELF):
  ;; 'object, a struct that holds what it reads; 'stream, a lambda that holds it; 'block, a lambda called
  ;; on the spot.  The LOOP gets no directive where g++ 14 cannot have one: at a target directive that reads
  ;; a member which is a reference it stops with an internal error (with a copy the sum comes out wrong),
  ;; and so at an OpenACC one that reads a std::vector, or anything else that a copy has to make, which a
  ;; lambda captured; and OpenACC has no sum in a member.
  ;;[ja] 今書いている文を囲むクロージャ(内側から)。種類は、読むものを自分で持つ struct('object)、それを持つラムダ('stream)、
  ;;[ja] その場で呼ばれるラムダ('block)。g++ 14 が受け付けない所には指示を付けない。-P gpu の指示が参照のメンバを読むと
  ;;[ja] 内部エラーで止まり(写しなら和を誤る)、-P acc の指示が、ラムダの捕捉した std::vector など写しに手間の要るものを読んでも
  ;;[ja] 止まる。-P acc では、メンバに和を取ることもできない。
  (define closures-around '())
  (define (directive-possible? mode loop)
    (define holder (assf (lambda (kind) (memq kind '(object stream))) closures-around))
    (define (member? x) (not (memq x (names-bound-in (cdr holder)))))
    (define (copied-as-it-is? x)
      (or (view-name? x) (match (vtype x) [`(make-vector ,(? number?) ,t) (not (pair? t))] [t (not (or (pair? t) (member t unknown-type-list)))])))
    (case mode
      [("gpu") (not holder)]
      [("acc") (and (not (and holder (ormap member? (assigned-names loop))))
		    (or (null? closures-around) (eq? (caar closures-around) 'object) (andmap copied-as-it-is? (flatten-symbols loop))))]
      [else #t]))

  ;; the function being emitted
  ;;[ja] いま出力している関数の名前。
  (define current-top-fn #f)
  ;; does STMT, of that function, possibly write V?
  (define (writes? stmt v) (stmt-writes? stmt v current-top-fn))
  ;; ... may it change the array V, by whatever name (vector-flow.scm)?
  (define (changes? stmt v) (may-change? stmt v (or current-top-fn 'main)))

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
      (if (or in-parallel-loop (not m) (string=? m "thrust") (not (pair? bindings)) (not (directive-possible? m (list bindings pred body))))
          (cons "" #f)
          (let* ([reductions (loop-independent? current-top-fn bindings pred body)]
                 [trip (loop-trip-count bindings pred)]
                 [inner (inner-work (caar bindings) body)]
                 [work (cond [(not trip) #f]
                             [(equal? inner 1) trip]
                             [(and (number? trip) (number? inner)) (* trip inner)]
                             [else `(* ,trip ,inner)])])
            (cond
              [(not (and reductions (whole-rounds? bindings pred))) (cons "" #f)]
              ;; a count it cannot read gets no directive: an unguarded one
              ;; forks threads for every call, however short the loop
              [(not work) (cons "" #f)]
              [(and (number? work) (< work (omp-min-trip))) (cons "" #f)]
              [else
               (let* ([cnd (and (not (number? work))
                                (str-a (if (needs-a-round? inner) (format "~a > 0 && " (cexp trip)) "")
                                       (format "~a > ~a" (cexp work) (omp-min-trip))))]
                      [guard (if (or (not cnd) (string=? m "omp")) "" (format " if(~a)" cnd))]
                      [extra (apply str-a (map (lambda (r) (format " reduction(~a:~a)" (cdr r) (cname (car r))))
                                               reductions))]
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
  ;; Does the loop count in integers, as far as its types say?  A directive asks for that, and a
  ;; kernel has a thread for each: up to 2.5 there are three rounds, which (long)2.5 does not say.
  ;;[ja] ループが整数で数えているか(型から分かる範囲で)。指示もカーネルも整数の回数が要る。2.5 までなら 3 回だが、
  ;;[ja] (long)2.5 は 2 になる。
  (define (whole-rounds? bindings pred)
    (match-define (list v start _ ...) (car bindings))
    (define end (match (ends-at (car pred)) [`(,_ ,_ ,b) b] [_ #f]))
    (not (memq 'double (map number-kind (list v start end)))))
  ;;;; --cuda (SCM2CPP_PARALLEL=cuda): a loop the dependence test accepts,
  ;;;; whose body only computes on scalars and array elements, is emitted as
  ;;;; a CUDA kernel -- one thread per iteration, a sum added up block by
  ;;;; block (cu::sum_block) -- launched when the trip count reaches
  ;;;; scm2cpp::cu::min_trip(), the host loop otherwise.  Arrays live on the
  ;;;; device across statements (scm2cpp-cuda.hpp): a device statement takes
  ;;;; cu::dev(a) and marks what it writes; in a function that reaches a
  ;;;; device statement, every other statement is bracketed (cuda-wrap) by
  ;;;; cu::need_host for the arrays it uses and cu::wrote_host for the ones
  ;;;; it may write.  Of a statement that contains device statements (a loop
  ;;;; around them, a call to such a function) the brackets are for what it
  ;;;; evaluates itself (cuda-head); its parts have their own.  Where the
  ;;;; device runs in the middle of an expression, the arrays the rest of
  ;;;; the expression uses are brought back right after it (cuda-then), and
  ;;;; at the end of a loop's body those of its test and its steps
  ;;;; (cuda-loop-end).  An array that is made drops the mirror a dead one
  ;;;; may have left at its address (cu::fresh, cuda-declared).
  ;;[ja] --cuda: 依存解析を通り、本体がスカラーと配列要素だけを計算するループを
  ;;[ja] CUDA カーネルとして出す(1 反復 1 スレッド、和はブロックごとに足し合わせる)。
  ;;[ja] 配列は文をまたいでデバイスに置き、ホストの文の前後で同期する。デバイスの文を
  ;;[ja] 中に持つ文は、自分で計算する部分(cuda-head)の配列だけを同期する。式の途中や
  ;;[ja] ループの本体でデバイスが動いた後は、残りの部分が使う配列をそこで取り戻す。
  (define (cuda-mode?) (parallel-mode? "cuda"))
  ;; statements are given brackets: inside a function that reaches the
  ;; device, but not inside a statement that has its own
  (define cuda-sync-active #f)
  ;; (statement lambda arrays): the statement whose expressions are being
  ;; written, what makes the host copies good for them again, a C++
  ;; function without arguments, and the arrays it uses
  ;; #t: the marks of the statement being written stand after it, for all that
  ;; is in it; a statement: for that one alone (cuda-put?)
  (define cuda-marked-after #f)
  (define cuda-resync #f)
  (define (cuda-resync-of e used written [captures "[&]"])
    (and (pair? used)
         (list e (cuda-function captures (str-a (cuda-calls "need_host" used) (cuda-calls "wrote_host" written))) used)))
  (define in-cuda-kernel #f)
  ;; the loop bodies being emitted as their host fallback, by identity
  (define cuda-host-forced (make-hasheq))
  (define cuda-kernel-count 0)
  (define cuda-scalar-ops
    '(+ - * / < > <= >= = not and or abs sqrt exp log sin cos tan atan floor expt
      exact->inexact inexact->exact remainder quotient modulo max min zero? negative?
      positive? if))

  ;; The program's functions as they are emitted, names told apart, by
  ;; name: (params . body).  Not as written: the dependence test goes by
  ;; names, and on a loop whose inner counter is called like its bound it
  ;; said no in the text and yes at the loop, so that the kernel was made
  ;; and the callers did not know that the arrays were on the device.
  ;;[ja] 出力するとおりの(名前の付け替えが済んだ)関数の表。書かれたままの文面で引くと、
  ;;[ja] 出力時の判定と答えが食い違うことがある。
  (define cuda-fn-table-cache #f)
  (define (cuda-fn-table)
    (unless cuda-fn-table-cache
      (set! cuda-fn-table-cache
	    (for/hasheq ([f (cdr expr-alpha)] #:when (match f [`(define (,_ ,_ ...) ,_ ...) #t] [_ #f]))
	      (values (caadr f) (cons (cdadr f) (cddr f))))))
    cuda-fn-table-cache)

  ;; Only scalars and array elements, the operations the device has, and
  ;; calls to functions in DEV.  A let, do, cond or begin only where it is
  ;; a statement (or the tail of a function), not inside an expression.
  ;;[ja] 式の中に let・do・cond・begin があるものはカーネルにしない。文としてなら使える。
  (define (cuda-kernel-ok? e dev)
    (define (value-ok? e)
      (match e
        [(or (? number?) (? boolean?) (? symbol?)) #t]
        [`(vector-ref ,(? symbol?) ,i) (value-ok? i)]
        [`(,(? symbol? f) ,args ...)
         (and (or (memq f cuda-scalar-ops) (memq f dev)) (andmap value-ok? args))]
        [_ #f]))
    (define (all-ok? es) (andmap (lambda (x) (cuda-kernel-ok? x dev)) es))
    (match e
      ['(void) #t]			; an arm that does nothing
      [`(vector-set! ,(? symbol?) ,i ,v) (and (value-ok? i) (value-ok? v))]
      [`(set! ,(? symbol?) ,v) (value-ok? v)]
      [`(begin ,es ...) (all-ok? es)]
      [`(,(or 'if 'when 'unless) ,c ,es ...) (and (value-ok? c) (all-ok? es))]
      [`(cond (,cs ,ess ...) ...)
       (and (andmap (lambda (c) (or (eq? c 'else) (value-ok? c))) cs) (andmap all-ok? ess))]
      [`(let ((,_ ,inits) ...) ,body ...) (and (andmap value-ok? inits) (all-ok? body))]
      [`(do ((,_ ,inits-steps ...) ...) (,test ,results ...) ,body ...)
       (and (andmap value-ok? (cons test (append* inits-steps))) (all-ok? results) (all-ok? body))]
      [_ (value-ok? e)]))

  ;; Does the function F touch no top-level variable?  (What a table or a
  ;; box has it is given, or takes from what it is given.)
  (define (no-globals? F) (null? (remq in-holders (hash-ref fn-globals-read F '()))))
  ;; The functions a kernel may call: of scalars, their bodies kernel
  ;; material that touches no top-level variable (which is host memory).
  (define cuda-device-fns-cache #f)
  (define (cuda-device-fns)
    (or cuda-device-fns-cache
        (let loop ([dev '()])
          (let ([new (for/list ([(F d) (cuda-fn-table)]
                                #:when (and (not (memq F dev))
                                            (not (eq? F 'main))
                                            (no-globals? F)
                                            (andmap cuda-scalar-cpptype (car d))
                                            (match (cuda-type F)
                                              [`(lambda ,_ ,r) (cuda-scalar-type? r)] [_ #f])
                                            (andmap (lambda (x) (cuda-kernel-ok? x (cons F dev))) (cdr d))))
                       F)])
            (if (null? new)
                (begin (set! cuda-device-fns-cache dev) dev)
                (loop (append new dev)))))))

  ;; The shape a kernel takes: one counted variable, (= v N) or (>= v N).
  (define (cuda-loop-shape bindings pred)
    (match (list bindings pred)
      [(list (list (list v start `(+ ,v2 1))) (list (app ends-at `(,(or '= '>=) ,v3 ,N))))
       #:when (and (eq? v v2) (eq? v v3))
       (list v start N)]
      [_ #f]))

  ;; The part of the test that needs no types, for a loop of the function F.
  (define (cuda-kernel-shape? F bindings pred E)
    (let ([sh (cuda-loop-shape bindings pred)])
      (and sh
           (not (and (number? (caddr sh)) (< (caddr sh) 4096)))
           (cuda-kernel-ok? `(begin ,@E) (cuda-device-fns))
           (let ([reductions (loop-independent? F bindings pred E)])
             (and reductions (andmap (lambda (r) (eq? (cdr r) '+)) reductions))))))

  ;; The expressions and statements right inside E.
  (define (cuda-parts e)
    (match e
      [`(quote ,_) '()]
      [(or `(let ,(? symbol?) ,(? list? bs) ,body ...) `(let ,(? list? bs) ,body ...))
       (append (append-map cdr bs) body)]
      [`(do ,(? list? bs) ,(? list? pred) ,body ...) (append (append-map cdr bs) pred body)]
      [`(cond ,(? list? clauses) ...) (append* clauses)]
      [(or `(lambda ,_ ,body ...) `(define ,_ ,body ...)) body]
      [`(,(? symbol?) ,args ...) args]
      [(? list?) e]
      [_ '()]))

  ;; The program's code by function, #f for the values of its top-level
  ;; variables: ((name . body) ..).
  (define (cuda-bodies)
    (cons (cons #f (filter-map (lambda (f) (match f [`(define ,(? symbol?) ,E) E] [_ #f])) (cdr expr-alpha)))
          (for/list ([(F d) (cuda-fn-table)]) (cons F (cdr d)))))

  ;; Which functions reach a device statement -- a product of the array
  ;; algebra, a kernel loop, a call to such a function -- and whether a
  ;; function value may be one of them: (functions . values?), #f among
  ;; the functions when a top-level variable's value does.  With VALUES?
  ;; any call of a value -- a parameter, a local function, a promise that
  ;; is forced, a function handed to map -- may reach the device.
  ;;[ja] デバイスの文にたどり着く関数の集合と、関数の値がその 1 つでありうるか。大域変数の値が
  ;;[ja] たどり着くときは #f も入る。値を通した呼び出し(仮引数、局所関数、force、map に渡す関数)は、
  ;;[ja] 後者のときデバイスに届きうる。
  (define cuda-reach-cache #f)
  (define (cuda-reach)
    (or cuda-reach-cache
        (let loop ([act '()] [values? #f])
          (define (reaches? F e)
            (or (match e
                  [`(do ,(? list? bs) ,(? list? pred) ,E ...) (cuda-kernel-shape? F bs pred E)]
                  [_ (cuda-call? e act values?)])
                (ormap (lambda (x) (reaches? F x)) (cuda-parts e))))
          (define (hands-on? F e)       ; does a function value in E reach the device?
            (match e
              [(? symbol? s) (and (memq s act) #t)]
              [(or `(lambda ,_ ,body ...) `(define (,_ ...) ,body ...) `(let ,(? symbol?) ,_ ,body ...))
               (ormap (lambda (x) (or (reaches? F x) (hands-on? F x))) body)]
              [_ (ormap (lambda (x) (hands-on? F x)) (cuda-parts e))]))
          (define (in-body? ask b) (ormap (lambda (x) (ask (car b) x)) (cdr b)))
          (let ([act2 (for/list ([b (cuda-bodies)] #:when (or (memq (car b) act) (in-body? reaches? b))) (car b))]
                [values2 (or values? (ormap (lambda (b) (in-body? hands-on? b)) (cuda-bodies)))])
            (if (and (= (length act2) (length act)) (eq? values2 values?))
                (begin (set! cuda-reach-cache (cons act values?)) cuda-reach-cache)
                (loop act2 values2))))))
  (define (cuda-active-fns) (car (cuda-reach)))
  ;; Is E a call that may run something on the device, ACT being the
  ;; functions that do and VALUES? saying whether a function value may?
  (define (cuda-call? e act values?)
    (define (local? x) (and (assq x env-type-local) (not (hash-ref (cuda-fn-table) x #f)))) ; not a builtin either
    (define (value? x)
      (match x
        [(? symbol?) (or (hash-ref (cuda-fn-table) x #f) (match (cuda-type x) [`(lambda ,_ ...) #t] [_ #f]))]
        [`(lambda ,_ ...) #t]
        [`(let ((,f (lambda ,_ ...))) ,f) #t]
        [_ #f]))
    (match e
      [`(,(? symbol? f) ,args ...)
       (and (or (memq f product-ops) (memq f act)
                (and values?
                     (not (hash-ref (cuda-fn-table) f #f))
                     (not (memq f '(quote let do if cond when unless begin define lambda set! and or not)))
                     (or (memq f '(force cdr)) (local? f) (ormap value? args))))
            #t)]
      [_ #f]))
  (define (cuda-device-call? e) (cuda-call? e (car (cuda-reach)) (cdr (cuda-reach))))

  ;; The free symbols of E, call heads left out.
  (define (cuda-free-syms e bound)
    (define (all es bound) (append-map (lambda (x) (cuda-free-syms x bound)) es))
    (define (in-body es bound) (all es (append (defined-names es) bound))) ; what a body defines is its own
    (match e
      [(? symbol? s) (if (memq s bound) '() (list s))]
      [`(quote ,_) '()]
      [`(let ,(? symbol? name) ((,vs ,inits) ...) ,es ...)
       (append (all inits bound) (in-body es (cons name (append vs bound))))]
      [`(let ((,vs ,inits) ...) ,es ...) (append (all inits bound) (in-body es (append vs bound)))]
      [`(do ((,vs ,inits ,steps ...) ...) ,pred ,es ...)
       (append (all inits bound) (all (append (append* steps) pred) (append vs bound)) (in-body es (append vs bound)))]
      [`(lambda ,ps ,es ...) (in-body es (append (if (list? ps) ps '()) bound))]
      [`(begin ,es ...) (in-body es bound)]
      [`(define ,(? symbol?) ,e) (cuda-free-syms e bound)]
      [`(cond ,(? list? clauses) ...) (all (append* clauses) bound)]
      [`(,(? symbol?) ,args ...) (all args bound)]
      [(? list?) (all e bound)]
      [_ '()]))

  (define (cuda-type v)
    (with-handlers ([(lambda (x) #t) (lambda (x) #f)]) (vtype v)))
  ;; an array, or a box that holds one (a captured array that is assigned),
  ;; or has a box with one in it (its cell, of a vector that has a box)
  (define (cuda-array? v)
    (let inside ([t (cuda-type v)])
      (match t [`(scm2cpp-box ,t) (inside t)] [_ (and t (container-type? t))])))
  ;; Does V get a new array where it is defined, with the value E or as a
  ;; loop's variable?  An array in a box was new when the box was made, and one
  ;; in a list when its node was (not so one in a tuple, a value).
  (define (cuda-new-array? v [e #f])
    (and (cuda-mode?) (not in-cuda-kernel) (cuda-array? v)
         (match (cuda-type v) [`(scm2cpp-box ,_) #f] [t (not (list-element t))])
         (match e [`(scm2cpp-unbox ,_) #f] [_ #t])))
  ;; the element type of the array V where a kernel can take it, or #f
  (define (cuda-elem-cpptype v)
    (match (cuda-type v)
      [`(make-vector ,_ ,T)
       (let ([c (parameterize ([int64-now (and (memq (orgn v) int64-elem-names) #t)]) (cpptype-elem T))])
         (and (member c '("double" "int" "std::int64_t")) c))]
      [_ #f]))
  (define (cuda-scalar-type? t)
    (and (not (pair? t)) (member (cpptype t) '("double" "int" "long" "std::int64_t" "bool")) #t))
  (define (cuda-scalar-cpptype v)
    (let ([t (cuda-type v)]) (and t (cuda-scalar-type? t) (cpptype t))))

  ;; What of E the host computes itself, for the two questions below: E
  ;; without the bodies of its functions (they have brackets of their own,
  ;; clambda), without an array only measured, and without the arrays
  ;; handed whole to something that runs on the device and sees to them.
  ;; What a function hands on, as a box, may be in an array that E uses.
  ;;[ja] 式や文 e のうちホストが自分で計算する部分。関数の本体、長さを聞くだけの配列、
  ;;[ja] デバイスに届く関数へ丸ごと渡す配列(渡した先が面倒を見る)を除く。関数が箱のまま手渡すベクタは残す。
  (define (cuda-host-part e)
    (define (array-itself a)            ; the indices of a row; of a name, nothing
      (match a
        [(or (? symbol?) `(scm2cpp-unbox ,_)) 0]
        [`(vector-ref ,x ,i) (list 'begin (array-itself x) (cuda-host-part i))]
        [_ (cuda-host-part a)]))
    (match e
      [`(quote ,_) e]
      [`(lambda ,_ ...) (let ([free (cuda-free-syms e '())]) (cons 'begin (filter (lambda (x) (memq x free)) (boxes-named e))))]
      [`(define (,_ ...) ,_ ...) 0]
      [`(vector-length ,x) (array-itself x)]
      [`(,(? symbol? f) ,args ...)
       #:when (or (memq f product-ops) (memq f (cuda-active-fns)))
       (cons 'begin
             (append (hash-ref boxes-by-call f '())
                     (for/list ([a args])
                       (match a
                         [(? symbol?) (if (cuda-array? a) 0 a)]
                         [`(,(or 'vector-ref 'scm2cpp-unbox) ,_ ...) #:when (container-type? (expr->type a)) (array-itself a)]
                         [_ (cuda-host-part a)]))))]
      [(? list?) (map cuda-host-part e)]
      [_ e]))
  ;; The arrays E uses, those a function called in it reaches by their
  ;; top-level names included, and the ones it may write.
  (define (cuda-globals table e)
    (define (called e)
      (append (match e
                [`(,(? symbol? f) ,_ ...)
                 #:when (and (hash-ref (cuda-fn-table) f #f) (not (memq f (cuda-active-fns)))) (list f)]
                [_ '()])
              (append-map called (cuda-parts e))))
    (remq* (list in-holders) (append-map (lambda (f) (hash-ref table f '())) (called e))))
  (define (cuda-arrays-in e)
    (remove-duplicates (filter cuda-array? (append (cuda-free-syms e '()) (cuda-globals fn-globals-read e)))))
  ;; (the arrays of a list or a hash table: whenever it is used; to give a
  ;; variable another box writes no array, and a loop that goes on has its
  ;; own brackets)
  ;;[ja] リストや表の中の配列は、使うたびに書いたとみなす。変数に別の箱を入れるだけなら、配列は書いていない。
  (define (cuda-written-in e)
    (define (without-boxes-given a)
      (let walk ([e e])
        (match e
          [`(,h ,(== a eq?) ,v) #:when (cuda-gives-box? h a) (walk v)]
          [(? pair?) (cons (walk (car e)) (walk (cdr e)))]
          [_ e])))
    (let ([globals (cuda-globals fn-globals-written e)])
      (filter (lambda (a)
                (or (stmt-writes? (without-boxes-given a) a current-top-fn #f) (memq a globals)
                    (match (cuda-type a) [(or `(make-vector ,_ ...) `(vector ,_ ...)) #f] [`(scm2cpp-box ,_) #f] [_ #t])))
              (cuda-arrays-in e))))

  ;; Does (H A ..) give the variable A another box, with another array in it?
  (define (cuda-gives-box? h a)
    (match (cons h (and (symbol? a) (cuda-type a)))
      [(or `(set! scm2cpp-box ,_) `(scm2cpp-set-box! scm2cpp-box (scm2cpp-box ,_))) #t]
      [_ #f]))
  ;; The variables that E gives another box, or that a function called in E
  ;; may: one of the program's the top-level variables it writes, any other
  ;; value that is called (a closure, a promise) what the form assigns, too.
  ;;[ja] E の中で別の箱を入れられる変数。呼び出した関数やクロージャが入れるものも含む。
  (define (cuda-given-boxes e)
    (append (cuda-box-given e)
	    (cuda-given-by-call e)
	    (if (memq (and (pair? e) (car e)) '(lambda define)) '() (append-map cuda-given-boxes (cuda-parts e)))))
  (define (cuda-box-given e) (match e [`(,h ,a ,_) #:when (cuda-gives-box? h a) (list a)] [_ '()]))
  (define (cuda-given-by-call e)
    (define (written-by fs)
      (filter (lambda (a) (or (cuda-gives-box? 'set! a) (cuda-gives-box? 'scm2cpp-set-box! a)))
	      (append-map (lambda (f) (hash-ref fn-globals-written f '())) fs)))
    (define (given-in e) (append (cuda-box-given e) (append-map given-in (cuda-parts e))))
    (match e
      [`(,(? symbol? h) ,_ ...) #:when (hash-ref (cuda-fn-table) h #f) (written-by (list h))]
      [`(,h ,_ ...) #:when (or (pair? h) (eq? h 'force) (memq h bound-in-form))
       (append (given-in form-in-hand) (written-by (hash-keys (cuda-fn-table))))]
      [_ '()]))

  (define (cuda-kernel-plan bindings pred E)
    (and (cuda-mode?) (not in-cuda-kernel) (not in-parallel-loop)
         (not (hash-ref cuda-host-forced E #f))
         (cuda-kernel-shape? current-top-fn bindings pred E)
         (let* ([sh (cuda-loop-shape bindings pred)]
                [v (car sh)]
                [body `(begin ,@E)]
                [reds (scalars-written body)]
                [free (remove-duplicates
                       (filter (lambda (s) (not (or (eq? s v) (memq s reds)
                                                    (hash-ref (cuda-fn-table) s #f))))
                               (cuda-free-syms body '())))]
                [arrays (filter cuda-array? free)]
                [scalars (filter (lambda (s) (not (cuda-array? s))) free)])
           (and (andmap cuda-elem-cpptype arrays)
                (andmap cuda-scalar-cpptype scalars)
                (andmap (lambda (r) (equal? (cuda-scalar-cpptype r) "double")) reds)
                (cuda-scalar-cpptype v)
                (whole-rounds? bindings pred)
                (list v (cadr sh) (caddr sh) arrays (cuda-written-in body) scalars reds)))))

  ;; Does E put another array into a variable, an array, a list or a table?
  ;; That one has another address than the one that was there, so a mark before
  ;; the statement does not reach it, and an array that is gone may have left a
  ;; mirror at the address.  It is marked right there, in the functions that stay
  ;; on the host as well, unless the marks of its statement come after it.
  ;;[ja] 式 E が、変数・配列・リスト・表に別の配列を入れるか。新しい配列は番地が違うので、文の前に付けた印は
  ;;[ja] 届かない。消えた配列の写しが、その番地に残っていることもある。文の後ろに印が付くとき以外は、入れたその場で
  ;;[ja] 印を付ける。デバイスを使わない関数の中でも同じ。
  (define (cuda-put? e)
    (match e
      [(or `(,(or 'vector-set! 'hash-set!) ,_ ,_ ,v) `(vector-fill! ,_ ,v)) (let ([t (expr->type v)]) (and (pair? t) (container-type? t)))]
      [`(set! ,x ,v) (cuda-new-array? x v)]
      [_ #f]))

  ;; The runtime's NAME (need_host, wrote_host, ..) of one array, and of several.
  ;; (One that a function called uses is a top-level variable, and the form
  ;; being written may have another variable of that name.)
  ;;[ja] 呼び出した関数が使う大域変数は、書いている関数の局所変数と同じ綴りかもしれないので :: を付ける。
  (define (cuda-runtime-call name a)
    (define c (cname a))
    (define hidden? (and (not (memq a bound-in-form)) (ormap (lambda (x) (equal? (cname x) c)) bound-in-form)))
    (c-includes-add "\"scm2cpp-cuda.hpp\"")
    (format "scm2cpp::cu::~a(~a)" name
            (let unboxed ([t (cuda-type a)] [c (if hidden? (str-a "::" c) c)])
              (match t [`(scm2cpp-box ,t) (unboxed t (format "scm2cpp::unbox(~a)" c))] [_ c]))))
  (define (cuda-calls name vs)
    (apply str-a (map (lambda (a) (format "~a;~n" (cuda-runtime-call name a))) vs)))
  ;; CALLS as the body of a C++ function, on one line.
  (define (cuda-function captures calls)
    (format "~a{ ~a}" captures (string-replace calls "\n" " ")))

  ;; The kernel for the loop of PLAN (its definition is written at once,
  ;; so that it stands before the function that launches it), and the
  ;; launch, with the host loop below the threshold.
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
              [sum? (pair? reds)]
              [all (lambda (xs) (apply str-a (map (lambda (x) (str-a ", " x)) xs)))]
              ;; (every thread comes to the end: the threads of a block add up together there)
              [kdef (format "static __global__ void ~a(long scm2cpp_cnt, ~a scm2cpp_lo~a) {~n  long scm2cpp_t = blockIdx.x * (long)blockDim.x + threadIdx.x;~n~a  if (scm2cpp_t < scm2cpp_cnt) {~n  ~a ~a = scm2cpp_lo + (~a)scm2cpp_t;~n  {~a}~n}~n~a}~n"
                            kname (cuda-scalar-cpptype v)
                            (all (if sum? (append params '("double* scm2cpp_sums")) params))
                            (apply str-a (map (lambda (r) (format "  double ~a = 0.0;~n" (cname r))) reds))
                            (cuda-scalar-cpptype v) (cname v) (cuda-scalar-cpptype v)
                            kbody
                            (apply str-a (for/list ([r reds] [k (in-naturals)])
                                           (format "  scm2cpp::cu::sum_block(scm2cpp_sums, ~a, ~a);~n" k (cname r)))))]
              [args (append (map (lambda (a) (format "scm2cpp::cu::dev(~a)" (cname a))) arrays)
                            (map cname scalars)
                            (if sum? '("scm2cpp_sums") '()))]
              ;; the host loop: bracketed as a whole when nothing in it
              ;; runs on the device, statement by statement otherwise (an
              ;; inner loop may still be a kernel)
              [whole? (begin (hash-set! cuda-host-forced E #t)
                             (begin0 (not (ormap cuda-contains-device? E))
                                     (hash-remove! cuda-host-forced E)))])
         (hout kdef)
         ;; (names alone between <<< and >>> are a template to astyle, which lays out the braces after it otherwise)
         (format "{ long scm2cpp_cnt = (long)(~a) - (long)(~a);~nif (scm2cpp_cnt >= scm2cpp::cu::min_trip()) {~n~a~a<<<(unsigned)((scm2cpp_cnt + 255) / 256), 256>>>(scm2cpp_cnt, ~a~a);~nscm2cpp::cu::launched(\"~a\");~n~a~a} else {~n~a~a~a}~n}"
                 (cexp N) (cexp start)
                 (if sum? (format "double* scm2cpp_sums = scm2cpp::cu::sum_slots(~a, scm2cpp_cnt);~n" (length reds)) "")
                 kname (cexp start) (all args) kname
                 (cuda-calls "wrote_dev" written)
                 (apply str-a (for/list ([r reds] [k (in-naturals)])
                                (format "~a = ~a + scm2cpp::cu::sum_of(scm2cpp_sums, ~a, scm2cpp_cnt);~n"
                                        (cname r) (cname r) k)))
                 (if whole? (cuda-calls "need_host" arrays) "")
                 (host-loop-thunk)
                 (if whole? (cuda-calls "wrote_host" written) "")))]))

  ;; Does running S run something on the device?  Making a function does not.
  (define (cuda-contains-device? s)
    (match s
      [(or `(lambda ,_ ...) `(define (,_ ...) ,_ ...)) #f]
      [_ (or (match s
               [`(do ,(? list? bs) ,(? list? pred) ,E ...) (and (cuda-kernel-plan bs pred E) #t)]
               [_ (cuda-device-call? s)])
             (ormap cuda-contains-device? (cuda-parts s)))]))
  ;; What a statement that contains device statements evaluates itself,
  ;; as one form: the inits of a let, the test of an if, the bounds of a
  ;; kernel, all of an expression.
  ;;[ja] デバイスの文を中に持つ文が自分で計算する部分(let の初期値、if の条件、ループの初期値・
  ;;[ja] 終了条件・更新、式の文ならその全部)。
  (define (cuda-head s)
    (match s
      [`(begin ,_ ...) 0]
      [`(let ,(? list? bs) ,_ ...) `(let ,bs 0)]
      ;; a loop, or a function object: its statements have their own brackets
      [`(let ,(? symbol?) ((,_ ,inits) ...) ,_ ...) `(begin ,@inits)]
      [`(do ,(? list? bs) ,(? list? pred) ,E ...)
       (if (cuda-kernel-plan bs pred E) `(begin ,(cadar bs) ,(car pred)) `(do ,bs (,(car pred))))] ; the result is a statement
      [`(,(or 'if 'when 'unless) ,c ,_ ...) c]
      [`(cond (,cs ,_ ...) ...) (cons 'begin (remq 'else cs))]
      [_ s]))
  ;; Bracket the statement S, whose translation THUNK produces; TAIL says
  ;; it is the function's last (nothing may follow a return), or, 'round, the
  ;; last one in a round of a loop.  A statement
  ;; that keeps the device busy marks what it writes beforehand -- the
  ;; host copies are good and the device's stale from there on, as after
  ;; every device call inside it -- and so does a returned value.  A row
  ;; put into an array is a new array: marked once it is there.  A name is
  ;; no longer the array's where the variable is given another box, so what
  ;; is written is marked before that: S beforehand, or statement by
  ;; statement what S has in it.
  ;;[ja] 途中で変数に別の箱が入ると、名前は書いた配列を指さなくなる。印はその前に付ける
  ;;[ja] (代入文なら文の前、中に代入を含む文なら中の文ごと)。
  (define (cuda-wrap s thunk tail)
    (define made			; the array an internal define makes
      (match s
        [`(define ,(? symbol? x) ,e)
         #:when (and current-top-fn (cuda-new-array? x e))
         (cuda-calls "fresh" (list x))]
        [_ ""]))
    (cond
      [(not (and (cuda-mode?) cuda-sync-active (not in-cuda-kernel))) (str-a (thunk) made)]
      [(and cuda-resync (eq? s (car cuda-resync))) (thunk)] ; has its brackets (cuda-definition)
      [else
       (let* ([given (cuda-given-boxes s)]
              [inside (match s [`(,h ,a ,v) #:when (cuda-gives-box? h a) (cuda-given-boxes v)] [_ given])]
              [dev? (or (cuda-contains-device? s) (pair? inside))]
              [head (if dev? (cuda-head s) s)]
              [part (cuda-host-part head)]
              [used (cuda-arrays-in part)]
              [need (cuda-calls "need_host" used)]
              [written (cuda-written-in part)]
              [wrote (cuda-calls "wrote_host" written)]
              [after? (and (or (not tail) (and (eq? tail #t) (returns-nothing?)))
                           (or (not dev?) (and (eq? head s) (not (cuda-device-call? s)))))]
              [was cuda-resync]
              [was-after cuda-marked-after])
         (set! cuda-sync-active dev?)
         (set! cuda-resync (and dev? (cuda-resync-of s used written)))
         (set! cuda-marked-after (and after? (or (not dev?) s)))
         (define-values (gone there) (partition (lambda (a) (memq a given)) written))
         ;; what the statement around this one reads by a variable given a box
         (define back (if (and was (not tail)) (filter (lambda (a) (memq a given)) (caddr was)) '()))
         ;; (the brackets behind it name these, whatever variables it has inside)
         (let ([code (with-code-after (append (if after? there '()) back code-after) thunk)])
           (set! cuda-sync-active #t)
           (set! cuda-resync was)
           (set! cuda-marked-after was-after)
           (str-a need
                  (if (or dev? (not after?)) wrote (cuda-calls "wrote_host" gone))
                  code
                  (if after? (cuda-calls "wrote_host" there) "")
                  (cuda-calls "need_host" back)
                  made)))]))
  ;; CODE is the expression E inside a statement (cexp): where it may run
  ;; something on the device, or give a variable another box, the arrays the
  ;; statement goes on to use are brought back as soon as it is done.  An array
  ;; that it puts somewhere is marked (cuda-put?), and not brought back, which
  ;; would write into it what a dead one had at its address.
  (define (cuda-then e code)
    (define (runs-device?)
      (match e
        [`(,(or 'let 'do 'cond) ,_ ...) (cuda-contains-device? e)] ; a closure called on the spot
        [_ (or (cuda-device-call? e)
               (ormap (lambda (a) (memq a (caddr cuda-resync))) (cuda-given-by-call e)))]))
    (define (void?)
      (equal? "void" (with-handlers ([(lambda (x) #t) (lambda (x) #f)])
                       (cpptype (match e
                                  [`(,(? symbol? f) ,_ ...) #:when (hash-ref (cuda-fn-table) f #f) (last (vtype f))]
                                  [_ (expr->type e)])))))
    (cond
      [(and (cuda-mode?) (cuda-put? e) (not (memq cuda-marked-after (list #t e))) (pair? (cuda-active-fns)))
       (format "scm2cpp::cu::wrote_host(~a)" code)]
      [(not (and cuda-resync cuda-sync-active (not in-cuda-kernel) (pair? e) (not (eq? e (car cuda-resync)))
                 (runs-device?)))
       code]
      [(void?) (format "(~a, ~a())" code (cadr cuda-resync))]
      [else (format "scm2cpp::cu::then(~a, ~a)" code (cadr cuda-resync))]))
  ;; Is E the vector in a box that no name leads to, one that a promise or a
  ;; function gives?  No bracket of its statement names it, so the host asks
  ;; for it where it stands -- unless it is CUDA-HANDED, the argument about to
  ;; be written of a function that runs on the device: that has it by a name.
  ;;[ja] 名前からたどれない箱(promise や関数の値)のベクタか。文の前後の同期では名指しできないので、その場で
  ;;[ja] ホストへ戻す。デバイスに届く関数の引数なら、渡した先が面倒を見る。
  (define cuda-handed #f)
  (define (cuda-unnamed? e)
    (define (root e)
      (match e
        [`(,(or 'scm2cpp-unbox 'scm2cpp-keep 'vector-ref 'hash-ref 'car 'cdr 'list-ref 'memo-call) ,x ,_ ...) (root x)]
        [_ e]))
    (match e
      [(== cuda-handed eq?) (set! cuda-handed #f) #f]	; (only there, should a macro have put it elsewhere as well)
      [`(scm2cpp-unbox ,b)
       (and (cuda-mode?) (not in-cuda-kernel) (pair? (root b)) (pair? (cuda-active-fns)) (container-type? (expr->type e)))]
      [_ #f]))
  (define (cuda-on-host code)
    (c-includes-add "\"scm2cpp-cuda.hpp\"")
    (format "scm2cpp::cu::on_host(~a)" code))
  ;; The definition D of a top-level variable: it stands between
  ;; functions, where a call can only be another variable's value.  One
  ;; that runs something on the device brings the top-level arrays back at
  ;; its end, for whoever comes next: another definition, a main that
  ;; stays on the host, a caller in C.
  ;;[ja] 大域変数の定義。関数の外なので、同期の呼び出しは別の変数の初期値として書く。デバイスを使った定義は、
  ;;[ja] 終わりに大域の配列をホストへ戻す(次の定義、デバイスを使わない main、C からの呼び出しのため)。
  (define (cuda-definition d thunk)
    (define (before-main calls)
      (cond
        [(string=? calls "") ""]
        [else (set! cuda-kernel-count (+ cuda-kernel-count 1))
              (format "const bool scm2cpp_sync~a = ~a();~n" cuda-kernel-count
                      (cuda-function "[]" (str-a calls "return true;\n")))]))
    (cond
      [(and (cuda-mode?) (pair? (cuda-active-fns)))
       (let* ([X (cadr d)] [E (caddr d)]
              [dev? (cuda-contains-device? E)]
              [part (cuda-host-part E)]
              [used (cuda-arrays-in part)]
              [written (cuda-written-in part)]
              [wrote (cuda-calls "wrote_host" written)])
         (set! cuda-sync-active dev?)
         (set! cuda-resync (and dev? (cuda-resync-of d used written "[]")))
         (let ([code (thunk)])
           (set! cuda-sync-active #f)
           (set! cuda-resync #f)
           (str-a (if dev? (before-main wrote) "")
                  code
                  (before-main
                   (str-a wrote
                          (if (cuda-new-array? X E) (cuda-calls "fresh" (list X)) "")
                          (if dev? (str-j (map (lambda (g) (format "scm2cpp::cu::need_host(~a);~n" g)) (capi-arrays)) "") ""))))))]
      [else (thunk)]))
  ;; The declaration of V: unless it is a reference to an array that is
  ;; there, it makes one, which may sit where a dead one's mirror is.
  (define (cuda-declared v decl)
    (cond
      [(and (cuda-new-array? v)
            (not (regexp-match? (regexp (string-append "& " (regexp-quote (cname v)) " =")) decl)))
       (format "~a; ~a" decl (cuda-runtime-call "fresh" v))]
      [else decl]))
  ;; Does the host evaluate E, whichever arrays are on the device, with nothing before it?
  (define (cuda-idle? e)
    (or (not (and (cuda-mode?) cuda-sync-active (not in-cuda-kernel)))
	(not (or (cuda-contains-device? e) (pair? (cuda-given-boxes e)) (pair? (cuda-arrays-in (cuda-host-part e)))))))
  ;; The test, the steps and the result of a loop run on the host after
  ;; its body E, written by THUNK, which may have left their arrays on the
  ;; device.
  (define (cuda-loop-end bindings pred E thunk)
    (cond
      [(and (cuda-mode?) cuda-sync-active (not in-cuda-kernel) (ormap cuda-contains-device? E))
       (define part (cuda-host-part `(begin ,@(append-map cddr bindings) ,@pred)))
       (define-values (used written) (values (cuda-arrays-in part) (cuda-written-in part)))
       (str-a (with-code-after (append used written code-after) thunk) (cuda-calls "need_host" used) (cuda-calls "wrote_host" written))]
      [else (thunk)]))

  ;;;; The Thrust back end does not annotate the loop but replaces it. Two
  ;;;; shapes are recognised, both written as an accumulator over a vector:
  ;;;; a running sum written back elementwise is a scan, and one that is not
  ;;;; written back is a reduction.
  ;;[ja] 環境変数 SCM2CPP_PARALLEL が thrust に設定されているかを返す。
  (define (thrust-mode?) (parallel-mode? "thrust"))
  ;; Is the vector X one that a let made and that is used there only element
  ;; by element?  That is a device vector (thrust), a plain array (gpu); what
  ;; is handed whole to something is what the functions take.
  ;;[ja] let が作り、その中で要素ごとに読み書きするだけのベクタか。-P thrust では device_vector、-P gpu では素の配列になる。
  (define device-vars (make-hasheq))
  (define (device-var? x) (hash-ref device-vars x #f))
  ;; A box-fold nest as a table built once and read (-I,
  ;; integral-image.scm), or #f: the loop is then written as it is.
  ;;[ja] 文 expr が -I の対象の箱畳み込み入れ子なら、表を使う C++ を返す(integral-image.scm)。
  ;;[ja] そうでなければ #f を返し、通常の for ループ出力に任せる。
  (define (boxsum-nest expr)
    (let ([code (integ-boxsum-nest expr cname cexp orgn changes?)])
      (when code (c-includes-adds (list "<vector>" "\"scm2cpp.hpp\"")))
      code))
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
	    (ends-there? n i (list acc '%vec) v sv)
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
	    (ends-there? n i (list acc) v)
	    (list v acc n))]
      [_ #f]))
  ;; The VECTORS are variables, and the end N is the same at every round: it
  ;; reads neither the index I, nor the vectors, nor what the loop has WRITTEN,
  ;; and calls no function (the text has it several times).
  ;;[ja] 配列が変数で、終わりの N がどの周回でも同じか(添字、累計、配列の中身を読まず、関数も呼ばない)。
  (define (ends-there? n i written . vectors)
    (match-define (cons effects seen-by?) (force step-effects))
    (and (andmap symbol? vectors) (not (sexp-has? n (cons i vectors)))
	 (null? (effects n)) (not (seen-by? n written))))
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
  ;;[ja] 型推論の呼び口。大域の型環境、全体の返り値型、未知型の一覧、
  ;;[ja] α 変換済みの式、α 変換と自由変数の逆写像をまとめて受け取る。
  (define-values (env-type-global gloal-ret-type unknown-type-list expr-alpha env-alpha-inv env-free-inv)   (infer-type-from-org-expr expr-org ))
  ;;[ja] 局所の型環境。関数に入るたびに大域環境から派生させる。
  (define env-type-local env-type-global)

  ;;[ja] α 変換後の変数名 v を、原始プログラムでの元の名前に戻す。
  (define (orgn v) (env2-rename v env-alpha-inv env-free-inv))
  ;;[ja] 変数 v の元の名前を C++ の識別子として使える文字列にする。
  (define (cname v) (hash-ref spelled-anew v (lambda () (schlep-symbol-str (orgn v)))))
  ;; A variable of a let or a loop spelled like one that the first values of
  ;; its group read goes by another name, x_2: they mean the variable
  ;; outside, but a name in C++ is its own variable's from the declaration on.
  ;;   (let ((x (* 2.0 x)) (v (make-vector n x))) ..)
  ;;[ja] 初期値が読む外側の変数と同じ綴りの変数は、x_2 のような別の名前で出す。C++ では
  ;;[ja] 宣言した時点から、その名前は新しい変数を指すため。
  (define spelled-anew (make-hasheq))
  (define (names-off-inits! bindings)
    (for ([b bindings] #:when (mentions-cname? (map cadr bindings) (list (cname (car b)))))
      (spell-anew! (car b))))
  (define (spell-anew! v)
    (define base (cname v))
    (define name (unused-name (format "~a_2" base) base 3))
    (hash-set! spelled-anew v name)
    (set! spelled-here (cons name spelled-here)))
  (define (unused-name name [base name] [k 2]) ; NAME, or BASE_k .. if there is one of that name
    (if (or (hash-ref names-in-program name #f) (member name spelled-here) (member name structs-around)) (unused-name (format "~a_~a" base k) base (+ k 1)) name))
  (define spelled-here '())		; the new names in the top-level form being written
  ;; The structs whose bodies are being written.  One within another has a name of its own: where a block has a
  ;; second i_fn and a second y, nvcc writes the y of the i_fn around it as ::i_fn::y, which there is none of.
  ;;[ja] いま中身を書いている構造体の名前。入れ子の構造体には別の名前を付ける。同じブロックに 2 つ目の i_fn と 2 つ目の y があると、
  ;;[ja] nvcc は外側の i_fn の y を ::i_fn::y と書き換え、そんなものは無いという誤りになる。
  (define structs-around '())
  (define assigned-somewhere (assigned-names expr-alpha)) ; the variables that a set! of the program gives a value
  (define names-in-program
    (let ([h (make-hash)])
      (let see ([e expr-alpha])
	(cond [(pair? e) (see (car e)) (see (cdr e))] [(symbol? e) (hash-set! h (schlep-symbol-str (orgn e)) #t)]))
      h))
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
  
  ;; The template parameter for the type variable V: Unknown_type1Type,
  ;; Unknown_type2Type, .. for a type that inference left open, as counted in
  ;; each top-level form (cdefs), so that the C++ of a function does not depend
  ;; on what stands around it; a type with a variable's name goes by that name,
  ;; with a number where two variables would have one name.
  ;;[ja] 型変数 v に対応するテンプレート仮引数名。推論で決まらなかった型には、トップレベルの形ごとに 1 から番号を
  ;;[ja] 付ける。ほかの関数が変わっても、その関数の C++ は変わらない。変数の名前を持つ型はその名前にし、同じ名前が
  ;;[ja] 重なるときだけ番号を付ける。
  (define tvar-name-table (make-hasheq))
  (define tvar-names '())		; those given in this form, in order
  (define (tvar-name v)
    (hash-ref! tvar-name-table v
      (lambda ()
	(define spell
	  (if (regexp-match? #rx"^Unknown-Type" (symbol->string v))
	      (lambda (n) (format "Unknown_type~aType" n))
	      (let ([base (var-name-to-template-type-name (cname v))])
		(lambda (n) (if (= n 1) base (format "~a~a" base n))))))
	(let loop ([n 1])
	  (define name (spell n))
	  (cond [(member name tvar-names) (loop (+ n 1))]
		[else (set! tvar-names (append tvar-names (list name))) name])))))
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
  ;; has the type T a part that inference left open?
  ;;[ja] 型 T の中に、推論で決まらなかった型が残っているか。
  (define (open-type? t) (ormap (lambda (x) (unknown-type? x unknown-type-list)) (flatten (list t))))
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
	(let ([tv (findf type-variable? E)])
	  (if (and tv (ormap open-type? E))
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
      ;; (lambda () (make-vector n T)) -- or a type still open, which is a
      ;; template parameter; ctype knows neither.
      ;;
      ;; Container parameters are references or views, as every emitted
      ;; function takes its containers: with the bare type a wrapper
      ;; would copy the array and lose the writes.
      (cppfunction-type params ret)
      ]
     [`(make-vector ,(? number? N) ,V) 
      (c-includes-add "<array>" )
      (format "std::array<~a,~a>" (cpptype-elem V) N  )]
     [`(make-vector ,N ,V) 
      (c-includes-add "<vector>" )
      (vector-of (cpptype-elem V))]
     [`(make-list ,_ ,V)
      (c-includes-add "\"scm2cpp.hpp\"")
      (format "scm2cpp::list<~a>" (cpptype V))]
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
      (let ([ts (map cpptype params)])	; vectors whose lengths have two names are of one type there
	(if (list-all-equal? ts)
	    (begin
	      (c-includes-add "\"scm2cpp.hpp\"")
	      (format "scm2cpp::list< ~a >" (car ts)))
	    (begin
	      (c-includes-add "<boost/fusion/include/list.hpp>")
	      (format "boost::fusion::list< ~a >" (string-join ts ",")))))
      ]
     ;; An unrecognised compound type whose head is an unknown type is treated
     ;; as a template parameter. Unknown types made on another path are not in
     ;; unknown-type-list, so match on the name.
     [(list (? (lambda (x)
		 (and (symbol? x)
		      (or (memq x unknown-type-list)
			  (regexp-match? #px"^Unknown-Type" (symbol->string x))))) U) _ ...)
      (tvar-name U)]
     [`(cons ,_ ,_)
      (error 'scm2cpp "no type in C++ for a pair of two values, or for a list that a function makes longer each time it calls itself~a"
	     (let ([X (form-name)]) (if X (format " (in ~a)" X) "")))]
     [_ 
      ;; (let*-values
      ;; 	  (
      ;; 	   ;; [(expr-alpha-loc env-alpha-loc env-free-loc) (alpha-conv expr-local)]
      ;; 	   [(type1 ret1 unk1) (derive-type t env-type-local)])
	(ctype t ) ]
     ) ]))

  ;;[ja] 「式 e の型」を C++ 型文字列で。expr->type は非シンボルに対して
  ;;[ja] 関係的な quick-derive を走らせ得るので純粋な表引きではない点に注意。
  (define (sexp->cpptype e [t-ret NoType])
    (let ([t (if (eq? t-ret NoType)
		 (expr->type e) t-ret)])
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
  (define (own-container? t) (and (container-type? t) (not (binding-type? (car t))))) ; ... that is no binding's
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
      [`((make-promise ,_) (make-vector ,_ ,T)) (cpptype-elem T)]
      [`(,_ (make-vector ,_ ,(? settled-elem-type? T))) (cpptype-elem T)]
      [_ (sexp->cpptype-elem V)]))
  (define (settled-elem-type? T)		; has C++ a name for T, all of it?
    (match T
      [(or `(make-vector ,_ ,T2) `(scm2cpp-box ,T2)) (settled-elem-type? T2)]
      [(or `(list ,Ts ..1) `(hash ,@Ts) `(lambda (,Ts ...) ,(app settled-elem-type? #t))) (andmap settled-elem-type? Ts)]
      [_ (and (assoc T ctype-alist) #t)]))
  ;; A fill value that is itself a make-vector, written at element type T
  ;; (nested tables: the inner literal 0 would make each row int).
  ;;[ja] 要素の型 T で書く make-vector の埋め草。入れ子の表では、内側のリテラルの 0 が行を整数の配列にしてしまう。
  (define (cexp-typed V T [kept? #t])	; KEPT?: in a place of the type T, not only handed over, which a view does
    (goes-to! V T)
    (match (list V T)
      [`(,_ ,(? list-element)) (clist V (list-element T))]
      [`((cons ,A ,D) ,(? stream-element)) (cstream A D (stream-element T))]
      ;; a tuple: C++ converts one it keeps, a parameter wants the very type
      [`((list ,Es ..1) (list ,Ts ..1))
       #:when (= (length Es) (length Ts))
       (c-includes-add "<boost/fusion/include/list.hpp>")
       (format "~a(~a)" (if kept? "boost::fusion::make_list" (cpptype T))
	       (str-j (map (lambda (e t) (if (function-by-name? e t) (cexp-of-type e t) (cexp-typed e t))) Es Ts) ","))]
      [`(,(? symbol?) ,(? tuple?))
       #:when (not (or kept? (equal? (cpptype (vtype V)) (cpptype T))))
       (format "~a(~a)" (cpptype T) (cexp V))]
      [`((make-vector ,(? number? N) ,V2) (make-vector ,n ,(? settled-elem-type? T2)))
       #:when (or (number? n) (not kept?))
       (c-includes-adds (list "<array>" "\"scm2cpp.hpp\""))
       (format "scm2cpp::filled_array<~a,~a>(~a)" (cpptype-elem T2) N (cexp-typed V2 T2))]
      [`((make-vector ,N ,V2) (make-vector ,_ ,(? settled-elem-type? T2)))
       (c-includes-add "<vector>")
       (format "~a(~a,~a)" (vector-of (cpptype-elem T2)) (cexp N) (cexp-typed V2 T2))]
      [`((vector) (make-vector ,n ,(? settled-elem-type?)))
       (c-includes-add (if (number? n) "<array>" "<vector>"))
       (format (if (number? n) "~a{}" "~a()") (cpptype T))]
      [`((vector ,Es ..1) (make-vector ,n ,(? settled-elem-type? T2)))
       #:when (elements-by-type? V T)
       (c-includes-adds (list "<boost/array.hpp>" "\"scm2cpp.hpp\""))
       (format (if (or (number? n) (not kept?)) "~a" (format "scm2cpp::held_as<~a>(~~a)" (cpptype T)))
	       (format "scm2cpp::make_array~a(~a)" (match T2 [`(,(or 'lambda 'scm2cpp-box) ,_ ...) (format "<~a>" (cpptype T2))] [_ ""])
		       (str-j (map (lambda (e) (cexp-of-type e T2)) Es) ",")))]
      [`(,(? (lambda (v) (not (or (and (symbol? v) (view-name? v) (eq? (one-length (list v)) 'open)) (retyped-arms? v T kept?))))) (make-vector ,(? (lambda (n) (not (number? n))) n) ,(? settled-elem-type?)))
       #:when (and kept?
		   (match (expr->type V)
		     [`(make-vector ,(? number?) ,_) #t]
		     [`(make-vector ,(? symbol? m) ,_) #:when (not (eq? m 'unsized)) #f]
		     [_ (eq? n 'unsized)]))
       (c-includes-add "\"scm2cpp.hpp\"")
       (format "scm2cpp::held_as<~a>(~a)" (cpptype T) (match V [`(vector ,_ ,_ ...) (cliteral V (holds-doubles? T))] [_ (cowned V)]))]
      [`((vector ,_ ,_ ...) ,(? holds-doubles?)) (cliteral V #t)]
      [`((scm2cpp-box ,(? made-length)) (scm2cpp-box (make-vector ,_ ,T2)))
       (format "scm2cpp::make_box (~a)" (cexp-typed (cadr V) `(make-vector ,(made-length (cadr V)) ,T2)))]
      [`((scm2cpp-box ,E) (scm2cpp-box ,T2))
       #:when (or (list-type? T2) (retyped-arms? E T2))
       (format "scm2cpp::make_box (~a)" (cexp-of-type E T2))]
      [(list (? function-object?) _) (cfunction V T)]
      [(list _ _) #:when (mapped-to-reals? V T) (format "~a(~a)" (cpptype T) (cresult V T))]
      [`((,(or 'if 'cond 'begin) ,_ ...) ,_)
       #:when (or (retyped-arms? V T kept?) (tuple? T))
       (carm V T)]
      [_ (or (cnew-table V T) (cowned V))]))
  ;; ... where C++ takes the type from the expression, and converts nothing:
  ;; an argument of a template
  (define (cexp-of-type V T)
    (cond [(function-object? V) (cfunction V #f T)]
	  [(function-by-name? V T) (format "~a(~a)" (cpptype T) (cexp V))]
	  [else (cexp-typed V T (not (tuple? T)))]))
  ;; ... an arm of ?:, whatever is in it; a box of a vector of constant length
  ;; is none of one whose length is open, though a box of that takes it
  (define (carm e t)
    (match* ((as-ifs e) t)
      [(`(if ,c ,a ,b) _) (format "( ( ~a ) ? (~a) : (~a) )" (cexp c) (carm a t) (carm b t))]
      [(`(begin ,x) _) (carm x t)]
      [(`(begin ,ss ... ,x) _) (format "([&]{ ~a; return ~a; }())" (cexp-statements ss) (carm x t))]
      [(`(scm2cpp-box ,x) `(scm2cpp-box ,(and t2 `(make-vector ,n ,_))))
       #:when (and (not (number? n)) (ormap made-length (vector-arms x)))
       (format "scm2cpp::make_box (~a)" (carm x t2))]
      [(_ _) (cexp-of-type e t)]))
  ;; ... for which a function of the program's is a pointer, and a function
  ;; object of its own struct: E, of the type T, is one, or one of several
  (define (function-by-name? e t)
    (match* ((as-ifs e) t)
      [((? function-object?) `(lambda ,_ ...)) #t]
      [((? symbol? f) `(lambda ,_ ...)) (and (hash-ref top-function-forms f #f) (settled-elem-type? t))]
      [(`(if ,_ ,a ,b) `(lambda ,_ ...)) (and (function-by-name? a t) (function-by-name? b t))]
      [(`(begin ,x) _) (function-by-name? x t)]
      [(_ _) #f]))
  ;; Are the elements of the literal E, for a place of the type T, to be written
  ;; at the type they have there: vectors of several constant lengths, each a
  ;; std::vector; lists; vectors in boxes, and functions that give vectors, one of
  ;; which is of another type by itself; rows with such in them?
  ;;[ja] 型 T の場所へ入るリテラル E の要素を、そこでの型で書くか。長さの違うベクタ、リスト、型の違うものが
  ;;[ja] 混じる箱や関数と、それらを含む行(何段でも)。
  (define (elements-by-type? e t)
    (match* (e t)
      [(`(vector ,es ..1) `(make-vector ,_ ,(and t2 `(,kind ,n ,_ ...))))
       (case kind
	 [(list) #t]
	 [(make-vector) (or (not (number? n)) (ormap (lambda (e) (or (mapped-to-reals? e t2) (elements-by-type? e t2))) es))]
	 [(lambda scm2cpp-box)
	  (ormap (lambda (e) (or (retyped-arms? e t2) (elements-by-type? e t2) (not (equal? (cpptype (expr->type e)) (cpptype t2))))) es)]
	 [else #f])]
      [(`(scm2cpp-box ,e) `(scm2cpp-box ,t)) (elements-by-type? e t)]
      [(_ _) #f]))
  (define (in-box? x) (and (pair? x) (eq? (car x) 'scm2cpp-box)))	; a type or an expression
  (define (made-length e) (match e [`(make-vector ,N ,_) N] [`(vector ,es ...) (length es)] [_ #f])) ; of the vector that E makes
  (define (makes-vector? e) (match e [`(scm2cpp-box ,x) (makes-vector? x)] [_ (and (made-length e) #t)])) ; ... in a box or not
  ;; Has E, a choice, arms that C++ takes for no vectors of one type, or
  ;; not of the type T: (if c (make-vector n 0) v), v a vector of reals?
  ;; Names, all of them, are of one type as long as E is only referred to; KEPT?
  ;; says that the place has a vector of its own.
  (define (retyped-arms? e t [kept? #f])	; ... in a box or not
    (define (real? t) (match t [`(scm2cpp-box ,t) (real? t)] [_ (holds-doubles? t)]))
    (match* (e t)
      [(`(scm2cpp-box ,e) `(scm2cpp-box ,t)) (retyped-arms? e t kept?)]
      [(`(,(or 'if 'cond 'begin) ,_ ...) _)
       (define arms (vector-arms e))
       (and (or kept? (ormap makes-vector? arms)
		(and (vector-type? (match t [`(scm2cpp-box ,t) t] [_ t])) (not (andmap names-vector? arms))))
	    (or (pair? (cdr (remove-duplicates (map (lambda (a) (cpptype (expr->type a))) arms))))
		(ormap (lambda (a) (or (elements-by-type? a t) (and (in-box? a) (retyped-arms? a t)))) arms) ; (a choice in a box)
		(and (real? t) (ormap (lambda (a) (and (makes-vector? a) (not (real? (expr->type a))))) arms))))]
      [(_ _) #f]))
  (define (elem-type-of X)
    (match (expr->type X) [`(make-vector ,_ ,T) T] [_ #f]))
  ;; The element type of an unnamed (make-vector N V), as C++ writes it.
  ;; Of arithmetic the quick derivation says only that it is a number.
  ;;[ja] 名前の付かない (make-vector N V) の要素型。計算式の型は手早い導出では「数」としか分からない。
  (define (fill-cpptype-elem V)
    (define (settled t v)
      (match (list t v)
        [`((make-vector ,n ,t1) (make-vector ,_ ,v1)) (list 'make-vector n (settled t1 v1))]
        [_ (if (eq? t Number) (case (number-kind v) [(double) Double] [(int) Int] [else Number]) t)]))
    (if (symbol? V)
        (sexp->cpptype-elem V)
        (let ([t (expr->type V)])
          (cond [(not (memq Number (flatten t))) (sexp->cpptype-elem V)]
                [(eq? (settled t V) Number) (format "decltype(~a)" (cexp V))]
                [else (cpptype-elem (settled t V))]))))
  ;; Same computation as sarg->cpptype, but also reports whether the type is
  ;; a container, both read off the one expr->type call. expr->type re-runs
  ;; relational inference against whatever constraint state is current, so a
  ;; second, separate call for the same variable is not guaranteed to see
  ;; the same type as the first -- it is not a pure lookup.
  ;;[ja] sarg->cpptype と同じ計算に加え、その型がコンテナかどうかも
  ;;[ja] 2 値目で返す。binding 宣言の型なら記号 binding を返し、参照渡し
  ;;[ja] ではあるが span への書き換え対象からは外す。expr->type は純粋な
  ;;[ja] 表引きではないので、1 回の呼び出しから両方を読み取る。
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
  ;; Those of VARS, the parameters svars->cargs has just declared, that are
  ;; views of the caller's vector.
  (define (declared-views vars)
    (for/list ([v vars] [i last-cargs-info] #:when (view-text? (cadr i))) v))
  ;; ... and those that are const
  (define (declared-const vars)
    (for/list ([v vars] [i last-cargs-info] #:when (regexp-match? #rx"^(const |scm2cpp::cspan<|scm2cpp::ref<const )" (cadr i))) v))
  ;; The C++ type of a function-valued variable, with each container
  ;; parameter's constness taken from what the function actually writes.
  ;; Falls back to the plain rendering when the summary has no entry.
  ;;[ja] 関数値を持つ変数 v の std::function 型文字列を返す。コンテナ引数
  ;;[ja] の const は mutation-summary に従って付ける。v の型が lambda 型
  ;;[ja] でなければ #f を返し、呼び出し側は通常の型に落とす。
  (define (funtype-cpp v)
    (let ([ft (vtype v)])
      (and (pair? ft) (eq? (car ft) 'lambda)
	   (cppfunction-type (cadr ft) (last ft) (reads-only v)))))
  ;; The parameters that F, a function of the program or a loop that is a
  ;; function object, writes; #f of another function value.
  ;;[ja] 関数(またはループの関数オブジェクト)F が書き込む引数の番号。それ以外の関数値なら #f。
  (define (written-by f) (or (hash-ref mutation-summary f #f) (hash-ref loop-writes f #f)))
  (define (reads-only f)			; ... is the Ith one that it does not write?
    (define idxs (written-by f))
    (lambda (i) (and idxs (not (memq i idxs)))))
  ;; Is P, a parameter of a function object with the body E, a reference that is not
  ;; const?  (The vectors, lists and tables it only reads may be somebody's const
  ;; ones, or made for the call.)
  (define (taken-to-write? p E)
    (or (match (vtype p) [(or (? vector-type?) (list* (or 'list 'hash) _)) #f] [_ #t]) (writes? `(begin ,@E) p)))
  ;; A function value's type: from the types of its parameters, which are
  ;; declared as a function's own are, and RET.  READ-ONLY? says of the
  ;; I-th that the function never writes it.
  ;;[ja] 関数値の型。コンテナの引数は関数の仮引数と同じ形(実行時長のベクタはビュー、ほかは参照)で書く。
  (define (cppfunction-type params ret [read-only? (lambda (i) #f)])
    (format "std::function< ~a ( ~a ) >"
	    (cpptype ret)
	    (string-join
	     (for/list ([p params] [i (in-naturals)])
	       (let ([t (cpptype p)])
		 (cond [(not (container-type? p)) t]
		       [(and (vector-type? p) (vector-of-match t)) (view-type t (read-only? i))]
		       [else (format "~a~a &" (if (read-only? i) "const " "") t)])))
	     ",")))
  ;;[ja] 仮引数リスト → C++ 引数宣言文字列。コンテナ型は常に参照渡し
  ;;[ja] (Scheme の vector は共有可変なので、値渡しでは書き込みが
  ;;[ja] 呼び出し元に見えなくなる)。mutated に載らない引数は const。
  ;; One that is ASSIGNED, given another vector by set!, is no view, and one
  ;; that is the loop's or function's OWN variable besides no reference.
  (define (svars->cargs vars ref-flag [mutated #f] [assigned '()] [own '()])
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
			[(and sp r mutated (not (memq orig mutated)) (not (memq orig assigned)))
			 (c-includes-add "\"scm2cpp.hpp\"")
			 (format "scm2cpp::cspan<~a>" (cadr sp))]
			[(and sp (or ref-flag r) (not (memq orig assigned)))
			 (c-includes-add "\"scm2cpp.hpp\"")
			 (format "scm2cpp::span<~a>" (cadr sp))]
			[else t])))
		   ctypes refs vars)]
	     ;; a reference that is only read
	     [const? (lambda (t r orig)
		       (and (not (view-text? t)) (not (memq orig own))
			    (or r (and ref-flag (funtype-cpp orig))) mutated (not (memq orig mutated))))])
	(set! last-cargs-info
	      (map (lambda (v t r orig) (list v (if (const? t r orig) (string-append "const " t) t) r)) cvars decl-types refs vars))
	(string-join
	 (map (lambda (t v r orig)
		(cond
		 [(hash-ref function-objects orig #f) => (lambda (type) (format " ~a ~a~a " type (if ref-flag "& " "") v))]
		 [(view-text? t) (format " ~a ~a " t v)]
		 [(memq orig own) (format " ~a  ~a " t v)]
		 [(const? t r orig) (format " const ~a & ~a " t v)]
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
  (define (svars->cdefs vars ref-flag [mutated #f] [assigned '()]) ;return str : int a; float b; ...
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
		       [(hash-ref function-objects v #f) => (lambda (type) (format "~a ~a~a;~n" type (if ref-flag "& " "") (cname v)))]
		       [(and sp r mutated (not (memq v mutated)) (not (memq v assigned)))
			(format "scm2cpp::cspan<~a> ~a;~n" (cadr sp) (cname v))]
		       [(and sp (or ref-flag r) (not (memq v assigned)))
			(format "scm2cpp::span<~a> ~a;~n" (cadr sp) (cname v))]
		       [(and (or r (and ref-flag (funtype-cpp v))) mutated (not (memq v mutated)))
			(format "const ~a & ~a;~n" t (cname v))]
		       [(or ref-flag r) (format "~a & ~a;~n" t (cname v))]
		       [else (format "~a  ~a;~n" t (cname v))]))))
		vars)))
  ;;[ja] 変数列 vars からコンストラクタのメンバ初期化子リスト
  ;;[ja] :a(a),b(b) の文字列を作る。空なら空文字列。self はオブジェクト自身の名前。
  (define (svars->cinit vars [self #f])	; SELF: the name of the object itself
    (if (null? vars)
	""
	(string-append ":" (string-join (map (lambda (v) (format "~a(~a) " (cname v) (if (eq? v self) "*this" (cname v)))) vars) ","))))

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
    (let ([names (map tvar-name vars)])
      (filter (lambda (n) (and (member n names)
			       (regexp-match? (pregexp (string-append "\\b" (regexp-quote n) "\\b")) signature-str)))
	      tvar-names)))
  ;;[ja] λ/named let → operator() を持つ struct。自由変数はメンバとして
  ;;[ja] 捕獲(参照 or 値は free-ref-flag)。再帰用に自分自身も参照で持つ。
  ;;[ja] 返り値型は前段推論の結果を使い、無ければここで導出。
  (define lambda-types (make-hasheq))	; a lambda expression -> the type of the name alpha-conversion gave it
  ;; A let or a do in the middle of an expression, the value of which goes to a
  ;; place of the type T, makes a vector or a list of that type:
  ;;   (let ((l (let ((k (f n))) (list (make-vector k 0) v)))) ..), v of reals
  ;;[ja] 式の途中の let や do で作られ、型 T の場所へ入るベクタやリストは、はじめからその型で作る。
  (define (goes-to! e t)		; T, or what makes it of the type that E has by itself
    (match* (e t)
      [(`(scm2cpp-box ,e) `(scm2cpp-box ,t)) (goes-to! e t)]
      [((or `(let ,(? list?) ,_ ...) `(do ,_ ...)) _)
       (define own (type-by-itself e))
       (define place (if (procedure? t) (and own (t own)) t))
       (when (and own (container-type? place) (settled-elem-type? place) (not (equal? (cpptype own) (cpptype place))))
	 (hash-set! lambda-types e `(lambda () ,place)))]
      [(_ _) (void)]))
  (define (type-by-itself e) (settled-type `(let () ,e) env-type-local)) ; #f where something in it is open
  ;; A lambda is an object of a struct of its own, and so is a function that a let
  ;; or a define in a body gives a name, one that nothing assigns.  What holds a
  ;; function is a std::function, and C++ makes one of such an object where it goes
  ;; to a place whose type is written.  Where C++ takes the type from the
  ;; expression, for an arm of ?: or an argument of a template, the text has it.
  ;;[ja] ラムダは、それ専用の構造体の値になる。let や本体の define が名前を付け、代入されない関数も同じ。関数を入れる場所は
  ;;[ja] std::function で、型が書いてある場所(宣言、仮引数、戻り値)では C++ が変換する。C++ が式から型を取る場所(?: の枝、
  ;;[ja] テンプレートの引数)では、std::function<..>(g) と書く。
  (define function-objects (make-hasheq)) ; those with a name -> the struct's
  ;; The struct of a lambda stands before the function, whose own structs are not
  ;; known there: what THUNK writes has std::functions in VARS.
  (define (where-no-objects vars thunk)
    (define types (for/list ([v vars]) (hash-ref function-objects v #f)))
    (for ([v vars]) (hash-remove! function-objects v))
    (let ([text (thunk)])
      (for ([v vars] [type types] #:when type) (hash-set! function-objects v type))
      text))
  (define (function-object? e) (if (symbol? e) (hash-ref function-objects e #f) (and (lambda-itself e) #t)))
  ;; The lambda that E is, without the name that alpha conversion gives one, L in
  ;; (let ((L F)) L), whose type F has from here on; #f where E is something else.
  (define (lambda-itself e)
    (match e
      [`(lambda ,_ ,_ ...) e]
      [`(let ((,l ,(and f `(lambda ,_ ,_ ...)))) ,(? symbol? l2)) #:when (eq? l l2) (hash-set! lambda-types f (vtype l)) f]
      [_ #f]))
  (define (names-object? v init) (and (not (memq v assigned-somewhere)) (lambda-itself init)))
  (define (cobject e) (if (symbol? e) (cname e) (cexp (lambda-itself e))))
  (define (cgiven e) (if (function-object? e) (cobject e) (cexp e))) ; for one who takes it whatever type it has
  ;; The function object E for a place of the type T, #f where C++ takes that from
  ;; E, which is a std::function of the type SPELLED then, or of its own.
  (define (cfunction e t [spelled #f])
    (define object (cobject e))
    (define (settled t) (and t (settled-elem-type? t) t))
    (if (or (match e [`(lambda ,_ ,_ ...) #t] [_ #f]) (settled t))
	object
	(format "~a(~a)" (cpptype (or (settled spelled) (match e [`(let ((,l ,_)) ,_) (vtype l)] [_ (vtype e)]))) object)))
  (define (stream-element t) (match t [`(scm2cpp-stream ,t) t] [_ #f])) ; #f where T is no stream's type
  (define (closed-type e)		; of what a let, a do or a cond in the middle of an expression gives
    (match (hash-ref lambda-types e #f) [`(lambda () ,t) t] [_ (or (type-by-itself e) (expr->type e))]))
  ;; E there: its statements in a closure called on the spot, which returns the value, of the type T
  (define (cclosure e t)
    (format "([&]() ~a~a)()" (if (spelled-type? t) (format "-> ~a " (cpptype t)) "")
	    (in-braces (closure-body (list e) t '() (hash-keys view-names) #:value? #f #:in 'block))))
  ;; The variables of the loops whose test, steps or result is being written:
  ;; what goes before the statement comes before they are declared, so that a
  ;; named let that has one of them is made where it is called, ON-SPOT?.
  ;;[ja] いま判定・歩み・結果を書いているループの変数。文の前に出すものからは、まだ宣言されていない。
  ;;[ja] それを使う名前付き let は、文の前では struct だけを作り、オブジェクトは呼ぶ場所で作る。
  (define not-declared-yet '())
  (define (with-not-declared-yet vs thunk)
    (let ([around not-declared-yet])
      (set! not-declared-yet vs)
      (let ([r (thunk)])
	(set! not-declared-yet around)
	r)))
  (define (in-loop-head vs thunk) (with-not-declared-yet (append vs not-declared-yet) thunk))
  ;; COPIES?: an object with a name that holds what it reads as one without does.
  (define (clambda expr lambda-name lambda-obj-name free-ref-flag #:on-spot? [on-spot? #f] #:copies? [copies? #f])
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
		      [(and (not copies?) (pair? known) (eq? (car known) 'lambda))
		       (let ([closed (append (drop-right known 1) (list Void))])
			 (values closed closed '()))]
		      ;; Hindley-Milner's answer when it settles the type
		      ;; of the body, whose parameters have the types the
		      ;; program gave them; the older deriver otherwise, whose
		      ;; rules are fewer and looser (a division of integers
		      ;; was one).
		      [(settled-type `(let () ,@(cddr expr)) env-type-local)
		       => (lambda (t)
			    ;; what it gives is of the type that the whole program gives it
			    (define ret (match (hash-ref lambda-types expr #f)
					  [`(lambda ,_ ,(? settled-elem-type? r)) #:when (not (eq? r Void)) r]
					  [_ t]))
			    (let ([lt `(lambda ,(map vtype (cadr expr)) ,ret)])
			      (values lt lt '())))]
		      [else (derive-type expr env-type-local)]))])
      (let* ((freevars (filter captured-name? (sexp-free-var expr ))) 
	     (lambda-ret-type (last lambda-type1)) 
	     ;; with nothing captured, "name()" would declare a function
	     ( cdef-lambda-obj (cond [(or (not lambda-obj-name) on-spot?) ""]
				     [(null? freevars) (cname lambda-obj-name)]
				     [else (format "~a(~a)" (cname lambda-obj-name) (svars->crefs freevars))]))
	     ;; A struct whose name equals the object's clashes with the member,
	     ;; which is not legal C++. lambda-obj-name is #f for anonymous ones.
	     ( c-lambda-name (let* ([n (cname lambda-name)]
				    [o (and lambda-obj-name (cname lambda-obj-name))]
				    [n (if (and o (string=? n o)) (unused-name (string-append n "_fn")) n)])
			       (when o (hash-set! function-objects lambda-obj-name n))
			       n))
	     ;; Which captures the body writes; the rest may be const.
	     ( written-frees (filter (lambda (v) (and (not (memq v const-params)) (writes? expr v))) freevars))
	     ( assigned (assigned-names expr))
	     ;; one that set! gives another vector, here or around, is held by
	     ;; reference: a view would go on with the old one
	     ;;[ja] set! で別のベクタになる変数は参照で持つ(ビューだと古い中身を指したままになる)
	     ( replaced (filter (lambda (v) (memq v assigned-somewhere)) freevars))
	     ( c-local-defs (svars->cdefs freevars free-ref-flag written-frees replaced))
	     ( c-local-init-args '())
	     ( c-init-args (svars->cargs freevars free-ref-flag written-frees replaced))
	     ( views-inside (declared-views freevars))
	     )
      (when 
       (and lambda-obj-name (not copies?))
       (begin
	 (set! c-local-init-args
	       (map (lambda (x)
		      (let ([tstr (sexp->cpptype x)])
			(cond
			  [(hash-ref function-objects x #f) => (lambda (type) (format "~a & ~a" type (cname x)))]
			  ;; Any other function is held by value.  Its
			  ;; type here says const for the vectors that it
			  ;; does not write, or a const argument will not
			  ;; go through; that may be another type than the
			  ;; variable's, which a reference does not take.
			  ;; A variable that set! gives another function
			  ;; is held itself, as a box is.
			  [(regexp-match? #px"^std::function" tstr)
			   (match (vtype x)
			     [`(lambda ,ps ,_ ... ,r) #:when (not (memq x replaced)) (format "~a ~a" (cppfunction-type ps r (reads-only x)) (cname x))]
			     [_ (format (if (memq x replaced) "~a & ~a" "~a ~a") tstr (cname x))])]
			  ;; A box is a handle: a copy shares the cell, and
			  ;; holding it by value lets the closure outlive
			  ;; the scope that made it.  A variable that set!
			  ;; gives another box is no handle but a variable.
			  [(regexp-match? #px"^scm2cpp::box<" tstr)
			   (format (if (memq x replaced) "~a & ~a" "~a ~a") tstr (cname x))]
			  ;; A dynamic array may be a parameter of the
			  ;; enclosing function, which is declared a span:
			  ;; a view takes that and a vector alike, where a
			  ;; reference to std::vector did not take the span.
			  ;;[ja] 動的配列は外側の関数の仮引数(span)かもしれないので、ビューで持つ。
			  [(and (vector-of-match tstr)
				(not (equal? tstr "scm2cpp::bool_vector"))
				(not (let ([t (vtype x)]) (and (pair? t) (binding-type? (car t)))))
				(not (memq x replaced)))
			   (c-includes-add "\"scm2cpp.hpp\"")
			   (format "scm2cpp::~a<~a> ~a" (if (memq x written-frees) "span" "cspan")
				   (cadr (vector-of-match tstr)) (cname x))]
			  ;; A container the body never writes may well
			  ;; arrive as somebody's const reference; a
			  ;; const-qualified member accepts either.
			  [(and (container-type? (vtype x))
				(not (memq x written-frees)))
			   (format "const ~a & ~a" tstr (cname x))]
			  [else (format "~a & ~a" tstr (cname x))])))
		    freevars))	      
	 (set! views-inside (for/list ([v freevars] [decl c-local-init-args] #:when (view-text? decl)) v))
	 (set! c-local-defs (apply str-a (map (lambda (decl) (format "~a;~n" decl)) c-local-init-args)))
	 (set! c-init-args  (str-j (for/list ([v freevars] [decl c-local-init-args] #:unless (and on-spot? (eq? v lambda-obj-name))) decl)
				   " , "))
	 ))
      (match
       expr
       [`(lambda ,params ,E ... ) 
	(define written (and (or free-ref-flag lambda-obj-name) (filter (lambda (p) (taken-to-write? p E)) params)))
	(define own (filter (lambda (p) (memq p assigned)) params))
	(define c-params (svars->cargs params #false written own own))
	(set! views-inside (append (declared-views params) views-inside))
	;; one that holds itself and nothing else: that constructor is its
	;; copy constructor, which takes no const one, as std::function wants
	(define copied (if (and (not on-spot?) (equal? freevars (list lambda-obj-name))) (format "~n ~a(const ~a &) = default;" c-lambda-name c-lambda-name) ""))
	(format "~n struct ~a { ~n ~a  ~a(~a)~a {}~a ~n ~a operator()(~a ) ~n { ~a } } ~a " 
		c-lambda-name
		;(svars->cdefs freevars free-ref-flag) 
		c-local-defs
		c-lambda-name c-init-args (svars->cinit freevars (and on-spot? lambda-obj-name)) copied
		;(sexp->cpptype lambda-ret-type)  
		(cpptype lambda-ret-type)  
		c-params
		(begin
		  (set! structs-around (cons c-lambda-name structs-around))
		  (begin0 (closure-body E lambda-ret-type params views-inside #:value? (not free-ref-flag))
			  (set! structs-around (cdr structs-around))))
		cdef-lambda-obj )
	]
       ))))

  ;; The forms ES of a closure's body, which gives a value of the type RET, as
  ;; statements.  VIEWS are the variables that are views in it.  WHAT it is: see closures-around.
  ;;[ja] クロージャの本体 ES を文として書く。RET は返す値の型、VIEWS は中でビューになる変数。WHAT はその種類(closures-around)。
  (define (closure-body es ret params views #:value? value? #:in [what 'object])
    (begin-inc-dev-lv
     (let ([was current-fn-ret] [sync cuda-sync-active] [resync cuda-resync] [after cuda-marked-after] [around closures-around])
       (set! current-fn-ret ret)
       (set! closures-around (cons (list* what 'lambda params es) around))
       ;; --cuda: a function that is a value may be called from any
       ;; statement, which cannot name the arrays it uses: its
       ;; statements have their own brackets.  One called on the
       ;; spot is part of the statement it stands in.
       (set! cuda-resync #f)
       (when value?
	 (set! cuda-marked-after #f)
	 (set! cuda-sync-active (and (cuda-mode?) (not in-cuda-kernel) (pair? (cuda-active-fns)))))
       (let ([body (with-views views
		     (lambda () (with-fn-declared params (lambda () (with-not-declared-yet '() (lambda () (function-statements es)))))))])
	 (set! current-fn-ret was)
	 (set! cuda-sync-active sync)
	 (set! cuda-resync resync)
	 (set! cuda-marked-after after)
	 (set! closures-around around)
	 body))))
  ;; The stream (cons A D) of elements of the type T; D gives the rest.  A
  ;; lambda there is C++'s own: what it reads is copied, but for a vector, list
  ;; or table, which it refers to as every closure does (one that it outlives
  ;; is in a box, closure-boxes.scm).  A functor in it refers to the copies.
  ;;[ja] 要素の型が T のストリーム (cons A D)。D は残りを返すもの。lambda は C++ のラムダ式で書き、読むものは写すが、
  ;;[ja] ベクタ・リスト・表はほかのクロージャと同じく参照で持つ(先に消えるものは closure-boxes.scm が箱に入れている)。
  (define (cstream a d t)
    (c-includes-adds (list "<functional>" "\"scm2cpp.hpp\""))
    (define (closure es)
      (define-values (views others) (partition view-name? (filter captured-name? (sexp-free-var `(lambda () ,@es)))))
      (define body (closure-body es `(scm2cpp-stream ,t) '() views #:value? #t #:in 'stream))
      (format "[~a]()~a { ~a }"
	      (str-j (cons "=" (for/list ([x others] #:when (container-type? (vtype x))) (str-a "&" (cname x)))) ",")
	      (if (or (regexp-match? #rx"struct " body) (ormap function-object? others)) " mutable" "")
	      body))
    (format "scm2cpp::make_stream(~a,~a)" (cexp-typed a t)
	    (match d
	      [`(lambda () ,es ...) (closure es)]
	      ;; as alpha conversion writes a lambda without a name
	      [`(let ((,l (lambda () ,es ...))) ,l2) #:when (eq? l l2) (closure es)]
	      [_ (cexp d)])))

  ;;[ja] cexp の補助で、局所的に α 変換して自由変数を求めてから訳す
  ;;[ja] 式の担当。値位置に残った let・do・cond と、値を持つ名前付き let は
  ;;[ja] その場で呼ぶ C++ のラムダ式の中の文に、lambda はヘッダか関数前置の
  ;;[ja] struct に、その他の名前付き let は自己参照する functor に、残りは
  ;;[ja] 関数適用として訳す。
  (define (cexp-with-local-analysis expr-local [t-ref NoType])
    ;; the function object called on the spot; with nothing to capture,
    ;; ( NAME()() * x ) would be read as a cast to a function type
    (define (functor-object name captures)
      (if (null? captures)
	  (str-a (cname name) "{}")
	  (str-a (cname name) "(" (str-j (map cname captures) ",") ")")))
    (let*-values
	([(expr-alpha-loc env-alpha-loc env-free-loc) (alpha-conv expr-local)]
	 ;[(type1 ret1 unk1) (derive-type expr-local env-type-local)]
	 )
      (let* ((alpha1env  (envinvert env-alpha-loc)) 
	    (free1env (envinvert env-free-loc))
	    (vars1 (map car alpha1env))
	    (freevars1 (filter captured-name? (map car free1env))))
	(match 
	 expr-local
	 ;; A lambda: an object of a struct that stands before the function, which is a
	 ;; template where a type in it is open: so is the struct, of the open types
	 ;; that it names.
	 [`(lambda ,_ ,_ ...)
	  (define struct-name (gensym 'lambda))
	  (define captures (filter captured-name? (sexp-free-var expr-local)))
	  (define text (where-no-objects captures (lambda () (clambda expr-local struct-name #false #false))))
	  (define open-types (if (null? current-template-vars) '() (types->ctemplatedef-used-names current-template-types text)))
	  (if (null? current-template-vars)
	      (hout-semi text)
	      (add-pre-cfun-semi (str-a (types->ctemplatedef-names open-types) text)))
	  (str-a (cname struct-name) (if (null? open-types) "" (format "< ~a >" (str-j open-types ",")))
		 (if (null? captures) "{}" (str-a "(" (str-j (map cname captures) ",") ")")))]
	 [(? lambda-itself) (cfunction expr-local #f)]
	 ;; What takes statements, in the middle of an expression: they are in a
	 ;; closure called on the spot, and the value is what it returns.
	 ;;[ja] 式の途中にある、文の要るもの。文をその場で呼ぶクロージャに入れ、値をそこから返す。
	 [(or `(do ,(? list?) ,(? pair?) ,_ ...) `(let ,(? list?) ,_ ...) `(cond ,_ ...)) (cclosure expr-local (closed-type expr-local))]
	 [`(let ,(? symbol?) ,_ ,_ ...) #:when (closed-loop-type expr-local) (cclosure expr-local (closed-loop-type expr-local))]
	 [`(let ,(? symbol? v) (,V ...) ,E ... )  ;;named let
	  (set! env-alpha-inv (alist-cons-update v v env-alpha-inv))
	  (let ((lambda-name (gensym v ))
		(lambda-obj-name  v )
		;;(varnexts (map (lambda (e) `(set! ,(car e) ,(caddr e)   )) V))
		)
	    (define written (for/list ([b V] [i (in-naturals)] #:when (taken-to-write? (car b) E)) i))
	    (hash-set! loop-writes v written)
	    (hash-set! loop-scopes v (cons (map car V) E))
	    (define as-lambda (cons 'lambda (cons (map car V) E)))
	    (define captures (filter captured-name? (sexp-free-var as-lambda)))
	    (define on-spot? (ormap (lambda (x) (memq x not-declared-yet)) captures))
	    (add-pre-cexp-semi (clambda as-lambda lambda-name lambda-obj-name #true #:on-spot? on-spot?))
	    ;; the function object is declared in this block: a let of its name gets its own
	    (unless on-spot? (set! fn-declared (cons (cname v) fn-declared)))
	    (define params (match (vtype v) [`(lambda ,ps ,_) #:when (= (length ps) (length V)) ps] [_ (map (lambda (_) #f) V)]))
	    (str-a (if on-spot? (functor-object lambda-name (remq v captures)) (cname lambda-obj-name))
		   "(" (str-j (for/list ([b V] [p params] [i (in-naturals)]) (cexp-arg (kept-for (car b) (cadr b) E) p (and (memq i written) #t))) ",")
		   ")"))
	  ]
	 [`(,E0 ,Es ...) 

	  (let ([E0-cstr (if (symbol? E0) (callee-name E0 Es) (cexp E0))])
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
		      (for/list ([e0 Es] [p Params] [i (in-naturals)])
			(define e (kept-for-loop E0 i e0))
			(set! cuda-handed (and (pair? e) (symbol? E0) (cuda-mode?) (memq E0 (cuda-active-fns)) e))
			(define writes (and (symbol? E0) (written-by E0)))
			(define value? (not writes)) ; the function is a value, and its parameter no const reference
			(define written? (and writes (memq i writes) #t))
			(when (and written? (container-type? p)) (warn-copied-argument e))
			(define (writable code) (if (and written? (copied? (cname E0))) (format "scm2cpp::lv(~a)" code) code))
			(cond [(cmixed e p (or written? value?)) => writable]
			      [(or (list-type? p) (made-there? e p (or written? value?))) (cexp-arg e p written? value?)]
			      [(and (in-box? e) (in-box? p)) (cexp-typed e p)]
			      [(and (or (function-object? e) (function-by-name? e p)) (read-off-argument? E0 i)) (cexp-of-type e p)]
			      [(function-object? e) (cfunction e p)]
			      ;; a parameter whose type is open takes what it is given
			      [else
			       (made-of-reals! e p)
			       (let ([code (cuda-argument e (if (open-type? p) (cexp e) (cexp-cond-cast e p)))])
				 ;; (a choice between parameters, which has their views written out in a template)
				 (if (and (pair? e) (memq (car e) '(if cond begin)) current-top-fn (copied? (cname current-top-fn))) (writable code) code))]))
		      ",") ")" )]
		   [ _ 
		    (str-a E0-cstr "(" (str-j (map cexp-arg Es) ",") ")")]
		   ))
		))]
	  
	 [_ 
	  (error "unknown-expression in scm2cpp" expr-local)
	  (format " error_in_gen_cexp ~a " expr-local) ]
	 ))))

  ;; swap for swap_2, one of the copies that one-function-per-vector-shape makes
  (define (copied-from name) (or (copied? name) name))
  ;; ... and #f for any other.  Such a function may become a template, which
  ;; has V & where it writes a parameter: no view made for the call binds to it.
  (define (copied? name) (for/or ([g (shape-copy-groups)]) (and (member name g) (car g))))
  ;; Whether C++ has the type of F's parameter I from the argument: F is one of the
  ;; copies that become one template, and each has an array of its own there,
  ;;   template<typename V1> double app( std::function<double(V1&)> f,  V1 & v )
  ;;[ja] F の I 番目の仮引数の型を、C++ が引数の式から決めるか。形ごとの写しが 1 つのテンプレートになり、その型の中の
  ;;[ja] 配列が写しごとに違うとき。
  (define (read-off-argument? f i)
    (define group (and (symbol? f) (for/or ([g (shape-copy-groups)]) (and (member (cname f) g) g))))
    (define types
      (for/list ([(g _) top-function-forms] #:when (and group (member (cname g) group)))
	(match (vtype g) [`(lambda ,ps ,_) (cpptype (list-ref ps i))] [_ ""])))
    (and (pair? types) (andmap (lambda (t) (string-contains? t "std::array<")) types)
	 (pair? (cdr (remove-duplicates types)))))
  ;; The name F is called by: ::insert, a function of the program that std or
  ;; Boost has too, where it is given more than numbers (or a copy of such a
  ;; one: the texts of copies must be alike to become a template).
  (define (callee-name f es)
    (define name (cname f))
    (if (and (hash-ref top-function-forms f #f) (member (copied-from name) library-function-names)
	     (not (andmap (lambda (e) (kind-of-type (settled-type e env-type-local))) es)))
	(str-a "::" name)
	name))
  ;; An argument that is a vector or list made on the spot is a
  ;; temporary, and a parameter that is written through is a non-const
  ;; reference, which a temporary cannot bind.  scm2cpp::lv hands it
  ;; over as an lvalue; it lives to the end of the call's expression.
  ;; So is what a function hands back (returned-container?), which goes
  ;; as it is where the parameter is only read.
  ;;[ja] その場で作ったベクタ・リストを引数に渡すとき、一時オブジェクトを
  ;;[ja] 左辺値として渡す(呼び出しの式の終わりまで生きている)。
  (define loop-writes (make-hasheq))	; a loop that is a function object -> the parameters it writes
  (define (fresh-container? e)
    (match e
      [(list* (or 'vector 'make-vector 'list 'vector-copy) _) #t]
      [`(quote (,x)) (container-type? (vtype x))] ; '(), under its name
      [_ #f]))
  (define (returned-container? e)
    (match e
      [`(scm2cpp-unbox ,_) #f]		; the array itself
      [`(,(or 'let 'do 'force) ,_ ...) (container-type? (expr->type e))]	; a closure called on the spot, or a promise
      [`(,(or 'map 'append 'reverse 'cons 'cdr 'list-tail 'make-list 'car 'list-ref) ,_ ...) (container-type? (expr->type e))]	; (a stream is none)
      [`(hash-ref ,_ ,_ ,_) (container-type? (expr->type e))]	; the entry, or what the default makes
      [`(vector-map ,_ ,_) #t]
      [`(,(or 'if 'cond 'begin) ,_ ...) (andmap (lambda (a) (or (fresh-container? a) (returned-container? a))) (vector-arms e))]
      [(list* (? symbol? f) _) (match (vtype f) [`(lambda ,_ ,r) (container-type? r)] [_ #f])]
      [(cons (? pair?) _) (container-type? (type-by-itself e))]
      [_ #f]))
  (define (cexp-arg e [t #f] [written? #f] [value? #f]) ; T: the parameter's type; VALUE?: of a function value
    (when (and written? t (container-type? t)) (warn-copied-argument e))
    (match e [(list* 'lambda _) (when t (hash-set! lambda-types e t))] [_ (void)])
    (cond [(cmixed e t (or written? value?)) => values]
	  [(function-object? e) (cfunction e t)]
	  [(and t (equal? e '(make-hash))) (format "scm2cpp::lv(~a)" (cnew-table e t))]
	  [(and t (cnew-table e t)) => values]
	  [(made-there? e t (or written? value?))
	   (format "scm2cpp::lv(~a)" (cuda-argument e (cexp-typed e t #f)))]
	  [else (made-of-reals! e t) (cuda-argument e (if (or (list-type? t) (and (in-box? e) (in-box? t))) (cexp-typed e t #f) (cexp e)))]))
  ;; (total (let ((k (* 2 n))) (vector k 4 5))), where the parameter is one of reals
  (define (made-of-reals! e t) (when (and (vector-type? t) (holds-doubles? t)) (goes-to! e reals)))
  (define (made-there? e t lvalue?)
    (or (fresh-container? e) (retyped-arms? e t) (mapped-to-reals? e t) (and lvalue? (returned-container? e))))
  ;; E makes integers, and stands where a vector of the type T, of reals, is wanted
  (define (mapped-to-reals? e t)
    (match e [`(vector-map ,_ ,_) (and (vector-type? t) (holds-doubles? t) (not (holds-doubles? (type-by-itself e))))] [_ #f]))
  ;; E is (make-hash), in boxes or not: a new table of the type T, as it has
  ;; none of its own; #f for anything else
  (define (cnew-table e t)
    (match* (e t)
      [('(make-hash) _) (format "~a()" (cpptype t))]
      [(`(scm2cpp-box ,e) `(scm2cpp-box ,t)) (let ([made (cnew-table e t)]) (and made (format "scm2cpp::make_box(~a)" made)))]
      [(_ _) #f]))
  ;; --cuda: the argument E, whose translation is CODE, may be an array
  ;; made on the spot, and that sit where a dead one's mirror is.
  (define (cuda-argument e code)
    (match e
      [(or (? (lambda (e) (not (pair? e)))) `(quote ,_) `(,(or 'vector-ref 'scm2cpp-unbox) ,_ ...)) code]
      [_ (if (and (cuda-mode?) (not in-cuda-kernel) (pair? (cuda-active-fns))
		  (let ([t (expr->type e)]) (and (container-type? t) (not (list-element t)))))
	     (begin (c-includes-add "\"scm2cpp-cuda.hpp\"")
		    (format "scm2cpp::cu::argument(~a)" code))
	     code)]))
  ;; ... or a vector or a tuple with vectors in it, made on the spot, one of
  ;; which an operator of the language hands on: (vector-ref (rows n) i),
  ;; (cadr (list 1 v))
  ;;[ja] その場で作った、ベクタの入った配列や組。中のベクタが関数へ渡るので、新しい配列の印を付ける。
  (define (cuda-vectors-in e code)
    (define (has-vectors? t)
      (match t
        [`(,(or 'make-vector 'make-list) ,_ ,t) (container-type? t)]
        [`(list ,ts ...) (ormap container-type? ts)]
        [_ #f]))
    (match e
      [(cons (not (or 'vector-ref 'scm2cpp-unbox 'quote)) _) #:when (and (cuda-mode?) (has-vectors? (type-by-itself e))) (cuda-argument e code)]
      [_ code]))
  ;;[ja] 式 expr-local を訳し、型 t-cast への変換で包んだ文字列を返す。
  ;;[ja] Number なら get_number、optional なら optional_attach、
  ;;[ja] それ以外は C++ の関数形式キャストを使う。
  (define (cexp-with-cast expr-local t-cast)
    (cond
     [(eq? t-cast Number)  (format "scm2cpp::get_number(~a)" (cexp expr-local))]
     [(optional-union-type? t-cast) => (lambda (X) (format "scm2cpp::optional_attach(~a)" (cexp expr-local)))]
     [(string-for-number expr-local t-cast) => values]
     [ else (str-a (cpptype t-cast) "(" (cexp expr-local) ")" )]
     ))
  ;; A string where a number is wanted is an error of C++'s, as std::int64_t{"a"};
  ;; std::int64_t("a") would be the address.
  (define (string-for-number e t)
    (and (string? e) (kind-of-type t) (format "~a{~a}" (cpptype t) (cexp e))))

  ;;[ja] 式 expr-local の型が期待される型 t-ref と一致すればそのまま訳し、
  ;;[ja] 違えば cexp-with-cast で変換を挟む。t-ref が Number で式が数値型
  ;;[ja] か数値になりうる未知型なら変換は不要とみなす。
  ;; A vector argument where a vector of another spelling is expected
  ;; (a fixed-size array for a runtime-sized one, or the reverse) is
  ;; passed as it is: the parameter is a span or a reference, which binds
  ;; either, while a functional cast would build a temporary -- one a
  ;; mutable parameter cannot bind, and whose writes the caller would
  ;; never see.  So is a table or a list of vectors: its type has their
  ;; length, by the name that it has where the vector is made.
  ;;[ja] ベクタ引数の型が仮引数のベクタ型と綴りだけ違う(固定長配列と実行時長)
  ;;[ja] ときは包まずに渡す。キャストは一時オブジェクトを作り、書き込み先の
  ;;[ja] 仮引数には束縛できず、書き込みも呼び出し側に戻らないため。
  ;;[ja] ベクタの表やリストも同じ(型の中の長さの名前が、作った場所ごとに違う)。
  (define (vector-type? t)
    (and (pair? t) (memq (car t) '(make-vector vector)) #t))
  (define (same-holders? a b)
    (and (pair? a) (pair? b) (memq (car a) '(hash list scm2cpp-box)) (eq? (car a) (car b)) (= (length a) (length b))
	 (andmap (lambda (x y) (or (equal? x y) (and (vector-type? x) (vector-type? y)) (same-holders? x y))) (cdr a) (cdr b))))
  (define (cexp-cond-cast expr-local t-ref)
   (let ([te (expr->type expr-local)])
     (if (or (eq? te t-ref) (equal? te t-ref) 
	     ;(lset= equal? t-ref te) (lset= eq? t-ref te)
	     (and (vector-type? te) (vector-type? t-ref))
	     (same-holders? te t-ref))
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

  ;; an integer literal, or a variable whose type is an integer's
  (define (exact-int-operand? e)
    (cond [(exact-integer? e) #t]
	  [(symbol? e) (let ([t (vtype e)])
			 (and (symbol? t) (regexp-match? #rx"^Int" (symbol->string t))))]
	  [else #f]))
  ;; and / or over a number: Scheme takes every number as true and gives
  ;; back the operand, C++ gives a bool and takes 0 as false; so it does in
  ;; (not x).  Said at translation, since the types are settled.
  (define (plainly-number? e)
    (match e
      [(? number?) #t]
      [(? symbol? x) (let ([t (vtype x)])
		       (and (symbol? t) (regexp-match? #rx"^(Double|Float|Int)" (symbol->string t))))]
      [`(,(or '+ '- '* '/ 'quotient 'remainder 'modulo 'max 'min 'abs 'expt 'sqrt) ,_ ...) #t]
      [_ #f]))
  (define (warn-numeric-truth op es)
    (when (ormap plainly-number? es)
      (eprintf "warning: (~a ..) has the number ~s as an operand: Scheme takes every number as true~a takes 0 as false~n"
	       op (let ([e (car (filter plainly-number? es))]) (if (symbol? e) (orgn e) e))
	       (if (eq? op 'not) ", C++" " and returns the operand, C++ gives a bool and"))))
  ;; eq?, eqv? and equal? of a real that is spelled out and an integer: #f in
  ;; Scheme.  Any other double may be an integer that inference widened, so
  ;; the runtime compares numbers by their values, with a warning.
  ;;[ja] 書かれた実数定数と整数は、eqv? や equal? では等しくない。それ以外の double は推論が広げた整数かも
  ;;[ja] しれないので、実行時に値で比べ、警告を出す。
  (define (never-equal? a b)
    (or (and (flonum? a) (eq? (number-kind b) 'int)) (and (flonum? b) (eq? (number-kind a) 'int))))
  (define (warn-comparison op es)
    (define (kind e)			; of the number E, or of the numbers in the vector E
      (or (number-kind e)
	  (let loop ([t (and (symbol? e) (vtype e))])
	    (match t [(or `(make-vector ,_ ,t) `(scm2cpp-box ,t)) (loop t)] [_ (kind-of-type t)]))))
    (define (a-list? e) (match (expr->type e) [(list* (or 'list 'make-list) _) #t] [_ #f]))
    (define ks (map kind es))
    (when (and (memq 'int ks) (memq 'double ks))
      (eprintf "warning: (~a ..) has a real and an integer; C++ compares their values, and says #t for 2.0 and 2, where Scheme has #f~n" op))
    ;; two scm2cpp::lists are one where they have the same nodes; a tuple is a
    ;; value in C++, and each name and each holder has its own
    ;;[ja] scm2cpp::list は、節が同じなら同じリスト。組は C++ では値で、名前や入れ物ごとに写しになる。
    (when (and (memq op '(eq? eqv?)) (ormap a-list? es) (not (andmap (lambda (e) (list-element (expr->type e))) es)))
      (eprintf "warning: (~a ..) asks whether two lists are one; one whose elements have several types is a value in C++, a copy wherever it is put, and the answer can be #f where Scheme has #t~n" op)))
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
  ;; The kind of number E is in C++, read off its text and the types of
  ;; its names: int, double, or #f where they do not say.
  ;;[ja] 式 e が C++ で整数か double か。文面と名前の型から分からなければ #f。
  (define (kind-of-type t) (cond [(memq t (list Double Float)) 'double] [(eq? t Int) 'int] [else #f]))
  (define (number-kind e)
    (define (type-of e)
      (match e
        [(? symbol? x) (vtype x)]
        [`(vector-ref ,v ,_) (match (type-of v) [`(make-vector ,_ ,t) t] [_ #f])]
        [`(scm2cpp-unbox ,b) (match (type-of b) [`(scm2cpp-box ,t) t] [_ #f])]
        [`(,(? symbol? f) ,_ ...) (match (vtype f) [`(lambda ,_ ,r) r] [_ #f])]
        [_ #f]))
    (define (wider es)
      (let ([ks (map number-kind es)])
        (cond [(memq 'double ks) 'double] [(andmap (lambda (k) (eq? k 'int)) ks) 'int] [else #f])))
    (match e
      [(? real? x) (if (exact-integer? x) 'int 'double)]
      [`(,(or '+ '- '* 'max 'min 'abs) ,es ...) (wider es)]
      [`(if ,_ ,a ,b) (wider (list a b))]
      [`(,(or 'let 'begin) ,_ ... ,last) (number-kind last)]
      [`(expt ,(? exact-int-operand?) ,(? exact-int-operand?)) 'int]
      [`(,(or '/ 'expt 'exact->inexact 'sqrt 'exp 'log 'sin 'cos 'tan 'asin 'acos 'atan 'floor 'ceiling 'round 'truncate) ,_ ...)
       'double]
      [`(,(or 'quotient 'remainder 'modulo 'gcd 'lcm 'inexact->exact 'vector-length 'string-length 'length 'hash-count
              'char->integer 'bitwise-and 'bitwise-ior 'bitwise-xor 'bitwise-not 'arithmetic-shift) ,_ ...)
       'int]
      [_ (kind-of-type (type-of e))]))
  ;; An operand of integer arithmetic.  Scheme's quotient takes 7.0 for the
  ;; integer it is; C++ would divide 7.0 / 2 as doubles, and has no 7.0 % 2.
  ;;[ja] 整数演算の被演算子。double かもしれない値は std::int64_t に直す(7.0 / 2 は 3.5 になる)。
  (define (cexp-int e)
    (let ([s (cexp-num e)])
      (if (eq? (number-kind e) 'int) s (string-append "(std::int64_t)" s))))
  ;; A (vector E ..) literal, or an element of one.  With DOUBLE? its
  ;; numbers are doubles, those of its rows too: one of them is a double
  ;; (literal-double?), or the place it goes to holds doubles.
  ;;[ja] (vector E ..) リテラルとその要素。DOUBLE? なら行の中まで含めて数はすべて double。
  (define (cliteral e double? [elem #f])	; ELEM: the type of its elements, where a name says
    (define (row? e)
      (match e
        [(? symbol? x) (container-type? (vtype x))]
        [`(,(or 'vector 'make-vector 'make-list 'list) ,_ ...) #t]
        [_ #f]))
    (define (all-double e)
      (match e
        [`(make-vector ,n ,v) `(make-vector ,n ,(all-double v))]
        [`(vector ,v ,vs ...) `(make-vector ,(+ 1 (length vs)) ,(all-double v))]
        [(? (lambda (e) (or (row? e) (and (pair? e) (container-type? (expr->type e)))))) (expr->type e)] ; (a row of an array, too)
        [_ Double]))
    ;; the type of the elements where they are rows of several lengths, or have such
    ;; rows: one that has a constant length is an std::array otherwise
    ;;[ja] 要素が長さの違う行のとき(または、そういう行を持つとき)、その要素の型。長さが定数の行も std::vector にする。
    (define (row-of-any-length)
      (define (fixed? own t)		; at a place where the elements have none
	(match* (own t)
	  [(`(make-vector ,n ,own) `(make-vector ,m ,t)) (or (and (number? n) (eq? m 'unsized)) (fixed? own t))]
	  [(_ _) #f]))
      (define (rows? e1) (or (row? e1) (and (pair? e1) (not (number-kind e1)) (container-type? (expr->type e1)))))
      (match e
	[`(vector ,(? rows? E1) ,Es ...)
	 (match (expr->type e)
	   [`(make-vector ,_ ,(and t `(make-vector ,_ ,_)))
	    #:when (ormap (lambda (e) (fixed? (if (symbol? e) (vtype e) (expr->type e)) t)) (cons E1 Es))
	    (if double? (reals t) t)]
	   [_ #f])]
	[_ #f]))
    (match e
      [(app (lambda (_) (and (not elem) (row-of-any-length))) (? values t)) (cliteral e double? t)]
      [`(vector ,E1 ,Es ...)
       (c-includes-adds (list "<boost/array.hpp>" "\"scm2cpp.hpp\""))
       ;; the first element's type is the array's unless it is named here;
       ;; an integer element is int (cpptype-elem), a string a std::string,
       ;; not a const char*, a promise the function that gives its
       ;; value: each delay is a class of its own, and a function's name a
       ;; std::function, not a pointer
       (format "scm2cpp::make_array~a(~a)"
               (cond [(string? E1) "<std::string>"]
                     [(or elem (match E1
			       [`(,(or 'scm2cpp-box 'make-promise) ,_) #t]
			       [_ (function-by-name? E1 (expr->type E1))])) (format "<~a>" (cpptype (or elem (expr->type E1))))]
                     [(or (row? E1) (eq? (number-kind E1) 'double)
                          (and (pair? E1) (container-type? (expr->type E1)))) ""]
                     [double? "<double>"]
                     [(not (or (equal? (sexp->cpptype E1) "std::int64_t") (eq? (number-kind E1) 'int))) ""]
                     [(int64-now) "<std::int64_t>"]
                     [else "<int>"])
               (string-join (map (lambda (x) (if elem (cexp-of-type x elem) (cliteral x double?))) (cons E1 Es)) ","))]
      [`(make-vector ,_ ,_)
       #:when double?
       (cexp-typed e (all-double e))]
      [`(,(or 'if 'cond 'begin 'scm2cpp-box) ,_ ...)
       (define t (expr->type e))
       (if (retyped-arms? e t) (cexp-typed e t) (cowned e))]
      [_ (when double? (goes-to! e reals)) (cowned e)]))
  (define (reals t) (match t [`(,(and head (or 'make-vector 'scm2cpp-box)) ,ns ... ,t) `(,head ,@ns ,(reals t))] [_ Double])) ; T, of reals
  (define (literal-double? e)
    (match e
      [`(vector ,es ...) (ormap literal-double? es)]
      [`(make-vector ,_ ,v) (literal-double? v)]
      [_ (eq? (number-kind e) 'double)]))
  ;; does the vector type T hold doubles, in its rows if it has rows?
  (define (holds-doubles? t)
    (match t [`(make-vector ,_ ,e) (holds-doubles? e)] [#f #f] [_ (equal? (cpptype-elem t) "double")]))
  ;; The C++ of an expression.  What needs statements before it is moved
  ;; out by add-pre-cexp.  In the declaration of an int64-elements array,
  ;; and in a vector-set! of one, the integer elements are std::int64_t
  ;; at every depth.
  ;;[ja] 式の翻訳。「式の中に文が要る」場面は add-pre-cexp で外へ逃がす。
  (define (cexp expr [t-ref NoType])
    (define unnamed? (cuda-unnamed? expr))
    (define (written)
      (define code (cuda-then expr (cexp-main expr t-ref)))
      (if unnamed? (cuda-on-host code) code))
    (if (and (not (int64-now))
             (match expr
               [`(,(or 'define 'vector-set!) ,X ,_ ...)
                (let ([r (vref-root X)])
                  (and (symbol? r) (memq (orgn r) int64-elem-names) #t))]
               [_ #f]))
        (parameterize ([int64-now #t]) (written))
        (written)))
  ;; The groups below are asked in this order, and the first that knows
  ;; the form writes it (#f: not one of its forms).  An operation declared
  ;; by a binding goes before the operators, so it may have the name of
  ;; one; what no group knows is a let, a lambda or a call.
  ;;[ja] 式の種類ごとの関数に順に尋ね、その形を扱うものが C++ を書く(扱わなければ #f)。
  (define (cexp-main expr [t-ref NoType])
    (or (cexp-declared-op expr) (cexp-datum expr)
	(cexp-arithmetic expr) (cexp-truth expr) (cexp-statement expr)
	(cexp-container expr) (cexp-table expr) (cexp-definition expr)
	(cexp-runtime-call expr)
	(cexp-with-local-analysis expr t-ref)))

  (define (cexp-declared-op expr)
    (match expr
     ;; An operation a user binding declared: emit its C++ template over the
     ;; translated operands.
     [`(,(? binding-op? BOP) ,BARGS ...)
      (for ([h (binding-op-headers BOP)]) (c-includes-add h))
      (apply format (binding-op-cpp BOP) (map (lambda (a) (cexp a)) BARGS))]
     [_ #f]))

  ;; Constants and names.
  (define (cexp-datum expr)
    (match expr
     [(? boolean? X) (if (equal? X #t) "true" "false" ) ]
     ;; Scheme prints infinities as +inf.0/-inf.0, which C++ cannot
     ;; read back; NaN likewise. Every other number keeps its printed
     ;; form.  (By the macros of <cmath>: std::numeric_limits has them as
     ;; functions, and a kernel of CUDA may not call those.)
     [(? number? X)
      (cond [(eqv? X +inf.0) "(double)INFINITY"]
            [(eqv? X -inf.0) "-(double)INFINITY"]
            [(eqv? X +nan.0) "(double)NAN"]
            [else (number->string X)]) ]
     [(? string? X) (string-append "\"" (c-escape X) "\"")]
     [(? char? X)   (string-append "'" (c-escape (string X)) "'")]
     [(? symbol? X) (if (function-object? X) (cfunction X #f) (cname X))]
     [`(quote ,(? symbol? X) ) (format  "scm2cpp::symbol(\"~a\")" X) ]
     [`(quote (,(? symbol? X)))
      (match (vtype X) [`(list ,T) (clist expr T)] [T (format "~a()" (cpptype T))])]
     [_ #f]))

  ;; Operators whose value is a number.
  (define (cexp-arithmetic expr)
    (match expr
     ;; Parenthesised, unlike the arithmetic default below: an operand
     ;; embedded in a further expression (e.g. (* 1.0 (remainder x n))) needs
     ;; its own precedence protected, since % and * bind at the same level
     ;; and are left-associative in C++, so an unparenthesised "a % b" folds
     ;; into a surrounding "c*a % b" as (c*a) % b rather than c*(a % b).
     [`(quotient ,N ,M) (format "(~a / ~a)"  (cexp-int  N) (cexp-int  M))  ]
     ;; remainder had no rule and fell through to the binary default.
     [`(remainder ,N ,M) (format "(~a % ~a)" (cexp-int  N) (cexp-int  M))  ]
     ;; modulo takes the sign of the divisor, where % takes the
     ;; dividend's: (modulo -17 5) is 3 and -17 % 5 is -2.
     [`(modulo ,N ,M) (format "scm2cpp::modulo(~a, ~a)" (cexp-int  N) (cexp-int  M))  ]
     [`(atan ,X ,Y) (c-includes-add "<cmath>") (format "std::atan2(~a, ~a)" (cexp-num X) (cexp-num Y)) ]
     [`(abs ,X) (c-includes-add "<cmath>") (format "std::abs(~a)" (cexp-num  X)) ]
     [`(floor ,X) (c-includes-add "<cmath>") (format "std::floor(~a)" (cexp-num X)) ]
     [`(ceiling ,X) (c-includes-add "<cmath>") (format "std::ceil(~a)" (cexp-num X)) ]
     ;; round is to even on a tie, as Scheme's ((round 2.5) is 2.0):
     ;; nearbyint in the default rounding mode, not C's round
     [`(round ,X) (c-includes-add "<cmath>") (format "std::nearbyint(~a)" (cexp-num X)) ]
     [`(truncate ,X) (c-includes-add "<cmath>") (format "std::trunc(~a)" (cexp-num X)) ]
     [`(gcd ,X ,Y) (c-includes-add "<numeric>") (format "std::gcd(~a, ~a)" (cexp-int X) (cexp-int Y)) ]
     [`(lcm ,X ,Y) (c-includes-add "<numeric>") (format "std::lcm(~a, ~a)" (cexp-int X) (cexp-int Y)) ]
     [`(,(and op (or 'bitwise-and 'bitwise-ior 'bitwise-xor)) ,X ,Ys ...)
      (string-append "(" (string-join (map (lambda (a) (format "(~a)" (cexp-int a))) (cons X Ys))
				      (case op [(bitwise-and) " & "] [(bitwise-ior) " | "] [else " ^ "]))
		     ")") ]
     [`(bitwise-not ,X) (format "(~~(~a))" (cexp-int X)) ]
     [`(arithmetic-shift ,X ,K) (format "scm2cpp::shift(~a, ~a)" (cexp-int X) (cexp-int K)) ]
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
     [`(max ,X ,Y) (format "scm2cpp::max2( ~a , ~a )" (cexp-num X) (cexp-num Y)) ]
     [`(min ,X ,Y) (format "scm2cpp::min2( ~a , ~a )" (cexp-num X) (cexp-num Y)) ]
     ;; three or more: folded from the left
     [`(max ,X ,Y ,Z ,R ...) (cexp `(max (max ,X ,Y) ,Z ,@R))]
     [`(min ,X ,Y ,Z ,R ...) (cexp `(min (min ,X ,Y) ,Z ,@R))]
     [ (list (? op-float->float? Op) X) (c-includes-add "<math.h>") (format "~a(~a)" Op (cexp X ))  ]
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
     [_ #f]))

  (define (comparison? op) (memq op '(= < > <= >=)))
  ;; Operators whose value is a truth value.
  (define (cexp-truth expr)
    (match expr
     [`(not ,X) (warn-numeric-truth 'not (list X)) (format "!(~a)" (cexp X))]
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
     [`(even? ,X) (format "(~a % 2 == 0 )" (cexp-int  X)) ]
     [`(integer? ,X) (format "scm2cpp::is_integer(~a)" (cexp-num X)) ]
     [`(odd? ,X) (format "(~a % 2 != 0 )" (cexp-int  X)) ]
     [`( ,(? comparison? Op) ,X ,Y)
      (when (equal? Op '=) (set! Op '==))
      (format "~a ~a ~a" (cexp X) Op (cexp Y))]
     [_ #f]))

  ;; What is done in order or by choice, a set!, and output.
  (define (cexp-statement expr)
    (match expr
     ;; begin where a value is wanted: the forms in order, the last
     ;; form's value, by value (a closure called on the spot)
     [`(begin ,E) (cexp E)]
     ;; ending in output it has no value to return (a stream has no copy)
     [`(begin ,E1 ,Es ... ,(and L (list* (or 'display 'newline) _)))
      (format "([&]{ ~a; }())" (cexp-statements (append (list E1) Es (list L))))]
     ;; ... and one under a test, where a value is worked out
     [`(,(and h (or 'when 'unless)) ,C ,E ...)
      (format "([&]{ if( ~a ){ ~a; } }())" (if (eq? h 'when) (cexp C) (format "!(~a)" (cexp C))) (cexp-statements E))]
     [`(begin ,E1 ,E2 ,R ...)
      (let ([es (cons E1 (cons E2 R))])
	(format "([&]{ ~a; return ~a; }())" (cexp-statements (drop-right es 1)) (cexp (last es))))]
     ;; functions of the program: one writes the vector that another only reads,
     ;; say, and has another C++ type; each is written as what the choice is
     [(app as-ifs `(if ,C ,A ,B))
      #:when (functions-of-several-types? expr)
      (define T (type-by-itself expr))
      (define (arm e) (match (as-ifs e) [`(begin ,x) (arm x)] [(? symbol? f) #:when T (format "~a(~a)" (cpptype T) (cname f))] [x (cexp x)]))
      (format "( ( ~a ) ? (~a) : (~a) )" (cexp C) (arm A) (arm B))]
     [`(if ,E1 ,E2 ,E3)	(format "( ( ~a ) ? (~a) : (~a) )" (cexp E1) (cexp E2) (cexp E3)) ]
     [`(cond (,X ,E) ...)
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
     [`(set! ,(? symbol? X) ,Y) #:when (cnew-table Y (vtype X)) (format "~a = ~a" (cexp X) (cnew-table Y (vtype X)))]
     [`(scm2cpp-set-box! ,X ,Y)
      #:when (match (expr->type X) [`(scm2cpp-box ,T) (cnew-table Y T)] [_ #f])
      (format "scm2cpp::set_box(~a,~a)" (cexp X) (match (expr->type X) [`(scm2cpp-box ,T) (cnew-table Y T)]))]
     [`(scm2cpp-set-box! ,X ,Y)
      #:when (match (expr->type X) [`(scm2cpp-box ,(or (? vector-type?) (? list-type?))) #t] [_ #f])
      (format "scm2cpp::set_box(~a,~a)" (cexp X) (cexp-typed Y (cadr (expr->type X))))]
     [`(set! ,X ,Y) (format "~a = ~a" (cexp X) (if (view-name? X) (cexp Y) (cresult Y (vtype X))))]
     ;; << binds tighter than a comparison
     [`(display ,(and X (list (? comparison? _) _ _)))
      (c-includes-add "<iostream>") (format "std::cout << (~a)" (cexp X))]
     [`(display ,X)  (c-includes-add "<iostream>") (format "std::cout << ~a" (cexp X))]
     ['(newline)  (c-includes-add "<iostream>") (format "std::cout << std::endl") ]
     [_ #f]))

  ;; Vectors, lists and streams: made, read and written.
  (define (cexp-container expr)
    (match expr
     ;; (cons a (delay b)), (cons a (lambda () b)) are streams.  Any other cons
     ;; is a call of the runtime's (the function name table).
     [`(cons ,A ,D)
      #:when (stream-element (type-by-itself expr))
      (cstream A D (stream-element (type-by-itself expr)))]
     [`(make-vector ,(? number? N) ,V)
      (c-includes-adds (list "<array>" "\"scm2cpp.hpp\""))
      (format "scm2cpp::filled_array<~a,~a>(~a)"  (fill-cpptype-elem V) N (cowned V) )]
     [`(make-vector ,N ,V)
      (c-includes-add "<vector>")
      ;; The extent is an expression -- (* n n) reaches here from a
      ;; make-vector in return position -- so it must go through cexp;
      ;; written raw it comes out as prefix Scheme inside the C++.
      (format "~a(~a,~a)" (vector-of (fill-cpptype-elem V)) (cexp N) (cowned V))]
     ;; A (vector e ...) literal. Inference already types it as a
     ;; fixed-extent array of the first element's type; the runtime's
     ;; make_array builds that boost::array in one expression, casting
     ;; the later elements to the first one's type. Before this clause
     ;; the literal fell through to the call path and came out as the
     ;; undefined function vector(...).
     ['(vector) (cexp-typed expr (expr->type expr))]
     [`(vector ,_ ,_ ...) (cliteral expr (literal-double? expr))]
     [`(,(or 'cons 'append 'reverse 'make-list) ,_ ,_ ...)
      #:when (widest-element expr)
      (clist expr (widest-element expr))]
     ;; Build a (list e ...) value: a scm2cpp::list, which cons and cdr share
     ;; where they would copy a std::vector or a std::list.
     [`(list ,params ...)
      (let ([ts (map (lambda (p t) (if (settled-elem-type? t) (cpptype t) (sexp->cpptype p))) params (element-types expr))])
	(cond
	 [(list-all-equal? ts)
	  (c-includes-add "\"scm2cpp.hpp\"")
	  (format "scm2cpp::list<~a>{~a}" (car ts) (str-j (map cowned params) ","))]
	 [else
	  (c-includes-add "<boost/fusion/include/list.hpp>")
	  (format "boost::fusion::make_list(~a)"
		  (str-j (map (lambda (p t) (if (or (in-box? p) (function-by-name? p (expr->type p))) (format "~a(~a)" t (cgiven p)) (cexp p))) params ts) ","))]))]
     [`(vector-ref ,X ,N) (format "~a[~a]"  (cvector X #f) (cexp-index N))] 
     [`(vector-set! ,X ,N ,V)(format "~a[ ~a ] = ~a " (cvector X #t) (cexp-index N)
				     (cexp-typed V (elem-type-of X)))]
     ;; the rows of an array, or a vector that is chosen; numbers need no more than the call
     [`(vector-fill! ,X ,V)
      #:when (match* (X (elem-type-of X)) [((list* (or 'if 'cond 'begin) _) _) #t] [(_ (or (? vector-type?) `(scm2cpp-box ,(? vector-type?)))) #t] [(_ _) #f])
      (c-includes-add "\"scm2cpp.hpp\"")
      (format "scm2cpp::vector_fill (~a, ~a)" (cvector X #t) (cexp-typed V (elem-type-of X)))]
     [`(vector-length ,X)
      (match (one-length (vector-arms X))
	[(? number? N) (format "~a" N)]
	;; any other extent -- left open by inference, or an expression of some
	;; caller's names, out of scope here, or one of several: ask the container
	[_ (format "std::int64_t((~a).size())" (cvector X #f))])]
     ;; C++ containers copy by value; the copy IS the expression.
     [`(vector-copy ,X) (cowned X #t) ]
     ;; What the runtime's vector_map gives becomes the vector that a
     ;; declaration or a return asks for, cresult; elsewhere it says which.
     ;;[ja] vector_map の値は宣言と return では求められた型になる。それ以外では型を書く。
     [`(vector-map ,_ ,_)
      #:when (not (eq? expr mapped-as-it-is))
      (match (settled-type expr env-type-local)
	[(? vector-type? t) (format "~a(~a)" (cpptype t) (cresult expr t))]
	[_ #f])]
     [_ #f]))
  (define mapped-as-it-is #f)
  (define (cresult e t)			; E, that a variable declared with its type T is given, or a function returns
    (goes-to! e t)
    (match e
      [(? function-object?) (cfunction e t)]
      [`(vector-map ,_ ,_) (set! mapped-as-it-is e) (cexp e)]
      [_ #:when (or (makes-vector? e) (retyped-arms? e t #t) (longer? e t) (list-type? t) (stream-element t)) (cexp-typed e t)]
      [_ (cowned e)]))
  ;; Has the vector E a constant length, and may one of the type T have another?
  (define (longer? e t)
    (match* ((expr->type e) t)
      [(`(make-vector ,(? number?) ,_) `(make-vector ,n ,(? settled-elem-type?))) (not (number? n))]
      [(_ _) #f]))

  ;; ---- lists ----
  ;; The type T of the elements where the type of a list is C++'s scm2cpp::list<T>;
  ;; #f for a tuple, (list Int Double), and any other type.
  ;;[ja] リストの型が C++ の scm2cpp::list<T> なら、その要素の型 T。組 (list Int Double) やリスト以外の型では #f。
  (define (list-element t)
    (match t
      [`(list ,ts ..1) (and (not (several-types? ts)) (not (regexp-match? #rx"Unknown_type" (cpptype (car ts)))) (car ts))]
      [_ #f]))
  (define (several-types? ts) (pair? (cdr (remove-duplicates (map cpptype ts)))))
  (define (tuple? t) (match t [`(list ,ts ..1) (and (settled-elem-type? t) (several-types? ts))] [_ #f]))
  (define (list-type? t) (match t [`(scm2cpp-box ,t) (list-type? t)] [_ (or (tuple? t) (and (list-element t) #t))])) ; in a box or not
  ;; ... the types of the elements of the list E, #f for one that is not known.
  ;; A list made in the middle of an expression is no tuple.
  (define (element-types e)
    (match (as-ifs e)
      [`(list ,es ...) (map element-type es)]
      [`(cons ,a ,d) (cons (element-type a) (element-types d))]
      [`(append ,ls ...) (append-map element-types ls)]
      [`(reverse ,l) (reverse (element-types l))]
      [`(make-list ,_ ,x) (list (element-type x))]
      [`(cdr (list ,_ ,es ..1)) (map element-type es)]
      [`(cdr ,(app expr->type (and (? tuple?) `(list ,_ ,ts ..1)))) ts]
      [`(cdr ,l) (element-types l)]
      [`(if ,_ ,a ,b) (append (element-types a) (element-types b))]
      [`(begin ,_ ... ,x) (element-types x)]
      [_ (match (expr->type e) [`(list ,ts ...) ts] [_ '(#f)])]))
  (define list-makers '(list cons append reverse make-list))
  (define (element-type e)
    (define elem (and (pair? e) (memq (car e) list-makers) (widest-element e)))
    (cond [elem (list 'list elem)]
	  [else (case (number-kind e) [(double) Double] [(int) Int] [else (settled-type e env-type-local)])]))
  (define (widest ts)			; what all of the types TS go into, #f if nothing does
    (define (wider a b)
      (match* (a b)
	[((app list-element (? values a)) (app list-element (? values b))) (let ([t (wider a b)]) (and t (list 'list t)))]
	[(`(make-vector ,n ,a) `(make-vector ,m ,b)) (let ([t (wider a b)]) (and t `(make-vector ,(if (equal? n m) n 'unsized) ,t)))]
	[(_ _) (cond [(equal? (cpptype a) (cpptype b)) a]
		     [(and (kind-of-type a) (kind-of-type b)) (if (eq? (kind-of-type a) 'double) a b)]
		     [else #f])]))
    (and (pair? ts) (andmap settled-elem-type? ts) (for/fold ([w (car ts)]) ([t (cdr ts)]) (and w (wider t w)))))
  (define (widest-element e) (widest (element-types e)))
  ;; ... where E is a choice between lists that by themselves are of several types
  ;; in C++, (if c (list 1 2) (list 1.5)): no operands of its ?:
  (define (choice-element e)
    (define t (and (pair? e) (memq (car e) '(if cond begin)) (widest-element e)))
    (and t (ormap (lambda (a) (not (equal? (cpptype (expr->type a)) (cpptype (list 'list t))))) (vector-arms e)) t))
  ;; ... as F takes them, where the list L is made for it to go through
  (define (gone-through L F)
    (define taken
      (match F
	[(or `(lambda (,p) ,_ ...) `(let ((,_ (lambda (,p) ,_ ...))) ,(? symbol?))) (vtype p)]
	[_ (match (and (symbol? F) (vtype F)) [`(lambda (,t) ,_) t] [_ #f])]))
    (if (and (pair? L) (memq (car L) list-makers) (settled-elem-type? taken)) taken (widest-element L)))
  ;; The list E as a scm2cpp::list of elements of the type T.  What makes a list
  ;; makes that one; one of narrower numbers that is there, or a tuple, is
  ;; copied into one.
  ;;[ja] リスト E を、要素の型が T の scm2cpp::list として書く。リストを作る式はその型で作り、
  ;;[ja] 既にある狭い型のリストや組は、その型のリストへ写す。
  (define (clist e t)
    (define elem (cpptype t))
    (c-includes-add "\"scm2cpp.hpp\"")
    (match (as-ifs e)
      [`(quote ,_) (format "scm2cpp::list<~a>{}" elem)]
      [`(list ,es ...) (format "scm2cpp::list<~a>{~a}" elem (str-j (map (lambda (x) (clist-element x t)) es) ","))]
      [`(cons ,a ,d) (format "scm2cpp::cons (~a , ~a)" (clist-element a t cexp-of-type) (clist d t))]
      [`(append ,l) (clist l t)]
      [`(append ,a ,ls ...) (format "scm2cpp::append (~a , ~a)" (clist a t) (clist `(append ,@ls) t))]
      [`(reverse ,l) (format "scm2cpp::reverse (~a)" (clist l t))]
      [`(make-list ,n ,x) (format "scm2cpp::list<~a>(~a,~a)" elem (cexp n) (clist-element x t))]
      [`(if ,c ,a ,b) (format "( ( ~a ) ? (~a) : (~a) )" (cexp c) (clist a t) (clist b t))]
      [`(begin ,x) (clist x t)]
      [`(begin ,ss ... ,x) (format "([&]{ ~a; return ~a; }())" (cexp-statements ss) (clist x t))]
      [_ (let ([own (and (not (rest-of-tuple? e)) (list-element (expr->type e)))])
	   (goes-to! e (list 'list t))
	   (if (or (hash-ref lambda-types e #f) (and own (equal? (cpptype own) elem))) (cowned e) (format "scm2cpp::list_as<~a >(~a)" elem (cexp e))))]))
  (define (rest-of-tuple? e) (match e [`(cdr ,l) (or (tuple? (expr->type l)) (rest-of-tuple? l))] [_ #f])) ; still one in C++
  ;; (two strings in braces would be the ends of a range)
  (define (clist-element e t [typed cexp-typed])
    (cond [(string-for-number e t)]
	  [(and (eq? (kind-of-type t) 'double) (not (number? e)) (eq? (or (number-kind e) (kind-of-type (settled-type e env-type-local))) 'int))
	   (format "~a(~a)" (cpptype t) (cexp e))]
	  [else (typed e t)]))

  ;; Hash tables and memoised calls.
  (define (cexp-table expr)
    ;; the key K of the table H: a list or a vector at the type of H's, (list 1.5 2) of doubles
    (define (ckey H K) (match (expr->type H) [`(hash ,(? container-type? T) ,_) (cexp-typed K T)] [_ (cexp K)]))
    (match expr
     ;; Hash tables. hash-ref with no default is .at(), which throws
     ;; where Racket raises; with a default it is a count() test, one
     ;; lookup more than a find() would cost but readable.
     [`(hash-ref ,H ,K) (format "~a.at(~a)" (cexp H) (ckey H K))]
     [`(hash-ref ,H ,K ,D)
      (format "( ~a.count(~a) ? ~a.at(~a) : (~a) )" (cexp H) (ckey H K) (cexp H) (ckey H K) (cexp D))]
     [`(hash-set! ,H ,K ,V)	; (a table that is chosen is that one, no copy)
      (define T (expr->type H))
      (format "~a[ ~a ] = ~a " (or (cmixed H T #t) (cexp H)) (ckey H K) (cexp-typed V (match T [`(hash ,_ ,T) T] [_ #f])))]
     [`(hash-has-key? ,H ,K) (format "( ~a.count(~a) > 0 )" (cexp H) (ckey H K))]
     [`(hash-count ,H) (format "(std::int64_t)~a.size()" (cexp H))]
     ;; A memoised call (scm2cpp.hpp's memo_get): E runs only when the
     ;; key -- what the KEYs hold, and (memo-range V N) for V's first N
     ;; elements -- is not in the table yet.
     [`(memo-call ,M ,E ,ks ...)
      (format "scm2cpp::memo_get(~a, scm2cpp::memo_key()~a, [&]() { return ~a; })"
              (cexp M)
              (apply string-append
                     (for/list ([k ks])
                       (match k
                         [`(memo-range ,V ,N) (format ".add_range(~a, ~a)" (cexp V) (cexp N))]
                         [_ (format ".add(~a)" (cexp k))])))
              (cowned E))]
     [_ #f]))

  ;; Are N times V, in the end, more numbers than an array on the stack is to have?
  ;;[ja] V を N 個並べた配列の数が、スタックに置く配列の上限を超えるか。
  (define (large? n v)
    (> (let count ([n n] [v v])
	 (match v
	   [`(make-vector ,(? exact-nonnegative-integer? k) ,w) (* n (count k w))]
	   [`(vector ,es ...) (* n (length es))]
	   [_ n]))
       large-array-elements))
  ;; A variable, declared with its type and initialiser.
  (define (cexp-definition expr)
    (match expr
     [`(define ,(? symbol? X) (make-vector ,(? number? N) ,V))
      ;; (one that is given a vector of another length later is a std::vector, below)
      #:when (not (match (vtype X) [`(make-vector ,n ,(? settled-elem-type?)) (not (number? n))] [_ #f]))
      ;; The vector representation follows the back end. Thrust needs the data
      ;; in device memory, and offloading a boost::array is not portable, so
      ;; under gpu a plain array is emitted and filled by a loop.
      (cond
       [(and (thrust-mode?) (device-var? X) (cuda-scalar-type? (elem-type-of X)))
	(c-includes-add "<thrust/device_vector.h>")
	(format "thrust::device_vector<~a> ~a(~a,~a)"
		(vector-elem-cpptype X V) (cexp X) N (cexp V))]
       [(and (parallel-mode? "gpu") (device-var? X) (not (large? N V)))
	(define type (vector-elem-cpptype X V))
	(define fill (cexp-typed V (elem-type-of X)))
	(define-values (made by end) ; worked out once: what it makes is one vector
	  (if (pair? V) (values (format "{ const ~a scm2cpp_v = ~a; " type fill) "scm2cpp_v" "; }") (values "" fill "")))
	(format "~a ~a[~a]; ~afor(int scm2cpp_i=0;scm2cpp_i<~a;scm2cpp_i++) ~a[scm2cpp_i]=~a~a" type (cexp X) N made N (cexp X) by end)]
       ;; A large one does not fit the stack (8 MB by default; the
       ;; program died at the declaration): it is made on the heap and
       ;; named by a reference, the type as before.
       ;;[ja] 大きな固定長配列はスタックに入らないので、ヒープに確保して参照で名前を付ける。
       [(and (not (hash-ref global-variable-names X #f)) (large? N V)) ; a global is not on the stack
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
     [`(define ,(? symbol? X) (make-vector ,N ,V))
      (c-includes-add "<vector>")
      ;; N is an expression here, not a literal, and must be translated;
      ;; it reached the output as a raw s-expression before.
      (format "~a ~a(~a,~a)" (vector-of (vector-elem-cpptype X V)) (cexp X) (cexp N)
	      (cexp-typed V (elem-type-of X)))]
     ;; A hash table is declared empty from its inferred type, in its box,
     ;; too; (make-hash) has no type of its own, so it only appears as an
     ;; initialiser, or given to a variable.
     [`(define ,(? symbol? X) ,(or '(make-hash) '(scm2cpp-box (make-hash))))
      (format "~a ~a" (sexp->cpptype X) (cexp X))]
     ;; A vector of the top level that is in a box: a name for it.
     [`(define ,(? symbol? X) (scm2cpp-unbox ,(? symbol? B)))
      #:when (hash-ref global-variable-names X #f)
      (format "~a & ~a = ~a" (sexp->cpptype X) (cexp X) (cexp `(scm2cpp-unbox ,B)))]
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
	(if unresolved?
	    (format "auto ~a = ~a" (cexp X) (cowned E))
	    (format "~a ~a = ~a" t (cexp X) (cresult E (vtype X))))) ]
     [_ #f]))

  ;; What the runtime has under a name of its own.
  (define (cexp-runtime-call expr)
    (match expr
     ;; the promise holds the closure itself, not a std::function of it
     [`(make-promise (let ((,L ,(and thunk `(lambda () ,_ ...)))) ,L)) (format "make_promise(~a)" (cexp-arg thunk (vtype L)))]
     [(list (or 'eq? 'eqv? 'equal?) a b) #:when (never-equal? a b) "false"]
     ;; an element of a tuple, and the list that is gone through
     [`(list-ref ,L ,(? exact-nonnegative-integer? N))
      #:when (match (expr->type L) [`(list ,ts ..1) (and (< N (length ts)) (several-types? ts))] [_ #f])
      (c-includes-add "<boost/fusion/include/list.hpp>")
      (format "boost::fusion::at_c<~a>(~a)" N (cuda-vectors-in L (cexp L)))]
     [`(,(and op (or 'list-ref 'list-tail)) ,(and L `(list ,_ ,_ ...)) ,N)
      #:when (widest-element L)
      (format "~a (~a , ~a)" (cpp-function-name-in-correspond-alist op) (cuda-vectors-in L (clist L (widest-element L))) (cexp N))]
     [`(,(and op (or 'map 'for-each)) ,F ,L)
      #:when (gone-through L F)
      (format "~a (~a , ~a)" (cpp-function-name-in-correspond-alist op) (cgiven F) (cuda-vectors-in L (clist L (gone-through L F))))]
     [`( ,(? cpp-function-name-correspond-alist? f) ,E ... )
      (when (memq f '(eq? eqv? equal?)) (warn-comparison f E))
      (define functions (if (memq f '(map for-each vector-map vector-for-each)) 1 0)) ; before the lists
      ;; the function may write a row of the array, or it is asked whether two are one: no copy
      (define (itself? e)
	(case f
	  [(vector-map vector-for-each) (or (chosen? e) (vector-type? (elem-type-of e)))]
	  [(eq? eqv? equal?) (chosen? e)]
	  [else #f]))
      (define (chosen? e) (and (pair? e) (memq (car e) '(if cond begin)) (container-type? (expr->type e))))
      (format "~a (~a)"
	      (cpp-function-name-in-correspond-alist f)
	      (string-join (for/list ([e E] [i (in-naturals)])
			     (cond [(< i functions) (cgiven e)]
				   [(itself? e) (cvector e #f)]
				   [else (cuda-vectors-in e (cond [(choice-element e) => (lambda (t) (clist e t))]
								  [(eq? f 'scm2cpp-box) (cowned e)] ; the box has the vector itself
								  [else (cexp e)]))]))
			   " , "))]
     [_ #f]))

  ;; Does the body ever make V name a different object than its initialiser?
  ;; (set! V INIT) is the redundant self-assignment the FFT benchmark writes
  ;; and leaves V an alias; (set! V SOMETHING-ELSE) would not.
  ;;[ja] 本体 expr の中に、変数 v を初期化子 init 以外のものに付け替える
  ;;[ja] set! があるかを返す。(set! v init) という自己代入は別名関係を
  ;;[ja] 保つので数えない。参照束縛にしてよいかの判定に使う。
  (define (set!-repoints? expr v [init set!-repoints?]) ; INIT: by default nothing that a program has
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
        [`(lambda ,_ ...) (not (sexp-has? e names))]
        [`(set! ,x ,val)
         (and (not (memq x names))
              (not (and (sexp-has? val names) (container-type? (vtype x))))
              (walk val))]
        ;; a write into the row or the array, or the row handed to anything
        ;; but arithmetic and the reads, ends it
        [`(,(or 'vector-set! 'vector-fill!) ,tgt ,rest ...)
         (and (not (sexp-has? tgt names)) (andmap walk rest))]
        [`(,(? symbol? f) ,args ...)
         #:when (and (not (memq f '(vector-ref vector-length + - * / quotient remainder
                                    modulo min max abs sqrt exp log expt floor
                                    = < > <= >= not and or if when unless cond begin
                                    let let* do display newline)))
                     (ormap (lambda (a) (and (pair? a) (eq? (car a) 'vector-ref)
                                             (sexp-has? a names)))
                            args))
         #f]
        [(? pair?) (and (walk (car e)) (let tail ([r (cdr e)])
                                         (cond [(pair? r) (and (walk (car r)) (tail (cdr r)))]
                                               [(null? r) #t]
                                               [else (walk r)])))]
        [_ #t])))
  (define (guarded bs names)
    (for/list ([b bs] #:when (and (pair? b) (pair? (cdr b)) (symbol? (car b))
                                  (sexp-has? (cadr b) names)
                                  (container-type? (vtype (car b)))))
      (car b)))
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
  ;; The top-level names the function being written mentions, as C++ spells
  ;; them.  (let ((c 2.0)) ..) is written without a block, and one spelled
  ;; like these would still be there after its let, where c is the
  ;; top-level one again: they count as declared everywhere, so that such
  ;; a let gets its block.
  ;;[ja] 書いている関数が触れるトップレベルの名前。let は普通ブロックなしで出すので、
  ;;[ja] 同じ綴りの局所変数は let のあとも残り、大域のほうの読み書きがそちらに行ってしまう。
  ;;[ja] どこでも宣言済みとみなして、そういう let は { } で囲む。
  (define names-outside '())
  ;; thunk emits the inside of a C++ block of its own ({ .. } of a
  ;; branch or of a loop body): names declared outside may be declared
  ;; again there, except the ones in keep (a for's own variables), and
  ;; what it declares is gone when it closes.
  (define (in-c-block thunk [keep '()])
    (let ([saved fn-declared])
      (set! fn-declared (append keep names-outside))
      (let ([r (with-code-after '() thunk)])
	(set! fn-declared saved)
	r)))
  (define (with-fn-declared params thunk)
    (let ([saved fn-declared])
      (set! fn-declared
	    (let loop ([p params])
	      (cond [(pair? p) (cons (cname (car p)) (loop (cdr p)))]
		    [(symbol? p) (list (cname p))]
		    [else names-outside])))
      (let ([r (with-code-after '() thunk)])
	(set! fn-declared saved)
	r)))
  ;; What follows in the C++ block being written.  A let whose name means
  ;; another variable there, one of a block around or a closure's, gets a
  ;; block of its own, for the name to end with it.
  ;;[ja] 書いている C++ のブロックで、この後に続く文。let の名前が後ろの文では別の変数(外側の
  ;;[ja] ブロックやクロージャの変数)を指すとき、その let を { } で囲む。囲まないと内側の変数が
  ;;[ja] 残っていて、後ろの読み書きがそちらに行ってしまう。
  (define code-after '())
  (define (with-code-after es thunk)
    (let ([saved code-after])
      (set! code-after es)
      (let ([r (thunk)])
	(set! code-after saved)
	r)))
  (define (another-after? cnames)
    (and (mentions-cname? code-after cnames)
	 (ormap (lambda (v) (member (cname v) cnames)) (sexp-free-var (cons 'begin code-after)))
	 #t))
  (define (cstats es last-stat)		; the statements ES, the last one by LAST-STAT
    (match es
      [(list e) (last-stat e)]
      [(cons e more)
       (let ([text (with-code-after (append more code-after) (lambda () (cstat-semi e)))])
	 (str-a text (cstats more last-stat)))]
      ['() ""]))
  ;; What the definitions of a body name is declared in its block, too; a
  ;; name that the block has already, a parameter's, is another variable's
  ;; in Scheme, and the new one gets another name.
  ;;[ja] 本体の define の名前も、そのブロックで宣言される。仮引数などと同じ名前なら改名する。
  (define (declare-defined! body)
    (for ([x (defined-names body)] #:unless (hash-ref defines-named x #f))
      (when (member (cname x) fn-declared) (spell-anew! x))
      (hash-set! defines-named x #t)
      (set! fn-declared (cons (cname x) fn-declared))))
  (define defines-named (make-hasheq))	; a body that is a begin in a begin comes twice
  ;; does e mention a variable that is emitted under one of these names
  (define (mentions-cname? e cnames)
    (cond [(symbol? e) (and (member (cname e) cnames) #t)]
	  [(pair? e) (or (mentions-cname? (car e) cnames) (mentions-cname? (cdr e) cnames))]
	  [else #f]))
  ;;;; One vector under two names.  (let ((d a)) ..), (let ((d (if c a b))) ..)
  ;;;; and a loop's variable that is a, then b, name vectors that are there
  ;;;; already.  Declared by value d would be a copy, and what is written
  ;;;; through one name would not be seen through the other.  So a let's name
  ;;;; is a reference; a view -- the runtime's span or cspan -- where one of
  ;;;; the vectors is a view itself, as a parameter or a capture of run-time
  ;;;; length is; and a loop's variable is always a view (ref, for an array
  ;;;; of constant length), which can be given another vector at every step.
  ;;;; A vector the expression makes, (if c a (make-vector n 0.0)), goes into
  ;;;; a variable beside the name, d_made, and the name is that one's.
  ;;[ja] 1 本のベクタに 2 つの名前が付く形。値で宣言すると写しになり、片方への書き込みが
  ;;[ja] もう片方から見えない。let の名前は参照で、仮引数のようにビュー(span / cspan)で
  ;;[ja] 受けたベクタが混じるときはビューで宣言する。ループの変数は歩ごとに別のベクタを
  ;;[ja] 指すのでいつもビュー(定数長の配列は ref)。式の中で新しく作るベクタは、名前の隣の
  ;;[ja] 変数 d_made に入れてからそれを指す。

  ;; The variables declared as views in the function being written.
  (define view-names (hasheq))
  (define (view-name? x) (hash-ref view-names x #f))
  (define (view! x) (set! view-names (hash-set view-names x #t)))
  (define (with-views names thunk)
    (let ([outside view-names])
      (set! view-names (for/hasheq ([x names]) (values x #t)))
      (let ([r (thunk)])
	(set! view-names outside)
	r)))
  (define (view-text? declaration) (regexp-match? #px"^ *scm2cpp::(c?span|ref)<" declaration))
  ;; the view type for a vector of the type T: #f where it has none
  (define (view-type t read-only?)
    (cond [(vector-of-match t)
	   => (lambda (m) (c-includes-add "\"scm2cpp.hpp\"")
		      (format "scm2cpp::~a<~a>" (if read-only? "cspan" "span") (cadr m)))]
	  [(regexp-match? #rx"^std::array<" t)
	   (c-includes-add "\"scm2cpp.hpp\"")
	   (format "scm2cpp::ref<~a~a>" (if read-only? "const " "") t)]
	  [else #f]))
  (define (value-cpptype x) (int64-elem (orgn x) (sexp->cpptype x)))
  ;; THUNK's text, what is made in it for X with X's elements
  (define (made-for x thunk)
    (parameterize ([int64-now (or (int64-now) (and (memq (orgn x) int64-elem-names) #t))]) (thunk)))

  ;; The arms of E: the expressions its value comes from.  One that is a
  ;; variable, in a box or not, or a row, (vector-ref P i), names a vector
  ;; that is there; any other makes one.
  (define (vector-arms e)
    (match (as-ifs e)
      [`(if ,_ ,a ,b) (append (vector-arms a) (vector-arms b))]
      [`(begin ,_ ... ,x) (vector-arms x)]
      [x (list x)]))
  (define (as-ifs e)
    (match e
      [`(cond (,_ ,es ..1)) `(begin ,@es)]
      [`(cond (,c ,es ..1) ,rest ..1) #:when (not (memq '=> es)) `(if ,c (begin ,@es) (cond ,@rest))]
      [_ e]))
  (define (late-arms? e)			; does one stand after statements?
    (match (as-ifs e)
      [`(if ,_ ,a ,b) (or (late-arms? a) (late-arms? b))]
      [`(begin ,ss ... ,x) (or (pair? ss) (late-arms? x))]
      [_ #f]))
  (define (names-vector? arm) (match arm [(or (? symbol?) `(vector-ref ,_ ,_) `(scm2cpp-unbox ,_)) #t] [_ #f]))
  (define (functions-of-several-types? e)
    (define arms (vector-arms e))
    (and (pair? (cdr arms))
	 (or (ormap (lambda (a) (and (symbol? a) (function-object? a))) arms)
	     (and (andmap (lambda (a) (and (symbol? a) (hash-ref top-function-forms a #f))) arms)
		  (pair? (cdr (remove-duplicates (map funtype-cpp arms))))))))
  ;; ... but (do ((x a y) (y b x) ..) ((= k n) x) ..) gives a's vector or b's,
  ;; and C++ a copy
  (define (hidden-names arm)
    (if (or (names-vector? arm) (not (pair? arm)))
	'()
	(let ([own (names-bound-in arm)])
	  (remove-duplicates
	   (append-map (lambda (n) (remq* own (alias-roots n current-top-fn))) (value-names arm))))))
  ;; E, its arms as LEAF writes the text of a named one, which is
  ;; (HOLDER = TEXT) for one that is made, T the vector's type; with no
  ;; holder that one lives to the end of the statement, so what stands before
  ;; it, (begin S .. ARM), is a closure called for itself: one that gave the
  ;; vector would have it no more.  An arm that is all of E is written plainly.
  (define (carms e leaf holder t)
    (define (arm x)
      (cond [(names-vector? x) (cexp x)]
	    [holder (cmade holder (cexp-typed x t))]
	    [else (format "scm2cpp::lv(~a)" (cuda-argument x (cexp-typed x t #f)))]))
    (define (choice e inside?)
      (match (as-ifs e)
	[`(if ,c ,a ,b)
	 (format (if inside? "( (~a) ? ~a : ~a )" "(~a) ? ~a : ~a") (cexp c) (choice a #t) (choice b #t))]
	[`(begin ,x) (choice x inside?)]
	[`(begin ,ss ... ,x) (format "([&]{ ~a; }(), ~a)" (cexp-statements ss) (choice x #t))]
	[x (leaf (arm x))]))
    (match (as-ifs e)
      [`(,(or 'if 'begin) ,_ ,_ ,_ ...) (choice e #f)]
      [`(begin ,x) (carms x leaf holder t)]
      [x (arm x)]))
  ;; --cuda: the array may sit where a dead one's mirror is
  (define (cmade holder text)
    (if (and (cuda-mode?) (not in-cuda-kernel))
	(begin (c-includes-add "\"scm2cpp-cuda.hpp\"")
	       (format "(~a = ~a, scm2cpp::cu::fresh(~a), ~a)" holder text holder holder))
	(format "(~a = ~a)" holder text)))

  ;; E where the vector itself is wanted -- returned, copied, put into a
  ;; slot, given to a variable that keeps it: a view gives a copy.  NEW?:
  ;; a vector of its own in any case, also where a reference would take it.
  (define (cowned e [new? #f])
    (define (shows-view? e) (ormap (lambda (a) (and (symbol? a) (view-name? a))) (vector-arms e)))
    (define (own e)
      (match (as-ifs e)
	[(? symbol? x) #:when (view-name? x) (format "scm2cpp::copied(~a)" (cname x))]
	[`(if ,c ,a ,b) (format "( ( ~a ) ? (~a) : (~a) )" (cexp c) (own a) (own b))]
	[`(begin ,x) (own x)]
	[`(begin ,ss ... ,x) (format "([&]{ ~a; return ~a; }())" (cexp-statements ss) (own x))]
	[_ (cexp e)]))
    (cond [(shows-view? e) (own e)]
	  [new? (c-includes-add "\"scm2cpp.hpp\"") (format "scm2cpp::copied(~a)" (cexp e))]
	  [else (cexp e)]))

  ;; The length of each of the vectors ES, a number; 'open where none has a
  ;; constant one; #f where they differ.
  (define (one-length es)
    (define (length-of e) (match (expr->type e) [`(make-vector ,(? number? n) ,_) n] [`(vector ,es ...) (length es)] [_ 'open]))
    (match (remove-duplicates (map length-of es)) [(list n) n] [_ #f]))
  ;; E, a choice between vectors that are there and ones made on the spot,
  ;; between views and others, or between vectors of several lengths, or
  ;; with an arm that does something first: no operands of C++'s ?: as they
  ;; stand.  Written as a use of the vector takes it, or #f where E is none.
  ;; A table is chosen without a copy, too, which something else may write
  ;; meanwhile, and a list or a tuple where the function takes it to WRITE
  ;; it, or may.
  (define (cmixed e t written?)
    (define arms (if (and (pair? e) (memq (car e) '(if cond begin))) (vector-arms e) '()))
    (define named (filter names-vector? arms))
    (define views (filter (lambda (a) (and (symbol? a) (view-name? a))) named))
    (define several-lengths? (and (pair? arms) (not (one-length arms))))
    (define made-or-late? (or (< (length named) (length arms)) (late-arms? e)))
    (define (by-reference) (format "( ~a )" (carms e values #f t)))
    (cond [(or (null? named) (null? (cdr arms))) #f]
	  [(not (vector-type? t))
	   (and made-or-late? (container-type? t) (or written? (eq? (car t) 'hash)) (by-reference))]
	  [(or made-or-late? (< 0 (length views) (length arms)) several-lengths?)
	   ;; a parameter of run-time length is a view, and takes any arm by it, of whatever length
	   (let* ([c (cpptype (if several-lengths? `(make-vector unsized ,(last t)) t))]
		  [v (and (or (pair? views) (vector-of-match c)) (view-type c (not written?)))])
	     (if v (format "( ~a )" (carms e (lambda (s) (format "~a(~a)" v s)) #f t)) (by-reference)))]
	  [else #f]))
  ;; ... as the vector of a vector-ref, vector-set! or vector-length
  (define (cvector e written?)
    (or (and (pair? e) (memq (car e) '(if cond begin))
	     (cmixed e (cond [(findf symbol? (vector-arms e)) => vtype] [else (expr->type e)]) written?))
	(cuda-vectors-in e (if (retyped-arms? e #f #t) (cexp-typed e (expr->type e)) (cexp e)))))

  ;; Is the name A the same vector all through SCOPE: never assigned there,
  ;; nor by a function called there?
  (define (steady-name? a scope)
    (and (not (set!-repoints? scope a))
	 (not (and (for/or ([f (remove-duplicates (flatten-symbols scope))])
		     (memq a (hash-ref fn-globals-written f '())))
		   (for/or ([(f d) top-function-forms]) (set!-repoints? d a))))))
  ;; is the vector in the box B, or what is in it, written in SCOPE?
  (define (box-written? b scope)
    (let walk ([e scope])
      (match e
	[`(,(or 'vector-set! 'vector-fill! 'scm2cpp-set-box!) ,t ,_ ...) #:when (sexp-has? t (list b)) #t]
	[`(,(? symbol? f) ,args ...)
	 #:when (hash-ref mutation-summary f #f)
	 (or (for/or ([i (hash-ref mutation-summary f)])
	       (and (< i (length args)) (sexp-has? (list-ref args i) (list b))))
	     (ormap walk args))]
	[(? pair?) (or (walk (car e)) (walk (cdr e)))]
	[_ #f])))
  ;; ... and what is in the box B: nothing assigns it, or SCOPE does not,
  ;; nor hands the box on, nor calls a function that is not the program's
  ;; own; one that SCOPE makes, a loop too, does what stands there
  (define (steady-box? b scope)
    (define made-there (names-bound-in (cons 'begin scope)))
    (define (assigned? e)
      (match e
	[`(scm2cpp-set-box! ,(== b) ,_) #t]
	[(cons x y) (or (assigned? x) (assigned? y))]
	[_ #f]))
    (define (used? e)			; ... other than for what is in it
      (match e
	[`(scm2cpp-unbox ,(== b)) #f]
	[(cons x y) (or (used? x) (used? y))]
	[_ (eq? e b)]))
    (or (not (assigned? (cons (hash-ref top-function-forms current-top-fn #f) top-other-forms)))
	(not (or (used? scope)
		 (for/or ([x (remove-duplicates (flatten-symbols scope))] #:unless (memq x made-there))
		   (match (vtype x) [`(lambda ,_ ...) (not (or (hash-has-key? mutation-summary x) (goes-through? x)))] [_ #f]))))))
  (define (goes-through? x)		; a builtin that calls what it is given, and nothing else
    (and (memq x '(map for-each vector-map vector-for-each)) (not (hash-ref top-function-forms x #f))))
  ;; X has a copy of the vector NAMED names, where Scheme has one vector.
  ;; That is the same unless SCOPE writes it under either name, or it is a
  ;; list, which nothing writes, of numbers or of vectors in boxes.
  (define (warn-copied x named scope)
    (when (copy-matters? x named scope)
      (eprintf "warning: ~a is a copy of ~a, one vector in Scheme: a name of the two is given another vector, or the row is replaced, or C++ has no reference to it, and one of them is written: the results can differ~n"
	       (cname x) (vectors-said named))))
  (define (copy-matters? x named scope)
    (define (never-written? t) (and (list-type? t) (andmap (lambda (e) (or (in-box? e) (not (container-type? e)) (never-written? e))) (cdr t))))
    (let ([e `(begin ,@(if (never-written? (vtype x)) '() scope))])
      (define by-calls			; the top-level variables written by what SCOPE calls
	(append-map (lambda (f) (hash-ref fn-globals-written f '())) (remove-duplicates (flatten-symbols scope))))
      (and (sexp-has? e (list x))
	   (or (writes? e x)
	       (ormap (lambda (n)
			(match n
			  [`(scm2cpp-unbox ,b) (box-written? b scope)]
			  [_ (let ([r (vref-root n)])
			       (and (symbol? r)
				    (or (writes? e r) (ormap (lambda (y) (memq y by-calls)) (alias-roots r current-top-fn)))))]))
		      named)))))
  (define (vectors-said named)
    (string-join (map (lambda (n)
			(match n
			  [(or (? symbol? x) `(scm2cpp-unbox ,(? symbol? x))) (cname x)]
			  [`(scm2cpp-unbox ,x) (format "what ~a gives" (cexp x))]
			  [_ (format "a row of ~a" (cexp (vref-root n)))]))
		      (remove-duplicates named))
		 " or "))
  ;; E, given to the variable X of a loop that is a function object, as an
  ;; argument: a vector, a list or a table that is there already, and
  ;; that stays X's only as long as BODY, where X is used, gives the place no
  ;; other one.  C++ has the old one no more, and X a copy, as where a
  ;; statement binds it.  (What is put into X itself is of a smaller type.)
  ;;[ja] 関数オブジェクトになるループの引数に渡すベクタ・リスト・表。本体がその場所に別のものを入れるなら、
  ;;[ja] 文の位置の let と同じように写しを渡す(ビューのままでは解放済みのメモリを読む)。
  (define (kept-for x e body)
    (define (nesting t)
      (match t
	[`(scm2cpp-box ,t) (nesting t)]
	[(or `(,(or 'make-vector 'make-list) ,_ ,t) `(hash ,_ ,t)) (+ 1 (nesting t))]
	[`(,(or 'vector 'list) ,ts ...) (+ 1 (apply max 0 (map nesting ts)))]
	[_ 0]))
    (define (elements-like-x? a) (let ([t (elem-type-of a)]) (and t (container-type? t) (>= (nesting t) (nesting (vtype x))))))
    (define replaced
      (if (own-container? (vtype x)) (filter (lambda (a) (place-replaced? a body current-top-fn elements-like-x?)) (vector-arms e)) '()))
    (define rows (filter names-vector? replaced))
    (cond [(null? replaced) e]
	  [else (when (pair? rows) (warn-copied x rows (without-replacing rows body)))
		`(vector-copy ,e)]))
  ;; BODY, but for what puts another vector at the places ROWS
  (define (without-replacing rows body)
    (let walk ([s body])
      (match s
	[`(quote ,_) s]
	[`(set! ,y ,v) #:when (memq y rows) (walk v)]
	[`(,(or 'vector-set! 'vector-fill!) ,a ,es ...)
	 #:when (ormap (lambda (r) (and (eq? (vref-root a) (vref-root r)) (<= (+ 1 (vref-depth a)) (vref-depth r)))) rows)
	 `(begin ,@(map walk es))]
	[(cons a b) (cons (walk a) (walk b))]
	[_ s])))
  (define loop-scopes (make-hasheq))	; a loop that is a function object -> (its variables . its body)
  (define (kept-for-loop f i e)		; ... the argument I of a call of F
    (match (and (symbol? f) (hash-ref loop-scopes f #f))
      [(cons xs body) #:when (< i (length xs)) (kept-for (list-ref xs i) e body)]
      [_ e]))
  ;; E, handed to a function that writes it, is the value of a loop: one of
  ;; the vectors the loop was given, in C++ a copy
  (define (warn-copied-argument e)
    (for ([a (vector-arms e)])
      (let ([hidden (hidden-names a)])
	(when (pair? hidden)
	  (eprintf "warning: an argument that is written is a copy of ~a, one vector in Scheme: the write does not reach it~n"
		   (vectors-said hidden))))))

  ;; Is A, a vector's name or a row that a let gives the name V, the same vector all through BODY?
  (define (stays-its? v a body)
    (match a
      [(? symbol?) (steady-name? a body)]
      [`(scm2cpp-unbox ,b) (steady-box? b body)]
      [_ (row-alias-ok? v a body)]))
  ;; The declaration of V, bound by a let to the vector INIT names, or to
  ;; one of several by a test; #f: V has a vector of its own, or is a row
  ;; or a whole vector that clet-binding-plain gives a reference to.
  (define (name-of-vector v init body)
    (define arms (vector-arms init))
    (define named (filter names-vector? arms))
    (define made (filter (lambda (a) (not (names-vector? a))) arms))
    (define t (value-cpptype v))
    (define (written? x) (writes? `(begin ,@body) x))
    (define (kept? a) (stays-its? v a body))
    ;; V is a view beside one, and beside a vector of another length than V may have
    (define views? (ormap (lambda (a) (or (and (symbol? a) (view-name? a)) (not (equal? (value-cpptype a) t)))) named))
    (define read-only? (not (written? v)))
    (define holds-vector? (own-container? (vtype v)))
    (when holds-vector?
      (for ([a made]) (let ([hidden (hidden-names a)]) (when (pair? hidden) (warn-copied v hidden body)))))
    (cond
      [(or (not holds-vector?) (null? named)
	   (and (names-vector? init) (not views?) (not (match init [`(scm2cpp-unbox ,_) #t] [_ #f]))))
       #f]
      [(or (if (symbol? init) (set!-repoints? body v init) (set!-repoints? body v)) (not (andmap kept? named)))
       (unless (symbol? init) (warn-copied v named body))
       #f]
      ;; nothing is written, or compared by eq?: a copy is as good
      [(and (pair? made) (not views?) read-only? (not compares?)
	    (not (ormap (lambda (a) (match a [`(scm2cpp-unbox ,b) (box-written? b body)] [_ (written? (vref-root a))])) named)))
       #f]
      [(and views? (not (view-type t read-only?))) #f]
      [else
       (define type (if views? (view-type t read-only?) (format "~a~a &" (if read-only? "const " "") t)))
       (define holder (and (pair? made) (str-a (cname v) "_made")))
       (when holder (set! let-holders (cons (format "~a ~a" t holder) let-holders)))
       (when views? (view! v))
       (format "~a ~a = ~a" type (cname v)
	       (if (symbol? init)
		   (cexp init)
		   (made-for v (lambda ()
				 (carms init (if views? (lambda (s) (format "~a(~a)" type s)) values) holder (vtype v))))))]))
  (define compares? (sexp-has? expr-org '(eq? eqv?)))	; does the program ask whether two vectors are one?
  ;; what the names of a let being written keep the vectors made for them in
  (define let-holders '())
  (define (with-let-holders thunk)	; -> (THUNK's value . the declarations of the holders)
    (let ([outside let-holders])
      (set! let-holders '())
      (let* ([r (thunk)] [holders (apply str-a (map (lambda (h) (str-a h ";")) (reverse let-holders)))])
	(set! let-holders outside)
	(cons r holders))))

  ;; The variables XS of a loop, ESS the values each is given, the first and
  ;; then the steps: those that are views, as an alist  x -> (type . holder).
  ;; They are where one of them is given a vector from outside the loop, two
  ;; may come to have the same one, or a step writes one that is handed on.
  ;; Any other vectors that the loop makes and hands from one variable to
  ;; another are held by value, as is everything where a name does not stay
  ;; one vector's.
  ;; SCOPE: the forms the loop evaluates.  OR-NOT?: the answer is #f where
  ;; a copy would make a difference; it is said to the user otherwise.
  (define (loop-views xs ess scope #:or-not? [or-not? #f])
    (define (given x) (list-ref ess (index-of xs x eq?)))
    (define (arms x) (append-map vector-arms (given x)))
    (define (inner? a) (and (symbol? a) (memq a xs) #t))
    (define vectors
      (filter (lambda (x) (and (vector-type? (vtype x)) (view-type (value-cpptype x) #f))) xs))
    (define (exchanging x)		; X and those it gets a vector from or gives one to
      (let grow ([g (list x)])
	(let ([more (filter (lambda (y)
			      (and (not (memq y g))
				   (ormap (lambda (x) (or (memq y (arms x)) (memq x (arms y)))) g)))
			    vectors)])
	  (if (null? more) g (grow (append g more))))))
    (define (next-arms x) (if (null? (cdr (given x))) (list x) (append-map vector-arms (cdr (given x)))))
    (define (meet? g)			; is one variable's vector the next one of two?
      (for*/or ([x g] [y g] #:unless (eq? x y)) (ormap (lambda (a) (and (inner? a) (memq a (next-arms y)) #t)) (next-arms x))))
    (define (steps x) (remq x (cdr (given x)))) ; (a variable that is its own next value has no step)
    (define (written-at-a-step? g)
      (and (for/or ([x g]) (ormap inner? (append-map vector-arms (steps x))))
	   (for*/or ([y xs] [s (steps y)] [x g]) (writes? s x))))
    (define (can-be-view? x)
      (and (not (set!-repoints? scope x))
	   (for/and ([a (arms x)])
	     (cond [(inner? a) #t]
		   [(symbol? a) (steady-name? a scope)]
		   [(match a [`(scm2cpp-unbox ,b) b] [_ #f]) => (lambda (b) (steady-box? b scope))]
		   [(names-vector? a) (row-alias-ok? x a scope)]
		   [else (null? (hidden-names a))]))
	   ;; one made at a step takes the place of the one before, which no
	   ;; other variable may have, or read after that
	   (or (andmap names-vector? (append-map vector-arms (cdr (given x))))
	       (for/and ([y xs] #:unless (eq? y x)) (not (sexp-has? (cdr (given y)) (list x)))))))
    (let loop ([todo vectors] [views '()])
      (if (null? todo)
	  views
	  (let* ([g (exchanging (car todo))]
		 [rest (filter (lambda (x) (not (memq x g))) todo)]
		 [outside (filter (lambda (a) (and (names-vector? a) (not (inner? a)))) (append-map arms g))])
	    (cond
	      [(and (null? outside) (not (meet? g)) (not (written-at-a-step? g))) (loop rest views)]
	      [(andmap can-be-view? g)
	       ;; under its own name, or that of a variable it is given to
	       (define written
		 (let grow ([w (filter (lambda (x) (writes? `(begin ,@scope) x)) g)])
		   (define more (filter (lambda (y) (and (not (memq y w)) (ormap (lambda (x) (memq y (arms x))) w))) g))
		   (if (null? more) w (grow (append more w)))))
	       (loop rest
		     (append (map (lambda (x)
				    (cons x (cons (view-type (value-cpptype x) (not (memq x written)))
						  (and (not (andmap names-vector? (arms x))) (str-a (cname x) "_made")))))
				  g)
			     views))]
	      [else
	       (define copies
		 (for/list ([x g])
		   (cons x (filter (lambda (a) (and (names-vector? a) (not (eq? a x)))) (append (arms x) (append-map hidden-names (arms x)))))))
	       (define matter (filter (lambda (c) (and (pair? (cdr c)) (copy-matters? (car c) (cdr c) scope))) copies))
	       (unless or-not? (for ([c matter]) (warn-copied (car c) (cdr c) scope)))
	       (if (and or-not? (pair? matter)) #f (loop rest views))])))))
  ;; what the loop VIEWS is for gives X: E, its first value or a step
  (define (cloop-value views x e)
    (match (assq x views)
      [#f (cresult e (vtype x))]
      [(list* _ type holder)
       (if (symbol? e)
	   (cexp e)
	   (made-for x (lambda () (carms e (lambda (s) (format "~a(~a)" type s)) holder (vtype x)))))]))
  (define (cloop-type views x) (match (assq x views) [#f (sexp->cpptype x)] [(list* _ type _) type]))
  (define (cloop-holders views)		; their declarations, before the loop
    (apply str-a (for/list ([v (reverse views)] #:when (cddr v)) (format "~a ~a;" (value-cpptype (car v)) (cddr v)))))

  (define (clet-binding v init body)
    (when (parallel-mode? "thrust" "gpu")
      (hash-set! device-vars v
		 (let by-element? ([e body])
		   (match e
		     [`(quote ,_) #t]
		     [(? symbol?) (not (eq? e v))]
		     [(or `(,(or 'lambda 'delay 'make-promise) ,_ ...) `(define (,_ ...) ,_ ...) `(let ,(? symbol?) ,_ ...)) ; an object may have it
		      (not (sexp-has? e (list v)))]
		     [`(,(or 'vector-ref 'vector-set! 'vector-length) ,(== v eq?) ,rest ...) (andmap by-element? rest)]
		     [(? pair?) (and (by-element? (car e)) (by-element? (cdr e)))]
		     [_ #t]))))
    (or (name-of-vector v init body)
	(cuda-declared v (clet-binding-plain v init body))))
  ;; the declaration of V, the function object that INIT is
  (define (cobject-named v init)
    (clambda (lambda-itself init) v v #false #:copies? #t))
  (define (clet-binding-plain v init body)
    (cond
      [(names-object? v init) (cobject-named v init)]
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v))
            (ref-chain-root init)
            (read-only-in? body (list v (ref-chain-root init))))
       (format "const ~a & ~a = ~a" (sexp->cpptype v) (cname v) (cexp init))]
      ;; written through, or handed on: the array's own row, as in Scheme
      ;; (const when nothing writes through it)
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v))
            (row-alias-ok? v init body))
       (format "~a~a & ~a = ~a"
               (if (writes? `(begin ,@body) v) "" "const ")
               (sexp->cpptype v) (cname v) (cexp init))]
      [(and (pair? init) (eq? (car init) 'vector-ref)
            (container-type? (vtype v)))
       ;; (an array that a table or a list has, and not in a box, is not
       ;; written, held-vectors.scm: a copy is as good)
       (unless (pair? (vref-root init)) (warn-copied v (list init) (without-replacing (list init) body)))
       (cexp `(define ,v ,init))]
      ;; The other name is assigned in the scope -- the swap
      ;; (let ((t a)) (set! a b) (set! b t)) -- so a reference to it
      ;; would see the new contents: the copy is what t must keep.
      [(and (symbol? init)
	    (container-type? (vtype v))
	    (set!-repoints? body init))
       (cexp `(define ,v ,init))]
      [(and (symbol? init)
	    (container-type? (vtype v))
	    (not (set!-repoints? body v init)))
       (format "~a~a & ~a = ~a" (if (writes? `(begin ,@body) v) "" "const ") (sexp->cpptype v) (cname v) (cexp init))]
      ;; (one that is given another vector later is a copy, where that is as
      ;; good, held-vectors.scm)
      [else (cexp `(define ,v ,init))]))

  ;;;; ---- named lets that are loops ----
  ;;;; A named let that asks for its next round only at the end of one
  ;;;; (next-rounds, rewrite-cxx.scm) is a loop in C++, too.  Its variables are
  ;;;; declared before it, and a next round is no more than their next values:
  ;;;;
  ;;;;   (let loop ((i 0) (r '()))              scm2cpp::list<double> r = {};
  ;;;;     (cond ((= i n) r)                    for (std::int64_t i = 0; i < n; i += 1) {
  ;;;;           ((f i) (loop (+ i 1)             if (f(i)) { r = cons(g(i), r); }
  ;;;;                        (cons (g i) r)))  }
  ;;;;           (else (loop (+ i 1) r))))      return r;
  ;;;;
  ;;;; A variable that changes by the same step in every round, and that nobody asks for
  ;;;; when the loop is over, is in the head of a for; a loop without one is a while.
  ;;;; (One whose other variables are numbers is a do by now, counted-loops.scm.)
  ;;;; The end of the loop is a return where the function ends with it, and a
  ;;;; break where nobody asks for its value.  In the middle of an expression, a
  ;;;; loop with one end stands before the statement that asks for its value (see
  ;;;; below), and any other in a closure called on the spot, from which it returns.  A loop
  ;;;; in the last place of a round may go on with the loop around it: (outer (+ i
  ;;;; 1)) gives the variables of that one their next values, and a break leaves
  ;;;; the inner one.  Whatever is no such loop, or has a variable that would have
  ;;;; a copy of a vector where one is written, is a function object that calls
  ;;;; itself (clambda).
  ;;[ja] 名前付き let のうち、次の回を求める呼び出しが必ず回の最後にあるものは、C++ でもループにする。変数を
  ;;[ja] ループの前で宣言し、次の回は変数へ次の値を入れるだけにする。ループの終わりは、関数の末尾なら return、
  ;;[ja] 値を使わない文なら break になる。どの回でも同じ歩みで変わり、終わったあと誰も使わない変数(添字)があれば
  ;;[ja] for、なければ while(ほかの変数が数だけのループは、counted-loops.scm がもう do にしている)。式の途中の
  ;;[ja] ものは、終わりが 1 つなら値を使う文の前に書き(後述)、そうでなければその場で呼ぶクロージャに入れて、
  ;;[ja] そこから return する。内側のループの回の最後から外側のループの次の回へ進むときは、外側の変数に値を入れて
  ;;[ja] break で内側を抜ける。この形でないもの、書き込みのあるベクタの写しを変数が持つことになるものは、自分を
  ;;[ja] 呼ぶ関数オブジェクトのまま。
  ;;
  ;; A loop as it is written: its NAME and its variables, XS; those that a round
  ;; CHANGES; those of them that are VIEWS (loop-views); OWN, the names of a round
  ;; for what it makes, which the next one may have for good; REFS, its other names
  ;; for vectors, lists and so on: C++ references, to what a variable has as well;
  ;; SECOND, y -> x, those that are another name for x and no more.
  (struct turn (name xs changed views own refs second))
  (define turns '())			; the loops that the round being written may go on with, the innermost first
  (define turns-end 'break)		; what ends them: 'break; 'return, a value of any type; 'truth, one that may be #t or #f
  (define (with-turns ts end thunk)
    (let ([around turns] [around-end turns-end])
      (set! turns ts)
      (set! turns-end end)
      (let ([r (thunk)])
	(set! turns around)
	(set! turns-end around-end)
	r)))

  ;; How the text of E is left, which stands at the end of a round of the loops OPEN (by name, the
  ;; innermost first) that END ends: 'next, it comes to its own end, and the innermost goes on;
  ;; 'break, it leaves that one; 'return; 'no, C++ has no word for it.
  (define (exits e open end)
    (define (at-end e) (exits e open end))
    (match e
      [`(,(? symbol? f) ,_ ...) #:when (memq f open) (match (index-of open f eq?) [0 '(next)] [1 '(break)] [_ '(no)])]
      [(? (lambda (e) (not (sexp-has? e open))))
       (cond [(not (eq? end 'break)) '(return)] [(null? open) '()] [(null? (cdr open)) '(break)] [else '(no)])]
      [(or `(begin ,_ ... ,l) `(let (,_ ...) ,_ ... ,l) `(do ,_ (,_ ... ,l) ,_ ...)) (at-end l)]
      [`(if ,_ ,as ...) (append (if (null? (cdr as)) (at-end '(void)) '()) (append-map at-end as))]
      [`(,(or 'when 'unless) ,_ ... ,l) (append (at-end '(void)) (at-end l))]
      [`(,(or 'or 'and) ,_ ... ,l) (append (if (eq? end 'return) '(no) (at-end '(void))) (at-end l))]
      [`(cond (,cs ,_ ... ,ls) ...) (append (if (eq? (last cs) 'else) '() (at-end '(void))) (append-map at-end ls))]
      [`(let ,(? symbol?) ,_ ,_ ...) (cdr (loop-way e open end))]))
  ;; ... that of the loop E there, or of one by itself, OPEN being '(): (HEAD . exits), HEAD as
  ;; loop-head has it, or #f for while (true): a break is not to come to what stands after the loop,
  ;; and what brings an array back for the test (--cuda) stands before that in each round.
  (define (loop-way e open end)
    (match-define `(let ,f ,_ ,es ...) e)
    (define (inside e) (exits e (cons f open) end))
    (define (seen-outside xs) (append (if (and (memq 'break xs) (pair? open)) '(next) '()) (filter (lambda (x) (memq x '(return no))) xs)))
    (define head (match (loop-head f es) [(and h (list test _ _)) (and (cuda-idle? test) h)] [_ #f]))
    (define rest-exits (and head (inside (caddr head))))
    (cond [(and head (or (not (memq 'break rest-exits)) (and (null? open) (idle? (cadr head)))))
	   (cons head (append (seen-outside rest-exits) (exits (cadr head) open end)))]
	  [else (cons #f (seen-outside (inside (block-of es))))]))
  ;; The loop E, and the loops in the last place of its rounds that go on with one around them
  (define (nest-of e)
    (define (at-end e open)
      (match e
	[(? (lambda (e) (not (sexp-has? e open)))) '()]
	[`(let ,(? symbol? f) ,_ ,_ ... ,l) (cons e (at-end l (cons f open)))]
	[(or `(,(or 'begin 'when 'unless 'or 'and) ,_ ... ,l) `(let (,_ ...) ,_ ... ,l) `(do ,_ (,_ ... ,l) ,_ ...)) (at-end l open)]
	[`(if ,_ ,as ...) (append-map (lambda (a) (at-end a open)) as)]
	[`(cond (,_ ,_ ... ,ls) ...) (append-map (lambda (l) (at-end l open)) ls)]
	[_ '()]))
    (at-end e (list (cadr e))))
  ;; May the named let E be written as a loop that END ends?
  (define (loop-to-be? e end)
    (and (andmap next-rounds (nest-of e)) (not (memq 'no (cdr (loop-way e '() end)))) (andmap turn-of (nest-of e))))
  ;; ... as what ends it where a value of the type T is wanted, #f where that has no name in C++
  (define (end-for t)
    (cond [(not (and t (spelled-type? t))) #f]
	  [(member (cpptype t) '("bool" "void")) 'truth]
	  [else 'return]))
  ;; ... of the loop E in the middle of an expression; #f where it is a function object there
  (define (closed-loop-type e)
    (define t (match (vtype (cadr e)) [`(lambda ,_ ... ,(? spelled-type? t)) t] [_ Void]))
    (and (loop-to-be? e (end-for t)) t))
  (define (spelled-type? t)		; a type left open has a name where the function is a template by it
    (define text (cpptype t))
    (for/and ([n tvar-names] #:when (regexp-match? (pregexp (string-append "\\b" (regexp-quote n) "\\b")) text)) (and (member n current-template-names) #t)))

  ;; The loop E, a turn; #f where one of its variables is not to be written so.  One that a round
  ;; changes has its value in it, or is a view.  A vector that the round has made is gone when
  ;; the round is over: it goes to the variable for good.  A row of one, or another name for it, can't.
  ;;[ja] ループの変数のうち、回ごとに変わるものは値で持つか、ビューにする。回の中で作ったベクタは回の終わりに
  ;;[ja] 消えるので、次の回の変数へ中身ごと渡す。回の中で作った配列の行などは渡せないので、ループにしない。
  (define (turn-of e)
    (match-define `(let ,f ((,xs ,firsts) ...) ,es ...) e)
    (define calls (next-rounds e))
    (define inside (names-bound-in (block-of es)))
    (define-values (own lasting) (names-of-round es inside))
    (define refs (filter (lambda (y) (and (not (memq y own)) (not (scalar-type? (vtype y))))) inside))
    (define (in-full e)			; E as the analyses are to have it, with what the LASTING names stand for
      (match e
	[`(quote ,_) e]
	[(cons a b) (cons (in-full a) (in-full b))]
	[_ (if (hash-has-key? lasting e) (in-full (hash-ref lasting e)) e)]))
    (define steps-of (let ([full (in-full calls)]) (lambda (i) (map (lambda (as) (list-ref as i)) full))))
    (define second (for/hasheq ([y (hash-keys lasting)] #:when (symbol? (in-full y))) (values y (in-full y))))
    (define changed
      (for/list ([x xs] [i (in-naturals)]
		 #:when (or (ormap (lambda (s) (not (eq? s x))) (steps-of i)) (and (own-container? (vtype x)) (set!-repoints? es x))))
	x))
    (define given (for/list ([x xs] [first firsts] [i (in-naturals)] #:when (memq x changed)) (cons first (map (lambda (s) (own-given s own)) (steps-of i)))))
    (define (stays? a)			; ... the vector that A names, when the round is over
      (match a
	[(? symbol?) (not (memq a inside))]
	[(or `(vector-ref ,_ ,_) `(scm2cpp-unbox ,_)) (not (sexp-has? (vref-root a) inside))]
	[_ #t]))
    (define (one-each? as)		; does each vector of the round's own go to one variable?
      (define taken (append* (for/list ([x xs] [e as] #:when (vector-type? (vtype x))) (remove-duplicates (vector-arms e) eq?))))
      (not (check-duplicates (filter (lambda (a) (memq a own)) taken) eq?)))
    (define (value? x)
      (match (vtype x)
	[(or (? symbol? t) (and `(,(or 'list 'scm2cpp-box 'scm2cpp-stream 'lambda) ,_ ...) t)) (spelled-type? t)]
	[_ #f]))
    (define (vector? x) (vector-type? (vtype x)))
    (define (viewed? x vs)		; or no name of another vector in it
      (or (view-type (value-cpptype x) #f) (andmap (lambda (a) (or (not (names-vector? a)) (memq a changed))) (append-map vector-arms vs))))
    (and (for/and ([x changed] [vs given])
	   (if (vector? x) (and (viewed? x vs) (andmap stays? (append-map vector-arms (cdr vs)))) (value? x)))
	 (andmap one-each? calls)
	 (let* ([views (loop-views changed given es #:or-not? #t)] [this (and views (turn f xs changed views own refs second))])
	   (and this (andmap (lambda (as) (round-steps this as)) calls) this))))
  (define (scalar-type? t) (and (assoc t ctype-alist) #t))
  ;; What the lets of a round, ES, call by the names INSIDE: a list of those that have a vector made there,
  ;; and Y -> what it stands for, a hash, for the names of vectors that stay when the round is over.  Y is
  ;; a reference or a view in C++ (clet-binding), as good as the vector: (loop (+ i 1) row).
  ;;[ja] 回の中の let の名前: その回に作ったものを持つ名前と、回が終わっても残るベクタ(外の配列やその行)を指す名前。
  ;;[ja] 後者は C++ でも参照かビューなので、次の回へそのまま渡せる。
  (define (names-of-round es inside)
    (define own '())
    (define lasting (make-hasheq))
    (define (lasts? a)
      (define gone (filter (lambda (y) (not (hash-has-key? lasting y))) inside))
      (if (symbol? a) (not (memq a gone)) (not (sexp-has? (vref-root a) gone))))
    (define (see! y v [body #f])
      (define arms (vector-arms v))
      (cond [(not (ormap names-vector? arms)) (set! own (cons y own))]
	    [(and body (own-container? (vtype y)) (view-type (value-cpptype y) #f) (not (set!-repoints? body y))
		  (andmap (lambda (a) (and (names-vector? a) (lasts? a) (stays-its? y a body))) arms))
	     (hash-set! lasting y v)]))
    (walk-forms es (lambda (e)
		     (match e
		       [`(let ((,ys ,vs) ...) ,body ...)
			(for ([y ys] [v vs] [k (in-naturals 1)]) (see! y v (append (drop vs k) body)))]
		       [`(define ,(? symbol? y) ,v) (see! y v)]
		       [_ (void)])))
    (values own lasting))
  ;; E, a next value, with a copy of each of the vectors OWN that it may be
  (define (own-given e own)
    (match e
      [(? symbol?) (if (and (memq e own) (vector-type? (vtype e))) `(vector-copy ,e) e)]
      [`(if ,c ,a ,b) `(if ,c ,(own-given a own) ,(own-given b own))]
      [`(begin ,ss ... ,x) `(begin ,@ss ,(own-given x own))]
      [`(cond (,cs ,ss ... ,xs) ...) `(cond ,@(map (lambda (c ss x) `(,c ,@ss ,(own-given x own))) cs ss xs))]
      [_ e]))

  ;; The text of the loop E, which may go on with the loops OPEN around it, ended by END.
  (define (cloop e open end)
    (match-define `(let ,f ((,xs ,firsts) ...) ,es ...) e)
    (define way (car (loop-way e (map turn-name open) end)))
    (define index (and way (index-in-head e way)))	; (I FIRST STEP), for the head of a for
    (define this (let ([t (turn-of e)]) (if index (struct-copy turn t [changed (remq (car index) (turn-changed t))]) t)))
    (match-define (turn _ _ changed views _ _ _) this)
    (names-off-inits! (map list xs firsts))
    (brought-names! (if index (remq (car index) xs) xs))
    (for ([v views]) (view! (car v)))
    (define names (map cname (if index (remq (car index) xs) xs)))
    (match-define (cons declared holders)
      (with-let-holders
       (lambda ()
	 (for/list ([x xs] [first firsts] [k (in-naturals 1)] #:unless (and index (eq? x (car index))))
	   (cond [(not (memq x changed)) (clet-binding x first (append (drop firsts k) es))]
		 [(and (vector-type? (vtype x)) (not (assq x views))) (cexp `(define ,x ,first))]
		 [else (cdeclared x (cname x) (cloop-value views x first) views)])))))
    (define block?
      (and (pair? names)
	   (or (ormap (lambda (c) (member c fn-declared)) names) (another-after? names) (and (null? open) (eq? end 'break) (pair? code-after)))))
    (define (go-on)
      (match (car way)
	[`(not ,c)
	 (define only-end? (andmap (lambda (x) (eq? x 'next)) (exits (caddr way) (cons f (map turn-name open)) end)))
	 (going-on c (if index (cons index (map list changed)) '()) es only-end?)]
	[c (unparenthesized (cexp c))]))
    (define test (and way (in-loop-head xs go-on)))
    (define (round es) (with-turns (cons this open) end (lambda () (begin-inc-dev-lv (in-c-block (lambda () (cstat-round es)) (map cname xs))))))
    (define head
      (match index
	[(list i first step)
	 (in-loop-head (list i) (lambda () (format "for( ~a ; ~a ; ~a )" (cdeclared i (cname i) (cloop-value views i first) views) test (cstep i step))))]
	[_ (format "while (~a)" test)]))
    (define (text)
      (str-a (cloop-holders views) holders (apply str-a (map (lambda (d) (format "~a;~n" d)) declared))
	     (if cuda-sync-active (cuda-calls "fresh" (filter cuda-new-array? (filter (lambda (x) (not (assq x views))) changed))) "")
	     (if way
		 (str-a (format "~a ~a~n" head (in-braces (round (caddr way))))
			(with-turns open end (lambda () (keep-pre-cexp (lambda () (cstat-round (cadr way)))))))
		 (format "while (true) ~a" (in-braces (round (block-of es)))))))
    (cond [block? (in-braces (in-c-block text names))]
	  [else (set! fn-declared (append names fn-declared)) (str-a "\n" (text))]))
  ;; The index of the loop E, which goes on by the first of WAY and ends with the second
  (define (index-in-head e way)
    (match-define `(let ,f ((,xs ,firsts) ...) ,es ...) e)
    (index-among xs firsts (next-rounds e) (car way) (cadr way) es))
  ;; ... of a do of several variables that needs no temporary for its steps
  (define (index-of-do bindings pred E)
    (define steps (map (lambda (b) (if (pair? (cddr b)) (caddr b) (car b))) bindings))
    (and (pair? bindings) (pair? (cdr bindings))
	 (or (not (steps-cross? bindings)) (steps-in-order (stepped-of bindings)))
	 (match (index-among (map car bindings) (map cadr bindings) (list steps) (car pred) (cdr pred) (append steps E))
	   [(list i _ _) i]
	   [_ #f])))
  ;; (I FIRST STEP) for the variable of XS that counts (counter, counted-loops.scm) in the rounds ES, where
  ;; nobody asks for it in the END: in C++ it is gone by then, being declared in the head of the for.
  (define (index-among xs firsts calls test end es)
    (define inside (names-bound-in (block-of es)))
    (define (steady? c) (not (or (memq c assigned-somewhere) (memq c inside) (memq c xs))))
    (match (counter xs calls test steady?)
      [(cons i step)
       #:when (not (or (memq i assigned-somewhere) (sexp-has? end (list i)) (memq i (in-closures es)) (not (order-free? firsts))))
       (list i (list-ref firsts (index-of xs i eq?)) step)]
      [_ #f]))
  (define (in-braces text) (format "{~a~a}" (if (regexp-match? #px"^ *\n" text) "" "\n") (if (regexp-match? #px"\n *$" text) text (str-a text "\n"))))
  (define (cdeclared x name value views) (format "~a ~a = ~a" (cloop-type views x) name value))

  ;; The statement E in the last place of a round of the loops TURNS.
  (define (cstat-round e)
    (define open (map turn-name turns))
    (match e
      [`(begin ,e) (cstat-round e)]
      [(? (lambda (e) (not (sexp-has? e open)))) (round-end e)]
      [(app unnested (? values new)) (cstat-round new)]
      [`(,(? symbol? f) ,es ...) #:when (memq f open) (next-round (findf (lambda (t) (eq? (turn-name t) f)) turns) es)]
      [`(if ,c ,a) (cstat-round `(if ,c ,a (void)))]
      [`(when ,c ,es ...) (cstat-round `(if ,c (begin ,@es) (void)))]
      [`(unless ,c ,es ...) (cstat-round `(if ,c (void) (begin ,@es)))]
      [`(or ,as ... ,l) (cstat-round `(if (or ,@as) #t ,l))]
      [`(and ,as ... ,l) (cstat-round `(if (and ,@as) ,l #f))]
      [`(cond ,cs ... (,c ,es ...)) #:when (not (eq? c 'else)) (cstat-round `(cond ,@cs (,c ,@es) (else (void))))]
      [_
       ;; a name that the next values are to be given by is no other variable's here
       (define taken (map cname (append-map turn-changed turns)))
       (for ([x (match e
		  [(or `(let ,(? symbol?) ((,xs ,_) ...) ,_ ...) `(let ((,xs ,_) ...) ,_ ...) `(do ((,xs ,_ ...) ...) ,_ ...)) xs]
		  [`(begin ,es ...) (defined-names es)]
		  [_ '()])]
	     #:when (member (cname x) taken))
	 (spell-anew! x))
       (cuda-wrap e (lambda () (with-own-pre (lambda () (cstat e cstat-round cstat-round)))) 'round)]))
  ;; ... after what has to stand before it
  (define (with-own-pre thunk)
    (let* ([text (thunk)] [all (format "~a ~a" (stack-top pre-cexp) text)])
      (stack-set! pre-cexp 0 "")
      all))
  ;; The end E of the loops TURNS, or what stands after the last of them.
  (define (round-end e)
    (define nothing? (or (equal? e '(void)) (and (idle? e) (or (eq? turns-end 'break) (returns-nothing?)))))
    (define left? (pair? turns))
    (if (eq? turns-end 'break)
	(str-a (if nothing? "" (cstat-semi e)) (if left? "break;\n" ""))
	(str-a (if nothing? "" (cstat-ret e))
	       (cond [(returns-nothing?) (if left? "return;\n" "")]
		     [(or nothing? (runs-out? e)) "return {};\n"]
		     [else ""]))))

  ;; How the variables of the loop get the values ES of the next round, a list of steps: one after
  ;; the other, as they stand, or, where nothing tells the difference, in an order in
  ;; which no value is asked for that is gone already.  'put: X gets E, or, where that is
  ;; the vector of the variable FROM, all that this one has; 'swap: X and FROM change
  ;; places; and where there is no such order 'keep, E waits under a name of its own, x_next,
  ;; and 'take, X has it from there.  #f: a view would have to wait, and what it is of may be gone by then.
  ;;[ja] 次の回: 変数に次の値を入れる順序。後の式がまだ使う変数へは、先に入れない。順序で済まなければ x_next に
  ;;[ja] 取っておく。2 つの変数の値が入れ替わるだけなら std::swap。
  (struct step (how x e from))
  (define (round-steps this es)
    (match-define (turn _ xs changed views own refs second) this)
    (define (view? x) (and (assq x views) #t))
    (define (heavy? x) (not (scalar-type? (vtype x))))
    ;; the variable whose vector goes to X for good: one of the round's own, or one that gets another itself
    (define (from x e)
      (and (symbol? e) (vector-type? (vtype x)) (equal? (value-cpptype x) (value-cpptype e))
	   (or (memq e own) (and (not (view? x)) (not (view? e)) (memq e changed))) e))
    (define (alike? x y)		; may X and Y change places?
      (match* ((assq x views) (assq y views))
	[((list* _ s _) (list* _ t _)) (equal? s t)]
	[(#f #f) (equal? (value-cpptype x) (value-cpptype y))]
	[(_ _) #f]))
    (define (asked? x pending [refs refs])
      (define names (cons x (if (heavy? x) refs '())))
      (for/or ([p pending]) (or (sexp-has? (cdr p) names) (closures-in? (cdr p)))))
    (define (goes p others) (let ([y (from (car p) (cdr p))]) (and y (not (asked? y others)) y)))
    (define (ready? p others)
      (define y (from (car p) (cdr p)))
      (not (or (asked? (car p) others (if (or (made? p) (not (view? (car p)))) refs '())) ; a view goes to another vector, and that is all
	       (and y (asked? y others)))))
    (define given
      (for/list ([x xs] [e es] #:when (memq x changed) [e (in-value (hash-ref second e e))] #:unless (eq? x e)) (cons x e)))
    (define any-order? (order-free? (map cdr given)))
    (define (named-only? p) (and (symbol? (cdr p)) (vector-type? (vtype (car p))))) ; the vector itself, whenever it is asked for
    (define (made? p) (and (view? (car p)) (not (andmap names-vector? (vector-arms (own-given (cdr p) own))))))
    (define (may-wait? p) (or (not (made? p)) (not (ormap names-vector? (vector-arms (own-given (cdr p) own))))))
    (let go ([pending given] [late '()])
      (define next (and (pair? pending) (or (findf (lambda (p) (not (named-only? p))) pending) (car pending))))
      (define (may-go? p) (or any-order? (eq? p next) (named-only? p)))
      (define can (findf (lambda (p) (and (may-go? p) (ready? p (remq p pending)))) pending))
      (define swapped
	(for*/or ([p pending] [q pending])
	  (and (not (eq? p q)) (eq? (cdr p) (car q)) (eq? (cdr q) (car p)) (alike? (car p) (car q))
	       (may-go? p) (may-go? q)
	       (not (ormap (lambda (x) (asked? x (remq* (list p q) pending))) (list (car p) (car q))))
	       (list p q))))
      (define waits (findf (lambda (p) (and (may-go? p) (may-wait? p))) (append (filter (lambda (p) (not (heavy? (car p)))) pending) pending)))
      (define (then rest late . is) (let ([more (go rest late)]) (and more (cons (apply step is) more))))
      (cond [(null? pending) late]
	    [can (let ([others (remq can pending)]) (then others late 'put (car can) (cdr can) (goes can others)))]
	    [swapped (then (remq* swapped pending) late 'swap (car (car swapped)) #f (car (cadr swapped)))]
	    [waits (let ([others (remq waits pending)])
		     (then others (append late (list (step 'take (car waits) #f #f))) 'keep (car waits) (cdr waits) (goes waits others)))]
	    [else #f])))
  ;; ... as text
  (define (next-round this es)
    (match-define (turn _ _ changed views own _ _) this)
    (define steps (round-steps this es))
    (define (moved text) (c-includes-add "<utility>") (format "std::move(~a)" text))
    (define (in-its-place x text)	; what X has is TEXT now, a vector made for it
      (match (assq x views) [(list* _ type (? string? holder)) (format "~a(~a)" type (cmade holder text))] [_ text]))
    (define (value x e y) (if y (in-its-place x (moved (cname y))) (cloop-value views x (own-given e own))))
    (define (made? x e) (and (assq x views) (not (ormap names-vector? (vector-arms (own-given e own))))))
    (define (statement thunk) (keep-pre-cexp (lambda () (with-own-pre (lambda () (format "~a;~n" (thunk)))))))
    (define kept (make-hasheq))		; x -> the name of what waits for it, and whether that is a vector to move
    (define (text s)
      (match s
	[(step 'put x e y) (statement (lambda () (format "~a = ~a" (cname x) (value x e y))))]
	[(step 'swap x _ y) (c-includes-add "<utility>") (format "std::swap(~a, ~a);~n" (cname x) (cname y))]
	[(step 'keep x e y)
	 (define name (unused-name (str-a (cname x) "_next")))
	 (define by-value? (or (made? x e) (and (not (assq x views)) (not (scalar-type? (vtype x))))))
	 (hash-set! kept x (cons name by-value?))
	 (statement (lambda ()
		      (if (made? x e)
			  (format "~a ~a = ~a" (value-cpptype x) name (if y (moved (cname y)) (made-for x (lambda () (cresult (own-given e own) (vtype x))))))
			  (cdeclared x name (value x e y) views))))]
	[(step 'take x _ _)
	 (match-define (cons name by-value?) (hash-ref kept x))
	 (format "~a = ~a;~n" (cname x) (if by-value? (in-its-place x (moved name)) name))]))
    ;; --cuda: an array that is handed on by its address stays where it is, on the device or not
    (define (by-address? x) (or (assq x views) (regexp-match? #rx"^std::vector" (value-cpptype x))))
    (define by-host			; the others: ((x ..) . what the host evaluates for them)
      (append-map (lambda (s)
		    (match s
		      [(step 'swap x _ y) (if (by-address? x) '() (list (list (list x y) x y)))]
		      [(step (or 'put 'keep) x e y) (if (and (or y (and (symbol? e) (assq x views))) (by-address? x)) '() (list (list (list x) e)))]
		      [_ '()]))
		  steps))
    (str-a (cuda-wrap `(list ,@(append-map cdr by-host)) (lambda () (apply str-a (map text steps))) 'round)
	   (if cuda-sync-active (cuda-calls "fresh" (filter (lambda (x) (and (cuda-new-array? x) (not (assq x views)))) (append-map car by-host))) "")
	   (if (eq? this (car turns)) "" "break;\n")))
  ;; May ES be evaluated in any order?
  (define step-effects (delay (call-with-values (lambda () (effects-in expr-alpha)) cons)))
  (define (order-free? es)
    (match-define (cons effects seen-by?) (force step-effects))
    (define acts (filter (lambda (e) (pair? (effects e))) es))
    (and (not (sexp-has? es '(scm2cpp-set-box!)))
	 (or (null? acts)
	     (and (null? (cdr acts)) (not (ormap (lambda (e) (seen-by? e (effects (car acts)))) (remq (car acts) es)))))))
  ;; Does E call, or look into, what may be a closure of the function being written?  That one may have
  ;; the loop's variables by reference.
  (define (closures-in? e)
    (define (plain? t)
      (match t
	[(? symbol?) #t]
	[(or `(,(or 'make-vector 'make-list) ,_ ,t) `(scm2cpp-box ,t)) (plain? t)]
	[`(,(or 'vector 'list 'hash) ,ts ...) (andmap plain? ts)]
	[_ #f]))
    (for/or ([x (sexp-free-var `(lambda () ,e))] #:when (captured-name? x)) (not (plain? (vtype x)))))

  ;;;; ---- what a value needs before it ----
  ;;;; The variables of a let, the statements of a begin, a loop: in front of the
  ;;;; statement that the value is for (let-floating.scm), where C++ has them.
  ;;[ja] 値の前に要るもの(let の変数、begin の文、ループ)を、その値を使う文の前に出す(let-floating.scm)。
  (define evaluated-operators
    (append arithmetic-heads
	    '(= < > <= >= not zero? positive? negative? even? odd? integer? char=? char<? char>? char<=? char>=?
	      vector vector-ref vector-set! vector-copy make-vector list cadr cddr caddr make-list hash-set! hash-has-key? force display set!)))
  (define (arguments h)			; how many of the arguments of H are evaluated in any case
    (cond [(eq? h 'hash-ref) 2]
	  [(or (memq h evaluated-operators) (cpp-function-name-correspond-alist? h) (hash-ref top-function-forms h #f)
	       (memq h (map turn-name turns)) (match (vtype h) [`(lambda ,_ ...) #t] [_ #f]))
	   +inf.0]
	  [else #f]))
  ;; A lambda is no let.  A vector that a place is to have for good stays, too: a
  ;; closure gives away what it has made, and by its name the place gets a copy.
  ;;[ja] 中で作ったベクタを配列や変数へ入れるときは、クロージャの戻り値なら写しにならないので、そのまま残す。
  (define (stays-inside? x h)
    (or (and (lambda-itself x) #t)
	(and (memq h '(set! vector-set! vector-fill! hash-set! vector list cons append make-vector make-list scm2cpp-box scm2cpp-set-box!))
	     (memq (car x) '(let begin do))
	     (let ([own (names-bound-in x)]) (ormap (lambda (v) (and (symbol? v) (memq v own) (array? v))) (value-tails (list x)))))))
  (define (array? v) (match (vtype v) [(or (? vector-type?) `(hash ,_ ...)) #t] [_ #f]))
  ;; In what a variable is declared with, one that only the value is made from is
  ;; gone with a closure.
  ;;[ja] 変数の初期値を作るあいだだけ要るベクタがあるものは、クロージャに残す(終われば消える)。
  (define (stays-in-value? x h)
    (match x
      [`(let ,(? list? bs) ,_ ...) #:when (ormap (lambda (b) (and (array? (car b)) (not (names-vector? (cadr b))))) bs) #t]
      [`(do ,_ (,_ ,(? symbol? y)) ,_ ...) #:when (array? y) #t]
      [_ (stays-inside? x h)]))
  ;; The named let E as (GO-ON ROUND END), for while (GO-ON) { ROUND } END: a loop with
  ;; one end, after which a number or the like is its value.  LAST is what ends a loop
  ;; where the statement stands, #f where none may stand there.
  (define (rounds-of e last)
    (match-define `(let ,f ,_ ,es ...) e)
    (match (vtype f)
      [`(lambda ,_ ... ,(and t (? symbol?)))
       #:when (and last (not (eq? t Void)) (loop-to-be? e 'break))
       (match (loop-head f es)
	 [(list test end round)
	  (and (cuda-idle? test) (andmap (lambda (x) (eq? x 'next)) (exits round (list f) 'break)) (list test round end))]
	 [_ #f])]
      [_ #f]))
  (define (floated-here e last stays? [k values] [h #f]) (floated e arguments stays? (lambda (e) (rounds-of e last)) k h))
  ;; NEW, with names for the variables that are out of their expression now which
  ;; nothing around them has.
  (define (named-apart new)
    (define-values (xs after)
      (match new
	[`(let ,(? list? bs) ,es ...) (values (append (map car bs) (defined-names es)) es)]
	[`(let ,_ ,bs (if ,_ ,_ ,x)) (values (map car bs) x)]
	[(or `(begin ,es ...) `(cond ,es ...)) (values (defined-names es) es)]
	[`(do ,bs (,_ ,x) ,_ ...) (values (map car bs) x)]))
    (define others (map cname (filter (lambda (v) (not (memq v xs))) (sexp-free-var `(begin ,after)))))
    (for ([x xs] #:when (member (cname x) others)) (spell-anew! x))
    new)
  ;; The statement E, or the last expression of a function, with what its values
  ;; need put first; #f where that is nothing.  LAST: as in rounds-of.
  ;;[ja] 文(または関数の最後の式)E を、値の前に要るものを先に書く形にしたもの。なければ #f。
  (define (unnested e [last 'break])
    (define new
      (match e
	[(? (lambda (e) (or (not (pair? e)) (lambda-itself e)))) #f]
	[(list (or 'begin 'define 'lambda 'quote) _ ...) #f]
	[`(let ,(? list? bs) ,es ...) (let-unnested bs es last)]
	[`(let ,(? symbol? f) ,bs ,es ...) (first-values-unnested bs last (lambda (bs) `(let ,f ,bs ,@es)) (not (hash-ref made-of-a-do f #f)))]
	[`(do ,bs ,pred ,es ...) (or (first-values-unnested bs last (lambda (bs) `(do ,bs ,pred ,@es)) #f) (and last (do-in-rounds bs pred es)))]
	[_ (or (floated-here e last stays-inside?) (in-two e last))]))
    (and new (named-apart new)))
  ;; (cond (a x) (b y) ..)  ->  (cond (a x) (else (cond (b y) ..)))  where the test b needs something before it
  ;;[ja] cond の 2 つ目からの条件に前置きが要るときは、そこから先を else の中の cond にする。
  (define (in-two e last)
    (match e
      [`(cond ,c ,cs ...)
       (define (needs? c) (and (not (eq? (car c) 'else)) (floated-here (car c) last stays-inside? values 'cond) #t))
       (define-values (before more) (splitf-at cs (lambda (c) (not (needs? c)))))
       (and (pair? more) `(cond ,c ,@before (else (cond ,@more))))]
      [_ #f]))
  ;; (let (.. (x (let ((y 1)) S (+ y 1))) ..) ..)  ->  (let (..) (let ((y 1)) S (let ((x (+ y 1)) ..) ..)))
  ;; A variable that has in the end what X is to have is X itself (ending-with):
  ;; (let ((s (let ((acc 0.0)) (do ..) acc))) ..)  ->  (let ((s 0.0)) (do ..) ..)
  (define (let-unnested bs es last)
    (let loop ([before '()] [bs bs])
      (match bs
	['() #f]
	[(cons (and b (list x v)) more)
	 (define (rest v)
	   (define left (if (eq? v x) more (cons (list x v) more)))
	   (if (null? left) (block-of es) `(let ,left ,@es)))
	 (define new (floated-here (ending-with x v last) last stays-in-value? rest 'let))
	 (cond [(not new) (loop (cons b before) more)]
	       [else
		(match new
		  [(or `(let ,(? list? bs) ,_ ...) `(let ,_ ,bs ,_) `(do ,bs ,_ ...)) (for ([b bs]) (hash-set! brought-out (car b) #t))]
		  [_ (void)])
		(if (null? before) new `(let ,(reverse before) ,(named-apart new)))])])))
  (define brought-out (make-hasheq))	; the variables of such a let: declared here, by another name where theirs is taken
  (define (brought-names! xs)
    (for ([x xs] #:when (and (hash-ref brought-out x #f) (or (member (cname x) fn-declared) (another-after? (list (cname x)))))) (spell-anew! x)))
  ;; The value V of the variable X, with the variable whose value it is in the end
  ;; called X; V itself where that is none of its own, or may not be.
  ;;[ja] 変数 X の値 V の最後が V の中の変数 Y の値なら、Y を X と呼ぶ形にした V(2 つが 1 つの変数になる)。
  (define (ending-with x v last)
    (define-values (bs y)
      (match v
	[(? lambda-itself) (values '() #f)]
	[`(let ,(? list? bs) ,_ ... ,y) (values bs y)]
	[`(let ,_ ,bs ,_ ...) (values bs (match (rounds-of v last) [(list _ _ y) y] [_ #f]))]
	[`(do ,bs (,_ ,y) ,_ ...) (values bs y)]
	[_ (values '() #f)]))
    (cond [(and (symbol? y) (assq y bs) (equal? (value-cpptype x) (value-cpptype y)) (not (captured-in? y v))
		(not (member (cname x) (map cname (remq y (names-bound-in v))))))
	   (when (memq y assigned-somewhere) (set! assigned-somewhere (cons x assigned-somewhere)))
	   (when (member (cname x) (map cname (sexp-free-var v))) (spell-anew! x)) ; V reads another one called so
	   (with-names (lambda (s) (and (eq? s y) x)) v)]
	  [else v]))
  (define (captured-in? y e)		; has a lambda in E the variable Y?
    (let/ec return
      (walk-forms (list e) (lambda (e) (match e [`(lambda ,_ ...) (when (sexp-has? e (list y)) (return #t))] [_ (void)])))
      #f))
  ;; The first values BS of the variables of a loop, which K makes, those of a do
  ;; one after the other; ANY-ORDER?: they are like arguments, which order-arguments has seen to
  (define (first-values-unnested bs last k any-order?)
    (let loop ([before '()] [bs bs])
      (match bs
	['() #f]
	[(cons (list* x v steps) more)
	 (or (and (or any-order? (null? before) (order-free? (append (map cadr before) (map cadr bs))))
		  (floated-here v last stays-inside? (lambda (v) (k (append (reverse before) (cons (list* x v steps) more)))) 'set!))
	     (loop (cons (car bs) before) more))])))
  ;; A do as a named let, where its steps need something before them, or names to wait in:
  ;; that stands at the end of a round.  Not where what one step does is seen by another.
  ;;[ja] 歩みの値の前に文が要る do、歩みに一時変数が要る do は、名前付き let にする(回の最後に文として書かれる)。
  (define made-of-a-do (make-hasheq))	; the names of such loops
  (define (do-in-rounds bs pred es)
    (define stepped (stepped-of bs))
    (define again (gensym 'again))
    (hash-set! made-of-a-do again #t)
    (and (order-free? (map caddr stepped)) ; else one after the other, in the head of the for
	 (or (ormap (lambda (b) (floated-here (caddr b) 'break stays-inside? values 'set!)) stepped)
	     (and (steps-cross? bs) (not (steps-in-order stepped))))
	 (let ([new `(let ,again ,(map (lambda (b) (take b 2)) bs)
		       (if (not ,(car pred))
			   (begin ,@es (,again ,@(map (lambda (b) (if (null? (cddr b)) (car b) (caddr b))) bs)))
			   ,(if (null? (cdr pred)) '(void) (cadr pred))))])
	   (note-loop! again current-top-fn (map car bs) (cdddr new))
	   (and (loop-to-be? new 'break) new))))
  ;; The forms ES of a body, with what the values of its variables need before them:
  ;; (define x (let ((y 1)) S (+ y 1)))  ->  (define y 1) S (define x (+ y 1)).
  ;; After a loop that one of them is made by, its value is there for the rest.
  ;;[ja] 本体の define の値の前に要るものを、本体の文として前に並べる。値を作るループのあとの文は、その値を持つ
  ;;[ja] let の中に入れる(ループの後ろに続けて書かれる)。
  (define (defines-unnested es)
    (let loop ([done '()] [es es])
      (match es
	['() (reverse done)]
	[(cons (and d `(define ,(? symbol? x) ,v)) more)
	 (match (match (floated-here (ending-with x v 'break) 'break stays-in-value? box 'define)
		  [`(let ,(? list? bs) ,ss ... ,(box v)) (list bs ss v)]
		  [`(begin ,ss ... ,(box v)) (list '() ss v)]
		  [new new])
	   [(list (? list? bs) (? list? ss) v)
	    #:when (for/and ([b bs]) (or (eq? (car b) x) (scalar-type? (vtype (car b)))))
	    (define brought (append (remq x (map car bs)) (defined-names ss)))
	    (define others (map cname (filter (lambda (v) (not (memq v brought))) (sexp-free-var `(begin ,@done ,@es ,@code-after)))))
	    (for ([b brought] #:when (member (cname b) others)) (spell-anew! b))
	    (loop done (append (map (lambda (b) (cons 'define b)) bs) ss (if (eq? v x) '() `((define ,x ,v))) more))]
	   [(or `(let ,(? symbol?) ,_ ...) `(do ,_ ...))
	    #:when (and (pair? more) (not (sexp-has? done (list x))))
	    (reverse (cons (named-apart `(let ((,x ,v)) ,@more)) done))]
	   [_ (loop (cons d done) more)])]
	[(cons e more) (loop (cons e done) more)])))

  ;; if( C ) { A } else { B }, of texts; an arm that does nothing is left out
  ;;[ja] if 文。何もしない枝は書かない(then が空なら、条件を逆にする)。
  (define (cif c a b)
    (cond [(blank? b) (format "if( ~a ) { ~a }" c a)]
	  [(blank? a) (format "if( ~a ) { ~a }" (negated-text c) b)]
	  [else (format "if( ~a ) { ~a } else { ~a }" c a b)]))
  (define (blank? text) (regexp-match? #px"^\\s*$" text))
  (define (negated-text c)
    (cond [(and (string-prefix? c "!") (closed-from? c 1)) (substring c 2 (- (string-length c) 1))]
	  [(closed-from? c 0) (str-a "!" c)]
	  [else (format "!(~a)" c)]))
  (define (closed-from? c k)		; does the parenthesis at K of the text C close at its end?
    (define bare (regexp-replace* #px"'(?:\\\\.|[^'\\\\])+'|\"(?:\\\\.|[^\"\\\\])*\"" c (lambda (s) (make-string (string-length s) #\x)))) ; no '(' in it
    (and (< k (string-length c)) (char=? (string-ref bare k) #\()
	 (let loop ([i k] [open 0])
	   (define now (case (string-ref bare i) [(#\() (+ open 1)] [(#\)) (- open 1)] [else open]))
	   (if (zero? now) (= i (- (string-length c) 1)) (and (< (+ i 1) (string-length c)) (loop (+ i 1) now))))))
  (define (unparenthesized c) (if (closed-from? c 0) (substring c 1 (- (string-length c) 1)) c))

  ;;[ja] 文の翻訳。display/newline/set!/vector-set!/do ループ・
  ;;[ja] 文位置の if などはここ。cexp と違い値を作らない形を許す。
  (define (cstat expr
		 [cterm-stat cstat-semi]  ;cstat-ret
		 [cterm-exp cexp] ;cexp-ret
		 )
    (match 	 
     expr
     [`(cond ,E ...)
      (let* ((clauses (drop-right E 1))
	     (last-clause  (last E))
	     (cond-cexp-fn (lambda (x) (cexp (car x))))
	     (cconds (map cond-cexp-fn clauses))	     
	     (clast 
	      (match 
	       last-clause
	       [`(else ,E1 ... ) 
		(define text (begin-inc-lv (in-c-block (lambda () (cterm-stat `(begin . ,E1))))))
		(if (and (blank? text) (pair? clauses)) #f (str-a "{" text "}"))]
	       [ _ (format "if(~a){~a}" (cexp (car last-clause))
			   (begin-inc-lv
			    (in-c-block (lambda () (cterm-stat `(begin . ,(cdr last-clause)))))
			    )
			   )
		   ])))
	(begin-dec-lv
	 (str-j 
	  (append
	   (map (lambda (c x)(format "if(~a){~a}" c (in-c-block (lambda () (cterm-stat `(begin . ,(cdr x))))))) cconds clauses)
	   (if clast (list clast) '()))
	  " else ")))]
     [(or `(,(or 'if 'when) ,E1 ,E2) `(if ,E1 ,E2 ,_))
      (let* ([arm (lambda (e) (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat e)))))] [c (cexp E1)] [a (arm E2)])
	(cif c a (if (null? (cdddr expr)) "" (arm (cadddr expr)))))]
     [`(unless ,E1 ,E2) (cif (cexp E1) "" (begin-inc-dev-lv (in-c-block (lambda () (cterm-stat E2)))))]
     [(cons 'begin (app defines-unnested E))
      ;(begin-inc-dev-lv
      (declare-defined! E)
      (with-integ-share-plan E cname orgn changes? (lambda () (cstats E cterm-stat)))]
     ;; [`(begin ,E ...) (cstat-semi expr)]
     [`(define (,F ,params ...) ,E ... )
      (clambda 
       (cons 'lambda (cons params E))
       F F #false)]
     [`(define ,(? symbol? X) ,E) #:when (names-object? X E) (cobject-named X E)]
     ;; A closure is a value: in a function's tail it is what the
     ;; function returns, so it goes through the tail emitter (return)
     ;; like any other tail expression.
     [`(let ((,L (lambda ,params ,E ... ))),L)
      (cterm-exp expr)]
     [`(let (,V ... ) ,E ...)
      (names-off-inits! V)
      (brought-names! (map car V))
      (let* ((cn (map (lambda (e) (cname (car e))) V))
	     (own (append cn (map cname (defined-names E))))
	     (texts (with-let-holders
		     (lambda ()		; after a declaration come the later values, and the body
		       (for/list ([e V] [k (in-naturals 1)]) (clet-binding (car e) (cadr e) (append (map cadr (drop V k)) E))))))
	     (cvarsinit (car texts))
	     (holders (cdr texts)))
	(if (or (ormap (lambda (c) (member c fn-declared)) cn) (another-after? own))
	    (str-a "{" holders
		   (str-j cvarsinit ";") ";"
		   (begin-inc-dev-lv
		    (in-c-block (lambda () (cterm-stat `(begin . ,E))) cn))
		   "}")
	    (begin
	      (set! fn-declared (append cn fn-declared))
	      (str-a holders (str-j cvarsinit ";") ";"
		     (begin-inc-dev-lv 	       
		      (cterm-stat `(begin . ,E)))))))]
     [`(let ,(? symbol?) ,_ ,_ ...)	; a loop, or a function object that is called
      (define return-end (and (equal? cterm-stat cstat-ret) (end-for current-fn-ret)))
      (cond [(equal? cterm-stat cstat-round) (cloop expr turns turns-end)]
	    [(and (equal? cterm-stat cstat-semi) (loop-to-be? expr 'break)) (cloop expr '() 'break)]
	    [(and return-end (loop-to-be? expr return-end)) (cloop expr '() return-end)]
	    [else (cterm-exp expr)])]
     [`(do  ,bindings ,pred ,E ... )
      #:when (cuda-kernel-plan bindings pred E)
      (names-off-inits! bindings)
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
      (names-off-inits! bindings)
      (define index (index-of-do bindings pred E))
      (unless (in-head-alone? bindings pred) (brought-names! (remq index (map car bindings))))
      (let* ((ii (boxsum-nest expr))
	    (thr (and (not ii) (in-head-alone? bindings pred) (thrust-loop bindings pred E)))
	    ;; More than one variable: C++ declares one type in the head of
	    ;; a for, and steps one variable after another where Scheme
	    ;; steps them all from the old values.  Such a loop declares
	    ;; its variables in a block around the for, but for the INDEX,
	    ;; and where a step reads another of the variables, every new
	    ;; value goes through a temporary first.  No directive on these.
	    ;; The result expression stands after the loop, where the
	    ;; variables are still in scope: the same block.  It is a return
	    ;; at the end of a function; where nobody asks for its value,
	    ;; it is there if it does something (a set!, a call).
	    ;;[ja] 結果の式はループの後に書く。関数の最後なら return になり、値が要らない所では、何かをする式のときだけ書く。
	    (round? (equal? cterm-stat cstat-round)) ; its result goes on with a loop around it
	    (ret? (and (equal? cterm-stat cstat-ret) (not (returns-nothing?))))
	    (result? (and (pair? (cdr pred)) (or ret? (pair? (cadr pred))) (not (equal? (cadr pred) '(void)))))
	    ;; the variables that name vectors which are there already
	    (views (let ([vs (loop-views (map car bindings) (map cdr bindings) (append pred E (append-map cddr bindings)))])
		     (for ([v vs]) (view! (car v)))
		     vs))
	    ;; a table that stays: a reference, as by a let
	    (stays? (lambda (e) (match e [(list* x _ steps) (and (match (vtype x) [`(hash ,_ ...) #t] [_ #f]) (andmap (lambda (s) (eq? s x)) steps))])))
	    (cvarsinit (with-let-holders
			(lambda ()
			  (map (lambda (e)
				 (cond [(assq (car e) views) (cdeclared (car e) (cname (car e)) (cloop-value views (car e) (cadr e)) views)]
				       [(stays? e) (clet-binding (car e) (cadr e) (append pred E (append-map cddr bindings)))]
				       [else (cexp `(define ,(car e) ,(cadr e)))]))
			       bindings))))
	    (holders (str-a (cloop-holders views) (cdr cvarsinit)))
	    (cvarsinit (car cvarsinit))
	    ;; --cuda: any other that is an array is a new one at every step
	    (cuda-arrays (filter (lambda (x) (and (cuda-new-array? x) (not (assq x views)))) (map car bindings)))
	    (multi (or (and result? (not (in-head-alone? bindings pred)))
		       (not (equal? holders ""))
		       (pair? cuda-arrays)
		       (and (pair? bindings) (pair? (cdr bindings)))))
	    (stepped (stepped-of bindings))
	    (cross? (and multi (steps-cross? bindings)))
	    (ordered (and cross? (steps-in-order stepped))) ; no one needs a temporary
	    (cross (and cross? (not ordered)))
	    (stepped (or ordered stepped))
	    (pplan (if multi (cons "" #f) (parallel-pragma bindings pred E)))
	    (prag (car pplan))
	    (do-tmp (lambda (e) (format "~a_do_next" (cexp (car e)))))
	    (do-cn (map (lambda (e) (cname (car e))) bindings))
	    (before-cn (map cname (remq index (map car bindings)))) ; those declared before the loop
	    (do-pre (if multi
			(str-a holders
			       (apply str-a (for/list ([e bindings] [c cvarsinit] #:unless (eq? (car e) index)) (str-a c ";")))
			       (cuda-calls "fresh" cuda-arrays)
			       (if cross
				   (apply str-a (map (lambda (e)
						       (format "decltype(~a) ~a = ~a;"
							       (cexp (car e)) (do-tmp e) (cexp (car e))))
						     stepped))
				   ""))
			#f))
	    (do-head (cond [index (for/first ([e bindings] [c cvarsinit] #:when (eq? (car e) index)) (str-a c " "))]
			   [(or multi (null? cvarsinit)) ""]
			   [else (str-a (str-j cvarsinit ",") " ")]))
	    ;; the step is OpenMP's canonical v += s: under a directive g++
	    ;; refuses v = (v+s), the plain form, inside a function template
	    (in-head (lambda (thunk) (in-loop-head (map car bindings) thunk)))
	    (cvarsnext (in-head
			(lambda ()
			  (if cross
			      (append (map (lambda (e) (format "~a = ~a" (do-tmp e) (cloop-value views (car e) (caddr e))))
					   stepped)
				      (map (lambda (e) (format "~a = ~a" (cexp (car e)) (do-tmp e)))
					   stepped))
			      (map (lambda (e)
				     (if (assq (car e) views)
					 (format "~a = ~a" (cexp (car e)) (cloop-value views (car e) (caddr e)))
					 (cstep (car e) (caddr e))))
				   stepped)))))
	    (cvarsnext (append cvarsnext
			       (map (lambda (a) (cuda-runtime-call "fresh" a))
				    (filter (lambda (a) (assq a stepped)) cuda-arrays))))
	    ;; under a directive the test is OpenMP's canonical form (i < n,
	    ;; i <= n), which MSVC and OpenACC require and which the counts the
	    ;; directive was granted on (loop-trip-count: = and >=, or >) imply
	    (go-on? (lambda ()
		      (in-head (lambda ()
				 (match (and (not (equal? prag "")) (ends-at (car pred)))
				   [`(> ,v ,b) (format "~a <= ~a" (cexp v) (cexp b))]
				   [`(,_ ,v ,b) (format "~a < ~a" (cexp v) (cexp b))]
				   [_ (going-on (car pred) bindings E #t)])))))
	    (head (lambda ()
		    (let ([test (go-on?)])
		      (if (and (equal? do-head "") (null? cvarsnext))
			  (format "while (~a) " test)
			  (format "for( ~a; ~a ; ~a )" do-head test (str-j cvarsnext ","))))))
	    ;; what the loop's head needs stands before the loop
	    (result-stat (lambda () (if result? (keep-pre-cexp (lambda () ((if (or round? ret?) cterm-stat cstat-semi) (cadr pred)))) "")))
	    (outer in-parallel-loop)
	    (cbody (lambda () (cuda-loop-end bindings pred E (lambda () (cstat-semi `(begin . ,E))))))
	    ;; The body is generated with the flag set only if this loop was
	    ;; actually annotated, so that a nested loop does not get a second
	    ;; directive -- but does get its chance when this one was rejected.
	    (cb (begin
		  (set! in-parallel-loop (or outer (not (equal? prag ""))))
		  (let ([r (if (null? E) "{}\n"
			       (begin-inc-dev-lv
				(str-a "{" (in-c-block cbody do-cn) "}")))])
		    (set! in-parallel-loop outer)
		    r))))
	(if ii ii
	;; the call is the whole statement; the loop's result follows it
	(if thr (str-a thr ";" (if (and (pair? (cdr pred)) (not (equal? (cadr pred) '(void))))
				   (cterm-stat (cadr pred))
				   ""))
	(if multi
	    (let ([code (lambda () (str-a do-pre (head) cb (result-stat)))])
	      (cond [(or (ormap (lambda (c) (member c fn-declared)) before-cn) (another-after? before-cn)
			 (and (equal? cterm-stat cstat-semi) (pair? code-after)))
		     (str-a "{" (in-c-block code before-cn) "}")]
		    [else (set! fn-declared (append before-cn fn-declared)) (str-a "\n" (code))]))
	    (let ([loop (head)])
	      (str-a (if (cdr pplan)
			 ;; the directive only where it pays; the else branch is
			 ;; the plain loop the compiler optimises as serial code
			 (str-a "if( " (cdr pplan) " ) {" prag loop cb "} else {" loop cb "}")
			 (str-a prag loop cb))
		     (result-stat)))))))]
     [_ (cterm-exp  expr)]
     ))
  ;; What a loop goes on by that the test E ends, and nothing else if ONLY-END?; BINDINGS, (X FIRST
  ;; STEP), are variables of it and BODY is a round.  A loop that is over where V is B, the same all
  ;; the time, and comes there by ones goes on while V is less.  (Above B, it would not end in Scheme.)
  ;;[ja] ループを続ける条件の文面。1 ずつ進んで、動かない B に V が等しくなって終わるなら V < B と書く。
  (define (going-on e bindings body only-end?)
    (define moving (append (map car bindings) (names-bound-in (block-of body)) assigned-somewhere))
    (define (stays? b)
      (match b
	[(? real?) #t]
	[(? symbol?) (not (memq b moving))]
	[`(,(? (lambda (h) (memq h arithmetic-heads))) ,as ...) (andmap stays? as)]
	[_ #f]))
    (define (counts-up-to? v b)
      (match (assq v bindings)
	[`(,_ ,first (+ ,(== v) 1)) (and (stays? b) (not (or (memq v assigned-somewhere) (and (real? first) (real? b) (> first b)))))]
	[_ #f]))
    (match e
      [(or `(= ,v ,b) `(= ,b ,v)) #:when (and only-end? (counts-up-to? v b)) (format "~a < ~a" (cexp v) (cexp b))]
      [_ (unparenthesized (cnegated e))]))
  ;; X gets the value E: X += C where that is what it is
  (define (cstep x e)
    (match e
      [(or `(+ ,(== x) ,c) `(+ ,(? number? c) ,(== x))) (format "~a += ~a" (cexp x) (cexp c))]
      [`(- ,(== x) ,c) (format "~a -= ~a" (cexp x) (cexp c))]
      [_ (cexp `(set! ,x ,e))]))
  ;; The test E, negated: what a loop goes on by that E ends.  A comparison is turned round
  ;; where both are integers; for a NaN neither < nor >= is true.
  ;;   (or (= i n) (< x eps))  ->  (i != n && !(x < eps))
  (define (cnegated e)
    (define opposite '((< . >=) (> . <=) (<= . >) (>= . <)))
    (define (int? a) (eq? (number-kind a) 'int))
    (match e
      [`(not ,x) (cexp x)]
      [`(= ,a ,b) (format "~a != ~a" (cexp a) (cexp b))]
      [`(,(? (lambda (h) (assq h opposite)) h) ,(? int? a) ,(? int? b)) (format "~a ~a ~a" (cexp a) (cdr (assq h opposite)) (cexp b))]
      [`(,(and h (or 'and 'or)) ,a ,b ,cs ...)
       (warn-numeric-truth h (cdr e))
       (format "(~a)" (string-join (map cnegated (cdr e)) (if (eq? h 'or) " && " " || ")))]
      [_ (negated-text (cexp e))]))
  ;; Has the loop one variable, which C++ declares in the head of a for, and its result no need of it?
  ;; Then it keeps its usual form (and its directive), and the result follows it.
  (define (in-head-alone? bindings pred)
    (and (pair? bindings) (null? (cdr bindings))
	 (not (mentions-cname? (cdr pred) (list (cname (caar bindings)))))))
  (define (stepped-of bs) (filter (lambda (b) (and (pair? (cddr b)) (not (eq? (caddr b) (car b))))) bs)) ; those that change
  (define (steps-cross? bs) (ormap (lambda (b) (sexp-has? (caddr b) (remq (car b) (map car bs)))) (stepped-of bs)))
  ;; The variables of a do with their steps, BS, in an order in which no step asks for one that
  ;; has its next value already; #f where there is none.
  ;;[ja] do の変数と歩みを、まだ古い値が要る変数を先に書き換えない順に並べる。その順がなければ #f(一時変数を使う)。
  (define (steps-in-order bs)
    (define steps (map caddr bs))
    (and (not (ormap (lambda (b) (array? (car b))) bs)) (order-free? steps) (not (ormap closures-in? steps))
	 (let loop ([left bs])
	   (define b (findf (lambda (b) (not (sexp-has? (map caddr (remq b left)) (list (car b))))) left))
	   (cond [(null? left) '()] [(and b (loop (remq b left))) => (lambda (more) (cons b more))] [else #f]))))
  ;; the expressions ES as statements of a closure's body; the arms of a
  ;; choice whose value nobody wants need not be of one type
  (define (cexp-statements es)
    (define (statement e)
      (match e
	[`(if ,c ,a ,b) (let* ([c (cexp c)] [a (statement a)]) (cif c (str-a a ";") (str-a (statement b) ";")))]
	[(? function-object?) ""]
	[_ (as-statement (cexp e))]))
    (string-join (map statement es) "; "))
  ;; Set around each function body: the type of what it returns.  A void
  ;; function must not return a value, so its tail expression is emitted as
  ;; a bare statement.
  ;;[ja] 今の関数の戻り値の型。void なら末尾の式を return にせず素の文で出す。
  (define current-fn-ret #f)
  (define (returns-nothing?) (and current-fn-ret (equal? (cpptype current-fn-ret) "void")))
  ;;[ja] 関数本体の末尾の式 expr を訳し、溜まっていた前置文を前に付けて
  ;;[ja] return 文にする。void 関数のときは return を付けず素の文にする。
  ;;[ja] 前置文を吐いた後は pre-cexp の最上段を空に戻す。
  (define (cexp-ret expr)
    (let* ((o (if (returns-nothing?) (cexp expr) (cresult expr current-fn-ret)))
	   (o2 (if (returns-nothing?)
		   (format "~a ~a ;" (stack-top pre-cexp) o)
		   (format "~a return ~a ;" (stack-top pre-cexp) o))))
      (stack-set! pre-cexp 0 "") 
      o2))
  ;;[ja] 式 expr を文として訳し、前置文を前に付けてセミコロンと改行で
  ;;[ja] 閉じる。begin は各文を順に処理し、その列に対して積分画像の表
  ;;[ja] 共有計画を立ててから訳す。前置文は吐いた後に空に戻す。
  (define (cstat-semi expr)
    (match 
     expr
     [(cons 'begin (app defines-unnested E))
      (declare-defined! E)
      (with-integ-share-plan E cname orgn changes? (lambda () (cstats E cstat-semi)))]
     [(or (? function-object?) (? idle?)) ""] ; nobody asks for it, and C++ would read g_fn(k); as a declaration
     [(app unnested (? values new)) (cstat-semi new)]
     [ _
       (cuda-wrap
        expr
        (lambda ()
          (let* ((o (cstat expr))
                 (o2 (format "~a ~a " (stack-top pre-cexp) (as-statement o))))
            (stack-set! pre-cexp 0 "")
            (format (if (ended? expr o2) "~a~n" "~a ;~n") o2)))
        #f)]))
  ;; Has TEXT, of the statement E, its end: a semicolon, or the brace of a block?
  ;; That of T<..> {a, b}, a value, is none.
  ;;[ja] 文 E の文面が、もうセミコロンかブロックの } で終わっているか(終わっていれば ; を足さない)。
  (define (ended? e text)
    (or (regexp-match? #px"(?:^|;)\\s*$" text)
	(and (regexp-match? #px"[}]\\s*$" text) (memq (car e) '(if when unless cond do let)) #t)))
  ;;[ja] 関数本体の末尾に置く文として expr を訳す。cstat に終端処理
  ;;[ja] として cstat-ret と cexp-ret を渡し、最後に評価される式に
  ;;[ja] return が付くようにする。前置文を前に付けてから空に戻す。
  (define (cstat-ret expr)
    (define (go)
      (let* ((o (cstat expr cstat-ret cexp-ret))
             (o2 (format "~a ~a" (stack-top pre-cexp) o)))
        (stack-set! pre-cexp 0 "")
        o2))
    (match expr
      [`(begin ,_ ...) (go)]
      [(app (lambda (e) (unnested e (end-for current-fn-ret))) (? values new)) (cstat-ret new)]
      [(or `(scm2cpp-box ,(? no-value? e)) (? no-value? e)) #:when (gives-value?) (cstat-semi e)]
      [_ (cuda-wrap expr go #t)]))
  ;; ES as the body of a function.  What stands at the end and has no value, in
  ;; one branch of (if (> x 0) x (display x)), is a statement as any other, and
  ;; the function gives some value of its type then, which Scheme leaves open.
  ;;[ja] 関数の本体。値を返す関数で、ある枝の最後の式に値がなければ(display やループなど)、それはふつうの文として書き、
  ;;[ja] 関数の終わりで、型だけ合う値を返す(Scheme でも決まっていない値)。
  (define (function-statements es) (or-some-value (cstat-ret (cons 'begin es)) (last es)))
  (define (or-some-value code e) (if (and (gives-value?) (runs-out? e)) (str-a code " return {} ;") code))
  (define (gives-value?) (and current-fn-ret (not (returns-nothing?))))
  (define (no-value? e)
    (match e
      [`(,(or 'display 'newline 'for-each 'vector-for-each 'vector-fill! 'set! 'scm2cpp-set-box! 'vector-set! 'hash-set!) ,_ ...) #t]
      [(or `(let ,(? symbol? f) ,_ ,_ ...) (cons (? symbol? f) _)) (match (vtype f) [`(lambda ,_ ,r) (equal? (cpptype r) "void")] [_ #f])]
      [_ #f]))
  (define (runs-out? e)			; may E, the last form of a function, end without a value?
    (match e
      [(or `(begin ,_ ... ,l) `(let (,_ ...) ,_ ... ,l)) (runs-out? l)]
      [`(if ,_ ,a ,b) (or (runs-out? a) (runs-out? b))]
      [`(cond (,cs ,_ ... ,ls) ...) (or (not (eq? (last cs) 'else)) (ormap runs-out? ls))]
      [`(do ,_ (,_ ,r ...) ,_ ...) (or (null? r) (runs-out? (last r)))]
      [`(,(or 'if 'when 'unless) ,_ ...) #t]
      [(or `(scm2cpp-box ,e) e) (no-value? e)]))

      ;(cstat expr cstat-ret cexp-ret))
  ;;[ja] トップレベル形の振り分け: (define (f ...) ...) → cdeffun、
  ;;[ja] (define x e) → 大域変数宣言、それ以外 → 文として main 相当へ。
  (define bound-in-form '())		; the variables that the form being written binds
  (define const-params '())		; ... and its parameters that are const in C++, and so in a closure
  (define form-in-hand #f)
  (define (form-name) (match form-in-hand [`(define ,(or (cons X _) X) ,_ ...) X] [_ #f]))
  (define (cdefs expr)
    (set! form-in-hand expr)
    (hash-clear! tvar-name-table)
    (set! tvar-names '())
    (set! bound-in-form (bound-names expr))
    (set! const-params '())
    (match 
     expr	 
     [`(define (,params ...) ,E ... ) (cdeffun expr)]
     ;; Global definitions must precede the function bodies, which go to the
     ;; header; writing them to the source file inverts the declaration order.
     [`(define ,(? symbol? X) ,E)
      (set! port-o port-h)
      (set! current-top-fn #f)
      (set! spelled-here '())
      ;; no template: the types left open were the function's before
      (set! current-template-vars '())
      (set! current-template-types '())
      (when (cuda-array? X) (set! capi-array-list (cons (cname X) capi-array-list)))
      (define text (cuda-definition expr (lambda () (captures-nothing (cstat-semi expr)))))
      (when (hash-ref used-early X #f)
	(match (regexp-match (pregexp (format "(?:^|[;}])\\s*([^;{}=]*[^;{}=\\s])\\s+~a(?:\\s*;| =|[(])" (regexp-quote (cname X)))) text)
	  [(list _ type) (c-fwd-decl-add (format "extern ~a ~a;~n" type (cname X)))]
	  [_ (void)]))
      (pout text)]
     [_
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
    (hout (format "~n"))     (cout (format "~n"))
    (set! spelled-here '())
    (let-values ([(expr1 alpha1 free1)  (alpha-conv expr)])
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
	(set! current-template-vars	       
		(remove-duplicates
		 (if (non-fix-type? lambda-ret-type)
		     (append (list lambda-ret-type )  t-vars1)
		     t-vars1))
		)
	(set! current-template-types
	      (vars-typeenv-unknown->unknown-types all-vars-return1 env-type-local unknown-type-list))

	(match
      	 expr
      	 [`(define (,F ,params ...) ,E ... )
	  (if (null?  current-template-vars) (set! port-o port-c) (set! port-o port-h))
	  (let* ((mutated-params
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
		 (cargs-cstr (svars->cargs params #false mutated-params))
		 (param-views (declared-views params))
		 (_ (set! const-params (filter (lambda (p) (= 1 (count (lambda (x) (eq? x p)) bound-in-form))) (declared-const params))))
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
		  (let ([r (cpptype lambda-ret-type)])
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
		   (types->ctemplatedef-used-names current-template-types func-def-cstr)))
		 ;; Recorded before the body is emitted, which is what reads it.
		 (template-names-here
		  (set! current-template-names
			(types->ctemplatedef-used-names current-template-types func-def-cstr)))
		 ;; A function whose return type the body settles has no
		 ;; spelling to put in a C header, so it stays out of the C
		 ;; API rather than being exported under a wrong one; so does
		 ;; one that the source has inside another function.
		 (capi-entry
		  (when (and (string=? "" (string-trim ctemplatedef))
			     (not (equal? ret-cstr "decltype(auto)"))
			     (not (equal? (cname F) "main"))
			     (not (member (copied-from (cname F)) (lifted-functions))))
		    (let ([asked (hash-ref asked-lengths F #f)])
		      (capi-add! (list (cname F) (cpptype lambda-ret-type)
				       (for/list ([a last-cargs-info] [i (in-naturals)])
					 (append a (list (or (not asked) (memv i asked))))))))))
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
		    (set! current-fn-ret lambda-ret-type)
		    (set! cuda-sync-active (and (cuda-mode?) (memq F (cuda-active-fns)) #t))
		    (set! current-top-fn F)
		    (set! names-outside
			  (map cname (filter (lambda (x) (or (hash-ref global-variable-names x #f) (hash-has-key? mutation-summary x)))
					     freevars)))
		    (let ([body (with-views param-views
				  (lambda () (with-fn-declared params (lambda () (function-statements E)))))]) ;;func body
		      (set! current-fn-ret #f)
		      (set! cuda-sync-active #f)
		      body)))
		 ;; A function whose signature and body stay inside the
		 ;; device-safe subset -- no streams, no containers, no
		 ;; function values (a struct), no runtime tables backed
		 ;; by std::vector, no top-level variable, which is in
		 ;; host memory --
		 ;; is marked SCM2CPP_FN: __host__ __device__ under nvcc,
		 ;; nothing anywhere else.  main and templates are never
		 ;; marked.
		 (device-kw
		  (if (and (string=? "" (string-trim ctemplatedef))
			   (not (equal? (cname F) "main"))
			   (no-globals? F)
			   (not (regexp-match?
				 #px"\\bstruct\\b|\\blambda[0-9]+\\b|std::swap|std::move|std::cout|std::cerr|std::endl|std::vector|std::string|scm2cpp::list|std::map|std::function|make_promise|integral_image|monoid_table|\\bnew\\b|\\bdelete\\b|<<<|scm2cpp::cu::"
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


  ;; A user binding, if SCM2CPP_BINDING names one -- loaded before the
  ;; mutation summaries, which consult the ops' mutates declarations; that
  ;; of the products has been (lower-blas-maybe).
  (load-binding!)

  ;; Which function may write which parameter, needed both for the const
  ;; parameters below and for the write-free spans the sharing of
  ;; summed-area tables depends on; the liveness pass recomputes those
  ;; summaries and then classifies each written parameter as output or
  ;; scratch. Nothing downstream consumes the classification yet.
  (types-by!
   (lambda (e)
     (match (let type ([e e])
	      (match e
		[(? symbol?) (vtype e)]
		[`(vector-ref ,a ,_) (match (type a) [`(make-vector ,_ ,t) t] [_ #f])]
		[`(hash-ref ,h ,_ ...) (match (type h) [`(hash ,_ ,t) t] [_ #f])]
		[(or `(list-ref ,l ,i) (and `(car ,l) (app (lambda (_) 0) i)))	; one type, or one for each element
		 (match (type l) [`(list ,ts ..1) (list-ref ts (if (number? i) (min i (- (length ts) 1)) 0))] [_ #f])]
		[`(scm2cpp-unbox ,b) (match (type b) [`(scm2cpp-box ,t) t] [_ #f])]
		[_ #f]))
       [`(scm2cpp-box ,_) 'box]
       [(? container-type?) 'vector]
       [(? number-type?) 'number]
       [_ #f]))
   (lambda (x)
     (define (has-box? t) (and (pair? t) (not (eq? (car t) 'lambda)) (or (eq? (car t) 'scm2cpp-box) (ormap has-box? (cdr t)))))
     (match (vtype x) [`(scm2cpp-box ,t) (has-box? t)] [t (has-box? t)])))
  (compute-param-liveness! expr-alpha)
  (follow-vectors! expr-alpha)
  (define asked-lengths (lengths-asked expr-alpha))
  (integ-reset!)

  (capi-reset!)

  ;; the top-level variables that a function before their definition uses,
  ;; under --cuda by a function it calls, too (cuda-globals), or a closure in
  ;; their own value, as in (define ones (cons 1 (delay ones))): they are
  ;; declared with the functions
  ;;[ja] 定義より前の関数が使う大域変数と、自分の値の中のクロージャが使う大域変数は、関数と一緒に先頭で宣言する。
  ;;[ja] --cuda では、呼び出した関数が使うものも。
  (define used-early (make-hasheq))
  (for/fold ([seen (hasheq)]) ([f (cdr expr-alpha)])
    (match f
      [`(define ,(? symbol? X) ,E) #:when (or (hash-ref seen X #f) (sexp-occurs? X E)) (hash-set! used-early X #t)]
      [_ (void)])
    (let see ([e (match f
		   [`(define (,(? symbol? F) ,_ ...) ,_ ...) #:when (cuda-mode?)
		    (append (hash-ref fn-globals-read F '()) (hash-ref fn-globals-written F '()) f)]
		   [_ f])]
	      [seen seen])
      (cond [(pair? e) (see (cdr e) (see (car e) seen))] [(symbol? e) (hash-set seen e #t)] [else seen])))
  (map
   cdefs (cdr expr-alpha))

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
        "modulo" "div" "expt" "shift" "is_integer" "lv" "elem_t" "wider_t" "held_t" "len_of" "ref" "copied"  ; arithmetic helpers beside min2 max2
        "box" "make_box" "unbox" "set_box" "keep" "held_as"
        "omp_team"))  ; the team size on every omp directive; defined above the gate
    ;;[ja] 生成テキスト txt が最小ランタイムだけで足りるかを返す。
    ;;[ja] boost、list や map、std::function、make_promise が出ず、
    ;;[ja] scm2cpp:: の参照がすべて許可一覧に載っていれば真。
    (define (minimal-text? txt)
      (and (not (regexp-match? #rx"boost" txt))
           ;; closures and promises call into the full runtime without
           ;; a scm2cpp:: prefix, so their type and builder are
           ;; disqualifiers in their own right
           (not (regexp-match? #rx"std::map|std::function|make_promise"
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
    ;; (system* closes what it opens; `process` would leave three files open
    ;; for each call, and a run of many translations could open no more)
    (let ([astyle (find-executable-path "astyle")] [nowhere (open-output-nowhere)])
      (when astyle
        (parameterize ([current-input-port (open-input-bytes #"")] [current-output-port nowhere] [current-error-port nowhere])
          (system* astyle "--delete-empty-lines" tmp))))    ; (those inside functions, too)
    (let ([result (file->string tmp)])
      (delete-directory/files dir)
      result)))

;;[ja] ============================================================
;;[ja] 外部入口。ソース文字列と型注釈文字列を受け、
;;[ja] (ヘッダ文字列 本体文字列 "") を返す(scm2cpp-match-list)。流れは:
;;[ja]   1. declare-names        — 型注釈(.typ)を環境に登録
;;[ja]   2. source-passes        — Scheme から Scheme への書き換えを、表の順に
;;[ja]   3. scm2cpp-match-values — 上の巨大関数で型推論+ C++ 生成
;;[ja]   4. astyle 整形(cpp-code-string-indent)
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
;; saved file must give the same C++ as the run that saved it -- but for the
;; products under --derive alone: Racket has no scm2cpp-loops.hpp, so in the
;; file they are loops, and it is a run of its own that saves it
;; (scm2cpp-match-list).
(define (save-scm-maybe expr)
  (let ([path (getenv "SCM2CPP_SAVE_SCM")])
    (when (and path (non-empty-string? path) (not (eq? (blas-mode) 'loops)))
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
            (cond
              ;; a range that ends at 2.5 has no place in a table; the loop knows where to stop
              [(and (pair? done) (not (whole-indexes? out)))
               (eprintf "range-fold: none, a range would not end at an integer\n")
               prog]
              [else
               (for ([d done])
                 (eprintf "range-fold: ~a rank ~a\n" (car d) (cadr d)))
               ;; integer tables in int64: prefix sums outgrow the elements
               (add-int64-elem-names! tabs)
               out]))))))

;;[ja] --derive の実装。SCM2CPP_DERIVE=1 のとき、マクロ展開前の
;;[ja] プログラムを受け取り、各関数の with-arrays 宣言から配列の形を取って
;;[ja] 座標降下の残差更新を差分化(rewrite-derive.scm)し、導出後の
;;[ja] プログラムを返す。どの仮引数が出力か、どの変数が見えないところで
;;[ja] 書かれるかは、導出をしない場合のプログラムを追って決める
;;[ja] (follow-as-is!)。出力である作業ベクトルは最後に復元され、
;;[ja] そうでなければ省く。
;;[ja] 何かが導出された関数ごとに "derive: f: raise differencing" を
;;[ja] 標準エラーに報告する。無効時は受け取ったものをそのまま返す。
;; With --derive the source is read before macro expansion -- that is
;; where the with-arrays declarations still stand -- and each function
;; that declares its shapes is offered to the derivation, in one spelling.
;; Which of its parameters are outputs comes from the liveness pass over the
;; program as it is, so a residual the caller reads is restored and one
;; nobody reads is not.  The derived program then takes the ordinary
;; road: expansion lowers the array forms the derivation wrote.
(define (derive-source-maybe forms)
  ;; nothing to derive where nothing declares a shape; a macro may hide what it writes
  (define opened
    (and (derive-enabled?) (memq 'with-arrays (flatten forms)) (expand-own-macros forms "nothing is derived")))
  (cond
    [(not opened) forms]
    [else
     (define (followed program)
       (follow-as-is! program)
       (lambda (g ps)
	 (if (hash-has-key? top-function-forms g)
	     (for/list ([i (function-output-params g)] #:when (< i (length ps))) (list-ref ps i))
	     ps)))
     (define derived (derive-program opened followed))
     (for ([entry (derive-log)])
       (eprintf "derive: ~a: ~a\n" (car entry)
                (string-join (map symbol->string (cdr entry)) " ")))
     derived]))

;; Follows the program FORMS as it goes on without a derivation: which
;; parameters are outputs, which names may be one vector, what each function
;; touches (write-analysis.scm, vector-flow.scm).  out-of-sight.scm asks those
;; tables; where the program does not go on, they are empty, and it says yes to
;; everything.  The warnings come when the program takes the same way again.
;;[ja] 導出をしない場合にプログラムが通る段階をひととおり通し、どの仮引数が出力か、どの名前が同じベクタかも
;;[ja] しれないか、各関数が何に触れるかの表を作る(out-of-sight.scm が使う)。途中で止まるプログラムなら表は空にして、
;;[ja] すべて「変わりうる」と答えさせる。警告は、あとで同じ段階を通るときに出る。
(define (follow-as-is! forms)
  (define program
    (with-handlers ([exn:fail? (lambda (e) '(begin))])
      (parameterize ([current-error-port (open-output-nowhere)])
	(for/fold ([p forms]) ([pass passes-to-plain-forms]) (pass p)))))
  (types-by! (lambda (e) #f))
  (compute-param-liveness! program)
  (follow-vectors! program)
  (compute-param-liveness! program read-by-another-name?))

;;[ja] --blas / --cublas: 導出直後・展開前に、matmul 形を束縛の宣言する
;;[ja] BLAS 演算の呼び出しへ置換する (rewrite-blas.scm)。--derive だけのときは
;;[ja] 翻訳器のヘッダ scm2cpp-loops.hpp の関数へ。積のないプログラムなら何もしない。
;; With SCM2CPP_BLAS set, the matrix products (written by the
;; derivation or by hand) become calls of the ops the BLAS binding
;; declares, before the expansion would lower them to loops; with --derive
;; alone, those of bindings/loops-binding.scm.  The
;; binding is loaded here so the pass knows which ops it declares.
;; The program's own macros are opened before that: a product may stand in one.
;; Calls of the Scheme functions the binding has an op for become that
;; op first (lower-library-calls: sym-eigen.scm's sym-eigen as LAPACK's dsyevd).
;; A matrix is uploaded to the device once if nothing changes it, and the
;; loops of a product may read what they have written, if it goes by two names:
;; that takes the tables of follow-as-is!, for the program as it is now.
(define (lower-blas-maybe forms)
  (define names (if (blas-mode) (flatten forms) '()))
  (define products? (or (memq 'matmul names) (memq 'contract names)))
  (cond
    [(or (not (blas-mode)) (and (eq? (blas-mode) 'loops) (not products?))) forms]
    [else
     (load-binding! (blas-binding-path))
     (define opened (and products? (expand-own-macros forms "its products are loops")))
     (define called (lower-library-calls (or opened forms) binding-op?))
     (cond [opened (when (memq (blas-mode) '(cublas loops)) (follow-as-is! called))
		   (lower-blas-forms called binding-op?)]
	   [else called])]))

;; What the program goes through before it is C++, in this order.  The
;; first three take and give its top-level forms, the others the program as
;; one form, (begin FORM ..).
;;[ja] C++ になる前にプログラムが通る段階。上から順に。最初の 3 つはトップレベルの式のリスト、
;;[ja] そのあとは (begin 式 ..) という 1 つの式を受け取って返す。
(define passes-to-plain-forms
  (list expand-macros
	(lambda (forms) (cons 'begin forms))
	same-in-cxx
	operator-values
	take-int64-elements
	note-big-elements!
	rewrite-named-let
	counted-loops
	long-lived-closures
	index-repointed-rows
	long-lived-vectors
	assign-convert))
(define source-passes
  (append
   (list derive-source-maybe		; --derive
	 lower-blas-maybe)		; --blas, --cublas, and --derive
   passes-to-plain-forms
   (list one-function-per-vector-shape	; a copy per element type of vector argument
	 note-global-variables!
	 lower-range-folds-maybe	; -I
	 save-scm-maybe			; --save-scm
	 empty-lists-by-name)))

;;[ja] 翻訳の外部入口。呼ぶたびに宣言表と未知型リストを空にしてから始め、
;;[ja] 整形済みのヘッダ文字列と本体文字列と空文字列のリストを返す。
(define (scm2cpp-match-list source declarationstr)
  (set!declarations '())
  (set!unknown-type-list '())
  (types-by! (lambda (e) #f))		; the types of the program before say nothing
  (declare-names (call-with-input-string declarationstr read))
  (define forms (call-with-input-string source (lambda (in) (port->list read in))))
  (define (passed) (for/fold ([program forms]) ([pass source-passes]) (pass program)))
  ;; what --save-scm saves under --derive alone, its products as loops (save-scm-maybe)
  ;;[ja] --derive だけのとき --save-scm が保存するのは、積をループにしたプログラム。そのために段階をもう 1 度通す。
  (when (and (getenv "SCM2CPP_SAVE_SCM") (eq? (blas-mode) 'loops))
    (parameterize ([products-as-loops? #t] [current-error-port (open-output-nowhere)]) (passed)))
  (call-with-values
    (lambda () (scm2cpp-match-values (passed)))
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
	(if (or (parallel-mode? "gpu" "acc" "thrust")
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


;; for a test that looks at the program after the derivation (test-sides.rkt)
(module+ passes (provide derive-source-maybe))

;; Whole-program translation of the two strings above, checked on
;; the C++ the translator returns (the debug trace it prints on the
;; way is swallowed).  Every type here resolves concretely, so the
;; text is the same on every run.
(module+ test
  ;; the tests of the modules this file is built on run with its own
  (require (submod "scope.scm" test) (submod "array-macros.scm" test) (submod "macro-expand.scm" test) (submod "rewrite-cxx.scm" test)
	   (submod "rewrite-forms.scm" test) (submod "held-vectors.scm" test) (submod "closure-boxes.scm" test) (submod "shape-templates.scm" test)
	   (submod "let-floating.scm" test) (submod "counted-loops.scm" test) (submod "one-spelling.scm" test) (submod "write-analysis.scm" test) (submod "out-of-sight.scm" test) (submod "vector-flow.scm" test) (submod "loop-dependence.scm" test)
	   (submod "integral-image.scm" test) (submod "rewrite-rangefold.scm" test) (submod "sexp-walk.scm" test) (submod "array-terms.scm" test) (submod "rewrite-blas.scm" test) (submod "rewrite-products.scm" test)))
(module+ test
  (require racket/runtime-path)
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
  (define (cxx src) (apply string-append (translate src "()")))
  ;; every head the emitter and the inferencer have a clause for, and
  ;; every function of the runtime, stands in translated-primitives
  ;; (alpha-conv.scm): a lambda does not capture it, and a function of the
  ;; program's under its name is kept apart
  (define-runtime-path here ".")
  (define (clause-heads file)
    (define heads (make-hasheq))
    (define (head! h)
      (match h
        [(or (? symbol? x) (list 'unquote (list 'quote (? symbol? x)))) (hash-set! heads x #t)]
        [(list 'unquote (list (or 'or 'and) ps ...)) (for ([p ps]) (head! (list 'unquote p)))]
        [_ (void)]))
    (define (walk e)
      (match e [(list 'quasiquote (cons h _)) (head! h)] [_ (void)])
      (when (pair? e) (walk (car e)) (walk (cdr e))))
    (call-with-input-file (build-path here file)
      (lambda (in)
        (read-line in)                  ; #lang
        (for ([form (in-port read in)]) (match form [(list* 'module+ _) (void)] [_ (walk form)]))))
    (hash-keys heads))
  (check-equal? (sort (for/list ([h (append (clause-heads "scm2cpp-match.scm") (clause-heads "type-infer-hm.scm")
                                            (map car cpp-function-name-correspond-alist))]
                                 #:unless (or (translated-primitive? h)
                                              (memq h '(hash integral-image scm2cpp-stream))))      ; types
                        h)
                      symbol<?)
                '())
  ;; ... and so do the operators whose types the lists there say
  (check-equal? (filter-not translated-primitive? (append op-float->float op-num-num->num op-num-num->bool)) '())
  ;; integer division takes a double for the integer it holds
  (check-regexp-match #px"\\(\\(std::int64_t\\)n / 2\\)" (cxx "(define (f n) (* 1.0 n (quotient n 2)))"))
  (check-regexp-match #px"\\(k / 2\\)" (cxx "(define (main) (let ((k 7)) (display (quotient k 2)) 0))"))
  ;; one double makes doubles of a literal's numbers, its rows included,
  ;; and an unnamed fill has the type of its arithmetic
  (check-regexp-match #px"make_array<double>\\(1,0\\),scm2cpp::make_array<double>\\(0,2\\.5\\)"
                      (cxx "(define (main) (let ((m (vector (vector 1 0) (vector 0 2.5)))) (display (vector-ref (vector-ref m 0) 1)) 0))"))
  (check-regexp-match #px"make_array<int>\\(1,0\\),scm2cpp::make_array<int>\\(0,2\\)"
                      (cxx "(define (main) (let ((m (vector (vector 1 0) (vector 0 2)))) (display (vector-ref (vector-ref m 0) 1)) 0))"))
  (check-regexp-match #px"return std::vector<double>\\(n,\\(x\\+1\\)\\)"
                      (cxx "(define (f n x) (make-vector n (+ x 1))) (define (main) (display (vector-ref (f 3 1.5) 0)) 0)"))
  ;; a quotient of integers, of which a let has one, is a double
  (check-regexp-match #px"std::int64_t b = \\(a\\+1\\);\\s+return \\(1\\.5\\+\\(double\\(b\\)/8\\)\\)"
                      (cxx "(define (f a) (+ 1.5 (let ((b (+ a 1))) (/ b 8)))) (define (main) (display (f 9)) 0)"))
  ;; a vector handed back goes to a parameter that is written as an
  ;; lvalue, and to one that is read as it is
  (define ret-out
    (cxx (string-append "(define (mk x) (let ((w (make-vector 3 x))) (vector-set! w 1 0.5) w))"
                        "(define (put! v) (vector-set! v 0 1.0) (vector-ref v 1)) (define (get v) (vector-ref v 0))"
                        "(define (main) (display (put! (mk 1.5))) (display (get (mk 2.5))) 0)")))
  (check-regexp-match #px"put\\(scm2cpp::lv\\(mk\\(1\\.5\\)\\)\\)" ret-out)
  ;; (vector-copy v) is a copy where a reference would take v, too; what a
  ;; loop written as a function object is given goes as any argument does
  (define copy-out
    (cxx (string-append "(define (put! v) (vector-set! v 0 9.0) (vector-ref v 0)) (define (mk n) (make-vector n 1.5))"
                        "(define (f a n) (put! (vector-copy a)))"
                        "(define (h n) (let loop ((i 0) (v (if (> n 3) (mk n) (make-vector n 2.0))))"
                        "  (if (< i n) (begin (vector-set! v i 0.5) (+ 0.0 (loop (+ i 1) v))) (vector-ref v 0))))"
                        "(define (main) (let* ((n 4) (a (make-vector n 2.0))) (display (f a n)) (display (h n)) 0))")))
  (check-regexp-match #px"put\\(scm2cpp::lv\\(scm2cpp::copied\\(a\\)\\)\\)" copy-out)
  (check-regexp-match #px"loop\\(0,scm2cpp::lv\\(" copy-out)
  (check-regexp-match #rx"define SCM2CPP_MINIMAL" copy-out "copied is in the part of the header a numeric kernel keeps")
  (check-regexp-match #px"get\\(mk\\(2\\.5\\)\\)" ret-out)
  ;; One vector under two names.  A let's name is a reference, or a view
  ;; where the vector is one; const where it is only read; a vector the
  ;; expression makes stands beside the name.
  (define (flat s) (regexp-replace* #px"\\s+" s ""))	; the blanks are astyle's, where there is one
  (define-syntax-rule (check-texts src text ...)
    (let ([out (flat (cxx src))]) (check-true (string-contains? out (flat text)) (format "~a~n~a" text out)) ...))
  (define (on-vectors f call)           ; F called with vectors of run-time and of constant length
    (string-append f "(define (main) (let* ((n 3) (v (make-vector n 1.0)) (w (make-vector n 2.0)) (p (make-vector 3 1.0)) (q (make-vector 3 2.0))) (display " call ") 0))"))
  (define second-name "(define (f a) (let ((d a)) (vector-set! d 0 9.0) (vector-ref a 0)))")
  (check-texts (on-vectors second-name "(f v)") "scm2cpp::span<double> d = a;")
  (check-texts (on-vectors second-name "(f p)") "std::array<double,3> & d = a;")
  (check-texts (on-vectors "(define (f m) (let ((r (vector-ref m 1))) (let ((v r)) (+ (vector-ref v 0) (vector-ref r 1)))))" "(f (vector p q))")
               "const std::array<double,3> & r = m[1]; const std::array<double,3> & v = r;")
  (check-texts (on-vectors "(define (f a k n) (let ((d (if (= k 0) a (make-vector n 5.0)))) (vector-set! d 0 9.0) (vector-ref d 1)))" "(f v 1 n)")
               "std::vector<double> d_made; scm2cpp::span<double> d = (k == 0) ? scm2cpp::span<double>(a) : scm2cpp::span<double>((d_made = std::vector<double>(n,5.0)));")
  ;; ... a view made for the call is no lvalue, which a function that has copies takes where it writes: a template then
  (check-texts (on-vectors "(define (one! a) (vector-set! a 0 9) (vector-ref a 1)) (define (f a n) (one! (if (= n 3) a (vector 1.5 2.5))))" "(+ (f v n) (one! (vector 1 2)))")
               "one(scm2cpp::lv(( (n == 3) ? scm2cpp::span<double>(a) : scm2cpp::span<double>(scm2cpp::lv(scm2cpp::make_array(1.5,2.5))) )))")
  ;; a loop's variable that is one vector after another is a view, one made
  ;; at a step stands beside it, and what is handed back is a copy
  (define turns "(define (f a b n) (do ((k 0 (+ k 1)) (x a y) (y b x)) ((= k n) (vector-ref x 0)) (vector-set! x 0 (vector-ref y 1))))")
  (check-texts (on-vectors turns "(f v w n)") "scm2cpp::span<double> x = a; scm2cpp::span<double> y = b;")
  (check-texts (on-vectors turns "(f p q n)") "scm2cpp::ref<std::array<double,3>> x = a; scm2cpp::ref<std::array<double,3>> y = b;")
  (check-texts (on-vectors (string-append "(define (next x n) (make-vector n (* 0.5 (vector-ref x 0))))"
                                          "(define (f a n) (let loop ((k 0) (x a)) (if (= k 3) x (loop (+ k 1) (next x n)))))")
                           "(vector-ref (f v n) 0)")
               "std::vector<double> x_made; scm2cpp::cspan<double> x = a; for( std::int64_t k = 0 ; k < 3 ; k += 1 ) { x = (x_made=::next(x,n)); }" "= (x_made = ::next(x,n));" "return scm2cpp::copied(x);")
  ;; ... a copy of a view of a constant length is a std::array yet, and no row beside vectors of other lengths
  (check-texts (on-vectors "(define (f a b n) (do ((k 0 (+ k 1)) (x b b) (s 0.0 (+ s (let ((m (vector x (vector-ref a 1)))) (vector-ref (vector-ref m k) 1))))) ((= k n) s)))" "(f (vector (vector 5 0 1) (vector 0.25 0.5)) (vector 1.5 2.5) 2)")
               "scm2cpp::ref<const std::array<double,2>> x = b;" "scm2cpp::make_array(scm2cpp::held_as<std::vector<double>>(scm2cpp::copied(x)),scm2cpp::held_as<std::vector<double>>(a[1]))")
  ;; ... one that takes the vector of a written one is written, too; and one
  ;; that set! gives another vector is the loop's own
  (check-texts (on-vectors "(define (f a b n) (do ((k 0 (+ k 1)) (x a (if (= k 1) y x)) (y b x)) ((= k n) (vector-ref y 0)) (vector-set! y 0 (vector-ref x 1))))" "(f v w n)")
               "f( scm2cpp::span<double> a, scm2cpp::span<double> b, std::int64_t n )" "scm2cpp::span<double> x = a; scm2cpp::span<double> y = b;")
  (check-texts (on-vectors "(define (f a n) (let next ((k 0) (y a)) (if (< k n) (begin (set! y (make-vector n (vector-ref y 0))) (+ (vector-ref y k) (next (+ k 1) y))) 0.0)))" "(f v n)")
               "double operator()( std::int64_t k, std::vector<double> y ) { if( k < n ) { y = std::vector<double>(n,y[0]) ;")
  ;; ... and a parameter of a loop that is more than one is const by itself
  (define (both-names body)
    (on-vectors (string-append "(define (f a b n) (let go ((i 0) (x a) (y b)) (if (< i n) " body " 0.0)))") "(f v w n)"))
  (check-texts (both-names "(+ (vector-ref x i) (go (+ i 1) x y))") "scm2cpp::cspan<double> x, scm2cpp::cspan<double> y )")
  (check-texts (both-names "(begin (vector-set! y i 0.0) (+ (vector-ref x i) (go (+ i 1) x y)))") "scm2cpp::cspan<double> x, scm2cpp::span<double> y )")
  ;; an argument of constant length stays one where the parameter is a view
  (check-texts (on-vectors "(define (f a b) (+ (vector-ref a 0) (vector-ref b 1)))" "(+ (f v p) (f p v))")
               "f( scm2cpp::cspan<double> a, scm2cpp::cspan<double> b )" "std::array<double,3> p = ")
  ;; where a name cannot stay with its vector there is a copy, or, if one
  ;; of the two is written, both have its box
  (define (said src) (let ([err (open-output-string)]) (parameterize ([current-error-port err]) (cxx src)) (get-output-string err)))
  (define (re-pointed use)
    (string-append "(define (f n) (let ((w (make-vector n 1.0))) (let ((h (lambda (q) (set! w (make-vector n q)) (vector-ref w 0)))) (let ((v w)) (h 2.0) " use "))))"
                   "(define (main) (display (f 3)) 0)"))
  (check-texts (re-pointed "(vector-set! v 1 7.0) (vector-ref w 1)")
               "scm2cpp::set_box (w, scm2cpp::make_box (std::vector<double>(n,q))) ;"
               "scm2cpp::box< std::vector<double> > v_box = scm2cpp::unbox (w); std::vector<double> & v = scm2cpp::unbox (v_box); h(2.0) ; v[ 1 ] = 7.0 ;")
  (check-texts (re-pointed "(vector-ref v 1)") "std::vector<double> v = scm2cpp::copied(scm2cpp::unbox (w));")
  (for ([use '("(vector-set! v 1 7.0) (vector-ref w 1)" "(vector-ref v 1)")]) (check-equal? (said (re-pointed use)) ""))
  ;; eqv? and equal? tell 2 from 2.0, eq? a tuple from its copy; '() is asked for by null?
  (let ([with-main (lambda (test) (format "(define (f x n l) ~a) (define (main) (display (f 1.5 2 (list 1 2))) 0)" test))])
    (for ([test '("(eqv? (vector-length (vector 1 2)) 2.0)" "(eq? l '())" "(equal? x 1.5)" "(eqv? x n)" "(eq? l l)" "(let ((t (list n \"a\"))) (eq? t t))")]
          [code '("return false ;" "return scm2cpp::is_null (l) ;" "return scm2cpp::is_equal (x, 1.5) ;" "return scm2cpp::is_eqv (x, n) ;" "return scm2cpp::is_eq (l, l) ;" "scm2cpp::is_eq (t, t)")]
          [warning (list #f #f #f #rx"has a real and an integer" #f #rx"asks whether two lists are one")])
      (check-texts (with-main test) code)
      (if warning (check-regexp-match warning (said (with-main test))) (check-equal? (said (with-main test)) ""))))
  ;; two kinds of value in one place get a warning, but not those of a statement; a string is no number, as its address is
  ;;[ja] 1 つの場所に種類の違う値が来たら警告する。値を使わない文は数えない。文字列は数ではない(番地を数にしない)。
  (let ([with-main (lambda (body) (format "(define (f n) ~a) (define (main) (display (f 3)) 0)" body))])
    (for ([body '("(let ((best #f)) (set! best n) best)" "(if (> n 2) n #f)" "(let ((v (vector 1 2))) (vector-set! v 0 #\\a) (vector-ref v 0))"
                  "(if (> n 2) '() n)" "(if n 1 2)" "(cond ((> n 5) \"a\") ((> n 2) n) (else 0))")]
          [place '("#t or #f" "a number" "a number" "a number" "#t or #f" "a string")]
          [value '("a number" "#t or #f" "a character" "the empty list" "a number" "a number")])
      (check-regexp-match (regexp (string-append "^warning: " value " stands where " place " does [(]in (?:f|main)[)]; C[+][+] has one type for a place[^\n]*\n$")) (said (with-main body))))
    (for ([body '("(if (> n 2) (begin (display n) 1) #f) n" "(do ((i 0 (+ i 1))) ((= i n) n) (cond ((> i 1) 0) (else #f)))"
                  "(for-each (lambda (x) (if (> x n) 1 #f)) (list 1 2)) n" "(when (> n 2) (let ((k n)) (if (> k 1) k #t))) n" "(if (equal? #t 1) n 0)")])
      (check-equal? (said (with-main body)) ""))
    (check-regexp-match #rx"^warning: [(]not ..[)] has the number n as an operand: Scheme takes every number as true, C[+][+] takes 0 as false\n$" (said (with-main "(if (not n) 1 2)"))))
  (check-texts "(define (show x) (display x) 0) (define (main) (show 1) (show \"a\") (display (car (list \"a\"))) 0)" "show(1) ; show(std::int64_t{\"a\"}) ;")
  ;; a function whose types inference leaves open is a C++ template; a call of it hands vectors over as any call does
  ;;[ja] 推論で型が決まらない関数は C++ のテンプレートになる。その呼び出しも、ベクタの渡し方はほかと同じ。
  (let ([library (lambda (v) (format (string-append "(define (put! v x y) (vector-set! v 0 2.0) (if (> x y) x y)) (define (make n) (make-vector n 1.0))"
                                                    " (define (f n c x y) (let ((a (make n))) (put! ~a x y) (if (> (vector-ref a 0) 1.0) x y)))") v))])
    (check-texts (library "a") "put(a,x,y)")
    (check-texts (library "(make (+ n 1))") "put(scm2cpp::lv(make(std::int64_t((n+1)))),x,y)")
    (check-texts (library "(if c a (make n))") "put(( (c) ? scm2cpp::span<double>(a) : scm2cpp::span<double>(scm2cpp::lv(make(n))) ),x,y)"))
  ;; a number that turns out to be a real after the place that reads it, and
  ;; what is made in the arm of an if: each at the type of the place it goes to
  (let ([main " (define (main) (display (f 3)) 0)"])
    (check-texts (string-append "(define (f n) (let loop ((i 0) (s 0) (x 0)) (if (= i n) s (loop (+ i 1) (+ s x) (+ x 0.5)))))" main)
                 "double s = 0;" "double x = 0;")
    (check-texts (string-append "(define (f n) (let ((w (make-vector n 0.5))) (let ((u (if (> n 3) (make-vector n 0) w))) (vector-ref u 0))))" main)
                 "std::vector<double> u = ( ( n > 3 ) ? (std::vector<double>(n,0)) : (w) );"))
  ;; ... what a closure gives, too
  (check-texts (string-append "(define (f n) (let ((g (lambda () (make-vector n 2))) (m (make-vector 2 (make-vector n 0.5))))"
                              " (vector-set! m 1 (g)) (vector-set! (vector-ref m 1) 0 0.25) (vector-ref (g) 1))) (define (main) (display (f 3)) 0)")
               "return std::vector<double>(n,2) ;")
  ;; a list has one type of element, the widest, or is a tuple, and is written at the type of the place it goes to
  (check-texts (string-append "(define (total l) (if (null? l) 0 (+ (car l) (total (cdr l)))))"
                              "(define (f k x) (let ((l (list 1 k))) (+ (total (cons x l)) (total (list (* k k) (* x x) 1)))))"
                              "(define (main) (display (f 3 0.5)) 0)")
               "scm2cpp::list< std::int64_t > l = scm2cpp::list<std::int64_t>{1,k};"
               "total(scm2cpp::cons (x , scm2cpp::list_as<double >(l)))"
               "scm2cpp::list<double>{double((k*k)),(x*x),1}")
  (check-texts (string-append "(define (f n x) (let ((v (make-vector n x))) (list v (* 2 n) \"ab\")))"
                              "(define (main) (let ((r (f 3 0.5))) (display (+ (vector-ref (car r) 0) (list-ref r 1)))) 0)")
               "boost::fusion::make_list(v,(2*n),\"ab\")" "boost::fusion::at_c<1>(r)")
  (check-texts "(define (f c x) (let ((p (if c (list 1 \"a\") (list x \"bc\")))) (car p))) (define (main) (display (f #t 0.5)) 0)"
               "(boost::fusion::list< double,std::string >(1,\"a\")) : (boost::fusion::list< double,std::string >(x,\"bc\"))")
  ;; ... so are what reverse and make-list give, and a choice between lists of several types
  (check-texts (string-append "(define (f c x) (let* ((l (list 1 2 3)) (r (reverse l)) (p (reverse (list 1 \"a\" x))) (m (make-list 4 x)))"
                              " (+ (length r) (car p) (length (if c (list 1 2) (list x))) (car (reverse (append l m))) (car (list-tail (list 1 x) (length m))))))"
                              " (define (main) (display (f #t 0.5)) 0)")
               "scm2cpp::list< std::int64_t > r = scm2cpp::reverse (l);"
               "boost::fusion::list< double,std::string,std::int64_t > p = scm2cpp::reverse (boost::fusion::make_list(1,\"a\",x));"
               "scm2cpp::list< double > m = scm2cpp::list<double>(4,x);"
               "scm2cpp::length (( ( c ) ? (scm2cpp::list<double>{1,2}) : (scm2cpp::list<double>{x}) ))"
               "scm2cpp::reverse (scm2cpp::append (scm2cpp::list_as<double >(l) , m))"
               "scm2cpp::list_tail (scm2cpp::list<double>{1,x} , scm2cpp::length (m))")
  (check-texts "(define (f v) (let ((r (reverse (list v 2)))) (vector-ref (cadr r) 0))) (define (main) (display (f (vector 0.5))) 0)"
               "boost::fusion::list< std::int64_t,std::array<double,1> > r")
  (check-regexp-match #rx"a list of .String Double. is gone through"
                      (said "(define (f i) (let ((r (list \"a\" 2.5))) (list-ref r i))) (define (main) (display (f 1)) 0)"))
  ;; a place that is given vectors of several lengths is a std::vector, others stay arrays;
  ;; its elements are reals where one of the vectors has them, whoever made the others
  (check-texts (string-append "(define (f c n) (let ((v (vector 0.5 1.5)) (w (vector 0.5 1.5))) (if c (set! v (make-vector n 2))) (if c (set! w (vector 2 3)))"
                              " (+ (vector-length v) (vector-length w)))) (define (main) (display (f #t 3)) 0)")
               "std::vector<double> v = scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array(0.5,1.5)); std::array<double,2> w ="
               "v = std::vector<double>(n,2) ;" "w = scm2cpp::make_array<double>(2,3) ;" "return (std::int64_t((v).size())+2) ;")
  (check-texts (string-append "(define (ones n) (make-vector n 1)) (define (f n) (let ((m (make-vector 3 (vector 0.5)))) (vector-set! m 1 (ones n)) (vector-set! m 2 (vector))"
                              " (vector-length (vector-ref m 1)))) (define (main) (display (f 3)) 0)")
               "std::vector<double>(n,1) ;" "std::array<std::vector<double>,3> m =" "m[ 2 ] = std::vector<double>() ;")
  ;; ... what a function gets from others says nothing of the length of the rows it is handed ..
  (check-texts (string-append "(define (total v) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i (vector-length v))) (set! s (+ s (vector-ref v i)))) s))"
                              "(define (all m) (+ (total (vector-ref m 0)) (total (vector-ref m 1))))"
                              "(define (main) (display (+ (all (vector (vector 1.0 2.0) (vector 3.0 4.0))) (total (vector 1.0 2.0 3.0)))) 0)")
               "total( scm2cpp::cspan<double> v )" "all( const std::array<std::array<double,2>,2> & m )")
  ;; ... a longer row that it puts among them does, wherever the array was made; and so do the vectors of a list
  (check-texts (string-append "(define (f m n) (vector-set! m 0 (make-vector n 0.5)) (vector-length (vector-ref m 0)))"
                              "(define (main) (let ((a (vector (vector 0.5 2.0) (vector 3 3)))) (display (f a 4))"
                              " (for-each (lambda (r) (display (vector-ref r 0))) (list (vector 1 2 3) (vector-ref a 1)))) 0)")
               "f( std::array<std::vector<double>,2> & m, std::int64_t n )" "std::array<std::vector<double>,2> a ="
               "scm2cpp::list<std::vector<double>> {scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array<double>(1,2,3)),")
  ;; ... and the rows that vector-map makes, and a row that is one of two
  (check-texts (string-append "(define (f c n) (let ((m (vector (make-vector n 0.5) (if c (vector 1 2) (vector 1.5 2.5 3.5))))) (vector-ref (vector-ref m 1) 0)))"
                              "(define (main) (let ((r (vector-map (lambda (k) (vector k (* 2 k))) (vector 1 2)))) (vector-set! r 1 (vector 0.5))"
                              " (display (+ (f #t 3) (vector-ref (vector-ref r 1) 0)))) 0)")
               "( ( c ) ? (scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array<double>(1,2))) :"
               "std::array<std::vector<double>,2> r = scm2cpp::vector_map (")
  ;; ... and a choice between them, one of which may be written, a view, whose length is asked of it
  (check-texts (string-append "(define (f a n) (let ((v (vector 1.0 2.0))) (let ((w (if (> n 2) a v))) (vector-set! w 0 5.0) (vector-ref v 0))))"
                              "(define (g c b) (let ((v (vector 1.0 2.0))) (+ (vector-length (if c b v)) (vector-length (if c v (vector 1 2))))))"
                              "(define (main) (display (f (vector 1.0 2.0 3.0) 3)) (display (g #t (vector 1.0 2.0 3.0))) 0)")
               "scm2cpp::span<double> w = (n > 2) ? scm2cpp::span<double>(a) : scm2cpp::span<double>(v);"
               "(( (c) ? scm2cpp::cspan<double>(b) : scm2cpp::cspan<double>(v) )).size())+2) ;")
  ;; ... and a local function that gives it another one has it by reference
  (check-texts (string-append "(define (f a b) (let ((h (make-hash)) (v a)) (define (next! k) (set! v b) (vector-set! v k 1.0) (hash-set! h k v) k)"
                              " (next! 0) (vector-set! (hash-ref h 0) 1 2.0) (vector-ref v 1)))"
                              "(define (main) (let ((n 3)) (display (f (make-vector n 0.0) (make-vector n 5.0)))) 0)")
               "scm2cpp::box< std::vector<double> > & v;")
  ;; A vector that a table has as well is in a box: the table has the handle,
  ;; and the name is a reference to what is in it.  So is the one row in every
  ;; place of an array.  In a table with vectors of several lengths each is a
  ;; std::vector.
  (check-texts (string-append "(define (main) (let* ((h (make-hash)) (n 3) (a (make-vector n 0.0)))"
                              " (hash-set! h 1 a) (vector-set! (hash-ref h 1) 0 2.0) (display (vector-ref a 0)) 0))")
               "std::unordered_map< std::int64_t,scm2cpp::box< std::vector<double> > > h;"
               "scm2cpp::box< std::vector<double> > a_box = scm2cpp::make_box (std::vector<double>(n,0.0)); const std::vector<double> & a = scm2cpp::unbox (a_box);"
               "h[ 1 ] = a_box ; scm2cpp::unbox (h.at(1))[ 0 ] = 2.0 ;")
  (check-texts "(define (main) (let ((m (make-vector 3 (make-vector 2 0.0)))) (vector-set! (vector-ref m 0) 1 2.0) (display (vector-ref (vector-ref m 2) 1)) 0))"
               "std::array<scm2cpp::box< std::array<double,2> >,3> m =" "scm2cpp::unbox (m[0])[ 1 ] = 2.0 ; std::cout << scm2cpp::unbox (m[2])[1] ;")
  (check-texts (string-append "(define (main) (let ((h (make-hash)) (a (make-vector 2 0.0))) (hash-set! h 0 a) (hash-set! h 1 (make-vector 5 1.0))"
                              " (vector-set! (hash-ref h 0) 0 2.0) (display (vector-ref a 0)) 0))")
               "scm2cpp::box< std::vector<double> > a_box = scm2cpp::make_box (scm2cpp::filled_array<double,2>(0.0));")
  ;; a table that a variable is given is made by its type
  (check-texts (string-append "(define (main) (let ((h (make-hash)) (t (make-hash))) (hash-set! h 0 1.5) (hash-set! t 0 h) (set! h (make-hash)) (hash-set! h 0 2.5)"
                              " (hash-set! (hash-ref t 0) 1 0.5) (display (hash-ref (hash-ref t 0) 0)) (display (hash-ref h 0)) 0))")
               "h = scm2cpp::make_box (std::unordered_map< std::int64_t,double >()) ;")
  ;; what a choice comes to where nobody wants its value need not be of one type
  (check-texts "(define (f m a n k) (vector-set! a 0 (vector-ref (begin (if (> k 1) (vector-set! m 1 (make-vector n 1.0)) (vector-set! a 1 2.0)) a) 1)) 0)(define (main) (display (f (make-vector 2 (make-vector 3 0.0)) (make-vector 3 0.0) 3 2)) 0)"
               "if( k > 1 ) { m[ 1 ] = std::vector<double>(n,1.0) ; } else { a[ 1 ] = 2.0 ; } a[ 0 ] = a[1] ;")
  ;; a vector given another one by an expression's let
  (check-texts (on-vectors "(define (f n) (let ((v (make-vector n 1.0))) (+ (let ((x 2.0)) (set! v (make-vector n x)) (vector-ref v 0)) (vector-ref v 1))))" "(f n)")
               "double x = 2.0; v = std::vector<double>(n,x) ; double arg")
  ;; ... nor by a function that only reads it; and a box's new vector is of the box's type
  (define (replaced-by peek)
    (on-vectors (string-append "(define (f b n) " peek " (set! u (if (> (vector-ref b 0) 3.0) u b)) (+ (peek 1) (vector-ref u 0))" (if (regexp-match? #rx"let" peek) "))" "") ")") "(f v n)"))
  (check-texts (replaced-by "(define u (make-vector n 1.5)) (define (peek i) (vector-ref u i))")
               "struct peek_fn { const std::vector<double> & u;" "u = ( ( b[0] > 3.0 ) ? (u) : (scm2cpp::copied(b)) )")
  (check-texts (replaced-by "(let ((u (make-vector n 1.5))) (let ((peek (lambda (i) (vector-ref u i))))")
               "scm2cpp::set_box(u,( ( b[0] > 3.0 ) ? (scm2cpp::unbox (u)) : (scm2cpp::copied(b)) ))")
  ;; a variable named as one that a first value of its group reads goes by
  ;; another name: x, for v's as for its own, is the one outside
  (check-texts (on-vectors "(define (f n x) (let ((x (* 2.0 x)) (v (make-vector n x))) (+ x (vector-ref v 0))))" "(f n 2.0)")
               "double x_2 = (2.0*x); std::vector<double> v(n,x); return (x_2+v[0]) ;")
  (check-texts (on-vectors "(define (f v n) (let ((v (if (< (vector-ref v 0) 4.0) (make-vector n 2.0) v))) (vector-set! v 1 7.0) (vector-ref v 0)))" "(f v n)")
               "std::vector<double> v_2_made; scm2cpp::span<double> v_2 = (v[0] < 4.0) ? scm2cpp::span<double>((v_2_made = std::vector<double>(n,2.0))) : scm2cpp::span<double>(v); v_2[ 1 ] = 7.0")
  (check-texts (on-vectors "(define (f v v_2) (do ((v (vector-ref v 0) (+ v 1.0)) (v_2 v_2 (+ v_2 1))) ((= v_2 3) v)))" "(f v 1)")
               "double v_3 = v[0]; for( std::int64_t v_2_2 = v_2 ; v_2_2 < 3 ; v_2_2 += 1 ) { v_3 = (v_3+1.0) ; }" "return v_3")
  (check-texts (on-vectors "(define (f i n) (do ((i i (+ i 1))) ((= i n)) (display i)) (let ((i (+ i 1))) i))" "(f 1 n)")
               "for( std::int64_t i_2 = i ; i_2 < n ; i_2 += 1 ) { std::cout << i_2 ; } std::int64_t i_3 = (i+1); return i_3 ;")
  ;; the name that a let has inside a block ends with the let, where another
  ;; variable has it afterwards, outside the block or outside the closure
  (define (after-let let-form rest)
    (on-vectors (string-append "(define (f x n) (let ((s 0.0)) (if (> n 1) (begin " let-form rest ") 0) s))") "(f 1.5 n)"))
  (check-texts (after-let "(let ((x 2.0)) (set! s (+ s x)))" "(set! s (* s x))") "{ { double x = 2.0; s = (s+x) ; } s = (s*x) ; }")
  (check-texts (after-let "(let ((x 2.0)) (set! s (+ s x)))" "(set! s (* s 2.0))") "{ double x = 2.0; s = (s+x) ; s = (s*2.0) ; }")
  (check-texts (after-let "(let ((x 2.0)) (set! s (+ s x)))" "(let ((x 3.0)) (set! s (+ s x)))") "{ double x = 2.0; s = (s+x) ; { double x = 3.0; s = (s+x) ; } }")
  (check-texts (after-let "(let ((y 2.0)) (define x (+ y 1.0)) (set! s (+ s x)))" "(set! s (* s x))") "{ { double y = 2.0; double x = (y+1.0) ; s = (s+x) ; } s = (s*x) ; }")
  (check-texts (on-vectors "(define (f n) (define (g k) (let ((n 2.0)) (display n)) (+ k n)) (g 1.0))" "(f n)")
               "{ { double n = 2.0; std::cout << n ; } return (k+n) ; }")
  ;; a definition whose name its block has already, and a let after it
  (check-texts (on-vectors "(define (f k x) (define (k i) (* x i)) (let ((k (k 3.0))) (define k (* x 2.0)) (+ k x)))" "(f 1 1.5)")
               "} k_2(x) ; { double k = k_2(3.0); double k_3 = (x*2.0) ; return (k_3+x) ; }")
  ;; a variable that functions before its definition use is declared before them
  ;; a key is a list of what the table's keys have
  (check-texts "(define (f h) (hash-set! h (list 1.5) 1) (hash-ref h (list 1.5 2) 0)) (define (main) (display (f (make-hash))) 0)"
               "h[ scm2cpp::list<double> {1.5} ] = 1 ;" "h.count(scm2cpp::list<double> {1.5,2}) ? h.at(scm2cpp::list<double> {1.5,2}) : (0)")
  (check-texts "(define (f k) (hash-set! h k 2.0) (+ (hash-ref h k) (car l))) (define h (make-hash)) (define l (list 1.0)) (define (main) (display (f 1)) 0)"
               "extern std::unordered_map< std::int64_t,double > h; extern scm2cpp::list< double > l; int main();" "std::unordered_map< std::int64_t,double > h ;")
  ;; what vector-map gives is no vector until it is made one, and what a promise gives no variable
  (define mapped "(vector-map (lambda (x) (* 2.0 x)) v)")
  (check-texts (on-vectors (string-append "(define (f v) (let ((h (make-hash)) (w " mapped ")) (hash-set! h 0 " mapped ") (+ (vector-ref w 0) (vector-ref (hash-ref h 0) 1))))") "(f v)")
               "std::vector<double> w = scm2cpp::vector_map (" "h[ 0 ] = std::vector<double>(scm2cpp::vector_map (")
  (check-texts (string-append "(define n 2) (define h (make-hash))"
                              "(define (f n) (let* ((p (delay (begin (vector-set! (hash-ref h 1) 0 9.0) (make-vector n 1.0)))) (m (vector (make-vector n 0.5) (force p) (hash-ref h 1)))) (vector-ref (vector-ref m 2) 0)))"
                              "(define (main) (hash-set! h 1 (make-vector n 3.0)) (display (f 2)) 0)")
               "std::vector<double> arg" " = force(p); return scm2cpp::make_array(std::vector<double>(n,0.5),arg")
  ;; what comes out of a list that never has a vector is handed on: a function, a loop and a
  ;; list that have it beside vectors of one length have vectors of any length
  (let ([kept "(define (keep l) (if (null? l) '() (cons (car l) (keep (cdr l))))) (define (one v) (list v)) (define (main) (f) 0)"])
    (check-texts (string-append kept "(define (first l) (if (null? l) (vector 0.5 0.25 0.125) (car l)))"
                                "(define (f) (for-each (lambda (v) (display (vector-ref (first (one v)) 0))) (keep '())))")
                 "inline std::vector<double>\nfirst( const scm2cpp::list< std::vector<double> > & l )")
    (check-texts (string-append kept "(define (first s) (if (null? s) (vector 0.5 0.25 0.125) (car s)))"
                                "(define (stream v n) (let go ((k 0)) (if (= k n) '() (cons v (lambda () (go (+ k 1)))))))"
                                "(define (f) (for-each (lambda (v) (display (vector-ref (first (stream v 2)) 0))) (keep '())))")
                 "inline std::vector<double>\nfirst( scm2cpp::stream_cell< std::vector<double> > s )")
    (check-texts (string-append kept "(define (turns v) (let loop ((l (one v)) (k 0)) (if (= k 2) (if (null? l) (vector 1.0 2.0 3.0) (car l)) (loop l (+ k 1)))))"
                                "(define (f) (for-each (lambda (v) (display (vector-ref (turns v) 0))) (keep '())))")
                 "inline std::vector<double>\nturns( scm2cpp::cspan<double> v )")
    (check-texts (string-append kept "(define (first l) (if (null? l) (vector 0.5 0.25 0.125) (car l))) (define (count l) (if (null? l) 0 (+ 1 (count (cdr l)))))"
                                "(define (f) (display (count (map (lambda (v) (first (one v))) (keep '())))))")
                 "count( const scm2cpp::list< std::vector<double> > & l )"))
  ;; no warning for a row that has a name nobody uses
  (check-equal? (said (on-vectors "(define (f m a) (let ((r (vector-ref m 0))) (vector-set! m 0 a) (vector-set! (vector-ref m 0) 0 5.0) (vector-ref a 1)))" "(f (vector p q) p)")) "")
  ;; ... nor for the copy of a list whose vectors are in boxes: nothing writes the list
  (check-equal? (said (string-append "(define tb (make-hash)) (define (new! x) (hash-set! tb 1 (list (vector x 0.5) (vector 3.5 4.5))) 0)"
                                     "(define (main) (new! 1.5) (let ((old (hash-ref tb 1))) (let ((r (let ((w (hash-ref tb 1))) (new! 7.5) w)))"
                                     " (vector-set! (car old) 0 9.5) (display (vector-ref (car r) 0)))) 0)"))
                "")
  ;; a loop in a top-level variable's value, that gets a number for its name, gets none that makes it a function of C's: not y1
  (check-texts "(define (f y) (* y 2.0)) (define a (let y ((v 0)) (if (= v 2) 5.0 (if (> (f 1.0) 3.0) 1.5 (+ 0.0 (y (+ v 1))))))) (define (main) (display a) 0)" "double a = y2(0)")
  ;; a parameter that is const is so in a closure too, though a box that comes out of it is written
  (check-texts (string-append "(define (id w) w) (define (fill! m) (vector-fill! (vector-ref m 1) 1.0) (vector-fill! m (vector-ref m 0)) 0.5)"
                              "(define (f m n) (do ((b 0 (+ b 1)) (s 0.0 (+ s (let ((r (vector-ref m b))) (let loop ((i 0) (x (vector-ref m 0)) (v 0.0)) (if (= i 3) v"
                              " (loop (+ i 1) (id (vector-ref m 1)) (+ v (fill! (vector (vector 0.5 1.0) x)))))))))) ((= b n) s)))"
                              "(define (main) (let ((g (vector 1.0 2.0)) (h (vector 3.0 4.0))) (display (f (vector g h) 2)) (display (vector-ref g 0))) 0)")
               "f( const std::array<scm2cpp::box< std::array<double,2> >,2> & m," "scm2cpp::box< std::array<double,2> > x_box = m[0]; double v = 0.0; for( std::int64_t i = 0 ; i < 3 ; i += 1 ) {")
  ;; ... and in the struct of a loop, which has a name of its own
  (check-texts (string-append "(define (put! v x) (vector-set! v 0 x) x)"
                              "(define (f m h n) (let loop ((k 0) (v (make-vector n 1.0)))"
                              " (if (< k 2) (begin (hash-set! h 0 (hash-ref h k)) (+ 0.0 (loop (+ k 1) (vector-copy (vector-ref m 0))))) (put! v 2.0))))"
                              "(define (main) (let ((n 3) (h (make-hash))) (let ((m (vector (make-vector n 0.0) (make-vector n 0.5))))"
                              " (hash-set! h 0 (vector-ref m 0)) (hash-set! h 1 (vector-ref m 1)) (display (f m h n)) (vector-set! (hash-ref h 0) 1 5.0) (display (vector-ref (vector-ref m 0) 1)))) 0)")
               "f( const std::array<scm2cpp::box< std::vector<double> >,2> & m," "const std::array<scm2cpp::box< std::vector<double> >,2> & m;")
  ;; A local spelled like a top-level name the function goes on to use ends
  ;; with its let.  Outside the functions a closure has nothing to capture.
  (check-texts "(define c 5.0) (define (f x) (let ((c 2.0)) (set! c (+ c x)) (display c)) (+ c x)) (define (main) (display (f 1.0)) 0)"
               "{ double c = 2.0; c = (c+x) ; std::cout << c ; } return (c+x) ;")
  ;; ... and so does one spelled like a loop that is a function object in the block
  (check-texts "(define (f n) (display (let a ((i 0)) (if (< i n) (+ 1 (a (+ i 1))) 0))) (let ((a 2.5)) (* a n))) (define (main) (display (f 3)) 0)"
               "std::cout << a(0) ; { double a = 2.5; return (a*n) ; }")
  (check-regexp-match #px"doublee=\\(\\[\\]\\(\\)->double"
                      (flat (cxx (string-append "(define n 4) (define g (make-vector n 1.0)) (define e (let loop ((i 0) (s 0.0)) (if (< i n) (loop (+ i 1) (+ s (vector-ref g i))) s)))"
                                           "(define (main) (display e) 0)"))))
  ;; A loop that is a function object, in the head of a loop whose variables
  ;; it reads, is made where it is called: these are not declared before the
  ;; statement.  Its class is written there once.
  (define (heads outer) (flat (cxx (format "(define (f n) ~a) (define (main) (display (f 4)) 0)"
					   (format outer "(let again ((j 0) (s 0.0)) (let ((t (+ s a))) (if (< j n) (+ 0.0 (again (+ j 1) t)) s)))")))))
  (define made-there #px"again[0-9]+\\([^)]*double&a[^)]*\\):again\\(\\*this\\)")
  (for ([outer '("(do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((> ~a 20.0) a))"
		 "(let next ((i 0) (a 1.0)) (if (< i ~a) (next (* 2 (+ i 1)) (* a 2.0)) a))")])
    (define out (heads outer))
    (check-regexp-match made-there out)
    (check-equal? (length (regexp-match* #rx"structagain" out)) 1))
  (check-false (regexp-match? made-there (heads "(let ((a 1.5)) (+ a ~a))")))
  (check-equal? (length (regexp-match* #rx"structagain" (heads "(do ((i 0 (+ i 1)) (a 1.0 (* a 2.0))) ((= i 3) ~a))"))) 1)
  ;; a list made on the spot for a parameter that is written, and an array of vectors in a literal
  (check-texts (on-vectors "(define (use h l) (h l)) (define (f v w) (use (lambda (x) (vector-set! (car x) 0 5.0) 0) (map (lambda (x) x) (list v w))) (vector-ref v 0))" "(f v w)")
               ",scm2cpp::lv(scm2cpp::list_map (")
  (check-texts (on-vectors "(define (f v w) (let ((m (vector (make-vector 2 v) (make-vector 2 w)))) (vector-ref v 0)))" "(f v w)")
               "scm2cpp::filled_array<std::vector<double>,2>(scm2cpp::copied(v))")
  (check-texts (on-vectors "(define (f v w) (let ((a (vector v w))) (let ((m (vector (make-vector 2 (vector-ref a 0)) (make-vector 2 w)))) (vector-ref (vector-ref (vector-ref m 0) 1) 0))))" "(f v w)")
               "make_array(scm2cpp::filled_array<std::vector<double>,2>(a[0]),scm2cpp::filled_array<std::vector<double>,2>(scm2cpp::copied(w)))")
  ;; a function used on vectors and on what it gives: one for each, in boxes, too
  (check-texts (string-append "(define (both a b) (vector a b)) (define (main) (let ((u (vector 1.0 2.0)) (v (vector 3.0 4.0))) (let ((m (both (both v u) (both u u))))"
			      " (vector-set! v 0 1.5) (display (vector-ref (vector-ref (vector-ref m 0) 0) 0)) 0)))")
	       "both_2(scm2cpp::make_box (both(v_box,u_box))")
  ;; a vector that one arm makes after a statement is there until the call is over; arms in boxes are of the very type
  (check-texts (on-vectors "(define c 0) (define (sum u) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref u i)))) ((= i (vector-length u)) s))) (define (f v x) (sum (if (> x 1.0) v (begin (set! c 1) (vector 1.5)))))" "(f v 0.5)")
	       "return sum(( (x > 1.0) ? scm2cpp::cspan<double>(v) : ([&]{ c = 1; }(), scm2cpp::cspan<double>(scm2cpp::lv(scm2cpp::make_array(1.5)))) ))")
  ;; a choice is no copy where a later value of the let writes the vector
  (check-texts (on-vectors "(define (f v w x) (let ((u (if (> x 1.0) (vector 1.5 2.5 3.5) w)) (y (begin (vector-set! w 0 x) x))) (+ (vector-ref u 0) y)))" "(f v w 0.5)")
	       "scm2cpp::cspan<double> u = (x > 1.0) ? scm2cpp::cspan<double>((u_made = scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array(1.5,2.5,3.5)))) : scm2cpp::cspan<double>(w)")
  ;; ... nor where eq? compares it with one of them
  (check-texts "(define (f c v) (let ((a (if c v (vector 1.0 2.0)))) (+ (vector-ref a 0) (if (eq? a v) 10 20)))) (define (main) (display (f #t (vector 1.5 2.5))) 0)"
	       "std::array<double,2> a_made; const std::array<double,2> & a = (c) ? v : (a_made = scm2cpp::make_array(1.0,2.0));")
  ;; ... and one that is there already is that very one; so is a table, which may be written while it is only read here
  (check-texts (on-vectors "(define c 0) (define (put u x) (vector-set! u 0 x) x) (define (f v w x) (put (if (> x 1.0) (begin (set! c 1) v) w) x))" "(f v w 0.5)")
	       "return put(( (x > 1.0) ? ([&]{ c = 1; }(), scm2cpp::span<double>(v)) : scm2cpp::span<double>(w) ),x)")
  (check-texts "(define (table x) (let ((h (make-hash))) (hash-set! h 0 x) h)) (define (g a b) (hash-set! a 0 2.5) (hash-ref b 0)) (define (f a x) (g a (if (> x 1.0) a (table x)))) (define (main) (display (f (table 0.5) 1.5)) 0)"
	       "return g(a,( (x > 1.0) ? a : scm2cpp::lv(table(x)) ))")
  (check-texts (string-append "(define n 0) (define (put! a b c) (hash-set! (if c (begin (set! n 1) a) b) 0 2.5) n)"
			      " (define (main) (let ((a (make-hash)) (b (make-hash))) (hash-set! a 0 1.5) (hash-set! b 0 0.5) (display (put! a b #t))) 0)")
	       "( (c) ? ([&]{ n = 1; }(), a) : b )[ 0 ] = 2.5")
  (check-texts (string-append "(define n 0) (define (put! a b c) (vector-fill! (if c (begin (set! n 1) a) b) 2.5) n)"
			      " (define (main) (let ((a (vector 1.5 0.5)) (b (vector 0.5 1.5))) (display (put! a b #t))) 0)")
	       "scm2cpp::vector_fill (( (c) ? ([&]{ n = 1; }(), a) : b ), 2.5)")
  (check-texts (string-append "(define n 0) (define (one? a b c) (if (eq? (if c (begin (set! n 1) a) b) a) n 0))"
			      " (define (main) (let ((a (vector 1.5 0.5)) (b (vector 0.5 1.5))) (display (one? a b #t))) 0)")
	       "is_eq (( (c) ? ([&]{ n = 1; }(), a) : b ) , a)")
  (check-texts (string-append "(define n 0) (define (each! a b c) (vector-for-each (lambda (r) (vector-set! r 0 2.5)) (if c (begin (set! n 1) a) b)) n)"
			      " (define (main) (let ((a (vector (vector 1.5 0.5))) (b (vector (vector 0.5 1.5)))) (display (each! a b #t))) 0)")
	       " , ( (c) ? ([&]{ n = 1; }(), a) : b ))")
  ;; vector-map and equal? go through one of two vectors of different lengths: a view, and
  ;; the value of vector-map has the length of none
  (let ([program (lambda (body) (string-append "(define (f a n) " body ") (define (main) (display (f (vector 5 7 6) 3)) 0)"))]
	[one "( (n > 1) ? scm2cpp::cspan<int>(a) : scm2cpp::cspan<int>(scm2cpp::lv(scm2cpp::make_array<int>(1,2))) )"])
    (check-texts (program "(vector-ref (vector-map (lambda (x) (+ x 1)) (if (> n 1) a (vector 1 2))) 1)") (string-append ", " one ")"))
    (check-texts (program "(if (equal? (if (> n 1) a (vector 1 2)) a) 1 0)") (string-append "(" one " , a)"))
    (check-texts (string-append "(define (g v) (vector-length v)) " (program "(g (if (> n 1) (vector-map (lambda (x) (+ x 1)) (if (> n 2) a (vector 1 2))) (vector 7 8)))"))
		 "std::vector<int>(scm2cpp::vector_map ("))
  ;; ... and is as long as the vector gone through, also when that one turns out to come in two lengths
  (check-texts (string-append "(define (g a n) (let ((w (vector-map (lambda (x) (+ x 1)) a))) (if (> n 2) (set! w (vector 7 8)) 0) (vector-length w)))"
			      " (define (main) (display (g (vector 5 7 6) 3)) (display (g (vector 5 7 6 4) 1)) 0)")
	       "std::vector<int> w = scm2cpp::vector_map (")
  ;; of two in one place the elements are as wide as the wider, whichever comes first
  (check-texts (string-append "(define (g a n) (let ((w (if (> n 2) (vector-map (lambda (x) (* x 0.5)) a) (make-vector n 1)))) (vector-ref w 0)))"
			      " (define (main) (display (g (vector 5 7 6) 3)) (display (g (vector 5 7 6 4) 1)) 0)")
	       "std::vector<double> w = " "std::vector<double>(n,1)")
  (check-texts (on-vectors "(define (f v x) (let ((a (vector v (if (> x 1.0) v (if (< x 0.5) (vector 1 2 3) (vector 0.5)))))) (vector-set! (vector-ref a 0) 0 9.5) (vector-ref v 0)))" "(f v 0.5)")
	       "( ( x > 1.0 ) ? (v_box) : (scm2cpp::make_box (( ( x < 0.5 ) ? (scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array<double>(1,2,3))) : (scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array(0.5))) ))) )")
  ;; ... and a vector in itself has no type, but the translation ends
  (check-true (string? (cxx "(define (nest v k) (if (= k 0) v (nest (vector v v) (- k 1)))) (define (main) (display (vector-ref (vector-ref (nest (vector 1.0 2.0) 1) 0) 0)) 0)")))
  ;; a second name for a vector that only a function value is handed
  (check-texts "(define (use h a n) (let ((x a)) (h x) (vector-ref a 0))) (define (main) (let ((n 3)) (display (use (lambda (x) (vector-set! x 0 4.5) 0) (make-vector n 1.5) n)) 0))"
	       "scm2cpp::span<double> a," "scm2cpp::span<double> x = a;")
  ;; what a function value takes: a list, whose elements' type comes from
  ;; the call; a vector as an lvalue, its parameter being no const reference,
  ;; also from a function or one of two
  (check-texts "(define (use h l) (h l)) (define (main) (display (use (lambda (x) (car x)) (list 1.5 2.5))) 0)"
               "double use( std::function< double ( scm2cpp::list< double > & ) > h, scm2cpp::list< double > & l );")
  (define (to-a-value argument)
    (cxx (format "(define (made n) (make-vector n 2.5)) (define (use g a n) (g ~a) (vector-ref a 0)) (define (main) (display (use (lambda (v) (vector-set! v 0 1.5) 0) (made 2) 2)) 0)" argument)))
  (check-regexp-match #rx"g\\(scm2cpp::lv\\(made\\(n\\)\\)\\)" (to-a-value "(made n)"))
  (check-true (string-contains? (flat (to-a-value "(if (> n 1) a (made n))")) "g(((n>1)?scm2cpp::span<double>(a):scm2cpp::span<double>(scm2cpp::lv(made(n)))))"))
  ;; the last loop of a function that gives nothing is a statement, and so is what
  ;; an expression has done before its value
  (check-texts (on-vectors "(define (f v n) (do ((i 0 (+ i 1))) ((= i n)) (display (vector-ref v i))))" "(begin (f v n) 1)")
               "for( std::int64_t i = 0 ; i < n ; i += 1 ) { std::cout << v[i] ; } }")
  (check-texts (on-vectors "(define (put! v k x) (vector-set! v k x) x) (define (f u k) (+ 1.0 (begin (unless (> k 1) (put! u k 2.0) (put! u 0 4.0)) (vector-ref u k))))" "(f v 1)")
               "{ put(u,k,2.0) ; put(u,0,4.0) ; } return (1.0+u[k]) ;")
  (check-equal? (map as-statement '("go(n)(0)" "go(go, n)" "f(x)")) '("(go(n)(0))" "go(go, n)" "f(x)"))
  (check-equal? (captures-nothing "double e = [&](double s) { f([&]{ return s; }); return \"[&] {\"; }(1.0)+[&]{ g(); }();")
                "double e = [](double s) { f([&]{ return s; }); return \"[&] {\"; }(1.0)+[]{ g(); }();")
  (check-equal? (captures-nothing "scm2cpp::list<int> z = scm2cpp::list<int> {[&]() -> scm2cpp::list<int> { return f([&]{ return 1; }); }().front(), [&]{ return 2; }()};")
                "scm2cpp::list<int> z = scm2cpp::list<int> {[]() -> scm2cpp::list<int> { return f([&]{ return 1; }); }().front(), []{ return 2; }()};")
  ;; a loop's variable that is its own next value has no step: what another step writes into its vector stays
  (define bump! "(define (bump! v) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0)) ")
  (check-texts (string-append bump! "(define (f n) (do ((i 0 (+ i 1)) (v (make-vector n 1.0) v) (x 0.0 (+ x (bump! v)))) ((= i n) x))) (define (main) (display (f 3)) 0)")
	       "for( std::int64_t i = 0 ; i < n ; i += 1 ) { x = (x+bump(v)) ; } return x ;")
  (check-texts (string-append bump! "(define (f n) (+ 1.0 (let loop ((i 0) (v (make-vector n 1.0)) (x 0.0)) (if (= i n) x (loop (+ i 1) v (+ x (bump! v))))))) (define (main) (display (f 3)) 0)")
	       "std::vector<double> v(n,1.0); double x = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { x = (x+bump(v)) ; } return (1.0+x) ;")
  ;; ... two that change places are views
  (check-texts (string-append bump! "(define (f n) (do ((i 0 (+ i 1)) (v (make-vector n 1.0) w) (w (make-vector n 5.0) v) (x 0.0 (+ x (bump! v)))) ((= i n) x))) (define (main) (display (f 3)) 0)")
	       "scm2cpp::span<double> v = (v_made = std::vector<double>(n,1.0)); scm2cpp::span<double> w = (w_made = std::vector<double>(n,5.0));" "for( std::int64_t i = 0 ; i < n ; i += 1 ) { x = (x+bump(v)); std::swap(v, w); } return x ;")
  ;; What a value needs before it stands in front of the statement: the variables of a let, by names that
  ;; nothing in the statement has; the statements of a begin; a loop, whose last variable is the one it is for
  (define (with-main f call) (string-append f " (define (main) (display " call ") 0)"))
  (check-texts (with-main "(define (f x) (+ 1.0 (let ((y (* 2.0 x))) (* y y))))" "(f 1.5)") "{ double y = (2.0*x); return (1.0+(y*y)) ; }")
  (check-texts (with-main "(define (f x y) (+ (let ((y (* 2.0 x))) (* y y)) (let ((y (- x 1.0))) (* y 3.0)) y))" "(f 1.5 0.5)")
	       "{ double y_2 = (2.0*x); double y_3 = (x-1.0); return ((y_2*y_2)+(y_3*3.0)+y) ; }")
  (check-texts (with-main "(define (f v x) (vector-set! v 0 (begin (set! x (* 2.0 x)) (+ x 1.0))) (vector-ref v 0))" "(f (vector 1.0 2.0) 1.5)")
	       "{ x = (2.0*x) ; v[ 0 ] = (x+1.0) ; return v[0] ; }")
  (check-texts (with-main "(define (f v n) (let ((rho (let loop ((i 0) (s 0.0)) (if (= i n) s (loop (+ i 1) (+ s (vector-ref v i))))))) (* rho rho)))" "(f (vector 1.0 2.0) 2)")
	       "{ double rho = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { rho = (rho+v[i]) ; } return (rho*rho) ; }")
  (check-texts (with-main "(define (f v n) (* 2.0 (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s))))" "(f (vector 1.0 2.0) 2)")
	       "{ double s = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+v[i]) ; } return (2.0*s) ; }")
  (check-texts (with-main (string-append "(define (f v n) (define m (let ((i (- n 1))) (vector-ref v i)))"
				     " (define s (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s))) (- s m))")
		      "(f (vector 1.0 2.0) 2)")
	       "std::int64_t i = (n-1) ; double m = v[i] ; double s = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+v[i]) ; } return (s-m) ;")
  ;; ... in a block of its own where the one around it has the name for another variable
  (check-texts (with-main "(define (f x) (let ((r 0.0)) (set! r (let ((y (* 2.0 x))) (+ y 1.0))) (set! r (* r (let ((y (- x 1.0))) (- y 0.5)))) r))" "(f 1.5)")
	       "double y = (2.0*x); r = (y+1.0) ; { double y = (x-1.0); r = (r*(y-0.5)) ; } return r ;")
  ;; ... from a test, and from a later one of a cond; what may not be asked for stays where it is
  (check-texts (with-main "(define (f v) (if (> (let ((x (* 2.0 v))) (* x x)) 2.0) 1 0))" "(f 1.5)") "double x = (2.0*v); if( (x*x) > 2.0 ) { return 1 ; } else { return 0 ; }")
  (check-texts (with-main "(define (f v k) (cond ((= k 0) 1) ((begin (display v) (= k 1)) 2) ((= k 2) 3) (else 4)))" "(f 1.5 3)")
	       "if(k == 0) { return 1 ; } else { std::cout << v ; if(k == 1) { return 2 ; } else if(k == 2) { return 3 ; } else { return 4 ; } }")
  (check-texts (with-main "(define (f x c) (+ 1.0 (if c (let ((y (* 2.0 x))) (* y y)) x)))" "(f 1.5 #t)")
	       "return (1.0+( ( c ) ? (([&]() -> double { double y = (2.0*x); return (y*y) ; })()) : (x) )) ;")
  ;; a do whose steps need something before them, or each other's old values, has them at the end of a round
  (check-texts (with-main "(define (f a b n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (let ((d (- (vector-ref a i) (vector-ref b i)))) (* d d))))) ((= i n) s)))" "(f (vector 1.0 2.0) (vector 0.5 0.5) 2)")
	       "double s = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { double d = (a[i]-b[i]); s = (s+(d*d)) ; } return s ;")
  (check-texts (with-main "(define (f n) (do ((i 0 (+ i 1)) (a 0 b) (b 1 (+ a b))) ((= i n) a)))" "(f 9)")
	       "for( std::int64_t i = 0 ; i < n ; i += 1 ) { std::int64_t a_next = b; b = (a+b); a = a_next; } return a ;")
  (define adding "(define (f v n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))))")
  (check-texts (on-vectors adding "(f v n)") "double s = 0.0; for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+v[i]) ; } return s ;")
  ;; PROG as -P MODE writes it, and whether its text has each of the TEXTS
  (define (cxx-under mode prog)
    (parameterize ([current-environment-variables (environment-variables-copy (current-environment-variables))])
      (putenv "SCM2CPP_PARALLEL" mode)
      (flat (cxx prog))))
  (define (check-under mode prog . texts)
    (define text (cxx-under mode prog))
    (for ([t texts]) (check-true (string-contains? text (flat t)) (format "~a:~a" mode t))))
  (define (check-not-under mode prog text) (check-false (string-contains? (cxx-under mode prog) (flat text))))
  (check-under "omp" (on-vectors adding "(f v n)") "reduction(+:s) for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+v[i]) ; } } else {")
  (check-under "omp" (with-main "(define (f n) (do ((i 0 (+ i 1))) ((= i n))) 1)" "(f 3)")
	       "for( std::int64_t i = 0 ; i < n ; i += 1 ) {} } else { for( std::int64_t i = 0 ; i < n ; i += 1 ) {} } return 1 ;")
  ;; the same sum as a named let and as a do of two variables: the same loop, with the same directive.  Up to 2.5
  ;; there are three rounds: no directive there, and no table of sums
  (let* ([omp (lambda (prog) (cxx-under "omp" (on-vectors prog "(f v 3)")))] [text (omp adding)])
    (check-equal? (omp "(define (f v n) (let next ((i 0) (s 0.0)) (if (= i n) s (next (+ i 1) (+ s (vector-ref v i))))))") text)
    (check-equal? (omp "(define (f v n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s)))") text)
    (check-false (string-contains? (omp "(define (f v n) (let next ((i 0) (s 0.0)) (if (< i (- n 0.5)) (next (+ i 1) (+ s (vector-ref v i))) s)))") "#pragma")))
  (check-texts (on-vectors "(define (f v w x) (do ((k 0 (+ k 1))) ((= k 3) w) (vector-set! w k (let next ((i 0) (s 0.0)) (if (< i (+ k x)) (next (+ i 1) (+ s (vector-ref v i))) s)))))"
			   "(vector-ref (f v w 0.5) 1)")
	       "for( std::int64_t k = 0 ; k < 3 ; k += 1 ) { double s = 0.0; for( std::int64_t i = 0 ; i < (k+x) ; i += 1 ) { s = (s+v[i]) ; } w[ k ] = s ; }")
  ;; on a device (g++ -P gpu) a loop of the function itself, and none of an object that holds what it reads
  (check-under "gpu" (on-vectors adding "(f v 3)") "#pragma omp target")
  (check-not-under "gpu" (on-vectors "(define (f v n) (define (g s) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))) (+ (g 1.0) (g 2.0)))" "(f v 3)") "#pragma")
  ;; ... nor, with OpenACC, a loop over a std::vector that a lambda captured; over a view it is, and OpenMP takes both
  (let ([seen "(define (f v n c) (+ 1.0 (if c (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref v i))))) 0.5)))"]
	[own "(define (f v n c) (let ((w (make-vector n 1.5))) (+ 1.0 (if c (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref w i))))) 0.5))))"])
    (for ([prog (list seen own)]) (check-under "omp" (on-vectors prog "(f v 3 #t)") "#pragma omp parallel for"))
    (check-under "acc" (on-vectors seen "(f v 3 #t)") "#pragma acc parallel loop")
    (check-not-under "acc" (on-vectors own "(f v 3 #t)") "#pragma"))
  ;; ... nor a sum in a variable from outside the closure, which is a member of the struct
  (let ([prog (lambda (sum) (on-vectors (string-append "(define (f v n) (let* ((s 0.0) (g (lambda (w) " sum "))) (+ (g v) (g v) s)))") "(f v 3)"))])
    (check-under "acc" (prog "(let ((t 0.0)) (do ((i 0 (+ i 1))) ((= i n) t) (set! t (+ t (vector-ref w i)))))") "#pragma acc parallel loop reduction(+:t)")
    (check-not-under "acc" (prog "(do ((i 0 (+ i 1))) ((= i n) 1.0) (set! s (+ s (vector-ref w i))))") "#pragma"))
  (check-under "acc" (on-vectors adding "(f v 3)") "#pragma acc parallel loop reduction(+:s)")
  ;; a limit that changes somewhere, though not in the loop: a directive asks for <, which the dependence test warrants
  (let ([prog "(define cnt 2) (define (more) (set! cnt (+ cnt 1)) cnt)
	       (define (f v w) (do ((i 0 (+ i 1))) ((= i cnt) 0) (vector-set! w i (* 2.0 (vector-ref v i)))))
	       (define (main) (display (+ (f (make-vector 9 1.0) (make-vector 9 0.0)) (more))) 0)"])
    (check-texts prog "for( std::int64_t i = 0 ; i != cnt ; i += 1 ) {")
    (for ([mode '("omp" "acc")]) (check-under mode prog "for( std::int64_t i = 0 ; i < cnt ; i += 1 ) {")))
  ;; what the loop inside counts to, where the loop around it has no round: 20/0 perhaps; and a start that a function gives, which
  ;; every thread would ask for, or an end that Thrust's call would ask for twice
  (let ([inner (lambda (from to) (on-vectors (format "(define (f v n z) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (do ((j ~a (+ j 1))) ((= j ~a)) (set! s (+ s (vector-ref v j)))))))" from to) "(f v 1 2)"))]
	[asking (lambda (from to) (string-append "(define c 0) (define (ask x) (set! c (+ c 1)) x)"
						 (on-vectors (format "(define (f v n) (do ((i ~a (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i ~a) s)))" from to) "(f v 3)")))])
    (check-under "omp" (inner 0 "z") "if( (n*z) > 65536 ) {")
    (check-under "omp" (inner 1 "(quotient 20 z)") "if( n > 0 && (n*((20 / z)-1)) > 65536 ) {")
    (check-under "omp" (asking "0" "n") "#pragma omp parallel for")
    (check-not-under "omp" (asking "(ask 0)" "n") "#pragma")
    (check-under "thrust" (asking "0" "n") "thrust::reduce")
    (check-not-under "thrust" (asking "0" "(ask n)") "thrust::reduce"))
  ;; the arrays of -P gpu and -P thrust: those that a let makes, of numbers, and that no one else has; and the sums of Thrust
  (let ([mine "(define (f n) (let ((v (make-vector 4 0.5))) (vector-set! v n 2.0) (vector-ref v 3)))"]
	[rows "(define (f n) (let ((m (make-vector 3 (make-vector 4 0.5)))) (vector-set! (vector-ref m n) 1 2.0) (vector-ref (vector-ref m 0) 1)))"]
	[held "(define (f n) (let* ((v (make-vector 4 0.5)) (g (lambda (i) (vector-ref v i)))) (vector-set! v n 2.0) (g 3)))"]
	[top "(define v (make-vector 4 0.5)) (define (f n) (vector-set! v n 2.0) (vector-ref v 3))"])
    (define (under mode prog text) (check-under mode (with-main prog "(f 1)") text))
    (under "gpu" mine "double v[4]; for(int scm2cpp_i=0;scm2cpp_i<4;scm2cpp_i++) v[scm2cpp_i]=0.5;")
    (under "gpu" rows "= scm2cpp::make_box (scm2cpp::filled_array<double,4>(0.5)); for(int scm2cpp_i=0;scm2cpp_i<3;scm2cpp_i++) m[scm2cpp_i]=scm2cpp_v; }")
    (under "thrust" mine "thrust::device_vector<double> v(4,0.5);")
    (under "thrust" rows "std::array<")
    (for* ([mode '("gpu" "thrust")] [prog (list held top)]) (under mode prog "std::array<double,4> v =")))
  (check-under "thrust" (on-vectors adding "(f v 3)") "s = thrust::reduce(v.begin(),v.begin()+(n),s);")
  (check-under "thrust" (with-main "(define (f m k n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref (vector-ref m k) i)))) ((= i n) s)))" "(f (vector (vector 1.5 2.0) (vector 0.5 4.0)) 1 2)")
	       "for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+m[k][i]) ; }")
  ;; a definition whose value a loop makes, for a variable called like one around it: what follows reads the one around
  (check-texts (on-vectors "(define (f v x n) (define y x) (define t (let ((y (do ((i 0 (+ i 1))) ((= i n) (vector-set! v 0 9.0) (* 3 i)) (vector-set! v i 0.5)))) (* 2 y))) (+ y t))" "(f v 10.5 3)")
	       "double y = x ;" "v[ 0 ] = 9.0 ; std::int64_t y_2 = (3*i); std::int64_t t = (2*y_2) ; return (y+t) ;")
  ;; ... and the loop itself, where the block it stands in has no other y: two arrays and a sum
  (check-texts (on-vectors "(define (f v y n) (define z 0.5) (vector-set! v 0 (let ((z 1.5) (y (do ((k 0 (+ k 1)) (x 1.0 (+ x 0.5))) ((= k n) x) (vector-set! y k x)))) (* z y))) z)" "(f v (make-vector 4 0.0) 3)")
	       "double y_2 = 1.0; for( std::int64_t k = 0 ; k < n ; k += 1 ) { y[ k ] = y_2 ; y_2 = (y_2+0.5) ; } v[ 0 ] = (z*y_2) ;")
  ;; the first values of a do in turn, though its steps need something before them and a loop makes the second value
  (check-texts (on-vectors "(define (f v n) (define t 1.0) (do ((i 0 (+ i 1)) (a (+ (vector-ref v 2) t) (let ((d (* 2.0 t))) (+ d (* d a)))) (b (let loop ((s 0)) (if (< s 1) (begin (set! t (vector-ref v 0)) (loop (+ s 1))) s)) (+ b 1))) ((= i n) (+ a b))))" "(f v 3)")
	       "double t = 1.0 ; double a = (v[2]+t); std::int64_t b = 0; while (b < 1) { t = v[0] ; b = (b+1); }")
  ;; ... and its steps, where one writes what another reads: X gets half of what it was
  (check-texts (on-vectors "(define (f v n) (do ((i 0 (+ i 1)) (x 2.0 (* 0.5 x)) (s 0.0 (+ s (let ((y (vector-ref v i))) (set! x y) (* y y))))) ((= i n) (+ x s))))" "(f v 3)")
	       "x_do_next = (0.5*x),s_do_next = (s+([&]() -> double {" "x = x_do_next,s = s_do_next )")
  ;; the index of a do that goes on with a list, too, is declared in its head, if nobody asks for it later; a do without steps is a while
  (check-texts (with-main "(define (f n) (do ((i 0 (+ i 1)) (l '() (cons (* i i) l))) ((= i n) (length l))))" "(f 3)")
	       "for( std::int64_t i = 0 ; i < n ; l = scm2cpp::cons ((i*i), l),i += 1 ) {} return scm2cpp::length (l) ;")
  (check-texts (with-main "(define (f n) (do ((i 0 (+ i 1)) (l '() (cons (* i i) l))) ((= i n) (+ i (length l)))))" "(f 3)")
	       "std::int64_t i = 0;" "for( ; i < n ; l = scm2cpp::cons ((i*i), l),i += 1 ) {} return (i+scm2cpp::length (l)) ;")
  (check-texts (with-main "(define (f n) (let ((i 1)) (do () ((> i n) i) (set! i (* 2 i)))))" "(f 3)") "while (i <= n) { i = (2*i) ; } return i ;")
  ;; a view that a do only reads is const, though the do is written in rounds
  (check-texts (on-vectors (string-append "(define (f a b) (let ((r 0.0)) (do ((k 0 (+ k 1)) (cur a nxt) (nxt b cur)) ((= k 3) r)"
					  " (set! r (+ r (let loop ((i 0) (s 0.0)) (if (< i 3) (loop (+ i 1) (+ s (vector-ref cur i))) s)))))))") "(f v w)")
	       "scm2cpp::cspan<double> cur = a; scm2cpp::cspan<double> nxt = b; for( std::int64_t k = 0 ; k < 3 ; k += 1 ) {" "r = (r+s) ; std::swap(cur, nxt); }")
  ;; what does nothing is no statement; the names that the translator gives are counted in each function
  (check-texts (with-main "(define (f v c) (if c (void) (vector-set! v 0 1.5)) 3 (vector-ref v 0))" "(f (vector 1.0) #f)") "{ if( !(c) ) { v[ 0 ] = 1.5 ; } return v[0] ; }")
  (for ([c '("(if (= k 1) ~a 0)" "(if (not (= k 1)) 0 ~a)" "(if (= k 1) 0 ~a)" "(if (and (= k 1) c) 0 ~a)" "(unless (or c (= k 1)) ~a)" "(if (char=? #\\( d) 0 ~a)"
	     "(if (or (char=? #\\( d) (char=? d #\\))) 0 ~a)" "(cond (c ~a) (else 0))" "(cond ((= k 1) ~a) (c 0) (else 0))")]
	[text '("k == 1" "k == 1" "!(k == 1)" "!(k == 1 && c)" "!(c || k == 1)" "!('(' == d)" "!(('(' == d) || (d == ')'))" "c" "k == 1")])
    (check-texts (with-main (format "(define (f v k c d) ~a (vector-ref v 0))" (format c "(vector-set! v 0 1.5)")) "(f (vector 1.0) 1 #f #\\a)")
		 (string-append "{ if( " text " ) { v[ 0 ] = 1.5 ; }" (if (string-contains? c "(c 0)") " else if( c ) { }" "") " return v[0] ; }")))
  (check-texts (string-append bump! "(define (f v) (+ (bump! v) (* 2.0 (bump! v)))) (define (g v) (- (bump! v) (vector-ref v 0))) (define (main) (let ((v (vector 1.0))) (display (f v)) (display (g v))) 0)")
	       "{ double arg1 = bump(v); double arg2 = (2.0*bump(v)); return (arg1+arg2) ; }" "{ double arg1 = bump(v); return (arg1-v[0]) ; }")
  ;; A named let that asks for its next round at the end of one is a loop: its end is a return where the
  ;; function ends with it, a break where nobody asks for its value.  In the middle of an expression it stands
  ;; before the statement, and one with two ends in a closure called on the spot.
  (check-texts "(define (f l k) (let loop ((l l) (r '())) (cond ((null? l) r) ((< (car l) k) (loop (cdr l) (cons (car l) r))) (else (loop (cdr l) r))))) (define (main) (display (length (f (list 1 5 2) 3))) 0)"
	       "while (!(scm2cpp::is_null (l_2))) { if(scm2cpp::car (l_2) < k) { r = scm2cpp::cons (scm2cpp::car (l_2), r); l_2 = scm2cpp::cdr (l_2); } else { l_2 = scm2cpp::cdr (l_2); } } return r ;")
  (check-texts "(define (f n) (let loop ((i 0)) (when (< i n) (display i) (loop (+ i 2)))) (display n)) (define (main) (f 3) 0)"
	       "for( std::int64_t i = 0 ; i < n ; i += 2 ) { std::cout << i ; }")
  (check-texts "(define (f n) (* 2 (let loop ((i 1)) (if (> i n) i (loop (* 2 i)))))) (define (main) (display (f 9)) 0)"
	       "std::int64_t i = 1; while (i <= n) { i = (2*i); } return (2*i) ;")
  (check-texts "(define (f n) (* 2 (let loop ((i 1)) (cond ((> i n) i) ((= i 7) 0) (else (loop (* 2 i))))))) (define (main) (display (f 9)) 0)"
	       "return (2*([&]() -> std::int64_t { std::int64_t i = 1; while (i <= n) { if(i == 7) { return 0 ; } else { i = (2*i); } } return i ; })()) ;")
  ;; ... one in the last place of a round goes on with the one around it, or ends both
  (check-texts (string-append "(define (f n) (let outer ((i 0) (s 0)) (if (= i n) s (let inner ((j 0)) (cond ((= j i) (outer (+ i 1) (+ s j))) ((> (+ s j) 50) -1) (else (inner (+ j 1))))))))"
			      "(define (main) (display (f 5)) 0)")
	       "for( std::int64_t i = 0 ; i != n ; i += 1 ) { std::int64_t j = 0; while (j != i) { if( (s+j) > 50 ) { return -1 ; } else { j = (j+1); } } s = (s+j); } return s ;")
  ;; ... no value is asked for that is gone already: another name of the loop's vector, or a closure, may ask for it as well
  (check-texts "(define (f n) (let loop ((a 0) (b 1) (i 0)) (if (= i n) a (loop b (+ a b) (+ i 1))))) (define (main) (display (f 9)) 0)"
	       "{ std::int64_t a_next = b; b = (a+b); a = a_next; }")
  (check-texts (string-append "(define (f n) (let loop ((v (make-vector n 1.5)) (s 0.0) (i 0)) (if (= i n) s (let ((d v)) (loop (make-vector n 2.5) (+ s (vector-ref d 0)) (+ i 1))))))"
			      "(define (main) (display (f 3)) 0)")
	       "s = (s+d[0]); v = std::vector<double>(n,2.5); }")
  (check-texts "(define (f n) (let loop ((i 0) (s 0)) (define (g k) (+ i k)) (if (= i n) s (loop (+ i 1) (+ s (g 2)))))) (define (main) (display (f 3)) 0)"
	       "s = (s+g(2)); i = (i+1);")
  ;; ... a vector that the round has made goes to the variable for good; two variables that would have
  ;; it, or a row of one, leave the loop a function object
  (define (with-made next) (format "(define (f n) (let loop ((v (make-vector n 1.5)) (w (make-vector n 1.0)) (i 0)) (if (= i n) (vector-ref v 0) (let ((d (make-vector n 2.5))) (vector-set! w 0 (vector-ref v 1)) (loop ~a (+ i 1)))))) (define (main) (display (f 3)) 0)" next))
  (check-texts (with-made "d v") "w = std::move(v); v = std::move(d); }")
  (check-regexp-match #rx"structloop[0-9]+{" (flat (cxx (with-made "d d"))))
  ;; ... a name that the round has for a row from outside is as good as the row, one for a variable as good as that
  (check-texts (string-append "(define (f d n) (let loop ((i 1) (up (vector-ref d 0))) (if (= i n) (vector-ref up 0) (let ((row (vector-ref d i))) (vector-set! row 0 (vector-ref up 1)) (loop (+ i 1) row)))))"
			      "(define (main) (display (f (vector (vector 1.0 2.0) (vector 3.0 4.0)) 2)) 0)")
	       "std::array<double,2> & row = d[i]; row[ 0 ] = up[1] ; up = row; }")
  (check-texts (string-append "(define (f a b n) (let loop ((i 0) (v a) (w b)) (if (= i n) (vector-ref v 0) (let ((x v) (y w)) (vector-set! y 0 (vector-ref x 1)) (loop (+ i 1) y x)))))"
			      "(define (main) (display (f (vector 1.0 2.0) (vector 3.0 4.0) 2)) 0)")
	       "y[ 0 ] = x[1] ; std::swap(v, w); }")
  ;; ... a loop that calls itself elsewhere than at its end is a function object, and so is one that goes on
  ;; through it; one that gives nothing ends a function that gives a number elsewhere as a statement
  (check-texts "(define (g k) (if (> k 3) (let in ((j 0)) (when (< j 2) (in (+ j 1)) (display j))) 2.5)) (define (main) (g 5) (g 2) 0)"
	       "{ in(std::int64_t((j+1))) ; std::cout << j ; } } }" "in(in) ; in(0) ; } else { return 2.5 ; } return {} ; }")
  (check-texts (string-append "(define (f n) (let go ((k n) (i 0)) (cond ((>= i 2) i) ((> k 3) (let in ((j 0)) (cond ((> j n) (go (- k 1) (+ i 1))) (else (in (+ j 1)) (display j) 7)))) (else k))))"
			      "(define (main) (display (f 2)) 0)")
	       "if(j > n) { return go(std::int64_t((k-1)),std::int64_t((i+1))) ; } else { in(std::int64_t((j+1))) ; std::cout << j ; return 7 ; }")
  ;; ... a call at one end of a loop that nobody asks for its value keeps its argument's type
  (check-texts (string-append "(define (put! b x) (vector-set! b 1 x) x) (define (f b x n) (let go ((k 0)) (when (< k n) (if (> k 1) (put! b x) (go (+ k 1))))) (vector-ref b 1))"
			      "(define (main) (display (f (vector 0.5 1.5) 2.25 3)) 0)")
	       "put( std::array<double,2> & b, double x )" "{ for( std::int64_t k = 0 ; k < n ; k += 1 ) { if( k > 1 ) { put(b,x) ; break; } } return b[1] ; }")
  ;; what a loop ends with stands after it, and may have a variable spelled like its index
  (check-texts (string-append "(define (f y n) (do ((a 0 (+ a 1)) (g 0.25 (* 0.5 g))) ((= a n) (let ((a (list 1.5 2.5))) (vector-set! y 1 (+ g (car a))))) (vector-set! y 0 g)))"
			      "(define (main) (let ((y (vector 1.0 2.0))) (f y 2) (display (vector-ref y 1))) 0)")
	       "} scm2cpp::list< double > a = scm2cpp::list<double> {1.5,2.5}; y[ 1 ] = (g+scm2cpp::car (a)) ; }")
  ;; a function that is a value is no template: a parameter nobody gives anything takes integers, but
  ;; for one of a type that the function around it leaves open
  (check-texts (string-append "(define (f v n) (let ((g (lambda (q r) (if (even? r) (vector-ref v (modulo q 3)) 0.5)))) (vector-ref v n))) (define (keep x) (let ((g (lambda (y) y))) (g x)))"
			      "(define (main) (display (f (vector 1.0 2.0) 1)) 0)")
	       "double operator()( std::int64_t q, std::int64_t r )" "Unknown_type1Type operator()( Unknown_type1Type y )")
  ;; what goes into a box is the vector itself, by whichever arm
  (check-texts (string-append "(define (up! v x) (vector-set! v 1 (+ (vector-ref v 1) x)) (vector-ref v 1))"
			      "(define (f a b m c) (vector-set! m 0 b) (if (> c 0) (begin (vector-set! b 2 1.0) (if (> c 2) (begin (up! a 1.0) a) (vector-copy a))) (begin (up! a 0.5) b)))"
			      "(define (main) (let ((a (make-vector 3 1.5)) (b (make-vector 3 0.5)) (m (make-vector 2 (make-vector 3 0.0)))) (display (vector-ref (f a b m 3) 1))"
			      " (for-each (lambda (v) (display (vector-ref v 1))) (list a b (vector-ref m 0))) 0))")
	       "( c > 2 ) ? (([&]{ up(a,1.0); return scm2cpp::copied(a); }())) : (scm2cpp::copied(a))")
  ;; what the step of a do needs before its value stands at the end of a round
  (check-texts (string-append "(define (f b) (do ((i 0 (+ i 1)) (s 0.0 (+ s (let ((y (* 0.5 i))) (+ y y))))) ((= i 3) (vector-set! b 1 s)) (vector-set! b 0 0.5)))"
			      "(define (main) (f (make-vector 4 1.0)) 0)")
	       "for( std::int64_t i = 0 ; i < 3 ; i += 1 ) { b[ 0 ] = 0.5 ; double y = (0.5*i); s = (s+(y+y)) ; } b[ 1 ] = s ;")
  ;; --cuda.  After a device call in the middle of an expression the
  ;; arrays the rest of it reads come back; an array made is fresh.
  (define (cuda-cxx src)
    (parameterize ([current-environment-variables (environment-variables-copy (current-environment-variables))])
      (putenv "SCM2CPP_PARALLEL" "cuda")
      (cxx src)))
  (define cuda-out
    (cuda-cxx (string-append "(define (twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))) (vector-ref v 0))"
                             "(define (main) (let ((v (make-vector 5000 1.0))) (display (+ (twice! v 5000) (vector-ref v 1))) 0))")))
  (check-regexp-match #px"cu::fresh\\(v\\);" cuda-out)
  (check-regexp-match #px"= twice\\(v,5000\\);\\s+scm2cpp::cu::need_host\\(v\\);\\s+std::cout << \\(arg\\d+\\+v\\[1\\]\\)" cuda-out)
  ;; a function object's statements have brackets of their own, and its call
  ;; has none for what they write
  (check-regexp-match
   #px"\\}go\\(go,b,n\\);go\\(0,a\\);scm2cpp::cu::need_host\\(b\\);returnb\\[0\\];"
   (flat (cuda-cxx (string-append "(define (f a b n) (let go ((j 0) (x a)) (if (< j 3) (begin (do ((i 0 (+ i 1))) ((= i n)) (vector-set! b i (vector-ref x i))) (go (+ j 1) x) (vector-set! x 1 2.0)) (vector-set! x 0 1.0)))"
                                  "(vector-ref b 0)) (define (main) (let* ((n 9) (v (make-vector n 1.0)) (w (make-vector n 2.0))) (display (f v w n)) 0))"))))
  ;; ... a loop that goes on with its arrays writes none by that
  (check-regexp-match
   #px"\\}scm2cpp::cu::need_host\\(nxt\\);scm2cpp::cu::need_host\\(cur\\);return\\(0\\.0\\+scm2cpp::cu::then\\(go\\(std::int64_t\\(\\(k\\+1\\)\\),nxt,cur\\),"
   (flat (cuda-cxx (string-append "(define (g a b n) (let go ((k 0) (cur a) (nxt b)) (if (< k 3) (begin (do ((i 0 (+ i 1))) ((= i n)) (vector-set! nxt i (+ 1.0 (vector-ref cur i)))) (+ 0.0 (go (+ k 1) nxt cur))) (vector-ref cur 0))))"
                                  "(define (main) (let* ((n 8) (a (make-vector n 1.0)) (b (make-vector n 0.0))) (display (g a b n)) 0))"))))
  ;; A vector that no name leads to, a promise's, is asked for where it
  ;; stands, unless a function on the device is given it.  One in a box is
  ;; new when the box is made, not where a name is given the box.
  (define cuda-held
    (flat (cuda-cxx (string-append "(define (twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))"
                                   "(define (f a n) (let ((p (delay a))) (twice! (force p) n) (vector-ref (force p) 1)))"
                                   "(define (main) (let* ((n 4) (a (make-vector n 1.0))) (display (f a n)) (display (vector-ref a 0)) 0))"))))
  (check-regexp-match #px"twice\\(scm2cpp::unbox\\(force\\(p\\)\\),n\\);returnscm2cpp::cu::on_host\\(scm2cpp::unbox\\(force\\(p\\)\\)\\)\\[1\\];" cuda-held)
  (check-false (regexp-match? #rx"cu::fresh" cuda-held))
  ;; The top-level vector that a function called writes is :: where a local
  ;; variable has its name, and declared first where it is defined later.
  (define-syntax-rule (check-cuda-texts src text ...)
    (let ([out (flat (cuda-cxx src))]) (check-true (string-contains? out (flat text)) (format "~a~n~a" text out)) ...))
  (define twice! "(define (twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))")
  (check-cuda-texts (string-append twice! "(define (f a n) (let ((g (vector-ref a 0))) (twice! a n) (put! 1) g))"
                                   "(define g (make-vector 4 1.0)) (define (put! k) (vector-set! g k 5.0)) (define (main) (let* ((n 4) (v (make-vector n 1.0))) (display (f v n)) 0))")
                    "extern std::array<double,4> g;" "twice(a,n); scm2cpp::cu::need_host(::g); put(1); scm2cpp::cu::wrote_host(::g); return g;")
  ;; The sum of a kernel, however the loop is spelled: a block adds up its own, the host the blocks.
  (define sum-kernels
    (for/list ([loop '("(let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) (set! s (+ s (vector-ref v i)))) s)"
		       "(do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i n) s))"
		       "(let go ((i 0) (s 0.0)) (if (= i n) s (go (+ i 1) (+ s (vector-ref v i)))))")])
      (flat (cuda-cxx (string-append "(define (total v n) " loop ") (define (main) (display (total (make-vector 5000 1.0) 5000)) 0)")))))
  (check-equal? (length (remove-duplicates sum-kernels)) 1)
  (for ([text '("doubles=0.0;if(scm2cpp_t<scm2cpp_cnt){" "}scm2cpp::cu::sum_block(scm2cpp_sums,0,s);}"
		"s=s+scm2cpp::cu::sum_of(scm2cpp_sums,0,scm2cpp_cnt);")])
    (check-true (string-contains? (car sum-kernels) text) text))
  (check-false (string-contains? cuda-out "scm2cpp_sums")) ; one without
  ;; what is written by a name for an element of an array made there is a vector of that array
  (check-cuda-texts (string-append twice! "(define g (make-vector 4 1.0)) (define (f a n) (twice! g n) (let ((q (vector-ref (vector g a) 0))) (vector-set! q 0 5.0)) (twice! g n) (vector-ref g 0))"
				   "(define (main) (let* ((n 4) (v (make-vector n 1.0))) (display (f v n)) 0))")
		    "q[ 0 ] = 5.0 ; scm2cpp::cu::wrote_host(scm2cpp::unbox(g_box));")
  ;; A variable that is given another box names another vector from there on:
  ;; the one it had is marked before that, by the variable; b, which the
  ;; variable may have had as far as the analysis knows, is marked by its own.
  (check-cuda-texts (on-vectors (string-append twice! "(define (f a b n) (let ((v (vector-copy a))) (twice! a n) (set! v a) (vector-set! v 1 7.0) (twice! v n)"
                                               " (set! v (begin (vector-set! v 2 3.0) b)) (vector-set! v 2 9.0) (vector-ref a 3)))")
                                "(f v w n)")
                    "v = a_box; scm2cpp::cu::need_host(scm2cpp::unbox(v)); scm2cpp::unbox(v)[1] = 7.0; scm2cpp::cu::wrote_host(scm2cpp::unbox(v)); twice("
                    "scm2cpp::unbox(v)[2] = 3.0; scm2cpp::cu::wrote_host(scm2cpp::unbox(v));" "v = b_box; scm2cpp::cu::need_host(scm2cpp::unbox(v)); scm2cpp::unbox(v)[2] = 9.0; scm2cpp::cu::wrote_host(scm2cpp::unbox(v));")
  ;; a loop inside an expression that hands a new vector on: it is a new one each
  ;; time, and comes back after the device had it, for the host's part of the loop
  (check-cuda-texts (on-vectors (string-append twice! "(define (f n) (let loop ((v (make-vector n 1.0)) (k 0)) (if (= k 4) (vector-ref v 0) (loop (begin (twice! v n) (vector-copy v)) (+ k 1)))))")
                                "(f n)")
                    "std::vector<double> v(n,1.0); scm2cpp::cu::fresh(v); for( std::int64_t k = 0 ; k < 4 ; k += 1 ) { twice(v,n); scm2cpp::cu::need_host(v); v = scm2cpp::copied(v);"
                    "scm2cpp::cu::fresh(v); } scm2cpp::cu::need_host(v); return v[0];")
  ;; two arrays that change places in a loop stay on the device: their addresses are all that the host has to do with
  (check-cuda-texts (on-vectors "(define (f n) (let loop ((v (make-vector n 1.0)) (w (make-vector n 0.0)) (k 0)) (if (= k 4) (vector-ref v 0) (begin (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (* 2.0 (vector-ref v i)))) (loop w v (+ k 1))))))"
                                "(f n)")
                    "} std::swap(v, w); } scm2cpp::cu::need_host(v); return v[0];")
  ;; what is made on the spot is new as well where an operator hands on a vector
  ;; in it; one in a list was marked when its node was made
  (check-cuda-texts (string-append "(define (g v n) (let ((w (make-vector n 0.0))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! w i (* 2.0 (vector-ref v i)))) (vector-ref w 0)))"
				   "(define (rows n) (vector (make-vector n 1.0) (make-vector n 2.0)))"
				   "(define (f n) (for-each (lambda (v) (display (g v n))) (list (make-vector n 1.0) (make-vector n 2.0)))"
				   " (+ (g (vector-ref (rows n) 1) n) (g (cadr (list 1 (make-vector n 3.0))) n) (g ((lambda (j) (make-vector j 4.0)) n) n)))"
				   "(define (main) (display (f 3)) 0)")
		    ", scm2cpp::list<std::vector<double>> {std::vector<double>(n,1.0),std::vector<double>(n,2.0)})"
		    "g(scm2cpp::cu::argument(rows(n))[1],n)" "scm2cpp::cu::argument(boost::fusion::make_list(1,std::vector<double>(n,3.0)))" "std::int64_t j = n;" "scm2cpp::cu::argument(std::vector<double>(j,4.0))")
  ;; a row, an entry or a variable that is given another vector in the middle of
  ;; a value is marked right there, by a function that stays on the host, too;
  ;; nothing is brought back before that, which would be what a dead one had
  (check-cuda-texts (string-append twice! "(define (put! m n s) (vector-set! m 0 (make-vector n s)) s) (define (f m a n) (twice! a n) (put! m n 2.0))"
				   "(define (g m a n) (twice! a n) (+ (vector-ref a 0) (begin (vector-set! m 0 (make-vector n 3.0)) 1.0)))"
				   "(define (main) (let* ((n 4) (a (make-vector n 1.0)) (m (vector (make-vector n 1.0) (make-vector n 2.0)))) (display (f m a n)) (display (g m a n)) 0))")
		    "scm2cpp::cu::wrote_host(m[0] = std::vector<double>(n,s)); return s;" "return put(m,n,2.0);"
		    "scm2cpp::cu::wrote_host(m[0] = std::vector<double>(n,3.0));")
  ;; ... and none but the new ones: what the device computed in an argument stays there
  (check-false (regexp-match? #rx"wrote_host\\(m\\)"
			      (cuda-cxx (string-append twice! "(define g (make-vector 4 1.0)) (define (set-g! k x) (vector-set! g k x) x)"
						       "(define (f m n) (+ 1.0 (set-g! 1 (begin (twice! (vector-ref m 0) n) 2.0))))"
						       "(define (main) (let* ((n 4) (m (vector (make-vector n 1.0) (make-vector n 2.0)))) (display (f m n)) (display (vector-ref (vector-ref m 0) 1)) 0))"))))
  ;; a statement's brackets take the runtime's header with them, though no loop is a kernel; a list has none
  (let ([goes-through (lambda (made at) (cuda-cxx (format "(define (main) (let ((l ~a)) (do ((k 0 (+ k 1))) ((= k 2)) (display ~a)) 0))" made at)))])
    (for ([part '(#rx"cu::fresh\\(l\\)" #rx"include\t\"scm2cpp-cuda.hpp\"")])
      (check-regexp-match part (goes-through "(make-vector 2 1.0)" "(vector-ref l k)")))
    (check-false (regexp-match? #rx"cuda|cu::" (goes-through "(list 1.0 2.0)" "(list-ref l k)"))))
  ;; A top-level variable whose value runs a loop on the device: the
  ;; kernel stands before the closure that launches it, and the
  ;; array comes back for a main that stays on the host.
  (check-regexp-match
   #px"(?s:void scm2cpp_k\\d+\\(.*double s = [^;]*\\(\\[\\]\\(\\) -> double \\{.*scm2cpp_k\\d+<<<.*\\}\\)\\(\\), \\[\\] \\{ scm2cpp::cu::need_host\\(g\\);.*cu::need_host\\(g\\);[^{}]*\\}\\(\\);.*main\\(\\))"
   (cuda-cxx (string-append "(define n 5000) (define g (make-vector n 1.0))"
                            "(define s (let ((t 2.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! g i t)) t))"
                            "(define (main) (display (vector-ref g 3)) 0)")))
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
  ;; Vectors of integers in a place for reals: one of several, in an array;
  ;; a function's argument that is in a box; one that a let makes, in a list.
  (define total "(define (total v) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref v i)))) ((= i (vector-length v)) s))) (define (say x) (display x) x) ")
  (check-texts (string-append total "(define (f a) (let ((m (vector a (if (< (total a) 2.0) a (vector 8 6))))) (total (vector-ref m 1)))) (define (main) (display (f (vector 1.0 2.5))) 0)")
	       "scm2cpp::make_array(a,( ( total(a) < 2.0 ) ? (a) : (scm2cpp::make_array<double>(8,6)) ))")
  (check-texts (string-append total "(define (h a) (let ((m (vector a a))) (vector-set! (vector-ref m 0) 0 1.5) (total (vector-ref m 1)))) (define (main) (display (h (vector 6 4))) 0)")
	       "h(scm2cpp::make_box (scm2cpp::make_array<double>(6,4)))")
  (check-texts (string-append total "(define (g n v) (let ((l (let ((k (say n))) (list (make-vector k 3) v)))) (for-each (lambda (u) (display (total u))) l) 0)) (define (main) (g 2 (make-vector 2 0.5)))")
	       "std::int64_t k = say(n); scm2cpp::list< std::vector<double> > l = scm2cpp::list<std::vector<double>> {std::vector<double>(k,3),scm2cpp::copied(v)};")
  ;; ... a row that is an array of vectors itself: what is put into it leaves it where it is
  (check-texts "(define (f m n) (+ 1.0 (let ((r (vector-ref m 1))) (vector-set! r 0 (make-vector n 5.0)) 2.0))) (define (main) (let ((n 2)) (display (f (vector (vector (make-vector n 1.0)) (vector (make-vector n 2.0))) n)) 0))"
	       "std::array<std::vector<double>,1> & r = m[1]; r[ 0 ] = std::vector<double>(n,5.0) ; return (1.0+2.0) ;")
  ;; ... one that is only read stays const, whatever statement comes before that
  (check-texts "(define (f m b) (let ((r (vector-ref m 1))) (vector-set! b 0 5.0) r)) (define (main) (let ((n 2)) (display (vector-ref (f (vector (make-vector n 1.0) (make-vector n 2.0)) (make-vector n 0.0)) 1)) 0))"
	       "const std::vector<double> & r = m[1];")
  ;; ... rows of vectors of several lengths; a list that a caller says is one, with
  ;; an element before it; functions by name where C++ takes the type from them
  (check-texts (string-append total "(define (f) (let ((m (vector (vector (vector 1 2) (vector 0.5)) (vector (vector 0.25) (vector 3 4 5))))) (total (vector-ref (vector-ref m 1) 1)))) (define (main) (display (f)) 0)")
	       "std::array<std::array<std::vector<double>,2>,2> m = scm2cpp::make_array(scm2cpp::make_array(scm2cpp::held_as<std::vector<double>>(scm2cpp::make_array<double>(1,2)),")
  (check-texts (string-append total "(define (f) (let ((a (vector 1.0 2.0 5.0)) (b (vector 3.0 4.0))) (total (vector-ref (vector b a) 1)))) (define (main) (display (f)) 0)")
	       "total(scm2cpp::make_array<std::vector<double>>(scm2cpp::held_as<std::vector<double>>(b),scm2cpp::held_as<std::vector<double>>(a))[1])")
  (check-texts (string-append total "(define top (vector 0.0 0.0)) (define (keep! v) (set! top v) (vector-set! top 0 9.0) 1.0) (define (g) (keep! (vector 1.0 2.0 3.0)))"
			      " (define (f) (let ((a (vector 1.0 2.0)) (b (vector 3.0 4.0))) (let ((m (vector b a))) (+ (total (vector-ref m 1)) (keep! a) (vector-ref a 0))))) (define (main) (display (+ (f) (g))) 0)")
	       "std::array<double,2> b = " "std::array<std::vector<double>,2> m = ")
  (check-texts (string-append total "(define (f a c) (let ((m (vector (vector (vector 2 3) a) (vector a a)))) (vector-set! (vector-ref (vector-ref m 1) 0) 0 c) (total a))) (define (main) (display (f (vector 0.5 1.5) 2.5)) 0)")
	       "scm2cpp::make_array(scm2cpp::make_array<scm2cpp::box< std::array<double,2> >>(scm2cpp::make_box (scm2cpp::make_array<double>(2,3)),a_box),")
  (check-texts "(define (show l) (for-each (lambda (e) (display e)) l) 0) (define (f l n) (show (cons n l))) (define (main) (f (list 4 5 6) 3))"
	       "show( const scm2cpp::list<std::int64_t> & l )" "return show(scm2cpp::cons (n , l)) ;")
  (check-texts (string-append "(define (half x) (* 0.5 x)) (define (neg x) (- 0.0 x)) (define (f n) (let ((v (vector half neg)) (t (list (if (> n 2) half neg) n)) (l (list neg neg)))"
			      " (set! l (cons half l)) (+ ((vector-ref v 0) 1.5) ((car t) 2.5) ((car l) 0.5) (cadr t)))) (define (main) (display (f 3)) 0)")
	       "scm2cpp::make_array<std::function< double ( double ) >>(half,neg)" "boost::fusion::make_list(std::function< double ( double ) >(( (n > 2) ? (half) : (neg) )),n)"
	       "scm2cpp::cons (std::function< double ( double ) >(half) , l)")
  ;; ... a function that a let makes, or that is one of several: what it takes has
  ;; the length that the calls say, wherever its type is written
  (check-texts (string-append total "(define (f a) (let ((g (let ((c 2.0)) (lambda (v) (* c (total v)))))) (g a))) (define (main) (display (f (vector 1.0 2.0 3.0))) 0)")
	       "double c = 2.0; struct g_fn { double c;" "double operator()( const std::array<double,3> & v )" "} g(c) ; return g(a) ;")
  (check-texts (string-append total "(define (pick n) (cond ((> n 2) total) (else (lambda (v) 0.0)))) (define (f a n) (+ ((pick n) a) (total a))) (define (main) (display (f (vector 1.0 2.0 3.0) 3)) 0)")
	       "std::function< double ( std::array<double,3> & ) > pick( std::int64_t n )" "double operator()( std::array<double,3> & v )")
  ;; ... and functions of the program between which a choice is made, where C++
  ;; has two types for them
  (let ([more "(define (bump! v) (vector-set! v 0 9.0) (vector-ref v 0)) (define (f a n) (let ((g (if (> n 2) bump! total)) (h (if (> n 3) total last))) (+ (g a) (h a)))) (define (last v) (vector-ref v 2)) (define (main) (display (f (vector 1.0 2.0 3.0) 3)) 0)"])
    (check-texts (string-append total more)
		 "g = ( ( n > 2 ) ? (std::function< double ( std::array<double,3> & ) >(bump)) : (std::function< double ( std::array<double,3> & ) >(total)) );"
		 "h = ( ( n > 3 ) ? (total) : (last) );"))
  ;; a table or a list that is there, or one made on the spot, for a function that
  ;; writes it or may: chosen without a copy
  (check-texts (string-append "(define (put! h) (hash-set! h 1 2.5) 0) (define (mkh) (let ((h (make-hash))) (hash-set! h 1 0.5) h)) (define (f n g) (let ((t (mkh)) (l (list 1.5 2.5)))"
			      " (put! (if (> n 2) t (mkh))) (g (if (> n 2) l (list 0.5 4.5))) (hash-ref t 1))) (define (main) (display (f 3 (lambda (l) (for-each (lambda (e) (display e)) l) 0))) 0)")
	       "put(( (n > 2) ? t : scm2cpp::lv(mkh()) ))" "g(( (n > 2) ? l : scm2cpp::lv(scm2cpp::list<double> {0.5,4.5}) ))")
  ;; a let among the arguments that makes a vector of integers for one of reals
  (check-texts "(define (pick c a b) (vector-ref (if c a b) 0)) (define (f c n) (pick c (vector 0.5 1.5) (let ((k (* 2 n))) (vector k 4)))) (define (main) (display (f #t 3)) 0)"
	       "std::int64_t k = (2*n); return pick(c," "scm2cpp::lv(scm2cpp::make_array<double>(k,4))) ;")
  ;; a row in a box, made where it stands, of a vector of integers and one of reals
  (check-texts (string-append "(define (f k n) (let ((v (vector k (vector (make-vector n 3) (vector-ref k 0))))) (vector-set! (vector-ref k 0) 0 9.5)"
			      " (vector-ref (vector-ref (vector-ref v 1) 1) 0))) (define (main) (display (f (vector (make-vector 2 0.5) (make-vector 2 1.5)) 2)) 0)")
	       "scm2cpp::make_box (scm2cpp::make_array<scm2cpp::box< std::vector<double> >>(scm2cpp::make_box (std::vector<double>(n,3)),k[0]))")
  ;; the empty list has the type of the lists that stand where it does, the
  ;; streams too; one that nothing is ever put into is a list of reals
  (check-texts "(define (down n) (if (= n 0) '() (cons n (down (- n 1))))) (define (g) (let ((l '())) (set! l (cons 1.5 l)) (null? l))) (define (none) '())"
	       "scm2cpp::list< std::int64_t > down( std::int64_t n )" "return scm2cpp::list<std::int64_t> {} ;" "scm2cpp::list< double > l = scm2cpp::list<double> {};" "scm2cpp::list< double > none()")
  (check-texts "(define (upto n) (let loop ((i 0)) (if (= i n) '() (cons i (lambda () (loop (+ i 1))))))) (define (main) (display (car (upto 3))) 0)"
	       "scm2cpp::stream_cell< std::int64_t > upto_loop( std::int64_t n, std::int64_t i )" "return scm2cpp::stream_cell< std::int64_t >() ;"
	       "return scm2cpp::make_stream(i,[=]() { return upto_loop(n,std::int64_t((i+1))) ; }) ;")
  ;; ... of vectors of one length, whether one is ever put in or not, and handed
  ;; on from a table; a recursion that ends in a list of several vectors
  (check-texts "(define top '()) (define (first l) (if (null? l) (vector 0.5 0.25 0.125) (car l))) (define (main) (for-each (lambda (v) (set! top (cons v top))) '()) (display (vector-ref (first top) 0)) 0)"
	       "scm2cpp::list< std::array<double,3> > top = scm2cpp::list<std::array<double,3>> {}" "void operator()( std::array<double,3> & v )")
  (check-texts (string-append "(define t (make-hash)) (define (bump! l) (if (null? l) 0 (begin (vector-set! (car l) 0 9.0) 1)))"
			      " (define (main) (hash-set! t 1 (list (vector 1.0 2.0))) (display (bump! (hash-ref t 2 '()))) 0)")
	       "bump(scm2cpp::lv(( t.count(2) ? t.at(2) : (scm2cpp::list<scm2cpp::box< std::array<double,2> >> {}) )))")
  (check-texts "(define (from v) (cons v (delay (from (vector (+ 1.0 (vector-ref v 0)) 0.25))))) (define (f s) 0) (define (main) (display (f (from (vector 2 1)))) 0)"
	       "f( scm2cpp::stream_cell< std::array<double,2> > s )")
  (check-texts "(define (f v) (let go ((k 0)) (if (>= k 3) (list (vector 3 0.25 1.0) v v) (cons v (go (+ k 1)))))) (define (main) (display (vector-ref (car (f (vector 1.0 3 1.5))) 1)) 0)"
	       "scm2cpp::list< std::array<double,3> > f( const std::array<double,3> & v )" "return scm2cpp::list<std::array<double,3>> {scm2cpp::make_array<double>(3,0.25,1.0),v,v} ;")
  ;; the rest of a list whose elements have types of their own is a list where it
  ;; is one of a function's, or gone through
  (check-texts "(define (rest l) (cdr l)) (define (main) (for-each (lambda (x) (display x)) (cdr (list \"a\" 2.5))) (display (car (rest (list 1 2.5 3.5)))) 0)"
	       "scm2cpp::list< double > rest( const boost::fusion::list< std::int64_t,double,double > & l )" "return scm2cpp::list_as<double >(scm2cpp::cdr (l)) ;"
	       "scm2cpp::list_as<double >(scm2cpp::cdr (boost::fusion::make_list(\"a\",2.5)))")
  ;; the variable of a let in the rest of a stream is the closure's own
  (check-texts "(define (f x) (cons 6 (lambda () (cons (let ((y 2)) (+ x y)) (lambda () '()))))) (define (main) (display (car ((cdr (f 8))))) 0)"
	       "return scm2cpp::make_stream(6,[=]() { std::int64_t y = 2; return scm2cpp::make_stream((x+y),[=]() { return scm2cpp::stream_cell< std::int64_t >() ; }) ; })")
  ;; a function that a let or a define in a body names is an object of a struct that stands there, by
  ;; whichever of them; a struct in the function holds it by that type
  (define (written src) (regexp-replace* #px"lambda[0-9]+" (flat (cxx src)) "lambda"))
  (define two-values "(define (main) (let* ((n 4) (v (make-vector n 1.5))) (display (f v 2.0 n)) 0))")
  (define with-g
    (for/list ([names '("(let ((g (lambda (i) (* k (vector-ref v i))))) (+ (g 0) (g n)))" "(let () (define (g i) (* k (vector-ref v i))) (+ (g 0) (g n)))"
			"(let () (define g (lambda (i) (* k (vector-ref v i)))) (+ (g 0) (g n)))")])
      (written (string-append "(define (f v k n) " names ") " two-values))))
  (for ([text with-g])
    (check-regexp-match #rx"structg_fn{scm2cpp::cspan<double>v;double&?k;g_fn(.*)}g[(]v,k[)];return[(]g[(]0[)][+]g[(]n[)][)];" text)
    (check-false (regexp-match? #rx"std::function|structlet" text)))
  (check-equal? (third with-g) (second with-g))
  (check-texts (string-append "(define (f v k n) (let ((up (lambda (x) (+ x k)))) (define (at i) (up (vector-ref v i))) (at n))) " two-values)
	       "struct at_fn { scm2cpp::cspan<double> v; up_fn & up;" "} at(v, up) ; return at(n) ;")
  ;; ... and one of the program's own that is called so keeps the name
  (check-texts (string-append "(define (g_fn x) (* 2.0 x)) (define (f v k n) (let ((g (lambda (i) (g_fn (vector-ref v i))))) (g n))) " two-values) "struct g_fn_2 {" "g_fn_2( scm2cpp::cspan<double> v ):v(v) {}")
  ;; a lambda without a name is one of a struct that stands before the function
  (check-true (string-contains? (written (string-append "(define (f v k n) (vector-ref (vector-map (lambda (x) (* k x)) v) n)) " two-values)) "scm2cpp::vector_map(lambda(k),v)"))
  ;; a std::function takes them as they are where its type is written, and by the text where C++ goes by the expression
  (define takes "(define (twice h x) (h (h x))) ")
  (check-texts (string-append takes "(define (f v k n) (let ((up (lambda (x) (+ x k))) (down (lambda (x) (- x k)))) (+ (twice up 1.0) (twice (if (> n 2) up down) 1.0)))) " two-values)
	       "twice(up,1.0)" "( n > 2 ) ? (std::function< double ( double ) >(up)) : (std::function< double ( double ) >(down))")
  (check-texts (string-append "(define (f v k n) (let* ((up (lambda (x) (+ x k))) (l (list 1 up)) (hs (make-vector n up))) (+ ((cadr l) k) ((vector-ref hs 1) k)))) " two-values)
	       "boost::fusion::make_list(1,std::function< double ( double ) >(up))" "std::vector<std::function< double ( double ) >> hs(n,up)")
  ;; ... which it does for the vectors that the copies of a function take, where these become one template
  (let ([text (written (string-append "(define (on h v) (h v)) (define (over h v) (h (vector-ref v 0))) (define (second v) (vector-ref v 1)) (define (main) (display (on second (vector 1 2)))"
				      " (display (on (lambda (v) (vector-ref v 1)) (vector 1.5 2.5))) (display (over (lambda (x) (> x 1)) (vector 1 2))) (display (over (lambda (x) (> x 1.5)) (vector 1.5 2.5))) 0)"))])
    (for ([part '("on(std::function<std::int64_t(std::array<int,2>&)>(second)," "on(std::function<double(std::array<double,2>&)>(lambda{})," "over(lambda{},")])
      (check-true (string-contains? text part) part)))
  ;; one that is given another function is a std::function, which those who call it look at
  (check-texts (string-append "(define (f v k n) (let ((h (lambda (x) (+ x k)))) (define (at i) (h (vector-ref v i))) (let ((a (at 0))) (set! h (lambda (x) (- x k))) (+ a (at 1))))) " two-values)
	       "std::function< double ( double ) > & h;")
  ;; what a function takes that nobody calls is an integer, where no argument tells: in a lambda that is handed on
  ;; or given back, and in what a function takes that it takes; a function of the top level is a template
  (check-true (string-contains? (written "(define (use h) 1.5) (define (main) (display (use (lambda (i) 2.0))) 0)") "structlambda{lambda(){}doubleoperator()(std::int64_ti)"))
  (check-texts "(define (f k) (define (at g x) (g x) k) (at (lambda (x) x) 1.5)) (define (main) (display (f 1.5)) 0)" "double operator()( std::function< double ( double ) > g, double x )")
  (check-texts "(define (f k) (define (at g) k) (at (lambda (x) 0.5))) (define (main) (display (f 1.5)) 0)" "double operator()( std::function< double ( std::int64_t ) > g )")
  (check-texts "(define (f k) (let ((g (lambda (x) k))) (g k)))" "template< typename Unknown_type1Type > Unknown_type1Type f( Unknown_type1Type k )")
  ;; a lambda in the body of a lambda has a name by then as well (alpha-conv.scm)
  (check-false (regexp-match? #rx"[?][(]lambda" (written (string-append takes "(define (f v k n) (let ((g (lambda (x) (twice (if (= x 0.0) (lambda (i) 1.0) (lambda (z) (* 2.0 z))) x)))) (g k))) " two-values))))
  ;; a type that is left open has a number of its own in each function: what
  ;; stands in front does not change it
  (for ([before '("" "(define (g a b) b) ")])
    (check-texts (string-append before "(define (f x y) y)")
		 "template< typename Unknown_type1Type,typename Unknown_type2Type > Unknown_type2Type f( Unknown_type1Type x, Unknown_type2Type y )")
    (check-texts (string-append before "(define (evens s) (cons (car s) (delay (evens (force (cdr (force (cdr s))))))))")
		 "template< typename Unknown_type1Type > scm2cpp::stream_cell< Unknown_type1Type > evens( scm2cpp::stream_cell< Unknown_type1Type > s )"))
  (check-texts "(define (f x y) (set! u 20) (+ x y))" "Unknown_type1Type f( Unknown_type1Type x, Unknown_type1Type y )" "u = 20 ;")
  (check-texts "(define (f x y) (+ 10 (let ((v 3) (u 10)) (set! u 20) (+ u y))))" "std::int64_t f( Unknown_type1Type x, std::int64_t y )" "u = 20 ; return (10+(u+y)) ;")
  (check-texts "(define (f x y) (+ 10 (let ((v (+ x 3)) (u (* 10 y))) (set! u 20) (+ x y))))" "std::int64_t f( std::int64_t x, std::int64_t y )" "u = 20 ; return (10+(x+y)) ;")
  (check-texts "(define (f x y) (let ((z (lambda (x y) (+ x y)))) (lambda (u v) x (+ u v))))"
	       "std::function< std::int64_t ( std::int64_t,std::int64_t ) > f( Unknown_type1Type x, Unknown_type2Type y )")
  ;; a function that gives a value and has a branch without one: what stands there
  ;; is a statement, and the function gives something of its type; a clause of cond
  ;; that is a test alone gives what the test does
  (check-texts "(define (f x) (if (> x 0) 1 (do ((i 0 (+ i 1))) ((= i 3)) (display i))))"
	       "if( x > 0 ) { return 1 ; } else { for( std::int64_t i = 0 ; i < 3 ; i += 1 ) { std::cout << i ; } } return {} ; }")
  (check-texts "(define (f x) (cond ((= x 1) \"one\") ((= x 2) \"two\")))" "else if(x == 2) { return \"two\" ; } return {} ; }")
  (check-texts "(define (f x) (cond ((> x 3)) ((g x)) (else (= x 0)))) (define (g x) (< x -3))" "if(x > 3) { return true ; } else { bool test" " = g(x);" "else { return x == 0 ; } } }")
  (check-texts "(define (p x) (newline)) (define (f v x) (let ((y (* x 2))) (if (> y 0) (p y) (if (< y -5) y (vector-set! v 0 y)))))"
	       "if( y > 0 ) { p(y) ; } else { if( y < -5 ) { return y ; } else { v[ 0 ] = y ; } } return {} ; }")
  (check-texts "(define (f v n) (do ((i 0 (+ i 1)) (s 0 (+ s (vector-ref v i)))) ((= i n) (if (> s 3) s (display s)))))"
	       "for( std::int64_t i = 0 ; i < n ; i += 1 ) { s = (s+v[i]) ; } if( s > 3 ) { return s ; } else { std::cout << s ; } return {} ; }")
  (for ([p '("(define (f x) (if (> x 0) x 0))" "(define (f x) (if (> x 0) (display x) (newline)))" "(define (f x) (cond ((> x 0) x) (else (display x) 0)))"
	     "(define (f v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i 0)))" "(define (f v n) (do ((i 0 (+ i 1))) ((= i n) i) (vector-set! v i 0)))")])
    (check-false (regexp-match? #rx"{} ;" (apply string-append (translate p "()"))) p))
  (check-texts "(define (f v) (let ((s 0.0)) (vector-for-each (lambda (x) (if (> x 1.5) (set! s (+ s x)) 0)) v) s)) (define (main) (display (f (vector 1.0 2.0))) 0)"
	       "if( x > 1.5 ) { scm2cpp::set_box (s, (scm2cpp::unbox (s)+x)) ; } else { return 0 ; } return {} ; }")
  ;; a variable of vectors of rows that is given a row: C++ has no type for it, but the translation ends
  (check-texts "(define (mat n c) (vector (make-vector n c))) (define (f n) (let ((w (vector (mat n 3.0)))) (set! w (mat n 9.5)) (vector-ref (vector-ref w 0) 0)))"
	       "w = mat(n,9.5) ;")
  ;; a function that std or Boost has too, where it is given more than numbers
  (check-texts (string-append "(define (insert t i k) (+ k (vector-ref (car t) i))) (define (end v) (vector-ref v 2)) (define (next a b) (+ a b))"
			      " (define (f) (+ (insert (list (vector 1 2 3) (vector 7)) 0 4) (end (vector 1 2 3)) (next 1 2)))")
	       "return (::insert(scm2cpp::lv(" "+::end(scm2cpp::lv(scm2cpp::make_array<int>(1,2,3)))+next(1,2)) ;")
  (check-texts "(define (f fill v) (fill v 1))" "return fill(v,1) ;")
  (check-texts "(define (max2 v w) (max (vector-ref v 0) (vector-ref w 0))) (define (f) (max2 (vector 1 2) (vector 3 1)))"
	       "return scm2cpp::max2(v[0],w[0]) ;" "return ::max2(")
  ;; a list that a loop goes through, while its variable is given another one
  (check-texts "(define (f) (let ((l (list 1 2))) (let loop ((p l)) (if (null? p) 0 (begin (set! l (cons 3 l)) (+ (car p) (loop (cdr p))))))))"
	       "return loop(scm2cpp::lv(scm2cpp::copied(l))) ;")
  ;; the offset i*p+j is computed in long long; the factors keep their types
  (check-regexp-match
   #px"x\\[\\(\\(\\(long long\\)i\\*p\\)\\+j\\)\\]"
   (apply string-append
          (translate "(define (g x i p j) (+ 1.0 (vector-ref x (+ (* i p) j))))" "()")))
  ;; a product that a macro of the program's own makes, under --blas and --cublas,
  ;; where half is a type of CUDA's headers.  Last here: a binding, once loaded, stays.
  (for ([mode '("cblas" "cublas")] [name '("half" "half_scm")])
    (define text
      (parameterize ([current-environment-variables (environment-variables-copy (current-environment-variables))])
	(putenv "SCM2CPP_BLAS" mode)
	(cxx (string-append "(define-macro (define-kernel name . body) `(define (,name x g n p) (with-arrays ((x (p n)) (g (p p))) ,@body 0)))"
			    "(define-kernel half (array-set! g (matmul x (transpose x)))) (define (main) (half (make-vector 6 1.0) (make-vector 4 0.0) 3 2))"))))
    (check-true (string-contains? text (string-append "\n" name "( const std::array<double,6> & x")) mode)
    (check-true (string-contains? text "scm2cpp::blas_syrk(g, ") mode))
  ;; --derive without a library: a product is a call of scm2cpp-loops.hpp, its sizes integers where nothing
  ;; else says so, and a loop around it runs on threads if each round makes the array that it goes into
  (for ([product '("(let ((h (make-vector (* p p) 0.0))) (with-arrays ((h (p p))) (array-set! h (matmul (transpose x) x)) (vector-set! s q (vector-ref h 0))))"
		   "(array-set! g (matmul (transpose x) x)) (vector-set! s q (vector-ref g 0))")]
	[array '("h" "g")] [parallel? '(#t #f)])
    (define text
      (parameterize ([current-environment-variables (environment-variables-copy (current-environment-variables))])
	(putenv "SCM2CPP_DERIVE" "1") (putenv "SCM2CPP_PARALLEL" "omp")
	(cxx (format "(define (f x g s n p r) (with-arrays ((x (n p)) (g (p p)) (s (r))) (do ((q 0 (+ q 1))) ((= q r)) ~a) 0))" product))))
    (check-true (string-contains? text (format "scm2cpp::loops::syrk(~a, x, 1.0, 0.0, 1, p, n)" array)) text)
    (check-true (string-contains? text "std::int64_t  n,  std::int64_t  p,") text)
    (check-equal? (string-contains? text "#pragma omp parallel for") parallel? text)))
