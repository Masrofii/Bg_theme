# Teshii Studio shared storage, archive, Rainmeter-safety and dependency helpers.
# This file is intentionally UI-free so it can be dot-sourced by the app,
# the media builders, setup and Pester tests.

$script:TeshiiStorageLockTimeoutSeconds = 20
$script:TeshiiStorageTestFailure = $null

function Get-TeshiiFullPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    return [System.IO.Path]::GetFullPath($Path)
}

function Get-TeshiiPathLockName {
    param([Parameter(Mandatory = $true)][string]$Path)
    $full = (Get-TeshiiFullPath $Path).ToLowerInvariant()
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($full))
    } finally {
        $sha.Dispose()
    }
    $hex = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    # Local\ keeps the mutex inside the interactive session, which is where the
    # app, its child jobs and concurrent instances run.
    return "Local\Teshii.Store.$hex"
}

function Invoke-WithPathLock {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][scriptblock]$Action,
        [int]$TimeoutSeconds = 0
    )

    if ($TimeoutSeconds -le 0) { $TimeoutSeconds = $script:TeshiiStorageLockTimeoutSeconds }
    $envTimeout = 0
    if ([int]::TryParse([string]$env:TESHI_STORAGE_LOCK_TIMEOUT_SECONDS, [ref]$envTimeout) -and $envTimeout -gt 0) {
        $TimeoutSeconds = $envTimeout
    }

    $name = Get-TeshiiPathLockName $Path
    $mutex = New-Object System.Threading.Mutex($false, $name)
    $acquired = $false
    try {
        try {
            $acquired = $mutex.WaitOne([TimeSpan]::FromSeconds($TimeoutSeconds))
        } catch [System.Threading.AbandonedMutexException] {
            # A previous owner died while holding the mutex. The file
            # transaction is still protected by temp-file validation.
            $acquired = $true
        }
        if (-not $acquired) {
            throw "Timed out after $TimeoutSeconds s waiting to write $Path. Another Teshii process may still be saving it."
        }
        return (& $Action)
    } finally {
        if ($acquired) {
            try { $mutex.ReleaseMutex() } catch { }
        }
        $mutex.Dispose()
    }
}

function New-TeshiiTempPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    $full = Get-TeshiiFullPath $Path
    $dir = [System.IO.Path]::GetDirectoryName($full)
    $leaf = [System.IO.Path]::GetFileName($full)
    $name = ".$leaf.$PID." + [guid]::NewGuid().ToString('N').Substring(0, 12) + '.tmp'
    return [System.IO.Path]::Combine($dir, $name)
}

function Remove-TeshiiStaleTempFiles {
    param([Parameter(Mandatory = $true)][string]$Path)
    $full = Get-TeshiiFullPath $Path
    $dir = [System.IO.Path]::GetDirectoryName($full)
    $leaf = [System.IO.Path]::GetFileName($full)
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return }
    $cutoff = (Get-Date).AddDays(-2)
    try {
        Get-ChildItem -LiteralPath $dir -File -Filter ".$leaf.*.tmp" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoff } |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
    } catch { }
}

function Test-JsonText {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    try {
        $null = $Text | ConvertFrom-Json
        return $true
    } catch {
        return $false
    }
}

function Write-Utf8FileLocked {
    # Caller must hold the path mutex. Kept separate so JSON validation,
    # backup handling and publishing all happen in one transaction.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content,
        [switch]$NoBackup,
        [scriptblock]$Validate
    )

    $full = Get-TeshiiFullPath $Path
    $dir = [System.IO.Path]::GetDirectoryName($full)
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    Remove-TeshiiStaleTempFiles $full

    $tmp = New-TeshiiTempPath $full
    $bak = "$full.bak"
    $aside = $null
    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        if ($script:TeshiiStorageTestFailure -eq 'DiskFull') {
            # Simulate a disk that fails after a partial temporary write.
            $partial = $utf8.GetBytes($Content.Substring(0, [Math]::Min(32, $Content.Length)))
            [System.IO.File]::WriteAllBytes($tmp, $partial)
            throw 'simulated disk full while writing the temporary file'
        }
        $stream = New-Object System.IO.FileStream(
            $tmp,
            [System.IO.FileMode]::CreateNew,
            [System.IO.FileAccess]::Write,
            [System.IO.FileShare]::None,
            4096,
            [System.IO.FileOptions]::WriteThrough)
        try {
            $bytes = $utf8.GetBytes($Content)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally {
            $stream.Dispose()
        }

        if ($Validate) {
            & $Validate $Content
        }
        if ($script:TeshiiStorageTestFailure -eq 'AfterTempWrite' -or $script:TeshiiStorageTestFailure -eq 'BeforeReplace') {
            throw "simulated interrupted write before publishing $full"
        }

        if (Test-Path -LiteralPath $full) {
            if ($NoBackup) {
                $aside = New-TeshiiTempPath "$full.invalid"
                [System.IO.File]::Move($full, $aside)
                try {
                    [System.IO.File]::Move($tmp, $full)
                } catch {
                    if (Test-Path -LiteralPath $aside) { [System.IO.File]::Move($aside, $full) }
                    throw
                }
                Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
                $aside = $null
            } else {
                [System.IO.File]::Replace($tmp, $full, $bak, $true)
            }
        } else {
            [System.IO.File]::Move($tmp, $full)
        }
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
        if ($aside -and (Test-Path -LiteralPath $aside)) {
            Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
        }
    }
}

