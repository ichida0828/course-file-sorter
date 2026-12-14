# course-file-sorter

ダウンロードした授業資料を、OneDrive の `授業資料\<学期>\<科目>` へ自動で移す Windows 用の小さな仕組み。

大学の授業資料は manaba や Teams から毎週いくつも落ちてきて、そのたびに科目のフォルダへ手で移すのが手間でした。その手間をなくすために作りました。

<img src="docs/demo/before-after.png" alt="振り分ける前と後の図。左はダウンロードの仕分け待ちフォルダに、授業名の印が付いた資料がたまっている。右は授業資料の学期フォルダの中で、科目ごとのフォルダに印を外した名前で資料が入り、移したことを知らせる通知が出ている" width="880">

> **図についての注意**
> - ここにあるのは主な動きの一部で、すべての機能ではありません。ほかにできることは下の「できること」と「仕組みの詳細」にまとめています。
> - 実際の画面のスクリーンショットではなく、フォルダの形・印の付け方・通知の文言をもとに描いたイメージです。エクスプローラーの見た目は簡単にしています。
> - ファイル名・科目名・コース番号はすべて架空のものです。

## できること

- manaba・Teams（SharePoint）から落とした資料を、出どころを見分けて科目のフォルダへ自動で移す
- 初めての授業のときだけ選択画面で科目を選ぶ（授業名に近いフォルダを「おすすめ」として選んでおく）。次からは自動
- 移したら通知を出す。上書きはせず、判断できないファイルはダウンロードに残す

## 技術構成

- **ブラウザー拡張機能**（Manifest V3、Brave / Chrome）: manaba のページから授業を読み取り、保存するファイル名に印を付ける
- **振り分け役**（PowerShell、ログオン中に常駐）: ダウンロードを見張り、出どころと科目の対応表で移す。選択画面は WPF
- **テスト**: Pester

## 仕組みの詳細

- **manaba**: ブラウザー（Brave / Chrome）の拡張機能が、manaba からのダウンロードを
  `ダウンロード\_授業資料_仕分け待ち\[manaba_<コース番号>_<授業名>] <元の名前>` として保存する。
  コース番号と授業名は、manaba のページ内の授業名リンクから読み取る。振り分け役は移すときにこの印を外す。
  （Windows が残すダウンロード元の記録には `https://manaba.tsukuba.ac.jp/` しか残らず、資料の URL にもコース番号が入らないため）
  仕分け待ちのフォルダは振り分け役が常に用意しておく（Brave が保存場所を聞く設定でも開けるように）。
- **Teams / SharePoint**: Windows が残すダウンロード元の記録（Zone.Identifier）のサイト名（例: `sites/AB12345__2026XY-group`）で見分ける。
- PC 側の振り分け役（PowerShell）がログオン中ずっと動き、出どころと科目フォルダの対応表を見て移す。
  初めての出どころのときは選択画面が出る。一度選べば、次からは自動。
  選択画面は Windows のライト／ダークとアクセント色に合わせて表示し、授業名に近い科目フォルダを「おすすめ」として最初から選んでおく。
  一覧は今の学期だけを出し、検索欄で絞り込める。
- 移したときは右下に通知を出す（押すとフォルダ、ボタンでファイルを開ける）。通知が要らなければ `-NoToast` を付けて起動する。
- それ以外のファイル、選択画面で「今回は移さない」を選んだファイルは、ダウンロードに残す。
- 振り分け役が動き出す前からダウンロードにあったファイルには触らない。同名のファイルがあるときは ` (2)` を付ける（上書きしない）。

## 構成

| パス | 中身 |
|---|---|
| `extension/` | manaba 用の拡張機能（Manifest V3。権限は downloads・tabs、manaba のサイトだけ） |
| `sorter/course-file-sorter.ps1` | 振り分け役（見張り） |
| `sorter/sorter-lib.ps1` | 振り分けの判断に使う関数（テスト対象） |
| `sorter/sorter-ui.ps1` | 選択画面（WPF）と、移したときの通知 |
| `sorter/install-task.ps1` | タスクスケジューラへの登録・削除 |
| `tests/` | Pester のテスト |

## セットアップ

1. 拡張機能を入れる（Brave の場合）
   1. `brave://extensions` を開き、右上の「デベロッパーモード」をオンにする。
   2. 「パッケージ化されていない拡張機能を読み込む」で `extension` フォルダを選ぶ。
   3. コードを更新したら、同じ画面で拡張機能の再読み込みボタンを押す。
2. 振り分け役を登録する（管理者権限は不要）

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File sorter\install-task.ps1
   ```

   スクリプトは `%LOCALAPPDATA%\CourseFileSorter` にコピーされ、タスク「Course file sorter」としてログオン時に起動する。
   コードを更新したら、もう一度実行すると入れ替わる。消すときは `-Uninstall` を付ける。

## 設定と記録

`%LOCALAPPDATA%\CourseFileSorter\` に置く（登録し直しても消えない）。

- `mapping.json`: 出どころ → 授業資料からの相対パス。例:
  ```json
  { "manaba:1234567": "2026秋\\compsci", "sp:AB12345__2026XY-group": "2026秋\\データ解析" }
  ```
  値が `*ignore*` の出どころは移さない。手で直してもよい（次のファイルから反映）。
- `log.txt`: 移したファイル・残したファイルとその理由。

学期は日付で決める（4〜9月は `<年>春`、10〜3月は `<年度>秋`）。選択画面の一覧で今の学期が先頭になり、新しい科目フォルダの初期値にも使う。

授業資料フォルダの場所を変えたいときは、`course-file-sorter.ps1` を `-MaterialsDir <パス>` 付きで起動する（`install-task.ps1` の引数を直す）。

## テスト

```powershell
Invoke-Pester tests
```

画面の見た目は、ファイルを動かさずに確かめられる:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\preview-ui.ps1 -Label ネットワーク科学   # 選択画面
powershell -NoProfile -ExecutionPolicy Bypass -File tests\preview-ui.ps1 -Toast                     # 通知
```

Windows PowerShell 5.1 と Pester 3 で確認している。スクリプトは UTF-8（BOM 付き）で保存する（PowerShell 5.1 が日本語を正しく読むため）。

## ライセンス

MIT License（[LICENSE](LICENSE)）
