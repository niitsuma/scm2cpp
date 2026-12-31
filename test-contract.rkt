#lang racket
;;;; Units for the intermediate general contraction: the separable
;;;; integral-image build loses its intermediate row-prefix array,
;;;; the refusals refuse, and the oracle confirms fusion moved no
;;;; number -- bitwise, since fusion reorders no arithmetic.

(require (file "rewrite-contract.scm")
         (file "rewrite-driver.scm"))

;; the separable integral image: per-row prefix sums (producer), then
;; per-row segment sums and the column accumulation (consumers)
(define producer
  '(range-for (a H)
     (begin
       (array-set! rp a 0 0.0)
       (range-for (t W)
         (array-set! rp a (+ t 1)
                     (+ (array-ref rp a t) (array-ref img a t)))))))
(define seg-consumer
  '(range-for (a2 H)
     (vector-set! seg a2 (- (array-ref rp a2 c2) (array-ref rp a2 c1)))))
(define ii-consumer
  '(range-for (a3 H)
     (range-for (t (+ W 1))
       (array-set! ii a3 t
                   (+ (if (= a3 0) 0.0 (array-ref ii (- a3 1) t))
                      (array-ref rp a3 t))))))
(define stmts (list producer seg-consumer ii-consumer))
(define dims '((rp (H (+ W 1)))))

(define out (contract-axis stmts dims))
(unless out (printf "NG: integral-image contraction refused\n") (exit 1))
(unless (= 1 (length out))
  (printf "NG: expected one fused statement\n") (exit 1))
(when (regexp-match #rx"rp" (format "~s" out))
  (printf "NG: the contracted array survived\n") (exit 1))

;; refusals
;; a read of the previous row is a window, not an aligned consumer
(when (contract-axis
       (list producer
             '(range-for (a2 H)
                (vector-set! seg a2 (array-ref rp (- a2 1) c2))))
       dims)
  (printf "NG: a neighbouring-row read was fused\n") (exit 1))
;; extent mismatch
(when (contract-axis
       (list producer
             '(range-for (a2 H2)
                (vector-set! seg a2 (array-ref rp a2 c2))))
       dims)
  (printf "NG: mismatched extents fused\n") (exit 1))
;; a stray read after a non-consumer statement keeps the array whole
(when (contract-axis
       (append stmts
               '((display 0)
                 (range-for (q H) (vector-set! zz q (array-ref rp q 0)))))
       dims)
  (printf "NG: a stray later read was orphaned\n") (exit 1))
