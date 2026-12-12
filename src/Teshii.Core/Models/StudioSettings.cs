namespace Teshii.Core.Models;

public sealed class StudioSettings
{
    public int SchemaVersion { get; set; } = 1;
    public string ThemeId { get; set; } = "teshiisan-crimson";
    public StartMenuSettings StartMenu { get; set; } = new();
    public string? LibraryRoot { get; set; }
    public bool ConfirmThemeApply { get; set; } = true;

    /// <summary>
    /// Clamps values into supported ranges and replaces unknown theme IDs with
    /// the default. Returns a description of every adjustment for diagnostics.
    /// </summary>
    public IReadOnlyList<string> Normalize(IReadOnlyCollection<string> knownThemeIds)
    {
        var changes = new List<string>();

        if (SchemaVersion < 1)
        {
            SchemaVersion = 1;
            changes.Add("schemaVersion was reset to 1");
        }

        StartMenu ??= new StartMenuSettings();

        if (string.IsNullOrWhiteSpace(ThemeId) || !knownThemeIds.Contains(ThemeId))
        {
            ThemeId = "teshiisan-crimson";
            changes.Add("themeId was unknown and was reset to the default theme");
        }

        var width = Math.Clamp(StartMenu.Width, 420, 1100);
        if (Math.Abs(width - StartMenu.Width) > 0.01)
        {
            changes.Add("startMenu.width was clamped to " + width);
            StartMenu.Width = width;
        }

        var height = Math.Clamp(StartMenu.MaxHeight, 360, 1200);
        if (Math.Abs(height - StartMenu.MaxHeight) > 0.01)
        {
            changes.Add("startMenu.maxHeight was clamped to " + height);
            StartMenu.MaxHeight = height;
        }

        var itemHeight = Math.Clamp(StartMenu.ItemHeight, 38, 88);
        if (Math.Abs(itemHeight - StartMenu.ItemHeight) > 0.01)
        {
            changes.Add("startMenu.itemHeight was clamped to " + itemHeight);
            StartMenu.ItemHeight = itemHeight;
        }

        var opacity = Math.Clamp(StartMenu.Opacity, 0.55, 1.0);
        if (Math.Abs(opacity - StartMenu.Opacity) > 0.001)
        {
            changes.Add("startMenu.opacity was clamped to " + opacity);
            StartMenu.Opacity = opacity;
        }

        if (string.IsNullOrWhiteSpace(StartMenu.Hotkey))
        {
            StartMenu.Hotkey = "Ctrl+Alt+Space";
            changes.Add("startMenu.hotkey was empty and was reset");
        }

        if (!string.IsNullOrWhiteSpace(LibraryRoot))
        {
            try
            {
                LibraryRoot = Path.GetFullPath(LibraryRoot);
            }
            catch
            {
                LibraryRoot = null;
                changes.Add("libraryRoot was not a valid path and was cleared");
            }
        }

        return changes;
    }
}

public sealed class StartMenuSettings
{
    public double Width { get; set; } = 640;
    public double MaxHeight { get; set; } = 700;
    public double ItemHeight { get; set; } = 52;
    public double Opacity { get; set; } = 0.97;
    public bool ShowIcons { get; set; } = true;
    public bool ShowCategories { get; set; } = true;
    public bool SearchOnOpen { get; set; } = true;
    public bool ShowClock { get; set; } = true;
    public string Hotkey { get; set; } = "Ctrl+Alt+Space";
    public string? PinnedIds { get; set; }
}
