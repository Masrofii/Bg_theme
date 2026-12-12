using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;

namespace Teshii.Infrastructure.StartMenu;

/// <summary>
/// Discovers real Start-menu shortcuts and packaged applications. Packaged apps
/// come from the shell's own Get-StartApps provider; failures are reported as
/// warnings while shortcut discovery continues.
/// </summary>
public sealed class WindowsAppCatalog : IAppCatalog
{
    private static readonly HashSet<string> SkippedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".lnk", ".url", ".appref-ms"
    };

    private static readonly string[] SkippedNameFragments =
    {
        "uninstall", "read me", "readme", "release notes", "changelog",
        "documentation", "license", "website"
    };

    public async Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken)
    {
        var warnings = new List<string>();
        var apps = new List<AppEntry>();

        foreach (var root in GetStartMenuProgramsRoots())
        {
            try
            {
                if (!Directory.Exists(root.Path))
                {
                    continue;
                }

                var options = new EnumerationOptions
                {
                    RecurseSubdirectories = true,
                    IgnoreInaccessible = true,
                    AttributesToSkip = FileAttributes.Hidden | FileAttributes.System,
                    MatchCasing = MatchCasing.CaseInsensitive
                };

                foreach (var file in Directory.EnumerateFiles(root.Path, "*", options))
                {
                    cancellationToken.ThrowIfCancellationRequested();
                    var extension = Path.GetExtension(file);
                    if (!SkippedExtensions.Contains(extension))
                    {
                        continue;
                    }

                    var displayName = Path.GetFileNameWithoutExtension(file).Trim();
                    if (ShouldSkip(displayName))
                    {
                        continue;
                    }

                    var relative = Path.GetRelativePath(root.Path, file);
                    var segments = relative.Split(
                        Path.DirectorySeparatorChar,
                        Path.AltDirectorySeparatorChar);
                    var category = segments.Length > 1 && !string.IsNullOrWhiteSpace(segments[0])
                        ? segments[0]
                        : "Applications";

                    apps.Add(new AppEntry
                    {
                        Id = StableId("shortcut", file),
                        DisplayName = displayName,
                        LaunchKind = extension.Equals(".url", StringComparison.OrdinalIgnoreCase)
                            ? AppLaunchKind.Url
                            : AppLaunchKind.Shortcut,
                        LaunchTarget = file,
                        SourcePath = file,
                        IconSource = file,
                        Category = category
                    });
                }
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                warnings.Add($"Part of the Start menu could not be read ({root.Scope}): {ex.Message}");
            }
        }

        var packaged = await ReadPackagedAppsAsync(warnings, cancellationToken).ConfigureAwait(false);
        apps.AddRange(packaged);

        var deduplicated = apps
            .GroupBy(app => app.DisplayName.Trim(), StringComparer.CurrentCultureIgnoreCase)
            .Select(group => group
                .OrderBy(app => app.LaunchKind == AppLaunchKind.Shortcut ? 0 : 1)
                .ThenBy(app => app.DisplayName, StringComparer.CurrentCultureIgnoreCase)
                .First())
            .OrderBy(app => app.DisplayName, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();

        return new AppCatalogSnapshot
        {
            Apps = deduplicated,
            Warnings = warnings,
            LoadedAt = DateTimeOffset.Now
        };
    }

    private static bool ShouldSkip(string displayName)
    {
        if (string.IsNullOrWhiteSpace(displayName))
        {
            return true;
        }

        var lower = displayName.ToLowerInvariant();
        return SkippedNameFragments.Any(fragment => lower.Contains(fragment, StringComparison.Ordinal));
    }

    private static IEnumerable<(string Path, string Scope)> GetStartMenuProgramsRoots()
    {
        var user = Environment.GetFolderPath(Environment.SpecialFolder.StartMenu);
        var common = Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu);

        if (!string.IsNullOrWhiteSpace(user))
        {
            yield return (Path.Combine(user, "Programs"), "current user");
        }

        if (!string.IsNullOrWhiteSpace(common))
        {
            yield return (Path.Combine(common, "Programs"), "all users");
        }
    }

    private static async Task<IReadOnlyList<AppEntry>> ReadPackagedAppsAsync(
        List<string> warnings,
        CancellationToken cancellationToken)
    {
        var script = "[Console]::OutputEncoding=[Text.Encoding]::UTF8; " +
                     "Get-StartApps | Select-Object Name,AppID | ConvertTo-Json -Compress";
        var startInfo = new ProcessStartInfo
        {
            FileName = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                "WindowsPowerShell", "v1.0", "powershell.exe"),
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };
        startInfo.ArgumentList.Add("-NoProfile");
        startInfo.ArgumentList.Add("-NonInteractive");
        startInfo.ArgumentList.Add("-ExecutionPolicy");
        startInfo.ArgumentList.Add("Bypass");
        startInfo.ArgumentList.Add("-Command");
        startInfo.ArgumentList.Add(script);

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromSeconds(25));

        try
        {
            using var process = Process.Start(startInfo);
            if (process is null)
            {
                warnings.Add("The packaged application catalog could not be started.");
                return Array.Empty<AppEntry>();
            }

            var stdout = process.StandardOutput.ReadToEndAsync(timeout.Token);
            var stderr = process.StandardError.ReadToEndAsync(timeout.Token);
            await process.WaitForExitAsync(timeout.Token).ConfigureAwait(false);

            var json = await stdout.ConfigureAwait(false);
            var error = await stderr.ConfigureAwait(false);
            if (process.ExitCode != 0)
            {
                warnings.Add("The packaged application catalog was unavailable: " +
                             (string.IsNullOrWhiteSpace(error) ? "exit code " + process.ExitCode : error.Trim()));
                return Array.Empty<AppEntry>();
            }

            return ParsePackagedApps(json, warnings);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            warnings.Add("The packaged application catalog timed out; shortcut apps are still available.");
            return Array.Empty<AppEntry>();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            warnings.Add("The packaged application catalog failed: " + ex.Message);
            return Array.Empty<AppEntry>();
        }
    }

    private static IReadOnlyList<AppEntry> ParsePackagedApps(string json, List<string> warnings)
    {
        var result = new List<AppEntry>();
        if (string.IsNullOrWhiteSpace(json))
        {
            return result;
        }

        using var document = JsonDocument.Parse(json);
        var elements = document.RootElement.ValueKind == JsonValueKind.Array
            ? document.RootElement.EnumerateArray().ToArray()
            : new[] { document.RootElement };

        foreach (var element in elements)
        {
            if (element.ValueKind != JsonValueKind.Object)
            {
                continue;
            }

            var name = element.TryGetProperty("Name", out var nameProperty)
                ? nameProperty.GetString()
                : null;
            var appId = element.TryGetProperty("AppID", out var appIdProperty)
                ? appIdProperty.GetString()
                : null;

            // AUMIDs look like PackageFamilyName!AppId. Desktop shortcuts are
            // already discovered from the Start-menu folders.
            if (string.IsNullOrWhiteSpace(name) ||
                string.IsNullOrWhiteSpace(appId) ||
                !appId.Contains('!'))
            {
                continue;
            }

            result.Add(new AppEntry
            {
                Id = StableId("aumid", appId),
                DisplayName = name.Trim(),
                LaunchKind = AppLaunchKind.Packaged,
                LaunchTarget = appId,
                Category = "Apps"
            });
        }

        return result;
    }

    internal static string StableId(string kind, string value)
    {
        var bytes = Encoding.UTF8.GetBytes(kind + "\n" + value.ToLowerInvariant());
        return kind + ":" + Convert.ToHexString(SHA256.HashData(bytes))[..16].ToLowerInvariant();
    }
}
