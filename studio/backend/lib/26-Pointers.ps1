# Cursor packs, drawn cursors and the crosshair overlay.

function Update-CursorPreview([string]$Directory, [switch]$Force) {
    if (-not $Directory -or -not (Test-Path -LiteralPath $Directory)) { return $null }
    $arrow = Join-Path $Directory 'Arrow.cur'
    if (-not (Test-Path -LiteralPath $arrow)) { return $null }
    $out = Join-Path $Directory 'preview.png'
    if (-not $Force -and (Test-Path -LiteralPath $out)) {
        try {
            if ((Get-Item -LiteralPath $out).LastWriteTimeUtc -ge (Get-Item -LiteralPath $arrow).LastWriteTimeUtc) {
                return $out
            }
        } catch { }
    }
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $bytes = [System.IO.File]::ReadAllBytes($arrow)
        $count = [BitConverter]::ToUInt16($bytes, 4)
        $entry = -1
        $entryWidth = 0
        for ($e = 0; $e -lt $count; $e++) {
            $offset = 6 + $e * 16
            $width = [int]$bytes[$offset]
            if ($width -eq 0) { $width = 256 }
            if ($width -eq 64) { $entry = $e; $entryWidth = 64; break }
            if ($width -le 256 -and $width -gt $entryWidth) { $entry = $e; $entryWidth = $width }
        }
        if ($entry -lt 0 -or $entryWidth -le 0) { return $null }
        $imageOffset = [int][BitConverter]::ToUInt32($bytes, 6 + $entry * 16 + 12)
        $headerSize = [BitConverter]::ToInt32($bytes, $imageOffset)
        if ($headerSize -lt 40) { return $null }
        $bits = [BitConverter]::ToUInt16($bytes, $imageOffset + 14)
        if ($bits -ne 32) { return $null }
        $stride = $entryWidth * 4
        $bitmap = New-Object System.Drawing.Bitmap $entryWidth, $entryWidth, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            for ($y = 0; $y -lt $entryWidth; $y++) {
                for ($x = 0; $x -lt $entryWidth; $x++) {
                    $p = $imageOffset + 40 + ($entryWidth - 1 - $y) * $stride + $x * 4
                    $bitmap.SetPixel($x, $y, [System.Drawing.Color]::FromArgb([int]$bytes[$p + 3], [int]$bytes[$p + 2], [int]$bytes[$p + 1], [int]$bytes[$p]))
                }
            }
            $scale = [Math]::Max(1, [int][Math]::Floor(256 / $entryWidth))
            $big = New-Object System.Drawing.Bitmap ($entryWidth * $scale), ($entryWidth * $scale)
            try {
                $graphics = [System.Drawing.Graphics]::FromImage($big)
                try {
                    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
                    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
                    $graphics.Clear([System.Drawing.Color]::FromArgb(255, 11, 17, 19))
                    $graphics.DrawImage($bitmap, 0, 0, $entryWidth * $scale, $entryWidth * $scale)
                } finally { $graphics.Dispose() }
                $temp = Join-Path $Directory ('.preview-' + [guid]::NewGuid().ToString('N') + '.png')
                $big.Save($temp, [System.Drawing.Imaging.ImageFormat]::Png)
                Move-Item -LiteralPath $temp -Destination $out -Force
            } finally { $big.Dispose() }
        } finally { $bitmap.Dispose() }
        return $out
    } catch {
        return $null
    }
}

function Get-CursorDirectory([string]$Name, [string]$Shape) {
    if ($Shape -and $Shape -ne 'Classic') { return (Join-Path $script:CursorsRoot "$Name $Shape") }
    return (Join-Path $script:CursorsRoot $Name)
}

$script:CursorJournalFile = Join-Path $script:Root 'cursor-journal.json'
$script:CursorRegistryKey = 'HKCU:\Control Panel\Cursors'
$script:CursorRegistryValues = @('(default)', 'Arrow', 'Help', 'AppStarting', 'Wait', 'Crosshair', 'IBeam', 'NWPen', 'No', 'SizeNS', 'SizeWE', 'SizeNWSE', 'SizeNESW', 'SizeAll', 'UpArrow', 'Hand', 'Scheme Source')

