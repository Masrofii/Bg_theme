[CmdletBinding()]
param(
    [ValidateSet('en', 'fil', 'ja')]
    [string]$Language,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$SetupVersion = '1.0.0'

try {
    $Host.UI.RawUI.WindowTitle = 'Teshii Setup'
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch { }

# ------------------------------------------------------------------
#  paths
# ------------------------------------------------------------------
$SetupDir = $PSScriptRoot
if (-not $SetupDir) { $SetupDir = (Get-Location).Path }
$AssetsDir = Join-Path $SetupDir 'setup-assets'

$Docs = [Environment]::GetFolderPath('MyDocuments')
if (-not $Docs) { $Docs = Join-Path $env:USERPROFILE 'Documents' }
$DestRoot = Join-Path $Docs 'Teshii'
$MavuikaDest = Join-Path $Docs 'Mavuika'
$RainmeterSkins = Join-Path $Docs 'Rainmeter\Skins\Mavuika'
$RainmeterIni = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
$StudioScript = Join-Path $DestRoot 'Teshii Studio.ps1'
$StartPanelScript = Join-Path $DestRoot 'TeshiiStart.ps1'
$IconSource = Join-Path $SetupDir 'TeshiiSetup.ico'
$IconDest = Join-Path $DestRoot 'TeshiiSetup.ico'
$LangFile = Join-Path $env:LOCALAPPDATA 'Teshii\setup-language.txt'
$LogFile = Join-Path $env:LOCALAPPDATA 'Teshii\setup.log'

$StorageLib = Join-Path $SetupDir 'Teshii.Storage.ps1'
if (Test-Path -LiteralPath $StorageLib) { . $StorageLib }

function Get-RainmeterPath {
    $candidates = New-Object System.Collections.ArrayList
    [void]$candidates.Add((Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe'))
    if (${env:ProgramFiles(x86)}) {
        [void]$candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Rainmeter\Rainmeter.exe'))
    }
    if ($env:LOCALAPPDATA) {
        [void]$candidates.Add((Join-Path $env:LOCALAPPDATA 'Rainmeter\Rainmeter.exe'))
    }
    foreach ($path in $candidates) {
        if (Test-Path -LiteralPath $path) { return $path }
    }
    return $null
}

$script:IsAdmin = $false
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    $script:IsAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { }

$script:AppFailures = New-Object System.Collections.ArrayList
$script:InstalledApps = New-Object System.Collections.ArrayList

foreach ($dir in @((Split-Path $LangFile -Parent), (Split-Path $LogFile -Parent))) {
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
}

function Write-Log([string]$Message) {
    try {
        Add-Content -LiteralPath $LogFile -Value ("[{0}] {1}" -f (Get-Date -Format 's'), $Message) -Encoding UTF8
    } catch { }
}

# ------------------------------------------------------------------
#  themes
# ------------------------------------------------------------------
$ThemeOrder = @('Crimson', 'Frost', 'Violet', 'Ember', 'Mono')
$ThemeData = [ordered]@{
    Crimson = @{ Red = '230,28,28'; Gold = '233,190,110'; Line = '230,28,28,130'; Panel = '26,7,9,188'; Dot = '#E61C1C'; Cursor = 'Gold'; Console = 'Red' }
    Frost   = @{ Red = '56,189,248'; Gold = '216,240,255'; Line = '56,189,248,130'; Panel = '7,18,28,188'; Dot = '#38BDF8'; Cursor = 'Frost'; Console = 'Cyan' }
    Violet  = @{ Red = '168,85,247'; Gold = '240,200,255'; Line = '168,85,247,130'; Panel = '18,9,27,188'; Dot = '#A855F7'; Cursor = 'Violet'; Console = 'Magenta' }
    Ember   = @{ Red = '255,110,40'; Gold = '255,205,140'; Line = '255,110,40,130'; Panel = '26,12,7,188'; Dot = '#FF6E28'; Cursor = 'Ember'; Console = 'DarkYellow' }
    Mono    = @{ Red = '236,236,236'; Gold = '176,176,176'; Line = '236,236,236,120'; Panel = '17,17,17,190'; Dot = '#D7D7D7'; Cursor = 'Mono'; Console = 'White' }
}

$LanguageNames = [ordered]@{
    en  = 'English'
    fil = 'Filipino'
    ja  = '日本語'
}

# ------------------------------------------------------------------
#  text
# ------------------------------------------------------------------
$AllText = @{
    en = @{
        AppName = 'T E S H I I S A N   / /   S E T U P'
        Tagline = 'desktop pack installer'
        Welcome = 'Welcome to the Teshii desktop pack.'
        Intro = 'This installs the studio, widgets, wallpaper tools and the apps that power them.'
        ModeTitle = 'INSTALL MODE'
        ModeHint = 'Press Enter for Full setup, or pick 1-4.'
        ModeFull = 'Full setup'
        ModeFullHelp = 'Studio, widgets, gallery, apps, shortcuts and Start look.'
        ModeCustom = 'Custom setup'
        ModeCustomHelp = 'Pick exactly what you want.'
        ModeRepair = 'Repair / update'
        ModeRepairHelp = 'Refresh files and skins. Keep settings, cursors and apps.'
        ModeExit = 'Exit'
        Choose = 'Choose'
        ComponentsTitle = 'CHOOSE COMPONENTS'
        ComponentsHint = 'Type numbers to toggle (for example 1 3), A = all, N = none, Enter = continue.'
        ComponentsPrompt = 'Toggle'
        ToggleOn = '[x]'
        ToggleOff = '[ ]'
        CompStudio = 'Teshii Studio + crosshair + shortcuts'
        CompWidgets = 'Rainmeter widgets + skins'
        CompGallery = 'Wallpaper gallery + downloader tools'
        CompLively = 'Lively Wallpaper app'
        CompTaskbar = 'TranslucentTB taskbar app'
        CompLook = 'Dark Start + theme accent + clean suggestions'
        CompStudioShort = 'Studio'
        CompWidgetsShort = 'Widgets'
        CompGalleryShort = 'Gallery'
        CompLivelyShort = 'Lively'
        CompTaskbarShort = 'Taskbar'
        CompLookShort = 'Start look'
        NeedOne = 'Choose at least one component.'
        ThemeTitle = 'WIDGET THEME'
        ThemeHint = 'Widgets, Start accent and auto cursor follow this color.'
        ThemePrompt = 'Theme'
        SummaryTitle = 'READY TO INSTALL'
        SummaryLang = 'Language'
        SummaryDest = 'Install folder'
        SummaryTheme = 'Theme'
        SummaryComponents = 'Components'
        SummaryApps = 'Apps to install'
        SummarySkip = 'Already present'
        SummaryNone = 'none'
        Proceed = 'Install with these choices?'
        NoAdmin = 'Windows may ask for administrator approval while installing apps.'
        DryRunNotice = 'DRY RUN: no files, registry keys or apps will be changed.'
        SetupCancelled = 'Setup cancelled. Nothing was changed.'
        InstallingTitle = 'INSTALLING'
        StepFiles = 'Studio files'
        StepSkins = 'Rainmeter widgets'
        StepWidgets = 'Starting widgets'
        StepGallery = 'Wallpaper gallery'
        StepApps = 'Applications'
        StepShortcuts = 'Shortcuts'
        StepLook = 'Start menu look'
        StatusDone = 'done'
        StatusSkipped = 'skipped'
        StatusFailed = 'failed'
        AppInstalling = 'installing'
        AppDone = 'installed'
        AppAlready = 'already present'
        AppFailed = 'failed'
        WingetMissing = 'winget is not available on this PC.'
        WingetHint = 'Install App Installer from the Microsoft Store, then run setup again. Studio files still install.'
        CompleteTitle = 'SETUP COMPLETE'
        CompleteHint = 'Open Teshii Studio from the Start menu. If the Start accent does not refresh, restart Explorer once.'
        LaunchPrompt = 'Launch Teshii Studio now?'
        Thanks = 'Press Enter to close.'
        LogLabel = 'Log'
        InvalidChoice = 'Invalid choice. Try again.'
        PressEnter = 'Press Enter to continue.'
        ErrorTitle = 'SETUP ERROR'
        SourceMissing = 'Setup files are incomplete.'
        DryRunDone = 'Dry run finished. Nothing was changed.'
        WidgetsRunning = 'Rainmeter is already running.'
        WidgetsStarted = 'Rainmeter started.'
        SettingsKept = 'Existing settings and cursors are kept.'
        SomeAppsFailed = 'Some apps did not install. Check the log.'
        PathRefreshed = 'PATH refreshed for this session.'
    }
    fil = @{
        AppName = 'T E S H I I S A N   / /   S E T U P'
        Tagline = 'installer ng desktop pack'
        Welcome = 'Maligayang pagdating sa Teshii desktop pack.'
        Intro = 'Ise-set up nito ang studio, widgets, wallpaper tools at ang mga app na kailangan nila.'
        ModeTitle = 'PARAAN NG PAG-INSTALL'
        ModeHint = 'Enter para sa Buong setup, o pumili ng 1-4.'
        ModeFull = 'Buong setup'
        ModeFullHelp = 'Studio, widgets, gallery, apps, shortcuts at Start look.'
        ModeCustom = 'Custom setup'
        ModeCustomHelp = 'Piliin mismo kung ano ang gusto mo.'
        ModeRepair = 'Ayusin / i-update'
        ModeRepairHelp = 'I-refresh ang files at skins. Itatago ang settings, cursors at apps.'
        ModeExit = 'Lumabas'
        Choose = 'Piliin'
        ComponentsTitle = 'PUMILI NG COMPONENTS'
        ComponentsHint = 'I-type ang numero para i-toggle (hal. 1 3), A = lahat, N = wala, Enter = tuloy.'
        ComponentsPrompt = 'I-toggle'
        ToggleOn = '[x]'
        ToggleOff = '[ ]'
        CompStudio = 'Teshii Studio + crosshair + shortcuts'
        CompWidgets = 'Rainmeter widgets + skins'
        CompGallery = 'Wallpaper gallery + downloader tools'
        CompLively = 'Lively Wallpaper app'
        CompTaskbar = 'TranslucentTB taskbar app'
        CompLook = 'Dark Start + theme accent + malinis na suggestions'
        CompStudioShort = 'Studio'
        CompWidgetsShort = 'Widgets'
        CompGalleryShort = 'Gallery'
        CompLivelyShort = 'Lively'
        CompTaskbarShort = 'Taskbar'
        CompLookShort = 'Start look'
        NeedOne = 'Pumili ng kahit isang component.'
        ThemeTitle = 'TEMA NG WIDGET'
        ThemeHint = 'Susunod dito ang widgets, Start accent at auto cursor.'
        ThemePrompt = 'Tema'
        SummaryTitle = 'HANDA NANG I-INSTALL'
        SummaryLang = 'Wika'
        SummaryDest = 'Install folder'
        SummaryTheme = 'Tema'
        SummaryComponents = 'Mga component'
        SummaryApps = 'I-install na apps'
        SummarySkip = 'Nandiyan na'
        SummaryNone = 'wala'
        Proceed = 'I-install gamit ang mga ito?'
        NoAdmin = 'Maaaring humingi ng administrator approval ang Windows habang nag-i-install ng apps.'
        DryRunNotice = 'DRY RUN: walang file, registry o app na mababago.'
        SetupCancelled = 'Kinansela ang setup. Walang nabago.'
        InstallingTitle = 'NAGI-INSTALL'
        StepFiles = 'Studio files'
        StepSkins = 'Rainmeter widgets'
        StepWidgets = 'Sinisimulan ang widgets'
        StepGallery = 'Wallpaper gallery'
        StepApps = 'Mga application'
        StepShortcuts = 'Mga shortcut'
        StepLook = 'Start menu look'
        StatusDone = 'tapos'
        StatusSkipped = 'nilaktawan'
        StatusFailed = 'bigo'
        AppInstalling = 'nagi-install'
        AppDone = 'na-install'
        AppAlready = 'nandiyan na'
        AppFailed = 'bigo'
        WingetMissing = 'Wala ang winget sa PC na ito.'
        WingetHint = 'I-install ang App Installer mula sa Microsoft Store, tapos patakbuhin ulit ang setup. Mai-install pa rin ang studio files.'
        CompleteTitle = 'TAPOS NA ANG SETUP'
        CompleteHint = 'Buksan ang Teshii Studio sa Start menu. Kung hindi nag-refresh ang Start accent, i-restart ang Explorer nang isang beses.'
        LaunchPrompt = 'Buksan ang Teshii Studio ngayon?'
        Thanks = 'Pindutin ang Enter para isara.'
        LogLabel = 'Log'
        InvalidChoice = 'Hindi valid ang pinili. Subukan ulit.'
        PressEnter = 'Pindutin ang Enter para magpatuloy.'
        ErrorTitle = 'ERROR SA SETUP'
        SourceMissing = 'Kulang ang setup files.'
        DryRunDone = 'Tapos ang dry run. Walang nabago.'
        WidgetsRunning = 'Nakatakbo na ang Rainmeter.'
        WidgetsStarted = 'Sinimulan ang Rainmeter.'
        SettingsKept = 'Itatago ang existing settings at cursors.'
        SomeAppsFailed = 'May mga app na hindi na-install. Tingnan ang log.'
        PathRefreshed = 'Na-refresh ang PATH para sa session na ito.'
    }
    ja = @{
        AppName = 'T E S H I I S A N   / /   S E T U P'
        Tagline = 'デスクトップパック インストーラー'
        Welcome = 'Teshii デスクトップパックへようこそ。'
        Intro = 'スタジオ、ウィジェット、壁紙ツールと必要なアプリをセットアップします。'
        ModeTitle = 'インストール方法'
        ModeHint = 'Enter でフルセットアップ、または 1-4 を選択。'
        ModeFull = 'フルセットアップ'
        ModeFullHelp = 'スタジオ、ウィジェット、ギャラリー、アプリ、ショートカット、Start の見た目。'
        ModeCustom = 'カスタムセットアップ'
        ModeCustomHelp = '必要なものだけを選びます。'
        ModeRepair = '修復 / 更新'
        ModeRepairHelp = 'ファイルとスキンを更新します。設定、カーソル、アプリは保持します。'
        ModeExit = '終了'
        Choose = '選択'
        ComponentsTitle = 'コンポーネントを選択'
        ComponentsHint = '番号で切り替え（例 1 3）、A = すべて、N = なし、Enter = 次へ。'
        ComponentsPrompt = '切り替え'
        ToggleOn = '[x]'
        ToggleOff = '[ ]'
        CompStudio = 'Teshii Studio + クロスヘア + ショートカット'
        CompWidgets = 'Rainmeter ウィジェット + スキン'
        CompGallery = '壁紙ギャラリー + ダウンロードツール'
        CompLively = 'Lively Wallpaper アプリ'
        CompTaskbar = 'TranslucentTB タスクバーアプリ'
        CompLook = 'ダーク Start + テーマアクセント + 提案を整理'
        CompStudioShort = 'スタジオ'
        CompWidgetsShort = 'ウィジェット'
        CompGalleryShort = 'ギャラリー'
        CompLivelyShort = 'Lively'
        CompTaskbarShort = 'タスクバー'
        CompLookShort = 'Start'
        NeedOne = '少なくとも1つ選択してください。'
        ThemeTitle = 'ウィジェットテーマ'
        ThemeHint = 'ウィジェット、Start アクセント、自動カーソルがこの色に合わせます。'
        ThemePrompt = 'テーマ'
        SummaryTitle = 'インストール準備完了'
        SummaryLang = '言語'
        SummaryDest = 'インストール先'
        SummaryTheme = 'テーマ'
        SummaryComponents = 'コンポーネント'
        SummaryApps = 'インストールするアプリ'
        SummarySkip = 'インストール済み'
        SummaryNone = 'なし'
        Proceed = 'この内容でインストールしますか？'
        NoAdmin = 'アプリのインストール中に管理者の承認が求められる場合があります。'
        DryRunNotice = 'DRY RUN: ファイル、レジストリ、アプリは変更されません。'
        SetupCancelled = 'セットアップをキャンセルしました。変更はありません。'
        InstallingTitle = 'インストール中'
        StepFiles = 'スタジオファイル'
        StepSkins = 'Rainmeter ウィジェット'
        StepWidgets = 'ウィジェットを起動'
        StepGallery = '壁紙ギャラリー'
        StepApps = 'アプリケーション'
        StepShortcuts = 'ショートカット'
        StepLook = 'Start メニューの見た目'
        StatusDone = '完了'
        StatusSkipped = 'スキップ'
        StatusFailed = '失敗'
        AppInstalling = 'インストール中'
        AppDone = 'インストール完了'
        AppAlready = 'インストール済み'
        AppFailed = '失敗'
        WingetMissing = 'この PC に winget がありません。'
        WingetHint = 'Microsoft Store から App Installer を入れて、もう一度 setup を実行してください。スタジオのファイルはインストールされます。'
        CompleteTitle = 'セットアップ完了'
        CompleteHint = 'スタートメニューから Teshii Studio を開いてください。Start アクセントが変わらない場合は Explorer を一度再起動してください。'
        LaunchPrompt = '今すぐ Teshii Studio を起動しますか？'
        Thanks = 'Enter を押して閉じます。'
        LogLabel = 'ログ'
        InvalidChoice = '無効な選択です。もう一度入力してください。'
        PressEnter = 'Enter を押して続行します。'
        ErrorTitle = 'セットアップエラー'
        SourceMissing = 'セットアップファイルが不足しています。'
        DryRunDone = 'ドライラン完了。何も変更されていません。'
        WidgetsRunning = 'Rainmeter はすでに実行中です。'
        WidgetsStarted = 'Rainmeter を起動しました。'
        SettingsKept = '既存の設定とカーソルは保持されます。'
        SomeAppsFailed = '一部のアプリをインストールできませんでした。ログを確認してください。'
        PathRefreshed = 'このセッションの PATH を更新しました。'
    }
}

function Get-TranslationTable([string]$Lang) {
    $table = @{}
    foreach ($key in $AllText.en.Keys) { $table[$key] = $AllText.en[$key] }
    if ($AllText.ContainsKey($Lang)) {
        foreach ($key in $AllText[$Lang].Keys) { $table[$key] = $AllText[$Lang][$key] }
    }
    return $table
}

# ------------------------------------------------------------------
#  ui helpers
# ------------------------------------------------------------------
function Clear-Screen {
    try { Clear-Host } catch { }
}

function Write-Banner {
    Write-Host ''
    Write-Host '  +----------------------------------------------------------+' -ForegroundColor DarkRed
    Write-Host '  |  T E S H I I S A N   / /   S E T U P                    |' -ForegroundColor White
    Write-Host '  |  desktop pack installer                                  |' -ForegroundColor DarkGray
    Write-Host '  +----------------------------------------------------------+' -ForegroundColor DarkRed
}

function Write-ScreenTitle([string]$Title) {
    Write-Banner
    Write-Host ''
    Write-Host "  $Title" -ForegroundColor Red
    Write-Host ('  ' + ('-' * 58)) -ForegroundColor DarkRed
}

function Write-Option([string]$Key, [string]$Label, [string]$Help) {
    Write-Host "    [$Key]  $Label" -ForegroundColor White
    if ($Help) { Write-Host "          $Help" -ForegroundColor DarkGray }
}

function Write-Muted([string]$Text) {
    Write-Host "  $Text" -ForegroundColor DarkGray
}

function Write-Warn([string]$Text) {
    Write-Host "  $Text" -ForegroundColor Yellow
}

function Write-KeyValue([string]$Label, [string]$Value) {
    Write-Host ("  {0,-19}" -f ($Label + ':')) -NoNewline -ForegroundColor DarkGray
    Write-Host $Value -ForegroundColor White
}

function Read-Text([string]$Prompt) {
    Write-Host ''
    Write-Host "  $Prompt" -ForegroundColor Gray
    Write-Host '  > ' -NoNewline -ForegroundColor Red
    return [string](Read-Host)
}

function Read-Confirm([string]$Prompt, [bool]$DefaultYes) {
    $hint = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    while ($true) {
        $answer = (Read-Text "$Prompt  $hint").Trim().ToLowerInvariant()
        if ($answer -eq '') { return $DefaultYes }
        if ($answer -in @('y', 'yes', 'oo', 'opo', 'はい')) { return $true }
        if ($answer -in @('n', 'no', 'hindi', 'いいえ')) { return $false }
        Write-Warn $script:T.InvalidChoice
    }
}

function Wait-Enter([string]$Message) {
    Write-Host ''
    Write-Host "  $Message" -ForegroundColor DarkGray
    try { [void](Read-Host) } catch { }
}

function Test-SamePath([string]$A, [string]$B) {
    try {
        return [string]::Equals(
            [IO.Path]::GetFullPath($A).TrimEnd('\'),
            [IO.Path]::GetFullPath($B).TrimEnd('\'),
            [StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

# ------------------------------------------------------------------
#  language
# ------------------------------------------------------------------
function Select-Language {
    $remembered = 'en'
    if (Test-Path -LiteralPath $LangFile) {
        $saved = (Get-Content -LiteralPath $LangFile -Raw).Trim()
        if ($LanguageNames.Contains($saved)) { $remembered = $saved }
    }
    $keys = @('en', 'fil', 'ja')
    while ($true) {
        Clear-Screen
        Write-Banner
        Write-Host ''
        Write-Host '  Select language  /  Pumili ng wika  /  言語を選択' -ForegroundColor Gray
        Write-Host ''
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $mark = if ($keys[$i] -eq $remembered) { '*' } else { ' ' }
            Write-Host ("    [{0}] {1}  {2}" -f ($i + 1), $mark, $LanguageNames[$keys[$i]]) -ForegroundColor White
        }
        Write-Host ''
        Write-Host "  Press Enter for $($LanguageNames[$remembered])." -ForegroundColor DarkGray
        $answer = (Read-Text 'Language [1-3]').Trim()
        if ($answer -eq '') { return $remembered }
        if ($answer -in @('1', '2', '3')) { return $keys[[int]$answer - 1] }
        Write-Warn 'Invalid choice / Hindi valid / 無効な選択'
        Start-Sleep -Milliseconds 700
    }
}

function Save-Language([string]$Lang) {
    if ($DryRun) { return }
    try {
        Set-Content -LiteralPath $LangFile -Value $Lang -Encoding ASCII
    } catch { }
}

# ------------------------------------------------------------------
#  menus
# ------------------------------------------------------------------
function Show-MainMenu {
    while ($true) {
        Clear-Screen
        Write-Banner
        Write-Host ''
        Write-Host "  $($script:T.Welcome)" -ForegroundColor White
        Write-Host "  $($script:T.Intro)" -ForegroundColor DarkGray
        Write-Host ''
        Write-Host "  $($script:T.ModeTitle)" -ForegroundColor Red
        Write-Host ('  ' + ('-' * 58)) -ForegroundColor DarkRed
        Write-Option '1' $script:T.ModeFull $script:T.ModeFullHelp
        Write-Option '2' $script:T.ModeCustom $script:T.ModeCustomHelp
        Write-Option '3' $script:T.ModeRepair $script:T.ModeRepairHelp
        Write-Option '4' $script:T.ModeExit ''
        Write-Host ''
        Write-Muted $script:T.ModeHint
        Write-Muted $script:T.SettingsKept
        $answer = (Read-Text $script:T.Choose).Trim()
        switch ($answer) {
            '' { return 'full' }
            '1' { return 'full' }
            '2' { return 'custom' }
            '3' { return 'repair' }
            '4' { return 'exit' }
            default {
                Write-Warn $script:T.InvalidChoice
                Start-Sleep -Milliseconds 700
            }
        }
    }
}

function Show-Components {
    $order = @('Studio', 'Widgets', 'Gallery', 'Lively', 'Taskbar', 'Look')
    while ($true) {
        Clear-Screen
        Write-ScreenTitle $script:T.ComponentsTitle
        Write-Host ''
        Write-Muted $script:T.ComponentsHint
        Write-Host ''
        for ($i = 0; $i -lt $order.Count; $i++) {
            $key = $order[$i]
            $mark = if ($script:Selection[$key]) { $script:T.ToggleOn } else { $script:T.ToggleOff }
            $color = if ($script:Selection[$key]) { 'White' } else { 'DarkGray' }
            Write-Host ("    [{0}]  {1}  {2}" -f ($i + 1), $mark, $script:T["Comp$key"]) -ForegroundColor $color
        }
        Write-Host ''
        $answer = (Read-Text $script:T.ComponentsPrompt).Trim()
        if ($answer -eq '') {
            $any = $false
            foreach ($k in $order) { if ($script:Selection[$k]) { $any = $true } }
            if ($any) { return $true }
            Write-Warn $script:T.NeedOne
            Start-Sleep -Milliseconds 800
            continue
        }
        if ($answer -ieq 'a') {
            foreach ($k in $order) { $script:Selection[$k] = $true }
            continue
        }
        if ($answer -ieq 'n') {
            foreach ($k in $order) { $script:Selection[$k] = $false }
            continue
        }
        $bad = $false
        foreach ($piece in ($answer -split '[,\s]+')) {
            if (-not $piece) { continue }
            if ($piece -match '^\d+$') {
                $idx = [int]$piece - 1
                if ($idx -ge 0 -and $idx -lt $order.Count) {
                    $key = $order[$idx]
                    $script:Selection[$key] = -not $script:Selection[$key]
                } else { $bad = $true }
            } else { $bad = $true }
        }
        if ($bad) {
            Write-Warn $script:T.InvalidChoice
            Start-Sleep -Milliseconds 700
        }
    }
}

function Show-Theme {
    while ($true) {
        Clear-Screen
        Write-ScreenTitle $script:T.ThemeTitle
        Write-Host ''
        Write-Muted $script:T.ThemeHint
        Write-Host ''
        for ($i = 0; $i -lt $ThemeOrder.Count; $i++) {
            $name = $ThemeOrder[$i]
            $mark = if ($name -eq $script:Theme) { '*' } else { ' ' }
            Write-Host ("    [{0}] {1} " -f ($i + 1), $mark) -NoNewline -ForegroundColor White
            Write-Host '    ' -NoNewline -BackgroundColor $ThemeData[$name].Console
            Write-Host "  $name" -ForegroundColor Gray
        }
        Write-Host ''
        Write-Host "  Press Enter for $($script:Theme)." -ForegroundColor DarkGray
        $answer = (Read-Text $script:T.ThemePrompt).Trim()
        if ($answer -eq '') { return $script:Theme }
        if ($answer -match '^[1-5]$') { return $ThemeOrder[[int]$answer - 1] }
        if ($ThemeOrder -contains $answer) { return $answer }
        Write-Warn $script:T.InvalidChoice
        Start-Sleep -Milliseconds 700
    }
}

# ------------------------------------------------------------------
#  apps
# ------------------------------------------------------------------
$AppCatalog = [ordered]@{
    Rainmeter = @{ Name = 'Rainmeter'; Id = 'Rainmeter.Rainmeter' }
    Lively    = @{ Name = 'Lively Wallpaper'; Id = 'rocksdanister.LivelyWallpaper' }
    Taskbar   = @{ Name = 'TranslucentTB'; Id = 'CharlesMilette.TranslucentTB' }
    YtDlp     = @{ Name = 'yt-dlp'; Id = 'yt-dlp.yt-dlp' }
    FFmpeg    = @{ Name = 'FFmpeg'; Id = 'Gyan.FFmpeg' }
}

function Test-AppInstalled([string]$Key) {
    switch ($Key) {
        'Rainmeter' {
            $paths = @(
                (Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe')
            )
            if (${env:ProgramFiles(x86)}) { $paths += (Join-Path ${env:ProgramFiles(x86)} 'Rainmeter\Rainmeter.exe') }
            foreach ($p in $paths) { if (Test-Path -LiteralPath $p) { return $true } }
            return $false
        }
        'Lively' {
            if (Get-Command Get-LivelyInstall -ErrorAction SilentlyContinue) {
                return [bool](Get-LivelyInstall).Found
            }
            return (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Lively Wallpaper\Lively.exe'))
        }
        'Taskbar' {
            return [bool](Get-AppxPackage -Name '*TranslucentTB*' -ErrorAction SilentlyContinue)
        }
        'YtDlp' {
            return [bool](Get-Command 'yt-dlp' -ErrorAction SilentlyContinue)
        }
        'FFmpeg' {
            return [bool]((Get-Command 'ffmpeg' -ErrorAction SilentlyContinue) -and (Get-Command 'ffprobe' -ErrorAction SilentlyContinue))
        }
        default { return $false }
    }
}

function Get-ThemeCursor([string]$Name) {
    return $ThemeData[$Name].Cursor
}

function Get-SavedTheme {
    $settings = Join-Path $DestRoot 'settings.json'
    if (Test-Path -LiteralPath $settings) {
        try {
            $j = Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json
            if ($j.theme -and $ThemeData.Contains([string]$j.theme)) { return [string]$j.theme }
        } catch { }
    }
    return 'Frost'
}

function New-Plan {
    $apps = New-Object System.Collections.ArrayList
    $present = New-Object System.Collections.ArrayList
    $components = New-Object System.Collections.ArrayList

    if ($script:Selection.Studio) { [void]$components.Add($script:T.CompStudioShort) }
    if ($script:Selection.Widgets) { [void]$components.Add($script:T.CompWidgetsShort) }
    if ($script:Selection.Gallery) { [void]$components.Add($script:T.CompGalleryShort) }
    if ($script:Selection.Lively) { [void]$components.Add($script:T.CompLivelyShort) }
    if ($script:Selection.Taskbar) { [void]$components.Add($script:T.CompTaskbarShort) }
    if ($script:Selection.Look) { [void]$components.Add($script:T.CompLookShort) }

    if (-not $script:Repair) {
        if ($script:Selection.Widgets) {
            if (Test-AppInstalled 'Rainmeter') { [void]$present.Add($AppCatalog.Rainmeter.Name) }
            else { [void]$apps.Add('Rainmeter') }
        }
        if ($script:Selection.Lively) {
            if (Test-AppInstalled 'Lively') { [void]$present.Add($AppCatalog.Lively.Name) }
            else { [void]$apps.Add('Lively') }
        }
        if ($script:Selection.Taskbar) {
            if (Test-AppInstalled 'Taskbar') { [void]$present.Add($AppCatalog.Taskbar.Name) }
            else { [void]$apps.Add('Taskbar') }
        }
        if ($script:Selection.Gallery) {
            if (Test-AppInstalled 'YtDlp') { [void]$present.Add($AppCatalog.YtDlp.Name) }
            else { [void]$apps.Add('YtDlp') }
            if (Test-AppInstalled 'FFmpeg') { [void]$present.Add($AppCatalog.FFmpeg.Name) }
            else { [void]$apps.Add('FFmpeg') }
        }
    }

    $wingetMissing = $false
    if ($apps.Count -gt 0) {
        $wingetMissing = -not [bool](Get-Command 'winget' -ErrorAction SilentlyContinue)
    }

    return [pscustomobject]@{
        Components    = @($components)
        Apps          = @($apps)
        Present       = @($present)
        WingetMissing = $wingetMissing
        ThemeRelevant = ($script:Selection.Studio -or $script:Selection.Widgets -or $script:Selection.Look)
    }
}

function Show-Summary($Plan) {
    Clear-Screen
    Write-ScreenTitle $script:T.SummaryTitle
    Write-Host ''
    Write-KeyValue $script:T.SummaryLang $LanguageNames[$script:Lang]
    Write-KeyValue $script:T.SummaryDest $DestRoot
    if ($Plan.ThemeRelevant) { Write-KeyValue $script:T.SummaryTheme $script:Theme }
    Write-KeyValue $script:T.SummaryComponents ($Plan.Components -join ', ')

    if ($Plan.Apps.Count -gt 0) {
        $appNames = @($Plan.Apps | ForEach-Object { $AppCatalog[$_].Name })
        Write-KeyValue $script:T.SummaryApps ($appNames -join ', ')
    } else {
        Write-KeyValue $script:T.SummaryApps $script:T.SummaryNone
    }
    if ($Plan.Present.Count -gt 0) {
        Write-KeyValue $script:T.SummarySkip ($Plan.Present -join ', ')
    }

    Write-Host ''
    if ($Plan.WingetMissing) {
        Write-Warn $script:T.WingetMissing
        Write-Muted $script:T.WingetHint
    }
    if (-not $script:IsAdmin -and $Plan.Apps.Count -gt 0) {
        Write-Muted $script:T.NoAdmin
    }
    if ($DryRun) {
        Write-Warn $script:T.DryRunNotice
    }
    Write-Host ''
    return (Read-Confirm $script:T.Proceed $true)
}

function Update-ProcessPath {
    try {
        $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        $user = [Environment]::GetEnvironmentVariable('Path', 'User')
        $parts = @()
        if ($machine) { $parts += $machine }
        if ($user) { $parts += $user }
        $env:Path = ($parts -join ';')
    } catch { }
}

function Install-WingetApp([string]$Key) {
    $app = $AppCatalog[$Key]
    if ($DryRun) {
        Write-Host "    $($app.Name)  ($($script:T.StatusSkipped))" -ForegroundColor DarkGray
        return $true
    }
    $winget = Get-Command 'winget' -ErrorAction SilentlyContinue
    if (-not $winget) { throw $script:T.WingetMissing }

    $outLog = Join-Path $env:TEMP ("teshii-{0}-out.log" -f $Key)
    $errLog = Join-Path $env:TEMP ("teshii-{0}-err.log" -f $Key)
    Remove-Item -LiteralPath $outLog, $errLog -Force -ErrorAction SilentlyContinue

    $arguments = @(
        'install', '--id', $app.Id, '--exact', '--silent',
        '--accept-package-agreements', '--accept-source-agreements',
        '--disable-interactivity'
    )
    Write-Log ("winget " + ($arguments -join ' '))
    $process = Start-Process -FilePath $winget.Source -ArgumentList $arguments -NoNewWindow -PassThru `
        -RedirectStandardOutput $outLog -RedirectStandardError $errLog

    $spin = @('|', '/', '-', '\')
    $started = Get-Date
    $i = 0
    try { [Console]::CursorVisible = $false } catch { }
    while (-not $process.HasExited) {
        $secs = [int]((Get-Date) - $started).TotalSeconds
        $line = "    {0}  {1}  {2}s" -f $app.Name, $spin[$i % 4], $secs
        Write-Host ("`r" + $line.PadRight(64)) -NoNewline -ForegroundColor DarkGray
        Start-Sleep -Milliseconds 180
        $i++
    }
    try { [Console]::CursorVisible = $true } catch { }
    Write-Host ("`r" + (' ' * 66) + "`r") -NoNewline

    $code = $process.ExitCode
    if ($code -eq 0) {
        Write-Host "    $($app.Name)  $($script:T.AppDone)" -ForegroundColor Green
        [void]$script:InstalledApps.Add($app.Name)
        Write-Log "winget $Key exit=0"
        return $true
    }

    $detail = ''
    foreach ($log in @($outLog, $errLog)) {
        if (Test-Path -LiteralPath $log) {
            $tail = (Get-Content -LiteralPath $log -Tail 6 -ErrorAction SilentlyContinue) -join ' | '
            if ($tail) { $detail += $tail + ' | ' }
        }
    }
    Write-Host "    $($app.Name)  $($script:T.AppFailed)  (winget $code)" -ForegroundColor Red
    Write-Log "winget $Key exit=$code $detail"
    return $false
}

function Install-Apps($Plan) {
    if ($Plan.Apps.Count -eq 0) {
        Write-Muted $script:T.SummaryNone
        return
    }
    if ($Plan.WingetMissing) {
        Write-Warn $script:T.WingetMissing
        Write-Muted $script:T.WingetHint
        return
    }
    foreach ($key in $Plan.Apps) {
        if (Test-AppInstalled $key) {
            Write-Host "    $($AppCatalog[$key].Name)  $($script:T.AppAlready)" -ForegroundColor DarkGray
            continue
        }
        $ok = Install-WingetApp $key
        if (-not $ok) { [void]$script:AppFailures.Add($AppCatalog[$key].Name) }
    }
    Update-ProcessPath
    return ($script:AppFailures.Count -eq 0)
}

# ------------------------------------------------------------------
#  deployment
# ------------------------------------------------------------------
function Ensure-Directory([string]$Path) {
    if ($DryRun) { return }
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Force -Path $Path | Out-Null
    }
}

function Set-ThemeSettings {
    $settings = Join-Path $DestRoot 'settings.json'
    $existed = Test-Path -LiteralPath $settings
    $data = [ordered]@{
        cursor      = (Get-ThemeCursor $script:Theme)
        cursorShape = 'Classic'
        autoCursor  = $true
        theme       = $script:Theme
        autoTheme   = $true
        autoCrosshair = $true
        startAccent = $true
    }
    if ($existed) {
        try {
            $j = Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json
            foreach ($prop in $j.PSObject.Properties) {
                if (-not $data.Contains($prop.Name)) { $data[$prop.Name] = $prop.Value }
            }
            if ($j.cursor) { $data.cursor = [string]$j.cursor }
            if ($j.cursorShape) { $data.cursorShape = [string]$j.cursorShape }
            if ($null -ne $j.autoCursor) { $data.autoCursor = [bool]$j.autoCursor }
            if ($null -ne $j.autoTheme) { $data.autoTheme = [bool]$j.autoTheme }
            if ($null -ne $j.autoCrosshair) { $data.autoCrosshair = [bool]$j.autoCrosshair }
            if ($null -ne $j.startAccent) { $data.startAccent = [bool]$j.startAccent }
        } catch { }
    }
    $data.theme = $script:Theme
    if (-not $existed -or $data.autoCursor) {
        $data.cursor = Get-ThemeCursor $script:Theme
    }
    if (-not $DryRun) {
        Ensure-Directory $DestRoot
        $data | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $settings -Encoding UTF8
    }
}

function Ensure-CrosshairFile {
    $file = Join-Path $DestRoot 'crosshair.json'
    if (Test-Path -LiteralPath $file) { return }
    if ($DryRun) { return }
    $data = [ordered]@{
        style     = 'Cross'
        color     = $ThemeData[$script:Theme].Dot
        size      = 18
        thickness = 2
        gap       = 6
        opacity   = 90
        outline   = $true
        pump      = $true
        pumpScale = 1.34
        drawBrush = 4
        customSize = 120
        drawing   = @()
    }
    $data | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding UTF8
}

function Set-WidgetPalette {
    $data = $ThemeData[$script:Theme]
    $content = @"
; theme=$($script:Theme)
; written by Teshii Setup

[Variables]
PanelBg=$($data.Panel)
PanelLine=$($data.Line)
Red=$($data.Red),255
Gold=$($data.Gold),255
GoldSoft=$($data.Gold),45
Text=247,244,241,246
Dim=238,230,224,155
Muted=238,230,224,110
Track=255,255,255,22
"@
    if (-not $DryRun) {
        Ensure-Directory $RainmeterSkins
        $palette = Join-Path $RainmeterSkins '@Resources\Palette.inc'
        [System.IO.File]::WriteAllText($palette, $content, (New-Object System.Text.UTF8Encoding($false)))
    }
}

function Write-RainmeterLayout {
    if ($DryRun) { return }
    if (Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue) { return }

    Ensure-Directory (Split-Path $RainmeterIni -Parent)
    $skinPath = Join-Path $Docs 'Rainmeter\Skins'
    $sections = [ordered]@{
        'Mavuika\Clock' = @(
            'Active=1',
            'WindowX=48',
            'WindowY=46',
            'ClickThrough=0',
            'Draggable=1',
            'SnapEdges=0',
            'KeepOnScreen=1',
            'AlwaysOnTop=0'
        )
        'Mavuika\System' = @(
            'Active=1',
            'WindowX=(#SCREENAREAWIDTH#-325)',
            'WindowY=53',
            'ClickThrough=0',
            'Draggable=1',
            'SnapEdges=0',
            'KeepOnScreen=1',
            'AlwaysOnTop=0'
        )
        'Mavuika\Player' = @(
            'Active=1',
            'WindowX=45',
            'WindowY=(#SCREENAREAHEIGHT#-143)',
            'ClickThrough=0',
            'Draggable=1',
            'SnapEdges=0',
            'KeepOnScreen=1',
            'AlwaysOnTop=0'
        )
        'Mavuika\Visualizer' = @(
            'Active=1',
            'WindowX=(#SCREENAREAWIDTH#-304)',
            'WindowY=(#SCREENAREAHEIGHT#-154)',
            'ClickThrough=0',
            'Draggable=1',
            'SnapEdges=0',
            'KeepOnScreen=1',
            'AlwaysOnTop=0'
        )
    }

    if (Test-Path -LiteralPath $RainmeterIni) {
        $text = [System.IO.File]::ReadAllText($RainmeterIni)
    } else {
        $text = "[Rainmeter]`r`nSkinPath=$skinPath\`r`nLogging=1`r`nHardwareAcceleration=0`r`n"
    }

    if ($text -match '(?m)^SkinPath=') {
        $text = [regex]::Replace($text, '(?m)^SkinPath=.*$', "SkinPath=$skinPath\")
    } else {
        $text = $text.TrimEnd() + "`r`nSkinPath=$skinPath\`r`n"
    }

    foreach ($section in $sections.Keys) {
        $pattern = '(?m)^\[' + [regex]::Escape($section) + '\]\s*$'
        if ($text -notmatch $pattern) {
            $block = "`r`n[$section]`r`n" + (($sections[$section]) -join "`r`n") + "`r`n"
            $text = $text.TrimEnd() + $block
        }
    }
    [System.IO.File]::WriteAllText($RainmeterIni, $text, (New-Object System.Text.UTF8Encoding($false)))
}

function Install-Core {
    $sourceRoot = $SetupDir
    $dest = $DestRoot
    if ($DryRun) {
        Write-Muted "    $dest"
        return
    }
    Ensure-Directory $dest
    $copied = 0
    if (-not (Test-SamePath $sourceRoot $dest)) {
        $coreFiles = @(
            'Teshii Studio.ps1', 'Teshii.Storage.ps1', 'Crosshair.ps1', 'Build-VideoWallpaper.ps1',
            'Build-Cursors.ps1', 'Build-CustomCursor.ps1', 'Build-CarWallpaper.ps1', 'TeshiiStart.ps1',
            'README.txt', 'setup.bat', 'Setup.ps1',
            'TeshiiSetup.ico', 'TeshiiSetup.png'
        )
        foreach ($name in $coreFiles) {
            $src = Join-Path $sourceRoot $name
            $dst = Join-Path $dest $name
            if ((Test-Path -LiteralPath $src) -and -not (Test-SamePath $src $dst)) {
                Copy-Item -LiteralPath $src -Destination $dst -Force
                $copied++
            }
        }
        $cursorSrc = Join-Path $sourceRoot 'Cursors'
        if (Test-Path -LiteralPath $cursorSrc) {
            $cursorDst = Join-Path $dest 'Cursors'
            Ensure-Directory $cursorDst
            # Drawn is the user's own cursor art; never replace it from the package.
            Get-ChildItem -LiteralPath $cursorSrc -Force | Where-Object { $_.Name -ne 'Drawn' } |
                Copy-Item -Destination $cursorDst -Recurse -Force
            $copied++
        }
        $assetSrc = Join-Path $sourceRoot 'setup-assets'
        if (Test-Path -LiteralPath $assetSrc) {
            $assetDst = Join-Path $dest 'setup-assets'
            Ensure-Directory $assetDst
            Copy-Item -Path (Join-Path $assetSrc '*') -Destination $assetDst -Recurse -Force
            $copied++
        }
    }
    Set-ThemeSettings
    Ensure-CrosshairFile
    Write-Muted "    $dest"
    if ($copied -gt 0) { Write-Muted "    copied $copied item groups" }
}

function Ensure-WidgetOptions {
    if ($DryRun) { return }
    $res = Join-Path $RainmeterSkins '@Resources'
    Ensure-Directory $res
    $notesFile = Join-Path $DestRoot 'notes.txt'
    if (-not (Test-Path -LiteralPath $notesFile)) {
        Ensure-Directory $DestRoot
        $defaultNote = 'Double-click the Notes widget to open notes.txt. Change colors, shape, fonts and every widget from Teshii Studio.'
        [System.IO.File]::WriteAllText($notesFile, $defaultNote, (New-Object System.Text.UTF8Encoding($false)))
    }
    $options = Join-Path $res 'Options.inc'
    $notesUrl = ($notesFile -replace '\\', '/')
    $notesUrlEnc = ($notesUrl -replace ' ', '%20')
    $defaults = [ordered]@{
        Corner = '12'; HideAccent = '0'; HideTags = '0'
        FontUI = 'Segoe UI'; FontUIBold = 'Segoe UI Semibold'
        FontDisplay = 'Bahnschrift'; FontDisplayLight = 'Bahnschrift Light'
        TimeFormat = '%H:%M'; DateLong = '%A %d %B'
        SystemDrive = 'C:'; Drive1 = 'C:'; Drive2 = 'D:'
        NotesPath = $notesUrl; NotesUrl = $notesUrlEnc; NotesText = 'Teshii desktop'
        CountdownTarget = '2027-01-01'; CountdownLabel = 'New Year'
        Launcher1Name = 'Studio'; Launcher1Action = '["powershell.exe"]'
        Launcher2Name = 'Browser'; Launcher2Action = '["https://www.google.com"]'
        Launcher3Name = 'Files'; Launcher3Action = '["explorer.exe"]'
        Launcher4Name = 'Terminal'; Launcher4Action = '["powershell.exe"]'
        Launcher5Name = 'Settings'; Launcher5Action = '["ms-settings:"]'
    }
    if (Test-Path -LiteralPath $options) {
        $existing = [System.IO.File]::ReadAllText($options)
        $missing = @()
        foreach ($k in $defaults.Keys) {
            if ($existing -notmatch ('(?m)^' + [regex]::Escape($k) + '=')) { $missing += "$k=$($defaults[$k])" }
        }
        if ($missing.Count -gt 0) {
            if ($existing -notmatch '(?m)^\[Variables\]') { $existing = $existing.TrimEnd() + "`r`n`r`n[Variables]" }
            $existing = $existing.TrimEnd() + "`r`n" + ($missing -join "`r`n") + "`r`n"
            [System.IO.File]::WriteAllText($options, $existing, (New-Object System.Text.UTF8Encoding($false)))
        }
        return
    }
    $lines = @('; written by Teshii Setup - every widget reads these options', '[Variables]')
    foreach ($k in $defaults.Keys) { $lines += "$k=$($defaults[$k])" }
    $content = ($lines -join "`r`n") + "`r`n"
    [System.IO.File]::WriteAllText($options, $content, (New-Object System.Text.UTF8Encoding($false)))
}

function Install-Skins {
    $source = Join-Path $AssetsDir 'skins\Mavuika'
    if (-not (Test-Path -LiteralPath $source)) { throw $script:T.SourceMissing }
    if ($DryRun) {
        Write-Muted "    $RainmeterSkins"
        return
    }
    Ensure-Directory $RainmeterSkins
    $optionsFile = Join-Path $RainmeterSkins '@Resources\Options.inc'
    $optionsBytes = $null
    if (Test-Path -LiteralPath $optionsFile) {
        try { $optionsBytes = [System.IO.File]::ReadAllBytes($optionsFile) } catch { }
    }
    Copy-Item -Path (Join-Path $source '*') -Destination $RainmeterSkins -Recurse -Force
    if ($optionsBytes) {
        [System.IO.File]::WriteAllBytes($optionsFile, $optionsBytes)
    }
    Ensure-WidgetOptions
    Set-WidgetPalette
    Write-RainmeterLayout
    $exe = Get-RainmeterPath
    if ($exe -and (Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue)) {
        & $exe '!RefreshApp' | Out-Null
    }
    Write-Muted "    $RainmeterSkins"
}

function Start-Widgets {
    if ($DryRun) { return }
    $exe = Get-RainmeterPath
    if (-not $exe) { return }
    if (Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue) {
        & $exe '!RefreshApp' | Out-Null
        Write-Muted "    $($script:T.WidgetsRunning)"
        return
    }
    Try {
        Start-Process -FilePath $exe -WindowStyle Minimized
        Start-Sleep -Seconds 2
        & $exe '!RefreshApp' | Out-Null
        Write-Muted "    $($script:T.WidgetsStarted)"
    } catch {
        Write-Warn $_.Exception.Message
    }
}

function Backup-CursorState([string]$BackupDir) {
    if ($DryRun) { return }
    Ensure-Directory $BackupDir
    $reg = Join-Path $BackupDir 'cursors-backup.reg'
    if (-not (Test-Path -LiteralPath $reg)) {
        $regExe = Join-Path $env:SystemRoot 'System32\reg.exe'
        if (-not (Test-Path -LiteralPath $regExe)) { $regExe = 'reg.exe' }
        try {
            & $regExe export 'HKCU\Control Panel\Cursors' $reg /y | Out-Null
        } catch { }
    }
    if (-not (Test-Path -LiteralPath $reg)) {
        $bundledReg = Join-Path $AssetsDir 'mavuika\backup\cursors\cursors-backup.reg'
        if (Test-Path -LiteralPath $bundledReg) { Copy-Item -LiteralPath $bundledReg -Destination $reg -Force }
    }

    $json = Join-Path $BackupDir 'original-paths.json'
    if (-not (Test-Path -LiteralPath $json)) {
        try {
            $cur = Get-ItemProperty 'HKCU:\Control Panel\Cursors' -ErrorAction Stop
            $roles = @('Arrow', 'Help', 'AppStarting', 'Wait', 'Crosshair', 'IBeam', 'NWPen', 'No', 'SizeNS', 'SizeWE', 'SizeNWSE', 'SizeNESW', 'SizeAll', 'UpArrow', 'Hand')
            $map = [ordered]@{}
            foreach ($role in $roles) { $map[$role] = [string]$cur.$role }
            $map['Scheme'] = [string]$cur.'(default)'
            $map['SchemeSource'] = [int]$cur.'Scheme Source'
            $map | ConvertTo-Json | Set-Content -LiteralPath $json -Encoding UTF8
        } catch { }
    }
}

function Install-Gallery {
    $source = Join-Path $AssetsDir 'mavuika'
    if (-not (Test-Path -LiteralPath $source)) { throw $script:T.SourceMissing }
    if ($DryRun) {
        Write-Muted "    $MavuikaDest"
        return
    }
    Ensure-Directory $MavuikaDest
    Ensure-Directory (Join-Path $MavuikaDest 'Catalog')
    Ensure-Directory (Join-Path $MavuikaDest 'backup\cursors')
    Ensure-Directory (Join-Path $MavuikaDest 'Downloads')
    Backup-CursorState (Join-Path $MavuikaDest 'backup\cursors')

    Copy-Item -LiteralPath (Join-Path $source 'Download-Clip.ps1') -Destination $MavuikaDest -Force
    Copy-Item -LiteralPath (Join-Path $source 'download.cmd') -Destination $MavuikaDest -Force
    Copy-Item -LiteralPath (Join-Path $source 'Catalog\catalog.json') -Destination (Join-Path $MavuikaDest 'Catalog') -Force
    $index = Join-Path $source 'Catalog\index.html'
    if (Test-Path -LiteralPath $index) {
        Copy-Item -LiteralPath $index -Destination (Join-Path $MavuikaDest 'Catalog') -Force
    }

    $oldWallSrc = Join-Path $source 'backup\old-wallpaper.png'
    $oldWallDst = Join-Path $MavuikaDest 'backup\old-wallpaper.png'
    if ((Test-Path -LiteralPath $oldWallSrc) -and -not (Test-Path -LiteralPath $oldWallDst)) {
        Copy-Item -LiteralPath $oldWallSrc -Destination $oldWallDst -Force
    }
    $cursorBakSrc = Join-Path $source 'backup\cursors'
    if (Test-Path -LiteralPath $cursorBakSrc) {
        $cursorBakDst = Join-Path $MavuikaDest 'backup\cursors'
        foreach ($name in @('Arrow.cur', 'Hand.cur', 'cursors-backup.reg', 'original-paths.json')) {
            $srcFile = Join-Path $cursorBakSrc $name
            $dstFile = Join-Path $cursorBakDst $name
            if ((Test-Path -LiteralPath $srcFile) -and -not (Test-Path -LiteralPath $dstFile)) {
                Copy-Item -LiteralPath $srcFile -Destination $dstFile -Force
            }
        }
    }
    Write-Muted "    $MavuikaDest"
}

function New-Shortcut {
    param(
        [string]$Path,
        [string]$Target,
        [string]$Arguments,
        [string]$WorkDir,
        [string]$Icon,
        [string]$Description
    )
    $shell = New-Object -ComObject WScript.Shell
    try {
        $shortcut = $shell.CreateShortcut($Path)
        $shortcut.TargetPath = $Target
        if ($Arguments) { $shortcut.Arguments = $Arguments }
        if ($WorkDir) { $shortcut.WorkingDirectory = $WorkDir }
        if ($Icon) { $shortcut.IconLocation = $Icon }
        if ($Description) { $shortcut.Description = $Description }
        $shortcut.Save()
    } finally {
        if ($shortcut) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shortcut) }
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    }
}

function Install-Shortcuts {
    if ($DryRun) { return }
    if (-not (Test-Path -LiteralPath $StudioScript)) { throw $script:T.SourceMissing }
    $iconLocation = "$env:SystemRoot\System32\shell32.dll,21"
    if (Test-Path -LiteralPath $IconDest) { $iconLocation = "$IconDest,0" }
    elseif (Test-Path -LiteralPath $IconSource) { $iconLocation = "$IconSource,0" }

    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $ps)) { $ps = 'powershell.exe' }
    $arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $StudioScript + '"'

    $programs = [Environment]::GetFolderPath('Programs')
    $desktop = [Environment]::GetFolderPath('Desktop')
    Ensure-Directory $programs
    Ensure-Directory $desktop

    $studioStart = Join-Path $programs 'Teshii Studio.lnk'
    $studioDesktop = Join-Path $desktop 'Teshii Studio.lnk'
    New-Shortcut -Path $studioStart -Target $ps -Arguments $arguments -WorkDir $DestRoot -Icon $iconLocation -Description 'Teshii Studio'
    New-Shortcut -Path $studioDesktop -Target $ps -Arguments $arguments -WorkDir $DestRoot -Icon $iconLocation -Description 'Teshii Studio'

    if (Test-Path -LiteralPath $StartPanelScript) {
        $startArgs = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $StartPanelScript + '" -Show'
        New-Shortcut -Path (Join-Path $programs 'Teshii Start.lnk') -Target $ps -Arguments $startArgs -WorkDir $DestRoot -Icon $iconLocation -Description 'Teshii Start panel'
    }

    $setupBat = Join-Path $DestRoot 'setup.bat'
    if (Test-Path -LiteralPath $setupBat) {
        $setupLnk = Join-Path $DestRoot 'Teshii Setup.lnk'
        New-Shortcut -Path $setupLnk -Target $setupBat -Arguments '' -WorkDir $DestRoot -Icon $iconLocation -Description 'Teshii desktop pack setup'
        New-Shortcut -Path (Join-Path $programs 'Teshii Setup.lnk') -Target $setupBat -Arguments '' -WorkDir $DestRoot -Icon $iconLocation -Description 'Teshii desktop pack setup'
    }
    Write-Muted "    $studioStart"

    try {
        $ie = Join-Path $env:SystemRoot 'System32\ie4uinit.exe'
        if (Test-Path -LiteralPath $ie) { Start-Process -FilePath $ie -ArgumentList '-show' -WindowStyle Hidden | Out-Null }
    } catch { }
}

function ConvertTo-Dword([uint32]$Value) {
    if ($Value -gt [int32]::MaxValue) { return [int32]($Value - [int64]4294967296) }
    return [int32]$Value
}

function Send-ColorBroadcast {
    if (-not ('TeshiiSetup.Broadcast' -as [type])) {
        Add-Type -Namespace TeshiiSetup -Name Broadcast -MemberDefinition @'
[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
    }
    $result = [UIntPtr]::Zero
    [TeshiiSetup.Broadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$result) | Out-Null
}

function Set-StartLook {
    if ($DryRun) { return }
    $rgb = $ThemeData[$script:Theme].Red -split ','
    $r = [int]$rgb[0]; $g = [int]$rgb[1]; $b = [int]$rgb[2]
    $alpha = [uint32]4278190080
    $abgr = [uint32]($alpha -bor ([uint32]$b -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$r)
    $argb = [uint32]($alpha -bor ([uint32]$r -shl 16) -bor ([uint32]$g -shl 8) -bor [uint32]$b)

    $accent = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
    if (-not (Test-Path $accent)) { New-Item -Path $accent -Force | Out-Null }
    Set-ItemProperty $accent -Name AccentColorMenu -Value (ConvertTo-Dword $abgr) -Type DWord
    Set-ItemProperty $accent -Name StartColorMenu -Value (ConvertTo-Dword $abgr) -Type DWord
    Set-ItemProperty $accent -Name AccentColor -Value (ConvertTo-Dword $abgr) -Type DWord

    $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
    if (-not (Test-Path $dwm)) { New-Item -Path $dwm -Force | Out-Null }
    Set-ItemProperty $dwm -Name ColorizationColor -Value (ConvertTo-Dword $argb) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationAfterglow -Value (ConvertTo-Dword $argb) -Type DWord
    Set-ItemProperty $dwm -Name AccentColor -Value (ConvertTo-Dword $abgr) -Type DWord
    Set-ItemProperty $dwm -Name ColorizationOpaqueBlend -Value 0 -Type DWord

    $pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if (-not (Test-Path $pers)) { New-Item -Path $pers -Force | Out-Null }
    Set-ItemProperty $pers -Name ColorPrevalence -Value 1 -Type DWord
    Set-ItemProperty $pers -Name AppsUseLightTheme -Value 0 -Type DWord
    Set-ItemProperty $pers -Name SystemUsesLightTheme -Value 0 -Type DWord
    Set-ItemProperty $pers -Name EnableTransparency -Value 1 -Type DWord

    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    if (-not (Test-Path $cdm)) { New-Item -Path $cdm -Force | Out-Null }
    foreach ($name in @(
        'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled',
        'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled',
        'SubscribedContent-353696Enabled', 'SubscribedContent-353697Enabled',
        'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled',
        'SilentInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'OemPreInstalledAppsEnabled'
    )) {
        Set-ItemProperty $cdm -Name $name -Value 0 -Type DWord -ErrorAction SilentlyContinue
    }

    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    if (-not (Test-Path $adv)) { New-Item -Path $adv -Force | Out-Null }
    Set-ItemProperty $adv -Name Start_TrackProgs -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty $adv -Name Start_TrackDocs -Value 0 -Type DWord -ErrorAction SilentlyContinue

    $start = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start'
    if (Test-Path $start) {
        Set-ItemProperty $start -Name ShowRecentList -Value 0 -Type DWord -ErrorAction SilentlyContinue
        Set-ItemProperty $start -Name ShowFrequentList -Value 0 -Type DWord -ErrorAction SilentlyContinue
    }

    Send-ColorBroadcast
    Write-Muted "    Start accent: $($script:Theme)"
}

# ------------------------------------------------------------------
#  steps
# ------------------------------------------------------------------
function Invoke-Step([string]$Label, [scriptblock]$Action) {
    Write-Host ''
    Write-Host "  [$Label]" -ForegroundColor White
    try {
        $result = & $Action
        if ($result -is [bool] -and -not $result) {
            Write-Host "    $($script:T.StatusFailed)" -ForegroundColor Yellow
            Write-Log "step reported failure [$Label]"
            return $false
        }
        Write-Host "    $($script:T.StatusDone)" -ForegroundColor Green
        return $true
    } catch {
        Write-Host "    $($script:T.StatusFailed): $($_.Exception.Message)" -ForegroundColor Red
        Write-Log "step failed [$Label] :: $($_.Exception.Message)"
        return $false
    }
}

function Show-Complete {
    Clear-Screen
    Write-Banner
    Write-Host ''
    Write-Host "  $($script:T.CompleteTitle)" -ForegroundColor Green
    Write-Host "  $($script:T.CompleteHint)" -ForegroundColor Gray
    if ($DryRun) {
        Write-Host ''
        Write-Warn $script:T.DryRunDone
    }
    if ($script:AppFailures.Count -gt 0) {
        Write-Host ''
        Write-Warn $script:T.SomeAppsFailed
    }
    Write-Host ''
    Write-Muted "$($script:T.LogLabel): $LogFile"

    if (-not $DryRun -and $script:Selection.Studio -and (Test-Path -LiteralPath $StudioScript)) {
        Write-Host ''
        if (Read-Confirm $script:T.LaunchPrompt $true) {
            try {
                if ($script:Selection.Widgets) { Start-Widgets }
                Update-ProcessPath
                $arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $StudioScript + '"'
                Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -WorkingDirectory $DestRoot
                Write-Log 'launched Teshii Studio'
            } catch {
                Write-Warn $_.Exception.Message
            }
        }
    }
    Wait-Enter $script:T.Thanks
}

# ------------------------------------------------------------------
#  main
# ------------------------------------------------------------------
$script:Lang = 'en'
$script:T = Get-TranslationTable 'en'
try {
    Write-Log "==== Teshii Setup $SetupVersion start admin=$($script:IsAdmin) dryRun=$DryRun"

    if ($Language) { $script:Lang = $Language }
    else { $script:Lang = Select-Language }
    Save-Language $script:Lang
    $script:T = Get-TranslationTable $script:Lang

    $script:Theme = Get-SavedTheme
    $script:Selection = [ordered]@{
        Studio  = $false
        Widgets = $false
        Gallery = $false
        Lively  = $false
        Taskbar = $false
        Look    = $false
    }
    $script:Repair = $false

    $confirmed = $false
    while (-not $confirmed) {
        $mode = Show-MainMenu
        if ($mode -eq 'exit') {
            Clear-Screen
            Write-Muted $script:T.SetupCancelled
            Write-Log 'exit from main menu'
            Wait-Enter $script:T.Thanks
            exit 0
        }

        $script:Repair = ($mode -eq 'repair')
        if ($mode -eq 'full') {
            foreach ($key in @('Studio', 'Widgets', 'Gallery', 'Lively', 'Taskbar', 'Look')) {
                $script:Selection[$key] = $true
            }
        } elseif ($mode -eq 'repair') {
            foreach ($key in @('Studio', 'Widgets', 'Gallery', 'Lively', 'Taskbar', 'Look')) {
                $script:Selection[$key] = $false
            }
            foreach ($key in @('Studio', 'Widgets', 'Gallery')) { $script:Selection[$key] = $true }
        } else {
            foreach ($key in @('Studio', 'Widgets', 'Gallery', 'Lively', 'Taskbar', 'Look')) {
                $script:Selection[$key] = $true
            }
            [void](Show-Components)
        }

        $themeRelevant = $script:Selection.Studio -or $script:Selection.Widgets -or $script:Selection.Look
        if (-not $script:Repair -and $themeRelevant) {
            $script:Theme = Show-Theme
        }

        $plan = New-Plan
        if (Show-Summary $plan) {
            $confirmed = $true
        }
    }

    Clear-Screen
    Write-Banner
    Write-Host ''
    Write-Host "  $($script:T.InstallingTitle)" -ForegroundColor Red
    Write-Host ('  ' + ('-' * 58)) -ForegroundColor DarkRed
    Write-Log "plan components=$($plan.Components -join ',') apps=$($plan.Apps -join ',') theme=$($script:Theme)"

    if ($script:Selection.Studio) {
        [void](Invoke-Step $script:T.StepFiles { Install-Core })
    }
    if ($script:Selection.Widgets) {
        [void](Invoke-Step $script:T.StepSkins { Install-Skins })
    }
    if ($script:Selection.Gallery) {
        [void](Invoke-Step $script:T.StepGallery { Install-Gallery })
    }
    if ($plan.Apps.Count -gt 0 -and -not $plan.WingetMissing) {
        [void](Invoke-Step $script:T.StepApps { Install-Apps $plan })
    }
    if ($script:Selection.Widgets) {
        [void](Invoke-Step $script:T.StepWidgets { Start-Widgets })
    }
    if ($script:Selection.Studio) {
        [void](Invoke-Step $script:T.StepShortcuts { Install-Shortcuts })
    }
    if ($script:Selection.Look) {
        [void](Invoke-Step $script:T.StepLook { Set-StartLook })
    }

    Write-Log "==== Teshii Setup finished failures=$($script:AppFailures.Count)"
    Show-Complete
    exit 0
} catch {
    Clear-Screen
    Write-Host ''
    Write-Host "  $($script:T.ErrorTitle)" -ForegroundColor Red
    Write-Host "  $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host ''
    Write-Muted "$($script:T.LogLabel): $LogFile"
    Write-Log "FATAL :: $($_.Exception.Message)"
    Wait-Enter $script:T.Thanks
    exit 1
}
