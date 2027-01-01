#lang racket
;;;; A test program of --derive says something of the derived code only if it comes to it.  What is
;;;; derived stands behind a guard, and the arrays of a test are small: one more condition, and the
;;;; guard sends every call to the function as it was written, whose answers are right.  So each
;;;; probe/derive-*.scm is derived here with a mark in front of either side of every guard, and
;;;; Racket runs it: some call has to take the derived side of each.
;;;;[ja] --derive の試験プログラムが導出したコードを試していると言えるのは、呼び出しがそこを通るときだけ。導出した本体はガードの
;;;;[ja] 後ろにあり、試験の配列は小さいので、条件が 1 つ増えるだけで、どの呼び出しも元の本体へ行き、正しい答えを出してしまうことがある。
;;;;[ja] そこで、各プローブを、ガードの両側に印を付けて導出し、Racket で動かす。どのガードでも、導出した側を通る呼び出しがなければならない。

(require racket/runtime-path
         (only-in compiler/find-exe find-exe)
         (only-in "scm-include.rkt" read-source-forms)
         (only-in "rewrite-derive.scm" side-marks)
         (only-in (submod "scm2cpp-match.scm" passes) derive-source-maybe))

(define-runtime-path probe-dir "probe")
(define-runtime-path oracle "test-oracle.rkt")
(define probes
  (for/list ([f (map path->string (directory-list probe-dir))] #:when (regexp-match? #rx"^derive-.*[.]scm$" f)) f))
;; the programs that are there for the other side: designs of more columns than rows, or the other way round
(define for-the-other-side '("derive-lasso-wide.scm" "derive-svm.scm"))

;; PROBE derived, each guard with a mark on both sides that has its number in it
(define (with-marks probe)
  (define guards 0)
  (define (mark derived?)
    (when derived? (set! guards (+ guards 1)))
    `((display ,(format "@~a~a@" (if derived? "derived" "original") guards))))
  (parameterize ([side-marks mark] [current-error-port (open-output-nowhere)])
    (derive-source-maybe (read-source-forms (build-path probe-dir probe)))))
(define (marked kind text) (map second (regexp-match* (pregexp (format "@~a(\\d+)@" kind)) text #:match-select values)))

;; The output of PROGRAM, a list of forms, in Racket
(define (output-of program)
  (define file (make-temporary-file "sides~a.scm"))
  (with-output-to-file file #:exists 'truncate (lambda () (for-each writeln program)))
  (define out (open-output-string))
  (define ran? (parameterize ([current-output-port out] [current-error-port out]) (system* (find-exe) oracle "run" file)))
  (delete-file file)
  (if ran? (get-output-string out) (error 'test-sides "Racket does not run it: ~a" (get-output-string out))))

;; The functions of PROGRAM that have a guard whose derived side no call takes
(define (not-tried program)
  (define taken (marked "derived" (output-of program)))
  (for/list ([form program]
             #:when (match form [`(define (,_ . ,_) . ,_) #t] [_ #f])
             #:unless (subset? (marked "derived" (format "~s" form)) taken))
    (caadr form)))

;; (F X) for each of XS, three at a time
(define (side-by-side f xs)
  (define free (make-semaphore 3))
  (define answers (for/list ([x xs]) (define answer (make-channel)) (thread (lambda () (channel-put answer (call-with-semaphore free (lambda () (f x)))))) answer))
  (map channel-get answers))

(putenv "SCM2CPP_DERIVE" "1")
(define wrong
  (for/list ([p probes] [names (side-by-side not-tried (map with-marks probes))]
             #:unless (eq? (null? names) (not (member p for-the-other-side))))
    (if (null? names) (format "~a takes the derived side" p) (format "~a: the derived side is never taken in ~a" p names))))
(unless (null? wrong) (for-each displayln wrong) (exit 1))
(printf "PASS: in ~a programs the derived side of every guard is taken\n" (- (length probes) (length for-the-other-side)))
