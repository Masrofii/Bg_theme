# Core helpers shared by every Teshii Studio backend action.
# Windows PowerShell 5.1 compatible: no null-coalescing, no -AsHashtable.

$script:BackendVersion = '1.0.0'
$script:Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $script:Docs) { $script:Docs = Join-Path $env:USERPROFILE 'Documents' }
$script:Root = Join-Path $script:Docs 'Teshii'
$script:MavuikaRoot = Join-Path $script:Docs 'Mavuika'
$script:CatalogFile = Join-Path $script:MavuikaRoot 'Catalog\catalog.json'
$script:Builder = Join-Path $script:Root 'Build-VideoWallpaper.ps1'
$script:CursorBuilder = Join-Path $script:Root 'Build-Cursors.ps1'
$script:CustomCursorBuilder = Join-Path $script:Root 'Build-CustomCursor.ps1'
$script:CrosshairScript = Join-Path $script:Root 'Crosshair.ps1'
$script:CrosshairConfig = Join-Path $script:Root 'crosshair.json'
$script:CrosshairPid = Join-Path $script:Root 'crosshair.pid'
$script:StartScript = Join-Path $script:Root 'TeshiiStart.ps1'
$script:SettingsFile = Join-Path $script:Root 'settings.json'
$script:WidgetStateFile = Join-Path $script:Root 'widgets.json'
$script:PinnedFile = Join-Path $script:Root 'pinned.json'
$script:StartLayoutFile = Join-Path $script:Root 'start-layout.json'
$script:LastAppliedFile = Join-Path $script:Root 'last-applied.json'
$script:PaletteCacheFile = Join-Path $script:Root 'wallpaper-palette.json'
$script:ProfilesRoot = Join-Path $script:Root 'Profiles'
$script:CursorsRoot = Join-Path $script:Root 'Cursors'
$script:WallpapersRoot = Join-Path $script:Root 'Wallpapers'
$script:PhotosRoot = Join-Path $script:WallpapersRoot 'Photos'
$script:SamplesRoot = Join-Path $script:WallpapersRoot 'Samples'
$script:JobsLog = Join-Path $script:Root 'jobs.log'
$script:SkinsRoot = Join-Path $script:Docs 'Rainmeter\Skins'
$script:MavuikaSkins = Join-Path $script:SkinsRoot 'Mavuika'
$script:OptionsFile = Join-Path $script:MavuikaSkins '@Resources\Options.inc'
$script:PaletteFile = Join-Path $script:MavuikaSkins '@Resources\Palette.inc'
$script:RainmeterIni = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
$script:SampleResourceRoot = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'resources\samples'
if ($env:TESHII_SAMPLE_DIR -and (Test-Path -LiteralPath $env:TESHII_SAMPLE_DIR)) { $script:SampleResourceRoot = $env:TESHII_SAMPLE_DIR }
$script:CatalogPreviewLimit = 300

$script:Warnings = New-Object System.Collections.Generic.List[string]
$script:Payload = $null
$script:Catalog = $null
$script:CatalogIndex = $null
$script:CatalogLoaded = $false
$script:VideoMetaCache = @{}
$script:ImagePaletteCache = @{}
$script:WorkAreaCache = $null

function Add-Warning([string]$Message) {
    if ($Message -and -not $script:Warnings.Contains($Message)) {
        $script:Warnings.Add($Message) | Out-Null
    }
}

function Write-Envelope {
    param(
        [bool]$Ok,
        $Data = $null,
        [string]$Error = '',
        [string]$Detail = '',
        [string]$Message = ''
    )
    $envelope = [ordered]@{ ok = $Ok }
    if ($Ok -and $null -ne $Data) { $envelope.data = $Data }
    if ($Error) { $envelope.error = $Error }
    if ($Detail) {
        if ($Detail.Length -gt 5000) { $Detail = $Detail.Substring(0, 5000) }
        $envelope.detail = $Detail
    }
    if ($script:Warnings.Count -gt 0) { $envelope.warnings = @($script:Warnings) }
    if ($Message) { $envelope.message = $Message }
    $json = $envelope | ConvertTo-Json -Depth 16 -Compress
    [Console]::Out.Write($json)
    exit 0
}

