
#ifndef LASSO_DESIGN_HPP
#define LASSO_DESIGN_HPP
#define SCM2CPP_MINIMAL
#include	"scm2cpp-cublas.hpp"
#include	<vector>
#include	"scm2cpp.hpp"

SCM2CPP_FN double
soft_threshold( double  z,  double  g );
std::int64_t
lasso_design( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> y,  scm2cpp::span<double> resid,  scm2cpp::span<double> xnorm,  scm2cpp::span<double> beta,  scm2cpp::cspan<double> lams,  scm2cpp::span<double> betas,  std::int64_t  iters,  double  tol,  std::int64_t  n,  std::int64_t  p,  std::int64_t  nlam );



SCM2CPP_FN inline double
soft_threshold( double  z,  double  g )
{
    if(z > g) {
        return (z-g) ;
    }
    else if(z < (0.0-g)) {
        return (z+g) ;
    }
    else {
        return 0.0 ;
    }
}


inline std::int64_t
lasso_design( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> y,  scm2cpp::span<double> resid,  scm2cpp::span<double> xnorm,  scm2cpp::span<double> beta,  scm2cpp::cspan<double> lams,  scm2cpp::span<double> betas,  std::int64_t  iters,  double  tol,  std::int64_t  n,  std::int64_t  p,  std::int64_t  nlam )
{   std::int64_t swept = 0;
    if( (p < n && p < (200*iters*nlam)) ) {
        for( std::int64_t i = 0 ; i < n ; i += 1 ) {
            resid[ i ] = y[i]   ;
        }
        std::vector<double> b1(p,0.0);
        std::vector<double> g1((p*p),0.0);
        std::vector<double> c1(p,0.0);
        scm2cpp::device_matrix d1 = scm2cpp::dmat_upload(x, (n*p), 1);
        scm2cpp::blas_syrk(g1, d1, 1.0, 0.0, 1, p, n)  ;
        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
            xnorm[ j ] = g1[(((long long)j*p)+j)]   ;
        }
        scm2cpp::blas_gemv(c1, d1, resid, 1.0, 0.0, 1, p, n)  ;
        for( std::int64_t l = 0 ; l < nlam ; l += 1 ) {
            double lam = lams[l];
            std::int64_t stop = 0;
            for( std::int64_t sweep = 0 ; sweep != iters && stop != 1 ; sweep += 1 ) {
                swept = (swept+1)  ;
                double maxmove = 0.0;
                for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                    double rho = c1[j];
                    double old = beta[j];
                    rho = (rho+(old*xnorm[j]))  ;
                    double bnew = (soft_threshold(rho,double((lam*(1.0*n))))/xnorm[j]);
                    beta[ j ] = bnew   ;
                    if( !(bnew == old) ) {
                        if( (bnew-old) > maxmove ) {
                            maxmove = (bnew-old)  ;
                        }
                        if( (old-bnew) > maxmove ) {
                            maxmove = (old-bnew)  ;
                        }
                        b1[ j ] = (b1[j]+(bnew-old))   ;
                        for( std::int64_t k1 = 0 ; k1 < p ; k1 += 1 ) {
                            c1[ k1 ] = (c1[k1]-(g1[(((long long)j*p)+k1)]*(bnew-old)))   ;
                        }
                    }
                }
                if( maxmove <= tol ) {
                    stop = 1  ;
                }
            }
            for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                betas[ (((long long)l*p)+j) ] = beta[j]   ;
            }
        }
        scm2cpp::blas_gemv(resid, d1, b1, -1.0, 1.0, 0, n, p)  ;
    } else {
        for( std::int64_t i = 0 ; i < n ; i += 1 ) {
            resid[ i ] = y[i]   ;
        }
        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
            double acc = 0.0;
            for( std::int64_t i = 0 ; i < n ; i += 1 ) {
                acc = (acc+(x[(((long long)i*p)+j)]*x[(((long long)i*p)+j)]))  ;
            }
            xnorm[ j ] = acc   ;
        }
        for( std::int64_t l = 0 ; l < nlam ; l += 1 ) {
            double lam = lams[l];
            std::int64_t stop = 0;
            for( std::int64_t sweep = 0 ; sweep != iters && stop != 1 ; sweep += 1 ) {
                swept = (swept+1)  ;
                double maxmove = 0.0;
                for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                    double rho = 0.0;
                    double old = beta[j];
                    for( std::int64_t i = 0 ; i < n ; i += 1 ) {
                        rho = (rho+(x[(((long long)i*p)+j)]*resid[i]))  ;
                    }
                    rho = (rho+(old*xnorm[j]))  ;
                    double bnew = (soft_threshold(rho,double((lam*(1.0*n))))/xnorm[j]);
                    beta[ j ] = bnew   ;
                    if( !(bnew == old) ) {
                        if( (bnew-old) > maxmove ) {
                            maxmove = (bnew-old)  ;
                        }
                        if( (old-bnew) > maxmove ) {
                            maxmove = (old-bnew)  ;
                        }
                        for( std::int64_t i = 0 ; i < n ; i += 1 ) {
                            resid[ i ] = (resid[i]-(x[(((long long)i*p)+j)]*(bnew-old)))   ;
                        }
                    }
                }
                if( maxmove <= tol ) {
                    stop = 1  ;
                }
            }
            for( std::int64_t j = 0 ; j < p ; j += 1 ) {
                betas[ (((long long)l*p)+j) ] = beta[j]   ;
            }
        }
    }
    return swept ;
}
#endif // LASSO_DESIGN_HPP
