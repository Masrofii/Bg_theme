# Evidence — shell completion pass (2026-12-13)

Commit at capture time: `2da835e` plus the working-tree shell changes.  
Host: Windows 10 Pro 22H2, 1920×1080, DPI 100%.

The Windows session was locked by `LogonUI` during this pass. Full-screen
`CopyFromScreen` captures fail with “The handle is invalid”, so the image files
below are real `PrintWindow` renders of the live ShellHost windows. They are not
mockups or design previews. Desktop-level before/after screenshots remain
blocked until the session is unlocked.

## Images

| File | What it shows |
|---|---|
| `start-hotkey.png` | Teshii Start opened through the real registered `Ctrl+Alt+Shift+S` path: 4 real pins, 327 installed apps, search, clock and footer. |
| `start-installed.png` | The same Start menu served by the **installed** `resources\shell\Teshii.ShellHost.exe` (pid 41544), not the developer build. |
| `start-list-fixed.png`, `start-compact.png`, `start-list.png` | Live grid/list/compact layout switches and the fixed status/footer layout. |
| `start-pinned.png`, `start-window.png` | Earlier hosted Start captures with real pins/icons. |
| `dock-icons.png`, `dock-grouped.png`, `dock-mode.png` | Floating dock with real pinned/running icons grouped by process. |
| `taskbar-mode.png`, `taskbar-with-topbar.png` | Full-width taskbar layout (1920×70) with the top menu bar present. |
| `topbar-live.png` | Menu bar with the real foreground app title, clock, network/volume and status glyphs. |
| `start-repro.png` | Empty first-open reproduction (indexing) that motivated the catalog preload fix. |

## JSON runtime evidence

| File | Key result |
|---|---|
| `p1-shell-runtime.json` | Native mode hides all overlays and rejects `start.show`; enhanced restores them; custom accepts hide-native; pin round-trip 4→3→4; AppBar 1080→1010→1080; prior auto-hide preserved on mode exit. |
| `p1-hotkeys.json` | Launchpad and Start registrations both `true`; posted `WM_HOTKEY` toggled Start visible→hidden and Launchpad visible→hidden. |
| `p1-multibar.json` | Top bar reserves 32 px, dock taskbar 70 px, both 102 px; maximized Notepad shrinks 1096→1064→994 and returns to 1096; released work area 1080. |
| `p1-explorer-restart.json` | AppBar reservation and host process survived an Explorer restart (same pid 41544); reserved height unchanged at 998 px during the test; restored afterwards. |
| `p1-installed-runtime.json` | Installed host answers status, opens Start, returns 6 catalog matches for `note`, and hides Start. |

## Reproduce

Developer host:

```powershell
dotnet build src\Teshii.ShellHost\Teshii.ShellHost.csproj -c Debug
src\Teshii.ShellHost\bin\Debug\net10.0-windows10.0.19041.0\Teshii.ShellHost.exe
powershell -File C:\Users\Administrator\AppData\Local\Temp\opencode\p1-hotkey-test.ps1
```

Installed host:

```powershell
$env:LOCALAPPDATA\Teshii Studio\resources\shell\Teshii.ShellHost.exe
& "$env:LOCALAPPDATA\Teshii Studio\resources\backend\Teshii.Api.ps1" -Action shell_status
```

The installed apphost must be a complete self-contained publish. Mixing a
framework-dependent build into a folder that still contains an older
self-contained runtime starts a process with no windows and no IPC pipe; see
BUG-023 in `BUG_AUDIT.md`.
