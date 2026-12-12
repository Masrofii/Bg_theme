[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Id = '',

    [Parameter(Position = 1)]
    [int]$MaxSeconds = 0,

    [string]$LocalPath = '',
    [string]$Title = '',
    [switch]$NoApply,

    # Test/automation overrides. Production callers leave these empty.
    [string]$WorkRoot = '',
    [string]$LibraryRoot = '',
    [string]$LogFile = ''
)

$ErrorActionPreference = 'Stop'

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
$StorageLib = Join-Path $PSScriptRoot 'Teshii.Storage.ps1'
if (-not (Test-Path -LiteralPath $StorageLib)) { throw 'Teshii.Storage.ps1 is missing next to Build-VideoWallpaper.ps1' }
. $StorageLib

if (-not $WorkRoot) { $WorkRoot = Join-Path $Root 'Wallpapers' }
if (-not $LibraryRoot) { $LibraryRoot = Join-Path $env:LOCALAPPDATA 'Lively Wallpaper\Library\wallpapers' }
if (-not $LogFile) { $LogFile = Join-Path $Root 'build.log' }

$inv = [System.Globalization.CultureInfo]::InvariantCulture
function F([double]$n) { $n.ToString('0.###', $inv) }
function Log([string]$m) {
    $line = "$(Get-Date -Format 'HH:mm:ss')  $m"
    Add-Content -LiteralPath $LogFile -Value $line -ErrorAction SilentlyContinue
    Write-Host $line
}

$script:FFmpeg = Resolve-TeshiiTool 'ffmpeg'
$script:FFprobe = Resolve-TeshiiTool 'ffprobe'
if (-not $script:FFmpeg) { throw 'FFmpeg was not found. Install FFmpeg or add its bin folder to PATH.' }
if (-not $script:FFprobe) { throw 'FFprobe was not found. Install FFmpeg or add its bin folder to PATH.' }

function Invoke-FFmpeg {
    param([string[]]$Arguments, [string]$What)
    $output = & $script:FFmpeg @Arguments 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        if ($output.Length -gt 4000) { $output = $output.Substring($output.Length - 4000) }
        Log "$What failed (ffmpeg exit $LASTEXITCODE): $output"
        throw "$What failed (ffmpeg exit $LASTEXITCODE)"
    }
    return $output
}

function Get-MediaInfo {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Media file not found: $Path" }
    $json = & $script:FFprobe -v error -print_format json -show_format -show_streams $Path 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($json)) {
        throw "FFprobe could not read $([System.IO.Path]::GetFileName($Path))."
    }
    try {
        $probe = $json | ConvertFrom-Json
    } catch {
        throw "FFprobe returned invalid metadata for $([System.IO.Path]::GetFileName($Path))."
    }

    $video = @($probe.streams | Where-Object { $_.codec_type -eq 'video' }) | Select-Object -First 1
    if (-not $video) { throw "$([System.IO.Path]::GetFileName($Path)) has no video stream." }
    $audio = @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }) | Select-Object -First 1

    $duration = 0.0
    try { $duration = [double]$probe.format.duration } catch { }
    if ($duration -le 0) {
        try { $duration = [double]$video.duration } catch { }
    }

    return [pscustomobject]@{
        Duration    = $duration
        Format      = [string]$probe.format.format_name
        VideoCodec  = [string]$video.codec_name
        Width       = [int]$video.width
        Height      = [int]$video.height
        AudioCodec  = if ($audio) { [string]$audio.codec_name } else { $null }
    }
}

function Assert-FinalVideo {
    param([string]$Path, [string]$Label)
    $info = Get-MediaInfo $Path
    if ($info.Duration -lt 0.25) { throw "$Label is too short to be a usable wallpaper ($([Math]::Round($info.Duration, 2))s)." }
    if ($info.Width -lt 2 -or $info.Height -lt 2) { throw "$Label has invalid dimensions ($($info.Width)x$($info.Height))." }
    if (($info.Width % 2) -ne 0 -or ($info.Height % 2) -ne 0) { throw "$Label has odd dimensions ($($info.Width)x$($info.Height)); some players reject that." }
    if ($info.VideoCodec -ne 'h264') { throw "$Label uses '$($info.VideoCodec)' instead of the required H.264 video codec." }
    return $info
}

function Test-JpegFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -lt 1024) { return $false }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        return ($bytes.Length -gt 4 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8 -and $bytes[$bytes.Length - 2] -eq 0xFF -and $bytes[$bytes.Length - 1] -eq 0xD9)
    } catch {
        return $false
    }
}

