# CONTROL_MATRIX — task-final shell/Studio pass

Date: 2026-12-13  
Scope: controls added or materially changed in the task-final pass. Legacy wallpaper/theme/Start/crosshair/profile/download controls are unchanged unless listed here.

Every Studio action returns the same `{ok, data, error, detail, warnings}` envelope in dev and packaged mode. “Verified” means the effect was read back from Windows, ShellHost IPC, or a real render/capture; it is not inferred from a button state.

## 0. Shell completion pass (2026-12-13)

Those rows are the authoritative status for the `task-shell-completion.txt` P1 work.

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Shell mode `native` / `enhanced` / `custom` | `shell_mode` → ShellHost `shell.mode` | Normalizes the mode, enforces `hideNativeTaskbar=false` outside custom, applies all window visibility. | Native made all six visibility flags false and returned a real error for `start.show`; enhanced restored dock/menu bar/widgets; custom accepted hide-native. `p1-shell-runtime.json`. |
| Native taskbar auto-hide | `shell_taskbar_autohide` → `taskbar.autohide` | Calls `SHAppBarMessage(ABM_SETSTATE)` and waits for `ABM_GETSTATE` readback. | Requested on/off read back as `state=1/0`; leaving custom restored the user's captured prior value (`preserved=true`). |
| Dock ↔ taskbar layout | `shell_patch` → `config.patch` (`dock.layout`) | The existing ShellHost dock window switches between floating dock and bottom full-width taskbar; pins, running apps and clock survive. | Taskbar capture 1920×70 with real icons; dock capture 1313×96. `taskbar-with-topbar.png`, `dock-icons.png`. |
| Dock position / icon size / opacity / labels / clock / auto-hide | `shell_patch` (`dock.*`) | Recursive JSON merge, live reapplied window, saved config. | Values read back from `config.get`; taskbar-mode icon/label change visible in the capture. |
| Reserve dock work area | `shell_patch` (`dock.reserveSpace`) | Registers the taskbar strip as a real AppBar and reserves the monitor edge. | Work area height 1080 → 1010; maximized Notepad 1096 → 1026; release returned both to 1080/1096. `p1-multibar.json`. |
| Reserve menu-bar work area | `shell_patch` (`topBar.reserveSpace`) | Same AppBar service for the top edge. | Work area top 0 → 32, height 1080 → 1048; with dock also reserved, work height 978 and maximized height 994. Release returned 0/1080. |
| AppBar after Explorer restart | none (OS teardown) | AppBar reservations and host windows survive shell restart. | Same host pid 41544 and unchanged 998 px reserved height before/after; restored afterwards. `p1-explorer-restart.json`. |
| Open / close Teshii Start | `shell_start`, `shell_start_hide` → `start.show/hide` | Shows/hides the hosted WPF Start; `start.show` is gated in native mode. | `visible=true` then `false`; installed host served both; native mode returned the explicit gating error. |
| Start layout / width / height / icon size / opacity | `shell_patch` (`start.*`) | Live WPF re-layout of the hosted window. | `list` read back and rendered; `compact` rendered; restored `grid`. `start-list-fixed.png`, `start-compact.png`. |
| Start pins (add, remove, reorder) | `start_pin`, `start_unpin`, `shell_patch` (`start.pins`) | Mutates the real pin list in `shell-host.json` and the live window; reorder is saved explicitly. | 4 → 3 → 4 pins with Notepad round-trip; original order restored. |
| Installed-app search and pin | `start_catalog` → `catalog.search`; `start_pin` | Queries the real `WindowsAppCatalog` and pins the selected launch target. | Query `note` returned 6 real apps (Notepad, OneNote, OneNote for Windows 10, Sticky Notes, …), Notepad first. |
| Start global hotkey | `shell_patch` (`start.hotkey`) + `RegisterHotKey` | Registers a second global gesture alongside Launchpad; status reports each registration. | `Ctrl+Alt+Shift+S` registered `true`; `WM_HOTKEY` toggled Start open/closed and Launchpad open/closed. `p1-hotkeys.json`. |
| Start tray menu entry | `TrayIcon.BuildMenu` → `OnWindowCommand("start")` | Adds “Open Teshii Start” to the real notification-area menu. | Code path present; not separately clicked in this pass. |


