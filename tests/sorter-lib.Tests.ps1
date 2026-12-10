# Pester 3 で動かす: Invoke-Pester tests
. (Join-Path $PSScriptRoot '..\sorter\sorter-lib.ps1')

Describe 'Get-Semester' {
    It '4月は春'   { Get-Semester ([datetime]'2026-04-01') | Should Be '2026春' }
    It '9月は春'   { Get-Semester ([datetime]'2026-09-30') | Should Be '2026春' }
    It '10月は秋'  { Get-Semester ([datetime]'2026-10-01') | Should Be '2026秋' }
    It '12月は秋'  { Get-Semester ([datetime]'2026-12-11') | Should Be '2026秋' }
    It '1月は前の年の秋' { Get-Semester ([datetime]'2027-01-15') | Should Be '2026秋' }
    It '3月は前の年の秋' { Get-Semester ([datetime]'2027-03-31') | Should Be '2026秋' }
}

Describe 'Get-SourceKey' {
    $dl = 'C:\Users\someone\Downloads'

    It 'manaba の仕分け待ちフォルダからコース番号と授業名を取る' {
        $r = Get-SourceKey "$dl\_授業資料_仕分け待ち\manaba_1234567_計算機科学\note1.pdf" $dl ''
        $r.Key | Should Be 'manaba:1234567'
        $r.Label | Should Be '計算機科学'
        $r.Kind | Should Be 'manaba'
    }
    It '仕分け待ちのファイル名の印からコース番号と授業名を取り、元の名前に戻す' {
        $r = Get-SourceKey "$dl\_授業資料_仕分け待ち\[manaba_7654321_ネットワーク科学] L7 (1).pdf" $dl ''
        $r.Key | Should Be 'manaba:7654321'
        $r.Label | Should Be 'ネットワーク科学'
        $r.Name | Should Be 'L7 (1).pdf'
    }
    It '授業名の無い印でも番号は取れる' {
        $r = Get-SourceKey "$dl\_授業資料_仕分け待ち\[manaba_42] a.pdf" $dl ''
        $r.Key | Should Be 'manaba:42'
        $r.Name | Should Be 'a.pdf'
    }
    It '授業名が無い manaba フォルダでも番号は取れる' {
        (Get-SourceKey "$dl\_授業資料_仕分け待ち\manaba_42\a.pdf" $dl '').Key | Should Be 'manaba:42'
    }
    It '仕分け待ちの直下のファイルは対象外' {
        Get-SourceKey "$dl\_授業資料_仕分け待ち\a.pdf" $dl '' | Should Be $null
    }
    It 'SharePoint の HostUrl からサイト名を取る' {
        $zone = "[ZoneTransfer]`r`nZoneId=3`r`nReferrerUrl=https://teams.microsoft.com/`r`nHostUrl=https://o365tsukuba.sharepoint.com/sites/AB12345__2026XY-group/_layouts/15/download.aspx?UniqueId=abc"
        $r = Get-SourceKey "$dl\資料.pdf" $dl $zone
        $r.Key | Should Be 'sp:AB12345__2026XY-group'
        $r.Kind | Should Be 'teams'
    }
    It 'PowerPoint for the web の二重エンコードされた WOPISrc からサイト名を取る' {
        $zone = "[ZoneTransfer]`r`nZoneId=3`r`nReferrerUrl=https://jpc-powerpoint.officeapps.live.com/`r`nHostUrl=https://jpc-powerpoint.officeapps.live.com/pods/PodHandler.ashx?action=DownloadCopy&fn=%E7%AC%AC3.pptx&WOPISrc=https%253a%252f%252fo365tsukuba.sharepoint.com%252fsites%252fCD67890__2026AB-group%252f_vti_bin%252fwopi.ashx%252ffiles%252fdeadbeef"
        (Get-SourceKey "$dl\第3回.pptx" $dl $zone).Key | Should Be 'sp:CD67890__2026AB-group'
    }
    It 'manaba の記録だけ（コース番号なし）は対象外' {
        Get-SourceKey "$dl\note.pdf" $dl "[ZoneTransfer]`r`nZoneId=3`r`nHostUrl=https://manaba.tsukuba.ac.jp/" | Should Be $null
    }
    It 'ほかのサイトや別の SharePoint は対象外' {
        Get-SourceKey "$dl\x.pdf" $dl "[ZoneTransfer]`r`nHostUrl=https://www.dropbox.com/s/abc/x.pdf" | Should Be $null
        Get-SourceKey "$dl\x.pdf" $dl "[ZoneTransfer]`r`nHostUrl=https://contoso.sharepoint.com/sites/foo/x.pdf" | Should Be $null
    }
    It '記録が無いファイルは対象外' {
        Get-SourceKey "$dl\x.pdf" $dl '' | Should Be $null
    }
}