function Write-Utf8FileAtomic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content,
        [switch]$NoBackup,
        [scriptblock]$Validate
    )

    return Invoke-WithPathLock -Path $Path -Action {
        Write-Utf8FileLocked -Path $Path -Content $Content -NoBackup:$NoBackup -Validate $Validate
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
    if (-not (Test-JsonText $json)) {
        throw "Refusing to write invalid JSON to $Path"
    }

    return Invoke-WithPathLock -Path $Path -Action {
        $full = Get-TeshiiFullPath $Path
        $skipBackup = $false
        if (Test-Path -LiteralPath $full) {
            $existing = $null
            try {
                $existing = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
            } catch {
                $existing = $null
            }
            if (-not (Test-JsonText $existing)) {
                # Preserve the unreadable main file, but never let it overwrite
                # the last known-good .bak file.
                $skipBackup = $true
                try {
                    $copy = "$full.corrupt-" + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
                    Copy-Item -LiteralPath $full -Destination $copy -Force -ErrorAction Stop
                } catch { }
            }
        }
        Write-Utf8FileLocked -Path $Path -Content $json -NoBackup:$skipBackup -Validate {
            param($text)
            if (-not (Test-JsonText $text)) { throw 'serialized JSON failed validation' }
        }
    }
}

function Read-JsonFileWithRecovery {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    return Invoke-WithPathLock -Path $Path -Action {
        $full = Get-TeshiiFullPath $Path
        $result = [pscustomobject]@{
            Data        = $null
            Source      = 'none'
            MainError   = $null
            BackupError = $null
            CorruptCopy = $null
            Repaired    = $false
        }

        $mainText = $null
        if (Test-Path -LiteralPath $full) {
            try {
                $mainText = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
                if ([string]::IsNullOrWhiteSpace($mainText)) { throw 'file is empty' }
                $result.Data = $mainText | ConvertFrom-Json
                $result.Source = 'main'
                return $result
            } catch {
                $result.MainError = $_.Exception.Message
                try {
                    $copy = "$full.corrupt-" + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
                    Copy-Item -LiteralPath $full -Destination $copy -Force -ErrorAction Stop
                    $result.CorruptCopy = $copy
                } catch { }
            }
        }

        $bak = "$full.bak"
        if (Test-Path -LiteralPath $bak) {
            try {
                $backupText = [System.IO.File]::ReadAllText($bak, [System.Text.Encoding]::UTF8)
                if ([string]::IsNullOrWhiteSpace($backupText)) { throw 'backup is empty' }
                $result.Data = $backupText | ConvertFrom-Json
                $result.Source = 'backup'
                # Repair the main file inside the same transaction. The backup
                # is preserved because it is still the known-good copy.
                Write-Utf8FileLocked -Path $Path -Content $backupText -NoBackup -Validate {
                    param($text)
                    if (-not (Test-JsonText $text)) { throw 'backup JSON failed validation during repair' }
                }
                $result.Repaired = $true
                return $result
            } catch {
                $result.BackupError = $_.Exception.Message
            }
        }

        return $result
    }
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
            return [pscustomobject]@{ Ok = $false; Reason = 'invalid Windows character or alternate data stream' }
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

    if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) { throw "Archive not found: $Archive" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $destFull = (Get-TeshiiFullPath $Dest).TrimEnd('\')
    $parent = [System.IO.Path]::GetDirectoryName($destFull)
    if (-not $parent) { throw 'A safe extraction destination cannot be a filesystem root.' }
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    if (Test-Path -LiteralPath $destFull -PathType Leaf) {
        throw "Extraction destination is a file, not a folder: $Dest"
    }

    $stamp = [guid]::NewGuid().ToString('N').Substring(0, 10)
    $stage = Join-Path $parent ('.' + (Split-Path -Leaf $destFull) + ".staging-$stamp")
    $stageRoot = $stage.TrimEnd('\') + '\'

    $blockedExtensions = @(
        '.exe', '.dll', '.com', '.scr', '.sys', '.drv', '.ocx', '.cpl', '.xll',
        '.msi', '.msp', '.msix', '.msixbundle', '.appx', '.appxbundle',
        '.bat', '.cmd', '.ps1', '.psm1', '.psd1', '.ps1xml', '.cdxml', '.pssc',
        '.vbs', '.vbe', '.js', '.jse', '.wsf', '.wsh', '.hta', '.lnk', '.url',
        '.jar', '.py', '.pyw', '.lua', '.reg', '.application', '.deployment'
    )

    $createdStage = $false
    $movedPrevious = $null
    try {
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        $createdStage = $true

        $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
        try {
            if ($zip.Entries.Count -gt $MaxEntries) {
                throw "Archive has $($zip.Entries.Count) entries; the safe limit is $MaxEntries."
            }

            # Pass 1: validate the complete archive before writing anything.
            $plan = New-Object System.Collections.ArrayList
            $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
            $total = [long]0
            foreach ($entry in $zip.Entries) {
                $nameCheck = Test-ZipEntryName $entry.FullName
                if (-not $nameCheck.Ok) {
                    throw "Unsafe archive entry '$($entry.FullName)': $($nameCheck.Reason)."
                }
                $relative = ($entry.FullName -replace '/', '\').TrimStart('\')
                if ([string]::IsNullOrWhiteSpace($relative)) { continue }
                $target = [System.IO.Path]::GetFullPath((Join-Path $stageRoot $relative))
                if (-not $target.StartsWith($stageRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw "Unsafe archive entry '$($entry.FullName)': path escapes the staging folder."
                }

                $isDirectory = [string]::IsNullOrEmpty($entry.Name)
                if (-not $isDirectory) {
                    $ext = [System.IO.Path]::GetExtension($entry.Name).ToLowerInvariant()
                    if ($blockedExtensions -contains $ext) {
                        throw "Archive contains executable or script content ('$($entry.FullName)'). Widget packs with code are blocked until they can be verified."
                    }
                    $unixType = (($entry.ExternalAttributes -shr 16) -band 0xF000)
                    if ($unixType -eq 0xA000) {
                        throw "Archive contains a symbolic link ('$($entry.FullName)'), which is not allowed."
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
                }

                if (-not $seen.Add($target)) {
                    throw "Archive contains duplicate entry '$($entry.FullName)'."
                }
                [void]$plan.Add([pscustomobject]@{
                    Entry     = $entry
                    Target    = $target
                    Directory = $isDirectory
                })
            }

            # Pass 2: extract only into the isolated staging folder.
            $fileCount = 0
            $written = [long]0
            foreach ($item in $plan) {
                $entry = $item.Entry
                if ($item.Directory) {
                    New-Item -ItemType Directory -Force -Path $item.Target | Out-Null
                    continue
                }
                $parentDir = [System.IO.Path]::GetDirectoryName($item.Target)
                if ($parentDir) { New-Item -ItemType Directory -Force -Path $parentDir | Out-Null }

                $sourceStream = $entry.Open()
                $output = New-Object System.IO.FileStream(
                    $item.Target,
                    [System.IO.FileMode]::CreateNew,
                    [System.IO.FileAccess]::Write,
                    [System.IO.FileShare]::None,
                    81920,
                    [System.IO.FileOptions]::WriteThrough)
                try {
                    $buffer = New-Object byte[] 81920
                    while (($read = $sourceStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                        $written += $read
                        if (($written -gt $MaxTotalBytes) -and ($MaxTotalBytes -gt 0)) {
                            throw "Archive expands beyond the $([Math]::Round($MaxTotalBytes / 1MB)) MB limit."
                        }
                        $output.Write($buffer, 0, $read)
                    }
                    $output.Flush($true)
                } finally {
                    $output.Dispose()
                    $sourceStream.Dispose()
                }
                $fileCount++
            }

            # Pass 3: publish the fully validated staging folder.
            if (Test-Path -LiteralPath $destFull) {
                $movedPrevious = "$destFull.previous-$stamp"
                Move-Item -LiteralPath $destFull -Destination $movedPrevious -ErrorAction Stop
                try {
                    Move-Item -LiteralPath $stage -Destination $destFull -ErrorAction Stop
                    $createdStage = $false
                } catch {
                    Move-Item -LiteralPath $movedPrevious -Destination $destFull -ErrorAction Stop
                    $movedPrevious = $null
                    throw
                }
                Remove-Item -LiteralPath $movedPrevious -Recurse -Force -ErrorAction SilentlyContinue
                $movedPrevious = $null
            } else {
                Move-Item -LiteralPath $stage -Destination $destFull -ErrorAction Stop
                $createdStage = $false
            }

            return [pscustomobject]@{
                Dest  = $destFull
                Files = $fileCount
                Bytes = $written
            }
        } finally {
            $zip.Dispose()
        }
    } catch {
        throw
    } finally {
        if ($movedPrevious -and (Test-Path -LiteralPath $movedPrevious) -and -not (Test-Path -LiteralPath $destFull)) {
            try { Move-Item -LiteralPath $movedPrevious -Destination $destFull -ErrorAction Stop } catch { }
        }
        if ($createdStage -and (Test-Path -LiteralPath $stage)) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-TeshiiDirectoryHash {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $null }
    $root = (Get-TeshiiFullPath $Path).TrimEnd('\')
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction Stop | Sort-Object FullName)
        foreach ($file in $files) {
            $rel = $file.FullName.Substring($root.Length).TrimStart('\') -replace '\\', '/'
            $nameBytes = [System.Text.Encoding]::UTF8.GetBytes($rel.ToLowerInvariant())
            $sha.TransformBlock($nameBytes, 0, $nameBytes.Length, $null, 0) | Out-Null
            $stream = [System.IO.File]::OpenRead($file.FullName)
            try {
                $buffer = New-Object byte[] 81920
                while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                    $sha.TransformBlock($buffer, 0, $read, $null, 0) | Out-Null
                }
            } finally {
                $stream.Dispose()
            }
        }
        $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0) | Out-Null
        return (-join ($sha.Hash | ForEach-Object { $_.ToString('x2') }))
    } finally {
        $sha.Dispose()
    }
}

function Get-TeshiiIniLines {
    param([Parameter(Mandatory = $true)][string]$Path)
    $result = New-Object System.Collections.ArrayList
    $section = ''
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($Path, [System.Text.Encoding]::UTF8)) {
        $lineNo++
        $trim = $line.Trim()
        if ($trim -match '^\[(.+)\]$') {
            $section = $Matches[1].Trim()
            continue
        }
        if ($trim -eq '' -or $trim.StartsWith(';') -or $trim.StartsWith('//')) { continue }
        if ($trim -match '^([^=]+?)\s*=\s*(.*)$') {
            [void]$result.Add([pscustomobject]@{
                Section = $section
                Key     = $Matches[1].Trim()
                Value   = $Matches[2]
                Line    = $lineNo
                File    = $Path
            })
        }
    }
    return @($result)
}

function Expand-TeshiiRainmeterVariables {
    param([string]$Text, $Variables, [int]$Depth = 0)
    if ($Depth -gt 6 -or [string]::IsNullOrEmpty($Text) -or -not $Text.Contains('#')) { return $Text }
    $expanded = [regex]::Replace($Text, '#([^#]+)#', {
        param($m)
        $name = $m.Groups[1].Value
        if ($Variables.ContainsKey($name)) {
            $script:__teshiiVarChanged = $true
            return [string]$Variables[$name]
        }
        return $m.Value
    })
    if ($script:__teshiiVarChanged) {
        $script:__teshiiVarChanged = $false
        return Expand-TeshiiRainmeterVariables -Text $expanded -Variables $Variables -Depth ($Depth + 1)
    }
    return $expanded
}

function Test-RainmeterSkin {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    $findings = New-Object System.Collections.ArrayList
    $variables = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $files = @(Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in @('.ini', '.inc') })

    $parsed = @()
    foreach ($file in $files) {
        $lines = @(Get-TeshiiIniLines $file.FullName)
        $parsed += $lines
        foreach ($line in $lines) {
            if ($line.Section -ieq 'Variables') { $variables[$line.Key] = $line.Value }
        }
    }

    $safePlugins = @(
        'WebParser', 'PowerPlugin', 'AudioLevel', 'Win7AudioPlugin', 'WebNowPlaying',
        'UsageMonitor', 'PerfMon', 'AdvancedCPU', 'SysInfo', 'Process', 'FileView',
        'RecycleManager', 'Clipboard', 'InputText', 'HotKey', 'MediaPlayer'
    )
    $dangerousBang = '(?i)(!Execute\b|!Run\b|!CommandMeasure\b|!PluginBang\b|!SetOption\b)'
    $externalCommand = '(?i)(\["\s*[^\]]+\]|(?<![\w.-])(cmd(\.exe)?|powershell(\.exe)?|pwsh(\.exe)?|wscript(\.exe)?|cscript(\.exe)?|mshta(\.exe)?|rundll32(\.exe)?|regsvr32(\.exe)?|schtasks(\.exe)?|bitsadmin(\.exe)?|certutil(\.exe)?|curl(\.exe)?|wget(\.exe)?|notepad(\.exe)?)\b)'

    foreach ($line in $parsed) {
        $key = $line.Key
        $value = Expand-TeshiiRainmeterVariables -Text $line.Value -Variables $variables
        $rel = $line.File.Substring((Get-TeshiiFullPath $Path).TrimEnd('\').Length).TrimStart('\')
        $isAction = ($key -match '(?i)^(On[A-Za-z]*Action|If[A-Za-z]*Action|.*Action)$') -or ($key -ieq 'FinishAction')
        $isPlugin = ($key -ieq 'Plugin')
        $isScript = ($key -ieq 'ScriptFile') -or ($key -ieq 'Script') -or ($key -ieq 'LuaFile')
        $isCommand = ($key -ieq 'Command')

        if ($isPlugin) {
            $plugin = $value.Trim()
            if ($plugin -match '(?i)RunCommand|Script|Execute|Shell|WMI|PowerShell') {
                [void]$findings.Add([pscustomobject]@{ Severity = 'High'; Rule = 'plugin-execution'; File = $rel; Line = $line.Line; Snippet = $plugin })
            } elseif ($safePlugins -notcontains $plugin) {
                [void]$findings.Add([pscustomobject]@{ Severity = 'Medium'; Rule = 'unknown-plugin'; File = $rel; Line = $line.Line; Snippet = $plugin })
            }
        }
        if ($isScript) {
            [void]$findings.Add([pscustomobject]@{ Severity = 'High'; Rule = 'script-file'; File = $rel; Line = $line.Line; Snippet = $value })
        }
        if ($isCommand) {
            if ($value -match $dangerousBang -or $value -match $externalCommand) {
                [void]$findings.Add([pscustomobject]@{ Severity = 'High'; Rule = 'command-execution'; File = $rel; Line = $line.Line; Snippet = $value })
            }
        }
        if ($isAction) {
            if ($value -match $dangerousBang) {
                [void]$findings.Add([pscustomobject]@{ Severity = 'High'; Rule = 'bang-execution'; File = $rel; Line = $line.Line; Snippet = $value })
            } elseif ($value -match $externalCommand) {
                [void]$findings.Add([pscustomobject]@{ Severity = 'High'; Rule = 'external-command'; File = $rel; Line = $line.Line; Snippet = $value })
            } elseif ($value -match '(?i)!WriteKeyValue\b') {
                [void]$findings.Add([pscustomobject]@{ Severity = 'Medium'; Rule = 'config-write'; File = $rel; Line = $line.Line; Snippet = $value })
            } elseif ($value -match '#[^#]+#') {
                [void]$findings.Add([pscustomobject]@{ Severity = 'Medium'; Rule = 'unresolved-variable'; File = $rel; Line = $line.Line; Snippet = $value })
            }
        }
    }

    $highest = 'Low'
    if (@($findings | Where-Object { $_.Severity -eq 'High' }).Count -gt 0) { $highest = 'High' }
    elseif (@($findings | Where-Object { $_.Severity -eq 'Medium' }).Count -gt 0) { $highest = 'Medium' }

    return [pscustomobject]@{
        Path          = Get-TeshiiFullPath $Path
        Safe          = ($highest -eq 'Low')
        Highest       = $highest
        RequiresTrust = ($highest -eq 'High' -or $highest -eq 'Medium')
        Files         = @($files).Count
        Findings      = @($findings)
    }
}

function Find-TeshiiSkinIni {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $null }
    return Get-ChildItem -LiteralPath $Path -Recurse -File -Filter '*.ini' -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\@Resources(\\|$)' } |
        Sort-Object FullName |
        Select-Object -First 1
}

function Get-TeshiiSafeFolderName {
    param([string]$Name)

    $value = if ($Name) { $Name.Trim() } else { 'Imported Pack' }
    foreach ($char in [System.IO.Path]::GetInvalidFileNameChars()) {
        $value = $value.Replace([string]$char, '-')
    }
    $value = $value.Trim().TrimEnd('.', ' ')
    if (-not $value) { $value = 'Imported Pack' }
    if ($value -match '^(?i)(CON|PRN|AUX|NUL|CLOCK\$|CONIN\$|CONOUT\$|COM[1-9]|LPT[1-9])$') {
        $value = "Pack-$value"
    }
    return $value
}

function Get-TeshiiWidgetImportCandidates {
    param([Parameter(Mandatory = $true)][string]$ExtractRoot)

    $base = $ExtractRoot
    $skins = Join-Path $ExtractRoot 'Skins'
    if (Test-Path -LiteralPath $skins -PathType Container) { $base = $skins }

    $baseIni = @(Get-ChildItem -LiteralPath $base -File -Filter '*.ini' -ErrorAction SilentlyContinue)
    if ($baseIni.Count -gt 0) { return @($base) }

    $children = @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
        Where-Object { Find-TeshiiSkinIni $_.FullName } |
        Sort-Object Name)
    if ($children.Count -gt 0) { return @($children | ForEach-Object { $_.FullName }) }

    if (Find-TeshiiSkinIni $base) { return @($base) }
    return @()
}

function New-TeshiiWidgetPackRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Folder,
        [Parameter(Mandatory = $true)][string]$Ini,
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$InstallFolder = '',
        [switch]$Builtin,
        [switch]$Trusted,
        [string]$Source = 'imported'
    )

    $scan = $null
    if (-not $Builtin) { $scan = Test-RainmeterSkin -Path $Path }
    $isTrusted = [bool]($Builtin -or $Trusted -or ($scan -and $scan.Safe))
    $hash = $null
    if ($isTrusted -and -not $Builtin) { $hash = Get-TeshiiDirectoryHash -Path $Path }

    $risk = if ($Builtin) { 'Trusted' } elseif ($scan) { $scan.Highest } else { 'Unknown' }
    $findings = if ($scan) { @($scan.Findings) } else { @() }

    return [pscustomobject]@{
        name         = $Name
        folder       = $Folder
        ini          = $Ini
        installFolder = $InstallFolder
        builtin      = [bool]$Builtin
        trusted    = [bool]$isTrusted
        trustHash  = $hash
        risk       = $risk
        findings   = @($findings)
        source     = $Source
        importedAt = (Get-Date).ToString('s')
        reviewedAt = if ($isTrusted) { (Get-Date).ToString('s') } else { $null }
    }
}

function Import-TeshiiWidgetArchive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Archive,
        [Parameter(Mandatory = $true)][string]$SkinsRoot,
        [string]$Label = ''
    )

    if (-not (Test-Path -LiteralPath $Archive -PathType Leaf)) { throw "Widget archive not found: $Archive" }
    if (-not (Test-Path -LiteralPath $SkinsRoot)) {
        New-Item -ItemType Directory -Force -Path $SkinsRoot | Out-Null
    }
    $stamp = [guid]::NewGuid().ToString('N').Substring(0, 10)
    $staging = Join-Path $SkinsRoot ".teshii-import-$stamp"
    $extract = Join-Path $staging 'extract'
    $moved = New-Object System.Collections.ArrayList
    try {
        [void](Expand-ZipSafe -Archive $Archive -Dest $extract)
        $candidates = @(Get-TeshiiWidgetImportCandidates -ExtractRoot $extract)
        if ($candidates.Count -eq 0) {
            throw 'The archive did not contain any Rainmeter .ini files.'
        }
        $records = @()
        foreach ($candidate in $candidates) {
            $ini = Find-TeshiiSkinIni $candidate
            if (-not $ini) { continue }
            $baseName = if ($Label -and $candidates.Count -eq 1) { $Label } else { Split-Path -Leaf $candidate }
            $baseName = Get-TeshiiSafeFolderName $baseName
            $dest = Join-Path $SkinsRoot $baseName
            $suffix = 2
            while (Test-Path -LiteralPath $dest) {
                $dest = Join-Path $SkinsRoot "$baseName-$suffix"
                $suffix++
            }
            [void](New-Item -ItemType Directory -Path $dest)
            [void]$moved.Add($dest)

            $sourceRoot = (Get-TeshiiFullPath $candidate).TrimEnd('\')
            $extractRoot = (Get-TeshiiFullPath $extract).TrimEnd('\')
            if ($sourceRoot -eq $extractRoot -or $sourceRoot -eq (Get-TeshiiFullPath $staging).TrimEnd('\')) {
                # The archive itself is one skin folder. Move its children so
                # the published folder does not contain the "extract" wrapper.
                Get-ChildItem -LiteralPath $candidate -Force | ForEach-Object {
                    Move-Item -LiteralPath $_.FullName -Destination $dest -Force -ErrorAction Stop
                }
            } else {
                Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction Stop
                Move-Item -LiteralPath $candidate -Destination $dest -ErrorAction Stop
            }

            $publishedIni = Find-TeshiiSkinIni $dest
            if (-not $publishedIni) { throw "Widget pack '$baseName' lost its .ini file during import." }
            $folderRel = $publishedIni.DirectoryName.Substring((Get-TeshiiFullPath $SkinsRoot).TrimEnd('\').Length).TrimStart('\')
            $records += New-TeshiiWidgetPackRecord -Name $baseName -Folder $folderRel -Ini $publishedIni.Name -Path $dest -InstallFolder (Split-Path -Leaf $dest) -Source 'archive'
        }
        return @($records)
    } catch {
        foreach ($dest in $moved) {
            if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction SilentlyContinue }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $staging) {
            Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Import-TeshiiWidgetFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$SkinsRoot
    )

    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Widget folder not found: $Source" }
    if (-not (Test-Path -LiteralPath $SkinsRoot)) {
        New-Item -ItemType Directory -Force -Path $SkinsRoot | Out-Null
    }
    $sourceFull = (Get-TeshiiFullPath $Source).TrimEnd('\')
    $skinsFull = (Get-TeshiiFullPath $SkinsRoot).TrimEnd('\')
    if ($sourceFull.StartsWith($skinsFull + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
        $ini = Find-TeshiiSkinIni $sourceFull
        if (-not $ini) { throw 'No .ini files were found in that folder.' }
        $folderRel = $ini.DirectoryName.Substring($skinsFull.Length).TrimStart('\')
        # The folder already belonged to the user. Do not claim ownership: a
        # failed registry write must not delete it.
        return @(New-TeshiiWidgetPackRecord -Name (Split-Path -Leaf $sourceFull) -Folder $folderRel -Ini $ini.Name -Path $sourceFull -Source 'folder')
    }

    $stamp = [guid]::NewGuid().ToString('N').Substring(0, 10)
    $staging = Join-Path $SkinsRoot ".teshii-import-$stamp"
    $draft = Join-Path $staging 'draft'
    try {
        New-Item -ItemType Directory -Force -Path $draft | Out-Null
        Copy-Item -Path (Join-Path $sourceFull '*') -Destination $draft -Recurse -Force
        $ini = Find-TeshiiSkinIni $draft
        if (-not $ini) { throw 'No .ini files were found in that folder.' }

        $baseName = Get-TeshiiSafeFolderName (Split-Path -Leaf $sourceFull)
        $dest = Join-Path $SkinsRoot $baseName
        $suffix = 2
        while (Test-Path -LiteralPath $dest) {
            $dest = Join-Path $SkinsRoot "$baseName-$suffix"
            $suffix++
        }
        Move-Item -LiteralPath $draft -Destination $dest -ErrorAction Stop

        $publishedIni = Find-TeshiiSkinIni $dest
        $folderRel = $publishedIni.DirectoryName.Substring($skinsFull.Length).TrimStart('\')
        return @(New-TeshiiWidgetPackRecord -Name $baseName -Folder $folderRel -Ini $publishedIni.Name -Path $dest -InstallFolder (Split-Path -Leaf $dest) -Source 'folder')
    } finally {
        if (Test-Path -LiteralPath $staging) {
            Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-TeshiiWidgetPackTrust {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Pack,
        [Parameter(Mandatory = $true)][string]$SkinsRoot
    )

    $folder = [string]$Pack.folder
    $path = if ($folder) { Join-Path $SkinsRoot $folder } else { $null }
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Container)) {
        return [pscustomobject]@{ Allowed = $false; Status = 'missing'; Message = 'The pack folder is missing.'; Findings = @() }
    }

    if ($Pack.builtin) {
        return [pscustomobject]@{ Allowed = $true; Status = 'builtin'; Message = 'Bundled with Teshii Studio.'; Findings = @() }
    }

    $scan = Test-RainmeterSkin -Path $path
    if ($scan.Safe) {
        return [pscustomobject]@{ Allowed = $true; Status = 'safe'; Message = 'No command execution detected.'; Findings = @() }
    }

    if ($Pack.trusted -and $Pack.trustHash) {
        $hash = Get-TeshiiDirectoryHash -Path $path
        if ($hash -and $hash -eq [string]$Pack.trustHash) {
            return [pscustomobject]@{ Allowed = $true; Status = 'trusted'; Message = 'Trusted by the user; files match the reviewed version.'; Findings = @($scan.Findings) }
        }
        return [pscustomobject]@{
            Allowed  = $false
            Status   = 'changed'
            Message  = 'This trusted pack changed on disk. Review and trust it again before loading.'
            Findings = @($scan.Findings)
        }
    }

    return [pscustomobject]@{
        Allowed  = $false
        Status   = 'untrusted'
        Message  = 'This pack contains commands, scripts or plugins. Review it and press TRUST PACK before loading.'
        Findings = @($scan.Findings)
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
    param(
        [string]$SettingsPath = '',
        [string]$LibraryOverride = ''
    )

    $result = [pscustomobject]@{
        Found         = $false
        Kind          = 'none'
        Exe           = $null
        LaunchTarget  = $null
        Version       = $null
        InstallFolder = $null
        PackageFamily = $null
        SettingsPath  = $null
        LibraryPath   = $null
        LayoutPath    = $null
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
            $result.Exe = Get-TeshiiFullPath $candidate
            $result.LaunchTarget = $result.Exe
            $result.InstallFolder = Split-Path -Parent $result.Exe
            try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
            break
        }
    }

    if (-not $result.Found) {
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
                    $result.Exe = Get-TeshiiFullPath $exe
                    $result.LaunchTarget = $result.Exe
                    $result.InstallFolder = Split-Path -Parent $result.Exe
                    try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
                    break
                }
            }
            if ($result.Found) { break }
        }
    }

    $package = $null
    if (-not $result.Found) {
        $package = Get-AppxPackage -Name '*Lively*' -ErrorAction SilentlyContinue | Select-Object -First 1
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
            $result.Exe = if (Test-Path -LiteralPath $exe) { Get-TeshiiFullPath $exe } else { $null }
            $result.LaunchTarget = "shell:AppsFolder\$($package.PackageFamilyName)!$appId"
            $result.Version = [string]$package.Version
            $result.InstallFolder = $package.InstallLocation
            $result.PackageFamily = $package.PackageFamilyName
        }
    }

    if ($SettingsPath) {
        if (Test-Path -LiteralPath $SettingsPath -PathType Leaf) { $result.SettingsPath = Get-TeshiiFullPath $SettingsPath }
    } else {
        $settingsCandidates = @()
        if ($result.Kind -eq 'store' -and $result.PackageFamily) {
            $packageRoot = Join-Path $env:LOCALAPPDATA "Packages\$($result.PackageFamily)"
            $settingsCandidates += @(
                (Join-Path $packageRoot 'LocalCache\Local\Lively Wallpaper\Settings.json'),
                (Join-Path $packageRoot 'LocalState\Lively Wallpaper\Settings.json'),
                (Join-Path $packageRoot 'LocalState\Settings.json'),
                (Join-Path $packageRoot 'LocalCache\Local\Settings.json')
            )
        }
        $settingsCandidates += @(
            (Join-Path $env:LOCALAPPDATA 'Lively Wallpaper\Settings.json'),
            (Join-Path $env:APPDATA 'Lively Wallpaper\Settings.json')
        )
        foreach ($candidate in $settingsCandidates) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $result.SettingsPath = Get-TeshiiFullPath $candidate
                break
            }
        }
    }

    $wallpaperDir = ''
    if ($result.SettingsPath) {
        try {
            $settings = [System.IO.File]::ReadAllText($result.SettingsPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $wallpaperDir = [string]$settings.WallpaperDir
        } catch { }
    }

    if ($LibraryOverride) {
        $result.LibraryPath = Get-TeshiiFullPath $LibraryOverride
    } elseif ($wallpaperDir) {
        if ([System.IO.Path]::IsPathRooted($wallpaperDir)) {
            $base = $wallpaperDir
        } elseif ($result.SettingsPath) {
            $base = Join-Path ([System.IO.Path]::GetDirectoryName($result.SettingsPath)) $wallpaperDir
        } else {
            $base = $wallpaperDir
        }
        if ((Split-Path -Leaf $base.TrimEnd('\')) -ieq 'wallpapers') {
            $result.LibraryPath = Get-TeshiiFullPath $base
        } else {
            $result.LibraryPath = Get-TeshiiFullPath (Join-Path $base 'wallpapers')
        }
    } elseif ($result.SettingsPath -and $result.Kind -eq 'standalone') {
        $result.LibraryPath = Join-Path (Split-Path -Parent $result.SettingsPath) 'Library\wallpapers'
    } else {
        $result.LibraryPath = Join-Path $env:LOCALAPPDATA 'Lively Wallpaper\Library\wallpapers'
    }

    if ($result.SettingsPath) {
        $layout = Join-Path (Split-Path -Parent $result.SettingsPath) 'WallpaperLayout.json'
        if (Test-Path -LiteralPath $layout) { $result.LayoutPath = Get-TeshiiFullPath $layout }
    }
    if (-not $result.LayoutPath) {
        $layoutCandidates = @()
        if ($result.PackageFamily) {
            $packageRoot = Join-Path $env:LOCALAPPDATA "Packages\$($result.PackageFamily)"
            $layoutCandidates += @(
                (Join-Path $packageRoot 'LocalCache\Local\Lively Wallpaper\WallpaperLayout.json'),
                (Join-Path $packageRoot 'LocalState\Lively Wallpaper\WallpaperLayout.json'),
                (Join-Path $packageRoot 'LocalState\WallpaperLayout.json')
            )
        }
        $layoutCandidates += (Join-Path $env:LOCALAPPDATA 'Lively Wallpaper\WallpaperLayout.json')
        foreach ($candidate in $layoutCandidates) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $result.LayoutPath = Get-TeshiiFullPath $candidate
                break
            }
        }
    }
    if (-not $result.LayoutPath -and $result.SettingsPath) {
        $result.LayoutPath = Join-Path (Split-Path -Parent $result.SettingsPath) 'WallpaperLayout.json'
    }

    return $result
}

function Get-LivelyLibraryPath {
    [CmdletBinding()]
    param(
        [string]$SettingsPath = '',
        [string]$Override = ''
    )
    return (Get-LivelyInstall -SettingsPath $SettingsPath -LibraryOverride $Override).LibraryPath
}

function Get-LivelyActiveWallpapers {
    [CmdletBinding()]
    param(
        [string]$LayoutPath = '',
        [string]$SettingsPath = ''
    )

    if (-not $LayoutPath) {
        $LayoutPath = (Get-LivelyInstall -SettingsPath $SettingsPath).LayoutPath
    }
    if (-not $LayoutPath -or -not (Test-Path -LiteralPath $LayoutPath -PathType Leaf)) {
        return [pscustomobject]@{ Available = $false; LayoutPath = $LayoutPath; Items = @(); Error = 'Lively wallpaper layout file was not found.' }
    }
    try {
        $raw = [System.IO.File]::ReadAllText($LayoutPath, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { throw 'layout file is empty' }
        $data = $raw | ConvertFrom-Json
        $items = @()
        foreach ($entry in @($data)) {
            if (-not $entry) { continue }
            $infoPath = [string]$entry.LivelyInfoPath
            $folder = ''
            if ($infoPath) {
                if (Test-Path -LiteralPath $infoPath -PathType Container) {
                    # Lively 2.2 layouts store the wallpaper project folder here.
                    $folder = $infoPath
                } else {
                    $folder = Split-Path -Parent $infoPath
                }
            }
            $display = $entry.LivelyScreen
            $items += [pscustomobject]@{
                LivelyInfoPath = $infoPath
                Folder         = $folder
                MonitorIndex   = if ($display -and $display.Index) { [int]$display.Index } else { $null }
                MonitorName    = if ($display) { [string]$display.DeviceName } else { '' }
                Exists         = ($folder -and (Test-Path -LiteralPath $folder -PathType Container))
            }
        }
        return [pscustomobject]@{ Available = $true; LayoutPath = $LayoutPath; Items = @($items); Error = $null }
    } catch {
        return [pscustomobject]@{ Available = $false; LayoutPath = $LayoutPath; Items = @(); Error = $_.Exception.Message }
    }
}

function Wait-LivelyWallpaperApplied {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$LibraryPath,
        [string]$LayoutPath = '',
        [int]$TimeoutSeconds = 20
    )

    $desired = (Get-TeshiiFullPath (Join-Path $LibraryPath 'LivelyInfo.json')).ToLowerInvariant()
    $desiredFolder = (Get-TeshiiFullPath $LibraryPath).TrimEnd('\').ToLowerInvariant()
    $started = Get-Date
    $last = $null
    while (((Get-Date) - $started).TotalSeconds -lt $TimeoutSeconds) {
        $last = Get-LivelyActiveWallpapers -LayoutPath $LayoutPath
        if ($last.Available) {
            foreach ($item in $last.Items) {
                if (([string]$item.LivelyInfoPath).ToLowerInvariant() -eq $desired) {
                    return [pscustomobject]@{ Applied = $true; Entry = $item; State = $last; Elapsed = ((Get-Date) - $started).TotalSeconds; Error = $null }
                }
                if ($item.Folder -and $item.Folder.TrimEnd('\').ToLowerInvariant() -eq $desiredFolder) {
                    return [pscustomobject]@{ Applied = $true; Entry = $item; State = $last; Elapsed = ((Get-Date) - $started).TotalSeconds; Error = $null }
                }
            }
        }
        Start-Sleep -Milliseconds 300
    }
    $errorText = if ($last -and $last.Error) { $last.Error } else { 'Lively did not report this wallpaper in WallpaperLayout.json.' }
    return [pscustomobject]@{ Applied = $false; Entry = $null; State = $last; Elapsed = ((Get-Date) - $started).TotalSeconds; Error = $errorText }
}

function Invoke-LivelyCli {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [string[]]$Arguments = @(),
        [int]$TimeoutSeconds = 30
    )

    # Lively prints its version banner to stderr. Windows PowerShell turns that
    # into a NativeCommandError, which aborts the caller when the backend runs
    # with $ErrorActionPreference='Stop'. Use a detached process and read both
    # streams as data so a successful setwp is not reported as a failure.
    if (-not $Exe -or -not (Test-Path -LiteralPath $Exe -PathType Leaf)) {
        return [pscustomobject]@{ ExitCode = -1; StdOut = ''; StdErr = 'Lively executable was not found.'; TimedOut = $false }
    }
    $quoted = @()
    foreach ($argument in $Arguments) {
        $text = [string]$argument
        if ($text -match '[\s"]') {
            $text = '"' + ($text -replace '(\\*)"', '$1$1\"') + '"'
        }
        $quoted += $text
    }
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $Exe
    $info.Arguments = ($quoted -join ' ')
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $info
    [void]$process.Start()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        try { $process.Kill() } catch { }
        return [pscustomobject]@{ ExitCode = -999; StdOut = ''; StdErr = 'The Lively command timed out.'; TimedOut = $true }
    }
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    return [pscustomobject]@{
        ExitCode = $process.ExitCode
        StdOut   = $stdout.Trim()
        StdErr   = $stderr.Trim()
        TimedOut = $false
    }
}

function Invoke-LivelySetWallpaper {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$LibraryPath,
        [string]$LayoutPath = '',
        [ValidateSet('auto', 'store', 'standalone')][string]$LaunchKind = 'auto',
        [int]$TimeoutSeconds = 25,
        [switch]$NoRollback
    )

    $livelyResult = Get-LivelyInstall
    if (-not $livelyResult.Found) {
        return [pscustomobject]@{ Success = $false; Verified = $false; Error = 'Lively Wallpaper is not installed.'; Previous = @(); RolledBack = $false; State = $null }
    }
    $exe = $livelyResult.Exe
    if (-not $exe -and $livelyResult.Kind -eq 'store') {
        $package = Get-AppxPackage -Name '*Lively*' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($package) { $exe = Join-Path $package.InstallLocation 'Lively.exe' }
    }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        return [pscustomobject]@{ Success = $false; Verified = $false; Error = 'Lively executable was not found; the wallpaper cannot be verified.'; Previous = @(); RolledBack = $false; State = $null }
    }

    $startedLively = $false
    if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
        if ($LaunchKind -eq 'store' -or ($LaunchKind -eq 'auto' -and $livelyResult.Kind -eq 'store')) {
            Start-Process $livelyResult.LaunchTarget
        } else {
            Start-Process -FilePath $exe
        }
        for ($i = 0; $i -lt 40; $i++) {
            Start-Sleep -Milliseconds 250
            if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -gt 0) { break }
        }
        if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -eq 0) {
            return [pscustomobject]@{ Success = $false; Verified = $false; Error = 'Lively did not start.'; Previous = @(); RolledBack = $false; State = $null }
        }
        $startedLively = $true
    }

    $before = Get-LivelyActiveWallpapers -LayoutPath $LayoutPath
    if (-not $LayoutPath -and $before.LayoutPath) { $LayoutPath = $before.LayoutPath }

    # The process exists before Lively's WorkerW and CLI IPC are ready. setwp
    # during that window exits 0 but does nothing, so give a cold start time to
    # settle and retry with short verification windows instead of one long one.
    Start-Sleep -Seconds $(if ($startedLively) { 6 } else { 1 })

    $lastCli = $null
    $verify = $null
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        $lastCli = Invoke-LivelyCli -Exe $exe -Arguments @('setwp', '--file', $LibraryPath) -TimeoutSeconds 30
        $verify = Wait-LivelyWallpaperApplied -LibraryPath $LibraryPath -LayoutPath $LayoutPath -TimeoutSeconds 10
        if ($verify.Applied) { break }
        Start-Sleep -Milliseconds 800
    }
    if ($verify.Applied) {
        return [pscustomobject]@{ Success = $true; Verified = $true; Error = $null; Previous = @($before.Items); RolledBack = $false; State = $verify.State; CliExitCode = $lastCli.ExitCode }
    }

    $rolledBack = $false
    $rollbackError = $null
    if (-not $NoRollback) {
        $prior = @($before.Items | Where-Object { $_.Exists -and $_.Folder })
        if ($prior.Count -gt 0) {
            $allOk = $true
            foreach ($item in $prior) {
                $setArgs = @('setwp', '--file', $item.Folder)
                if ($null -ne $item.MonitorIndex) { $setArgs += @('--monitor', [string]$item.MonitorIndex) }
                $rollbackCli = Invoke-LivelyCli -Exe $exe -Arguments $setArgs -TimeoutSeconds 30
                if ($rollbackCli.ExitCode -ne 0) { $allOk = $false }
            }
            $rolledBack = $allOk
            if (-not $allOk) { $rollbackError = 'Some previous Lively wallpapers could not be restored.' }
        } else {
            $closeCli = Invoke-LivelyCli -Exe $exe -Arguments @('closewp', '--monitor', '-1') -TimeoutSeconds 30
            $rolledBack = ($closeCli.ExitCode -eq 0)
            if (-not $rolledBack) { $rollbackError = 'No previous wallpaper was recorded, and Lively could not close the failed one.' }
        }
    }

    $detail = if ($lastCli.TimedOut) { 'setwp timed out' } elseif ($lastCli.ExitCode -ne 0) { "setwp exit $($lastCli.ExitCode)" } else { 'setwp exit 0' }
    if ($lastCli.StdErr) {
        $lines = @($lastCli.StdErr -split "`r?`n" | Where-Object { $_ -and $_ -notmatch '^Lively \d' -and $_ -notmatch '^Copyright' })
        if ($lines.Count) { $detail = "$detail; $($lines[0])" }
    }
    $message = "$detail. $($verify.Error)"
    if ($rollbackError) { $message = "$message $rollbackError" }
    return [pscustomobject]@{
        Success   = $false
        Verified  = $false
        Error     = "Lively accepted the command but playback was not verified. $message"
        Previous  = @($before.Items)
        RolledBack = $rolledBack
        State     = $verify.State
    }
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
            $result.Exe = Get-TeshiiFullPath $candidate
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
            $result.Exe = Get-TeshiiFullPath $candidate
            try { $result.Version = (Get-Item -LiteralPath $result.Exe).VersionInfo.FileVersion } catch { }
            return $result
        }
    }
    return $result
}
