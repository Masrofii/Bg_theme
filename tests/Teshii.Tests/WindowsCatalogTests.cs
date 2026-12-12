using System.IO;
using Teshii.Infrastructure.StartMenu;

namespace Teshii.Tests;

public sealed class WindowsCatalogTests
{
    [Fact]
    public async Task Real_catalog_returns_unique_launchable_entries()
    {
        var catalog = new WindowsAppCatalog();

        var snapshot = await catalog.LoadAsync(new CancellationTokenSource(TimeSpan.FromSeconds(60)).Token);

        Assert.NotEmpty(snapshot.Apps);
        Assert.Equal(snapshot.Apps.Count, snapshot.Apps.Select(app => app.Id).Distinct().Count());
        Assert.All(snapshot.Apps, app =>
        {
            Assert.False(string.IsNullOrWhiteSpace(app.DisplayName));
            Assert.False(string.IsNullOrWhiteSpace(app.LaunchTarget));
            Assert.False(string.IsNullOrWhiteSpace(app.Id));
        });
        Assert.All(
            snapshot.Apps.Where(app => app.LaunchKind == Teshii.Core.Models.AppLaunchKind.Shortcut),
            app => Assert.True(File.Exists(app.LaunchTarget), "Shortcut disappeared: " + app.LaunchTarget));
    }
}
