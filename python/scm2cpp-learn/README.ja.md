# scm2cpp-learn

[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/niitsuma/scm2cpp/blob/master/notebooks/compare-sklearn.ipynb)

*[English version](README.md)*

scikit-learn の推定器およそ 50 個(lasso とその仲間、ridge と RidgeCV、SVM、GLM、PCA、
KernelPCA、LDA、TruncatedSVD、混合分布、特徴選択など)を、それぞれ Scheme で書き、
[scm2cpp](https://github.com/niitsuma/scm2cpp) で C++ に翻訳したものです。BLAS/LAPACK、
OpenMP、GPU の経路(任意)を使います。

0.17.0 までは `scm2cpp-lasso`(import は `scm2cpp_lasso`)という名前で公開していました。
その名前でも今まで通り入ります。`scm2cpp-lasso` 0.18.0 はこのパッケージに依存し、
`import scm2cpp_lasso` はこのモジュールを返します(DeprecationWarning を出します)。

```console
$ pip install scm2cpp-learn
```

Linux x86_64、macOS arm64(macOS 15 以降)、Windows AMD64 では wheel が入ります。
コンパイル済みなので、ビルドは要りません(OpenBLAS を同梱)。それ以外の環境では pip が
sdist からビルドし、必要なのは C++17 コンパイラだけです。wheel には GPU のコードが入って
いません(wheel はデバイスを知り得ないため)。GPU 版を使うには、`nvcc` がパスに
ある機械で sdist から入れてください:

```console
$ pip install --no-binary scm2cpp-learn scm2cpp-learn
```

sdist からビルドすると、行列積と固有値・特異値の計算は、pkg-config が Intel MKL
(`mkl-dynamic-lp64-gomp`、GNU OpenMP のスレッド。Gentoo の `sci-libs/mkl` が入れる形)を
知っていれば MKL に、なければ LAPACKE つきの OpenBLAS に、それもなければ翻訳したループに
なります。`SCM2CPP_NO_MKL=1` で MKL を使いません。依存の判定で独立と証明できた翻訳済みの
ループと、CBLAS がないときの行列積は、コンパイラが OpenMP を持っていれば並列に走ります
(`SCM2CPP_NO_OPENMP=1` で逐次)。
どちらも既定では全コアを使い、`OMP_NUM_THREADS`(と `MKL_NUM_THREADS` /
`OPENBLAS_NUM_THREADS`)でスレッド数を決めます。
翻訳済みのループは既定で物理コア 1 つにつき 1 スレッドです(Linux。別の数は
`SCM2CPP_OMP_THREADS=n`、`OMP_NUM_THREADS=n` を設定すればその数)。OpenMP 自身の
既定(コアあたり 2 スレッド)では、LARS の経路が数倍、機械にほかの仕事があると
さらに遅くなりました。すべてのコアがほかのプロセスで埋まっている機械では、
`OMP_WAIT_POLICY=passive` を付けて Python を起動してください。

そうすると、バッチ GPU ソルバ、cuBLAS 版、`--cuda` の推定器も、その機械の GPU 向けに
併せてビルドされます。`nvcc` が無ければパッケージは同じように入って同じように動き、
それらだけが欠けます。GPU がそのコードを受け付けないとき(別の機種で動かしたときや、
ドライバがツールキットより古いとき)は、`cuda_available()` が `False` になり、すべて CPU で
動きます。

100 本の候補列のうち信号を担うのは 3 本。どれなのかをソルバに尋ねると、
その 3 本だけを答えます:

```python
import numpy as np
from scm2cpp_learn import CovLasso

rng = np.random.default_rng(0)
X = rng.standard_normal((500, 100))          # 500 行、候補 100 列
beta = np.zeros(100)
beta[[7, 23, 61]] = [2.0, -1.5, 0.8]         # 効くのはこの 3 本だけ
y = X @ beta + 0.1 * rng.standard_normal(500)

model = CovLasso(X, y)                       # Gram 行列は一度だけ作る
path = model.fit_path(model.lambda_grid())   # 100 個の lambda、暖かい開始

fit = path[60]
for j in np.flatnonzero(np.abs(fit) > 1e-6):
    print(f"  x{j:<3} {fit[j]:+.3f}")
```

```console
  x7   +1.965
  x23  -1.474
  x61  +0.770
```

残る 97 本は厳密にゼロです — 罰則はそのためにあります — 係数は植えた値が
罰則の分だけゼロ側に縮んだものです。

インタフェースの残りは次のとおりです:

```python
from scm2cpp_learn import cuda_available

lambdas = model.lambda_grid(num=100)        # lambda_max から下へ
path = model.fit_path(lambdas)              # 暖かい開始、逐次
grid = model.fit_path_batch(lambdas)        # すべての lambda をゼロから
one = model.fit(lambdas[60])                # どうしても 1 個だけなら
print("GPU:", cuda_available())
```

`fit` は `fit_path` の 1 要素の特殊例です。Gram 行列はコンストラクタで
作ってあるので、暖かい開始のパス全体は罰則 1 個とほとんど同じ値段 —
だからパスのほうが主インタフェースです。

目的関数は scikit-learn のもの (`fit_intercept=False`) と同じです。

    (1 / 2 nobs) ||y - X b||^2 + lam ||b||_1

罰則は特徴量自身の尺度における相関と比較されるので、`lam` の有効な範囲は
データに依存します。`lambda_max()` はすべての係数をゼロに保つ最小の罰則で、
`lambda_grid()` はそこから下へ歩きます — scikit-learn と同じ構成です。
列の尺度が大きく異なる場合は先に標準化してください。このソルバは代わりに
やってはくれません。

## scikit-learn との互換性

0.14.0 から、`fit(X, y)`(または `fit(X)`)を持つ推定器はすべて scikit-learn の
`BaseEstimator` と対応する mixin を継承します。`clone`、`get_params` / `set_params`、
`GridSearchCV`、`Pipeline`、`cross_val_score` がそのまま使え、55 本すべてが
`sklearn.utils.estimator_checks.check_estimator` を通ります(`check-sklearn.py` で
走らせます。想定内の失敗は 1 件で、`LBFGSLogisticRegressionCV` の
`n_iter_` が、温かい出発点で既に収束している C について 0 になることで、scikit-learn 自身の
`LogisticRegressionCV` も同じデータで 0 を返します)。scikit-learn は任意の依存のままで、
なければ numpy だけの代替が `get_params`、`set_params`、`score` と同じ入力検査を
受け持ちます。

```python
from sklearn.model_selection import GridSearchCV
from scm2cpp_learn import GramLasso

GridSearchCV(GramLasso(), {"alpha": [0.01, 0.1, 1.0]}, cv=5).fit(X, y)
```

`CovLasso`、`CovRidge`、`DerivedLasso`、`CovLogistic`、`CovGroupLasso`、
`CovMultiTaskLasso` は、パス全体を一度に解く「データをコンストラクタで受ける」形のままです。
それぞれに切片付きの `fit(X, y)` 形が並んでいます(0.15.0):

| データをコンストラクタで | `fit(X, y)` | scikit-learn |
|---|---|---|
| `CovLasso` | `GramLasso`、`GramElasticNet` | Lasso, ElasticNet |
| `CovRidge` | `GramRidge` | Ridge |
| `DerivedLasso` | `DesignLasso` | Lasso |
| `CovLogistic` | `GramLogisticRegression` | LogisticRegression(l1_ratio=1, solver="liblinear") |
| `CovGroupLasso` | `GramGroupLasso`(`groups=None` なら lasso) | (なし) |
| `CovMultiTaskLasso` | `GramMultiTaskLasso`、`GramMultiTaskElasticNet` | MultiTaskLasso, MultiTaskElasticNet |

切片付きの 400 x 30 で scikit-learn と比べると、`DesignLasso` と
`GramGroupLasso(groups=None)` は `Lasso` と 1.5e-10 まで、multitask の 2 本は
`MultiTaskLasso` / `MultiTaskElasticNet` と 5e-14 まで一致し、`GramLogisticRegression` は
liblinear と目的関数が 8 桁まで同じで、予測も同じです。

包んでいる元のクラス(切片なしで、変更なし)と比べると(罰則 1 つ、1 コア)、
`fit_intercept=False` なら入力検査で 1 呼び出し 15〜30 us(0.06 ms の fit で最大 +50%)、
20000 x 200 では有限性の総和で 8〜14% 遅くなります(`assume_finite` なら総和はなし)。
切片ありだと列の平均の分が加わります。Gram 行列を使うものは X を複製して中心化せず
X'X を平均で補正するので、20000 x 200 で 20〜30%、`DesignLasso` はカーネルが中心化した
X そのものを要るので約 55% です。`GramLogisticRegression` はアルゴリズムの違いで liblinear より
遅く、20000 x 200 で 2.5 倍、小さな問題ではそれ以上です。この問題を速く解くのは
`L1LogisticRegression` です。

代償は入力の検査です。X は有限の 2 次元 float64 配列で、列数が fit のときと同じで
なければなりません。素の C 順 float64 の ndarray は直接検査し(有限かどうかは総和 1 回)、
それ以外(リスト、DataFrame、別の dtype)は scikit-learn の `validate_data` に回すので、
エラーは scikit-learn と同じものが出ます。検査だけの時間、1 呼び出しあたり
(`bench/sklearn-compat-overhead.py --checks`):

| X | fit | predict | predict(50 行) | validate_data |
|---|---|---|---|---|
| 200 x 10 | 13 us | 7 us | 9 us | 173 us |
| 2000 x 50 | 47 us | 36 us | 9 us | 224 us |
| 20000 x 200 | 2.7 ms | 3.2 ms | 13 us | 3.2 ms |

大きさで増えるのは有限性の総和で、`sklearn.set_config(assume_finite=True)` の下では
どの行も 3 us 前後です。呼び出し全体の変更前後(`bench/sklearn-compat-overhead.py`、
30 推定器、3 つの大きさ、負荷のある機械の 1 コアで新旧を交互に): 1 ms 以上の fit は
回ごとのばらつき(10% 程度)の内で変わらず、0.1 ms 前後の fit は 10〜30%(10〜40 us)
遅く、20000 x 200 の predict は約 2 倍(3 ms から 6 ms。有限性の総和が積そのものと
同じだけかかる)、小さな入力の predict は 5〜10 us 遅くなります。

## 推定器の一覧

各推定器について、再現している scikit-learn の推定器、翻訳元の Scheme カーネル
(`examples/kernel-only/` の下)、動く版、Intel の sklearnex が scikit-learn 側を
速くするかどうかを載せます。版: *loops* は素の翻訳、*BLAS* / *cuBLAS* は積を
(cu)BLAS に渡したもの、*--cuda* は翻訳器が出す GPU カーネル(`gpu_cuda/`)、
*GPU batch* は手書きの CUDA バッチソルバです。パッケージは入っている中で最速の版を
選びます。

| クラス | scikit-learn | Scheme カーネル | 版 | sklearnex による高速化 |
|---|---|---|---|---|
| `GramLasso` | Lasso(precompute=True)、切片付きの fit(X, y)、X は密でも疎でも | `lasso-cov.scm` | CPU | なし |
| `GramElasticNet` | ElasticNet(precompute=True)、切片付きの fit(X, y)、X は密でも疎でも | `lasso-cov.scm` | CPU | なし |
| `GramRidge` | Ridge、切片付きの fit(X, y)、目的変数は 1 本でも複数でも、X は密でも疎でも | `gram.scm`(Cholesky、dposv) | loops / BLAS | Ridge |
| `GramLinearRegression` | LinearRegression、X は密でも疎でも、sample_weight | `linreg.scm`(Cholesky、dposv、dpocon) | loops / BLAS | なし |
| `FrischNewtonQuantileRegressor` | QuantileRegressor、L1 罰則と sample_weight も、X は密 | `quantile.scm`(Frisch-Newton 内点法、dsyrk、dposv) | loops / BLAS | なし |
| `LagRidge` | 系列の窓の上の Ridge(n_lags 個からその先の horizon 個)、fit(series)、窓は作らない | `lag-gram.scm`(`--derive`: ラグごとの累積和)、`gram.scm` | CPU | なし |
| `Pelt` | (なし。ruptures の `Pelt`、最小二乗コスト)、fit(signal) のあと predict(pen)、min_size と jump によらず最適 | `changepoint.scm`(`-I`: 累積和) | CPU | - |
| `Binseg` | (なし。ruptures の `Binseg`、最小二乗コスト)、fit(signal) のあと predict(n_bkps / pen / epsilon) | `changepoint.scm`(`-I`: 累積和) | CPU | - |
| `GramRidgeCV` | RidgeCV(cv=None)、固有分解 1 回から全 alpha の 1 個抜き誤差 | `ridge-gcv.scm` | loops / BLAS | なし |
| `GramMultiTaskLasso` | MultiTaskLasso、切片付きの fit(X, Y) | `lasso-cov.scm` | CPU | なし |
| `GramMultiTaskElasticNet` | MultiTaskElasticNet、切片付きの fit(X, Y) | `lasso-cov.scm` | CPU | なし |
| `GramGroupLasso` | (なし。skglm の GroupLasso)、切片付きの fit(X, y) | `lasso-cov.scm` | CPU | - |
| `GramLogisticRegression` | LogisticRegression(l1_ratio=1, solver='liblinear')、優関数法 | `lasso-cov.scm` | CPU | なし |
| `DesignLasso` | Lasso、切片付きの fit(X, y)、設計行列から | `lasso-design.scm (--derive)` | loops / BLAS / cuBLAS | なし |
| `CovLasso` | Lasso, ElasticNet, lasso_path(precompute=True) | `lasso-cov.scm` | CPU; GPU batch (fit_path_batch, bootstrap) | なし |
| `CovLassoCV` | LassoCV, ElasticNetCV | `lasso-cov.scm` | CPU; GPU batch | なし |
| `DerivedLasso` | lasso_path、設計行列から | `lasso-design.scm (--derive)` | loops / BLAS / cuBLAS | なし |
| `CovMultiTaskLasso` | MultiTaskLasso, MultiTaskElasticNet | `lasso-cov.scm` | CPU | なし |
| `CovMultiTaskLassoCV` | MultiTaskLassoCV, MultiTaskElasticNetCV | `lasso-cov.scm` | CPU; GPU batch | なし |
| `CovGroupLasso` | (なし。skglm の GroupLasso) | `lasso-cov.scm` | CPU | - |
| `CovLogistic` | LogisticRegression(penalty='l1')、優関数法 | `lasso-cov.scm` | CPU | なし |
| `CovRidge` | Ridge(fit_intercept=False)、alpha のパス全体 | `lasso-cov.scm` | CPU | Ridge |
| `CovBayesianRidge` | BayesianRidge | `lasso-cov.scm` | CPU | なし |
| `CovARDRegression` | ARDRegression (n >= p) | `ard.scm` | loops / BLAS | なし |
| `GramLars` | Lars | `lars.scm` | CPU | なし |
| `GramLassoLars` | LassoLars | `lars.scm` | CPU | なし |
| `GramLassoLarsIC` | LassoLarsIC | `lars.scm` | CPU; デバイスの Gram | なし |
| `GramLarsCV` | LarsCV | `lars.scm` | CPU | なし |
| `GramLassoLarsCV` | LassoLarsCV | `lars.scm` | CPU; デバイスの Gram | なし |
| `GramOMP` | OrthogonalMatchingPursuit | `omp.scm` | loops / BLAS | なし |
| `GramOMPCV` | OrthogonalMatchingPursuitCV | `omp.scm` | loops / BLAS | なし |
| `LBFGSLogisticRegression` | LogisticRegression(solver='lbfgs') | `logistic-lbfgs.scm, lbfgs.scm` | loops / BLAS / --cuda | LogisticRegression |
| `LBFGSLogisticRegressionCV` | LogisticRegressionCV | `logistic-lbfgs.scm, lbfgs.scm` | loops / BLAS / --cuda | なし |
| `LBFGSHuberRegressor` | HuberRegressor | `huber.scm, lbfgs.scm` | loops / BLAS / --cuda | なし |
| `LBFGSPoissonRegressor` | PoissonRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | なし |
| `LBFGSGammaRegressor` | GammaRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | なし |
| `LBFGSTweedieRegressor` | TweedieRegressor | `glm.scm, lbfgs.scm` | loops / BLAS / --cuda | なし |
| `LinearSVM` | LinearSVC(loss='hinge') | `svm-liblinear.scm` | CPU | なし |
| `L1LinearSVM` | LinearSVC(penalty='l1', dual=False) | `svm-l1.scm` | CPU | なし |
| `KernelSVM` | SVC | `svm-smo.scm` | CPU | SVC |
| `LinearSVR` | LinearSVR | `svr-liblinear.scm` | CPU | なし |
| `KernelSVR` | SVR | `svm-smo.scm` | CPU | SVR |
| `L1LogisticRegression` | LogisticRegression(penalty='l1', solver='liblinear') | `logistic-l1.scm` | CPU | なし |
| `SGDLinearClassifier` | SGDClassifier(shuffle=False) | `sgd.scm` | CPU | なし |
| `SGDLinearRegressor` | SGDRegressor(shuffle=False) | `sgd.scm` | CPU | なし |
| `SGDPerceptron` | Perceptron(shuffle=False) | `sgd.scm` | CPU | なし |
| `LinearRANSAC` | RANSACRegressor (部分集合を与える) | `ransac.scm` | CPU | なし |
| `WeiszfeldTheilSen` | TheilSenRegressor | `theilsen.scm` | CPU | なし |
| `CDNMF` | NMF(solver='cd') | `nmf-cd.scm (--derive)` | loops / BLAS / cuBLAS | なし |
| `CDGraphicalLasso` | GraphicalLasso | `graphical-lasso.scm` | loops / BLAS | なし |
| `EMGaussianMixture` | GaussianMixture(covariance_type='full') | `gmm.scm` | loops / BLAS / --cuda | なし |
| `ParallelFastICA` | FastICA | `fastica.scm` | loops / BLAS / --cuda | なし |
| `CovPCA` | PCA(svd_solver='covariance_eigh') | `pca.scm` | loops / BLAS / cuBLAS | PCA |
| `GramKernelPCA` | KernelPCA(inverse_transform なし) | `kernel-pca.scm` | loops / BLAS | なし |
| `GramLDA` | LinearDiscriminantAnalysis(svd、lsqr、eigen) | `lda.scm` | loops / BLAS | なし |
| `GramTruncatedSVD` | 密な X と疎な X の TruncatedSVD(arpack と同じ厳密解) | `truncated-svd.scm`、`sparse.scm` | loops / BLAS | なし |
| `GramPLSRegression`、`GramPLSCanonical`、`GramCCA`、`GramPLSSVD` | PLSRegression、PLSCanonical、CCA、PLSSVD | `pls.scm` | loops / BLAS | なし |
| `GramFactorAnalysis` | FactorAnalysis(svd_method='lapack' と同じ厳密解、回転あり) | `fa.scm` | loops / BLAS | なし |
| `f_regression, f_classif` | f_regression, f_classif | `fscore.scm` | loops / BLAS / cuBLAS | なし |
| `SelectKBest, SelectPercentile` | SelectKBest, SelectPercentile | `fscore.scm` | loops / BLAS / cuBLAS | なし |
| `GramRFE` | RFE(Ridge), RFE(LinearRegression) | `rfe.scm` | loops / BLAS / cuBLAS | 中の Ridge |

## 2 つのカーネル: `CovLasso` と `DerivedLasso`

ここまでの全部と、下の交差検証・ブートストラップ・GPU のメソッドは、
1 つのカーネルの上で走ります。numpy が Gram 行列を作り、その上を手書きの
座標降下の掃引(リポジトリの `examples/kernel-only/lasso-cov.scm` を C++
に翻訳したもの)が回る。使うならこちらです。

`DerivedLasso` はもう 1 つのカーネルで、よい推定器であるためではなく、
翻訳器の仕事を見せるためにあります。元は
`examples/kernel-only/lasso-design.scm`、残差形の座標降下 — scikit-learn の
`Lasso(precompute=False)` の中身のアルゴリズム — を numpy が持つままの X
(n 行 p 列、`x[i*p+j]`)の上の平坦なループで書き、残差は y から、列ノルムは
X から中で作るもので、Gram 行列はどこにも出てきません。翻訳器の
`--derive` がそれを Gram 形に変えます。ループを配列代数に持ち上げ、残差が
列のスカラー倍でしか更新されず列との内積でしか読まれないことを見て、
残差をメモ `c = X'r` に置き換え、それを保守する Gram 行列を罰則パスの
前に持ち上げ、列ノルムをその Gram の対角から読み、3 つの積を `dsyrk` 1 回と
`dgemv` 2 回に畳み(`--blas`)、全体を条件
`(if (and (< p n) (< p (* 100 iters nlam))) ..)` の下に置いて、else 側に
書かれたままの掃引を残します。条件の前半は列が行より少ないこと —
scikit-learn の `precompute='auto'` の規則を、書くのでなく導出したもの —
後半は、Gram を作る手間が引き合うだけの周回があることです。その導出の C++ を、翻訳器が出したまま `DerivedLasso` が呼びます。
numpy は何も準備しません — X と y はそのまま渡り、転置コピーもノルム計算も
ありません。

```python
from scm2cpp_learn import DerivedLasso, derived_backend

model = DerivedLasso(X, y)                   # X と y。Gram はカーネルが自分で作る
path = model.fit_path(model.lambda_grid())   # 1 回の呼び出しで暖かいパス全体
print(derived_backend())                     # 'cublas' / 'blas' / 'loops': この機械で入ったもの
gpu = DerivedLasso(X, y, backend="cublas")   # 指定もできる
```

lambda ごとの fit は、どの係数も `tol`(絶対値、既定 1e-8)より大きく
動かなかった掃引で終わり、`max_sweeps` が上限です。`tol=0.0` なら正確な
不動点まで回ります。1 つの導出の翻訳が 3 通りコミットしてあり、`pip` は
機械が許すものを作ります: CUDA ツールキットがあれば `--derive --cublas`
(3 つの積をデバイスで cuBLAS に。X は `fit_path` の呼び出しごとに 1 度
アップロード。デバイスが応えるときの既定)、`cblas.h` と OpenBLAS があれば
`--derive --blas`、どちらもなければ `--derive` だけ — 同じプログラムで、積は
`scm2cpp-loops.hpp` の関数が計算します。ライブラリは要りません。
パッケージディレクトリの `check-derived.py` が 2 つのカーネルと
scikit-learn に同じパスを解かせ、差と時間を出します。AR(1) 設計(ρ 0.9)、
lambda_max から 0.01 lambda_max までの罰則 20 本、1 コア、3 回の最良値
(負荷 3 前後)、Gram 行列をどこで作るにせよそれ込みの呼び出し全体:

| n × p                                   | 1,800 × 200 | 5,000 × 1000 | 100,000 × 200 | 100,000 × 500 |
|-----------------------------------------|-------------|--------------|---------------|---------------|
| `DerivedLasso`、cuBLAS(アップロード込み)         | 0.003 秒     | 0.024 秒      | 0.052 秒       | 0.11 秒        |
| `DerivedLasso`、CBLAS                    | 0.003 秒     | 0.076 秒      | 0.12 秒        | 0.44 秒        |
| `DerivedLasso`、ライブラリなし                  | 0.006 秒     | 0.40 秒       | 0.37 秒        | 2.1 秒         |
| `CovLasso(X, y).fit_path`、tol 1e-8      | 0.004 秒     | 0.080 秒      | 0.11 秒        | 0.42 秒        |
| sklearn `lasso_path(precompute=True)`、tol 1e-4 | 0.005 秒     | 0.10 秒       | 0.24 秒        | 0.76 秒        |

CBLAS の走りは `CovLasso` の numpy の Gram とパスと同じ `dsyrk`、同じ掃引で、
時間も同じです。ライブラリなしでは、積に 1 コアで 3〜5 倍の時間がかかります。
10 コアなら、大きい 3 形状で 0.09 / 0.21 / 0.47 秒です(この行だけ後から、
負荷 11 前後で測りました)。cuBLAS の走りは同じプログラムの 3 つの積をデバイスでやる
もので、X のアップロード込みで、大きい 3 形状で scikit-learn の 4.2 倍・
4.5 倍・6.7 倍 — リポジトリの等作業表の数字に、カーネルの前に何も置かずに
パッケージから届いています: コンストラクタは X と y を持つだけで、残差と
列ノルムはカーネルが自分で取ります(ノルムは、導出が Gram の対角から取ります)。
スレッドを増やしても構図はあまり変わりません。scikit-learn の掃引は
シングルスレッドの Cython で、スケールするのは Gram の積だけなので、BLAS
20 スレッドで `lasso_path` は大きい 3 形状で 0.051 / 0.227 / 0.450 秒、
対して cuBLAS 版は 0.023 / 0.050 / 0.113 秒(2.2 倍・4.5 倍・4.0 倍)、
CBLAS 版は `dsyrk` がスレッドでスケールして 0.025 / 0.036 / 0.123 秒
(2.0 倍・6.3 倍・3.7 倍)。GPU の数字は動きません。
tol=1e-12 まで回した参照との差は `DerivedLasso` がどのバックエンドでも
5e-8 以内(許容誤差は 1 掃引の最大移動の絶対値)、`CovLasso` は 2e-10 以内
(20 掃引ごとに検査して行き過ぎる)、scikit-learn は既定の許容誤差で 1e-3
以内です。

### 自分で導出するには

`DerivedLasso` が走らせているものは、翻訳器で Scheme から全部再現できます。
パッケージの `regenerate.sh` がやっていることを、カーネル 1 本分だけ手順に
したのが次です(Racket 8 と C++17 コンパイラ。`--blas` には CBLAS、
`--cublas` には CUDA ツールキット):

```console
$ git clone https://github.com/niitsuma/scm2cpp && cd scm2cpp
$ raco link --user vendor/rkanren                 # 機械ごとに 1 度
$ mkdir /tmp/k && cp examples/kernel-only/lasso-design.scm examples/kernel-only/soft-threshold.scm /tmp/k/
$ racket scm2cpp-file.scm -t scm2c.typ --derive --cublas -M -S /tmp/k/lasso-design.scm
derive: lasso-design: raise differencing merge matmul guard
```

標準エラーの `derive:` が発火したものを並べます: ループの配列代数への
持ち上げ、残差のメモへの差分化、列ノルムの Gram 対角への merge、積の縮約
への畳み込み、guard(`p < n` で、周回が十分にあること)。実行後、ソースの隣に
`lasso-design.hpp`(導出後のカーネルの C++: `blas_syrk` 1 回、`blas_gemv`
2 回、掃引)、`lasso-design_capi.cpp` と `lasso_design.py`(`-M` の C ABI と
ctypes ローダ — パッケージの `_loader_derived_*.py` はこれ)、
`lasso-design.expanded.scm`(`-S`: C++ になる前の導出後のプログラムを
Scheme で。導出が何をしたかはこれを読む)ができます。`--cublas` の代わりに
`--blas` なら CBLAS 版、どちらもなければループ版。パッケージなしで numpy
から呼ぶには:

```console
$ g++ -O2 -std=c++17 -shared -fPIC -I. -I$CUDA_HOME/include -o /tmp/k/liblasso-design.so \
      /tmp/k/lasso-design_capi.cpp -L$CUDA_HOME/lib64 -lcublas -lcudart   # --blas なら -lopenblas
$ cd /tmp/k && python3 -c 'import lasso_design'   # lasso_design.lasso_design(x, y, resid, xnorm, beta, lams, betas, iters, tol, n, p, nlam)
```

(`-M` は Python モジュール名をファイル名の `-` を `_` に読み替えて作り、
ローダは隣の `liblasso-design.so` を探します。)
`examples/kernel-only/README.md` は行優先のカーネルで同じ `-M` の流れを、
`python/PACKAGING.md` はそれを pip パッケージにする手順を説明しています。

## pip で入る他の lasso との比較

リポジトリの `bench/lasso-compare.py` は、同じ交差検証形の格子 —
4096 個の lambda を全てゼロから、p=200、n=1800 — を `pip install` で
入る全 lasso に解かせます: scikit-learn 1.9.1、celer 0.7.4、skglm 0.5、
RAPIDS cuML 26.8。各ソルバは自身の既定許容誤差(当方は厳しい 1e-8)、
計測外の warm-up 1 回つき、cuML はデータをデバイスに置いてから計測。
最終列は最小 lambda における目的関数の当方との差です:

| ソルバ | 時間 | 目的関数の差 |
|---|---|---|
| scm2cpp-learn、CPU 1 コア (tol 1e-8) | 0.91 秒 | 0 |
| scm2cpp-learn、GPU、lambda 1 つにブロック 1 つ | 0.044 秒 | 0 |
| sklearn `Lasso.fit` を lambda ごと | 9.6 秒 | +1.6e-09 |
| celer | 13.5 秒 | 0 |
| skglm | 14.5 秒 | +2.8e-17 |
| cuML(GPU) | 53.6 秒 | +9.1e-07 |

(他に何も走っていない機械で一度に取った 3 回実行の最良値; CUDA 12.9
上の cuML 26.08。)

celer と skglm は巨大で疎な設計行列のための道具で、この規模では
フィットごとの準備の費用がかさむだけです。cuML は 1 フィットの内側を並列化
するので 1 フィットが大きいときに勝ち、この規模では起動代が支配します。
当方の GPU は lambda を跨いで並列化します — 交差検証格子が実際に
差し出す並列軸はこちらです。

`CovLassoCV` はこの機構の上の scikit-learn `LassoCV` です — 同じ格子
構成、同じ連続 fold、同じ平均 MSE 最小の選択。構造的な節約が 2 つ
あります。fold の訓練 Gram は**引き算**(Gram は行について加法的なので
G − Xf'Xf は fold 1 個分の費用)であり、Gram ができた後は**下流が
n 行に二度と触れない** — 差が n とともに開くのはこのためです。GPU が
あれば格子全体が 1 回の起動です: (fold, alpha) のセルごとにスレッド
**ブロック** 1 つ、fold の Gram はその場で読む(デバイス上の Gram は
cv 個で cv × 100 個ではない)、ブロックのスレッド 0 が座標ステップを
行い、ブロック全体が相関の O(p) 更新を分担します。cv × 100 = 500 セル
は 1 スレッドずつではデバイスを埋めるに足りない問題数で、問題ごとの
ブロックがその数を十分な並列仕事に変えます。`bench/cv-grid-designs.py`
が代替案(セルごとに 1 スレッド、複数 alpha の warm 連続をスレッド
またはブロックごとに)を並べて計時し、試したどのサイズでもセルごと
ブロックが勝ちます。デバイスが応えれば GPU が既定(`force_cpu` で
warm CPU パス)。cv=5、alpha 100 個、CPU 1 コア、sklearn 1.9.1、
3 回実行の最良値、Gram 込みの推定器全体:

| n | p | CPU | CUDA | sklearn `LassoCV` |
|---|---|---|---|---|
| 1,800 | 200 | 0.21 秒 | 0.02 秒 | 0.10 秒 |
| 5,000 | 1000 | 1.48 秒 | 0.25 秒 | 0.90 秒 |
| 100,000 | 200 | 0.49 秒 | 0.34 秒 | 1.72 秒 |
| 100,000 | 500 | 1.32 秒 | 1.09 秒 | 4.82 秒 |

(他に何も走っていない機械 — 20 スレッドで負荷 2〜3 — で取った値。
sklearn の `LassoCV` は既定の `precompute='auto'` でここの全サイズ
(n > p)で Gram 経路を取り、fold の Gram をその fold の行から作り直す —
当方は全体から引く。)格子の起動そのものは n=1,800 で 9 ms、n=5,000,
p=1000 で 64 ms。n=100,000 の CUDA 列はほぼ全部が Gram の積で、CPU
パスも同じ積を払います。機構が効くのはいずれにせよ大きい n です:
Gram の下流は 100,000 行に二度と触れません。n=5,000, p=1000 では
sklearn の生 X 上の降下が当方の Gram 経由 CPU パスより速く、GPU が
その差を 3.5 倍返しにします。CPU と CUDA の選ぶ alpha は全サイズで
同一(係数 1e-14 一致)。sklearn とは n=5,000 で完全一致、それ以外は
ほぼ同点のところで 1 格子点のずれ(平均 MSE の相対差は高々 2.6e-4)で、sklearn の
tol=1e-10 なら全サイズで当方の alpha を選びます。

`cv` には分割器(`TimeSeriesSplit`、shuffle 付きの `KFold` など)や
(train, test) の添字の組の列も渡せ、`fit_intercept=True` で各 fold の
訓練行を `LassoCV` と同じく中心化します(中心化した複製ではなく Gram の
補正で)。既定は原点を通る当てはめのままです。`TimeSeriesSplit` の訓練行は
先頭からの区間なので、Gram は一つ前の fold の Gram に新しい行の分を足すだけで、
5 fold で訓練行を 1 回なめるだけです。同じ格子の `LassoCV` と検証誤差は
1e-11、係数と切片は 1e-11 で一致します。

`solver="lars"`(lasso 専用)は、各 fold と再フィットを同じ Gram の上の
翻訳した LARS(`examples/kernel-only/lars.scm`、method "lasso")で解き、
記録した経路から格子上の解を読みます。経路は alpha について区分線形なので、
丸め誤差の範囲で厳密で、許容誤差を持たず、手間は条件数ではなく経路の段数で
決まります。定数倍で一致する列は最も長い 1 本に絞ってから解き(2 本あると
経路が同点になります。scikit-learn の `lars_path` はそこで経路を打ち切ります)、
最適性条件(相対 1e-5)を満たさない格子点は座標降下法で仕上げます
(`n_polished_`)。重なった窓の移動平均のように相関の強い列では座標降下法が
何千回も掃引するので、LARS がずっと速くなります。株価の特徴の設計(n=743、
p=180)で 0.21 秒、同じ格子の座標降下法は 145 秒。p=3495 では 2.2 秒で、
座標降下法は 30 分で止めました。既定は `solver="cd"` のままです。

`working_set=k`(`solver="lars"`、密な X)は、Gram 行列(p × p、p = 196,574 で
309 GB)を作れないほど幅の広い設計のためのものです。各 fold と再フィットを列の
作業集合の上で解きます。最初は y との相関が大きい k 列。集合の外の列がどこかの
格子点で最適性条件を破るあいだ(全 p 列の勾配を alpha と比べる、相対 1e-5)、
破り方の大きい k 列を加えて解き直します。破る列がなくなれば、格子上の解は
どれも全体の問題の解です(仮定ではなく確認しています)。したがってフィットは
Gram 全体で解いたものと一致し(`check-wheel.py`:p = 3000、n = 150 で 3e-13、
集合は p よりずっと小さいまま)、メモリは O(np) と集合の Gram で済みます。
`working_set_` に、fold ごとと再フィットの回数と最終的な集合の大きさが残ります。

elastic net の交差検証も同じです。`CovLassoCV(l1_ratio=0.5)` と
`ElasticNetCV(l1_ratio=0.5)` を、同じ fold と同じ alpha 格子で比べました
(`bench/lasso-compare.py --cv-only --l1-ratio 0.5`、条件は上と同じ、
負荷 1 未満):

| n | p | CPU | CUDA | sklearn `ElasticNetCV` |
|---|---|---|---|---|
| 1,800 | 200 | 0.35 秒 | 0.02 秒 | 0.11 秒 |
| 5,000 | 1000 | 1.55 秒 | 0.26 秒 | 0.98 秒 |
| 100,000 | 200 | 0.52 秒 | 0.35 秒 | 1.76 秒 |
| 100,000 | 500 | 1.38 秒 | 1.15 秒 | 4.97 秒 |

傾向は lasso と同じです。CPU では 10 万行で 3.4〜3.6 倍、小さい 2 形では
sklearn より遅く、CUDA ではどの形でも 3.8〜5.5 倍。選ばれる alpha は 4 形とも
sklearn と同じで、係数の差は 8e-6 以内(sklearn の既定の許容誤差の範囲)です。

`CovMultiTaskLasso` と `CovMultiTaskLassoCV` は同じ機構上の multitask
族です — scikit-learn の `MultiTaskLasso`、`MultiTaskElasticNet`
(`l1_ratio` 経由)、`MultiTaskLassoCV`、`MultiTaskElasticNetCV` に
対応。罰則が W の各特徴行をタスク横断で束ねるため、座標更新は行の
L2 ノルムに対するブロック軟しきい値になります。C = X'Y − GW は
単一タスクの C と全く同様にタスクごとに維持され、Gram の下流は n 行に
触れません — カーネルは同じ翻訳済み Scheme(`mt-descend`)です。
fold は独立で、降下(ctypes)も積(BLAS)も GIL を放すので、`n_jobs`
スレッドが CV を fold 横断でスケールさせます。既定は sklearn の
`n_jobs=None` と同じ逐次で、ベンチは双方 BLAS 1 スレッド固定。GPU が
あれば CV 格子は `CovLassoCV` と全く同様に 1 回の起動 — (fold, alpha)
セルごとにブロック 1 つ、p × T の係数ブロックは共有メモリ
(`force_cpu` で降りられます)。プロトコルは上と同じ、タスク数 8、
単発 fit は alpha = 0.1 lambda_max、CV は両者同一の 100 alpha 格子:

| 推定器 | n | p | 当方 | 当方 `n_jobs=5` | 当方 CUDA | sklearn |
|---|---|---|---|---|---|---|
| MultiTaskLasso | 100,000 | 200 | 0.14 秒 | -- | -- | 0.76 秒 |
| MultiTaskLasso | 100,000 | 500 | 0.53 秒 | -- | -- | 1.7 秒 |
| MultiTaskLassoCV | 1,800 | 200 | 1.4 秒 | 0.51 秒 | 0.07 秒 | 0.42 秒 |
| MultiTaskLassoCV | 100,000 | 200 | 1.6 秒 | 0.64 秒 | 1.3 秒 | 74 秒 |
| MultiTaskElasticNetCV | 1,800 | 200 | 1.4 秒 | 0.49 秒 | 0.08 秒 | 0.75 秒 |
| MultiTaskElasticNetCV | 100,000 | 200 | 1.6 秒 | 0.68 秒 | 1.3 秒 | 162 秒 |

(`MultiTaskElasticNet` の単発 fit は `MultiTaskLasso` と同時間。全列を
上の `CovLassoCV` 表と同じ空いた機械で一度に取った値、sklearn 1.9.1。
scikit-learn の multitask 推定器には Gram 経路がなく — path のコードが
2 次元の目的変数では `precompute=False` に落とす、"No Gram variant of
multi-task exists right now" — sklearn 列は全 n で生 X 上の降下です。
`LassoCV` では伸びなかった n で伸びるのはそのため。)
n=1,800 の逐次 CV は sklearn より遅い — 既定 tol=1e-8
は sklearn の 1e-4 の双対ギャップ停止より多く掃引し、そのサイズでは
節約できる行がない — そして GPU 格子は全体を 0.1 秒で済ませます。
n=100,000 では Gram 経路が 46 倍・100 倍先行し、絶対時間は n=1,800
からほぼ変わりません。そこでの CUDA 列は Gram の積で、CPU パスが作る
のと同じものです。係数は厳しい tol で sklearn と 1e-15
一致、CV 対も同じ alpha を選び係数は 1e-13 一致です。

## どちらのメソッドか

`fit_path` は 1 本のパスを歩き、各 lambda は前の解から始まります。降下は
正確に再開できるので、最初の 1 つを過ぎれば lambda あたりの費用はほとんど
ありません。`fit_path_batch` はすべての lambda をゼロから解きます。分割が
異なり、lambda をまたぐ暖かい開始が使えない交差検証の格子が必要とするのは
こちらです。問題どうしが独立なので、まとめて GPU に渡せます。

p=200、1800 行、400 個の lambda のパスで、RTX 4090 と i9-10900X の場合:

| 呼び出し | 時間 |
|---|---|
| `fit_path` (暖かい、逐次) | 0.091 秒 |
| `fit_path_batch` (GPU) | 0.047 秒 |
| `fit_path_batch(force_cpu=True)` | 0.178 秒 |

GPU と CPU は 2e-14 まで一致し、目的関数は同じ格子上で scikit-learn の
`lasso_path` と 3e-17 の範囲で一致します。

## Elastic net と Ridge

同じ Gram 行列は、さらに 2 つの推定器にも使えます。`fit_path` と
`fit_path_batch` は `l1_ratio` (scikit-learn の混合パラメータ) を
取ります。罰則の L2 側は更新の分母にしか入らないので、elastic net は
GPU 経路も含めて同一の機構の上で走り、`l1_ratio=1` はビット単位で
lasso と同じです。

`CovRidge` は閉形式です。対称固有分解を 1 回行えば、以降 alpha
あたり O(p^2) で済むので、数千個の alpha も 1 個分の費用で出ます。
目的関数は scikit-learn の `Ridge` (`fit_intercept=False`。lasso と
違い行数では割りません) と一致し、機械精度まで合います。

```python
path = model.fit_path(lambdas, l1_ratio=0.5)   # elastic net
ridge = CovRidge(X, y)
betas = ridge.fit_path(ridge.alpha_grid())     # ridge のパス全体
```

実測(リポジトリの `bench/ridge-enet-compare.py`: AR(1) 設計、罰則 20 本、
Gram 行列をどこで作るにせよそれ込みの呼び出し全体、1 コア、3 回の最良値):

| n × p                                        | 1,800 × 200 | 5,000 × 1000 | 100,000 × 200 | 100,000 × 500 |
|----------------------------------------------|-------------|--------------|---------------|---------------|
| elastic net、`CovLasso.fit_path(l1_ratio=0.5)`、tol 1e-8 | 0.007 秒 | 0.092 秒 | 0.11 秒    | 0.40 秒       |
| elastic net、sklearn `enet_path(precompute=True)`、tol 1e-4 | 0.005 秒 | 0.099 秒 | 0.23 秒 | 0.74 秒       |
| ridge、`CovRidge.fit_path(alphas)`           | 0.004 秒    | 0.21 秒      | 0.10 秒       | 0.41 秒       |
| ridge、sklearn `Ridge(alpha).fit` を alpha ごと | 0.060 秒 | 2.05 秒      | 3.37 秒       | 11.2 秒       |
| ridge、sklearn `RidgeCV(alphas)`(LOO のパス) | 0.093 秒   | 3.40 秒      | 5.38 秒       | 19.0 秒       |

elastic net は両側とも同じ座標降下なので、2 行の差は掃引ではなく Gram と
暖かいパスの分です: 小さい n では同等、10 万行で 1.8〜2.2 倍、こちらは
厳しい参照との差が 2e-10 以内、scikit-learn の既定の許容誤差では 6e-4 以内。
ridge の行はパス全体を、利用者が書く形 — alpha ごとに `Ridge.fit`、毎回
X'X を作って解く O(np² + p³) — と比べているので、差はパスの差です:
10〜33 倍、一致は 1e-14。`RidgeCV` は規模感のために置いたもの(パスを返さず
LOO で alpha を 1 つ選ぶ)。どちらも GPU では走りません。ridge は固有分解
1 回、elastic net の掃引は lasso のものです。elastic net の GPU 格子は
`fit_path_batch(l1_ratio=..)` です。

## 1 個抜きの ridge: `GramRidgeCV`

`GramRidgeCV` は scikit-learn の `RidgeCV`(`cv=None`)です。1 個抜きの平均二乗誤差が
最小の alpha を、行ごとに当てはめ直さずに選びます。中心化した Xc と
H = Xc (Xc'Xc + alpha I)^-1 Xc'(切片ありなら + 1/n)で、1 個抜きの残差は
(y - yhat) / (1 - diag H) です。固有分解 1 回で、どの alpha でも
H = Z diag(1 / (lam + alpha)) Z' と書けます。n > p なら Xc'Xc = V diag(lam) V' から
Z = Xc V(X'X は dsyrk)、そうでなければ Xc Xc' = Q diag(mu) Q' から Z = Q diag(sqrt mu)。
すると全 alpha の diag H と yhat は、W[k, a] = 1 / (lam_k + alpha_a) として
(Z o Z) W と Z (R o W) の 2 つの積です。alpha の数だけの計算が dgemm 1 回になり、
scikit-learn は numpy で alpha ごとに回します(`examples/kernel-only/ridge-gcv.scm`、
BLAS 版の固有分解は LAPACK の dsyevd)。

```python
from scm2cpp_learn import GramRidgeCV
m = GramRidgeCV(alphas=np.logspace(-2, 4, 50)).fit(X, y)
m.alpha_, m.best_score_, m.coef_, m.intercept_
```

`fit_intercept`、`gcv_mode`(`"svd"` / `"eigen"` で 2 つの Z を選ぶ)、`store_cv_results`、
`alpha_per_target` を取り、目的変数は 1 本でも複数でも構いません。`cv` と `scoring` は
None のままにします。選ぶ alpha は scikit-learn と同じで、係数は 1e-12、`cv_results_` は
相対 1e-7(補間に近い横長の場合)まで一致します。実測(`bench/eigen-compare.py`、
MKL 版、3 回の最良):

| 場合 | scikit-learn `RidgeCV` | `GramRidgeCV` | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| 200,000 x 200、alpha 3 個 | 2.04 秒 | 0.80 秒 | 2.6 倍 | 3.6 倍 |
| 200,000 x 200、alpha 50 個 | 26.6 秒 | 0.96 秒 | 27.7 倍 | 29.0 倍 |
| 20,000 x 500、alpha 50 個 | 9.64 秒 | 0.33 秒 | 28.9 倍 | 29.2 倍 |
| 2,000 x 5,000、alpha 50 個 | 3.16 秒 | 1.47 秒 | 2.1 倍 | 4.5 倍 |

## カーネル PCA: `GramKernelPCA`

`GramKernelPCA` は scikit-learn の `KernelPCA` です。カーネル行列(linear、rbf、poly、
sigmoid、cosine、precomputed)を特徴空間で中心化し、大きい方からの固有対を svd_flip の符号で
求めます(`examples/kernel-only/kernel-pca.scm`)。違うのは固有対の求め方です。

- 200 行より多く、10 成分未満(scikit-learn が ARPACK、つまり 1 本ずつの行列ベクトル積の
  Lanczos を使うところ): c + 25 列の部分空間反復。1 歩が dgemm 1 回で、残差 |K u - lam u|
  がすべて最大値の 1e-12 以下になったら止めます(届かなければ密の経路へ)。
- それ以外: LAPACK の dsyevr で必要な番号の範囲だけ。scikit-learn が呼ぶ scipy の
  `eigh(subset_by_index=..)` と同じものです。
- 線形カーネルで成分数が特徴数以下、n > p のとき: p x p の Xc'Xc から(Xc Xc' の固有ベクトルは
  Xc v / sqrt(lam))。scikit-learn は n x n のカーネル行列を作ります。

```python
from scm2cpp_learn import GramKernelPCA
Z = GramKernelPCA(5, kernel="rbf", gamma=0.05).fit_transform(X)
```

固有値、固有ベクトル、変換結果は、どのカーネルでも scikit-learn と 1e-12 まで一致します。
`inverse_transform` はありません。実測(`bench/eigen-compare.py`、MKL 版、3 回の最良):

| 場合 | scikit-learn `KernelPCA` | `GramKernelPCA` | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| rbf、3,000 x 20、5 成分 | 1.11 秒(ARPACK) | 0.35 秒(部分空間反復) | 3.2 倍 | 3.0 倍 |
| rbf、6,000 x 20、5 成分 | 4.63 秒(ARPACK) | 1.33 秒(部分空間反復) | 3.5 倍 | 4.2 倍 |
| rbf、3,000 x 20、50 成分 | 3.48 秒(密) | 3.63 秒(密) | 1.0 倍 | 1.2 倍 |
| linear、5,000 x 50、10 成分 | 19.8 秒(5,000 x 5,000 に ARPACK) | 0.002 秒(X'X) | 10,000 倍 | 2,100 倍 |

線形の行の差はアルゴリズム(n x n の問題と p x p の問題)によるもので、コードの速さではありません。

## 線形判別分析: `GramLDA`

`GramLDA` は scikit-learn の `LinearDiscriminantAnalysis` で、n x p の計算を Gram 行列に
移したものです(`examples/kernel-only/lda.scm`)。1 回のパスでクラス平均と X'X(dsyrk)を
作り、クラス内共分散を Sw = (X'X - sum_k n_k mu_k mu_k') / n とします。あとは各ソルバの
手順を p x p の行列で行います。

- `"svd"`(既定): 標準化したクラス内の設計行列 Xc D^-1 / sqrt(n)(n x p)の SVD を取る
  ところを、その右特異ベクトルと特異値が D^-1 Sw D^-1 の固有ベクトルと固有値の平方根で
  あることから、p x p の固有値問題 1 回(dsyevd)にします。2 回目の(クラス数 x 階数の)
  SVD と係数は scikit-learn と同じです。
- `"lsqr"`: Sw W = M' を Cholesky で解きます。
- `"eigen"`: Sb v = lam Sw v を解きます(`sym-eigen-gen`、LAPACK の dsygvd)。

```python
from scm2cpp_learn import GramLDA
clf = GramLDA().fit(X, y)          # solver="svd"
clf.predict(X), clf.transform(X)
```

`shrinkage` は None か小数です(Sw について線形なので Gram の経路のまま使えます)。"auto" は
ありません。`priors` を与えるとクラスごとに Gram を作ります。係数、切片、確率、
explained_variance_ratio_ は scikit-learn と 1e-12 まで、予測は完全に一致し、`transform` は
列ごとの符号を除いて一致します。実測(`bench/eigen-compare.py`、MKL 版、3 回の最良):

| 場合 | scikit-learn | `GramLDA` | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| svd(既定)、200,000 x 100、5 クラス | 4.80 秒 | 0.092 秒 | 52 倍 | 35 倍 |
| svd、50,000 x 500、10 クラス | 4.07 秒 | 0.25 秒 | 16 倍 | 14 倍 |
| lsqr、200,000 x 100、5 クラス | 0.42 秒 | 0.089 秒 | 4.7 倍 | 8.9 倍 |
| eigen、200,000 x 100、5 クラス | 0.56 秒 | 0.094 秒 | 6.0 倍 | 12 倍 |

## 打ち切り SVD: `GramTruncatedSVD`

`GramTruncatedSVD` は scikit-learn の `TruncatedSVD` を密な X で計算します
(`examples/kernel-only/truncated-svd.scm`)。X'X(dsyrk。横長なら X X')の上位の固有対を
dsyevr で必要な番号の範囲だけ求め、変換後のデータを dgemm 1 回で作り、符号は svd_flip です。
答えは厳密な打ち切り SVD で、`algorithm="arpack"` が求めるものです。既定の `"randomized"` は
その近似です。arpack とは成分が 1e-13 まで一致し、randomized とはその誤差の分だけずれます
(値がゆっくり下がるスペクトルで最大 1.3)。実測(`bench/eigen-compare.py`、MKL 版、3 回の最良):

| 場合 | scikit-learn | `GramTruncatedSVD` | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| 200,000 x 100、10 成分、randomized | 1.16 秒 | 0.22 秒 | 5.4 倍 | 7.0 倍 |
| 200,000 x 100、10 成分、arpack | 4.46 秒 | 0.22 秒 | 20 倍 | 25 倍 |
| 50,000 x 500、20 成分、randomized | 1.27 秒 | 0.39 秒 | 3.3 倍 | 5.1 倍 |
| 50,000 x 500、20 成分、arpack | 10.1 秒 | 0.41 秒 | 24 倍 | 21 倍 |
| 5,000 x 2,000、20 成分、randomized | 0.46 秒 | 0.96 秒 | 0.5 倍 | 3.5 倍 |
| 5,000 x 2,000、20 成分、arpack | 5.17 秒 | 1.01 秒 | 5.1 倍 | 9.1 倍 |

厳密な経路の費用は O(n p^2 + p^3) です。特徴が多く(ここでは 2,000)成分が少ないと
randomized の方が仕事が少なく、1 コアではその精度と引き換えに速くなります。疎な X は
まだ受け付けません。

## PLS と CCA: `GramPLSRegression`、`GramPLSCanonical`、`GramCCA`、`GramPLSSVD`

scikit-learn の `cross_decomposition` の推定器を、交差積の上で計算します
(`examples/kernel-only/pls.scm`)。NIPALS がブロックに掛けるのは重みのベクトルだけで、
その積はどれも Cxx = X'X、Cxy = X'Y、Cyy = Y'Y とベクトルの積になります(Y のスコアは係数
ベクトル c で Y c と書けるので X'(Y c) = Cxy c)。収縮も 3 つの行列の階数 1 の更新です
(a = Cxx w、b = Cxy'w、s2 = w'Cxx w として、回帰の収縮は Cxx -= a a'/s2、Cxy -= a b'/s2、
Cyy -= b b'/s2)。このため X と Y は 3 つの積(dsyrk と dgemm)のために 1 回読むだけで、
その後の冪乗反復は 1 回 O(p^2 + pq + q^2) です。scikit-learn は 1 回 O(n(p + q)) かかります。
CCA のモード B は pinv(X) y = Cxx^+ X'y で、Cxx^+ はその固有分解から作ります。PLSSVD は
Cxy の SVD です。

```python
from scm2cpp_learn import GramPLSRegression, GramCCA
pls = GramPLSRegression(n_components=5).fit(X, Y)
pls.predict(X), pls.transform(X), pls.x_scores_
```

重み、負荷、回転、係数、スコア、変換結果は scikit-learn と 1e-13 まで一致し、反復回数も同じです。
1 つだけ切り捨ての基準が違います。収縮したブロックは階数がちょうど 1 落ち、SVD ではそれが eps
程度の特異値に見えますが、Gram では eps lam_max 程度の固有値に見えます。そのためモード B の
pinv では 1e3 eps lam_max 未満の固有値も捨てます(最大の約 5e-7 未満の特異値。scikit-learn の
基準は 2.2e-10)。実測(`bench/eigen-compare.py`、MKL 版、3 回の最良):

| 場合 | scikit-learn | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| PLSRegression、200,000 x 100 -> 5、5 成分 | 5.64 秒 | 0.26 秒 | 21 倍 | 19 倍 |
| PLSCanonical、200,000 x 100 -> 5、5 成分 | 5.63 秒 | 0.14 秒 | 40 倍 | 59 倍 |
| CCA、200,000 x 100 -> 5、5 成分 | 31.9 秒 | 0.14 秒 | 220 倍 | 190 倍 |
| PLSSVD、200,000 x 100 -> 5、5 成分 | 0.28 秒 | 0.14 秒 | 2.0 倍 | 4.0 倍 |
| PLSRegression、50,000 x 500 -> 10、10 成分 | 45.5 秒 | 0.75 秒 | 61 倍 | 57 倍 |
| PLSCanonical、50,000 x 500 -> 10、10 成分 | 45.3 秒 | 0.60 秒 | 76 倍 | 100 倍 |
| CCA、50,000 x 500 -> 10、10 成分 | 132 秒 | 1.21 秒 | 109 倍 | 151 倍 |
| PLSSVD、50,000 x 500 -> 10、10 成分 | 0.34 秒 | 0.34 秒 | 1.0 倍 | 3.4 倍 |

PLSSVD は双方とも X'Y の SVD 1 回なので、差は積だけです。

## 因子分析: `GramFactorAnalysis`

scikit-learn の `FactorAnalysis` を共分散の上で(`examples/kernel-only/fa.scm`)。scikit-learn は
反復ごとに n x p の Xc / (sqrt(psi) sqrt(n)) の SVD を取りますが、その特異値の 2 乗と右特異
ベクトルは D^-1 C D^-1(C = Xc'Xc / n、D = diag(sqrt psi))の固有対です。そこで C を 1 回作り
(dsyrk)、反復は p x p の行列の上位 `n_components` 個の固有対(dsyevr)と、scikit-learn と同じ
成分・対数尤度・psi の更新だけになります。固有分解は厳密で、`svd_method="lapack"` と 1e-13 で
一致し反復回数も同じです。既定の `"randomized"` はそれを近似するので、その精度で一致します
(ここでは psi で 1e-6)。回転(varimax、quartimax)、`transform`、`score`、`get_covariance`、
`get_precision` は scikit-learn と同じです。

```python
from scm2cpp_learn import GramFactorAnalysis
fa = GramFactorAnalysis(n_components=10).fit(X)
fa.components_, fa.noise_variance_, fa.transform(X)
```

計測(`bench/eigen-compare.py`、MKL 版、2 回の最良。ほかのジョブでロードアベレージ 10〜16):

| ケース | scikit-learn | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| FactorAnalysis(randomized)、200,000 x 100、10 因子 | 7.06 秒 | 0.11 秒 | 62 倍 | 56 倍 |
| FactorAnalysis(lapack)、200,000 x 100、10 因子 | 28.4 秒 | 0.10 秒 | 286 倍 | 219 倍 |
| FactorAnalysis(randomized)、50,000 x 500、20 因子 | 4.37 秒 | 0.33 秒 | 13 倍 | 28 倍 |
| FactorAnalysis(lapack)、50,000 x 500、20 因子 | 22.0 秒 | 0.33 秒 | 67 倍 | 106 倍 |

## 最小二乗: `GramLinearRegression`

scikit-learn の `LinearRegression` を Gram 行列で(`examples/kernel-only/linreg.scm`)。Xc'Xc と
Xc'y を 1 回の走査で作り、列の尺度をそろえた正規方程式を Cholesky(dposv)で解きます。
scikit-learn は n x p の設計行列に LAPACK の gelsd をかけます。正規方程式は条件数を 2 乗にするので、
尺度をそろえた Gram の条件数(dpocon の推定)が 1e6 以下で(相対誤差は 1e-10 程度に収まる)
`tol` で階数が落ちていないときだけその答えを使い、そうでないときと `positive=True` では
scikit-learn と同じ当てはめ(gelsd か nnls)をします。`rank_` と `singular_` は最初に読まれたときに
Gram の固有値から求めます。疎な X も受けます(下記)。

計測(`bench/eigen-compare.py`、上と同じ):

| ケース | scikit-learn | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| LinearRegression、500,000 x 100 | 7.25 秒 | 0.39 秒 | 19 倍 | 19 倍 |
| LinearRegression、200,000 x 500 | 10.9 秒 | 1.15 秒 | 9.5 倍 | 50 倍 |
| LinearRegression、200,000 x 100、10 目的変数 | 2.83 秒 | 0.17 秒 | 17 倍 | 18 倍 |
| LinearRegression、20,000 x 2,000 | 12.3 秒 | 1.41 秒 | 8.7 倍 | 123 倍 |

係数は 1e-13 で一致します。

## 分位点回帰: `FrischNewtonQuantileRegressor`

scikit-learn の `QuantileRegressor` を内点法で(`examples/kernel-only/quantile.scm`)。目的関数は
同じで、`quantile` でのチェック損失の平均に係数の L1 ノルムの `alpha` 倍を足したもの(切片には
罰則なし)です。これを双対の線形計画の上で、Portnoy と Koenker(1997)の Frisch-Newton
予測子・修正子法で最小にします。scikit-learn はこの線形計画を scipy の `linprog` 経由で HiGHS に
渡し、既定の `solver="highs"` では HiGHS の双対単体法が走ります。こちらの 1 反復は設計行列の
重み付き Gram 行列 1 つ(dsyrk)と Cholesky の求解(dposv)で、行数によらず 15〜45 反復ほどで
終わります。L1 罰則は係数 1 つにつき 1 行を足して表し、`sample_weight` は行に掛けます。

内点法は解の近くで止まり、線形計画の頂点には乗りません。そこで、止まった点(双対ギャップが
目的関数値の `tol` 倍以下)を、それが指している頂点に移します。双対変数が上下限から最も離れている
行を未知数の数だけ取ると正方の連立方程式になり(その中の罰則の行は対応する係数を厳密な 0 に
します)、同じ Scheme ファイルのガウス消去(`lu-solve`)で解きます。目的関数が上がらなければ
その頂点を答えにします。これで係数は単体法が返すものと同じになります(0 の位置が同じで、残りは
丸め誤差まで一致)。結果は、返す係数と双対変数から計算し直した双対ギャップで検査します。検査に
通らないとき(列の階数が落ちた設計行列、`alpha=0` で列が行より多い場合)は、scikit-learn と同じ
線形計画を `linprog` で解きます(`solver` と `solver_options` はこのときだけ使います)。最小点が
1 つに決まらない問題では、同じ目的関数値の別の最小点を返すことがあります。X は密のみです。

計測(`bench/quantile-compare.py`。X は正規乱数、y は線形モデルに自由度 3 の t 分布の雑音。
`taskset` で `--threads 1`、および `--threads all`。MKL 版、scikit-learn 1.9.1、ロードアベレージ
3〜8、3 回の最良、scikit-learn が 5 秒を超える場合は 1 回)。時間は 1 コアのものです。
scikit-learn の既定のソルバとの比較:

| ケース | scikit-learn | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| 1,000 x 20、分位 0.5、alpha 0 | 0.12 秒 | 0.002 秒 | 56 倍 | 42 倍 |
| 5,000 x 20、分位 0.5、alpha 0 | 2.00 秒 | 0.012 秒 | 174 倍 | 232 倍 |
| 20,000 x 20、分位 0.5、alpha 0 | 27.8 秒 | 0.058 秒 | 479 倍 | 836 倍 |
| 20,000 x 20、分位 0.9、alpha 0 | 27.0 秒 | 0.074 秒 | 363 倍 | 672 倍 |
| 20,000 x 20、分位 0.5、alpha 0.01 | 20.3 秒 | 0.081 秒 | 251 倍 | 437 倍 |
| 20,000 x 100、分位 0.5、alpha 0 | 221 秒 | 0.43 秒 | 515 倍 | 1549 倍 |
| 20,000 x 100、分位 0.1、alpha 0.005 | 63.2 秒 | 0.78 秒 | 81 倍 | 331 倍 |

`QuantileRegressor(solver="highs-ipm")`(HiGHS の内点法)との比較(`--solver highs-ipm --big`):

| ケース | scikit-learn、highs-ipm | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| 1,000 x 20、分位 0.5、alpha 0 | 0.09 秒 | 0.002 秒 | 41 倍 | 34 倍 |
| 5,000 x 20、分位 0.5、alpha 0 | 0.68 秒 | 0.014 秒 | 50 倍 | 81 倍 |
| 20,000 x 20、分位 0.5、alpha 0 | 4.49 秒 | 0.062 秒 | 73 倍 | 111 倍 |
| 20,000 x 20、分位 0.9、alpha 0 | 7.80 秒 | 0.077 秒 | 101 倍 | 188 倍 |
| 20,000 x 20、分位 0.5、alpha 0.01 | 6.46 秒 | 0.086 秒 | 75 倍 | 146 倍 |
| 20,000 x 100、分位 0.5、alpha 0 | 32.0 秒 | 0.51 秒 | 62 倍 | 205 倍 |
| 20,000 x 100、分位 0.1、alpha 0.005 | 63.4 秒 | 0.95 秒 | 67 倍 | 265 倍 |
| 100,000 x 100、分位 0.5、alpha 0 | 286 秒 | 2.76 秒 | 104 倍 | 354 倍 |

scikit-learn の時間はコア数でほとんど変わりません(20,000 x 100、分位 0.5 で 225 秒と 28 秒)。
20 コアの比はパッケージの dsyrk がスレッドで走る分です。どの行でも目的関数値は相対 4e-16、
係数は 5e-14 まで一致します。

## ラグからの予測: `LagRidge`、`lag_moments`

系列をその過去から線形に予測するのは、窓の上のリッジ回帰です。設計行列の行 i は
`y[i:i+L]`、目的はその先の H 個 `y[i+L:i+L+H]`。行列として作る
(`sliding_window_view`)と、T 行について X'X と X'Y に O(T L (L + H))
かかり、行列そのものが T x L になります。しかしどちらの要素も、t の区間に
わたる積 `y[t] * y[t+d]` の和であり、同じラグ d の区間は始点が違うだけです。
つまりそのラグの累積和の 2 点の間にある分です。

`examples/kernel-only/lag-gram.scm` は積率を定義どおり
(`g[j][k] = sum_i a[j+i] * b[k+i]`、3 つのループ)に書き、`--derive` が
それをこの形にします。2 つの列和も、Gram の各ラグも、累積和から求めます。
O((n + wj)(wj + wk)) で窓はどこにも作りません。窓が少なくて表のほうが高く
つく場合は、実行時のコスト比較が元のループを選びます。
`lag_moments(a, wj, wk, b=None, n=None)` がその関数、`LagRidge` が
その上のリッジです。

```python
import numpy as np
from scm2cpp_learn import LagRidge

y = np.cumsum(np.random.default_rng(0).standard_normal(20000))
model = LagRidge(n_lags=336, horizon=96, alpha=1.0).fit(y)
model.forecast()             # y の終わりの先の 96 個
model.predict(windows)       # (m, 336) -> (m, 96)
model.coef_                  # (96, 336): ホライズン x ラグ
```

フィットは窓の上の scikit-learn の `Ridge(alpha)` と同じもの(同じ目的関数、
切片には罰則なし、ホライズンごとに 1 つの目的)で、丸め誤差まで一致します。
(T, C) の系列は C チャネルです。`channels="pooled"` は全チャネルの窓に 1 つの
モデルを当て(あるチャネルを別のチャネルに回帰することはしません)、
`"separate"` はチャネルごとに 1 つ。`center="last"` は窓の最新の値を窓と目的
から引いて回帰し、予測に戻します。`center="mean"` は窓の平均で同じことを
します。どちらも窓について線形なので積率の上で行い、`coef_` / `intercept_`
は元のままの窓からの写像の係数です。

窓の行列の上の `Ridge(alpha=1)`(行列を作る時間を含む)と、同じ行列の上の
このパッケージの `GramRidge` との比較です(`bench/lag-ridge-compare.py`。
ETT の 1 時間値と 15 分値の長さの合成系列。両側 1 スレッド、他の仕事で
混んでいる機械)。

| 系列 x チャネル | ラグ | ホライズン | 窓 | Ridge | GramRidge | LagRidge | 比 | 差 |
|---|---|---|---|---|---|---|---|---|
| 17,420 x 1 | 96 | 96 | 17,229 | 0.0355 秒 | 0.0251 秒 | 0.0055 秒 | 6 倍 | 5e-14 |
| 17,420 x 1 | 336 | 96 | 16,989 | 0.116 秒 | 0.105 秒 | 0.0157 秒 | 7 倍 | 1e-13 |
| 17,420 x 1 | 720 | 720 | 15,981 | 0.525 秒 | 0.426 秒 | 0.0681 秒 | 8 倍 | 2e-13 |
| 17,420 x 7 | 336 | 96 | 118,923 | 0.931 秒 | 0.875 秒 | 0.0982 秒 | 9 倍 | 1e-12 |
| 69,680 x 1 | 96 | 96 | 69,489 | 0.133 秒 | 0.108 秒 | 0.0201 秒 | 7 倍 | 4e-13 |
| 69,680 x 1 | 336 | 96 | 69,249 | 0.46 秒 | 0.429 秒 | 0.0544 秒 | 8 倍 | 8e-13 |
| 69,680 x 1 | 720 | 96 | 68,865 | 1.18 秒 | 1.21 秒 | 0.117 秒 | 10 倍 | 1e-12 |
| 69,680 x 1 | 720 | 720 | 68,241 | 3.14 秒 | 1.99 秒 | 0.178 秒 | 18 倍 | 1e-12 |

差は、系列の最後の 200 窓での 2 つのモデルの予測の差の最大を、予測値の最大で
割ったものです。同じ機械で BLAS を 4 スレッドにしても `Ridge` は速くなりません
でした(0.05〜3.0 秒)。カーネルはどちらでも 1 スレッドです。0 から離れた系列の
積率は、中心化したあとに残る値よりずっと大きくなるので、`LagRidge` は先に系列の
中央値を引きます(切片に戻します。平均だと、外れ値 1 つで動いてしまいます)。
`fit_intercept=False` で中心化もしない場合は、窓の X'X と同じく与えられた
系列そのままの和になります。

## 変化点: `Pelt`、`Binseg`

系列の水準が変わる位置を探します。区間のコストは標本とその平均との距離の二乗和
([ruptures](https://github.com/deepcharles/ruptures) ライブラリの `"l2"` コスト)で、
2 つのクラスはそのコストの上の ruptures の `Pelt` と `Binseg` です。インターフェースも
ruptures と同じです。

```python
import numpy as np
from scm2cpp_learn import Pelt, Binseg

rng = np.random.default_rng(0)
signal = np.repeat([0.0, 4.0, 1.0, 5.0], 500) + rng.standard_normal(2000)
Pelt(min_size=2, jump=5).fit(signal).predict(pen=20)       # [500, 1000, 1500, 2000]
b = Binseg(min_size=2, jump=5).fit(signal)
b.predict(n_bkps=3)                                        # [500, 1000, 1500, 2000]
b.cuts_                                                    # [500, 1500, 1000]: 切った順
```

`Pelt` は「コスト + 変化点ごとの `pen`」が最小の分割を返します(PELT、Killick・
Fearnhead・Eckley 2012。区間の終点についての動的計画法から、もう勝てない始点を
除いたもの)。`Binseg` は 1 区間から始めて、各回、コストを最も下げる切れ目を入れます。
`n_bkps` 個切る、利得が `pen` 以下になる、残りのコストが `epsilon` 以下になる、の
どれかで止まります。どちらも ruptures と同じく区間の終点を順に返し、最後は n です。
(n, d) の信号は 1 標本が d 個の値。区間は `min_size` 標本以上、切れ目は `jump` の
倍数の位置です。ruptures が拒むパラメータ(`BadSegmentationParameters`)は
`ValueError` になります。

`examples/kernel-only/changepoint.scm` は 2 つの探索を、コストを定義どおり(区間に
わたる和をループとして)書いたものです。`-I y,r` を付けて翻訳すると、和はどれも探索の
前に 1 回作る累積和の 2 点の差になり、コスト 1 つが区間の長さによらず d + 1 回の
引き算です。ruptures の `Pelt` と `Binseg` はコストのたびに区間の標本をなめます
(numpy の `var`、候補ごとに 1 回)。線形カーネルの `KernelCPD` は同じコストを累積和の
上で C で計算するもので、`jump` は 1 に固定です。

ruptures 1.1.9 との比較です(`bench/changepoint-compare.py`。雑音を載せた区分的に
一定の信号、罰則 3 d log n。1 スレッド、他の仕事で混んでいる機械)。罰則付きコスト
最小の分割で、ruptures の `Pelt` と `Pelt` は `min_size=2, jump=5`、`KernelCPD` と
`Pelt` は `min_size=2, jump=1`。

| 標本 x 値 | 変化点 | ruptures.Pelt | Pelt | 比 | 変化点 | KernelCPD | Pelt、jump 1 | 比 | 変化点 |
|---|---|---|---|---|---|---|---|---|---|
| 2,000 x 1 | 10 | 0.264 秒 | 0.000164 秒 | 1611 倍 | 同じ | 0.00582 秒 | 0.00194 秒 | 3.0 倍 | 同じ |
| 5,000 x 1 | 25 | 0.909 秒 | 0.000374 秒 | 2429 倍 | 同じ | 0.0194 秒 | 0.00628 秒 | 3.1 倍 | 同じ |
| 5,000 x 3 | 25 | 1.19 秒 | 0.00068 秒 | 1748 倍 | 同じ | 0.018 秒 | 0.00696 秒 | 2.6 倍 | 同じ |
| 20,000 x 1 | 100 | 8.06 秒 | 0.00275 秒 | 2937 倍 | 同じ | 0.153 秒 | 0.0513 秒 | 3.0 倍 | 同じ |
| 20,000 x 1 | 5 | 55.4 秒 | 0.0177 秒 | 3124 倍 | 同じ | 1.16 秒 | 0.394 秒 | 2.9 倍 | 同じ |
| 20,000 x 3 | 100 | 8.06 秒 | 0.00396 秒 | 2037 倍 | 同じ | 0.145 秒 | 0.0615 秒 | 2.4 倍 | 同じ |
| 100,000 x 1 | 500 | - | 0.0133 秒 | - | - | 0.728 秒 | 0.231 秒 | 3.1 倍 | 同じ |
| 100,000 x 3 | 500 | - | 0.0263 秒 | - | - | 0.762 秒 | 0.339 秒 | 2.2 倍 | 同じ |
| 100,000 x 1 | 5 | - | 0.397 秒 | - | - | 29.2 秒 | 10.2 秒 | 2.9 倍 | 同じ |

真の変化点の数までの二分分割、`min_size=2, jump=5`。

| 標本 x 値 | 切れ目 | ruptures.Binseg | Binseg | 比 | 切れ目 |
|---|---|---|---|---|---|
| 2,000 x 1 | 10 | 0.0953 秒 | 0.000188 秒 | 508 倍 | 同じ |
| 5,000 x 1 | 25 | 0.417 秒 | 0.000238 秒 | 1751 倍 | 同じ |
| 5,000 x 3 | 25 | 0.763 秒 | 0.000473 秒 | 1614 倍 | 同じ |
| 20,000 x 1 | 100 | 2.7 秒 | 0.000894 秒 | 3016 倍 | 同じ |
| 20,000 x 1 | 5 | 1.02 秒 | 0.000516 秒 | 1975 倍 | 同じ |
| 20,000 x 3 | 100 | 16 秒 | 0.00183 秒 | 8752 倍 | 同じ |
| 100,000 x 1 | 500 | 40.9 秒 | 0.00587 秒 | 6980 倍 | 同じ |
| 100,000 x 3 | 500 | 254 秒 | 0.0142 秒 | 17907 倍 | 同じ |
| 100,000 x 1 | 5 | 11.2 秒 | 0.00185 秒 | 6037 倍 | 同じ |

「変化点」「切れ目」の列は、両者が同じ変化点を返したかどうかです。`Pelt` は始点を
「そこで切ることが可能になった最初の終点」からしか外さないので、`min_size` と
`jump` が何であっても最適です(乱数の信号 1,475 通りで枝刈りなしの動的計画法と一致)。
ruptures の `Pelt` はすぐに外すので、同じ種類の信号 1,471 通りのうち 17 通りで
目的関数値の高い分割を返しました(最大 1.5%)。`Binseg` の切れ目は ruptures と同じです
(利得が等しい場合を含め 1,373 通りすべて)。累積和は信号全体にわたるので、`fit` は
先に列ごとの平均を引きます(コストは水準によりません)。

## 疎な X

`GramLasso`、`GramElasticNet`、`GramRidge`、`GramLinearRegression`、`GramTruncatedSVD` は
scipy.sparse の X を受けます(形式は何でもよく、カーネルには CSR が渡ります)。X'X は
`examples/kernel-only/sparse.scm` の `csr-gram`(各行の外積を上三角へ、行を順に、行の塊を
スレッドごとの別々の G へ)で、X'y と X B は `csr-mm` で作ります。切片は n xm xm' の補正で、
scikit-learn の疎な座標降下法も X を中心化しません。X'X のあとは密な場合と同じ当てはめなので、
答えは密な X のときと 1e-15 で一致し、厳密です。scikit-learn の疎な Ridge と LinearRegression は
反復法(sparse_cg、lsqr)で、scikit-learn 自身の密な答えとはその許容誤差(ここでは 1e-5 と 1e-7)
までしか一致しません。

計測(`bench/sparse-compare.py`、MKL 版、2 回の最良。ロードアベレージ 10〜29):

| ケース | scikit-learn | パッケージ | 比、1 コア | 比、20 コア |
|---|---|---|---|---|
| Lasso、200,000 x 200、5% が非零 | 0.16 秒 | 0.067 秒 | 2.4 倍 | 2.6 倍 |
| ElasticNet、200,000 x 200、5% が非零 | 0.16 秒 | 0.059 秒 | 2.6 倍 | 3.4 倍 |
| Ridge、200,000 x 200、5% が非零 | 0.056 秒 | 0.064 秒 | 0.9 倍 | 0.9 倍 |
| LinearRegression、200,000 x 200、5% が非零 | 0.074 秒 | 0.076 秒 | 1.0 倍 | 1.3 倍 |
| TruncatedSVD (randomized)、200,000 x 200、5% が非零 | 0.86 秒 | 0.11 秒 | 8.1 倍 | 6.2 倍 |
| TruncatedSVD (arpack)、200,000 x 200、5% が非零 | 1.54 秒 | 0.11 秒 | 15 倍 | 13 倍 |
| Lasso、100,000 x 1,000、1% が非零 | 0.14 秒 | 0.069 秒 | 2.1 倍 | 3.0 倍 |
| Ridge、100,000 x 1,000、1% が非零 | 0.043 秒 | 0.082 秒 | 0.5 倍 | 0.6 倍 |
| TruncatedSVD (arpack)、100,000 x 1,000、1% が非零 | 1.41 秒 | 0.16 秒 | 8.7 倍 | 8.7 倍 |
| Lasso、50,000 x 2,000、0.5% が非零 | 0.11 秒 | 0.15 秒 | 0.7 倍 | 1.2 倍 |
| Ridge、50,000 x 2,000、0.5% が非零 | 0.024 秒 | 0.23 秒 | 0.1 倍 | 0.2 倍 |
| TruncatedSVD (randomized)、50,000 x 2,000、0.5% が非零 | 0.16 秒 | 1.49 秒 | 0.1 倍 | 0.6 倍 |

Gram の経路は、疎さにかかわらず p^2 のメモリと p^3 の解法か固有値問題を払います。scikit-learn の
疎な反復法は非零を数回なめるだけです。なので列が数百程度までと、arpack 相手の TruncatedSVD では
勝ち、列が数千で 1 行あたりの非零が少ないと負けます。その場合の Ridge と LinearRegression は
scikit-learn の疎なソルバ(その許容誤差で)に、乱択の TruncatedSVD は scikit-learn に任せる方が
よいです。

## Bayesian ridge

`CovBayesianRidge` は scikit-learn の `BayesianRidge` と同じモデル・同じ
既定値・同じ反復(雑音の精度 `alpha_` と重みの精度 `lambda_` を MacKay の
式で更新し、事後平均の動きが `tol` 未満で終了)で、線形代数だけを Gram
行列の固有基底に移したものです。scikit-learn は X の SVD を 1 回取り、
反復のたびに二乗誤差のためにもう一度 X を掛けます。こちらは X を X'X
(n <= p なら X X')として 1 回だけ使い、固有分解を 1 回取ったあとは、
事後平均・そのノルム・二乗誤差がすべて固有値についての和になり、1 反復
O(p) です。`sigma_`(事後共分散)と `predict(return_std=True)` も
scikit-learn と同じように使えます。

```python
from scm2cpp_learn import CovBayesianRidge
m = CovBayesianRidge().fit(X, y)          # sklearn と同じく fit_intercept=True
mean, std = m.predict(X_new, return_std=True)
```

測定(リポジトリの `bench/bayesian-ridge-compare.py`。ガウス設計、疎な
真値と雑音、`sigma_` 込みの fit 全体、1 コア、3 回の最良値、sklearn 1.9.1):

| n × p | `CovBayesianRidge` | sklearn `BayesianRidge` | 倍率 | 反復回数(両者) | 係数の最大差 |
|---|---|---|---|---|---|
| 1,800 × 200 | 0.005 秒 | 0.026 秒 | 5.2 倍 | 3 | 3.6e-15 |
| 5,000 × 1000 | 0.257 秒 | 1.231 秒 | 4.8 倍 | 4 | 6.7e-15 |
| 100,000 × 200 | 0.126 秒 | 3.495 秒 | 27.8 倍 | 3 | 2.8e-14 |
| 100,000 × 500 | 0.475 秒 | 8.909 秒 | 18.8 倍 | 3 | 1.6e-14 |
| 500 × 5000 | 0.662 秒 | 8.689 秒 | 13.1 倍 | 71 | 1.7e-15 |

反復回数は同じで係数も丸め誤差の範囲で一致するので、差は線形代数だけから
来ています。縦長の X の完全な SVD に対して BLAS の積 1 回の X'X で済み、
反復の中で X を通らないからです。500 × 5000 では scikit-learn は `sigma_`
のために 5000 × 5000 の完全な SVD を取りますが、こちらは Woodbury の恒等式で
500 × 500 のカーネル側から `sigma_` を作ります。この推定器は翻訳したコード
ではなく numpy で書いたもので、固有分解はどちらも LAPACK です。

## 分類器と SVR: `LinearSVM`、`KernelSVM`、`LinearSVR`、`KernelSVR`、`L1LogisticRegression`

3 つの分類器と 2 つの回帰です。どれも scikit-learn が走らせるアルゴリズムを Scheme の
サブセットでそのまま書き、普通に翻訳したものです(導出はしていません。
C++ は `_generated/classifiers*` にコミットしてあります):

| クラス | アルゴリズム | 対応する scikit-learn |
|---|---|---|
| `LinearSVM` | liblinear の hinge 損失の双対座標降下(乱択順、shrinking) | `LinearSVC(loss="hinge", dual=True, fit_intercept=False)` |
| `KernelSVM` | libsvm の SMO(WSS3、shrinking、切片)をカーネル行列全体の上で | `SVC`(`kernel="rbf"`、`"linear"`、`"precomputed"`) |
| `L1LogisticRegression` | liblinear の newGLMNET(座標降下の上の Newton 法と直線探索) | `LogisticRegression(l1_ratio=1, solver="liblinear", fit_intercept=False)` |
| `LinearSVR` | liblinear の epsilon 不感損失の双対座標降下(乱択順、shrinking) | `LinearSVR(loss="epsilon_insensitive", dual=True, fit_intercept=False)` |
| `KernelSVR` | `KernelSVM` と同じ SMO を libsvm の epsilon-SVR の形(2n 変数)で | `SVR`(`kernel="rbf"`、`"linear"`、`"precomputed"`) |

```python
from scm2cpp_learn import LinearSVM, KernelSVM, L1LogisticRegression
LinearSVM(C=1.0).fit(X, y).predict(X_new)
KernelSVM(C=1.0, gamma="scale").fit(X, y).decision_function(X_new)
L1LogisticRegression(C=0.1).fit(X, y).predict_proba(X_new)
```

分類器は 2 クラスを受け付けます(`classes_` の 2 番目が正のクラス)。`tol` と
`max_iter` の意味は scikit-learn と同じです。`KernelSVM` と `KernelSVR` はカーネル行列を
numpy で作って全体を持ちます(n × n の double、n = 10,000 で 800 MB)。
`SVC` は行を必要なときにキャッシュ経由で計算するので、ここが代償です。

測定はこのディレクトリの `check-classifiers.py` です。両側とも同じ問題・
同じ停止規則、1 コア、3 回の最良値、sklearn 1.9.1、load average 2 未満。
こちらの時間には、カーネル行列の作成(`KernelSVM`)や X の列への転置
(`L1LogisticRegression`)を含みます:

| 問題 | ours | scikit-learn | 倍率 | 目的関数(ours / sklearn) | 予測の一致 |
|---|---|---|---|---|---|
| `LinearSVM`、5,000 × 200 | 0.379 s | 0.598 s | 1.6 倍 | 1541.06 / 1541.29 | 99.5% |
| `LinearSVM`、100,000 × 200 | 23.0 s | 41.7 s | 1.8 倍 | 34503.5 / 34500.7 | 98.9% |
| `LinearSVM`、2,000 × 20,000 | 0.975 s | 1.894 s | 1.9 倍 | 0.052484 / 0.052428 | 100% |
| `KernelSVM` rbf、2,000 × 50 | 0.068 s | 0.139 s(precomputed 0.081 s) | 2.1 倍(1.2 倍) | -1065.5026 / -1065.5026 | 100% |
| `KernelSVM` rbf、5,000 × 50 | 0.501 s | 1.032 s(precomputed 0.588 s) | 2.1 倍(1.2 倍) | -2628.1422 / -2628.1422 | 100% |
| `KernelSVM` rbf、10,000 × 50 | 2.12 s | 4.15 s(precomputed 2.61 s) | 2.0 倍(1.2 倍) | -4994.9982 / -4994.9982 | 100% |
| `L1LogisticRegression`、5,000 × 200、C=0.1 | 0.064 s | 0.103 s | 1.6 倍 | 61.676698 / 61.676708 | 100% |
| `L1LogisticRegression`、20,000 × 500、C=0.05 | 1.20 s | 2.23 s | 1.9 倍 | 106.77913 / 106.77915 | 100% |
| `L1LogisticRegression`、100,000 × 200、C=0.05 | 9.06 s | 18.7 s | 2.1 倍 | 349.61154 / 349.61216 | 100% |

2,000 × 20,000 では tol 1e-4 でどちらも最適値まで届かず(tol 1e-10 での目的関数は
0.0519588)、どこで止まるかは座標の順序で決まります。種を 8 通りに変えると、当方は
0.05240〜0.05251(最適値より 0.9〜1.1% 上)、`LinearSVC`(`random_state` を指定しなければ
順序は毎回乱数)は 0.05242〜0.05319(0.9〜2.4% 上)で止まります。`LinearSVC` が悪い側の
順序を引くと差がスクリプトの 0.5% の境を越えて `<-- disagrees` と出ますが、そのときは
当方の方が良い解で、不具合ではありません。

回帰の 2 つ(同じスクリプト、C = 1、epsilon 0.1):

| 問題 | ours | scikit-learn | 倍率 | 一致 |
|---|---|---|---|---|
| `LinearSVR`、5,000 × 200 | 1.32 s | 2.53 s | 1.9 倍 | 両方 1,000 掃引の上限で停止。目的関数 779.99 / 790.72 |
| `LinearSVR`、20,000 × 500 | 22.1 s | 36.6 s | 1.7 倍 | 両方上限で停止。目的関数 3741.4 / 3712.2 |
| `KernelSVR` rbf、1,000 × 10 | 0.023 s | 0.043 s | 1.9 倍 | 反復 2,172 / 2,177、予測の差 4e-4 以内 |
| `KernelSVR` rbf、3,000 × 10 | 0.246 s | 0.332 s | 1.3 倍 | 反復 7,471 / 7,581、5e-4 以内 |
| `KernelSVR` rbf、6,000 × 10 | 1.18 s | 1.38 s | 1.2 倍 | 反復 16,805 / 16,630、5e-4 以内 |

このデータの `LinearSVR` は、どちらも 1,000 掃引で許容誤差に届かず、上限の
時点では乱択順の違いだけで目的関数が約 1% 動きます(scikit-learn 自身も種を
変えると 5,000 × 200 で 776〜789)。20,000 掃引では両方とも 728.58 に着きます。
`KernelSVR` の伸びが n とともに小さくなるのは、特徴が 10 個で libsvm にとって
カーネルの行の計算が安く、こちらは n² 個の double の行列を読むためです。
予測は scikit-learn の許容誤差の範囲で一致します。

目的関数の一致は、丸め誤差の範囲ではなく、両側の停止判定の許容誤差の
範囲です。縦長データの線形 SVM は両側とも 1,000 掃引の上限で止まるので、
そこではわずかに違う所に着き、予測が 1% 違います。速さの理由は 3 つとも
同じで、同じアルゴリズムを、ベクトル化される密なループとして走らせて
いるからです(libsvm と liblinear は疎な行を歩きます)。パッケージは `-O3` と
`-fstrict-overflow` でコンパイルしています。Python のビルド引数には
`-fno-strict-overflow` が入っていて、これがあるとコンパイラは平坦な添字
`i*p + j` を帰納変数として扱えず、線形 SVM が 25% 遅くなるためです。

## NMF: `CDNMF`

`CDNMF` は、翻訳器が導出した scikit-learn の `NMF(solver="cd")` です
(Frobenius 損失、正則化なし、shuffle なし)。
`examples/kernel-only/nmf-cd.scm` は、半ステップを残差 R = X − W H で
書いていて、Gram 行列は出てきません。`--derive` は、外に出した H H' の上で
R H' をメモにし、R を作る処理をメモに分配します。そのため、コンパイルされた
半ステップは R を作らない scikit-learn の `XHt − W HHt` そのものです。
`DerivedLasso` と同じく 3 種類あり、`nmf_backend()` がどれを使うかを返します
(GPU があれば cublas、なければ blas、それもなければ loops)。

```python
from scm2cpp_learn import CDNMF
model = CDNMF(n_components=20, random_state=0)   # sklearn と同じ init="random"
W = model.fit_transform(X)                       # H は model.components_
```

`init="random"` は scikit-learn と同じ引き方なので、同じ種なら同じ W と H
から始まります。scikit-learn の既定の `"nndsvda"` はありません。その初期値で
比べるなら、`init="custom"` で W と H を渡します。測定は
`check-classifiers.py --only nmf`。`NMF(solver="cd", init="random")` を同じ
種から、tol 1e-4、最大 200 反復、1 コア:

| n × p, k | `CDNMF` cuBLAS | `CDNMF` BLAS | sklearn | 反復 | max \|H − H_sklearn\| |
|---|---|---|---|---|---|
| 1,000 × 500, 10 | 0.441 s(0.6 倍) | 0.212 s(1.15 倍) | 0.244 s | 200 / 200 | 1.3e-13 |
| 5,000 × 2,000, 20 | 7.01 s(1.6 倍) | 8.27 s(1.36 倍) | 11.25 s | 200 / 200 | 4.1e-12 |
| 20,000 × 1,000, 30 | 16.9 s(1.8 倍) | 20.6 s(1.46 倍) | 30.1 s | 200 / 200 | 2.4e-12 |

反復の途中の値は丸め誤差の範囲で scikit-learn と同じです。cuBLAS 版は中くらいの
形から得になります。1,000 × 500 では転送の費用が積で節約する分を上回るので、
そこでは `backend="blas"` の方が速くなります。

## グラフィカル lasso と RANSAC: `CDGraphicalLasso`、`LinearRANSAC`

scikit-learn のアルゴリズムをさらに 2 つ、Scheme のサブセットでそのまま書いて
普通に翻訳したものです。

- `CDGraphicalLasso` は `GraphicalLasso(mode="cd")` です。
  `_graphical_lasso` と内側の `enet_coordinate_descent_gram` で、列ごとの
  行列とベクトルの積 2 つは dgemv です。`alpha`、`tol`、`enet_tol`、
  `max_iter`、`assume_centered` の意味は scikit-learn と同じです。
  scikit-learn の `costs_`(毎反復の log det)は計算しません。
- `LinearRANSAC` は `LinearRegression` を使う `RANSACRegressor` で、既定値も
  同じです。scikit-learn が入っていれば、部分集合を scikit-learn と同じ方法で
  引くので、同じ `random_state` なら scikit-learn と同じ当てはめになります。

```python
from scm2cpp_learn import CDGraphicalLasso, LinearRANSAC
prec = CDGraphicalLasso(alpha=0.1).fit(X).precision_
fit = LinearRANSAC(random_state=0).fit(X, y)       # fit.coef_、fit.inlier_mask_
```

パッケージから使って測りました。1 コア、3 回の最良値で、scikit-learn と同じ
データです(グラフィカル lasso は n = 20p の AR(1) 設計で両側とも 100 反復、
RANSAC は外れ値を含む線形モデルで max_trials 1000):

| 問題 | ours | scikit-learn | 倍率 | 一致 |
|---|---|---|---|---|
| `CDGraphicalLasso`、p = 50 | 0.0069 s | 0.306 s | 44.5 倍 | 反復 100 / 100、精度行列 1.8e-14 |
| `CDGraphicalLasso`、p = 200 | 0.286 s | 1.62 s | 5.7 倍 | 精度行列 2.6e-14 |
| `CDGraphicalLasso`、p = 800 | 33.9 s | 43.8 s | 1.3 倍 | 精度行列 5.0e-14 |
| `LinearRANSAC`、10,000 × 5 | 0.0254 s | 0.0916 s | 3.6 倍 | 試行 98 / 98、インライア同じ |
| `LinearRANSAC`、100,000 × 10 | 0.153 s | 0.241 s | 1.6 倍 | 試行 97 / 97、インライア同じ |
| `LinearRANSAC`、20,000 × 20 | 0.470 s | 1.19 s | 2.5 倍 | 試行 1,000 / 1,000、インライア同じ |

どちらの差も、主に scikit-learn がコンパイル済みの処理の合間に行う Python の
処理から来ています(グラフィカル lasso の列ごとの処理と、RANSAC の試行ごとの
入力検査と当てはめ)。コンパイル済みの部分の割合が大きくなるほど差は縮みます
(p が大きいグラフィカル lasso)。

## SGD、OMP、LARS: `SGDLinearClassifier`、`SGDLinearRegressor`、`GramOMP`、`GramLars`、`GramLassoLars`

scikit-learn のアルゴリズムそのものを翻訳したものです。

- `SGDLinearClassifier` と `SGDLinearRegressor` は、既定の設定の
  `SGDClassifier` / `SGDRegressor` です。`_plain_sgd` が点を順に回ります。
  `shuffle=False` と比べると、重みはビット単位で同じです。scikit-learn の
  shuffle の乱数は再現していません。
- `GramOMP` は、Gram 行列を使う `OrthogonalMatchingPursuit` です。
  scikit-learn では n > p のときの経路ですが、ここでは常にこの経路を使います。
  X'X と X'y は dsyrk と dgemv で作ります。
- `GramLars` と `GramLassoLars` は、Gram 行列を使う `Lars` と `LassoLars`
  です。こちらも n > p のときの経路を常に使い、Gram 行列は numpy で作ります。

```python
from scm2cpp_learn import SGDLinearClassifier, GramOMP, GramLassoLars
SGDLinearClassifier().fit(X, y).predict(X_new)
GramOMP(n_nonzero_coefs=10).fit(X, y).coef_
GramLassoLars(alpha=0.01).fit(X, y).coef_
```

どれも scikit-learn と同じ係数になります(SGD はビット単位、ほかは 1e-15
まで)。エポック数やステップ数も同じです。速さはリポジトリの README の表の
とおりで、SGD は 1.0〜3.3 倍、OMP は 1.1〜2.8 倍、LARS は 1.2〜5.0 倍です。
差が大きいのは小さい問題で、そこでは scikit-learn がステップの合間に行う
Python の処理が時間の大半を占めます。

## L2 ロジスティック回帰と Huber: `LBFGSLogisticRegression`、`LBFGSHuberRegressor`

`LogisticRegression(solver="lbfgs")`(既定の設定。2 クラスは二項、3 クラス
以上は多項)と `HuberRegressor` です。下で動く scipy の L-BFGS-B もサブセットで
書いてあります。積は、CBLAS がリンクできれば dgemm / dgemv です。

```python
from scm2cpp_learn import LBFGSLogisticRegression, LBFGSHuberRegressor
LBFGSLogisticRegression(C=1.0).fit(X, y).predict_proba(X_new)
LBFGSHuberRegressor(epsilon=1.35).fit(X, y).coef_
```

どちらも scikit-learn と反復が 1 回ずつ一致し、係数も丸め誤差の範囲(最大
1e-13)で同じです。速さはリポジトリの README の表のとおりで、ロジスティック
回帰は 1.1〜8 倍(大きな二値問題では、両側とも 1 回の評価が行列ベクトル積
2 回なので 1 倍に近い)、Huber は 2.5〜18 倍です。

## 混合ガウス、FastICA、PCA: `EMGaussianMixture`、`ParallelFastICA`、`CovPCA`

full 共分散の `GaussianMixture`、既定の設定の `FastICA`、共分散の固有ベクトルに
よる `PCA`(scikit-learn の "covariance_eigh"。縦長の設計行列で "auto" が選ぶ
解法)です。どれも scikit-learn のアルゴリズムを翻訳したもので、積は CBLAS が
リンクできれば dgemm / dsyrk、固有値問題はサブセットで書いてあります。

```python
from scm2cpp_learn import EMGaussianMixture, ParallelFastICA, CovPCA
EMGaussianMixture(4, random_state=0).fit(X).predict(X)   # KMeans の初期化は scikit-learn のもの
ParallelFastICA(random_state=0).fit(X).transform(X)
CovPCA(n_components=10).fit(X).components_
```

同じ `random_state` から始めれば、どれも scikit-learn と反復回数が一致し、
パラメータも丸め誤差の範囲で同じになります。速さはリポジトリの README の表の
とおりです。
- 混合ガウス: 1.6〜2.4 倍
- FastICA: 1.1〜1.4 倍
- PCA: 特徴量が 100 程度までは 1.3〜4 倍。200〜500 では 0.6〜0.8 倍で、
  LAPACK の固有値ソルバーの方が速い。

## Perceptron、ARD、LassoLarsIC、L1 線形 SVM: `SGDPerceptron`、`CovARDRegression`、`GramLassoLarsIC`、`L1LinearSVM`

- `SGDPerceptron` は `Perceptron` です。`SGDLinearClassifier` /
  `SGDLinearRegressor` は、次の設定も受け付けるようになりました。
  - `loss="perceptron"` / `"epsilon_insensitive"`
  - `learning_rate="constant"` / `"pa1"` / `"pa2"`
  - `penalty=None`

  これで、scikit-learn が passive-aggressive の推定器の置き換えとしている設定が
  再現できます。どれも shuffle=False で走ります。
- `CovARDRegression` は `ARDRegression`(n >= p)です。既定の `hoist=True` では、
  残っている特徴の Gram を、1 回だけ作った X'X から取り出します。
  `hoist=False` では scikit-learn と同じく毎回作り直します。
- `GramLassoLarsIC` は `LassoLarsIC` です。lasso の経路全体を翻訳した LARS で
  求め、情報量規準は Gram から計算します。
- `L1LinearSVM` は `LinearSVC(penalty="l1", dual=False)` で、liblinear の
  solve_l1r_l2_svc です。座標の順番を別の乱数で作るので、scikit-learn との
  一致は収束許容誤差の範囲です。

```python
from scm2cpp_learn import SGDPerceptron, CovARDRegression, GramLassoLarsIC, L1LinearSVM
SGDPerceptron().fit(X, y)
CovARDRegression().fit(X, y).coef_
GramLassoLarsIC("bic").fit(X, y).alpha_
L1LinearSVM(C=1.0).fit(X, y).coef_
```

速さはリポジトリの README の表のとおりです。
- SGD: 1.2〜3 倍
- ARD: 1.6〜1.9 倍(Gram を巻き上げると 3 倍)
- LassoLarsIC: 8〜20 倍
- L1 SVM: 1.1〜1.5 倍

## GLM、CV、Theil-Sen: `LBFGSPoissonRegressor`、`LBFGSGammaRegressor`、`LBFGSTweedieRegressor`、`LBFGSLogisticRegressionCV`、`GramLarsCV`、`GramLassoLarsCV`、`GramOMPCV`、`WeiszfeldTheilSen`

- GLM は `PoissonRegressor`、`GammaRegressor`、`TweedieRegressor`
  (solver "lbfgs")です。`LBFGSLogisticRegression` と同じ L-BFGS-B で解きます。
- CV のクラスは `LogisticRegressionCV`、`LarsCV`、`LassoLarsCV`、
  `OrthogonalMatchingPursuitCV` を再現します。分割(KFold / StratifiedKFold、
  shuffle なし)、C・alpha・列数の選び方、全データでの解き直しまで同じです。
- `WeiszfeldTheilSen` は、scikit-learn と同じ部分集合で動く `TheilSenRegressor`
  です。

```python
from scm2cpp_learn import LBFGSPoissonRegressor, LBFGSLogisticRegressionCV, GramLassoLarsCV
LBFGSPoissonRegressor(alpha=1e-3).fit(X, counts).predict(X_new)
LBFGSLogisticRegressionCV().fit(X, labels).C_
GramLassoLarsCV().fit(X, y).alpha_
```

速さはリポジトリの README の表のとおりです。
- GLM: 1.1〜6 倍
- CV: 1.6〜6.6 倍
- Theil-Sen: 1.3〜1.8 倍(部分集合の抽選に時間の大半がかかる)

## 特徴選択: `f_regression`、`f_classif`、`SelectKBest`、`SelectPercentile`、`GramRFE`

scikit-learn の単変量 F 統計量と、それを使う選択器、`Ridge` /
`LinearRegression` を使う `RFE` を翻訳したものです。`f_regression` は n × q の
目的変数の配列も受け付けます。q 個の結果を 1 回の行列積で求め、デバイスが
あればデバイスで計算します。

```python
from scm2cpp_learn import SelectKBest, GramRFE, f_regression
SelectKBest("f_regression", k=20).fit(X, y).get_support()
GramRFE(alpha=1.0, n_features_to_select=10).fit(X, y).ranking_
F, p = f_regression(X, Y)          # Y: n x q、すべての目的変数をまとめて
```

スコア、順位、選ばれる特徴は scikit-learn と同じです。
- RFE: 80〜1,000 倍。各回の当てはめ直しの代わりに、Gram 行列 1 つと、
  縮めていくコレスキー因子 1 つで済ませます。
- 多数の目的変数の f_regression: 30〜50 倍。

Gram 経路の推定器(`GramLassoLarsIC`、`GramLarsCV`、`GramLassoLarsCV`、
`GramLars`、`GramLassoLars`、`CovPCA`)は、デバイスがあれば大きな X'X を
デバイスで作ります。`SCM2CPP_NO_DEVICE=1` を設定すると、すべて CPU で動きます。

## Intel の sklearnex との比較

sklearnex(scikit-learn-intelex 2026.2、中身は oneDAL)は、scikit-learn の一部の
推定器を自前の実装に置き換えます。`bench/sklearnex-compare.py` は、このパッケージに
対応するものがある推定器を測ります。sklearnex の推定器は差し替え(patch)ではなく
直接 import するので、同じプロセスで scikit-learn 本体も測れます。比は scikit-learn
または sklearnex の時間を、このパッケージの速い方(CPU 版、またはデバイスが応えれば
デバイス版)で割ったものです。このパッケージは Intel MKL を使ってビルドし(ビルドの節を参照)、
ループは OpenMP で並列にしています。ロードアベレージは約 2.3 で、時間には数 % の揺れが
あります。

| 推定器、n x p | 反復(sk / sklearnex / 当方) | scikit-learn 比、1 コア | sklearnex 比、1 コア | sklearnex 比、20 コア |
|---|---|---|---|---|
| LogisticRegression、200,000 x 100 | 6 / 12 / 6 | 6.8 倍(デバイス) | 6.4 倍(デバイス) | 1.8 倍(デバイス)。CPU では 0.9 倍 |
| Ridge(alpha 1、切片なし)、200,000 x 200 | - | 1.7 倍 | 0.8 倍 | 2.3 倍 |
| PCA(10 成分)、100,000 x 50 | - | 1.4 倍 | 2.2 倍 | 1.4 倍 |
| PCA(10 成分)、50,000 x 500 | - | 1.1 倍 | 1.4 倍 | 1.6 倍(デバイス)。CPU では 1.2 倍 |
| SVC(rbf)、5,000 x 20 | 4,858 / 7 / 4,882 | 1.4 倍 | 1.6 倍 | 0.5 倍 |
| SVR(rbf)、5,000 x 20 | 12,821 / 10 / 12,824 | 1.4 倍 | 1.4 倍 | 0.4 倍 |
| RFE(Ridge)、200 から 20 を残す、20,000 x 200 | - | 138 倍 | 106 倍 | 116 倍 |

1 コア同士なら、Ridge を除いてこのパッケージが速いです。Ridge はどちらも同じ大きさの
対称ランク k 更新 1 回が中身で、sklearnex が 0.180 秒、このパッケージが 0.219 秒です。
20 コアでは双方が全コアを使います。このパッケージのループは OpenMP で、積は MKL の
スレッドで走るので、Ridge(dsyrk で Gram、Cholesky で解く)、PCA、デバイス版の
ロジスティック回帰、RFE(仕事の量そのものが少ないアルゴリズム: Gram を一度だけ作り、
1 本落とすたびに Cholesky 因子を更新する。scikit-learn は毎回当てはめ直す)で上回り、
CPU 版のロジスティック回帰はほぼ互角、SVM では負けます。SMO は短い逐次の更新を
数千回重ねるのに対し、sklearnex のソルバは長い反復を 7〜10 回で済ませるためです。
sklearnex は scikit-learn と同じ計算ではありません。ロジスティック回帰の反復は
scikit-learn の 6 回に対して 12 回で、係数は scikit-learn と 6e-3 ずれます(このパッケージは
4e-15 まで一致)。SVM も反復回数の数え方が違います。この版の sklearnex は lasso を
速くしないので、上の lasso の表は scikit-learn だけとの比較のままです。

## GPU 版

インストール時に CUDA ツールキットがあれば、次のクラスに、同じ Scheme を
`--cuda` で翻訳した版(`libscm2cpp_gpu.so`)も付きます。
- `ParallelFastICA`、`EMGaussianMixture`
- `LBFGSLogisticRegression`、`LBFGSLogisticRegressionCV`、`LBFGSHuberRegressor`
- `LBFGS*` の GLM

ループは CUDA カーネル、積は cuBLAS で、配列はデバイスに置いたままです。
デバイスがあり、データが 100 万要素以上のときに使われます。反復回数と結果は、
CPU 版と末尾の桁まで同じです。

scikit-learn と比べた速さ(リポジトリの README の表):
- L-BFGS 系: 10〜22 倍
- FastICA: 6.7 倍
- 混合ガウス、LogisticRegressionCV: 3 倍

`SCM2CPP_NO_DEVICE=1` を設定すると、すべて CPU で動きます。

## L1 付きロジスティック回帰

`CovLogistic` は L1 罰則付きロジスティック回帰を優越化 (majorization)
で解きます。ロジスティックのヘッセ行列は X'X/4 で抑えられるので、
二次の項は同じ Gram 行列を一度固定するだけでよく、外側の各反復は
勾配 1 パスの後、lasso と同じ座標降下に優越化子を渡します。目的関数は
scikit-learn の `LogisticRegression(penalty="l1", fit_intercept=False)`
(`C = 1/(n lam)`) と 9e-15 まで一致します。

## Group lasso

`CovGroupLasso` はグループ全体に罰則を掛けます — `lam * sum_g sqrt(|g|)
||b_g||` — ので、相関した特徴量は一緒に入り、一緒に消えます。同じ Gram
機構の上のブロック座標降下で、各ブロック訪問はブロック Gram を最大
固有値 (一度だけ計算) で優越した近接ステップ 1 回、単調に降下します。
サイズ 1 のグループでは lasso に厳密に退化し (sklearn と 9e-16 で照合)、
収束点ではグループ KKT 条件が 2e-12 まで成り立ちます。

## GPU でのブートストラップ

`bootstrap` はペアブートストラップの再標本を引いて、1 つの lambda で
全部を当てはめ直します。各再標本の Gram 行列は多重度カウント `m` に
対する `X' diag(m) X` で、`Xs = diag(sqrt m) X` として `Xs' Xs` の形に
書き、numpy が対称 rank-k 積 (`dsyrk`、`X' (diag(m) X)` の半分の flops)
に渡すようにしています — BLAS 呼び出し 1 回。問題どうしは独立なので、
降下は 1 つのバッチとして走ります。GPU では再標本ごとにスレッドの
ブロック 1 つ、それぞれが自分の Gram 行列を読みます。コストは積の
側で、n=5000, p=1000 の再標本 100 本は一般の積で 18.1 s、`dsyrk` で
11.2 s でした (降下込み)。

```python
betas = model.bootstrap(lam, n_boot=500, seed=0)   # (500, p)
freq = (abs(betas) > 1e-9).mean(axis=0)            # 選択頻度
```

モデルを `X, y` から構築した場合に限り使えます (Gram 行列だけでは
行の再標本化ができないため)。GPU と CPU は機械精度で一致します。

## 構造を持つ設計行列

設計行列に構造があるなら、X'X を一般的なやり方で作るのは筋の悪い手です。
`kernel` は翻訳された関数を直接公開しており、
[`scm2cpp-tfs`](https://pypi.org/project/scm2cpp-tfs/) は移動平均の設計行列に
対してまさにそれを行います。系列の前置和から O(n p) で Gram 行列を作り、
設計行列は決して作りません。あのパッケージは単独で完結します — この降下の
複製を自分で持つので — どちらも他方を入れることはありません。

## これがどこから来たか

このパッケージがコンパイルする C++ は scm2cpp リポジトリの
`python/scm2cpp-learn/` にコミットされています。`CovLasso` と残りは
`examples/kernel-only/lasso-cov.scm` — Gram のレベルで手書きした
covariance-update の掃引 — の翻訳の上で、`DerivedLasso` は
`examples/kernel-only/lasso-design.scm` — numpy が持つままの X の上の素朴な
残差形の降下 — の翻訳の上で走り、後者は翻訳器の `--derive --blas` が同じ covariance 形をそこから
導出したものです。2 つは同じ `dsyrk` の上の同じ掃引で、時間も同じです。
Scheme を変えた後にコミット済みの C++ を作り直すには `regenerate.sh` を
走らせてください。その手順だけが Racket を必要とします。

## ライセンス

MIT。scm2cpp と同じです。
