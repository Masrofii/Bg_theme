# Teshii Studio shared storage, archive and dependency helpers.
# This file is intentionally UI-free so it can be dot-sourced by the app,
# the media builders and Pester tests.

$script:TeshiiStorageLock = New-Object object

function Write-Utf8FileAtomic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content,
        [switch]$NoBackup
    )

    $full = [System.IO.Path]::GetFullPath($Path)
    $dir = [System.IO.Path]::GetDirectoryName($full)
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }

    $tmp = "$full.tmp"
    $bak = "$full.bak"
    [System.Threading.Monitor]::Enter($script:TeshiiStorageLock)
    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($tmp, $Content, $utf8)
        if (Test-Path -LiteralPath $full) {
            if ($NoBackup) {
                # File.Replace cannot take a null backup on .NET Framework.
                # Keep the existing file aside so a failed publish can be undone.
                $aside = "$full.invalid"
                Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
                [System.IO.File]::Move($full, $aside)
                try {
                    [System.IO.File]::Move($tmp, $full)
                } catch {
                    if (Test-Path -LiteralPath $aside) { [System.IO.File]::Move($aside, $full) }
                    throw
                }
                Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
            } else {
                [System.IO.File]::Replace($tmp, $full, $bak, $true)
            }
        } else {
            [System.IO.File]::Move($tmp, $full)
        }
    } finally {
        [System.Threading.Monitor]::Exit($script:TeshiiStorageLock)
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
}

function Write-JsonFileAtomic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]$Data,
        [int]$Depth = 10
    )

    $json = $Data | ConvertTo-Json -Depth $Depth
    if ([string]::IsNullOrWhiteSpace($json)) {
        throw "Refusing to write empty JSON to $Path"
    }
    # Validate before replacing a known-good file.
    $null = $json | ConvertFrom-Json

    # Do not overwrite a good .bak with a corrupt current file. Recovery keeps
    # the corrupt copy separately, so the last known-good backup stays intact.
    $skipBackup = $false
    $full = [System.IO.Path]::GetFullPath($Path)
    if (Test-Path -LiteralPath $full) {
        try {
            $existing = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
            $null = $existing | ConvertFrom-Json
        } catch {
            $skipBackup = $true
        }
    }
    Write-Utf8FileAtomic -Path $Path -Content $json -NoBackup:$skipBackup
}

function Read-JsonFileWithRecovery {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    $full = [System.IO.Path]::GetFullPath($Path)
    $result = [pscustomobject]@{
        Data        = $null
        Source      = 'none'
        MainError   = $null
        BackupError = $null
        CorruptCopy = $null
    }

    if (Test-Path -LiteralPath $full) {
        try {
            $text = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
            if ([string]::IsNullOrWhiteSpace($text)) { throw 'file is empty' }
            $result.Data = $text | ConvertFrom-Json
            $result.Source = 'main'
            return $result
        } catch {
            $result.MainError = $_.Exception.Message
            try {
                $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
                $copy = "$full.corrupt-$stamp"
                Copy-Item -LiteralPath $full -Destination $copy -Force -ErrorAction Stop
                $result.CorruptCopy = $copy
            } catch {
                # The original error is the useful one; keep the recovery going.
            }
        }
    }

    $bak = "$full.bak"
    if (Test-Path -LiteralPath $bak) {
        try {
            $text = [System.IO.File]::ReadAllText($bak, [System.Text.Encoding]::UTF8)
            if ([string]::IsNullOrWhiteSpace($text)) { throw 'backup is empty' }
            $result.Data = $text | ConvertFrom-Json
            $result.Source = 'backup'
            return $result
        } catch {
            $result.BackupError = $_.Exception.Message
        }
    }

    return $result
}

function Test-ZipEntryName {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return [pscustomobject]@{ Ok = $false; Reason = 'empty entry name' }
    }

    $normalized = $Name -replace '/', '\'
    if ($normalized.StartsWith('\')) {
        return [pscustomobject]@{ Ok = $false; Reason = 'absolute path' }
    }
    if ($normalized -match '^[A-Za-z]:') {
        return [pscustomobject]@{ Ok = $false; Reason = 'drive-letter path' }
    }

    $reserved = @('CON', 'PRN', 'AUX', 'NUL', 'CLOCK$', 'CONIN$', 'CONOUT$')
    $segments = @($normalized -split '\\')
    foreach ($segment in $segments) {
        if ($segment -eq '' -or $segment -eq '.') { continue }
        if ($segment -eq '..') {
            return [pscustomobject]@{ Ok = $false; Reason = 'parent-directory traversal' }
        }
        if ($segment -match '[<>:"|?*]') {
            return [pscustomobject]@{ Ok = $false; Reason = 'invalid Windows character' }
        }
        if ($segment -match '[\x00-\x1F]') {
            return [pscustomobject]@{ Ok = $false; Reason = 'control character' }
        }
        if ($segment.EndsWith('.') -or $segment.EndsWith(' ')) {
            return [pscustomobject]@{ Ok = $false; Reason = 'trailing dot or space' }
        }
        $base = ($segment -split '\.')[0].TrimEnd('.', ' ')
        if ($reserved -contains $base.ToUpperInvariant()) {
            return [pscustomobject]@{ Ok = $false; Reason = 'reserved Windows device name' }
        }
        if ($base -match '^(COM|LPT)[1-9]$') {
            return [pscustomobject]@{ Ok = $false; Reason = 'reserved Windows device name' }
        }
    }

    return [pscustomobject]@{ Ok = $true; Reason = '' }
}