## 0b. Theme / media / recovery verification (2026-12-13 evening)

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Theme apply → shell overlays | `theme_apply` → backend `Invoke-ThemeApply` → ShellHost `theme.set` (`theme`, `palette`) | Maps the Studio palette into `PaletteConfig`; `ShellPalette.Resolve` recolors dock, hosted Start, menu bar, Now Playing and spectrum. If the host is not running the apply starts it itself and reports `shell.started=true` (BUG-031 fix); a failure is reported as an error on the shell block, never a fake success. | Crimson apply changed the host to `crimson` with `#FFE61C1C` accent and visibly recolored dock/Start/top bar; Wallpaper restore returned `liquid-glass` and the wallpaper accent. Dev and installed hosts both served it. `p2-theme-runtime.json`, `p2-installed-theme.json`, `theme-before-*`, `theme-after-*`, `start-installed-crimson.png`. |
| Theme apply after reboot (host stopped) | `shell_stop` → `theme_apply` | The apply now wakes the stopped host on its own before the palette push; the shell block reports `live=true, started=true` with a fresh host pid. | Host stopped via `shell_stop` (`stopped=true`), then `theme_apply Wallpaper` returned `ok=true`, `shell.live=true`, `shell.started=true`, accent `#378AC8`, new host pid; autostart Startup shortcut in place for the next boot. `theme-app-fixed.json`, `theme-app-probe.json` (pre-fix), `theme-app-shell-after.png` (live desktop with host overlays). |
| Theme Studio page initial selection | `ThemeStudioPage.tsx` | Selects the saved `settings.theme` only when it is a registered theme name, otherwise the first preset; "Obsidian" (a Studio appearance) is no longer a fallback, so Apply can no longer fail with "Unknown theme". | `tsc --noEmit` exit 0; probe pre-fix showed `apply_Obsidian` failing `ok=false` while every registered name applied. `theme-app-probe.json`. |
| Theme `Custom` with request palette | `theme_apply {name:Custom, custom:{...}}` | Uses the supplied palette in the same call (stale-read fix) and pushes the derived shell palette. | Wallpaper-extracted palette `#378AC8` applied in one call; shell surface `#BC0B1115`, gold `#C7D5E0`; restored exactly. `p2-custom-theme.json`, `custom-before-dock.png`, `custom-after-dock.png`. |
| Palette extraction | `theme_extract` | Reads the active wallpaper thumbnail/source and returns accent/gold/panel triplets + hex + source path. | Live source `Wallpapers\Photos\alpine-dusk.jpg`; returned `55,138,200` / `199,213,224` / `11,17,21`, `#378AC8`. `p2-custom-theme.json`. |
| `autoCursor` / `autoCrosshair` / `startAccent` follow toggles | `settings_update` + `theme_apply` | When false, theme apply skips that cascade; when true it performs it. | All three set false: apply skipped cursor/crosshair/start accent and still returned the palette and shell theme. Toggles restored to `true` and the prior theme reapplied. `p2-theme-toggles.json`. |
| `autoTheme` wallpaper cascade | `settings_update {autoTheme:false}` + `wallpaper_apply` | When off, the wallpaper changes but no theme or shell palette is applied; when on, the extracted theme/palette follows the wallpaper. | With `autoTheme` false, `sample-cyber-tokyo` changed the real registry wallpaper (`verified=true`) while `theme`/`palette` returned null and both the Studio theme and installed host palette stayed exactly `Wallpaper` / `#378AC8`. Restoring Alpine Dusk and re-enabling the toggle returned the original state. `p2-autotheme.json`. |
| Now Playing transport | ShellHost `media.status`, `media.command` | Real GSMTC session; play/pause/next/previous/seek only when the source advertises support. | Edge/YouTube track reported and captured, pause returned `status=paused`, play returned `playing`; position advanced. `p3-media-spectrum.json`, `media-nowplaying.png`. |
| Audio Spectrum | ShellHost `spectrum.status` | Live WASAPI loopback FFT; bands, RMS/peak, frame counter, device/sample rate. | FxSound device at 48 kHz, 40 bands (26 non-zero), frames advanced between two reads, RMS changed with the audio. `p3-media-spectrum.json`, `spectrum-live.png`. |
| Cursor apply / previous restore | `cursor_apply`, `cursor_restore mode=previous` | Fresh HKCU journal per apply → scheme write → registry readback → rollback on mismatch; restore imports and verifies. | Wallpaper → Mono changed Arrow/Hand/scheme and read back `verified=true`; previous restored all three exactly. `p3-cursor-apply-fixed.json`. |
| Photo wallpaper apply / restore | `wallpaper_apply` | Copies/sets the real desktop wallpaper via `SystemParametersInfoW`, updates `last-applied.json`, and applies the extracted theme. | `sample-cyber-tokyo` changed both `HKCU\Control Panel\Desktop\Wallpaper` and `SPI_GETDESKWALLPAPER`; restore returned `sample-alpine-dusk` in both and the active library id matched. `p3-wallpaper-runtime.json`. |
| Video wallpaper apply / restore | `wallpaper_apply` (Lively project) | Launches Lively when needed, runs `setwp` through a redirected CLI helper, verifies the real `WallpaperLayout.json`, records the project, and rolls back on failure. | `6-dx1nmEMto` returned `verified=true` in ~10 s; layout listed `teshii-6-dx1nmEMto` on monitor 1 at 1920×1080; restore cleared the layout and returned both wallpaper APIs to Alpine Dusk. Lively was left stopped. `p3-video-wallpaper-fixed.json`. |
| AppBar release on host quit | ShellHost lifecycle | Graceful quit must release reserved edges; restart re-registers persisted reservations. | With taskbar layout reserved, work height 1080 → 998; quit → 1080; restart → 998; disabling restored the baseline. `p4-appbar-recovery.json`. |
| AppBar after forced kill | OS + next host start | A hard process kill must not strand the work area. | Immediately after `Stop-Process -Force` the stale edge could still read 998 for under a second; Explorer reclaimed it by the 1.1 s sample (1080) and it stayed full through 30 s. A clean start with no reservation kept 1080; restarting with taskbar mode re-reserved 998. `p4-forced-kill-wait.json`, `p4-forced-kill-baseline.json`. |
| Corrupt config recovery | ShellHost config load | Invalid `shell-host.json` is quarantined (`*.corrupt-<timestamp>`), defaults load, and status reports a clear warning. | 48-byte truncated JSON: host answered IPC, `configLoadWarning` named the JSON error, theme Obsidian / mode enhanced defaults loaded, original bytes preserved in quarantine; restored file loaded with no warning. `p4-config-recovery.json`. |
| NSIS repair / upgrade | Setup `/S` with Studio + ShellHost running | Pre-install hook stops ShellHost; the template's Restart Manager check closes Studio; setup replaces the damaged backend and shell files. | Damaged `20-Wallpapers.ps1` was restored to the source hash, setup `exit=0`, both processes were stopped by the installer, and the repaired installed host answered IPC with `bootstrap.ok=true`. Config and settings hashes were unchanged. Repeated against the final setup: backend and host hashes matched the source, `status.ok`/`bootstrap.ok` were true. `p4-installer-repair-uninstall.json`, `p4-final-repair.json`. |
| NSIS uninstall | Uninstaller `/S` with Studio + ShellHost running | Pre-uninstall hook stops ShellHost; the generated check closes Studio; post-uninstall hook removes the app-owned resources tree and the install directory. | `exit=0`; directory absent from the first 1-second sample through 30 s; uninstall key and Start shortcut gone; both processes stopped. Config and settings survived with identical hashes. `p4-uninstall-leftovers.json`. |
| NSIS reinstall + installed runtime | Setup `/S`, then installed `Teshii.ShellHost.exe` and `teshii-studio.exe` | Reinstall restores the payload without touching user data; the installed backend and host serve the same actions as the dev tree. | `exit=0`; host pipe ready; Start search returned 6 real matches, Enhanced mode opened the hosted Start (captured), Crimson apply changed the installed host to `crimson`/`#FFE61C1C`, and exact theme/cursor/palette restore passed. Cursor Mono apply/restore and video apply/restore also passed through the installed API. `p4-installed-validation.json`, `installed-start-before.png`, `installed-start-crimson.png`. |

