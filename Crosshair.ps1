param([switch]$ParseOnly)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$cfgPath = Join-Path $scriptDir 'crosshair.json'

trap {
    try { ("[{0}] {1}" -f (Get-Date -Format 's'), $_) | Add-Content (Join-Path $scriptDir 'crosshair.log') } catch { }
    exit 1
}

function Get-Cfg {
    $d = [ordered]@{
        style     = 'Cross'
        color     = '#38BDF8'
        size      = 18
        thickness = 2
        gap       = 6
        opacity   = 90
        outline   = $true
        pump      = $true
        pumpScale = 1.34
        drawBrush = 4
        customSize = 120
        drawing   = @()
    }
    $lib = Join-Path $scriptDir 'Teshii.Storage.ps1'
    if (-not (Test-Path -LiteralPath $lib)) {
        try { ("[{0}] Teshii.Storage.ps1 is missing; defaults loaded" -f (Get-Date -Format 's')) | Add-Content (Join-Path $scriptDir 'crosshair.log') } catch { }
        return $d
    }
    . $lib
    $loaded = Read-JsonFileWithRecovery -Path $cfgPath
    if ($null -ne $loaded.Data) {
        $j = $loaded.Data
        foreach ($k in @($d.Keys)) {
            if ($null -ne $j.$k) { $d[$k] = $j.$k }
        }
    }
    if ($loaded.MainError) {
        try { ("[{0}] crosshair.json unreadable: {1}" -f (Get-Date -Format 's'), $loaded.MainError) | Add-Content (Join-Path $scriptDir 'crosshair.log') } catch { }
    }
    return $d
}

$cfg = Get-Cfg
$style = [string]$cfg['style']
if ($style -notin @('Cross', 'Dot', 'Circle', 'T', 'X', 'Custom')) { $style = 'Cross' }
$size = [double]$cfg['size']
if ($size -lt 4) { $size = 4 }
if ($size -gt 48) { $size = 48 }
$thickness = [double]$cfg['thickness']
if ($thickness -lt 1) { $thickness = 1 }
if ($thickness -gt 8) { $thickness = 8 }
$gap = [double]$cfg['gap']
if ($gap -lt 0) { $gap = 0 }
if ($gap -gt 24) { $gap = 24 }
$opacity = [double]$cfg['opacity']
if ($opacity -lt 20) { $opacity = 20 }
if ($opacity -gt 100) { $opacity = 100 }
$outline = [bool]$cfg['outline']
$pump = [bool]$cfg['pump']
$pumpScale = [double]$cfg['pumpScale']
if ($pumpScale -lt 1.05) { $pumpScale = 1.05 }
if ($pumpScale -gt 2.0) { $pumpScale = 2.0 }
$customSize = [double]$cfg['customSize']
if ($customSize -lt 24) { $customSize = 24 }
if ($customSize -gt 240) { $customSize = 240 }
$drawing = @()
foreach ($st in @($cfg['drawing'])) {
    if ($null -eq $st) { continue }
    $pts = @()
    foreach ($p in @($st.points)) {
        if ($null -eq $p) { continue }
        $pts += ,@(
            [Math]::Min(1.0, [Math]::Max(0.0, [double]$p[0])),
            [Math]::Min(1.0, [Math]::Max(0.0, [double]$p[1]))
        )
    }
    $w = [double]$st.width
    if ($w -le 0) { $w = 0.02 }
    if ($pts.Count) {
        $drawing += [pscustomobject]@{ points = $pts; width = $w }
    }
}
if ($style -eq 'Custom' -and -not $drawing.Count) { $style = 'Cross' }
$colorHex = [string]$cfg['color']
if ($colorHex -notmatch '^#[0-9A-Fa-f]{6}$') { $colorHex = '#38BDF8' }

