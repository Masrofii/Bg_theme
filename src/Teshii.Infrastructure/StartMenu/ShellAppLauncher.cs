using System.Diagnostics;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;

namespace Teshii.Infrastructure.StartMenu;

/// <summary>
/// Hands launches to the Windows shell. For packaged apps Explorer is the
/// documented activation path. A successful Start call means the request was
/// accepted; it is not presented as proof that the app finished loading.
/// </summary>
public sealed class ShellAppLauncher : IAppLauncher
{
    public Task<LaunchOutcome> LaunchAsync(AppEntry entry, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(entry);
        cancellationToken.ThrowIfCancellationRequested();

        try
        {
            switch (entry.LaunchKind)
            {
                case AppLaunchKind.Shortcut:
                case AppLaunchKind.Url:
                case AppLaunchKind.ApplicationReference:
                    return Task.FromResult(LaunchViaShell(entry));
                case AppLaunchKind.Packaged:
                    return Task.FromResult(LaunchPackaged(entry));
                default:
                    return Task.FromResult(new LaunchOutcome(false, "Unsupported launch kind."));
            }
        }
        catch (Exception ex)
        {
            return Task.FromResult(new LaunchOutcome(false, ex.Message));
        }
    }

    private static LaunchOutcome LaunchViaShell(AppEntry entry)
    {
        if (entry.LaunchKind != AppLaunchKind.Url && !File.Exists(entry.LaunchTarget))
        {
            return new LaunchOutcome(false, "The shortcut no longer exists: " + entry.LaunchTarget);
        }

        var startInfo = new ProcessStartInfo
        {
            FileName = entry.LaunchTarget,
            UseShellExecute = true
        };

        using var process = Process.Start(startInfo);
        return process is null
            ? new LaunchOutcome(false, "Windows did not start the application.")
            : new LaunchOutcome(true, null, "Handed to the Windows shell.");
    }

    private static LaunchOutcome LaunchPackaged(AppEntry entry)
    {
        if (string.IsNullOrWhiteSpace(entry.LaunchTarget) ||
            !entry.LaunchTarget.Contains('!'))
        {
            return new LaunchOutcome(false, "The packaged application ID is invalid.");
        }

        var startInfo = new ProcessStartInfo
        {
            FileName = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.Windows),
                "explorer.exe"),
            UseShellExecute = false,
            CreateNoWindow = true
        };
        startInfo.ArgumentList.Add(@"shell:AppsFolder\" + entry.LaunchTarget);

        using var process = Process.Start(startInfo);
        return process is null
            ? new LaunchOutcome(false, "Explorer did not accept the packaged application request.")
            : new LaunchOutcome(true, null, "Handed to Explorer's AppsFolder activation.");
    }
}
