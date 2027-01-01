// The device back end of --cuda: arrays that live on the device across
// statements, the kernels the translator emits for parallel loops, and
// the products of the array algebra on those device arrays.
//
// Every host array a device statement touches gets a mirror: a device
// buffer of the same length and two flags, host_ok and dev_ok, saying
// which side holds the current values.  The translator brackets each
// statement:
//
//   a device statement (a kernel launch, a product) takes dev(v) for
//   every array it uses -- uploading only when dev_ok is false -- and
//   marks the arrays it writes with wrote_dev(v) (host_ok false);
//
//   a host statement first calls need_host(v) for the arrays it uses --
//   downloading only when host_ok is false -- and then wrote_host(v) for
//   the arrays it may write (dev_ok false).
//
// So an array the host never touches between device statements stays on
// the device, and one only the host uses never goes there.  Where a
// device statement runs in the middle of a host one -- a function called
// in an expression -- then(value, sync) hands its value on after sync()
// has made the host copies good again.  A fresh
// allocation calls fresh(v), which drops a mirror left at the same
// address by an array that no longer exists; argument(e) does so for an
// array made in the argument list of a call.  One that is put into a row, a
// table or a variable is marked right there, wrote_host(m[0] = v), where the
// marks of its statement do not come after it; one that is put into a list, or
// into a box, where the node or the box is made.  end_call() -- at the
// return of every extern "C" entry -- forgets what the host has not
// seen and frees every mirror; the caller may change its arrays before
// the next call, and nothing survives it.  (The wrapper first brings back
// the caller's arrays and the top-level ones with need_host; end_call
// itself copies nothing.)
//
// Compile with nvcc; link with -lcublas.
#ifndef SCM2CPP_CUDA_HPP
#define SCM2CPP_CUDA_HPP

#include <cublas_v2.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <type_traits>
#include <unordered_map>
#include <utility>
#include <vector>

