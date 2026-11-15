
#ifndef CHANGEPOINT_HPP
#define CHANGEPOINT_HPP
#define SCM2CPP_MINIMAL
#include	<vector>
#include	"scm2cpp.hpp"

SCM2CPP_FN double
cp_sum( scm2cpp::cspan<double> v,  std::int64_t  lo,  std::int64_t  hi );
SCM2CPP_FN std::int64_t
cp_load( scm2cpp::cspan<double> x,  scm2cpp::span<double> y,  scm2cpp::span<double> r,  std::int64_t  n,  std::int64_t  d );
SCM2CPP_FN double
cp_whole( scm2cpp::cspan<double> y,  scm2cpp::cspan<double> r,  std::int64_t  n,  std::int64_t  d );
std::int64_t
cp_pelt( scm2cpp::cspan<double> x,  scm2cpp::span<double> f,  scm2cpp::span<int> prev,  scm2cpp::span<int> cand,  scm2cpp::span<int> kill,  scm2cpp::span<double> val,  scm2cpp::span<int> out,  std::int64_t  n,  std::int64_t  d,  double  pen,  std::int64_t  minsize,  std::int64_t  jump );
std::int64_t
cp_binseg( scm2cpp::cspan<double> x,  scm2cpp::span<int> sa,  scm2cpp::span<int> sb,  scm2cpp::span<int> sm,  scm2cpp::span<double> sg,  scm2cpp::span<int> out,  scm2cpp::span<double> gain,  std::int64_t  n,  std::int64_t  d,  std::int64_t  nbkps,  double  pen,  double  eps,  std::int64_t  minsize,  std::int64_t  jump );



SCM2CPP_FN inline double
cp_sum( scm2cpp::cspan<double> v,  std::int64_t  lo,  std::int64_t  hi )
{   double s = 0.0;
    for( std::int64_t k = lo ; !(k >= hi) ; k = (k+1) ) {
        s = (s+v[k])  ;
    }  ;
    return s ;
}


SCM2CPP_FN inline std::int64_t
cp_load( scm2cpp::cspan<double> x,  scm2cpp::span<double> y,  scm2cpp::span<double> r,  std::int64_t  n,  std::int64_t  d )
{   for( std::int64_t i = 0 ; !(i == n) ; i = (i+1) ) {
        double s = 0.0;
        for( std::int64_t k = 0 ; !(k == d) ; k = (k+1) ) {
            double v = x[(((long long)k*n)+i)];
            y[ (((long long)k*n)+i) ] = v   ;
            s = (s+(v*v))  ;
            ;
        }  ;
        r[ i ] = s   ;
        ;
    }  ;
    return 0 ;
}


SCM2CPP_FN inline double
cp_whole( scm2cpp::cspan<double> y,  scm2cpp::cspan<double> r,  std::int64_t  n,  std::int64_t  d )
{   double p = 0.0;
    double q = 0.0;
    for( std::int64_t j = 0 ; !(j == d) ; j = (j+1) ) {
        double s = 0.0;
        for( std::int64_t i = 0 ; !(i == n) ; i = (i+1) ) {
            s = (s+y[(((long long)j*n)+i)])  ;
        }  ;
        p = (p+(s*s))  ;
        ;
    }  ;
    for( std::int64_t i = 0 ; !(i == n) ; i = (i+1) ) {
        q = (q+r[i])  ;
    }  ;
    return (q-(p/n)) ;
}


