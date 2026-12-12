using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Core.Theming;
using Teshii.Infrastructure.StartMenu;
using Teshii.Shell.StartMenu;

namespace Teshii.Tests;

public sealed class StartMenuRenderTests
{
    [Fact]
    public void Start_menu_renders_real_applications_to_an_image()
    {
        var output = RunOnSta(() =>
        {
            SynchronizationContext.SetSynchronizationContext(
                new DispatcherSynchronizationContext(Dispatcher.CurrentDispatcher));

            var window = new StartMenuWindow(
                new WindowsAppCatalog(),
                new NoopLauncher(),
                ThemeRegistry.Get(ThemeRegistry.DefaultThemeId),
                new StartMenuSettings { Width = 760, MaxHeight = 800, ShowClock = true });
            var viewModel = (StartMenuViewModel)window.DataContext;

            var load = viewModel.LoadAsync();
            PumpUntil(load, TimeSpan.FromSeconds(90));
            load.GetAwaiter().GetResult();
            Assert.True(viewModel.AllApps.Count > 0, "No real applications were discovered.");
            Assert.False(viewModel.HasError, viewModel.Error);

            var root = (FrameworkElement)window.Content;
            root.Measure(new Size(760, 800));
            root.Arrange(new Rect(0, 0, 760, 800));
            root.UpdateLayout();

            var bitmap = new RenderTargetBitmap(760, 800, 96, 96, PixelFormats.Pbgra32);
            bitmap.Render(root);

            var path = Path.Combine(Path.GetTempPath(), "teshii-start-menu-render.png");
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using (var stream = File.Create(path))
            {
                encoder.Save(stream);
            }

            Assert.True(new FileInfo(path).Length > 10_000, "The rendered image was unexpectedly small.");
            Assert.True(CountSampledColours(bitmap) > 40, "The rendered image looks blank.");

            return path;
        });

        Assert.True(File.Exists(output), output);
    }

    private static int CountSampledColours(BitmapSource bitmap)
    {
        var stride = bitmap.PixelWidth * 4;
        var pixels = new byte[stride * bitmap.PixelHeight];
        bitmap.CopyPixels(pixels, stride, 0);

        var colours = new HashSet<uint>();
        for (var offset = 0; offset < pixels.Length; offset += 4 * 97)
        {
            var value = BitConverter.ToUInt32(pixels, offset);
            colours.Add(value);
        }

        return colours.Count;
    }

    private static void PumpUntil(Task task, TimeSpan timeout)
    {
        var deadline = DateTime.UtcNow + timeout;
        while (!task.IsCompleted && DateTime.UtcNow < deadline)
        {
            var frame = new DispatcherFrame();
            Dispatcher.CurrentDispatcher.BeginInvoke(
                DispatcherPriority.Background,
                new Action(() => frame.Continue = false));
            Dispatcher.PushFrame(frame);
            Thread.Sleep(10);
        }

        Assert.True(task.IsCompleted, "The Start menu catalog did not finish loading in time.");
    }

    private static T RunOnSta<T>(Func<T> action)
    {
        T? result = default;
        Exception? failure = null;
        var thread = new Thread(() =>
        {
            try
            {
                result = action();
            }
            catch (Exception ex)
            {
                failure = ex;
            }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        Assert.True(thread.Join(TimeSpan.FromSeconds(150)), "The STA render thread did not finish.");
        if (failure is not null)
        {
            throw new Xunit.Sdk.XunitException(failure.ToString());
        }

        return result!;
    }

    private sealed class NoopLauncher : IAppLauncher
    {
        public Task<LaunchOutcome> LaunchAsync(AppEntry entry, CancellationToken cancellationToken) =>
            Task.FromResult(new LaunchOutcome(true, null));
    }
}
