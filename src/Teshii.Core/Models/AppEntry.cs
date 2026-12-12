namespace Teshii.Core.Models;

public enum AppLaunchKind
{
    Shortcut,
    Packaged,
    Url,
    ApplicationReference
}

/// <summary>
/// A real, launchable application discovered from the Windows Start menu or
/// the packaged-app catalog. IDs are stable within a catalog load.
/// </summary>
public sealed record AppEntry
{
    public required string Id { get; init; }
    public required string DisplayName { get; init; }
    public required AppLaunchKind LaunchKind { get; init; }
    public required string LaunchTarget { get; init; }
    public string? SourcePath { get; init; }
    public string? IconSource { get; init; }
    public string? Category { get; init; }

    public string Initial =>
        string.IsNullOrWhiteSpace(DisplayName) ? "?" : DisplayName[..1].ToUpperInvariant();
}

public sealed record AppCatalogSnapshot
{
    public required IReadOnlyList<AppEntry> Apps { get; init; }
    public required IReadOnlyList<string> Warnings { get; init; }
    public required DateTimeOffset LoadedAt { get; init; }
}