function Get-Field {
    param($InputObject, [string]$Name, $Default = $null)
    if ($null -eq $InputObject) { return $Default }
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name) -and $null -ne $InputObject[$Name]) { return $InputObject[$Name] }
        return $Default
    }
    $prop = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $prop -or $null -eq $prop.Value) { return $Default }
    return $prop.Value
}

function Get-Arg {
    param([string]$Name, $Default = $null)
    return Get-Field $script:Payload $Name $Default
}

function Test-HexColor([string]$Value) {
    return ($Value -match '^#[0-9A-Fa-f]{6}$')
}

function Convert-HexToTriplet([string]$Hex, [int]$Alpha = 255) {
    if (-not (Test-HexColor $Hex)) { return $null }
    $r = [Convert]::ToInt32($Hex.Substring(1, 2), 16)
    $g = [Convert]::ToInt32($Hex.Substring(3, 2), 16)
    $b = [Convert]::ToInt32($Hex.Substring(5, 2), 16)
    return "$r,$g,$b,$Alpha"
}

function Convert-TripletToHex([string]$Value, [string]$Fallback = '#22D3EE') {
    if (-not $Value) { return $Fallback }
    $parts = @($Value -split ',' | ForEach-Object { $_.Trim() })
    if ($parts.Count -lt 3) { return $Fallback }
    $nums = @()
    foreach ($part in $parts[0..2]) {
        $n = 0
        if (-not [int]::TryParse($part, [ref]$n)) { return $Fallback }
        $nums += [Math]::Min(255, [Math]::Max(0, $n))
    }
    return ('#{0:X2}{1:X2}{2:X2}' -f $nums[0], $nums[1], $nums[2])
}

function Convert-TripletToRgb([string]$Value, [string]$Fallback = '34,211,238') {
    if (-not $Value) { return $Fallback }
    $parts = @($Value -split ',' | ForEach-Object { $_.Trim() })
    if ($parts.Count -lt 3) { return $Fallback }
    return "$($parts[0]),$($parts[1]),$($parts[2])"
}

function Convert-TripletAlpha([string]$Value, [int]$Default = 255) {
    if (-not $Value) { return $Default }
    $parts = @($Value -split ',')
    if ($parts.Count -lt 4) { return $Default }
    $n = 0
    if ([int]::TryParse($parts[3].Trim(), [ref]$n)) { return [Math]::Min(255, [Math]::Max(0, $n)) }
    return $Default
}

function Get-SafeName([string]$Value) {
    $clean = [string]$Value
    foreach ($ch in [System.IO.Path]::GetInvalidFileNameChars()) { $clean = $clean.Replace([string]$ch, '-') }
    $clean = ($clean -replace '\s+', ' ').Trim()
    if (-not $clean) { $clean = 'item' }
    if ($clean.Length -gt 64) { $clean = $clean.Substring(0, 64).Trim() }
    return $clean
}

function Get-FileStamp([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try {
        $item = Get-Item -LiteralPath $Path
        return ("{0}|{1}" -f $item.Length, $item.LastWriteTimeUtc.Ticks)
    } catch { return '' }
}

function Read-JsonData([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $null }
    $loaded = Read-JsonFileWithRecovery -Path $Path
    return $loaded.Data
}

function Write-JsonData([string]$Path, $Data, [int]$Depth = 12) {
    Write-JsonFileAtomic -Path $Path -Data $Data -Depth $Depth
}

function Get-LastAppliedData {
    return Read-JsonData $script:LastAppliedFile
}

function Get-CatalogData {
    if ($script:CatalogLoaded) { return $script:Catalog }
    $script:CatalogLoaded = $true
    if (-not (Test-Path -LiteralPath $script:CatalogFile)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($script:CatalogFile, [System.Text.Encoding]::UTF8)
        $script:Catalog = $raw | ConvertFrom-Json
        $map = @{}
        foreach ($item in @($script:Catalog.items)) {
            if ($item -and $item.id) { $map[[string]$item.id] = $item }
        }
        $script:CatalogIndex = $map
    } catch {
        Add-Warning "The Mavuika catalog could not be read: $($_.Exception.Message)"
        $script:Catalog = $null
        $script:CatalogIndex = $null
    }
    return $script:Catalog
}

function Get-CatalogEntry([string]$Id) {
    Get-CatalogData | Out-Null
    if ($script:CatalogIndex -and $script:CatalogIndex.ContainsKey($Id)) { return $script:CatalogIndex[$Id] }
    return $null
}

function Get-CommandPath([string]$Name) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) { return [string]$cmd.Source }
    if ($cmd -and $cmd.Path) { return [string]$cmd.Path }
    return $null
}

