#lang racket
;;;; Range folds as table reads (by default; --plain off, -I NAME narrows).
;;;;
;;;; A range fold is the fold, under a group's add, of the elements of a
;;;; vector -- or of a vector of vectors, at any depth -- over one
;;;; half-open range per axis:
;;;;
;;;;   (let ((acc Z))
;;;;     (do ((r R0 (+ r 1))) ((>= r R1))
;;;;       (let ((row (vector-ref m r)))
;;;;         (do ((c C0 (+ c 1))) ((>= c C1))
;;;;           (let ((x (vector-ref row c)))
;;;;             (set! acc (ADD acc x))))))
;;;;     acc)
;;;;
;;;; which is what (for*/sum ((row (in-vector m R0 R1)) (x (in-vector row
;;;; C0 C1))) x) and the for/sum+ forms expand to (array-macros.scm), and
;;;; what the same loops written by hand look like; = for >= in the tests
;;;; and (vector-ref row c) in place of the innermost let are the same
;;;; shape, and so is a subscript K + D or D - K, read as the range it
;;;; covers -- (for/sum ((a (in-range w))) (vector-ref ps (- c a))) folds
;;;; ps over [c-w+1, c+1).  Every spelling is first raised to one sum form
;;;; (see "raising" below), so a row read in place, the loops in another
;;;; order, (+ x acc) and a program's own macros over these forms are the
;;;; same fold.  When the array is not written in a loop around the fold, the
;;;; fold is a read of one table: T, the folds from the origin, formed once
;;;; before the loop, and the box's fold by inclusion-exclusion over its
;;;; 2^k corners, k the rank -- for k = 2,
;;;;
;;;;   (SUB (ADD T[R1][C1] T[R0][C0]) (ADD T[R0][C1] T[R1][C0]))
;;;;
;;;; which needs the subtraction: the fold must be a group's, not merely a
;;;; monoid's.  Which adds are: + (with 0 or 0.0), and a function of the
;;;; program that adds componentwise --
;;;;
;;;;   (define (v+ a b) (vector (+ (vector-ref a 0) (vector-ref b 0))
;;;;                            (+ (vector-ref a 1) (vector-ref b 1))))
;;;;
;;;; each component a group's add over the same position of both
;;;; arguments (so m+ over v+ is one too) -- whose zero is the vector of
;;;; the components' zeros.  Its subtraction is the same function with
;;;; each component's add replaced by that add's subtraction, written
;;;; into the program as v+-inverse.
;;;;
;;;; A function whose body is a range fold over one of its parameters (the
;;;; rect-sum of the README) is a kernel: a call of it, from a loop that
;;;; does not write the array passed, is a table read the same way, the
;;;; arguments bound once.
;;;;
;;;; Where the table goes: before the outermost loop around the fold
;;;; that neither binds the array's name nor changes the array, by whatever
;;;; name and in whatever function it calls (may-change?, vector-flow.scm).  A
;;;; fold in no such loop is left alone: one fold costs what forming the
;;;; table costs.  The folds of one array under one add before one loop share
;;;; a table.
;;;;
;;;; How often: forming a table costs as much as adding each of the
;;;; array's elements up several times (pays).  By default a fold is
;;;; rewritten only when every loop from it out to the table's counts -- a
;;;; do over K from LO by 1 until K + D reaches HI, no bound seeing a name
;;;; bound inside the table's loop -- and it is known there, too, how much
;;;; a box holds: its bounds' differences, as linear forms, where a name
;;;; bound inside the loop is what it is half way through (typical).  The
;;;; rows of a matrix are left alone, boxes side by side whose elements are
;;;; added once (side-by-side?), and those of a sparse one, from one row
;;;; pointer to the next.  The table is formed only when the product of
;;;; the counts and the size is large enough; otherwise it has no elements,
;;;; so every box falls back on the loops: one code path, no slower than
;;;; the loops but for the guard.  An array named in -I is rewritten even
;;;; where its loops do not count.  A table of integers under + is int64
;;;; (int64-elements): its prefix sums outgrow the elements.
;;;;
;;;; The read is guarded: a box outside the table (or a range with lo >
;;;; hi, which the loops fold to Z) takes the loops as written, so the
;;;; table's extents -- the shortest row at each depth -- never change
;;;; what a ragged array folds to.  What the table changes is the order
;;;; of the additions: exact for integers, rounding-level for doubles.

(require racket/match
         (only-in (file "sexp-walk.scm") plus minus subst unit-offset)
         (only-in (file "rewrite-cost.scm") expr->poly)
         (only-in (file "scope.scm") defined-names)
         (only-in (file "write-analysis.scm") compute-param-liveness! ends-at)
         (only-in (file "vector-flow.scm") follow-vectors! may-change?))

(provide lower-range-folds)

;; ---- shapes ----

