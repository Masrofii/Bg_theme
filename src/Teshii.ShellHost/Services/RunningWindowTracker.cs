using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Teshii.ShellHost.Interop;

namespace Teshii.ShellHost.Services;

public sealed record RunningWindowInfo(
    IntPtr Handle,
    string Title,
    string ProcessPath,
    string ProcessName,
    bool IsActive,
    bool IsMinimized);

public static class RunningWindowTracker
{
    private static readonly HashSet<string> SkippedClasses = new(StringComparer.OrdinalIgnoreCase)
    {
        "Shell_TrayWnd",
        "Shell_SecondaryTrayWnd",
        "Progman",
        "WorkerW",
        "Windows.UI.Core.CoreWindow",
        "MultitaskingViewFrame",
        "ForegroundStaging",
        "XamlExplorerHostIslandWindow",
        "TaskListThumbnailWnd"
    };

    private static readonly HashSet<string> SkippedProcesses = new(StringComparer.OrdinalIgnoreCase)
    {
        "Teshii.ShellHost",
        "Teshii.Studio",
        "Teshii.App",
        "Teshii.Studio.Host",
        "teshii-studio",
        "SearchHost",
        "StartMenuExperienceHost",
        "ShellExperienceHost",
        "TextInputHost",
        "LockApp",
        "Widgets"
    };

    public static bool HasFullscreenForeground()
    {
        try
        {
            var hwnd = NativeMethods.GetForegroundWindow();
            if (hwnd == IntPtr.Zero)
            {
                return false;
            }
            NativeMethods.GetWindowThreadProcessId(hwnd, out var pid);
            if (pid == (uint)Environment.ProcessId)
            {
                return false;
            }
            var monitor = NativeMethods.MonitorFromWindow(hwnd, NativeMethods.MONITOR_DEFAULTTONEAREST);
            var info = new NativeMethods.MONITORINFO { cbSize = Marshal.SizeOf<NativeMethods.MONITORINFO>() };
            if (monitor == IntPtr.Zero || !NativeMethods.GetMonitorInfo(monitor, ref info))
            {
                return false;
            }
            if (!GetWindowRect(hwnd, out var rect))
            {
                return false;
            }
            var tolerance = 2;
            return rect.Left <= info.rcMonitor.Left + tolerance &&
                   rect.Top <= info.rcMonitor.Top + tolerance &&
                   rect.Right >= info.rcMonitor.Right - tolerance &&
                   rect.Bottom >= info.rcMonitor.Bottom - tolerance;
        }
        catch
        {
            return false;
        }
    }

    public static IReadOnlyList<RunningWindowInfo> Enumerate()
    {
        var active = NativeMethods.GetForegroundWindow();
        var results = new List<RunningWindowInfo>();
        NativeMethods.EnumWindows((hwnd, _) =>
        {
            try
            {
                if (!NativeMethods.IsWindowVisible(hwnd))
                {
                    return true;
                }
                var length = NativeMethods.GetWindowTextLength(hwnd);
                if (length <= 0)
                {
                    return true;
                }
                var title = new StringBuilder(length + 1);
                if (NativeMethods.GetWindowText(hwnd, title, title.Capacity) <= 0)
                {
                    return true;
                }
                var exStyle = NativeMethods.GetWindowLong(hwnd, NativeMethods.GWL_EXSTYLE);
                if ((exStyle & NativeMethods.WS_EX_TOOLWINDOW) != 0)
                {
                    return true;
                }
                var className = GetClassName(hwnd);
                if (SkippedClasses.Contains(className))
                {
                    return true;
                }
                NativeMethods.DwmGetWindowAttribute(hwnd, NativeMethods.DWMWA_CLOAKED, out var cloaked, sizeof(int));
                if (cloaked != 0)
                {
                    return true;
                }
                NativeMethods.GetWindowThreadProcessId(hwnd, out var pid);
                if (pid == 0 || pid == (uint)Environment.ProcessId)
                {
                    return true;
                }
                var processName = "";
                var processPath = "";
                try
                {
                    using var process = Process.GetProcessById((int)pid);
                    processName = process.ProcessName;
                    if (SkippedProcesses.Contains(processName))
                    {
                        return true;
                    }
                    processPath = GetProcessPath((int)pid);
                }
                catch
                {
                    return true;
                }
                if (string.IsNullOrWhiteSpace(processName))
                {
                    return true;
                }
                var minimized = NativeMethods.IsIconic(hwnd);
                if (!minimized)
                {
                    if (!GetWindowRect(hwnd, out var rect))
                    {
                        return true;
                    }
                    if (rect.Right - rect.Left < 32 || rect.Bottom - rect.Top < 32)
                    {
                        return true;
                    }
                }
                results.Add(new RunningWindowInfo(
                    hwnd,
                    title.ToString(),
                    processPath,
                    processName,
                    hwnd == active,
                    minimized));
            }
            catch
            {
                // A window can disappear while it is being inspected.
            }
            return true;
        }, IntPtr.Zero);
        return results;
    }

