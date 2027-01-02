// extern "C" wrappers over the translated functions, for Python and
// any other caller that speaks the C ABI. Array parameters arrive as
// element pointers: a view parameter takes the pointer as it is, so
// the caller's buffer is read and written in place with no copy; a
// fixed-extent one is reinterpreted as the std::array the function
// expects. The caller guarantees the length either way.
// Build (boost includes only if the generated header asks for them,
// which a numeric kernel's does not):
//   g++ -O2 -std=c++17 -shared -fPIC -I. -o librolling_sums.so rolling_sums_capi.cpp
#include "rolling_sums.hpp"
#include <vector>
#include <algorithm>

extern "C" std::int64_t scm2cpp_rolling_sum(double* x, double* out, std::int64_t n, std::int64_t w) {
  return rolling_sum(x, out, n, w);
}
extern "C" std::int64_t scm2cpp_rolling_std(double* x, double* out, std::int64_t n, std::int64_t w, std::int64_t ddof) {
  return rolling_std(x, out, n, w, ddof);
}
