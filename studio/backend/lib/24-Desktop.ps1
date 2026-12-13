# Taskbar (TranslucentTB) and Start menu actions.

function Get-TranslucentTbProcessList {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='TranslucentTB.exe'" -ErrorAction SilentlyContinue)
    } catch { return @() }
}

function Restart-TranslucentTb {
    $ttb = Get-TranslucentTbInstall
    if (-not $ttb.Found) { return $false }
    foreach ($process in @(Get-TranslucentTbProcessList)) {
        Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 700
    $target = [string]$ttb.LaunchTarget
    if (-not $target) { $target = [string]$ttb.Exe }
    if (-not $target) { return $false }
    try {
        if ($target -like 'shell:*') {
            Start-Process -FilePath 'explorer.exe' -ArgumentList $target
        } else {
            Start-Process $target
        }
    } catch { return $false }
    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Milliseconds 250
        if (@(Get-TranslucentTbProcessList).Count -gt 0) { return $true }
    }
    return $false
}

$script:TaskbarDir = Join-Path $script:Root 'taskbar'
$script:TaskbarJournalFile = Join-Path $script:TaskbarDir 'journal.json'
$script:TaskbarOriginalSettings = Join-Path $script:TaskbarDir 'original-settings.json'

function Get-TaskbarJournal {
    return (Read-JsonData $script:TaskbarJournalFile)
}

function Initialize-TaskbarJournal([string]$SettingsPath) {
    $journal = Get-TaskbarJournal
    if ($journal -and (Test-Path -LiteralPath $script:TaskbarOriginalSettings)) {
        return $journal
    }
    New-Item -ItemType Directory -Force -Path $script:TaskbarDir | Out-Null
    if ($SettingsPath -and (Test-Path -LiteralPath $SettingsPath)) {
        Copy-Item -LiteralPath $SettingsPath -Destination $script:TaskbarOriginalSettings -Force
    }
    $alignment = Get-TaskbarAlignmentInfo
    $contexts = Get-TtbAppearances $SettingsPath
    $desktop = $contexts['desktop']
    $journal = [ordered]@{
        createdAt = (Get-Date).ToString('o')
        originalSettings = $script:TaskbarOriginalSettings
        originalSettingsPath = $SettingsPath
        originalSettingsHash = $(if (Test-Path -LiteralPath $script:TaskbarOriginalSettings) { (Get-FileHash -LiteralPath $script:TaskbarOriginalSettings -Algorithm SHA256).Hash } else { $null })
        originalAlignment = $alignment.raw
        originalAlignmentName = $alignment.alignment
        originalAccent = [string]$desktop.accent
        originalColor = [string]$desktop.rawColor
        schema = 1
    }
    Write-JsonData $script:TaskbarJournalFile $journal 6
    return $journal
}

function Set-TtbJsonField([string]$Body, [string]$Name, $Value) {
    if ($Value -is [bool]) {
        $literal = $(if ($Value) { 'true' } else { 'false' })
    } elseif ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        $literal = [string]$Value
    } else {
        $literal = '"' + ([string]$Value).Replace('\', '\\').Replace('"', '\"') + '"'
    }
    $pattern = '("' + [regex]::Escape($Name) + '"\s*:\s*)(?:"[^"]*"|true|false|-?\d+(?:\.\d+)?)'
    $regex = New-Object System.Text.RegularExpressions.Regex $pattern
    if ($regex.IsMatch($Body)) {
        return $regex.Replace($Body, ('${1}' + $literal), 1)
    }
    $newline = [Environment]::NewLine
    return $newline + '    "' + $Name + '": ' + $literal + ',' + $Body
}

function Set-TtbAppearance([string]$Text, [string]$Key, $Values) {
    $match = Get-TtbBlockMatch $Text $Key
    if (-not $match) {
        Add-Warning "TranslucentTB settings have no $Key block; that context was not changed."
        return $Text
    }
    $body = $match.Body
    if ($Values.Contains('accent')) { $body = Set-TtbJsonField $body 'accent' ([string]$Values['accent']) }
    if ($Values.Contains('color')) { $body = Set-TtbJsonField $body 'color' ([string]$Values['color']) }
    if ($Values.Contains('enabled')) { $body = Set-TtbJsonField $body 'enabled' ([bool]$Values['enabled']) }
    if ($Values.Contains('showPeek')) { $body = Set-TtbJsonField $body 'show_peek' ([bool]$Values['showPeek']) }
    if ($Values.Contains('showLine')) { $body = Set-TtbJsonField $body 'show_line' ([bool]$Values['showLine']) }
    if ($Values.Contains('blurRadius')) { $body = Set-TtbJsonField $body 'blur_radius' ([double]$Values['blurRadius']) }
    return $Text.Substring(0, $match.BodyStart) + $body + $Text.Substring($match.BodyStart + $match.BodyLength)
}

