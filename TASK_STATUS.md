# TASK_STATUS

Last updated: 2026-12-12  
Baseline commit: `7ae2c46` (`main`)  
Repository: `C:\Users\Administrator\Documents\Teshii`  
Working state: milestone-1 changes are local; nothing was pushed, tagged, or published.

## Snapshot

This pass focused on the Milestone 1 stability gate: persistence safety, video import/encode/apply correctness, archive import safety, dependency discovery, single-instance behavior, asynchronous widget download, and reproducible tests.

The existing PowerShell/WPF studio remains the shipping frontend. A C# WPF/.NET 10 rewrite was not started because no .NET SDK is installed; the host only has runtimes (`Microsoft.WindowsDesktop.App 10.0.8`). The migration decision and stages are documented in `ARCHITECTURE.md`.

### Verified environment

| Item | Value |
|---|---|
| OS | Windows 10 Pro 10.0.19045 (build 19045) |
| PowerShell | 5.1.19041.6456 |
| Pester | 3.4.0 |
| FFmpeg / FFprobe | Present (WinGet yt-dlp FFmpeg build, `ffmpeg-N-120858-gae448e00af-win64-gpl`) |
| Lively | Standalone 2.2.1.0 detected dynamically |
| Rainmeter | Installed at `C:\Program Files\Rainmeter\Rainmeter.exe` |
| TranslucentTB | Store package `28017CharlesMilette.TranslucentTB` detected dynamically |
| .NET SDK | Not installed (only .NET runtimes, including Desktop 10.0.8) |
| PSScriptAnalyzer | Not installed |
| Inno Setup (`iscc`) | Not installed |

## Milestone 1 status by task ID

Status labels: `[DONE]`, `[IN PROGRESS]`, `[BLOCKED]`, `[TODO]`, `[NOT APPLICABLE]`.

### A. Baseline and P0 fixes

| ID | Status | Evidence / remaining work |
|---|---|---|
| A01 | `[DONE]` | `BUG_AUDIT.md` inventories entry points, scripts, assets, dependencies, and data paths. |
| A02 | `[DONE]` | Environment recorded above; baseline commands and results in `TEST_REPORT.md`. |
| A03 | `[BLOCKED]` | PSScriptAnalyzer is unavailable. PowerShell AST parsing of all 12 scripts passes (`tests/Run-Tests.ps1`). Install PSScriptAnalyzer to complete analyzer coverage. |
| A04 | `[IN PROGRESS]` | Hardcoded Lively/Rainmeter/TranslucentTB paths replaced with structured discovery; direct JSON writes replaced; empty critical catches addressed. Monolith size, mixed Teshii/Mavuika naming, and full async audit remain. |
| A05 | `[IN PROGRESS]` | Personal runtime files untracked with local copies preserved (`git rm --cached`); `.gitignore` extended. Remaining absolute-path audit is not exhaustive. |
| A06 | `[IN PROGRESS]` | Widget ZIP download moved to a background job; media builds already use jobs; job polling has a 45-minute timeout. Some startup dependency checks and palette extraction still run synchronously. |
| A07 | `[IN PROGRESS]` | Critical settings/import/save paths now report failures and recover corrupt JSON. Remaining catches are UI value coercion, cleanup, or best-effort lookups; full inventory not finished. |
| A08 | `[TODO]` | Process calls use argument arrays in the rewritten video builder. Unicode/long-path/user-name matrix has not been tested. |
| A09 | `[IN PROGRESS]` | Single-instance mutex and second-instance window activation added. Owned jobs and widget downloads are stopped on close. TranslucentTB process selection is scoped to the detected install. Full child-process ownership journal is not implemented. |
| A10 | `[DONE]` | Atomic JSON writes with `.bak`, corrupt-file quarantine, recovery warning, and no-overwrite-of-good-backup logic. Pester coverage in `tests/Storage.Tests.ps1`. |
| A11 | `[DONE]` | `Build-VideoWallpaper.ps1` rewritten; short/portrait/silent/corrupt fixtures pass; originals are hash-checked unchanged. |
| A12 | `[IN PROGRESS]` | Widget import/download/load statuses no longer claim success before completion; old-wallpaper restore and Lively launch report failures. Full page-by-page action audit remains. |
| A13 | `[IN PROGRESS]` | `TASK_STATUS.md`, `BUG_AUDIT.md`, `ARCHITECTURE.md`, `CHANGELOG.md`, and `TEST_REPORT.md` added. README refresh and public-doc privacy pass remain. |

