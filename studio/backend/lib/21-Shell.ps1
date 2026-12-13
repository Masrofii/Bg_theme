# Persistent Teshii ShellHost client and native desktop module actions.
# Windows PowerShell 5.1 compatible: no null-coalescing, no ternary.

$script:ShellHostPipeName = 'Teshii.ShellHost.v1'
$script:ShellConfigFile = Join-Path $script:Root 'shell-host.json'
$script:ShellHostExeCache = $null
$script:ShellThemeIds = @('macos-light', 'macos-dark', 'liquid-glass', 'crimson', 'amoled', 'frost', 'obsidian')

$script:ShellPresets = @(
    [ordered]@{
        id = 'macos-light'
        name = 'macOS-inspired Light'
        description = 'Light translucent dock, slim status bar and a bright Launchpad. Original artwork, honest Windows fallbacks.'
        theme = 'macos-light'
        nowPlaying = [ordered]@{ enabled = $true; width = 360; height = 96; opacity = 0.9; corner = 20 }
        spectrum = [ordered]@{ enabled = $true; width = 380; height = 124; opacity = 0.82; corner = 18; bars = 32; mirror = $true; showPeaks = $true }
        dock = [ordered]@{ enabled = $true; position = 'bottom'; iconSize = 46; gap = 12; margin = 12; padding = 10; corner = 24; opacity = 0.8; magnify = $true; maxScale = 1.6; showLabels = $true; showRunning = $true }
        topBar = [ordered]@{ enabled = $true; height = 30; opacity = 0.72; showClock = $true; showActiveApp = $true; showMedia = $true; showVolume = $true; showNetwork = $true; showBattery = $true }
        launchpad = [ordered]@{ enabled = $true; layout = 'grid'; tileSize = 96; opacity = 0.9; showSearch = $true; hotkey = 'Ctrl+Alt+Space' }
    }
    [ordered]@{
        id = 'macos-dark'
        name = 'macOS-inspired Dark'
        description = 'Graphite glass dock and menu bar with blue and violet accents. Designed for dark wallpapers.'
        theme = 'macos-dark'
        nowPlaying = [ordered]@{ enabled = $true; width = 360; height = 96; opacity = 0.86; corner = 20 }
        spectrum = [ordered]@{ enabled = $true; width = 380; height = 124; opacity = 0.84; corner = 18; bars = 32; mirror = $true; showPeaks = $true }
        dock = [ordered]@{ enabled = $true; position = 'bottom'; iconSize = 46; gap = 12; margin = 12; padding = 10; corner = 24; opacity = 0.76; magnify = $true; maxScale = 1.6; showLabels = $true; showRunning = $true }
        topBar = [ordered]@{ enabled = $true; height = 30; opacity = 0.68; showClock = $true; showActiveApp = $true; showMedia = $true; showVolume = $true; showNetwork = $true; showBattery = $true }
        launchpad = [ordered]@{ enabled = $true; layout = 'grid'; tileSize = 96; opacity = 0.94; showSearch = $true; hotkey = 'Ctrl+Alt+Space' }
    }
    [ordered]@{
        id = 'liquid-glass'
        name = 'Liquid Glass-inspired'
        description = 'Deep blue glass panels, cyan highlights and a taller dock. The blur is an honest Windows 10 fallback, not Apple physics.'
        theme = 'liquid-glass'
        nowPlaying = [ordered]@{ enabled = $true; width = 380; height = 104; opacity = 0.82; corner = 24 }
        spectrum = [ordered]@{ enabled = $true; width = 420; height = 136; opacity = 0.8; corner = 22; bars = 40; mirror = $true; showPeaks = $true; sensitivity = 1.15 }
        dock = [ordered]@{ enabled = $true; position = 'bottom'; iconSize = 50; gap = 14; margin = 14; padding = 12; corner = 28; opacity = 0.72; magnify = $true; maxScale = 1.7; showLabels = $true; showRunning = $true }
        topBar = [ordered]@{ enabled = $true; height = 32; opacity = 0.6; showClock = $true; showActiveApp = $true; showMedia = $true; showVolume = $true; showNetwork = $true; showBattery = $true }
        launchpad = [ordered]@{ enabled = $true; layout = 'grid'; tileSize = 104; opacity = 0.9; showSearch = $true; hotkey = 'Ctrl+Alt+Space' }
    }
    [ordered]@{
        id = 'obsidian'
        name = 'Obsidian Fluent'
        description = 'The original Teshii dark shell: cyan signal, compact dock and a dense status bar.'
        theme = 'obsidian'
        nowPlaying = [ordered]@{ enabled = $true; width = 360; height = 96; opacity = 0.84; corner = 16 }
        spectrum = [ordered]@{ enabled = $true; width = 380; height = 124; opacity = 0.82; corner = 16; bars = 32; mirror = $true; showPeaks = $true }
        dock = [ordered]@{ enabled = $true; position = 'bottom'; iconSize = 44; gap = 10; margin = 12; padding = 10; corner = 22; opacity = 0.72; magnify = $true; maxScale = 1.55; showLabels = $false; showRunning = $true }
        topBar = [ordered]@{ enabled = $true; height = 30; opacity = 0.66; showClock = $true; showActiveApp = $true; showMedia = $true; showVolume = $true; showNetwork = $true; showBattery = $true }
        launchpad = [ordered]@{ enabled = $true; layout = 'grid'; tileSize = 92; opacity = 0.94; showSearch = $true; hotkey = 'Ctrl+Alt+Space' }
    }
)

