using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Shell.StartMenu.Controls;
using Teshii.Shell.StartMenu.Theming;

namespace Teshii.Shell.StartMenu;

public partial class StartMenuWindow : Window
{
    private readonly StartMenuViewModel _viewModel;
    private readonly StartMenuSettings _settings;
    private readonly DispatcherTimer _clockTimer;
    private ThemeDefinition _theme;
    private bool _allowClose;
    private bool _loaded;

    public StartMenuWindow(
        IAppCatalog catalog,
        IAppLauncher launcher,
        ThemeDefinition theme,
        StartMenuSettings settings)
    {
        InitializeComponent();

        _theme = theme;
        _settings = settings;
        _viewModel = new StartMenuViewModel(catalog, launcher)
        {
            ShowIcons = settings.ShowIcons,
            ShowCategories = settings.ShowCategories
        };
        DataContext = _viewModel;

        _viewModel.CloseRequested += (_, _) => Hide();
        _viewModel.PropertyChanged += ViewModel_PropertyChanged;

        WpfThemeResources.Apply(Resources, theme);
        ApplyLayout(settings);

        _clockTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _clockTimer.Tick += (_, _) => UpdateClock();
        UpdateClock();
    }

    public bool ShowCategories => _settings.ShowCategories;

    public void UpdateTheme(ThemeDefinition theme)
    {
        _theme = theme;
        WpfThemeResources.Apply(Resources, theme);
        ApplyUserSettings();
    }

    public async void ShowMenu()
    {
        _viewModel.SearchText = string.Empty;
        ApplyLayout(_settings);
        ApplyUserSettings();

        if (!IsVisible)
        {
            Show();
        }

        Activate();
        Topmost = true;
        if (_settings.SearchOnOpen)
        {
            SearchBox.Focus();
            Keyboard.Focus(SearchBox);
        }
        else
        {
            AppList.Focus();
        }

        if (!_loaded)
        {
            _loaded = true;
            await _viewModel.LoadAsync();
            if (_settings.SearchOnOpen)
            {
                SearchBox.Focus();
                Keyboard.Focus(SearchBox);
            }
            else
            {
                AppList.Focus();
            }
        }
    }

    public void Shutdown()
    {
        _allowClose = true;
        _clockTimer.Stop();
        Close();
    }

    private void ApplyLayout(StartMenuSettings settings)
    {
        var work = SystemParameters.WorkArea;
        Width = Math.Clamp(settings.Width, 420, Math.Max(420, work.Width - 40));
        Height = Math.Clamp(settings.MaxHeight, 360, Math.Max(360, work.Height - 80));

        Left = work.Left + Math.Max(0, (work.Width - Width) / 2);
        Top = work.Top + Math.Max(16, (work.Height - Height) / 3);
        MaxHeight = Math.Max(360, work.Height - 40);
    }

    private void ApplyUserSettings()
    {
        Resources["TeshiiItemHeight"] = _settings.ItemHeight;
        ClockPanel.Visibility = _settings.ShowClock ? Visibility.Visible : Visibility.Collapsed;

        var color = WpfThemeResources.ParseColor(_theme.Surface);
        var alpha = (byte)Math.Clamp(Math.Round(255 * _settings.Opacity), 0, 255);
        var brush = new SolidColorBrush(Color.FromArgb(alpha, color.R, color.G, color.B));
        brush.Freeze();
        Resources["TeshiiMenuSurfaceBrush"] = brush;
    }

    private void ViewModel_PropertyChanged(object? sender, System.ComponentModel.PropertyChangedEventArgs e)
    {
        if (e.PropertyName == nameof(StartMenuViewModel.VisibleApps) ||
            e.PropertyName == nameof(StartMenuViewModel.ResultCount))
        {
            if (_viewModel.SelectedApp is not null)
            {
                AppList.ScrollIntoView(_viewModel.SelectedApp);
            }
        }
    }

    private void Window_SourceInitialized(object? sender, EventArgs e)
    {
        if (_theme.StartMenu.UseAcrylic)
        {
            WindowBackdrop.TryEnableBlur(this);
        }
    }

    private void Window_Closing(object? sender, System.ComponentModel.CancelEventArgs e)
    {
        if (!_allowClose)
        {
            e.Cancel = true;
            Hide();
        }
    }

    private void Window_Deactivated(object? sender, EventArgs e)
    {
        if (!_allowClose)
        {
            Hide();
        }
    }

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            Hide();
            e.Handled = true;
            return;
        }

        if (e.Key == Key.Enter && !ReferenceEquals(Keyboard.FocusedElement, SearchBox))
        {
            _ = _viewModel.LaunchAsync(_viewModel.SelectedApp);
            e.Handled = true;
        }
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        SearchHint.Visibility = string.IsNullOrEmpty(SearchBox.Text)
            ? Visibility.Visible
            : Visibility.Collapsed;
    }

    private void SearchBox_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Down)
        {
            _viewModel.MoveSelection(1);
            AppList.Focus();
            e.Handled = true;
        }
        else if (e.Key == Key.Up)
        {
            _viewModel.MoveSelection(-1);
            AppList.Focus();
            e.Handled = true;
        }
        else if (e.Key == Key.Enter)
        {
            _ = _viewModel.LaunchAsync(_viewModel.SelectedApp);
            e.Handled = true;
        }
    }

    private void AppList_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter)
        {
            _ = _viewModel.LaunchAsync(_viewModel.SelectedApp);
            e.Handled = true;
        }
        else if (e.Key == Key.Escape)
        {
            Hide();
            e.Handled = true;
        }
    }

    private void AppList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (_viewModel.SelectedApp is not null)
        {
            _ = _viewModel.LaunchAsync(_viewModel.SelectedApp);
        }
    }

    private void WindowsStartButton_Click(object sender, RoutedEventArgs e)
    {
        if (WindowsStartFallback.TryOpen(out var error))
        {
            Hide();
            return;
        }

        _viewModel.ReportError("Windows' application list could not be opened: " + error);
    }

    private async void RefreshButton_Click(object sender, RoutedEventArgs e)
    {
        RefreshButton.IsEnabled = false;
        try
        {
            await _viewModel.LoadAsync();
            if (_settings.SearchOnOpen)
            {
                SearchBox.Focus();
                Keyboard.Focus(SearchBox);
            }
        }
        finally
        {
            RefreshButton.IsEnabled = true;
        }
    }

    private void UpdateClock()
    {
        var now = DateTime.Now;
        ClockText.Text = now.ToString("HH:mm");
        DateText.Text = now.ToString("ddd, MMM d");
        if (!_clockTimer.IsEnabled)
        {
            _clockTimer.Start();
        }
    }
}
