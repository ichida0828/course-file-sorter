# 授業資料の振り分けで使う関数（画面や常駐の処理を含まない部分。テストから読み込む）

$script:StagingName = '_授業資料_仕分け待ち'
$script:IgnoreValue = '*ignore*'

# 学期名: 4〜9月 → <年>春、10〜3月 → <年度>秋（1〜3月は前の年の秋）
function Get-Semester([datetime]$Date = (Get-Date)) {
    if ($Date.Month -ge 4 -and $Date.Month -le 9) { return "$($Date.Year)春" }
    if ($Date.Month -ge 10) { return "$($Date.Year)秋" }
    return "$($Date.Year - 1)秋"
}

# Zone.Identifier（Windows が付けるダウンロード元の記録）の本文を読む。無ければ空文字
function Get-ZoneText([string]$Path) {
    try { return (Get-Content -LiteralPath $Path -Stream Zone.Identifier -Raw -ErrorAction Stop) } catch { return '' }
}

# URL エンコードを、変わらなくなるまで（最大4回）ほどく。WOPISrc は二重にエンコードされている
function ConvertFrom-UrlEncodingDeep([string]$Text) {
    for ($i = 0; $i -lt 4; $i++) {
        $next = [System.Uri]::UnescapeDataString($Text)
        if ($next -eq $Text) { break }
        $Text = $next
    }
    return $Text
}