function Get-TaskbarPixelSample {
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $height = [Math]::Max(10, [Math]::Min(30, [int]($bounds.Height * 0.025)))
        $width = 140
        $x = $bounds.X + [int](($bounds.Width - $width) / 2)
        $y = $bounds.Bottom - $height
        $bmp = New-Object System.Drawing.Bitmap $width, $height
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($bmp)
            try {
                $graphics.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $width, $height))
            } finally { $graphics.Dispose() }
            $r = 0.0; $g = 0.0; $b = 0.0; $n = 0
            for ($py = 0; $py -lt $height; $py += 4) {
                for ($px = 0; $px -lt $width; $px += 4) {
                    $pixel = $bmp.GetPixel($px, $py)
                    $r += $pixel.R; $g += $pixel.G; $b += $pixel.B; $n++
                }
            }
            if ($n -eq 0) { return [ordered]@{ available = $false; detail = 'No pixels were sampled.' } }
            $r = [int][Math]::Round($r / $n)
            $g = [int][Math]::Round($g / $n)
            $b = [int][Math]::Round($b / $n)
            return [ordered]@{
                available = $true
                color = ('#{0:X2}{1:X2}{2:X2}' -f $r, $g, $b)
                luminance = [int][Math]::Round(0.299 * $r + 0.587 * $g + 0.114 * $b)
                region = ('{0},{1} {2}x{3}' -f $x, $y, $width, $height)
            }
        } finally { $bmp.Dispose() }
    } catch {
        return [ordered]@{ available = $false; detail = $_.Exception.Message }
    }
}

