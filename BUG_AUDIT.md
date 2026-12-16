# BUG_AUDIT

Audit date: 2026-12-13  
Baseline: `6859e82` plus the native shell slice and stability fixes  
Scope: Milestone 1 stability, the native C# shell preview, and the PowerShell regression suite.

Each entry is based on the checked-out code, not on an old report. "Before" references are from `git show 7ae2c46:<file>`.

## Fixed in the task-final shell/Studio pass

### BUG-023 — Installed ShellHost apphost hung before IPC when old self-contained runtime files were present

**Severity:** P0 (installed runtime unusable while the source build worked)  
**Evidence:** a fresh framework-dependent `Teshii.ShellHost.exe` was copied into `%LOCALAPPDATA%\Teshii Studio\resources\shell` over the previous self-contained publish. The apphost started, stayed alive with no WPF windows and no log line, and `\\.\pipe\Teshii.ShellHost.v1` never appeared; `shell_start` returned “did not answer on its local IPC pipe”. Running the same DLL through `dotnet` worked, proving the source and config were fine.  
**Fix:** build and install a single coherent self-contained host (`dotnet publish -c Release -r win-x64 --self-contained true`), clearing the stale runtime folder first. The installed apphost then answered IPC on its own.  
**Regression:** installed `shell_status` returned `running=true`, `pid=41544`, `hotkeyRegistered=true`; `shell_start` returned `visible=true`; `start_catalog` returned real apps; `start_hide` returned `visible=false`.

### BUG-024 — Teshii Start had a hotkey field that was never registered, and its default conflicted with another app

**Severity:** P1 (documented control did nothing)  
**Evidence:** `TrayIcon` registered only `HotkeyLaunchpad`; the Start `Hotkey` value was never passed to `RegisterHotKey`. In addition, the shipped default `Ctrl+Alt+S` failed registration with Win32 error 1409 (`ERROR_HOTKEY_ALREADY_REGISTERED`) on this host, so even adding a call would have failed silently.  
**Fix:** register both gestures through one `RegisterHotkeys` call, expose `startHotkeyRegistered` in status, migrate the exact legacy default to `Ctrl+Alt+Shift+S`, and add a Start hotkey control with registered/not-registered readback in Start Studio.  
**Regression:** status reported `launchpad=true`, `start=true`; posting `WM_HOTKEY` 0x7E51/0x7E52 toggled Launchpad and Start; native mode refused the Start gesture. `p1-hotkeys.json`.

### BUG-025 — First Start open showed an empty menu while it indexed applications

**Severity:** P1 (first-use experience looked broken)  
**Evidence:** a hotkey-triggered Start capture at 760×640 showed “INDEXING INSTALLED APPLICATIONS…” with no pins or apps even though the host had already indexed 327 applications. Start loaded its own catalog only on first `ShowStartAsync`.  
**Fix:** reuse the host catalog via `StartMenuWindow.SetCatalog`, seed it when the window is created and whenever the host catalog refreshes, so the first hotkey press paints pins and applications immediately.  
**Regression:** repeat hotkey capture showed 4 pins and 327 applications at 19:29, with `Enter opens the first match` and the real clock.

### BUG-026 — Dock lost real icons and could match the wrong running process

**Severity:** P2 (visual correctness and activation grouping)  
**Evidence:** dock pins for `explorer.exe` and packaged Settings did not resolve an icon path, and `PinMatches` used substring comparisons against every running process name, which could attach a running window to the wrong pin.  
**Fix:** resolve bare executable names against System32/Windows and the app catalog, pass packaged identities to the icon cache, and replace substring matching with exact path/process/alias matching.  
**Regression:** dock snapshot reported 19 real items with running/active/window counts; taskbar/dock captures show real Edge, Explorer, Notepad, Settings and running-app icons.

### BUG-027 — Custom theme ignored the palette supplied with the same apply call

**Severity:** P1 (first press applied the previous colors)  
**Evidence:** `theme_apply {name: Custom}` called `Get-ThemePalette 'Custom'`, which re-read `settings.json`. A custom palette sent in the request was therefore ignored until a second press. The live extracted wallpaper palette (`#378AC8`) applied as the earlier stored crimson (`#F84F62`); the shell palette mirrored the stale result.  
**Fix:** `Get-ThemePalette` accepts a palette override; `Invoke-ThemeApply` passes `$settings.customPalette` for Custom, while normal presets keep reading the registry. Persisted settings themselves were not changed by the test run.  
**Regression:** applying the extracted `#378AC8` palette in one call returned `accent=#378AC8`, and ShellHost reported a matching `obsidian` palette derived from `#0B1115`/`#C7D5E0`; restore returned Wallpaper and the original shell palette. `p2-custom-theme.json`.

