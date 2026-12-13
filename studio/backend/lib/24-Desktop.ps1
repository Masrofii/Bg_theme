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

function Invoke-TaskbarSet($Payload) {
    $style = [string](Get-Field $Payload 'style' '')
    $allowed = @('blur', 'acrylic', 'clear', 'opaque', 'normal')
    if ($style -eq 'default') { $style = 'normal' }
    if ($style -notin $allowed) { throw "Unknown taskbar style '$style'." }
    $color = [string](Get-Field $Payload 'color' '')
    $ttb = Get-TranslucentTbInstall
    if (-not $ttb.Found) {
        throw 'TranslucentTB is not installed. Install it from Setup to control the taskbar surface.'
    }
    $settingsPath = [string]$ttb.SettingsPath
    if (-not $settingsPath -or -not (Test-Path -LiteralPath $settingsPath)) {
        throw 'TranslucentTB settings were not found, so the taskbar cannot be changed.'
    }

    $text = [System.IO.File]::ReadAllText($settingsPath)
    $blockPattern = '("desktop_appearance"\s*:\s*\{)(?<body>[^}]*)(\})'
    $match = [regex]::Match($text, $blockPattern)
    if (-not $match.Success) {
        throw 'The TranslucentTB settings file has no desktop appearance block.'
    }
    $body = $match.Groups['body'].Value
    $accentPattern = '("accent"\s*:\s*)"[a-z]+"'
    if (-not [regex]::IsMatch($body, $accentPattern)) {
        throw 'The TranslucentTB settings file does not contain an accent value to update.'
    }
    $newBody = [regex]::Replace($body, $accentPattern, ('$1"' + $style + '"'))
    if ($color -match '^#[0-9A-Fa-f]{6}$') {
        $ttbColor = '#B3' + $color.Substring(1)
    } elseif ($color -match '^#[0-9A-Fa-f]{8}$') {
        $ttbColor = $color
    } elseif ($style -eq 'normal') {
        $ttbColor = '#00000000'
    } else {
        throw 'The taskbar tint must be a six-digit hex color.'
    }
    $newBody = [regex]::Replace($newBody, '("color"\s*:\s*)"#[0-9A-Fa-f]+"', ('$1"' + $ttbColor + '"'))
    $updated = $text.Substring(0, $match.Index) + $match.Groups[1].Value + $newBody + '}' + $text.Substring($match.Index + $match.Length)
    if ($updated -eq $text -and $style -eq 'normal') {
        # Still restart so the default appearance becomes active.
    }
    Write-Utf8FileAtomic -Path $settingsPath -Content $updated

    $active = Restart-TranslucentTb
    if (-not $active) {
        Add-Warning 'TranslucentTB did not restart. The taskbar setting is saved and will apply the next time it launches.'
    }
    return [ordered]@{
        style = $style
        color = $color
        applied = $active
        running = $active
        settingsPath = $settingsPath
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
    if (-not (Test-Path -LiteralPath $script:StartScript)) {
        throw 'TeshiiStart.ps1 is missing from Documents\Teshii.'
    }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $script:StartScript)
    Start-Process -FilePath $ps -ArgumentList $arguments -WindowStyle Hidden
    return [ordered]@{ launched = $true; script = $script:StartScript }
}

function Invoke-StartAccent($Name) {
    $settings = Get-StudioSettings
    if (-not $Name) { $Name = [string]$settings.theme }
    $hex = Invoke-StartAccentApply $Name
    return [ordered]@{ theme = $Name; accent = $hex; applied = $true }
}
