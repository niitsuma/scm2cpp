# scm2cpp-tfs

*[English version](README.md)*

時間的特徴選択 (temporal feature selection): 1 本の系列の移動平均に対する
lasso を、どの段階でも設計行列を作らずに行います。ソルバは Scheme で書かれ、
[scm2cpp](https://github.com/niitsuma/scm2cpp) が C++ へ翻訳したものです。

```console
$ pip install scm2cpp-tfs
```

インストールに必要なのは C++17 コンパイラだけです。`nvcc` がパスにあれば、
その機械の GPU 向けのバッチ GPU ソルバも併せてビルドされます。`nvcc` が無い場合や、
GPU がそのコードを受け付けない場合(`cuda_available()` が `False` になります)は、
同じ呼び出しが CPU で動きます。

```python
import numpy as np
from scm2cpp_tfs import TemporalLasso, cuda_available

model = TemporalLasso(series, wmax=200, nobs=1800)
lambdas = model.lambda_grid(y, num=150)     # lambda_max から下へ

path = model.fit_path(y, lambdas)           # 暖かい開始、逐次
grid = model.fit_path_batch(y, lambdas)     # すべての lambda をゼロから
beta = path[-1]

model.windows(beta)          # 残った窓長
model.predict(beta)          # 当てはめ値。設計行列なし
model.score(y, beta)         # R^2
```

## 何が作られないか

特徴量 *j* は直近 *j+1* 観測の平均です (*j* は 0..wmax-1)。それらを収める
はずの行列は、どの段階でも作られません。

* **Gram 行列**は系列から O(n p) で作られます。系列とそれ自身の過去との積を、
  2 つの窓に沿って足し上げます — X を作って掛け合わせれば O(n p^2) の時間と
  O(n p) の空間がかかります
* **降下**は座標あたり O(n) ではなく O(p) で、しかも正確に再開できるので、
  パスは暖かいまま歩け、lambda の格子はまとめて GPU に渡せます
* **予測**は、系列の直近の値に、そこへ届く窓の係数の和を掛けて足します。残った
  窓のうち最長のものがさかのぼる分だけ、行を 1 回ずつ通ります。設計行列を先に
  作らねばならない numpy と比べると、p=200、n=1800 で、すべての窓に係数が
  あるとき `predict` は 36 倍、lasso が 12 個の窓(最長 46)を残したときは約
  100 倍速くなります

途中で引き算をしないので、答えは X を実際に作ったときと同じ桁を持ちます。
0.7.0 までは前置和の差で作っていました。前置和は系列とともに大きくなりますが、
答えは大きくなりません。そのため、100 前後の価格では、係数の正しい桁が 1,800 行で
3 桁、2 万行で 1 桁、10 万行では 1 桁も残らず、系列のどこかに 1e8 の値があると、
それより後の窓がすべて狂いました。そのような系列に使った場合は、新しい版で
当てはめ直してください。

## Elastic net と Ridge

`fit_path` と `fit_path_batch` は elastic net 用に `l1_ratio` を
取ります。同じカーネル、同じ GPU 経路の上で走り、`l1_ratio=1` は
ビット単位で lasso と同じです。`TemporalRidge` は閉形式の相方です。
同じ設計行列なしの Gram 行列に固有分解を 1 回、以降 alpha あたり
O(p^2) — 200 窓に対する 2000 個の alpha の ridge パスは 14 ミリ秒で
出ます。

## lambda の選び方

罰則は特徴量自身の尺度における相関と比較されるので、有効な範囲はデータに
依存します。`lambda_max(y)` はすべての係数をゼロに保つ最小の罰則で、
`lambda_grid(y)` はそこから下へ歩きます — scikit-learn と同じ構成です。
1 本の系列の窓は自然に同じ尺度に乗ります。そうでないものを与える場合は
先に標準化してください。

## L1 付きロジスティック回帰

`TemporalLogistic` は同じ窓から分類します。ここでも設計行列はどこにも
現れません。固定の二次項 G/4 は同じ Gram 構築から、線形予測子は
予測カーネルから、勾配 X'(y - mu) は相互積ビルダを現在の残差に当てる
ことから来ます。目的関数は scikit-learn の L1 `LogisticRegression` と
6e-16 まで一致し、100 窓・3000 行に対する 15 個の lambda のパスは
0.1 秒です。

```python
clf = TemporalLogistic(series, wmax=100, nobs=3000)
path = clf.fit_path(y01, clf.lambda_grid(y01))
clf.predict_proba(path[-1])
```

## 自己回帰

`TemporalAR` は AR(p) を Yule-Walker で当てはめます。ここにあるすべてと
同じ原理です。遅延設計行列の Gram 行列は p+1 個の自己共分散に潰れ
(O(n p) の翻訳カーネル 1 本)、Levinson-Durbin が Toeplitz 系を O(p^2)
で解き、その途中で偏自己相関と各次数の予測誤差パワーが出ます —
つまり `max_order` で一度当てはめれば小さいモデルの結果もすべて手に入り、
AIC/BIC による次数選択は無料です。

```python
from scm2cpp_tfs import TemporalAR

ar = TemporalAR(series, max_order=50)
ar.pacf                    # 偏自己相関。次数選択のプロット
phi = ar.fit()             # AIC が次数を選ぶ (fit(order=3) も可)
ar.forecast(10)            # 再帰予測
```

係数は `statsmodels.regression.yule_walker` (`method="mle"`) と 2e-14
まで一致します。n=20000、max_order=200 の当てはめ全体で約 4 ミリ秒です。

## 窓の帯に対する group lasso

隣り合う窓はほとんど共線です — 19 日平均は 20 日平均とほぼ同じことを
言います — ので、素の lasso は重みを隣人たちへ恣意的に割ります。
`TemporalGroupLasso` は連続する窓を帯にまとめ、個々の長さではなく
時間スケールを選びます。

```python
tg = TemporalGroupLasso(series, wmax=100, nobs=2000, bands=5)
path = tg.fit_path(y, tg.lambda_grid(y))
tg.bands_selected(path[-1])     # [(帯の最初の窓, 最後の窓), ...]
```

窓 5 と 20 から作った目的変数では、5 を含む帯が先にパスへ入り、20 を
含む帯が続きます — 信号が帯の境界にあると隣の帯も引き込まれることが
ありますが、それは共線性のせいであってソルバの誤りではありません。

## ローリング統計

すべての後方窓の統計を、窓長 1 つでも一括の束でも計算します。出力は
pandas と同じ形 (先頭 w-1 行は NaN) です。

```python
from scm2cpp_tfs import rolling_min, rolling_mean, rolling_std

rolling_min(x, 20)                  # 窓 1 つ
rolling_mean(x, range(1, 201))      # 窓ごとに 1 行
```

どのカーネルも窓長 1 つにつき O(n) です。min と max は monotone deque で走り、
欠測値 (NaN) を含む窓も含めて pandas と厳密に一致します。sum、mean、std は、窓の
中で出会う 2 本の累積和を足します。窓の外にある大きな値や欠測値は答えに入らず、
長い系列や値の大きい系列の中の穏やかな区間でも桁が残ります。10 万点の系列に
対する全窓 1..200 では、min と max が pandas の 2.5 倍、sum が 4.6 倍、mean が
3.8 倍、std が 3.7 倍 — 出力自体が O(n w) なので定数倍の勝ちであり、そのように
明記しています。

## ブートストラップ: 選択は安定か

設計行列は系列の関数なので、行を再標本化すると特徴量と目的変数の
対応が切れてしまいます。`bootstrap_windows` は代わりにブロック残差
ブートストラップを走らせます。一度当てはめ、残差を循環ブロックで
再標本化し (残差の系列依存を尊重するため)、`当てはめ値 + 再標本化
した残差` に対して当てはめ直します。Gram 行列は全再標本で共有される
ので、各再標本の費用はクロス積 1 パス O(n p) だけで、降下は 1 つの
バッチとして走ります — GPU では再標本ごとに 1 スレッドです。

```python
betas, freq = model.bootstrap_windows(y, lam, n_boot=500, seed=0)
freq                                # 窓ごとの選択頻度
```

窓 5 と 20 から作った目的変数では、どちらも頻度 1.0 で戻ります。
200 再標本で 1 秒足らずです。

## pandas と組み合わせる

`examples/pandas_demo.py` は日次のデータフレームを取り、明日の値動きを
説明する lookback 窓を答えます。

```console
$ pip install scm2cpp-tfs pandas
$ python3 pandas_demo.py
rows 1821, candidate windows 120, GPU yes
chosen lambda 1.13e-07 (9 of 120 windows kept)

selected windows (largest coefficient first); the target was built from 5 and 60:
 window  coefficient
      4       0.5273
     51      -0.1684
     24       0.1060
...
hold-out R^2: 0.2653
```

## これがどこから来たか

[scm2cpp](https://github.com/niitsuma/scm2cpp) の
`examples/kernel-only/tfs-lasso-cov.scm` と `tfs-predict.scm` を C++ へ翻訳し、
`python/scm2cpp-tfs/` にコミットしたものです。同じリポジトリは、この
covariance-update ソルバを素朴なソルバから有限差分によって自動導出もします。
Scheme を変えた後にコミット済みの C++ を作り直すには `regenerate.sh` を
走らせてください。その手順だけが Racket を必要とします。`check-tfs.py` は、
入っているパッケージの答えを、書き下した設計行列・窓・和と比べます。

## ライセンス

MIT。scm2cpp と同じです。
