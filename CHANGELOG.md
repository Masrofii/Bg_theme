# Changelog

All notable changes to this repository are recorded here. This project does not yet have a published release; entries under **Unreleased** describe local work in the current `main` push. No tag or release was created.

## [Unreleased] — 2026-12-13

### Added — Teshii Studio 2.0 (`studio/`)

- Tauri 2 desktop shell with a React 19 + TypeScript + Tailwind + Motion interface implementing all 14
  Stitch screens (Home, Discover, Wallpaper Library, Theme, Taskbar, Start, Widgets, Cursor,
  Crosshair, Marketplace, Profiles, Downloads, Settings, Setup).
- Headless PowerShell API (`studio/backend/Teshii.Api.ps1`) with 35 JSON actions and modular
  implementations under `backend/lib/`; the browser dev shell and the packaged app call the exact
  same engine.
- Rust `studio_action` command with `CREATE_NO_WINDOW`, stdin JSON payload, 240 s timeout, stdout
  envelope parsing and bundled-resource discovery (`resources/backend`, `TESHII_SAMPLE_DIR`).
- Undecorated window with custom title bar, eight `startResizeDragging` hit targets, collapsible
  sidebar, command palette, toasts, loading/error/empty/disabled states, reduced-motion transitions
  and bundled fonts/icons.
- Six real sample wallpaper scenes under `studio/resources/samples`, installed to
  `Wallpapers\Samples` and labelled `SAMPLE`.
- NSIS per-user installer (`Teshii Studio_2.0.0_x64-setup.exe`, 10.1 MiB) with bundled backend and
  samples, app icon set, asset-protocol scopes and capability set.
- Playwright capture (`scripts/capture.mjs`) and pixel comparison (`scripts/compare-visual.mjs`)
  against the Stitch reference renders, plus `scripts/prepare-bundle.mjs` and `scripts/make-icon.ps1`.
- `design/stitch/README.md` documenting the authoritative Stitch sources, renders and diff workflow.

### Fixed — Teshii Studio 2.0

- Sidebar density now matches the Stitch navigation (34 px rows, 18 px icons, 11 px group labels).
- Home's instant-switch strip labels bundled sample scenes with a `SAMPLE` chip.
- The installed NSIS package was verified end to end on the host: silent per-user install, bundled
  backend and samples, live Home data, maximize/restore/resize, and a UI smoke suite (14 routes,
  command palette, sample reinstall, no console errors).
- `open_target` treated `C:\...` as a URI scheme; drive-letter paths are now resolved as files and
  missing programs report a clear error instead of a raw .NET exception.
- `favicon.ico` 404 in dev mode; the window icon is now linked as `/favicon.png`.
- The installed app failed at startup with "drive is null": Tauri returns a `\\?\` verbatim resource
  path that PowerShell 5.1 cannot split. The path is now simplified before `-File` and
  `TESHII_SAMPLE_DIR`, and release builds prefer their bundled samples over a dev checkout.
- `SystemParametersInfoW` (Unicode entry point), Lively layout-folder verification, TTB JSON brace
  corruption, TTB Store relaunch through `explorer.exe`, profile count and double-converted `dot`
  colour were fixed during this pass.

- `Teshii.slnx` and a .NET 10 WPF solution:
  - `Teshii.Core` — app/theme/settings models, contracts, theme registry, MVVM helpers.
  - `Teshii.Infrastructure` — atomic settings store, real Windows app catalog/launcher, environment probe, hotkey parsing/registration.
  - `Teshii.Shell.StartMenu` — real Start menu window, view model, shell icon extraction, shared theme resources, DWM chrome, themed scrollbars.
  - `Teshii.App` — `Teshii.Studio.exe` native Studio shell with Overview, Start Menu, Appearance and Diagnostics pages.
- Native Start menu backed by real `.lnk`/`.url`/`.appref-ms` discovery and packaged apps from `Get-StartApps`; search, keyboard navigation, clock, refresh, real icons, launch-error reporting and a Windows app-list fallback.
- Shared declarative theme engine with 15 built-in themes, live apply, contrast validation and atomic persistence.
- Global Start-menu hotkey with explicit grammar, Windows conflict reporting and previous-shortcut restoration.
- Native Studio single-instance activation, dark/DWM title-bar integration, diagnostics inventory and legacy PowerShell studio launcher.
- xUnit suite: settings/recovery/concurrency, theme tokens/contrast, Start menu filtering/launch/failure, catalog uniqueness, real shortcut launch, hotkey grammar, real offscreen Start-menu render.
- `SHELL_ARCHITECTURE.md` and `COMPATIBILITY.md`; refreshed `TASK_STATUS.md`, `ARCHITECTURE.md`, `TEST_REPORT.md`, `BUG_AUDIT.md`.

### Changed — PowerShell stability work in this push

- `Build-VideoWallpaper.ps1`: FFmpeg progress JSON, cancellation flag/child cleanup, hardware encoder probing and software fallback, quality presets, broad media matrix, verified publish/apply and previous-wallpaper rollback.
- `Build-CarWallpaper.ps1`: detected Lively library, content-addressed scene folders, dynamic metadata, verified apply and honest attribution.
- `Teshii.Storage.ps1`: transactional ZIP extraction, pack review/trust hashes, verified Lively apply/rollback, recovery-safe writes, dynamic dependency discovery, disposal/analyzer fixes.
- `Teshii Studio.ps1`, `TeshiiStart.ps1`, `Setup.ps1`: dynamic Rainmeter/Lively paths, Store-aware Lively launch kind, analyzer-safe variable names, storage bootstrap.
- `.gitignore`: excludes .NET `bin/`, `obj/`, `.vs/`, test results and user files.

### Fixed

- `Expand-ZipSafe` disposed the PowerShell `$input` automatic variable instead of the entry stream, breaking all archive extraction; now disposes `$sourceStream`.
- Theme accent contrast, default white WPF scrollbars and unthemed title bar in the native windows.
- Stale Start-menu catalog on explicit refresh; now invalidates the cache.
- Hotkey registration failure could leave the setting applied; the previous shortcut is restored and the save is rejected.

### Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
dotnet build Teshii.slnx -v minimal
dotnet test tests\Teshii.Tests\Teshii.Tests.csproj -v minimal
```

