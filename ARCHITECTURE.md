# ARCHITECTURE

Last updated: 2026-12-12  
Baseline: `7ae2c46`

## 1. Current shipping architecture (PowerShell 5.1 + WPF)

The current product is a per-user PowerShell application that builds its WPF window in code. It is kept as the shipping frontend because it runs on the target Windows 10/11 machines and the host has no .NET SDK to build a C# replacement.

```text
setup.bat / Setup.ps1
  ├─ copies app scripts/assets into %USERPROFILE%\Documents\Teshii
  ├─ installs Rainmeter skins and starter assets
  ├─ backs up wallpaper/cursor state
  └─ creates shortcuts/startup entry

Teshii Studio.ps1 (WPF shell, single instance)
  ├─ Teshii.Storage.ps1       atomic settings/recovery, ZIP safety, dependency locator
  ├─ settings.json            studio preferences (atomic, .bak, recovery)
  ├─ widgets.json             widget visibility/options (atomic)
  ├─ widget-packs.json        imported pack list (atomic)
  ├─ crosshair.json           overlay settings/drawing (atomic)
  ├─ custom-cursor.json       user cursor strokes (atomic)
  ├─ last-applied.json        active wallpaper state (atomic, confirmed apply only)
  ├─ jobs                     Start-Job media/download workers + dispatcher poll
  ├─ Crosshair.ps1            separate click-through overlay process
  ├─ Build-VideoWallpaper.ps1 source probe → FFmpeg loop → probe → Lively
  ├─ Build-CarWallpaper.ps1   procedural HTML scene → Lively
  ├─ Build-Cursors.ps1        built-in cursor schemes
  ├─ Build-CustomCursor.ps1   user drawing → .cur files
  └─ TeshiiStart.ps1          optional Start-menu/search overlay
```

### Main data locations

| Data | Location |
|---|---|
| App, settings, logs, generated cursor art | `%USERPROFILE%\Documents\Teshii` |
| Legacy wallpaper/catalog assets | `%USERPROFILE%\Documents\Mavuika` |
| Rainmeter skins/options | `%USERPROFILE%\Documents\Rainmeter\Skins\Mavuika` |
| Lively library | `%LOCALAPPDATA%\Lively Wallpaper\Library\wallpapers` |
| TranslucentTB settings | detected package `RoamingState\settings.json` |
| Temp builds | `Documents\Teshii\Wallpapers\<id>` |

The Mavuika folder name is a legacy compatibility path used by the installer, catalog, and Rainmeter skins. It is intentionally retained for this milestone so an upgrade does not lose existing user data; renaming it is a migration task, not a cosmetic rename.

## 2. Key runtime flows

### Settings load/save

```text
read:  path → Read-JsonFileWithRecovery
         ├─ valid main file → use it
         ├─ invalid main → quarantine .corrupt-<timestamp>, try .bak
         └─ no valid file → defaults + startup warning
write: object → ConvertTo-Json → validate → Write-Utf8FileAtomic
         ├─ write .tmp on same volume
         ├─ replace main, keep previous as .bak
         └─ do not overwrite a good .bak when main is corrupt
```

### Video import/apply

```text
UI action
  → validate local path / video id
  → Start-Job Build-VideoWallpaper.ps1
      → FFprobe source (duration, dimensions, audio)
      → short clip: repeat + re-encode
        normal clip: split/trim/blend/concat crossfade
      → write loop.tmp.mp4
      → FFprobe final output: H.264, even dimensions, duration
      → atomic publish to loop.mp4
      → duration-aware thumbnail with 0 s fallback
      → stage Lively library + LivelyInfo.json
      → detect Lively dynamically, start if needed
      → setwp, check exit code, retry once
      → write last-applied.json only after success
  → dispatcher poll
      → confirm last-applied.appliedAt >= job start
      → update status/theme or report actionable failure
      → timeout after 45 minutes, stop owned job
```

### Widget pack import/download

```text
URL / local ZIP
  → download job (bounded, 5 min poll timeout) OR file picker
  → Expand-ZipSafe
      → entry name validation (traversal/absolute/ADS/reserved/duplicates)
      → entry count, size, ratio limits
      → executable/script extension block
      → isolated staging, then register packs
  → widgets.json / widget-packs.json atomic writes
```

