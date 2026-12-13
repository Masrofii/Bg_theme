param([switch]$Test)

$ErrorActionPreference = 'Stop'

# ============================================================
#  PATHS
# ============================================================
$Docs        = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root        = Join-Path $Docs 'Teshii'
$MavuikaRoot = Join-Path $Docs 'Mavuika'
$CatalogFile = Join-Path $MavuikaRoot 'Catalog\catalog.json'
$Builder     = Join-Path $Root 'Build-VideoWallpaper.ps1'
$Downloader  = Join-Path $MavuikaRoot 'Download-Clip.ps1'
$CursorsDir  = Join-Path $Root 'Cursors'
$SettingsF   = Join-Path $Root 'settings.json'
$CrosshairScript = Join-Path $Root 'Crosshair.ps1'
$CrosshairCfg    = Join-Path $Root 'crosshair.json'
$CrosshairPid    = Join-Path $Root 'crosshair.pid'
$StartScript     = Join-Path $Root 'TeshiiStart.ps1'
$CarBuilder      = Join-Path $Root 'Build-CarWallpaper.ps1'
$CursorBuilder   = Join-Path $Root 'Build-Cursors.ps1'
$CustomCursorBuilder = Join-Path $Root 'Build-CustomCursor.ps1'
$SkinsRoot       = Join-Path $Docs 'Rainmeter\Skins'
$MavuikaSkins    = Join-Path $SkinsRoot 'Mavuika'
$OptionsFile     = Join-Path $MavuikaSkins '@Resources\Options.inc'
$WidgetStateFile = Join-Path $Root 'widgets.json'
$WidgetPacksFile = Join-Path $Root 'widget-packs.json'
$JobLog      = Join-Path $Root 'jobs.log'
$OldWall     = Join-Path $MavuikaRoot 'backup\old-wallpaper.png'
$PaletteFile = Join-Path $Docs 'Rainmeter\Skins\Mavuika\@Resources\Palette.inc'

New-Item -ItemType Directory -Force -Path $Root | Out-Null

$StorageLib = Join-Path $Root 'Teshii.Storage.ps1'
if (-not (Test-Path -LiteralPath $StorageLib)) {
    throw "Teshii.Storage.ps1 is missing next to the Studio. Run Setup or restore that file."
}
. $StorageLib

$script:Lively = Get-LivelyInstall
$LivelyExe = $script:Lively.Exe
$script:Rainmeter = Get-RainmeterInstall
$RainmeterExe = $script:Rainmeter.Exe
$script:TranslucentTb = Get-TranslucentTbInstall
$TtbSettings = $script:TranslucentTb.SettingsPath
$TtbApp = $script:TranslucentTb.LaunchTarget

function Invoke-RainmeterCommand {
    param([string[]]$CommandArgs)
    if (-not $RainmeterExe -or -not (Test-Path -LiteralPath $RainmeterExe)) { return $false }
    & $RainmeterExe @CommandArgs | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-LivelyCommand {
    param([string[]]$CommandArgs)
    if (-not $LivelyExe -or -not (Test-Path -LiteralPath $LivelyExe)) { return $false }
    $result = Invoke-LivelyCli -Exe $LivelyExe -Arguments $CommandArgs -TimeoutSeconds 30
    return ($result.ExitCode -eq 0)
}

function Open-Lively {
    if (-not $script:Lively.Found -or -not $script:Lively.LaunchTarget) {
        Set-Status 'Lively Wallpaper is not installed - static and photo wallpapers still work'
        return $false
    }
    Start-Process $script:Lively.LaunchTarget
    return $true
}

function Get-TranslucentTbProcesses {
    $processes = @(Get-Process TranslucentTB -ErrorAction SilentlyContinue)
    if (-not $processes.Count) { return @() }
    if ($script:TranslucentTb.Kind -eq 'store') {
        $prefix = Join-Path $env:ProgramFiles 'WindowsApps\'
        return @($processes | Where-Object {
            try { $_.Path -and $_.Path.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) } catch { $false }
        })
    }
    if ($script:TranslucentTb.Exe) {
        return @($processes | Where-Object {
            try { $_.Path -eq $script:TranslucentTb.Exe } catch { $false }
        })
    }
    return @()
}

function Stop-TranslucentTb {
    $owned = @(Get-TranslucentTbProcesses)
    foreach ($process in $owned) {
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
    }
    return $owned.Count
}

Add-Type -Namespace Ts -Name Native -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true)] public static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d);
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern bool SystemParametersInfo(uint a, uint b, string c, uint d);
'@
Add-Type -Namespace Ts -Name Window -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
'@

# One Studio per user session. A second launch brings the existing window forward.
if (-not $Test) {
    $script:SingleInstanceCreated = $false
    $script:SingleInstanceMutex = New-Object System.Threading.Mutex($true, 'Local\TeshiiStudio', [ref]$script:SingleInstanceCreated)
    if (-not $script:SingleInstanceCreated) {
        $existing = [Ts.Window]::FindWindow($null, 'Teshii Studio')
        if ($existing -ne [IntPtr]::Zero) {
            [Ts.Window]::ShowWindow($existing, 9) | Out-Null
            [Ts.Window]::SetForegroundWindow($existing) | Out-Null
        }
        $script:SingleInstanceMutex.Dispose()
        exit 0
    }
}

# ============================================================
#  SETTINGS
# ============================================================
$script:StartupWarnings = @()
$script:SettingsRecovery = $null

function Get-Settings {
    $s = @{ autoCursor = $false; cursor = 'Gold'; cursorShape = 'Classic'; theme = 'Crimson'; autoTheme = $true; startAccent = $true; autoCrosshair = $true; customPalette = $null }
    $loaded = Read-JsonFileWithRecovery -Path $SettingsF
    if ($null -ne $loaded.Data) {
        $j = $loaded.Data
        if ($null -ne $j.autoCursor) { $s.autoCursor = [bool]$j.autoCursor }
        if ($j.cursor)  { $s.cursor = [string]$j.cursor }
        if ($j.cursorShape) { $s.cursorShape = [string]$j.cursorShape }
        if ($j.theme)   { $s.theme = [string]$j.theme }
        if ($null -ne $j.autoTheme) { $s.autoTheme = [bool]$j.autoTheme }
        if ($null -ne $j.startAccent) { $s.startAccent = [bool]$j.startAccent }
        if ($null -ne $j.autoCrosshair) { $s.autoCrosshair = [bool]$j.autoCrosshair }
        if ($null -ne $j.customPalette) { $s.customPalette = $j.customPalette }
    }
    if ($loaded.MainError) {
        $script:SettingsRecovery = $loaded
        if ($loaded.Source -eq 'backup') {
            $script:StartupWarnings += 'settings.json was unreadable; the last good backup was loaded.'
        } else {
            $copy = if ($loaded.CorruptCopy) { " A copy was saved as $(Split-Path -Leaf $loaded.CorruptCopy)." } else { '' }
            $script:StartupWarnings += "settings.json was unreadable and no valid backup existed; defaults were loaded.$copy"
        }
    }
    return $s
}

function Save-Settings {
    try {
        Write-JsonFileAtomic -Path $SettingsF -Data $script:App -Depth 10
    } catch {
        $message = $_.Exception.Message
        if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
            Set-Status "Settings could not be saved: $message"
        }
        try {
            ("[{0}] settings save failed: {1}" -f (Get-Date -Format 's'), $message) |
                Add-Content -LiteralPath (Join-Path $Root 'studio.log') -ErrorAction SilentlyContinue
        } catch { }
    }
}
$script:App = Get-Settings
# A recovered backup becomes the main file again, but only after it parsed successfully.
if ($script:SettingsRecovery -and $script:SettingsRecovery.Source -eq 'backup') { Save-Settings }

# ============================================================
#  WIDGET LIBRARY + OPTIONS
# ============================================================
$script:WidgetCatalog = @(
    [pscustomobject]@{ id = 'Clock';      name = 'Clock';      folder = 'Mavuika\Clock';      ini = 'Clock.ini';      desc = 'Oversized time, weekday and a sweeping second line.'; group = 'Core';     w = 300; h = 152; ax = 'left';  x = 48;  ay = 'top';    y = 46 },
    [pscustomobject]@{ id = 'System';     name = 'System';     folder = 'Mavuika\System';     ini = 'System.ini';     desc = 'CPU, memory, disk and network, at a glance.';        group = 'Core';     w = 280; h = 252; ax = 'right'; x = 325; ay = 'top';    y = 53 },
    [pscustomobject]@{ id = 'Player';     name = 'Player';     folder = 'Mavuika\Player';     ini = 'Player.ini';     desc = 'Now playing from any browser or media app.';          group = 'Core';     w = 320; h = 92;  ax = 'left';  x = 45;  ay = 'bottom'; y = 143 },
    [pscustomobject]@{ id = 'Visualizer'; name = 'Visualizer'; folder = 'Mavuika\Visualizer'; ini = 'Visualizer.ini'; desc = '16-band audio spectrum with a soft baseline.';         group = 'Core';     w = 256; h = 106; ax = 'right'; x = 304; ay = 'bottom'; y = 154 },
    [pscustomobject]@{ id = 'Date';       name = 'Date';       folder = 'Mavuika\Date';       ini = 'Date.ini';       desc = 'Big calendar date, week number and year progress.';    group = 'Time';     w = 280; h = 132; ax = 'right'; x = 325; ay = 'top';    y = 325 },
    [pscustomobject]@{ id = 'Countdown';  name = 'Countdown';  folder = 'Mavuika\Countdown';  ini = 'Countdown.ini';  desc = 'Days until a date you choose, with a label.';           group = 'Time';     w = 280; h = 132; ax = 'right'; x = 325; ay = 'bottom'; y = 315 },
    [pscustomobject]@{ id = 'Drives';     name = 'Drives';     folder = 'Mavuika\Drives';     ini = 'Drives.ini';     desc = 'Free space bars for two drives.';                     group = 'System';   w = 280; h = 178; ax = 'right'; x = 325; ay = 'top';    y = 470 },
    [pscustomobject]@{ id = 'Network';    name = 'Network';    folder = 'Mavuika\Network';    ini = 'Network.ini';    desc = 'Download, upload and total traffic.';                  group = 'System';   w = 280; h = 158; ax = 'left';  x = 45;  ay = 'bottom'; y = 320 },
    [pscustomobject]@{ id = 'Battery';    name = 'Battery';    folder = 'Mavuika\Battery';    ini = 'Battery.ini';    desc = 'Battery or AC status and a slim charge bar.';          group = 'System';   w = 260; h = 112; ax = 'right'; x = 325; ay = 'top';    y = 680 },
    [pscustomobject]@{ id = 'Volume';     name = 'Volume';     folder = 'Mavuika\Volume';     ini = 'Volume.ini';     desc = 'Master volume with mute state.';                       group = 'System';   w = 260; h = 112; ax = 'left';  x = 45;  ay = 'bottom'; y = 445 },
    [pscustomobject]@{ id = 'Launcher';   name = 'Launcher';   folder = 'Mavuika\Launcher';   ini = 'Launcher.ini';   desc = 'Five big buttons: Studio, browser, files, terminal, settings.'; group = 'Tools'; w = 236; h = 236; ax = 'left'; x = 45; ay = 'top'; y = 230 },
    [pscustomobject]@{ id = 'Notes';      name = 'Notes';      folder = 'Mavuika\Notes';      ini = 'Notes.ini';      desc = 'A sticky note that opens notes.txt when clicked.';      group = 'Tools';    w = 300; h = 168; ax = 'left';  x = 45;  ay = 'top';    y = 500 }
)

$script:WidgetStyles = [ordered]@{
    Signature = @{ label = 'Signature'; corner = 12; opacity = 74; hideTags = $false; hideAccent = $false; fontUI = 'Segoe UI';  fontDisplay = 'Bahnschrift' }
    Glass     = @{ label = 'Glass';     corner = 18; opacity = 48; hideTags = $false; hideAccent = $false; fontUI = 'Segoe UI';  fontDisplay = 'Segoe UI Light' }
    Minimal   = @{ label = 'Minimal';   corner = 6;  opacity = 66; hideTags = $true;  hideAccent = $true;  fontUI = 'Segoe UI';  fontDisplay = 'Segoe UI Light' }
    Neon      = @{ label = 'Neon';      corner = 4;  opacity = 82; hideTags = $false; hideAccent = $false; fontUI = 'Bahnschrift'; fontDisplay = 'Bahnschrift Light' }
    Terminal  = @{ label = 'Terminal';  corner = 0;  opacity = 88; hideTags = $false; hideAccent = $false; fontUI = 'Consolas';  fontDisplay = 'Consolas' }
    Nordic    = @{ label = 'Nordic';    corner = 10; opacity = 70; hideTags = $true;  hideAccent = $false; fontUI = 'Segoe UI';  fontDisplay = 'Segoe UI Semilight' }
    Sakura    = @{ label = 'Sakura';    corner = 22; opacity = 56; hideTags = $true;  hideAccent = $false; fontUI = 'Segoe UI';  fontDisplay = 'Segoe UI Light' }
    Bold      = @{ label = 'Bold';      corner = 0;  opacity = 94; hideTags = $false; hideAccent = $false; fontUI = 'Segoe UI';  fontDisplay = 'Segoe UI Black' }
}

function Get-WidgetSettings {
    $d = [ordered]@{
        enabled = @('Clock', 'System', 'Player', 'Visualizer')
        style = 'Signature'; corner = 12; opacity = 74; hideTags = $false; hideAccent = $false
        fontUI = 'Segoe UI'; fontDisplay = 'Bahnschrift'
        clockFormat = '24h'; dateFormat = 'long'; systemDrive = 'C:'; dataDrive = 'D:'
        notes = 'Double-click the Notes widget to open notes.txt. Change colors, shape, fonts and every widget from Teshii Studio.'
        countdownTarget = '2027-01-01'; countdownLabel = 'New Year'
    }
    $loaded = Read-JsonFileWithRecovery -Path $WidgetStateFile
    if ($null -ne $loaded.Data) {
        $j = $loaded.Data
        foreach ($k in @($d.Keys)) {
            if ($null -ne $j.$k) {
                if ($k -eq 'enabled') { $d[$k] = @($j.$k | ForEach-Object { [string]$_ }) }
                else { $d[$k] = $j.$k }
            }
        }
    }
    if ($loaded.MainError) {
        $script:StartupWarnings += 'widgets.json was unreadable; widget defaults were loaded and the original was backed up.'
        if ($loaded.Source -eq 'backup') { $script:WidgetStateRecovered = $loaded }
    }
    return $d
}

function Save-WidgetSettings {
    try {
        Write-JsonFileAtomic -Path $WidgetStateFile -Data $script:WidgetApp -Depth 6
    } catch {
        if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
            Set-Status ("Widget settings could not be saved: " + $_.Exception.Message)
        }
    }
}

$script:WidgetApp = Get-WidgetSettings
if ($script:WidgetStateRecovered) { Save-WidgetSettings }

function Get-WidgetTimeFormat([string]$mode) {
    switch ($mode) {
        '12h' { '%I:%M %p' }
        '24s' { '%H:%M:%S' }
        '12s' { '%I:%M:%S %p' }
        default { '%H:%M' }
    }
}

function Get-WidgetDateFormat([string]$mode) {
    switch ($mode) {
        'short' { '%d %b %Y' }
        'iso'   { '%Y-%m-%d' }
        default { '%A %d %B' }
    }
}

function Write-WidgetOptions {
    $s = $script:WidgetApp
    $notes = [string]$s.notes
    $notes = $notes -replace "`r`n", '#CRLF#' -replace "`n", '#CRLF#' -replace "`r", '#CRLF#'
    $notes = $notes -replace '#(?!CRLF#)', ''
    if (-not $notes) { $notes = 'Teshii desktop' }

    $notesFile = Join-Path $Root 'notes.txt'
    $notesUrl = ($notesFile -replace '\\', '/')
    $notesUrlEnc = ($notesUrl -replace ' ', '%20')
    try {
        New-Item -ItemType Directory -Force -Path $Root | Out-Null
        Write-Utf8FileAtomic -Path $notesFile -Content ([string]$s.notes)
    } catch {
        if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
            Set-Status ('Widget notes could not be saved: ' + $_.Exception.Message)
        }
    }

    $fontBold = switch ([string]$s.fontUI) {
        'Segoe UI' { 'Segoe UI Semibold' }
        'Bahnschrift' { 'Bahnschrift SemiBold' }
        default { [string]$s.fontUI }
    }

    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $studio = Join-Path $Root 'Teshii Studio.ps1'
    $edge = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    $browserAction = if ($edge) { '["' + $edge + '"]' } else { '["https://www.google.com"]' }
    $studioAction = '["' + $ps + '" "-NoProfile" "-ExecutionPolicy" "Bypass" "-WindowStyle" "Hidden" "-File" "' + $studio + '"]'
    $term = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe'
    $terminalAction = if (Test-Path -LiteralPath $term) { '["' + $term + '"]' } else { '["' + $ps + '"]' }

    $content = @"
; written by Teshii Studio - every widget reads these options
[Variables]
Corner=$([int]$s.corner)
HideAccent=$(if ($s.hideAccent) { 1 } else { 0 })
HideTags=$(if ($s.hideTags) { 1 } else { 0 })
FontUI=$($s.fontUI)
FontUIBold=$fontBold
FontDisplay=$($s.fontDisplay)
FontDisplayLight=$($s.fontDisplay)
TimeFormat=$(Get-WidgetTimeFormat ([string]$s.clockFormat))
DateLong=$(Get-WidgetDateFormat ([string]$s.dateFormat))
SystemDrive=$($s.systemDrive)
Drive1=$($s.systemDrive)
Drive2=$($s.dataDrive)
NotesPath=$notesUrl
NotesUrl=$notesUrlEnc
NotesText=$notes
CountdownTarget=$($s.countdownTarget)
CountdownLabel=$($s.countdownLabel)
Launcher1Name=Studio
Launcher1Action=$studioAction
Launcher2Name=Browser
Launcher2Action=$browserAction
Launcher3Name=Files
Launcher3Action=["explorer.exe"]
Launcher4Name=Terminal
Launcher4Action=$terminalAction
Launcher5Name=Settings
Launcher5Action=["ms-settings:"]
"@
    try {
        New-Item -ItemType Directory -Force -Path (Split-Path $OptionsFile -Parent) | Out-Null
        Write-Utf8FileAtomic -Path $OptionsFile -Content $content
    } catch {
        if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
            Set-Status ('Widget options could not be written: ' + $_.Exception.Message)
        }
    }
}

function Update-WidgetRuntime {
    Write-WidgetOptions
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
        Invoke-RainmeterCommand @('!RefreshApp') | Out-Null
    }
}

function Get-WidgetById([string]$id) {
    return ($script:WidgetCatalog | Where-Object { $_.id -eq $id } | Select-Object -First 1)
}

function Get-WidgetPosition($w) {
    $area = [System.Windows.SystemParameters]::WorkArea
    $x = if ($w.ax -eq 'right') { [int]($area.Right - $w.w - $w.x) } else { [int]($area.Left + $w.x) }
    $y = if ($w.ay -eq 'bottom') { [int]($area.Bottom - $w.h - $w.y) } else { [int]($area.Top + $w.y) }
    return @{ X = [Math]::Max(0, $x); Y = [Math]::Max(0, $y) }
}

function Set-IniSectionValues([string]$Path, [string]$Section, $Values) {
    $text = ''
    if (Test-Path -LiteralPath $Path) { $text = [System.IO.File]::ReadAllText($Path) }
    if (-not $text) { $text = "[Rainmeter]`r`nSkinPath=$SkinsRoot\`r`nLogging=1`r`nHardwareAcceleration=0`r`n" }
    $pattern = '(?ms)^\[' + [regex]::Escape($Section) + '\]\s*\r?\n.*?(?=^\[|\z)'
    $m = [regex]::Match($text, $pattern)
    if ($m.Success) {
        $start = $m.Index; $length = $m.Length
        $block = $m.Value
        foreach ($k in $Values.Keys) {
            $line = "$k=$($Values[$k])"
            $kp = '(?m)^' + [regex]::Escape($k) + '=.*$'
            if ($block -match $kp) { $block = [regex]::Replace($block, $kp, $line.Replace('$', '$$')) }
            else { $block = $block.TrimEnd() + "`r`n" + $line + "`r`n" }
        }
        $text = $text.Substring(0, $start) + $block + $text.Substring($start + $length)
    } else {
        $lines = @("[$Section]")
        foreach ($k in $Values.Keys) { $lines += "$k=$($Values[$k])" }
        $text = $text.TrimEnd() + "`r`n`r`n" + ($lines -join "`r`n") + "`r`n"
    }
    $dir = Split-Path -Parent $Path
    if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Write-Utf8FileAtomic -Path $Path -Content $text
}

function Set-WidgetEnabled([string]$id, [bool]$on) {
    $w = Get-WidgetById $id
    if (-not $w) { return }
    $skin = Join-Path $SkinsRoot $w.folder
    if (-not (Test-Path -LiteralPath (Join-Path $skin $w.ini))) {
        Set-Status "$($w.name) skin is missing - run setup or REPAIR"
        return
    }
    $enabled = @($script:WidgetApp.enabled)
    $enabled = @($enabled | Where-Object { $_ -ne $id })
    if ($on) { $enabled += $id }
    $script:WidgetApp.enabled = @($enabled | Select-Object -Unique)
    Save-WidgetSettings

    $pos = Get-WidgetPosition $w
    $ini = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
    $vals = [ordered]@{
        Active = $(if ($on) { 1 } else { 0 })
        WindowX = $pos.X
        WindowY = $pos.Y
        ClickThrough = 0
        Draggable = 1
        SnapEdges = 0
        KeepOnScreen = 1
        AlwaysOnTop = 0
    }
    try {
        Set-IniSectionValues $ini $w.folder $vals
    } catch {
        Set-Status ("$($w.name) widget setting could not be written to Rainmeter.ini: " + $_.Exception.Message)
        return
    }
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
        if ($on) {
            Invoke-RainmeterCommand @('!ActivateConfig', $w.folder, $w.ini) | Out-Null
            Start-Sleep -Milliseconds 180
            Invoke-RainmeterCommand @('!Move', ([string]$pos.X), ([string]$pos.Y), $w.folder) | Out-Null
        } else {
            Invoke-RainmeterCommand @('!DeactivateConfig', $w.folder) | Out-Null
        }
    }
    Set-Status $(if ($on) { "$($w.name) widget on" } else { "$($w.name) widget off" })
}

function Tidy-Widgets {
    $order = @('Clock', 'System', 'Player', 'Visualizer', 'Date', 'Drives', 'Battery', 'Network', 'Volume', 'Launcher', 'Notes', 'Countdown')
    $area = [System.Windows.SystemParameters]::WorkArea
    $leftY = [int]($area.Top + 46)
    $rightY = [int]($area.Top + 53)
    $iniFailures = 0
    foreach ($id in $order) {
        if ($script:WidgetApp.enabled -notcontains $id) { continue }
        $w = Get-WidgetById $id
        if (-not $w) { continue }
        $right = $w.ax -eq 'right'
        $x = if ($right) { [int]($area.Right - $w.w - 28) } else { [int]($area.Left + 45) }
        $y = if ($right) { $rightY } else { $leftY }
        $ini = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
        try {
            Set-IniSectionValues $ini $w.folder ([ordered]@{ Active = 1; WindowX = $x; WindowY = $y })
        } catch {
            $iniFailures++
        }
        if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
            Invoke-RainmeterCommand @('!Move', ([string]$x), ([string]$y), $w.folder) | Out-Null
        }
        if ($right) { $rightY += [int]$w.h + 12 } else { $leftY += [int]$w.h + 12 }
    }
    if ($iniFailures -gt 0) {
        Set-Status "Widgets moved, but $iniFailures layout position(s) could not be saved to Rainmeter.ini"
    } else {
        Set-Status 'Widgets arranged in two tidy columns - drag any widget to fine-tune'
    }
}

# ============================================================
#  WIDGET PACKS (import / download / load)
# ============================================================
function Get-WidgetPacks {
    $list = @()
    $loaded = Read-JsonFileWithRecovery -Path $WidgetPacksFile
    if ($null -ne $loaded.Data) {
        foreach ($it in @($loaded.Data)) {
            if ($it -and $it.folder -and $it.ini) {
                $list += [pscustomobject]@{
                    name          = [string]$it.name
                    folder        = [string]$it.folder
                    ini           = [string]$it.ini
                    installFolder = [string]$it.installFolder
                    builtin       = [bool]$it.builtin
                    trusted       = [bool]$it.trusted
                    trustHash     = [string]$it.trustHash
                    risk          = if ($it.risk) { [string]$it.risk } else { 'Unknown' }
                    findings      = @($it.findings)
                    source        = if ($it.source) { [string]$it.source } else { 'legacy' }
                    importedAt    = [string]$it.importedAt
                    reviewedAt    = [string]$it.reviewedAt
                }
            }
        }
    }
    if ($loaded.MainError) {
        $script:StartupWarnings += 'widget-packs.json was unreadable; the saved pack list was backed up and empty.'
    }
    return @($list)
}

function Save-WidgetPacks($list) {
    # The caller decides how to recover. Throwing here is what makes a failed
    # registry write roll back newly imported folders instead of orphaning them.
    Write-JsonFileAtomic -Path $WidgetPacksFile -Data @($list) -Depth 8
}

