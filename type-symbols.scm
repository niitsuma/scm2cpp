#lang racket

(provide 

 ;op-num-num-num
 ;op-num-num-bool
 ;op-num-num
 ;op-num-bool

 type-symbols
 type-symbol-alist

 ctype-alist

 number-type-order-list

)


;(define op-num-num-num  '(+ - * / remainder))
;(define op-num-num-bool '( =  >  <  <= >=   ))
;(define op-num-num '(sub1 add1 ))
;(define op-num-bool '(zero?))

;(require srfi/1)
;(require "schlep-name.scm")
;(require "scm2cpp-function.scm")



(define type-symbols '())
;(define ctype-alist '())
(define type-symbol-alist null)


 


(define-syntax define-type-symbol
  (syntax-rules ()
    ((_ 'x)
     (begin
       ;(display 'x)
       (define x (gensym 'x))
       (provide x)
       
       (let ((base-name
	      (string->symbol (string-downcase (symbol->string 'x )))))
	 (set! type-symbols
	       (append type-symbols (list x)))
	 (set! type-symbol-alist
	       (append type-symbol-alist 
		       (list (cons  x base-name))))
	 ;; (let ((base-name?-func-name  
	 ;; 	(string->symbol (string-append (symbol->string base-name ) "-symbol?"))))
	 ;;   (define-type-symbol?-func base-name?-func-name x) )

	   ;(define base-name?-func-name  
	 
	 )
       ))))

;(define-type-symbol 'ttttt)


(define-syntax define-type-symbol-list
  (syntax-rules ()
    (( _ '(e1)) (define-type-symbol 'e1))
    (( _ '(e1 e2 ...))
     (begin
       (define-type-symbol 'e1)
       (define-type-symbol-list '(e2 ...))
       )
     )
  ))


(define number-type-order-list null)


(define-syntax define-number-type-symbol
  (syntax-rules ()
    ((_ 'x)
     (begin
       (define-type-symbol 'x)
       (set! number-type-order-list 
	     (append number-type-order-list (list x) ))
       ))))



(define-syntax define-number-type-symbol-list
  (syntax-rules ()
    (( _ '(e1)) 
     (begin
       (define-number-type-symbol 'e1)
       ))
    (( _ '(e1 e2 ...))
     (begin
       (define-number-type-symbol 'e1)
       (define-number-type-symbol-list '(e2 ...))
       )
     )
  ))


;; (define-type-symbol-list 
;; '(Bool Short Int Rational Float Double Complex))
;; (define number-type-order-list
;;   (list 
;;    Bool Short Int Rational Float Double Complex))


(define-number-type-symbol-list 
   ;'(Bool Int Double))
   ;'(Bool Unsigned Short Int Rational Float Double Complex)
   ;'(Bool Int Rational Double Complex)
   ;'(Int Rational Double Complex)
   ;'(Number Int Rational Double Complex)
   '(Number Short Int Rational Float Double Complex)
;'(bool int float double complex number)
)


  

(define-type-symbol-list 
'(Void 
  Null
  Flags

  Mutable
  Const
  Referenced

  ValuesRef

  Funcall

  Bool
  ;Float  
  ;Bool Int Double 
  ;Number 
  Union Any
  Optional

  String Char Symbol
  Port 
  OStream IStream 
  Cons List Vector 

  FunctionReturns

  NoReturn

  Unknown
  NoType
  ExpandType
  Sexpr
  TypeMatchFail
))

;; (define number-type-order-list
;;   (list 
;;    Bool Int Double))
;;   ))
;; (define number-type-base-name-order-list 
;;   ;'(bool int float double complex number)
;;   '(bool int double)
;;   )
;; ;(define number-type-order-alist null)
;; (define number-type-order-alist 
;;   (Bool 




(define-syntax define-type-symbol?-func
  (syntax-rules ()
    ((_ 'x y)
     (begin
       (define x (lambda (s) (eq? s y)))
       (provide x)
     ))))

;; ;; (define-type-symbol?-func 'tmp-symbol? 'tmp)
;; ;; (tmp-symbol? 'tmp)

(define-syntax define-type-symbol?-func-list
  (syntax-rules ()
    (( _  `((e1 . ,s1))) (define-type-symbol?-func 'e1 s1))
    (( _  `((e1 . ,s1) e2 ...))
     (begin
       (define-type-symbol?-func 'e1 s1)
       (define-type-symbol?-func-list '(e2 ...))
       )
     )
  ))


(define-type-symbol?-func-list 
  `( 
    (union-symbol? . ,Union)
    (number-symbol? . ,Number)
    (bool-symbol? . ,Bool)
     )
  )

;; (define tmppp 'tmp)
;; (define aaaaa 'aaa)
;; (define bbbbb 'bbb)
;; (define-type-symbol?-func-list 
;;   `( 
;;     (tmp-symbol? . ,tmppp)
;;     (aaa-symbol? . ,aaaaa)
;;     (bbb-symbol? . ,bbbbb)
;;      )
;;   )
;; (tmp-symbol? 1)
;; (tmp-symbol? 'tmp)
;; (aaa-symbol? 1)
;; (aaa-symbol? 'aaa)
;; (bbb-symbol? 1)
;; (bbb-symbol? 'bbb)




;; (let loop ([lst type-symbol-list])
;;   (display lst)
;;   (define-type-symbol x)  
;;   (when (not (null? lst))
;; 	(loop (cdr lst))))



;; (let loop ([x (car type-symbol-list)] [r (cdr type-symbol-list)]  )
;;   (define-type-symbol x)
;;   (when (not (null? r))
;; 	(loop (car r) (cdr r))))










(define ctype-alist `( 
		      ;(,Number . "double")  
		       (,Float . "double" )  
		       (,Double . "double" )  (,Int . "std::int64_t" ) (,Bool . "bool" ) (,Char . "char" )  (,String . "std::string") (,Symbol . "scm2cpp::symbol") (,Void . "void")) )


;; (define ctype-alist `( (,Number . "double")  (,Float . "double" )  (,Double . "double" )  (,Int . "int" ) (,Bool . "bool" ) (,Char . "char" )  (,String . "std::string")))

;; (define (type->ctype t )
;;   (let ((kv  (assq t ctype-alist)))
;;     (if kv (cdr kv)
;; 	(symbol->string t))))