## 3. Dependency discovery and optional components

`Teshii.Storage.ps1` is the single dependency locator:

- `Get-LivelyInstall` — per-user standalone, Program Files, uninstall registry, Store package + manifest app ID.
- `Get-RainmeterInstall` — Program Files / x86 / per-user installs.
- `Get-TranslucentTbInstall` — Store package settings path or standalone executable/settings.
- `Resolve-TeshiiTool` — trusted explicit paths, then PATH lookup for FFmpeg/FFprobe/yt-dlp.

Optional dependencies do not prevent startup. Missing Lively/Rainmeter/TranslucentTB disables only the dependent controls and shows the reason. No hardcoded versioned package paths are written.

## 4. Security boundaries

- Imported Rainmeter/widget archives are untrusted data. They are validated before extraction, extracted only to staging, and code/plugin/script extensions are blocked by default until a trust model exists.
- Static/video media is treated as data; the media builder never executes source content.
- Process invocation uses argument arrays for the rewritten media paths and checks exit codes.
- Jobs are owned by the UI instance; close stops/removes only those jobs. TranslucentTB termination is scoped to the detected install.
- The app does not request administrator rights.

Known gaps: no HTML/web-wallpaper sandbox verification, no signed manifests/update verification, no diagnostics redaction/rotation, no restoration journal for Windows appearance. These are recorded in `BUG_AUDIT.md`.

## 5. Why the C# WPF migration is staged

Decision: keep the PowerShell implementation as the compatibility layer. Do not start a second permanent frontend.

Reasons:

1. No .NET SDK is installed on the host (`dotnet --list-sdks` is empty; runtimes include WindowsDesktop 10.0.8).
2. The existing app has real user data and verified apply/restore behavior that must be preserved.
3. The task explicitly permits a staged migration and forbids a rewrite before the stability gate.
4. Most of the P0 value (storage safety, media validation, dependency discovery, archive security) is now in a UI-free library that can be ported/tested independently.

### Target layout

```text
src/Teshii.App/             WPF views, view models, controls, themes
src/Teshii.Core/            models, contracts, configuration, feature flags
src/Teshii.Infrastructure/  atomic storage, dependency locator, diagnostics, process runner
src/Teshii.Providers/       real permitted catalog/source adapters
src/Teshii.Wallpapers/      static/live engine + monitor integration
src/Teshii.Media/           FFmpeg/FFprobe probe, conversion, thumbnails
src/Teshii.Downloads/       persistent queue and verification
src/Teshii.Windows/         cursors, taskbar, accent, Start integration
src/Teshii.Widgets/         Rainmeter integration/layout
src/Teshii.Crosshair/       overlay process
tests/Teshii.*.Tests/       xUnit tests
```

### Stages and gates

| Stage | Work | Gate |
|---|---|---|
| 0 (current) | Stabilize PowerShell; extract UI-free storage/dependency layer; add Pester/FFmpeg tests | P0 fixes verified; no data loss; smoke launch passes |
| 1 | Install .NET 10 SDK; create solution skeleton; port storage/dependency/probe contracts with tests | `dotnet build`/`dotnet test` pass; contracts match PowerShell behavior |
| 2 | Core services: settings store, library repository, media probe, process runner, engine adapter | Services testable without WPF; parity fixtures pass |
| 3 | WPF shell + MVVM navigation; keep PowerShell launch available as fallback | Every page action wired to a real service; no dead controls |
| 4 | Providers, download queue, SQLite library, profiles | Offline starter library + one permitted external source work end-to-end |
| 5 | Installer/update/uninstall, CI, signing, release | Clean install/upgrade/restore evidence; no unresolved P0 |

The PowerShell scripts remain the source of truth until each replacement service passes parity tests. No feature is removed solely because the new shell does not have it yet.

## 6. Architecture debt

- `Teshii Studio.ps1` remains a large monolith (UI, orchestration, settings merge, jobs).
- Mixed `Teshii` and `Mavuika` names/paths are retained for compatibility.
- Some dependency checks and palette extraction still run on the UI thread.
- No provider interface, SQLite store, queue state machine, or profile transaction layer yet.
- No restoration journal for Windows appearance changes.

These are tracked in `TASK_STATUS.md` and `BUG_AUDIT.md`; they are not presented as completed.