function Remove-WidgetPackInstalls($records) {
    $root = [System.IO.Path]::GetFullPath($SkinsRoot).TrimEnd('\') + '\'
    foreach ($r in @($records)) {
        # Only remove folders this import created. A pack that was registered
        # in place already existed and must never be deleted on a save failure.
        $rel = [string]$r.installFolder
        if (-not $rel) { continue }
        $dir = [System.IO.Path]::GetFullPath((Join-Path $SkinsRoot $rel))
        if ($dir.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $dir)) {
            Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Add-WidgetPackRecords($records) {
    $list = @(Get-WidgetPacks)
    foreach ($r in @($records)) {
        $list = @($list | Where-Object { $_.folder -ne $r.folder })
        $list += $r
    }
    Save-WidgetPacks $list
}

function Install-WidgetArchive([string]$Archive, [string]$Label = '') {
    if (-not $Archive -or -not (Test-Path -LiteralPath $Archive)) { return @() }
    $records = @()
    try {
        $records = @(Import-TeshiiWidgetArchive -Archive $Archive -SkinsRoot $SkinsRoot -Label $Label)
        if ($records.Count -eq 0) {
            Set-Status 'The archive did not contain any Rainmeter .ini files'
            return @()
        }
        try {
            Add-WidgetPackRecords $records
        } catch {
            Remove-WidgetPackInstalls $records
            throw
        }
    } catch {
        Set-Status ('Widget pack failed: ' + $_.Exception.Message)
        return @()
    }
    return @($records)
}

function Import-WidgetFolder {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Pick a folder that contains a Rainmeter skin (one or more .ini files)'
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $records = @()
    try {
        $records = @(Import-TeshiiWidgetFolder -Source $dlg.SelectedPath -SkinsRoot $SkinsRoot)
        if ($records.Count -eq 0) { throw 'No .ini files were found in that folder.' }
        try {
            Add-WidgetPackRecords $records
        } catch {
            Remove-WidgetPackInstalls $records
            throw
        }
        Set-Status "Imported widget pack: $($records[0].name)"
        Update-PackBox
    } catch {
        Set-Status ('Widget import failed: ' + $_.Exception.Message)
    }
}

function Download-WidgetPack {
    Add-Type -AssemblyName Microsoft.VisualBasic
    if ($script:widgetDownload) {
        Set-Status 'A widget pack download is already running'
        return
    }
    $url = [Microsoft.VisualBasic.Interaction]::InputBox('Paste a direct link to a Rainmeter .zip or skin archive:', 'Download widget pack', '')
    if (-not $url) { return }
    $url = $url.Trim()
    if ($url -notmatch '^https://') {
        Set-Status 'That link must start with https://'
        return
    }
    $file = Join-Path ([System.IO.Path]::GetTempPath()) ('teshii-pack-' + [guid]::NewGuid().ToString('N') + '.zip')
    $label = [System.IO.Path]::GetFileNameWithoutExtension(([Uri]$url).AbsolutePath)
    if (-not $label) { $label = 'Downloaded Pack' }
    try {
        $job = Start-Job -ScriptBlock {
            param($u, $f)
            $ErrorActionPreference = 'Stop'
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $u -OutFile $f -UseBasicParsing -TimeoutSec 90
            if (-not (Test-Path -LiteralPath $f)) { throw 'download produced no file' }
            return (Get-Item -LiteralPath $f).Length
        } -ArgumentList $url, $file
        $script:widgetDownload = [pscustomobject]@{
            Job     = $job
            File    = $file
            Label   = $label
            Url     = $url
            Started = Get-Date
        }
        Set-Status 'Downloading widget pack in the background...'
    } catch {
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        Set-Status ('Could not start the widget download: ' + $_.Exception.Message)
    }
}

function Complete-WidgetDownload {
    if (-not $script:widgetDownload) { return }
    $download = $script:widgetDownload
    $job = $download.Job
    if (-not $job) { $script:widgetDownload = $null; return }
    if ($job.State -notin @('Completed', 'Failed', 'Stopped')) {
        if (((Get-Date) - $download.Started).TotalMinutes -ge 5) {
            Stop-Job $job -ErrorAction SilentlyContinue
            $script:widgetDownload = $null
            Remove-Job $job -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $download.File -Force -ErrorAction SilentlyContinue
            Set-Status 'Widget download timed out after 5 minutes'
        }
        return
    }

    try {
        $output = Receive-Job $job 2>&1 | Out-String
        if ($job.State -ne 'Completed') {
            throw ("download did not complete ({0}) {1}" -f $job.State, $output.Trim())
        }
        if (-not (Test-Path -LiteralPath $download.File)) { throw 'download produced no file' }
        if ((Get-Item -LiteralPath $download.File).Length -lt 64) { throw 'downloaded file is empty or truncated' }
        $added = @(Install-WidgetArchive $download.File $download.Label)
        if ($added.Count -gt 0) {
            if (Get-Command Update-PackBox -ErrorAction SilentlyContinue) { Update-PackBox }
            if ($PackStatus) { $PackStatus.Text = "downloaded $($added.Count) pack(s) - pick one and press LOAD" }
            Set-Status "Downloaded $($added.Count) widget pack(s). Pick one in the pack list and press LOAD."
        } else {
            if ($PackStatus) { $PackStatus.Text = 'download finished, but no widget .ini files were found' }
            Set-Status 'Download finished, but no .ini files were found in the archive'
        }
    } catch {
        if ($PackStatus) { $PackStatus.Text = 'download failed - see the status bar' }
        Set-Status ('Widget download failed: ' + $_.Exception.Message)
    } finally {
        Remove-Job $job -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $download.File -Force -ErrorAction SilentlyContinue
        $script:widgetDownload = $null
    }
}

function Load-WidgetPack($pack) {
    if (-not $pack) { return $false }
    $iniPath = Join-Path (Join-Path $SkinsRoot $pack.folder) $pack.ini
    if (-not (Test-Path -LiteralPath $iniPath)) {
        Set-Status 'That pack folder is missing'
        if ($PackStatus) { $PackStatus.Text = 'pack folder is missing' }
        return $false
    }
    $trust = Get-TeshiiWidgetPackTrust -Pack $pack -SkinsRoot $SkinsRoot
    if (-not $trust.Allowed) {
        Set-Status ('Blocked widget pack: ' + $trust.Message)
        if ($PackStatus) { $PackStatus.Text = $trust.Message }
        return $false
    }
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
        Invoke-RainmeterCommand @('!ActivateConfig', $pack.folder, $pack.ini) | Out-Null
    } else {
        $ini = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
        try { Set-IniSectionValues $ini $pack.folder ([ordered]@{ Active = 1 }) } catch {
            Set-Status ('Could not enable that pack in Rainmeter.ini: ' + $_.Exception.Message)
            return $false
        }
    }
    Set-Status "Loaded widget pack: $($pack.name)"
    return $true
}

function Get-AllWidgetPacks {
    $packs = @(Get-WidgetPacks)
    $catalogFolders = @($script:WidgetCatalog | ForEach-Object { [string]$_.folder })
    foreach ($p in $packs) {
        if ($catalogFolders -contains [string]$p.folder) {
            # A registry entry that points at a bundled skin is still bundled:
            # the installer owns those files, and their commands are first-party.
            $p.builtin = $true
            $p.trusted = $true
            $p.trustHash = ''
            $p.risk = 'Trusted'
        }
    }
    foreach ($w in $script:WidgetCatalog) {
        $hit = $packs | Where-Object { $_.folder -eq $w.folder } | Select-Object -First 1
        if (-not $hit) {
            $packs += [pscustomobject]@{
                name          = "$($w.group) · $($w.name)"
                folder        = $w.folder
                ini           = $w.ini
                installFolder = ''
                builtin       = $true
                trusted       = $true
                trustHash     = ''
                risk          = 'Trusted'
                findings      = @()
                source        = 'bundled'
                importedAt    = ''
                reviewedAt    = ''
            }
        }
    }
    return @($packs)
}

function Get-SelectedWidgetPack {
    if (-not $PackBox) { return $null }
    $name = [string]$PackBox.SelectedItem
    if (-not $name) { return $null }
    return Get-AllWidgetPacks | Where-Object { $_.name -eq $name } | Select-Object -First 1
}

function Update-PackStatus {
    if (-not $PackStatus) { return }
    $pack = Get-SelectedWidgetPack
    if (-not $pack) { $PackStatus.Text = 'pick a pack first'; return }
    $trust = Get-TeshiiWidgetPackTrust -Pack $pack -SkinsRoot $SkinsRoot
    if ($trust.Status -eq 'untrusted' -or $trust.Status -eq 'changed') {
        $risk = if ($pack.risk -and $pack.risk -ne 'Unknown') { " ($($pack.risk) risk)" } else { '' }
        $PackStatus.Text = "needs review$risk - $($trust.Message)"
    } elseif ($trust.Status -eq 'builtin') {
        $PackStatus.Text = 'bundled Teshii pack - ready'
    } elseif ($trust.Status -eq 'trusted') {
        $PackStatus.Text = 'trusted pack - ready to load'
    } elseif ($trust.Status -eq 'safe') {
        $PackStatus.Text = 'safe declarative pack - ready to load'
    } else {
        $PackStatus.Text = $trust.Message
    }
}

function Trust-WidgetPack {
    $pack = Get-SelectedWidgetPack
    if (-not $pack) { Set-Status 'Pick a pack first'; return }
    if ($pack.builtin) { Set-Status 'Bundled Teshii packs are already trusted'; return }
    $trust = Get-TeshiiWidgetPackTrust -Pack $pack -SkinsRoot $SkinsRoot
    if ($trust.Status -eq 'safe') {
        Set-Status 'That pack is already safe: it contains no command execution'
        return
    }

    $findings = @($trust.Findings)
    $sample = @($findings | Select-Object -First 6 | ForEach-Object {
        "  $($_.Severity): $($_.Rule)  $($_.File):$($_.Line)"
    }) -join "`n"
    if (-not $sample) { $sample = '  (no individual findings were returned)' }
    $message = "This Rainmeter pack contains commands, scripts or plugins that can run programs on your PC.`n`n" +
        $sample + "`n`nOnly trust it if you obtained it from a source you trust. Trusting does not load it; you still press LOAD afterwards.`n`nTrust this pack?"
    $answer = [System.Windows.MessageBox]::Show($message, 'Review widget pack', [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }

    $path = Join-Path $SkinsRoot $pack.folder
    $hash = Get-TeshiiDirectoryHash -Path $path
    if (-not $hash) { Set-Status 'The pack folder could not be hashed'; return }

    $list = @(Get-WidgetPacks)
    $hit = $list | Where-Object { $_.folder -eq $pack.folder } | Select-Object -First 1
    if (-not $hit) { Set-Status 'That pack is not in the imported registry'; return }
    $hit.trusted = $true
    $hit.trustHash = $hash
    $hit.reviewedAt = (Get-Date).ToString('s')
    try { Save-WidgetPacks $list } catch {
        Set-Status ('Could not save widget trust: ' + $_.Exception.Message)
        return
    }
    Set-Status "Trusted widget pack: $($pack.name) - review recorded. Press LOAD to enable it."
    Update-PackStatus
}

function Update-PackBox {
    if (-not $PackBox) { return }
    $keep = [string]$PackBox.SelectedItem
    $PackBox.Items.Clear()
    foreach ($p in Get-AllWidgetPacks) { [void]$PackBox.Items.Add([string]$p.name) }
    if ($keep -and $PackBox.Items.Contains($keep)) { $PackBox.SelectedItem = $keep }
    elseif ($PackBox.Items.Count -gt 0) { $PackBox.SelectedIndex = 0 }
    Update-PackStatus
}

$script:WgStyleButtons = @{}
$script:WgChecks = @{}

function Update-WidgetPage {
    if (-not $WgStylePanel) { return }
    $s = $script:WidgetApp
    foreach ($k in $script:WgStyleButtons.Keys) {
        $b = $script:WgStyleButtons[$k]
        if ($k -eq [string]$s.style) {
            $b.Background = New-Brush '#2A0F16'
            $b.BorderBrush = New-Brush '#E0192B'
            $b.Foreground = New-Brush '#FFF2EF'
        } else {
            $b.Background = New-Brush '#110D11'
            $b.BorderBrush = New-Brush '#2B1B20'
            $b.Foreground = New-Brush '#9C918D'
        }
    }
    foreach ($k in $script:WgChecks.Keys) {
        $cb = $script:WgChecks[$k]
        $cb.IsChecked = (@($s.enabled) -contains $k)
    }
    $clockModes = @('24h', '12h', '24s', '12s')
    $ci = [array]::IndexOf($clockModes, [string]$s.clockFormat)
    $WgClockFmt.SelectedIndex = if ($ci -ge 0) { $ci } else { 0 }
    $dateModes = @('long', 'short', 'iso')
    $di = [array]::IndexOf($dateModes, [string]$s.dateFormat)
    $WgDateFmt.SelectedIndex = if ($di -ge 0) { $di } else { 0 }
    $WgDrive1.Text = [string]$s.systemDrive
    $WgDrive2.Text = [string]$s.dataDrive
    $WgCountTarget.Text = [string]$s.countdownTarget
    $WgCountLabel.Text = [string]$s.countdownLabel
    $WgNotes.Text = [string]$s.notes
    try { $WgFontUI.SelectedItem = [string]$s.fontUI } catch { }
    try { $WgFontDisplay.SelectedItem = [string]$s.fontDisplay } catch { }
    try { $WgCorner.Value = [double]$s.corner } catch { }
    try { $WgOpacity.Value = [double]$s.opacity } catch { }
    $WgCornerVal.Text = [string][int]$WgCorner.Value
    $WgOpacityVal.Text = [string][int]$WgOpacity.Value
    $packNames = @()
    foreach ($p in Get-AllWidgetPacks) { $packNames += [string]$p.name }
    $keep = [string]$PackBox.SelectedItem
    $PackBox.Items.Clear()
    foreach ($n in $packNames) { [void]$PackBox.Items.Add($n) }
    if ($keep -and $PackBox.Items.Contains($keep)) { $PackBox.SelectedItem = $keep }
    elseif ($PackBox.Items.Count -gt 0) { $PackBox.SelectedIndex = 0 }
    $on = @($s.enabled).Count
    $WidgetNow.Text = "$on of $($script:WidgetCatalog.Count) widgets on  ·  style: $($s.style)  ·  palette: $($script:App.theme)"
}

function Save-WidgetUiOptions {
    $s = $script:WidgetApp
    $clockModes = @('24h', '12h', '24s', '12s')
    $dateModes = @('long', 'short', 'iso')
    $s.clockFormat = $clockModes[[Math]::Max(0, [int]$WgClockFmt.SelectedIndex)]
    $s.dateFormat = $dateModes[[Math]::Max(0, [int]$WgDateFmt.SelectedIndex)]
    $s.systemDrive = if ($WgDrive1.Text.Trim() -match '^[A-Za-z]:$') { $WgDrive1.Text.Trim().ToUpperInvariant() } else { 'C:' }
    $s.dataDrive = if ($WgDrive2.Text.Trim() -match '^[A-Za-z]:$') { $WgDrive2.Text.Trim().ToUpperInvariant() } else { 'D:' }
    $target = $WgCountTarget.Text.Trim()
    try { [void][datetime]::ParseExact($target, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture); $s.countdownTarget = $target }
    catch { $s.countdownTarget = '2027-01-01' }
    $s.countdownLabel = if ($WgCountLabel.Text.Trim()) { $WgCountLabel.Text.Trim() } else { 'Countdown' }
    $s.notes = [string]$WgNotes.Text
    if ($WgFontUI.SelectedItem) { $s.fontUI = [string]$WgFontUI.SelectedItem }
    if ($WgFontDisplay.SelectedItem) { $s.fontDisplay = [string]$WgFontDisplay.SelectedItem }
    $s.corner = [int]$WgCorner.Value
    $s.opacity = [int]$WgOpacity.Value
    Save-WidgetSettings
    Write-WidgetOptions
    Apply-WidgetTheme $script:App.theme
    Update-WidgetPage
    Set-Status 'Widget options applied - Rainmeter refreshed'
}

function Apply-WidgetStyle([string]$key) {
    if (-not $script:WidgetStyles.Contains($key)) { return }
    $st = $script:WidgetStyles[$key]
    $s = $script:WidgetApp
    $s.style = $key
    $s.corner = $st.corner
    $s.opacity = $st.opacity
    $s.hideTags = $st.hideTags
    $s.hideAccent = $st.hideAccent
    $s.fontUI = $st.fontUI
    $s.fontDisplay = $st.fontDisplay
    Save-WidgetSettings
    Write-WidgetOptions
    Apply-WidgetTheme $script:App.theme
    Update-WidgetPage
    Set-Status "Widget style: $($st.label)"
}

# ============================================================
#  WIDGET THEMES
# ============================================================
$WidgetThemes = [ordered]@{
    Crimson = @{ red = '230,28,28,255'; gold = '233,190,110,255'; line = '230,28,28,130'; panel = '26,7,9,188';   dot = '#E61C1C'; cursor = 'Gold';    text = '247,244,241,246'; dim = '238,230,224,155'; muted = '238,230,224,110'; track = '255,255,255,22' }
    Frost   = @{ red = '56,189,248,255'; gold = '216,240,255,255'; line = '56,189,248,130'; panel = '7,18,28,188';  dot = '#38BDF8'; cursor = 'Frost';   text = '240,248,255,246'; dim = '210,230,245,155'; muted = '190,215,232,110'; track = '255,255,255,22' }
    Violet  = @{ red = '168,85,247,255'; gold = '240,200,255,255'; line = '168,85,247,130'; panel = '18,9,27,188';  dot = '#A855F7'; cursor = 'Violet';  text = '248,242,255,246'; dim = '225,205,245,155'; muted = '205,185,225,110'; track = '255,255,255,22' }
    Ember   = @{ red = '255,110,40,255'; gold = '255,205,140,255'; line = '255,110,40,130'; panel = '26,12,7,188';  dot = '#FF6E28'; cursor = 'Ember';   text = '255,246,238,246'; dim = '240,220,200,155'; muted = '225,200,175,110'; track = '255,255,255,22' }
    Mono    = @{ red = '236,236,236,255'; gold = '176,176,176,255'; line = '236,236,236,120'; panel = '17,17,17,190'; dot = '#D7D7D7'; cursor = 'Mono';    text = '245,245,245,246'; dim = '205,205,205,155'; muted = '160,160,160,110'; track = '255,255,255,22' }
    Paper   = @{ red = '122,92,60,255'; gold = '72,52,34,255'; line = '122,92,60,80'; panel = '247,243,235,238'; dot = '#7A5C3C'; cursor = 'Gold';    text = '38,32,27,246';  dim = '80,70,55,170';   muted = '110,95,75,135';   track = '60,45,30,28' }
    Wallpaper = @{ red = '56,189,248,255'; gold = '216,240,255,255'; line = '56,189,248,130'; panel = '7,18,28,188'; dot = '#38BDF8'; cursor = 'Wallpaper'; text = '240,248,255,246'; dim = '210,230,245,155'; muted = '190,215,232,110'; track = '255,255,255,22' }
    Custom    = @{ red = '168,85,247,255'; gold = '240,200,255,255'; line = '168,85,247,130'; panel = '18,9,27,188'; dot = '#A855F7'; cursor = 'Violet'; text = '248,242,255,246'; dim = '225,205,245,155'; muted = '205,185,225,110'; track = '255,255,255,22' }
}

function Apply-WidgetTheme([string]$name) {
    if (-not $WidgetThemes.Contains($name)) { return }
    if ($name -eq 'Wallpaper') { Update-WallpaperTheme $null }
    $t = $WidgetThemes[$name]
    $gp = $t.gold -split ','
    $goldSoft = "$($gp[0]),$($gp[1]),$($gp[2]),45"
    $pp = $t.panel -split ','
    $panelAlpha = [int]$pp[3]
    if ($script:WidgetApp) {
        try { $panelAlpha = [int][Math]::Min(255, [Math]::Max(18, [Math]::Round([double]$script:WidgetApp.opacity * 2.55))) } catch { }
    }
    $panelRgba = "$($pp[0]),$($pp[1]),$($pp[2]),$panelAlpha"
    $inc = @"
; theme=$name
; written by Teshii Studio

[Variables]
PanelBg=$panelRgba
PanelLine=$($t.line)
Red=$($t.red)
Gold=$($t.gold)
GoldSoft=$goldSoft
Text=$($t.text)
Dim=$($t.dim)
Muted=$($t.muted)
Track=$($t.track)
"@
    try {
        Write-Utf8FileAtomic -Path $PaletteFile -Content $inc
    } catch {
        Set-Status ('Widget theme file could not be written: ' + $_.Exception.Message)
        return
    }
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
        Invoke-RainmeterCommand @('!RefreshApp') | Out-Null
    }
    $script:App.theme = $name
    if ($name -eq 'Custom') {
        try {
            $cr = $t.red -split ','
            $cg = $t.gold -split ','
            $cp = $t.panel -split ','
            $script:App.customPalette = [pscustomobject]@{
                red   = "$($cr[0]),$($cr[1]),$($cr[2]),255"
                gold  = "$($cg[0]),$($cg[1]),$($cg[2]),255"
                panel = "$($cp[0]),$($cp[1]),$($cp[2]),$($cp[3])"
            }
        } catch { }
    }
    Save-Settings
    if ($script:AutoCursor -and $script:AutoCursor.IsChecked) {
        Set-CursorPreset $t.cursor
    }
    if ($StartAccentChk -and $StartAccentChk.IsChecked) {
        Set-StartAccent $name
    }
    if ($script:App.autoCrosshair) {
        Set-CrosshairColor $t.dot
    }
    if ($CursorDrawCanvas) { Update-CursorEditor }
    Update-ThemeButtons
    Set-Status "Widget theme: $name"
}

function ConvertTo-HslTriplet([int]$R, [int]$G, [int]$B) {
    $rf = $R / 255.0; $gf = $G / 255.0; $bf = $B / 255.0
    $max = [Math]::Max($rf, [Math]::Max($gf, $bf))
    $min = [Math]::Min($rf, [Math]::Min($gf, $bf))
    $l = ($max + $min) / 2
    $h = 0.0; $s = 0.0
    if ($max -ne $min) {
        $d = $max - $min
        if ($l -gt 0.5) { $s = $d / (2.0 - $max - $min) } else { $s = $d / ($max + $min) }
        if ($max -eq $rf) {
            $h = ($gf - $bf) / $d
            if ($gf -lt $bf) { $h += 6.0 }
        } elseif ($max -eq $gf) {
            $h = (($bf - $rf) / $d) + 2.0
        } else {
            $h = (($rf - $gf) / $d) + 4.0
        }
        $h = $h / 6.0
    }
    return @($h, $s, $l)
}

function Get-HslChannel([double]$p, [double]$q, [double]$t) {
    if ($t -lt 0) { $t += 1.0 }
    if ($t -gt 1) { $t -= 1.0 }
    if ($t -lt (1.0 / 6.0)) { return $p + ($q - $p) * 6.0 * $t }
    if ($t -lt 0.5) { return $q }
    if ($t -lt (2.0 / 3.0)) { return $p + ($q - $p) * ((2.0 / 3.0) - $t) * 6.0 }
    return $p
}

function ConvertFrom-HslTriplet([double]$H, [double]$S, [double]$L) {
    if ($S -le 0.001) {
        $v = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, $L)) * 255)
        return @($v, $v, $v)
    }
    $q = if ($L -lt 0.5) { $L * (1.0 + $S) } else { $L + $S - ($L * $S) }
    $p = 2.0 * $L - $q
    $r = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q ($H + (1.0 / 3.0))))) * 255)
    $g = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q $H))) * 255)
    $b = [int][Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, (Get-HslChannel $p $q ($H - (1.0 / 3.0))))) * 255)
    return @($r, $g, $b)
}

function Get-ImagePalette([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        Add-Type -AssemblyName System.Drawing
        $bmp = [System.Drawing.Bitmap]::FromFile($Path)
        $stepX = [Math]::Max(1, [int]($bmp.Width / 120))
        $stepY = [Math]::Max(1, [int]($bmp.Height / 120))
        $buckets = @{}
        $allR = 0.0; $allG = 0.0; $allB = 0.0; $allN = 0
        for ($y = 0; $y -lt $bmp.Height; $y += $stepY) {
            for ($x = 0; $x -lt $bmp.Width; $x += $stepX) {
                $px = $bmp.GetPixel($x, $y)
                $lum = 0.299 * $px.R + 0.587 * $px.G + 0.114 * $px.B
                if ($lum -lt 26 -or $lum -gt 244) { continue }
                $allR += $px.R; $allG += $px.G; $allB += $px.B; $allN++
                $max = [Math]::Max($px.R, [Math]::Max($px.G, $px.B))
                $min = [Math]::Min($px.R, [Math]::Min($px.G, $px.B))
                $sat = if ($max -gt 0) { ($max - $min) / [double]$max } else { 0.0 }
                if ($sat -lt 0.16) { continue }
                $key = ('{0},{1},{2}' -f [int]($px.R / 16), [int]($px.G / 16), [int]($px.B / 16))
                if (-not $buckets.ContainsKey($key)) {
                    $buckets[$key] = @{ n = 0; r = 0.0; g = 0.0; b = 0.0; s = 0.0; l = 0.0 }
                }
                $b = $buckets[$key]
                $b.n++; $b.r += $px.R; $b.g += $px.G; $b.b += $px.B; $b.s += $sat; $b.l += $lum
            }
        }
        $bmp.Dispose()

        if ($buckets.Count -eq 0) {
            if ($allN -lt 8) { return $null }
            $gray = [int][Math]::Round((0.299 * $allR + 0.587 * $allG + 0.114 * $allB) / $allN)
            $gray = [Math]::Max(130, [Math]::Min(232, $gray))
            return [pscustomobject]@{
                Accent = @($gray, $gray, $gray)
                Gold   = @(245, 245, 245)
                Panel  = @(13, 14, 17)
                Hex    = ('#{0:X2}{1:X2}{2:X2}' -f $gray, $gray, $gray)
            }
        }

        $best = $null; $bestScore = -1.0
        foreach ($k in $buckets.Keys) {
            $b = $buckets[$k]
            $avgSat = $b.s / $b.n
            $avgLum = $b.l / $b.n
            $score = $b.n * (0.35 + $avgSat * 1.8) * (0.58 + ($avgLum / 255.0) * 0.62)
            if ($score -gt $bestScore) { $bestScore = $score; $best = $b }
        }
        $r = [int][Math]::Round($best.r / $best.n)
        $g = [int][Math]::Round($best.g / $best.n)
        $b2 = [int][Math]::Round($best.b / $best.n)
        $hsl = ConvertTo-HslTriplet $r $g $b2
        $h = $hsl[0]
        $s = [Math]::Min(0.92, [Math]::Max(0.45, ($hsl[1] * 1.15) + 0.08))
        $l = [Math]::Min(0.67, [Math]::Max(0.50, ($hsl[2] * 0.90) + 0.10))
        $accent = ConvertFrom-HslTriplet $h $s $l
        $gold = ConvertFrom-HslTriplet $h ([Math]::Max(0.18, $s * 0.52)) 0.83
        $panel = ConvertFrom-HslTriplet $h ([Math]::Min(0.55, [Math]::Max(0.26, $s * 0.58))) 0.062
        return [pscustomobject]@{
            Accent = $accent
            Gold   = $gold
            Panel  = $panel
            Hex    = ('#{0:X2}{1:X2}{2:X2}' -f $accent[0], $accent[1], $accent[2])
        }
    } catch { return $null }
}

function Get-WallpaperSourcePath {
    $last = Join-Path $Root 'last-applied.json'
    if (Test-Path -LiteralPath $last) {
        try {
            $j = Get-Content -LiteralPath $last -Raw | ConvertFrom-Json
            $lib = [string]$j.library
            if ($lib -and (Test-Path -LiteralPath $lib)) {
                foreach ($n in @('thumbnail.jpg', 'thumbnail.png', 'thumbnail.jpeg')) {
                    $p = Join-Path $lib $n
                    if (Test-Path -LiteralPath $p) { return $p }
                }
                $infoF = Join-Path $lib 'LivelyInfo.json'
                if (Test-Path -LiteralPath $infoF) {
                    try {
                        $info = Get-Content -LiteralPath $infoF -Raw | ConvertFrom-Json
                        $thumb = [string]$info.Thumbnail
                        if ($thumb) {
                            $p = Join-Path $lib $thumb
                            if (Test-Path -LiteralPath $p) { return $p }
                        }
                    } catch { }
                }
            }
        } catch { }
    }
    try {
        $desk = Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction Stop
        $wall = [Environment]::ExpandEnvironmentVariables([string]$desk.Wallpaper)
        if ($wall -and (Test-Path -LiteralPath $wall) -and $wall -notmatch '\.(mp4|webm|mkv|html?)$') { return $wall }
    } catch { }
    if (Test-Path -LiteralPath $OldWall) { return $OldWall }
    return $null
}

function Get-WallpaperPalette([string]$Path = '') {
    $saveF = Join-Path $Root 'wallpaper-palette.json'
    $saved = $null
    if (Test-Path -LiteralPath $saveF) {
        try { $saved = Get-Content -LiteralPath $saveF -Raw | ConvertFrom-Json } catch { }
    }
    $src = $Path
    if (-not $src) { $src = Get-WallpaperSourcePath }
    if ($src -and (Test-Path -LiteralPath $src)) {
        try { $stamp = (Get-Item -LiteralPath $src).LastWriteTimeUtc.Ticks } catch { $stamp = 0 }
        if ($saved -and [string]$saved.source -eq $src -and [string]$saved.stamp -eq [string]$stamp -and $saved.accent) {
            return [pscustomobject]@{
                Accent = @([int]$saved.accent[0], [int]$saved.accent[1], [int]$saved.accent[2])
                Gold   = @([int]$saved.gold[0], [int]$saved.gold[1], [int]$saved.gold[2])
                Panel  = @([int]$saved.panel[0], [int]$saved.panel[1], [int]$saved.panel[2])
                Hex    = [string]$saved.hex
                Source = $src
            }
        }
        $pal = Get-ImagePalette $src
        if ($pal) {
            $obj = [ordered]@{
                source = $src
                stamp  = [string]$stamp
                accent = @($pal.Accent)
                gold   = @($pal.Gold)
                panel  = @($pal.Panel)
                hex    = $pal.Hex
            }
            try {
                Write-JsonFileAtomic -Path $saveF -Data $obj -Depth 4
            } catch {
                if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
                    Set-Status ('Wallpaper palette cache could not be saved: ' + $_.Exception.Message)
                }
            }
            $pal | Add-Member -NotePropertyName Source -NotePropertyValue $src -Force
            return $pal
        }
    }
    if ($saved -and $saved.accent) {
        return [pscustomobject]@{
            Accent = @([int]$saved.accent[0], [int]$saved.accent[1], [int]$saved.accent[2])
            Gold   = @([int]$saved.gold[0], [int]$saved.gold[1], [int]$saved.gold[2])
            Panel  = @([int]$saved.panel[0], [int]$saved.panel[1], [int]$saved.panel[2])
            Hex    = [string]$saved.hex
            Source = [string]$saved.source
        }
    }
    return [pscustomobject]@{
        Accent = @(56, 189, 248)
        Gold   = @(216, 240, 255)
        Panel  = @(7, 18, 28)
        Hex    = '#38BDF8'
        Source = ''
    }
}

function Update-WallpaperTheme([string]$Path) {
    $p = Get-WallpaperPalette $Path
    $a = @($p.Accent); $g = @($p.Gold); $pn = @($p.Panel)
    $hex = if ($p.Hex -match '^#[0-9A-Fa-f]{6}$') { [string]$p.Hex } else { ('#{0:X2}{1:X2}{2:X2}' -f $a[0], $a[1], $a[2]) }
    $WidgetThemes['Wallpaper'] = @{
        red   = "$($a[0]),$($a[1]),$($a[2]),255"
        gold  = "$($g[0]),$($g[1]),$($g[2]),255"
        line  = "$($a[0]),$($a[1]),$($a[2]),130"
        panel = "$($pn[0]),$($pn[1]),$($pn[2]),188"
        dot   = $hex
        cursor = 'Wallpaper'
        text  = '245,247,250,246'
        dim   = '220,226,232,160'
        muted = '190,198,206,115'
        track = '255,255,255,24'
    }
    try {
        $script:App.customPalette = [pscustomobject]@{
            red   = "$($a[0]),$($a[1]),$($a[2]),255"
            gold  = "$($g[0]),$($g[1]),$($g[2]),255"
            panel = "$($pn[0]),$($pn[1]),$($pn[2]),188"
        }
        Save-Settings
    } catch { }
}

function Set-CustomTheme([string]$Hex) {
    if ($Hex -notmatch '^#[0-9A-Fa-f]{6}$') { return }
    $r = [Convert]::ToInt32($Hex.Substring(1, 2), 16)
    $g = [Convert]::ToInt32($Hex.Substring(3, 2), 16)
    $b = [Convert]::ToInt32($Hex.Substring(5, 2), 16)
    $hsl = ConvertTo-HslTriplet $r $g $b
    $h = $hsl[0]
    $s = [Math]::Min(0.92, [Math]::Max(0.42, $hsl[1]))
    $l = [Math]::Min(0.66, [Math]::Max(0.50, $hsl[2]))
    $accent = ConvertFrom-HslTriplet $h $s $l
    $gold = ConvertFrom-HslTriplet $h ([Math]::Max(0.16, $s * 0.45)) 0.84
    $panel = ConvertFrom-HslTriplet $h ([Math]::Min(0.50, [Math]::Max(0.22, $s * 0.5))) 0.062
    $dot = ('#{0:X2}{1:X2}{2:X2}' -f $accent[0], $accent[1], $accent[2])
    $WidgetThemes['Custom'] = @{
        red   = "$($accent[0]),$($accent[1]),$($accent[2]),255"
        gold  = "$($gold[0]),$($gold[1]),$($gold[2]),255"
        line  = "$($accent[0]),$($accent[1]),$($accent[2]),130"
        panel = "$($panel[0]),$($panel[1]),$($panel[2]),188"
        dot   = $dot
        cursor = 'Violet'
        text  = '248,245,242,246'
        dim   = '225,218,212,160'
        muted = '196,188,182,115'
        track = '255,255,255,24'
    }
    $script:App.customPalette = [pscustomobject]@{
        red   = "$($accent[0]),$($accent[1]),$($accent[2]),255"
        gold  = "$($gold[0]),$($gold[1]),$($gold[2]),255"
        panel = "$($panel[0]),$($panel[1]),$($panel[2]),188"
    }
    Apply-WidgetTheme 'Custom'
    Set-Status "Custom palette applied: $dot (widgets, Start accent, crosshair)"
}

