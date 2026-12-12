[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Id = '',

    [Parameter(Position = 1)]
    [int]$MaxSeconds = 0,

    [string]$LocalPath = '',
    [string]$Title = '',
    [switch]$NoApply
)

$ErrorActionPreference = 'Stop'

$isLocal = [bool]($LocalPath -and (Test-Path -LiteralPath $LocalPath))
if ($isLocal) {
    $fileHash = (Get-FileHash -LiteralPath $LocalPath -Algorithm SHA1).Hash.Substring(0, 10).ToLowerInvariant()
    $Id = "local-$fileHash"
} else {
    if ($Id -match '(?:v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})') { $Id = $Matches[1] }
    if ($Id -notmatch '^[A-Za-z0-9_-]{11}$') { throw "Bad video id: $Id" }
}
if ($MaxSeconds -lt 0) { $MaxSeconds = 0 }
if ($MaxSeconds -gt 600) { $MaxSeconds = 600 }

$Docs      = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root      = Join-Path $Docs 'Teshii'
$Work      = Join-Path $Root "Wallpapers\$Id"
$Library   = Join-Path $env:LOCALAPPDATA "Lively Wallpaper\Library\wallpapers\teshii-$Id"
$LivelyExe = Join-Path $env:LOCALAPPDATA 'Programs\Lively Wallpaper\Lively.exe'
$Catalog   = Join-Path $Docs 'Mavuika\Catalog\catalog.json'
$LogFile   = Join-Path $Root 'build.log'

$inv = [System.Globalization.CultureInfo]::InvariantCulture
function F([double]$n) { $n.ToString('0.###', $inv) }
function Log([string]$m) { $line = "$(Get-Date -Format 'HH:mm:ss')  $m"; Add-Content $LogFile $line; Write-Host $line }

New-Item -ItemType Directory -Force -Path $Work, (Split-Path $Library -Parent) | Out-Null

$source = Join-Path $Work 'source.mp4'
$cleanupSource = $false
$trimIsSource = $false