function Invoke-TaskbarSet($Payload) {
    $style = [string](Get-Field $Payload 'style' 'blur')
    if ($style -eq 'default') { $style = 'normal' }
    if (-not ($script:TtbAccents -contains $style)) { throw "Unknown taskbar style '$style'." }
    $ttb = Get-TranslucentTbInstall
    if (-not $ttb.Found) {
        throw 'TranslucentTB is not installed. Install it from Setup to control the taskbar surface.'
    }
    $settingsPath = [string]$ttb.SettingsPath
    if (-not $settingsPath -or -not (Test-Path -LiteralPath $settingsPath)) {
        throw 'TranslucentTB settings were not found, so the taskbar cannot be changed.'
    }

    $journal = Initialize-TaskbarJournal $settingsPath
    $beforeText = [System.IO.File]::ReadAllText($settingsPath)
    $beforeContexts = Get-TtbAppearances $settingsPath
    $pixelBefore = Get-TaskbarPixelSample

    $desired = [ordered]@{}
    foreach ($name in @($script:TtbContextMap.Keys)) {
        $definition = $script:TtbContextMap[$name]
        $base = $beforeContexts[$name]
        $desired[$name] = [ordered]@{
            accent = [string]$base.accent
            color = [string]$base.color
            alpha = [int]$base.alpha
            enabled = [bool]$base.enabled
            showPeek = [bool]$base.showPeek
            showLine = [bool]$base.showLine
            blurRadius = [double]$base.blurRadius
        }
    }

    # Desktop surface: top-level style/color/alpha.
    $desired['desktop'].accent = $style
    $color = [string](Get-Field $Payload 'color' '')
    $alphaValue = Get-Field $Payload 'alpha' $null
    if ($color) {
        if ($color -notmatch '^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$') {
            throw 'The taskbar tint must be a six- or eight-digit hex color.'
        }
        $parts = Get-TtbColorParts $color
        $desired['desktop'].color = [string]$parts.color
        if ($null -ne $alphaValue) {
            $desired['desktop'].alpha = [int][Math]::Max(0, [Math]::Min(255, [int]$alphaValue))
        } elseif ($color -match '^#[0-9A-Fa-f]{8}$') {
            $desired['desktop'].alpha = [int]$parts.alpha
        }
    } elseif ($null -ne $alphaValue) {
        $desired['desktop'].alpha = [int][Math]::Max(0, [Math]::Min(255, [int]$alphaValue))
    }

    $contextsPayload = Get-Field $Payload 'contexts' $null
    if ($contextsPayload) {
        foreach ($name in @($script:TtbContextMap.Keys)) {
            if ($name -eq 'desktop') { continue }
            $override = Get-Field $contextsPayload $name $null
            if ($null -eq $override) { continue }
            $accent = [string](Get-Field $override 'accent' '')
            if ($accent) {
                if (-not ($script:TtbAccents -contains $accent)) { throw "Unknown $name taskbar style '$accent'." }
                $desired[$name].accent = $accent
            }
            $ctxColor = [string](Get-Field $override 'color' '')
            if ($ctxColor) {
                if ($ctxColor -notmatch '^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$') {
                    throw "The $name taskbar tint must be a six- or eight-digit hex color."
                }
                $ctxParts = Get-TtbColorParts $ctxColor
                $desired[$name].color = [string]$ctxParts.color
                if ($null -eq (Get-Field $override 'alpha' $null) -and $ctxColor -match '^#[0-9A-Fa-f]{8}$') {
                    $desired[$name].alpha = [int]$ctxParts.alpha
                }
            }
            $ctxAlpha = Get-Field $override 'alpha' $null
            if ($null -ne $ctxAlpha) {
                $desired[$name].alpha = [int][Math]::Max(0, [Math]::Min(255, [int]$ctxAlpha))
            }
            $enabled = Get-Field $override 'enabled' $null
            if ($null -ne $enabled) { $desired[$name].enabled = [bool]$enabled }
            $peek = Get-Field $override 'showPeek' $null
            if ($null -ne $peek) { $desired[$name].showPeek = [bool]$peek }
            $line = Get-Field $override 'showLine' $null
            if ($null -ne $line) { $desired[$name].showLine = [bool]$line }
            $radius = Get-Field $override 'blurRadius' $null
            if ($null -ne $radius) { $desired[$name].blurRadius = [double][Math]::Max(0, [Math]::Min(30, [double]$radius)) }
        }
    }

    $text = $beforeText
    foreach ($name in @($script:TtbContextMap.Keys)) {
        $definition = $script:TtbContextMap[$name]
        $values = $desired[$name]
        $rawColor = '#00000000'
        if ([string]$values.accent -ne 'normal' -and [string]$values.color -match '^#[0-9A-Fa-f]{6}$') {
            $rawColor = ('#{0:X2}{1}' -f [int]$values.alpha, ([string]$values.color).Substring(1))
        }
        $apply = [ordered]@{
            accent = [string]$values.accent
            color = $rawColor
            showPeek = [bool]$values.showPeek
            showLine = [bool]$values.showLine
            blurRadius = [double]$values.blurRadius
        }
        if ($name -ne 'desktop') { $apply['enabled'] = [bool]$values.enabled }
        $text = Set-TtbAppearance $text $definition.key $apply
    }

    $parsed = ConvertFrom-TtbText $text
    if ($null -eq $parsed) {
        throw 'The updated TranslucentTB settings would not be valid JSON, so nothing was written.'
    }
    Write-Utf8FileAtomic -Path $settingsPath -Content $text

    $alignmentResult = $null
    $alignmentRequested = [string](Get-Field $Payload 'alignment' '')
    if ($alignmentRequested) {
        if ($alignmentRequested -ne 'left' -and $alignmentRequested -ne 'center') {
            throw "Unknown taskbar alignment '$alignmentRequested'."
        }
        $info = Get-TaskbarAlignmentInfo
        if (-not $info.supported) {
            $alignmentResult = [ordered]@{
                requested = $alignmentRequested
                applied = $false
                supported = $false
                pending = $false
                detail = 'Native taskbar alignment is a Windows 11 setting. This Windows 10 build cannot center the native taskbar; use the custom dock for a centered layout.'
                settingsUri = 'ms-settings:taskbar'
            }
            Add-Warning 'Native taskbar alignment was not changed because this Windows build does not support TaskbarAl. The custom dock remains available.'
        } else {
            $value = $(if ($alignmentRequested -eq 'left') { 0 } else { 1 })
            $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
            if (-not (Test-Path $advanced)) { New-Item -Path $advanced -Force | Out-Null }
            Set-ItemProperty $advanced -Name TaskbarAl -Value $value -Type DWord
            $readback = Get-TaskbarAlignmentInfo
            $applied = ($readback.alignment -eq $alignmentRequested)
            $alignmentResult = [ordered]@{
                requested = $alignmentRequested
                applied = $applied
                supported = $true
                pending = $applied
                readback = $readback.alignment
                detail = $(if ($applied) { 'TaskbarAl was written and read back. Explorer may apply it immediately or after the next sign-in.' } else { 'Windows did not keep the requested TaskbarAl value.' })
                settingsUri = 'ms-settings:taskbar'
            }
            if (-not $applied) { Add-Warning 'Windows kept a different TaskbarAl value; restart Explorer or use Windows Settings to apply it.' }
        }
    }

    $dockResult = $null
    $dockPayload = Get-Field $Payload 'dock' $null
    if ($dockPayload) {
        $dockPatch = [ordered]@{}
        foreach ($key in @('position', 'iconSize', 'gap', 'margin', 'padding', 'corner', 'opacity', 'magnify', 'maxScale', 'showLabels', 'showRunning', 'autoHide', 'enabled')) {
            $value = Get-Field $dockPayload $key $null
            if ($null -ne $value) { $dockPatch[$key] = $value }
        }
        if ($dockPatch.Count -gt 0) {
            try {
                $dockState = Invoke-ShellHostAction 'config.patch' ([ordered]@{ patch = [ordered]@{ dock = $dockPatch } }) 15000
                $dockResult = [ordered]@{ applied = $true; patch = $dockPatch; state = $dockState }
            } catch {
                $dockResult = [ordered]@{ applied = $false; patch = $dockPatch; error = $_.Exception.Message }
                Add-Warning "The custom dock was not changed: $($_.Exception.Message)"
            }
        }
    }

    $restarted = Restart-TranslucentTb
    if (-not $restarted) {
        Add-Warning 'TranslucentTB did not restart. The taskbar settings are saved and will apply the next time it launches.'
    }
    Start-Sleep -Milliseconds 900
    $pixelAfter = Get-TaskbarPixelSample

    $readback = Get-TtbAppearances $settingsPath
    $mismatches = @()
    foreach ($name in @($script:TtbContextMap.Keys)) {
        $actual = $readback[$name]
        $want = $desired[$name]
        if ([string]$actual.accent -ne [string]$want.accent) {
            $mismatches += "$name accent is $($actual.accent), expected $($want.accent)"
        }
        if ($name -eq 'desktop') {
            $expectedAlpha = [int]$want.alpha
            if ([string]$want.accent -eq 'normal') { $expectedAlpha = 0 }
            if ([int]$actual.alpha -ne $expectedAlpha) {
                $mismatches += "$name alpha is $($actual.alpha), expected $expectedAlpha"
            }
        } else {
            if ([bool]$actual.enabled -ne [bool]$want.enabled) {
                $mismatches += "$name enabled is $($actual.enabled), expected $($want.enabled)"
            }
        }
    }
    foreach ($mismatch in $mismatches) { Add-Warning "Taskbar readback: $mismatch" }
    $verified = ($mismatches.Count -eq 0 -and $restarted)
    $state = if ($verified) { 'verified' } elseif ($mismatches.Count -eq 0) { 'saved' } else { 'partial' }
    return [ordered]@{
        style = [string]$desired['desktop'].accent
        color = [string]$desired['desktop'].color
        alpha = [int]$desired['desktop'].alpha
        contexts = $desired
        applied = $true
        verified = $verified
        state = $state
        readback = $readback
        alignment = $alignmentResult
        dock = $dockResult
        restart = [ordered]@{ requested = $true; running = $restarted }
        pixelCheck = [ordered]@{
            available = ([bool]$pixelBefore.available -and [bool]$pixelAfter.available)
            before = $pixelBefore
            after = $pixelAfter
            changed = $([bool]$pixelBefore.available -and [bool]$pixelAfter.available -and ([int]$pixelBefore.luminance -ne [int]$pixelAfter.luminance))
        }
        settingsPath = $settingsPath
        journal = [ordered]@{ path = $script:TaskbarJournalFile; createdAt = [string](Get-Field $journal 'createdAt' '') }
    }
}

