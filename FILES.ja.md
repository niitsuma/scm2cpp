# ファイル一覧: 各ファイルの役割と依存関係

これから木に手を入れる人のための地図。パイプラインそのものは
`CLAUDE.md`(Architecture)と `README.md` に書いてあり、このファイルは
目録です: チェックインされた全ソースファイルについて役割を 1〜2 行で、
Racket モジュール間の `require` グラフとともに示し、変更を置く場所と
影響範囲を手を入れる前に見られるようにします。パイプラインの順に、
段階ごとにまとめています。依存関係の列は、このファイルを最後に触った
コミット時点の `require` です(`grep -n require *.scm *.rkt` で再生成
できます)。英語版は `FILES.md`。

## 1. 翻訳器: 入口とパイプライン

```
scm2cpp-file.scm                          コマンドライン
  |-- scm-include.rkt                     (include "f.scm") の差し込み; read-source-forms
  `-- scm2cpp-match.scm                   scm2cpp-match-list: パイプラインと出力器
        |-- macro-expand.scm              プログラム自身と array-macros.scm のマクロの展開
        |-- rewrite-derive.scm            --derive: ループ -> 配列代数 -> Gram 形 -> contract
        |     |-- one-spelling.scm          ループ・呼び出し・名前を、下の規則が知っている書き方に
        |     |-- rewrite-invariant.scm     ループ不変な配列の積を一度だけ表に
        |     |-- rewrite-raise.scm         R1-R12、素朴なループを代数へ持ち上げる
        |     |-- rewrite-driver.scm        改善規則の不動点
        |     |     |-- rewrite-incremental.scm   有限差分 (導出の本体)
        |     |     |     `-- array-terms.scm           書き方によらない、配列の積の読み方
        |     |     |-- rewrite-normalize.scm     畳み込みを露出させるコスト中立の書き換え
        |     |     |-- rewrite-precompute.scm    ループ不変な畳み込みの持ち上げ; 畳み込みの畳み込み
        |     |     |-- rewrite-lagsum.scm        窓どうしの積和を答えるラグごとの累積和
        |     |     |-- rewrite-contract.scm      ユーザ一時配列の縮約
        |     |     |-- rewrite-cost.scm          規則の門が共有する多項式コストモデル
        |     |     `-- rewrite-raise.scm
        |     |-- rewrite-incremental.scm
        |     `-- rewrite-products.scm      導出が書いたループの入れ子 -> 配列どうしの積 (contract)
        |-- rewrite-blas.scm              --blas/--cublas: 縮約 -> gemm / gemv / syrk
        |-- rewrite-rangefold.scm         範囲畳み込み (for*/sum) -> 表の読み出し
        |-- rewrite-cxx.scm               C++ で意味が変わる書き方 -> 同じ意味の Scheme
        |     `-- scope.scm                 名前がどの束縛を指すか
        |-- rewrite-forms.scm             出力器がそのままでは扱えない形の書き換え
        |-- closure-boxes.scm             スコープが終わったあとも残るクロージャと、箱
        |     `-- held-vectors.scm          表・リスト・promise・配列の中のベクタ: どれに箱が要るか
        |-- counted-loops.scm             添字と、回ごとに変わる数を持つループ -> 添字だけの do
        |-- let-floating.scm              式の中の let・begin・ループ -> 文の前
        |-- write-analysis.scm            プログラムが何を書き換えるか、その書き込みが誰に見えるか
        |-- vector-flow.scm               どの名前が同じベクタかもしれないか(プログラム全体)
        |-- loop-dependence.scm           ループの各反復を任意の順で実行できるか
        |-- integral-image.scm            箱の畳み込み -> 表引き(-I)
        |-- shape-templates.scm           複製された関数を C++ のテンプレート 1 つにまとめる
        |-- custom-binding.scm            --binding と bindings/ のファイル
        |-- type-infer-match.scm          型推論の前段 (既定は HM)
        |     |-- type-infer-hm.scm         アルゴリズム W
        |     |-- type-infer-rel-bridge.scm SCM2CPP_RELATIONAL=1: relational 経路
        |     |     `-- type-infer-rel.scm    relational 推論器 (rkanren)
        |     `-- (下記ユーティリティ)
        |-- scm2cpp-function.scm          定義の関数名、変数のテンプレート仮引数名
        |-- schlep-name.scm / schlep-base.scm   名前の変換と宣言 (Schlep 由来)
        `-- alpha-conv.scm, type-symbols.scm, type-infer-util.scm, onlisp.scm,
            slib-plt.scm, list-util.scm, cl-util.scm, alist-util.scm