Actual results: 48/48 Pester tests passed (14 scripts parsed); .NET build 0 warnings/0 errors; 29/29 xUnit tests passed; Studio smoke exit 0; Start menu rendered 311 real apps. PSScriptAnalyzer: 0 errors, 336 warnings.

### Known limitations

- Start menu lifetime is tied to the Studio process; no separate shell host, taskbar, dock, theme editor/store, recovery UI or monitor-aware placement yet.
- Native shell is a framework-dependent development preview; Setup.ps1 installs only the PowerShell product.
- No installer (`iscc` unavailable), CI, signing, or multi-monitor/DPI/standard-user/clean-VM matrix.
- Live Lively apply/restore was not re-run in this pass.
- No tag or release was created.

## [Unreleased] — 2026-12-12

### Added

- `Teshii.Storage.ps1`: UI-free atomic JSON/text persistence, corrupt-file quarantine and backup recovery, safe ZIP extraction, and dynamic Lively/Rainmeter/TranslucentTB discovery.
- Pester regression suite under `tests/`:
  - `Storage.Tests.ps1` — persistence, recovery, backup preservation, archive path validation, executable blocking, entry limits, dependency result shape.
  - `VideoBuilder.Tests.ps1` — short/portrait/silent/corrupt video fixtures, H.264 output assertions, original-file hash check.
  - `Run-Tests.ps1` — parses all PowerShell scripts and runs the suite.
- `TASK_STATUS.md`, `BUG_AUDIT.md`, `ARCHITECTURE.md`, and `TEST_REPORT.md`.

### Changed

- `Build-VideoWallpaper.ps1` rewritten around FFprobe validation:
  - probe source and final output;
  - repeat and re-encode clips shorter than 2 seconds;
  - never copy an incompatible source into `loop.mp4`;
  - reject non-H.264/odd-dimension/invalid output;
  - atomic temp-file publish;
  - duration-aware thumbnails with 0 s fallback;
  - dynamic Lively detection, `setwp` exit-code check, and `last-applied.json` only after success.
- `Build-CarWallpaper.ps1` now stages/validates the scene, uses dynamic Lively detection, checks `setwp`, and writes metadata atomically.
- `Teshii Studio.ps1`:
  - single-instance mutex/second-instance activation;
  - atomic settings/widget/crosshair/custom-cursor/notes/palette writes;
  - corrupt JSON recovery warnings;
  - background widget-pack download with timeout and real completion status;
  - scoped TranslucentTB detection/stop and dynamic Lively/Rainmeter commands;
  - job timeout, `last-applied` confirmation, owned-job cleanup on close;
  - safer crosshair save that cannot blank a saved drawing;
  - actionable status messages for widget layout/load failures.
- `Crosshair.ps1` reads config through the shared recovery helper and logs unreadable files instead of silently defaulting.
- `Setup.ps1` copies `Teshii.Storage.ps1` and preserves the user's `Cursors\Drawn` folder during repair/reinstall.
- `.gitignore` now excludes personal/runtime settings, generated cursor art, logs, temp files, and quarantined settings.
- `README.txt` is unchanged in this pass; it still describes the existing feature set and must be refreshed before release.

### Removed

- Tracked personal/runtime files from the Git index (local copies preserved): `settings.json`, `widgets.json`, `crosshair.json`, `custom-cursor.json`, `last-applied.json`, `notes.txt`, `pinned.json`, `wallpaper-palette.json`, `Cursors/Drawn/*`.

### Fixed

- Direct, non-atomic settings writes.
- Invalid media copied to `.mp4` on short clips or encode failure.
- Missing post-encode codec/dimension/duration validation.
- Thumbnail failure on clips shorter than one second.
- False-success wallpaper apply bookkeeping.
- Widget archive traversal and executable installation.
- UI-thread widget download.
- Hardcoded dependency paths and blanket TranslucentTB process termination.
- Job hangs and orphan jobs on close.
- Personal files tracked in Git.
- Setup omitting the storage library and overwriting user-drawn cursors.
- Crosshair save silently erasing saved drawing data.

### Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File '.\Teshii Studio.ps1' -Test
```

Result at time of writing: 12 scripts parsed; 16 Pester tests passed; smoke test printed `test ok` and exited 0. Details and unrun Windows scenarios are in `TEST_REPORT.md`.

### Known limitations

- Real live Lively apply/restore was not re-run in this slice.
- No FFmpeg progress/cancel UI, rollback, installer artifact, CI, or PSScriptAnalyzer run (tool missing).
- Multi-monitor/DPI and clean-install manual matrices are not verified on this single host.
- Windows appearance/restoration journal and full profile/provider/library work remain.

No release, tag, push, or publish was performed.
