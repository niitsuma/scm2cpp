// A batched lasso path on the GPU, over the translated covariance
// kernel -- the same generated functions the CPU suite runs, compiled
// by nvcc through the minimal runtime.  One thread owns one lambda:
// coordinate descent is sequential inside a problem, so the
// parallelism is across the batch, which is exactly the shape of a
// cross-validation grid.  Host and device run identical code; the
// comparison at the end is between the two executions of the same
// arithmetic.
//
//   nvcc -O2 -std=c++17 -I <repo> -I <dir-with-generated-hpp> \
//        batch-lasso.cu -o batch-lasso
//
// Sizes are compile-time macros so the suite can run a small instance
// and a benchmark a large one.

#include "tfs-lasso-cov.hpp"
#include <cstdio>
#include <chrono>
#include <cuda_runtime.h>

#ifndef LP
#define LP 200          // p = wmax: candidate windows
#endif
#ifndef LNOBS
#define LNOBS 1800
#endif
#ifndef LITERS
#define LITERS 50      // sweep cap; descent stops earlier at LTOL
#endif
#ifndef LTOL
#define LTOL 1e-8      // max |delta beta| over a chunk of sweeps
#endif
#define LCHUNK 20
#ifndef LBATCH
#define LBATCH 4096     // lambdas in flight, one thread each
#endif

#define LN (LP + LNOBS) // base series length

static void check(cudaError_t e, const char* what) {
  if (e != cudaSuccess) {
    std::fprintf(stderr, "%s: %s\n", what, cudaGetErrorString(e));
    std::exit(1);
  }
}

// The production protocol: the kernel is exactly resumable, so each
// thread sweeps in chunks until its largest coefficient move falls
// below tolerance -- the same criterion the CPU reference and sklearn's
// tol express -- or the cap runs out.
SCM2CPP_FN inline int descend_tol(const double* g, double* c, double* beta,
                                  double* prev, double lam, double nobs,
                                  int p, int cap) {
  int swept = 0;
  while (swept < cap) {
    for (int j = 0; j < p; ++j) prev[j] = beta[j];
    cov_descend(scm2cpp::cspan<double>(g), scm2cpp::span<double>(c),
                scm2cpp::span<double>(beta), lam, LCHUNK, nobs, p);
    swept += LCHUNK;
    double d = 0.0;
    for (int j = 0; j < p; ++j) {
      double e = beta[j] - prev[j];
      if (e < 0) e = -e;
      if (e > d) d = e;
    }
    if (d < LTOL) break;
  }
  return swept;
}

__global__ void batch_descend(const double* g, double* c, double* beta,
                              double* prev, const double* lam, int cap,
                              double nobs, int p, int batch) {
  int t = blockIdx.x * blockDim.x + threadIdx.x;
  if (t < batch)
    descend_tol(g, c + (size_t)t * p, beta + (size_t)t * p,
                prev + (size_t)t * p, lam[t], nobs, p, cap);
}

