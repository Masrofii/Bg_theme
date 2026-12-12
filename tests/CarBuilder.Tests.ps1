$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$builder = Join-Path $root 'Build-CarWallpaper.ps1'
. (Join-Path $root 'Teshii.Storage.ps1')

Describe 'Bundled night-city Lively scene' {
    It 'publishes a content-addressed scene with honest attribution' {
        $library = Join-Path $TestDrive 'lively-library'
        New-Item -ItemType Directory -Force -Path $library | Out-Null
        $log = Join-Path $TestDrive 'car-builder.log'

        & $builder -NoApply -LibraryRoot $library -LogPath $log *> $null

        $folders = @(Get-ChildItem -LiteralPath $library -Directory -Filter 'teshii-night-city-jdm-*')
        $folders.Count | Should Be 1
        $scene = $folders[0].FullName
        (Test-Path -LiteralPath (Join-Path $scene 'index.html')) | Should Be $true
        (Test-Path -LiteralPath (Join-Path $scene 'palette.json')) | Should Be $true
        (Get-Item -LiteralPath (Join-Path $scene 'thumbnail.jpg')).Length | Should BeGreaterThan 1024

        $info = Get-Content -LiteralPath (Join-Path $scene 'LivelyInfo.json') -Raw | ConvertFrom-Json
        $info.Title | Should Be 'Night City JDM - Rain'
        $info.Author | Should Be 'Teshii Studio'
        $info.License | Should Be 'Teshii Studio bundled scene'
        $info.FileName | Should Be 'index.html'
        $info.Type | Should Be 1
        $lively = Get-LivelyInstall
        if ($lively.Found -and $lively.Version) {
            $info.AppVersion | Should Be ([string]$lively.Version)
        }
        @(Get-ChildItem -LiteralPath $library -Force -Directory -Filter '.teshii-night-city-jdm-*').Count | Should Be 0
    }

    It 'reuses the same content folder instead of creating a new version' {
        $library = Join-Path $TestDrive 'lively-library-repeat'
        New-Item -ItemType Directory -Force -Path $library | Out-Null
        $log = Join-Path $TestDrive 'car-builder-repeat.log'

        & $builder -NoApply -LibraryRoot $library -LogPath $log *> $null
        & $builder -NoApply -LibraryRoot $library -LogPath $log *> $null

        @(Get-ChildItem -LiteralPath $library -Directory -Filter 'teshii-night-city-jdm-*').Count | Should Be 1
        @(Get-ChildItem -LiteralPath $library -Force -Directory -Filter '.teshii-night-city-jdm-*').Count | Should Be 0
        (Get-Content -LiteralPath $log -Raw) | Should Match 'scene staged without applying'
    }
}
