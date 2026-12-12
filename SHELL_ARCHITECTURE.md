# SHELL_ARCHITECTURE

Last updated: 2026-12-13  
Scope: the native C# desktop shell preview. The PowerShell studio remains the shipping frontend for features not listed here.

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

There is no separate shell host, taskbar, dock, pinned-app service, running-window tracker or recovery page yet.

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
