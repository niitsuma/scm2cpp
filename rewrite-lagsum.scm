#lang racket
;;;; The representation step for the lag sums the normalization pass
;;;; exposes: (array-sum (* (slice V a ..) (slice V b ..))) depends on
;;;; its coordinates only through the shift b - a and the window, so
;;;; the whole family of such folds is answerable from one prefix
;;;; table indexed by lag -- cs[d][t+1] = cs[d][t] + V[t]*V[t+d] --
;;;; and every fold becomes a two-point difference.  This is the
;;;; slice-sum lowering the -I machinery lacked, generalized from one
;;;; running sum to a lag-indexed family of them; on the normalized
;;;; Gram element of a moving-average design the emitted build is
;;;; build-S of the hand-written covariance kernel.
;;;;
;;;; Everything symbolic is kept affine.  Offsets, lags and extents
;;;; are linear forms over loop coordinates and invariant symbols;
;;;; the lag range comes from interval arithmetic over the
;;;; coordinates' extents.  Comparisons of symbolic bounds use the
;;;; only fact available -- an extent that reaches a loop is at least
;;;; one; any other number, a lag that the caller gives, may be 0 or
;;;; less -- and anything incomparable under that assumption refuses,
;;;; as does any offset that is not affine with unit coefficient.
;;[ja] 記号のままの上下限の比較に使えるのは「ループの範囲(軸の長さ)は 1 以上」だけ。
;;[ja] 呼び出し側が渡すラグ h のようなほかの数は 0 以下かもしれないので、比べられなければ見送る。
;;;;
;;;; The intermediate q array of the hand-written kernel disappears:
;;;; the guarded product accumulates straight into the prefix row, so
;;;; the materialization step and the table step fuse into one loop.

(require (only-in (file "sexp-walk.scm") subst)
         (only-in (file "rewrite-incremental.scm") may-not-run? free-symbols)
         (only-in (file "out-of-sight.scm") binders))

(provide lag-terms lag-lower window-sum never-negative?)

;; ---------------- affine linear forms ----------------

;; (const . ((sym . coeff) ...)), coefficients never zero.