(define (simple? e)
  (or (symbol? e) (number? e)
      (and (pair? e) (memq (car e) '(+ - * quotient vector-length vector-ref))
           (andmap simple? (cdr e)))))

(define (mentions? e names)
  (cond [(symbol? e) (and (memq e names) #t)]
        [(pair? e) (or (mentions? (car e) names) (mentions? (cdr e) names))]
        [else #f]))


;; The range of IX = S*K + D as K runs over [LO, HI): (LO' HI').
(define (index-range ix k lo hi)
  (match (unit-offset ix k)
    [(cons 1 d) (list (plus lo d) (plus hi d))]
    [(cons -1 d) (list (plus (minus d hi) 1) (plus (minus d lo) 1))]
    [_ #f]))

;; ---- raising: loops to the one sum form ----
;;
;; Every spelling of a range fold -- loops written by hand, for*/sum and
;; for/sum+ as they expand, a program's own macros as they expand -- is
;; first raised to one form,
;;
;;   (%range-fold ADD Z V ((LO HI) ..) ORIG)
;;
;; the fold under ADD from Z of V's elements over one half-open range per
;; axis, ORIG the code it was raised from.  The rewrite below looks at
;; this form only; a fold it leaves alone is put back as ORIG, and ORIG is
;; also the fallback of a guarded read, so the loops run as written.
;;
;; What raises: (let ((ACC Z)) NEST ACC), NEST counting do loops (K from
;; LO by 1 until K >= HI, = HI or > HI), each body the next loop, a
;; (begin X) of one form, or a (let ((X R)) ..) binding X to an element
;; read R, down to (set! ACC (ADD ACC E)) -- or (set! ACC (+ E ACC)).
;; With the bindings put back in, E must be a chain of vector-refs
;; (vector-ref .. (vector-ref V I1) .. Ik), one per loop, each Ij the
;; counter of exactly one loop plus or minus an offset (so the loops may
;; come in any order and a row may be bound by a let or read in place),
;; and no bound, offset or Z may see the loops' own names.  A sum of sums
;; -- E itself such a fold under the same add from the same zero, as
;; nested for/sum or nested accumulating do loops write it -- is one sum
;; over all the loops, so long as the inner bounds do not see the outer
;; counters (a box, not a triangle); its ORIG is then the same sums put
;; back as one let of loops (flat-nest), in the same order.

;; (vector-ref .. (vector-ref V I1) .. Ik) as (V I1 .. Ik), or #f
(define (ref-chain e)
  (match e
    [`(vector-ref ,s ,ix)
     (cond [(symbol? s) (list s ix)]
           [(ref-chain s) => (lambda (c) (append c (list ix)))]
           [else #f])]
    [_ #f]))

;; NEST down to the accumulation: (loops binds E ADD accs), loops ((K LO
;; HI) ..) outermost first, binds ((X . R) ..) innermost first, accs the
;; accumulators passed through; or #f.  Z is the outermost zero.  A sum
;; of sums -- E itself (let ((ACC2 Z)) NEST2 ACC2) under the same add,
;; perhaps inside (let () ..) as for/sum writes it -- is one sum over
;; both nests: the inner nest is collected on into the same loops.
(define (collect-nest e acc loops binds z)
  (define (done E ADD)
    (or (inner-sum E ADD z loops binds acc)
        (list loops binds E ADD (list acc))))
  (match e
    [`(do ((,K ,LO (+ ,K2 1))) (,(app ends-at `(,(and T (or '>= '= '>)) ,K3 ,HI0))) ,BODY)
     #:when (and (symbol? K) (eq? K K2) (eq? K K3) (not (eq? K acc)))
     (collect-nest BODY acc
                   (append loops (list (list K LO (if (eq? T '>) (plus HI0 1) HI0))))
                   binds z)]
    [`(do ((,K ,LO (+ 1 ,K2))) ,TEST ,BODY)
     (collect-nest `(do ((,K ,LO (+ ,K2 1))) ,TEST ,BODY) acc loops binds z)]
    [`(begin ,X) (collect-nest X acc loops binds z)]
    [`(let ((,X ,R)) ,INNER)
     #:when (and (symbol? X) (not (eq? X acc)) (pair? loops)
                 (ref-chain (resolve R binds)))
     (collect-nest INNER acc loops (cons (cons X (resolve R binds)) binds) z)]
    [`(set! ,A (,ADD ,A2 ,E))
     #:when (and (pair? loops) (eq? A acc) (eq? A2 acc) (symbol? ADD)
                 (not (mentions? E (list acc))))
     (done E ADD)]
    [`(set! ,A (+ ,E ,A2))
     #:when (and (pair? loops) (eq? A acc) (eq? A2 acc)
                 (not (mentions? E (list acc))))
     (done E '+)]
    [_ #f]))

;; the zero of the inner sum is the outer one's: the same expression, or
;; under + any numeric zero (0 inside 0.0)
(define (same-zero? add z1 z2)
  (or (equal? z1 z2)
      (and (eq? add '+) (number? z1) (number? z2) (zero? z1) (zero? z2))))

;; E a sum of the same ADD from the same zero, collected on into LOOPS
(define (inner-sum E add z loops binds acc)
  (match E
    [`(let () ,X) (inner-sum X add z loops binds acc)]
    [`(begin ,X) (inner-sum X add z loops binds acc)]
    [`(let ((,ACC2 ,Z2)) ,NEST2 ,ACC3)
     #:when (and (symbol? ACC2) (eq? ACC2 ACC3) (not (eq? ACC2 acc))
                 (same-zero? add z Z2))
     (match (collect-nest NEST2 ACC2 loops binds z)
       [(list ls bs e2 add2 accs)
        #:when (and (eq? add2 add) (> (length ls) (length loops))
                    (not (mentions? e2 (list acc))))
        (list ls bs e2 add (cons acc accs))]
       [_ #f])]
    [_ #f]))

;; E with the row bindings put back in, each in the names from around the nest: a name may be given to an
;; element of an array of that name, (let ((v (vector-ref v i))) ..)
;;[ja] 行に付けた名前を元の式に戻す。binds の値は、入れ子の外の名前だけで書いてある。(let ((v (vector-ref v i))) ..) のように、
;;[ja] 配列と同じ名前が要素に付くこともあるので、置き換えた結果をもう一度置き換えてはいけない。
(define (resolve e binds)
  (match e
    [(? symbol?) (cond [(assq e binds) => cdr] [else e])]
    [`(vector-ref ,s ,ix) `(vector-ref ,(resolve s binds) ,ix)]
    [_ e]))

;; The range fold E, as (V axes ADD Z) with axes ((LO HI) ..), or #f.
(define (raise-fold e)
  (match e
    [`(let ((,ACC ,Z)) ,NEST ,ACC2)
     #:when (and (symbol? ACC) (eq? ACC ACC2))
     (match (collect-nest NEST ACC '() '() Z)
       [(list loops binds E ADD accs)
        (define chain (ref-chain (resolve E binds)))
        (define ks (map car loops))
        (define inner (append accs ks (map car binds)))
        (and chain
             (let ([v (car chain)] [ixs (cdr chain)])
               (and (= (length ixs) (length loops))
                    (not (memq v (append accs ks)))
                    (not (memq ADD (cons v inner)))
                    (not (mentions? Z inner))
                    (andmap (lambda (l) (and (simple? (cadr l)) (simple? (caddr l))
                                             (not (mentions? (cadr l) inner))
                                             (not (mentions? (caddr l) inner))))
                            loops)
                    ;; each subscript the counter of its own loop, offset
                    (let ([axes
                           (for/list ([ix ixs])
                             (define own (filter (lambda (l) (mentions? ix (list (car l)))) loops))
                             (and (= (length own) 1)
                                  (not (mentions? ix (remq (car (car own)) inner)))
                                  (cons (car (car own))
                                        (index-range ix (car (car own))
                                                     (cadr (car own)) (caddr (car own))))))])
                      (and (andmap (lambda (a) (and a (cdr a))) axes)
                           (= (length (remove-duplicates (map car axes))) (length axes))
                           (= (length (remove-duplicates ks)) (length ks))
                           (list v (map cdr axes) ADD Z
                                 ;; a sum of sums falls back on the same
                                 ;; sums as one let of loops (flat-nest)
                                 (if (null? (cdr accs))
                                     e
                                     (flat-nest ACC Z ADD v ixs loops))))))))]
       [_ #f])]
    [_ #f]))

;; A sum of sums put back as statements: one counting loop per level,
;; each inner level summing into a partial of its own that the level
;; above adds in -- the order of the nested sums, so the same rounding.
;; The partials are all bound by the one outer let and reset by set!, so
;; the nest is one let of loops.  The element is read through the whole
;; chain: a row bound by a let would be a copy in C++.
(define (flat-nest acc z add v ixs loops)
  (define elem (for/fold ([e v]) ([ix ixs]) `(vector-ref ,e ,ix)))
  (define n (length loops))
  (define (part i) (if (= i 0) acc (string->symbol (format "~a-part~a" acc i))))
  (define (level i)
    (let ([l (list-ref loops i)] [a (part i)])
      `(do ((,(car l) ,(cadr l) (+ ,(car l) 1))) ((>= ,(car l) ,(caddr l)))
         ,@(if (= i (- n 1))
               `((set! ,a (,add ,a ,elem)))
               `((set! ,(part (+ i 1)) ,z)
                 ,(level (+ i 1))
                 (set! ,a (,add ,a ,(part (+ i 1)))))))))
  `(let ,(for/list ([i n]) `(,(part i) ,z)) ,(level 0) ,acc))

;; every range fold of E raised to (%range-fold ADD Z V axes ORIG)
(define (raise-range-folds e)
  (cond [(not (pair? e)) e]
        [(eq? (car e) 'quote) e]
        [(raise-fold e)
         => (lambda (rf) `(%range-fold ,(caddr rf) ,(cadddr rf) ,(car rf) ,(cadr rf)
                                       ,(list-ref rf 4)))]
        [else (let walk ([g e])
                (cond [(pair? g) (cons (raise-range-folds (car g)) (walk (cdr g)))]
                      [else g]))]))

;; and back: every %range-fold left is its ORIG
(define (strip-range-folds e)
  (cond [(not (pair? e)) e]
        [(eq? (car e) 'quote) e]
        [(eq? (car e) '%range-fold) (list-ref e 5)]
        [else (let walk ([g e])
                (cond [(pair? g) (cons (strip-range-folds (car g)) (walk (cdr g)))]
                      [else g]))]))

;; The raised fold E, as (V axes ADD Z), or #f.
(define (match-range-fold e)
  (match e
    [`(%range-fold ,ADD ,Z ,V ,AXES ,_) (list V AXES ADD Z)]
    [_ #f]))

(define (range-fold-orig e) (list-ref e 5))

;; ---- groups ----

;; The subtraction of ADD with zero Z, as (values SUB new-defs), or (values
;; #f '()).  DEFS: name -> define form.
(define (group-sub add z defs)
  (cond
    [(eq? add '+)
     (if (and (number? z) (zero? z)) (values '- '()) (values #f '()))]
    [(hash-ref defs add #f)
     => (lambda (d)
          (match d
            [`(define (,_ ,A ,B) (vector ,cs ...))
             #:when (and (symbol? A) (symbol? B) (not (eq? A B)) (pair? cs))
             (match z
               [`(vector ,zs ...)
                #:when (= (length zs) (length cs))
                (let loop ([cs cs] [zs zs] [i 0] [subs '()] [extra '()])
                  (if (null? cs)
                      (let ([name (string->symbol (format "~a-inverse" add))])
                        (values name
                                (cons `(define (,name ,A ,B) (vector ,@(reverse subs)))
                                      extra)))
                      (match (car cs)
                        [`(,G (vector-ref ,A2 ,I) (vector-ref ,B2 ,I2))
                         #:when (and (eq? A2 A) (eq? B2 B) (eqv? I i) (eqv? I2 i) (symbol? G))
                         (let-values ([(gs gx) (group-sub G (car zs) defs)])
                           (if gs
                               (loop (cdr cs) (cdr zs) (+ i 1)
                                     (cons `(,gs (vector-ref ,A ,i) (vector-ref ,B ,i)) subs)
                                     (append gx extra))
                               (values #f '())))]
                        [_ (values #f '())])))]
               [_ (values #f '())])]
            [_ (values #f '())]))]
    [else (values #f '())]))

;; ---- the helpers written into the program ----

(define (vref* t is) (for/fold ([e t]) ([i is]) `(vector-ref ,e ,i)))
(define (vset* t is v) `(vector-set! ,(vref* t (drop-right is 1)) ,(last is) ,v))
;; nested counting loops, VARS from LOS to HIS (exclusive)
(define (loops vars los his body)
  (if (null? vars) body
      `(do ((,(car vars) ,(car los) (+ ,(car vars) 1))) ((>= ,(car vars) ,(car his)))
         ,(loops (cdr vars) (cdr los) (cdr his) body))))

;; The table, inline before the loop (in place, so inference types it
;; from V's own type -- a helper function would be typed once, by
;; itself, its element type defaulting): TAB[i1+1]..[ik+1] the fold of V
;; over [0,i1] x .. x [0,ik], Z on every face at index 0, the extents
;; the shortest row at each depth.  INNER is the loop, in TAB's scope.
;; FRESH makes the names, so none can capture one of the loop's.
(define (build-code v tab k add z inner fresh guard)
  (define ns (for/list ([d k]) (fresh 'rangefold-n)))
  (define on (fresh 'rangefold-on))
  (define is (for/list ([d k]) (fresh 'rangefold-i)))
  ;; every row fresh: (make-vector n row) shares one row in Scheme
  (define (proto d)
    (if (= d k) z `(make-vector (+ ,(list-ref ns d) 1) ,(proto (+ d 1)))))
  (define fresh-rows
    (for/list ([d (- k 1)])
      (let ([js (take is (+ d 1))])
        (loops js (make-list (+ d 1) 0) (map (lambda (n) `(+ ,n 1)) (take ns (+ d 1)))
               (vset* tab js (proto (+ d 1)))))))
  (define copy
    (loops is (make-list k 0) ns
           (vset* tab (map (lambda (i) `(+ ,i 1)) is) (vref* v is))))
  (define passes
    (for/list ([d k])
      (loops is (make-list k 1) (map (lambda (n) `(+ ,n 1)) ns)
             (vset* tab is `(,add ,(vref* tab (list-set is d `(- ,(list-ref is d) 1)))
                                  ,(vref* tab is))))))
  ;; GUARD (of the extents) false: every extent -1, a table without
  ;; an element (nothing is allocated for it), which no box fits
  (define body
    (let ([b `(let ((,tab ,(proto 0))) ,@fresh-rows ,copy ,@passes ,inner)])
      (if guard
          `(let ((,on ,(guard ns)))
             ,@(for/list ([n ns]) `(set! ,n (if ,on ,n -1)))
             ,b)
          b)))
  ;; n1 = (vector-length v); each deeper extent the minimum over the
  ;; rows above it, 0 when there are none
  (for/foldr ([inner body]) ([d k])
    (let ([n (list-ref ns d)])
      (if (= d 0)
          `(let ((,n (vector-length ,v))) ,inner)
          (let ([outer (take ns d)] [ois (take is d)])
            `(let ((,n (if (> (* ,@outer) 0)
                           (vector-length ,(vref* v (make-list d 0)))
                           0)))
               ,(loops ois (make-list d 0) outer
                       `(set! ,n (min ,n (vector-length ,(vref* v ois)))))
               ,inner))))))

;; the box's fold, by inclusion-exclusion over its 2^k corners
(define (query-code tab k add sub ls hs)
  (define corners                       ; (even? . indices)
    (for/list ([m (expt 2 k)])
      (let ([is (for/list ([d k]) (if (bitwise-bit-set? m d) (list-ref ls d) (list-ref hs d)))])
        (cons (even? (for/sum ([d k]) (if (bitwise-bit-set? m d) 1 0))) is))))
  (define (fold-add es) (for/fold ([e (car es)]) ([x (cdr es)]) `(,add ,e ,x)))
  (define pos (map (lambda (c) (vref* tab (cdr c))) (filter car corners)))
  (define neg (map (lambda (c) (vref* tab (cdr c))) (filter (lambda (c) (not (car c))) corners)))
  `(,sub ,(fold-add pos) ,(fold-add neg)))

;; the box lies in the table
(define (fits-code tab k ls hs)
  `(and ,@(append*
           (for/list ([d k])
             (let ([ext `(- (vector-length ,(vref* tab (make-list d 0))) 1)])
               `((<= 0 ,(list-ref ls d)) (<= ,(list-ref ls d) ,(list-ref hs d))
                 (<= ,(list-ref hs d) ,ext)))))))

;; ---- how often ----

;; E as a linear form: hash term -> coefficient, the constant under 1.
(define (linear e)
  (define h (make-hash))
  (let add ([e e] [c 1])
    (match e
      [(? number?) (hash-update! h 1 (lambda (x) (+ x (* c e))) 0)]
      [`(+ ,as ...) (for ([a as]) (add a c))]
      [`(- ,a) (add a (- c))]
      [`(- ,a ,bs ...) (add a c) (for ([b bs]) (add b (- c)))]
      [`(* ,(? number? m) ,a) (add a (* c m))]
      [`(* ,a ,(? number? m)) (add a (* c m))]
      [_ (hash-update! h e (lambda (x) (+ x c)) 0)]))
  h)
;; A - B, simplified as linear forms
(define (difference a b)
  (define h (linear a))
  (for ([(t c) (linear b)]) (hash-update! h t (lambda (x) (- x c)) 0))
  (define (term t c) (if (= c 1) t `(* ,c ,t)))
  (define (sum es) (cond [(null? es) 0] [(null? (cdr es)) (car es)] [else `(+ ,@es)]))
  (define k (hash-ref h 1 0))
  ;; the positive terms (and constant) first, the negative ones taken off
  (define pos (append (for/list ([(t c) h] #:when (and (not (eqv? t 1)) (> c 0))) (term t c))
                      (if (> k 0) (list k) '())))
  (define neg (append (for/list ([(t c) h] #:when (and (not (eqv? t 1)) (< c 0))) (term t (- c)))
                      (if (< k 0) (list (- k)) '())))
  (if (null? neg) (sum pos) `(- ,(sum pos) ,@neg)))

;; (* e ..), its numbers in one and without the one-operand form; (max 0 e),
;; but for a number, and what has no minus in it: as a size that is not below 0
(define (product es)
  (match (apply * (filter number? es))
    [1 (match (filter-not number? es) ['() 1] [(list e) e] [es `(* ,@es)])]
    [k (match (filter-not number? es) ['() k] [es `(* ,k ,@es)])]))
(define (at-least-0 e) (cond [(number? e) (max 0 e)] [(mentions? e '(-)) `(max 0 ,e)] [else e]))

;; The number of times the counting loop FORM runs, or #f: a do over K
;; from LO by 1 while not K + D >= HI (or = HI, or > HI).
(define (loop-count form)
  (match form
    [`(do ((,K ,LO (+ ,K2 1))) (,(app ends-at `(,(and T (or '>= '= '>)) ,E ,HI)) ,_ ...) ,_ ...)
     #:when (and (symbol? K) (eq? K K2) (not (mentions? HI (list K))))
     (match (unit-offset E K)
       [(cons 1 d)
        (at-least-0 (difference (minus (if (eq? T '>) (plus HI 1) HI) d) LO))]
       [_ #f])]
    [_ #f]))

;; What E is half way through the loops of PATH, the frames from E out to
;; the loop that its table stands before: an index is in the middle of its
;; range, a let's variable its value.  #f where it takes more than sums and
;; products to know, like the ends of a sparse matrix's rows: it is worked
;; out before the loop, which may have no round, and then there need be no
;; such element, nothing to divide by; and a call may do something.
(define (typical e path)
  (let/ec return
    (let at ([e e] [path path])
      (match e
        [(? number?) e]
        [`(vector-length ,(? symbol? x)) #:when (not (memq x (bound-in path))) e]
        [`(quotient ,a ,(? exact-positive-integer? k)) `(quotient ,(at a path) ,k)]
        [`(,(and h (or '+ '- '* 'max 'min)) ,as ...) `(,h ,@(map (lambda (a) (at a path)) as))]
        [(? symbol? x)
         (match (memf (lambda (f) (and (eq? (car f) 'bind) (memq x (cadr f)))) path)
           [#f x]
           [(cons `(bind ,_ ,(and form (app loop-count (? values n)))) outer)
            (plus (at (cadr (caadr form)) outer) (half (at n outer)))]
           [(cons `(bind ,_ (,(and h (or 'let 'let*)) ,(? list? bs) ,_ ...)) outer) #:when (assq x bs)
            (define before (takef bs (lambda (b) (not (eq? (car b) x)))))
            (at (cadr (assq x bs)) (if (eq? h 'let*) (cons `(bind ,(map car before) (let* ,before)) outer) outer))]
           [_ (return #f)])]
        [_ (return #f)]))))
(define (half e) (if (number? e) (quotient e 2) `(quotient ,e 2)))
(define (bound-in path) (append-map (lambda (f) (if (eq? (car f) 'bind) (cadr f) '())) path))

;; Do the boxes AXES of one round of the counting loop FORM and of the next
;; lie side by side, like the rows of a matrix?
(define (side-by-side? form axes)
  (match-define `(do ((,k ,_ ,_)) ,_ ...) form)
  (for/or ([a axes])			; up to (cadr a), and then from there on, or later
    (for/and ([m (expr->poly `(- ,(cadr a) ,(subst k `(+ ,k 1) (car a))))])
      (or (zero? (cdr m)) (and (null? (car m)) (negative? (cdr m)))))))

;; How many additions for each element of an array make a table of rank K
;; pay.  (Measured, doubles at -O3, boxes that overlap against a table made
;; for them: even at 2 to 5 additions for a vector in the caches and at 6 to
;; 11 for one of 40 MB; with two axes at 9 to 20.  At one, the sums of a
;; matrix's rows, the table is 1.3 to 7 times slower.)
(define (pays k) (* 6 k))

;; ---- the pass ----

(define (bound-by e)                    ; names a form binds for its body
  (match e
    [`(do ((,xs ,_ ...) ...) ,_ ...) xs]
    [`(let ,(? symbol? n) ((,xs ,_) ...) ,es ...) (append (cons n xs) (defined-names es))]
    [`(,(or 'let 'let* 'letrec) ((,xs ,_) ...) ,es ...) (append xs (defined-names es))]
    [`(lambda ,ps ,es ...) (append (if (list? ps) ps '()) (defined-names es))]
    [_ '()]))

(define (loop-form? e)
  (match e
    [`(do ,_ ...) #t]
    [`(let ,(? symbol?) ,_ ...) #t]
    [_ #f]))

;; PROG is (begin form ..).  HINTED? takes an array name and a rank.
;; COUNTED?: a fold is rewritten only where the loops between it and its
;; table count -- each a do over K from LO by 1 to a bound, none of the
;; bounds seeing a name bound inside the table's loop -- and the size of
;; the fold's box is known (typical); then the table is formed only when,
;; before the loop, the folds are seen to add enough for it (pays).
;; Otherwise (names given) a fold whose loops do not count is rewritten
;; without that check, and one whose box is not known with no more than 5
;; folds asked for.  Returns the program, the folds rewritten and the
;; names of the tables under +.
(define (lower-range-folds prog hinted? [counted? #f])
  (define forms (map raise-range-folds
                     (if (and (pair? prog) (eq? (car prog) 'begin)) (cdr prog) (list prog))))
  (define defs
    (for/hasheq ([f forms] #:when (match f [`(define (,(? symbol?) ,_ ...) ,_ ...) #t] [_ #f]))
      (values (caadr f) f)))
  (when (mentions? forms '(%range-fold))
    (compute-param-liveness! prog)
    (follow-vectors! prog))
  ;; kernels: name -> (params vparam-index axes add z)
  (define kernels
    (for*/hasheq ([(f d) defs]
                  [m (in-value (match d
                                 [`(define (,_ ,ps ...) ,body) (cons ps (match-range-fold body))]
                                 [_ #f]))]
                  #:when (and m (cdr m) (memq (car (cdr m)) (car m))
                              (andmap symbol? (car m))))
      (let ([ps (car m)] [rf (cdr m)])
        (values f (list ps (index-of ps (car rf)) (cadr rf) (caddr rf) (cadddr rf))))))
  (define helpers (make-hash))          ; key -> define form, in order
  (define helper-order '())
  (define (helper! key mk)
    (hash-ref helpers key
              (lambda ()
                (let ([d (mk)])
                  (hash-set! helpers key d)
                  (set! helper-order (append helper-order (list d)))
                  d))))
  (define counter 0)
  (define (fresh base) (set! counter (+ counter 1))
    (string->symbol (format "~a~a" base counter)))
  (define rewritten '())
  (define tables '())
  (define current-fn 'main)

  ;; A site: the array V, axes, add, zero, and the expression to fall
  ;; back on; returns the guarded read or #f.  PATH: frames from the
  ;; site outwards, each (bind names form) or (loop form tables-box).
  (define (site->read v axes add z fallback path wrap)
    (define k (length axes))
    (define-values (sub extra) (group-sub add z defs))
    (define target
      (and sub (hinted? v k)
           (let scan ([path path] [best #f])
             (match path
               ['() best]
               [(cons `(bind ,names ,_) rest)
                (if (memq v names) best (scan rest best))]
               [(cons `(loop ,form ,box) rest)
                (if (may-change? (strip-range-folds form) v current-fn) best (scan rest (car path)))]))))
    ;; the frames from the fold out to the target's loop, the names bound
    ;; there, and each loop with the number of times it runs
    (define between (if target (append (takef path (lambda (f) (not (eq? f target)))) (list target)) '()))
    (define inside (bound-in between))
    (define rounds
      (for/list ([f (reverse between)] #:when (eq? (car f) 'loop))
        (define n (loop-count (cadr f)))
        (cons (cadr f) (and n (not (mentions? n inside)) (typical n '())))))
    (define trips (and (andmap cdr rounds) (product (map cdr rounds))))
    (define size                        ; how much a box holds
      (let ([ds (map (lambda (a) (typical (difference (cadr a) (car a)) between)) axes)])
        (and (andmap values ds) (product (map at-least-0 ds)))))
    ;; the most times that an element is added, as far as that is a number
    (define again
      (and trips (product (for/list ([r rounds]) (if (side-by-side? (car r) axes) 1 (cdr r))))))
    (define guard
      (cond [(and trips size) (lambda (ns) `(>= ,(product (list trips size)) ,(product (cons (pays k) ns))))]
            [trips (lambda (ns) `(>= ,trips 5))]
            [else #f]))
    (and target
         (or (not counted?)
             (and trips size (not (and (number? again) (< again (pays k))))))
         (let* ([box (caddr target)]
                [key (list v k add z)]
                [tab (cond [(assoc key (unbox box)) => cadr]
                           [else (let ([t (fresh 'rangefold-tab)])
                                   (set-box! box (append (unbox box) (list (list key t '()))))
                                   t)])]
                [ls (map car axes)] [hs (map cadr axes)])
           ;; the table's guards: one per fold, any of them enough; a fold
           ;; with none forms it always
           (set-box! box (for/list ([e (unbox box)])
                           (if (equal? (car e) key)
                               (list key tab (cons guard (caddr e)))
                               e)))
           ;; a + table of integers is int64: its prefix sums outgrow
           ;; the elements (componentwise adds keep their functions' types)
           (when (eq? add '+) (set! tables (cons tab tables)))
           (for ([d extra]) (helper! (list 'inverse (caadr d)) (lambda () d)))
           (set! rewritten (cons (list v k add) rewritten))
           (wrap `(if ,(fits-code tab k ls hs) ,(query-code tab k add sub ls hs) ,fallback)))))

  (define (rewrite e path)
    (cond
      [(not (pair? e)) e]
      [(eq? (car e) 'quote) e]
      [(match-range-fold e)
       => (lambda (rf)
            (or (site->read (car rf) (cadr rf) (caddr rf) (cadddr rf)
                            (range-fold-orig e) path values)
                e))]
      [(and (symbol? (car e)) (hash-ref kernels (car e) #f)
            (= (length (cdr e)) (length (car (hash-ref kernels (car e))))))
       => (lambda (_)
            (match-define (list ps vi axes add z) (hash-ref kernels (car e)))
            (define args (map (lambda (a) (rewrite a path)) (cdr e)))
            (define varg (list-ref args vi))
            ;; the arguments go into the bounds as written, so they must
            ;; be simple (no let in expression position: it would become
            ;; a functor, out of the table's scope)
            (define ren (lambda (x) (let sub ([x x])
                                      (cond [(symbol? x) (let ([i (index-of ps x)]) (if i (list-ref args i) x))]
                                            [(pair? x) (cons (sub (car x)) (sub (cdr x)))]
                                            [else x]))))
            (or (and (symbol? varg) (andmap simple? args)
                     (site->read varg (map (lambda (a) (map ren a)) axes) add z
                                 (cons (car e) args) path values))
                (cons (car e) args)))]
      [(loop-form? e)
       (let* ([box (box '())]
              [inner (cons `(bind ,(bound-by e) ,e) (cons `(loop ,e ,box) path))]
              [e2 (rewrite-children e inner)])
         (for/foldr ([inner e2]) ([t (unbox box)])
           (match-define (list (list v k add z) tab guards) t)
           (build-code v tab k add z inner fresh
                       (and (andmap values guards)
                            (lambda (ns)
                              (let ([gs (remove-duplicates (map (lambda (g) (g ns)) guards))])
                                (if (null? (cdr gs)) (car gs) `(or ,@gs))))))))]
      [else
       (let ([b (bound-by e)])
         (rewrite-children e (if (null? b) path (cons `(bind ,b ,e) path))))]))

  ;; the loop's own frame sits outside its bindings: a do's init
  ;; expressions are inside the loop form but evaluated once; they are
  ;; still rewritten, only conservatively
  (define (rewrite-children e path)
    (let walk ([g e])
      (cond [(pair? g) (cons (rewrite (car g) path) (walk (cdr g)))]
            [else g])))

  (define out
    (for/list ([f forms])
      (match f
        [`(define (,name ,ps ...) ,body ...)
         (set! current-fn name)
         `(define (,name ,@ps)
            ,@(map (lambda (b) (rewrite b (list `(bind ,ps #f)))) body))]
        [_ f])))
  ;; nothing rewritten: the program as written, but for sums of sums,
  ;; which are put back as statements either way (--plain does not get here)
  (values (if (null? rewritten)
              (if (equal? (strip-range-folds forms) (if (and (pair? prog) (eq? (car prog) 'begin)) (cdr prog) (list prog)))
                  prog
                  `(begin ,@(strip-range-folds forms)))
              (strip-range-folds `(begin ,@helper-order ,@out)))
          (reverse rewritten)
          (remove-duplicates tables)))

(module+ test
  (require rackunit)
  ;; the folds of (define (f PARAMS) BODY) that become table reads by default, and the guard of the first table
  (define (tables body)
    (define-values (out done tabs) (lower-range-folds `(begin (define (f v m ptr n w p q) ,body)) (lambda (v k) #t) #t))
    (define guards (let walk ([e out]) (match e [`(let ((,_ (>= ,a ,b))) (set! ,_ (if ,_ ,_ -1)) ,_ ...) (list `(>= ,a ,b))] [(cons a b) (append (walk a) (walk b))] [_ '()])))
    (cons (map car done) (if (pair? guards) (car guards) '())))
  (define-syntax-rule (check-tables body names guard) (check-equal? (tables 'body) (cons 'names 'guard)))
  (define-syntax-rule (check-loops body ...) (begin (check-equal? (tables 'body) '(())) ...))
  ;; windows of one length, w; boxes; a clipped window, as long as it is in the middle; the sums of all beginnings
  (check-tables (do ((i 0 (+ i 1))) ((> (+ i w) n)) (display (let ((s 0.0)) (do ((k i (+ k 1))) ((>= k (+ i w))) (set! s (+ s (vector-ref v k)))) s)))
		(v) (>= (* (max 0 (- (+ n 1) w)) w) (* 6 rangefold-n2)))
  (check-tables (do ((i 0 (+ i 1))) ((= i p))
		  (do ((j 0 (+ j 1))) ((= j q))
		    (display (let ((s 0.0)) (do ((r i (+ r 1))) ((>= r (+ i w))) (do ((c j (+ c 1))) ((>= c (+ j w))) (set! s (+ s (vector-ref (vector-ref m r) c))))) s))))
		(m) (>= (* (* p q) (* w w)) (* 12 rangefold-n2 rangefold-n3)))
  (check-tables (do ((i 0 (+ i 1))) ((= i n))
		  (let* ((lo (max 0 (- i w))) (hi (min n (+ i w))))
		    (display (let ((s 0.0)) (do ((k lo (+ k 1))) ((>= k hi)) (set! s (+ s (vector-ref v k)))) s))))
		(v) (>= (* n (max 0 (- (min n (+ (quotient n 2) w)) (max 0 (- (quotient n 2) w))))) (* 6 rangefold-n2)))
  (check-tables (do ((i 0 (+ i 1))) ((= i n)) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) s)))
		(v) (>= (* n (quotient n 2)) (* 6 rangefold-n2)))
  ;; the rows of a matrix again and again; a table is none for them one time
  (check-tables (do ((k 0 (+ k 1))) ((= k q)) (do ((i 0 (+ i 1))) ((= i p)) (display (let ((s 0.0)) (do ((j 0 (+ j 1))) ((= j w)) (set! s (+ s (vector-ref v (+ (* i w) j))))) s))))
		(v) (>= (* (* q p) w) (* 6 rangefold-n2)))
  ;; a name for the element, which may be that of the array; each name of a row stands for what it was where it was given
  (check-tables (do ((i 0 (+ i 1))) ((> (+ i w) n))
		  (display (let ((s 0.0)) (do ((k i (+ k 1))) ((>= k (+ i w))) (let ((v (vector-ref v k))) (set! s (+ s v)))) s)))
		(v) (>= (* (max 0 (- (+ n 1) w)) w) (* 6 rangefold-n2)))
  (define-syntax-rule (check-fold (sum within) ...)
    (check-equal? (list (match (raise-fold '(let ((s 0.0)) (do ((r 0 (+ r 1))) ((= r p)) within) s)) [(list v axes add z _) (list v axes add z)] [_ #f]) ...)
                  '(sum ...)))
  (check-fold ((m ((0 p) (0 q)) + 0.0) (let ((v (vector-ref m r))) (do ((c 0 (+ c 1))) ((= c q)) (set! s (+ s (vector-ref v c))))))
              ((m ((0 p) (0 q)) + 0.0) (let ((t (vector-ref m r))) (let ((m t)) (do ((c 0 (+ c 1))) ((= c q)) (let ((t (vector-ref m c))) (set! s (+ s t)))))))
              (#f (let ((r (vector-ref m r))) (do ((c 0 (+ c 1))) ((= c q)) (set! s (+ s (vector-ref r c)))))))
  ;; Loops: the rows of a matrix, in one array or in many, and of a sparse one, each number added once; five sums at most; a window
  ;; of a length that is looked up; the inner loop goes on for as long as the outer one says; the loop around does not count, or its
  ;; end is a call, which may do something; the length is defined in the loop, or has to be divided for
  (check-loops (do ((i 0 (+ i 1))) ((= i p)) (display (let ((s 0.0)) (do ((j 0 (+ j 1))) ((= j w)) (set! s (+ s (vector-ref v (+ (* i w) j))))) s)))
	       (do ((i 0 (+ i 1))) ((= i p)) (display (let ((s 0.0)) (do ((j 0 (+ j 1))) ((= j w)) (set! s (+ s (vector-ref (vector-ref m i) j)))) s)))
	       (do ((i 0 (+ i 1))) ((= i n)) (display (let ((s 0.0)) (do ((k (vector-ref ptr i) (+ k 1))) ((= k (vector-ref ptr (+ i 1)))) (set! s (+ s (vector-ref v k)))) s)))
	       (do ((i 0 (+ i 1))) ((= i 5)) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k n)) (set! s (+ s (vector-ref v k)))) s)))
	       (do ((i 0 (+ i 1))) ((= i n)) (let ((h (vector-ref ptr i))) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k h)) (set! s (+ s (vector-ref v k)))) s))))
	       (do ((i 0 (+ i 1))) ((= i n)) (do ((j 0 (+ j 1))) ((= j i)) (display (let ((s 0.0)) (do ((k j (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) s))))
	       (do ((i 0 (* 2 (+ i 1)))) ((> i n)) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) s)))
	       (do ((i 0 (+ i 1))) ((= i (rounds))) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k i)) (set! s (+ s (vector-ref v k)))) s)))
	       (do ((i 0 (+ i 1))) ((= i n)) (let () (define h (+ i 3)) (display (let ((s 0.0)) (do ((k 0 (+ k 1))) ((= k h)) (set! s (+ s (vector-ref v k)))) s))))
	       (do ((i 0 (+ i 1))) ((= i n)) (display (let ((s 0.0)) (do ((k i (+ k 1))) ((= k (+ i (quotient p q)))) (set! s (+ s (vector-ref v k)))) s)))))
