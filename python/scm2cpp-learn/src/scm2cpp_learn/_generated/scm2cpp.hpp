#ifndef SCM2CPP
#define SCM2CPP

#include <iostream>
#include <vector>
#include <string>
#include <list>
#include <map>
#include <algorithm>
#include <limits>
#include <array>
#include <cmath>
#include <cstdarg>

// Marks a function compilable for both host and device.  Under nvcc it
// expands to the CUDA qualifiers; everywhere else to nothing, so the
// same generated text serves both toolchains.  The translator applies
// it only to functions whose bodies stay inside the device-safe subset.
#if defined(__CUDACC__)
#define SCM2CPP_FN __host__ __device__
#else
#define SCM2CPP_FN
#endif

#include <type_traits>
#include <cstdint>
#include <memory>
#include <functional>
#include <unordered_map>

// The team of a `-P omp` loop.  Every directive the translator writes
// carries num_threads(scm2cpp::omp_team()): the threads OpenMP would
// give (omp_get_max_threads(), so OMP_NUM_THREADS, omp_set_num_threads
// and threadpoolctl all count), but no more than one per physical core
// when nothing was asked for.  OpenMP's own default is one per logical
// CPU, and with libgomp's waiting threads spinning that default falls
// apart as soon as anything else runs on the machine: a LARS path of
// 600 steps over 3000 columns took 0.21 s on 10 threads and 1.2 s to
// 4.3 s on 20, on 10 cores with two threads each (CHANGES.ja.md 172).
//   SCM2CPP_OMP_THREADS=n   the cap, in place of the physical cores
//   OMP_NUM_THREADS=n       no cap: the number asked for is the team
// The physical cores are counted on Linux (the distinct sibling lists
// of the CPUs this process may run on); elsewhere there is no cap.
#if defined(_OPENMP)
#include <omp.h>
#include <cstdlib>
#if defined(__linux__)
#include <sched.h>
#include <cstdio>
#include <set>
#include <string>
#endif
namespace scm2cpp {
inline int omp_physical_cores()
{
#if defined(__linux__) && defined(CPU_SETSIZE)
    cpu_set_t mask;
    if (sched_getaffinity(0, sizeof(mask), &mask) != 0) return 0;
    std::set<std::string> cores;
    for (int c = 0; c < CPU_SETSIZE; c++) {
        if (!CPU_ISSET(c, &mask)) continue;
        char path[96], line[256];
        std::snprintf(path, sizeof(path),
                      "/sys/devices/system/cpu/cpu%d/topology/thread_siblings_list", c);
        std::FILE* f = std::fopen(path, "r");
        if (!f) return 0;
        const bool got = std::fgets(line, sizeof(line), f) != 0;
        std::fclose(f);
        if (!got) return 0;
        cores.insert(line);
    }
    return (int)cores.size();
#else
    return 0;
#endif
}
// 0: no cap
inline int omp_team_cap()
{
    static const int cap = []() -> int {
        const char* s = std::getenv("SCM2CPP_OMP_THREADS");
        if (s && *s) { const int v = std::atoi(s); if (v > 0) return v; }
        s = std::getenv("OMP_NUM_THREADS");
        if (s && *s) return 0;
        return omp_physical_cores();
    }();
    return cap;
}
inline int omp_team()
{
    const int m = omp_get_max_threads(), c = omp_team_cap();
    return (c > 0 && c < m) ? c : m;
}
}
#endif

// The number X as a T that holds it: an integer as a double, never the reverse.
template <class T, class U> inline T wider_number(const U& x)
{ static_assert(!(std::is_floating_point<U>::value && std::is_integral<T>::value), "a real in a list of integers");
  return static_cast<T>(x); }

// min and max of two numbers of possibly different types: an integer
// scalar is std::int64_t and an element of an integer array int, and
// std::min of the two does not deduce.  The common type is C++'s usual
// arithmetic conversion, what Scheme's min would give.  Where one of the
// two is a NaN, so is the result, and of two equal ones it is the second,
// as in Racket.  A comparison is false for a NaN, so the choice x < y ? x : y
// gives Y, and X is asked about first.  The compilers are told that it is
// hardly ever one: with a plain test, a loop that goes on with the result,
// a time warping's say, takes nearly twice as long.  Where Y is a constant
// there is nothing to ask: y <= x ? y : x gives X if that is a NaN.
// Device code knows none of that: with __builtin_constant_p, which nvcc has
// for the host alone, a kernel did not store what it had computed.
#if defined(__GNUC__) && !defined(__CUDA_ARCH__)
#define SCM2CPP_NO_NAN(X) __builtin_expect((X) == (X), 1)
#define SCM2CPP_CONSTANT(X) __builtin_constant_p(X)
#else
#define SCM2CPP_NO_NAN(X) ((X) == (X))
#define SCM2CPP_CONSTANT(X) false
#endif
namespace scm2cpp {
template <class A, class B>
SCM2CPP_FN inline typename std::common_type<A, B>::type min2(A a, B b)
{ typedef typename std::common_type<A, B>::type T; const T x = a, y = b;
  if (SCM2CPP_CONSTANT(y) && y == y) return y <= x ? y : x;
  return SCM2CPP_NO_NAN(x) ? (x < y ? x : y) : x; }
template <class A, class B>
SCM2CPP_FN inline typename std::common_type<A, B>::type max2(A a, B b)
{ typedef typename std::common_type<A, B>::type T; const T x = a, y = b;
  if (SCM2CPP_CONSTANT(y) && y == y) return y >= x ? y : x;
  return SCM2CPP_NO_NAN(x) ? (x > y ? x : y) : x; }
// Scheme's modulo: the result has the sign of the divisor (% gives the
// sign of the dividend).  The same value as % when the signs agree.
// In device code by a second division: nvcc 12.9 turns the choice below,
// for its default architecture and a constant divisor, into r + 1.
template <class A, class B>
SCM2CPP_FN inline typename std::common_type<A, B>::type modulo(A a, B b)
{ typedef typename std::common_type<A, B>::type T;
  T r = T(a) % T(b);
#ifdef __CUDA_ARCH__
  return T(((long long)r + (long long)T(b)) % (long long)T(b));
#else
  return (r != 0 && ((r < 0) != (T(b) < 0))) ? r + T(b) : r;
#endif
}
// The types a function template over its vector arguments is written
// with (shape-templates.scm): the element type of a container or view
// V, and the wider of two number types (the usual arithmetic conversion).
template <class V>
using elem_t = typename std::decay<decltype(std::declval<V &>()[0])>::type;
template <class A, class B>
using wider_t = typename std::common_type<A, B>::type;
// the type of a variable that holds one element: an integer element
// (int in an array) is held as a std::int64_t, anything else as it is
template <class E>
using held_t = typename std::conditional<std::is_same<E, int>::value, std::int64_t, E>::type;
// the length of a fixed-size vector type, or of a loop's variable that
// stands for one (ref, below), as the int a length is written as
template <class C> struct ref;
template <class V> struct fixed_length : std::tuple_size<V> {};
template <class C> struct fixed_length<ref<C>> : std::tuple_size<C> {};
template <class V>
constexpr int len_of() { return int(fixed_length<V>::value); }
// A box: one heap cell that every copy of the handle shares.  A variable
// that a closure captures and set! changes lives in one, so the closure
// struct, its std::function copies and the defining scope all see the same
// value.  So does a vector that is written while two places have it, rows
// of arrays, a table's elements, what a promise gives: as in Scheme it is
// one vector, where a copy in each place would be two.  make_box keeps the
// initial value's own type, and the box it is assigned to converts it (a
// literal 0 into an int64 box); a vector of a constant length, in a box or
// a table that has vectors of several lengths, is a std::vector there
// (held_as).  box_made is for scm2cpp-cuda.hpp, which has one that an int
// suits better: the device may know a dead array at the same address.
template <class T, class U> inline T held_as(U&& v)
{ if constexpr (std::is_arithmetic<T>::value) return wider_number<T>(v);
  else if constexpr (std::is_constructible<T, U&&>::value) return T(std::forward<U>(v));
  else { using E = typename T::value_type; using F = typename std::decay<decltype(*v.begin())>::type;
    static_assert(!(std::is_floating_point<F>::value && std::is_integral<E>::value), "a vector of reals in a place for integers");
    return T(v.begin(), v.end()); } }
template <class T> struct box_init { T v; };
template <class T> inline box_init<T> make_box(T v) { return {std::move(v)}; }
template <class T> struct box {
  std::shared_ptr<T> p;
  box() : p(std::make_shared<T>()) {}
  template <class U> box(box_init<U> i) : p(std::make_shared<T>(held_as<T>(std::move(i.v)))) { box_made(*this, 0); }
};
template <class T> inline void box_made(const box<T>&, long) {}
template <class T> inline T& unbox(const box<T>& b) { return *b.p; }
// a handle of its own, for as long as the expression it stands in; so with
// a function that may put another into the place it is called from
template <class T> inline T keep(const T& b) { return b; }
template <class T, class U> inline void set_box(const box<T>& b, U&& v)
{ *b.p = std::forward<U>(v); box_made(b, 0); }
// A temporary as an lvalue, for a parameter taken by reference; the
// temporary lives to the end of the full expression it is made in.
template <class T>
SCM2CPP_FN inline T & lv(T && t) { return t; }
// (/ a b): of two integers the quotient as a double (Scheme's exact
// fraction, as near as a double holds it); otherwise C++'s own /.
template <class A, class B>
SCM2CPP_FN inline typename std::enable_if<std::is_integral<A>::value && std::is_integral<B>::value, double>::type
div(A a, B b) { return static_cast<double>(a) / static_cast<double>(b); }
template <class A, class B>
SCM2CPP_FN inline typename std::enable_if<!(std::is_integral<A>::value && std::is_integral<B>::value), decltype(std::declval<A>() / std::declval<B>())>::type
div(A a, B b) { return a / b; }
// (expt a b) of two integers, b >= 0: the exact power, by squaring.
SCM2CPP_FN inline std::int64_t expt(std::int64_t a, std::int64_t b)
{ std::int64_t r = 1; while (b > 0) { if (b & 1) r *= a; a *= a; b >>= 1; } return r; }
// (arithmetic-shift a k): left for k >= 0, else right, rounding down.
SCM2CPP_FN inline std::int64_t shift(std::int64_t a, std::int64_t k)
{ return k >= 0 ? static_cast<std::int64_t>(static_cast<std::uint64_t>(a) << k) : a >> (k < -63 ? 63 : -k); }
// (integer? x): an integer type always is; a double when it has no fraction.
SCM2CPP_FN inline bool is_integer(std::int64_t) { return true; }
SCM2CPP_FN inline bool is_integer(int) { return true; }
SCM2CPP_FN inline bool is_integer(double x) { return x == static_cast<double>(static_cast<long long>(x)); }
}

