param(
    [switch]$ThumbnailOnly,
    [switch]$NoApply
)

$ErrorActionPreference = 'Stop'

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
$StorageLib = Join-Path $PSScriptRoot 'Teshii.Storage.ps1'
if (-not (Test-Path -LiteralPath $StorageLib)) { throw 'Teshii.Storage.ps1 is missing next to Build-CarWallpaper.ps1' }
. $StorageLib
$Source = Join-Path $Root 'setup-assets\wallpapers\night-city-jdm'
if (-not (Test-Path -LiteralPath (Join-Path $Source 'index.html'))) {
    $Source = Join-Path $PSScriptRoot 'setup-assets\wallpapers\night-city-jdm'
}
if (-not (Test-Path -LiteralPath (Join-Path $Source 'index.html'))) {
    throw 'night-city-jdm assets not found'
}

$Library = Join-Path $env:LOCALAPPDATA 'Lively Wallpaper\Library\wallpapers\teshii-night-city-jdm'
$LastApplied = Join-Path $Root 'last-applied.json'
$LogFile = Join-Path $Root 'build.log'

function Write-BuildLog([string]$Text) {
    $line = "$(Get-Date -Format 'HH:mm:ss')  $Text"
    try { Add-Content -LiteralPath $LogFile -Value $line } catch { }
    Write-Host $line
}

function New-PointF([double]$x, [double]$y) {
    return New-Object System.Drawing.PointF([single]$x, [single]$y)
}

