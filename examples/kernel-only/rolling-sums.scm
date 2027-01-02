;; The sum and the standard deviation of every window of W values, O(n) for
;; each W, with the digits of the window's own values.
;;
;; Differences of the series' prefix sums are O(n) as well, and lose digits:
;; a prefix sum is as large as all that came before. Behind one value of 1e8
;; the standard deviation of ordinary values came out wrong by a quarter, and
;; where a price was calm after a million rows, as zero.
;;
;; Of the places 0, W, 2W, .. exactly one, B, is in each window. What the
;; window has from B on and what it has before B are two running sums that
;; start there, one forward, which FORE keeps, and one backward; the window's
;; sum is theirs, and no number of another window is in it.
;;
;; OUT receives the N - W + 1 complete windows, as in rolling-minmax.scm:
;; OUT[i] is the statistic over X[i .. i+W-1]. W is 1 to N.

(define (rolling-sum x out n w)
  (let ((fore (make-vector w 0.0)))
    (do ((b 0 (+ b w)))
        ((>= b n))
      (let ((acc 0.0)
            (m (min w (- n b))))
        (do ((e 0 (+ e 1))) ((= e m))
          (set! acc (+ acc (vector-ref x (+ b e))))
          (vector-set! fore e acc)))
      (let ((acc 0.0))
        (do ((i b (- i 1)))
            ((or (< i 0) (= i (- b w))))
          (if (< i b)
              (set! acc (+ acc (vector-ref x i)))
              0)
          (if (<= (+ i w) n)
              (vector-set! out i (+ acc (vector-ref fore (- (+ i w) (+ b 1)))))
              0))))
    0))

;; The values go as their distances from X[B]. That is a value of the window
;; itself, so at least the W-th part of the sum of squares is left when the
;; square of their mean is taken from it, however far the window is from
;; zero, and a window of equal values has the deviation 0. DDOF is what N
;; loses in the divisor, 1 for the sample's.
(define (rolling-std x out n w ddof)
  (let ((fore1 (make-vector w 0.0))
        (fore2 (make-vector w 0.0)))
    (do ((b 0 (+ b w)))
        ((>= b n))
      (let ((xb (vector-ref x b)))
        (let ((s1 0.0)
              (s2 0.0)
              (m (min w (- n b))))
          (do ((e 0 (+ e 1))) ((= e m))
            (let ((u (- (vector-ref x (+ b e)) xb)))
              (set! s1 (+ s1 u))
              (set! s2 (+ s2 (* u u)))
              (vector-set! fore1 e s1)
              (vector-set! fore2 e s2))))
        (let ((s1 0.0)
              (s2 0.0))
          (do ((i b (- i 1)))
              ((or (< i 0) (= i (- b w))))
            (if (< i b)
                (let ((u (- (vector-ref x i) xb)))
                  (set! s1 (+ s1 u))
                  (set! s2 (+ s2 (* u u))))
                0)
            (if (<= (+ i w) n)
                (let* ((e (- (+ i w) (+ b 1)))
                       (t1 (+ s1 (vector-ref fore1 e)))
                       (t2 (+ s2 (vector-ref fore2 e))))
                  (vector-set! out i (sqrt (/ (- t2 (/ (* t1 t1) w))
                                              (- w ddof)))))
                0)))))
    0))
