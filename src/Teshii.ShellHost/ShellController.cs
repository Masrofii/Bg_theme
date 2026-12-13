using System.Diagnostics;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Windows;
using System.Windows.Threading;
using Teshii.Core.Models;
using Teshii.Infrastructure.StartMenu;
using Teshii.ShellHost.Interop;
using Teshii.ShellHost.Services;
using Teshii.ShellHost.Theming;
using Teshii.ShellHost.Views;

namespace Teshii.ShellHost;

/// <summary>
/// Owns the persistent desktop modules. Every operation maps to a real window,
/// a real Windows media/audio API or the real shell configuration file; there is
/// no preview-only state.
/// </summary>
public sealed class ShellController : IDisposable
{
    private readonly Application _application;
    private readonly Dispatcher _dispatcher;
    private readonly ShellAppLauncher _launcher = new();
    private readonly WindowsAppCatalog _catalogSource = new();
    private ShellConfig _config;
    private IReadOnlyList<AppEntry> _catalogApps = Array.Empty<AppEntry>();
    private readonly MediaSessionService _media = new();
    private readonly AudioSpectrumService _spectrum = new();
    private NowPlayingWindow? _nowPlaying;
    private SpectrumWindow? _spectrumWindow;
    private DockWindow? _dock;
    private TopBarWindow? _topBar;
    private LaunchpadWindow? _launchpad;
    private StartMenuWindow? _startMenu;
    private TrayIcon? _tray;
    private ShellIpcServer? _ipc;
    private readonly DateTimeOffset _startedAt = DateTimeOffset.Now;
    private readonly string _configPath;
    private bool _hotkeyRegistered;
    private bool _startHotkeyRegistered;
    private bool _disposed;
    private bool _catalogLoaded;
    private bool _nativeTaskbarHiddenByUs;
    private bool _nativeTaskbarRestoreAutoHide;

    public ShellController(Application application)
    {
        _application = application;
        _dispatcher = application.Dispatcher;
        _configPath = ShellConfig.DefaultPath;
        _config = ShellConfig.Load(_configPath);
    }

    public string ConfigPath => _configPath;
    public ShellConfig Config => _config;
    public bool HotkeyRegistered => _hotkeyRegistered;
    public bool StartHotkeyRegistered => _startHotkeyRegistered;

    public async Task StartAsync()
    {
        _config.Normalize();
        _media.Pin(null);
        _spectrum.Configure(_config.Spectrum.Bars, _config.Spectrum.Sensitivity, _config.Spectrum.Smoothing);

        EnsureTray();
        SeedStartPins();
        ApplyConfig();
        _ipc = new ShellIpcServer(HandleAsync);
        _ipc.Start();

        _tray!.SetTip("Teshii ShellHost · running");
        await Task.CompletedTask;
        _ = LoadCatalogAsync();
    }

    private async Task LoadCatalogAsync()
    {
        try
        {
            var snapshot = await _catalogSource.LoadAsync(CancellationToken.None);
            _catalogLoaded = true;
            _catalogApps = snapshot.Apps;
            _dock?.SetCatalog(snapshot.Apps);
            _startMenu?.SetCatalog(snapshot.Apps);
        }
        catch
        {
            _catalogLoaded = false;
        }
    }

    /// <summary>
    /// The first launch gives Start the same pinned applications as the dock so
    /// the menu is useful immediately. Once seeded, an empty pin list is a real
    /// user choice and is never repopulated.
    /// </summary>
    private void SeedStartPins()
    {
        if (_config.Start.PinsSeeded)
        {
            return;
        }
        if (_config.Start.Pins.Count == 0)
        {
            _config.Start.Pins = _config.Dock.Pins
                .Where(p => !string.IsNullOrWhiteSpace(p.Target))
                .Select(p => new StartPin
                {
                    Id = p.Id,
                    Name = p.Name,
                    Target = p.Target,
                    Kind = p.Kind,
                    IconPath = p.IconPath
                })
                .ToList();
        }
        _config.Start.PinsSeeded = true;
        SaveConfig();
    }

    private void EnsureTray()
    {
        if (_tray is not null)
        {
            return;
        }
        _tray = new TrayIcon();
        _tray.LeftDoubleClick += () => _ = ToggleLaunchpadAsync();
        _tray.LaunchpadHotkey += () => _ = ToggleLaunchpadAsync();
        _tray.StartHotkey += () => _ = ToggleStartAsync();
        _tray.RightClick += () =>
        {
            var menu = _tray.BuildMenu(CurrentPalette(), ExecuteMenuCommand);
            _tray.ShowMenu(menu);
        };
        RegisterHotkeys();
        _tray.Show("Teshii ShellHost");
    }

    private void RegisterHotkeys()
    {
        if (_tray is null)
        {
            return;
        }
        (_hotkeyRegistered, _startHotkeyRegistered) = _tray.RegisterHotkeys(
            _config.Launchpad.Hotkey,
            _config.Start.Enabled ? _config.Start.Hotkey : null);
    }

