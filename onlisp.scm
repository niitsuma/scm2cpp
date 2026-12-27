#lang racket

;;; The utility in this file (atom?) follows the one published in
;;;   Paul Graham, "On Lisp", Prentice Hall, 1993.
;;; The book's code is made freely available by the author at
;;;   http://www.paulgraham.com/onlisp.html
;;; This file is a Scheme/Racket rendering of it.
;;;
;;; Rendering and modifications: Copyright (C) 2011-2026 Hirotaka Niitsuma

(provide atom?)

(define atom? (compose not pair?))
