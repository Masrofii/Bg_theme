# Queue control for wallpaper builds. Runs the existing builder scripts unchanged.

function Get-BuildProcessRecords {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object {
                $_.CommandLine -and (
                    $_.CommandLine -like '*Build-VideoWallpaper.ps1*' -or
                    $_.CommandLine -like '*Build-Job.ps1*'
                )
            })
    } catch { return @() }
}

function Get-BuildProcessTree([int]$RootId) {
    $all = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
    $ids = New-Object System.Collections.Generic.List[int]
    $queue = New-Object System.Collections.Generic.Queue[int]
    $queue.Enqueue($RootId)
    while ($queue.Count -gt 0) {
        $current = $queue.Dequeue()
        if ($ids.Contains($current)) { continue }
        $ids.Add($current) | Out-Null
        foreach ($process in $all) {
            if ([int]$process.ParentProcessId -eq $current) { $queue.Enqueue([int]$process.ProcessId) }
        }
    }
    return @($ids)
}

function Stop-BuildForId([string]$Id) {
    $targets = @(Get-BuildProcessRecords | Where-Object {
        $line = [string]$_.CommandLine
        ($Id -and $line -like "*$Id*") -or (-not $Id -and $line -like '*Build-VideoWallpaper.ps1*')
    })
    $stopped = 0
    foreach ($target in $targets) {
        foreach ($procId in @(Get-BuildProcessTree ([int]$target.ProcessId))) {
            if ($procId -eq $PID) { continue }
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        }
        $stopped++
    }
    return $stopped
}

function Start-BuildJob([string]$Id, [int]$MaxSeconds, [string]$LocalPath, [string]$Title) {
    if (-not (Test-Path -LiteralPath $script:Builder)) { throw 'Build-VideoWallpaper.ps1 is missing from Documents\Teshii.' }
    $jobScript = Join-Path $PSScriptRoot 'Build-Job.ps1'
    if (-not (Test-Path -LiteralPath $jobScript)) { throw 'The Studio build job wrapper is missing.' }
    if (-not (Get-CommandPath 'ffmpeg')) { throw 'FFmpeg is required to build video wallpapers. Install it from Setup.' }
    if (-not $LocalPath -and -not (Get-CommandPath 'yt-dlp')) { throw 'yt-dlp is required to download catalog clips. Install it from Setup.' }

    if ($Id) {
        $folder = Join-Path $script:WallpapersRoot $Id
        if (Test-Path -LiteralPath $folder) {
            Remove-Item -LiteralPath (Join-Path $folder 'cancel.flag') -Force -ErrorAction SilentlyContinue
        }
    } else {
        foreach ($folder in @(Get-ChildItem -LiteralPath $script:WallpapersRoot -Directory -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath (Join-Path $folder.FullName 'cancel.flag') -Force -ErrorAction SilentlyContinue
        }
    }

    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $jobScript)
    if ($LocalPath) {
        $arguments += @('-LocalPath', $LocalPath)
    } else {
        $arguments += @('-Id', $Id)
    }
    if ($MaxSeconds -gt 0) { $arguments += @('-MaxSeconds', [string]$MaxSeconds) }
    if ($Title) { $arguments += @('-Title', $Title) }
    $process = Start-Process -FilePath $ps -ArgumentList $arguments -WindowStyle Hidden -PassThru
    return [ordered]@{ pid = $process.Id; started = $true }
}

function Invoke-DownloadsBuild($Payload) {
    $Id = [string](Get-Field $Payload 'id' '')
    if (-not $Id) { throw 'Choose a catalog entry to build.' }
    $item = Get-WallpaperItem $Id
    if (-not $item) { throw "Catalog entry '$Id' was not found." }
    if ([string]$item.status -eq 'ready') { throw 'That wallpaper already has a finished loop. Apply it from the library.' }
    if ([string]$item.origin -ne 'catalog') { throw 'Only Mavuika catalog entries can be downloaded by id.' }
    if (Test-BuildActive $Id) { throw 'That build is already running.' }
    $entry = Get-CatalogEntry $Id
    if (-not $entry) { throw 'That id is not present in the Mavuika catalog.' }
    $maxSeconds = [int](Get-Field $Payload 'maxSeconds' 0)
    $maxSeconds = [Math]::Max(0, [Math]::Min(120, $maxSeconds))
    $title = [string](Get-Field $Payload 'title' $entry.title)
    $job = Start-BuildJob $Id $maxSeconds '' $title
    return [ordered]@{
        id = $Id
        title = [string]$entry.title
        pid = $job.pid
        maxSeconds = $maxSeconds
        log = $script:JobsLog
    }
}

function Invoke-DownloadsBuildLocal($Payload) {
    $path = [string](Get-Field $Payload 'path' '')
    if (-not $path) { throw 'Choose a local video file to loop.' }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "The video file was not found: $path" }
    if ($path -notmatch '\.(mp4|webm|mkv|mov|avi|m4v)$') { throw 'Use an MP4, WebM, MKV, MOV, AVI or M4V video.' }
    $activeLocal = @(Get-BuildProcessRecords | Where-Object { $_.CommandLine -like '*Build-Job.ps1*' -and $_.CommandLine -like '*-LocalPath*' })
    if ($activeLocal.Count -gt 0) { throw 'A local video build is already running. Wait for it to finish.' }
    $maxSeconds = [int](Get-Field $Payload 'maxSeconds' 0)
    $maxSeconds = [Math]::Max(0, [Math]::Min(120, $maxSeconds))
    $job = Start-BuildJob '' $maxSeconds (Get-TeshiiFullPath $path) ''
    return [ordered]@{
        path = $path
        pid = $job.pid
        maxSeconds = $maxSeconds
        log = $script:JobsLog
    }
}

function Invoke-DownloadsCancel($Payload) {
    $Id = [string](Get-Field $Payload 'id' '')
    if (-not $Id) { throw 'Choose the build to cancel.' }
    $folder = Join-Path $script:WallpapersRoot $Id
    $active = Test-BuildActive $Id
    if (-not $active) { throw 'That build is not running.' }
    if (Test-Path -LiteralPath $folder) {
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $folder 'cancel.flag'), 'cancel')
    }
    Start-Sleep -Milliseconds 900
    $stopped = 0
    if (Test-BuildActive $Id) { $stopped = Stop-BuildForId $Id }
    $progressPath = Join-Path $folder 'progress.json'
    if (Test-Path -LiteralPath $progressPath) {
        try {
            $progress = Read-JsonData $progressPath
            if ($progress) {
                $payload = [ordered]@{
                    phase = 'failed'
                    percent = [double](Get-Field $progress 'percent' 0)
                    message = 'Build cancelled from Teshii Studio.'
                    updatedAt = (Get-Date).ToString('s')
                }
                Write-JsonData $progressPath $payload 4
            }
        } catch { }
    }
    return [ordered]@{
        id = $Id
        cancelled = $true
        killed = ($stopped -gt 0)
        running = (Test-BuildActive $Id)
    }
}