inline std::int64_t
cp_pelt( scm2cpp::cspan<double> x,  scm2cpp::span<double> f,  scm2cpp::span<int> prev,  scm2cpp::span<int> cand,  scm2cpp::span<int> kill,  scm2cpp::span<double> val,  scm2cpp::span<int> out,  std::int64_t  n,  std::int64_t  d,  double  pen,  std::int64_t  minsize,  std::int64_t  jump )
{   std::vector<double> y((n*d),0.0);
    std::vector<double> r(n,0.0);
    std::int64_t nc = 0;
    std::int64_t nxt = 0;
    std::int64_t e0 = (jump*((minsize+(jump-1)) / jump));
    std::int64_t t = 0;
    std::int64_t done = 0;
    std::int64_t c = 0;
    cp_load(x,y,r,n,d)  ;
    f[ 0 ] = 0.0   ;
    t = ( ( e0 < n ) ? (e0) : (n) )  ;
    std::int64_t rangefold_n6 = std::int64_t((y).size());
    std::vector<double> rangefold_tab1((rangefold_n6+1),0.0);
    for( std::int64_t rangefold_i8 = 0 ; !(rangefold_i8 >= rangefold_n6) ; rangefold_i8 = (rangefold_i8+1) ) {
        rangefold_tab1[ (rangefold_i8+1) ] = y[rangefold_i8]   ;
    }  ;
    for( std::int64_t rangefold_i8 = 1 ; !(rangefold_i8 >= (rangefold_n6+1)) ; rangefold_i8 = (rangefold_i8+1) ) {
        rangefold_tab1[ rangefold_i8 ] = (rangefold_tab1[(rangefold_i8-1)]+rangefold_tab1[rangefold_i8])   ;
    }  ;
    std::int64_t rangefold_n3 = std::int64_t((r).size());
    std::vector<double> rangefold_tab2((rangefold_n3+1),0.0);
    for( std::int64_t rangefold_i5 = 0 ; !(rangefold_i5 >= rangefold_n3) ; rangefold_i5 = (rangefold_i5+1) ) {
        rangefold_tab2[ (rangefold_i5+1) ] = r[rangefold_i5]   ;
    }  ;
    for( std::int64_t rangefold_i5 = 1 ; !(rangefold_i5 >= (rangefold_n3+1)) ; rangefold_i5 = (rangefold_i5+1) ) {
        rangefold_tab2[ rangefold_i5 ] = (rangefold_tab2[(rangefold_i5-1)]+rangefold_tab2[rangefold_i5])   ;
    }  ;
    for( std::int64_t z = 0 ; !(done == 1) ; z = 0 ) {
        for( std::int64_t z2 = 0 ; !(nxt > (t-minsize)) ; z2 = 0 ) {
            cand[ nc ] = nxt   ;
            kill[ nc ] = (n+1)   ;
            nc = (nc+1)  ;
            nxt = ( ( nxt == 0 ) ? (e0) : ((nxt+jump)) )  ;
        }  ;
        std::int64_t m = 0;
        for( std::int64_t k = 0 ; !(k == nc) ; k = (k+1) ) {
            if( kill[k] > t ) {
                cand[ m ] = cand[k]   ;
                kill[ m ] = kill[k]   ;
                m = (m+1)  ;
            } else {
                0  ;
            }  ;
        }  ;
        nc = m  ;
        ;
        double best = 1e+300;
        std::int64_t arg = 0;
        for( std::int64_t k = 0 ; !(k == nc) ; k = (k+1) ) {
            std::int64_t s = cand[k];
            double p = 0.0;
            for( std::int64_t j = 0 ; !(j == d) ; j = (j+1) ) {
                double sm = ( ( (0 <= ((j*n)+s) && ((j*n)+s) <= ((j*n)+t) && ((j*n)+t) <= (std::int64_t((rangefold_tab1).size())-1)) ) ? ((rangefold_tab1[(((long long)j*n)+t)]-rangefold_tab1[(((long long)j*n)+s)])) : (cp_sum(y,std::int64_t(((j*n)+s)),std::int64_t(((j*n)+t)))) );
                p = (p+(sm*sm))  ;
                ;
            }  ;
            double v = (f[s]+(( ( (0 <= s && s <= t && t <= (std::int64_t((rangefold_tab2).size())-1)) ) ? ((rangefold_tab2[t]-rangefold_tab2[s])) : (cp_sum(r,s,t)) )-(p/(t-s))));
            val[ k ] = v   ;
            if( (v+pen) < best ) {
                best = (v+pen)  ;
                arg = s  ;
            } else {
                0  ;
            }  ;
            ;
            ;
        }  ;
        f[ t ] = best   ;
        prev[ t ] = arg   ;
        for( std::int64_t k = 0 ; !(k == nc) ; k = (k+1) ) {
            if( (val[k] > best && (t+minsize) < kill[k]) ) {
                kill[ k ] = (t+minsize)   ;
            } else {
                0  ;
            }  ;
        }  ;
        ;
        if( t == n ) {
            done = 1  ;
        } else {
            t = ( ( (t+jump) < n ) ? ((t+jump)) : (n) )  ;
        }  ;
    }  ;
    ;
    ;
    ;
    ;
    for( std::int64_t u = n ; !(u == 0) ; u = prev[u] ) {
        out[ c ] = u   ;
        c = (c+1)  ;
    }  ;
    return c ;
}


