;; Small programs, one form each: which vector a name means from one statement to the next. Under --cuda, where these are run as well, a vector may be newer on the device or on the host, and each name for it has to know: a top-level vector that a local variable hides from its function, one that a list, a table or a promise holds, and a variable that is given another one.
;; Each prints its name and then its values; the names of its functions
;; carry the program's name in front.

;; qg-hidden-by-a-number: a function called writes the top-level g, which a local g hides
(define qg-hidden-by-a-number-g (make-vector 40 1.0))
(define (qg-hidden-by-a-number-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-by-a-number-g i (+ x i))))
(define (qg-hidden-by-a-number-f v n) (let ((qg-hidden-by-a-number-g 2.0)) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* qg-hidden-by-a-number-g i))) (qg-hidden-by-a-number-fill-g! n 3.0) (+ qg-hidden-by-a-number-g (vector-ref v 3))))
(define (qg-hidden-by-a-number-h n) (vector-ref qg-hidden-by-a-number-g 5))
(define (qg-hidden-by-a-number-main) (let* ((n 40) (v (make-vector n 0.0))) (display (qg-hidden-by-a-number-f v n)) (display " ") (display (qg-hidden-by-a-number-h n)) (newline) 0))

;; qg-hidden-by-a-parameter: ... a parameter, and the function called reads it
(define qg-hidden-by-a-parameter-g (make-vector 40 1.0))
(define (qg-hidden-by-a-parameter-sum-g n) (let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n) s) (set! s (+ s (vector-ref qg-hidden-by-a-parameter-g i))))))
(define (qg-hidden-by-a-parameter-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-by-a-parameter-g i (+ x i))))
(define (qg-hidden-by-a-parameter-first-g) (vector-ref qg-hidden-by-a-parameter-g 0))
(define (qg-hidden-by-a-parameter-f qg-hidden-by-a-parameter-g n) (qg-hidden-by-a-parameter-fill-g! n 3.0) (+ (qg-hidden-by-a-parameter-first-g) (vector-ref qg-hidden-by-a-parameter-g 0) (qg-hidden-by-a-parameter-sum-g n)))
(define (qg-hidden-by-a-parameter-main) (let* ((n 40) (v (make-vector n 7.0))) (display (qg-hidden-by-a-parameter-f v n)) (newline) 0))

;; qg-hidden-by-a-vector: ... a vector of its own under that name, and a loop's variable
(define qg-hidden-by-a-vector-g (make-vector 40 1.0))
(define (qg-hidden-by-a-vector-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-by-a-vector-g i (+ x i))))
(define (qg-hidden-by-a-vector-last-g n) (vector-ref qg-hidden-by-a-vector-g (- n 1)))
(define (qg-hidden-by-a-vector-f v n) (let ((qg-hidden-by-a-vector-g (make-vector n 5.0))) (qg-hidden-by-a-vector-fill-g! n 4.0) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (vector-ref qg-hidden-by-a-vector-g i))) (+ (qg-hidden-by-a-vector-last-g n) (vector-ref v 2))))
(define (qg-hidden-by-a-vector-k v n) (let ((s 0.0)) (do ((qg-hidden-by-a-vector-g 0 (+ qg-hidden-by-a-vector-g 1))) ((= qg-hidden-by-a-vector-g n) s) (qg-hidden-by-a-vector-fill-g! n (* 1.0 qg-hidden-by-a-vector-g)) (set! s (+ s (qg-hidden-by-a-vector-last-g n))))))
(define (qg-hidden-by-a-vector-main) (let* ((n 40) (v (make-vector n 7.0))) (display (qg-hidden-by-a-vector-f v n)) (display " ") (display (qg-hidden-by-a-vector-k v n)) (newline) 0))

;; qg-hidden-and-written: ... a parameter that is a vector
(define qg-hidden-and-written-g (make-vector 40 1.0))
(define (qg-hidden-and-written-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-and-written-g i (+ x i))))
(define (qg-hidden-and-written-g-put! i x) (vector-set! qg-hidden-and-written-g i x) (* 0.5 x))
(define (qg-hidden-and-written-f qg-hidden-and-written-g n) (qg-hidden-and-written-fill-g! n 3.0) (vector-set! qg-hidden-and-written-g 0 (qg-hidden-and-written-g-put! 5 100.0)) (qg-hidden-and-written-fill-g! 3 1.0) (+ (vector-ref qg-hidden-and-written-g 0) n))
(define (qg-hidden-and-written-show n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref qg-hidden-and-written-g i)))) ((= i n) s)))
(define (qg-hidden-and-written-main) (let* ((n 40) (v (make-vector n 0.0))) (display (qg-hidden-and-written-f v n)) (display " ") (display (qg-hidden-and-written-show n)) (newline) 0))

