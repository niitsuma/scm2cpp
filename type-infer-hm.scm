#lang racket
;;;; Type inference by Hindley-Milner (algorithm W).
;;;; Same contract as derive-type, so it can be substituted for it.
;;;;
;;;;   (derive-type-hm expr-alpha env-init)
;;;;     -> (values env ret-type unknown-type-list)
;;;;
;;;; env is an association list of ((var . type) ...) and
;;;;   (fname lambda (argtype ...) rettype).
;;;; Type symbols come from type-symbols.scm (Int, Double, Bool, Void, ...).
;;;;
;;;; The relational (cKanren) implementation enumerates all solutions and does
;;;; not terminate on several similarly shaped recursive functions. This one
;;;; performs no search, only unification, and is near linear in practice.

(provide derive-type-hm derive-call-shapes whole-indexes?)

(require srfi/1)
(require "type-symbols.scm")
(require "custom-binding.scm")

;;;; ---------------- type variables and substitution ----------------

(define tvar-counter 0)
(define tvars (make-weak-hasheq))
(define (fresh-tvar!)
  (set! tvar-counter (+ tvar-counter 1))
  (let ([v (string->symbol (format "HMVar~a" tvar-counter))]) (hash-set! tvars v #t) v))
(define (tvar? t) (hash-ref tvars t #f))

(define subst (make-hasheq))		; a type variable -> its type, or another variable
(define given-to (make-hasheq))		; ... and back: a type -> the variables that got it
(define (is! v t)			; the variable V has the type T from now on
  (hash-set! subst v t)
  (hash-update! given-to t (lambda (vs) (cons v vs)) '()))
(define (variables-with t) (filter (lambda (v) (eq? (hash-ref subst v #f) t)) (hash-ref given-to t '())))

(define (walk t) (let ([now (hash-ref subst t #f)]) (if now (walk now) t)))

(define program-defined (make-hasheq))	; the names of the program's top level
(define (fun-type? t) (and (pair? t) (eq? (car t) 'lambda)))
;; Function types are (lambda (argtype ...) rettype)

(define (occurs? v t)
  (let ([t (walk t)])
    (cond [(eq? v t) #t]
          [(fun-type? t) (or (ormap (lambda (a) (occurs? v a)) (cadr t))
                             (occurs? v (caddr t)))]
          [(pair? t) (ormap (lambda (a) (occurs? v a)) (cdr t))]	; what a vector, a list, a box .. has in it
          [else #f])))

;; number-type-order-list runs narrow to wide; return the wider of two.
(define (wider-number a b)
  (let loop ([rest number-type-order-list] [found #f])
    (cond [(null? rest) (or found a)]
          [(or (eq? (car rest) a) (eq? (car rest) b)) (loop (cdr rest) (car rest))]
          [else (loop (cdr rest) found)])))

(define (number-t? t) (and (memq t number-type-order-list) #t))

;; The variable that a chain of bound variables ends in: the one that has the
;; type, or that is open.
(define (root v) (let ([n (hash-ref subst v #f)]) (if (tvar? n) (root n) v)))

;; ---- numbers ----
;; What is known of a number is how wide it is at least: it is an integer until
;; something wider is put where it is.  And a place is as wide as what is put
;; there, whenever that is found out:
;;
;;   (let loop ((i 0) (s 0) (x 0)) (if (= i n) s (loop (+ i 1) (+ s x) (+ x 0.5))))
;;
;; x is seen to be a real when (+ s x) has been read, and so are, from then on,
;; (+ s x) and s.  For this a variable that holds a number knows the ones that
;; are as wide as it is or wider.
;;[ja] 数の型は「少なくともこの広さ」という下限で、もっと広い値が入ると分かるまでは整数。場所は、そこに
;;[ja] 入るものと同じかそれより広い。上の x が実数だと分かるのは (+ s x) を読んだ後だが、その時点で (+ s x) も
;;[ja] s も実数になる。そのため、数を持つ型変数は、自分以上に広くなければならない型変数を覚えている。
(define above (make-hasheq))
(define (raise! v0 n)			; the number that the variable V0 has is as wide as N
  (let* ([v (root v0)] [was (hash-ref subst v #f)] [now (if was (wider-number was n) n)])
    (unless (eq? was now)
      (is! v now)
      (for ([w (hash-ref above v '())]) (raise! w now))
      (unless was (known! v)))))
(define (flow! from to)			; a number of the type FROM is put in the place of the type TO, a variable
  (when (tvar? from) (hash-update! above (root from) (lambda (l) (cons to l)) '()))
  (hash-set! fed (root to) #t)
  (raise! to (walk from)))
;; the open variable V is T, a type or another open variable
(define (bind! v t)
  (is! v t)
  (cond [(tvar? t) (for ([table (list writes waiting)] #:when (hash-ref table v #f))
                     (hash-update! table (root t) (lambda (l) (append (hash-ref table v) l)) '()))]
        [else (known! v)])
  #t)
;; Calls that hand an argument of which nothing is known to a parameter of which
;; nothing is known, by the variable of either: they go on when one is known.
(define waiting (make-hasheq))
(define (known! v)
  (define calls (hash-ref waiting v '()))
  (hash-remove! waiting v)
  (for ([c (reverse calls)]) (apply hand! c)))
;; A and B stand side by side: an open one is what the other is, as far as known.
(define (alike! a b)
  (let ([wa (walk a)] [wb (walk b)])
    (cond [(and (number-t? wa) (number-t? wb)) #t]
          [(and (tvar? wa) (number-t? wb)) (bind! wa wb)]
          [(and (number-t? wa) (tvar? wb)) (bind! wb wa)]
          [else (unify! a b)])))
;; A value of the type T goes into a place of the type PLACE, and stays there.  A
;; number may be narrower than the place; a vector is the same one here and
;; there, so its elements have one type, also for who handed it over.
;;[ja] 型 T の値が、型 PLACE の場所に入って残る。数は場所より狭くてよい。ベクタは同じ物が両方にあるので、
;;[ja] 要素の型は 1 つ。それを渡してきた呼び出し側でも同じ。
(define (put! place t)
  (and (unify! place t)
       (or (number-t? (walk t))
           (begin0 (unify! t place) (note-kept! place) (note-kept! t) (note-held! place t)))))
;; The type of a value that is one of several numbers, or made of them by an
;; operator: as wide as the widest.
(define (widest-of ts)
  (if (memq Double (map walk ts))
      Double
      (let ([v (fresh-tvar!)]) (for ([t ts]) (flow! t v)) v)))
;; The type of a variable, or an element, that is given a value of the type T
;; first.  A number may become wider there: what gave it stays as it is.  The
;; elements that an expression E puts somewhere have one variable, whenever E is
;; read; MADE?: in a vector that E makes.
;;[ja] 型 T の値で始まる変数や要素の型。数なら、そこだけが後で広くなってよいように自分の型変数を持つ。
;;[ja] 式 E が作る配列や箱の要素なら、プログラムを何度読んでも同じ型変数にする。made? は、E がベクタを作ること。
(define (own t [e #f] #:made? [made? #f])
  (cond [(number-t? (walk t))
         (let ([v (if (and e (null? inline-stack)) (hash-ref! element-vars e fresh-tvar!) (fresh-tvar!))])
           (when made? (hash-set! made-elements v #t))
           (flow! t v)
           v)]
        [else t]))
;; ... of the variable that the binding B, (X E ..), gives a vector of the type T
;; first.  Where it is given another one later, by a set! in BODY or as the next
;; value of a loop, one of NEXT, that may have another length, and the type is one
;; variable, whenever B is read: a call that stands before the set! is handed what
;; the set! gives.
;;[ja] 束縛 B が最初に型 T のベクタを与える変数の型。後で set! やループの次の値で別のベクタが入るなら、
;;[ja] 長さが変わってよいように型変数を持つ。B を何度読んでも同じ型変数で、set! より前にある呼び出しにも伝わる。
(define (own-name b t body [next '()])
  (define x (car b))
  (define (given? e)
    (match e [`(set! ,(== x eq?) ,_) #t] [(cons a b) (or (given? a) (given? b))] [_ #f]))
  (cond [(declared-type x)]
        [(and (vec-type? (walk t)) (or (ormap (lambda (e) (not (eq? e x))) next) (given? body)))
         (let ([v (if (null? inline-stack) (hash-ref! element-vars b fresh-tvar!) (fresh-tvar!))])
           (unify! v t)
           v)]
        [else (own t)]))
;; What the calls of the loop NAME in the forms E give its variable number I.
(define (loop-arguments name i e)
  (match e
    [`(,(== name eq?) ,es ...) #:when (< i (length es)) (cons (list-ref es i) (loop-arguments name i es))]
    [(cons a b) (append (loop-arguments name i a) (loop-arguments name i b))]
    [_ '()]))
(define element-vars (make-hasheq))
(define made-elements (make-hasheq))	; the variables of the numbers in the vectors that an expression makes
;; The variables into which a value goes.  The others are guesses: that x is an
;; integer in (+ x 1), where x is a parameter and nothing calls the function.
(define fed (make-hasheq))

;; What is stored into elements, by the variable holding their type.  To move
;; elements within a vector says nothing new.
(define writes (make-hasheq))
(define (note-write! et t)
  (when (tvar? et) (hash-update! writes (root et) (lambda (l) (cons t l)) '()))
  #t)
;; ... and that a vector of the type T is one of several in a place: when one of
;; those has reals, this one has
;;[ja] 型 T のベクタが、いくつかのベクタが入る場所の 1 つであること。その 1 つが実数のベクタなら、これも実数のベクタ。
(define (note-kept! t)
  (define w (walk t))
  (when (vec-type? w) (note-write! (caddr w) 'kept) (note-kept! (caddr w))))
(define (real-written? et)
  (and (tvar? et)
       (for/or ([t (hash-ref writes (root et) '())])
         (if (eq? t 'kept)
             (eq? (walk et) Double)
             (and (eq? (walk t) Double) (not (and (tvar? t) (eq? (root t) (root et)))))))))

;; Unification: B0 is put where A0 is.  On failure returns #f rather than
;; raising, leaving the type variable unresolved.
(define (unify! a0 b0)
  (let ([a (walk a0)] [b (walk b0)])
    (cond
      [(and (number-t? a) (number-t? b)) (cond [(tvar? a0) (flow! b0 a0)] [(tvar? b0) (raise! b0 a)]) #t]
      [(and (tvar? a) (number-t? b)) (bind! a b) (flow! b0 a) #t]
      [(and (number-t? a) (tvar? b)) (bind! b a) (when (tvar? a0) (flow! b a0)) #t]
      [else (and (unify-walked! a b) (begin (keep-open-too! a0 b0) #t))])))

;; the open vector types made where two constant lengths met
(define kept-open (make-weak-hasheq))
;; A parameter A0 handed such a vector B0 is a view for good: one without
;; a length yet stays so, one that has taken a constant length gives it up
;; (the vector it took the length from keeps its own).
;;[ja] 長さを決めないベクタを渡された仮引数も、長さを決めない。すでに定数長を取っていれば手放す。
(define (keep-open-too! a0 b0)
  (let ([a (walk a0)] [b (walk b0)])
    (when (and (vec-type? a) (vec-type? b) (hash-ref kept-open b #f) (not (hash-ref kept-open a #f)))
      (cond [(eq? (cadr a) 'unsized) (hash-set! kept-open a #t)]
            [(and (tvar? a0) (exact-integer? (cadr a))) (is! (root a0) (open-vector (caddr a)))]))))
(define (open-vector elements)		; the type of a vector whose length is open for good
  (let ([t (list 'make-vector 'unsized elements)]) (hash-set! kept-open t #t) t))
;; What two boxes or tables have is of one C++ type, and no view of
;; another: where one side's vector is open for good, so is the other's.
;; Two boxes that may be one (BOTH?) have one type from there on: what is
;; learned of the one later, its length or a wider element, holds for both.
;;[ja] 箱や表の中身は C++ の型が同じでなければならない(ビューにはできない)。片方の長さが決まらないなら両方とも決めない。
;;[ja] 同じものになりうる 2 つの箱は、そこから先 1 つの型にする。後から分かる長さや要素の型は両方のものになる。
(define (one-content! a0 b0 #:both? [both? #f])
  (let ([a (walk a0)] [b (walk b0)])
    (when (and (vec-type? a) (vec-type? b) (not (eq? a b)))
      (let ([one (cond [(hash-ref kept-open a #f) a] [(hash-ref kept-open b #f) b]
                       [(and both? (equal? (cadr a) (cadr b))) a]
                       [else #f])])
        (when one
          (when both? (unify! (caddr a) (caddr b)) (unify! (caddr b) (caddr a)))
          (now-is! a one) (now-is! b one))))))
;; Whatever has the very type T has the type NEW from now on.  T in what NEW has
;; in it is a program that C++ has no types for: a name of a matrix, and of a row.
(define (now-is! t new)
  (unless (occurs? t new)
    (for ([v (variables-with t)]) (is! v new))
    (hash-remove! given-to t)))
;; The vector type A, of no length yet, gets the length of B: from now on it is B.
;; But the reals that an expression makes for A, as vector-map does, are none of the
;; integers that B has.  (Those of a parameter are what the caller's vector has: the
;; body may have taken them for reals.)
;;[ja] 長さがまだ分からないベクタの型 A に、B の長さを与える。以後は B と同じ型。ただし、A の要素が、式(vector-map)の
;;[ja] 作る実数で、B の要素が整数なら、A の要素の型は残す。仮引数の要素は、本体が実数と見ていても、渡されたベクタのもの。
(define (as-long! a b)
  (define (made-reals? s t)
    (let ([ws (walk s)] [wt (walk t)])
      (if (and (vec-type? ws) (vec-type? wt))
          (made-reals? (caddr ws) (caddr wt))
          (and (eq? ws Double) (eq? wt Int) (hash-ref made-elements s #f)))))
  (now-is! a (if (made-reals? a b) (of-length (cadr b) b (caddr a)) b)))
(define (unify-walked! a b)
    (cond
      [(eq? a b) #t]
      [(tvar? a) (and (not (occurs? a b)) (bind! a b))]
      [(tvar? b) (unify! b a)]
      ;; the function B may be called by the name of A: it takes what A takes,
      ;; but what only the body of one says of its parameter is no word on the other's
      [(and (fun-type? a) (fun-type? b)
            (= (length (cadr a)) (length (cadr b))))
       (define (take! p q) (or (and (guess? (walk q)) (not (guess? (walk p)))) (unify! p q)))
       (and (andmap take! (cadr a) (cadr b))
            (andmap take! (cadr b) (cadr a))
            (put! (caddr a) (caddr b)))]
      ;; Sizes need not agree when one side's extent is open, and the known
      ;; extent wins: a parameter first seen only through indexing gets
      ;; 'unsized, but if it is later passed a fixed-size array the fixed
      ;; size is the better answer -- the caller's own type -- so the open
      ;; side is rewritten to it. Without this the call site would need a
      ;; conversion the generated code does not perform.
      [(and (vec-type? a) (vec-type? b))
       ;; A vector is shared, not converted: when one side's elements are
       ;; written with a real, the other side's hold it too.  Reading an
       ;; integer vector beside a real leaves the caller's as it is.
       ;; The rows of both, like what is in a box, are of one C++ type.
       (one-content! (caddr a) (caddr b))
       (let ([ok (and (unify! (caddr a) (caddr b))
                      (or (not (real-written? (caddr a)))
                          (and (unify! (caddr b) (caddr a))
                               (note-write! (caddr b) Double))))])
         ;; (so it is with one that is open for good: the elements are
         ;; what those of the vector are, not what the body made a guess at)
         (cond [(or (hash-ref kept-open a #f) (hash-ref kept-open b #f))
                (cond [(unknown-length? a) (as-long! a b)] [(unknown-length? b) (now-is! b a)])]
               [(and (eq? (cadr a) 'unsized) (not (eq? (cadr b) 'unsized))) (as-long! a b)]
               [(and (eq? (cadr b) 'unsized) (not (eq? (cadr a) 'unsized))) (now-is! b a)]
               ;; A constant length and another, or one known only when the
               ;; program runs -- a function handed
               ;; arrays of 3 and of 4 elements: the variable both reach
               ;; (its parameter) has an open extent, a view of either.
               ;; The first length used to win, and the other call did
               ;; not compile.
               ;;[ja] 長さの違う定数長の配列(または実行時に決まる長さのもの)が同じ仮引数に来たら、仮引数は長さを決めない。
               [(and (or (exact-integer? (cadr a)) (exact-integer? (cadr b))) (not (equal? (cadr a) (cadr b))))
                (let ([open (open-vector (caddr a))]) ; a later fixed length does not close it
                  (now-is! a open) (now-is! b open))])
         ok)]
      [(and (list-type? a) (list-type? b)) (unify-lists! a b)]
      [(and (stream-type? a) (stream-type? b)) (and (unify! (cadr a) (cadr b)) (unify! (cadr b) (cadr a)))] ; one C++ type, as two lists have
      [(and (empty-list? a) (stream-type? b)) (unify! (cadr a) (cadr b)) (now-is! a b) #t]
      [(and (stream-type? a) (empty-list? b)) (unify-walked! b a)]
      [(or (empty-list? a) (empty-list? b)) (if (empty-list? a) (meet! b a) (meet! a b)) #f]
      [(or (and (box-type? a) (box-type? b)) (and (hash-type? a) (hash-type? b)))
       (one-content! (last a) (last b) #:both? (box-type? a)) ; (first: put! may see to one of several holders only)
       (andmap (lambda (p t) (and (put! p t) (unify! t p))) (cdr a) (cdr b))] ; (numbers too: it is the same box)
      ;; Any other compound type constructor -- (matrix Double), say, from a
      ;; user binding -- unifies structurally when the heads agree.
      [(and (pair? a) (pair? b)
	    (symbol? (car a)) (eq? (car a) (car b))
	    (= (length a) (length b)))
       (andmap unify! (cdr a) (cdr b))]
      [else (when (and (scalar-kind a) (scalar-kind b)) (meet! a b)) #f]))

;; ---- lists ----
;; (list T1 .. Tn) has the types of its elements, and C++ two things for it: a
;; tuple, boost::fusion::list, as long as they are taken one by one, as an index
;; and a value are out of (list i 2.5), and scm2cpp::list<T>, whose elements have
;; one type, the widest.  A list that is gone through or has another length
;; elsewhere is the second, and so is what cons, append and map make: (list T).
;;[ja] リストの型 (list T1 .. Tn) は要素ごとの型の並び。C++ では 2 通りになる。要素を 1 つずつ取り出すあいだは
;;[ja] 組 boost::fusion::list(添字と値の (list i 2.5) など)、そうでなければ要素の型が 1 つの scm2cpp::list<T>。
;;[ja] 順にたどられるリスト、別の所で長さの違うリスト、cons・append・map の作るリスト (list T) が後者。
(define (one-type! t)			; the one type of its elements, or #f if they cannot have one
  (let ([one (fresh-tvar!)])
    (if (unsaid (lambda () (andmap (lambda (x) (and (unify! one x) (unify! x one))) (cdr t)))) one (tuple-only! (cdr t)))))
(define (list-of ts)			; a new list of elements of the types TS, or #f
  (let ([one (fresh-tvar!)]) (and (andmap (lambda (t) (put! one t)) ts) (list 'list one))))
;; ... or a tuple, where they have none, as those KNOWN say that are of several
;; kinds, a string and a number
(define (list-or-tuple ts [known ts]) (or (and (not (several-kinds? known)) (list-of ts)) (cons 'list ts)))
(define (several-kinds? ts)
  (define (kind t) (let ([t (in-its-box t)]) (cond [(tvar? t) #f] [(number-t? t) 'number] [(pair? t) (car t)] [else t])))
  (> (length (remove-duplicates (filter-map kind ts))) 1))
(define (in-its-box t) (let ([t (walk t)]) (if (box-type? t) (in-its-box (cadr t)) t)))
;; Lists that meet in one place have one C++ type.
(define (unify-lists! a b)
  (cond [(= (length a) (length b)) (and (andmap unify! (cdr a) (cdr b)) (andmap unify! (cdr b) (cdr a)))]
        [(or (null? (cdr a)) (null? (cdr b))) #t]
        [else (let ([x (one-type! a)] [y (one-type! b)]) (and x y (unify! x y) (unify! y x)))]))
(define tuples-only '())		; what the elements are of lists that would have to have one type, and cannot
(define told '())			; ... of those that a warning has been given for, in this program
(define (tuple-only! ts) (set! tuples-only (cons ts tuples-only)) #f)
(define (warn-tuples)
  (define (plain t)
    (match (walk t)
      [(? tvar?) '?]
      [(? symbol? s) (string->symbol (regexp-replace #rx"[0-9]+$" (symbol->string s) ""))]
      [(? pair? p) (map plain p)]
      [x x]))
  (for ([ts (map plain (reverse tuples-only))] #:unless (member ts told))
    (set! told (cons ts told))
    (eprintf "warning: a list of ~s is gone through, or stands where one of another length does; its elements have no one type, and C++ can only take them one by one, by car, cdr or (list-ref l 1)~n" ts))
  (unless call-types (set! told '())))	; that was the last time

(define (vec-type? t) (and (pair? t) (eq? (car t) 'make-vector)))
(define (copy-tree t) (if (pair? t) (cons (copy-tree (car t)) (copy-tree (cdr t))) t))
(define (list-type? t) (and (pair? t) (eq? (car t) 'list)))


(define (stream-type? t) (and (pair? t) (eq? (car t) 'scm2cpp-stream)))
;; The cell assign-convert gives a captured, assigned variable.
(define (box-type? t) (and (pair? t) (eq? (car t) 'scm2cpp-box)))
;; A hash table: (hash key value). Racket's make-hash / hash-ref /
;; hash-set! / hash-has-key? / hash-count, over one key type and one
;; value type, which is what a memo table or a counting table needs.
(define (hash-type? t) (and (pair? t) (eq? (car t) 'hash)))
(define (resolve t0)
  (let ([t (walk t0)])
    (cond [(number-t? t) t0]            ; which may still become wider
          [(fun-type? t) (list 'lambda (map held-type (cadr t)) (held-type (caddr t)))]
          [(vec-type? t)
           (let ([r (list 'make-vector (cadr t) (held-type (caddr t)))])
             ;; an extent open for good stays so in the copy
             (when (hash-ref kept-open t #f) (hash-set! kept-open r #t))
             r)]
          [(empty-list? t) t0]          ; which may still be the end of a stream
          [(list-type? t) (cons 'list (map held-type (cdr t)))]
          [(stream-type? t) (list 'scm2cpp-stream (held-type (cadr t)))]
          [(box-type? t) (list 'scm2cpp-box (held-type (cadr t)))]
          [(hash-type? t) (list 'hash (resolve (cadr t)) (held-type (caddr t)))]
          [else t])))
;; What a box, a table or a list has, and what a function takes and gives, is of one
;; C++ type wherever that is handed, so a vector's type in it is no copy: whoever learns
;; its length later (unify! tells the variables) learns it for all.
;;[ja] 箱・表・リストの中のベクタと、関数の引数や値のベクタの型は写さない。どこへ渡しても C++ の型は 1 つなので、
;;[ja] 後から決まる長さを全員が知るように、型変数でつないだままにする。
(define (held-type t)
  (cond [(not (vec-type? (walk t))) (resolve t)]
        [(tvar? t) t]
        [else (let ([v (fresh-tvar!)]) (is! v t) v)]))

;;;; ---------------- environment ----------------
;; The internal environment is a hash; it is converted to the association list
;; form on the way out.

;; The code generator looks up parameter and local types in the same
;; environment, so every binding is recorded, and the names in the order in
;; which they came: what is done for each of them is done in that order, and
;; the translation of a program comes out the same every time.
;;[ja] 束縛はすべて記録する。名前は現れた順にも並べておき、順に処理するときはその順にする。ハッシュ表の順は
;;[ja] 実行のたびに変わるので、それに従うと同じプログラムの C++ が毎回少しずつ違ってしまう。
(define all-bindings (make-hasheq))
(define names-bound '())		; the last one first

;; Index positions: the argument of vector-ref, vector-set!, list-ref and the
;; length of make-vector / make-list. Each is unified with Int, which in this
;; unifier is only a lower bound (numeric types widen), so the type and the
;; expression are also recorded here and checked once inference is done: an
;; index that ended up floating is an error in the program -- C++ would accept
;; it and truncate silently.
(define index-uses '())
(define index-vars (make-hasheq))
(define (index! env i)
  (let ([t (infer env i)])
    (unify! t Int)
    (when (tvar? t) (hash-set! index-vars (root t) #t))
    (set! index-uses (cons (cons t i) index-uses))))
;; the index expressions that ended up floating
(define (floating-indices)
  (for/list ([u (reverse index-uses)]
             #:when (let ([t (walk (car u))]) (and (number-t? t) (not (eq? (wider-number t Int) Int)))))
    (cdr u)))
;; A variable that an index is made of is an integer.  Where one ended up
;; floating, only because a loop's variable that starts from it, or the
;; parameter it is handed to, is a real, the types are inferred once more with
;; those variables integers from the start (derive-type-hm).
;;[ja] 添字を作る変数は整数。そこから始まるループ変数や、渡した先の仮引数が実数だというだけで
;;[ja] 実数になってしまったときは、それらを初めから整数として推論し直す。
(define int-names (hasheq))
(define (int-name? x) (and (symbol? x) (hash-ref int-names x #f)))
(define (index-names e)
  (match e
    [(? symbol? x) (list x)]
    [(list (or '+ '- '* 'min 'max 'abs) es ...) (append-map index-names es)]
    [(list 'if _ a b) (append (index-names a) (index-names b))]
    [_ '()]))
;; The emitter asks for the type of a part of the program (settled-type): the
;; variables bound in there are declared as the whole program types them.
;;[ja] プログラムの一部分の型を求めるとき、その中の変数の型は、全体の推論で決まったもの。C++ の宣言もその型になる。
(define declared #f)			; the environment with those types; #f for a whole program
(define (declared-type x)
  (define (open? t) (if (pair? t) (or (open? (car t)) (open? (cdr t))) (and (symbol? t) (or (tvar? t) (regexp-match? #rx"^Unknown" (symbol->string t))))))
  (let ([t (and declared (env-ref declared x))]) (and t (not (open? t)) t)))
;; the type variables of the parameters PS of the function that E, a define or
;; a lambda, makes: the same ones whenever the program is read
(define param-vars (make-hasheq))
(define (param-types e ps)
  (define (make) (for/list ([x ps]) (or (declared-type x) (let ([t (fresh-tvar!)]) (when (int-name? x) (unify! t Int)) t))))
  (if (null? inline-stack) (hash-ref! param-vars e make) (make)))

(define (env-set env x t)
  (when (int-name? x) (unify! t Int))
  (unless (hash-has-key? all-bindings x) (set! names-bound (cons x names-bound)))
  (hash-set! all-bindings x t)
  (hash-set env x t))
(define (env-ref env x)
  (if (hash-has-key? env x) (hash-ref env x) #f))

;; Import the existing initial environment.
;;   Both (x . Int) and (f lambda (t ...) r) forms occur.
;; Whether this is a type shape HM understands. Passing an unknown shape
;; through makes the code generator fail in symbol->string.
(define (understood-type? t)
  (and (pair? t)
       (memq (car t) '(lambda make-vector make-list list scm2cpp-stream scm2cpp-box cons hash))
       #t))

(define (import-init-env env-init)
  (for/fold ([h (make-immutable-hasheq)]) ([kv env-init])
    (cond
      [(and (pair? kv) (pair? (cdr kv)) (eq? (cadr kv) 'lambda))
       (env-set h (car kv) (list 'lambda (caddr kv) (cadddr kv)))]
      [(pair? kv)
       ;; The initial environment represents an unknown type by the variable name
;; itself; replace those with fresh type variables.
       ;; Shapes HM cannot interpret are also replaced.
       (env-set h (car kv)
                (let ([t (cdr kv)])
                  (cond [(eq? t (car kv)) (fresh-tvar!)]
                        [(symbol? t) t]
                        [(understood-type? t) t]
                        [else (fresh-tvar!)])))]
      [else h])))

;;;; ---------------- operators ----------------

(define numeric-ops '(+ - * max min))
(define int-ops '(quotient remainder modulo gcd lcm
                  bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift))
(define compare-ops '(= < > <= >= char=? string=? char<? char>? char<=? char>=?))
(define float-ops '(sqrt sin cos tan exp log asin acos atan exact->inexact floor
                    ceiling round truncate))
(define pred-ops '(zero? even? odd? negative? positive? null? pair? number? string? symbol?
                   integer?))
;; (name (argument-type ...) result-type); 'any leaves an argument open.
(define string-ops
  `((string-length (,String) ,Int)
    (string-ref (,String ,Int) ,Char)
    (substring (,String ,Int ,Int) ,String)
    (string-copy (,String) ,String)
    (make-string (,Int ,Char) ,String)
    (string-upcase (,String) ,String)
    (string-downcase (,String) ,String)
    (string<? (,String ,String) ,Bool)
    (string>? (,String ,String) ,Bool)
    (char->integer (,Char) ,Int)
    (integer->char (,Int) ,Char)
    (char-upcase (,Char) ,Char)
    (char-downcase (,Char) ,Char)
    (char-alphabetic? (,Char) ,Bool)
    (char-numeric? (,Char) ,Bool)
    (char-whitespace? (,Char) ,Bool)
    (number->string (any) ,String)
    (symbol->string (,Symbol) ,String)
    (string->symbol (,String) ,Symbol)
    (string->number (,String) ,Double)))

;;;; ---------------- inference ----------------

;; The type of the value of E, that of one of two branches, a TT or a TF.  In
;; statement position one branch may not yield a value: do not force a match,
;; nor let one that is open yet have the type of the other -- in (when (< i n) (if c
;; (put! v x) (loop (+ i 1)))) the loop gives nothing, and what put! gives is a number.
;;[ja] 値を使わない文では、2 つの腕の型を合わせない。まだ決まらない型どうしを結び付けると、
;;[ja] 値のないループの型(void)が、もう一方の腕の関数の値や引数の型にまで及ぶ。
(define (either! tt tf e)
  (define statement? (hash-ref statements e #f))
  (define (open? t) (tvar? (walk t)))
  (define (one-of-both)
    (cond [(eq? (walk tt) Void) (void-if-open! tf) (value-of tf)]
          [(eq? (walk tf) Void) (void-if-open! tt) (value-of tt)]
          [(and statement? (or (open? tt) (open? tf))) (value-of (if (open? tt) tf tt))]
          [(number-t? (walk tt)) (alike! tt tf) (widest-of (list tt tf))]
          [else (let ([one (fresh-tvar!)]) (unify! one tt) (note-held! one tt) (put! one tf) (value-of one))]))
  (if statement? (unsaid one-of-both) (one-of-both)))
;; The forms whose value nobody takes, as that of an if among the statements of a
;; body: there (if c 1 #f) does not have two kinds of value in one place.
;;[ja] 値を使わない式(本体の途中の文など)。そこの (if c 1 #f) は、1 つの場所に 2 種類の値が来る形ではない。
(define statements (make-weak-hasheq))
(define (statement! e)
  (when (pair? e) (hash-set! statements e #t))
  (match e
    [(or `(begin ,_ ... ,l) `(,(or 'let 'let* 'letrec) ,_ ,_ ... ,l)) (statement! l)]
    [`(if ,_ ,es ...) (for-each statement! es)]
    [`(cond (,_ ... ,ls) ...) (for-each statement! ls)]
    [_ (void)]))
(define (statement-body! f)		; nobody takes what the function F gives
  (match f [`(lambda ,_ ,_ ... ,l) (statement! l)] [`(let ((,x ,g)) ,x) (statement-body! g)] [_ (void)]))

;; The type of the elements, TS, that one vector is made of: as wide as the
;; widest when they are numbers.  Rows, tables and boxes are of one C++ type
;; there: what is learned of one, later too, holds for them all.  In
;; (vector (vector 1 2) (vector 3 4.5)) the first row holds doubles too.
;;[ja] 1 つのベクタの要素にする値 TS の型。数なら最も広いもの。行・表・箱は C++ の型が 1 つなので、
;;[ja] どれかについて分かったことは(後から分かったことも)すべてに当てはまる。
(define (one-element! ts)
  (define known (findf (lambda (t) (not (tvar? (walk t)))) ts))
  (cond [(null? ts) Double]
        [(not known) (car ts)]
        [(number-t? (walk known))
         (for ([t ts]) (alike! known t))
         (widest-of (filter (lambda (t) (number-t? (walk t))) ts))]
        [else (let ([one (fresh-tvar!)]) (for ([t ts]) (put! one t)) one)]))

;; A branch still open beside one without a value -- the loop's own call
;; in (if (= i n) (display a) (lp (+ i 1))) -- has none either, unless
;; something settles it by the end, or a variable is of that type, which has one.
(define open-beside-void '())
(define (void-if-open! t)
  (when (tvar? (walk t)) (set! open-beside-void (cons t open-beside-void))))

;; The types of what the functions take.  One that is a value is no template in
;; C++, and a parameter of it may have a type that nothing says, since nobody
;; calls it.  A function of the top level leaves such a type open where it has it
;; from what it takes itself: a template.  Where another of the FORMS has it, a call
;; that hands on (lambda (i) 2.0), or a function that gives one, no argument
;; tells C++ the type: such a parameter takes integers, and one that is a function
;; whose own types are open takes and gives them.  (Elements of vectors and of
;; tables are settled by themselves, below.)
;;[ja] 関数の引数の型。値としての関数(lambda、内部定義)は C++ のテンプレートにできず、誰も呼ばなければ引数の型が決まらない。
;;[ja] トップレベルの関数が自分の引数として受け取る型なら、開いたままにする(テンプレート)。そうでない所、
;;[ja] たとえば (lambda (i) 2.0) を渡す呼び出しや、それを返す関数に出てくるなら、C++ には型を知る手がかりがないので、整数とする。
;;[ja] 引数が関数で、その引数や戻り値の型が決まらないときも同じ。ベクタと表の要素の型は、後で別に決める。
(define taken '())
(define (settle-taken! forms)
  (define (open-in t [elements? #t])
    (let look ([t t])
      (let ([t (walk t)])
	(cond [(tvar? t) (list t)] [(and (not elements?) (or (vec-type? t) (hash-type? t))) '()] [(pair? t) (append (look (car t)) (look (cdr t)))] [else '()]))))
  (define untold (make-hasheq))
  (unless (null? (append-map open-in taken))
    (for ([f forms])
      (define told (match f [`(define (,name ,_ ...) ,_ ...) (open-in (cadr (walk (hash-ref all-bindings name))))] [_ '()]))
      (let look ([e f])
	(cond [(symbol? e) (for ([t (open-in (hash-ref all-bindings e #f))] #:unless (memq t told)) (hash-set! untold t #t))]
	      [(and (pair? e) (not (eq? (car e) 'quote))) (look (car e)) (look (cdr e))]))))
  (for* ([t taken] [v (open-in t #f)] #:when (hash-ref untold v #f)) (unify! v Int)))

;; The two sides of an eq?, eqv? or equal?, or of a <, have one type, but for
;; numbers: 2 is not eqv? to 2.0, and to be compared with a real makes no
;; integer a real.  A side that nothing else settles has the other's type; so
;; has one that is an integer only by guess, unless an index is made of it.
;;[ja] eq?・eqv?・equal? や < の両辺は同じ型だが、数だけは別。実数と比べたからといって整数を実数に広げない。
;;[ja] ほかに型を決めるものがない側は、もう一方と同じ型にする。整数だと推測しただけの側も同じ(添字になるものは除く)。
(define compared '())			; the pairs of types to look at again
(define (compared! a b)
  (define (open? t) (let ([w (walk t)]) (or (tvar? w) (number-t? w))))
  (if (and (open? a) (open? b)) (set! compared (cons (cons a b) compared)) (unsaid (lambda () (unify! a b)))))
(define (settle-compared!)
  (define (guess! t w) (when (and (tvar? t) (not (hash-ref fed (root t) #f)) (not (makes-index? t))) (raise! t w)))
  (for ([p compared])
    (let* ([a (car p)] [b (cdr p)] [wa (walk a)] [wb (walk b)])
      (cond [(and (number-t? wa) (number-t? wb)) (guess! a wb) (guess! b wa)]
            [else (unsaid (lambda () (alike! a b)))])))
  (set! compared '()))
(define (makes-index? t)
  (let loop ([left (list (root t))] [seen '()])
    (cond [(null? left) #f]
          [(memq (car left) seen) (loop (cdr left) seen)]
          [(hash-ref index-vars (car left) #f) #t]
          [else (loop (append (map root (hash-ref above (car left) '())) (cdr left)) (cons (car left) seen))])))

(define (box-content! bt)
  (let ([w (walk bt)])
    (if (box-type? w)
        (cadr w)
        (let ([c (fresh-tvar!)]) (unify! bt (list 'scm2cpp-box c)) c))))

;; The type of E in ENV.  The groups below are asked in this order, and
;; the first that knows the form answers (#f: not one of its forms): an
;; operation declared by a binding goes before the operators, so it may
;; have the name of one, and the call of a function comes last.
;;[ja] 式 E の型。下の関数に順に尋ね、その形を扱うものが答える(扱わなければ #f)。
(define (infer env e)
  (cond
    [(exact-integer? e) Int]
    [(and (real? e) (inexact? e)) Double]
    [(boolean? e) Bool]
    [(string? e) String]
    [(char? e) Char]
    [(symbol? e) (or (env-ref env e) (fresh-tvar!))]
    [(null? e) Null]
    [(pair? e)
     (or (infer-control env e) (infer-declared-op env e) (infer-binding-form env e)
         (infer-list env e) (infer-vector env e) (infer-table env e)
         (infer-arithmetic env e) (infer-truth env e) (infer-text env e)
         (infer-higher-order env e) (infer-call env e)
         (fresh-tvar!))]
    [else (fresh-tvar!)]))

(define (infer-all env es) (map (lambda (e) (infer env e)) es))
(define (env-set* env xs ts) (for/fold ([en env]) ([x xs] [t ts]) (env-set en x t)))

;; Which form runs, and when: branches and promises.
(define (infer-control env e)
  (match e
    [(or ''() `(quote (,(? symbol? _)))) (empty-list e)]
    [`(quote ,_) Symbol]
    [`(begin ,body ...) (infer-body env body)]
    [`(if ,c ,t ,f)
     (unify! Bool (infer env c))
     (let ([tt (infer env t)] [tf (infer env f)]) (either! tt tf e))]
    [`(if ,c ,t) (unify! Bool (infer env c)) (statement! t) (infer env t) Void]
    [`(cond) Void]
    [`(cond (else ,body ...)) (infer-body env body)]
    [`(cond (,c ,body ...) ,rest ...)
     (unless (eq? c 'else) (unify! Bool (infer env c)))
     (let ([others (cons 'cond rest)])
       (when (hash-ref statements e #f) (statement! others))
       (let ([tt (infer-body env body)] [tr (infer env others)]) (either! tt tr e)))]
    [`(,(or 'when 'unless) ,c ,body ...) (unify! Bool (infer env c)) (infer-statements env body) Void]
    [`(make-promise ,x) (infer env x)]
    [`(delay ,x)
     (let ([t (infer env x)]) (list 'lambda '() (own (held-type t))))]
    ;; the rest of a stream, by which a parameter that nothing is known of is one
    [(or `(force (cdr ,l)) `((cdr ,l)))
     (let ([t (infer env l)] [st (list 'scm2cpp-stream (fresh-tvar!))])
       (if (unify! t st) t (fresh-tvar!)))]
    [`(force ,x)
     (let ([xt (walk (infer env x))])
       (if (fun-type? xt) (caddr xt) (fresh-tvar!)))]
    [_ #f]))

(define (infer-declared-op env e)
  (match e
    ;; An operation a user binding declared: unify the arguments with
    ;; the declared signature and yield the declared result.
    ;; The signature is copied per call: unification of an open vector
    ;; extent rewrites the open side in place (above), which must not
    ;; reach the declaration shared by every call.  Each `number` in it
    ;; is a type of its own then, and a `size` is compared with an integer, as
    ;; the end of a loop is with its variable.
    [`(,(? binding-op? bop) ,args ...)
     #:when (= (length args) (length (binding-op-sig-args bop)))
     (define (for-this-call t)
       (match t ['number (fresh-tvar!)] [(cons a b) (cons (for-this-call a) (for-this-call b))] [_ t]))
     (for ([a args] [t (binding-op-sig-args bop)])
       (if (eq? t 'size) (infer env `(= 0 ,a)) (unify! (infer env a) (for-this-call t))))
     (for-this-call (binding-op-sig-ret bop))]
    [_ #f]))

;; A function, or a loop, whose value has the type RT gives one of the type T.
;; Of no constant length, where it comes out that this has none.
;;[ja] 値の型が RT の関数やループが、型 T の値を返す。T の長さが後で決まらないと分かれば、RT も長さを決めない。
(define (gives! rt t) (unify! rt t) (note-held! rt t))

;; What binds a name, or gives it another value.
(define (infer-binding-form env e)
  (match e
    [`(set! ,(? symbol? x) ,v)
     (let ([tx (or (env-ref env x) (fresh-tvar!))])
       (put! tx (infer env v)) Void)]
    [`(let ((,xs ,vs) ...) ,body ...)
     (let* ([ts (map (lambda (b) (own-name b (infer env (cadr b)) body)) (cadr e))]
            [env2 (env-set* env xs ts)])
       (infer-body env2 body))]
    ;; Sequential binding. Without this clause a let* fell through to
    ;; the application clause, and each binding pair (n 6) was read as
    ;; the call n(6) -- which is how a plain integer variable ended up
    ;; typed as a function of Int in the QAP driver.
    [`(let* ((,xs ,vs) ...) ,body ...)
     (let ([env2 (for/fold ([en env]) ([b (cadr e)])
                   (env-set en (car b) (own-name b (infer en (cadr b)) (cons vs body))))])
       (infer-body env2 body))]
    [`(let ,(? symbol? name) ((,xs ,vs) ...) ,body ...)
     ;; Named let, treated as monomorphic recursion.
     (let* ([ts (for/list ([b (caddr e)] [i (in-naturals)])
                  (own-name b (infer env (cadr b)) body (loop-arguments name i body)))]
            [rt (fresh-tvar!)]
            [env2 (env-set* env xs ts)]
            [loop (list 'lambda ts rt)]
            [env3 (env-set env2 name loop)])
       (hash-set! loops loop #t)
       (gives! rt (infer-body env3 body))
       (value-of rt))]
    [`(letrec ((,xs ,vs) ...) ,body ...)
     (let* ([ts (map (lambda (_) (fresh-tvar!)) xs)]
            [env2 (env-set* env xs ts)])
       (for ([t ts] [v vs]) (unify! t (infer env2 v)))
       (infer-body env2 body))]
    [`(do ((,xs ,inits ,steps ...) ...) (,test ,res ...) ,body ...)
     (let* ([its (for/list ([b (cadr e)])
                   (own-name b (infer env (cadr b)) (list body test res) (cddr b)))]
            [env2 (env-set* env xs its)])
       (for ([s steps] [t its]) (when (pair? s) (put! t (infer env2 (car s)))))
       (infer env2 test)
       (infer-statements env2 body)
       (if (pair? res) (infer env2 (car res)) Void))]
    [`(lambda (,ps ...) ,body ...)
     (let* ([pts (param-types e ps)]
            [rt (infer-body (env-set* env ps pts) body)])
       (set! taken (append pts taken))
       (list 'lambda pts (own (held-type rt))))]
    ;; internal define (already registered at the head of the body)
    [`(define (,name ,ps ...) ,body ...)
     (let* ([ft0 (env-ref env name)]
            [ft (if (fun-type? ft0) ft0
                    (list 'lambda (param-types e ps) (fresh-tvar!)))]
            [pts (cadr ft)] [rt (caddr ft)]
            [env2 (env-set* env ps pts)])
       (set! taken (append pts taken))
       (gives! rt (infer-body env2 body))
       Void)]
    [`(define ,(? symbol? name) ,v)
     (let ([t (or (env-ref env name) (fresh-tvar!))])
       (unify! t (infer env v)) Void)]
    [_ #f]))

;; A cons onto something of which nothing is known yet, a parameter that a caller
;; read later gives a list: only what is still not known after the last round
;; is a pair, for which C++ has no type.
;;[ja] 相手の型がまだ分からない cons。後で読む呼び出しがリストと決めるかもしれないので、最後の周まで組とは決めない。
(define open-conses '())		; (list RESULT CAR CDR), of this round
(define (settle-conses!)
  (for ([c open-conses]) (unify! (car c) (list 'cons (resolve (cadr c)) (caddr c)))))
;; ... and one onto what a function defined in a body gives, which is seen to be
;; a list when all of the body is read, is that list with one more element.
;;[ja] 本体の中で定義した関数の結果への cons は、その関数を読み終えて初めてリストと分かる。分かったものは要素を足したリストにする。
(define (cons-type at dt) (list-or-tuple (cons (elements at) (cdr dt)) (cdr dt)))
(define (settle-list-conses!)
  (define-values (known open) (partition (lambda (c) (let ([dt (walk (caddr c))]) (and (list-type? dt) (pair? (cdr dt))))) open-conses))
  (for ([c (reverse known)]) (unify! (car c) (cons-type (cadr c) (walk (caddr c)))))
  (set! open-conses open))
;; What (reverse L) gives, of a list of the types TS: a list of its own, or a
;; tuple, which it may be as long as there is an element that is not known yet.
;;[ja] (reverse L) の結果の型。要素の型 TS に未定のものがあるうちは組かもしれないので、周の終わりか最後まで決めない。
(define open-turns '())			; (RESULT . TS), of this round
(define (turned ts)
  (if (all-known? ts) (list-or-tuple ts) (let ([v (fresh-tvar!)]) (set! open-turns (cons (cons v ts) open-turns)) v)))
(define (all-known? ts) (or (null? (cdr ts)) (not (ormap (lambda (t) (tvar? (in-its-box t))) ts))))
(define (settle-turns! [now? all-known?])
  (for ([o (reverse open-turns)] #:when (now? (cdr o))) (unify! (car o) (list-or-tuple (cdr o)))))
;; What is gone through by (map F L) or (for-each F L) and is not known after the
;; last round, a parameter of a function that nothing calls, is a list of what F takes.
;;[ja] map や for-each で通るもので、最後まで型が決まらないもの(どこからも呼ばれない関数の仮引数)は、F が受け取るもののリスト。
(define open-walks '())			; (list L F RESULT), of this round
(define (gone-through! lt ft result) (when (tvar? lt) (set! open-walks (cons (list lt ft result) open-walks))))
(define (settle-walks!)
  (for ([w (reverse open-walks)])
    (define one (fresh-tvar!))
    (when (unify! (car w) (list 'list one))
      (match (walk (cadr w))
        [`(lambda (,p) ,r) (unify! one p) (unify! p one) (when (caddr w) (unify! (caddr w) (list-of (list r))))]
        [_ (void)]))))
;; The empty list, '() or by its name '(none12): a list of what the lists have
;; that stand where it does, or, where a stream stands, the end of one.
;;[ja] 空リスト '()。同じ場所に来るリストから要素の型が決まる。ストリームの来る場所では、ストリームの終わり。
(define empty-lists (make-hasheq))	; the types of those of which that is not known yet
(define (empty-list? t) (hash-ref empty-lists t #f))
(define (empty-list e)
  (define (make)
    (let ([v (fresh-tvar!)] [t (list 'list (fresh-tvar!))])
      (hash-set! empty-lists t #t)
      (bind! v t)
      v))
  (match e
    [`(quote (,x))
     (or (declared-type x)
         (let ([v (if (null? inline-stack) (hash-ref! element-vars e make) (make))]) (env-set (hasheq) x v) v))]
    [_ (make)]))
;; Two values in one place for which C++ has no one type, by the form of the top
;; level that says so: the empty list and a number or a vector, a number and #f.
;;[ja] C++ の型が 1 つに決まらない 2 つの値が 1 つの場所に来たもの(空リストと数やベクタ、数と #f など)。
(define met '())			; (PLACE VALUE NAME), types and the name of the function
(define form-read #f)
(define (meet! place value)
  (set! met (cons (list place value (match form-read [`(define ,(or (cons f _) f) ,_ ...) f] [_ #f])) met)))
(define (unsaid thunk) (let ([before met]) (begin0 (thunk) (set! met before))))
(define (scalar-kind t)
  (cond [(number-t? t) "a number"] [(assq t `((,Bool . "#t or #f") (,Char . "a character") (,String . "a string") (,Symbol . "a symbol"))) => cdr] [else #f]))
(define (warn-met)
  (define (kind t)
    (cond [(empty-list? t) "the empty list"]
          [(scalar-kind t)]
          [(vec-type? t) "a vector"]
          [(hash-type? t) "a table"]
          [(fun-type? t) "a function"]
          [else "another value"]))
  (for ([m (remove-duplicates (for/list ([m (reverse met)]) (list (kind (walk (car m))) (kind (walk (cadr m))) (caddr m)))
                              #:key (lambda (m) (sort (take m 2) string<?)))])
    (match-define (list place value name) m)
    (eprintf "warning: ~a stands where ~a does~a; C++ has one type for a place~a~n" value place
             (if name (format " (in ~a)" name) "") (if (equal? value "the empty list") "" ", and the results can differ"))))
;; One that nothing is ever put into is a list of reals, as such a vector is,
;; unless a parameter of a function that nothing calls, of the types ENTRIES,
;; says of what it is: the callers know.
;;[ja] 何も入らないまま終わる空リストは、ベクタと同じく実数のリストとする。ただし、どこからも呼ばれない関数の仮引数(型の
;;[ja] リスト ENTRIES)が中身の型を決めるときは、呼ぶ側に任せて開いたままにする。
(define (settle-empty-lists! entries) (for ([t (of-empty-lists tvar? entries)]) (unify! t Double)))
(define (of-empty-lists found? entries)	; the types in theirs that are FOUND?, but for what the callers know
  (define (in t)
    (let ([t (walk t)])
      (cond [(found? t) (list t)] [(fun-type? t) (append-map in (append (cadr t) (cddr t)))] [(pair? t) (append-map in (cdr t))] [else '()])))
  (remq* (append-map in entries) (append-map in (hash-keys empty-lists))))
;; Lists, and the streams made of a cons and a promise.
(define (infer-list env e)
  (match e
    [`(list ,es ...)
     (let ([ts (infer-all env es)])
       (define (table? t) (let ([t (walk t)]) (or (hash-type? t) (and (box-type? t) (hash-type? (walk (cadr t)))))))
       (when (and (pair? ts) (andmap table? ts)) (for ([t (cdr ts)]) (unify! (car ts) t)))
       (cons 'list (map elements ts)))]
    [`(make-list ,n ,init) (index! env n) (list 'list (elements (infer env init)))]
    [`(car ,l)
     (let ([lt (walk (infer env l))])
       (cond [(stream-type? lt) (cadr lt)]
             [(and (list-type? lt) (pair? (cdr lt))) (cadr lt)]
             [else (fresh-tvar!)]))]
    [`(cdr ,l)
     (let ([lt (walk (infer env l))])
       (cond [(stream-type? lt) (list 'lambda '() lt)]   ; the delayed tail
             [(and (list-type? lt) (pair? (cdr lt))) (if (null? (cddr lt)) lt (cons 'list (cddr lt)))]
             [else (fresh-tvar!)]))]
    [`(cons ,a ,d)
     (let ([at (infer env a)] [dt (walk (infer env d))])
       (cond
         [(and (fun-type? dt) (null? (cadr dt)))
          (let ([st (list 'scm2cpp-stream (elements at))])
            (unify! (caddr dt) st)
            st)]
         [(list-type? dt) (cons-type at dt)]
         [(tvar? dt) (let ([v (fresh-tvar!)]) (set! open-conses (cons (list v at dt) open-conses)) v)]
         [else (list 'cons (resolve at) dt)]))]
    [`(list-ref ,l ,i)
     (index! env i)
     (let ([lt (walk (infer env l))])
       (cond [(not (and (list-type? lt) (pair? (cdr lt)))) (fresh-tvar!)]
             [(and (exact-nonnegative-integer? i) (< i (length (cdr lt)))) (list-ref (cdr lt) i)]
             [else (or (one-type! lt) (cadr lt))]))]
    [`(list-tail ,l ,k)
     (index! env k)
     (let ([lt (walk (infer env l))])
       (when (list-type? lt) (one-type! lt))
       (if (and (list-type? lt) (pair? (cdr lt))) (list 'list (cadr lt)) (fresh-tvar!)))]
    [`(length ,l) (infer env l) Int]
    ;; (where nothing is known of L, as (map (lambda (x) x) l))
    [`(reverse ,l)
     (let ([lt (walk (infer env l))])
       (cond [(and (list-type? lt) (pair? (cdr lt))) (turned (reverse (cdr lt)))]
             [else (let ([v (fresh-tvar!)] [x (fresh-tvar!)]) (gone-through! lt (list 'lambda (list x) x) v) v)]))]
    [`(append ,ls ...)
     (let* ([lts (filter list-type? (map walk (infer-all env ls)))] [ts (append-map cdr lts)])
       (cond [(null? lts) (fresh-tvar!)]
             [(andmap (lambda (t) (several-kinds? (cdr t))) lts) (cons 'list ts)]
             [else (or (list-of ts) (tuple-only! ts) (fresh-tvar!))]))]
    [_ #f]))

;; The type of the elements of the array that the expression E makes, or is the
;; first to put something in, when those are of the type T.  A row's length there
;; is the array's own: it is given up when a row of another length is put among
;; them, wherever that is seen, and the vector itself keeps its own.
;;[ja] 式 E が作る配列(または E が最初に何かを入れる配列)の、要素の型。行の長さは配列の側が持つ。長さの違う行が
;;[ja] 入ると分かったら、配列の行の長さは決まらないものになり、行になったベクタ自身の長さは変わらない。
(define (elements t [e #f] #:made? [made? #f])
  (cond [(vec-type? (walk t))
         (let ([v (if (and e (null? inline-stack)) (hash-ref! element-vars e fresh-tvar!) (fresh-tvar!))])
           (argument! v t unify!)
           v)]
        [else (own t e #:made? made?)]))

;; Vectors.
(define (infer-vector env e)
  (match e
    ;; Vector types use the generator's own form: (make-vector length elem).
    ;; A constant length becomes boost::array, otherwise std::vector.
    [`(make-vector ,n ,init)
     (index! env n)
     (list 'make-vector n (elements (infer env init) e #:made? #t))]
    ['(vector) (list 'make-vector 0 (fresh-tvar!))]
    [`(vector ,es ...)
     (let ([ts (infer-all env es)])
       (list 'make-vector (length es) (elements (one-element! ts) e #:made? #t)))]
    [`(vector-length ,v) (infer env v) Int]
    ;; Indexing constrains the container, not only the other way round.
    ;; A parameter whose only evidence is that it is indexed used to stay
    ;; an unresolved type variable and reach the output as a template
    ;; parameter, which cannot cross extern "C"; binding it to a vector
    ;; of unknown extent gives it a concrete C++ type instead. The extent
    ;; is deliberately left open: 'unsized rather than a length.
    [`(vector-ref ,v ,i)
     (index! env i)
     (let ([vt (walk (infer env v))])
       (cond
         [(and (pair? vt) (eq? (car vt) 'make-vector)) (caddr vt)]
         [(tvar? vt)
          (let ([et (fresh-tvar!)])
            (unify! vt (list 'make-vector 'unsized et))
            et)]
         [else (fresh-tvar!)]))]
    [`(vector-set! ,v ,i ,x)
     (let ([vt (walk (infer env v))] [xt (infer env x)])
       (index! env i)
       (cond
         [(and (pair? vt) (eq? (car vt) 'make-vector))
          (put! (caddr vt) xt)
          (note-write! (caddr vt) xt)]
         [(tvar? vt)
          (let ([et (elements xt e)])
            (unify! vt (list 'make-vector 'unsized et))
            (note-write! et xt))]
         [else (void)])
       Void)]
    ;; A copy has the type of what it copies.
    [`(vector-copy ,x) (infer env x)]
    [`(vector-fill! ,v ,x)
     (let ([vt (walk (infer env v))] [xt (infer env x)])
       (if (vec-type? vt) (put! (caddr vt) xt) (unify! vt (list 'make-vector 'unsized (elements xt e))))
       Void)]
    [_ #f]))

;; Boxes, hash tables and memoised calls.
(define (infer-table env e)
  (match e
    ;; A box's content is the variable's own type, widened by every
    ;; set-box! as a set! widens a plain variable: the content is
    ;; unified directly, never through a fresh variable, since a
    ;; rebinding for widening moves only the variable it is done on.
    [`(scm2cpp-box ,x) (list 'scm2cpp-box (let ([t (own (infer env x) e)]) (if (vec-type? (walk t)) (held-type t) t)))]
    [`(scm2cpp-unbox ,b) (box-content! (infer env b))]
    [`(scm2cpp-keep ,b) (infer env b)]
    [`(scm2cpp-set-box! ,b ,x)
     (put! (box-content! (infer env b)) (infer env x))
     Void]
    ;; Hash tables. The table's key and value types are whatever its
    ;; uses unify them with; a table only ever created stays open and
    ;; is defaulted with the element types below.
    [`(make-hash) (list 'hash (fresh-tvar!) (fresh-tvar!))]
    [`(hash-ref ,h ,k) (table-content! env h k)]
    [`(hash-ref ,h ,k ,d) (let ([dt (infer env d)]) (either! (table-content! env h k) dt e))]
    [`(hash-set! ,h ,k ,x)
     (unify! (infer env h) (list 'hash (own (infer env k)) (elements (infer env x) e)))
     Void]
    [`(hash-has-key? ,h ,k) (table-content! env h k) Bool]
    [`(hash-count ,h)
     (unify! (infer env h) (list 'hash (fresh-tvar!) (fresh-tvar!)))
     Int]
    ;; A memoised call: the table maps the key's bytes (a string) to
    ;; the value of E, which is the value of the whole form.
    [`(memo-call ,h ,e ,ks ...)
     (for ([k ks])
       (match k
         [`(memo-range ,v ,n) (infer env v) (unify! (infer env n) Int)]
         [_ (infer env k)]))
     (unify! (infer env h) (list 'hash String (own (infer env e))))
     (caddr (walk (infer env h)))]
    [_ #f]))
;; what the table H has under a key like K
(define (table-content! env h k)
  (let ([ht (infer env h)] [kt (infer env k)])
    (unless (hash-type? (walk ht)) (unify! ht (list 'hash (fresh-tvar!) (fresh-tvar!))))
    (let ([w (walk ht)])
      (cond [(hash-type? w) (unify! (cadr w) kt) (caddr w)] [else (fresh-tvar!)]))))

;; Operators on numbers.
(define (infer-arithmetic env e)
  (match e
    [`(/ ,args ...) (infer-all env args) Double]
    [`(,(? (lambda (o) (memq o int-ops)) _) ,args ...)
     (infer-all env args) Int]
    [`(,(? (lambda (o) (memq o numeric-ops)) _) ,args ...)
     ;; C++'s arithmetic conversion, not one type for the whole
     ;; expression: 1.0*w is a double but leaves w an int. Tying every
     ;; operand together made a mixed expression force its own operands,
     ;; so (* lam n) with an integer n pinned lam to int no matter what
     ;; the call sites passed. Operands whose type is still open are
     ;; tied to each other -- that is what carries a later call site's
     ;; information backwards -- but a settled numeric operand is left
     ;; as it is and only widens the result.
     (let* ([ts (infer-all env args)]
            [ws (map walk ts)]
            [settled (filter number-t? ws)]
            ;; open must be judged after walking: a type variable already
            ;; bound to a numeric type is settled, and treating it as open
            ;; let a later mixed expression widen it -- an integer loop
            ;; bound became double merely by appearing beside a 1.0.
            [open (filter tvar? ws)])
       (cond
         [(null? settled)
          (let ([r (fresh-tvar!)]) (for ([t ts]) (unify! r t)) (walk r))]
         [else
          ;; An open operand takes the widest settled type rather than
          ;; the narrowest. It stays a type variable bound to that
          ;; type, so a later call site passing something wider still
          ;; widens it -- which is how a parameter first seen in an
          ;; integer context becomes double once a caller says so.
          (let ([widest (foldl wider-number (car settled) (cdr settled))])
            (for ([t open]) (alike! t widest)))
          (widest-of ts)]))]
    [`(,(? (lambda (o) (memq o float-ops)) _) ,args ...)
     (infer-all env args) Double]
    ;; abs has its argument's type.  expt is a double as soon as one
    ;; operand is, an integer when both are; with an operand still
    ;; open the result stays open, as it was before expt had a rule
    ;; (nothing is forced on the operand).
    [`(abs ,x) (infer env x)]
    [`(expt ,a ,b)
     (let ([ts (infer-all env (list a b))])
       (if (andmap (lambda (t) (number-t? (walk t))) ts) (widest-of ts) (fresh-tvar!)))]
    ;; Truncation to an integer; the argument may be any numeric.
    [`(inexact->exact ,x) (infer env x) Int]
    [_ #f]))

;; What has a truth value.
(define (infer-truth env e)
  (match e
    [`(not ,x) (infer env x) Bool]
    ;; and and or are generated as the C++ short-circuit operators, whose
    ;; result is bool.  Scheme would yield the last or first operand
    ;; instead, but the operands here have no common representation to
    ;; return, and the only place these appear is a condition.
    [`(,(? (lambda (o) (memq o '(and or))) _) ,args ...)
     (infer-all env args) Bool]
    [`(,(or 'eq? 'eqv? 'equal?) ,a ,b) (compared! (infer env a) (infer env b)) Bool]
    [`(,(? (lambda (o) (memq o compare-ops)) _) ,args ...)
     (let ([ts (infer-all env args)])
       (when (pair? ts)
         (for ([t (cdr ts)])
           (alike! (car ts) t)
           (when (number-t? (walk t)) (compared! (car ts) t))))
       Bool)]
    [`(,(? (lambda (o) (memq o pred-ops)) _) ,args ...)
     (infer-all env args) Bool]
    [_ #f]))

;; Characters, strings, output and errors.
(define (infer-text env e)
  (match e
    [`(display ,x ,_ ...) (infer env x) Void]
    [`(newline ,_ ...) Void]
    [`(string-append ,args ...) (infer-all env args) String]
    ;; Characters, strings and conversions (scm2cpp.hpp's string_length
    ;; and the rest).  Each argument is unified with the type the C++
    ;; signature takes, so a parameter seen only through one of these
    ;; gets a concrete type rather than a template parameter.
    [`(,(? (lambda (o) (assq o string-ops)) op) ,args ...)
     #:when (= (length args) (length (cadr (assq op string-ops))))
     (let ([sig (assq op string-ops)])
       (for ([a args] [t (cadr sig)])
         (let ([at (infer env a)])
           (if (eq? t 'any) (void) (unify! at t))))
       (caddr sig))]
    [`(substring ,s ,a)
     (unify! (infer env s) String) (unify! (infer env a) Int) String]
    [`(make-string ,n)
     (unify! (infer env n) Int) String]
    ;; (error msg irritant ...) never returns: its type is whatever the
    ;; context needs, so it can sit in either branch of an if.
    [`(error ,args ...)
     (infer-all env args) (fresh-tvar!)]
    [_ #f]))

;; Functions that call a function they are given.
(define (infer-higher-order env e)
  (match e
    ;; (vector-map f v): f's result is the element type of a vector of
    ;; v's extent, whenever that is found out.  vector-for-each and
    ;; vector-fill! only write.
    [`(vector-map ,f ,v)
     (let* ([of (infer env v)]
            [vt (walk of)]
            [et (if (vec-type? vt) (caddr vt)
                    (let ([e (fresh-tvar!)])
                      (unify! vt (list 'make-vector 'unsized e)) e))]
            [rt (result-type! (infer env f) (list et))])
       (define r (fresh-tvar!))
       (unify! r (let ([w (walk vt)] [et (elements rt e #:made? #t)])
                   (if (vec-type? w) (of-length (cadr w) w et) (list 'make-vector 'unsized et))))
       (set! mapped (cons (list r of) mapped))
       r)]
    ;; (map f l) and (for-each f l) over one list.  A list's type is
    ;; (list T ...) with one T per element, all the same type (the C++
    ;; is scm2cpp::list<T>), so map gives one result type per element.
    [`(map ,f ,l)
     (let ([lt (walk (infer env l))])
       (cond
         [(and (list-type? lt) (pair? (cdr lt)))
          (list-of (list (result-type! (infer env f) (list (or (one-type! lt) (cadr lt))))))]
         [else (let ([v (fresh-tvar!)]) (gone-through! lt (infer env f) v) v)]))]
    [`(for-each ,f ,l)
     (statement-body! f)
     (let ([lt (walk (infer env l))])
       (cond [(and (list-type? lt) (pair? (cdr lt))) (result-type! (infer env f) (list (or (one-type! lt) (cadr lt))))]
             [else (gone-through! lt (infer env f) #f)])
       Void)]
    [`(vector-for-each ,f ,v)
     (statement-body! f)
     (let* ([vt (walk (infer env v))]
            [et (if (vec-type? vt) (caddr vt)
                    (let ([e (fresh-tvar!)])
                      (unify! vt (list 'make-vector 'unsized e)) e))])
       (result-type! (infer env f) (list et))
       Void)]
    ;; (dynamic-wind before thunk after) has the value of the thunk.
    [`(dynamic-wind ,b ,t ,a)
     (let ([bt (infer env b)] [tt (infer env t)] [at (infer env a)])
       (result-type! tt '()))]
    [_ #f]))

;; The call of a function: one of the program, or whatever F turns out to be.
;; A vector as an argument.  The parameter is a view of it: the elements are the
;; same, and the length is the parameter's own, one where all the calls agree on
;; it.  The caller learns what the elements are and nothing of the length: the
;; rows of a matrix that is itself a parameter have the length its callers say,
;; whatever else the function gets that is called with a row.
;;[ja] ベクタを実引数にするとき。仮引数はそのベクタを見るだけなので、要素の型は共有し、長さは仮引数が自分で
;;[ja] 持つ(どの呼び出しでも同じなら定数)。呼び出し側に伝わるのは要素の型だけ。行を渡した関数が、ほかで長さの
;;[ja] 違うベクタを渡されても、その行の長さは変わらない。
(define (handed t)
  (let ([w (walk t)])
    (if (vec-type? w) (of-length (cadr w) w) (own t))))
(define (of-length n t [elements (caddr t)]) ; the vector type T once more, with the length N, or with other ELEMENTS
  (let ([r (list 'make-vector n elements)])
    (when (hash-ref kept-open t #f) (hash-set! kept-open r #t))
    r))
(define (unknown-length? t) (and (eq? (cadr t) 'unsized) (not (hash-ref kept-open t #f))))
;; The parameter of the type P gets an argument of the type T; TAKE! is put! where
;; it stays, in the variable of a loop.
(define arguments '())			; (P T TAKE!) of the calls of this round with a vector, or something unknown
(define held '())			; (P T) of this round: a vector, a list or a stream of the type T is in a place of the type P
(define mapped '())			; (R T) of this round: the vector of the type R was made as long as one of the type T
(define (note-held! p t) (when (has-elements? (walk t)) (set! held (cons (list p t) held))))
(define (has-elements? t) (or (vec-type? t) (list-type? t) (stream-type? t)))
(define (value-of t)			; the type of a value that comes out of a place of the type T
  (if (vec-type? (walk t))
      (let ([v (fresh-tvar!)]) (unify! v (resolve t)) (note-held! v t) v)
      (resolve t)))
(define (argument! p t take!)
  (let ([w (walk t)])
    (if (or (vec-type? w) (tvar? w))
        (set! arguments (cons (list p t take!) arguments))
        (note-held! p t))
    (unless (guess? w) (hand! p t take!))))
;; Are the elements of the vector type T what a function's body says of its own
;; parameter, and no caller has said yet?  That is not handed on before the end of
;; the round, when the callers have been read.
;;[ja] 要素の型が、関数の本体が自分の仮引数について言っているだけの見当か。呼び出し側を読み終わる周の終わりまで、先へは渡さない。
(define (guess? t)
  (and (vec-type? t) (tvar? (caddr t)) (not (hash-ref fed (root (caddr t)) #f))
       (let ([e (walk (caddr t))]) (or (tvar? e) (number-t? e)))))
(define (hand! p t take!)
  (let ([wp (walk p)] [w (walk t)])
    (cond [(and (tvar? w) (tvar? wp))
           (unless (eq? w wp)
             (for ([v (list w wp)]) (hash-update! waiting v (lambda (l) (cons (list p t take!) l)) '())))]
          [(and (tvar? w) (vec-type? wp)) (unless (occurs? w wp) (bind! w (list 'make-vector 'unsized (caddr wp))))]
          [(and (vec-type? w) (vec-type? wp) (unknown-length? w)) (take! p (of-length (cadr wp) w))]
          [else (take! p (handed t))])))
;; ... at the end of a round, for as long as something is new: a function may hand
;; on what it has got from another
(define (settle-arguments!)
  (define (known t)
    (let ([w (walk t)]) (cond [(vec-type? w) (list (cadr w) (hash-ref kept-open w #f) (known (caddr w)))] [else (not (tvar? w))])))
  (define new?
    (for/fold ([new? #f]) ([c (reverse arguments)] #:unless (tvar? (walk (cadr c))))
      (match-define (list p t _) c)
      (define before (cons (known p) (known t)))
      (apply hand! c)
      (or new? (not (equal? before (cons (known p) (known t)))))))
  (and new? (begin (settle-arguments!) #t)))
;; ... and at the very end: a vector whose length nobody has said may have any, and
;; two things of which nothing is known are one.  A place has no constant length
;; where a vector in it has none, also when that came out later, by what a call
;; says of the vector, nor have the vectors of a list that is given one with such;
;; the rows in the two are of one C++ type.  A vector of an empty list that never
;; gets one, NOBODYS, is as long as the place wants it.
;;[ja] 最後に。長さを誰も言わなかったベクタは、どんな長さでもよい。何も分からない 2 つは同じ型。中のベクタの長さが
;;[ja] 決まらない場所は、それが後の呼び出しで分かったのでも、長さを決めない。リストの中のベクタも同じ。中の行は、どちらでも
;;[ja] C++ の型が 1 つ。
;;[ja] 何も入らないまま終わる空リストの要素(NOBODYS)は実在しないので、入る場所の長さに合わせる。
(define (close-arguments! nobodys)
  (define (narrower? a b) (and (exact-integer? (cadr a)) (eq? (cadr b) 'unsized)))
  (define (close! p0 t0 rows?)		; is something new?
    (define-values (p t) (values (walk p0) (walk t0)))
    (cond [(and (tvar? p) (tvar? t)) (unless rows? (unify! p t)) #f]
          [(or (eq? p t) (not (has-elements? p)) (not (has-elements? t)) (not (eq? (car p) (car t)))) #f]
          [(not (vec-type? p))		; a list, or a stream: what is in it
           (for/fold ([new? #f]) ([a (cdr p)] [b (cdr t)] #:when (has-elements? (walk b))) (or (close! a b #f) new?))]
          [(and (narrower? p t) (memq t nobodys) (pair? (variables-with t))) (now-is! t p) #t]
          [else (let ([new? (cond [(narrower? p t) (open-length! p)]
                                  [(and rows? (narrower? t p)) (open-length! t)]
                                  [else #f])])
                  (or (close! (caddr p) (caddr t) #t) new?))]))
  (define (other-length? r t)
    (and (vec-type? r) (vec-type? t) (exact-integer? (cadr r)) (not (equal? (cadr r) (cadr t)))))
  (define opened?
    (for/fold ([new? #f]) ([c (append arguments held)]) (or (close! (car c) (cadr c) #f) new?)))
  (when (for/fold ([new? opened?]) ([c mapped] #:when (other-length? (walk (car c)) (walk (cadr c))))
          (or (open-length! (walk (car c))) new?))
    (close-arguments! nobodys)))
;; A vector of integers that a function takes as one of reals is one of reals.  A
;; function called with both kinds has a copy for each by now (derive-call-shapes),
;; so this is where its body, or another call, has made the parameter's elements
;; wider than what it gets here; C++ has no view of the one as the other.
;;[ja] 関数が実数のベクタとして受け取る整数のベクタは、実数のベクタにする。両方の種類で呼ばれる関数は、もう種類ごとの
;;[ja] 写しに分かれている。ここに残るのは、本体や別の呼び出しのために仮引数の要素が渡すものより広くなった場合で、
;;[ja] C++ には、一方を他方として見る方法がない。
(define (widen-arguments!)
  (define (widen! p0 t0)
    (define-values (p t) (values (walk p0) (walk t0)))
    (cond [(and (vec-type? p) (vec-type? t)) (widen! (caddr p) (caddr t))]
          [(and (tvar? t0) (eq? p Double) (eq? t Int)) (raise! t0 Double) #t]
          [else #f]))
  (when (for/fold ([new? #f]) ([c arguments] #:when (vec-type? (walk (car c)))) (or (widen! (car c) (cadr c)) new?))
    (widen-arguments!)))
(define (open-length! t)			; whatever has the vector type T has no length, for good; is there something?
  (let ([some? (pair? (variables-with t))]) (now-is! t (open-vector (caddr t))) some?))
(define (infer-call env e)
  (match e
    ;; inside a body read for one call (infer-call-body!): the calls
    ;; of the program's functions are read the same way
    [`(,(? symbol? f) ,args ...)
     #:when (and call-types (pair? inline-stack) (hash-ref program-functions f #f) (program-name? env f)
                 (not (memq f inline-stack)) (< (length inline-stack) 8)
                 (= (length args) (length (car (hash-ref program-functions f)))))
     (infer-call-body! f (map handed (infer-all env args)))]
    [`(,f ,args ...)
     (let* ([ft (infer env f)]
            [ats (infer-all env args)]
            ;; as they are, but while derive-call-shapes collects
            [ats (if (program-name? env f) (note-call! e f ats) ats)])
       (result-type! ft ats))]
    [_ #f]))
;; F is a name of the top level there, not that of a parameter or a local variable
(define (program-name? env f)
  (and (symbol? f) (hash-ref program-defined f #f) top-env (eq? (env-ref env f) (env-ref top-env f))))
;; ... what a function of the type FT gives for arguments of the types ATS; the
;; variables of a loop keep what they are given
(define (result-type! ft ats)
  (let ([w (walk ft)])
    (cond [(and (fun-type? w) (= (length (cadr w)) (length ats)))
           (for ([p (cadr w)] [t ats]) (argument! p t (if (hash-ref loops w #f) put! unify!)))
           (value-of (caddr w))]
          [else (let ([ps (map (lambda (_) (fresh-tvar!)) ats)] [rt (fresh-tvar!)])
                  (unify! ft (list 'lambda ps rt))
                  (for ([p ps] [t ats]) (argument! p t unify!))
                  rt)])))

(define loops (make-weak-hasheq))	; the types of named lets
;; Infer a body. Internal defines are registered first so that later forms can
;; refer to them.
(define (infer-body env body)
  (define env2
    (for/fold ([en env]) ([e body])
      (match e
        [`(define (,name ,ps ...) ,_ ...)
         (env-set en name (list 'lambda (param-types e ps) (fresh-tvar!)))]
        [`(define ,(? symbol? name) ,_) (env-set en name (fresh-tvar!))]
        [_ en])))
  (when (pair? body) (for-each statement! (drop-right body 1)))
  (for/fold ([t Void]) ([e body]) (infer env2 e)))
(define (infer-statements env body) (for-each statement! body) (infer-body env body))

;;;; ---------------- the vectors each call hands over ----------------

;; What derive-call-shapes collects: call expression -> the function and the
;; types of the arguments, as last read.  A vector's shape is (vec <element
;; shape>), its length left out; that of anything else is _, of what is not
;; yet known #f.
;;
;; A reading has to be one caller's, not the mix of two, and not the
;; lower bound a body gives its own parameter (the 0 of a base case makes
;; the elements integers until a caller says otherwise).  So, while this
;; table is on:
;;   - the functions are inferred callers first, so a parameter has its
;;     caller's type before the calls in its body are read;
;;   - a function is inferred with the first call that may hand it a vector
;;     (first-calls); one that hands over a vector of another shape is kept
;;     out of the unification, and so is an argument not yet known -- its
;;     own callers are to say what it is.
;;[ja] 呼び出しごとに、実引数の型を記録する。ベクタの形は要素の型の入れ子で、長さは見ない。
;;[ja] 呼び出す側の関数から先に推論し、関数ごとに最初の呼び出しと同じ形のものだけを仮引数と単一化する。
(define call-types #f)
(define first-calls (make-hasheq))	; function -> call expression
(define (type-shape t)
  (let ([t (walk t)])
    (cond [(tvar? t) #f]
          [(vec-type? t) (let ([s (type-shape (caddr t))]) (and s (list 'vec s)))]
          [(box-type? t) (let ([s (type-shape (cadr t))]) (and s (list 'box s)))]
          [(symbol? t) t]
          [else '_])))
(define (call-shape e) (map type-shape (cdr (hash-ref call-types e))))
;; The argument types to unify with f's parameters.
(define (note-call! e f ats)
  (cond
    [call-types
     ;; an argument not yet known: what the body does with it says
     ;; what it is, for this call alone, and until it is known
     (define known (map type-shape ats))
     (unless (andmap values known) (infer-call-body! f ats))
     (hash-set! call-types e (cons f ats))
     (let ([ss (call-shape e)])
       (unless (andmap symbol? ss) (hash-ref! first-calls f e))
       ;; a call of another shape goes to another copy: none of
       ;; its arguments is this function's, the numbers beside
       ;; the vector either (the 0.5 added to a real vector made
       ;; the integer vector of the other call real)
       ;;[ja] 形の違う呼び出しは別の複製に行くので、ベクタ以外の実引数も仮引数と単一化しない。
       (define other?
         (for/or ([s ss] [f1 (call-shape (hash-ref first-calls f e))])
           (and (pair? s) (pair? f1) (not (equal? s f1)))))
       (for/list ([a ats] [k known]) (if (and k (not other?)) a (fresh-tvar!))))]
    [else ats]))

;; A call whose arguments are not all known yet -- the parameters of a
;; function nothing calls, an entry -- is read through the body of the
;; function it calls: the body is inferred with the parameters bound to
;; this call's arguments, as if written out at the call.  Nothing of it
;; reaches the function's own type, so two such calls stay apart:
;;
;;   (define (kern y idx tmp itmp n) (copy! itmp idx n) (copy! tmp y n) ..)
;;
;; has idx follow itmp (integers, it is an index) and y follow tmp.
;; Calls met inside such a body are read the same way and not recorded
;; (they are the function's own, sorted once the copies exist).
;;[ja] 実引数の形がまだ分からない呼び出し(入口の仮引数を渡す呼び出し)は、呼ぶ関数の本体を
;;[ja] その実引数で推論して形を決める。関数自身の型には触れないので、呼び出しどうしは混ざらない。
(define program-functions (make-hasheq))	; name -> (parameters . body), top level
(define top-env #f)
(define inline-stack '())
(define (infer-call-body! f ats)
  (let ([d (hash-ref program-functions f #f)])
    (and d top-env
         (= (length (car d)) (length ats))
         (not (memq f inline-stack))
         (< (length inline-stack) 8)
         (let ([env2 (for/fold ([en top-env]) ([p (car d)] [t ats]) (hash-set en p t))])
           (set! inline-stack (cons f inline-stack))
           (begin0 (infer-body env2 (cdr d))
             (set! inline-stack (cdr inline-stack)))))))

;; The definitions of functions, callers before the functions they call
;; (inside a cycle, the one reached from outside first); every other form
;; stays ahead of them in its order.
(define (callers-first forms)
  (define (fun-name f) (match f [`(define (,(? symbol? n) ,_ ...) ,_ ...) n] [_ #f]))
  (define funs (filter fun-name forms))
  (define names (map fun-name funs))
  (define (mentions f)
    (let ([h (make-hasheq)])
      (let loop ([e (cddr f)])
        (cond [(pair? e) (loop (car e)) (loop (cdr e))]
              [(and (symbol? e) (memq e names) (not (eq? e (fun-name f)))) (hash-set! h e #t)]))
      (hash-keys h)))
  (define calls (for/list ([f funs]) (cons (fun-name f) (mentions f))))
  (let loop ([left funs] [done '()])
    (cond
      [(null? left) (append (filter (lambda (f) (not (fun-name f))) forms) (reverse done))]
      [else
       (define (callers-left f)
         (for/or ([g left]) (and (not (eq? g f)) (memq (fun-name f) (cdr (assq (fun-name g) calls))))))
       (define (called-by-done f)
         (for/or ([g done]) (memq (fun-name f) (cdr (assq (fun-name g) calls)))))
       (let ([next (or (findf (lambda (f) (not (callers-left f))) left)
                       (findf called-by-done left)
                       (car left))])
         (loop (remq next left) (cons next done)))])))

;; For the calls of the program's own functions that hand over a vector:
;;   (values ((function . shapes) ...)                   the shape each function is inferred with
;;           (((function shape ...) . call expression) ...))
;; A program the inference stops on gives none.
(define (derive-call-shapes expr)
  (set! call-types (make-hasheq))
  (set! first-calls (make-hasheq))
  (with-handlers ([exn:fail? void])
    (derive-type-hm (match expr
                      [`(begin ,forms ...) (cons 'begin (callers-first forms))]
                      [_ expr])
                    '()))
  ;; what nothing has said anything about is no vector (a number only handed on)
  (define (shape e)
    (let ([ss (for/list ([t (cdr (hash-ref call-types e))] [s (call-shape e)])
                (cond [(pair? s) s] [(or s (tvar? (walk t))) '_] [else #f]))])
      (and (andmap values ss) (ormap pair? ss) ss)))
  (begin0 (values (for*/list ([(f e) first-calls] [s (in-value (shape e))] #:when s) (cons f s))
                  (for*/list ([(e c) call-types] [s (in-value (shape e))] #:when s) (cons (cons (car c) s) e)))
    (set! call-types #f)))
;; Is every index and every length in the program EXPR an integer, as far as the inference sees?
;; A program it stops on is none such.
;;[ja] プログラム expr の添字と長さが、型推論で見てどれも整数か(途中で止まるプログラムは #f)。
(define (whole-indexes? expr)
  (set! call-types (make-hasheq))	; for this, too, it says nothing
  (set! first-calls (make-hasheq))
  (begin0 (with-handlers ([exn:fail? (lambda (e) #f)]) (derive-type-hm expr '()) #t)
    (set! call-types #f)))

;;;; ---------------- entry point ----------------

;;[ja] ============================================================
;;[ja] アルゴリズム W の入口。流れ:
;;[ja]   1. トップレベル define を先に全部環境登録(相互再帰のため)
;;[ja]   2. infer を 3 周 — 単一化は単調なので、後の呼び出し側の情報が
;;[ja]      前の関数へ伝播する(square の x が後から double になる仕組み)
;;[ja]   3. 配列要素型の既定値化(開いたままなら Double)
;;[ja]   4. export — 残った型変数を Unknown-Type シンボルへ。生成器は
;;[ja]      それをテンプレート仮引数にする
;;[ja] 返り値: (環境 リスト, 最終式の型, unknown 一覧)
;;[ja] ============================================================
(define (mentions-symbol? e x)
  (cond [(pair? e) (or (mentions-symbol? (car e) x) (mentions-symbol? (cdr e) x))]
        [else (eq? e x)]))
(define (derive-type-hm expr env-init #:ints [ints (hasheq)])
  (define program? (and (pair? expr) (eq? (car expr) 'begin)))
  (set! int-names ints)
  (set! subst (make-hasheq))
  (set! given-to (make-hasheq))
  (set! all-bindings (make-hasheq))
  (set! names-bound '())
  (set! index-uses '())
  (set! open-beside-void '())
  (set! taken '())
  (set! tuples-only '())
  (set! compared '())
  (set! above (make-hasheq))
  (set! fed (make-hasheq))
  (set! writes (make-hasheq))
  (set! waiting (make-hasheq))
  (set! index-vars (make-hasheq))
  (set! param-vars (make-hasheq))
  (set! element-vars (make-hasheq))
  (set! made-elements (make-hasheq))
  (set! empty-lists (make-hasheq))
  (load-binding!)
  (define env0 (import-init-env env-init))
  (set! declared (and (not program?) env0))
  ;; Register top-level defines first, for recursion and mutual recursion
  (define forms (if program? (cdr expr) (list expr)))
  ;; Only a whole program resets the table: the emitter also asks for
  ;; the type of one anonymous lambda, and the program's own
  ;; definitions still hold inside it.
  (when program?
    (set! program-defined (make-hasheq))
    (set! program-functions (make-hasheq))
    (set! inline-stack '())
    (for ([f forms])
      (match f
        [`(define (,(? symbol? name) ,(? symbol? ps) ...) ,body ...)
         (hash-set! program-defined name #t)
         (hash-set! program-functions name (cons ps body))]
        [`(define (,name ,_ ...) ,_ ...) (hash-set! program-defined name #t)]
        [`(define ,(? symbol? name) ,_ ...) (hash-set! program-defined name #t)]
        [_ (void)])))
  (define env1
    (for/fold ([en env0]) ([f forms])
      (match f
        [`(define (,name ,ps ...) ,_ ...)
         (if (fun-type? (env-ref en name)) en
             (env-set en name (list 'lambda (param-types f ps) (fresh-tvar!))))]
        [`(define ,(? symbol? name) ,_)
         (if (env-ref en name) en (env-set en name (fresh-tvar!)))]
        [_ en])))
  ;; Unification is monotone, so repeating a few times propagates information
  ;; so that x in (square x) becomes double once a later (square guess) is seen.
  ;; A function nothing in the program calls is an entry (every function
  ;; of a -M kernel is one): what its vector parameters are is the
  ;; caller's business, their length above all.  When such a parameter
  ;; goes to a function that also gets an array of constant length, the
  ;; unification gave it that length -- (define (both x n) .. (scale! c 3 2)
  ;; (scale! x n 0.5)) took an x of exactly three elements.  Its extent is
  ;; opened again after every round, and kept open: the function they
  ;; share takes a view of either.
  ;;[ja] どこからも呼ばれない関数(-M の入口)のベクタ仮引数は、長さを決めない。
  ;;[ja] 定数長の配列と同じ関数に渡ると単一化でその長さになっていたので、周ごとに開き直す。
  (define entry-params
    (if program?
        (for*/list ([f forms]
                    [name (in-value (match f [`(define (,(? symbol? n) ,_ ...) ,_ ...) n] [_ #f]))]
                    #:when (and name
                                (not (for/or ([g forms] #:unless (eq? g f)) (mentions-symbol? g name)))
                                (fun-type? (env-ref env1 name)))
                    [pt (cadr (env-ref env1 name))])
          pt)
        '()))
  (define (open-entry-params!)
    (for ([pt entry-params])
      (let ([t (walk pt)])
        (when (and (vec-type? t) (or (exact-integer? (cadr t)) (unknown-length? t))) (open-length! t)))))
  (when program? (set! top-env env1))
  ;; three rounds, and more only while calls still hand on something new
  (define ret
    (let round ([i 1])
      (set! arguments '())
      (set! held '())
      (set! mapped '())
      (set! open-conses '())
      (set! open-turns '())
      (set! open-walks '())
      (set! met '())
      (define t (for/fold ([t Void]) ([f forms]) (set! form-read f) (infer env1 f)))
      (settle-list-conses!)
      (settle-turns!)
      (open-entry-params!)
      (define new? (settle-arguments!))
      (when (> i 1) (settle-compared!))
      (if (or (< i 3) (and new? (< i 9))) (round (+ i 1)) t)))
  (close-arguments! (of-empty-lists (lambda (t) (and (vec-type? t) (unknown-length? t))) entry-params))
  (unless call-types (widen-arguments!))
  (settle-conses!)
  (settle-turns! list?)
  (settle-walks!)
  (settle-empty-lists! entry-params)
  (let ([of-variables (for*/hasheq ([x names-bound] [t (in-value (walk (hash-ref all-bindings x)))] #:when (tvar? t)) (values t #t))])
    (for ([t open-beside-void])
      (when (and (tvar? (walk t)) (not (hash-ref of-variables (walk t) #f))) (unify! t Void))))
  (when program?
    (settle-taken! forms))
  ;; Defaulting. An array's element type can be left open by a program that
  ;; only divides its elements -- (/ a b) is floating whatever a and b are,
  ;; so it says nothing about them. Such an element would become a template
  ;; parameter, which the caller cannot name and which cannot cross
  ;; extern "C". Numbers are the only thing this subset puts in arrays, and
  ;; make-vector already defaults to double when it has nothing to go on, so
  ;; an element type still unbound here is settled the same way. Only element
  ;; types are defaulted: type variables elsewhere are the polymorphism the
  ;; template parameters exist for.
  (for ([x (reverse names-bound)])
    (let loop ([t (walk (hash-ref all-bindings x))])
      (cond [(vec-type? t)
             (let ([et (walk (caddr t))])
               (if (tvar? et) (unify! et Double) (loop et)))]
            [(hash-type? t)
             (for ([x (cdr t)])
               (let ([xt (walk x)])
                 (if (tvar? xt) (unify! xt Double) (loop xt))))]
            [(fun-type? t) (for-each (lambda (a) (loop (walk a))) (cadr t))
                           (loop (walk (caddr t)))]
            [else (void)])))
  (define floating (floating-indices))
  (define more-ints (filter (lambda (x) (not (int-name? x))) (append-map index-names floating)))
  (cond
    [(pair? more-ints)			; infer again, these being integers
     (when call-types (hash-clear! call-types) (hash-clear! first-calls))
     (derive-type-hm expr env-init #:ints (for/fold ([h ints]) ([x more-ints]) (hash-set h x #t)))]
    [(pair? floating) (error 'scm2cpp "an array index or length is inferred floating: ~s" (car floating))]
    [else (when program? (warn-tuples) (unless call-types (warn-met)))
          (export-types ret)]))

;; The types of every name, and of the last form (RET), as the rest of the
;; translator has them.
(define (export-types ret)
  ;; Convert back to the existing form; unresolved type variables become Unknown.
  ;; Remaining type variables are mapped to Unknown-Type symbols, following the
  ;; existing convention: the generator turns those into template parameters.
  (define unknowns '())
  (define tvar->unknown (make-hasheq))
  (define (export t)
    (let ([t (walk t)])
      (cond [(tvar? t)
             (let ([u (hash-ref! tvar->unknown t (lambda () (gensym 'Unknown-Type)))])
               (set! unknowns (cons u unknowns))
               u)]
            [(fun-type? t) (list 'lambda (map export (cadr t)) (export (caddr t)))]
            ;; (a length still open is so for good where the type of a part is asked for later)
            [(vec-type? t) (if (eq? (cadr t) 'unsized) (open-vector (export (caddr t))) (list 'make-vector (cadr t) (export (caddr t))))]
            [(list-type? t) (cons 'list (map export (cdr t)))]
            [(stream-type? t) (list 'scm2cpp-stream (export (cadr t)))]
            [(box-type? t) (list 'scm2cpp-box (export (cadr t)))]
            [(hash-type? t) (list 'hash (export (cadr t)) (export (caddr t)))]
            [else t])))
  ;; all-bindings records every env-set, later bindings winning.
  ;; Overlaying the top level's environment afterwards would reinstate stale
  ;; types, so it is not done.
  (define env-out
    (for/list ([x (reverse names-bound)])
      (let ([t (export (hash-ref all-bindings x))])
        (if (fun-type? t)
            (list x 'lambda (cadr t) (caddr t))
            (cons x t)))))
  (values env-out (export ret) (delete-duplicates unknowns)))
