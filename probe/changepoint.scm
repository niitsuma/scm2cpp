;; changepoint.scm on signals of one and two columns: the segmentation
;; of least penalised cost (cp-pelt) and binary segmentation (cp-binseg).
;; As written every cost is a loop over its segment; with -I y,r each
;; sum must become a read of a table of running sums formed before the
;; search ("range-fold: y rank 1" and "range-fold: r rank 1" in the
;; log), and both must print what the oracle prints.  The data are dyadic, so a sum is the same number in
;; any order.
(include "../examples/kernel-only/changepoint.scm")

;; levels 0, 4, -2 (then 1 in the longer signal) over a dyadic ripple;
;; the second column steps down where the first steps up
(define (fill x n d)
  (do ((i 0 (+ i 1))) ((= i n))
    (let ((lv (if (< i 8) 0.0 (if (< i 19) 4.0 (if (< i 30) -2.0 1.0))))
          (rp (/ (modulo (* i 5) 8) 8.0)))
      (vector-set! x i (+ lv rp))
      (if (= d 2)
          (vector-set! x (+ n i) (- (/ (modulo (* i 3) 4) 4.0) (* 0.5 lv)))
          0)))
  0)

(define (show-cuts v c)
  (do ((k 0 (+ k 1))) ((= k c))
    (display (vector-ref v k)) (display " "))
  (newline))

(define (show-gains v c)
  (do ((k 0 (+ k 1))) ((= k c))
    (display (vector-ref v k)) (display " "))
  (newline))

(define (run-pelt n d pen minsize jump)
  (let* ((x (make-vector (* n d) 0.0))
         (f (make-vector (+ n 1) 0.0)) (prev (make-vector (+ n 1) 0))
         (cand (make-vector (+ n 1) 0)) (kill (make-vector (+ n 1) 0))
         (val (make-vector (+ n 1) 0.0)) (out (make-vector (+ n 1) 0)))
    (fill x n d)
    (let ((c (cp-pelt x f prev cand kill val out n d pen minsize jump)))
      (display (vector-ref f n)) (display " ")
      (show-cuts out c))))

(define (run-binseg n d nbkps pen eps minsize jump)
  (let* ((x (make-vector (* n d) 0.0))
         (sa (make-vector (+ n 1) 0)) (sb (make-vector (+ n 1) 0))
         (sm (make-vector (+ n 1) 0)) (sg (make-vector (+ n 1) 0.0))
         (out (make-vector (+ n 1) 0)) (gain (make-vector (+ n 1) 0.0)))
    (fill x n d)
    (let ((c (cp-binseg x sa sb sm sg out gain n d nbkps pen eps minsize jump)))
      (show-cuts out c)
      (show-gains gain c))))

(define (main)
  (run-pelt 24 1 1.0 2 1)
  (run-pelt 24 1 1.0 2 5)
  (run-pelt 40 1 2.0 3 1)
  (run-pelt 40 1 0.5 7 2)
  (run-pelt 40 2 4.0 2 5)
  (run-pelt 37 2 0.25 1 1)
  (run-pelt 40 1 1000.0 2 5)
  (run-binseg 40 1 3 -1.0 -1.0 2 5)
  (run-binseg 40 2 40 3.0 -1.0 2 1)
  (run-binseg 37 2 37 -1.0 6.0 3 2)
  (run-binseg 40 1 2 -1.0 -1.0 7 4)
  (run-binseg 24 1 24 -1.0 -1.0 2 1))
