# Cursor packs, drawn cursors and the crosshair overlay.

function Get-CursorDirectory([string]$Name, [string]$Shape) {
    if ($Shape -and $Shape -ne 'Classic') { return (Join-Path $script:CursorsRoot "$Name $Shape") }
    return (Join-Path $script:CursorsRoot $Name)
}

function Invoke-WallpaperCursorsBuild {
    if (-not (Test-Path -LiteralPath $script:CursorBuilder)) {
        throw 'Build-Cursors.ps1 is missing from Documents\Teshii.'
    }
    $palette = Get-WallpaperPalette
    $accent = @($palette.Accent)
    $gold = @($palette.Gold)
    $panel = @($palette.Panel)
    if ($accent.Count -lt 3 -or $gold.Count -lt 3 -or $panel.Count -lt 3) {
        throw 'The wallpaper palette could not be sampled for the cursor tint.'
    }
    $innerRgb = "$($gold[0]),$($gold[1]),$($gold[2])"
    $outerRgb = "$($accent[0]),$($accent[1]),$($accent[2])"
    $bgRgb = "$($panel[0]),$($panel[1]),$($panel[2])"
    $sig = "$innerRgb|$outerRgb|$bgRgb"
    $dir = Join-Path $script:CursorsRoot 'Wallpaper'
    $sigFile = Join-Path $dir 'palette.txt'
    $need = $true
    if (Test-Path -LiteralPath $sigFile) {
        try {
            $old = (Get-Content -LiteralPath $sigFile -Raw).Trim()
            if ($old -eq $sig -and (Test-Path -LiteralPath (Join-Path $dir 'Arrow.cur')) -and (Test-Path -LiteralPath (Join-Path $script:CursorsRoot 'Wallpaper Dot\Arrow.cur'))) {
                $need = $false
            }
        } catch { }
    }
    if (-not $need) { return $false }

    & $script:CursorBuilder -Name 'Wallpaper' -InnerRgb $innerRgb -OuterRgb $outerRgb -BgRgb $bgRgb -Shapes 'Classic,Dot,Ring,Cross,Blade' -Quiet 2>&1 | Out-Null
    if ($null -ne $LASTEXITCODE -and [int]$LASTEXITCODE -ne 0) { throw 'The wallpaper cursor tint builder failed.' }
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'Arrow.cur'))) { throw 'The wallpaper cursor tint builder did not produce Arrow.cur.' }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Write-Utf8FileAtomic -Path $sigFile -Content $sig -NoBackup
    return $true
}

function Invoke-CursorApply([string]$Name, [string]$Shape) {
    if (-not $Name) { throw 'Choose a cursor pack.' }
    if (-not $Shape) { $Shape = 'Classic' }
    if ($Name -eq 'Wallpaper') { Invoke-WallpaperCursorsBuild | Out-Null }

    $dir = Get-CursorDirectory $Name $Shape
    $arrow = Join-Path $dir 'Arrow.cur'
    $hand = Join-Path $dir 'Hand.cur'
    if (-not (Test-Path -LiteralPath $arrow) -and $Shape -ne 'Classic') {
        $Shape = 'Classic'
        $dir = Get-CursorDirectory $Name $Shape
        $arrow = Join-Path $dir 'Arrow.cur'
        $hand = Join-Path $dir 'Hand.cur'
    }
    if (-not (Test-Path -LiteralPath $arrow)) {
        throw "The cursor pack '$Name $Shape' is not installed in Documents\Teshii\Cursors."
    }

    $key = 'HKCU:\Control Panel\Cursors'
    Set-ItemProperty $key -Name Arrow -Value $arrow
    if (Test-Path -LiteralPath $hand) { Set-ItemProperty $key -Name Hand -Value $hand }
    $scheme = "Teshii $Name"
    if ($Shape -ne 'Classic') { $scheme = "Teshii $Name $Shape" }
    Set-ItemProperty $key -Name '(default)' -Value $scheme
    Set-ItemProperty $key -Name 'Scheme Source' -Value 1 -Type DWord
    $values = Get-ItemProperty $key
    $order = 'Arrow', 'Help', 'AppStarting', 'Wait', 'Crosshair', 'IBeam', 'NWPen', 'No', 'SizeNS', 'SizeWE', 'SizeNWSE', 'SizeNESW', 'SizeAll', 'UpArrow', 'Hand'
    $list = ($order | ForEach-Object { $values.$_ }) -join ','
    New-Item -Path "$key\Schemes" -Force | Out-Null
    Set-ItemProperty "$key\Schemes" -Name $scheme -Value $list
    Set-WindowsCursors

    $settings = Get-StudioSettings
    $settings.cursor = $Name
    $settings.cursorShape = $Shape
    Save-StudioSettings $settings
    return [ordered]@{ name = $Name; shape = $Shape; scheme = $scheme; path = $dir }
}

