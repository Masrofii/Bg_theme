$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path (Split-Path -Parent $here) 'Teshii.Storage.ps1')

Describe 'Teshii settings persistence' {
    It 'writes valid JSON and keeps the previous file as a backup' {
        $file = Join-Path $TestDrive 'settings.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'first' })
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'second' })

        (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).value | Should Be 'second'
        (Get-Content -LiteralPath "$file.bak" -Raw | ConvertFrom-Json).value | Should Be 'first'
    }

    It 'recovers the backup when the main file is corrupt' {
        $file = Join-Path $TestDrive 'recover.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'good' })
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'newer' })
        [System.IO.File]::WriteAllText($file, '{not json')

        $result = Read-JsonFileWithRecovery -Path $file

        $result.Source | Should Be 'backup'
        $result.Data.value | Should Be 'good'
        ($result.CorruptCopy -ne $null) | Should Be $true
        (Test-Path -LiteralPath $result.CorruptCopy) | Should Be $true
    }

    It 'does not overwrite a good backup with a corrupt main file' {
        $file = Join-Path $TestDrive 'restore.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'first' })
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'second' })
        [System.IO.File]::WriteAllText($file, '{broken')

        $result = Read-JsonFileWithRecovery -Path $file
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'recovered' })

        (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).value | Should Be 'recovered'
        (Get-Content -LiteralPath "$file.bak" -Raw | ConvertFrom-Json).value | Should Be 'first'
    }

    It 'refuses to write an empty document' {
        $file = Join-Path $TestDrive 'empty.json'
        { Write-JsonFileAtomic -Path $file -Data $null } | Should Throw
    }
}

Describe 'Teshii archive validation' {
    It 'accepts normal nested paths' {
        (Test-ZipEntryName 'Skins/Clock/Clock.ini').Ok | Should Be $true
        (Test-ZipEntryName 'Skins\Clock\@Resources\font.ttf').Ok | Should Be $true
    }

    It 'rejects traversal, absolute paths, drives and alternate streams' {
        (Test-ZipEntryName '../escape.txt').Ok | Should Be $false
        (Test-ZipEntryName 'Skins/../../escape.txt').Ok | Should Be $false
        (Test-ZipEntryName '\absolute.txt').Ok | Should Be $false
        (Test-ZipEntryName 'C:\absolute.txt').Ok | Should Be $false
        (Test-ZipEntryName 'Skins/file.txt:stream').Ok | Should Be $false
    }

    It 'rejects reserved Windows device names and trailing dots' {
        (Test-ZipEntryName 'Skins/CON.txt').Ok | Should Be $false
        (Test-ZipEntryName 'Skins/LPT9.ini').Ok | Should Be $false
        (Test-ZipEntryName 'Skins/name.').Ok | Should Be $false
        (Test-ZipEntryName 'Skins/name ').Ok | Should Be $false
    }

    It 'extracts a normal archive' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = Join-Path $TestDrive 'good.zip'
        $archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
        $entry = $archive.CreateEntry('Skins/Clock/Clock.ini')
        $writer = New-Object System.IO.StreamWriter($entry.Open())
        $writer.Write('[Meter]')
        $writer.Close()
        $archive.Dispose()

        $dest = Join-Path $TestDrive 'good-out'
        Expand-ZipSafe -Archive $zip -Dest $dest

        (Test-Path -LiteralPath (Join-Path $dest 'Skins\Clock\Clock.ini')) | Should Be $true
    }

    It 'rejects traversal entries before extraction' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = Join-Path $TestDrive 'traversal.zip'
        $archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
        $entry = $archive.CreateEntry('../escape.txt')
        $writer = New-Object System.IO.StreamWriter($entry.Open())
        $writer.Write('bad')
        $writer.Close()
        $archive.Dispose()

        { Expand-ZipSafe -Archive $zip -Dest (Join-Path $TestDrive 'traversal-out') } | Should Throw
        (Test-Path -LiteralPath (Join-Path $TestDrive 'escape.txt')) | Should Be $false
    }

    It 'rejects executable content inside widget archives' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = Join-Path $TestDrive 'exe.zip'
        $archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
        $entry = $archive.CreateEntry('Skins/Evil/run.exe')
        $writer = New-Object System.IO.StreamWriter($entry.Open())
        $writer.Write('MZ')
        $writer.Close()
        $archive.Dispose()

        { Expand-ZipSafe -Archive $zip -Dest (Join-Path $TestDrive 'exe-out') } | Should Throw
    }

    It 'enforces the entry-count limit' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = Join-Path $TestDrive 'many.zip'
        $archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
        foreach ($i in 1..3) {
            $entry = $archive.CreateEntry("Skins/file$i.ini")
            $writer = New-Object System.IO.StreamWriter($entry.Open())
            $writer.Write('x')
            $writer.Close()
        }
        $archive.Dispose()

        { Expand-ZipSafe -Archive $zip -Dest (Join-Path $TestDrive 'many-out') -MaxEntries 2 } | Should Throw
    }
}

