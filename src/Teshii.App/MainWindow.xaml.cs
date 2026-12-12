using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using Teshii.App.Views;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Core.Platform;
using Teshii.Core.Theming;
using Teshii.Infrastructure.Diagnostics;
using Teshii.Infrastructure.Input;
using Teshii.Shell.StartMenu;
using Teshii.Shell.StartMenu.Theming;

namespace Teshii.App;

public partial class MainWindow : Window
{
    private const int HotkeyId = 0x7A11;
    private const int WmHotkey = 0x0312;

    private readonly ISettingsStore _store;
    private readonly CachingCatalogAdapter _catalog;
    private readonly IAppLauncher _launcher;
    private readonly EnvironmentReport _environment;
    private StudioSettings _settings;
    private ThemeDefinition _theme;
    private HwndSource? _hotkeySource;
    private StartMenuWindow? _startMenu;
    private HomePage? _homePage;
    private StartMenuPage? _startMenuPage;
    private AppearancePage? _appearancePage;
    private DiagnosticsPage? _diagnosticsPage;
    private bool _hotkeyRegistered;

    public MainWindow(
        ISettingsStore store,
        StudioSettings settings,
        IAppCatalog catalog,
        IAppLauncher launcher)
    {
        InitializeComponent();

        _store = store;
        _settings = settings;
        _catalog = new CachingCatalogAdapter(catalog);
        _launcher = launcher;
        _environment = WindowsEnvironmentProbe.Collect();

        _theme = ThemeRegistry.Get(_settings.ThemeId);
        WpfThemeResources.Apply(Application.Current.Resources, _theme);
        UpdateThemeLabels();

        SourceInitialized += Window_SourceInitialized;
        Loaded += Window_Loaded;
        Closing += Window_Closing;
    }

    private void Window_Loaded(object sender, RoutedEventArgs e)
    {
        NavHome.IsChecked = true;
        ShowPage("Home");

        if (_store.LastRecoveryWarning is { Length: > 0 } warning)
        {
            GlobalStatus.Text = "Settings recovered";
            ShowGlobalStatus(warning);
        }

        if (!HotkeyParser.TryParse(_settings.StartMenu.Hotkey, out _, out var parseError))
        {
            ShowGlobalStatus("Shortcut invalid: " + parseError);
        }
    }

    private void Window_SourceInitialized(object? sender, EventArgs e)
    {
        var handle = new WindowInteropHelper(this).Handle;
        _hotkeySource = HwndSource.FromHwnd(handle);
        _hotkeySource?.AddHook(HotkeyWndProc);
        WindowChrome.Apply(this, _theme);
        RegisterConfiguredHotkey();
    }

    private IntPtr HotkeyWndProc(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (message == WmHotkey && wParam.ToInt32() == HotkeyId)
        {
            OpenStartMenu();
            handled = true;
        }

        return IntPtr.Zero;
    }

    private void RegisterConfiguredHotkey()
    {
        if (_hotkeySource is null)
        {
            ShowGlobalStatus("Shortcut registration is waiting for the window handle.");
            return;
        }

        if (!HotkeyParser.TryParse(_settings.StartMenu.Hotkey, out var hotkey, out var parseError))
        {
            ShowGlobalStatus("Shortcut unavailable: " + parseError);
            return;
        }

        if (_hotkeyRegistered)
        {
            HotkeyParser.UnregisterHotKey(_hotkeySource.Handle, HotkeyId);
            _hotkeyRegistered = false;
        }

        if (HotkeyParser.TryRegister(_hotkeySource.Handle, HotkeyId, hotkey, out var error))
        {
            _hotkeyRegistered = true;
            GlobalStatus.Text = string.Empty;
        }
        else
        {
            ShowGlobalStatus(error);
        }
    }

    private void Nav_Click(object sender, RoutedEventArgs e)
    {
        if (sender is RadioButton { Tag: string page })
        {
            ShowPage(page);
        }
    }

