using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using Teshii.ShellHost.Theming;

namespace Teshii.ShellHost.Interop;

/// <summary>
/// Real shell notification-area icon built on Shell_NotifyIcon. It shares the
/// message-only window with the Launchpad hotkey so the host needs no WinForms
/// dependency and no visible taskbar entry.
/// </summary>
public sealed class TrayIcon : IDisposable
{
    public const int WmTrayIcon = 0x8001;
    public const int WmHotkey = 0x0312;
    public const int HotkeyLaunchpad = 0x7E51;
    public const int HotkeyStart = 0x7E52;

    private const int NIM_ADD = 0x00000000;
    private const int NIM_MODIFY = 0x00000001;
    private const int NIM_DELETE = 0x00000002;
    private const int NIF_MESSAGE = 0x00000001;
    private const int NIF_ICON = 0x00000002;
    private const int NIF_TIP = 0x00000004;
    private const int NIF_INFO = 0x00000010;
    private const int NIIF_INFO = 0x00000001;

    private readonly HwndSource _source;
    private readonly System.Drawing.Icon? _icon;
    private readonly IntPtr _iconHandle;
    private NOTIFYICONDATA _data;
    private bool _visible;
    private bool _disposed;

    public TrayIcon()
    {
        var parameters = new HwndSourceParameters("Teshii.ShellHost.Messages")
        {
            WindowStyle = 0,
            Width = 0,
            Height = 0,
            ParentWindow = new IntPtr(-3) // HWND_MESSAGE
        };
        _source = new HwndSource(parameters);
        _source.AddHook(WndProc);

        try
        {
            _icon = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath ?? "");
            _iconHandle = _icon?.Handle ?? IntPtr.Zero;
        }
        catch
        {
            _iconHandle = IntPtr.Zero;
        }

