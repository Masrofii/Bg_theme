# Wallpaper apply/import and theme apply/extract.

function Write-WidgetOptionsFile {
    $s = Get-WidgetSettings
    $notes = [string]$s.notes
    $notes = $notes -replace "`r`n", '#CRLF#' -replace "`n", '#CRLF#' -replace "`r", '#CRLF#'
    $notes = $notes -replace '#(?!CRLF#)', ''
    if (-not $notes) { $notes = 'Teshii desktop' }

    $notesFile = Join-Path $script:Root 'notes.txt'
    $notesUrl = ($notesFile -replace '\\', '/')
    $notesUrlEnc = ($notesUrl -replace ' ', '%20')
    try {
        New-Item -ItemType Directory -Force -Path $script:Root | Out-Null
        Write-Utf8FileAtomic -Path $notesFile -Content ([string]$s.notes)
    } catch {
        Add-Warning "The notes text file could not be saved: $($_.Exception.Message)"
    }

    $fontBold = switch ([string]$s.fontUI) {
        'Segoe UI' { 'Segoe UI Semibold' }
        'Bahnschrift' { 'Bahnschrift SemiBold' }
        default { [string]$s.fontUI }
    }

    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $studio = Join-Path $script:Root 'Teshii Studio.ps1'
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
        New-Item -ItemType Directory -Force -Path (Split-Path $script:OptionsFile -Parent) | Out-Null
        Write-Utf8FileAtomic -Path $script:OptionsFile -Content $content
    } catch {
        Add-Warning "Widget options could not be written: $($_.Exception.Message)"
    }
}

function Get-WidgetTimeFormat([string]$Mode) {
    if ($Mode -eq '12h') { return '%#I:%M' }
    return '%H:%M'
}

function Get-WidgetDateFormat([string]$Mode) {
    switch ($Mode) {
        'short' { return '%m/%d' }
        'iso' { return '%Y-%m-%d' }
        'weekday' { return '%A' }
        default { return '%A, %B %#d' }
    }
}