function Set-ThemeFromThumbnail([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return }
    try {
        Update-WallpaperTheme $path
        Apply-WidgetTheme 'Wallpaper'
        try { $script:LastPaletteCheck = "$path|" + (Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks } catch { }
        Set-Status "Full palette matched to wallpaper: $($WidgetThemes['Wallpaper'].dot)"
    } catch { }
}

# ============================================================
#  CURSORS
# ============================================================
function Get-CursorDir([string]$theme, [string]$shape) {
    if ($shape -and $shape -ne 'Classic') { return (Join-Path $CursorsDir "$theme $shape") }
    return (Join-Path $CursorsDir $theme)
}

function Ensure-WallpaperCursors {
    if (-not (Test-Path -LiteralPath $CursorBuilder)) { return }
    $t = $WidgetThemes['Wallpaper']
    if (-not $t) { Update-WallpaperTheme $null; $t = $WidgetThemes['Wallpaper'] }
    if (-not $t) { return }
    $outer = @($t.red -split ',')
    $inner = @($t.gold -split ',')
    $bg = @($t.panel -split ',')
    $innerRgb = "$($inner[0]),$($inner[1]),$($inner[2])"
    $outerRgb = "$($outer[0]),$($outer[1]),$($outer[2])"
    $bgRgb = "$($bg[0]),$($bg[1]),$($bg[2])"
    $sig = "$innerRgb|$outerRgb|$bgRgb"
    $dir = Join-Path $CursorsDir 'Wallpaper'
    $sigFile = Join-Path $dir 'palette.txt'
    $need = $true
    if (Test-Path -LiteralPath $sigFile) {
        try {
            $old = (Get-Content -LiteralPath $sigFile -Raw).Trim()
            if ($old -eq $sig -and (Test-Path -LiteralPath (Join-Path $dir 'Arrow.cur')) -and (Test-Path -LiteralPath (Join-Path $CursorsDir 'Wallpaper Dot\Arrow.cur'))) { $need = $false }
        } catch { }
    }
    if (-not $need) { return }
    Set-Status 'Building custom cursor tint from the wallpaper...'
    try {
        & $CursorBuilder -Name 'Wallpaper' -InnerRgb $innerRgb -OuterRgb $outerRgb -BgRgb $bgRgb -Shapes 'Classic,Dot,Ring,Cross,Blade' -Quiet | Out-Null
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Write-Utf8FileAtomic -Path $sigFile -Content $sig -NoBackup
    } catch {
        Set-Status ('Cursor tint build failed: ' + $_.Exception.Message)
    }
}

function Set-CursorPreset([string]$name) {
    $shape = [string]$script:App.cursorShape
    if (-not $shape) { $shape = 'Classic' }
    if ($name -eq 'Wallpaper') {
        Ensure-WallpaperCursors
    }
    $dir = Get-CursorDir $name $shape
    $arrow = Join-Path $dir 'Arrow.cur'
    $hand  = Join-Path $dir 'Hand.cur'
    if (-not (Test-Path -LiteralPath $arrow) -and $shape -ne 'Classic') {
        $shape = 'Classic'
        $dir = Get-CursorDir $name $shape
        $arrow = Join-Path $dir 'Arrow.cur'
        $hand  = Join-Path $dir 'Hand.cur'
    }
    if (-not (Test-Path -LiteralPath $arrow)) { Set-Status "Cursor preset missing: $name $shape"; return }
    $c = 'HKCU:\Control Panel\Cursors'
    Set-ItemProperty $c -Name Arrow -Value $arrow
    if (Test-Path -LiteralPath $hand) { Set-ItemProperty $c -Name Hand -Value $hand }
    $scheme = "Teshii $name"
    if ($shape -ne 'Classic') { $scheme = "Teshii $name $shape" }
    Set-ItemProperty $c -Name '(default)' -Value $scheme
    Set-ItemProperty $c -Name 'Scheme Source' -Value 1 -Type DWord
    $vals = Get-ItemProperty $c
    $order = 'Arrow','Help','AppStarting','Wait','Crosshair','IBeam','NWPen','No','SizeNS','SizeWE','SizeNWSE','SizeNESW','SizeAll','UpArrow','Hand'
    $list = ($order | ForEach-Object { $vals.$_ }) -join ','
    New-Item -Path "$c\Schemes" -Force | Out-Null
    Set-ItemProperty "$c\Schemes" -Name $scheme -Value $list
    [Ts.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null
    $script:App.cursor = $name
    $script:App.cursorShape = $shape
    Save-Settings
    Update-CursorButtons
    Update-ShapeButtons
    Update-CursorPreviews
    if ($SchemeBox) { Update-SchemeList }
    Set-Status "Cursor: $name · $shape"
}

function Restore-WindowsCursor {
    $reg = Join-Path $MavuikaRoot 'backup\cursors\cursors-backup.reg'
    if (Test-Path $reg) { reg.exe import $reg | Out-Null }
    [Ts.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null
    $script:App.cursor = ''
    Save-Settings
    Update-CursorButtons
    Set-Status 'Windows cursor restored'
}

function Import-CursorFile {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Pick a cursor (.cur / .ani)'
    $dlg.Filter = 'Cursor files|*.cur;*.ani|All files|*.*'
    if (-not $dlg.ShowDialog()) { return }
    $dir = Join-Path $CursorsDir 'Imported'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $ext = [System.IO.Path]::GetExtension($dlg.FileName)
    $dest = Join-Path $dir "Arrow$ext"
    Copy-Item $dlg.FileName $dest -Force
    $c = 'HKCU:\Control Panel\Cursors'
    Set-ItemProperty $c -Name Arrow -Value $dest
    Set-ItemProperty $c -Name '(default)' -Value 'Teshii Imported'
    Set-ItemProperty $c -Name 'Scheme Source' -Value 1 -Type DWord
    [Ts.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null
    $script:App.cursor = 'Imported'
    Save-Settings
    Set-Status 'Imported cursor applied'
}

$script:CursorRoles = @('Arrow','Help','AppStarting','Wait','Crosshair','IBeam','NWPen','No','SizeNS','SizeWE','SizeNWSE','SizeNESW','SizeAll','UpArrow','Hand')

function Update-SchemeList {
    if (-not $SchemeBox) { return }
    $keep = [string]$SchemeBox.SelectedItem
    $SchemeBox.Items.Clear()
    $SchemeBox.Items.Add('Original (backup)') | Out-Null
    try {
        $p = Get-ItemProperty 'HKCU:\Control Panel\Cursors\Schemes' -ErrorAction Stop
        $names = $p.PSObject.Properties |
            Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' -and $_.Value } |
            Select-Object -ExpandProperty Name
        foreach ($n in ($names | Sort-Object)) { $SchemeBox.Items.Add($n) | Out-Null }
    } catch { }
    $want = $keep
    if (-not $want -and $script:App.cursor) {
        $want = [string]$script:App.cursor
        $shape = [string]$script:App.cursorShape
        $scheme = "Teshii $want"
        if ($shape -and $shape -ne 'Classic') { $scheme = "Teshii $want $shape" }
        if ($SchemeBox.Items.Contains($scheme)) { $want = $scheme }
        elseif (-not $SchemeBox.Items.Contains($want)) {
            $alt = "Teshii $want"
            if ($SchemeBox.Items.Contains($alt)) { $want = $alt }
        }
    }
    if ($want -and $SchemeBox.Items.Contains($want)) { $SchemeBox.SelectedItem = $want }
    elseif ($SchemeBox.Items.Count -gt 0) { $SchemeBox.SelectedIndex = 0 }
}

function Apply-CursorScheme([string]$name) {
    if (-not $name) { return }
    if ($name -eq 'Original (backup)') { Restore-WindowsCursor; return }
    try {
        $raw = (Get-ItemProperty 'HKCU:\Control Panel\Cursors\Schemes' -ErrorAction Stop).$name
    } catch { $raw = $null }
    if (-not $raw) { Set-Status "Scheme not found: $name"; return }
    $parts = @($raw -split ',')
    $c = 'HKCU:\Control Panel\Cursors'
    $applied = 0
    for ($i = 0; $i -lt $script:CursorRoles.Count -and $i -lt $parts.Count; $i++) {
        $v = [Environment]::ExpandEnvironmentVariables(([string]$parts[$i]).Trim().Trim('"'))
        if ($v -and (Test-Path -LiteralPath $v)) {
            Set-ItemProperty $c -Name $script:CursorRoles[$i] -Value $v
            $applied++
        }
    }
    Set-ItemProperty $c -Name '(default)' -Value $name
    Set-ItemProperty $c -Name 'Scheme Source' -Value 1 -Type DWord
    [Ts.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null
    $script:App.cursor = $name
    if ($name -match '^Teshii (Gold|Frost|Violet|Ember|Mono|Paper|Wallpaper|Drawn)(?: (Classic|Dot|Ring|Cross|Blade))?$') {
        $script:App.cursor = $Matches[1]
        if ($Matches[2]) { $script:App.cursorShape = $Matches[2] }
        elseif ($Matches[1] -eq 'Drawn') { $script:App.cursorShape = 'Classic' }
    }
    Save-Settings
    Update-CursorButtons
    Update-ShapeButtons
    Update-CursorPreviews
    Update-SchemeList
    Set-Status "Cursor scheme applied: $name ($applied files)"
}

function Install-CursorPack {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Pick a folder containing .cur / .ani files'
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $files = @(Get-ChildItem -LiteralPath $dlg.SelectedPath -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.cur', '.ani' })
    if (-not $files.Count) {
        [System.Windows.MessageBox]::Show('No .cur or .ani files found in that folder.', 'Teshii Studio') | Out-Null
        return
    }

    $patterns = [ordered]@{
        Arrow       = 'arrow|default|normal|select'
        Hand        = 'hand|link|pointer'
        AppStarting = 'appstarting|appstart|working|background'
        Wait        = 'wait|busy|loading'
        Crosshair   = 'cross'
        IBeam       = 'ibeam|beam|text'
        NWPen       = 'nwpen|pen'
        No          = '^no$|unavailable|forbidden|notallowed|nodrop'
        SizeNS      = 'sizens|ns_|vert'
        SizeWE      = 'sizewe|we_|horiz'
        SizeNWSE    = 'sizenwse|nwse|dgn1'
        SizeNESW    = 'sizenesw|nesw|dgn2'
        SizeAll     = 'sizeall|move|fleur'
        UpArrow     = 'uparrow|alternate|alt'
        Help        = 'help|question'
    }

    $label = Split-Path $dlg.SelectedPath -Leaf
    $safe = ($label -replace '[^A-Za-z0-9 _-]', '').Trim()
    if (-not $safe) { $safe = 'Pack' }
    $destDir = Join-Path $CursorsDir "Imported\$safe"
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null

    $c = 'HKCU:\Control Panel\Cursors'
    $used = @{}
    $mapped = 0
    foreach ($role in $patterns.Keys) {
        $pat = $patterns[$role]
        $hit = $files | Where-Object {
            $_.BaseName -match $pat -and -not $used.ContainsKey($_.FullName)
        } | Select-Object -First 1
        if (-not $hit) { continue }
        $used[$hit.FullName] = $true
        $dest = Join-Path $destDir ($role + $hit.Extension)
        Copy-Item -LiteralPath $hit.FullName -Destination $dest -Force
        Set-ItemProperty $c -Name $role -Value $dest
        $mapped++
    }

    if ($mapped -eq 0) {
        [System.Windows.MessageBox]::Show('Could not match filenames to cursor roles. Rename files to include Arrow, Hand, IBeam, Wait, etc., then try again.', 'Teshii Studio') | Out-Null
        return
    }

    Set-ItemProperty $c -Name '(default)' -Value "Teshii $safe"
    Set-ItemProperty $c -Name 'Scheme Source' -Value 1 -Type DWord
    $vals = Get-ItemProperty $c
    $list = ($script:CursorRoles | ForEach-Object { $vals.$_ }) -join ','
    New-Item -Path "$c\Schemes" -Force | Out-Null
    Set-ItemProperty "$c\Schemes" -Name "Teshii $safe" -Value $list
    [Ts.Native]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 3) | Out-Null

    $script:App.cursor = "Teshii $safe"
    Save-Settings
    Update-CursorButtons
    Update-SchemeList
    Set-Status "Installed pack '$label' — $mapped cursor roles mapped."
}

# ============================================================
#  GAMING CROSSHAIR
# ============================================================
function Get-CrosshairSettings {
    $d = [ordered]@{
        style = 'Cross'; color = '#38BDF8'; size = 18; thickness = 2; gap = 6; opacity = 90; outline = $true
        pump = $true; pumpScale = 1.34
        drawBrush = 4; customSize = 120; drawing = @()
    }
    $loaded = Read-JsonFileWithRecovery -Path $CrosshairCfg
    if ($null -ne $loaded.Data) {
        $j = $loaded.Data
        foreach ($k in @($d.Keys)) {
            if ($null -ne $j.$k) { $d[$k] = $j.$k }
        }
    }
    if ($loaded.MainError) {
        $script:StartupWarnings += 'crosshair.json was unreadable; crosshair defaults were loaded.'
    }
    return $d
}

function Repair-FlattenedStroke($points) {
    # Older builds stored the first point as two scalars (x and y) instead of one pair.
    # The saved form then looked like (x,0), (y,0), (x,y)... - merge those back.
    $pts = @($points)
    if ($pts.Count -ge 3) {
        $p0 = @($pts[0])
        $p1 = @($pts[1])
        $p2 = @($pts[2])
        if ($p0.Count -ge 2 -and $p1.Count -ge 2 -and $p2.Count -ge 2 -and
            [Math]::Abs([double]$p0[1]) -lt 0.0001 -and [Math]::Abs([double]$p1[1]) -lt 0.0001 -and
            [Math]::Abs([double]$p2[0] - [double]$p0[0]) -lt 0.02 -and
            [Math]::Abs([double]$p2[1] - [double]$p1[0]) -lt 0.02) {
            $fixed = @()
            $fixed += ,@([double]$p0[0], [double]$p1[0])
            for ($i = 2; $i -lt $pts.Count; $i++) {
                $fixed += ,@([double]$pts[$i][0], [double]$pts[$i][1])
            }
            return ,$fixed
        }
    }
    return ,$pts
}

function Save-CrosshairSettings {
    $color = [string]$CrossColorBox.Text
    if ($color -notmatch '^#[0-9A-Fa-f]{6}$') {
        $color = '#38BDF8'
        $CrossColorBox.Text = $color
    }
    $strokesOut = @()
    if ($null -ne $script:CrossStrokes) {
        foreach ($st in @($script:CrossStrokes)) {
            $ptsOut = @()
            foreach ($p in @($st.points)) {
                $ptsOut += ,@([Math]::Round([double]$p[0], 4), [Math]::Round([double]$p[1], 4))
            }
            if ($ptsOut.Count) {
                $strokesOut += [pscustomobject]@{
                    points = $ptsOut
                    width  = [Math]::Round([double]$st.width, 4)
                }
            }
        }
    }
    if ($strokesOut.Count -eq 0 -and -not $script:CrossDrawingDirty) {
        # A settings-only save (theme color, overlay start) must never erase a saved drawing
        # that has not been loaded into memory yet. Recover it from the startup copy of the
        # config instead of re-reading the file, so a transient read error cannot blank it.
        foreach ($st in @($script:CrossCfg['drawing'])) {
            if ($null -eq $st) { continue }
            $ptsOut = @()
            foreach ($p in @($st.points)) {
                if ($null -eq $p) { continue }
                $ptsOut += ,@([Math]::Round([double]$p[0], 4), [Math]::Round([double]$p[1], 4))
            }
            if ($ptsOut.Count) { $ptsOut = Repair-FlattenedStroke $ptsOut }
            if ($ptsOut.Count) {
                $strokesOut += [pscustomobject]@{
                    points = $ptsOut
                    width  = [Math]::Round([double]$st.width, 4)
                }
            }
        }
        if ($strokesOut.Count) { $script:CrossStrokes = @($strokesOut) }
    }
    $style = [string]$CrossStyleBox.SelectedItem
    if (-not $style) { $style = 'Cross' }
    $drawBrush = $(if ($CrossBrush) { [int]$CrossBrush.Value } else { 4 })
    $customSize = $(if ($CrossCustomSize) { [int]$CrossCustomSize.Value } else { 120 })
    $s = [ordered]@{
        style      = $style
        color      = $color
        size       = [int]$CrossSize.Value
        thickness  = [int]$CrossThick.Value
        gap        = [int]$CrossGap.Value
        opacity    = [int]$CrossOpacity.Value
        outline    = [bool]$CrossOutline.IsChecked
        pump       = $(if ($CrossPumpChk) { [bool]$CrossPumpChk.IsChecked } else { $true })
        pumpScale  = $(if ($CrossPumpScale) { [Math]::Round([double]$CrossPumpScale.Value / 100.0, 2) } else { 1.34 })
        drawBrush  = $drawBrush
        customSize = $customSize
        drawing    = $strokesOut
    }
    try {
        Write-JsonFileAtomic -Path $CrosshairCfg -Data $s -Depth 8
        $script:CrossCfg = $s
        $script:CrossDrawingDirty = $false
    } catch {
        if ($CrossDrawStatus) { $CrossDrawStatus.Text = 'crosshair could not be saved: ' + $_.Exception.Message }
        if (Get-Command Set-Status -ErrorAction SilentlyContinue) {
            Set-Status ('Crosshair settings could not be saved: ' + $_.Exception.Message)
        }
    }
}

function Set-CrosshairColor([string]$hex) {
    if (-not $hex -or $hex -notmatch '^#[0-9A-Fa-f]{6}$') { return }
    if (-not $CrossColorBox) { return }
    if ([string]$CrossColorBox.Text -eq $hex) { return }
    $CrossColorBox.Text = $hex
    Save-CrosshairSettings
    if (Test-CrosshairRunning) { Show-Crosshair }
}

function Test-CrosshairRunning {
    if (-not (Test-Path -LiteralPath $CrosshairPid)) { return $false }
    try {
        $procId = [int]((Get-Content $CrosshairPid -Raw).Trim())
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue
        return [bool]($proc -and $proc.CommandLine -like '*Crosshair.ps1*')
    } catch { return $false }
}

function Stop-Crosshair {
    if (Test-Path -LiteralPath $CrosshairPid) {
        try {
            $procId = [int]((Get-Content $CrosshairPid -Raw).Trim())
            Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -like '*Crosshair.ps1*' } |
                ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        } catch { }
    }
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*Crosshair.ps1*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $CrosshairPid -Force -ErrorAction SilentlyContinue
}

function Show-Crosshair {
    if (-not (Test-Path -LiteralPath $CrosshairScript)) {
        Set-Status 'Crosshair.ps1 is missing'
        return
    }
    Save-CrosshairSettings
    Stop-Crosshair
    Start-Sleep -Milliseconds 350
    $argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $CrosshairScript + '"'
    $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -WindowStyle Hidden -PassThru
    Set-Content -LiteralPath $CrosshairPid -Value $p.Id -Encoding ASCII
    Start-Sleep -Milliseconds 800
    if ($p.HasExited) {
        Remove-Item -LiteralPath $CrosshairPid -Force -ErrorAction SilentlyContinue
        Set-Status 'Crosshair overlay failed to start - see Documents\Teshii\crosshair.log'
        Update-CrosshairStatus
        return
    }
    Set-Status 'Crosshair overlay on - Ctrl+Alt+X toggles it in-game'
    Update-CrosshairStatus
}

function Update-CrosshairStatus {
    if (-not $CrossStatus) { return }
    $on = Test-CrosshairRunning
    $CrossStatus.Text = if ($on) {
        'Overlay running. Ctrl+Alt+X hides/shows it, Ctrl+Alt+Q quits it. It is click-through.'
    } else {
        'Overlay off. Ctrl+Alt+X hides/shows it after you press SHOW CROSSHAIR.'
    }
    if ($BtnCrossShow) { $BtnCrossShow.Content = if ($on) { 'RESTART OVERLAY' } else { 'SHOW CROSSHAIR' } }
}

function Get-PreviewColor([string]$hex) {
    if ($hex -match '^#[0-9A-Fa-f]{6}$') {
        try { return [System.Windows.Media.ColorConverter]::ConvertFromString($hex) } catch { }
    }
    return [System.Windows.Media.Colors]::White
}

function Add-PreviewLine($canvas, [double]$x1, [double]$y1, [double]$x2, [double]$y2, $brush, [double]$thick) {
    $l = New-Object System.Windows.Shapes.Line
    $l.X1 = $x1; $l.Y1 = $y1; $l.X2 = $x2; $l.Y2 = $y2
    $l.Stroke = $brush
    $l.StrokeThickness = $thick
    $l.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
    $l.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
    $canvas.Children.Add($l) | Out-Null
}

function Add-PreviewEllipse($canvas, [double]$cx, [double]$cy, [double]$radius, $brush, [double]$thick, [bool]$fill) {
    $e = New-Object System.Windows.Shapes.Ellipse
    $e.Width = $radius * 2
    $e.Height = $radius * 2
    [System.Windows.Controls.Canvas]::SetLeft($e, $cx - $radius)
    [System.Windows.Controls.Canvas]::SetTop($e, $cy - $radius)
    $e.Stroke = $brush
    $e.StrokeThickness = $thick
    if ($fill) { $e.Fill = $brush } else { $e.Fill = $null }
    $canvas.Children.Add($e) | Out-Null
}

function Add-PreviewPolyline($canvas, $points, $brush, [double]$thick) {
    if ($null -eq $points -or $points.Count -lt 4) { return }
    $pl = New-Object System.Windows.Shapes.Polyline
    $pc = New-Object System.Windows.Media.PointCollection
    for ($i = 0; $i -lt $points.Count; $i += 2) {
        $pt = New-Object System.Windows.Point -ArgumentList ([double]$points[$i]), ([double]$points[$i + 1])
        $pc.Add($pt) | Out-Null
    }
    $pl.Points = $pc
    $pl.Stroke = $brush
    $pl.StrokeThickness = $thick
    $pl.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
    $pl.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
    $pl.StrokeLineJoin = [System.Windows.Media.PenLineJoin]::Round
    $canvas.Children.Add($pl) | Out-Null
}

function Add-DrawnCross($canvas, [double]$cx, [double]$cy, [double]$span, $brush, $outlineBrush, [bool]$withOutline) {
    if (-not $script:CrossStrokes -or -not $script:CrossStrokes.Count) { return }
    $passes = @()
    if ($withOutline) { $passes += @{ Brush = $outlineBrush; Extra = [Math]::Max(1.8, $span * 0.012) } }
    $passes += @{ Brush = $brush; Extra = 0.0 }
    $left = $cx - $span / 2
    $top = $cy - $span / 2
    foreach ($pass in $passes) {
        foreach ($st in @($script:CrossStrokes)) {
            $flat = @()
            foreach ($p in @($st.points)) {
                $flat += ,([double]$left + [double]$p[0] * $span)
                $flat += ,([double]$top + [double]$p[1] * $span)
            }
            $thick = [Math]::Max(1.0, [double]$st.width * $span) + [double]$pass.Extra
            if ($flat.Count -ge 4) {
                Add-PreviewPolyline $canvas $flat $pass.Brush $thick
            } elseif ($flat.Count -eq 2) {
                Add-PreviewEllipse $canvas $flat[0] $flat[1] ([Math]::Max(0.6, $thick / 2)) $pass.Brush 0 $true
            }
        }
    }
}

function Update-CrosshairPreview {
    if (-not $CrossPreview) { return }
    $CrossPreview.Children.Clear()
    $style = [string]$CrossStyleBox.SelectedItem
    if (-not $style) { $style = 'Cross' }
    $color = Get-PreviewColor ([string]$CrossColorBox.Text)
    $brush = New-Object System.Windows.Media.SolidColorBrush $color
    $brush.Freeze()
    $outline = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb(190, 0, 0, 0))
    $outline.Freeze()

    $cx = 115.0; $cy = 115.0
    $hasDrawing = [bool]($script:CrossStrokes -and $script:CrossStrokes.Count)

    if ($script:CrossDrawingMode) {
        $guide = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb(70, 200, 190, 186))
        $guide.Freeze()
        Add-PreviewLine $CrossPreview $cx 10 $cx 220 $guide 1
        Add-PreviewLine $CrossPreview 10 $cy 220 $cy $guide 1
        Add-PreviewEllipse $CrossPreview $cx $cy 2.2 $guide 0 $true
        if ($hasDrawing) { Add-DrawnCross $CrossPreview $cx $cy 230 $brush $outline ([bool]$CrossOutline.IsChecked) }
        $hint = New-Object System.Windows.Controls.TextBlock
        $hint.Text = 'DRAW WITH THE MOUSE'
        $hint.Foreground = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb(120, 255, 244, 240))
        $hint.FontSize = 8.5
        $hint.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($hint, 8)
        [System.Windows.Controls.Canvas]::SetTop($hint, 7)
        $CrossPreview.Children.Add($hint) | Out-Null
        $CrossPreview.Opacity = 1.0
        return
    }

    if ($style -eq 'Custom') {
        if ($hasDrawing) {
            $span = 120.0
            if ($CrossCustomSize) { $span = [double]$CrossCustomSize.Value }
            Add-DrawnCross $CrossPreview $cx $cy $span $brush $outline ([bool]$CrossOutline.IsChecked)
            $CrossPreview.Opacity = [double]$CrossOpacity.Value / 100
            return
        }
        $style = 'Cross'
    }

    $size = [double]$CrossSize.Value
    $gap = [double]$CrossGap.Value
    $thick = [double]$CrossThick.Value
    $passes = @()
    if ($CrossOutline.IsChecked) { $passes += @{ Brush = $outline; Thick = $thick + 2.4 } }
    $passes += @{ Brush = $brush; Thick = $thick }

    if ($style -eq 'Dot') {
        if ($CrossOutline.IsChecked) { Add-PreviewEllipse $CrossPreview $cx $cy ([Math]::Max(2.2, $thick + 1.2)) $outline 0 $true }
        Add-PreviewEllipse $CrossPreview $cx $cy ([Math]::Max(1.6, $thick)) $brush 0 $true
        $CrossPreview.Opacity = [double]$CrossOpacity.Value / 100
        return
    }

    foreach ($p in $passes) {
        $b = $p.Brush; $t = [double]$p.Thick
        switch ($style) {
            'Circle' {
                Add-PreviewEllipse $CrossPreview $cx $cy $size $b $t $false
            }
            'T' {
                Add-PreviewLine $CrossPreview ($cx - $gap) $cy ($cx - $gap - $size) $cy $b $t
                Add-PreviewLine $CrossPreview ($cx + $gap) $cy ($cx + $gap + $size) $cy $b $t
                Add-PreviewLine $CrossPreview $cx ($cy + $gap) $cx ($cy + $gap + $size) $b $t
            }
            'X' {
                $near = $gap / [Math]::Sqrt(2)
                $far = ($gap + $size) / [Math]::Sqrt(2)
                Add-PreviewLine $CrossPreview ($cx - $far) ($cy - $far) ($cx - $near) ($cy - $near) $b $t
                Add-PreviewLine $CrossPreview ($cx + $near) ($cy - $near) ($cx + $far) ($cy - $far) $b $t
                Add-PreviewLine $CrossPreview ($cx - $near) ($cy + $near) ($cx - $far) ($cy + $far) $b $t
                Add-PreviewLine $CrossPreview ($cx + $near) ($cy + $near) ($cx + $far) ($cy + $far) $b $t
            }
            default {
                Add-PreviewLine $CrossPreview ($cx - $gap) $cy ($cx - $gap - $size) $cy $b $t
                Add-PreviewLine $CrossPreview ($cx + $gap) $cy ($cx + $gap + $size) $cy $b $t
                Add-PreviewLine $CrossPreview $cx ($cy - $gap) $cx ($cy - $gap - $size) $b $t
                Add-PreviewLine $CrossPreview $cx ($cy + $gap) $cx ($cy + $gap + $size) $b $t
            }
        }
    }
    $CrossPreview.Opacity = [double]$CrossOpacity.Value / 100
}

# ============================================================
#  DRAWN CURSOR EDITOR
# ============================================================
function Get-ThemeHex([string]$rgba) {
    if ($rgba -match '^\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)') {
        return ('#{0:X2}{1:X2}{2:X2}' -f [int]$Matches[1], [int]$Matches[2], [int]$Matches[3])
    }
    return '#F7F4F1'
}

function Update-CursorHotspotText {
    if (-not $CurHotspotNow) { return }
    $hx = [int][Math]::Round([double]$script:CursorHotspot[0] * 64)
    $hy = [int][Math]::Round([double]$script:CursorHotspot[1] * 64)
    $CurHotspotNow.Text = "hotspot $hx,$hy  /  64x64 grid"
}

function Update-CursorEditor {
    if (-not $CursorDrawCanvas) { return }
    $c = $CursorDrawCanvas
    $c.Children.Clear()
    $grid = New-Brush '#151115'
    $major = New-Brush '#201619'
    for ($i = 0; $i -le 256; $i += 32) {
        $b = if ($i % 64 -eq 0) { $major } else { $grid }
        Add-PreviewLine $c $i 0 $i 256 $b 1
        Add-PreviewLine $c 0 $i 256 $i $b 1
    }

    $theme = $WidgetThemes[$script:App.theme]
    if (-not $theme) { $theme = $WidgetThemes['Crimson'] }
    $hex = if ($theme) { Get-ThemeHex ([string]$theme.red) } else { '#F7F4F1' }
    $brush = New-Brush $hex
    $outline = New-Brush '#CC04060A'
    $has = [bool]($script:CursorStrokes -and $script:CursorStrokes.Count)

    if ($has) {
        $passes = @(
            @{ Brush = $outline; Extra = [Math]::Max(2.0, 256 * 0.02) },
            @{ Brush = $brush; Extra = 0.0 }
        )
        foreach ($pass in $passes) {
            foreach ($st in @($script:CursorStrokes)) {
                $flat = @()
                foreach ($p in @($st.points)) {
                    $flat += ,([double]$p[0] * 256)
                    $flat += ,([double]$p[1] * 256)
                }
                $thick = [Math]::Max(1.0, [double]$st.width * 256) + [double]$pass.Extra
                if ($flat.Count -ge 4) { Add-PreviewPolyline $c $flat $pass.Brush $thick }
                elseif ($flat.Count -eq 2) { Add-PreviewEllipse $c $flat[0] $flat[1] ([Math]::Max(0.8, $thick / 2)) $pass.Brush 0 $true }
            }
        }
    } else {
        $hint = New-Object System.Windows.Controls.TextBlock
        $hint.Text = 'DRAW HERE'
        $hint.Foreground = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb(90, 255, 244, 240))
        $hint.FontSize = 10
        $hint.IsHitTestVisible = $false
        [System.Windows.Controls.Canvas]::SetLeft($hint, 10)
        [System.Windows.Controls.Canvas]::SetTop($hint, 9)
        $c.Children.Add($hint) | Out-Null
    }

    $hx = [double]$script:CursorHotspot[0] * 256
    $hy = [double]$script:CursorHotspot[1] * 256
    $hot = New-Brush '#FF4D4D'
    Add-PreviewEllipse $c $hx $hy 7 $hot 2 $false
    Add-PreviewLine $c ($hx - 11) $hy ($hx - 3) $hy $hot 1.5
    Add-PreviewLine $c ($hx + 3) $hy ($hx + 11) $hy $hot 1.5
    Add-PreviewLine $c $hx ($hy - 11) $hx ($hy - 3) $hot 1.5
    Add-PreviewLine $c $hx ($hy + 3) $hx ($hy + 11) $hot 1.5
}

# ============================================================
#  SYSTEM LOOK
# ============================================================
function Get-Look {
    $p = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue
    [pscustomobject]@{
        Dark        = ($p.AppsUseLightTheme -eq 0)
        Transparent = ($p.EnableTransparency -eq 1)
    }
}

function Apply-Look([bool]$dark, [bool]$transparent) {
    $p = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Set-ItemProperty $p -Name AppsUseLightTheme -Value $(if ($dark) { 0 } else { 1 }) -Type DWord
    Set-ItemProperty $p -Name SystemUsesLightTheme -Value $(if ($dark) { 0 } else { 1 }) -Type DWord
    Set-ItemProperty $p -Name EnableTransparency -Value $(if ($transparent) { 1 } else { 0 }) -Type DWord
    Set-Status $(if ($dark) { 'Dark mode + transparency applied' } else { 'Light mode applied' })
}

function ConvertTo-DwordValue([uint32]$v) {
    if ($v -gt [int32]::MaxValue) { return [int32]($v - [int64]4294967296) }
    return [int32]$v
}

function Send-ImmersiveColorSet {
    if (-not ('Ts.Broadcast' -as [type])) {
        Add-Type -Namespace Ts -Name Broadcast -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
    }
    $res = [UIntPtr]::Zero
    [Ts.Broadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$res) | Out-Null
}

function Set-StartAccent([string]$name) {
    if (-not $WidgetThemes.Contains($name)) { return }
    $c = $WidgetThemes[$name].red -split ','
    $r = [int]$c[0]; $g = [int]$c[1]; $b = [int]$c[2]
    $alpha = [uint32]4278190080
    $abgr = [uint32]($alpha -bor ([uint32]$b -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$r)
    $argb = [uint32]($alpha -bor ([uint32]$r -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$b)

    $accent = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
    if (-not (Test-Path $accent)) { New-Item -Path $accent -Force | Out-Null }
    Set-ItemProperty $accent -Name AccentColorMenu -Value (ConvertTo-DwordValue $abgr) -Type DWord
    Set-ItemProperty $accent -Name StartColorMenu -Value (ConvertTo-DwordValue $abgr) -Type DWord
    Set-ItemProperty $accent -Name AccentColor -Value (ConvertTo-DwordValue $abgr) -Type DWord

    $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
    Set-ItemProperty $dwm -Name ColorizationColor -Value (ConvertTo-DwordValue $argb) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationAfterglow -Value (ConvertTo-DwordValue $argb) -Type DWord
    Set-ItemProperty $dwm -Name AccentColor -Value (ConvertTo-DwordValue $abgr) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationOpaqueBlend -Value 0 -Type DWord

    $pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Set-ItemProperty $pers -Name ColorPrevalence -Value 1 -Type DWord
    Set-ItemProperty $pers -Name AppsUseLightTheme -Value 0 -Type DWord
    Set-ItemProperty $pers -Name SystemUsesLightTheme -Value 0 -Type DWord
    Set-ItemProperty $pers -Name EnableTransparency -Value 1 -Type DWord

    Send-ImmersiveColorSet
    Set-Status "Start + taskbar accent matched to $name"
}

function Set-StartSuggestions([bool]$clean) {
    $on = if ($clean) { 0 } else { 1 }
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
    foreach ($n in $names) {
        Set-ItemProperty $cdm -Name $n -Value $on -Type DWord -ErrorAction SilentlyContinue
    }

    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-ItemProperty $adv -Name Start_TrackProgs -Value $on -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty $adv -Name Start_TrackDocs -Value $on -Type DWord -ErrorAction SilentlyContinue

    $start = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start'
    if (Test-Path $start) {
        Set-ItemProperty $start -Name ShowRecentList -Value $on -Type DWord -ErrorAction SilentlyContinue
        Set-ItemProperty $start -Name ShowFrequentList -Value $on -Type DWord -ErrorAction SilentlyContinue
    }
    Send-ImmersiveColorSet
    if ($clean) { Set-Status 'Start suggestions turned off - restart Explorer if Start still shows them' }
    else { Set-Status 'Start suggestions turned back on - restart Explorer if Start still hides them' }
}

function Set-TtbAccent([string]$accent) {
    if (-not $script:TranslucentTb.Found) {
        Set-Status 'TranslucentTB is not installed - taskbar appearance controls are unavailable'
        return $false
    }
    if (-not $TtbSettings -or -not (Test-Path -LiteralPath $TtbSettings)) {
        Set-Status 'TranslucentTB is installed, but its settings file was not found; taskbar controls are unavailable'
        return $false
    }
    try {
        $text = [System.IO.File]::ReadAllText($TtbSettings)
        $updated = $text -replace '("desktop_appearance"\s*:\s*\{[^}]*?"accent"\s*:\s*)"[a-z]+"', ('$1"' + $accent + '"')
        if ($updated -eq $text) {
            throw 'the settings file does not contain a desktop_appearance accent value'
        }
        Write-Utf8FileAtomic -Path $TtbSettings -Content $updated
        Stop-TranslucentTb | Out-Null
        Start-Sleep -Milliseconds 600
        if ($TtbApp) { Start-Process $TtbApp }
        $running = $false
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            if (@(Get-TranslucentTbProcesses).Count -gt 0) { $running = $true; break }
        }
        if (-not $running) {
            throw 'TranslucentTB did not restart; the setting is saved and will apply the next time it launches'
        }
        return $true
    } catch {
        Set-Status ('Taskbar change failed: ' + $_.Exception.Message)
        return $false
    }
}

function Enable-TaskbarBlur {
    if (-not $script:TranslucentTb.Found) {
        Set-Status 'TranslucentTB is not installed - install it from the System page first'
        return
    }
    if (@(Get-TranslucentTbProcesses).Count -eq 0) {
        if (-not $TtbApp) {
            Set-Status 'TranslucentTB is not available - taskbar controls are disabled'
            return
        }
        Start-Process $TtbApp
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            if (@(Get-TranslucentTbProcesses).Count -gt 0) { break }
        }
        if (@(Get-TranslucentTbProcesses).Count -eq 0) {
            Set-Status 'TranslucentTB did not start - taskbar was not changed'
            return
        }
    }
    if (Set-TtbAccent 'blur') { Set-Status 'Taskbar blur on' }
}

