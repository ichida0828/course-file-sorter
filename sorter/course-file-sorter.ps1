# ダウンロードした授業資料を、OneDrive の授業資料\<学期>\<科目> へ自動で移す（ログオン中ずっと動く）。
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File course-file-sorter.ps1
#
# 見分け方（詳しくは README）:
#   - manaba : Brave の拡張機能が ダウンロード\_授業資料_仕分け待ち\manaba_<番号>_<授業名>\ に保存する
#   - Teams  : Windows が残すダウンロード元の記録（Zone.Identifier）の SharePoint サイト名
# 出どころと科目フォルダの対応は %LOCALAPPDATA%\CourseFileSorter\mapping.json に覚える。
# 初めての出どころは選択画面で聞く。どちらでもないファイルや、選ばなかったファイルはダウンロードに残す。

param(
    [string]$DownloadsDir = '',
    [string]$MaterialsDir = (Join-Path $env:USERPROFILE 'OneDrive - 筑波大学\授業資料'),
    [string]$DataDir = (Join-Path $env:LOCALAPPDATA 'CourseFileSorter'),
    [int]$IntervalSeconds = 2
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'sorter-lib.ps1')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

if (-not $DownloadsDir) {
    try {
        $DownloadsDir = Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders' '{374DE290-123F-4565-9164-39C4925E467B}'
    } catch { $DownloadsDir = Join-Path $env:USERPROFILE 'Downloads' }
}
$DownloadsDir = $DownloadsDir.TrimEnd('\')
$StagingDir = Join-Path $DownloadsDir $script:StagingName
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$MappingPath = Join-Path $DataDir 'mapping.json'
$LogPath = Join-Path $DataDir 'log.txt'

# 二重起動しない（同じ Downloads を見張る常駐役は1つだけ）
$mutexName = 'Local\CourseFileSorter_' + ([BitConverter]::ToString([System.Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($DownloadsDir.ToLower())))).Replace('-', '')
$mutex = New-Object System.Threading.Mutex($false, $mutexName)
if (-not $mutex.WaitOne(0)) { return }

function Write-Log([string]$Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Message
    [System.IO.File]::AppendAllText($LogPath, $line + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
}

# 初めての出どころのときに出す選択画面。戻り値 @{ Action = 'move' | 'skip' | 'ignore'; Rel = '学期\科目' }
function Show-CourseDialog([string]$FileName, [hashtable]$Info, [string[]]$Folders, [string]$DefaultNew) {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = '授業資料の振り分け'
    $form.Size = New-Object System.Drawing.Size(520, 520)
    $form.StartPosition = 'CenterScreen'
    $form.TopMost = $true
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.Font = New-Object System.Drawing.Font('Yu Gothic UI', 10)

    $source = if ($Info.Kind -eq 'manaba') {
        "manaba のコース $($Info.Key.Substring(7))" + $(if ($Info.Label) { "（$($Info.Label)）" } else { '' })
    } else { "Teams / SharePoint のサイト「$($Info.Label)」" }

    $label = New-Object System.Windows.Forms.Label
    $label.Location = New-Object System.Drawing.Point(12, 10)
    $label.Size = New-Object System.Drawing.Size(480, 70)
    $label.Text = "初めての出どころのファイルです。どの科目フォルダに入れますか？`r`n（次からは同じ出どころのファイルを自動でそこへ移します）`r`n`r`nファイル: $FileName`r`n出どころ: $source"
    $label.AutoSize = $false
    $label.Size = New-Object System.Drawing.Size(480, 100)
    $form.Controls.Add($label)

    $list = New-Object System.Windows.Forms.ListBox
    $list.Location = New-Object System.Drawing.Point(12, 115)
    $list.Size = New-Object System.Drawing.Size(480, 200)
    foreach ($f in $Folders) { [void]$list.Items.Add($f) }
    $form.Controls.Add($list)

    $btnMove = New-Object System.Windows.Forms.Button
    $btnMove.Text = '選んだフォルダへ入れる'
    $btnMove.Location = New-Object System.Drawing.Point(12, 322)
    $btnMove.Size = New-Object System.Drawing.Size(480, 32)
    $btnMove.Enabled = $false
    $form.Controls.Add($btnMove)
    $list.Add_SelectedIndexChanged({ $btnMove.Enabled = ($list.SelectedIndex -ge 0) })

    $newLabel = New-Object System.Windows.Forms.Label
    $newLabel.Text = '新しい科目フォルダ（学期\科目）:'
    $newLabel.Location = New-Object System.Drawing.Point(12, 365)
    $newLabel.AutoSize = $true
    $form.Controls.Add($newLabel)

    $text = New-Object System.Windows.Forms.TextBox
    $text.Text = $DefaultNew
    $text.Location = New-Object System.Drawing.Point(12, 388)
    $text.Size = New-Object System.Drawing.Size(330, 28)
    $form.Controls.Add($text)

    $btnNew = New-Object System.Windows.Forms.Button
    $btnNew.Text = '作って入れる'
    $btnNew.Location = New-Object System.Drawing.Point(350, 386)
    $btnNew.Size = New-Object System.Drawing.Size(142, 30)
    $form.Controls.Add($btnNew)

    $btnSkip = New-Object System.Windows.Forms.Button
    $btnSkip.Text = '今回は移さない'
    $btnSkip.Location = New-Object System.Drawing.Point(12, 432)
    $btnSkip.Size = New-Object System.Drawing.Size(230, 32)
    $form.Controls.Add($btnSkip)

    $btnIgnore = New-Object System.Windows.Forms.Button
    $btnIgnore.Text = 'この出どころは今後も移さない'
    $btnIgnore.Location = New-Object System.Drawing.Point(250, 432)
    $btnIgnore.Size = New-Object System.Drawing.Size(242, 32)
    $form.Controls.Add($btnIgnore)

    $result = @{ Action = 'skip'; Rel = '' }
    $btnMove.Add_Click({ $result.Action = 'move'; $result.Rel = [string]$list.SelectedItem; $form.Close() })
    $list.Add_DoubleClick({ if ($list.SelectedIndex -ge 0) { $result.Action = 'move'; $result.Rel = [string]$list.SelectedItem; $form.Close() } })
    $btnNew.Add_Click({
        $rel = $text.Text.Trim().Trim('\')
        if (-not (Test-RelativeFolder $rel)) {
            [void][System.Windows.Forms.MessageBox]::Show($form, '「2026秋\科目名」の形で、使えない文字（\ / : * ? " < > |）を除いて入力してください。', '授業資料の振り分け')
            return
        }
        $result.Action = 'move'; $result.Rel = $rel; $form.Close()
    })
    $btnSkip.Add_Click({ $form.Close() })
    $btnIgnore.Add_Click({ $result.Action = 'ignore'; $form.Close() })

    $form.Add_Shown({ $form.Activate() })
    [void]$form.ShowDialog()
    $form.Dispose()
    return $result
}

# 移さないファイル: 仕分け待ちの中にあればダウンロード直下に戻す。戻した先のパスを返す
function Restore-ToDownloads([string]$Path, [string]$Name = '') {
    if (-not $Path.StartsWith($StagingDir + '\', [System.StringComparison]::OrdinalIgnoreCase)) { return $Path }
    if (-not $Name) { $Name = [System.IO.Path]::GetFileName($Path) }
    $dest = Get-UniquePath $DownloadsDir $Name
    Move-Item -LiteralPath $Path -Destination $dest
    return $dest
}

# 仕分け待ちの中の空になったフォルダを消す（仕分け待ち自体は残す）
function Remove-EmptyStaging {
    # 仕分け待ちは常に用意しておく（Brave が保存場所を聞く設定のとき、無いフォルダは開けないため）
    if (-not (Test-Path -LiteralPath $StagingDir)) { New-Item -ItemType Directory -Force -Path $StagingDir | Out-Null; return }
    Get-ChildItem -LiteralPath $StagingDir -Directory | Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Force) } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
}

$handled = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

function Invoke-SortFile([string]$Path) {
    $name = [System.IO.Path]::GetFileName($Path)
    $info = Get-SourceKey $Path $DownloadsDir (Get-ZoneText $Path)
    if (-not $info) {
        # 対象外（manaba・Teams 以外）は何もしない。印の無いファイルが仕分け待ちにあれば（保存時に名前を変えたなど）ダウンロードに戻す
        if ($Path.StartsWith($StagingDir + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
            $kept = Restore-ToDownloads $Path $name; [void]$handled.Add($kept)
            Write-Log "残した（仕分け待ちにあったが印が無い）  $name"
        }
        return
    }
    $name = $info.Name   # manaba の印を外した名前

    $map = Read-Mapping $MappingPath
    $rel = $map[$info.Key]
    if (-not $rel) {
        if (-not (Test-Path -LiteralPath $MaterialsDir)) {
            $kept = Restore-ToDownloads $Path $name; [void]$handled.Add($kept)
            Write-Log "残した（授業資料フォルダが無い: $MaterialsDir）  $name  [$($info.Key)]"
            return
        }
        $sem = Get-Semester
        $answer = Show-CourseDialog $name $info (Get-CourseFolders $MaterialsDir $sem) (Get-DefaultFolderName $info.Label $sem)
        if (-not (Test-Path -LiteralPath $Path)) { return }  # 画面を出している間に消された・動かされた
        if ($answer.Action -eq 'move') {
            $rel = $answer.Rel
            $map = Read-Mapping $MappingPath
            $map[$info.Key] = $rel
            Save-Mapping $MappingPath $map
            Write-Log "対応を登録  [$($info.Key)] → $rel"
        } elseif ($answer.Action -eq 'ignore') {
            $map = Read-Mapping $MappingPath
            $map[$info.Key] = $script:IgnoreValue
            Save-Mapping $MappingPath $map
            Write-Log "今後は移さない出どころに登録  [$($info.Key)]"
            $rel = $script:IgnoreValue
        } else {
            $kept = Restore-ToDownloads $Path $name; [void]$handled.Add($kept)
            Write-Log "残した（今回は移さない）  $name  [$($info.Key)]"
            return
        }
    }

    if ($rel -eq $script:IgnoreValue) {
        $kept = Restore-ToDownloads $Path $name; [void]$handled.Add($kept)
        Write-Log "残した（移さない出どころ）  $name  [$($info.Key)]"
        return
    }
    if (-not (Test-RelativeFolder $rel)) {
        $kept = Restore-ToDownloads $Path $name; [void]$handled.Add($kept)
        Write-Log "残した（対応表の行き先が正しくない: $rel）  $name  [$($info.Key)]"
        return
    }
    $destDir = Join-Path $MaterialsDir $rel
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    $dest = Get-UniquePath $destDir $name
    Move-Item -LiteralPath $Path -Destination $dest
    Write-Log "移した  $name → $rel\$([System.IO.Path]::GetFileName($dest))  [$($info.Key)]"
}

# ダウンロード途中のファイル・一時ファイルは見ない
$skipExt = @('.crdownload', '.tmp', '.part', '.partial', '.download')
function Get-Candidates([datetime]$Since) {
    $files = @()
    if (Test-Path -LiteralPath $StagingDir) { $files += Get-ChildItem -LiteralPath $StagingDir -File -Recurse -ErrorAction SilentlyContinue }
    # ダウンロード直下は、常駐役が動き出してから増えたものだけ（前からあるファイルには触らない）
    $files += Get-ChildItem -LiteralPath $DownloadsDir -File -ErrorAction SilentlyContinue | Where-Object { $_.CreationTime -ge $Since }
    return $files | Where-Object { $skipExt -notcontains $_.Extension.ToLower() -and -not ($_.Attributes -band [IO.FileAttributes]::Hidden) }
}

function Test-Unlocked([string]$Path) {
    try { $s = [System.IO.File]::Open($Path, 'Open', 'Read', 'None'); $s.Close(); return $true } catch { return $false }
}

Write-Log "開始  ダウンロード: $DownloadsDir  授業資料: $MaterialsDir"
$since = Get-Date
$lastSize = @{}
while ($true) {
    try {
        foreach ($f in (Get-Candidates $since)) {
            $p = $f.FullName
            if ($handled.Contains($p)) { continue }
            # 大きさが前回と同じで、ほかのプログラムが開いていなければ、書き終わったとみなす
            if ($lastSize[$p] -ne $f.Length) { $lastSize[$p] = $f.Length; continue }
            if (-not (Test-Unlocked $p)) { continue }
            $lastSize.Remove($p)
            [void]$handled.Add($p)
            try { Invoke-SortFile $p } catch { Write-Log "失敗  $($f.Name): $($_.Exception.Message)" }
        }
        Remove-EmptyStaging
    } catch {
        Write-Log "見張りでエラー: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds $IntervalSeconds
}
