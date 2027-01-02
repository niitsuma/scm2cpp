
#ifndef AUTOCOV_HPP
#define AUTOCOV_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

SCM2CPP_FN std::int64_t
autocov( scm2cpp::cspan<double> x,  scm2cpp::span<double> r,  std::int64_t  n,  std::int64_t  p );



SCM2CPP_FN inline std::int64_t
autocov( scm2cpp::cspan<double> x,  scm2cpp::span<double> r,  std::int64_t  n,  std::int64_t  p )
{   for( std::int64_t k = 0 ; k <= p ; k += 1 ) {
        double acc = 0.0;
        for( std::int64_t i = 0 ; i < (n-k) ; i += 1 ) {
            acc = (acc+(x[i]*x[(i+k)]))  ;
        }
        r[ k ] = acc   ;
    }
    return 0 ;
}
#endif // AUTOCOV_HPP
