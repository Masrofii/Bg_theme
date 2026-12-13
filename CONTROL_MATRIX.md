# CONTROL_MATRIX — task-final shell/Studio pass

Date: 2026-12-13  
Scope: controls added or materially changed in the task-final pass. Legacy wallpaper/theme/Start/crosshair/profile/download controls are unchanged unless listed here.

Every Studio action returns the same `{ok, data, error, detail, warnings}` envelope in dev and packaged mode. “Verified” means the effect was read back from Windows, ShellHost IPC, or a real render/capture; it is not inferred from a button state.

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
| Dock AppBar reservation | The dock is an always-on-top overlay; it does not reserve work area. |
| Multi-monitor overrides | ShellHost uses the primary work area only. |
| Signed installer / CI | No certificate or workflow in this environment. |