### B. Architecture and foundation

| ID | Status | Evidence / remaining work |
|---|---|---|
| B01 | `[IN PROGRESS]` | Staged PowerShell-to-C# WPF/.NET 10 migration plan in `ARCHITECTURE.md`. Blocked by missing SDK. |
| B02 | `[IN PROGRESS]` | UI-free `Teshii.Storage.ps1` extracted for persistence, archive validation, and dependency discovery. The WPF shell remains monolithic. |
| B03 | `[TODO]` | Provider/engine/download/probe interfaces are not yet formalized. |
| B04 | `[IN PROGRESS]` | Job timeout, stop/remove on close, and job-vs-download lifecycle are handled. Cancellation UI and bounded worker queues remain. |
| B05 | `[TODO]` | Typed domain models are not yet introduced. |
| B06 | `[IN PROGRESS]` | Kinds/paths centralized in the script; dependency locator centralized in `Teshii.Storage.ps1`. One authoritative settings entry point is still PowerShell functions. |
| B07 | `[IN PROGRESS]` | `tests/Run-Tests.ps1` is the single test command. No build artifact pipeline yet. |
| B08 | `[TODO]` | Legacy retirement plan documented; no code retired. |

### D. Settings, paths, migration

| ID | Status | Evidence / remaining work |
|---|---|---|
| D04 | `[DONE]` | Atomic, validated writes, serialized lock, backup, and corrupt-JSON recovery. Tests: persistence/recovery/backup/no-empty-write. |
| D06 | `[DONE]` | Video source files are never modified; test compares SHA-256 before/after. |
| D01, D02, D03, D05, D07, D08 | `[TODO]` | Known-folder layout, migration, SQLite, storage management, and credential storage are not implemented in this slice. |

### H. Media processing

| ID | Status | Evidence / remaining work |
|---|---|---|
| H01 | `[IN PROGRESS]` | FFmpeg/FFprobe resolved dynamically via `Resolve-TeshiiTool`; missing tools fail visibly. Version/codec/hardware capability report is not surfaced yet. |
| H02 | `[DONE]` | Source probed before conversion, output probed again, H.264/even-dimensions/duration enforced. Corrupt source test leaves no published loop. |
| H03 | `[IN PROGRESS]` | Local MP4 fixtures verified. WebM/MKV/MOV/GIF inputs are accepted by FFmpeg but not covered by tests. |
| H04 | `[TODO]` | Resolution/FPS/quality controls are not implemented. |
| H05 | `[TODO]` | Hardware encoder probing is not implemented. |
| H06 | `[IN PROGRESS]` | Short (1.4 s), portrait, silent, and corrupt clips tested. Multiple audio tracks/VFR are not tested. |
| H07 | `[IN PROGRESS]` | Short clips repeat and re-encode; normal clips use crossfade. User-selectable loop modes are not implemented. |
| H08 | `[IN PROGRESS]` | Argument arrays, bounded log output, temp output, atomic publish, and app-level job timeout. FFmpeg progress/cancel is not implemented. |
| H09 | `[DONE]` | Thumbnails seek to duration/2 with 0 s fallback; short clips no longer fail at a hardcoded 1 s. |
| H10 | `[IN PROGRESS]` | Short/portrait/silent/corrupt fixtures pass. Missing-encoder, cancellation, and disk-full cases remain. |

### I. Wallpaper engine

| ID | Status | Evidence / remaining work |
|---|---|---|
| I02 | `[DONE]` | Store/standalone Lively detection with package manifest app ID and per-user paths. |
| I04 | `[IN PROGRESS]` | Apply checks `setwp` exit code, retries once, and writes `last-applied.json` only after success. Real live apply was not re-run in this slice; rollback is not implemented. |
| I09 | `[IN PROGRESS]` | Missing Lively produces an actionable error after staging; static/photo wallpaper paths remain available. |
| I01, I03, I05–I08, I10, I11 | `[TODO]` | Engine interface, monitor selection/restore, audio, sleep/wake, and full live matrix remain. |

