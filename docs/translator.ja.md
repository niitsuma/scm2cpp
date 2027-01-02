# 翻訳器

*[English](translator.md)* · [README](../README.ja.md)

翻訳器そのものの導入と使い方です。必要なもの、コマンドラインとオプション、受け付ける Scheme の部分集合、テストスイート、Typed Racket による検査、ランタイムヘッダを扱います。Python パッケージだけを使うならどれも要りません。

## インストール

ここは翻訳器の導入です(Python パッケージだけならどれも要りません。README の
「インストール(Python パッケージ)」を参照)。必要なもの:

- [Racket](https://racket-lang.org/) 8.x
- [Boost](https://www.boost.org/) のヘッダ
- [astyle](http://astyle.sourceforge.net/) — 生成コードの字下げはこの外部
  プログラムが行います。無い場合、出力は 1 行にまとめて出ます
- 生成コードをコンパイルする C++17 コンパイラ。回帰スイートは C++17 で
  コンパイルします (ランタイムヘッダが取り込む Boost.Math が Boost 1.82
  以降 C++14 を要求するため)。`CXXSTD=c++20 ./run-tests.sh` も通ります
- 任意: CUDA ツールキット (`-P gpu` と `-P thrust` 用)
- 任意: numpy 入りの Python 3 (`-M` の出力を使う場合)

翻訳器が乗る miniKanren は**別途用意する必要はありません**。
`vendor/rkanren` として同梱されており、下記 2 番目のコマンドで登録され
ます。中身は「同梱 rkanren について」を参照してください。

```console
$ sudo apt-get install racket astyle libboost-all-dev g++
$ git clone https://github.com/niitsuma/scm2cpp.git
$ cd scm2cpp
$ raco link --user vendor/rkanren        # 一度だけ。PLTCOLLECTS は不要
$ ./run-tests.sh                         # PASS=509 FAIL=0 と出れば成功 (CUDA ツールキット、cblas.h、numpy がなければ 437)
```

コレクションを登録したくない場合は `raco link` の代わりに `PLTCOLLECTS`
を設定します。末尾のコロンが必要です。

```console
$ export PLTCOLLECTS=$PWD/vendor:
```

### 同梱 rkanren について

翻訳器のユーティリティモジュールのいくつかは関係型で書かれており、
Hindley-Milner 経路でも miniKanren を読み込むため、どの翻訳にも
miniKanren が必要です — ただし `raco pkg install cKanren` で入るもの
ではありません。あのパッケージのモジュールは制約コアだけを再輸出して
おり、このコードが呼ぶ層 (`nullo`、`never-pairo` など) を含みません。
`vendor/rkanren` はその cKanren — Alvis, Willcock, Carter, Byrd,
Friedman の制約枠組み。MIT 表示はディレクトリ内に保存 — の核を
recursive miniKanren のものに交換したものです: walk と出現検査は循環
安全、単一化は等再帰的で、自己参照的な束縛は拒否せず `(==> x t)` と
注釈されます (Niitsuma, Computacion y Sistemas 22(4), 2018)。核の周りの
枠組みは無改変で、原本の無改変ライブラリはツリーではなく git 履歴
(コミット 3c945f9) に保管してあります。`vendor/mk-recursive` は同じ
変更を素の miniKanren に施したもので、関係型の型推論はそちらに乗ります。

## 使い方

```console
$ racket scm2cpp-file.scm -t scm2c.typ sample.scm
$ g++ -std=c++17 -I. -include boost/operators.hpp -include boost/optional.hpp \
      -o sample sample.cpp
$ ./sample
```

`scm2cpp-file.scm` は `sample.hpp` と `sample.cpp` を書き出します。

### オプション

| オプション | 意味 |
|---|---|
| `-t FILE` | 型注釈ファイル (`scm2c.typ` 参照)。`-t` が無いときはカレントディレクトリの `scm2c.typ`、それも無ければ `scm2cpp-file.scm` の隣のもの |
| `-P omp` | 反復が独立と示せた最も外側のループに `#pragma omp parallel for` を出す (「ディレクティブが付く位置」参照) |
| `-P gpu` | OpenMP のターゲットオフロード指示を出す。`let` で作り、要素ごとに読み書きするだけの固定長の配列(ほかへ渡さず、クロージャも持たないもの)は素の配列になる |
| `-P acc` | OpenACC 指示を出す |
| `-P thrust` | 認識できたループ(総和、累積和)を Thrust アルゴリズムに書き換える。`-P gpu` で素の配列になるもののうち、要素が数のものは `thrust::device_vector` になる |
| `-I NAMES` | 指定した配列に対する「原点からの箱和」ループ入れ子を、面積和テーブル (summed-area table) への問い合わせに書き換える。NAMES は空白かコンマで区切り(`-I "v w"`、`-I v,w`)、各要素は `NAME` か `NAME:RANK`、あるいは `auto`。階数 (走査和なら 1、画像なら 2、以下同様) は入れ子自身から発見されるので、`:RANK` は「そうであるはず」という主張であり、食い違えば書き換えを拒否します |
| `--cost OBJ` | 導出 driver が何を最適化するか: `speed`(既定)か `memory`。`memory` では確保セル数が先に判定し、時間コストは同点の決着にだけ使われます。表 1 本とループを交換する候補は時計には得でも損と判定され、見送られます |
| `--blas` | 縮約(`contract`、numpy の einsum: 導出が外へ出す Gram・メモ・復元と、手書きカーネルが `matmul` で書く積)を CBLAS 呼び出し — それぞれ `dgemm`・`dgemv`・`dsyrk` 1 回、転置フラグは和を取る添字が各オペランドのどこにあるかから読む、スラブのバッチは `dgemm` のループ(`--cublas` では `cublasDgemmStridedBatched` 1 回)— として、binding `bindings/cblas-binding.scm` 経由で出す。利用者自身の C++ と同じ custom-binding 機構なので、3 つの演算は他と同じく宣言・モデル化・検査される。生成ヘッダは `scm2cpp-blas.hpp` を include し、`-lopenblas`(または手元の CBLAS)でリンクする。指定しなければ積はループ入れ子(`--derive` では翻訳器に付属するヘッダの呼び出し、そちらの行を参照)で、頼まない限りプログラムは BLAS に依存しない。式のオペランドは先に実体化され、和を取る添字がオペランドの途中にある縮約は展開のまま。`examples/kernel-only/` の `sym-eigen`、`sym-eigen-top`、`sym-eigen-gen`、`sym-svd`、`spd-solve`、`spd-solve-rcond` の呼び出しは LAPACK(`dsyevd`、`dsyevr`、`dsygvd`、`dgesdd`、`dposv`)になる。同じ名前でも仮引数の名前が違う自分の関数は、そのまま呼ばれる |
| `--cuda` | 依存解析で並列にできると分かったループ(各反復が自分の要素だけを書き、持ち越すスカラーは和だけ)のうち、本体がスカラーと配列要素だけを計算するものを CUDA カーネルとして出す(1 反復 1 スレッド。和は 256 スレッドのブロックごとに足し、その結果をホストが足す。順番は毎回同じ)。反復回数が `SCM2CPP_CUDA_MIN`(既定 4096)以上で起動し、それ未満はホストのループ。積はデバイス上の配列に対する cuBLAS(`bindings/cuda-binding.scm`)。配列は文をまたいでデバイスに置き、デバイスの文は足りないものだけ送り、ホストの文は足りないものだけ戻してから書いたものを記録する(`scm2cpp-cuda.hpp`)。反復のホスト側が小さな配列しか触らなければ、大きな配列は動かない。デバイスの文がどこにあっても(式の途中で呼ばれる関数、クロージャや promise の中、大域変数の値の計算)同じように扱う(Scheme が共有する行は、ここでは警告を出して写しになる)。`nvcc -x cu` でコンパイルし `-lcublas` をリンク。`-M` のラッパは各 view の長さを受け取り、戻る前に呼び出し側の配列と大域の配列を戻す |
| `--cublas` | 同じ積を `bindings/cublas-binding.scm` 経由で cuBLAS 呼び出しに出す。関数が読むだけの行列は `with-arrays` スコープの先頭で一度アップロードされ(`dmat-upload`)、書く行列は呼び出しごとにコピー、各演算はデバイスで走って結果を戻します。ヘッダは `scm2cpp-cublas.hpp` を include。CUDA の include パスを付けて `-lcublas -lcudart` をリンク(ホストコンパイラで足ります。カーネルは何もありません)。積が支配的なときだけ得 — コピーが代金です |
| `--derive` | 関数が宣言した配列の形(本体先頭の `with-arrays`: 階数 2 は行列、階数 1 はベクトル)から座標降下の covariance 形を導出する。残差の掃引を配列代数へ持ち上げ、作業ベクトルの更新(減らす側でも増やす側でも)を差分化して、外へ出した Gram 行列で保守するメモに置き換え、呼び出し元が残差を読むなら最後に復元します(生存解析が決める)。導出後の本体は `(if (< p n) ..)` の下で走り(p と n は作業ベクトルを行または列で更新する行列の宣言の形から読む)、else 側は書かれたままの掃引: scikit-learn の `precompute='auto'` の規則です。掃引が多くても何周かがループから分かるときは、それも条件に入ります。積の表を 1 項ずつ足して作る手間は掃引 p/2 周分で、そのままなら `(and (< p n) (< p (* 2 iters)))` です。積は、翻訳器に付属するヘッダ `scm2cpp-loops.hpp` の関数の呼び出しになります。ライブラリは要らず、10 倍ほど速いので、条件は `(< p (* 20 iters))` です。`--blas` では 50 倍、`--cublas` では 100 倍になります。これらの関数は多くの和を同時に進めますが、1 つの和は元のループと同じ順に足すので、どの要素も末尾の桁まで同じ数です(融合積和のある機械では `-ffp-contract=off` を付けてコンパイルしたとき)。`-fopenmp` を付けると、大きな積はスレッドで分けて作ります。関数が自分で書いた `matmul` や `contract` も同じ呼び出しになります。因子の並びがこれらの関数の掛ける順と違う積(重みが最後にあるもの)と、和を取る添字が 2 つある積は、ループのまま残ります。1 つの関数に掃引がいくつあっても構いません。1 つのループの中でも別々のループでも、条件の枝の中でも、1 つの行列に沿っていても 2 つでも(モデルの係数がブロックに分かれているときなど。条件は `(< (+ p q) n)` になる)、全座標でも表にある座標だけでも、往復でも、逆順だけでも、座標の番号を式で計算していても導出します。行のほかに更新するものがあれば、それも 1 本の行として扱います。残差の全要素から同じ数を引く切片(積の表は行ごとの和になります)と、行列の行ではないベクトル(罰則を付けない共変量など)です。残差の要素ごとに重みがあっても構いません。重みは、歩幅を決める積の中にあっても、残差そのものと残差から引くものに掛かっていても、割る数(分散)でもよく、重みの入った積の表を作ります。反復重み付き最小二乗のように、外側の反復のたびに重みが変わるなら、表もそのたびに作り直します。残差を持たずに当てはめ値 `f` を持ち、使う所で `y - f` を作る書き方も導出します。行は、平均を引いたもの `x[j*n+i] - m[j]`、行ごとの数で割ったもの、2 乗したもの、2 本の差でも構いません。導出が作る表では、和の全項に共通の数は和の外に出します。行から作った行は先に 1 枚の行列に書き出すので(ログに `operand`)、積はどれも配列どうしの積になります。材料が変わらないあいだ、この行列を作るのは 1 度だけです。設計行列と同じだけメモリを使うので、`--cost memory` を付けると作らず、そうした積はループのまま残ります。残差全体に 1 つの数を掛ける文が、1 歩の中や掃引のあいだにあっても導出します。重みの減衰、球の中へ戻す射影、ベクトル自身を含む勾配などです。定数倍と、いくつかの行に沿った更新を、1 つの文で書いても構いません。表は残差について一次なので、残差と一緒に同じ数を掛けます。表に残っている丸め誤差にも同じ数が掛かり、残差が 0 に近づくときは相対的に大きくなるので、もとの 1000 倍ほどになりうるところまで来たら、残差を復元して表を作り直します。歩幅を割る、行の 2 乗和は、表の対角から読みます(ログに `entry`)。速くなる条件が違う部分には、それぞれ別の条件が付きます。まわりの条件文がもう調べたことは、くり返しません。行列を 1 回なめるだけの掃引は、積を作る手間のほうが大きいので、そのままにします。作業領域はベクタでも、行や列ごとに更新する行列でも、fiber ごとに更新するテンソルでも構いません(テンソルの積は他の軸を平坦化した行列の上に書かれます)。設計行列の向きはどちらでも構いません: p 行 n 列(`x[j*n+i]`、掃引は行を歩く)でも n 行 p 列(`x[i*p+j]`、numpy の C 順、掃引は列 `(col x j)` を歩く)でも、積は転置が反対側に付いた形(`x' x`、`x' r`、`r -= x d`)で出て、同じ BLAS 呼び出しに下ります。その前に、ループが書かない配列の積 -- そのような X からループが集めた列の `(matmul (transpose xk) xk)`、`xk[i,c] = x[i, idx[c]]` -- を X'X として一度だけ作り、添字で引くようにします(ログに `invariant`、後述)。宣言された形は約束として扱います: 配列にはそれだけの要素があり、ある軸のために書かれた添字は、その軸の中に収まるものとします。行列の要素は有限の数とします(NaN のある列をプログラムが条件で飛ばしていても、残差の復元はその列にも係数 0 を掛けるので、残差が NaN になります)。内側に書いた `with-arrays`(作業配列を使うループのまわりなど)は、その配列を束縛した場所から効きます。`if` の枝の中に書いたものは、そこを通らない呼び出しについては何も言っていないので、その枝の中だけで効き、枝の中の掃引を単独で導出します。ループの中に書いたものは、ループが 1 回は回ることを先に調べたうえで、ループ全体に効きます。表はループの前で 1 度だけ作ります。回数で終わるループでも、条件で終わるループ(罰則を半分にしていき、小さくなったら終わるものなど)でも同じです。関数の文面に現れないこと -- 行列や作業配列に別の名前がある、クロージャや呼び出した関数がそれを書き換える、または読む -- はプログラム全体から調べ、あればその関数はそのままにします。また、導出で作る表の大きさが負になる呼び出しと、元のループが 1 回も動かず計算しないはずの式を導出側がループの前で計算してしまう呼び出しでは、書かれたままの本体が動きます。ループの書き方は問いません。名前付き `let`、`for/fold`、変数が複数の `do`、1 から数えるループ、逆順に数えるループ、要素や行の先頭の位置に付けた名前、配列を渡す補助関数は、先に 1 通りの書き方(0 から数える `do` と `set!`)にそろえます(補助関数を開いたときはログに `calls`)。何も導出されなかった関数は、書かれたままの形で訳します。プログラム自身のマクロは先に開くので、その中に隠れるものはありません。`with-arrays` が自分で読む名前(`row`、`scale` など)のマクロを持つプログラムは導出せず、標準エラーにその旨を表示します。宣言のない関数には触れず、宣言のないプログラムはバイト単位で同じ翻訳になります。標準エラーの `derive: NAME: raise differencing` が発火を報告し、`-S` で導出後のプログラムを Scheme として保存できます(積は `contract` などの形のまま、条件はループで作るときのもの) |
| `--binding FILE` | 宣言された演算を FILE に従いユーザ提供の C++ ヘッダへ対応づける。`examples/custom-template/` を参照 |
| `-M` | 実行ファイル用のソースに加えて `NAME_capi.cpp` (extern "C" ラッパ) と `NAME.py` (ctypes ローダ) を出し、翻訳された関数を Python から numpy 配列に対して呼べるようにする |
| `-N`, `--plain` | 翻訳だけをする。ほかの指定があっても、書き換え・並列化の指示・ヒントはなし。付けないとき、初めから有効な書き換えが 1 つある。外側のループが何度も求める区間の和(`for/sum` や、足していくループ)を、得になるときは累積和の表から読む。足す順が変わるので、小数の和は最後の桁が変わることがある |
| `-S`, `--save-scm` | 書き換えたあとのプログラムを `NAME.expanded.scm` にも書く |
| `--llm-hints CMD` | ソースを標準入力として CMD を実行し、その標準出力を `-I` 用の空白区切り配列名として使う。指定しない限り無効。CMD は Scm2Cpp の一部ではなく、通常はローカルに立てたモデルへのラッパです |

環境変数:

| 変数 | 意味 |
|---|---|
| `SCM2CPP_RELATIONAL=1` | 関係型の型推論 (`--inference relational` と同義): recursive miniKanren の型付け関係を門として使い、型付けできたかを stderr に出す。型そのものはどちらでも Hindley-Milner が実現する(門の予算は `SCM2CPP_REL_BUDGET` 秒、既定 60) |
| `SCM2CPP_INTEG` | `-I` と同じ |
| `SCM2CPP_LLM_HINTS` | `--llm-hints` と同じ |
| `PLTCOLLECTS` | rkanren の在り処 |

### ディレクティブが付く位置

`-P omp`、`-P gpu`、`-P acc` は単に最外ループに注釈を付けるわけではありません。
候補は外側から順にループ運搬依存の有無を検査され、最初に通ったループに
ディレクティブが付きます。どれも通らなければその関数は逐次のままです。
検査は片側に保守的で、そのループのどの反復も触らない場所へ書き込むことが
証明できた場合にのみ注釈を付けます。したがって並列化できたはずのループが
そのまま残ることはありますが、できないループに注釈が付くことはありません。

何をもって証明とするか:

- すべての `vector-set!` の添字がループ変数について単射であること。添字が
  変数そのものであるか、行優先の `(+ (* i S) rest)` の形で `rest` が `i` を
  含まず `S` が内側ループの回数であること (これが行同士を素にします)
- ループが書き込む配列が、別の添字で読まれていないこと (それは他の反復の
  要素だからです)。2 つの名前は、プログラムのどこかで同じ配列になりうるなら
  1 つの配列と数えます。代入、呼び出し、ループの変数、同じ表・リスト・配列から
  取り出した場合などで、どの関数の中で起きても同じです
- ループが呼ぶ関数が、ループの文面に見えないことをしないこと。出力する、
  promise を force する、大域変数で数える、渡された関数(どれか分からないもの)を
  呼ぶ関数があれば、ループは逐次のままです
- ループの始まりと終わりを求める式(スレッドごとに計算します)が、上のようなことをせず、
  ループの書くものを読まないこと
- ループ内で代入されるスカラーが、ループ内で束縛されていて私的であるか、
  あるいは `(set! acc (+ acc E))` の形でのみ更新されること。後者では
  ループを拒否する代わりにディレクティブが `reduction(+:acc)` を伴います

たとえば座標降下では、掃引ループは前の掃引が書いたものを読むので拒否され、
座標ループは `c` 全体を書いてその 1 要素を読むので拒否され、ディレクティブは
最内の更新に付きます。`cs[i]` を読んで `cs[i+1]` を書く prefix sum は
どの階層でも拒否され、逐次のままです。

スレッドは無料ではないので、注釈が付いたループには仕事量の番人も付きます。
p 行それぞれが長さ p の内側ループを回すなら `#pragma omp parallel for if((p*p) > 65536)`、
平らなループなら `if(n > 65536)` です(内側の回数は、ループの前で評価できるときに使います。割り算や
配列の要素を含む回数には `n > 0 &&` を前に付けます。1 度も回らないループでは、割る数が 0 だったり、
その要素がなかったりするからです)。
仕事量がリテラルで閾値未満のループには注釈を付けません。終了条件(1 ずつ進む変数の
`=`、`>=`、`>`。相手は整数)から反復回数を読めないループにも付けません。回数がなければ番人も
付けられず、番人のない指示はどれほど短いループでも呼ぶたびにスレッドを立てるからです。
閾値は `SCM2CPP_OMP_MIN`(既定 65536、256 x 256 の入れ子の仕事量)です。1024 では、
SMO の反復ごとに回る長さ 5000 のループのために、負荷の高い機械で fit が 0.4 秒から
43 秒になりました。実行時に決める意味は、1 つの翻訳済みカーネルが 100 列でも 10 万列でも
呼ばれうるところにあります。指示の下のループの条件は OpenMP の正規の形(`i < n`、
`k <= l`)で書きます。MSVC と OpenACC はこの形でないと受け付けません。増分も `i += 1` と書きます
(関数テンプレートの中の指示付きループで、g++ は `i = (i+1)` を受け付けません。
`probe/omp-template.scm`)。実行時に決める番人は
`if` 節ではなく、ループを 2 通り書きます: `if (仕事量 > 閾値) { #pragma omp parallel for .. }
else { .. }`。`if` が偽の指示の下のループも、切り出された関数を通り縮約をメモリ越しに
行うので、逐次の PCA が 2 割遅くなったためです。

どの指示にも `num_threads(scm2cpp::omp_team())` が付きます(`scm2cpp.hpp`)。
チームは OpenMP が与える数(`omp_get_max_threads()`。`OMP_NUM_THREADS`、
`omp_set_num_threads`、threadpoolctl はどれも効きます)ですが、何も指定が
なければ物理コア 1 つにつき 1 スレッドまでです。OpenMP 自身の既定は論理 CPU
1 つにつき 1 スレッドで、libgomp の待機スレッドは空回りして待つので、同じ機械で
ほかの仕事が動いた途端に崩れます。10 コア 20 スレッドの機械で、3000 列・600 段の
LARS の経路は 10 スレッドで 0.21 秒、20 スレッドではほかの仕事が中程度に動いて
いるとき 1.2 秒、さらに 4 プロセスが動くと 3.9 秒でした。`SCM2CPP_OMP_THREADS=n`
は物理コア数の代わりの上限を与え、`OMP_NUM_THREADS` を設定したときは上限を
付けません(指定した数がそのままチームになります)。物理コア数を数えるのは
Linux だけで(このプロセスが走れる CPU の、兄弟スレッドの組の数)、ほかの OS では
上限を付けません。すべてのコアがほかの仕事で埋まっている機械では
`OMP_WAIT_POLICY=passive`(libgomp の読み込み時に読まれるので、プロセスの
起動前に設定します)で待機スレッドが眠って待つようになります。機械が空いて
いるときは遅くなります(同じ経路で 0.34 秒)が、ほかに 10 プロセスが動いていても
時間が変わらなかった設定です(0.31 秒。空回りで待つ 10 スレッドは 0.3〜1.2 秒)。

`./run-tests-omp.sh` は、`run-tests.sh` が逐次出力を検査するのと同じやり方で
これを検査します。`-P omp` で翻訳し、`-fopenmp` でコンパイルし、Racket と
結果を比べます。競合は毎回顕在化するとは限らないので、1 事例につき複数回
走らせます。`run-tests.sh` にも、カーネル(SMO のソルバ、PCA、混合分布、FastICA、
L-BFGS、k-means、F 統計量、DBSCAN)に対する omp の回があり、受け入れられたループが
どれも 4 スレッドで走るよう `SCM2CPP_OMP_MIN=1` で翻訳します。

### 積分画像の書き換えと `--llm-hints`

`-I` は、各軸について配列自身の広がりまでのすべての添字 `i1,...,ik` に対し、
原点 `(0,...,0)` からその添字までの箱にわたる和を計算するループ入れ子 —
階数 `k` に対して O(n^(2k)) の計算 — を、1 回 O(n^k) の面積和テーブル構築と
O(n^k) 回の問い合わせに書き換えます。階数は与えるものではなく、入れ子が実際に
持つ軸数から発見されるので、同じオプションが素の列に対する走査和 (`k=1`)、
2 次元画像 (`k=2`)、3 次元体積、と正方でも長方形でも同じように働きます。
書き換えはその形が正確に認識されたときだけ発火するので、違う配列を挙げても、
入れ子が合致しない配列を挙げても、コードは変わりません。実際に見つかった
階数と食い違う階数を指定した場合 (3 軸の入れ子に `v:2`) も同様です。

```console
$ racket scm2cpp-file.scm -t scm2c.typ -I v sample.scm       # 手で示唆
$ racket scm2cpp-file.scm -t scm2c.typ -I "v w" sample.scm   # 複数
$ racket scm2cpp-file.scm -t scm2c.typ -I v:2 sample.scm     # 階数を主張
$ racket scm2cpp-file.scm -t scm2c.typ -I auto sample.scm    # 全配列を試す
```

`--llm-hints` は `-I` の引数を手で与える代わりに提案させます。CMD は
プログラムのソースを標準入力として実行され、原点からの箱和でしか読まれないと
判断した配列の名前を空白区切り (必要なら `NAME:RANK`) で標準出力に印字すること、
あるいは何も出さないことが期待されます。CMD はその約束を守る任意のコマンドで、
Scm2Cpp は同梱しません。OpenAI 互換エンドポイントへの 1 行ラッパで十分です。

```python
#!/usr/bin/env python3
# llm-hint-cmd -- 標準入力からソースを読み、配列名を標準出力に印字する
import sys
from openai import OpenAI

client = OpenAI(base_url="http://localhost:4000/v1", api_key="...")
resp = client.chat.completions.create(
    model="qwen3.6",
    messages=[
        {"role": "system", "content":
         "Some arrays are written first and afterwards only read inside a "
         "loop nest that sums, for every index up to the array's own extent "
         "on each axis, every element from the origin to that index -- a "
         "box sum from the origin, of whatever rank the array has. Reply "
         "with ONLY the space-separated names of those arrays, or nothing."},
        {"role": "user", "content": sys.stdin.read()},
    ],
    max_tokens=100,
)
print(resp.choices[0].message.content)
```

```console
$ racket scm2cpp-file.scm -t scm2c.typ --llm-hints ./llm-hint-cmd sample.scm
$ racket scm2cpp-file.scm -t scm2c.typ --llm-hints "ask-local -n 100" sample.scm
```

1 つの列の複数の文が同じ配列に対する箱和の入れ子であり、その間に
その配列が変わらないと解析が示せるとき (その名前でも別の名前でも、入れた先の
配列の行や表の値としても、呼び出した関数の中でも書かれず、名前に別の配列も
入らない)、最初の入れ子で 1 つのテーブルを作り、残りが共有します。間に書き込みがあれば
入れ子は単に分かれ、それぞれが自分のテーブルを持ちます。同じ関数単位の書き込み
解析は、関数が決して書かないコンテナ引数を、生成される署名で `const ... &` と
印づけるのにも使われます。

CMD が見つからない場合や、使える出力を出さなかった場合、翻訳は
`--llm-hints` が与えられなかったかのように進みます。いずれにせよ提案は
あくまで示唆です。名指しされた配列も、箱和の形が実際に認識されたときだけ
書き換えられるので、誤った提案は何も変えません。そして結果は他のビルドと
同様に検査されることが前提です — `./run-tests.sh` は、どのオプションで
生成されたかに関わらず、すべての回帰事例を翻訳し、コンパイルし、実行します。

### 何を保存するかの提案: `repeat-scan.rkt` と `memo-propose.rkt`

`repeat-scan.rkt` は、厳密にできる部分を担います。副作用のない部分式は
その自由変数の関数なので、それらの変数が一致すれば 2 つの出現も一致します
(ループ添字も含めて)。このツールは、繰り返される副作用のない部分式を、
何に依存しているかとともに列挙し、反復ごとに変わる変数とそうでない変数を
分けて示し、`-c CMD` を与えるとどれをテーブルにする価値があるかをモデルに
尋ねます。繰り返しを見つけるのは機械的な作業ですが、どれを保存すべきかは
ループの入れ子構造とテーブルの大きさに依存し、そここそ尋ねる価値のある
判断です。移動平均に対する lasso について尋ねたところ、ローカルモデルは
すべての候補を却下し、30x600 のテーブルは埋めるほうが省く算術より高くつくと
理由づけました — 実測が既に裏づけていた通りです。限界はその作業階層に
あります。素朴な二次の prefix sum には繰り返される部分式が 1 つもありません。
そこでの無駄は繰り返された式ではなく重なった範囲だからです。

`memo-propose.rkt` は別の問いを立てます。「この形を書き換えよ」ではなく
「繰り返しの作業を共有するには何を保存すべきか」です。会話を段階に分けて
進め (何を保持するか、次にプログラム自身の構造がそれを保持可能にするか、
最後に書き換え後のプログラム)、答えを 2 つの関門にかけます。1 つ目は
お馴染みのもの、元と同じものを印字すること。2 つ目は複数のサイズで時間を
計り、コストの伸びが明らかに緩やかであることを要求します。ここでの提案は
完全に正しくてまったく速くならないことがあり、それを見分けられるのは
計時の関門だけだからです。

```console
$ racket memo-propose.rkt -c "ask-local -n 900" -s "400=400,1600,3200" \
    -o faster.scm kernel.scm
  original: (1.0 5.6 38.5)  (grew 37.4-fold)
  proposed: (0.4 0.4 0.5)   (grew 1.2-fold)
memo-propose: accepted -> faster.scm
```

`-s NAME=A,B,C` は、変化させるプログラム中のリテラルを指定します。2 つ目の
関門は働きに見合います。すべての部分和を律儀にテーブルへ保存しておきながら
結局再計算する書き換えは、答えの検査は通り、ここで「コストの伸びが元と同じ
ままだ」と告げられて拒否されます。

### 生成コードのコンパイル

| 設定 | コンパイラ起動 |
|---|---|
| 既定 | `g++ -std=c++17 -include boost/operators.hpp -include boost/optional.hpp` |
| `-P omp` | `-fopenmp` を追加 |
| `-P gpu` | `-fopenmp -foffload=nvptx-none -fcf-protection=none -fno-stack-protector` を追加 |
| `-P thrust` | `nvcc -O2` でコンパイル |

## 対応している部分集合

`define`、`lambda`、`let`、名前付き `let`、`letrec`、`if`、`cond`、`when`、
`unless`、`begin`、`do`、`set!`、マクロ(`define-macro`、`define-syntax`)、
`vector-ref`、`vector-set!`、`vector-length`、`make-vector`、`list`、
`make-list`、`list-ref`、`list-tail`、`length`、`reverse`、`car`、`cdr`、
`cons`、`'()`、`null?`、`pair?`、`append`、`map`、`for-each`、`display`、`newline`、
`string-append`、`not`、`zero?`、数値演算子と比較、通常の初等超越関数、
`delay`/`force` と遅延ストリーム、`make-hash`、`hash-ref`、`hash-set!`、
`hash-has-key?`、`hash-count`。引数の数が決まっているものは、`(map car rows)` や
`(fold + 0 l)` のように名前で渡せます(それを呼ぶ lambda として書き出します)。

マクロはトップレベルで定義します。使う所の前でも後でもかまいません。`define-macro`
(2 通りの書き方)、`defmacro`、`syntax-rules` か手続きによる `define-syntax`、
`define-syntax-rule` が使えます。仮引数、局所変数、内側の関数がマクロと同じ名前なら、
その範囲ではマクロではありません。`define-syntax` の雛形が作る変数は、使う側に同じ名前の
変数があっても別の変数です(`probe/patterns-macros.scm`)。

ほかに `case` と準クォート(マクロと一緒に、キーを 1 度だけ束縛した `cond` と、
`list` / `append` に書き換えます)、クォートしたシンボルとリスト、`symbol->string`、
`string->symbol`、`error`、`dynamic-wind`、`vector-map`、`vector-for-each`、
`vector-fill!`、1 本のリストに対する `map` / `for-each`、そして文字と文字列:
`string-length`、`string-ref`、`substring`、`string-copy`、`make-string`、
`string-upcase`、`string-downcase`、`string=?`、`string<?`、`string>?`、
`char->integer`、`integer->char`、`char-upcase`、`char-downcase`、
`char-alphabetic?`、`char-numeric?`、`char-whitespace?`、`number->string`、
`string->number`(`probe/strings-chars.scm`、`probe/case-quasi.scm`、
`probe/traversals.scm`)。これらは `scm2cpp.hpp` の `char` と `std::string`
に対する関数です。これらの名前や、翻訳器の知っているほかの名前(`max`、`not` など)の
関数をプログラム自身が定義していれば、そちらが呼ばれます。トップレベルでも、関数の
内側でも、仮引数でも、名前付き let でも同じで、C++ では `max_scm` のような名前に
なります(`probe/own-builtins.scm`)。シンボルは `scm2cpp::symbol`
で、名前の 64 ビットハッシュをリテラルならコンパイル時に計算するので、
シンボルの `eq?` やシンボルに対する `case` は整数の比較になります。
`eq?`、`eqv?`、`equal?` は、数を値で比べます(整数は、変数なら `std::int64_t`、
配列の要素なら `int` です)。`equal?` はベクタ、リスト、表、文字列の中身を
1 つずつ比べ、2 つのベクタの `eq?` は、どの表・リスト・配列から取り出したもので
あっても、同じベクタかどうかを答えます(`probe/patterns-equal.scm`)。2 つのリストの `eq?` も
同じです(`probe/patterns-lists-3.scm`)。C++ では答えられない問いが 2 つあり、警告が出ます。
double の変数が Scheme でも実数だったか(`(eqv? n x)` は 2 と 2.0 で真になる)と、型の違う要素を
持つ 2 つのリストが同じリストか(そのようなリストは値で、置いた場所ごとに写しがある)です。
`string->number` は double を返し、Scheme が `#f` を返す場合は NaN です。
NaN の扱いは Racket と同じです。`max` と `min` は、引数のどちらかが NaN なら NaN を返し、
x が NaN かどうかは `(eqv? x +nan.0)` で調べられます。
文字列は値です(関数には複製が渡ります)。そのため `string-set!` は提供
しません。`error` はメッセージと irritant を持つ `std::runtime_error` を
投げます。`dynamic-wind` は after をガードのデストラクタで実行するので、
return でも例外でも実行されます。

数は `std::int64_t` か `double` です。正確な分数は、整数どうしの `/` の結果と
同じく double になります。`1/3` は C++ の整数の割り算ではなく `(1.0/3)` と
書かれます。`quotient`、`remainder`、`modulo` などの整数演算は、double を
それが表す整数として受け取ります。`(quotient 7.0 2)` は 3 で、返す値は整数
です。`(vector ..)` リテラルに double が 1 つでもあれば要素はすべて double
になり、リテラルで書いた行列ではどの行もそうなります
(`probe/patterns-expr-2.scm`)。整数で始まる変数も、どこかで実数を受け取るなら
(ループの次の回でも、呼んだ関数の中でも)最初から double で、その値を受け取る
ものも double になります。整数の変数の値を実数の変数に入れても、もとの変数は
整数のままで、添字に使えます(`probe/patterns-widen-2.scm`)。

ベクタは、長さが定数なら `std::array<double,3>`、そうでなければ
`std::vector<double>` です。変数、配列の行、表の値、関数の値に長さの違うベクタが
入るなら、そこは `std::vector` になります。`(set! v (push v x))` でベクタを伸ばす
ことも、行ごとに長さの違う配列も書けます。ベクタは、どこに入れても同じ 1 つの
ベクタなので、要素の型はそれが入る場所すべてで共通です。どこかで実数のベクタと
並ぶなら、整数で作ったベクタも要素は double になります。ベクタと、ベクタでないもの
(`#f` や 0)は同じ場所に入りません。行をあとから入れる配列は、空のベクタ `(vector)`
を入れて始めてください(`probe/patterns-lengths.scm`)。数と `#f`(添字か `#f` を返す `find`
を `(if (find x v) ..)` と使うなど)、数と文字、数と文字列も同じです。C++ の型は場所ごとに
1 つなので、片方がもう片方に変わるか、コンパイルできません。その場合は警告が出ます。ただし、
本体の途中の文として書いた `if` のように、値を使わないものは数えません。

`map`、`for-each`、ループでたどるリスト、`cons`・`append`・`make-list` で作るリスト、
長さの違うリストと同じ場所に置かれるリストは、要素の型が 1 つ(`scm2cpp::list<T>`)で、
要素に実数が 1 つでもあれば double です。`car`、`cdr`、`(list-ref l 1)` で取り出す
だけのリストには、数と文字列とベクタを並べて入れられます(`boost::fusion::list`)。
複数の値を返すのにも使えます。その `cdr` を変数に置く、返す、たどるときは、要素の型が
1 つのリストになります(`(cdr (list "a" 1 2.5))` は double のリスト)。整数のリストへの `cons` は新しいリストを作り(必要なら
double の)、もとのリストは整数のままです。`reverse` も新しいリストを作りますが、中のベクタは
もとのリストのものと同じです。文字列と数の混じったリストの `reverse` は、2 つを逆の順に持ちます。
そのようなリストをたどると、警告が出て、C++ はコンパイルできません(`probe/patterns-lists.scm`、
`probe/patterns-lists-2.scm`)。

要素の型が 1 つのリストは、Scheme と同じく、もとにしたリストと要素を共有します。
`(cons x l)` は `x` の後ろに `l` そのものを持ち、`(cdr l)` は `l` の先頭より後ろの部分そのものです。
別の名前、仮引数、表に入れたときも、渡るのは写しではなく同じリストです。`cons`、`cdr`、`length` の
時間はリストの長さによらず、`append` が写すのは最後のリスト以外です(`probe/patterns-lists-3.scm`)。

`do` は C++ のループになります。次の回を、回の最後でだけ呼ぶ名前付き `let` も同じです。最後というのは、
`if` や `cond` の枝、`when`・`let`・`begin` の最後の式、そこに置いた別のループの中です。数える変数(添字)があれば
`for` になります。

```scheme
(define (dot a b n)
  (let loop ((i 0) (s 0.0))
    (if (= i n) s (loop (+ i 1) (+ s (* (vector-ref a i) (vector-ref b i)))))))
```

```cpp
double s = 0.0;
for( std::int64_t i = 0 ; i < n ; i += 1 ) {
    s = (s+(a[i]*b[i]));
}
return s ;
```

変数が 2 つの `do` で書いても、`i` だけの `do` の中で `(set! s ..)` としても、C++ の文面は同じです。終わりが 1 か所で、
添字と、回ごとに変わる数だけを持つループは、翻訳器の中で 1 つの形になるためです(`counted-loops.scm`)。どの書き方でも、
並列化の指示(`-P`)と、区間和の表が使われます(`probe/patterns-counted.scm`)。`i` が 1 ずつ進み、`n` が変わらない
ときの `(= i n)` は `i < n` と書きます。`n` より大きい所から始めると、Scheme ではループが終わりません。

数える変数がなければ `while` になります。

```scheme
(let loop ((l l) (few '()) (many '()))
  (cond ((null? l) (list few many))
        ((< (car l) k) (loop (cdr l) (cons (car l) few) many))
        (else (loop (cdr l) few (cons (car l) many)))))
```

このループは、どんなに長いリストもたどれます(`probe/patterns-rounds.scm`)。要素ごとに自分を呼ぶ関数は、全要素分の
スタックを使います。`(+ 1 (loop (cdr l)))` のように、次の回の値を使って何かする名前付き `let` も、C++ では
そのような関数になるので同じです。普通の 8 MB なら 5 万要素ほどまで動きます。

C++ では、宣言やループは文の位置にしか書けません。そこで、値の前に要るもの(`let` の変数、`begin` の文、
ループ)は、その値を使う文の前に書きます。

```scheme
(define (spread a b n)
  (/ (do ((i 0 (+ i 1))
          (s 0.0 (+ s (let ((d (- (vector-ref a i) (vector-ref b i)))) (* d d)))))
         ((= i n) s))
     (let ((m (- n 1))) (* 2.0 m))))
```

```cpp
double s = 0.0;
for( std::int64_t i = 0 ; i < n ; i += 1 ) {
    double d = (a[i]-b[i]);
    s = (s+(d*d));
}
std::int64_t m = (n-1);
return (s/(2.0*m)) ;
```

評価の順は Scheme と同じです。前に出すことで隣の引数の値が変わるときは、その引数を `arg1`、`arg2` という変数に
先に取っておきます。評価されるとは限らないもの(式の一部になっている `if` の枝の中、`and` の 2 つ目以降の項の中)、
終わりが 2 か所以上あるループ、自分で作ったベクタを値にする `let` は、式の中に残します。C++ のラムダ式をその場で
呼ぶ形です(`probe/patterns-in-front.scm`)。

トップレベルの関数は、C++ の関数になります。本体の中で `let` や `define` が名前を付ける関数は、専用の構造体の値になり、
その場所で宣言されます。名前のない lambda も同じです。

```scheme
(define (total v k)
  (let ((g (lambda (i) (* k (vector-ref v i)))))
    (+ (g 0) (g 1))))
```

```cpp
struct g_fn {
    scm2cpp::cspan<double> v;
    double  k;
    g_fn( scm2cpp::cspan<double> v,  double  k ):v(v),k(k)  {}
    double operator()( std::int64_t  i  )
    {
        return (k*v[i]) ;
    }
} g(v, k) ;
return (g(0)+g(1)) ;
```

どんな関数でも入る場所(仮引数、関数の配列の要素、あとで別の関数を代入する変数)は `std::function` です
(`probe/patterns-functions-2.scm`)。

空リスト `'()` の要素の型は、同じ場所に来るほかのリストから決まります。
`(if (= n 0) '() (cons n (down (- n 1))))` なら整数のリスト、`'()` で始めた変数に
あとで `(cons 1.5 l)` を入れるなら実数のリストです。何も入らないまま終わるものは
実数のリストになります。大域の名前 `(define nil '())` は、使う場所ごとに別の要素の
リストとして使えます。数やベクタと同じ場所に来る `'()` には警告が出て、C++ は
コンパイルできません(`probe/patterns-empty-lists.scm`)。

promise か、引数のない関数への `cons` はストリームを作ります
(`scm2cpp::stream_cell<T>`)。`(cons i (delay (from (+ i 1))))` の残りは
`(force (cdr s))` で、計算は一度だけです。`(cons i (lambda () (from (+ i 1))))` の
残りは `((cdr s))` で、呼ぶたびに計算します。ストリームの終わりは `'()` です
(`probe/patterns-streams.scm`)。

C++ は `main` を実行し、トップレベルの文もそこで動きます。プログラムは
`main` を定義するだけでも、自分から `(main)` と呼んでも構いません。呼んだ
場合、本体はその呼び出しの位置(ほかの文の間)に置かれます。C++ の大域変数は
`main` の前に値が決まるので、値が前の文に左右されうる定義では、それより前の
文を値の計算の一部として実行します(`double y = y_value();`)。

クロージャは値で捕まえるので、`lambda` が捕まえ、かつ `set!` で変える
変数は、型推論の前の処理(代入変換)で箱に入れます。箱は
`scm2cpp::box<T>` という 1 つのヒープ上のセルで、定義した側、クロージャ、
その複製のすべてが共有します。`(let ((n 0)) (lambda () (set! n (+ n 1)) n))`
で作ったカウンタは数を覚え、`vector-for-each` の中で書いた累積値は後から
読めます(`probe/closure-state.scm`)。対象は明示的な lambda だけです。
名前付き let、`do` ループ、内部の関数 define は自由変数をもともと参照で
持つので、ループの変数は箱に入りません。ただし、
`(for-each (lambda (x) (set! sum (+ sum x))) l)` のように、ループの中の
`lambda` が代入するループの変数は箱に入れ、Scheme と同じく回ごとに新しい箱に
します(`probe/patterns-replaced.scm`)。

ベクタ、リスト、ハッシュ表は参照で捕まえます。作られたスコープが続いている
あいだはそれで正しいのですが、返されるクロージャや、外に置かれるクロージャ
(大域変数、外のベクタや表、promise に入るもの)は、そのあとも残ります。
そこで、そういうクロージャが読むものも箱に入れます。

```scheme
(define (mk n)
  (let ((a (make-vector n 0.0)))
    (fill! a n)
    (lambda (i) (vector-ref a i))))
```

```cpp
scm2cpp::box< std::vector<double> > a_box = scm2cpp::make_box (std::vector<double>(n,0.0));
std::vector<double> & a = scm2cpp::unbox (a_box);
fill(a,n)  ;
```

`a` は、ループや呼び出す関数から見れば普通のベクタです。クロージャは `a_box`
を持ち、その複製もすべて同じ箱を持ちます。1 本のベクタを読む 2 つのクロージャは
箱を共有します。クロージャが読む変数がループの変数なら、ループは箱を次の回へ
渡し、自分を呼ぶ関数も同じです。そのベクタを返す関数は箱を返すので、呼び出した側が
書いた値をクロージャも読みます。`(getter (make-vector 4 2.0))` のようにベクタが
引数のときは、呼び出しを関数の本体で置き換えます。大域変数や呼び出し側の
ベクタのように、いずれにせよ残るものは、その場所のまま読みます。そういうベクタと、
その場で作ったベクタのどちらかを条件やループで選ぶ場合は、両方を箱に入れます
(`probe/patterns-closures.scm`、`probe/patterns-closures-2.scm`)。

そういうクロージャが呼ぶ局所関数は lambda にして、クロージャがその写しを持ちます。
自分を呼ぶクロージャを作る関数やループは、読むものを引数で受け取るトップレベルの
関数にします。

```scheme
(define (upto n)
  (let loop ((i 0))
    (if (= i n) '() (cons i (lambda () (loop (+ i 1)))))))
```

```cpp
scm2cpp::stream_cell< std::int64_t > upto_loop( std::int64_t n, std::int64_t i )
{
    if( i == n ) {
        return scm2cpp::stream_cell< std::int64_t >()  ;
    } else {
        return scm2cpp::make_stream(i,[=]() {
            return upto_loop(n,std::int64_t((i+1)))  ;
        })  ;
    }
}
```

互いに呼び合う局所関数も、どこで使うかによらず同じようにします(C++ の関数の中では、
後ろで定義したものを呼べないからです)。回ごとに変わるループの変数や、`set!` で別の
ものになるベクタ・リストを読むものは、警告を出してその場に残します
(`probe/patterns-functions.scm`)。

表そのものを読むクロージャや promise の表は、その関数の中で使い終わるか、関数の
戻り値になるだけなら、箱が要りません。C++ は受け取る側の場所に表を作るからです。
箱に入れると、表とクロージャが互いを持ち合うので、解放されません。

非対応: 継続、一般の末尾呼び出し除去、提供されるリスト型・ストリーム型を
超える任意のヒープ確保再帰データ、および上記以外の R7RS。`define` で作った
関数が末尾位置で自分を呼ぶ形と、2 つの関数が呼び合う形でスタックが伸びないのは、
C++ コンパイラが呼び出しをジャンプに変える場合だけです(g++ では `-O2` 以上)。
名前付き `let` で書いたループなら、いつでもループになります。

promise はメモ化する呼び出し可能オブジェクトで、promise のベクタは遅延表に
なります。`(make-vector n (delay 0))` に、他のセルを force する `(delay ..)`
を詰めれば、依存順に埋まる動的計画法で、各本体は 1 回だけ走ります
(`probe/promise-table.scm`)。別の変数、クロージャの中、ベクタの写しのように
名前がいくつあっても promise は 1 つで、複製は状態を共有します
(`probe/patterns-promises.scm`)。force は書き込みとして数えるので、promise を
force するループは並列にならず、promise の表は可変参照で捕獲されます。

ハッシュ表は鍵型と値型を 1 つずつ持ち、どちらも使われ方から推論されます。
`(make-hash)` は `std::unordered_map<K,V>` に、鍵自体がコンテナなら
`std::map<K,V>` になります。既定値付き `hash-ref` は `count ? at : 既定値`、
`hash-has-key?` は `count > 0`、`hash-count` は `size` です。既定値が関数のとき
(`(hash-ref memo n (lambda () ..))`)は、見つからないときだけ中身を計算します。既定値が
名前の付いたベクタのときは、写しでなくそのベクタです(`(hash-ref h k v)` を通して書くと、
見つからなければ `v` に書きます)。表はベクタと
同じく関数呼び出しを参照で越え、`hash-set!` は書き込みとして数えられます。
これが、引数が小さな整数添字でない関数のメモ化です。表は実際に呼ばれた
分だけ育ちます(`probe/hash-memo.scm` は疎な引数にわたる Collatz の
ステップ数をメモ化し、文字列鍵の集計も行います)。`define-memo` マクロは
普通の `define-macro` ソース `probe/define-memo.scm` で、include で取り
込みます。メモ化する本体の文は文の位置に置く必要があります。`let` に
束縛された `(begin ..)` は C++ の式にならなければならないからです。
`probe/fib.scm` は誰もが知る 1 つの関数の上に 2 つのイディオムを並べた
ものです — ハッシュ表による `fib-memo` と promise のベクタによる
`fib-lazy` で、fib(40) に対しどちらも本体が 41 回走ることを Racket と
C++ の両方で示します。どちらも書き換えが見つけるものではありません。
木構造の再帰を表埋めループにしていた規則は規則探索とともに消え、代わり
にサブセットが用意するのがこの 2 つの形です。

トップレベルの `(include "file.scm")` は Racket の `include` と同じく、
そのファイルのフォーム群の代わりです。パスは書かれたファイルからの相対で、
含まれたファイルがさらに include してもかまいません。差し込みはテキスト
上で、何かがプログラムを読む前に行われるので、翻訳器・オラクル・提案
ツール・`-S` はどれも 1 つのプログラムを見ます。`-M` の Python ローダと
生成される C++ に違いは現れません。`examples/` の lasso カーネル群は
`soft-threshold` をコピーではなくこの形で共有しています
(`examples/kernel-only/soft-threshold.scm`)。1 つのファイルは 1 つの
プログラムに 1 度だけ差し込まれます。直接でも別の include 経由でも、
2 度目の include は何も足しません。そのため `soft-threshold.scm` を
それぞれ include する 2 つのカーネルを並べて include できます
(`examples/kernel-only/lasso-auto.scm` が `lasso-kernel.scm` と
`lasso-cov.scm` を取り込みます)。

Scheme の値は定まった型の C++ オブジェクトへ対応づけられます。その帰結を
1 つ明記しておきます。ベクタに付けた 2 つ目の名前はコピーではありません。
`(let ((d a)) ..)`、`(let ((d (if c a b))) ..)`、変数が `a` になり次に `b` に
なるループのどれでも、一方の名前を通じた書き込みはもう一方からも見えます。
C++ の名前は参照か、ループの次の歩で別のベクタを指せるビュー
(`scm2cpp::span`、`cspan`、`ref`)になります。ベクタは、条件のほか、`case`、
ループ、枝の中の `let` で選んでもかまいません。選んだ配列から行を取り出す
`(let ((r (vector-ref (if c m k) 1))) ..)` も同じです。ただし、表・リスト・
promise が持つ配列の行を枝に書く `(if c (vector-ref m 1) (vector-ref (hash-ref h k) 1))`
は写しになり、どちらかに書き込みがあれば警告が出ます
(`probe/patterns-handed-3.scm`)。

表、リスト、promise、クロージャ、ベクタの配列が持つベクタも同じです。C++ の
入れ物は写しを持つことになるので、そのベクタに書き込みがあれば、入れ物の中身を
箱(クロージャが使うのと同じハンドル)にし、ベクタを入れる名前と取り出す名前も
箱にします。

```scheme
(define (count! h k)
  (let ((row (hash-ref h k)))
    (vector-set! row 0 (+ (vector-ref row 0) 1.0))))
```

```cpp
void count( const std::unordered_map< std::int64_t,scm2cpp::box< std::vector<double> > > & h, std::int64_t k )
{
    scm2cpp::box< std::vector<double> > row_box = h.at(k);
    std::vector<double> & row = scm2cpp::unbox (row_box);
    row[ 0 ] = (row[0]+1.0)   ;
}
```

箱には確保と間接参照の手間がかかるので、写しでは答えが変わる場所にだけ入れます。
ベクタを読むだけの表は、ベクタをそのまま持ちます。ベクタの配列も行をそのまま持ち、
行の名前は参照です。例外は、1 本の行が 2 か所にある場合(`(make-vector n row)` は
どの枠にも同じベクタを入れ、`(vector v w)` はもう名前のあるベクタを入れます)と、
名前が付いているあいだに別の行が入る場合です。
`(set! v w)` のあと、2 つの名前は同じベクタです。一方がまだ読まれるあいだに他方へ
書き込みがあれば箱になり、なければ `v` は写しです(`probe/patterns-held-1.scm` から
`-4.scm`、`probe/patterns-handed-1.scm`、`probe/patterns-assigned.scm`)。

呼び出した関数がその場所に別のものを入れても、名前が表すベクタ・リスト・表と、
`map`、`for-each`、ループがたどっているものは、もとのままです。写しを持つか、書き込みが
ある場合と、名前がなくなったあとも残って(関数の値、クロージャ・リスト・表の中)書かれる
かもしれない場合は箱にします。自分が入っている場所(変数、配列、表)に別の関数を入れる関数も、
最後まで実行されます(`probe/patterns-replaced.scm`)。

値として渡したり条件で選んだりする関数は、普通のベクタを受け取り、普通のベクタを
返します。プログラムの中で誰も呼ばない関数(`-M` で Python が呼ぶもの)も同じです。
そういう関数が表に入れたベクタは写しで、どちらかにあとで書き込みがあれば警告が
出ます。そういう呼び出しが返したものへの書き込みが失われるときは、呼び出しと
ベクタの名前を示して翻訳を止めます。写しのつもりなら `(vector-copy ..)` と
書いてください。箱を受け取る関数は、`-M` の C の入口になりません。

### 配列と fold の層

どのプログラムでも、定義しなくても使えるマクロがあります — 正典は
`array-macros.scm` で、プログラムが同じ名前でマクロか関数を定義すれば、
そちらが使われます。格納は配列 1 つにつきフラットなベクタ 1 本、添字は常に
1 つのアフィン式なので、生成される C++ は手書きのフラットカーネルと同じ
ループネストになり、更新形式は導出(`--derive`)が持ち上げるちょうどの形に
展開されます — この層で書いた掃引が導出から代数を隠すことはありません。

| 形式 | 意味 |
|---|---|
| `(range-for (i n) body ...)` / `(range-for (i a b) body ...)` | ループ `i = 0..n-1` / `a..b-1`。終わりの式は、この形でも次の 2 つでも、ループの外の式です。`n` の中に `i` があれば、ループの変数ではなく外側の `i` を指します |
| `(range-fold ((acc init) (i n)) e)` | fold。`e` が次の `acc` を与える |
| `(range-sum (i n) e)` | `e` の総和(名前なしの fold) |
| `(with-arrays ((a (d0 d1 ...)) ...) body ...)` | 形状つきフラット配列の宣言。配列にはそれだけの要素があり、ある軸のために書いた添字はその軸の中に収まる、という約束でもあり、`--derive` はそれを前提にします |
| `(array-ref a i j)` / `(array-set! a i j v)` | 行優先の添字。値は最後(SRFI 25 と同じ) |
| `(array-inc! a i j e)` / `(array-dec! a i j e)` | `a[i,j] += e` / `-= e` |
| `(array-inc! y e)` / `(array-dec! y e)` | ベクタ式またはスカラ `e` の要素ごと `y += e` / `-= e` |
| `(array-mul! a i j e)` / `(array-div! a i j e)` | `a[i,j] *= e` / `/= e` |
| `(array-mul! y e)` / `(array-div! y e)` | ベクタ式またはスカラ `e` の要素ごと `y *= e` / `/= e`(2 次元 `y` と行列式またはスカラも同様)。`(matmul a b)` なら積を `y` と同形の一時配列に作ってから掛け、`--blas` / `--cublas` はその積を `array-set!` のものと同じく下ろす |
| `(array-sum e)` | ベクタ式の総和。行列式なら全要素の総和 |
| `(array-reduce op id e)` | `+` `*` `min` `max` と単位元 `id` による同じ fold |
| `(array-set! s i j (array-sum (box v i j)))` | 前置 box 和: `s[i,j]` に `[0,i]×[0,j]` 上の fold |
| `(array-sum (sub a lo1 hi1 ...))` | 超矩形上の和 — numpy の `a[lo1:hi1, ...].sum()` |
| `(array-dot u v)` | `(array-sum (* u v))` |
| `(array-gather! dst src idx)` | `dst[i] = src[idx[i]]` — numpy の `dst = src[idx]`。反復が独立なので `-P omp` で並列化 |
| `(array-permute! a idx)` | 一時コピー経由の `a = a[idx]` |
| `(row-inc! a i e)` / `(row-dec! a i e)` | 2 次元 `a` の行 `i` に `+= e` / `-= e`(`e` はベクタ式かスカラ)。添字を増やせば `(row-dec! a i j e)` は 3 階 `a` の fiber `a[i,j,:]`。`=`、`*=`、`/=` は `row-set!`、`row-mul!`、`row-div!` |
| `(col-inc! a j e)` / `(col-dec! a j e)` | 2 次元 `a` の列 `j` に `+= e` / `-= e`(stride 付き)。`(col-dec! a j k e)` は fiber `a[:,j,k]`。`col-set!`、`col-mul!`、`col-div!` も同様 |
| `(array-set! y e)` | ベクタ式 `e` の `y = e`。2 次元 `y` と行列式 `e` なら行列全体(`array-inc!`/`array-dec!` も同様で、スカラでもよい) |
| `(array-set! g (matmul x (transpose x)))` | 2 次元 `x` の行どうしの Gram `g = x x'`、numpy の `x @ x.T`。展開は上三角とその写し。一般の積は `(matmul a (transpose b))` と `(matmul a b)` |
| `(array-set! c (matmul x v))` | ベクタ `v` に対する `c = x v` — 各行の内積 |
| `(array-dec! r (matmul (transpose x) d))` | ベクタ `d` に対する `r -= x' d`、スカラ倍した行の和(`array-inc!`/`array-set!` も同様)。`d` が行列式なら行ごとの `r -= d' x` |
| `(array-set! g (matmul (transpose x) x))` | *列*の Gram `g = x' x`。`(n p)` と宣言した `x`、つまり設計行列を n 行 p 列(numpy の C 順)で持つとき。`(array-dec! r (matmul x d))` が対になる `r -= x d`。`d` はベクタでも行列式でもよい(n 行 T 列で持つ行列残差) |
| `(array-set! y (contract (k ..) (i ..) (a la ..) (b lb ..)))` | 縮約、numpy の einsum: `y[i ..] = k .. について a * b の和`。各オペランドの軸に添字を順に名前で載せる(`(x k i)` は和を取る添字が第 1 軸の `x`)。`a`、`b` は任意階数の宣言済み名か、同形の名前の上の式。`array-inc!` / `array-dec!` で `+=` / `-=`。上の `matmul` はどれも添字 2 つの縮約で、`--derive` が書くのはこの形: `(contract (i) (k1 k2) (x k1 i) (x k2 i))` が Gram、オペランドの切り方も階数も問わない。オペランドは 3 つ以上でもよく、`(contract (i) (k1 k2) (x k1 i) (w i) (x k2 i))` は重み付きの Gram `x diag(w) x'`。両オペランドと `y` の先頭にあって和を取らない添字はバッチ(`(contract (k) (l i j) (e l i k) (e l j k))`: スラブ `l` ごとに積 1 つ) |

**ベクタ式**とは: 宣言済みの 1 次元名、`(row a j)`(展開時の
array-curry)または `(col a j)`(列、stride 付き)— 添字を増やした `(row a i j)` / `(col a j k)` は 3 階配列の最後の軸 / 最初の軸に沿った fiber —、`(slice u lo hi)` / `(slice u lo hi step)`(numpy の
`u[lo:hi:step]`、半開区間)、スカラをブロードキャストするベクタ式上の
`(+ - *)`、そして `(scale c v)`(名前を持ったスカラ倍)。**行列式**は
宣言済みの 2 次元名と、その上の `(+ - *)` / `(scale c m)`。式の木は展開まで
見えたままなので、導出は代数に対して働けます: `y -= coef*u` は
`(array-dec! y (scale coef u))` であり、構造を隠す融合プリミティブでは
ありません。

形式の評価は numpy と同じです。右辺は、左辺の配列に何かを入れる前の値で決まります。
`(array-div! u (vector-ref u 0))` は `u` の全要素を 1 つの数で割り、`(row-inc! g 1 (col g 0))` は
元の列を足し、`(array-set! g (matmul g g))` は `g` の 2 乗です。ループが、自分の書いた要素を
後で読むことになる形では、右辺を先に別の配列へ作ります(`(array-inc! u (scale c v))` では要りません)。
添字や式の中の数は、関数を呼ぶものでも一度だけ評価します。`for` の節の境界とベクタも同じです。
名前が 2 つあれば配列も 2 つとみなします(BLAS と同じ)。

`matmul` の各形は導出が外へ出す積をそのまま書いたもので、
`--blas` / `--cublas` はそれぞれをライブラリ呼び出し一回に置き換えます
(意味はループ入れ子、呼び出しは同じ積をライブラリから)。

### 部分集合が期待する作法

- union 型なし: 「ベクタまたは `#f`」は翻訳できない。「数または `#f`」には警告が出る
  (C++ では 0 が偽になる)。事前確保バッファ + 0/1 フラグか、値がないことを表す数
  (-1 など)を使う。
- 複数の値はリスト `(list vec num)` で返し、`car`、`cadr`、`(list-ref l 1)` などで
  取り出す。2 番目がリストでない組 `(cons vec num)` は翻訳できない(promise か関数なら
  ストリーム)。
- 値を返す関数に、値のない枝があってもよい: `(if (> x 0) x (display x))`。その枝では、型だけ
  合う値を返す(`return {};`)。Scheme でも決まっていない値なので、使わないこと。
- ループは `do` か名前付き `let`。ループの非再帰末尾は慣例として `#f`。
- 素の配列はフラット + 明示的な添字算術(`(+ (* i n) j)`)— または上の
  配列層(同じものに展開される)。
- 他に制約がないとき引数を浮動小数に強制するイディオムは `n` でなく
  `(* 1.0 n)` を掛けること。
- C++ の予約語と同じ名前(`new`、`case`、`int` など)は接尾辞 `_scm` を
  付けて出力する: `new` は `new_scm` になる。ヘッダが宣言する C ライブラリの
  関数名(`rand`、`time` など)と `omp.h` の名前空間(`omp`、`ompx`)も同じ扱いで、
  C++、`-M` のラッパ(`scm2cpp_omp_scm`)、Python のローダのどれでもこの名前になる。
  `--cuda` と `--cublas` では CUDA のヘッダの型(`half`、`dim3`、`int2` など)と同じ名前も同様。
  トップレベルの関数と変数は、ヘッダが大域に持つ名前(`gamma`、`index`、`close`、`std` など)すべてで
  `_scm` を付ける。関数の中の名前は、そのまま使える。Python のローダでは、`index` と `index_scm` のどちらでも呼べる。
  ローダでは、Python の予約語と同じ名前(`from`、`is` など)にも `_scm` を付ける。
  std や Boost にもある関数名(`insert`、`find`、`fill` など)はそのまま使い、数以外も渡す呼び出しは
  `::insert(..)` と書く。リストやベクタを渡すと、C++ は std や Boost のほうを呼ぶことがあるため。

## テスト

```console
$ raco link --user vendor/rkanren    # まだなら一度だけ
$ ./run-tests.sh                     # PASS=509 FAIL=0 と報告 (cuBLAS、cblas.h、numpy、OpenMP がなければ少なくなる)。失敗があれば非ゼロ終了
$ TIMEOUT=600 ./run-tests.sh -j 4 /tmp/result.txt # 制限時間を延ばし、4 件ずつ並べ、ログ先を指定
$ ./run-tests.sh --only derive-lasso # 名前が合う検査だけ
$ ./run-tests.sh --quick             # 単体検査と小さなプログラムだけ
$ racket tools/random-programs.rkt 1-100 # スイートとは別: 乱数で作ったプログラムを 1 本ずつ Racket と比べる
```

スイートの検査は、`CASES=` に並ぶプログラムと `probe/patterns-*.scm` の小さなプログラム、
同じプログラムを関係的な推論で訳し直した回、小さなプログラムを `-P omp` で訳し直した回、
カーネルの probe をそれぞれの行に書いた回(素、`--derive`、`--blas`、`--cublas`、`--cuda`、
`-P omp`)で訳したもの、Python から呼ぶ `-M` のラッパ、バインディング、そして単体テストです。
各プログラムは翻訳され、コンパイルされ、実行され、そして
**その出力が、同じプログラムを Racket で走らせた結果と比較されます**。
4 段階すべてが成功しなければなりません。最初の 3 つは処理系がまだ動くことを
示すだけで、翻訳が今も Scheme の意味を保っていることを示すのは比較です。

仕様は Scheme そのものなので、古びていく期待出力ファイルはありません。
`test-oracle.rkt` が両側を供給し、単体でも使えます。

```console
$ racket test-oracle.rkt run bench/sqrttest.scm        # Racket が印字するもの
$ racket test-oracle.rkt diff racket.out cpp.out       # 2 つの出力を比較
```

このオラクルはプログラムを `racket/base` で評価します。部分集合がそのほかに
持つもの、つまり `define-macro`、配列と fold の層(`for/sum` などは Racket 自身の
もの)、片腕の `(if c t)`、裸のサンクを受け取る `force`、サンクを取って
`scm2cpp.hpp` と同じように記憶化する `make-promise` を加えてあります。マクロは
Racket が展開します。数値は相対許容誤差
(`SCM2CPP_TOL`、既定 `1e-5`) で比較されます。C++ は有効数字 6 桁で印字し、
Racket はすべて印字するからです — `2.0` と `2`、`3.00009155413138` と
`3.00009` は一致とみなし、それ以外は厳密に一致しなければなりません。
大きなトークンに埋め込まれた数 (`beta_hat=0.000436075`) は数として比較され、
周囲の文字は文字通り照合されます。

同じスイートは GitHub Actions (`.github/workflows/tests.yml`) 上で、
上記のインストール手順を経て、push と pull request のたびに走ります。
手順が壊れれば、読者の最初の 10 分ではなくそちらで露見します。

`main` が何も印字しない事例は `FAIL(no output)` として失敗します。比較する
ものが無くなり、何とでも一致してしまう事例こそ、この段階が塞ぐべき穴だからです。

新しい事例を書くときに知っておく価値のある帰結が 2 つあります。Scheme の
整数は無限精度で C++ の `std::int64_t` はそうではないので、64 ビット(整数配列の要素は、`(int64-elements 名前 ..)` で名指ししない限り `int` のままなので 32 ビット)を溢れる算術は
両辺を食い違わせます — これは設計通りで、スイートは黙って通す代わりに
そう告げるようになりました (サンプル生成器が小さな乗数を使うのはこのためです)。
また、実行時間が長いベンチマークループに支配されるプログラムは、オラクルが
プログラム全体を実行するため、インタプリタ上では遅くなります。

### ユーザの C++ テンプレートの結合 (`--binding`)

結合ファイルは、ユーザ自身のヘッダが Scheme からどう見えるかを宣言します。
推論のための型構成子、コード生成器のための演算 1 つにつき 1 項目、各演算の
純 Scheme モデル、そしてテストです。これにより `(mat-ref m r j)` は
`m.at(r,j)` に翻訳され、`m` は `foo::Matrix< double >` と型付けされ、
ヘッダは include に加わります。Scheme プログラムが C++ に言及することは
ありません。結合の読み込みは何も実行しません — 宣言はデータであり、モデルが
走るのは検査の関門の中だけです。

```console
$ racket binding-check.rkt -I examples/custom-template \
    examples/custom-template/foo-binding.scm
```

これはすべての `binding-test` を 2 回走らせます。一度は Racket でモデルに
対して、もう一度は実際のヘッダに対して翻訳・コンパイル・実行し、出力を
比べます。モデルがヘッダについて主張することは、こうして両方を走らせる
ことで検査されます — 導出に課すのと同じ基準です。モデルが行優先だと
言うのにヘッダが列優先で格納していれば、印字された食い違いとして捕まります。
`examples/custom-template/` に完全な作業例があります。

### 翻訳された関数を Python から呼ぶ (`-M`)

`-M` は通常の 2 つに加えてさらに 2 つの成果物を出します。翻訳された非
テンプレート関数すべてに対する `extern "C"` ラッパ `NAME_capi.cpp` (スカラーは
そのまま通り、配列参照は要素ポインタになります) と、各 numpy 配列の dtype と
サイズを宣言された署名と照合してから渡す ctypes ローダ `NAME.py` です。
関数が書き換える配列はその場で書き換えられるので、ソルバが書いた係数は
呼び出し側の配列に入ります。

```console
$ racket scm2cpp-file.scm -t scm2c.typ -M kernel.scm
$ g++ -O2 -std=c++17 -shared -fPIC -I. -o libkernel.so kernel_capi.cpp
$ python3 -c 'import kernel; kernel.lasso(x, beta, resid, xnorm, 0.02, 20000, 360, 40)'
```

どの呼び出し側も広がりを確定しない引数は、ビュー(`scm2cpp::span<double>`、
読むだけなら `cspan`)として出て、ポインタで渡ります。関数がその長さを問う
かもしれないときは、すぐ後ろに長さ `std::int64_t X_len` が付きます。
`vector-length` を使うとき、全体をたどるとき(`vector-map`、
`vector-for-each`)、写す・比べる・埋めるとき、別の名前を付けるとき、
そのどれかをする関数に渡すときです。ローダは numpy 配列の要素数を渡します。
C から呼ぶなら、自分で渡してください。大きさを引数で受け取り、添字で読み書き
するだけのカーネルは、ポインタだけのままです。プログラムの中の呼び出し側が
決まった長さで作る引数(`(vector 1.0 2.0 3.0)`)は `std::array<double,N>` に
なり、ポインタだけで渡ります。ローダが受け取るのは、その長さの配列だけです。
したがって外から呼ばれるために書かれた、自分の `main` を持たないカーネルは、
注釈なしで公開できます — `examples/kernel-only/` を参照してください。署名が C ABI を
渡れない関数 (共用体、クロージャ、リスト) は、黙ってではなくコメントで
名指しした上で飛ばされます。作業例では、この方法で呼んだカーネルが
scikit-learn の Lasso と 5e-11 まで一致しました。

`-P omp` では、1 回の呼び出しに渡す配列はどれも別のものとみなします
(プログラム自身が、2 つの引数に同じ配列を渡して呼んでいる場合を除く)。
一方に書いて他方を読むループもスレッドで走るので、同じ numpy 配列や、
重なり合う 2 つの配列を渡さないでください。

## 推論を Typed Racket に対して検証する

Hindley-Milner のパスとコード生成器は 1 つの実装であり、そこにバグがあれば
独立した証人のないまま誤った C++ が出ます。`verify-tr.rkt` は推論された型を
Typed Racket の注釈に変え、プログラムを `typed/racket` モジュールとして
書き出し、2 つ目の無関係な型検査器に読ませます。

```console
$ racket verify-tr.rkt prog.scm
OK: Typed Racket agrees (Real level)
```

検査は意図的に数値の塔の Real の水準で走ります。Typed Racket は
`(* 2.5 i)` を `Flonum` ではなく `Real` と型付けし、それは正しいのです。
Racket の厳密なゼロは浮動小数点との乗算を生き延びるので、Flonum の水準は
本当にこのプログラムの Racket 意味論を記述していません。検証されるのは
構造です — 何が関数で何を取るか、何がベクタで何のベクタか、どこで値が
捨てられるか — であり、int か double かの判断は推論パスに残ります。C++ が
それを必要とするからです。束縛の対を適用と読み違える、引数リストの長さが
違う、ベクタのはずの場所にスカラーがある。Typed Racket はこれらをすべて
即座に拒否します。それはかつてすり抜けた前段バグの種類そのものです。

スイートの `CASES=` に並ぶ 37 本のうち 36 本が、どちらの推論(既定の Hindley-Milner、
または `SCM2CPP_RELATIONAL=1`。後者でも型は Hindley-Milner が実現します)でも検査を通ります。
通らない 1 本は遅延ストリームを使っており、ここでは基礎となる Typed Racket 表現を持たないため
対象外と宣言しています
(`--keep` で生成モジュールをソースの隣に残せます)。ハッシュ表は `Mutable-HashTable` として
書き出し(`hash-ref` の既定値は thunk に包んで渡します。Typed Racket が型付けする既定値は
thunk だけだからです)、`memo-call` / `memo-range` には補助定義があります(表の鍵は
文字列で、C++ が鍵の値のバイト列で引くのに対応します)。

## ランタイムヘッダ

`scm2cpp.hpp` は翻訳器なしで単体でも使えます。通常の C++ コンテナに対する
Lisp 演算子を与えるので、`car`、`cdr`、`cons`、`list-ref` が

    scm2cpp::list    std::vector    std::list    std::array    boost::fusion::list

に適用でき、`std::pair` はコンスセルとして扱われます。`append`、`length`、`reverse` は
`scm2cpp::list` と `boost::fusion::list` を受け取ります。`eq?`、`eqv?`、
`equal?`、`quote` と記号演算も提供されます。`eq?` は、数なら型によらず値で、
それ以外は場所で比べます。ベクタの場所は要素のある場所なので、見方(`span`)も
同じベクタです。リストの場所は先頭の要素のある場所です。

```cpp
template<typename A, typename B> bool one_thing(const A & x, const B & y){
  if constexpr (number_type<A>::value && number_type<B>::value) return x == y;
  else if constexpr (vector_type<A>::value && vector_type<B>::value)
    return static_cast<const void*>(x.data()) == static_cast<const void*>(y.data());
  else if constexpr (uniform_list_type<A>::value && uniform_list_type<B>::value)
    return static_cast<const void*>(x.begin().p) == static_cast<const void*>(y.begin().p);
  else return static_cast<const void*>(std::addressof(x)) == static_cast<const void*>(std::addressof(y));}
```

`scm2cpp::list<T>` は、書き換えられることのない節の連なりで、どの節も、自分を持つものの数を
数えています(`std::shared_ptr`)。このリストの `cons` と `cdr` は節を共有します。ベクタ、配列、
`std::list` に対する `cons` と `cdr` は、要素を新しいリストに写します。リストの写しはポインタと
長さだけなので、値で渡しても手間はほとんどなく、複数のスレッドに渡しても構いません。

数値プログラムにはさらに小さなヘッダが与えられます。生成された本文が数値
部分集合の内側に収まっているとき — クロージャなし、リストなし、プロミス
なし — 翻訳器は `SCM2CPP_MINIMAL` を定義し、ヘッダは std だけになり、
boost の include を 1 つも伴わずにコンパイルできます。これが nvcc に
通せる理由です。

作業例は `usage.cpp`、`list-test.cpp`、`equal-test.cpp` を参照してください。
