# TEST_REPORT

Date: 2026-12-13  
Host: Windows 10 Pro 22H2, 10.0.19045, x64, single 1920×1080 monitor  
PowerShell: 5.1.19041.6456 · Pester 3.4.0 · PSScriptAnalyzer 1.25.0  
.NET SDK: 10.0.405 · Desktop runtime: 10.0.8  
Baseline: `6859e82` plus the native shell slice and stability fixes

## 1. PowerShell parser + Pester suite

```powershell
Set-Location <repository root>
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

Actual final result:

```text
Tests completed in 34.1s
Passed: 48 Failed: 0 Skipped: 0 Pending: 0 Inconclusive: 0
RESULT PASS (14 scripts parsed)
```

Coverage includes:

- atomic settings/runtime writes, backup preservation, corrupt recovery, empty-write refusal;
- ZIP traversal, absolute/drive/ADS/reserved names, duplicate targets, executable/script blocking, entry limits, transactional replacement;
- widget pack import trust/review and no-overwrite behavior;
- Lively/Rainmeter/TranslucentTB discovery result shape;
- video: short/portrait/silent/corrupt, WebM/VP9/Opus, MKV multi-audio, MOV, GIF, VFR, Unicode/spaced paths, missing encoder, cancellation with child cleanup;
- car scene content addressing/attribution;
- build helpers and parser checks for all 14 PowerShell scripts.

A regression found during this pass: `Expand-ZipSafe` disposed the automatic `$input` variable instead of the entry stream (`Teshii.Storage.ps1`). Five archive tests failed with "Object[] does not contain a method named Dispose". Fixed to dispose `$sourceStream`; the full suite returned to 48/48.

## 2. PSScriptAnalyzer

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error,Warning
```

Actual result:

```text
total=336 errors=0 warnings=336 files=15
```

| Rule | Count |
|---|---|
| `PSAvoidUsingEmptyCatchBlock` | 89 |
| `PSUseShouldProcessForStateChangingFunctions` | 69 |
| `PSAvoidUsingWriteHost` | 65 |
| `PSUseSingularNouns` | 40 |
| `PSReviewUnusedParameter` | 40 |
| `PSUseApprovedVerbs` | 17 |
| `PSUseUsingScopeModifierInNewRunspaces` | 12 |
| `PSUseDeclaredVarsMoreThanAssignments` | 4 |

No errors. The warnings are style/design debt in the legacy monolith, not parse or safety failures. Earlier analyzer-driven renames were verified by the restored 48-test suite.

## 3. .NET build and tests

```powershell
dotnet build Teshii.slnx -v minimal
dotnet test tests\Teshii.Tests\Teshii.Tests.csproj -v minimal
```

Actual result:

```text
Build succeeded.
    0 Warning(s)
    0 Error(s)

Passed! - Failed: 0, Passed: 29, Skipped: 0, Total: 29
```

Test groups:

| Group | Cases | What is proven |
|---|---|---|
| `SettingsStoreTests` | 6 | round-trip, backup, defaults without writing, corrupt/empty quarantine, concurrent writers, null rejection |
| `ThemeRegistryTests` | 4 | 15 unique themes, token ranges/contrast, unknown-theme fallback, settings normalization |
| `StartMenuTests` | 15 | real-shaped catalog filtering, selection bounds, launch success/failure, catalog failure without synthetic rows, cache invalidation, fallback error reporting, hotkey grammar and registration rejection |
| `WindowsCatalogTests` | 1 | real catalog is non-empty, ids unique, shortcut targets exist |
| `ShellLauncherTests` | 2 | real `.lnk` creation → `ShellAppLauncher` → target runs and writes a marker; missing shortcut reports failure |
| `StartMenuRenderTests` | 1 | real catalog + real WPF window render to a 760×800 PNG, non-blank, >40 sampled colours |

The render test wrote `%TEMP%\teshii-start-menu-render.png` with **311 real applications**, real shell icons, clock, search box, themed scrollbar and footer status. This is the deterministic visual evidence for the Start menu; an unattended desktop continuously steals foreground focus, so the live window intentionally hides on deactivation during screenshots.

