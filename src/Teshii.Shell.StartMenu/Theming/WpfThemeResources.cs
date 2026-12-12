using System.Windows;
using System.Windows.Media;
using Teshii.Core.Models;

namespace Teshii.Shell.StartMenu.Theming;

/// <summary>
/// Maps declarative theme tokens to frozen WPF resources. The Studio shell and
/// Start menu consume the same keys, so one theme change updates both windows.
/// </summary>
public static class WpfThemeResources
{
    public static void Apply(ResourceDictionary resources, ThemeDefinition theme)
    {
        ArgumentNullException.ThrowIfNull(resources);
        ArgumentNullException.ThrowIfNull(theme);

        SetBrush(resources, "TeshiiBackgroundBrush", theme.Background);
        SetBrush(resources, "TeshiiSurfaceBrush", theme.Surface);
        SetBrush(resources, "TeshiiSurfaceRaisedBrush", theme.SurfaceRaised);
        SetBrush(resources, "TeshiiBorderBrush", theme.Border);
        SetBrush(resources, "TeshiiTextBrush", theme.Text);
        SetBrush(resources, "TeshiiMutedBrush", theme.Muted);
        SetBrush(resources, "TeshiiAccentBrush", theme.Accent);
        SetBrush(resources, "TeshiiAccentTextBrush", theme.AccentText);
        SetBrush(resources, "TeshiiDangerBrush", theme.Danger);

        var menuSurface = WithAlpha(theme.Surface, theme.StartMenu.Opacity);
        SetBrush(resources, "TeshiiMenuSurfaceBrush", menuSurface);
        SetBrush(resources, "TeshiiMenuBorderBrush", WithAlpha(theme.Border, Math.Min(1.0, theme.StartMenu.Opacity + 0.02)));

        resources["TeshiiCornerRadius"] = new CornerRadius(theme.CornerRadius);
        resources["TeshiiSmallCornerRadius"] = new CornerRadius(Math.Max(2, theme.CornerRadius * 0.55));
        resources["TeshiiFontFamily"] = new FontFamily(theme.FontFamily);
        resources["TeshiiItemHeight"] = theme.StartMenu.ItemHeight;
    }

    public static Color ParseColor(string value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            throw new FormatException("A theme colour was empty.");
        }

        var color = (Color)ColorConverter.ConvertFromString(value);
        return color;
    }

    public static SolidColorBrush Brush(string value)
    {
        var brush = new SolidColorBrush(ParseColor(value));
        brush.Freeze();
        return brush;
    }

    private static void SetBrush(ResourceDictionary resources, string key, string value) =>
        resources[key] = Brush(value);

    private static string WithAlpha(string value, double opacity)
    {
        var color = ParseColor(value);
        var alpha = (byte)Math.Clamp(Math.Round(255 * opacity), 0, 255);
        return $"#{alpha:X2}{color.R:X2}{color.G:X2}{color.B:X2}";
    }
}