    private void ShowPage(string page)
    {
        switch (page)
        {
            case "Home":
                _homePage ??= new HomePage(
                    LoadCatalogAsync,
                    RefreshCatalogAsync,
                    OpenStartMenu,
                    ShowPage,
                    LaunchLegacyStudio,
                    OpenFolder,
                    () => _theme,
                    () => _settings.StartMenu.Hotkey);
                PageHost.Content = _homePage;
                PageTitle.Text = "Overview";
                PageSubtitle.Text =
                    "The native TESHIISAN shell, its real services and current system state.";
                break;

            case "StartMenu":
                _startMenuPage ??= new StartMenuPage(
                    _settings.StartMenu,
                    SaveStartMenuAsync,
                    OpenStartMenu,
                    () => _settings.StartMenu.Hotkey);
                PageHost.Content = _startMenuPage;
                PageTitle.Text = "Start Menu";
                PageSubtitle.Text =
                    "A real application launcher. Search, keyboard navigation and launch are wired to Windows.";
                break;

            case "Appearance":
                _appearancePage ??= new AppearancePage(
                    _theme,
                    ApplyThemeAsync,
                    ThemeRegistry.All);
                PageHost.Content = _appearancePage;
                PageTitle.Text = "Appearance";
                PageSubtitle.Text =
                    "Theme tokens drive the Studio and Start menu together. Selection is saved and applied live.";
                break;

            case "Diagnostics":
                _diagnosticsPage ??= new DiagnosticsPage(
                    () => WindowsEnvironmentProbe.Collect(),
                    OpenFolder,
                    () => TeshiiPaths.Logs);
                PageHost.Content = _diagnosticsPage;
                PageTitle.Text = "Diagnostics";
                PageSubtitle.Text =
                    "Read-only environment inventory. 'Not detected' means not found in a standard location.";
                break;
        }
    }

    private async Task<AppCatalogSnapshot> LoadCatalogAsync()
    {
        var snapshot = await _catalog.LoadAsync(CancellationToken.None);
        if (snapshot.Warnings.Count > 0)
        {
            ShowGlobalStatus(snapshot.Warnings[0]);
        }

        return snapshot;
    }

    private async Task<AppCatalogSnapshot> RefreshCatalogAsync()
    {
        _catalog.Invalidate();
        return await LoadCatalogAsync();
    }

    private async Task<(bool Ok, string Message)> SaveStartMenuAsync(StartMenuSettings candidate)
    {
        if (!HotkeyParser.TryParse(candidate.Hotkey, out var newHotkey, out var parseError))
        {
            return (false, parseError);
        }

        var previous = _settings.StartMenu;
        var hotkeyChanged = !string.Equals(
            previous.Hotkey, candidate.Hotkey, StringComparison.OrdinalIgnoreCase);

        if (hotkeyChanged)
        {
            if (_hotkeySource is null)
            {
                return (false, "The studio window is not ready to register a shortcut yet.");
            }

            if (_hotkeyRegistered)
            {
                HotkeyParser.UnregisterHotKey(_hotkeySource.Handle, HotkeyId);
                _hotkeyRegistered = false;
            }

            if (!HotkeyParser.TryRegister(_hotkeySource.Handle, HotkeyId, newHotkey, out var registerError))
            {
                RestoreHotkey(previous.Hotkey);
                return (false, registerError);
            }

            _hotkeyRegistered = true;
        }

        _settings.StartMenu = candidate;
        try
        {
            await _store.SaveAsync(_settings, CancellationToken.None);
        }
        catch (Exception ex)
        {
            _settings.StartMenu = previous;
            if (hotkeyChanged)
            {
                RestoreHotkey(previous.Hotkey);
            }

            return (false, "Settings were not saved: " + ex.Message);
        }

        if (_startMenu is not null)
        {
            _startMenu.Shutdown();
            _startMenu = null;
        }

        UpdateThemeLabels();
        if (!_hotkeyRegistered)
        {
            return (true, "Saved, but the shortcut is not currently registered. " +
                          "Another application may own it; choose a different shortcut.");
        }

        return (true, $"Saved. {candidate.Hotkey} opens the Start menu from the desktop.");
    }

    private void RestoreHotkey(string shortcut)
    {
        if (_hotkeySource is null ||
            !HotkeyParser.TryParse(shortcut, out var previousHotkey, out _))
        {
            return;
        }

        _hotkeyRegistered = HotkeyParser.TryRegister(
            _hotkeySource.Handle, HotkeyId, previousHotkey, out _);
    }