    private void ExecuteMenuCommand(string command)
    {
        switch (command)
        {
            case "launchpad":
                _ = ToggleLaunchpadAsync();
                break;
            case "start":
                _ = ToggleStartAsync();
                break;
            case "studio":
                OpenStudio();
                break;
            case "toggle-media":
                _config.NowPlaying.Enabled = !_config.NowPlaying.Enabled;
                ApplyConfig();
                SaveConfig();
                break;
            case "toggle-spectrum":
                _config.Spectrum.Enabled = !_config.Spectrum.Enabled;
                ApplyConfig();
                SaveConfig();
                break;
            case "quit":
                Shutdown();
                break;
        }
    }

    private ShellPalette CurrentPalette()
    {
        return ShellPalette.Resolve(_config.Theme, _config.Palette);
    }

    private void ApplyConfig()
    {
        _config.Normalize();
        ApplyShellMode();
        var overlaysEnabled = _config.ShellMode != "native";
        var palette = CurrentPalette();
        _spectrum.Configure(_config.Spectrum.Bars, _config.Spectrum.Sensitivity, _config.Spectrum.Smoothing);

        if (overlaysEnabled && _config.NowPlaying.Enabled)
        {
            if (_nowPlaying is null)
            {
                _nowPlaying = new NowPlayingWindow(_media) { Owner = null };
                _nowPlaying.Moved += (_, point) =>
                {
                    _config.NowPlaying.X = Math.Round(point.X);
                    _config.NowPlaying.Y = Math.Round(point.Y);
                    SaveConfig();
                };
                _nowPlaying.CommandRequested += OnWindowCommand;
            }
            _nowPlaying.ApplyLayout(_config.NowPlaying, palette);
            _nowPlaying.Show();
            _nowPlaying.UpdateContent();
        }
        else
        {
            _nowPlaying?.Hide();
        }

        if (overlaysEnabled && _config.Spectrum.Enabled)
        {
            if (_spectrumWindow is null)
            {
                _spectrumWindow = new SpectrumWindow(_spectrum);
                _spectrumWindow.Moved += (_, point) =>
                {
                    _config.Spectrum.X = Math.Round(point.X);
                    _config.Spectrum.Y = Math.Round(point.Y);
                    SaveConfig();
                };
                _spectrumWindow.CommandRequested += OnWindowCommand;
            }
            _spectrumWindow.ApplyLayout(_config.Spectrum, palette);
            _spectrumWindow.Show();
            if (!_spectrum.Active)
            {
                _spectrum.Start();
            }
        }
        else
        {
            _spectrumWindow?.Hide();
            _spectrum.Stop();
        }

        if (overlaysEnabled && _config.Dock.Enabled)
        {
            if (_dock is null)
            {
                _dock = new DockWindow();
                _dock.CommandRequested += OnWindowCommand;
                _dock.ItemActivated += item => _ = LaunchDockItemAsync(item);
                _dock.PinRemoved += item => RemovePin(item.Id);
                if (_catalogLoaded)
                {
                    _ = RefreshDockCatalogAsync();
                }
            }
            _dock.SetPins(_config.Dock.Pins);
            _dock.ApplyLayout(_config.Dock, palette);
        }
        else
        {
            _dock?.Hide();
        }

        if (overlaysEnabled && _config.TopBar.Enabled)
        {
            if (_topBar is null)
            {
                _topBar = new TopBarWindow(_media);
                _topBar.CommandRequested += OnWindowCommand;
            }
            _topBar.ApplyLayout(_config.TopBar, palette);
        }
        else
        {
            _topBar?.Hide();
        }

        if (_launchpad is not null)
        {
            _launchpad.ApplyLayout(_config.Launchpad, palette);
        }

        if (overlaysEnabled && _config.Start.Enabled)
        {
            if (_startMenu is null)
            {
                _startMenu = new StartMenuWindow();
                _startMenu.PinsChanged += pins =>
                {
                    _config.Start.Pins = pins.ToList();
                    _config.Start.Normalize();
                    SaveConfig();
                };
            }
            _startMenu.ApplyLayout(_config.Start, palette);
            if (_catalogApps.Count > 0)
            {
                _startMenu.SetCatalog(_catalogApps);
            }
        }
        else
        {
            _startMenu?.HideStart();
        }
    }

    private async Task RefreshDockCatalogAsync()
    {
        try
        {
            var snapshot = await _catalogSource.LoadAsync(CancellationToken.None);
            _catalogLoaded = true;
            _dock?.SetCatalog(snapshot.Apps);
            _startMenu?.SetCatalog(snapshot.Apps);
        }
        catch
        {
            // The dock keeps its file icons; the catalog is only an enhancement.
        }
    }