function Test-ProcessName([string]$Name) {
    return [bool](Get-Process -Name $Name -ErrorAction SilentlyContinue)
}

function Get-CrosshairProcesses {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -and $_.CommandLine -like '*Crosshair.ps1*' })
    } catch { return @() }
}

function Test-CrosshairRunning {
    if (Test-Path -LiteralPath $script:CrosshairPid) {
        try {
            $procId = [int]((Get-Content -LiteralPath $script:CrosshairPid -Raw).Trim())
            $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue
            if ($proc -and $proc.CommandLine -like '*Crosshair.ps1*') { return $true }
        } catch { }
    }
    return [bool]((Get-CrosshairProcesses).Count -gt 0)
}

function Get-WorkArea {
    if ($script:WorkAreaCache) { return $script:WorkAreaCache }
    $result = @{ Left = 0; Top = 0; Width = 1920; Height = 1040 }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $result = @{ Left = [int]$area.Left; Top = [int]$area.Top; Width = [int]$area.Width; Height = [int]$area.Height }
    } catch { }
    $script:WorkAreaCache = $result
    return $result
}

function Get-VideoMeta([string]$Path) {
    $empty = [pscustomobject]@{ width = 0; height = 0; duration = 0 }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $empty }
    if ($script:VideoMetaCache.ContainsKey($Path)) { return $script:VideoMetaCache[$Path] }
    $stamp = Get-FileStamp $Path
    $cacheDir = Join-Path $script:Root 'cache\media'
    $key = [System.BitConverter]::ToString(
        [System.Security.Cryptography.SHA1]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Path))
    ).Replace('-', '').ToLowerInvariant()
    $cacheFile = Join-Path $cacheDir "$key.json"
    if (Test-Path -LiteralPath $cacheFile) {
        try {
            $cached = [System.IO.File]::ReadAllText($cacheFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            if ([string]$cached.stamp -eq $stamp -and [string]$cached.source -eq $Path) {
                $value = [pscustomobject]@{ width = [int]$cached.width; height = [int]$cached.height; duration = [double]$cached.duration }
                $script:VideoMetaCache[$Path] = $value
                return $value
            }
        } catch { }
    }
    $ffprobe = Get-CommandPath 'ffprobe'
    if (-not $ffprobe) { $script:VideoMetaCache[$Path] = $empty; return $empty }
    try {
        $raw = & $ffprobe -v error -select_streams v:0 -show_entries 'stream=width,height,duration' -show_entries 'format=duration' -of 'json' -- $Path 2>$null | Out-String
        if (-not $raw) { $script:VideoMetaCache[$Path] = $empty; return $empty }
        $parsed = $raw | ConvertFrom-Json
        $width = 0; $height = 0; $duration = 0.0
        if ($parsed.streams -and @($parsed.streams).Count -gt 0) {
            $stream = @($parsed.streams)[0]
            $width = [int](Get-Field $stream 'width' 0)
            $height = [int](Get-Field $stream 'height' 0)
            $duration = [double](Get-Field $stream 'duration' 0)
        }
        if ((!$duration -or $duration -le 0) -and $parsed.format) {
            $duration = [double](Get-Field $parsed.format 'duration' 0)
        }
        if ($duration -lt 0 -or [double]::IsNaN($duration)) { $duration = 0 }
        $value = [pscustomobject]@{ width = $width; height = $height; duration = [Math]::Round($duration, 2) }
        try {
            New-Item -ItemType Directory -Force -Path $cacheDir | Out-Null
            Write-JsonData $cacheFile ([ordered]@{ source = $Path; stamp = $stamp; width = $width; height = $height; duration = $value.duration }) 4
        } catch { }
        $script:VideoMetaCache[$Path] = $value
        return $value
    } catch {
        $script:VideoMetaCache[$Path] = $empty
        return $empty
    }
}

