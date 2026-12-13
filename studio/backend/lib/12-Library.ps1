# Wallpaper library, build queue, machine status, diagnostics and bootstrap.

$script:WallpaperItemsCache = $null
$script:DownloadsCache = $null
$script:BuilderProcessesCache = $null
$script:JobsLogTailCache = $null
$script:CursorPacksCache = $null

function Format-ClipDuration([double]$Seconds) {
    if (-not $Seconds -or $Seconds -le 0) { return '--:--' }
    $total = [int][Math]::Round($Seconds)
    return ('{0}:{1:00}' -f [int][Math]::Floor($total / 60), ($total % 60))
}

function Get-CatalogPreviewItems {
    $catalog = Get-CatalogData
    if (-not $catalog) { return @() }
    $installed = @{}
    if (Test-Path -LiteralPath $script:WallpapersRoot) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $script:WallpapersRoot -Directory -ErrorAction SilentlyContinue)) {
            if ($dir.Name -in @('Photos', 'Samples')) { continue }
            $installed[$dir.Name] = $true
        }
    }
    $items = @($catalog.items | Sort-Object -Property order -Descending | Where-Object { -not $installed.ContainsKey([string]$_.id) } | Select-Object -First $script:CatalogPreviewLimit)
    return @($items)
}

function Get-WallpaperItems {
    if ($script:WallpaperItemsCache) { return $script:WallpaperItemsCache }
    $last = Get-LastAppliedData
    $appliedId = [string](Get-Field $last 'id' '')
    $appliedSource = [string](Get-Field $last 'source' '')
    $paletteHex = $null
    if (Test-Path -LiteralPath $script:PaletteCacheFile) {
        $paletteHex = [string](Get-Field (Read-JsonData $script:PaletteCacheFile) 'hex' '')
        if ($paletteHex -notmatch '^#[0-9A-Fa-f]{6}$') { $paletteHex = $null }
    }
    $list = @()

    # Built video loops and interrupted builds.
    if (Test-Path -LiteralPath $script:WallpapersRoot) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $script:WallpapersRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
            if ($dir.Name -in @('Photos', 'Samples')) { continue }
            $loop = Join-Path $dir.FullName 'loop.mp4'
            $thumb = Join-Path $dir.FullName 'thumbnail.jpg'
            $part = @(Get-ChildItem -LiteralPath $dir.FullName -Filter '*.part' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
            $progress = Read-JsonData (Join-Path $dir.FullName 'progress.json')
            $phase = [string](Get-Field $progress 'phase' '')
            $active = Test-BuildActive $dir.Name
            $hasLoop = Test-Path -LiteralPath $loop
            if (-not $hasLoop -and -not $part.Count -and -not $progress -and -not $active) { continue }
            $catalogEntry = Get-CatalogEntry $dir.Name
            $title = ''
            $source = ''
            $origin = 'local'
            if ($catalogEntry) { $title = [string]$catalogEntry.title; $origin = 'catalog' }
            if ($appliedId -eq $dir.Name -and $last) {
                if (-not $title) { $title = [string](Get-Field $last 'title' $dir.Name) }
                if (-not $source) { $source = [string](Get-Field $last 'source' '') }
            }
            if (-not $title) {
                if ($dir.Name -like 'local-*') { $title = 'Local build ' + $dir.Name }
                elseif ($phase -eq 'failed') { $title = 'Failed build ' + $dir.Name }
                else { $title = $dir.Name }
            }
            $status = 'partial'
            if ($hasLoop) { $status = 'ready' }
            elseif ($active) { $status = 'downloading' }
            elseif ($phase -eq 'failed') { $status = 'failed' }
            elseif ($progress -and $phase -eq 'done' -and -not $hasLoop) { $status = 'failed' }
            $meta = Get-VideoMeta $loop
            $bytes = 0
            if ($hasLoop) { $bytes = (Get-Item -LiteralPath $loop).Length }
            elseif ($part.Count) { $bytes = $part[0].Length }
            $created = $dir.LastWriteTime.ToString('s')
            if ($hasLoop) { $created = (Get-Item -LiteralPath $loop).LastWriteTime.ToString('s') }
            $thumbPath = if (Test-Path -LiteralPath $thumb) { $thumb } else { $null }
            $detailBits = @()
            if ($meta.width -and $meta.height) { $detailBits += "$($meta.width) x $($meta.height)" }
            if ($meta.duration) { $detailBits += (Format-ClipDuration $meta.duration) }
            if ($status -eq 'ready') { $detailBits += 'Seamless loop' }
            elseif ($status -eq 'downloading') { $detailBits += "Building ($phase)" }
            elseif ($status -eq 'failed') { $detailBits += 'Last build failed' }
            elseif ($part.Count) { $detailBits += 'Partial source file' }
            $list += [ordered]@{
                id = $dir.Name
                title = $title
                kind = 'video'
                origin = $origin
                source = $(if ($hasLoop) { $loop } else { '' })
                thumb = $thumbPath
                width = [int]$meta.width
                height = [int]$meta.height
                duration = [double]$meta.duration
                bytes = [int64]$bytes
                status = $status
                accent = $(if ($paletteHex -and $appliedId -eq $dir.Name) { $paletteHex } else { $null })
                detail = ($detailBits -join ' | ')
                applied = ($appliedId -eq $dir.Name)
                createdAt = $created
            }
        }
    }

    # Installed bundled samples.
    if (Test-Path -LiteralPath $script:SamplesRoot) {
        $sampleFiles = @(Get-ChildItem -LiteralPath $script:SamplesRoot -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' } | Sort-Object Name)
        foreach ($file in $sampleFiles) {
            $slug = [System.IO.Path]::GetFileNameWithoutExtension($file.Name).ToLowerInvariant()
            $id = "sample-$slug"
            $dimensions = Get-ImageDimensions $file.FullName
            $applied = ($appliedId -eq $id) -or ($appliedSource -and $appliedSource -eq $file.FullName)
            $rawTitle = [System.IO.Path]::GetFileNameWithoutExtension($file.Name).Replace('-', ' ').Replace('_', ' ')
            $title = (Get-SafeName ((Get-Culture).TextInfo.ToTitleCase($rawTitle.ToLowerInvariant())))
            $list += [ordered]@{
                id = $id
                title = $title
                kind = 'photo'
                origin = 'sample'
                source = $file.FullName
                thumb = $file.FullName
                width = [int]$dimensions[0]
                height = [int]$dimensions[1]
                duration = 0
                bytes = [int64]$file.Length
                status = 'ready'
                accent = $(if ($paletteHex -and $applied) { $paletteHex } else { $null })
                detail = ('Bundled sample scene | {0} x {1}' -f $dimensions[0], $dimensions[1])
                applied = $applied
                createdAt = $file.LastWriteTime.ToString('s')
            }
        }
    }

    # Imported photos.
    if (Test-Path -LiteralPath $script:PhotosRoot) {
        $photos = @(Get-ChildItem -LiteralPath $script:PhotosRoot -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' } | Sort-Object Name)
        $used = @{}
        foreach ($file in $photos) {
            $slug = (Get-SafeName ([System.IO.Path]::GetFileNameWithoutExtension($file.Name))).ToLowerInvariant().Replace(' ', '-')
            $id = "photo-$slug"
            if ($used.ContainsKey($id)) {
                $hash = [System.BitConverter]::ToString(
                    [System.Security.Cryptography.SHA1]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($file.FullName))
                ).Replace('-', '').Substring(0, 6).ToLowerInvariant()
                $id = "$id-$hash"
            }
            $used[$id] = $true
            $dimensions = Get-ImageDimensions $file.FullName
            $applied = ($appliedId -eq $id) -or ($appliedSource -and $appliedSource -eq $file.FullName)
            $list += [ordered]@{
                id = $id
                title = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
                kind = 'photo'
                origin = 'local'
                source = $file.FullName
                thumb = $file.FullName
                width = [int]$dimensions[0]
                height = [int]$dimensions[1]
                duration = 0
                bytes = [int64]$file.Length
                status = 'ready'
                accent = $(if ($paletteHex -and $applied) { $paletteHex } else { $null })
                detail = ('Imported photo | {0} x {1}' -f $dimensions[0], $dimensions[1])
                applied = $applied
                createdAt = $file.LastWriteTime.ToString('s')
            }
        }
    }

    # Catalog preview entries that have no local build yet.
    $catalogItems = Get-CatalogPreviewItems
    $catalogTotal = 0
    $catalog = Get-CatalogData
    if ($catalog) { $catalogTotal = [int](Get-Field $catalog.counts 'total' 0) }
    foreach ($item in @($catalogItems)) {
        $detail = ('Catalog clip | {0}' -f (Format-ClipDuration ([double]$item.duration)))
        if ($item.character) { $detail = "$detail | $($item.character)" }
        if ($catalogTotal -gt $script:CatalogPreviewLimit) {
            $detail = "$detail | newest $($script:CatalogPreviewLimit) of $catalogTotal"
        }
        $list += [ordered]@{
            id = [string]$item.id
            title = [string]$item.title
            kind = 'video'
            origin = 'catalog'
            source = ''
            thumb = $null
            width = 0
            height = 0
            duration = [double]$item.duration
            bytes = 0
            status = 'not_downloaded'
            accent = $null
            detail = $detail
            applied = $false
            createdAt = $null
        }
    }

    $script:WallpaperItemsCache = @($list)
    return $script:WallpaperItemsCache
}