```

| ファイル | 役割 | requires |
|---|---|---|
| `scm2cpp-file.scm` | コマンドライン。旗(`-t`, `-M`, `-I`, `-P`, `--derive`, `--blas`, `--cublas`, `--binding`, `--llm-hints`, `-S`, `-N`, `--inference`)を解釈して環境変数(`SCM2CPP_*`)に変え、`scm2cpp-match-list` を 1 回呼び、`<base>.hpp` / `<base>.cpp` を書き、`-M` なら `<base>_capi.cpp` と `<base>.py` も書く。`-I` の名前は空白区切りでもコンマ区切りでもよい。ここでは書き換えをしない: 最適化はすべて `scm2cpp-match-list` の中で走り、環境変数で選ばれる。 | `scm2cpp-match.scm`, `alpha-conv`, `schlep-name`, `scm-include.rkt` |
| `scm2cpp-match.scm` | パイプラインと出力器、1 つの大きなスコープ。`scm2cpp-match-list` = derive-source-maybe -> lower-blas-maybe -> マクロ展開 -> `rewrite-named-let`(pre-pass)-> `counted-loops`(`counted-loops.scm`)-> `long-lived-closures`、`long-lived-vectors`(`closure-boxes.scm`)-> `assign-convert`(捕まえて代入する変数を箱に)-> lower-range-folds-maybe -> save-scm-maybe -> `empty-lists-by-name`(`rewrite-cxx.scm`)-> `scm2cpp-match-values`(推論、次にトップレベル形式ごとの C++ 化: `cdeffun`, `clambda`, `cloop`(ループになる名前付き let), `cstat`, `cexp`)。const 性のもとになる変更要約は `write-analysis.scm`、積分画像化(`-I`)は `integral-image.scm`、どのループを並列にしてよいかは `loop-dependence.scm` にある。並列バックエンド(`-P`、`--cuda`)、最小ランタイムの判定、`module+ test`(suite の `match-unit`)もここ。 | `alist-util`, `list-util`, `schlep-name`, `alpha-conv`, `type-infer-util`, `rewrite-derive`, `rewrite-blas`, `rewrite-products`, `rewrite-rangefold`, `rewrite-cxx`, `rewrite-forms`, `closure-boxes`, `counted-loops`, `one-spelling`, `let-floating`, `write-analysis`, `vector-flow`, `loop-dependence`, `held-vectors`, `shape-templates`, `scope`, `custom-binding`, `type-symbols`, `type-infer-hm`, `type-infer-match`, `scm2cpp-function`, `macro-expand`, `array-macros`, `array-terms`, `integral-image`, `sexp-walk`, `out-of-sight` |
| `scm-include.rkt` | `read-source-forms` / `read-source-string`: ソースプログラムの唯一の読み手。トップレベルの `(include "file.scm")` を、書かれたファイルからの相対で、プログラムごとに 1 度だけ差し込む。プログラムの全消費者(翻訳器、oracle、relational の門、提案器、テスト)がここを通る。 | -- |
| `macro-expand.scm` | `expand-macros` はマクロを展開したプログラムを返す。展開するのは、プログラム自身のもの(`define-macro`、`defmacro`、`define-syntax`、`define-syntax-rule`)と、層のもの(`array-macros.scm`。プログラムが同じ名前で定義したものがあれば、そちらが優先)。マクロは「使用の式 -> 式」の手続き。使用を展開するのは `scope.scm` で、名前がマクロでなく変数を指す場所を知っている。マクロが作った記号(`gensym` や雛形の名前)はそれだけの変数になり、関数ごとに `k1`、`k2`、.. と綴る。値に付けた名前のうち、その場に書いても同じものは取り除く(`without-idle-names`)。`case` と準クォートも一緒に `cond` と `list` に開くので、後の段はどちらも知らない。マクロが受け付けない使い方は翻訳を止める(`macro expansion failed`)。`expand-own-macros` はプログラム自身のものだけを開き、層のものは残す。導出と BLAS への置き換えが読む形。`with-arrays` が自分で読む名前(`read-by-with-arrays`。`row`、`scale` など)のマクロがあるときは開かず、その旨を表示する。`module+ test` あり。 | `scope.scm`, `array-macros.scm`, `rewrite-cxx.scm`(`effects-in`) |
| `array-macros.scm` | 配列と畳み込みの層。マクロの表(`layer-macros`)で、`range-for`, `range-fold`, `range-sum`, `for/sum`, `for/fold` などと `with-arrays`。最後のものが本体内の代数の全形式をループに置き換える(`walk` が形式ごとに 1 節。`element` は配列の式の要素、`place` はその置き場所): `array-ref`/`array-set!`/`array-inc!`/`array-dec!`/`array-mul!`/`array-div!`(セル単位と要素ごと; `*=` と `/=` はスカラでも)、`array-sum`/`array-reduce`/`array-dot`、`box` と `sub`(prefix 和と超直方体和)、`row`, `col`, `slice`, `scale`, `row-inc!`/`row-dec!`, `array-gather!`/`array-permute!`、そして配列全体の積 `contract` と `matmul`/`transpose`(Gram は上三角 + 鏡映に展開)。どのプログラムでも使える。Racket が自分で持っているもの以外は oracle も同じ展開を使うので、展開の値はここの単体テスト(`module+ test`)で、ループを使わない読み方と比べて確かめる。先頭コメントが仕様。 | -- |
| `scm2cpp-function.scm` | 2 つの補助: 定義が与える関数名と、変数の名前から作る C++ のテンプレート仮引数名(`var-name-to-template-type-name`)。 | -- |
| `schlep-name.scm` | 名前の変換(C++ の予約語や C ライブラリの関数と同じ名前には `_scm` を付ける。トップレベルの関数と変数は、ヘッダが大域に持つ名前 `c-global-names` でも付ける。std や Boost にもある名前は `library-function-names`)、宣言(`declare-names` が `-t` の型ファイルを読む)。Aubrey Jaffer の Schlep `scm2c` 由来。 | `schlep-base`, `slib-plt` |
| `schlep-base.scm` | Schlep の大域(入出力名、現在の手続き、出力行カウンタ、`report`)。 | -- |
| `scm2c.typ` | `-t` で渡す型宣言ファイル: 名前パターン -> C 型、Schlep の書式。 | -- |

### 型推論

| ファイル | 役割 | requires |
|---|---|---|
| `type-infer-match.scm` | 前段: α 変換、次に HM か relational 橋。結果を出力器が読む環境に変換(`var-env->type`, `type->ctype`)。 | `rel-util`, `type-infer-rel-bridge`, `alist-util`, `cl-util`, `list-util`, `onlisp`, `alpha-conv`, `type-symbols`, `type-infer-util`, `type-infer-hm`, `type-rel-util` |
| `type-infer-hm.scm` | Hindley-Milner(アルゴリズム W)、`derive-type-hm`: relational の `derive-type` と同じ契約、`--inference hm` 以降の既定。数の型は下限で、あとで実数だと分かれば、その値を受け取るものすべてに伝わる(`flow!`、`above`)。空リストは、同じ場所に来るリストと同じ型か、ストリームの終わり(`empty-list`)。 | `type-symbols`, `custom-binding` |
| `type-infer-rel-bridge.scm` | `SCM2CPP_RELATIONAL=1`: 読んだままのプログラム(自身のマクロだけ展開し、層のマクロは残す)に `type-infer-rel.scm` を走らせ(ソースファイルを読み直す、だから `SCM2CPP_SOURCE_FILE`)、答えを出力器の語彙に変換。 | `type-infer-rel`, `type-symbols`, `scm-include.rkt`, `macro-expand` |
| `type-infer-rel.scm` | relational 型推論器: rkanren 上の `conde` 節の山、前向き(項から型)にも後ろ向き(型から項)にも走る。数値塔は 1 つの `number` 型(先頭コメント参照)。 | rkanren (vendor) |
| `type-infer-util.scm` | 両推論器が共有する環境機構: 未知型変数、環境更新、単一化の補助。 | `alist-util`, `list-util`, `alpha-conv`, `type-symbols`, `schlep-name`, `rel-util`, `onlisp`, `cl-util` |
| `type-rel-util.scm` | 数値型順序上の relational 補助(`number-typeo`)。 | `type-symbols` |
| `type-symbols.scm` | 型の語彙: 型記号、数値順序、C 型名(`ctype-alist`)。 | -- |
| `alpha-conv.scm` | プログラムの α 変換、トップレベルの文を `main` に集める処理(`extract-main`)、基本演算子の署名(`op-num-num->num` など)、翻訳器が意味を与える名前の一覧(`translated-primitives`。ほかの組み込みも合わせた `scheme-primitive?` は、ラムダの自由変数にしない名前)。 | `schlep-name`, `list-util`, `cl-util` |
| `custom-binding.scm` | C++ テンプレートのユーザ binding(`--binding`、および `--derive`、`--blas`、`--cublas`、`--cuda` の `bindings/`): 推論用の型構成子、出力器用の演算表、演算ごとの Scheme モデル、テストプログラム。宣言はデータで、いくつかのファイルに共通のものは 1 つのファイルに書いて include する。 | `type-symbols` |

### 導出(`--derive`)と積(`--blas` / `--cublas`)

| ファイル | 役割 | requires |
|---|---|---|
| `rewrite-derive.scm` | `derive-program` は、プログラムの関数をまず `one-spelling.scm` の 1 通りの書き方で、掃引が差分化されなければ次に関数呼び出しも開いて(ログに `calls`)導出にかける。規則の使い道がない関数は、書かれたままの形で先へ進む。`derive-forms` も同じで、`with-arrays` 宣言を持つ関数ごとに、変数に文面から見えないことが起きないのを確かめ(`text-tells-all?`)、宣言をその配列が束縛される場所へ移し(`declared-where-bound`)、ループを持ち上げ、作業領域を見つけ、driver を走らせ、積を配列どうしの積として書かせ(`rewrite-products.scm`)、導出後の本体を元の本体と `(if (< p n) ..)` で分岐させる。何周するかが分かるときは `(< p (* 2 iters))` も条件に入れる(`rounds-tests`)。これを `with-arrays` ごとに、それがどこにあっても行う(`derived-in`): 条件の枝の中でも、ループの中なら(1 回は回るという条件 `promised` を付けて)ループごと。速くなる条件が違う掃引が並んでいれば、そこで分ける(`derive-region`); 掃引のない本体(表、Gram)は driver の他の規則を走らせ、元の本体と 2 つのコスト多項式で比べる。決まらなければ実行時に `(if (< 導出側のコスト 元のコスト) ..)` で選ぶ(`cost-tests`、ログでは `cost-guard`); どちらの前にも、表の大きさが負にならないこと(`size-tests`)と、ループの前で計算する式が元のループでも計算されること(`rewrite-incremental.scm` の `tests-for-early`)の条件が付く; 発火した規則をログ。プログラムがガードのどちら側を通るかは、試験が `side-marks` で調べる。 | `rewrite-driver`, `rewrite-raise`, `rewrite-incremental`, `rewrite-invariant`, `rewrite-cost`, `rewrite-blas`, `sexp-walk`, `rewrite-lagsum`, `out-of-sight`, `array-macros`, `rewrite-products`, `one-spelling` |
| `rewrite-products.scm` | `fold-matmul` は、Gram・メモ構築・復元のループ入れ子を `(contract ...)` 形に畳む(規則 1 つ、任意階数、どちらの view でも)。和の全項に共通の数は和の外に出し、和に項があるときしか計算してはならない数なら、その条件を付ける。配列ではなく、配列から作った被演算子(平均を引いた行など)は、材料を変えない最も外側の文の前で 1 枚の表に書く(`operand-table`, `still-good?`、ログに `operand`)。`distribute-fills` は、積で埋めた作業領域の上の縮約を、作業領域の要らない 2 つの縮約に分ける。`module+ test` があり、スイートの `match-unit` で走る。 | `rewrite-incremental`, `rewrite-driver`, `rewrite-blas`, `array-terms`, `out-of-sight`, `sexp-walk` |
| `out-of-sight.scm` | 変数に触れるのは誰か。関数の文面から分かるもの(`names-written`, `mentions`, `names-apart?`)と、文面に現れないもの: ベクタの別の名前、クロージャ、その変数を大域変数として知る関数を通した変更と読み書き(`changed-out-of-sight?`, `used-out-of-sight?`)。導出の規則は名前で判断するので、値を取っておく前、書き込みを省く前にここで問う。答えは `vector-flow.scm` のもので、導出をしない場合に通るはずのプログラムについてのもの(`scm2cpp-match.scm` の `follow-as-is!`)。`module+ test` があり、スイートの `match-unit` で走る。 | `rewrite-cxx`, `write-analysis`, `vector-flow`, `custom-binding`, `sexp-walk` |
| `rewrite-invariant.scm` | `hoist-invariant-products`: ループの中で、被演算子がループの書かない配列か、その任意階数の集め直し(`a[v..] = x[u..]`、x の各軸はループ変数かその 1 つの式)である積(`matmul` か `contract`)を、全体の軸の上の表(ループの最初の使用時にフラグの下で一度だけ作る)の参照に置き換える。他で読まれない集め直しは消す(ログに `invariant`)。`memo-invariant-calls`: 不変な配列か詰めた配列を引数とする、ループを持つ純粋な呼び出しを、変わるものを鍵とする `(memo-call M (f ..) KEY ..)` にする(`memo`)。差分化の前に `derive-forms` が走らせる。 | `sexp-walk`, `out-of-sight` |
| `one-spelling.scm` | `in-one-spelling` は、書いた人の好みによらず、プログラムを導出の規則が読む 1 通りの書き方にそろえる。`with-arrays` を持つ関数ごとに: `for/fold` と名前付き `let` は、添字だけの `do` と `set!` の和にする(`counted-loops.scm`)。数えるループは、始まりの数・向き(順序が結果に関係しないとき)・終わりの比較によらず、0 から `(= i N)` までにする。求められれば、宣言した配列を渡す関数の呼び出しを開く。ベクトルの要素は `vector-ref` で読む。配列の別の名前、行の先頭に付けた名前、1 回ごとに進める位置は、それが指すものに戻す。添字の名前は、範囲ごとに 1 つにし、数とは言い切れない変数の名前は、ほかと分ける。書き直すと意味が変わるもの(代入される変数、読む前に書き換えられる要素、ループの終わりの式の中の呼び出し)は、そのままにする。 | `macro-expand`, `array-macros`, `rewrite-forms`, `counted-loops`, `scope`, `rewrite-cxx`, `sexp-walk`, `rewrite-raise`, `rewrite-incremental`, `out-of-sight` |
| `rewrite-raise.scm` | ループ持ち上げ R1-R12: マクロ展開の逆で、展開がそこに立つ形と正確に一致する所だけ(`do` -> `range-for`、宣言幅が合う平板添字 -> `array-ref`、累積 -> `array-sum`、自己更新 -> `array-dec!`/`row-dec!`(1 回の演算で済まなければ、`r` 自身を含む `(array-set! r ..)`)、R8: 窓の `for/sum` -> その slice の `array-sum`、R10: 代入がいくつもあるループ -> 代入ごとのループ、R11: 計算した行番号に付ける名前、R12: 要素(行の平均など)に付けた名前を、ループを表す形の中ではその要素に戻す)。 | `rewrite-incremental`, `rewrite-normalize`, `sexp-walk`, `out-of-sight`, `array-terms` |
| `rewrite-driver.scm` | `derive-fixpoint/log`: 改善規則を文列に対し発火しなくなるまで交互適用(`try-differencing`: ループを、必要ならその中のループを、同じ行列に沿って続く掃引とまとめて差分化する。`try-lower`: 窓どうしの積和の充填を `rewrite-lagsum.scm` の表から埋め、和の桁が失われたかもしれないときは、そのあとで書かれたとおりに埋め直す(`made-again`)); 生存解析後のスクラッチ復元; `lower-replacement`。 | `rewrite-incremental`, `rewrite-precompute`, `rewrite-normalize`, `rewrite-lagsum`, `rewrite-contract`, `rewrite-cost`, `rewrite-raise`, `sexp-walk`, `out-of-sight` |
| `sexp-walk.scm` | 書き換えのパスが共有する S 式の小さな走査(`walk-collect`、`subst`、`tree-map`)と添字の算術(`plus`、`minus`、`unit-offset`)。どれも構文を知らない。 | -- |
| `rewrite-incremental.scm` | 配列代数上の有限差分: スクラッチベクタの各読みの周りに式を育て、更新を持ち上げた Gram 行列上のメモに差分化(`incrementalize`, `degree`, `pure?`)。メモは式の形(`family`)ごとに 1 つ、その行列は、式の形と、作業領域の更新の向き(`design`: 行列の行か列(重みを掛けたものや平均を引いたものも)、1 本のベクトル、全要素に同じ数)の組ごとに 1 つ。総和の下では、`y - f` のように作業領域と一緒に動かない項があっても一次として扱う(`linear-part`, `rest-part`)。作業領域を定数倍するときは表も定数倍し(`scaling-of`)、表の丸め誤差が大きくなりうるところまで来たら、作業領域から表を作り直す(`growth-limit`)。定数倍といくつかの向きの更新をまとめた文は、先に 1 つずつに分ける(`one-at-a-time`)。値ごとに表の要素を作ってよいループ変数(`coordinates`)と、式をループの前で計算してよい条件(`tests-for-early`)もここ。 | `sexp-walk`, `out-of-sight`, `array-terms` |
| `array-terms.scm` | ループを表す形が、どの配列(またはその何行目)をどう変えるか(`change-in`)。配列代数の積を、書いた順序や括弧の付け方によらずに読む。式が何と何の積で、何で割ってあるか(`factors`, `quotient-of`)、2 つの式の値が同じか(`same-value?`)、更新を「1 つの数 × ベクトル」、またはその和に分ける(`amount-and-direction`, `multiples`)、式が 1 つの数か、要素はいくつか(`one-number?`, `extent-of`)。`module+ test` があり、スイートの `match-unit` で走る。 | -- |
| `rewrite-normalize.scm` | 他の規則のために畳み込みを露出させるコスト中立の書き換え(純粋な fill のインライン化、`elem->vexpr`)。 | `rewrite-incremental`, `sexp-walk`, `out-of-sight` |
| `rewrite-precompute.scm` | 汎用の 3 規則: ループ不変な純粋畳み込みを表に持ち上げる; ほかの表の一部である表や、同じ表は、その表から読む; もう表にある畳み込みは、その表から読む(`read-entries`: 2 乗和を対角から)。 | `rewrite-incremental`, `sexp-walk`, `out-of-sight`, `array-terms` |
| `rewrite-lagsum.scm` | 系列の 2 つの窓の積和、または窓の和を並べた 2 列の積和を、ラグごとの表から答える(`lag-lower`)。窓の中の場所で 0 から始め直す累積和なので、和にはその窓の要素しか入らない。和の材料になった数の大きさも返す。隣との差のように、系列に沿って形を変えずに動くものは、先に 1 本のベクタにする(`with-vectors`)。空かもしれない窓や軸の長さには条件を付ける(`never-negative?`)。 | `sexp-walk`, `rewrite-incremental`, `out-of-sight` |
| `rewrite-contract.scm` | 1 つの構文規律のもとで生成・消費されるユーザ一時配列の縮約。どの行も、読む前に全体が作られること、ループの中身がほかに順序によらないことを確かめる。 | `rewrite-incremental`, `sexp-walk`, `out-of-sight` |
| `rewrite-cost.scm` | 規則の門が比較する多項式コストモデル(`--cost speed` / `memory`)。自分の添字に比例するループ本体はその添字で和を取る(`sum-over`)。どんな大きさでも手間が増え、その差も開いていくかどうか(`outgrows?`)。片方がループの前で余分にする仕事を、もう片方の何周分で取り戻せるか(`outlays`)。 | `sexp-walk`, `array-terms` |
| `rewrite-blas.scm` | `lower-blas-forms`: 各 `contract` 形(`matmul` もそれに脱糖)を、和を取る添字の位置から転置フラグを読んで `blas-gemm!` / `blas-gemv!` / `blas-syrk!` / `blas-gemm-batched!`(両オペランド先頭の共通添字)/ `blas-gemm-weighted!`(2 つの行列のほかに、和を取る添字の上の重みのベクトルがある積)1 呼び出しに。ライブラリなしの `--derive` でも同じで、演算は `scm2cpp-loops.hpp` の関数。そのときは、ループ入れ子がその関数と同じ順に掛けて足す積だけを置き換える; 書き込み先自身を読む積と、書き込み先に掛ける(割る)積は、先に一時配列に作る; cublas では行列オペランドを、scope の中で変わらなければ scope ごとに、そうでなければ呼び出しごとにアップロード。`lower-library-calls`: `examples/kernel-only/` の Scheme 関数のうち、読み込んだ束縛に演算があるものの呼び出しをその演算に(`sym-eigen` を `lapack-syevd!`、LAPACK の dsyevd に)。定義は oracle と束縛のない翻訳のために残る。同じ名前でも仮引数の名前が違う、プログラム自身の関数はそのまま。`module+ test` があり、スイートの `match-unit` で走る。 | `out-of-sight`, `macro-expand` |
| `rewrite-rangefold.scm` | `lower-range-folds`: 展開後のプログラムで、範囲畳み込みのどの書き方(手書きのループ、行を let で取るか直接読むか、ループの順、for/sum や do の入れ子で書いた和の和、マクロの展開形)もまず 1 つの和の形 `(%range-fold ADD Z V axes ORIG)` にまとめ、書き換えなかったものは `ORIG` に戻す。そのうえで(既定で有効、`--plain` で無効、`-I 名前` で絞る)、範囲畳み込み — ベクタ(任意の深さのベクタのベクタ)を軸ごとの半開区間で + または成分ごとの加算(逆元は `名前-inverse` として書き出す)で畳み込む形(添字はカウンタに定数を足すか定数から引く形)、`for*/sum` や `for/sum+` の展開形 — が、その場でもカーネル関数の本体としても、周りのループが変えない配列(`may-change?`)についてあれば、そのループの手前で作る原点からの畳み込みの表を、軸ごとに順に差を取って読む形にする。表の外の箱は書かれたとおりのループで計算する。NaN やけた違いに大きい数の後ろで、表に和の桁が残っていない箱も同じ(`digits-code`。`-I` に挙げた配列では調べない)。対象にするのは、畳み込みと表のあいだのループが回数を数えられ、箱の大きさが分かり(ループの中で変わるなら、ループの真ん中での大きさ)、箱が行列の行のように並ぶだけではない場合。表は、足し算が配列の要素 1 つ・軸 1 本あたり 6 回以上になるとループの手前で分かったときだけ作り、そうでなければ要素を 1 つも持たせない。+ の整数の表は int64。 | `sexp-walk`, `write-analysis`, `vector-flow`, `scope`, `rewrite-cost` |
| `rewrite-cxx.scm` | `same-in-cxx`: 展開後のプログラムに最初にかける書き換え。C++ では意味が変わる形を、どちらでも同じ意味の Scheme に直す(トップレベルで 2 度定義した名前は断る `defined-once`、その場で作ったベクタや、選んだベクタの写し `copies-where-made`、組み込みと同じ名前の自前の関数 `own-functions-apart`、正確な分数 `fractions-to-doubles`、3 つ以上を並べた比較 `comparisons-by-twos`、大域ベクタの別名 `one-name-per-global`、トップレベルの文より後の定義と、プログラム自身が呼ぶ `main` `top-level-in-order`、32 ビットを超える定数計算、`cons` や `cadr` で書いたリスト `list-elements`、空リストに付けた大域の名前 `empty-list-by-itself`、式の途中で作る表 `tables-by-name`、その場で呼ぶラムダを `let` にする `lambdas-on-the-spot`、何も変えない `set!` `idle-sets-out`、別の長さを代入される定数長のベクタ `dynamic-when-resized`、数で作って後から行を入れるベクタ `rows-from-the-start`、引数や大域ベクタをそのまま返す関数 `returned-parameters`(いくつかのうちの 1 つを返すものは `held-vectors.scm` に任せる)、名前の付いたベクタを既定値にした `hash-ref` を選択に直す `entries-or-vectors`、代入されるベクタの仮引数に変数を与える `assigned-parameters`、`define` や式の途中でベクタに付けた 2 つ目の名前を `let` に直す `names-by-let`(ループや枝の中の `let` が選ぶベクタは、番号にして選ぶ `by-number`)、選んだ行列の行(`names-by-let` が行列に名前を付け、名前の要らない所は `rows-of-choices`)、名前がまだ前のものを指しているあいだや、`map`・`for-each`・ループがたどっているあいだに、呼び出した関数がベクタ・行・リストを差し替える場合に、写しか、箱にする印 `(scm2cpp-kept V)` を付ける `keep-replaced-vectors`、条件だけの `cond` 節(`cond-results`)、値として使う `(or A B)`、引数の評価順(`order-arguments`。式の評価が何を代入し、書き、印字するかは `effects-in`)、C++ で同じ綴りになる名前、ラムダの中で大域変数と同じ綴りの局所変数、使う関数より後ろの大域変数)。`note-big-elements`(64 ビット要素)と、いちばん最後にかける `empty-lists-by-name`(`'()` の 1 つ 1 つに名前を付け、推論がその名前で型を決める)もここ。`module+ test` があり、スイートの `match-unit` で走る。 | `scope`, `schlep-name`, `custom-binding`, `alpha-conv` |
| `rewrite-forms.scm` | `same-in-cxx` のあと、推論の前にかける書き換え: `operator-values`(値として渡す `+`、`max`、`car` など)、`take-int64-elements` / `note-big-elements!`(要素が 64 ビットの名前)、`one-function-per-vector-shape`(要素の型が違うベクタで呼ばれる関数を型ごとに複製する。形は `type-infer-hm.scm` の `derive-call-shapes` が返す)、`rewrite-named-let`(回の最後の 1 か所でだけ自分を呼ぶ名前付き let を `do` に)、`index-repointed-rows`(同じ配列の行から行へ付け替える名前、捕まえられる行の名前を添字に。その間に配列の行が入れ替わりうるときはしない)、`assign-convert`(捕まえて代入する変数を箱に。ループの変数なら、回ごとに新しい箱)。出力器と共有する形の読み手(`sexp-free-var`, `bound-names`, `assigned-names`)もここ。 | `alpha-conv`, `rewrite-cxx`, `write-analysis`, `type-infer-hm`, `scope`, `schlep-name` |
| `closure-boxes.scm` | 作られたスコープが終わったあとも残るクロージャ。返されるもの、外の変数・ベクタ・表に入るもの、そういうクロージャが持つもの、promise。`long-lived` が、残るクロージャとそれが読むものを、プログラムの関数全体についての不動点で求める。推論の前の処理が 2 つ: `long-lived-closures`(ベクタを、あとで読むクロージャを作る関数に渡す呼び出しは、関数の本体で置き換える。残る局所関数は lambda にする。自分を呼ぶクロージャを作るものと、互いに呼び合うものは、読むものを引数で受け取るトップレベルの関数にする(その名前は `lifted-functions` で、`-M` が使う)。後ろの関数を呼ぶものは、その後ろに移す)と `long-lived-vectors`(ベクタ・リスト・ハッシュ表を、名前のとなりの `scm2cpp::box` に入れ、クロージャの複製はどれも箱を持つ)。後者は `held-vectors.scm` が求める箱も書き、区別の付く写しには警告を出し、書き込みが失われるなら翻訳を止める。`module+ test` あり(suite の `match-unit` で走る)。 | `held-vectors`, `rewrite-cxx`, `rewrite-forms`, `schlep-name`, `alpha-conv`, `scope` |
| `held-vectors.scm` | 名前以外のもの(ハッシュ表、リスト、promise、クロージャの値、ベクタの配列、`set!` で別のベクタになる変数)が持つベクタ。C++ の入れ物は写しを持つので、そういうベクタに書き込みがあれば、入れ物にも、入れる名前と取り出す名前にも箱が要る。`held-vectors` は、どの式が同じベクタを表しうるか(呼び出し、変数、入れ物をまたいだ併合)、どれに書き込みがあるか、どの写しが元と区別できるかを求める。ベクタの配列、ループの変数、引数の 1 つを返す関数は、区別できる場合だけ入れ物に数え、残らなくなるまで問い直す。元のベクタをどの名前でももう使わないなら、写しはベクタそのものと同じ(`done-with?`)。答えは束縛と式ごと(`held-variable?`, `held-gives?`, `held-fetch?`, `held-call?`, `held-put?`, `held-replaced?`, `held-copied?`)と、どうにもならない写しの記録。`module+ test` あり(suite の `match-unit` で走る)。 | `rewrite-cxx`, `rewrite-forms`, `custom-binding`, `scope` |
| `shape-templates.scm` | `merge-shape-copies`: 出来上がったヘッダと本体の文面で、`one-function-per-vector-shape` が作った複製を、ベクタの実引数についてのテンプレート 1 つにまとめる(`template<typename V1, typename T1 = scm2cpp::wider_t<std::int64_t,scm2cpp::elem_t<V1>>>`)。条件は、複製どうしの違いが型だけで、その型がどれもベクタから決まること(`scm2cpp.hpp` の `elem_t`、`wider_t`、`held_t`)。まとめた関数の呼び出しは `::name` と書き、実引数依存の名前探索で `std::` の関数が選ばれないようにする。数として書かれた長さは `scm2cpp::len_of<V1>()` にする。仮引数は、複製ではビュー、テンプレートでは渡された入れ物そのものなので、`scm2cpp::copied` に渡す所と `?:` の枝ではビューにして書く(`views-written-out`)。合わない組は複製のまま。`-M` では C の入口が複製ごとに残り、テンプレートを呼ぶ(`scm2cpp-file.scm`、`shape-merged-copies`)。`--cuda` ではカーネルを起動する関数が複製のまま残る。`-P gpu`・`acc`・`thrust` ではまとめない | -- |
| `scope.scm` | `resolve-scopes` はプログラムの局所の束縛ごとに専用のシンボル(綴りは元のまま)を割り当てる。`unresolve-scopes` までのあいだ、名前で引く表は変数ごとの表になる。束縛の記録は `scope-binding`(種類、属する関数、仮引数の位置)。`unresolve-scopes` は元の名前に戻し、どの名前も同じ束縛を指したままかを確かめ、邪魔になった束縛は綴りを変える。マクロの使用を展開する手続きを渡すと、`resolve-scopes` が途中で展開もする(`macro-expand.scm`)。`module+ test` あり。 | -- |
| `counted-loops.scm` | `counted-loops` は、終わりが 1 か所で、添字と、回ごとに変わる数(または真偽値)だけを変数に持つ名前付き `let` や、変数が複数の `do` を、添字だけの `do` に書き直す。ほかの変数は本体の `set!` で変える: `(let ((s 0.0)) (do ((i 0 (+ i 1))) ((= i n)) .. (set! s ..)) s)`。`loop-dependence.scm`、カーネル、`rewrite-rangefold.scm` が読めるのはこの形で、C++ では `for` になる。代入に一時変数が要るとき、変数にベクタ・リスト・箱があるとき、クロージャが変数を持つとき、終わりの式が添字を使うときは、元のままにする。内側のループの和が外側の和の続きなら、同じ変数を使う。出力器が自分で書くループについての問い(数える変数はどれか `counter`、名前付き `let` の頭 `loop-head`)もここ。`module+ test` あり(suite の `match-unit` で走る)。 | `rewrite-cxx`, `rewrite-forms`, `scope` |
| `let-floating.scm` | `floated` は、文の中の値の前に要るもの(`let` の変数、`begin` の文、`do`、ループになる名前付き `let`)を 1 つずつ、その文の前に出す。出すのは、必ず評価される場所(引数、条件、`and` の最初の項)にあるものだけ。C++ では宣言やループは文の位置にしか書けないため。どの演算子が引数を評価するか、何を残すかは出力器が渡し、前に出た変数に文の中のほかの名前と重ならない名前を付けるのも出力器(`scm2cpp-match.scm` の `unnested`、`named-apart`)。`module+ test` あり。 | -- |
| `write-analysis.scm` | プログラムが何を書き換えるかを、C++ を出す前に文面から求める: 変更要約(`mutation-summary`: 関数ごとの、書き込むかもしれない仮引数。呼び出しをたどる不動点。`stmt-writes?`, `expr-mutated-params`)、`let` で束縛した名前が配列の行そのものである対応(`row-alias-root`, `row-alias?`)、ベクタの 2 つ目の名前(`let`、条件、ループの変数: `second-names`, `alias-roots`)、仮引数の生存(書き込みが呼び出し側から見えるか。別の名前、クロージャ、渡した行を通して見えるものも含む: `function-output-params`, `function-scratch-params`)、関数が長さを問うかもしれないベクタ(`lengths-asked`。`-M` の C の入口のため)。`compute-param-liveness!` が 1 つのプログラムについて全部の表を作る。名前が型から見て何か(`kind-by-type`: ベクタ、数、箱)は出力器が渡す(`types-by!`)。出力器は、`alpha-conv.scm` が束縛ごとに別の名前を付けたあとのプログラムについて表を作る。2 つ目の名前の表は関数でも引く(関数の外にあるものは `main` のもの)。`module+ test` あり(suite の `match-unit` で走る)。 | `rewrite-cxx`, `custom-binding`, `alpha-conv` |
| `vector-flow.scm` | どの名前とどの名前が同じベクタかもしれないか。依存判定が使う。u と v が同じベクタなら `(vector-set! v i (vector-ref u (- i 1)))` はスレッドで回せない。同じになる道は、代入、呼び出し、ループの変数、同じ表から取り出した場合などで、どの関数の中で起きてもよい。`follow-vectors!` が(`compute-param-liveness!` のあとに)プログラム全体でベクタの行き先をたどり、`one-vector` が関数の中の 1 つの名前について答える。同時にベクタを受け取る仮引数どうしは、1 回の呼び出しで同じものを渡されうるときだけ同じと数える。ループが呼ぶ関数のうち、ループの文面に見えないことをするものもここで求める: 読み書きする大域変数(`fn-globals-read`, `fn-globals-written`)と、promise の force や中身の分からない関数値の呼び出し、出力だけか(`fn-acts-unseen`)。`may-change?` は、ある式がベクタを(別の名前を通しても、呼び出した先でも)書き換えるか、名前に別のベクタを入れることがあるかを答える。1 度作ってあとで読む和の表が使う。`may-use?` は、読むことがあるかも含めて答える。`module+ test` あり(suite の `match-unit` で走る)。 | `rewrite-cxx`, `write-analysis`, `alpha-conv`, `custom-binding` |
| `loop-dependence.scm` | `-P omp`・`gpu`・`acc` と `--cuda` が使う依存判定。`loop-independent?` は `do` ループの各反復を任意の順で実行できるか(ループが自分の始まりと終わりを動かさず、書く要素がその反復だけのものと証明でき、書いたものを別の場所で読まず、出力も、ループに見えない書き込みをしうる呼び出しもない)を答え、必要な縮約 `(X . +)`・`(X . *)` を返す。分からないものは依存と数える。ループの文面と、`write-analysis.scm`・`vector-flow.scm` の表を見る。型を見るのは、行を数と取り違えうる所だけ。`loop-trip-count` と `inner-work` はループの大きさを各方式に渡し、`needs-a-round?` は、その回数の式を、1 度も回らないループの手前で計算してよいかを答える。`module+ test` あり(suite の `match-unit` で走る)。 | `rewrite-cxx`, `custom-binding`, `write-analysis`, `vector-flow` |
| `integral-image.scm` | 積分画像への書き換え(`-I`)。原点からの箱の畳み込みで配列を埋める入れ子ループを、表の構築 1 回と要素ごとの 1 回の参照にする(`integ-boxsum-nest`)。同じ列の中で同じ配列を読む入れ子は、最初から最後までに配列が変わらなければ表を共有する(`with-integ-share-plan`)。変数と式の C++ への書き方、変数の元の名前(`-I` に渡した名前と比べる)、文が配列を変えることがあるか(`may-change?`)は、出力器から受け取る。 | -- |
| `bindings/cblas-binding.scm` | 上の演算を `<cblas.h>` 向けに Scheme モデル付きで宣言; C++ は `scm2cpp-blas.hpp`。 | `product-models`, `product-tests` |
| `bindings/cublas-binding.scm` | 同じ演算、行列オペランドをデバイス上に(`dmat-upload`); C++ は `scm2cpp-cublas.hpp`。 | `product-models` |
| `bindings/cuda-binding.scm` | `--cuda` 用の同じ演算。デバイスに置いた配列の上で動く; C++ は `scm2cpp-cuda.hpp`。 | `product-models`, `product-tests` |
| `bindings/loops-binding.scm` | ライブラリなしの `--derive` 用の同じ演算。数の配列なら型を問わない。重み付きの Gram 行列は別の演算; C++ は `scm2cpp-loops.hpp`。 | `product-models`, `product-tests` |
| `bindings/product-models.scm` | 積の Scheme モデル。上の 4 つのファイルがどれも include する。 | -- |
| `bindings/product-tests.scm` | ホスト側で動く積のテストプログラム。行列がデバイス上にある `cublas-binding.scm` を除く 3 つが include する。 | -- |
| `scratch-internalize.scm` | 生存解析の消費者: スクラッチ引数(書くが後で誰も読まない)を署名から外し関数内で確保。`test-internalize.rkt` が検査; 既定経路上にはない。 | `write-analysis.scm`, `sexp-walk.scm` |
| `block-equiv.scm` | 書き込みのない 2 つのブロックは同じ値を計算するか。`repeat-scan.rkt` が使う。 | `custom-binding.scm` |

