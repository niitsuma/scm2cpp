#lang racket

(provide
 cons-reverse

 for-each-tree
 ;identity 
 copy-tree
 map-tree
 ;print
 loop

 list->stack
 stack-push!
 stack-pop!
 stack-top 
 stack-set!
 stack-set-apply! 

 lstack-push!

 list-vset->vset-list
)

(require mzlib/defmacro)

(define (cons-reverse kv)  (cons (cdr kv) (car kv)))
;; (cons-reverse '(1 2 3)) ;=> ((2 3) . 1)



;; from http://www.geocities.co.jp/SiliconValley-PaloAlto/7043/
(define (for-each-tree f g n tree)
  (cond ((null? tree) n)
        ((not (pair? tree)) (f tree))
        (else
         (g (for-each-tree f g n (car tree))
            (for-each-tree f g n (cdr tree))))))
(define (identity obj)  obj)
(define-syntax block
  (syntax-rules ()
    ((block tag body1 body2 ...)
     (call-with-current-continuation
      (lambda (tag)
        body1 body2 ...)))))
(define (copy-tree tree)  (for-each-tree identity cons '() tree))
(define (map-tree f tree)  (for-each-tree f cons '() tree))

;; (define (max-tree tree)
;;   (for-each-tree identity
;;                  (lambda (x y) (if (and x y) (max x y) (or x y)))
;;                  #f
;;                  tree))

;; ;; usage
;; > (copy-tree tree)
;; (1 (2 3) (4 (5 6) 7 ((8)) 9 10))


;; > (map-tree - tree)
;; (-1 (-2 -3) (-4 (-5 -6) -7 ((-8)) -9 -10))


;; > (sum-tree tree)
;; 55

;; > (mul-tree tree)
;; 3628800




;; > (max-tree tree)
;; 10


(define (print . objs)
    (for-each (lambda (o) (display o)) objs)
    (newline))
(define-syntax loop
  (syntax-rules ()
    ((loop tag body1 body2 ...)
     (block tag
       (let rec ()
         body1 body2 ...
         (rec))))))
(define (atom? obj)
  (not (pair? obj)))

;;http://stackoverflow.com/questions/1041603/how-do-i-write-push-and-pop-in-scheme
(define (list->stack lst) (box lst))
(define (stack-push! x a-list)
  (set-box! a-list (cons x (unbox a-list))))
(define (stack-pop! a-list)
  (let ((result (first (unbox a-list))))
    (set-box! a-list (rest (unbox a-list)))
    result))
(define (stack-top a-list) (first (unbox a-list)))
(define (stack-set! a-list n v)
  (let ((lst (unbox a-list)))
    (set-box! 
     a-list
     (let loop ((i 0) (l1 '()) (l2 lst))
       (when (equal? i n)
	     (set! l2 (cons v (cdr l2))))
       (if (null? l2)
	   (reverse l1)
	   (loop (+ 1 i) (cons (car l2) l1 ) (cdr l2)))))))
(define (stack-set-apply! a-list n fn)
  (let ((lst (unbox a-list)))
    (set-box! 
     a-list
     (let loop ((i 0) (l1 '()) (l2 lst))
       (when (equal? i n)
	     (set! l2 (cons (fn (car l2))  (cdr l2))))
       (if (null? l2)
	   (reverse l1)
	   (loop (+ 1 i) (cons (car l2) l1 ) (cdr l2)))))))

;;;;; usage 
;; (define my-stack (box (list 1 2 3)))
;; (stack-push! 4 my-stack )
;; (stack-pop! my-stack)
;; (stack-top my-stack)
;; my-stack
;; (stack-set! my-stack 1 11)
;; (stack-set-fn! my-stack 1 (lambda (x) (+ 10 x)) )

;; ;;;http://www.geocities.jp/m_hiroi/func/scheme02.html
;; (define (make-stack)
;;   (let ((front '()))
;;     (lambda (msg . args)
;;       (cond ((eq? msg 'push!)
;;              (set! front (cons (car args) front))
;;              (car args))
;;             ((eq? msg 'pop!)
;;              (if (null? front)
;;                  #f
;;                  (let ((data (car front)))
;;                    (set! front (cdr front))
;;                    data)))
;;             ((eq? msg 'empty?) (null? front))
;; 	    ;((eq? msg 'top
;;             (else #f)))))
;; ;;;;;usage 
;; ;; (define s (make-stack))
;; ;; (s 'push! 1)
;; ;; (s 'push! 2)
;; ;; (s 'pop!)



(define-macro (lstack-push! a lst)
  `(set! ,lst (cons ,a ,lst)))

;; (let ([l '(1 2 3)])
;;   (lstack-push! 4 l)
;;   l)

(define (list-vset->vset-list lst)
  (define set? vector?)
  (define list->set list->vector)
  ;(define for/set for/vector)
  ;(define for*/set for*/vector)
  ;(define set-add vector-add)
  ;(define set-union vector-append)
  ;(define result '())
  (define (l2v l)
    (if (null? l) (list->set (list '()))
	(if (atom? l)
	    (if (set? l) l (list->set (list l)))
	    (begin
	      (
	      ;for*/set 
	      for*/vector
	      ([i (l2v (car l))]
	      [j (l2v (cdr l))])	     
	      ;(print (list i j))(newline)
	      (cons i j)
	      )))))
  (l2v lst)
  )

;; (atom? '())
;; (list-vset->vset-list #(1 2 4))
;; (list-vset->vset-list (list #(5 6) #(1 2 4))) 
;; (list-vset->vset-list '(11  #(5 6) ( #(1 2 4) ) )) 
;; =>'#((11 5 (1)) (11 5 (2)) (11 5 (4)) (11 6 (1)) (11 6 (2)) (11 6 (4)))
;; ;(atom? #(1 3))
;; (for*/vector 
;;  ([i #(1 2 4)]
;;   [j #( ())])
;;  (cons i j))

;; (apply (lambda (x y) (values x y)) (list 1 2 ))

;; (call-with-values  
;;     (lambda () (apply (lambda (x y) (values x y)) (list 1 2 )))
;;     ;(lambda (x . y) (list-ref (cons x y ) 1))
;;   +
;;     )



