$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$builder = Join-Path $root 'Build-VideoWallpaper.ps1'
$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$ffprobe = (Get-Command ffprobe -ErrorAction SilentlyContinue | Select-Object -First 1).Source

if (-not $ffmpeg -or -not $ffprobe) {
    Write-Host 'BLOCKED MediaMatrix.Tests.ps1: FFmpeg/FFprobe are not installed; media matrix tests were not run.' -ForegroundColor Yellow
    return
}

function Invoke-MediaFixture {
    param([string[]]$Arguments)
    & $ffmpeg @Arguments 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Fixture generation failed: ffmpeg $($Arguments -join ' ')" }
}

function Get-MediaProbe {
    param([string]$Path)
    $raw = & $ffprobe -v error -print_format json -show_format -show_streams $Path
    if ($LASTEXITCODE -ne 0) { throw "FFprobe failed for $Path" }
    return ($raw | ConvertFrom-Json)
}

function Invoke-TeshiiBuild {
    param(
        [string]$Source,
        [string]$Name,
        [string[]]$Extra = @()
    )
    $work = Join-Path $TestDrive "$Name-work"
    $lib = Join-Path $TestDrive "$Name-lib"
    $log = Join-Path $TestDrive "$Name.log"
    $arguments = @{
        LocalPath = $Source
        NoApply = $true
        Quality = 'small'
        MaxHeight = 240
        WorkRoot = $work
        LibraryRoot = $lib
        LogFile = $log
    }
    & $builder @arguments @Extra *> $null
    $loop = Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' | Select-Object -First 1
    if (-not $loop) { throw "No published loop for $Name; log: $(Get-Content -LiteralPath $log -Raw -ErrorAction SilentlyContinue)" }
    return [pscustomobject]@{ Loop = $loop.FullName; Library = $lib; Work = $work; Log = $log }
}

Describe 'Video format and timing matrix' {
    It 'converts WebM/VP9/Opus into a verified H.264 loop' {
        $src = Join-Path $TestDrive 'source.webm'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=3',
            '-f', 'lavfi', '-i', 'sine=frequency=440:duration=3',
            '-c:v', 'libvpx-vp9', '-deadline', 'realtime', '-cpu-used', '8', '-b:v', '300k',
            '-c:a', 'libopus', '-shortest', $src)

        $result = Invoke-TeshiiBuild -Source $src -Name 'webm'
        $probe = Get-MediaProbe $result.Loop
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
        @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 1
    }

    It 'handles MKV with multiple audio tracks and keeps only the first' {
        $src = Join-Path $TestDrive 'multi-audio.mkv'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=3',
            '-f', 'lavfi', '-i', 'sine=frequency=440:duration=3',
            '-f', 'lavfi', '-i', 'sine=frequency=880:duration=3',
            '-map', '0:v', '-map', '1:a', '-map', '2:a',
            '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $src)

        $probeIn = Get-MediaProbe $src
        @($probeIn.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 2
        $result = Invoke-TeshiiBuild -Source $src -Name 'multi-audio'
        $probe = Get-MediaProbe $result.Loop
        @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 1
    }

    It 'handles MOV input' {
        $src = Join-Path $TestDrive 'source.mov'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=3',
            '-f', 'lavfi', '-i', 'sine=frequency=330:duration=3',
            '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $src)

        $result = Invoke-TeshiiBuild -Source $src -Name 'mov'
        $probe = Get-MediaProbe $result.Loop
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
    }

    It 'handles animated GIF input without inventing an audio stream' {
        $src = Join-Path $TestDrive 'source.gif'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=2.4',
            '-vf', 'fps=12,scale=320:-1:flags=lanczos', $src)

        $result = Invoke-TeshiiBuild -Source $src -Name 'gif'
        $probe = Get-MediaProbe $result.Loop
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
        @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 0
    }

    It 'detects variable frame rate input and publishes constant-frame-rate H.264' {
        $src = Join-Path $TestDrive 'source-vfr.mp4'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=2',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=15:duration=2',
            '-filter_complex', '[0:v][1:v]concat=n=2:v=1:a=0[v]', '-map', '[v]',
            '-vsync', 'vfr', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', $src)

        $info = & $builder -LocalPath $src -MediaInfo | ConvertFrom-Json
        $info.IsVfr | Should Be $true
        $result = Invoke-TeshiiBuild -Source $src -Name 'vfr'
        $probe = Get-MediaProbe $result.Loop
        $video = $probe.streams | Where-Object { $_.codec_type -eq 'video' } | Select-Object -First 1
        $video.codec_name | Should Be 'h264'
        [double]($video.avg_frame_rate.Split('/')[0]) / [double]($video.avg_frame_rate.Split('/')[1]) | Should BeGreaterThan 20
    }

    It 'preserves portrait orientation and audio' {
        $src = Join-Path $TestDrive 'portrait.mp4'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=360x640:rate=30:duration=3.2',
            '-f', 'lavfi', '-i', 'sine=frequency=520:duration=3.2',
            '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $src)

        $result = Invoke-TeshiiBuild -Source $src -Name 'portrait'
        $probe = Get-MediaProbe $result.Loop
        $video = $probe.streams | Where-Object { $_.codec_type -eq 'video' } | Select-Object -First 1
        ([int]$video.height -gt [int]$video.width) | Should Be $true
        @($probe.streams | Where-Object { $_.codec_type -eq 'audio' }).Count | Should Be 1
    }

    It 'handles a Unicode and spaced source path' {
        # Build the name from code points so the test is independent of the
        # encoding PowerShell 5.1 uses to read this script file.
        $folderName = ([char]0x65E5) + ([char]0x672C) + ([char]0x8A9E) + ' ' +
            ([char]0x30C6) + ([char]0x30B9) + ([char]0x30C8) + ' ' + ([char]0x00FC)
        $fileName = ([char]0x30AF) + ([char]0x30EA) + ([char]0x30C3) + ([char]0x30D7) + ' 01 ' + ([char]0x00FC) + '.mp4'
        $folder = Join-Path $TestDrive $folderName
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $src = Join-Path $folder $fileName
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=2.2',
            '-c:v', 'libx264', '-pix_fmt', 'yuv420p', $src)

        $result = Invoke-TeshiiBuild -Source $src -Name 'unicode'
        $probe = Get-MediaProbe $result.Loop
        ($probe.streams | Where-Object { $_.codec_type -eq 'video' }).codec_name | Should Be 'h264'
    }
}