function Disable-Taskbar {
    if (-not $script:TranslucentTb.Found) {
        Set-Status 'TranslucentTB is not installed; the taskbar is already Windows default'
        return
    }
    $stopped = Stop-TranslucentTb
    if ($stopped -eq 0) {
        Set-Status 'TranslucentTB was not running; the taskbar is already Windows default'
        return
    }
    Start-Sleep -Milliseconds 500
    if (@(Get-TranslucentTbProcesses).Count -gt 0) {
        Set-Status 'TranslucentTB could not be stopped; the taskbar was not changed'
    } else {
        Set-Status 'Taskbar back to Windows default'
    }
}

function Restart-Explorer {
    $a = [System.Windows.MessageBox]::Show('Restart Explorer? Screen will blink once.', 'Teshii Studio', 'YesNo', 'Question')
    if ($a -ne 'Yes') { return }
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 2
    Start-Process explorer
    Set-Status 'Explorer restarted'
}

function Use-OldWallpaper {
    if (@(Get-Process Lively -ErrorAction SilentlyContinue).Count -gt 0) { Invoke-LivelyCommand @('closewp', '--monitor', '-1') | Out-Null }
    if (-not (Test-Path -LiteralPath $OldWall)) {
        Set-Status 'The original wallpaper backup is missing - no change was made'
        return $false
    }
    try {
        $k = 'HKCU:\Control Panel\Desktop'
        Set-ItemProperty $k -Name Wallpaper -Value $OldWall
        Set-ItemProperty $k -Name WallpaperStyle -Value '2'
        Set-ItemProperty $k -Name TileWallpaper -Value '0'
        [Ts.Native]::SystemParametersInfo(0x0014, 0, $OldWall, 3) | Out-Null
        Set-Status 'Old blue mountain wallpaper restored'
        return $true
    } catch {
        Set-Status ('Could not restore the original wallpaper: ' + $_.Exception.Message)
        return $false
    }
}

function Open-TeshiiStart {
    if (-not (Test-Path -LiteralPath $StartScript)) { Set-Status 'TeshiiStart.ps1 is missing'; return }
    $argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $StartScript + '" -Show'
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -WindowStyle Hidden
    Set-Status 'Teshii Start opening - Ctrl+Alt+S toggles it anywhere'
}

function Match-WallpaperPalette {
    Update-WallpaperTheme $null
    Apply-WidgetTheme 'Wallpaper'
    Set-Status "Palette matched: $($WidgetThemes['Wallpaper'].dot) · widgets, Start, cursor, crosshair"
}

function Show-CarScene {
    if (-not (Test-Path -LiteralPath $CarBuilder)) { Set-Status 'Build-CarWallpaper.ps1 is missing'; return }
    if ($script:busy) { Set-Status 'Another build is already running'; return }
    $script:busy = $true
    $script:jobKind = 'car'
    $script:jobTitle = 'Night City JDM rain scene'
    $script:jobId = 'night-city-jdm'
    try {
        $script:job = Start-Job -FilePath $CarBuilder
        $script:jobStartedAt = Get-Date
    } catch {
        $script:busy = $false
        $BusyBar.Visibility = 'Collapsed'
        Set-Status ('Could not start the rain city build: ' + $_.Exception.Message)
        return
    }
    $BusyBar.Visibility = 'Visible'
    Set-Status 'Building rain city scene and sending it to Lively...'
}

function Get-YouTubeIdFromText([string]$text) {
    if (-not $text) { return $null }
    $text = $text.Trim()
    if ($text -match '(?:v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})') { return $Matches[1] }
    if ($text -match '^[A-Za-z0-9_-]{11}$') { return $text }
    return $null
}

function Get-CustomSeconds {
    $i = 1
    if ($CustomLenBox) { $i = [int]$CustomLenBox.SelectedIndex }
    switch ($i) {
        0 { return 45 }
        1 { return 90 }
        2 { return 120 }
        3 { return 180 }
        default { return 0 }
    }
}

function Set-PhotoWallpaper([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) {
        Set-Status 'That photo could not be found'
        return
    }
    try {
        $photoDir = Join-Path $Root 'Wallpapers\Photos'
        New-Item -ItemType Directory -Force -Path $photoDir | Out-Null
        $dest = Join-Path $photoDir ([System.IO.Path]::GetFileName($path))
        if ([System.IO.Path]::GetFullPath($path) -ne [System.IO.Path]::GetFullPath($dest)) {
            Copy-Item -LiteralPath $path -Destination $dest -Force
        }
        if (Get-Process Lively -ErrorAction SilentlyContinue) {
            Invoke-LivelyCommand @('closewp', '--monitor', '-1') | Out-Null
            Start-Sleep -Milliseconds 700
        }
        $k = 'HKCU:\Control Panel\Desktop'
        Set-ItemProperty $k -Name Wallpaper -Value $dest
        Set-ItemProperty $k -Name WallpaperStyle -Value '10'
        Set-ItemProperty $k -Name TileWallpaper -Value '0'
        [Ts.Native]::SystemParametersInfo(0x0014, 0, $dest, 3) | Out-Null
        $applied = @{
            id        = 'photo'
            title     = [System.IO.Path]::GetFileNameWithoutExtension($dest)
            kind      = 'photo'
            source    = $dest
            library   = ''
            appliedAt = (Get-Date).ToString('s')
        }
        Write-JsonFileAtomic -Path (Join-Path $Root 'last-applied.json') -Data $applied -Depth 4
        if ($AutoTheme -and $AutoTheme.IsChecked) { Set-ThemeFromThumbnail $dest }
        if ($CustomStatus) { $CustomStatus.Text = "photo applied: $([System.IO.Path]::GetFileName($dest))" }
        Set-Status 'Photo background applied - the wallpaper was not tinted'
    } catch {
        Set-Status ('Photo background failed: ' + $_.Exception.Message)
    }
}

function Start-CustomLinkWallpaper {
    if ($script:busy) { Set-Status 'A job is already running, wait a moment.'; return }
    $id = Get-YouTubeIdFromText ([string]$CustomUrlBox.Text)
    if (-not $id) {
        if ($CustomStatus) { $CustomStatus.Text = 'paste a YouTube link or an 11-character video id' }
        Set-Status 'That is not a YouTube link or video id'
        return
    }
    $max = Get-CustomSeconds
    $script:busy = $true
    $script:jobKind = 'customwall'
    $script:jobTitle = "YouTube link $id"
    $script:jobId = $id
    $BusyBar.Visibility = 'Visible'
    if ($CustomStatus) { $CustomStatus.Text = "downloading $id..." }
    $label = if ($max -gt 0) { "$max seconds" } else { 'full video' }
    Set-Status "Downloading YouTube link at 1080p ($label), building a loop..."
    try {
        $script:job = Start-Job -FilePath $Builder -ArgumentList $id, $max
        $script:jobStartedAt = Get-Date
    } catch {
        $script:busy = $false
        $BusyBar.Visibility = 'Collapsed'
        if ($CustomStatus) { $CustomStatus.Text = 'could not start the download' }
        Set-Status ('Could not start the link build: ' + $_.Exception.Message)
    }
}

function Start-LocalVideoWallpaper {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Pick a video for the background'
    $dlg.Filter = 'Videos (*.mp4;*.webm;*.mkv;*.mov;*.avi;*.m4v)|*.mp4;*.webm;*.mkv;*.mov;*.avi;*.m4v|All files (*.*)|*.*'
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    if ($script:busy) { Set-Status 'A job is already running, wait a moment.'; return }
    $path = $dlg.FileName
    $max = Get-CustomSeconds
    $script:busy = $true
    $script:jobKind = 'localwall'
    $script:jobTitle = [System.IO.Path]::GetFileName($path)
    $script:jobId = ''
    $BusyBar.Visibility = 'Visible'
    if ($CustomStatus) { $CustomStatus.Text = "building $($script:jobTitle)..." }
    Set-Status 'Trimming your video and building a seamless Lively loop...'
    $builder = $Builder
    try {
        $script:job = Start-Job -ScriptBlock {
            param($b, $p, $m)
            & $b -LocalPath $p -MaxSeconds $m
        } -ArgumentList $builder, $path, $max
        $script:jobStartedAt = Get-Date
    } catch {
        $script:busy = $false
        $BusyBar.Visibility = 'Collapsed'
        if ($CustomStatus) { $CustomStatus.Text = 'could not start the video build' }
        Set-Status ('Could not start the local video build: ' + $_.Exception.Message)
    }
}

# ============================================================
#  UI
# ============================================================
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, UIAutomationTypes

