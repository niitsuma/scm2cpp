#lang racket
;;;; The representation step for the lag sums the normalization pass
;;;; exposes: (array-sum (* (slice V a ..) (slice V b ..))) depends on
;;;; its coordinates only through the shift b - a and the window, so
;;;; the whole family of such folds is answerable from one pass over
;;;; the products V[t]*V[t+d] for each lag d.  This is the
;;;; slice-sum lowering the -I machinery lacked, generalized from one
;;;; running sum to a lag-indexed family of them.
;;;;
;;;; The sum of a window is no difference of two running sums from one
;;;; end of the array: what stands before the window would be in both, and
;;;; where that is large, or there is much of it, the difference has few
;;;; digits left, and after a NaN none.  Windows of LEN elements each have one of
;;;; the places in them that are LEN apart, and a sum is what is between its
;;;; start and that place and from there to its end: two running sums, one
;;;; backwards and one forwards, that start anew at each of the places.
;;;; Nothing is in a sum but the elements of its window.
;;[ja] 窓の和を、配列の端からの累積和 2 つの差にはしない。窓より前の要素が両方に入るので、それが大きいか多ければ差に桁が残らず、
;;[ja] NaN があれば何も残らない。長さ LEN の窓は、LEN おきに取った場所のどれかを必ず含む。窓の和は、始まりからその場所までと、
;;[ja] そこから終わりまでの和である。場所ごとに 0 から始める累積和を、後ろ向きと前向きに 1 本ずつ作る。和に入るのは窓の中の要素だけになる。
;;;;
;;;; A factor may also be a vector of window sums, (windows V lo hi n), the row
;;;; of a design of moving averages.  It is a sum of slices, one for each element of
;;;; the window, so the product is a sum over pairs of them, each a lag sum,
;;;; and windows that all end, or all start, at the same place are the
;;;; running sums of that table along its axes.
;;[ja] 因子は窓の和を並べたベクタ (windows V lo hi n)、つまり移動平均の設計行列の行でもよい。窓の要素ごとのスライスの和なので、
;;[ja] 積はスライスの組ごとのラグ積和の和になる。窓の片方の端がそろっていれば、その表を軸に沿って足していったものである。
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

(require (only-in (file "sexp-walk.scm") subst tree-map)
         (only-in (file "rewrite-incremental.scm") may-not-run? free-symbols)
         (only-in (file "out-of-sight.scm") binders))