function Get-ImageDimensions([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @(0, 0) }
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $bmp = [System.Drawing.Image]::FromFile($Path)
        try { return @([int]$bmp.Width, [int]$bmp.Height) } finally { $bmp.Dispose() }
    } catch { return @(0, 0) }
}

function ConvertTo-HslTriplet([int]$R, [int]$G, [int]$B) {
    $rf = $R / 255.0; $gf = $G / 255.0; $bf = $B / 255.0
    $max = [Math]::Max($rf, [Math]::Max($gf, $bf))
    $min = [Math]::Min($rf, [Math]::Min($gf, $bf))
    $l = ($max + $min) / 2
    $h = 0.0; $s = 0.0
    if ($max -ne $min) {
        $d = $max - $min
        if ($l -gt 0.5) { $s = $d / (2.0 - $max - $min) } else { $s = $d / ($max + $min) }
        if ($max -eq $rf) {
            $h = ($gf - $bf) / $d
            if ($gf -lt $bf) { $h += 6.0 }
        } elseif ($max -eq $gf) {
            $h = (($bf - $rf) / $d) + 2.0
        } else {
            $h = (($rf - $gf) / $d) + 4.0
        }
        $h = $h / 6.0
    }
    return @($h, $s, $l)
}

function Get-HslChannel([double]$p, [double]$q, [double]$t) {
    if ($t -lt 0) { $t += 1.0 }
    if ($t -gt 1) { $t -= 1.0 }
    if ($t -lt (1.0 / 6.0)) { return $p + ($q - $p) * 6.0 * $t }
    if ($t -lt 0.5) { return $q }
    if ($t -lt (2.0 / 3.0)) { return $p + ($q - $p) * ((2.0 / 3.0) - $t) * 6.0 }
    return $p
}

function ConvertFrom-HslTriplet([double]$H, [double]$S, [double]$L) {
    if ($S -le 0.001) {
        $v = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, $L)) * 255)
        return @($v, $v, $v)
    }
    $q = if ($L -lt 0.5) { $L * (1.0 + $S) } else { $L + $S - ($L * $S) }
    $p = 2.0 * $L - $q
    $r = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q ($H + (1.0 / 3.0))))) * 255)
    $g = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q $H))) * 255)
    $b = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q ($H - (1.0 / 3.0))))) * 255)
    return @($r, $g, $b)
}

