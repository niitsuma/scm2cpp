#lang racket

;;; This file is derived from scm2c.scm of Schlep by Aubrey Jaffer.
;;; Original: http://people.csail.mit.edu/jaffer/Schlep/scm2c
;;;
;;; Copyright (C) 1991-2006 Aubrey Jaffer and Radey Shouman
;;; Copyright (C) 2008, 2009 Aubrey Jaffer
;
;Permission to copy this software, to modify it, to redistribute it,
;to distribute modified versions, and to use it for any purpose is
;granted, subject to the following restrictions and understandings.
;
;1.  Any copy made of this software must include this copyright notice
;in full.
;
;2.  I have made no warranty or representation that the operation of
;this software will be error-free, and I am under no obligation to
;provide any services, by way of maintenance, update, or otherwise.
;
;3.  In conjunction with products arising from the use of this
;material, there shall be no use of my name in any advertising,
;promotional, or sales literature without prior written consent in
;each case.
;
;;; Modifications for C++ output and for Racket:
;;; Copyright (C) 2011-2026 Hirotaka Niitsuma

(provide 
 assoc-if
 VAL  
 ;LONG  
;PTR ARRAY RETURN NONE COMMA SEMI SUBSCRIPT 
 declarations
 set!declarations
 declare-names
 declare-name!
 ;declarations-report!
 schlep-name-str 
 schlep-name
 schlep-symbol-str
 schlep-symbol
 library-function-names
 c-global-name?
 vartype
 proctype

 alpha2declaratype
 alpha-free->type-full-env
)



(require srfi/1)
(require srfi/13) ;string-index

(require "schlep-base.scm")

;(require "type-infer-match.scm")

(include "slib-plt.scm")