function Invoke-TaskbarRestore([string]$Mode = 'previous') {
    $ttb = Get-TranslucentTbInstall
    $settingsPath = [string]$ttb.SettingsPath
    if (-not $settingsPath -or -not (Test-Path -LiteralPath $settingsPath)) {
        throw 'TranslucentTB settings were not found, so there is nothing to restore.'
    }
    if ($Mode -ne 'previous' -and $Mode -ne 'windows') { throw "Unknown taskbar restore mode '$Mode'." }
    $journal = Get-TaskbarJournal
    $pixelBefore = Get-TaskbarPixelSample
    $restoredFile = $false
    $alignmentRestored = $false
    if ($Mode -eq 'previous') {
        if (-not $journal -or -not (Test-Path -LiteralPath $script:TaskbarOriginalSettings)) {
            throw 'No previous taskbar snapshot exists. Use the Windows default restore instead.'
        }
        $original = [System.IO.File]::ReadAllText($script:TaskbarOriginalSettings)
        Write-Utf8FileAtomic -Path $settingsPath -Content $original
        $restoredFile = ([System.IO.File]::ReadAllText($settingsPath) -eq $original)
        $originalAlignment = Get-Field $journal 'originalAlignment' $null
        if (-not (Get-TaskbarAlignmentInfo).supported) {
            $alignmentRestored = $true
        } elseif ($null -eq $originalAlignment) {
            $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
            Remove-ItemProperty -Path $advanced -Name TaskbarAl -ErrorAction SilentlyContinue
            $alignmentRestored = ($null -eq (Get-TaskbarAlignmentInfo).raw)
        } else {
            $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
            Set-ItemProperty $advanced -Name TaskbarAl -Value ([int]$originalAlignment) -Type DWord
            $alignmentRestored = ((Get-TaskbarAlignmentInfo).alignment -eq [string](Get-Field $journal 'originalAlignmentName' 'center'))
        }
    } else {
        $winDefault = Invoke-TaskbarSet ([ordered]@{
            style = 'normal'
            color = '#000000'
            alpha = 0
            contexts = [ordered]@{
                visibleWindow = @{ enabled = $false; accent = 'clear'; color = '#000000'; alpha = 0 }
                maximizedWindow = @{ enabled = $false; accent = 'acrylic'; color = '#000000'; alpha = 0 }
                start = @{ enabled = $false; accent = 'normal'; color = '#000000'; alpha = 0 }
                search = @{ enabled = $false; accent = 'normal'; color = '#000000'; alpha = 0 }
                taskView = @{ enabled = $false; accent = 'normal'; color = '#000000'; alpha = 0 }
                batterySaver = @{ enabled = $false; accent = 'normal'; color = '#000000'; alpha = 0 }
            }
        })
        $restoredFile = [bool]$winDefault.verified
        $alignmentRestored = $true
        $journal = $null
    }
    $restarted = Restart-TranslucentTb
    Start-Sleep -Milliseconds 900
    $pixelAfter = Get-TaskbarPixelSample
    return [ordered]@{
        mode = $Mode
        restored = ($restoredFile -and $restarted)
        fileRestored = $restoredFile
        alignmentRestored = $alignmentRestored
        restart = [ordered]@{ requested = $true; running = $restarted }
        pixelCheck = [ordered]@{
            available = ([bool]$pixelBefore.available -and [bool]$pixelAfter.available)
            before = $pixelBefore
            after = $pixelAfter
        }
        settingsPath = $settingsPath
        journal = $(if ($journal) { [ordered]@{ path = $script:TaskbarJournalFile; createdAt = [string](Get-Field $journal 'createdAt' '') } } else { $null })
    }
}