## 1. Taskbar Studio

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Surface material cards (Acrylic/Blur/Clear/Opaque) | `taskbar_set.style` → TranslucentTB JSON | Rewrites the desktop `accent` block, restarts TranslucentTB and reads it back. | `acrylic`/`#101418`/alpha 210 returned `verified=true`. |
| Taskbar tint / Tint alpha | `taskbar_set.color`, `.alpha` | Writes a real `#AARRGGBB` tint; alpha is not fixed at 70%. | File readback matched the requested tint and alpha. |
| Icon alignment (Centered/Left) | `taskbar_set.alignment` | Writes/readbacks `TaskbarAl` only on Windows 11. On Windows 10 the control is disabled with the actual build reason. | Host build 19045 reports `supported=false`; no false success. |
| Visible window / maximized / Start / Search / Task View / battery saver | `taskbar_set.contexts.*` | For each context: enable, material, tint, alpha, blur radius, peek and surface line written through the comment-preserving block parser. | All context values are read back; mismatches are returned as warnings and downgrade the result. A `visibleWindow` write with blur radius 17, peek and line read back exactly those values and returned `verified=true`. |
| Restore Windows default | `taskbar_restore mode=windows` | Restores the initial TranslucentTB snapshot/defaults and restarts it. | Restore path exists; previous-journal restore returned `restored=true` in the acrylic test. |
| Dock position / icon size / opacity / magnification / enabled | `taskbar_set.dock` → ShellHost `config.patch` | Recursive merge into `shell-host.json`, live dock window reapplied, settings saved. | Dock render showed real icons and layout; preset state readback matched. |
| Apply taskbar style | `taskbar_set` | One transaction: contexts, alignment gate, dock patch, translucency restart, file readback, pixel sample. | Real result banner and `verified` state recorded in TEST_REPORT. |
| Desktop shell switches: Now Playing, Audio Spectrum, Dock, Menu bar, Launchpad | `shell_set_widgets` → `widgets.set` | Shows/hides the real ShellHost windows. Player/Visualizer also deactivate legacy Rainmeter skins. | `shell-audit.mjs` toggled Menu bar off/on through the UI and confirmed the live host state each time. |
| Start with Windows | `shell_autostart` | Creates/removes the current-user Startup shortcut for `Teshii.ShellHost.exe`. | Shortcut path reported by `shell_status`; no elevation/service. |
| Open Launchpad | `shell_launchpad` | Toggles the real searchable Launchpad window. | UI click made `modules.launchpad.visible=true`; a second call closed it. |
| Restart host / Stop host | `shell_restart`, `shell_stop` | Kills and restarts the persistent host, or stops it; Studio remains open. | UI restart returned a new live pid; stop path is implemented. |
| macOS-inspired presets | `shell_preset` → `config.patch` | Applies theme + Now Playing + Spectrum + Dock + Menu bar + Launchpad geometry live. | `liquid-glass` applied and returned normalized state; dock/Launchpad/top bar captured. |
| Windows settings / Install TranslucentTB | `open_uri` / `open_target` | Opens the real Settings page or TranslucentTB launch target. | Allowlisted URI/path guards; no fake install. |

