#!/bin/sh
# Regenerate the C++ this package ships.  Needs Racket and the
# translator; installing the package does not -- the generated sources
# are committed, so pip only ever needs a C++ compiler.
#
# Run from this package directory:  ./regenerate.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$here/src/scm2cpp_tfs/_generated
. "$here/../generate.sh"

# tfs-lasso-cov.scm carries the whole covariance route -- the builders
# that exploit the moving-average design, and by include the descent
# (lasso-cov.scm) over what they build -- and tfs-predict.scm the fitted
# values, likewise without ever forming the design; rolling-minmax.scm
# and rolling-sums.scm are the rolling statistics.  The descent is
# also in scm2cpp-learn; carrying a second copy keeps this package
# installable on its own.  The translation unit keeps its old name,
# lasso_cov, so nothing the package imports or links changes.  The
# loaders share one built extension.
unit lasso_cov      tfs-lasso-cov  "" . _lasso_cov_loader      load_kernel_lib
unit tfs_predict    tfs-predict    "" . _tfs_predict_loader    load_kernel_lib
unit autocov        autocov        "" . _autocov_loader        load_kernel_lib
unit levinson       levinson       "" . _levinson_loader       load_kernel_lib
unit rolling_minmax rolling-minmax "" . _rolling_minmax_loader load_kernel_lib
unit rolling_sums   rolling-sums   "" . _rolling_sums_loader   load_kernel_lib
generated
cp scm2cpp.hpp "$out/"
echo "regenerated into $out"