function Get-ShellHostExePath {
    if ($script:ShellHostExeCache -and (Test-Path -LiteralPath $script:ShellHostExeCache)) {
        return $script:ShellHostExeCache
    }
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $candidates = @(
        $env:TESHII_SHELLHOST_EXE,
        # The packaged app ships its own self-contained host in resources\shell.
        # When this backend is running from the installer, $repoRoot is the
        # resources directory, so prefer that copy over any developer build.
        (Join-Path $repoRoot 'shell\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Teshii Studio\resources\shell\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Teshii Studio\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Teshii Studio\resources\shell\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Teshii Studio\Teshii.ShellHost.exe'),
        (Join-Path $script:Root 'Teshii.ShellHost.exe'),
        (Join-Path $script:Root 'bin\Teshii.ShellHost.exe'),
        (Join-Path $script:Root 'src\Teshii.ShellHost\bin\Release\net10.0-windows10.0.19041.0\Teshii.ShellHost.exe'),
        (Join-Path $script:Root 'src\Teshii.ShellHost\bin\Debug\net10.0-windows10.0.19041.0\Teshii.ShellHost.exe'),
        (Join-Path $repoRoot 'src\Teshii.ShellHost\bin\Release\net10.0-windows10.0.19041.0\Teshii.ShellHost.exe'),
        (Join-Path $repoRoot 'src\Teshii.ShellHost\bin\Debug\net10.0-windows10.0.19041.0\Teshii.ShellHost.exe'),
        (Join-Path $script:Root 'shell\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Teshii\Teshii.ShellHost.exe'),
        (Join-Path $env:LOCALAPPDATA 'Teshii\ShellHost\Teshii.ShellHost.exe'),
        (Join-Path $env:ProgramFiles 'Teshii Studio\Teshii.ShellHost.exe')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $script:ShellHostExeCache = $candidate
            return $candidate
        }
    }
    return $null
}

function Test-ShellHostRunning {
    return [bool](Get-Process -Name 'Teshii.ShellHost' -ErrorAction SilentlyContinue)
}

