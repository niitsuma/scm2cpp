#lang racket
;;;; Units for the lag-family lowering: the slice-product sums of
;;;; the normalized Gram element become reads of one
;;;; table, made from running sums that have nothing in them but the elements of
;;;; the windows; refusals refuse, and the oracle confirms
;;;; the lowered program computes the naive numbers.

(require (file "rewrite-normalize.scm")
         (file "rewrite-lagsum.scm")
         (only-in (file "rewrite-derive.scm") costs-known))

(define (fill-with . window)
  `(range-for (w p)
     (range-for (i nobs)
       (array-set! xd w i (/ ,@window (* 1.0 (+ w 1)))))))
(define fill
  (fill-with '(- (vector-ref ps (+ wmax i))
                 (vector-ref ps (- (+ wmax i) (+ w 1))))))
(define gram '(array-sum (* (row xd j) (row xd k))))
(define defs (collect-fill-defs (list fill)))
(define norm (inline-normalize gram defs))
(unless norm (printf "NG: normalization refused\n") (exit 1))
(define coords '((j . p) (k . p)))
(define (names tables) (map (lambda (d) (symbol->string (car d))) tables))
(define (mentions? x e) (regexp-match? (regexp (string-append "[( ]" x "[) ]")) (format "~s" e)))

(unless (= 4 (length (lag-terms norm)))
  (printf "NG: expected four lag terms\n") (exit 1))

(define low (lag-lower norm '((ps . n)) coords))
(unless low (printf "NG: lowering refused\n") (exit 1))
(match-define (lowering tables build reads tests) low)
(define rewritten (with-reads norm low))

;; contraction: the only storage that is as long as the series is that of the two
;; running sums, which are for one lag at a time; the
;; captured tables are compact -- an S-shaped (p p) family and its
;; marginals -- and the lag axis lives only in the build loop
(unless (equal? (take tables 2) `((,(car (first tables)) ((+ (+ nobs p) 1))) (,(car (second tables)) ((+ p 1)))))
  (printf "NG: the running sums of a lag: ~s\n" tables) (exit 1))
