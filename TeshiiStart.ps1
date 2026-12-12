param(
    [switch]$Test,
    [switch]$Show
)

$ErrorActionPreference = 'Stop'

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
$SettingsF = Join-Path $Root 'settings.json'
$PinnedF = Join-Path $Root 'pinned.json'
$LogF = Join-Path $Root 'start.log'

$StorageLib = Join-Path $Root 'Teshii.Storage.ps1'
if (Test-Path -LiteralPath $StorageLib) { . $StorageLib }

function Write-StartLog([string]$Text) {
    try { Add-Content -LiteralPath $LogF -Value ("[{0}] {1}" -f (Get-Date -Format 's'), $Text) } catch { }
}

function Get-AppSettings {
    $d = @{ theme = 'Frost'; customPalette = $null }
    if (Test-Path -LiteralPath $SettingsF) {
        try {
            $j = Get-Content -LiteralPath $SettingsF -Raw | ConvertFrom-Json
            if ($j.theme) { $d.theme = [string]$j.theme }
            if ($j.customPalette) { $d.customPalette = $j.customPalette }
        } catch { }
    }
    $d
}

function Convert-RgbToHex([string]$Text) {
    $p = $Text -split ','
    if ($p.Count -lt 3) { return '#38BDF8' }
    return ('#{0:X2}{1:X2}{2:X2}' -f [int]$p[0], [int]$p[1], [int]$p[2])
}

$script:App = Get-AppSettings
$palettes = @{
    Crimson = @{ Accent = '#E61C1C'; Accent2 = '#E9BE6E'; Panel = '#12070A'; Panel2 = '#1E0A0F'; Glow = '#5A1016' }
    Frost   = @{ Accent = '#38BDF8'; Accent2 = '#D8F0FF'; Panel = '#070E16'; Panel2 = '#0B1B27'; Glow = '#0B3A52' }
    Violet  = @{ Accent = '#A855F7'; Accent2 = '#F0C8FF'; Panel = '#0D0714'; Panel2 = '#170B22'; Glow = '#351457' }
    Ember   = @{ Accent = '#FF6E28'; Accent2 = '#FFCD8C'; Panel = '#120A06'; Panel2 = '#20110A'; Glow = '#55220C' }
    Mono    = @{ Accent = '#ECEcec'; Accent2 = '#FFFFFF'; Panel = '#0D0D0E'; Panel2 = '#161617'; Glow = '#333336' }
    Paper   = @{ Accent = '#C7A876'; Accent2 = '#F1E4CF'; Panel = '#1A1511'; Panel2 = '#241C16'; Glow = '#5C4A36' }
}
$theme = [string]$script:App.theme
if ($palettes.ContainsKey($theme)) {
    $pal = $palettes[$theme]
} else {
    $pal = $palettes['Frost']
    if ($script:App.customPalette) {
        try {
            $accent = Convert-RgbToHex ([string]$script:App.customPalette.red)
            $accent2 = Convert-RgbToHex ([string]$script:App.customPalette.gold)
            $panel = Convert-RgbToHex ([string]$script:App.customPalette.panel)
            $pal = @{ Accent = $accent; Accent2 = $accent2; Panel = $panel; Panel2 = $panel; Glow = $accent }
        } catch { }
    }
}

$created = $false
$mutex = New-Object System.Threading.Mutex($false, 'Local\TeshiiStartPanel', [ref]$created)
if (-not $created) {
    try {
        if (-not ('TeshiiStart.Native' -as [type])) {
            Add-Type -Namespace TeshiiStart -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Auto)]
public static extern uint RegisterWindowMessage(string lpString);
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool PostMessage(System.IntPtr hWnd, uint Msg, System.IntPtr wParam, System.IntPtr lParam);
'@
        }
        $msg = [TeshiiStart.Native]::RegisterWindowMessage('TeshiiStartShowPanel')
        [TeshiiStart.Native]::PostMessage([IntPtr]0xffff, $msg, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    } catch { }
    exit
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

if (-not ('TeshiiStart.Gdi' -as [type])) {
    Add-Type -Namespace TeshiiStart -Name Gdi -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("gdi32.dll")]
