using System.IO;
using Teshii.Core.Models;
using Teshii.Infrastructure.Storage;

namespace Teshii.Tests;

public sealed class SettingsStoreTests
{
    [Fact]
    public async Task Round_trips_settings_and_keeps_a_backup()
    {
        using var temp = new TempDirectory();
        var path = temp.Combine("Data", "studio-settings.json");
        var store = new AtomicJsonSettingsStore(path);

        await store.SaveAsync(new StudioSettings { ThemeId = "amoled" }, default);
        await store.SaveAsync(new StudioSettings
        {
            ThemeId = "frost",
            StartMenu = new StartMenuSettings { Width = 710, ShowClock = false }
        }, default);

        var loaded = await store.LoadAsync(default);
        Assert.Equal("frost", loaded.ThemeId);
        Assert.Equal(710, loaded.StartMenu.Width);
        Assert.False(loaded.StartMenu.ShowClock);
        Assert.True(File.Exists(path));
        Assert.True(File.Exists(store.BackupPath));
    }

    [Fact]
    public async Task Missing_settings_return_defaults_without_writing()
    {
        using var temp = new TempDirectory();
        var path = temp.Combine("Data", "studio-settings.json");
        var store = new AtomicJsonSettingsStore(path);

        var loaded = await store.LoadAsync(default);

        Assert.Equal("teshiisan-crimson", loaded.ThemeId);
        Assert.False(File.Exists(path));
    }

    [Fact]
    public async Task Corrupt_main_recovers_the_last_known_good_backup_and_quarantines_the_bad_file()
    {
        using var temp = new TempDirectory();
        var path = temp.Combine("Data", "studio-settings.json");
        var store = new AtomicJsonSettingsStore(path);
        await store.SaveAsync(new StudioSettings { ThemeId = "cyberpunk" }, default);
        await store.SaveAsync(new StudioSettings { ThemeId = "monochrome" }, default);
        await File.WriteAllTextAsync(path, "{ this is not json");

        var loaded = await store.LoadAsync(default);

        Assert.Equal("cyberpunk", loaded.ThemeId);
        Assert.NotNull(store.LastRecoveryWarning);
        Assert.True(File.Exists(path));
        Assert.Single(Directory.GetFiles(Path.GetDirectoryName(path)!, "*.corrupt-*"));
    }

    [Fact]
    public async Task Empty_main_is_quarantined_and_defaults_are_returned_when_no_backup_exists()
    {
        using var temp = new TempDirectory();
        var path = temp.Combine("Data", "studio-settings.json");
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        await File.WriteAllTextAsync(path, string.Empty);
        var store = new AtomicJsonSettingsStore(path);

        var loaded = await store.LoadAsync(default);

        Assert.Equal("teshiisan-crimson", loaded.ThemeId);
        Assert.NotNull(store.LastRecoveryWarning);
        Assert.Single(Directory.GetFiles(Path.GetDirectoryName(path)!, "*.corrupt-*"));
    }

    [Fact]
    public async Task Concurrent_writers_leave_a_valid_document_and_no_temp_files()
    {
        using var temp = new TempDirectory();
        var path = temp.Combine("Data", "studio-settings.json");
        var themeIds = new[] { "amoled", "frost", "cyberpunk", "sakura", "gaming-mode", "monochrome" };

        await Task.WhenAll(themeIds.Select(themeId => Task.Run(async () =>
        {
            var store = new AtomicJsonSettingsStore(path);
            await store.SaveAsync(new StudioSettings { ThemeId = themeId }, default);
        })));

        var loaded = await new AtomicJsonSettingsStore(path).LoadAsync(default);
        Assert.Contains(loaded.ThemeId, themeIds);
        Assert.Empty(Directory.GetFiles(Path.GetDirectoryName(path)!, "*.tmp"));
    }

    [Fact]
    public async Task Saving_a_null_document_is_rejected()
    {
        using var temp = new TempDirectory();
        var store = new AtomicJsonSettingsStore(temp.Combine("studio-settings.json"));

        await Assert.ThrowsAsync<ArgumentNullException>(() => store.SaveAsync(null!, default));
    }

    private sealed class TempDirectory : IDisposable
    {
        public TempDirectory()
        {
            Root = Path.Combine(Path.GetTempPath(), "teshii-tests", Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(Root);
        }

        public string Root { get; }

        public string Combine(params string[] parts) => Path.Combine(new[] { Root }.Concat(parts).ToArray());

        public void Dispose()
        {
            try
            {
                Directory.Delete(Root, recursive: true);
            }
            catch
            {
                // Test cleanup is best-effort and isolated from assertions.
            }
        }
    }
}