$isLocal = $false
if ($LocalPath) {
    if (-not (Test-Path -LiteralPath $LocalPath -PathType Leaf)) { throw "Local video not found: $LocalPath" }
    $isLocal = $true
    $fileHash = (Get-FileHash -LiteralPath $LocalPath -Algorithm SHA1).Hash.Substring(0, 10).ToLowerInvariant()
    $Id = "local-$fileHash"
} else {
    if ($Id -match '(?:v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})') { $Id = $Matches[1] }
    if ($Id -notmatch '^[A-Za-z0-9_-]{11}$') { throw "Bad video id: $Id" }
}
if ($MaxSeconds -lt 0) { $MaxSeconds = 0 }
if ($MaxSeconds -gt 600) { $MaxSeconds = 600 }

$Work = Join-Path $WorkRoot $Id
$Library = Join-Path $LibraryRoot "teshii-$Id"
$Catalog = Join-Path $Docs 'Mavuika\Catalog\catalog.json'
New-Item -ItemType Directory -Force -Path $Work, (Split-Path $Library -Parent) | Out-Null

$source = Join-Path $Work 'source.mp4'
$cleanupSource = $false
$trimIsSource = $false

if ($isLocal) {
    if (-not $Title) { $Title = [System.IO.Path]::GetFileNameWithoutExtension($LocalPath) }
    $sourceInfo = Get-MediaInfo $LocalPath
    if ($sourceInfo.Duration -le 0) { throw 'That local file does not contain a readable video duration.' }
    if ($MaxSeconds -gt 0 -and $sourceInfo.Duration -gt $MaxSeconds) {
        Log "trimming local video to $MaxSeconds seconds..."
        Invoke-FFmpeg -What 'local trim' -Arguments @(
            '-y', '-hide_banner', '-loglevel', 'error', '-i', $LocalPath, '-t', [string]$MaxSeconds,
            '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p',
            '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $source
        ) | Out-Null
        if (-not (Test-Path -LiteralPath $source)) { throw 'Local trim produced no file.' }
        $sourceInfo = Get-MediaInfo $source
        $cleanupSource = $true
    } else {
        $source = $LocalPath
        $trimIsSource = $true
    }
} else {
    if (-not $Title) {
        if (Test-Path -LiteralPath $Catalog) {
            try {
                $cat = [System.IO.File]::ReadAllText($Catalog, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                $hit = $cat.items | Where-Object { $_.id -eq $Id } | Select-Object -First 1
                if ($hit) { $Title = $hit.title }
            } catch {
                Log ('catalog title lookup failed: ' + $_.Exception.Message)
            }
        }
    }
    $ytDlp = Resolve-TeshiiTool 'yt-dlp'
    if (-not $ytDlp) { throw 'yt-dlp was not found. Install it or import a local video instead.' }
    if (-not $Title) {
        $Title = (& $ytDlp --no-warnings --print '%(title)s' "https://youtu.be/$Id" 2>$null | Select-Object -First 1)
    }
    if (-not $Title) { $Title = "TeshiiSan $Id" }

    Log "start $Id  $Title"
    if (-not (Test-Path -LiteralPath $source) -or (Get-Item -LiteralPath $source).Length -lt 100kb) {
        Log 'downloading...'
        $ytArgs = @('--no-playlist', '--no-warnings', '--no-progress',
            '-f', 'bv*[height<=1080]+ba/b[height<=1080]/b', '--merge-output-format', 'mp4')
        if ($MaxSeconds -gt 0) {
            $ytArgs += @('--download-sections', "*0-$($MaxSeconds + 2)", '--force-keyframes-at-cuts')
        }
        $ytArgs += @('-o', $source, "https://youtu.be/$Id")
        & $ytDlp @ytArgs
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $source)) {
            throw 'Download failed. Update yt-dlp or try another link.'
        }
        $cleanupSource = $true
    }
}

if (-not $Title) { $Title = "Teshii $Id" }
$sourceInfo = Get-MediaInfo $source
if ($sourceInfo.Duration -le 0) { throw 'The source video has no readable duration.' }
Log ("source ready: {0} ({1}s, {2}x{3}, audio={4})" -f $Title, [Math]::Round($sourceInfo.Duration, 2), $sourceInfo.Width, $sourceInfo.Height, [bool]$sourceInfo.AudioCodec)

$loop = Join-Path $Work 'loop.mp4'
$tmpLoop = Join-Path $Work 'loop.tmp.mp4'
Remove-Item -LiteralPath $tmpLoop -Force -ErrorAction SilentlyContinue
$duration = [double]$sourceInfo.Duration
$hasAudio = [bool]$sourceInfo.AudioCodec