;; a consumer that writes the array is no consumer
(when (contract-axis
       (list producer
             '(range-for (a2 H) (array-set! rp a2 0 1.0)))
       dims)
  (printf "NG: a writer was taken for a consumer\n") (exit 1))

;; The buffer has the row before in it until this one is made, so a row has to
;; be made as a whole, or from its first element on, before any of it is read.
(define (producer-with . ss) `(range-for (a H) (begin ,@ss)))
(define row-reader '(range-for (a2 H) (vector-set! seg a2 (array-sum (row rp a2)))))
(define (contracts? . ss) (and (contract-axis ss dims) #t))
(for ([c `((#t ,(producer-with '(range-for (t (+ W 1)) (array-set! rp a t (array-ref img a t)))))
           (#t ,(producer-with '(vector-set! seg0 0 1.0) '(range-for (t (+ W 1)) (array-set! rp a t 0.0))
                               '(range-for (t W) (array-set! rp a t (+ (array-ref rp a t) (array-ref img a t))))))
           (#f ,(producer-with '(range-for (t W) (array-set! rp a t (array-ref img a t)))))      ; all but the last
           (#f ,(producer-with '(range-for (t (+ W 1)) (array-set! rp a t (+ (array-ref rp a t) 1.0)))))   ; onto what is there
           (#f ,(producer-with '(range-for (t W) (array-set! rp a (+ t 1) (+ (array-ref rp a t) 1.0)))))   ; no first one
           (#f ,(producer-with '(array-set! rp a 0 0.0) '(range-for (t W) (array-set! rp a (+ t 1) (array-ref rp a (+ t 1))))))
           (#f ,(producer-with '(if (> a 0) (range-for (t (+ W 1)) (array-set! rp a t 0.0)) 0)))
           (#f ,(producer-with '(range-for (t (+ W 1)) (array-set! rp a t 0.0)) '(display a))))])
  (define made (cadr c))
  (unless (eq? (car c) (contracts? (match made ; one array is written, or it is no producer
                                     [`(range-for ,h (begin (vector-set! seg0 ,_ ...) ,ss ...)) `(range-for ,h (begin ,@ss))]
                                     [_ made])
                                   row-reader))
    (printf "NG: ~s and its reader: ~s\n" made (if (car c) "not fused" "fused")) (exit 1)))
;; What the loops do besides that must not depend on their order; and what is
;; read when these statements are over keeps all of its rows.
(define plain (producer-with '(range-for (t (+ W 1)) (array-set! rp a t (array-ref img a t)))))
(when (contract-axis (list plain row-reader) dims '(rp))
  (printf "NG: an array that the caller reads was contracted\n") (exit 1))
(for ([more '((range-for (b H) (array-set! img b 0 (array-ref rp b 0)))                      ; what the first loop reads
              (range-for (b H) (begin (vector-set! zz b (array-ref rp b 0)) (display b)))
              (range-for (b H) (vector-set! zz b (+ (array-ref rp b 0) (vector-ref seg 0)))))]) ; what the other one writes
  (when (contracts? plain row-reader more)
    (printf "NG: ~s was fused\n" more) (exit 1)))
;; The loops get one counter: a name in the reader that spells the producer's
;; stays another variable's.
(let ([fused (contract-axis (list plain '(range-for (b H) (range-for (a 3) (array-set! ww b a (array-ref rp b a))))) dims)])
  (match fused
    [`((let ,_ (with-arrays ,_ (range-for (a H) (begin ,_ (begin (range-for (,b 3) (array-set! ww a ,b2 (array-ref ,_ ,b3)))))) 0)))
     #:when (and (eq? b b2) (eq? b b3) (not (eq? b 'a)))
     (void)]
    [_ (printf "NG: two variables became one: ~s\n" fused) (exit 1)]))

;; ---------------- oracle: fusion moves nothing ----------------

(define (run-oracle prog)
  (define f (make-temporary-file "ctr~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define o (with-output-to-string
              (lambda ()
                (system* (find-executable-path "racket")
                         "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  o)

(define (program body)
  `((define (main)
      (let ((H 4) (W 5) (c1 1) (c2 4)
            (img (vector 1.0 2.0 0.5 -1.0 3.0
                         0.0 1.5 2.5 1.0 -2.0
                         4.0 0.5 0.5 2.0 1.0
                         -1.0 1.0 3.0 0.0 2.0))
            (rp (make-vector 24 0.0))
            (seg (make-vector 4 0.0))
            (ii (make-vector 24 0.0)))
        (with-arrays ((img (H W)) (rp (H (+ W 1))) (ii (H (+ W 1))))
          ,@body
          0)
        (do ((k 0 (+ k 1))) ((= k 4))
          (display (vector-ref seg k)) (display " "))
        (do ((k 0 (+ k 1))) ((= k 24))
          (display (vector-ref ii k)) (display " "))
        (newline)))
    (main)))
(let ([a (run-oracle (program stmts))]
      [b (run-oracle (program out))])
  (unless (and (equal? a b) (regexp-match #rx"[0-9]" a))
    (printf "NG: contraction changed output\n~s\n~s\n" a b) (exit 1)))

;; ---------------- through the driver ----------------

(let-values ([(d log) (derive-fixpoint/log stmts 'resid 'beta
                                           #:dims dims)])
  (unless (equal? log '(contract))
    (printf "NG: driver firing log ~s\n" log) (exit 1)))

(printf "PASS contract-unit\n")