    public static void ActivateOrMinimize(RunningWindowInfo window)
    {
        try
        {
            if (window.IsActive && !window.IsMinimized)
            {
                NativeMethods.ShowWindow(window.Handle, 6); // SW_MINIMIZE
                return;
            }
            if (window.IsMinimized)
            {
                NativeMethods.ShowWindow(window.Handle, 9); // SW_RESTORE
            }
            NativeMethods.SetForegroundWindow(window.Handle);
        }
        catch
        {
            // Foreground activation can be refused by Windows; the target remains running.
        }
    }

    public static bool CloseWindow(IntPtr hwnd)
    {
        try
        {
            return PostMessage(hwnd, 0x0010, IntPtr.Zero, IntPtr.Zero);
        }
        catch
        {
            return false;
        }
    }

    private static string GetClassName(IntPtr hwnd)
    {
        var builder = new StringBuilder(256);
        GetClassName(hwnd, builder, builder.Capacity);
        return builder.ToString();
    }

    private static string GetProcessPath(int pid)
    {
        var handle = OpenProcess(0x1000, false, pid);
        if (handle == IntPtr.Zero)
        {
            return "";
        }
        try
        {
            var builder = new StringBuilder(1024);
            var size = (uint)builder.Capacity;
            return QueryFullProcessImageName(handle, 0, builder, ref size) ? builder.ToString() : "";
        }
        finally
        {
            CloseHandle(handle);
        }
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out NativeMethods.RECT lpRect);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(uint access, bool inheritHandle, int processId);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool QueryFullProcessImageName(IntPtr process, uint flags, StringBuilder name, ref uint size);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);
}

public sealed class AppIconCache
{
    private readonly Dictionary<string, ImageSource?> _cache = new(StringComparer.OrdinalIgnoreCase);

    public ImageSource? Get(string? path)
    {
        return GetIcon(path, null);
    }

    public ImageSource? GetIcon(string? path, string? aumid)
    {
        var key = (path ?? "") + "|" + (aumid ?? "");
        if (_cache.TryGetValue(key, out var cached))
        {
            return cached;
        }
        ImageSource? image = null;

        if (!string.IsNullOrWhiteSpace(aumid))
        {
            image = ExtractPackagedLogo(aumid);
            if (image is null)
            {
                image = ExtractShellItem(@"shell:AppsFolder\" + aumid);
            }
        }
        if (image is null && !string.IsNullOrWhiteSpace(path))
        {
            var resolved = ResolveShortcutTarget(path);
            if (!string.IsNullOrWhiteSpace(resolved) && File.Exists(resolved))
            {
                image = ExtractFileIcon(resolved);
            }
            if (image is null)
            {
                image = ExtractShellItem(path);
            }
            if (image is null && File.Exists(path))
            {
                image = ExtractFileIcon(path);
            }
        }
        _cache[key] = image;
        return image;
    }

    private static string? ResolveShortcutTarget(string path)
    {
        if (!path.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase) || !File.Exists(path))
        {
            return null;
        }
        object? link = null;
        try
        {
            link = new ShellLink();
            ((IPersistFile)link).Load(path, 0);
            var target = new StringBuilder(1024);
            ((IShellLinkW)link).GetPath(target, target.Capacity, IntPtr.Zero, 0);
            var value = target.ToString();
            return string.IsNullOrWhiteSpace(value) ? null : value;
        }
        catch
        {
            return null;
        }
        finally
        {
            if (link is not null)
            {
                Marshal.ReleaseComObject(link);
            }
        }
    }

