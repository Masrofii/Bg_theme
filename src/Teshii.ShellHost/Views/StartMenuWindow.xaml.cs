using System.Diagnostics;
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

namespace Teshii.ShellHost.Views;

/// <summary>
/// The real Teshii Start menu hosted by ShellHost. It renders the installed
/// application catalog, launches through the Windows shell, searches, pins and
/// reorders entries, and persists every change through ShellController.
/// </summary>
public partial class StartMenuWindow : Window
{
    private readonly IAppCatalog _catalog;
    private readonly IAppLauncher _launcher;
    private readonly AppIconCache _icons = new();
    private readonly DispatcherTimer _searchTimer;
    private readonly DispatcherTimer _clockTimer;
    private AppEntry[] _apps = Array.Empty<AppEntry>();
    private List<StartPin> _pins = new();
    private StartConfig _config = new();
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private bool _loadedCatalog;
    private int _openMenus;

    public StartMenuWindow()
    {
        _catalog = new CachingAppCatalog(new WindowsAppCatalog(), TimeSpan.FromMinutes(10));
        _launcher = new ShellAppLauncher();
        InitializeComponent();
        _searchTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(130) };
        _searchTimer.Tick += (_, _) =>
        {
            _searchTimer.Stop();
            BuildApplications();
        };
        _clockTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _clockTimer.Tick += (_, _) => UpdateClock();
        UpdateClock();
    }

    /// <summary>Raised after a pin is added, removed or reordered.</summary>
    public event Action<IReadOnlyList<StartPin>>? PinsChanged;

    public bool IsOpen => IsVisible;

    public void ApplyLayout(StartConfig config, ShellPalette palette)
    {
        _config = config;
        _palette = palette;
        Width = Math.Round(config.Width);
        Height = Math.Round(config.Height);
        Shell.CornerRadius = new CornerRadius(config.Corner);
        Shell.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.Surface.R, palette.Surface.G, palette.Surface.B));
        Shell.BorderBrush = new SolidColorBrush(ShellPalette.WithAlpha(palette.Accent, 0.28));
        Shell.Effect = new System.Windows.Media.Effects.DropShadowEffect
        {
            BlurRadius = 42,
            ShadowDepth = 18,
            Direction = 270,
            Opacity = palette.IsLight ? 0.28 : 0.55,
            Color = palette.Shadow
        };

        Mark.Background = palette.AccentBrush;
        TitleText.Foreground = palette.AccentBrush;
        SubtitleText.Foreground = palette.TextBrush;
        ClockText.Foreground = palette.TextBrush;
        DateText.Foreground = palette.MutedBrush;
        PinnedTitle.Foreground = palette.MutedBrush;
        AppsTitle.Foreground = palette.MutedBrush;
        StatusText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.55));
        EmptyPinsText.Foreground = palette.MutedBrush;
        NoResultsText.Foreground = palette.MutedBrush;

        SearchBorder.Background = new SolidColorBrush(ShellPalette.WithAlpha(palette.SurfaceStrong, 0.55));
        SearchBorder.BorderBrush = new SolidColorBrush(ShellPalette.WithAlpha(palette.Border, 0.65));
        SearchBox.Foreground = palette.TextBrush;
        SearchBox.CaretBrush = palette.AccentBrush;
        SearchBox.SelectionBrush = palette.AccentBrush;
        SearchHint.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.38));

        SearchBorder.Visibility = config.ShowSearch ? Visibility.Visible : Visibility.Collapsed;
        ClockPanel.Visibility = config.ShowClock ? Visibility.Visible : Visibility.Collapsed;
        PinnedTitle.Visibility = config.ShowPins ? Visibility.Visible : Visibility.Collapsed;
        PinnedPanel.Visibility = config.ShowPins ? Visibility.Visible : Visibility.Collapsed;
        AppsTitle.Visibility = config.ShowAllApps ? Visibility.Visible : Visibility.Collapsed;
        AppsPanel.Visibility = config.ShowAllApps ? Visibility.Visible : Visibility.Collapsed;

        _pins = config.Pins
            .Where(p => !string.IsNullOrWhiteSpace(p.Target))
            .Select(p => new StartPin
            {
                Id = p.Id,
                Name = p.Name,
                Target = p.Target,
                Kind = p.Kind,
                IconPath = p.IconPath
            })
            .ToList();

        if (_loadedCatalog)
        {
            BuildPins();
            BuildApplications();
        }
        if (IsVisible)
        {
            PositionOnScreen();
        }
    }

    /// <summary>
    /// Reuses the catalog the host already indexed so the first hotkey press
    /// paints pinned apps and all applications immediately instead of an
    /// empty window while the Start menu indexes on its own.
    /// </summary>
    public void SetCatalog(IEnumerable<AppEntry> apps)
    {
        _apps = apps
            .Where(a => !string.IsNullOrWhiteSpace(a.DisplayName))
            .OrderBy(a => a.DisplayName, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();
        _loadedCatalog = true;
        BuildPins();
        BuildApplications();
    }

    public async Task ShowStartAsync(bool toggle = true)
    {
        if (toggle && IsVisible)
        {
            HideStart();
            return;
        }
        PositionOnScreen();
        SearchBox.Text = "";
        UpdateClock();
        Show();
        Activate();
        Topmost = true;
        SearchBox.Focus();
        Keyboard.Focus(SearchBox);
        _clockTimer.Start();
        if (!_loadedCatalog)
        {
            await LoadCatalogAsync();
        }
    }

    public void HideStart()
    {
        _clockTimer.Stop();
        Hide();
    }

    private async Task LoadCatalogAsync()
    {
        StatusText.Text = "INDEXING INSTALLED APPLICATIONS…";
        try
        {
            var snapshot = await _catalog.LoadAsync(CancellationToken.None);
            _apps = snapshot.Apps
                .Where(a => !string.IsNullOrWhiteSpace(a.DisplayName))
                .OrderBy(a => a.DisplayName, StringComparer.CurrentCultureIgnoreCase)
                .ToArray();
            _loadedCatalog = true;
            StatusText.ToolTip = snapshot.Warnings.Count > 0
                ? string.Join(Environment.NewLine, snapshot.Warnings)
                : null;
            BuildPins();
            BuildApplications();
        }
        catch (Exception ex)
        {
            StatusText.Text = "CATALOG UNAVAILABLE";
            StatusText.ToolTip = ex.Message;
        }
    }

    private void BuildPins()
    {
        PinnedPanel.Children.Clear();
        var pinned = _pins
            .Select(ToEntry)
            .Where(e => e is not null)
            .Select(e => e!)
            .ToArray();
        EmptyPinsText.Visibility = pinned.Length == 0 && _config.ShowPins
            ? Visibility.Visible
            : Visibility.Collapsed;
        foreach (var entry in pinned)
        {
            PinnedPanel.Children.Add(BuildTile(entry, pinned: true));
        }
    }

    private void BuildApplications()
    {
        var query = SearchBox.Text.Trim();
        var apps = Filter(query);
        AppsPanel.Children.Clear();
        AppsTitle.Text = string.IsNullOrWhiteSpace(query) ? "ALL APPLICATIONS" : "SEARCH RESULTS";
        NoResultsText.Visibility = apps.Length == 0 && !string.IsNullOrWhiteSpace(query)
            ? Visibility.Visible
            : Visibility.Collapsed;
        if (!_config.ShowAllApps && string.IsNullOrWhiteSpace(query))
        {
            AppsPanel.Visibility = Visibility.Collapsed;
            AppsTitle.Visibility = Visibility.Collapsed;
        }
        else
        {
            AppsPanel.Visibility = Visibility.Visible;
            AppsTitle.Visibility = Visibility.Visible;
        }
        foreach (var entry in apps)
        {
            AppsPanel.Children.Add(BuildTile(entry, pinned: IsPinned(entry)));
        }
        StatusText.Text = _apps.Length == 0
            ? "No installed applications were discovered."
            : string.IsNullOrWhiteSpace(query)
                ? $"{_apps.Length} applications · {_pins.Count} pinned · Enter opens the first match"
                : $"{apps.Length} of {_apps.Length} applications match";
    }

    private AppEntry[] Filter(string query)
    {
        if (string.IsNullOrWhiteSpace(query))
        {
            return _apps;
        }
        var tokens = query.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return _apps
            .Where(app => tokens.All(token =>
                app.DisplayName.Contains(token, StringComparison.CurrentCultureIgnoreCase) ||
                (app.Category ?? "").Contains(token, StringComparison.CurrentCultureIgnoreCase)))
            .Take(160)
            .ToArray();
    }

    private FrameworkElement BuildTile(AppEntry entry, bool pinned)
    {
        var layout = _config.Layout;
        var iconSize = layout switch
        {
            "compact" => Math.Max(20, _config.IconSize * 0.7),
            "list" => Math.Min(38, _config.IconSize),
            _ => _config.IconSize
        };
        var button = new Button
        {
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Margin = new Thickness(3),
            Cursor = Cursors.Hand,
            Focusable = false,
            Tag = entry,
            ToolTip = entry.Category is { Length: > 0 }
                ? entry.DisplayName + " · " + entry.Category
                : entry.DisplayName
        };
        button.Template = BuildTileTemplate(layout == "list" ? 8 : 12);

        var stack = new StackPanel
        {
            Orientation = layout == "list" ? Orientation.Horizontal : Orientation.Vertical,
            Width = layout == "list" ? Math.Max(240, _config.Width - 72) : layout == "compact" ? 88 : 104
        };
        var icon = new Border
        {
            Width = iconSize,
            Height = iconSize,
            CornerRadius = new CornerRadius(Math.Max(6, iconSize * 0.24)),
            Background = new SolidColorBrush(ShellPalette.WithAlpha(_palette.SurfaceStrong, 0.9)),
            BorderBrush = new SolidColorBrush(ShellPalette.WithAlpha(_palette.Border, 0.5)),
            BorderThickness = new Thickness(1),
            HorizontalAlignment = layout == "list" ? HorizontalAlignment.Left : HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };
        var image = _icons.GetIcon(entry.IconSource, entry.LaunchKind == AppLaunchKind.Packaged ? entry.LaunchTarget : null);
        if (image is not null)
        {
            icon.Child = new Image
            {
                Source = image,
                Stretch = Stretch.Uniform,
                Margin = new Thickness(iconSize * 0.14),
                SnapsToDevicePixels = true
            };
        }
        else
        {
            icon.Child = new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(entry.DisplayName) ? "?" : entry.DisplayName[..1].ToUpperInvariant(),
                FontFamily = new FontFamily("Bahnschrift SemiBold"),
                FontSize = Math.Max(11, iconSize * 0.4),
                Foreground = _palette.AccentBrush,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }
        stack.Children.Add(icon);

        if (_config.ShowLabels)
        {
            var name = new TextBlock
            {
                Text = entry.DisplayName,
                FontFamily = new FontFamily("Segoe UI"),
                FontSize = layout == "list" ? 12.5 : layout == "compact" ? 9.5 : 10.5,
                Foreground = _palette.TextBrush,
                TextTrimming = TextTrimming.CharacterEllipsis,
                TextWrapping = TextWrapping.NoWrap,
                Margin = layout == "list"
                    ? new Thickness(10, 0, 0, 0)
                    : new Thickness(0, 5, 0, 0),
                HorizontalAlignment = layout == "list" ? HorizontalAlignment.Left : HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                MaxWidth = layout == "list" ? 360 : 100
            };
            stack.Children.Add(name);
        }
        if (layout == "list")
        {
            stack.HorizontalAlignment = HorizontalAlignment.Stretch;
        }
        button.Content = stack;
        button.Click += (_, _) => _ = LaunchAsync(entry);
        button.ContextMenu = BuildItemMenu(entry, pinned);
        button.ContextMenu.Opened += (_, _) => _openMenus++;
        button.ContextMenu.Closed += (_, _) => _openMenus = Math.Max(0, _openMenus - 1);
        return button;
    }

    private ContextMenu BuildItemMenu(AppEntry entry, bool pinned)
    {
        var menu = new ContextMenu
        {
            Background = _palette.SurfaceStrongBrush,
            Foreground = _palette.TextBrush,
            BorderBrush = _palette.BorderBrush
        };
        var launch = new MenuItem { Header = "Open" };
        launch.Click += (_, _) => _ = LaunchAsync(entry);
        menu.Items.Add(launch);
        menu.Items.Add(new Separator());

        var pin = new MenuItem { Header = pinned ? "Unpin from Start" : "Pin to Start" };
        pin.Click += (_, _) =>
        {
            if (pinned)
            {
                RemovePin(entry);
            }
            else
            {
                AddPin(entry);
            }
        };
        menu.Items.Add(pin);

        if (pinned)
        {
            var earlier = new MenuItem { Header = "Move earlier" };
            earlier.Click += (_, _) => MovePin(entry, -1);
            menu.Items.Add(earlier);
            var later = new MenuItem { Header = "Move later" };
            later.Click += (_, _) => MovePin(entry, 1);
            menu.Items.Add(later);
        }

        if (File.Exists(entry.LaunchTarget))
        {
            menu.Items.Add(new Separator());
            var locate = new MenuItem { Header = "Open file location" };
            locate.Click += (_, _) => Process.Start(new ProcessStartInfo
            {
                FileName = "explorer.exe",
                Arguments = "/select,\"" + entry.LaunchTarget + "\"",
                UseShellExecute = true
            });
            menu.Items.Add(locate);
        }
        return menu;
    }

    private static ControlTemplate BuildTileTemplate(double corner)
    {
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(corner));
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(HorizontalAlignmentProperty, HorizontalAlignment.Stretch);
        presenter.SetValue(VerticalAlignmentProperty, VerticalAlignment.Center);
        border.AppendChild(presenter);
        var template = new ControlTemplate(typeof(Button)) { VisualTree = border };
        var hover = new Trigger { Property = IsMouseOverProperty, Value = true };
        hover.Setters.Add(new Setter(Button.BackgroundProperty,
            new SolidColorBrush(Color.FromArgb(26, 255, 255, 255))));
        template.Triggers.Add(hover);
        return template;
    }

    private void AddPin(AppEntry entry)
    {
        if (IsPinned(entry))
        {
            return;
        }
        var pin = new StartPin
        {
            Id = string.IsNullOrWhiteSpace(entry.Id) ? entry.LaunchTarget : entry.Id,
            Name = entry.DisplayName,
            Target = entry.LaunchTarget,
            Kind = KindName(entry.LaunchKind),
            IconPath = entry.IconSource
        };
        _pins.Add(pin);
        RaisePinsChanged();
        BuildPins();
        BuildApplications();
    }

    private void RemovePin(AppEntry entry)
    {
        var removed = _pins.RemoveAll(p =>
            string.Equals(p.Target, entry.LaunchTarget, StringComparison.OrdinalIgnoreCase) ||
            (!string.IsNullOrWhiteSpace(entry.Id) &&
             string.Equals(p.Id, entry.Id, StringComparison.OrdinalIgnoreCase)));
        if (removed > 0)
        {
            RaisePinsChanged();
            BuildPins();
            BuildApplications();
        }
    }

    private void MovePin(AppEntry entry, int delta)
    {
        var index = _pins.FindIndex(p =>
            string.Equals(p.Target, entry.LaunchTarget, StringComparison.OrdinalIgnoreCase));
        if (index < 0)
        {
            return;
        }
        var target = Math.Clamp(index + delta, 0, _pins.Count - 1);
        if (target == index)
        {
            return;
        }
        var pin = _pins[index];
        _pins.RemoveAt(index);
        _pins.Insert(target, pin);
        RaisePinsChanged();
        BuildPins();
    }

    private void RaisePinsChanged()
    {
        PinsChanged?.Invoke(_pins.Select(p => new StartPin
        {
            Id = p.Id,
            Name = p.Name,
            Target = p.Target,
            Kind = p.Kind,
            IconPath = p.IconPath
        }).ToList());
    }

    private bool IsPinned(AppEntry entry)
    {
        return _pins.Any(p =>
            string.Equals(p.Target, entry.LaunchTarget, StringComparison.OrdinalIgnoreCase) ||
            (!string.IsNullOrWhiteSpace(entry.Id) &&
             string.Equals(p.Id, entry.Id, StringComparison.OrdinalIgnoreCase)));
    }

    private AppEntry? ToEntry(StartPin pin)
    {
        if (string.IsNullOrWhiteSpace(pin.Target))
        {
            return null;
        }
        var known = _apps.FirstOrDefault(a =>
            string.Equals(a.LaunchTarget, pin.Target, StringComparison.OrdinalIgnoreCase));
        return known ?? new AppEntry
        {
            Id = string.IsNullOrWhiteSpace(pin.Id) ? pin.Target : pin.Id,
            DisplayName = string.IsNullOrWhiteSpace(pin.Name) ? "Application" : pin.Name,
            LaunchKind = pin.Kind.ToLowerInvariant() switch
            {
                "packaged" => AppLaunchKind.Packaged,
                "url" => AppLaunchKind.Url,
                "applicationreference" or "appref" => AppLaunchKind.ApplicationReference,
                _ => AppLaunchKind.Shortcut
            },
            LaunchTarget = pin.Target,
            IconSource = pin.IconPath,
            Category = "Pinned"
        };
    }

    private static string KindName(AppLaunchKind kind)
    {
        return kind switch
        {
            AppLaunchKind.Packaged => "packaged",
            AppLaunchKind.Url => "url",
            AppLaunchKind.ApplicationReference => "applicationreference",
            _ => "shortcut"
        };
    }

    private async Task LaunchAsync(AppEntry entry)
    {
        try
        {
            var outcome = await _launcher.LaunchAsync(entry, CancellationToken.None);
            if (!outcome.Success)
            {
                StatusText.Text = "LAUNCH FAILED · " + (outcome.Error ?? "unknown error");
                StatusText.ToolTip = outcome.Error;
                return;
            }
            HideStart();
        }
        catch (Exception ex)
        {
            StatusText.Text = "LAUNCH FAILED · " + ex.Message;
            StatusText.ToolTip = ex.ToString();
        }
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        SearchHint.Visibility = string.IsNullOrEmpty(SearchBox.Text)
            ? Visibility.Visible
            : Visibility.Collapsed;
        _searchTimer.Stop();
        _searchTimer.Start();
    }

    private async void NativeStartButton_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = "explorer.exe",
                Arguments = "shell:AppsFolder",
                UseShellExecute = true
            });
            HideStart();
        }
        catch (Exception ex)
        {
            StatusText.Text = "WINDOWS APPS UNAVAILABLE · " + ex.Message;
        }
        await Task.CompletedTask;
    }

    private async void RefreshButton_Click(object sender, RoutedEventArgs e)
    {
        _loadedCatalog = false;
        await LoadCatalogAsync();
    }

    private void Window_Deactivated(object sender, EventArgs e)
    {
        // Context menus deactivate the window; only close once no menu is open.
        Dispatcher.BeginInvoke(DispatcherPriority.Background, new Action(() =>
        {
            if (_openMenus == 0 && IsVisible)
            {
                HideStart();
            }
        }));
    }

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            HideStart();
            e.Handled = true;
            return;
        }
        if (e.Key == Key.Enter && !string.IsNullOrWhiteSpace(SearchBox.Text))
        {
            var first = Filter(SearchBox.Text.Trim()).FirstOrDefault();
            if (first is not null)
            {
                _ = LaunchAsync(first);
                e.Handled = true;
            }
        }
    }

    private void UpdateClock()
    {
        var now = DateTime.Now;
        ClockText.Text = now.ToString("HH:mm");
        DateText.Text = now.ToString("ddd, d MMM");
    }

    private void PositionOnScreen()
    {
        var work = SystemParameters.WorkArea;
        var width = !double.IsNaN(Width) && Width > 0
            ? Width
            : ActualWidth > 0 ? ActualWidth : _config.Width;
        var height = !double.IsNaN(Height) && Height > 0
            ? Height
            : ActualHeight > 0 ? ActualHeight : _config.Height;
        Left = work.Left + Math.Max(12, (work.Width - width) / 2);
        Top = Math.Max(work.Top + 12, work.Bottom - height - 96);
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeActivatableToolWindow(this);
    }
}
