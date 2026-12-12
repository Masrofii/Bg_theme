# Changelog

All notable changes to this repository are recorded here. This project does not yet have a published release; entries under **Unreleased** describe local work that has not been pushed, tagged, or published.

## [Unreleased] — 2026-12-12

### Added

- `Teshii.Storage.ps1`: UI-free atomic JSON/text persistence, corrupt-file quarantine and backup recovery, safe ZIP extraction, and dynamic Lively/Rainmeter/TranslucentTB discovery.
- Pester regression suite under `tests/`:
  - `Storage.Tests.ps1` — persistence, recovery, backup preservation, archive path validation, executable blocking, entry limits, dependency result shape.
  - `VideoBuilder.Tests.ps1` — short/portrait/silent/corrupt video fixtures, H.264 output assertions, original-file hash check.
  - `Run-Tests.ps1` — parses all PowerShell scripts and runs the suite.
- `TASK_STATUS.md`, `BUG_AUDIT.md`, `ARCHITECTURE.md`, and `TEST_REPORT.md`.

### Changed

- `Build-VideoWallpaper.ps1` rewritten around FFprobe validation:
  - probe source and final output;
  - repeat and re-encode clips shorter than 2 seconds;
  - never copy an incompatible source into `loop.mp4`;
  - reject non-H.264/odd-dimension/invalid output;
  - atomic temp-file publish;
  - duration-aware thumbnails with 0 s fallback;
  - dynamic Lively detection, `setwp` exit-code check, and `last-applied.json` only after success.
- `Build-CarWallpaper.ps1` now stages/validates the scene, uses dynamic Lively detection, checks `setwp`, and writes metadata atomically.
- `Teshii Studio.ps1`:
  - single-instance mutex/second-instance activation;
  - atomic settings/widget/crosshair/custom-cursor/notes/palette writes;
  - corrupt JSON recovery warnings;
  - background widget-pack download with timeout and real completion status;
  - scoped TranslucentTB detection/stop and dynamic Lively/Rainmeter commands;
  - job timeout, `last-applied` confirmation, owned-job cleanup on close;
  - safer crosshair save that cannot blank a saved drawing;
  - actionable status messages for widget layout/load failures.
- `Crosshair.ps1` reads config through the shared recovery helper and logs unreadable files instead of silently defaulting.
- `Setup.ps1` copies `Teshii.Storage.ps1` and preserves the user's `Cursors\Drawn` folder during repair/reinstall.
- `.gitignore` now excludes personal/runtime settings, generated cursor art, logs, temp files, and quarantined settings.
- `README.txt` is unchanged in this pass; it still describes the existing feature set and must be refreshed before release.

### Removed

- Tracked personal/runtime files from the Git index (local copies preserved): `settings.json`, `widgets.json`, `crosshair.json`, `custom-cursor.json`, `last-applied.json`, `notes.txt`, `pinned.json`, `wallpaper-palette.json`, `Cursors/Drawn/*`.

### Fixed

- Direct, non-atomic settings writes.
- Invalid media copied to `.mp4` on short clips or encode failure.
- Missing post-encode codec/dimension/duration validation.
- Thumbnail failure on clips shorter than one second.
- False-success wallpaper apply bookkeeping.
- Widget archive traversal and executable installation.
- UI-thread widget download.
- Hardcoded dependency paths and blanket TranslucentTB process termination.
- Job hangs and orphan jobs on close.
- Personal files tracked in Git.
- Setup omitting the storage library and overwriting user-drawn cursors.
- Crosshair save silently erasing saved drawing data.

### Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File '.\Teshii Studio.ps1' -Test
```

Result at time of writing: 12 scripts parsed; 16 Pester tests passed; smoke test printed `test ok` and exited 0. Details and unrun Windows scenarios are in `TEST_REPORT.md`.

### Known limitations

- Real live Lively apply/restore was not re-run in this slice.
- No FFmpeg progress/cancel UI, rollback, installer artifact, CI, or PSScriptAnalyzer run (tool missing).
- Multi-monitor/DPI and clean-install manual matrices are not verified on this single host.
- Windows appearance/restoration journal and full profile/provider/library work remain.

No release, tag, push, or publish was performed.