// Under SCM2CPP_MINIMAL (a numeric kernel's header) none of this is
// needed, and leaving it out keeps <sstream> and the rest out of the
// kernel's compile.
#ifndef SCM2CPP_MINIMAL
// Characters, strings and conversions: R7RS procedures over char and
// std::string, the types the inferencer gives a character and a string
// literal.  Indices are the subset's std::int64_t.  string->number
// yields a double (Scheme's number is either; a double prints an
// integral value as an integer), and NaN where Scheme yields #f.
#include <sstream>
#include <stdexcept>
#include <memory>
#include <cctype>
#include <cstdlib>
#include <initializer_list>
#include <iterator>
#include <utility>
namespace scm2cpp {
inline std::int64_t string_length(const std::string& s) { return (std::int64_t)s.size(); }
inline char string_ref(const std::string& s, std::int64_t i) { return s.at((std::size_t)i); }
inline std::string substring(const std::string& s, std::int64_t a, std::int64_t b)
{ return s.substr((std::size_t)a, (std::size_t)(b - a)); }
inline std::string substring(const std::string& s, std::int64_t a)
{ return s.substr((std::size_t)a); }
inline std::string string_copy(const std::string& s) { return s; }
inline std::string make_string(std::int64_t n, char c = ' ') { return std::string((std::size_t)n, c); }
inline std::string string_upcase(std::string s)
{ for (auto& c : s) c = (char)std::toupper((unsigned char)c); return s; }
inline std::string string_downcase(std::string s)
{ for (auto& c : s) c = (char)std::tolower((unsigned char)c); return s; }
inline std::string string_append() { return std::string(); }
template <class... R> inline std::string string_append(const std::string& a, const R&... r)
{ return a + string_append(r...); }
inline bool string_eq(const std::string& a, const std::string& b) { return a == b; }
inline bool string_lt(const std::string& a, const std::string& b) { return a < b; }
inline bool string_gt(const std::string& a, const std::string& b) { return a > b; }
inline std::int64_t char_to_integer(char c) { return (std::int64_t)(unsigned char)c; }
inline char integer_to_char(std::int64_t i) { return (char)i; }
inline char char_upcase(char c) { return (char)std::toupper((unsigned char)c); }
inline char char_downcase(char c) { return (char)std::tolower((unsigned char)c); }
inline bool is_char_alphabetic(char c) { return std::isalpha((unsigned char)c) != 0; }
inline bool is_char_numeric(char c) { return std::isdigit((unsigned char)c) != 0; }
inline bool is_char_whitespace(char c) { return std::isspace((unsigned char)c) != 0; }
template <class T> inline std::string number_to_string(T x)
{ std::ostringstream o; o << x; return o.str(); }
inline double string_to_number(const std::string& s)
{ char* end = nullptr; double v = std::strtod(s.c_str(), &end);
  return (end == s.c_str() || *end != '\0') ? std::nan("") : v; }

// A symbol is its name's 64-bit FNV-1a hash, computed at compile time
// for a quoted literal, and the name for printing.  eq? compares the
// hashes, so 'a costs nothing at run time; two names would have to
// collide in 64 bits to compare equal.  string->symbol keeps the names
// it makes for the life of the program.
struct symbol {
  std::uint64_t h; const char* name;
  static constexpr std::uint64_t hash(const char* s, std::uint64_t h = 14695981039346656037ull)
  { return *s ? hash(s + 1, (h ^ (unsigned char)*s) * 1099511628211ull) : h; }
  constexpr symbol(const char* s = "") : h(hash(s)), name(s) {}
  bool operator==(const symbol& o) const { return h == o.h; }
  bool operator!=(const symbol& o) const { return h != o.h; }
  bool operator<(const symbol& o) const { return h < o.h; } // any order will do, for a table's keys
};
inline std::ostream& operator<<(std::ostream& o, const symbol& s) { return o << s.name; }
inline bool is_eq(symbol a, symbol b) { return a.h == b.h; }
inline bool is_eqv(symbol a, symbol b) { return a.h == b.h; }
inline bool is_equal(symbol a, symbol b) { return a.h == b.h; }
inline std::string sym_name(symbol s) { return s.name; }
inline symbol sym_intern(const std::string& s)
{ static std::vector<std::unique_ptr<std::string>> kept;
  kept.emplace_back(new std::string(s)); return symbol(kept.back()->c_str()); }

// (error msg irritant ...): throws std::runtime_error carrying what
// Scheme's error message would show.  The call never returns; its
// value is a bottom that converts to whatever type the context wants,
// so it can stand in either branch of an if whose other branch is a
// number, a string or a container.
struct bottom { template <class T> operator T() const { throw std::logic_error("scm2cpp: bottom"); } };
inline void error_irritants(std::ostringstream&) {}
template <class A, class... R> inline void error_irritants(std::ostringstream& o, const A& a, const R&... r)
{ o << ' ' << a; error_irritants(o, r...); }
template <class... R> [[noreturn]] inline bottom error(const std::string& msg, const R&... r)
{ std::ostringstream o; o << msg; error_irritants(o, r...); throw std::runtime_error(o.str()); }

// (vector-map f v) and (vector-for-each f v) over one vector.  The
// result of vector-map converts to whatever container the variable it
// is bound to was given -- a std::array of the same extent or a
// std::vector, an integer array of int though f returns std::int64_t,
// one with rows of any length though f's have a constant one -- and can
// be indexed directly.  These two and nothing else: v = vector_map (f, v)
// would be ambiguous if it converted to an initializer_list as well.
// V is a const reference for an lvalue argument and a value for a
// temporary, so the result never refers to a vector that has gone.
// F's type says that it may write the row it gets, for a function that
// is a value has one type wherever it is called; the vector is const
// where the translator has seen that no row is written.
template <class T> inline T& writable(const T& x) { return const_cast<T&>(x); }
template <class T, std::size_t N> inline void resize_to(std::array<T, N>&, std::size_t) {}
template <class T> inline void resize_to(std::vector<T>& r, std::size_t n) { r.resize(n); }
template <class F, class V> struct mapped {
  mutable F f; V v;
  template <class C, class = decltype(resize_to(std::declval<C&>(), 0))> operator C() const {
    C r; resize_to(r, v.size());
    for (std::size_t i = 0; i < v.size(); i++)
      if constexpr (std::is_assignable<decltype(r[i]), decltype(f(writable(v[i])))>::value) r[i] = f(writable(v[i]));
      else r[i] = held_as<typename C::value_type>(f(writable(v[i])));
    return r;
  }
  auto operator[](std::size_t i) const -> decltype(f(writable(v[i]))) { return f(writable(v[i])); }
  std::size_t size() const { return v.size(); }
};
template <class F, class V>
inline mapped<F, V> vector_map(F f, V&& v) { return mapped<F, V>{f, std::forward<V>(v)}; }
// F gets the element itself, a row that it may write, not a const one.
template <class F, class V>
inline void vector_for_each(F f, V&& v)
{ for (std::size_t i = 0; i < v.size(); i++) f(writable(v[i])); }
// A list whose elements have one type.  A copy of it has the same elements,
// not copies of them: (cons x l) has L itself behind X and (cdr l) is what
// stands behind the first of L, as in Scheme, and neither takes longer where L
// is longer.  A node goes with the last list that has it, and nothing changes
// one that a list has, so the threads of a parallel loop may share lists.
// node_made is, as box_made, for scm2cpp-cuda.hpp.
template <class N> inline void node_made(N&, long) {}
template <class T> class list {
  struct node {
    T value; std::shared_ptr<node> next;
    node(T x, std::shared_ptr<node> l) : value(std::move(x)), next(std::move(l)) { node_made(*this, 0); }
    // The nodes behind it that nothing else has, one after the other: each of
    // them within the destructor of the one before would need a stack as deep
    // as the list is long.  None is written: another thread that has just left
    // the list may have been reading it.
    ~node() { while (next && next.use_count() == 1) { std::shared_ptr<node> l = next->next; next = std::move(l); } }
  };
  std::shared_ptr<node> first; std::int64_t n = 0;
 public:
  typedef T value_type;
  struct const_iterator {
    typedef std::forward_iterator_tag iterator_category; typedef T value_type; typedef std::ptrdiff_t difference_type;
    typedef const T* pointer; typedef const T& reference;
    const node* p;
    const T& operator*() const { return p->value; }
    const T* operator->() const { return &p->value; }
    const_iterator& operator++() { p = p->next.get(); return *this; }
    const_iterator operator++(int) { const_iterator i = *this; ++*this; return i; }
    bool operator==(const const_iterator& i) const { return p == i.p; }
    bool operator!=(const const_iterator& i) const { return p != i.p; }
  };
  typedef const_iterator iterator;
  list() {}
  list(std::initializer_list<T> xs) { for (auto x = xs.end(); x != xs.begin(); ) push_front(*--x); }
  list(std::int64_t k, const T& x) { while (n < k) push_front(x); }
  const_iterator begin() const { return {first.get()}; }
  const_iterator end() const { return {nullptr}; }
  const T& front() const { return first->value; }
  bool empty() const { return !first; }
  std::size_t size() const { return (std::size_t)n; }
  void push_front(T x) { first = std::make_shared<node>(std::move(x), std::move(first)); n++; }
  // the order of a table whose keys are lists: by the first elements that differ
  friend bool operator<(const list& a, const list& b) {
    const_iterator x = a.begin(), y = b.begin();
    for (; x != y && y != b.end(); ++x, ++y) { if (x == a.end() || *x < *y) return true; if (*y < *x) return false; }
    return false; }
  friend bool operator==(const list& a, const list& b)
  { return a.n == b.n && (a.first == b.first || std::equal(a.begin(), a.end(), b.begin())); }
  list tail(std::int64_t k) const // what stands behind the first K
  { const std::shared_ptr<node>* p = &first; for (std::int64_t i = 0; i < k; i++) p = &(*p)->next;
    list l; l.first = *p; l.n = n - k; return l; }
  // A list that is made from its first element on, and then has REST behind them.
  class maker {
    list l; std::shared_ptr<node>* last;
   public:
    maker() : last(&l.first) {}
    maker(const maker&) = delete;
    void push_back(T x) { *last = std::make_shared<node>(std::move(x), nullptr); last = &(*last)->next; l.n++; }
    list made(const list& rest = list()) { *last = rest.first; l.n += rest.n; return std::move(l); }
  };
};
// (map f l) and (for-each f l) over one list.
template <class F, class L>
inline auto list_map(F f, const L& l) -> list<decltype(f(writable(*l.begin())))>
{ typename list<decltype(f(writable(*l.begin())))>::maker r; for (const auto& x : l) r.push_back(f(writable(x))); return r.made(); }
template <class F, class L>
inline void list_for_each(F f, const L& l) { for (const auto& x : l) f(writable(x)); }
// (append a b), which has B itself behind the elements of A; (reverse l), a
// list of its own; and (length l), which goes through nothing.
template <class T> inline list<T> append(const list<T>& a, const list<T>& b)
{ typename list<T>::maker r; for (const T& x : a) r.push_back(x); return r.made(b); }
template <class T> inline list<T> reverse(const list<T>& l) { list<T> r; for (const T& x : l) r.push_front(x); return r; }
template <class T> inline std::int64_t length(const list<T>& l) { return (std::int64_t)l.size(); }
template <class V, class T>
inline V& vector_fill(V&& v, const T& x)
{ for (std::size_t i = 0; i < v.size(); i++) v[i] = x; return v; }
// a box made on the spot is one box, whose handle every element gets
template <class V, class T>
inline V& vector_fill(V&& v, const box_init<T>& x)
{ if (v.size()) vector_fill(v, typename std::decay<decltype(v[0])>::type(x)); return v; }

// (dynamic-wind before thunk after).  With no continuations the only
// ways out of the thunk are a return and an exception, so a guard
// whose destructor runs after is the whole of it, and a thunk of type
// void needs no case of its own.
template <class A> struct wind_guard { A& a; ~wind_guard() { a(); } };
template <class B, class T, class A>
inline auto dynamic_wind(B before, T thunk, A after) -> decltype(thunk())
{ before(); wind_guard<A> g{after}; return thunk(); }
}
// A symbol as the key of a table.
template <> struct std::hash<scm2cpp::symbol>
{ std::size_t operator()(const scm2cpp::symbol& s) const { return (std::size_t)s.h; } };
#endif // !SCM2CPP_MINIMAL

