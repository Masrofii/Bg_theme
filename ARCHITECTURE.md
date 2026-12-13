# ARCHITECTURE

Last updated: 2026-12-13  
Baseline: `e8918de` plus the Tauri/React Studio 2.0 frontend in `studio/`.

## 1. Three frontends, one product

The repository currently contains three cooperating implementations:

| Frontend | Status | Scope |
|---|---|---|
| PowerShell 5.1 + WPF (`Teshii Studio.ps1`) | Shipping compatibility layer | Wallpapers, video/car scenes, widgets, Rainmeter, cursors, crosshair, setup, legacy Start overlay. |
| C# WPF / .NET 10 (`Teshii.Studio.exe`) | Native shell preview | Real Start menu, shared theme engine, atomic settings, Studio overview/settings/diagnostics, global hotkey. |
| Tauri 2 + React (`studio/`) | New UI track | 14-screen Obsidian Fluent suite over a headless PowerShell API: wallpapers, themes, taskbar, Start, widgets, cursors, crosshair, profiles, downloads, diagnostics. |

All three use the same TESHIISAN identity and the per-user data root `Documents\Teshii`. The Tauri frontend does not delete, rename or migrate existing data, and it calls the same engine scripts the WPF app uses. Until each native service passes parity tests, the PowerShell implementation remains the source of truth for that feature.

The Tauri app is buildable and runnable, but it is not installed by `Setup.ps1`; the WPF customizer remains the fallback.

## 2. PowerShell frontend

```text
setup.bat / Setup.ps1
  â”œâ”€ copies app scripts/assets into Documents\Teshii
  â”œâ”€ installs Rainmeter skins and starter assets
  â”œâ”€ backs up wallpaper/cursor state
  â””â”€ creates shortcuts/startup entry

Teshii Studio.ps1 (WPF shell, single instance)
  â”œâ”€ Teshii.Storage.ps1       atomic settings/recovery, ZIP safety, dependency discovery,
  â”‚                           Lively apply verification/rollback
  â”œâ”€ settings.json            studio preferences (atomic, .bak, recovery)
  â”œâ”€ widgets.json             widget visibility/options (atomic)
  â”œâ”€ widget-packs.json        imported pack list + review/trust hashes (atomic)
  â”œâ”€ crosshair.json           overlay settings/drawing (atomic)
  â”œâ”€ custom-cursor.json       user cursor strokes (atomic)
  â”œâ”€ last-applied.json        active wallpaper state (atomic, confirmed apply only)
  â”œâ”€ jobs                     Start-Job media/download workers + dispatcher poll
  â”œâ”€ Crosshair.ps1            separate click-through overlay process
  â”œâ”€ Build-VideoWallpaper.ps1 probe â†’ FFmpeg loop â†’ probe â†’ Lively
  â”œâ”€ Build-CarWallpaper.ps1   procedural HTML scene â†’ Lively
  â”œâ”€ Build-Cursors.ps1        built-in cursor schemes
  â”œâ”€ Build-CustomCursor.ps1   user drawing â†’ .cur files
  â””â”€ TeshiiStart.ps1          optional legacy Start-menu/search overlay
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

Dependency direction is one-way: `App â†’ Infrastructure â†’ Core` and `App â†’ Shell.StartMenu â†’ Core`. The shell library does not reference the Studio app.

### Runtime composition

```text
Teshii.Studio.exe
  App.OnStartup
    â”œâ”€ single-instance mutex (skipped for --smoke-test)
    â”œâ”€ ensure %LOCALAPPDATA%\TESHIISAN data/log directories
    â”œâ”€ AtomicJsonSettingsStore.LoadAsync
    â”‚    â”œâ”€ valid main file
    â”‚    â”œâ”€ corrupt main â†’ quarantine, recover .bak
    â”‚    â””â”€ no file â†’ defaults, no write
    â”œâ”€ ThemeRegistry.Get(settings.ThemeId)
    â”œâ”€ WindowsAppCatalog + ShellAppLauncher + CachingAppCatalog
    â””â”€ MainWindow
         â”œâ”€ fixed sidebar (never scrolls)
         â”œâ”€ page ScrollViewer (independent)
         â”œâ”€ Overview / Start Menu / Appearance / Diagnostics
         â”œâ”€ RegisterHotKey on the window handle
         â””â”€ owns StartMenuWindow
