namespace Teshii.Core.Platform;

/// <summary>
/// One authoritative map of the known folders used by the studio and shell.
/// Nothing here depends on the current working directory or a machine-specific path.
/// </summary>
public static class TeshiiPaths
{
    public const string ProductName = "TESHIISAN";

    public static string LocalAppData =>
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);

    public static string MyDocuments =>
        Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);

    public static string Root => Path.Combine(LocalAppData, ProductName);

    public static string Data => Path.Combine(Root, "Data");
    public static string Library => Path.Combine(Root, "Library");
    public static string Cache => Path.Combine(Root, "Cache");
    public static string Downloads => Path.Combine(Root, "Downloads");
    public static string Temp => Path.Combine(Root, "Temp");
    public static string Backups => Path.Combine(Root, "Backups");
    public static string Logs => Path.Combine(Root, "Logs");

    public static string SettingsFile => Path.Combine(Data, "studio-settings.json");

    /// <summary>The legacy PowerShell studio installed itself under Documents\Teshii.</summary>
    public static string LegacyStudioRoot => Path.Combine(MyDocuments, "Teshii");

    public static string LegacyMavuikaRoot => Path.Combine(MyDocuments, "Mavuika");

    public static IReadOnlyList<string> AllDirectories { get; } = new[]
    {
        Root, Data, Library, Cache, Downloads, Temp, Backups, Logs
    };

    public static void EnsureCreated()
    {
        foreach (var directory in AllDirectories)
        {
            Directory.CreateDirectory(directory);
        }
    }
}