if ($duration -lt 2.0) {
    # A short clip is repeated instead of being copied through with a possibly
    # incompatible container or codec. It is still encoded to H.264/AAC.
    $repeat = [int][Math]::Ceiling(4.0 / [Math]::Max($duration, 0.25))
    if ($repeat -lt 1) { $repeat = 1 }
    if ($repeat -gt 8) { $repeat = 8 }
    Log "clip is shorter than 2s - repeating it $repeat time(s) and re-encoding"
    $loopArgs = @('-y', '-hide_banner', '-loglevel', 'error', '-stream_loop', [string]$repeat, '-i', $source, '-t', '4')
    $loopArgs += @('-map', '0:v:0')
    if ($hasAudio) {
        $loopArgs += @('-map', '0:a:0?', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000')
    } else {
        $loopArgs += @('-an')
    }
    $loopArgs += @('-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-pix_fmt', 'yuv420p',
        '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-movflags', '+faststart', $tmpLoop)
    Invoke-FFmpeg -What 'short-loop encode' -Arguments $loopArgs | Out-Null
} else {
    $t = [Math]::Min(0.8, [Math]::Round(($duration - 1.0) / 2, 2))
    if ($t -lt 0.25) { $t = 0.25 }
    if ($t -ge ($duration / 2.0)) { $t = [Math]::Max(0.1, [Math]::Round($duration / 4.0, 2)) }
    $ts = F $t
    $end = F ($duration - $t)
    $durEnd = F $duration

    $videoFilter = "[0:v]split=3[vm][vt][vh];" +
        "[vm]trim=start=${ts}:end=${end},setpts=PTS-STARTPTS[main];" +
        "[vt]trim=start=${end}:end=${durEnd},setpts=PTS-STARTPTS[tail];" +
        "[vh]trim=start=0:end=${ts},setpts=PTS-STARTPTS[head];" +
        "[tail][head]blend=all_expr='A*(1-T/${ts})+B*(T/${ts})',format=yuv420p[blend];" +
        "[main][blend]concat=n=2:v=1:a=0,scale=trunc(iw/2)*2:trunc(ih/2)*2[v]"

    if ($hasAudio) {
        $audioFilter = "[0:a]asplit=3[am][at][ah];" +
            "[am]atrim=start=${ts}:end=${end},asetpts=PTS-STARTPTS[maina];" +
            "[at]atrim=start=${end}:end=${durEnd},asetpts=PTS-STARTPTS[taila];" +
            "[ah]atrim=start=0:end=${ts},asetpts=PTS-STARTPTS[heada];" +
            "[taila][heada]acrossfade=d=${ts}:c1=tri:c2=tri[blenda];" +
            "[maina][blenda]concat=n=2:v=0:a=1[a]"
        $filter = "$videoFilter;$audioFilter"
        $maps = @('-map', '[v]', '-map', '[a]', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000')
    } else {
        $filter = $videoFilter
        $maps = @('-map', '[v]', '-an')
    }

    Log ("encoding loop ($([Math]::Round($duration - $t, 2))s, fade $ts s)...")
    $loopArgs = @('-y', '-hide_banner', '-loglevel', 'error', '-i', $source, '-filter_complex', $filter) + $maps + @(
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21',
        '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-shortest', $tmpLoop)
    Invoke-FFmpeg -What 'loop encode' -Arguments $loopArgs | Out-Null
}

$loopInfo = Assert-FinalVideo -Path $tmpLoop -Label 'Encoded loop'
if (Test-Path -LiteralPath $loop) {
    [System.IO.File]::Replace($tmpLoop, $loop, $null, $true)
} else {
    Move-Item -LiteralPath $tmpLoop -Destination $loop
}
$loopInfo = Assert-FinalVideo -Path $loop -Label 'Published loop'
Log ("loop ready: {0}s, {1}x{2}, {3}" -f [Math]::Round($loopInfo.Duration, 2), $loopInfo.Width, $loopInfo.Height, $loopInfo.VideoCodec)

$thumb = Join-Path $Work 'thumbnail.jpg'
$thumbTmp = Join-Path $Work 'thumbnail.tmp.jpg'
Remove-Item -LiteralPath $thumbTmp -Force -ErrorAction SilentlyContinue
$thumbOk = $false

if (-not $isLocal) {
    try {
        $remoteThumb = Join-Path $Work 'youtube-thumb.jpg'
        Invoke-WebRequest "https://i.ytimg.com/vi/$Id/hqdefault.jpg" -OutFile $remoteThumb -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop
        if (Test-JpegFile $remoteThumb) {
            $thumbTmp = $remoteThumb
            $thumbOk = $true
        } else {
            Remove-Item -LiteralPath $remoteThumb -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Log ('YouTube thumbnail unavailable: ' + $_.Exception.Message)
    }
}

if (-not $thumbOk) {
    $seek = [Math]::Min(1.0, [Math]::Max(0.05, $loopInfo.Duration / 2.0))
    foreach ($at in @($seek, 0.0)) {
        Remove-Item -LiteralPath $thumbTmp -Force -ErrorAction SilentlyContinue
        $thumbArgs = @('-y', '-hide_banner', '-loglevel', 'error', '-ss', (F ([double]$at)), '-i', $loop,
            '-frames:v', '1', '-q:v', '3', $thumbTmp)
        try {
            Invoke-FFmpeg -What 'thumbnail' -Arguments $thumbArgs | Out-Null
        } catch {
            Log ('thumbnail attempt at ' + [Math]::Round([double]$at, 2) + 's failed')
        }
        if (Test-JpegFile $thumbTmp) { $thumbOk = $true; break }
    }
}

New-Item -ItemType Directory -Force -Path $Library | Out-Null
$libraryVideo = Join-Path $Library "$Id.mp4"
$libraryTemp = Join-Path $Library "$Id.tmp.mp4"
Copy-Item -LiteralPath $loop -Destination $libraryTemp -Force
$null = Assert-FinalVideo -Path $libraryTemp -Label 'Staged library video'
if (Test-Path -LiteralPath $libraryVideo) {
    [System.IO.File]::Replace($libraryTemp, $libraryVideo, $null, $true)
} else {
    Move-Item -LiteralPath $libraryTemp -Destination $libraryVideo
}

if ($thumbOk) {
    Copy-Item -LiteralPath $thumbTmp -Destination (Join-Path $Library 'thumbnail.jpg') -Force
} else {
    Remove-Item -LiteralPath (Join-Path $Library 'thumbnail.jpg') -Force -ErrorAction SilentlyContinue
    Log 'no thumbnail could be generated; the wallpaper itself is still valid'
}

$tags = @('teshii', 'loop')
if ($Title -match '(?i)rain|storm|thunder|city|neon|cyber') { $tags += 'ambience' }
if ($isLocal) { $tags += 'local' }

$info = [ordered]@{
    AppVersion     = '2.2.1.0'
    Title          = "$Title [loop]"
    Thumbnail      = if ($thumbOk) { 'thumbnail.jpg' } else { $null }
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
Write-JsonFileAtomic -Path (Join-Path $Library 'LivelyInfo.json') -Data $info -Depth 5

if (-not $NoApply) {
    $lively = Get-LivelyInstall
    if (-not $lively.Found -or -not $lively.Exe) {
        throw 'Lively Wallpaper is not installed or its executable could not be found. The loop was built but was not applied.'
    }
    if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
        Start-Process $lively.LaunchTarget
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -gt 0) { break }
        }
        if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
            throw 'Lively did not start. The loop was built but was not applied.'
        }
    }
    Log 'applying wallpaper...'
    & $lively.Exe setwp --file $Library
    $applyCode = $LASTEXITCODE
    if ($applyCode -ne 0) {
        Start-Sleep -Seconds 1
        & $lively.Exe setwp --file $Library
        $applyCode = $LASTEXITCODE
    }
    if ($applyCode -ne 0) {
        throw "Lively refused the wallpaper (setwp exit $applyCode). The previous wallpaper was left alone."
    }
    Start-Sleep -Seconds 1
    try { & $lively.Exe --showApp false 2>$null | Out-Null } catch { }

    $last = [ordered]@{
        id        = $Id
        title     = $Title
        kind      = if ($isLocal) { 'local-video' } else { 'youtube' }
        source    = if ($isLocal) { $LocalPath } else { "https://youtu.be/$Id" }
        library   = $Library
        duration  = [Math]::Round($loopInfo.Duration, 2)
        appliedAt = (Get-Date).ToString('s')
    }
    Write-JsonFileAtomic -Path (Join-Path $Root 'last-applied.json') -Data $last -Depth 5
} else {
    Log 'NoApply set - loop built, wallpaper not applied'
}

# Never delete the user's own file. Remove only the temporary source this build made.
if ($cleanupSource -and (Test-Path -LiteralPath $source) -and $source -ne $LocalPath) {
    Remove-Item -LiteralPath $source -Force -ErrorAction SilentlyContinue
}
if (-not $trimIsSource -and (Test-Path -LiteralPath $source) -and $source -ne $LocalPath) {
    Remove-Item -LiteralPath $source -Force -ErrorAction SilentlyContinue
}
Log "done $Id"
