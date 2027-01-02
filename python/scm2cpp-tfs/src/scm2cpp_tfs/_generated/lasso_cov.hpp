
#ifndef LASSO_COV_HPP
#define LASSO_COV_HPP
#define SCM2CPP_MINIMAL
#include	<math.h>
#include	<vector>
#include	"scm2cpp.hpp"

SCM2CPP_FN double
soft_threshold( double  z,  double  g );
SCM2CPP_FN std::int64_t
cov_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> beta,  double  lam,  std::int64_t  iters,  double  nobs,  std::int64_t  p );
SCM2CPP_FN std::int64_t
enet_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> beta,  double  lam1,  double  lam2,  std::int64_t  iters,  double  nobs,  std::int64_t  p );
SCM2CPP_FN std::int64_t
mt_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> w,  double  lam1,  double  lam2,  std::int64_t  iters,  double  nobs,  std::int64_t  p,  std::int64_t  ntask );
std::int64_t
build_S( scm2cpp::cspan<double> x,  scm2cpp::span<double> s,  std::int64_t  nobs,  std::int64_t  wmax );
SCM2CPP_FN std::int64_t
build_G( scm2cpp::cspan<double> x,  scm2cpp::span<double> g,  std::int64_t  nobs,  std::int64_t  wmax );
SCM2CPP_FN std::int64_t
build_c( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> y,  scm2cpp::span<double> c,  std::int64_t  nobs,  std::int64_t  wmax );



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


SCM2CPP_FN inline std::int64_t
cov_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> beta,  double  lam,  std::int64_t  iters,  double  nobs,  std::int64_t  p )
{   std::int64_t stop = 0;
    for( std::int64_t sweep = 0 ; sweep != iters && stop != 1 ; sweep += 1 ) {
        std::int64_t moved = 0;
        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
            double gjj = g[(((long long)j*p)+j)];
            double old = beta[j];
            double bnew = ( ( gjj > 0.0 ) ? ((soft_threshold(double((c[j]+(old*gjj))),double((lam*(1.0*nobs))))/gjj)) : (0.0) );
            beta[ j ] = bnew   ;
            double d = (bnew-old);
            if( !(d == 0.0) ) {
                moved = 1  ;
                for( std::int64_t k = 0 ; k < p ; k += 1 ) {
                    c[ k ] = (c[k]-(d*g[(((long long)j*p)+k)]))   ;
                }
            }
        }
        if( moved == 0 ) {
            stop = 1  ;
        }
    }
    return 0 ;
}


SCM2CPP_FN inline std::int64_t
enet_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> beta,  double  lam1,  double  lam2,  std::int64_t  iters,  double  nobs,  std::int64_t  p )
{   std::int64_t stop = 0;
    for( std::int64_t sweep = 0 ; sweep != iters && stop != 1 ; sweep += 1 ) {
        std::int64_t moved = 0;
        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
            double gjj = g[(((long long)j*p)+j)];
            double old = beta[j];
            double bnew = ( ( gjj > 0.0 ) ? ((soft_threshold(double((c[j]+(old*gjj))),double((lam1*(1.0*nobs))))/(gjj+(lam2*(1.0*nobs))))) : (0.0) );
            beta[ j ] = bnew   ;
            double d = (bnew-old);
            if( !(d == 0.0) ) {
                moved = 1  ;
                for( std::int64_t k = 0 ; k < p ; k += 1 ) {
                    c[ k ] = (c[k]-(d*g[(((long long)j*p)+k)]))   ;
                }
            }
        }
        if( moved == 0 ) {
            stop = 1  ;
        }
    }
    return 0 ;
}


SCM2CPP_FN inline std::int64_t
mt_descend( scm2cpp::cspan<double> g,  scm2cpp::span<double> c,  scm2cpp::span<double> w,  double  lam1,  double  lam2,  std::int64_t  iters,  double  nobs,  std::int64_t  p,  std::int64_t  ntask )
{   std::int64_t stop = 0;
    for( std::int64_t sweep = 0 ; sweep != iters && stop != 1 ; sweep += 1 ) {
        std::int64_t moved = 0;
        for( std::int64_t j = 0 ; j < p ; j += 1 ) {
            double gjj = g[(((long long)j*p)+j)];
            double nrm2 = 0.0;
            for( std::int64_t t = 0 ; t < ntask ; t += 1 ) {
                double z = (c[(((long long)j*ntask)+t)]+(gjj*w[(((long long)j*ntask)+t)]));
                nrm2 = (nrm2+(z*z))  ;
            }
            double nrm = sqrt(nrm2);
            double thr = (lam1*(1.0*nobs));
            double scale = ( ( (gjj > 0.0 && nrm > thr) ) ? (((nrm-thr)/(nrm*(gjj+(lam2*(1.0*nobs)))))) : (0.0) );
            for( std::int64_t t = 0 ; t < ntask ; t += 1 ) {
                double old = w[(((long long)j*ntask)+t)];
                double wnew = (scale*(c[(((long long)j*ntask)+t)]+(gjj*old)));
                w[ (((long long)j*ntask)+t) ] = wnew   ;
                double d = (wnew-old);
                if( !(d == 0.0) ) {
                    moved = 1  ;
                    for( std::int64_t k = 0 ; k < p ; k += 1 ) {
                        c[ (((long long)k*ntask)+t) ] = (c[(((long long)k*ntask)+t)]-(d*g[(((long long)j*p)+k)]))   ;
                    }
                }
            }
        }
        if( moved == 0 ) {
            stop = 1  ;
        }
    }
    return 0 ;
}


