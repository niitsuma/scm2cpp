#lang racket
;;;; One row in two places: what the text of the program says.
;;;;
;;;; A Scheme vector put into two places is one vector, and C++ would hold
;;;; a copy in each.  Where that can be seen the emitter declares the rows
;;;; as scm2cpp::shared handles (shared-kind and clet-binding in
;;;; scm2cpp-match.scm, which have the types).  Here is what needs no
;;;; types -- questions put to the program as written and to the tables of
;;;; write-analysis.scm:
;;;;
;;;;   row-stores, used-after-store?   a named vector put into a slot of an
;;;;                                   array, and seen again afterwards
;;;;   moves-row?, moved-by-call?      a row put in a second place of its array
;;;;   row-writes                      a row's element written, a row replaced
;;;;   rows-local?                     an array that stays where it is made:
;;;;                                   indexed, measured, handed to functions
;;;;                                   of the program, captured
;;;;   tail-bound-var, return-held-ok? an array its function makes and hands back
;;;;
;;;; and what the writing of the program is repeated over until it settles
;;;; (emit-settled): the parameters that take such an array as the caller
;;;; holds it, and the functions that hand one back.
;;[ja] 1 本の行が 2 か所にある形について、プログラムの文面だけで答えられる問い
;;[ja] (型が要る判断と宣言の出力は scm2cpp-match.scm の shared-kind・clet-binding)。
;;[ja] 名前の付いたベクタを配列の枠に入れる、行を別の枠に移す、配列が関数の中に閉じている、
;;[ja] 作った配列を関数が返す、の各形と、書き直しのあいだ保つ表(どの仮引数がそのまま受けるか、
;;[ja] どの関数が返すか)。

(require srfi/1)
(require (only-in "write-analysis.scm"
                  mutation-summary top-function-forms top-other-forms alias-name alias-roots))

(provide
 ;; what the writing is repeated over
 shared-param-granted shared-param-ok? shared-param-refuse!
 shared-return-types shared-return-set!
 shared-settle-reset! shared-settle-begin! shared-settle-changed?
 ;; the questions
 shared-here? fresh-row? count-mentions let-scope-of
 row-writes row-stores param-stores-row? used-after-store?
 moves-row? moved-by-call?
 rows-local? return-candidate tail-bound-var return-held-ok?)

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

;; the three steps of emit-settled: before the first writing, before each
;; writing, and whether that writing changed what the next one would read
;;[ja] emit-settled の 3 つの手順: 最初の前、毎回の前、今回で表が変わったか。
(define (shared-settle-reset!)
  (hash-clear! shared-param-granted)
  (hash-clear! shared-param-refused)
  (hash-clear! shared-return-types))