function Write-SceneThumbnail([string]$Path, [int]$Width = 1280, [int]$Height = 720) {
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap $Width, $Height, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    $horizon = [int]($Height * 0.60)
    $sky = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(0, 0)),
        (New-Object System.Drawing.Point(0, $horizon)),
        [System.Drawing.Color]::FromArgb(4, 6, 13),
        [System.Drawing.Color]::FromArgb(52, 26, 48))
    $g.FillRectangle($sky, 0, 0, $Width, $horizon + 4)

    $moon = New-Object System.Drawing.Drawing2D.GraphicsPath
    $moon.AddEllipse($Width * 0.73, $Height * 0.07, $Height * 0.16, $Height * 0.16)
    $mg = New-Object System.Drawing.Drawing2D.PathGradientBrush($moon)
    $mg.CenterColor = [System.Drawing.Color]::FromArgb(90, 210, 225, 255)
    $mg.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 150, 170, 255))
    $g.FillPath($mg, $moon)

    $rng = New-Object System.Random 51917
    for ($i = 0; $i -lt 58; $i++) {
        $w = 14 + $rng.Next(72)
        $h = 22 + $rng.Next(170)
        $x = $rng.Next(-20, $Width + 20)
        $y = $horizon - $h
        $shade = 9 + $rng.Next(10)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, $shade, $shade + 2, $shade + 8))), $x, $y, $w, $h + 2)
        $cols = [Math]::Max(2, [int]($w / 11))
        $rows = [Math]::Max(3, [int]($h / 15))
        for ($r = 0; $r -lt $rows; $r++) {
            for ($c = 0; $c -lt $cols; $c++) {
                if ($rng.NextDouble() -lt 0.55) { continue }
                $a = 40 + $rng.Next(120)
                $col = if ($rng.NextDouble() -lt 0.28) { [System.Drawing.Color]::FromArgb($a, 255, 194, 120) } else { [System.Drawing.Color]::FromArgb($a, 90, 205, 255) }
                $g.FillRectangle((New-Object System.Drawing.SolidBrush($col)), $x + 3 + $c * ($w - 6) / $cols, $y + 5 + $r * ($h - 8) / $rows, [Math]::Max(1.2, ($w - 6) / $cols * 0.42), 2.3)
            }
        }
    }

    # side buildings
    $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 8, 11, 18))), 0, $horizon - 300, $Width * 0.28, 304)
    $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 8, 11, 18))), $Width * 0.76, $horizon - 300, $Width * 0.24, 304)

    $road = New-Object System.Drawing.Drawing2D.GraphicsPath
    $vx = $Width * 0.505
    $road.AddPolygon(@(
        (New-PointF ($vx - $Width * 0.055) $horizon),
        (New-PointF ($vx + $Width * 0.055) $horizon),
        (New-PointF ($Width * 1.24) $Height),
        (New-PointF (-$Width * 0.24) $Height)
    ))
    $rg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(0, $horizon)),
        (New-Object System.Drawing.Point(0, $Height)),
        [System.Drawing.Color]::FromArgb(255, 24, 25, 36),
        [System.Drawing.Color]::FromArgb(255, 3, 5, 9))
    $g.FillPath($rg, $road)

    # lane lines
    for ($lane = -1; $lane -le 1; $lane += 2) {
        for ($i = 0; $i -lt 9; $i++) {
            $t0 = [Math]::Pow($i / 9.0, 1.7)
            $t1 = [Math]::Pow(($i + 0.5) / 9.0, 1.7)
            $y0 = $horizon + ($Height - $horizon) * $t0
            $y1 = $horizon + ($Height - $horizon) * $t1
            $x0 = $vx + $lane * $Width * 0.055 * (1 + $t0 * 10)
            $x1 = $vx + $lane * $Width * 0.055 * (1 + $t1 * 10)
            $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 190, 220, 235), [single](1 + $t0 * 4))
            $g.DrawLine($pen, [single]$x0, [single]$y0, [single]$x1, [single]$y1)
            $pen.Dispose()
        }
    }

    # neon signs
    $signs = @(
        @{ X = 0.09; Y = 0.26; W = 0.050; H = 0.17; C = @(255, 61, 154); T = 'HOTEL'; V = $true },
        @{ X = 0.185; Y = 0.39; W = 0.080; H = 0.036; C = @(34, 211, 238); T = 'RAMEN'; V = $false },
        @{ X = 0.83; Y = 0.25; W = 0.052; H = 0.18; C = @(34, 211, 238); T = 'JDM'; V = $true },
        @{ X = 0.73; Y = 0.41; W = 0.085; H = 0.036; C = @(255, 61, 154); T = 'NIGHT'; V = $false }
    )
    foreach ($s in $signs) {
        $sx = $Width * $s.X; $sy = $Height * $s.Y; $sw = $Width * $s.W; $sh = $Height * $s.H
        $col = [System.Drawing.Color]::FromArgb(255, $s.C[0], $s.C[1], $s.C[2])
        for ($k = 3; $k -ge 1; $k--) {
            $glow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(18 * $k, $s.C[0], $s.C[1], $s.C[2]))
            $g.FillRectangle($glow, $sx - $k * 5, $sy - $k * 5, $sw + $k * 10, $sh + $k * 10)
            $glow.Dispose()
        }
        $g.FillRectangle((New-Object System.Drawing.SolidBrush($col)), [single]$sx, [single]$sy, [single]$sw, [single]$sh)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(205, 5, 8, 14))), [single]($sx + 3), [single]($sy + 3), [single]([Math]::Max(1, $sw - 6)), [single]([Math]::Max(1, $sh - 6)))
        $font = New-Object System.Drawing.Font('Bahnschrift', [single][Math]::Max(7, [Math]::Min(18, $sw * 0.38)), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $sf = New-Object System.Drawing.StringFormat
        $sf.Alignment = [System.Drawing.StringAlignment]::Center
        $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
        if ($s.V) {
            $chars = $s.T.ToCharArray()
            $step = ($sh - 8) / $chars.Length
            for ($ci = 0; $ci -lt $chars.Length; $ci++) {
                $rect = New-Object System.Drawing.RectangleF([single]$sx, [single]($sy + 4 + $step * $ci), [single]$sw, [single]$step)
                $g.DrawString([string]$chars[$ci], $font, (New-Object System.Drawing.SolidBrush($col)), $rect, $sf)
            }
        } else {
            $rect = New-Object System.Drawing.RectangleF([single]$sx, [single]$sy, [single]$sw, [single]$sh)
            $g.DrawString($s.T, $font, (New-Object System.Drawing.SolidBrush($col)), $rect, $sf)
        }
        $font.Dispose()
    }

    # neon road reflections
    foreach ($s in $signs) {
        $rs = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            (New-Object System.Drawing.Point(0, $horizon)),
            (New-Object System.Drawing.Point(0, $Height)),
            [System.Drawing.Color]::FromArgb(48, $s.C[0], $s.C[1], $s.C[2]),
            [System.Drawing.Color]::FromArgb(0, $s.C[0], $s.C[1], $s.C[2]))
        $rx = $Width * $s.X + $Width * $s.W / 2
        $g.FillRectangle($rs, [single]($rx - $Width * 0.012), $horizon, [single]($Width * 0.024), $Height - $horizon)
        $rs.Dispose()
    }

    # car
    $cx = $Width * 0.605
    $cy = $Height * 0.815
    $cs = [Math]::Min($Width / 1250.0, $Height / 720.0) * 0.95
    $state = $g.Save()
    $g.TranslateTransform([single]$cx, [single]$cy)
    $g.ScaleTransform([single]$cs, [single]$cs)

    $ug = New-Object System.Drawing.Drawing2D.GraphicsPath
    $ug.AddEllipse(-150, -8, 300, 42)
    $ub = New-Object System.Drawing.Drawing2D.PathGradientBrush($ug)
    $ub.CenterColor = [System.Drawing.Color]::FromArgb(90, 34, 211, 238)
    $ub.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 34, 211, 238))
    $g.FillPath($ub, $ug)

    $head = New-Object System.Drawing.Drawing2D.GraphicsPath
    $head.AddPolygon(@((New-PointF -124 8), (New-PointF -205 -20), (New-PointF -205 62), (New-PointF -124 34)))
    $hg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(-195, 20)),
        (New-Object System.Drawing.Point(-120, 20)),
        [System.Drawing.Color]::FromArgb(0, 255, 240, 205),
        [System.Drawing.Color]::FromArgb(48, 255, 240, 205))
    $g.FillPath($hg, $head)

    foreach ($wx in @(-84, 72)) {
        $tire = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 5, 7, 10))
        $g.FillEllipse($tire, [single]($wx - 23), [single]37, 46, 46)
        $rim = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            (New-Object System.Drawing.Point([int]($wx - 14), 46)),
            (New-Object System.Drawing.Point([int]($wx + 14), 70)),
            [System.Drawing.Color]::FromArgb(255, 185, 200, 212),
            [System.Drawing.Color]::FromArgb(255, 24, 31, 40))
        $g.FillEllipse($rim, [single]($wx - 14), [single]46, 28, 28)
        $hub = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 8, 11, 16))
        $g.FillEllipse($hub, [single]($wx - 5), [single]55, 10, 10)
    }

    $body = New-Object System.Drawing.Drawing2D.GraphicsPath
    $body.AddPolygon(@(
        (New-PointF -122 34), (New-PointF -145 26), (New-PointF -143 16), (New-PointF -140 4),
        (New-PointF -124 1), (New-PointF -103 -3), (New-PointF -82 0), (New-PointF -51 -6),
        (New-PointF -22 -24), (New-PointF 12 -38), (New-PointF 56 -34), (New-PointF 92 -30),
        (New-PointF 113 -12), (New-PointF 132 -1), (New-PointF 143 8), (New-PointF 157 20),
        (New-PointF 153 40), (New-PointF 143 55), (New-PointF 132 65), (New-PointF 110 64),
        (New-PointF -108 64), (New-PointF -126 62)
    ))
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(0, -40)),
        (New-Object System.Drawing.Point(0, 70)),
        [System.Drawing.Color]::FromArgb(255, 46, 56, 68),
        [System.Drawing.Color]::FromArgb(255, 4, 6, 10))
    $g.FillPath($bg, $body)
    $g.DrawPath((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(110, 130, 175, 200), [single]1.5)), $body)

    $glass = New-Object System.Drawing.Drawing2D.GraphicsPath
    $glass.AddPolygon(@(
        (New-PointF -76 2), (New-PointF -42 -5), (New-PointF -8 -28), (New-PointF 30 -38),
        (New-PointF 60 -30), (New-PointF 84 -24), (New-PointF 98 -3), (New-PointF 56 0),
        (New-PointF 16 -6), (New-PointF -20 4)
    ))
    $gg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(-70, -30)),
        (New-Object System.Drawing.Point(40, 6)),
        [System.Drawing.Color]::FromArgb(255, 8, 18, 28),
        [System.Drawing.Color]::FromArgb(255, 12, 44, 62))
    $g.FillPath($gg, $glass)
    $g.DrawPath((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(85, 135, 190, 220), [single]1.2)), $glass)

    $g.DrawLine((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(125, 160, 210, 240), [single]1.6)), [single]-12, [single]-30, [single]70, [single]-31)

    # taillights
    foreach ($lp in @(@(126, 20), @(141, 23), @(126, 36), @(141, 39))) {
        for ($k = 3; $k -ge 1; $k--) {
            $glow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(20 * $k, 255, 43, 69))
            $r = 6.2 + $k * 3.2
            $g.FillEllipse($glow, [single]($lp[0] - $r), [single]($lp[1] - $r), [single]($r * 2), [single]($r * 2))
        }
        $g.FillEllipse((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 43, 69))), [single]($lp[0] - 6), [single]($lp[1] - 6), 12, 12)
        $g.FillEllipse((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 235, 235))), [single]($lp[0] - 2), [single]($lp[1] - 2), 4, 4)
    }

    $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 201, 213, 222))), 112, 44, 26, 10)
    $plateFont = New-Object System.Drawing.Font('Bahnschrift', 7, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString('TESHI', $plateFont, (New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 16, 22, 28))), 113, 44)
    $plateFont.Dispose()

    $g.Restore($state)

    # rain
    $rainPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(42, 175, 215, 245), [single]1)
    $rrng = New-Object System.Random 9973
    for ($i = 0; $i -lt 340; $i++) {
        $x = $rrng.Next(0, $Width)
        $y = $rrng.Next(0, $Height)
        $len = 8 + $rrng.Next(26)
        $g.DrawLine($rainPen, $x, $y, $x - 7, $y + $len)
    }
    $rainPen.Dispose()

    # vignette
    $vig = New-Object System.Drawing.Drawing2D.GraphicsPath
    $vig.AddRectangle((New-Object System.Drawing.Rectangle(0, 0, $Width, $Height)))
    $vg = New-Object System.Drawing.Drawing2D.PathGradientBrush($vig)
    $vg.CenterColor = [System.Drawing.Color]::FromArgb(0, 0, 0, 0)
    $vg.SurroundColors = @([System.Drawing.Color]::FromArgb(145, 0, 0, 0))
    $g.FillPath($vg, $vig)

    $jpgCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
    $params = New-Object System.Drawing.Imaging.EncoderParameters 1
    $params.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]88)
    New-Item -ItemType Directory -Force -Path (Split-Path $Path -Parent) | Out-Null
    $bmp.Save($Path, $jpgCodec, $params)
    $params.Dispose(); $g.Dispose(); $bmp.Dispose()
}

