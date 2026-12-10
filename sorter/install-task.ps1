# 授業資料の振り分け役を、Windows のタスクスケジューラに登録する（ログオン時に起動し、ずっと動く）。
# 管理者権限は不要（自分のユーザーのタスクとして、ログオン中だけ動く）。
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File install-task.ps1             # 登録して、すぐ動かす
#   powershell -NoProfile -ExecutionPolicy Bypass -File install-task.ps1 -Uninstall  # 止めて、登録を消す
#
# スクリプトは %LOCALAPPDATA%\CourseFileSorter にコピーして、そこから動かす（リポジトリの場所に左右されないように）。
# 対応表 mapping.json と記録 log.txt も同じフォルダに置く（登録し直しても消えない）。

param([switch]$Uninstall)

$ErrorActionPreference = 'Stop'
$TaskName = 'Course file sorter'
$Dir = Join-Path $env:LOCALAPPDATA 'CourseFileSorter'
$Files = 'course-file-sorter.ps1', 'sorter-lib.ps1', 'sorter-ui.ps1'

# 動いている振り分け役を止める（登録し直す前・削除する前）
if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*course-file-sorter.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Output "タスク「$TaskName」を削除しました（$Dir の対応表と記録は残しています）"
    return
}

New-Item -ItemType Directory -Force -Path $Dir | Out-Null
foreach ($f in $Files) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination (Join-Path $Dir $f) -Force }

$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
$logon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
# conhost --headless で、黒い画面を出さずに PowerShell を動かす（選択画面は普通に出る）
$psArgs = '--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $Dir 'course-file-sorter.ps1')
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument $psArgs
# 時間制限なし・電池でも動く・止まったら1分後に起動し直す
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $logon -Settings $settings -Principal $principal `
    -Description 'ダウンロードした授業資料（manaba・Teams）を OneDrive の授業資料\<学期>\<科目> へ移す' -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName
Write-Output "タスク「$TaskName」を登録して、動かしました（ログオン時にも起動します）"
Write-Output "記録: $(Join-Path $Dir 'log.txt')"
