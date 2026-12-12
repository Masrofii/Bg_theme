TESHIISAN DESKTOP - STUDIO
==========================

SETUP / INSTALL
  Double-click Teshii Setup.lnk (icon) or setup.bat (same folder).
  It is a console installer: pick a language, pick what to install, confirm.

  Languages : English, Filipino, 日本語
  Modes     : Full setup      studio, widgets, gallery, apps, shortcuts, Start look
              Custom setup    toggle each component on/off
              Repair / update refresh files and skins, keep your settings
              Exit            change nothing

  Components: Teshii Studio + crosshair + shortcuts
              Teshii Start panel + Windows Start look
              Rainmeter widgets + 12 skins + widget packs
              wallpaper gallery + downloader tools
              Lively Wallpaper
              TranslucentTB taskbar
              dark Start + theme accent + clean suggestions
  Theme     : Crimson, Frost, Violet, Ember or Mono
              (widgets, Start accent, cursor tint and crosshair follow it)
              Studio adds Paper, any custom accent color, and full
              palette extraction from the current wallpaper.

  The setup installs missing apps with winget, then copies the pack to
  Documents\Teshii. It never deletes your settings.json, crosshair.json,
  wallpapers, cursors or existing Lively library. If winget is missing it
  still installs the studio files and tells you how to get the apps.

  Preview without changing anything:
      setup.bat -DryRun
  Force a language (skips the first menu):
      setup.bat -Language en
      setup.bat -Language fil
      setup.bat -Language ja

  Log    : %LOCALAPPDATA%\Teshii\setup.log
  Saves  : %LOCALAPPDATA%\Teshii\setup-language.txt
  Assets : setup-assets\ must stay next to Setup.ps1

  Windows cannot show a custom icon on a .bat file itself, so the icon is
  on Teshii Setup.lnk. The setup also creates Start menu shortcuts for both
  Teshii Studio and Teshii Setup.


NATIVE SHELL PREVIEW (developers, not installed by Setup)
  The repository also builds a native C# WPF/.NET 10 shell:
      dotnet build Teshii.slnx
      .\src\Teshii.App\bin\Debug\net10.0-windows\Teshii.Studio.exe

  It currently provides a real Start menu (installed shortcuts plus packaged
  apps), search and keyboard launch, 15 shared themes, Start-menu layout and
  global-hotkey settings, an environment Diagnostics page, and atomic settings
  recovery. It does not replace Explorer or the PowerShell studio.

  Setup.ps1 does not install this preview. The Start menu runs inside Studio,
  so closing Studio closes the menu. Taskbar, dock, theme editor/store and a
  shell recovery page are not implemented yet. Requires the .NET Desktop
  Runtime 10. See COMPATIBILITY.md and SHELL_ARCHITECTURE.md for the verified
  matrix and known limits.