function Send-ShellHostRequest {
    param(
        [string]$Command,
        $Arguments = $null,
        [int]$ConnectTimeoutMs = 1200,
        [int]$ReadTimeoutMs = 9000
    )
    $client = $null
    try {
        if (-not $Command) { return $null }
        $client = New-Object System.IO.Pipes.NamedPipeClientStream('.', $script:ShellHostPipeName, [System.IO.Pipes.PipeDirection]::InOut)
        $client.Connect($ConnectTimeoutMs)
        $request = [ordered]@{
            id = [Guid]::NewGuid().ToString('N')
            command = $Command
            args = $(if ($null -eq $Arguments) { [ordered]@{} } else { $Arguments })
        }
        $json = $request | ConvertTo-Json -Depth 14 -Compress
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        $bytes = $utf8.GetBytes($json)
        $header = [BitConverter]::GetBytes([int]$bytes.Length)
        $client.Write($header, 0, 4)
        $client.Write($bytes, 0, $bytes.Length)
        $client.Flush()

        $responseHeader = New-Object byte[] 4
        $read = 0
        while ($read -lt 4) {
            $count = $client.Read($responseHeader, $read, 4 - $read)
            if ($count -le 0) { return $null }
            $read += $count
        }
        $length = [BitConverter]::ToInt32($responseHeader, 0)
        if ($length -le 0 -or $length -gt 4194304) { return $null }
        $payload = New-Object byte[] $length
        $read = 0
        while ($read -lt $length) {
            $count = $client.Read($payload, $read, $length - $read)
            if ($count -le 0) { return $null }
            $read += $count
        }
        $text = $utf8.GetString($payload)
        if (-not $text) { return $null }
        $response = $text | ConvertFrom-Json
        return $response
    } catch {
        return $null
    } finally {
        if ($client) { $client.Dispose() }
    }
}

function Start-ShellHostProcess {
    $exe = Get-ShellHostExePath
    if (-not $exe) { return $false }
    try {
        $work = Split-Path -Parent $exe
        Start-Process -FilePath $exe -WorkingDirectory $work | Out-Null
        return $true
    } catch {
        Add-Warning "Teshii ShellHost could not start: $($_.Exception.Message)"
        return $false
    }
}

function Wait-ShellHostReady([int]$TimeoutMs = 12000) {
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Date) -lt $deadline) {
        $response = Send-ShellHostRequest 'ping' ([ordered]@{}) 500 1500
        if ($response -and $response.ok) { return $true }
        Start-Sleep -Milliseconds 220
    }
    return $false
}

function Invoke-ShellHostAction {
    param(
        [string]$Command,
        $Arguments = $null,
        [int]$TimeoutMs = 15000,
        [bool]$StartIfNeeded = $true
    )
    if (-not $Command) { throw 'A ShellHost command is required.' }
    $response = Send-ShellHostRequest $Command $Arguments
    if (-not $response -and $StartIfNeeded) {
        if (-not (Test-ShellHostRunning)) {
            $started = Start-ShellHostProcess
            if (-not $started) {
                throw 'Teshii ShellHost is not installed. Build src\Teshii.ShellHost or reinstall Teshii Studio so the native desktop modules are available.'
            }
        }
        if (-not (Wait-ShellHostReady $TimeoutMs)) {
            throw 'Teshii ShellHost did not answer on its local IPC pipe. Check %LOCALAPPDATA%\Teshii\ShellHost\shell-host.log.'
        }
        $response = Send-ShellHostRequest $Command $Arguments
    }
    if (-not $response) {
        throw 'Teshii ShellHost is not running and did not accept the request.'
    }
    if (-not $response.ok) {
        $message = [string](Get-Field $response 'error' 'The ShellHost command failed.')
        $detail = [string](Get-Field $response 'detail' '')
        if ($detail) { $message = "$message $detail" }
        throw $message
    }
    return (Get-Field $response 'data' $null)
}

function Get-ShellHostConfig {
    $saved = Read-JsonData $script:ShellConfigFile
    if ($saved) { return $saved }
    return [pscustomobject]@{
        theme = 'obsidian'
        nowPlaying = [pscustomobject]@{ enabled = $true }
        spectrum = [pscustomobject]@{ enabled = $false }
        dock = [pscustomobject]@{ enabled = $false }
        topBar = [pscustomobject]@{ enabled = $false }
        launchpad = [pscustomobject]@{ enabled = $true }
    }
}

