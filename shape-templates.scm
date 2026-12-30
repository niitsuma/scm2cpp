#lang racket/base
;; One template for the copies of a function.
;;
;; one-function-per-vector-shape (rewrite-forms.scm) copies a function
;; that is called with vectors of several element types, and each copy
;; is inferred and written on its own:
;;
;;   inline std::int64_t sum( const std::array<int,3> & v, std::int64_t n )   { std::int64_t s = 0; .. }
;;   inline double       sum_2( const std::array<double,4> & v, std::int64_t n ) { double s = 0; .. }
;;
;; When the copies are the same text but for types, and every type that
;; differs follows from the vectors handed over, they are written once:
;;
;;   template<typename V1, typename T1 = scm2cpp::wider_t<std::int64_t,scm2cpp::elem_t<V1>>>
;;   inline T1 sum( const V1 & v, std::int64_t n ) { T1 s = 0; .. }
;;
;; A length the translator wrote out as a number (the 3 of a
;; std::array<int,3> where the program reads vector-length) is written
;; scm2cpp::len_of<V1>() when every copy has its own vector's length there.
;;
;; and the calls of sum_2 become calls of sum.  Nothing is inferred
;; here: an instance of the template is, token for token, the copy that
;; was written for that element type, which is what is checked before a
;; group is merged.  A group that does not fit stays as its copies.
;;
;; This works on the finished text, after indentation: a definition is
;;   [SCM2CPP_FN ]inline <result>
;;   <name>( <parameters> )
;;   { .. }                         the closing brace alone in column 0
;; and its declaration the same without inline, ending in ");".
;;[ja] 形ごとに複製された関数の出力が型以外は同じ文面で、違う型がどれも渡されたベクタから決まるとき、
;;[ja] テンプレート 1 つにまとめる。まとめられない組は複製のまま残す。出来上がった文面を相手にする。

(require racket/string racket/list)
(provide merge-shape-copies)

;;;; ---------------- tokens ----------------

