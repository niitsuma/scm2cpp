// extern "C" wrappers over the translated functions, for Python and
// any other caller that speaks the C ABI. Array parameters arrive as
// element pointers: a view parameter takes the pointer as it is, so
// the caller's buffer is read and written in place with no copy; a
// fixed-extent one is reinterpreted as the std::array the function
// expects. The caller guarantees the length either way.
// X_len is the number of elements of X: it is asked for where the
// function may need it.
// Build (boost includes only if the generated header asks for them,
// which a numeric kernel's does not):
//   g++ -O2 -std=c++17 -shared -fPIC -I. -o liblagops.so lagops_capi.cpp
#include "lagops.hpp"
#include <vector>
#include <algorithm>

extern "C" std::int64_t scm2cpp_lag_gram(double* a, std::int64_t a_len, double* b, std::int64_t b_len, double* g, double* sa, double* sb, std::int64_t n, std::int64_t wj, std::int64_t wk) {
  return lag_gram(scm2cpp::span<double>(a, a_len), scm2cpp::span<double>(b, b_len), g, sa, sb, n, wj, wk);
}