function Get-CursorRegistrySnapshot {
    $snapshot = [ordered]@{}
    $values = Get-ItemProperty $script:CursorRegistryKey -ErrorAction SilentlyContinue
    foreach ($name in $script:CursorRegistryValues) {
        $value = $null
        if ($values) {
            if ($name -eq '(default)') { $value = $values.'(default)' }
            else { $value = $values.$name }
        }
        $snapshot[$name] = $value
    }
    return $snapshot
}

function Set-CursorRegistrySnapshot($Snapshot) {
    if (-not $Snapshot) { return }
    foreach ($name in $script:CursorRegistryValues) {
        if ($Snapshot -is [System.Collections.IDictionary]) {
            if (-not $Snapshot.Contains($name)) { continue }
            $value = $Snapshot[$name]
        } else {
            $property = $Snapshot.PSObject.Properties[$name]
            if (-not $property) { continue }
            $value = $property.Value
        }
        if ($null -eq $value) {
            Remove-ItemProperty -Path $script:CursorRegistryKey -Name $name -ErrorAction SilentlyContinue
            continue
        }
        if ($name -eq 'Scheme Source') {
            Set-ItemProperty $script:CursorRegistryKey -Name $name -Value ([int]$value) -Type DWord
        } else {
            Set-ItemProperty $script:CursorRegistryKey -Name $name -Value ([string]$value)
        }
    }
}

function Get-CursorJournal {
    return (Read-JsonData $script:CursorJournalFile)
}

function Save-CursorJournal([string]$Name, [string]$Shape, [string]$Scheme) {
    $settings = Get-StudioSettings
    $journal = [ordered]@{
        createdAt = (Get-Date).ToString('o')
        values = Get-CursorRegistrySnapshot
        previousSettings = [ordered]@{ cursor = [string]$settings.cursor; cursorShape = [string]$settings.cursorShape }
        applied = [ordered]@{ name = $Name; shape = $Shape; scheme = $Scheme }
    }
    Write-JsonData $script:CursorJournalFile $journal 6
    return $journal
}

function Test-CursorProbe([string]$Arrow, [string]$Hand, [string]$Scheme) {
    $values = Get-ItemProperty $script:CursorRegistryKey -ErrorAction SilentlyContinue
    if (-not $values) { return $false }
    if ([string]$values.Arrow -ne [string]$Arrow) { return $false }
    if ($Hand -and [string]$values.Hand -ne [string]$Hand) { return $false }
    if ($Scheme -and [string]$values.'(default)' -ne [string]$Scheme) { return $false }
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

    $scheme = "Teshii $Name"
    if ($Shape -ne 'Classic') { $scheme = "Teshii $Name $Shape" }
    # Always capture the state immediately before this apply. Reusing an older
    # journal made "Restore previous" jump back past the last applied pack when
    # a previous journal had not been consumed yet.
    $existing = Save-CursorJournal $Name $Shape $scheme
    $key = $script:CursorRegistryKey
    Set-ItemProperty $key -Name Arrow -Value $arrow
    if (Test-Path -LiteralPath $hand) { Set-ItemProperty $key -Name Hand -Value $hand }
    Set-ItemProperty $key -Name '(default)' -Value $scheme
    Set-ItemProperty $key -Name 'Scheme Source' -Value 1 -Type DWord
    $values = Get-ItemProperty $key
    $order = 'Arrow', 'Help', 'AppStarting', 'Wait', 'Crosshair', 'IBeam', 'NWPen', 'No', 'SizeNS', 'SizeWE', 'SizeNWSE', 'SizeNESW', 'SizeAll', 'UpArrow', 'Hand'
    $list = ($order | ForEach-Object { $values.$_ }) -join ','
    New-Item -Path "$key\Schemes" -Force | Out-Null
    Set-ItemProperty "$key\Schemes" -Name $scheme -Value $list
    Set-WindowsCursors

    $verified = Test-CursorProbe $arrow $(if (Test-Path -LiteralPath $hand) { $hand } else { $null }) $scheme
    if (-not $verified) {
        Set-CursorRegistrySnapshot $existing.values
        Set-WindowsCursors
        throw 'Windows did not keep the requested cursor values, so the previous cursors were restored. Nothing was saved.'
    }

    $settings = Get-StudioSettings
    $settings.cursor = $Name
    $settings.cursorShape = $Shape
    Save-StudioSettings $settings
    return [ordered]@{
        name = $Name
        shape = $Shape
        scheme = $scheme
        path = $dir
        verified = $true
        readback = [ordered]@{
            arrow = [string]$arrow
            hand = $(if (Test-Path -LiteralPath $hand) { [string]$hand } else { $null })
            scheme = [string]$scheme
        }
        journal = [ordered]@{ path = $script:CursorJournalFile; createdAt = [string](Get-Field $existing 'createdAt' '') }
    }
}