function Invoke-StartPinsSave($Payload) {
    $pins = Get-Field $Payload 'pinned' @()
    $layout = [string](Get-Field $Payload 'layout' 'grid')
    if ($layout -ne 'list') { $layout = 'grid' }
    $clean = @()
    foreach ($item in @($pins)) {
        $name = [string](Get-Field $item 'name' '')
        $target = [string](Get-Field $item 'target' '')
        if (-not $name -or -not $target) { continue }
        if ($name.Length -gt 64) { $name = $name.Substring(0, 64) }
        if ($target.Length -gt 1024) { continue }
        $clean += [ordered]@{
            name = $name
            target = $target
            args = [string](Get-Field $item 'args' '')
            kind = [string](Get-Field $item 'kind' 'path')
            icon = [string](Get-Field $item 'icon' '')
        }
    }
    if ($clean.Count -eq 0) { throw 'Add at least one pinned app with a name and a target.' }
    Write-JsonData $script:PinnedFile @($clean) 6
    Write-JsonData $script:StartLayoutFile ([ordered]@{ layout = $layout }) 3
    return [ordered]@{ pinned = $clean.Count; layout = $layout; path = $script:PinnedFile }
}

function Invoke-StartPreferences($Payload) {
    $suggestions = [bool](Get-Field $Payload 'suggestionsEnabled' $true)
    $recent = [bool](Get-Field $Payload 'showRecent' $true)
    $on = if ($suggestions) { 1 } else { 0 }

    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    if (-not (Test-Path $cdm)) { New-Item -Path $cdm -Force | Out-Null }
    $names = @(
        'SubscribedContent-338388Enabled',
        'SubscribedContent-338389Enabled',
        'SubscribedContent-338393Enabled',
        'SubscribedContent-353694Enabled',
        'SubscribedContent-353696Enabled',
        'SubscribedContent-353697Enabled',
        'SystemPaneSuggestionsEnabled',
        'SoftLandingEnabled',
        'SilentInstalledAppsEnabled',
        'PreInstalledAppsEnabled',
        'OemPreInstalledAppsEnabled'
    )
    foreach ($name in $names) {
        Set-ItemProperty $cdm -Name $name -Value $on -Type DWord -ErrorAction SilentlyContinue
    }

    $recentValue = if ($recent) { 1 } else { 0 }
    $start = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start'
    if (Test-Path $start) {
        Set-ItemProperty $start -Name ShowRecentList -Value $recentValue -Type DWord -ErrorAction SilentlyContinue
        Set-ItemProperty $start -Name ShowFrequentList -Value $recentValue -Type DWord -ErrorAction SilentlyContinue
    }
    $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-ItemProperty $advanced -Name Start_TrackDocs -Value $recentValue -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty $advanced -Name Start_TrackProgs -Value $on -Type DWord -ErrorAction SilentlyContinue
    Send-ImmersiveColorSet

    $verified = $true
    try {
        $read = Get-ItemProperty $start -ErrorAction Stop
        if ($null -ne $read.ShowRecentList -and [int]$read.ShowRecentList -ne $recentValue) { $verified = $false }
    } catch { $verified = $false }
    if (-not $verified) {
        Add-Warning 'Windows kept a different Start preference value. Restart Explorer to force the change through.'
    }
    return [ordered]@{
        suggestionsEnabled = $suggestions
        showRecent = $recent
        verified = $verified
        requiresExplorerRestart = (-not $verified)
    }
}

function Invoke-StartShow {
    # The persistent ShellHost owns the real Start menu. The legacy PowerShell
    # panel is only a fallback for machines where the native host is missing.
    $exe = Get-ShellHostExePath
    if ($exe) {
        $result = Invoke-ShellHostAction 'start.show' ([ordered]@{}) 25000
        return [ordered]@{
            launched = $true
            host = 'Teshii.ShellHost'
            script = $null
            visible = [bool](Get-Field $result 'visible' $false)
        }
    }
    if (-not (Test-Path -LiteralPath $script:StartScript)) {
        throw 'Teshii Start is unavailable: Teshii ShellHost is not installed and TeshiiStart.ps1 is missing.'
    }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $script:StartScript)
    Start-Process -FilePath $ps -ArgumentList $arguments -WindowStyle Hidden
    return [ordered]@{ launched = $true; host = 'TeshiiStart.ps1'; script = $script:StartScript; visible = $null }
}

function Invoke-StartAccent($Name) {
    $settings = Get-StudioSettings
    if (-not $Name) { $Name = [string]$settings.theme }
    $hex = Invoke-StartAccentApply $Name
    return [ordered]@{ theme = $Name; accent = $hex; applied = $true }
}