### ユーティリティ(翻訳ロジックなし)

| ファイル | 役割 | requires |
|---|---|---|
| `list-util.scm` | 木とリストの補助(`map-tree`, `copy-tree`)と、スタック: 箱に入れたもの(`stack-push!`, `stack-top`)と変数に置くもの(`lstack-push!`)。 | -- |
| `alist-util.scm` | 連想リストの更新(`alist-cons-update` など)。 | -- |
| `cl-util.scm` | Common Lisp の `sublis`(`cl:sublis`)。 | -- |
| `rel-util.scm` | rkanren 上の relational リスト補助(`listo`, `memo`, `foldlo` など)。 | `alist-util`, `list-util` |
| `onlisp.scm` | `atom?`。Paul Graham の On Lisp による。 | -- |
| `slib-plt.scm` | SLIB のファイル名パターン(`filename:match??`)と `substring?` の Racket 版(Aubrey Jaffer)。 | -- |

## 2. ランタイムヘッダ(生成コードが include するもの)

| ファイル | 役割 |
|---|---|
| `scm2cpp.hpp` | 唯一のランタイムヘッダ: ストリーム(`stream_cell<T>`)、メモ化 promise(`promise<F,T>`, `make_promise`, `force`。promise の複製は状態を共有する)、`list<T>`(要素の型が 1 つのリスト。写しは節を共有する)、`integral_image<T,N>`、`make_array`、ビューの `span` / `cspan`(ほかが持つベクタ)と `ref`(別の配列を指し直せる名前)。`SCM2CPP_MINIMAL`(数値カーネル)では std だけになり nvcc が通す。 |
| `scm2cpp-blas.hpp` | binding の 5 演算の cblas 版: `blas_gemm`(フラグ・alpha・beta 付き dgemm)、`blas_gemv`、`blas_syrk`(dsyrk + 鏡映)、`blas_gemm_batched`(連続スラブ上の dgemm のループ)、`blas_gemm_weighted`(第 1 オペランドの写しに重みを掛ける。重み付きの Gram は、重みの平方根を掛けて dsyrk)。 |
| `scm2cpp-cublas.hpp` | 同じ演算の cuBLAS 版、1 度アップロードした `device_matrix` 上で。 |
| `scm2cpp-loops.hpp` | ライブラリなしの同じ演算、`--derive` 用。いちばん近いキャッシュに収まる写しの上で、ベクトル 6 本分の和を同時に進める。1 つの和は元のループと同じ順に足すので、末尾の桁まで同じ数になる。OpenMP ではスレッドで分ける。 |
| `scm2cpp-cuda.hpp` | `--cuda` の実行時部分: デバイス上の写しの登録簿(`dev`、`need_host`、`wrote_dev`、`wrote_host`、`fresh`、`end_call`。式の途中のデバイス呼び出しには `then` と `argument`)、カーネルの和(`sum_slots`、`sum_block`、`sum_of`)、`min_trip`、デバイス上の配列に対する積、`SCM2CPP_CUDA_DEBUG`。 |
| `usage.cpp`, `list-test.cpp`, `equal-test.cpp` | ランタイムヘッダの手書き例。 |
| `ideal/stream-ideal-new.cpp` | 遅延ストリームの生成コードのあるべき形、手書き。 |