(unless (equal? (map cadr (drop tables 2)) '((1) (p) (p) (p p)))
  (printf "NG: no compact tables: ~s\n" tables) (exit 1))
(unless (equal? tests '((< 0 nobs) (< 0 p)))
  (printf "NG: what has to hold for the tables: ~s\n" tests) (exit 1))
;; no fold survives in the rewritten expression, and no read of a running
;; sum escapes the build
(when (regexp-match? #rx"array-sum" (format "~s" rewritten))
  (printf "NG: a fold survived the lowering\n") (exit 1))
(when (ormap (lambda (x) (mentions? x rewritten)) (names (take tables 2)))
  (printf "NG: a running sum escaped into a read\n") (exit 1))
;; each of them is one sum of products: as large as what it was made of
(unless (for/and ([r reads]) (equal? (third r) `(abs ,(second r))))
  (printf "NG: the sizes of sums of products: ~s\n" reads) (exit 1))

;; the differences of two elements of ps are the steps between: no product of two
;; elements is taken off another one.  Windows of several lengths are sums of steps; what is made of elements and windows
;; whose distances are the same for all columns is a vector of its own.
(define (in-vectors window [counted (seteq 'n 'p 'nobs 'wmax 'j 'k 'w 'i)])
  (define-values (e vectors) (with-vectors (inlined gram (collect-fill-defs (list (fill-with window)))) '((ps . n)) coords counted))
  (list e (for/list ([v vectors]) (match-define (vector-of name n t element) v) (list n (format "~s" (let ([e element]) (let loop ([e e]) (cond [(eq? e t) 't] [(pair? e) (cons (loop (car e)) (loop (cdr e)))] [else e]))))))))
(define (heads e) (remove-duplicates (filter (lambda (x) (memq x '(windows slice scale -))) (flatten e))))
(for ([c `(((- (vector-ref ps (+ wmax i)) (vector-ref ps (- (+ wmax i) (+ w 1)))) (scale windows -) (((- n 1) "(- (vector-ref ps (+ t 1)) (vector-ref ps t))")))
           ((- (vector-ref ps i) (vector-ref ps (+ i w))) (scale windows) (((- n 1) "(- (vector-ref ps (+ t 1)) (vector-ref ps t))")))
           ((- (vector-ref ps (+ i (+ w 5))) (vector-ref ps (+ i w))) (scale slice) (((- n 5) "(- (vector-ref ps (+ t 5)) (vector-ref ps t))")))
           ((array-sum (slice ps (+ i w) (+ (+ i w) 5))) (scale slice) (((- n 4) "(array-sum (slice ps t (+ t 5)))")))
           ((array-sum (slice ps i (+ (+ i w) 1))) (scale windows) ())
           ((- (* (vector-ref ps (+ i w)) (vector-ref ps (+ i w))) h) (scale slice) ((n "(- (* (vector-ref ps t) (vector-ref ps t)) h)")))
           ((- (vector-ref ps (+ i w)) (array-sum (slice ps (- (+ i w) 2) (+ (+ i w) 1)))) (scale slice -)
            (((- n 2) "(- (vector-ref ps (+ t 2)) (array-sum (slice ps t (+ t 3))))")))
           ((- (vector-ref ps (+ i w)) (vector-ref b w)) (scale - slice) ())		; a number of each column
           ((- (vector-ref ps (+ i w)) (vector-ref ps (+ i h))) (scale - slice) ())	; h may be more than w, or less
           ((- (vector-ref ps (+ i w)) (vector-ref y i)) (scale - slice) ()))])
  (match-define (list e vectors) (in-vectors (car c)))
  (unless (and (equal? (list->set (heads e)) (list->set (cadr c))) (equal? vectors (caddr c)))
    (printf "NG: ~s is ~s of ~s\n" (car c) e vectors) (exit 1)))

;; .. but not of what the element binds itself
(define-values (by-itself none) (with-vectors '(let ((b (+ j k))) (array-sum (* (- (slice ps j (+ j m)) b) (- (slice ps k (+ k m)) b)))) '((ps . n)) coords (seteq)))
(unless (null? none) (printf "NG: a vector of what has no value yet: ~s
" none) (exit 1))

;; a sum over the product of two window sums is one over the lag sums of all pairs of
;; their elements: running sums of the table, and another table has the largest number on the way
(define-values (by-steps vectors) (with-vectors (inlined gram defs) '((ps . n)) coords (seteq 'n 'p 'nobs 'wmax 'j 'k)))
(define steps (let ([v (car vectors)]) (cons (vector-of-name v) (vector-of-extent v))))
(define low2 (lag-lower (normalize-fold by-steps) (list steps) coords (seteq 'n 'p 'nobs 'wmax 'j 'k)))
(unless (and low2 (equal? (map cadr (drop (lowering-tables low2) 2)) '(((+ p 1) (+ p 1)) ((+ p 1) (+ p 1)))))
  (printf "NG: the table of the window sums: ~s\n" low2) (exit 1))
(match (lowering-reads low2)
  [`((,_ (array-ref ,a (+ j 1) (+ k 1)) (array-ref ,b (+ j 1) (+ k 1)))) #:when (not (eq? a b)) (void)]
  [r (printf "NG: the reads of the window sums: ~s\n" r) (exit 1)])

;; mixed bases are one family per (V, W) pair: the c-initialization
;; shape (slice of ps against a window of y) has one window at each
;; lag, and so a sum of its own for each element
(define mixed
  '(- (array-sum (* (slice ps wmax (+ wmax nobs)) (slice y 0 (+ 0 nobs))))
      (array-sum (* (slice ps (- wmax (+ k 1)) (+ (- wmax (+ k 1)) nobs))
                    (slice y 0 (+ 0 nobs))))))
(define mlow (lag-lower mixed '((ps . n) (y . nobs)) '((k . p))))
(unless mlow (printf "NG: mixed pair refused\n") (exit 1))
(unless (regexp-match? #rx"array-sum [(][*] [(]slice ps .* [(]slice y " (format "~s" (lowering-build mlow)))
  (printf "NG: mixed build does not read both bases\n") (exit 1))
;; .. and where the second base has many windows at a lag, the sums go as far as its own extent
(define (products-of a b) (lag-lower `(array-sum (* (slice ps ,a (+ ,a m)) (slice y ,b (+ ,b m)))) '((ps . n) (y . nobs)) '((j . p) (k . q))))
(unless (regexp-match? #rx"[(]min [^()]*[(][^()]*[)] [(]- nobs lag" (format "~s" (lowering-build (products-of 'j 'k))))
  (printf "NG: the sums do not end with the second extent: ~s\n" (lowering-build (products-of 'j 'k))) (exit 1))
;; the windows of one lag, as many as there are elements
(unless (and (products-of 'j '(+ j h)) (regexp-match? #rx"lag" (format "~s" (lowering-build (products-of 'j '(+ j h))))))
  (printf "NG: many windows at one lag\n") (exit 1))

;; windows of several lengths have the last of their starts in common: a test, if the extents do not say so.
;; Where they all start there, there are no sums to the places before it
(define (several a b len) (lag-lower `(array-sum (* (slice ps ,a (+ ,a ,len)) (slice ps ,b (+ ,b ,len)))) '((ps . n)) '((j . p) (k . q)) (seteq 'n 'p 'q 'j 'k)))
(for ([c '((j k (- (- n j) k) ((<= (- p 1) (+ (- n q) 1)) (< 0 p) (< 0 q)) 2)
           (0 k j ((< 0 p) (< 0 q)) 1)
           (m k (+ j 1) ((< 0 p) (< 0 q)) 1))])
  (match-define (list a b len tests sums) c)
  (define low (several a b len))
  (unless (and low (equal? (lowering-tests low) tests) (= (length (lowering-tables low)) (+ sums 1)))
    (printf "NG: windows of several lengths: ~s ~s\n" c low) (exit 1)))
;; .. and one at each lag is added up as it stands
(when (several 0 'k '(- n k)) (printf "NG: a table for one window a lag\n") (exit 1))

;; refusals: two different pairs in one expression share no table;
;; unequal window lengths are not one family
(when (lag-lower '(+ (array-sum (* (slice ps 0 4) (slice qs 0 4)))
                     (array-sum (* (slice ps 0 4) (slice zs 0 4))))
                 '((ps . n) (qs . n) (zs . n)) '())
  (printf "NG: two pairs lowered onto one table\n") (exit 1))
(unless (null? (lag-terms '(array-sum (* (slice ps 0 4) (slice ps 1 4)))))
  (printf "NG: unequal windows made a term\n") (exit 1))
;; a sum that only some coordinates ask for, or one by a variable that the
;; element binds, is no entry of a table
(define (product a b) `(array-sum (* (slice ps ,a (+ ,a m)) (slice ps ,b (+ ,b m)))))
(define (terms-in e) (length (lag-terms e)))
(unless (equal? (map terms-in (list (product 'j 'k)
                                    `(+ ,(product 'j 'k) (* 2.0 ,(product 'k 0)))
                                    `(if (> j 0) ,(product '(- j 1) 'k) 0.0)
                                    `(let ((lo (+ j 1))) (+ ,(product 'lo 'k) ,(product 'j 'k)))
                                    `(range-sum (i 2) ,(product 'j 'i))))
                '(1 2 0 1 0))
  (printf "NG: the terms of a test or of a variable of the element's\n") (exit 1))
;; the lags have a first and a last one only where the extents say so: H may
;; be 0 or less, and then 1 is not the first of 1 and H
(define (lowered? a b)
  (and (lag-lower `(+ ,(product 'j a) ,(product 'j b)) '((ps . n)) '((j . p) (k . q))) #t))
(unless (equal? (map lowered? '((+ j 1) (+ j h) (+ j 1) (+ j p) (+ k h)) '((+ j 3) (+ j 1) (+ j p) (+ j q) (+ j h)))
                '(#t #f #t #f #t))
  (printf "NG: lags compared by what is no extent\n") (exit 1))
;; a window of M elements has none where M is not above 0
(unless (equal? (lowering-tests (lag-lower (product 'j 'k) '((ps . n)) '((j . p) (k . q)))) '((< 0 m) (< 0 p) (< 0 q)))
  (printf "NG: the sum of a window that may be empty\n") (exit 1))
(define counted (seteq 'n 'p 'j))
(for ([c '((#t 0 3 n (+ n 1) (- (+ j n) j) (- (+ j 1) j) (* n p) (quotient (+ n 1) 2) (max 0 (- n 1)) (- (* 2 n) n) (vector-length m))
           (#f -1 m (- n 1) (- n p) (- 0 n) (* n m) (max m (- n 1)) (min n (- n 1)) (- (+ j m) j) (f n)))]
      #:when #t [e (cdr c)])
  (unless (eq? (never-negative? e counted) (car c))
    (printf "NG: is ~s never negative?\n" e) (exit 1)))

;; ---------------- oracle: naive against lowered ----------------

(define (run-oracle prog)
  (define f (make-temporary-file "lag~a.scm"))
  (with-output-to-file f #:exists 'replace
    (lambda () (for ([s prog]) (writeln s))))
  (define out (with-output-to-string
                (lambda ()
                  (system* (find-executable-path "racket")
                           "test-oracle.rkt" "run" (path->string f)))))
  (delete-file f)
  out)

(define prog
  `((define (main)
      (let ((wmax 3) (nobs 4) (p 3) (n 8)
            (ps (vector 0.0 1.0 3.0 4.0 8.0 9.0 13.0 15.0))
            (xd (make-vector 12 0.0))
            (g1 (make-vector 9 0.0))
            (g3 (make-vector 9 0.0)))
        (let (,@(for/list ([dcl tables])
                  `(,(car dcl) (make-vector (* ,@(cadr dcl)) 0.0))))
          (with-arrays ((ps (n)) (xd (p nobs)) (g1 (p p)) (g3 (p p))
                        ,@tables)
            ,fill
            (range-for (j p)
              (range-for (k p)
                (array-set! g1 j k
                            (array-sum (* (row xd j) (row xd k))))))
            ,(costs-known build)
            (range-for (j p)
              (range-for (k p)
                (array-set! g3 j k ,rewritten)))
            0))
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g1 t)) (display " "))
        (newline)
        (do ((t 0 (+ t 1))) ((= t 9))
          (display (vector-ref g3 t)) (display " "))
        (newline)))
    (main)))
(define out (run-oracle prog))
(define lines (filter non-empty-string? (string-split out "\n")))
(unless (and (even? (length lines)) (>= (length lines) 2))
  (printf "NG: oracle output malformed: ~s\n" out) (exit 1))
(define (nums l) (map string->number (string-split l)))
(let loop ([ls lines])
  (unless (null? ls)
    (let ([a (nums (car ls))] [b (nums (cadr ls))])
      (unless (and (= 9 (length a)) (andmap number? a) (andmap number? b)
                   (for/and ([x a] [y b])
                     (< (abs (- x y)) (* 1e-9 (max 1.0 (abs x))))))
        (printf "NG: lowering moved a number:\n~a" out) (exit 1)))
    (loop (cddr ls))))

(printf "PASS lagsum-unit\n")