```

### Start menu flow

```text
hotkey / Open Start button
  â†’ StartMenuWindow created lazily with active theme + saved settings
  â†’ Show() / Activate() / focus search or list
  â†’ WindowsAppCatalog.LoadAsync (cached for 2 minutes)
      â”œâ”€ enumerate per-user and all-user Start-menu Programs folders
      â”‚    â”œâ”€ .lnk, .url, .appref-ms
      â”‚    â”œâ”€ skip uninstall/readme/license/website noise
      â”‚    â”œâ”€ real shell icon via SHGetFileInfo
      â”‚    â””â”€ category from first relative folder
      â””â”€ powershell -NoProfile Get-StartApps
           â””â”€ keep packaged AUMIDs containing '!'
  â†’ deduplicate by display name, case-insensitive
  â†’ in-memory search over name/category
  â†’ launch selected entry
      â”œâ”€ shortcut: Process.Start(UseShellExecute=true)
      â””â”€ packaged: explorer.exe shell:AppsFolder\<AUMID>
  â†’ success hides the menu; failure shows the real error and stays open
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

## 4. Teshii Studio 2.0 (Tauri + React)

`studio/` is the third frontend. It renders the 14-screen Obsidian Fluent design in WebView2 and
performs every Windows change through the same local engine the WPF app uses.

```text
React 19 + TypeScript + Tailwind + Motion (HashRouter)
  â”œâ”€ shell: TitleBar Â· Sidebar Â· CommandPalette Â· ToastViewport Â· WindowResizeEdges
  â”œâ”€ 14 routes under src/pages, shared kit under src/components
  â””â”€ src/lib/bridge.ts
       â”œâ”€ browser â†’ POST /api/action â†’ Vite middleware â†’ powershell -File backend/Teshii.Api.ps1
       â””â”€ desktop â†’ invoke("studio_action")
                      â””â”€ Rust spawns powershell.exe ... Teshii.Api.ps1 -Action <name>
                           â””â”€ stdout envelope: { ok, data, error, detail, warnings }
```

- `Teshii.Api.ps1` is a one-action-per-process dispatcher. Modules in `backend/lib/` are dot-sourced
  in order; the payload arrives as JSON on stdin and `$script:Payload`. Only the envelope is written
  to stdout, so the host can parse one object.
- The browser middleware and the Rust command produce an identical contract. There is no mock data
  path: if the engine fails, the UI shows the error and keeps the previous state.
- Media is served by `convertFileSrc` (asset protocol) in the desktop app and by `/api/file` in the
  browser. Asset scopes cover `$DOCUMENT/Teshii/**`, the Rainmeter skin tree, the Lively library and
  bundled samples under `$RESOURCE/resources/samples/**`.
- The window is undecorated. Dragging uses `data-tauri-drag-region`; resizing uses eight invisible
  edge/corner targets that call `getCurrentWindow().startResizeDragging()`.
- The Rust `studio_action` command runs PowerShell with `CREATE_NO_WINDOW`, pipes JSON to stdin,
  reads stdout/stderr on separate threads, enforces a 240 s timeout and rejects non-JSON output.
  It locates `Teshii.Api.ps1` in the bundled resource directory (release) or the source tree (dev)
  and passes `TESHII_SAMPLE_DIR` for the sample-scene resource root.
- Packaging: `scripts/prepare-bundle.mjs` copies `backend/` and `resources/samples/` into
  `src-tauri/resources/` before `npm run build`; Tauri bundles them as resources and produces an NSIS
  per-user installer. The release binary and installer are not signed.
- The new frontend is additive: `Teshii Studio.ps1` (WPF) and the native C# Start-menu shell are
  untouched fallbacks, and no existing user data is migrated or deleted.