(define (shared-settle-begin!) (set! shared-param-changed #f))
(define (shared-settle-changed?) shared-param-changed)


;;;; ---------------- the text of the program ----------------

;; Not where the arrays go to a device (-P gpu, acc, thrust, --cuda):
;; a row is a device array there, and no handle is made.
;;[ja] 配列をデバイスへ移す方式では行を共有しない。
(define (shared-here?)
  (not (member (getenv "SCM2CPP_PARALLEL") '("cuda" "gpu" "acc" "thrust"))))
;; how often the name x stands in e
(define (count-mentions e x)
  (cond [(eq? e x) 1]
        [(pair? e) (+ (count-mentions (car e) x) (count-mentions (cdr e) x))]
        [else 0]))
;; a vector made where it stands
(define (fresh-row? e) (match e [`(,(or 'make-vector 'vector) ,_ ...) #t] [_ #f]))
;; what the first binding of BS -- the rest of the bindings of a let or
;; let* K over ES -- is seen from: the body, and under let* the
;; bindings after it
(define (scope-after k bs es)
  (if (eq? k 'let) es (append (map cdr (cdr bs)) es)))
;; (init . scope) of the let in body that binds x
(define (let-scope-of x body)
  (let find ([e body])
    (match e
      [`(quote ,_) #f]
      [`(,(and k (or 'let 'let*)) (,(? pair? bs) ...) ,es ...)
       (or (let loop ([bs bs])
             (cond [(null? bs) #f]
                   [(and (eq? (caar bs) x) (pair? (cdar bs)))
                    (cons (cadar bs) (scope-after k bs es))]
                   [else (loop (cdr bs))]))
           (ormap find (cdr e)))]
      [(? pair?) (and (list? e) (ormap find e))]
      [_ #f])))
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

;;;; ---------------- an array that stays, an array handed back ----------------

;; The array the function being written may hand back (cdeffun sets it
;; around the body): rows-local? does not count the name at the end of
;; the body, where it is the function's value.
;;[ja] いま出力している関数が返すかもしれない配列。本体の末尾の名前は rows-local? で数えない。
(define return-candidate (make-parameter #f))
;; true while return-held-ok? puts its question: nothing is granted then
(define rows-local-asking (make-parameter #f))
(define (rows-local? v body0)		; v only read, written and measured
  (define body (if (and (return-candidate) (eq? v (return-candidate))) (drop-tail-var body0 v) body0))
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
                   (and (rows-local? h (scope-after k bs es))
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
               [(rows-local-asking) (not (hash-ref shared-param-refused (cons f i) #f))]
               [else (shared-param-ok? f i)]))]
      [(? pair?) (and (walk (car e)) (walk (cdr e)))]
      [_ #t])))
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
                        (rows-local? h (scope-after k bs es))
                        (loop (cdr bs)))]
                  [`(,_ ,init) (and (walk init) (loop (cdr bs)))]
                  [_ #f])]))]
      [(? pair?) (and (walk (car e)) (walk (cdr e)))]
      [_ #t]))
  (parameterize ([rows-local-asking #t])
    (and (for/and ([(g d) top-function-forms])
           (match d
             [`(define (,_ ,_ ...) ,body ...) (walk body)]
             [_ #t]))
         (walk top-other-forms)
         (> calls 0))))

(module+ test
  (require rackunit (only-in "write-analysis.scm" compute-mutation-summaries!))
  ;; the text alone
  (check-true (fresh-row? '(make-vector 3 0)))
  (check-false (fresh-row? '(vector-ref m 0)))
  (check-equal? (count-mentions '(f r (g r) s) 'r) 2)
  (check-equal? (let-scope-of 'r '((let ((m (make-vector 2 0)) (r (vector 1 2))) (vector-set! m 0 r) r)))
                '((vector 1 2) (vector-set! m 0 r) r))
  (check-equal? (tail-bound-var '((let ((m (make-vector 2 0))) (vector-set! m 0 1) m))) 'm)
  (check-false (tail-bound-var '((let ((m (make-vector 2 0))) (vector-ref m 0)))))
  (check-equal? (drop-tail-var '((let ((m (f))) (g m) m)) 'm) '((let ((m (f))) (g m))))
  (check-true (moves-row? 'm '((vector-set! m 0 (vector-ref m 1)))))
  ;; an exchange of two rows puts no row in two places
  (check-false (moves-row? 'm '((let ((t (vector-ref m 0)))
                                  (vector-set! m 0 (vector-ref m 1))
                                  (vector-set! m 1 t)))))
  (let-values ([(element-written row-replaced) (row-writes 'm '((vector-set! (vector-ref m 0) 1 9)))])
    (check-true element-written) (check-false row-replaced))
  (let-values ([(element-written row-replaced) (row-writes 'm '((vector-set! m 0 r)))])
    (check-false element-written) (check-true row-replaced))
  ;; with the functions of a program
  (compute-mutation-summaries!
   '(begin (define (keep! box g) (vector-set! box 0 g))
           (define (shift! m) (vector-set! m 0 (vector-ref m 1)))
           (define (first-of m) (vector-ref (vector-ref m 0) 0))))
  (check-equal? (row-stores '((vector-set! m 0 r))) '((m r #f #f)))
  (check-equal? (row-stores '((keep! b g))) '((b g keep! 1)))
  (check-true (param-stores-row? 'keep! 0 1 '()))
  (check-false (param-stores-row? 'keep! 1 0 '()))
  ;; seen again after the store, or stored in a loop
  (check-true (used-after-store? 'r '((vector-set! m 0 r) (vector-set! r 0 9))))
  (check-false (used-after-store? 'r '((vector-set! r 0 9) (vector-set! m 0 r))))
  (check-true (used-after-store? 'r '((do ((i 0 (+ i 1))) ((= i 2)) (vector-set! m i r)))))
  (check-true (moved-by-call? 'm '((shift! m))))
  (check-false (moved-by-call? 'm '((first-of m))))
  ;; an array that stays where it is made; -P unset, as in a plain translation
  (parameterize ([current-environment-variables (make-environment-variables)])
    (shared-settle-reset!)
    (shared-settle-begin!)
    (check-true (rows-local? 'm '((vector-set! (vector-ref m 0) 1 2) (vector-length m))))
    (check-false (rows-local? 'm '((display m))))
    (check-false (shared-settle-changed?))
    ;; handed to a function of the program: the parameter is granted
    (check-true (rows-local? 'm '((first-of m))))
    (check-equal? (hash-ref shared-param-granted 'first-of '()) '(0))
    (check-true (shared-settle-changed?))
    (shared-param-refuse! 'first-of 0)
    (check-false (rows-local? 'm '((first-of m))))
    ;; the name a body ends with is a use, except for the function that hands it back
    (check-false (rows-local? 'm '((vector-set! (vector-ref m 0) 0 1) m)))
    (check-true (parameterize ([return-candidate 'm])
                  (rows-local? 'm '((vector-set! (vector-ref m 0) 0 1) m))))
    ;; a function that makes an array and hands it back: every call of it
    ;; is held by a name that stays in its function, or indexed where it stands
    (compute-mutation-summaries!
     '(begin (define (make-rows n) (let ((m (make-vector n (make-vector 2 0)))) m))
             (define (first-of m) (vector-ref (vector-ref m 0) 0))
             (define (use-it) (let ((a (make-rows 3))) (first-of a)))
             (define (peek) (vector-length (make-rows 2)))
             (define (other) 1)
             (display (use-it))))
    (shared-settle-reset!)
    (shared-settle-begin!)
    (check-true (return-held-ok? 'make-rows))
    ;; the question grants nothing
    (check-equal? (hash-ref shared-param-granted 'first-of '()) '())
    (check-false (shared-settle-changed?))
    (check-false (rows-local-asking))
    ;; no call at all, and a result that leaves its caller
    (check-false (return-held-ok? 'other))
    (compute-mutation-summaries!
     '(begin (define (make-rows n) (let ((m (make-vector n (make-vector 2 0)))) m))
             (define (show) (display (make-rows 3)))))
    (check-false (return-held-ok? 'make-rows))
    ;; where the arrays go to a device nothing is handed on
    (putenv "SCM2CPP_PARALLEL" "gpu")
    (check-false (shared-here?))
    (shared-settle-reset!)
    (check-false (rows-local? 'm '((first-of m))))))
