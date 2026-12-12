[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Id = '',

    [Parameter(Position = 1)]
    [int]$MaxSeconds = 0,

    [string]$LocalPath = '',
    [string]$Title = '',
    [switch]$NoApply,

    [ValidateSet('high', 'balanced', 'small')]
    [string]$Quality = 'balanced',

    # auto, software, nvenc, qsv, amf, or an explicit FFmpeg encoder name.
    [string]$Encoder = 'auto',
    [int]$MaxHeight = 1080,
    [int]$Fps = 30,

    # Test/automation overrides. Production callers leave these empty.
    [string]$WorkRoot = '',
    [string]$LibraryRoot = '',
    [string]$LogFile = '',
    [string]$CancelFile = '',
    [switch]$EncoderInfo,
    [switch]$MediaInfo
)

$ErrorActionPreference = 'Stop'

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
$StorageLib = Join-Path $PSScriptRoot 'Teshii.Storage.ps1'
if (-not (Test-Path -LiteralPath $StorageLib)) { throw 'Teshii.Storage.ps1 is missing next to Build-VideoWallpaper.ps1' }
. $StorageLib

if (-not $LogFile) { $LogFile = Join-Path $Root 'build.log' }
$inv = [System.Globalization.CultureInfo]::InvariantCulture
function F([double]$n) { $n.ToString('0.###', $inv) }
function Log([string]$m) {
    $line = "$(Get-Date -Format 'HH:mm:ss')  $m"
    try { Add-Content -LiteralPath $LogFile -Value $line -ErrorAction SilentlyContinue } catch { }
    Write-Host $line
}

$script:FFmpeg = Resolve-TeshiiTool 'ffmpeg'
$script:FFprobe = Resolve-TeshiiTool 'ffprobe'
if (-not $script:FFmpeg) { throw 'FFmpeg was not found. Install FFmpeg or add its bin folder to PATH.' }
if (-not $script:FFprobe) { throw 'FFprobe was not found. Install FFmpeg or add its bin folder to PATH.' }

function ConvertTo-ProcessArgument {
    param([AllowEmptyString()][string]$Argument)
    if ($null -eq $Argument -or $Argument -eq '') { return '""' }
    if ($Argument -notmatch '[\s"]') { return $Argument }
    return '"' + ($Argument -replace '"', '\"') + '"'
}

function Stop-ProcessTree {
    param([System.Diagnostics.Process]$Process)
    if (-not $Process) { return }
    try {
        if (-not $Process.HasExited) {
            & taskkill.exe /PID $Process.Id /T /F 2>&1 | Out-Null
            if (-not $Process.WaitForExit(3000)) { $Process.Kill() }
        }
    } catch {
        try { if (-not $Process.HasExited) { $Process.Kill() } } catch { }
    }
}

