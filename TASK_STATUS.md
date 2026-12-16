# TASK_STATUS

Last updated: 2026-12-13  
Baseline commit: `6d1b89c` (`main`); task-final delivery: `723d8b8`  
Repository: current checkout of `origin/main`  
Working state: the Tauri/React Studio in `studio/` is the current UI track; the PowerShell/WPF app remains the fallback. The persistent native shell host is part of the Studio installer. The `task-shell-completion.txt` pass is in progress: P1 shell-mode, hosted Start, dock/taskbar and AppBar work is implemented and runtime-tested; P2–P4 remain.

## Snapshot

Teshii Studio 2.0 adds a third frontend beside the shipping PowerShell/WPF studio and the native C# preview: a Tauri 2 desktop shell with a React/TypeScript interface over a headless PowerShell API. It implements the 14-screen Obsidian Fluent design from Stitch and reuses the existing engine for every Windows change. This pass adds the real persistent ShellHost (Now Playing, audio spectrum, dock, menu bar, Launchpad), full taskbar-context controls, decoded cursor previews with verified apply/restore, and five selectable Studio appearances.

What is real: wallpapers (photo + Lively video with verified apply and rollback), themes, taskbar materials and per-context surfaces, Start pins/accent/preferences, Rainmeter widgets plus native Now Playing/Audio Spectrum, cursor packs and the 16×16 cursor editor, the crosshair overlay, profiles, the download/build queue, readiness diagnostics, and the custom desktop shell.

What it is not: a replacement for Explorer or the Windows taskbar. It installs per-user, keeps writing to `Documents\Teshii`, does not migrate or delete existing data, and leaves the native taskbar in place. The WPF customizer remains the fallback.

## Teshii Studio 2.0 (Tauri frontend)

### Delivered

