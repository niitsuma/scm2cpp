// The products of the array algebra without a library: what the ops of
// bindings/loops-binding.scm expand to, under --derive where neither --blas
// nor --cublas names one.
//
// Every array is a flat row-major container of numbers, y one of doubles.  An
// element of a product is the sum of its k terms, added up one after the other
// from 0.0 on, as the nest of loops does it that array-macros.scm writes for
// the same product: it is the same number, to the last digit, whatever the
// machine has and however many threads there are.
//
// (Where the compiler may not put a product and a sum into one operation, that
// is: -ffp-contract=off, which also makes the nest itself the same on every
// machine.)
//
// What is different is how many sums are on their way at a time.  One by
// itself is as slow as its additions, each of which waits for the one before.
// Here six vectors of sums, a stretch of a row of y, go over the terms
// together (add_terms).  What they read of b has been put side by side before:
// the WIDTH columns of that stretch, for DEPTH terms, which is as much as the
// nearest cache holds; every row of y takes them from there.
//
// Compiled with OpenMP, a large product is shared among the threads.
#ifndef SCM2CPP_LOOPS_HPP
#define SCM2CPP_LOOPS_HPP

#include "scm2cpp.hpp"
#include <algorithm>
#include <cstddef>
#include <type_traits>
#include <vector>

#ifdef _OPENMP
#define SCM2CPP_THREADS(...) _Pragma(#__VA_ARGS__)
#else
#define SCM2CPP_THREADS(...)
#endif