#ifndef SCM2CPP_MINIMAL // the full-feature runtime: everything a numeric kernel never touches

#include <optional>
#include <boost/function.hpp>
#include <boost/functional.hpp>

#include <boost/typeof/typeof.hpp>
#include <boost/type_traits.hpp>
#include <boost/utility/result_of.hpp>
#include <boost/function_types/result_type.hpp>
#include <boost/function_types/parameter_types.hpp>
#include <boost/function_types/function_type.hpp>

#include <boost/preprocessor.hpp>

#include <boost/utility/enable_if.hpp>

#include <boost/mpl/vector.hpp>
#include <boost/mpl/contains.hpp>
#include <boost/mpl/transform.hpp>
#include <boost/mpl/insert_range.hpp>
#include <boost/mpl/identity.hpp>
#include <boost/mpl/logical.hpp>

#include <boost/mpl/less.hpp>
#include <boost/mpl/comparison.hpp>
#include <boost/mpl/filter_view.hpp>
#include <boost/mpl/sizeof.hpp>
#include <boost/mpl/vector.hpp>
#include <boost/mpl/sort.hpp>
#include <boost/mpl/equal.hpp>
#include <boost/mpl/assert.hpp>
#include <boost/mpl/if.hpp>
#include <boost/mpl/set.hpp>
#include <boost/mpl/empty.hpp>
#include <boost/mpl/unique.hpp>

#include <boost/fusion/container/vector.hpp>
#include <boost/fusion/algorithm.hpp>
#include <boost/fusion/sequence.hpp>
#include <boost/fusion/include/list.hpp>
#include <boost/fusion/include/vector.hpp>

#include <boost/fusion/container/list/cons.hpp>
#include <boost/fusion/include/cons.hpp>
#include <boost/fusion/include/make_cons.hpp>
#include <boost/fusion/container/generation/make_cons.hpp>
#include <boost/fusion/container/generation/make_list.hpp>
#include <boost/fusion/include/make_list.hpp>

#include <boost/fusion/iterator/iterator_facade.hpp>
#include <boost/fusion/include/iterator_facade.hpp>

#include <boost/fusion/algorithm/auxiliary/copy.hpp>
#include <boost/fusion/include/copy.hpp>

#include <boost/fusion/algorithm/transformation/push_front.hpp>
#include <boost/fusion/include/push_front.hpp>

#include <boost/fusion/algorithm/transformation/push_back.hpp>
#include <boost/fusion/include/push_back.hpp>

#include <boost/variant.hpp>

namespace scm2cpp
{

  typedef boost::fusion::nil nil_type;
  typedef boost::fusion::nil nil;
  typedef boost::fusion::nil null_type;

  nil_type null();

  typedef std::string string_type;

  struct symbol_type : public string_type
  { symbol_type(string_type & st) : string_type(st)    {}
    symbol_type(char *c) : string_type(c) {}  };

  inline symbol_type string_to_symbol(string_type &st){return symbol_type(st);}
  inline string_type symbol_to_string(symbol_type &st){return st;}

  typedef boost::mpl::vector<char,int,short,long,float,double,bool> c_number_types;
  // Exact rationals, replacing rational: the four
  // operations, normalization with the sign on the numerator, and
  // ordering by cross-multiplication -- what the number-type order
  // and eqv need, and nothing else.
  struct rational {
    int num, den;
    static int gcd_(int a, int b)
    { while (b) { int t = a % b; a = b; b = t; } return a < 0 ? -a : a; }
    rational(int n = 0, int d = 1) : num(n), den(d) {
      if (den < 0) { num = -num; den = -den; }
      int g = gcd_(num, den); if (g > 1) { num /= g; den /= g; }
    }
    rational operator+(const rational& o) const
    { return rational(num*o.den + o.num*den, den*o.den); }
    rational operator-(const rational& o) const
    { return rational(num*o.den - o.num*den, den*o.den); }
    rational operator*(const rational& o) const
    { return rational(num*o.num, den*o.den); }
    rational operator/(const rational& o) const
    { return rational(num*o.den, den*o.num); }
    bool operator==(const rational& o) const
    { return num == o.num && den == o.den; }
    bool operator<(const rational& o) const
    { return (long long)num*o.den < (long long)o.num*den; }
    explicit operator double() const { return (double)num / den; }
  };
  inline std::ostream& operator<<(std::ostream& os, const rational& r)
  { return os << r.num << "/" << r.den; }

  typedef boost::mpl::vector<rational,std::complex<double> > not_c_number_types;
  typedef boost::mpl::insert_range<c_number_types,boost::mpl::end<c_number_types>::type,not_c_number_types>::type number_types;

  typedef boost::mpl::push_back<number_types,string_type>::type number_string_types;
  typedef boost::mpl::push_back<number_types,symbol_type>::type number_symbol_types;  
  typedef boost::mpl::push_back<number_string_types,symbol_type>::type number_string_symbol_types;
  typedef boost::mpl::push_back<not_c_number_types,string_type>::type not_c_number_string_types;
  typedef boost::mpl::push_back<not_c_number_string_types,symbol_type>::type not_c_number_string_symbol_types;

  template<typename Base
	   , class Enable = void	   
	   >	   
  struct quoted 
  : Base
  { Base & value;     quoted(Base & base):Base(base),value(base)     {} };

