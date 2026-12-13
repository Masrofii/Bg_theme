# TASK_STATUS

Last updated: 2026-12-13  
Baseline commit: `e8918de` (`main`) plus the uncommitted Teshii Studio 2.0 frontend  
Repository: current checkout of `origin/main`  
Working state: the Tauri/React Studio in `studio/` is the current UI track; the PowerShell/WPF app and the native C# shell remain untouched fallbacks.

## Snapshot

Teshii Studio 2.0 adds a third frontend beside the shipping PowerShell/WPF studio and the native C# preview: a Tauri 2 desktop shell with a React/TypeScript interface over a headless PowerShell API. It implements the 14-screen Obsidian Fluent design from Stitch and reuses the existing engine for every Windows change.

What is real: wallpapers (photo + Lively video with verified apply and rollback), themes, taskbar materials, Start pins/accent/preferences, Rainmeter widgets, cursor packs and the 16×16 cursor editor, the crosshair overlay, profiles, the download/build queue, and readiness diagnostics.

What it is not: an installed replacement for the WPF app. `Teshii Studio 2.0` installs to its own per-user location, keeps writing to `Documents\Teshii`, and does not migrate or delete existing data. The WPF customizer remains the fallback.

## Teshii Studio 2.0 (Tauri frontend)

### Delivered

| Area | Status | Evidence / limits |
|---|---|---|
| Desktop shell | `[DONE]` | Undecorated Tauri window, custom title bar, draggable regions, eight resize hit targets, collapsible fixed sidebar, independently scrolling content, command palette (`Ctrl+K`), toast viewport, reduced-motion page transitions. |
| Design implementation | `[DONE]` | 14 routes matching the Stitch screens: Home, Discover, Wallpaper Library, Theme, Taskbar, Start, Widgets, Cursor, Crosshair, Marketplace, Profiles, Downloads, Settings, Setup. Shared Obsidian Fluent tokens, locally bundled Alata/Instrument Sans/Red Hat Mono/Material Symbols. |
| Backend bridge | `[DONE]` | `Teshii.Api.ps1` JSON-in/JSON-out dispatcher with 35 actions. Browser dev mode uses Vite middleware; packaged mode uses the Rust `studio_action` command. Identical contract in both. |
| Wallpaper apply | `[DONE]` | Photos copy into `Wallpapers\Photos` and set the desktop wallpaper through `SystemParametersInfoW`. Videos resolve the `teshii-<id>` Lively library folder and are verified against `WallpaperLayout.json`; failure restores the previous wallpaper. |
| Wallpaper index | `[DONE]` | 312 items indexed (12 local, 300 catalog previews), real dimensions, sizes, palette extraction, honest `PARTIAL`/`not downloaded` states. |
| Themes | `[DONE]` | 8 presets read from the existing registry; apply writes `Palette.inc`, saves the theme, refreshes Rainmeter, and cascades cursor/Start/crosshair colour only when enabled. |
| Taskbar | `[DONE]` | TranslucentTB surface and `#B3RRGGBB` tint written with the `//` header preserved; restart launches the Store package through `explorer.exe shell:AppsFolder\...`; invalid JSON is rejected before writing. |
| Start | `[DONE]` | 10 real pins preserved, order/add/remove written to `pinned.json`; accent written to Windows colourization; suggestions/recent registry values applied and re-read for verification. Grid/list is explicitly preview-only. |
| Widgets | `[DONE]` | 12 Rainmeter skins, enable/disable, `WindowX/Y` through `!Move`, shared style written to `Options.inc` and `widgets.json`. Unavailable Rainmeter disables the controls with the reason. |
| Cursor | `[DONE]` | 7 packs, apply/restore through the real Windows cursor scheme, 16×16 editor writing `custom-cursor.json` and rebuilding `Cursors\Drawn\Arrow.cur`/`Hand.cur`. |
| Crosshair | `[DONE]` | Reticle editor saved to `crosshair.json`; overlay start/stop/reset with real PID handling; preview mirrors geometry. |
| Profiles | `[DONE]` | Capture/apply/export/import/delete with wallpaper asset copying, theme-only or full scope, active-profile tracking. No fake profile behaviour. |
| Downloads | `[DONE]` | Detached builder, real `progress.json` polling, cancel flag plus process cleanup, local-file builds, 300-entry catalog preview. |
| Setup/Diagnostics | `[DONE]` | Real versions for Windows, WebView2, PowerShell, .NET, FFmpeg, yt-dlp, Lively, Rainmeter, TranslucentTB. Windows 10 is reported as an attention state, not hidden. |
| Sample wallpapers | `[DONE]` | Six Stitch reference scenes bundled in `studio/resources/samples`, installed to `Wallpapers\Samples`, labelled `SAMPLE` in every list. |
| Tauri packaging | `[DONE]` | `src-tauri` with NSIS target, per-user install, bundled backend + samples, asset-protocol scope, capability set for window/dialog/fs/opener. Installer build and silent per-user install recorded in `TEST_REPORT.md`; the installed engine bootstraps against its bundled `resources\backend` and `resources\samples`. |
| Original app preserved | `[DONE]` | No WPF/PowerShell product file was removed. The only shared edit is `Teshii.Storage.ps1` accepting a Lively layout that stores a folder path instead of `LivelyInfo.json`. |

