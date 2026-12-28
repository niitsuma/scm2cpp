#lang racket
;;;; Box folds as table reads (-I).
;;;;
;;;; A loop nest that fills s[i,j,..] with the fold of v over the box from
;;;; the origin to (i,j,..) is recognised, whatever its rank, and written as
;;;; a table built once (scm2cpp::integral_image, scm2cpp::monoid_table)
;;;; and one read per element.
;;;;
;;;;   integ-boxsum-nest       the C++ of such a nest, or #f
;;;;   with-integ-share-plan   nests of one sequence read one table
;;;;
;;;; The emitter's part, how a variable and an expression are written and
;;;; what a variable is called in the source, is handed in.  (The range folds of rewrite-rangefold.scm are another
;;;; rewrite, from Scheme to Scheme.)
;;[ja] 原点からの箱の畳み込みを書く入れ子ループを、表の構築と 1 回の参照に直す(-I)。
;;[ja] 認識は文面だけで行い、変数と式の C++ への書き方と、変数の元の綴りは出力器から受け取る。

(provide integ-boxsum-nest with-integ-share-plan integ-reset!)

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
;; name in the source, which WRITTEN gives.
;;[ja] 配列 v の階数 rank の入れ子に積分画像化を適用してよいかを返す。
;;[ja] auto なら常に真。名前指定なら α 変換前の元の名前でも照合し、
;;[ja] 階数が指定されていればそれも一致することを要求する。
(define (integ-hinted? v rank written)
  (let ([h (integ-hints)])
    (cond [(eq? h 'auto) #t]
	    [(list? h) (let ([e (or (assq v h) (assq (written v) h))])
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
;;;; and nothing from the first to the last changes that array,
;;;; a single snapshot serves them all: the first nest declares and builds
;;;; the table, without braces so it lives to the end of the enclosing
;;;; scope, and the later nests only query it. integ-share-plan holds the
;;;; decision while the sequence is being emitted (with-integ-share-plan):
;;;; it is for those statements and no other, a nest inside a let or a loop
;;;; that comes later may find the array changed.
;;[ja] -I の表共有の決定。文 → (表名 構築済みか)。列を出力するあいだだけ with-integ-share-plan が積む。
;;[ja] 計画に載った文だけのもので、あとの let やループの中の入れ子は、配列が変わったあとかもしれないので使わない。
(define integ-share-plan (make-parameter '()))  ; alist statement -> (vector table-name built?)
;; The tables' C++ names, each its own in the program: two sequences may stand in
;; one block of C++, which writes a let without one.
;;[ja] 表の C++ での名前。let は C++ では独自のブロックを持たないことがあるので、列が違えば名前も変える。
(define table-names (make-hash))        ; name -> how many have it
(define (integ-reset!) (hash-clear! table-names))
(define (table-name! name)
  (hash-update! table-names name add1 0)
  (match (hash-ref table-names name) [1 name] [n (format "~a_~a" name n)]))
;;[ja] 文の列 Es の中で同じ配列・同じ演算子・同じ大きさの箱畳み込み
;;[ja] 入れ子が 2 つ以上あり、最初から最後までの区間でその配列が
;;[ja] 変わらなければ、1 つの表を共有する計画を立てて返す。
;;[ja] 返り値は 文 から (vector 表名 構築済み?) への
;;[ja] 連想リスト。大きさが異なる要求が混じる配列は共有しない。
(define (integ-plan-sequence Es cname written changes?)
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
		      (integ-hinted? v rank written)
		      (let ([lo (apply min idxs)] [hi (apply max idxs)])
			(for/and ([e Es] [i (in-naturals)])
			  (or (< i lo) (> i hi)
			      (not (ormap (lambda (x) (changes? e x)) (cons v (filter symbol? (flatten (caddr key)))))))))
		      ;; two folds under different operators must not
		      ;; share one table, so the C++ name carries the operator
		      (let ([table (vector (table-name! (format "scm2cpp_ii_~a~a" (cname v)
								(if (eq? op '+) ""
								    (format "_~a" (cname op)))))
					   #f)])
			(map (lambda (i) (cons (list-ref Es i) table)) idxs)))))
	     keys)])
    (append* cands)))
;;[ja] 認識済みの箱畳み込み入れ子を、表の構築と問い合わせループの
;;[ja] C++ 文字列に変換して返す。+ なら integral_image の query、
;;[ja] 他の演算子なら monoid_table の prefix を使う。共有計画に
;;[ja] 載っていれば最初の入れ子だけ構築し、以後は問い合わせのみ出す。
(define (integ-emit V S Is Ns Z OP cname cexp share)
  (let* ([n (length Is)]
	   [cis (map cname Is)] [cns (map cexp Ns)]
	   [cv (cname V)] [cs (cname S)] [et (integ-elem-type Z)]
	   [zeros (map (lambda (_) "0") cis)]
	   [loops (string-join
		   (map (lambda (ci cn) (format "for (int ~a = 0; ~a < ~a; ~a++)" ci ci cn ci))
			cis cns)
		   "\n")]
	   [tname (if share (vector-ref share 0) "scm2cpp_ii")]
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
     [(and share (vector-ref share 1))
	;; already built earlier in this write-free span; query only
	queries]
     [share
	(vector-set! share 1 #t)
	(string-append build queries)]
     [else (string-append "{ " build queries " }")])))
(define (with-integ-share-plan Es cname written changes? thunk)
  (parameterize ([integ-share-plan (append (integ-plan-sequence Es cname written changes?) (integ-share-plan))])
    (thunk)))
;; The C++ of EXPR as a table built and read, where it is a box-fold nest
;; the hints allow; #f otherwise.  CNAME writes a variable, CEXP an
;; expression, as the emitter does; WRITTEN gives a variable's name in the
;; source; (CHANGES? E V): may the code E change the array V?  A nest that
;; writes the array it sums, by another name, is none.
;;[ja] 文 expr が箱畳み込み入れ子でヒントも許していれば、積分画像版の C++ 文字列を返す。
;;[ja] そうでなければ #f。cname・cexp は出力器の、変数と式を C++ にする関数、written は変数の元の綴りを返す関数、
;;[ja] changes? は、式が配列を(別の名前を通しても)書き換えることがあるかを答える関数。
(define (integ-boxsum-nest expr cname cexp written changes?)
  (let-values ([(V S Is Ns Z OP) (integ-match-nest expr)])
    (and V (integ-hinted? V (length Is) written) (not (changes? expr V))
	 (integ-emit V S Is Ns Z OP cname cexp (cond [(assq expr (integ-share-plan)) => cdr] [else #f])))))

(module+ test
  (require rackunit)
  (define (nest op seed [v 'v] [s 's])
    `(do ((i 0 (+ i 1))) ((= i n))
       (do ((j 0 (+ j 1))) ((= j m))
         (let ((acc ,seed))
           (do ((a 0 (+ a 1))) ((= a (+ i 1)))
             (do ((b 0 (+ b 1))) ((= b (+ j 1)))
               (set! acc (,op acc (vector-ref ,v (+ (* a m) b))))))
           (vector-set! ,s (+ (* i m) j) acc)))))
  (define (matched e) (let-values ([(V S Is Ns Z OP) (integ-match-nest e)]) (list V S Is Ns Z OP)))
  (check-equal? (matched (nest '+ 0)) '(v s (i j) (n m) 0 +))
  ;; the seed must be the operator's identity, and the operator catalogued
  (check-false (car (matched (nest '+ 1.0))))
  (check-equal? (car (matched (nest '* 1.0))) 'v)
  (check-false (car (matched (nest '- 0))))
  ;; in place, the nest reads what it has overwritten
  (check-false (car (matched (nest '+ 0 'v 'v))))
  (define (changes? e v) (match e [`(vector-set! ,x ,_ ...) (eq? x v)] [`(let ,_ ,b) (changes? b v)] [_ #f]))
  (define (emit e [written values] #:changes? [changes? changes?])
    (integ-boxsum-nest e symbol->string (lambda (x) (format "~a" x)) written changes?))
  (parameterize ([current-environment-variables (make-environment-variables)])
    (check-false (emit (nest '+ 0)))		; no hint, no table
    (putenv "SCM2CPP_INTEG" "v:3")
    (check-false (emit (nest '+ 0)))		; a hint of another rank
    (putenv "SCM2CPP_INTEG" "v")
    (check-false (emit (nest '+ 0) #:changes? (lambda (e v) #t)))	; s may be v by another name
    (check-regexp-match #rx"integral_image<int,2> scm2cpp_ii;" (emit (nest '+ 0)))
    ;; ... the array going by its name in the source
    (check-false (emit (nest '+ 0 'v12)))
    (check-regexp-match #rx"scm2cpp_ii" (emit (nest '+ 0 'v12) (lambda (x) (if (eq? x 'v12) 'v x))))
    (check-regexp-match #rx"monoid_table<double,2,scm2cpp::mt_mul<double>>" (emit (nest '* 1.0)))
    ;; two nests over one array share a table: built once, unless v is written between
    (define (builds Es)
      (integ-reset!)
      (with-integ-share-plan Es symbol->string values changes?
        (lambda () (map (lambda (e) (and (regexp-match? #rx"build" (or (emit e) "")) #t)) Es))))
    (check-equal? (builds (list (nest '+ 0 'v 's) (nest '+ 0 'v 'u))) '(#t #f))
    (check-equal? (builds (list (nest '+ 0 'v 's) '(vector-set! v 0 1) (nest '+ 0 'v 'u))) '(#t #f #t))
    ;; ... another nest, in a let after them, say, has its own, and another two have theirs by another name
    (define two (list (nest '+ 0 'v 's) (nest '+ 0 'v 'u)))
    (define (names Es)
      (with-integ-share-plan Es symbol->string values changes?
        (lambda () (map (lambda (e) (cadr (regexp-match #rx"(scm2cpp_ii[a-z0-9_]*)[.]" (emit e)))) (append Es (list (nest '+ 0 'v 'w)))))))
    (integ-reset!)
    (check-equal? (names two) '("scm2cpp_ii_v" "scm2cpp_ii_v" "scm2cpp_ii"))
    (check-equal? (names two) '("scm2cpp_ii_v_2" "scm2cpp_ii_v_2" "scm2cpp_ii"))
    (check-equal? (integ-share-plan) '())))