function Invoke-CursorRestore {
    $backup = Join-Path $script:MavuikaRoot 'backup\cursors\cursors-backup.reg'
    if (-not (Test-Path -LiteralPath $backup)) {
        throw 'The Windows cursor backup was not found at Documents\Mavuika\backup\cursors\cursors-backup.reg.'
    }
    & reg.exe import $backup 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Windows did not accept the cursor backup registry file.' }
    Set-WindowsCursors
    $settings = Get-StudioSettings
    $settings.cursor = ''
    Save-StudioSettings $settings
    return [ordered]@{ restored = $true; backup = $backup }
}

function Convert-CursorCellsToStrokes($Cells) {
    $rows = @($Cells)
    if ($rows.Count -ne 16) { throw 'The cursor grid must contain 16 rows.' }
    $strokes = @()
    for ($y = 0; $y -lt 16; $y++) {
        $row = @($rows[$y])
        if ($row.Count -ne 16) { throw 'Every cursor row must contain 16 cells.' }
        $x = 0
        while ($x -lt 16) {
            while ($x -lt 16 -and [int]$row[$x] -eq 0) { $x++ }
            if ($x -ge 16) { break }
            $start = $x
            while ($x -lt 16 -and [int]$row[$x] -ne 0) { $x++ }
            $end = $x - 1
            $x1 = [Math]::Round(($start + 0.5) / 16.0, 4)
            $x2 = [Math]::Round(($end + 0.5) / 16.0, 4)
            $y1 = [Math]::Round(($y + 0.5) / 16.0, 4)
            $strokes += [pscustomobject]@{
                points = @(, @($x1, $y1)) + @(, @($x2, $y1))
                width = 0.0625
            }
        }
    }
    return @($strokes)
}

