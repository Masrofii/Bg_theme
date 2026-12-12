$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$masterPng = Join-Path $root 'TeshiiSetup.png'
$icoPath = Join-Path $root 'TeshiiSetup.ico'

function New-RoundPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

$S = 1024
$bmp = New-Object System.Drawing.Bitmap($S, $S, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
$g.Clear([System.Drawing.Color]::Transparent)

$rect = New-Object System.Drawing.RectangleF(24, 24, 976, 976)
$bgPath = New-RoundPath 24 24 976 976 210

$c1 = [System.Drawing.Color]::FromArgb(255, 28, 28, 33)
$c2 = [System.Drawing.Color]::FromArgb(255, 7, 7, 9)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
$g.FillPath($bgBrush, $bgPath)

# deep crimson halo behind the mark
$haloPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$haloPath.AddEllipse(168, 118, 688, 688)
$halo = New-Object System.Drawing.Drawing2D.PathGradientBrush($haloPath)
$halo.CenterColor = [System.Drawing.Color]::FromArgb(68, 230, 28, 28)
$halo.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 230, 28, 28))
$g.FillPath($halo, $haloPath)

# thin inner rim
$innerPath = New-RoundPath 52 52 920 920 184
$innerPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(40, 255, 255, 255), 3)
$g.DrawPath($innerPen, $innerPath)

# T shadow then monogram
$shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 0, 0, 0))
$barShadow = New-RoundPath 288 248 484 150 34
$stemShadow = New-RoundPath 455 378 150 300 28
$g.FillPath($shadowBrush, $barShadow)
$g.FillPath($shadowBrush, $stemShadow)

$tBounds = New-Object System.Drawing.RectangleF(270, 226, 520, 470)
$tBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($tBounds, [System.Drawing.Color]::White, [System.Drawing.Color]::FromArgb(255, 226, 221, 218), [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
$barPath = New-RoundPath 270 230 484 150 34
$stemPath = New-RoundPath 437 360 150 320 28
$g.FillPath($tBrush, $barPath)
$g.FillPath($tBrush, $stemPath)

# cyan install arrow
$arrowPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$arrowPath.AddPolygon(@(
    (New-Object System.Drawing.PointF(482, 714)),
    (New-Object System.Drawing.PointF(542, 714)),
    (New-Object System.Drawing.PointF(542, 804)),
    (New-Object System.Drawing.PointF(614, 804)),
    (New-Object System.Drawing.PointF(512, 908)),
    (New-Object System.Drawing.PointF(410, 804)),
    (New-Object System.Drawing.PointF(482, 804))
))
$arrowBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.RectangleF(410, 714, 204, 194)),
    [System.Drawing.Color]::FromArgb(255, 125, 226, 255),
    [System.Drawing.Color]::FromArgb(255, 56, 189, 248),
    [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
$g.FillPath($arrowBrush, $arrowPath)

# outer crimson rim
$rimPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(235, 230, 28, 28), 16)
$g.DrawPath($rimPen, $bgPath)

$bmp.Save($masterPng, [System.Drawing.Imaging.ImageFormat]::Png)

# ------------------------------------------------------------------
#  multi-size .ico with PNG frames (Vista+)
# ------------------------------------------------------------------
$sizes = @(16, 24, 32, 48, 64, 128, 256)
$frames = New-Object System.Collections.ArrayList
foreach ($size in $sizes) {
    $small = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $sg = [System.Drawing.Graphics]::FromImage($small)
    $sg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $sg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $sg.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $sg.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $sg.Clear([System.Drawing.Color]::Transparent)
    $dest = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
    $sg.DrawImage($bmp, $dest, 0, 0, $S, $S, [System.Drawing.GraphicsUnit]::Pixel)
    $sg.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $small.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    [void]$frames.Add(@{ Size = $size; Bytes = $ms.ToArray() })
    $ms.Dispose()
    $small.Dispose()
}

$fs = [System.IO.File]::Create($icoPath)
$bw = New-Object System.IO.BinaryWriter($fs)
try {
    $bw.Write([UInt16]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]$frames.Count)
    $offset = 6 + (16 * $frames.Count)
    foreach ($f in $frames) {
        $w = if ($f.Size -ge 256) { 0 } else { $f.Size }
        $bw.Write([byte]$w)
        $bw.Write([byte]$w)
        $bw.Write([byte]0)
        $bw.Write([byte]0)
        $bw.Write([UInt16]1)
        $bw.Write([UInt16]32)
        $bw.Write([UInt32]$f.Bytes.Length)
        $bw.Write([UInt32]$offset)
        $offset += $f.Bytes.Length
    }
    foreach ($f in $frames) { $bw.Write($f.Bytes) }
} finally {
    $bw.Dispose()
    $fs.Dispose()
}

$g.Dispose()
$bmp.Dispose()
"master: $masterPng"
"icon:   $icoPath"
Get-Item $masterPng, $icoPath | ForEach-Object { "{0}  {1:N0} bytes" -f $_.Name, $_.Length }