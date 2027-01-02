#lang racket
;;;; --blas: the contractions of the array algebra as BLAS calls; under --derive
;;;; alone, as calls of the translator's own scm2cpp-loops.hpp.
;;;;
;;;; The whole-array product forms of array-macros.scm,
;;;;
;;;;   (array-set! y (contract (k ..) (i ..) (a la ..) (b lb ..) ..))   numpy's einsum
;;;;   (array-set! y (matmul a b))  and the other matmul shapes        its two-index case
;;;;
;;;; (and array-inc!, array-dec! for += and -=) each expand to the
;;;; loop nest that computes them cell by cell; this pass, run on the
;;;; source before that expansion (after --derive, which writes the
;;;; contractions it hoists), replaces each by one call of an operation
;;;; a binding declares:
;;;;
;;;;   (blas-gemm! y a b alpha beta ta tb m n k)   bindings/cblas-binding.scm,
;;;;   (blas-gemv! y a v alpha beta ta m k)        bindings/cublas-binding.scm
;;;;   (blas-syrk! y a alpha beta ta m k)          or bindings/loops-binding.scm,
;;;;   (blas-gemm-weighted! y a w b alpha beta ta tb m n k)   loaded with the flag
;;;;   (blas-syrk-weighted! y a w alpha beta ta m k)          the last of them only
;;;;
;;;; so the type inference, the mutation summaries and the emitter see
;;;; an ordinary declared op (custom-binding.scm) and nothing here
;;;; matches a loop.
;;;;
;;;; A contraction is one gemm when the summed labels sit together at
;;;; the front or the back of each operand's axis list (row-major
;;;; storage makes the other axes one contiguous dimension then):
;;;; the operand whose free labels come first in y's is the left one,
;;;; stored m x k (ta = 0) or k x m (ta = 1), the other the right one,
;;;; stored k x n (tb = 0) or n x k (tb = 1).  The same name on both sides
;;;; with the summed labels in the same place is a syrk (the Gram matrix).
;;;; An operand that has the summed labels and no other is a vector over the
;;;; terms, several are their product: with one matrix it makes a gemv, and
;;;; with two it is the weights of the terms (blas-gemm-weighted!).  Labels that both
;;;; operands and y carry in front, unsummed, are a batch: the slabs
;;;; below them are contiguous, and the gemm runs over them in one
;;;; call (blas-gemm-batched!: a loop of dgemm, or
;;;; cublasDgemmStridedBatched).  Summed labels in the middle of an
;;;; operand, or free labels out of y's order, are left to expand.  A matmul is desugared to the contraction it
;;;; spells and lowered the same way.
;;;;[ja] 和を取る添字だけを持つ被演算子は、項ごとの数の並び(いくつかあればその積)。相手の行列が 1 つなら gemv の
;;;;[ja] ベクトル、2 つなら項の重み(blas-gemm-weighted!)になる。
;;;;
;;;; An operand that is an expression rather than a name is
;;;; materialised first, with the algebra's own whole-array
;;;; assignment:
;;;;   (let ((d (make-vector (* p q) 0.0)))
;;;;     (with-arrays ((d (p q))) (array-set! d D))
;;;;     (blas-gemm! y x d -1.0 1.0 0 0 n q p))
;;;;
;;;; Shapes come from the with-arrays declarations, read lexically:
;;;; a nested with-arrays sees the enclosing one's names.
;;;;
;;;; SCM2CPP_BLAS=cblas (--blas) or cublas (--cublas).  Under cublas
;;;; the matrix operands live on the device: a matrix the scope only
;;;; reads, and that nothing changes out of sight (out-of-sight.scm),
;;;; is uploaded once at scope entry, (let ((dx (dmat-upload x
;;;; rows cols))) ...), one the scope writes (and every materialised
;;;; operand) is copied at the call, (dmat-upload x rows cols) in
;;;; operand position; vectors stay on the host.
;;;;
;;;; A library adds up in an order of its own, and the last digits are its own.
;;;; The functions of scm2cpp-loops.hpp give those of the nest, as long as the
;;;; nest multiplies and adds as they do: only such a product becomes one of
;;;; them (as-the-nest?, in lower-contract), and the others stay loops.
;;;;[ja] ライブラリは足す順序が自由なので、末尾の桁は元のループと違うことがある。scm2cpp-loops.hpp の関数は元の
;;;;[ja] ループと同じ数を出すが、それは掛ける順と足す順が同じ積に限る。そうでない積はループのまま残す。