## 4. Studio smoke test

```powershell
Start-Process .\src\Teshii.App\bin\Debug\net10.0-windows\Teshii.Studio.exe -ArgumentList '--smoke-test' -Wait -PassThru
```

Actual result:

```text
exit=0
no exception log
```

Scope: startup, settings load, theme application, window creation, hotkey registration attempt, Start-menu creation, clean shutdown. It does not click every control.

Visual check: `%TEMP%\teshii-studio.png` shows the fixed sidebar, independently scrolling Overview, active TESHIISAN Crimson theme, real Lively/Rainmeter/PowerShell state, and a dark native title bar. On Windows 10 only dark mode is available; full caption-colour theming is Windows 11-only and was not verified.

## 5. Live Start menu window

```text
EnumWindows while the Studio was running:
  TESHIISAN Start      visible
  TESHIISAN Studio     visible
```

The Start menu was created and shown. In this automation session Windows repeatedly moved foreground focus to other applications, so the close-on-deactivate behavior hid it before a full-screen capture. The offscreen render above uses the same window class, theme resources, templates and real catalog, and is the visual artifact to inspect.

## 6. Optional dependency inventory

```text
Lively      found=True  standalone 2.2.1.0
Rainmeter   found=True  C:\Program Files\Rainmeter\Rainmeter.exe
TranslucentTB found=True  Store package 28017CharlesMilette.TranslucentTB
FFmpeg/FFprobe found=True on PATH
```

Diagnostics report "not detected" when a standard location is absent; it never claims a component is missing from the machine solely because discovery failed.

## 7. Not run / blocked

| Item | Status | Reason |
|---|---|---|
| Real Lively live apply/restore this pass | NOT RUN | Automated tests use `-NoApply`; changing the live wallpaper was avoided. Earlier apply verification code is covered only by unit-shaped tests and prior manual work. |
| Packaged app launch | NOT EXERCISED | Would open unrelated user applications; catalog discovery is verified. |
| Physical global hotkey press | NOT AUTOMATED | Parser/registration/conflict logic tested; synthetic key injection was not used. |
| Inno Setup installer | BLOCKED | `iscc` is not installed. |
| Clean install / upgrade / uninstall of setup | NOT RUN | Requires a disposable VM/profile. |
| Multi-monitor / mixed DPI | NOT RUN | Single 1920×1080 host. |
| Standard user / non-ASCII profile / long paths | NOT RUN | Current profile is `Administrator`. |
| Store Lively | NOT VERIFIED | Host uses standalone Lively. |
| Windows 11 caption colours | NOT VERIFIED | Host is Windows 10 22H2. |
| High contrast / Narrator / touch / RTL | NOT RUN | Accessibility matrix not available. |
| CI / signing / release | NOT RUN | No workflow or certificate; push only was authorized. |

## 8. Notes

- Tests use synthetic fixtures and real OS/shell APIs where noted; no private media or personal settings are asserted.
- Temp artifacts are written under Pester `$TestDrive`, `%TEMP%\teshii-*` or the xUnit output directory.
- The native shell is framework-dependent and requires the .NET Desktop Runtime 10.
- `COMPATIBILITY.md` records the verified and unverified matrix; `TASK_STATUS.md` records what is implemented versus planned.

---

# TEST_REPORT — Teshii Studio 2.0 (Tauri frontend)

Date: 2026-12-13  
Host: Windows 10 Pro 22H2, 10.0.19045, x64, 1920x1080, 100% DPI  
Frontend: React 19 + TypeScript 5.8 + Vite 6 + Tailwind 3.4, Chromium 1255 for captures  
Desktop shell: Tauri 2.13 + WebView2 159.0.4402.55, Rust 1.100.1, MSVC x64

## 1. Static gates

```powershell
cd Documents\Teshii\studio
npm run typecheck
```

```text
> tsc --noEmit
(no output, exit 0)
```

`node scripts/capture.mjs` rendered all 14 routes at 1440x1024:

```text
captured 01-home-live-desktop ... captured 14-setup-wizard
console errors (0)
```

A second pass with `find-404.mjs` (network responses >= 400 over every route) reported `none`.