## 2. Widget Studio (native modules)

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Player toggle | `widgets_toggle` → ShellHost + Rainmeter | Enables Now Playing in ShellHost; legacy Player skin is deactivated when native is available. | UI/API toggle verified with source metadata/artwork/transport. |
| Visualizer toggle | `widgets_toggle` → ShellHost + Rainmeter | Enables the WASAPI spectrum widget; legacy Visualizer skin is deactivated. | Non-zero bands and RMS observed with real loopback audio. |
| Widget position/style (other widgets) | existing `widget_position` / `widgets_apply` | Rainmeter `!Move` and shared `Options.inc`, unchanged. | Legacy suite/previous tests still pass. |

## 3. Cursor Studio

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Pack Apply | `cursor_apply` | HKCU snapshot journal → scheme synthesis → registry write → readback → rollback on failure. | Cupertino Arrow/Hand/scheme read back; `verified=true`. |
| Shape Apply (Blade/Cross/Dot/Ring) | `cursor_apply shape=...` | Same transaction for the selected shape. | Bootstrap lists real `previewPath` per shape; Cupertino variants generated. |
| Previous | `cursor_restore mode=previous` | Imports the journal snapshot and verifies it, then consumes the journal. | Restored `Teshii Ember` and deleted `cursor-journal.json` after `verified=true`. |
| Windows backup | `cursor_restore mode=windows` | Imports the preserved original Windows cursor backup. | Backup path is reported by the backend; not destructive to the journal path. |
| Draw grid → Save & apply drawn cursor | `cursor_save_drawn` | Writes `custom-cursor.json`, rebuilds `Cursors\Drawn`, applies through the same verified path. | Builder output check + apply path; existing editor flow retained. |
| Pack thumbnails | bootstrap `previewPath` + `/api/file` | Real decoded `.cur` PNG, not a generic glyph. | 41/41 entries expose previews; UI capture shows distinct images. |

