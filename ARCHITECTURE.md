# ARCHITECTURE

Last updated: 2026-12-13  
Baseline: `6859e82` plus the native shell slice and stability fixes in this pass.

## 1. Two frontends, one product

The repository currently contains two cooperating implementations:

| Frontend | Status | Scope |
|---|---|---|
| PowerShell 5.1 + WPF (`Teshii Studio.ps1`) | Shipping compatibility layer | Wallpapers, video/car scenes, widgets, Rainmeter, cursors, crosshair, setup, legacy Start overlay. |
| C# WPF / .NET 10 (`Teshii.Studio.exe`) | Native shell preview | Real Start menu, shared theme engine, atomic settings, Studio overview/settings/diagnostics, global hotkey. |

Both use the same TESHIISAN black/crimson identity and the same per-user data root convention. The native shell does not delete, rename or migrate PowerShell user data. Until each native service passes parity tests, the PowerShell implementation remains the source of truth for that feature.

The native shell is a preview, not an installed replacement: `Setup.ps1` does not copy it, there is no installer artifact, and the Start menu still runs inside the Studio process.

## 2. PowerShell frontend

```text
setup.bat / Setup.ps1
  ├─ copies app scripts/assets into Documents\Teshii
  ├─ installs Rainmeter skins and starter assets
  ├─ backs up wallpaper/cursor state
  └─ creates shortcuts/startup entry

Teshii Studio.ps1 (WPF shell, single instance)
  ├─ Teshii.Storage.ps1       atomic settings/recovery, ZIP safety, dependency discovery,
  │                           Lively apply verification/rollback
  ├─ settings.json            studio preferences (atomic, .bak, recovery)
  ├─ widgets.json             widget visibility/options (atomic)
  ├─ widget-packs.json        imported pack list + review/trust hashes (atomic)
  ├─ crosshair.json           overlay settings/drawing (atomic)
  ├─ custom-cursor.json       user cursor strokes (atomic)
  ├─ last-applied.json        active wallpaper state (atomic, confirmed apply only)
  ├─ jobs                     Start-Job media/download workers + dispatcher poll
  ├─ Crosshair.ps1            separate click-through overlay process
  ├─ Build-VideoWallpaper.ps1 probe → FFmpeg loop → probe → Lively
  ├─ Build-CarWallpaper.ps1   procedural HTML scene → Lively
  ├─ Build-Cursors.ps1        built-in cursor schemes
  ├─ Build-CustomCursor.ps1   user drawing → .cur files
  └─ TeshiiStart.ps1          optional legacy Start-menu/search overlay
```

### Main data locations

| Data | Location |
|---|---|
| PowerShell app, settings, logs, generated cursor art | `%USERPROFILE%\Documents\Teshii` |
| Legacy wallpaper/catalog assets | `%USERPROFILE%\Documents\Mavuika` |
| Rainmeter skins/options | `%USERPROFILE%\Documents\Rainmeter\Skins\Mavuika` |
| Lively library | `%LOCALAPPDATA%\Lively Wallpaper\Library\wallpapers` |
| TranslucentTB settings | detected package `RoamingState\settings.json` |
| Temp media builds | `Documents\Teshii\Wallpapers\<id>` |
| Native settings | `%LOCALAPPDATA%\TESHIISAN\Data\studio-settings.json` |
| Native logs | `%LOCALAPPDATA%\TESHIISAN\Logs` |

The Mavuika folder name is a legacy compatibility path used by the installer, catalog and Rainmeter skins. It is intentionally retained so upgrades do not lose user data. Renaming/merging it is a migration task, not a cosmetic rename.

## 3. Native shell architecture (C# / .NET 10)

### Projects

| Project | Target | Responsibility |
|---|---|---|
| `Teshii.Core` | `net10.0` | Models, contracts, theme registry, MVVM helpers, path conventions. |
| `Teshii.Infrastructure` | `net10.0-windows` | Atomic settings store, real app catalog, launcher, environment probe, hotkey parsing/registration. |
| `Teshii.Shell.StartMenu` | `net10.0-windows` | Start menu window/view model, shell icon extraction, shared theme resources, DWM chrome, shared scrollbar style. |
| `Teshii.App` | `net10.0-windows`, `WinExe` | `Teshii.Studio.exe`: Studio shell, pages, single instance, hotkey lifetime, smoke mode. |
| `Teshii.Tests` | `net10.0-windows`, xUnit | Settings, themes, Start menu, catalog, hotkey, offscreen render. |

Dependency direction is one-way: `App → Infrastructure → Core` and `App → Shell.StartMenu → Core`. The shell library does not reference the Studio app.

