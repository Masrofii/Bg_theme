# Teshii Studio 2.0

The Obsidian Fluent desktop customization suite: a Tauri 2 desktop shell with a React/TypeScript
interface over the existing PowerShell engine. Nothing here is a mock-up — every control either
performs a real Windows change, writes a real file, or reports that the capability is unavailable.

## Run it

```powershell
cd Documents\Teshii\studio
npm install
npm run dev            # browser preview at http://127.0.0.1:1420
npm run tauri dev      # real desktop window
npm run tauri build    # NSIS installer in src-tauri\target\release\bundle
```

The browser preview is not a separate demo build. Vite middleware starts the same
`backend/Teshii.Api.ps1` that the packaged app calls, so every screen reads the live machine.

## Architecture

```text
React 19 + TypeScript + Tailwind + Motion
  ├─ HashRouter shell: title bar, collapsible sidebar, command palette, toasts
  ├─ 14 routes (Home, Discover, Library, Theme, Taskbar, Start, Widgets, Cursor,
  │              Crosshair, Marketplace, Profiles, Downloads, Settings, Setup)
  └─ src/lib/bridge.ts
       ├─ browser → POST /api/action  (Vite middleware, JSON on stdin, 120 s timeout)
       └─ Tauri   → invoke("studio_action")
                      └─ Rust spawns powershell.exe -File backend/Teshii.Api.ps1 -Action <name>
                           └─ JSON envelope on stdout: { ok, data, error, detail, warnings }

backend/
  ├─ Teshii.Api.ps1        dispatcher; one action per process, always exit 0
  ├─ Build-Job.ps1         detached media build worker
  └─ lib/
      00-Core.ps1         paths, JSON helpers, palette math, Win32 calls
      10-State.ps1        settings/themes/widgets/crosshair/taskbar/Start readers
      12-Library.ps1      bootstrap payload, wallpaper index, downloads, diagnostics
      20-Wallpapers.ps1   theme apply, photo/video apply, Lively verification
      22-Widgets.ps1      Rainmeter skin toggles, style writes, positions
      24-Desktop.ps1      TranslucentTB surface, Windows accent, Start preferences
      26-Pointers.ps1     cursor pack apply/build/restore, crosshair lifecycle
      28-Profiles.ps1     capture/apply/export/import/delete snapshots
      30-Downloads.ps1    build queue, cancel, local imports
      32-System.ps1       open path/target/URI, dependency install links
```

The new frontend is additive. `Teshii Studio.ps1` (WPF) remains the working fallback and is not
modified by the Studio build.

## What is real

| Surface | Behaviour |
|---|---|
| Wallpapers | Local library is scanned from `Wallpapers\<id>` and `Wallpapers\Photos`; the catalog is the existing 2,397-entry Mavuika catalog, preview-limited to 300 entries. Video apply goes through Lively and is verified against `WallpaperLayout.json`; failure restores the previous wallpaper. |
| Samples | Six bundled scenes copied from `resources/samples` to `Wallpapers\Samples` and labelled `SAMPLE` everywhere. |
| Theme | Built from the existing theme registry. Apply writes `Palette.inc`, saves the theme, refreshes Rainmeter, and updates cursor tint, Start accent and crosshair colour only when those automations are enabled. |
| Taskbar | Writes `desktop_appearance.accent` and `#B3RRGGBB` into TranslucentTB's settings, preserving the `//` comment header. Not installed = the control is disabled with the reason. |
| Start | Edits the real pinned-app JSON, Windows accent values, suggestions/recent registry values, and opens the Teshii Start overlay. Layout is preview-only and says so. |
| Widgets | Reads and writes `widgets.json`, `@Resources\Options.inc`, and Rainmeter section positions through `!Move`. Never claims a widget is live without checking `Rainmeter.ini`. |
| Cursor | Builds real `.cur` files from a 16×16 grid (`Build-CustomCursor.ps1`), applies the Windows cursor scheme, and restores from `Documents\Mavuika\backup\cursors`. |
| Crosshair | Saves `crosshair.json` and starts/stops the real overlay process; the preview mirrors the reticle geometry. |
| Profiles | Snapshots `settings.json`, `widgets.json`, `pinned.json`, `crosshair.json` and the active wallpaper into `Profiles\<id>.json`, with optional export/import. |
| Downloads | Reads builder `progress.json` and `jobs.log`; builds run detached and can be cancelled through `cancel.flag` plus process cleanup. |
| Setup | Reads real versions of Windows, WebView2, PowerShell, .NET, FFmpeg, yt-dlp, Lively, Rainmeter and TranslucentTB. Windows 10 is reported as a warning because shell accent APIs degrade. |

## What is intentionally absent

- No remote marketplace, account, telemetry or invented download counts. Marketplace indexes what
  is already on disk.
- No fake taskbar, Start menu or widget renderer: previews are labelled and never presented as the
  live desktop.
- Taskbar icon alignment in the preview is a preview-only control; Windows alignment is a Windows
  setting.
- Start menu layout (grid/list) is preview-only in this build.
- Multi-monitor placement, per-monitor DPI overrides and localization are not implemented.

## Visual regression

Every screen has a Stitch reference render and a captured screenshot.

```powershell
npm run dev
node scripts/capture.mjs         # writes design\stitch\visual\01..14-*.png at 1440×1024
node scripts/compare-visual.mjs  # per-screen pixel deltas + diff images
```

`scripts/capture.mjs` waits for the boot skeleton to disappear before capturing, so a screenshot can
never show the loading state by accident. It also fails loudly on console errors and non-aborted
failed requests.

`scripts/compare-visual.mjs` renders each reference/capture pair in Chromium, computes the mean
channel delta, the share of changed pixels and strong deltas, and writes an amplified diff to
`design\stitch\diffs\`. Live data (wallpaper previews, timestamps, real counts) makes a zero delta
impossible; the metric is a regression signal, not an equality gate. Reference renders live in
`design\stitch\reference-renders\` and are documented in `design\stitch\README.md`.

## Verification commands

```powershell
npm run typecheck                # tsc --noEmit
node scripts/smoke-ui.mjs        # 19 UI/route/action checks against the live engine
node scripts/capture.mjs         # 14 screens, fails loudly on console errors
node scripts/compare-visual.mjs  # pixel deltas against the Stitch references
```

Backend actions are validated directly:

```powershell
'{"id":"CAx2VFmn9eg"}' | powershell -File backend\Teshii.Api.ps1 -Action wallpaper_apply
'{}' | powershell -File backend\Teshii.Api.ps1 -Action bootstrap
```

## Notes

- Windows PowerShell 5.1 only: no `ConvertFrom-Json -AsHashtable`, no null-coalescing operator.
- Backend modules are dot-sourced; they must not shadow the dispatcher's `$script:Payload` local.
- The Tauri window is undecorated. Dragging uses `data-tauri-drag-region`; resizing uses eight
  `startResizeDragging` hit targets in `WindowResizeEdges`.
- Bundled resources are generated by `scripts/prepare-bundle.mjs` before `tauri build`.