  template<typename Base>
  struct quoted<Base
		,typename boost::disable_if<boost::is_arithmetic<Base> >::type>
  : Base
  { Base & value;     quoted(Base & base):Base(base),value(base)     {} };

  template<typename Base>
  struct quoted<Base
		,typename boost::enable_if<boost::is_arithmetic<Base> >::type>
  : boost::operators<quoted<Base> >
  {    
    Base value;
    quoted(Base base):value(base)     {} 
    bool operator<(const quoted<Base>& x) const { return value < x.value; }
    bool operator==(const quoted<Base>& x) const { return value == x.value; }
    quoted<Base>& operator+=(const quoted<Base>& x) { value+=x.value; return *this; }
    quoted<Base>& operator-=(const quoted<Base>& x) { value-=x.value; return *this; }
    quoted<Base>& operator*=(const quoted<Base>& x) { value*=x.value; return *this; }
    quoted<Base>& operator/=(const quoted<Base>& x) { value/=x.value; return *this; }
    quoted<Base>& operator%=(const quoted<Base>& x) { value%=x.value; return *this; }
    quoted<Base>& operator|=(const quoted<Base>& x) { value|=x.value; return *this; }
    quoted<Base>& operator&=(const quoted<Base>& x) { value&=x.value; return *this; }
    quoted<Base>& operator^=(const quoted<Base>& x) { value^=x.value; return *this; }
    quoted<Base>& operator++()                 { ++value;       return *this; }
    quoted<Base>& operator--()                 { --value;       return *this; }

  };

  template<typename Base> quoted<Base> quote(Base &base){return quoted<Base>(base); }

  template<typename Base> quoted<Base> 
  quote(Base base,typename boost::enable_if<boost::is_arithmetic<Base>, Base>::type* = 0)
  {return quoted<Base>(base);}

  template<typename Base>
  struct unquoted
  {    Base & value;    
    unquoted(Base &base):value(base)
    {}  };

  template<typename Base>  unquoted<Base> unquote(Base &base){return unquoted<Base>(base); }

  template<typename Base>
  struct quasiquoted 
  {    Base & value;    
    quasiquoted(Base &base):value(base)
    {}  };

  template<typename Base>  quasiquoted <Base> quasiquote(Base &base){return quasiquoted<Base>(base); }

  typedef boost::mpl::transform< number_string_types,quoted<boost::mpl::_1> >::type quoted_number_string_types ;  
  typedef boost::mpl::insert_range<quoted_number_string_types,
			   boost::mpl::end<quoted_number_string_types>::type,
			   number_string_symbol_types>::type value_types;

  typedef boost::mpl::transform< number_types,quoted<boost::mpl::_1> >::type quoted_number_types ;  
  typedef boost::mpl::insert_range<quoted_number_types,
			   boost::mpl::end<quoted_number_types>::type,
			   number_symbol_types>::type scalar_types;

  typedef boost::mpl::vector<char,int,short,long> int_types;
  typedef boost::mpl::transform<int_types, quoted<boost::mpl::_1> >::type quoted_int_types ;  
  typedef boost::mpl::insert_range<quoted_int_types,
			   boost::mpl::end<quoted_int_types>::type,
			   int_types>::type int_quote_types;

  /////////////////////////list begin///////////////////////////////////

  template<typename Seqs>  struct 
  appended 
  {
    Seqs &value;
    appended(const Seqs & seqs):value(seqs){}
  };

  // s8vector 	signed exact integer in the range -(2^7) to (2^7)-1
  // u8vector 	unsigned exact integer in the range 0 to (2^8)-1
  // s16vector	signed exact integer in the range -(2^15) to (2^15)-1
  // u16vector	unsigned exact integer in the range 0 to (2^16)-1
  // s32vector	signed exact integer in the range -(2^31) to (2^31)-1
  // u32vector	unsigned exact integer in the range 0 to (2^32)-1
  // s64vector	signed exact integer in the range -(2^63) to (2^63)-1
  // u64vector	unsigned exact integer in the range 0 to (2^64)-1 

  template<typename T> struct is_uniform_sequence :public boost::mpl::false_ {}; 
  template<> struct is_uniform_sequence<std::string > :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence<std::vector<T> > :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence<list<T> > :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence<std::list<T> > :public boost::mpl::true_ {};
  template<typename T,std::size_t N> struct is_uniform_sequence<std::array<T,N> >  :public boost::mpl::true_ {};

  template<typename T,typename E> struct is_uniform_sequence_of :public boost::mpl::false_ {}; 
  template<> struct is_uniform_sequence_of<std::string,char> :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence_of<std::vector<T>,T> :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence_of<list<T>,T> :public boost::mpl::true_ {};
  template<typename T> struct is_uniform_sequence_of<std::list<T>,T> :public boost::mpl::true_ {};
  template<typename T,std::size_t N> struct is_uniform_sequence_of<std::array<T,N>,T>  :public boost::mpl::true_ {};

  // The sequence L as a list<T>, whose elements may be wider: a list of narrower
  // numbers, a tuple of numbers, (list 1 2.5), or a list of such lists.
  template<typename T> struct uniform_list_type : std::false_type {};
  template<typename T> struct uniform_list_type<list<T> > : std::true_type {};
  template<typename T, typename L> list<T> list_as(const L & l);
  template<typename T> struct put_as {
    typename list<T>::maker & r;
    template<typename U> void operator()(const U & x) const {
      if constexpr (std::is_arithmetic<T>::value) r.push_back(wider_number<T>(x));
      else if constexpr (uniform_list_type<T>::value) r.push_back(list_as<typename T::value_type>(x));
      else r.push_back(held_as<T>(x));}
  };
  template<typename T, typename L> list<T> list_as(const L & l){
    typename list<T>::maker r;
    if constexpr (is_uniform_sequence<L>::value) std::for_each(l.begin(),l.end(),put_as<T>{r});
    else boost::fusion::for_each(l,put_as<T>{r});
    return r.made();}

  template<typename T> struct 
  uniform_sequence_value_type 
  {typedef typename T::value_type type;};
  template<typename C,typename D> struct 
  uniform_sequence_value_type<std::pair<C,D> > 
  {typedef C type;};

  template<typename T> struct 
  is_sequence : boost::mpl::or_<
    boost::fusion::traits::is_sequence<T>
    ,is_uniform_sequence<T>
    >{};

  template<typename T> struct is_std_pair : boost::mpl::false_ {};
  template<typename C,typename D> struct is_std_pair<std::pair<C,D> > : boost::mpl::true_ {};

  template<typename T> struct 
  is_pair_type : boost::mpl::or_<
    is_sequence<T>
    ,is_std_pair<T>
    >{};
  template<> struct 
  is_pair_type<nil_type> : boost::mpl::false_ {};
  template<typename T> bool is_pair(const T& dummy){return is_pair_type<T>::value; }
  template<typename T> bool is_pair(const list<T> & l){return !l.empty();}
  template<typename T> bool is_pair(const std::list<T> & l){return !l.empty();}

  template<typename T> struct 
  is_list_type : is_sequence<T> {};
  template<typename C,typename D> struct 
  is_list_type<std::pair<C,D> > : is_list_type<D> {};
  template<typename T> bool is_list(const T& dummy){return is_list_type<T>::value;}  

  template<typename T> struct 
  is_subst_ref_object  :public 
  boost::mpl::or_<   
    boost::is_array<T>
    ,boost::fusion::traits::is_sequence<T> 
    ,is_uniform_sequence<T>
    >{};
  template<typename C,typename D> struct 
  is_subst_ref_object<std::pair<C,D> > :public boost::mpl::true_ {};
  template<typename C,typename D> struct 
  is_subst_ref_object<std::map<C,D> > :public boost::mpl::true_ {};

  template<typename T>  struct 
  is_subst_copy_object :public boost::mpl::not_<is_subst_ref_object<T> > {};

  template<typename T> struct to_subst_type : boost::mpl::if_< 
    is_subst_copy_object<T>
    ,boost::mpl::identity<T>
    ,boost::add_reference<T>
    >::type {};

  inline bool is_null(const nil_type  & dummy){return true;}
  template<typename T> bool is_null(const list<T> & l){return l.empty();}
  template<typename T> bool is_null(const std::list<T> & l){return l.empty();}
  template<typename T> bool is_null(const std::vector<T> & l){return l.empty();}
  template<typename T> bool is_null(const T & dummy){return false;}

  template<typename C, typename D> std::pair<
    typename to_subst_type<C>::type    
    ,typename to_subst_type<D>::type>
  cons(const C & c,const D & d
       ,typename boost::disable_if<boost::mpl::or_<
	 boost::fusion::traits::is_sequence<D>
	 ,is_uniform_sequence_of<D,C>
	 > > ::type* =0 
    ){return std::pair<
      typename to_subst_type<C>::type    
      ,typename to_subst_type<D>::type
      > (const_cast<C &>(c),const_cast<D &>(d)); }
  // onto a tuple, which has one element more then; a string literal is a string there
  template <typename T,typename Sequence> auto
  cons(const T & e,
       const Sequence & seq
       ,typename boost::enable_if<
	 boost::fusion::traits::is_sequence<Sequence> 
	 > ::type*  = 0
       ){ typedef typename std::conditional<std::is_array<T>::value,std::string,T>::type element;
    return boost::fusion::cons<element,Sequence>(element(e),seq);}

  template <typename T> list<T> cons(const T & e,const nil_type &){return list<T>{e};}