inline std::int64_t
cp_binseg( scm2cpp::cspan<double> x,  scm2cpp::span<int> sa,  scm2cpp::span<int> sb,  scm2cpp::span<int> sm,  scm2cpp::span<double> sg,  scm2cpp::span<int> out,  scm2cpp::span<double> gain,  std::int64_t  n,  std::int64_t  d,  std::int64_t  nbkps,  double  pen,  double  eps,  std::int64_t  minsize,  std::int64_t  jump )
{   std::vector<double> y((n*d),0.0);
    std::vector<double> r(n,0.0);
    std::int64_t ns = 1;
    std::int64_t nb = 0;
    std::int64_t done = 0;
    double res = 0.0;
    std::int64_t e0 = (jump*((minsize+(jump-1)) / jump));
    cp_load(x,y,r,n,d)  ;
    res = cp_whole(y,r,n,d)  ;
    sa[ 0 ] = 0   ;
    sb[ 0 ] = n   ;
    sm[ 0 ] = -2   ;
    sg[ 0 ] = 0.0   ;
    std::int64_t rangefold_n10 = std::int64_t((y).size());
    std::vector<double> rangefold_tab9((rangefold_n10+1),0.0);
    for( std::int64_t rangefold_i12 = 0 ; !(rangefold_i12 >= rangefold_n10) ; rangefold_i12 = (rangefold_i12+1) ) {
        rangefold_tab9[ (rangefold_i12+1) ] = y[rangefold_i12]   ;
    }  ;
    for( std::int64_t rangefold_i12 = 1 ; !(rangefold_i12 >= (rangefold_n10+1)) ; rangefold_i12 = (rangefold_i12+1) ) {
        rangefold_tab9[ rangefold_i12 ] = (rangefold_tab9[(rangefold_i12-1)]+rangefold_tab9[rangefold_i12])   ;
    }  ;
    for( std::int64_t z = 0 ; !(done == 1) ; z = 0 ) {
        for( std::int64_t q = 0 ; !(q == ns) ; q = (q+1) ) {
            if( sm[q] == -2 ) {
                std::int64_t a = sa[q];
                std::int64_t b = sb[q];
                std::int64_t bm = -1;
                double bg = 0.0;
                double whole = 0.0;
                for( std::int64_t j = 0 ; !(j == d) ; j = (j+1) ) {
                    double s = ( ( (0 <= ((j*n)+a) && ((j*n)+a) <= ((j*n)+b) && ((j*n)+b) <= (std::int64_t((rangefold_tab9).size())-1)) ) ? ((rangefold_tab9[(((long long)j*n)+b)]-rangefold_tab9[(((long long)j*n)+a)])) : (cp_sum(y,std::int64_t(((j*n)+a)),std::int64_t(((j*n)+b)))) );
                    whole = (whole+(s*s))  ;
                    ;
                }  ;
                whole = (whole/(b-a))  ;
                for( std::int64_t m = (a+e0) ; !((m+minsize) > b) ; m = (m+jump) ) {
                    double pl = 0.0;
                    double pr = 0.0;
                    for( std::int64_t j = 0 ; !(j == d) ; j = (j+1) ) {
                        double sl = ( ( (0 <= ((j*n)+a) && ((j*n)+a) <= ((j*n)+m) && ((j*n)+m) <= (std::int64_t((rangefold_tab9).size())-1)) ) ? ((rangefold_tab9[(((long long)j*n)+m)]-rangefold_tab9[(((long long)j*n)+a)])) : (cp_sum(y,std::int64_t(((j*n)+a)),std::int64_t(((j*n)+m)))) );
                        double sr = ( ( (0 <= ((j*n)+m) && ((j*n)+m) <= ((j*n)+b) && ((j*n)+b) <= (std::int64_t((rangefold_tab9).size())-1)) ) ? ((rangefold_tab9[(((long long)j*n)+b)]-rangefold_tab9[(((long long)j*n)+m)])) : (cp_sum(y,std::int64_t(((j*n)+m)),std::int64_t(((j*n)+b)))) );
                        pl = (pl+(sl*sl))  ;
                        pr = (pr+(sr*sr))  ;
                        ;
                    }  ;
                    double g = (((pl/(m-a))+(pr/(b-m)))-whole);
                    if( (bm == -1 || g >= bg) ) {
                        bg = g  ;
                        bm = m  ;
                    } else {
                        0  ;
                    }  ;
                    ;
                    ;
                }  ;
                sm[ q ] = bm   ;
                sg[ q ] = bg   ;
                ;
            } else {
                0  ;
            }  ;
        }  ;
        std::int64_t bq = 0;
        double bg = sg[0];
        for( std::int64_t q = 1 ; !(q == ns) ; q = (q+1) ) {
            if( (sg[q] > bg || (sg[q] == bg && sa[q] < sa[bq])) ) {
                bq = q  ;
                bg = sg[q]  ;
            } else {
                0  ;
            }  ;
        }  ;
        if( (sm[bq] >= 0 && nb < nbkps && bg > pen && res > eps) ) {
            std::int64_t m = sm[bq];
            std::int64_t b = sb[bq];
            out[ nb ] = m   ;
            gain[ nb ] = bg   ;
            nb = (nb+1)  ;
            res = (res-bg)  ;
            sb[ bq ] = m   ;
            sm[ bq ] = -2   ;
            sa[ ns ] = m   ;
            sb[ ns ] = b   ;
            sm[ ns ] = -2   ;
            sg[ ns ] = 0.0   ;
            ns = (ns+1)  ;
            ;
        } else {
            done = 1  ;
        }  ;
        ;
    }  ;
    ;
    ;
    return nb ;
}
#endif // CHANGEPOINT_HPP
