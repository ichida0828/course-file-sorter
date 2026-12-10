# 選択画面と通知を、ファイルを動かさずに表示して確かめる（見た目の確認用）
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\preview-ui.ps1 -Label ネットワーク科学
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\preview-ui.ps1 -Toast
param(
    [string]$Label = 'ネットワーク科学',
    [string]$MaterialsDir = (Join-Path $env:USERPROFILE 'OneDrive - 筑波大学\授業資料'),
    [switch]$Toast
)
. (Join-Path $PSScriptRoot '..\sorter\sorter-lib.ps1')
. (Join-Path $PSScriptRoot '..\sorter\sorter-ui.ps1')

$sem = Get-Semester
if ($Toast) {
    $folders = Get-CourseFolders $MaterialsDir $sem
    $rel = Find-BestFolder $Label $folders $sem
    if (-not $rel) { $rel = $folders[0] }
    $file = Get-ChildItem -LiteralPath (Join-Path $MaterialsDir $rel) -File | Select-Object -First 1
    Show-MovedToast $file.FullName $rel
    "通知を出しました: $($file.Name) / $rel"
    return
}
$info = @{ Key = 'manaba:1234567'; Label = $Label; Kind = 'manaba'; Name = '20261214_NetworkScience_L8.pdf' }
$folders = Get-CourseFolders $MaterialsDir $sem
$suggested = Find-BestFolder $Label $folders $sem
$r = Show-CourseDialog $info.Name $info $folders (Get-DefaultFolderName $Label $sem) $sem $suggested
"結果: $($r.Action) $($r.Rel)（おすすめ: $suggested）"