### BUG-028 — Cursor “previous” restore jumped past the last applied pack

**Severity:** P1 (restore could not return to the immediately previous state)  
**Evidence:** `cursor_apply` reused an existing `cursor-journal.json` instead of writing a new snapshot. After Wallpaper → Mono, a second apply cycle left the old Wallpaper journal in place; “Restore previous” consumed that stale snapshot instead of the state immediately before the latest apply. The first live run also showed `applied` missing from the response.  
**Fix:** every apply now captures and writes a fresh journal before touching HKCU, so one apply is undone by one previous restore. The readback/rollback path is unchanged.  
**Regression:** Wallpaper → Mono → previous restored `Arrow`, `Hand` and `Teshii Wallpaper` exactly, with `verified=true` on apply. `p3-cursor-apply-fixed.json`.

### BUG-029 — Every video wallpaper apply failed before verification because Lively writes its banner to stderr

**Severity:** P1 (video wallpapers unusable from the backend)  
**Evidence:** `wallpaper_apply` for a ready Lively project returned `ok=false` with the error text `Lively 1.0.0+6860a4093fc50058c4815908658a4391c4449935`. The backend runs with `$ErrorActionPreference='Stop'`; `& $LivelyExe setwp ...` turned Lively's stderr version banner into a `NativeCommandError`, aborting before the layout verification. A second issue: a cold-started Lively reports its process before WorkerW is ready, so `setwp` can exit 0 and do nothing.  
**Fix:** add `Invoke-LivelyCli`, which runs the CLI through `System.Diagnostics.Process` with redirected stdout/stderr and a timeout; retry `setwp` with 10-second verification windows instead of one 75-second window; treat layout verification as the source of truth even when the CLI exit code is nonzero; use the helper for rollback and `closewp`, including the legacy Studio path.  
**Regression:** live apply of `6-dx1nmEMto` returned `verified=true` in ~10 s, `WallpaperLayout.json` listed `teshii-6-dx1nmEMto` on monitor 1 at 1920×1080, and `last-applied.json` recorded the YouTube project. Restoring `sample-alpine-dusk` cleared the layout and set both the registry and `SPI_GETDESKWALLPAPER` back to the photo. Lively was stopped because it was not running before the test. `p3-video-wallpaper-fixed.json`. The same apply/restore also passed through the installed API and installed host in `p4-installed-validation.json`.

### BUG-030 — Uninstall left the install directory and debug symbols from older payloads behind

**Severity:** P2 (uninstall did not fully remove the product)  
**Evidence:** a silent uninstall removed the Add/Remove entry, Start shortcut, main executable and known resources, but `resources\shell` still held `Teshii.Core.pdb`, `Teshii.Infrastructure.pdb` and `Teshii.ShellHost.pdb`, so `$INSTDIR` survived. Those PDBs came from an earlier host publish; the current payload omits them, and the generated uninstaller only deletes files listed by the installer that is running.  
**Fix:** add `NSIS_HOOK_POSTUNINSTALL` that sweeps the app-owned `$INSTDIR\resources` tree and removes `$INSTDIR`; the existing pre-install/pre-uninstall hook still stops ShellHost before file operations.  
**Regression:** with Studio and ShellHost running, silent uninstall (`exit=0`) removed the whole directory by the first one-second sample and kept it absent through 30 s; the uninstall key and Start shortcut were gone and both processes were stopped. Reinstall (`exit=0`) restored the app, IPC pipe and runtime. `p4-uninstall-leftovers.json`, `p4-installer-repair-uninstall.json`.

### BUG-031 — After a reboot the theme app looked dead: ShellHost had no autostart and theme apply never woke a stopped host