namespace scm2cpp {
namespace loops {

typedef std::ptrdiff_t index;

// A vector of doubles, as wide as the machine has them, at any address.
#if defined(__AVX512F__)
enum { lane = 8 };
#elif defined(__AVX__)
enum { lane = 4 };
#else
enum { lane = 2 };
#endif
#ifdef __GNUC__
typedef double doubles __attribute__((vector_size(lane * sizeof(double)), aligned(sizeof(double)), may_alias));
#else
struct doubles { double at[lane]; };
inline doubles operator*(double x, const doubles& a) { doubles r; for (int j = 0; j < lane; ++j) r.at[j] = x * a.at[j]; return r; }
inline void operator+=(doubles& a, const doubles& b) { for (int j = 0; j < lane; ++j) a.at[j] += b.at[j]; }
#endif

enum { width = 6 * lane,          // columns of y at a time
       depth = 3072 / width,      // terms at a time: 24 kilobytes of b
       few = 1000,                // so few terms in all are not worth a copy
       many = 1000000 };          // so many are worth the threads

// What a product reads of an operand: the lines, rows of op(a) or columns of
// op(b), each with its terms, which may have weights.
template <class T, class W = double>
struct lines {
  const T* at;
  index line, term;               // from one to the next
  const W* weight;
  double operator()(index i, index l) const
  {
    const double x = at[i * line + l * term];
    return weight ? x * weight[l] : x;
  }
  lines from(index i) const { return {at + i * line, line, term, weight}; }
};

// y[j] += x[l] b[l][j] for l = 0, 1, .. below SIZE; j goes over V vectors
template <int V>
inline void add_terms(double* y, const double* x, const double* b, index size)
{
  doubles s[V];
#pragma GCC unroll 6
  for (int v = 0; v < V; ++v) s[v] = reinterpret_cast<const doubles*>(y)[v];
  for (index l = 0; l < size; ++l, b += V * lane)
#pragma GCC unroll 6
    for (int v = 0; v < V; ++v) s[v] += x[l] * reinterpret_cast<const doubles*>(b)[v];
#pragma GCC unroll 6
  for (int v = 0; v < V; ++v) reinterpret_cast<doubles*>(y)[v] = s[v];
}
inline void add_terms(double* y, const double* x, const double* b, index size, index vectors)
{
  switch (vectors) {
    case 1: return add_terms<1>(y, x, b, size);
    case 2: return add_terms<2>(y, x, b, size);
    case 3: return add_terms<3>(y, x, b, size);
    case 4: return add_terms<4>(y, x, b, size);
    case 5: return add_terms<5>(y, x, b, size);
    default: return add_terms<6>(y, x, b, size);
  }
}

// To y (m x n), a block of a matrix whose rows are STRIDE apart, the sums over
// l < k of a(i, l) b(j, l); UPPER: what is below the diagonal is not asked for.
template <class A, class B>
void add_block(double* y, index stride, const A& a, const B& b, index m, index n, index k, bool upper)
{
  const index most = std::min<index>(depth, k);
  std::vector<double> left(m * most);
  alignas(64) double right[width * depth];
  for (index from = 0; from < k; from += most) {
    const index size = std::min(most, k - from);
    for (index i = 0; i < m; ++i)
      for (index l = 0; l < size; ++l) left[i * size + l] = a(i, from + l);
    for (index first = 0; first < n; first += width) {
      const index columns = std::min<index>(width, n - first), vectors = (columns + lane - 1) / lane, across = vectors * lane;
      for (index l = 0; l < size; ++l)
        for (index j = 0; j < across; ++j) right[l * across + j] = j < columns ? b(first + j, from + l) : 0.0;
      for (index i = 0; i < (upper ? std::min(m, first + columns) : m); ++i) {
        double *at = y + i * stride + first, some[width] = {};
        if (columns == across) add_terms(at, &left[i * size], right, size, vectors);
        else {
          std::copy(at, at + columns, some);
          add_terms(some, &left[i * size], right, size, vectors);
          std::copy(some, some + columns, at);
        }
      }
    }
  }
}

// To y (m x n) the same sums, by blocks of so many rows and columns that what is
// read and written of them stays in a cache: for one thread the large one, for
// several, which take the blocks in turn and make copies of their own, its own.
template <class A, class B>
void add_blocks(double* y, const A& a, const B& b, index m, index n, index k, bool upper)
{
  index side = 480;
#ifdef _OPENMP
  const bool shared = m * n * k > many && omp_team() > 1;
  if (shared) side = 96;
#endif
  SCM2CPP_THREADS(omp parallel for collapse(2) schedule(dynamic) num_threads(omp_team()) if (shared))
  for (index i = 0; i < m; i += side)
    for (index j = 0; j < n; j += side)
      if (!upper || i <= j)
        add_block(y + i * n + j, n, a.from(i), b.from(j), std::min(side, m - i), std::min(side, n - j), k, upper && i == j);
}

// To y (m) the sums over l < k of a(i, l) v(0, l).
template <class A, class V>
void add_vector(double* y, const A& a, const V& v, index m, index k)
{
  enum { stretch = 2048, rows = 4 };
  if (a.line == 1) {              // the terms are rows: v(0, l) times each is added, to a stretch of y that stays in the cache
    SCM2CPP_THREADS(omp parallel for num_threads(omp_team()) if (m * k > many))
    for (index from = 0; from < m; from += stretch)
      for (index l = 0; l < k; ++l) {
        const double x = v(0, l);
        for (index i = from; i < std::min<index>(m, from + stretch); ++i) y[i] += a(i, l) * x;
      }
  }
  else {                          // four sums at a time
    SCM2CPP_THREADS(omp parallel for num_threads(omp_team()) if (m * k > many))
    for (index from = 0; from < m; from += rows) {
      const index size = std::min<index>(rows, m - from);
      double s[rows] = {};
      for (index l = 0; l < k; ++l) {
        const double x = v(0, l);
        if (size == rows) { s[0] += a(from, l) * x; s[1] += a(from + 1, l) * x; s[2] += a(from + 2, l) * x; s[3] += a(from + 3, l) * x; }
        else for (index r = 0; r < size; ++r) s[r] += a(from + r, l) * x;
      }
      for (index r = 0; r < size; ++r) y[from + r] += s[r];
    }
  }
}

// To y (m x n), which is 0, the same sums, in the way that suits the shape.
template <class A, class B>
void add_product(double* y, const A& a, const B& b, index m, index n, index k, bool upper)
{
  if (n == 1) add_vector(y, a, b, m, k);
  else if (m == 1) add_vector(y, b, a, n, k);
  else if (n < width && n < m) {  // the longer side goes across the vectors
    std::vector<double> turned(n * m);
    add_blocks(turned.data(), b, a, n, m, k, false);
    for (index i = 0; i < m; ++i)
      for (index j = 0; j < n; ++j) y[i * n + j] = turned[j * m + i];
  }
  else add_blocks(y, a, b, m, n, k, upper);
}

// y (m x n) = alpha S + beta y, S the sums over l < k of a(i, l) b(j, l).
// MIRRORED: S is symmetric, and one half of it is made for both.
template <class A, class B>
void product(double* y, double alpha, double beta, const A& a, const B& b, index m, index n, index k, bool mirrored)
{
  if (m * n * k <= few || m < 0) { // (loops up to a number below 0 have no round)
    const auto put = [=](double& cell, double s) { cell = beta == 0.0 ? alpha * s : alpha * s + beta * cell; };
    for (index i = 0; i < m; ++i)
      for (index j = mirrored ? i : 0; j < n; ++j) {
        double s = 0.0;
        for (index l = 0; l < k; ++l) s += a(i, l) * b(j, l);
        put(y[i * n + j], s);
        if (mirrored && i != j) put(y[j * n + i], s);
      }
    return;
  }
  std::vector<double> apart(beta == 0.0 ? 0 : m * n);
  double* sums = beta == 0.0 ? y : apart.data();
  std::fill(sums, sums + m * n, 0.0);
  add_product(sums, a, b, m, n, k, mirrored);
  if (mirrored)
    for (index i = 1; i < m; ++i)
      for (index j = 0; j < i; ++j) sums[i * n + j] = sums[j * n + i];
  if (alpha != 1.0 || beta != 0.0)
    for (index i = 0; i < m * n; ++i) y[i] = beta == 0.0 ? alpha * sums[i] : alpha * sums[i] + beta * y[i];
}

// The elements of an array from AT on, or nothing where it has none.
template <class A>
auto start(A& a, index size, index at = 0) -> decltype(&a[0]) { return size > 0 ? &a[at] : nullptr; }
// An operand with M lines of K terms, which is stored as K rows of M where TURNED.
template <class T, class W = double>
lines<T, W> operand(const T* at, bool turned, index m, index k, const W* weight = nullptr)
{ return {at, turned ? 1 : k, turned ? m : 1, weight}; }

// y (m x n) = alpha op(a) op(b) + beta y: TA says that a is stored k x m, op(a)
// its transpose, TB that b is stored n x k
template <class Y, class A, class B>
inline void gemm(Y& y, const A& a, const B& b, double alpha, double beta, int ta, int tb, index m, index n, index k)
{
  product(start(y, m * n), alpha, beta, operand(start(a, m * k), ta, m, k), operand(start(b, n * k), !tb, n, k), m, n, k, false);
}

// y (m) = alpha op(a) v + beta y
template <class Y, class A, class V>
inline void gemv(Y& y, const A& a, const V& v, double alpha, double beta, int ta, index m, index k)
{
  product(start(y, m), alpha, beta, operand(start(a, m * k), ta, m, k), operand(start(v, k), false, 1, k), m, 1, k, false);
}

// y (m x m) = alpha op(a) op(a)^T + beta y
template <class Y, class A>
inline void syrk(Y& y, const A& a, double alpha, double beta, int ta, index m, index k)
{
  const auto x = operand(start(a, m * k), ta, m, k);
  product(start(y, m * m), alpha, beta, x, x, m, m, k, true);
}

// y (m x n) = alpha op(a) diag(w) op(b) + beta y
template <class Y, class A, class W, class B>
inline void gemm_weighted(Y& y, const A& a, const W& w, const B& b, double alpha, double beta, int ta, int tb, index m, index n, index k)
{
  product(start(y, m * n), alpha, beta, operand(start(a, m * k), ta, m, k, start(w, k)), operand(start(b, n * k), !tb, n, k), m, n, k, false);
}

// y (m x m) = alpha op(a) diag(w) op(a)^T + beta y
template <class Y, class A, class W>
inline void syrk_weighted(Y& y, const A& a, const W& w, double alpha, double beta, int ta, index m, index k)
{
  product(start(y, m * m), alpha, beta, operand(start(a, m * k), ta, m, k, start(w, k)), operand(start(a, m * k), ta, m, k), m, m, k, true);
}

// batch times the first, for matrices that follow each other in y, a and b
template <class Y, class A, class B>
inline void gemm_batched(Y& y, const A& a, const B& b, double alpha, double beta, int ta, int tb, index m, index n, index k, index batch)
{
  for (index q = 0; q < batch; ++q)
    product(start(y, m * n, q * m * n), alpha, beta, operand(start(a, m * k, q * m * k), ta, m, k),
            operand(start(b, n * k, q * n * k), !tb, n, k), m, n, k, false);
}

}  // namespace loops
}  // namespace scm2cpp
#undef SCM2CPP_THREADS

#endif