## 2. Backend action matrix

Each row is a real invocation of `backend\Teshii.Api.ps1` on the host.

| Action | Payload | Result | Note |
|---|---|---|---|
| `bootstrap` | `{}` | ok, 482 KB in ~2.9 s | 312 wallpapers, 8 themes, 31 cursors, 12 widgets, 10 pins |
| `theme_extract` | `{}` | ok | palette written and read back |
| `settings_update` | automation toggles | ok | `settings.json` re-read to confirm |
| `widgets_toggle` | `{"id":"Clock","enabled":true}` | ok | Rainmeter section verified after refresh |
| `widget_position` | x/y for Clock | ok | `Rainmeter.ini` WindowX/Y updated |
| `widgets_apply` | full style | ok | `Options.inc` written, extra keys preserved |
| `rainmeter_refresh` | `{}` | ok | real `!Refresh` command |
| `start_set` | suggestions/recent | ok, verified | registry re-read matched |
| `start_pins_save` | staged 10 pins | ok | all 10 pins preserved |
| `start_show` / `start_accent_apply` | `{}` / theme | ok | Start script present, accent written |
| `crosshair_save` | size/colour | ok | `crosshair.json` updated, overlay restarted once |
| `crosshair_start` | `{}` | ok, pid returned | overlay process started |
| `crosshair_stop` | `{}` | ok, stopped 1 | process list empty afterwards |
| `cursor_apply` | `Wallpaper Classic` | ok | `HKCU` cursor scheme applied |
| `cursor_save_drawn` | 16x16 diagonal, cyan | ok | `Arrow.cur`/`Hand.cur` rebuilt, drawing restored afterwards |
| `profile_capture` | theme-only | ok | 2,673 bytes |
| `profile_export` | id | ok | UTF-8 file written |
| `profile_delete` | id | ok | file removed |
| `profile_import` | exported path | ok | new id, listed in bootstrap |
| `profile_apply` | imported id | ok | theme restored |
| `samples_install` | `{}` | ok 6/6 first run, 0/6 second | idempotent, real copies |
| `wallpaper_apply` | `sample-cyber-tokyo` | ok, verified | `last-applied.json` written |
| `wallpaper_apply` | `CAx2VFmn9eg` (video) | ok, verified in 7.6 s | Lively layout reported the library folder |
| `taskbar_set` | `acrylic #22D3EE` | ok | `#B322D3EE` written, JSON validated, TTB restarted |
| `theme_apply` | all 8 registry presets | ok | accent/palette written for each; `Wallpaper` restored last |
| `open_path` | missing path | error | "That path does not exist." guard |
| `open_uri` | `file:///...` | error | scheme allowlist rejected it |
| `open_target` | missing `.exe` | error | "That program was not found." |
| `open_target` | `C:\Windows\System32\notepad.exe` | ok | real launch, process closed afterwards |
| `wallpaper_import_photo` | missing file | error | "The photo was not found." |
| `downloads_build_local` | missing file | error | "The video file was not found." |
| `wallpaper_apply` | missing id | error | "not found in the local library or the catalog preview" |
| `downloads_build` | unknown id | error | "Catalog entry was not found." |
| `downloads_cancel` | unknown id | error | "That build is not running." |
| unknown action | `nonsense_action` | error | "Unknown Studio action." |

## 2b. Packaged app and UI smoke

The NSIS package was installed silently per-user, launched, and inspected:

```text
installer exit 0  →  %LOCALAPPDATA%\Teshii Studio
resources\backend\Teshii.Api.ps1          present
resources\samples\*.jpg (6 files)         present
window title                              "Teshii Studio"
window size                               1456x948 (1440x940 client + DWM borders)
```

The installed engine bootstraps from its own bundled resources: the Home screen renders the real
machine state (Windows 10 Pro, WebView2 159.0.4402.55, PowerShell 5.1.19041.6456, .NET 10.0.16),
the active video wallpaper, the live widget count and the applied theme. Maximize, restore and a
1180x800 resize were exercised through the window handle; the package reflows without overflow and
returns to its 1440x940 size.