if ($ThumbnailOnly) {
    Write-SceneThumbnail (Join-Path $Source 'thumbnail.jpg')
    Write-Host "thumbnail written to $Source\thumbnail.jpg"
    return
}

New-Item -ItemType Directory -Force -Path $Library | Out-Null
Copy-Item -Path (Join-Path $Source '*') -Destination $Library -Recurse -Force
if (-not (Test-Path -LiteralPath (Join-Path $Library 'index.html'))) {
    throw 'The night-city scene did not copy correctly (index.html is missing).'
}

$thumb = Join-Path $Library 'thumbnail.jpg'
if (-not (Test-Path -LiteralPath $thumb)) {
    Write-SceneThumbnail $thumb
}
if (-not (Test-Path -LiteralPath $thumb) -or (Get-Item -LiteralPath $thumb).Length -lt 1024) {
    throw 'The scene thumbnail could not be generated.'
}

$info = [ordered]@{
    AppVersion = '2.2.1.0'
    Title      = 'Night City JDM - Rain'
    Thumbnail  = 'thumbnail.jpg'
    Preview    = $null
    Desc       = 'Rainy neon street, idling JDM coupe, procedural rain, wet reflections and synthesized engine ambience.'
    Author     = 'TeshiiLatte'
    License    = ''
    Contact    = ''
    Type       = 1
    FileName   = 'index.html'
    Arguments  = $null
    IsAbsolutePath = $false
    Tags       = @('car', 'jdm', 'rain', 'neon', 'night', 'teshii')
    Version    = 1
}
Write-JsonFileAtomic -Path (Join-Path $Library 'LivelyInfo.json') -Data $info -Depth 4

