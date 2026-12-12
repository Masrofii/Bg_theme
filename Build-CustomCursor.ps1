param(
    [string]$Json = '',
    [string]$Name = 'Drawn',
    [string]$InnerRgb = '',
    [string]$OuterRgb = '',
    [string]$BgRgb = '',
    [switch]$Quiet,
    [switch]$ParseOnly
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
if (-not $Json) { $Json = Join-Path $Root 'custom-cursor.json' }
if (-not (Test-Path -LiteralPath $Json)) { throw "Drawing file not found: $Json" }

function Convert-Rgb([string]$Text) {
    if (-not $Text) { return $null }
    $p = $Text -split ','
    if ($p.Count -lt 3) { throw "Bad RGB value: $Text" }
    return @([int]$p[0], [int]$p[1], [int]$p[2])
}

$inner = Convert-Rgb $InnerRgb
$outer = Convert-Rgb $OuterRgb
$bg    = Convert-Rgb $BgRgb
if (-not $inner) { $inner = @(232, 188, 112) }
if (-not $outer) { $outer = @(226, 34, 38) }
if (-not $bg)    { $bg    = @(32, 18, 12) }

$j = Get-Content -LiteralPath $Json -Raw | ConvertFrom-Json
$strokes = @()
foreach ($s in @($j.strokes)) {
    $pts = @()
    foreach ($p in @($s.points)) {
        if ($null -eq $p) { continue }
        $x = [Math]::Min(1.0, [Math]::Max(0.0, [double]$p[0]))
        $y = [Math]::Min(1.0, [Math]::Max(0.0, [double]$p[1]))
        $pts += ,@($x, $y)
    }
    if (-not $pts.Count) { continue }
    $w = [double]$s.width
    if ($w -le 0) { $w = 0.05 }
    $w = [Math]::Min(0.5, [Math]::Max(0.005, $w))
    $strokes += [pscustomobject]@{ points = $pts; width = $w }
}
if (-not $strokes.Count) { throw 'The drawing has no strokes yet.' }

$hotX = 0.08; $hotY = 0.08
if ($null -ne $j.hotspot) {
    $hotX = [Math]::Min(1.0, [Math]::Max(0.0, [double]$j.hotspot[0]))
    $hotY = [Math]::Min(1.0, [Math]::Max(0.0, [double]$j.hotspot[1]))
}

if ($ParseOnly) {
    "custom cursor parse ok - $($strokes.Count) strokes"
    exit
 }

$outRoot = Join-Path $Root 'Cursors'
$dir = Join-Path $outRoot $Name
New-Item -ItemType Directory -Force -Path $dir | Out-Null

function New-CustomBitmap([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $cIn  = [System.Drawing.Color]::FromArgb(255, $inner[0], $inner[1], $inner[2])
    $cOut = [System.Drawing.Color]::FromArgb(255, $outer[0], $outer[1], $outer[2])
    $cDark = [System.Drawing.Color]::FromArgb(235, 4, 6, 9)
    $p1 = New-Object System.Drawing.PointF([single]0, [single]0)
    $p2 = New-Object System.Drawing.PointF([single]$size, [single]$size)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($p1, $p2, $cIn, $cOut)

    $outlinePens = @()
    $fillPens = @()
    foreach ($s in $strokes) {
        $w = [single]([double]$s.width * $size)
        $ow = [single]($w + [Math]::Max(2.0, $size * 0.045))
        $pen = New-Object System.Drawing.Pen($cDark, $ow)
        $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $outlinePens += $pen
        $fp = New-Object System.Drawing.Pen($grad, [single][Math]::Max(1.0, $w))
        $fp.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $fp.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $fp.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $fillPens += $fp
    }

    for ($pass = 0; $pass -lt 2; $pass++) {
        $pens = if ($pass -eq 0) { $outlinePens } else { $fillPens }
        for ($i = 0; $i -lt $strokes.Count; $i++) {
            $s = $strokes[$i]
            $pen = $pens[$i]
            $pts = @()
            foreach ($p in $s.points) {
                $pts += New-Object System.Drawing.PointF([single]($p[0] * $size), [single]($p[1] * $size))
            }
            if ($pts.Count -ge 2) {
                $g.DrawLines($pen, [System.Drawing.PointF[]]$pts)
            } else {
                $r = [Math]::Max(1.0, [double]$pen.Width / 2.0)
                $x = [single]($pts[0].X - $r)
                $y = [single]($pts[0].Y - $r)
                $d = [single]($r * 2.0)
                $brush = if ($pass -eq 0) { New-Object System.Drawing.SolidBrush($cDark) } else { $grad }
                $g.FillEllipse($brush, $x, $y, $d, $d)
                if ($pass -eq 0) { $brush.Dispose() }
            }
        }
    }

    foreach ($p in $outlinePens) { $p.Dispose() }
    foreach ($p in $fillPens) { $p.Dispose() }
    $grad.Dispose()
    $g.Dispose()
    return $bmp
}

function Set-I32([byte[]]$arr, [int]$off, [int]$value) {
    [Array]::Copy([BitConverter]::GetBytes([int]$value), 0, $arr, $off, 4)
}
function Set-I16([byte[]]$arr, [int]$off, [int]$value) {
    [Array]::Copy([BitConverter]::GetBytes([int16]$value), 0, $arr, $off, 2)
}

function Write-Cur([string]$path) {
    $sizes = @(32, 48, 64, 96)
    $images = New-Object System.Collections.Generic.List[byte[]]
    $hotspots = New-Object System.Collections.Generic.List[int[]]
    foreach ($sz in $sizes) {
        $bmp = New-CustomBitmap $sz
        $stride = $sz * 4
        $maskStride = [int]([Math]::Floor(($sz + 31) / 32) * 4)
        $xor = New-Object 'byte[]' ($stride * $sz)
        for ($y = 0; $y -lt $sz; $y++) {
            $sy = $sz - 1 - $y
            for ($x = 0; $x -lt $sz; $x++) {
                $c = $bmp.GetPixel($x, $sy)
                $p = $y * $stride + $x * 4
                $xor[$p] = $c.B; $xor[$p + 1] = $c.G; $xor[$p + 2] = $c.R; $xor[$p + 3] = $c.A
            }
        }
        $mask = New-Object 'byte[]' ($maskStride * $sz)
        $imgSize = 40 + $xor.Length + $mask.Length
        $img = New-Object 'byte[]' $imgSize
        Set-I32 $img 0 40
        Set-I32 $img 4 $sz
        Set-I32 $img 8 ($sz * 2)
        Set-I16 $img 12 1
        Set-I16 $img 14 32
        Set-I32 $img 16 0
        Set-I32 $img 20 ($xor.Length + $mask.Length)
        [Array]::Copy($xor, 0, $img, 40, $xor.Length)
        [Array]::Copy($mask, 0, $img, 40 + $xor.Length, $mask.Length)
        $images.Add($img)
        $hx = [int][Math]::Min($sz - 1, [Math]::Max(0, [Math]::Round($hotX * $sz)))
        $hy = [int][Math]::Min($sz - 1, [Math]::Max(0, [Math]::Round($hotY * $sz)))
        $hotspots.Add(@($hx, $hy))
        $bmp.Dispose()
    }

    $count = $images.Count
    $headerSize = 6 + $count * 16
    $total = $headerSize
    foreach ($im in $images) { $total += $im.Length }
    $out = New-Object 'byte[]' $total
    Set-I16 $out 0 0
    Set-I16 $out 2 2
    Set-I16 $out 4 $count
    $offset = $headerSize
    for ($i = 0; $i -lt $count; $i++) {
        $e = 6 + $i * 16
        $sz = $sizes[$i]
        $out[$e] = [byte]$sz
        $out[$e + 1] = [byte]$sz
        $out[$e + 2] = 0
        $out[$e + 3] = 0
        Set-I16 $out ($e + 4) $hotspots[$i][0]
        Set-I16 $out ($e + 6) $hotspots[$i][1]
        Set-I32 $out ($e + 8) $images[$i].Length
        Set-I32 $out ($e + 12) $offset
        [Array]::Copy($images[$i], 0, $out, $offset, $images[$i].Length)
        $offset += $images[$i].Length
    }
    [System.IO.File]::WriteAllBytes($path, $out)
}

function Get-CurPreview([string]$path, [string]$out) {
    $b = [System.IO.File]::ReadAllBytes($path)
    $count = [BitConverter]::ToUInt16($b, 4)
    for ($e = 0; $e -lt $count; $e++) {
        $o = 6 + $e * 16
        $w = [int]$b[$o]; if ($w -eq 0) { $w = 256 }
        if ($w -ne 64) { continue }
        $imgOff = [int][BitConverter]::ToUInt32($b, $o + 12)
        $xorOff = $imgOff + 40
        $stride = $w * 4
        $bmp = New-Object System.Drawing.Bitmap $w, $w, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        for ($y = 0; $y -lt $w; $y++) {
            for ($x = 0; $x -lt $w; $x++) {
                $p = $xorOff + ($w - 1 - $y) * $stride + $x * 4
                $bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($b[$p+3], $b[$p+2], $b[$p+1], $b[$p]))
            }
        }
        $scale = 4
        $big = New-Object System.Drawing.Bitmap ($w * $scale), ($w * $scale)
        $g = [System.Drawing.Graphics]::FromImage($big)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        $g.Clear([System.Drawing.Color]::FromArgb(255, $bg[0], $bg[1], $bg[2]))
        $g.DrawImage($bmp, 0, 0, $w * $scale, $w * $scale)
        $big.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $big.Dispose(); $bmp.Dispose()
        return
    }
}

Write-Cur (Join-Path $dir 'Arrow.cur')
Copy-Item (Join-Path $dir 'Arrow.cur') (Join-Path $dir 'Hand.cur') -Force
Get-CurPreview (Join-Path $dir 'Arrow.cur') (Join-Path $dir 'preview.png')

[System.IO.File]::WriteAllText((Join-Path $dir 'drawing.json'), (Get-Content -LiteralPath $Json -Raw), (New-Object System.Text.UTF8Encoding($false)))

if (-not $Quiet) {
    "Drawn cursor built: $dir"
}