    private static ImageSource? ExtractPackagedLogo(string aumid)
    {
        try
        {
            var family = aumid.Split('!')[0];
            var manager = new Windows.Management.Deployment.PackageManager();
            var package = manager.FindPackagesForUser(string.Empty, family).FirstOrDefault();
            var logo = package?.Logo;
            if (logo is null)
            {
                return null;
            }
            var path = logo.IsFile ? logo.LocalPath : null;
            if (string.IsNullOrWhiteSpace(path) || !File.Exists(path))
            {
                return null;
            }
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

    private static ImageSource? ExtractFileIcon(string path)
    {        ImageSource? image = null;
        try
        {
            using var icon = System.Drawing.Icon.ExtractAssociatedIcon(path);
            if (icon is not null)
            {
                image = Imaging.CreateBitmapSourceFromHIcon(
                    icon.Handle,
                    Int32Rect.Empty,
                    BitmapSizeOptions.FromEmptyOptions());
                image.Freeze();
            }
        }
        catch
        {
            image = null;
        }
        return image;
    }

    private static ImageSource? ExtractShellItem(string parsingName)
    {
        IntPtr hBitmap = IntPtr.Zero;
        IShellItemImageFactory? factory = null;
        try
        {
            var iid = typeof(IShellItemImageFactory).GUID;
            var hr = SHCreateItemFromParsingName(parsingName, IntPtr.Zero, ref iid, out factory);
            if (hr != 0 || factory is null)
            {
                return null;
            }
            var size = new SIZE { cx = 64, cy = 64 };
            if (factory.GetImage(size, SIIGBF.ICONONLY | SIIGBF.BIGGERSIZEOK, out hBitmap) != 0 || hBitmap == IntPtr.Zero)
            {
                return null;
            }
            var image = Imaging.CreateBitmapSourceFromHBitmap(
                hBitmap,
                IntPtr.Zero,
                Int32Rect.Empty,
                BitmapSizeOptions.FromEmptyOptions());
            image.Freeze();
            return image;
        }
        catch
        {
            return null;
        }
        finally
        {
            if (hBitmap != IntPtr.Zero)
            {
                DeleteObject(hBitmap);
            }
            if (factory is not null)
            {
                Marshal.ReleaseComObject(factory);
            }
        }
    }

    public ImageSource? GetProcessIcon(string processPath)
    {
        return Get(processPath);
    }

    [Flags]
    private enum SIIGBF
    {
        NONE = 0x00,
        RESIZETOFIT = 0x01,
        BIGGERSIZEOK = 0x02,
        MEMORYONLY = 0x04,
        ICONONLY = 0x08,
        THUMBNAILONLY = 0x10,
        INCACHEONLY = 0x20
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SIZE
    {
        public int cx;
        public int cy;
    }

    [ComImport]
    [Guid("00021401-0000-0000-C000-000000000046")]
    private class ShellLink
    {
    }

    [ComImport]
    [Guid("000214F9-0000-0000-C000-000000000046")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellLinkW
    {
        void GetPath(
            [Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile,
            int cch,
            IntPtr pfd,
            uint fFlags);

        void GetIDList(out IntPtr ppidl);
        void SetIDList(IntPtr pidl);
        void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cch);
        void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
        void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cch);
        void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
        void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cch);
        void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
        void GetHotkey(out short pwHotkey);
        void SetHotkey(short wHotkey);
        void GetShowCmd(out int piShowCmd);
        void SetShowCmd(int iShowCmd);
        void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cch, out int piIcon);
        void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
        void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, uint dwReserved);
        void Resolve(IntPtr hwnd, uint fFlags);
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
    }

    [ComImport]
    [Guid("0000010b-0000-0000-C000-000000000046")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPersistFile
    {
        void GetClassID(out Guid pClassID);
        [PreserveSig]
        int IsDirty();
        void Load([MarshalAs(UnmanagedType.LPWStr)] string pszFileName, uint dwMode);
        void Save([MarshalAs(UnmanagedType.LPWStr)] string? pszFileName, [MarshalAs(UnmanagedType.Bool)] bool fRemember);
        void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string pszFileName);
        void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string ppszFileName);
    }

    [ComImport]
    [Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellItemImageFactory
    {
        [PreserveSig]
        int GetImage(SIZE size, SIIGBF flags, out IntPtr phbm);
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    private static extern int SHCreateItemFromParsingName(
        string pszPath,
        IntPtr pbc,
        ref Guid riid,
        [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory? ppv);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteObject(IntPtr hObject);
}