    private async Task<(bool Ok, string Message)> ApplyThemeAsync(ThemeDefinition theme)
    {
        if (string.Equals(theme.Id, _theme.Id, StringComparison.OrdinalIgnoreCase))
        {
            return (true, $"{theme.Name} is already active.");
        }

        var previousId = _settings.ThemeId;
        _settings.ThemeId = theme.Id;
        try
        {
            await _store.SaveAsync(_settings, CancellationToken.None);
        }
        catch (Exception ex)
        {
            _settings.ThemeId = previousId;
            return (false, "The theme was not saved: " + ex.Message);
        }

        _theme = theme;
        WpfThemeResources.Apply(Application.Current.Resources, theme);
        WindowChrome.Apply(this, theme);
        _startMenu?.UpdateTheme(theme);
        _appearancePage?.SetActive(theme.Id);
        UpdateThemeLabels();
        return (true, $"{theme.Name} applied to the Studio and Start menu.");
    }

    private void UpdateThemeLabels()
    {
        SidebarThemeName.Text = _theme.Name;
        SidebarHotkey.Text = $"{_settings.StartMenu.Hotkey} opens Start";
        if (_startMenuPage is not null)
        {
            // The page owns unsaved editor values; its saved-state label refreshes
            // when the user saves.
        }
    }

    private void OpenStartButton_Click(object sender, RoutedEventArgs e) => OpenStartMenu();

    public void ShowStartMenuForDiagnostics() => OpenStartMenu();

    private void OpenStartMenu()
    {
        if (_startMenu is null)
        {
            _startMenu = new StartMenuWindow(_catalog, _launcher, _theme, _settings.StartMenu);
            _startMenu.Closed += (_, _) => _startMenu = null;
        }
        else
        {
            _startMenu.UpdateTheme(_theme);
        }

        _startMenu.ShowMenu();
    }

    private (bool Ok, string Message) LaunchLegacyStudio()
    {
        var script = Path.Combine(TeshiiPaths.LegacyStudioRoot, "Teshii Studio.ps1");
        if (!File.Exists(script))
        {
            return (false, "The legacy PowerShell studio is not installed at " + script);
        }

        try
        {
            var startInfo = new ProcessStartInfo
            {
                FileName = _environment.PowerShellPath,
                WorkingDirectory = TeshiiPaths.LegacyStudioRoot,
                UseShellExecute = true
            };
            startInfo.ArgumentList.Add("-NoProfile");
            startInfo.ArgumentList.Add("-ExecutionPolicy");
            startInfo.ArgumentList.Add("Bypass");
            startInfo.ArgumentList.Add("-File");
            startInfo.ArgumentList.Add(script);
            Process.Start(startInfo);
            ShowGlobalStatus("Legacy PowerShell studio launched.");
            return (true, "Legacy studio launched.");
        }
        catch (Exception ex)
        {
            return (false, "The legacy studio could not start: " + ex.Message);
        }
    }

    private void OpenFolder(string path)
    {
        try
        {
            Directory.CreateDirectory(path);
            Process.Start(new ProcessStartInfo { FileName = path, UseShellExecute = true });
        }
        catch (Exception ex)
        {
            ShowGlobalStatus("Could not open the folder: " + ex.Message);
        }
    }

    private void ShowGlobalStatus(string message)
    {
        GlobalStatus.Text = message;
        GlobalStatus.ToolTip = message;
    }

    private void Window_Closing(object? sender, System.ComponentModel.CancelEventArgs e)
    {
        if (_hotkeySource is not null)
        {
            if (_hotkeyRegistered)
            {
                HotkeyParser.UnregisterHotKey(_hotkeySource.Handle, HotkeyId);
                _hotkeyRegistered = false;
            }

            _hotkeySource.RemoveHook(HotkeyWndProc);
            _hotkeySource = null;
        }

        _startMenu?.Shutdown();
        _startMenu = null;
    }

    private sealed class CachingCatalogAdapter : IAppCatalog
    {
        private readonly Teshii.Infrastructure.StartMenu.CachingAppCatalog _inner;

        public CachingCatalogAdapter(IAppCatalog catalog)
        {
            _inner = new Teshii.Infrastructure.StartMenu.CachingAppCatalog(catalog);
        }

        public Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken) =>
            _inner.LoadAsync(cancellationToken);

        public void Invalidate() => _inner.Invalidate();
    }
}
