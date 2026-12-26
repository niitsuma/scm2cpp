"""scikit-learn estimators whose solvers are Scheme translated to C++.

    from scm2cpp_learn import CovLasso, GramRidge, KernelSVM

Each solver is a program of `examples/kernel-only/` in the scm2cpp
repository, translated to C++ and compiled at install time; a class here
checks its input, calls the translated function through ctypes and keeps
the results under scikit-learn's names.  The device paths are built when
nvcc is present at install time and taken when a device answers
(`cuda_available()`); everything falls back to the CPU.  `kernel` is the
lasso kernel itself, the translated functions as they are.

The classes stand by family in _lasso, _group_lasso, _ridge, _linear,
_lars, _logistic, _glm, _svm, _sgd, _decomposition, _pls, _lda, _mixture,
_graphical_lasso, _selection and _timeseries, over _backends (the
translated libraries, and which one a fit runs on), _numerics (the
products and solves they share) and _common (labels, folds, warnings).
Import from the package: the names of the modules are not its interface.
"""
from ._backends import cuda_available, derived_backend, kernel, nmf_backend
from ._decomposition import (CDNMF, CovPCA, GramFactorAnalysis, GramKernelPCA,
                             GramTruncatedSVD, ParallelFastICA)
from ._glm import (LBFGSGammaRegressor, LBFGSHuberRegressor, LBFGSPoissonRegressor,
                   LBFGSTweedieRegressor)
from ._graphical_lasso import CDGraphicalLasso
from ._group_lasso import (CovGroupLasso, CovMultiTaskLasso, CovMultiTaskLassoCV,
                           GramGroupLasso, GramMultiTaskElasticNet, GramMultiTaskLasso)
from ._lars import (GramLars, GramLarsCV, GramLassoLars, GramLassoLarsCV, GramLassoLarsIC,
                    GramOMP, GramOMPCV)
from ._lasso import (CovLasso, CovLassoCV, DerivedLasso, DesignLasso, GramElasticNet,
                     GramLasso)
from ._lda import GramLDA
from ._linear import (FrischNewtonQuantileRegressor, GramLinearRegression, LinearRANSAC,
                      WeiszfeldTheilSen)
from ._logistic import (CovLogistic, GramLogisticRegression, L1LogisticRegression,
                        LBFGSLogisticRegression, LBFGSLogisticRegressionCV)
from ._mixture import EMGaussianMixture
from ._pls import GramCCA, GramPLSCanonical, GramPLSRegression, GramPLSSVD
from ._ridge import CovARDRegression, CovBayesianRidge, CovRidge, GramRidge, GramRidgeCV
from ._selection import GramRFE, SelectKBest, SelectPercentile, f_classif, f_regression
from ._sgd import SGDLinearClassifier, SGDLinearRegressor, SGDPerceptron
from ._svm import KernelSVM, KernelSVR, L1LinearSVM, LinearSVM, LinearSVR
from ._timeseries import Binseg, LagRidge, Pelt, lag_moments

# not the interface, but taken from here by scripts written when these
# stood in this file
from ._backends import _classifier_kernels  # noqa: F401
from ._numerics import _center, _gram  # noqa: F401

__all__ = [
    "cuda_available", "derived_backend", "kernel", "nmf_backend",
    "CDNMF", "CovPCA", "GramFactorAnalysis", "GramKernelPCA", "GramTruncatedSVD",
    "ParallelFastICA",
    "LBFGSGammaRegressor", "LBFGSHuberRegressor", "LBFGSPoissonRegressor",
    "LBFGSTweedieRegressor",
    "CDGraphicalLasso",
    "CovGroupLasso", "CovMultiTaskLasso", "CovMultiTaskLassoCV", "GramGroupLasso",
    "GramMultiTaskElasticNet", "GramMultiTaskLasso",
    "GramLars", "GramLarsCV", "GramLassoLars", "GramLassoLarsCV", "GramLassoLarsIC",
    "GramOMP", "GramOMPCV",
    "CovLasso", "CovLassoCV", "DerivedLasso", "DesignLasso", "GramElasticNet", "GramLasso",
    "GramLDA",
    "FrischNewtonQuantileRegressor", "GramLinearRegression", "LinearRANSAC",
    "WeiszfeldTheilSen",
    "CovLogistic", "GramLogisticRegression", "L1LogisticRegression",
    "LBFGSLogisticRegression", "LBFGSLogisticRegressionCV",
    "EMGaussianMixture",
    "GramCCA", "GramPLSCanonical", "GramPLSRegression", "GramPLSSVD",
    "CovARDRegression", "CovBayesianRidge", "CovRidge", "GramRidge", "GramRidgeCV",
    "GramRFE", "SelectKBest", "SelectPercentile", "f_classif", "f_regression",
    "SGDLinearClassifier", "SGDLinearRegressor", "SGDPerceptron",
    "KernelSVM", "KernelSVR", "L1LinearSVM", "LinearSVM", "LinearSVR",
    "Binseg", "LagRidge", "Pelt", "lag_moments",
]
__version__ = "0.25.0"
