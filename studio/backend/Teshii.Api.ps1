[CmdletBinding()]
param(
    [string]$Action = 'bootstrap'
)

# Teshii Studio headless API. One action per process, JSON on stdin, one JSON envelope on stdout.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$env:PSModulePath = $env:PSModulePath
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$AppRoot = Join-Path $Docs 'Teshii'

$global:TeshiiApiStage = 'start'
try {
    $global:TeshiiApiStage = 'storage'
    $storage = Join-Path $AppRoot 'Teshii.Storage.ps1'
    if (-not (Test-Path -LiteralPath $storage)) { throw "Teshii.Storage.ps1 is missing from $AppRoot." }
    . $storage

    $global:TeshiiApiStage = 'payload'
    $raw = [Console]::In.ReadToEnd()
    $actionPayload = $null
    if ($raw -and $raw.Trim()) {
        try {
            $actionPayload = $raw | ConvertFrom-Json
        } catch {
            throw "The action payload was not valid JSON: $($_.Exception.Message)"
        }
    }
    if ($null -eq $actionPayload) { $actionPayload = [pscustomobject]@{} }
    
    $global:TeshiiApiStage = 'modules'
    foreach ($module in @(
        '00-Core.ps1',
        '10-State.ps1',
        '12-Library.ps1',
        '20-Wallpapers.ps1',
        '21-Shell.ps1',
        '22-Widgets.ps1',
        '24-Desktop.ps1',
        '26-Pointers.ps1',
        '28-Profiles.ps1',
        '30-Downloads.ps1',
        '32-System.ps1'
    )) {
        $modulePath = Join-Path $PSScriptRoot "lib\$module"
        if (-not (Test-Path -LiteralPath $modulePath)) { throw "Backend module missing: $modulePath" }
        . $modulePath
    }
    $script:Payload = $actionPayload

    $global:TeshiiApiStage = "action:$Action"
    $data = $null
    switch ($Action) {
        'bootstrap' { $data = Get-Bootstrap }
        'wallpaper_apply' { $data = Invoke-WallpaperApply -Id ([string](Get-Arg 'id' '')) }
        'wallpaper_import_photo' { $data = Invoke-WallpaperImportPhoto ([string](Get-Arg 'path' '')) }
        'theme_apply' { $data = Invoke-ThemeApply ([string](Get-Arg 'name' 'Crimson')) (Get-Arg 'custom' $null) }
        'theme_extract' { $data = Invoke-ThemeExtract }
        'settings_update' { $data = Invoke-SettingsUpdate $script:Payload }
        'settings_reset' { $data = Invoke-SettingsReset }
        'taskbar_set' { $data = Invoke-TaskbarSet $script:Payload }
        'taskbar_restore' { $data = Invoke-TaskbarRestore ([string](Get-Arg 'mode' 'previous')) }
        'start_pins_save' { $data = Invoke-StartPinsSave $script:Payload }
        'start_set' { $data = Invoke-StartPreferences $script:Payload }
        'start_show' { $data = Invoke-StartShow }
        'start_hide' { $data = Invoke-ShellStartHide }
        'start_accent_apply' { $data = Invoke-StartAccent ([string](Get-Arg 'name' '')) }
        'widgets_apply' { $data = Invoke-WidgetSettingsApply $script:Payload }
        'widgets_toggle' { $data = Set-WidgetEnabledValue ([string](Get-Arg 'id' '')) ([bool](Get-Arg 'enabled' $false)) }
        'widget_position' { $data = Invoke-WidgetPositionSave ([string](Get-Arg 'id' '')) (Get-Arg 'x' 0) (Get-Arg 'y' 0) }
        'rainmeter_refresh' { $data = Invoke-RainmeterRefresh }
        'shell_status' { $data = Get-ShellState }
        'shell_set_widgets' { $data = Invoke-ShellWidgetsSet $script:Payload }
        'shell_theme' { $data = Invoke-ShellTheme ([string](Get-Arg 'theme' '')) }
        'shell_preset' { $data = Invoke-ShellPreset ([string](Get-Arg 'id' '')) }
        'shell_patch' { $data = Invoke-ShellPatch $script:Payload }
        'shell_mode' { $data = Invoke-ShellModeApply $script:Payload }
        'shell_start' { $data = Invoke-ShellStartShow }
        'shell_start_hide' { $data = Invoke-ShellStartHide }
        'start_pin' { $data = Invoke-ShellStartPin $script:Payload }
        'start_unpin' { $data = Invoke-ShellStartUnpin $script:Payload }
        'start_launch' { $data = Invoke-ShellStartLaunch $script:Payload }
        'start_catalog' { $data = Invoke-ShellCatalogSearch $script:Payload }
        'shell_taskbar_autohide' { $data = Invoke-ShellTaskbarAutoHide $script:Payload }
        'shell_launchpad' { $data = Invoke-ShellHostAction 'launchpad.toggle' ([ordered]@{}) 15000 }
        'shell_open' { $data = Invoke-ShellHostAction 'open' ([ordered]@{ target = [string](Get-Arg 'target' 'studio') }) 15000 }
        'shell_config' { $data = Invoke-ShellHostAction 'config.get' ([ordered]@{}) 10000 }
        'shell_autostart' { $data = Invoke-ShellAutostart ([bool](Get-Arg 'enabled' $true)) }
        'shell_stop' { $data = Invoke-ShellStop }
        'shell_restart' { $data = Invoke-ShellRestart }
        'media_status' { $data = Invoke-ShellHostAction 'media.status' ([ordered]@{}) 12000 }
        'media_refresh' { $data = Invoke-ShellHostAction 'media.refresh' ([ordered]@{}) 15000 }
        'media_command' { $data = Invoke-ShellHostAction 'media.command' $script:Payload 12000 }
        'media_pin' { $data = Invoke-ShellHostAction 'media.pin' $script:Payload 10000 }
        'spectrum_status' { $data = Invoke-ShellHostAction 'spectrum.status' ([ordered]@{}) 12000 }
        'spectrum_start' { $data = Invoke-ShellHostAction 'spectrum.start' ([ordered]@{}) 15000 }
        'spectrum_stop' { $data = Invoke-ShellHostAction 'spectrum.stop' ([ordered]@{}) 12000 }
        'spectrum_test_tone' { $data = Invoke-ShellHostAction 'spectrum.test_tone' $script:Payload 12000 }
        'dock_pin' { $data = Invoke-ShellHostAction 'dock.pin' $script:Payload 12000 }
        'dock_unpin' { $data = Invoke-ShellHostAction 'dock.unpin' $script:Payload 12000 }
        'dock_refresh' { $data = Invoke-ShellHostAction 'dock.refresh' ([ordered]@{}) 12000 }
        'cursor_save_drawn' { $data = Invoke-CursorSaveDrawn $script:Payload }
        'cursor_apply' { $data = Invoke-CursorApply ([string](Get-Arg 'name' '')) ([string](Get-Arg 'shape' 'Classic')) }
        'cursor_restore' { $data = Invoke-CursorRestore ([string](Get-Arg 'mode' 'previous')) }
        'crosshair_save' { $data = Invoke-CrosshairSave $script:Payload }
        'crosshair_start' { $data = Invoke-CrosshairStart }
        'crosshair_stop' { $data = Invoke-CrosshairStop }
        'crosshair_reset' { $data = Invoke-CrosshairReset }
        'profile_capture' { $data = Invoke-ProfileCapture $script:Payload }
        'profile_apply' { $data = Invoke-ProfileApply ([string](Get-Arg 'id' '')) }
        'profile_delete' { $data = Invoke-ProfileDelete ([string](Get-Arg 'id' '')) }
        'profile_export' { $data = Invoke-ProfileExport ([string](Get-Arg 'id' '')) }
        'profile_import' { $data = Invoke-ProfileImport ([string](Get-Arg 'path' '')) }
        'downloads_build' { $data = Invoke-DownloadsBuild $script:Payload }
        'downloads_build_local' { $data = Invoke-DownloadsBuildLocal $script:Payload }
        'downloads_cancel' { $data = Invoke-DownloadsCancel $script:Payload }
        'samples_install' { $data = Invoke-SamplesInstall }
        'open_path' { $data = Invoke-OpenPath ([string](Get-Arg 'path' '')) }
        'open_target' { $data = Invoke-OpenTarget ([string](Get-Arg 'target' '')) }
        'open_uri' { $data = Invoke-OpenUri ([string](Get-Arg 'uri' '')) }
        default { throw "Unknown Studio action '$Action'." }
    }

    $global:TeshiiApiStage = 'done'
    Write-Envelope -Ok $true -Data $data
} catch {
    $message = $_.Exception.Message
    if (-not $message) { $message = [string]$_ }
    $detail = ''
    try {
        $detail = ("Stage: {0}`r`nType: {1}`r`n{2}" -f $global:TeshiiApiStage, $_.Exception.GetType().FullName, ($_.ScriptStackTrace -join "`r`n"))
    } catch { }
    try {
        $warnings = @()
        if ($script:Warnings) { $warnings = @($script:Warnings) }
        $envelope = [ordered]@{
            ok = $false
            error = $message
            detail = $detail
        }
        if ($warnings.Count -gt 0) { $envelope.warnings = $warnings }
        [Console]::Out.Write(($envelope | ConvertTo-Json -Depth 8 -Compress))
    } catch {
        [Console]::Out.Write('{"ok":false,"error":"The Studio backend failed before it could report an error."}')
    }
    exit 0
}