function Invoke-RainmeterCommand {
    param([string[]]$CommandArgs)
    $rainmeter = Get-RainmeterInstall
    if (-not $rainmeter.Found -or -not $rainmeter.Exe) { return $false }
    try {
        & $rainmeter.Exe @CommandArgs 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
}

function Test-RainmeterRunning {
    return [bool](Test-ProcessName 'Rainmeter')
}

function Write-ThemePaletteFile([string]$Name, $Theme, [int]$PanelAlpha) {
    $gold = @(([string]$Theme.gold -split ',') | ForEach-Object { $_.Trim() })
    $goldSoft = "$($gold[0]),$($gold[1]),$($gold[2]),45"
    $panel = @(([string]$Theme.panel -split ',') | ForEach-Object { $_.Trim() })
    $alpha = [Math]::Min(255, [Math]::Max(18, [int]$PanelAlpha))
    $panelRgba = "$($panel[0]),$($panel[1]),$($panel[2]),$alpha"
    $inc = @"
; theme=$Name
; written by Teshii Studio

[Variables]
PanelBg=$panelRgba
PanelLine=$($Theme.line)
Red=$($Theme.red)
Gold=$($Theme.gold)
GoldSoft=$goldSoft
Text=$($Theme.text)
Dim=$($Theme.dim)
Muted=$($Theme.muted)
Track=$($Theme.track)
"@
    New-Item -ItemType Directory -Force -Path (Split-Path $script:PaletteFile -Parent) | Out-Null
    Write-Utf8FileAtomic -Path $script:PaletteFile -Content $inc
}

function Set-CrosshairColorValue([string]$Hex) {
    if (-not (Test-HexColor $Hex)) { return $false }
    if (-not (Test-Path -LiteralPath $script:CrosshairConfig)) { return $false }
    $data = Read-JsonData $script:CrosshairConfig
    if (-not $data) { return $false }
    $payload = [ordered]@{
        style = [string](Get-Field $data 'style' 'Cross')
        color = $Hex
        size = [int](Get-Field $data 'size' 18)
        thickness = [int](Get-Field $data 'thickness' 2)
        gap = [int](Get-Field $data 'gap' 6)
        opacity = [int](Get-Field $data 'opacity' 90)
        outline = [bool](Get-Field $data 'outline' $true)
        pump = [bool](Get-Field $data 'pump' $true)
        pumpScale = [double](Get-Field $data 'pumpScale' 1.34)
        drawBrush = [int](Get-Field $data 'drawBrush' 4)
        customSize = [int](Get-Field $data 'customSize' 120)
        drawing = Get-Field $data 'drawing' @()
    }
    try {
        Write-JsonData $script:CrosshairConfig $payload 10
        return $true
    } catch { return $false }
}

function Invoke-StartAccentApply([string]$Name) {
    $theme = Get-ThemePalette $Name
    $parts = @(([string]$theme.red -split ',') | ForEach-Object { $_.Trim() })
    if ($parts.Count -lt 3) { throw 'The theme does not define a usable accent color.' }
    $r = [int]$parts[0]; $g = [int]$parts[1]; $b = [int]$parts[2]
    $alpha = [uint32]4278190080
    $abgr = [uint32]($alpha -bor ([uint32]$b -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$r)
    $argb = [uint32]($alpha -bor ([uint32]$r -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$b)

    $accent = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
    if (-not (Test-Path $accent)) { New-Item -Path $accent -Force | Out-Null }
    Set-ItemProperty $accent -Name AccentColorMenu -Value (Convert-Dword $abgr) -Type DWord
    Set-ItemProperty $accent -Name StartColorMenu -Value (Convert-Dword $abgr) -Type DWord
    Set-ItemProperty $accent -Name AccentColor -Value (Convert-Dword $abgr) -Type DWord

    $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
    Set-ItemProperty $dwm -Name ColorizationColor -Value (Convert-Dword $argb) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationAfterglow -Value (Convert-Dword $argb) -Type DWord
    Set-ItemProperty $dwm -Name AccentColor -Value (Convert-Dword $abgr) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationOpaqueBlend -Value 0 -Type DWord

    $personalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Set-ItemProperty $personalize -Name ColorPrevalence -Value 1 -Type DWord
    Set-ItemProperty $personalize -Name AppsUseLightTheme -Value 0 -Type DWord
    Set-ItemProperty $personalize -Name SystemUsesLightTheme -Value 0 -Type DWord
    Set-ItemProperty $personalize -Name EnableTransparency -Value 1 -Type DWord
    Send-ImmersiveColorSet
    return (Convert-TripletToHex $theme.red)
}

function Convert-Dword([uint32]$Value) {
    if ($Value -gt [int32]::MaxValue) { return [int32]($Value - [int64]4294967296) }
    return [int32]$Value
}

function Test-CursorPackInstalled([string]$Name, [string]$Shape) {
    if (-not $Name) { return $false }
    $dir = Join-Path $script:CursorsRoot $Name
    if ($Shape -and $Shape -ne 'Classic') { $dir = Join-Path $script:CursorsRoot "$Name $Shape" }
    return (Test-Path -LiteralPath (Join-Path $dir 'Arrow.cur'))
}

function Convert-ThemeTripletToShellColor {
    param([string]$Triplet, [int]$Shade = 0, [int]$Alpha = 255)
    if (-not $Triplet) { return $null }
    $parts = @($Triplet -split ',')
    if ($parts.Count -lt 3) { return $null }
    try {
        $r = [Math]::Min(255, [Math]::Max(0, [int]$parts[0] + $Shade))
        $g = [Math]::Min(255, [Math]::Max(0, [int]$parts[1] + $Shade))
        $b = [Math]::Min(255, [Math]::Max(0, [int]$parts[2] + $Shade))
        if ($parts.Count -ge 4) {
            $a = [Math]::Min(255, [Math]::Max(0, [int]$parts[3]))
        } else {
            $a = $Alpha
        }
        return ('#{0:X2}{1:X2}{2:X2}{3:X2}' -f $a, $r, $g, $b)
    } catch {
        return $null
    }
}

function Test-ThemeTripletLight([string]$Triplet) {
    $parts = @($Triplet -split ',')
    if ($parts.Count -lt 3) { return $false }
    try {
        $luma = 0.2126 * [int]$parts[0] + 0.7152 * [int]$parts[1] + 0.0722 * [int]$parts[2]
        return ($luma -gt 150)
    } catch {
        return $false
    }
}

function Get-ShellPaletteForStudioTheme {
    param([string]$Name, $Theme)
    $panel = [string](Get-Field $Theme 'panel' '18,9,27,188')
    $light = Test-ThemeTripletLight $panel
    $shade = $(if ($light) { -14 } else { 18 })
    $shellTheme = switch ($Name) {
        'Crimson' { 'crimson' }
        'Frost' { 'frost' }
        'Mono' { 'amoled' }
        'Paper' { 'macos-light' }
        'Wallpaper' { 'liquid-glass' }
        'Custom' { $(if ($light) { 'macos-light' } else { 'obsidian' }) }
        default { $(if ($light) { 'macos-light' } else { 'liquid-glass' }) }
    }
    return [ordered]@{
        theme = $shellTheme
        palette = [ordered]@{
            surface = Convert-ThemeTripletToShellColor $panel
            surfaceStrong = Convert-ThemeTripletToShellColor $panel $shade
            text = Convert-ThemeTripletToShellColor ([string](Get-Field $Theme 'text' '245,245,245,246'))
            muted = Convert-ThemeTripletToShellColor ([string](Get-Field $Theme 'muted' '150,150,150,115'))
            accent = Convert-ThemeTripletToShellColor ([string](Get-Field $Theme 'red' '56,189,248,255'))
            accent2 = Convert-ThemeTripletToShellColor ([string](Get-Field $Theme 'gold' '216,240,255,255'))
            border = Convert-ThemeTripletToShellColor ([string](Get-Field $Theme 'line' '56,189,248,130'))
            shadow = '#8C000000'
            isLight = $light
        }
    }
}

function Invoke-ThemeApply {
    param([string]$Name, $Custom = $null)
    if (-not $Name) { $Name = 'Crimson' }
    if (-not $script:ThemeRegistry.Contains($Name)) {
        throw "Unknown theme '$Name'. Choose one of the Studio themes."
    }
    $settings = Get-StudioSettings

    if ($Name -eq 'Custom') {
        if ($Custom) {
            $red = [string](Get-Field $Custom 'red' '')
            $gold = [string](Get-Field $Custom 'gold' '')
            $panel = [string](Get-Field $Custom 'panel' '')
            if ($red -notmatch '^\d+,\d+,\d+(,\d+)?$' -or $gold -notmatch '^\d+,\d+,\d+(,\d+)?$' -or $panel -notmatch '^\d+,\d+,\d+(,\d+)?$') {
                throw 'The custom palette must be supplied as red, green, blue triplets.'
            }
            $settings.customPalette = [ordered]@{
                red = $red
                gold = $gold
                panel = $panel
            }
        } elseif (-not $settings.customPalette) {
            throw 'No custom palette has been saved yet. Pick colors or extract one from the wallpaper first.'
        }
    }

    # Custom palette supplied with this call must be used immediately; reading
    # it back from disk here would apply the previous colors until a second press.
    $theme = if ($Name -eq 'Custom') {
        Get-ThemePalette $Name $settings.customPalette
    } else {
        Get-ThemePalette $Name
    }
    $opacity = [int](Get-Field (Get-WidgetSettings) 'opacity' 74)
    $panelAlpha = [int][Math]::Round($opacity * 2.55)
    Write-ThemePaletteFile $Name $theme $panelAlpha

    $settings.theme = $Name
    Save-StudioSettings $settings

    $applied = [ordered]@{
        theme = $Name
        accent = (Convert-TripletToHex $theme.red)
        palette = $script:PaletteFile
        rainmeter = (Test-RainmeterRunning)
        cursor = $null
        startAccent = $null
        crosshair = $false
    }

    if (Test-RainmeterRunning) {
        Invoke-RainmeterCommand @('!RefreshApp') | Out-Null
    }

    if ($settings.autoCursor) {
        $cursorName = [string]$theme.cursor
        $shape = [string]$settings.cursorShape
        if (-not $shape) { $shape = 'Classic' }
        if (Test-CursorPackInstalled $cursorName $shape) {
            try {
                if (Test-CursorPackInstalled $cursorName 'Classic') { $shape = 'Classic' }
                Invoke-CursorApply -Name $cursorName -Shape $shape | Out-Null
                $applied.cursor = "$cursorName $shape"
            } catch {
                Add-Warning "The theme cursor could not be applied: $($_.Exception.Message)"
            }
        } else {
            Add-Warning "No installed cursor pack matches the theme cursor '$cursorName'; the Windows cursor was left unchanged."
        }
    }

    if ($settings.startAccent) {
        try {
            $applied.startAccent = Invoke-StartAccentApply $Name
        } catch {
            Add-Warning "The Start accent could not be written: $($_.Exception.Message)"
        }
    }

    if ($settings.autoCrosshair) {
        $dot = [string]$theme.dot
        if ($dot -notmatch '^#[0-9A-Fa-f]{6}$') { $dot = Convert-TripletToHex $theme.red }
        $applied.crosshair = Set-CrosshairColorValue $dot
    }

    # The dock, hosted Start, menu bar, Now Playing and spectrum read their
    # palette from ShellHost. Push the same Studio palette there so applying a
    # theme changes the shell overlays too, instead of only Rainmeter.
    try {
        if (Test-ShellHostRunning) {
            $shellPalette = Get-ShellPaletteForStudioTheme $Name $theme
            [void](Invoke-ShellHostAction 'config.patch' ([ordered]@{
                patch = [ordered]@{
                    theme = $shellPalette.theme
                    palette = $shellPalette.palette
                }
            }) 20000)
            $applied.shell = [ordered]@{
                theme = $shellPalette.theme
                palette = $shellPalette.palette
                live = $true
            }
        } else {
            $applied.shell = [ordered]@{
                theme = $null
                palette = $null
                live = $false
                reason = 'Teshii ShellHost is not running'
            }
        }
    } catch {
        Add-Warning "The shell palette could not be updated: $($_.Exception.Message)"
        $applied.shell = [ordered]@{
            theme = $null
            palette = $null
            live = $false
            error = $_.Exception.Message
        }
    }

    return $applied
}

function Get-WallpaperPaletteHex($Palette) {
    if (-not $Palette) { return $null }
    if ([string]$Palette.Hex -match '^#[0-9A-Fa-f]{6}$') { return [string]$Palette.Hex }
    $accent = @($Palette.Accent)
    if ($accent.Count -ge 3) { return ('#{0:X2}{1:X2}{2:X2}' -f [int]$accent[0], [int]$accent[1], [int]$accent[2]) }
    return $null
}

function Set-PhotoWallpaperValue([string]$Path, [string]$Id, [string]$Title) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw 'That photo could not be found.'
    }
    if ($Path -notmatch '^https?://') { $Path = Get-TeshiiFullPath $Path }
    New-Item -ItemType Directory -Force -Path $script:PhotosRoot | Out-Null
    $dest = Join-Path $script:PhotosRoot ([System.IO.Path]::GetFileName($Path))
    if ([System.IO.Path]::GetFullPath($Path) -ne [System.IO.Path]::GetFullPath($dest)) {
        Copy-Item -LiteralPath $Path -Destination $dest -Force
    }
    if (Test-ProcessName 'Lively') {
        $lively = Get-LivelyInstall
        if ($lively.Found -and $lively.Exe) {
            [void](Invoke-LivelyCli -Exe $lively.Exe -Arguments @('closewp', '--monitor', '-1') -TimeoutSeconds 30)
            Start-Sleep -Milliseconds 700
        }
    }
    $key = 'HKCU:\Control Panel\Desktop'
    Set-ItemProperty $key -Name Wallpaper -Value $dest
    Set-ItemProperty $key -Name WallpaperStyle -Value '10'
    Set-ItemProperty $key -Name TileWallpaper -Value '0'
    Set-DesktopWallpaper $dest
    $applied = [ordered]@{
        id = $Id
        title = $Title
        kind = 'photo'
        source = $dest
        library = ''
        appliedAt = (Get-Date).ToString('s')
    }
    Write-JsonData $script:LastAppliedFile $applied 5
    return $applied
}

function Invoke-WallpaperApply {
    param([string]$Id, [switch]$NoTheme)
    if (-not $Id) { throw 'A wallpaper id is required.' }
    $item = Get-WallpaperItem $Id
    if (-not $item) { throw "Wallpaper '$Id' was not found in the local library or the catalog preview." }
    if ([string]$item.status -eq 'not_downloaded') {
        throw 'This catalog entry has no local loop yet. Build it from Downloads first.'
    }
    if ([string]$item.status -eq 'downloading') {
        throw 'This wallpaper is still being built. Apply it when the loop is ready.'
    }
    if ([string]$item.status -eq 'failed') {
        throw 'The last build for this wallpaper did not finish. Rebuild it from Downloads first.'
    }

    $settings = Get-StudioSettings
    $result = [ordered]@{
        id = [string]$item.id
        title = [string]$item.title
        kind = [string]$item.kind
        path = $null
        verified = $false
        palette = $null
        theme = $null
    }

    if ([string]$item.kind -eq 'video') {
        if (-not (Test-Path -LiteralPath $script:Builder)) { throw 'Build-VideoWallpaper.ps1 is missing from Documents\Teshii.' }
        $folder = Join-Path $script:WallpapersRoot ([string]$item.id)
        $loop = Join-Path $folder 'loop.mp4'
        if (-not (Test-Path -LiteralPath $loop -PathType Leaf)) { throw 'The video loop for this wallpaper is missing.' }
        $lively = Get-LivelyInstall
        if (-not $lively.Found) { throw 'Lively Wallpaper is required to apply video wallpapers. Install it from Setup.' }
        $libraryFolder = Join-Path ([string]$lively.LibraryPath) ("teshii-" + [string]$item.id)
        $libraryInfo = Join-Path $libraryFolder 'LivelyInfo.json'
        if (-not (Test-Path -LiteralPath $libraryInfo -PathType Leaf)) {
            throw 'This video is not registered in the Lively library yet. Rebuild it from Downloads to install the Lively project.'
        }
        $apply = Invoke-LivelySetWallpaper -LibraryPath $libraryFolder -LayoutPath ([string]$lively.LayoutPath) -TimeoutSeconds 75
        if (-not $apply.Success) {
            $message = [string]$apply.Error
            if ($apply.RolledBack) { $message = "$message The previous wallpaper was restored." }
            throw $message
        }
        $catalog = Get-CatalogEntry ([string]$item.id)
        $last = [ordered]@{
            id = [string]$item.id
            title = [string]$item.title
            kind = $(if ($catalog) { 'youtube' } else { 'video' })
            source = $(if ($catalog) { "https://youtu.be/$($item.id)" } else { $loop })
            library = $libraryFolder
            duration = [double]$item.duration
            appliedAt = (Get-Date).ToString('s')
            verified = $true
            layout = $(if ($apply.State -and $apply.State.LayoutPath) { [string]$apply.State.LayoutPath } else { '' })
        }
        Write-JsonData $script:LastAppliedFile $last 6
        $result.path = $loop
        $result.verified = $true
    } else {
        $source = [string]$item.source
        $applied = Set-PhotoWallpaperValue $source ([string]$item.id) ([string]$item.title)
        $result.path = [string]$applied.source
        $result.verified = $true
    }

    if ($settings.autoTheme -and -not $NoTheme) {
        $thumb = [string]$item.thumb
        if (-not $thumb -and [string]$item.kind -eq 'video') {
            $candidate = Join-Path (Join-Path $script:WallpapersRoot ([string]$item.id)) 'thumbnail.jpg'
            if (Test-Path -LiteralPath $candidate) { $thumb = $candidate }
        }
        if ($thumb -and (Test-Path -LiteralPath $thumb)) {
            try {
                $palette = Get-WallpaperPalette $thumb
                $themeResult = Invoke-ThemeApply 'Wallpaper' $null
                $result.palette = Get-WallpaperPaletteHex $palette
                $result.theme = 'Wallpaper'
            } catch {
                Add-Warning "The wallpaper changed, but its palette could not be applied: $($_.Exception.Message)"
            }
        }
    }
    return $result
}

function Invoke-WallpaperImportPhoto([string]$Path) {
    if (-not $Path) { throw 'Choose a photo first.' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "The photo was not found: $Path" }
    if ($Path -notmatch '\.(jpg|jpeg|png|webp|bmp)$') { throw 'Use a JPG, PNG, WebP or BMP image.' }
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $slug = (Get-SafeName $name).ToLowerInvariant().Replace(' ', '-')
    $id = "photo-$slug"
    $applied = Set-PhotoWallpaperValue $Path $id $name
    $settings = Get-StudioSettings
    $theme = $null
    if ($settings.autoTheme) {
        try {
            Invoke-ThemeApply 'Wallpaper' $null | Out-Null
            $theme = 'Wallpaper'
        } catch {
            Add-Warning "The photo changed, but its palette could not be applied: $($_.Exception.Message)"
        }
    }
    return [ordered]@{
        id = $id
        title = $name
        source = [string]$applied.source
        theme = $theme
    }
}

function Invoke-ThemeExtract {
    $palette = Get-WallpaperPalette
    if (-not $palette) { throw 'The active wallpaper could not be read for palette extraction.' }
    $accent = @($palette.Accent)
    $gold = @($palette.Gold)
    $panel = @($palette.Panel)
    if ($accent.Count -lt 3) { throw 'The wallpaper palette did not contain a usable accent.' }
    return [ordered]@{
        accent = "$($accent[0]),$($accent[1]),$($accent[2])"
        gold = "$($gold[0]),$($gold[1]),$($gold[2])"
        panel = "$($panel[0]),$($panel[1]),$($panel[2])"
        hex = (Get-WallpaperPaletteHex $palette)
        source = [string]$palette.Source
    }
}
