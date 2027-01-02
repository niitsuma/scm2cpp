#lang racket
;;;; The unified cost model the per-rule gates approximate piecewise:
;;;; one polynomial over loop extents per program, comparable either
;;;; symbolically -- every extent at least one -- or numerically when
;;;; concrete sizes are known.
;;;;
;;;; The count is operation-shaped, not cycle-accurate: a statement
;;;; costs one per execution, a fold costs the length of what it
;;;; folds, a whole-vector update likewise, and an allocation costs
;;;; its size -- zero-initialization is a real pass over the memory,
;;;; which is exactly the term the benchmark kept charging us for.
;;;; Space is therefore inside the same polynomial rather than a
;;;; second objective: a table that is never worth its own
;;;; initialization never looks profitable.
;;;;
;;;; Symbolic comparison is deliberately partial.  p*n against
;;;; p*nobs has no winner until someone relates n to nobs, and the
;;;; comparator says so by returning false both ways rather than
;;;; guessing; numeric evaluation decides such cases when the driver
;;;; is given sizes.

(require (only-in (file "sexp-walk.scm") walk-collect)
         (only-in (file "array-terms.scm") change change-in one-number?))

(provide program-cost program-space poly-add poly<=? poly<? outgrows? outlays less-than poly-eval expr->poly)

;; a polynomial: alist of (monomial . coeff), monomial a sorted list
;; of symbols with repetition for powers, coeff a positive rational

(define (poly-norm ps)
  (for/fold ([acc '()]) ([p ps])
    (match-define (cons m c) p)
    (cond [(zero? c) acc]
          [(assoc m acc)
           => (lambda (q) (cons (cons m (+ c (cdr q)))
                                (remove q acc)))]
          [else (cons p acc)])))

(define (poly-const k) (if (zero? k) '() (list (cons '() k))))
(define (poly-add . ps) (poly-norm (apply append ps)))
(define (poly-mul a b)
  (poly-norm
   (for*/list ([x a] [y b])
     (cons (sort (append (car x) (car y)) symbol<?)
           (* (cdr x) (cdr y))))))