function Invoke-CursorRestore([string]$Mode = 'previous') {
    if ($Mode -ne 'previous' -and $Mode -ne 'windows') { throw "Unknown cursor restore mode '$Mode'." }
    if ($Mode -eq 'windows') {
        $backup = Join-Path $script:MavuikaRoot 'backup\cursors\cursors-backup.reg'
        if (-not (Test-Path -LiteralPath $backup)) {
            throw 'The Windows cursor backup was not found at Documents\Mavuika\backup\cursors\cursors-backup.reg.'
        }
        & reg.exe import $backup 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Windows did not accept the cursor backup registry file.' }
        Set-WindowsCursors
        $settings = Get-StudioSettings
        $settings.cursor = ''
        $settings.cursorShape = 'Classic'
        Save-StudioSettings $settings
        Remove-Item -LiteralPath $script:CursorJournalFile -Force -ErrorAction SilentlyContinue
        return [ordered]@{ mode = 'windows'; restored = $true; backup = $backup; verified = $false; detail = 'Imported the original Windows cursor registry backup.' }
    }

    $journal = Get-CursorJournal
    if ($journal) {
        $snapshot = Get-Field $journal 'values' $null
        if ($snapshot) {
            $targetArrow = [string](Get-Field $snapshot 'Arrow' '')
            Set-CursorRegistrySnapshot $snapshot
            Set-WindowsCursors
            $readback = Get-ItemProperty $script:CursorRegistryKey -ErrorAction SilentlyContinue
            $verified = ([string]$readback.Arrow -eq $targetArrow)
            if (-not $verified) {
                throw 'Windows did not restore the previous cursor values. The journal was kept so you can retry.'
            }
            $previous = Get-Field $journal 'previousSettings' $null
            $settings = Get-StudioSettings
            $settings.cursor = [string](Get-Field $previous 'cursor' '')
            $settings.cursorShape = [string](Get-Field $previous 'cursorShape' 'Classic')
            Save-StudioSettings $settings
            $appliedScheme = [string](Get-Field (Get-Field $journal 'applied' $null) 'scheme' '')
            if ($appliedScheme) {
                Remove-ItemProperty -Path "$script:CursorRegistryKey\Schemes" -Name $appliedScheme -ErrorAction SilentlyContinue
            }
            Remove-Item -LiteralPath $script:CursorJournalFile -Force -ErrorAction SilentlyContinue
            return [ordered]@{
                mode = 'previous'
                restored = $verified
                verified = $verified
                journal = [ordered]@{ path = $script:CursorJournalFile; createdAt = [string](Get-Field $journal 'createdAt' '') }
                readback = [ordered]@{ arrow = [string](Get-Field $readback 'Arrow' '') }
                detail = 'Restored the cursors that were active before the first Studio apply.'
            }
        }
    }

    $backup = Join-Path $script:MavuikaRoot 'backup\cursors\cursors-backup.reg'
    if (-not (Test-Path -LiteralPath $backup)) {
        throw 'No previous cursor snapshot exists and the Windows cursor backup was not found.'
    }
    & reg.exe import $backup 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Windows did not accept the cursor backup registry file.' }
    Set-WindowsCursors
    $settings = Get-StudioSettings
    $settings.cursor = ''
    $settings.cursorShape = 'Classic'
    Save-StudioSettings $settings
    return [ordered]@{
        mode = 'previous'
        restored = $true
        verified = $false
        backup = $backup
        detail = 'No Studio journal existed, so the original Windows cursor backup was imported instead.'
    }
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
