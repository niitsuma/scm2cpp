
#ifndef NMF_CD_HPP
#define NMF_CD_HPP
#define SCM2CPP_MINIMAL
#include	"scm2cpp-cublas.hpp"
#include	<vector>
#include	"scm2cpp.hpp"

double
nmf_half( scm2cpp::cspan<double> x,  scm2cpp::span<double> w,  scm2cpp::cspan<double> ht,  std::int64_t  n,  std::int64_t  p,  std::int64_t  k );
SCM2CPP_FN std::int64_t
nmf( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> xt,  scm2cpp::span<double> w,  scm2cpp::span<double> ht,  std::int64_t  iters,  double  tol,  std::int64_t  n,  std::int64_t  p,  std::int64_t  k );



inline double
nmf_half( scm2cpp::cspan<double> x,  scm2cpp::span<double> w,  scm2cpp::cspan<double> ht,  std::int64_t  n,  std::int64_t  p,  std::int64_t  k )
{   scm2cpp::device_matrix d8461 = scm2cpp::dmat_upload(ht, (p*k), 1);
    if( k < p ) {
        double violation = 0.0;
        std::vector<double> b08449(k,0.0);
        std::vector<double> g8448((k*k),0.0);
        std::vector<double> c8447((n*k),0.0);
        scm2cpp::device_matrix d8459 = scm2cpp::dmat_upload(ht, (p*k), 1);
        scm2cpp::device_matrix d8460 = scm2cpp::dmat_upload(x, (n*p), 1);
        scm2cpp::blas_syrk(g8448, d8459, 1.0, 0.0, 1, k, p)  ;
        scm2cpp::blas_gemm(c8447, d8460, d8459, 1.0, 0.0, 0, 0, n, k, p)  ;
        scm2cpp::device_matrix arg8462 = scm2cpp::dmat_upload(w, (n*k), 1);
        scm2cpp::device_matrix arg8463 = scm2cpp::dmat_upload(g8448, (k*k), 1);
        scm2cpp::blas_gemm(c8447, arg8462, arg8463, -1.0, 1.0, 0, 0, n, k, k)  ;
        ;
        ;
        for( std::int64_t t = 0 ; !(t == k) ; t = (t+1) ) {
            double hess = ([&]() -> double { std::int64_t i2064 = 0; double r2065 = 0.0; while (!(i2064 == p)) {
            std::int64_t i2064_next8469 = (i2064+1);
                double r2065_next8470 = (r2065+(ht[(((long long)i2064*k)+t)]*ht[(((long long)i2064*k)+t)]));
                i2064 = i2064_next8469;
                r2065 = r2065_next8470;
            } return r2065; })();
            for( std::int64_t i = 0 ; !(i == n) ; i = (i+1) ) {
                double grad = 0.0;
                double old = w[(((long long)i*k)+t)];
                grad = (grad-c8447[(((long long)i*k)+t)])  ;
                double pg = ( ( old == 0.0 ) ? (( ( grad < 0.0 ) ? (grad) : (0.0) )) : (grad) );
                violation = (violation+( ( pg < 0.0 ) ? ((0.0-pg)) : (pg) ))  ;
                ;
                if( !(hess == 0.0) ) {
                    double wnew = (old-(grad/hess));
                    double wc = ( ( wnew < 0.0 ) ? (0.0) : (wnew) );
                    w[ (((long long)i*k)+t) ] = wc   ;
                    if( !(wc == old) ) {
                        for( std::int64_t k8451 = 0 ; !(k8451 == k) ; k8451 = (k8451+1) ) {
                            c8447[ (((long long)i*k)+k8451) ] = (c8447[(((long long)i*k)+k8451)]-(g8448[(((long long)t*k)+k8451)]*(wc-old)))   ;
                        }  ;
                    } else {
                        false  ;
                    }  ;
                    ;
                    ;
                } else {
                    false  ;
                }  ;
                ;
            }  ;
            ;
        }  ;
        0  ;
        ;
        ;
        return violation ;
    }
    else {
        std::vector<double> r((n*p),0.0);
        for( std::int64_t i2063 = 0 ; !(i2063 == (n*p)) ; i2063 = (i2063+1) ) {
            r[ i2063 ] = x[i2063]   ;
        }  ;
        scm2cpp::blas_gemm(r, scm2cpp::dmat_upload(w, (n*k), 1), d8461, -1.0, 1.0, 0, 1, n, p, k)  ;
        double violation = 0.0;
        for( std::int64_t t = 0 ; !(t == k) ; t = (t+1) ) {
            double hess = 0.0;
            for( std::int64_t j = 0 ; !(j == p) ; j = (j+1) ) {
                hess = (hess+(ht[(((long long)j*k)+t)]*ht[(((long long)j*k)+t)]))  ;
            }  ;
            for( std::int64_t i = 0 ; !(i == n) ; i = (i+1) ) {
                double grad = 0.0;
                double old = w[(((long long)i*k)+t)];
                for( std::int64_t j = 0 ; !(j == p) ; j = (j+1) ) {
                    grad = (grad-(r[(((long long)i*p)+j)]*ht[(((long long)j*k)+t)]))  ;
                }  ;
                double pg = ( ( old == 0.0 ) ? (( ( grad < 0.0 ) ? (grad) : (0.0) )) : (grad) );
                violation = (violation+( ( pg < 0.0 ) ? ((0.0-pg)) : (pg) ))  ;
                ;
                if( !(hess == 0.0) ) {
                    double wnew = (old-(grad/hess));
                    double wc = ( ( wnew < 0.0 ) ? (0.0) : (wnew) );
                    w[ (((long long)i*k)+t) ] = wc   ;
                    if( !(wc == old) ) {
                        for( std::int64_t j = 0 ; !(j == p) ; j = (j+1) ) {
                            r[ (((long long)i*p)+j) ] = (r[(((long long)i*p)+j)]-(ht[(((long long)j*k)+t)]*(wc-old)))   ;
                        }  ;
                    } else {
                        false  ;
                    }  ;
                    ;
                    ;
                } else {
                    false  ;
                }  ;
                ;
            }  ;
            ;
        }  ;
        return violation ;
    }
}