;; extents and sizes to polynomials; anything outside the affine
;; vocabulary becomes one opaque symbol per distinct expression, so
;; unknown against itself still cancels
(define opaque (make-hash))
(define (expr->poly e)
  (match e
    [(? number?) (poly-const e)]
    [(? symbol?) (list (cons (list e) 1))]
    [`(+ ,a ...) (apply poly-add (map expr->poly a))]
    [`(- ,a ,b) (poly-add (expr->poly a)
                          (poly-mul (poly-const -1) (expr->poly b)))]
    [`(* ,a ...) (for/fold ([acc (poly-const 1)]) ([x a])
                   (poly-mul acc (expr->poly x)))]
    [_ (list (cons (list (hash-ref! opaque e
                                    (lambda () (gensym 'len))))
             1))]))

;; length of a vector expression, from the declared shapes
(define (vlen e dims base-exts)
  (match e
    [`(row ,a ,_)
     (cond [(assq a dims) => (lambda (d) (expr->poly (cadr (cadr d))))]
           [else (expr->poly (list 'len-of a))])]
    [`(col ,a ,_)
     (cond [(assq a dims) => (lambda (d) (expr->poly (car (cadr d))))]
           [else (expr->poly (list 'len-of a))])]
    [`(slice ,a ,lo ,hi)
     (poly-add (expr->poly hi) (poly-mul (poly-const -1) (expr->poly lo)))]
    [(? symbol? a)
     (cond [(assq a base-exts) => (lambda (b) (expr->poly (cdr b)))]
           [(assq a dims) => (lambda (d) (expr->poly (car (cadr d))))]
           [else (expr->poly (list 'len-of a))])]
    [`(scale ,_ ,v) (vlen v dims base-exts)]
    [`(,(or '+ '- '* '/) ,us ...)		; the first that is no number
     (vlen (or (findf (lambda (u) (not (one-number? u (append dims base-exts)))) us) (car us)) dims base-exts)]
    [_ (expr->poly (list 'len-of e))]))

;; folds and whole-vector updates hiding inside an expression
(define (expr-cost e dims base-exts)
  (for/fold ([acc (poly-const 0)])
            ([x (walk-collect pair? e)])
    (match x
      [`(,(or 'array-sum 'array-dot) ,v ,_ ...)
       (poly-add acc (vlen v dims base-exts))]
      [`(array-reduce ,_ ,_ ,v) (poly-add acc (vlen v dims base-exts))]
      [_ acc])))

;; The other objective: cells allocated, as a polynomial over the same
;; extents. Time already charges an allocation its size once (the
;; zero-initialization pass); this counts the cells themselves, so a
;; driver in memory mode can hold candidates to it first and use time
;; only as the tiebreak. A candidate produced by lower-replacement
;; declares its table twice -- once in the let's make-vector, once in
;; with-arrays -- and both are counted; the factor of two is the same
;; on every side of a comparison, and comparisons are all this is for.
(define (program-space stmts dims base-exts)
  (for/fold ([acc (poly-const 0)])
            ([x (walk-collect pair? stmts)])
    (match x
      [`(make-vector ,size ,_ ...)
       (poly-add acc (expr->poly size))]
      [`(with-arrays ,decls ,_ ...)
       (poly-add acc
                 (apply poly-add
                        (for/list ([d decls])
                          (for/fold ([q (poly-const 1)]) ([dim (cadr d)])
                            (poly-mul q (expr->poly dim))))))]
      [_ acc])))

(define (poly-pow p k) (for/fold ([acc (poly-const 1)]) ([_ k]) (poly-mul acc p)))

;; BODY summed over the loop variable I running over [0, N): a monomial
;; with I^k becomes N^(k+1)/(k+1), the integral that bounds the sum from
;; above (a window as long as its loop's index, say); one without I is
;; N times itself, the old product.  Over [LO, HI), I^k is bounded by
;; HI^k, times the count.
(define (sum-over i count top body)
  (apply poly-add
         (for/list ([q body])
           (match-define (cons m c) q)
           (define k (count-of i m))
           (define rest (list (cons (remove* (list i) m) c)))
           (if top
               (poly-mul rest (poly-mul count (poly-pow top k)))
               (poly-mul rest (poly-mul (poly-pow count (+ k 1))
                                        (poly-const (/ 1 (+ k 1)))))))))
(define (count-of i m) (for/sum ([s m]) (if (eq? s i) 1 0)))

;; LOOPS?: a do has as many rounds as it may have at most, and one of which nobody can say that a number of its own; else it
;; is one statement, with the folds that are in it.
;;[ja] loops? なら、do には多くても回る回数を、それが分からないループには固有の回数を割り当てる。そうでなければ、中の総和を 1 度ずつ
;;[ja] 数えるだけの 1 つの文とみなす。
(define (program-cost stmts dims base-exts #:loops [loops? #f])
  (define (seq b) (apply poly-add (map go b)))
  (define (go e)
    (match e
      [(and (or `(do ,_ ,_ ,b ...) `(let ,(? symbol?) ,_ ,b ...)) (? (lambda (_) loops?)))
       (poly-mul (expr->poly (or (most-rounds e) (list 'rounds-of (cadr e) (caddr e)))) (seq b))]
      [`(range-for (,i ,n) ,b ...)
       (sum-over i (expr->poly n) #f (seq b))]
      [`(range-for (,i ,lo ,hi) ,b ...)
       (sum-over i (poly-add (expr->poly hi)
                             (poly-mul (poly-const -1) (expr->poly lo)))
                 (expr->poly hi) (seq b))]
      [`(,(or '%anew '%again!) . ,_) (poly-const 0)]    ; once in a while (rewrite-incremental.scm, rewrite-driver.scm)
      [`(%costs ,n . ,_) (expr->poly n)]    ; as it says (rewrite-lagsum.scm)
      [`(begin ,b ...) (seq b)]
      [`(with-arrays ,_ ,b ...) (seq b)]
      [`(,(or 'let 'let*) ,(? list? binds) ,b ...)
       (poly-add (apply poly-add
                        (for/list ([bd binds])
                          (match bd
                            [`(,_ (make-vector ,size ,_ ...))
                             (expr->poly size)]
                            [`(,_ ,e) (go e)]
                            [_ (poly-const 0)])))
                 (seq b))]
      [(or `(if ,c . ,b) `(,(or 'when 'unless) ,c . ,b))
       (poly-add (poly-const 1) (expr-cost c dims base-exts) (seq b))]
      [`(cond (,cs . ,bs) ...)
       (poly-add (poly-const (length cs)) (expr-cost cs dims base-exts) (apply poly-add (map seq bs)))]
      [(app change-in (change part how a _ v))
       #:when (not (and (eq? how 'set) (eq? part 'array) (not (memq a (flatten v)))))
       ;; one number is for all elements that there are, and costs what the loop over them does
       (define changed (if (eq? part 'array) a `(,part ,a 0)))
       (poly-add (if (one-number? v (append dims base-exts))
                     (vlen changed dims base-exts)
                     (poly-add (poly-const 1) (vlen v dims base-exts)))
                 (expr-cost v dims base-exts))]
      [(? pair?)
       (poly-add (poly-const 1) (expr-cost e dims base-exts))]
      [_ (poly-const 0)]))
  (seq stmts))

;; The number N, if E is a do whose index goes from 0 up and that ends at N, if not before: or #f
(define (most-rounds e)
  (match e
    [`(do ,(? list? bs) (,end . ,_) . ,_)
     (for/or ([t (match end [`(or ,ts ...) ts] [_ (list end)])])
       (match t
         [(or `(,(or '= '>=) ,i ,n) `(not (< ,i ,n))) (and (match (assq i bs) [`(,_ 0 (+ ,(== i) 1)) #t] [_ #f]) n)]
         [_ #f]))]
    [_ #f]))

;; A <= B for every valuation with all symbols >= 1: greedily match
;; each monomial of A into monomials of B whose symbol multisets
;; dominate it, consuming coefficient budget.  Partial by design.
(define (mono-dominates? small big)
  (let loop ([s small] [b big])
    (cond [(null? s) #t]
          [(null? b) #f]
          [(eq? (car s) (car b)) (loop (cdr s) (cdr b))]
          [else (loop s (cdr b))])))

(define (poly<=? a b)
  (let loop ([a (sort a > #:key (lambda (p) (length (car p))))]
             [b b])
    (cond [(null? a) #t]
          [else
           (match-define (cons m c) (car a))
           (let scan ([b b] [seen '()] [c c])
             (cond [(zero? c) (loop (cdr a) (append seen b))]
                   [(null? b) #f]
                   [(and (positive? (cdar b))
                         (mono-dominates? m (caar b)))
                    (let ([take (min c (cdar b))])
                      (scan (cdr b)
                            (cons (cons (caar b) (- (cdar b) take)) seen)
                            (- c take)))]
                   [else (scan (cdr b) (cons (car b) seen) c)]))])))

(define (poly<? a b) (and (poly<=? a b) (not (poly<=? b a))))

;; Is A more than B whatever the sizes are, and not by a factor alone: one of its terms is more
;; than each of B's by something that grows?
;;[ja] どんな大きさでも a が b より多く、しかも定数倍の差ではない(a のある項が、b のどの項に対しても、大きさとともに増える因子だけ多い)か。
(define (outgrows? a b)
  (and (poly<? b a)
       (for/or ([m a]) (for/and ([m0 b]) (and (mono-dominates? (car m0) (car m)) (not (equal? (car m0) (car m))))))))

;; ONE program does the work of the OTHER in another way.  What it has beside that, tables that are made before a loop say,
;; has to come back with the rounds of the other.  A list of pairs of polynomials, (L . R): that is so where each L is less
;; than its R.  P*P*N against 2*ITERS*P*N is P against 2*ITERS: both are taken without the factors that they share.  What both
;; programs do is set against nothing.  LESS is what is known of the sizes, pairs of monomials (X . Y) with X < Y.
;;[ja] 片方(one)の手間に、もう片方(other)のどの項より大きくなりうる項(ループの前で作る表など)があるなら、それを other の繰り返しで取り戻せる条件。
;;[ja] 共通の因子を除いた多項式の組 (L . R) の並びで、どれも L < R なら取り戻せる。p*p*n と 2*iters*p*n なら、p と 2*iters。
;;[ja] どちらのプログラムもする仕事は、比べる相手にしない。less は、分かっている大小(単項式の組 (小 . 大))。
(define (outlays one other [less '()])
  ;; the terms of P that Q has less of; a negative one makes another smaller, (- HI LO) rounds, and stays with one that is
  ;; as large as that
  (define (beyond p q)
    (define left
      (filter (lambda (t) (let ([c (match (assoc (car t) q) [(cons _ c) c] [_ 0])]) (or (> (cdr t) c) (and (negative? (cdr t)) (not (= (cdr t) c)))))) p))
    (define most (for/fold ([m 0]) ([t left] #:when (positive? (cdr t))) (max m (length (car t)))))
    (filter (lambda (t) (or (positive? (cdr t)) (<= (length (car t)) most))) left))
  (define-values (a b) (values (beyond one other) (beyond other one)))
  (define (without part m) (for/fold ([m m]) ([s part]) (remq s m)))
  (define (shared m m2) (without (without m2 m) m))
  (define (as-much-in-b? m [fuel (length m)])
    (or (for/or ([t b]) (and (positive? (cdr t)) (mono-dominates? m (car t))))
        (and (positive? fuel)
             (for/or ([l less])
               (and (mono-dominates? (car l) m) (as-much-in-b? (sort (append (cdr l) (without (car l) m)) symbol<?) (- fuel 1)))))))
  ;; what is no more than another term says nothing
  (define (leading p)
    (filter (lambda (t) (not (for/or ([u p]) (and (positive? (cdr u)) (not (eq? t u)) (mono-dominates? (car t) (car u)))))) p))
  (define more (in-order (leading (filter (lambda (t) (and (positive? (cdr t)) (not (as-much-in-b? (car t))))) a))))
  (define against (filter (lambda (u) (positive? (cdr u))) b))
  (remove-duplicates
   (for/list ([t more] #:when (pair? against))
     (define both (argmax length (for/list ([u against]) (shared (car t) (car u)))))
     (define (rest p) (leading (for/list ([u p] #:when (mono-dominates? both (car u))) (cons (without both (car u)) (cdr u)))))
     (cons (rest more) (rest b)))))

;; The terms of P, those of most factors first, and by the alphabet
(define (in-order p)
  (define (before? t u)
    (define-values (m n) (values (length (car t)) (length (car u))))
    (or (> m n) (and (= m n) (string<? (format "~s" (car t)) (format "~s" (car u))))))
  (sort p before?))

;; The test (< A B) of two polynomials, in the smallest whole numbers
(define (less-than a b)
  (define cs (map cdr (append a b)))
  (define scale (/ (apply lcm 1 (map denominator cs)) (apply gcd 0 (map numerator cs))))
  (define (expr p)
    (define terms
      (for/list ([t (in-order p)])
        (match* ((car t) (* scale (cdr t)))
          [('() c) c] [((list s) 1) s] [(m 1) `(* ,@m)] [(m c) `(* ,c ,@m)])))
    (match terms ['() 0] [(list t) t] [_ `(+ ,@terms)]))
  `(< ,(expr a) ,(expr b)))

;; numeric evaluation; #f when a symbol is missing from the sizes
(define (poly-eval p env)
  (for/fold ([acc 0]) ([q p])
    #:break (not acc)
    (let ([v (for/fold ([v (cdr q)]) ([s (car q)])
               #:break (not v)
               (let ([x (assq s env)])
                 (and x v (* v (cdr x)))))])
      (and v acc (+ acc v)))))
