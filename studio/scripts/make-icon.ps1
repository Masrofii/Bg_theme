Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = [System.Drawing.Bitmap]::new($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

function New-RoundedRect {
    param([single]$x, [single]$y, [single]$w, [single]$h, [single]$r)
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

# Obsidian plate with a hairline rim.
$pad = 34.0
$plate = New-RoundedRect $pad $pad ($size - $pad * 2) ($size - $pad * 2) 210
$plateBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
    [System.Drawing.PointF]::new(0, 0),
    [System.Drawing.PointF]::new($size, $size),
    [System.Drawing.Color]::FromArgb(255, 20, 29, 32),
    [System.Drawing.Color]::FromArgb(255, 6, 10, 12))
$g.FillPath($plateBrush, $plate)
$rim = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(70, 96, 120, 126), 5)
$g.DrawPath($rim, $plate)

# Cyan halo behind the mark.
$haloPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$haloPath.AddEllipse(200, 200, 624, 624)
$halo = [System.Drawing.Drawing2D.PathGradientBrush]::new($haloPath)
$halo.CenterColor = [System.Drawing.Color]::FromArgb(58, 34, 211, 238)
$halo.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 34, 211, 238))
$g.FillPath($halo, $haloPath)

# Primary sparkle, sampled from the app logo path (24x24 viewBox).
$scale = ($size * 0.72) / 24.0
$offset = ($size - 24.0 * $scale) / 2.0
function P([double]$x, [double]$y) {
    return [System.Drawing.PointF]::new([single]($offset + $x * $scale), [single]($offset + $y * $scale))
}

$sparkle = [System.Drawing.Drawing2D.GraphicsPath]::new()
$sparkle.StartFigure()
$sparkle.AddBezier((P 12 1.75), (P 12.55 5.45), (P 14.55 7.45), (P 18.25 8.0))
$sparkle.AddBezier((P 18.25 8.0), (P 14.55 8.55), (P 12.55 10.55), (P 12 14.25))
$sparkle.AddBezier((P 12 14.25), (P 11.45 10.55), (P 9.45 8.55), (P 5.75 8.0))
$sparkle.AddBezier((P 5.75 8.0), (P 9.45 7.45), (P 11.45 5.45), (P 12 1.75))
$sparkle.CloseFigure()

$brush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
    (P 4 2), (P 20 22),
    [System.Drawing.Color]::FromArgb(255, 138, 235, 255),
    [System.Drawing.Color]::FromArgb(255, 34, 211, 238))
$g.FillPath($brush, $sparkle)

# Secondary sparkle.
$small = [System.Drawing.Drawing2D.GraphicsPath]::new()
$small.StartFigure()
$small.AddBezier((P 12 15.6), (P 12.38 18.13), (P 13.75 19.5), (P 16.28 19.88))
$small.AddBezier((P 16.28 19.88), (P 13.75 20.26), (P 12.38 21.63), (P 12 24.16))
$small.AddBezier((P 12 24.16), (P 11.62 21.63), (P 10.25 20.26), (P 7.72 19.88))
$small.AddBezier((P 7.72 19.88), (P 10.25 19.5), (P 11.62 18.13), (P 12 15.6))
$small.CloseFigure()
$smallAlpha = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(184, 34, 211, 238))
$g.FillPath($smallAlpha, $small)

$dot = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(230, 34, 211, 238))
$dotPoint = P 15.7 15.7
$g.FillEllipse($dot, $dotPoint.X, $dotPoint.Y, [single](3.8 * $scale), [single](3.8 * $scale))

$g.Dispose()

$target = Join-Path $PSScriptRoot '..\icon-source.png'
$resolved = [System.IO.Path]::GetFullPath($target)
$bmp.Save($resolved, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output $resolved
Write-Output (Get-Item $resolved).Length