function Expand-ZipSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Archive,
        [Parameter(Mandatory = $true)][string]$Dest,
        [int]$MaxEntries = 2000,
        [long]$MaxTotalBytes = 536870912,
        [long]$MaxEntryBytes = 268435456,
        [double]$MaxCompressionRatio = 100
    )

    if (-not (Test-Path -LiteralPath $Archive)) { throw "Archive not found: $Archive" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $destFull = [System.IO.Path]::GetFullPath($Dest).TrimEnd('\') + '\'
    if (-not (Test-Path -LiteralPath $destFull)) {
        New-Item -ItemType Directory -Force -Path $destFull | Out-Null
    }

    $blockedExtensions = @(
        '.exe', '.dll', '.com', '.scr', '.msi', '.msix', '.appx', '.cpl',
        '.bat', '.cmd', '.ps1', '.psm1', '.vbs', '.vbe', '.js', '.jse',
        '.wsf', '.wsh', '.hta', '.lnk', '.jar', '.py', '.lua', '.reg'
    )

    $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        if ($zip.Entries.Count -gt $MaxEntries) {
            throw "Archive has $($zip.Entries.Count) entries; the safe limit is $MaxEntries."
        }

        $total = [long]0
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

        foreach ($entry in $zip.Entries) {
            $nameCheck = Test-ZipEntryName $entry.FullName
            if (-not $nameCheck.Ok) {
                throw "Unsafe archive entry '$($entry.FullName)': $($nameCheck.Reason)."
            }

            $target = [System.IO.Path]::GetFullPath((Join-Path $destFull $entry.FullName))
            if (-not $target.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Unsafe archive entry '$($entry.FullName)': path escapes the staging folder."
            }

            if ([string]::IsNullOrEmpty($entry.Name)) {
                New-Item -ItemType Directory -Force -Path $target | Out-Null
                continue
            }

            $ext = [System.IO.Path]::GetExtension($entry.Name).ToLowerInvariant()
            if ($blockedExtensions -contains $ext) {
                throw "Archive contains executable or script content ('$($entry.FullName)'). Widget packs with code are blocked until they can be verified."
            }

            if ($entry.Length -gt $MaxEntryBytes) {
                throw "Archive entry '$($entry.FullName)' is larger than the $([Math]::Round($MaxEntryBytes / 1MB)) MB limit."
            }

            $total += $entry.Length
            if ($total -gt $MaxTotalBytes) {
                throw "Archive expands beyond the $([Math]::Round($MaxTotalBytes / 1MB)) MB limit."
            }

            if ($entry.CompressedLength -gt 0) {
                $ratio = [double]$entry.Length / [double]$entry.CompressedLength
                if ($ratio -gt $MaxCompressionRatio) {
                    throw "Archive entry '$($entry.FullName)' has a suspicious compression ratio ($([Math]::Round($ratio, 1))x)."
                }
            }

            if (-not $seen.Add($target)) {
                throw "Archive contains duplicate entry '$($entry.FullName)'."
            }

            $parent = [System.IO.Path]::GetDirectoryName($target)
            if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $false)
        }
    } finally {
        $zip.Dispose()
    }
}

function Resolve-TeshiiTool {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [string[]]$ExtraPaths = @()
    )

    $extraPaths = @($ExtraPaths | Where-Object { $_ })
    foreach ($candidate in $extraPaths) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return [System.IO.Path]::GetFullPath($candidate)
        }
    }

    $command = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command -and $command.Source) { return $command.Source }
    return $null
}

