# course-file-sorter の開発

概要は [README](../README.md)、使い方は [使い方と仕組み](usage.md) を見てください。

## 構成

| パス | 中身 |
|---|---|
| `extension/` | manaba 用の拡張機能（Manifest V3。権限は downloads・tabs、manaba のサイトだけ） |
| `sorter/course-file-sorter.ps1` | 振り分け役（見張り） |
| `sorter/sorter-lib.ps1` | 振り分けの判断に使う関数（テスト対象） |
| `sorter/sorter-ui.ps1` | 選択画面（WPF）と、移したときの通知 |
| `sorter/install-task.ps1` | タスクスケジューラへの登録・削除 |
| `tests/` | Pester のテスト |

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