### Limits carried forward

| Item | Status | Note |
|---|---|---|
| Multi-monitor / mixed DPI | `[TODO]` | Preview and placement assume the primary display; no per-monitor overrides. |
| Start menu layout | `[PREVIEW ONLY]` | `start-layout.json` is written but the WPF Start does not read grid/list yet. |
| Taskbar icon alignment | `[PREVIEW ONLY]` | Windows alignment remains a Windows setting. |
| Marketplace | `[LOCAL ONLY]` | Indexes installed assets; no remote catalog, account or telemetry by design. |
| Signed installer / CI | `[TODO]` | NSIS output is unsigned and built locally. |
| Localization | `[TODO]` | English only. |

## Verified environment

| Item | Value |
|---|---|
| OS | Windows 10 Pro 22H2, 10.0.19045, x64 |
| PowerShell | 5.1.19041.6456 |
| Pester | 3.4.0 |
| .NET SDK | 10.0.405 |
| .NET Desktop runtime | 10.0.8 |
| PSScriptAnalyzer | 1.25.0 |
| FFmpeg / FFprobe | Present (WinGet yt-dlp FFmpeg build) |
| Lively | Standalone 2.2.1.0, detected dynamically |
| Rainmeter | Installed at `C:\Program Files\Rainmeter\Rainmeter.exe` |
| TranslucentTB | Store package `28017CharlesMilette.TranslucentTB`, detected dynamically |
| Inno Setup (`iscc`) | Not installed |

## Native shell slice

### Delivered

| Area | Status | Evidence / limits |
|---|---|---|
| Solution skeleton | `[DONE]` | `Teshii.slnx` with `Teshii.Core`, `Teshii.Infrastructure`, `Teshii.Shell.StartMenu`, `Teshii.App` (`Teshii.Studio.exe`), `Teshii.Tests`. |
| Studio shell | `[DONE]` | Fixed sidebar, independently scrolling page content, themed cards, real environment inventory, legacy-studio launcher, single instance, error log. |
| Start menu | `[DONE for native slice]` | Real `.lnk`/`.url`/`.appref-ms` discovery plus packaged apps from `Get-StartApps`; search, arrows/Enter/Escape, clock, refresh, real shell icons, themed surface, launch errors, Windows app-list fallback with visible failure. |
| Application launching | `[DONE]` | Shortcuts via `Process.Start` with `UseShellExecute`; packaged apps via `explorer.exe shell:AppsFolder\<AUMID>`; failures are shown and the menu stays open. |
| Theme engine | `[DONE for slice]` | One token set drives Studio and Start menu; 15 themes; live apply; atomic save; failed save keeps the previous theme. |
| Window chrome | `[DONE]` | Dark title bar on Windows 10; caption/text/border colours use DWM attributes on Windows 11 (build 22000+); failures are non-fatal. |
| Settings | `[DONE]` | Atomic JSON, `.bak`, corrupt-file quarantine, per-path named mutex, range/theme/hotkey normalization. |
| Hotkey | `[DONE for slice]` | Explicit grammar, `RegisterHotKey`, conflict reporting, safe rollback to the previous shortcut on failure. |
| Native shell host | `[TODO]` | Start menu is owned by Studio. Closing Studio closes the menu. Requires a separate shell-host process and lifetime/journal work. |
| Taskbar | `[TODO]` | No code. Taskbar replacement, AppBar reservation, running-window grouping and monitor placement are not started. |
| Dock | `[TODO]` | No code. No pinned/launcher dock, magnification, autohide or drag/reorder. |
| Theme editor | `[TODO]` | Themes are fixed definitions. No token editor, preview, import/export or custom accent persistence. |
| Theme store / `.teshii` packages | `[TODO]` | No package format, signing, review, or installer-free import. |
| Recovery UI | `[TODO]` | Settings recovery is automatic and reported; there is no shell-state journal or "restore previous desktop" page. |
| Monitor-aware placement | `[TODO]` | Start menu uses the primary work area only. Multi-monitor and mixed-DPI are unverified. |
| Shell performance | `[IN PROGRESS]` | Catalog scan is asynchronous with a two-minute cache and explicit refresh; no process/window watchers yet because taskbar/dock do not exist. |

