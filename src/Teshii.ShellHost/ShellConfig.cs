using System.Text.Json;
using System.Text.Json.Serialization;

namespace Teshii.ShellHost;

public sealed class ShellConfig
{
    public int SchemaVersion { get; set; } = 2;
    public string Theme { get; set; } = "Obsidian";
    public PaletteConfig Palette { get; set; } = new();
    public string ShellMode { get; set; } = "enhanced";
    public bool HideNativeTaskbar { get; set; }
    public bool StayOnTop { get; set; } = true;
    public bool PauseOnFullscreen { get; set; } = true;
    public WidgetConfig NowPlaying { get; set; } = new();
    public SpectrumConfig Spectrum { get; set; } = new();
    public DockConfig Dock { get; set; } = new();
    public TopBarConfig TopBar { get; set; } = new();
    public LaunchpadConfig Launchpad { get; set; } = new();
    public StartConfig Start { get; set; } = new();

    [JsonIgnore]
    public string? LoadWarning { get; private set; }

    public static string DefaultPath
    {
        get
        {
            var root = Environment.GetEnvironmentVariable("TESHII_ROOT");
            if (string.IsNullOrWhiteSpace(root))
            {
                var docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
                if (string.IsNullOrWhiteSpace(docs))
                {
                    docs = Path.Combine(
                        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
                        "Documents");
                }
                root = Path.Combine(docs, "Teshii");
            }
            return Path.Combine(root, "shell-host.json");
        }
    }

    public static ShellConfig Load(string? path = null)
    {
        path ??= DefaultPath;
        var config = new ShellConfig();
        if (!File.Exists(path))
        {
            return config;
        }

        try
        {
            var json = File.ReadAllText(path);
            var loaded = JsonSerializer.Deserialize<ShellConfig>(json, Json.Options);
            if (loaded is null)
            {
                config.LoadWarning = "shell-host.json was empty; defaults are in use.";
                return config;
            }
            loaded.Normalize();
            loaded.LoadWarning = null;
            return loaded;
        }
        catch (Exception ex) when (ex is IOException or JsonException or UnauthorizedAccessException)
        {
            config.LoadWarning = "shell-host.json could not be read: " + ex.Message;
            try
            {
                var corrupt = path + ".corrupt-" + DateTime.Now.ToString("yyyyMMdd-HHmmss");
                File.Copy(path, corrupt, overwrite: false);
            }
            catch
            {
                // Quarantine is best effort; the defaults still load.
            }
            return config;
        }
    }

    public void Normalize()
    {
        SchemaVersion = Math.Max(2, SchemaVersion);
        Theme = string.IsNullOrWhiteSpace(Theme) ? "Obsidian" : Theme.Trim();
        Palette ??= new PaletteConfig();
        ShellMode = NormalizeShellMode(ShellMode);
        NowPlaying ??= new WidgetConfig();
        Spectrum ??= new SpectrumConfig();
        Dock ??= new DockConfig();
        TopBar ??= new TopBarConfig();
        Launchpad ??= new LaunchpadConfig();
        Start ??= new StartConfig();
        NowPlaying.Normalize(120, 60, 720, 260);
        Spectrum.Normalize(120, 60, 900, 340);
        Dock.Normalize();
        TopBar.Normalize();
        Launchpad.Normalize();
        Start.Normalize();
        if (ShellMode != "custom")
        {
            HideNativeTaskbar = false;
        }
    }

    public static string NormalizeShellMode(string? mode)
    {
        return (mode ?? "").Trim().ToLowerInvariant() switch
        {
            "native" => "native",
            "custom" or "custom-desktop" or "customdesktop" => "custom",
            _ => "enhanced"
        };
    }

    public void Save(string? path = null)
    {
        path ??= DefaultPath;
        var directory = Path.GetDirectoryName(path);
        if (!string.IsNullOrWhiteSpace(directory))
        {
            Directory.CreateDirectory(directory);
        }
        var json = JsonSerializer.Serialize(this, Json.Options);
        var temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        File.WriteAllText(temp, json);
        try
        {
            if (File.Exists(path))
            {
                File.Replace(temp, path, path + ".bak", ignoreMetadataErrors: true);
            }
            else
            {
                File.Move(temp, path);
            }
        }
        finally
        {
            try
            {
                if (File.Exists(temp))
                {
                    File.Delete(temp);
                }
            }
            catch
            {
                // The atomic replace already succeeded or left the original file intact.
            }
        }
    }
}

