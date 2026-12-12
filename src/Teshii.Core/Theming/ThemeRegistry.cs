using Teshii.Core.Models;

namespace Teshii.Core.Theming;

public static class ThemeRegistry
{
    public const string DefaultThemeId = "teshiisan-crimson";

    private static readonly ThemeDefinition[] Definitions =
    {
        new()
        {
            Id = DefaultThemeId,
            Name = "TESHIISAN Crimson",
            Description = "The signature near-black graphite shell with a crimson signal accent.",
            Background = "#080607",
            Surface = "#12080B",
            SurfaceRaised = "#1B0D12",
            Border = "#3A1A24",
            Text = "#F7EFF2",
            Muted = "#A9979E",
            Accent = "#E61C1C",
            AccentText = "#FFFFFF",
            Danger = "#FF5C5C",
            FontFamily = "Segoe UI Variable Display",
            CornerRadius = 16,
            StartMenu = new StartMenuTheme { Width = 640, MaxHeight = 720, ItemHeight = 54, Opacity = 0.97 }
        },
        new()
        {
            Id = "crimson-anime",
            Name = "Crimson Anime",
            Description = "Warmer rose highlights, larger radii and a softer editorial rhythm.",
            Background = "#10060B",
            Surface = "#1C0A13",
            SurfaceRaised = "#2A0F1C",
            Border = "#59203A",
            Text = "#FFF1F7",
            Muted = "#C39AAD",
            Accent = "#FF3D6E",
            AccentText = "#1A0309",
            Danger = "#FF7A9B",
            FontFamily = "Segoe UI Variable Display",
            CornerRadius = 24,
            StartMenu = new StartMenuTheme { Width = 680, MaxHeight = 760, ItemHeight = 60, Opacity = 0.96 }
        },
        new()
        {
            Id = "liquid-glass",
            Name = "Liquid Glass",
            Description = "Cool translucent layers with generous rounding and calm blue light.",
            Background = "#0B1219",
            Surface = "#101C27",
            SurfaceRaised = "#172A39",
            Border = "#28506B",
            Text = "#EEF8FF",
            Muted = "#93B2C5",
            Accent = "#8BD8FF",
            AccentText = "#04131D",
            Danger = "#FF7E9A",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 28,
            StartMenu = new StartMenuTheme { Width = 700, MaxHeight = 760, ItemHeight = 58, Opacity = 0.9 }
        },
        new()
        {
            Id = "cyberpunk",
            Name = "Cyberpunk",
            Description = "Hard edges, industrial type and an electric yellow signal.",
            Background = "#05070F",
            Surface = "#0A1020",
            SurfaceRaised = "#111B33",
            Border = "#273B66",
            Text = "#F4F7FF",
            Muted = "#8A9CC4",
            Accent = "#F7E733",
            AccentText = "#0A0A05",
            Danger = "#FF4D6D",
            FontFamily = "Bahnschrift",
            CornerRadius = 4,
            StartMenu = new StartMenuTheme { Width = 720, MaxHeight = 760, ItemHeight = 48, Opacity = 0.98 }
        },
        new()
        {
            Id = "hyprland-inspired",
            Name = "Hyprland Inspired",
            Description = "Sharp tiling-inspired geometry, mint accent and monospace labels.",
            Background = "#0B0F0E",
            Surface = "#111816",
            SurfaceRaised = "#17231F",
            Border = "#28473C",
            Text = "#ECFFF8",
            Muted = "#8FB3A6",
            Accent = "#7CF7C4",
            AccentText = "#04120D",
            Danger = "#FF6B7A",
            FontFamily = "Cascadia Code",
            CornerRadius = 8,
            StartMenu = new StartMenuTheme { Width = 660, MaxHeight = 720, ItemHeight = 46, Opacity = 0.99 }
        },
        new()
        {
            Id = "sakura",
            Name = "Sakura",
            Description = "Deep plum surfaces with blossom-pink highlights and soft corners.",
            Background = "#120A10",
            Surface = "#1C1019",
            SurfaceRaised = "#2A1826",
            Border = "#522C44",
            Text = "#FFF2FA",
            Muted = "#C4A0B7",
            Accent = "#FF9CC8",
            AccentText = "#220814",
            Danger = "#FF6E8E",
            FontFamily = "Segoe UI Variable Display",
            CornerRadius = 20,
            StartMenu = new StartMenuTheme { Width = 660, MaxHeight = 720, ItemHeight = 56, Opacity = 0.96 }
        },
        new()
        {
            Id = "amoled",
            Name = "AMOLED",
            Description = "True black surfaces, minimal borders and a single crimson accent.",
            Background = "#000000",
            Surface = "#050505",
            SurfaceRaised = "#0C0C0C",
            Border = "#242424",
            Text = "#F2F2F2",
            Muted = "#8C8C8C",
            Accent = "#FF2B4A",
            AccentText = "#120008",
            Danger = "#FF5C5C",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 2,
            StartMenu = new StartMenuTheme { Width = 620, MaxHeight = 700, ItemHeight = 48, Opacity = 1.0 }
        },
        new()
        {
            Id = "phonk",
            Name = "Phonk Edition",
            Description = "Low-lit charcoal, burnt orange accents and condensed headings.",
            Background = "#0A0908",
            Surface = "#12100E",
            SurfaceRaised = "#1C1815",
            Border = "#3A2C22",
            Text = "#F5EFE9",
            Muted = "#A99A8D",
            Accent = "#FF4D00",
            AccentText = "#120600",
            Danger = "#FF6B5A",
            FontFamily = "Bahnschrift SemiBold",
            CornerRadius = 6,
            StartMenu = new StartMenuTheme { Width = 700, MaxHeight = 760, ItemHeight = 50, Opacity = 0.98 }
        },
        new()
        {
            Id = "retro-aero",
            Name = "Retro Aero",
            Description = "Glossy blue-black glass, cyan highlights and rounded Aero-era shapes.",
            Background = "#06131F",
            Surface = "#0B2135",
            SurfaceRaised = "#12314A",
            Border = "#245A7A",
            Text = "#EFFAFF",
            Muted = "#93B7CA",
            Accent = "#5FD3FF",
            AccentText = "#03131C",
            Danger = "#FF6F7D",
            FontFamily = "Segoe UI",
            CornerRadius = 14,
            StartMenu = new StartMenuTheme { Width = 680, MaxHeight = 740, ItemHeight = 56, Opacity = 0.92 }
        },
        new()
        {
            Id = "gaming-mode",
            Name = "Gaming Mode",
            Description = "Fast, flat and high-contrast with a green status accent.",
            Background = "#05070A",
            Surface = "#0A0F14",
            SurfaceRaised = "#101821",
            Border = "#223340",
            Text = "#F4FBFF",
            Muted = "#8CA1AE",
            Accent = "#39FF88",
            AccentText = "#031207",
            Danger = "#FF5A5A",
            FontFamily = "Bahnschrift",
            CornerRadius = 8,
            StartMenu = new StartMenuTheme { Width = 660, MaxHeight = 700, ItemHeight = 44, Opacity = 0.99 }
        },
        new()
        {
            Id = "frost",
            Name = "Frost",
            Description = "A daylight theme: cool white surfaces, ink text and teal accents.",
            Background = "#EEF3F8",
            Surface = "#FFFFFF",
            SurfaceRaised = "#F7FAFD",
            Border = "#CBD9E5",
            Text = "#101722",
            Muted = "#586778",
            Accent = "#0E7C86",
            AccentText = "#FFFFFF",
            Danger = "#C62828",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 18,
            IsLight = true,
            StartMenu = new StartMenuTheme { Width = 680, MaxHeight = 740, ItemHeight = 56, Opacity = 0.94 }
        },
        new()
        {
            Id = "neon-tokyo",
            Name = "Neon Tokyo",
            Description = "Magenta signage, violet shadows and compact nightlife density.",
            Background = "#08040F",
            Surface = "#110820",
            SurfaceRaised = "#1B0D30",
            Border = "#43215F",
            Text = "#FFF3FF",
            Muted = "#B79AC9",
            Accent = "#FF2BD6",
            AccentText = "#170014",
            Danger = "#FF5B8A",
            FontFamily = "Segoe UI Variable Display",
            CornerRadius = 12,
            StartMenu = new StartMenuTheme { Width = 700, MaxHeight = 760, ItemHeight = 52, Opacity = 0.97 }
        },
        new()
        {
            Id = "minimal-productivity",
            Name = "Minimal Productivity",
            Description = "Quiet greys, restrained accents and high information density.",
            Background = "#131313",
            Surface = "#1A1A1A",
            SurfaceRaised = "#222222",
            Border = "#333333",
            Text = "#F1F1F1",
            Muted = "#9A9A9A",
            Accent = "#D6D6D6",
            AccentText = "#111111",
            Danger = "#FF6B6B",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 10,
            StartMenu = new StartMenuTheme { Width = 620, MaxHeight = 680, ItemHeight = 42, Opacity = 1.0 }
        },
        new()
        {
            Id = "rainy-night",
            Name = "Rainy Night",
            Description = "Wet-asphalt blues, soft glow and a steady rain-light accent.",
            Background = "#060C14",
            Surface = "#0B1622",
            SurfaceRaised = "#122433",
            Border = "#23445C",
            Text = "#EDF7FF",
            Muted = "#8FAEC4",
            Accent = "#6EA8FF",
            AccentText = "#041220",
            Danger = "#FF6B7D",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 18,
            StartMenu = new StartMenuTheme { Width = 680, MaxHeight = 740, ItemHeight = 56, Opacity = 0.95 }
        },
        new()
        {
            Id = "monochrome",
            Name = "Monochrome",
            Description = "No hue at all: paper-white text, black surfaces and hard geometry.",
            Background = "#0B0B0B",
            Surface = "#111111",
            SurfaceRaised = "#181818",
            Border = "#303030",
            Text = "#EDEDED",
            Muted = "#8A8A8A",
            Accent = "#FFFFFF",
            AccentText = "#000000",
            Danger = "#D0D0D0",
            FontFamily = "Segoe UI Variable Text",
            CornerRadius = 0,
            StartMenu = new StartMenuTheme { Width = 600, MaxHeight = 680, ItemHeight = 44, Opacity = 1.0 }
        }
    };

    public static IReadOnlyList<ThemeDefinition> All => Definitions;

    public static IReadOnlySet<string> Ids { get; } =
        Definitions.Select(theme => theme.Id).ToHashSet(StringComparer.OrdinalIgnoreCase);

    public static ThemeDefinition Get(string? id)
    {
        if (!string.IsNullOrWhiteSpace(id))
        {
            var match = Definitions.FirstOrDefault(theme =>
                string.Equals(theme.Id, id, StringComparison.OrdinalIgnoreCase));
            if (match is not null)
            {
                return match;
            }
        }

        return Definitions[0];
    }
}
