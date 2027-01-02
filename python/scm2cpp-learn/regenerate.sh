#!/bin/sh
# Regenerate the C++ this package ships.  Needs Racket and the
# translator; installing the package does not -- the generated sources
# are committed, so pip only ever needs a C++ compiler.
#
# Run from this package directory:  ./regenerate.sh   (some minutes)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$here/src/scm2cpp_learn/_generated
. "$here/../generate.sh"

# lasso-cov.scm is the descent alone -- cov-descend, enet-descend,
# mt-descend over a Gram matrix the caller built from any design.  The
# moving-average builders live in tfs-lasso-cov.scm and belong to the
# scm2cpp-tfs package, not to this one.
unit lasso_cov lasso-cov "" . _loader load_kernel_lib

# Two kernels the derivation rewrites, in three variants: with --blas
# for a machine that has cblas.h at install time, with --cublas for one
# with the CUDA toolkit (the products on the device, X uploaded per
# call), and with neither for one that has none of it (the products by
# the translator's own scm2cpp-loops.hpp); setup.py builds what the
# machine allows and the class picks.  The loaders are the same text per variant
# (same functions, same signatures), each bound to its own library.
#
# lasso-design.scm is the plain residual-form coordinate descent, the
# algorithm of scikit-learn's Lasso(precompute=False) written as flat
# loops over X as numpy holds it (n rows of p), the residual and the
# column norms taken inside; --derive turns it into the Gram form (the
# memo c = X'r over a hoisted Gram, the norms read off its diagonal,
# under a test: p < n, and rounds enough to earn the Gram back), and
# --blas hands the three products to CBLAS.  DerivedLasso wraps this one; it is the
# translator's output end to end, nothing of it hand-written at the
# Gram level, and nothing prepared in numpy.
#
# nmf-cd.scm is NMF by coordinate descent, the half step written with
# the residual: --derive turns it into scikit-learn's form -- the memo
# X HT - W HT'HT over the Gram, the residual never formed.  Behind CDNMF.
for v in blas cublas loops; do
    case $v in
        blas)   flags="--derive --blas";;
        cublas) flags="--derive --cublas";;
        loops)  flags="--derive";;
    esac
    unit lasso_design lasso-design "$flags" derived_$v _loader_derived_$v load_derived_lib $v
    unit nmf_cd       nmf-cd       "$flags" nmf_$v     _loader_nmf_$v     load_nmf_lib     $v
done

# The solvers whose products go to BLAS: the graphical lasso
# (graphical-lasso.scm, scikit-learn's _graphical_lasso with
# enet_coordinate_descent_gram), orthogonal matching pursuit (omp.scm,
# orthogonal_mp_gram) and scipy's L-BFGS-B under scikit-learn's
# logistic, Huber and GLM objectives (lbfgs-objectives.scm), the Gaussian
# mixture by EM (gmm.scm), FastICA (fastica.scm) and PCA by the
# covariance's eigenvectors (pca.scm, over sym-eigen.scm) and ARD
# regression (ard.scm), the univariate F statistics (fscore.scm), RFE
# around ridge (rfe.scm) and the bare Gram products (gram.scm), each written
# out whole, in one library: --blas makes their products dgemm / dgemv /
# dsyrk; a loop variant for a machine without a CBLAS.  Behind
# CDGraphicalLasso, GramOMP, LBFGSLogisticRegression,
# LBFGSHuberRegressor, EMGaussianMixture, ParallelFastICA, CovPCA and
# CovARDRegression, f_regression / f_classif / SelectKBest /
# SelectPercentile and GramRFE.
# -P omp: the loops the dependence test accepts carry their directive
# (and its work guard); setup.py compiles them with -fopenmp where the
# compiler takes it, serial elsewhere.
gramops="graphical-lasso omp lbfgs-objectives gmm fastica pca ard fscore rfe gram
         ridge-gcv kernel-pca lda truncated-svd pls fa linreg sparse quantile"