int main(int argc, char** argv) {
  const int p = LP, wmax = LP, nobs = LNOBS, n = LN, iters = LITERS;
  const int batch = LBATCH;

  // data: a pseudo-random series; its prefix sums only make the target
  std::vector<double> x(n), ps(n), y(nobs);
  {
    long seed = 98765; double acc = 0.0;
    for (int k = 0; k < n; ++k) {
      seed = (16807 * seed) % 2147483647L;
      x[k] = 10.0 * (double)seed / 2147483647.0;
      acc += x[k];
      ps[k] = acc;
    }
    for (int r = 0; r < nobs; ++r) {
      int t = wmax + r;
      y[r] = 2.0 * (ps[t] - ps[t - 5]) / 5.0
           - 1.5 * (ps[t] - ps[t - 20]) / 20.0;
    }
  }

  // the shared problem: G and c through the translated builders
  std::vector<double> g((size_t)p * p), c0(p);
  build_G(x, g, nobs, wmax);
  build_c(x, y, c0, nobs, wmax);

  // the lambda path, log-spaced
  std::vector<double> lam(batch);
  for (int t = 0; t < batch; ++t)
    lam[t] = 0.5 * std::pow(0.999, t);

  // per-thread state: every lambda starts from the same c, zero beta
  std::vector<double> c((size_t)batch * p), beta((size_t)batch * p, 0.0);
  for (int t = 0; t < batch; ++t)
    std::copy(c0.begin(), c0.end(), c.begin() + (size_t)t * p);

  // ---- CPU reference: the same batch, one core, same functions ----
  std::vector<double> c_ref(c), beta_ref(beta);
  std::vector<double> prev_h(p);
  long total_sweeps = 0;
  auto t0 = std::chrono::steady_clock::now();
  for (int t = 0; t < batch; ++t)
    total_sweeps +=
      descend_tol(g.data(), c_ref.data() + (size_t)t * p,
                  beta_ref.data() + (size_t)t * p, prev_h.data(),
                  lam[t], (double)nobs, p, iters);
  auto t1 = std::chrono::steady_clock::now();
  double cpu_s = std::chrono::duration<double>(t1 - t0).count();

  // ---- GPU: one thread per lambda ----
  double *dg, *dc, *dbeta, *dlam, *dprev;
  check(cudaMalloc(&dprev, c.size() * 8), "malloc prev");
  check(cudaMalloc(&dg, g.size() * 8), "malloc g");
  check(cudaMalloc(&dc, c.size() * 8), "malloc c");
  check(cudaMalloc(&dbeta, beta.size() * 8), "malloc beta");
  check(cudaMalloc(&dlam, lam.size() * 8), "malloc lam");
  check(cudaMemcpy(dg, g.data(), g.size() * 8, cudaMemcpyHostToDevice), "cp g");
  check(cudaMemcpy(dc, c.data(), c.size() * 8, cudaMemcpyHostToDevice), "cp c");
  check(cudaMemcpy(dbeta, beta.data(), beta.size() * 8,
                   cudaMemcpyHostToDevice), "cp beta");
  check(cudaMemcpy(dlam, lam.data(), lam.size() * 8,
                   cudaMemcpyHostToDevice), "cp lam");

  batch_descend<<<(batch + 127) / 128, 128>>>(dg, dc, dbeta, dprev, dlam,
                                              iters, (double)nobs, p, batch);
  check(cudaGetLastError(), "launch");   // a refused launch is told here only
  check(cudaDeviceSynchronize(), "warmup");
  check(cudaMemcpy(dc, c.data(), c.size() * 8, cudaMemcpyHostToDevice), "re c");
  check(cudaMemcpy(dbeta, beta.data(), beta.size() * 8,
                   cudaMemcpyHostToDevice), "re beta");

  auto t2 = std::chrono::steady_clock::now();
  batch_descend<<<(batch + 127) / 128, 128>>>(dg, dc, dbeta, dprev, dlam,
                                              iters, (double)nobs, p, batch);
  check(cudaGetLastError(), "launch");
  check(cudaDeviceSynchronize(), "kernel");
  auto t3 = std::chrono::steady_clock::now();
  double gpu_s = std::chrono::duration<double>(t3 - t2).count();

  std::vector<double> beta_gpu(beta.size());
  check(cudaMemcpy(beta_gpu.data(), dbeta, beta.size() * 8,
                   cudaMemcpyDeviceToHost), "cp back");

  double maxdiff = 0.0;
  for (size_t i = 0; i < beta_gpu.size(); ++i) {
    double d = std::abs(beta_gpu[i] - beta_ref[i]);
    if (d > maxdiff) maxdiff = d;
  }
  int nz = 0;
  for (size_t i = 0; i < beta_gpu.size(); ++i)
    if (std::abs(beta_gpu[i]) > 1e-9) ++nz;

  std::printf("batch=%d p=%d cap=%d avg_sweeps=%ld  cpu(1core)=%.3fs  "
              "gpu=%.3fs  speedup=%.1fx  maxdiff=%.3g  nonzeros=%d\n",
              batch, p, iters, total_sweeps / batch, cpu_s, gpu_s,
              cpu_s / gpu_s, maxdiff, nz);
  // an optional dump of the GPU betas, row-major batch x p, for the
  // sklearn comparison script to check solutions rather than trust
  // timings alone
  if (argc > 1) {
    FILE* f = std::fopen(argv[1], "wb");
    if (f) { std::fwrite(beta_gpu.data(), 8, beta_gpu.size(), f);
             std::fclose(f); }
  }
  if (maxdiff > 1e-9) { std::printf("FAIL: divergence\n"); return 1; }
  std::printf("PASS\n");
  return 0;
}
