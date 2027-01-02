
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
{   scm2cpp::device_matrix d1 = scm2cpp::dmat_upload(ht, (p*k), 1);
    if( (k < p && k < (200*n)) ) {
        double violation = 0.0;
        std::vector<double> g1((k*k),0.0);
        std::vector<double> c1((n*k),0.0);
        scm2cpp::device_matrix d2 = scm2cpp::dmat_upload(ht, (p*k), 1);
        scm2cpp::device_matrix d3 = scm2cpp::dmat_upload(x, (n*p), 1);
        scm2cpp::blas_syrk(g1, d2, 1.0, 0.0, 1, k, p)  ;
        scm2cpp::blas_gemm(c1, d3, d2, 1.0, 0.0, 0, 0, n, k, p)  ;
        scm2cpp::device_matrix arg1 = scm2cpp::dmat_upload(w, (n*k), 1);
        scm2cpp::device_matrix arg2 = scm2cpp::dmat_upload(g1, (k*k), 1);
        scm2cpp::blas_gemm(c1, arg1, arg2, -1.0, 1.0, 0, 0, n, k, k)  ;
        for( std::int64_t t = 0 ; t < k ; t += 1 ) {
            double hess = g1[(((long long)t*k)+t)];
            for( std::int64_t i = 0 ; i < n ; i += 1 ) {
                double grad = 0.0;
                double old = w[(((long long)i*k)+t)];
                grad = (grad-c1[(((long long)i*k)+t)])  ;
                double pg = ( ( old == 0.0 ) ? (( ( grad < 0.0 ) ? (grad) : (0.0) )) : (grad) );
                violation = (violation+( ( pg < 0.0 ) ? ((0.0-pg)) : (pg) ))  ;
                if( !(hess == 0.0) ) {
                    double wnew = (old-(grad/hess));
                    double wc = ( ( wnew < 0.0 ) ? (0.0) : (wnew) );
                    w[ (((long long)i*k)+t) ] = wc   ;
                    if( !(wc == old) ) {
                        for( std::int64_t k1 = 0 ; k1 < k ; k1 += 1 ) {
                            c1[ (((long long)i*k)+k1) ] = (c1[(((long long)i*k)+k1)]-(g1[(((long long)t*k)+k1)]*(wc-old)))   ;
                        }
                    }
                }
            }
        }
        return violation ;
    }
    else {
        std::vector<double> r((n*p),0.0);
        for( std::int64_t i1 = 0 ; i1 < (n*p) ; i1 += 1 ) {
            r[ i1 ] = x[i1]   ;
        }
        scm2cpp::blas_gemm(r, scm2cpp::dmat_upload(w, (n*k), 1), d1, -1.0, 1.0, 0, 1, n, p, k)  ;
        double violation = 0.0;
        for( std::int64_t t = 0 ; t < k ; t += 1 ) {
            double hess = 0.0;
            for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                hess = (hess+(ht[(((long long)j*k)+t)]*ht[(((long long)j*k)+t)]))  ;
            }
            for( std::int64_t i = 0 ; i < n ; i += 1 ) {
                double grad = 0.0;
                double old = w[(((long long)i*k)+t)];
                for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                    grad = (grad-(r[(((long long)i*p)+j)]*ht[(((long long)j*k)+t)]))  ;
                }
                double pg = ( ( old == 0.0 ) ? (( ( grad < 0.0 ) ? (grad) : (0.0) )) : (grad) );
                violation = (violation+( ( pg < 0.0 ) ? ((0.0-pg)) : (pg) ))  ;
                if( !(hess == 0.0) ) {
                    double wnew = (old-(grad/hess));
                    double wc = ( ( wnew < 0.0 ) ? (0.0) : (wnew) );
                    w[ (((long long)i*k)+t) ] = wc   ;
                    if( !(wc == old) ) {
                        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                            r[ (((long long)i*p)+j) ] = (r[(((long long)i*p)+j)]-(ht[(((long long)j*k)+t)]*(wc-old)))   ;
                        }
                    }
                }
            }
        }
        return violation ;
    }
}


SCM2CPP_FN inline std::int64_t
nmf( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> xt,  scm2cpp::span<double> w,  scm2cpp::span<double> ht,  std::int64_t  iters,  double  tol,  std::int64_t  n,  std::int64_t  p,  std::int64_t  k )
{   double vinit = 0.0;
    std::int64_t stop = 0;
    std::int64_t it = 0;
    while (stop != 1 && it < iters) {
        it = (it+1)  ;
        double arg1 = nmf_half(x,w,ht,n,p,k);
        double arg2 = nmf_half(xt,ht,w,p,n,k);
        double v = (arg1+arg2);
        if( it == 1 ) {
            vinit = v  ;
        }
        if( (vinit == 0.0 || (v/vinit) <= tol) ) {
            stop = 1  ;
        }
    }
    return it ;
}
#endif // NMF_CD_HPP
