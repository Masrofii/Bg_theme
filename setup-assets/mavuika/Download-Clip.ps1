[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Id,

    [ValidateSet('1080', '720', 'best')]
    [string]$Quality = '1080'
)

$ErrorActionPreference = 'Stop'

# accept raw id, watch url, youtu.be, shorts
if ($Id -match '(?:v=|youtu\.be/|shorts/|embed/)([A-Za-z0-9_-]{11})') { $Id = $Matches[1] }
if ($Id -notmatch '^[A-Za-z0-9_-]{11}$') { throw "That is not a YouTube video id: $Id" }

$Root    = $PSScriptRoot
$Dest    = Join-Path $Root 'Downloads'
$Catalog = Join-Path $Root 'Catalog\catalog.json'

New-Item -ItemType Directory -Force -Path $Dest | Out-Null

# ------------------------------------------------------------
#  title from the local catalog (no extra network call)
# ------------------------------------------------------------
$title = $null
if (Test-Path $Catalog) {
    try {
        $cat = [System.IO.File]::ReadAllText($Catalog, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $hit = $cat.items | Where-Object { $_.id -eq $Id } | Select-Object -First 1
        if ($hit) { $title = $hit.title }
    } catch { }
}
if (-not $title) {
    $title = (& yt-dlp --no-warnings --print '%(title)s' "https://youtu.be/$Id" 2>$null | Select-Object -First 1)
}
if (-not $title) { $title = $Id }

# safe file name
$invalid = [Regex]::Escape((-join [System.IO.Path]::GetInvalidFileNameChars()))
$safe = ($title -replace "[$invalid]", '').Trim().TrimEnd('.', ' ')
$safe = ($safe -replace '\s+', ' ')
if ($safe.Length -gt 90) { $safe = $safe.Substring(0, 90).Trim() }
$file = Join-Path $Dest "$safe [$Id].mp4"

function Format-Size([long]$bytes) {
    if ($bytes -ge 1mb) { return ('{0:n1} MB' -f ($bytes / 1mb)) }
    return ('{0:n0} KB' -f ($bytes / 1kb))
}

if (Test-Path $file) {
    $size = Format-Size (Get-Item $file).Length
    Write-Host ""
    Write-Host "  already downloaded ($size)" -ForegroundColor Yellow
    Write-Host "  $file" -ForegroundColor White
    return
}

# ------------------------------------------------------------
#  format selection
# ------------------------------------------------------------
switch ($Quality) {
    '720'  { $fmt = 'bv*[height<=720]+ba/b[height<=720]/b' }
    'best' { $fmt = 'bv*+ba/b' }
    default { $fmt = 'bv*[height<=1080]+ba/b[height<=1080]/b' }
}

Write-Host ""
Write-Host "  DOWNLOAD" -ForegroundColor Red
Write-Host "  $title" -ForegroundColor White
Write-Host "  https://youtu.be/$Id" -ForegroundColor DarkGray
Write-Host ""

& yt-dlp --no-playlist --no-warnings --no-progress `
    -f $fmt --merge-output-format mp4 `
    -o $file "https://youtu.be/$Id"

if ($LASTEXITCODE -ne 0 -or -not (Test-Path $file)) {
    # yt-dlp sometimes lands on a slightly different extension
    $found = Get-ChildItem $Dest -Filter "*$Id*" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $file = $found.FullName }
    else { throw "Download failed for $Id" }
}

$size = Format-Size (Get-Item $file).Length
Write-Host ""
Write-Host "  saved ($size)" -ForegroundColor Green
Write-Host "  $file" -ForegroundColor White
Write-Host ""
