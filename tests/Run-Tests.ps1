param(
    [switch]$SkipVideo
)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here

$failed = 0
$checked = 0
foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.ps1' -File) + @(Get-ChildItem -LiteralPath $here -Filter '*.ps1' -File)) {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    $checked++
    if ($errors.Count -gt 0) {
        $failed++
        Write-Host "PARSE FAIL $($file.Name)" -ForegroundColor Red
        foreach ($parseError in $errors) {
            Write-Host ("  line {0}: {1}" -f $parseError.Extent.StartLineNumber, $parseError.Message) -ForegroundColor Red
        }
    } else {
        Write-Host "PARSE OK   $($file.Name)" -ForegroundColor DarkGray
    }
}

if (Get-Module -ListAvailable Pester | Where-Object { $_.Version -ge [version]'3.4.0' }) {
    Import-Module Pester -MinimumVersion 3.4.0 -ErrorAction Stop
    $testScripts = @(
        (Join-Path $here 'Storage.Tests.ps1')
    )
    if (-not $SkipVideo) {
        $testScripts += (Join-Path $here 'VideoBuilder.Tests.ps1')
        $testScripts += (Join-Path $here 'MediaMatrix.Tests.ps1')
        $testScripts += (Join-Path $here 'CarBuilder.Tests.ps1')
    }

    $result = Invoke-Pester -Script $testScripts -PassThru
    if ($result.FailedCount -gt 0) { $failed += $result.FailedCount }
} else {
    Write-Warning 'Pester 3.4+ is not installed; automated tests were skipped.'
    $failed++
}

Write-Host ''
if ($failed -gt 0) {
    Write-Host "RESULT FAIL ($failed failure(s), $checked scripts parsed)" -ForegroundColor Red
    exit 1
}
Write-Host "RESULT PASS ($checked scripts parsed)" -ForegroundColor Green
exit 0
