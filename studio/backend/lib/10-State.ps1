# Persisted state readers and the widget / theme / cursor catalogs.

$script:ThemeRegistry = [ordered]@{
    Crimson = @{ red = '230,28,28,255'; gold = '233,190,110,255'; line = '230,28,28,130'; panel = '26,7,9,188'; dot = '#E61C1C'; cursor = 'Gold'; text = '247,244,241,246'; dim = '238,230,224,155'; muted = '238,230,224,110'; track = '255,255,255,22' }
    Frost   = @{ red = '56,189,248,255'; gold = '216,240,255,255'; line = '56,189,248,130'; panel = '7,18,28,188'; dot = '#38BDF8'; cursor = 'Frost'; text = '240,248,255,246'; dim = '210,230,245,155'; muted = '190,215,232,110'; track = '255,255,255,22' }
    Violet  = @{ red = '168,85,247,255'; gold = '240,200,255,255'; line = '168,85,247,130'; panel = '18,9,27,188'; dot = '#A855F7'; cursor = 'Violet'; text = '248,242,255,246'; dim = '225,205,245,155'; muted = '205,185,225,110'; track = '255,255,255,22' }
    Ember   = @{ red = '255,110,40,255'; gold = '255,205,140,255'; line = '255,110,40,130'; panel = '26,12,7,188'; dot = '#FF6E28'; cursor = 'Ember'; text = '255,246,238,246'; dim = '240,220,200,155'; muted = '225,200,175,110'; track = '255,255,255,22' }
    Mono    = @{ red = '236,236,236,255'; gold = '176,176,176,255'; line = '236,236,236,120'; panel = '17,17,17,190'; dot = '#D7D7D7'; cursor = 'Mono'; text = '245,245,245,246'; dim = '205,205,205,155'; muted = '160,160,160,110'; track = '255,255,255,22' }
    Paper   = @{ red = '122,92,60,255'; gold = '72,52,34,255'; line = '122,92,60,80'; panel = '247,243,235,238'; dot = '#7A5C3C'; cursor = 'Gold'; text = '38,32,27,246'; dim = '80,70,55,170'; muted = '110,95,75,135'; track = '60,45,30,28' }
    Wallpaper = @{ red = '56,189,248,255'; gold = '216,240,255,255'; line = '56,189,248,130'; panel = '7,18,28,188'; dot = '#38BDF8'; cursor = 'Wallpaper'; text = '240,248,255,246'; dim = '210,230,245,155'; muted = '190,215,232,110'; track = '255,255,255,22' }
    Custom  = @{ red = '168,85,247,255'; gold = '240,200,255,255'; line = '168,85,247,130'; panel = '18,9,27,188'; dot = '#A855F7'; cursor = 'Violet'; text = '248,242,255,246'; dim = '225,205,245,155'; muted = '205,185,225,110'; track = '255,255,255,22' }
}

$script:ThemeDescriptions = [ordered]@{
    Crimson   = 'Deep crimson signal with warm gold highlights.'
    Frost     = 'Ice-blue accents over a cold obsidian panel.'
    Violet    = 'Electric violet with soft lilac signals.'
    Ember     = 'Molten orange over a charred amber panel.'
    Mono      = 'Neutral graphite with a paper-white signal.'
    Paper     = 'Light parchment panels with umber ink.'
    Wallpaper = 'Sampled live from the active wallpaper image.'
    Custom    = 'Your own palette, applied across the desktop.'
}