OPEN THE MANAGER
  Start menu  : search "Teshii Studio"
  Desktop     : Teshii Studio shortcut (desktop icons are currently hidden)
  Direct      : Documents\Teshii\Teshii Studio.ps1

  One window, five tabs:

  WALLPAPERS   search 2,397 clips from youtube.com/@TeshiiSan
               SET BG = download, build a seamless loop, apply with Lively
               DL     = save the raw 1080p clip to Documents\Mavuika\Downloads
               CUSTOM BACKGROUND: paste a YouTube link, choose your own
               video file, or choose a photo. Photos are set as the Windows
               wallpaper instantly and are never tinted. Videos are trimmed
               to 45s / 90s / 2m / 3m (or full) and become seamless loops.
               RAIN + AMBIENCE: six online rain picks with 90-second loops,
               plus SEARCH RAIN ONLINE for more.
               OLD WALLPAPER = return to the static blue mountain image

  CURSORS      Gold, Frost, Violet, Ember, Mono and Wallpaper tints
               five shapes: Classic, Dot, Ring, Cross, Blade
               DRAW YOUR OWN CURSOR: sketch a pointer in the 64x64 grid,
               click SET HOTSPOT, then BUILD + USE CURSOR. It becomes a real
               multi-size .cur set in the active palette and is registered
               as "Teshii Drawn" in the Windows scheme list.
               Auto-match follows the widget theme
               Installed Windows schemes can be applied from a dropdown
               INSTALL PACK FOLDER maps Arrow/Hand/IBeam/Wait/etc by filename
               RESTORE ORIGINAL always returns your old Windows cursor

  CROSSHAIR    gaming overlay: Cross, Dot, Circle, T, X or your own drawing
               DRAW YOUR OWN CROSSHAIR: turn drawing on, drag on the preview,
               then USE CUSTOM. Strokes are saved to crosshair.json and the
               overlay scales them to the custom size slider.
               color, size, gap, thickness, opacity and black outline
               click pump animation with adjustable strength
               centered, click-through, never steals mouse or keyboard input
               Ctrl+Alt+X hides/shows it, Ctrl+Alt+Q quits it
               SHOW CROSSHAIR starts it; HIDE stops it

  WIDGETS      twelve Rainmeter widgets: clock, system, player, spectrum,
               date, countdown, drives, network, battery, volume, launcher,
               notes
               eight styles: Signature, Glass, Minimal, Neon, Terminal,
               Nordic, Sakura, Bold
               fonts, corner radius, opacity, drives, countdown target,
               notes text and launch tiles
               import a skin folder, import a .zip or download a pack by URL
               ARRANGE WIDGETS reflows everything into two clean columns

  DESKTOP LOOK dark mode + transparency for Start menu and apps
               Start + taskbar accent can follow the widget color
               CLEAN SUGGESTIONS removes Microsoft app suggestions
               taskbar blur through TranslucentTB
               six named palettes, any custom accent color, plus full
               wallpaper palette extraction
               MATCH WALLPAPER NOW builds widgets, Start, cursor and
               crosshair colors from the current wallpaper thumbnail
               old wallpaper / rain city car scene / open Lively


CURRENT LOOK
  Wallpaper   Danica Montagem Shirt Blue! - seamless loop by TeshiiSan
              (Lively is running; static fallback is the blue mountain)
  Widgets     Rainmeter clock, system, now playing, audio spectrum
              Frost palette, header now reads TESHIISAN // LIVE
  Taskbar     TranslucentTB blur + dark Windows theme
  Cursor      Teshii Frost, auto-match enabled
  Crosshair   off until you press SHOW CROSSHAIR

  The widgets and cursor are recolored by the manager - the wallpaper is
  never tinted or hue-shifted.


REVERT ANYTHING
  Old wallpaper   DESKTOP LOOK > OLD BLUE WALLPAPER
  Original cursor CURSORS > RESTORE ORIGINAL
  Default taskbar DESKTOP LOOK > WINDOWS DEFAULT
  Start accent    DESKTOP LOOK > turn off "accent follows" (leaves the
                  current Windows accent in place)
  Start ads       DESKTOP LOOK > RESET SUGGESTIONS
  Crosshair       CROSSHAIR > HIDE, or Ctrl+Alt+Q
  Widgets off     Rainmeter tray icon > Manage > close skins
  Everything      Documents\Mavuika\backup\ has the original wallpaper and
                  cursor registry export.

  The original blue mountain master is:
  Documents\Mavuika\backup\old-wallpaper.png


START MENU NOTES
  Windows 10 does not support a custom Start background image without a
  third-party shell replacement. The studio changes what Windows allows:

  - dark Start, taskbar and apps with acrylic transparency
  - Windows accent color matched to Crimson/Frost/Violet/Ember/Mono
  - app suggestions, suggested installs and recent app/history turned off
  - a shortcut to the official Start settings page

  The accent also colors the taskbar and title bars. If Start does not
  refresh immediately, use RESTART EXPLORER once. Suggestion and recent-list
  changes may also need that one Explorer restart. To pin the studio itself,
  right-click Teshii Studio in the Start app list and choose Pin to Start.


TESHI START PANEL
  Open        : Ctrl+Alt+S anywhere, or Start menu > Teshii Start
  Files       : Documents\Teshii\TeshiiStart.ps1
                Documents\Teshii\pinned.json
  Search      : every Start menu shortcut plus every UWP app
  Pinned      : edit pinned.json, or use WIDGETS > START section in Studio
  Power menu  : lock, sleep, restart, shut down, sign out
  Accent      : follows the active palette, including the wallpaper palette
  Windows Start is untouched; this is an extra panel, not a shell replace.