## 4. Settings

| Control | Action / path | Real effect | Verified |
|---|---|---|---|
| Studio appearance cards (Obsidian, Cupertino Light, Cupertino Dark, Liquid Glass, Graphite) | `settings_update.appearance` | Persists to `settings.json`; applies CSS variable palette to the Studio document only. | 5 appearances × 14 routes = 70/70 computed-color checks; reload persistence checked. |
| Automation toggles | `settings_update` | Existing Windows automation flags; unchanged. | Legacy UI smoke. |
| Reinstall samples | `samples_install` | Copies the six bundled scene files. | UI smoke pass. |

## 5. ShellHost direct behavior

| Surface | Real source | Guarantee |
|---|---|---|
| Now Playing | Windows GSMTC selected session | No synthetic track. Artwork is the source thumbnail, cached locally; controls are only enabled when the source reports them. |
| Progress/seek | GSMTC timeline | Displayed only when the session exposes a timeline; seek command forwarded when supported. |
| Audio Spectrum | WASAPI shared-mode loopback | 2048-sample FFT, 8–64 log bands, peaks/RMS; paused audio legitimately renders zero. |
| Dock | Pinned config + running-window tracker | Click launches/activates a real process/window; running state comes from Windows, not a fixture. |
| Menu bar | Active-window tracker + GSMTC + clock/status probes | Displays live values; no remote data. |
| Launchpad | Start-menu `.lnk`/`.url`/packaged catalog | 327 real entries with shell icons; search filters the real list. |
| IPC | `\\.\pipe\Teshii.ShellHost.v1` | Current-user named pipe, versioned, 4 MB cap, one JSON request/response per connection. |

## 6. Deliberately disabled or not exposed

| Item | Reason |
|---|---|
| Native centered taskbar on Windows 10 | `TaskbarAl` is a Windows 11 setting; the control is disabled and the custom dock is offered. |
| Dock AppBar reservation | The dock defaults to an always-on-top overlay; `dock.reserveSpace` can opt into a real AppBar edge, but the floating dock does not reserve work area by default. |
| Multi-monitor overrides | ShellHost uses the primary work area only. |
| Signed installer / CI | No certificate or workflow in this environment. |
