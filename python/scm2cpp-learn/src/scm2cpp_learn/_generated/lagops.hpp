
#ifndef LAGOPS_HPP
#define LAGOPS_HPP
#define SCM2CPP_MINIMAL
#include	<cmath>
#include	<vector>
#include	"scm2cpp.hpp"

std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk );



inline std::int64_t
lag_gram( scm2cpp::cspan<double> a,  scm2cpp::cspan<double> b,  scm2cpp::span<double> g,  scm2cpp::span<double> sa,  scm2cpp::span<double> sb,  std::int64_t  n,  std::int64_t  wj,  std::int64_t  wk )
{   if( (0 < n && 0 < wj && 0 < wk && ((2*n*wj)+(2*n*wk)+(2*wj*wj)+(8*wj*wk)+(4*wk*wk)+(-1*wj)+(-5*wk)+2) < ((n*wj*wk)+(n*wj)+(n*wk)+(wj*wk)+wj+wk)) ) {
        std::int64_t rangefold_n3 = std::int64_t((a).size());
        rangefold_n3 = ( ( (wj*n) >= (6*rangefold_n3) ) ? (rangefold_n3) : (-1) )  ;
        std::vector<double> rangefold_tab1((rangefold_n3+1),0.0);
        double rangefold_most10 = 0.0;
        double rangefold_row5 = 0.0;
        for( std::int64_t rangefold_i4 = 0 ; rangefold_i4 < rangefold_n3 ; rangefold_i4 += 1 ) {
            double rangefold_x6 = a[rangefold_i4];
            double rangefold_sum8 = (rangefold_row5+rangefold_x6);
            double rangefold_lost11 = (std::abs(((rangefold_sum8-rangefold_row5)-rangefold_x6))+std::abs(((rangefold_sum8-rangefold_x6)-rangefold_row5)));
            if( rangefold_most10 < rangefold_lost11 ) {
                rangefold_most10 = rangefold_lost11  ;
            }
            rangefold_tab1[ (rangefold_i4+1) ] = rangefold_sum8   ;
            rangefold_row5 = rangefold_sum8  ;
        }
        double rangefold_least2 = ( ( 0 < rangefold_most10 ) ? ((1073741824*rangefold_most10)) : (-1) );
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            sa[ j ] = ( ( (0 <= j && j <= (((j+n)-j)+j) && (((j+n)-j)+j) <= (std::int64_t((rangefold_tab1).size())-1) && (rangefold_least2 < std::abs((rangefold_tab1[(((j+n)-j)+j)]-rangefold_tab1[j])) && 0 == ((rangefold_tab1[(((j+n)-j)+j)]-rangefold_tab1[j])-(rangefold_tab1[(((j+n)-j)+j)]-rangefold_tab1[j])))) ) ? ((rangefold_tab1[(((j+n)-j)+j)]-rangefold_tab1[j])) : (([&]() -> double {
                double r1 = 0.0;  for( std::int64_t i1 = 0 ; i1 < ((j+n)-j) ; i1 += 1 ) {
                    r1 = (r1+a[(j+i1)])  ;
                }
                return r1 ;
            })()) )   ;
        }
        std::int64_t rangefold_n14 = std::int64_t((b).size());
        rangefold_n14 = ( ( (wk*n) >= (6*rangefold_n14) ) ? (rangefold_n14) : (-1) )  ;
        std::vector<double> rangefold_tab12((rangefold_n14+1),0.0);
        double rangefold_most21 = 0.0;
        double rangefold_row16 = 0.0;
        for( std::int64_t rangefold_i15 = 0 ; rangefold_i15 < rangefold_n14 ; rangefold_i15 += 1 ) {
            double rangefold_x17 = b[rangefold_i15];
            double rangefold_sum19 = (rangefold_row16+rangefold_x17);
            double rangefold_lost22 = (std::abs(((rangefold_sum19-rangefold_row16)-rangefold_x17))+std::abs(((rangefold_sum19-rangefold_x17)-rangefold_row16)));
            if( rangefold_most21 < rangefold_lost22 ) {
                rangefold_most21 = rangefold_lost22  ;
            }
            rangefold_tab12[ (rangefold_i15+1) ] = rangefold_sum19   ;
            rangefold_row16 = rangefold_sum19  ;
        }
        double rangefold_least13 = ( ( 0 < rangefold_most21 ) ? ((1073741824*rangefold_most21)) : (-1) );
        for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
            sb[ k ] = ( ( (0 <= k && k <= (((k+n)-k)+k) && (((k+n)-k)+k) <= (std::int64_t((rangefold_tab12).size())-1) && (rangefold_least13 < std::abs((rangefold_tab12[(((k+n)-k)+k)]-rangefold_tab12[k])) && 0 == ((rangefold_tab12[(((k+n)-k)+k)]-rangefold_tab12[k])-(rangefold_tab12[(((k+n)-k)+k)]-rangefold_tab12[k])))) ) ? ((rangefold_tab12[(((k+n)-k)+k)]-rangefold_tab12[k])) : (([&]() -> double {
                double r2 = 0.0;  for( std::int64_t i2 = 0 ; i2 < ((k+n)-k) ; i2 += 1 ) {
                    r2 = (r2+b[(k+i2)])  ;
                }
                return r2 ;
            })()) )   ;
        }
        std::vector<double> fore1((n+wj),0.0);
        std::vector<double> back1(wj,0.0);
        std::vector<double> sf1((wj*wk),0.0);
        for( std::int64_t lag1 = ((0-wj)+1) ; lag1 < wk ; lag1 += 1 ) {
            for( std::int64_t q1 = 0 ; q1 < (((wj-1) / n)+1) ; q1 += 1 ) {
                std::int64_t place1 = ((wj-1)-(q1*n));
                std::int64_t from1 = scm2cpp::max2( place1, (0-lag1) );
                std::int64_t to1 = scm2cpp::max2( from1, scm2cpp::min2( (place1+n), (((n+wk)-lag1)-1) ) );
                double r3 = 0.0;
                for( std::int64_t t1 = from1 ; t1 < to1 ; t1 += 1 ) {
                    r3 = (r3+(a[t1]*b[(lag1+t1)]))  ;
                    fore1[ (t1+1) ] = r3   ;
                }
                std::int64_t from2 = scm2cpp::max2( scm2cpp::max2( 0, ((place1+1)-n) ), (0-lag1) );
                std::int64_t to2 = scm2cpp::min2( place1, (((n+wk)-lag1)-1) );
                double r4 = 0.0;
                for( std::int64_t u1 = 0 ; u1 < scm2cpp::max2( 0, (to2-from2) ) ; u1 += 1 ) {
                    std::int64_t t2 = ((to2-1)-u1);
                    r4 = (r4+(a[t2]*b[(lag1+t2)]))  ;
                    back1[ t2 ] = r4   ;
                }
            }
            for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
                std::int64_t j = (k-lag1);
                if( !(j < 0) ) {
                    if( j < wj ) {
                        sf1[ (((long long)j*wk)+k) ] = (back1[j]+fore1[(j+n)])   ;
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
        std::int64_t rangefold_n25 = std::int64_t((a).size());
        rangefold_n25 = ( ( (wj*n) >= (6*rangefold_n25) ) ? (rangefold_n25) : (-1) )  ;
        std::vector<double> rangefold_tab23((rangefold_n25+1),0.0);
        double rangefold_most32 = 0.0;
        double rangefold_row27 = 0.0;
        for( std::int64_t rangefold_i26 = 0 ; rangefold_i26 < rangefold_n25 ; rangefold_i26 += 1 ) {
            double rangefold_x28 = a[rangefold_i26];
            double rangefold_sum30 = (rangefold_row27+rangefold_x28);
            double rangefold_lost33 = (std::abs(((rangefold_sum30-rangefold_row27)-rangefold_x28))+std::abs(((rangefold_sum30-rangefold_x28)-rangefold_row27)));
            if( rangefold_most32 < rangefold_lost33 ) {
                rangefold_most32 = rangefold_lost33  ;
            }
            rangefold_tab23[ (rangefold_i26+1) ] = rangefold_sum30   ;
            rangefold_row27 = rangefold_sum30  ;
        }
        double rangefold_least24 = ( ( 0 < rangefold_most32 ) ? ((1073741824*rangefold_most32)) : (-1) );
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            sa[ j ] = ( ( (0 <= j && j <= (((j+n)-j)+j) && (((j+n)-j)+j) <= (std::int64_t((rangefold_tab23).size())-1) && (rangefold_least24 < std::abs((rangefold_tab23[(((j+n)-j)+j)]-rangefold_tab23[j])) && 0 == ((rangefold_tab23[(((j+n)-j)+j)]-rangefold_tab23[j])-(rangefold_tab23[(((j+n)-j)+j)]-rangefold_tab23[j])))) ) ? ((rangefold_tab23[(((j+n)-j)+j)]-rangefold_tab23[j])) : (([&]() -> double {
                double r5 = 0.0;  for( std::int64_t i3 = 0 ; i3 < ((j+n)-j) ; i3 += 1 ) {
                    r5 = (r5+a[(j+i3)])  ;
                }
                return r5 ;
            })()) )   ;
        }
        std::int64_t rangefold_n36 = std::int64_t((b).size());
        rangefold_n36 = ( ( (wk*n) >= (6*rangefold_n36) ) ? (rangefold_n36) : (-1) )  ;
        std::vector<double> rangefold_tab34((rangefold_n36+1),0.0);
        double rangefold_most43 = 0.0;
        double rangefold_row38 = 0.0;
        for( std::int64_t rangefold_i37 = 0 ; rangefold_i37 < rangefold_n36 ; rangefold_i37 += 1 ) {
            double rangefold_x39 = b[rangefold_i37];
            double rangefold_sum41 = (rangefold_row38+rangefold_x39);
            double rangefold_lost44 = (std::abs(((rangefold_sum41-rangefold_row38)-rangefold_x39))+std::abs(((rangefold_sum41-rangefold_x39)-rangefold_row38)));
            if( rangefold_most43 < rangefold_lost44 ) {
                rangefold_most43 = rangefold_lost44  ;
            }
            rangefold_tab34[ (rangefold_i37+1) ] = rangefold_sum41   ;
            rangefold_row38 = rangefold_sum41  ;
        }
        double rangefold_least35 = ( ( 0 < rangefold_most43 ) ? ((1073741824*rangefold_most43)) : (-1) );
        for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
            sb[ k ] = ( ( (0 <= k && k <= (((k+n)-k)+k) && (((k+n)-k)+k) <= (std::int64_t((rangefold_tab34).size())-1) && (rangefold_least35 < std::abs((rangefold_tab34[(((k+n)-k)+k)]-rangefold_tab34[k])) && 0 == ((rangefold_tab34[(((k+n)-k)+k)]-rangefold_tab34[k])-(rangefold_tab34[(((k+n)-k)+k)]-rangefold_tab34[k])))) ) ? ((rangefold_tab34[(((k+n)-k)+k)]-rangefold_tab34[k])) : (([&]() -> double {
                double r6 = 0.0;  for( std::int64_t i4 = 0 ; i4 < ((k+n)-k) ; i4 += 1 ) {
                    r6 = (r6+b[(k+i4)])  ;
                }
                return r6 ;
            })()) )   ;
        }
        for( std::int64_t j = 0 ; j < wj ; j += 1 ) {
            for( std::int64_t k = 0 ; k < wk ; k += 1 ) {
                double r7 = 0.0;
                for( std::int64_t i5 = 0 ; i5 < ((j+n)-j) ; i5 += 1 ) {
                    r7 = (r7+(a[(j+i5)]*b[(k+i5)]))  ;
                }
                g[ (((long long)j*wk)+k) ] = r7   ;
            }
        }
        return 0 ;
    }
}
#endif // LAGOPS_HPP