function Get-ImagePalette([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    if ($script:ImagePaletteCache.ContainsKey($Path)) { return $script:ImagePaletteCache[$Path] }
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $bmp = [System.Drawing.Bitmap]::FromFile($Path)
        $stepX = [Math]::Max(1, [int]($bmp.Width / 120))
        $stepY = [Math]::Max(1, [int]($bmp.Height / 120))
        $buckets = @{}
        $allR = 0.0; $allG = 0.0; $allB = 0.0; $allN = 0
        for ($y = 0; $y -lt $bmp.Height; $y += $stepY) {
            for ($x = 0; $x -lt $bmp.Width; $x += $stepX) {
                $px = $bmp.GetPixel($x, $y)
                $lum = 0.299 * $px.R + 0.587 * $px.G + 0.114 * $px.B
                if ($lum -lt 26 -or $lum -gt 244) { continue }
                $allR += $px.R; $allG += $px.G; $allB += $px.B; $allN++
                $max = [Math]::Max($px.R, [Math]::Max($px.G, $px.B))
                $min = [Math]::Min($px.R, [Math]::Min($px.G, $px.B))
                $sat = if ($max -gt 0) { ($max - $min) / [double]$max } else { 0.0 }
                if ($sat -lt 0.16) { continue }
                $key = ('{0},{1},{2}' -f [int]($px.R / 16), [int]($px.G / 16), [int]($px.B / 16))
                if (-not $buckets.ContainsKey($key)) {
                    $buckets[$key] = @{ n = 0; r = 0.0; g = 0.0; b = 0.0; s = 0.0; l = 0.0 }
                }
                $bucket = $buckets[$key]
                $bucket.n++; $bucket.r += $px.R; $bucket.g += $px.G; $bucket.b += $px.B; $bucket.s += $sat; $bucket.l += $lum
            }
        }
        $bmp.Dispose()
        if ($buckets.Count -eq 0) {
            if ($allN -lt 8) { return $null }
            $gray = [int][Math]::Round((0.299 * $allR + 0.587 * $allG + 0.114 * $allB) / $allN)
            $gray = [Math]::Max(130, [Math]::Min(232, $gray))
            $result = [pscustomobject]@{
                Accent = @($gray, $gray, $gray)
                Gold   = @(245, 245, 245)
                Panel  = @(13, 14, 17)
                Hex    = ('#{0:X2}{1:X2}{2:X2}' -f $gray, $gray, $gray)
            }
            $script:ImagePaletteCache[$Path] = $result
            return $result
        }
        $best = $null; $bestScore = -1.0
        foreach ($key in $buckets.Keys) {
            $bucket = $buckets[$key]
            $avgSat = $bucket.s / $bucket.n
            $avgLum = $bucket.l / $bucket.n
            $score = $bucket.n * (0.35 + $avgSat * 1.8) * (0.58 + ($avgLum / 255.0) * 0.62)
            if ($score -gt $bestScore) { $bestScore = $score; $best = $bucket }
        }
        $r = [int][Math]::Round($best.r / $best.n)
        $g = [int][Math]::Round($best.g / $best.n)
        $b = [int][Math]::Round($best.b / $best.n)
        $hsl = ConvertTo-HslTriplet $r $g $b
        $h = $hsl[0]
        $s = [Math]::Min(0.92, [Math]::Max(0.45, ($hsl[1] * 1.15) + 0.08))
        $l = [Math]::Min(0.67, [Math]::Max(0.50, ($hsl[2] * 0.90) + 0.10))
        $accent = ConvertFrom-HslTriplet $h $s $l
        $gold = ConvertFrom-HslTriplet $h ([Math]::Max(0.18, $s * 0.52)) 0.83
        $panel = ConvertFrom-HslTriplet $h ([Math]::Min(0.55, [Math]::Max(0.26, $s * 0.58))) 0.062
        $result = [pscustomobject]@{
            Accent = $accent
            Gold   = $gold
            Panel  = $panel
            Hex    = ('#{0:X2}{1:X2}{2:X2}' -f $accent[0], $accent[1], $accent[2])
        }
        $script:ImagePaletteCache[$Path] = $result
        return $result
    } catch { return $null }
}

function Get-WallpaperSourcePath {
    $last = Get-LastAppliedData
    if ($last) {
        $library = [string](Get-Field $last 'library' '')
        if ($library -and (Test-Path -LiteralPath $library)) {
            foreach ($name in @('thumbnail.jpg', 'thumbnail.png', 'thumbnail.jpeg')) {
                $candidate = Join-Path $library $name
                if (Test-Path -LiteralPath $candidate) { return $candidate }
            }
        }
        $source = [string](Get-Field $last 'source' '')
        if ($source -and (Test-Path -LiteralPath $source) -and $source -notmatch '\.(mp4|webm|mkv|mov|avi)$') { return $source }
        $id = [string](Get-Field $last 'id' '')
        $thumb = Join-Path $script:WallpapersRoot "$id\thumbnail.jpg"
        if ($id -and (Test-Path -LiteralPath $thumb)) { return $thumb }
    }
    try {
        $desktop = Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction Stop
        $wall = [Environment]::ExpandEnvironmentVariables([string]$desktop.Wallpaper)
        if ($wall -and (Test-Path -LiteralPath $wall) -and $wall -notmatch '\.(mp4|webm|mkv|html?)$') { return $wall }
    } catch { }
    $old = Join-Path $script:MavuikaRoot 'backup\old-wallpaper.png'
    if (Test-Path -LiteralPath $old) { return $old }
    return $null
}