`scripts/smoke-ui.mjs` drives the React surface in Chromium and calls the same backend:

```text
PASS  boot reaches Live Desktop
PASS  Home marks bundled scenes
PASS  Home refresh round-trips bootstrap
PASS  route /discover … /settings, /setup (14 routes)
PASS  command palette opens with Ctrl+K
PASS  Settings reinstalls sample scenes (real action)
PASS  no console errors

UI smoke passed
```

## 3. Bugs found and fixed in this pass

| Bug | Cause | Fix |
|---|---|---|
| Lively video apply timed out and rolled back | `Wait-LivelyWallpaperApplied` split `LivelyInfoPath` as a file; Lively 2.2 writes the project folder | Accept a directory `LivelyInfoPath`; verify against the library folder |
| Lively command used the loop file instead of the library | Backend passed `...\loop.mp4` | Resolve `Library\wallpapers\teshii-<id>` and require `LivelyInfo.json` |
| `taskbar_set` 500 + corrupted settings | `Groups[3]` re-appended the captured `}` while the replacement already added one | Write a single closing brace; validate JSON before restarting TTB |
| Store TranslucentTB could not be relaunched | `Start-Process 'shell:AppsFolder\...'` is not a file path | Launch through `explorer.exe` |
| Attribute-set 404 on `taskbar_set` | TTB accent regex equality check treated no-change as failure | Check pattern presence, not string difference |
| Profile count showed 1 with zero profiles | `Measure-Object.Count` on an empty pipeline returns `$null`-safe 1 | Use `@(...).Count` |
| Crosshair colour turned cyan after theme apply | `dot` hex was converted twice | Use the registry hex directly |
| Photo wallpaper apply failed silently | `SystemParametersInfo` entry point was ANSI | `EntryPoint="SystemParametersInfoW"`, `CharSet.Unicode` |
| Bootstrap failed on PowerShell 5.1 | `Select-Object -ExpandProperty` on ordered dictionaries | Index dictionaries explicitly |
| Backend modules clobbered the dispatcher payload | Dot-sourcing resets caller locals | `$actionPayload` + `$script:Payload` |
| Sample titles lowercase | Filename slug used verbatim | Title Case in `Get-WallpaperItems` |
| Fake "Windows 11" in the Home eyebrow | Hardcoded copy | Render `status.os` from the real machine |
| `Documents\Teshii\..\Rainmeter` shown verbatim | Manual path join in the UI | Derive the Documents root and join cleanly |
| "1 required check need attention" | Naive pluralisation | "needs attention" when count is 1 |
| Undecorated window could not be resized | Native chrome removed with `decorations:false` | Eight `startResizeDragging` hit targets in `WindowResizeEdges` |
| Sidebar rows sat 4 px above the Stitch reference | 32 px rows, 16 px icons, 9 px group labels | 34 px rows, 18 px icons, 11 px labels, 4 px gaps |
| Browser console 404 on Home | `/favicon.ico` 404 in dev | Link `/favicon.png` from `index.html` |
| `open_target` rejected real Windows paths | Drive-letter path matched the URI-scheme regex | Treat `X:\` as a file path; clearer launch errors |
| Installed app showed "Engine offline · drive is null" | Tauri `resource_dir` returns a `\\?\` verbatim path; PowerShell 5.1 `Split-Path` rejects it | Strip `\\?\` / `\\?\UNC\` before passing `-File` and `TESHII_SAMPLE_DIR` |
| Packaged error card told users to run `npm run dev` | Dev instructions rendered unconditionally | Gate on `import.meta.env.DEV`; packaged copy explains bundled resources and reinstall |
| Dev session on a build machine picked the source sample folder | Release `sample_dir` checked the dev tree first | Release prefers `resource_dir`; the source tree is only a debug-build fallback |
| Home's instant-switch cards did not label bundled scenes | Only the wallpaper kind was shown | Add a `SAMPLE` chip to every sample-origin card on Home |

## 4. Restored state

- Video wallpaper `CAx2VFmn9eg` re-applied and verified; `last-applied.json` records `kind=youtube`, the YouTube source, the Lively library path and `verified=true`.
- TranslucentTB settings restored from backup (`blur`, `#00000000`); process running as the Store package.
- Cursor drawing, `custom-cursor.json` and `Cursors\Drawn` restored from a pre-test copy.
- Pinned Start list unchanged at 10 entries.
- Profiles folder returned to empty after round-trip tests.
- Widget options preserved `notes`, `countdownTarget`, `countdownLabel`, `systemDrive`, `dataDrive`.

