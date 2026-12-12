$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$builder = Join-Path $root 'Build-VideoWallpaper.ps1'
$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$ffprobe = (Get-Command ffprobe -ErrorAction SilentlyContinue | Select-Object -First 1).Source

if (-not $ffmpeg -or -not $ffprobe) {
    Write-Warning 'FFmpeg/FFprobe are not available; video builder tests were not run.'
    return
}

function New-VideoFixture {
    param([string]$Path, [string]$Size, [string]$Duration, [switch]$Audio)
    $arguments = @('-y', '-hide_banner', '-loglevel', 'error', '-f', 'lavfi', '-i', "testsrc2=size=$Size`:rate=30:duration=$Duration")
    if ($Audio) {
        $arguments += @('-f', 'lavfi', '-i', "sine=frequency=440:duration=$Duration", '-c:a', 'aac', '-shortest')
    }
    $arguments += @('-c:v', 'libx264', '-pix_fmt', 'yuv420p', $Path)
    & $ffmpeg @arguments
    return ($LASTEXITCODE -eq 0)
}

function Get-Probe {
    param([string]$Path)
    $raw = & $ffprobe -v error -print_format json -show_format -show_streams $Path
    return ($raw | ConvertFrom-Json)
}

Describe 'Video wallpaper builder' {
    It 'builds a valid H.264 loop from a clip shorter than two seconds' {
        $src = Join-Path $TestDrive 'short.mp4'
        (New-VideoFixture -Path $src -Size '640x360' -Duration '1.4' -Audio) | Should Be $true
        $before = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash
        $work = Join-Path $TestDrive 'short-work'
        $lib = Join-Path $TestDrive 'short-lib'

        & $builder -LocalPath $src -NoApply -WorkRoot $work -LibraryRoot $lib -LogFile (Join-Path $TestDrive 'short.log')

        $loop = Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' | Select-Object -First 1
        $loop | Should Not BeNullOrEmpty
        $probe = Get-Probe $loop.FullName
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
        [double]$probe.format.duration | Should BeGreaterThan 1
        (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash | Should Be $before
    }

    It 'builds a valid loop from a normal clip without audio' {
        $src = Join-Path $TestDrive 'normal.mp4'
        (New-VideoFixture -Path $src -Size '1280x720' -Duration '6') | Should Be $true
        $work = Join-Path $TestDrive 'normal-work'
        $lib = Join-Path $TestDrive 'normal-lib'

        & $builder -LocalPath $src -NoApply -WorkRoot $work -LibraryRoot $lib -LogFile (Join-Path $TestDrive 'normal.log')

        $loop = Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' | Select-Object -First 1
        $probe = Get-Probe $loop.FullName
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
        @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 0
        (Test-Path -LiteralPath (Join-Path $loop.DirectoryName 'thumbnail.jpg')) | Should Be $true
    }

    It 'fails visibly for a corrupt source and leaves no published loop' {
        $src = Join-Path $TestDrive 'corrupt.mp4'
        [System.IO.File]::WriteAllBytes($src, [byte[]](1..200))
        $work = Join-Path $TestDrive 'corrupt-work'
        $lib = Join-Path $TestDrive 'corrupt-lib'

        { & $builder -LocalPath $src -NoApply -WorkRoot $work -LibraryRoot $lib -LogFile (Join-Path $TestDrive 'corrupt.log') } | Should Throw
        @(Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' -ErrorAction SilentlyContinue).Count | Should Be 0
    }
}
