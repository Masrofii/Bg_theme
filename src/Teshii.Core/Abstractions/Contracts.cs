using Teshii.Core.Models;

namespace Teshii.Core.Abstractions;

public interface IAppCatalog
{
    Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken);
}

public interface IAppLauncher
{
    Task<LaunchOutcome> LaunchAsync(AppEntry entry, CancellationToken cancellationToken);
}

public interface ISettingsStore
{
    string SettingsPath { get; }
    string? LastRecoveryWarning { get; }
    Task<StudioSettings> LoadAsync(CancellationToken cancellationToken);
    Task SaveAsync(StudioSettings settings, CancellationToken cancellationToken);
}

public sealed record LaunchOutcome(bool Success, string? Error, string? Detail = null);