        _data = new NOTIFYICONDATA
        {
            cbSize = Marshal.SizeOf<NOTIFYICONDATA>(),
            hWnd = _source.Handle,
            uID = 1,
            uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP,
            uCallbackMessage = WmTrayIcon,
            hIcon = _iconHandle,
            szTip = "Teshii ShellHost",
            szInfo = "",
            szInfoTitle = ""
        };
    }

    public event Action? LeftDoubleClick;
    public event Action? RightClick;
    public event Action? LaunchpadHotkey;
    public event Action? StartHotkey;

    public IntPtr Handle => _source.Handle;

    /// <summary>
    /// Registers both global gestures and returns whether each one was accepted by Windows.
    /// A failed or absent gesture never unregisters the other.
    /// </summary>
    public (bool Launchpad, bool Start) RegisterHotkeys(string? launchpadGesture, string? startGesture)
    {
        UnregisterHotkeys();
        return (RegisterHotkey(HotkeyLaunchpad, launchpadGesture), RegisterHotkey(HotkeyStart, startGesture));
    }

    private bool RegisterHotkey(int id, string? gesture)
    {
        if (string.IsNullOrWhiteSpace(gesture))
        {
            return false;
        }
        var (modifiers, key) = ParseGesture(gesture);
        if (key == 0)
        {
            return false;
        }
        return RegisterHotKey(_source.Handle, id, modifiers, key);
    }

    public void UnregisterHotkeys()
    {
        foreach (var id in new[] { HotkeyLaunchpad, HotkeyStart })
        {
            try
            {
                UnregisterHotKey(_source.Handle, id);
            }
            catch
            {
                // Registration may never have succeeded.
            }
        }
    }

    public void Show(string tip = "Teshii ShellHost")
    {
        if (_visible || _disposed)
        {
            return;
        }
        _data.szTip = TrimTip(tip);
        _data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
        _visible = Shell_NotifyIcon(NIM_ADD, ref _data);
    }

    public void SetTip(string tip)
    {
        if (!_visible)
        {
            return;
        }
        _data.szTip = TrimTip(tip);
        _data.uFlags = NIF_TIP;
        Shell_NotifyIcon(NIM_MODIFY, ref _data);
    }

    public void Notify(string title, string message)
    {
        if (!_visible)
        {
            return;
        }
        _data.szInfoTitle = TrimTip(title, 63);
        _data.szInfo = TrimTip(message, 255);
        _data.uFlags = NIF_INFO;
        _data.dwInfoFlags = NIIF_INFO;
        Shell_NotifyIcon(NIM_MODIFY, ref _data);
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == WmTrayIcon)
        {
            var mouseMessage = lParam.ToInt64() & 0xFFFF;
            if (mouseMessage == 0x0203) // WM_LBUTTONDBLCLK
            {
                LeftDoubleClick?.Invoke();
                handled = true;
            }
            else if (mouseMessage == 0x0205) // WM_RBUTTONUP
            {
                RightClick?.Invoke();
                handled = true;
            }
        }
        else if (msg == WmHotkey && wParam.ToInt32() == HotkeyLaunchpad)
        {
            LaunchpadHotkey?.Invoke();
            handled = true;
        }
        else if (msg == WmHotkey && wParam.ToInt32() == HotkeyStart)
        {
            StartHotkey?.Invoke();
            handled = true;
        }
        return IntPtr.Zero;
    }

    public ContextMenu BuildMenu(ShellPalette palette, Action<string> command)
    {
        var menu = new ContextMenu
        {
            Background = palette.SurfaceStrongBrush,
            Foreground = palette.TextBrush,
            BorderBrush = palette.BorderBrush
        };
        var start = new MenuItem { Header = "Open Teshii Start" };
        start.Click += (_, _) => command("start");
        menu.Items.Add(start);
        var open = new MenuItem { Header = "Open Launchpad" };
        open.Click += (_, _) => command("launchpad");
        menu.Items.Add(open);
        var studio = new MenuItem { Header = "Open Teshii Studio" };
        studio.Click += (_, _) => command("studio");
        menu.Items.Add(studio);
        menu.Items.Add(new Separator());
        var media = new MenuItem { Header = "Media widget" };
        media.Click += (_, _) => command("toggle-media");
        menu.Items.Add(media);
        var spectrum = new MenuItem { Header = "Audio spectrum widget" };
        spectrum.Click += (_, _) => command("toggle-spectrum");
        menu.Items.Add(spectrum);
        menu.Items.Add(new Separator());
        var quit = new MenuItem { Header = "Quit shell host" };
        quit.Click += (_, _) => command("quit");
        menu.Items.Add(quit);
        return menu;
    }

    public void ShowMenu(ContextMenu menu)
    {
        menu.Placement = System.Windows.Controls.Primitives.PlacementMode.MousePoint;
        menu.IsOpen = true;
    }

    private static (uint Modifiers, uint Key) ParseGesture(string gesture)
    {
        uint modifiers = 0;
        uint key = 0;
        foreach (var raw in gesture.Split('+', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            switch (raw.ToLowerInvariant())
            {
                case "ctrl":
                case "control":
                    modifiers |= NativeMethods.MOD_CONTROL;
                    break;
                case "alt":
                    modifiers |= NativeMethods.MOD_ALT;
                    break;
                case "shift":
                    modifiers |= NativeMethods.MOD_SHIFT;
                    break;
                case "win":
                    modifiers |= NativeMethods.MOD_WIN;
                    break;
                case "space":
                    key = 0x20;
                    break;
                default:
                    if (raw.Length == 1 && char.IsLetterOrDigit(raw[0]))
                    {
                        key = char.ToUpperInvariant(raw[0]);
                    }
                    else if (Enum.TryParse<System.Windows.Input.Key>(raw, true, out var parsed))
                    {
                        key = (uint)System.Windows.Input.KeyInterop.VirtualKeyFromKey(parsed);
                    }
                    break;
            }
        }
        return (modifiers, key);
    }

    private static string TrimTip(string value, int max = 127)
    {
        var text = value ?? "";
        return text.Length <= max ? text : text[..max];
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }
        _disposed = true;
        UnregisterHotkeys();
        if (_visible)
        {
            Shell_NotifyIcon(NIM_DELETE, ref _data);
            _visible = false;
        }
        _source.RemoveHook(WndProc);
        _source.Dispose();
        _icon?.Dispose();
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct NOTIFYICONDATA
    {
        public int cbSize;
        public IntPtr hWnd;
        public int uID;
        public int uFlags;
        public int uCallbackMessage;
        public IntPtr hIcon;

        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string szTip;

        public int dwState;
        public int dwStateMask;

        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)]
        public string szInfo;

        public int uTimeoutOrVersion;

        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)]
        public string szInfoTitle;

        public int dwInfoFlags;
        public Guid guidItem;
        public IntPtr hBalloonIcon;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool Shell_NotifyIcon(int message, ref NOTIFYICONDATA data);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint modifiers, uint virtualKey);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
