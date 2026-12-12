using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Teshii.Core.Models;
using Teshii.Core.Platform;
using Teshii.Infrastructure.Diagnostics;

namespace Teshii.App.Views;

public partial class HomePage : UserControl
{
    private readonly Func<Task<AppCatalogSnapshot>> _loadCatalog;
    private readonly Func<Task<AppCatalogSnapshot>> _refreshCatalog;
    private readonly Action _openStartMenu;
    private readonly Action<string> _navigate;
    private readonly Func<(bool Ok, string Message)> _launchLegacy;
    private readonly Action<string> _openFolder;
    private readonly Func<ThemeDefinition> _getTheme;
    private readonly Func<string> _getHotkey;
    private readonly EnvironmentReport _environment;

    public HomePage(
        Func<Task<AppCatalogSnapshot>> loadCatalog,
        Func<Task<AppCatalogSnapshot>> refreshCatalog,
        Action openStartMenu,
        Action<string> navigate,
        Func<(bool Ok, string Message)> launchLegacy,
        Action<string> openFolder,
        Func<ThemeDefinition> getTheme,
        Func<string> getHotkey)
    {
        InitializeComponent();

        _loadCatalog = loadCatalog;
        _refreshCatalog = refreshCatalog;
        _openStartMenu = openStartMenu;
        _navigate = navigate;
        _launchLegacy = launchLegacy;
        _openFolder = openFolder;
        _getTheme = getTheme;
        _getHotkey = getHotkey;
        _environment = WindowsEnvironmentProbe.Collect();

        Loaded += async (_, _) =>
        {
            UpdateTheme();
            UpdateSystemState();
            await RefreshAsync();
        };
    }

    public void UpdateTheme()
    {
        var theme = _getTheme();
        GreetingText.Text = DateTime.Now.Hour switch
        {
            < 12 => "Good morning",
            < 18 => "Good afternoon",
            _ => "Good evening"
        };
        ThemeNameText.Text = theme.Name;
        ThemeDescriptionText.Text = theme.Description;
        HotkeyText.Text = $"{_getHotkey()} opens the Start menu globally.";
        UpdateSystemState();
    }

    public async Task RefreshAsync(bool force = false)
    {
        AppCountText.Text = "Reading installed applications...";
        AppDetailText.Text = string.Empty;
        try
        {
            var snapshot = await (force ? _refreshCatalog() : _loadCatalog()).ConfigureAwait(true);
            AppCountText.Text = snapshot.Apps.Count == 1
                ? "1 launchable app"
                : $"{snapshot.Apps.Count} launchable apps";
            AppDetailText.Text = snapshot.Warnings.Count > 0
                ? string.Join(" ", snapshot.Warnings)
                : "Discovered from the Windows Start menu and packaged app catalog.";
        }
        catch (Exception ex)
        {
            AppCountText.Text = "Catalog unavailable";
            AppDetailText.Text = ex.Message;
        }

        HotkeyText.Text = $"{_getHotkey()} opens the Start menu globally.";
        UpdateTheme();
    }

    private void UpdateSystemState()
    {
        SetStatus(LivelyDot, LivelyState, _environment.LivelyPath is not null,
            _environment.LivelyPath is not null ? "detected" : "not detected");
        SetStatus(RainmeterDot, RainmeterState, _environment.RainmeterPath is not null,
            _environment.RainmeterPath is not null ? "detected" : "not detected");
        SetStatus(LegacyDot, LegacyState, _environment.LegacyStudioPresent,
            _environment.LegacyStudioPresent ? "installed" : "not found");
        DataPathText.Text = "Data: " + TeshiiPaths.Root;
        LegacyButton.IsEnabled = _environment.LegacyStudioPresent;
        LegacyButton.ToolTip = _environment.LegacyStudioPresent
            ? "Launches the existing PowerShell studio without replacing it."
            : "Not installed at " + _environment.LegacyStudioRoot;
    }

    private static void SetStatus(Border dot, TextBlock label, bool ok, string text)
    {
        label.Text = text;
        dot.Background = (Brush)dot.FindResource(ok ? "TeshiiAccentBrush" : "TeshiiMutedBrush");
    }

    private void OpenStart_Click(object sender, RoutedEventArgs e) => _openStartMenu();

    private void StartSettings_Click(object sender, RoutedEventArgs e) => _navigate("StartMenu");

    private void Appearance_Click(object sender, RoutedEventArgs e) => _navigate("Appearance");

    private void OpenData_Click(object sender, RoutedEventArgs e) => _openFolder(TeshiiPaths.Root);

    private async void Refresh_Click(object sender, RoutedEventArgs e) => await RefreshAsync(force: true);

    private void Legacy_Click(object sender, RoutedEventArgs e)
    {
        var result = _launchLegacy();
        ActionStatusText.Text = result.Message;
    }
}
