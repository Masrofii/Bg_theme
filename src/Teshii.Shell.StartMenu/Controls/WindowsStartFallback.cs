using System.Diagnostics;
using System.IO;

namespace Teshii.Shell.StartMenu.Controls;

/// <summary>
/// Opens Windows' real application list through Explorer when the custom menu
/// needs an escape hatch. This is the shell's AppsFolder view, not a simulated
/// Start menu; the return value reflects whether Explorer accepted the request.
/// </summary>
public static class WindowsStartFallback
{
    public static bool TryOpen(out string error)
    {
        error = string.Empty;
        try
        {
            var startInfo = new ProcessStartInfo
            {
                FileName = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.Windows),
                    "explorer.exe"),
                UseShellExecute = true
            };
            startInfo.ArgumentList.Add("shell:AppsFolder");

            using var process = Process.Start(startInfo);
            if (process is null)
            {
                error = "Windows did not accept the application-list request.";
                return false;
            }

            return true;
        }
        catch (Exception ex)
        {
            error = ex.Message;
            return false;
        }
    }
}
