
#ifndef LAGOPS_HPP
#define LAGOPS_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk );



inline std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk )
{   if( ((-1*wk)+(4*wk*wk)+(wj*wj)+(n*wj)+(n*wk)+(7*wj*wk)+(3*wj)+(4*n)) < ((wj*wk)+(n*wj*wk)+wk+(n*wk)+wj+(n*wj)) ) {
        std::vector<double> pre5022((((n+wk)-1)+1),0.0);
        pre5022[ 0 ] = 0.0   ;
        for( std::int64_t t5023 = 0 ; !(t5023 == ((n+wk)-1)) ; t5023 = (t5023+1) ) {
            pre5022[ (t5023+1) ] = (pre5022[t5023]+b[t5023])   ;
        }  ;
        std::vector<double> pre5020((((n+wj)-1)+1),0.0);
        pre5020[ 0 ] = 0.0   ;
        for( std::int64_t t5021 = 0 ; !(t5021 == ((n+wj)-1)) ; t5021 = (t5021+1) ) {
            pre5020[ (t5021+1) ] = (pre5020[t5021]+a[t5021])   ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            sa[ j ] = (pre5020[(j+n)]-pre5020[j])   ;
        }  ;
        for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
            sb[ k ] = (pre5022[(k+n)]-pre5022[k])   ;
        }  ;
        std::vector<double> cs5024((((n+wj)-1)+1),0.0);
        std::vector<double> sf5027((wj*wk),0.0);
        for( std::int64_t dd5025 = 0 ; !(dd5025 == ((wj+wk)-1)) ; dd5025 = (dd5025+1) ) {
            cs5024[ 0 ] = 0.0   ;
            for( std::int64_t t5026 = 0 ; !(t5026 == ((n+wj)-1)) ; t5026 = (t5026+1) ) {
                cs5024[ (t5026+1) ] = (cs5024[t5026]+( ( (t5026+((dd5025-wj)+1)) < 0 ) ? (0.0) : (( ( (t5026+((dd5025-wj)+1)) < ((n+wk)-1) ) ? ((a[t5026]*b[(t5026+((dd5025-wj)+1))])) : (0.0) )) ))   ;
            }  ;
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                std::int64_t j = ((((0-dd5025)+k)+wj)-1);
                if( j < 0 ) {
                    0  ;
                } else {
                    if( j < wj ) {
                        sf5027[ (((long long)j*wk)+k) ] = (cs5024[(j+n)]-cs5024[j])   ;
                    } else {
                        0  ;
                    }  ;
                }  ;
                ;
            }  ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                g[ (((long long)j*wk)+k) ] = sf5027[(((long long)j*wk)+k)]   ;
            }  ;
        }  ;
        0  ;
        ;
        return 0 ;
    }
    else {
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            sa[ j ] = ([&]() -> double { std::int64_t i2063 = 0; double r2064 = 0.0; while (!(i2063 == ((j+n)-j))) {
            std::int64_t i2063_next5028 = (i2063+1);
                double r2064_next5029 = (r2064+a[(j+i2063)]);
                i2063 = i2063_next5028;
                r2064 = r2064_next5029;
            } return r2064; })()   ;
        }  ;
        for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
            sb[ k ] = ([&]() -> double { std::int64_t i2066 = 0; double r2067 = 0.0; while (!(i2066 == ((k+n)-k))) {
            std::int64_t i2066_next5030 = (i2066+1);
                double r2067_next5031 = (r2067+b[(k+i2066)]);
                i2066 = i2066_next5030;
                r2067 = r2067_next5031;
            } return r2067; })()   ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                g[ (((long long)j*wk)+k) ] = ([&]() -> double { std::int64_t i2069 = 0; double r2070 = 0.0; while (!(i2069 == ((j+n)-j))) {
                std::int64_t i2069_next5032 = (i2069+1);
                    double r2070_next5033 = (r2070+(a[(j+i2069)]*b[(k+i2069)]));
                    i2069 = i2069_next5032;
                    r2070 = r2070_next5033;
                } return r2070; })()   ;
            }  ;
        }  ;
        return 0 ;
    }
}
#endif // LAGOPS_HPP