function Get-WallpaperPalette([string]$Path = '') {
    $saved = $null
    if (Test-Path -LiteralPath $script:PaletteCacheFile) {
        try {
            $saved = [System.IO.File]::ReadAllText($script:PaletteCacheFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        } catch { }
    }
    $src = $Path
    if (-not $src) { $src = Get-WallpaperSourcePath }
    if ($src -and (Test-Path -LiteralPath $src)) {
        $stamp = Get-FileStamp $src
        if ($saved -and [string]$saved.source -eq $src -and [string]$saved.stamp -eq $stamp -and $saved.accent) {
            return [pscustomobject]@{
                Accent = @([int]$saved.accent[0], [int]$saved.accent[1], [int]$saved.accent[2])
                Gold   = @([int]$saved.gold[0], [int]$saved.gold[1], [int]$saved.gold[2])
                Panel  = @([int]$saved.panel[0], [int]$saved.panel[1], [int]$saved.panel[2])
                Hex    = [string]$saved.hex
                Source = $src
            }
        }
        $palette = Get-ImagePalette $src
        if ($palette) {
            try {
                Write-JsonData $script:PaletteCacheFile ([ordered]@{
                    source = $src
                    stamp  = $stamp
                    accent = @($palette.Accent)
                    gold   = @($palette.Gold)
                    panel  = @($palette.Panel)
                    hex    = $palette.Hex
                }) 4
            } catch { }
            $palette | Add-Member -NotePropertyName Source -NotePropertyValue $src -Force
            return $palette
        }
    }
    if ($saved -and $saved.accent) {
        return [pscustomobject]@{
            Accent = @([int]$saved.accent[0], [int]$saved.accent[1], [int]$saved.accent[2])
            Gold   = @([int]$saved.gold[0], [int]$saved.gold[1], [int]$saved.gold[2])
            Panel  = @([int]$saved.panel[0], [int]$saved.panel[1], [int]$saved.panel[2])
            Hex    = [string]$saved.hex
            Source = [string]$saved.source
        }
    }
    return [pscustomobject]@{
        Accent = @(56, 189, 248)
        Gold   = @(216, 240, 255)
        Panel  = @(7, 18, 28)
        Hex    = '#38BDF8'
        Source = ''
    }
}

if (-not ('TeshiiApi.Native' -as [type])) {
    Add-Type -Namespace TeshiiApi -Name Native -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true)]
public static extern bool SystemParametersInfo(int uAction, int uParam, System.IntPtr lpvParam, int fuWinIni);
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode, EntryPoint="SystemParametersInfoW")]
public static extern bool SystemParametersInfoStr(int uAction, int uParam, string lpvParam, int fuWinIni);
'@
}

if (-not ('TeshiiApi.Broadcast' -as [type])) {
    Add-Type -Namespace TeshiiApi -Name Broadcast -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr hWnd, uint Msg, System.UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out System.UIntPtr lpdwResult);
'@
}

function Send-ImmersiveColorSet {
    $result = [UIntPtr]::Zero
    [TeshiiApi.Broadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$result) | Out-Null
}

function Set-DesktopWallpaper([string]$Path) {
    if (-not [TeshiiApi.Native]::SystemParametersInfoStr(0x0014, 0, $Path, 3)) {
        throw 'Windows did not accept the wallpaper change.'
    }
}

function Set-WindowsCursors {
    [TeshiiApi.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null
}

function Get-ShortTail([string]$Path, [int]$Lines = 14, [int]$MaxBytes = 12000) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return '' }
    try {
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $length = $stream.Length
            $read = [Math]::Min([int64]$MaxBytes, $length)
            $stream.Seek($length - $read, [System.IO.SeekOrigin]::Begin) | Out-Null
            $buffer = New-Object byte[] $read
            $stream.Read($buffer, 0, $read) | Out-Null
            $text = [System.Text.Encoding]::UTF8.GetString($buffer)
            $rows = @($text -split "`r?`n" | Where-Object { $_.Trim() })
            if ($rows.Count -gt $Lines) { $rows = $rows[($rows.Count - $Lines)..($rows.Count - 1)] }
            return ($rows -join "`r`n")
        } finally { $stream.Dispose() }
    } catch { return '' }
}