(provide lag-terms lag-lower (struct-out lowering) with-reads with-vectors (struct-out vector-of)
         never-negative? linear lin->expr lin-sub lin-min* lin-max*)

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
  (define-values (more less) (partition (lambda (p) (positive? (cdr p))) (cdr l)))
  (define acc
    (for/fold ([acc #f]) ([p (append more less)])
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

;; Is the number E never below 0, the names COUNTED not being, and the numbers POSITIVE being 1 at least?
(define (never-negative? e counted [positive '()])
  (define (certain? e) (never-negative? e counted positive))
  (define (sum-of-such? l)
    (match-define (cons c terms) l)
    (and (andmap (lambda (t) (and (positive? (cdr t)) (or (set-member? counted (car t)) (memq (car t) positive)))) terms)
         (>= (+ c (for/sum ([t terms] #:when (memq (car t) positive)) (cdr t))) 0)))
  (match e
    [`(vector-length ,_) #t]
    [`(,(or '+ '* 'quotient 'min) ,es ...) #:when (andmap certain? es) #t]
    [`(max ,es ...) (ormap certain? es)]
    [(app linear (? values l))
     (or (sum-of-such? l)
         (for/or ([p positive] #:unless (symbol? p))		; .. or what is more by one is no less than P
           (let ([p (linear p)]) (and p (sum-of-such? (lin-add (lin-sub l p) (lin-const 1)))))))]
    [_ #f]))

;; ---------------- vectors for what moves as one ----------------

;; A view whose parts all keep their distances, whatever the coordinates are, is a slice of one vector, as are
;;   y[t + w + 1] - y[t + w]     y[t + w] - m     (y[t + w] + y[t + w + 1]) / 2 - (y[t + w] + .. + y[t + w + 4]) / 5
;; for the coordinate w.  With such vectors made first there is nothing in the products that they go into but what the elements
;; are: y may be a vector of running sums, which get large, and two products of those leave little of their difference.
;; Where the distance of two parts of one V depends on the coordinates, their difference is the sum of a window of steps,
;; V[t + 1] - V[t].
;;[ja] どの座標でも互いの距離が変わらない部分だけでできた式は、1 本のベクタのスライスである(隣との差、平均を引いた値、長さの決まった
;;[ja] 移動平均どうしの差など)。先にそのベクタを作っておけば、積の中で大きな数を引き合うことがない(y が累積和なら要素はどんどん大きくなり、
;;[ja] 積どうしの差には桁が残らない)。同じ v の 2 つの場所の距離が座標によって変わるときは、1 つずつの差 v[t + 1] - v[t] の窓の和になる。

;; (NAME EXTENT T ELEMENT): the vector NAME has EXTENT elements, the one at T being ELEMENT
(struct vector-of (name extent t element))

;; E with such vectors, and the list of them.  ARRAYS are the names of all arrays, BASE-EXTS has the extents of those with one axis.
(define (with-vectors e base-exts coord-exts counted [arrays (map car base-exts)])
  (define made '())
  (define one (lin-const 1))
  ;; the vector of the (ELEMENT T), EXTENT of them, called after V
  (define (made-of v extent element)
    (define key (element 't))
    (define old (assoc key made))
    (cond [old (vector-of-name (cdr old))]
          [else (define-values (name t) (values (gensym v) (gensym 't)))
                (set! made (cons (cons key (vector-of name (lin->expr extent) t (element t))) made))
                name]))
  (define (fixed? l) (moves-not? l coord-exts))
  (define (not-before? a b) (never-negative? (lin->expr (lin-sub a b)) counted))
  (define (extent-of v) (match (assq v base-exts) [(cons _ n) (linear n)] [_ #f]))
  ;; the one of the LS that no other is less than
  (define (least ls) (findf (lambda (l) (andmap (lambda (m) (not-before? m l)) ls)) ls))
  ;; a number that is the same for all coordinates
  (define (constant? e)
    (match e
      [(? symbol?) (not (or (memq e arrays) (assq e coord-exts)))]
      [`(,(or 'vector-ref 'array-ref) ,_ ,is ...) (andmap constant? is)]
      [`(,(or 'slice 'windows 'row 'col 'sub 'scale 'array-sum 'array-dot) . ,_) #f]
      [`(,_ ,es ...) (andmap constant? es)]
      [_ #t]))
  ;; (V START LEN COUNT) for a slice, or for sums of COUNT elements of V from each of LEN places on; else #f
  (define (part e)
    (match e
      [`(slice ,(? extent-of v) ,(app linear (? values a)) ,(app linear (? values b))) (list v a (lin-sub b a) one)]
      [`(windows ,(? extent-of v) ,(app linear (? values lo)) ,(app linear (? values hi)) ,(app linear (? values n)))
       #:when (fixed? (lin-sub hi lo))
       (list v lo n (lin-sub hi lo))]
      [_ #f]))
  ;; all of them in the view E, or #f where there is something else
  (define (parts e)
    (match e
      [(app part (? values p)) (list p)]
      [(? constant?) '()]
      [`(,(or 'scale '+ '- '* '/) ,a ,b) (let ([a (parts a)] [b (parts b)]) (and a b (append a b)))]
      [_ #f]))
  ;; the view E as a slice of one vector, or #f
  (define (as-one e)
    (define ps (or (parts e) '()))
    (define start (least (map cadr ps)))
    (define (behind p) (lin-sub (cadr p) start))		; .. the start
    (define (element e t)
      (match* (e (part e))
        [(_ (and p (list v _ _ count)))
         (define place (lin-add (linear t) (behind p)))
         (if (equal? count one) `(vector-ref ,v ,(lin->expr place)) `(array-sum ,(slice-of v place count)))]
        [((? constant?) _) e]
        [(`(,op ,a ,b) _) (list (if (eq? op 'scale) '* op) (element a t) (element b t))]))
    (match ps
      [(list (list v _ len _) _ ...) #:when (and start (andmap (lambda (p) (and (fixed? (behind p)) (equal? (caddr p) len))) ps))
       (define extent (least (for/list ([p ps]) (lin-sub (lin-sub (extent-of (car p)) (behind p)) (lin-sub (cadddr p) one)))))
       (and extent (slice-of (made-of v extent (lambda (t) (element e t))) start len))]
      [_ #f]))
  ;; the sums of the steps of V from LO to HI, one of the two being fixed and HI not before LO: what V has at HI without what it has at LO
  (define (steps v lo hi len)
    (define (at t c) `(vector-ref ,v ,(lin->expr (lin-add (linear t) c))))
    (define name (made-of v (lin-sub (extent-of v) one) (lambda (t) `(- ,(at t one) ,(at t (lin-const 0))))))
    `(windows ,name ,(lin->expr lo) ,(lin->expr hi) ,(lin->expr len)))
  (define (view e)
    (match e
      [`(slice . ,_) e]
      [`(scale ,s ,a) `(scale ,s ,(view a))]
      [(app as-one (? values s)) s]
      [`(- ,(app part (list v a len (== one))) ,(app part (list v2 b len2 (== one))))
       #:when (and (eq? v v2) (equal? len len2) (or (fixed? a) (fixed? b)) (or (not-before? a b) (not-before? b a)))
       (if (not-before? a b) (steps v b a len) `(scale -1.0 ,(steps v a b len)))]
      [`(,(and op (or '+ '- '* '/)) ,a ,b) (list op (view a) (view b))]
      [_ e]))
  ;; what E binds itself means nothing where the vectors are made
  (define bound (binders e))
  (define (known? x) (set-empty? (set-intersect (free-symbols x) bound)))
  (define new
    (tree-map (lambda (x) (match x
                            [`(array-sum (* ,a ,b)) #:when (known? x) `(array-sum (* ,(view a) ,(view b)))]
                            [`(array-dot ,a ,b) #:when (known? x) `(array-dot ,(view a) ,(view b))]
                            [_ x]))
              e))
  (values new (map cdr (reverse made))))

(define (slice-of v start len) `(slice ,v ,(lin->expr start) ,(lin->expr (lin-add start len))))
;; Is L the same for all coordinates?
(define (moves-not? l coord-exts) (not (ormap (lambda (p) (assq (car p) coord-exts)) (cdr l))))

;; ---------------- the terms ----------------

;; A sum over the LEN products of V from A on with W from B on; SITE is how it is written.  The bases are
;; free to differ: a mixed pair like (ps, y) is a term of the products with a target just as
;; (ps, ps) is one of the Gram matrix.  Where a factor is a vector of window sums
;; the term is the sum of such sums for all U below COUNT, at most MOST, U being a coordinate of its own that is in
;; A, or B: SUMS has (U MOST COUNT) for each.  A, B, LEN, MOST and COUNT are linear forms.
;;[ja] v の a からと w の b からの、len 個の積の和。site は元の書き方。因子が窓の和のベクタなら、a か b に入る専用の座標 u を
;;[ja] 0 <= u < count(大きくても most)で動かして足したもの。sums はその (u most count) の並び。
(struct term (site v w a b len sums))

;; What stands under a test is no term: its window is one of V only where
;; the test says so, and a table has all of them; nor is one of a
;; variable that E binds, which means nothing where the table is made.
;; COORD-EXTS has the extent of each loop coordinate, COUNTED the names of numbers that are never negative.
;;[ja] 条件の下にある和は対象にしない。窓が配列の中にあるのは条件が成り立つときだけで、表にはすべての座標の分を
;;[ja] 作るため。e の中で束縛される変数を使う和も、表を作る場所ではその変数がないので対象にしない。
(define (lag-terms e [coord-exts '()] [counted (seteq)])
  (define bound (binders e))
  (let go ([e e])
    (match e
      [`(array-sum (* ,(app (factor coord-exts counted) (list v a len s)) ,(app (factor coord-exts counted) (list w b len2 s2))))
       (if (and (equal? len len2) (set-empty? (set-intersect (free-symbols e) bound)))
           (list (term e v w a b len (filter values (list s s2))))
           '())]
      [(? may-not-run?) '()]
      [(? list?) (append-map go e)]
      [_ '()])))

;; (BASE START LEN SUM) of a factor, SUM being #f for a slice; or #f.  The sums of windows are counted from the
;; end that is the same for all coordinates.
;;[ja] 因子の (元の配列 始まり 長さ 窓の和)。スライスなら窓の和は #f。窓の和は、どの座標でも同じ位置にあるほうの端から数える。
(define ((factor coord-exts counted) f)
  (match f
    [`(slice ,(? symbol? v) ,(app linear (? values lo)) ,(app linear (? values hi))) (list v lo (lin-sub hi lo) #f)]
    [`(windows ,(? symbol? v) ,(app linear (? values lo)) ,(app linear (? values hi)) ,(app linear (? values n)))
     (define count (lin-sub hi lo))
     (define-values (least most) (lin-interval count coord-exts))
     (define u (gensym 'u))
     (define end? (moves-not? hi coord-exts))
     (and most (never-negative? (lin->expr count) counted) (or end? (moves-not? lo coord-exts))
          (list v (if end? (lin-sub (lin-sub hi (lin-const 1)) (linear u)) (lin-add lo (linear u))) n (list u most count)))]
    [_ #f]))

;; ---------------- the lowering ----------------

;; What a fill is to have for its lag sums: the TABLES, (NAME EXTENTS), which the statement BUILD fills;
;; READS, (SITE READ SIZE) for each term: SIZE is as large as the largest of the numbers that READ has been added up from, or what
;; READ itself is where that is one sum of products; and the TESTS that must hold for BUILD to be run.
;;[ja] 表 tables、それを埋める文 build、項ごとの (元の式 表の読み 足す途中で出た数の最大の大きさ)、build を動かしてよい条件 tests。
(struct lowering (tables build reads tests))

;; E with the reads in the place of the terms
(define (with-reads e low) (for/fold ([e e]) ([r (lowering-reads low)]) (subst (car r) (cadr r) e)))

;; Lower every lag term of EXPR, or #f.  BASE-EXTS has the extent of each base array.  One compact table for each term, indexed
;; by the term's own coordinates.
(define (lag-lower expr base-exts coord-exts [counted (list->seteq (flatten (list base-exts coord-exts)))])
  (define terms (lag-terms expr coord-exts counted))
  (define coords (append coord-exts (for*/list ([t terms] [s (term-sums t)]) (cons (car s) (lin->expr (cadr s))))))
  ;; the coordinates of T, in the order of the loops
  (define (axes t) (filter (lambda (x) (ormap (lambda (l) (not (zero? (lin-coef l x)))) (list (term-a t) (term-b t) (term-len t)))) (map car coords)))
  (define names (for/list ([t terms]) (gensym 'sf)))
  ;; how long the windows are, if they all are so for all coordinates
  (define len (match (remove-duplicates (map term-len terms)) [(list (? (lambda (l) (moves-not? l coords)) l)) l] [_ #f]))
  (define one-window? (andmap (lambda (t) (one-window-a-lag? t (axes t))) terms))
  (define made
    (match (remove-duplicates (map (lambda (t) (cons (term-v t) (term-w t))) terms))
      [(list (cons (? (lambda (v) (assq v base-exts))) (? (lambda (w) (assq w base-exts)))))
       (cond [(not one-window?) (many-windows-a-lag terms names axes coords len base-exts counted)]
	     [len (direct-sums terms names axes coords len)]
	     [else #f])]
      [_ #f]))
  (and made
       (let ([ends (for/list ([t terms] [name names]) (summed-up t name (axes t) coords))]
             [tests (append (caddr made)
			    (for/list ([n (remove-duplicates (append (if len (list (lin->expr len)) '()) (map cdr coords)))] #:unless (and (number? n) (positive? n)))
			      `(< 0 ,n)))])
         (lowering (append (car made) (append-map car ends)) `(begin ,@(cadr made) ,@(append-map cadr ends)) (map caddr ends) tests))))

(define (lag-of t) (lin-sub (term-b t) (term-a t)))
;; Has T, of the coordinates XS, no second window at any lag?
(define (one-window-a-lag? t xs) (match xs ['() #t] [(list x) (not (zero? (lin-coef (lag-of t) x)))] [_ #f]))
(define (extent x coords) (cdr (assq x coords)))
(define (loops xs coords body) (for/foldr ([e body]) ([x xs]) `(range-for (,x ,(extent x coords)) ,e)))
;; where the table of T has the sum at XS: a running sum starts with 0, for a window that is empty
(define (cell t xs) (match xs ['() '(0)] [_ (for/list ([x xs]) (if (assq x (term-sums t)) `(+ ,x 1) x))]))

;; (TABLES STATEMENTS READ) for the table NAME of T.  Along the axes of its windows it becomes the table of their running sums, and another
;; one, SIZE, has the largest number that there was in each of those: what rounding has done to the sum goes by that.
;;[ja] 項 t の表 name を窓の軸に沿って累積和にする。もう 1 枚の表 size には、それぞれの累積和の途中に現れた数の大きさの最大を入れる。
;;[ja] 和に残る丸め誤差の大きさは、これで決まる。
(define (summed-up t name xs coords)
  (define sums (term-sums t))
  (define (shape xs) (match xs ['() '(1)] [_ (for/list ([x xs]) (match (assq x sums) [(list _ most _) (lin->expr (lin-add most (lin-const 1)))] [_ (extent x coords)]))]))
  (define (at-end a) `(array-ref ,a ,@(match xs ['() '(0)] [_ (for/list ([x xs]) (match (assq x sums) [(list _ _ count) (lin->expr count)] [_ x]))])))
  (define here (cell t xs))
  (define (before x) (for/list ([y xs] [i here]) (if (eq? x y) y i)))
  (define-values (size sum) (values (gensym 'size) (gensym 'sum)))
  (define (of a at) `(array-ref ,a ,@at))
  (match sums
    ['() (list (list (list name (shape xs))) '() (list (term-site t) (at-end name) `(abs ,(at-end name))))]
    [_ (list (list (list name (shape xs)) (list size (shape xs)))
             (for/list ([s sums])
               (define last (before (car s)))
               (loops xs coords
                      `(let ((,sum (+ ,(of name here) ,(of name last))))
                         (begin (array-set! ,size ,@here (max (max ,(if (eq? s (car sums)) `(abs ,(of name here)) (of size here)) ,(of size last)) (abs ,sum)))
                                (array-set! ,name ,@here ,sum)))))
             (list (term-site t) (at-end name) (at-end size)))]))

;; (TABLES STATEMENTS TESTS), the tables NAMES of the TERMS filled by a sum for each element.  That is for lags with one window each.
(define (direct-sums terms names axes coords len)
  (list '()
        (for/list ([t terms] [name names])
          (loops (axes t) coords `(array-set! ,name ,@(cell t (axes t)) (array-sum (* ,(slice-of (term-v t) (term-a t) len) ,(slice-of (term-w t) (term-b t) len))))))
        '()))

;; ... or from two running sums of each lag, FORE and BACK, which are made anew for the next one; or #f.  The windows of V
;; start at FIRST .. LAST, and all places are counted from FIRST: a window from S to E is  BACK[S] + FORE[E].
;; The places that the sums start from are, for windows of LEN elements, LAST and those LEN, 2 LEN, .. before it.  Windows of
;; several lengths (LEN is #f) have to have LAST in common, which is a test then.  BACK stays 0 at a place.
;; A product that W has no element for is in no window: the loops leave it out, and what the tables have there nobody reads.
;;[ja] ラグごとに、前向き(fore)と後ろ向き(back)の累積和を作り直しながら表を埋める。窓の始まりは first .. last で、位置はすべて first から
;;[ja] 数える。s から e までの窓の和は back[s] + fore[e]。累積和を 0 から始める場所は、窓の長さが一定(len)なら、last と、そこから len
;;[ja] ずつ手前。長さが変わる窓(len は #f)は、どれも last を含む(か、そこで終わる)ときだけで、それを条件として返す。back はその場所では 0 のまま。
;;[ja] w の外に出る積は、どの窓にも入っていない。ループはその範囲を回らず、表のその場所は誰も読まない。
(define (many-windows-a-lag terms names axes coords len base-exts counted)
  (define-values (v w) (values (term-v (car terms)) (term-w (car terms))))
  (define-values (n nw) (values (cdr (assq v base-exts)) (cdr (assq w base-exts))))
  (define known (list* n nw (map cdr coords)))
  (define (span l) (let-values ([(lo hi) (lin-interval l coords)]) (and lo (cons lo hi))))
  (define (range ls) (let ([spans (map span ls)]) (and (andmap values spans) (cons (lin-min* (map car spans) known) (lin-max* (map cdr spans) known)))))
  (define (end-of t) (lin-add (term-a t) (term-len t)))
  ;; the coordinate that a lag has a value for, whatever the others are; where it moves with none there is one lag
  (define (solved t) (findf (lambda (x) (memq (lin-coef (lag-of t) x) '(1 -1))) (axes t)))
  (define (one-lag? t) (moves-not? (lag-of t) coords))
  (match* ((range (map lag-of terms)) (range (map term-a terms)) (range (map end-of terms)))
    [((cons (? values lowest) (? values highest)) (cons (? values first) (? values last)) (cons (? values first-end) (? values last-end)))
     #:when (andmap (lambda (t) (or (solved t) (one-lag? t))) terms)
     (define-values (lag fore back r q place from to t u) (apply values (map gensym '(lag fore back r q place from to t u))))
     (define one (lin-const 1))
     (define-values (starts ends) (values (lin-sub last first) (lin-sub last-end first)))
     (define-values (starts-n ends-n) (values (lin->expr starts) (lin->expr ends)))
     (define (certain? l) (never-negative? (lin->expr l) counted))
     ;; where W begins and ends, as places at this lag, if a window could go over that by what is known here
     (define w-from (lin-scale (lin-add first (linear lag)) -1))
     (define begins (if (certain? (lin-add first lowest)) '() (list (lin->expr w-from))))
     (define stops (if (certain? (lin-sub (linear nw) (lin-add last-end highest))) '() (list (lin->expr (lin-add w-from (linear nw))))))
     (define (of op es) (match es [(list e) e] [_ (cons op es)]))
     (define (not-before . es) (of 'max (append es begins)))
     (define (not-behind e) (of 'min (cons e stops)))
     ;; the running sums from a place on to END, and from the one before START back to the greatest of ENDS
     (define (running-sum low high rounds) `(let ((,from ,low)) (let ((,to ,high)) (let ((,r 0.0)) ,rounds))))
     (define add (let ([i (lin-add first (linear t))]) `(set! ,r (+ ,r (* (vector-ref ,v ,(lin->expr i)) (vector-ref ,w ,(lin->expr (lin-add i (linear lag)))))))))
     (define (forwards start end)
       (running-sum (not-before start) (if (null? (append begins stops)) end `(max ,from ,(not-behind end)))
                    `(range-for (,t ,from ,to) (begin ,add (array-set! ,fore (+ ,t 1) ,r)))))
     (define (backwards start . ends)
       (running-sum (apply not-before ends) (not-behind start)
                    `(range-for (,u (max 0 (- ,to ,from))) (let ((,t (- (- ,to 1) ,u))) (begin ,add (array-set! ,back ,t ,r))))))
     ;; there is nothing before the place where all windows start
     (define one-start? (equal? starts (lin-const 0)))
     (define (without-back ls) (if one-start? (drop-right ls 1) ls))
     (define running
       (if (or one-start? (not len))
           (without-back (list (forwards starts-n ends-n) (backwards starts-n 0)))
           (let ([n (lin->expr len)])
             `((range-for (,q (+ (quotient ,starts-n ,n) 1))
                 (let ((,place (- ,starts-n (* ,q ,n))))
                   (begin ,(forwards place `(+ ,place ,n)) ,(backwards place 0 `(- (+ ,place 1) ,n)))))))))
     ;; the sums of the windows that T has at this lag go into its table
     (define (taken t name)
       (define-values (before after) (values `(array-ref ,back ,(lin->expr (lin-sub (term-a t) first))) `(array-ref ,fore ,(lin->expr (lin-sub (end-of t) first)))))
       (define take `(array-set! ,name ,@(cell t (axes t)) ,(if one-start? after `(+ ,before ,after))))
       (match (solved t)
         [#f (loops (axes t) coords `(if (= ,lag ,(lin->expr (lag-of t))) ,take 0))]
         [x (define value (lin-scale (lin-sub (linear lag) (lin-drop (lag-of t) x)) (lin-coef (lag-of t) x)))
            (loops (remq x (axes t)) coords
                   `(let ((,x ,(lin->expr value)))
                      (if (< ,x 0) 0 (if (< ,x ,(extent x coords)) ,take 0))))]))
     (list (without-back (list (list fore (list (lin->expr (lin-add ends one)))) (list back (list (lin->expr (lin-add starts one))))))
           (list `(range-for (,lag ,(lin->expr lowest) ,(lin->expr (lin-add highest one)))
                    (begin (%costs ,(lin->expr (if len (lin-add starts ends) ends)) ,@running) ,@(map taken terms names))))
           (if (or len (certain? (lin-sub first-end last))) '() (list `(<= ,(lin->expr last) ,(lin->expr first-end)))))]
    [(_ _ _) #f]))
