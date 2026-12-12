using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Teshii.Core.Platform;
using Teshii.Infrastructure.Diagnostics;

namespace Teshii.App.Views;

public partial class DiagnosticsPage : UserControl
{
    private readonly Func<EnvironmentReport> _collect;
    private readonly Action<string> _openFolder;
    private readonly Func<string> _logPath;

    public DiagnosticsPage(
        Func<EnvironmentReport> collect,
        Action<string> openFolder,
        Func<string> logPath)
    {
        InitializeComponent();

        _collect = collect;
        _openFolder = openFolder;
        _logPath = logPath;
        StatusText.Foreground = (Brush)FindResource("TeshiiMutedBrush");
        Loaded += (_, _) => Refresh();
        Refresh();
    }

    private void Refresh()
    {
        var report = _collect();
        ReportPanel.Children.Clear();
        AddRow("Operating system", report.OsDescription);
        AddRow("Windows version", report.OsVersion);
        AddRow("Edition", report.OsEdition);
        AddRow("Architecture", report.Architecture);
        AddRow("Runtime", report.DotNetVersion);
        AddRow("PowerShell", report.PowerShellPath);
        AddRow("Primary screen", report.Monitors);
        AddRow("Lively", report.LivelyPath ?? "Not detected in a standard location");
        AddRow("Rainmeter", report.RainmeterPath ?? "Not detected in a standard location");
        AddRow("FFmpeg", report.FfmpegPath ?? "Not on PATH");
        AddRow("Data root", report.DataRoot);
        AddRow("Settings", report.SettingsPath);
        AddRow("Legacy studio", report.LegacyStudioPresent
            ? report.LegacyStudioRoot
            : "Not found at " + report.LegacyStudioRoot);
        AddRow("Logs", _logPath());
    }

    private void AddRow(string label, string value)
    {
        var row = new Grid { Margin = new Thickness(0, 0, 0, 7) };
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(180) });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        row.Children.Add(new TextBlock
        {
            Text = label,
            FontSize = 11,
            Foreground = (Brush)FindResource("TeshiiMutedBrush")
        });

        var valueBlock = new TextBlock
        {
            Text = value,
            FontSize = 11.5,
            Foreground = (Brush)FindResource("TeshiiTextBrush"),
            TextWrapping = TextWrapping.Wrap
        };
        Grid.SetColumn(valueBlock, 1);
        row.Children.Add(valueBlock);
        ReportPanel.Children.Add(row);
    }

    private string BuildReportText()
    {
        var report = _collect();
        var builder = new StringBuilder();
        builder.AppendLine("TESHIISAN Studio diagnostics");
        builder.AppendLine("Collected: " + DateTimeOffset.Now.ToString("O"));
        builder.AppendLine("OS: " + report.OsDescription);
        builder.AppendLine("Windows: " + report.OsVersion + " / " + report.OsEdition);
        builder.AppendLine("Architecture: " + report.Architecture);
        builder.AppendLine("Runtime: " + report.DotNetVersion);
        builder.AppendLine("PowerShell: " + report.PowerShellPath);
        builder.AppendLine("Primary screen: " + report.Monitors);
        builder.AppendLine("Lively: " + (report.LivelyPath ?? "not detected"));
        builder.AppendLine("Rainmeter: " + (report.RainmeterPath ?? "not detected"));
        builder.AppendLine("FFmpeg: " + (report.FfmpegPath ?? "not on PATH"));
        builder.AppendLine("Data: " + report.DataRoot);
        builder.AppendLine("Settings: " + report.SettingsPath);
        builder.AppendLine("Legacy studio: " + (report.LegacyStudioPresent ? report.LegacyStudioRoot : "not found"));
        builder.AppendLine("Logs: " + _logPath());
        return builder.ToString();
    }

    private void Refresh_Click(object sender, RoutedEventArgs e)
    {
        Refresh();
        StatusText.Text = "Environment inventory refreshed.";
    }

    private void Copy_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            Clipboard.SetText(BuildReportText());
            StatusText.Text = "Diagnostics copied to the clipboard.";
        }
        catch (Exception ex)
        {
            StatusText.Text = "The clipboard was unavailable: " + ex.Message;
        }
    }

    private void OpenData_Click(object sender, RoutedEventArgs e) => _openFolder(TeshiiPaths.Root);

    private void OpenLogs_Click(object sender, RoutedEventArgs e) => _openFolder(_logPath());

    private void OpenLegacy_Click(object sender, RoutedEventArgs e) =>
        _openFolder(TeshiiPaths.LegacyStudioRoot);
}