;; qg-hidden-and-defined-later: ... defined after the function
(define (qg-hidden-and-defined-later-f qg-hidden-and-defined-later-g n) (qg-hidden-and-defined-later-fill-g! n 3.0) (vector-set! qg-hidden-and-defined-later-g 0 (qg-hidden-and-defined-later-g-put! 5 100.0)) (qg-hidden-and-defined-later-fill-g! 3 1.0) (+ (vector-ref qg-hidden-and-defined-later-g 0) n))
(define qg-hidden-and-defined-later-g (make-vector 40 1.0))
(define (qg-hidden-and-defined-later-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-and-defined-later-g i (+ x i))))
(define (qg-hidden-and-defined-later-g-put! i x) (vector-set! qg-hidden-and-defined-later-g i x) (* 0.5 x))
(define (qg-hidden-and-defined-later-show n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref qg-hidden-and-defined-later-g i)))) ((= i n) s)))
(define (qg-hidden-and-defined-later-main) (let* ((n 40) (v (make-vector n 0.0))) (display (qg-hidden-and-defined-later-f v n)) (display " ") (display (qg-hidden-and-defined-later-show n)) (newline) 0))

;; qg-hidden-by-a-function: ... in a closure and in a local function
(define qg-hidden-by-a-function-g (make-vector 40 1.0))
(define (qg-hidden-by-a-function-fill-g! n x) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-hidden-by-a-function-g i (+ x i))))
(define (qg-hidden-by-a-function-g-put! i x) (vector-set! qg-hidden-by-a-function-g i x) (* 0.5 x))
(define (qg-hidden-by-a-function-f v n) (define (qg-hidden-by-a-function-g i) (qg-hidden-by-a-function-fill-g! n 1.0) (qg-hidden-by-a-function-g-put! i 7.0)) (qg-hidden-by-a-function-fill-g! n 3.0) (vector-set! v 0 (qg-hidden-by-a-function-g-put! 5 100.0)) (vector-set! v 1 (qg-hidden-by-a-function-g 9)) (+ (vector-ref v 0) (vector-ref v 1) (qg-hidden-by-a-function-g 11)))
(define (qg-hidden-by-a-function-show n) (do ((i 0 (+ i 1)) (s 0.0 (+ s (vector-ref qg-hidden-by-a-function-g i)))) ((= i n) s)))
(define (qg-hidden-by-a-function-main) (let* ((n 40) (v (make-vector n 0.0))) (display (qg-hidden-by-a-function-f v n)) (display " ") (display (qg-hidden-by-a-function-show n)) (newline) 0))

;; qg-held-by-a-list: a top-level vector that a list holds too, written on the device by way of the list and read on the host by a function called
(define (qg-held-by-a-list-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-held-by-a-list-last v n) (vector-ref v (- n 1)))
(define qg-held-by-a-list-top-v (make-vector 40 3.0))
(define qg-held-by-a-list-top-l (list qg-held-by-a-list-top-v (make-vector 40 0.25)))
(define (qg-held-by-a-list-show-top n) (display (qg-held-by-a-list-last qg-held-by-a-list-top-v n)) (display " "))
(define (qg-held-by-a-list-f n) (qg-held-by-a-list-twice! (list-ref qg-held-by-a-list-top-l 0) n))
(define (qg-held-by-a-list-main) (let ((n 40)) (qg-held-by-a-list-f n) (qg-held-by-a-list-show-top n) (qg-held-by-a-list-twice! qg-held-by-a-list-top-v n) (qg-held-by-a-list-show-top n) (display (qg-held-by-a-list-last (car qg-held-by-a-list-top-l) n)) (newline) 0))

;; qg-held-by-everything: ... by a promise, by a table, by an array of rows
(define (qg-held-by-everything-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-held-by-everything-last v n) (vector-ref v (- n 1)))
(define qg-held-by-everything-top-v (make-vector 40 3.0))
(define qg-held-by-everything-top-p (delay qg-held-by-everything-top-v))
(define qg-held-by-everything-top-m (make-vector 3 qg-held-by-everything-top-v))
(define qg-held-by-everything-top-h (make-hash))
(define (qg-held-by-everything-show-top n) (display (qg-held-by-everything-last qg-held-by-everything-top-v n)) (display " "))
(define (qg-held-by-everything-show-p n) (display (qg-held-by-everything-last (force qg-held-by-everything-top-p) n)) (display " "))
(define (qg-held-by-everything-show-m n) (display (qg-held-by-everything-last (vector-ref qg-held-by-everything-top-m 2) n)) (display " "))
(define (qg-held-by-everything-show-h n) (display (qg-held-by-everything-last (hash-ref qg-held-by-everything-top-h 1) n)) (display " "))
(define (qg-held-by-everything-show-all n) (qg-held-by-everything-show-top n) (qg-held-by-everything-show-p n) (qg-held-by-everything-show-m n) (qg-held-by-everything-show-h n))
(define (qg-held-by-everything-main) (let ((n 40)) (hash-set! qg-held-by-everything-top-h 1 qg-held-by-everything-top-v)
  (qg-held-by-everything-twice! (force qg-held-by-everything-top-p) n) (qg-held-by-everything-show-all n) (qg-held-by-everything-twice! (vector-ref qg-held-by-everything-top-m 1) n) (qg-held-by-everything-show-all n) (qg-held-by-everything-twice! (hash-ref qg-held-by-everything-top-h 1) n) (qg-held-by-everything-show-all n) (qg-held-by-everything-twice! qg-held-by-everything-top-v n) (qg-held-by-everything-show-all n) (newline) 0))

