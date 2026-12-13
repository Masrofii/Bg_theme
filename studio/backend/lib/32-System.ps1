# Settings, bundled samples and safe shell launching.

function Invoke-SettingsUpdate($Payload) {
    $settings = Get-StudioSettings
    $updated = @()
    $booleanKeys = @('autoTheme', 'autoCursor', 'autoCrosshair', 'startAccent')
    foreach ($key in $booleanKeys) {
        $value = Get-Field $Payload $key $null
        if ($null -ne $value) {
            $settings.$key = [bool]$value
            $updated += $key
        }
    }
    $theme = Get-Field $Payload 'theme' $null
    if ($null -ne $theme) {
        $name = [string]$theme
        if (-not $script:ThemeRegistry.Contains($name)) { throw "Unknown theme '$name'." }
        $settings.theme = $name
        $updated += 'theme'
    }
    $appearance = Get-Field $Payload 'appearance' $null
    if ($null -ne $appearance) {
        $name = [string]$appearance
        if ($script:StudioAppearances -notcontains $name) { throw "Unknown Studio appearance '$name'." }
        $settings.appearance = $name
        $updated += 'appearance'
    }
    $cursor = Get-Field $Payload 'cursor' $null
    if ($null -ne $cursor) {
        $settings.cursor = [string]$cursor
        $updated += 'cursor'
    }
    $shape = Get-Field $Payload 'cursorShape' $null
    if ($null -ne $shape) {
        if ([string]$shape -notin @('Classic', 'Dot', 'Ring', 'Cross', 'Blade')) { throw "Unknown cursor shape '$shape'." }
        $settings.cursorShape = [string]$shape
        $updated += 'cursorShape'
    }
    $palette = Get-Field $Payload 'customPalette' $null
    if ($palette) {
        $settings.customPalette = [ordered]@{
            red = [string](Get-Field $palette 'red' '')
            gold = [string](Get-Field $palette 'gold' '')
            panel = [string](Get-Field $palette 'panel' '')
        }
        $updated += 'customPalette'
    }
    if ($updated.Count -eq 0) { throw 'No recognized Studio setting was supplied.' }
    Save-StudioSettings $settings
    return [ordered]@{ updated = @($updated); settings = (Get-StudioSettings) }
}

function Invoke-SettingsReset {
    $defaults = [ordered]@{
        theme = 'Crimson'
        appearance = 'obsidian'
        autoTheme = $true
        autoCursor = $false
        autoCrosshair = $true
        startAccent = $true
        cursor = ''
        cursorShape = 'Classic'
        customPalette = $null
    }
    Save-StudioSettings $defaults
    $apply = $null
    try {
        $apply = Invoke-ThemeApply 'Crimson' $null
    } catch {
        Add-Warning "The default palette could not be applied to the desktop: $($_.Exception.Message)"
    }
    return [ordered]@{ settings = (Get-StudioSettings); applied = $apply }
}

function Invoke-SamplesInstall {
    $resourceRoot = $script:SampleResourceRoot
    if (-not $resourceRoot -or -not (Test-Path -LiteralPath $resourceRoot)) {
        throw "Bundled sample scenes were not found at $resourceRoot. This Studio build does not include them."
    }
    $files = @(Get-ChildItem -LiteralPath $resourceRoot -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' } | Sort-Object Name)
    if ($files.Count -eq 0) { throw 'The bundled sample folder contains no scene images.' }
    New-Item -ItemType Directory -Force -Path $script:SamplesRoot | Out-Null
    $installed = 0
    foreach ($file in $files) {
        $dest = Join-Path $script:SamplesRoot $file.Name
        if ((Test-Path -LiteralPath $dest) -and ((Get-Item -LiteralPath $dest).Length -eq $file.Length)) { continue }
        Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
        $installed++
    }
    $total = @(Get-ChildItem -LiteralPath $script:SamplesRoot -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|webp|bmp)$' }).Count
    return [ordered]@{
        installed = $installed
        total = $total
        folder = $script:SamplesRoot
    }
}

function Test-AllowedOpenPath([string]$Path) {
    if (-not $Path) { return $null }
    if ($Path -match '^\\\\') { return $null }
    try {
        $full = [System.IO.Path]::GetFullPath($Path)
    } catch { return $null }
    if (-not (Test-Path -LiteralPath $full)) { return $null }
    return $full
}

function Invoke-OpenPath([string]$Path) {
    $full = Test-AllowedOpenPath $Path
    if (-not $full) { throw "That path does not exist: $Path" }
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $full + '"')
    } else {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $full + '"')
    }
    return [ordered]@{ opened = $full; kind = $(if (Test-Path -LiteralPath $full -PathType Leaf) { 'file' } else { 'folder' }) }
}

function Invoke-OpenTarget([string]$Target) {
    if (-not $Target) { throw 'No target was supplied.' }
    if ($Target -match '[\r\n"]') { throw 'That target is not a valid shell target.' }
    $isDrivePath = $Target -match '^[a-zA-Z]:[\\/]'
    if (-not $isDrivePath -and $Target -match '^[a-zA-Z][a-zA-Z0-9+.-]*:') {
        Start-Process $Target
        return [ordered]@{ opened = $Target; kind = 'protocol' }
    }
    $full = Test-AllowedOpenPath $Target
    if (-not $full) { throw "That program was not found: $Target" }
    try {
        Start-Process -FilePath $full
    } catch {
        throw "Windows could not launch that program: $($_.Exception.Message)"
    }
    return [ordered]@{ opened = $full; kind = 'file' }
}

function Invoke-OpenUri([string]$Uri) {
    if (-not $Uri) { throw 'No address was supplied.' }
    if ($Uri -match '[\r\n"]') { throw 'That address is not valid.' }
    if ($Uri -notmatch '^(https?|ms-settings|ms-windows-store|ms-store):') {
        throw 'Only web, Windows Settings and Microsoft Store addresses can be opened from Studio.'
    }
    Start-Process $Uri
    return [ordered]@{ opened = $Uri }
}