function New-Brush([string]$hex) { (New-Object System.Windows.Media.BrushConverter).ConvertFromString($hex) }

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Teshii Studio" Width="1360" Height="840" MinWidth="1120" MinHeight="720"
        WindowStartupLocation="CenterScreen" WindowStyle="None"
        AllowsTransparency="True" Background="Transparent"
        ResizeMode="CanMinimize" FontFamily="Segoe UI" Foreground="#D8CECA"
        SnapsToDevicePixels="True" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <SolidColorBrush x:Key="Ink" Color="#070608"/>
    <SolidColorBrush x:Key="Shell" Color="#0B090C"/>
    <SolidColorBrush x:Key="Surface" Color="#100C10"/>
    <SolidColorBrush x:Key="SurfaceRaised" Color="#151015"/>
    <SolidColorBrush x:Key="LineSoft" Color="#1D1418"/>
    <SolidColorBrush x:Key="Line" Color="#2A181D"/>
    <SolidColorBrush x:Key="LineHot" Color="#4A1C25"/>
    <SolidColorBrush x:Key="Crimson" Color="#E0192B"/>
    <SolidColorBrush x:Key="CrimsonDeep" Color="#7C0B18"/>
    <SolidColorBrush x:Key="Paper" Color="#F5EFEA"/>
    <SolidColorBrush x:Key="Muted" Color="#968A86"/>
    <SolidColorBrush x:Key="Dim" Color="#675D5A"/>

    <LinearGradientBrush x:Key="AccentFill" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#F1273B" Offset="0"/>
      <GradientStop Color="#CB1426" Offset="0.52"/>
      <GradientStop Color="#7F0B18" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="HeroFill" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#1A1015" Offset="0"/>
      <GradientStop Color="#100C0F" Offset="0.55"/>
      <GradientStop Color="#0D0A0D" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="ScrimFill" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#00000000" Offset="0"/>
      <GradientStop Color="#33000000" Offset="0.45"/>
      <GradientStop Color="#E6000000" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="ShimmerFill" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#181116" Offset="0"/>
      <GradientStop Color="#24171D" Offset="0.48"/>
      <GradientStop Color="#181116" Offset="1"/>
    </LinearGradientBrush>

    <DrawingBrush x:Key="EditorGrid" TileMode="Tile" Viewport="0,0,20,20" ViewportUnits="Absolute">
      <DrawingBrush.Drawing>
        <GeometryDrawing>
          <GeometryDrawing.Pen>
            <Pen Brush="#20151A" Thickness="0.6"/>
          </GeometryDrawing.Pen>
          <GeometryDrawing.Geometry>
            <GeometryGroup>
              <LineGeometry StartPoint="0,0" EndPoint="20,0"/>
              <LineGeometry StartPoint="0,0" EndPoint="0,20"/>
            </GeometryGroup>
          </GeometryDrawing.Geometry>
        </GeometryDrawing>
      </DrawingBrush.Drawing>
    </DrawingBrush>

    <Style x:Key="PageKicker" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#C42132"/>
      <Setter Property="FontSize" Value="9.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="1,0,0,5"/>
    </Style>
    <Style x:Key="PageTitle" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#F5EFEA"/>
      <Setter Property="FontFamily" Value="Bahnschrift"/>
      <Setter Property="FontWeight" Value="Light"/>
      <Setter Property="FontSize" Value="30"/>
    </Style>
    <Style x:Key="PageSub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#8E827E"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="1,5,0,0"/>
    </Style>
    <Style x:Key="Section" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#D94A58"/>
      <Setter Property="FontSize" Value="9.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,18,0,7"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#8A7E7A"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="FieldLabel" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#7F7470"/>
      <Setter Property="FontSize" Value="8.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#0F0B0F"/>
      <Setter Property="BorderBrush" Value="#24171B"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
      <Setter Property="Padding" Value="18"/>
    </Style>
    <Style x:Key="InnerCard" TargetType="Border">
      <Setter Property="Background" Value="#0C090C"/>
      <Setter Property="BorderBrush" Value="#201519"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="9"/>
      <Setter Property="Padding" Value="12"/>
    </Style>
    <Style x:Key="Pill" TargetType="Border">
      <Setter Property="Background" Value="#171014"/>
      <Setter Property="BorderBrush" Value="#2D1A20"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="20"/>
      <Setter Property="Padding" Value="9,3"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>

    <Style x:Key="Ghost" TargetType="Button">
      <Setter Property="Foreground" Value="#D9CFCA"/>
      <Setter Property="Background" Value="#141014"/>
      <Setter Property="BorderBrush" Value="#302025"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="12,6"/>
      <Setter Property="HorizontalContentAlignment" Value="Center"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}" SnapsToDevicePixels="True">
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#1C1217"/>
                <Setter TargetName="bd" Property="BorderBrush" Value="#5E1A25"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#2A0D14"/>
                <Setter TargetName="bd" Property="BorderBrush" Value="#A81525"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="bd" Property="Opacity" Value="0.38"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Accent" TargetType="Button">
      <Setter Property="Foreground" Value="#FFF4F1"/>
      <Setter Property="Background" Value="{StaticResource AccentFill}"/>
      <Setter Property="BorderBrush" Value="#EF3A4C"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="13,6"/>
      <Setter Property="HorizontalContentAlignment" Value="Center"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}" SnapsToDevicePixels="True">
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Opacity" Value="0.86"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="bd" Property="Opacity" Value="0.7"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="bd" Property="Opacity" Value="0.35"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Nav" TargetType="Button">
      <Setter Property="Foreground" Value="#968A86"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Height" Value="45"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border x:Name="bg" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="9"/>
              <Border x:Name="bar" Width="3" Height="19" HorizontalAlignment="Left" Margin="0,0,0,0" Background="{StaticResource Crimson}" CornerRadius="2" Opacity="0"/>
              <ContentPresenter Margin="13,0,10,0" VerticalAlignment="Center" HorizontalAlignment="Stretch" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bg" Property="Background" Value="#160F13"/>
                <Setter TargetName="bar" Property="Opacity" Value="0.35"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="bg" Property="Background" Value="#210D13"/>
              </Trigger>
              <Trigger Property="Tag" Value="active">
                <Setter TargetName="bar" Property="Opacity" Value="1"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Caption" TargetType="Button">
      <Setter Property="Foreground" Value="#A49894"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Width" Value="34"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#1C1317"/>
                <Setter Property="Foreground" Value="#F5EFEA"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#2A0D14"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CaptionClose" TargetType="Button" BasedOn="{StaticResource Caption}">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#B31220"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#7C0B18"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ToolTip">
      <Setter Property="Foreground" Value="#EDE4E0"/>
      <Setter Property="Background" Value="#141014"/>
      <Setter Property="BorderBrush" Value="#3A2027"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="Padding" Value="9,5"/>
      <Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToolTip">
            <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
              <ContentPresenter/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Foreground" Value="#F1EAE6"/>
      <Setter Property="Background" Value="#0C090C"/>
      <Setter Property="BorderBrush" Value="#2B1B20"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="Padding" Value="9,6"/>
      <Setter Property="CaretBrush" Value="#F1EAE6"/>
      <Setter Property="SelectionBrush" Value="#B31220"/>
      <Setter Property="SelectionOpacity" Value="0.45"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center" Focusable="False"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="BorderBrush" Value="#46232B"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocusWithin" Value="True">
                <Setter TargetName="bd" Property="BorderBrush" Value="#8E1622"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#CFC4C0"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="Margin" Value="0,5,0,5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="box" Width="16" Height="16" CornerRadius="4" Background="#0C090C" BorderBrush="#3A2429" BorderThickness="1" VerticalAlignment="Center">
                <Path x:Name="check" Data="M3.2,8.2 L6.4,11.4 L12.8,4.6" Stroke="#FFFFFF" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <ContentPresenter Margin="9,0,0,0" VerticalAlignment="Center" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="box" Property="BorderBrush" Value="#8E1622"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="box" Property="Background" Value="{StaticResource AccentFill}"/>
                <Setter TargetName="box" Property="BorderBrush" Value="#E84A5A"/>
                <Setter TargetName="check" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="#EDE5E1"/>
      <Setter Property="Background" Value="#0C090C"/>
      <Setter Property="BorderBrush" Value="#2B1B20"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="Height" Value="34"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="Toggle" Focusable="False" ClickMode="Press"
                            Background="{TemplateBinding Background}"
                            BorderBrush="{TemplateBinding BorderBrush}"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="7">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0"
                            Data="M0,0 L4,4 L8,0" Stroke="#8C807C" StrokeThickness="1.2"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="bd" Property="BorderBrush" Value="#6A1B27"/>
                      </Trigger>
                      <Trigger Property="IsChecked" Value="True">
                        <Setter TargetName="bd" Property="BorderBrush" Value="#9A1826"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Margin="10,0,26,0" VerticalAlignment="Center" HorizontalAlignment="Left"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                TextElement.Foreground="{TemplateBinding Foreground}"/>
              <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border Background="#100C10" BorderBrush="#3B1B22" BorderThickness="1" CornerRadius="8" Padding="4"
                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}" MaxHeight="280">
                  <ScrollViewer VerticalScrollBarVisibility="Auto">
                    <StackPanel IsItemsHost="True"/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#CFC4C0"/>
      <Setter Property="Padding" Value="9,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="bd" Background="Transparent" CornerRadius="5" Padding="{TemplateBinding Padding}">
              <ContentPresenter TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#2A0D14"/>
                <Setter Property="Foreground" Value="#FFF1EE"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="Slider">
      <Setter Property="Height" Value="22"/>
      <Setter Property="Foreground" Value="{StaticResource Crimson}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Grid VerticalAlignment="Center">
              <Border Height="4" CornerRadius="2" Background="#24171C" VerticalAlignment="Center"/>
              <Track x:Name="PART_Track" VerticalAlignment="Center">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="{x:Static Slider.DecreaseLarge}" Focusable="False">
                    <RepeatButton.Template>
                      <ControlTemplate TargetType="RepeatButton">
                        <Border Height="4" CornerRadius="2" Background="{StaticResource AccentFill}" VerticalAlignment="Center"/>
                      </ControlTemplate>
                    </RepeatButton.Template>
                  </RepeatButton>
                </Track.DecreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Width="14" Height="14">
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Grid>
                          <Ellipse Fill="#F6F0EC" Stroke="#E0192B" StrokeThickness="2"/>
                          <Ellipse Fill="#E0192B" Width="4" Height="4"/>
                        </Grid>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="{x:Static Slider.IncreaseLarge}" Focusable="False">
                    <RepeatButton.Template>
                      <ControlTemplate TargetType="RepeatButton">
                        <Border Background="Transparent" Height="4"/>
                      </ControlTemplate>
                    </RepeatButton.Template>
                  </RepeatButton>
                </Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True" Orientation="Vertical">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="{x:Static ScrollBar.PageUpCommand}" Opacity="0" Focusable="False"/>
                </Track.DecreaseRepeatButton>
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border Background="#39262C" CornerRadius="4" Margin="2,1"/>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="{x:Static ScrollBar.PageDownCommand}" Opacity="0" Focusable="False"/>
                </Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Height" Value="3"/>
      <Setter Property="Background" Value="#1B1216"/>
      <Setter Property="Foreground" Value="{StaticResource Crimson}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid ClipToBounds="True" Height="{TemplateBinding Height}">
              <Border Background="{TemplateBinding Background}" CornerRadius="2"/>
              <Border x:Name="pulse" Width="150" HorizontalAlignment="Left" CornerRadius="2">
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                    <GradientStop Color="#00E0192B" Offset="0"/>
                    <GradientStop Color="#E0192B" Offset="0.5"/>
                    <GradientStop Color="#00E0192B" Offset="1"/>
                  </LinearGradientBrush>
                </Border.Background>
                <Border.RenderTransform>
                  <TranslateTransform x:Name="slide" X="-160"/>
                </Border.RenderTransform>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsIndeterminate" Value="True">
                <Trigger.EnterActions>
                  <BeginStoryboard>
                    <Storyboard RepeatBehavior="Forever">
                      <DoubleAnimation Storyboard.TargetName="slide" Storyboard.TargetProperty="X" From="-160" To="1300" Duration="0:0:1.35"/>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.EnterActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Border Background="#070608" CornerRadius="14">
      <Border.Effect>
        <DropShadowEffect BlurRadius="28" ShadowDepth="0" Opacity="0.62" Color="#000000"/>
      </Border.Effect>
    </Border>

    <Border x:Name="WindowShell" Background="#0B090C" BorderBrush="#331A21" BorderThickness="1" CornerRadius="14">
      <Grid>
        <Grid.RowDefinitions>
          <RowDefinition Height="48"/>
          <RowDefinition Height="*"/>
          <RowDefinition Height="38"/>
        </Grid.RowDefinitions>

        <Border x:Name="Header" Grid.Row="0" Background="#0B090C" BorderBrush="#1E1418" BorderThickness="0,0,0,1" CornerRadius="14,14,0,0">
          <Grid Margin="16,0,10,0">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>

            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Border Width="27" Height="27" CornerRadius="8" Background="{StaticResource AccentFill}">
                <Path Data="M13.5,5 L21,13.5 L13.5,22 L6,13.5 Z" Stroke="#FFF5F2" StrokeThickness="1.4" Stretch="Uniform" Width="12" Height="12" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <TextBlock Text="TESHIISAN" Foreground="#F5EFEA" FontFamily="Bahnschrift" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center" Margin="10,1,0,0"/>
              <Border Width="1" Height="14" Background="#352128" Margin="10,0,10,0"/>
              <TextBlock Text="STUDIO" Foreground="#7E7370" FontSize="9" FontWeight="SemiBold" VerticalAlignment="Center" Margin="0,1,0,0"/>
            </StackPanel>

            <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
              <Border Style="{StaticResource Pill}" Background="#0F0B0E" BorderBrush="#22161A" Padding="10,3">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,7,0"/>
                  <TextBlock Text="DESKTOP CUSTOMIZATION" Foreground="#776C69" FontSize="8.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                </StackPanel>
              </Border>
            </StackPanel>

            <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
              <TextBlock Text="WINDOWS 10" Foreground="#5F5654" FontSize="8.5" FontWeight="SemiBold" VerticalAlignment="Center" Margin="0,0,14,0"/>
              <Button x:Name="BtnMin" Style="{StaticResource Caption}" ToolTip="Minimize">
                <Path Data="M5,11 L15,11" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              </Button>
              <Button x:Name="BtnClose" Style="{StaticResource CaptionClose}" Margin="4,0,0,0" ToolTip="Close">
                <Path Data="M5,5 L15,15 M15,5 L5,15" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              </Button>
            </StackPanel>
          </Grid>
        </Border>

        <Grid Grid.Row="1">
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>

          <Border x:Name="Sidebar" Grid.Column="0" Width="232" Background="#0B090C" BorderBrush="#1C1317" BorderThickness="0,0,1,0">
            <Grid Margin="14,16,14,12">
              <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
              </Grid.RowDefinitions>

              <TextBlock x:Name="NavSection" Text="LIBRARY" Foreground="#625855" FontSize="8.5" FontWeight="SemiBold" Margin="13,0,0,9"/>

              <StackPanel Grid.Row="1">
                <Button x:Name="TabWp" Style="{StaticResource Nav}" ToolTip="Wallpapers">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="17" Height="17" Stretch="Uniform" StrokeThickness="1.55" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M5,3 H19 A2,2 0 0 1 21,5 V19 A2,2 0 0 1 19,21 H5 A2,2 0 0 1 3,19 V5 A2,2 0 0 1 5,3 Z M9,7.5 A1.5,1.5 0 1 0 8.99,7.5 Z M21,15 L16,10 L7,19"/>
                    <TextBlock x:Name="NavLblWp" Grid.Column="1" Text="Wallpapers" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="11.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
                <Button x:Name="TabCur" Style="{StaticResource Nav}" ToolTip="Cursors">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="17" Height="17" Stretch="Uniform" StrokeThickness="1.55" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M4.037,4.688 A0.495,0.495 0 0 1 4.688,4.037 L20.688,10.537 A0.5,0.5 0 0 1 20.625,11.484 L14.501,13.064 A2,2 0 0 0 13.063,14.499 L11.484,20.625 A0.5,0.5 0 0 1 10.537,20.688 Z"/>
                    <TextBlock x:Name="NavLblCur" Grid.Column="1" Text="Cursors" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="11.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
                <Button x:Name="TabCross" Style="{StaticResource Nav}" ToolTip="Crosshair">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="17" Height="17" Stretch="Uniform" StrokeThickness="1.55" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M12,2 A10,10 0 1 1 11.99,2 Z M22,12 H18 M6,12 H2 M12,6 V2 M12,22 V18"/>
                    <TextBlock x:Name="NavLblCross" Grid.Column="1" Text="Crosshair" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="11.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
                <Button x:Name="TabWg" Style="{StaticResource Nav}" ToolTip="Widgets">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="17" Height="17" Stretch="Uniform" StrokeThickness="1.55" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M4,3 H7 A1,1 0 0 1 8,4 V7 A1,1 0 0 1 7,8 H4 A1,1 0 0 1 3,7 V4 A1,1 0 0 1 4,3 Z M17,3 H20 A1,1 0 0 1 21,4 V7 A1,1 0 0 1 20,8 H17 A1,1 0 0 1 16,7 V4 A1,1 0 0 1 17,3 Z M4,16 H7 A1,1 0 0 1 8,17 V20 A1,1 0 0 1 7,21 H4 A1,1 0 0 1 3,20 V17 A1,1 0 0 1 4,16 Z M17,16 H20 A1,1 0 0 1 21,17 V20 A1,1 0 0 1 20,21 H17 A1,1 0 0 1 16,20 V17 A1,1 0 0 1 17,16 Z"/>
                    <TextBlock x:Name="NavLblWg" Grid.Column="1" Text="Widgets" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="11.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
                <Button x:Name="TabSys" Style="{StaticResource Nav}" ToolTip="Desktop Look">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="17" Height="17" Stretch="Uniform" StrokeThickness="1.55" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M12,22 A1,1 0 0 1 12,2 A10,9 0 0 1 22,11 A5,5 0 0 1 17,16 H14.75 A1.75,1.75 0 0 0 13,17.75 V18 A1.75,1.75 0 0 1 11.25,19.75 Z M13.5,6.5 A0.5,0.5 0 1 0 13.49,6.5 Z M17.5,10.5 A0.5,0.5 0 1 0 17.49,10.5 Z M8.5,7.5 A0.5,0.5 0 1 0 8.49,7.5 Z M6.5,12.5 A0.5,0.5 0 1 0 6.49,12.5 Z"/>
                    <TextBlock x:Name="NavLblSys" Grid.Column="1" Text="Desktop Look" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="11.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
              </StackPanel>

              <StackPanel Grid.Row="2">
                <Border Height="1" Background="#1C1317" Margin="2,0,2,10"/>
                <Button x:Name="BtnSidebar" Style="{StaticResource Nav}" Height="38" ToolTip="Collapse sidebar">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="24"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Path Width="15" Height="15" Stretch="Uniform" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" HorizontalAlignment="Left"
                          Data="M11,17 L6,12 L11,7 M18,17 L13,12 L18,7"/>
                    <TextBlock x:Name="SidebarFooterText" Grid.Column="1" Text="Collapse" Foreground="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" FontSize="10.5" VerticalAlignment="Center"/>
                  </Grid>
                </Button>
                <TextBlock x:Name="SidebarVersion" Text="TESHIISAN 2.0" Foreground="#4E4644" FontSize="8" Margin="13,9,0,0"/>
              </StackPanel>
            </Grid>
          </Border>

          <Grid Grid.Column="1" Background="#070608">
            <ScrollViewer x:Name="PageWp" VerticalScrollBarVisibility="Auto" PanningMode="VerticalOnly">
              <StackPanel Margin="30,22,30,28">
                <Grid Margin="0,0,0,18">
                  <StackPanel Margin="0,0,205,0">
                    <TextBlock Text="LIBRARY  /  WALLPAPERS" Style="{StaticResource PageKicker}"/>
                    <TextBlock Text="Wallpapers" Style="{StaticResource PageTitle}"/>
                    <TextBlock Text="Cinematic loops, live rain, and your own clips. Everything lands in Lively without touching the original file." Style="{StaticResource PageSub}"/>
                  </StackPanel>
                  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                    <Border Style="{StaticResource Pill}" Background="#121014" BorderBrush="#2A1C21">
                      <StackPanel Orientation="Horizontal">
                        <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                        <TextBlock Text="1080P  /  LIVELY" Foreground="#9A8D89" FontSize="8.5" FontWeight="SemiBold"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                </Grid>

                <Border Style="{StaticResource Card}" Background="{StaticResource HeroFill}" BorderBrush="#3A1A22" Padding="20,18" Margin="0,0,0,16">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="4"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Border Background="{StaticResource AccentFill}" CornerRadius="2" Width="3" HorizontalAlignment="Left"/>
                    <StackPanel Grid.Column="1" Margin="16,0,0,0">
                      <Grid>
                        <StackPanel>
                          <TextBlock Text="CUSTOM BACKGROUND" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                          <TextBlock Text="Bring your own world." Foreground="#F5EFEA" FontFamily="Bahnschrift" FontSize="20" FontWeight="Light"/>
                        </StackPanel>
                        <Border Style="{StaticResource Pill}" HorizontalAlignment="Right" VerticalAlignment="Top" Background="#1A0D11" BorderBrush="#4A1C25">
                          <TextBlock Text="NEVER TINTED" Foreground="#C97983" FontSize="8" FontWeight="SemiBold"/>
                        </Border>
                      </Grid>
                      <TextBlock Text="Paste a YouTube link, or pick a local video or photo. Photos are applied instantly; videos become seamless Lively loops." Style="{StaticResource Hint}" Margin="0,6,0,10"/>
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="Auto"/>
                          <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <Border Grid.Column="0" Background="#0A080A" BorderBrush="#2D1C21" BorderThickness="1" CornerRadius="8" Height="36">
                          <Grid>
                            <Path Data="M10,4 A6,6 0 1 0 10.01,4 Z M14.6,14.6 L19,19" Stroke="#6E6460" StrokeThickness="1.4" StrokeStartLineCap="Round" Width="13" Height="13" Stretch="Uniform" HorizontalAlignment="Left" Margin="12,0,0,0"/>
                            <TextBox x:Name="CustomUrlBox" Background="Transparent" BorderThickness="0" Foreground="#F5EFEA" FontSize="11" Padding="34,7,9,7" VerticalContentAlignment="Center"/>
                            <TextBlock x:Name="CustomUrlHint" Text="https://youtu.be/...  or a video id" Foreground="#5F5653" FontSize="11" Margin="36,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
                          </Grid>
                        </Border>
                        <ComboBox x:Name="CustomLenBox" Grid.Column="1" Width="118" Height="36" Margin="8,0,0,0" FontSize="10"/>
                        <Button x:Name="BtnCustomUrl" Grid.Column="2" Content="APPLY LINK" Height="36" Style="{StaticResource Accent}" Margin="8,0,0,0"/>
                      </Grid>
                      <WrapPanel Margin="0,10,0,0">
                        <Button x:Name="BtnCustomVideo" Content="VIDEO FILE..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                        <Button x:Name="BtnCustomPhoto" Content="PHOTO..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                        <Button x:Name="BtnRainSearch" Content="SEARCH RAIN ONLINE" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      </WrapPanel>
                      <TextBlock x:Name="CustomStatus" Text="ready - link downloads use the length above" Foreground="#6E6461" FontSize="9.5"/>
                    </StackPanel>
                  </Grid>
                </Border>

                <Border Style="{StaticResource InnerCard}" Padding="10" Margin="0,0,0,18" Background="#0C090C">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="112"/>
                      <ColumnDefinition Width="136"/>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <Border Grid.Column="0" Background="#080709" BorderBrush="#2A1A1F" BorderThickness="1" CornerRadius="8" Height="36" Margin="0,0,8,0">
                      <Grid>
                        <Path Data="M10,4 A6,6 0 1 0 10.01,4 Z M14.6,14.6 L19,19" Stroke="#6E6460" StrokeThickness="1.4" StrokeStartLineCap="Round" Width="13" Height="13" Stretch="Uniform" HorizontalAlignment="Left" Margin="12,0,0,0"/>
                        <TextBox x:Name="SearchBox" Background="Transparent" BorderThickness="0" Foreground="#F5EFEA" FontSize="11.5" Padding="34,7,10,7" VerticalContentAlignment="Center"/>
                        <TextBlock x:Name="SearchHint" Text="Search character, song, title..." Foreground="#5F5653" FontSize="11" Margin="36,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
                      </Grid>
                    </Border>
                    <ComboBox x:Name="TypeBox" Grid.Column="1" Margin="0,0,8,0" FontSize="10.5"/>
                    <ComboBox x:Name="SortBox" Grid.Column="2" Margin="0,0,8,0" FontSize="10.5"/>
                    <Button x:Name="BtnOldBg" Grid.Column="3" Content="OLD WALLPAPER" Height="36" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
                    <Button x:Name="BtnDownloads" Grid.Column="4" Content="DOWNLOADS" Height="36" Style="{StaticResource Ghost}"/>
                  </Grid>
                </Border>

                <Grid Margin="0,0,0,11">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="WALLPAPER CATALOG" Style="{StaticResource Section}" Margin="0"/>
                    <Border Style="{StaticResource Pill}" Margin="10,0,0,0" Background="#100C10" BorderBrush="#24171B">
                      <TextBlock x:Name="WpCount" Foreground="#857975" FontSize="8.5" FontWeight="SemiBold"/>
                    </Border>
                  </StackPanel>
                  <TextBlock Text="CLICK A CARD FOR DETAILED PREVIEW" Foreground="#574F4D" FontSize="8.5" FontWeight="SemiBold" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                </Grid>
                <WrapPanel x:Name="WpPanel"/>
                <Button x:Name="MoreBtn" Content="LOAD MORE" Width="160" Height="36" Style="{StaticResource Ghost}" HorizontalAlignment="Center" Margin="0,6,0,10" Visibility="Collapsed"/>

                <Grid Margin="0,18,0,8">
                  <StackPanel Orientation="Horizontal">
                    <TextBlock Text="RAIN + AMBIENCE" Style="{StaticResource Section}" Margin="0"/>
                    <Border Style="{StaticResource Pill}" Margin="10,0,0,0" Background="#100C10" BorderBrush="#24171B">
                      <TextBlock Text="90-SECOND LOOPS" Foreground="#857975" FontSize="8.5" FontWeight="SemiBold"/>
                    </Border>
                  </StackPanel>
                  <TextBlock Text="CURATED ONLINE" Foreground="#574F4D" FontSize="8.5" FontWeight="SemiBold" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                </Grid>
                <TextBlock Text="Found online for this setup. SET BG grabs a 90-second section and builds a seamless loop, so a ten-hour video does not fill your drive." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                <WrapPanel x:Name="RainPanel"/>
              </StackPanel>
            </ScrollViewer>

            <ScrollViewer x:Name="PageCur" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel Margin="30,22,30,28">
                <Grid Margin="0,0,0,16">
                  <StackPanel Margin="0,0,205,0">
                    <TextBlock Text="PERSONALIZE  /  CURSORS" Style="{StaticResource PageKicker}"/>
                    <TextBlock Text="Cursors" Style="{StaticResource PageTitle}"/>
                    <TextBlock Text="Five generated sets, any pack you download, or a pointer you draw yourself. Auto-match keeps everything on palette." Style="{StaticResource PageSub}"/>
                  </StackPanel>
                  <Border Style="{StaticResource Pill}" HorizontalAlignment="Right" VerticalAlignment="Center" Background="#121014" BorderBrush="#2A1C21">
                    <StackPanel Orientation="Horizontal">
                      <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                      <TextBlock Text="WINDOWS SCHEME" Foreground="#9A8D89" FontSize="8.5" FontWeight="SemiBold"/>
                    </StackPanel>
                  </Border>
                </Grid>

                <Border Style="{StaticResource InnerCard}" Padding="12,10" Margin="0,0,0,16" Background="#0D0A0D">
                  <StackPanel Orientation="Horizontal">
                    <Border Width="24" Height="24" CornerRadius="7" Background="#1B0D12" BorderBrush="#3A1A22" BorderThickness="1" Margin="0,0,10,0">
                      <Path Data="M4,3 L18,9 L12,11 L10,18 Z" Stroke="#D94A58" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <TextBlock x:Name="CursorNow" Text="current: checking..." Foreground="#9A8D89" FontSize="10.5" VerticalAlignment="Center"/>
                  </StackPanel>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,0,0,16">
                  <StackPanel>
                    <TextBlock Text="CURSOR SHAPE" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="Classic recolors the original Windows arrows. Dot, Ring, Cross and Blade are drawn fresh, each with a matching hand." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                    <WrapPanel x:Name="ShapePanel"/>
                  </StackPanel>
                </Border>

                <Grid Margin="0,2,0,9">
                  <TextBlock Text="CURSOR LIBRARY" Style="{StaticResource Section}" Margin="0"/>
                  <TextBlock Text="APPLY INSTANTLY" Foreground="#574F4D" FontSize="8.5" FontWeight="SemiBold" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                </Grid>
                <WrapPanel x:Name="CurPanel"/>

                <Border Style="{StaticResource Card}" Margin="0,8,0,16" Background="#0E0A0E" BorderBrush="#2D191F">
                  <StackPanel>
                    <TextBlock Text="DRAW YOUR OWN CURSOR" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="Sketch a pointer in the grid, set the hotspot where it should click, then build a real .cur set using the active palette." Style="{StaticResource Hint}" Margin="0,0,0,14"/>
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="300"/>
                        <ColumnDefinition Width="*"/>
                      </Grid.ColumnDefinitions>
                      <Border Width="286" Height="286" Background="#08070A" BorderBrush="#332026" BorderThickness="1" CornerRadius="10" Padding="14">
                        <Border Background="{StaticResource EditorGrid}" CornerRadius="6">
                          <Canvas x:Name="CursorDrawCanvas" Width="256" Height="256" Background="Transparent" ClipToBounds="True" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                      </Border>
                      <StackPanel Grid.Column="1" Margin="20,0,0,0">
                        <WrapPanel>
                          <Button x:Name="BtnCurDraw" Content="START DRAWING" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,8"/>
                          <Button x:Name="BtnCurHotspot" Content="SET HOTSPOT" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                          <Button x:Name="BtnCurUndo" Content="UNDO" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                          <Button x:Name="BtnCurClear" Content="CLEAR" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                        </WrapPanel>
                        <StackPanel Width="320" Margin="0,8,0,8" HorizontalAlignment="Left">
                          <TextBlock Text="BRUSH  /  LOGICAL PIXELS" Style="{StaticResource FieldLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="34"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="CurDrawBrush" Minimum="1" Maximum="12" Value="3" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="CurDrawBrushVal" Grid.Column="1" Text="3" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                          </Grid>
                        </StackPanel>
                        <TextBlock x:Name="CurHotspotNow" Text="hotspot 5,5" Foreground="#8A7E7A" FontSize="10"/>
                        <Button x:Name="BtnCurBuild" Content="BUILD + USE CURSOR" Width="210" Height="38" Style="{StaticResource Accent}" HorizontalAlignment="Left" Margin="0,12,0,0"/>
                        <TextBlock x:Name="CurDrawStatus" Text="ready - draw an arrow or any pointer" Foreground="#6E6461" FontSize="10" Margin="0,10,0,0" TextWrapping="Wrap"/>
                        <TextBlock Text="The outline is added automatically and the two theme colors become a gradient. A one-point click makes a dot; the hotspot marker is red." Style="{StaticResource Hint}" Margin="0,8,0,0"/>
                      </StackPanel>
                    </Grid>
                  </StackPanel>
                </Border>

                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="16"/>
                    <ColumnDefinition Width="*"/>
                  </Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0">
                    <Border Style="{StaticResource Card}" Margin="0,0,0,16">
                      <StackPanel>
                        <TextBlock Text="OPTIONS" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <CheckBox x:Name="AutoCursor" Content="Auto-match the cursor to the widget theme"/>
                        <TextBlock Text="Uses the active palette's two-tone cursor preset whenever the theme changes." Style="{StaticResource Hint}" Margin="0,5,0,0"/>
                        <TextBlock Text="INSTALLED CURSOR SCHEMES" Style="{StaticResource Section}"/>
                        <TextBlock Text="Every scheme already registered in Windows. Pick one and apply it instantly - no reboot." Style="{StaticResource Hint}" Margin="0,0,0,8"/>
                        <ComboBox x:Name="SchemeBox" Margin="0,0,0,8"/>
                        <StackPanel Orientation="Horizontal">
                          <Button x:Name="BtnApplyScheme" Content="APPLY SCHEME" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnRefreshSchemes" Content="REFRESH" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnRestoreCur" Content="RESTORE ORIGINAL" Height="34" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                  <StackPanel Grid.Column="2">
                    <Border Style="{StaticResource Card}" Margin="0,0,0,16">
                      <StackPanel>
                        <TextBlock Text="ADD A PACK" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock Text="Point at a folder you downloaded. Arrow, Hand, IBeam, Wait, Crosshair, resize and more are auto-mapped by filename." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                        <Button x:Name="BtnInstallPack" Content="INSTALL PACK FOLDER..." Height="34" Style="{StaticResource Ghost}" HorizontalAlignment="Left" Margin="0,0,0,8"/>
                        <Button x:Name="BtnImportCur" Content="IMPORT ONE .CUR / .ANI" Height="34" Style="{StaticResource Ghost}" HorizontalAlignment="Left" Margin="0,0,0,8"/>
                        <Button x:Name="BtnMoreCur" Content="BROWSE CURSOR SITES" Height="34" Style="{StaticResource Ghost}" HorizontalAlignment="Left"/>
                        <TextBlock Text="The original scheme is always one click away." Style="{StaticResource Hint}" Margin="0,10,0,0"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                </Grid>
              </StackPanel>
            </ScrollViewer>

            <ScrollViewer x:Name="PageCross" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel Margin="30,22,30,28">
                <Grid Margin="0,0,0,16">
                  <StackPanel Margin="0,0,205,0">
                    <TextBlock Text="AIM  /  CROSSHAIR" Style="{StaticResource PageKicker}"/>
                    <TextBlock Text="Crosshair" Style="{StaticResource PageTitle}"/>
                    <TextBlock Text="A click-through overlay for games. It stays centered and never takes mouse or keyboard input. Borderless or windowed games work best." Style="{StaticResource PageSub}"/>
                  </StackPanel>
                  <Border Style="{StaticResource Pill}" HorizontalAlignment="Right" VerticalAlignment="Center" Background="#121014" BorderBrush="#2A1C21">
                    <StackPanel Orientation="Horizontal">
                      <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                      <TextBlock Text="CTRL + ALT + X  TO HIDE" Foreground="#9A8D89" FontSize="8.5" FontWeight="SemiBold"/>
                    </StackPanel>
                  </Border>
                </Grid>

                <Border Style="{StaticResource Card}" Padding="20">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="290"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Border Width="276" Height="276" Background="#08070A" BorderBrush="#332026" BorderThickness="1" CornerRadius="10" Padding="12">
                      <Grid Background="{StaticResource EditorGrid}">
                        <Ellipse Width="206" Height="206" Stroke="#2A161C" StrokeThickness="1" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        <Ellipse Width="112" Height="112" Stroke="#24151A" StrokeThickness="1" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        <Canvas x:Name="CrossPreview" Width="230" Height="230" Background="Transparent" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Grid>
                    </Border>
                    <StackPanel Grid.Column="1" Margin="24,0,0,0">
                      <TextBlock Text="SHAPE" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                      <ComboBox x:Name="CrossStyleBox" Width="190" HorizontalAlignment="Left"/>

                      <TextBlock Text="COLOR" Style="{StaticResource Section}" Margin="0,14,0,4"/>
                      <StackPanel Orientation="Horizontal">
                        <TextBox x:Name="CrossColorBox" Width="102" Height="34" Text="#38BDF8" FontSize="11"/>
                        <TextBlock Text="hex, e.g. #38BDF8" Style="{StaticResource Hint}" VerticalAlignment="Center" Margin="10,0,0,0"/>
                      </StackPanel>
                      <WrapPanel x:Name="CrossSwatches" Margin="0,9,0,0"/>

                      <Grid Margin="0,14,0,0">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="18"/>
                          <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel>
                          <TextBlock Text="SHAPE SIZE" Style="{StaticResource FieldLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="32"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="CrossSize" Minimum="4" Maximum="48" Value="18" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="CrossSizeVal" Grid.Column="1" Text="18" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                          </Grid>
                        </StackPanel>
                        <StackPanel Grid.Column="2">
                          <TextBlock Text="GAP" Style="{StaticResource FieldLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="32"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="CrossGap" Minimum="0" Maximum="24" Value="6" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="CrossGapVal" Grid.Column="1" Text="6" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                          </Grid>
                        </StackPanel>
                      </Grid>
                      <Grid Margin="0,8,0,0">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="18"/>
                          <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel>
                          <TextBlock Text="THICKNESS" Style="{StaticResource FieldLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="32"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="CrossThick" Minimum="1" Maximum="8" Value="2" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="CrossThickVal" Grid.Column="1" Text="2" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                          </Grid>
                        </StackPanel>
                        <StackPanel Grid.Column="2">
                          <TextBlock Text="OPACITY" Style="{StaticResource FieldLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="32"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="CrossOpacity" Minimum="20" Maximum="100" Value="90" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="CrossOpacityVal" Grid.Column="1" Text="90" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                          </Grid>
                        </StackPanel>
                      </Grid>
                      <CheckBox x:Name="CrossOutline" Content="Black outline so it stays visible on bright scenes" IsChecked="True" Margin="0,12,0,0"/>
                      <CheckBox x:Name="CrossPumpChk" Content="Pump when you click (left, right or middle) firing" IsChecked="True" Margin="0,6,0,0"/>
                      <Grid Margin="0,4,0,0">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="54"/>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="34"/>
                        </Grid.ColumnDefinitions>
                        <TextBlock Text="pump" Foreground="#8A7E7A" FontSize="10" VerticalAlignment="Center"/>
                        <Slider x:Name="CrossPumpScale" Grid.Column="1" Minimum="110" Maximum="180" Value="134" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                        <TextBlock x:Name="CrossPumpVal" Grid.Column="2" Text="134" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                      </Grid>
                      <CheckBox x:Name="CrossAutoColor" Content="Crosshair color follows the widget palette" Margin="0,6,0,0"/>

                      <StackPanel Orientation="Horizontal" Margin="0,16,0,0">
                        <Button x:Name="BtnCrossShow" Content="SHOW CROSSHAIR" Height="36" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                        <Button x:Name="BtnCrossStop" Content="HIDE" Width="88" Height="36" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
                        <Button x:Name="BtnCrossSave" Content="SAVE" Width="88" Height="36" Style="{StaticResource Ghost}"/>
                      </StackPanel>
                      <TextBlock x:Name="CrossStatus" Text="checking..." Foreground="#6E6461" FontSize="10" Margin="0,10,0,0" TextWrapping="Wrap"/>
                      <TextBlock Text="The overlay runs as a separate topmost window. Ctrl+Alt+X hides/shows it, Ctrl+Alt+Q quits it, and HIDE stops the process." Style="{StaticResource Hint}" Margin="0,6,0,0"/>
                    </StackPanel>
                  </Grid>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                  <StackPanel>
                    <TextBlock Text="DRAW YOUR OWN CROSSHAIR" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="Turn drawing on and drag on the preview box. The overlay uses the same strokes at the custom size below; color and outline follow this page." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                    <WrapPanel>
                      <Button x:Name="BtnCrossDraw" Content="DRAW ON PREVIEW" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnCrossUndo" Content="UNDO STROKE" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnCrossClear" Content="CLEAR DRAWING" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnCrossUse" Content="USE CUSTOM" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                    </WrapPanel>
                    <WrapPanel Margin="0,4,0,0">
                      <StackPanel Width="280" Margin="0,0,18,10">
                        <TextBlock Text="BRUSH" Style="{StaticResource FieldLabel}"/>
                        <Grid>
                          <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="34"/>
                          </Grid.ColumnDefinitions>
                          <Slider x:Name="CrossBrush" Minimum="1" Maximum="20" Value="4" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                          <TextBlock x:Name="CrossBrushVal" Grid.Column="1" Text="4" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                        </Grid>
                      </StackPanel>
                      <StackPanel Width="280" Margin="0,0,18,10">
                        <TextBlock Text="CUSTOM SIZE  /  PIXELS" Style="{StaticResource FieldLabel}"/>
                        <Grid>
                          <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="34"/>
                          </Grid.ColumnDefinitions>
                          <Slider x:Name="CrossCustomSize" Minimum="24" Maximum="220" Value="120" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                          <TextBlock x:Name="CrossCustomSizeVal" Grid.Column="1" Text="120" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                        </Grid>
                      </StackPanel>
                    </WrapPanel>
                    <TextBlock x:Name="CrossDrawStatus" Text="drawing is empty - turn it on and sketch a crosshair" Foreground="#6E6461" FontSize="10" Margin="0,2,0,0"/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </ScrollViewer>

            <ScrollViewer x:Name="PageWg" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel Margin="30,22,30,28">
                <Grid Margin="0,0,0,16">
                  <StackPanel Margin="0,0,205,0">
                    <TextBlock Text="DESKTOP  /  WIDGETS" Style="{StaticResource PageKicker}"/>
                    <TextBlock Text="Widgets" Style="{StaticResource PageTitle}"/>
                    <TextBlock Text="Twelve desktop widgets, eight visual styles, and full control over fonts, shape, opacity, drives, notes, countdown and launch tiles." Style="{StaticResource PageSub}"/>
                  </StackPanel>
                  <Border Style="{StaticResource Pill}" HorizontalAlignment="Right" VerticalAlignment="Center" Background="#121014" BorderBrush="#2A1C21">
                    <StackPanel Orientation="Horizontal">
                      <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                      <TextBlock Text="RAINMETER" Foreground="#9A8D89" FontSize="8.5" FontWeight="SemiBold"/>
                    </StackPanel>
                  </Border>
                </Grid>

                <Border Style="{StaticResource InnerCard}" Padding="12,10" Margin="0,0,0,16" Background="#0D0A0D">
                  <TextBlock x:Name="WidgetNow" Text="checking..." Foreground="#9A8D89" FontSize="10.5"/>
                </Border>

                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock Text="WIDGET STYLE" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="A style sets the corner radius, panel opacity, tag visibility and font pairing for every widget at once." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                    <WrapPanel x:Name="WgStylePanel"/>
                  </StackPanel>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                  <StackPanel>
                    <TextBlock Text="WIDGETS" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="Clock, System, Player and Visualizer are on by default. The rest are one click away, and every widget reads the same palette." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                    <WrapPanel x:Name="WgListPanel"/>
                    <StackPanel Orientation="Horizontal" Margin="0,2,0,0">
                      <Button x:Name="BtnWgArrange" Content="ARRANGE WIDGETS" Width="154" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
                      <Button x:Name="BtnWgRefresh" Content="REFRESH RAINMETER" Width="164" Height="34" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </StackPanel>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                  <StackPanel>
                    <TextBlock Text="WIDGET OPTIONS" Style="{StaticResource Section}" Margin="0,0,0,6"/>
                    <WrapPanel>
                      <StackPanel Width="168" Margin="0,0,10,10">
                        <TextBlock Text="CLOCK FORMAT" Style="{StaticResource FieldLabel}"/>
                        <ComboBox x:Name="WgClockFmt"/>
                      </StackPanel>
                      <StackPanel Width="168" Margin="0,0,10,10">
                        <TextBlock Text="DATE FORMAT" Style="{StaticResource FieldLabel}"/>
                        <ComboBox x:Name="WgDateFmt"/>
                      </StackPanel>
                      <StackPanel Width="100" Margin="0,0,10,10">
                        <TextBlock Text="SYSTEM DRIVE" Style="{StaticResource FieldLabel}"/>
                        <TextBox x:Name="WgDrive1" Height="34"/>
                      </StackPanel>
                      <StackPanel Width="100" Margin="0,0,10,10">
                        <TextBlock Text="DATA DRIVE" Style="{StaticResource FieldLabel}"/>
                        <TextBox x:Name="WgDrive2" Height="34"/>
                      </StackPanel>
                      <StackPanel Width="160" Margin="0,0,10,10">
                        <TextBlock Text="COUNTDOWN DATE" Style="{StaticResource FieldLabel}"/>
                        <TextBox x:Name="WgCountTarget" Height="34"/>
                      </StackPanel>
                      <StackPanel Width="180" Margin="0,0,10,10">
                        <TextBlock Text="COUNTDOWN LABEL" Style="{StaticResource FieldLabel}"/>
                        <TextBox x:Name="WgCountLabel" Height="34"/>
                      </StackPanel>
                    </WrapPanel>

                    <TextBlock Text="NOTES TEXT" Style="{StaticResource FieldLabel}" Margin="0,4,0,0"/>
                    <TextBox x:Name="WgNotes" Height="68" Margin="0,0,0,12" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"/>

                    <WrapPanel>
                      <StackPanel Width="230" Margin="0,0,12,10">
                        <TextBlock Text="INTERFACE FONT" Style="{StaticResource FieldLabel}"/>
                        <ComboBox x:Name="WgFontUI"/>
                      </StackPanel>
                      <StackPanel Width="230" Margin="0,0,12,10">
                        <TextBlock Text="DISPLAY FONT" Style="{StaticResource FieldLabel}"/>
                        <ComboBox x:Name="WgFontDisplay"/>
                      </StackPanel>
                    </WrapPanel>

                    <Grid Margin="0,4,0,2">
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="64"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="36"/>
                      </Grid.ColumnDefinitions>
                      <TextBlock Text="corner" Foreground="#8A7E7A" FontSize="10" VerticalAlignment="Center"/>
                      <Slider x:Name="WgCorner" Grid.Column="1" Minimum="0" Maximum="28" Value="12" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                      <TextBlock x:Name="WgCornerVal" Grid.Column="2" Text="12" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                    </Grid>
                    <Grid Margin="0,0,0,8">
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="64"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="36"/>
                      </Grid.ColumnDefinitions>
                      <TextBlock Text="opacity" Foreground="#8A7E7A" FontSize="10" VerticalAlignment="Center"/>
                      <Slider x:Name="WgOpacity" Grid.Column="1" Minimum="20" Maximum="100" Value="74" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                      <TextBlock x:Name="WgOpacityVal" Grid.Column="2" Text="74" Foreground="#B9ACA8" FontSize="10" VerticalAlignment="Center" HorizontalAlignment="Right"/>
                    </Grid>
                    <TextBlock Text="Tag labels and the accent stripe can be hidden by a style. Fonts and colors come from the active palette." Style="{StaticResource Hint}" Margin="0,0,0,12"/>
                    <StackPanel Orientation="Horizontal">
                      <Button x:Name="BtnWgApply" Content="APPLY WIDGET OPTIONS" Width="200" Height="36" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                      <Button x:Name="BtnWgJson" Content="OPEN widgets.json" Width="160" Height="36" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </StackPanel>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                  <StackPanel>
                    <TextBlock Text="WIDGET PACKS" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                    <TextBlock Text="Load an installed skin, import a pack folder or .zip, or download one from a direct link. Archives with executable files are rejected; packs that contain commands or plugins must be reviewed and trusted before LOAD will enable them." Style="{StaticResource Hint}" Margin="0,0,0,10" TextWrapping="Wrap"/>
                    <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                      <ComboBox x:Name="PackBox" Width="340" Margin="0,0,8,0"/>
                      <Button x:Name="BtnPackLoad" Content="LOAD" Width="80" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                      <Button x:Name="BtnPackRefresh" Content="REFRESH" Width="92" Height="34" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                    <WrapPanel>
                      <Button x:Name="BtnPackTrust" Content="TRUST PACK..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnPackFolder" Content="IMPORT FOLDER..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnPackZip" Content="IMPORT .ZIP..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnPackDownload" Content="DOWNLOAD PACK..." Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                      <Button x:Name="BtnPackOpen" Content="OPEN SKINS FOLDER" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                    </WrapPanel>
                    <TextBlock Text="Rainmeter .rmskin installers are supported by Rainmeter itself - use OPEN SKINS FOLDER for those, then REFRESH." Style="{StaticResource Hint}" Margin="0,0,0,8"/>
                    <TextBlock x:Name="PackStatus" Text="ready" Foreground="#6E6461" FontSize="10"/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </ScrollViewer>

            <ScrollViewer x:Name="PageSys" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
              <StackPanel Margin="30,22,30,28">
                <Grid Margin="0,0,0,16">
                  <StackPanel Margin="0,0,205,0">
                    <TextBlock Text="WINDOWS  /  DESKTOP LOOK" Style="{StaticResource PageKicker}"/>
                    <TextBlock Text="Desktop Look" Style="{StaticResource PageTitle}"/>
                    <TextBlock Text="Start menu, taskbar, palette and wallpaper. Windows stays native; the accent and the atmosphere follow your theme." Style="{StaticResource PageSub}"/>
                  </StackPanel>
                  <Border Style="{StaticResource Pill}" HorizontalAlignment="Right" VerticalAlignment="Center" Background="#121014" BorderBrush="#2A1C21">
                    <StackPanel Orientation="Horizontal">
                      <Ellipse Width="5" Height="5" Fill="#D92A3B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                      <TextBlock Text="NATIVE WINDOWS 10" Foreground="#9A8D89" FontSize="8.5" FontWeight="SemiBold"/>
                    </StackPanel>
                  </Border>
                </Grid>

                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="1.06*"/>
                    <ColumnDefinition Width="16"/>
                    <ColumnDefinition Width="1*"/>
                  </Grid.ColumnDefinitions>

                  <StackPanel Grid.Column="0">
                    <Border Style="{StaticResource Card}">
                      <StackPanel>
                        <TextBlock Text="WINDOWS APPEARANCE" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock Text="Windows 10 Start follows dark mode and transparency. Apply both, then restart Explorer if it does not refresh." Style="{StaticResource Hint}" Margin="0,0,0,8"/>
                        <CheckBox x:Name="DarkCheck" Content="Dark mode (Start menu, taskbar, apps)"/>
                        <CheckBox x:Name="TransCheck" Content="Transparency effects (acrylic Start menu)"/>
                        <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                          <Button x:Name="BtnApplyLook" Content="APPLY LOOK" Width="124" Height="36" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnRestartExp" Content="RESTART EXPLORER" Width="150" Height="36" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                      </StackPanel>
                    </Border>

                    <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                      <StackPanel>
                        <TextBlock Text="START MENU" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock Text="Match the Start menu and taskbar accent to the widget color, or strip out Microsoft's app suggestions. Windows 10 will not take a custom Start background without a third-party shell." Style="{StaticResource Hint}" Margin="0,0,0,8"/>
                        <CheckBox x:Name="StartAccentChk" Content="Start + taskbar accent follows the widget color" Margin="0,0,0,8"/>
                        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                          <Button x:Name="BtnStartAccent" Content="APPLY ACCENT NOW" Width="158" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnStartClean" Content="CLEAN SUGGESTIONS" Width="158" Height="34" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                          <Button x:Name="BtnStartReset" Content="RESET SUGGESTIONS" Width="158" Height="34" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnStartSettings" Content="START SETTINGS" Width="150" Height="34" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                          <Button x:Name="BtnOpenStart" Content="OPEN TESHI START" Width="164" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnStartFolder" Content="EDIT PINNED APPS" Width="158" Height="34" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                        <TextBlock Text="Teshii Start runs with Ctrl+Alt+S. Search every installed app, pin your own tiles in pinned.json, and use a themed power menu. Windows Start is untouched." Style="{StaticResource Hint}" Margin="0,2,0,0"/>
                        <TextBlock x:Name="StartStatus" Text="checking..." Foreground="#6E6461" FontSize="10" Margin="0,8,0,0"/>
                      </StackPanel>
                    </Border>

                    <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                      <StackPanel>
                        <TextBlock Text="TASKBAR" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TtbStatus" Text="checking..." Foreground="#B9ACA8" FontSize="10.5" Margin="0,0,0,10"/>
                        <StackPanel Orientation="Horizontal">
                          <Button x:Name="BtnBlur" Content="BLUR / TRANSLUCENT" Width="158" Height="34" Style="{StaticResource Accent}" Margin="0,0,8,0"/>
                          <Button x:Name="BtnTaskbarOff" Content="WINDOWS DEFAULT" Width="150" Height="34" Style="{StaticResource Ghost}"/>
                        </StackPanel>
                      </StackPanel>
                    </Border>
                  </StackPanel>

                  <StackPanel Grid.Column="2">
                    <Border Style="{StaticResource Card}">
                      <StackPanel>
                        <TextBlock Text="WIDGET COLORS" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock Text="Recolors the Rainmeter clock / system / player / spectrum. The wallpaper is never tinted." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                        <WrapPanel x:Name="ThemePanel"/>
                        <StackPanel Orientation="Horizontal" Margin="0,6,0,0">
                          <Button x:Name="BtnCustomColor" Content="PICK CUSTOM COLOR" Width="168" Height="33" Style="{StaticResource Ghost}" Margin="0,0,10,0"/>
                          <TextBlock x:Name="CustomNow" Text="any accent color, auto-derived panel + highlight" Foreground="#8A7E7A" FontSize="9" VerticalAlignment="Center" TextWrapping="Wrap" MaxWidth="168"/>
                        </StackPanel>
                        <TextBlock x:Name="ThemeNow" Foreground="#6E6461" FontSize="10" Margin="0,10,0,0"/>
                        <Button x:Name="BtnMatchPalette" Content="MATCH WALLPAPER NOW" Width="196" Height="36" Style="{StaticResource Ghost}" HorizontalAlignment="Left" Margin="0,10,0,0"/>
                        <CheckBox x:Name="AutoTheme" Content="Auto-build the full palette from each new wallpaper" Margin="0,10,0,0"/>
                        <TextBlock Text="Auto rebuilds widget colors, Start accent, cursor tint and crosshair color from the wallpaper. Wallpaper pixels are never changed." Style="{StaticResource Hint}" Margin="0,4,0,0"/>
                      </StackPanel>
                    </Border>

                    <Border Style="{StaticResource Card}" Margin="0,16,0,0">
                      <StackPanel>
                        <TextBlock Text="WALLPAPER" Style="{StaticResource Section}" Margin="0,0,0,4"/>
                        <TextBlock Text="Applying a channel clip builds a seamless loop and adds it to Lively. OLD WALLPAPER returns to the blue mountain." Style="{StaticResource Hint}" Margin="0,0,0,10"/>
                        <WrapPanel>
                          <Button x:Name="BtnOldBg2" Content="OLD BLUE WALLPAPER" Height="36" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                          <Button x:Name="BtnCarScene" Content="RAIN CITY CAR SCENE" Height="36" Style="{StaticResource Accent}" Margin="0,0,8,8"/>
                          <Button x:Name="BtnOpenLively" Content="OPEN LIVELY" Height="36" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                        </WrapPanel>
                        <Border Style="{StaticResource InnerCard}" Margin="0,4,0,0" Padding="10,8" Background="#0B080B">
                          <TextBlock Text="To pin the studio itself: right-click Teshii Studio in the Start app list and choose Pin to Start." Style="{StaticResource Hint}" Foreground="#6E6461"/>
                        </Border>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                </Grid>
              </StackPanel>
            </ScrollViewer>

            <Grid x:Name="WallpaperPreview" Visibility="Collapsed" Panel.ZIndex="40">
              <Border x:Name="PreviewScrim" Background="#EA060507"/>
              <Border x:Name="PreviewCard" MaxWidth="920" MaxHeight="600" MinHeight="470" Margin="38" HorizontalAlignment="Stretch" VerticalAlignment="Stretch" Background="#0D0A0D" BorderBrush="#421C25" BorderThickness="1" CornerRadius="14">
                <Border.Effect>
                  <DropShadowEffect BlurRadius="42" ShadowDepth="10" Direction="270" Opacity="0.7" Color="#000000"/>
                </Border.Effect>
                <Border.RenderTransform>
                  <TranslateTransform x:Name="PreviewLift" Y="0"/>
                </Border.RenderTransform>
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="1.46*"/>
                    <ColumnDefinition Width="1*"/>
                  </Grid.ColumnDefinitions>
                  <Border Background="#050405" CornerRadius="14,0,0,14" ClipToBounds="True">
                    <Grid>
                      <Image x:Name="PreviewImage" Stretch="UniformToFill" RenderTransformOrigin="0.5,0.5">
                        <Image.RenderTransform>
                          <ScaleTransform x:Name="PreviewZoom" ScaleX="1" ScaleY="1"/>
                        </Image.RenderTransform>
                      </Image>
                      <Border Background="{StaticResource ScrimFill}"/>
                      <Border Style="{StaticResource Pill}" Background="#CC0A0809" BorderBrush="#5A2630" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="18" Padding="10,4">
                        <TextBlock x:Name="PreviewBadge" Text="1080P" Foreground="#FFE9E6" FontSize="8.5" FontWeight="SemiBold"/>
                      </Border>
                      <StackPanel VerticalAlignment="Bottom" Margin="20,0,20,18">
                        <TextBlock Text="CLICK SET AS WALLPAPER TO BUILD A SEAMLESS LOOP" Foreground="#D8CCC7" FontSize="8.5" FontWeight="SemiBold"/>
                      </StackPanel>
                    </Grid>
                  </Border>
                  <Grid Grid.Column="1" Margin="26,22,26,24">
                    <Grid.RowDefinitions>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="*"/>
                      <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <Grid>
                      <StackPanel>
                        <TextBlock Text="WALLPAPER PREVIEW" Style="{StaticResource PageKicker}" Margin="0,0,0,4"/>
                        <TextBlock x:Name="PreviewTitle" Text="Wallpaper" Foreground="#F5EFEA" FontFamily="Bahnschrift" FontSize="21" FontWeight="Light" TextWrapping="Wrap"/>
                      </StackPanel>
                      <Button x:Name="BtnPreviewClose" Style="{StaticResource Caption}" HorizontalAlignment="Right" VerticalAlignment="Top" ToolTip="Close preview">
                        <Path Data="M5,5 L15,15 M15,5 L5,15" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
                      </Button>
                    </Grid>
                    <TextBlock x:Name="PreviewMeta" Grid.Row="1" Text="" Foreground="#9A8D89" FontSize="10" Margin="0,8,0,0" TextWrapping="Wrap"/>
                    <TextBlock x:Name="PreviewDesc" Grid.Row="2" Text="" Style="{StaticResource Hint}" Margin="0,12,0,0"/>
                    <StackPanel Grid.Row="3" Margin="0,16,0,0">
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0">
                          <TextBlock Text="FORMAT" Style="{StaticResource FieldLabel}"/>
                          <TextBlock Text="1080P MP4" Foreground="#D8CCC7" FontSize="10"/>
                        </StackPanel>
                        <StackPanel Grid.Column="1">
                          <TextBlock Text="LOOP" Style="{StaticResource FieldLabel}"/>
                          <TextBlock Text="90 SECONDS" Foreground="#D8CCC7" FontSize="10"/>
                        </StackPanel>
                        <StackPanel Grid.Column="2">
                          <TextBlock Text="ENGINE" Style="{StaticResource FieldLabel}"/>
                          <TextBlock Text="LIVELY" Foreground="#D8CCC7" FontSize="10"/>
                        </StackPanel>
                      </Grid>
                      <Border Height="1" Background="#22161A" Margin="0,16,0,14"/>
                      <TextBlock Text="SET AS WALLPAPER trims a section, builds a seamless loop, and hands it to Lively. The original video is never modified." Style="{StaticResource Hint}" Foreground="#7F7470"/>
                    </StackPanel>
                    <StackPanel Grid.Row="4" Margin="0,18,0,0">
                      <Button x:Name="BtnPreviewSet" Content="SET AS WALLPAPER" Height="38" Style="{StaticResource Accent}" HorizontalAlignment="Stretch"/>
                      <Grid Margin="0,8,0,0">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="8"/>
                          <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <Button x:Name="BtnPreviewDl" Content="DOWNLOAD 1080P" Height="34" Style="{StaticResource Ghost}"/>
                        <Button x:Name="BtnPreviewYt" Grid.Column="2" Content="OPEN ON YOUTUBE" Height="34" Style="{StaticResource Ghost}"/>
                      </Grid>
                    </StackPanel>
                  </Grid>
                </Grid>
              </Border>
            </Grid>
          </Grid>
        </Grid>

        <Border Grid.Row="2" Background="#0B090C" BorderBrush="#1E1418" BorderThickness="0,1,0,0" CornerRadius="0,0,14,14" Padding="18,7,18,7">
          <Grid>
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <StackPanel VerticalAlignment="Center">
              <ProgressBar x:Name="BusyBar" Height="3" IsIndeterminate="True" Visibility="Collapsed" Margin="0,0,0,5"/>
              <TextBlock x:Name="StatusText" Text="Ready." Foreground="#8A7E7A" FontSize="9.5" TextWrapping="Wrap"/>
            </StackPanel>
            <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
              <TextBlock Text="TESHIISAN" Foreground="#5A5150" FontFamily="Bahnschrift" FontSize="9" FontWeight="SemiBold"/>
              <TextBlock Text="  //  " Foreground="#3C3433" FontSize="9"/>
              <TextBlock Text="STUDIO 2.0" Foreground="#5A5150" FontSize="8.5" FontWeight="SemiBold"/>
            </StackPanel>
          </Grid>
        </Border>
      </Grid>
    </Border>
  </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)