### R. Security foundations

| ID | Status | Evidence / remaining work |
|---|---|---|
| R02 | `[DONE]` | `Expand-ZipSafe` blocks traversal, absolute/drive paths, ADS, reserved names, duplicates, executable/script extensions, entry-count/size/ratio bombs. Tests cover traversal, executable, and entry limits. |
| R04 | `[IN PROGRESS]` | Executable/script content in widget archives is blocked by default. HTML/web wallpaper isolation is still delegated to the engine and not independently verified. |
| R05 | `[IN PROGRESS]` | Safe argument arrays in media builders, owned-job timeouts, and scoped TranslucentTB termination. No administrator elevation requirement introduced. |
| R08 | `[IN PROGRESS]` | Personal runtime configs removed from Git tracking; no secret scan was run. |
| R10 | `[IN PROGRESS]` | Malicious archive and corrupt media tests pass. Manifest/URL/update checksum tests are not applicable yet because those features do not exist. |
| R01, R03, R06, R07, R09 | `[TODO]` | Threat model, HTTPS endpoint policy, redacted diagnostics, license inventory, and safe mode remain. |

### S. Testing and release documentation

| ID | Status | Evidence / remaining work |
|---|---|---|
| S01 | `[IN PROGRESS]` | 16 Pester tests: storage persistence/recovery, archive validation, dependency detection, video fixtures. Catalog/queue/profile tests wait on those features. |
| S02 | `[IN PROGRESS]` | Synthetic FFmpeg integration tests pass. No SQLite/HTTP test server. |
| S03 | `[TODO]` | `-Test` smoke launch passes; page-navigation UI automation is not implemented. |
| S04 | `[BLOCKED]` | Only one Windows 10 machine is available; mixed-DPI/multi-monitor/Store-Lively/standard-user matrix not run. |
| S05 | `[TODO]` | No GitHub Actions workflow. |
| S06 | `[BLOCKED]` | No push/tag/publish without explicit approval and no installer/signing tooling. |
| S07 | `[TODO]` | README has not been rewritten for this release. |
| S08 | `[IN PROGRESS]` | Core progress docs and test report added. CONTRIBUTING/SECURITY/PROVIDERS/license inventory/issue templates remain. |
| S09 | `[IN PROGRESS]` | Commands documented in `TEST_REPORT.md`; installer/bootstrap commands wait on installer work. |
| S10 | `[TODO]` | Final report not written. |

## Milestone gate

**Milestone 1 gate: not yet claimed.**

Passed in this slice:

- Application parses and the WPF smoke launch exits 0 (`test ok`).
- Critical settings JSON writes are atomic and recover from corruption.
- Video builder produces valid H.264 output for short, portrait, and silent fixtures; corrupt input fails without publishing.
- Widget archives cannot traverse paths or install executables/scripts.
- Per-user runtime files are no longer tracked; local copies remain.
- Automated suite: 16 passed, 0 failed.

Still open before claiming the gate:

- Full UI action audit (A12), including every button and stale-state path.
- Real Lively apply/restore verification on this machine and one clean-install scenario.
- FFmpeg cancellation/progress and missing-encoder/disk-full tests.
- PSScriptAnalyzer run (blocked: not installed).
- Multi-monitor/DPI/manual Windows matrix (blocked by available hardware).
- Installer artifact (blocked: Inno Setup not installed and no release authorization).

## Next concrete work

1. Run a controlled live apply with a small synthetic loop, verify Lively shows the new wallpaper, then restore the previous item and record evidence.
2. Add cancellation and progress reporting to the media job path; test missing encoder and disk-full behavior with synthetic fixtures.
3. Audit remaining Studio button handlers for false-success and stale selected state; fix the highest-risk paths.
4. Add install/repair regression coverage for the copied file list and Drawn-cursor preservation.
5. Install .NET 10 SDK and PSScriptAnalyzer only when the environment owner approves tool installation; then start the C# shell spike and analyzer pass.