### Runtime composition

```text
Teshii.Studio.exe
  App.OnStartup
    ├─ single-instance mutex (skipped for --smoke-test)
    ├─ ensure %LOCALAPPDATA%\TESHIISAN data/log directories
    ├─ AtomicJsonSettingsStore.LoadAsync
    │    ├─ valid main file
    │    ├─ corrupt main → quarantine, recover .bak
    │    └─ no file → defaults, no write
    ├─ ThemeRegistry.Get(settings.ThemeId)
    ├─ WindowsAppCatalog + ShellAppLauncher + CachingAppCatalog
    └─ MainWindow
         ├─ fixed sidebar (never scrolls)
         ├─ page ScrollViewer (independent)
         ├─ Overview / Start Menu / Appearance / Diagnostics
         ├─ RegisterHotKey on the window handle
         └─ owns StartMenuWindow
```

### Start menu flow

```text
hotkey / Open Start button
  → StartMenuWindow created lazily with active theme + saved settings
  → Show() / Activate() / focus search or list
  → WindowsAppCatalog.LoadAsync (cached for 2 minutes)
      ├─ enumerate per-user and all-user Start-menu Programs folders
      │    ├─ .lnk, .url, .appref-ms
      │    ├─ skip uninstall/readme/license/website noise
      │    ├─ real shell icon via SHGetFileInfo
      │    └─ category from first relative folder
      └─ powershell -NoProfile Get-StartApps
           └─ keep packaged AUMIDs containing '!'
  → deduplicate by display name, case-insensitive
  → in-memory search over name/category
  → launch selected entry
      ├─ shortcut: Process.Start(UseShellExecute=true)
      └─ packaged: explorer.exe shell:AppsFolder\<AUMID>
  → success hides the menu; failure shows the real error and stays open
```

The menu closes on deactivation and Escape, uses a real clock timer, and offers a Windows app-list fallback (`shell:AppsFolder`) with a visible error if Explorer refuses. Refresh bypasses the cache. No application rows are synthesized when discovery fails; the error is displayed.

### Theme engine

`ThemeDefinition` is a declarative token set: background, surface, raised surface, border, text, muted, accent, accent text, danger, font, corner radius, light/dark flag, animation flag and Start-menu defaults. `ThemeRegistry` defines 15 built-in themes; `WpfThemeResources.Apply` maps them to frozen brushes and metrics.

The Studio and Start menu consume the same resource keys. Applying a theme:

1. persists `ThemeId` atomically;
2. on failure, restores the previous id and does not apply the theme;
3. on success, updates application resources, the Start menu (if open), the Appearance page, the DWM title bar and the sidebar labels.

Tests assert unique ids, valid token formats, range checks and WCAG contrast for text/background and accent text/accent pairs.

### Settings schema and safety

`StudioSettings` contains `ThemeId`, a `StartMenuSettings` object (width, max height, row height, opacity, icons, categories, search-on-open, clock, hotkey) and an optional library root.

- `AtomicJsonSettingsStore` writes a temp file in the same directory, flushes, then replaces the main file while keeping the previous contents as `.bak`.
- A per-settings-path named mutex serializes cross-process writers.
- Corrupt or empty main files are quarantined as `*.corrupt-*`; the store recovers `.bak` and exposes `LastRecoveryWarning`.
- Values are normalized (ranges, known theme id, hotkey grammar, invalid library path) before save.
- A failed save is reported and the in-memory state is rolled back by the caller.

### Windows integration

- Hotkeys are parsed from an explicit grammar and registered with `RegisterHotKey`; Windows refusal is reported, never treated as success.
- Start menu uses `SHGetFileInfo` for real shell icons and destroys icon handles after converting them.
- DWM title-bar colouring is best-effort: dark mode works on Windows 10; caption/text/border colours require Windows 11 build 22000+.
- The Studio and Start menu use per-monitor-v2 DPI awareness via `app.manifest`, but only a single 100% monitor was verified.

### Lifetime

The Start menu is a `Window` owned by `MainWindow`. Hiding keeps it alive; settings changes discard and recreate it; closing the Studio calls `Shutdown()` on it. This is the main structural gap before the native shell can replace Explorer-adjacent components. A separate shell host, taskbar, dock and recovery journal are planned but not implemented.