function Get-ShellConfigFlag($Config, [string]$Name, [bool]$Default = $false) {
    $section = Get-Field $Config $Name $null
    if ($null -eq $section) { return $Default }
    return [bool](Get-Field $section 'enabled' $Default)
}

function Get-ShellAutostartInfo {
    $startup = [Environment]::GetFolderPath('Startup')
    $link = Join-Path $startup 'Teshii ShellHost.lnk'
    $exists = Test-Path -LiteralPath $link
    $target = ''
    if ($exists) {
        try {
            $shell = New-Object -ComObject WScript.Shell
            $shortcut = $shell.CreateShortcut($link)
            $target = [string]$shortcut.TargetPath
        } catch { $target = '' }
    }
    return [ordered]@{
        enabled = $exists
        path = $link
        target = $(if ($target) { $target } else { $null })
    }
}

function Invoke-ShellAutostart {
    param([bool]$Enabled)
    $startup = [Environment]::GetFolderPath('Startup')
    if (-not $startup) { throw 'Windows did not report a Startup folder for the current user.' }
    $link = Join-Path $startup 'Teshii ShellHost.lnk'
    if (-not $Enabled) {
        if (Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link -Force }
        return [ordered]@{ enabled = $false; path = $link; removed = $true }
    }
    $exe = Get-ShellHostExePath
    if (-not $exe) { throw 'Teshii ShellHost is not installed, so a startup shortcut cannot be created.' }
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($link)
    $shortcut.TargetPath = $exe
    $shortcut.WorkingDirectory = Split-Path -Parent $exe
    $shortcut.Description = 'Teshii persistent desktop shell modules'
    $shortcut.WindowStyle = 1
    $shortcut.Save()
    if (-not (Test-Path -LiteralPath $link)) { throw 'Windows did not create the startup shortcut.' }
    return [ordered]@{ enabled = $true; path = $link; target = $exe }
}