function Find([string]$n) { $win.FindName($n) }

$Header = Find 'Header'
$BtnMin = Find 'BtnMin'; $BtnClose = Find 'BtnClose'
$TabWp = Find 'TabWp'; $TabCur = Find 'TabCur'; $TabCross = Find 'TabCross'; $TabSys = Find 'TabSys'
$TabWg = Find 'TabWg'
$PageWp = Find 'PageWp'; $PageCur = Find 'PageCur'; $PageCross = Find 'PageCross'; $PageSys = Find 'PageSys'
$PageWg = Find 'PageWg'
$WgStylePanel = Find 'WgStylePanel'; $WgListPanel = Find 'WgListPanel'; $WidgetNow = Find 'WidgetNow'
$WgClockFmt = Find 'WgClockFmt'; $WgDateFmt = Find 'WgDateFmt'
$WgDrive1 = Find 'WgDrive1'; $WgDrive2 = Find 'WgDrive2'
$WgCountTarget = Find 'WgCountTarget'; $WgCountLabel = Find 'WgCountLabel'; $WgNotes = Find 'WgNotes'
$WgFontUI = Find 'WgFontUI'; $WgFontDisplay = Find 'WgFontDisplay'
$WgCorner = Find 'WgCorner'; $WgCornerVal = Find 'WgCornerVal'
$WgOpacity = Find 'WgOpacity'; $WgOpacityVal = Find 'WgOpacityVal'
$BtnWgApply = Find 'BtnWgApply'; $BtnWgArrange = Find 'BtnWgArrange'; $BtnWgRefresh = Find 'BtnWgRefresh'
$BtnWgJson = Find 'BtnWgJson'
$PackBox = Find 'PackBox'; $BtnPackLoad = Find 'BtnPackLoad'; $BtnPackRefresh = Find 'BtnPackRefresh'
$BtnPackFolder = Find 'BtnPackFolder'; $BtnPackZip = Find 'BtnPackZip'; $BtnPackDownload = Find 'BtnPackDownload'
$BtnPackOpen = Find 'BtnPackOpen'; $BtnPackTrust = Find 'BtnPackTrust'; $PackStatus = Find 'PackStatus'
$SearchBox = Find 'SearchBox'; $SearchHint = Find 'SearchHint'
$TypeBox = Find 'TypeBox'; $SortBox = Find 'SortBox'
$WpPanel = Find 'WpPanel'; $WpCount = Find 'WpCount'; $MoreBtn = Find 'MoreBtn'
$BtnOldBg = Find 'BtnOldBg'; $BtnDownloads = Find 'BtnDownloads'
$CustomUrlBox = Find 'CustomUrlBox'; $CustomUrlHint = Find 'CustomUrlHint'; $CustomLenBox = Find 'CustomLenBox'
$BtnCustomUrl = Find 'BtnCustomUrl'; $BtnCustomVideo = Find 'BtnCustomVideo'; $BtnCustomPhoto = Find 'BtnCustomPhoto'
$BtnRainSearch = Find 'BtnRainSearch'; $CustomStatus = Find 'CustomStatus'; $RainPanel = Find 'RainPanel'
$CurPanel = Find 'CurPanel'; $AutoCursor = Find 'AutoCursor'; $CursorNow = Find 'CursorNow'
$ShapePanel = Find 'ShapePanel'
$CursorDrawCanvas = Find 'CursorDrawCanvas'; $CurDrawBrush = Find 'CurDrawBrush'; $CurDrawBrushVal = Find 'CurDrawBrushVal'
$CurHotspotNow = Find 'CurHotspotNow'; $BtnCurDraw = Find 'BtnCurDraw'; $BtnCurHotspot = Find 'BtnCurHotspot'
$BtnCurUndo = Find 'BtnCurUndo'; $BtnCurClear = Find 'BtnCurClear'; $BtnCurBuild = Find 'BtnCurBuild'; $CurDrawStatus = Find 'CurDrawStatus'
$SchemeBox = Find 'SchemeBox'; $BtnApplyScheme = Find 'BtnApplyScheme'; $BtnRefreshSchemes = Find 'BtnRefreshSchemes'
$BtnRestoreCur = Find 'BtnRestoreCur'; $BtnInstallPack = Find 'BtnInstallPack'
$BtnImportCur = Find 'BtnImportCur'; $BtnMoreCur = Find 'BtnMoreCur'
$DarkCheck = Find 'DarkCheck'; $TransCheck = Find 'TransCheck'
$BtnApplyLook = Find 'BtnApplyLook'; $BtnRestartExp = Find 'BtnRestartExp'
$TtbStatus = Find 'TtbStatus'; $BtnBlur = Find 'BtnBlur'; $BtnTaskbarOff = Find 'BtnTaskbarOff'
$ThemePanel = Find 'ThemePanel'; $ThemeNow = Find 'ThemeNow'; $AutoTheme = Find 'AutoTheme'
$BtnCustomColor = Find 'BtnCustomColor'; $CustomNow = Find 'CustomNow'
$StartAccentChk = Find 'StartAccentChk'; $StartStatus = Find 'StartStatus'
$BtnStartAccent = Find 'BtnStartAccent'; $BtnStartClean = Find 'BtnStartClean'
$BtnStartReset = Find 'BtnStartReset'; $BtnStartSettings = Find 'BtnStartSettings'
$BtnOpenStart = Find 'BtnOpenStart'; $BtnStartFolder = Find 'BtnStartFolder'
$CrossStyleBox = Find 'CrossStyleBox'; $CrossColorBox = Find 'CrossColorBox'
$CrossSwatches = Find 'CrossSwatches'; $CrossPreview = Find 'CrossPreview'
$CrossSize = Find 'CrossSize'; $CrossSizeVal = Find 'CrossSizeVal'
$CrossGap = Find 'CrossGap'; $CrossGapVal = Find 'CrossGapVal'
$CrossThick = Find 'CrossThick'; $CrossThickVal = Find 'CrossThickVal'
$CrossOpacity = Find 'CrossOpacity'; $CrossOpacityVal = Find 'CrossOpacityVal'
$CrossOutline = Find 'CrossOutline'; $CrossStatus = Find 'CrossStatus'
$CrossPumpChk = Find 'CrossPumpChk'; $CrossPumpScale = Find 'CrossPumpScale'; $CrossPumpVal = Find 'CrossPumpVal'
$CrossAutoColor = Find 'CrossAutoColor'
$BtnCrossShow = Find 'BtnCrossShow'; $BtnCrossStop = Find 'BtnCrossStop'; $BtnCrossSave = Find 'BtnCrossSave'
$CrossBrush = Find 'CrossBrush'; $CrossBrushVal = Find 'CrossBrushVal'
$CrossCustomSize = Find 'CrossCustomSize'; $CrossCustomSizeVal = Find 'CrossCustomSizeVal'
$BtnCrossDraw = Find 'BtnCrossDraw'; $BtnCrossUndo = Find 'BtnCrossUndo'; $BtnCrossClear = Find 'BtnCrossClear'
$BtnCrossUse = Find 'BtnCrossUse'; $CrossDrawStatus = Find 'CrossDrawStatus'
$BtnOldBg2 = Find 'BtnOldBg2'; $BtnOpenLively = Find 'BtnOpenLively'; $BtnCarScene = Find 'BtnCarScene'
$BtnMatchPalette = Find 'BtnMatchPalette'
$StatusText = Find 'StatusText'; $BusyBar = Find 'BusyBar'
$Sidebar = Find 'Sidebar'; $BtnSidebar = Find 'BtnSidebar'; $NavSection = Find 'NavSection'
$NavLblWp = Find 'NavLblWp'; $NavLblCur = Find 'NavLblCur'; $NavLblCross = Find 'NavLblCross'
$NavLblWg = Find 'NavLblWg'; $NavLblSys = Find 'NavLblSys'
$SidebarFooterText = Find 'SidebarFooterText'; $SidebarVersion = Find 'SidebarVersion'
$WallpaperPreview = Find 'WallpaperPreview'; $PreviewScrim = Find 'PreviewScrim'; $PreviewCard = Find 'PreviewCard'
$PreviewImage = Find 'PreviewImage'; $PreviewZoom = Find 'PreviewZoom'; $PreviewLift = Find 'PreviewLift'
$PreviewBadge = Find 'PreviewBadge'; $PreviewTitle = Find 'PreviewTitle'; $PreviewMeta = Find 'PreviewMeta'
$PreviewDesc = Find 'PreviewDesc'; $BtnPreviewSet = Find 'BtnPreviewSet'; $BtnPreviewDl = Find 'BtnPreviewDl'
$BtnPreviewYt = Find 'BtnPreviewYt'; $BtnPreviewClose = Find 'BtnPreviewClose'

$script:StatusText = $StatusText
$script:AutoCursor = $AutoCursor
$script:CursorButtons = @{}
$script:CursorImages = @{}
$script:CursorSubs = @{}
$script:ShapeButtons = @{}
$script:CursorShapes = @('Classic', 'Dot', 'Ring', 'Cross', 'Blade')
$script:ThemeButtons = @{}
$script:busy = $false
$script:job = $null
$script:jobKind = ''
$script:jobTitle = ''
$script:jobId = ''
$script:jobStartedAt = $null
$script:jobTimeoutMinutes = 45
$script:widgetDownload = $null
$script:CrossStrokes = @()
$script:CrossDrawingDirty = $false
$script:CrossDrawingMode = $false
$script:CrossIsDrawing = $false
$script:CrossCurrentStroke = $null
$script:CursorStrokes = @()
$script:CursorDrawMode = $false
$script:CursorHotspotMode = $false
$script:CursorIsDrawing = $false
$script:CursorCurrentStroke = $null
$script:CursorHotspot = @(0.08, 0.08)
$script:sidebarCollapsed = $false
$script:previewItem = $null
$script:gridTimer = $null

# ---------------- crosshair + start menu setup ----------------
$script:CrossCfg = Get-CrosshairSettings
try {
    foreach ($cs in @($script:CrossCfg['drawing'])) {
        if ($null -eq $cs) { continue }
        $pts = @()
        foreach ($p in @($cs.points)) {
            if ($null -eq $p) { continue }
            $pts += ,@([double]$p[0], [double]$p[1])
        }
        if ($pts.Count) { $pts = Repair-FlattenedStroke $pts }
        if ($pts.Count) { $script:CrossStrokes += [pscustomobject]@{ points = $pts; width = [double]$cs.width } }
    }
} catch {
    $script:StartupWarnings += 'The saved crosshair drawing was malformed and could not be loaded; the file was left unchanged.'
}
$savedCursorDrawing = Join-Path $Root 'custom-cursor.json'
$loadedCursor = Read-JsonFileWithRecovery -Path $savedCursorDrawing
if ($loadedCursor.MainError) {
    $script:StartupWarnings += 'custom-cursor.json was unreadable; the original was backed up and the drawing started empty.'
}
if ($null -ne $loadedCursor.Data) {
    try {
        $jc = $loadedCursor.Data
        $loaded = @()
        foreach ($cs in @($jc.strokes)) {
            if ($null -eq $cs) { continue }
            $pts = @()
            foreach ($p in @($cs.points)) {
                if ($null -eq $p) { continue }
                $pts += ,@([double]$p[0], [double]$p[1])
            }
            if ($pts.Count) { $pts = Repair-FlattenedStroke $pts }
            if ($pts.Count) { $loaded += [pscustomobject]@{ points = $pts; width = [double]$cs.width } }
        }
        if ($loaded.Count) { $script:CursorStrokes = $loaded }
        if ($null -ne $jc.hotspot) {
            $script:CursorHotspot = @(
                [Math]::Min(1.0, [Math]::Max(0.0, [double]$jc.hotspot[0])),
                [Math]::Min(1.0, [Math]::Max(0.0, [double]$jc.hotspot[1]))
            )
        }
    } catch {
        $script:StartupWarnings += 'The saved cursor drawing was malformed and could not be loaded; the file was left unchanged.'
    }
}
foreach ($s in @('Cross', 'Dot', 'Circle', 'T', 'X', 'Custom')) { $CrossStyleBox.Items.Add($s) | Out-Null }
$style = [string]$script:CrossCfg['style']
if (@('Cross', 'Dot', 'Circle', 'T', 'X', 'Custom') -contains $style) { $CrossStyleBox.SelectedItem = $style }
else { $CrossStyleBox.SelectedIndex = 0 }
$CrossColorBox.Text = [string]$script:CrossCfg['color']
if ($CrossColorBox.Text -notmatch '^#[0-9A-Fa-f]{6}$') { $CrossColorBox.Text = '#38BDF8' }
try { $CrossSize.Value = [double]$script:CrossCfg['size'] } catch { $CrossSize.Value = 18 }
try { $CrossGap.Value = [double]$script:CrossCfg['gap'] } catch { $CrossGap.Value = 6 }
try { $CrossThick.Value = [double]$script:CrossCfg['thickness'] } catch { $CrossThick.Value = 2 }
try { $CrossOpacity.Value = [double]$script:CrossCfg['opacity'] } catch { $CrossOpacity.Value = 90 }
$CrossOutline.IsChecked = [bool]$script:CrossCfg['outline']
$CrossPumpChk.IsChecked = $(if ($null -ne $script:CrossCfg['pump']) { [bool]$script:CrossCfg['pump'] } else { $true })
try { $CrossPumpScale.Value = [double]$script:CrossCfg['pumpScale'] * 100 } catch { $CrossPumpScale.Value = 134 }
$CrossPumpVal.Text = [string][int]$CrossPumpScale.Value
$CrossAutoColor.IsChecked = [bool]$script:App.autoCrosshair
$CrossSizeVal.Text = [string][int]$CrossSize.Value
$CrossGapVal.Text = [string][int]$CrossGap.Value
$CrossThickVal.Text = [string][int]$CrossThick.Value
$CrossOpacityVal.Text = [string][int]$CrossOpacity.Value
try { $CrossBrush.Value = [double]$script:CrossCfg['drawBrush'] } catch { $CrossBrush.Value = 4 }
try { $CrossCustomSize.Value = [double]$script:CrossCfg['customSize'] } catch { $CrossCustomSize.Value = 120 }
$CrossBrushVal.Text = [string][int]$CrossBrush.Value
$CrossCustomSizeVal.Text = [string][int]$CrossCustomSize.Value
if ($script:CrossStrokes.Count) {
    $CrossDrawStatus.Text = "drawing loaded: $($script:CrossStrokes.Count) strokes - use Custom or keep drawing"
} else {
    $CrossDrawStatus.Text = 'drawing is empty - turn it on and sketch a crosshair'
}

$CrossPumpChk.Add_Click({ Save-CrosshairSettings })
$CrossPumpScale.Add_ValueChanged({ $CrossPumpVal.Text = [string][int]$CrossPumpScale.Value })
$CrossAutoColor.Add_Click({
    $script:App.autoCrosshair = [bool]$CrossAutoColor.IsChecked
    Save-Settings
    if ($CrossAutoColor.IsChecked) {
        $t = $WidgetThemes[$script:App.theme]
        if ($t) { Set-CrosshairColor $t.dot }
    }
})

foreach ($name in $WidgetThemes.Keys) {
    $sw = New-Object System.Windows.Controls.Border
    $sw.Width = 26; $sw.Height = 26; $sw.Margin = '0,0,6,0'
    $sw.CornerRadius = '5'
    $sw.Background = New-Brush $WidgetThemes[$name].dot
    $sw.ToolTip = "$name color"
    $sw.Tag = $WidgetThemes[$name].dot
    [System.Windows.Automation.AutomationProperties]::SetName($sw, "Crosshair color $name")
    $sw.Add_MouseLeftButtonDown({ param($s, $e) $CrossColorBox.Text = [string]$s.Tag; Update-CrosshairPreview })
    $CrossSwatches.Children.Add($sw) | Out-Null
}

$CrossStyleBox.Add_SelectionChanged({ Update-CrosshairPreview })
$CrossColorBox.Add_TextChanged({ Update-CrosshairPreview })
$CrossSize.Add_ValueChanged({ $CrossSizeVal.Text = [string][int]$CrossSize.Value; Update-CrosshairPreview })
$CrossGap.Add_ValueChanged({ $CrossGapVal.Text = [string][int]$CrossGap.Value; Update-CrosshairPreview })
$CrossThick.Add_ValueChanged({ $CrossThickVal.Text = [string][int]$CrossThick.Value; Update-CrosshairPreview })
$CrossOpacity.Add_ValueChanged({ $CrossOpacityVal.Text = [string][int]$CrossOpacity.Value; Update-CrosshairPreview })
$CrossOutline.Add_Click({ Update-CrosshairPreview })

$CrossBrush.Add_ValueChanged({
    $CrossBrushVal.Text = [string][int]$CrossBrush.Value
    if ($script:CrossDrawingMode) { Update-CrosshairPreview }
})
$CrossCustomSize.Add_ValueChanged({
    $CrossCustomSizeVal.Text = [string][int]$CrossCustomSize.Value
    Update-CrosshairPreview
})

$BtnCrossDraw.Add_Click({
    $script:CrossDrawingMode = -not $script:CrossDrawingMode
    $script:CrossIsDrawing = $false
    $script:CrossCurrentStroke = $null
    $BtnCrossDraw.Content = if ($script:CrossDrawingMode) { 'STOP DRAWING' } else { 'DRAW ON PREVIEW' }
    if ($script:CrossDrawingMode) {
        $CrossDrawStatus.Text = 'drawing on - drag over the preview box'
    } else {
        $CrossDrawStatus.Text = "drawing has $($script:CrossStrokes.Count) strokes - USE CUSTOM to activate it"
        Save-CrosshairSettings
    }
    Update-CrosshairPreview
})
$BtnCrossUndo.Add_Click({
    if (-not $script:CrossStrokes.Count) { $CrossDrawStatus.Text = 'nothing to undo'; return }
    $script:CrossStrokes = @($script:CrossStrokes | Select-Object -First ($script:CrossStrokes.Count - 1))
    $script:CrossDrawingDirty = $true
    Save-CrosshairSettings
    Update-CrosshairPreview
    $CrossDrawStatus.Text = "undo - $($script:CrossStrokes.Count) strokes left"
})
$BtnCrossClear.Add_Click({
    $script:CrossStrokes = @()
    $script:CrossDrawingDirty = $true
    if ([string]$CrossStyleBox.SelectedItem -eq 'Custom') { $CrossStyleBox.SelectedItem = 'Cross' }
    Save-CrosshairSettings
    Update-CrosshairPreview
    $CrossDrawStatus.Text = 'drawing cleared - shape set to Cross; sketch a new one and press USE CUSTOM'
})
$BtnCrossUse.Add_Click({
    if (-not $script:CrossStrokes.Count) {
        $CrossDrawStatus.Text = 'draw something first, then press USE CUSTOM'
        return
    }
    $CrossStyleBox.SelectedItem = 'Custom'
    $script:CrossDrawingDirty = $true
    Save-CrosshairSettings
    Update-CrosshairPreview
    $wasRunning = Test-CrosshairRunning
    if ($wasRunning) { Show-Crosshair }
    $CrossDrawStatus.Text = "custom crosshair active - $($script:CrossStrokes.Count) strokes at $([int]$CrossCustomSize.Value)px" + $(if ($wasRunning) { ' - overlay restarted' } else { '' })
    Set-Status 'Custom drawn crosshair saved - SHOW CROSSHAIR starts the overlay'
})

$CrossPreview.Add_MouseLeftButtonDown({
    param($s, $e)
    if (-not $script:CrossDrawingMode) { return }
    $pos = $e.GetPosition($CrossPreview)
    $x = [Math]::Min(230.0, [Math]::Max(0.0, $pos.X))
    $y = [Math]::Min(230.0, [Math]::Max(0.0, $pos.Y))
    $pt = @([Math]::Round($x / 230.0, 4), [Math]::Round($y / 230.0, 4))
    $script:CrossCurrentStroke = [pscustomobject]@{
        points = ,$pt
        width  = [Math]::Round([double]$CrossBrush.Value / 230.0, 4)
    }
    $script:CrossIsDrawing = $true
    $CrossPreview.CaptureMouse() | Out-Null
    $c = Get-PreviewColor ([string]$CrossColorBox.Text)
    $b = New-Object System.Windows.Media.SolidColorBrush $c
    $b.Freeze()
    Add-PreviewEllipse $CrossPreview $x $y ([Math]::Max(1.0, [double]$CrossBrush.Value / 2.0)) $b 0 $true
})
$CrossPreview.Add_MouseMove({
    param($s, $e)
    if (-not $script:CrossIsDrawing -or -not $script:CrossCurrentStroke) { return }
    if ($e.LeftButton -ne 'Pressed') { return }
    $pos = $e.GetPosition($CrossPreview)
    $x = [Math]::Min(230.0, [Math]::Max(0.0, $pos.X))
    $y = [Math]::Min(230.0, [Math]::Max(0.0, $pos.Y))
    $pts = @($script:CrossCurrentStroke.points)
    $last = $pts[$pts.Count - 1]
    $nx = $x / 230.0
    $ny = $y / 230.0
    if ([Math]::Abs($nx - [double]$last[0]) -lt 0.004 -and [Math]::Abs($ny - [double]$last[1]) -lt 0.004) { return }
    $pts += ,@([Math]::Round($nx, 4), [Math]::Round($ny, 4))
    $script:CrossCurrentStroke.points = $pts
    $c = Get-PreviewColor ([string]$CrossColorBox.Text)
    $b = New-Object System.Windows.Media.SolidColorBrush $c
    $b.Freeze()
    Add-PreviewLine $CrossPreview ([double]$last[0] * 230) ([double]$last[1] * 230) $x $y $b ([double]$CrossBrush.Value)
})
$CrossPreview.Add_MouseLeftButtonUp({
    param($s, $e)
    if (-not $script:CrossIsDrawing -or -not $script:CrossCurrentStroke) { return }
    $script:CrossStrokes += $script:CrossCurrentStroke
    $script:CrossDrawingDirty = $true
    $script:CrossIsDrawing = $false
    $script:CrossCurrentStroke = $null
    $CrossPreview.ReleaseMouseCapture()
    Save-CrosshairSettings
    Update-CrosshairPreview
    $CrossDrawStatus.Text = "drawing has $($script:CrossStrokes.Count) strokes - USE CUSTOM to activate it"
})

$BtnCrossSave.Add_Click({
    Save-CrosshairSettings
    Update-CrosshairPreview
    if (Test-CrosshairRunning) { Show-Crosshair }
    Set-Status 'Crosshair settings saved'
})
$BtnCrossShow.Add_Click({ Show-Crosshair })
$BtnCrossStop.Add_Click({ Stop-Crosshair; Update-CrosshairStatus; Set-Status 'Crosshair overlay off' })
Update-CrosshairStatus
Update-CrosshairPreview

$StartAccentChk.IsChecked = [bool]$script:App.startAccent
$StartAccentChk.Add_Click({
    $script:App.startAccent = [bool]$StartAccentChk.IsChecked
    Save-Settings
    if ($StartAccentChk.IsChecked) {
        Set-StartAccent $script:App.theme
        $StartStatus.Text = "Accent follows $($script:App.theme)"
    } else {
        $StartStatus.Text = 'Accent matching off - Windows accent left unchanged'
    }
})
$BtnStartAccent.Add_Click({ Set-StartAccent $script:App.theme; $StartStatus.Text = "Accent: $($script:App.theme)" })
$BtnStartClean.Add_Click({ Set-StartSuggestions $true; $StartStatus.Text = 'Suggestions off - restart Explorer if Start still shows them' })
$BtnStartReset.Add_Click({ Set-StartSuggestions $false; $StartStatus.Text = 'Suggestions on - restart Explorer if Start still hides them' })
$BtnStartSettings.Add_Click({ Start-Process 'ms-settings:personalization-start' })
$BtnOpenStart.Add_Click({ Open-TeshiiStart })
$BtnStartFolder.Add_Click({
    $pinned = Join-Path $Root 'pinned.json'
    if (Test-Path -LiteralPath $pinned) { Start-Process 'notepad.exe' -ArgumentList ('"' + $pinned + '"') }
    else { Set-Status 'Open Teshii Start once to create pinned.json, then edit your tile list here'; Start-Process explorer $Root }
})