(define (lin-norm c vs)
  (cons c (sort (filter (lambda (p) (not (zero? (cdr p)))) vs)
                symbol<? #:key car)))

(define (lin-const c) (lin-norm c '()))

(define (lin-add a b)
  (lin-norm (+ (car a) (car b))
            (for/list ([s (remove-duplicates
                           (map car (append (cdr a) (cdr b))))])
              (cons s (+ (cond [(assq s (cdr a)) => cdr] [else 0])
                         (cond [(assq s (cdr b)) => cdr] [else 0]))))))

(define (lin-scale a k)
  (lin-norm (* k (car a))
            (for/list ([p (cdr a)]) (cons (car p) (* k (cdr p))))))

(define (lin-sub a b) (lin-add a (lin-scale b -1)))

(define (linear e)
  (match e
    [(? number?) (lin-const e)]
    [(? symbol?) (lin-norm 0 (list (cons e 1)))]
    [`(+ ,a ,b) (let ([x (linear a)] [y (linear b)]) (and x y (lin-add x y)))]
    [`(- ,a ,b) (let ([x (linear a)] [y (linear b)]) (and x y (lin-sub x y)))]
    [`(* ,(? number? k) ,a) (let ([x (linear a)]) (and x (lin-scale x k)))]
    [`(* ,a ,(? number? k)) (let ([x (linear a)]) (and x (lin-scale x k)))]
    [_ #f]))

(define (lin->expr l)
  (define acc
    (for/fold ([acc #f]) ([p (cdr l)])
      (define term
        (case (abs (cdr p))
          [(1) (car p)]
          [else `(* ,(abs (cdr p)) ,(car p))]))
      (cond [(not acc) (if (negative? (cdr p)) `(- 0 ,term) term)]
            [(negative? (cdr p)) `(- ,acc ,term)]
            [else `(+ ,acc ,term)])))
  (cond [(not acc) (car l)]
        [(zero? (car l)) acc]
        [(negative? (car l)) `(- ,acc ,(- (car l)))]
        [else `(+ ,acc ,(car l))]))

;; a - b <= 0 whatever the symbols are, those of EXTENTS being >= 1:
;; no other is in it, each coefficient is nonpositive and so is the
;; value at all-ones.
(define (lin<=? a b extents)
  (let ([d (lin-sub a b)])
    (and (andmap (lambda (p) (and (memq (car p) extents) (<= (cdr p) 0))) (cdr d))
         (<= (+ (car d) (for/sum ([p (cdr d)]) (cdr p))) 0))))

(define (lin-min* ls extents)
  (for/fold ([m (car ls)]) ([l (cdr ls)])
    (and m (cond [(lin<=? m l extents) m] [(lin<=? l m extents) l] [else #f]))))
(define (lin-max* ls extents)
  (for/fold ([m (car ls)]) ([l (cdr ls)])
    (and m (cond [(lin<=? l m extents) m] [(lin<=? m l extents) l] [else #f]))))

;; Interval of a linear form when each coordinate ranges over
;; [0, extent-1] and everything else stays put.
(define (lin-interval l coord-exts)
  (for/fold ([lo (lin-const (car l))] [hi (lin-const (car l))])
            ([p (cdr l)])
    #:break (not lo)
    (match (assq (car p) coord-exts)
      [(cons _ ext)
       (let ([top (let ([le (linear ext)])
                    (and le (lin-scale (lin-sub le (lin-const 1))
                                       (cdr p))))])
         (if (not top)
             (values #f #f)
             (if (positive? (cdr p))
                 (values lo (lin-add hi top))
                 (values (lin-add lo top) hi))))]
      [_ (let ([t (lin-norm 0 (list p))])
           (values (lin-add lo t) (lin-add hi t)))])))

(define (lin-coef l v)
  (cond [(assq v (cdr l)) => cdr] [else 0]))
(define (lin-drop l v)
  (lin-norm (car l) (filter (lambda (p) (not (eq? (car p) v))) (cdr l))))
(define (lin-of-sym v) (lin-norm 0 (list (cons v 1))))

;; ---------------- a window's sum, by the running sums ----------------

;; The sum over LO .. HI-1, (AT I) being the running sum before element I.
;; A window may be empty, its end before its start, and then the sum is 0:
;; the running sums are asked where that cannot be, or under a test.
;;[ja] 窓は空(終わりが始まりより前)かもしれず、そのときの和は 0。そうならないと分かるときだけ差をそのまま書き、
;;[ja] 分からなければ条件を付ける。
(define (window-sum at lo hi counted)
  (define sum `(- ,(at hi) ,(at lo)))
  (if (never-negative? `(- ,hi ,lo) counted) sum `(if (< ,lo ,hi) ,sum 0.0)))

;; Is the number E never below 0, the names COUNTED not being?
(define (never-negative? e counted)
  (define (certain? e) (never-negative? e counted))
  (match e
    [`(vector-length ,_) #t]
    [`(,(or '* 'quotient 'min) ,es ...) #:when (andmap certain? es) #t]
    [`(max ,es ...) (ormap certain? es)]
    [_ (match (linear e)
         [(cons c terms) (and (>= c 0) (andmap (lambda (t) (and (positive? (cdr t)) (set-member? counted (car t)))) terms))]
         [_ #f])]))

;; ---------------- the terms and the lowering ----------------

;; Same-length products of slices, the two bases free to differ:
;; (term V W A B len-form).  The anchor V is read at t, the other
;; base W at t+d, so a mixed pair like (ps, y) is the build-P family
;; of the covariance kernel just as (ps, ps) is its build-S.  What
;; stands under a test is no term: its window is one of V only where
;; the test says so, and a table has all of them; nor is one of a
;; variable that E binds, which means nothing where the table is made.
;;[ja] 条件の下にある和は対象にしない。窓が配列の中にあるのは条件が成り立つときだけで、表にはすべての座標の分を
;;[ja] 作るため。e の中で束縛される変数を使う和も、表を作る場所ではその変数がないので対象にしない。
(define (lag-terms e)
  (define bound (binders e))
  (let go ([e e])
    (match e
      [`(array-sum (* (slice ,(? symbol? v) ,a1 ,a2)
                      (slice ,(? symbol? w) ,b1 ,b2)))
       (let ([la1 (linear a1)] [la2 (linear a2)]
             [lb1 (linear b1)] [lb2 (linear b2)])
         (if (and la1 la2 lb1 lb2
                  (equal? (lin-sub la2 la1) (lin-sub lb2 lb1))
                  (set-empty? (set-intersect (free-symbols e) bound)))
             (list (list e v w a1 b1 (lin-sub la2 la1)))
             '()))]
      [(? may-not-run?) '()]
      [(? list?) (append-map go e)]
      [_ '()])))

;; Lower every lag term of EXPR against one table.  base-exts maps the
;; base array to its extent, coord-exts each loop coordinate to its
;; extent.  Returns (list decl build rewritten) or #f: decl is the
;; with-arrays entry for the table, build the statement that fills it,
;; rewritten the expression with every fold a two-point difference.
;; COUNTED are the names of numbers that are never negative.
(define (lag-lower expr base-exts coord-exts [counted (list->seteq (flatten (list base-exts coord-exts)))])
  (define terms (lag-terms expr))
  (and (pair? terms)
       (let ([pairs (remove-duplicates
                     (map (lambda (t) (cons (cadr t) (caddr t))) terms))])
         (and (= 1 (length pairs))
              (assq (caar pairs) base-exts)
              (assq (cdar pairs) base-exts)
              (let* ([V (caar pairs)]
                     [W (cdar pairs)]
                     [N (cdr (assq V base-exts))]
                     [NW (cdr (assq W base-exts))]
                     [Ds (for/list ([t terms])
                           (lin-sub (or (linear (list-ref t 4)) (lin-const 0))
                                    (or (linear (list-ref t 3)) (lin-const 0))))]
                     [ivs (for/list ([D Ds])
                            (let-values ([(lo hi) (lin-interval D coord-exts)])
                              (and lo (cons lo hi))))])
                (and (andmap values ivs)
                     (andmap (lambda (t) (linear (list-ref t 3))) terms)
                     (let* ([extents (list* N NW (map cdr coord-exts))]
                            [lo (lin-min* (map car ivs) extents)]
                            [hi (lin-max* (map cdr ivs) extents)])
                       (and lo hi
                            (let* ([lags (lin->expr
                                          (lin-add (lin-sub hi lo)
                                                   (lin-const 1)))]
                                   [cs (gensym 'cs)]
                                   [dd (gensym 'dd)]
                                   [tt (gensym 't)]
                                   [d (lin->expr
                                       (lin-add (lin-of-sym dd) lo))]
                                   [coord-keys (map car coord-exts)]
                                   ;; One compact table per term, indexed
                                   ;; by the term's own coordinates; the
                                   ;; full prefix row never exists.  Each
                                   ;; entry takes the two-point difference
                                   ;; straight off the streamed row, which
                                   ;; is the array contraction of the lag
                                   ;; axis: consumption happens inside the
                                   ;; row's own iteration, so one O(n)
                                   ;; buffer serves every lag.
                                   [infos
                                    (for/list ([t terms] [D Ds])
                                      (let* ([DDl (lin-sub D lo)]
                                             [a1l (linear (list-ref t 3))]
                                             [vars (sort (remove-duplicates
                                                          (filter (lambda (v)
                                                                    (memq v coord-keys))
                                                                  (append (map car (cdr DDl))
                                                                          (map car (cdr a1l)))))
                                                         symbol<?)]
                                             [dd-vars (filter (lambda (v)
                                                                (not (zero? (lin-coef DDl v))))
                                                              vars)]
                                             [solve (findf (lambda (v)
                                                             (memq (lin-coef DDl v) '(1 -1)))
                                                           dd-vars)])
                                        (and (or (null? dd-vars) solve)
                                             (list (gensym 'sf) vars DDl solve))))]
                                   [ok (andmap values infos)])
                              (and ok
                                   (let* ([captures
                                           (for/list ([t terms] [D Ds] [info infos])
                                             (match-define (list site _ _ a1 b1 len) t)
                                             (match-define (list ef vars DDl solve) info)
                                             (define colB
                                               (lin->expr (lin-add (linear a1) len)))
                                             (define write
                                               `(array-set! ,ef
                                                            ,@(if (null? vars) '(0) vars)
                                                            ,(window-sum (lambda (i) `(array-ref ,cs ,i)) a1 colB counted)))
                                             (define core
                                               (if solve
                                                   ;; the row determines this
                                                   ;; coordinate; the rest loop
                                                   (let* ([coef (lin-coef DDl solve)]
                                                          [zl (lin-scale
                                                               (lin-sub (lin-of-sym dd)
                                                                        (lin-drop DDl solve))
                                                               coef)]
                                                          [ext (cdr (assq solve coord-exts))])
                                                     `(let ((,solve ,(lin->expr zl)))
                                                        (if (< ,solve 0)
                                                            0
                                                            (if (< ,solve ,ext)
                                                                ,write
                                                                0))))
                                                   `(if (= ,dd ,(lin->expr DDl))
                                                        ,write
                                                        0)))
                                             (for/fold ([e core])
                                                       ([v (reverse
                                                            (filter (lambda (v)
                                                                      (not (eq? v solve)))
                                                                    vars))])
                                               `(range-for (,v ,(cdr (assq v coord-exts)))
                                                  ,e)))]
                                          [build
                                           `(range-for (,dd ,lags)
                                              (begin
                                                (array-set! ,cs 0 0.0)
                                                (range-for (,tt ,N)
                                                  (array-set! ,cs (+ ,tt 1)
                                                    (+ (array-ref ,cs ,tt)
                                                       (if (< (+ ,tt ,d) 0)
                                                           0.0
                                                           (if (< (+ ,tt ,d) ,NW)
                                                               (* (vector-ref ,V ,tt)
                                                                  (vector-ref ,W (+ ,tt ,d)))
                                                               0.0)))))
                                                ,@captures))]
                                          [rewritten
                                           (for/fold ([e expr]) ([t terms] [info infos])
                                             (match-define (list ef vars _ _) info)
                                             (subst (car t)
                                                    `(array-ref ,ef
                                                                ,@(if (null? vars)
                                                                      '(0)
                                                                      vars))
                                                    e))]
                                          [decls
                                           (cons (list cs (list `(+ ,N 1)))
                                                 (for/list ([info infos])
                                                   (match-define (list ef vars _ _) info)
                                                   (list ef
                                                         (if (null? vars)
                                                             '(1)
                                                             (for/list ([v vars])
                                                               (cdr (assq v coord-exts)))))))])
                                     (list decls build rewritten))))))))))))