function Get-LivelyInstall {
    [CmdletBinding()]
    param()

    $result = [pscustomobject]@{
        Found         = $false
        Kind          = 'none'
        Exe           = $null
        LaunchTarget  = $null
        Version       = $null
        InstallFolder = $null
    }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Lively Wallpaper\Lively.exe'),
        (Join-Path $env:ProgramFiles 'Lively Wallpaper\Lively.exe')
    )
    if (${env:ProgramFiles(x86)}) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Lively Wallpaper\Lively.exe')
    }

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $result.Found = $true
            $result.Kind = 'standalone'
            $result.Exe = [System.IO.Path]::GetFullPath($candidate)
            $result.LaunchTarget = $result.Exe
            $result.InstallFolder = Split-Path -Parent $result.Exe
            try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
            return $result
        }
    }

    $uninstallRoots = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($root in $uninstallRoots) {
        if (-not (Test-Path $root)) { continue }
        foreach ($key in Get-ChildItem $root -ErrorAction SilentlyContinue) {
            $value = Get-ItemProperty $key.PSPath -ErrorAction SilentlyContinue
            if ($value.DisplayName -notmatch '^Lively Wallpaper') { continue }
            $folder = [string]$value.InstallLocation
            $exe = if ($folder) { Join-Path $folder 'Lively.exe' } else { '' }
            if ($exe -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
                $result.Found = $true
                $result.Kind = 'standalone'
                $result.Exe = [System.IO.Path]::GetFullPath($exe)
                $result.LaunchTarget = $result.Exe
                $result.InstallFolder = Split-Path -Parent $result.Exe
                try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
                return $result
            }
        }
    }

    $package = Get-AppxPackage -Name 'rocksdanister.LivelyWallpaper' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($package) {
        $appId = 'Lively'
        $manifest = Join-Path $package.InstallLocation 'AppxManifest.xml'
        if (Test-Path -LiteralPath $manifest) {
            try {
                $xml = [xml](Get-Content -LiteralPath $manifest -Raw)
                $id = [string]$xml.Package.Applications.Application.Id
                if ($id) { $appId = $id }
            } catch { }
        }
        $exe = Join-Path $package.InstallLocation 'Lively.exe'
        $result.Found = $true
        $result.Kind = 'store'
        $result.Exe = if (Test-Path -LiteralPath $exe) { [System.IO.Path]::GetFullPath($exe) } else { $null }
        $result.LaunchTarget = "shell:AppsFolder\$($package.PackageFamilyName)!$appId"
        $result.Version = [string]$package.Version
        $result.InstallFolder = $package.InstallLocation
    }

    return $result
}

function Get-TranslucentTbInstall {
    [CmdletBinding()]
    param()

    $result = [pscustomobject]@{
        Found        = $false
        Kind         = 'none'
        Exe          = $null
        LaunchTarget = $null
        SettingsPath = $null
        Version      = $null
    }

    $package = Get-AppxPackage -Name '28017CharlesMilette.TranslucentTB' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($package) {
        $appId = 'TranslucentTB'
        $manifest = Join-Path $package.InstallLocation 'AppxManifest.xml'
        if (Test-Path -LiteralPath $manifest) {
            try {
                $xml = [xml](Get-Content -LiteralPath $manifest -Raw)
                $id = [string]$xml.Package.Applications.Application.Id
                if ($id) { $appId = $id }
            } catch { }
        }
        $result.Found = $true
        $result.Kind = 'store'
        $result.LaunchTarget = "shell:AppsFolder\$($package.PackageFamilyName)!$appId"
        $result.SettingsPath = Join-Path $env:LOCALAPPDATA "Packages\$($package.PackageFamilyName)\RoamingState\settings.json"
        $result.Version = [string]$package.Version
        return $result
    }

    $candidates = @(
        (Join-Path $env:ProgramFiles 'TranslucentTB\TranslucentTB.exe'),
        (Join-Path $env:LOCALAPPDATA 'TranslucentTB\TranslucentTB.exe')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $result.Found = $true
            $result.Kind = 'standalone'
            $result.Exe = [System.IO.Path]::GetFullPath($candidate)
            $result.LaunchTarget = $result.Exe
            $result.Version = (Get-Item -LiteralPath $candidate).VersionInfo.FileVersion
            foreach ($settings in @(
                (Join-Path $env:LOCALAPPDATA 'TranslucentTB\settings.json'),
                (Join-Path $env:APPDATA 'TranslucentTB\settings.json')
            )) {
                if (Test-Path -LiteralPath $settings) { $result.SettingsPath = $settings; break }
            }
            return $result
        }
    }

    return $result
}

function Get-RainmeterInstall {
    [CmdletBinding()]
    param()

    $result = [pscustomobject]@{ Found = $false; Exe = $null; Version = $null }
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe')
    )
    if (${env:ProgramFiles(x86)}) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Rainmeter\Rainmeter.exe')
    }
    $candidates += (Join-Path $env:LOCALAPPDATA 'Rainmeter\Rainmeter.exe')

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $result.Found = $true
            $result.Exe = [System.IO.Path]::GetFullPath($candidate)
            try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
            return $result
        }
    }
    return $result
}
