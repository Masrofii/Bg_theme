param(
    [string]$Name = '',
    [string]$InnerRgb = '',
    [string]$OuterRgb = '',
    [string]$BgRgb = '',
    [string]$Shapes = 'Classic,Dot,Ring,Cross,Blade',
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Docs    = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$root    = Join-Path $Docs 'Teshii'
$outRoot = Join-Path $root 'Cursors'
$srcDir  = Join-Path $Docs 'Mavuika\backup\cursors'
if (-not (Test-Path (Join-Path $srcDir 'Arrow.cur'))) {
    $alt = Join-Path $root 'setup-assets\mavuika\backup\cursors'
    if (Test-Path (Join-Path $alt 'Arrow.cur')) { $srcDir = $alt }
}
New-Item -ItemType Directory -Force -Path $outRoot | Out-Null

$themes = @(
    @{ Name = 'Gold';   Inner = @(232,188,112); Outer = @(226, 34, 38); Bg = @(32,18,12);  Label = 'gold + crimson' },
    @{ Name = 'Frost';  Inner = @(216,240,255); Outer = @( 56,189,248); Bg = @( 8,20,30);  Label = 'ice blue' },
    @{ Name = 'Violet'; Inner = @(240,200,255); Outer = @(168, 85,247); Bg = @(18,10,24);  Label = 'violet neon' },
    @{ Name = 'Ember';  Inner = @(255,205,140); Outer = @(255,110, 40); Bg = @(28,14, 8);  Label = 'orange ember' },
    @{ Name = 'Mono';   Inner = @(245,245,245); Outer = @(150,150,150); Bg = @(16,16,16);  Label = 'white + gray' },
    @{ Name = 'Cupertino';      Inner = @(255,255,255); Outer = @(26,26,28);   Bg = @(242,242,247); Label = 'macOS light pointer'; Mac = $true },
    @{ Name = 'Cupertino Dark'; Inner = @(28,28,30);    Outer = @(245,245,247); Bg = @(28,28,30);    Label = 'macOS dark pointer';  Mac = $true }
)

function Convert-Rgb([string]$Text) {
    if (-not $Text) { return $null }
    $p = $Text -split ','
    if ($p.Count -lt 3) { throw "Bad RGB value: $Text" }
    return @([int]$p[0], [int]$p[1], [int]$p[2])
}

if ($Name) {
    $preset = $themes | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
    $in = Convert-Rgb $InnerRgb
    $out = Convert-Rgb $OuterRgb
    $bg = Convert-Rgb $BgRgb
    if (-not $in -and $preset) { $in = $preset.Inner }
    if (-not $out -and $preset) { $out = $preset.Outer }
    if (-not $bg -and $preset) { $bg = $preset.Bg }
    if (-not $in -or -not $out -or -not $bg) { throw "Name '$Name' needs InnerRgb, OuterRgb and BgRgb." }
    $themes = @(@{ Name = $Name; Inner = $in; Outer = $out; Bg = $bg; Label = 'custom palette'; Mac = [bool]$preset.Mac })
}

if (-not (Test-Path (Join-Path $srcDir 'Arrow.cur'))) {
    throw "Original Arrow.cur not found in $srcDir"
}

function Recolor-Cur([string]$inPath, [string]$outPath, [int[]]$inner, [int[]]$outer) {
    $b = [System.IO.File]::ReadAllBytes($inPath)
    $count = [BitConverter]::ToUInt16($b, 4)
    for ($e = 0; $e -lt $count; $e++) {
        $o = 6 + $e * 16
        $w = [int]$b[$o]; if ($w -eq 0) { $w = 256 }
        $h = [int]$b[$o + 1]; if ($h -eq 0) { $h = 256 }
        $imgOff = [int][BitConverter]::ToUInt32($b, $o + 12)
        $hdrSize = [BitConverter]::ToInt32($b, $imgOff)
        if ($hdrSize -ne 40) { continue }
        $bpp = [BitConverter]::ToUInt16($b, $imgOff + 14)
        if ($bpp -ne 32) { continue }
        $xorOff = $imgOff + 40
        $stride = $w * 4
        $kind = New-Object 'int[]' ($w * $h)
        for ($y = 0; $y -lt $h; $y++) {
            for ($x = 0; $x -lt $w; $x++) {
                $p = $xorOff + ($h - 1 - $y) * $stride + $x * 4
                $bl = [int]$b[$p]; $gr = [int]$b[$p + 1]; $rd = [int]$b[$p + 2]; $al = [int]$b[$p + 3]
                if ($al -lt 100) { continue }
                if ($gr -gt 30 -and $gr -ge $rd -and $gr -ge $bl -and (($gr - $rd) -gt 8)) {
                    $isInner = $false
                    foreach ($d in @(@(1,0),@(-1,0),@(0,1),@(0,-1))) {
                        $nx = $x + $d[0]; $ny = $y + $d[1]
                        if ($nx -lt 0 -or $ny -lt 0 -or $nx -ge $w -or $ny -ge $h) { continue }
                        $q = $xorOff + ($h - 1 - $ny) * $stride + $nx * 4
                        $qal = [int]$b[$q + 3]; $ql = ([int]$b[$q] + [int]$b[$q+1] + [int]$b[$q+2]) / 3
                        if ($qal -gt 200 -and $ql -lt 45) { $isInner = $true; break }
                    }
                    $kind[$y * $w + $x] = if ($isInner) { 1 } else { 2 }
                }
            }
        }
        for ($y = 0; $y -lt $h; $y++) {
            for ($x = 0; $x -lt $w; $x++) {
                $k = $kind[$y * $w + $x]
                if ($k -eq 0) { continue }
                $p = $xorOff + ($h - 1 - $y) * $stride + $x * 4
                $col = if ($k -eq 1) { $inner } else { $outer }
                $lum = (0.299 * [int]$b[$p + 2] + 0.587 * [int]$b[$p + 1] + 0.114 * [int]$b[$p]) / 165.0
                if ($lum -gt 1) { $lum = 1 }
                if ($lum -lt 0.18) { $lum = 0.18 }
                $b[$p]     = [byte][math]::Round($col[2] * $lum)
                $b[$p + 1] = [byte][math]::Round($col[1] * $lum)
                $b[$p + 2] = [byte][math]::Round($col[0] * $lum)
            }
        }
    }
    [System.IO.File]::WriteAllBytes($outPath, $b)
}

function New-ShapeBitmap([string]$shape, [int[]]$inner, [int[]]$outer, [int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $s = $size / 64.0
    $cIn  = [System.Drawing.Color]::FromArgb(255, $inner[0], $inner[1], $inner[2])
    $cOut = [System.Drawing.Color]::FromArgb(255, $outer[0], $outer[1], $outer[2])
    $cDark = [System.Drawing.Color]::FromArgb(235, 4, 6, 9)
    $cShine = [System.Drawing.Color]::FromArgb(170, 255, 255, 255)

    $penDark = New-Object System.Drawing.Pen($cDark, [single](8 * $s))
    $penDark.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $penDark.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penDark.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penOuter = New-Object System.Drawing.Pen($cOut, [single](5 * $s))
    $penOuter.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $penOuter.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penOuter.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penInner = New-Object System.Drawing.Pen($cIn, [single](2 * $s))
    $penInner.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    if ($shape -eq 'Dot') {
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($cDark)), [single](12*$s), [single](12*$s), [single](40*$s), [single](40*$s))
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($cOut)), [single](15*$s), [single](15*$s), [single](34*$s), [single](34*$s))
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($cIn)), [single](23*$s), [single](23*$s), [single](18*$s), [single](18*$s))
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($cShine)), [single](25*$s), [single](22*$s), [single](6*$s), [single](6*$s))
    }
    elseif ($shape -eq 'Ring') {
        $g.DrawEllipse($penDark, [single](9*$s), [single](9*$s), [single](46*$s), [single](46*$s))
        $g.DrawEllipse($penOuter, [single](11*$s), [single](11*$s), [single](42*$s), [single](42*$s))
        $g.DrawEllipse((New-Object System.Drawing.Pen($cIn, [single](2.5*$s))), [single](14*$s), [single](14*$s), [single](36*$s), [single](36*$s))
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($cIn)), [single](29*$s), [single](29*$s), [single](6*$s), [single](6*$s))
    }
    elseif ($shape -eq 'Cross') {
        $dark = New-Object System.Drawing.Pen($cDark, [single](10*$s))
        $dark.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $dark.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $g.DrawLine($dark, [single](8*$s), [single](32*$s), [single](25*$s), [single](32*$s))
        $g.DrawLine($dark, [single](39*$s), [single](32*$s), [single](56*$s), [single](32*$s))
        $g.DrawLine($dark, [single](32*$s), [single](8*$s), [single](32*$s), [single](25*$s))
        $g.DrawLine($dark, [single](32*$s), [single](39*$s), [single](32*$s), [single](56*$s))
        $g.DrawLine($penOuter, [single](8*$s), [single](32*$s), [single](25*$s), [single](32*$s))
        $g.DrawLine($penOuter, [single](39*$s), [single](32*$s), [single](56*$s), [single](32*$s))
        $g.DrawLine($penOuter, [single](32*$s), [single](8*$s), [single](32*$s), [single](25*$s))
        $g.DrawLine($penOuter, [single](32*$s), [single](39*$s), [single](32*$s), [single](56*$s))
        $g.DrawLine($penInner, [single](12*$s), [single](32*$s), [single](23*$s), [single](32*$s))
        $g.DrawLine($penInner, [single](41*$s), [single](32*$s), [single](52*$s), [single](32*$s))
        $g.DrawLine($penInner, [single](32*$s), [single](12*$s), [single](32*$s), [single](23*$s))
        $g.DrawLine($penInner, [single](32*$s), [single](41*$s), [single](32*$s), [single](52*$s))
    }
    elseif ($shape -eq 'MacArrow') {
        $pts = @(
            (New-Object System.Drawing.PointF([single](4*$s),  [single](2*$s))),
            (New-Object System.Drawing.PointF([single](4*$s),  [single](45*$s))),
            (New-Object System.Drawing.PointF([single](14*$s), [single](35*$s))),
            (New-Object System.Drawing.PointF([single](22*$s), [single](58*$s))),
            (New-Object System.Drawing.PointF([single](32*$s), [single](53*$s))),
            (New-Object System.Drawing.PointF([single](23*$s), [single](31*$s))),
            (New-Object System.Drawing.PointF([single](41*$s), [single](31*$s)))
        )
        $poly = New-Object System.Drawing.Drawing2D.GraphicsPath
        $poly.AddPolygon($pts)
        $shadow = New-Object System.Drawing.Drawing2D.GraphicsPath
        $shadow.AddPolygon($pts)
        $matrix = New-Object System.Drawing.Drawing2D.Matrix
        $matrix.Translate([single](1.8*$s), [single](2.2*$s))
        $shadow.Transform($matrix)
        $g.FillPath((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(90, 0, 0, 0))), $shadow)
        $g.FillPath((New-Object System.Drawing.SolidBrush($cIn)), $poly)
        $outline = New-Object System.Drawing.Pen($cOut, [single](2.6*$s))
        $outline.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $g.DrawPath($outline, $poly)
        $g.DrawLine((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 255, 255, 255), [single](0.9*$s))), [single](7*$s), [single](8*$s), [single](7*$s), [single](33*$s))
        $shadow.Dispose(); $matrix.Dispose(); $poly.Dispose(); $outline.Dispose()
    }
    elseif ($shape -eq 'MacHand') {
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.StartFigure()
        $path.AddBezier([single](20*$s), [single](3*$s),  [single](27*$s), [single](3*$s),  [single](29*$s), [single](19*$s), [single](29*$s), [single](29*$s))
        $path.AddBezier([single](29*$s), [single](29*$s), [single](35*$s), [single](23*$s), [single](42*$s), [single](26*$s), [single](45*$s), [single](33*$s))
        $path.AddBezier([single](45*$s), [single](33*$s), [single](50*$s), [single](37*$s), [single](51*$s), [single](48*$s), [single](47*$s), [single](55*$s))
        $path.AddBezier([single](47*$s), [single](55*$s), [single](43*$s), [single](62*$s), [single](31*$s), [single](61*$s), [single](23*$s), [single](57*$s))
        $path.AddBezier([single](23*$s), [single](57*$s), [single](16*$s), [single](54*$s), [single](12*$s), [single](47*$s), [single](11*$s), [single](40*$s))
        $path.AddBezier([single](11*$s), [single](40*$s), [single](10*$s), [single](35*$s), [single](14*$s), [single](33*$s), [single](17*$s), [single](39*$s))
        $path.AddBezier([single](17*$s), [single](39*$s), [single](20*$s), [single](44*$s), [single](22*$s), [single](42*$s), [single](21*$s), [single](34*$s))
        $path.AddBezier([single](21*$s), [single](34*$s), [single](18*$s), [single](22*$s), [single](17*$s), [single](11*$s), [single](20*$s), [single](3*$s))
        $path.CloseFigure()
        $shadow = $path.Clone()
        $matrix = New-Object System.Drawing.Drawing2D.Matrix
        $matrix.Translate([single](1.6*$s), [single](2.2*$s))
        $shadow.Transform($matrix)
        $g.FillPath((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(90, 0, 0, 0))), $shadow)
        $g.FillPath((New-Object System.Drawing.SolidBrush($cIn)), $path)
        $outline = New-Object System.Drawing.Pen($cOut, [single](2.6*$s))
        $outline.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $g.DrawPath($outline, $path)
        $shadow.Dispose(); $matrix.Dispose(); $path.Dispose(); $outline.Dispose()
    }
    else {
        # Blade: angular pointer, tip at 8,5
        $pts = @(
            (New-Object System.Drawing.PointF([single](8*$s),  [single](5*$s))),
            (New-Object System.Drawing.PointF([single](25*$s), [single](24*$s))),
            (New-Object System.Drawing.PointF([single](34*$s), [single](37*$s))),
            (New-Object System.Drawing.PointF([single](38*$s), [single](51*$s))),
            (New-Object System.Drawing.PointF([single](28*$s), [single](45*$s))),
            (New-Object System.Drawing.PointF([single](20*$s), [single](55*$s))),
            (New-Object System.Drawing.PointF([single](13*$s), [single](35*$s))),
            (New-Object System.Drawing.PointF([single](5*$s),  [single](16*$s)))
        )
        $poly = New-Object System.Drawing.Drawing2D.GraphicsPath
        $poly.AddPolygon($pts)
        $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            (New-Object System.Drawing.PointF([single](8*$s), [single](5*$s))),
            (New-Object System.Drawing.PointF([single](32*$s), [single](52*$s))),
            $cIn, $cOut)
        $outline = New-Object System.Drawing.Pen($cDark, [single](4*$s))
        $outline.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $g.DrawPath($outline, $poly)
        $g.FillPath($grad, $poly)
        $edge = New-Object System.Drawing.Pen($cShine, [single](1.2*$s))
        $g.DrawLine($edge, [single](10*$s), [single](9*$s), [single](22*$s), [single](34*$s))
    }

    $penDark.Dispose(); $penOuter.Dispose(); $penInner.Dispose()
    $g.Dispose()
    return $bmp
}

