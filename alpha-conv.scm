#lang racket

(provide 
 op-float->float 
 op-num-num->num
 op-num-num-num   ;
 op-num-num->num
 op-num->bool
 op-num-num->bool
 op-num-num-bool  ;
 op-any-any->bool
 op-any->bool
 op-str->str
 op-str-str ;
 op-lambda->bool-vector
 op-lambda->bool-list 
 op-lambda->bool
 op-lambda-vector
 op-lambda-list
 op-lambda ;??
 op-any-lambda->bool
 op-any-lambda-vector
 op-any-lambda-list
 op-any-lambda ;
 op-any-any-lambda

 uvect-types
 scheme-primitives
 scheme-primitive?
 translated-primitives
 translated-primitive?

 ;compiler-tags 
 constant?

 symbol-envs->gensym 

 var-envs2gensym

 ;primitives 
 ;primitives?  
 alpha-conv
 alphac
 envinvert 
 env2-rename

 ;expr-lambda-name

 pre-alpha-expr-mod
)

(require "list-util.scm")
(require "cl-util.scm")
(require (only-in "schlep-name.scm" c-global-name?))

;(require srfi/1)
;(require mzlib/defmacro)
;

(define op-float->float '(sin cos tan exp log acos asin atan sqrt))
(define op-num-num->num  '(+ - * / remainder quotient max min abs))
(define op-num-num-num op-num-num->num)
(define op-num->bool '(zero? positive? negative? even? odd?))
(define op-num-num->bool (append op-num->bool '( =  >  <  <= >= )))
(define op-num-num-bool op-num-num->bool)
(define op-any-any->bool '(eq? equal? eqv?))
(define op-any->bool '(null? pair? list? vector? number? symbol?  real? exact-integer? integer? inexact? exact? string? boolean? char? ))
(define op-str->str  '(string-append ))
(define op-str-str op-str->str)
(define op-lambda->bool-vector '(vector-filter vector-filter-not vector-count))
(define op-lambda->bool-list '(filter memf findf assf count partition filter-not))
(define op-lambda->bool (append op-lambda->bool-vector op-lambda->bool-list))  
(define op-lambda-vector '(vector-map vector-map! vector-argmin vector-argmax))
(define op-lambda-list '(apply map fold foldl foldr for-each andmap ormap filter-map  append-map argmin argmax))
(define op-lambda (append op-lambda->bool op-lambda-vector op-lambda-list))
(define op-any-lambda->bool '(sort))
(define op-any-lambda-vector '(build-vector))
(define op-any-lambda-list '(build-list sort))
(define op-any-lambda (append op-any-lambda->bool op-any-lambda-vector op-any-lambda-list
'(with-output-to-file with-input-from-file call-with-input-file call-with-output-file call-with-input-string call-with-output-string
)
))
(define op-any-any-lambda
  '(remove remove*  ;;apply lam->bool
))

(define uvect-types
'( 
s8vector	;signed exact integer in the range -(2^7) to (2^7)-1
u8vector	;unsigned exact integer in the range 0 to (2^8)-1
s16vector	;signed exact integer in the range -(2^15) to (2^15)-1
u16vector	;unsigned exact integer in the range 0 to (2^16)-1
s32vector	;signed exact integer in the range -(2^31) to (2^31)-1
u32vector	;unsigned exact integer in the range 0 to (2^32)-1
s64vector	;signed exact integer in the range -(2^63) to (2^63)-1
u64vector	;unsigned exact integer in the range 0 to (2^64)-1
;There are 2 datatypes of inexact real homogeneous vectors (which will be called float vectors):
;datatype	type of elements
f32vector	;inexact real
f64vector	;inexact real
))



;; The builtins and forms the translator gives a meaning of its own:
;; every head the emitter and the inferencer have a clause for, and the
;; runtime's functions (cpp-function-name-correspond-alist); a test in
;; scm2cpp-match.scm holds this list against them.
;;[ja] 翻訳器が意味を与える組み込みと構文の名前。訳す側と推論側の節の先頭、実行時関数の表と
;;[ja] 揃っていることを scm2cpp-match.scm のテストが確かめる。
(define translated-primitives
  '(quote if cond else when unless do begin set! define lambda let let* letrec
    delay force make-promise and or not display newline error dynamic-wind
    + - * / quotient remainder modulo max min abs gcd lcm expt sqrt
    exp log sin cos tan asin acos atan floor ceiling round truncate
    exact->inexact inexact->exact
    bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift
    = < > <= >= zero? positive? negative? even? odd? eq? eqv? equal?
    null? pair? number? symbol? string? integer?
    vector make-vector vector-ref vector-set! vector-length vector-copy
    vector-fill! vector-map vector-for-each
    list make-list list-ref list-tail length reverse append cons car cdr map for-each
    make-hash hash-ref hash-set! hash-has-key? hash-count memo-call memo-range
    string-length string-ref substring string-copy make-string string-append
    string-upcase string-downcase string=? string<? string>?
    char=? char<? char>? char<=? char>=? char-upcase char-downcase
    char-alphabetic? char-numeric? char-whitespace? char->integer integer->char
    number->string string->number string->symbol symbol->string
    ;; the boxes of assignment conversion
    scm2cpp-box scm2cpp-unbox scm2cpp-keep scm2cpp-set-box!))
(define (translated-primitive? op) (and (symbol? op) (memq op translated-primitives) #t))

;; Names that are never free variables of a lambda.  A builtin missing
;; here was captured by a lambda that called it, as a member of unknown
;; type.
(define scheme-primitives
  (
   ;lset-union 
   ;equal?
   append 
   translated-primitives
   op-float->float 
   op-num-num->num
   op-num-num->bool
   op-any-any->bool
   op-any->bool
   op-str->str
   op-lambda
   op-any-lambda
   op-any-any-lambda
   '(
     compose curry curryr case-lambda letrec* let-values let*-values
     define-values call-with-values values struct null take
     last drop take-right drop-right set-car! set-cdr! mamber memq assoc
     assv assq case call/cc call-with-current-continuation string
     quotient/remainder open-input-file read-char eof-object?
     close-input-port
    )
   uvect-types)
  )

(define (scheme-primitive? op)
  (and (symbol? op)
       (memq op scheme-primitives)))

;; (define compiler-tags 
;;   '(string
;;     char short int float double
;;     port 

;;     unknown 
;;     no-type
;;     expand-type
;;     sexpr
;;     type-match-fail
;;     inf
;;     inf-alist
;;     union
;;     subst ref
    

;;     ;;Homogeneous vector	      
;;     homo-vector homo-vector-fix-length homo-list homo-list-fix-length
;;     bool-vector bool-vector-fix-length
;;     homo-alist homo-alist-fix-length
;;     alist alist-fix-length
    
;;     lambda-export
;;     )
;;   )


(define (constant? c)
  (match c
   (`(quote ,x)   #t)
   ( (? number? ) #t)
   ( (? string? ) #t)
   ( (? boolean?) #t)
   ( (? char? ) #t)
   ( _ #f)
   )
  )
;;;debug 
;; (constant? '(+ a b))
;; (constant? ''a)

;; (not-terminal-statment? '(when (= x y) 2 ))
;; (not-terminal-statment? '(cond (= x y) 2 ))
;; (not-terminal-statment? 
;;  '(cond
;;    ((or (<= age 3) (>= age 65)) 0)
;;    ((<= 4 age 6) 50)
;;    ((<= 7 age 12) 100)
;;    ((<= 13 age 15) 150)
;;    ((<= 16 age 18) 180)
;;    (else 200)))
;; (not-terminal-statment? 
;;  '(cond
;;    ((or (<= age 3) (>= age 65)) 0)
;;    ((<= 4 age 6) 50)
;;    ((<= 7 age 12) 100)
;;    ((<= 13 age 15) 150)
;;    ((<= 16 age 18) 180)
;;    ))

(define (invalid-symbol-name-correct s)
  s
  )
			  		  
;; (regexp-replace "\\?" "mi?casa" "--")
;; (regexp-replace "mi" "mi ? casa" "su")
;; (regexp-replace "mi" "mi casa" "su")

;;;----------------------------------------------------------------------------



;; Alpha-conversion. 
;; Every symbol of the expression being converted.  A fresh name must
;; avoid them as well as the names bound so far: renaming a parameter G
;; to G1 in a body that later binds its own G1 would make the two one
;; variable (a LARS kernel with a parameter g and a local g1 had its
;; Gram matrix typed as the local's double).
(define alpha-reserved (make-hasheq))

;; The name must be free in every environment: a number taken in one of
;; them starts the search over with the next number.  (Going on with the
;; remaining environments only gave out a name the earlier ones held, and
;; two variables of a function shared one name and one type.)
;; TAKEN?: of a name, whether it cannot be used for another reason.
(define (symbol-envs->gensym v env-list [k 1] [taken? (lambda (s) #f)])
  ;; Decimal digits: a single character overflowed past 9 into ':' ';'
  ;; '<' -- the QAP core has eleven loops over a.
  (let ([g (string->symbol (string-append (symbol->string v) (number->string k)))])
    (if (or (hash-ref alpha-reserved g #f)
	    (taken? (symbol->string g))
	    (ormap (lambda (env) (assq g env)) env-list))
	(symbol-envs->gensym v env-list (+ k 1) taken?)
	g)))

;; (symbol-envs->gensym 'k '(((x . x ) (y . y) ) ((u . u ) (v . v) )  ((a . a ) (b . b) )   ))
;; => k1
;; (symbol-envs->gensym 'b '(((x . x ) (y . y) ) ((u . u ) (v . v) )  ((a . a ) (b . b) )   ))
;; => b1
;; (symbol-envs->gensym 'b '(((x . x ) (b1 . b) ) ((u . u ) (v . v) )  ((a . a ) (b2 . b) )   ))
;; => b3

(define (var-envs2gensym v env-list-total [taken? (lambda (s) #f)])
  (let ([env-rev-list (map (lambda (l) (map cons-reverse l)) env-list-total)])
  (let loop ([v v] [env-list env-list-total])
    (if (null? env-list) v
	(if (assq v (car env-list))  
	    ;(gensym v)
	    (symbol-envs->gensym v env-rev-list 1 taken?)
	    (loop v (cdr env-list))))))) 


;; (var-envs2gensym 'k '(((x . x ) (y . y) ) ((u . u ) (v . v) )  ((a . a ) (b . b) )   ))
;; =>k
;; (var-envs2gensym 'b '(((x . x ) (y . y) ) ((u . u ) (v . v) )  ((a . a ) (b . b) )   ))
;; => b1
;; (var-envs2gensym 'b '(((b . b ) (b1 . b) ) ((u . u ) (v . v) )  ((a . a ) (b2 . b) )   ))
;; ;=> b3



(define (alpha-conv expr)  
 (hash-clear! alpha-reserved)
 (let walk ([e expr])
   (cond [(symbol? e) (hash-set! alpha-reserved e #t)]
         [(pair? e) (walk (car e)) (walk (cdr e))]
         [else (void)]))
 (let ([env (match expr
  [`(define ,(? symbol? v) ,E1) `((,v . ,v))]
  [`(define ,params ,E ...) (let ([f (car params)])`((,f . ,f)))]
  [`(define-values (,id ...) ,B) (map cons id id)]
  [ _ '() ] )])
   ;(display env)(newline)
   (let-values 
       ([(oex oev ofv oav) (alphac expr env '() 
				    ;; ;; scheme-primitives
				    ;; (map (lambda (x) (cons x x)) (append scheme-primitives compiler-tags ))
				    '())])
     (let* ([oev1 (append oav oev)]
	    [invalid-rename-alist '()]
	    [all-new-name-list (append (map cdr oev1) (map cdr ofv))]
	    [kv-update-invalid-rename-alist
	     (lambda (kv)
	       (let* (
		      [v0 (car kv)]
		      [v1 (cdr kv)]
		      [v2  (invalid-symbol-name-correct v1)]
		      [v3  (if (eq? v1 v2) v2
			       (if (member v2 all-new-name-list)
				   (gensym v2) v2
				   ))]
		      )
		 (unless (equal? v1 v3)
			 (lstack-push!
			  (cons v1 v3) 
			  invalid-rename-alist))
		 ;(display (list v0 v1 v2 v3 (equal? v1 v3)))(newline)
		 ))]
	    )
       (for-each kv-update-invalid-rename-alist	oev1)
       (for-each kv-update-invalid-rename-alist	ofv)
       ;(display (list invalid-rename-alist all-new-name-list  oex oev1 ofv) )(newline)       
       ;(values oex oev1 ofv)
       (values 
	(cl:sublis invalid-rename-alist oex) 
	(map (lambda (kv ) (cons (car kv) ( cl:sublis invalid-rename-alist (cdr kv)))) oev1) 
	(map (lambda (kv ) (cons (car kv) ( cl:sublis invalid-rename-alist (cdr kv)))) ofv)
	)
      ))))

;; The entries of the environment NEW that OLD does not have, in order.
;; An environment holds every variable met so far and this is asked at
;; every definition and binding, so OLD is looked up in a hash: pair by
;; pair (remove*) it was 90% of the time of a program of 3000 lines.
;;[ja] 環境 NEW のうち OLD に無い項目を順に返す。環境はそれまでの全変数を
;;[ja] 持ち、定義と束縛のたびに問われるので、OLD はハッシュで引く。
(define (entries-added old new)
  (if (eq? old new)
      '()
      (let ([had (make-hash)])
	(for ([e (in-list old)]) (hash-set! had e #t))
	(for/list ([e (in-list new)] #:unless (hash-ref had e #f)) e))))

(define (alphac expr env freev env-apend-after)
  ;; (define env-apend-after null) ;;not in current scove var env
  (define (addedenv add-env) (append add-env env))
  (define (envup add-env) (set! env (append add-env env)))
  (define (freeup add-env) (set! freev (append add-env freev)))
  (define (apend-after-up add-env) (set! env-apend-after (append add-env env-apend-after)))
  (define (var-gen var) (var-envs2gensym var (list env freev env-apend-after)))
  (define (var-gen-cons var) (cons var (var-gen var))) 
  (define (var-gen-single-env var) (list (var-gen-cons var))) 
  (define (freeup-var var)    (freeup (var-gen-single-env var))     (cdar freev ))
  (define (envup-var var)    (envup (var-gen-single-env var))     (cdar env ))
  (define (rename v)
    (cond ((assq v env) => cdr)
	  ((assq v freev) => cdr)
	  ;((assq v env-apend-after) => cdr) ;;;;;bug no include
	  (else (freeup-var v) )))
  (define (ace ex ev)  (let-values ([(oex oev ofv oav) (alphac ex ev freev env-apend-after)]) ;;add sub tree env to current env
      (set! env oev) (set! freev ofv) (set! env-apend-after oav)  oex)) 
  (define (ac e) (ace e env)) ;ac=alpha-conv simple
  (define (acea ex ev) (let-values ([(oex oev ofv oav) (alphac ex ev freev env-apend-after)]) ;;add sub tree env to after current scope env
    (let* ([ev-deff (entries-added ev oev)] ;;ev = previous env before call alphac
	   [av-deff (entries-added env-apend-after oav)]
	   [av-new (append av-deff ev-deff env-apend-after)]
	   )
      ;(display (list 'acea  oex oev ofv oav ev-deff av-deff))(newline)		 
      (set! env-apend-after av-new) ;;ev = previous env before call alphac
      (set! freev ofv)
      ;(display (list 'acea2  env freev env-apend-after ev))(newline)
      oex)))
  (define (aca e) (acea e env))
  (define (fresh-params-env params) (map var-gen-cons params))
  (define (fresh-vars-env bindings) (map (lambda (b) (var-gen-cons (car b))) bindings))
  
  ;; (define (lambda-flattened-args-update params) 
  ;;   (let [fresh-params (fresh-params-env params)]
  ;; 	(envup (reverse fresh-params))
  ;; 	(map cdr fresh-params) ))
  (define (lambda-args-update params)
    (let ([fresh-params-rev-env (fresh-params-env (reverse (flatten params)))])
      ;(display fresh-params-rev-env)(newline)
      (envup fresh-params-rev-env)
      ;(apend-after-up fresh-params-rev-env)
      ;(display env)(newline)
      (map-tree rename params)))
    ;; (let ([e (last-pair params)])
    ;;  (if (pair? e)
    ;;   (let* ([params2
    ;; 	      (lambda-flattened-args-update
    ;; 	       (append (drop-right params 1) `(,(car e) ,(cdr e))))]
    ;; 	     [e1 (take-right params2 2)]
    ;; 	     [e2 (cons (car e1) (cadr e1))])
    ;; 	(append (drop-right  params 2) e2))        
    ;;   (lambda-flattened-args-update params)))) 

  (define (define-function-return params E)
    ;(display (list 'define-function-return params E))(newline)
    (let* ([fname (rename (car params))]
	   [args (cdr params)]
	   ;[fresh-params (fresh-params-env (cdr params))]
	   [fname1 (rename fname)]
	   [args1 (lambda-args-update args)]
	   )
	;(envup (reverse fresh-params))
	`(define (
		  ;; ,(rename fname) 
		  ,fname1
		  . 
		  ;; ;; ,(map cdr fresh-params) 
		  ;; ,(lambda-args-update args)
		  ,args1
		  )
		,@(aec-body E))))
  (define (lambda-type-return type params E)
    (let* ([fresh-params (fresh-params-env params)])
	   ;;(new-env (addedenv fresh-params))
	;(envup (reverse fresh-params))
	;; (display (list 'lambda-type-return type fresh-params `(,type ,(map cdr fresh-params)))) (newline)
	`(,type
	  ,(lambda-args-update params)
	  ;,(map cdr fresh-params)
	  ,@(aec-body E))))
  (define (define-symbol-return  v E1)
      (let* ((fresh-params  (var-gen-single-env v)))
	(envup fresh-params)
	`(define ,(cdar fresh-params) ,(aca E1))))
  (define (define-values-return id B)
    (let* ((fresh-params (fresh-params-env id)))
      (envup (reverse fresh-params))
      `(define-values ,(map cdr fresh-params) ,(aca B))))
  (define (aec-body exprs)
    ;(display (list 'aec-bosy exprs env freev env-apend-after))(newline) 
    ;(display (list 'aec-bosy exprs))(newline) 

    ;;;;; update define
    (for-each (lambda (e) (match e
    	[`(define ,(? symbol? v) ,E1) (envup (var-gen-single-env v))]
    	[`(define ,params ,E ...)   (envup (var-gen-single-env (car params)))]
    	[`(define-values (,id ...) ,B) (envup (reverse (fresh-params-env id)))]
	[ _ null ]
    	))   	 exprs)

    (map (lambda (e) (match e 
	[`(define ,(? symbol? v) ,E1)  
	 ;(define-symbol-return  v E1)
	 `(define ,(rename v) ,(aca E1))
	 ]
	[`(define ,params ,E ... )
	 ;(set! env (remove (assq (car params) env) env));;remove curerent  f name from current env
	 ;(display (list (assq (car params) env) env))(newline)
	 (let* ((ret (aca e))
		;(defcons (assq (car params) env-apend-after)) ;func name add after
		;(defenv  (list defcons))
		)
           ;(display (list 'aec-bosy2 defenv defcons env-apend-after))(newline) 
	   ;(envup defenv);;;aleady current envup in update define
	   ;(set! env-apend-after  (remove defcons  env-apend-after))
	   ret)]
	[`(define-values (,id ...) ,B) 
	 ;(define-values-return id B)
	 `(define-values ,(map rename id) ,(aca B))
	 ]
	[ _ (aca e)]
	))
	 exprs)
    )
  (define (aec expr)    
    ;(display (list 'aec expr))
    (match      expr	        

     (`(quote ,x)	    expr)
     ;(`(quote ,x)	    `(quote ,(ac x)))

     ((? constant? c) expr)

     ;[(? symbol?)	    (rename expr)]
     [(? symbol?)
      ;(when (and (assq expr env) (scheme-primitive? expr)) (envup  (list (cons expr  (gensym expr)))))
      ;(display env)
      (rename expr)]

     (`(set! ,v ,E1)	    `(set! ,(rename v) , (ac E1)))
     (`(begin ,E ...) `(begin ,@(aec-body E)))
     [`(define ,(? symbol? v) ,E1)  
      ;(define-symbol-return  v E1)) ;;need eval oder after E1 then v envup
      `(define ,(rename v) ,(ac E1))
      ]
     [`(define-values (,id ...) ,B) 
      ;(define-values-return id B)
      `(define-values ,(map rename id) ,(ac B))
      ]
     [`(define ,params ,E ... )
      ;;(lambda-type-return 'define params E)
      ;;(envup (var-gen-single-env (car params)))
      (define-function-return params E)
      ;; (let ([vars (cdr params)][f (car params)])`(define (,(rename f) cdar fresh-params) ,(ac E)))))
      ]
     [`(lambda ,params ,E ... ) 
      (lambda-type-return 'lambda params E)]
     [`(let ,(? symbol? v) ,bindings ,E ... )  ;;named let
      ;; the first values are outside the loop: (let loop ((l l)) ..)
      (let* ((firsts (map (lambda (b) (aca (cadr b))) bindings))
	     ;; in the value of a top-level variable a loop is a C++ function
	     ;; beside those of C's headers: y1, of a loop y, is one
	     (fresh-params (list (cons v (var-envs2gensym v (list env freev env-apend-after) c-global-name?))))
	     (fresh-vars (fresh-vars-env bindings)))
	(envup fresh-params) (envup fresh-vars)
	`(let ,(cdar fresh-params)
	   ,(map (lambda (v e) (list (cdr v) e)) fresh-vars firsts)
	   ,@(aec-body E)))]
     ;; (`(let ,bindings ,E ... )
     ;;  (let* ((fresh-vars (fresh-vars-env bindings)))
     ;; 	(envup fresh-vars)
     ;; 	`(let ,(map (lambda (v e) `(,(cdr v) ,(aca (cadr e))))
     ;; 		    fresh-vars  bindings)
     ;; 	   ,@(aec-body E))))
     [`(let ((,X ,V) ... ) ,E ... )
      (let* ((vs (map aca V))
	     (xs (map envup-var X)))
	`(let ,(map list xs vs)
	   ,@(aec-body E)))]
     [`(let* ((,X ,V) ... ) ,E ... )
      (let ((xvs (map (lambda (x v) 
			(let* ((vv  (aca v )) 
			       (xx (envup-var x)))
			  (list xx vv)))
			X V )))
	`(let* ,xvs ,@(aec-body E)))]
     ;; [`(let* ,E ... ) (ac `(let . ,E)) ] 
     [`(letrec ((,X ,V) ... ) ,E ... )
      (let* ((xs (map envup-var X))
	     (vs (map aca V)))
	`(letrec ,(map list xs vs)
	   ,@(aec-body E)))]
     [`(letrec* ,E ... ) (ac `(letrec . ,E)) ] 
     ;; The termination clause is (test result ...), and the result may be
     ;; absent -- ((= i n)) is the ordinary shape for a loop run for effect.
     ;; A two-element pattern did not match it, so the whole form fell
     ;; through to the generic walk and the loop variables were never bound:
     ;; they escaped as free variables, and a lambda enclosing such a loop
     ;; tried to capture them.
     [`(do  ((,X ,V ,N) ...) (,L ,R ...) ,E ... )
      (let* ((vs (map aca V))
	     (xs (map envup-var X))
	     (ns (map aca N))
	     (ls (aca L))
	     (es (aec-body E))
	     (rs (map aca R))
	     )
     	`(do ,(map list xs vs ns) (,ls ,@rs) ,@es))]
     ;; [`(do  ,bindings ,pred ,E ... )
     ;;  (let* ((fresh-vars (fresh-vars-env bindings)))
     ;; 	(envup fresh-vars)
     ;; 	`(do ,(map (lambda (v e) `(,(cdr v) ,(aca (cadr e)) ,(aca (caddr e))))
     ;; 		    fresh-vars  bindings)
     ;; 	     ,(map aca pred)
     ;; 	   ,@(aec-body E)))]
     [`(let-values ([(,id ...) ,val-expr] ...) ,body ...)      
      (let* ((vs (map aca val-expr))
	     (xs (map (lambda (x) (map envup-var x)) id)))
	`(let-values ,(map list xs vs)
	   ,@(aec-body body)))]
     [`(let-values* ([(,id ...) ,val-expr] ...) ,body ...)      
      (let ((xvs (map (lambda (x v) 
			(let* ((vv  (aca v )) 
			       (xx (map envup-var x)))
			  (list xx vv)))
			id val-expr )))
	`(let* ,xvs ,@(aec-body body)))]


     (`(if     ,E1 ,E2 ,E3)	    `(if ,(aca E1) ,(aca E2) ,(ac E3)))
     ;(`(if ,E1 ,E2)	    `(if   ,(aca E1) ,(ac E2)))
     (`(if     ,E1 ,E2)	    `(when ,(aca E1) ,(ac E2)))
     (`(when   ,E1 ,E2)	    `(when ,(aca E1) ,(ac E2)))
     (`(unless ,E1 ,E2)	    `(unless ,(aca E1) ,(ac E2)))
     ;; more than one body form: the forms as one begin
     (`(when   ,E1 ,E2 ,E3 ...)  `(when ,(aca E1) ,(ac `(begin ,E2 ,@E3))))
     (`(unless ,E1 ,E2 ,E3 ...)  `(unless ,(aca E1) ,(ac `(begin ,E2 ,@E3))))
     [`(cond ,E ...)
      (let* ([clauses (drop-right E 1)][last-clause (last E)] )
	 `(cond ,@(map 
		   (lambda (x) 
		     (match
		      x
		      [`(,T => ,B)
		       `(,(aca T) => ,(if (scheme-primitive? B) B (aca B)))]
		      [`(,T) `(,(aca T))]
		      [`(else ,B ...) `(else ,@(cdr (aca `(begin . ,B))))]
		      [ _
		       (cdr (aca `(begin . ,x)))
		       ]
		      ))
		   ;clauses 
		   E
		   ) 
		;; ,(match last-clause 
		;; 	[`(else ,E1 ... ) 
		;; 	 `(else . ,(aec-body E1))] 
		;; 	[ _ (aec-body last-clause)])
		)
	 )
      ]
     [`(case ,E1 ,E ...) ;; (display (list 'case-alpha E))(newline)
      `(case ,(aca E1)
           ,@(map (lambda (x) ;; (display x)(newline)
		      (cons (match (car x)  
				   ['else  'else] 
				   [_ (map aca (car x))]) 
			    (cdr (aca `(begin . ,(cdr x)))))) E )) ]
     (`(,E0 . ,Es)
      `(,(if (scheme-primitive? E0) E0 (aca E0))
	,@(map aca Es)))
     (_      
      (error "unknown-expression in aplha" expr)
      (list 'unknown_expression expr)
      )
     )
    ) 
  ;; (values (aec expr) (append env-apend-after env) freev)
  (let ((oex (aec expr)))
    ;; (display (list oex env freev env-apend-after)) (newline)
    (values oex env freev env-apend-after))
  )

;;;;;;;;;

;; (alpha-conv 
;; '
;; (begin 
;;   (set! x 3)
;;   (let* ((x 20))
;;     (let* ((a (let* ((x 10)) (+ x 3))))
;;       (set! x 2))
;; )))

;; (alpha-conv '(do ((n1 n (- n1 1)) (p n (* p (- n1 1)))) ((= n1 1) p)))

;;;----------------------------------------------------------------------------

(define (envinvert env)
  (map (lambda (e) (cons (cdr e) (car e))) env))

;; (envinvert '((x . X)  (y . Y  )))

(define (env2-rename v env-inv-alpha env-inv-free)
  (cond 
   ((assq v env-inv-alpha) => cdr)
   (else 
    (cond 
     ((assq v env-inv-free) => cdr)
      (else v
	    )))))
;;;;;usage 
;; (define expr '(define (f x y ) (display x) (display y) (+ x y )))
;; (let-values ([(expr-aplha env-alpha env-free)     (alpha-conv expr)])
;;   (display env-alpha)(newline)
;;   (let ((v (cdr (car env-alpha))))
;;     (display v) (newline)
;;     (display (env2-rename v (envinvert env-alpha) ( envinvert env-free)))
;;   ))


;;;----------------------------------------------------------------------------

;; (alpha-conv
;;  '(define (f y) 
;;     (let ((z (lambda (x y) (+ x y))) )
;;     (lambda (u v)  (+ u v))
;;     ;0
;;     )))

;; (alpha-conv '(let ((z (lambda (x127 y128) (+ x127 y128)))) (lambda (u v) x (+ u v))))

;; (require "list-util.scm")
;; (define tmp-exp (s-read "fft.sc"))
;; (set! tmp-exp (cons 'begin tmp-exp))
;; (alpha-conv tmp-exp)

;; C++ starts at main, so the statements at the top level go into it, in
;; order.  The body of the program's own main stands where the program
;; calls it, (main) at the top level -- a call left there would be main
;; calling itself without end -- or after them all when it does not.
;;[ja] C++ は main から始まるので、トップレベルの文は main に順に入れる。プログラム自身の
;;[ja] main の本体は、トップレベルで (main) と呼んでいればそこに、呼んでいなければ最後に置く。
(define (extract-main expr)
  (define forms (match expr [`(begin ,E ...) E] [_ expr]))
  (define main-body '())
  (define main-expr '())
  (define (add! es) (set! main-expr (append (reverse es) main-expr)))
  (define (mod-top ex)
    (match 
     ex
     [ `(define (main . ,X) ,E ...) (set! main-body E) #f]
     [ `(define ,E ...) #t]
     [ `(define-values ,E ...) #t]
     [ `(define-record-type ,E ...) #t]
     [ '(main) (add! main-body) #f]
     [ _ (add! (list ex)) #f]))
  (let* ([body (filter mod-top forms)]
	 [_ (unless (member '(main) forms) (add! main-body))]
	 [body2 
	  (if (null? main-expr)
	      body
	      (append body
		      `((define (main) (begin ,@(reverse main-expr) 0)))))])
    ;(display (list expr1 body body2))(newline)
	`(begin . ,body2)))

(define (pre-alpha-expr-mod expr)
  (define lambda-names '())
  (define (rn expr)
    (match
     expr
     [`(lambda ,params ,E ... )
      (let ((lname (gensym 'lambda)))
	(set! lambda-names (cons lname lambda-names))
	`(let ((,lname (lambda ,params ,@(map rn E))))
	   ,lname))]
     [`(if     ,E1 ,E2)	    `(when ,(rn E1) ,(rn E2))]
     ;[`(begin ,E ... )      

     [ (? pair?)
       (map rn expr)]
     [ _ expr]
     ))
  ;; (let ((r 
  (rn   (extract-main expr))
  ;))
  ;;   (values r lambda-names))
  )








     



;; (define (post-alpha-conv-mod  expr env freev)
;;   (define (ac ex)
;;     (match 
;;      ex
;;      [`(let ,(? symbol? V) ,bindings ,E ... )  ;;named let
;;       (cond 
;;        [(assoc V env) (set! env (alist-cons-update V V env))]
;;        [(assoc V freeb) (set! freev (alist-cons-update V V freev))])
;;       (map 
;;       (map ac E)
;;       ]
;;     ))