## 3. テスト

`run-tests.sh` が suite(`./run-tests.sh`、期待は `PASS=509 FAIL=0`;
CUDA デバイスも `cblas.h` も numpy もない CI では 437。`--part 1` と `--part 2` はその半分ずつ、
`--only REGEX` は名前が合う検査だけ)。検査 1 つが `job` 1 つで、作業ディレクトリに自分の
ファイルだけを書き、`-j N` 件ずつ並んで走る。他の検査の出力を読む `late` は最後に走る。
スクリプトに並ぶ順に:

1. 解析の単体検査、コンパイラ不要: `test-liveness.rkt`,
   `test-incremental.rkt`, `test-internalize.rkt`,
   `test-precompute.rkt`, `test-normalize.rkt`, `test-lagsum.rkt`,
   `test-derive.rkt`, `test-sides.rkt`, `test-contract.rkt`, `test-cost.rkt`,
   `test-raise.rkt`, `test-rel-infer.rkt`(それぞれ名前のモジュールを
   require、上のグラフ参照)、`test-files-doc.rkt`(この目録と木の
   突き合わせ); `match-unit`(`raco test
   scm2cpp-match.scm`); `doc-unit`(`raco scribble
   scribblings/scm2cpp.scrbl`、その `eval:check` 例が走る);
   `random-loops`、`random-programs`、`random-kernels`(`--derive` で)は下の道具を
   種いくつかで走らせる(後の 2 つはコンパイルもする)。
2. プログラム(`programs`): `CASES=` のものと `probe/patterns-*.scm` の小さなもの。
   それぞれ翻訳、コンパイル、実行し、出力を `test-oracle.rkt` が同じプログラムの
   Racket 実行と diff(数値は許容差付き)。続けて同じプログラムを
   `--inference relational` で(`<名前>-rel`)、小さなものを `-P omp` で(`<名前>-omp`)。
3. 翻訳器が言うべきこと、書くべきもの: 真偽の位置の数値とベクタの写しの警告、最小ランタイム、
   表引きになる範囲畳み込み、展開を断られたマクロ、ホスト向けに作ったデバイス用の
   出力(`-P gpu`、`acc`、`thrust`)。
4. カーネル: probe ごとに `kernel` の行が 1 つあり、回を並べる。`plain`、`derive`、
   `blas`(`cblas.h` がある所)、`cublas` と `cuda`(nvcc、cuBLAS、デバイスがある所)、
   `omp`、`tables`(`-I`)。`sweep` は `--derive` が差分化すべきカーネル。
5. Python から呼ぶ `-M` のラッパ(numpy がある所)、`pymodule-*`: `pymodule-lasso` は
   移動平均 covariance カーネルで、`examples/kernel-only/tfs-fast-lasso.py` が sklearn の
   許容差内に入ること。
6. CUDA ケース: kernel-only の covariance lasso を nvcc と
   `cuda/batch-lasso.cu` で(デバイスがある所)。別のディレクトリからの翻訳。
7. チェックイン済みの全 binding に `binding-check.rkt`
   (`examples/custom-template/foo-binding.scm`,
   `examples/std-binding/vec-binding.scm`、`bindings/loops-binding.scm`、
   ライブラリがあれば CBLAS 用と cuBLAS 用も)。

