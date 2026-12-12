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

Describe 'Teshii dependency detection' {
    It 'returns a structured Lively result' {
        $lively = Get-LivelyInstall
        $lively.PSObject.Properties.Name -contains 'Found' | Should Be $true
        if ($lively.Found) {
            (Test-Path -LiteralPath $lively.Exe) | Should Be $true
            $lively.LaunchTarget | Should Not BeNullOrEmpty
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
