# TASK_STATUS

Last updated: 2026-12-13  
Baseline commit: `6859e82` (`main`)  
Repository: current checkout of `origin/main`  
Working state: the native shell slice, the stability fixes, and the documentation in this pass are the current `main` work; the authorized push is the final step of this pass. No tag or release was created. See `git log` and the remote for the exact pushed state.

## Snapshot

The PowerShell/WPF studio remains the shipping compatibility layer for wallpapers, widgets, cursors, crosshair and Rainmeter integration. A native C# WPF/.NET 10 shell now exists beside it and covers the first desktop-customization slice:

- a real Start menu backed by installed Windows applications;
- a shared declarative theme engine (15 built-in themes);
- atomic, recoverable settings shared by both windows;
- a Studio shell with Overview, Start Menu, Appearance and Diagnostics pages;
- global Start-menu hotkey registration with real conflict reporting;
- real application launching, including packaged apps via AUMID.

What it is not yet: a replacement shell host. The Start menu window currently lives in the Studio process, and there is no taskbar, dock, theme editor, theme package store, recovery UI, or monitor-aware shell placement. Those gaps are listed explicitly below and are not presented as done.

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
