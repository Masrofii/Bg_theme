using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Infrastructure.StartMenu;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Color = System.Windows.Media.Color;

namespace Teshii.ShellHost.Views;

public partial class LaunchpadWindow : Window
{
    private readonly IAppCatalog _catalog;
    private readonly IAppLauncher _launcher;
    private readonly AppIconCache _icons = new();
    private readonly DispatcherTimer _searchTimer;
    private IReadOnlyList<LaunchpadApp> _apps = Array.Empty<LaunchpadApp>();
    private IReadOnlyList<LaunchpadApp> _filtered = Array.Empty<LaunchpadApp>();
    private LaunchpadConfig _config = new();
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private bool _loadedCatalog;

    public LaunchpadWindow()
    {
        _catalog = new CachingAppCatalog(new WindowsAppCatalog(), TimeSpan.FromMinutes(10));
        _launcher = new ShellAppLauncher();
        InitializeComponent();
        _searchTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(160) };
        _searchTimer.Tick += (_, _) =>
        {
            _searchTimer.Stop();
            ApplyFilter();
        };
        PreviewKeyDown += OnPreviewKeyDown;
        Deactivated += (_, _) =>
        {
            if (IsVisible)
            {
                Hide();
            }
        };
    }

    public void ApplyLayout(LaunchpadConfig config, ShellPalette palette)
    {
        _config = config;
        _palette = palette;
        Backdrop.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.IsLight ? (byte)18 : (byte)8,
            palette.IsLight ? (byte)22 : (byte)12,
            palette.IsLight ? (byte)26 : (byte)16));
        StatusText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.42));
        SearchBox.CaretBrush = palette.AccentBrush;
        SearchBox.Foreground = palette.TextBrush;
        SearchPlaceholder.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.38));
        SearchBox.Visibility = config.ShowSearch ? Visibility.Visible : Visibility.Collapsed;
        SearchPlaceholder.Visibility = config.ShowSearch ? Visibility.Visible : Visibility.Collapsed;
        AppGrid.ItemTemplate = BuildTemplate();
        AppGrid.Width = Math.Round(8 * (config.TileSize + 32));
        if (_apps.Count > 0)
        {
            ApplyFilter();
        }
    }

    public async Task ShowLaunchpadAsync(bool toggle = true)
    {
        if (toggle && IsVisible)
        {
            Hide();
            return;
        }
        PositionOnScreen();
        SearchBox.Text = "";
        ApplyFilter();
        Show();
        Activate();
        Topmost = true;
        AppScroll.ScrollToTop();
        SearchBox.Focus();
        Keyboard.Focus(SearchBox);
        if (!_loadedCatalog)
        {
            await LoadCatalogAsync();
        }
    }

    public void HideLaunchpad()
    {
        Hide();
    }

    private async Task LoadCatalogAsync()
    {
        StatusText.Text = "INDEXING START MENU…";
        try
        {
            var snapshot = await _catalog.LoadAsync(CancellationToken.None);
            _apps = snapshot.Apps
                .Where(a => !string.IsNullOrWhiteSpace(a.DisplayName))
                .OrderBy(a => a.DisplayName, StringComparer.CurrentCultureIgnoreCase)
                .Select(a => new LaunchpadApp(a))
                .ToList();
            _loadedCatalog = true;
            StatusText.Text = _apps.Count + " APPLICATIONS";
            if (snapshot.Warnings.Count > 0)
            {
                StatusText.ToolTip = string.Join(Environment.NewLine, snapshot.Warnings);
            }
            ApplyFilter();
        }
        catch (Exception ex)
        {
            StatusText.Text = "CATALOG UNAVAILABLE";
            StatusText.ToolTip = ex.Message;
        }
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        SearchPlaceholder.Visibility = string.IsNullOrEmpty(SearchBox.Text) && _config.ShowSearch
            ? Visibility.Visible
            : Visibility.Collapsed;
        _searchTimer.Stop();
        _searchTimer.Start();
    }

    private void ApplyFilter()
    {
        var query = SearchBox.Text.Trim();
        if (string.IsNullOrWhiteSpace(query))
        {
            _filtered = _apps;
        }
        else
        {
            var tokens = query.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            _filtered = _apps
                .Where(app => tokens.All(token =>
                    app.DisplayName.Contains(token, StringComparison.CurrentCultureIgnoreCase) ||
                    (app.Category ?? "").Contains(token, StringComparison.CurrentCultureIgnoreCase)))
                .ToList();
        }
        AppGrid.ItemsSource = null;
        AppGrid.ItemsSource = _filtered;
        if (_apps.Count > 0)
        {
            StatusText.Text = _filtered.Count == _apps.Count
                ? _apps.Count + " APPLICATIONS"
                : _filtered.Count + " OF " + _apps.Count + " MATCH";
        }
    }

    private DataTemplate BuildTemplate()
    {
        var tileSize = _config.TileSize;
        var panel = new FrameworkElementFactory(typeof(StackPanel));
        panel.SetValue(StackPanel.WidthProperty, tileSize + 16);
        panel.SetValue(StackPanel.MarginProperty, new Thickness(4, 4, 4, 12));

        var button = new FrameworkElementFactory(typeof(Button));
        button.SetValue(Button.BackgroundProperty, Brushes.Transparent);
        button.SetValue(Button.BorderThicknessProperty, new Thickness(0));
        button.SetValue(Button.CursorProperty, Cursors.Hand);
        button.SetValue(Button.FocusableProperty, false);
        button.SetValue(Button.TemplateProperty, BuildTileTemplate());
        button.AddHandler(Button.ClickEvent, new RoutedEventHandler(Tile_Click));
        button.SetValue(FrameworkElement.TagProperty, new System.Windows.Data.Binding());

        var tile = new FrameworkElementFactory(typeof(Border));
        tile.SetValue(Border.WidthProperty, tileSize);
        tile.SetValue(Border.HeightProperty, tileSize);
        tile.SetValue(Border.CornerRadiusProperty, new CornerRadius(18));
        tile.SetValue(Border.BackgroundProperty, new SolidColorBrush(ShellPalette.WithAlpha(_palette.SurfaceStrong, 0.85)));
        tile.SetValue(Border.BorderBrushProperty, new SolidColorBrush(ShellPalette.WithAlpha(_palette.Border, 0.45)));
        tile.SetValue(Border.BorderThicknessProperty, new Thickness(1));
        tile.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);

        var grid = new FrameworkElementFactory(typeof(Grid));
        var image = new FrameworkElementFactory(typeof(Image));
        image.SetValue(Image.StretchProperty, Stretch.Uniform);
        image.SetValue(FrameworkElement.MarginProperty, new Thickness(tileSize * 0.16));
        image.SetBinding(Image.SourceProperty, new System.Windows.Data.Binding(".")
        {
            Converter = new IconConverter(_icons)
        });
        var letter = new FrameworkElementFactory(typeof(TextBlock));
        letter.SetBinding(TextBlock.TextProperty, new System.Windows.Data.Binding("Initial"));
        letter.SetValue(TextBlock.FontFamilyProperty, new FontFamily("Bahnschrift SemiBold"));
        letter.SetValue(TextBlock.FontSizeProperty, tileSize * 0.34);
        letter.SetValue(TextBlock.ForegroundProperty, _palette.AccentBrush);
        letter.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        letter.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        grid.AppendChild(image);
        grid.AppendChild(letter);
        tile.AppendChild(grid);
        button.AppendChild(tile);

        var name = new FrameworkElementFactory(typeof(TextBlock));
        name.SetBinding(TextBlock.TextProperty, new System.Windows.Data.Binding("DisplayName"));
        name.SetValue(TextBlock.FontFamilyProperty, new FontFamily("Segoe UI"));
        name.SetValue(TextBlock.FontSizeProperty, 11.5);
        name.SetValue(TextBlock.ForegroundProperty, _palette.TextBrush);
        name.SetValue(TextBlock.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        name.SetValue(TextBlock.TextTrimmingProperty, TextTrimming.CharacterEllipsis);
        name.SetValue(TextBlock.MaxWidthProperty, tileSize + 12);
        name.SetValue(FrameworkElement.MarginProperty, new Thickness(0, 7, 0, 0));

        panel.AppendChild(button);
        panel.AppendChild(name);
        return new DataTemplate { VisualTree = panel };
    }

    private static ControlTemplate BuildTileTemplate()
    {
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(20));
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        presenter.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        border.AppendChild(presenter);
        var template = new ControlTemplate(typeof(Button)) { VisualTree = border };
        var trigger = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
        trigger.Setters.Add(new Setter(Button.BackgroundProperty, new SolidColorBrush(Color.FromArgb(30, 255, 255, 255))));
        template.Triggers.Add(trigger);
        return template;
    }

    private async void Tile_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { DataContext: LaunchpadApp app })
        {
            await LaunchAsync(app.Entry);
        }
    }

    private async Task LaunchAsync(AppEntry entry)
    {
        try
        {
            var outcome = await _launcher.LaunchAsync(entry, CancellationToken.None);
            if (!outcome.Success)
            {
                StatusText.Text = "LAUNCH FAILED";
                StatusText.ToolTip = outcome.Error;
                return;
            }
            Hide();
        }
        catch (Exception ex)
        {
            StatusText.Text = "LAUNCH FAILED";
            StatusText.ToolTip = ex.Message;
        }
    }

    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            Hide();
            e.Handled = true;
            return;
        }
        if (e.Key == Key.Enter && _filtered.Count > 0)
        {
            _ = LaunchAsync(_filtered[0].Entry);
            e.Handled = true;
        }
    }

    private void PositionOnScreen()
    {
        var screen = NativeMethods.GetScreenBounds(this);
        var scale = NativeMethods.GetDpiScale(this);
        if (scale <= 0)
        {
            scale = 1;
        }
        Left = screen.Left / scale;
        Top = screen.Top / scale;
        Width = screen.Width / scale;
        Height = screen.Height / scale;
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeActivatableToolWindow(this);
    }

    private sealed class LaunchpadApp
    {
        public LaunchpadApp(AppEntry entry)
        {
            Entry = entry;
            DisplayName = entry.DisplayName;
            Initial = entry.Initial;
        }

        public AppEntry Entry { get; }
        public string DisplayName { get; }
        public string Initial { get; }
        public string? Category => Entry.Category;
        public string? IconPath => Entry.IconSource;
        public string? Aumid => Entry.LaunchKind == AppLaunchKind.Packaged ? Entry.LaunchTarget : null;
    }

    private sealed class IconConverter : System.Windows.Data.IValueConverter
    {
        private readonly AppIconCache _cache;

        public IconConverter(AppIconCache cache)
        {
            _cache = cache;
        }

        public object? Convert(object value, Type targetType, object parameter, System.Globalization.CultureInfo culture)
        {
            if (value is not LaunchpadApp app)
            {
                return null;
            }
            return _cache.GetIcon(app.IconPath, app.Aumid);
        }

        public object ConvertBack(object value, Type targetType, object parameter, System.Globalization.CultureInfo culture)
        {
            throw new NotSupportedException();
        }
    }
}
