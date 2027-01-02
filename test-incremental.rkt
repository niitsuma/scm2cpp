#lang racket
;;;; The derivation check: incrementalize the naive fold-form sweep and
;;;; confirm the derived program prints exactly what the naive one does.
;;;; Both programs run through the test oracle, so the built-in array
;;;; layer expands identically for the two; the derived one must also
;;;; actually contain the hoisted Gram kernel -- otherwise "derived" was
;;;; an identity.

(require (file "rewrite-incremental.scm")
         (only-in (file "sexp-walk.scm") walk-collect))

;; the shapes that the programs below declare
(define dims '((x (p n)) (a (p n))))
(define mdims '((x (p n)) (resid (T n))))

;; the sweep of naive-kernel-arrays / the fold doorway, verbatim algebra
(define sweep
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (let ((rho (+ (array-sum (* (row x j) resid))
                       (* old (vector-ref xnorm j)))))
           (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 n)))
                          (vector-ref xnorm j))))
             (vector-set! beta j bnew)
             (array-dec! resid (scale (- bnew old) (row x j)))))))))

(define derived (incrementalize sweep 'resid dims))
(unless derived (printf "NG: derivation refused\n") (exit 1))

;; growth beyond the dot: an invariant coefficient wraps the sum, and
;; the block must memoise whole -- the shape is nothing the old
;; recogniser knew
(define sweep-scaled
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (let ((rho (+ (* 0.5 (array-sum (* (row x j) resid)))
                       (* old (vector-ref xnorm j)))))
           (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 n)))
                          (vector-ref xnorm j))))
             (vector-set! beta j bnew)
             (array-dec! resid (scale (- bnew old) (row x j)))))))))
(define derived-scaled (incrementalize sweep-scaled 'resid dims))
(unless derived-scaled
  (printf "NG: growth did not reach past the coefficient\n") (exit 1))

;; and the refusal: degree two in the scratch vector must not derive
(define sweep-nl
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((rho (array-sum (* resid resid))))
         (vector-set! beta j rho)
         (array-dec! resid (scale rho (row x j)))))))