# ファイルの「出どころ」を見分ける。対象外なら $null
#   manaba : 拡張機能が保存する _授業資料_仕分け待ち\[manaba_<番号>_<授業名>] <元の名前> → Key = manaba:<番号>
#            （前の版の _授業資料_仕分け待ち\manaba_<番号>_<授業名>\<元の名前> も読める）
#   Teams  : Zone.Identifier の URL に o365tsukuba.sharepoint.com/sites/<名前> → Key = sp:<名前>
# 戻り値の Name は移した先で使う名前（manaba の印を外したもの）
function Get-SourceKey([string]$Path, [string]$DownloadsDir, [string]$ZoneText) {
    $root = $DownloadsDir.TrimEnd('\') + '\'
    $name = [System.IO.Path]::GetFileName($Path)
    if ($Path.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
        $parts = $Path.Substring($root.Length).Split('\')
        if ($parts.Count -eq 2 -and $parts[0] -eq $script:StagingName -and $name -match '^\[manaba_(\d+)(?:_([^\]]*))?\] ?(.+)$') {
            return @{ Key = "manaba:$($Matches[1])"; Label = "$($Matches[2])"; Kind = 'manaba'; Name = $Matches[3] }
        }
        if ($parts.Count -ge 3 -and $parts[0] -eq $script:StagingName -and $parts[1] -match '^manaba_(\d+)(?:_(.*))?$') {
            return @{ Key = "manaba:$($Matches[1])"; Label = "$($Matches[2])"; Kind = 'manaba'; Name = $name }
        }
    }
    if ($ZoneText) {
        foreach ($line in ($ZoneText -split "`r?`n")) {
            if ($line -notmatch '^(HostUrl|ReferrerUrl)=(.*)$') { continue }
            $url = ConvertFrom-UrlEncodingDeep $Matches[2].Trim()
            if ($url -match 'o365tsukuba\.sharepoint\.com/sites/([^/?&#\s]+)') {
                $site = $Matches[1]
                return @{ Key = "sp:$site"; Label = $site; Kind = 'teams'; Name = $name }
            }
        }
    }
    return $null
}

# 同じ名前があれば「名前 (2).拡張子」「名前 (3).拡張子」…にする（上書きしない）
function Get-UniquePath([string]$Dir, [string]$Name) {
    $path = Join-Path $Dir $Name
    if (-not (Test-Path -LiteralPath $path)) { return $path }
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($Name)
    $ext = [System.IO.Path]::GetExtension($Name)
    for ($n = 2; ; $n++) {
        $path = Join-Path $Dir "$stem ($n)$ext"
        if (-not (Test-Path -LiteralPath $path)) { return $path }
    }
}

# 授業資料フォルダからの相対パス（例: 2026秋\compsci）として使えるか
function Test-RelativeFolder([string]$Rel) {
    if ([string]::IsNullOrWhiteSpace($Rel)) { return $false }
    if ([System.IO.Path]::IsPathRooted($Rel) -or $Rel.Contains('/')) { return $false }
    $bad = [System.IO.Path]::GetInvalidFileNameChars()
    foreach ($seg in $Rel.Split('\')) {
        if ($seg.Trim() -eq '' -or $seg -eq '.' -or $seg -eq '..') { return $false }
        if ($seg.IndexOfAny($bad) -ge 0) { return $false }
        if ($seg.EndsWith('.') -or $seg.EndsWith(' ')) { return $false }
    }
    return $true
}

# 授業資料の中の「学期\科目」フォルダを一覧する。今の学期を先頭に、あとは新しい学期から
function Get-CourseFolders([string]$MaterialsDir, [string]$CurrentSemester) {
    if (-not (Test-Path -LiteralPath $MaterialsDir)) { return @() }
    $list = @()
    $sems = Get-ChildItem -LiteralPath $MaterialsDir -Directory | Where-Object { $_.Name -notlike '_*' } | Sort-Object Name -Descending
    $sems = @($sems | Where-Object { $_.Name -eq $CurrentSemester }) + @($sems | Where-Object { $_.Name -ne $CurrentSemester })
    foreach ($s in $sems) {
        foreach ($c in (Get-ChildItem -LiteralPath $s.FullName -Directory | Sort-Object Name)) { $list += "$($s.Name)\$($c.Name)" }
    }
    return $list
}

# 対応表（出どころ → 相対パス）を読む・書く。PowerShell 5.1 の ConvertFrom-Json は表にならないので詰め替える
function Read-Mapping([string]$Path) {
    $map = @{}
    if (Test-Path -LiteralPath $Path) {
        $obj = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($obj) { foreach ($p in $obj.PSObject.Properties) { $map[$p.Name] = [string]$p.Value } }
    }
    return $map
}

function Save-Mapping([string]$Path, [hashtable]$Map) {
    $ordered = [ordered]@{}
    foreach ($k in ($Map.Keys | Sort-Object)) { $ordered[$k] = $Map[$k] }
    $json = if ($ordered.Count) { [pscustomobject]$ordered | ConvertTo-Json } else { '{}' }
    $tmp = "$Path.tmp"
    [System.IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# 比べるための正規化: 小文字にし、空白・記号・全角半角の違いを除く
function ConvertTo-MatchKey([string]$Text) {
    if (-not $Text) { return '' }
    $t = $Text.Normalize([System.Text.NormalizationForm]::FormKC).ToLowerInvariant()
    return ($t -replace '[\s_\-・･()（）\[\]［］「」『』【】<>＜＞:：/／\\,，.．、。!！?？]', '')
}

# 2つの文字列の最長共通部分文字列の長さ
function Get-LongestCommonLength([string]$A, [string]$B) {
    if (-not $A -or -not $B) { return 0 }
    $best = 0
    $prev = New-Object int[] ($B.Length + 1)
    for ($i = 1; $i -le $A.Length; $i++) {
        $cur = New-Object int[] ($B.Length + 1)
        for ($j = 1; $j -le $B.Length; $j++) {
            if ($A[$i - 1] -eq $B[$j - 1]) { $cur[$j] = $prev[$j - 1] + 1; if ($cur[$j] -gt $best) { $best = $cur[$j] } }
        }
        $prev = $cur
    }
    return $best
}

# 授業名・チーム名にいちばん近い科目フォルダ（学期\科目）を選ぶ。近いものが無ければ $null
#   完全一致 > 一方が他方を含む > 共通部分が長い。同じ点なら今の学期を優先
function Find-BestFolder([string]$Label, [string[]]$Folders, [string]$Semester) {
    $key = ConvertTo-MatchKey $Label
    if (-not $key -or -not $Folders) { return $null }
    $bestRel = $null; $bestScore = 0
    foreach ($rel in $Folders) {
        $parts = $rel.Split('\')
        $name = ConvertTo-MatchKey $parts[-1]
        if (-not $name) { continue }
        if ($name -eq $key) { $score = 100 }
        elseif ($key.Contains($name) -or $name.Contains($key)) { $score = 70 + 20 * [Math]::Min($name.Length, $key.Length) / [Math]::Max($name.Length, $key.Length) }
        else {
            $lcs = Get-LongestCommonLength $key $name
            $score = if ($lcs -ge 2) { 60 * $lcs / [Math]::Max($name.Length, $key.Length) } else { 0 }
        }
        if ($parts[0] -eq $Semester) { $score += 5 }
        if ($score -gt $bestScore) { $bestScore = $score; $bestRel = $rel }
    }
    if ($bestScore -ge 35) { return $bestRel }
    return $null
}

# 新しい科目フォルダ名の初期値（授業名・チーム名から、使えない文字を除く）
function Get-DefaultFolderName([string]$Label, [string]$Semester) {
    $name = ($Label -replace '[\\/:*?"<>|]', ' ' -replace '\s+', ' ').Trim().TrimEnd('.')
    if ($name.Length -gt 40) { $name = $name.Substring(0, 40).Trim() }
    if (-not $name) { $name = '新しい科目' }
    return "$Semester\$name"
}
