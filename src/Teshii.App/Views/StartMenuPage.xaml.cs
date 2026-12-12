using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Teshii.Core.Models;

namespace Teshii.App.Views;

public partial class StartMenuPage : UserControl
{
    private readonly Func<StartMenuSettings, Task<(bool Ok, string Message)>> _save;
    private readonly Action _openStartMenu;
    private readonly Func<string> _currentHotkey;

    public StartMenuPage(
        StartMenuSettings settings,
        Func<StartMenuSettings, Task<(bool Ok, string Message)>> save,
        Action openStartMenu,
        Func<string> currentHotkey)
    {
        InitializeComponent();

        _save = save;
        _openStartMenu = openStartMenu;
        _currentHotkey = currentHotkey;

        WidthSlider.Value = settings.Width;
        HeightSlider.Value = settings.MaxHeight;
        ItemHeightSlider.Value = settings.ItemHeight;
        OpacitySlider.Value = settings.Opacity;
        ShowIconsCheck.IsChecked = settings.ShowIcons;
        ShowCategoriesCheck.IsChecked = settings.ShowCategories;
        SearchOnOpenCheck.IsChecked = settings.SearchOnOpen;
        ShowClockCheck.IsChecked = settings.ShowClock;
        HotkeyBox.Text = settings.Hotkey;
        CurrentHotkeyText.Text = "Currently registered: " + _currentHotkey();
        StatusText.Foreground = (Brush)FindResource("TeshiiMutedBrush");
    }

    private StartMenuSettings BuildSettings() => new()
    {
        Width = Math.Round(WidthSlider.Value),
        MaxHeight = Math.Round(HeightSlider.Value),
        ItemHeight = Math.Round(ItemHeightSlider.Value),
        Opacity = Math.Round(OpacitySlider.Value, 2),
        ShowIcons = ShowIconsCheck.IsChecked == true,
        ShowCategories = ShowCategoriesCheck.IsChecked == true,
        SearchOnOpen = SearchOnOpenCheck.IsChecked == true,
        ShowClock = ShowClockCheck.IsChecked == true,
        Hotkey = HotkeyBox.Text.Trim()
    };

    private async void Save_Click(object sender, RoutedEventArgs e)
    {
        await SaveAsync(openAfter: false);
    }

    private async void SaveOpen_Click(object sender, RoutedEventArgs e)
    {
        await SaveAsync(openAfter: true);
    }

    private async Task SaveAsync(bool openAfter)
    {
        SaveButton.IsEnabled = false;
        SaveOpenButton.IsEnabled = false;
        try
        {
            var result = await _save(BuildSettings());
            StatusText.Text = result.Message;
            StatusText.Foreground = (Brush)FindResource(result.Ok ? "TeshiiAccentBrush" : "TeshiiDangerBrush");

            if (result.Ok)
            {
                CurrentHotkeyText.Text = "Currently registered: " + _currentHotkey();
                if (openAfter)
                {
                    _openStartMenu();
                }
            }
        }
        catch (Exception ex)
        {
            StatusText.Text = "The settings action failed: " + ex.Message;
            StatusText.Foreground = (Brush)FindResource("TeshiiDangerBrush");
        }
        finally
        {
            SaveButton.IsEnabled = true;
            SaveOpenButton.IsEnabled = true;
        }
    }

    private void Open_Click(object sender, RoutedEventArgs e) => _openStartMenu();

    private void Reset_Click(object sender, RoutedEventArgs e)
    {
        var defaults = new StartMenuSettings();
        WidthSlider.Value = defaults.Width;
        HeightSlider.Value = defaults.MaxHeight;
        ItemHeightSlider.Value = defaults.ItemHeight;
        OpacitySlider.Value = defaults.Opacity;
        ShowIconsCheck.IsChecked = defaults.ShowIcons;
        ShowCategoriesCheck.IsChecked = defaults.ShowCategories;
        SearchOnOpenCheck.IsChecked = defaults.SearchOnOpen;
        ShowClockCheck.IsChecked = defaults.ShowClock;
        HotkeyBox.Text = defaults.Hotkey;
        StatusText.Text = "Defaults restored in the editor. Choose Save settings to apply them.";
        StatusText.Foreground = (Brush)FindResource("TeshiiMutedBrush");
    }
}