    private void OnWindowCommand(string command)
    {
        switch (command)
        {
            case "launchpad":
                _ = ToggleLaunchpadAsync();
                break;
            case "start":
                _ = ToggleStartAsync();
                break;
            case "studio":
                OpenStudio();
                break;
            case "quit":
                Shutdown();
                break;
        }
    }

    private async Task<bool> ToggleLaunchpadAsync()
    {
        if (_config.ShellMode == "native" || !_config.Launchpad.Enabled)
        {
            return false;
        }
        if (_launchpad is null)
        {
            _launchpad = new LaunchpadWindow();
            _launchpad.ApplyLayout(_config.Launchpad, CurrentPalette());
        }
        await _launchpad.ShowLaunchpadAsync();
        return _launchpad.IsVisible;
    }

    private async Task<bool> ToggleStartAsync()
    {
        if (_config.ShellMode == "native" || !_config.Start.Enabled)
        {
            return false;
        }
        if (_startMenu is null)
        {
            _startMenu = new StartMenuWindow();
            _startMenu.PinsChanged += pins =>
            {
                _config.Start.Pins = pins.ToList();
                _config.Start.Normalize();
                SaveConfig();
            };
            _startMenu.ApplyLayout(_config.Start, ShellPalette.For(_config.Theme));
            if (_catalogApps.Count > 0)
            {
                _startMenu.SetCatalog(_catalogApps);
            }
        }
        await _startMenu.ShowStartAsync();
        return _startMenu.IsVisible;
    }

    public void SaveConfig()
    {
        try
        {
            _config.Save(_configPath);
        }
        catch (Exception ex)
        {
            _tray?.SetTip("Teshii ShellHost · config save failed");
            _tray?.Notify("Teshii ShellHost", "Could not save shell-host.json: " + ex.Message);
        }
    }

    /// <summary>
    /// Custom desktop mode auto-hides the native taskbar through the supported
    /// AppBar state API. Enhanced and native modes never touch the user's
    /// taskbar, and a taskbar hidden by Teshii is restored on mode change or
    /// shutdown.
    /// </summary>
    private void ApplyShellMode()
    {
        var shouldHide = _config.ShellMode == "custom" && _config.HideNativeTaskbar;
        if (shouldHide == _nativeTaskbarHiddenByUs)
        {
            return;
        }
        if (shouldHide)
        {
            // Remember the user's own taskbar preference so leaving custom mode
            // never overwrites it with a hard-coded default.
            _nativeTaskbarRestoreAutoHide = NativeTaskbarService.GetAutoHide();
        }
        if (NativeTaskbarService.SetAutoHide(shouldHide ? true : _nativeTaskbarRestoreAutoHide, out var error))
        {
            _nativeTaskbarHiddenByUs = shouldHide;
        }
        else
        {
            _tray?.Notify("Teshii Shell", error ?? "The Windows taskbar could not be changed.");
        }
    }