Describe 'Teshii transactional writes' {
    It 'repairs the main file from a valid backup inside the read transaction' {
        $file = Join-Path $TestDrive 'repair.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'known-good' })
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'newer' })
        [System.IO.File]::WriteAllText($file, '{"broken":')

        $result = Read-JsonFileWithRecovery -Path $file

        $result.Source | Should Be 'backup'
        $result.Repaired | Should Be $true
        (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).value | Should Be 'known-good'
        (Get-Content -LiteralPath "$file.bak" -Raw | ConvertFrom-Json).value | Should Be 'known-good'
        (Test-Path -LiteralPath $result.CorruptCopy) | Should Be $true
    }

    It 'leaves the main file and backup intact when the disk fails mid-write' {
        $file = Join-Path $TestDrive 'diskfull.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'first' })
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'second' })
        $mainBefore = Get-Content -LiteralPath $file -Raw
        $backupBefore = Get-Content -LiteralPath "$file.bak" -Raw

        $script:TeshiiStorageTestFailure = 'DiskFull'
        try {
            { Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'never' }) } | Should Throw
        } finally {
            $script:TeshiiStorageTestFailure = $null
        }

        (Get-Content -LiteralPath $file -Raw) | Should Be $mainBefore
        (Get-Content -LiteralPath "$file.bak" -Raw) | Should Be $backupBefore
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '.diskfull.json.*.tmp').Count | Should Be 0
    }

    It 'cleans its temporary file when publishing is interrupted' {
        $file = Join-Path $TestDrive 'interrupted.json'
        Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'stable' })
        $before = Get-Content -LiteralPath $file -Raw

        $script:TeshiiStorageTestFailure = 'BeforeReplace'
        try {
            { Write-JsonFileAtomic -Path $file -Data ([ordered]@{ value = 'interrupted' }) } | Should Throw
        } finally {
            $script:TeshiiStorageTestFailure = $null
        }

        (Get-Content -LiteralPath $file -Raw) | Should Be $before
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '.interrupted.json.*.tmp').Count | Should Be 0
    }

    It 'serializes concurrent writes from independent PowerShell processes' {
        $file = Join-Path $TestDrive 'concurrent.json'
        $storage = Join-Path (Split-Path -Parent $here) 'Teshii.Storage.ps1'
        $writer = Join-Path $TestDrive 'writer.ps1'
        @'
param($Storage, $Path, $WriterId, $Count)
$ErrorActionPreference = 'Stop'
. $Storage
$payload = ('x' * 2048)
for ($i = 0; $i -lt [int]$Count; $i++) {
    Write-JsonFileAtomic -Path $Path -Data ([ordered]@{ writer = [int]$WriterId; iteration = $i; payload = $payload })
}
'@ | Set-Content -LiteralPath $writer -Encoding UTF8

        $processes = @()
        foreach ($id in 1..4) {
            $processes += Start-Process -FilePath 'powershell.exe' -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $writer + '"'),
                ('"' + $storage + '"'), ('"' + $file + '"'), [string]$id, '25'
            ) -PassThru -WindowStyle Hidden
        }
        foreach ($process in $processes) {
            $finished = $process.WaitForExit(120000)
            $finished | Should Be $true
            $process.ExitCode | Should Be 0
        }

        $final = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        ([int]$final.writer -ge 1 -and [int]$final.writer -le 4) | Should Be $true
        ([int]$final.iteration -ge 0 -and [int]$final.iteration -lt 25) | Should Be $true
        (Get-Content -LiteralPath "$file.bak" -Raw | ConvertFrom-Json).payload.Length | Should Be 2048
        @(Get-ChildItem -LiteralPath $TestDrive -Filter '.concurrent.json.*.tmp').Count | Should Be 0
    }
}

