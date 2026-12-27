#lang racket

(provide 
 number-typeo
)


(require "type-symbols.scm")


(require rkanren)
;; (require (only-in rkanren
;;                     var var?
;; 		    conda conde 
;; 		    == 
;; 		    =/= 
;; 		    ;fail
;; 		    never-pairo
;; 		    pairo
;; 		    run*
;; 		    membero
;; 		    ))



(define (number-typeo expr)
  ;; A body that lists goals returns only the last one; the disequalities
  ;; before it were built and discarded.  fresh with no variables conjoins
  ;; them, which is what was meant.
  (fresh ()
   (never-pairo expr) 
   (=/= expr Optional)
   (=/= expr Bool)
   (=/= expr Char)
   (=/= expr String)
   (=/= expr Symbol))
  ;; (conde
  ;;  [(pairo expr)  
  ;;   (listo-not-taged expr 'list) 
  ;;   (listo-not-taged expr 'make-list) 
  ;;   (listo-not-taged expr 'vector) 
  ;;   (listo-not-taged expr 'make-vector) ]
  ;;  [(never-pairo expr) 
  ;;   (=/= expr Optional)]
  ;;  )
  )


;(define (not-list-typeo l)
;  (listo-

;(define (not-list-typeo l)
;  (listo-