  // onto a list, which the new one has behind E; onto a vector or an array, whose elements it copies
  template<typename T> list<T> cons(const T & e,list<T> l){l.push_front(e); return l;}
  template<typename C, typename D> list<C>
  cons(const C & e,const D & d
       ,typename boost::enable_if<is_uniform_sequence_of<D,C> >::type* = 0){return cons(e,list_as<C>(d));}

  // a number spelled with another type, onto a list of numbers: (cons 10 l) is an int's
  template<typename C, typename T> list<T>
  cons(const C & e,const list<T> & l
       ,typename std::enable_if<std::is_arithmetic<C>::value && std::is_arithmetic<T>::value && !std::is_same<C,T>::value>::type* = 0){
    return cons(wider_number<T>(e),l);}

  inline list<std::string> cons(const char * e,const list<std::string> & l){return cons(std::string(e),l);}

  // the elements of a list that have a type each, for scm2cpp-cuda.hpp
  namespace cu {
  template<typename L, typename F> typename boost::enable_if<boost::fusion::traits::is_sequence<L> >::type
  each_element(L & l, F f, int){ boost::fusion::for_each(l,f);}
  }

  // a box made on the spot, onto a list of boxes
  template<typename U, typename T> list<box<T> >
  cons(box_init<U> e,const list<box<T> > & l){return cons(box<T>(std::move(e)),l);}

  template<typename T>  list<T>
  make_uniform_list(const int n,const T & x)
  {return list<T>(n,x);}

  template<typename T>  std::vector<T>
  make_uniform_vector(const int n,const T & x)
  {return std::vector<T>(n,x)  ;}

  template<typename T> const T* cdr(const T l[]){return l+1;}

  template<typename C, typename D> D
  cdr(const std::pair<C,D> & seq){return seq.second;}

  // of a list, what stands behind its first; of a vector or an array, a list with its elements copied
  template<typename T> list<T> cdr(const list<T> & l){return l.tail(1);}
  template<typename Seq> list<typename Seq::value_type>
  cdr(const Seq & seq
       ,typename boost::enable_if<is_uniform_sequence<Seq> >::type*  = 0 ){return list_as<typename Seq::value_type>(seq).tail(1);}

  template <typename Sequence>  
  typename Sequence::cdr_type
  cdr( const Sequence & seq
       ,typename boost::enable_if<boost::fusion::traits::is_sequence<Sequence> >::type* = 0
       ){return seq.cdr; }

  template<typename L, typename T> void
  set_cdr(const L & l, const T & t){&cdr(l)=t;}  

  template<typename T> const T* car_pointer(const T l[]){return l;}
  template<typename C, typename D> const C* car_pointer(const std::pair<C,D> & seq){return &seq.first;}  
  template <typename Sequence>   typename Sequence::const_iterator
  car_pointer(const Sequence & seq
	      ,typename boost::enable_if<is_uniform_sequence<Sequence> >::type* = 0 
	      ){return seq.begin();}
  template <typename Sequence>  typename boost::fusion::result_of::begin<Sequence const>::type
  car_pointer(const Sequence & seq
 	      ,typename boost::enable_if<boost::fusion::traits::is_sequence<Sequence> >::type*  = 0            
       ){return boost::fusion::begin(seq);}

  template<typename T> T car(const T l[]){return l[0];}
  template<typename C, typename D> const C car(const std::pair<C,D> & seq){return seq.first;}  
  template <typename Sequence> typename Sequence::value_type
  car(const Sequence & seq
      ,typename boost::enable_if<is_uniform_sequence<Sequence> >::type*  = 0
      ){return *seq.begin();}
  template <typename Sequence>  
  //typename Sequence::car_type
  typename boost::fusion::result_of::value_of<typename boost::fusion::result_of::begin<Sequence const>::type>::type
  car(const Sequence & seq
      ,typename boost::enable_if<boost::fusion::traits::is_sequence<Sequence> >::type*  = 0            
       ){ 
    return boost::fusion::deref(boost::fusion::begin(seq));
  }

  template<typename L, typename T> void
  set_car(const L & l, const T & t){*car_pointer(l)=t;}  

  template<typename T> const T* list_ref_pointer(const T l[] ,int n ){return l+n;}
  template<typename T> T list_ref(const T l[] ,int n ){return l[n];}
  template<typename T> T list_ref(const std::vector<T> & l ,const int &n ){ return l[n];}
  template<typename L> typename L::const_iterator
  list_ref_pointer(const L & l ,std::int64_t n ,typename boost::enable_if<is_uniform_sequence<L> >::type* = 0){return std::next(l.begin(),n);}
  template<typename T> T list_ref(const list<T> & l ,std::int64_t n ){return *list_ref_pointer(l ,n );}
  template<typename T> T list_ref(const std::list<T> & l ,std::int64_t n ){return *list_ref_pointer(l ,n );}
  template<typename T> list<T> list_tail(const list<T> & l ,std::int64_t n ){return l.tail(n);}

  template<typename V>
  struct fusion_at_n_functor
  {
    mutable int i;
    int n;
    mutable V value;
    fusion_at_n_functor(int _n):i(0),n(_n){}
    void operator()(const V & t) const
    { if(i==n){value=t;} i++;}  
    template<typename T>
    void operator()(const T & t) const
    { i++;}
  };

  template <typename First,typename Last,typename AtN > void
  list_ref_fusion_impl(First i,Last last,AtN &atn,boost::mpl::true_ ){}
  template <typename First,typename Last,typename AtN > void
  list_ref_fusion_impl(First i,Last last,AtN &atn,boost::mpl::false_ ){
    if(atn.i == atn.n ){atn(boost::fusion::deref(i));}
    else{
      atn(boost::fusion::deref(i));
      list_ref_fusion_impl(boost::fusion::next(i),last,atn,
			   boost::fusion::result_of::equal_to<
			     typename boost::fusion::result_of::next<First>::type,Last>());}}

  template <typename Ret,typename Sequence>  Ret
  list_ref(Sequence & seq, int n
	   ,typename boost::enable_if<boost::fusion::traits::is_sequence<Sequence> >::type*  = 0            
	   ){ 
    fusion_at_n_functor<Ret> atn(n);
    list_ref_fusion_impl(boost::fusion::begin(seq),boost::fusion::end(seq) ,atn,
			 boost::fusion::result_of::equal_to<
			   typename boost::fusion::result_of::begin<Sequence>::type,
			   typename boost::fusion::result_of::end<Sequence>::type>());    
    return atn.value;}

  //////////////////////////////////
  template <typename Ret,typename C,typename D> Ret
  list_ref(std::pair<C,D> & seq,int n
	   ,typename boost::disable_if<boost::mpl::or_<	 
	     is_sequence<D> 
	     ,is_std_pair<D>
	     > >::type* =0		     
	   ){
    if(n<=0){ return 
	car(seq);
    }else{
      return seq.second;
    }}
  //////////////////////////////////

  template <typename Ret,typename C,typename D> Ret
  list_ref(const std::pair<C,D> & seq, int n)
  {
    if(n<=0){ return 
	car(seq)
	;}    
    else{ return list_ref<Ret>(cdr(seq), n-1);}}

  // append, reverse and length of tuples: a tuple of its own, with the types of both,
  // or the other way round, and a number known already
  template<typename Seq1,typename Seq2> auto
  append(const Seq1 & l1, const Seq2 & l2
	 ,typename boost::enable_if<boost::mpl::and_<
	   boost::fusion::traits::is_sequence<Seq1>
	   ,boost::fusion::traits::is_sequence<Seq2> >
	   >::type*  = 0 
	 ){return boost::fusion::as_list(boost::fusion::join(l1,l2)); }
  template<typename Seq> auto
  reverse(const Seq & seq
	 ,typename boost::enable_if<boost::fusion::traits::is_sequence<Seq> >::type*  = 0){
    return boost::fusion::as_list(boost::fusion::reverse(boost::fusion::as_vector(seq)));
  }
  template<typename Seq> typename boost::enable_if<boost::fusion::traits::is_sequence<Seq>, std::int64_t>::type
  length(const Seq &){ return boost::fusion::result_of::size<Seq>::value; }

  /////////////////////////list end ///////////////////////////////////  

  typedef std::basic_ofstream<char> stream_type;

  typedef boost::mpl::vector<std::basic_ofstream<char>
			     ,std::streambuf
			     ,std::ostream,std::istream
			     ,std::ifstream,std::ofstream
			     ,std::stringstream
			     ,std::istream,std::ostream
			     ,std::string
			     > stream_types;

  // eq?, eqv? and equal? of values that C++ has in two types and Scheme in
  // one: an element of an integer array is an int and a variable an int64_t,
  // a double may be an integer that inference widened, a vector has views
  // (span, cspan, ref) beside it, a string may be a literal.  So numbers are
  // compared by their values, and a NaN is the same as any other: that is how
  // (eqv? x +nan.0) asks for one.  (An integer variable and a real that is
  // spelled out are never the same: the translator says so.)
  template<typename T> struct number_type : std::integral_constant<bool, std::is_arithmetic<T>::value && !std::is_same<T, bool>::value && !std::is_same<T, char>::value> {};
  template<typename T> struct text_type : std::is_convertible<const T &, std::string> {};
  template<typename T, typename = void> struct vector_type : std::false_type {};
  template<typename T> struct vector_type<T, decltype(void(std::declval<const T &>().data()), void(std::declval<const T &>().size()))> : std::integral_constant<bool, !text_type<T>::value> {};
  template<typename A, typename B> bool same_number(A x, B y){ return x == y || (x != x && y != y); }
  // one number, or one vector, which is where its elements are, or one list, which is where its first is
  template<typename A, typename B> bool one_thing(const A & x, const B & y){
    if constexpr (number_type<A>::value && number_type<B>::value) return same_number(x, y);
    else if constexpr (vector_type<A>::value && vector_type<B>::value) return static_cast<const void*>(x.data()) == static_cast<const void*>(y.data());
    else if constexpr (uniform_list_type<A>::value && uniform_list_type<B>::value) return static_cast<const void*>(x.begin().p) == static_cast<const void*>(y.begin().p);
    else return static_cast<const void*>(std::addressof(x)) == static_cast<const void*>(std::addressof(y));}