if ($ParseOnly) {
    'crosshair parse ok'
    exit
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$created = $false
$mutex = New-Object System.Threading.Mutex($false, 'Local\TeshiiCrosshairOverlay', [ref]$created)
if (-not $created) { exit }

$color = [System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($colorHex)
$brush = New-Object System.Windows.Media.SolidColorBrush -ArgumentList $color
$brush.Freeze()
$outlineColor = [System.Windows.Media.Color]::FromArgb(190, 0, 0, 0)
$outlineBrush = New-Object System.Windows.Media.SolidColorBrush -ArgumentList $outlineColor
$outlineBrush.Freeze()

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="260" Height="260" WindowStyle="None" AllowsTransparency="True"
        Background="Transparent" Topmost="True" ShowInTaskbar="False"
        ResizeMode="NoResize" ShowActivated="False" Focusable="False">
  <Canvas x:Name="Root" Width="260" Height="260" Background="Transparent"/>
</Window>
"@

$win = [Windows.Markup.XamlReader]::Parse($xaml)
$canvas = $win.FindName('Root')
$win.WindowStartupLocation = 'Manual'
$win.Left = [Math]::Round(([System.Windows.SystemParameters]::PrimaryScreenWidth - $win.Width) / 2)
$win.Top = [Math]::Round(([System.Windows.SystemParameters]::PrimaryScreenHeight - $win.Height) / 2)
$canvas.Opacity = $opacity / 100
[System.Windows.Media.RenderOptions]::SetEdgeMode($canvas, [System.Windows.Media.EdgeMode]::Aliased)

$script:pump = New-Object System.Windows.Media.ScaleTransform(1.0, 1.0, 130, 130)
$canvas.RenderTransform = $script:pump

function Invoke-CrosshairPump {
    if (-not $pump) { return }
    if (-not $win.IsVisible) { return }
    $ease = New-Object System.Windows.Media.Animation.QuadraticEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    foreach ($prop in @([System.Windows.Media.ScaleTransform]::ScaleXProperty, [System.Windows.Media.ScaleTransform]::ScaleYProperty)) {
        $anim = New-Object System.Windows.Media.Animation.DoubleAnimation
        $anim.From = 1.0
        $anim.To = $pumpScale
        $anim.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(75))
        $anim.AutoReverse = $true
        $anim.EasingFunction = $ease
        $script:pump.BeginAnimation($prop, $anim)
    }
}

$script:wasDown = $false
$clickTimer = New-Object System.Windows.Threading.DispatcherTimer
$clickTimer.Interval = [TimeSpan]::FromMilliseconds(24)
$clickTimer.Add_Tick({
    try {
        $down = (([int][TeshiiCross.Native]::GetAsyncKeyState(0x01)) -band 0x8000) -ne 0
        if (-not $down) { $down = (([int][TeshiiCross.Native]::GetAsyncKeyState(0x02)) -band 0x8000) -ne 0 }
        if (-not $down) { $down = (([int][TeshiiCross.Native]::GetAsyncKeyState(0x04)) -band 0x8000) -ne 0 }
        if ($down -and -not $script:wasDown) { Invoke-CrosshairPump }
        $script:wasDown = $down
    } catch { }
})
$clickTimer.Start()
$win.Add_Closed({ $clickTimer.Stop() })

if (-not ('TeshiiCross.Native' -as [type])) {
    Add-Type -Namespace TeshiiCross -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
[DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
[DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
[DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
'@
}

$script:cw = 130.0
$script:ch = 130.0

function Add-Line([double]$x1, [double]$y1, [double]$x2, [double]$y2, $b, [double]$t) {
    $line = New-Object System.Windows.Shapes.Line
    $line.X1 = $x1; $line.Y1 = $y1; $line.X2 = $x2; $line.Y2 = $y2
    $line.Stroke = $b
    $line.StrokeThickness = $t
    $line.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
    $line.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
    $line.SnapsToDevicePixels = $true
    $canvas.Children.Add($line) | Out-Null
}

function Add-Circle([double]$radius, $b, [double]$t, [bool]$fill) {
    $e = New-Object System.Windows.Shapes.Ellipse
    $e.Width = $radius * 2
    $e.Height = $radius * 2
    [System.Windows.Controls.Canvas]::SetLeft($e, $script:cw - $radius)
    [System.Windows.Controls.Canvas]::SetTop($e, $script:ch - $radius)
    $e.Stroke = $b
    $e.StrokeThickness = $t
    if ($fill) { $e.Fill = $b } else { $e.Fill = $null }
    $canvas.Children.Add($e) | Out-Null
}

function Add-DrawnPass($b, [double]$extra) {
    if (-not $drawing.Count) { return }
    $left = $script:cw - $customSize / 2
    $top = $script:ch - $customSize / 2
    foreach ($st in $drawing) {
        $thick = [Math]::Max(1.0, [double]$st.width * $customSize) + $extra
        if ($st.points.Count -ge 2) {
            $pl = New-Object System.Windows.Shapes.Polyline
            $pc = New-Object System.Windows.Media.PointCollection
            foreach ($p in $st.points) {
                $pt = New-Object System.Windows.Point -ArgumentList `
                    ([double]$left + [double]$p[0] * $customSize), `
                    ([double]$top + [double]$p[1] * $customSize)
                $pc.Add($pt) | Out-Null
            }
            $pl.Points = $pc
            $pl.Stroke = $b
            $pl.StrokeThickness = $thick
            $pl.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
            $pl.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
            $pl.StrokeLineJoin = [System.Windows.Media.PenLineJoin]::Round
            $pl.SnapsToDevicePixels = $true
            $canvas.Children.Add($pl) | Out-Null
        } else {
            $pt = $st.points[0]
            $x = [double]$left + [double]$pt[0] * $customSize
            $y = [double]$top + [double]$pt[1] * $customSize
            $e = New-Object System.Windows.Shapes.Ellipse
            $e.Width = $thick
            $e.Height = $thick
            [System.Windows.Controls.Canvas]::SetLeft($e, $x - $thick / 2)
            [System.Windows.Controls.Canvas]::SetTop($e, $y - $thick / 2)
            $e.Fill = $b
            $canvas.Children.Add($e) | Out-Null
        }
    }
}

function Draw-Pass($b, [double]$t) {
    switch ($style) {
        'Circle' {
            Add-Circle $size $b $t $false
        }
        'T' {
            Add-Line ($script:cw - $gap) $script:ch ($script:cw - $gap - $size) $script:ch $b $t
            Add-Line ($script:cw + $gap) $script:ch ($script:cw + $gap + $size) $script:ch $b $t
            Add-Line $script:cw ($script:ch + $gap) $script:cw ($script:ch + $gap + $size) $b $t
        }
        'X' {
            $near = $gap / [Math]::Sqrt(2)
            $far = ($gap + $size) / [Math]::Sqrt(2)
            Add-Line ($script:cw - $far) ($script:ch - $far) ($script:cw - $near) ($script:ch - $near) $b $t
            Add-Line ($script:cw + $near) ($script:ch - $near) ($script:cw + $far) ($script:ch - $far) $b $t
            Add-Line ($script:cw - $near) ($script:ch + $near) ($script:cw - $far) ($script:ch + $far) $b $t
            Add-Line ($script:cw + $near) ($script:ch + $near) ($script:cw + $far) ($script:ch + $far) $b $t
        }
        default {
            Add-Line ($script:cw - $gap) $script:ch ($script:cw - $gap - $size) $script:ch $b $t
            Add-Line ($script:cw + $gap) $script:ch ($script:cw + $gap + $size) $script:ch $b $t
            Add-Line $script:cw ($script:ch - $gap) $script:cw ($script:ch - $gap - $size) $b $t
            Add-Line $script:cw ($script:ch + $gap) $script:cw ($script:ch + $gap + $size) $b $t
        }
    }
}

if ($style -eq 'Dot') {
    if ($outline) { Add-Circle ([Math]::Max(2.2, $thickness + 1.2)) $outlineBrush 0 $true }
    Add-Circle ([Math]::Max(1.6, $thickness)) $brush 0 $true
} elseif ($style -eq 'Custom') {
    if ($outline) { Add-DrawnPass $outlineBrush ([Math]::Max(1.8, $customSize * 0.012)) }
    Add-DrawnPass $brush 0
} else {
    if ($outline) { Draw-Pass $outlineBrush ($thickness + 2.4) }
    Draw-Pass $brush $thickness
}

$win.Add_SourceInitialized({
    $helper = New-Object System.Windows.Interop.WindowInteropHelper($win)
    $hwnd = $helper.Handle
    $ex = [TeshiiCross.Native]::GetWindowLong($hwnd, -20)
    $newEx = $ex -bor 0x20 -bor 0x80000 -bor 0x80 -bor 0x08000000
    [TeshiiCross.Native]::SetWindowLong($hwnd, -20, $newEx) | Out-Null
    [TeshiiCross.Native]::RegisterHotKey($hwnd, 0x7A11, 0x3, 0x58) | Out-Null
    [TeshiiCross.Native]::RegisterHotKey($hwnd, 0x7A12, 0x3, 0x51) | Out-Null
    $source = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
    $source.AddHook({
        param($h, $msg, $w, $l, [ref]$handled)
        if ($msg -eq 0x0312) {
            $id = $w.ToInt32()
            if ($id -eq 0x7A11) {
                if ($win.IsVisible) { $win.Hide() } else { $win.Show(); $win.Topmost = $true }
                $handled.Value = $true
            } elseif ($id -eq 0x7A12) {
                $win.Close()
                $handled.Value = $true
            }
        }
        return [IntPtr]::Zero
    })
})

[void]$win.ShowDialog()
