using System.Windows.Media;
using Color = System.Windows.Media.Color;
using Freezable = System.Windows.Freezable;

namespace Teshii.ShellHost.Theming;

public sealed class ShellPalette
{
    public required string Name { get; init; }
    public required Color Surface { get; init; }
    public required Color SurfaceStrong { get; init; }
    public required Color Text { get; init; }
    public required Color Muted { get; init; }
    public required Color Accent { get; init; }
    public required Color Accent2 { get; init; }
    public required Color Border { get; init; }
    public required Color Shadow { get; init; }
    public bool IsLight { get; init; }

    public SolidColorBrush SurfaceBrush => Frozen(new SolidColorBrush(Surface));
    public SolidColorBrush SurfaceStrongBrush => Frozen(new SolidColorBrush(SurfaceStrong));
    public SolidColorBrush TextBrush => Frozen(new SolidColorBrush(Text));
    public SolidColorBrush MutedBrush => Frozen(new SolidColorBrush(Muted));
    public SolidColorBrush AccentBrush => Frozen(new SolidColorBrush(Accent));
    public SolidColorBrush BorderBrush => Frozen(new SolidColorBrush(Border));

    public LinearGradientBrush AccentGradient(double opacity = 1.0)
    {
        var brush = new LinearGradientBrush
        {
            StartPoint = new System.Windows.Point(0, 1),
            EndPoint = new System.Windows.Point(0, 0)
        };
        brush.GradientStops.Add(new GradientStop(WithAlpha(Accent, 0.35 * opacity), 0));
        brush.GradientStops.Add(new GradientStop(WithAlpha(Accent, 0.75 * opacity), 0.45));
        brush.GradientStops.Add(new GradientStop(WithAlpha(Accent2, opacity), 1));
        brush.Freeze();
        return brush;
    }

    public static Color WithAlpha(Color color, double alpha)
    {
        return Color.FromArgb((byte)Math.Clamp(Math.Round(alpha * 255), 0, 255), color.R, color.G, color.B);
    }

    /// <summary>
    /// Resolves the named theme with optional Studio palette overrides. This is
    /// the single entry point the shell controller uses so every window follows
    /// the same colors.
    /// </summary>
    public static ShellPalette Resolve(string? theme, PaletteConfig? overrides)
    {
        var palette = For(theme);
        if (overrides is null || !overrides.HasValues)
        {
            return palette;
        }
        return new ShellPalette
        {
            Name = palette.Name,
            Surface = Parse(overrides.Surface) ?? palette.Surface,
            SurfaceStrong = Parse(overrides.SurfaceStrong) ?? palette.SurfaceStrong,
            Text = Parse(overrides.Text) ?? palette.Text,
            Muted = Parse(overrides.Muted) ?? palette.Muted,
            Accent = Parse(overrides.Accent) ?? palette.Accent,
            Accent2 = Parse(overrides.Accent2) ?? palette.Accent2,
            Border = Parse(overrides.Border) ?? palette.Border,
            Shadow = Parse(overrides.Shadow) ?? palette.Shadow,
            IsLight = overrides.IsLight ?? palette.IsLight
        };
    }