$script:WidgetCatalog = @(
    [pscustomobject]@{ id = 'Clock';      name = 'Clock';      folder = 'Mavuika\Clock';      ini = 'Clock.ini';      desc = 'Oversized time, weekday and a sweeping second line.'; group = 'Core';   w = 300; h = 152; ax = 'left';  x = 48;  ay = 'top';    y = 46 },
    [pscustomobject]@{ id = 'System';     name = 'System';     folder = 'Mavuika\System';     ini = 'System.ini';     desc = 'CPU, memory, disk and network, at a glance.';        group = 'Core';   w = 280; h = 252; ax = 'right'; x = 325; ay = 'top';    y = 53 },
    [pscustomobject]@{ id = 'Player';     name = 'Player';     folder = 'Mavuika\Player';     ini = 'Player.ini';     desc = 'Now playing from any browser or media app.';          group = 'Core';   w = 320; h = 92;  ax = 'left';  x = 45;  ay = 'bottom'; y = 143 },
    [pscustomobject]@{ id = 'Visualizer'; name = 'Visualizer'; folder = 'Mavuika\Visualizer'; ini = 'Visualizer.ini'; desc = '16-band audio spectrum with a soft baseline.';         group = 'Core';   w = 256; h = 106; ax = 'right'; x = 304; ay = 'bottom'; y = 154 },
    [pscustomobject]@{ id = 'Date';       name = 'Date';       folder = 'Mavuika\Date';       ini = 'Date.ini';       desc = 'Big calendar date, week number and year progress.';      group = 'Time';   w = 280; h = 132; ax = 'right'; x = 325; ay = 'top';    y = 325 },
    [pscustomobject]@{ id = 'Countdown';  name = 'Countdown';  folder = 'Mavuika\Countdown';  ini = 'Countdown.ini';  desc = 'Days until a date you choose, with a label.';             group = 'Time';   w = 280; h = 132; ax = 'right'; x = 325; ay = 'bottom'; y = 315 },
    [pscustomobject]@{ id = 'Drives';     name = 'Drives';     folder = 'Mavuika\Drives';     ini = 'Drives.ini';     desc = 'Free space bars for two drives.';                       group = 'System'; w = 280; h = 178; ax = 'right'; x = 325; ay = 'top';    y = 470 },
    [pscustomobject]@{ id = 'Network';    name = 'Network';    folder = 'Mavuika\Network';    ini = 'Network.ini';    desc = 'Download, upload and total traffic.';                    group = 'System'; w = 280; h = 158; ax = 'left';  x = 45;  ay = 'bottom'; y = 320 },
    [pscustomobject]@{ id = 'Battery';    name = 'Battery';    folder = 'Mavuika\Battery';    ini = 'Battery.ini';    desc = 'Battery or AC status and a slim charge bar.';            group = 'System'; w = 260; h = 112; ax = 'right'; x = 325; ay = 'top';    y = 680 },
    [pscustomobject]@{ id = 'Volume';     name = 'Volume';     folder = 'Mavuika\Volume';     ini = 'Volume.ini';     desc = 'Master volume with mute state.';                         group = 'System'; w = 260; h = 112; ax = 'left';  x = 45;  ay = 'bottom'; y = 445 },
    [pscustomobject]@{ id = 'Launcher';   name = 'Launcher';   folder = 'Mavuika\Launcher';   ini = 'Launcher.ini';   desc = 'Five big buttons: Studio, browser, files, terminal, settings.'; group = 'Tools'; w = 236; h = 236; ax = 'left'; x = 45; ay = 'top'; y = 230 },
    [pscustomobject]@{ id = 'Notes';      name = 'Notes';      folder = 'Mavuika\Notes';      ini = 'Notes.ini';      desc = 'A sticky note that opens notes.txt when clicked.';        group = 'Tools';  w = 300; h = 168; ax = 'left';  x = 45;  ay = 'top';    y = 500 }
)