function Get-WallpaperItem([string]$Id) {
    return (@(Get-WallpaperItems) | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

function Get-BuilderProcesses {
    if ($null -ne $script:BuilderProcessesCache) { return $script:BuilderProcessesCache }
    try {
        $script:BuilderProcessesCache = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -and $_.CommandLine -like '*Build-VideoWallpaper.ps1*' })
    } catch { $script:BuilderProcessesCache = @() }
    return $script:BuilderProcessesCache
}

function Test-BuildActive([string]$Id) {
    foreach ($proc in @(Get-BuilderProcesses)) {
        $line = [string]$proc.CommandLine
        if ($line -match ('-Id\s+"?' + [regex]::Escape($Id) + '\b')) { return $true }
        if ($line -like "*$Id*") { return $true }
    }
    if (Test-Path -LiteralPath (Join-Path (Join-Path $script:WallpapersRoot $Id) 'loop.mp4')) { return $false }
    $progressPath = Join-Path (Join-Path $script:WallpapersRoot $Id) 'progress.json'
    if (Test-Path -LiteralPath $progressPath) {
        try {
            $progress = [System.IO.File]::ReadAllText($progressPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $phase = [string]$progress.phase
            if ($phase -and $phase -notin @('failed', 'done')) {
                $updated = [datetime]::MinValue
                if ([datetime]::TryParse([string]$progress.updatedAt, [ref]$updated)) {
                    if (((Get-Date) - $updated).TotalMinutes -lt 6) { return $true }
                }
            }
        } catch { }
    }
    return $false
}

function Get-DownloadItems {
    if ($script:DownloadsCache) { return $script:DownloadsCache }
    $ffmpeg = [bool](Get-CommandPath 'ffmpeg')
    $ytdlp = [bool](Get-CommandPath 'yt-dlp')
    if ($ytdlp) { $ytdlp = $true } elseif (Test-Path -LiteralPath (Join-Path $script:MavuikaRoot 'yt-dlp.exe')) { $ytdlp = $true }
    $list = @()

    if ($script:JobsLogTailCache -eq $null) { $script:JobsLogTailCache = Get-ShortTail $script:JobsLog 14 12000 }
    $logTail = [string]$script:JobsLogTailCache

    if (Test-Path -LiteralPath $script:WallpapersRoot) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $script:WallpapersRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
            if ($dir.Name -in @('Photos', 'Samples')) { continue }
            $loop = Join-Path $dir.FullName 'loop.mp4'
            $thumb = Join-Path $dir.FullName 'thumbnail.jpg'
            $progressPath = Join-Path $dir.FullName 'progress.json'
            $progress = Read-JsonData $progressPath
            $phase = [string](Get-Field $progress 'phase' '')
            $active = Test-BuildActive $dir.Name
            $hasLoop = Test-Path -LiteralPath $loop
            if (-not $hasLoop -and -not $progress -and -not $active -and -not (Test-Path -LiteralPath $dir.FullName)) { continue }
            $part = @(Get-ChildItem -LiteralPath $dir.FullName -Filter '*.part' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
            if (-not $hasLoop -and -not $progress -and -not $active -and -not $part.Count) { continue }
            $catalogEntry = Get-CatalogEntry $dir.Name
            $last = Get-LastAppliedData
            $title = ''
            if ($catalogEntry) { $title = [string]$catalogEntry.title }
            elseif ($last -and [string](Get-Field $last 'id' '') -eq $dir.Name) { $title = [string](Get-Field $last 'title' $dir.Name) }
            else { $title = $dir.Name }
            $status = 'partial'
            if ($hasLoop) { $status = 'ready' }
            elseif ($active) { $status = 'downloading' }
            elseif ($phase -eq 'failed') { $status = 'failed' }
            elseif ($progress -and $phase -eq 'done') { $status = 'failed' }
            $bytes = 0
            if ($hasLoop) { $bytes = (Get-Item -LiteralPath $loop).Length }
            elseif ($part.Count) { $bytes = $part[0].Length }
            $updated = $dir.LastWriteTime
            if ($hasLoop) { $updated = (Get-Item -LiteralPath $loop).LastWriteTime }
            elseif ($progress) {
                $parsed = [datetime]::MinValue
                if ([datetime]::TryParse([string](Get-Field $progress 'updatedAt' ''), [ref]$parsed)) { $updated = $parsed }
            }
            $percent = 0.0
            if ($progress) {
                $rawPercent = Get-Field $progress 'percent' 0
                if ($null -ne $rawPercent) { $percent = [double]$rawPercent }
            }
            if ($hasLoop) { $percent = 100 }
            $detail = ''
            if ($status -eq 'ready') { $detail = 'Loop ready. Apply it from the library or here.' }
            elseif ($status -eq 'downloading') { $detail = "Builder phase: $phase. Progress is read from progress.json." }
            elseif ($status -eq 'failed') { $detail = [string](Get-Field $progress 'message' 'The last build did not complete.') }
            elseif ($part.Count) { $detail = 'Only a partial source file exists; it was never encoded into a loop.' }
            $source = ''
            if ($catalogEntry) { $source = "https://youtu.be/$($dir.Name)" }
            elseif ($last -and [string](Get-Field $last 'id' '') -eq $dir.Name) { $source = [string](Get-Field $last 'source' '') }
            $duration = 0.0
            if ($catalogEntry) { $duration = [double]$catalogEntry.duration }
            elseif ($last -and [string](Get-Field $last 'id' '') -eq $dir.Name) { $duration = [double](Get-Field $last 'duration' 0) }
            $list += [ordered]@{
                id = $dir.Name
                title = $title
                status = $status
                bytes = [int64]$bytes
                source = $source
                thumb = $(if (Test-Path -LiteralPath $thumb) { $thumb } else { $null })
                updatedAt = $updated.ToString('s')
                detail = $detail
                logTail = $logTail
                canCancel = $active
                canBuild = ((-not $hasLoop) -and (-not $active) -and [bool]$catalogEntry -and $ffmpeg -and $ytdlp)
                outputPath = $(if ($hasLoop) { $loop } else { $null })
                progress = [Math]::Round([Math]::Max(0, [Math]::Min(100, $percent)), 1)
                phase = $phase
                duration = $duration
                track = $(if ($catalogEntry -and $catalogEntry.track) { [string]$catalogEntry.track } else { $null })
                character = $(if ($catalogEntry -and $catalogEntry.character) { [string]$catalogEntry.character } else { $null })
            }
        }
    }

    foreach ($item in @(Get-CatalogPreviewItems)) {
        $list += [ordered]@{
            id = [string]$item.id
            title = [string]$item.title
            status = 'not_downloaded'
            bytes = 0
            source = "https://youtu.be/$($item.id)"
            thumb = $null
            updatedAt = ''
            detail = ('Catalog entry. {0} source length. No local loop yet.' -f (Format-ClipDuration ([double]$item.duration)))
            logTail = ''
            canCancel = $false
            canBuild = ($ffmpeg -and $ytdlp)
            outputPath = $null
            progress = 0
            phase = ''
            duration = [double]$item.duration
            track = $(if ($item.track) { [string]$item.track } else { $null })
            character = $(if ($item.character) { [string]$item.character } else { $null })
        }
    }

    $script:DownloadsCache = @($list)
    return $script:DownloadsCache
}