function Get-ShellState {
    $exe = Get-ShellHostExePath
    $running = Test-ShellHostRunning
    $config = Get-ShellHostConfig
    $status = $null
    if ($running) {
        $response = Send-ShellHostRequest 'status' ([ordered]@{}) 700 2500
        if ($response -and $response.ok) { $status = Get-Field $response 'data' $null }
    }
    $visibility = $null
    $media = $null
    $spectrum = $null
    $hostPid = $null
    $configPath = [string](Get-Field $status 'configPath' $script:ShellConfigFile)
    if ($status) {
        $visibility = Get-Field $status 'visibility' $null
        $media = Get-Field $status 'media' $null
        $spectrum = Get-Field $status 'spectrum' $null
        $hostPid = Get-Field $status 'pid' $null
        if (-not $configPath) { $configPath = $script:ShellConfigFile }
    }
    $modules = [ordered]@{
        nowPlaying = [ordered]@{
            label = 'Now Playing'
            widgetId = 'Player'
            enabled = (Get-ShellConfigFlag $config 'nowPlaying' $true)
            visible = [bool](Get-Field $visibility 'nowPlaying' $false)
        }
        spectrum = [ordered]@{
            label = 'Audio Spectrum'
            widgetId = 'Visualizer'
            enabled = (Get-ShellConfigFlag $config 'spectrum' $false)
            visible = [bool](Get-Field $visibility 'spectrum' $false)
        }
        dock = [ordered]@{
            label = 'Dock'
            enabled = (Get-ShellConfigFlag $config 'dock' $false)
            visible = [bool](Get-Field $visibility 'dock' $false)
            position = [string](Get-Field (Get-Field $config 'dock' $null) 'position' 'bottom')
        }
        topBar = [ordered]@{
            label = 'Menu bar'
            enabled = (Get-ShellConfigFlag $config 'topBar' $false)
            visible = [bool](Get-Field $visibility 'topBar' $false)
        }
        launchpad = [ordered]@{
            label = 'Launchpad'
            enabled = (Get-ShellConfigFlag $config 'launchpad' $true)
            visible = [bool](Get-Field $visibility 'launchpad' $false)
        }
    }
    $autostart = Get-ShellAutostartInfo
    $startConfig = Get-Field $config 'start' $null
    $dockConfig = Get-Field $config 'dock' $null
    $startState = [ordered]@{
        enabled = [bool](Get-Field $startConfig 'enabled' $true)
        visible = [bool](Get-Field $visibility 'start' $false)
        layout = [string](Get-Field $startConfig 'layout' 'grid')
        showPins = [bool](Get-Field $startConfig 'showPins' $true)
        showAllApps = [bool](Get-Field $startConfig 'showAllApps' $true)
        showSearch = [bool](Get-Field $startConfig 'showSearch' $true)
        showClock = [bool](Get-Field $startConfig 'showClock' $true)
        showLabels = [bool](Get-Field $startConfig 'showLabels' $true)
        width = [double](Get-Field $startConfig 'width' 760)
        height = [double](Get-Field $startConfig 'height' 640)
        iconSize = [double](Get-Field $startConfig 'iconSize' 42)
        opacity = [double](Get-Field $startConfig 'opacity' 0.96)
        corner = [double](Get-Field $startConfig 'corner' 22)
        hotkey = [string](Get-Field $startConfig 'hotkey' 'Ctrl+Alt+Shift+S')
        hotkeyRegistered = [bool](Get-Field $status 'startHotkeyRegistered' $false)
        pins = @(Get-Field $startConfig 'pins' @())
    }
    $dockState = [ordered]@{
        enabled = [bool](Get-Field $dockConfig 'enabled' $false)
        layout = [string](Get-Field $dockConfig 'layout' 'dock')
        position = [string](Get-Field $dockConfig 'position' 'bottom')
        iconSize = [double](Get-Field $dockConfig 'iconSize' 44)
        gap = [double](Get-Field $dockConfig 'gap' 10)
        opacity = [double](Get-Field $dockConfig 'opacity' 0.72)
        corner = [double](Get-Field $dockConfig 'corner' 22)
        magnify = [bool](Get-Field $dockConfig 'magnify' $true)
        showLabels = [bool](Get-Field $dockConfig 'showLabels' $true)
        showClock = [bool](Get-Field $dockConfig 'showClock' $true)
        reserveSpace = [bool](Get-Field $dockConfig 'reserveSpace' $false)
        autoHide = [bool](Get-Field $dockConfig 'autoHide' $false)
        showRunning = [bool](Get-Field $dockConfig 'showRunning' $true)
        pinCount = @(Get-Field $dockConfig 'pins' @()).Count
    }
    $topBarConfig = Get-Field $config 'topBar' $null
    $topBarState = [ordered]@{
        enabled = [bool](Get-Field $topBarConfig 'enabled' $false)
        visible = [bool](Get-Field $visibility 'topBar' $false)
        height = [double](Get-Field $topBarConfig 'height' 30)
        opacity = [double](Get-Field $topBarConfig 'opacity' 0.66)
        reserveSpace = [bool](Get-Field $topBarConfig 'reserveSpace' $false)
        showClock = [bool](Get-Field $topBarConfig 'showClock' $true)
    }
    $detail = if (-not $exe) { 'Teshii ShellHost is not built or installed. Live media, spectrum, dock and Launchpad cannot start.' }
        elseif (-not $running) { 'The persistent shell host is installed but not running; the first action starts it.' }
        elseif (-not $status) { 'The shell host is running but did not answer its status request.' }
        else { 'The persistent shell host is running and all modules report through local IPC.' }
    return [ordered]@{
        available = [bool]$exe
        running = $running
        pid = $hostPid
        exe = $(if ($exe) { $exe } else { $null })
        configPath = $configPath
        detail = $detail
        theme = [string](Get-Field $config 'theme' 'obsidian')
        palette = Get-Field $config 'palette' $null
        shellMode = [string](Get-Field $config 'shellMode' 'enhanced')
        hideNativeTaskbar = [bool](Get-Field $config 'hideNativeTaskbar' $false)
        nativeTaskbar = Get-Field $status 'nativeTaskbar' $null
        dockLayout = [string](Get-Field $dockConfig 'layout' 'dock')
        dockReserveSpace = [bool](Get-Field $dockConfig 'reserveSpace' $false)
        launchpadHotkeyRegistered = [bool](Get-Field $status 'hotkeyRegistered' $false)
        hotkeyRegistered = [bool](Get-Field $status 'startHotkeyRegistered' $false)
        dock = $dockState
        topBar = $topBarState
        start = $startState
        themes = @($script:ShellThemeIds)
        presets = @($script:ShellPresets)
        autostart = $autostart
        modules = $modules
        visibility = $visibility
        media = $media
        spectrumState = $spectrum
    }
}

