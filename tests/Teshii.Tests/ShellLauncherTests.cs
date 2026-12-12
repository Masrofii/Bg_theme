using System.IO;
using System.Runtime.InteropServices;
using Teshii.Core.Models;
using Teshii.Infrastructure.StartMenu;

namespace Teshii.Tests;

public sealed class ShellLauncherTests
{
    [Fact]
    public async Task Launching_a_real_shortcut_runs_its_target()
    {
        var root = Path.Combine(Path.GetTempPath(), "teshii-launch", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        var marker = Path.Combine(root, "launched.txt");
        var shortcut = Path.Combine(root, "Launch test.lnk");

        try
        {
            CreateShortcut(shortcut, marker);
            Assert.True(File.Exists(shortcut), "The test shortcut was not created.");

            var launcher = new ShellAppLauncher();
            var outcome = await launcher.LaunchAsync(
                new AppEntry
                {
                    Id = "test:launch",
                    DisplayName = "Launch test",
                    LaunchKind = AppLaunchKind.Shortcut,
                    LaunchTarget = shortcut
                },
                CancellationToken.None);

            Assert.True(outcome.Success, outcome.Error);

            var deadline = DateTime.UtcNow.AddSeconds(15);
            while (!File.Exists(marker) && DateTime.UtcNow < deadline)
            {
                await Task.Delay(100);
            }

            Assert.True(File.Exists(marker), "Windows accepted the shortcut but its target never ran.");
            Assert.Contains("launched", await File.ReadAllTextAsync(marker));
        }
        finally
        {
            try
            {
                Directory.Delete(root, recursive: true);
            }
            catch
            {
                // Test cleanup is best-effort and isolated from the launch assertion.
            }
        }
    }

    [Fact]
    public async Task Missing_shortcut_is_reported_instead_of_claiming_success()
    {
        var launcher = new ShellAppLauncher();
        var outcome = await launcher.LaunchAsync(
            new AppEntry
            {
                Id = "test:missing",
                DisplayName = "Missing",
                LaunchKind = AppLaunchKind.Shortcut,
                LaunchTarget = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N") + ".lnk")
            },
            CancellationToken.None);

        Assert.False(outcome.Success);
        Assert.Contains("no longer exists", outcome.Error);
    }

    private static void CreateShortcut(string shortcutPath, string markerPath)
    {
        var shellType = Type.GetTypeFromProgID("WScript.Shell")
                        ?? throw new InvalidOperationException("WScript.Shell is unavailable.");
        object? shell = null;
        object? link = null;
        try
        {
            shell = Activator.CreateInstance(shellType);
            dynamic wsh = shell!;
            link = wsh.CreateShortcut(shortcutPath);
            dynamic shortcut = link;
            shortcut.TargetPath = Path.Combine(Environment.SystemDirectory, "cmd.exe");
            shortcut.Arguments = $"/c echo launched>\"{markerPath}\"";
            shortcut.WindowStyle = 7;
            shortcut.Save();
        }
        finally
        {
            if (link is not null && Marshal.IsComObject(link))
            {
                Marshal.FinalReleaseComObject(link);
            }

            if (shell is not null && Marshal.IsComObject(shell))
            {
                Marshal.FinalReleaseComObject(shell);
            }
        }
    }
}