(require racket/runtime-path
         (only-in "macro-expand.scm" macro-names)
         (only-in "out-of-sight.scm" binders in-function changed-out-of-sight?))

(provide blas-mode products-as-loops? blas-binding-path lower-blas-forms lower-library-calls product-ops)

;; what a product may become; the bindings declare them, and --cuda runs them on the device
(define product-ops '(blas-gemm! blas-gemv! blas-syrk! blas-gemm-weighted! blas-gemm-batched!))

;; Who makes the products: a library, if one is asked for; under --derive the
;; functions of scm2cpp-loops.hpp, but where each loop is to have a directive
;; of its own; else nobody, and they are loops (#f)
(define products-as-loops? (make-parameter #f))
(define (blas-mode)
  (define library (getenv "SCM2CPP_BLAS"))
  (cond [(products-as-loops?) #f]
        [(and library (member library '("cblas" "cublas" "cuda"))) (string->symbol library)]
        [(and (equal? (getenv "SCM2CPP_DERIVE") "1") (not (member (getenv "SCM2CPP_PARALLEL") '("gpu" "acc" "thrust")))) 'loops]
        [else #f]))

(define-runtime-path bindings-dir "bindings")

(define (blas-binding-path)
  (and (blas-mode)
       (path->string (build-path bindings-dir
                                 (format "~a-binding.scm" (blas-mode))))))

;; Scheme functions the BLAS binding has an op for: the kernels keep
;; calling the Scheme definition (which the oracle runs, and which a
;; build without the binding translates), and under --blas the call
;; becomes the op when the loaded binding declares it -- LAPACK's
;; dsyevd for sym-eigen.scm and dgesdd for sym-svd.scm, whose
;; contracts they meet.  Each entry is the head of the function's definition,
;; as its file has it, and the call of the op.
;;[ja] 束縛に演算がある Scheme 関数の表: カーネルは Scheme の定義を呼び続け
;;[ja] (oracle と束縛のない翻訳はそれを使う)、--blas で読み込んだ束縛がその演算を
;;[ja] 宣言しているときだけ呼び出しを演算に置き換える(sym-eigen なら LAPACK の dsyevd)。
;;[ja] 各行は、定義の頭(ファイルにあるとおりの仮引数)と、演算の呼び出し。
(define library-calls
  '([(sym-eigen a v ev e m)       (lapack-syevd! a v ev m)]
    [(sym-eigen-top a v ev e m k) (lapack-syevr-top! a v ev m k)]
    [(sym-eigen-gen a b v ev e m) (lapack-sygvd! a b v ev m)]
    [(spd-solve a b m q)          (lapack-posv! a b m q)]
    [(spd-solve-rcond a b m q)    (lapack-posv-rcond! a b m q)]
    [(sym-svd a u s vt m n)       (lapack-gesdd! a u s vt m n)]))

;; Does the name in HEAD mean something of the program's own in FORMS: a
;; function with other parameters than HEAD's, a macro, a variable?
;;[ja] head の名前が、プログラム自身の別のもの(仮引数の違う関数、マクロ、変数)を指すか。
(define (of-its-own? head forms)
  (define others (filter (lambda (f) (not (match f [`(define ,h . ,_) (equal? h head)] [_ #f]))) forms))
  (or (set-member? (binders others) (car head)) (and (memq (car head) (macro-names forms)) #t)))

(define (lower-library-calls forms op?)
  (define usable (filter (lambda (c) (and (op? (car (second c))) (not (of-its-own? (first c) forms)))) library-calls))
  (define (walk e)
    (match e
      ;; a definition's head is not a call
      [`(define (,_ . ,_) ,body ...) (list* (car e) (cadr e) (map walk body))]
      [`(,(? symbol? f) ,args ...)
       (define given (map walk args))
       (match (findf (lambda (c) (and (eq? (caar c) f) (= (length (cdar c)) (length args)))) usable)
         [(list (cons _ ps) (cons op as)) (cons op (for/list ([a as]) (list-ref given (index-of ps a))))]
         [_ (cons f given)])]
      [(? list?) (map walk e)]
      [_ e]))
  (map walk forms))

;; The heads under which a matrix is only read: as the first operand
;; of an indexing form, or inside a product.
(define indexing-heads '(row col array-ref vector-ref vector-length))
(define product-heads '(transpose matmul))

(define (read-only? x body)
  (let walk ([e body])
    (define (operand o) (or (eq? o x) (walk o)))
    (cond
      [(eq? e x) #f]
      [(not (list? e)) #t]
      [(null? e) #t]
      [(memq (car e) indexing-heads)
       (and (pair? (cdr e)) (operand (cadr e)) (andmap walk (cddr e)))]
      [(memq (car e) product-heads) (andmap operand (cdr e))]
      [(eq? (car e) 'contract) #t]       ; it reads its operands
      [else (andmap walk e)])))

;; FORMS -> FORMS with the products lowered, given OP? deciding which
;; operations the loaded binding declares.
(define (lower-blas-forms forms op?)
  (define cuda? (eq? (blas-mode) 'cublas))
  (define digits? (eq? (blas-mode) 'loops)) ; the numbers of the nest, to the last digit
  (define (decl-dims o decls)
    (and (symbol? o) (assq o decls) (cadr (assq o decls))))
  ;; the dims of an operand expression: a declared name, a row or a
  ;; column of one, (scale c e), + - * / over such; #f otherwise
  (define (edims e decls)
    (cond [(symbol? e) (decl-dims e decls)]
          [(and (pair? e) (memq (car e) '(row col)) (pair? (cdr e)) (decl-dims (cadr e) decls))
           => (lambda (ns) (and (= (length ns) (length (cdr e))) (list ((if (eq? (car e) 'row) last first) ns))))]
          [(and (pair? e) (eq? (car e) 'scale) (= (length e) 3)) (edims (caddr e) decls)]
          [(and (pair? e) (memq (car e) '(+ - * /))) (ormap (lambda (x) (edims x decls)) (cdr e))]
          [else #f]))
  (define (prod es) (cond [(null? es) 1] [(null? (cdr es)) (car es)] [else `(* ,@es)]))

  ;; ---- matmul as the contraction it spells ----
  (define (matmul->contract a b decls)
    (define (tr? o) (and (pair? o) (eq? (car o) 'transpose) (= (length o) 2)))
    (define (base o) (if (tr? o) (cadr o) o))
    (let* ([ea (base a)] [eb (base b)]
           [da (edims ea decls)] [db (edims eb decls)])
      (and da db (= 2 (length da))
           (cond
             ;; a vector on the right: y (i) = sum_k a[i,k] b[k]
             [(= 1 (length db))
              `(contract (k) (i) (,ea ,@(if (tr? a) '(k i) '(i k))) (,eb k))]
             [(= 2 (length db))
              `(contract (k) (i j) (,ea ,@(if (tr? a) '(k i) '(i k)))
                                   (,eb ,@(if (tr? b) '(j k) '(k j))))]
             [else #f]))))

  ;; outside any scope: find the scopes
  (define (walk e)
    (match e
      [`(with-arrays ,(? list? inner) ,body ...) (scope inner body '())]
      [(? pair?) (map walk e)]
      [_ e]))

  ;; one scope; DEVICE collects the (x . dx) uploads it needs (cublas)
  (define (scope inner body decls)
    (let* ([decls2 (append inner decls)]
           [device (box '())]
           [ro (lambda (x) (and (read-only? x body) (not (changed-out-of-sight? x))))]
           [body2 (map (lambda (s) (stmt s decls2 device ro)) body)]
           [ups (reverse (unbox device))])
      `(with-arrays ,inner
         ,@(if (null? ups)
               body2
               (list `(let ,(for/list ([u ups])
                              `(,(cdr u) (dmat-upload ,(car u)
                                                      ,(prod (decl-dims (car u) decls2)) 1)))
                        ,@body2))))))

  ;; A matrix operand (a declared name of rank two or more) as the op
  ;; sees it: the name, or under cublas the device copy -- registered
  ;; in DEVICE and taken at scope entry when the scope only reads it,
  ;; taken at the call when the scope writes it.
  (define (operand x decls device ro)
    (cond
      [(not cuda?) x]
      [(not (op? 'dmat-upload)) #f]
      [(assq x (unbox device)) => cdr]
      [(ro x)
       (let ([dx (gensym 'd)])
         (set-box! device (cons (cons x dx) (unbox device)))
         dx)]
      [else `(dmat-upload ,x ,(prod (decl-dims x decls)) 1)]))

  ;; An operand as a name: a declared name as is, else materialised
  ;; into a fresh array of its shape.  Returns (values name wrap
  ;; fresh?) where (wrap form) binds the name around FORM.
  (define (array-operand e shape decls)
    (if (symbol? e)
        (values e (lambda (f) f) #f)
        (let ([d (gensym 'd)])
          (values d (lambda (f)
                      `(let ((,d (make-vector ,(prod shape) 0.0)))
                         (with-arrays ((,d ,shape)) (array-set! ,d ,e))
                         ,f))
                  #t))))

  ;; ---- the contraction ----
  (define (lower-contract op y ks ys operands decls device ro)
    (define (info o)
      (match o
        [`(,e ,ls ...)
         (let ([d (edims e decls)])
           (and d (= (length d) (length ls)) (pair? ls) (list e ls d)))]
        [_ #f]))
    (define (kpos ls)                  ; where the summed labels sit
      (cond [(< (length ls) (length ks)) #f]
            [(equal? (take ls (length ks)) ks) 'front]
            [(equal? (take-right ls (length ks)) ks) 'back]
            [else #f]))
    (define (free ls) (filter (lambda (l) (not (memq l ks))) ls))
    ;; the batch: labels shared by both operands, unsummed, which must
    ;; lead both operands' axis lists and y's, in one order
    (define (batch-of A B)
      (define shared (filter (lambda (l) (memq l (cadr B))) (free (cadr A))))
      (define (leads? ls) (and (>= (length ls) (length shared)) (equal? (take ls (length shared)) shared)))
      (if (and (not (check-duplicates shared)) (andmap leads? (list (cadr A) (cadr B) ys))) shared '()))
    (define (extent A ls) (prod (for/list ([l ls]) (list-ref (caddr A) (index-of (cadr A) l)))))
    ;; Does the nest make each term, and the sum of them, as an op does that multiplies what goes over the terms
    ;; first, then by the matrix A, then by B?  It multiplies from left to right, and the first two may change places.
    ;; Over two labels it adds up the sums over the second.  And it reads what it has written, if Y has another name.
    (define (as-the-nest? . matrices)
      (define factors (append along (for/list ([A matrices]) (cons (car A) (cadr A)))))
      (define turned (if (null? (cdr operands)) operands (list* (cadr operands) (car operands) (cddr operands))))
      (or (not digits?)
          (and (null? (cdr ks)) (or (equal? factors operands) (equal? factors turned))
               (not (ormap changed-out-of-sight? (filter symbol? (flatten (map car operands))))))))
    (define alpha (if (eq? op 'array-dec!) -1.0 1.0))
    (define beta (if (eq? op 'array-set!) 0.0 1.0))
    ;; The call that MAKE writes, of the operands by name: an expression is
    ;; materialised first.  A matrix is given as the op takes it (a fresh one is
    ;; copied to the device at the call under cublas), a vector stays on the host.
    (define (call-on matrices vectors make)
      (define-values (names wraps)
        (for/lists (names wraps) ([A (append matrices vectors)] [i (in-naturals)])
          (let-values ([(name wrap fresh?) (array-operand (car A) (caddr A) decls)])
            (values (cond [(>= i (length matrices)) name]
                          [(not fresh?) (operand name decls device ro)]
                          [cuda? `(dmat-upload ,name ,(prod (caddr A)) 1)]
                          [else name])
                    wrap))))
      (and (andmap values names) ((apply compose1 wraps) (apply make names))))
    ;; what goes over the terms and nothing else: one vector, V
    (define-values (along others) (partition (lambda (o) (equal? (cdr o) ks)) operands))
    (define V (and (pair? along) (info (cons (for/fold ([v (caar along)]) ([o (cdr along)]) `(* ,v ,(car o))) ks))))
    (match (and (pair? ks) (pair? ys) (or (null? along) V) (map info others))
      ;; y = op(A) v
      [(list (? values A))
       (let ([pA (kpos (cadr A))])
         (and V pA (equal? ys (free (cadr A))) (op? 'blas-gemv!) (as-the-nest? A)
              (call-on (list A) (list V)
                       (lambda (a v) `(blas-gemv! ,y ,a ,v ,alpha ,beta ,(if (eq? pA 'back) 0 1) ,(extent A ys) ,(extent A ks))))))]
      ;; y = op(L) op(R), below the labels of a batch if there is one
      [(list (? values A0) (? values B0))
       (let*-values ([(batch) (batch-of A0 B0)]
                     [(below) (lambda (X) (list (car X) (drop (cadr X) (length batch)) (drop (caddr X) (length batch))))]
                     [(A B) (values (below A0) (below B0))]
                     [(fA fB) (values (free (cadr A)) (free (cadr B)))]
                     [(rows+columns) (drop ys (length batch))]
                     [(L R) (cond [(equal? rows+columns (append fA fB)) (values A B)]
                                  [(equal? rows+columns (append fB fA)) (values B A)]
                                  [else (values #f #f)])])
         (and L (pair? rows+columns) (kpos (cadr L)) (kpos (cadr R)) (if (eq? L A) (as-the-nest? A0 B0) (as-the-nest? B0 A0))
              (let* ([ta (if (eq? (kpos (cadr L)) 'back) 0 1)]
                     [tb (if (eq? (kpos (cadr R)) 'front) 0 1)]
                     [m (extent L (free (cadr L)))]
                     [k (extent L ks)]
                     [sizes (list alpha beta ta tb m (extent R (free (cadr R))) k)]
                     [gram? (and (symbol? (car L)) (eq? (car L) (car R)) (not (= ta tb)))]) ; one name, the summed labels in one place
                (cond
                  ;; every slab of a batch the same gemm
                  [(pair? batch)
                   (and (not V) (op? 'blas-gemm-batched!)
                        (call-on (list L R) '() (lambda (l r) `(blas-gemm-batched! ,y ,l ,r ,@sizes ,(extent A0 batch)))))]
                  ;; of a Gram with weights the nest makes one half, where it does not add to Y
                  [(and V gram? (eq? op 'array-set!) (= (length ys) 2) (op? 'blas-syrk-weighted!))
                   (call-on (list L) (list V) (lambda (a w) `(blas-syrk-weighted! ,y ,a ,w ,alpha ,beta ,ta ,m ,k)))]
                  [V (and (op? 'blas-gemm-weighted!)
                          (call-on (list L R) (list V) (lambda (l r w) `(blas-gemm-weighted! ,y ,l ,w ,r ,@sizes))))]
                  [(and gram? (op? 'blas-syrk!))
                   (call-on (list L) '() (lambda (a) `(blas-syrk! ,y ,a ,alpha ,beta ,ta ,m ,k)))]
                  [else (and (op? 'blas-gemm!)
                             (call-on (list L R) '() (lambda (l r) `(blas-gemm! ,y ,l ,r ,@sizes))))]))))]
      [_ #f]))

  (define (update? op) (memq op '(array-set! array-inc! array-dec! array-mul! array-div!)))
  ;; y += a' b, a matmul, adds each term to y (array-macros.scm), a contraction the sum of them
  (define (term-by-term? op a) (and (memq op '(array-inc! array-dec!)) (pair? a) (eq? (car a) 'transpose)))
  (define (stmt e decls device ro)
    (match e
      [`(,(? update? op) ,(? symbol? y) (matmul ,a ,b))
       #:when (assq y decls)
       (let ([c (matmul->contract a b decls)])
         (if (and c (not (and digits? (term-by-term? op a)))) (stmt `(,op ,y ,c) decls device ro) e))]
      ;; y *= a b, y /= a b, and a product that reads y itself, y = y b: the
      ;; product goes to a temporary of y's shape first (array-macros.scm does
      ;; the same when nothing is lowered), and the array-set! of that
      ;; temporary is lowered
      [`(,(? update? op) ,(? symbol? y)
         ,(and product `(contract ,(? list? ks) ,(? list? ys) ,(? pair? operands) ...)))
       #:when (assq y decls)
       (cond [(or (memq op '(array-mul! array-div!)) (memq y (flatten (map car operands)))) ; (a label may have y's name)
              (let* ([d (decl-dims y decls)] [tmp (gensym 'prod)])
                (stmt `(let ((,tmp (make-vector ,(prod d) 0.0)))
                         (with-arrays ((,tmp ,d))
                           (array-set! ,tmp ,product)
                           (,op ,y ,tmp)))
                      decls device ro))]
             [else (or (lower-contract op y ks ys operands decls device ro) e)])]
      [`(with-arrays ,(? list? inner) ,body ...) (scope inner body decls)]
      [(? pair?) (map (lambda (s) (stmt s decls device ro)) e)]
      [_ e]))

  (for/list ([f forms])
    (match f
      [`(define (,(? symbol? g) . ,ps) ,body ...) (in-function g ps body forms (lambda () (walk f)))]
      [_ (walk f)])))

(module+ test
  (require rackunit)
  ;; what a statement is lowered to where every operation is declared, the
  ;; numbers of the made names taken off: G and K are (n n), X is (n p)
  (define (lowered form [op? (lambda (op) #t)])
    (match-define `((with-arrays ,_ ,e))
      (lower-blas-forms `((with-arrays ((g (n n)) (k (n n)) (x (n p)) (u (n)) (v (p))) ,form)) op?))
    (let walk ([e e])
      (cond [(pair? e) (cons (walk (car e)) (walk (cdr e)))]
            [(and (symbol? e) (not (symbol-interned? e)))
             (string->symbol (regexp-replace #px"[0-9]+$" (symbol->string e) ""))]
            [else e])))
  (define-syntax-rule (check-lowered [form e] ...) (begin (check-equal? (lowered 'form) 'e) ...))
  (check-lowered
   [(array-set! g (matmul x (transpose x))) (blas-syrk! g x 1.0 0.0 0 n p)]
   [(array-dec! u (matmul x v)) (blas-gemv! u x v -1.0 1.0 0 n p)]
   [(array-inc! g (contract (l) (i j) (x i l) (x j l))) (blas-syrk! g x 1.0 1.0 0 n p)]
   ;; the terms with weights: a vector, or what is one, or two; for one matrix they are its vector
   [(array-set! g (contract (l) (i j) (x i l) (v l) (x j l))) (blas-syrk-weighted! g x v 1.0 0.0 0 n p)]
   [(array-inc! g (contract (l) (i j) (x i l) (v l) (x j l))) (blas-gemm-weighted! g x v x 1.0 1.0 0 1 n n p)]
   [(array-dec! k (contract (l) (i j) ((/ 1.0 u) l) (x l i) (x l j)))
    (let ((d (make-vector n 0.0)))
      (with-arrays ((d (n))) (array-set! d (/ 1.0 u)))
      (blas-gemm-weighted! k x d x -1.0 1.0 1 0 p p n))]
   [(array-set! u (contract (l) (i) (v l) (x i l) (v l)))
    (let ((d (make-vector p 0.0)))
      (with-arrays ((d (p))) (array-set! d (* v v)))
      (blas-gemv! u x d 1.0 0.0 0 n p))]
   [(array-inc! v (contract (l) (i) (u l) (x l i))) (blas-gemv! v x u 1.0 1.0 1 p n)]
   ;; what has no operation: three matrices, a sum over nothing, and one of a single array
   [(array-set! g (contract (l) (i j) (x i l) (x j l) (x i l))) (array-set! g (contract (l) (i j) (x i l) (x j l) (x i l)))]
   [(array-set! g (contract () (i j) (u i) (u j))) (array-set! g (contract () (i j) (u i) (u j)))]
   [(array-set! u (contract (l) (i) (x i l))) (array-set! u (contract (l) (i) (x i l)))]
   ;; a label is no array, though it is spelled like one
   [(array-set! k (contract (k) (i j) (x i k) (x j k))) (blas-syrk! k x 1.0 0.0 0 n p)]
   ;; Y in its own product, and Y scaled by a product: the product is made first
   [(array-set! g (matmul g k))
    (let ((prod (make-vector (* n n) 0.0)))
      (with-arrays ((prod (n n)))
        (blas-gemm! prod g k 1.0 0.0 0 0 n n n)
        (array-set! g prod)))]
   [(array-div! g (matmul x (transpose x)))
    (let ((prod (make-vector (* n n) 0.0)))
      (with-arrays ((prod (n n)))
        (blas-syrk! prod x 1.0 0.0 0 n p)
        (array-div! g prod)))]
   ;; no contraction, and no form of one
   [(array-set! g k) (array-set! g k)]
   [(array-set! g (contract (l) (i j) x x)) (array-set! g (contract (l) (i j) x x))])
  ;; a row or a column of a matrix is a vector, made before the product
  (for ([form '((array-set! u (matmul x (row x 1))) (array-set! v (contract (l) (i) (x l i) ((* u (col g 0)) l)))
                (array-set! g (contract (l) (i j) (x i l) ((row x k) l) (x j l))))]
        [vector '((row x 1) (* u (col g 0)) (row x k))]
        [call '((blas-gemv! u x d 1.0 0.0 0 n p) (blas-gemv! v x d 1.0 0.0 1 p n) (blas-syrk-weighted! g x d 1.0 0.0 0 n p))])
    (check-match (lowered form) `(let ((d ,_)) (with-arrays ,_ (array-set! d ,(== vector))) ,(== call))))
  (check-equal? (lowered '(array-set! u (matmul x (row x 1 2)))) '(array-set! u (matmul x (row x 1 2))))
  (check-equal? (lowered '(array-set! g (contract (l) (i j) (x i l) (v l) (x j l))) (lambda (op) (not (eq? op 'blas-syrk-weighted!))))
                '(blas-gemm-weighted! g x v x 1.0 0.0 0 1 n n p))
  ;; under --derive alone, what the nest multiplies and adds up in another order than the op does stays one:
  ;; the weight last, or two of them; a sum of sums; y += a' b, a matmul, which adds each term to y
  (define (under-derive form)
    (parameterize ([current-environment-variables (make-environment-variables #"SCM2CPP_DERIVE" #"1")]) (lowered form)))
  (for ([form '((array-set! g (contract (l) (i j) (x i l) (x j l) (v l))) (array-set! g (contract (l) (i j) (x j l) (v l) (x i l)))
                (array-set! u (contract (l) (i) (v l) (x i l) (v l))) (array-inc! v (matmul (transpose x) u))
                (array-dec! k (matmul (transpose g) k)) (array-dec! k (matmul (transpose x) x)))])
    (check-equal? (under-derive form) form))
  (for ([form '((array-set! g (contract (l) (i j) (v l) (x i l) (x j l))) (array-set! u (contract (l) (i) (v l) (v l) (x i l))) (array-set! v (matmul (transpose x) u))
                (array-inc! v (contract (l) (i) (x l i) (u l))) (array-dec! k (matmul x (transpose x))) (array-inc! k (matmul g k)))])
    (check-equal? (under-derive form) (lowered form)))
  ;; the library's functions, by the binding's operations; those of the
  ;; program's own under the same names stay
  (define (called . forms) (last (lower-library-calls forms (lambda (op) (not (eq? op 'lapack-sygvd!))))))
  (define use '(define (f a v ev e m) (sym-eigen a v ev e (+ m 1))))
  (check-equal? (called use) '(define (f a v ev e m) (lapack-syevd! a v ev (+ m 1))))
  (check-equal? (called '(define (sym-eigen a v ev e m) (g a)) use) '(define (f a v ev e m) (lapack-syevd! a v ev (+ m 1))))
  (check-equal? (called '(sym-eigen-top a v ev (spd-solve a b m q) m k)) '(lapack-syevr-top! a v ev m k))
  (check-equal? (called '(begin (spd-solve a (spd-solve a b m 1) m q))) '(begin (lapack-posv! a (lapack-posv! a b m 1) m q)))
  (for ([own '((define (sym-eigen x v ev e m) (g x)) (define sym-eigen (lambda (a v ev e m) (g a))) (define (g sym-eigen) (sym-eigen 1 2 3 4 5))
               (define (g x) (let ((sym-eigen x)) x)) (define-macro (sym-eigen a v ev e m) a) (define-syntax-rule (sym-eigen a v ev e m) a)
               (define-syntax sym-eigen (syntax-rules () ((_ a v ev e m) a))))])
    (check-equal? (called own use) use))
  ;; one with other arguments, and one that the binding has no operation for
  (for ([e '((sym-eigen a v ev m) (sym-eigen-gen a b v ev e m) (sym-svd a u s vt m) (f spd-solve))])
    (check-equal? (called e) e)))