SCM2CPP_FN inline std::int64_t
nmf( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> xt,  scm2cpp::span<double> w,  scm2cpp::span<double> ht,  std::int64_t  iters,  double  tol,  std::int64_t  n,  std::int64_t  p,  std::int64_t  k )
{   double vinit = 0.0;
    std::int64_t stop = 0;
    std::int64_t it = 0;
    for(  ; !((stop == 1 || it >= iters)) ;  ) {
        it = (it+1)  ;

        struct let8471 {
            std::int64_t & k;
            std::int64_t & n;
            std::int64_t & p;
            scm2cpp::cspan<double> w;
            scm2cpp::span<double> ht;
            scm2cpp::cspan<double> xt;
            let8471( std::int64_t & k,  std::int64_t & n,  std::int64_t & p,  scm2cpp::cspan<double> w,  scm2cpp::span<double> ht,  scm2cpp::cspan<double> xt ):k(k),n(n),p(p),w(w),ht(ht),xt(xt)  {}
            double operator()( double  arg8464  )
            {
                double arg8465 = nmf_half(xt,ht,w,p,n,k);
                return (arg8464+arg8465) ;
            }
        }  ;
        double v = let8471(k,n,p,w,ht,xt)(nmf_half(x,w,ht,n,p,k));
        if( it == 1 ) {
            vinit = v  ;
        } else {
            0  ;
        }  ;
        if( (vinit == 0.0 || (v/vinit) <= tol) ) {
            stop = 1  ;
        } else {
            0  ;
        }  ;
        ;
    }  ;
    return it ;
}
#endif // NMF_CD_HPP
