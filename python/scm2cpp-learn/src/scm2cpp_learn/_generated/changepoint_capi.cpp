// extern "C" wrappers over the translated functions, for Python and
// any other caller that speaks the C ABI. Array parameters arrive as
// element pointers: a view parameter takes the pointer as it is, so
// the caller's buffer is read and written in place with no copy; a
// fixed-extent one is reinterpreted as the std::array the function
// expects. The caller guarantees the length either way.
// Build (boost includes only if the generated header asks for them,
// which a numeric kernel's does not):
//   g++ -O2 -std=c++17 -shared -fPIC -I. -o libchangepoint.so changepoint_capi.cpp
#include "changepoint.hpp"
#include <vector>
#include <algorithm>

extern "C" double scm2cpp_cp_sum(double* v, std::int64_t lo, std::int64_t hi) {
  return cp_sum(v, lo, hi);
}
extern "C" std::int64_t scm2cpp_cp_load(double* x, double* y, double* r, std::int64_t n, std::int64_t d) {
  return cp_load(x, y, r, n, d);
}
extern "C" double scm2cpp_cp_whole(double* y, double* r, std::int64_t n, std::int64_t d) {
  return cp_whole(y, r, n, d);
}
extern "C" std::int64_t scm2cpp_cp_pelt(double* x, double* f, int* prev, int* cand, int* kill, double* val, int* out, std::int64_t n, std::int64_t d, double pen, std::int64_t minsize, std::int64_t jump) {
  return cp_pelt(x, f, prev, cand, kill, val, out, n, d, pen, minsize, jump);
}
extern "C" std::int64_t scm2cpp_cp_binseg(double* x, int* sa, int* sb, int* sm, double* sg, int* out, double* gain, std::int64_t n, std::int64_t d, std::int64_t nbkps, double pen, double eps, std::int64_t minsize, std::int64_t jump) {
  return cp_binseg(x, sa, sb, sm, sg, out, gain, n, d, nbkps, pen, eps, minsize, jump);
}