Describe 'Teshii transactional archive extraction' {
    function New-TestZip {
        param([string]$Path, [hashtable]$Entries, [string]$SymlinkEntry = '')
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::Open($Path, 'Create')
        try {
            foreach ($name in $Entries.Keys) {
                $entry = $archive.CreateEntry($name)
                $writer = New-Object System.IO.StreamWriter($entry.Open())
                $writer.Write([string]$Entries[$name])
                $writer.Close()
            }
            if ($SymlinkEntry) {
                $entry = $archive.CreateEntry($SymlinkEntry)
                $writer = New-Object System.IO.StreamWriter($entry.Open())
                $writer.Write('target')
                $writer.Close()
                $entry.ExternalAttributes = [int](0xA1FF -shl 16)
            }
        } finally {
            $archive.Dispose()
        }
    }

    It 'leaves an existing destination untouched when validation fails' {
        $dest = Join-Path $TestDrive 'existing-dest'
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Set-Content -LiteralPath (Join-Path $dest 'keep.txt') -Value 'original'
        $zip = Join-Path $TestDrive 'partly-bad.zip'
        New-TestZip -Path $zip -Entries ([ordered]@{
            'Skins/Good/Good.ini' = '[Meter]'
            'Skins/Evil/run.exe' = 'MZ'
        })

        { Expand-ZipSafe -Archive $zip -Dest $dest } | Should Throw

        (Get-Content -LiteralPath (Join-Path $dest 'keep.txt')) | Should Be 'original'
        (Test-Path -LiteralPath (Join-Path $dest 'Skins\Good\Good.ini')) | Should Be $false
        @(Get-ChildItem -LiteralPath $TestDrive -Force -Filter '.existing-dest.staging-*').Count | Should Be 0
    }

    It 'replaces a destination only after the full archive is extracted' {
        $dest = Join-Path $TestDrive 'replace-dest'
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Set-Content -LiteralPath (Join-Path $dest 'old.txt') -Value 'old'
        $zip = Join-Path $TestDrive 'replace.zip'
        New-TestZip -Path $zip -Entries ([ordered]@{
            'Skins/New/New.ini' = '[Meter]'
            'Skins/New/notes.txt' = 'hello'
        })

        $result = Expand-ZipSafe -Archive $zip -Dest $dest

        $result.Files | Should Be 2
        (Test-Path -LiteralPath (Join-Path $dest 'Skins\New\New.ini')) | Should Be $true
        (Test-Path -LiteralPath (Join-Path $dest 'old.txt')) | Should Be $false
    }

    It 'rejects symbolic-link entries' {
        $zip = Join-Path $TestDrive 'symlink.zip'
        New-TestZip -Path $zip -Entries ([ordered]@{ 'Skins/Good/Good.ini' = '[Meter]' }) -SymlinkEntry 'Skins/link.ini'
        { Expand-ZipSafe -Archive $zip -Dest (Join-Path $TestDrive 'symlink-out') } | Should Throw
    }
}