function Get-WebView2Version {
    $paths = @(
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients',
        'HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients'
    )
    foreach ($path in $paths) {
        if (-not (Test-Path $path)) { continue }
        foreach ($key in @(Get-ChildItem $path -ErrorAction SilentlyContinue)) {
            try {
                $value = Get-ItemProperty $key.PSPath -ErrorAction Stop
                if ([string]$value.name -match 'WebView2' -and $value.pv) { return [string]$value.pv }
            } catch { }
        }
    }
    return $null
}

function Get-DotnetDesktopVersion {
    $root = Join-Path $env:ProgramFiles 'dotnet\shared\Microsoft.WindowsDesktop.App'
    if (-not (Test-Path -LiteralPath $root)) { return $null }
    $versions = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
    if (-not $versions.Count) { return $null }
    $parsed = @()
    foreach ($version in $versions) {
        try { $parsed += [pscustomobject]@{ name = $version; version = [version]$version } } catch { }
    }
    if (-not $parsed.Count) { return [string]$versions[0] }
    return [string](($parsed | Sort-Object -Property version -Descending | Select-Object -First 1).name)
}

function Get-ProfileFileCount {
    if (-not (Test-Path -LiteralPath $script:ProfilesRoot)) { return 0 }
    return [int](@(Get-ChildItem -LiteralPath $script:ProfilesRoot -File -Filter '*.json' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '^_' }).Count)
}