function Invoke-CursorSaveDrawn($Payload) {
    $cells = Get-Field $Payload 'cells' $null
    if ($null -eq $cells) { throw 'The cursor grid is missing.' }
    $strokes = Convert-CursorCellsToStrokes $cells
    if ($strokes.Count -eq 0) { throw 'Draw at least one pixel before saving the cursor.' }
    $hotspot = Get-Field $Payload 'hotspot' @(0, 0)
    $hotspotValues = @($hotspot)
    $hotX = 0.0; $hotY = 0.0
    if ($hotspotValues.Count -ge 2) {
        $hotX = [Math]::Min(1.0, [Math]::Max(0.0, ([double]$hotspotValues[0] + 0.5) / 16.0))
        $hotY = [Math]::Min(1.0, [Math]::Max(0.0, ([double]$hotspotValues[1] + 0.5) / 16.0))
    }
    $color = [string](Get-Field $Payload 'color' '#22D3EE')
    if (-not (Test-HexColor $color)) { throw 'Pick a valid six-digit hex color for the pointer.' }
    $outline = [bool](Get-Field $Payload 'outline' $true)
    $apply = [bool](Get-Field $Payload 'apply' $true)

    $drawing = [ordered]@{
        strokes = @($strokes | ForEach-Object {
            [ordered]@{
                points = @($_.points)
                width = $_.width
            }
        })
        hotspot = @([Math]::Round($hotX, 4), [Math]::Round($hotY, 4))
        brushBase = 64
    }
    Write-JsonData (Join-Path $script:Root 'custom-cursor.json') $drawing 8

    if (-not (Test-Path -LiteralPath $script:CustomCursorBuilder)) {
        throw 'Build-CustomCursor.ps1 is missing from Documents\Teshii.'
    }
    $inner = Convert-HexToTriplet $color 255
    $innerRgb = Convert-TripletToRgb $inner
    $outerRgb = if ($outline) { '6,9,13' } else { $innerRgb }
    $theme = Get-ThemePalette 'Custom'
    $panel = @(([string]$theme.panel -split ',') | ForEach-Object { $_.Trim() })
    $bgRgb = "$($panel[0]),$($panel[1]),$($panel[2])"
    Push-Location -LiteralPath $script:Root
    try {
        & $script:CustomCursorBuilder -Json (Join-Path $script:Root 'custom-cursor.json') -Name 'Drawn' -InnerRgb $innerRgb -OuterRgb $outerRgb -BgRgb $bgRgb -Quiet 2>&1 | Out-Null
        if ($null -ne $LASTEXITCODE -and [int]$LASTEXITCODE -ne 0) { throw 'The drawn cursor builder failed.' }
    } finally {
        Pop-Location
    }
    if (-not (Test-Path -LiteralPath (Join-Path $script:CursorsRoot 'Drawn\Arrow.cur'))) {
        throw 'The drawn cursor builder did not produce Arrow.cur.'
    }

    $cursor = $null
    if ($apply) { $cursor = Invoke-CursorApply -Name 'Drawn' -Shape 'Classic' }
    return [ordered]@{
        strokes = $strokes.Count
        hotspot = $drawing.hotspot
        applied = [bool]$cursor
        cursor = $cursor
    }
}

function Get-CrosshairDefaults {
    return [ordered]@{
        style = 'Cross'
        color = '#22D3EE'
        size = 18
        thickness = 2
        gap = 6
        opacity = 90
        outline = $true
        pump = $true
        pumpScale = 1.34
        drawBrush = 4
        customSize = 120
        drawing = @()
    }
}

function Read-CrosshairConfig {
    $defaults = Get-CrosshairDefaults
    $saved = Read-JsonData $script:CrosshairConfig
    if ($saved) {
        foreach ($key in @($defaults.Keys)) {
            $value = Get-Field $saved $key $null
            if ($null -ne $value) { $defaults[$key] = $value }
        }
    }
    return $defaults
}

function Save-CrosshairConfig($Config) {
    $payload = [ordered]@{
        style = [string](Get-Field $Config 'style' 'Cross')
        color = [string](Get-Field $Config 'color' '#22D3EE')
        size = [int](Get-Field $Config 'size' 18)
        thickness = [int](Get-Field $Config 'thickness' 2)
        gap = [int](Get-Field $Config 'gap' 6)
        opacity = [int](Get-Field $Config 'opacity' 90)
        outline = [bool](Get-Field $Config 'outline' $true)
        pump = [bool](Get-Field $Config 'pump' $true)
        pumpScale = [double](Get-Field $Config 'pumpScale' 1.34)
        drawBrush = [int](Get-Field $Config 'drawBrush' 4)
        customSize = [int](Get-Field $Config 'customSize' 120)
        drawing = Get-Field $Config 'drawing' @()
    }
    Write-JsonData $script:CrosshairConfig $payload 10
    return $payload
}

