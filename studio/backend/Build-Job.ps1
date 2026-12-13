param(
    [string]$Id = '',
    [int]$MaxSeconds = 0,
    [string]$LocalPath = '',
    [string]$Title = ''
)

# Runs one wallpaper build as a detached job and appends all output to jobs.log.
$ErrorActionPreference = 'Continue'
$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$Root = Join-Path $Docs 'Teshii'
$Builder = Join-Path $Root 'Build-VideoWallpaper.ps1'
$Log = Join-Path $Root 'jobs.log'
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

function Write-JobLine([string]$Text) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text
    try { Add-Content -LiteralPath $Log -Value $line -ErrorAction SilentlyContinue } catch { }
}

if (-not (Test-Path -LiteralPath $Builder)) {
    Write-JobLine "build failed: $Builder is missing"
    exit 1
}

$arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Builder)
if ($LocalPath) {
    $arguments += @('-LocalPath', $LocalPath)
    Write-JobLine "local build started: $LocalPath"
} else {
    $arguments += @('-Id', $Id)
    Write-JobLine "catalog build started: $Id"
}
if ($MaxSeconds -gt 0) { $arguments += @('-MaxSeconds', [string]$MaxSeconds) }
if ($Title) { $arguments += @('-Title', $Title) }

& $ps @arguments *>> $Log
$code = $LASTEXITCODE
Write-JobLine "build process exited with code $code"
exit $code