(define translator 'scm2c)

(define VAL 'VAL)

;; ;(define LONG 'LONG)
;; (define PTR 'PTR)
;; (define ARRAY 'ARRAY)

;; ;; These are the possible values of @var{termin} arguments to
;; ;; @code{schlep-exp}.
;; (define RETURN "return")
;; (define NONE "")
;; (define COMMA ",")
;; (define SEMI ";")
;; (define SUBSCRIPT "]")

(define declarations '())


;; ;;cl aconsrui
;; (define (alist-cons-update k v l)
;;   (if  (assoc k l)
;;       (if (equal? k (car  (car l)))
;;          (cons (cons k v)  (cdr l))
;;          (cons (car l)
;;               (alist-cons-update k v  (cdr l)))
;;      )
;;       (alist-cons  k v  l) 
;;       ))

;; ;;;;;usage 
;; ;; (alist-cons-update 'a 10 '( ( b . 1) ( c  . 2)))   ;=> ((a . 10) (b . 1) (c . 2))
;; ;; (alist-cons-update 'b 10 '( ( b . 1) ( c  . 2)))  ;=> ((b . 10) (c . 2)) 
;; ;; (alist-cons-update 'b 10 '( ( b . 1)  (b .  8) ( c  . 2))) ;=> ((b . 10) (b . 8) (c . 2))
;; ;; (alist-cons-update 'c 10 '( ( b . 1)  (b .  8) ( c  . 2)))  ;=> ((b . 1) (b . 8) (c . 10))


;;@noindent
;;These procedures can be mixed with code to be translated.

;;@body @1 must be a list of lists (declarations).  Glob
;;declarations may have local scope.  Glob declarations at
;;top level persist from one file to the next.
(define (declare-names globs)
  (for-each (lambda (glob)
	      (or (and (pair? glob)
		       (= 2 (length glob)))
		  (report "bad syntax" glob))
	      (declare-name! (car glob) (cadr glob)))
	    globs))


;;@noindent
;;The Scheme files in the table at@*
;;@url{http://people.csail.mit.edu/jaffer/CNS/benchmarks.html#PRNG}@*
;;have examples of the use of @code{declare-names}.

(define (declare-name! glob ctype) 
  ;;;;glob -> "*-ct"  ctype -> long  
  
  ;;;debug
  ;(display "declare-name!") 
  ;(display (list "declare-name!" glob ctype))  
  ;(display declarations)  
  
  (when (symbol? glob) (set! glob (symbol->string glob)))
  (let (	      ; CADDR is count per file, CADDDR is cumulative.
	(entry (list (filename:match?? glob) glob ctype 0 0)))
    (let loop ((typs declarations))
      (cond ((null? typs)
	     (set! declarations (append declarations (list (list entry)))))
	    (else
             ;;;racket neeed mod : car -> mcar cdr->mcdr cons->mcons
             
	     ;(set-cdr! typs (mcons (mcar typs) (mcdr typs)))
	     ;(set-car! typs (list entry))
             
             (set! declarations (cons (list entry) (cons (car typs) (cdr typs) )))
             
             )))))

;;@node Target Language, Schlpe API, Delcarations, Top
;;@chapter Target Language

;;@
;;To work with the conditional prototypes, an include file loaded
;;before the Schlepped .h files should contain:
;;@w{@code{#include "@url{schleprt.h}"}}
;;
;;@w{@code{#include "@url{schleprt.h}"}} or its content may also be
;;needed if your code uses @code{min}, @code{max}, non-stack
;;allocations, or the diagnostic output routines @code{dprintf},
;;@code{wdprintf}, or @code{edprintf}.  If you use the diagnostic
;;output routines, you must also define diagout.  The file
;;"@url{schleprt.c}" does this; its entire content is:
;;
;;@example
;; #include <stdio.h>
;; FILE *diagout;
;;@end example

;; @body Returns a string describing the current input-file and
;; line-number, if that information is known.  @0 would only be useful
;; as a read-macro in the file being translated:
;;
;; @example
;; #.(where)
;; @end example
;; (define (where)
;;   (string-append (or (port-filename *schlep-input*)
;; 		     *schlep-input-name*)
;; 		 ":"
;; 		 (cond ((port-line *schlep-input*) => number->string)
;; 		       (else "??"))
;; 		 ": "))

;;These variables control file translation.  They have no effect from
;;the file being translated, unless they are defined using
;;read-macros: @code{#.(define number-lines? #t)}.

;;@body
;;Define @0 to #t for C code to be prefixed with commmented line
;;numbers.  The default value is #f.
;;(defvar number-lines? #f)
;;mod plt-scheme
;(define number-lines? #f)


;; ;;@body Prints an association-list (suitable passing to
;; ;;@code{declare-name!}) along with the counts of references to each
;; ;;name pattern type declared.
;; (define (declarations-report! cumulative? port)
;;   (define cum-uses cadddr)
;;   (define set-cum-uses! (lambda (arg n) (set-car! (cdddr arg) n)))
;;   (define file-uses caddr)
;;   (define set-file-uses! (lambda (arg n) (set-car! (cddr arg) n)))
;;   (cond ((string? port)
;; 	 (call-with-output-file port
;; 	   (lambda (port)
;; 	     (declarations-report! cumulative? port))))
;; 	(cumulative?
;; 	 (fprintf port ";; ~a.typ\n" translator)
;; 	 (display "(" port)
;; 	 (for-each (lambda (arg)
;; 		     (set! arg (cdr arg))
;; 		     (let ((uses (+ (cum-uses arg)
;; 				    (file-uses arg))))
;; 		       (cond ((positive? uses)
;; 			      (fprintf port "\n (%#-6a %#-20a)"
;; 				       (car arg) (cadr arg))
;; 			      (set-cum-uses! arg 0)
;; 			      (set-file-uses! arg 0)
;; 			      (fprintf port " ;; %d uses" uses)))))
;; 		   (reverse (apply append declarations)))
;; 	 (display "\n )\n" port))
;; 	(else
;; 	 (fprintf port
;;                   ;"#+%s\n" 
;;                   "#+~s\n" 
;;                   translator)
;; 	 (display "(declare-names" port)
;; 	 (for-each (lambda (arg)
;; 		     (set! arg (cdr arg))
;; 		     (let ((uses (file-uses arg)))
;; 		       (cond ((positive? uses)
;; 			      (fprintf port "\n (%#-6a %#-20a)"
;; 				       (car arg) (cadr arg))
;; 			      (set-file-uses! arg 0)
;; 			      (set-cum-uses! arg (+ (cum-uses arg) uses))
;; 			      (fprintf port " ;; %d uses" uses)))))
;; 		   (reverse (apply append declarations)))
;; 	 (display "\n )\n" port))))

;;;--------other part from scm2c.scm--

;; Removes or translates characters from @1 and displays to @2
(define (schlep-name-str name)
  (call-with-output-string (lambda (port) (schlep-name name port) ))
)


(define (schlep-name name port)
  (define visible? #f)
  (define last-c #f)
  (for-each
   (lambda (c)
     (let ((tc (cond ((char-alphabetic? c) c)
		     ((char-numeric? c) c)
		     ((char=? c #\%) "_Percent")
		     ((char=? c #\@) "_At")
		     ((char=? c #\=) "_equal")
		     ((char=? c #\<) "_less")
		     ((char=? c #\>)
		      (cond ((eqv? #\- last-c) "to_")
			    (else "_more")))
		     ((char=? c #\:) #\_)
		     ((char=? c #\-) #\_)
		     ((char=? c #\_) #\_)
		     ((char=? c #\?) "_P")
		     ((char=? c #\.) "_")
		     ;; spelled, not dropped: v+ and v- would both become v
		     ((char=? c #\+) "_plus")
		     ((char=? c #\*) "_star")
		     ((char=? c #\/) "_slash")
		     (else #f))))
       (cond (tc (set! visible? #t) (display tc port)))
       (set! last-c c)))
   (string->list name))
  (when (not visible?) (report "C-invisible symbol?" name)))

(define (schlep-symbol-str name)
  (call-with-output-string (lambda (port) (schlep-symbol name port) ))
)


(define (schlep-symbol name port)
  (case name
;;;     ((string=?) (display "string_equal_P" port))
;;;     ((string>?) (display "string_more_P" port))
;;;     ((string>=?) (display "string_more_equal_P" port))
;;;     ((string<?) (display "string_less_P" port))
    (else
     (let ([s (schlep-name-str (symbol->string name))])
       ;; a Scheme name that spells a C++ keyword (case, new, class, int
       ;; ..) gets a suffix no translated name ends with otherwise
       (display (if (or (member s cxx-keywords) (member s c-library-names)
                        (member s header-namespace-names) (cuda-header-type? s))
                    (string-append s "_scm") s)
                port)))))

;; Namespaces the headers of the generated code declare at global scope,
;; where a program's function of the same name would be a second kind of
;; entity: omp.h has namespace omp (its allocators) and ompx from GCC 16
;; on, and scm2cpp.hpp includes it when compiled with OpenMP -- a
;; function omp (orthogonal matching pursuit) stopped compiling there.
(define header-namespace-names
  '("omp" "ompx"))

;; Types that CUDA's headers declare at global scope (cuda_fp16.h,
;; vector_types.h): a program's function half did not compile under --cuda,
;; nor under --cublas.
(define (cuda-header-type? s)
  (and (or (equal? (getenv "SCM2CPP_PARALLEL") "cuda") (equal? (getenv "SCM2CPP_BLAS") "cublas"))
       (regexp-match? #px"^(half2?|dim3|(u?(char|short|int|long|longlong)|float|double)[1-4])$" s)))

;; Global functions of the C library that the generated code sees through
;; the standard headers and that no Scheme builtin of the subset emits:
;; a program's own rand would otherwise redeclare ::rand, which only
;; compiled while both happened to return int.  And macros of theirs.
(define c-library-names
  '("rand" "srand" "time" "clock" "malloc" "calloc" "realloc" "free"
    "printf" "puts" "putchar" "getchar"
    "assert" "errno" "offsetof" "EOF" "NULL" "NAN" "INFINITY" "HUGE_VAL" "BUFSIZ" "RAND_MAX" "EDOM" "ERANGE" "EXIT_SUCCESS" "EXIT_FAILURE"
    "M_PI" "M_PI_2" "M_PI_4" "M_1_PI" "M_2_PI" "M_2_SQRTPI" "M_SQRT2" "M_SQRT1_2" "M_E" "M_LN2" "M_LN10" "M_LOG2E" "M_LOG10E"
    "CHAR_BIT" "INT_MAX" "INT_MIN" "LONG_MAX" "LONG_MIN" "FLT_MAX" "FLT_MIN" "FLT_EPSILON" "DBL_MAX" "DBL_MIN" "DBL_EPSILON"))

;; What the headers of the generated code have at global scope: the functions of
;; the C library, a few types and namespaces.  A name of the program's top level
;; that is one of these goes by NAME_scm (own-functions-apart, rewrite-cxx.scm):
;; a variable (define gamma 0.5) and a function (define (std v) ..) do not
;; compile, and (close 3) was the library's close, which takes an int.  Inside a
;; function the program's name hides the library's.  (Left out: the functions for
;; wide characters, and most of what Linux adds.)
;;[ja] 生成コードのヘッダが大域に持つ名前(C ライブラリの関数、型、名前空間)。トップレベルの変数や関数が同じ名前だと、
;;[ja] コンパイルできないか、黙ってライブラリの関数が呼ばれるので、NAME_scm と書く。関数の中の名前は、そのままでよい。
(define c-global-names
  (string-split "
    abi abort abs access acct acos acosh acospi alarm aligned_alloc alloca asctime asin asinh asinpi
    at_quick_exit atan atan2 atan2pi atanh atanpi atexit atof atoi atol basename bcmp bcopy boost brk
    bsearch bzero canonicalize cbrt ceil chdir chown chroot clearenv clearerr clone close close_range
    compoundn copysign cos cosh cospi crypt ctime daemon daylight difftime div drand48 drem dup dup2 dup3
    environ erf erfc errno execl execle execlp execv execve execvp execvpe exit exp exp10 exp10m1 exp2
    exp2m1 expm1 fabs fadd fchdir fchown fclose fcloseall fdatasync fdim fdiv fdopen feof ferror fflush ffs
    fgetc fgetpos fgets fileno finite flockfile floor fma fmax fmaximum fmaxmag fmin fminimum fminmag fmod
    fmul fopen force fork fprintf fputc fputs fread freopen frexp fscanf fseek fseeko fsetpos fsqrt fsub
    fsync ftell ftello ftruncate ftrylockfile funlockfile fwrite gamma gcvt getc getcpu getcwd getenv getgid
    getgroups gethostid gethostname getline getloadavg getlogin getopt getpagesize getpass getpgid getpgrp
    getpid getppid getsid gettid getuid getw getwd gmtime group_member hypot ilogb index initstate isalnum
    isalpha isascii isatty isblank iscanonical iscntrl isctype isdigit iseqsig isgraph islower isprint
    ispunct issignaling isspace isupper isxdigit iszero j0 j1 jn labs lchown ldexp ldiv lgamma link llabs
    lldiv llogb llrint llround localeconv localtime lockf log log10 log10p1 log1p log2 log2p1 logb logp1
    lrint lround lseek make_promise mblen mbstowcs mbtowc memccpy memchr memcmp memcpy memmem memmove
    mempcpy memrchr memset mktemp mktime modf nan nanosleep nearbyint nextafter nextdown nexttoward nextup
    nice on_exit optarg opterr optind optopt pause pclose perror pipe pipe2 popen pow pow10 pown powr pread
    profil promise putc putenv putw pwrite qsort quick_exit random rawmemchr read readlink realpath
    remainder remove remquo rename revoke rewind rindex rint rmdir rootn round roundeven rsqrt sbrk scalb
    scalbln scalbn scanf sched_yield scm2cpp select setbuf setgid setlogin setns setpgid setpgrp setsid
    setstate setuid setvbuf signgam significand sin sincos sinh sinpi sleep snprintf sprintf sqrt srandom
    sscanf std stderr stdin stdout stpcpy stpncpy strcasecmp strcasestr strcat strchr strchrnul strcmp
    strcoll strcpy strcspn strdup strerror strftime strlcpy strlen strncasecmp strncat strncmp strncpy
    strndup strnlen strpbrk strptime strrchr strsep strsignal strspn strstr strtod strtof strtok strtol
    strverscmp strxfrm swab symlink sync syscall system tan tanh tanpi tempnam tgamma timegm timelocal
    timer_create timer_delete timezone tmpfile tmpnam toascii tolower toupper trunc truncate ttyname tzname
    tzset uabs ualarm uint ulabs ullabs ulong ungetc unlink unsetenv unshare ushort usleep valloc vfork
    wider_number write y0 y1 yn"))
;; ... those for floats, cosf, and long doubles, logl, and under --cuda the functions of CUDA's headers
(define (c-global-name? s)
  (or (member s c-global-names)
      (match (regexp-match #px"^(.+)[fl]$" s) [(list _ base) (member base c-global-names)] [_ #f])
      (and (equal? (getenv "SCM2CPP_PARALLEL") "cuda") (regexp-match? cuda-header-functions s))))
(define cuda-header-functions
  #px"^(all|any|ballot|clock64|d(add|mul|sub)|erfc?inv|erfcx|fdivide|h2?(ceil|cos|floor|log(2|10)?|exp(2|10)?|rcp|rint|rsqrt|sin|sqrt|tanh|trunc)|(ll|u|ull)?(max|min)|r?norm([34]d)?|normcdf(inv)?|rcbrt|rhypot|sincospi)$")

;; Functions of std, Boost and scm2cpp.hpp that take a vector, a list, a string or
;; a function: C++ looks for the function of a call in the namespaces of its
;; arguments as well, so (insert t 0 k), t a list, was boost::fusion::insert, and
;; (end v) an iterator.  A program's function under one of these names is called
;; by ::name there (callee-name, scm2cpp-match.scm).  From clang's list of what
;; scm2cpp.hpp and the headers of the generated code declare, and scm2cpp-cublas.hpp.
;;[ja] std、Boost、scm2cpp.hpp にある、ベクタ・リスト・文字列・関数を受け取る関数の名前。C++ は、引数の型の名前空間も
;;[ja] 探すので、プログラムの関数がこの名前だと、そちらが呼ばれることがある。そういう呼び出しは ::name と書く。
(define library-function-names
  '("accumulate" "addressof" "adjacent_difference" "adjacent_find" "advance" "advance_c" "align"
    "all" "all_of" "any" "any_of" "append" "apply" "as_const" "as_list" "as_vector" "at" "at_c"
    "at_key" "back" "back_inserter" "begin" "binary_search" "bind" "box_made" "car" "car_pointer"
    "cbegin" "cdr" "cend" "clamp" "clear" "combine" "cons" "convert" "copied" "copy"
    "copy_backward" "copy_if" "copy_n" "count" "count_if" "crbegin" "cref" "crend" "data"
    "declval" "deref" "deref_data" "destroy" "destroy_at" "destroy_n" "distance" "download"
    "dynamic_wind" "each_element" "emplace" "emplace_back" "empty" "end" "equal" "equal_elements"
    "equal_entries" "equal_lists" "equal_range" "equal_to" "erase" "erase_key" "error"
    "error_irritants" "exchange" "exclusive_scan" "fill" "fill_n" "filled_array" "filter"
    "filter_if" "find" "find_end" "find_first_of" "find_if" "find_if_not" "flatten" "fold"
    "for_each" "for_each_n" "forward" "forward_as_tuple" "front" "front_inserter" "generate"
    "generate_n" "get" "get_c_array" "get_number" "get_optional_value_or" "getline" "greater"
    "greater_equal" "has_key" "hash_combine" "hash_range" "hash_value" "held_as" "in" "includes"
    "inclusive_scan" "inner_product" "inplace_merge" "insert" "insert_range" "inserter" "invoke"
    "iota" "is_eq" "is_equal" "is_eqv" "is_heap" "is_heap_until" "is_list" "is_null" "is_pair"
    "is_partitioned" "is_permutation" "is_sorted" "is_sorted_until" "iter_fold" "iter_swap" "join"
    "keep" "launder" "len_of" "less" "less_equal" "lexicographical_compare" "list_as"
    "list_for_each" "list_map" "list_ref" "list_ref_pointer" "list_tail" "lower_bound" "lv"
    "make_array" "make_box" "make_cons" "make_from_tuple" "make_heap" "make_integral_image2"
    "make_list" "make_move_iterator" "make_optional" "make_pair" "make_reverse_iterator"
    "make_segmented_iterator" "make_shared" "make_single_view" "make_stream" "make_string"
    "make_tuple" "make_uniform_list" "make_uniform_vector" "make_unique" "max" "max2" "max_element"
    "mem_fn" "memo_get" "merge" "min" "min2" "min_element" "minmax" "minmax_element" "mismatch"
    "move" "move_backward" "move_if_noexcept" "next" "next_permutation" "node_made" "none"
    "none_of" "not1" "not2" "not_equal_to" "not_fn" "nth_element" "number_to_string" "one_thing"
    "optional_attach" "out"
    "pair" "partial_sort" "partial_sort_copy" "partial_sum" "partition" "partition_copy"
    "partition_point" "pop_back" "pop_front" "pop_heap" "prev_permutation" "prior" "push_back"
    "push_front" "push_heap" "random_shuffle" "rbegin" "reduce" "ref" "remove" "remove_copy"
    "remove_copy_if" "remove_if" "rend" "replace" "replace_copy" "replace_copy_if" "replace_if"
    "resize_to" "reverse" "reverse_copy" "reverse_fold" "reverse_iter_fold" "rotate" "rotate_copy"
    "same_number" "sample" "search" "search_n" "segmented_fold_until" "segments" "set_box" "set_car" "set_cdr"
    "set_difference" "set_intersection" "set_symmetric_difference" "set_union" "shared_ptr"
    "shift" "shuffle" "size" "sort" "sort_heap" "stable_partition" "stable_sort" "stod" "stof"
    "stoi" "stol" "stold" "stoll" "stoul" "stoull" "string_append" "string_copy" "string_downcase"
    "string_eq" "string_gt" "string_length" "string_lt" "string_ref" "string_to_number"
    "string_to_symbol" "string_upcase" "substring" "swap" "swap_ranges" "sym_intern" "sym_name"
    "symbol_to_string" "tie" "to_array" "to_device" "to_string" "to_wstring" "transform"
    "transform_exclusive_scan" "transform_inclusive_scan" "transform_reduce" "tuple_cat" "unbox"
    "unique" "unique_copy" "unique_ptr" "upload" "upper_bound" "vector_fill" "vector_for_each"
    "vector_map" "writable" "zip"))

;; C++20's keywords and alternative tokens
(define cxx-keywords
  '("alignas" "alignof" "and" "and_eq" "asm" "auto" "bitand" "bitor" "bool" "break"
    "case" "catch" "char" "char8_t" "char16_t" "char32_t" "class" "compl" "concept"
    "const" "consteval" "constexpr" "constinit" "const_cast" "continue" "co_await"
    "co_return" "co_yield" "decltype" "default" "delete" "do" "double" "dynamic_cast"
    "else" "enum" "explicit" "export" "extern" "false" "float" "for" "friend" "goto"
    "if" "inline" "int" "long" "mutable" "namespace" "new" "noexcept" "not" "not_eq"
    "nullptr" "operator" "or" "or_eq" "private" "protected" "public" "register"
    "reinterpret_cast" "requires" "return" "short" "signed" "sizeof" "static"
    "static_assert" "static_cast" "struct" "switch" "template" "this" "thread_local"
    "throw" "true" "try" "typedef" "typeid" "typename" "union" "unsigned" "using"
    "virtual" "void" "volatile" "wchar_t" "while" "xor" "xor_eq"))

(define (assoc-if str alst)
  (cond ((null? alst) #f)
	(((caar alst) str) (car alst))
	(else (assoc-if str (cdr alst)))))

;;; VARTYPE gives a guess for the type of var
;;; result is symbol: INT ARRAY and so on
(define (vartype var)
  (define (suffix->ctype str len)
    (let loop ((typs declarations))
      (and (pair? typs)
	   (let* ((match (assoc-if (substring str 0 len) (car typs))))
	     (cond (match

                       ;;;; replace set-car!                       
                    ;(set! match (cdr match))
		    ;(set-car! (cddr match) (+ 1 (caddr match)))
                      (let ((match-tmp  (cdr match)))                        
                        (set! match 
                             (cons (+ 1 (caddr match-tmp))                         
                                  (cdr match-tmp) )))
                     
		    match)
		   (else
		    (loop (cdr typs))))))))

  (let* ((str (symbol->string var))
	 (len (string-length str)))
    (do ((i len (+ -1 i)))
	((not (char-numeric? (string-ref str (+ -1 i)))) (set! len i)))
    (cond ((eqv? 0 (substring? "T_" str))
	   (set! str (substring str 2 len))
	   (set! len (+ -2 len))))
    (let ((v (suffix->ctype str len)))
      (cond 
       ;; [(and (not v) (char=? #\? (string-ref str (+ -1 len)))) 
       ;; 	     BOOL
       ;; 	     ]
       ((not v) 
	     ;'INT ;other type is int
	     'VAL ;other type is int
	     ) 
       ((and (memq (cadr v) '(ARRAY PTR)) (>= len 4))
	(let ((c (string-ref str (- len 4))))
	  (list (cadr v)
		(vartype (string->symbol
			  (substring str 0
				     (if (memv c '(#\- #\: #\_))
					 (- len 4)
					 (- len 3))))))))
       ((and (eq? (cadr v) 'word)
	     (>= len 5)
	     (string-ci=? "dword" (substring str (+ -5 len) len)))
	'dword)
       ((cadr v) (cadr v))
       ;(else INT) ;other type is int
       [else 'VAL]
))))

;; ;;; PROCTYPE - gives a guess for the type of proc
;; (define (proctype proc)
;;   (let ((str (symbol->string proc)))
;;     (case (string-ref str (- (string-length str) 1))
;;       ((#\?) BOOL)
;;       ((#\!) VOID)
;;       (else (or (vartype proc)
;; 		(begin (report "unknown type" proc)
;; 		       VAL))))))

;;; PROCTYPE - gives a guess for the type of proc
(define (proctype proc)
  (or (vartype proc)
      (begin (report "unknown type" proc)
	     VAL))
  )

;;;--------other part from scm2c.scm--

;------interface 
(define (set!declarations x)
  (set! declarations x))

;------with alpha

(define (alpha2declaratype alpha)
  (map 
   (lambda (xy) 
     (cons 
      (car xy) 
          (proctype (cdr xy))))   
   alpha
  ))  

(define (alpha-declara->type-full-env  alpha)
  (map
   (lambda (xy) 
     (if 
      (or 
       (equal? (cdr xy) 'VAL)
       (equal? (cdr xy) 'val))
      (cons (car xy) (car xy) )
      xy))
   (alpha2declaratype alpha)
))

(define (alpha-free->type-full-env  alpha free)
  (append 
   (alpha-declara->type-full-env  alpha)
   (alpha-declara->type-full-env  free)))




;; ;;;;debug
;; (define debug-alpha '( (x-int . x-int ) (x-int1 . x-int) (y . y)))  
;; (define debug-free  '( (u . u ) (u1 . u) (v-double . v-double)))  
;; (alpha2declaratype debug-alpha)
;; (alpha-declara->type-full-env debug-alpha)
;; (define debug-type (alpha-free->type-full-env debug-alpha debug-free))
;; (define debug-exp '(define (v-double) 123))
;; (define debug-exp '(() ( (define (v-double u1) 123)) u)
;; (exp-alpha-free->init-type-full-env debug-alpha debug-free debug-exp)



;(proctype 'x)


;; (define (alpha-type-mod 


;; ;;;-------------debug-------------------

;; (set!declarations '())

;; (display (call-with-input-file "scm2c.typ" read))

;; ;;;;manual set declarations
;; (declare-names '( 
;;                 ("*matrix" (ARRAY (ARRAY double)))   
;;                 ("*str"  (ARRAY "unsigned char")   ) 
;;                 ("*mat" "boost::ublas::matrix")
;;                 ) 
;;             )

;; ;;;;file set declarations
;; (declare-names  (call-with-input-file "scm2c.typ" read)) 

;; ;;;;str declarationstr  set declarations
;; (declare-names 
;;  (call-with-input-string 
;;   declarationstr
;;   (lambda (p) (read p))))                     

;; (display declarations)


;; ;;;type infer from    declarations                   
;; (vartype 'x-int)
;; (vartype 'x-matrix)
;; (vartype 'set!) ;; VAL
;; (proctype 'set!) ;;VOID
;; (proctype 'number?) ;; BOOL
;; (proctype 'f-int)