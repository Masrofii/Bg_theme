# Widget layout, visibility and Rainmeter position actions.

function Get-WidgetSectionName([string]$Id) {
    $widget = Get-WidgetById $Id
    if (-not $widget) { throw "Unknown widget '$Id'." }
    return [string]$widget.folder
}

function Set-IniSectionValues([string]$Path, [string]$Section, $Values) {
    $text = ''
    if (Test-Path -LiteralPath $Path) { $text = [System.IO.File]::ReadAllText($Path) }
    if (-not $text) { $text = "[Rainmeter]`r`nSkinPath=$($script:SkinsRoot)\`r`nLogging=1`r`nHardwareAcceleration=0`r`n" }
    $pattern = '(?ms)^\[' + [regex]::Escape($Section) + '\]\s*\r?\n.*?(?=^\[|\z)'
    $match = [regex]::Match($text, $pattern)
    if ($match.Success) {
        $start = $match.Index; $length = $match.Length
        $block = $match.Value
        foreach ($key in $Values.Keys) {
            $line = "$key=$($Values[$key])"
            $keyPattern = '(?m)^' + [regex]::Escape($key) + '=.*$'
            if ($block -match $keyPattern) { $block = [regex]::Replace($block, $keyPattern, $line.Replace('$', '$$')) }
            else { $block = $block.TrimEnd() + "`r`n$line`r`n" }
        }
        $text = $text.Substring(0, $start) + $block + $text.Substring($start + $length)
    } else {
        $text = $text.TrimEnd() + "`r`n`r`n[$Section]`r`n"
        foreach ($key in $Values.Keys) { $text += "$key=$($Values[$key])`r`n" }
    }
    $iniDir = Split-Path -Parent $Path
    if ($iniDir) { New-Item -ItemType Directory -Force -Path $iniDir | Out-Null }
    Write-Utf8FileAtomic -Path $Path -Content $text
}

function Set-WidgetEnabledValue([string]$Id, [bool]$On) {
    $widget = Get-WidgetById $Id
    if (-not $widget) { throw "Unknown widget '$Id'." }
    $skin = Join-Path $script:SkinsRoot $widget.folder
    $skinExists = Test-Path -LiteralPath (Join-Path $skin $widget.ini)
    $nativeKey = if ($Id -eq 'Player') { 'nowPlaying' } elseif ($Id -eq 'Visualizer') { 'spectrum' } else { '' }
    $isNative = [bool]$nativeKey
    if (-not $isNative -and -not $skinExists) {
        throw "$($widget.name) skin is missing from $($script:SkinsRoot). Run setup or repair the Mavuika skins first."
    }
    $settings = Get-WidgetSettings
    $enabled = @($settings.enabled | Where-Object { $_ -ne $Id })
    if ($On) { $enabled += $Id }
    $settings.enabled = @($enabled | Select-Object -Unique)
    Save-WidgetSettings $settings

    $section = Get-IniSectionValues ([string]$widget.folder)
    $default = Get-WidgetDefaultPosition $widget
    $x = $default[0]; $y = $default[1]
    if ($section.ContainsKey('WindowX') -and [string]$section['WindowX'] -match '^-?\d+(\.\d+)?$') { $x = [int][Math]::Round([double]$section['WindowX']) }
    if ($section.ContainsKey('WindowY') -and [string]$section['WindowY'] -match '^-?\d+(\.\d+)?$') { $y = [int][Math]::Round([double]$section['WindowY']) }

    if ($isNative) {
        $nativeError = ''
        $nativeOk = $false
        try {
            Invoke-ShellHostAction 'widgets.set' ([ordered]@{ $nativeKey = $On }) 18000 | Out-Null
            $nativeOk = $true
        } catch {
            $nativeError = $_.Exception.Message
        }
        # Only one renderer may own this widget. The legacy Rainmeter Player uses
        # WebNowPlaying, which is not reliable; keep it deactivated when the native
        # module is enabled and deactivate it on disable as well.
        if ($skinExists) {
            try {
                Set-IniSectionValues $script:RainmeterIni ([string]$widget.folder) ([ordered]@{
                    Active = 0
                    WindowX = $x
                    WindowY = $y
                })
                $script:RainmeterIniCache = $null
                if (Test-RainmeterRunning) {
                    Invoke-RainmeterCommand @('!DeactivateConfig', [string]$widget.folder) | Out-Null
                }
            } catch { }
        }
        if ($nativeOk) {
            $shell = Get-ShellState
            $module = Get-Field (Get-Field $shell 'modules' $null) $nativeKey $null
            $visible = [bool](Get-Field $module 'visible' $On)
            return [ordered]@{
                id = $Id
                enabled = $On
                native = $true
                active = $visible
                x = $x
                y = $y
                warning = $(if ($nativeError) { $nativeError } else { $null })
                shell = $shell
            }
        }
        if (-not $skinExists) {
            throw "The native $($widget.name) widget could not start: $nativeError"
        }
        Add-Warning "The native $($widget.name) widget could not start ($nativeError). The legacy Rainmeter skin was enabled as a fallback."
    }

    $values = [ordered]@{
        Active = $(if ($On) { 1 } else { 0 })
        WindowX = $x
        WindowY = $y
        ClickThrough = 0
        Draggable = 1
        SnapEdges = 0
        KeepOnScreen = 1
        AlwaysOnTop = 0
    }
    Set-IniSectionValues $script:RainmeterIni ([string]$widget.folder) $values
    $script:RainmeterIniCache = $null

    if (Test-RainmeterRunning) {
        if ($On) {
            Invoke-RainmeterCommand @('!ActivateConfig', [string]$widget.folder, [string]$widget.ini) | Out-Null
            Start-Sleep -Milliseconds 180
            Invoke-RainmeterCommand @('!Move', ([string]$x), ([string]$y), [string]$widget.folder) | Out-Null
        } else {
            Invoke-RainmeterCommand @('!DeactivateConfig', [string]$widget.folder) | Out-Null
        }
    }
    return [ordered]@{ id = $Id; enabled = $On; native = $isNative; active = $On; x = $x; y = $y }
}