function Invoke-CrosshairSave($Payload) {
    $config = Read-CrosshairConfig
    $style = [string](Get-Field $Payload 'style' $config.style)
    if ($style -notin @('Cross', 'Dot', 'Circle', 'T', 'X', 'Custom')) { throw "Unknown crosshair style '$style'." }
    $color = [string](Get-Field $Payload 'color' $config.color)
    if (-not (Test-HexColor $color)) { throw 'Pick a valid six-digit hex color for the crosshair.' }
    $config.style = $style
    $config.color = $color
    $config.size = [Math]::Min(120, [Math]::Max(4, [int](Get-Field $Payload 'size' $config.size)))
    $config.thickness = [Math]::Min(12, [Math]::Max(1, [int](Get-Field $Payload 'thickness' $config.thickness)))
    $config.gap = [Math]::Min(80, [Math]::Max(0, [int](Get-Field $Payload 'gap' $config.gap)))
    $config.opacity = [Math]::Min(100, [Math]::Max(10, [int](Get-Field $Payload 'opacity' $config.opacity)))
    $config.outline = [bool](Get-Field $Payload 'outline' $config.outline)
    $saved = Save-CrosshairConfig $config

    $restart = [bool](Get-Field $Payload 'restart' $false)
    $running = Test-CrosshairRunning
    $restarted = $false
    if ($restart -and $running) {
        $restarted = $true
        try {
            Invoke-CrosshairStop | Out-Null
            Invoke-CrosshairStart | Out-Null
        } catch {
            Add-Warning "The crosshair settings were saved, but the overlay did not restart: $($_.Exception.Message)"
        }
    }
    return [ordered]@{
        style = $saved.style
        color = $saved.color
        running = (Test-CrosshairRunning)
        restarted = $restarted
    }
}

function Invoke-CrosshairStop {
    $stopped = 0
    foreach ($process in @(Get-CrosshairProcesses)) {
        Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue
        $stopped++
    }
    if (Test-Path -LiteralPath $script:CrosshairPid) {
        try {
            $procId = [int]((Get-Content -LiteralPath $script:CrosshairPid -Raw).Trim())
            $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue
            if ($proc -and $proc.CommandLine -like '*Crosshair.ps1*') {
                Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
                $stopped++
            }
        } catch { }
    }
    Remove-Item -LiteralPath $script:CrosshairPid -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 250
    return [ordered]@{ stopped = $stopped; running = (Test-CrosshairRunning) }
}

function Invoke-CrosshairStart {
    if (-not (Test-Path -LiteralPath $script:CrosshairScript)) {
        throw 'Crosshair.ps1 is missing from Documents\Teshii.'
    }
    if (-not (Test-Path -LiteralPath $script:CrosshairConfig)) {
        Save-CrosshairConfig (Get-CrosshairDefaults) | Out-Null
    }
    Invoke-CrosshairStop | Out-Null
    Start-Sleep -Milliseconds 350
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $script:CrosshairScript)
    $process = Start-Process -FilePath $ps -ArgumentList $arguments -WindowStyle Hidden -PassThru
    Set-Content -LiteralPath $script:CrosshairPid -Value $process.Id -Encoding ASCII
    Start-Sleep -Milliseconds 900
    if ($process.HasExited) {
        Remove-Item -LiteralPath $script:CrosshairPid -Force -ErrorAction SilentlyContinue
        $log = Get-ShortTail (Join-Path $script:Root 'crosshair.log') 8 4000
        $detail = if ($log) { " Last log lines: $log" } else { '' }
        throw "The crosshair overlay exited immediately.$detail"
    }
    return [ordered]@{ running = $true; pid = $process.Id }
}

function Invoke-CrosshairReset {
    $config = Read-CrosshairConfig
    $defaults = Get-CrosshairDefaults
    $defaults.pump = $config.pump
    $defaults.pumpScale = $config.pumpScale
    $defaults.drawBrush = $config.drawBrush
    $defaults.customSize = $config.customSize
    $defaults.drawing = $config.drawing
    Save-CrosshairConfig $defaults | Out-Null
    $running = Test-CrosshairRunning
    $restarted = $false
    if ($running) {
        $restarted = $true
        try {
            Invoke-CrosshairStop | Out-Null
            Invoke-CrosshairStart | Out-Null
        } catch {
            Add-Warning "The crosshair was reset, but the overlay did not restart: $($_.Exception.Message)"
        }
    }
    return [ordered]@{
        style = $defaults.style
        color = $defaults.color
        running = (Test-CrosshairRunning)
        restarted = $restarted
    }
}