    public async Task<IpcResponse> HandleAsync(IpcRequest request)
    {
        var command = request.Command.Trim().ToLowerInvariant();
        try
        {
            switch (command)
            {
                case "ping":
                    return IpcResponse.Success(request.Id, new { pong = true, pid = Environment.ProcessId });
                case "status":
                    return await OnUiAsync(request.Id, () => IpcResponse.Success(request.Id, BuildStatus()));
                case "activate":
                    return await OnUiAsync(request.Id, () =>
                    {
                        ApplyConfig();
                        return IpcResponse.Success(request.Id, BuildStatus());
                    });
                case "config.path":
                    return IpcResponse.Success(request.Id, new { path = _configPath });
                case "config.reload":
                    return await OnUiAsync(request.Id, ReloadConfig);
                case "config.save":
                    return await OnUiAsync(request.Id, () =>
                    {
                        SaveConfig();
                        return IpcResponse.Success(request.Id, new { path = _configPath });
                    });
                case "config.get":
                    return await OnUiAsync(request.Id, () => IpcResponse.Success(request.Id, new
                    {
                        path = _configPath,
                        config = _config
                    }));
                case "theme.set":
                    return await OnUiAsync(request.Id, () =>
                    {
                        var theme = request.GetString("theme");
                        if (string.IsNullOrWhiteSpace(theme))
                        {
                            return IpcResponse.Failure(request.Id, "A theme name is required.");
                        }
                        _config.Theme = theme;
                        _config.Palette = request.TryGet("palette", out var paletteElement) &&
                                           paletteElement.ValueKind != JsonValueKind.Null
                            ? JsonSerializer.Deserialize<PaletteConfig>(paletteElement.GetRawText(), Json.Options) ?? new PaletteConfig()
                            : new PaletteConfig();
                        ApplyConfig();
                        SaveConfig();
                        return IpcResponse.Success(request.Id, new { theme = _config.Theme, palette = _config.Palette });
                    });
                case "config.patch":
                    return await OnUiAsync(request.Id, () => PatchConfig(request));
                case "catalog.search":
                    return await CatalogSearchAsync(request);
                case "shell.mode":
                    return await OnUiAsync(request.Id, () =>
                    {
                        _config.ShellMode = ShellConfig.NormalizeShellMode(request.GetString("mode", _config.ShellMode));
                        if (request.TryGet("hideNativeTaskbar", out var hide))
                        {
                            _config.HideNativeTaskbar = ReadBool(hide, _config.HideNativeTaskbar);
                        }
                        _config.Normalize();
                        ApplyConfig();
                        SaveConfig();
                        return IpcResponse.Success(request.Id, new
                        {
                            shellMode = _config.ShellMode,
                            hideNativeTaskbar = _config.HideNativeTaskbar,
                            nativeTaskbar = NativeTaskbarService.Snapshot(),
                            visibility = VisibilityState()
                        });
                    });
                case "taskbar.autohide":
                    var autoHide = request.GetBool("enabled", NativeTaskbarService.GetAutoHide());
                    return NativeTaskbarService.SetAutoHide(autoHide, out var autoHideError)
                        ? IpcResponse.Success(request.Id, NativeTaskbarService.Snapshot())
                        : IpcResponse.Failure(request.Id, autoHideError ?? "The taskbar auto-hide state could not be changed.");
                case "taskbar.state":
                    return IpcResponse.Success(request.Id, NativeTaskbarService.Snapshot());
                case "widgets.set":
                    return await OnUiAsync(request.Id, () => SetWidgets(request));
                case "widgets.get":
                    return await OnUiAsync(request.Id, () => IpcResponse.Success(request.Id, new
                    {
                        nowPlaying = _config.NowPlaying,
                        spectrum = _config.Spectrum,
                        dock = _config.Dock,
                        topBar = _config.TopBar,
                        launchpad = _config.Launchpad,
                        start = _config.Start,
                        visibility = VisibilityState()
                    }));
                case "media.status":
                    return IpcResponse.Success(request.Id, await MediaSnapshotAsync(refresh: false));
                case "media.refresh":
                    return IpcResponse.Success(request.Id, await MediaSnapshotAsync(refresh: true));
                case "media.sessions":
                    return IpcResponse.Success(request.Id, new { sessions = _media.Sessions });
                case "media.command":
                    return await MediaCommandAsync(request);
                case "media.pin":
                    return IpcResponse.Success(request.Id, await MediaPinAsync(request));
                case "spectrum.status":
                    return IpcResponse.Success(request.Id, _spectrum.Snapshot);
                case "spectrum.start":
                    return await OnUiAsync(request.Id, () =>
                    {
                        var started = _spectrum.Start();
                        return started
                            ? IpcResponse.Success(request.Id, _spectrum.Snapshot)
                            : IpcResponse.Failure(request.Id, "Audio capture could not start.", _spectrum.Snapshot.Error);
                    });
                case "spectrum.stop":
                    return await OnUiAsync(request.Id, () =>
                    {
                        _spectrum.Stop();
                        return IpcResponse.Success(request.Id, _spectrum.Snapshot);
                    });
                case "spectrum.test_tone":
                    return await OnUiAsync(request.Id, () =>
                    {
                        _spectrum.StartTestTone(request.GetDouble("seconds", 4));
                        return IpcResponse.Success(request.Id, new { started = true, seconds = request.GetDouble("seconds", 4) });
                    });
                case "launchpad.toggle":
                    return await OnUiAsync(request.Id, async () =>
                    {
                        var visible = await ToggleLaunchpadAsync();
                        return IpcResponse.Success(request.Id, new { visible });
                    });
                case "start.toggle":
                    return await OnUiAsync(request.Id, async () =>
                    {
                        var visible = await ToggleStartAsync();
                        return IpcResponse.Success(request.Id, new { visible });
                    });
                case "start.show":
                    return await OnUiAsync(request.Id, async () =>
                    {
                        if (_config.ShellMode == "native")
                        {
                            return IpcResponse.Failure(request.Id,
                                "Teshii Start is disabled in Native mode. Switch to Enhanced Native or Custom Desktop first.");
                        }
                        if (_startMenu is null || !_startMenu.IsVisible)
                        {
                            await ToggleStartAsync();
                        }
                        return IpcResponse.Success(request.Id, new { visible = _startMenu?.IsVisible ?? false });
                    });
                case "start.hide":
                    return await OnUiAsync(request.Id, () =>
                    {
                        _startMenu?.HideStart();
                        return IpcResponse.Success(request.Id, new { visible = false });
                    });
                case "start.pins":
                    return IpcResponse.Success(request.Id, new { pins = _config.Start.Pins, seeded = _config.Start.PinsSeeded });
                case "start.pin":
                    return await OnUiAsync(request.Id, () => AddStartPin(request));
                case "start.unpin":
                    return await OnUiAsync(request.Id, () => RemoveStartPin(request));
                case "start.launch":
                    return await StartLaunchAsync(request);
                case "launchpad.hide":
                    return await OnUiAsync(request.Id, () =>
                    {
                        _launchpad?.HideLaunchpad();
                        return IpcResponse.Success(request.Id);
                    });
                case "open":
                    return await OnUiAsync(request.Id, () => OpenTarget(request));
                case "dock.pin":
                    return await OnUiAsync(request.Id, () => AddPin(request));
                case "dock.unpin":
                    return await OnUiAsync(request.Id, () => RemovePin(request.GetString("id"), request.Id));
                case "dock.refresh":
                    _ = RefreshDockCatalogAsync();
                    _dock?.SetPins(_config.Dock.Pins);
                    return IpcResponse.Success(request.Id);
                case "dock.items":
                    return await OnUiAsync(request.Id, () => IpcResponse.Success(request.Id,
                        _dock?.Snapshot() ?? new { layout = _config.Dock.Layout, position = _config.Dock.Position, visible = false, itemCount = 0, items = Array.Empty<object>() }));
                case "quit":
                    return await OnUiAsync(request.Id, () =>
                    {
                        var response = IpcResponse.Success(request.Id, new { quitting = true });
                        _ = _dispatcher.BeginInvoke(new Action(Shutdown));
                        return response;
                    });
                default:
                    return IpcResponse.Failure(request.Id, "Unknown command: " + request.Command);
            }
        }
        catch (Exception ex)
        {
            return IpcResponse.Failure(request.Id, "Command failed.", ex.ToString());
        }
    }

