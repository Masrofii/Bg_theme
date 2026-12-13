using System.Text.Json;
using System.Windows;
using System.Windows.Threading;
using Teshii.ShellHost.Services;
using Application = System.Windows.Application;

namespace Teshii.ShellHost;

public partial class App : Application
{
    private const string InstanceName = @"Local\Teshii.ShellHost.Instance";
    private Mutex? _instanceMutex;
    private ShellController? _controller;
    private bool _ownsMutex;

    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        ShutdownMode = ShutdownMode.OnExplicitShutdown;

        if (TryRunCommandLine(e.Args))
        {
            Shutdown();
            return;
        }

        _instanceMutex = new Mutex(true, InstanceName, out var createdNew);
        _ownsMutex = createdNew;
        if (!createdNew)
        {
            await ForwardActivationAsync();
            Shutdown();
            return;
        }

        DispatcherUnhandledException += (_, args) =>
        {
            Log("Dispatcher exception: " + args.Exception);
            args.Handled = true;
            MessageBox.Show(
                "Teshii ShellHost hit an unexpected error:\n\n" + args.Exception.Message +
                "\n\nThe shell keeps running. Details were written to the ShellHost log.",
                "Teshii ShellHost",
                MessageBoxButton.OK,
                MessageBoxImage.Warning);
        };
        AppDomain.CurrentDomain.UnhandledException += (_, args) => Log("Unhandled exception: " + args.ExceptionObject);
        SessionEnding += (_, _) => ShutdownController();

        try
        {
            _controller = new ShellController(this);
            await _controller.StartAsync();
            Log("ShellHost started (pid " + Environment.ProcessId + ", config " + _controller.ConfigPath + ")");
        }
        catch (Exception ex)
        {
            Log("Startup failed: " + ex);
            MessageBox.Show(
                "Teshii ShellHost could not start:\n\n" + ex.Message,
                "Teshii ShellHost",
                MessageBoxButton.OK,
                MessageBoxImage.Error);
            Shutdown();
        }
    }

    private static async Task ForwardActivationAsync()
    {
        for (var attempt = 0; attempt < 20; attempt++)
        {
            var response = await ShellIpcServer.SendAsync("activate", null, 600).ConfigureAwait(true);
            if (response is not null)
            {
                return;
            }
            await Task.Delay(120).ConfigureAwait(true);
        }
    }

    private bool TryRunCommandLine(string[] args)
    {
        string? command = null;
        string? argsJson = null;
        string? outPath = null;
        for (var i = 0; i < args.Length; i++)
        {
            switch (args[i].ToLowerInvariant())
            {
                case "--command" when i + 1 < args.Length:
                    command = args[++i];
                    break;
                case "--args" when i + 1 < args.Length:
                    argsJson = args[++i];
                    break;
                case "--args-file" when i + 1 < args.Length:
                    try
                    {
                        argsJson = File.ReadAllText(args[++i]);
                    }
                    catch (Exception ex)
                    {
                        WriteResult(null, new { ok = false, error = "Could not read --args-file", detail = ex.Message });
                        return true;
                    }
                    break;
                case "--out" when i + 1 < args.Length:
                    outPath = args[++i];
                    break;
            }
        }
        if (string.IsNullOrWhiteSpace(command))
        {
            return false;
        }

        object? payload = null;
        if (!string.IsNullOrWhiteSpace(argsJson))
        {
            try
            {
                payload = JsonSerializer.Deserialize<JsonElement>(argsJson);
            }
            catch (JsonException ex)
            {
                WriteResult(outPath, new { ok = false, error = "Invalid --args JSON", detail = ex.Message });
                return true;
            }
        }

        try
        {
            var response = ShellIpcServer.SendAsync(command, payload, 20000).GetAwaiter().GetResult();
            if (response is null)
            {
                WriteResult(outPath, new
                {
                    ok = false,
                    error = "Teshii ShellHost is not running.",
                    detail = "Start it through Teshii Studio or shell_start."
                });
            }
            else
            {
                WriteResult(outPath, response);
            }
        }
        catch (Exception ex)
        {
            WriteResult(outPath, new { ok = false, error = "Command failed.", detail = ex.ToString() });
        }
        return true;
    }

    private static void WriteResult(string? outPath, object result)
    {
        var json = JsonSerializer.Serialize(result, Json.Options);
        try
        {
            if (!string.IsNullOrWhiteSpace(outPath))
            {
                var directory = Path.GetDirectoryName(outPath);
                if (!string.IsNullOrWhiteSpace(directory))
                {
                    Directory.CreateDirectory(directory);
                }
                File.WriteAllText(outPath, json);
            }
            Console.Out.Write(json);
            Console.Out.Flush();
        }
        catch
        {
            // Diagnostics output is best effort.
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        ShutdownController();
        if (_ownsMutex)
        {
            try
            {
                _instanceMutex?.ReleaseMutex();
            }
            catch
            {
                // The mutex was already released during shutdown.
            }
        }
        _instanceMutex?.Dispose();
        base.OnExit(e);
    }

    private void ShutdownController()
    {
        try
        {
            _controller?.Dispose();
        }
        catch
        {
            // Process exit still releases every native resource.
        }
        _controller = null;
    }

    private static void Log(string message)
    {
        try
        {
            var directory = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Teshii", "ShellHost");
            Directory.CreateDirectory(directory);
            File.AppendAllText(
                Path.Combine(directory, "shell-host.log"),
                DateTimeOffset.Now.ToString("O") + "  " + message + Environment.NewLine);
        }
        catch
        {
            // Logging must never take the shell down.
        }
    }
}