**Severity:** P1 (theme feature appears broken on every fresh boot)  
**Evidence:** after a reboot, no `Teshii.ShellHost` process, no Startup shortcut and no Run-key entry, so every `theme_apply` returned `ok=true` with `shell: { live: false, reason: "Teshii ShellHost is not running" }` (`theme-app-probe.json`); the user's theme app never reached the live shell after boot. Second latent bug: `ThemeStudioPage.tsx` initialized its selection with `settings.theme || "Obsidian"` — "Obsidian" is a Studio appearance, not a registered theme (registry: Crimson, Frost, Violet, Ember, Mono, Paper, Wallpaper, Custom), so any empty or stale `settings.theme` made Apply fail with "Unknown theme 'Obsidian'".  
**Fix:** enable the existing `shell_autostart` action (Startup-folder shortcut to the installed host exe) so the host survives reboots; make `Invoke-ThemeApply` in `20-Wallpapers.ps1` call `Invoke-ShellHostAction 'config.patch'` with its `StartIfNeeded` behaviour instead of gating on `Test-ShellHostRunning`, so a theme apply now starts a stopped host itself and reports `shell.started=true`; and initialize the page to a valid registered theme (the saved `settings.theme` when it exists in the registry, else the first preset).  
**Regression:** host up, `theme_apply Crimson` returned `ok=true`, `shell.live=true`, `shell.started=false`, live accent `#E61C1C` and shell theme `crimson`; after `shell_stop`, `theme_apply Wallpaper` (the user's original theme) returned `ok=true`, `shell.live=true`, `shell.started=true` with accent `#378AC8` and the host process came back on its own. `theme-app-fixed.json`; live desktop capture `theme-app-shell-after.png` shows the host overlays composited on the real desktop. Frontend `tsc --noEmit` exit 0. The Startup shortcut `Teshii ShellHost.lnk` is in place for the next boot.


### BUG-018 — TranslucentTB JSON replacement could corrupt the next digit

**Severity:** P0 (invalid taskbar settings)  
**Evidence:** `Set-TtbJsonField` built a .NET regex replacement with `'$1'` followed by JSON text; when the suffix began with a digit, the regex engine read it as capture group `$19`. This is the class of failure that produced corrupted context values while rewriting `settings.json`.  
**Fix:** use `${1}` in `Set-TtbJsonField`, and validate the complete JSON before the atomic write.  
**Regression:** `taskbar_set` with acrylic/alpha returned `verified=true`; the subsequent `taskbar_restore` returned `restored=true` from the journal.

### BUG-019 — Cursor apply could report success without reading Windows back

**Severity:** P1 (false success, lost previous scheme)  
**Evidence:** applying a pack wrote the HKCU values and returned success; a partially rejected write left a mixed scheme with no recovery snapshot.  
**Fix:** snapshot every HKCU cursor value to `Documents\Teshii\cursor-journal.json`, write the synthesized scheme, read every value back, and roll back automatically on mismatch. Restore supports the previous journal and the preserved Windows backup.  
**Regression:** Cupertino apply read back the real `Arrow.cur`/`Hand.cur`/scheme; previous restore returned `restored=true`, `verified=true`, and removed the consumed journal.

### BUG-020 — Cursor pack cards showed a generic icon instead of the real pointer

**Severity:** P2 (misleading preview)  
**Evidence:** the Cursor page rendered the same `arrow_selector_tool` glyph for every pack, and several `preview.png` files were older than their `.cur` assets.  
**Fix:** `Update-CursorPreview` decodes each `.cur` into a real 256 px `preview.png`, regenerates stale previews during bootstrap, exposes `previewPath`, and the page renders the decoded image for each pack and shape.  
**Regression:** 41 pack/shape entries now return a preview path; visual capture confirmed distinct Cupertino light/dark thumbnails.

### BUG-021 — Taskbar Studio did not expose the controls the backend implemented

**Severity:** P1 (incomplete feature)  
**Evidence:** the backend supported seven contexts, per-context material/tint/alpha/peek/line/blur radius, journal restore and readback verification, but the page exposed only a global preview.  
**Fix:** rebuilt the page around desktop material/tint/alpha, all six non-desktop contexts, explicit peek/line/blur controls, capability-gated alignment, dock controls, shell presets, readback/pixel result and previous/Windows restore.  
**Regression:** typecheck, UI capture and the backend verification above; the Windows 10 alignment control is visibly disabled with the real reason.

### BUG-022 — Launchpad reopened at the previous scroll offset

**Severity:** P2 (first screen content hidden under the search field)  
**Evidence:** after scrolling the 327-app grid and hiding Launchpad, the next open reused the `ScrollViewer` offset; the first row was partly under the search header.  
**Fix:** name the scroll viewer and call `ScrollToTop()` when showing the Launchpad.  
**Regression:** rebuilt host, reopened the Launchpad and recaptured a clean top-of-list render.

### BUG-023 — The installer omitted the native ShellHost

**Severity:** P0 (desktop modules unavailable after install)  
**Evidence:** `prepare-bundle.mjs` copied only `backend` and `samples`; `tauri.conf.json` listed no shell resource, so an installed app could only find a developer build by accident.  
**Fix:** publish the host self-contained (`win-x64`, .NET desktop runtime included) into `resources\shell`, add `resources/shell/**/*` to the Tauri resource map, and add the installed resource path to ShellHost discovery.  
**Regression:** the rebuilt installer installs 274 files under `resources\shell` including `Teshii.ShellHost.exe`; the installed engine starts that copy (recorded in `TEST_REPORT.md`).

### BUG-025 — ShellHost discovery preferred a developer build over the installed host

**Severity:** P1 (installed app could run the wrong binary)  
**Evidence:** with the repository still present in `Documents\Teshii`, the installed backend resolved `Documents\Teshii\src\Teshii.ShellHost\bin\Debug\...` before its own `resources\shell\Teshii.ShellHost.exe`. That makes an installed app depend on a developer tree that will not exist on a clean machine.  
**Fix:** move the resource-relative `shell\Teshii.ShellHost.exe` candidate (computed from the backend's own directory) ahead of all developer build paths, and add the real per-user install root `%LOCALAPPDATA%\Teshii Studio\resources\shell`.  
**Regression:** after reinstalling, invoking the installed backend's `shell_restart` reports `exe=...\Teshii Studio\resources\shell\Teshii.ShellHost.exe` and a live pid.

### BUG-024 — Studio colors were hardcoded, so only one appearance existed

**Severity:** P2 (missing requested feature)  
**Evidence:** Tailwind tokens and CSS gradients used fixed hex values; there was no appearance setting and no way to select a light/macOS/liquid variant.  
**Fix:** convert tokens to RGB-channel CSS variables, define Obsidian/Cupertino Light/Cupertino Dark/Liquid Glass/Graphite palettes, persist `settings.appearance` in the backend, apply it on the document root, and add a Settings selector that previews each palette.  
**Regression:** `theme-audit.mjs` applied all five appearances over all fourteen routes and checked the computed body color; 70/70 passed with no console errors.


### BUG-014 — Safe ZIP extraction disposed the wrong object

**Severity:** P0 (all widget/archive extraction failed)  
**Evidence:** `Teshii.Storage.ps1` line 466 disposed `$input`, the PowerShell automatic enumerator, instead of `$sourceStream`. Five Pester tests failed with `[System.Object[]] does not contain a method named 'Dispose'`.  
**Fix:** dispose `$sourceStream` in the per-entry `finally`.  
**Regression:** full 48-test suite passes, including archive extraction, transactional replacement, widget import and trust review.

### BUG-015 — Start menu Refresh reused a stale catalog

**Severity:** P2 (misleading refresh action)  
**Evidence:** the Studio's Overview refresh called the cached catalog without invalidating it; a recently installed app could remain invisible for the two-minute cache window.  
**Fix:** explicit refresh invalidates `CachingAppCatalog` before loading; the Start menu footer also has a real Refresh action that reloads while the menu is open.  
**Regression:** cache invalidation test; refresh handler exercised by build/smoke tests.

### BUG-016 — Theme accent text failed contrast validation

**Severity:** P2 (readability/accessibility)  
**Evidence:** the crimson theme paired `#FFFFFF` text with a bright red accent; the WCAG contrast test calculated less than 4.5:1.  
**Fix:** accent text changed to the near-black ink token; all 15 themes now pass text/background and accent/accent-text contrast checks.  
**Regression:** `ThemeRegistryTests.Every_theme_has_valid_tokens_and_contrast`.

### BUG-017 — Native windows kept default white scrollbars and an unthemed title bar

**Severity:** P2 (visual inconsistency)  
**Evidence:** first real Start-menu render showed the default WPF white scrollbar; the Studio frame was light against the black shell.  
**Fix:** shared themed scrollbar dictionary merged by both windows; DWM dark title bar on Windows 10 and caption/text/border colours on Windows 11 22000+. Failures are non-fatal.  
**Evidence:** re-rendered Start menu uses the muted thumb; Studio screenshot shows a dark frame on Windows 10.

## Fixed in the 2026-12-12 stability pass

### BUG-001 — Settings and runtime state were written non-atomically

**Severity:** P0 (data loss)  
**Evidence before:** `Teshii Studio.ps1:68` (`Save-Settings` used `Set-Content`), `:124` (`widgets.json`), `:341` (`widget-packs.json`), `:837` (palette cache), `:1282` (`crosshair.json`), `:1811` / video builder (`last-applied.json`). `Crosshair.ps1:30` silently swallowed a corrupt config.  
**Impact:** A crash, full disk, or concurrent write could truncate settings; a malformed file silently reset the UI and was then overwritten.  
**Fix:** Added UI-free `Teshii.Storage.ps1` with:
- `Write-Utf8FileAtomic` (`Teshii.Storage.ps1:7`) — temp file on the same volume, serialized lock, `File.Replace` backup, safe no-backup path.
- `Write-JsonFileAtomic` (`:55`) — serializes, validates JSON, refuses empty output, and does not replace a good `.bak` with a corrupt current file.
- `Read-JsonFileWithRecovery` (`:85`) — quarantines corrupt files as `.corrupt-<timestamp>` and recovers `.bak`.

Converted settings, widgets, widget packs, crosshair, custom cursor, notes, Rainmeter options/palette, photo `last-applied`, video `last-applied`, and car scene writes.  
**Regression tests:** `tests/Storage.Tests.ps1` — write/backup, corrupt recovery, backup preservation, empty write refusal. All pass.

### BUG-002 — Invalid/short source could be copied into `loop.mp4`

**Severity:** P0 (mislabeled wallpaper / broken apply)  
**Evidence before:** `Build-VideoWallpaper.ps1` had `Copy-Item $source $loop -Force` for `$duration -lt 2` and again on encode failure. A WebM/MKV or incompatible codec could therefore be published as `.mp4`.  
**Impact:** Lively could receive a file with the wrong container/codec; the failure looked successful and could replace a working wallpaper.  
**Fix:** Every path now goes through FFmpeg. Clips shorter than 2 s repeat (`-stream_loop`) and are re-encoded; normal clips use filter-based crossfade; the original is never copied as the loop. Output is probed after encoding and again after publishing.  
**Regression tests:** `tests/VideoBuilder.Tests.ps1` — 1.4 s clip becomes a valid 4 s H.264 file; 6 s silent clip becomes valid H.264 with no audio stream.

### BUG-003 — No post-encode validation; failures could leave a published loop

**Severity:** P0 (corrupt output / false success)  
**Evidence before:** Old builder relied on the FFmpeg exit code and `Test-Path`; it did not probe codec, dimensions, duration, or audio.  
**Fix:** `Assert-FinalVideo` checks readable duration, dimensions, even width/height, and H.264. Encoding uses `loop.tmp.mp4`; `last-applied.json` and the library file are only published after validation. The corrupt-source test leaves no `.mp4` in the output library.  
**Regression test:** `fails visibly for a corrupt source and leaves no published loop`.

### BUG-004 — Thumbnail used a hardcoded 1 s seek

**Severity:** P1 (blank/failed thumbnail on short clips)  
**Evidence before:** `ffmpeg -ss 1 -i $loop ...` in the old builder. Clips shorter than 1 s produced no frame.  
**Fix:** Seek at `min(1.0, max(0.05, duration / 2))`, then retry at 0 s; validate JPEG signature/size before publishing.  
**Evidence:** Short-clip test builds a thumbnail; normal silent test asserts `thumbnail.jpg` exists.

### BUG-005 — `last-applied.json` was written after unchecked apply

**Severity:** P0 (false success / state corruption)  
**Evidence before:** Video builder called `& $LivelyExe setwp --file $Library` then immediately wrote `last-applied.json`; car builder did the same and started a hardcoded executable path. The poll then trusted the file.  
**Impact:** The UI could claim the wallpaper was applied when Lively was missing, refused the file, or was still starting.  
**Fix:**
- Video and car builders detect Lively dynamically, start it through the real launch target, wait for the process, check `setwp` exit code, retry once, and only then write `last-applied.json` atomically.
- The Studio poll (`Teshii Studio.ps1`, `$script:poll.Add_Tick`) confirms the applied timestamp is newer than the job start; otherwise it reports failure and does not update the theme/status as success.
- Job poll has a 45-minute timeout and records timeout vs completion distinctly.

### BUG-006 — Widget ZIPs allowed path traversal and executable content

**Severity:** P0 (arbitrary code execution / filesystem escape)  
**Evidence before:** The old import used `Expand-Archive`/direct extraction without entry validation.  
**Fix:** `Expand-ZipSafe` (`Teshii.Storage.ps1:178`) validates every entry before extraction:
- absolute/drive paths, `..`, invalid Windows characters, control characters, trailing dots/spaces, reserved device names, ADS (`:`)
- duplicate targets, path escaping the staging folder
- entry-count, per-entry/total size, and compression-ratio limits
- executable/script/plugin extensions (`.exe`, `.dll`, `.ps1`, `.bat`, `.js`, `.reg`, etc.) blocked with an explicit trust message

**Regression tests:** normal extraction; traversal blocked; `.exe` blocked; entry-count limit. All pass.

### BUG-007 — Widget pack download blocked the UI thread

**Severity:** P0 (UI freeze)  
**Evidence before:** `Download-WidgetPack` called `Invoke-WebRequest` synchronously with a 60 s timeout on the UI dispatcher.  
**Fix:** Download runs in `Start-Job`; `Complete-WidgetDownload` polls it, enforces a 5-minute timeout, validates the file, installs through `Install-WidgetArchive`, reports real success/failure, and cleans the job/temp file. Closing the window stops/removes an owned download job.

### BUG-008 — Hardcoded Lively/Rainmeter/TranslucentTB locations and blanket process kills

**Severity:** P0/P1 (broken optional dependency / killing unrelated processes)  
**Evidence before:** `Teshii Studio.ps1:1690`, `:1697`, `:1706` used `Get-Process TranslucentTB | Stop-Process -Force`; `:1720`, `:1796` called a hardcoded `$LivelyExe`; `Get-LivelyInstall` did not exist.  
**Fix:**
- `Get-LivelyInstall`, `Get-RainmeterInstall`, `Get-TranslucentTbInstall` in `Teshii.Storage.ps1` detect standalone/Store installs, manifest app IDs, settings paths, and versions.
- Studio uses `$script:Lively`, `$script:Rainmeter`, `$script:TranslucentTb`.
- TranslucentTB stop/status only considers the detected install (Store package path or detected standalone exe); a missing dependency disables the controls with a reason instead of crashing.
- `Open-Lively` and `Use-OldWallpaper` report missing files/dependencies.

### BUG-009 — Background jobs could hang forever and were not cleaned up

**Severity:** P1 (stuck UI / orphan process)  
**Evidence before:** poll only acted on `Completed`/`Failed`/`Stopped` and had no timeout; close did not stop jobs.  
**Fix:** `$script:jobTimeoutMinutes = 45`; poll stops timed-out jobs, logs the timeout, clears the busy bar, and refuses to claim success without `last-applied.json` confirmation. `Closed` stops/removes owned jobs, stops timers, and releases the mutex. `-Test` skips the single-instance mutex so smoke tests remain reliable.

### BUG-010 — Personal runtime files were tracked in Git

**Severity:** P1 (privacy / accidental overwrite)  
**Evidence before:** tracked `settings.json`, `widgets.json`, `crosshair.json`, `custom-cursor.json`, `last-applied.json`, `notes.txt`, `pinned.json`, `wallpaper-palette.json`, `Cursors/Drawn/*`.  
**Fix:** `git rm --cached` for those paths, `.gitignore` entries added. Local files were verified still present. Setup repair now skips `Cursors\Drawn` so packaged installs cannot overwrite user cursor art.

### BUG-011 — Setup did not copy the new storage library

**Severity:** P0 (installed app cannot start)  
**Evidence before:** `Setup.ps1:963-967` core file list omitted `Teshii.Storage.ps1`.  
**Fix:** added `Teshii.Storage.ps1` to the core file list (`Setup.ps1` around line 964).

### BUG-012 — Crosshair settings save could erase a saved drawing on read failure

**Severity:** P0 (user art loss)  
**Evidence before:** `Teshii Studio.ps1:1282` wrote crosshair config directly; the save path re-read the config inside a silent `catch`, then saved an empty drawing if the read failed.  
**Fix:**
- Crosshair config load uses `Read-JsonFileWithRecovery`.
- Save merges the startup drawing from `$script:CrossCfg` (and repairs flattened strokes) instead of re-reading the file.
- Write is atomic and failure is shown in the crosshair status/status bar.
- `custom-cursor.json` loading uses recovery; saving is atomic and the build path aborts if the drawing cannot be saved.

### BUG-013 — Widget/Rainmeter layout failures were silent

**Severity:** P1 (false success)  
**Evidence before:** `Set-IniSectionValues` calls for widget visibility/positions were followed by `catch { }`, then an unconditional "widget on/off" or "arranged" status.  
**Fix:** both paths now report the write failure; `Tidy-Widgets` counts failures and does not claim the layout was saved. `Load-WidgetPack` reports failure to enable a pack in `Rainmeter.ini` instead of claiming success.

## Open defects / not yet fixed

| ID | Severity | Finding | Status |
|---|---|---|---|
| OPEN-001 | P0 | Real Lively live apply/restore was not re-run in this slice; only `-NoApply` media builds and `setwp` exit handling are verified. | `[DONE]` live apply/restore verified after the BUG-029 CLI fix; evidence `p3-video-wallpaper-fixed.json`. |
| OPEN-002 | P1 | FFmpeg progress is not parsed and there is no per-job cancel action. | `[TODO]` |
| OPEN-003 | P1 | Failed apply has no rollback to the previous wallpaper; it only avoids overwriting `last-applied.json` and reports failure. | `[TODO]` |
| OPEN-004 | P1 | PSScriptAnalyzer static check. | `[DONE]` 1.25.0 run: 0 errors, 336 warnings; warning debt remains. |
| OPEN-005 | P1 | Crosshair overlay monitor/DPI handling is still primary-monitor oriented. | `[TODO]` |
| OPEN-006 | P1 | Rainmeter/TranslucentTB writes are not journaled for conflict-aware restore. | `[TODO]` |
| OPEN-007 | P1 | No installer artifact (`iscc` missing) and no release/signing pipeline. | `[BLOCKED]` |
| OPEN-008 | P2 | Monolithic Studio script and mixed Teshii/Mavuika naming remain. | `[TODO]` |
| OPEN-009 | P2 | No SQLite library, provider adapters, queue, profiles, or full startup recovery UI. | `[TODO]` |
| OPEN-010 | P1 | Setup clean-install/upgrade/uninstall was not executed; only the copied-file list was corrected. | `[BLOCKED]` |
| OPEN-011 | P0 (native shell) | Start menu is owned by `Teshii.Studio.exe`; closing Studio ends the shell component. No shell-host process or tray lifecycle. | `[TODO]` |
| OPEN-012 | P1 (native shell) | No taskbar, dock, status bar, running-window watcher, AppBar reservation journal, monitor placement, theme editor/store, package format or recovery UI. | `[TODO]` |
| OPEN-013 | P2 (native shell) | Packaged-app activation is implemented through `explorer.exe shell:AppsFolder\<AUMID>` but was not launched end-to-end in automation. | `[TODO]` verify |
| OPEN-014 | P1 (native shell) | Native preview is framework-dependent, not installed by Setup, unsigned, has no CI and no clean-VM matrix. | `[TODO]/[BLOCKED]` |

## Audit commands

```powershell
git show 7ae2c46:Build-VideoWallpaper.ps1 | Select-String 'Copy-Item|setwp|ss 1|last-applied'
git show '7ae2c46:Teshii Studio.ps1' | Select-String 'Set-Content|Stop-Process -Force|Receive-Job'
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
dotnet build Teshii.slnx -v minimal
dotnet test tests\Teshii.Tests\Teshii.Tests.csproj -v minimal
Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error,Warning
```

The parser check, Pester suite, .NET tests, analyzer run and smoke evidence are recorded in `TEST_REPORT.md`. The native shell's supported/unsupported matrix is in `COMPATIBILITY.md`.