    private IpcResponse ReloadConfig()
    {
        var loaded = ShellConfig.Load(_configPath);
        _config = loaded;
        ApplyConfig();
        RegisterHotkeys();
        return IpcResponse.Success("", new
        {
            theme = _config.Theme,
            warning = _config.LoadWarning,
            visibility = VisibilityState()
        });
    }

    private IpcResponse PatchConfig(IpcRequest request)
    {
        if (!request.TryGet("patch", out var patch) || patch.ValueKind != JsonValueKind.Object)
        {
            return IpcResponse.Failure(request.Id, "A configuration patch object is required.");
        }

        var current = JsonSerializer.SerializeToNode(_config, Json.Options)?.AsObject();
        var incoming = JsonNode.Parse(patch.GetRawText())?.AsObject();
        if (current is null || incoming is null)
        {
            return IpcResponse.Failure(request.Id, "The configuration patch could not be parsed.");
        }

        MergeJson(current, incoming);
        var updated = current.Deserialize<ShellConfig>(Json.Options);
        if (updated is null)
        {
            return IpcResponse.Failure(request.Id, "The configuration patch produced an empty configuration.");
        }

        updated.Normalize();
        _config = updated;
        RegisterHotkeys();
        ApplyConfig();
        SaveConfig();
        return IpcResponse.Success(request.Id, new
        {
            theme = _config.Theme,
            palette = _config.Palette,
            nowPlaying = _config.NowPlaying,
            spectrum = _config.Spectrum,
            dock = _config.Dock,
            topBar = _config.TopBar,
            launchpad = _config.Launchpad,
            start = _config.Start,
            visibility = VisibilityState(),
            path = _configPath
        });
    }

    private static void MergeJson(JsonObject target, JsonObject incoming)
    {
        foreach (var pair in incoming)
        {
            if (pair.Value is JsonObject incomingObject &&
                target[pair.Key] is JsonObject targetObject)
            {
                MergeJson(targetObject, incomingObject);
                continue;
            }
            target[pair.Key] = pair.Value?.DeepClone();
        }
    }

    private IpcResponse SetWidgets(IpcRequest request)
    {
        if (request.TryGet("nowPlaying", out var nowPlaying))
        {
            _config.NowPlaying.Enabled = ReadBool(nowPlaying, _config.NowPlaying.Enabled);
        }
        if (request.TryGet("spectrum", out var spectrum))
        {
            _config.Spectrum.Enabled = ReadBool(spectrum, _config.Spectrum.Enabled);
        }
        if (request.TryGet("dock", out var dock))
        {
            _config.Dock.Enabled = ReadBool(dock, _config.Dock.Enabled);
        }
        if (request.TryGet("topBar", out var topBar))
        {
            _config.TopBar.Enabled = ReadBool(topBar, _config.TopBar.Enabled);
        }
        if (request.TryGet("launchpad", out var launchpad))
        {
            _config.Launchpad.Enabled = ReadBool(launchpad, _config.Launchpad.Enabled);
        }
        ApplyConfig();
        SaveConfig();
        return IpcResponse.Success(request.Id, new
        {
            nowPlaying = _config.NowPlaying.Enabled,
            spectrum = _config.Spectrum.Enabled,
            dock = _config.Dock.Enabled,
            topBar = _config.TopBar.Enabled,
            launchpad = _config.Launchpad.Enabled,
            visibility = VisibilityState()
        });
    }