## 4. PowerShell runtime flows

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
      → FFprobe source (duration, dimensions, audio, VFR)
      → progress/cancel files and owned FFmpeg child
      → probe hardware encoders; choose real encoder or software fallback
      → short clip: repeat + re-encode; normal clip: trim/blend/concat
      → write loop.tmp.mp4
      → FFprobe final output: H.264, even dimensions, duration
      → atomic publish to loop.mp4
      → duration-aware thumbnail with 0 s fallback
      → stage Lively library + LivelyInfo.json
      → detect Lively dynamically, start if needed
      → setwp, check exit code, retry once
      → confirm apply, write last-applied.json only after success
      → on failure, restore the previous wallpaper
  → dispatcher poll
      → confirm last-applied timestamp >= job start
      → update status/theme or report actionable failure
      → timeout after 45 minutes, stop owned job
```

### Widget pack import/download

```text
URL / local ZIP
  → download job (bounded, timeout) OR file picker
  → Expand-ZipSafe
      → entry name validation (traversal/absolute/ADS/reserved/duplicates)
      → entry count, size, ratio limits
      → executable/script extension block
      → isolated staging, then register packs
  → widgets.json / widget-packs.json atomic writes
  → command-bearing content remains untrusted until explicitly reviewed
```

## 5. Dependency discovery

`Teshii.Storage.ps1` is the PowerShell dependency locator:

- `Get-LivelyInstall` — per-user standalone, Program Files, uninstall registry, Store package + manifest app ID.
- `Get-RainmeterInstall` — Program Files / x86 / per-user installs.
- `Get-TranslucentTbInstall` — Store package settings path or standalone executable/settings.
- `Resolve-TeshiiTool` — trusted explicit paths, then PATH lookup for FFmpeg/FFprobe/yt-dlp.

Optional dependencies do not prevent startup. Missing Lively/Rainmeter/TranslucentTB disables only dependent controls and shows the reason. No hardcoded versioned package paths are used.

`WindowsEnvironmentProbe` mirrors this read-only inventory for the native Diagnostics page using documented folders, PATH and standard registry values. "Not detected" means not found in a standard location, not necessarily absent.

## 6. Security boundaries

- Imported Rainmeter/widget archives are untrusted data. They are validated before extraction, extracted only to staging, and code/plugin/script extensions are blocked or held for review.
- Static/video media is treated as data; the media builder never executes source content.
- Process invocation uses argument arrays and checks exit codes.
- Jobs are owned by the UI instance; closing the Studio stops only those jobs. TranslucentTB termination is scoped to the detected install.
- The native shell launches only catalog entries discovered from the current user's Start menu; packaged apps go through the shell's `AppsFolder` handler.
- Neither frontend requests administrator rights, modifies the bootloader, replaces Winlogon, or silently installs privileged changes.
- Diagnostics are collected locally and never uploaded.

Known gaps: no web-wallpaper sandbox verification, no signed theme packages, no restore journal for Windows appearance, no diagnostics redaction/rotation.

## 7. Migration stages and gates

| Stage | Work | Status |
|---|---|---|
| 0 | Stabilize PowerShell; extract UI-free storage/dependency layer; Pester/FFmpeg tests | `[DONE]` |
| 1 | Create .NET 10 solution; port storage/app-catalog contracts; xUnit tests | `[DONE]` |
| 2 | Native shell services: settings, theme registry, app launch, diagnostics | `[DONE for Start/theme slice]` |
| 3 | WPF shell + MVVM navigation; keep PowerShell launch available | `[IN PROGRESS]` (Studio/Start only) |
| 4 | Separate shell host, taskbar, dock, theme editor/store, recovery | `[TODO]` |
| 5 | Wallpaper/widget/cursor services behind parity tests | `[TODO]` |
| 6 | Installer/update/uninstall, CI, signing, clean-VM matrix | `[BLOCKED/TODO]` |

The PowerShell scripts remain the source of truth for every feature the native shell has not replaced. No feature is removed solely because the new shell lacks it.

## 8. Architecture debt

- The Start menu lifetime is tied to the Studio process; there is no shell host or tray lifecycle.
- No taskbar, dock, status bar, pinned-app model, monitor placement or running-window watcher.
- No theme editor, custom token persistence, `.teshii` package format, signing or store.
- No recovery journal/UI for shell state; only automatic settings recovery.
- `Teshii Studio.ps1` remains a large monolith (UI, orchestration, settings merge, jobs).
- Mixed `Teshii`/`Mavuika` names/paths are retained for compatibility.
- Some PowerShell checks and palette extraction still run on the UI thread.
- No provider interface, SQLite library, queue state machine or profile transaction layer yet.
- No installer for the native shell and no CI.

These are tracked in `TASK_STATUS.md`, `BUG_AUDIT.md`, `COMPATIBILITY.md` and `SHELL_ARCHITECTURE.md`.