  inline bool is_eq(symbol_type & x, symbol_type & y)  {return x==y;}
  template<typename T>  bool is_eq(T x, T y,typename boost::enable_if<boost::is_integral<T>, T>::type* = 0)  {return x==y;}
  template<typename T>  bool is_eq(quoted<T> &x, quoted<T> &y,typename boost::enable_if<boost::is_integral<T>, T>::type* = 0)      {return x.value==y.value;}
  template<typename T>  bool is_eq(quoted<T> &x, T y,typename boost::enable_if<boost::is_integral<T>, T>::type* = 0)  {return x.value==y;}
  template<typename T>  bool is_eq(T x, quoted<T> &y,typename boost::enable_if<boost::is_integral<T>, T>::type* = 0)  {return x==y.value;}  
  template<typename T1,typename T2>  bool is_eq(const T1 & x, const T2 & y){return one_thing(x, y);}

  inline bool is_eqv(symbol_type & x, symbol_type & y)  {return x==y;}
  inline bool is_eqv(rational & x, rational & y)  {return x==y;}
  inline bool is_eqv(quoted<rational > & x, rational & y)  {return x.value==y;}
  inline bool is_eqv(rational  & x, quoted<rational > & y)  {return x==y.value;}
  inline bool is_eqv(quoted<rational > & x, quoted<rational > & y)  {return x.value==y.value;}  
  template<typename T> bool is_eqv(T x, T y,typename boost::enable_if<boost::is_arithmetic<T>, T>::type* = 0)  {return same_number(x, y);}
  template<typename T> bool is_eqv(quoted<T> &x, quoted<T> &y ,typename boost::enable_if<boost::is_arithmetic<T>, T>::type* = 0)  {return x.value==y.value;}
  template<typename T> bool is_eqv(quoted<T> &x, T y,typename boost::enable_if<boost::is_arithmetic<T>, T>::type* = 0)  {return x.value==y;}
  template<typename T> bool is_eqv(T x, quoted<T> &y,typename boost::enable_if<boost::is_arithmetic<T>, T>::type* = 0)  {return x==y.value;}
  template<typename T1,typename T2> bool is_eqv(const T1 & x, const T2 & y){return one_thing(x, y);}

  // a tuple, (list 1 "a"), too
  template<typename T> struct list_type : std::integral_constant<bool, uniform_list_type<T>::value || boost::fusion::traits::is_sequence<T>::value> {};
  template<typename A, typename B> bool equal_lists(const A & x, const B & y);
  template<typename A, typename B> bool equal_elements(const A & x, const B & y);
  template<typename K, typename A, typename B> bool equal_entries(const std::unordered_map<K, A> & x, const std::unordered_map<K, B> & y);
  template<typename A, typename B> bool is_equal(const A & x, const B & y){
    if constexpr (number_type<A>::value && number_type<B>::value) return same_number(x, y);
    else if constexpr (text_type<A>::value && text_type<B>::value) return std::string(x) == std::string(y);
    else if constexpr (vector_type<A>::value && vector_type<B>::value) return equal_elements(x, y);
    else if constexpr (list_type<A>::value && list_type<B>::value) return equal_lists(x, y);
    else if constexpr (std::is_same<A, B>::value) return x == y;
    else return false;}
  template<typename T> bool is_equal(const box<T> & x, const box<T> & y){return x.p == y.p || is_equal(*x.p, *y.p);}
  template<typename A, typename B> bool is_equal(const list<A> & x, const list<B> & y){return equal_elements(x, y);}
  template<typename K, typename A, typename B> bool is_equal(const std::unordered_map<K, A> & x, const std::unordered_map<K, B> & y){return equal_entries(x, y);}
  template<typename T> bool is_equal(const quoted<T> &x, const quoted<T> &y) {return is_equal(x.value,y.value);}

  template<typename T> bool is_equal(const quoted<T> &x,const T & y
   				     ,typename boost::enable_if<typename boost::mpl::contains <
				       number_string_types
				       ,T>::type >::type* =0)   {return x.value==y;}
  template<typename T> bool is_equal(const T & x,const quoted<T> &y
   				     ,typename boost::enable_if<typename boost::mpl::contains <
				       number_string_types
				       ,T>::type >::type* =0)  {return x==y.value;}
  template<typename A, typename B> bool equal_elements(const A & x, const B & y){
    if (x.size() != y.size()) return false;
    auto j = y.begin();
    for (auto i = x.begin(); i != x.end(); ++i, ++j) if (!is_equal(*i, *j)) return false;
    return true;}
  template<typename L, typename F> void each_element(const L & l, const F & f){
    if constexpr (uniform_list_type<L>::value) std::for_each(l.begin(), l.end(), f); else boost::fusion::for_each(l, f);}
  template<typename A, typename B> bool equal_lists(const A & x, const B & y){
    std::size_t i = 0, n = 0, same = 0;
    each_element(y, [&](const auto &){ ++n; });
    each_element(x, [&](const auto & a){
      std::size_t j = 0;
      each_element(y, [&](const auto & b){ if (i == j++ && is_equal(a, b)) ++same; });
      ++i; });
    return i == n && same == n;}
  template<typename K, typename A, typename B> bool equal_entries(const std::unordered_map<K, A> & x, const std::unordered_map<K, B> & y){
    if (x.size() != y.size()) return false;
    for (const auto & e : x) { auto i = y.find(e.first); if (i == y.end() || !is_equal(e.second, i->second)) return false; }
    return true;}

  ///////variant shrink  begin

  typedef boost::mpl::vector<int,rational,float,double,std::complex<double>  >::type default_type_order;

////////////mpl general util begin

template<typename TypeVec>
struct is_mpl_sequence_single : 
  boost::is_same<
  typename boost::mpl::size<TypeVec>::type
  ,typename boost::mpl::long_<1> >
 {};

template<typename TypeVec>
struct mpl_sequence_if_single_then_element_else_variant : public
  boost::mpl::if_<
  typename is_mpl_sequence_single<TypeVec>::type
  ,
  typename 
  boost::mpl::front<TypeVec>
  ,typename boost::make_variant_over<TypeVec>
  >::type
{};

  template<typename TypeVec,typename IsLess>
  struct max_in_mpl_sequence_given_is_less_lambda : public 
  boost::mpl::fold<
    TypeVec
    ,typename boost::mpl::front<TypeVec>::type
    ,boost::mpl::if_<
       boost::mpl::bind2<IsLess,boost::mpl::_1 , boost::mpl::_2 >
       ,boost::mpl::_2 , boost::mpl::_1 >
    >
  {};

  template<typename TypeVec,typename TypeOrder>
  struct mpl_vector_contains_filter : boost::mpl::filter_view<
    TypeVec
    ,boost::mpl::contains<TypeOrder,boost::mpl::_1>
    >
  {};

  template<typename TypeVec,typename TypeOrder>
  struct mpl_vector_not_contains_filter : boost::mpl::filter_view<
    TypeVec
    ,boost::mpl::not_<boost::mpl::contains<TypeOrder,boost::mpl::_1> >
    >
  {};

////////////mpl general util end

   template<typename T1,typename T2,typename TypeOrder>
   struct is_less_in_orderd_mpl_sequence :
     boost::is_same <
     typename boost::mpl::find<      
      typename  boost::mpl::iterator_range<
	typename boost::mpl::find<TypeOrder,T2>::type , 
	typename boost::mpl::end<TypeOrder>::type
	>::type , 
      T1 >::type, 
    typename boost::mpl::end<TypeOrder>::type >
  {};

  typedef boost::mpl::lambda<is_less_in_orderd_mpl_sequence<boost::mpl::_1 , boost::mpl::_2 , default_type_order> >::type is_less_over_default_type_order_mpl_lambda;