| ファイル | 役割 | requires |
|---|---|---|
| `run-tests.sh` | 上記の suite。 | すべて |
| `tools/publish-master.sh` | `ja` ブランチから `master` を作る。`ja` の木から `;;[ja]` の注釈行をすべて消し(Markdown と `vendor/` には触れない)、その木で suite を走らせ、通れば `Ja-Commit:` を付けて 1 コミットにする。push はしない。 | |
| `tools/hooks/pre-commit` | ステージした内容を一時ディレクトリに取り出して `./run-tests.sh --quick` を走らせ、失敗したらコミットを止める。翻訳器・試験プログラム・試験スクリプトを含まないコミットは素通し。`git config core.hooksPath tools/hooks` で有効にする。 | |
| `tools/run-notebook.py` | ノートブックを新しいカーネル(nbclient)で先頭から最後まで実行し、例外を出したセルで失敗する。`wheels.yml` の notebook ジョブが、GPU の無いランナーで Linux の wheel に対して `notebooks/compare-sklearn.ipynb` をこれで実行する。 |
| `tools/random-programs.rkt` | サブセットの小さなプログラムを乱数で作る。式だけの `expressions`、関数どうしが配列を共有する `arrays`、トップレベルに文と定義が並ぶ `toplevel`、表・リスト・promise・クロージャを通してベクタを共有する `tables`(入れ物の中に入れ物があるものもある)、1 つのベクタを持ち主から持ち主へ渡し、1 か所で書いて別の所で読む `handed`、長さや要素の型の違うベクタを同じ場所に入れる `lengths`、関数がリストとストリームを作り、分解し、渡し合う `lists`、`tools/random-rounds.rkt` が作る名前付き let の `rounds`、`tools/random-functions.rkt` が作る、関数を値として使う `functions`、`tools/random-nested.rkt` が作る、値の中に文がある `nested`、`tools/random-ranges.rkt` が作る、区間の和の `ranges`、`tools/random-kernels.rkt` が作るカーネルの `kernels`、同じカーネルを `tools/random-spellings.rkt` がほかの書き方にした `spellings`。半分は局所変数の名前を少数の綴りから付け直し、同じ名前の変数を入れ子にする。翻訳、コンパイル、実行し、`test-oracle.rkt` で Racket と比べる。`--mode omp` はどのループも並列にし、`--mode gpu`・`acc`・`thrust` は `-P` のデバイス用の指示を付けてホスト用にコンパイルし、`--mode cuda` はデバイスで動かす。`--mode derive` と `--mode blas` は `--derive` を付けて翻訳する(後者は `--blas` も)。同じ種からはいつも同じプログラムができる。翻訳器を変えたあとに各種類を 100 本以上。 | `scope.scm`, `tools/random-choice.rkt`, `tools/random-functions.rkt`, `tools/random-kernels.rkt`, `tools/random-nested.rkt`, `tools/random-ranges.rkt`, `tools/random-rounds.rkt`, `tools/random-spellings.rkt` |
| `tools/random-rounds.rkt` | `random-programs.rkt` の `rounds`。関数の中の名前付き let を、入れ子にしたり式の途中に置いたりして作る。次の回は、`cond` の枝、`when`、`let` のあと、内側のループの中から呼ぶ(少しは、回の最後ではない所からも)。数、ベクタ、配列の行、リスト、表、箱、クロージャを次の回へ渡し、一部は変数どうしで入れ替える。 | `tools/random-choice.rkt` |
| `tools/random-functions.rkt` | `random-programs.rkt` の `functions`。関数を値として使うプログラムを作る。`let`・`let*`・`letrec`・`define` で名前を付けるか、名前のないまま使う。関数は数・ベクタ・関数を受け取り、呼ぶ、渡す、選ぶ、合成する、返す、代入する、ベクタ・リスト・表に入れる、`map` に渡す、ループの中で呼ぶ、のどれかをする。 | `tools/random-choice.rkt` |
| `tools/random-nested.rkt` | `random-programs.rkt` の `nested`。値を書ける場所(引数、変数・配列の要素・ループの初期値、返り値、表示、条件、`if` の枝)に `let`・`begin`・ループ・`cond` を書いたプログラムを作る。変数の名前は全部で 10 個しかなく、トップレベルの変数とも重なる。同じ式の隣で読むものへの書き込みもする。 | `tools/random-choice.rkt` |
| `tools/random-ranges.rkt` | `random-programs.rkt` の `ranges`。ベクタと行列の窓・先頭から・箱・行を、いろいろな書き方の和で足すプログラムを作る。まわりのループは、上へ数えるもの、下へ数えるもの、外側のループの添字までのもの、1 度も回らないもの。区間の端は、ループの添字、途中の変数、ベクタの要素、呼ばれた回数を数える関数から来る。足している配列をループの中で書き換えることもある。`rewrite-rangefold.scm` の表のためのもの。 | `tools/random-choice.rkt` |
| `tools/random-kernels.rkt` | `random-programs.rkt` の `kernels`。`with-arrays` で(ときには条件の枝やループの中で)形を宣言し、設計行列を行ごとか列ごとに(ときには 2 回、または 2 つの行列に沿って)掃引する関数や、行列や系列から表を作る関数を作る。まわりには、導出が守らなければならない文を置く: 作業配列を別の読み方で読む、材料を別の名前・関数・クロージャが書く、軸の一部だけを回る、ノルムの隣で積の表を作るが作られないこともある、など。 | `tools/random-choice.rkt` |
| `tools/random-spellings.rkt` | `random-programs.rkt` の `spellings`。`tools/random-kernels.rkt` のカーネルを、ほかの人が書きそうな形に直す。`do` と `set!` のループを、名前付き `let`、`for/fold`、変数が複数の `do`、逆順のループにし、要素や行の先頭に名前を付け、位置を 1 回ごとに進め、ループを、配列を渡す関数にする。意味は変わらないので、`--derive` も同じ結果になるはずである。 | `out-of-sight.scm`, `tools/random-choice.rkt`, `tools/random-kernels.rkt` |
| `tools/random-loops.rkt` | 乱数で作ったループで `loop-independent?` を試す。並列にしてよいと言われたループを Racket で 4 通りの順に実行し、配列と和が同じかを見る。ベクタ(`flat`)、平らな行列の行(`rows`)、行のベクタ(`grid`)の上のループと、プログラム全体(`names`。ベクタがループの前に別の名前を持ったり入れ替わったりし、ループが呼ぶ関数は数えたり、出力したり、渡された関数を呼んだりする)。コンパイラは要らず、1 秒に千本ほど。 | `loop-dependence.scm`, `write-analysis.scm`, `vector-flow.scm`, `tools/random-choice.rkt` |
| `tools/random-choice.rkt` | 上の道具が共有する、重み付きの選択、名前の集合、コマンド行の種の読み方。 | -- |
| `run-tests-omp.sh` | 同じプログラムを `-P omp` で翻訳し `-fopenmp` でコンパイル、各数回実行; 全実行が oracle と一致すること。OpenMP コンパイラが要り時間が倍になるので別立て。 | |
| `test-oracle.rkt` | `run PROG.scm` はプログラムを Racket で評価する。マクロは、層のもののうち Racket にないものも含めて Racket が展開する; `diff A B` は数値許容差付きで出力比較。 | `scm-include.rkt`, `array-macros.scm` |
| `test-liveness.rkt` | 引数生存解析。 | `write-analysis.scm` |
| `test-incremental.rkt` | 固定入力での有限差分。 | `rewrite-incremental.scm`, `sexp-walk.scm` |
| `test-internalize.rkt` | スクラッチの内部化。 | `scratch-internalize.scm` |
| `test-precompute.rkt` | precompute の 3 規則。 | `rewrite-precompute.scm`, `rewrite-driver.scm` |
| `test-normalize.rkt` | 正規化の書き換え。 | `rewrite-normalize.scm`, `sexp-walk.scm` |
| `test-lagsum.rkt` | 正規化済み入力上のラグ和の表。 | `rewrite-normalize.scm`, `rewrite-lagsum.scm`, `rewrite-derive.scm` |
| `test-contract.rkt` | driver 経由の配列縮約。 | `rewrite-contract.scm`, `rewrite-driver.scm` |
| `test-cost.rkt` | driver 経由のコストモデルと目的。 | `rewrite-cost.scm`, `rewrite-driver.scm` |
| `test-files-doc.rkt` | このファイルと `FILES.md` を木と突き合わせる: 全モジュールに行があり、各行の requires 列がモジュールの実際の `require` と一致する(ファイル名で比較; 木のモジュールでない名前は注釈として無視)。 | -- |
| `test-derive.rkt` | lasso の形での driver の端から端まで。関数のどの部分が、どの条件の下で導出されるか。 | `rewrite-driver.scm`, `rewrite-derive.scm`, `sexp-walk.scm` |
| `test-sides.rkt` | `probe/derive-*.scm` を、ガードの両側に印を付けて導出し、Racket で動かす。どのガードでも、導出した側を通る呼び出しがあること。 | `scm-include.rkt`, `rewrite-derive.scm`, `scm2cpp-match.scm` |
| `test-raise.rkt` | ループ持ち上げ、および持ち上げてから導出 vs 層から導出。 | `rewrite-raise`, `rewrite-driver`, `rewrite-derive`, `scm-include.rkt`, `sexp-walk` |
| `test-rel-infer.rkt` | relational 推論器の前向きと後ろ向き。 | `type-infer-rel.scm`, `scm-include.rkt` |
| `binding-check.rkt` | 各 binding-test プログラムを、Scheme モデルの下と実ヘッダに対し翻訳して、2 回走らせ比較。 | `custom-binding.scm` |
| `verify-tr.rkt` | 推論した型を Typed Racket の注釈に変えてそこで型検査: HM pass の独立な証人。 | `type-infer-match`, `macro-expand`, `scm-include.rkt` |
| `.github/workflows/tests.yml` | CI: Racket、Boost ヘッダ、astyle、g++; 同梱 rkanren を link; `./run-tests.sh --part 1` と `--part 2` を 2 つのジョブで並べて走らせる(CUDA も cblas も numpy もないので合わせて PASS=437)。 | |
| `notebooks/compare-sklearn.ipynb` | README の「Open in Colab」バッジの先の Colab ノートブック。パッケージを入れ(CPU ランタイムなら wheel、GPU ランタイムなら CUDA 版つきの sdist)、scikit-learn と時間を比べる: ゼロから解く lasso の格子、LassoCV、L-BFGS ロジスティック回帰、RFE(Ridge)、LassoLarsIC、GridSearchCV と Pipeline の中に置いた推定器、デバイスがあれば DerivedLasso。どれも答えの一致も確かめる。 | |
| `.github/workflows/wheels.yml` | wheel を手動で作る(`gh workflow run wheels.yml`): cibuildwheel で manylinux x86_64、macOS arm64、Windows AMD64 の `py3-none` wheel を 1 つずつ、OpenBLAS 同梱、CUDA なし。検査は `check-wheel.py`。wheel は実行の成果物として残る。 | |
| `makefile` | 第 2 節の手書き C++ 例をビルド。 | |

### テストプログラム(すべて suite が読む)

| ディレクトリ | 内容 |
|---|---|
| `test-scm-code/` | 元々の小さなケース: `car-test`, `comp-test`, `delay-test`, `stream-test`(ストリームと promise)、`def-def`(`CASES` 外)。 |
| `test-scm2cpp/fact.scm` | 階乗。 |
| `long2/defdef{,2,3}.scm` | 入れ子の define; 2 と 3 がケース。 |
| `bench/*.scm` | README の計時プログラムを兼ねるケース: `psumnaive`/`psumfast`、`integnaive`/`integfast`/`integdata`/`integrect`/`integ3d`/`prefixsum1d`(箱和、rank 1-3 の `-I` の形)、`sqrttest`(Newton)、`nlet`(named let)、`fft`/`fftrun`、`listtest`、`constest`、`collide`(ケース外)。 |
| `probe/` | subset の機能 1 つに 1 ケース(各ファイルの先頭コメント参照): `letrec`, `higher-order`, `thunk-arg`, `global-set`, `unary-ops`, `vector-literal`, `promise-vector`, `promise-table`, `hash-memo` + `define-memo`(include される)、`fib`, `alias-binding`, `capture-const`, `inner-define`(ケース外)、`array-fold`(マクロ層)、`matmul`(全積形)、`auto-lasso`, `derive-lasso`/`derive-lasso-wide`(p > n: 導出の guard の else 側)/`derive-lasso-inc`(作業ベクトルを増やす側)/`derive-lasso-col`(設計行列を n 行 p 列で持つ: 列 view)/`derive-lasso-design`(`lasso-design.scm`: ノルムと残差を中で作る)/`derive-enet`/`derive-mt`/`derive-mt-col`(全行列を n 行で持つ: 残差を列ごとに更新)/`derive-mt3`(3 階の残差を fiber ごとに)/`derive-mt-mixed`(X は行、残差は列: 両オペランド転置の縮約)/`derive-svm`、`derive-svm-wide`(線形 SVM、n > p と n < p: カーネル形の側)/`svm-dual`(手書きのカーネル形、plain)/`svm-liblinear`(liblinear のソルバ全体、plain と `--derive`、導出は発火しないこと)/`svm-smo`(libsvm の SMO ソルバ全体、plain)/`logistic-l1`(liblinear の L1 ロジスティック回帰全体、plain)/`svr-liblinear`、`svr-smo`(epsilon-SVR、liblinear と libsvm のもの、plain)/`derive-traps`(導出が守るべきこと: 見えないところで書かれる配列、軸の一部だけのループ、長さ 0 の軸)/`derive-tfs-moments`、`derive-lag-gram`、`derive-lag-shapes`(系列の設計行列の積率をラグごとの表から: 移動平均、ラグそのもの、系列に沿って形を変えずに動くもの、伸びる窓、そのまま残すべき形)/`derive-lag-digits`(系列に、和よりずっと大きな数や NaN があるときの桁)/`derive-sweeps`(1 つの関数に掃引が 2 つあるもの。同じ行列に沿うもの、2 つの行列に沿うもの、条件の枝の中、降下をやり直すループの中)/`derive-steps`(座標の回り方や歩幅が普通と違う降下。逆順、計算した番号、2 乗和で割るもの、切片や、単独の歩幅を持つ行・ベクトルのあるもの)/`derive-weights`(残差の要素ごとに重みがあるもの: 積の中、残差そのもの、割る数、2 乗和の中、外側の反復のたびに作り直すもの。その場で作る残差、平均を引いた行も)/`derive-scaled`(作業配列の定数倍: 重みの減衰、球の中へ戻す射影、自分自身を含む勾配、行列の全部の行)/`derive-products`(ライブラリなしの積を手書きのループと末尾の桁まで比べる。ループのまま残るものも)/`derive-spellings`(1 つの座標降下法を 12 通りに書いたもの。どれも導出されなければならない。ループの値が関数の値になるものも)/`derive-nmf-half`(NMF の半ステップ: メモ、Gram、残差の分配)/`dbscan`(区画ごとの積による DBSCAN、plain)/`graphical-lasso`、`kmeans`(plain と `--blas`)/`ransac`(plain)/`sgd`、`lars`(plain)/`omp`(plain、`--blas`、`-P omp`。関数 `omp` は `omp_scm` で出る)/`lbfgs`(ロジスティックと Huber の目的関数での L-BFGS-B、plain と `--blas`)/`gmm`、`fastica`、`pca`、`ard`(plain と `--blas`)/`svm-l1`(liblinear の solve_l1r_l2_svc、plain)/`theilsen`(与えた部分集合での Theil-Sen、plain)/`select`(F 統計量、RFE、Gram の積; plain と `--blas`)/`cuda-loops`(`--cuda` が出すカーネル、積なし; plain と `--cuda`)/`cxx-keywords`(C++ の予約語と同じ名前に `_scm`)/`strings-chars`(文字・文字列・変換)/`case-quasi`(前処理で展開する `case` と準クォート、シンボル)/`traversals`(`vector-map`、`vector-for-each`、リストの `map` / `for-each`、`dynamic-wind`、`error`)/`own-builtins`(プログラム自身の `map`、`error`、`max` などが呼ばれる: トップレベル、内側の関数、仮引数、ループ)/`closure-state`(lambda が捕まえ `set!` で変える変数を共有の箱に)/`do-multi`、`do-nest`、`let-rebind`、`forms-misc`、`forms-more`(以前に誤っていたループ、付け直し、組み込み)/`compare-many`(`(< a b c)` の各項が任意の式のとき)/`patterns-*`(1 つの形につき 1 本の小さなプログラムを約 2100 本、題目ごとに集めたもの。`patterns-loops-*` は `-P omp` の依存判定、`patterns-vectors-*` はベクタの 2 つ目の名前と、その写し、`patterns-closures*` は返されたり外に置かれたりするクロージャ、`patterns-promises` は名前がいくつかある promise、`patterns-held-*` は表・リスト・promise・配列が持つベクタ、`patterns-handed-*` は持ち主から持ち主へ渡すベクタ、`patterns-made-there` は入れる場所や渡す場所で作るベクタ、`patterns-assigned` は別のベクタを与えられる名前と場所、`patterns-replaced` は、呼び出した関数が差し替えるあいだに、たどっているものと名前が指すもの、`patterns-functions` は自分を呼ぶクロージャを作る局所関数、互いに呼び合う局所関数、値として渡す組み込みと、値のない枝のある関数、`patterns-functions-2` は `let` や `define` で名前を付けた関数と名前のない関数を値としていろいろな場所へ渡すもの、`patterns-lists*` はリストと組、それを作る操作、`patterns-empty-lists` は空リスト、`patterns-streams` はストリーム、`patterns-rounds` は名前付き let(回がどこで終わり、何を次の回へ渡しても)、`patterns-in-front` は式の途中の値が、その前に要るもの、`patterns-counted` は添字と回ごとに変わる数を持つループ、`patterns-same-name` は同じ名前の変数、`patterns-macros` はマクロと、それと同じ名前の変数や関数、`patterns-device` は文から文へ名前がどのベクタを指すか(これは `--cuda` でも走る)、`patterns-equal` は C++ で型が 2 つになる値の `eq?`・`eqv?`・`equal?`)(`examples/kernel-only/` のカーネルを include)。 |
| `examples/tfs-lasso.scm` | ケース: 合成系列での temporal feature selection; `kernel-only/soft-threshold.scm` を include。 |

## 4. 例とカーネル