/// <summary>
/// Optional per-channel overrides on top of a named shell theme. Studio writes
/// these when the user applies a Studio palette so the dock, Start, menu bar and
/// widgets follow the same colors as Rainmeter instead of keeping a stale theme.
/// Values accept #RRGGBB or #AARRGGBB; invalid values fall back to the theme.
/// </summary>
public sealed class PaletteConfig
{
    public string? Surface { get; set; }
    public string? SurfaceStrong { get; set; }
    public string? Text { get; set; }
    public string? Muted { get; set; }
    public string? Accent { get; set; }
    public string? Accent2 { get; set; }
    public string? Border { get; set; }
    public string? Shadow { get; set; }
    public bool? IsLight { get; set; }

    [JsonIgnore]
    public bool HasValues =>
        !string.IsNullOrWhiteSpace(Surface) ||
        !string.IsNullOrWhiteSpace(SurfaceStrong) ||
        !string.IsNullOrWhiteSpace(Text) ||
        !string.IsNullOrWhiteSpace(Muted) ||
        !string.IsNullOrWhiteSpace(Accent) ||
        !string.IsNullOrWhiteSpace(Accent2) ||
        !string.IsNullOrWhiteSpace(Border) ||
        !string.IsNullOrWhiteSpace(Shadow) ||
        IsLight.HasValue;

    public void Clear()
    {
        Surface = null;
        SurfaceStrong = null;
        Text = null;
        Muted = null;
        Accent = null;
        Accent2 = null;
        Border = null;
        Shadow = null;
        IsLight = null;
    }
}

public class WidgetConfig
{
    public bool Enabled { get; set; } = true;
    public double? X { get; set; }
    public double? Y { get; set; }
    public double Width { get; set; } = 360;
    public double Height { get; set; } = 96;
    public double Opacity { get; set; } = 0.82;
    public double Corner { get; set; } = 16;
    public bool ShowLabel { get; set; } = true;
    public bool ClickThrough { get; set; }
    public string? Accent { get; set; }

    public void Normalize(double minWidth, double minHeight, double maxWidth, double maxHeight)
    {
        Width = Math.Clamp(Width, minWidth, maxWidth);
        Height = Math.Clamp(Height, minHeight, maxHeight);
        Opacity = Math.Clamp(Opacity, 0.15, 1.0);
        Corner = Math.Clamp(Corner, 0, 48);
    }
}

public sealed class SpectrumConfig : WidgetConfig
{
    public SpectrumConfig()
    {
        Width = 380;
        Height = 124;
        ClickThrough = true;
        Enabled = false;
    }

    public int Bars { get; set; } = 32;
    public bool Mirror { get; set; } = true;
    public bool ShowPeaks { get; set; } = true;
    public double Sensitivity { get; set; } = 1.0;
    public double Smoothing { get; set; } = 0.55;

    public new void Normalize(double minWidth, double minHeight, double maxWidth, double maxHeight)
    {
        base.Normalize(minWidth, minHeight, maxWidth, maxHeight);
        Bars = Math.Clamp(Bars < 8 ? 32 : Bars, 8, 64);
        Sensitivity = Math.Clamp(Sensitivity <= 0 ? 1.0 : Sensitivity, 0.1, 3.0);
        Smoothing = Math.Clamp(Smoothing <= 0 ? 0.55 : Smoothing, 0.0, 0.95);
    }
}

public sealed class DockPin
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string Target { get; set; } = "";
    public string Kind { get; set; } = "shortcut";
    public string? IconPath { get; set; }
}

public sealed class DockConfig
{
    public bool Enabled { get; set; }
    public string Layout { get; set; } = "dock";
    public string Position { get; set; } = "bottom";
    public bool ShowClock { get; set; } = true;
    public double IconSize { get; set; } = 44;
    public double Gap { get; set; } = 10;
    public double Margin { get; set; } = 12;
    public double Padding { get; set; } = 10;
    public double Corner { get; set; } = 22;
    public double Opacity { get; set; } = 0.72;
    public bool AutoHide { get; set; }
    public bool Magnify { get; set; } = true;
    public double MaxScale { get; set; } = 1.55;
    public bool ShowLabels { get; set; } = true;
    public bool ReserveSpace { get; set; }
    public bool ShowRunning { get; set; } = true;
    public List<DockPin> Pins { get; set; } = new();

    public void Normalize()
    {
        Layout = string.Equals(Layout, "taskbar", StringComparison.OrdinalIgnoreCase) ? "taskbar" : "dock";
        Position = (Position ?? "bottom").Trim().ToLowerInvariant();
        if (Position is not ("bottom" or "top" or "left" or "right"))
        {
            Position = "bottom";
        }
        if (Layout == "taskbar")
        {
            Position = "bottom";
        }
        IconSize = Math.Clamp(IconSize <= 0 ? 44 : IconSize, 22, 96);
        Gap = Math.Clamp(Gap < 0 ? 10 : Gap, 0, 40);
        Margin = Math.Clamp(Margin < 0 ? 12 : Margin, 0, 96);
        Padding = Math.Clamp(Padding < 0 ? 10 : Padding, 0, 40);
        Corner = Math.Clamp(Corner, 0, 48);
        Opacity = Math.Clamp(Opacity, 0.15, 1.0);
        MaxScale = Math.Clamp(MaxScale <= 0 ? 1.55 : MaxScale, 1.0, 2.4);
        Pins ??= new List<DockPin>();
        foreach (var pin in Pins)
        {
            pin.Id = string.IsNullOrWhiteSpace(pin.Id) ? pin.Target : pin.Id;
            pin.Name = string.IsNullOrWhiteSpace(pin.Name) ? "Application" : pin.Name.Trim();
            pin.Kind = string.IsNullOrWhiteSpace(pin.Kind) ? "shortcut" : pin.Kind.Trim();
            pin.Target = pin.Target ?? "";
        }
    }
}