function Set-I32([byte[]]$arr, [int]$off, [int]$value) {
    [Array]::Copy([BitConverter]::GetBytes([int]$value), 0, $arr, $off, 4)
}
function Set-I16([byte[]]$arr, [int]$off, [int]$value) {
    [Array]::Copy([BitConverter]::GetBytes([int16]$value), 0, $arr, $off, 2)
}

function Write-Cur([string]$path, [string]$shape, [int[]]$inner, [int[]]$outer, [int]$hotX, [int]$hotY) {
    $sizes = @(32, 48, 64, 96)
    $images = New-Object System.Collections.Generic.List[byte[]]
    $hotspots = New-Object System.Collections.Generic.List[int[]]
    foreach ($sz in $sizes) {
        $bmp = New-ShapeBitmap $shape $inner $outer $sz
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
        $hx = [int][Math]::Round($hotX * $sz / 64.0)
        $hy = [int][Math]::Round($hotY * $sz / 64.0)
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
        $out[$e] = if ($sz -ge 256) { 0 } else { [byte]$sz }
        $out[$e + 1] = if ($sz -ge 256) { 0 } else { [byte]$sz }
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

function Get-CurPreview([string]$path, [string]$out, [int[]]$bg) {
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
        $parent = Split-Path -Parent $out
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        $tmp = Join-Path $parent ('.preview-' + [guid]::NewGuid().ToString('N') + '.png')
        $big.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png)
        try { Move-Item -LiteralPath $tmp -Destination $out -Force -ErrorAction Stop }
        catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        $g.Dispose(); $big.Dispose(); $bmp.Dispose()
        return
    }
}

