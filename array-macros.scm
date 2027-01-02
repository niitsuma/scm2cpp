#lang racket
;; The array-and-fold layer, available to every translation unit.
;;
;; Each definition is a macro of every program: the translator
;; (macro-expand.scm) and the test oracle, which makes Racket macros of
;; them, take them from the table LAYER-MACROS.  A program that defines
;; a macro or a function of the same name has its own.
;;
;;   (range-for (i n) body ...)          loop i = 0 .. n-1
;;   (range-for (i a b) body ...)        loop i = a .. b-1
;;   (range-fold ((acc init) (i n)) e)   fold; e yields the next acc
;;   (range-sum (i n) e)                 sum of e, an unnamed fold
;;   (with-arrays ((a (d0 d1 ...)) ...) body ...)
;;       (array-ref a i j)               row-major affine subscript
;;       (array-set! a i j v)            value last, as in SRFI 25
;;       (array-inc! a i j e)            a[i][j] += e
;;       (array-dec! a i j e)            a[i][j] -= e
;;       (array-mul! a i j e)            a[i][j] *= e
;;       (array-div! a i j e)            a[i][j] /= e
;;       (array-sum e)                   sum of an array expression
;;       (array-reduce op id e)          the same fold under another
;;                                       monoid: op a literal operator
;;                                       symbol (+ * min max), id its
;;                                       identity; e an array expression
;;                                       or a (sub ...) hyperrectangle.
;;                                       array-sum is (array-reduce + 0.0 e)
;;       (array-set! s i j (array-sum (box v i j)))
;;                                       prefix box sum: s[i,j] gets the
;;                                       fold of v over [0,i]x[0,j]
;;       (array-sum (sub a lo1 hi1 ... lok hik))
;;                                       sum over the axis-aligned
;;                                       hyperrectangle, one [lo,hi)
;;                                       pair per axis of a's rank --
;;                                       numpy's a[lo1:hi1, ...].sum()
;;       (array-dot u v)                 = (array-sum (* u v))
;;       (array-set! y e)                y = e, elementwise
;;       (array-inc! y e)                y += e, elementwise; here, too,
;;       (array-dec! y e)                y -= e  e is an array expression
;;       (array-mul! y e)                y *= e  or a scalar, which is the
;;       (array-div! y e)                y /= e  same for all elements
;;       (array-gather! dst src idx)     dst[i] = src[idx[i]] -- numpy's
;;                                       dst = src[idx]. Iterations are
;;                                       independent, so -P omp can run
;;                                       them in parallel, which is the
;;                                       point: a permutation applied as
;;                                       a gather has no carried state,
;;                                       where the swap loop it replaces
;;                                       does.
;;       (array-permute! a idx)          a = a[idx] in place, through a
;;                                       temporary copy of a
;;       (row-inc! a i e)                row i of 2-D a, += e; likewise
;;       (row-dec! a i e)                row-set!, row-mul!, row-div!, for
;;       (col-inc! a j e)                =, *= and /=
;;       (col-dec! a j e)                column j, and col-set! etc.
;;       (row a j), (col a j)            row j / column j of a declared
;;                                       2-D a as a vector operand (a
;;                                       column is strided); with more
;;                                       indices, (row a i j) / (col a j k)
;;                                       and (row-dec! a i j e) etc., a
;;                                       fiber of a rank-3 a along its
;;                                       last / first axis
;;       (array-set! y (contract (k ..) (i ..) (a la ..) (b lb ..)))
;;                                       the contraction, numpy's einsum:
;;                                       y[i ..] = sum over k .. of a * b,
;;                                       la / lb naming the index on each
;;                                       axis of a / b (one label per
;;                                       declared axis; every k on both,
;;                                       every i on exactly one); a, b a
;;                                       declared name of any rank or an
;;                                       expression over such names of one
;;                                       shape.  array-inc!/array-dec!: += -=.
;;                                       matmul below is the two-index case.
;;                                       More operands are a longer product:
;;                                       (contract (k) (i j) (x i k) (w k) (x j k))
;;                                       is the Gram matrix of x with the
;;                                       weights w, x diag(w) x'.
;;       (array-set! y (matmul a b))     whole-array matrix product, numpy's
;;       (array-inc! y (matmul a b))     y = a @ b, y += a @ b, y -= a @ b;
;;       (array-dec! y (matmul a b))     a, b, c declared 2-D names, v an
;;                                       expression over vectors, e one over
;;                                       matrices, these are the products:
;;                                         (matmul a (transpose b))
;;                                         (matmul a e)
;;                                         (matmul a v)
;;                                         (matmul (transpose a) v)
;;                                         (matmul (transpose e) b)
;;                                       (matmul a (transpose a)) and
;;                                       (matmul (transpose a) a) are
;;                                       symmetric: the upper triangle and
;;                                       its mirror.
;;       (array-mul! y (matmul a b))     y *= a @ b, y /= a @ b: the product
;;       (array-div! y (matmul a b))     into a temporary of y's shape first.
;;       A nested with-arrays sees the declarations of the enclosing
;;       one (inner names shadow), so a form may mix names of both.
;;
;; An array expression is
;;   - a declared name;
;;   - a view, a vector: (row a j), (col a j), or a slice (slice u lo hi)
;;     or (slice u lo hi step) of a vector, the numpy u[lo:hi:step] with
;;     the half-open interval, which is empty where hi is not above lo;
;;   - (+ - * /) over such expressions of one shape and scalars, the scalars
;;     broadcasting;
;;   - (scale c e), the scalar multiple named as such.
;; The expression tree stays visible until expansion, so the derivation
;; (rewrite-derive.scm) and the BLAS lowering (rewrite-blas.scm) read the
;; algebra: y -= coef*u is the formula (array-dec! y (scale coef u)), not
;; a fused primitive that hides its own structure.
;;
;; scale exists beside the overloaded * because the two carry different
;; information.  (* a b) needs the declarations to say whether it is a
;; ring product or a module action; (scale c v) says so itself, and it is
;; checked: a scale whose first operand is an array is refused, where *
;; would have read a misspelled name as a scalar.
;;
;; A form is evaluated as numpy evaluates it.  The right side is what it
;; was before the array on the left is given anything: (array-div! u
;; (vector-ref u 0)) divides all of u by one number, (row-inc! g 1 (col
;; g 0)) adds the column as it stood, and (array-set! g (matmul g g)) is
;; the square of g.  Where a loop would read elements that it has already
;; written, the right side is made in an array of its own first.  An
;; index, or a number in an expression, is evaluated once, whatever it
;; calls.  Two names are taken for two arrays, as BLAS takes them.
;;
;; Storage stays one flat vector per array and every subscript stays one
;; affine expression, so the generated C++ is the loop nest the flat
;; kernels wrote by hand -- verified bit-for-bit on the lasso kernels.

(provide layer-macros read-by-with-arrays)

(define layer-macros (make-hasheq))	; name -> procedure: a use -> the form it stands for

