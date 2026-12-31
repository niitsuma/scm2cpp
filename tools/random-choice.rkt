#lang racket
;;;; The dice of random-programs.rkt and random-loops.rkt, the names that a
;;;; program may use where it stands, and the seeds and names their command
;;;; lines take.
;;;;
;;;; A seed must give the same program under every Racket, so nothing
;;;; here or there calls shuffle, whose way of using the numbers is its
;;;; own affair: mixed does it with random alone.
;;[ja] random-programs.rkt と random-loops.rkt が使う乱数の選び方と、コマンド行の読み方。
;;[ja] 同じ種からはどの Racket でも同じプログラムを作るため、shuffle は使わない。

(provide start-with! name one-of pick chance choose mixed add all any some seeds-of natural known)

;; A new program: the numbers and the names begin again.
(define names-made 0)
(define (start-with! seed)
  (random-seed seed)
  (set! names-made 0))
(define (name prefix)                   ; j1, r2, ..
  (set! names-made (+ names-made 1))
  (string->symbol (format "~a~a" prefix names-made)))

(define (one-of l) (list-ref l (random (length l))))
(define (pick . xs) (one-of xs))
(define (chance p) (< (random) p))

;; (choose [WEIGHT E] ..): one of the E, the only one evaluated; a weight
;; of 0 leaves its E out.
;;[ja] 重みに従って式を 1 つ選び、それだけを評価する。重み 0 は選ばない。
(define-syntax-rule (choose [weight e] ...)
  ((chosen (list (cons weight (lambda () e)) ...))))
(define (chosen choices)
  (let loop ([k (random (apply + (map car choices)))] [choices choices])
    (if (< k (caar choices))
        (cdar choices)
        (loop (- k (caar choices)) (cdr choices)))))

;; L in another order.
(define (mixed l)
  (if (null? l)
      '()
      (let-values ([(before after) (split-at l (random (length l)))])
        (cons (car after) (mixed (append before (cdr after)))))))

;;;; ---- what there is to name ----
;;;; A scope is a hash, kind -> names; the kinds are the generator's own.
(define (add s kind . names) (hash-update s kind (lambda (l) (append names l)) '()))
(define (all s kind) (hash-ref s kind '()))
(define (any s kind) (one-of (all s kind)))
(define (some s kind weight) (if (null? (all s kind)) 0 weight)) ; for choose: 0 where there is none

;;;; ---- the command line ----

(define (refuse form . args) (apply raise-user-error 'random form args))
(define (seeds-of s)                    ; "7" or "1-40"
  (match (regexp-match #px"^(\\d+)(?:-(\\d+))?$" s)
    [(list _ a b) (let ([a (string->number a)]) (range a (add1 (if b (string->number b) a))))]
    [_ (refuse "not a seed or a range of them: ~a" s)]))
(define (natural s)
  (let ([n (string->number s)])
    (if (exact-positive-integer? n) n (refuse "not a number above 0: ~a" s))))
(define (known s table)                 ; S, a key of TABLE
  (if (hash-has-key? table s)
      s
      (refuse "~a is none of ~a" s (string-join (sort (hash-keys table) string<?) ", "))))