| ファイル | 役割 |
|---|---|
| `examples/README.md` | 例の案内。 |
| `examples/bitrev-permute.scm` | ビット反転置換の 2 通り。 |
| `examples/tfs-lasso-reference.py` | TFS 検査の numpy 参照実装。 |
| `examples/kernel-only/README.md` | `main` のないカーネル、C++/Python から呼ぶためのもの。 |
| `kernel-only/soft-threshold.scm` | soft-thresholding 演算子、全 lasso カーネルが include(プログラムごとに 1 度)。 |
| `kernel-only/lasso-kernel.scm` | 残差形の lasso 座標降下、`with-arrays` の形付き; `--derive` の入力。`lasso-kernel.expanded.scm` はその `-S` 出力。 |
| `kernel-only/mt3-kernel.scm` | 階数 3 の multi-task カーネル: タスクを nb × nt の格子に、W は p × nb × nt、残差は n × nb × nt、全部 numpy の持ち方; テンソルの作業領域の導出の probe。 |
| `kernel-only/svm-kernel.scm` | 線形 SVM の双対座標降下を主形で(liblinear の算法、shrinking なし)、X は n 行 p 列; `--derive` が X X' の上のカーネル形ソルバに変え、`(if (< n p) ..)` で守る。 |
| `kernel-only/svm-liblinear.scm` | liblinear の L1-loss SVM ソルバ全体(乱択順、添字の swap による shrinking、射影勾配の停止判定): `LinearSVC` が走らせるものをサブセットで。`--derive` は適用しない。 |
| `kernel-only/svm-smo.scm` | libsvm の SMO ソルバ全体(`smo-solve`: WSS3 の作業集合選択、勾配の再構成つき shrinking、切片 rho)を与えられたカーネル行列の上で。1 次の項は任意、2n 変数を n 本のカーネル行に対応させられる。`svm-smo` がその上の C-SVC(`SVC` が走らせるもの)、`svr-smo` が epsilon-SVR(`SVR` が走らせるもの)。 |
| `kernel-only/nmf-cd.scm` | 座標降下の NMF(scikit-learn の `NMF(solver="cd")` の反復)を残差で書いたもの。`--derive` で scikit-learn の `XHt - W HHt` の形になる(`distribute` の規則が残差を消す)。`CDNMF` の元。 |
| `kernel-only/dbscan.scm` | 総当たりの近傍による DBSCAN。内積は区画ごとの `matmul`、core 点は union-find。scikit-learn とラベルが完全に一致し、近傍のリストを持たない。速くないのでパッケージには入れない。 |
| `kernel-only/graphical-lasso.scm` | scikit-learn の `_graphical_lasso`(mode "cd")と内側の `enet_coordinate_descent_gram`(gap-safe 規則込み)。列ごとの積 2 つは `matmul`。`CDGraphicalLasso` の元。 |
| `kernel-only/kmeans.scm` | `_kmeans_single_lloyd` と同じ Lloyd 法の k-means。距離は区画ごとの `matmul`、空クラスタの置き直しも scikit-learn と同じ。scikit-learn と互角なのでパッケージには入れない。 |
| `kernel-only/ransac.scm` | 与えた部分集合の上の `LinearRegression` を使う `RANSACRegressor.fit`、scikit-learn の試行回数の動的上限。`LinearRANSAC` の元。 |
| `kernel-only/sgd.scm` | scikit-learn の `_plain_sgd`(L2): SGDClassifier の hinge / "optimal" と SGDRegressor の二乗誤差 / "invscaling"、点は順に。`SGDLinear*` の元。 |
| `kernel-only/omp.scm` | `orthogonal_mp_gram` / `_gram_omp`、X'X と X'y は `matmul`。`GramOMP` の元。 |
| `kernel-only/lars.scm` | Gram を使う `_lars_path_solver`、"lar" と "lasso"(Givens による因子の更新、`min_pos`、15 桁の丸め)。`GramLars`、`GramLassoLars` の元。 |
| `kernel-only/lbfgs.scm` | scipy の L-BFGS-B。制約なし、または下限のある変数 1 つ(two-loop の方向、MINPACK-2 の dcsrch/dcstep、その下限での一般化コーシー点と部分空間ステップ)。`lbfgs-fg` を呼ぶ。 |
| `kernel-only/logistic-lbfgs.scm` | `LogisticRegression(solver="lbfgs")` の目的関数(二項・多項の `LinearModelLoss`)、積は `matmul`。`LBFGSLogisticRegression` の元。 |
| `kernel-only/huber.scm` | `HuberRegressor` の `_huber_loss_and_gradient`、スケールの下限 10 eps。`LBFGSHuberRegressor` の元。 |
| `kernel-only/gmm.scm` | EM による `GaussianMixture(covariance_type="full")`、初期の責務は呼び出し側; 積は `matmul`。`EMGaussianMixture` の元。 |
| `kernel-only/fastica.scm` | 既定の設定の `FastICA`(parallel、logcosh、unit-variance; 白色化は X'X の固有ベクトルから)。`ParallelFastICA` の元。 |
| `kernel-only/pca.scm` | `PCA(svd_solver="covariance_eigh")`、svd_flip の符号。`CovPCA` の元。 |
| `kernel-only/ard.scm` | n >= p の `ARDRegression`(pinvh は `sym-eigen.scm`)、残す特徴の Gram は毎回作るか巻き上げ。`CovARDRegression` の元。 |
| `kernel-only/glm.scm` | `PoissonRegressor` / `GammaRegressor` / `TweedieRegressor` の目的関数(`lbfgs-objectives.scm` が include)。`LBFGS*Regressor` の元。 |
| `kernel-only/theilsen.scm` | `TheilSenRegressor`: 部分集合ごとの当てはめ(正方はそのまま、特異なら `sym-eigen.scm` で最小ノルム)と修正 Weiszfeld 法の空間中央値。`WeiszfeldTheilSen` の元。 |
| `kernel-only/fscore.scm` | `f_regression`(多数の目的変数を 1 回の積で)と `f_classif`。`f_regression`、`f_classif`、`SelectKBest`、`SelectPercentile` の元。 |
| `kernel-only/ridge-gcv.scm` | 固有分解 1 回(縦長なら Xc'Xc、横長なら Xc Xc')と積 2 回で、全 alpha の `RidgeCV` の 1 個抜き誤差。`GramRidgeCV` の元。`probe/ridge-gcv.scm` がそのケース(普通と `--blas`)。 |
| `kernel-only/kernel-pca.scm` | `KernelPCA`: X Y' からのカーネル、中心化、固有対を dsyevr(`sym-eigen-top`)、部分空間反復、線形カーネルなら Xc'Xc から。`GramKernelPCA` の元。`probe/kernel-pca.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/lda.scm` | Gram の上の `LinearDiscriminantAnalysis`: クラス平均と X'X を 1 パスで、Sw、svd ソルバの 1 回目の SVD を D^-1 Sw D^-1 の固有値問題として、eigen ソルバの Sb v = lam Sw v(`sym-eigen-gen`)。`GramLDA` の元。`probe/lda.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/pls.scm` | Cxx、Cxy、Cyy の上の `_PLS`(PLSRegression、PLSCanonical、CCA): モード A と B の NIPALS、2 通りの収縮を階数 1 の更新で、Cxy の SVD。`GramPLSRegression`、`GramPLSCanonical`、`GramCCA` の元(`GramPLSSVD` も同じ積を使う)。`probe/pls.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/fa.scm` | 共分散の上の `FactorAnalysis`: 反復ごとの Xc / (sqrt(psi) sqrt(n)) の SVD を D^-1 C D^-1 の上位 k 個の固有問題(`sym-eigen-top`、dsyevr)として解き、あとは scikit-learn の更新。`GramFactorAnalysis` の元。`probe/fa.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/linreg.scm` | Gram 行列からの最小二乗。列の尺度をそろえた Gram の条件数で守る(`linreg-solve`)、特異値と階数(`linreg-singular`)。`GramLinearRegression` の元。`probe/linreg.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/quantile.scm` | 分位点回帰。双対の線形計画を Frisch-Newton 内点法で解く(`quantile-fn`)。各反復は重みつき Gram 行列と Cholesky、L1 罰則は設計の行として入れる。答えを頂点へ移すための正方の連立方程式の解法(`lu-solve`、部分ピボットつき Gauss 消去)も。`FrischNewtonQuantileRegressor` の元。`probe/quantile.scm` がそのケース(普通、`--blas`、`-P omp`)。 |
| `kernel-only/sparse.scm` | CSR/CSC の積: `csr-gram`(A'A の上三角の行の塊、呼び出し側のスレッドで)と `csr-mm`(A B、CSC で A'B)。`GramLasso`、`GramElasticNet`、`GramRidge`、`GramLinearRegression`、`GramTruncatedSVD`(`tsvd-gram` が Gram を受ける)の疎な X の元。`probe/sparse.scm` がそのケース(普通、`-P omp`)。 |
| `kernel-only/dtw.scm` | 動的時間伸縮(推定器ではない)。窓の上のコスト行列を全体(`dtw-cost`)または窓のセルだけ(`dtw-cost-packed`)で埋め、そこから伸縮パスを読み(`dtw-path`、`dtw-path-packed`)、多重格子法の次の細かい格子の窓を作る(`dtw-expand-window`)。セル、順序、演算は darts ライブラリの dtw と同じで、`bench/darts-dtw-compare.py` が darts の中に入れる。`probe/dtw.scm` がそのケース(普通)。 |
| `kernel-only/lag-gram.scm` | ラグ(スライド窓)の設計行列の積率(推定器ではない)。`lag-gram` は g[j][k] = i < n についての a[j+i] b[k+i] の和と、列和のベクトル 2 本を、定義どおりの 3 つのループで埋める。`--derive` が積和をラグごとの累積和にする(`lower cost-guard`)。O(n wj wk) が O((n + wj)(wj + wk)) になり、実行時に 2 つのコストを比べて選ぶ。列和は範囲の和の表(`rewrite-rangefold.scm`)になる。`lag_moments` と `LagRidge` の裏。`probe/derive-lag-gram.scm` がそのケース(普通と `--derive`、ガードの両方の枝)。 |
| `kernel-only/changepoint.scm` | 最小二乗コストの下での系列の変化点(推定器ではない)。区間のコストは、行の二乗長の和から、列和の二乗を区間長で割ったものを引いた値で、和はどれもループとして書いてある(`cp-sum`)。`cp-pelt` は終点についての動的計画法に枝刈りを付けたもの(コスト + 区間ごとの罰則が最小の分割。`minsize` と `jump` が何であっても厳密)、`cp-binseg` は二分分割(これまでの区間のうち利得が最大の切れ目を取り、切れ目の数・罰則・残差のどれかで止まる)。`-I y,r` を付けると和はすべて累積和の 2 点の差になり、区間のコストは長さによらず O(d)。探索は系列を自分の配列に写す(`cp-load`): 表の長さは配列の長さであり、C インターフェース越しの配列は長さを持たないポインタだからである。`Pelt` と `Binseg` の裏。`probe/changepoint.scm` がそのケース(普通と `-I y,r`)。 |
| `kernel-only/rfe.scm` | Gram の上の `Ridge` / `LinearRegression` を使う `RFE`、コレスキー因子を `lars.scm` の `cholesky-delete` で縮める。`GramRFE` の元。 |
| `kernel-only/gram.scm` | X'X と X'Y だけ; `--cublas` で Gram 経路のラッパーのデバイス上の Gram。`spd-solve`(Cholesky、`--blas` で dposv)、`spd-solve-rcond`(条件数の逆数も返す。dposv と dpocon)と `gram-ridge-solve`(G + alpha I、パッケージが呼ぶ ridge の解法)。 |
| `kernel-only/truncated-svd.scm` | 密な X の `TruncatedSVD`: X'X か X X' の上位の固有対(`sym-eigen-top`)、変換後のデータ、svd_flip。`tsvd-gram` は外で作った Gram(疎な X のもの)から同じことをする。`GramTruncatedSVD` の元。`probe/truncated-svd.scm` がそのケースで `gram-ridge-solve` のケースも兼ねる(普通、`--blas`、`-P omp`)。 |
| `kernel-only/svm-l1.scm` | liblinear の `solve_l1r_l2_svc`(`LinearSVC(penalty="l1")`)、X は列で持つ。`L1LinearSVM` の元。 |
| `kernel-only/sym-eigen.scm` | 対称固有値問題(tred2 + tqli)と `eig-order`; `fastica.scm`、`pca.scm`、`ard.scm`、`theilsen.scm` が include。`--blas` では呼び出しが LAPACK の dsyevd になる(`lower-library-calls`)。 |
| `kernel-only/sym-svd.scm` | 片側 Jacobi 法による薄い特異値分解(横長は転置で)、dgesdd と同じ約束。`--blas` では呼び出しが LAPACK の dgesdd になる。`probe/svd.scm` が検査(素と `--blas`)。 |
| `kernel-only/lbfgs-objectives.scm` | 2 つの目的関数への振り分け `lbfgs-fg`。上の 3 つを include する。L-BFGS を使うプログラムはこれを include。 |
| `kernel-only/svr-liblinear.scm` | liblinear の L1 損失の線形 epsilon-SVR 全体(`solve_l2r_l1l2_svr`: 双対座標降下、乱択順、shrinking): `LinearSVR` が走らせるもの。 |
| `kernel-only/logistic-l1.scm` | liblinear の L1 正則化ロジスティック回帰全体(`solve_l1r_lr`、newGLMNET: 座標降下の部分問題と直線探索つきの Newton 法、乱択順、2 段の shrinking)、X は列で持つ: `LogisticRegression(solver="liblinear")` が走らせるもの。 |
| `kernel-only/svm-dual.scm` | カーネル形の SVM、手書き: 与えられた K(任意のカーネル)の上の同じ掃引。非線形 SVM 用。 |
| `kernel-only/lasso-design.scm` | 同じ降下を numpy の持ち方の X(n 行 p 列)の上で、残差と列ノルムを中で作る形で書いたもの; `python/scm2cpp-learn` の `DerivedLasso` の裏のカーネル(`--derive` がノルムを Gram の対角に畳む)。 |
| `kernel-only/enet-kernel.scm`, `mt-kernel.scm` | 残差形の elastic net と multi-task lasso; 残り 2 つの導出入力。 |
| `kernel-only/lasso-cov.scm` | 与えられた Gram 行列上の covariance 更新による座標降下、手書き(`cov-descend`); `python/scm2cpp-learn` の `CovLasso` の裏のカーネル。 |
| `kernel-only/derived-check.py` | 導出した `lasso-kernel.scm` を素の翻訳と `-M` ラッパ越しに突き合わせる(suite の `pymodule-derived`)。 |
| `kernel-only/lasso-auto.scm` | scikit-learn の `precompute='auto'` の選択を手で: n > p なら Gram 経路、それ以外は残差経路、積は `matmul` 形で記述; `--derive` が今出す同じ分岐の参照; `--blas`/`--cublas` で翻訳し `--derive` はかけない。 |
| `kernel-only/tfs-lasso-cov.scm`, `tfs-lasso-cov-multi.scm`, `tfs-lasso-cov-arrays.scm`, `tfs-lasso-fused.scm`, `tfs-predict.scm` | 設計行列を作らない移動平均特徴上の lasso(Gram 行列は、系列とその過去との積の累積和から); 単系列、複数系列、配列層での記述、融合版、予測。`python/scm2cpp-tfs` が同梱。`probe/moving-averages.scm` が、これらと下の窓の統計量を定義どおりの計算と比べる。 |
| `kernel-only/autocov.scm`, `levinson.scm`, `rolling-minmax.scm`, `rolling-sums.scm` | 自己共分散、Levinson-Durbin、sliding min/max、窓の和と標準偏差; これも `scm2cpp-tfs` が同梱。 |
| `kernel-only/tfs-fast-lasso.py`, `tfs-lasso-cov-check.py`, `tfs-lasso-cov-multi-check.py` | `-M` ラッパ上の Python ドライバ; 最初のものが suite の `pymodule-lasso`。 |
| `examples/custom-template/` | `foo.hpp`(ユーザの行列クラス)、`foo-binding.scm`(Scheme からどう見えるか、モデルとテスト付き)、`matdemo.scm`。 |
| `examples/std-binding/` | `vec-binding.scm`(`binding-propose.rkt` から採用した `std::vector` binding)、`vecdemo.scm`。 |

## 5. 執筆支援ツール(翻訳の一部ではない)

| ファイル | 役割 | requires |
|---|---|---|
| `memo-propose.rkt` | 何を保持すべきか(メモ、prefix 和、Gram)をモデルに問い、出力一致と増加率の計時で提案を門番する。 | `scm-include.rkt` |
| `repeat-scan.rkt` | 2 回以上計算される副作用なしの部分式を、依存と到達回数付きで列挙。 | `block-equiv.scm` |
| `clause-propose.rkt` | 欠けている relational 推論節(素の署名)をモデルに問い、門番する。 | `type-infer-rel.scm`, `scm-include.rkt` |
| `binding-propose.rkt` | カーネルの未知演算を std/boost クラスに写す binding 丸ごとをモデルに問い、`binding-check` にかける。 | `type-infer-rel.scm`, `scm-include.rkt` |
| `--llm-hints CMD`(`scm2cpp-file.scm` 内) | 翻訳器内唯一のモデルフック: `-I` の配列名を提案; 誤った名前は無害。 | |

## 6. ベンチマーク(`bench/`、Python と CUDA)

| ファイル | 供給先 |
|---|---|
| `bench/lasso-table.py` | README 表 1(n=1800, p=200, 4096 lambda): 残差カーネル、covariance カーネル warm/cold、GPU、sklearn。 |
| `bench/lasso-compare.py` | sklearn/celer/skglm/cuML との cold 格子、warm path、`CovLassoCV` 行(`--cv-only`)。 |
| `bench/multitask-compare.py` | multi-task 表(`--cv` で CV の組)。 |
| `bench/cv-grid-designs.py` | CV 格子の GPU 設計を並べて(問題ごとブロックのカーネルの根拠となった比較)。 |
| `bench/lasso-memory-compare.py` | Gram 経路と残差経路のピークメモリ; `bench/resid-cd.cu`(GPU 上の残差形降下)と `_generated` カーネルを使う。 |
| `bench/nmf-compare.py` | `nmf-cd.scm` の素朴な版と導出版(`--blas`、`--cublas`)を同じ初期値から `NMF(solver="cd")` と比べる; README の NMF の表。 |
| `bench/glasso-compare.py`、`bench/kmeans-compare.py`、`bench/ransac-compare.py` | `graphical-lasso.scm`、`kmeans.scm`、`ransac.scm` を `GraphicalLasso`、`KMeans(lloyd)`、`RANSACRegressor` と比べる; README の表。 |
| `bench/sgd-omp-lars-compare.py` | `sgd.scm`、`omp.scm`、`lars.scm` を `SGDClassifier`/`SGDRegressor`、`OrthogonalMatchingPursuit`、`Lars`/`LassoLars` と比べる; README の表。 |
| `bench/gmm-ica-pca-compare.py` | パッケージの `EMGaussianMixture`、`ParallelFastICA`、`CovPCA` を `GaussianMixture`、`FastICA`、`PCA` と比べる; README の表。 |
| `bench/linear-variants-compare.py` | `SGDPerceptron`、pa1 の SGD、`CovARDRegression`、`GramLassoLarsIC`、`L1LinearSVM` を scikit-learn と比べる; README の表。 |
| `bench/glm-cv-compare.py` | GLM、CV の組合せ(`LBFGSLogisticRegressionCV`、`GramLarsCV`、`GramLassoLarsCV`、`GramOMPCV`)、`WeiszfeldTheilSen` を scikit-learn と比べる; README の表。 |
| `bench/cuda-compare.py` | FastICA、混合ガウス、L-BFGS 系の `--cuda` 版を CPU 版と scikit-learn と比べる; README の `--cuda` の表。 |
| `bench/eigen-compare.py` | `GramRidgeCV` を `RidgeCV` と(縦長と横長、alpha 3 個と 50 個)、`GramKernelPCA` を `KernelPCA` と(rbf の少数と多数の成分、線形)、`GramLDA` を `LinearDiscriminantAnalysis` と(各ソルバ)、`GramTruncatedSVD` を `TruncatedSVD` と(randomized と arpack)、PLS/CCA を `cross_decomposition` と、`GramFactorAnalysis` を `FactorAnalysis` と(randomized と lapack)、`GramLinearRegression` を `LinearRegression` と比べる。`--threads 1` / `all`; README の RidgeCV、KernelPCA、LDA、TruncatedSVD、PLS、FactorAnalysis、LinearRegression の表。 |
| `bench/quantile-compare.py` | `FrischNewtonQuantileRegressor` を `QuantileRegressor`(`--solver`、既定は "highs"。"highs-ipm" は HiGHS の内点法)と比べる。目的関数、係数、反復回数、フィット時間。`--threads 1` / `all`、`--big` で 10 万行; README の分位点回帰の表。 |
| `bench/sparse-compare.py` | scipy.sparse の X で `GramLasso`、`GramElasticNet`、`GramRidge`、`GramLinearRegression`、`GramTruncatedSVD` を `Lasso`、`ElasticNet`、`Ridge`、`LinearRegression`、`TruncatedSVD`(randomized と arpack)と同じ CSR 行列で比べる。`--threads 1` / `all`; README の疎行列の表。 |
| `bench/darts-dtw-compare.py` | `kernel-only/dtw.scm`(`-M` でビルドしたもの、`--dir`)を darts ライブラリの中で使う。`darts.dataprocessing.dtw` のうちコスト行列を埋める関数、パスを読む関数、多重格子の窓を広げる関数の 3 つを置き換え、各ケース(窓なし、SakoeChiba、Itakura、多重格子、`dtw_metric`)を darts 自身の結果と比べ(セルはビット単位)、時間を測る。docs/benchmarks.ja.md の表。`pip install darts` が必要。 |
| `bench/darts-quantile-compare.py` | darts の `LinearRegressionModel(likelihood="quantile")` の中で scikit-learn の `QuantileRegressor` の代わりに `FrischNewtonQuantileRegressor` を使う(モジュールの名前への代入 1 つ)。両者の係数、予測した分位点、フィット時間。docs/benchmarks.ja.md の表。`pip install darts scm2cpp-learn` が必要。 |
| `bench/lag-ridge-compare.py` | `LagRidge` を、同じ系列の窓の行列(`sliding_window_view`)の上の `Ridge` とパッケージの `GramRidge` と比べる。フィット時間(行列を作る時間を含む)と予測の差の最大。docs/benchmarks.ja.md の表。`--threads N`、`--quick`。 |
| `bench/changepoint-compare.py` | `Pelt` と `Binseg` を最小二乗コストで ruptures ライブラリと比べる。相手は ruptures の `Pelt` と `Binseg`(コストを標本から Python で計算)と、線形カーネルの `KernelCPD`(同じコストを累積和の上で C で計算)。時間、変化点が同じかどうか、違う場合は目的関数の値。docs/benchmarks.ja.md の表。`--threads N`、`--quick`、`--slow-limit N`。`pip install ruptures` が必要。 |
| `bench/select-compare.py` | `f_regression`、`SelectKBest`、`GramRFE` を scikit-learn と、デバイス上の Gram を CPU と比べる; README の表。 |
| `bench/lbfgs-compare.py` | パッケージの `LBFGSLogisticRegression` と `LBFGSHuberRegressor` を `LogisticRegression`、`HuberRegressor` と比べる; README の L-BFGS の表。 |
| `bench/sklearn-compat-overhead.py` | scikit-learn のインタフェースの代償: 各推定器の fit と predict を旧パッケージと新パッケージで、1 コアで交互のプロセスで測る。 |
| `bench/dbscan-compare.py` | `dbscan.scm` を `DBSCAN(algorithm="brute")` と既定と比べる; README の DBSCAN の表。 |
| `bench/logistic-l1-compare.py` | `logistic-l1.scm`(`-M` で作る)を `LogisticRegression(l1_ratio=1, solver="liblinear")` と比べる: 目的関数・非ゼロ数・Newton 反復回数を時間の横に。 |
| `bench/bayesian-ridge-compare.py` | `CovBayesianRidge` を `BayesianRidge` と比べる: `sigma_` 込みの fit 全体、1 コア、反復回数と係数の一致を時間の横に。 |
| `bench/ridge-enet-compare.py` | elastic net のパス(`CovLasso`、`l1_ratio=0.5`)を `enet_path` と、ridge のパス(`CovRidge`)を alpha ごとの `Ridge` と `RidgeCV` と比べる; 呼び出し全体、1 コア。 |
| `bench/svm-compare.py` | 導出した線形 SVM(`-M` でビルド)を `LinearSVC` と、カーネル形 SVM を RBF カーネルで `SVC` と比べる; 呼び出し全体、1 コア。 |
| `bench/cv-hints-experiment.py` | 言語モデルは CV の最適化を再発見するか。 |
| `cuda/batch-lasso.cu` | 翻訳した covariance カーネル上の独立したバッチ lasso path、lambda 1 つに 1 スレッド(suite の CUDA ケース)。`cuda/compare-sklearn.py` が sklearn と計時比較。 |

## 7. Python パッケージ(`python/`)

| ファイル | 役割 |
|---|---|
| `python/README.md`, `README.ja.md` | 2 つのパッケージが何か。 |
| `python/PACKAGING.md`, `PACKAGING.ja.md` | Scheme のカーネルから `pip install` まで: `-M` 向けの書き方、写すべきパッケージ配置、suite への組み込み、公開。 |
| `python/generate.sh` | 2 つのパッケージの `regenerate.sh` が読み込む共通部分: `unit` は `examples/kernel-only/` のカーネルをライブラリ 1 つ分のソースとローダに翻訳し(他の unit と並べて走る)、`generated` は全部が終わるのを待つ。 |
| `scm2cpp-learn/regenerate.sh`, `scm2cpp-tfs/regenerate.sh` | パッケージの `_generated/` を作り直す: ライブラリごとに `unit` の行が 1 つあり、カーネルと旗を並べる。Racket が要るのはこの手順だけ。 |
| `scm2cpp-learn/src/scm2cpp_learn/__init__.py` | 公開名(`__all__`)と版。名前はどれも下の各モジュールから取り込むだけで、ここでは何も定義しない。 |
| `scm2cpp-learn/src/scm2cpp_learn/_backends.py` | 翻訳したライブラリをローダ経由で読み、fit がどれを使うかを決める: デバイスが答えるか(`cuda_available`)、導出した lasso と NMF の版(`derived_backend`、`nmf_backend`)、大きな問題での `--cuda` 版と `--cublas` 版(`_gpu_or_cpu`、`_accel`)、`batch_capi.cu` のバッチ(`_grid_descend`)。 |
| `scm2cpp-learn/src/scm2cpp_learn/_numerics.py` | Gram 経路の推定器が共有する計算: 密または CSR の設計行列の X'X と X'y(中心化した写しを作らずに中心化する)、ridge の連立方程式。 |
| `scm2cpp-learn/src/scm2cpp_learn/_common.py` | 2 クラスのラベル、ソルバの乱数の種、scikit-learn と同じ fold、反復上限で止まったときの警告。 |
| `scm2cpp-learn/src/scm2cpp_learn/_lasso.py`, `_group_lasso.py` | `CovLasso`、`CovLassoCV`、`GramLasso`、`GramElasticNet`: 翻訳した `cov_descend` / `enet_descend` の上の covariance 経路。`fit_path_batch`、`bootstrap`、CV 格子は `_grid_descend` 経由で GPU へ。`DerivedLasso`、`DesignLasso`: X と y を渡すと導出カーネル(`lasso-design.scm --derive` の cuBLAS / CBLAS / ループ版)が残りをすべて行う。group lasso と、`mt_descend` の上の multi-task lasso・elastic net。 |
| `scm2cpp-learn/src/scm2cpp_learn/_ridge.py`, `_linear.py`, `_lars.py` | ridge(パス、1 つの罰則、leave-one-out、ベイズ、ARD)。最小二乗、分位点損失、RANSAC、Theil-Sen。直交マッチング追跡、LARS とそれによる lasso、それらの交差検証と情報量規準による選択。 |
| `scm2cpp-learn/src/scm2cpp_learn/_logistic.py`, `_glm.py`, `_svm.py`, `_sgd.py` | L-BFGS、liblinear の手順、優関数によるロジスティック回帰。Poisson、Gamma、Tweedie、Huber の損失。liblinear の線形 SVM と、カーネル行列全体の上の libsvm。確率的勾配降下。 |
| `scm2cpp-learn/src/scm2cpp_learn/_decomposition.py`, `_pls.py`, `_lda.py`, `_mixture.py`, `_graphical_lasso.py` | NMF(導出した `nmf-cd.scm`)、PCA、カーネル PCA、打ち切り SVD、因子分析、ICA。PLS と CCA。線形判別分析。混合ガウス。グラフィカル lasso。 |
| `scm2cpp-learn/src/scm2cpp_learn/_selection.py`, `_timeseries.py` | F 値、それによる選択と再帰的な消去。ラグの設計(`lag_moments`、`LagRidge`)と変化点(`Pelt`、`Binseg`)。 |
| `scm2cpp-learn/src/scm2cpp_learn/batch_capi.cu` | CUDA カーネル: `scm2cpp_cv_descend`(問題 1 つにブロック 1 つ、fold 索引 Gram; スレッド版フォールバック)、`scm2cpp_batch_descend`(問題 1 つにスレッド 1 本、比較用に残置)。 |
| `scm2cpp-learn/src/scm2cpp_learn/_generated/` | `lasso-cov.scm` の翻訳出力(`lasso_cov.cpp/.hpp`, `_capi.cpp`, `_loader.py`)、`lasso-design.scm` の `--derive --cublas` / `--derive --blas` / `--derive` の翻訳出力(`derived_cublas/`、`derived_blas/`、`derived_loops/`、それぞれの `_loader_derived_*.py`)、`svm-liblinear.scm` + `svm-smo.scm` + `logistic-l1.scm` + `svr-liblinear.scm` + `ransac.scm` + `sgd.scm` + `lars.scm` + `svm-l1.scm` + `theilsen.scm` を 1 つにした翻訳出力(`classifiers.cpp/.hpp`、`_capi.cpp`、`_loader_classifiers.py`)、`nmf-cd.scm` の `--derive --cublas` / `--derive --blas` / `--derive` の翻訳出力(`nmf_cublas/`、`nmf_blas/`、`nmf_loops/`、それぞれの `_loader_nmf_*.py`)、`graphical-lasso.scm` + `omp.scm` + `lbfgs-objectives.scm` + `gmm.scm` + `fastica.scm` + `pca.scm` + `ard.scm` + `fscore.scm` + `rfe.scm` + `gram.scm` + `ridge-gcv.scm` + `kernel-pca.scm` + `lda.scm` + `truncated-svd.scm` + `pls.scm` + `fa.scm` + `linreg.scm` + `sparse.scm` + `quantile.scm` の `--blas` / 普通の翻訳出力(`gramops_blas/`、`gramops_loops/`)、`fscore.scm` + `rfe.scm` + `pca.scm` + `gram.scm` の `--cublas` の翻訳出力(`accel_cublas/`)、`fastica.scm` + `gmm.scm` + `lbfgs-objectives.scm` の `--cuda` の翻訳出力(`gpu_cuda/`、nvcc で `libscm2cpp_gpu.so` に)、`lag-gram.scm` の `--derive` の翻訳出力(`lagops.cpp/.hpp`, `lagops_capi.cpp`, `_loader_lagops.py`)、`changepoint.scm` の `-I y,r` の翻訳出力(`changepoint.cpp/.hpp`, `changepoint_capi.cpp`, `_loader_changepoint.py`)、`scm2cpp.hpp`・`scm2cpp-blas.hpp`・`scm2cpp-loops.hpp`・`scm2cpp-cublas.hpp`・`scm2cpp-cuda.hpp` の写し; pip に Racket が要らないようコミット済み。`regenerate.sh` が更新。 |
| `scm2cpp-learn/src/scm2cpp_learn/_libfind.py` | ビルド済み共有ライブラリを探し C の入口を名前で束縛; `derived_backend()` がどちらの導出版が入ったかを返す。 |
| `scm2cpp-learn/src/scm2cpp_learn/_compat.py` | scikit-learn のインタフェース(scikit-learn は任意): `BaseEstimator` と mixin(scikit-learn のもの、なければ numpy だけの代替)、入力の検査 `fit_xy` / `fit_x` / `pred_x`(素の float64・C 順の配列は直接の経路、それ以外は scikit-learn の `validate_data`)、タグ(`Tagged`)。 |
| `scm2cpp-lasso/` | 0.17.0 まで使っていた名前の中継パッケージ: `pyproject.toml`(`scm2cpp-learn` に依存)、`src/scm2cpp_lasso/__init__.py`(DeprecationWarning を出し、`sys.modules` の自分の位置に `scm2cpp_learn` を置く)、新しい名前を案内する README。 |
| `scm2cpp-learn/setup.py`, `pyproject.toml` | C++(導出カーネルは、CUDA ツールキットがあれば cuBLAS 版、CBLAS がコンパイル・リンクできれば BLAS 版、なければループ版)と、nvcc が PATH にあれば `batch_capi.cu` をビルド。 |
| `scm2cpp-learn/check-wheel.py` | wheel の簡易検査(cibuildwheel の検査コマンド): ライブラリが読み込め、lasso のパス 2 つ、L-BFGS ロジスティック回帰、PCA、カーネル SVM、`LagRidge` が小さな問題で scikit-learn と一致し、`Pelt` と `Binseg` が numpy で書き下した探索と一致する。 |
| `scm2cpp-learn/check-gpu.py` | 全 GPU 経路をその CPU 経路と突き合わせ、1e-12 での一致を期待。 |
| `scm2cpp-learn/check-classifiers.py` | `LinearSVM`、`KernelSVM`、`LinearSVR`、`KernelSVR`、`L1LogisticRegression` を `LinearSVC`、`SVC`、`LinearSVR`、`SVR`、`LogisticRegression` と比べる: 目的関数、予測の一致、時間。パッケージ README の分類器の表。 |
| `scm2cpp-learn/check-derived.py` | `DerivedLasso` を `CovLasso` と sklearn に、縦長と横長の設計で突き合わせ、呼び出し全体の時間も出す。 |
| `scm2cpp-learn/check-sklearn.py` | 全推定器に scikit-learn の `check_estimator` をかける。1 推定器 1 プロセス、想定内の失敗とその理由つき。 |
| `scm2cpp-learn/README.md`, `README.ja.md` | パッケージ自身の文書と表。 |
| `scm2cpp-tfs/` | 移動平均(TFS)カーネル用の同じ配置: `_generated/` 下に `autocov`, `levinson`, `rolling_minmax`, `rolling_sums`, `tfs_predict`, `lasso_cov`; `__init__.py` に `TemporalLasso`(`bootstrap_windows` 付き)、`TemporalRidge`, `TemporalAR`, `TemporalLogistic`, `TemporalGroupLasso` とその土台の `CovRidge`/`CovGroupLasso`; `examples/pandas_demo.py`; `check-tfs.py`(パッケージが入っている環境で動かす検査。すべての答えを、numpy で書き下した設計行列・窓・和と比べる)。 |

## 8. 文書とメタデータ

| ファイル | 役割 |
|---|---|
| `README.md`, `README.ja.md` | プロジェクト: 何をするか、表、旗、subset。 |
| `CLAUDE.md` | パイプラインの順序、コミットの規則、翻訳向け Scheme を書くときの subset。公開。 |
| `CHANGES.ja.md` | 番号付き変更記録(日本語。`*.ja.md`、`README.zh.md` と並ぶ非 ASCII ファイル)。 |
| `README.zh.md` | README の冒頭の中国語版(表、scikit-learn の推定器の置き換え、インストール、sklearnex、最初の例)。詳細は英語の `docs/` にリンクする。 |
| `docs/lasso.md`、`docs/benchmarks.md`、`docs/translator.md`(と `.ja.md`) | README のリンク先: lasso の詳細、推定器ごとの scikit-learn との比較(README の要約の元の表)、翻訳器そのもの(導入、コマンドラインとオプション、部分集合、テスト、Typed Racket による検査、ランタイムヘッダ)。 |
| `docs/failed-approaches.md`(と `.ja.md`) | 試して捨てたやり方(結果、負けた理由、代わりに採ったもの、CHANGES.ja.md の節)と、今も負けている場合。もう一度試す前に読む。 |
| `DERIVATION.md`, `DERIVATION.ja.md` | `DerivedLasso` の導出: `lasso-design.scm` の `--derive --blas` のログに出る規則を発火順に、コードへの固定リンクと、そこで何をするかの解説付きで。 |
| `CONTRIBUTING.md` | 翻訳失敗の報告の仕方; 貢献に必要なもの。 |
| `scribblings/scm2cpp.scrbl` | Racket インターフェースの手引き; 例はビルド時に走る(`doc-unit`)。 |
| `joss/paper.md`, `paper.ja.md`, `paper.bib` | JOSS 論文草稿。 |
| `CITATION.cff`, `LICENSE`, `NOTICE` | 引用メタデータ、ライセンス、第三者表示(Schlep、SLIB、On Lisp、rkanren)。 |
| `.gitignore` | ソース横の生成 `*.cpp/*.hpp`、ビルド産物、venv。 |

## 9. 同梱および外部依存

| 何 | どこ | なぜ |
|---|---|---|
| rkanren | `vendor/rkanren/` | 再帰的 miniKanren 核上の cKanren 制約枠組; relational 推論器と `rel-util.scm` が `nullo`/`never-pairo` を必要とし、カタログの `cKanren` にはない。`raco link --user vendor/rkanren` か `PLTCOLLECTS=$PWD/vendor:`。 |
| Boost | システム | 完全ランタイムの `boost::function`, `boost::optional`, `boost::array`; 最小ランタイムは不要。 |
| astyle | システム、任意 | 生成コードの整形; なければ 1 行だがコンパイルは通る。 |
| cblas / OpenBLAS、CUDA + cuBLAS | システム、任意 | `--blas` / `--cublas` と対応する suite ラウンド。 |
| numpy, scikit-learn(celer, skglm, cuML は任意) | Python venv | パッケージとベンチマーク; sklearn が参照。 |

## 10. 変更はどこに置くか

- 新しい subset 機能: `probe/` にケース、`CASES=` に 1 行(カーネルなら回を並べた `kernel` の行)、
  `scm2cpp-match.scm` に出力、`type-infer-hm.scm` に型付け(relational
  経路も追従させるなら `type-infer-rel.scm` に節)。
- C++ では意味が変わる形: `rewrite-cxx.scm` の `same-in-cxx` に 1 パス、その
  `module+ test` に検査、`probe/patterns-*.scm` にケース。そこでの表は綴りではなく
  記号そのもので引く(`scope.scm`)。
- 型なしでプログラムの文面から答えられる問い(関数がどの仮引数に書くか、
  どの 2 つが同じベクタか): `write-analysis.scm`、`vector-flow.scm`(どの名前が同じベクタか)、
  `loop-dependence.scm`(ループを並列にしてよいか)、`held-vectors.scm`(写しが元と区別できるか)の
  どれかに置き、
  その `module+ test` に検査を足す。出力器はそこに尋ね、プログラムを歩き直さない。
- 新しい書き換え: `scm2cpp-match.scm` の `derive-source-maybe` の隣に
  `-maybe` 関数、`scm2cpp-file.scm` に環境変数を立てる旗、`--plain` の
  消去リストにその変数、`run-tests.sh` に載せる `test-*.rkt` 単体検査。
- BLAS の新しい積形: `array-macros.scm` の `walk` に節、導出が書くなら
  `rewrite-products.scm` に fold パターン、`bindings/` の各ファイルに `defop`、
  `bindings/product-models.scm` にモデル、`probe/matmul.scm` にケース。
- Python 向けの新カーネル: `examples/kernel-only/` に `.scm`、
  `regenerate.sh` の `unit` の行でパッケージの `_generated/` に `-M` 出力、
  系統ごとのモジュール(`_linear.py`、`_svm.py` など)に推定器、`__init__.py` にその名前、
  GPU 経路があれば `check-gpu.py` に 1 行。
- provide された Racket 関数の変更: `scribblings/scm2cpp.scrbl` の
  `@defproc` 例。
- モジュールの追加・改名、`require` の変更: ここと `FILES.md` の行
  (`test-files-doc.rkt` が落ちる)。
- 翻訳器を変えたあとは、suite のほかに `racket tools/random-programs.rkt 1-100`、依存判定を
  変えたあとは `racket tools/random-loops.rkt 1-9000`。見つかったものは `probe/` のケースか
  `module+ test` の検査にする。
