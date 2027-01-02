
#ifndef TFS_PREDICT_HPP
#define TFS_PREDICT_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

std::int64_t
tfs_predict( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> beta,  scm2cpp::span<double> yhat,  std::int64_t  nobs,  std::int64_t  wmax,  std::int64_t  p );



inline std::int64_t
tfs_predict( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> beta,  scm2cpp::span<double> yhat,  std::int64_t  nobs,  std::int64_t  wmax,  std::int64_t  p )
{   std::vector<double> h(p,0.0);
    double acc = 0.0;
    for( std::int64_t u = (p-1) ; u >= 0 ; u -= 1 ) {
        acc = (acc+(beta[u]/(u+1.0)))  ;
        h[ u ] = acc   ;
    }
    for( std::int64_t from = 0 ; from < nobs ; from += 1024 ) {
        std::int64_t to = scm2cpp::min2( (from+1024), nobs );
        for( std::int64_t r = from ; r < to ; r += 1 ) {
            yhat[ r ] = 0.0   ;
        }
        for( std::int64_t u = 0 ; u < p ; u += 1 ) {
            double hu = h[u];
            if( !(hu == 0.0) ) {
                for( std::int64_t r = from ; r < to ; r += 1 ) {
                    yhat[ r ] = (yhat[r]+(hu*x[((wmax+r)-u)]))   ;
                }
            }
        }
    }
    return 0 ;
}
#endif // TFS_PREDICT_HPP
