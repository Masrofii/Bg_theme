# SHELL_ARCHITECTURE

Last updated: 2026-12-13  
Scope: the native C# desktop shell preview and the persistent `Teshii.ShellHost.exe` delivered with Teshii Studio 2.0. The PowerShell studio remains the shipping frontend for features not listed here.

> Sections 1–10 describe the earlier `Teshii.Studio.exe` native preview and the design intent recorded before it was built. The delivered persistent shell host and Studio integration are in **§11**; where the two disagree, §11 is authoritative.

## 1. What exists today

```text
Teshii.Studio.exe (Teshii.App)
  ├─ single-instance Studio window
  │    ├─ fixed navigation sidebar
  │    ├─ scrolling page host
  │    │    ├─ Overview        real catalog count + dependency state
  │    │    ├─ Start Menu      layout/behaviour editor + hotkey
  │    │    ├─ Appearance      15 built-in themes, live apply
  │    │    └─ Diagnostics     read-only environment inventory
  │    └─ hotkey owner (RegisterHotKey)
  └─ StartMenuWindow (Teshii.Shell.StartMenu)
       ├─ real Windows application catalog
       ├─ search + keyboard selection
       ├─ launch success/failure
       ├─ clock, refresh, Windows app-list fallback
       └─ shared theme resources
```

There was no separate shell host when this native preview was written. The delivered host is described in §11 and supersedes the "planned" lifetime notes below.

## 2. Component contracts

| Contract | Implementation | Notes |
|---|---|---|
| `IAppCatalog.LoadAsync` | `WindowsAppCatalog` | Enumerates real Start-menu shortcuts and `Get-StartApps` packaged apps; returns warnings, never invents rows. |
| Catalog cache | `CachingAppCatalog` | Two-minute snapshot; explicit `Invalidate()` for the Overview refresh button. |
| `IAppLauncher.LaunchAsync` | `ShellAppLauncher` | Shortcut/URL via shell; packaged AUMID via `explorer.exe shell:AppsFolder\…`. Returns a real outcome. |
| `ISettingsStore` | `AtomicJsonSettingsStore` | Atomic save, `.bak`, quarantine, named mutex, recovery warning. |
| Themes | `ThemeRegistry` + `WpfThemeResources` | Declarative tokens, 15 definitions, frozen brushes, DWM chrome. |
| Hotkey | `HotkeyParser` | Explicit grammar + `RegisterHotKey`/`UnregisterHotKey`; conflict is reported and the previous shortcut is restored. |
| Environment | `WindowsEnvironmentProbe` | OS build, edition, runtime, PowerShell, Lively/Rainmeter/FFmpeg, data/settings/legacy paths, primary screen. |

## 3. Start menu data flow

```text
open request (hotkey, sidebar button, Overview, Start Menu page)
  → reuse hidden window or construct a new one with active theme/settings
  → ShowMenu()
      ├─ clear search
      ├─ apply saved width/height/row height/opacity/clock
      ├─ Show + Activate + focus search or list
      └─ first open: LoadAsync()
           ├─ per-user Start-menu Programs
           ├─ all-user Start-menu Programs
           ├─ deduplicate by display name
           └─ Get-StartApps packaged AUMIDs
  → user types: filter name + category in memory
  → arrows: move selection, list scrolls selected row into view
  → Enter: launch; Escape: hide; deactivation: hide
  → launch failure: keep menu open, show the Windows error
```

`Refresh` reloads the catalog without closing the menu. The footer always names the real result count, including warnings from partial discovery.

## 4. Theme and chrome

The same resource keys (`TeshiiBackgroundBrush`, `TeshiiSurfaceRaisedBrush`, `TeshiiAccentBrush`, `TeshiiMutedBrush`, corner radii, font, item height) are consumed by both windows. Applying a theme writes settings first, then updates resources; a failed write leaves the old theme active.

`WindowChrome` applies:

- immersive dark mode on Windows 10;
- caption, text and border colours through DWM on Windows 11 22000+;
- silent fallback on older builds or when DWM refuses.

The scrollbar style lives in `Teshii.Shell.StartMenu/Theming/Controls.xaml` and is merged by both the Studio application and the Start menu window.

## 5. Settings and recovery

`%LOCALAPPDATA%\TESHIISAN\Data\studio-settings.json` currently stores:

```json
{
  "themeId": "teshiisan-crimson",
  "startMenu": {
    "width": 640,
    "maxHeight": 700,
    "itemHeight": 52,
    "opacity": 0.97,
    "showIcons": true,
    "showCategories": true,
    "searchOnOpen": true,
    "showClock": true,
    "hotkey": "Ctrl+Alt+Space"
  },
  "libraryRoot": null
}
```

Safety properties:

- temp file + atomic replace, previous file kept as `.bak`;
- per-path mutex serializes concurrent Studio/settings writers;
- corrupt or empty main file quarantined, `.bak` recovered, warning surfaced;
- theme id and numeric ranges normalized;
- shortcut grammar validated before registration;
- no settings write on read-only startup.

There is no shell-state journal yet: taskbar/dock/startup state cannot be rolled back as a transaction.

## 6. Lifetime and failure behavior

- `App` owns a single-instance mutex and activates the existing Studio on a second launch.
- `MainWindow` owns the hotkey registration and the Start menu window.
- Closing the Studio unregisters the hotkey, shuts down the Start menu and exits.
- `--smoke-test` skips the mutex, opens the Studio, briefly opens the Start menu and exits; failures are logged to `%LOCALAPPDATA%\TESHIISAN\Logs\studio.log`.
- Startup failures show a message box (except smoke mode) and exit non-zero in smoke mode.

This lifetime is the main blocker for replacing Explorer-adjacent components: a Start menu that disappears when the Studio closes is not a shell.

## 7. Planned shell host

The next structural step is a dedicated per-user shell host:

```text
Teshii.ShellHost.exe (no visible main window)
  ├─ owns Start menu, taskbar, dock, hotkey, tray icon
  ├─ watches running windows and monitor/work-area changes
  ├─ reads/writes shell state journals
  ├─ starts at logon only when enabled
  └─ exposes enable/disable/restart to Studio over local IPC

Teshii.Studio.exe
  ├─ edits configuration and themes
  ├─ sends live commands to the host
  └─ can run with the host stopped
```

Design constraints:

- closing Studio must not stop the host;
- disabling a component must remove its windows/AppBar reservation;
- a host crash must not leave reserved screen space or a stuck topmost window;
- no elevation, no Winlogon/boot changes, no Explorer process termination;
- every action must be reversible from the recovery page.

## 8. Planned taskbar and dock

| Concern | Taskbar | Dock |
|---|---|---|
| Placement | bottom/left/right/top, monitor-aware | floating or edge, monitor-aware |
| App model | pinned + running windows, grouped by process/window | pinned launchers, running indicators |
| Activation | minimize/restore/foreground real HWNDs | launch/activate, no fake state |
| Space reservation | AppBar (`SHAppBarMessage`) with cleanup journal | optional exclusive zone or overlay |
| Auto-hide | edge reveal, work-area restore | proximity reveal, click-through gaps |
| Input | click, middle-click, context menu, drag/reorder | click, drag/reorder, scroll |
| Failure | Explorer and Windows remain untouched | falls back to a normal window |

No taskbar/dock code exists yet; these tables are design intent, not implemented status.

## 9. Security and privacy

- The native shell starts at the current user's integrity level and does not request elevation.
- It launches only entries discovered from the current user's Start menu; it does not accept arbitrary command lines from theme/package content.
- Themes are data only. There is no script/plugin execution in `ThemeDefinition`.
- Diagnostics are local, read-only and never uploaded.
- Packaged apps are launched through the Windows shell handler; the app does not extract or modify package content.

## 10. Honest gaps

- Start menu lifetime is tied to Studio.
- No shell host, tray lifecycle, logon task or IPC.
- No taskbar, dock, status bar, pinned apps, running-window watcher or AppBar journal.
- No theme editor, custom theme persistence, `.teshii` store, signing or review flow.
- No recovery UI or shell-state transaction log.
- No multi-monitor/mixed-DPI placement or accessibility/high-contrast verification.
- No installer for the native shell; only `dotnet build` output.

## 11. Delivered persistent ShellHost (task-final)

### 11.1 Process and packaging

```text
Teshii.ShellHost.exe                     self-contained WPF, win-x64
  ├─ App / ShellController               tray icon, hotkey, window lifetime
  ├─ MediaSessionService                 GSMTC metadata, artwork, transport, seek
  ├─ AudioSpectrumService                WASAPI loopback -> FFT bands
  ├─ ShellIpcServer                      named pipe Teshii.ShellHost.v1
  ├─ views
  │    ├─ NowPlayingWindow               artwork, title/artist, progress, transport
  │    ├─ SpectrumWindow                 mirrored bars + peaks, real device label
  │    ├─ DockWindow                     pinned + running windows, magnify, labels
  │    ├─ TopBarWindow                   active app, media, clock, network, volume, battery
  │    └─ LaunchpadWindow                searchable Start-menu catalog, real shell icons
  └─ ShellConfig                         Documents\Teshii\shell-host.json
```