inline std::int64_t
build_S( scm2cpp::cspan<double> x,  scm2cpp::span<double> s,  std::int64_t  nobs,  std::int64_t  wmax )
{   std::vector<double> run(wmax,0.0);
    for( std::int64_t b = wmax ; b > 0 ; b -= nobs ) {
        for( std::int64_t d = 0 ; d < b ; d += 1 ) {
            run[ d ] = 0.0   ;
        }
        for( std::int64_t e = b ; e < (b+nobs) ; e += 1 ) {
            double xe = x[e];
            std::int64_t u = ((wmax+nobs)-(e+1));
            for( std::int64_t d = 0 ; d < b ; d += 1 ) {
                run[ d ] = (run[d]+(xe*x[(e-d)]))   ;
            }
            for( std::int64_t v = u ; v < wmax ; v += 1 ) {
                s[ (((long long)u*wmax)+v) ] = run[(v-u)]   ;
            }
        }
        for( std::int64_t d = 0 ; d < b ; d += 1 ) {
            run[ d ] = 0.0   ;
        }
        for( std::int64_t e = (b-1) ; e != 0 && e != (b-nobs) ; e -= 1 ) {
            double xe = x[e];
            std::int64_t u = (wmax-e);
            for( std::int64_t v = u ; v < wmax ; v += 1 ) {
                std::int64_t d = (v-u);
                run[ d ] = (run[d]+(xe*x[(e-d)]))   ;
                s[ (((long long)u*wmax)+v) ] = (s[(((long long)u*wmax)+v)]+run[d])   ;
            }
        }
    }
    for( std::int64_t u = 1 ; u < wmax ; u += 1 ) {
        for( std::int64_t v = 0 ; v < u ; v += 1 ) {
            s[ (((long long)u*wmax)+v) ] = s[(((long long)v*wmax)+u)]   ;
        }
    }
    return 0 ;
}


SCM2CPP_FN inline std::int64_t
build_G( scm2cpp::cspan<double> x,  scm2cpp::span<double> g,  std::int64_t  nobs,  std::int64_t  wmax )
{   build_S(x,g,nobs,wmax)  ;
    for( std::int64_t j = 1 ; j < wmax ; j += 1 ) {
        for( std::int64_t k = 0 ; k < wmax ; k += 1 ) {
            g[ (((long long)j*wmax)+k) ] = (g[(((long long)((j-1))*wmax)+k)]+g[(((long long)j*wmax)+k)])   ;
        }
    }
    for( std::int64_t j = 0 ; j < wmax ; j += 1 ) {
        double acc = 0.0;
        for( std::int64_t k = 0 ; k < wmax ; k += 1 ) {
            acc = (acc+g[(((long long)j*wmax)+k)])  ;
            g[ (((long long)j*wmax)+k) ] = (acc/((j+1.0)*(k+1.0)))   ;
        }
    }
    return 0 ;
}


SCM2CPP_FN inline std::int64_t
build_c( scm2cpp::cspan<double> x,  scm2cpp::cspan<double> y,  scm2cpp::span<double> c,  std::int64_t  nobs,  std::int64_t  wmax )
{   for( std::int64_t u = 0 ; u < wmax ; u += 1 ) {
        c[ u ] = 0.0   ;
    }
    for( std::int64_t row = 0 ; row < nobs ; row += 1 ) {
        std::int64_t t = (wmax+row);
        double yr = y[row];
        for( std::int64_t u = 0 ; u < wmax ; u += 1 ) {
            c[ u ] = (c[u]+(yr*x[(t-u)]))   ;
        }
    }
    double acc = 0.0;
    for( std::int64_t j = 0 ; j < wmax ; j += 1 ) {
        acc = (acc+c[j])  ;
        c[ j ] = (acc/(j+1.0))   ;
    }
    return 0 ;
}
#endif // LASSO_COV_HPP