Describe 'Get-UniquePath' {
    $dir = Join-Path $env:TEMP ('cfs-test-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $dir | Out-Null

    It '同名が無ければそのまま' { Get-UniquePath $dir 'a.pdf' | Should Be (Join-Path $dir 'a.pdf') }
    It '同名があれば (2)、(3) を付ける' {
        Set-Content -LiteralPath (Join-Path $dir 'a.pdf') -Value 1
        Get-UniquePath $dir 'a.pdf' | Should Be (Join-Path $dir 'a (2).pdf')
        Set-Content -LiteralPath (Join-Path $dir 'a (2).pdf') -Value 1
        Get-UniquePath $dir 'a.pdf' | Should Be (Join-Path $dir 'a (3).pdf')
    }
    Remove-Item -LiteralPath $dir -Recurse -Force
}

Describe 'Test-RelativeFolder' {
    It '学期\科目 はよい'      { Test-RelativeFolder '2026秋\compsci' | Should Be $true }
    It '空はだめ'              { Test-RelativeFolder '' | Should Be $false }
    It '.. を含むとだめ'       { Test-RelativeFolder '2026秋\..\..\x' | Should Be $false }
    It '絶対パスはだめ'        { Test-RelativeFolder 'C:\x' | Should Be $false }
    It '使えない文字はだめ'    { Test-RelativeFolder '2026秋\a?b' | Should Be $false }
    It '空の区切りはだめ'      { Test-RelativeFolder '2026秋\\x' | Should Be $false }
}

Describe 'Find-BestFolder' {
    $folders = @('2026秋\compsci', '2026秋\データ解析', '2026秋\ネットワーク科学', '2026秋\経営_機械学習', '2025秋\データサイエンス', '2025秋\英語', '2026秋\英語')
    It '同じ名前を選ぶ' { Find-BestFolder 'ネットワーク科学' $folders '2026秋' | Should Be '2026秋\ネットワーク科学' }
    It '空白や記号の違いは無視する' { Find-BestFolder 'ネットワーク 科学' $folders '2026秋' | Should Be '2026秋\ネットワーク科学' }
    It '授業名が科目名を含むとき' { Find-BestFolder 'データ解析 (2026秋AB)' $folders '2026秋' | Should Be '2026秋\データ解析' }
    It '同じ名前が複数学期にあれば今の学期' { Find-BestFolder '英語' $folders '2026秋' | Should Be '2026秋\英語' }
    It '一部が共通（機械学習）' { Find-BestFolder '経営と機械学習' $folders '2026秋' | Should Be '2026秋\経営_機械学習' }
    It '全角英数も同じに扱う' { Find-BestFolder 'ＣＯＭＰＳＣＩ' $folders '2026秋' | Should Be '2026秋\compsci' }
    It '似ていなければ選ばない' { Find-BestFolder 'ZZ99999__2026XY-group' $folders '2026秋' | Should Be $null }
    It '授業名が無ければ選ばない' { Find-BestFolder '' $folders '2026秋' | Should Be $null }
}

Describe '対応表と一覧' {
    $root = Join-Path $env:TEMP ('cfs-test-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path "$root\2025秋\英語", "$root\2026秋\compsci", "$root\2026秋\データ解析", "$root\2026春\離散数学", "$root\_設定" | Out-Null

    It '今の学期の科目が先頭、_ で始まるフォルダは除く' {
        $list = Get-CourseFolders $root '2026秋'
        $list[0] | Should Be '2026秋\compsci'
        $list[1] | Should Be '2026秋\データ解析'
        $list -contains '2026春\離散数学' | Should Be $true
        ($list | Where-Object { $_ -like '_*' }).Count | Should Be 0
    }
    It '対応表を保存して読み直せる（日本語を含む）' {
        $p = Join-Path $root 'mapping.json'
        Save-Mapping $p @{ 'manaba:1' = '2026秋\compsci'; 'sp:X-group' = '2026秋\データ解析' }
        $m = Read-Mapping $p
        $m['manaba:1'] | Should Be '2026秋\compsci'
        $m['sp:X-group'] | Should Be '2026秋\データ解析'
    }
    It '対応表が無ければ空' { (Read-Mapping (Join-Path $root 'none.json')).Count | Should Be 0 }
    It '新しいフォルダ名の初期値から使えない文字を除く' {
        Get-DefaultFolderName 'データ解析: 演習/2' '2026秋' | Should Be '2026秋\データ解析 演習 2'
        Get-DefaultFolderName '' '2026秋' | Should Be '2026秋\新しい科目'
    }
    Remove-Item -LiteralPath $root -Recurse -Force
}
