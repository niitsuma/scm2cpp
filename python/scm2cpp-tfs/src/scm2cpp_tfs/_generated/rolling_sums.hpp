
#ifndef ROLLING_SUMS_HPP
#define ROLLING_SUMS_HPP
#define SCM2CPP_MINIMAL
#include	<math.h>
#include	<vector>
#include	"scm2cpp.hpp"

std::int64_t
rolling_sum( scm2cpp::cspan<double> x,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w );
std::int64_t
rolling_std( scm2cpp::cspan<double> x,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w,  std::int64_t  ddof );



inline std::int64_t
rolling_sum( scm2cpp::cspan<double> x,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w )
{   std::vector<double> fore(w,0.0);
    for( std::int64_t b = 0 ; b < n ; b += w ) {
        double acc = 0.0;
        std::int64_t m = scm2cpp::min2( w, (n-b) );
        for( std::int64_t e = 0 ; e < m ; e += 1 ) {
            acc = (acc+x[(b+e)])  ;
            fore[ e ] = acc   ;
        }
        {   double acc = 0.0;
            for( std::int64_t i = b ; i >= 0 && i != (b-w) ; i -= 1 ) {
                if( i < b ) {
                    acc = (acc+x[i])  ;
                }
                if( (i+w) <= n ) {
                    out[ i ] = (acc+fore[((i+w)-(b+1))])   ;
                }
            }
        }
    }
    return 0 ;
}


inline std::int64_t
rolling_std( scm2cpp::cspan<double> x,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w,  std::int64_t  ddof )
{   std::vector<double> fore1(w,0.0);
    std::vector<double> fore2(w,0.0);
    for( std::int64_t b = 0 ; b < n ; b += w ) {
        double xb = x[b];
        double s1 = 0.0;
        double s2 = 0.0;
        std::int64_t m = scm2cpp::min2( w, (n-b) );
        for( std::int64_t e = 0 ; e < m ; e += 1 ) {
            double u = (x[(b+e)]-xb);
            s1 = (s1+u)  ;
            s2 = (s2+(u*u))  ;
            fore1[ e ] = s1   ;
            fore2[ e ] = s2   ;
        }
        {   double s1 = 0.0;
            double s2 = 0.0;
            for( std::int64_t i = b ; i >= 0 && i != (b-w) ; i -= 1 ) {
                if( i < b ) {
                    double u = (x[i]-xb);
                    s1 = (s1+u)  ;
                    s2 = (s2+(u*u))  ;
                }
                if( (i+w) <= n ) {
                    std::int64_t e = ((i+w)-(b+1));
                    double t1 = (s1+fore1[e]);
                    double t2 = (s2+fore2[e]);
                    out[ i ] = sqrt(((t2-((t1*t1)/w))/(w-ddof)))   ;
                }
            }
        }
    }
    return 0 ;
}
#endif // ROLLING_SUMS_HPP