function Set-Status([string]$t) {
    $StatusText.Text = $t
    $StatusText.Dispatcher.Invoke([action] {}, 'Background')
}

# ---------------- window chrome ----------------
$Header.Add_MouseLeftButtonDown({ $win.DragMove() })
$BtnClose.Add_Click({ $win.Close() })
$BtnMin.Add_Click({ $win.WindowState = 'Minimized' })

function Set-SidebarState([bool]$collapsed) {
    $script:sidebarCollapsed = $collapsed
    $Sidebar.Width = if ($collapsed) { 78 } else { 232 }
    $vis = if ($collapsed) { 'Collapsed' } else { 'Visible' }
    foreach ($lbl in @($NavLblWp, $NavLblCur, $NavLblCross, $NavLblWg, $NavLblSys, $SidebarFooterText, $SidebarVersion, $NavSection)) {
        $lbl.Visibility = $vis
    }
    if ($BtnSidebar.Content -is [System.Windows.Controls.Grid]) {
        $chev = $BtnSidebar.Content.Children | Where-Object { $_ -is [System.Windows.Shapes.Path] } | Select-Object -First 1
        if ($chev) {
            $chev.RenderTransformOrigin = '0.5,0.5'
            $sx = if ($collapsed) { -1 } else { 1 }
            $chev.RenderTransform = New-Object System.Windows.Media.ScaleTransform $sx, 1
        }
    }
    $BtnSidebar.ToolTip = if ($collapsed) { 'Expand sidebar' } else { 'Collapse sidebar' }
}
$BtnSidebar.Add_Click({ Set-SidebarState (-not $script:sidebarCollapsed) })
$BtnSidebar.ToolTip = 'Collapse sidebar'

# ---------------- wallpaper preview + shared build actions ----------------
function Set-PreviewImage([string]$id, [bool]$useMax) {
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $file = if ($useMax) { 'maxresdefault' } else { 'mqdefault' }
        $bmp.UriSource = [Uri]("https://i.ytimg.com/vi/$id/$file.jpg")
        $bmp.DecodePixelWidth = if ($useMax) { 1280 } else { 640 }
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.EndInit()
        $PreviewImage.Opacity = 1
        $PreviewImage.Source = $bmp
    } catch {
        $PreviewImage.Opacity = 0.12
    }
}
$PreviewImage.Add_ImageFailed({
    param($s, $e)
    $info = $s.Tag
    if ($info -and -not $info.fallback) {
        $info.fallback = $true
        Set-PreviewImage ([string]$info.id) $false
        return
    }
    $s.Opacity = 0.12
})

function Close-WallpaperPreview {
    $WallpaperPreview.Visibility = 'Collapsed'
    $PreviewImage.Tag = $null
    $PreviewImage.Source = $null
    $PreviewZoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    $PreviewZoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
    $PreviewZoom.ScaleX = 1
    $PreviewZoom.ScaleY = 1
    $script:previewItem = $null
}

function Show-WallpaperPreview($it) {
    if (-not $it) { return }
    $script:previewItem = $it
    $PreviewTitle.Text = [string]$it.title
    $parts = @()
    if ($it.character) { $parts += [string]$it.character }
    $secs = [int]$it.duration
    if ($secs -gt 0) { $parts += ('{0}:{1:00}' -f [Math]::Floor($secs / 60), ($secs % 60)) }
    if ([long]$it.views -gt 0) {
        $v = [long]$it.views
        $parts += if ($v -ge 1000000) { '{0:n1}M views' -f ($v / 1000000) } elseif ($v -ge 1000) { '{0:n0}K views' -f ($v / 1000) } else { "$v views" }
    }
    $PreviewMeta.Text = ($parts -join '   ·   ')
    $PreviewDesc.Text = if ($it.noDownload) {
        'Curated online ambience. Teshii takes a 90-second section and builds a seamless loop for Lively, so a ten-hour video never fills your drive.'
    } else {
        'From the wallpaper catalog. The source clip is never modified; Teshii trims a section, builds a seamless loop, and hands it to Lively.'
    }
    $PreviewBadge.Text = if ([string]$it.type -eq 'short') { 'SHORT' } else { '1080P  /  60 FPS READY' }
    $BtnPreviewDl.Visibility = if ($it.noDownload) { 'Collapsed' } else { 'Visible' }
    if ($it.noDownload) {
        [System.Windows.Controls.Grid]::SetColumn($BtnPreviewYt, 0)
        [System.Windows.Controls.Grid]::SetColumnSpan($BtnPreviewYt, 3)
    } else {
        [System.Windows.Controls.Grid]::SetColumn($BtnPreviewYt, 2)
        [System.Windows.Controls.Grid]::SetColumnSpan($BtnPreviewYt, 1)
    }

    $PreviewImage.Tag = [pscustomobject]@{ id = [string]$it.id; fallback = $false }
    Set-PreviewImage ([string]$it.id) $true

    $WallpaperPreview.Visibility = 'Visible'
    $PreviewCard.Opacity = 0
    $PreviewLift.Y = 12
    $ease = New-Object System.Windows.Media.Animation.CubicEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut

    $fade = New-Object System.Windows.Media.Animation.DoubleAnimation
    $fade.From = 0; $fade.To = 1
    $fade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(170))
    $PreviewCard.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)

    $slide = New-Object System.Windows.Media.Animation.DoubleAnimation
    $slide.From = 12; $slide.To = 0
    $slide.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(230))
    $slide.EasingFunction = $ease
    $PreviewLift.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $slide)

    $zoom = New-Object System.Windows.Media.Animation.DoubleAnimation
    $zoom.From = 1.0; $zoom.To = 1.065
    $zoom.Duration = [System.Windows.Duration]::new([TimeSpan]::FromSeconds(16))
    $PreviewZoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $zoom)
    $PreviewZoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $zoom)
}

function Start-WallpaperBuild($it) {
    if ($script:busy) { Set-Status 'A job is already running, wait a moment.'; return }
    if (-not $it) { return }
    $script:busy = $true
    $script:jobKind = 'wall'
    $script:jobTitle = [string]$it.title
    $script:jobId = [string]$it.id
    $BusyBar.Visibility = 'Visible'
    Set-Status "Downloading + building: $($it.title)  (about a minute)"
    try {
        $taskSeconds = 0
        if ($null -ne $it.maxSeconds) { $taskSeconds = [int]$it.maxSeconds }
        $script:job = Start-Job -FilePath $script:Builder -ArgumentList $it.id, $taskSeconds
        $script:jobStartedAt = Get-Date
    } catch {
        $script:busy = $false
        $BusyBar.Visibility = 'Collapsed'
        Set-Status ('Could not start the background build: ' + $_.Exception.Message)
    }
}

function Start-WallpaperDownload($it) {
    if ($script:busy) { Set-Status 'A job is already running, wait a moment.'; return }
    if (-not $it) { return }
    $script:busy = $true
    $script:jobKind = 'dl'
    $script:jobTitle = [string]$it.title
    $BusyBar.Visibility = 'Visible'
    Set-Status "Downloading 1080p: $($it.title)"
    try {
        $script:job = Start-Job -FilePath $script:Downloader -ArgumentList $it.id
        $script:jobStartedAt = Get-Date
    } catch {
        $script:busy = $false
        $BusyBar.Visibility = 'Collapsed'
        Set-Status ('Could not start the download: ' + $_.Exception.Message)
    }
}

$BtnPreviewClose.Add_Click({ Close-WallpaperPreview })
$PreviewScrim.Add_MouseLeftButtonDown({ Close-WallpaperPreview })
$BtnPreviewYt.Add_Click({
    if ($script:previewItem) { Start-Process "https://youtu.be/$($script:previewItem.id)" }
})
$BtnPreviewDl.Add_Click({
    $it = $script:previewItem
    if ($it) { Close-WallpaperPreview; Start-WallpaperDownload $it }
})
$BtnPreviewSet.Add_Click({
    $it = $script:previewItem
    if ($it) { Close-WallpaperPreview; Start-WallpaperBuild $it }
})
$win.Add_KeyDown({
    param($s, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Escape -and $WallpaperPreview.Visibility -eq 'Visible') {
        Close-WallpaperPreview
    }
})

# ---------------- widget page UI ----------------
foreach ($key in $script:WidgetStyles.Keys) {
    $st = $script:WidgetStyles[$key]
    $b = New-Object System.Windows.Controls.Button
    $b.Content = [string]$st.label
    $b.Style = $win.FindResource('Ghost')
    $b.Width = 108
    $b.Height = 34
    $b.FontSize = 10
    $b.Margin = '0,0,8,8'
    $b.Tag = $key
    [System.Windows.Automation.AutomationProperties]::SetName($b, "Widget style $($st.label)")
    $b.Add_Click({
        param($s, $e)
        Apply-WidgetStyle ([string]$s.Tag)
    })
    $WgStylePanel.Children.Add($b) | Out-Null
    $script:WgStyleButtons[$key] = $b
}

foreach ($w in $script:WidgetCatalog) {
    $card = New-Object System.Windows.Controls.Border
    $card.Width = 252
    $card.Margin = '0,0,12,12'
    $card.Padding = '13,11,13,11'
    $card.Background = New-Brush '#0F0B0F'
    $card.BorderBrush = New-Brush '#24171B'
    $card.BorderThickness = '1'
    $card.CornerRadius = '10'
    $card.Add_MouseEnter({
        param($s, $e)
        $s.BorderBrush = New-Brush '#5E131E'
        $s.Background = New-Brush '#130D11'
    })
    $card.Add_MouseLeave({
        param($s, $e)
        $s.BorderBrush = New-Brush '#24171B'
        $s.Background = New-Brush '#0F0B0F'
    })

    $sp = New-Object System.Windows.Controls.StackPanel
    $cb = New-Object System.Windows.Controls.CheckBox
    $cb.Content = [string]$w.name
    $cb.Tag = [string]$w.id
    $cb.FontSize = 12
    $cb.Foreground = New-Brush '#F2EAE6'
    [System.Windows.Automation.AutomationProperties]::SetName($cb, "Widget $($w.name)")
    $cb.Add_Click({
        param($s, $e)
        Set-WidgetEnabled ([string]$s.Tag) ([bool]$s.IsChecked)
        Update-WidgetPage
    })
    $sp.Children.Add($cb) | Out-Null

    $desc = New-Object System.Windows.Controls.TextBlock
    $desc.Text = [string]$w.desc
    $desc.Foreground = New-Brush '#8A807C'
    $desc.FontSize = 9
    $desc.TextWrapping = 'Wrap'
    $desc.Margin = '20,3,0,0'
    $sp.Children.Add($desc) | Out-Null

    $meta = New-Object System.Windows.Controls.TextBlock
    $meta.Text = "$($w.group.ToLowerInvariant())  ·  $($w.w)x$($w.h)"
    $meta.Foreground = New-Brush '#B4576A'
    $meta.FontSize = 8
    $meta.Margin = '20,6,0,0'
    $sp.Children.Add($meta) | Out-Null

    $card.Child = $sp
    $WgListPanel.Children.Add($card) | Out-Null
    $script:WgChecks[[string]$w.id] = $cb
}

foreach ($t in @('24-hour  (14:30)', '12-hour  (2:30 PM)', '24-hour + seconds', '12-hour + seconds')) { $WgClockFmt.Items.Add($t) | Out-Null }
foreach ($t in @('Weekday, day month  (Friday 11 December)', 'Short  (11 Dec 2026)', 'ISO  (2026-12-11)')) { $WgDateFmt.Items.Add($t) | Out-Null }
foreach ($f in @('Segoe UI', 'Bahnschrift', 'Segoe UI Light', 'Segoe UI Semibold', 'Consolas', 'Georgia', 'Cascadia Mono')) { $WgFontUI.Items.Add($f) | Out-Null }
foreach ($f in @('Bahnschrift', 'Bahnschrift Light', 'Segoe UI Light', 'Segoe UI Semibold', 'Segoe UI Black', 'Consolas', 'Georgia')) { $WgFontDisplay.Items.Add($f) | Out-Null }
Update-PackBox

$WgCorner.Add_ValueChanged({ $WgCornerVal.Text = [string][int]$WgCorner.Value })
$WgOpacity.Add_ValueChanged({ $WgOpacityVal.Text = [string][int]$WgOpacity.Value })
$BtnWgApply.Add_Click({ Save-WidgetUiOptions })
$BtnWgArrange.Add_Click({ Tidy-Widgets })
$BtnWgRefresh.Add_Click({ Update-WidgetRuntime; Set-Status 'Rainmeter widgets refreshed' })
$BtnWgJson.Add_Click({
    Save-WidgetSettings
    $f = Join-Path $Root 'widgets.json'
    if (Test-Path -LiteralPath $f) { Start-Process 'notepad.exe' -ArgumentList ('"' + $f + '"') }
})
$PackBox.Add_SelectionChanged({ Update-PackStatus })
$BtnPackLoad.Add_Click({
    $name = [string]$PackBox.SelectedItem
    $pack = Get-AllWidgetPacks | Where-Object { $_.name -eq $name } | Select-Object -First 1
    if ($pack) {
        if (Load-WidgetPack $pack) {
            $PackStatus.Text = "loaded: $($pack.name)"
            Refresh-SystemUi
        }
    } else { $PackStatus.Text = 'pick a pack first' }
})
$BtnPackTrust.Add_Click({ Trust-WidgetPack })
$BtnPackRefresh.Add_Click({ Update-PackBox; $PackStatus.Text = 'pack list refreshed' })
$BtnPackFolder.Add_Click({ Import-WidgetFolder; Update-PackBox })
$BtnPackZip.Add_Click({
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'Skin archives (*.zip)|*.zip|All files (*.*)|*.*'
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $added = @(Install-WidgetArchive $dlg.FileName)
        Update-PackBox
        $PackStatus.Text = if ($added.Count -gt 0) { "imported $($added.Count) pack(s)" } else { 'no packs imported - see the status bar for the reason' }
    }
})
$BtnPackDownload.Add_Click({ Download-WidgetPack })
$BtnPackOpen.Add_Click({ Start-Process explorer $SkinsRoot })

# ---------------- tabs ----------------
function Show-Page([string]$which) {
    if ($WallpaperPreview.Visibility -eq 'Visible') { Close-WallpaperPreview }
    $PageWp.Visibility = 'Collapsed'; $PageCur.Visibility = 'Collapsed'
    $PageCross.Visibility = 'Collapsed'; $PageSys.Visibility = 'Collapsed'
    $PageWg.Visibility = 'Collapsed'
    foreach ($b in @($TabWp, $TabCur, $TabCross, $TabWg, $TabSys)) {
        $b.Tag = $null
        $b.Background = New-Brush 'Transparent'
        $b.BorderBrush = New-Brush 'Transparent'
        $b.Foreground = New-Brush '#968A86'
    }
    $page = switch ($which) { 'wp' { $PageWp } 'cur' { $PageCur } 'cross' { $PageCross } 'wg' { $PageWg } 'sys' { $PageSys } }
    $tab  = switch ($which) { 'wp' { $TabWp } 'cur' { $TabCur } 'cross' { $TabCross } 'wg' { $TabWg } 'sys' { $TabSys } }
    $page.Visibility = 'Visible'
    $tab.Tag = 'active'
    $tab.Foreground = New-Brush '#FFF2EF'
    $tab.Background = New-Brush '#1A0D12'
    $tab.BorderBrush = New-Brush '#3A161F'

    $page.Opacity = 0
    $lift = New-Object System.Windows.Media.TranslateTransform 16, 0
    $page.RenderTransform = $lift
    $ease = New-Object System.Windows.Media.Animation.CubicEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
    $fade = New-Object System.Windows.Media.Animation.DoubleAnimation
    $fade.From = 0; $fade.To = 1
    $fade.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(175))
    $page.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
    $slide = New-Object System.Windows.Media.Animation.DoubleAnimation
    $slide.From = 16; $slide.To = 0
    $slide.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(225))
    $slide.EasingFunction = $ease
    $lift.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $slide)

    if ($which -eq 'sys') { Refresh-SystemUi }
    if ($which -eq 'cross') { Update-CrosshairStatus; Update-CrosshairPreview }
    if ($which -eq 'wg') { Update-WidgetPage }
}
$TabWp.Add_Click({ Show-Page 'wp' })
$TabCur.Add_Click({ Show-Page 'cur' })
$TabCross.Add_Click({ Show-Page 'cross' })
$TabWg.Add_Click({ Show-Page 'wg' })
$TabSys.Add_Click({ Show-Page 'sys' })
Show-Page 'wp'
Set-SidebarState $false

function Update-DownloadsBadge {
    $count = 0
    $dir = Join-Path $MavuikaRoot 'Downloads'
    if (Test-Path -LiteralPath $dir) {
        $count = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue).Count
    }
    $BtnDownloads.Content = if ($count -gt 0) { "DOWNLOADS  ·  $count" } else { 'DOWNLOADS' }
}
Update-DownloadsBadge

# ---------------- catalog ----------------
$script:items = @()
if (Test-Path $CatalogFile) {
    $cat = [System.IO.File]::ReadAllText($CatalogFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $script:items = @($cat.items)
}
Set-Status "Catalog loaded: $($script:items.Count) clips"

$TypeBox.Items.Add('Everything') | Out-Null
$TypeBox.Items.Add('Videos') | Out-Null
$TypeBox.Items.Add('Shorts') | Out-Null
$TypeBox.SelectedIndex = 0
$SortBox.Items.Add('Channel order') | Out-Null
$SortBox.Items.Add('Most viewed') | Out-Null
$SortBox.Items.Add('Longest') | Out-Null
$SortBox.Items.Add('A - Z') | Out-Null
$SortBox.SelectedIndex = 0

$script:view = @()
$script:shown = 0
$script:pageSize = 48

function Get-Filtered {
    $list = $script:items
    $type = [string]$TypeBox.SelectedItem
    if ($type -eq 'Videos') { $list = @($list | Where-Object { $_.type -eq 'video' }) }
    elseif ($type -eq 'Shorts') { $list = @($list | Where-Object { $_.type -eq 'short' }) }
    $q = $SearchBox.Text.Trim().ToLowerInvariant()
    if ($q) {
        $list = @($list | Where-Object {
            ($_.title + ' ' + $_.character + ' ' + $_.track).ToLowerInvariant().Contains($q)
        })
    }
    switch ([string]$SortBox.SelectedItem) {
        'Most viewed' { $list = @($list | Sort-Object views -Descending) }
        'Longest'     { $list = @($list | Sort-Object duration -Descending) }
        'A - Z'       { $list = @($list | Sort-Object title) }
    }
    ,$list
}

function Set-CardHover($st, [bool]$on) {
    if (-not $st) { return }
    $msZoom = if ($on) { 5200 } else { 800 }
    $ease = New-Object System.Windows.Media.Animation.CubicEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut

    $za = New-Object System.Windows.Media.Animation.DoubleAnimation
    $za.To = if ($on) { 1.055 } else { 1.0 }
    $za.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($msZoom))
    $za.EasingFunction = $ease
    $st.zoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $za)
    $st.zoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $za)

    $la = New-Object System.Windows.Media.Animation.DoubleAnimation
    $la.To = if ($on) { -4 } else { 0 }
    $la.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($(if ($on) { 180 } else { 240 })))
    $la.EasingFunction = $ease
    $st.lift.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $la)

    $oa = New-Object System.Windows.Media.Animation.DoubleAnimation
    $oa.To = if ($on) { 1 } else { 0 }
    $oa.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds($(if ($on) { 160 } else { 220 })))
    $st.overlay.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $oa)

    if ($st.card) {
        if ($on) {
            $sh = New-Object System.Windows.Media.Effects.DropShadowEffect
            $sh.BlurRadius = 22
            $sh.ShadowDepth = 7
            $sh.Direction = 270
            $sh.Opacity = 0.42
            $sh.Color = [System.Windows.Media.Color]::FromRgb(0, 0, 0)
            $st.card.Effect = $sh
            $st.card.BorderBrush = New-Brush '#6E1622'
            $st.card.Background = New-Brush '#130D12'
        } else {
            $st.card.Effect = $null
            $st.card.BorderBrush = New-Brush '#24171B'
            $st.card.Background = New-Brush '#0F0B0F'
        }
    }
}

function New-WallpaperCard($it) {
    $card = New-Object System.Windows.Controls.Border
    $card.Width = 248
    $card.Margin = '0,0,16,16'
    $card.Background = New-Brush '#0F0B0F'
    $card.BorderBrush = New-Brush '#24171B'
    $card.BorderThickness = '1'
    $card.CornerRadius = '12'
    $card.Tag = $it

    $lift = New-Object System.Windows.Media.TranslateTransform 0, 0
    $card.RenderTransform = $lift

    $sp = New-Object System.Windows.Controls.StackPanel

    $thumb = New-Object System.Windows.Controls.Border
    $thumb.Height = 139
    $thumb.ClipToBounds = $true
    $thumb.CornerRadius = '11,11,0,0'
    $thumb.Background = New-Brush '#08070A'
    $thumb.Cursor = 'Hand'
    $thumb.Tag = $it

    $g = New-Object System.Windows.Controls.Grid
    $g.Background = New-Brush '#121014'

    $img = New-Object System.Windows.Controls.Image
    $img.Stretch = 'UniformToFill'
    $img.Opacity = 1
    $img.RenderTransformOrigin = '0.5,0.5'
    $zoom = New-Object System.Windows.Media.ScaleTransform 1, 1
    $img.RenderTransform = $zoom
    $img.Add_ImageFailed({
        param($s, $e)
        $s.Opacity = 0.15
    })
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.UriSource = New-Object Uri("https://i.ytimg.com/vi/$($it.id)/mqdefault.jpg")
        $bmp.DecodePixelWidth = 340
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.EndInit()
        $img.Source = $bmp
    } catch { }
    $g.Children.Add($img) | Out-Null

    $overlay = New-Object System.Windows.Controls.Border
    $ov = New-Object System.Windows.Media.LinearGradientBrush
    $ov.StartPoint = New-Object System.Windows.Point 0, 0
    $ov.EndPoint = New-Object System.Windows.Point 0, 1
    $ov.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Color]::FromArgb(0, 0, 0, 0)), 0))
    $ov.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Color]::FromArgb(205, 7, 5, 7)), 1))
    $overlay.Background = $ov
    $overlay.Opacity = 0
    $overlay.IsHitTestVisible = $false
    $overlay.CornerRadius = '11,11,0,0'

    $ovg = New-Object System.Windows.Controls.Grid
    $play = New-Object System.Windows.Controls.Border
    $play.Width = 46; $play.Height = 46
    $play.CornerRadius = '23'
    $play.Background = New-Brush '#CC0B0809'
    $play.BorderBrush = New-Brush '#E84556'
    $play.BorderThickness = '1'
    $play.HorizontalAlignment = 'Center'
    $play.VerticalAlignment = 'Center'
    $tri = New-Object System.Windows.Shapes.Path
    $tri.Data = [System.Windows.Media.Geometry]::Parse('M8,5 L17,11 L8,17 Z')
    $tri.Fill = New-Brush '#FFF3EF'
    $tri.HorizontalAlignment = 'Center'
    $tri.VerticalAlignment = 'Center'
    $play.Child = $tri
    $ovg.Children.Add($play) | Out-Null

    $pl = New-Object System.Windows.Controls.TextBlock
    $pl.Text = 'PREVIEW'
    $pl.Foreground = New-Brush '#F0E7E3'
    $pl.FontSize = 8
    $pl.FontWeight = 'SemiBold'
    $pl.HorizontalAlignment = 'Center'
    $pl.VerticalAlignment = 'Bottom'
    $pl.Margin = '0,0,0,10'
    $ovg.Children.Add($pl) | Out-Null

    $overlay.Child = $ovg
    $g.Children.Add($overlay) | Out-Null

    $dur = New-Object System.Windows.Controls.Border
    $dur.Background = New-Brush '#CC000000'
    $dur.CornerRadius = '4'
    $dur.Padding = '6,2'
    $dur.HorizontalAlignment = 'Right'
    $dur.VerticalAlignment = 'Top'
    $dur.Margin = '0,8,8,0'
    $dur.IsHitTestVisible = $false
    $dt = New-Object System.Windows.Controls.TextBlock
    $secs = [int]$it.duration
    $dt.Text = if ($secs) { '{0}:{1:00}' -f [Math]::Floor($secs / 60), ($secs % 60) } else { '' }
    $dt.Foreground = New-Brush '#F5EFEA'
    $dt.FontSize = 9
    $dur.Child = $dt
    $g.Children.Add($dur) | Out-Null

    if ([long]$it.views -gt 0) {
        $vb = New-Object System.Windows.Controls.Border
        $vb.Background = New-Brush '#B3000000'
        $vb.CornerRadius = '4'
        $vb.Padding = '6,2'
        $vb.HorizontalAlignment = 'Left'
        $vb.VerticalAlignment = 'Top'
        $vb.Margin = '8,8,0,0'
        $vb.IsHitTestVisible = $false
        $vt = New-Object System.Windows.Controls.TextBlock
        $v = [long]$it.views
        $vt.Text = if ($v -ge 1000000) { '{0:n1}M' -f ($v / 1000000) } elseif ($v -ge 1000) { '{0:n0}K' -f ($v / 1000) } else { "$v" }
        $vt.Foreground = New-Brush '#E4D9D5'
        $vt.FontSize = 8.5
        $vb.Child = $vt
        $g.Children.Add($vb) | Out-Null
    }

    if ([string]$it.type -eq 'short') {
        $tb = New-Object System.Windows.Controls.Border
        $tb.Background = New-Brush '#E6B31220'
        $tb.CornerRadius = '4'
        $tb.Padding = '6,2'
        $tb.HorizontalAlignment = 'Left'
        $tb.VerticalAlignment = 'Bottom'
        $tb.Margin = '8,0,0,8'
        $tb.IsHitTestVisible = $false
        $tt = New-Object System.Windows.Controls.TextBlock
        $tt.Text = 'SHORT'
        $tt.Foreground = New-Brush '#FFFFFF'
        $tt.FontSize = 8
        $tt.FontWeight = 'Bold'
        $tb.Child = $tt
        $g.Children.Add($tb) | Out-Null
    }

    $thumb.Child = $g
    $thumb.Add_MouseLeftButtonUp({
        param($s, $e)
        Show-WallpaperPreview $s.Tag
    })
    $sp.Children.Add($thumb) | Out-Null

    $meta = New-Object System.Windows.Controls.StackPanel
    $meta.Margin = '12,10,12,12'

    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = [string]$it.title
    $t.Foreground = New-Brush '#F2EAE6'
    $t.FontSize = 12
    $t.FontWeight = 'SemiBold'
    $t.TextWrapping = 'Wrap'
    $t.TextTrimming = 'CharacterEllipsis'
    $t.Height = 33
    $meta.Children.Add($t) | Out-Null

    $tr = New-Object System.Windows.Controls.TextBlock
    $tr.Text = if ($it.track) { [string]$it.track } else { [string]$it.character }
    $tr.Foreground = New-Brush '#7E7370'
    $tr.FontSize = 9
    $tr.TextTrimming = 'CharacterEllipsis'
    $tr.Margin = '0,1,0,9'
    $meta.Children.Add($tr) | Out-Null

    $row = New-Object System.Windows.Controls.StackPanel
    $row.Orientation = 'Horizontal'

    $set = New-Object System.Windows.Controls.Button
    $set.Content = 'SET BG'
    $set.Style = $win.FindResource('Accent')
    $set.FontSize = 9
    $set.Height = 28
    $set.Width = 116
    $set.Padding = '8,4'
    $set.Tag = $it
    $set.Add_Click({
        param($s, $e)
        Start-WallpaperBuild $s.Tag
    })
    $row.Children.Add($set) | Out-Null

    if (-not $it.noDownload) {
        $dl = New-Object System.Windows.Controls.Button
        $dl.Content = 'DL'
        $dl.Style = $win.FindResource('Ghost')
        $dl.FontSize = 9
        $dl.Height = 28
        $dl.Width = 38
        $dl.Padding = '4,4'
        $dl.Margin = '6,0,0,0'
        $dl.Tag = $it
        $dl.ToolTip = 'Download the raw 1080p clip'
        $dl.Add_Click({
            param($s, $e)
            Start-WallpaperDownload $s.Tag
        })
        $row.Children.Add($dl) | Out-Null
    }

    $yt = New-Object System.Windows.Controls.Button
    $yt.Content = 'YT'
    $yt.Style = $win.FindResource('Ghost')
    $yt.FontSize = 9
    $yt.Height = 28
    $yt.Width = 38
    $yt.Padding = '4,4'
    $yt.Margin = '6,0,0,0'
    $yt.Tag = $it
    $yt.ToolTip = 'Open this clip on YouTube'
    $yt.Add_Click({
        param($s, $e)
        Start-Process "https://youtu.be/$($s.Tag.id)"
    })
    $row.Children.Add($yt) | Out-Null

    $meta.Children.Add($row) | Out-Null
    $sp.Children.Add($meta) | Out-Null
    $card.Child = $sp

    $state = [pscustomobject]@{ card = $card; zoom = $zoom; lift = $lift; overlay = $overlay }
    $card.Tag = $state
    $card.Add_MouseEnter({ param($s, $e) Set-CardHover $s.Tag $true })
    $card.Add_MouseLeave({ param($s, $e) Set-CardHover $s.Tag $false })
    $card
}

function New-SkeletonCard {
    $card = New-Object System.Windows.Controls.Border
    $card.Width = 248
    $card.Height = 250
    $card.Margin = '0,0,16,16'
    $card.Background = New-Brush '#0F0B0F'
    $card.BorderBrush = New-Brush '#1F1519'
    $card.BorderThickness = '1'
    $card.CornerRadius = '12'

    $sp = New-Object System.Windows.Controls.StackPanel
    $thumb = New-Object System.Windows.Controls.Border
    $thumb.Height = 139
    $thumb.CornerRadius = '11,11,0,0'
    $thumb.Background = New-Brush '#151015'
    $thumb.ClipToBounds = $true

    $shine = New-Object System.Windows.Controls.Border
    $shine.Background = New-Brush '#21161C'
    $shine.Opacity = 0.35
    $shine.Margin = '0,0,0,0'
    $pulse = New-Object System.Windows.Media.Animation.DoubleAnimation
    $pulse.From = 0.18; $pulse.To = 0.52
    $pulse.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(1000))
    $pulse.AutoReverse = $true
    $pulse.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
    $shine.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $pulse)
    $thumb.Child = $shine
    $sp.Children.Add($thumb) | Out-Null

    $meta = New-Object System.Windows.Controls.StackPanel
    $meta.Margin = '12,12,12,12'
    $l1 = New-Object System.Windows.Controls.Border
    $l1.Height = 10; $l1.Width = 190; $l1.CornerRadius = '4'; $l1.Background = New-Brush '#1D1419'
    $l1.HorizontalAlignment = 'Left'
    $meta.Children.Add($l1) | Out-Null
    $l2 = New-Object System.Windows.Controls.Border
    $l2.Height = 8; $l2.Width = 120; $l2.CornerRadius = '4'; $l2.Background = New-Brush '#191115'
    $l2.HorizontalAlignment = 'Left'; $l2.Margin = '0,8,0,0'
    $meta.Children.Add($l2) | Out-Null
    $l3 = New-Object System.Windows.Controls.Border
    $l3.Height = 26; $l3.Width = 130; $l3.CornerRadius = '6'; $l3.Background = New-Brush '#1A1015'
    $l3.HorizontalAlignment = 'Left'; $l3.Margin = '0,16,0,0'
    $meta.Children.Add($l3) | Out-Null
    $sp.Children.Add($meta) | Out-Null
    $card.Child = $sp
    $card.Tag = $shine
    $card
}

function Clear-WallpaperGrid {
    foreach ($child in @($WpPanel.Children)) {
        $tag = $child.Tag
        if ($tag -is [System.Windows.Controls.Border]) {
            $tag.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
        } elseif ($tag) {
            $sk = $null
            try { $sk = $tag.skeleton } catch { }
            if ($sk -and $sk.Child) {
                $sk.Child.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            }
            try {
                $tag.zoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
                $tag.zoom.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $null)
                $tag.lift.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null)
                $tag.overlay.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
            } catch { }
        }
    }
    $WpPanel.Children.Clear()
}