;; qg-written-by-two-names: ... written on the host by one name after the device had it by another
(define (qg-written-by-two-names-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define qg-written-by-two-names-top-v (make-vector 40 3.0))
(define qg-written-by-two-names-top-l (list qg-written-by-two-names-top-v (make-vector 40 0.25)))
(define (qg-written-by-two-names-put-l! i x) (vector-set! (car qg-written-by-two-names-top-l) i x) 0)
(define (qg-written-by-two-names-put-v! i x) (vector-set! qg-written-by-two-names-top-v i x) 0)
(define (qg-written-by-two-names-main) (let ((n 40)) (qg-written-by-two-names-twice! qg-written-by-two-names-top-v n) (qg-written-by-two-names-put-l! 3 100.0) (qg-written-by-two-names-twice! qg-written-by-two-names-top-v n) (qg-written-by-two-names-put-v! 4 50.0) (qg-written-by-two-names-twice! (car qg-written-by-two-names-top-l) n) (display (vector-ref qg-written-by-two-names-top-v 3)) (display " ") (display (vector-ref qg-written-by-two-names-top-v 4)) (display " ") (display (vector-ref (car qg-written-by-two-names-top-l) 5)) (newline) 0))

;; qg-given-another: a variable that is given a vector which the device has written
(define (qg-given-another-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-given-another-f a b n) (let ((v (vector-copy a))) (vector-set! v 0 5.0) (qg-given-another-twice! a n) (set! v a) (vector-set! v 1 7.0) (qg-given-another-twice! v n) (set! v b) (vector-set! v 2 9.0) (vector-ref a 3)))
(define (qg-given-another-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-given-another-f a b n)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref a 5)) (display " ") (display (vector-ref b 2)) (newline) 0))

;; qg-given-another-closure: ... and a closure reads the variable
(define (qg-given-another-closure-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-given-another-closure-f a b n) (let ((v (vector-copy a))) (let ((g (lambda (i) (vector-ref v i)))) (vector-set! v 0 5.0) (qg-given-another-closure-twice! a n) (set! v a) (vector-set! v 1 7.0) (qg-given-another-closure-twice! v n) (let ((s (g 3))) (qg-given-another-closure-twice! b n) (set! v b) (+ s (g 4))))))
(define (qg-given-another-closure-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-given-another-closure-f a b n)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref a 5)) (display " ") (display (vector-ref b 2)) (newline) 0))

;; qg-given-another-loop: ... in a loop, by a choice, by a function that gives one of two
(define (qg-given-another-loop-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-given-another-loop-pick a b k) (if (= k 1) a b))
(define (qg-given-another-loop-f a b n) (let ((v a) (s 0.0)) (do ((k 0 (+ k 1))) ((= k 4)) (qg-given-another-loop-twice! a n) (qg-given-another-loop-twice! b n) (set! v (if (even? k) a b)) (vector-set! v k 1.0) (set! v (qg-given-another-loop-pick a b k)) (set! s (+ s (vector-ref v 9)))) s))
(define (qg-given-another-loop-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-given-another-loop-f a b n)) (display " ") (display (vector-ref a 1)) (display " ") (display (vector-ref a 5)) (display " ") (display (vector-ref b 1)) (newline) 0))