(when (incrementalize sweep-nl 'resid dims)
  (printf "NG: a nonlinear context was accepted\n") (exit 1))

;; the linearity judgment on matrix- and tensor-shaped contexts: access
;; to the scratch tensor (a row, an element) is linear; two accesses
;; multiplied, or an index computed from it, are not
(for ([c (list (cons '(array-sum (* (row V k) w))                 1)
               (cons '(array-sum (* (row V k) (row V j)))         'nl)
               (cons '(array-ref V i j k)                         1)
               (cons '(vector-ref V (vector-ref V 0))             'nl)
               (cons '(scale (array-ref V 0 0) w)                 1)
               (cons '(scale (array-ref V 0 0) (row V j))         'nl)
               (cons '(* 0.5 (array-sum (* (row A k) (row V j)))) 1)
               (cons '(array-sum (* V V))                         'nl)
               ;; reductions under other monoids: + passes linearity
               ;; through projections, * and max do not
               (cons '(array-reduce + 0.0 (sub V 0 2 0 2))        1)
               (cons '(array-reduce + 0.0 (slice V 0 2))          1)
               (cons '(array-reduce * 1.0 (slice V 0 2))          'nl)
               (cons '(array-reduce max 0.0 w)                    0)
               ;; what has V in some of its terms only, a line but not through 0, counts under a sum; what is
               ;; divided counts before it is added up
               (cons '(- w V)                                     'affine)
               (cons '(* 2.0 (- w V))                             'affine)
               (cons '(* (- w V) V)                               'nl)
               (cons '(array-sum (* (row x j) (- w V)))           1)
               (cons '(array-sum (/ (* (row x j) V) w))           1)
               (cons '(array-sum (/ (- w V) w))                   1)
               (cons '(array-sum (/ w V))                         'nl)
               (cons '(/ (array-sum V) 2.0)                       'nl))])
  (unless (equal? (degree (car c) 'V) (cdr c))
    (printf "NG: degree misjudged ~s\n" (car c)) (exit 1)))

;; what a context moves by, and whether it moves with V or against it
;;[ja] 文脈のうち、V と一緒に動く部分と、その向き。
(for ([c '(((array-sum (* (row x j) V))             (1 . (array-sum (* (row x j) V))))
           ((array-sum (* (row x j) (- w V)))       (-1 . (array-sum (* (row x j) V))))
           ((array-sum (* (+ V 1.0) (row x j)))     (1 . (array-sum (* V (row x j)))))
           ((array-sum (* w (- (- w V))))           (1 . (array-sum (* w V))))
           ((array-sum (- w (/ V w) V))             (-1 . (array-sum (+ (/ V w) V))))
           ((array-sum (- (* w V) (+ 1.0 V)))       (1 . (array-sum (- (* w V) V)))))])
  (unless (equal? (linear-part (car c) 'V) (cadr c))
    (printf "NG: the linear part of ~s: ~s\n" (car c) (linear-part (car c) 'V)) (exit 1)))

;; .. and what it is where V is 0, which stays when V is scaled
;;[ja] V が 0 のときの値。V を定数倍しても、この分は変わらない。
(for ([c '(((array-sum (* (row x j) V))             #f)
           ((array-sum (* (row x j) (- w V)))       (array-sum (* (row x j) w)))
           ((array-sum (* (row x j) (- V w)))       (array-sum (* (row x j) (* -1.0 w))))
           ((array-sum (* (+ V 1.0) (row x j)))     (array-sum (* 1.0 (row x j))))
           ((array-sum (- w (/ V w) V u))           (array-sum (- w u)))
           ((array-sum (- V u w))                   (array-sum (* -1.0 (+ u w))))
           ((array-sum (scale 2.0 (- (- w V))))     (array-sum (scale 2.0 (* -1.0 w))))
           ((array-dot (slice (+ V w) 0 k) u)       (array-dot (slice w 0 k) u))
           ((array-sum (* u (slice V 0 k)))         #f)
           ((range-sum (i n) (* (vector-ref u i) (- (vector-ref V i) (vector-ref w i)))) (range-sum (i n) (* (vector-ref u i) (* -1.0 (vector-ref w i)))))
           ((array-reduce + 0.0 (- w V))            (array-reduce + 0.0 w))
           ((array-sum (* (row V t) u))             #f))])
  (unless (memv (degree (car c) 'V) '(1 affine)) (printf "NG: ~s has no terms of degree one\n" (car c)) (exit 1))
  (unless (equal? (rest-part (car c) 'V) (cadr c))
    (printf "NG: the part of ~s without V: ~s\n" (car c) (rest-part (car c) 'V)) (exit 1)))

;; the coordinates: what a range-for binds, over one extent that stays as it
;; is, and that means nothing else anywhere in the block
(define (coordinates-of e) (sort (hash->list (coordinates e)) symbol<? #:key car))
(for ([c '((((i . n) (j . p)) (range-for (i n) (range-for (j p) (vector-set! c j (vector-ref d i)))))
           (((j . p))         (range-for (j p) (range-for (k (+ j 1)) (f k))))   ; a triangle's inner loop
           (()                (begin (range-for (i n) (f i)) (range-for (i p) (f i))))
           (()                (begin (range-for (i n) (f i)) (let ((i 2)) (f i))))
           (()                (begin (range-for (i n) (f i)) (f i)))
           (()                (range-for (i n) (set! n (- n 1))))
           (()                (range-for (i 2 n) (f i))))])
  (unless (equal? (coordinates-of (cadr c)) (car c))
    (printf "NG: the coordinates of ~s: ~s\n" (cadr c) (coordinates-of (cadr c))) (exit 1)))

;; What the sweep has to be for the derivation: each of these is the sweep
;; above with one thing in it that would make the derived values others.
;; UPDATE is what is done to resid, AMOUNT times row j of x, and MORE runs
;; before it.
(define (sweep-with #:context [context '(array-sum (* (row x j) resid))] #:more [more '()] #:over [over 'p]
                    #:update [update '(array-dec! resid (scale (- bnew old) (row x j)))])
  `(range-for (sweep iters)
     (range-for (j ,over)
       (let ((old (vector-ref beta j)))
         (let ((bnew (* 0.5 ,context)))
           ,@more
           (vector-set! beta j bnew)
           ,update)))))
(define shapes '((x (p n)) (a (p n)) (g (p p)) (resid (n)) (beta (p)) (mean (p)) (w (n))))
(define (derives? [how '()])            ; the keywords, by the alphabet, each with what it gives
  (define given (for/list ([g (in-slice 2 how)]) g))
  (and (incrementalize (keyword-apply sweep-with (map car given) (map cadr given) '()) 'resid shapes) #t))
(unless (derives?) (printf "NG: the plain sweep is refused\n") (exit 1))
(for ([how '((#:more ((vector-set! resid 0 1.0)))                       ; resid is changed in another way
             (#:more ((array-dec! resid (scale 0.5 (row g j)))))         ; .. along directions of another length
             (#:more ((array-set! x j 0 1.0)))                           ; the matrix changes
             (#:more ((set! p (- p 1))))                                 ; the number of directions does
             (#:over q)                                                  ; the sweep has another one than x
             (#:over (- q 1))
             (#:more ((array-mul! resid w)))                             ; by more than one number
             (#:more ((array-mul! resid (vector-ref resid 0))))          ; by an element: the memo would be resid
             (#:more ((array-set! resid w)))                             ; all of it
             ;; || w - resid ||^2 asks for more than itself once resid is multiplied
             (#:context (* (array-sum (* (row x j) resid)) (array-sum (* (- w resid) (- w resid)))) #:more ((array-mul! resid 0.5)))
             (#:more ((array-set! resid (+ resid (* resid w)))))         ; each element by another number
             (#:more ((array-dec! resid (scale 0.5 w)) (vector-set! w 0 1.0))) ; .. a vector that changes
             (#:more ((array-dec! resid (scale 0.5 u))))                 ; .. one of no known shape
             (#:more ((array-dec! resid (vector-ref resid 0))))          ; by an element: the memo would be resid
             (#:update (array-dec! resid (scale (- bnew old) (row unknown j)))) ; a matrix of no known shape
             (#:context (vector-ref resid j))                            ; one element: the memo would be resid
             (#:context (+ (vector-ref beta j) (array-sum (* (row x j) resid)) (vector-ref resid 0)))
             (#:context (array-sum (* (row x j) (* resid resid))))       ; not linear
             (#:context (array-sum (* (row x j) (* w resid))) #:more ((vector-set! w 0 1.0)))    ; weights that change
             (#:context (array-sum (* (- (row x j) (vector-ref beta j)) resid)))                 ; means that do
             (#:context (array-sum (/ (row x j) (+ resid 2.0))))
             (#:update (array-dec! resid (scale (- bnew old) (* (row x j) resid))))
             (#:update (array-dec! resid (scale (- bnew old) (* (row x j) (row g j))))))]) ; of another length
  (when (derives? how)
    (printf "NG: a sweep with ~s is derived\n" how) (exit 1)))
;; ... while these go through: the context is what is linear, however it is used
(for ([how '((#:context (+ old (array-sum (* (row x j) resid))))
             (#:context (if (> j 0) (array-sum (* (row x j) resid)) 0.0))
             (#:context (- (array-sum (* (row a j) resid)) (array-sum (* (row x j) resid))))
             (#:context (* old (array-sum (* w resid))))                 ; no coordinate in what is linear
             (#:more ((display old)))
             (#:more ((array-dec! resid (scale 0.5 (row a j)))))         ; along another matrix, too
             (#:more ((array-inc! resid (scale 0.5 (row x j)))))         ; .. and there and back
             (#:more ((array-dec! resid (scale 0.5 (row x 2)))))         ; .. one with a number
             (#:over (- p 1))                                            ; not along the last
             (#:more ((array-dec! resid (scale 0.5 w))))                 ; along a vector that stays as it is
             (#:more ((array-dec! resid (* 0.125 (array-sum resid)))))   ; the same for all elements: an intercept
             (#:more ((array-inc! resid old)))
             ;; all of it times one number, which may be asked from it; the same with a step, or several, in one
             (#:more ((array-mul! resid 0.5)))
             (#:more ((array-div! resid (+ 1.0 (array-sum (* resid resid))))))
             (#:context (array-sum (* (row x j) (- w resid))) #:more ((array-mul! resid (array-sum (* (row x j) resid)))))
             (#:context (* (array-sum (* (row x j) resid)) (array-sum (* (- w resid) (- w resid)))))
             (#:more ((array-dec! resid (scale 0.5 resid))))
             (#:more ((array-set! resid (- w resid))))
             (#:more ((array-set! resid (- (scale 0.5 resid) (scale old (row a j)) (* 0.25 old)))))
             (#:more ((array-dec! resid (scale 0.5 (- (scale lam resid) (+ (row x j) (row a 0)))))))
             ;; with weights, in the product, in the update, in both; divided; what is not in them; with means
             (#:context (array-sum (* (* w (row x j)) resid)))
             (#:context (array-sum (/ (* (row x j) resid) w)))
             (#:context (array-sum (* (row x j) (* w (- w resid)))))
             (#:context (array-sum (* (- (row x j) (vector-ref mean j)) resid)) #:more ((array-set! a j 0 old)))
             (#:context (* (array-sum (* (row x j) resid)) (array-sum (* w (* resid resid)))))
             (#:update (array-dec! resid (scale (- bnew old) (* w (row x j)))))
             (#:update (array-dec! resid (* (row x j) (/ (- bnew old) w))))
             (#:update (array-dec! resid (* (- (row x j) (vector-ref mean j)) (- bnew old))))
             (#:context (array-sum (* (* w (row x j)) resid)) #:update (array-inc! resid (* (- old bnew) (* (row x j) w))))
             (#:more ((array-dec! resid (scale (array-sum (* (row x j) resid)) (row x j))))) ; by what it is itself
             (#:more ((let ((k (vector-ref w j))) (display (array-sum (* (row x k) resid)))))))]) ; an index from a table
  (unless (derives? how) (printf "NG: a sweep with ~s is refused\n" how) (exit 1)))
;; An error that rounding has made in a table may come to more beside what is right, by a factor that may be more than 1, and in
;; a sum of squares that gets small.  There, and nowhere else, the tables are made anew once in a while: in how many places?
;;[ja] 表の丸め誤差が、正しい値に比べて大きくなりうるのは、1 より大きいかもしれない数を掛ける所と、2 乗和が小さくなりうる所。
;;[ja] 表を作り直す文は、そこにだけ入る。
(define (made-anew how)
  (define given (for/list ([g (in-slice 2 how)]) g))
  (length (walk-collect (lambda (e) (match e [`(%anew resid . ,_) #t] [_ #f]))
                        (incrementalize (keyword-apply sweep-with (map car given) (map cadr given) '()) 'resid shapes))))
(for ([c '((()                                                          0)
           ((#:more ((array-mul! resid 0.5)))                           0)
           ((#:more ((array-mul! resid -1.0)))                          0)
           ((#:more ((array-div! resid 2)))                             0)
           ((#:more ((array-mul! resid 1.5)))                           1)
           ((#:more ((array-div! resid 0.5)))                           1)
           ((#:more ((array-mul! resid 0.5) (array-mul! resid old)))    1)
           ;; at each step; a factor makes the most that the sum has been larger, too
           ((#:context (* (array-sum (* (row x j) resid)) (array-dot resid resid))) 1)
           ((#:context (* (array-sum (* (row x j) resid)) (array-dot resid resid)) #:more ((array-mul! resid old))) 1)
           ((#:context (* (array-sum (* (row x j) resid)) (array-dot resid resid)) #:more ((array-dec! resid (scale 0.5 w)))) 2)
           ;; weights may be 0: the sum does not say how large resid is
           ((#:context (* (array-sum (* (row x j) resid)) (array-sum (* w resid resid))) #:more ((array-mul! resid old))) 2))])
  (unless (= (made-anew (car c)) (cadr c))
    (printf "NG: with ~s the tables are made anew in ~s places\n" (car c) (made-anew (car c))) (exit 1)))
;; Under a test nothing says that the elements of the context are there for
;; every direction, unless the shapes do; elsewhere they are if a first round
;; of the sweeps reads them.
(define (tests-of context [rounds (lambda (sweep) sweep)] [changing (seteq)])
  (define tests 'none)
  (and (incrementalize (rounds (sweep-with #:context context)) 'resid shapes #:changing changing #:only-if (lambda (ts) (set! tests ts))) tests))
(for ([c '(((array-sum (* (row x j) resid)) ())
           ((* (vector-ref d j) (array-sum (* (row x j) resid))) ((< 0 iters)))
           ((* (vector-ref w 0) (array-sum (* (row x j) resid))) ((< 0 iters)))
           ;; the factor stays where it is, and the rest is the context
           ((if (> j 0) (* (vector-ref d (- j 1)) (array-sum (* (row x j) resid))) 0.0) ()))])
  (unless (equal? (tests-of (car c)) (cadr c))
    (printf "NG: the tests for ~s: ~s\n" (car c) (tests-of (car c))) (exit 1)))
;; What says in front of a loop that it has a round: nothing has to, this, or nothing can
(for ([c '(((range-for (i n) 0) ((< 0 n)))        ((range-for (i 3) 0) ())      ((range-for (i 0) 0) #f)
           ((range-for (i 2 n) 0) ((< 2 n)))      ((range-for (i 2 5) 0) ())    ((let loop ((t 0)) 0) ())
           ((do ((t 0 (+ t 1))) ((>= t iters)) 0)                               ((not (>= 0 iters))))
           ((do ((t 0 (+ t 1))) ((not (< t iters)) t) 0)                        ((< 0 iters)))
           ((do ((t 0 (+ t 1)) (d 1.0 (* 0.5 d))) ((or (= t iters) (< d 0.001))) 0) ((not (= 0 iters))))
           ((do ((t 0 (+ t 1)) (d w (* 0.5 d))) ((not (and (< t 9) (> d tol)))) 0) ((> w tol)))
           ((do ((t 0 (+ t 1)) (go #t (> t tol))) ((not go)) 0)                 ())
           ((do ((t 9 (- t 1))) ((= t 0)) 0)                                    ())
           ((do ((t 9 (- t 1))) ((> t 0)) 0) #f)
           ((do ((t 0 (+ t 1))) ((done? t)) 0) #f)
           ((do ((t (read) (+ t 1))) ((= t 9)) 0) #f)
           ((do ((t 0 (+ t 1))) ((or (>= t 0) (> w tol))) 0) #f)
           ((if (> t 0) 1 2) #f))])
  (unless (equal? (first-round (car c)) (cadr c))
    (printf "NG: the first round of ~s: ~s\n" (car c) (first-round (car c))) (exit 1)))
;; .. where it is known what a variable is that the loop does not bind
(for ([c '((((go . #t)) ((not (>= 0 iters)))) (((go . #f)) #f) (((go . (< 0 q)) (iters . 4)) ((< 0 q))))])
  (define found (first-round '(do ((t 0 (+ t 1))) ((or (>= t iters) (not go))) (set! go #f)) (car c)))
  (unless (equal? found (cadr c)) (printf "NG: the first round with ~s: ~s\n" (car c) found) (exit 1)))
;; .. and a context that reads one element, in a loop that ends by a condition.  Where nobody can say whether that has a round
;; the element stays where it is; so it does where the test reads one, which may not be there if the loop is not come to.
(for ([c '((((t 0 (+ t 1))) (>= t iters)                                       ((not (>= 0 iters)) (< 0 q)))
           (((t 0 (+ t 1)) (d 1.0 (* 0.5 d))) (or (= t iters) (< d 0.001))      ((not (= 0 iters)) (< 0 q)))
           (((t 0 (+ t 1))) (done? t)                                           ())
           (((t 0 (+ t 1))) (> t (vector-ref w 0))                              ()))])
  (define found (tests-of '(* (vector-ref w 0) (array-sum (* (row x j) resid))) (lambda (sweep) `(do ,(car c) (,(cadr c)) (range-for (k q) ,(last sweep))))))
  (unless (equal? found (caddr c)) (printf "NG: the tests with the loop ~s: ~s\n" (cons 'do c) found) (exit 1)))
;; .. be it by a variable that a let gives a value first.  In the later rounds of a range-for that is another one.
;;[ja] 終わりの条件の変数に、ループの外の let が最初の値を与えているとき。range-for の 2 回目からは別の値になりうる。
(define (until-still sweep) `(do ((t 0 (+ t 1))) ((or (>= t iters) (not go))) (set! go #f) ,(last sweep)))
(for ([c `((,(lambda (sweep) `(let ((go #t)) ,(until-still sweep)))                    ((not (>= 0 iters))))
           (,(lambda (sweep) `(let ((go (> (vector-ref w 0) 1.0))) ,(until-still sweep))) ())
           (,(lambda (sweep) `(let ((go #t)) (range-for (u q) ,(until-still sweep))))  ())
           (,(lambda (sweep) `(range-for (u q) (let ((go #t)) ,(until-still sweep))))  ((< 0 q) (not (>= 0 iters)))))])
  (define found (tests-of '(* (vector-ref w 0) (array-sum (* (row x j) resid))) (car c) (seteq 'go)))
  (unless (equal? found (cadr c)) (printf "NG: the tests with the let of ~s: ~s\n" ((car c) '(0)) found) (exit 1)))

;; matrix scratch: T tasks share one design matrix; resid is (T n),
;; read row-wise in the context and updated row-wise by row-dec!. The
;; memo comes out two-dimensional and the Gram kernel is shared across
;; tasks. With restoration the update coefficients are summed per
;; (direction, task) in a P by T matrix as the sweeps go, and the
;; residual rows are brought current from that sum at the end.
(define msweep
  '(range-for (t T)
     (range-for (sweep iters)
       (range-for (j p)
         (let ((old (vector-ref beta (+ (* t p) j))))
           (let ((rho (+ (array-sum (* (row x j) (row resid t)))
                         (* old (vector-ref xnorm j)))))
             (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 n)))
                            (vector-ref xnorm j))))
               (vector-set! beta (+ (* t p) j) bnew)
               (row-dec! resid t (scale (- bnew old) (row x j))))))))))
(unless (incrementalize msweep 'resid mdims #:restore? #f)
  (printf "NG: matrix-scratch derivation refused\n") (exit 1))
(let ([d (incrementalize msweep 'resid mdims)])
  (unless (and d
               (pair? (walk-collect
                       (lambda (e)
                         (match e
                           [`(row-dec! resid ,t (scale (array-ref ,_ ,j ,t2) (row x ,j2)))
                            (and (eq? t t2) (eq? j j2))]
                           [_ #f]))
                       d)))
    (printf "NG: matrix shape does not restore the residual rows\n") (exit 1)))
;; A row of it may be multiplied by a number, or all of it; not a column, nor a row by another number for each element
;;[ja] 残差の 1 行、または全体なら、定数倍してもよい。列の定数倍や、要素ごとに違う数は対象にしない。
(for ([c '((#t (row-mul! resid t 0.5)) (#t (row-div! resid t 2.0)) (#t (array-mul! resid lam)) (#t (row-set! resid t (- (scale 0.5 (row resid t)) (scale old (row x j)))))
           (#f (col-mul! resid j 0.5)) (#f (col-mul! resid t 0.5)) (#f (row-mul! resid t (row x j))) (#f (array-mul! resid resid)) (#f (row-set! resid t (row x j))))])
  (define sweep (let add ([e msweep]) (match e [`(row-dec! . ,_) `(begin ,(cadr c) ,e)] [(? list?) (map add e)] [_ e])))
  (unless (eq? (car c) (and (incrementalize sweep 'resid mdims) #t))
    (printf "NG: the sweep of a matrix with ~s is ~a\n" (cadr c) (if (car c) "refused" "derived")) (exit 1)))
;; One task alone, number T: its row is a vector, and so is all that is made for it, not a table with a row for each of
;; the tasks.  The weights of that row are read before the loops only if they have a round: else there may be no such row.
;;[ja] 課題 1 つだけの掃引なら、その行はベクトルで、作る表も 1 行分。重みの行をループの前に読むのは、1 回は回るときだけ。
(let ()
  (define (sweep-of context more)
    `(range-for (sweep iters)
       (range-for (j p)
         (let ((old (vector-ref beta j)) (rho ,context))
           (let ((bnew (+ old (* 0.25 rho))))
             (vector-set! beta j bnew)
             ,@more
             (row-dec! resid t (scale (- bnew old) (row x j))))))))
  (for ([c `(((array-sum (* (row x j) (row resid t))) () () #t)
             ((array-sum (* (* (row w t) (row x j)) (row resid t))) () ((< 0 iters)) #t)
             ((array-sum (* (* (row w t) (row x j)) (row resid t))) ((row-dec! resid s (scale 0.5 (row x j)))) ((< 0 iters)) #f))])
    (match-define (list context more wanted one?) c)
    (define tests '())
    (define new (incrementalize (sweep-of context more) 'resid (append '((w (T n)) (beta (p))) mdims) #:only-if (lambda (ts) (set! tests ts))))
    (define rows (length (walk-collect (lambda (x) (eq? x 'T)) new)))
    (unless (and new (equal? tests wanted) (eq? one? (zero? rows)))
      (printf "NG: one row of a matrix, ~s: tests ~s, ~a tables with all the rows\n" context tests rows) (exit 1))))

(define (mprogram body)
  `((define (soft-threshold z g)
      (cond ((> z g) (- z g))
            ((< z (- 0.0 g)) (+ z g))
            (else 0.0)))
    (define (mlasso x beta resid xnorm lam iters n p T)
      (with-arrays ((x (p n)) (resid (T n)))
        ,@body
        0))
    (define (main)
      (let ((n 4) (p 3) (iters 3) (T 2)
            (x (vector 1.0 1.0 1.0 1.0
                       1.0 -1.0 1.0 -1.0
                       2.0 0.0 0.0 0.0))
            (beta (make-vector 6 0.0))
            (resid (vector 3.0 1.0 2.0 0.0
                           1.0 -1.0 0.0 2.0))
            (xnorm (vector 4.0 4.0 4.0))
            (lam 0.25))
        (mlasso x beta resid xnorm lam iters n p T)
        (do ((k 0 (+ k 1))) ((= k 6))
          (display (vector-ref beta k)) (display " "))
        (newline)))
    (main)))
(define m-naive (mprogram (list msweep)))
(define m-derived
  (mprogram (list (incrementalize msweep 'resid mdims #:restore? #f))))

;; the quadratic riding on the linear: the residual sum of squares
;; enters the penalty, a squared-norm read the catalog must carry --
;; the dot memo it needs is the one the linear machinery keeps anyway
(define sweep-rss
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (let ((rho (+ (array-sum (* (row x j) resid))
                       (* old (vector-ref xnorm j))))
               (rss (array-sum (* resid resid))))
           (let ((bnew (/ (soft-threshold rho
                                          (* lam (* (+ 1.0 (* 0.015625 rss))
                                                    (* 1.0 n))))
                          (vector-ref xnorm j))))
             (vector-set! beta j bnew)
             (array-dec! resid (scale (- bnew old) (row x j)))))))))
(define derived-rss (incrementalize sweep-rss 'resid dims))
(unless derived-rss
  (printf "NG: squared-norm context refused\n") (exit 1))


;; an intercept, which has a round of its own beside the coordinates: the sums of the columns are its kernel, and the
;; squared norm rides on the sum of the residual, too
;;[ja] 切片つきの掃引。切片は座標の掃引とは別に 1 回ずつ更新する。列の和が核になり、2 乗ノルムは残差の和にも乗る。
(define sweep-icpt
  `(range-for (sweep iters)
     (let ((d (* 0.25 (array-sum resid))))
       (array-dec! resid d))
     ,(last sweep-rss)))
(define derived-icpt (incrementalize sweep-icpt 'resid (cons '(resid (n)) dims)))
(unless derived-icpt (printf "NG: an intercept refused\n") (exit 1))
;; the number of the elements is the sum of ones, and no vector of those is made
(unless (and (pair? (walk-collect (lambda (e) (equal? e '(* 1.0 n))) derived-icpt)) (null? (walk-collect (lambda (e) (equal? e '(make-vector n 1.0))) derived-icpt)))
  (printf "NG: the kernel of an intercept: ~s\n" derived-icpt) (exit 1))
;; .. but for a context that needs them: the sum of some elements
(unless (pair? (walk-collect (lambda (e) (equal? e '(make-vector n 1.0)))
                             (incrementalize '(range-for (t iters) (array-dec! resid (* 0.5 (array-sum (slice resid 0 2))))) 'resid '((resid (n))))))
  (printf "NG: a part of the ones\n") (exit 1))

;; weights of the elements: in the product, divided, in the update, in the sum of squares, and the sum of what is missing;
;; a part of the residual moves by the same part of each factor
;;[ja] 要素ごとの重み。積の中、割り算、更新、2 乗和、それに w - r の形の和。残差の一部分の和は、各因子の同じ部分の積で動く。
(define sweep-weighted
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j))
             (rho (array-sum (/ (* (row x j) resid) w)))
             (missing (array-sum (* (row x j) (- w resid))))
             (part (+ (array-sum (slice resid 1 3)) (array-sum (sub resid 0 2))))
             (rss (array-sum (* w (* resid resid)))))
         (let ((bnew (+ old (* 0.03125 (- rho missing)) (* 0.0078125 (- rss part)))))
           (vector-set! beta j bnew)
           (array-dec! resid (scale (- bnew old) (* w (row x j)))))))))
(define derived-weighted (incrementalize sweep-weighted 'resid (append '((resid (n)) (w (n))) dims)))
(unless derived-weighted (printf "NG: a sweep with weights refused\n") (exit 1))

(define (program body)
  `((define (soft-threshold z g)
      (cond ((> z g) (- z g))
            ((< z (- 0.0 g)) (+ z g))
            (else 0.0)))
    (define (lasso x beta resid xnorm lam iters n p w)
      (with-arrays ((x (p n)) (resid (n)) (w (n)))
        ,@body
        0))
    (define (main)
      (let ((n 4) (p 3) (iters 3)
            (x (vector 1.0 1.0 1.0 1.0
                       1.0 -1.0 1.0 -1.0
                       2.0 0.0 0.0 0.0))
            (beta (vector 0.0 0.0 0.0))
            (resid (vector 3.0 1.0 2.0 0.0))
            (xnorm (vector 4.0 4.0 4.0))
            (w (vector 1.0 0.25 2.0 0.5))
            (lam 0.25))
        (lasso x beta resid xnorm lam iters n p w)
        (do ((j 0 (+ j 1))) ((= j p))
          (display (vector-ref beta j)) (display " "))
        (do ((i 0 (+ i 1))) ((= i n))
          (display (vector-ref resid i)) (display " "))
        (newline)))
    (main)))

(define naive-prog (program (list sweep)))
(define derived-prog (program (list derived)))
(define rss-naive (program (list sweep-rss)))
(define rss-derived (program (list derived-rss)))
(define icpt-naive (program (list sweep-icpt)))
(define icpt-derived (program (list derived-icpt)))
(define weighted-naive (program (list sweep-weighted)))
(define weighted-derived (program (list derived-weighted)))

;; the kernel is read by row: its first index is the direction of the update, and the
;; second the coordinate of the context, which is where a context along another matrix has its own
(let ([d (format "~s" (incrementalize sweep 'resid dims))])
  (unless (regexp-match #rx"array-ref g[0-9]+ j k[0-9]+" d)
    (printf "NG: symmetric kernel not read by row\n") (exit 1))
  (when (regexp-match #rx"array-ref g[0-9]+ k[0-9]+ j\\)" d)
    (printf "NG: symmetric kernel read by column\n") (exit 1)))
(define sweep-asym
  '(range-for (sweep iters)
     (range-for (j p)
       (let ((old (vector-ref beta j)))
         (let ((rho (+ (array-sum (* (row a j) resid))
                       (* old (vector-ref xnorm j)))))
           (let ((bnew (/ (soft-threshold rho (* lam (* 1.0 n)))
                          (vector-ref xnorm j))))
             (vector-set! beta j bnew)
             (array-dec! resid (scale (- bnew old) (row x j)))))))))
(let ([da (incrementalize sweep-asym 'resid dims)])
  (unless da (printf "NG: asymmetric context refused\n") (exit 1))
  (unless (and (regexp-match #rx"array-ref g[0-9]+ j k[0-9]+" (format "~s" da))
               (regexp-match #px"array-set! (g\\d+) (k\\d+) (k\\d+) \\(array-sum \\(\\* \\(row a \\3\\) \\(row x \\2\\)" (format "~s" da)))
    (printf "NG: the kernel of a context along another matrix: ~s\n" da) (exit 1)))

(define (run-oracle prog)
  (define f (make-temporary-file "inc~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define out (with-output-to-string
                (lambda ()
                  (system* (find-executable-path "racket")
                           "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  out)

(define naive-scaled-prog (program (list sweep-scaled)))
(define derived-scaled-prog (program (list derived-scaled)))

(define a (run-oracle naive-prog))
(define b (run-oracle derived-prog))
(define a2 (run-oracle naive-scaled-prog))
(define b2 (run-oracle derived-scaled-prog))
(define a3 (run-oracle m-naive))
(define b3 (run-oracle m-derived))
(define a4 (run-oracle rss-naive))
(define b4 (run-oracle rss-derived))
(define a5 (run-oracle icpt-naive))
(define b5 (run-oracle icpt-derived))
(define a6 (run-oracle weighted-naive))
(define b6 (run-oracle weighted-derived))
;; (squares of squares: more digits than a number has)
(define (as-near? a b)
  (define-values (xs ys) (values (map string->number (string-split a)) (map string->number (string-split b))))
  (and (= (length xs) (length ys) 7) (andmap (lambda (x y) (< (abs (- x y)) 1e-12)) xs ys)))
;; the derivation must really have hoisted the kernel: the derived
;; program contains a Gram fill (a sum of (row x)*(row x)) and no longer
;; reads resid inside the sweeps
(define derived-str (format "~s" derived))
(define gram-hoisted?
  (regexp-match? #rx"array-sum \\(\\* \\(row x k" derived-str))
;; inside the derived block, resid may appear only in the memo
;; initialisation and the final restoration -- the sweeps proper are free
;; of it. Two occurrences, no more.
(define sweep-free-of-resid?
  (= 2 (length (regexp-match* #rx"resid" derived-str))))

(cond
  [(not (equal? a b))
   (printf "NG: outputs differ\n  naive:   ~a  derived: ~a" a b) (exit 1)]
  [(not (equal? a2 b2))
   (printf "NG: scaled-context outputs differ\n  naive:   ~a  derived: ~a"
           a2 b2) (exit 1)]
  [(not (equal? a3 b3))
   (printf "NG: matrix-scratch outputs differ\n  naive:   ~a  derived: ~a"
           a3 b3) (exit 1)]
  [(not (equal? a4 b4))
   (printf "NG: squared-norm outputs differ\n  naive:   ~a  derived: ~a"
           a4 b4) (exit 1)]
  [(not (as-near? a5 b5))
   (printf "NG: the outputs with an intercept differ\n  naive:   ~a  derived: ~a"
           a5 b5) (exit 1)]
  [(not (as-near? a6 b6))
   (printf "NG: the outputs with weights differ\n  naive:   ~a  derived: ~a"
           a6 b6) (exit 1)]
  [(not gram-hoisted?)
   (printf "NG: no hoisted Gram kernel in the derived program\n") (exit 1)]
  [(not sweep-free-of-resid?)
   (printf "NG: the derived sweep still touches resid\n") (exit 1)]
  [else
   (printf "incremental: derived = naive (~a), Gram hoisted, sweep resid-free; scaled context and nonlinear refusal both behave\n"
           (string-trim a))
   (exit 0)])
