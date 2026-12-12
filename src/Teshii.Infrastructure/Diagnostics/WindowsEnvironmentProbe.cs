using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Teshii.Infrastructure.Diagnostics;

public sealed record EnvironmentReport
{
    public required string OsDescription { get; init; }
    public required string OsVersion { get; init; }
    public required string OsEdition { get; init; }
    public required string Architecture { get; init; }
    public required string DotNetVersion { get; init; }
    public required string PowerShellPath { get; init; }
    public required string? LivelyPath { get; init; }
    public required string? RainmeterPath { get; init; }
    public required string? FfmpegPath { get; init; }
    public required string DataRoot { get; init; }
    public required string SettingsPath { get; init; }
    public required string LegacyStudioRoot { get; init; }
    public required bool LegacyStudioPresent { get; init; }
    public required string Monitors { get; init; }
}

/// <summary>
/// Read-only environment inventory. Detection is limited to documented folders,
/// the PATH and standard registry keys; "not detected" never means "not installed".
/// </summary>
public static class WindowsEnvironmentProbe
{
    public static EnvironmentReport Collect()
    {
        var edition = ReadRegistry(
            @"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion",
            "EditionID") ?? "Unknown edition";
        var displayVersion = ReadRegistry(
            @"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion",
            "DisplayVersion");
        var build = ReadRegistry(
            @"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion",
            "CurrentBuildNumber") ?? Environment.OSVersion.Version.Build.ToString();

        var legacyRoot = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
            "Teshii");

        return new EnvironmentReport
        {
            OsDescription = RuntimeInformation.OSDescription,
            OsVersion = string.IsNullOrWhiteSpace(displayVersion)
                ? Environment.OSVersion.Version.ToString()
                : $"{displayVersion} (build {build})",
            OsEdition = edition,
            Architecture = RuntimeInformation.OSArchitecture.ToString(),
            DotNetVersion = RuntimeInformation.FrameworkDescription,
            PowerShellPath = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                "WindowsPowerShell", "v1.0", "powershell.exe"),
            LivelyPath = FindLively(),
            RainmeterPath = FindRainmeter(),
            FfmpegPath = FindOnPath("ffmpeg.exe"),
            DataRoot = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "TESHIISAN"),
            SettingsPath = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "TESHIISAN", "Data", "studio-settings.json"),
            LegacyStudioRoot = legacyRoot,
            LegacyStudioPresent = File.Exists(Path.Combine(legacyRoot, "Teshii Studio.ps1")),
            Monitors = $"{GetSystemMetrics(0)} x {GetSystemMetrics(1)} (primary screen, physical pixels)"
        };
    }

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int index);

    private static string? FindLively()
    {
        var overridePath = Environment.GetEnvironmentVariable("TESHIISAN_LIVELY_EXE");
        var candidates = new[]
        {
            overridePath,
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs", "Lively Wallpaper", "Lively.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Microsoft", "WindowsApps", "Lively.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                "Lively Wallpaper", "Lively.exe")
        };

        return candidates.FirstOrDefault(path => !string.IsNullOrWhiteSpace(path) && File.Exists(path));
    }

    private static string? FindRainmeter()
    {
        var overridePath = Environment.GetEnvironmentVariable("TESHIISAN_RAINMETER_EXE");
        var candidates = new[]
        {
            overridePath,
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                "Rainmeter", "Rainmeter.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
                "Rainmeter", "Rainmeter.exe")
        };

        return candidates.FirstOrDefault(path => !string.IsNullOrWhiteSpace(path) && File.Exists(path));
    }

    private static string? FindOnPath(string fileName)
    {
        var path = Environment.GetEnvironmentVariable("PATH");
        if (string.IsNullOrWhiteSpace(path))
        {
            return null;
        }

        foreach (var directory in path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
        {
            try
            {
                var candidate = Path.Combine(directory.Trim(), fileName);
                if (File.Exists(candidate))
                {
                    return candidate;
                }
            }
            catch
            {
                // Malformed PATH entries are skipped; the rest are still searched.
            }
        }

        return null;
    }

    private static string? ReadRegistry(string key, string value)
    {
        try
        {
            return Registry.GetValue(key, value, null) as string;
        }
        catch
        {
            return null;
        }
    }
}