| Area | Status | Evidence / limits |
|---|---|---|
| Desktop shell | `[DONE]` | Undecorated Tauri window, custom title bar, draggable regions, eight resize hit targets, collapsible fixed sidebar, independently scrolling content, command palette (`Ctrl+K`), toast viewport, reduced-motion page transitions. |
| Design implementation | `[DONE]` | 14 routes matching the Stitch screens: Home, Discover, Wallpaper Library, Theme, Taskbar, Start, Widgets, Cursor, Crosshair, Marketplace, Profiles, Downloads, Settings, Setup. Shared Obsidian Fluent tokens, locally bundled Alata/Instrument Sans/Red Hat Mono/Material Symbols. |
| Backend bridge | `[DONE]` | `Teshii.Api.ps1` JSON-in/JSON-out dispatcher with 35 actions. Browser dev mode uses Vite middleware; packaged mode uses the Rust `studio_action` command. Identical contract in both. |
| Wallpaper apply | `[DONE]` | Photos copy into `Wallpapers\Photos` and set the desktop wallpaper through `SystemParametersInfoW`. Videos resolve the `teshii-<id>` Lively library folder and are verified against `WallpaperLayout.json`; failure restores the previous wallpaper. |
| Wallpaper index | `[DONE]` | 312 items indexed (12 local, 300 catalog previews), real dimensions, sizes, palette extraction, honest `PARTIAL`/`not downloaded` states. |
| Themes | `[DONE]` | 8 presets read from the existing registry; apply writes `Palette.inc`, saves the theme, refreshes Rainmeter, cascades cursor/Start/crosshair colour only when enabled, and now pushes the same palette into ShellHost so the dock, hosted Start, menu bar, Now Playing and spectrum change too. BUG-031 fix: theme apply now auto-starts a stopped host instead of failing silently when ShellHost is down after a reboot, and the theme studio page no longer falls back to "Obsidian" (a Studio appearance, not a theme). Live Crimson run: shell `crimson` with `#FFE61C1C` accent; exact restore returned `liquid-glass`/Wallpaper. Evidence: `p2-theme-runtime.json`, `theme-app-fixed.json`, `theme-app-shell-after.png`, `theme-before-*`/`theme-after-*`. |
| Taskbar | `[DONE for tested paths]` | TranslucentTB settings are rewritten through a comment-preserving block parser; desktop style/tint/alpha plus all seven contexts (including visible/maximized window, Start, Search, Task View and battery saver) are written, restarted, read back and compared. A journal snapshot supports previous/Windows-default restore; real pixel sampling is reported. Native `TaskbarAl` alignment is gated to Windows 11 and was not exercisable on this Windows 10 host. |
| Start | `[DONE]` | Two layers: the existing Windows Start pins/accent/preferences path is preserved, and Teshii Start is now a real ShellHost-hosted WPF window with 327 indexed applications, live search, launch, pin/unpin/reorder, grid/list/compact layouts, clock and a registered global hotkey. The Studio edits the live window, not a mock. Evidence: `artifacts/evidence/2da835e/start-hotkey.png`, `start-list-fixed.png`, `start-compact.png`. |
| Widgets | `[DONE]` | 12 Rainmeter skins, enable/disable, `WindowX/Y` through `!Move`, shared style written to `Options.inc` and `widgets.json`. The Player and Visualizer widgets now drive the native ShellHost and deactivate their legacy Rainmeter skins; Rainmeter remains an explicit fallback. |
| Cursor | `[DONE]` | 41 pack/shape entries across 35 pack folders, decoded `.cur` thumbnails, nine macOS-inspired Cupertino variants, 16×16 editor, transactional HKCU apply with registry readback and rollback, previous/Windows-backup restore. The journal now captures the state immediately before every apply, so consecutive applies no longer restore past the last pack. Live Mono apply/previous restore matched Arrow, Hand and scheme exactly. Evidence: `p3-cursor-apply-fixed.json`. |
| Crosshair | `[DONE]` | Reticle editor saved to `crosshair.json`; overlay start/stop/reset with real PID handling; preview mirrors geometry. |
| Profiles | `[DONE]` | Capture/apply/export/import/delete with wallpaper asset copying, theme-only or full scope, active-profile tracking. No fake profile behaviour. |
| Downloads | `[DONE]` | Detached builder, real `progress.json` polling, cancel flag plus process cleanup, local-file builds, 300-entry catalog preview. |
| Setup/Diagnostics | `[DONE]` | Real versions for Windows, WebView2, PowerShell, .NET, FFmpeg, yt-dlp, Lively, Rainmeter, TranslucentTB. Windows 10 is reported as an attention state, not hidden. |
| Sample wallpapers | `[DONE]` | Six Stitch reference scenes bundled in `studio/resources/samples`, installed to `Wallpapers\Samples`, labelled `SAMPLE` in every list. |
| Tauri packaging | `[DONE]` | `src-tauri` with NSIS target, per-user install, bundled backend + samples + self-contained `resources\shell\Teshii.ShellHost.exe`, asset-protocol scope, capability set for window/dialog/fs/opener. Installer build and silent per-user install recorded in `TEST_REPORT.md`; the installed engine bootstraps against its own bundled resources. |
| Persistent ShellHost | `[DONE]` | Self-contained WPF host over the versioned `Teshii.ShellHost.v1` current-user named pipe: tray icon, opt-in logon shortcut, config load/merge/save, live reload, and independent lifetime from Studio. |
| Shell modes | `[DONE]` | `native` hides every Teshii overlay and blocks hosted Start; `enhanced` runs dock/taskbar, menu bar, widgets and Start beside the untouched Windows taskbar; `custom` alone may request native taskbar auto-hide through the Shell AppBar API. Leaving custom restores the captured prior auto-hide value. |
| Dock / taskbar surface | `[DONE]` | One ShellHost window switches between floating dock and full-width taskbar from `DockConfig.layout`; real pinned and running app icons group by process and activate windows. |
| Work-area reservation | `[DONE for tested paths]` | Optional AppBar reservation for the dock/taskbar and menu bar. Live measure: top bar reserved 32 px, taskbar reserved 70 px, both 102 px; maximized Notepad shrank by the same amount and returned to 1920×1080 on release. Survived an Explorer restart with the same host pid. |
| Now Playing | `[DONE for tested paths]` | Real GSMTC session metadata, progress and play/pause/next/previous/seek. Live verify paused Edge/YouTube (`status=paused`) and resumed it (`status=playing`) while the captured window showed the real track, position and controls. Artwork falls back to the app initial when the source exposes no thumbnail. Evidence: `p3-media-spectrum.json`, `media-nowplaying.png`. |
| Audio Spectrum | `[DONE]` | Real WASAPI shared-mode loopback into a 2048-sample FFT, 8–64 logarithmic bands, peaks, RMS/peak level and device/sample-rate labels. Live run showed the FxSound device at 48 kHz, 26 non-zero bands, frames advancing between reads. Evidence: `p3-media-spectrum.json`, `spectrum-live.png`. |
| Dock, menu bar, Launchpad | `[DONE]` | Native always-on-top dock with real shell icons for pinned/running apps, magnification, labels and activation; menu bar with active app, media, clock, network/volume/battery; searchable Launchpad over 327 real Start-menu entries with real icons. Four macOS-inspired/liquid/obsidian presets apply live over IPC. |
| Studio appearance | `[DONE]` | Obsidian, Cupertino Light, Cupertino Dark, Liquid Glass and Graphite are CSS-variable palettes persisted as `settings.appearance`; a Playwright audit verified all 5 appearances across all 14 routes with zero console errors. Appearance changes only the Studio UI, never the desktop. |
| Original app preserved | `[DONE]` | No WPF/PowerShell product file was removed. Modified and generated cursor assets remain in the working tree. |