$shapeNames = @($Shapes -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -in @('Classic','Dot','Ring','Cross','Blade') })
if (-not $shapeNames.Count) { $shapeNames = @('Classic') }

foreach ($t in $themes) {
    if ($t.Mac) {
        $dir = Join-Path $outRoot $t.Name
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Write-Cur (Join-Path $dir 'Arrow.cur') 'MacArrow' $t.Inner $t.Outer 4 3
        Write-Cur (Join-Path $dir 'Hand.cur') 'MacHand' $t.Inner $t.Outer 21 3
        Get-CurPreview (Join-Path $dir 'Arrow.cur') (Join-Path $dir 'preview.png') $t.Bg
        if (-not $Quiet) { "$($t.Name) macOS pointer done" }
        continue
    }
    if ($shapeNames -contains 'Classic') {
        $dir = Join-Path $outRoot $t.Name
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Recolor-Cur (Join-Path $srcDir 'Arrow.cur') (Join-Path $dir 'Arrow.cur') $t.Inner $t.Outer
        Recolor-Cur (Join-Path $srcDir 'Hand.cur')  (Join-Path $dir 'Hand.cur')  $t.Inner $t.Outer
        Get-CurPreview (Join-Path $dir 'Arrow.cur') (Join-Path $dir 'preview.png') $t.Bg
        if (-not $Quiet) { "$($t.Name) Classic done" }
    }
    foreach ($shape in $shapeNames) {
        if ($shape -eq 'Classic') { continue }
        $dir = Join-Path $outRoot "$($t.Name) $shape"
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $hx = 8; $hy = 5
        if ($shape -in @('Dot', 'Ring', 'Cross')) { $hx = 32; $hy = 32 }
        Write-Cur (Join-Path $dir 'Arrow.cur') $shape $t.Inner $t.Outer $hx $hy
        Write-Cur (Join-Path $dir 'Hand.cur') $shape $t.Inner $t.Outer $hx $hy
        Get-CurPreview (Join-Path $dir 'Arrow.cur') (Join-Path $dir 'preview.png') $t.Bg
        if (-not $Quiet) { "$($t.Name) $shape done" }
    }
}

if (-not $Quiet) {
    Get-ChildItem $outRoot -Recurse -File -Filter '*.cur' |
        Group-Object DirectoryName |
        Select-Object Name, Count |
        Format-Table -AutoSize | Out-String -Width 120
}