function Invoke-ShellWidgetsSet($Payload) {
    $patch = [ordered]@{}
    $map = @(
        @{ key = 'nowPlaying'; id = 'Player' },
        @{ key = 'spectrum'; id = 'Visualizer' },
        @{ key = 'dock'; id = 'Dock' },
        @{ key = 'topBar'; id = 'TopBar' },
        @{ key = 'launchpad'; id = 'Launchpad' }
    )
    foreach ($entry in $map) {
        $value = Get-Field $Payload $entry.key $null
        if ($null -eq $value) { $value = Get-Field $Payload $entry.id $null }
        if ($null -ne $value) { $patch[$entry.key] = [bool]$value }
    }
    if ($patch.Count -eq 0) { throw 'No shell module state was supplied.' }
    $result = Invoke-ShellHostAction 'widgets.set' $patch 15000
    return [ordered]@{
        applied = $patch
        state = $result
        shell = Get-ShellState
    }
}

function Invoke-ShellPreset([string]$Id) {
    if (-not $Id) { throw 'A shell preset id is required.' }
    $preset = $script:ShellPresets | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if (-not $preset) { throw "Unknown shell preset '$Id'." }
    $patch = [ordered]@{}
    foreach ($key in @('theme', 'nowPlaying', 'spectrum', 'dock', 'topBar', 'launchpad')) {
        if ($preset.Contains($key)) { $patch[$key] = $preset[$key] }
    }
    $result = Invoke-ShellHostAction 'config.patch' ([ordered]@{ patch = $patch }) 20000
    return [ordered]@{
        id = $preset.id
        name = $preset.name
        description = $preset.description
        applied = $true
        state = $result
        shell = Get-ShellState
    }
}

function Invoke-ShellTheme([string]$Theme) {
    if (-not $Theme) { throw 'A shell theme id is required.' }
    if (-not ($script:ShellThemeIds -contains $Theme.ToLowerInvariant())) {
        throw "Unknown shell theme '$Theme'."
    }
    $result = Invoke-ShellHostAction 'theme.set' ([ordered]@{ theme = $Theme.ToLowerInvariant() }) 15000
    return [ordered]@{ theme = $Theme.ToLowerInvariant(); state = $result }
}

function Invoke-ShellStop {
    $processes = @(Get-Process -Name 'Teshii.ShellHost' -ErrorAction SilentlyContinue)
    if ($processes.Count -eq 0) {
        return [ordered]@{ stopped = $false; alreadyStopped = $true; count = 0 }
    }
    $ids = @()
    foreach ($process in $processes) {
        $ids += $process.Id
        try { Stop-Process -Id $process.Id -Force -ErrorAction Stop } catch { }
    }
    Start-Sleep -Milliseconds 400
    return [ordered]@{ stopped = $true; count = $ids.Count; pids = @($ids) }
}

function Invoke-ShellRestart {
    Invoke-ShellStop | Out-Null
    $started = Start-ShellHostProcess
    if (-not $started) { throw 'Teshii ShellHost is not installed.' }
    if (-not (Wait-ShellHostReady 15000)) { throw 'Teshii ShellHost did not become ready after restart.' }
    return [ordered]@{ started = $true; shell = Get-ShellState }
}