### Shell-completion pass (2026-12-13)

Priority matrix from `task-shell-completion.txt`:

| Priority | Status | What was actually verified | Remaining |
|---|---|---|---|
| P0 installed runtime | `[DONE for this host]` | The installed apphost had been silently hanging because a new framework-dependent host was copied over an old self-contained runtime folder. Clean `dotnet publish -c Release -r win-x64 --self-contained true`, a freshly built NSIS setup, and a silent install made the installed `Teshii.ShellHost.exe` answer IPC on its own. Final installer pass: silent install, Start search (6 Notepad matches), hosted Start capture, Crimson theme sync to the installed host, exact theme/cursor/palette restore, cursor Mono apply/restore, and video apply/restore through the installed API. Evidence: `p1-installed-nsis.json`, `start-installed-nsis.png`, `studio-installed.png`, `p2-installed-theme.json`, `p4-installed-validation.json`. | — |
| P1 coherent shell | `[DONE for tested paths]` | Native/enhanced/custom gating; hosted Start with 327 apps; Start wake hotkey; dock↔taskbar layout; AppBar work area; mode/auto-hide restoration; Explorer restart. The installed host was also driven through Enhanced mode and back to Native with the auto-hide state unchanged. JSON evidence: `p1-shell-runtime.json`, `p1-hotkeys.json`, `p1-multibar.json`, `p1-explorer-restart.json`, `p4-installed-validation.json`. | Sleep/resume; duplicate-icon edge cases for unusual packaged apps; full-desktop screenshot while the session is in use. |
| P2 themes/editor | `[DONE for tested paths]` | Theme apply now updates Rainmeter, Windows accent, cursor, crosshair when enabled, and the ShellHost palette used by every overlay. Live Crimson and extracted-Custom applies changed dock/Start/menu-bar colors and were restored. Follow toggles were proven to skip cursor/accent/crosshair, and `autoTheme` was proven to gate the wallpaper palette cascade. A stale-custom-palette bug was found and fixed. JSON + renders: `p2-theme-runtime.json`, `p2-custom-theme.json`, `p2-theme-toggles.json`, `p2-autotheme.json`, `theme-before-*`, `theme-after-*`, `custom-before-dock.png`, `custom-after-dock.png`. | Remaining Theme Studio preview toggles are explicitly labelled preview-only; no live-system claim is made for those. |
| P3 media/spectrum/cursors/wallpaper | `[DONE for tested paths]` | Live GSMTC pause/resume and metadata; live WASAPI spectrum with advancing frames; transactional cursor apply/restore with exact registry readback (and a stale-journal fix); photo wallpaper apply/restore read back through both `HKCU` and `SPI_GETDESKWALLPAPER`; and a real Lively video apply/restore verified through `WallpaperLayout.json` after fixing the CLI stderr abort. The installed API repeated the cursor and video apply/restore paths. Evidence: `p3-media-spectrum.json`, `p3-cursor-apply-fixed.json`, `p3-wallpaper-runtime.json`, `p3-video-wallpaper-fixed.json`, `p4-installed-validation.json`, `media-nowplaying.png`, `spectrum-live.png`. | Video apply takes ~10 s on a cold Lively start; taskbar providers audited in the earlier task-final pass, not repeated. |
| P4 recovery/installer/validation | `[DONE for tested paths]` | Final NSIS setup built with installer hooks and silently installed. Repair restored a deliberately damaged backend (`exit=0`) and the repaired host answered IPC; the final setup repeated that with matching backend/host hashes and `status.ok`/`bootstrap.ok`. Silent uninstall with Studio and ShellHost running removed the entire install directory from the first 1-second sample, the uninstall key and shortcut, and stopped both processes while preserving config/settings hashes; a post-uninstall hook now removes stale files from older payloads (BUG-030). Silent reinstall restored the installed runtime, which then passed Start search/capture, theme sync/restore, cursor apply/restore and video apply/restore. AppBar recovery passed for graceful quit, disable and forced kill (Explorer reclaimed the edge within ~1.1 s); corrupt config was quarantined and recovered. Evidence: `p4-installer-repair-uninstall.json`, `p4-final-repair.json`, `p4-uninstall-leftovers.json`, `p4-installed-validation.json`, `p4-appbar-recovery.json`, `p4-forced-kill-wait.json`, `p4-config-recovery.json`. | Sleep/resume still untested because sleeping the active user session would interrupt the desktop; full-desktop capture also deferred while the session is in use. |

