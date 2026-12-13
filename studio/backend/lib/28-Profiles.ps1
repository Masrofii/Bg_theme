# Real desktop profiles: snapshot, restore, export, import, delete.

$script:ProfilesAssets = Join-Path $script:ProfilesRoot 'Assets'

function Get-ProfileAccent($ProfileObject) {
    $accent = [string](Get-Field $ProfileObject 'accent' '')
    if ($accent -match '^#[0-9A-Fa-f]{6}$') { return $accent }
    $themeName = [string](Get-Field $ProfileObject 'theme' 'Crimson')
    $palette = Get-ThemePalette $themeName
    return (Convert-TripletToHex $palette.red)
}

function Get-ProfileWallpaperPath($Id) {
    if (-not $Id) { return $null }
    foreach ($ext in @('jpg', 'jpeg', 'png', 'webp')) {
        $candidate = Join-Path $script:ProfilesAssets "$Id.$ext"
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Get-ProfileSummaries {
    if (-not (Test-Path -LiteralPath $script:ProfilesRoot)) { return @() }
    $active = Get-ActiveProfileRecord
    $activeId = ''
    if ($active) { $activeId = [string](Get-Field $active 'id' '') }
    $list = @()
    foreach ($file in @(Get-ChildItem -LiteralPath $script:ProfilesRoot -File -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^_' } | Sort-Object LastWriteTime -Descending)) {
        $data = Read-JsonData $file.FullName
        if (-not $data) { continue }
        $id = [string](Get-Field $data 'id' ([System.IO.Path]::GetFileNameWithoutExtension($file.Name)))
        $name = [string](Get-Field $data 'name' 'Profile')
        $createdAt = [string](Get-Field $data 'createdAt' $file.LastWriteTime.ToString('s'))
        $bytes = [int64]$file.Length
        $asset = Get-ProfileWallpaperPath $id
        $summary = [string](Get-Field $data 'summary' '')
        $accent = Get-ProfileAccent $data
        $list += [ordered]@{
            id = $id
            name = $name
            createdAt = $createdAt
            bytes = $bytes
            active = ($id -eq $activeId)
            summary = $summary
            wallpaper = $asset
            accent = $accent
        }
    }
    return @($list)
}

function New-ProfileId([string]$Name) {
    $slug = (Get-SafeName $Name).ToLowerInvariant().Replace(' ', '-')
    $slug = $slug -replace '[^a-z0-9\-]', ''
    if (-not $slug) { $slug = 'profile' }
    if ($slug.Length -gt 28) { $slug = $slug.Substring(0, 28).Trim('-') }
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    return "$stamp-$slug"
}

function Invoke-ProfileCapture($Payload) {
    $name = [string](Get-Field $Payload 'name' '')
    if (-not $name) { throw 'Give the profile a name.' }
    if ($name.Length -gt 48) { throw 'Profile names are limited to 48 characters.' }
    $includeWallpaper = [bool](Get-Field $Payload 'wallpaper' $true)
    $includeTheme = [bool](Get-Field $Payload 'theme' $true)
    $includeStart = [bool](Get-Field $Payload 'start' $true)
    $includeCrosshair = [bool](Get-Field $Payload 'crosshair' $true)

    New-Item -ItemType Directory -Force -Path $script:ProfilesRoot | Out-Null
    $id = New-ProfileId $name
    $settings = Get-StudioSettings
    $widgetSettings = Get-WidgetSettings
    $themeName = [string]$settings.theme
    $theme = Get-ThemePalette $themeName
    $accent = Convert-TripletToHex $theme.red
    $parts = @()
    $wallpaperThumb = $null
    $wallpaperInfo = $null

    if ($includeWallpaper) {
        $last = Get-LastAppliedData
        if ($last) {
            $item = Get-WallpaperItem ([string](Get-Field $last 'id' ''))
            if ($item) {
                $thumb = [string]$item.thumb
                if (-not $thumb -and [string](Get-Field $last 'library' '') -ne '') {
                    $candidate = Join-Path (Join-Path $script:WallpapersRoot ([string]$item.id)) 'thumbnail.jpg'
                    if (Test-Path -LiteralPath $candidate) { $thumb = $candidate }
                }
                if ($thumb -and (Test-Path -LiteralPath $thumb)) {
                    New-Item -ItemType Directory -Force -Path $script:ProfilesAssets | Out-Null
                    $ext = [System.IO.Path]::GetExtension($thumb).ToLowerInvariant()
                    if ($ext -notin @('.jpg', '.jpeg', '.png', '.webp')) { $ext = '.jpg' }
                    $dest = Join-Path $script:ProfilesAssets "$id$ext"
                    Copy-Item -LiteralPath $thumb -Destination $dest -Force
                    $wallpaperThumb = $dest
                }
                $wallpaperInfo = $last
                $parts += [string]$item.title
            }
        }
    }
    if ($includeTheme) { $parts += "$themeName theme" }
    if ($includeStart) {
        $pins = Read-JsonData $script:PinnedFile
        $pinCount = 0
        if ($pins) { $pinCount = @($pins).Count }
        $parts += "$pinCount Start pins"
    }
    if ($includeCrosshair) { $parts += 'crosshair settings' }
    if ($parts.Count -eq 0) { $parts = @('Studio settings snapshot') }

    $settingsData = $null
    $widgetData = $null
    $pinData = $null
    $layoutData = $null
    $crosshairData = $null
    if ($includeTheme) {
        $settingsData = [ordered]@{
            theme = [string]$settings.theme
            autoTheme = [bool]$settings.autoTheme
            autoCursor = [bool]$settings.autoCursor
            autoCrosshair = [bool]$settings.autoCrosshair
            startAccent = [bool]$settings.startAccent
            cursor = [string]$settings.cursor
            cursorShape = [string]$settings.cursorShape
            customPalette = $(if ($settings.customPalette) {
                [ordered]@{
                    red = [string](Get-Field $settings.customPalette 'red' '')
                    gold = [string](Get-Field $settings.customPalette 'gold' '')
                    panel = [string](Get-Field $settings.customPalette 'panel' '')
                }
            } else { $null })
        }
        $widgetData = [ordered]@{
            style = [string]$widgetSettings.style
            corner = [int]$widgetSettings.corner
            opacity = [int]$widgetSettings.opacity
            hideTags = [bool]$widgetSettings.hideTags
            hideAccent = [bool]$widgetSettings.hideAccent
            fontUI = [string]$widgetSettings.fontUI
            fontDisplay = [string]$widgetSettings.fontDisplay
            clockFormat = [string]$widgetSettings.clockFormat
            dateFormat = [string]$widgetSettings.dateFormat
            systemDrive = [string]$widgetSettings.systemDrive
            dataDrive = [string]$widgetSettings.dataDrive
            enabled = @($widgetSettings.enabled)
        }
    }
    if ($includeStart) {
        $pinData = @(Read-JsonData $script:PinnedFile)
        $layoutData = Read-JsonData $script:StartLayoutFile
    }
    if ($includeCrosshair) {
        $crosshairData = Read-JsonData $script:CrosshairConfig
    }

    $profileData = [ordered]@{
        schema = 1
        id = $id
        name = $name
        createdAt = (Get-Date).ToString('s')
        theme = $themeName
        accent = $accent
        summary = ($parts -join ' | ')
        options = [ordered]@{
            wallpaper = $includeWallpaper
            theme = $includeTheme
            start = $includeStart
            crosshair = $includeCrosshair
        }
        wallpaper = [ordered]@{
            thumb = $wallpaperThumb
            record = $wallpaperInfo
        }
        data = [ordered]@{
            settings = $settingsData
            widgetSettings = $widgetData
            pinned = $pinData
            layout = $layoutData
            crosshair = $crosshairData
        }
    }
    $file = Join-Path $script:ProfilesRoot "$id.json"
    Write-JsonData $file $profileData 14
    return [ordered]@{
        id = $id
        name = $name
        bytes = (Get-Item -LiteralPath $file).Length
        wallpaper = $wallpaperThumb
        summary = $profileData.summary
    }
}

function Invoke-ProfileWallpaperRestore($Record) {
    if (-not $Record) { return $null }
    $id = [string](Get-Field $Record 'id' '')
    if (-not $id) { return $null }
    $item = Get-WallpaperItem $id
    if ($item -and [string]$item.status -in @('ready', 'partial')) {
        return Invoke-WallpaperApply -Id $id -NoTheme
    }
    $source = [string](Get-Field $Record 'source' '')
    if ($source -and (Test-Path -LiteralPath $source -PathType Leaf) -and $source -match '\.(jpg|jpeg|png|webp|bmp)$') {
        return Set-PhotoWallpaperValue $source $id ([string](Get-Field $Record 'title' 'Restored photo'))
    }
    return $null
}

function Invoke-ProfileApply([string]$Id) {
    if (-not $Id) { throw 'Choose a profile to restore.' }
    $file = Join-Path $script:ProfilesRoot "$Id.json"
    if (-not (Test-Path -LiteralPath $file)) { throw "Profile '$Id' was not found." }
    $profileData = Read-JsonData $file
    if (-not $profileData) { throw 'The profile file could not be read.' }
    $options = Get-Field $profileData 'options' $null
    $data = Get-Field $profileData 'data' $null
    $applied = @()

    $settingsData = Get-Field $data 'settings' $null
    $widgetData = Get-Field $data 'widgetSettings' $null
    $restoredSettings = $null
    if ($settingsData) {
        $current = Get-StudioSettings
        foreach ($key in @('theme', 'autoTheme', 'autoCursor', 'autoCrosshair', 'startAccent', 'cursor', 'cursorShape')) {
            $value = Get-Field $settingsData $key $null
            if ($null -ne $value) { $current.$key = $value }
        }
        $palette = Get-Field $settingsData 'customPalette' $null
        if ($palette) {
            $current.customPalette = [ordered]@{
                red = [string](Get-Field $palette 'red' '')
                gold = [string](Get-Field $palette 'gold' '')
                panel = [string](Get-Field $palette 'panel' '')
            }
        }
        Save-StudioSettings $current
        $restoredSettings = $current
        $applied += 'settings'
    }
    if ($widgetData) {
        $widgets = Get-WidgetSettings
        foreach ($key in @('style', 'corner', 'opacity', 'hideTags', 'hideAccent', 'fontUI', 'fontDisplay', 'clockFormat', 'dateFormat', 'systemDrive', 'dataDrive')) {
            $value = Get-Field $widgetData $key $null
            if ($null -ne $value) { $widgets.$key = $value }
        }
        $enabled = Get-Field $widgetData 'enabled' $null
        if ($null -ne $enabled) { $widgets.enabled = @($enabled | ForEach-Object { [string]$_ }) }
        Save-WidgetSettings $widgets
        Write-WidgetOptionsFile
        $applied += 'widgets'
    }

    if ($restoredSettings) {
        try {
            Invoke-ThemeApply ([string]$restoredSettings.theme) $null | Out-Null
            $applied += 'theme'
        } catch {
            Add-Warning "The profile theme could not be applied: $($_.Exception.Message)"
        }
    }

    $pins = Get-Field $data 'pinned' $null
    if ($null -ne $pins) {
        $layoutData = Get-Field $data 'layout' $null
        $layout = 'grid'
        if ($layoutData) {
            $candidate = [string](Get-Field $layoutData 'layout' 'grid')
            if ($candidate -eq 'list') { $layout = 'list' }
        }
        Invoke-StartPinsSave ([ordered]@{ pinned = $pins; layout = $layout }) | Out-Null
        $applied += 'start pins'
    }

    $crosshairData = Get-Field $data 'crosshair' $null
    if ($crosshairData) {
        $config = Read-CrosshairConfig
        foreach ($key in @('style', 'color', 'size', 'thickness', 'gap', 'opacity', 'outline', 'pump', 'pumpScale', 'drawBrush', 'customSize', 'drawing')) {
            $value = Get-Field $crosshairData $key $null
            if ($null -ne $value) { $config[$key] = $value }
        }
        Save-CrosshairConfig $config | Out-Null
        if (Test-CrosshairRunning) {
            try {
                Invoke-CrosshairStop | Out-Null
                Invoke-CrosshairStart | Out-Null
            } catch {
                Add-Warning "The crosshair config was restored, but the overlay did not restart: $($_.Exception.Message)"
            }
        }
        $applied += 'crosshair'
    }

    $wallpaperData = Get-Field $profileData 'wallpaper' $null
    $wallpaperRecord = $null
    if ($wallpaperData) { $wallpaperRecord = Get-Field $wallpaperData 'record' $null }
    if ($wallpaperRecord) {
        try {
            Invoke-ProfileWallpaperRestore $wallpaperRecord | Out-Null
            $applied += 'wallpaper'
        } catch {
            Add-Warning "The profile wallpaper could not be restored: $($_.Exception.Message)"
        }
    }

    $record = [ordered]@{
        id = $Id
        name = [string](Get-Field $profileData 'name' 'Profile')
        appliedAt = (Get-Date).ToString('s')
    }
    Write-JsonData (Join-Path $script:ProfilesRoot '_active.json') $record 4
    return [ordered]@{
        id = $Id
        name = $record.name
        applied = @($applied)
        settings = (Get-StudioSettings)
    }
}

function Invoke-ProfileDelete([string]$Id) {
    if (-not $Id) { throw 'Choose a profile to delete.' }
    $file = Join-Path $script:ProfilesRoot "$Id.json"
    if (-not (Test-Path -LiteralPath $file)) { throw "Profile '$Id' was not found." }
    Remove-Item -LiteralPath $file -Force
    $asset = Get-ProfileWallpaperPath $Id
    if ($asset) { Remove-Item -LiteralPath $asset -Force -ErrorAction SilentlyContinue }
    $active = Get-ActiveProfileRecord
    if ($active -and [string](Get-Field $active 'id' '') -eq $Id) {
        Remove-Item -LiteralPath (Join-Path $script:ProfilesRoot '_active.json') -Force -ErrorAction SilentlyContinue
    }
    return [ordered]@{ id = $Id; deleted = $true }
}

function Invoke-ProfileExport([string]$Id) {
    if (-not $Id) { throw 'Choose a profile to export.' }
    $file = Join-Path $script:ProfilesRoot "$Id.json"
    if (-not (Test-Path -LiteralPath $file)) { throw "Profile '$Id' was not found." }
    $contents = [System.IO.File]::ReadAllText($file, [System.Text.Encoding]::UTF8)
    $profileData = Read-JsonData $file
    $name = [string](Get-Field $profileData 'name' 'profile')
    $safe = (Get-SafeName $name).ToLowerInvariant().Replace(' ', '-')
    return [ordered]@{
        contents = $contents
        fileName = "$safe.teshii-profile.json"
    }
}

function Invoke-ProfileImport([string]$Path) {
    if (-not $Path) { throw 'Choose a profile file to import.' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "The profile file was not found: $Path" }
    $info = Get-Item -LiteralPath $Path
    if ($info.Length -gt 4MB) { throw 'That profile file is larger than 4 MB and is not a Teshii profile.' }
    $parsed = $null
    try {
        $parsed = [System.IO.File]::ReadAllText($info.FullName, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    } catch {
        throw 'That file is not valid JSON.'
    }
    $name = [string](Get-Field $parsed 'name' '')
    $data = Get-Field $parsed 'data' $null
    if (-not $name -or -not $data) { throw 'That JSON file is not a Teshii Studio profile.' }
    New-Item -ItemType Directory -Force -Path $script:ProfilesRoot | Out-Null
    $id = New-ProfileId $name
    $options = Get-Field $parsed 'options' $null
    $wallpaper = Get-Field $parsed 'wallpaper' $null
    $thumb = $null
    if ($wallpaper) {
        $sourceThumb = [string](Get-Field $wallpaper 'thumb' '')
        if ($sourceThumb -and (Test-Path -LiteralPath $sourceThumb -PathType Leaf)) {
            New-Item -ItemType Directory -Force -Path $script:ProfilesAssets | Out-Null
            $ext = [System.IO.Path]::GetExtension($sourceThumb).ToLowerInvariant()
            if ($ext -notin @('.jpg', '.jpeg', '.png', '.webp')) { $ext = '.jpg' }
            $dest = Join-Path $script:ProfilesAssets "$id$ext"
            Copy-Item -LiteralPath $sourceThumb -Destination $dest -Force
            $thumb = $dest
        }
    }
    $record = [ordered]@{
        schema = 1
        id = $id
        name = $name
        createdAt = (Get-Date).ToString('s')
        theme = [string](Get-Field $parsed 'theme' 'Crimson')
        accent = (Get-ProfileAccent $parsed)
        summary = [string](Get-Field $parsed 'summary' 'Imported profile | Studio settings snapshot')
        options = $(if ($options) {
            [ordered]@{
                wallpaper = [bool](Get-Field $options 'wallpaper' $true)
                theme = [bool](Get-Field $options 'theme' $true)
                start = [bool](Get-Field $options 'start' $true)
                crosshair = [bool](Get-Field $options 'crosshair' $true)
            }
        } else {
            [ordered]@{ wallpaper = $true; theme = $true; start = $true; crosshair = $true }
        })
        wallpaper = [ordered]@{
            thumb = $thumb
            record = $(if ($wallpaper) { Get-Field $wallpaper 'record' $null } else { $null })
        }
        data = $data
    }
    $file = Join-Path $script:ProfilesRoot "$id.json"
    Write-JsonData $file $record 14
    return [ordered]@{ id = $id; name = $name; path = $file; summary = $record.summary }
}


