#lang racket

(provide 
 var-name-to-template-type-name 

 function-name
)


;(require "schlep-base.scm")

;;add niitsuma
(define (var-name-to-template-type-name str)
  (let* (
	 (ar (map char-downcase (string->list str)))
	 (ar2 (cons (char-upcase (car ar)) (cdr ar)))
	 ) 
    (string-append (list->string ar2) "Type")    
))

(define (function-name sexp) (caadr sexp))