function Get-ActiveProfileRecord {
    $path = Join-Path $script:ProfilesRoot '_active.json'
    return Read-JsonData $path
}

function Get-SystemStatus {
    $osVersion = [Environment]::OSVersion.Version
    $productName = 'Windows'
    $build = [string]$osVersion.Build
    try {
        $current = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        if ($current.ProductName) { $productName = [string]$current.ProductName }
        $build = [string]$current.CurrentBuild + '.' + [string]$current.UBR
    } catch { }
    $osName = if ([int]$osVersion.Build -ge 22000) { 'Windows 11' } else { $productName }

    $admin = $false
    try {
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object System.Security.Principal.WindowsPrincipal($identity)
        $admin = $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { }

    $dpi = 100
    try {
        $metrics = Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -ErrorAction Stop
        if ($metrics.AppliedDPI) { $dpi = [int][Math]::Round(([double]$metrics.AppliedDPI / 96.0) * 100) }
    } catch { }

    $resolution = '1920 x 1080'
    try {
        $area = Get-WorkArea
        $resolution = "$($area.Width) x $($area.Height)"
    } catch { }

    $gpu = 'Not detected'
    try {
        $video = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($video -and $video.Name) { $gpu = [string]$video.Name }
    } catch { }

    $rainmeter = Get-RainmeterInstall
    $lively = Get-LivelyInstall
    $ttb = Get-TranslucentTbInstall

    $ffmpegPath = Get-CommandPath 'ffmpeg'

    $libraryBytes = 0
    foreach ($folder in @($script:WallpapersRoot, $script:CursorsRoot, $script:ProfilesRoot)) {
        if (Test-Path -LiteralPath $folder) {
            try {
                $sum = (Get-ChildItem -LiteralPath $folder -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
                if ($sum) { $libraryBytes += [int64]$sum }
            } catch { }
        }
    }

    $freeBytes = 0; $totalBytes = 0
    try {
        $drive = New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot($script:Root))
        $freeBytes = [int64]$drive.AvailableFreeSpace
        $totalBytes = [int64]$drive.TotalSize
    } catch { }

    $lastApplied = Get-LastAppliedData
    $lastAppliedItem = $null
    if ($lastApplied) {
        $lastAppliedItem = [ordered]@{
            id = [string](Get-Field $lastApplied 'id' '')
            title = [string](Get-Field $lastApplied 'title' '')
            kind = [string](Get-Field $lastApplied 'kind' '')
            source = [string](Get-Field $lastApplied 'source' '')
            appliedAt = [string](Get-Field $lastApplied 'appliedAt' (Get-Date).ToString('s'))
        }
    }

    $wallpapers = @(Get-WallpaperItems)
    $downloads = @(Get-DownloadItems)
    $cursors = @(Get-CursorPacks)
    $cursorNames = @($cursors | ForEach-Object { [string]$_['name'] } | Select-Object -Unique)
    $activeProfile = Get-ActiveProfileRecord
    $activeName = $null
    if ($activeProfile) { $activeName = [string](Get-Field $activeProfile 'name' '') }
    $queueActive = @($downloads | Where-Object { $_.status -eq 'downloading' }).Count

    return [ordered]@{
        root = $script:Root
        os = $osName
        build = $build
        arch = $env:PROCESSOR_ARCHITECTURE
        admin = $admin
        powershell = $PSVersionTable.PSVersion.ToString()
        webview2 = Get-WebView2Version
        dotnet = Get-DotnetDesktopVersion
        resolution = $resolution
        gpu = $gpu
        dpi = $dpi
        rainmeter = [ordered]@{
            installed = [bool]$rainmeter.Found
            running = (Test-ProcessName 'Rainmeter')
            path = $(if ($rainmeter.Exe) { [string]$rainmeter.Exe } else { $null })
            version = $(if ($rainmeter.Version) { [string]$rainmeter.Version } else { $null })
            detail = $null
        }
        lively = [ordered]@{
            installed = [bool]$lively.Found
            running = (Test-ProcessName 'Lively')
            path = $(if ($lively.Exe) { [string]$lively.Exe } else { $null })
            version = $(if ($lively.Version) { [string]$lively.Version } else { $null })
            detail = $(if ($lively.Found) { [string]$lively.Kind } else { $null })
        }
        translucentTb = [ordered]@{
            installed = [bool]$ttb.Found
            running = (Test-ProcessName 'TranslucentTB')
            path = $(if ($ttb.Exe) { [string]$ttb.Exe } else { $null })
            version = $(if ($ttb.Version) { [string]$ttb.Version } else { $null })
            detail = $(if ($ttb.Found) { [string]$ttb.Kind } else { $null })
            settingsPath = $(if ($ttb.SettingsPath) { [string]$ttb.SettingsPath } else { $null })
            launchTarget = $(if ($ttb.LaunchTarget) { [string]$ttb.LaunchTarget } else { $null })
            kind = [string](Get-Field $ttb 'Kind' 'none')
        }
        ffmpeg = [ordered]@{ available = [bool]$ffmpegPath; path = $(if ($ffmpegPath) { $ffmpegPath } else { $null }) }
        storage = [ordered]@{ libraryBytes = [int64]$libraryBytes; freeBytes = [int64]$freeBytes; totalBytes = [int64]$totalBytes }
        activeProfile = $activeName
        lastApplied = $lastAppliedItem
        localWallpapers = @($wallpapers | Where-Object { $_.status -eq 'ready' -or $_.status -eq 'partial' }).Count
        cursorPacks = $cursorNames.Count
        profiles = Get-ProfileFileCount
        queueActive = $queueActive
        backendVersion = $script:BackendVersion
    }
}

function Get-Diagnostics {
    $status = Get-SystemStatus
    $list = @()
    $osBuild = 0
    try { $osBuild = [int]([Environment]::OSVersion.Version.Build) } catch { }
    $list += [ordered]@{ id = 'windows'; label = $status.os; detail = $(if ($osBuild -ge 22000) { "Windows build $($status.build) supports the shell hooks Studio uses." } else { "Build $($status.build) predates the Windows 11 shell accent APIs; Studio degrades instead of pretending." }); status = $(if ($osBuild -ge 22000) { 'ready' } else { 'warning' }); version = $status.build }
    $list += [ordered]@{ id = 'webview2'; label = 'WebView2 Runtime'; detail = $(if ($status.webview2) { 'The Studio desktop shell can render through WebView2.' } else { 'WebView2 was not found; install the Evergreen runtime.' }); status = $(if ($status.webview2) { 'ready' } else { 'missing' }); version = $status.webview2 }
    $psOk = $false
    try { $psOk = ($PSVersionTable.PSVersion -ge [version]'5.1') } catch { }
    $list += [ordered]@{ id = 'powershell'; label = 'PowerShell'; detail = 'Runs the local customization engine.'; status = $(if ($psOk) { 'ready' } else { 'missing' }); version = $status.powershell }
    $list += [ordered]@{ id = 'dotnet'; label = '.NET Desktop Runtime'; detail = $(if ($status.dotnet) { 'Available for the original WPF Studio fallback.' } else { 'The WPF fallback needs a desktop runtime; the Tauri Studio does not.' }); status = $(if ($status.dotnet) { 'ready' } else { 'warning' }); version = $status.dotnet }
    $list += [ordered]@{ id = 'ffmpeg'; label = 'FFmpeg'; detail = $(if ($status.ffmpeg.available) { 'Encodes seamless video loops and thumbnails.' } else { 'Install FFmpeg to build video wallpapers.' }); status = $(if ($status.ffmpeg.available) { 'ready' } else { 'missing' }); version = $null }
    $ytdlp = Get-CommandPath 'yt-dlp'
    $list += [ordered]@{ id = 'ytdlp'; label = 'yt-dlp'; detail = $(if ($ytdlp) { 'Fetches catalog clips before they are looped.' } else { 'Optional: needed only for catalog downloads.' }); status = $(if ($ytdlp) { 'ready' } else { 'warning' }); version = $null }
    $list += [ordered]@{ id = 'lively'; label = 'Lively Wallpaper'; detail = $(if ($status.lively.installed) { 'Plays and verifies video wallpaper playback.' } else { 'Video wallpapers cannot be applied without Lively.' }); status = $(if ($status.lively.installed) { 'ready' } else { 'missing' }); version = $status.lively.version }
    $list += [ordered]@{ id = 'rainmeter'; label = 'Rainmeter'; detail = $(if ($status.rainmeter.installed) { 'Hosts the Mavuika desktop widgets.' } else { 'Widget controls need Rainmeter and the Mavuika skins.' }); status = $(if ($status.rainmeter.installed) { 'ready' } else { 'missing' }); version = $status.rainmeter.version }
    $list += [ordered]@{ id = 'translucenttb'; label = 'TranslucentTB'; detail = $(if ($status.translucentTb.installed) { 'Controls the taskbar surface style.' } else { 'Optional: the Windows taskbar stays at its default style.' }); status = $(if ($status.translucentTb.installed) { 'ready' } else { 'warning' }); version = $status.translucentTb.version }
    $scripts = @(
        (Join-Path $script:Root 'Teshii Studio.ps1'),
        (Join-Path $script:Root 'Teshii.Storage.ps1'),
        $script:Builder,
        $script:CursorBuilder,
        $script:CustomCursorBuilder,
        $script:CrosshairScript,
        $script:StartScript
    )
    $missing = @($scripts | Where-Object { -not (Test-Path -LiteralPath $_) })
    $list += [ordered]@{ id = 'scripts'; label = 'Studio scripts'; detail = $(if ($missing.Count -eq 0) { 'Engine, storage helpers, builders and overlay are present.' } else { "Missing: $([System.IO.Path]::GetFileName($missing[0]))" }); status = $(if ($missing.Count -eq 0) { 'ready' } else { 'missing' }); version = $null }
    $writable = $false
    try {
        New-Item -ItemType Directory -Force -Path $script:Root | Out-Null
        $probe = Join-Path $script:Root ('.write-probe-' + [guid]::NewGuid().ToString('N') + '.tmp')
        [System.IO.File]::WriteAllText($probe, 'ok')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        $writable = $true
    } catch { }
    $list += [ordered]@{ id = 'storage'; label = 'Writable Studio folder'; detail = $(if ($writable) { $script:Root } else { 'Documents\Teshii is not writable for this user.' }); status = $(if ($writable) { 'ready' } else { 'missing' }); version = $null }
    $resourceSamples = @()
    if (Test-Path -LiteralPath $script:SampleResourceRoot) {
        $resourceSamples = @(Get-ChildItem -LiteralPath $script:SampleResourceRoot -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' })
    }
    $installedSamples = @()
    if (Test-Path -LiteralPath $script:SamplesRoot) {
        $installedSamples = @(Get-ChildItem -LiteralPath $script:SamplesRoot -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' })
    }
    $sampleTotal = [Math]::Max($resourceSamples.Count, 6)
    $sampleDetail = if ($installedSamples.Count -ge $sampleTotal -and $resourceSamples.Count -gt 0) { 'Bundled sample scenes are installed in Wallpapers\Samples.' }
        elseif ($resourceSamples.Count -eq 0) { 'Bundled scene files are not present in this Studio build.' }
        else { "$($installedSamples.Count) of $($resourceSamples.Count) bundled scenes are installed. Use Settings > Reinstall sample scenes." }
    $list += [ordered]@{ id = 'samples'; label = 'Bundled scenes'; detail = $sampleDetail; status = $(if ($resourceSamples.Count -gt 0 -and $installedSamples.Count -ge $resourceSamples.Count) { 'ready' } else { 'warning' }); version = $(if ($resourceSamples.Count -gt 0) { "$($installedSamples.Count)/$($resourceSamples.Count)" } else { $null }) }
    return @($list)
}

function Get-Activity {
    $entries = @()
    $last = Get-LastAppliedData
    if ($last) {
        $entries += [ordered]@{ at = [string](Get-Field $last 'appliedAt' ''); text = "Applied $([string](Get-Field $last 'title' 'a wallpaper'))"; tone = 'success' }
    }
    $active = Get-ActiveProfileRecord
    if ($active) {
        $entries += [ordered]@{ at = [string](Get-Field $active 'appliedAt' ''); text = "Profile restored: $([string](Get-Field $active 'name' 'profile'))"; tone = 'success' }
    }
    if (Test-Path -LiteralPath $script:WallpapersRoot) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $script:WallpapersRoot -Directory -ErrorAction SilentlyContinue)) {
            if ($dir.Name -in @('Photos', 'Samples')) { continue }
            $loop = Join-Path $dir.FullName 'loop.mp4'
            if (Test-Path -LiteralPath $loop) {
                $catalog = Get-CatalogEntry $dir.Name
                $title = if ($catalog) { [string]$catalog.title } else { $dir.Name }
                $entries += [ordered]@{ at = (Get-Item -LiteralPath $loop).LastWriteTime.ToString('s'); text = "Built loop: $title"; tone = 'success' }
            } else {
                $progress = Read-JsonData (Join-Path $dir.FullName 'progress.json')
                if ($progress -and [string](Get-Field $progress 'phase' '') -eq 'failed') {
                    $entries += [ordered]@{ at = [string](Get-Field $progress 'updatedAt' $dir.LastWriteTime.ToString('s')); text = "Build failed: $([string](Get-Field $progress 'message' $dir.Name))"; tone = 'error' }
                }
            }
        }
    }
    $entries = @($entries | Where-Object { $_.at } | Sort-Object -Property at -Descending | Select-Object -First 8)
    return @($entries)
}

function Get-Bootstrap {
    $status = Get-SystemStatus
    $wallpapers = @(Get-WallpaperItems)
    $downloads = @(Get-DownloadItems)
    return [ordered]@{
        status = $status
        settings = Get-StudioSettings
        wallpapers = $wallpapers
        themes = @(Get-ThemePresets)
        cursors = @(Get-CursorPacks)
        widgets = @(Get-WidgetItems)
        widgetSettings = Get-WidgetSettings
        crosshair = Get-CrosshairState
        taskbar = Get-TaskbarState
        shell = Get-ShellState
        start = Get-StartState
        profiles = @(Get-ProfileSummaries)
        downloads = $downloads
        diagnostics = @(Get-Diagnostics)
        activity = @(Get-Activity)
    }
}