  template<typename T1,typename TBase,typename TypeOrder>
   struct is_generalizable_to_using_generaize_order_sequence :
     boost::mpl::if_<
     typename 
     boost::mpl::contains<TypeOrder,T1>::type
     ,
     typename
     boost::mpl::if_<
	typename 
	boost::mpl::contains<TypeOrder,TBase>::type
	,
	is_less_in_orderd_mpl_sequence<T1,TBase,TypeOrder>
	,
	boost::mpl::false_
	>::type
     ,
     boost::mpl::false_
     > ::type
  {};

template<typename TypeOrder>
struct generate_mpl_lambda_is_generalizable_to_from_type_order_sequence
{ typedef typename boost::mpl::lambda<is_generalizable_to_using_generaize_order_sequence<boost::mpl::_1 , boost::mpl::_2 , TypeOrder> >::type type;
};

typedef generate_mpl_lambda_is_generalizable_to_from_type_order_sequence<default_type_order>::type is_generalizable_using_default_type_order_mpl_lambda;

template<typename TypeVec,typename TypeBase,typename IsGeneralizable>
  struct generalize_type_sequence_to_base : 
  boost::mpl::transform<
    TypeVec
    ,boost::mpl::if_<
       boost::mpl::bind2<IsGeneralizable,boost::mpl::_1 , TypeBase >
       ,TypeBase
       ,boost::mpl::_1>
   >
  {};

template<typename TypeVec,typename IsGeneralizable>
struct generaize_type_sequence_using_is_generalizable_to : 
  boost::mpl::fold<
  TypeVec
  ,TypeVec
  ,
  generalize_type_sequence_to_base<boost::mpl::_1,boost::mpl::_2,IsGeneralizable >
  >::type
{};

template<typename TypeVec,typename IsGeneralizable=is_generalizable_using_default_type_order_mpl_lambda >
struct make_variant_shrink_over : public
mpl_sequence_if_single_then_element_else_variant<
  typename 
  boost::mpl::unique<
    typename 
    generaize_type_sequence_using_is_generalizable_to<TypeVec,IsGeneralizable>::type
    ,boost::is_same<boost::mpl::_1,boost::mpl::_2>
    >::type
  >
  {};

template < BOOST_VARIANT_ENUM_PARAMS(typename T) >
typename max_in_mpl_sequence_given_is_less_lambda<
  typename 
  boost::variant< BOOST_VARIANT_ENUM_PARAMS(T) >::types
  ,is_generalizable_using_default_type_order_mpl_lambda>::type 
get_number(boost::variant< BOOST_VARIANT_ENUM_PARAMS(T) >& x)
{
  return boost::get<
    typename max_in_mpl_sequence_given_is_less_lambda<
      typename 
      boost::variant< BOOST_VARIANT_ENUM_PARAMS(T) >::types
      ,is_generalizable_using_default_type_order_mpl_lambda>::type
    >(x);  
}

template<typename T>
T & get_number(boost::optional<T &> x) {  return *x;}

template<typename T>
T & get_number(boost::optional<const T &> x) {  return *x;}

template<typename T>
T  get_number(boost::optional<T > x) {  return *x;}

template<typename T>
T get_number(T x)
{ 
  return x;
}

template<typename T> boost::optional<T &> 
optional_attach(T &x) { boost::optional<T &> y(x); return y; }

template<typename T> boost::optional<T &>  
optional_attach(const T &x) 
{ boost::optional<T &> y(const_cast<T &>(x)); return y; }

  ///////variant shrink end

}

// A promise is one thing under all its names: its copies -- in a closure,
// in the copy of a vector -- have one state, and the body runs once.
// What the body holds is let go when it has run.
template<typename F,typename ResultType>
  struct promise
  {
    typedef ResultType result_type;
    struct state { std::optional<F> f; result_type result; int running; bool done; };
    std::shared_ptr<state> s;
    promise(const F & f):s(std::make_shared<state>(state{f,result_type(),0,false})){}
    result_type operator()() const {
      if(s->done) return s->result;
      std::shared_ptr<state> p(s);	// the body may take this name away
      ++p->running;
      result_type r=(*p->f)();
      if(!p->done){ p->result=std::move(r); p->done=true; }	// else forced from inside: that value stays
      if(--p->running==0) p->f.reset();
      return p->result;
    }
};

template<typename F> auto make_promise(F f) -> promise<F,decltype(f())>{return promise<F,decltype(f())>(f);}

template<typename F> promise<boost::function<F>,typename boost::function<F>::result_type> make_promise(boost::function<F> &f){  return promise<boost::function<F>,typename boost::function<F>::result_type>(f);}

// The const overload is for what can be called only when it is not const;
// the copy has the promise's state.
template<typename PromiseType>
auto force(PromiseType & promise) -> decltype(promise())
{
  return promise();
}
template<typename PromiseType>
auto force(const PromiseType & promise) -> decltype(PromiseType(promise)())
{
  PromiseType copy(promise);
  return copy();
}

//////////////////////////////////////////////////////////////////////////
// Delayed streams as a nominal type whose recursion is erased through
// std::function. Expanding the type structurally yields an infinite type and
// the occurs check rejects it; naming it lets unification compare element
// types in a single step, so inference terminates.
namespace scm2cpp {

  template<typename T> struct stream_cell {
    typedef T value_type;
    T head;
    std::function<stream_cell<T>()> tail;
    stream_cell(){}
    stream_cell(const T& h, const std::function<stream_cell<T>()>& t)
      : head(h), tail(t) {}
  };

  // Corresponds to (cons a (delay b)); wraps b without evaluating it.  Of
  // what the stream is, its rest says: a may be an int where they are 64 bits.
  template<typename T, typename F>
  auto make_stream(const T& h, F f) -> decltype(f()) {
    return decltype(f())(h, f);
  }

  // '() where a stream may stand is the end of one, a cell without a tail.
  template<typename T> bool is_null(const stream_cell<T>& s) { return !s.tail; }
  template<typename T> bool is_pair(const stream_cell<T>& s) { return bool(s.tail); }

  template<typename T> T car(const stream_cell<T>& s) { return s.head; }
  template<typename T> std::function<stream_cell<T>()> cdr(const stream_cell<T>& s) { return s.tail; }

}

//////////////////////////////////////////////////////////////////////////
#endif // SCM2CPP_MINIMAL

// An n-dimensional summed-area table.  Built once over a flat row-major
// array, it answers the sum over any axis-aligned box in O(2^n) additions
// by inclusion-exclusion, instead of O(volume) by looping.  The table is a
// representation an inferencer may choose for an array whose only reads
// are box sums; the choice is valid only if every write precedes the
// first query, which build() makes explicit.
namespace scm2cpp {

  // A (vector e ...) literal: the arity is the array's extent, so the
  // whole thing is one fixed-size value. Elements are cast to the first
  // element's type, mirroring the inference rule that types the literal
  // from its first element.
  template<typename T>
  inline std::array<T, 1> make_array(T e0)
  { std::array<T, 1> a = {{ e0 }}; return a; }
  template<typename T, typename... Es>
  inline std::array<T, 1 + sizeof...(Es)> make_array(T e0, Es... es)
  { std::array<T, 1 + sizeof...(Es)> a = {{ e0, static_cast<T>(es)... }}; return a; }

  // (make-vector N v) with a literal extent: one fixed-size value with
  // every element v.  What boost::assign::list_of used to spell.
  template<typename T, std::size_t N>
  inline std::array<T, N> filled_array(T v)
  { std::array<T, N> a; a.fill(v); return a; }

  // A run-time length vector of booleans, one byte an element.
  // std::vector<bool> packs its elements into words: threads writing
  // different elements would write the same word, and there is no bool*
  // for a view to hold.
  struct bool_vector {
    struct cell { bool v; };
    typedef bool value_type;
    std::vector<cell> c;
    bool_vector() {}
    explicit bool_vector(std::size_t n, bool v = false) : c(n, cell{v}) {}
    bool_vector(const bool* b, const bool* e) { for (; b != e; ++b) c.push_back(cell{*b}); }
    bool& operator[](std::size_t i) { return c[i].v; }
    const bool& operator[](std::size_t i) const { return c[i].v; }
    std::size_t size() const { return c.size(); }
    bool* data() { return reinterpret_cast<bool*>(c.data()); }
    const bool* data() const { return reinterpret_cast<const bool*>(c.data()); }
    bool* begin() { return data(); }
    bool* end() { return data() + size(); }
    const bool* begin() const { return data(); }
    const bool* end() const { return data() + size(); }
  };

  // Dynamic-extent array parameters as views.  A span is one pointer:
  // host code converts to it implicitly from std::vector or std::array,
  // device code from a raw device pointer, and the callee indexes it
  // the same either way.  Writes go to the caller's memory -- what the
  // reference parameter meant, without the container crossing into
  // device code.  The generated subset never resizes a parameter, so a
  // pointer and a length are the whole interface.
  // n is the length when the span was made from a container (or given
  // one), 0 when only a pointer was: a function that asks for it -- by
  // size(), a copy, a loop over all of the elements -- must not get a bare
  // pointer.  (A C entry of -M passes the length to those that may.)  The
  // --cuda back end needs it for every array, to copy the elements.
  template<typename C> struct ref;	// below
  template<typename T> struct span {
    T* p;
    std::size_t n;
    SCM2CPP_FN span(T* p) : p(p), n(0) {}
    SCM2CPP_FN span(T* p, std::size_t n) : p(p), n(n) {}
    span(std::vector<T>& v) : p(v.data()), n(v.size()) {}
    span(bool_vector& v) : p(v.data()), n(v.size()) {}
    template<std::size_t N> span(std::array<T, N>& a) : p(a.data()), n(N) {}
    template<class C> span(const ref<C>& r) : p(r.data()), n(r.size()) {}
    SCM2CPP_FN T& operator[](std::size_t i) const { return p[i]; }
    T* data() const { return p; }
    std::size_t size() const { return n; }
    T* begin() const { return p; }
    T* end() const { return p + n; }
  };
  template<typename T> struct cspan {
    const T* p;
    std::size_t n;
    SCM2CPP_FN cspan(const T* p) : p(p), n(0) {}
    SCM2CPP_FN cspan(const T* p, std::size_t n) : p(p), n(n) {}
    cspan(span<T> s) : p(s.p), n(s.n) {}
    cspan(const std::vector<T>& v) : p(v.data()), n(v.size()) {}
    cspan(const bool_vector& v) : p(v.data()), n(v.size()) {}
    template<std::size_t N> cspan(const std::array<T, N>& a) : p(a.data()), n(N) {}
    template<class C> cspan(const ref<C>& r) : p(r.data()), n(r.size()) {}
    SCM2CPP_FN const T& operator[](std::size_t i) const { return p[i]; }
    const T* data() const { return p; }
    std::size_t size() const { return n; }
    const T* begin() const { return p; }
    const T* end() const { return p + n; }
  };
  // What a span is to a std::vector, for an array of constant length, and
  // for one use: a loop's variable that is one array after another,
  // (do ((cur a nxt) (nxt b cur)) ..).  Assigning a ref names another
  // array, where assigning a reference would copy into the first.
  template<typename C> struct ref {
    C* p;
    ref(C& c) : p(&c) {}
    template<class D> ref(const ref<D>& r) : p(r.p) {}	// one to write through, to one that only reads
    operator C&() const { return *p; }
    auto operator[](std::size_t i) const -> decltype((*p)[i]) { return (*p)[i]; }
    auto data() const -> decltype(p->data()) { return p->data(); }
    std::size_t size() const { return p->size(); }
    auto begin() const -> decltype(p->begin()) { return p->begin(); }
    auto end() const -> decltype(p->end()) { return p->end(); }
  };
  // The vector such a view shows, copied, where the program wants a value
  // of its own: what a function returns, a slot of another vector.  And
  // (vector-copy v) of any other: a new one, where v alone would be taken
  // by reference.
  template<typename C> C copied(const C& c) { return c; }
  template<typename T> std::vector<T> copied(span<T> s) { return std::vector<T>(s.begin(), s.end()); }
  template<typename T> std::vector<T> copied(cspan<T> s) { return std::vector<T>(s.begin(), s.end()); }
  inline bool_vector copied(span<bool> s) { return bool_vector(s.begin(), s.end()); }
  inline bool_vector copied(cspan<bool> s) { return bool_vector(s.begin(), s.end()); }
  template<typename C> typename std::remove_const<C>::type copied(ref<C> r) { return *r.p; }