;; (define-macro name [pattern body ..] ..): a pattern is of what stands
;; after the name in a use
(define-syntax-rule (define-macro name [pattern body ...] ...)
  (hash-set! layer-macros 'name
	     (lambda (use)
	       (match (cdr use)
		 [pattern body ...] ...
		 [_ (error (format "~a is not written this way" 'name))]))))

;; the variables of an expansion: a symbol of its own for each, which
;; macro-expand.scm spells
(define (fresh . stems) (apply values (map gensym stems)))
;; Names for values that are to be there once: (name stem e) is a new one, for
;; that of E, and (bindings) are those of all that were given, in order.
(define (names-for-values)
  (define given '())
  (values (lambda (stem e) (define x (gensym stem)) (set! given (cons (list x e) given)) x)
	  (lambda () (reverse given))))

;; (int64-elements name ..): the integer arrays bound to these names --
;; parameters and make-vector locals, anywhere in the program -- hold
;; std::int64_t elements instead of int: an index array whose values
;; can pass 2^31, such as CSR row pointers (scipy's indptr past 2^31
;; nonzeros).  A marker the translator takes out; Racket ignores it.
;;[ja] (int64-elements 名前 ..): この名前に束縛された整数配列(引数と
;;[ja] make-vector の局所変数、プログラム全体)の要素を int でなく
;;[ja] std::int64_t にする。値が 2^31 を超えうる添字配列(CSR の行ポインタ)用。
(define-macro int64-elements
  [names `'(int64-elements ,@names)])

;;;; ---------------- loops and folds ----------------

;; I = LO .. HI-1
(define (loop i lo hi . body)
  `(do ((,i ,lo (+ ,i 1))) (,(at-end i hi)) ,@body))

;; for each I = 0 .. N-1, ACC, which is INIT first, is given the value of NEXT
(define (fold stem i n acc init next [end (at-end i n)])
  (define again (gensym stem))
  `(let ,again ((,i 0) (,acc ,init))
     (if ,end ,acc (,again (+ ,i 1) ,next))))

;; the sum of E; (+ acc e) is the shape that the derivation reads
(define (sum-over i n e [end (at-end i n)])
  (define acc (gensym 'sum))
  (fold 'fold i n acc 0.0 `(+ ,acc ,e) end))

;; I, which goes up by ones, has come to N.  The length of a slice, or of an
;; axis of a sub, may be below zero, and there is nothing in it then; an
;; extent of an array may not.
;;[ja] 添字 i が終わり n に来たか。slice や sub の軸の長さは負になりうる(そのときは空)ので、>= で調べる。
;;[ja] 宣言された軸の長さは負にならない。
(define (at-end i n) `(,(if (below-zero? n) '>= '=) ,i ,n))
(define (below-zero? n)			; may it be?
  (match n
    [(? number?) (< n 0)]
    [(? extent?) #f]
    [`(vector-length ,_) #f]
    [`(- ,(? number? hi) ,(? number? lo)) (< hi lo)]
    [`(- ,n 0) (below-zero? n)]
    [`(- (+ ,lo ,n) ,lo) (below-zero? n)]
    [`(,(or '+ '* 'min) ,ns ...) (ormap below-zero? ns)]
    [_ #t]))
(define (extent? n) (for/or ([a (declared)]) (and (member n (second a)) #t)))

;; (LOOP N), a loop up to N that binds the names XS.  N is outside of it: a variable by one of these
;; names there is another one, and N has a name of its own then.
;;[ja] 名前 xs を束縛し、n まで回るループ。n はループの外の式なので、そこに xs と同じ名前があれば、それは外側の変数を指す。
;;[ja] そのときは、n に別の名前を付けてループの前で読む。
(define (up-to n xs loop)
  (cond [(ormap (lambda (x) (memq x (flatten n))) xs)
	 (define bound (gensym 'bound))
	 `(let ((,bound ,n)) ,(loop bound))]
	[else (loop n)]))
(define (range-loop i lo hi body)
  (up-to hi (list i) (lambda (hi) `(do ((,i ,lo (+ ,i 1))) ((= ,i ,hi)) ,@body))))

(define-macro range-for
  [`((,i ,n) ,body ...) (range-loop i 0 n body)]
  [`((,i ,lo ,hi) ,body ...) (range-loop i lo hi body)])
(define-macro range-fold
  [`(((,acc ,init) (,i ,n)) ,next) (up-to n (list i acc) (lambda (n) (fold 'fold i n acc init next `(= ,i ,n))))])
(define-macro range-sum
  [`((,i ,n) ,e) (up-to n (list i) (lambda (n) (sum-over i n e `(= ,i ,n))))])

;;;; ---------------- Racket's for loops ----------------
;;;;
;;;;   (for/fold ((acc z)) (clause ..) body ..)   one accumulator; the body's
;;;;   (for*/fold ((acc z)) (clause ..) body ..)  value is the next acc
;;;;   (for/sum (clause ..) body ..)              from 0 under +
;;;;   (for/sum+ #:zero z #:add add (clause ..) body ..)
;;;;                                              under any add with its zero
;;;;   for*/sum, for*/sum+                        the nested forms
;;;;   (for/fold/derived orig ((acc z)) ..), for*/fold/derived
;;;;                                              orig is dropped, so that a
;;;;                                              file's own define-syntax of
;;;;                                              for/sum+ by them works
;;;;
;;;; A clause is (x (in-vector v)), (x (in-vector v lo)), (x (in-vector v lo
;;;; hi)), (i (in-range n)) or (i (in-range a b)).  The for/ forms step their
;;;; clauses together and stop at the first to run out; the for*/ forms nest
;;;; them, a later clause seeing the variables of the earlier ones.  A clause
;;;; evaluates its vector and its bounds once, before its loop, so the rounds
;;;; are the same whatever the body assigns.  Each is
;;;; one counting do loop, bounded by >=, and the variable of an in-vector
;;;; clause is bound by vector-ref, so
;;;;
;;;;   (for*/sum ((row (in-vector m r0 r1)) (x (in-vector row c0 c1))) x)
;;;;
;;;; is the plain nest over rows r0..r1-1 and columns c0..c1-1 -- the shape
;;;; raised to a range fold (rewrite-rangefold.scm).

(define-macro for/fold  [`(,accs ,clauses ,body ...) (for-fold #f accs clauses body)])
(define-macro for*/fold [`(,accs ,clauses ,body ...) (for-fold #t accs clauses body)])
(define-macro for/fold/derived  [`(,_ ,accs ,clauses ,body ...) `(for/fold ,accs ,clauses ,@body)])
(define-macro for*/fold/derived [`(,_ ,accs ,clauses ,body ...) `(for*/fold ,accs ,clauses ,@body)])
(define-macro for/sum  [`(,clauses ,body ...) (for-sum 'for/fold '+ 0 clauses body)])
(define-macro for*/sum [`(,clauses ,body ...) (for-sum 'for*/fold '+ 0 clauses body)])
(define-macro for/sum+
  [(or `(#:zero ,z #:add ,add ,clauses ,body ...) `(#:add ,add #:zero ,z ,clauses ,body ...))
   (for-sum 'for/fold add z clauses body)])
(define-macro for*/sum+
  [(or `(#:zero ,z #:add ,add ,clauses ,body ...) `(#:add ,add #:zero ,z ,clauses ,body ...))
   (for-sum 'for*/fold add z clauses body)])

(define (for-sum form add z clauses body)
  (define acc (gensym 'sum))
  `(,form ((,acc ,z)) ,clauses (,add ,acc ,(block body))))

(define (for-fold nested? accs clauses body)
  (match accs
    [`((,acc ,init))
     (define arranged (if (or nested? (<= (length clauses) 1)) one-in-another side-by-side))
     (define-values (before loops) (arranged (map read-clause clauses) `(set! ,acc ,(block body))))
     `(let ((,acc ,init) ,@before) ,loops ,acc)]
    [_ (error "for/fold: one accumulator ((acc init))" accs)]))

(define (block body)			; its value
  (match body
    [(list (list* (or 'define 'define-values) _)) `(let () ,@body)]
    [(list e) e]
    [_ `(let () ,@body)]))

;; A clause: the loop counts from LO up to HI, and VAR is the counter, or the
;; element there of VECTOR, if this is not #f.  BEFORE: the bindings of what is
;; evaluated once, before the loop, and where the accumulator is not seen.  (A
;; name that is of no use, macro-expand.scm takes away again.)
(struct clause (var vector lo hi before))
(define (read-clause c)
  (define (read x v lo hi)
    (define-values (name bindings) (names-for-values))
    (define (once stem e) (if (or (not e) (number? e)) e (name stem e)))
    (let* ([v (once 'vec v)] [lo (once 'bound lo)] [hi (once 'bound hi)])
      (clause x v lo (or hi `(vector-length ,v)) (bindings))))
  (match c
    [`(,i (in-range ,hi)) (read i #f 0 hi)]
    [`(,i (in-range ,lo ,hi)) (read i #f lo hi)]
    [`(,x (in-vector ,v)) (read x v 0 #f)]
    [`(,x (in-vector ,v ,lo)) (read x v lo #f)]
    [`(,x (in-vector ,v ,lo ,hi)) (read x v lo hi)]
    [`(,_ (,(and sequence (or 'in-range 'in-vector)) ,_ ,_ ,_ ...)) (error (format "for: ~a takes no step" sequence) c)]
    [_ (error "for: a clause is (x (in-vector v [lo [hi]])) or (i (in-range [a] b))" c)]))
;; what VAR is when the counter is at PLACE
(define (value-at c place) (if (clause-vector c) `(vector-ref ,(clause-vector c) ,place) place))

;; Both ways to put the loops of CS around INNER give the bindings that stand
;; before them all, too.  A later clause of nested loops sees the variables of
;; the earlier ones, and the accumulator: its bindings are inside.
(define (one-in-another cs inner)
  (match cs
    ['() (values '() inner)]
    [(cons (and c (clause x _ lo hi before)) more)
     (define k (gensym 'k))
     (define-values (before-more loops) (one-in-another more inner))
     (values before
	     `(do ((,k ,lo (+ ,k 1))) ((>= ,k ,hi))
		(let ((,x ,(value-at c k)))
		  ,(if (null? before-more) loops `(let ,before-more ,loops)))))]))
;; one counter T, each clause's own being LO + T: the header of a C++ for
;; has room for one declaration
(define (side-by-side cs inner)
  (define t (gensym 't))
  (define (place c) (if (eqv? 0 (clause-lo c)) t `(+ ,(clause-lo c) ,t)))
  (values (append-map clause-before cs)
	  `(do ((,t 0 (+ ,t 1)))
	       ((or ,@(for/list ([c cs]) `(>= ,(place c) ,(clause-hi c)))))
	     (let ,(for/list ([c cs]) (list (clause-var c) (value-at c (place c))))
	       ,inner))))

;;;; ---------------- with-arrays: its forms ----------------

(define-macro with-arrays
  [`(,(list (list (? symbol? names) (list extents ..1)) ...) ,body ...)
   (parameterize ([declared (map list names extents)])
     `(begin ,@(map walk body)))])

;; The names that it reads itself, before any macro is opened: its forms, and
;; those that mean something in an expression over arrays.
;;[ja] with-arrays が、ほかのマクロより先に自分で読む名前。
(define read-by-with-arrays
  '(with-arrays array-ref array-set! array-inc! array-dec! array-mul! array-div!
    row-set! row-inc! row-dec! row-mul! row-div! col-set! col-inc! col-dec! col-mul! col-div!
    array-gather! array-permute! array-sum array-dot array-reduce
    row col slice sub box scale matmul transpose contract))

;; F with what the forms of the layer in it stand for, one clause for each of
;; them.  (? dims a) is a declared name.
;;[ja] 層の形式を、それが表す式に置き換える。形式ごとに 1 節。(? dims a) は宣言された名前。
(define (walk f)
  (match f
    [(not (? pair?)) f]
    [`(quote ,_) f]
    ;; A scope inside this one sees these declarations, too, its own first;
    ;; it is opened after this one.  The tables of the derivation have such
    ;; a scope, and its statements are about the function's arrays as well.
    [`(with-arrays ,(? list? own) ,body ...) `(with-arrays ,(append own (declared)) ,@body)]

    ;; an element
    [`(array-ref ,(? dims a) ,ixs ...) (element a (map walk ixs))]
    [`(array-set! ,(? dims s) ,ixs ... (array-sum (box ,(? dims v) ,at ...)))
     (prefix-fold s (map walk ixs) '+ 0.0 v (map walk at))]
    [`(array-set! ,(? dims s) ,ixs ... (array-reduce ,(? symbol? op) ,id (box ,(? dims v) ,at ...)))
     (prefix-fold s (map walk ixs) op id v (map walk at))]
    [`(,(? update? set) ,(? dims a) ,ixs ..1 ,v)
     (define (the-put . ixs) (put set a (map walk ixs) (walk v)))
     (if (operator set) (numbers-first #f ixs the-put) (apply the-put ixs))]	; the place is named twice

    ;; a whole array; a row or a column of one, or a fiber
    [`(,(? update? set) ,(? symbol? y) ,e) (or (update set y e) (map walk f))]
    [`(,(and set (or 'row-set! 'row-inc! 'row-dec! 'row-mul! 'row-div!)) ,(? dims a) ,js ..1 ,e) (update set `(row ,a ,@js) e 'k)]
    [`(,(and set (or 'col-set! 'col-inc! 'col-dec! 'col-mul! 'col-div!)) ,(? dims a) ,js ..1 ,e) (update set `(col ,a ,@js) e 'k)]
    [`(array-gather! ,(? dims to) ,(? dims from) ,(? dims idx)) (gather to from idx)]
    [`(array-permute! ,(? dims a) ,(? dims idx)) (gather a a idx)]

    ;; a number from an array
    [`(array-sum ,e) (sum-of e)]
    [`(array-dot ,u ,v) (sum-of `(* ,u ,v))]
    [`(array-reduce ,(? symbol? op) ,id ,e) (reduce 'red op (walk id) e)]

    [_ (map walk f)]))

;; The operator of an updating form, #f: none, it puts the value there as it
;; is.  The element comes first and the update second, (op y_i e), as the
;; flat kernels write it and the derivation reads it.
(define (operator set)
  (case set
    [(array-inc! row-inc! col-inc!) '+]
    [(array-dec! row-dec! col-dec!) '-]
    [(array-mul! row-mul! col-mul!) '*]
    [(array-div! row-div! col-div!) '/]
    [else #f]))
(define (update? x) (and (memq x '(array-set! array-inc! array-dec! array-mul! array-div!)) #t))
(define (scaling? set) (and (memq set '(array-mul! array-div!)) #t))

;;;; ---------------- arrays and expressions over them ----------------
;;;;
;;;; An array is a declared name, or a view of one, a vector: (row a j ..),
;;;; which has all axes but the last fixed, (col a j ..), all but the first,
;;;; and a slice of a vector, (slice u lo hi [step]).  An expression over
;;;; arrays of one shape is one of them, (scale c e), or a + - * with such an
;;;; expression in it: it stands for an array, too, and everything else in it
;;;; is a number, the same for all elements.  Nothing of this is there when
;;;; the program runs: an element of a view is an element of the array, at one
;;;; affine subscript.
;;[ja] 配列 = 宣言された名前か、その view(row、col、slice。1 次元)。同じ形の配列の式
;;[ja] (それ自身、scale、+ - *)も配列とみなし、中のほかの部分は全要素に共通の数。
;;[ja] view の要素は元の配列の要素で、添字は 1 つの affine 式になる。

(define declared (make-parameter '()))	; ((a (d0 d1 ..)) ..), those of the inner scopes first
(define (dims a) (match (assq a (declared)) [(list* _ ds _) ds] [_ #f]))	; #f: not declared

(define (array? e)
  (match e
    [(? symbol?) (and (dims e) #t)]
    [`(,(or 'row 'col) ,(? dims) ,_ ...) #t]
    [(or `(slice ,u ,_ ,_) `(slice ,u ,_ ,_ ,_)) (or (symbol? u) (array? u))]
    [_ #f]))

;; the extents of an array
(define (shape a)
  (match a
    [(? symbol?) (dims a)]
    [`(row ,m ,_ ...) (list (last (dims m)))]
    [`(col ,m ,_ ...) (list (first (dims m)))]
    [`(slice ,_ ,lo ,hi) (list `(- ,(walk hi) ,(walk lo)))]
    [`(slice ,u ,lo ,hi 1) (shape `(slice ,u ,lo ,hi))]
    [`(slice ,_ ,lo ,hi ,step)
     (list `(quotient (+ (- ,(walk hi) ,(walk lo)) (- ,(walk step) 1)) ,(walk step)))]))
(define (size a) (match (shape a) [(list n) n] [ds `(* ,@ds)]))

;; Where the element of A at the indices IXS is: the vector, and the place in
;; it.  One index of an array of more axes counts its elements row by row.
(define (place a ixs)
  (match a
    [(? symbol?) (values a (subscript a ixs))]
    [`(row ,m ,js ...) (place m (append (map walk js) ixs))]
    [`(col ,m ,js ...) (place m (append ixs (map walk js)))]
    [(or `(slice ,u ,lo ,_) `(slice ,u ,lo ,_ 1)) (place u `((+ ,(walk lo) ,@ixs)))]
    [`(slice ,u ,lo ,_ ,step) (place u `((+ ,(walk lo) (* ,@ixs ,(walk step)))))]))

;; row-major: for the extents (d0 d1 d2), i j k is at (i*d1 + j)*d2 + k; of a
;; (p p) array (+ (* i p) j), as a flat kernel has it
(define (subscript a ixs)
  (define ds (dims a))
  (cond [(null? (rest ixs)) (first ixs)]
	[(= (length ixs) (length ds))
	 (for/fold ([at (first ixs)]) ([d (rest ds)] [i (rest ixs)]) `(+ (* ,at ,d) ,i))]
	[else (error (format "~a has ~a axes, not ~a" a (length ds) (length ixs)))]))

(define (put set a ixs v)
  (define-values (vec i) (place a ixs))
  (define op (operator set))
  `(vector-set! ,vec ,i ,(if op `(,op (vector-ref ,vec ,i) ,v) v)))

;; the arrays that the expression E is over
(define (arrays-in e)
  (match e
    [(? array?) (list e)]
    [`(scale ,c ,x)
     (unless (null? (arrays-in c)) (error "scale: wants a scalar then a vector" e))
     (arrays-in x)]
    [`(,(or '+ '- '* '/) ,parts ...) (append-map arrays-in parts)]
    [_ '()]))
(define (rank e)			; #f: a number
  (match (remove-duplicates (map length (map shape (arrays-in e))))
    ['() #f]
    [(list r) r]
    [_ (error "arrays of different ranks in one expression" e)]))
(define ((of-rank r) e) (eqv? r (rank e)))

;; Its element at IXS.  (scale c e) has the element first, (* e_i c), the order
;; that the flat kernels write and the derivation reads.
(define (element e ixs)
  (match e
    [(? array?) (let-values ([(vec i) (place e ixs)]) `(vector-ref ,vec ,i))]
    [(? (of-rank #f)) (walk e)]
    [`(scale ,c ,x) `(* ,(element x ixs) ,(walk c))]
    [`(,op ,parts ...) `(,op ,@(for/list ([x parts]) (element x ixs)))]))

;;;; ---------------- what the forms stand for ----------------

;; The form that LOOPS makes of the expressions ES, in which each number is one
;; for all elements: if it is more than arithmetic, or reads the array TARGET,
;; which the loops write, it is evaluated once, before them.
(define (numbers-first target es loops)
  (define-values (name bindings) (names-for-values))
  (define (stays? e)
    (match e
      [(? symbol?) (not (eq? e target))]
      [`(,(or '+ '- '* '/ 'array-ref 'vector-ref) ,parts ...) (andmap stays? parts)]
      [_ (not (pair? e))]))
  (define (number e) (if (stays? e) e (name 'c (walk e))))
  (define (settled e)
    (match e
      [(? symbol?) e]
      [`(,(and view (or 'row 'col 'sub)) ,a ,numbers ...) `(,view ,a ,@(map number numbers))]
      [`(slice ,u ,numbers ...) `(slice ,(settled u) ,@(map number numbers))]
      [`(scale ,c ,x) `(scale ,(number c) ,(settled x))]
      [`(,(and op (or '+ '- '* 'matmul 'transpose)) ,parts ...) `(,op ,@(map settled parts))]
      [`(/ ,parts ...) #:when (pair? (arrays-in e)) `(/ ,@(map settled parts))]
      [`(contract ,ks ,is (,as ,lss ...) ...) `(contract ,ks ,is ,@(for/list ([a as] [ls lss]) (cons (settled a) ls)))]
      [_ (number e)]))
  (define form (apply loops (map settled es)))
  (if (null? (bindings)) form `(let ,(bindings) ,form)))

;; Y, an array or a vector that is not declared, is given E.  #f: neither is an
;; array of this scope.
(define (update set y e [stem 'i])
  (match e
    [`(,(or 'matmul 'contract) . ,_) #:when (dims y) (update-by-product set y e)]
    [_ (update-all set y e stem)]))

;; each element of Y is given that of E, or is changed by the number E
(define (update-all set y e stem)
  (define sized				; the one that says how many
    (match* ((rank y) (rank e))
      [((or 1 #f) 1) (lambda (y e) (first (arrays-in e)))]
      [(#f _) #f]
      [(r r) (lambda (y e) y)]
      [(_ #f) #:when (and (operator set) (number-like? e)) (lambda (y e) y)]
      [(_ _) (error (format "~a: ~a is not given an array of its shape" set y) e)]))
  (and sized
       (numbers-first (root y) (list y e)
	 (lambda (y e)
	   (define n (size (sized y e)))
	   (define i (gensym stem))
	   (if (andmap (in-step? y) (arrays-in e))
	       (loop i 0 n (put set y (list i) (element e (list i))))
	       (by-way-of-an-array set y e (list n) stem))))))

;; Y is given its elements one after the other: is that of A, an array on the
;; right, still the one that was there before?  Two rows of one matrix are
;; one row or have no element in common, and so are two columns.
(define ((in-step? y) a)
  (match* (y a)
    [(same same) #t]
    [(`(,(and view (or 'row 'col)) ,m ,_ ...) `(,view ,m ,_ ...)) #t]
    [(_ _) (not (eq? (root y) (root a)))]))
(define (root a) (if (symbol? a) a (root (second a))))
;; it is not, or is of no use: all of E is made first, in an array of the extents DS
(define (by-way-of-an-array set y e ds stem) (with-made 'rhs e ds stem (lambda (rhs) (update-all set y rhs stem))))
;; an array of the extents DS, which has E in it, around what (IN its name) is
(define (with-made name e ds stem in)
  (define made (gensym name))
  (define extents (for/list ([n ds]) (if (below-zero? n) `(max 0 ,n) n)))
  (parameterize ([declared (cons (list made extents) (declared))])
    `(let ((,made (make-vector ,(size made) 0.0)))
       ,(update 'array-set! made e stem)
       ,(in made))))
;; may E be a number?  It is not if it is one of the forms that stand for an
;; array, of a name that is not declared
(define (number-like? e)
  (not (and (pair? e) (memq (car e) '(matmul contract transpose row col slice scale box sub)))))

(define (gather to from idx)		; to[i] = from[idx[i]]: no round depends on another
  (define n (first (dims to)))
  (define i (gensym 'gi))
  (define (rounds to from) (loop i 0 n `(vector-set! ,to ,i (vector-ref ,from (vector-ref ,idx ,i)))))
  (cond [(eq? to from)			; but one reads what another writes
	 (define-values (made j) (fresh 'perm 'gj))
	 `(let ((,made (make-vector ,n 0.0)))
	    ,(rounds made from)
	    ,(loop j 0 n `(vector-set! ,to ,j (vector-ref ,made ,j))))]
	[else (rounds to from)]))

;; The fold of E, an expression over arrays or a (sub a lo hi ..), under OP, an
;; operator written into the loop.  A sub has a loop for each axis, however
;; many: integral-image.scm answers the same question from a table.
(define (reduce stem op id e)
  (define (over i n [acc 'r])
    (lambda (x) (let ([r (gensym acc)]) (fold stem i n r id `(,op ,r ,x)))))
  (define (folds e)
    (match e
      [`(sub ,(? dims a) ,bounds ...)
       #:when (= (length bounds) (* 2 (length (dims a))))
       (define axes (for/list ([b (in-slice 2 bounds)]) (cons (gensym 'i) (map walk b))))
       (for/foldr ([inner (element a (for/list ([x axes]) `(+ ,(second x) ,(first x))))]) ([x axes])
	 (match-define (list i lo hi) x)
	 ((over i `(- ,hi ,lo) 'acc) inner))]
      [(? (of-rank #f)) (error "neither an array expression nor a sub" e)]
      [_ (define i (gensym 'i))
	 ((over i (size (first (arrays-in e)))) (element e (list i)))]))
  (numbers-first #f (list e) folds))
(define (sum-of e) (reduce 'sum '+ 0.0 e))

;; (array-set! s i j (array-sum (box v i j))) in the loops of i and j: s[i,j] is
;; the fold of v over [0,i]x[0,j].  This is the plain nest on purpose: what it
;; means needs no flag, and -I finds this shape (one loop for each axis, up to
;; (+ i 1), around (set! acc (op acc v[..]))) and puts a table in its place, as
;; it does for a nest written by hand.
(define (prefix-fold s ixs op id v at)
  (unless (equal? ixs at)
    (error "box: indices must be the enclosing loop variables of both arrays" `(box ,v ,@at)))
  (define acc (gensym 'acc))
  (define js (map (lambda (i) (gensym 'a)) ixs))
  `(let ((,acc ,id))
     ,(for/foldr ([inner `(set! ,acc (,op ,acc ,(element v js)))]) ([j js] [i ixs])
	(loop j 0 `(+ ,i 1) inner))
     ,(put 'array-set! s ixs acc)))

;;;; ---------------- products ----------------
;;;;
;;;; --blas has taken the forms it knows before they come here
;;;; (rewrite-blas.scm).

(define (update-by-product set y e)
  (numbers-first y (list e)
    (lambda (e)
      (match e
	;; the whole product is made first where Y is scaled by it, or read for it
	[(or `(matmul ,as ...) `(contract ,_ ,_ (,as ,_ ...) ...))	; (a label may have Y's name)
	 #:when (or (scaling? set) (memq y (flatten as)))
	 (by-way-of-an-array set y e (dims y) 'i)]
	[`(contract ,ks ,is ,(and operands `(,_ ,_ ...)) ...) (contraction set y ks is operands)]
	[`(matmul ,a ,b) (product set y a b)]
	[_ (error "a product is (matmul a b) or (contract (k ..) (i ..) (a la ..) (b lb ..))" e)]))))

;; Y, of N rows, is symmetric: the upper triangle is given E, its cell at I J,
;; and each cell of it goes to its mirror, too -- half the work, the same digits.
(define (symmetric y i j n e)
  (loop i 0 n
	(loop j i n
	      (put 'array-set! y (list i j) e)
	      (put 'array-set! y (list j i) (element y (list i j))))))

;; numpy's einsum: a loop for each label of Y, in Y's order, around the sum over
;; the labels KS, which Y does not have, of the product of the OPERANDS, each (E LABEL ..).
;; A weight, which is one of more than two, is asked for again and again: it is made
;; once where it is an expression.
;;[ja] 添字ごとのループで、OPERANDS の積を KS の添字について足す(numpy の einsum)。3 つ以上の積の中の式(重み)は、
;;[ja] 同じ要素が何度も要るので、先に 1 度だけ計算して配列にしておく。
(define (contraction set y ks is operands)
  (define (labelled o)
    (unless (eqv? (rank (first o)) (length (rest o))) (error "contract: operand shape" (first o)))
    (map cons (rest o) (shape (first (arrays-in (first o))))))
  (define extents (append-map labelled operands))
  (define weight (and (> (length operands) 2) (findf (lambda (o) (not (symbol? (first o)))) operands)))
  (define variables (append (for/list ([l is]) (cons l (gensym 'y))) (for/list ([l ks]) (cons l (gensym 'k)))))
  (define (look-up l table) (match (assq l table) [(cons _ x) x] [_ (error "contract: label not bound" l)]))
  (define (extent l) (look-up l extents))
  (define (var l) (look-up l variables))
  (define (sum)
    (define elements (for/list ([o operands]) (element (first o) (map var (rest o)))))
    (for/foldr ([inner (if (= (length elements) 1) (first elements) `(* ,@elements))]) ([k ks])
      (sum-over (var k) (extent k) inner)))
  (match is
    [_ #:when weight
       (with-made 'made (first weight) (map cdr (labelled weight)) 'i
	 (lambda (made) (contraction set y ks is (for/list ([o operands]) (if (eq? o weight) (cons made (rest o)) o)))))]
    [(list i j) #:when (and (eq? set 'array-set!) (mirrored? i j operands)) (symmetric y (var i) (var j) (extent i) (sum))]
    [_ (for/foldr ([inner (put set y (map var is) (sum))]) ([i is])
	 (loop (var i) 0 (extent i) inner))]))
;; Is the product of the OPERANDS, names of arrays, the same one where the labels I and J change places?
(define (mirrored? i j operands)
  (define (turned o) (for/list ([l o]) (cond [(eq? l i) j] [(eq? l j) i] [else l])))
  (and (andmap (lambda (o) (symbol? (first o))) operands)
       (null? (for/fold ([left operands]) ([o operands]) (remove (cons (first o) (turned (rest o))) left)))))

;; (matmul a b), A and B declared matrices, with the loops in the order that suits
;; rows, which are contiguous
(define (product set y a b)
  (define matrix? (of-rank 2))
  (define (name? m) (and (symbol? m) (matrix? m)))
  (define (rows m) (first (shape (first (arrays-in m)))))
  (define (columns m) (second (shape (first (arrays-in m)))))
  (define-values (k1 k2 i) (fresh 'k 'k 'i))
  (define set? (eq? set 'array-set!))
  (define (dot u v) (sum-of `(* ,u ,v)))
  ;; Y is made of rows added up: it is zero first, unless it is added to
  (define (adding-up zero adding) (if set? `(begin ,zero ,adding) adding))
  (define add (if (eq? set 'array-dec!) 'array-dec! 'array-inc!))
  (match* (a b)
    ;; a b': a row of a and one of b for each cell; a a' is symmetric
    [((? name?) `(transpose ,(? name? b)))
     (define cell (dot `(row ,a ,k1) `(row ,b ,k2)))
     (if (and set? (eq? a b))
	 (symmetric y k1 k2 (rows a) cell)
	 (loop k1 0 (rows a) (loop k2 0 (rows b) (put set y (list k1 k2) cell))))]
    ;; a b, b an expression: its columns are not contiguous, so the cell is a
    ;; fold over subscripts
    [((? name?) (? matrix?))
     (loop k1 0 (rows a)
	   (loop k2 0 (columns b)
		 (put set y (list k1 k2)
		      (sum-over i (columns a) `(* ,(element a (list k1 i)) ,(element b (list i k2)))))))]
    ;; a v
    [((? name?) (? (of-rank 1)))
     (loop k1 0 (rows a) (put set y (list k1) (dot `(row ,a ,k1) b)))]
    ;; a' a, the products of the columns of a design stored row by row
    [(`(transpose ,(? name? a)) (? name?))
     #:when (and set? (eq? a b))
     (symmetric y k1 k2 (columns a) (dot `(col ,a ,k1) `(col ,a ,k2)))]
    ;; a' v: v[j] times the row j of a, row by row -- as the restoration of a
    ;; residual is written
    [(`(transpose ,(? name? a)) (? (of-rank 1)))
     (adding-up (loop i 0 (columns a) (put 'array-set! y (list i) 0.0))
		(loop k1 0 (rows a) (update-all add y `(scale ,(element b (list k1)) (row ,a ,k1)) 'i)))]
    ;; a' b, a an expression: a[j,k] times the row j of b, added to the row k of y
    ;; -- the same for a residual that is a matrix
    [(`(transpose ,(? matrix? a)) (? name?))
     (define j (gensym 'i))
     (adding-up (loop i 0 (columns a) (loop j 0 (columns b) (put 'array-set! y (list i j) 0.0)))
		(loop k1 0 (rows b)
		      (loop k2 0 (columns a)
			    (update-all add `(row ,y ,k2) `(scale ,(element a (list k1 k2)) (row ,b ,k1)) 'k))))]
    [(_ _) (error "matmul: operand shapes not supported" `(matmul ,a ,b))]))

(module+ test
  (require rackunit)
  (define (opened use) ((hash-ref layer-macros (car use)) use))

  ;; what a form is written as, the made names numbered: U and V are vectors of
  ;; n, W is one of p, X is an (n p) matrix, S an (n n) one
  (define (written form) (second (numbered (opened `(with-arrays ((u (n)) (v (n)) (w (p)) (x (n p)) (s (n n))) ,form)))))
  (define (numbered e)
    (define names (make-hasheq))
    (define counts (make-hash))
    (define (name-of s)
      (define stem (regexp-replace #px"[0-9]+$" (symbol->string s) ""))
      (hash-update! counts stem add1 0)
      (string->symbol (format "~a~a" stem (hash-ref counts stem))))
    (let walk ([e e])
      (cond [(pair? e) (let ([a (walk (car e))]) (cons a (walk (cdr e))))]
	    [(and (symbol? e) (not (symbol-interned? e))) (hash-ref! names e (lambda () (name-of e)))]
	    [else e])))
  (define-syntax-rule (check-written [form e] ...) (begin (check-equal? (written 'form) 'e) ...))
  (check-written
   [(array-ref x i j) (vector-ref x (+ (* i p) j))]
   [(array-set! x i j 0.0) (vector-set! x (+ (* i p) j) 0.0)]
   [(array-dec! x i j d) (vector-set! x (+ (* i p) j) (- (vector-ref x (+ (* i p) j)) d))]
   [(array-dec! u (scale (- b c) (col x j)))
    (do ((i1 0 (+ i1 1))) ((= i1 n))
      (vector-set! u i1 (- (vector-ref u i1) (* (vector-ref x (+ (* i1 p) j)) (- b c)))))]
   [(array-sum (* (col x j) u))
    (let sum1 ((i1 0) (r1 0.0))
      (if (= i1 n) r1 (sum1 (+ i1 1) (+ r1 (* (vector-ref x (+ (* i1 p) j)) (vector-ref u i1))))))]
   [(array-sum (slice u i (+ i n)))
    (let sum1 ((i1 0) (r1 0.0)) (if (= i1 (- (+ i n) i)) r1 (sum1 (+ i1 1) (+ r1 (vector-ref u (+ i i1))))))]
   ;; a slice may end before it begins, and has nothing in it then; so may one of
   ;; K elements, K being no extent
   [(array-sum (slice u i (+ i k)))
    (let sum1 ((i1 0) (r1 0.0)) (if (>= i1 (- (+ i k) i)) r1 (sum1 (+ i1 1) (+ r1 (vector-ref u (+ i i1))))))]
   [(array-sum (slice u 0 3)) (let sum1 ((i1 0) (r1 0.0)) (if (= i1 (- 3 0)) r1 (sum1 (+ i1 1) (+ r1 (vector-ref u (+ 0 i1))))))]
   [(array-sum (slice u 1 n 2))
    (let sum1 ((i1 0) (r1 0.0))
      (if (>= i1 (quotient (+ (- n 1) (- 2 1)) 2)) r1 (sum1 (+ i1 1) (+ r1 (vector-ref u (+ 1 (* i1 2)))))))]
   [(row-inc! x i (slice x j p))
    (let ((rhs1 (make-vector (max 0 (- p j)) 0.0)))
      (do ((k1 0 (+ k1 1))) ((>= k1 (- p j))) (vector-set! rhs1 k1 (vector-ref x (+ j k1))))
      (do ((k2 0 (+ k2 1))) ((= k2 (max 0 (- p j))))
	(vector-set! x (+ (* i p) k2) (+ (vector-ref x (+ (* i p) k2)) (vector-ref rhs1 k2)))))]
   [(array-sum (sub x 0 n i j))
    (let sum1 ((i1 0) (acc1 0.0))
      (if (= i1 (- n 0)) acc1
	  (sum1 (+ i1 1)
		(+ acc1 (let sum2 ((i2 0) (acc2 0.0))
			  (if (>= i2 (- j i)) acc2 (sum2 (+ i2 1) (+ acc2 (vector-ref x (+ (* (+ 0 i1) p) (+ i i2)))))))))))]
   ;; more than arithmetic is evaluated once, and so is what reads the array that
   ;; is written; the place of a cell is named twice
   [(array-dec! u (scale (g c) v))
    (let ((c1 (g c)))
      (do ((i1 0 (+ i1 1))) ((= i1 n))
	(vector-set! u i1 (- (vector-ref u i1) (* (vector-ref v i1) c1)))))]
   [(array-mul! u (vector-ref u 0))
    (let ((c1 (vector-ref u 0)))
      (do ((i1 0 (+ i1 1))) ((= i1 n)) (vector-set! u i1 (* (vector-ref u i1) c1))))]
   [(array-inc! u (g c) 1.0) (let ((c1 (g c))) (vector-set! u c1 (+ (vector-ref u c1) 1.0)))]
   ;; one element reads what another has written: all of the right side first
   [(row-inc! x i (slice x 0 p))
    (let ((rhs1 (make-vector (- p 0) 0.0)))
      (do ((k1 0 (+ k1 1))) ((= k1 (- p 0))) (vector-set! rhs1 k1 (vector-ref x (+ 0 k1))))
      (do ((k2 0 (+ k2 1))) ((= k2 (- p 0)))
	(vector-set! x (+ (* i p) k2) (+ (vector-ref x (+ (* i p) k2)) (vector-ref rhs1 k2)))))]
   ;; the quotient of two vectors; that of two numbers is one number
   [(array-set! u (/ v u)) (do ((i1 0 (+ i1 1))) ((= i1 n)) (vector-set! u i1 (/ (vector-ref v i1) (vector-ref u i1))))]
   [(array-div! u (/ (g c) 2.0)) (let ((c1 (/ (g c) 2.0))) (do ((i1 0 (+ i1 1))) ((= i1 n)) (vector-set! u i1 (/ (vector-ref u i1) c1))))]
   ;; a weight that is an expression is made once, and the product is symmetric
   [(array-set! s (contract (k) (i j) (x i k) ((/ 1.0 w) k) (x j k)))
    (let ((made1 (make-vector p 0.0)))
      (do ((i1 0 (+ i1 1))) ((= i1 p)) (vector-set! made1 i1 (/ 1.0 (vector-ref w i1))))
      (do ((y1 0 (+ y1 1))) ((= y1 n))
	(do ((y2 y1 (+ y2 1))) ((= y2 n))
	  (vector-set! s (+ (* y1 n) y2)
		       (let fold1 ((k1 0) (sum1 0.0))
			 (if (= k1 p) sum1
			     (fold1 (+ k1 1) (+ sum1 (* (vector-ref x (+ (* y1 p) k1)) (vector-ref made1 k1) (vector-ref x (+ (* y2 p) k1))))))))
	  (vector-set! s (+ (* y2 n) y1) (vector-ref s (+ (* y1 n) y2))))))]
   ;; a label is no array, though it is spelled like one
   [(array-inc! u (contract (u) (i) (x i u) (w u)))
    (do ((y1 0 (+ y1 1))) ((= y1 n))
      (vector-set! u y1 (+ (vector-ref u y1)
			   (let fold1 ((k1 0) (sum1 0.0))
			     (if (= k1 p) sum1 (fold1 (+ k1 1) (+ sum1 (* (vector-ref x (+ (* y1 p) k1)) (vector-ref w k1)))))))))]
   ;; Y and Z are no arrays of this scope: a vector may be given one all the same
   [(array-set! y (scale 2.0 z)) (array-set! y (scale 2.0 z))]
   [(array-set! y (scale 2.0 u))
    (do ((i1 0 (+ i1 1))) ((= i1 n)) (vector-set! y i1 (* (vector-ref u i1) 2.0)))])

  ;; a loop goes on to the end that is written, outside of it
  (check-equal? (opened '(range-for (k 1 (- j i)) (f k))) '(do ((k 1 (+ k 1))) ((= k (- j i))) (f k)))
  (for ([(form loop) (in-parallel
		      '((range-for (i i) (f i)) (range-for (i i (- n i)) (f i)) (range-sum (i i) (f i)) (range-fold ((s 1.0) (k s)) (+ s k)))
		      '((let ((bound1 i)) (do ((i 0 (+ i 1))) ((= i bound1)) (f i)))
			(let ((bound1 (- n i))) (do ((i i (+ i 1))) ((= i bound1)) (f i)))
			(let ((bound1 i)) (let fold1 ((i 0) (sum1 0.0)) (if (= i bound1) sum1 (fold1 (+ i 1) (+ sum1 (f i))))))
			(let ((bound1 s)) (let fold1 ((k 0) (s 1.0)) (if (= k bound1) s (fold1 (+ k 1) (+ s k)))))))])
    (check-equal? (numbered (opened form)) loop))

  ;; What a form computes, beside a reading of it that knows no loops: an
  ;; array is a function of its indices, and the right side is all there
  ;; before anything is given to the left one.
  ;;[ja] 形式の意味。ループを知らない素朴な読み方(配列は添字の関数)と、展開を走らせた値を比べる。
  ;;[ja] test-oracle.rkt は展開を翻訳器と共有しているので、展開の誤りはここでしか見つからない。
  (struct table (dims at))
  (define (indices ds) (if (null? ds) '(()) (for*/list ([i (first ds)] [more (indices (rest ds))]) (cons i more))))
  (define (fill dims at)
    (define cells (for/hash ([ix (indices dims)]) (values ix (at ix))))
    (table dims (lambda (ix) (hash-ref cells ix))))
  (define operators (hasheq '+ + '- - '* * '/ / 'max max 'min min))
  (define extents (hasheq 'n 4 'p 3 'a 3 'b 2 'c 5))
  (define arrays
    '((u (n)) (v (n)) (w (p)) (x (n p)) (y (n p)) (z (p n)) (s (n n)) (g (p p)) (t (a b c)) (r (a b c)) (which (n))))
  (define (number-of e) (if (symbol? e) (hash-ref extents e) e))
  (define (dims-of a) (map number-of (second (assq a arrays))))

  (define (data)			; name -> the vector that is the array
    (for/hasheq ([a arrays] [k (in-naturals 2)])
      (define size (apply * (dims-of (first a))))
      (values (first a)
	      (if (eq? (first a) 'which)
		  (vector 2 0 3 1)
		  (build-vector size (lambda (i) (- (modulo (* k (+ i 3)) 7) 2.5)))))))

  (define (meaning e store env)		; a number or a table
    (define (m e) (meaning e store env))
    (define (each f . xs)		; F of numbers and tables of one shape, element by element
      (match (filter table? xs)
	['() (apply f xs)]
	[(cons (table ds _) _) (fill ds (lambda (ix) (apply f (for/list ([x xs]) (if (table? x) ((table-at x) ix) x)))))]))
    (define (summed ds f) (for/fold ([sum 0.0]) ([ix (indices ds)]) (+ sum (f ix))))
    (match e
      [(? number?) e]
      [(? symbol? a)
       #:when (hash-has-key? store a)
       (define ds (dims-of a))
       (fill ds (lambda (ix) (vector-ref (hash-ref store a) (for/fold ([at 0]) ([d ds] [i ix]) (+ (* at d) i)))))]
      [(? symbol?) (hash-ref env e (lambda () (hash-ref extents e)))]
      [`(,(or 'array-ref 'vector-ref) ,a ,ixs ...) ((table-at (m a)) (map m ixs))]
      [`(row ,a ,js ...) (match-define (table ds at) (m a)) (fill (list (last ds)) (lambda (ix) (at (append (map m js) ix))))]
      [`(col ,a ,js ...) (match-define (table ds at) (m a)) (fill (list (first ds)) (lambda (ix) (at (append ix (map m js)))))]
      [`(slice ,u ,lo ,hi ,step ...)
       (define places (range (m lo) (m hi) (if (null? step) 1 (m (first step)))))
       (fill (list (length places)) (lambda (ix) ((table-at (m u)) (list (list-ref places (first ix))))))]
      [`(scale ,c ,x) (each * (m c) (m x))]
      [`(transpose ,a) (match-define (table ds at) (m a)) (fill (reverse ds) (lambda (ix) (at (reverse ix))))]
      [`(matmul ,a ,b)
       (match-define (list (table (list rows inner) a-at) (table (list inner columns ...) b-at)) (list (m a) (m b)))
       (fill (cons rows columns)
	     (lambda (ix) (summed (list inner) (lambda (k) (* (a-at (cons (first ix) k)) (b-at (append k (rest ix))))))))]
      [`(contract ,ks ,is (,es ,lss ...) ...)
       (define tables (map m es))
       (define (extent l) (cdr (assq l (append* (for/list ([ls lss] [t tables]) (map cons ls (table-dims t)))))))
       (fill (map extent is)
	     (lambda (ix)
	       (summed (map extent ks)
		       (lambda (kx)
			 (define (at ls) (for/list ([l ls]) (cdr (assq l (map cons (append is ks) (append ix kx))))))
			 (for/product ([t tables] [ls lss]) ((table-at t) (at ls)))))))]
      [`(array-sum ,e) (m `(array-reduce + 0.0 ,e))]
      [`(array-dot ,u ,v) (m `(array-sum (* ,u ,v)))]
      [`(array-reduce ,op ,id ,e)
       (define elements
	 (match e
	   [`(sub ,a ,bounds ...)
	    (for/list ([ix (apply cartesian-product (for/list ([b (in-slice 2 bounds)]) (apply range (map m b))))]) ((table-at (m a)) ix))]
	   [`(box ,a ,is ...) (for/list ([ix (indices (map add1 (map m is)))]) ((table-at (m a)) ix))]
	   [_ (match-define (table ds at) (m e)) (map at (indices ds))]))
       (foldl (hash-ref operators op) (m id) elements)]
      [`(,op ,parts ...) (apply each (hash-ref operators op) (map m parts))]))

  (define (run! form store env)
    (define (m e) (meaning e store env))
    (define (give! a ixs op x)		; OP: of the element there and X
      (define at (for/fold ([at 0]) ([d (dims-of a)] [i ixs]) (+ (* at d) i)))
      (define vec (hash-ref store a))
      (vector-set! vec at (op (vector-ref vec at) x)))
    (define (op-of set)
      (match (symbol->string set)
	[(regexp #rx"inc!$") +] [(regexp #rx"dec!$") -] [(regexp #rx"mul!$") *] [(regexp #rx"div!$") /] [_ (lambda (old new) new)]))
    (match form
      [`(range-for (,i ,n) ,body) (for ([k (m n)]) (run! body store (hash-set env i k)))]
      [`(array-gather! ,to ,from ,idx) (run! `(array-set! ,to (gathered ,from ,idx)) store env)]
      [`(array-permute! ,a ,idx) (run! `(array-set! ,a (gathered ,a ,idx)) store env)]
      [`(array-set! ,to (gathered ,from ,idx))
       (define new (for/list ([i (hash-ref store idx)]) (vector-ref (hash-ref store from) i)))
       (for ([x new] [i (in-naturals)]) (give! to (list i) (op-of 'array-set!) x))]
      [`(,(and set (app symbol->string (and name (regexp #rx"^(row|col)-")))) ,a ,js ... ,e)
       (define-values (row? x) (values (regexp-match? #rx"^row" name) (m e)))
       (for ([k ((if row? last first) (dims-of a))])
	 (give! a (if row? (append (map m js) (list k)) (cons k (map m js))) (op-of set) (if (table? x) ((table-at x) (list k)) x)))]
      [`(,set ,a ,e)
       (define x (m e))
       (for ([ix (indices (dims-of a))]) (give! a ix (op-of set) (if (table? x) ((table-at x) ix) x)))]
      [`(,set ,a ,ixs ... ,e) (give! a (map m ixs) (op-of set) (m e))]))

  (define ns (make-base-namespace))
  (parameterize ([current-namespace ns])
    (namespace-require 'mzlib/defmacro)
    (namespace-require '(for-syntax racket/base))
    (for ([name '(range-for range-sum range-fold with-arrays)])
      (eval `(define-macro ,name ,(lambda arguments (opened (cons name arguments)))))))
  (define (check-computed form)
    (define names (map first arrays))
    (define-values (by-loops by-meaning) (values (data) (data)))
    (define f (eval `(lambda (,@names ,@(hash-keys extents)) (with-arrays ,arrays ,form)) ns))
    (apply f (append (map (lambda (a) (hash-ref by-loops a)) names) (hash-values extents)))
    (run! form by-meaning (hasheq))
    (for ([a names])
      (check-true (for/and ([got (hash-ref by-loops a)] [want (hash-ref by-meaning a)]) (< (abs (- got want)) 1e-9))
		  (format "~s, the array ~a" form a))))
  (define updates '(array-set! array-inc! array-dec! array-mul! array-div!))
  (for* ([set updates]
	 [y+e `(;; vectors: views, slices, scalars around them
		(u v) (u (scale 2.0 v)) (w (- (row x 1) (* 0.5 w))) (u (+ (col x (- p 1)) (* v u) 1.0)) (u (slice (row t 1 1) 1 5))
		(u (col s 2)) (w (slice (col s 1) 1 n)) (w (slice (row t 2 0) 0 c 2)) (w (col t 1 (+ 1 2))) (v (scale (array-ref x 1 2) (+ u v)))
		;; arrays of more axes
		(x y) (x (+ x (scale 0.5 y))) (t (- (* t r) 1.0)) (s (- 2.0 s))
		;; the products
		(s (matmul x (transpose y))) (s (matmul x (transpose x))) (g (matmul (transpose x) x)) (x (matmul s y))
		(x (matmul s (- y (scale 2.0 x)))) (g (matmul (transpose x) y)) (u (matmul x w)) (u (matmul x (+ w (row y 1))))
		(w (matmul (transpose x) u)) (w (matmul (transpose x) (- u (col y 2)))) (z (matmul (transpose (+ x y)) s))
		(s (contract (k) (i j) (x i k) (x j k))) (g (contract (k) (i j) (x k i) (x k j))) (s (contract (k) (i j) (x i k) (y j k)))
		(u (contract (k) (i) ((+ x y) i k) (w k))) (t (contract () (i j k) (t i j k) (r i j k)))
		(u (contract (k) (i) (x i k) ((row g 1) k)))
		;; .. of more operands, and of one
		(s (contract (k) (i j) (x i k) (w k) (x j k))) (s (contract (k) (i j) (x i k) ((- (row y 1) 3.0) k) (x j k)))
		(g (contract (k) (i j) (x k i) (u k) (y k j))) (u (contract (k) (i) (x i k) (w k) (y i k))) (u (contract (k) (i) (y i k)))
		(g (contract (k l) (i j) (x k i) (s k l) (x l j))) (s (contract () (i j) (u i) (v j) (s j i)))
		;; quotients
		(u (/ v 2.0)) (u (/ 2.0 (+ v 0.25))) (x (/ (* x y) (- y 0.25))) (w (/ (scale 2.0 (row x 1)) (+ w (scale 0.5 (row y 0)))))
		;; the array that is written on the right, too
		(u (scale (array-ref u 1) v)) (u (+ u (array-sum u))) (x (- y (scale (array-ref x 0 0) x))) (u (* (vector-ref u 2) (col s 0)))
		(s (matmul s (transpose s))) (s (matmul s s)) (x (matmul s x)) (g (matmul (transpose g) g))
		(u (matmul s u)) (g (contract (k) (i j) (g k i) (g j k))) (u (matmul s (scale (vector-ref u 3) v))))])
    (check-computed `(,set ,@y+e)))
  (for ([form '((array-mul! u 2.0) (array-div! x (array-ref w 0)) (array-mul! t (+ 1.0 (array-ref w 1)))
		(array-inc! u 2.0) (array-dec! x (array-ref w 0)) (array-dec! u (* 0.5 (array-sum u))) (array-inc! t (+ 1.0 (array-ref t 0 0 0)))
		(row-dec! x 1 2.0) (row-inc! t 2 1 (array-ref t 2 1 0)) (col-inc! x 1 (array-sum w)) (col-dec! t 1 4 (- (array-ref u 0) 1.0))
		(array-set! x 1 2 5.0) (array-inc! t 1 0 (- c 1) (array-sum u)) (array-div! g 0 0 (array-dot u v))
		(row-inc! x 2 w) (row-dec! x (- n 1) (scale 3.0 (row y 0))) (col-inc! x 1 u) (col-dec! g 0 (+ w 1.0))
		(row-inc! t 2 1 (scale 0.5 (row r 0 1))) (col-dec! t 1 4 (+ w (col r 0 0)))
		(array-gather! u v which) (array-permute! u which) (array-gather! u u which)
		(row-inc! s 1 (col s 2)) (row-dec! s 2 (row s 1)) (col-inc! g 0 (scale (array-ref g 0 0) (row g 2)))
		(row-inc! g 1 (slice (row g 0) 0 3)) (col-dec! s 3 (- (row s 0) (col s 3)))
		(row-set! x 1 w) (col-set! x 2 (scale 2.0 u)) (row-set! t 1 0 (- (row t 1 0) (* 0.5 (row r 2 1)))) (row-set! s 1 (* 2.0 (col s 2)))
		(row-mul! x 1 2.0) (row-div! x 0 (array-ref x 0 1)) (col-mul! x 1 u) (col-div! t 1 4 (+ w 9.0)) (row-mul! t 2 1 (array-sum w))
		(range-for (i n) (range-for (j p) (array-set! y i j (array-sum (box x i j)))))
		(range-for (i p) (range-for (j p) (array-set! g i j (array-reduce max -9.0 (box x i j)))))
		;; a number out of an array
		(array-set! u 0 (array-sum v)) (array-set! u 0 (array-sum (* (row x 1) (scale 2.0 w)))) (array-set! u 0 (array-sum (- x y)))
		(array-set! u 0 (array-sum t)) (array-set! u 0 (array-dot (col x 1) v)) (array-set! u 0 (array-reduce max -9.0 (- u v)))
		(array-set! u 0 (array-reduce * 1.0 (slice v 1 3))) (array-set! u 0 (array-sum (sub v 1 3)))
		(array-set! u 0 (array-sum (sub x 1 n 0 2))) (array-set! u 0 (array-reduce min 9.0 (sub t 0 a 1 2 2 (- c 1)))))])
    (check-computed form))

  ;; what is no form of the layer
  (define-syntax-rule (check-refused reason use ...)
    (begin (check-exn reason (lambda () (opened 'use))) ...))
  (check-refused #rx"range-for is not written this way" (range-for (i 0 n 2) (g i)))
  (check-refused #rx"with-arrays is not written this way" (with-arrays ((a n)) (array-ref a 0)))
  (check-refused #rx"a has 2 axes, not 3" (with-arrays ((a (n p))) (array-ref a i j k)))
  (check-refused #rx"array-set!: a is not given an array of its shape"
		 (with-arrays ((a (n p)) (b (n))) (array-set! a b)) (with-arrays ((a (n)) (b (n p))) (array-set! a b))
		 (with-arrays ((a (n))) (array-set! a 0.0)))
  (check-refused #rx"arrays of different ranks" (with-arrays ((a (n p)) (b (n))) (array-sum (+ a b))))
  (check-refused #rx"scale: wants a scalar then a vector" (with-arrays ((a (n)) (b (n))) (array-sum (scale a b))))
  (check-refused #rx"neither an array expression nor a sub" (with-arrays ((a (n))) (array-sum b)))
  (check-refused #rx"matmul: operand shapes not supported" (with-arrays ((a (n n)) (b (n n))) (array-set! a (matmul (+ a b) b))))
  (check-refused #rx"contract: operand shape" (with-arrays ((a (n n)) (b (n n))) (array-set! a (contract (k) (i j) (a i) (b k j)))))
  (check-refused #rx"contract: label not bound" (with-arrays ((a (n n)) (b (n n))) (array-set! a (contract (k) (i j) (a i l) (b k j)))))
  (check-refused #rx"for: in-range takes no step" (for/fold ((a 0)) ((i (in-range 0 n 2))) i))
  (check-refused #rx"for: in-vector takes no step" (for*/fold ((a 0)) ((x (in-vector v 0 n 2))) x))
  (check-refused #rx"for: a clause is" (for/fold ((a 0)) ((i n)) i))
  (check-refused #rx"for/fold: one accumulator" (for/fold ((a 0) (b 0)) ((i (in-range n))) (values a b))))