function Invoke-ShellPatch($Payload) {
    $patch = Get-Field $Payload 'patch' $null
    if ($null -eq $patch) { throw 'A shell configuration patch object is required.' }
    $result = Invoke-ShellHostAction 'config.patch' ([ordered]@{ patch = $patch }) 25000
    return [ordered]@{
        applied = $true
        state = $result
        shell = Get-ShellState
    }
}

function Invoke-ShellModeApply($Payload) {
    $mode = [string](Get-Field $Payload 'mode' 'enhanced')
    if (@('native', 'enhanced', 'custom') -notcontains $mode) {
        throw "Unknown shell mode '$mode'. Use native, enhanced or custom."
    }
    $arguments = [ordered]@{ mode = $mode }
    $hide = Get-Field $Payload 'hideNativeTaskbar' $null
    if ($null -ne $hide) { $arguments.hideNativeTaskbar = [bool]$hide }
    $result = Invoke-ShellHostAction 'shell.mode' $arguments 25000
    return [ordered]@{
        mode = $mode
        result = $result
        shell = Get-ShellState
    }
}

function Invoke-ShellStartShow {
    $result = Invoke-ShellHostAction 'start.show' ([ordered]@{}) 25000
    return [ordered]@{
        launched = $true
        host = 'Teshii.ShellHost'
        visible = [bool](Get-Field $result 'visible' $false)
        state = $result
    }
}

function Invoke-ShellStartHide {
    $result = Invoke-ShellHostAction 'start.hide' ([ordered]@{}) 15000
    return [ordered]@{ visible = [bool](Get-Field $result 'visible' $false); state = $result }
}

function Invoke-ShellStartPin($Payload) {
    if (-not (Get-Field $Payload 'target' '')) { throw 'A Start pin target is required.' }
    $result = Invoke-ShellHostAction 'start.pin' $Payload 15000
    return [ordered]@{
        pin = Get-Field $result 'pin' $null
        pins = @(Get-Field $result 'pins' @())
        shell = Get-ShellState
    }
}

function Invoke-ShellStartUnpin($Payload) {
    if (-not (Get-Field $Payload 'id' '') -and -not (Get-Field $Payload 'target' '')) {
        throw 'A Start pin id or target is required.'
    }
    $result = Invoke-ShellHostAction 'start.unpin' $Payload 15000
    return [ordered]@{
        removed = [int](Get-Field $result 'removed' 0)
        pins = @(Get-Field $result 'pins' @())
        shell = Get-ShellState
    }
}

function Invoke-ShellStartLaunch($Payload) {
    if (-not (Get-Field $Payload 'name' '') -and -not (Get-Field $Payload 'target' '')) {
        throw 'A Start launch name or target is required.'
    }
    $result = Invoke-ShellHostAction 'start.launch' $Payload 25000
    return [ordered]@{
        launched = [bool](Get-Field $result 'launched' $false)
        app = Get-Field $result 'app' $null
        detail = Get-Field $result 'detail' $null
    }
}

function Invoke-ShellCatalogSearch($Payload) {
    $arguments = [ordered]@{
        query = [string](Get-Field $Payload 'query' '')
        limit = [int](Get-Field $Payload 'limit' 60)
    }
    $result = Invoke-ShellHostAction 'catalog.search' $arguments 25000
    return [ordered]@{
        apps = @(Get-Field $result 'apps' @())
        total = [int](Get-Field $result 'total' 0)
    }
}

function Invoke-ShellTaskbarAutoHide($Payload) {
    $enabled = [bool](Get-Field $Payload 'enabled' $true)
    $result = Invoke-ShellHostAction 'taskbar.autohide' ([ordered]@{ enabled = $enabled }) 15000
    return [ordered]@{
        requested = $enabled
        nativeTaskbar = $result
    }
}
