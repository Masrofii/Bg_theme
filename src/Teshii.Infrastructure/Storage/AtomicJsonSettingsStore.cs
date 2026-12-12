using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Core.Theming;

namespace Teshii.Infrastructure.Storage;

/// <summary>
/// Atomic, validated, cross-process settings persistence with a last-known-good
/// backup. A corrupt main file is quarantined, never silently overwritten.
/// </summary>
public sealed class AtomicJsonSettingsStore : ISettingsStore
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        WriteIndented = true
    };

    private readonly TimeSpan _lockTimeout;
    private readonly string _mutexName;

    public AtomicJsonSettingsStore(string? settingsPath = null, TimeSpan? lockTimeout = null)
    {
        SettingsPath = Path.GetFullPath(settingsPath ?? Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "TESHIISAN", "Data", "studio-settings.json"));
        _lockTimeout = lockTimeout ?? TimeSpan.FromSeconds(10);
        _mutexName = @"Local\Teshii.Studio.Settings." +
                      Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(SettingsPath)))[..16];
    }

    public string SettingsPath { get; }

    public string BackupPath => SettingsPath + ".bak";

    public string? LastRecoveryWarning { get; private set; }

    public Task<StudioSettings> LoadAsync(CancellationToken cancellationToken) =>
        Task.Run(() => LoadCore(cancellationToken), cancellationToken);

    public Task SaveAsync(StudioSettings settings, CancellationToken cancellationToken) =>
        Task.Run(() => SaveCore(settings, cancellationToken), cancellationToken);

    private StudioSettings LoadCore(CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        LastRecoveryWarning = null;

        if (!File.Exists(SettingsPath))
        {
            if (File.Exists(BackupPath))
            {
                return RecoverFromBackup("the main settings file was missing");
            }

            return new StudioSettings();
        }

        try
        {
            return ReadAndValidate(SettingsPath);
        }
        catch (Exception ex) when (ex is JsonException or InvalidDataException or IOException)
        {
            var quarantine = Quarantine(SettingsPath);
            LastRecoveryWarning =
                $"The settings file was unreadable ({ex.Message}). It was preserved at {quarantine}.";

            if (File.Exists(BackupPath))
            {
                try
                {
                    return RecoverFromBackup(LastRecoveryWarning);
                }
                catch (Exception backupError) when (backupError is JsonException or InvalidDataException or IOException)
                {
                    LastRecoveryWarning += " The backup was also unreadable: " + backupError.Message;
                }
            }

            return new StudioSettings();
        }
    }

    private StudioSettings RecoverFromBackup(string reason)
    {
        var settings = ReadAndValidate(BackupPath);
        if (!File.Exists(SettingsPath))
        {
            Directory.CreateDirectory(Path.GetDirectoryName(SettingsPath)!);
            File.Copy(BackupPath, SettingsPath, overwrite: false);
        }

        LastRecoveryWarning = $"{reason} The last known-good backup was restored.";
        return settings;
    }

    private static StudioSettings ReadAndValidate(string path)
    {
        var json = File.ReadAllText(path);
        if (string.IsNullOrWhiteSpace(json))
        {
            throw new InvalidDataException("the settings document was empty");
        }

        var settings = JsonSerializer.Deserialize<StudioSettings>(json, JsonOptions)
            ?? throw new InvalidDataException("the settings document did not contain an object");

        var changes = settings.Normalize(ThemeRegistry.Ids);
        if (changes.Count > 0)
        {
            // Normalization is advisory on load. SaveAsync persists the result later.
            _ = changes;
        }

        return settings;
    }

    private void SaveCore(StudioSettings settings, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(settings);
        cancellationToken.ThrowIfCancellationRequested();

        using var mutex = new Mutex(false, _mutexName);
        var acquired = false;
        try
        {
            try
            {
                acquired = mutex.WaitOne(_lockTimeout);
            }
            catch (AbandonedMutexException)
            {
                acquired = true;
            }

            if (!acquired)
            {
                throw new IOException("The settings store is busy in another process.");
            }

            cancellationToken.ThrowIfCancellationRequested();
            settings.Normalize(ThemeRegistry.Ids);

            var directory = Path.GetDirectoryName(SettingsPath)
                ?? throw new InvalidOperationException("The settings path has no directory.");
            Directory.CreateDirectory(directory);

            var temp = Path.Combine(
                directory,
                $".{Path.GetFileName(SettingsPath)}.{Guid.NewGuid():N}.tmp");

            try
            {
                var json = JsonSerializer.Serialize(settings, JsonOptions);
                using (var stream = new FileStream(
                    temp,
                    FileMode.CreateNew,
                    FileAccess.Write,
                    FileShare.None,
                    4096,
                    FileOptions.WriteThrough))
                using (var writer = new StreamWriter(stream))
                {
                    writer.Write(json);
                    writer.Flush();
                    stream.Flush(flushToDisk: true);
                }

                // Validate the temporary file before it can replace a good setting.
                _ = ReadAndValidate(temp);

                if (File.Exists(SettingsPath))
                {
                    File.Replace(temp, SettingsPath, BackupPath, ignoreMetadataErrors: true);
                }
                else
                {
                    File.Move(temp, SettingsPath);
                }
            }
            finally
            {
                if (File.Exists(temp))
                {
                    try
                    {
                        File.Delete(temp);
                    }
                    catch
                    {
                        // The temp file is deliberately unique; a later cleanup pass may remove it.
                    }
                }
            }
        }
        finally
        {
            if (acquired)
            {
                mutex.ReleaseMutex();
            }
        }
    }

    private static string Quarantine(string path)
    {
        var quarantine = path + ".corrupt-" + DateTime.Now.ToString("yyyyMMdd-HHmmssfff");
        try
        {
            File.Move(path, quarantine, overwrite: false);
            return quarantine;
        }
        catch
        {
            return path;
        }
    }
}
