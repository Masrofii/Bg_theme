using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Color = System.Windows.Media.Color;

namespace Teshii.ShellHost.Views;

public partial class SpectrumWindow : Window
{
    private readonly AudioSpectrumService _spectrum;
    private readonly DispatcherTimer _timer;
    private readonly DispatcherTimer _saveTimer;
    private SpectrumConfig _config = new();
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private Rectangle[] _bars = Array.Empty<Rectangle>();
    private Rectangle[] _peaks = Array.Empty<Rectangle>();
    private LinearGradientBrush _barBrush = new();
    private bool _dragging;

    public SpectrumWindow(AudioSpectrumService spectrum)
    {
        _spectrum = spectrum;
        InitializeComponent();
        _timer = new DispatcherTimer(DispatcherPriority.Render) { Interval = TimeSpan.FromMilliseconds(33) };
        _timer.Tick += (_, _) => RenderFrame();
        _saveTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(450) };
        _saveTimer.Tick += (_, _) =>
        {
            _saveTimer.Stop();
            if (!_dragging)
            {
                Moved?.Invoke(this, new Point(Left, Top));
            }
        };
        LocationChanged += (_, _) =>
        {
            if (!_dragging)
            {
                _saveTimer.Stop();
                _saveTimer.Start();
            }
        };
        IsVisibleChanged += (_, _) =>
        {
            if (IsVisible)
            {
                _timer.Start();
            }
            else
            {
                _timer.Stop();
            }
        };
        Loaded += (_, _) => _timer.Start();
        Closed += (_, _) => _timer.Stop();
    }

    public event EventHandler<Point>? Moved;
    public event Action<string>? CommandRequested;

    public void ApplyLayout(SpectrumConfig config, ShellPalette palette)
    {
        _config = config;
        _palette = palette;
        Width = config.Width;
        Height = config.Height;
        Shell.CornerRadius = new CornerRadius(config.Corner);
        Shell.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.Surface.R, palette.Surface.G, palette.Surface.B));
        Shell.BorderBrush = new SolidColorBrush(Color.FromArgb(
            Math.Max((byte)40, palette.Border.A), palette.Border.R, palette.Border.G, palette.Border.B));
        LabelText.Visibility = config.ShowLabel ? Visibility.Visible : Visibility.Collapsed;
        DeviceText.Visibility = config.ShowLabel ? Visibility.Visible : Visibility.Collapsed;
        LabelText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.66));
        DeviceText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(palette.Text, 0.38));
        LabelText.Text = "AUDIO SPECTRUM";
        var snapshot = _spectrum.Snapshot;
        DeviceText.Text = string.IsNullOrWhiteSpace(snapshot.DeviceName)
            ? ""
            : $"{snapshot.DeviceName} · {snapshot.SampleRate / 1000.0:0.#} kHz";

        _barBrush = new LinearGradientBrush
        {
            StartPoint = new Point(0, 1),
            EndPoint = new Point(0, 0)
        };
        _barBrush.GradientStops.Add(new GradientStop(ShellPalette.WithAlpha(palette.Accent, 0.38), 0));
        _barBrush.GradientStops.Add(new GradientStop(ShellPalette.WithAlpha(palette.Accent, 0.9), 0.55));
        _barBrush.GradientStops.Add(new GradientStop(ShellPalette.WithAlpha(palette.Accent2, 0.98), 1));
        _barBrush.Freeze();

        BuildBars();
        PlaceIfNeeded(config);
        RenderFrame();
    }

    private void BuildBars()
    {
        BarCanvas.Children.Clear();
        var count = Math.Clamp(_config.Bars, 8, 64);
        _bars = new Rectangle[count];
        _peaks = new Rectangle[count];
        for (var i = 0; i < count; i++)
        {
            var peak = new Rectangle
            {
                Fill = new SolidColorBrush(ShellPalette.WithAlpha(_palette.Text, 0.72)),
                RadiusX = 1,
                RadiusY = 1,
                Height = 0,
                Width = 1,
                Opacity = 0.9
            };
            var bar = new Rectangle
            {
                Fill = _barBrush,
                RadiusX = 1.5,
                RadiusY = 1.5,
                Height = 0,
                Width = 1
            };
            _peaks[i] = peak;
            _bars[i] = bar;
            if (_config.ShowPeaks)
            {
                BarCanvas.Children.Add(peak);
            }
            BarCanvas.Children.Add(bar);
        }
    }

    private void RenderFrame()
    {
        if (!IsVisible)
        {
            return;
        }
        var width = BarCanvas.ActualWidth;
        var height = BarCanvas.ActualHeight;
        if (width <= 4 || height <= 4 || _bars.Length == 0)
        {
            return;
        }
        var snapshot = _spectrum.Snapshot;
        var label = string.IsNullOrWhiteSpace(snapshot.DeviceName)
            ? ""
            : $"{snapshot.DeviceName} · {snapshot.SampleRate / 1000.0:0.#} kHz";
        if (DeviceText.Text != label)
        {
            DeviceText.Text = label;
        }
        LabelText.Text = snapshot.Active ? "AUDIO SPECTRUM" : "AUDIO CAPTURE OFFLINE";
        LabelText.Foreground = new SolidColorBrush(ShellPalette.WithAlpha(
            snapshot.Active ? _palette.Text : _palette.Muted, 0.66));

        var count = _bars.Length;
        var gap = Math.Max(1.5, width * 0.0045);
        var barWidth = Math.Max(1.0, (width - gap * (count - 1)) / count);
        var center = height / 2.0;
        var bands = snapshot.Bands;
        var peaks = snapshot.Peaks;
        var mirror = _config.Mirror;
        for (var i = 0; i < count; i++)
        {
            var value = i < bands.Length ? Math.Clamp(bands[i], 0, 1) : 0;
            var peakValue = i < peaks.Length ? Math.Clamp(peaks[i], 0, 1) : 0;
            var barHeight = Math.Max(1.5, value * (height - 3));
            var peakHeight = Math.Max(1.5, peakValue * (height - 3));
            var x = i * (barWidth + gap);

            var bar = _bars[i];
            bar.Width = barWidth;
            bar.Height = mirror ? Math.Max(1.5, barHeight / 2) : barHeight;
            Canvas.SetLeft(bar, x);
            Canvas.SetTop(bar, mirror ? center - bar.Height : height - bar.Height);

            if (_config.ShowPeaks && i < _peaks.Length)
            {
                var cap = _peaks[i];
                cap.Width = barWidth;
                cap.Height = 1.2;
                Canvas.SetLeft(cap, x);
                var capTop = mirror
                    ? center - Math.Max(1.5, peakHeight / 2) - 2
                    : height - peakHeight;
                Canvas.SetTop(cap, Math.Clamp(capTop, 0, height - 1.2));
                cap.Opacity = snapshot.Active ? 0.75 : 0.18;
            }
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
                x = work.Right - Width - 24;
                y = work.Bottom - Height - 20;
            }
            Left = x;
            Top = y;
        }
        else
        {
            Left = work.Right - Width - 24;
            Top = work.Bottom - Height - 20;
        }
    }

    private void Shell_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (_config.ClickThrough || e.ChangedButton != MouseButton.Left)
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
            // Ignore lost capture.
        }
        finally
        {
            _dragging = false;
            Moved?.Invoke(this, new Point(Left, Top));
        }
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeClickThrough(this, _config.ClickThrough);
        try
        {
            var value = 2;
            NativeMethods.DwmSetWindowAttribute(
                new System.Windows.Interop.WindowInteropHelper(this).Handle,
                NativeMethods.DWMWA_WINDOW_CORNER_PREFERENCE,
                ref value,
                sizeof(int));
        }
        catch
        {
            // Border rendering remains correct without DWM rounding.
        }
    }

    protected override void OnContextMenuOpening(ContextMenuEventArgs e)
    {
        base.OnContextMenuOpening(e);
        var menu = new ContextMenu
        {
            Background = _palette.SurfaceStrongBrush,
            Foreground = _palette.TextBrush
        };
        var refresh = new MenuItem { Header = "Reconnect audio capture" };
        refresh.Click += (_, _) =>
        {
            _spectrum.Stop();
            _spectrum.Start();
        };
        menu.Items.Add(refresh);
        var tone = new MenuItem { Header = "Play 4-second test tone" };
        tone.Click += (_, _) => _spectrum.StartTestTone();
        menu.Items.Add(tone);
        menu.Items.Add(new Separator());
        var studio = new MenuItem { Header = "Open Teshii Studio" };
        studio.Click += (_, _) => CommandRequested?.Invoke("studio");
        menu.Items.Add(studio);
        var quit = new MenuItem { Header = "Quit shell host" };
        quit.Click += (_, _) => CommandRequested?.Invoke("quit");
        menu.Items.Add(quit);
        ContextMenu = menu;
    }
}