    private IpcResponse AddPin(IpcRequest request)
    {
        var target = request.GetString("target");
        if (string.IsNullOrWhiteSpace(target))
        {
            return IpcResponse.Failure(request.Id, "A pin target is required.");
        }
        var id = request.GetString("id");
        if (string.IsNullOrWhiteSpace(id))
        {
            id = target;
        }
        var pin = _config.Dock.Pins.FirstOrDefault(p =>
            string.Equals(p.Id, id, StringComparison.OrdinalIgnoreCase));
        if (pin is null)
        {
            pin = new DockPin { Id = id, Target = target };
            _config.Dock.Pins.Add(pin);
        }
        pin.Name = request.GetString("name", pin.Name);
        pin.Kind = request.GetString("kind", string.IsNullOrWhiteSpace(pin.Kind) ? "shortcut" : pin.Kind);
        var icon = request.GetString("iconPath");
        if (!string.IsNullOrWhiteSpace(icon))
        {
            pin.IconPath = icon;
        }
        _config.Dock.Normalize();
        _dock?.SetPins(_config.Dock.Pins);
        SaveConfig();
        return IpcResponse.Success(request.Id, pin);
    }

    private IpcResponse RemovePin(string id, string requestId = "")
    {
        if (string.IsNullOrWhiteSpace(id))
        {
            return IpcResponse.Failure(requestId, "A pin id is required.");
        }
        var removed = _config.Dock.Pins.RemoveAll(p =>
            string.Equals(p.Id, id, StringComparison.OrdinalIgnoreCase));
        if (removed > 0)
        {
            _dock?.SetPins(_config.Dock.Pins);
            SaveConfig();
        }
        return IpcResponse.Success(requestId, new { removed });
    }

    private IpcResponse AddStartPin(IpcRequest request)
    {
        var target = request.GetString("target");
        if (string.IsNullOrWhiteSpace(target))
        {
            return IpcResponse.Failure(request.Id, "A Start pin target is required.");
        }
        var id = request.GetString("id");
        if (string.IsNullOrWhiteSpace(id))
        {
            id = target;
        }
        var pin = _config.Start.Pins.FirstOrDefault(p =>
            string.Equals(p.Id, id, StringComparison.OrdinalIgnoreCase) ||
            string.Equals(p.Target, target, StringComparison.OrdinalIgnoreCase));
        if (pin is null)
        {
            pin = new StartPin { Id = id, Target = target };
            _config.Start.Pins.Add(pin);
        }
        pin.Name = request.GetString("name", string.IsNullOrWhiteSpace(pin.Name) ? "Application" : pin.Name);
        pin.Kind = request.GetString("kind", string.IsNullOrWhiteSpace(pin.Kind) ? "shortcut" : pin.Kind);
        var icon = request.GetString("iconPath");
        if (!string.IsNullOrWhiteSpace(icon))
        {
            pin.IconPath = icon;
        }
        _config.Start.Normalize();
        RefreshStartLayout();
        SaveConfig();
        return IpcResponse.Success(request.Id, new { pins = _config.Start.Pins, pin });
    }

    private IpcResponse RemoveStartPin(IpcRequest request)
    {
        var id = request.GetString("id");
        var target = request.GetString("target");
        if (string.IsNullOrWhiteSpace(id) && string.IsNullOrWhiteSpace(target))
        {
            return IpcResponse.Failure(request.Id, "A Start pin id or target is required.");
        }
        var removed = _config.Start.Pins.RemoveAll(p =>
            (!string.IsNullOrWhiteSpace(id) && string.Equals(p.Id, id, StringComparison.OrdinalIgnoreCase)) ||
            (!string.IsNullOrWhiteSpace(target) && string.Equals(p.Target, target, StringComparison.OrdinalIgnoreCase)));
        if (removed > 0)
        {
            RefreshStartLayout();
            SaveConfig();
        }
        return IpcResponse.Success(request.Id, new { removed, pins = _config.Start.Pins });
    }

    private void RefreshStartLayout()
    {
        _startMenu?.ApplyLayout(_config.Start, ShellPalette.For(_config.Theme));
    }