function Read-FFmpegProgress {
    param([string]$Text, [double]$Duration)
    if (-not $Text) { return $null }
    $outTimeMs = 0.0
    $m = [regex]::Match($Text, '(?m)^out_time_ms=(\d+)')
    if ($m.Success) { $outTimeMs = [double]$m.Groups[1].Value / 1000.0 }
    if ($outTimeMs -le 0) {
        $m = [regex]::Match($Text, '(?m)^out_time=(\d+):(\d+):(\d+(?:\.\d+)?)')
        if ($m.Success) {
            $outTimeMs = ([double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value) * 1000.0
        }
    }
    $speed = ''
    $m = [regex]::Match($Text, '(?m)^speed=(.*)$')
    if ($m.Success) { $speed = $m.Groups[1].Value.Trim() }
    $frame = ''
    $m = [regex]::Match($Text, '(?m)^frame=(\d+)')
    if ($m.Success) { $frame = $m.Groups[1].Value }
    $fps = ''
    $m = [regex]::Match($Text, '(?m)^fps=([\d.]+)')
    if ($m.Success) { $fps = $m.Groups[1].Value }
    $percent = 0.0
    if ($Duration -gt 0) {
        $percent = [Math]::Min(99.0, [Math]::Max(0.0, ($outTimeMs / 1000.0) / $Duration * 100.0))
    }
    return [pscustomobject]@{
        Percent = [Math]::Round($percent, 1)
        OutTime = [Math]::Round($outTimeMs / 1000.0, 2)
        Speed   = $speed
        Frame   = $frame
        Fps     = $fps
    }
}

function Write-BuildProgress {
    param(
        [string]$ProgressFile,
        [string]$Phase,
        [double]$Percent,
        [string]$Message = '',
        $Detail = $null
    )
    if (-not $ProgressFile) { return }
    try {
        $data = [ordered]@{
            phase     = $Phase
            percent   = [Math]::Round([Math]::Max(0, [Math]::Min(100, $Percent)), 1)
            message   = $Message
            updatedAt = (Get-Date).ToString('s')
        }
        if ($Detail) {
            foreach ($p in $Detail.PSObject.Properties) { $data[$p.Name] = $p.Value }
        }
        Write-JsonFileAtomic -Path $ProgressFile -Data $data -Depth 4
    } catch { }
}

function Invoke-FFmpeg {
    param(
        [string[]]$Arguments,
        [string]$What,
        [double]$Duration = 0,
        [string]$ProgressFile = '',
        [string]$CancelFile = '',
        [string]$WorkDir = ''
    )

    if ($CancelFile -and (Test-Path -LiteralPath $CancelFile)) {
        throw 'Build cancelled before FFmpeg started.'
    }
    if (-not $WorkDir) { $WorkDir = [System.IO.Path]::GetTempPath() }
    if (-not (Test-Path -LiteralPath $WorkDir)) { New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null }
    $stamp = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $rawProgressFile = Join-Path $WorkDir "ffmpeg-$What-$stamp.progress"
    $pidFile = if ($ProgressFile) { Join-Path (Split-Path -Parent $ProgressFile) 'ffmpeg.pid' } else { '' }

    # FFmpeg writes machine-readable progress to this file. Standard error is
    # captured asynchronously so a chatty encoder cannot deadlock the pipe.
    $allArgs = @('-hide_banner', '-nostdin', '-loglevel', 'error', '-progress', $rawProgressFile, '-nostats') + $Arguments
    $argLine = (($allArgs | ForEach-Object { ConvertTo-ProcessArgument ([string]$_) }) -join ' ')
    $process = $null
    $stderrTask = $null
    $lastBucket = -1
    $lastWrite = [datetime]::MinValue
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $script:FFmpeg
        $psi.Arguments = $argLine
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $false
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $psi
        $null = $process.Start()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if ($pidFile) {
            try { [System.IO.File]::WriteAllText($pidFile, [string]$process.Id) } catch { }
        }
        while (-not $process.HasExited) {
            Start-Sleep -Milliseconds 180
            if ($CancelFile -and (Test-Path -LiteralPath $CancelFile)) {
                Stop-ProcessTree $process
                throw 'Build cancelled by user.'
            }
            if ($ProgressFile -and ((Get-Date) - $lastWrite).TotalMilliseconds -ge 700) {
                $text = ''
                try {
                    if (Test-Path -LiteralPath $rawProgressFile) { $text = [System.IO.File]::ReadAllText($rawProgressFile) }
                } catch { }
                $progress = Read-FFmpegProgress -Text $text -Duration $Duration
                if ($progress) {
                    Write-BuildProgress -ProgressFile $ProgressFile -Phase $What -Percent $progress.Percent -Message $What -Detail $progress
                    $bucket = [int][Math]::Floor($progress.Percent / 10)
                    if ($bucket -ne $lastBucket) {
                        $lastBucket = $bucket
                        Log ("{0}: {1}% ({2}s, {3})" -f $What, [Math]::Round($progress.Percent, 0), $progress.OutTime, $(if ($progress.Speed) { $progress.Speed } else { 'working' }))
                    }
                }
                $lastWrite = Get-Date
            }
        }
        $process.WaitForExit()
        $stderr = ''
        if ($stderrTask) { $stderr = [string]$stderrTask.Result }
        $exitCode = $process.ExitCode
        if ($exitCode -ne 0) {
            $tail = if ($stderr.Length -gt 4000) { $stderr.Substring($stderr.Length - 4000) } else { $stderr }
            Log "$What failed (ffmpeg exit $exitCode): $tail"
            throw "$What failed (ffmpeg exit $exitCode)."
        }
        if ($ProgressFile) {
            Write-BuildProgress -ProgressFile $ProgressFile -Phase $What -Percent 100 -Message "$What complete"
        }
        return ''
    } finally {
        if ($process -and -not $process.HasExited) { Stop-ProcessTree $process }
        if ($pidFile -and (Test-Path -LiteralPath $pidFile)) { Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $rawProgressFile -Force -ErrorAction SilentlyContinue
    }
}

function Convert-FpsFraction {
    param([string]$Value)
    if (-not $Value) { return 0.0 }
    $parts = $Value.Split('/')
    if ($parts.Count -eq 2) {
        $num = 0.0; $den = 0.0
        if ([double]::TryParse($parts[0], [ref]$num) -and [double]::TryParse($parts[1], [ref]$den) -and $den -ne 0) { return $num / $den }
    }
    $plain = 0.0
    if ([double]::TryParse($Value, [ref]$plain)) { return $plain }
    return 0.0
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

    $videoStreams = @($probe.streams | Where-Object { $_.codec_type -eq 'video' })
    $video = $videoStreams | Select-Object -First 1
    if (-not $video) { throw "$([System.IO.Path]::GetFileName($Path)) has no video stream." }
    $audioStreams = @($probe.streams | Where-Object { $_.codec_type -eq 'audio' })

    $duration = 0.0
    try { $duration = [double]$probe.format.duration } catch { }
    if ($duration -le 0) {
        try { $duration = [double]$video.duration } catch { }
    }
    $rFps = Convert-FpsFraction ([string]$video.r_frame_rate)
    $avgFps = Convert-FpsFraction ([string]$video.avg_frame_rate)
    $isVfr = $false
    if ($rFps -gt 0 -and $avgFps -gt 0) {
        $delta = [Math]::Abs($rFps - $avgFps) / [Math]::Max($rFps, $avgFps)
        if ($delta -gt 0.02) { $isVfr = $true }
    }
    $artist = ''
    try { $artist = [string]$probe.format.tags.artist } catch { }
    if (-not $artist) { try { $artist = [string]$video.tags.artist } catch { } }

    return [pscustomobject]@{
        Duration     = $duration
        Format       = [string]$probe.format.format_name
        VideoCodec   = [string]$video.codec_name
        Width        = [int]$video.width
        Height       = [int]$video.height
        AudioCodec   = if ($audioStreams.Count -gt 0) { [string]$audioStreams[0].codec_name } else { $null }
        AudioStreams = $audioStreams.Count
        VideoStreams = $videoStreams.Count
        FrameRate    = $rFps
        AverageFps   = $avgFps
        IsVfr        = $isVfr
        Artist       = $artist
        HasAudio     = ($audioStreams.Count -gt 0)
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

function Get-AvailableEncoders {
    $output = & $script:FFmpeg -hide_banner -encoders 2>&1 | Out-String
    return [pscustomobject]@{
        H264 = ($output -match '(?m)^\s*V[A-Z.]*\s+libx264\s')
        Nvenc = ($output -match '(?m)^\s*V[A-Z.]*\s+h264_nvenc\s')
        Qsv = ($output -match '(?m)^\s*V[A-Z.]*\s+h264_qsv\s')
        Amf = ($output -match '(?m)^\s*V[A-Z.]*\s+h264_amf\s')
    }
}

function Test-EncoderUsable {
    param([string]$Name)
    if (-not $Name) { return $false }
    $probeArgs = @('-hide_banner', '-loglevel', 'error', '-f', 'lavfi', '-i', 'color=black:s=64x64:d=0.2',
        '-frames:v', '1', '-c:v', $Name, '-pix_fmt', 'yuv420p', '-f', 'null', '-')
    try {
        $null = & $script:FFmpeg @probeArgs 2>&1
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Get-EncoderReport {
    $available = Get-AvailableEncoders
    $report = [ordered]@{}
    foreach ($pair in @(
        @{ Key = 'libx264'; Available = $available.H264 },
        @{ Key = 'h264_nvenc'; Available = $available.Nvenc },
        @{ Key = 'h264_qsv'; Available = $available.Qsv },
        @{ Key = 'h264_amf'; Available = $available.Amf }
    )) {
        $usable = $false
        if ($pair.Available) { $usable = Test-EncoderUsable $pair.Key }
        $report[$pair.Key] = [ordered]@{ listed = [bool]$pair.Available; usable = [bool]$usable }
    }
    return [pscustomobject]$report
}

function Select-VideoEncoder {
    param([string]$Requested)
    $report = Get-EncoderReport
    $choice = $Requested.Trim().ToLowerInvariant()
    if ($choice -eq '' -or $choice -eq 'auto') {
        foreach ($candidate in @('h264_nvenc', 'h264_qsv', 'h264_amf', 'libx264')) {
            if ($report.$candidate.usable) { return [pscustomobject]@{ Name = $candidate; Report = $report; Hardware = ($candidate -ne 'libx264') } }
        }
        throw 'No usable H.264 encoder was found. Install an FFmpeg build with libx264.'
    }
    if ($choice -eq 'software') { $choice = 'libx264' }
    elseif ($choice -eq 'nvenc') { $choice = 'h264_nvenc' }
    elseif ($choice -eq 'qsv') { $choice = 'h264_qsv' }
    elseif ($choice -eq 'amf') { $choice = 'h264_amf' }

    if (-not ($report.PSObject.Properties.Name -contains $choice)) {
        # Allow an explicit encoder name, but validate it with a real test encode.
        if (-not (Test-EncoderUsable $choice)) {
            throw "The requested H.264 encoder '$choice' is not available or cannot encode on this machine."
        }
        return [pscustomobject]@{ Name = $choice; Report = $report; Hardware = ($choice -ne 'libx264') }
    }
    if (-not $report.$choice.usable) {
        throw "The requested H.264 encoder '$choice' is listed by FFmpeg but failed its test encode."
    }
    return [pscustomobject]@{ Name = $choice; Report = $report; Hardware = ($choice -ne 'libx264') }
}

if ($EncoderInfo) {
    $report = Get-EncoderReport
    $report | ConvertTo-Json -Depth 4
    return
}

if ($MediaInfo) {
    if (-not $LocalPath) { throw '-MediaInfo requires -LocalPath.' }
    Get-MediaInfo $LocalPath | ConvertTo-Json -Depth 4
    return
}

if (-not $WorkRoot) { $WorkRoot = Join-Path $Root 'Wallpapers' }
if (-not $LibraryRoot) {
    $livelyLibrary = Get-LivelyInstall
    if (-not $livelyLibrary.LibraryPath) {
        throw 'Lively library location could not be detected. Pass -LibraryRoot or install Lively Wallpaper.'
    }
    $LibraryRoot = $livelyLibrary.LibraryPath
}
if ($MaxHeight -lt 240) { $MaxHeight = 240 }
if ($MaxHeight -gt 2160) { $MaxHeight = 2160 }
if ($Fps -lt 1) { $Fps = 1 }
if ($Fps -gt 120) { $Fps = 120 }
if ($MaxSeconds -lt 0) { $MaxSeconds = 0 }
if ($MaxSeconds -gt 600) { $MaxSeconds = 600 }

$isLocal = $false
$temporarySource = $null
$sourceUrl = ''
$sourceProvider = 'local'
$uploader = ''
$license = ''

if ($LocalPath) {
    if (-not (Test-Path -LiteralPath $LocalPath -PathType Leaf)) { throw "Local video not found: $LocalPath" }
    $isLocal = $true
    $fileHash = (Get-FileHash -LiteralPath $LocalPath -Algorithm SHA256).Hash.Substring(0, 10).ToLowerInvariant()
    $Id = "local-$fileHash"
} else {
    if ($Id -match '(?:v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})') { $Id = $Matches[1] }
    if ($Id -notmatch '^[A-Za-z0-9_-]{11}$') { throw "Bad video id: $Id" }
    $sourceUrl = "https://youtu.be/$Id"
    $sourceProvider = 'youtube'
}

$Work = Join-Path $WorkRoot $Id
$Library = Join-Path $LibraryRoot "teshii-$Id"
$CatalogCandidates = @(
    (Join-Path $Root 'Catalog\catalog.json'),
    (Join-Path $Docs 'Mavuika\Catalog\catalog.json')
)
New-Item -ItemType Directory -Force -Path $Work, (Split-Path $Library -Parent) | Out-Null
if (-not $LibraryRoot) { throw 'The Lively wallpaper library path is empty.' }

$ProgressFile = Join-Path $Work 'progress.json'
if (-not $CancelFile) { $CancelFile = Join-Path $Work 'cancel.flag' }
Remove-Item -LiteralPath $CancelFile -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $ProgressFile -Force -ErrorAction SilentlyContinue
Write-BuildProgress -ProgressFile $ProgressFile -Phase 'starting' -Percent 0 -Message 'Preparing media build'

$source = Join-Path $Work 'source.mp4'

try {
    if ($isLocal) {
        if (-not $Title) { $Title = [System.IO.Path]::GetFileNameWithoutExtension($LocalPath) }
        $sourceInfo = Get-MediaInfo $LocalPath
        if ($sourceInfo.Duration -le 0) { throw 'That local file does not contain a readable video duration.' }
        if ($MaxSeconds -gt 0 -and $sourceInfo.Duration -gt $MaxSeconds) {
            Log "trimming local video to $MaxSeconds seconds..."
            Write-BuildProgress -ProgressFile $ProgressFile -Phase 'trim' -Percent 0 -Message 'Trimming the source video'
            Invoke-FFmpeg -What 'trim' -Duration ([Math]::Min($MaxSeconds, $sourceInfo.Duration)) -ProgressFile $ProgressFile -CancelFile $CancelFile -WorkDir $Work -Arguments @(
                '-y', '-i', $LocalPath, '-t', [string]$MaxSeconds,
                '-map', '0:v:0', '-map', '0:a:0?',
                '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p',
                '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $source
            ) | Out-Null
            if (-not (Test-Path -LiteralPath $source)) { throw 'Local trim produced no file.' }
            $temporarySource = $source
            $sourceInfo = Get-MediaInfo $source
        } else {
            $source = $LocalPath
            $trimIsSource = $true
        }
    } else {
        if (-not $Title) {
            foreach ($catalog in $CatalogCandidates) {
                if (-not (Test-Path -LiteralPath $catalog)) { continue }
                try {
                    $cat = [System.IO.File]::ReadAllText($catalog, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                    $hit = $cat.items | Where-Object { $_.id -eq $Id } | Select-Object -First 1
                    if ($hit) { $Title = $hit.title; break }
                } catch {
                    Log ('catalog title lookup failed: ' + $_.Exception.Message)
                }
            }
        }
        $ytDlp = Resolve-TeshiiTool 'yt-dlp'
        if (-not $ytDlp) { throw 'yt-dlp was not found. Install it or import a local video instead.' }
        if (-not $Title) {
            try { $Title = (& $ytDlp --no-warnings --print '%(title)s' $sourceUrl 2>$null | Select-Object -First 1) } catch { }
        }
        try {
            $meta = (& $ytDlp --no-warnings --print '%(uploader)s|%(license)s' $sourceUrl 2>$null | Select-Object -First 1)
            if ($meta) {
                $parts = $meta.Split('|', 2)
                $uploader = $parts[0]
                if ($parts.Count -gt 1 -and $parts[1] -ne 'NA') { $license = $parts[1] }
            }
        } catch { }
        if (-not $Title) { $Title = "Teshii loop $Id" }

        Log "start $Id  $Title"
        Write-BuildProgress -ProgressFile $ProgressFile -Phase 'download' -Percent 0 -Message 'Downloading source video'
        if (-not (Test-Path -LiteralPath $source) -or (Get-Item -LiteralPath $source).Length -lt 100kb) {
            Log 'downloading...'
            $ytArgs = @('--no-playlist', '--no-warnings', '--no-progress',
                '-f', 'bv*[height<=1080]+ba/b[height<=1080]/b', '--merge-output-format', 'mp4')
            if ($MaxSeconds -gt 0) {
                $ytArgs += @('--download-sections', "*0-$($MaxSeconds + 2)", '--force-keyframes-at-cuts')
            }
            $ytArgs += @('-o', $source, $sourceUrl)
            & $ytDlp @ytArgs
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $source)) {
                throw 'Download failed. Update yt-dlp or try another link.'
            }
            $temporarySource = $source
        }
    }

    if (-not $Title) { $Title = "Teshii $Id" }
    $sourceInfo = Get-MediaInfo $source
    if ($sourceInfo.Duration -le 0) { throw 'The source video has no readable duration.' }
    Log ("source ready: {0} ({1}s, {2}x{3}, audio={4}, vfr={5})" -f $Title, [Math]::Round($sourceInfo.Duration, 2), $sourceInfo.Width, $sourceInfo.Height, $sourceInfo.HasAudio, $sourceInfo.IsVfr)
    if (-not $sourceInfo.Artist -and $isLocal) { $sourceInfo.Artist = '' }
    if (-not $uploader -and $sourceInfo.Artist) { $uploader = $sourceInfo.Artist }

    $encoderChoice = Select-VideoEncoder $Encoder
    Log ("encoder: {0} ({1})" -f $encoderChoice.Name, $(if ($encoderChoice.Hardware) { 'hardware' } else { 'software' }))

    $loop = Join-Path $Work 'loop.mp4'
    $tmpLoop = Join-Path $Work 'loop.tmp.mp4'
    Remove-Item -LiteralPath $tmpLoop -Force -ErrorAction SilentlyContinue
    $duration = [double]$sourceInfo.Duration
    $hasAudio = [bool]$sourceInfo.HasAudio

    # Normalise the sample aspect ratio as well: GIF and some phone videos
    # carry a non-square SAR that makes concat reject otherwise equal frames.
    $scale = 'scale=trunc(iw/2)*2:trunc(ih/2)*2,setsar=1'
    if ($MaxHeight -gt 0 -and $sourceInfo.Height -gt $MaxHeight) {
        $ratio = [double]$MaxHeight / [double]$sourceInfo.Height
        $targetW = [int]([Math]::Floor(($sourceInfo.Width * $ratio) / 2) * 2)
        $targetH = [int]([Math]::Floor($MaxHeight / 2) * 2)
        if ($targetW -lt 2) { $targetW = 2 }
        if ($targetH -lt 2) { $targetH = 2 }
        $scale = "scale=${targetW}:${targetH},setsar=1"
    }

    $qualityMap = @{
        high     = @{ Crf = 18; Preset = 'medium' }
        balanced = @{ Crf = 21; Preset = 'veryfast' }
        small    = @{ Crf = 25; Preset = 'veryfast' }
    }
    $q = $qualityMap[$Quality]
    $videoArgs = @()
    if ($encoderChoice.Name -eq 'libx264') {
        $videoArgs = @('-c:v', 'libx264', '-preset', $q.Preset, '-crf', [string]$q.Crf)
    } elseif ($encoderChoice.Name -eq 'h264_nvenc') {
        $videoArgs = @('-c:v', 'h264_nvenc', '-preset', 'p4', '-cq', [string]$q.Crf, '-b:v', '0')
    } elseif ($encoderChoice.Name -eq 'h264_qsv') {
        $videoArgs = @('-c:v', 'h264_qsv', '-global_quality', [string]$q.Crf)
    } elseif ($encoderChoice.Name -eq 'h264_amf') {
        $videoArgs = @('-c:v', 'h264_amf', '-quality', 'balanced', '-qp_i', [string]$q.Crf, '-qp_p', [string]$q.Crf)
    } else {
        $videoArgs = @('-c:v', $encoderChoice.Name, '-crf', [string]$q.Crf)
    }

    if ($duration -lt 2.0) {
        $repeat = [int][Math]::Ceiling(4.0 / [Math]::Max($duration, 0.25))
        if ($repeat -lt 1) { $repeat = 1 }
        if ($repeat -gt 8) { $repeat = 8 }
        Log "clip is shorter than 2s - repeating it $repeat time(s) and re-encoding"
        Write-BuildProgress -ProgressFile $ProgressFile -Phase 'encode' -Percent 0 -Message 'Encoding the short clip'
        $loopArgs = @('-y', '-stream_loop', [string]$repeat, '-i', $source, '-t', '4')
        $loopArgs += @('-map', '0:v:0')
        if ($hasAudio) { $loopArgs += @('-map', '0:a:0?', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000') }
        else { $loopArgs += @('-an') }
        $loopArgs += $videoArgs + @('-pix_fmt', 'yuv420p', '-vf', $scale, '-r', [string]$Fps, '-movflags', '+faststart', $tmpLoop)
        Invoke-FFmpeg -What 'short-loop' -Duration ([Math]::Min(4, $duration * ($repeat + 1))) -ProgressFile $ProgressFile -CancelFile $CancelFile -WorkDir $Work -Arguments $loopArgs | Out-Null
    } else {
        $t = [Math]::Min(0.8, [Math]::Round(($duration - 1.0) / 2, 2))
        if ($t -lt 0.25) { $t = 0.25 }
        if ($t -ge ($duration / 2.0)) { $t = [Math]::Max(0.1, [Math]::Round($duration / 4.0, 2)) }
        $ts = F $t
        $end = F ($duration - $t)
        $durEnd = F $duration

        $videoFilter = "[0:v]split=3[vm][vt][vh];" +
            "[vm]trim=start=${ts}:end=${end},setpts=PTS-STARTPTS,setsar=1[main];" +
            "[vt]trim=start=${end}:end=${durEnd},setpts=PTS-STARTPTS,setsar=1[tail];" +
            "[vh]trim=start=0:end=${ts},setpts=PTS-STARTPTS,setsar=1[head];" +
            "[tail][head]blend=all_expr='A*(1-T/${ts})+B*(T/${ts})',format=yuv420p,setsar=1[blend];" +
            "[main][blend]concat=n=2:v=1:a=0,${scale}[v]"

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

        Log ("encoding loop ($([Math]::Round($duration - $t, 2))s, fade $ts s, $Quality quality)...")
        Write-BuildProgress -ProgressFile $ProgressFile -Phase 'encode' -Percent 0 -Message 'Encoding and blending the loop'
        $loopArgs = @('-y', '-i', $source, '-filter_complex', $filter) + $maps + $videoArgs + @(
            '-pix_fmt', 'yuv420p', '-r', [string]$Fps, '-movflags', '+faststart', '-shortest', $tmpLoop)
        Invoke-FFmpeg -What 'encode' -Duration ([Math]::Max(0.5, $duration - $t)) -ProgressFile $ProgressFile -CancelFile $CancelFile -WorkDir $Work -Arguments $loopArgs | Out-Null
    }

    $loopInfo = Assert-FinalVideo -Path $tmpLoop -Label 'Encoded loop'
    if (Test-Path -LiteralPath $loop) {
        [System.IO.File]::Replace($tmpLoop, $loop, $null, $true)
    } else {
        Move-Item -LiteralPath $tmpLoop -Destination $loop
    }
    $loopInfo = Assert-FinalVideo -Path $loop -Label 'Published loop'
    Log ("loop ready: {0}s, {1}x{2}, {3}, {4} fps" -f [Math]::Round($loopInfo.Duration, 2), $loopInfo.Width, $loopInfo.Height, $loopInfo.VideoCodec, [Math]::Round($loopInfo.AverageFps, 1))

    Write-BuildProgress -ProgressFile $ProgressFile -Phase 'thumbnail' -Percent 0 -Message 'Generating a thumbnail'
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
            $thumbArgs = @('-y', '-ss', (F ([double]$at)), '-i', $loop, '-frames:v', '1', '-q:v', '3', $thumbTmp)
            try {
                Invoke-FFmpeg -What 'thumbnail' -ProgressFile '' -CancelFile $CancelFile -WorkDir $Work -Arguments $thumbArgs | Out-Null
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

    $livelyInfo = Get-LivelyInstall
    $appVersion = ''
    if ($livelyInfo.Found) { $appVersion = [string]$livelyInfo.Version }
    if (-not $appVersion -and $livelyInfo.Exe) {
        try { $appVersion = (Get-Item -LiteralPath $livelyInfo.Exe).VersionInfo.FileVersion } catch { }
    }
    $author = if ($uploader) { $uploader } elseif ($sourceInfo.Artist) { $sourceInfo.Artist } else { 'Unknown' }
    $licenseText = if ($license) { $license } else { 'Unknown' }
    $desc = if ($isLocal) { "Local video imported from $([System.IO.Path]::GetFileName($LocalPath))." } else { "Video loop from $sourceUrl." }

    $info = [ordered]@{}
    if ($appVersion) { $info.AppVersion = $appVersion }
    $info.Title = "$Title [loop]"
    $info.Thumbnail = if ($thumbOk) { 'thumbnail.jpg' } else { $null }
    $info.Preview = $null
    $info.Desc = $desc
    $info.Author = $author
    $info.License = $licenseText
    $info.Contact = if ($isLocal) { '' } else { $sourceUrl }
    $info.Type = 7
    $info.FileName = "$Id.mp4"
    $info.Arguments = $null
    $info.IsAbsolutePath = $false
    $info.Tags = $tags
    $info.Version = 1
    $info.Source = if ($isLocal) { Get-TeshiiFullPath $LocalPath } else { $sourceUrl }
    $info.Provider = $sourceProvider
    Write-JsonFileAtomic -Path (Join-Path $Library 'LivelyInfo.json') -Data $info -Depth 5

    if (-not $NoApply) {
        Write-BuildProgress -ProgressFile $ProgressFile -Phase 'apply' -Percent 0 -Message 'Applying and verifying the wallpaper in Lively'
        $apply = Invoke-LivelySetWallpaper -LibraryPath $Library -LayoutPath $livelyInfo.LayoutPath -TimeoutSeconds 25
        if (-not $apply.Success) {
            $rollback = if ($apply.RolledBack) { ' The previous wallpaper was restored.' } else { '' }
            throw ($apply.Error + $rollback)
        }
        Write-BuildProgress -ProgressFile $ProgressFile -Phase 'apply' -Percent 100 -Message 'Lively confirmed the new wallpaper'
        $last = [ordered]@{
            id        = $Id
            title     = $Title
            kind      = if ($isLocal) { 'local-video' } else { 'youtube' }
            source    = if ($isLocal) { Get-TeshiiFullPath $LocalPath } else { $sourceUrl }
            provider  = $sourceProvider
            library   = $Library
            duration  = [Math]::Round($loopInfo.Duration, 2)
            appliedAt = (Get-Date).ToString('s')
            verified  = $true
            layout    = [string]$apply.State.LayoutPath
        }
        Write-JsonFileAtomic -Path (Join-Path $Root 'last-applied.json') -Data $last -Depth 5
    } else {
        Log 'NoApply set - loop built, wallpaper not applied'
    }

    Write-BuildProgress -ProgressFile $ProgressFile -Phase 'done' -Percent 100 -Message 'Wallpaper build complete'
    Log "done $Id"
} catch {
    $message = $_.Exception.Message
    Write-BuildProgress -ProgressFile $ProgressFile -Phase 'failed' -Percent 0 -Message $message
    if ($message -match '(?i)cancelled') {
        if ($tmpLoop) { Remove-Item -LiteralPath $tmpLoop -Force -ErrorAction SilentlyContinue }
        Log 'build cancelled'
    }
    throw
} finally {
    # Never delete the user's own file. Remove only the temporary source this
    # build made (download or trim), plus partial encoding artifacts.
    if ($temporarySource -and (Test-Path -LiteralPath $temporarySource) -and $temporarySource -ne $LocalPath) {
        Remove-Item -LiteralPath $temporarySource -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath (Join-Path $Work 'ffmpeg.pid') -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $CancelFile -Force -ErrorAction SilentlyContinue
}
