// The contractions of the array algebra as cuBLAS calls: what the
// ops of bindings/cublas-binding.scm expand to under --cublas.
//
// The matrix operand of every product is a device_matrix, the copy
// of a row-major p x n host matrix that dmat_upload takes once at the
// entry of the scope using it; the vector operands are host
// containers, copied over per call and the result copied back.  A
// row-major p x n host matrix is the column-major n x p matrix cuBLAS
// reads (leading dimension n), so nothing is ever transposed in
// memory.  The one cuBLAS handle is created on first use.
// Compile with -I<cuda>/include, link with -lcublas -lcudart.
#ifndef SCM2CPP_CUBLAS_HPP
#define SCM2CPP_CUBLAS_HPP

#include <cublas_v2.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <memory>

namespace scm2cpp {

inline void cuda_check(cudaError_t e, const char* what) {
  if (e != cudaSuccess) {
    std::fprintf(stderr, "scm2cpp-cublas: %s: %s\n", what, cudaGetErrorString(e));
    std::abort();
  }
}
inline void cublas_check(cublasStatus_t s, const char* what) {
  if (s != CUBLAS_STATUS_SUCCESS) {
    std::fprintf(stderr, "scm2cpp-cublas: %s: status %d\n", what, (int)s);
    std::abort();
  }
}

inline cublasHandle_t cublas_handle() {
  static cublasHandle_t h = 0;
  if (!h) cublas_check(cublasCreate(&h), "cublasCreate");
  return h;
}

// A device copy of len doubles, freed with the last handle to it.
struct device_buffer {
  std::shared_ptr<double> d;
  size_t len;
  device_buffer() : len(0) {}
  explicit device_buffer(size_t n) : len(n) {
    if (n == 0) return;
    double* p = 0;
    cuda_check(cudaMalloc((void**)&p, n * sizeof(double)), "cudaMalloc");
    d.reset(p, cudaFree);
  }
  double* get() const { return d.get(); }
  template <class V>
  void upload(const V& v) {
    if (len) cuda_check(cudaMemcpy(get(), &v[0], len * sizeof(double), cudaMemcpyHostToDevice),
               "cudaMemcpy H2D");
  }
  template <class V>
  void download(V& v) const {
    cuda_check(cudaMemcpy(&v[0], get(), len * sizeof(double), cudaMemcpyDeviceToHost),
               "cudaMemcpy D2H");
  }
};

template <class V>
inline device_buffer to_device(const V& v, size_t n) {
  device_buffer b(n);
  b.upload(v);
  return b;
}

// A row-major p x n matrix on the device.
struct device_matrix {
  device_buffer buf;
  int p, n;
  device_matrix() : p(0), n(0) {}
  device_matrix(const device_buffer& b, int p_, int n_) : buf(b), p(p_), n(n_) {}
  double* get() const { return buf.get(); }
};

template <class X>
inline device_matrix dmat_upload(const X& x, int p, int n) {
  return device_matrix(to_device(x, (size_t)p * n), p, n);
}

// A product that has no terms, its summed extent K being 0, or gives none of
// the LEN elements of y: y = beta y, on the host (cuBLAS takes no leading
// dimension of 0).
template <class Y>
inline bool cublas_no_terms(Y& y, double beta, size_t len, int k) {
  if (len > 0 && k > 0) return false;
  if (beta != 1.0)
    for (size_t i = 0; i < len; ++i) y[i] = beta != 0.0 ? beta * y[i] : 0.0;
  return true;
}

// y (m x n host) = alpha op(a) op(b) + beta y, a and b on the device.
// A row-major m x n array is the column-major n x m array of the same
// buffer, so the row-major product is the column-major product of the
// operands swapped: C^T = op(b)^T op(a)^T.
template <class Y>
inline void blas_gemm(Y& y, const device_matrix& a, const device_matrix& b,
                      double alpha, double beta, int ta, int tb, int m, int n, int k) {
  if (cublas_no_terms(y, beta, (size_t)m * n, k)) return;
  device_buffer dy = beta != 0.0 ? to_device(y, (size_t)m * n)
                                 : device_buffer((size_t)m * n);
  cublas_check(cublasDgemm(cublas_handle(), tb ? CUBLAS_OP_T : CUBLAS_OP_N,
                           ta ? CUBLAS_OP_T : CUBLAS_OP_N, n, m, k,
                           &alpha, b.get(), tb ? k : n, a.get(), ta ? m : k,
                           &beta, dy.get(), n),
               "cublasDgemm");
  dy.download(y);
}

// batch slabs of the same in one call: y[l] (m x n) = alpha op(a[l])
// op(b[l]) + beta y[l], the slabs contiguous (strides m*k, k*n, m*n)
template <class Y>
inline void blas_gemm_batched(Y& y, const device_matrix& a, const device_matrix& b,
                              double alpha, double beta, int ta, int tb,
                              int m, int n, int k, int batch) {
  const size_t total = (size_t)m * n * batch;
  if (cublas_no_terms(y, beta, total, k)) return;
  device_buffer dy = beta != 0.0 ? to_device(y, total) : device_buffer(total);
  cublas_check(cublasDgemmStridedBatched(
                   cublas_handle(), tb ? CUBLAS_OP_T : CUBLAS_OP_N,
                   ta ? CUBLAS_OP_T : CUBLAS_OP_N, n, m, k,
                   &alpha, b.get(), tb ? k : n, (long long)k * n,
                   a.get(), ta ? m : k, (long long)m * k,
                   &beta, dy.get(), n, (long long)m * n, batch),
               "cublasDgemmStridedBatched");
  dy.download(y);
}

// y (m host) = alpha op(a) v + beta y   (a device, v k host)
template <class Y, class V>
inline void blas_gemv(Y& y, const device_matrix& a, const V& v, double alpha,
                      double beta, int ta, int m, int k) {
  if (cublas_no_terms(y, beta, m, k)) return;
  device_buffer dv = to_device(v, k);
  device_buffer dy = beta != 0.0 ? to_device(y, m) : device_buffer(m);
  if (ta)
    cublas_check(cublasDgemv(cublas_handle(), CUBLAS_OP_N, m, k, &alpha, a.get(), m,
                             dv.get(), 1, &beta, dy.get(), 1), "cublasDgemv");
  else
    cublas_check(cublasDgemv(cublas_handle(), CUBLAS_OP_T, k, m, &alpha, a.get(), k,
                             dv.get(), 1, &beta, dy.get(), 1), "cublasDgemv");
  dy.download(y);
}

// y (m x m host) = alpha op(a) op(a)^T + beta y: one triangle by dsyrk
// over the column-major reading, the other mirrored on the host; the general
// product where it is added to a y that is not symmetric
template <class Y>
inline bool cublas_symmetric(const Y& y, size_t m) {
  for (size_t i = 1; i < m; ++i)
    for (size_t j = 0; j < i; ++j)
      if (y[i * m + j] != y[j * m + i]) return false;
  return true;
}
template <class Y>
inline void blas_syrk(Y& y, const device_matrix& a, double alpha, double beta,
                      int ta, int m, int k) {
  const size_t M = m;
  if (cublas_no_terms(y, beta, M * M, k)) return;
  if (beta != 0.0 && !cublas_symmetric(y, M)) {
    blas_gemm(y, a, a, alpha, beta, ta, !ta, m, m, k);
    return;
  }
  device_buffer dy = beta != 0.0 ? to_device(y, M * M) : device_buffer(M * M);
  cublas_check(cublasDsyrk(cublas_handle(), CUBLAS_FILL_MODE_UPPER,
                           ta ? CUBLAS_OP_N : CUBLAS_OP_T, m, k, &alpha, a.get(),
                           ta ? m : k, &beta, dy.get(), m),
               "cublasDsyrk");
  dy.download(y);
  for (size_t i = 0; i < M; ++i)
    for (size_t j = i + 1; j < M; ++j)
      y[i * M + j] = y[j * M + i];
}

// y (m x n host) = alpha op(a) diag(w) op(b) + beta y, w (host) having one weight
// for each of the k terms: dgemm with a copy of a that has them (ddgmm), or, where
// b is a itself, dsyrkx, which is for the product of a matrix and a scaled copy of
// it: one triangle, half the work
template <class Y, class W>
inline void blas_gemm_weighted(Y& y, const device_matrix& a, const W& w, const device_matrix& b,
                               double alpha, double beta, int ta, int tb, int m, int n, int k) {
  if (cublas_no_terms(y, beta, (size_t)m * n, k)) return;
  const device_buffer dw = to_device(w, k);
  device_buffer wa((size_t)m * k);
  cublas_check(ta ? cublasDdgmm(cublas_handle(), CUBLAS_SIDE_RIGHT, m, k, a.get(), m, dw.get(), 1, wa.get(), m)
                  : cublasDdgmm(cublas_handle(), CUBLAS_SIDE_LEFT, k, m, a.get(), k, dw.get(), 1, wa.get(), k),
               "cublasDdgmm");
  const bool gram = a.get() == b.get() && m == n && !ta == !!tb && (beta == 0.0 || cublas_symmetric(y, m));
  if (!gram) {
    blas_gemm(y, device_matrix(wa, m, k), b, alpha, beta, ta, tb, m, n, k);
    return;
  }
  const size_t M = m;
  device_buffer dy = beta != 0.0 ? to_device(y, M * M) : device_buffer(M * M);
  cublas_check(cublasDsyrkx(cublas_handle(), CUBLAS_FILL_MODE_UPPER, ta ? CUBLAS_OP_N : CUBLAS_OP_T, m, k,
                            &alpha, wa.get(), ta ? m : k, a.get(), ta ? m : k, &beta, dy.get(), m),
               "cublasDsyrkx");
  dy.download(y);
  for (size_t i = 0; i < M; ++i)
    for (size_t j = i + 1; j < M; ++j)
      y[i * M + j] = y[j * M + i];
}

}  // namespace scm2cpp

#endif
