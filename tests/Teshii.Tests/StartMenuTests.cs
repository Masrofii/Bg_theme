using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Infrastructure.Input;
using Teshii.Infrastructure.StartMenu;
using Teshii.Shell.StartMenu;

namespace Teshii.Tests;

public sealed class StartMenuTests
{
    [Fact]
    public async Task Loads_real_entries_filters_and_moves_selection()
    {
        var apps = new[]
        {
            Entry("Calculator", "Apps"),
            Entry("Terminal", "Development"),
            Entry("Visual Studio Code", "Development")
        };
        var viewModel = new StartMenuViewModel(new FakeCatalog(apps), new FakeLauncher());

        await viewModel.LoadAsync();

        Assert.Equal(3, viewModel.VisibleApps.Count);
        Assert.Equal("Calculator", viewModel.SelectedApp!.DisplayName);
        Assert.Contains("3 applications", viewModel.StatusText);

        viewModel.SearchText = "dev";
        Assert.Equal(2, viewModel.VisibleApps.Count);
        Assert.Contains("2 of 3", viewModel.StatusText);

        viewModel.SearchText = string.Empty;
        viewModel.MoveSelection(2);
        Assert.Equal("Visual Studio Code", viewModel.SelectedApp!.DisplayName);
        viewModel.MoveSelection(10);
        Assert.Equal("Visual Studio Code", viewModel.SelectedApp!.DisplayName);
        viewModel.MoveSelection(-10);
        Assert.Equal("Calculator", viewModel.SelectedApp!.DisplayName);
    }

    [Fact]
    public async Task Successful_launch_requests_close_and_reports_the_app()
    {
        var launcher = new FakeLauncher { Outcome = new LaunchOutcome(true, null, "test") };
        var viewModel = new StartMenuViewModel(new FakeCatalog(new[] { Entry("Calculator", "Apps") }), launcher);
        var closed = false;
        viewModel.CloseRequested += (_, _) => closed = true;
        await viewModel.LoadAsync();

        var success = await viewModel.LaunchAsync(viewModel.SelectedApp);

        Assert.True(success);
        Assert.True(closed);
        Assert.Equal("Calculator", launcher.LastEntry!.DisplayName);
        Assert.Contains("Opened Calculator", viewModel.StatusText);
    }

    [Fact]
    public async Task Failed_launch_keeps_the_menu_open_and_shows_the_error()
    {
        var launcher = new FakeLauncher { Outcome = new LaunchOutcome(false, "access denied") };
        var viewModel = new StartMenuViewModel(new FakeCatalog(new[] { Entry("Calculator", "Apps") }), launcher);
        var closed = false;
        viewModel.CloseRequested += (_, _) => closed = true;
        await viewModel.LoadAsync();

        var success = await viewModel.LaunchAsync(viewModel.SelectedApp);

        Assert.False(success);
        Assert.False(closed);
        Assert.Equal("access denied", viewModel.Error);
        Assert.True(viewModel.HasError);
    }

    [Fact]
    public async Task Catalog_failure_is_visible_and_does_not_synthesize_rows()
    {
        var viewModel = new StartMenuViewModel(new ThrowingCatalog(), new FakeLauncher());

        await viewModel.LoadAsync();

        Assert.Empty(viewModel.VisibleApps);
        Assert.True(viewModel.HasError);
        Assert.Contains("could not be loaded", viewModel.StatusText);
    }

    [Fact]
    public async Task Caching_catalog_reuses_a_snapshot_until_invalidated()
    {
        var inner = new CountingCatalog();
        var cache = new CachingAppCatalog(inner, TimeSpan.FromMinutes(5));

        await cache.LoadAsync(default);
        await cache.LoadAsync(default);
        Assert.Equal(1, inner.Calls);

        cache.Invalidate();
        await cache.LoadAsync(default);
        Assert.Equal(2, inner.Calls);
    }

    [Fact]
    public async Task Fallback_failure_is_reported_without_hiding_the_cause()
    {
        var viewModel = new StartMenuViewModel(new FakeCatalog(new[] { Entry("Calculator", "Apps") }), new FakeLauncher());
        await viewModel.LoadAsync();

        viewModel.ReportError("Explorer refused the request.");

        Assert.True(viewModel.HasError);
        Assert.Contains("Explorer refused", viewModel.Error);
        Assert.Contains("could not be opened", viewModel.StatusText);
    }

    [Theory]
    [InlineData("Ctrl+Alt+Space", 0x0003u, 0x20u)]
    [InlineData("Shift+Win+F12", 0x000Cu, 0x7Bu)]
    [InlineData("Control+A", 0x0002u, 0x41u)]
    public void Hotkey_parser_accepts_supported_shortcuts(string text, uint modifiers, uint key)
    {
        Assert.True(HotkeyParser.TryParse(text, out var hotkey, out var error), error);
        Assert.Equal(modifiers, hotkey.Modifiers);
        Assert.Equal(key, hotkey.VirtualKey);
    }

    [Theory]
    [InlineData("")]
    [InlineData("Space")]
    [InlineData("Ctrl+Banana")]
    [InlineData("Hyper+A")]
    [InlineData("Ctrl+Shift")]
    public void Hotkey_parser_rejects_invalid_shortcuts(string text)
    {
        Assert.False(HotkeyParser.TryParse(text, out _, out var error));
        Assert.False(string.IsNullOrWhiteSpace(error));
    }

    [Fact]
    public void Hotkey_without_a_window_cannot_be_registered()
    {
        Assert.True(HotkeyParser.TryParse("Ctrl+Alt+Space", out var hotkey, out _));
        Assert.False(HotkeyParser.TryRegister(IntPtr.Zero, 123, hotkey, out var error));
        Assert.False(string.IsNullOrWhiteSpace(error));
    }

    private static AppEntry Entry(string name, string category) => new()
    {
        Id = "test:" + name,
        DisplayName = name,
        LaunchKind = AppLaunchKind.Shortcut,
        LaunchTarget = @"C:\test\" + name + ".lnk",
        Category = category
    };

    private sealed class FakeCatalog : IAppCatalog
    {
        private readonly IReadOnlyList<AppEntry> _apps;

        public FakeCatalog(IReadOnlyList<AppEntry> apps) => _apps = apps;

        public Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken) =>
            Task.FromResult(new AppCatalogSnapshot
            {
                Apps = _apps,
                Warnings = Array.Empty<string>(),
                LoadedAt = DateTimeOffset.Now
            });
    }

    private sealed class ThrowingCatalog : IAppCatalog
    {
        public Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken) =>
            throw new InvalidOperationException("catalog broke");
    }

    private sealed class CountingCatalog : IAppCatalog
    {
        public int Calls { get; private set; }

        public Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken)
        {
            Calls++;
            return Task.FromResult(new AppCatalogSnapshot
            {
                Apps = new[] { Entry("Test", "Apps") },
                Warnings = Array.Empty<string>(),
                LoadedAt = DateTimeOffset.Now
            });
        }
    }

    private sealed class FakeLauncher : IAppLauncher
    {
        public LaunchOutcome Outcome { get; set; } = new(true, null);
        public AppEntry? LastEntry { get; private set; }

        public Task<LaunchOutcome> LaunchAsync(AppEntry entry, CancellationToken cancellationToken)
        {
            LastEntry = entry;
            return Task.FromResult(Outcome);
        }
    }
}