function Get-WidgetById([string]$Id) {
    return ($script:WidgetCatalog | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

function Get-StudioSettings {
    $defaults = [ordered]@{
        theme = 'Crimson'
        autoTheme = $true
        autoCursor = $false
        autoCrosshair = $true
        startAccent = $true
        cursor = 'Gold'
        cursorShape = 'Classic'
        customPalette = $null
    }
    $saved = Read-JsonData $script:SettingsFile
    if ($saved) {
        foreach ($key in @($defaults.Keys)) {
            $value = Get-Field $saved $key $null
            if ($null -ne $value) { $defaults[$key] = $value }
        }
    }
    $palette = Get-Field $saved 'customPalette' $null
    if ($palette) {
        $defaults.customPalette = [ordered]@{
            red = [string](Get-Field $palette 'red' '')
            gold = [string](Get-Field $palette 'gold' '')
            panel = [string](Get-Field $palette 'panel' '')
        }
    }
    $defaults.theme = [string]$defaults.theme
    if (-not $script:ThemeRegistry.Contains($defaults.theme)) { $defaults.theme = 'Crimson' }
    $defaults.cursor = [string]$defaults.cursor
    $defaults.cursorShape = [string]$defaults.cursorShape
    return [pscustomobject]$defaults
}

function Save-StudioSettings($Settings) {
    $payload = [ordered]@{
        theme = [string](Get-Field $Settings 'theme' 'Crimson')
        autoTheme = [bool](Get-Field $Settings 'autoTheme' $true)
        autoCursor = [bool](Get-Field $Settings 'autoCursor' $false)
        autoCrosshair = [bool](Get-Field $Settings 'autoCrosshair' $true)
        startAccent = [bool](Get-Field $Settings 'startAccent' $true)
        cursor = [string](Get-Field $Settings 'cursor' '')
        cursorShape = [string](Get-Field $Settings 'cursorShape' 'Classic')
        customPalette = Get-Field $Settings 'customPalette' $null
    }
    Write-JsonData $script:SettingsFile $payload 6
}

function Get-WidgetSettings {
    $defaults = [ordered]@{
        enabled = @('Clock', 'System', 'Player', 'Visualizer')
        style = 'Signature'
        corner = 12
        opacity = 74
        hideTags = $false
        hideAccent = $false
        fontUI = 'Segoe UI'
        fontDisplay = 'Bahnschrift'
        clockFormat = '24h'
        dateFormat = 'long'
        systemDrive = 'C:'
        dataDrive = 'D:'
        notes = 'Double-click the Notes widget to open notes.txt. Change colors, shape, fonts and every widget from Teshii Studio.'
        countdownTarget = '2027-01-01'
        countdownLabel = 'New Year'
    }
    $saved = Read-JsonData $script:WidgetStateFile
    if ($saved) {
        foreach ($key in @($defaults.Keys)) {
            if ($key -eq 'enabled') {
                $list = Get-Field $saved 'enabled' $null
                if ($null -ne $list) { $defaults.enabled = @($list | ForEach-Object { [string]$_ }) }
            } else {
                $value = Get-Field $saved $key $null
                if ($null -ne $value) { $defaults[$key] = $value }
            }
        }
    }
    $defaults.corner = [int]$defaults.corner
    $defaults.opacity = [int]$defaults.opacity
    $defaults.hideTags = [bool]$defaults.hideTags
    $defaults.hideAccent = [bool]$defaults.hideAccent
    return [pscustomobject]$defaults
}

function Save-WidgetSettings($Settings) {
    $payload = [ordered]@{
        enabled = @(Get-Field $Settings 'enabled' @() | ForEach-Object { [string]$_ })
        style = [string](Get-Field $Settings 'style' 'Signature')
        corner = [int](Get-Field $Settings 'corner' 12)
        opacity = [int](Get-Field $Settings 'opacity' 74)
        hideTags = [bool](Get-Field $Settings 'hideTags' $false)
        hideAccent = [bool](Get-Field $Settings 'hideAccent' $false)
        fontUI = [string](Get-Field $Settings 'fontUI' 'Segoe UI')
        fontDisplay = [string](Get-Field $Settings 'fontDisplay' 'Bahnschrift')
        clockFormat = [string](Get-Field $Settings 'clockFormat' '24h')
        dateFormat = [string](Get-Field $Settings 'dateFormat' 'long')
        systemDrive = [string](Get-Field $Settings 'systemDrive' 'C:')
        dataDrive = [string](Get-Field $Settings 'dataDrive' 'D:')
        notes = [string](Get-Field $Settings 'notes' '')
        countdownTarget = [string](Get-Field $Settings 'countdownTarget' '2027-01-01')
        countdownLabel = [string](Get-Field $Settings 'countdownLabel' 'New Year')
    }
    Write-JsonData $script:WidgetStateFile $payload 8
}

function Get-ThemePalette([string]$Name) {
    if (-not $Name) { $Name = 'Crimson' }
    if ($Name -eq 'Wallpaper') {
        $palette = Get-WallpaperPalette
        $a = @($palette.Accent); $g = @($palette.Gold); $p = @($palette.Panel)
        $hex = if ([string]$palette.Hex -match '^#[0-9A-Fa-f]{6}$') { [string]$palette.Hex } else { ('#{0:X2}{1:X2}{2:X2}' -f $a[0], $a[1], $a[2]) }
        return [ordered]@{
            red = "$($a[0]),$($a[1]),$($a[2]),255"
            gold = "$($g[0]),$($g[1]),$($g[2]),255"
            line = "$($a[0]),$($a[1]),$($a[2]),130"
            panel = "$($p[0]),$($p[1]),$($p[2]),188"
            dot = $hex
            cursor = 'Wallpaper'
            text = '245,247,250,246'
            dim = '220,226,232,160'
            muted = '190,198,206,115'
            track = '255,255,255,24'
        }
    }
    if ($Name -eq 'Custom') {
        $settings = Get-StudioSettings
        $custom = Get-Field $settings 'customPalette' $null
        if ($custom) {
            $red = [string](Get-Field $custom 'red' '168,85,247,255')
            $gold = [string](Get-Field $custom 'gold' '240,200,255,255')
            $panel = [string](Get-Field $custom 'panel' '18,9,27,188')
            if ($red -match '^\d+,\d+,\d+(,\d+)?$' -and $gold -match '^\d+,\d+,\d+(,\d+)?$' -and $panel -match '^\d+,\d+,\d+(,\d+)?$') {
                $redRgb = Convert-TripletToRgb $red
                $goldRgb = Convert-TripletToRgb $gold
                $panelRgb = Convert-TripletToRgb $panel
                $dot = Convert-TripletToHex $red
                return [ordered]@{
                    red = "$redRgb,255"
                    gold = "$goldRgb,255"
                    line = "$redRgb,130"
                    panel = "$panelRgb,188"
                    dot = $dot
                    cursor = 'Violet'
                    text = '248,245,242,246'
                    dim = '225,218,212,160'
                    muted = '196,188,182,115'
                    track = '255,255,255,24'
                }
            }
        }
    }
    $base = $script:ThemeRegistry[$Name]
    if (-not $base) { $base = $script:ThemeRegistry['Crimson'] }
    return [ordered]@{
        red = [string]$base.red
        gold = [string]$base.gold
        line = [string]$base.line
        panel = [string]$base.panel
        dot = [string]$base.dot
        cursor = [string]$base.cursor
        text = [string]$base.text
        dim = [string]$base.dim
        muted = [string]$base.muted
        track = [string]$base.track
    }
}

function Get-ThemePresets {
    $list = @()
    foreach ($name in @('Crimson', 'Frost', 'Violet', 'Ember', 'Mono', 'Paper', 'Wallpaper', 'Custom')) {
        $theme = Get-ThemePalette $name
        $list += [ordered]@{
            id = $name.ToLowerInvariant()
            name = $name
            description = [string]$script:ThemeDescriptions[$name]
            accent = Convert-TripletToHex $theme.red
            gold = Convert-TripletToHex $theme.gold
            panel = Convert-TripletToHex $theme.panel
            text = Convert-TripletToHex $theme.text
            dot = [string]$theme.dot
            cursor = [string]$theme.cursor
            builtIn = ($name -ne 'Custom')
        }
    }
    return @($list)
}

function Get-RainmeterIniText {
    if (-not $script:RainmeterIniCache) {
        $script:RainmeterIniCache = ''
        if (Test-Path -LiteralPath $script:RainmeterIni) {
            try { $script:RainmeterIniCache = [System.IO.File]::ReadAllText($script:RainmeterIni) } catch { }
        }
    }
    return $script:RainmeterIniCache
}

function Get-IniSectionValues([string]$Section) {
    $text = Get-RainmeterIniText
    if (-not $text) { return @{} }
    $pattern = '(?ms)^\[' + [regex]::Escape($Section) + '\]\s*\r?\n(.*?)(?=^\[|\z)'
    $match = [regex]::Match($text, $pattern)
    $values = @{}
    if (-not $match.Success) { return $values }
    foreach ($line in @($match.Groups[1].Value -split "`r?`n")) {
        if ($line -match '^\s*([^;=\[]+?)\s*=\s*(.*?)\s*$') {
            $values[$Matches[1]] = $Matches[2]
        }
    }
    return $values
}

function Get-WidgetDefaultPosition($Widget) {
    $area = Get-WorkArea
    $x = if ($Widget.ax -eq 'right') { [int]($area.Left + $area.Width - $Widget.w - $Widget.x) } else { [int]($area.Left + $Widget.x) }
    $y = if ($Widget.ay -eq 'bottom') { [int]($area.Top + $area.Height - $Widget.h - $Widget.y) } else { [int]($area.Top + $Widget.y) }
    return @([Math]::Max(0, $x), [Math]::Max(0, $y))
}

function Get-WidgetItems {
    $settings = Get-WidgetSettings
    $enabled = @($settings.enabled)
    $area = Get-WorkArea
    $list = @()
    foreach ($widget in $script:WidgetCatalog) {
        $section = Get-IniSectionValues $widget.folder
        $active = ([string]$section['Active']) -eq '1'
        $default = Get-WidgetDefaultPosition $widget
        $x = $default[0]; $y = $default[1]
        if ($section.ContainsKey('WindowX')) {
            $raw = [string]$section['WindowX']
            if ($raw -match '^-?\d+(\.\d+)?$') { $x = [int][Math]::Round([double]$raw) }
            elseif ($raw -match '^(-?\d+(\.\d+)?)%$') { $x = [int][Math]::Round($area.Width * ([double]$Matches[1] / 100.0)) }
        }
        if ($section.ContainsKey('WindowY')) {
            $raw = [string]$section['WindowY']
            if ($raw -match '^-?\d+(\.\d+)?$') { $y = [int][Math]::Round([double]$raw) }
            elseif ($raw -match '^(-?\d+(\.\d+)?)%$') { $y = [int][Math]::Round($area.Height * ([double]$Matches[1] / 100.0)) }
        }
        $list += [ordered]@{
            id = [string]$widget.id
            name = [string]$widget.name
            description = [string]$widget.desc
            category = [string]$widget.group
            enabled = ($enabled -contains $widget.id)
            active = $active
            x = $x
            y = $y
            width = [int]$widget.w
            height = [int]$widget.h
        }
    }
    return @($list)
}

function Get-CursorPacks {
    $settings = Get-StudioSettings
    $dirs = @()
    if (Test-Path -LiteralPath $script:CursorsRoot) {
        $dirs = @(Get-ChildItem -LiteralPath $script:CursorsRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)
    }
    $shapes = @('Classic', 'Dot', 'Ring', 'Cross', 'Blade')
    $parsed = @()
    foreach ($dir in $dirs) {
        $name = [string]$dir.Name
        $shape = 'Classic'
        foreach ($candidate in @('Blade', 'Classic', 'Cross', 'Dot', 'Ring')) {
            $suffix = " $candidate"
            if ($name.EndsWith($suffix)) {
                $shape = $candidate
                $name = $name.Substring(0, $name.Length - $suffix.Length)
                break
            }
        }
        if (-not (Test-Path -LiteralPath (Join-Path $dir.FullName 'Arrow.cur'))) { continue }
        $bytes = 0
        try {
            $bytes = [int]((Get-ChildItem -LiteralPath $dir.FullName -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum)
        } catch { }
        $parsed += [pscustomobject]@{ name = $name; shape = $shape; path = $dir.FullName; bytes = $bytes }
    }
    $list = @()
    foreach ($pack in $parsed) {
        $available = @($parsed | Where-Object { $_.name -eq $pack.name } | ForEach-Object { $_.shape })
        $active = ([string]$settings.cursor -eq $pack.name -and [string]$settings.cursorShape -eq $pack.shape)
        $list += [ordered]@{
            id = ("{0}|{1}" -f $pack.name, $pack.shape)
            name = $pack.name
            shape = $pack.shape
            path = $pack.path
            available = $true
            active = $active
            shapes = @($available)
            bytes = [int]$pack.bytes
        }
    }
    return @($list)
}

function Get-CrosshairState {
    $defaults = [ordered]@{
        style = 'Cross'; color = '#22D3EE'; size = 18; thickness = 2; gap = 6
        opacity = 90; outline = $true; pump = $false; pumpScale = 1.34
        drawBrush = 4; customSize = 120; drawing = @()
    }
    $saved = Read-JsonData $script:CrosshairConfig
    if ($saved) {
        foreach ($key in @($defaults.Keys)) {
            $value = Get-Field $saved $key $null
            if ($null -ne $value) { $defaults[$key] = $value }
        }
    }
    if ([string]$defaults.color -notmatch '^#[0-9A-Fa-f]{6}$') { $defaults.color = '#22D3EE' }
    return [ordered]@{
        style = [string]$defaults.style
        color = [string]$defaults.color
        size = [int]$defaults.size
        thickness = [int]$defaults.thickness
        gap = [int]$defaults.gap
        opacity = [int]$defaults.opacity
        outline = [bool]$defaults.outline
        running = (Test-CrosshairRunning)
        hotkeyToggle = 'Ctrl+Alt+X'
        hotkeyQuit = 'Ctrl+Alt+Q'
        configPath = $script:CrosshairConfig
        scriptAvailable = (Test-Path -LiteralPath $script:CrosshairScript)
    }
}

function Get-TtbDesktopValues([string]$Path) {
    $result = @{ accent = 'blur'; color = '#00000000' }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }
    try {
        $text = [System.IO.File]::ReadAllText($Path)
        $block = [regex]::Match($text, '"desktop_appearance"\s*:\s*\{(?<body>[^}]*)\}')
        if ($block.Success) {
            $accent = [regex]::Match($block.Groups['body'].Value, '"accent"\s*:\s*"([a-z]+)"')
            $color = [regex]::Match($block.Groups['body'].Value, '"color"\s*:\s*"(#[0-9A-Fa-f]+)"')
            if ($accent.Success) { $result.accent = $accent.Groups[1].Value }
            if ($color.Success) { $result.color = $color.Groups[1].Value }
        }
    } catch { }
    return $result
}

function Get-TaskbarState {
    $ttb = Get-TranslucentTbInstall
    $running = [bool](Test-ProcessName 'TranslucentTB')
    $settingsPath = [string](Get-Field $ttb 'SettingsPath' '')
    $editable = [bool]($ttb.Found -and $settingsPath -and (Test-Path -LiteralPath $settingsPath))
    $values = Get-TtbDesktopValues $settingsPath
    $color = [string]$values.color
    if ($color -match '^#[0-9A-Fa-f]{8}$') {
        $color = '#' + $color.Substring(3)
    } elseif ($color -notmatch '^#[0-9A-Fa-f]{6}$') {
        $color = '#000000'
    }
    $detail = if (-not $ttb.Found) { 'TranslucentTB is not installed; the Windows taskbar remains unchanged.' }
        elseif (-not $editable) { 'TranslucentTB is installed, but its settings file was not found.' }
        elseif ($running) { 'TranslucentTB is running and its desktop appearance can be edited.' }
        else { 'TranslucentTB is installed but not running; changes apply the next time it starts.' }
    return [ordered]@{
        installed = [bool]$ttb.Found
        running = $running
        accent = [string]$values.accent
        color = $color
        settingsPath = $(if ($settingsPath) { $settingsPath } else { $null })
        launchTarget = $(if ($ttb.LaunchTarget) { [string]$ttb.LaunchTarget } else { $null })
        kind = [string](Get-Field $ttb 'Kind' 'none')
        version = $(if ($ttb.Version) { [string]$ttb.Version } else { $null })
        editable = $editable
        detail = $detail
    }
}

function Get-StartState {
    $settings = Get-StudioSettings
    $theme = Get-ThemePalette $settings.theme
    $pins = @()
    $saved = Read-JsonData $script:PinnedFile
    if ($saved) {
        foreach ($item in @($saved)) {
            $name = [string](Get-Field $item 'name' '')
            $target = [string](Get-Field $item 'target' '')
            if (-not $name -or -not $target) { continue }
            $pins += [ordered]@{
                name = $name
                target = $target
                args = [string](Get-Field $item 'args' '')
                kind = [string](Get-Field $item 'kind' 'path')
                icon = [string](Get-Field $item 'icon' '')
            }
        }
    }
    $layout = 'grid'
    $layoutData = Read-JsonData $script:StartLayoutFile
    if ($layoutData) {
        $candidate = [string](Get-Field $layoutData 'layout' 'grid')
        if ($candidate -eq 'list' -or $candidate -eq 'grid') { $layout = $candidate }
    }
    $suggestions = $true
    $recent = $true
    try {
        $cdm = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' -ErrorAction Stop
        if ($null -ne $cdm.'SubscribedContent-338388Enabled') { $suggestions = ([int]$cdm.'SubscribedContent-338388Enabled' -eq 1) }
    } catch { }
    try {
        $startKey = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start' -ErrorAction Stop
        if ($null -ne $startKey.ShowRecentList) { $recent = ([int]$startKey.ShowRecentList -eq 1) }
    } catch { }
    return [ordered]@{
        accent = Convert-TripletToHex $theme.dot
        suggestionsEnabled = $suggestions
        showRecent = $recent
        layout = $layout
        pinned = @($pins)
        startScriptAvailable = (Test-Path -LiteralPath $script:StartScript)
        recentApps = @()
    }
}