## 5. PowerShell runtime flows

### Settings load/save

```text
read:  path â†’ Read-JsonFileWithRecovery
         â”œâ”€ valid main file â†’ use it
         â”œâ”€ invalid main â†’ quarantine .corrupt-<timestamp>, try .bak
         â””â”€ no valid file â†’ defaults + startup warning
write: object â†’ ConvertTo-Json â†’ validate â†’ Write-Utf8FileAtomic
         â”œâ”€ write .tmp on same volume
         â”œâ”€ replace main, keep previous as .bak
         â””â”€ do not overwrite a good .bak when main is corrupt
```

### Video import/apply

```text
UI action
  â†’ validate local path / video id
  â†’ Start-Job Build-VideoWallpaper.ps1
      â†’ FFprobe source (duration, dimensions, audio, VFR)
      â†’ progress/cancel files and owned FFmpeg child
      â†’ probe hardware encoders; choose real encoder or software fallback
      â†’ short clip: repeat + re-encode; normal clip: trim/blend/concat
      â†’ write loop.tmp.mp4
      â†’ FFprobe final output: H.264, even dimensions, duration
      â†’ atomic publish to loop.mp4
      â†’ duration-aware thumbnail with 0 s fallback
      â†’ stage Lively library + LivelyInfo.json
      â†’ detect Lively dynamically, start if needed
      â†’ setwp, check exit code, retry once
      â†’ confirm apply, write last-applied.json only after success
      â†’ on failure, restore the previous wallpaper
  â†’ dispatcher poll
      â†’ confirm last-applied timestamp >= job start
      â†’ update status/theme or report actionable failure
      â†’ timeout after 45 minutes, stop owned job
```

### Widget pack import/download

```text
URL / local ZIP
  â†’ download job (bounded, timeout) OR file picker
  â†’ Expand-ZipSafe
      â†’ entry name validation (traversal/absolute/ADS/reserved/duplicates)
      â†’ entry count, size, ratio limits
      â†’ executable/script extension block
      â†’ isolated staging, then register packs
  â†’ widgets.json / widget-packs.json atomic writes
  â†’ command-bearing content remains untrusted until explicitly reviewed
```

## 6. Dependency discovery

`Teshii.Storage.ps1` is the PowerShell dependency locator:

- `Get-LivelyInstall` â€” per-user standalone, Program Files, uninstall registry, Store package + manifest app ID.
- `Get-RainmeterInstall` â€” Program Files / x86 / per-user installs.
- `Get-TranslucentTbInstall` â€” Store package settings path or standalone executable/settings.
- `Resolve-TeshiiTool` â€” trusted explicit paths, then PATH lookup for FFmpeg/FFprobe/yt-dlp.

Optional dependencies do not prevent startup. Missing Lively/Rainmeter/TranslucentTB disables only dependent controls and shows the reason. No hardcoded versioned package paths are used.

`WindowsEnvironmentProbe` mirrors this read-only inventory for the native Diagnostics page using documented folders, PATH and standard registry values. "Not detected" means not found in a standard location, not necessarily absent.

## 7. Security boundaries

- Imported Rainmeter/widget archives are untrusted data. They are validated before extraction, extracted only to staging, and code/plugin/script extensions are blocked or held for review.
- Static/video media is treated as data; the media builder never executes source content.
- Process invocation uses argument arrays and checks exit codes.
- Jobs are owned by the UI instance; closing the Studio stops only those jobs. TranslucentTB termination is scoped to the detected install.
- The native shell launches only catalog entries discovered from the current user's Start menu; packaged apps go through the shell's `AppsFolder` handler.
- Neither frontend requests administrator rights, modifies the bootloader, replaces Winlogon, or silently installs privileged changes.
- Diagnostics are collected locally and never uploaded.

Known gaps: no web-wallpaper sandbox verification, no signed theme packages, no restore journal for Windows appearance, no diagnostics redaction/rotation.

## 8. Migration stages and gates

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

## 9. Architecture debt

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
