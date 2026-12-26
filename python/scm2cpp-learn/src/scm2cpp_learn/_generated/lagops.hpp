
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
        std::vector<double> pre8449((((n+wk)-1)+1),0.0);
        pre8449[ 0 ] = 0.0   ;
        for( std::int64_t t8450 = 0 ; !(t8450 == ((n+wk)-1)) ; t8450 = (t8450+1) ) {
            pre8449[ (t8450+1) ] = (pre8449[t8450]+b[t8450])   ;
        }  ;
        std::vector<double> pre8447((((n+wj)-1)+1),0.0);
        pre8447[ 0 ] = 0.0   ;
        for( std::int64_t t8448 = 0 ; !(t8448 == ((n+wj)-1)) ; t8448 = (t8448+1) ) {
            pre8447[ (t8448+1) ] = (pre8447[t8448]+a[t8448])   ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            sa[ j ] = (pre8447[(j+n)]-pre8447[j])   ;
        }  ;
        for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
            sb[ k ] = (pre8449[(k+n)]-pre8449[k])   ;
        }  ;
        std::vector<double> cs8451((((n+wj)-1)+1),0.0);
        std::vector<double> sf8454((wj*wk),0.0);
        for( std::int64_t dd8452 = 0 ; !(dd8452 == ((wj+wk)-1)) ; dd8452 = (dd8452+1) ) {
            cs8451[ 0 ] = 0.0   ;
            for( std::int64_t t8453 = 0 ; !(t8453 == ((n+wj)-1)) ; t8453 = (t8453+1) ) {
                cs8451[ (t8453+1) ] = (cs8451[t8453]+( ( (t8453+((dd8452-wj)+1)) < 0 ) ? (0.0) : (( ( (t8453+((dd8452-wj)+1)) < ((n+wk)-1) ) ? ((a[t8453]*b[(t8453+((dd8452-wj)+1))])) : (0.0) )) ))   ;
            }  ;
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                std::int64_t j = ((((0-dd8452)+k)+wj)-1);
                if( j < 0 ) {
                    0  ;
                } else {
                    if( j < wj ) {
                        sf8454[ (((long long)j*wk)+k) ] = (cs8451[(j+n)]-cs8451[j])   ;
                    } else {
                        0  ;
                    }  ;
                }  ;
                ;
            }  ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                g[ (((long long)j*wk)+k) ] = sf8454[(((long long)j*wk)+k)]   ;
            }  ;
        }  ;
        0  ;
        ;
        return 0 ;
    }
    else {
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            sa[ j ] = ([&]() -> double { std::int64_t i2063 = 0; double r2064 = 0.0; while (!(i2063 == ((j+n)-j))) {
            std::int64_t i2063_next8455 = (i2063+1);
                double r2064_next8456 = (r2064+a[(j+i2063)]);
                i2063 = i2063_next8455;
                r2064 = r2064_next8456;
            } return r2064; })()   ;
        }  ;
        for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
            sb[ k ] = ([&]() -> double { std::int64_t i2066 = 0; double r2067 = 0.0; while (!(i2066 == ((k+n)-k))) {
            std::int64_t i2066_next8457 = (i2066+1);
                double r2067_next8458 = (r2067+b[(k+i2066)]);
                i2066 = i2066_next8457;
                r2067 = r2067_next8458;
            } return r2067; })()   ;
        }  ;
        for( std::int64_t j = 0 ; !(j == wj) ; j = (j+1) ) {
            for( std::int64_t k = 0 ; !(k == wk) ; k = (k+1) ) {
                g[ (((long long)j*wk)+k) ] = ([&]() -> double { std::int64_t i2069 = 0; double r2070 = 0.0; while (!(i2069 == ((j+n)-j))) {
                std::int64_t i2069_next8459 = (i2069+1);
                    double r2070_next8460 = (r2070+(a[(j+i2069)]*b[(k+i2069)]));
                    i2069 = i2069_next8459;
                    r2070 = r2070_next8460;
                } return r2070; })()   ;
            }  ;
        }  ;
        return 0 ;
    }
}
#endif // LAGOPS_HPP