if ($isLocal) {
    if (-not $Title) { $Title = [System.IO.Path]::GetFileNameWithoutExtension($LocalPath) }
    if ($MaxSeconds -gt 0) {
        Log "trimming local video to $MaxSeconds seconds..."
        & ffmpeg -y -hide_banner -loglevel error -i $LocalPath -t $MaxSeconds -c copy -avoid_negative_ts make_zero $source
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $source) -or (Get-Item $source).Length -lt 20kb) {
            Log 'stream copy trim failed - re-encoding the clip head'
            & ffmpeg -y -hide_banner -loglevel error -i $LocalPath -t $MaxSeconds `
                -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a aac -b:a 192k $source
        }
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $source)) { throw 'could not read that local video' }
        $cleanupSource = $true
    } else {
        $source = $LocalPath
        $trimIsSource = $true
    }
} else {
    if (-not $Title) {
        if (Test-Path $Catalog) {
            try {
                $cat = [System.IO.File]::ReadAllText($Catalog, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                $hit = $cat.items | Where-Object { $_.id -eq $Id } | Select-Object -First 1
                if ($hit) { $Title = $hit.title }
            } catch { }
        }
    }
    if (-not $Title) {
        $Title = (& yt-dlp --no-warnings --print '%(title)s' "https://youtu.be/$Id" 2>$null | Select-Object -First 1)
    }
    if (-not $Title) { $Title = "TeshiiSan $Id" }

    Log "start $Id  $Title"
    if (-not (Test-Path $source) -or (Get-Item $source).Length -lt 100kb) {
        Log 'downloading...'
        $yt = @('--no-playlist', '--no-warnings', '--no-progress',
            '-f', 'bv*[height<=1080]+ba/b[height<=1080]/b', '--merge-output-format', 'mp4')
        if ($MaxSeconds -gt 0) {
            $yt += @('--download-sections', "*0-$($MaxSeconds + 2)", '--force-keyframes-at-cuts')
        }
        $yt += @('-o', $source, "https://youtu.be/$Id")
        & yt-dlp @yt
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $source)) {
            throw 'download failed - update yt-dlp or try another link'
        }
        $cleanupSource = $true
    }
}

if (-not $Title) { $Title = "Teshii $Id" }
Log "source ready: $Title"

$duration = [double](& ffprobe -v error -show_entries format=duration -of csv=p=0 $source)
if (-not $duration -or $duration -le 0) { throw 'duration probe failed - this file may not be a video' }
$hasAudio = [bool]((& ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 $source) -match '\d')
Log ("source $([Math]::Round($duration,2))s  audio=$hasAudio")

$loop = Join-Path $Work 'loop.mp4'
$t = [Math]::Min(0.8, [Math]::Round(($duration - 1.0) / 2, 2))
if ($t -lt 0.25) { $t = 0.25 }
$ts = F $t
$end = F ($duration - $t)
$durEnd = F $duration

$v = "[0:v]split=3[vm][vt][vh];" +
     "[vm]trim=start=${ts}:end=${end},setpts=PTS-STARTPTS[main];" +
     "[vt]trim=start=${end}:end=${durEnd},setpts=PTS-STARTPTS[tail];" +
     "[vh]trim=start=0:end=${ts},setpts=PTS-STARTPTS[head];" +
     "[tail][head]blend=all_expr='A*(1-T/${ts})+B*(T/${ts})',format=yuv420p[blend];" +
     "[main][blend]concat=n=2:v=1:a=0[v]"

if ($duration -lt 2) {
    Log 'clip too short - using original'
    Copy-Item $source $loop -Force
} else {
    if ($hasAudio) {
        $a = "[0:a]asplit=3[am][at][ah];" +
             "[am]atrim=start=${ts}:end=${end},asetpts=PTS-STARTPTS[maina];" +
             "[at]atrim=start=${end}:end=${durEnd},asetpts=PTS-STARTPTS[taila];" +
             "[ah]atrim=start=0:end=${ts},asetpts=PTS-STARTPTS[heada];" +
             "[taila][heada]acrossfade=d=${ts}:c1=tri:c2=tri[blenda];" +
             "[maina][blenda]concat=n=2:v=0:a=1[a]"
        $filter = "$v;$a"
        $maps = @('-map', '[v]', '-map', '[a]', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000')
    } else {
        $filter = $v
        $maps = @('-map', '[v]', '-an')
    }
    Log ("encoding loop ($([Math]::Round($duration - $t,2))s, fade $ts s)...")
    $args = @('-y', '-hide_banner', '-loglevel', 'error', '-i', $source, '-filter_complex', $filter) + $maps + @(
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21',
        '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-shortest', $loop)
    & ffmpeg @args
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $loop)) {
        Log 'encoder failed - using original'
        Copy-Item $source $loop -Force
    }
}

$thumb = Join-Path $Work 'thumbnail.jpg'
$thumbOk = $false
if (-not $isLocal) {
    try {
        Invoke-WebRequest "https://i.ytimg.com/vi/$Id/hqdefault.jpg" -OutFile $thumb -UseBasicParsing -ErrorAction Stop
        $thumbOk = $true
    } catch { }
}
if (-not $thumbOk) {
    & ffmpeg -y -hide_banner -loglevel error -ss 1 -i $loop -frames:v 1 $thumb 2>$null
    if (Test-Path $thumb) { $thumbOk = $true }
}

New-Item -ItemType Directory -Force -Path $Library | Out-Null
Copy-Item $loop (Join-Path $Library "$Id.mp4") -Force
if ($thumbOk) { Copy-Item $thumb (Join-Path $Library 'thumbnail.jpg') -Force }

$tags = @('teshii', 'loop')
if ($Title -match '(?i)rain|storm|thunder|city|neon|cyber') { $tags += 'ambience' }
if ($isLocal) { $tags += 'local' }

$info = [ordered]@{
    AppVersion     = '2.2.1.0'
    Title          = "$Title [loop]"
    Thumbnail      = 'thumbnail.jpg'
    Preview        = $null
    Desc           = if ($isLocal) { "Seamless local loop from $Title by TeshiiLatte" } else { "Seamless crossfade wallpaper from $Title by TeshiiLatte" }
    Author         = 'TeshiiLatte'
    License        = ''
    Contact        = if ($isLocal) { '' } else { "https://youtu.be/$Id" }
    Type           = 7
    FileName       = "$Id.mp4"
    Arguments      = $null
    IsAbsolutePath = $false
    Tags           = $tags
    Version        = 1
}
[System.IO.File]::WriteAllText((Join-Path $Library 'LivelyInfo.json'),
    ($info | ConvertTo-Json -Depth 4),
    (New-Object System.Text.UTF8Encoding($false)))

if (-not $NoApply) {
    if (-not (Get-Process Lively -ErrorAction SilentlyContinue)) {
        if (Test-Path $LivelyExe) { Start-Process $LivelyExe; Start-Sleep -Seconds 3 }
    }
    Log 'applying wallpaper...'
    & $LivelyExe setwp --file $Library
    Start-Sleep -Seconds 2
    # keep the wallpaper running, but tuck the library window into the tray
    & $LivelyExe --showApp false 2>$null | Out-Null
    Start-Sleep -Milliseconds 500

    @{
        id        = $Id
        title     = $Title
        kind      = if ($isLocal) { 'local-video' } else { 'youtube' }
        source    = if ($isLocal) { $LocalPath } else { "https://youtu.be/$Id" }
        library   = $Library
        duration  = [Math]::Round(([double](& ffprobe -v error -show_entries format=duration -of csv=p=0 $loop)), 2)
        appliedAt = (Get-Date).ToString('s')
    } | ConvertTo-Json | Set-Content (Join-Path $Root 'last-applied.json') -Encoding UTF8
} else {
    Log 'NoApply set - loop built, wallpaper not applied'
}

# keep only the loop + thumb; never delete the user's own file
if ($cleanupSource -and (Test-Path -LiteralPath $source) -and $source -ne $LocalPath) {
    Remove-Item $source -Force -ErrorAction SilentlyContinue
}
if (-not $trimIsSource -and (Test-Path $source) -and $source -ne $LocalPath) {
    Remove-Item $source -Force -ErrorAction SilentlyContinue
}
Log "done $Id"
