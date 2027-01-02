
#ifndef ROLLING_MINMAX_HPP
#define ROLLING_MINMAX_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

SCM2CPP_FN std::int64_t
rolling_min( scm2cpp::cspan<double> x,  scm2cpp::span<int> q,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w );
SCM2CPP_FN std::int64_t
rolling_max( scm2cpp::cspan<double> x,  scm2cpp::span<int> q,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w );



SCM2CPP_FN inline std::int64_t
rolling_min( scm2cpp::cspan<double> x,  scm2cpp::span<int> q,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w )
{   std::int64_t head = 0;
    std::int64_t tail = 0;
    for( std::int64_t i = 0 ; i < n ; i += 1 ) {
        double xi = x[i];
        std::int64_t run = 1;
        for( std::int64_t z = 0 ; run != 0 ; z = 0 ) {
            if( tail > head ) {
                if( (x[q[(tail-1)]] >= xi || !(xi == xi)) ) {
                    tail = (tail-1)  ;
                } else {
                    run = 0  ;
                }
            } else {
                run = 0  ;
            }
        }
        q[ tail ] = i   ;
        tail = (tail+1)  ;
        if( q[head] <= (i-w) ) {
            head = (head+1)  ;
        }
        if( i >= (w-1) ) {
            out[ (i-(w-1)) ] = x[q[head]]   ;
        }
    }
    return 0 ;
}


SCM2CPP_FN inline std::int64_t
rolling_max( scm2cpp::cspan<double> x,  scm2cpp::span<int> q,  scm2cpp::span<double> out,  std::int64_t  n,  std::int64_t  w )
{   std::int64_t head = 0;
    std::int64_t tail = 0;
    for( std::int64_t i = 0 ; i < n ; i += 1 ) {
        double xi = x[i];
        std::int64_t run = 1;
        for( std::int64_t z = 0 ; run != 0 ; z = 0 ) {
            if( tail > head ) {
                if( (x[q[(tail-1)]] <= xi || !(xi == xi)) ) {
                    tail = (tail-1)  ;
                } else {
                    run = 0  ;
                }
            } else {
                run = 0  ;
            }
        }
        q[ tail ] = i   ;
        tail = (tail+1)  ;
        if( q[head] <= (i-w) ) {
            head = (head+1)  ;
        }
        if( i >= (w-1) ) {
            out[ (i-(w-1)) ] = x[q[head]]   ;
        }
    }
    return 0 ;
}
#endif // ROLLING_MINMAX_HPP
