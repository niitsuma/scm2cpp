#lang racket

;;; The utilities in this file (atom?, aif) follow those published in
;;;   Paul Graham, "On Lisp", Prentice Hall, 1993.
;;; The book's code is made freely available by the author at
;;;   http://www.paulgraham.com/onlisp.html
;;; This file is a Scheme/Racket rendering of those utilities.
;;;
;;; Rendering and modifications: Copyright (C) 2011-2026 Hirotaka Niitsuma

(provide atom? aif)

(require mzlib/defmacro)

(define atom? (compose not pair?))

;; the anaphoric if: IT is the value of the test, in both branches
(define-macro (aif test-form then-form . else-form)
  `(let ((it ,test-form))
     (if it ,then-form ,@else-form)))

;(aif (> 3 1) it 2)