WIDGET PACKS
  Teshii ships 12 skins under Documents\Rainmeter\Skins\Mavuika.
  Imported packs are copied there and registered in widgets.json /
  widget-packs.json, so they survive a Rainmeter restart.

  LOAD          activate the selected skin
  IMPORT FOLDER copy a downloaded skin folder and register it
  IMPORT .ZIP   unpack a Rainmeter skin archive safely
  DOWNLOAD PACK paste a direct http(s) link to a .zip
  OPEN SKINS FOLDER  for .rmskin installers - let Rainmeter install those,
                     then press REFRESH

  Every skin reads @Resources\Options.inc for fonts, corner radius, notes,
  drives, countdown and launcher targets. @Resources\Palette.inc is written
  by Studio when the palette changes.


CATALOG + DOWNLOAD
  Searchable gallery: Documents\Mavuika\Catalog\index.html
  2,397 clips (1,105 videos + 1,292 shorts), 212 tracks.

  In any NEW terminal:
      download <video-id>

  Saves a 1080p mp4 to Documents\Mavuika\Downloads without touching the
  desktop. The studio's DL button runs the same script.


WALLPAPER NOTES
  Lively library : %LOCALAPPDATA%\Lively Wallpaper\Library\wallpapers
  Teshii cache   : Documents\Teshii\Wallpapers
  Each SET BG run keeps the loop + thumbnail, removes the big source file.
  Lively auto-start is ON so the video returns after login.
  OLD BLUE WALLPAPER closes the Lively wallpaper and restores the image.
  SET BG now hides the Lively window after applying the loop.

  RAIN CITY CAR SCENE builds a self-contained web wallpaper: neon rainy
  street, idling JDM coupe, procedural rain and engine/rain audio. It is
  applied through Lively and also gets a thumbnail for palette matching.

  WALLPAPER PALETTE
  Auto Theme samples the active wallpaper thumbnail (or the Windows
  wallpaper for static images), picks the strongest usable color, then
  derives accent, highlight and panel colors. It recolors widgets, Start
  accent, Wallpaper cursors and crosshair. The wallpaper image itself is
  never tinted, hue-shifted or modified.


CROSSHAIR NOTES
  Settings file : Documents\Teshii\crosshair.json
  Overlay script: Documents\Teshii\Crosshair.ps1
  PID file      : Documents\Teshii\crosshair.pid

  The overlay is a transparent topmost window centered on the primary
  display. It uses WS_EX_TRANSPARENT, so clicks pass straight through to
  the game. It works over borderless and windowed games; exclusive
  fullscreen games may cover it, so use borderless mode if it disappears.

  Ctrl+Alt+X toggles visibility. Ctrl+Alt+Q closes the overlay process.
  The studio can also start, restart or stop it. Changing a slider updates
  the preview only; press SHOW/RESTART to apply the new shape in-game.
  The click pump scales the crosshair briefly on left, right or middle
  click; set its strength in CROSSHAIR > pump, or turn it off there.


CURSOR BACKUP
  Original scheme: Documents\Mavuika\backup\cursors\cursors-backup.reg
  Original files : Documents\Mavuika\backup\cursors\Arrow.cur / Hand.cur
  Double-click the .reg and sign out for a manual restore.

  On a fresh PC the setup writes cursors-backup.reg from that PC's current
  cursor settings first, so RESTORE ORIGINAL returns that user's scheme.
  Existing backups are never overwritten.


SECURITY NOTE
  The old "SysHelper" autorun (D:\Unigram\trojan.exe, unsigned) was removed:
  process stopped, file deleted, Run entries cleared. SHA-256 is kept in
  Documents\Mavuika\quarantine\trojan-info.txt.


TIPS
  - Rainmeter starts 8 seconds after login so the desktop appears first.
  - `download` works in new terminals only; already-open shells keep the old PATH.
  - WebNowPlaying needs its browser extension for browser media.
  - The crosshair preview is inside the studio; it never pops a test window
    until you press SHOW CROSSHAIR.