public sealed class TopBarConfig
{
    public bool Enabled { get; set; }
    public double Height { get; set; } = 30;
    public double Opacity { get; set; } = 0.66;
    public bool ReserveSpace { get; set; }
    public bool ShowClock { get; set; } = true;
    public bool ShowActiveApp { get; set; } = true;
    public bool ShowMedia { get; set; } = true;
    public bool ShowVolume { get; set; } = true;
    public bool ShowNetwork { get; set; } = true;
    public bool ShowBattery { get; set; } = true;
    public string? Accent { get; set; }

    public void Normalize()
    {
        Height = Math.Clamp(Height <= 0 ? 30 : Height, 22, 64);
        Opacity = Math.Clamp(Opacity, 0.15, 1.0);
    }
}

public sealed class LaunchpadConfig
{
    public bool Enabled { get; set; } = true;
    public string Layout { get; set; } = "grid";
    public double TileSize { get; set; } = 92;
    public double Opacity { get; set; } = 0.94;
    public bool ShowSearch { get; set; } = true;
    public string? Hotkey { get; set; } = "Ctrl+Alt+Space";

    public void Normalize()
    {
        Layout = string.Equals(Layout, "list", StringComparison.OrdinalIgnoreCase) ? "list" : "grid";
        TileSize = Math.Clamp(TileSize <= 0 ? 92 : TileSize, 64, 160);
        Opacity = Math.Clamp(Opacity, 0.4, 1.0);
    }
}

public sealed class StartPin
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string Target { get; set; } = "";
    public string Kind { get; set; } = "shortcut";
    public string? IconPath { get; set; }
}

public sealed class StartConfig
{
    public bool Enabled { get; set; } = true;
    public string Layout { get; set; } = "grid";
    public bool ShowPins { get; set; } = true;
    public bool ShowAllApps { get; set; } = true;
    public bool ShowSearch { get; set; } = true;
    public bool ShowClock { get; set; } = true;
    public double Width { get; set; } = 760;
    public double Height { get; set; } = 640;
    public double IconSize { get; set; } = 42;
    public double Opacity { get; set; } = 0.96;
    public double Corner { get; set; } = 22;
    public bool ShowLabels { get; set; } = true;
    public string? Hotkey { get; set; } = "Ctrl+Alt+Shift+S";
    public bool PinsSeeded { get; set; }
    public List<StartPin> Pins { get; set; } = new();

    public void Normalize()
    {
        Layout = (Layout ?? "grid").Trim().ToLowerInvariant() switch
        {
            "list" => "list",
            "compact" => "compact",
            _ => "grid"
        };
        Width = Math.Clamp(Width <= 0 ? 760 : Width, 420, 1400);
        Height = Math.Clamp(Height <= 0 ? 640 : Height, 360, 1100);
        IconSize = Math.Clamp(IconSize <= 0 ? 42 : IconSize, 24, 84);
        Opacity = Math.Clamp(Opacity, 0.4, 1.0);
        Corner = Math.Clamp(Corner, 0, 48);
        // The original build shipped Ctrl+Alt+S, which is already owned by other
        // Windows apps on real machines, so RegisterHotKey failed silently. Move
        // only that exact legacy default to the non-conflicting default gesture.
        if (string.Equals(Hotkey?.Trim(), "Ctrl+Alt+S", StringComparison.OrdinalIgnoreCase))
        {
            Hotkey = "Ctrl+Alt+Shift+S";
        }
        Pins ??= new List<StartPin>();
        foreach (var pin in Pins)
        {
            pin.Id = string.IsNullOrWhiteSpace(pin.Id) ? pin.Target : pin.Id;
            pin.Name = string.IsNullOrWhiteSpace(pin.Name) ? "Application" : pin.Name.Trim();
            pin.Kind = string.IsNullOrWhiteSpace(pin.Kind) ? "shortcut" : pin.Kind.Trim();
            pin.Target ??= "";
        }
    }
}

public static class Json
{
    public static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true,
        WriteIndented = true,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        Converters = { new JsonStringEnumConverter() }
    };
}