    private static Color? Parse(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }
        try
        {
            var text = value.Trim();
            if (text.StartsWith("#", StringComparison.Ordinal) && text.Length is 7 or 9)
            {
                return (Color)ColorConverter.ConvertFromString(text);
            }
            var parts = text.Split(',');
            if (parts.Length is 3 or 4)
            {
                var alpha = parts.Length == 4 ? byte.Parse(parts[3].Trim()) : (byte)255;
                return Color.FromArgb(
                    alpha,
                    byte.Parse(parts[0].Trim()),
                    byte.Parse(parts[1].Trim()),
                    byte.Parse(parts[2].Trim()));
            }
        }
        catch (FormatException)
        {
        }
        catch (OverflowException)
        {
        }
        catch (NotSupportedException)
        {
        }
        return null;
    }

    public static ShellPalette For(string? theme)
    {
        return (theme ?? "").Trim().ToLowerInvariant() switch
        {
            "macos-light" or "macos light" => new ShellPalette
            {
                Name = "macOS-inspired Light",
                Surface = Color.FromArgb(232, 245, 245, 247),
                SurfaceStrong = Color.FromArgb(246, 255, 255, 255),
                Text = Color.FromRgb(29, 29, 31),
                Muted = Color.FromRgb(96, 99, 104),
                Accent = Color.FromRgb(0, 122, 255),
                Accent2 = Color.FromRgb(88, 86, 214),
                Border = Color.FromArgb(42, 0, 0, 0),
                Shadow = Color.FromArgb(60, 0, 0, 0),
                IsLight = true
            },
            "macos-dark" or "macos dark" => new ShellPalette
            {
                Name = "macOS-inspired Dark",
                Surface = Color.FromArgb(228, 28, 28, 30),
                SurfaceStrong = Color.FromArgb(242, 44, 44, 46),
                Text = Color.FromRgb(245, 245, 247),
                Muted = Color.FromRgb(163, 163, 168),
                Accent = Color.FromRgb(10, 132, 255),
                Accent2 = Color.FromRgb(191, 90, 242),
                Border = Color.FromArgb(44, 255, 255, 255),
                Shadow = Color.FromArgb(150, 0, 0, 0)
            },
            "liquid-glass" or "liquidglass" => new ShellPalette
            {
                Name = "Liquid Glass-inspired",
                Surface = Color.FromArgb(198, 10, 20, 32),
                SurfaceStrong = Color.FromArgb(228, 22, 36, 52),
                Text = Color.FromRgb(238, 247, 255),
                Muted = Color.FromRgb(156, 176, 198),
                Accent = Color.FromRgb(83, 199, 255),
                Accent2 = Color.FromRgb(167, 139, 250),
                Border = Color.FromArgb(56, 255, 255, 255),
                Shadow = Color.FromArgb(160, 0, 0, 0)
            },
            "crimson" or "crimson-anime" => new ShellPalette
            {
                Name = "Crimson",
                Surface = Color.FromArgb(214, 24, 8, 12),
                SurfaceStrong = Color.FromArgb(238, 40, 12, 20),
                Text = Color.FromRgb(255, 237, 240),
                Muted = Color.FromRgb(206, 160, 168),
                Accent = Color.FromRgb(248, 79, 98),
                Accent2 = Color.FromRgb(255, 177, 59),
                Border = Color.FromArgb(58, 255, 180, 190),
                Shadow = Color.FromArgb(150, 0, 0, 0)
            },
            "amoled" => new ShellPalette
            {
                Name = "AMOLED",
                Surface = Color.FromArgb(238, 0, 0, 0),
                SurfaceStrong = Color.FromArgb(248, 10, 10, 10),
                Text = Color.FromRgb(245, 245, 245),
                Muted = Color.FromRgb(150, 150, 150),
                Accent = Color.FromRgb(120, 220, 255),
                Accent2 = Color.FromRgb(255, 255, 255),
                Border = Color.FromArgb(50, 255, 255, 255),
                Shadow = Color.FromArgb(200, 0, 0, 0)
            },
            "frost" => new ShellPalette
            {
                Name = "Frost",
                Surface = Color.FromArgb(212, 226, 244, 250),
                SurfaceStrong = Color.FromArgb(240, 240, 250, 255),
                Text = Color.FromRgb(16, 38, 52),
                Muted = Color.FromRgb(76, 104, 122),
                Accent = Color.FromRgb(32, 148, 243),
                Accent2 = Color.FromRgb(125, 211, 252),
                Border = Color.FromArgb(60, 20, 60, 90),
                Shadow = Color.FromArgb(70, 10, 30, 50),
                IsLight = true
            },
            _ => new ShellPalette
            {
                Name = "Obsidian Fluent",
                Surface = Color.FromArgb(218, 9, 15, 17),
                SurfaceStrong = Color.FromArgb(238, 22, 29, 30),
                Text = Color.FromRgb(221, 228, 229),
                Muted = Color.FromRgb(133, 147, 151),
                Accent = Color.FromRgb(34, 211, 238),
                Accent2 = Color.FromRgb(138, 235, 255),
                Border = Color.FromArgb(60, 138, 235, 255),
                Shadow = Color.FromArgb(160, 0, 0, 0)
            }
        };
    }

    private static T Frozen<T>(T freezable) where T : Freezable
    {
        freezable.Freeze();
        return freezable;
    }
}