public static extern bool DeleteObject(System.IntPtr hObject);
'@
}
if (-not ('TeshiiStart.Native' -as [type])) {
    Add-Type -Namespace TeshiiStart -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool RegisterHotKey(System.IntPtr hWnd, int id, uint fsModifiers, uint vk);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool UnregisterHotKey(System.IntPtr hWnd, int id);
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Auto)] public static extern uint RegisterWindowMessage(string lpString);
'@
}

function New-Brush([string]$Hex) {
    return (New-Object System.Windows.Media.BrushConverter).ConvertFromString($Hex)
}

function Get-IconImage([string]$Path, [string]$IconPath) {
    try {
        $use = $IconPath
        if (-not $use) { $use = $Path }
        if (-not $use -or $use -match '^[a-z]+:' -or $use -like 'shell:*') { return $null }
        if (-not (Test-Path -LiteralPath $use)) { return $null }
        if ([System.IO.Path]::GetExtension($use) -ieq '.ico') {
            $ico = New-Object System.Drawing.Icon($use)
        } else {
            $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($use)
        }
        if (-not $ico) { return $null }
        $bmp = $ico.ToBitmap()
        $h = $bmp.GetHbitmap()
        $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHBitmap(
            $h, [IntPtr]::Zero, [System.Windows.Int32Rect]::Empty,
            [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        [TeshiiStart.Gdi]::DeleteObject($h) | Out-Null
        $src.Freeze()
        $bmp.Dispose()
        $ico.Dispose()
        return $src
    } catch { return $null }
}

function Get-DefaultPinned {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $studio = Join-Path $Root 'Teshii Studio.ps1'
    $setup = Join-Path $Root 'setup.bat'
    $rainInfo = if (Get-Command Get-RainmeterInstall -ErrorAction SilentlyContinue) { Get-RainmeterInstall } else { $null }
    $rain = if ($rainInfo -and $rainInfo.Found) { [string]$rainInfo.Exe } else { Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe' }
    $livelyInfo = if (Get-Command Get-LivelyInstall -ErrorAction SilentlyContinue) { Get-LivelyInstall } else { $null }
    $lively = if ($livelyInfo -and $livelyInfo.Found) { [string]$livelyInfo.LaunchTarget } else { Join-Path $env:LOCALAPPDATA 'Programs\Lively Wallpaper\Lively.exe' }
    $livelyKind = if ($livelyInfo -and $livelyInfo.Found -and $livelyInfo.Kind -eq 'store') { 'uri' } else { 'path' }
    $edge = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    $term = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

    $items = @(
        [ordered]@{ name = 'Teshii Studio'; target = $ps; args = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $studio + '"'); kind = 'path'; icon = (Join-Path $Root 'TeshiiSetup.ico') },
        [ordered]@{ name = 'Teshii Setup'; target = $setup; args = ''; kind = 'path'; icon = (Join-Path $Root 'TeshiiSetup.ico') },
        [ordered]@{ name = 'Rainmeter'; target = $rain; args = ''; kind = 'path'; icon = '' },
        [ordered]@{ name = 'Lively'; target = $lively; args = ''; kind = $livelyKind; icon = '' },
        [ordered]@{ name = 'Settings'; target = 'ms-settings:'; args = ''; kind = 'uri'; icon = '' },
        [ordered]@{ name = 'Explorer'; target = 'explorer.exe'; args = ''; kind = 'path'; icon = '' },
        [ordered]@{ name = 'Browser'; target = $(if ($edge) { $edge } else { 'https://www.google.com' }); args = ''; kind = $(if ($edge) { 'path' } else { 'uri' }); icon = '' },
        [ordered]@{ name = 'Notepad'; target = 'notepad.exe'; args = ''; kind = 'path'; icon = '' },
        [ordered]@{ name = 'Terminal'; target = $(if ($term) { $term } else { $ps }); args = ''; kind = 'path'; icon = '' },
        [ordered]@{ name = 'PowerShell'; target = $ps; args = ''; kind = 'path'; icon = '' }
    )
    return @($items)
}

function Get-Pinned {
    if (Test-Path -LiteralPath $PinnedF) {
        try {
            $j = Get-Content -LiteralPath $PinnedF -Raw | ConvertFrom-Json
            $list = @()
            foreach ($it in @($j)) {
                if (-not $it.name -or -not $it.target) { continue }
                $list += [ordered]@{
                    name = [string]$it.name
                    target = [string]$it.target
                    args = [string]$it.args
                    kind = $(if ($it.kind) { [string]$it.kind } else { 'path' })
                    icon = $(if ($it.icon) { [string]$it.icon } else { '' })
                }
            }
            if ($list.Count) { return $list }
        } catch { }
    }
    $defaults = Get-DefaultPinned
    try {
        New-Item -ItemType Directory -Force -Path $Root | Out-Null
        $defaults | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $PinnedF -Encoding UTF8
    } catch { }
    return $defaults
}

$script:Pinned = @(Get-Pinned)
$script:SearchIndex = $null

function Build-SearchIndex {
    $list = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $dirs = @(
        [Environment]::GetFolderPath('Programs'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique

    foreach ($dir in $dirs) {
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.lnk', '.url' })) {
            $name = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
            if (-not $name) { continue }
            $key = $name.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $list.Add([pscustomobject]@{ Name = $name; Target = $f.FullName; Kind = 'lnk'; Source = 'Start menu' })
        }
    }

    try {
        foreach ($app in @(Get-StartApps -ErrorAction SilentlyContinue)) {
            $name = [string]$app.Name
            if (-not $name) { continue }
            $key = $name.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $list.Add([pscustomobject]@{ Name = $name; Target = [string]$app.AppID; Kind = 'aumid'; Source = 'Windows app' })
        }
    } catch { }

    $script:SearchIndex = @($list | Sort-Object Name)
}

function Get-SearchHits([string]$Query) {
    if ($null -eq $script:SearchIndex) { Build-SearchIndex }
    $q = $Query.ToLowerInvariant()
    @($script:SearchIndex | Where-Object { $_.Name.ToLowerInvariant().Contains($q) } |
        Sort-Object @{ Expression = { if ($_.Name.ToLowerInvariant().StartsWith($q)) { 0 } else { 1 } } }, Name |
        Select-Object -First 40)
}

function Start-Entry($Entry) {
    try {
        $win.Hide()
        $kind = [string]$Entry.kind
        if (-not $kind) {
            if ($Entry.Kind) { $kind = [string]$Entry.Kind }
        }
        $target = [string]$Entry.target
        if (-not $target -and $Entry.Target) { $target = [string]$Entry.Target }
        $argLine = [string]$Entry.args

        if ($kind -eq 'aumid') {
            Start-Process ("shell:AppsFolder\" + $target)
        } elseif ($kind -eq 'uri') {
            Start-Process $target
        } elseif ($kind -eq 'lnk') {
            Start-Process -FilePath $target
        } else {
            if ($argLine) { Start-Process -FilePath $target -ArgumentList $argLine }
            else { Start-Process -FilePath $target }
        }
        Write-StartLog "launch $target"
    } catch {
        Write-StartLog ("launch failed: " + $_.Exception.Message)
    }
}

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Teshii Start" Width="880" Height="660"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        WindowStartupLocation="CenterScreen" ResizeMode="NoResize"
        ShowInTaskbar="False" Topmost="True" FontFamily="Segoe UI">
  <Window.Resources>
    <Style x:Key="Tile" TargetType="Button">
      <Setter Property="Foreground" Value="#F4F1EE"/>
      <Setter Property="Background" Value="#10161D"/>
      <Setter Property="BorderBrush" Value="#22303C"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1B2834"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#38BDF8"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#22394A"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Row" TargetType="Button">
      <Setter Property="Foreground" Value="#F4F1EE"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="7" Padding="10,8">
              <ContentPresenter HorizontalAlignment="Stretch" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#16232E"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1D3242"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Ghost" TargetType="Button">
      <Setter Property="Foreground" Value="#A9B4BD"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="9,5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="5" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1A2630"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border x:Name="Shell" Background="#F2070B11" BorderBrush="#38BDF8" BorderThickness="1" CornerRadius="16">
    <Border.Effect>
      <DropShadowEffect BlurRadius="34" ShadowDepth="10" Opacity="0.65" Color="#000000"/>
    </Border.Effect>
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="74"/>
        <RowDefinition Height="76"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="60"/>
      </Grid.RowDefinitions>

      <Border Grid.Row="0" x:Name="Header" Background="#080C12" CornerRadius="16,16,0,0">
        <Grid Margin="24,0,16,0">
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <Border Width="32" Height="32" CornerRadius="8" Background="#38BDF8" Margin="0,0,12,0">
              <TextBlock Text="T" Foreground="#04121C" FontFamily="Bahnschrift" FontSize="19" FontWeight="Bold"
                         HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <StackPanel>
              <TextBlock Text="TESHI START" Foreground="#F7F4F1" FontFamily="Bahnschrift" FontSize="17" FontWeight="Light"/>
              <TextBlock x:Name="Tagline" Text="your desktop, one keystroke away" Foreground="#70808C" FontSize="9.5"/>
            </StackPanel>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <TextBlock x:Name="ClockText" Text="" Foreground="#AEBAC4" FontSize="11" VerticalAlignment="Center" Margin="0,0,18,0"/>
            <Button x:Name="BtnHide" Content="X" Width="34" Height="34" Style="{StaticResource Ghost}" FontSize="12"/>
          </StackPanel>
        </Grid>
      </Border>

      <Grid Grid.Row="1" Margin="24,14,24,8">
        <Border x:Name="SearchBorder" Background="#0E151C" BorderBrush="#2A3A47" BorderThickness="1" CornerRadius="9">
          <Grid>
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="46"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <TextBlock Text="?" FontFamily="Segoe UI Symbol" FontSize="17" Foreground="#5D7180" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            <TextBox x:Name="SearchBox" Grid.Column="1" Height="46" Background="Transparent" BorderThickness="0"
                     Foreground="#F4F1EE" CaretBrush="#38BDF8" FontSize="15" VerticalContentAlignment="Center"
                     Padding="0,0,8,0"/>
            <TextBlock x:Name="SearchHint" Grid.Column="1" Text="Search apps, settings and everything installed..." Foreground="#5D7180"
                       FontSize="14" VerticalAlignment="Center" IsHitTestVisible="False" Margin="2,0,0,0"/>
            <TextBlock Grid.Column="2" Text="CTRL+ALT+S" Foreground="#50616E" FontSize="9" VerticalAlignment="Center" Margin="0,0,16,0"/>
          </Grid>
        </Border>
      </Grid>

      <Grid Grid.Row="2" Margin="24,4,24,0">
        <ScrollViewer x:Name="PinnedScroll" VerticalScrollBarVisibility="Auto">
          <StackPanel>
            <TextBlock Text="PINNED" Foreground="#72828E" FontFamily="Bahnschrift" FontSize="10" Margin="2,0,0,10"/>
            <WrapPanel x:Name="PinnedPanel"/>
            <TextBlock Text="Tip: edit pinned.json in Documents\Teshii to choose your own apps." Foreground="#4F5F6B"
                       FontSize="9.5" Margin="2,6,0,0"/>
          </StackPanel>
        </ScrollViewer>

        <ScrollViewer x:Name="ResultsScroll" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
          <StackPanel>
            <TextBlock x:Name="ResultLabel" Text="RESULTS" Foreground="#72828E" FontFamily="Bahnschrift" FontSize="10" Margin="2,0,0,8"/>
            <StackPanel x:Name="ResultPanel"/>
          </StackPanel>
        </ScrollViewer>
      </Grid>

      <Border Grid.Row="3" BorderBrush="#17232C" BorderThickness="0,1,0,0" Background="#070B10" CornerRadius="0,0,16,16">
        <Grid Margin="20,0,14,0">
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <Button x:Name="BtnLock" Content="LOCK" Style="{StaticResource Ghost}" FontSize="9.5" Margin="0,0,2,0"/>
            <Button x:Name="BtnSignOut" Content="SIGN OUT" Style="{StaticResource Ghost}" FontSize="9.5" Margin="0,0,2,0"/>
            <Button x:Name="BtnRestart" Content="RESTART" Style="{StaticResource Ghost}" FontSize="9.5" Margin="0,0,2,0"/>
            <Button x:Name="BtnShutdown" Content="SHUT DOWN" Style="{StaticResource Ghost}" FontSize="9.5"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <TextBlock Text="ESC hides  Â·  ENTER launches first result" Foreground="#4F5F6B" FontSize="9" VerticalAlignment="Center" Margin="0,0,14,0"/>
            <Button x:Name="BtnExit" Content="EXIT" Style="{StaticResource Ghost}" FontSize="9"/>
          </StackPanel>
        </Grid>
      </Border>
    </Grid>
  </Border>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)
function Find([string]$n) { $win.FindName($n) }

$SearchBox = Find 'SearchBox'
$SearchHint = Find 'SearchHint'
$PinnedPanel = Find 'PinnedPanel'
$PinnedScroll = Find 'PinnedScroll'
$ResultsScroll = Find 'ResultsScroll'
$ResultPanel = Find 'ResultPanel'
$ResultLabel = Find 'ResultLabel'
$ClockText = Find 'ClockText'
$BtnHide = Find 'BtnHide'
$BtnExit = Find 'BtnExit'
$BtnLock = Find 'BtnLock'
$BtnSignOut = Find 'BtnSignOut'
$BtnRestart = Find 'BtnRestart'
$BtnShutdown = Find 'BtnShutdown'

$win.Background = New-Brush '#00000000'
$shell = Find 'Shell'
$shell.Background = New-Brush ('#F2' + $pal.Panel.TrimStart('#'))
$shell.BorderBrush = New-Brush $pal.Accent
$header = Find 'Header'
$header.Background = New-Brush $pal.Panel
$searchBorder = Find 'SearchBorder'
$searchBorder.BorderBrush = New-Brush ('#55' + $pal.Accent.TrimStart('#'))

function New-InitialIcon([string]$Name, [int]$Size) {
    $b = New-Object System.Windows.Controls.Border
    $b.Width = $Size; $b.Height = $Size
    $b.CornerRadius = '9'
    $b.Background = New-Brush $pal.Accent
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = if ($Name) { $Name.Substring(0, 1).ToUpperInvariant() } else { '?' }
    $t.Foreground = New-Brush '#061018'
    $t.FontFamily = 'Bahnschrift'
    $t.FontSize = [Math]::Round($Size * 0.44)
    $t.FontWeight = 'Bold'
    $t.HorizontalAlignment = 'Center'
    $t.VerticalAlignment = 'Center'
    $b.Child = $t
    $b
}

function New-IconBox($Entry, [int]$Size) {
    $src = Get-IconImage ([string]$Entry.target) ([string]$Entry.icon)
    if ($src) {
        $img = New-Object System.Windows.Controls.Image
        $img.Source = $src
        $img.Width = $Size; $img.Height = $Size
        $img.Stretch = 'Uniform'
        return $img
    }
    return (New-InitialIcon ([string]$Entry.name) $Size)
}

function Show-Pinned {
    $PinnedPanel.Children.Clear()
    foreach ($it in $script:Pinned) {
        $b = New-Object System.Windows.Controls.Button
        $b.Width = 116; $b.Height = 96; $b.Margin = '0,0,9,9'
        $b.Style = $win.FindResource('Tile')
        $b.Tag = $it
        $b.Add_Click({ param($s, $e) Start-Entry $s.Tag })
        $sp = New-Object System.Windows.Controls.StackPanel
        $sp.HorizontalAlignment = 'Center'
        $ic = New-IconBox $it 38
        $ic.Margin = '0,0,0,8'
        $sp.Children.Add($ic) | Out-Null
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = [string]$it.name
        $t.Foreground = New-Brush '#E9EEF2'
        $t.FontSize = 10.5
        $t.TextAlignment = 'Center'
        $t.TextWrapping = 'Wrap'
        $t.MaxWidth = 100
        $t.MaxHeight = 30
        $sp.Children.Add($t) | Out-Null
        $b.Content = $sp
        [System.Windows.Automation.AutomationProperties]::SetName($b, [string]$it.name)
        $PinnedPanel.Children.Add($b) | Out-Null
    }
}

function Show-Results([string]$Query) {
    $ResultPanel.Children.Clear()
    $hits = @(Get-SearchHits $Query)
    $ResultLabel.Text = if ($hits.Count) { "RESULTS  Â·  $($hits.Count)" } else { 'NO MATCHES' }
    if (-not $hits.Count) {
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = "Nothing found for `"$Query`". Try an app name like Studio, Steam, Settings."
        $t.Foreground = New-Brush '#61717D'
        $t.FontSize = 12
        $t.Margin = '4,8,0,0'
        $ResultPanel.Children.Add($t) | Out-Null
        return
    }
    foreach ($hit in $hits) {
        $b = New-Object System.Windows.Controls.Button
        $b.Style = $win.FindResource('Row')
        $b.Margin = '0,1,0,1'
        $b.Tag = $hit
        $b.Add_Click({ param($s, $e) Start-Entry $s.Tag })
        $grid = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition
        $c0.Width = [System.Windows.GridLength]::new(42)
        $grid.ColumnDefinitions.Add($c0)
        $grid.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
        $c2 = New-Object System.Windows.Controls.ColumnDefinition
        $c2.Width = [System.Windows.GridLength]::new(110)
        $grid.ColumnDefinitions.Add($c2)
        $ic = New-IconBox $hit 28
        $ic.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($ic, 0)
        $grid.Children.Add($ic) | Out-Null
        $sp = New-Object System.Windows.Controls.StackPanel
        [System.Windows.Controls.Grid]::SetColumn($sp, 1)
        $n = New-Object System.Windows.Controls.TextBlock
        $n.Text = [string]$hit.Name
        $n.Foreground = New-Brush '#EDF2F6'
        $n.FontSize = 12.5
        $sp.Children.Add($n) | Out-Null
        $src = New-Object System.Windows.Controls.TextBlock
        $src.Text = [string]$hit.Source
        $src.Foreground = New-Brush '#5D6C78'
        $src.FontSize = 9
        $sp.Children.Add($src) | Out-Null
        $grid.Children.Add($sp) | Out-Null
        $go = New-Object System.Windows.Controls.TextBlock
        $go.Text = 'OPEN'
        $go.Foreground = New-Brush '#4E6576'
        $go.FontSize = 8.5
        $go.VerticalAlignment = 'Center'
        $go.HorizontalAlignment = 'Right'
        [System.Windows.Controls.Grid]::SetColumn($go, 2)
        $grid.Children.Add($go) | Out-Null
        $b.Content = $grid
        $ResultPanel.Children.Add($b) | Out-Null
    }
}

function Update-SearchUi {
    $q = $SearchBox.Text.Trim()
    $SearchHint.Visibility = if ($SearchBox.Text.Length -eq 0) { 'Visible' } else { 'Collapsed' }
    if (-not $q) {
        $PinnedScroll.Visibility = 'Visible'
        $ResultsScroll.Visibility = 'Collapsed'
        $win.Dispatcher.BeginInvoke([action]{ $PinnedScroll.ScrollToTop() }, 'Background') | Out-Null
        return
    }
    $PinnedScroll.Visibility = 'Collapsed'
    $ResultsScroll.Visibility = 'Visible'
    Show-Results $q
}

function Show-Panel {
    if ($win.IsVisible) {
        $win.Activate()
        $SearchBox.Focus() | Out-Null
        return
    }
    $SearchBox.Text = ''
    Update-SearchUi
    $screen = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
    $wa = $screen.WorkingArea
    $win.Left = [Math]::Round($wa.Left + ($wa.Width - $win.Width) / 2)
    $win.Top = [Math]::Round($wa.Top + ($wa.Height - $win.Height) / 2)
    $win.Opacity = 0
    $win.Show()
    $win.Activate()
    $win.Topmost = $true
    $anim = New-Object System.Windows.Media.Animation.DoubleAnimation
    $anim.From = 0.0
    $anim.To = 1.0
    $anim.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(130))
    $win.BeginAnimation([System.Windows.Window]::OpacityProperty, $anim)
    $win.Dispatcher.BeginInvoke([action]{ $SearchBox.Focus() | Out-Null }, 'Background') | Out-Null
}

function Hide-Panel {
    $win.Hide()
}

$Header = Find 'Header'
$Header.Add_MouseLeftButtonDown({ param($s, $e) if ($e.ButtonState -eq 'Pressed') { $win.DragMove() } })
$BtnHide.Add_Click({ Hide-Panel })
$BtnExit.Add_Click({ $win.Close() })
$SearchBox.Add_TextChanged({ Update-SearchUi })
$SearchBox.Add_PreviewKeyDown({
    param($s, $e)
    if ($e.Key -eq 'Escape') { Hide-Panel; $e.Handled = $true }
    elseif ($e.Key -eq 'Enter') {
        $q = $SearchBox.Text.Trim()
        if ($q) {
            $hit = @(Get-SearchHits $q) | Select-Object -First 1
            if ($hit) { Start-Entry $hit; $e.Handled = $true }
        }
    }
})
$win.Add_PreviewKeyDown({
    param($s, $e)
    if ($e.Key -eq 'Escape') { Hide-Panel; $e.Handled = $true }
})
$win.Add_Deactivated({ if (-not $Test) { Hide-Panel } })

$BtnLock.Add_Click({ $win.Hide(); Start-Process 'rundll32.exe' -ArgumentList 'user32.dll,LockWorkStation' })
$BtnSignOut.Add_Click({
    if ([System.Windows.MessageBox]::Show($win, 'Sign out of Windows now?', 'Teshii Start', 'YesNo', 'Question') -eq 'Yes') {
        $win.Hide()
        Start-Process 'shutdown.exe' -ArgumentList '/l'
    }
})
$BtnRestart.Add_Click({
    if ([System.Windows.MessageBox]::Show($win, 'Restart this PC now?', 'Teshii Start', 'YesNo', 'Question') -eq 'Yes') {
        $win.Hide()
        Start-Process 'shutdown.exe' -ArgumentList '/r /t 0'
    }
})
$BtnShutdown.Add_Click({
    if ([System.Windows.MessageBox]::Show($win, 'Shut down this PC now?', 'Teshii Start', 'YesNo', 'Question') -eq 'Yes') {
        $win.Hide()
        Start-Process 'shutdown.exe' -ArgumentList '/s /t 0'
    }
})

Show-Pinned
Update-SearchUi
$ClockText.Text = Get-Date -Format 'ddd  h:mm tt'
$clock = New-Object System.Windows.Threading.DispatcherTimer
$clock.Interval = [TimeSpan]::FromSeconds(1)
$clock.Add_Tick({ $ClockText.Text = Get-Date -Format 'ddd  h:mm tt' })
$clock.Start()

$script:showMsg = [TeshiiStart.Native]::RegisterWindowMessage('TeshiiStartShowPanel')
$script:hotkeyId = 0x7A31
$script:hotkeyOk = $false

if (-not $Test) {
    $win.Add_SourceInitialized({
        $helper = New-Object System.Windows.Interop.WindowInteropHelper($win)
        $hwnd = $helper.Handle
        $script:hotkeyOk = [TeshiiStart.Native]::RegisterHotKey($hwnd, $script:hotkeyId, 0x3, 0x53)
        if (-not $script:hotkeyOk) {
            $script:hotkeyOk = [TeshiiStart.Native]::RegisterHotKey($hwnd, $script:hotkeyId, 0x3, 0x20)
        }
        Write-StartLog ("hotkey Ctrl+Alt+S registered=" + $script:hotkeyOk)
        $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
        $source.AddHook({
            param($h, $msg, $w, $l, [ref]$handled)
            if ($msg -eq 0x0312 -and $w.ToInt32() -eq $script:hotkeyId) {
                if ($win.IsVisible) { Hide-Panel } else { Show-Panel }
                $handled.Value = $true
            } elseif ($msg -eq $script:showMsg) {
                Show-Panel
                $handled.Value = $true
            }
            return [IntPtr]::Zero
        })
    })
    $win.Add_Closed({
        if ($script:hotkeyOk) {
            try {
                $helper = New-Object System.Windows.Interop.WindowInteropHelper($win)
                [TeshiiStart.Native]::UnregisterHotKey($helper.Handle, $script:hotkeyId) | Out-Null
            } catch { }
        }
        $clock.Stop()
    })
}

Write-StartLog 'start panel loaded'

if ($Test) {
    $win.Close()
    'teshii start test ok'
    return
}

if ($Show) {
    $win.Add_Loaded({ Show-Panel })
}

[void]$win.ShowDialog()
