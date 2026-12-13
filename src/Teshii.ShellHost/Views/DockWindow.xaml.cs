using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Threading;
using Teshii.Infrastructure.StartMenu;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Color = System.Windows.Media.Color;
using Path = System.IO.Path;

namespace Teshii.ShellHost.Views;

public sealed class DockItem
{
    public string Id { get; init; } = "";
    public string Name { get; set; } = "";
    public string Kind { get; set; } = "shortcut";
    public string Target { get; set; } = "";
    public string? IconPath { get; set; }
    public bool IsRunning { get; set; }
    public bool IsActive { get; set; }
    public bool IsSpecial { get; set; }
    public string SpecialCommand { get; set; } = "";
    public List<RunningWindowInfo> Windows { get; } = new();
}

public partial class DockWindow : Window
{
    private readonly AppIconCache _icons = new();
    private readonly DispatcherTimer _refreshTimer;
    private readonly DispatcherTimer _autoHideTimer;
    private readonly DispatcherTimer _clockTimer;
    private readonly List<(DockItem Item, Button Button, Border Tile)> _visuals = new();
    private List<DockPin> _pins = new();
    private IReadOnlyList<DockItem> _items = Array.Empty<DockItem>();
    private IReadOnlyList<Teshii.Core.Models.AppEntry> _catalog = Array.Empty<Teshii.Core.Models.AppEntry>();
    private DockConfig _config = new();
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private string _signature = "";
    private DateTimeOffset _leftAt = DateTimeOffset.MinValue;
    private bool _autoHidden;
    private AppBarReservation? _appBar;