$palette = [ordered]@{
    red   = '34,211,238,255'
    gold  = '255,61,154,255'
    line  = '34,211,238,130'
    panel = '6,10,18,188'
    dot   = '#22D3EE'
    label = 'Night city neon'
}
Write-JsonFileAtomic -Path (Join-Path $Library 'palette.json') -Data $palette -Depth 4

if ($NoApply) {
    Write-BuildLog 'scene staged without applying'
    return
}

$lively = Get-LivelyInstall
if (-not $lively.Found -or -not $lively.Exe) {
    throw 'Lively Wallpaper is not installed or its executable could not be found. The scene was staged but was not applied.'
}
if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
    Start-Process -FilePath $lively.LaunchTarget
    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Milliseconds 250
        if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -gt 0) { break }
    }
    if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
        throw 'Lively did not start. The scene was staged but was not applied.'
    }
}

Write-BuildLog 'applying night city JDM scene...'
& $lively.Exe setwp --file $Library
$applyCode = $LASTEXITCODE
if ($applyCode -ne 0) {
    Start-Sleep -Seconds 1
    & $lively.Exe setwp --file $Library
    $applyCode = $LASTEXITCODE
}
if ($applyCode -ne 0) {
    throw "Lively refused the scene (setwp exit $applyCode). The previous wallpaper was left alone."
}
Start-Sleep -Seconds 2
try { & $lively.Exe --showApp false 2>$null | Out-Null } catch { }
Start-Sleep -Milliseconds 500

$last = [ordered]@{
    id        = 'night-city-jdm'
    title     = 'Night City JDM - Rain'
    library   = $Library
    duration  = 0
    appliedAt = (Get-Date).ToString('s')
    palette   = $palette
}
Write-JsonFileAtomic -Path $LastApplied -Data $last -Depth 5
Write-BuildLog 'night city JDM applied'
