using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Color = System.Windows.Media.Color;

namespace Teshii.ShellHost.Views;

public partial class NowPlayingWindow : Window
{
    private readonly MediaSessionService _media;
    private readonly DispatcherTimer _saveTimer;
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private MediaSnapshot _snapshot = new();
    private bool _dragging;
    private Window? _ownerForPlacement;

    public NowPlayingWindow(MediaSessionService media)
    {
        _media = media;
        InitializeComponent();
        _saveTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(450) };
        _saveTimer.Tick += (_, _) =>
        {
            _saveTimer.Stop();
            if (!_dragging && IsVisible)
            {
                Moved?.Invoke(this, new Point(Left, Top));
            }
        };
        _media.Updated += Media_Updated;
        LocationChanged += (_, _) =>
        {
            if (!_dragging)
            {
                _saveTimer.Stop();
                _saveTimer.Start();
            }
        };
        Loaded += (_, _) => UpdateContent();
        Closed += (_, _) => _media.Updated -= Media_Updated;
    }

    public event EventHandler<Point>? Moved;
    public event Action<string>? CommandRequested;

    public void ApplyLayout(WidgetConfig config, ShellPalette palette)
    {
        _palette = palette;
        Width = config.Width;
        Height = config.Height;
        Shell.CornerRadius = new CornerRadius(config.Corner);
        Shell.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.Surface.R, palette.Surface.G, palette.Surface.B));
        Shell.BorderBrush = new SolidColorBrush(Color.FromArgb(
            Math.Max((byte)40, palette.Border.A), palette.Border.R, palette.Border.G, palette.Border.B));
        TitleText.Foreground = palette.TextBrush;
        ArtistText.Foreground = palette.MutedBrush;
        AppText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Accent, 0.9));
        TimeText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.55));
        ProgressFill.Background = palette.AccentBrush;
        ProgressTrack.Background = new SolidColorBrush(Color.FromArgb(38, palette.Text.R, palette.Text.G, palette.Text.B));
        ArtFrame.BorderBrush = new SolidColorBrush(Color.FromArgb(36, palette.Text.R, palette.Text.G, palette.Text.B));
        ArtFrame.Background = palette.SurfaceStrongBrush;
        ArtFallback.Background = palette.SurfaceStrongBrush;
        ArtLetter.Foreground = palette.AccentBrush;
        foreach (var button in new[] { PreviousButton, PlayPauseButton, NextButton })
        {
            button.Foreground = palette.TextBrush;
        }
        Topmost = true;
        PlaceIfNeeded(config);
    }

    public void UpdateContent()
    {
        var snapshot = _media.Snapshot;
        _snapshot = snapshot;
        var none = string.IsNullOrWhiteSpace(snapshot.AppId) || snapshot.Status == "none";
        var unavailable = !snapshot.ProviderAvailable;

        AppText.Text = unavailable
            ? "MEDIA PROVIDER UNAVAILABLE"
            : none
                ? "NOW PLAYING"
                : snapshot.AppName.ToUpperInvariant();
        TitleText.Text = unavailable
            ? "Media session service unavailable"
            : none
                ? "Nothing playing"
                : string.IsNullOrWhiteSpace(snapshot.Title) ? "(Untitled)" : snapshot.Title;
        ArtistText.Text = unavailable
            ? snapshot.ProviderError ?? "Windows did not expose a session."
            : none
                ? "Play media in any app"
                : string.IsNullOrWhiteSpace(snapshot.Artist) ? "Unknown artist" : snapshot.Artist;

        StatusText.Text = snapshot.Status switch
        {
            "playing" => "PLAYING",
            "paused" => "PAUSED",
            "stopped" => "STOPPED",
            "none" => "IDLE",
            _ => "OFFLINE"
        };
        PlayPauseButton.Content = snapshot.Status == "playing" ? "\uE769" : "\uE768";
        PreviousButton.IsEnabled = snapshot.CanPrevious;
        NextButton.IsEnabled = snapshot.CanNext;
        PlayPauseButton.IsEnabled = snapshot.CanPlayPause || snapshot.CanPlay || snapshot.CanPause;
        TitleText.Opacity = none ? 0.72 : 1.0;
        ArtistText.Opacity = none ? 0.58 : 1.0;

        var art = LoadArtwork(snapshot.ArtworkPath);
        if (art is not null)
        {
            ArtImage.Source = art;
            ArtImage.Visibility = Visibility.Visible;
            ArtFallback.Visibility = Visibility.Collapsed;
        }
        else
        {
            ArtImage.Source = null;
            ArtImage.Visibility = Visibility.Collapsed;
            ArtFallback.Visibility = Visibility.Visible;
            var letter = string.IsNullOrWhiteSpace(snapshot.AppName) ? "◆" : snapshot.AppName[..1].ToUpperInvariant();
            ArtLetter.Text = letter;
        }

        var ratio = snapshot.DurationSeconds > 0
            ? Math.Clamp(snapshot.PositionSeconds / snapshot.DurationSeconds, 0, 1)
            : 0;
        ProgressFill.Width = Math.Max(0, ProgressTrack.ActualWidth * ratio);
        TimeText.Text = snapshot.DurationSeconds > 0
            ? Format(snapshot.PositionSeconds) + " / " + Format(snapshot.DurationSeconds)
            : "--:--";
    }

    private static string Format(double seconds)
    {
        if (double.IsNaN(seconds) || double.IsInfinity(seconds) || seconds < 0)
        {
            return "--:--";
        }
        var span = TimeSpan.FromSeconds(seconds);
        return span.TotalHours >= 1
            ? $"{(int)span.TotalHours}:{span.Minutes:00}:{span.Seconds:00}"
            : $"{span.Minutes}:{span.Seconds:00}";
    }

    private static BitmapImage? LoadArtwork(string? path)
    {
        if (string.IsNullOrWhiteSpace(path) || !File.Exists(path))
        {
            return null;
        }
        try
        {
            var image = new BitmapImage();
            image.BeginInit();
            image.CacheOption = BitmapCacheOption.OnLoad;
            image.UriSource = new Uri(path, UriKind.Absolute);
            image.EndInit();
            image.Freeze();
            return image;
        }
        catch
        {
            return null;
        }
    }

    private void PlaceIfNeeded(WidgetConfig config)
    {
        var work = NativeMethods.GetPrimaryWorkArea();
        if (config.X.HasValue && config.Y.HasValue)
        {
            var x = config.X.Value;
            var y = config.Y.Value;
            if (x < work.Left - Width / 2 || x > work.Right - 20 || y < work.Top - Height / 2 || y > work.Bottom - 20)
            {
                x = work.Left + 24;
                y = work.Bottom - Height - 20;
            }
            Left = x;
            Top = y;
        }
        else
        {
            Left = work.Left + 24;
            Top = work.Bottom - Height - 20;
        }
    }

    private void Media_Updated(object? sender, MediaSnapshot snapshot)
    {
        Dispatcher.BeginInvoke(new Action(UpdateContent), DispatcherPriority.Background);
    }

    private void Shell_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton != MouseButton.Left)
        {
            return;
        }
        _dragging = true;
        try
        {
            DragMove();
        }
        catch
        {
            // DragMove can throw if the window loses capture.
        }
        finally
        {
            _dragging = false;
            Moved?.Invoke(this, new Point(Left, Top));
        }
    }

    private async void Previous_Click(object sender, RoutedEventArgs e)
    {
        await _media.ExecuteAsync("previous");
        UpdateContent();
    }

    private async void PlayPause_Click(object sender, RoutedEventArgs e)
    {
        await _media.ExecuteAsync("playpause");
        UpdateContent();
    }

    private async void Next_Click(object sender, RoutedEventArgs e)
    {
        await _media.ExecuteAsync("next");
        UpdateContent();
    }

    protected override void OnContextMenuOpening(ContextMenuEventArgs e)
    {
        base.OnContextMenuOpening(e);
        var menu = new ContextMenu
        {
            Background = _palette.SurfaceStrongBrush,
            Foreground = _palette.TextBrush,
            BorderBrush = _palette.BorderBrush
        };
        var sessions = _media.Sessions;
        if (sessions.Count > 0)
        {
            var header = new MenuItem { Header = "Media sessions", IsEnabled = false };
            menu.Items.Add(header);
            foreach (var session in sessions)
            {
                var item = new MenuItem
                {
                    Header = (session.IsSelected ? "● " : "○ ") + session.AppName,
                    ToolTip = session.AppId,
                    IsCheckable = true,
                    IsChecked = session.IsSelected
                };
                item.Click += (_, _) => _media.Pin(session.AppId);
                menu.Items.Add(item);
            }
            menu.Items.Add(new Separator());
        }
        var launchpad = new MenuItem { Header = "Open Launchpad" };
        launchpad.Click += (_, _) => CommandRequested?.Invoke("launchpad");
        menu.Items.Add(launchpad);
        var studio = new MenuItem { Header = "Open Teshii Studio" };
        studio.Click += (_, _) => CommandRequested?.Invoke("studio");
        menu.Items.Add(studio);
        menu.Items.Add(new Separator());
        var quit = new MenuItem { Header = "Quit shell host" };
        quit.Click += (_, _) => CommandRequested?.Invoke("quit");
        menu.Items.Add(quit);
        ContextMenu = menu;
    }

    protected override void OnRenderSizeChanged(SizeChangedInfo sizeInfo)
    {
        base.OnRenderSizeChanged(sizeInfo);
        UpdateContent();
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeClickThrough(this, false);
        try
        {
            var value = 2; // DWMWCP_ROUND
            NativeMethods.DwmSetWindowAttribute(
                new System.Windows.Interop.WindowInteropHelper(this).Handle,
                NativeMethods.DWMWA_WINDOW_CORNER_PREFERENCE,
                ref value,
                sizeof(int));
        }
        catch
        {
            // The WPF border already paints a rounded surface.
        }
    }
}
