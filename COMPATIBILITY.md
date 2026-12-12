# COMPATIBILITY

Last updated: 2026-12-13  
Scope: the native shell preview and the shipping PowerShell studio.

## Verified host

| Item | Value |
|---|---|
| OS | Windows 10 Pro 22H2, build 19045, x64 |
| Desktop session | Interactive, single user, administrator profile |
| Primary display | 1920×1080, single monitor |
| PowerShell | 5.1.19041.6456 |
| Pester | 3.4.0 |
| .NET SDK | 10.0.405 |
| .NET Desktop runtime | 10.0.8 |
| PSScriptAnalyzer | 1.25.0 |
| Lively | Standalone 2.2.1.0, per-user install |
| Rainmeter | `C:\Program Files\Rainmeter\Rainmeter.exe` |
| TranslucentTB | Store package `28017CharlesMilette.TranslucentTB` |
| FFmpeg / FFprobe | Present on PATH |
| Inno Setup | Not installed |

## Native shell support

| Scenario | Status | Evidence / notes |
|---|---|---|
| Windows 10 x64, .NET 10 Desktop runtime | `VERIFIED` | Studio/Start menu launch, render, build and tests run on build 19045. |
| Windows 11 | `NOT VERIFIED` | DWM caption/text/border APIs are guarded by build 22000 and ignored on older builds. Dark title bar is verified on Windows 10. |
| Windows 10 ARM64 / x86 | `NOT VERIFIED` | Only x64 tested. |
| Framework-dependent deployment | `VERIFIED` | Requires .NET Desktop Runtime 10. The build output is not self-contained. |
| Single instance | `IMPLEMENTED, NOT EXERCISED` | Named mutex and existing-window activation code; the second launch was not automated. Mutex skipped for `--smoke-test`. |
| Studio `--smoke-test` | `VERIFIED` | Exit code 0; no exception log. |
| Start menu creation | `VERIFIED` | Visible top-level window titled `TESHIISAN Start`; real offscreen render at 760×800. |
| Real application discovery | `VERIFIED` | 311 real entries on this host, unique ids, real existing shortcut targets. |
| Real shortcut launch | `VERIFIED` | Test creates a real `.lnk`, launches through `ShellAppLauncher`, and confirms the target ran. |
| Packaged app discovery | `VERIFIED` | `Get-StartApps` AUMIDs with `!` are included in the catalog. |
| Packaged app launch | `NOT EXERCISED` | Uses `explorer.exe shell:AppsFolder\<AUMID>`; no packaged app was launched during automation to avoid opening unrelated user applications. |
| Search/filter | `VERIFIED` | Unit tests cover name/category filtering and result counts. |
| Keyboard navigation | `VERIFIED` | Unit tests cover arrows, bounds and Enter/Escape handlers; no UI automation of physical keys. |
| Hotkey registration | `PARTIAL` | Parser and conflict/rollback logic tested; actual global hotkey press was not automated. Registration failure is reported. |
| Theme switching | `VERIFIED` | 15 themes, contrast/range tests, live apply and persistence; offscreen Start menu render uses the active theme. |
| Theme persistence recovery | `VERIFIED` | Atomic save, `.bak`, corrupt quarantine, concurrency and defaults tests. |
| Dark title bar | `VERIFIED (Windows 10)` | Screenshot shows a dark frame. Windows 11 caption colouring is unverified. |
| Themed scrollbars | `VERIFIED` | Shared style rendered in the Start menu; Studio merges the same dictionary. |
| Start menu opacity/layout settings | `PARTIAL` | Values are saved and applied to the real window; only default layout was visually captured. |
| Start menu clock | `VERIFIED` | Rendered real local time and date. |
| Windows app-list fallback | `NOT EXERCISED` | The "All apps" action starts Explorer with `shell:AppsFolder`; Explorer acceptance is checked and failures stay visible in the menu. Not clicked during automation. |
| Start menu refresh | `VERIFIED` | Handler reloads the catalog; cache invalidation covered by tests. |
| Closing Studio | `VERIFIED` | Unregisters hotkey, stops clock, closes Start menu, exits 0. |
| Closing Studio while Start menu enabled | `KNOWN LIMITATION` | The menu is owned by Studio and ends with it. No separate shell host yet. |

## Display and DPI

| Scenario | Status |
|---|---|
| 1920×1080, single monitor, default scale | `VERIFIED` visually |
| Per-monitor v2 manifest | `PRESENT` (`app.manifest`) |
| Mixed DPI / 125–200% scaling | `NOT VERIFIED` |
| Multi-monitor / negative coordinates / work-area edges | `NOT VERIFIED` |
| Taskbar on left/right/top | `NOT APPLICABLE` — no native taskbar yet |
| Resolution below Start menu minimum | `PARTIAL` — dimensions are clamped to the primary work area; not visually tested |

## Accessibility and input

| Scenario | Status |
|---|---|
| Keyboard-only Start menu | `PARTIAL` — focus and key handlers exist; no screen-reader pass |
| High contrast / forced colours | `NOT VERIFIED` |
| Narrator / UI Automation names | `NOT VERIFIED` |
| Touch / pen | `NOT VERIFIED` |
| Reduced motion | `NOT VERIFIED` — `ThemeDefinition.Animations` exists but no animation engine yet |
| IME / non-Latin search | `NOT VERIFIED` |
| Right-to-left layout | `NOT VERIFIED` |

## Packaging and deployment

| Scenario | Status |
|---|---|
| `dotnet build Teshii.slnx` from source | `VERIFIED` |
| Framework-dependent run from build output | `VERIFIED` |
| Self-contained publish | `NOT CONFIGURED` |
| Installer / per-user install of native shell | `NOT AVAILABLE` |
| Setup.ps1 installs native shell | `NO` — Setup installs the PowerShell product only |
| Upgrade/uninstall of native shell | `NOT AVAILABLE` |
| Code signing | `NOT AVAILABLE` |
| Auto-start at logon | `NOT IMPLEMENTED` |

## PowerShell product compatibility

The existing studio remains the shipping layer:

- Windows 10/11 PowerShell 5.1, no administrator requirement;
- optional Lively/Rainmeter/TranslucentTB/FFmpeg detected at runtime;
- video builder verified with synthetic MP4/WebM/MKV/MOV/GIF, VFR, portrait, silent, Unicode paths, missing encoder and cancellation;
- archive import blocks traversal, executables/scripts, ADS, reserved names and size/ratio bombs;
- live Lively apply/restore and clean-install/standard-user scenarios were not re-run in this pass.

## Minimum requirements

- Windows 10 1809+ x64 recommended (verified on 22H2 build 19045).
- .NET Desktop Runtime 10 for the native preview.
- PowerShell 5.1 for the shipping studio.
- Interactive desktop session; no service/session-0 support.
- No administrator rights requested.

Unverified rows are not implied to work. They are listed so a clean-VM or multi-monitor pass can close them explicitly.
