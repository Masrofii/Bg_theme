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