Start hotkey reality: the shipped `Ctrl+Alt+S` default is owned by another application on this machine, so `RegisterHotKey` returned `ERROR_HOTKEY_ALREADY_REGISTERED` (1409). The config normalizes that exact legacy value to `Ctrl+Alt+Shift+S`, the host registers both Launchpad and Start gestures, and status reports each result. Posting `WM_HOTKEY` to the host message window toggled Start and Launchpad; native mode rejected the Start hotkey.

Evidence for this pass lives in `artifacts/evidence/2da835e/`. The console session is active, but the user's foreground app was in use during this run, so full-desktop `CopyFromScreen` captures were avoided; the Start, dock, taskbar and menu-bar captures are real `PrintWindow` renders of the live windows, not mockups.

### Limits carried forward

| Item | Status | Note |
|---|---|---|
| Multi-monitor / mixed DPI | `[TODO]` | ShellHost places windows on the primary work area; no per-monitor overrides. |
| Start menu layout | `[DONE]` | Grid, list and compact are read by the hosted WPF Start and applied live; wide/height/icon size/opacity are also live. |
| Taskbar icon alignment | `[WINDOWS 11 ONLY]` | `TaskbarAl` is written/read back on Windows 11; this Windows 10 host reports it unsupported and disables the control. The custom dock is the supported centered layout. |
| Dock work-area reservation | `[DONE for tested paths]` | AppBar reserve/release read back through `GetMonitorInfo` and a maximized window. A graceful host quit released the edge (1080) and a restart restored it (998). After a forced kill the edge was reclaimed within ~1 s and stayed at 1080 for 30 s. |
| Sleep / resume | `[BLOCKED]` | The user's console session is active; forcing S3 would interrupt their desktop. Host power-broadcast handling is wired, but a real sleep/resume cycle still needs a consenting idle window. |
| Marketplace | `[LOCAL ONLY]` | Indexes installed assets; no remote catalog, account or telemetry by design. |
| Signed installer / CI | `[TODO]` | NSIS output is unsigned and built locally; the bundled ShellHost is also unsigned. |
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
| Native shell host | `[DONE — separate host]` | `Teshii.ShellHost.exe` is self-contained in the Studio installer, starts on demand, survives Studio closing, and is controlled over current-user IPC. |
| Taskbar | `[DONE — TranslucentTB surface]` | The native taskbar is retained; TranslucentTB surfaces are rewritten per context with journal/restore. No Explorer replacement or AppBar taskbar is claimed. |
| Dock | `[DONE — overlay]` | Pinned/running apps, real shell icons, magnification, labels, activation, refresh and pin removal. It does not reserve work area. |
| Theme editor | `[TODO]` | Themes are fixed definitions. No token editor, preview, import/export or custom accent persistence. |
| Theme store / `.teshii` packages | `[TODO]` | No package format, signing, review, or installer-free import. |
| Recovery UI | `[PARTIAL]` | Taskbar journal/restore and cursor previous/Windows-backup restore are exposed per page; there is no single desktop-state recovery page. |
| Monitor-aware placement | `[TODO]` | ShellHost uses the primary work area only. Multi-monitor and mixed-DPI are unverified. |
| Shell performance | `[DONE for delivered host]` | Async catalog with cache, GSMTC events, WASAPI callbacks, throttled window-runtime tracking; no busy full-desktop scan. |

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
| ShellHost build | `dotnet build src\Teshii.ShellHost -c Debug` succeeded, 0 errors (2 unused-member warnings). |
| ShellHost IPC | `shell_restart` returned a live pid and `status` reported Now Playing, Audio Spectrum, Dock, Menu bar and Launchpad; `shell_preset liquid-glass` applied and returned the normalized state. |
| Now Playing render | `PrintWindow` capture showed real Edge/YouTube title, artist, source artwork and 2:09 / 3:30 progress; transport commands round-tripped through GSMTC. |
| Audio Spectrum live | With a real `Alarm01.wav` loopback, `spectrum_status` reported RMS 0.0455, peak 0.1072 and 20/40 non-zero bands; the captured widget rendered those bars. |
| Launchpad render | 327 real applications, real shell icons, search, footer hotkey help; the scroll position now resets to the top on open. |
| Taskbar verification | `taskbar_set` acrylic `#101418` alpha 210 returned `verified=true`; readback matched; `taskbar_restore` returned `restored=true` to the journal values. A per-context write of `visibleWindow` blur radius 17, peek and line read back the same values. |
| Cursor verification | Applying Cupertino read back the real HKCU Arrow/Hand paths and scheme name, then `cursor_restore previous` restored Ember and deleted the consumed journal. |
| Shell control audit | `node scripts/shell-audit.mjs` toggled Menu bar off/on through the UI, opened and closed Launchpad, restarted the host to a new live pid, and reported zero console errors. |
| Installer ShellHost bundle | The NSIS package installs 274 files under `resources\shell`, including the self-contained `Teshii.ShellHost.exe`; the installed engine starts `%LOCALAPPDATA%\Teshii Studio\resources\shell\Teshii.ShellHost.exe` and reports it in `shell_status`. |
| Studio appearance audit | `node scripts/theme-audit.mjs` passed 5 appearances × 14 routes (70 checks) with zero console errors. |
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
| Installer | `[DONE — NSIS package]` | Tauri builds a per-user NSIS installer with backend, samples and the self-contained ShellHost. The older WPF/setup path still does not install the native C# Studio. |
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

Known limits carried forward: no live Lively apply was re-run in this pass, no multi-monitor/DPI/standard-user/clean-VM matrix, and the taskbar journal covers TranslucentTB/taskbar values rather than every Windows appearance surface.

## Next concrete work

1. Reserve dock work area through an AppBar with a crash-cleanup journal, then verify multi-monitor and mixed-DPI placement.
2. Exercise the Windows 11 `TaskbarAl` alignment path and the installed ShellHost on a clean Windows 11 VM.
3. Add a single desktop-state recovery page that composes the existing taskbar/cursor/theme journals.
4. Add a theme token editor and a reviewed `.teshii` package format with import/export.
5. Migrate wallpapers/widgets/cursors/crosshair services into `Teshii.Core`/`Teshii.Infrastructure` behind parity tests, then retire the corresponding PowerShell paths.
6. Add CI, code signing and a clean-machine install/uninstall matrix.