Describe 'Video encoder diagnostics and failures' {
    It 'reports encoder availability without pretending unsupported hardware works' {
        $report = & $builder -EncoderInfo | ConvertFrom-Json
        $report.libx264.listed | Should Be $true
        $report.libx264.usable | Should Be $true
        $report.PSObject.Properties.Name -contains 'h264_nvenc' | Should Be $true
        $report.PSObject.Properties.Name -contains 'h264_qsv' | Should Be $true
        $report.PSObject.Properties.Name -contains 'h264_amf' | Should Be $true
    }

    It 'fails clearly for an unavailable encoder and publishes nothing' {
        $src = Join-Path $TestDrive 'missing-encoder.mp4'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=30:duration=1.5',
            '-c:v', 'libx264', '-pix_fmt', 'yuv420p', $src)
        $lib = Join-Path $TestDrive 'missing-encoder-lib'

        { & $builder -LocalPath $src -NoApply -Encoder definitely_not_an_encoder -Quality small -MaxHeight 240 -WorkRoot (Join-Path $TestDrive 'missing-encoder-work') -LibraryRoot $lib -LogFile (Join-Path $TestDrive 'missing-encoder.log') } |
            Should Throw
        @(Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' -ErrorAction SilentlyContinue).Count | Should Be 0
    }

    It 'cancels a running encode, reports it and cleans the FFmpeg child' {
        $src = Join-Path $TestDrive 'long-source.mp4'
        Invoke-MediaFixture @('-y', '-hide_banner', '-loglevel', 'error',
            '-f', 'lavfi', '-i', 'testsrc2=size=1920x1080:rate=30:duration=20',
            '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', $src)
        $work = Join-Path $TestDrive 'cancel-work'
        $lib = Join-Path $TestDrive 'cancel-lib'
        $log = Join-Path $TestDrive 'cancel.log'
        $cancel = Join-Path $work 'cancel.flag'
        New-Item -ItemType Directory -Force -Path $work | Out-Null

        $arguments = @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $builder + '"'),
            '-LocalPath', ('"' + $src + '"'), '-NoApply', '-Encoder', 'software', '-Quality', 'high',
            '-MaxHeight', '1080', '-WorkRoot', ('"' + $work + '"'), '-LibraryRoot', ('"' + $lib + '"'),
            '-LogFile', ('"' + $log + '"'), '-CancelFile', ('"' + $cancel + '"')
        )
        $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -PassThru -WindowStyle Hidden
        $ffmpegPid = 0
        for ($i = 0; $i -lt 100; $i++) {
            Start-Sleep -Milliseconds 200
            $pidFile = Get-ChildItem -LiteralPath $work -Filter 'ffmpeg.pid' -Recurse -File -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($pidFile) {
                try { $ffmpegPid = [int](Get-Content -LiteralPath $pidFile.FullName -Raw) } catch { }
                if ($ffmpegPid -gt 0) { break }
            }
            if ($process.HasExited) { break }
        }
        if ($ffmpegPid -le 0) {
            if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
            throw 'The cancellation test could not observe an FFmpeg process before the build finished.'
        }

        Set-Content -LiteralPath $cancel -Value 'cancel' -Encoding ASCII
        $finished = $process.WaitForExit(120000)
        $finished | Should Be $true
        $process.ExitCode | Should Not Be 0
        (Test-Path -LiteralPath $log) | Should Be $true
        (Get-Content -LiteralPath $log -Raw) | Should Match '(?i)cancelled|cancel'
        @(Get-ChildItem -LiteralPath $lib -Recurse -Filter '*.mp4' -ErrorAction SilentlyContinue).Count | Should Be 0
        Start-Sleep -Milliseconds 500
        @(Get-Process -Id $ffmpegPid -ErrorAction SilentlyContinue).Count | Should Be 0
    }
}