;; The text as tokens whose concatenation is the text.  A qualified name
;; with its template arguments, std::array<int,3>, is one token.
(define (tokens s)
  (define n (string-length s))
  (define (glue-end i)			; s[i] is < : the index after its >, or #f
    (let loop ([j i] [d 0])
      (cond [(>= j n) #f]
            [else
             (let ([c (string-ref s j)])
               (cond [(char=? c #\<) (loop (+ j 1) (+ d 1))]
                     [(char=? c #\>) (if (= d 1) (+ j 1) (loop (+ j 1) (- d 1)))]
                     [(memv c '(#\; #\{ #\} #\")) #f]
                     [else (loop (+ j 1) d)]))])))
  (let loop ([i 0] [acc '()])
    (cond
      [(>= i n) (reverse acc)]
      [else
       (define (take rx)
         (let ([m (regexp-match-positions rx s i)]) (and m (cdar m))))
       (define end
         (or (take #px"^\\s+")
             (take #rx"^#[^\n]*")
             (take #rx"^//[^\n]*")
             (take #rx"^\"(?:\\\\.|[^\"\\\\])*\"")
             (take #rx"^'(?:\\\\.|[^'\\\\])'")
             (let ([e (take #rx"^(?:std|scm2cpp|boost)(?:::[A-Za-z_][A-Za-z_0-9]*)+")])
               (and e (or (and (< e n) (char=? (string-ref s e) #\<) (glue-end e)) e)))
             (take #rx"^[A-Za-z_0-9.]+")
             (+ i 1)))
       (loop end (cons (substring s i end) acc))])))

(define (all-equal? xs) (or (null? xs) (andmap (lambda (x) (equal? x (car xs))) (cdr xs))))
(define (space? t) (regexp-match? #px"^\\s+$" t))
(define (squeeze t) (regexp-replace* #px"\\s+" t ""))

;; "head<inner>" -> (head . inner), or #f
(define (split-glued t)
  (let ([m (regexp-match #rx"^([A-Za-z_0-9:]+)<(.*)>$" t)])
    (and m (cons (cadr m) (caddr m)))))

;; the parts of s between commas that are in no bracket
(define (top-commas s)
  (let loop ([i 0] [start 0] [d 0] [acc '()])
    (cond
      [(>= i (string-length s)) (reverse (cons (substring s start) acc))]
      [else
       (let ([c (string-ref s i)])
         (cond [(memv c '(#\< #\( #\[)) (loop (+ i 1) start (+ d 1) acc)]
               [(memv c '(#\> #\) #\])) (loop (+ i 1) start (- d 1) acc)]
               [(and (char=? c #\,) (zero? d)) (loop (+ i 1) (+ i 1) d (cons (substring s start i) acc))]
               [else (loop (+ i 1) start d acc)]))])))

;;;; ---------------- types as text ----------------

;; the element type of a container type, spaces squeezed out; #f for another type
(define (elem-of t)
  (let ([g (split-glued t)])
    (and g
         (member (car g) '("std::array" "std::vector" "boost::array" "scm2cpp::span" "scm2cpp::cspan"))
         (let ([parts (top-commas (cdr g))])
           (and (pair? parts) (squeeze (car parts)))))))

;; the length of a std::array type as it is written, "3"; #f for another type
(define (length-of t)
  (let ([g (and t (split-glued t))])
    (and g (equal? (car g) "std::array")
         (let ([parts (top-commas (cdr g))])
           (and (= (length parts) 2)
                (let ([n (squeeze (cadr parts))]) (and (regexp-match? #rx"^[0-9]+$" n) n)))))))

;; the usual arithmetic conversion of two of the number types the emitter writes
(define ranks '("bool" "char" "int" "std::int64_t" "float" "double"))
(define (wider a b)
  (let ([ra (index-of ranks a)] [rb (index-of ranks b)])
    (and ra rb (if (>= ra rb) a b))))

;;;; ---------------- a function in the text ----------------

(struct fn (start end			; of the definition in the text
            lead result params body)	; "SCM2CPP_FN inline ", result type, parameter text, "{ .. }"
  #:transparent)

(define (find-definition text name)
  (let* ([rx (pregexp (string-append "(?m:^((?:SCM2CPP_FN )?inline )([^\n]*)\n"
                                     (regexp-quote name) "\\( ([^\n]*) \\)\n(?=\\{))"))]
         [m (regexp-match-positions rx text)])
    (and m
         (let* ([body-start (cdar m)]
                [close (regexp-match-positions #rx"\n}\n" text body-start)])
           (and close
                (let ([body (substring text body-start (+ (caar close) 2))])
                  (and (balanced? body)
                       (fn (caar m) (cdar close)
                           (substring text (car (cadr m)) (cdr (cadr m)))
                           (substring text (car (caddr m)) (cdr (caddr m)))
                           (substring text (car (cadddr m)) (cdr (cadddr m)))
                           body))))))))

;; BODY with the parameter NAME, a view of the type T in this copy, written out as
;; T(NAME) where the view itself is wanted: what copied makes a vector of, or an
;; operand of ?: .  In the template the name is the caller's own container: copied
;; makes a std::array of a std::array, and arrays of 3 and of 4 are no two operands.
;; #f where something else in BODY has the name.  The members of a struct are its own.
;;[ja] 写しの中で型 T のビューである仮引数 NAME を、ビューそのものが要る所(copied の引数と ?: の枝)では T(NAME) と
;;[ja] 書いた BODY。テンプレートでは仮引数が渡された入れ物そのものになり、copied は std::array から std::array を作り、
;;[ja] 長さの違う std::array は ?: の枝に並べられない。同じ名前の別のものが BODY にあれば #f。struct の中の名前は別扱い。
(define (views-written-out body name t)
  (define ts (list->vector (tokens body)))
  (define n (vector-length ts))
  (define (next i step) (let ([j (+ i step)]) (if (and (< -1 j n) (space? (vector-ref ts j))) (next j step) j)))
  (define (before i) (next i -1))
  (define (at i) (if (< -1 i n) (vector-ref ts i) ""))
  (define (to-bracket i step in out)	; the bracket OUT that the one, or the comma, at i is in or ends with
    (let loop ([i (+ i step)] [d 0])
      (cond [(not (< -1 i n)) #f]
            [(member (at i) in) (loop (+ i step) (+ d 1))]
            [(member (at i) out) (if (zero? d) i (loop (+ i step) (- d 1)))]
            [else (loop (+ i step) d)])))
  (define in-struct			; the tokens of the local structs
    (let ([h (make-hasheqv)])
      (for ([i n] #:when (and (equal? (at i) "struct") (not (hash-ref h i #f))))
        (let* ([open (let loop ([j i]) (if (or (>= j n) (equal? (at j) "{")) j (loop (+ j 1))))]
               [close (or (to-bracket open 1 '("{") '("}")) n)])
          (for ([j (in-range i close)]) (hash-set! h j #t))))
      h))
  (define (operand? i)			; the name, or the parenthesis, at i
    (define p (before i))
    (case (at p)
      [("?") #t]
      [(":") (not (equal? (at (before p)) ":"))]
      [("(") (or (equal? (at (before p)) "scm2cpp::copied") (operand? p))]
      [(",") (let ([open (to-bracket p -1 '(")" "]" "}") '("(" "[" "{"))]) (and open (equal? (at open) "(") (operand? open)))]
      [else #f]))
  (define (declared? i)			; a type, or its &, stands before the name
    (define p (before i))
    (or (and (equal? (at p) "&") (not (equal? (at (before p)) "&")))
        (and (regexp-match? #rx"^[A-Za-z_]" (at p)) (not (member (at p) '("return" "else"))))))
  (define names (for/list ([i n] #:when (and (equal? (at i) name) (not (hash-ref in-struct i #f)))) i))
  (define wanted (filter operand? names))
  (cond [(null? wanted) body]
        [(ormap declared? names) #f]
        [else (apply string-append (for/list ([x ts] [i (in-naturals)]) (if (memv i wanted) (format "~a(~a)" t x) x)))]))

(define (balanced? body)
  (let loop ([ts (tokens body)] [d 0])
    (cond [(null? ts) (zero? d)]
          [(equal? (car ts) "{") (loop (cdr ts) (+ d 1))]
          [(equal? (car ts) "}") (and (> d 0) (loop (cdr ts) (- d 1)))]
          [else (loop (cdr ts) d)])))

(define (declaration-rx name)
  (pregexp (string-append "(?m:^(?:SCM2CPP_FN )?[^\n]*\n" (regexp-quote name) "\\( [^\n]* \\);\n)")))

;; A parameter: (how type name); how is 'const-ref, 'ref or 'value.
(define (parse-parameter p)
  (let ([p (string-trim p)])
    (cond
      [(regexp-match #px"^const\\s+(.+?)\\s*&\\s*([A-Za-z_][A-Za-z_0-9]*)$" p)
       => (lambda (m) (list 'const-ref (squeeze (cadr m)) (caddr m)))]
      [(regexp-match #px"^(.+?)\\s*&\\s*([A-Za-z_][A-Za-z_0-9]*)$" p)
       => (lambda (m) (list 'ref (squeeze (cadr m)) (caddr m)))]
      [(regexp-match #px"^(.+?)\\s+([A-Za-z_][A-Za-z_0-9]*)$" p)
       => (lambda (m) (list 'value (squeeze (cadr m)) (caddr m)))]
      [else #f])))

;;;; ---------------- one group ----------------

;; The template for the copies, or #f.  defs: the fn of each copy, the
;; function's own first.  names: their names.  callee: a token that is a
;; copy of a merged group -> that group's name, or #f.
;; unmerged-copy?: a token that is a copy of a group not merged.
;; functions: the program's functions that no local is spelled like.
(define (template-of defs names callee unmerged-copy? functions)
  (let/ec return
    (define (fail) (return #f))
    (define k (length defs))
    (unless (all-equal? (map fn-lead defs)) (fail))
    ;; ---- parameters
    (define plists (for/list ([d defs])
                     (let ([ps (map parse-parameter (top-commas (fn-params d)))])
                       (if (andmap values ps) ps (fail)))))
    (unless (apply = (map length plists)) (fail))
    (define candidates '())		; (expression . the type it is in each copy)
    (define (add-candidate! expr types)
      (when (andmap values types)
        (unless (assoc types (map (lambda (c) (cons (cdr c) (car c))) candidates))
          (set! candidates (append candidates (list (cons expr types)))))))
    (define elems '())			; (elem_t expression . element types), one per template parameter
    (define lengths '())			; (len_of expression . the length in each copy), fixed-size vectors only
    (define (add-length! v types)
      (let ([ns (map length-of types)])
        (when (and (andmap values ns) (not (assoc ns (map (lambda (l) (cons (cdr l) (car l))) lengths))))
          (set! lengths (append lengths (list (cons (format "scm2cpp::len_of<~a>()" v) ns)))))))
    (define nv 0)
    (define ptexts
      (for/list ([i (in-range (length (car plists)))])
        (let* ([ps (map (lambda (pl) (list-ref pl i)) plists)]
               [types (map cadr ps)] [pname (caddr (car ps))])
          (unless (all-equal? (map caddr ps)) (fail))
          (cond
            [(and (all-equal? types) (all-equal? (map car ps))) #f]	; as written
            [(andmap elem-of types)
             ;; a container: one template parameter, the caller's own container by reference
             (let* ([const? (lambda (p) (or (eq? (car p) 'const-ref)
                                            (regexp-match? #rx"^scm2cpp::cspan<" (cadr p))))]
                    [view? (lambda (p) (regexp-match? #rx"^scm2cpp::c?span<" (cadr p)))])
               (unless (or (andmap const? ps) (not (ormap const? ps))) (fail))
               (for ([p ps])
                 (unless (if (view? p) (eq? (car p) 'value) (memq (car p) '(const-ref ref))) (fail)))
               (set! nv (+ nv 1))
               (let ([v (format "V~a" nv)])
                 (when (andmap (lambda (p) (regexp-match? #rx"^std::array<" (cadr p))) ps)
                   (add-candidate! v types))
                 (set! elems (append elems (list (cons (format "scm2cpp::elem_t<~a>" v) (map elem-of types)))))
                 (add-length! v types)
                 (add-length! (format "scm2cpp::elem_t<~a>" v) (map elem-of types))
                 (format "~a~a & ~a" (if (const? (car ps)) "const " "") v pname)))]
            [else (list 'later types pname (car (car ps)))]))))
    (when (zero? nv) (fail))
    ;; ---- what the other types can be written as
    (for ([e elems])
      (add-candidate! (car e) (cdr e))
      (add-candidate! (format "scm2cpp::elem_t<~a>" (car e)) (map (lambda (t) (and t (elem-of t))) (cdr e)))
      (add-candidate! (format "scm2cpp::wider_t<std::int64_t,~a>" (car e))
                      (map (lambda (t) (wider "std::int64_t" t)) (cdr e)))
      (add-candidate! (format "scm2cpp::wider_t<double,~a>" (car e))
                      (map (lambda (t) (wider "double" t)) (cdr e)))
      ;; a variable holding one element: int is held as std::int64_t
      (add-candidate! (format "scm2cpp::held_t<~a>" (car e))
                      (map (lambda (t) (if (equal? t "int") "std::int64_t" t)) (cdr e))))
    (for* ([a elems] [b elems] #:unless (eq? a b))
      (let ([w (map wider (cdr a) (cdr b))])
        (add-candidate! (format "scm2cpp::wider_t<~a,~a>" (car a) (car b)) w)
        (add-candidate! (format "scm2cpp::wider_t<std::int64_t,scm2cpp::wider_t<~a,~a>>" (car a) (car b))
                        (map (lambda (t) (and t (wider "std::int64_t" t))) w))))
    (define temps (for/list ([d (cdr defs)]) (make-hash)))	; a copy's temporary -> the first's
    (define back (for/list ([d (cdr defs)]) (make-hash)))	; and the other way
    ;; One text for the k texts, or failure.
    (define (express texts)
      (cond
        [(all-equal? texts) (car texts)]
        [else
         (let* ([tss (map tokens texts)]
                [solid (map (lambda (ts) (filter (lambda (t) (not (space? t))) ts)) tss)])
           (unless (apply = (map length solid)) (fail))
           (let loop ([first (car tss)] [cols (apply map list solid)] [acc '()])
             (cond
               [(null? first) (apply string-append (reverse acc))]
               [(space? (car first)) (loop (cdr first) cols (cons (car first) acc))]
               [else (loop (cdr first) (cdr cols) (cons (express-token (car cols)) acc))])))]))
    (define (express-token col)
      (cond
        [(callee (car col))
         => (lambda (g) (if (andmap (lambda (t) (equal? (callee t) g)) col) g (fail)))]
        [(ormap unmerged-copy? col) (if (all-equal? col) (car col) (fail))]
        [(all-equal? col) (car col)]
        ;; the numbered temporaries of a loop's next values: each copy has
        ;; its own numbers, one name for one name
        [(andmap (lambda (t) (regexp-match? #rx"^[A-Za-z_0-9]*_next[0-9]+$" t)) col)
         (for ([t (cdr col)] [h temps])
           (unless (equal? (hash-ref! h t (car col)) (car col)) (fail)))
         (for ([t (cdr col)] [h back])
           (unless (equal? (hash-ref! h (car col) t) t) (fail)))
         (car col)]
        ;; a length the translator wrote out as a number: each copy has the
        ;; length of its own vector there
        [(assoc col (map (lambda (l) (cons (cdr l) (car l))) lengths)) => cdr]
        [(assoc (map squeeze col) (map (lambda (c) (cons (cdr c) (car c))) candidates)) => cdr]
        [(andmap split-glued col)
         (let ([gs (map split-glued col)])
           (unless (all-equal? (map car gs)) (fail))
           (string-append (car (car gs)) "<" (express (map cdr gs)) ">"))]
        [else (fail)]))
    (define params
      (string-join
       (for/list ([pt ptexts] [p (top-commas (fn-params (car defs)))])
         (cond [(not pt) (string-trim p)]
               [(string? pt) pt]
               [else (let ([how (cadddr pt)])
                       (format "~a~a ~a~a" (if (eq? how 'const-ref) "const " "")
                               (express-token (cadr pt)) (if (eq? how 'value) "" "& ") (caddr pt)))]))
       ",  "))
    (define result (express (map fn-result defs)))
    ;; A call in a template is looked up again where the template is
    ;; used, in the namespaces of its arguments too: with a std::array
    ;; argument, swap(a,b) can be std::swap.  The copies took views and
    ;; had no such lookup.  So every call in the body has to be one of:
    ;; a function of the program, written ::name; a parameter (a function
    ;; handed in); a keyword, a cast or a function of numbers.
    (define param-names (map caddr (car plists)))
    (define (qualify text)
      (let* ([ts (list->vector (tokens text))] [n (vector-length ts)])
        (define (next-solid i) (let loop ([j (+ i 1)]) (cond [(>= j n) ""] [(space? (vector-ref ts j)) (loop (+ j 1))] [else (vector-ref ts j)])))
        (apply string-append
               (for/list ([t ts] [i (in-naturals)])
                 (cond
                   [(not (regexp-match? #rx"^[A-Za-z_][A-Za-z_0-9]*$" t)) t]
                   [(not (equal? (next-solid i) "(")) t]
                   [(qualified-at? ts i) t]			; a member, a qualified name, p->f
                   [(member t plain-calls) t]
                   [(member t param-names) t]
                   [(member t functions) (string-append "::" t)]
                   [else (fail)])))))
    (define bodies
      (for/fold ([bs (map fn-body defs)]) ([ps (apply map list plists)])
        (define types (map cadr ps))
        (if (and (andmap (lambda (t) (regexp-match? #rx"^scm2cpp::c?span<" t)) types) (not (all-equal? types)))
            (for/list ([b bs] [p ps]) (or (views-written-out b (caddr p) (cadr p)) (fail)))
            bs)))
    (define body (qualify (express bodies)))
    ;; The types written out more than in the parameters get a name:
    ;;   template<typename V1, typename T1 = scm2cpp::wider_t<std::int64_t,scm2cpp::elem_t<V1>>>
    ;; T1 stands in the result and the body only.  In a parameter it
    ;; would be deduced from the argument (an int for the literal 0)
    ;; and the default not used, so parameters keep the whole type.
    (for ([d defs])
      (for ([t (tokens (string-append (fn-result d) " " (fn-params d) " " (fn-body d)))])
        (when (regexp-match? #rx"^[VT][0-9]+$" t) (fail))))	; the names made here are taken
    (define exprs				; longest first: one can hold another
      (sort (filter (lambda (e) (and (not (regexp-match? #rx"^V[0-9]+$" e))
                                     (or (string-contains? result e) (string-contains? body e))))
                    (remove-duplicates (map car candidates)))
            > #:key string-length))
    (define-values (result2 body2 named)
      (for/fold ([r result] [b body] [named '()]) ([e exprs])
        (if (or (string-contains? r e) (string-contains? b e))
            (let ([t (format "T~a" (+ 1 (length named)))])
              (values (string-replace r e t) (string-replace b e t) (append named (list (cons t e)))))
            (values r b named))))
    (define vs (for/list ([i (in-range 1 (+ nv 1))]) (format "typename V~a" i)))
    (define (head defaults?)
      (format "template<~a>\n"
              (string-join (append vs (for/list ([n named])
                                        (if defaults? (format "typename ~a = ~a" (car n) (cdr n)) (format "typename ~a" (car n)))))
                           ", ")))
    (define lead (fn-lead (car defs)))
    (define (definition defaults?)
      (string-append (head defaults?) lead result2 "\n" (car names) "( " params " )\n" body2 "\n"))
    ;; the declaration, the definition after a declaration, the definition alone
    (list (string-append (head #t) (string-replace lead "inline " "") result2 "\n" (car names) "( " params " );\n")
          (definition #f)
          (definition #t))))

;; Is the name at i of the token vector a member (x.f, p->f) or qualified (a::f)?
(define (qualified-at? ts i)
  (let* ([j (let loop ([j (- i 1)]) (if (and (>= j 0) (space? (vector-ref ts j))) (loop (- j 1)) j))]
         [p (if (>= j 0) (vector-ref ts j) "")])
    (or (member p '("." ":"))
        (and (equal? p ">") (> j 0) (equal? (vector-ref ts (- j 1)) "-")))))

;; what may be called in a template body as it is: keywords, casts, and
;; the functions of numbers (no argument of theirs is a container)
(define plain-calls
  '("if" "for" "while" "switch" "return" "sizeof" "decltype" "operator"
    "double" "int" "bool" "char" "float"
    "sqrt" "exp" "log" "sin" "cos" "tan" "asin" "acos" "atan" "atan2" "pow" "fabs" "abs"
    "floor" "ceil" "round" "trunc" "fmod"))

;;;; ---------------- the texts ----------------

;; groups: ((name copy ...) ...) as the names are written in C++;
;; functions: the program's functions that no local is spelled like.
;; Returns the header and the source with every group that fits merged,
;; and the names of the groups merged.  A call of a merged function is
;; written ::name wherever it stands.
(define (merge-shape-copies header source groups functions)
  (define (find-all text g) (map (lambda (n) (find-definition text n)) g))
  (define present (filter (lambda (g) (and (> (length g) 1) (andmap values (find-all header g)))) groups))
  ;; the groups that fit, given that the others in the set are merged too
  (define merged
    (let loop ([set present])
      (define (callee t) (for/first ([g set] #:when (member t g)) (car g)))
      (define (unmerged-copy? t) (and (not (callee t)) (for/or ([g groups]) (and (member t g) #t))))
      (define keep
        (filter (lambda (g) (template-of (find-all header g) g callee unmerged-copy? functions)) set))
      (if (= (length keep) (length set)) set (loop keep))))
  (define (callee t) (for/first ([g merged] #:when (member t g)) (car g)))
  (define (unmerged-copy? t) (and (not (callee t)) (for/or ([g groups]) (and (member t g) #t))))
  (define (rename text)
    (let* ([ts (list->vector (tokens text))] [n (vector-length ts)])
      (define (next-solid i) (let loop ([j (+ i 1)]) (cond [(>= j n) ""] [(space? (vector-ref ts j)) (loop (+ j 1))] [else (vector-ref ts j)])))
      (apply string-append
             (for/list ([t ts] [i (in-naturals)])
               (let ([g (callee t)] [prev (if (> i 0) (vector-ref ts (- i 1)) "\n")])
                 (cond
                   [(not g) t]
                   [(not (equal? t g)) (if (qualified-at? ts i) g (string-append "::" g))] ; a copy's name: no local has it
                   [(not (equal? (next-solid i) "(")) t]
                   [(qualified-at? ts i) t]				; already qualified, or a member
                   [(regexp-match? #rx"\n$" prev) t]			; the definition and the declaration
                   [else (string-append "::" g)]))))))
  (define header2
    (for/fold ([text header]) ([g merged])
      (let* ([tpl (template-of (find-all text g) g callee unmerged-copy? functions)]
             ;; definitions: the first becomes the template, the others go
             [text (for/fold ([text text]) ([n (reverse g)])
                     (let ([d (find-definition text n)])
                       (string-append (substring text 0 (fn-start d))
                                      (if (equal? n (car g))
                                          ;; default template arguments are written once
                                          (if (regexp-match? (declaration-rx n) text) (cadr tpl) (caddr tpl))
                                          "")
                                      ;; the blank lines after a copy go with it
                                      (let ([rest (substring text (fn-end d))])
                                        (if (equal? n (car g)) rest (regexp-replace #rx"^\n+" rest ""))))))]
             ;; declarations the same
             [text (for/fold ([text text]) ([n (reverse g)])
                     (let ([m (regexp-match-positions (declaration-rx n) text)])
                       (if m
                           (string-append (substring text 0 (caar m))
                                          (if (equal? n (car g)) (car tpl) "")
                                          (substring text (cdar m)))
                           text)))])
        text)))
  (values (rename header2) (rename source) (map car merged)))

(module+ test
  (require rackunit)
  (check-equal? (tokens "std::array<int,3> & v = a<b;")
                '("std::array<int,3>" " " "&" " " "v" " " "=" " " "a" "<" "b" ";"))
  (check-equal? (elem-of "std::array<std::array<int,2>,3>") "std::array<int,2>")
  (check-equal? (elem-of "scm2cpp::cspan<double>") "double")
  (check-equal? (wider "std::int64_t" "int") "std::int64_t")
  (define h (string-append
             "SCM2CPP_FN std::int64_t\nsum( const std::array<int,3> & v,  std::int64_t  n );\n"
             "SCM2CPP_FN double\nsum_2( const std::array<double,4> & v,  std::int64_t  n );\n"
             "\n"
             "SCM2CPP_FN inline std::int64_t\nsum( const std::array<int,3> & v,  std::int64_t  n )\n"
             "{   std::int64_t s = 0;\n    return (s+v[0]) ;\n}\n"
             "\n"
             "SCM2CPP_FN inline double\nsum_2( const std::array<double,4> & v,  std::int64_t  n )\n"
             "{   double s = 0;\n    return (s+v[0]) ;\n}\n"))
  (define-values (h2 c2 done) (merge-shape-copies h "x = sum_2(b,4);\n" '(("sum" "sum_2")) '("sum" "sum_2")))
  (check-equal? done '("sum"))
  (check-equal? c2 "x = ::sum(b,4);\n")
  (check-equal?
   h2
   (string-append
    "template<typename V1, typename T1 = scm2cpp::wider_t<std::int64_t,scm2cpp::elem_t<V1>>>\nSCM2CPP_FN T1\nsum( const V1 & v,  std::int64_t  n );\n"
    "\n"
    "template<typename V1, typename T1>\nSCM2CPP_FN inline T1\nsum( const V1 & v,  std::int64_t  n )\n"
    "{   T1 s = 0;\n    return (s+v[0]) ;\n}\n"
    "\n"))
  ;; a length written out: 3 in the copy for three elements, 4 in the other
  (define hl (string-replace (string-replace h "return (s+v[0]) ;\n}\n\nSCM2CPP_FN inline double" "return (s+v[3-1]) ;\n}\n\nSCM2CPP_FN inline double")
                             "{   double s = 0;\n    return (s+v[0]) ;" "{   double s = 0;\n    return (s+v[4-1]) ;"))
  (define-values (hl2 cl2 donel) (merge-shape-copies hl "" '(("sum" "sum_2")) '("sum" "sum_2")))
  (check-equal? donel '("sum"))
  (check-true (regexp-match? #rx"return \\(s\\+v\\[scm2cpp::len_of<V1>\\(\\)-1\\]\\) ;" hl2))
  (check-equal? (length-of "std::array<std::array<int,2>,3>") "3")
  (check-equal? (length-of "std::vector<int>") #f)
  ;; a difference that is no type: the copies stay
  (define h3 (string-replace h "return (s+v[0]) ;\n}\n\nSCM2CPP_FN inline double" "return (s+v[1]) ;\n}\n\nSCM2CPP_FN inline double"))
  (define-values (h4 c4 done4) (merge-shape-copies h3 "" '(("sum" "sum_2")) '("sum" "sum_2")))
  (check-equal? done4 '())
  (check-equal? h4 h3)
  ;; a call in the body that is no function of the program: the copies stay
  (define h5 (string-replace h "return (s+v[0]) ;" "return (s+front(v)) ;"))
  (define-values (h6 c6 done6) (merge-shape-copies h5 "" '(("sum" "sum_2")) '("sum" "sum_2")))
  (check-equal? done6 '())
  ;; and one that is: written ::name
  (define-values (h7 c7 done7) (merge-shape-copies h5 "" '(("sum" "sum_2")) '("sum" "sum_2" "front")))
  (check-equal? done7 '("sum"))
  (check-equal? (and (qualified-at? (vector "a" ">" "f") 2) #t) #f)
  (check-equal? (and (qualified-at? (vector "p" "-" ">" "f") 3) #t) #t)
  (check-true (regexp-match? #rx"return \\(s\\+::front\\(v\\)\\) ;" h7))
  ;; one copy, that all the copies of another function call: ::name once
  (define h8 (string-append h "\nSCM2CPP_FN inline double\nall( const std::array<int,3> & v,  std::int64_t  n )\n{   return sum_2(w,n) ;\n}\n"
                            "\nSCM2CPP_FN inline double\nall_2( const std::array<double,4> & v,  std::int64_t  n )\n{   return sum_2(w,n) ;\n}\n"))
  (define-values (h9 c9 done9) (merge-shape-copies h8 "" '(("sum" "sum_2") ("all" "all_2")) '("sum" "sum_2" "all" "all_2")))
  (check-equal? done9 '("sum" "all"))
  (check-true (regexp-match? #rx"return ::sum\\(w,n\\) ;" h9))
  ;; a parameter that is a view in each copy: written out where copied takes it, and between ? and :
  (check-equal? (views-written-out "{ w = scm2cpp::copied(a);\n  u = q ? a : ([&]{ k = 1; }(), a);  return f(a[0],a,(a).size()) ; }" "a" "scm2cpp::cspan<int>")
                (string-append "{ w = scm2cpp::copied(scm2cpp::cspan<int>(a));\n  u = q ? scm2cpp::cspan<int>(a) :"
                               " ([&]{ k = 1; }(), scm2cpp::cspan<int>(a));  return f(a[0],a,(a).size()) ; }"))
  (let ([members "{ struct l { view a; l( view a ):a(a) {}  int g() { return q ? a : b; } }  ; return l(a)(b) ; }"])
    (check-equal? (views-written-out members "a" "V") members))
  (check-equal? (views-written-out "{ w = scm2cpp::copied(a); { double a = 2; } }" "a" "V") #f)
  (define (copying t r name)
    (format "inline ~a\n~a( scm2cpp::cspan<~a> v,  std::int64_t  n )\n{   std::vector<~a> w = scm2cpp::copied(v);\n    return w[n] ;\n}\n" r name t t))
  (define-values (h10 c10 done10)
    (merge-shape-copies (string-append (copying "int" "std::int64_t" "at") "\n" (copying "double" "double" "at_2")) "" '(("at" "at_2")) '("at" "at_2")))
  (check-equal? done10 '("at"))
  (check-true (regexp-match? #rx"at\\( const V1 & v, .*{   std::vector<T2> w = scm2cpp::copied\\(scm2cpp::cspan<T2>\\(v\\)\\);" h10)))