unit gramops "$gramops" "--blas -P omp" gramops_blas  _loader_gramops_blas  load_gramops_lib blas
unit gramops "$gramops" "-P omp"        gramops_loops _loader_gramops_loops load_gramops_lib loops

# The products worth a device: fscore.scm, rfe.scm, pca.scm and gram.scm
# with --cublas, built only where the CUDA toolkit is; the wrappers take
# it when a device answers and the products are large (many targets for
# f_regression, a big Gram otherwise).
unit accel "fscore rfe pca gram" --cublas accel_cublas _loader_accel_cublas load_accel_lib

# The estimators whose iterations stay on a device: FastICA, the Gaussian
# mixture and the L-BFGS fits (logistic, Huber, GLMs) translated with
# --cuda -- their parallel loops CUDA kernels, their products cuBLAS on
# device-resident arrays.  setup.py compiles it with nvcc where the
# toolkit is (libscm2cpp_gpu.so); the wrappers take it when a device
# answers and the problem is large.
unit gpu "fastica gmm lbfgs-objectives" --cuda gpu_cuda _loader_gpu_cuda load_gpu_lib

# The classifiers and the SVRs: liblinear's L1-loss linear SVM
# (svm-liblinear.scm) and linear epsilon-SVR (svr-liblinear.scm),
# libsvm's SMO for C-SVC and epsilon-SVR over a kernel matrix
# (svm-smo.scm) and liblinear's L1 logistic regression
# (logistic-l1.scm), each the algorithm scikit-learn runs, written out
# in the subset and translated plainly into one library behind
# LinearSVM, KernelSVM, LinearSVR, KernelSVR and L1LogisticRegression;
# RANSAC for a linear model (ransac.scm) behind LinearRANSAC; SGD
# (sgd.scm) behind SGDLinearClassifier and SGDLinearRegressor; and least
# angle regression (lars.scm) behind GramLars, GramLassoLars and
# GramLassoLarsIC; and liblinear's L1-regularized L2-loss SVM
# (svm-l1.scm) behind L1LinearSVM; Theil-Sen (theilsen.scm) behind
# WeiszfeldTheilSen.
unit classifiers "svm-liblinear svm-smo logistic-l1 svr-liblinear ransac sgd lars svm-l1 theilsen" \
     "-P omp" . _loader_classifiers load_classifier_lib

# The moments of a lag design (lag-gram.scm): every window of a series
# against every window of another, written as sums of slice products.
# --derive reads the sums off running sums, those of the Gram off ones
# for each lag, so no window matrix is formed: O((n + wj)(wj + wk)) for the
# n wj wk of the definition, under a run-time guard that keeps the
# loops where they are cheaper.  Behind lag_moments and LagRidge.  No
# -P omp: the lag table is filled through one scratch.
unit lagops lag-gram --derive . _loader_lagops load_lagops_lib

# Change points under the least-squares cost (changepoint.scm): the
# segmentation of least penalised cost and binary segmentation, each
# cost written as sums over its segment.  -I y,r names the two arrays
# the sums run over, and each sum becomes the difference of two entries
# of a table of running sums formed once before the search: a cost is
# d + 1 subtractions whatever the segment's length.  Behind Pelt and
# Binseg.  No --derive (nothing to derive), no -P omp (each step of
# either search reads what the one before wrote).
unit changepoint changepoint "-I y,r" . _loader_changepoint load_changepoint_lib

generated
[ "$(grep -c '^range-fold: ' "$tmp/_loader_changepoint/log")" = 5 ] \
    || { echo "changepoint: the sums were not turned into table reads" >&2; exit 1; }
cp scm2cpp.hpp scm2cpp-blas.hpp scm2cpp-cublas.hpp scm2cpp-cuda.hpp scm2cpp-loops.hpp "$out/"
echo "regenerated into $out"