Describe 'Teshii Rainmeter trust policy' {
    It 'allows a declarative skin with safe bangs' {
        $dir = Join-Path $TestDrive 'safe-skin'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        @'
[Variables]
Accent=#E0192B
[MeterTitle]
Meter=String
Text=Hello
LeftMouseUpAction=[!ShowMeter "MeterTitle"][!Redraw]
'@ | Set-Content -LiteralPath (Join-Path $dir 'Safe.ini') -Encoding UTF8

        $scan = Test-RainmeterSkin -Path $dir
        $scan.Safe | Should Be $true
        $scan.RequiresTrust | Should Be $false
    }

    It 'blocks external command actions and RunCommand plugins' {
        $dir = Join-Path $TestDrive 'command-skin'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        @'
[MeterRun]
Meter=String
LeftMouseUpAction=["calc.exe"]
[MeasureRun]
Measure=Plugin
Plugin=RunCommand
Command=whoami
'@ | Set-Content -LiteralPath (Join-Path $dir 'Run.ini') -Encoding UTF8

        $scan = Test-RainmeterSkin -Path $dir
        $scan.Safe | Should Be $false
        $scan.RequiresTrust | Should Be $true
        @($scan.Findings | Where-Object { $_.Rule -eq 'external-command' }).Count | Should BeGreaterThan 0
        @($scan.Findings | Where-Object { $_.Rule -eq 'plugin-execution' }).Count | Should BeGreaterThan 0
    }

    It 'resolves variables before deciding whether an action is safe' {
        $dir = Join-Path $TestDrive 'variable-skin'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        @'
[Variables]
Launch=["powershell.exe" "-NoProfile"]
[MeterRun]
Meter=String
LeftMouseUpAction=#Launch#
'@ | Set-Content -LiteralPath (Join-Path $dir 'Variable.ini') -Encoding UTF8

        $scan = Test-RainmeterSkin -Path $dir
        $scan.Safe | Should Be $false
        $scan.RequiresTrust | Should Be $true
    }

    It 'blocks Lua script files' {
        $dir = Join-Path $TestDrive 'lua-skin'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        @'
[MeasureScript]
Measure=Script
ScriptFile=exploit.lua
'@ | Set-Content -LiteralPath (Join-Path $dir 'Lua.ini') -Encoding UTF8

        $scan = Test-RainmeterSkin -Path $dir
        $scan.Safe | Should Be $false
        $scan.RequiresTrust | Should Be $true
    }
}

Describe 'Teshii Lively library and verification state' {
    It 'honors a custom WallpaperDir from Lively settings' {
        $custom = Join-Path $TestDrive 'custom-lively'
        New-Item -ItemType Directory -Force -Path $custom | Out-Null
        $settings = Join-Path $TestDrive 'LivelySettings.json'
        @{ WallpaperDir = $custom } | ConvertTo-Json | Set-Content -LiteralPath $settings -Encoding UTF8

        $lively = Get-LivelyInstall -SettingsPath $settings

        $lively.LibraryPath | Should Be (Join-Path $custom 'wallpapers')
        $lively.SettingsPath | Should Be $settings
    }

    It 'reads active wallpapers from WallpaperLayout.json' {
        $folder = Join-Path $TestDrive 'wallpapers\teshii-test'
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $layout = Join-Path $TestDrive 'WallpaperLayout.json'
        @(
            [ordered]@{
                LivelyScreen = [ordered]@{ Index = 1; DeviceName = '\\.\DISPLAY1' }
                LivelyInfoPath = (Join-Path $folder 'LivelyInfo.json')
            }
        ) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $layout -Encoding UTF8

        $state = Get-LivelyActiveWallpapers -LayoutPath $layout
        $state.Available | Should Be $true
        $state.Items.Count | Should Be 1
        $state.Items[0].Folder | Should Be $folder

        $wait = Wait-LivelyWallpaperApplied -LibraryPath $folder -LayoutPath $layout -TimeoutSeconds 1
        $wait.Applied | Should Be $true
    }

    It 'reports a timeout instead of assuming playback succeeded' {
        $layout = Join-Path $TestDrive 'empty-layout.json'
        '[]' | Set-Content -LiteralPath $layout -Encoding UTF8
        $folder = Join-Path $TestDrive 'missing-wallpaper'
        New-Item -ItemType Directory -Force -Path $folder | Out-Null

        $wait = Wait-LivelyWallpaperApplied -LibraryPath $folder -LayoutPath $layout -TimeoutSeconds 1
        $wait.Applied | Should Be $false
        $wait.Error | Should Not BeNullOrEmpty
    }
}