### Evidence

| Check | Result |
|---|---|
| `dotnet build Teshii.slnx` | Build succeeded, 0 warnings, 0 errors. |
| `dotnet test` | 29 passed, 0 failed. |
| Studio `--smoke-test` | Exit code 0; window created and closed cleanly. |
| Start menu window | Enumerated as a visible top-level window titled `TESHIISAN Start`. |
| Start menu render | Real offscreen render at 760×800 with 311 discovered applications and real shell icons. |
| PowerShell Pester suite | 48 passed, 0 failed; 14 scripts parsed. |
| PSScriptAnalyzer | 0 errors, 336 warnings (89 empty catch, 69 ShouldProcess, 65 Write-Host, 113 other). |
| Parser/regression bug | `$input.Dispose()` typo in `Expand-ZipSafe` was caught by the suite and fixed to dispose the actual source stream. |

Exact commands and outputs are in `TEST_REPORT.md`.

## Original stability gate

| Item | Status | Notes |
|---|---|---|
| Transactional settings / ZIP | `[DONE]` | Atomic writes, backup, quarantine, ZIP traversal/code blocking, staging, duplicate/size/ratio limits. |
| Rainmeter/widget trust | `[IN PROGRESS]` | Pack imports are untrusted until reviewed; command-bearing content is blocked/held. Direct Rainmeter skin writes still need a full trust and rollback model. |
| Lively detection / apply verification / rollback | `[DONE for tested paths]` | Dynamic detection, `setwp` exit check, post-apply confirmation, previous wallpaper restore on failure. Live desktop apply/restore was not repeated in this pass. |
| FFmpeg progress / cancel / hardware / quality | `[DONE for tested paths]` | Progress JSON, cancel flag with child cleanup, encoder probing/fallback, balanced/high quality presets. Missing-encoder and cancellation tests pass. |
| Broad media matrix | `[DONE for synthetic fixtures]` | WebM/VP9/Opus, MKV multi-audio, MOV, GIF, VFR, portrait, Unicode/spaced paths, corrupt/absent encoder, cancellation. |
| UI action audit | `[IN PROGRESS]` | Highest-risk PowerShell paths were fixed. Native shell buttons are wired to real actions; full page-by-page audit of the legacy monolith remains. |
| Machine-specific path removal | `[DONE for rewritten paths]` | Lively/Rainmeter/TranslucentTB/FFmpeg are discovered at runtime. Absolute paths remain only in documentation/examples. |
| Mavuika migration | `[IN PROGRESS]` | Legacy `Documents\Mavuika` retained intentionally for user data and Rainmeter skins; migration/aliasing is not complete. |
| Installer | `[BLOCKED]` | `iscc` is unavailable. Setup.ps1 covers the PowerShell product; it does not install the native shell. |
| CI / signing / release | `[TODO]` | No workflow, signing certificate, tag or release. Push was explicitly authorized. |

## PowerShell product status (unchanged areas)

The prior milestone-1 fixes remain in place and are covered by the 48-test suite:

- atomic settings/runtime JSON, corrupt-file quarantine and backup recovery;
- safe widget archive import and background download status;
- single-instance Studio, owned-job cleanup and 45-minute timeout;
- media build probe/encode/verify/publish pipeline with dynamic Lively apply confirmation;
- content-addressed car/Lively scene with honest attribution;
- scoped TranslucentTB handling and dynamic dependency discovery;
- cursor/crosshair save recovery.

Known limits carried forward: no live Lively apply was re-run in this pass, no installer artifact, no multi-monitor/DPI/standard-user/clean-install matrix, and no restore journal for Windows appearance.

## Next concrete work

1. Extract the Start menu into a separate shell-host process so closing Studio does not stop enabled shell components; add a tray/status surface and lifetime journal.
2. Build a taskbar with real running-window enumeration, activation, AppBar reservation and monitor-aware placement, then a dock that reuses the same window model.
3. Add a theme editor that edits the existing tokens with live preview and atomic import/export; then define a reviewed `.teshii` package format.
4. Add a recovery page that journals and restores theme, Start menu, taskbar and dock state.
5. Migrate wallpapers/widgets/cursors/crosshair services into `Teshii.Core`/`Teshii.Infrastructure` behind parity tests, then retire the corresponding PowerShell paths.
6. Produce an installer once `iscc` is available; add CI, signing and a clean-VM matrix.