function Add-MoreCards {
    $slice = @($script:view | Select-Object -Skip $script:shown -First $script:pageSize)
    foreach ($it in $slice) { $WpPanel.Children.Add((New-WallpaperCard $it)) | Out-Null }
    $script:shown += $slice.Count
    $WpCount.Text = "$($script:view.Count) clips  ·  showing $($script:shown)"
    $MoreBtn.Visibility = if ($script:shown -lt $script:view.Count) { 'Visible' } else { 'Collapsed' }
}

function Reset-Grid {
    Clear-WallpaperGrid
    $script:view = Get-Filtered
    $script:shown = 0
    $skelCount = [Math]::Min(8, [Math]::Max(0, $script:view.Count))
    for ($i = 0; $i -lt $skelCount; $i++) { $WpPanel.Children.Add((New-SkeletonCard)) | Out-Null }
    $WpCount.Text = "$($script:view.Count) clips"
    if ($skelCount -eq 0) {
        $WpCount.Text = '0 clips  ·  no matches'
        $MoreBtn.Visibility = 'Collapsed'
        return
    }
    if (-not $script:gridTimer) {
        $script:gridTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:gridTimer.Interval = [TimeSpan]::FromMilliseconds(190)
        $script:gridTimer.Add_Tick({
            $script:gridTimer.Stop()
            Clear-WallpaperGrid
            Add-MoreCards
        })
    }
    $script:gridTimer.Stop()
    $script:gridTimer.Start()
}

$MoreBtn.Add_Click({ Add-MoreCards })
$SearchBox.Add_TextChanged({
    $SearchHint.Visibility = if ($SearchBox.Text.Length -eq 0) { 'Visible' } else { 'Collapsed' }
    if ($script:searchTimer) { $script:searchTimer.Stop() }
    $script:searchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:searchTimer.Interval = [TimeSpan]::FromMilliseconds(250)
    $script:searchTimer.Add_Tick({
        $script:searchTimer.Stop()
        Reset-Grid
    })
    $script:searchTimer.Start()
})
$TypeBox.Add_SelectionChanged({ Reset-Grid })
$SortBox.Add_SelectionChanged({ Reset-Grid })

Reset-Grid

# ---------------- custom backgrounds + online rain picks ----------------
foreach ($t in @('45 seconds', '90 seconds', '2 minutes', '3 minutes', 'Full video')) { $CustomLenBox.Items.Add($t) | Out-Null }
$CustomLenBox.SelectedIndex = 1

$CustomUrlBox.Add_TextChanged({
    $CustomUrlHint.Visibility = if ($CustomUrlBox.Text.Length -eq 0) { 'Visible' } else { 'Collapsed' }
})
$CustomUrlBox.Add_KeyDown({
    param($s, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Return) { Start-CustomLinkWallpaper }
})
$BtnCustomUrl.Add_Click({ Start-CustomLinkWallpaper })
$BtnCustomVideo.Add_Click({ Start-LocalVideoWallpaper })
$BtnCustomPhoto.Add_Click({
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Pick a photo for the desktop'
    $dlg.Filter = 'Images (*.jpg;*.jpeg;*.png;*.bmp;*.webp)|*.jpg;*.jpeg;*.png;*.bmp;*.webp|All files (*.*)|*.*'
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Set-PhotoWallpaper $dlg.FileName }
})
$BtnRainSearch.Add_Click({ Start-Process 'https://www.youtube.com/results?search_query=rain+on+window+4k+ambience+no+ads' })

$script:RainPicks = @(
    [pscustomobject]@{ id = '1Up60kYM8eU'; title = '4K Window View with Rain and Thunder'; character = 'rainy window'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true },
    [pscustomobject]@{ id = 'SMAW3uW3VgU'; title = '4K Rainy Window in New York City'; character = 'city rain'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true },
    [pscustomobject]@{ id = 'K3zmaxSHNsE'; title = 'Cyberpunk Rain Ambience - Neon Night'; character = 'neon rain'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true },
    [pscustomobject]@{ id = 'zog_6r6TAaA'; title = 'New York Window Rain Ambience in 4K'; character = 'window rain'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true },
    [pscustomobject]@{ id = 'xPHiHTmt2FU'; title = 'Rain on a City Street - Night Traffic'; character = 'street rain'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true },
    [pscustomobject]@{ id = 'Trov1ktjbKQ'; title = 'Kaizora City in Gentle Rainfall'; character = 'cyberpunk rain'; track = 'online rain pick'; type = 'video'; duration = 90; views = 0; maxSeconds = 90; noDownload = $true }
)
foreach ($rp in $script:RainPicks) { $RainPanel.Children.Add((New-WallpaperCard $rp)) | Out-Null }

# ---------------- cursor cards ----------------
function New-CursorPreviewImage([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $ms = New-Object System.IO.MemoryStream
        $ms.Write($bytes, 0, $bytes.Length)
        $ms.Position = 0
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.StreamSource = $ms
        $bmp.EndInit()
        $bmp.Freeze()
        $ms.Dispose()
        return $bmp
    } catch { return $null }
}

function Update-CursorPreviews {
    $shape = [string]$script:App.cursorShape
    if (-not $shape) { $shape = 'Classic' }
    foreach ($name in $script:CursorImages.Keys) {
        $dir = Get-CursorDir $name $shape
        $src = New-CursorPreviewImage (Join-Path $dir 'preview.png')
        $img = $script:CursorImages[$name]
        if ($img) { $img.Source = $src }
        $sub = $script:CursorSubs[$name]
        if ($sub) {
            $sub.Text = if ($shape -eq 'Classic') { 'original arrows / recolored' } else { "drawn $($shape.ToLowerInvariant()) set" }
        }
    }
}

function Update-ShapeButtons {
    foreach ($k in $script:ShapeButtons.Keys) {
        $b = $script:ShapeButtons[$k]
        if ($k -eq $script:App.cursorShape) {
            $b.Background = New-Brush '#2A0F16'
            $b.BorderBrush = New-Brush '#E0192B'
            $b.Foreground = New-Brush '#FFF2EF'
        } else {
            $b.Background = New-Brush '#110D11'
            $b.BorderBrush = New-Brush '#2B1B20'
            $b.Foreground = New-Brush '#9C918D'
        }
    }
}

function Update-CursorButtons {
    foreach ($k in $script:CursorButtons.Keys) {
        $b = $script:CursorButtons[$k]
        if ($k -eq $script:App.cursor) {
            $b.Background = New-Brush '#2A0F16'
            $b.BorderBrush = New-Brush '#E0192B'
        } else {
            $b.Background = New-Brush '#0F0B0F'
            $b.BorderBrush = New-Brush '#24171B'
        }
    }
    $now = if ($script:App.cursor) { $script:App.cursor } else { 'Windows default' }
    $shape = if ($script:App.cursorShape) { $script:App.cursorShape } else { 'Classic' }
    $auto = if ($AutoCursor -and $AutoCursor.IsChecked) { 'on' } else { 'off' }
    if ($CursorNow) { $CursorNow.Text = "current: $now  ·  shape: $shape  ·  auto: $auto" }
}

foreach ($shape in $script:CursorShapes) {
    $sb = New-Object System.Windows.Controls.Button
    $sb.Content = $shape
    $sb.Style = $win.FindResource('Ghost')
    $sb.Height = 30
    $sb.FontSize = 10
    $sb.Padding = '12,4'
    $sb.Margin = '0,0,7,7'
    $sb.Tag = $shape
    [System.Windows.Automation.AutomationProperties]::SetName($sb, "Cursor shape $shape")
    $sb.Add_Click({
        param($s, $e)
        $shape = [string]$s.Tag
        if (-not $shape) { return }
        $script:App.cursorShape = $shape
        Save-Settings
        Update-ShapeButtons
        Update-CursorPreviews
        if ($script:App.cursor) { Set-CursorPreset ([string]$script:App.cursor) }
        else { Update-CursorButtons }
    })
    $ShapePanel.Children.Add($sb) | Out-Null
    $script:ShapeButtons[$shape] = $sb
}

foreach ($name in @('Gold', 'Frost', 'Violet', 'Ember', 'Mono', 'Wallpaper')) {
    $dir = Get-CursorDir $name $(if ($script:App.cursorShape) { $script:App.cursorShape } else { 'Classic' })
    $card = New-Object System.Windows.Controls.Border
    $card.Width = 200
    $card.Margin = '0,0,14,14'
    $card.Padding = '12'
    $card.Background = New-Brush '#0F0B0F'
    $card.BorderBrush = New-Brush '#24171B'
    $card.BorderThickness = '1'
    $card.CornerRadius = '10'
    $card.Tag = $name
    $card.Add_MouseEnter({
        param($s, $e)
        $s.BorderBrush = New-Brush '#6E1622'
        $s.Background = New-Brush '#140E12'
    })
    $card.Add_MouseLeave({
        param($s, $e)
        if ($script:App.cursor -eq [string]$s.Tag) {
            $s.BorderBrush = New-Brush '#E0192B'
            $s.Background = New-Brush '#2A0F16'
        } else {
            $s.BorderBrush = New-Brush '#24171B'
            $s.Background = New-Brush '#0F0B0F'
        }
    })

    $sp = New-Object System.Windows.Controls.StackPanel
    $img = New-Object System.Windows.Controls.Image
    $img.Width = 128
    $img.Height = 128
    $img.Stretch = 'Uniform'
    $img.HorizontalAlignment = 'Left'
    $img.Source = New-CursorPreviewImage (Join-Path $dir 'preview.png')
    $sp.Children.Add($img) | Out-Null
    $script:CursorImages[$name] = $img

    $lbl = New-Object System.Windows.Controls.TextBlock
    $lbl.Text = $name
    $lbl.Foreground = New-Brush '#F2EAE6'
    $lbl.FontFamily = 'Bahnschrift'
    $lbl.FontSize = 17
    $lbl.Margin = '0,8,0,0'
    $sp.Children.Add($lbl) | Out-Null

    $sub = New-Object System.Windows.Controls.TextBlock
    $sub.Text = 'arrow + hand'
    $sub.Foreground = New-Brush '#7E7370'
    $sub.FontSize = 9.5
    $sub.Margin = '0,1,0,7'
    $sp.Children.Add($sub) | Out-Null
    $script:CursorSubs[$name] = $sub

    $use = New-Object System.Windows.Controls.Button
    $use.Content = 'USE'
    $use.Style = $win.FindResource('Ghost')
    $use.Height = 28
    $use.FontSize = 10
    $use.Tag = $name
    $use.Add_Click({ param($s, $e) Set-CursorPreset ([string]$s.Tag) })
    $sp.Children.Add($use) | Out-Null

    $card.Child = $sp
    $CurPanel.Children.Add($card) | Out-Null
    $script:CursorButtons[$name] = $card
}
Update-ShapeButtons
Update-CursorPreviews
Update-CursorButtons

function Save-CursorDrawingFile {
    $strokesOut = @()
    foreach ($st in @($script:CursorStrokes)) {
        $ptsOut = @()
        foreach ($p in @($st.points)) {
            $ptsOut += ,@([Math]::Round([double]$p[0], 4), [Math]::Round([double]$p[1], 4))
        }
        if ($ptsOut.Count) {
            $strokesOut += [pscustomobject]@{
                points = $ptsOut
                width  = [Math]::Round([double]$st.width, 4)
            }
        }
    }
    $obj = [ordered]@{
        strokes   = $strokesOut
        hotspot   = @([Math]::Round([double]$script:CursorHotspot[0], 4), [Math]::Round([double]$script:CursorHotspot[1], 4))
        brushBase = 64
    }
    try {
        Write-JsonFileAtomic -Path (Join-Path $Root 'custom-cursor.json') -Data $obj -Depth 8
        return $true
    } catch {
        Set-Status ('Cursor drawing could not be saved: ' + $_.Exception.Message)
        return $false
    }
}

$CurDrawBrush.Add_ValueChanged({ $CurDrawBrushVal.Text = [string][int]$CurDrawBrush.Value })
Update-CursorHotspotText
Update-CursorEditor

$BtnCurDraw.Add_Click({
    $script:CursorDrawMode = -not $script:CursorDrawMode
    $script:CursorHotspotMode = $false
    $BtnCurHotspot.Content = 'SET HOTSPOT'
    $BtnCurDraw.Content = if ($script:CursorDrawMode) { 'STOP DRAWING' } else { 'START DRAWING' }
    $CurDrawStatus.Text = if ($script:CursorDrawMode) { 'drawing on - sketch in the grid' } else { "drawing has $($script:CursorStrokes.Count) strokes" }
})
$BtnCurHotspot.Add_Click({
    $script:CursorHotspotMode = -not $script:CursorHotspotMode
    $BtnCurHotspot.Content = if ($script:CursorHotspotMode) { 'CLICK THE SPOT' } else { 'SET HOTSPOT' }
    if ($script:CursorHotspotMode) { $CurDrawStatus.Text = 'click inside the grid to place the click point' }
})
$BtnCurUndo.Add_Click({
    if (-not $script:CursorStrokes.Count) { $CurDrawStatus.Text = 'nothing to undo'; return }
    $script:CursorStrokes = @($script:CursorStrokes | Select-Object -First ($script:CursorStrokes.Count - 1))
    Save-CursorDrawingFile
    Update-CursorEditor
    $CurDrawStatus.Text = "undo - $($script:CursorStrokes.Count) strokes left"
})
$BtnCurClear.Add_Click({
    $script:CursorStrokes = @()
    Save-CursorDrawingFile
    Update-CursorEditor
    $CurDrawStatus.Text = 'cleared - draw a new pointer'
})

$CursorDrawCanvas.Add_MouseLeftButtonDown({
    param($s, $e)
    $pos = $e.GetPosition($CursorDrawCanvas)
    $x = [Math]::Min(256.0, [Math]::Max(0.0, $pos.X))
    $y = [Math]::Min(256.0, [Math]::Max(0.0, $pos.Y))
    if ($script:CursorHotspotMode) {
        $script:CursorHotspot = @([Math]::Round($x / 256.0, 4), [Math]::Round($y / 256.0, 4))
        $script:CursorHotspotMode = $false
        $BtnCurHotspot.Content = 'SET HOTSPOT'
        Save-CursorDrawingFile
        Update-CursorEditor
        Update-CursorHotspotText
        $CurDrawStatus.Text = 'hotspot moved - build the cursor to use it'
        return
    }
    if (-not $script:CursorDrawMode) {
        $script:CursorDrawMode = $true
        $BtnCurDraw.Content = 'STOP DRAWING'
    }
    $pt = @([Math]::Round($x / 256.0, 4), [Math]::Round($y / 256.0, 4))
    $script:CursorCurrentStroke = [pscustomobject]@{
        points = ,$pt
        width  = [Math]::Round([double]$CurDrawBrush.Value / 64.0, 4)
    }
    $script:CursorIsDrawing = $true
    $CursorDrawCanvas.CaptureMouse() | Out-Null
    $theme = $WidgetThemes[$script:App.theme]
    if (-not $theme) { $theme = $WidgetThemes['Crimson'] }
    $hex = if ($theme) { Get-ThemeHex ([string]$theme.red) } else { '#F7F4F1' }
    $b = New-Brush $hex
    Add-PreviewEllipse $CursorDrawCanvas $x $y ([Math]::Max(1.0, [double]$CurDrawBrush.Value * 2.0)) $b 0 $true
})
$CursorDrawCanvas.Add_MouseMove({
    param($s, $e)
    if (-not $script:CursorIsDrawing -or -not $script:CursorCurrentStroke) { return }
    if ($e.LeftButton -ne 'Pressed') { return }
    $pos = $e.GetPosition($CursorDrawCanvas)
    $x = [Math]::Min(256.0, [Math]::Max(0.0, $pos.X))
    $y = [Math]::Min(256.0, [Math]::Max(0.0, $pos.Y))
    $pts = @($script:CursorCurrentStroke.points)
    $last = $pts[$pts.Count - 1]
    $nx = $x / 256.0
    $ny = $y / 256.0
    if ([Math]::Abs($nx - [double]$last[0]) -lt 0.004 -and [Math]::Abs($ny - [double]$last[1]) -lt 0.004) { return }
    $pts += ,@([Math]::Round($nx, 4), [Math]::Round($ny, 4))
    $script:CursorCurrentStroke.points = $pts
    $theme = $WidgetThemes[$script:App.theme]
    if (-not $theme) { $theme = $WidgetThemes['Crimson'] }
    $hex = if ($theme) { Get-ThemeHex ([string]$theme.red) } else { '#F7F4F1' }
    $b = New-Brush $hex
    Add-PreviewLine $CursorDrawCanvas ([double]$last[0] * 256) ([double]$last[1] * 256) $x $y $b ([Math]::Max(1.0, [double]$CurDrawBrush.Value * 4.0))
})
$CursorDrawCanvas.Add_MouseLeftButtonUp({
    param($s, $e)
    if (-not $script:CursorIsDrawing -or -not $script:CursorCurrentStroke) { return }
    $script:CursorStrokes += $script:CursorCurrentStroke
    $script:CursorIsDrawing = $false
    $script:CursorCurrentStroke = $null
    $CursorDrawCanvas.ReleaseMouseCapture()
    Save-CursorDrawingFile
    Update-CursorEditor
    $CurDrawStatus.Text = "drawing has $($script:CursorStrokes.Count) strokes - set the hotspot, then build"
})

$BtnCurBuild.Add_Click({
    if (-not $script:CursorStrokes.Count) {
        $CurDrawStatus.Text = 'draw something first, then build'
        return
    }
    if (-not (Test-Path -LiteralPath $CustomCursorBuilder)) {
        $CurDrawStatus.Text = 'Build-CustomCursor.ps1 is missing'
        Set-Status 'Cursor builder missing'
        return
    }
    if (-not (Save-CursorDrawingFile)) {
        $CurDrawStatus.Text = 'drawing could not be saved - build cancelled'
        return
    }
    $theme = $WidgetThemes[$script:App.theme]
    if (-not $theme) { $theme = $WidgetThemes['Crimson'] }
    $inner = @(([string]$theme.gold) -split ',')
    $outer = @(([string]$theme.red) -split ',')
    $bg = @(([string]$theme.panel) -split ',')
    $innerRgb = "$($inner[0]),$($inner[1]),$($inner[2])"
    $outerRgb = "$($outer[0]),$($outer[1]),$($outer[2])"
    $bgRgb = "$($bg[0]),$($bg[1]),$($bg[2])"
    try {
        $CurDrawStatus.Text = 'building .cur set...'
        & $CustomCursorBuilder -Json (Join-Path $Root 'custom-cursor.json') -Name 'Drawn' -InnerRgb $innerRgb -OuterRgb $outerRgb -BgRgb $bgRgb -Quiet | Out-Null
        if (-not (Test-Path -LiteralPath (Join-Path $CursorsDir 'Drawn\Arrow.cur'))) { throw 'cursor build produced no files' }
        $script:App.cursorShape = 'Classic'
        Set-CursorPreset 'Drawn'
        $CurDrawStatus.Text = "drawn cursor active - $($script:CursorStrokes.Count) strokes, hotspot $([int][Math]::Round($script:CursorHotspot[0] * 64)),$([int][Math]::Round($script:CursorHotspot[1] * 64))"
        Set-Status 'Custom drawn cursor built and applied'
    } catch {
        $CurDrawStatus.Text = 'build failed: ' + $_.Exception.Message
        Set-Status ('Drawn cursor build failed: ' + $_.Exception.Message)
    }
})

$AutoCursor.IsChecked = $script:App.autoCursor
$AutoCursor.Add_Click({
    $script:App.autoCursor = [bool]$AutoCursor.IsChecked
    Save-Settings
    if ($script:App.autoCursor) {
        $t = $WidgetThemes[$script:App.theme]
        if ($t) { Set-CursorPreset $t.cursor }
    }
})

$BtnRestoreCur.Add_Click({ Restore-WindowsCursor; Update-SchemeList })
$BtnImportCur.Add_Click({ Import-CursorFile; Update-SchemeList })
$BtnMoreCur.Add_Click({ Start-Process 'https://custom-cursor.com/en' })
$BtnInstallPack.Add_Click({ Install-CursorPack })
$BtnApplyScheme.Add_Click({ Apply-CursorScheme ([string]$SchemeBox.SelectedItem) })
$BtnRefreshSchemes.Add_Click({ Update-SchemeList; Set-Status 'Cursor scheme list refreshed' })
Update-SchemeList

$AutoTheme.IsChecked = [bool]$script:App.autoTheme
$AutoTheme.Add_Click({
    $script:App.autoTheme = [bool]$AutoTheme.IsChecked
    Save-Settings
})
$BtnCustomColor.Add_Click({
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.ColorDialog
    $dlg.FullOpen = $true
    $dlg.AnyColor = $true
    try {
        $t = $WidgetThemes[$script:App.theme]
        if ($t -and $t.dot -match '^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') {
            $dlg.Color = [System.Drawing.Color]::FromArgb(255, [Convert]::ToInt32($Matches[1], 16), [Convert]::ToInt32($Matches[2], 16), [Convert]::ToInt32($Matches[3], 16))
        }
    } catch { }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $hex = ('#{0:X2}{1:X2}{2:X2}' -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B)
        Set-CustomTheme $hex
        $CustomNow.Text = "custom accent $hex"
    }
})

# ---------------- system page ----------------
function Update-ThemeButtons {
    foreach ($k in $script:ThemeButtons.Keys) {
        $b = $script:ThemeButtons[$k]
        if ($k -eq $script:App.theme) {
            $b.Background = New-Brush '#2A0F16'
            $b.BorderBrush = New-Brush '#E0192B'
        } else {
            $b.Background = New-Brush '#110D11'
            $b.BorderBrush = New-Brush '#2B1B20'
        }
    }
    $dot = ''
    try { $dot = [string]$WidgetThemes[$script:App.theme].dot } catch { }
    $ThemeNow.Text = if ($dot) { "current: $($script:App.theme)  ·  $dot" } else { "current: $($script:App.theme)" }
}

foreach ($name in $WidgetThemes.Keys) {
    $t = $WidgetThemes[$name]
    $b = New-Object System.Windows.Controls.Button
    $b.Style = $win.FindResource('Ghost')
    $b.Padding = '10,6'
    $b.Margin = '0,0,7,7'
    $b.Tag = $name

    $sp = New-Object System.Windows.Controls.StackPanel
    $sp.Orientation = 'Horizontal'
    $dot = New-Object System.Windows.Shapes.Ellipse
    $dot.Width = 8; $dot.Height = 8
    $dot.Fill = New-Brush $t.dot
    $dot.Margin = '0,0,6,0'
    $sp.Children.Add($dot) | Out-Null
    $lbl = New-Object System.Windows.Controls.TextBlock
    $lbl.Text = $name
    $lbl.FontSize = 11
    $sp.Children.Add($lbl) | Out-Null
    $b.Content = $sp
    $b.Add_Click({ param($s, $e) Apply-WidgetTheme ([string]$s.Tag) })
    [System.Windows.Automation.AutomationProperties]::SetName($b, $name)
    $ThemePanel.Children.Add($b) | Out-Null
    $script:ThemeButtons[$name] = $b
}
Update-ThemeButtons
# the saved theme is the source of truth after a restart
Apply-WidgetTheme $script:App.theme

function Refresh-SystemUi {
    $look = Get-Look
    $DarkCheck.IsChecked = $look.Dark
    $TransCheck.IsChecked = $look.Transparent
    $TtbStatus.Text = if (-not $script:TranslucentTb.Found) {
        'TranslucentTB is not installed — taskbar appearance controls are unavailable'
    } elseif (@(Get-TranslucentTbProcesses).Count -gt 0) {
        'TranslucentTB is running'
    } else {
        'TranslucentTB is off — taskbar is Windows default'
    }
    $StartAccentChk.IsChecked = [bool]$script:App.startAccent
    $StartStatus.Text = if ($script:App.startAccent) { "Accent follows $($script:App.theme)" } else { 'Accent matching off - Windows accent left unchanged' }
    Update-ThemeButtons
}
Refresh-SystemUi

$BtnApplyLook.Add_Click({ Apply-Look ([bool]$DarkCheck.IsChecked) ([bool]$TransCheck.IsChecked) })
$BtnRestartExp.Add_Click({ Restart-Explorer })
$BtnBlur.Add_Click({ Enable-TaskbarBlur; Refresh-SystemUi })
$BtnTaskbarOff.Add_Click({ Disable-Taskbar; Refresh-SystemUi })
$BtnOldBg.Add_Click({ Use-OldWallpaper })
$BtnOldBg2.Add_Click({ Use-OldWallpaper })
$BtnCarScene.Add_Click({ Show-CarScene })
$BtnMatchPalette.Add_Click({ Match-WallpaperPalette })
$BtnDownloads.Add_Click({ $d = Join-Path $MavuikaRoot 'Downloads'; New-Item -ItemType Directory -Force -Path $d | Out-Null; Start-Process explorer $d })
$BtnOpenLively.Add_Click({ Open-Lively })

# ---------------- job poll ----------------
$script:poll = New-Object System.Windows.Threading.DispatcherTimer
$script:poll.Interval = [TimeSpan]::FromSeconds(1)
$script:poll.Add_Tick({
    Complete-WidgetDownload
    if (-not $script:job) { return }

    $state = $script:job.State
    $timedOut = $false
    if ($state -notin @('Completed', 'Failed', 'Stopped')) {
        if (-not $script:jobStartedAt) { $script:jobStartedAt = Get-Date }
        $elapsed = (Get-Date) - $script:jobStartedAt
        if ($elapsed.TotalMinutes -ge $script:jobTimeoutMinutes) {
            Stop-Job $script:job -ErrorAction SilentlyContinue
            $timedOut = $true
            $state = 'Stopped'
        } else {
            $BusyBar.ToolTip = "$($script:jobTitle) - running for $([int]$elapsed.TotalSeconds)s"
            return
        }
    }

    $startedAt = $script:jobStartedAt
    $out = Receive-Job $script:job 2>&1 | Out-String
    if ($out.Length -gt 12000) { $out = $out.Substring($out.Length - 12000) }
    $ok = ($state -eq 'Completed' -and -not $timedOut)
    $failure = if ($timedOut) { "timed out after $($script:jobTimeoutMinutes) minutes" } else { '' }
    Add-Content $JobLog ("[{0}] {1} {2} :: {3}{4}`r`n{5}" -f (Get-Date -Format 'HH:mm:ss'), $script:jobKind, $script:jobTitle, $state, $(if ($timedOut) { ' (timeout)' } else { '' }), $out)
    $script:job | Remove-Job -Force -ErrorAction SilentlyContinue
    $script:job = $null
    $script:jobStartedAt = $null
    $script:busy = $false
    $BusyBar.Visibility = 'Collapsed'
    $BusyBar.ToolTip = $null

    $applied = $null
    if ($script:jobKind -in @('car', 'wall', 'customwall', 'localwall')) {
        try {
            $applied = Get-Content (Join-Path $Root 'last-applied.json') -Raw | ConvertFrom-Json
        } catch {
            $failure = 'the builder finished but did not write last-applied.json'
        }
        $confirmed = $false
        if ($applied -and $applied.appliedAt -and $startedAt) {
            try {
                $appliedAt = [datetime]::Parse([string]$applied.appliedAt)
                if ($appliedAt -ge $startedAt.AddSeconds(-2)) { $confirmed = $true }
            } catch { }
        }
        if ($ok -and -not $confirmed) {
            $ok = $false
            if (-not $failure) { $failure = 'the builder finished without confirming that the wallpaper was applied' }
        }
    }

    if ($ok) {
        if ($script:jobKind -eq 'car') {
            if ($AutoTheme.IsChecked -and $applied) {
                $thumb = Join-Path ([string]$applied.library) 'thumbnail.jpg'
                if (Test-Path -LiteralPath $thumb) { Set-ThemeFromThumbnail $thumb }
            }
            Set-Status 'Rain City JDM scene applied to Lively'
        }
        elseif ($script:jobKind -in @('wall', 'customwall', 'localwall')) {
            $title = $script:jobTitle
            $thumb = $null
            if ($applied) {
                if ($applied.title) { $title = [string]$applied.title }
                if ($applied.library) { $thumb = Join-Path ([string]$applied.library) 'thumbnail.jpg' }
            }
            if ($AutoTheme.IsChecked -and $thumb -and (Test-Path -LiteralPath $thumb)) {
                Set-ThemeFromThumbnail $thumb
            }
            if ($CustomStatus) { $CustomStatus.Text = "applied: $title" }
            Set-Status "Wallpaper applied: $title"
        }
        else {
            Update-DownloadsBadge
            Set-Status "Downloaded: $($script:jobTitle) → Downloads"
        }
    } else {
        $detail = ($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
        if ($detail -and $detail.Length -gt 160) { $detail = $detail.Substring(0, 160) + '...' }
        if (-not $failure) { $failure = if ($detail) { $detail } else { 'see jobs.log for the builder output' } }
        if ($CustomStatus -and $script:jobKind -in @('customwall', 'localwall')) {
            $CustomStatus.Text = 'background build failed - check Documents\Teshii\jobs.log'
        }
        Set-Status "Job failed: $($script:jobTitle) - $failure"
    }
})
$script:poll.Start()

# ---------------- wallpaper palette watcher ----------------
$script:LastPaletteCheck = ''
try {
    $s0 = Get-WallpaperSourcePath
    if ($s0) { $script:LastPaletteCheck = "$s0|" + (Get-Item -LiteralPath $s0).LastWriteTimeUtc.Ticks }
} catch { }
$script:paletteWatch = New-Object System.Windows.Threading.DispatcherTimer
$script:paletteWatch.Interval = [TimeSpan]::FromSeconds(12)
$script:paletteWatch.Add_Tick({
    if (-not $AutoTheme.IsChecked) { return }
    if ($script:busy) { return }
    try {
        $src = Get-WallpaperSourcePath
        if (-not $src) { return }
        $stamp = (Get-Item -LiteralPath $src).LastWriteTimeUtc.Ticks
        $sig = "$src|$stamp"
        if ($script:LastPaletteCheck -eq $sig) { return }
        $script:LastPaletteCheck = $sig
        Set-ThemeFromThumbnail $src
        Set-Status 'Wallpaper changed - palette auto-matched across widgets, Start, cursor and crosshair'
    } catch { }
})
$script:paletteWatch.Start()

$win.Add_Closed({
    foreach ($timer in @($script:poll, $script:paletteWatch)) {
        if ($timer) { try { $timer.Stop() } catch { } }
    }
    if ($script:widgetDownload) {
        $download = $script:widgetDownload
        try { Stop-Job $download.Job -ErrorAction SilentlyContinue } catch { }
        try { Remove-Job $download.Job -Force -ErrorAction SilentlyContinue } catch { }
        Remove-Item -LiteralPath $download.File -Force -ErrorAction SilentlyContinue
        $script:widgetDownload = $null
    }
    if ($script:job) {
        try { Stop-Job $script:job -ErrorAction SilentlyContinue } catch { }
        try { Remove-Job $script:job -Force -ErrorAction SilentlyContinue } catch { }
        $script:job = $null
    }
    if ($script:SingleInstanceMutex) {
        try { $script:SingleInstanceMutex.ReleaseMutex() } catch { }
        try { $script:SingleInstanceMutex.Dispose() } catch { }
        $script:SingleInstanceMutex = $null
    }
})

if ($script:StartupWarnings.Count -gt 0) {
    foreach ($warning in $script:StartupWarnings) {
        try {
            ("[{0}] startup: {1}" -f (Get-Date -Format 's'), $warning) |
                Add-Content -LiteralPath (Join-Path $Root 'studio.log') -ErrorAction SilentlyContinue
        } catch { }
    }
    Set-Status ([string]$script:StartupWarnings[0])
}

if ($Test) {
    $win.Close()
    "test ok"
    return
}

[void]$win.ShowDialog()
