# TEST_REPORT

Date: 2026-12-12  
Host: Windows 10 Pro 10.0.19045, PowerShell 5.1.19041.6456, x64  
Baseline: `7ae2c46`  
Working tree: local milestone-1 changes (not pushed)

## Commands and results

### 1. Parser + Pester suite

```powershell
Set-Location C:\Users\Administrator\Documents\Teshii
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

Actual result:

```text
PARSE OK   Build-CarWallpaper.ps1
PARSE OK   Build-Cursors.ps1
PARSE OK   Build-CustomCursor.ps1
PARSE OK   Build-VideoWallpaper.ps1
PARSE OK   Crosshair.ps1
PARSE OK   Setup.ps1
PARSE OK   Teshii Studio.ps1
PARSE OK   Teshii.Storage.ps1
PARSE OK   TeshiiStart.ps1
PARSE OK   Run-Tests.ps1
PARSE OK   Storage.Tests.ps1
PARSE OK   VideoBuilder.Tests.ps1

Describing Teshii settings persistence
 [+] writes valid JSON and keeps the previous file as a backup
 [+] recovers the backup when the main file is corrupt
 [+] does not overwrite a good backup with a corrupt main file
 [+] refuses to write an empty document
Describing Teshii archive validation
 [+] accepts normal nested paths
 [+] rejects traversal, absolute paths, drives and alternate streams
 [+] rejects reserved Windows device names and trailing dots
 [+] extracts a normal archive
 [+] rejects traversal entries before extraction
 [+] rejects executable content inside widget archives
 [+] enforces the entry-count limit
Describing Teshii dependency detection
 [+] returns a structured Lively result
 [+] returns a structured TranslucentTB result
Describing Video wallpaper builder
 [+] builds a valid H.264 loop from a clip shorter than two seconds
 [+] builds a valid loop from a normal clip without audio
 [+] fails visibly for a corrupt source and leaves no published loop

Tests completed in 6.26s
Passed: 16 Failed: 0 Skipped: 0 Pending: 0 Inconclusive: 0
RESULT PASS (12 scripts parsed)
```

### 2. WPF smoke launch

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File '.\Teshii Studio.ps1' -Test
```

Actual result:

```text
EXIT=0
test ok
```

`-Test` skips the single-instance mutex so the smoke test is not affected by an already-running Studio.

### 3. Manual video-builder checks

The suite already covers these; the same fixtures were also run directly with `-NoApply` against temporary work/library roots:

| Fixture | Source | Result |
|---|---|---|
| 1.4 s 640×360 with AAC | `testsrc2` + sine | 4.0 s H.264/AAC loop; source hash unchanged |
| 6 s 1280×720 no audio | `testsrc2` | 5.2 s H.264 loop; no audio stream |
| 3.2 s 360×640 with AAC | `testsrc2` + sine | 2.4 s H.264/AAC portrait loop |
| corrupt 200-byte `.mp4` | synthetic bytes | FFprobe error, no published loop, exit 1 |

### 4. Dependency discovery

Executed against the host:

```text
lively found=True  exe=C:\Users\Administrator\AppData\Local\Programs\Lively Wallpaper\Lively.exe  version=2.2.1.0
ttb found=True     kind=store  settings=%LOCALAPPDATA%\Packages\28017CharlesMilette.TranslucentTB_v826wp6bftszj\RoamingState\settings.json
rainmeter found=True  exe=C:\Program Files\Rainmeter\Rainmeter.exe
```

### 5. Archive safety spot check

```text
good zip extracted under staged folder: True
'../escape.txt' blocked: Unsafe archive entry '../escape.txt': parent-directory traversal.
'Skins/Evil/run.exe' blocked: Archive contains executable or script content ... 
entry-count limit enforced by Pester test
```

## Environment limitations / not run

| Item | Status | Reason |
|---|---|---|
| PSScriptAnalyzer | NOT RUN | Module not installed. `Install-Module PSScriptAnalyzer` requires an approved package source/network action. AST parsing was used instead. |
| .NET SDK/build | NOT RUN | `dotnet --list-sdks` is empty; only runtimes are installed. No C# project exists yet. |
| Inno Setup artifact | NOT RUN | `iscc` is not installed. |
| Real Lively apply/restore | NOT RUN this slice | The media builder was exercised with `-NoApply`; changing the live desktop was intentionally avoided during automated tests. |
| Store Lively | NOT VERIFIED | Host uses standalone 2.2.1.0. Store detection is implemented and unit-shape checked, not live-applied. |
| Multi-monitor / mixed DPI | NOT RUN | Single-host environment. |
| Standard user / non-ASCII username / long paths | NOT RUN | Current profile is `Administrator`; no alternate account or path fixture executed. |
| Setup clean install / upgrade / uninstall | NOT RUN | Requires a disposable VM/user profile and installer work. Copied-file list was corrected and parser-checked only. |
| GitHub Actions | NOT RUN | No workflow added; no push authorization. |
| Release/tag/publish | NOT RUN | Explicitly out of scope without approval. |

## Notes

- The suite uses only synthetic fixtures; no private user media or personal settings are read by tests.
- Test artifacts were written under Pester `$TestDrive` or `%TEMP%\opencode\teshii-*`.
- The WPF smoke test does not exercise every page; page-level UI automation remains `[TODO]`.
- `TASK_STATUS.md` and `BUG_AUDIT.md` list the remaining P0/P1 gaps.
