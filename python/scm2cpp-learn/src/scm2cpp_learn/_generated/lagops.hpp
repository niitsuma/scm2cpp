
#ifndef LAGOPS_HPP
#define LAGOPS_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk );



inline std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk )
{   if( (0 <= ((n+wj)-1) && 0 <= ((wj+wk)-1) && 0 <= ((n+wk)-1) && ((n*wj)+(n*wk)+(wj*wj)+(7*wj*wk)+(4*wk*wk)+(4*n)+(3*wj)+(-1*wk)) < ((n*wj*wk)+(n*wj)+(n*wk)+(wj*wk)+wj+wk)) ) {
        std::vector<double> pre1((((n+wk)-1)+1),0.0);
        pre1[ 0 ] = 0.0   ;
        for( std::int64_t t1 = 0 ; t1 < ((n+wk)-1) ; t1 += 1 ) {
            pre1[ (t1+1) ] = (pre1[t1]+b[t1])   ;
        }
        std::vector<double> pre2((((n+wj)-1)+1),0.0);
        pre2[ 0 ] = 0.0   ;
        for( std::int64_t t2 = 0 ; t2 < ((n+wj)-1) ; t2 += 1 ) {
            pre2[ (t2+1) ] = (pre2[t2]+a[t2])   ;
        }
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            sa[ j ] = (pre2[(j+n)]-pre2[j])   ;
        }
        for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
            sb[ k ] = (pre1[(k+n)]-pre1[k])   ;
        }
        std::vector<double> cs1((((n+wj)-1)+1),0.0);
        std::vector<double> sf1((wj*wk),0.0);
        for( std::int64_t dd1 = 0 ; dd1 < ((wj+wk)-1) ; dd1 += 1 ) {
            cs1[ 0 ] = 0.0   ;
            for( std::int64_t t3 = 0 ; t3 < ((n+wj)-1) ; t3 += 1 ) {
                cs1[ (t3+1) ] = (cs1[t3]+( ( (t3+((dd1-wj)+1)) < 0 ) ? (0.0) : (( ( (t3+((dd1-wj)+1)) < ((n+wk)-1) ) ? ((a[t3]*b[(t3+((dd1-wj)+1))])) : (0.0) )) ))   ;
            }
            for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
                std::int64_t j = ((((0-dd1)+k)+wj)-1);
                if( !(j < 0) ) {
                    if( j < wj ) {
                        sf1[ (((long long)j*wk)+k) ] = (cs1[(j+n)]-cs1[j])   ;
                    }
                }
            }
        }
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
                g[ (((long long)j*wk)+k) ] = sf1[(((long long)j*wk)+k)]   ;
            }
        }
        return 0 ;
    }
    else {
        std::int64_t rangefold_n2 = std::int64_t((a).size());
        bool rangefold_on3 = (wj*n) >= (6*rangefold_n2);
        rangefold_n2 = ( ( rangefold_on3 ) ? (rangefold_n2) : (-1) )  ;
        std::vector<double> rangefold_tab1((rangefold_n2+1),0.0);
        for( std::int64_t rangefold_i4 = 0 ; rangefold_i4 < rangefold_n2 ; rangefold_i4 += 1 ) {
            rangefold_tab1[ (rangefold_i4+1) ] = a[rangefold_i4]   ;
        }
        for( std::int64_t rangefold_i4 = 1 ; rangefold_i4 < (rangefold_n2+1) ; rangefold_i4 += 1 ) {
            rangefold_tab1[ rangefold_i4 ] = (rangefold_tab1[(rangefold_i4-1)]+rangefold_tab1[rangefold_i4])   ;
        }
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            sa[ j ] = ( ( (0 <= j && j <= (((j+n)-j)+j) && (((j+n)-j)+j) <= (std::int64_t((rangefold_tab1).size())-1)) ) ? ((rangefold_tab1[(((j+n)-j)+j)]-rangefold_tab1[j])) : (([&]() -> double {
                double r1 = 0.0;  for( std::int64_t i1 = 0 ; i1 < ((j+n)-j) ; i1 += 1 ) {
                    r1 = (r1+a[(j+i1)])  ;
                }
                return r1 ;
            })()) )   ;
        }
        std::int64_t rangefold_n6 = std::int64_t((b).size());
        bool rangefold_on7 = (wk*n) >= (6*rangefold_n6);
        rangefold_n6 = ( ( rangefold_on7 ) ? (rangefold_n6) : (-1) )  ;
        std::vector<double> rangefold_tab5((rangefold_n6+1),0.0);
        for( std::int64_t rangefold_i8 = 0 ; rangefold_i8 < rangefold_n6 ; rangefold_i8 += 1 ) {
            rangefold_tab5[ (rangefold_i8+1) ] = b[rangefold_i8]   ;
        }
        for( std::int64_t rangefold_i8 = 1 ; rangefold_i8 < (rangefold_n6+1) ; rangefold_i8 += 1 ) {
            rangefold_tab5[ rangefold_i8 ] = (rangefold_tab5[(rangefold_i8-1)]+rangefold_tab5[rangefold_i8])   ;
        }
        for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
            sb[ k ] = ( ( (0 <= k && k <= (((k+n)-k)+k) && (((k+n)-k)+k) <= (std::int64_t((rangefold_tab5).size())-1)) ) ? ((rangefold_tab5[(((k+n)-k)+k)]-rangefold_tab5[k])) : (([&]() -> double {
                double r2 = 0.0;  for( std::int64_t i2 = 0 ; i2 < ((k+n)-k) ; i2 += 1 ) {
                    r2 = (r2+b[(k+i2)])  ;
                }
                return r2 ;
            })()) )   ;
        }
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
                double r3 = 0.0;
                for( std::int64_t i3 = 0 ; i3 < ((j+n)-j) ; i3 += 1 ) {
                    r3 = (r3+(a[(j+i3)]*b[(k+i3)]))  ;
                }
                g[ (((long long)j*wk)+k) ] = r3   ;
            }
        }
        return 0 ;
    }
}
#endif // LAGOPS_HPP