;; qg-given-another-top-level: ... at the top level
(define (qg-given-another-top-level-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define qg-given-another-top-level-g (make-vector 40 1.0))
(define qg-given-another-top-level-h (make-vector 40 2.0))
(define (qg-given-another-top-level-take!) (set! qg-given-another-top-level-g qg-given-another-top-level-h) 0)
(define (qg-given-another-top-level-main) (let* ((n 40)) (qg-given-another-top-level-twice! qg-given-another-top-level-h n) (qg-given-another-top-level-take!) (display (vector-ref qg-given-another-top-level-g 3)) (vector-set! qg-given-another-top-level-g 4 100.0) (qg-given-another-top-level-twice! qg-given-another-top-level-g n) (display " ") (display (vector-ref qg-given-another-top-level-h 4)) (display " ") (display (vector-ref qg-given-another-top-level-h 5)) (newline) 0))

;; qg-given-a-promise: a variable takes the vector of a promise that the device has written
(define (qg-given-a-promise-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define qg-given-a-promise-top-v (make-vector 40 3.0))
(define qg-given-a-promise-top-p (delay qg-given-a-promise-top-v))
(define qg-given-a-promise-h (make-hash))
(define (qg-given-a-promise-f n) (let ((v (hash-ref qg-given-a-promise-h 1))) (vector-set! v 0 9.0) (qg-given-a-promise-twice! qg-given-a-promise-top-v n) (set! v (force qg-given-a-promise-top-p)) (+ (vector-ref v 1) (vector-ref (hash-ref qg-given-a-promise-h 1) 0))))
(define (qg-given-a-promise-k n) (let ((v (hash-ref qg-given-a-promise-h 1))) (let ((g (lambda () (set! v (force qg-given-a-promise-top-p)) 0))) (vector-set! v 0 9.0) (qg-given-a-promise-twice! qg-given-a-promise-top-v n) (g) (+ (vector-ref v 1) (vector-ref (hash-ref qg-given-a-promise-h 1) 0)))))
(define (qg-given-a-promise-main) (let ((n 40)) (hash-set! qg-given-a-promise-h 1 (make-vector n 1.0)) (display (qg-given-a-promise-f n)) (display " ") (display (vector-ref qg-given-a-promise-top-v 7)) (display " ") (display (qg-given-a-promise-k n)) (display " ") (display (vector-ref qg-given-a-promise-top-v 7)) (newline) 0))

;; qg-turns-on-the-host: a loop of the host alone, that writes a variable's vectors in turn
(define (qg-turns-on-the-host-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-turns-on-the-host-f a b n) (let ((v a)) (qg-turns-on-the-host-twice! a n) (qg-turns-on-the-host-twice! b n) (do ((k 0 (+ k 1))) ((= k 5)) (set! v (if (even? k) b a)) (vector-set! v k (+ 10.0 (vector-ref v k)))) (qg-turns-on-the-host-twice! a n) (qg-turns-on-the-host-twice! b n) (vector-ref v 0)))
(define (qg-turns-on-the-host-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-turns-on-the-host-f a b n)) (do ((k 0 (+ k 1))) ((= k 6)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-turns-promise-table: ... the vectors are a promise's and a table's
(define (qg-turns-promise-table-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define qg-turns-promise-table-a (make-vector 40 1.0))
(define qg-turns-promise-table-p (delay qg-turns-promise-table-a))
(define qg-turns-promise-table-h (make-hash))
(define (qg-turns-promise-table-f n) (let ((v (make-vector n 0.0))) (qg-turns-promise-table-twice! qg-turns-promise-table-a n) (qg-turns-promise-table-twice! (hash-ref qg-turns-promise-table-h 1) n) (do ((k 0 (+ k 1))) ((= k 5)) (set! v (if (even? k) (force qg-turns-promise-table-p) (hash-ref qg-turns-promise-table-h 1))) (vector-set! v k (+ 10.0 (vector-ref v k)))) (qg-turns-promise-table-twice! qg-turns-promise-table-a n) (qg-turns-promise-table-twice! (hash-ref qg-turns-promise-table-h 1) n) (vector-ref v 0)))
(define (qg-turns-promise-table-main) (let* ((n 40)) (hash-set! qg-turns-promise-table-h 1 (make-vector n 2.0)) (display (qg-turns-promise-table-f n)) (do ((k 0 (+ k 1))) ((= k 6)) (display " ") (display (vector-ref qg-turns-promise-table-a k)) (display " ") (display (vector-ref (hash-ref qg-turns-promise-table-h 1) k))) (newline) 0))

;; qg-written-and-given-another: ... the value of an assignment writes the vector that the variable had
(define (qg-written-and-given-another-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define qg-written-and-given-another-top-v (make-vector 40 1.0))
(define qg-written-and-given-another-top-p (delay qg-written-and-given-another-top-v))
(define (qg-written-and-given-another-f a n) (qg-written-and-given-another-twice! qg-written-and-given-another-top-v n) (set! qg-written-and-given-another-top-v (let ((y a)) (vector-set! qg-written-and-given-another-top-v 3 100.0) y)) (qg-written-and-given-another-twice! (force qg-written-and-given-another-top-p) n) (vector-set! qg-written-and-given-another-top-v 4 7.0) (qg-written-and-given-another-twice! qg-written-and-given-another-top-v n) (vector-ref (force qg-written-and-given-another-top-p) 3))
(define (qg-written-and-given-another-main) (let* ((n 40) (a (make-vector n 5.0))) (display (qg-written-and-given-another-f a n)) (display " ") (display (vector-ref a 4)) (display " ") (display (vector-ref a 5)) (display " ") (display (vector-ref (force qg-written-and-given-another-top-p) 4)) (newline) 0))

;; qg-turns-by-a-closure: ... with a closure over the variable, and one that gives it another vector
(define (qg-turns-by-a-closure-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-turns-by-a-closure-f a b n) (let ((v a)) (let ((next! (lambda (k) (set! v (if (even? k) b a)) 0)) (at (lambda (i) (vector-ref v i))))
   (qg-turns-by-a-closure-twice! a n) (qg-turns-by-a-closure-twice! b n) (do ((k 0 (+ k 1))) ((= k 5)) (next! k) (vector-set! v k (+ 10.0 (at k)))) (qg-turns-by-a-closure-twice! a n) (qg-turns-by-a-closure-twice! b n) (at 0))))
(define (qg-turns-by-a-closure-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-turns-by-a-closure-f a b n)) (do ((k 0 (+ k 1))) ((= k 6)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-statements-in-a-row: ... in a row of statements inside a choice and a named loop
(define (qg-statements-in-a-row-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-statements-in-a-row-f a b n) (let ((v a) (s 0.0)) (qg-statements-in-a-row-twice! a n) (qg-statements-in-a-row-twice! b n)
  (if (> n 3) (begin (vector-set! v 0 50.0) (set! v b) (vector-set! v 1 60.0) (set! v a) (vector-set! v 2 70.0)))
  (qg-statements-in-a-row-twice! a n) (qg-statements-in-a-row-twice! b n)
  (let go ((k 0)) (if (< k 4) (begin (vector-set! v k 1.0) (set! v (if (= k 1) b a)) (go (+ k 1)))))
  (qg-statements-in-a-row-twice! a n) (qg-statements-in-a-row-twice! b n) (vector-ref v 0)))
(define (qg-statements-in-a-row-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-statements-in-a-row-f a b n)) (do ((k 0 (+ k 1))) ((= k 6)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-given-by-a-closure-called: one expression writes a variable's vector and calls a closure that gives the variable another one
(define (qg-given-by-a-closure-called-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-given-by-a-closure-called-f a b n) (let ((v a) (s 0.0)) (let ((next! (lambda (k) (set! v (if (even? k) b a)) 1.0)))
   (qg-given-by-a-closure-called-twice! a n) (qg-given-by-a-closure-called-twice! b n)
   (set! s (+ s (begin (vector-set! v 0 50.0) (next! 0))))
   (qg-given-by-a-closure-called-twice! a n) (qg-given-by-a-closure-called-twice! b n)
   (set! s (+ s (begin (vector-set! v 1 60.0) (next! 1)) (begin (vector-set! v 2 70.0) (next! 2))))
   (qg-given-by-a-closure-called-twice! a n) (qg-given-by-a-closure-called-twice! b n) (+ s (vector-ref v 0)))))
(define (qg-given-by-a-closure-called-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-given-by-a-closure-called-f a b n)) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-given-by-a-function-called: ... a top-level variable, and a function of the program
(define (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-given-by-a-function-called-v i (* 2.0 (vector-ref qg-given-by-a-function-called-v i)))))
(define qg-given-by-a-function-called-a (make-vector 40 1.0))
(define qg-given-by-a-function-called-b (make-vector 40 2.0))
(define qg-given-by-a-function-called-v qg-given-by-a-function-called-a)
(define (qg-given-by-a-function-called-next! k) (set! qg-given-by-a-function-called-v (if (even? k) qg-given-by-a-function-called-b qg-given-by-a-function-called-a)) 1.0)
(define (qg-given-by-a-function-called-f n) (let ((s 0.0))
   (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-a n) (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-b n)
   (set! s (+ s (begin (vector-set! qg-given-by-a-function-called-v 0 50.0) (qg-given-by-a-function-called-next! 0))))
   (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-a n) (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-b n)
   (set! s (+ s (begin (vector-set! qg-given-by-a-function-called-v 1 60.0) (qg-given-by-a-function-called-next! 1)) (begin (vector-set! qg-given-by-a-function-called-v 2 70.0) (qg-given-by-a-function-called-next! 2))))
   (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-a n) (qg-given-by-a-function-called-twice! qg-given-by-a-function-called-b n) (+ s (vector-ref qg-given-by-a-function-called-v 0))))
(define (qg-given-by-a-function-called-main) (let* ((n 40)) (display (qg-given-by-a-function-called-f n)) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (vector-ref qg-given-by-a-function-called-a k)) (display " ") (display (vector-ref qg-given-by-a-function-called-b k))) (newline) 0))

;; qg-written-and-given-by-a-call: ... a function that writes the vector of a variable and gives it another one
(define (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-written-and-given-by-a-call-v i (* 2.0 (vector-ref qg-written-and-given-by-a-call-v i)))))
(define qg-written-and-given-by-a-call-a (make-vector 40 1.0))
(define qg-written-and-given-by-a-call-b (make-vector 40 2.0))
(define qg-written-and-given-by-a-call-v qg-written-and-given-by-a-call-a)
(define (qg-written-and-given-by-a-call-put-next! i x k) (vector-set! qg-written-and-given-by-a-call-v i x) (set! qg-written-and-given-by-a-call-v (if (even? k) qg-written-and-given-by-a-call-b qg-written-and-given-by-a-call-a)) x)
(define (qg-written-and-given-by-a-call-f n) (let ((s 0.0))
   (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-a n) (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-b n)
   (qg-written-and-given-by-a-call-put-next! 0 50.0 0)
   (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-a n) (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-b n)
   (set! s (+ s (qg-written-and-given-by-a-call-put-next! 1 60.0 1) (qg-written-and-given-by-a-call-put-next! 2 70.0 2)))
   (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-a n) (qg-written-and-given-by-a-call-twice! qg-written-and-given-by-a-call-b n) (+ s (vector-ref qg-written-and-given-by-a-call-v 0))))
(define (qg-written-and-given-by-a-call-main) (let* ((n 40)) (display (qg-written-and-given-by-a-call-f n)) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (vector-ref qg-written-and-given-by-a-call-a k)) (display " ") (display (vector-ref qg-written-and-given-by-a-call-b k))) (newline) 0))

;; qg-written-and-given-by-a-closure: ... by a local function
(define (qg-written-and-given-by-a-closure-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-written-and-given-by-a-closure-f a b n) (let ((v a) (s 0.0)) (let ((put-next! (lambda (i x k) (vector-set! v i x) (set! v (if (even? k) b a)) x)))
   (qg-written-and-given-by-a-closure-twice! a n) (qg-written-and-given-by-a-closure-twice! b n)
   (put-next! 0 50.0 0)
   (qg-written-and-given-by-a-closure-twice! a n) (qg-written-and-given-by-a-closure-twice! b n)
   (set! s (+ s (put-next! 1 60.0 1) (put-next! 2 70.0 2)))
   (qg-written-and-given-by-a-closure-twice! a n) (qg-written-and-given-by-a-closure-twice! b n) (+ s (vector-ref v 0)))))
(define (qg-written-and-given-by-a-closure-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-written-and-given-by-a-closure-f a b n)) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-given-a-new-one: ... a new vector, while another name has the old one
(define (qg-given-a-new-one-twice! qg-given-a-new-one-v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! qg-given-a-new-one-v i (* 2.0 (vector-ref qg-given-a-new-one-v i)))))
(define qg-given-a-new-one-a (make-vector 40 1.0))
(define qg-given-a-new-one-v qg-given-a-new-one-a)
(define (qg-given-a-new-one-renew! x) (set! qg-given-a-new-one-v (make-vector 40 x)) 1.0)
(define (qg-given-a-new-one-put-renew! i x) (vector-set! qg-given-a-new-one-v i x) (set! qg-given-a-new-one-v (make-vector 40 x)) 1.0)
(define (qg-given-a-new-one-f n) (let ((s 0.0))
   (qg-given-a-new-one-twice! qg-given-a-new-one-a n)
   (set! s (+ s (begin (vector-set! qg-given-a-new-one-v 0 50.0) (qg-given-a-new-one-renew! 3.0)) (vector-ref qg-given-a-new-one-v 1)))
   (qg-given-a-new-one-twice! qg-given-a-new-one-a n) (qg-given-a-new-one-twice! qg-given-a-new-one-v n) (set! qg-given-a-new-one-v qg-given-a-new-one-a) (qg-given-a-new-one-twice! qg-given-a-new-one-a n)
   (set! s (+ s (qg-given-a-new-one-put-renew! 1 60.0) (vector-ref qg-given-a-new-one-v 1)))
   (qg-given-a-new-one-twice! qg-given-a-new-one-a n) (qg-given-a-new-one-twice! qg-given-a-new-one-v n) (set! qg-given-a-new-one-v qg-given-a-new-one-a) (qg-given-a-new-one-twice! qg-given-a-new-one-a n)
   (qg-given-a-new-one-put-renew! 2 70.0)
   (qg-given-a-new-one-twice! qg-given-a-new-one-a n) (qg-given-a-new-one-twice! qg-given-a-new-one-v n) (+ s (vector-ref qg-given-a-new-one-v 0))))
(define (qg-given-a-new-one-main) (let* ((n 40)) (display (qg-given-a-new-one-f n)) (do ((k 0 (+ k 1))) ((= k 4)) (display " ") (display (vector-ref qg-given-a-new-one-a k))) (newline) 0))

;; qg-read-in-the-same-expression: the vector a variable is given is newer on the device, and read in the same expression
(define (qg-read-in-the-same-expression-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-read-in-the-same-expression-f a b n) (let ((v a) (s 0.0) (p (delay b)) (h (make-hash))) (hash-set! h 0 a)
   (let ((next! (lambda (k) (set! v (if (even? k) (force p) (hash-ref h 0))) 1.0)))
   (qg-read-in-the-same-expression-twice! a n) (qg-read-in-the-same-expression-twice! b n)
   (set! s (+ s (next! 0) (vector-ref v 1)))
   (qg-read-in-the-same-expression-twice! a n) (qg-read-in-the-same-expression-twice! b n)
   (set! s (+ s (begin (set! v (hash-ref h 0)) 1.0) (vector-ref v 2)))
   (qg-read-in-the-same-expression-twice! a n) (qg-read-in-the-same-expression-twice! b n)
   (set! s (+ s (next! 1) (vector-ref v 3) (next! 2) (vector-ref v 4) (begin (vector-set! v 5 100.0) 1.0)))
   (qg-read-in-the-same-expression-twice! a n) (qg-read-in-the-same-expression-twice! b n) (+ s (vector-ref v 0)))))
(define (qg-read-in-the-same-expression-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-read-in-the-same-expression-f a b n)) (do ((k 0 (+ k 1))) ((= k 6)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-in-tests-and-first-values: ... in the test of a choice, the bound of a loop, the values of a let
(define (qg-in-tests-and-first-values-twice! v n) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (* 2.0 (vector-ref v i)))))
(define (qg-in-tests-and-first-values-f a b n) (let ((v a) (s 0.0)) (let ((other! (lambda () (set! v (if (> (vector-ref v 0) 5.0) a b)) 1.0)))
   (qg-in-tests-and-first-values-twice! a n) (qg-in-tests-and-first-values-twice! b n)
   (if (> (+ (other!) (vector-ref v 1)) 4.0) (set! s (+ s 1.0)) (set! s (+ s 2.0)))
   (qg-in-tests-and-first-values-twice! a n) (qg-in-tests-and-first-values-twice! b n)
   (let ((x (begin (other!) (vector-ref v 2))) (y (begin (set! v a) (vector-ref v 3)))) (set! s (+ s x y)))
   (qg-in-tests-and-first-values-twice! a n) (qg-in-tests-and-first-values-twice! b n)
   (do ((k 0 (+ k 1))) ((>= (* 1.0 k) (begin (set! v b) (vector-ref v 4))) 0) (set! s (+ s 1.0)))
   (qg-in-tests-and-first-values-twice! a n) (qg-in-tests-and-first-values-twice! b n) (+ s (vector-ref v 0)))))
(define (qg-in-tests-and-first-values-main) (let* ((n 40) (a (make-vector n 1.0)) (b (make-vector n 2.0))) (display (qg-in-tests-and-first-values-f a b n)) (do ((k 0 (+ k 1))) ((= k 2)) (display " ") (display (vector-ref a k)) (display " ") (display (vector-ref b k))) (newline) 0))

;; qg-loop-gives-another: a loop whose variable is given another vector inside, and a new one at each step
(define (qg-loop-gives-another-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-loop-gives-another-put! v i x) (vector-set! v i x) x)
(define (qg-loop-gives-another-f n) (let ((s 0.0)) (let next ((k 0) (y (make-vector n 1.0))) (if (< k 3) (begin (set! y (qg-loop-gives-another-ramp n 3.0)) (set! s (+ s (vector-ref y 1))) (next (+ k 1) (qg-loop-gives-another-ramp n 0.5))) (qg-loop-gives-another-put! y 2 1.0))) s))
(define (qg-loop-gives-another-main) (display (qg-loop-gives-another-f 5)) (newline) 0)

;; qg-loop-gives-another-value: ... its value used
(define (qg-loop-gives-another-value-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-loop-gives-another-value-put! v i x) (vector-set! v i x) x)
(define (qg-loop-gives-another-value-f n) (+ 1.0 (let next ((k 0) (y (make-vector n 1.0))) (if (< k 3) (begin (set! y (qg-loop-gives-another-value-ramp n 3.0)) (next (+ k 1) (qg-loop-gives-another-value-ramp n (vector-ref y 1)))) (+ (vector-ref y 1) (qg-loop-gives-another-value-put! y 2 1.0))))))
(define (qg-loop-gives-another-value-main) (display (qg-loop-gives-another-value-f 5)) (newline) 0)

;; qg-loop-only-hands-on: ... only handed on, never read
(define (qg-loop-only-hands-on-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-loop-only-hands-on-put! v i x) (vector-set! v i x) x)
(define (qg-loop-only-hands-on-f n) (let next ((k 0) (y (make-vector n 1.0))) (if (< k 3) (begin (set! y (qg-loop-only-hands-on-ramp n 3.0)) (next (+ k 1) (qg-loop-only-hands-on-ramp n 0.5))) (qg-loop-only-hands-on-put! y 2 1.0))))
(define (qg-loop-only-hands-on-main) (display (qg-loop-only-hands-on-f 5)) (newline) 0)

;; qg-loop-not-in-tail: ... not in tail position
(define (qg-loop-not-in-tail-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-loop-not-in-tail-f n) (let next ((k 0) (y (make-vector n 1.0))) (if (< k 3) (begin (set! y (qg-loop-not-in-tail-ramp n (+ 1.0 (vector-ref y 1)))) (+ (vector-ref y 0) (next (+ k 1) y))) (vector-ref y 2))))
(define (qg-loop-not-in-tail-main) (display (qg-loop-not-in-tail-f 5)) (newline) 0)

;; qg-loop-from-outside: a vector from outside, then one assigned: the outer one stays
(define (qg-loop-from-outside-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-loop-from-outside-f v n) (let next ((k 0) (y v)) (if (< k 3) (begin (vector-set! y 0 (+ (vector-ref y 0) 1.0)) (set! y (qg-loop-from-outside-ramp n (* 1.0 k))) (+ (vector-ref y 0) (next (+ k 1) y))) (vector-ref y 2))))
(define (qg-loop-from-outside-main) (let ((v (make-vector 5 2.0))) (display (qg-loop-from-outside-f v 5)) (display " ") (display (vector-ref v 0)) (newline) 0))

;; qg-loop-list: a list: the variable of the loop moves on, the list outside stays
(define (qg-loop-list-f l n) (let next ((k 0) (r l)) (if (< k n) (begin (set! r (cdr r)) (+ (car r) (next (+ k 1) r))) 0.0)))
(define (qg-loop-list-main) (let ((l (list 1.0 2.0 3.0 4.0))) (display (qg-loop-list-f l 2)) (display " ") (display (car l)) (newline) 0))

;; qg-loop-table: a table
(define (qg-loop-table-g h) (let ((m (make-hash))) (hash-set! m 1 (+ 1.0 (hash-ref h 1))) m))
(define (qg-loop-table-f h n) (let next ((k 0) (t h)) (if (< k n) (begin (set! t (qg-loop-table-g t)) (+ (hash-ref t 1) (next (+ k 1) t))) 0.0)))
(define (qg-loop-table-main) (let ((h (make-hash))) (hash-set! h 1 2.0) (display (qg-loop-table-f h 3)) (display " ") (display (hash-ref h 1)) (newline) 0))

;; qg-loop-rows: a vector of constant length, and rows
(define (qg-loop-rows-f v n) (let next ((k 0) (r v)) (if (< k n) (begin (set! r (vector (vector-ref r 1) (+ 1.0 (vector-ref r 0)))) (+ (vector-ref r 0) (next (+ k 1) r))) 0.0)))
(define (qg-loop-rows-g m n) (let next ((k 0) (r (vector-ref m 0))) (if (< k n) (begin (set! r (vector-ref m (+ k 1))) (+ (vector-ref r 0) (next (+ k 1) r))) (vector-ref r 1))))
(define (qg-loop-rows-main) (let ((v (vector 1.0 2.0)) (m (vector (vector 1.0 2.0) (vector 3.0 4.0) (vector 5.0 6.0)))) (display (qg-loop-rows-f v 3)) (display " ") (display (vector-ref v 0)) (display " ") (display (qg-loop-rows-g m 2)) (display " ") (display (vector-ref (vector-ref m 0) 0)) (newline) 0))

;; qg-parameter-of-a-lambda: a function that is a value, whose parameter is assigned; a local function
(define (qg-parameter-of-a-lambda-ramp n x) (let ((v (make-vector n x))) (do ((i 0 (+ i 1))) ((= i n)) (vector-set! v i (+ (vector-ref v i) (* 0.125 i)))) v))
(define (qg-parameter-of-a-lambda-f w n) (let ((h (lambda (v k) (if (> k 1) (set! v (qg-parameter-of-a-lambda-ramp n 7.0))) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0)))) (+ (h w 1) (* 100.0 (h w 2)))))
(define (qg-parameter-of-a-lambda-g w n) (define (h v k) (if (> k 1) (set! v (qg-parameter-of-a-lambda-ramp n 7.0))) (vector-set! v 0 (+ 1.0 (vector-ref v 0))) (vector-ref v 0)) (+ (h w 1) (* 100.0 (h w 2))))
(define (qg-parameter-of-a-lambda-main) (let ((w (make-vector 4 2.0))) (display (qg-parameter-of-a-lambda-f w 4)) (display " ") (display (qg-parameter-of-a-lambda-g w 4)) (display " ") (display (vector-ref w 0)) (newline) 0))

(define (main)
  (display "qg-hidden-by-a-number") (newline)
  (qg-hidden-by-a-number-main)
  (display "qg-hidden-by-a-parameter") (newline)
  (qg-hidden-by-a-parameter-main)
  (display "qg-hidden-by-a-vector") (newline)
  (qg-hidden-by-a-vector-main)
  (display "qg-hidden-and-written") (newline)
  (qg-hidden-and-written-main)
  (display "qg-hidden-and-defined-later") (newline)
  (qg-hidden-and-defined-later-main)
  (display "qg-hidden-by-a-function") (newline)
  (qg-hidden-by-a-function-main)
  (display "qg-held-by-a-list") (newline)
  (qg-held-by-a-list-main)
  (display "qg-held-by-everything") (newline)
  (qg-held-by-everything-main)
  (display "qg-written-by-two-names") (newline)
  (qg-written-by-two-names-main)
  (display "qg-given-another") (newline)
  (qg-given-another-main)
  (display "qg-given-another-closure") (newline)
  (qg-given-another-closure-main)
  (display "qg-given-another-loop") (newline)
  (qg-given-another-loop-main)
  (display "qg-given-another-top-level") (newline)
  (qg-given-another-top-level-main)
  (display "qg-given-a-promise") (newline)
  (qg-given-a-promise-main)
  (display "qg-turns-on-the-host") (newline)
  (qg-turns-on-the-host-main)
  (display "qg-turns-promise-table") (newline)
  (qg-turns-promise-table-main)
  (display "qg-written-and-given-another") (newline)
  (qg-written-and-given-another-main)
  (display "qg-turns-by-a-closure") (newline)
  (qg-turns-by-a-closure-main)
  (display "qg-statements-in-a-row") (newline)
  (qg-statements-in-a-row-main)
  (display "qg-given-by-a-closure-called") (newline)
  (qg-given-by-a-closure-called-main)
  (display "qg-given-by-a-function-called") (newline)
  (qg-given-by-a-function-called-main)
  (display "qg-written-and-given-by-a-call") (newline)
  (qg-written-and-given-by-a-call-main)
  (display "qg-written-and-given-by-a-closure") (newline)
  (qg-written-and-given-by-a-closure-main)
  (display "qg-given-a-new-one") (newline)
  (qg-given-a-new-one-main)
  (display "qg-read-in-the-same-expression") (newline)
  (qg-read-in-the-same-expression-main)
  (display "qg-in-tests-and-first-values") (newline)
  (qg-in-tests-and-first-values-main)
  (display "qg-loop-gives-another") (newline)
  (qg-loop-gives-another-main)
  (display "qg-loop-gives-another-value") (newline)
  (qg-loop-gives-another-value-main)
  (display "qg-loop-only-hands-on") (newline)
  (qg-loop-only-hands-on-main)
  (display "qg-loop-not-in-tail") (newline)
  (qg-loop-not-in-tail-main)
  (display "qg-loop-from-outside") (newline)
  (qg-loop-from-outside-main)
  (display "qg-loop-list") (newline)
  (qg-loop-list-main)
  (display "qg-loop-table") (newline)
  (qg-loop-table-main)
  (display "qg-loop-rows") (newline)
  (qg-loop-rows-main)
  (display "qg-parameter-of-a-lambda") (newline)
  (qg-parameter-of-a-lambda-main)
  0)