  // A memo for a pure call: (memo-call M E KEY ...) is
  //   memo_get(M, memo_key().add(KEY)..., [&]() { return E; })
  // M a hash table from the key's bytes to E's value (the translator's
  // (make-hash), an std::unordered_map<std::string, V>), so E runs once
  // per distinct key.  A number is in the key by the bytes of its value, so
  // 0.0 and -0.0 are different keys (a miss, never a wrong hit); a string,
  // a list or an array by its length and what it holds; and, through
  // add_range, the first N elements of an array -- the index set a
  // gather read, say.  Anything else, a function, a table, a vector in a
  // box, has only an address to go by, where another may be by the next
  // call: nothing is kept then, and E runs every time.
  template<typename T, typename = void> struct has_elements : std::false_type {};
  template<typename T> struct has_elements<T, decltype(void(std::declval<const T&>().size()),
                                                       void(*std::declval<const T&>().begin()))> : std::true_type {};
  struct memo_key {
    std::string b; bool told = true; // does B tell two keys apart?
    template<typename T> memo_key& add(const T& v) {
      if constexpr (std::is_arithmetic<T>::value) b.append(reinterpret_cast<const char*>(&v), sizeof(T));
      else if constexpr (has_elements<T>::value) { add(v.size()); for (const auto& x : v) add(x); }
#ifndef SCM2CPP_MINIMAL
      else if constexpr (std::is_same<T, symbol>::value) add(v.h);
      else if constexpr (boost::fusion::traits::is_sequence<T>::value) boost::fusion::for_each(v, [this](const auto& x) { add(x); });
#endif
      else told = false;
      return *this;
    }
    template<typename V> memo_key& add_range(const V& v, long n) {
      add(n);
      for (long i = 0; i < n; ++i) add(v[i]);
      return *this;
    }
  };
  template<typename M, typename F>
  inline typename M::mapped_type memo_get(M& m, const memo_key& k, F f) {
    if (!k.told) return f();
    auto it = m.find(k.b);
    if (it != m.end()) return it->second;
    typename M::mapped_type v = f();
    m.emplace(k.b, v);
    return v;
  }

  template<typename T, int N> struct integral_image {
    std::vector<T> table;      // padded with a zero border: dim[k]+1 per axis
    int dim[N];                // extents of the source array
    int stride[N];             // strides of the padded table, innermost last

    integral_image() { for (int k = 0; k < N; ++k) { dim[k] = 0; stride[k] = 0; } }

    // src is the flat row-major source; dims its extents, slowest axis first.
    template<typename Src>
    void build(const Src& src, const int (&dims)[N]) {
      std::size_t total = 1;
      for (int k = N; k-- > 0; ) {
        dim[k] = dims[k];
        stride[k] = int(total);
        total *= std::size_t(dims[k] + 1);
      }
      table.assign(total, T(0));
      // Fill: table[i0+1,..] = src[i0,..], then prefix-sum along each axis.
      std::size_t count = 1;
      for (int k = 0; k < N; ++k) count *= std::size_t(dim[k]);
      for (std::size_t s = 0; s < count; ++s) {
        std::size_t rem = s, t = 0;
        for (int k = N; k-- > 0; ) {
          int i = int(rem % std::size_t(dim[k])); rem /= std::size_t(dim[k]);
          t += std::size_t(i + 1) * std::size_t(stride[k]);
        }
        table[t] = src[s];
      }
      for (int k = 0; k < N; ++k)
        for (std::size_t t = 0; t < total; ++t)
          if (int(t / std::size_t(stride[k])) % (dim[k] + 1) != 0)
            table[t] += table[t - std::size_t(stride[k])];
    }

    // Sum of the source over the closed box [lo[k], hi[k]] on every axis.
    T query(const int (&lo)[N], const int (&hi)[N]) const {
      T acc = T(0);
      for (unsigned corner = 0; corner < (1u << N); ++corner) {
        std::size_t t = 0; int sign = 1;
        for (int k = 0; k < N; ++k) {
          int edge = (corner >> k) & 1 ? lo[k] : hi[k] + 1;   // 0..dim[k]
          if ((corner >> k) & 1) sign = -sign;
          t += std::size_t(edge) * std::size_t(stride[k]);
        }
        acc += sign > 0 ? table[t] : T(0) - table[t];
      }
      return acc;
    }

    // The two-dimensional case, spelled out for the generated code.
    T query2(int i0, int i1, int j0, int j1) const {
      const int lo[2] = { i0, j0 }, hi[2] = { i1, j1 };
      return query(lo, hi);
    }
  };


  // Operator tags for monoid_table: the fold's operation as a type, so
  // the loop bodies inline with no function-pointer indirection.
  template<typename T> struct mt_add { static T op(T a, T b) { return a + b; } };
  template<typename T> struct mt_mul { static T op(T a, T b) { return a * b; } };
  template<typename T> struct mt_min { static T op(T a, T b) { return min2(a, b); } };
  template<typename T> struct mt_max { static T op(T a, T b) { return max2(a, b); } };

  // The integral image generalised to a commutative monoid: the same
  // padded table, the borders holding the identity instead of zero, the
  // axis scans folding with OP. What is answerable shrinks with the
  // structure: prefix() reads an origin-anchored box straight out of the
  // table and needs nothing but associativity and an identity, which is
  // why -I can take any catalogued operator through here; the
  // inclusion-exclusion query of integral_image needs subtraction and
  // stays with the additive group.
  template<typename T, int N, typename OP> struct monoid_table {
    std::vector<T> table;
    int dim[N];
    int stride[N];

    monoid_table() { for (int k = 0; k < N; ++k) { dim[k] = 0; stride[k] = 0; } }

    template<typename Src>
    void build(const Src& src, const int (&dims)[N], T id) {
      std::size_t total = 1;
      for (int k = N; k-- > 0; ) {
        dim[k] = dims[k];
        stride[k] = int(total);
        total *= std::size_t(dims[k] + 1);
      }
      table.assign(total, id);
      std::size_t count = 1;
      for (int k = 0; k < N; ++k) count *= std::size_t(dim[k]);
      for (std::size_t s = 0; s < count; ++s) {
        std::size_t rem = s, t = 0;
        for (int k = N; k-- > 0; ) {
          int i = int(rem % std::size_t(dim[k])); rem /= std::size_t(dim[k]);
          t += std::size_t(i + 1) * std::size_t(stride[k]);
        }
        table[t] = src[s];
      }
      for (int k = 0; k < N; ++k)
        for (std::size_t t = 0; t < total; ++t)
          if (int(t / std::size_t(stride[k])) % (dim[k] + 1) != 0)
            table[t] = OP::op(table[t - std::size_t(stride[k])], table[t]);
    }

    // The fold of the source over the origin-anchored box [0, hi[k]] on
    // every axis: one table read, no inverse anywhere.
    T prefix(const int (&hi)[N]) const {
      std::size_t t = 0;
      for (int k = 0; k < N; ++k)
        t += std::size_t(hi[k] + 1) * std::size_t(stride[k]);
      return table[t];
    }
  };

  // (integral-image v n m) in the generated code: build a rank-2 table.
  template<typename T, typename Src>
  integral_image<T,2> make_integral_image2(const Src& src, int n, int m) {
    integral_image<T,2> ii;
    const int dims[2] = { n, m };
    ii.build(src, dims);
    return ii;
  }

}

#endif

//Copyright (C) 2011-2026  Hirotaka Niitsuma
//
//This header is part of Scm2Cpp and is distributed under the MIT License.
//See the LICENSE file in the project root for the full text.
//
//Note: this header is included into the C++ that Scm2Cpp generates, and so
//becomes part of the user's program. The MIT terms were chosen so that this
//imposes no obligation on that program beyond preserving this notice.
