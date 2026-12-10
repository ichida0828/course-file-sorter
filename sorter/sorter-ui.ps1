# 授業資料の振り分けの画面まわり（選択画面と、移したときの通知）

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

if (-not ('CourseFileSorter.Dwm' -as [type])) {
    Add-Type -Namespace CourseFileSorter -Name Dwm -MemberDefinition @'
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
'@
}

# Windows の色の設定（ライト／ダーク、アクセント色）
function Get-ThemeColors {
    $dark = $false
    try { $dark = ((Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme') -eq 0) } catch {}
    $accent = '#0067C0'
    try {
        # AccentColor は ABGR の順
        $v = [uint32](Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\DWM' 'AccentColor')
        $accent = '#{0:X2}{1:X2}{2:X2}' -f ($v -band 0xFF), (($v -shr 8) -band 0xFF), (($v -shr 16) -band 0xFF)
    } catch {}
    if ($dark) {
        return @{ Dark = $true; Bg = '#202020'; Card = '#2B2B2B'; CardHover = '#323232'; Text = '#FFFFFF'; Sub = '#C5C5C5'; Border = '#3A3A3A'; Input = '#2D2D2D'; Accent = $accent; OnAccent = '#FFFFFF'; Selected = '#3A3A3A' }
    }
    return @{ Dark = $false; Bg = '#F3F3F3'; Card = '#FFFFFF'; CardHover = '#F7F7F7'; Text = '#1B1B1B'; Sub = '#5F5F5F'; Border = '#E0E0E0'; Input = '#FFFFFF'; Accent = $accent; OnAccent = '#FFFFFF'; Selected = '#EAF2FB' }
}

function ConvertTo-XmlText([string]$s) { return [System.Security.SecurityElement]::Escape($s) }

# 初めての出どころのときに出す選択画面。戻り値 @{ Action = 'move' | 'skip' | 'ignore'; Rel = '学期\科目' }
function Show-CourseDialog([string]$FileName, [hashtable]$Info, [string[]]$Folders, [string]$DefaultNew, [string]$Semester, [string]$Suggested) {
    $c = Get-ThemeColors
    $source = if ($Info.Kind -eq 'manaba') {
        if ($Info.Label) { "manaba ・ $($Info.Label)" } else { "manaba ・ コース $($Info.Key.Substring(7))" }
    } else { "Teams ・ $($Info.Label)" }

    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="授業資料の振り分け" Width="560" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterScreen" Topmost="True" Background="$($c.Bg)"
        FontFamily="Yu Gothic UI, Segoe UI" FontSize="14" Foreground="$($c.Text)"
        UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="$($c.Text)"/>
      <Setter Property="Background" Value="$($c.Card)"/>
      <Setter Property="BorderBrush" Value="$($c.Border)"/>
      <Setter Property="Padding" Value="16,7"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" CornerRadius="6" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.88"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.75"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="$($c.Accent)"/>
      <Setter Property="BorderBrush" Value="$($c.Accent)"/>
      <Setter Property="Foreground" Value="$($c.OnAccent)"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Link" TargetType="Button">
      <Setter Property="Foreground" Value="$($c.Sub)"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <TextBlock x:Name="t" Text="{TemplateBinding Content}" TextDecorations="Underline" VerticalAlignment="Center"/>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Foreground" Value="$($c.Accent)"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Input" TargetType="TextBox">
      <Setter Property="Foreground" Value="$($c.Text)"/>
      <Setter Property="CaretBrush" Value="$($c.Text)"/>
      <Setter Property="Background" Value="$($c.Input)"/>
      <Setter Property="BorderBrush" Value="$($c.Border)"/>
      <Setter Property="Padding" Value="8,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="b" CornerRadius="6" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1,1,1,2">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="$($c.Accent)"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" CornerRadius="6" Padding="10,7" Margin="0,1" Background="Transparent">
              <Grid>
                <Border x:Name="bar" Width="3" CornerRadius="2" HorizontalAlignment="Left" Margin="-8,3,0,3" Background="$($c.Accent)" Visibility="Collapsed"/>
                <ContentPresenter/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="$($c.CardHover)"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="b" Property="Background" Value="$($c.Selected)"/>
                <Setter TargetName="bar" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/>
      <Setter Property="MinWidth" Value="8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb>
                <Thumb>
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb">
                      <Border CornerRadius="3" Margin="2,2" Background="$($c.Sub)" Opacity="0.5"/>
                    </ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="$($c.Sub)"/>
      <Setter Property="FontSize" Value="12.5"/>
    </Style>
  </Window.Resources>

  <StackPanel Margin="24,18,24,18">
    <TextBlock Text="この資料はどの科目ですか？" FontSize="20" FontWeight="SemiBold"/>
    <TextBlock Margin="0,4,0,14" Foreground="$($c.Sub)" FontSize="12.5" TextWrapping="Wrap"
               Text="一度選ぶと、次からはこの授業の資料を自動でそこへ移します。"/>

    <Border Background="$($c.Card)" BorderBrush="$($c.Border)" BorderThickness="1" CornerRadius="8" Padding="14,10">
      <StackPanel>
        <TextBlock Text="$(ConvertTo-XmlText $FileName)" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
        <TextBlock Text="$(ConvertTo-XmlText $source)" Margin="0,3,0,0" Foreground="$($c.Sub)" FontSize="12.5" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
    </Border>

    <Grid Margin="0,16,0,6">
      <TextBox x:Name="search" Style="{StaticResource Input}"/>
      <TextBlock x:Name="searchHint" Text="科目を検索" Foreground="$($c.Sub)" Margin="11,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
    </Grid>
    <CheckBox x:Name="allSem" Content="ほかの学期も表示" Margin="2,2,0,6"/>

    <Border Background="$($c.Card)" BorderBrush="$($c.Border)" BorderThickness="1" CornerRadius="8" Padding="6">
      <ListBox x:Name="list" Height="168" Background="Transparent" BorderThickness="0"
               ScrollViewer.HorizontalScrollBarVisibility="Disabled">
        <ListBox.ItemTemplate>
          <DataTemplate>
            <DockPanel>
              <TextBlock DockPanel.Dock="Right" Text="{Binding Hint}" Foreground="$($c.Accent)" FontSize="12" VerticalAlignment="Center" Margin="8,0,0,0"/>
              <TextBlock DockPanel.Dock="Right" Text="{Binding Semester}" Foreground="$($c.Sub)" FontSize="12" VerticalAlignment="Center" Margin="8,0,0,0"/>
              <TextBlock Text="{Binding Name}" Foreground="$($c.Text)" TextTrimming="CharacterEllipsis"/>
            </DockPanel>
          </DataTemplate>
        </ListBox.ItemTemplate>
      </ListBox>
    </Border>
    <TextBlock x:Name="empty" Text="見つかりません。下で新しい科目フォルダを作れます。" Foreground="$($c.Sub)" FontSize="12.5" Margin="4,6,0,0" Visibility="Collapsed"/>

    <TextBlock Text="一覧に無ければ、新しい科目フォルダを作る" Margin="2,14,0,6" Foreground="$($c.Sub)" FontSize="12.5"/>
    <DockPanel>
      <TextBlock DockPanel.Dock="Left" Text="$Semester ›" Foreground="$($c.Sub)" VerticalAlignment="Center" Margin="2,0,8,0"/>
      <Button x:Name="btnNew" DockPanel.Dock="Right" Content="作って入れる" Style="{StaticResource Btn}" Margin="8,0,0,0"/>
      <TextBox x:Name="newName" Style="{StaticResource Input}"/>
    </DockPanel>
    <TextBlock x:Name="newError" Foreground="#E0484D" FontSize="12.5" Margin="2,4,0,0" Visibility="Collapsed"
               Text="科目名を、\ / : * ? &quot; &lt; &gt; | を使わずに入力してください。"/>

    <DockPanel Margin="0,18,0,0" LastChildFill="False">
      <Button x:Name="btnIgnore" DockPanel.Dock="Left" Content="この授業は今後も移さない" Style="{StaticResource Link}"/>
      <Button x:Name="btnMove" DockPanel.Dock="Right" Content="このフォルダへ入れる" Style="{StaticResource Primary}" IsDefault="True" Margin="8,0,0,0"/>
      <Button x:Name="btnSkip" DockPanel.Dock="Right" Content="今回は移さない" Style="{StaticResource Btn}" IsCancel="True"/>
    </DockPanel>
  </StackPanel>
</Window>
"@
    $win = [Windows.Markup.XamlReader]::Parse($xaml)
    $ui = @{}
    foreach ($n in 'search', 'searchHint', 'allSem', 'list', 'empty', 'newName', 'newError', 'btnNew', 'btnMove', 'btnSkip', 'btnIgnore') { $ui[$n] = $win.FindName($n) }

    # 一覧に出す項目（学期\科目 → 名前・学期・おすすめ印）
    $items = foreach ($rel in $Folders) {
        $p = $rel.Split('\')
        [pscustomobject]@{ Rel = $rel; Name = $p[-1]; Semester = $p[0]; Hint = $(if ($rel -eq $Suggested) { 'おすすめ' } else { '' }) }
    }
    if ($Suggested -and $Suggested.Split('\')[0] -ne $Semester) { $ui.allSem.IsChecked = $true }
    $ui.newName.Text = $DefaultNew.Split('\')[-1]   # 学期は前に固定で表示し、入力は科目名だけ

    $refresh = {
        $q = (ConvertTo-MatchKey $ui.search.Text)
        $all = [bool]$ui.allSem.IsChecked
        $shown = @($items | Where-Object {
            ($all -or $_.Semester -eq $Semester -or $q) -and (-not $q -or (ConvertTo-MatchKey $_.Rel).Contains($q))
        } | Sort-Object @{ Expression = { $_.Rel -ne $Suggested } }, @{ Expression = { $_.Semester -ne $Semester } }, @{ Expression = { $_.Semester }; Descending = $true }, Name)
        $keep = $ui.list.SelectedItem
        $ui.list.ItemsSource = $shown
        if ($keep -and ($shown | Where-Object { $_.Rel -eq $keep.Rel })) { $ui.list.SelectedItem = ($shown | Where-Object { $_.Rel -eq $keep.Rel })[0] }
        elseif ($Suggested -and -not $q) { $ui.list.SelectedItem = ($shown | Where-Object { $_.Rel -eq $Suggested } | Select-Object -First 1) }
        elseif ($q -and $shown.Count -gt 0) { $ui.list.SelectedIndex = 0 }
        $ui.empty.Visibility = $(if ($shown.Count -eq 0) { 'Visible' } else { 'Collapsed' })
        $ui.btnMove.IsEnabled = ($null -ne $ui.list.SelectedItem)
    }

    $result = @{ Action = 'skip'; Rel = '' }
    $ui.search.Add_TextChanged({ $ui.searchHint.Visibility = $(if ($ui.search.Text) { 'Collapsed' } else { 'Visible' }); & $refresh })
    $ui.allSem.Add_Click({ & $refresh })
    $ui.list.Add_SelectionChanged({ $ui.btnMove.IsEnabled = ($null -ne $ui.list.SelectedItem) })
    $ui.list.Add_MouseDoubleClick({ if ($ui.list.SelectedItem) { $result.Action = 'move'; $result.Rel = $ui.list.SelectedItem.Rel; $win.Close() } })
    $ui.btnMove.Add_Click({ if ($ui.list.SelectedItem) { $result.Action = 'move'; $result.Rel = $ui.list.SelectedItem.Rel; $win.Close() } })
    $ui.btnNew.Add_Click({
        $sub = $ui.newName.Text.Trim()
        $rel = "$Semester\$sub"
        if ($sub.Contains('\')) { $rel = '' }
        if (-not (Test-RelativeFolder $rel)) { $ui.newError.Visibility = 'Visible'; return }
        $result.Action = 'move'; $result.Rel = $rel; $win.Close()
    })
    $ui.newName.Add_TextChanged({ $ui.newError.Visibility = 'Collapsed' })
    $ui.btnSkip.Add_Click({ $win.Close() })
    $ui.btnIgnore.Add_Click({ $result.Action = 'ignore'; $win.Close() })

    # ダークモードのときはタイトルバーも暗くする
    $win.Add_SourceInitialized({
        if ($c.Dark) {
            $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
            $one = 1
            [void][CourseFileSorter.Dwm]::DwmSetWindowAttribute($h, 20, [ref]$one, 4)
        }
    })
    $win.Add_ContentRendered({ $win.Activate(); if ($ui.list.SelectedItem) { $ui.list.ScrollIntoView($ui.list.SelectedItem); $ui.btnMove.Focus() } else { $ui.search.Focus() } })

    & $refresh
    [void]$win.ShowDialog()
    return $result
}

# 移したときに右下へ出す通知。押すとフォルダ、ボタンでファイルを開ける
$script:ToastAppId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
function Show-MovedToast([string]$DestFile, [string]$Rel) {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
    $fileUri = ConvertTo-XmlText ([System.Uri]::new($DestFile).AbsoluteUri)
    $dirUri = ConvertTo-XmlText ([System.Uri]::new([System.IO.Path]::GetDirectoryName($DestFile) + '\').AbsoluteUri)
    $name = ConvertTo-XmlText ([System.IO.Path]::GetFileName($DestFile))
    $where = ConvertTo-XmlText "授業資料\$Rel"
    $xml = @"
<toast activationType="protocol" launch="$dirUri">
  <visual><binding template="ToastGeneric">
    <text>授業資料を移しました</text>
    <text>$name</text>
    <text placement="attribution">$where</text>
  </binding></visual>
  <actions>
    <action content="ファイルを開く" activationType="protocol" arguments="$fileUri"/>
    <action content="フォルダを開く" activationType="protocol" arguments="$dirUri"/>
  </actions>
</toast>
"@
    $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
    $doc.LoadXml($xml)
    $toast = [Windows.UI.Notifications.ToastNotification]::new($doc)
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($script:ToastAppId).Show($toast)
}
