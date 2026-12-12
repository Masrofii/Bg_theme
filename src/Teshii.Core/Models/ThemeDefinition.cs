namespace Teshii.Core.Models;

/// <summary>
/// Declarative theme tokens. The same tokens drive the Studio shell, the Start
/// menu and (as shell components are added) every other surface. They contain
/// no executable content.
/// </summary>
public sealed record ThemeDefinition
{
    public required string Id { get; init; }
    public required string Name { get; init; }
    public required string Description { get; init; }

    public required string Background { get; init; }
    public required string Surface { get; init; }
    public required string SurfaceRaised { get; init; }
    public required string Border { get; init; }
    public required string Text { get; init; }
    public required string Muted { get; init; }
    public required string Accent { get; init; }
    public required string AccentText { get; init; }
    public required string Danger { get; init; }

    public string FontFamily { get; init; } = "Segoe UI Variable Text";
    public double CornerRadius { get; init; } = 14;
    public bool IsLight { get; init; }
    public bool Animations { get; init; } = true;

    public StartMenuTheme StartMenu { get; init; } = new();
}

public sealed record StartMenuTheme
{
    public double Width { get; init; } = 640;
    public double MaxHeight { get; init; } = 700;
    public double ItemHeight { get; init; } = 52;
    public double Opacity { get; init; } = 0.97;
    public bool ShowIcons { get; init; } = true;
    public bool UseAcrylic { get; init; } = true;
}