namespace scm2cpp {
template <class T> struct box;	// scm2cpp.hpp
template <class T> class list;
namespace cu {

inline void check(cudaError_t e, const char* what) {
  if (e != cudaSuccess) {
    std::fprintf(stderr, "scm2cpp-cuda: %s: %s\n", what, cudaGetErrorString(e));
    std::abort();
  }
}
inline void check_blas(cublasStatus_t s, const char* what) {
  if (s != CUBLAS_STATUS_SUCCESS) {
    std::fprintf(stderr, "scm2cpp-cuda: %s: status %d\n", what, (int)s);
    std::abort();
  }
}

// SCM2CPP_CUDA_DEBUG=1: every launch synchronised and checked, every
// transfer reported, on stderr
inline bool debug() {
  static int d = -1;
  if (d < 0) d = std::getenv("SCM2CPP_CUDA_DEBUG") ? 1 : 0;
  return d == 1;
}

inline cublasHandle_t handle() {
  static cublasHandle_t h = 0;
  if (!h) check_blas(cublasCreate(&h), "cublasCreate");
  return h;
}

struct mirror {
  void* d;
  size_t bytes;
  bool host_ok, dev_ok;
};

inline std::unordered_map<const void*, mirror>& registry() {
  static std::unordered_map<const void*, mirror> r;
  return r;
}

// The arrays that have a mirror are those of numbers.  An array, list or
// hash table of arrays (is_range), or a box with one in it, has none of its own: what
// the host needs of it, it needs of every array in it (one handed to a
// function is a device array there).  Anything else a statement mentions is
// passed over.  each_element: the elements of a list that have a type each;
// scm2cpp.hpp, which has such lists, has the one that an int suits better.
template <class V, class = void>
struct is_array : std::false_type {};
template <class V>
struct is_array<V, std::void_t<decltype(std::declval<V&>().size()),
                               typename std::enable_if<std::is_arithmetic<typename std::decay<
                                   decltype(*std::declval<V&>().data())>::type>::value>::type>>
    : std::true_type {};
template <class V, class = void>
struct is_range : std::false_type {};
template <class V>
struct is_range<V, std::void_t<decltype(*std::declval<V&>().begin()),
                               decltype(std::declval<V&>().end())>>
    : std::integral_constant<bool, !std::is_arithmetic<typename std::decay<
                                       decltype(*std::declval<V&>().begin())>::type>::value> {};

template <class V, class F>
inline void each_element(V&, F, long) {}
template <class V, class F>
inline void each_array(V& v, F f) {
  if constexpr (is_array<V>::value) f(v);
  else if constexpr (is_range<V>::value) for (auto& x : v) each_array(x, f);
  else each_element(v, [&f](auto& x) { each_array(x, f); }, 0);
}
template <class K, class T, class F>  // an entry of a hash table
inline void each_array(std::pair<K, T>& entry, F f) { each_array(entry.second, f); }
template <class K, class T, class F>
inline void each_array(const std::pair<K, T>& entry, F f) { each_array(entry.second, f); }
template <class T, class F>  // what a box has in it
inline void each_array(scm2cpp::box<T>& b, F f) { each_array(*b.p, f); }
template <class T, class F>
inline void each_array(const scm2cpp::box<T>& b, F f) { each_array(*b.p, f); }

template <class V>
inline mirror& entry(V& v) {
  const void* key = (const void*)v.data();
  auto& r = registry();
  auto it = r.find(key);
  size_t bytes = v.size() * sizeof(*v.data());
  if (it != r.end() && it->second.bytes == bytes) return it->second;
  if (it != r.end()) {
    cudaFree(it->second.d);
    r.erase(it);
  }
  mirror m{nullptr, bytes, true, false};
  if (bytes) check(cudaMalloc(&m.d, bytes), "cudaMalloc");
  return r.emplace(key, m).first->second;
}

template <class V>
inline auto dev(V& v) -> typename std::remove_reference<decltype(*v.data())>::type* {
  typedef typename std::remove_reference<decltype(*v.data())>::type T;
  mirror& m = entry(v);
  if (!m.dev_ok) {
    if (debug()) std::fprintf(stderr, "cu: upload %p %zu bytes\n", (const void*)v.data(), m.bytes);
    if (m.bytes)
      check(cudaMemcpy(m.d, (const void*)v.data(), m.bytes, cudaMemcpyHostToDevice), "upload");
    m.dev_ok = true;
  }
  return (T*)m.d;
}

template <class V>
inline void wrote_dev(V& v) {
  mirror& m = entry(v);
  m.dev_ok = true;
  m.host_ok = false;
}

template <class V>
inline void need_host(V& v) {
  each_array(v, [](auto& a) {
    auto it = registry().find((const void*)a.data());
    if (it == registry().end() || it->second.host_ok) return;
    if (debug()) std::fprintf(stderr, "cu: download %p %zu bytes (span %zu)\n", (const void*)a.data(), it->second.bytes, a.size() * sizeof(*a.data()));
    check(cudaMemcpy((void*)a.data(), it->second.d, it->second.bytes, cudaMemcpyDeviceToHost),
          "download");
    it->second.host_ok = true;
  });
}

// An array in a box of which the device has the newest values has not been
// written: the host would have asked for it.  Its box has been put there.
struct written {
  bool in_box;
  template <class A>
  void operator()(A& a) const {
    auto it = registry().find((const void*)a.data());
    if (it == registry().end() || (in_box && !it->second.host_ok)) return;
    it->second.dev_ok = false;
    it->second.host_ok = true;
  }
};
template <class T>
inline void each_array(scm2cpp::box<T>& b, written) { each_array(*b.p, written{true}); }
template <class T>
inline void each_array(const scm2cpp::box<T>& b, written) { each_array(*b.p, written{true}); }
template <class V>
inline void wrote_host(V& v) { each_array(v, written{false}); }

// An array in a box is new when the box is made, and only then: a variable,
// a list or a table that is given the box has an old one.  So is one in a
// list, whose nodes other lists have too.
struct forget {
  template <class A>
  void operator()(A& a) const {
    auto it = registry().find((const void*)a.data());
    if (it == registry().end()) return;
    cudaFree(it->second.d);
    registry().erase(it);
  }
};
template <class T>
inline void each_array(scm2cpp::box<T>&, forget) {}
template <class T>
inline void each_array(const scm2cpp::box<T>&, forget) {}
template <class T>
inline void each_array(scm2cpp::list<T>&, forget) {}
template <class T>
inline void each_array(const scm2cpp::list<T>&, forget) {}
template <class V>
inline void fresh(V& v) { each_array(v, forget()); }

// An argument, handed on as it came: an array made in the argument list
// (it lives to the end of the call's expression) is a fresh one.
template <class T>
inline T&& argument(T&& t) {
  if constexpr (!std::is_lvalue_reference<T>::value) fresh(t);
  return static_cast<T&&>(t);
}
// An array that a statement of the host uses, or writes, and has no name
// for: one that a promise or a function gives.
template <class T>
inline T& on_host(T& v) { need_host(v); wrote_host(v); return v; }
// The value of a device function, handed on once sync() has brought back
// the arrays the rest of the expression uses.
template <class T, class F>
inline T then(T x, F sync) { sync(); return x; }

// Every mirror goes, nothing copied back: the end of one extern "C" call,
// after the wrapper has called need_host on the caller's own arrays (the
// other mirrors belong to arrays that no longer exist, and copying into
// them would write freed memory).
inline void end_call() {
  auto& r = registry();
  for (auto& kv : r) cudaFree(kv.second.d);
  r.clear();
}

// The K sums of a kernel that runs in COUNT threads: of each, a double on the
// device for every block of 256 of them.  The threads of a block add up what
// they have (sum_block), and the host adds up the blocks (sum_of), always in
// the same order.
inline long blocks(long count) { return (count + 255) / 256; }
inline double* sum_slots(int k, long count) {
  static double* d = nullptr;
  static long cap = 0;
  if (k * blocks(count) > cap) {
    if (d) cudaFree(d);
    cap = k * blocks(count);
    check(cudaMalloc(&d, cap * sizeof(double)), "cudaMalloc sums");
  }
  return d;
}
__device__ inline void sum_block(double* sums, int k, double v) {
  __shared__ double part[256];
  __syncthreads();  // what the sum before this one left there has been read
  part[threadIdx.x] = v;
  for (unsigned half = blockDim.x / 2; half > 0; half /= 2) {
    __syncthreads();
    if (threadIdx.x < half) part[threadIdx.x] += part[threadIdx.x + half];
  }
  if (threadIdx.x == 0) sums[k * (long)gridDim.x + blockIdx.x] = part[0];
}
inline double sum_of(const double* sums, int k, long count) {
  static std::vector<double> parts;
  const long n = blocks(count);
  parts.resize(n);
  check(cudaMemcpy(parts.data(), sums + k * n, n * sizeof(double), cudaMemcpyDeviceToHost), "sums read");
  double s = 0.0;
  for (double x : parts) s += x;
  return s;
}

// The same with K doubles, zeroed before a launch, to which each thread adds
// with atomic_add: what kernels translated before sum_slots call.
inline double* reduction_slots(int k) {
  static double* d = nullptr;
  static int cap = 0;
  if (k > cap) {
    if (d) cudaFree(d);
    check(cudaMalloc(&d, k * sizeof(double)), "cudaMalloc reduction");
    cap = k;
  }
  check(cudaMemset(d, 0, k * sizeof(double)), "cudaMemset reduction");
  return d;
}
inline double reduction_value(const double* d, int i) {
  double v;
  check(cudaMemcpy(&v, d + i, sizeof(double), cudaMemcpyDeviceToHost), "reduction read");
  return v;
}

// The atomic sum: the hardware's on sm_60 and later, a
// compare-and-swap loop before that (nvcc's default target is older).
__device__ inline double atomic_add(double* a, double v) {
#if !defined(__CUDA_ARCH__) || __CUDA_ARCH__ >= 600
  return atomicAdd(a, v);
#else
  unsigned long long* p = (unsigned long long*)a;
  unsigned long long old = *p, assumed;
  do {
    assumed = old;
    old = atomicCAS(p, assumed, __double_as_longlong(v + __longlong_as_double(assumed)));
  } while (assumed != old);
  return __longlong_as_double(old);
#endif
}

inline void launched(const char* what) {
  check(cudaGetLastError(), what);
  if (debug()) {
    check(cudaDeviceSynchronize(), what);
    std::fprintf(stderr, "cu: ran %s\n", what);
  }
}

// Below this many iterations a parallel loop runs on the host (the launch
// and the transfer it may force cost more than the loop); SCM2CPP_CUDA_MIN
// overrides it.
inline long min_trip() {
  static long m = -1;
  if (m < 0) {
    const char* s = std::getenv("SCM2CPP_CUDA_MIN");
    m = s ? std::atol(s) : 4096;
  }
  return m;
}

// The products, on device arrays: the same signatures as the cblas back
// end (scm2cpp-blas.hpp), every operand through dev(), the result marked.
// One that has no terms, its summed extent K being 0, or gives none of the
// LEN elements of y, is y = beta y, on the host: cuBLAS takes no leading
// dimension of 0, and no kernel starts for no elements.
template <class Y>
inline bool no_terms(Y& y, double beta, size_t len, int k) {
  if (len > 0 && k > 0) return false;
  if (len > 0 && beta != 1.0) {
    need_host(y);
    for (size_t i = 0; i < len; ++i) y[i] = beta != 0.0 ? beta * y[i] : 0.0;
    wrote_host(y);
  }
  return true;
}
template <class Y, class A, class B>
inline void blas_gemm(Y& y, A& a, B& b, double alpha, double beta, int ta, int tb, int m,
                      int n, int k) {
  if (no_terms(y, beta, (size_t)m * n, k)) return;
  double* dy = beta != 0.0 ? dev(y) : (wrote_dev(y), (double*)entry(y).d);
  check_blas(cublasDgemm(handle(), tb ? CUBLAS_OP_T : CUBLAS_OP_N, ta ? CUBLAS_OP_T : CUBLAS_OP_N,
                         n, m, k, &alpha, dev(b), tb ? k : n, dev(a), ta ? m : k, &beta, dy, n),
             "cublasDgemm");
  wrote_dev(y);
}

template <class Y, class A, class B>
inline void blas_gemm_batched(Y& y, A& a, B& b, double alpha, double beta, int ta, int tb,
                              int m, int n, int k, int batch) {
  if (no_terms(y, beta, (size_t)m * n * batch, k)) return;
  double* dy = beta != 0.0 ? dev(y) : (wrote_dev(y), (double*)entry(y).d);
  check_blas(cublasDgemmStridedBatched(
                 handle(), tb ? CUBLAS_OP_T : CUBLAS_OP_N, ta ? CUBLAS_OP_T : CUBLAS_OP_N, n, m,
                 k, &alpha, dev(b), tb ? k : n, (long long)k * n, dev(a), ta ? m : k,
                 (long long)m * k, &beta, dy, n, (long long)m * n, batch),
             "cublasDgemmStridedBatched");
  wrote_dev(y);
}

template <class Y, class A, class V>
inline void blas_gemv(Y& y, A& a, V& v, double alpha, double beta, int ta, int m, int k) {
  if (no_terms(y, beta, m, k)) return;
  double* dy = beta != 0.0 ? dev(y) : (wrote_dev(y), (double*)entry(y).d);
  if (ta)
    check_blas(cublasDgemv(handle(), CUBLAS_OP_N, m, k, &alpha, dev(a), m, dev(v), 1, &beta, dy,
                           1),
               "cublasDgemv");
  else
    check_blas(cublasDgemv(handle(), CUBLAS_OP_T, k, m, &alpha, dev(a), k, dev(v), 1, &beta, dy,
                           1),
               "cublasDgemv");
  wrote_dev(y);
}

// the row-major upper triangle from the lower one dsyrk wrote (a template
// so that the header may be included from several translation units)
template <int = 0>
__global__ void mirror_upper(double* y, int m) {
  int i = blockIdx.y, j = blockIdx.x * blockDim.x + threadIdx.x;
  if (j < m && j > i) y[(size_t)i * m + j] = y[(size_t)j * m + i];
}

// y (m x m) = alpha op(a) op(a)^T + beta y: dsyrk fills one triangle of
// the column-major reading, a kernel mirrors it, all on the device.  A y that
// it is added to need not be symmetric: that is the general product.
template <class Y, class A>
inline void blas_syrk(Y& y, A& a, double alpha, double beta, int ta, int m, int k) {
  if (beta != 0.0) {
    blas_gemm(y, a, a, alpha, beta, ta, !ta, m, m, k);
    return;
  }
  if (no_terms(y, beta, (size_t)m * m, k)) return;
  double* dy = (wrote_dev(y), (double*)entry(y).d);
  check_blas(cublasDsyrk(handle(), CUBLAS_FILL_MODE_UPPER, ta ? CUBLAS_OP_N : CUBLAS_OP_T, m, k,
                         &alpha, dev(a), ta ? m : k, &beta, dy, m),
             "cublasDsyrk");
  dim3 grid((m + 255) / 256, m);
  mirror_upper<<<grid, 256>>>(dy, m);
  launched("mirror_upper");
  wrote_dev(y);
}

// y (m x n) = alpha op(a) diag(w) op(b) + beta y, w having one weight for each of
// the k terms: dgemm with a copy of a that has them (ddgmm).  Where b is a itself
// and nothing is added to y, it is dsyrkx, which is for the product of a matrix and
// a scaled copy of it: one triangle, half the work.
template <class Y, class A, class W, class B>
inline void blas_gemm_weighted(Y& y, A& a, W& w, B& b, double alpha, double beta, int ta,
                               int tb, int m, int n, int k) {
  if (no_terms(y, beta, (size_t)m * n, k)) return;
  const double *da = dev(a), *db = dev(b);
  double* wa = nullptr;
  check(cudaMalloc((void**)&wa, (size_t)m * k * sizeof(double)), "cudaMalloc");
  check_blas(ta ? cublasDdgmm(handle(), CUBLAS_SIDE_RIGHT, m, k, da, m, dev(w), 1, wa, m)
                : cublasDdgmm(handle(), CUBLAS_SIDE_LEFT, k, m, da, k, dev(w), 1, wa, k),
             "cublasDdgmm");
  double* dy = beta != 0.0 ? dev(y) : (wrote_dev(y), (double*)entry(y).d);
  if (da == db && m == n && !ta == !!tb && beta == 0.0) {
    check_blas(cublasDsyrkx(handle(), CUBLAS_FILL_MODE_UPPER, ta ? CUBLAS_OP_N : CUBLAS_OP_T, m, k, &alpha,
                            wa, ta ? m : k, da, ta ? m : k, &beta, dy, m),
               "cublasDsyrkx");
    dim3 grid((m + 255) / 256, m);
    mirror_upper<<<grid, 256>>>(dy, m);
    launched("mirror_upper");
  } else
    check_blas(cublasDgemm(handle(), tb ? CUBLAS_OP_T : CUBLAS_OP_N, ta ? CUBLAS_OP_T : CUBLAS_OP_N, n, m, k,
                           &alpha, db, tb ? k : n, wa, ta ? m : k, &beta, dy, n),
               "cublasDgemm");
  check(cudaFree(wa), "cudaFree");
  wrote_dev(y);
}

}  // namespace cu

// a box, or a node of a list, has just been given an array (scm2cpp.hpp)
template <class T>
inline void box_made(const box<T>& b, int) { cu::fresh(*b.p); }
template <class N>
inline auto node_made(N& n, int) -> decltype(void(n.value)) { cu::fresh(n.value); }
}  // namespace scm2cpp

#endif
