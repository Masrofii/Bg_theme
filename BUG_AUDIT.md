# BUG_AUDIT

Audit date: 2026-12-12  
Baseline: `7ae2c46`  
Scope: Milestone 1 (stability, data safety, media, archive/import, dependency handling, tests).

Each entry is based on the checked-out code, not on an old report. "Before" references are from `git show 7ae2c46:<file>`.

## Fixed in this pass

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
| OPEN-001 | P0 | Real Lively live apply/restore was not re-run in this slice; only `-NoApply` media builds and `setwp` exit handling are verified. | `[TODO]` controlled live test |
| OPEN-002 | P1 | FFmpeg progress is not parsed and there is no per-job cancel action. | `[TODO]` |
| OPEN-003 | P1 | Failed apply has no rollback to the previous wallpaper; it only avoids overwriting `last-applied.json` and reports failure. | `[TODO]` |
| OPEN-004 | P1 | PSScriptAnalyzer unavailable; AST parse is the only static check. | `[BLOCKED]` |
| OPEN-005 | P1 | Crosshair overlay monitor/DPI handling is still primary-monitor oriented. | `[TODO]` |
| OPEN-006 | P1 | Rainmeter/TranslucentTB writes are not journaled for conflict-aware restore. | `[TODO]` |
| OPEN-007 | P1 | No installer artifact (`iscc` missing) and no release/signing pipeline. | `[BLOCKED]` |
| OPEN-008 | P2 | Monolithic Studio script and mixed Teshii/Mavuika naming remain. | `[TODO]` |
| OPEN-009 | P2 | No SQLite library, provider adapters, queue, profiles, or full startup recovery UI. | `[TODO]` |
| OPEN-010 | P1 | Setup clean-install/upgrade/uninstall was not executed; only the copied-file list was corrected. | `[BLOCKED]` |

## Audit commands

```powershell
git show 7ae2c46:Build-VideoWallpaper.ps1 | Select-String 'Copy-Item|setwp|ss 1|last-applied'
git show '7ae2c46:Teshii Studio.ps1' | Select-String 'Set-Content|Stop-Process -Force|Receive-Job'
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File '.\Teshii Studio.ps1' -Test
```

The parser check and test suite results are recorded in `TEST_REPORT.md`.
