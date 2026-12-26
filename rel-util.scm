;#lang racket

(module myutil racket

(provide 
 listo

 eq-caro
 memo

 <=in-order-list

 reduceo
 foldlo

 ;add-tailed-membero

 for-kanren
 for-conde-kanren

 reify-symbol?

 reify-lset-list-in-sexp

 list->correspond-rel

 refine-rel-conditional-result

 ;type-env-match->type-env-rel-var

 scm?->rel
 varo varo*
 =<=force
 ;=/=regid
 ;==-instance
)

;; (require "mk.scm")
;; (require "ck.scm")
;; (require "miniKanren.scm")
;; (require "tree-unify.scm")
;; (require "matche.scm")
;; (require "neq.scm")
;; (require "tester.scm")

(require rkanren)

(require "alist-util.scm")
(require "list-util.scm")

; 3.5
(define (listo l)
  (conde
   ((nullo l) succeed)
   ((pairo l)
    (fresh (d)
	   (cdro l d)
	   (listo d)))))
 
; 3.54.1
(define (eq-caro l x) (caro l x))
;;(run* (q) (eq-caro '(1 2) q)) ;;=> '(1)

(define (memo x l out)
  (conde
   ((nullo l) fail)
   ((eq-caro l x) (== l out))
   ((fresh (d)
     (cdro l d)
     (memo x d out)))))

;; (define (last-pair-and-drop-reco l x y )
;;   (fresh (c d)
;; 	 (conda
;; 	  [(conso c d l)
;; 	   (conda 
;; 	    [(pairo d)
;; 	     (last-pair-and-dropod d x y)]
;; 	    [ (== x l) ])]
;; 	  [(== l x)])))



(define (<=in-order-list x y l)
  (fresh (xl)
    (memo x l xl) 
    (membero y xl)))

;(run* (q) (<=in-order-list 4 q '(1 2 3 4 5 6) )) ;;  '(4 5 6)
;(run* (q) (<=in-order-list 0 q '(1 2 3 4 5 6) ))
;(run* (q) (<=in-order-list 1 q '(1 2 3 4 5 6) ))

(define (foldlo fo e0 ls q)
    (conde
      [(nullo ls ) (== q e0)]
      [(fresh (a d a^)
          (conso a  d ls)
          (fo a e0 a^)
          (foldlo fo a^ d q))]))

;; (run* (q)        (foldlo conso '() '(1 2 3) q))

(define (reduceo fo ls q)  
  (fresh (a d)
	 (conso a d ls)	 
          (foldlo fo a d q)))

;; (run* (q) (reduceo conso '( () 1 2 3) q))

(define (for-kanren ps)
  (if 
   (null? ps)
   succeed
   (conde
    [(nullo ps)]
    [(car ps)
    ;(cadr ps)
    (for-kanren (cdr ps))
    ])
   ))

;; (define rel-ps (list (== 1 1) (== 2 2) ) )
;; (run* (q) (for-kanren  rel-ps))
;; (run* (q) (for-kanren  '()))
;; (let* (
;;        [n 0]
;;        [env `((x . ,(var 'x))  
;; 	      (y . ,(var 'y))   
;; 	      (z . ,(var 'z))  ) ]
;;        [ps (map (lambda(kv)
;; 		  (set! n (+ 1 n ))
;; 		  (== (cdr kv) n)) 
;; 		env  )   ]
;;        )
;;   (run* (q) (for-kanren ps) (== q env) )
;; )
;; ;;=>'(((x . 1) (y . 2) (z . 3)))

;; (let* (
;;        [n 0]
;;        [env `((x . ,(var 'x))  
;; 	      (y . ,(var 'y))   
;; 	      (z . ,(var 'z))  ) ]
;;        [ps (list
;; 	    (conde 
;; 	     [(== (cdr (assoc 'x env)) 
;; 		  (cdr (assoc 'y env))) ]
;; 	     [(== (cdr (assoc 'x env)) 
;; 		  (cdr (assoc 'z env))) ])	    
;; 	    (== (cdr (assoc 'x env))  1)
;; 	    )
;; 	]       
;;        )
;;   (run* (q) (for-kanren ps) (== q env) )
;; )
;; ;;=> '(((x . 1) (y . 1) (z . _.0)) ((x . 1) (y . _.0) (z . 1)))

(define (for-conde-kanren l)
  (if (null? l)
      ;succeed
      fail
      (conde 
       [(car l)]
       [ (for-conde-kanren (cdr l) )])
      ))

;; (let* (
;;        [ x (var 'x)]
;;        [ y (var 'y)]
;;        [ z (var 'z)]
;;        [rel-ps 
;; 	(list 
;; 	 (== z x)
;; 	 (== z 2)
;; 	 )]
;;        [p0
;; 	 (conde
;; 	  [(car rel-ps)]
;; 	  )
;; 	 ]
;;        )
;;   (run* (q) 
;; 	;p0
;; 	(for-conde-kanren rel-ps)
;; 	(== q (list x y z))
;; ))



(define (list->correspond-rel l1 l2)
  (let* ([env '()] 
	 [ll1 (map-tree
	       (lambda (x) 
		 (let ([v (var x)])
		   (set! env `( (,x . ,v)  . ,env ))
		   v)) l1 ) ])
    (run* (q) (== ll1 l2)(== q env))
   ))

;; (list->correspond-rel '(x (y z )) '(1 (a 3)))
;; ;;=> '(((z . 3) (y . a) (x . 1)))
;;(list->correspond-rel '(x . y) '(1 (a 3)))
;(list->correspond-rel '(x ) '(1 (a 3)))
;; (list->correspond-rel '(x (y z )) '(1 3)) ;;fail
;; ;;=> '(((z . 3) (y . a) (x . 1)))
;; (list->correspond-rel '(x . y) '(1 (a 3)))
;; (list->correspond-rel '(x ) '(1 (a 3))) ;;fail '()

(define (refine-rel-conditional-result l)
  (remove-duplicates
   (map 
    (lambda (x)
      (match 
       x
       [`(,Expr : ,Cond ) Expr]
       [_ x]))
       ;(if (member ': x) (remove*  (member ': x) x)x)
  ;(filter 
   ;(lambda (x) (not (member ': (flatten x))))   
	  (remove-duplicates l)
	  )))





(define (reify-symbol? x)
  (if (symbol? x)
      (regexp-match
       #rx"_.[0-9]+"
       (symbol->string x))
      false))

;(reify-symbol? '_.23)
;#rx"aa?" 
;(regexp #rx"_.[0-9]+"  "_.123")
;(regexp-split #rx"_.[0-9]+"  "_.123a") 
;(regexp-split #rx"_.[0-9]+"  ".123a") 
;(regexp-match #rx"_.[0-9]+"  "_.123") 
;(if false "a" "b")


(define (reify-lset-list-in-sexp expr)
  (remove-duplicates (filter reify-symbol? (flatten expr))))

;(reify-lset-list-in-sexp '(list x (list x y _.0 )))

    
    






(define (scm?->rel f? . xs)
  (goal-construct (scm?->rel-c f? xs)))

(define (scm?->rel-c f? xs)
    (lambdam@ 
     (a : s c )
     (let loop-xs ((x (car xs)) (xr (cdr xs)) (xo '() ))       
	   (let ((x (walk* x s)))
	     (cond
	      ;[(var? x) #f]
	      [(any/var? x) a]
	      ;[(pair? x)	      		 
	      ; (loop (car x)) (loop (cdr x))
	      ; ] 
	      [(null? xr)(if (apply f? (reverse (cons x xo))) a #f)]
	      (else
	       (loop-xs (car xr) (cdr xr) (cons x xo))))))))

	       	     
;; (run* (x) (== x 3)
;;       (scm?->rel number? x));=>(3)


;; (run* (q) 
;;       (fresh (x y)
;;       (== x 3)
;;       (== y 5)
;;       (scm?->rel <  x y)
;;       (conso x y q)
;;       )) ;=> '((3 . 5))


;; (run* (x) (== x 'a)
;;       (scm?->rel number? x));=>'()

;; (run* (x) (scm?->rel number? x) 
;;       (== x 3))  ;=>(3)
;; (run* (x) (scm?->rel number? x));=> '(_.0)

;; (run* (q)
;;       (fresh (x y)
;;       (== x  3)
;;       (== y  5)
;;       (scm?->rel < x y)
;;       (conso x y q)
;;       ))

;; (run* (q)
;;       (fresh (x y)
;;       (== x  3)
;;       (== y  5)
;;       (scm?->rel pair? q)
;;       (conso x y q)
;;       ))



;; (run* (q)
;;       (fresh (x y)
;;       (conso x y q)
;;       ))

(define (varo-c x)
 (lambdam@ (a : s c )
  (let ((x (walk x s)))
   (if (var? x) a #f))))
(define (varo*-c x)
 (lambdam@ (a : s c )
  (let ((x (walk* x s)))
   (if (any/var? x) a #f))))
(define (varo x)
  (goal-construct (varo-c x)))
(define (varo* x)
  (goal-construct (varo*-c x)))



;; (run* (q)
;;     (== q 3)  
;;     (varo q))

;; (run* (q)
;;     (varo q)
;;     (== q 3)  
;; )


;(update-s `( ( ( ,(var 'x) . 1 )  ( ,(var 'y) . 2 ) ) . c))






(define unify<force
  (lambda (e s)
    (cond
      ((null? e) s)
      (else
       (let loop ((u0 (caar e)) (v0 (cdar e)) (e (cdr e)))
         (let ((u (walk u0 s)) (v (walk v0 s)))
           (cond
             ((eq? u v) (unify<force e s))
             ((var? u)
              (and (not (occurs-check u v s))
                   (unify<force e (ext-s u v s))))
             ((var? v)
              (and (not (occurs-check v u s))
                   (unify<force e (ext-s v u s))))
	     
             ((and (pair? u) (pair? v))
              (loop (car u) (car v)
                `((,(cdr u) . ,(cdr v)) . ,e)))

             ((equal? u v) (unify<force e s))
	     
	     ((var? u0)
	      (and (not (occurs-check u0 v0 s))
		   (unify<force e (alist-cons-update u0 v0 s))))
	     ((var? v0)
	      (and (not (occurs-check v0 u0 s))
		   (unify<force e (alist-cons-update v0 u0 s))))	     

             (else #f)
	     
	     )))))))




(define (=<=force u v) 
  (lambdag@ (a)
    (lambdaf@ ()   
     ( (lambdam@ (a : s c)
	(let ([ss (unify `((,u . ,v)) s)])
	  (cond
           (ss  => (lambda (s^)
		     (unitg
		      ((update-prefix s s^) a))))
	   (else
	    (let ([sss (unify<force `((,u . ,v)) s)]) 
	     (cond
	      (sss
	       (mplusg* 
	        (unitg
		 ;((update-prefix s sss) a)
		 (make-a sss c)
		 )
	        (unitg a)))
	      (else (mzerog))))
	    )
	   ))) a)
)))

;; (run* (q)
;;        (=<=force q 3)
;;        (=<=force q 5)
;; ) ;;=> (5 3)

 
;; (run* (q)
;;   (fresh (r s) 
;;        (=<=force r 3)
;;        (=<=force r 5)
;;        (=<=force s r)
;;        (=<=force s 7)
;;        (== q `(,r ,s ))
;;        )
;; ) ;=> '((5 7) (3 7) (5 5) (3 3))


;; (define-syntax atleast
;;   (syntax-rules ()
;;     ((_ g0 g ... )
;;      (lambdag@ (a) 
;;        (lambdaf@ ()
;; 	 (let ((a1 a)  (gg (bindg* (g0 a) g ...)))
;;          (mplusg* 
;; 	  a1
;;           gg )))))))


;; (run* (q)
;;   (atleast (== q 3))
;;   (atleast (== q 4))
;; )








;; (define =/=regid-neq-c
;;   (lambda (p)
;;     (lambdam@ (a : s c)
;;       (cond
;;         ((unify p s)
;;          =>
;;          (lambda (s^)
;;            (let ((p (prefix-s s s^)))
;;              (cond
;;                ((null? p) #f) ;double unify no reduce logical var = no var before  =/= affected
;;                (else 
;; 		;((normalize-store p) a)
;; 		a
;; 		;#f
;; 		)))))
;;         (else a)))))


;; (define =/=regid
;;   (lambda (u v)
;;     (goal-construct (=/=regid-c u v))))

;; (define =/=regid-c
;;   (lambda (u v)
;;     (lambdam@ (a : s c);;s= car a  c=cdr a
;;       (cond
;;         ((unify `((,u . ,v)) s) 
;;          => (lambda (s^)
;; 	      ;; (let (
;; 	      ;; 	    (u (walk* u s^))  (v (walk* v s^))
;; 	      ;; 	    ;(u (walk* u s))  (v (walk* v s))
;; 	      ;; 	    (s-del (prefix-s s s^))
;; 	      ;; 	    )
;; 	      ;; 	(cond
;; 	      ;; 	 ;[(or (any/var? u)  (any/var? v) ) #f ]
;; 	      ;; 	 [else #f]))))
;; 	      ((=/=regid-neq-c (prefix-s s s^)) a)))
;;         (else a)))))


;; (run* (q)
;;       (conde
;;        ((== q 3))
;;        ((=/=regid q 3))
;;        ;((=/= q 3))
;;        )
;;       ;)
;;       (conde
;;        ((== q 2))
;;        ((=/=regid q 2))
;;        ;((=/= q 2))
;;       )
;;       )



;; ;; (run* (q)
;; ;;       (== q 3)
;; ;;       (debug-print-rel  q)
;; ;; );;=> 3 newline '()


;; ;; ;(define ==-instance (lambda (u v) (goal-construct (==-instance-c u v))))

;; ;; (define ==-instance 
;; ;;   (lambda (u v) 
;; ;;     (lambdag@ 
;; ;;      (a) 
;; ;;      (inc 
;; ;;       (mplusg* 
;; ;;        (bindg* (g0 a) g ...)
;; ;;        (bindg* (g1 a) g^ ...) ...)))))

;; ;; (goal-construct (==-instance-c u v))))

;; ;; (define ==-instance-c
;; ;;   (lambda (u v)
;; ;;     (lambdam@ (a : s c)
;; ;;       (cond
;; ;;         ((unify `((,u . ,v)) s)
;; ;;          => (lambda (s^)
;; ;;               ((update-prefix s s^) a)))

;; ;; 	[(and (not (var? u)) (not (var? v))) s]

;; ;;         (else #f)))))






)