function Invoke-WidgetSettingsApply($Payload) {
    $settings = Get-WidgetSettings
    $style = [string](Get-Field $Payload 'style' $settings.style)
    $settings.style = $style
    $settings.corner = [int](Get-Field $Payload 'corner' $settings.corner)
    $settings.opacity = [int](Get-Field $Payload 'opacity' $settings.opacity)
    $settings.hideTags = [bool](Get-Field $Payload 'hideTags' $settings.hideTags)
    $settings.hideAccent = [bool](Get-Field $Payload 'hideAccent' $settings.hideAccent)
    $settings.fontUI = [string](Get-Field $Payload 'fontUI' $settings.fontUI)
    $settings.fontDisplay = [string](Get-Field $Payload 'fontDisplay' $settings.fontDisplay)
    $settings.clockFormat = [string](Get-Field $Payload 'clockFormat' $settings.clockFormat)
    $settings.dateFormat = [string](Get-Field $Payload 'dateFormat' $settings.dateFormat)
    $settings.corner = [Math]::Min(32, [Math]::Max(0, $settings.corner))
    $settings.opacity = [Math]::Min(100, [Math]::Max(18, $settings.opacity))
    Save-WidgetSettings $settings
    Write-WidgetOptionsFile

    $studio = Get-StudioSettings
    Invoke-ThemeApply ([string]$studio.theme) $null | Out-Null

    $enabledCount = @($settings.enabled).Count
    return [ordered]@{
        style = $settings.style
        corner = $settings.corner
        opacity = $settings.opacity
        enabled = $enabledCount
        rainmeter = (Test-RainmeterRunning)
        options = $script:OptionsFile
    }
}

function Invoke-WidgetPositionSave([string]$Id, $X, $Y) {
    $widget = Get-WidgetById $Id
    if (-not $widget) { throw "Unknown widget '$Id'." }
    $widgetX = [int][Math]::Round([double]$X)
    $widgetY = [int][Math]::Round([double]$Y)
    $area = Get-WorkArea
    $widgetX = [Math]::Max(0, [Math]::Min([int]($area.Width - 60), $widgetX))
    $widgetY = [Math]::Max(0, [Math]::Min([int]($area.Height - 40), $widgetY))

    $nativeKey = if ($Id -eq 'Player') { 'nowPlaying' } elseif ($Id -eq 'Visualizer') { 'spectrum' } else { '' }
    if ($nativeKey) {
        $patch = [ordered]@{}
        $patch[$nativeKey] = [ordered]@{ x = $widgetX; y = $widgetY }
        $result = Invoke-ShellHostAction 'config.patch' ([ordered]@{ patch = $patch }) 15000
        return [ordered]@{
            id = $Id
            x = $widgetX
            y = $widgetY
            moved = $true
            native = $true
            rainmeter = (Test-RainmeterRunning)
            state = $result
        }
    }

    Set-IniSectionValues $script:RainmeterIni ([string]$widget.folder) ([ordered]@{ WindowX = $widgetX; WindowY = $widgetY })
    $script:RainmeterIniCache = $null
    $moved = $false
    if (Test-RainmeterRunning) {
        $moved = Invoke-RainmeterCommand @('!Move', ([string]$widgetX), ([string]$widgetY), [string]$widget.folder)
    }
    return [ordered]@{
        id = $Id
        x = $widgetX
        y = $widgetY
        moved = $moved
        rainmeter = (Test-RainmeterRunning)
    }
}

function Invoke-RainmeterRefresh {
    $rainmeter = Get-RainmeterInstall
    if (-not $rainmeter.Found) { throw 'Rainmeter is not installed, so there are no widget skins to refresh.' }
    if (-not (Test-RainmeterRunning)) { throw 'Rainmeter is not running. Start it from the widget page, then refresh.' }
    $ok = Invoke-RainmeterCommand @('!RefreshApp')
    if (-not $ok) { throw 'Rainmeter did not acknowledge the refresh command.' }
    return [ordered]@{ refreshed = $true; running = $true }
}