Describe 'Teshii widget pack import and trust' {
    function New-WidgetZip {
        param([string]$Path, [hashtable]$Entries)
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::Open($Path, 'Create')
        try {
            foreach ($name in $Entries.Keys) {
                $entry = $archive.CreateEntry($name)
                $writer = New-Object System.IO.StreamWriter($entry.Open())
                $writer.Write([string]$Entries[$name])
                $writer.Close()
            }
        } finally {
            $archive.Dispose()
        }
    }

    It 'imports a declarative pack transactionally and marks it safe' {
        $skins = Join-Path $TestDrive ('widgets-safe-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $skins | Out-Null
        $zip = Join-Path $TestDrive 'safe-pack.zip'
        New-WidgetZip -Path $zip -Entries ([ordered]@{
            'Skins/SafePack/SafePack.ini' = "[Meter]`nMeter=String`nText=hello"
        })

        $records = @(Import-TeshiiWidgetArchive -Archive $zip -SkinsRoot $skins)

        $records.Count | Should Be 1
        $records[0].trusted | Should Be $true
        $records[0].risk | Should Be 'Low'
        (Test-Path -LiteralPath (Join-Path $skins 'SafePack\SafePack.ini')) | Should Be $true
        $trust = Get-TeshiiWidgetPackTrust -Pack $records[0] -SkinsRoot $skins
        $trust.Allowed | Should Be $true
        $trust.Status | Should Be 'safe'
        @(Get-ChildItem -LiteralPath $skins -Force -Filter '.teshii-import-*').Count | Should Be 0
    }

    It 'leaves a command-bearing pack untrusted until its exact files are reviewed' {
        $skins = Join-Path $TestDrive ('widgets-command-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $skins | Out-Null
        $zip = Join-Path $TestDrive 'command-pack.zip'
        New-WidgetZip -Path $zip -Entries ([ordered]@{
            'Skins/CommandPack/CommandPack.ini' = "[MeterRun]`nMeter=String`nLeftMouseUpAction=[`"calc.exe`"]"
        })

        $records = @(Import-TeshiiWidgetArchive -Archive $zip -SkinsRoot $skins)
        $records.Count | Should Be 1
        $records[0].trusted | Should Be $false
        $records[0].risk | Should Be 'High'
        @($records[0].findings | Where-Object { $_.Rule -eq 'external-command' }).Count | Should Be 1

        $blocked = Get-TeshiiWidgetPackTrust -Pack $records[0] -SkinsRoot $skins
        $blocked.Allowed | Should Be $false
        $blocked.Status | Should Be 'untrusted'

        $records[0].trusted = $true
        $records[0].trustHash = Get-TeshiiDirectoryHash -Path (Join-Path $skins 'CommandPack')
        $allowed = Get-TeshiiWidgetPackTrust -Pack $records[0] -SkinsRoot $skins
        $allowed.Allowed | Should Be $true
        $allowed.Status | Should Be 'trusted'

        Add-Content -LiteralPath (Join-Path $skins 'CommandPack\CommandPack.ini') -Value '; changed after review'
        $changed = Get-TeshiiWidgetPackTrust -Pack $records[0] -SkinsRoot $skins
        $changed.Allowed | Should Be $false
        $changed.Status | Should Be 'changed'
    }

    It 'rejects an archive with executable content before publishing any folder' {
        $skins = Join-Path $TestDrive ('widgets-bad-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $skins | Out-Null
        $zip = Join-Path $TestDrive 'bad-pack.zip'
        New-WidgetZip -Path $zip -Entries ([ordered]@{
            'Skins/Good/Good.ini' = '[Meter]'
            'Skins/Good/run.exe' = 'MZ'
        })

        { Import-TeshiiWidgetArchive -Archive $zip -SkinsRoot $skins } | Should Throw

        @(Get-ChildItem -LiteralPath $skins -Force).Count | Should Be 0
    }

    It 'copies an external folder into the skin root and registers the nested ini' {
        $skins = Join-Path $TestDrive ('widgets-folder-' + [guid]::NewGuid().ToString('N'))
        $source = Join-Path $TestDrive 'MyWidgetFolder'
        New-Item -ItemType Directory -Force -Path (Join-Path $source 'Widget') | Out-Null
        Set-Content -LiteralPath (Join-Path $source 'Widget\Widget.ini') -Value "[Meter]`nMeter=String"

        $records = @(Import-TeshiiWidgetFolder -Source $source -SkinsRoot $skins)

        $records.Count | Should Be 1
        $records[0].folder | Should Be 'MyWidgetFolder\Widget'
        $records[0].installFolder | Should Be 'MyWidgetFolder'
        (Test-Path -LiteralPath (Join-Path $skins 'MyWidgetFolder\Widget\Widget.ini')) | Should Be $true
    }

    It 'registers an existing skin folder in place without claiming ownership' {
        $skins = Join-Path $TestDrive ('widgets-inplace-' + [guid]::NewGuid().ToString('N'))
        $source = Join-Path $skins 'Existing'
        New-Item -ItemType Directory -Force -Path $source | Out-Null
        Set-Content -LiteralPath (Join-Path $source 'Existing.ini') -Value "[Meter]`nMeter=String"

        $records = @(Import-TeshiiWidgetFolder -Source $source -SkinsRoot $skins)

        $records.Count | Should Be 1
        $records[0].installFolder | Should Be ''
        $records[0].folder | Should Be 'Existing'
    }

    It 'never overwrites an existing pack folder on a second import' {
        $skins = Join-Path $TestDrive ('widgets-collision-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $skins | Out-Null
        $zip = Join-Path $TestDrive 'repeat-pack.zip'
        New-WidgetZip -Path $zip -Entries ([ordered]@{ 'Skins/SafePack/SafePack.ini' = '[Meter]' })

        $first = @(Import-TeshiiWidgetArchive -Archive $zip -SkinsRoot $skins)
        $second = @(Import-TeshiiWidgetArchive -Archive $zip -SkinsRoot $skins)

        $first[0].installFolder | Should Be 'SafePack'
        $second[0].installFolder | Should Be 'SafePack-2'
        (Test-Path -LiteralPath (Join-Path $skins 'SafePack\SafePack.ini')) | Should Be $true
        (Test-Path -LiteralPath (Join-Path $skins 'SafePack-2\SafePack.ini')) | Should Be $true
    }
}

Describe 'Teshii dependency detection' {
    It 'returns a structured Lively result' {
        $lively = Get-LivelyInstall
        $lively.PSObject.Properties.Name -contains 'Found' | Should Be $true
        if ($lively.Found) {
            (Test-Path -LiteralPath $lively.Exe) | Should Be $true
            $lively.LaunchTarget | Should Not BeNullOrEmpty
            $lively.LibraryPath | Should Not BeNullOrEmpty
        }
    }

    It 'returns a structured TranslucentTB result' {
        $ttb = Get-TranslucentTbInstall
        $ttb.PSObject.Properties.Name -contains 'Found' | Should Be $true
        if ($ttb.Found) {
            $ttb.LaunchTarget | Should Not BeNullOrEmpty
        }
    }
}
