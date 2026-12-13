using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Color = System.Windows.Media.Color;
using Point = System.Windows.Point;

namespace Teshii.ShellHost.Views;

public partial class TopBarWindow : Window
{
    private readonly MediaSessionService _media;
    private readonly DispatcherTimer _clockTimer;
    private readonly DispatcherTimer _statusTimer;
    private TopBarConfig _config = new();
    private ShellPalette _palette = ShellPalette.For("Obsidian");
    private Popup? _calendarPopup;
    private bool _muted;
    private double _volume = -1;
    private AppBarReservation? _appBar;

    public TopBarWindow(MediaSessionService media)
    {
        _media = media;
        InitializeComponent();
        _clockTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _clockTimer.Tick += (_, _) => UpdateClock();
        _statusTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2.4) };
        _statusTimer.Tick += (_, _) => UpdateStatus();
        Loaded += (_, _) =>
        {
            Place();
            UpdateClock();
            UpdateStatus();
            _clockTimer.Start();
            _statusTimer.Start();
        };
        Closed += (_, _) =>
        {
            _clockTimer.Stop();
            _statusTimer.Stop();
            _calendarPopup?.IsOpen = false;
            _appBar?.Dispose();
        };
    }

    public event Action<string>? CommandRequested;

    public void ApplyLayout(TopBarConfig config, ShellPalette palette)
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
        Height = config.Height;
        Shell.Background = new SolidColorBrush(Color.FromArgb(
            (byte)Math.Clamp(Math.Round(config.Opacity * 255), 0, 255),
            palette.Surface.R, palette.Surface.G, palette.Surface.B));
        Shell.BorderBrush = new SolidColorBrush(ShellPalette.WithAlpha(palette.Border, 0.55));
        foreach (var child in new TextBlock[] { ActiveAppText, MediaText, BatteryText })
        {
            child.Foreground = palette.TextBrush;
        }
        ActiveAppText.Foreground = palette.TextBrush;
        MediaText.Foreground = palette.MutedBrush;
        BatteryText.Foreground = palette.MutedBrush;
        ClockText.Foreground = palette.TextBrush;
        foreach (var button in new[] { MenuButton, NetworkButton, VolumeButton, ClockButton, LaunchpadButton })
        {
            button.Foreground = palette.TextBrush;
        }
        ClockButton.Visibility = config.ShowClock ? Visibility.Visible : Visibility.Collapsed;
        ActiveAppText.Visibility = config.ShowActiveApp ? Visibility.Visible : Visibility.Collapsed;
        MediaText.Visibility = config.ShowMedia ? Visibility.Visible : Visibility.Collapsed;
        VolumeButton.Visibility = config.ShowVolume ? Visibility.Visible : Visibility.Collapsed;
        NetworkButton.Visibility = config.ShowNetwork ? Visibility.Visible : Visibility.Collapsed;
        BatteryText.Visibility = config.ShowBattery ? Visibility.Visible : Visibility.Collapsed;
        Place();
        UpdateClock();
        UpdateReservation();
    }

    private void UpdateReservation()
    {
        if (!_config.Enabled || !_config.ReserveSpace)
        {
            _appBar?.Release();
            return;
        }
        _appBar ??= new AppBarReservation(this);
        _appBar.Reserve("top", Math.Max(1, _config.Height));
    }

    private void Place()
    {
        if (!IsLoaded && !IsVisible)
        {
            return;
        }
        var screen = NativeMethods.GetScreenBounds(this);
        var scale = NativeMethods.GetDpiScale(this);
        if (scale <= 0)
        {
            scale = 1;
        }
        Left = screen.Left / scale;
        Top = screen.Top / scale;
        Width = screen.Width / scale;
    }

    private void UpdateClock()
    {
        var now = DateTime.Now;
        ClockText.Text = now.ToString("ddd d MMM  HH:mm:ss");
        ClockButton.ToolTip = now.ToString("dddd, d MMMM yyyy");
    }

    private void UpdateStatus()
    {
        if (_config.ShowActiveApp)
        {
            ActiveAppText.Text = GetActiveAppLabel();
        }
        if (_config.ShowMedia)
        {
            var snapshot = _media.Snapshot;
            MediaText.Text = snapshot.Status is "playing" or "paused"
                ? snapshot.Status == "playing"
                    ? "▶  " + Trim(snapshot.Title, 70)
                    : "❚❚  " + Trim(snapshot.Title, 70)
                : "";
            MediaText.ToolTip = string.IsNullOrWhiteSpace(snapshot.Title)
                ? null
                : snapshot.Title + " — " + snapshot.Artist;
        }
        if (_config.ShowVolume)
        {
            UpdateVolume();
        }
        if (_config.ShowNetwork)
        {
            UpdateNetwork();
        }
        if (_config.ShowBattery)
        {
            UpdateBattery();
        }
    }

    private static string GetActiveAppLabel()
    {
        try
        {
            var hwnd = NativeMethods.GetForegroundWindow();
            if (hwnd == IntPtr.Zero)
            {
                return "Desktop";
            }
            NativeMethods.GetWindowThreadProcessId(hwnd, out var pid);
            if (pid == 0 || pid == (uint)Environment.ProcessId)
            {
                return "Desktop";
            }
            using var process = Process.GetProcessById((int)pid);
            var name = process.ProcessName switch
            {
                "explorer" => "File Explorer",
                "msedge" => "Microsoft Edge",
                "chrome" => "Google Chrome",
                "firefox" => "Firefox",
                "Code" => "Visual Studio Code",
                "WindowsTerminal" => "Terminal",
                "SystemSettings" => "Settings",
                _ => process.ProcessName
            };
            var length = NativeMethods.GetWindowTextLength(hwnd);
            if (length > 0)
            {
                var title = new System.Text.StringBuilder(length + 2);
                NativeMethods.GetWindowText(hwnd, title, title.Capacity);
                var text = title.ToString();
                if (!string.IsNullOrWhiteSpace(text) && text != name)
                {
                    return name + "  ·  " + Trim(text, 48);
                }
            }
            return name;
        }
        catch
        {
            return "Desktop";
        }
    }

    private void UpdateVolume()
    {
        try
        {
            using var enumerator = new MMDeviceEnumerator();
            using var device = enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            _volume = device.AudioEndpointVolume.MasterVolumeLevelScalar;
            _muted = device.AudioEndpointVolume.Mute;
            VolumeText.Text = _muted ? "\uE74F" : _volume <= 0.001 ? "\uE74F" : "\uE767";
            VolumeButton.ToolTip = _muted
                ? "Muted — click to unmute"
                : $"Volume {Math.Round(_volume * 100)}% — click to mute";
        }
        catch
        {
            VolumeButton.ToolTip = "No audio output device";
            VolumeText.Text = "\uE74F";
        }
    }

    private void UpdateNetwork()
    {
        try
        {
            var interfaces = NetworkInterface.GetAllNetworkInterfaces()
                .Where(i => i.OperationalStatus == OperationalStatus.Up &&
                            i.NetworkInterfaceType != NetworkInterfaceType.Loopback)
                .ToList();
            var connected = interfaces.Count > 0;
            var wifi = interfaces.Any(i => i.NetworkInterfaceType == NetworkInterfaceType.Wireless80211);
            NetworkText.Text = connected ? (wifi ? "\uE701" : "\uE774") : "\uE894";
            NetworkButton.ToolTip = connected
                ? "Connected · " + interfaces[0].Name
                : "No network connection";
        }
        catch
        {
            NetworkButton.ToolTip = "Network status unavailable";
        }
    }

    private void UpdateBattery()
    {
        if (GetSystemPowerStatus(out var status))
        {
            if (status.BatteryFlag == 128 || status.BatteryLifePercent == 255)
            {
                BatteryText.Text = "AC";
                BatteryText.ToolTip = "No battery detected";
                return;
            }
            var percent = status.BatteryLifePercent;
            BatteryText.Text = status.ACLineStatus == 1
                ? $"\uE83E {percent}%"
                : $"{percent}%";
            BatteryText.ToolTip = status.ACLineStatus == 1 ? "Charging" : "On battery";
        }
        else
        {
            BatteryText.Text = "";
        }
    }

    private void Menu_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu
        {
            Background = _palette.SurfaceStrongBrush,
            Foreground = _palette.TextBrush,
            BorderBrush = _palette.BorderBrush
        };
        var launchpad = new MenuItem { Header = "Launchpad" };
        launchpad.Click += (_, _) => CommandRequested?.Invoke("launchpad");
        menu.Items.Add(launchpad);
        var studio = new MenuItem { Header = "Teshii Studio" };
        studio.Click += (_, _) => CommandRequested?.Invoke("studio");
        menu.Items.Add(studio);
        var settings = new MenuItem { Header = "Studio settings" };
        settings.Click += (_, _) => CommandRequested?.Invoke("studio/settings");
        menu.Items.Add(settings);
        menu.Items.Add(new Separator());
        var quit = new MenuItem { Header = "Quit shell host" };
        quit.Click += (_, _) => CommandRequested?.Invoke("quit");
        menu.Items.Add(quit);
        menu.PlacementTarget = MenuButton;
        menu.Placement = PlacementMode.Bottom;
        menu.IsOpen = true;
    }

    private void Network_Click(object sender, RoutedEventArgs e)
    {
        TryOpen("ms-settings:network");
    }

    private void Volume_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            using var enumerator = new MMDeviceEnumerator();
            using var device = enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            device.AudioEndpointVolume.Mute = !device.AudioEndpointVolume.Mute;
        }
        catch
        {
            // No endpoint is available; the tooltip already reports it.
        }
        UpdateVolume();
    }

    private void Clock_Click(object sender, RoutedEventArgs e)
    {
        if (_calendarPopup is null)
        {
            var calendar = new Calendar
            {
                SelectedDate = DateTime.Today,
                DisplayDate = DateTime.Today,
                Background = _palette.SurfaceStrongBrush,
                Foreground = _palette.TextBrush,
                BorderBrush = _palette.BorderBrush,
                Width = 232
            };
            _calendarPopup = new Popup
            {
                PlacementTarget = ClockButton,
                Placement = PlacementMode.Bottom,
                StaysOpen = false,
                AllowsTransparency = true,
                Child = new Border
                {
                    Background = _palette.SurfaceStrongBrush,
                    BorderBrush = _palette.BorderBrush,
                    BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(10),
                    Padding = new Thickness(6),
                    Child = calendar
                }
            };
        }
        _calendarPopup.IsOpen = !_calendarPopup.IsOpen;
    }

    private void Launchpad_Click(object sender, RoutedEventArgs e)
    {
        CommandRequested?.Invoke("launchpad");
    }

    private static void TryOpen(string target)
    {
        try
        {
            Process.Start(new ProcessStartInfo { FileName = target, UseShellExecute = true });
        }
        catch
        {
            // Settings URI can be unavailable on stripped-down Windows editions.
        }
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        NativeMethods.MakeClickThrough(this, false);
        var handle = new WindowInteropHelper(this).Handle;
        HwndSource.FromHwnd(handle)?.AddHook(WindowProc);
    }

    private IntPtr WindowProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == 0x007E) // WM_DISPLAYCHANGE
        {
            Place();
            handled = true;
        }
        return IntPtr.Zero;
    }

    private static string Trim(string value, int max)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return "";
        }
        return value.Length <= max ? value : value[..(max - 1)] + "…";
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SYSTEM_POWER_STATUS
    {
        public byte ACLineStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public int BatteryLifeTime;
        public int BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS status);
}