## 5. Not run / limits

| Item | Status | Reason |
|---|---|---|
| Clean-machine install | NOT RUN | Installer validation needs a disposable profile/VM. |
| Signed installer | NOT RUN | No certificate. |
| Pointer-drag on custom chrome | NOT RUN | This session exposes no interactive pointer (cursor stays at 0,0). Maximize/restore and a 1180x800 resize were verified through window messages; the eight `startResizeDragging` targets are present in the DOM and in the release bundle. |
| Multi-monitor / mixed DPI | NOT RUN | Single 1920x1080 host. |
| Windows 11 shell accents | NOT VERIFIED | Host is Windows 10 22H2; the setup screen reports this honestly. |
| Remote marketplace | NOT IMPLEMENTED | Local-only by design. |
| Localization | NOT IMPLEMENTED | English only. |

---

# TEST_REPORT — task-final shell/Studio pass

Date: 2026-12-13  
Delivery commit: `723d8b8`  
Host: Windows 10 Pro 22H2, 10.0.19045, x64, 1920x1080, 100% DPI  
Artifacts: NSIS per-user installer, self-contained `Teshii.ShellHost.exe`, React Studio 2.0

## 1. Build gates

```powershell
cd Documents\Teshii\studio
npm run typecheck
npm run tauri build
```

Actual results:

```text
> tsc --noEmit
(no output, exit 0)

prepare-bundle: backend + samples + self-contained ShellHost -> src-tauri\resources
Teshii.ShellHost -> ...\resources\shell\ (274 files, including Teshii.ShellHost.exe)
vite: 497 modules transformed, built in 4.65 s
tauri: release profile finished, 1 bundle
Teshii Studio_2.0.0_x64-setup.exe (63.27 MiB)
```

The before-build step runs:

```text
dotnet publish src\Teshii.ShellHost\Teshii.ShellHost.csproj -c Release -r win-x64
  --self-contained true -p:PublishSingleFile=false -p:DebugType=None
  -o studio\src-tauri\resources\shell
```

`resources\shell` contains the published host, so the installed app has no .NET SDK or
separate desktop-runtime prerequisite.

## 2. Installer and installed-resource verification

The package was installed silently per-user and inspected:

```text
installer exit 0                                  -> %LOCALAPPDATA%\Teshii Studio
resources\backend\Teshii.Api.ps1                  present
resources\samples\*.jpg (6)                       present
resources\shell\* (274 files)                     present
resources\shell\Teshii.ShellHost.exe              present
installed app launch                              pid returned
window title / size                               "Teshii Studio" / 1456x948
window close                                      clean exit
```

The installed backend was invoked exactly the way the Tauri app invokes it, with JSON on stdin:

```powershell
$api = "$env:LOCALAPPDATA\Teshii Studio\resources\backend\Teshii.Api.ps1"
'{}' | powershell -NoProfile -ExecutionPolicy Bypass -File $api -Action shell_restart
```

Actual result:

```text
ok=true
running=true  pid=10504
exe=C:\Users\Administrator\AppData\Local\Teshii Studio\resources\shell\Teshii.ShellHost.exe
theme=liquid-glass  dock=true  launchpad=true
```

An earlier reinstall resolved a developer `bin\Debug` copy first because the repository still exists
in `Documents\Teshii`. The candidate order was corrected to prefer the resource-relative
`shell\Teshii.ShellHost.exe`; the output above is from the rebuilt, reinstalled package. The live
process path also matched the installed bundle: `...\Teshii Studio\resources\shell\Teshii.ShellHost.exe`.

## 3. Live shell modules from the installed host

With the installed host running, `shell_status` reported:

```text
Now Playing   Microsoft Edge session, status=playing
              title "𝐀𝐆𝐔𝐃𝐎 𝐌𝐀̀𝐆𝐈𝐂𝐎 𝟑 - 𝘽𝙀𝙎𝙏 𝙋𝘼𝙍𝙏 ..." (source metadata)
Spectrum      active=true, device=FxSound Speakers (FxSound Audio Enhancer)
              48 kHz, 2 channels, RMS=0.003135, peak=0.011032, 13/40 non-zero bands
Modules       Now Playing / Spectrum / Dock / Menu bar visible
```

`PrintWindow` captures of the installed host showed the real Now Playing artwork and Edge/YouTube
metadata with a 0:00 / 2:21 timeline, the spectrum bars with the real device and 48 kHz label, the
Dock with shell icons, and the Top Bar across 1920 px. The spectrum correctly reports zero/low bands
during quiet passages; the earlier `Alarm01.wav` loopback test observed RMS 0.0455, peak 0.1072 and
20/40 non-zero bands.

## 4. UI and shell-control audits

```powershell
node scripts/smoke-ui.mjs
node scripts/shell-audit.mjs
node scripts/capture.mjs
node scripts/compare-visual.mjs
node scripts/theme-audit.mjs
```

Actual results:

```text
smoke-ui:       19 PASS, 0 FAIL, no console errors
shell-audit:     7 PASS, 0 FAIL, no console errors
                  Menu bar off -> live ShellHost state; on -> live state
                  Launchpad open/close through the real host
                  Restart host -> new live pid (installed resources\shell)
capture:        14/14 routes captured, no console errors
compare-visual: 14/14 screens compared; diffs written to design\stitch\diffs
                  mean 10.7-52.1, changed 7.5-44.1%, strong 4.6-31.1%
theme-audit:    Obsidian / Cupertino Light / Cupertino Dark / Liquid Glass / Graphite
                x 14 routes = 70 PASS, no console errors
```

The 14-route visual comparison retains the existing Stitch references rather than a new replacement
design. The largest deltas remain content-heavy pages (Discover, Marketplace); the Settings and
Profiles routes are the closest matches.

## 5. Taskbar per-context and cursor verification

Taskbar write (real TranslucentTB settings):

```text
taskbar_set: style=acrylic, color=#101418, alpha=210,
             contexts.visibleWindow = { enabled=true, accent=acrylic,
             blurRadius=17, showPeek=true, showLine=true }
result:      verified=true, state=verified
readback:    visibleWindow.blurRadius=17, showPeek=true, showLine=true, enabled=true
             desktop.accent=acrylic, color=#101418, alpha=210
restore:     taskbar_restore mode=previous -> restored=true
```

Cursor transaction:

```text
cursor_apply Cupertino/Classic
  verified=true
  readback.arrow   ...\Cursors\Cupertino\Arrow.cur
  readback.hand    ...\Cursors\Cupertino\Hand.cur
  readback.scheme  Teshii Cupertino
  journal          Documents\Teshii\cursor-journal.json
bootstrap          settings.cursor=Cupertino, cursorShape=Classic
cursor_restore mode=previous
  restored=true, verified=true
  readback.arrow   ...\Cursors\Ember\Arrow.cur
  detail           "Restored the cursors that were active before the first Studio apply."
  journal          removed after verification
```

## 6. Not run / limits

| Item | Status | Reason |
|---|---|---|
| Clean-machine install | NOT RUN | Needs a disposable Windows profile/VM; the installed-resource path was verified on the build host with the repository present. |
| Windows 11 native taskbar alignment | NOT VERIFIED | Host is Windows 10 22H2; `TaskbarAl` reports `supported=false` and the Studio control is disabled. |
| Multi-monitor / mixed DPI | NOT RUN | Single 1920x1080 display. ShellHost uses the primary work area. |
| Dock AppBar reservation | NOT IMPLEMENTED | Dock is an always-on-top overlay; it does not reserve work area. |
| Signed installer | NOT RUN | No certificate; the NSIS package and bundled host are unsigned. |
| CI / release workflow | NOT RUN | Build and install are local. |