    private async Task<IpcResponse> CatalogSearchAsync(IpcRequest request)
    {
        if (_catalogApps.Count == 0)
        {
            try
            {
                var snapshot = await _catalogSource.LoadAsync(CancellationToken.None).ConfigureAwait(false);
                _catalogApps = snapshot.Apps;
                _catalogLoaded = true;
                _dock?.SetCatalog(snapshot.Apps);
                _startMenu?.SetCatalog(snapshot.Apps);
            }
            catch (Exception ex)
            {
                return IpcResponse.Failure(request.Id, "The installed application catalog could not be read.", ex.Message);
            }
        }
        var query = request.GetString("query", "").Trim();
        var limit = 60;
        if (request.TryGet("limit", out var limitNode) && limitNode.TryGetInt32(out var parsed))
        {
            limit = Math.Clamp(parsed, 1, 200);
        }
        var matches = string.IsNullOrWhiteSpace(query)
            ? _catalogApps
            : _catalogApps.Where(a =>
                a.DisplayName.Contains(query, StringComparison.CurrentCultureIgnoreCase) ||
                (a.Category?.Contains(query, StringComparison.CurrentCultureIgnoreCase) ?? false));
        var ordered = matches
            .OrderBy(a => a.DisplayName, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();
        return IpcResponse.Success(request.Id, new
        {
            query,
            total = ordered.Length,
            apps = ordered.Take(limit).Select(a => new
            {
                a.Id,
                a.DisplayName,
                launchKind = a.LaunchKind.ToString().ToLowerInvariant(),
                a.LaunchTarget,
                a.IconSource,
                a.Category
            })
        });
    }

    private async Task<IpcResponse> StartLaunchAsync(IpcRequest request)
    {
        var target = request.GetString("target");
        var name = request.GetString("name");
        if (string.IsNullOrWhiteSpace(target) && string.IsNullOrWhiteSpace(name))
        {
            return IpcResponse.Failure(request.Id, "A Start launch name or target is required.");
        }
        if (_catalogApps.Count == 0)
        {
            var snapshot = await _catalogSource.LoadAsync(CancellationToken.None).ConfigureAwait(false);
            _catalogApps = snapshot.Apps;
            _catalogLoaded = true;
        }
        AppEntry? app = null;
        if (!string.IsNullOrWhiteSpace(target))
        {
            app = _catalogApps.FirstOrDefault(a =>
                string.Equals(a.LaunchTarget, target, StringComparison.OrdinalIgnoreCase) ||
                string.Equals(a.Id, target, StringComparison.OrdinalIgnoreCase));
        }
        if (app is null && !string.IsNullOrWhiteSpace(name))
        {
            app = _catalogApps.FirstOrDefault(a =>
                       string.Equals(a.DisplayName, name, StringComparison.CurrentCultureIgnoreCase)) ??
                   _catalogApps.FirstOrDefault(a =>
                       a.DisplayName.Contains(name, StringComparison.CurrentCultureIgnoreCase));
        }
        if (app is null)
        {
            return IpcResponse.Failure(request.Id,
                "No installed application matched the Start launch request.",
                "name=" + name + " target=" + target);
        }
        var outcome = await _launcher.LaunchAsync(app, CancellationToken.None).ConfigureAwait(false);
        return outcome.Success
            ? IpcResponse.Success(request.Id, new
            {
                launched = true,
                app = new { app.Id, app.DisplayName, app.LaunchKind, app.LaunchTarget },
                detail = outcome.Detail
            })
            : IpcResponse.Failure(request.Id, outcome.Error ?? "The application could not be started.");
    }

    private IpcResponse OpenTarget(IpcRequest request)
    {
        var target = request.GetString("target").ToLowerInvariant();
        switch (target)
        {
            case "launchpad":
                _ = ToggleLaunchpadAsync();
                return IpcResponse.Success(request.Id);
            case "start":
                _ = ToggleStartAsync();
                return IpcResponse.Success(request.Id);
            case "studio":
            case "settings":
                var ok = OpenStudio();
                return ok
                    ? IpcResponse.Success(request.Id)
                    : IpcResponse.Failure(request.Id, "Teshii Studio executable was not found.");
            case "config":
                Process.Start(new ProcessStartInfo
                {
                    FileName = "explorer.exe",
                    Arguments = "/select,\"" + _configPath + "\"",
                    UseShellExecute = true
                });
                return IpcResponse.Success(request.Id);
            default:
                return IpcResponse.Failure(request.Id, "Unknown open target: " + target);
        }
    }

    private async Task<object> MediaSnapshotAsync(bool refresh)
    {
        if (refresh)
        {
            await _media.RefreshAsync();
        }
        return _media.Snapshot;
    }

    private async Task<IpcResponse> MediaCommandAsync(IpcRequest request)
    {
        var command = request.GetString("command", "playpause");
        long? seekTicks = request.TryGet("seekTicks", out _)
            ? request.GetLong("seekTicks")
            : null;
        var result = await _media.ExecuteAsync(command, seekTicks);
        return result.Ok
            ? IpcResponse.Success(request.Id, result.Snapshot, new List<string> { result.Error }.Where(e => !string.IsNullOrWhiteSpace(e)).ToList())
            : IpcResponse.Failure(request.Id, result.Error, null);
    }

    private Task<object> MediaPinAsync(IpcRequest request)
    {
        var appId = request.GetString("appId");
        _media.Pin(string.IsNullOrWhiteSpace(appId) ? null : appId);
        return Task.FromResult<object>(new { pinned = appId });
    }

    private async Task<bool> LaunchDockItemAsync(DockItem item)
    {
        try
        {
            if (string.IsNullOrWhiteSpace(item.Target))
            {
                return false;
            }
            var kind = item.Kind.ToLowerInvariant() switch
            {
                "packaged" => AppLaunchKind.Packaged,
                "url" => AppLaunchKind.Url,
                "applicationreference" or "appref" => AppLaunchKind.ApplicationReference,
                _ => AppLaunchKind.Shortcut
            };
            var entry = new AppEntry
            {
                Id = item.Id,
                DisplayName = item.Name,
                LaunchKind = kind,
                LaunchTarget = item.Target,
                IconSource = item.IconPath
            };
            var outcome = await _launcher.LaunchAsync(entry, CancellationToken.None);
            if (!outcome.Success)
            {
                _tray?.Notify("Teshii Dock", outcome.Error ?? "The application could not be started.");
            }
            return outcome.Success;
        }
        catch (Exception ex)
        {
            _tray?.Notify("Teshii Dock", ex.Message);
            return false;
        }
    }

    private bool OpenStudio()
    {
        try
        {
            var existing = Process.GetProcessesByName("Teshii Studio")
                .FirstOrDefault(p => p.MainWindowHandle != IntPtr.Zero);
            if (existing is not null)
            {
                NativeMethods.ShowWindow(existing.MainWindowHandle, 9);
                NativeMethods.SetForegroundWindow(existing.MainWindowHandle);
                return true;
            }
            var path = FindStudioExecutable();
            if (path is null)
            {
                return false;
            }
            Process.Start(new ProcessStartInfo
            {
                FileName = path,
                WorkingDirectory = Path.GetDirectoryName(path) ?? "",
                UseShellExecute = true
            });
            return true;
        }
        catch
        {
            return false;
        }
    }

    private static string? FindStudioExecutable()
    {
        var candidates = new List<string?>
        {
            Environment.GetEnvironmentVariable("TESHII_STUDIO_EXE"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs", "Teshii Studio", "Teshii Studio.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                "Teshii Studio", "Teshii Studio.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                "Teshii", "studio", "src-tauri", "target", "release", "Teshii Studio.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                "Teshii", "studio", "src-tauri", "target", "debug", "Teshii Studio.exe")
        };
        return candidates.FirstOrDefault(p =>
            !string.IsNullOrWhiteSpace(p) && File.Exists(p));
    }

    private void Shutdown()
    {
        if (_disposed)
        {
            return;
        }
        SaveConfig();
        Dispose();
        _application.Shutdown();
    }

    private object BuildStatus()
    {
        return new
        {
            version = typeof(ShellController).Assembly.GetName().Version?.ToString() ?? "1.0.0",
            pid = Environment.ProcessId,
            startedAt = _startedAt,
            configPath = _configPath,
            configLoadWarning = _config.LoadWarning,
            theme = _config.Theme,
            palette = _config.Palette,
            shellMode = _config.ShellMode,
            hideNativeTaskbar = _config.HideNativeTaskbar,
            nativeTaskbar = NativeTaskbarService.Snapshot(),
            hotkeyRegistered = _hotkeyRegistered,
            startHotkeyRegistered = _startHotkeyRegistered,
            launchpadHotkey = _config.Launchpad.Hotkey,
            startHotkey = _config.Start.Hotkey,
            messageWindow = _tray?.Handle.ToInt64() ?? 0,
            visibility = VisibilityState(),
            media = _media.Snapshot,
            spectrum = _spectrum.Snapshot,
            catalogLoaded = _catalogLoaded
        };
    }

    private object VisibilityState()
    {
        return new
        {
            nowPlaying = _nowPlaying?.IsVisible ?? false,
            spectrum = _spectrumWindow?.IsVisible ?? false,
            dock = _dock?.IsVisible ?? false,
            topBar = _topBar?.IsVisible ?? false,
            launchpad = _launchpad?.IsVisible ?? false,
            start = _startMenu?.IsVisible ?? false,
            spectrumActive = _spectrum.Active
        };
    }

    private Task<IpcResponse> OnUiAsync(string id, Func<IpcResponse> action)
    {
        return _dispatcher.InvokeAsync(action).Task;
    }

    private Task<IpcResponse> OnUiAsync(string id, Func<Task<IpcResponse>> action)
    {
        return _dispatcher.InvokeAsync(action).Task.Unwrap();
    }

    private static bool ReadBool(JsonElement element, bool fallback)
    {
        return element.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            JsonValueKind.String => bool.TryParse(element.GetString(), out var parsed) ? parsed : fallback,
            _ => fallback
        };
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }
        _disposed = true;
        if (_nativeTaskbarHiddenByUs)
        {
            NativeTaskbarService.SetAutoHide(_nativeTaskbarRestoreAutoHide, out _);
            _nativeTaskbarHiddenByUs = false;
        }
        _ipc?.Dispose();
        _tray?.Dispose();
        _spectrum.Dispose();
        _media.Dispose();
        _nowPlaying?.Close();
        _spectrumWindow?.Close();
        _dock?.Close();
        _topBar?.Close();
        _launchpad?.Close();
        _startMenu?.Close();
    }
}
