#lang racket

(provide
 ;cl:first
 ;cl:rest
 ;cl:count 
 ;1+
 ;1-
 cl:sublis
 ;cl:numstring
)

;;;;;;;;;;;;;;;;
;;; LISP ADDITIONS 
;; the rest of this is in the cl: impromptu library
;;;;;;;;;;;;;;;;

;; (define cl:first car)
;; (define cl:rest cdr)
;; (define cl:count length)

;; (define (1+ n) (+ n 1))
;; (define (1- n) (- n 1))

;; (subst 9 7 '(5 (5 6 7(6 7))))    =>  (5 (5 6 9 (6 9)))      

;; (sublis '((6 . 9) (7 . 10)) '(5 (5 6 7 (6 7)))))  => (5 (5 9 10 (9 10)))
(define (cl:sublis alist tree)
  (if (pair? tree)
      (let ((left (cl:sublis alist (car tree)))
            (right (cl:sublis alist (cdr tree))))
        (if (and (eq? left (car tree))
                 (eq? right (cdr tree)))
            tree
            (cons left right)))
      (let ((new (assv tree alist)))
        (if new
            (cdr new)
            tree) ) ) )

;(list-flatten '(9 9 (9 9 9 ))))  = (9 9 9 9 9)

