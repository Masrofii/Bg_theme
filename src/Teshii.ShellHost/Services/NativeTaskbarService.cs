using System.Runtime.InteropServices;

namespace Teshii.ShellHost.Services;

/// <summary>
/// Reads and writes the real Windows taskbar auto-hide state through the
/// supported shell AppBar API. The native taskbar is never hidden or patched:
/// auto-hide keeps the tray, Start and accessibility reachable by moving the
/// pointer to the screen edge, and the state survives an unexpected crash.
/// </summary>
public static class NativeTaskbarService
{
    private const uint ABM_GETSTATE = 0x00000004;
    private const uint ABM_SETSTATE = 0x0000000A;
    private const int ABS_AUTOHIDE = 0x00000001;
    private const int ABS_ALWAYSONTOP = 0x00000002;

    public static bool GetAutoHide()
    {
        var state = GetState();
        return state >= 0 && (state & ABS_AUTOHIDE) != 0;
    }

    public static bool SetAutoHide(bool enabled, out string? error)
    {
        error = null;
        var taskbar = FindWindow("Shell_TrayWnd", null);
        if (taskbar == IntPtr.Zero)
        {
            error = "The Windows taskbar window (Shell_TrayWnd) was not found.";
            return false;
        }

        var data = NewData(taskbar);
        var desired = ABS_ALWAYSONTOP | (enabled ? ABS_AUTOHIDE : 0);
        data.lParam = new IntPtr(desired);
        var result = SHAppBarMessage(ABM_SETSTATE, ref data);
        if (result == IntPtr.Zero)
        {
            error = "Windows rejected the taskbar auto-hide request.";
            return false;
        }

        // ABM_SETSTATE is asynchronous in Explorer; wait briefly for the
        // registered state to match instead of claiming a change immediately.
        for (var attempt = 0; attempt < 12; attempt++)
        {
            Thread.Sleep(60);
            var state = GetState();
            if (state >= 0 && ((state & ABS_AUTOHIDE) != 0) == enabled)
            {
                return true;
            }
        }

        error = "The taskbar auto-hide request did not take effect (state readback mismatch).";
        return false;
    }

    public static object Snapshot()
    {
        var taskbar = FindWindow("Shell_TrayWnd", null);
        var state = GetState();
        return new
        {
            taskbarFound = taskbar != IntPtr.Zero,
            state,
            autoHide = state >= 0 && (state & ABS_AUTOHIDE) != 0,
            alwaysOnTop = state >= 0 && (state & ABS_ALWAYSONTOP) != 0
        };
    }

    private static int GetState()
    {
        var taskbar = FindWindow("Shell_TrayWnd", null);
        if (taskbar == IntPtr.Zero)
        {
            return -1;
        }
        var data = NewData(taskbar);
        var result = SHAppBarMessage(ABM_GETSTATE, ref data);
        var value = result.ToInt64();
        return value is >= 0 and <= int.MaxValue ? (int)value : -1;
    }

    private static APPBARDATA NewData(IntPtr hwnd) => new()
    {
        cbSize = Marshal.SizeOf<APPBARDATA>(),
        hWnd = hwnd
    };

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
        public int left;
        public int top;
        public int right;
        public int bottom;
    }

    [DllImport("shell32.dll", SetLastError = true)]
    private static extern IntPtr SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr FindWindow(string? className, string? windowName);
}
