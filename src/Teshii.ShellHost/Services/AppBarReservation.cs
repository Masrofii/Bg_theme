using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace Teshii.ShellHost.Services;

/// <summary>
/// Reserves screen work area through the documented Shell AppBar API. Explorer
/// then keeps maximized windows out of the reserved strip and restores the full
/// work area when the reservation is removed. Registration is per-window and
/// always released on close.
/// </summary>
public sealed class AppBarReservation : IDisposable
{
    private const uint ABM_NEW = 0x00000000;
    private const uint ABM_REMOVE = 0x00000001;
    private const uint ABM_QUERYPOS = 0x00000002;
    private const uint ABM_SETPOS = 0x00000003;
    private const uint ABE_LEFT = 0;
    private const uint ABE_TOP = 1;
    private const uint ABE_RIGHT = 2;
    private const uint ABE_BOTTOM = 3;
    private const uint ABN_POSCHANGED = 1;
    private const int WM_APP = 0x8000;
    private const int CallbackMessage = WM_APP + 0x51;
    private const uint MONITOR_DEFAULTTONEAREST = 2;

    private readonly Window _window;
    private HwndSource? _source;
    private IntPtr _handle;
    private bool _registered;
    private uint _edge;
    private double _thickness;
    private bool _reapplying;

    public AppBarReservation(Window window)
    {
        _window = window;
    }

    public bool IsRegistered => _registered;

    public bool Reserve(string edge, double thicknessDips)
    {
        _edge = edge switch
        {
            "top" => ABE_TOP,
            "left" => ABE_LEFT,
            "right" => ABE_RIGHT,
            _ => ABE_BOTTOM
        };
        _thickness = Math.Max(1, thicknessDips);
        if (!RegisterCore())
        {
            return false;
        }
        return Apply();
    }

    private bool RegisterCore()
    {
        if (_registered)
        {
            return true;
        }
        _handle = new WindowInteropHelper(_window).Handle;
        if (_handle == IntPtr.Zero)
        {
            return false;
        }
        _source = HwndSource.FromHwnd(_handle);
        if (_source is null)
        {
            return false;
        }
        _source.AddHook(WndProc);
        var data = NewData();
        data.uCallbackMessage = CallbackMessage;
        _registered = SHAppBarMessage(ABM_NEW, ref data) != IntPtr.Zero;
        if (!_registered)
        {
            _source.RemoveHook(WndProc);
        }
        return _registered;
    }

    private bool Apply()
    {
        if (!_registered)
        {
            return false;
        }
        var monitor = MonitorFromWindow(_handle, MONITOR_DEFAULTTONEAREST);
        var info = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        if (monitor == IntPtr.Zero || !GetMonitorInfo(monitor, ref info))
        {
            return false;
        }
        var scale = GetScale();
        var thickness = (int)Math.Round(_thickness * scale);
        var rc = new RECT
        {
            Left = info.rcMonitor.Left,
            Top = info.rcMonitor.Top,
            Right = info.rcMonitor.Right,
            Bottom = info.rcMonitor.Bottom
        };
        switch (_edge)
        {
            case ABE_TOP:
                rc.Bottom = rc.Top + thickness;
                break;
            case ABE_LEFT:
                rc.Right = rc.Left + thickness;
                break;
            case ABE_RIGHT:
                rc.Left = rc.Right - thickness;
                break;
            default:
                rc.Top = rc.Bottom - thickness;
                break;
        }

        var data = NewData();
        data.uEdge = _edge;
        data.rc = rc;
        SHAppBarMessage(ABM_QUERYPOS, ref data);
        // Explorer adjusts the rect to avoid the native taskbar. Keep that
        // adjustment on the cross axis but enforce our own thickness.
        switch (_edge)
        {
            case ABE_TOP:
                data.rc.Bottom = data.rc.Top + thickness;
                break;
            case ABE_LEFT:
                data.rc.Right = data.rc.Left + thickness;
                break;
            case ABE_RIGHT:
                data.rc.Left = data.rc.Right - thickness;
                break;
            default:
                data.rc.Top = data.rc.Bottom - thickness;
                break;
        }
        return SHAppBarMessage(ABM_SETPOS, ref data) != IntPtr.Zero;
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == CallbackMessage && wParam.ToInt32() == ABN_POSCHANGED && !_reapplying)
        {
            _reapplying = true;
            _window.Dispatcher.BeginInvoke(new Action(() =>
            {
                try
                {
                    Apply();
                }
                finally
                {
                    _reapplying = false;
                }
            }));
        }
        return IntPtr.Zero;
    }

    private double GetScale()
    {
        try
        {
            var source = PresentationSource.FromVisual(_window);
            if (source?.CompositionTarget is not null)
            {
                return Math.Max(0.1, source.CompositionTarget.TransformToDevice.M11);
            }
        }
        catch
        {
            // Fall back to 100% before the window has a presentation source.
        }
        return 1.0;
    }

    private APPBARDATA NewData() => new()
    {
        cbSize = Marshal.SizeOf<APPBARDATA>(),
        hWnd = _handle
    };

    public void Release()
    {
        if (!_registered)
        {
            return;
        }
        var data = NewData();
        SHAppBarMessage(ABM_REMOVE, ref data);
        _registered = false;
        _source?.RemoveHook(WndProc);
        _source = null;
    }

    public void Dispose()
    {
        Release();
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct APPBARDATA
    {
        public int cbSize;
        public IntPtr hWnd;
        public uint uCallbackMessage;
        public uint uEdge;
        public RECT rc;
        public IntPtr lParam;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct MONITORINFO
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
    }

    [DllImport("shell32.dll", SetLastError = true)]
    private static extern IntPtr SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);

    [DllImport("user32.dll")]
    private static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint flags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFO info);
}
