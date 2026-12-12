using Teshii.Core.Models;
using Teshii.Core.Theming;

namespace Teshii.Tests;

public sealed class ThemeRegistryTests
{
    [Fact]
    public void Registry_contains_the_fifteen_built_in_themes()
    {
        Assert.Equal(15, ThemeRegistry.All.Count);
        Assert.Equal(ThemeRegistry.All.Count, ThemeRegistry.Ids.Count);
        Assert.Equal(ThemeRegistry.DefaultThemeId, ThemeRegistry.All[0].Id);
    }

    [Fact]
    public void Every_theme_has_valid_tokens_and_contrast()
    {
        foreach (var theme in ThemeRegistry.All)
        {
            Assert.False(string.IsNullOrWhiteSpace(theme.Id));
            Assert.False(string.IsNullOrWhiteSpace(theme.Name));
            Assert.False(string.IsNullOrWhiteSpace(theme.Description));
            Assert.False(string.IsNullOrWhiteSpace(theme.FontFamily));
            Assert.InRange(theme.CornerRadius, 0, 40);
            Assert.InRange(theme.StartMenu.Width, 420, 1100);
            Assert.InRange(theme.StartMenu.MaxHeight, 360, 1200);
            Assert.InRange(theme.StartMenu.ItemHeight, 38, 88);
            Assert.InRange(theme.StartMenu.Opacity, 0.55, 1.0);

            foreach (var color in new[]
                     {
                         theme.Background, theme.Surface, theme.SurfaceRaised, theme.Border,
                         theme.Text, theme.Muted, theme.Accent, theme.AccentText, theme.Danger
                     })
            {
                Assert.Matches("^#[0-9A-Fa-f]{6}$", color);
            }

            Assert.True(
                Contrast(theme.Text, theme.Background) >= 4.5,
                $"{theme.Id}: text/background contrast is below 4.5");
            Assert.True(
                Contrast(theme.AccentText, theme.Accent) >= 4.5,
                $"{theme.Id}: accent text/accent contrast is below 4.5");
        }
    }

    [Fact]
    public void Unknown_theme_falls_back_to_the_default()
    {
        Assert.Equal(ThemeRegistry.DefaultThemeId, ThemeRegistry.Get("does-not-exist").Id);
        Assert.Equal(ThemeRegistry.DefaultThemeId, ThemeRegistry.Get(null).Id);
        Assert.Equal("frost", ThemeRegistry.Get("FROST").Id);
    }

    [Fact]
    public void Settings_normalization_clamps_ranges_and_repairs_invalid_values()
    {
        var settings = new StudioSettings
        {
            ThemeId = "not-a-theme",
            StartMenu = new StartMenuSettings
            {
                Width = 200,
                MaxHeight = 20,
                ItemHeight = 500,
                Opacity = 2,
                Hotkey = " "
            },
            LibraryRoot = "bad\u0000path"
        };

        var changes = settings.Normalize(ThemeRegistry.Ids);

        Assert.Equal(ThemeRegistry.DefaultThemeId, settings.ThemeId);
        Assert.Equal(420, settings.StartMenu.Width);
        Assert.Equal(360, settings.StartMenu.MaxHeight);
        Assert.Equal(88, settings.StartMenu.ItemHeight);
        Assert.Equal(1.0, settings.StartMenu.Opacity);
        Assert.Equal("Ctrl+Alt+Space", settings.StartMenu.Hotkey);
        Assert.Null(settings.LibraryRoot);
        Assert.NotEmpty(changes);
    }

    internal static double Contrast(string foreground, string background)
    {
        var first = RelativeLuminance(foreground);
        var second = RelativeLuminance(background);
        return (Math.Max(first, second) + 0.05) / (Math.Min(first, second) + 0.05);
    }

    private static double RelativeLuminance(string hex)
    {
        var red = Convert.ToInt32(hex.Substring(1, 2), 16) / 255.0;
        var green = Convert.ToInt32(hex.Substring(3, 2), 16) / 255.0;
        var blue = Convert.ToInt32(hex.Substring(5, 2), 16) / 255.0;
        return 0.2126 * Linear(red) + 0.7152 * Linear(green) + 0.0722 * Linear(blue);
    }

    private static double Linear(double value) =>
        value <= 0.04045 ? value / 12.92 : Math.Pow((value + 0.055) / 1.055, 2.4);
}