    public DockWindow()
    {
        InitializeComponent();
        _refreshTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1400) };
        _refreshTimer.Tick += (_, _) => RefreshRunning();
        _autoHideTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(140) };
        _autoHideTimer.Tick += (_, _) => AutoHideTick();
        _clockTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _clockTimer.Tick += (_, _) => UpdateClock();
        UpdateClock();
        Loaded += (_, _) =>
        {
            Place();
            RefreshRunning();
            UpdateReservation();
            Place();
            _refreshTimer.Start();
            _autoHideTimer.Start();
            _clockTimer.Start();
        };
        SizeChanged += (_, _) => Place();
        Closed += (_, _) =>
        {
            _refreshTimer.Stop();
            _autoHideTimer.Stop();
            _clockTimer.Stop();
            _appBar?.Dispose();
        };
    }

    public event Action<DockItem>? ItemActivated;
    public event Action<DockItem>? PinRemoved;
    public event Action<string>? CommandRequested;
    public event Action<string>? PositionChanged;

    public void SetCatalog(IReadOnlyList<Teshii.Core.Models.AppEntry> catalog)
    {
        _catalog = catalog;
        RefreshRunning();
    }

    public void SetPins(IReadOnlyList<DockPin> pins)
    {
        _pins = pins.Select(p => new DockPin
        {
            Id = p.Id,
            Name = p.Name,
            Target = p.Target,
            Kind = p.Kind,
            IconPath = p.IconPath
        }).ToList();
        _signature = "";
        RefreshRunning();
    }

    public object Snapshot()
    {
        return new
        {
            layout = _config.Layout,
            position = _config.Position,
            visible = IsVisible,
            itemCount = _items.Count,
            items = _items.Select(i => new
            {
                i.Id,
                i.Name,
                i.Kind,
                i.Target,
                running = i.IsRunning,
                active = i.IsActive,
                windows = i.Windows.Count
            })
        };
    }

    public void ApplyLayout(DockConfig config, ShellPalette palette)
    {
        _config = config;
        _palette = palette;
        Visibility = config.Enabled ? Visibility.Visible : Visibility.Collapsed;
        if (!config.Enabled)
        {
            _appBar?.Release();
            return;
        }
        Show();
        Topmost = true;
        var isTaskbar = config.Layout == "taskbar";
        if (isTaskbar)
        {
            SizeToContent = SizeToContent.Manual;
            Height = TaskbarHeight();
            Width = Math.Max(480, SystemParameters.WorkArea.Width);
            Shell.CornerRadius = new CornerRadius(0);
            Shell.BorderThickness = config.Position == "top"
                ? new Thickness(0, 0, 0, 1)
                : new Thickness(0, 1, 0, 0);
            RightPanel.Visibility = config.ShowClock ? Visibility.Visible : Visibility.Collapsed;
        }
        else
        {
            SizeToContent = SizeToContent.WidthAndHeight;
            Shell.CornerRadius = new CornerRadius(config.Corner);
            Shell.BorderThickness = new Thickness(1);
            RightPanel.Visibility = Visibility.Collapsed;
        }
        Shell.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.Surface.R, palette.Surface.G, palette.Surface.B));
        Shell.BorderBrush = new SolidColorBrush(Color.FromArgb(
            Math.Max((byte)40, palette.Border.A), palette.Border.R, palette.Border.G, palette.Border.B));
        ContentGrid.Margin = new Thickness(config.Padding);
        ContentPanel.Orientation = config.Position is "left" or "right"
            ? Orientation.Vertical
            : Orientation.Horizontal;
        ClockText.Foreground = palette.TextBrush;
        DateText.Foreground = palette.MutedBrush;
        ClockBorder.Background = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.07));
        UpdateClock();
        _signature = "";
        RefreshRunning();
        UpdateReservation();
        Place();
    }

    private bool UpdateReservation()
    {
        if (!_config.Enabled || !IsLoaded || !_config.ReserveSpace || _config.AutoHide)
        {
            if (_appBar?.IsRegistered == true)
            {
                _appBar.Release();
                return true;
            }
            return false;
        }
        _appBar ??= new AppBarReservation(this);
        var edge = _config.Position;
        double thickness;
        if (_config.Layout == "taskbar")
        {
            edge = _config.Position == "top" ? "top" : "bottom";
            thickness = TaskbarHeight();
        }
        else
        {
            thickness = edge is "left" or "right" ? ActualWidth : ActualHeight;
        }
        if (thickness <= 0)
        {
            thickness = 80;
        }
        var before = _appBar.IsRegistered;
        _appBar.Reserve(edge, thickness);
        return _appBar.IsRegistered != before;
    }

    private double TaskbarHeight()
    {
        return Math.Round(_config.Padding * 2 + _config.IconSize + 8);
    }

    private void UpdateClock()
    {
        var now = DateTime.Now;
        ClockText.Text = now.ToString("HH:mm");
        DateText.Text = now.ToString("ddd d MMM");
    }

    private void RefreshRunning()
    {
        if (!_config.Enabled)
        {
            return;
        }
        var running = RunningWindowTracker.Enumerate();
        var groups = running
            .GroupBy(w => string.IsNullOrWhiteSpace(w.ProcessPath) ? w.ProcessName : w.ProcessPath,
                StringComparer.OrdinalIgnoreCase)
            .Where(g => !string.IsNullOrWhiteSpace(g.Key))
            .Select(g => new
            {
                Key = g.Key,
                ProcessName = g.First().ProcessName,
                Path = g.First().ProcessPath,
                Windows = g.OrderByDescending(w => w.IsActive).ThenByDescending(w => w.Handle).ToList()
            })
            .ToList();

        var pinItems = new List<DockItem>();
        var usedGroups = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var pin in _pins)
        {
            if (string.IsNullOrWhiteSpace(pin.Target))
            {
                continue;
            }
            var item = new DockItem
            {
                Id = pin.Id,
                Name = pin.Name,
                Kind = pin.Kind,
                Target = pin.Target,
                IconPath = pin.IconPath
            };
            var match = groups.FirstOrDefault(g =>
                !usedGroups.Contains(g.Key) && PinMatches(pin, g.ProcessName, g.Key));
            if (match is not null)
            {
                usedGroups.Add(match.Key);
                item.IsRunning = true;
                item.Windows.AddRange(match.Windows);
                item.IsActive = match.Windows.Any(w => w.IsActive);
            }
            if (string.IsNullOrWhiteSpace(item.IconPath))
            {
                item.IconPath = TargetIconPath(pin.Target);
            }
            pinItems.Add(item);
        }

        var runItems = groups
            .Where(g => !usedGroups.Contains(g.Key))
            .Select(g => new DockItem
            {
                Id = "run:" + g.Key,
                Name = FriendlyProcessName(g.ProcessName),
                Kind = "running",
                Target = g.Path,
                IconPath = g.Path,
                IsRunning = true,
                IsActive = g.Windows.Any(w => w.IsActive)
            })
            .ToList();
        foreach (var item in runItems)
        {
            var group = groups.First(g => g.Key == item.Target || ("run:" + g.Key) == item.Id);
            item.Windows.AddRange(group.Windows);
            if (string.IsNullOrWhiteSpace(item.IconPath))
            {
                item.IconPath = group.Path;
            }
        }

        var items = new List<DockItem>();
        items.Add(new DockItem
        {
            Id = "special:start",
            Name = "Start",
            Kind = "special",
            IsSpecial = true,
            SpecialCommand = "start"
        });
        items.AddRange(pinItems);
        if (_config.ShowRunning)
        {
            items.AddRange(runItems.OrderByDescending(i => i.IsActive).ThenBy(i => i.Name));
        }
        items.Add(new DockItem
        {
            Id = "special:launchpad",
            Name = "Launchpad",
            Kind = "special",
            IsSpecial = true,
            SpecialCommand = "launchpad"
        });
        items.Add(new DockItem
        {
            Id = "special:studio",
            Name = "Teshii Studio",
            Kind = "special",
            IsSpecial = true,
            SpecialCommand = "studio"
        });

        var signature = string.Join("|", items.Select(i =>
            i.Id + ":" + i.IsActive + ":" + i.IsRunning + ":" + i.Windows.Count)) +
                        "|" + _config.IconSize + "|" + _config.ShowLabels + "|" + _config.Position +
                        "|" + _config.Layout + "|" + _config.ShowClock;
        if (signature == _signature)
        {
            return;
        }
        _signature = signature;
        Build(items);
        Place();
    }

    private void Build(IReadOnlyList<DockItem> items)
    {
        _items = items;
        ContentPanel.Children.Clear();
        _visuals.Clear();
        for (var i = 0; i < items.Count; i++)
        {
            var item = items[i];
            if (i == items.Count - 2)
            {
                var separator = new Border
                {
                    Width = _config.Position is "left" or "right" ? Math.Max(20, _config.IconSize - 10) : 1,
                    Height = _config.Position is "left" or "right" ? 1 : Math.Max(20, _config.IconSize - 10),
                    Background = new SolidColorBrush(ShellPalette.WithAlpha(_palette.Text, 0.18)),
                    Margin = _config.Position is "left" or "right"
                        ? new Thickness(3)
                        : new Thickness(3, 4, 3, 4),
                    VerticalAlignment = VerticalAlignment.Center,
                    HorizontalAlignment = HorizontalAlignment.Center
                };
                ContentPanel.Children.Add(separator);
            }
            var button = BuildButton(item, out var tile);
            ContentPanel.Children.Add(button);
            _visuals.Add((item, button, tile));
        }
    }

    private Button BuildButton(DockItem item, out Border iconTile)
    {
        var size = _config.IconSize;
        var button = new Button
        {
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Margin = new Thickness(_config.Gap / 2, 0, _config.Gap / 2, 0),
            Cursor = Cursors.Hand,
            ToolTip = item.IsRunning
                ? item.Windows.FirstOrDefault()?.Title ?? item.Name
                : item.Name,
            Tag = item,
            Focusable = false,
            RenderTransformOrigin = new Point(0.5, 1)
        };
        button.Template = BuildButtonTemplate();
        var grid = new Grid
        {
            Width = size,
            Height = size + (item.IsRunning ? 6 : 0)
        };
        var tile = new Border
        {
            Width = size,
            Height = size,
            CornerRadius = new CornerRadius(Math.Max(6, size * 0.26)),
            Background = new SolidColorBrush(ShellPalette.WithAlpha(_palette.SurfaceStrong, 0.88)),
            BorderBrush = new SolidColorBrush(ShellPalette.WithAlpha(_palette.Border, 0.55)),
            BorderThickness = new Thickness(1),
            VerticalAlignment = VerticalAlignment.Top,
            RenderTransformOrigin = new Point(0.5, 1)
        };
        var image = _icons.GetIcon(item.IconPath, item.Kind.Equals("packaged", StringComparison.OrdinalIgnoreCase) ? item.Target : null);
        if (item.IsSpecial && item.SpecialCommand == "start")
        {
            tile.Child = BuildStartGlyph(size);
        }
        else if (item.IsSpecial && item.SpecialCommand == "launchpad")
        {
            tile.Child = BuildLaunchpadGlyph(size);
        }
        else if (item.IsSpecial && item.SpecialCommand == "studio")
        {
            tile.Child = BuildStudioGlyph(size);
        }
        else if (image is not null)
        {
            tile.Child = new Image
            {
                Source = image,
                Stretch = Stretch.Uniform,
                Margin = new Thickness(size * 0.13),
                SnapsToDevicePixels = true,
                UseLayoutRounding = true
            };
        }
        else
        {
            tile.Child = new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(item.Name) ? "?" : item.Name[..1].ToUpperInvariant(),
                FontFamily = new FontFamily("Bahnschrift SemiBold"),
                FontSize = Math.Max(12, size * 0.38),
                Foreground = _palette.AccentBrush,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }
        grid.Children.Add(tile);
        if (item.IsRunning)
        {
            var dot = new Ellipse
            {
                Width = 4,
                Height = 4,
                Fill = item.IsActive ? _palette.AccentBrush : new SolidColorBrush(ShellPalette.WithAlpha(_palette.Text, 0.55)),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 0, 0)
            };
            grid.Children.Add(dot);
        }

        var stack = new StackPanel { Width = size };
        stack.Children.Add(grid);
        if (_config.ShowLabels && _config.Layout != "taskbar")
        {
            stack.Children.Add(new TextBlock
            {
                Text = item.Name,
                FontFamily = new FontFamily("Segoe UI"),
                FontSize = Math.Max(7.5, Math.Min(10, size * 0.18)),
                Foreground = item.IsActive ? _palette.TextBrush : _palette.MutedBrush,
                HorizontalAlignment = HorizontalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis,
                MaxWidth = size + 7,
                Margin = new Thickness(0, 2, 0, 0)
            });
        }
        button.Content = stack;
        button.Click += (_, _) => ActivateItem(item);
        button.MouseRightButtonUp += (_, e) =>
        {
            e.Handled = true;
            ShowItemMenu(item, button);
        };
        button.MouseMove += (_, _) => _leftAt = DateTimeOffset.MinValue;
        button.MouseEnter += (_, _) => _leftAt = DateTimeOffset.MinValue;
        iconTile = tile;
        return button;
    }

    private static ControlTemplate BuildButtonTemplate()
    {
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.BackgroundProperty, Brushes.Transparent);
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(8));
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(HorizontalAlignmentProperty, HorizontalAlignment.Center);
        presenter.SetValue(VerticalAlignmentProperty, VerticalAlignment.Bottom);
        border.AppendChild(presenter);
        return new ControlTemplate(typeof(Button)) { VisualTree = border };
    }

    private FrameworkElement BuildStartGlyph(double size)
    {
        var grid = new Grid { Margin = new Thickness(size * 0.23) };
        for (var i = 0; i < 2; i++)
        {
            for (var j = 0; j < 2; j++)
            {
                grid.Children.Add(new Border
                {
                    Width = size * 0.2,
                    Height = size * 0.2,
                    CornerRadius = new CornerRadius(size * 0.045),
                    Background = _palette.AccentBrush,
                    HorizontalAlignment = i == 0 ? HorizontalAlignment.Left : HorizontalAlignment.Right,
                    VerticalAlignment = j == 0 ? VerticalAlignment.Top : VerticalAlignment.Bottom,
                    Opacity = 0.95
                });
            }
        }
        return grid;
    }

    private FrameworkElement BuildLaunchpadGlyph(double size)
    {
        var grid = new Grid { Margin = new Thickness(size * 0.2) };
        for (var i = 0; i < 3; i++)
        {
            for (var j = 0; j < 3; j++)
            {
                var cell = new Border
                {
                    Width = size * 0.14,
                    Height = size * 0.14,
                    CornerRadius = new CornerRadius(size * 0.04),
                    Background = _palette.AccentBrush,
                    HorizontalAlignment = HorizontalAlignment.Left,
                    VerticalAlignment = VerticalAlignment.Top,
                    Margin = new Thickness(i * size * 0.2, j * size * 0.2, 0, 0),
                    Opacity = 0.9
                };
                grid.Children.Add(cell);
            }
        }
        return grid;
    }

    private FrameworkElement BuildStudioGlyph(double size)
    {
        var text = new TextBlock
        {
            Text = "T",
            FontFamily = new FontFamily("Bahnschrift SemiBold"),
            FontSize = size * 0.45,
            Foreground = _palette.AccentBrush,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };
        return text;
    }

    private void ActivateItem(DockItem item)
    {
        if (item.IsSpecial)
        {
            CommandRequested?.Invoke(item.SpecialCommand);
            return;
        }
        if (item.Windows.Count > 0)
        {
            var target = item.Windows.FirstOrDefault(w => w.IsActive) ?? item.Windows[0];
            RunningWindowTracker.ActivateOrMinimize(target);
            _ = Task.Delay(180).ContinueWith(_ => Dispatcher.BeginInvoke(new Action(RefreshRunning)));
            return;
        }
        ItemActivated?.Invoke(item);
    }

    private void ShowItemMenu(DockItem item, Button button)
    {
        var menu = new ContextMenu
        {
            Background = _palette.SurfaceStrongBrush,
            Foreground = _palette.TextBrush,
            BorderBrush = _palette.BorderBrush
        };
        if (item.Windows.Count > 0)
        {
            var active = item.Windows.FirstOrDefault(w => w.IsActive) ?? item.Windows[0];
            var show = new MenuItem { Header = active.IsMinimized ? "Restore window" : active.IsActive ? "Minimize window" : "Switch to window" };
            show.Click += (_, _) =>
            {
                RunningWindowTracker.ActivateOrMinimize(active);
                _ = Task.Delay(180).ContinueWith(_ => Dispatcher.BeginInvoke(new Action(RefreshRunning)));
            };
            menu.Items.Add(show);
            var close = new MenuItem { Header = "Close window…" };
            close.Click += (_, _) =>
            {
                var answer = MessageBox.Show(
                    this,
                    "Close \"" + active.Title + "\"?",
                    "Teshii Dock",
                    MessageBoxButton.YesNo,
                    MessageBoxImage.Question);
                if (answer == MessageBoxResult.Yes)
                {
                    RunningWindowTracker.CloseWindow(active.Handle);
                    _ = Task.Delay(300).ContinueWith(_ => Dispatcher.BeginInvoke(new Action(RefreshRunning)));
                }
            };
            menu.Items.Add(close);
            if (item.Windows.Count > 1)
            {
                menu.Items.Add(new Separator());
                foreach (var window in item.Windows.Take(8))
                {
                    var entry = new MenuItem
                    {
                        Header = (window.IsActive ? "● " : "") + Trim(window.Title, 56)
                    };
                    entry.Click += (_, _) =>
                    {
                        RunningWindowTracker.ActivateOrMinimize(window);
                        _ = Task.Delay(180).ContinueWith(_ => Dispatcher.BeginInvoke(new Action(RefreshRunning)));
                    };
                    menu.Items.Add(entry);
                }
            }
        }
        else if (!item.IsSpecial)
        {
            var launch = new MenuItem { Header = "Launch" };
            launch.Click += (_, _) => ItemActivated?.Invoke(item);
            menu.Items.Add(launch);
        }

        if (!item.IsSpecial && _pins.Any(p => p.Id == item.Id))
        {
            menu.Items.Add(new Separator());
            if (File.Exists(item.Target))
            {
                var locate = new MenuItem { Header = "Open file location" };
                locate.Click += (_, _) => Process.Start(new ProcessStartInfo
                {
                    FileName = "explorer.exe",
                    Arguments = "/select,\"" + item.Target + "\"",
                    UseShellExecute = true
                });
                menu.Items.Add(locate);
            }
            var unpin = new MenuItem { Header = "Unpin from dock" };
            unpin.Click += (_, _) => PinRemoved?.Invoke(item);
            menu.Items.Add(unpin);
        }

        menu.Items.Add(new Separator());
        var launchpad = new MenuItem { Header = "Open Launchpad" };
        launchpad.Click += (_, _) => CommandRequested?.Invoke("launchpad");
        menu.Items.Add(launchpad);
        var studio = new MenuItem { Header = "Open Teshii Studio" };
        studio.Click += (_, _) => CommandRequested?.Invoke("studio");
        menu.Items.Add(studio);
        var quit = new MenuItem { Header = "Quit shell host" };
        quit.Click += (_, _) => CommandRequested?.Invoke("quit");
        menu.Items.Add(quit);
        menu.PlacementTarget = button;
        menu.IsOpen = true;
    }

    private void Place()
    {
        if (!_config.Enabled || !IsLoaded)
        {
            return;
        }
        var work = NativeMethods.GetPrimaryWorkArea();
        if (_appBar?.IsRegistered == true)
        {
            work = NativeMethods.GetScreenBounds(this);
        }
        var scale = NativeMethods.GetDpiScale(this);
        if (scale <= 0)
        {
            scale = 1;
        }
        // GetPrimaryWorkArea reports physical pixels; WPF positions windows in DIPs.
        var workLeft = work.Left / scale;
        var workTop = work.Top / scale;
        var workRight = work.Right / scale;
        var workBottom = work.Bottom / scale;
        var workWidth = work.Width / scale;
        var workHeight = work.Height / scale;

        var width = !double.IsNaN(Width) && Width > 0
            ? Width
            : ActualWidth > 0 ? ActualWidth : DesiredSize.Width;
        var height = !double.IsNaN(Height) && Height > 0
            ? Height
            : ActualHeight > 0 ? ActualHeight : DesiredSize.Height;
        if (width <= 0 || height <= 0)
        {
            return;
        }

        if (_config.Layout == "taskbar")
        {
            Height = TaskbarHeight();
            height = TaskbarHeight();
            if (Math.Abs(Width - workWidth) > 0.5)
            {
                Width = workWidth;
            }
            Left = workLeft;
            Top = _config.Position == "top" ? workTop : workBottom - height;
            return;
        }

        var margin = _config.Margin;
        switch (_config.Position)
        {
            case "top":
                Left = workLeft + (workWidth - width) / 2;
                Top = workTop + margin;
                break;
            case "left":
                Left = workLeft + margin;
                Top = workTop + (workHeight - height) / 2;
                break;
            case "right":
                Left = workRight - width - margin;
                Top = workTop + (workHeight - height) / 2;
                break;
            default:
                Left = workLeft + (workWidth - width) / 2;
                Top = workBottom - height - margin;
                break;
        }
    }

    private void AutoHideTick()
    {
        if (!_config.Enabled)
        {
            return;
        }
        if (!_config.AutoHide)
        {
            if (_autoHidden)
            {
                SetDockVisible(true);
            }
            return;
        }
        NativeMethods.GetCursorPos(out var point);
        var work = _appBar?.IsRegistered == true
            ? NativeMethods.GetScreenBounds(this)
            : NativeMethods.GetPrimaryWorkArea();
        var near = _config.Position switch
        {
            "top" => point.Y <= work.Top + 2,
            "left" => point.X <= work.Left + 2,
            "right" => point.X >= work.Right - 2,
            _ => point.Y >= work.Bottom - 2
        };
        if (near || IsMouseOver)
        {
            _leftAt = DateTimeOffset.MinValue;
            SetDockVisible(true);
        }
        else
        {
            if (_leftAt == DateTimeOffset.MinValue)
            {
                _leftAt = DateTimeOffset.Now;
            }
            if (DateTimeOffset.Now - _leftAt > TimeSpan.FromMilliseconds(700))
            {
                SetDockVisible(false);
            }
        }
    }

    private void SetDockVisible(bool visible)
    {
        if (_autoHidden == !visible)
        {
            return;
        }
        _autoHidden = !visible;
        IsHitTestVisible = visible;
        var animation = new DoubleAnimation
        {
            To = visible ? 1.0 : 0.0,
            Duration = TimeSpan.FromMilliseconds(140),
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
        };
        BeginAnimation(OpacityProperty, animation);
    }

    private void Shell_MouseEnter(object sender, MouseEventArgs e)
    {
        _leftAt = DateTimeOffset.MinValue;
        if (_config.AutoHide)
        {
            SetDockVisible(true);
        }
    }

    private void Shell_MouseLeave(object sender, MouseEventArgs e)
    {
        if (_config.AutoHide)
        {
            _leftAt = DateTimeOffset.Now;
        }
        ResetMagnification();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        if (!_config.Magnify || _visuals.Count == 0)
        {
            return;
        }
        var position = e.GetPosition(ContentPanel);
        var sigma = Math.Max(24, _config.IconSize * 0.9);
        foreach (var (_, button, tile) in _visuals)
        {
            try
            {
                var center = button.TranslatePoint(
                    new Point(button.ActualWidth / 2, button.ActualHeight / 2),
                    ContentPanel);
                var dx = position.X - center.X;
                var dy = position.Y - center.Y;
                var distance = Math.Sqrt(dx * dx + dy * dy);
                var scale = 1.0 + (_config.MaxScale - 1.0) * Math.Exp(-(distance * distance) / (2 * sigma * sigma));
                tile.RenderTransform = new ScaleTransform(scale, scale);
            }
            catch
            {
                // Layout can change while the pointer is moving.
            }
        }
    }

    protected override void OnMouseLeave(MouseEventArgs e)
    {
        base.OnMouseLeave(e);
        ResetMagnification();
    }

    private void ResetMagnification()
    {
        foreach (var (_, _, tile) in _visuals)
        {
            tile.RenderTransform = Transform.Identity;
        }
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeClickThrough(this, false);
    }

    private static bool PinMatches(DockPin pin, string processName, string processPath)
    {
        var processBase = Path.GetFileNameWithoutExtension(processPath);
        var targetBase = Path.GetFileNameWithoutExtension(pin.Target);
        if (!string.IsNullOrWhiteSpace(pin.Target) &&
            !string.IsNullOrWhiteSpace(processPath) &&
            string.Equals(pin.Target, processPath, StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }
        var candidates = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            pin.Name,
            pin.Id,
            targetBase
        };
        var aliases = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase)
        {
            ["Microsoft Edge"] = new[] { "msedge" },
            ["Edge"] = new[] { "msedge" },
            ["File Explorer"] = new[] { "explorer" },
            ["Explorer"] = new[] { "explorer" },
            ["Settings"] = new[] { "SystemSettings" },
            ["Terminal"] = new[] { "WindowsTerminal", "wt" },
            ["Windows Terminal"] = new[] { "WindowsTerminal", "wt" },
            ["Notepad"] = new[] { "notepad" },
            ["Microsoft Store"] = new[] { "WinStore.App", "Store" },
            ["Paint"] = new[] { "mspaint" },
            ["Calculator"] = new[] { "CalculatorApp", "Calculator" },
            ["Photos"] = new[] { "PhotosApp", "Photos" },
            ["Spotify"] = new[] { "Spotify" },
            ["Visual Studio Code"] = new[] { "Code" }
        };
        if (aliases.TryGetValue(pin.Name, out var values))
        {
            candidates.UnionWith(values);
        }
        if (aliases.TryGetValue(targetBase, out var targetAliases))
        {
            candidates.UnionWith(targetAliases);
        }
        foreach (var candidate in candidates)
        {
            if (string.IsNullOrWhiteSpace(candidate))
            {
                continue;
            }
            if (string.Equals(candidate, processName, StringComparison.OrdinalIgnoreCase) ||
                string.Equals(candidate, processBase, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }
        return false;
    }

    private string? TargetIconPath(string target)
    {
        if (string.IsNullOrWhiteSpace(target))
        {
            return null;
        }
        if (File.Exists(target))
        {
            return target;
        }
        var expanded = Environment.ExpandEnvironmentVariables(target);
        if (File.Exists(expanded))
        {
            return expanded;
        }
        if (!Path.IsPathRooted(expanded))
        {
            foreach (var root in new[]
                     {
                         Environment.SystemDirectory,
                         Environment.GetFolderPath(Environment.SpecialFolder.Windows)
                     })
            {
                var candidate = Path.Combine(root, expanded);
                if (File.Exists(candidate))
                {
                    return candidate;
                }
            }
        }
        var app = _catalog.FirstOrDefault(a =>
            string.Equals(a.LaunchTarget, target, StringComparison.OrdinalIgnoreCase) ||
            string.Equals(a.DisplayName, target, StringComparison.OrdinalIgnoreCase));
        if (app?.IconSource is not null)
        {
            return app.IconSource;
        }
        return null;
    }

    private static string FriendlyProcessName(string processName)
    {
        return processName switch
        {
            "msedge" => "Microsoft Edge",
            "chrome" => "Google Chrome",
            "firefox" => "Firefox",
            "explorer" => "File Explorer",
            "Code" => "Visual Studio Code",
            "WindowsTerminal" => "Terminal",
            "SystemSettings" => "Settings",
            "ApplicationFrameHost" => "Windows app",
            _ => processName
        };
    }

    private static string Trim(string value, int max)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return "";
        }
        return value.Length <= max ? value : value[..(max - 1)] + "…";
    }
}
