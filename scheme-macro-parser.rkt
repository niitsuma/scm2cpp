#lang racket


;; Neither macro-debugger module is used here: expand-only is called by the
;; program this module writes out and runs, which requires it for itself.
;; macro-debugger/stepper is the graphical stepper, and requiring it
;; initialised GTK, so the translator would not start without a display.

(require mzlib/defmacro)
(require  mzlib/compat)
(require mzlib/string)

(require racket/system)

(provide 
 s-read-div-define
 s-read-file-div-define
 s-readed-div-define-to-expand-code-str
 scheme-code-string-macro-expand
 new-temporary-file
)

;; make-temporary-file, tried again when the name is taken: two
;; translations started at the same moment can pick one name, and the
;; later one ended with "file exists".
;;[ja] 一時ファイルを作る。同時に始まった翻訳どうしが同じ名前を選ぶことが
;;[ja] あるので、既にあれば別の名前でやり直す。
(define (new-temporary-file template [tries 20])
  (define f
    (with-handlers ([exn:fail:filesystem?
                     (lambda (e) (if (> tries 0) #f (raise e)))])
      (make-temporary-file template)))
  (or f
      (begin (sleep (* 0.01 (random)))
             (new-temporary-file template (- tries 1)))))


(define additional-expand-macro-symbols '(quasiquote))

;; (define (extract-define-name sexp)
;;   (let ((s1 (car sexp)))
;;     (if (atom? s1) s1 (caadr))))
       


(define (s-read-div-define )
  (let loop ( (macro-define-sexp-list '()) (define-sexp-list '()) (other-sexp-list '()) (s (read)) )
          (if (eof-object? s)
              (list (reverse macro-define-sexp-list)  (reverse define-sexp-list)(reverse other-sexp-list))
              (let ((s1 (car s)))
                ;;(display (extract-define-name s))
                (cond
                  ((or (eq? s1 'define-macro) (eq? s1 'defmacro) (eq? s1 'syntax-rules ) (eq? s1 'syntax-case ) (eq? s1 'define-syntax  ))
                   (if (atom? (cadr s))
                       (loop (cons (cons (cadr s)  s) macro-define-sexp-list) define-sexp-list other-sexp-list (read))
                       (loop (cons (cons (caadr s)  s) macro-define-sexp-list) define-sexp-list other-sexp-list (read))
                       ))
                  ;((eq? s1 'define)
                  ; (loop macro-define-sexp-list (cons s define-sexp-list) other-sexp-list (read)))
                  (else 
                   (loop macro-define-sexp-list define-sexp-list (cons s other-sexp-list) (read))
                   ))))))

(define (s-readed-div-define-result-recompose-list slst)
  (let ((macro-name-list (map car  (car slst)) ))
 (append
  (list '('require 'mzlib/defmacro))
  (list (cons 'provide  macro-name-list))
  (map cdr  (car slst))
  (cadr slst)
  (caddr slst))))
  
(define (s-readed-div-define-to-expand-code-str slst)
  ;(display slst)
  (let* ((macro-name-symbol-list 
	  (append (map car  (car slst)) additional-expand-macro-symbols )
	  )
         (macro-name-qlist-str (apply string-append (map (lambda (x) (string-append "#'" (symbol->string x) " ")) macro-name-symbol-list)))
         (macro-name-list-str (apply string-append (map (lambda (x) (string-append " " (symbol->string x) " ")) macro-name-symbol-list)))
         )
    
    ;(display macro-name-symbol-list)
    (display "#lang scheme")
    (display
"
(require mzlib/defmacro)
(require macro-debugger/expand)") (newline)
    (map 
     (lambda (s) (write (cdr s)) (newline))
     (car slst))
    (display  (format "(provide ~a)" macro-name-list-str)) (newline)
    (map 
     (lambda (s)
       (display "(write (syntax->datum (expand-only #'" ) (write s) (display (format "(list ~a))))(newline)"  macro-name-qlist-str))(newline))
     (cadr slst)
     )
    (map 
     (lambda (s)
       (display "(write (syntax->datum (expand-only #'" ) (write s) (display (format "(list ~a))))(newline)"  macro-name-qlist-str))(newline))
     (caddr slst)
     )
    ))
  

  
(define (s-read-file-div-define file-name)
  (with-input-from-file file-name s-read-div-define))
  

;; The built-in macro layer: the define-macro forms of array-macros.scm,
;; seeded into every expansion whose source mentions one of their names.
;; A file's own define-macro of the same name shadows the built-in. The
;; fast path -- returning the source untouched when there is nothing to
;; expand -- is kept for files that use neither their own macros nor the
;; layer, so their text (and float formatting) never round-trips.
(define builtin-macro-file
  (build-path (let ([src (variable-reference->module-source
                          (#%variable-reference))])
                (if (path? src)
                    (let-values ([(dir _n _d) (split-path src)]) dir)
                    (current-directory)))
              "array-macros.scm"))

(define builtin-macros           ; ((name . defsexp) ...), read once
  (if (file-exists? builtin-macro-file)
      (with-input-from-file builtin-macro-file
        (lambda ()
          (let loop ([acc '()])
            (let ([f (read)])
              (if (eof-object? f)
                  (reverse acc)
                  (loop (cons (cons (if (atom? (cadr f)) (cadr f) (caadr f)) f)
                              acc)))))))
      '()))

(define (sexp-mentions-any? names s)
  (cond [(symbol? s) (memq s names)]
        [(pair? s) (or (sexp-mentions-any? names (car s))
                       (sexp-mentions-any? names (cdr s)))]
        [else #f]))

(define (seed-builtins sread-ret)
  ;; The layer is seeded whole or not at all: its macros expand into one
  ;; another (range-sum produces a range-fold), so seeding only the names
  ;; the source spells would leave an inner call unexpanded, to be
  ;; mistaken for a function downstream. Mentioning any of them brings
  ;; the set; a file's own definition of a name still shadows it.  The
  ;; file's own macros count as mentions too: one that expands into
  ;; for*/sum names the layer only in its body.
  (let* ([own (map car (car sread-ret))]
         [names (map car builtin-macros)]
         [wanted (if (or (sexp-mentions-any? names (cdr sread-ret))
                         (sexp-mentions-any? names (map cdr (car sread-ret))))
                     (filter (lambda (b) (not (memq (car b) own)))
                             builtin-macros)
                     '())])
    (if (null? wanted)
        sread-ret
        (cons (append wanted (car sread-ret)) (cdr sread-ret)))))

(define (scheme-code-string-macro-expand scmcode)
  (let ((sread-ret (seed-builtins
                    (with-input-from-string scmcode s-read-div-define))))
    (if (null? (car sread-ret))
       scmcode
       ;; The expander program goes to a file of this process's own: a
       ;; fixed name would be shared by every translation running on
       ;; the machine, and one of them would read back another's
       ;; program (--derive then takes its liveness from the wrong
       ;; source and drops the fills of live outputs).
       ;;[ja] 展開用プログラムは、この実行だけの一時ファイルに書く。固定名
       ;;[ja] だと同じ機械で同時に走る翻訳どうしが相手の展開結果を読む
       ;;[ja] (--derive の生存解析が別のソースを見て、出力の充填を消した)。
       (let ([tmp (new-temporary-file "scm2cpp-expand~a.scm")])
         (with-output-to-file tmp
           (lambda () 
             (s-readed-div-define-to-expand-code-str sread-ret)
             ) #:exists 'replace )
         ;; A form the expander refuses (an if with one arm, say) ends
         ;; the program there: what it had written so far is not the
         ;; source, and translating it would leave out every later
         ;; definition without a word.  So the exit status is read, and
         ;; the expander's own message is the error.
         ;;[ja] 展開器が拒む形(腕が 1 本の if など)があると、展開用プログラムは
         ;;[ja] そこで止まる。それまでの出力だけを翻訳すると後ろの定義が黙って
         ;;[ja] 消えるので、終了状態を見て、展開器の文言をそのまま誤りにする。
         (let* ([out (open-output-string)]
                [err (open-output-string)]
                [ok (parameterize ([current-output-port out]
                                   [current-error-port err])
                      (system (format "racket \"~a\"" tmp)))])
           (delete-file tmp)
           (unless ok
             (error 'scm2cpp "macro expansion failed: ~a"
                    (let ([lines (filter (lambda (l) (not (regexp-match? #rx"dconf|^ *$" l)))
                                         (string-split (get-output-string err) "\n"))])
                      (if (null? lines) "the expander stopped" (car lines)))))
           (get-output-string out))))
    ))

;;;;;;;;;debug

;(define sread-ret (s-read-file-div-define "comp-test.scm"))
;(with-output-to-file "/tmp/code-expanded.scm" (lambda () (s-readed-div-define-to-expand-code-str sread-ret))   	#:exists 'replace )
;(display (port->string (car (process    (format  "racket /tmp/code-expanded.scm")))) )




;(display (car sread-ret ))
;(newline)
;(write (cadr sread-ret ))
;(newline)
;(display (caddr sread-ret ))
;(newline)(newline)


;(with-input-from-string scmcode2 s-read-div-define)


