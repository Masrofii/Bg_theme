using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Threading;
using Teshii.Core.Platform;
using Teshii.Infrastructure.StartMenu;
using Teshii.Infrastructure.Storage;

namespace Teshii.App;

public partial class App : Application
{
    private Mutex? _singleInstance;

    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        var smokeTest = e.Args.Any(argument =>
            argument.Equals("--smoke-test", StringComparison.OrdinalIgnoreCase));

        if (!smokeTest)
        {
            _singleInstance = new Mutex(initiallyOwned: true, @"Local\Teshii.Studio.App", out var created);
            if (!created)
            {
                ActivateExistingStudio();
                Shutdown();
                return;
            }
        }

        try
        {
            TeshiiPaths.EnsureCreated();
            var store = new AtomicJsonSettingsStore(TeshiiPaths.SettingsFile);
            var settings = await store.LoadAsync(CancellationToken.None);
            var catalog = new WindowsAppCatalog();
            var launcher = new ShellAppLauncher();

            var window = new MainWindow(store, settings, catalog, launcher);
            MainWindow = window;
            window.Show();

            if (smokeTest)
            {
                var openTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(900) };
                openTimer.Tick += (_, _) =>
                {
                    openTimer.Stop();
                    window.ShowStartMenuForDiagnostics();
                };
                openTimer.Start();

                var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3.8) };
                timer.Tick += (_, _) =>
                {
                    timer.Stop();
                    window.Close();
                };
                timer.Start();
            }
        }
        catch (Exception ex)
        {
            TryLog(ex);
            if (!smokeTest)
            {
                MessageBox.Show(
                    "TESHIISAN Studio could not start.\n\n" + ex.Message,
                    "TESHIISAN Studio",
                    MessageBoxButton.OK,
                    MessageBoxImage.Error);
            }

            Shutdown(smokeTest ? 1 : 0);
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        try
        {
            _singleInstance?.ReleaseMutex();
        }
        catch
        {
            // The mutex may already be released during an abnormal shutdown.
        }

        _singleInstance?.Dispose();
        base.OnExit(e);
    }

    private static void TryLog(Exception exception)
    {
        try
        {
            var logDirectory = TeshiiPaths.Logs;
            Directory.CreateDirectory(logDirectory);
            File.AppendAllText(
                Path.Combine(logDirectory, "studio.log"),
                $"[{DateTimeOffset.Now:O}] {exception}\n");
        }
        catch
        {
            // Logging must never mask the original failure.
        }
    }

    private static void ActivateExistingStudio()
    {
        foreach (var process in Process.GetProcessesByName("Teshii.Studio"))
        {
            try
            {
                if (process.MainWindowHandle == IntPtr.Zero)
                {
                    continue;
                }

                ShowWindowAsync(process.MainWindowHandle, 9);
                SetForegroundWindow(process.MainWindowHandle);
                return;
            }
            catch
            {
                // Try the next process; a stale handle is not fatal.
            }
        }
    }

    [DllImport("user32.dll")]
    private static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hWnd);
}