`studio\scripts\prepare-bundle.mjs` runs `dotnet publish -c Release -r win-x64 --self-contained true`
and copies the host to `studio\src-tauri\resources\shell`. The Tauri resource map installs it as
`resources\shell\Teshii.ShellHost.exe`, so the installed app has no .NET SDK/runtime prerequisite.
`21-Shell.ps1` discovers the host in this order: explicit `TESHII_SHELLHOST_EXE`, installed
`resources\shell`, Documents\Teshii\Teshii.ShellHost.exe or `bin`, then repo Release/Debug builds.
The current-user startup shortcut is opt-in through the Studio action `shell_autostart`.

### 11.2 IPC contract

- One request and one response per connection over `\\.\pipe\Teshii.ShellHost.v1`.
- 4-byte little-endian length prefix, UTF-8 JSON, 4 MB payload cap, versioned pipe name.
- The pipe uses the process token's default DACL, scoping it to the current user; no network or
  cross-session endpoint is created.
- Requests: `{ "id", "command", "args" }`; responses: `{ "ok": true, "data": ... }` or
  `{ "ok": false, "error", "detail" }`. Studio actions forward failures; they never invent success.
- Commands include `ping`, `status`, `config.get`, `config.patch`, `config.reload`, `theme.set`,
  `nowplaying.show/hide`, `spectrum.show/hide/start/stop/status`, `media.status/refresh/command/pin`,
  `dock.pin/unpin/refresh`, `launchpad.toggle`, `topbar.show/hide`, `open`, and `quit`.
- `config.patch` performs a recursive merge, normalizes numeric ranges/positions/enums, applies the
  live windows, saves atomically, and returns the normalized state used for readback.

### 11.3 Live media and audio

`MediaSessionService` uses Windows Global System Media Transport Controls. It selects a real session,
publishes only the metadata the source app exposes, caches the real thumbnail under
`%LOCALAPPDATA%\Teshii\ShellHost\artwork`, and forwards play/pause/next/previous/seek. If no session
exists the widget hides its media content and the status reports `providerAvailable=false`; there is no
synthetic track.

`AudioSpectrumService` captures the default render endpoint in WASAPI shared-mode loopback, downmixes
the samples in memory, runs a 2048-sample FFT into 8–64 logarithmic bands, and exposes bands, peaks,
RMS and peak level. Audio is never written to disk. With paused audio the bands legitimately report
zero; the live test used the Windows `Alarm01.wav` loopback and observed non-zero bands and RMS.

### 11.4 Studio wiring

`21-Shell.ps1` exposes `shell_status`, `shell_set_widgets`, `shell_theme`, `shell_preset`,
`shell_launchpad`, `shell_open`, `shell_config`, `shell_autostart`, `shell_stop`, `shell_restart`,
`media_*`, `spectrum_*`, and `dock_*` actions. Bootstrap includes the ShellHost state, and the Widget
page reports the native runtime and visibility. The Player and Visualizer widget toggles drive
ShellHost; the legacy Rainmeter skins are explicitly deactivated and remain a fallback, with a warning
when the native host is unavailable. The four shell presets (`macos-light`, `macos-dark`,
`liquid-glass`, `obsidian`) are applied through the same IPC path, not by editing Studio CSS.

### 11.5 Taskbar path

TranslucentTB's settings file is edited in place through a brace/string-aware block parser so its `//`
comments and unrelated keys survive. Studio writes desktop style/tint/alpha and all six context blocks
(visible window, maximized window, Start, Search, Task View, battery saver), including per-context
material, tint, alpha, blur radius, peek and surface line. It snapshots the original file, validates
JSON before writing, restarts TranslucentTB, reads the file back, samples real taskbar pixels, and
returns `verified`/`saved`/`partial`. `taskbar_restore` returns to the journal or the Windows default.
Native icon alignment is gated to Windows 11 (`TaskbarAl`); on Windows 10 the control is disabled and
the custom dock is the supported centered layout.

### 11.6 Cursor path

`Update-CursorPreview` decodes each installed `.cur` into a real 256 px `preview.png`, and bootstrap
exposes `previewPath` per pack shape. Applying a pack snapshots every HKCU cursor value into
`Documents\Teshii\cursor-journal.json`, writes a scheme, reads every value back, and rolls back to the
snapshot if verification fails. Restore supports the previous journal and the preserved Windows backup.
The Studio page displays decoded thumbnails and reports the readback result instead of assuming success.

### 11.7 Honest gaps in the delivered host

- The dock/top bar are always-on-top overlays, not AppBar-reserved exclusive work areas.
- Placement and sizing assume the primary monitor; mixed DPI is not verified.
- Windows 11 native taskbar alignment is implemented but not exercised on this Windows 10 host.
- The self-contained host increases the installer; it is unsigned, as is the rest of the NSIS package.
- Launchpad indexing reads the current user's Start menu and `Get-StartApps`; it does not pin or remove apps.

