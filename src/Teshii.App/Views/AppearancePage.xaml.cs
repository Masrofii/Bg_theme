using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Teshii.Core.Models;
using Teshii.Shell.StartMenu.Theming;

namespace Teshii.App.Views;

public partial class AppearancePage : UserControl
{
    private readonly Func<ThemeDefinition, Task<(bool Ok, string Message)>> _applyTheme;
    private readonly IReadOnlyList<ThemeDefinition> _themes;
    private string _activeId;
    private bool _applying;

    public AppearancePage(
        ThemeDefinition activeTheme,
        Func<ThemeDefinition, Task<(bool Ok, string Message)>> applyTheme,
        IReadOnlyList<ThemeDefinition> themes)
    {
        InitializeComponent();

        _applyTheme = applyTheme;
        _themes = themes;
        _activeId = activeTheme.Id;
        StatusText.Foreground = (Brush)FindResource("TeshiiMutedBrush");
        BuildCards();
    }

    public void SetActive(string themeId)
    {
        _activeId = themeId;
        BuildCards();
    }

    private void BuildCards()
    {
        ThemePanel.Children.Clear();
        var active = _themes.FirstOrDefault(theme =>
            string.Equals(theme.Id, _activeId, StringComparison.OrdinalIgnoreCase));
        ActiveThemeText.Text = active?.Name ?? "Unknown theme";

        foreach (var theme in _themes)
        {
            var isActive = string.Equals(theme.Id, _activeId, StringComparison.OrdinalIgnoreCase);
            var card = new Button
            {
                Style = (Style)FindResource("ThemeCardButtonStyle"),
                Background = WpfThemeResources.Brush(theme.Surface),
                BorderBrush = WpfThemeResources.Brush(isActive ? theme.Accent : theme.Border),
                Tag = theme.Id,
                ToolTip = isActive ? "This theme is active." : "Apply " + theme.Name
            };

            var content = new StackPanel();

            var titleRow = new Grid();
            titleRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            titleRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            titleRow.Children.Add(new TextBlock
            {
                Text = theme.Name,
                Foreground = WpfThemeResources.Brush(theme.Text),
                FontSize = 14.5,
                FontWeight = FontWeights.SemiBold,
                TextTrimming = TextTrimming.CharacterEllipsis
            });

            var badge = new TextBlock
            {
                Text = isActive ? "ACTIVE" : "APPLY",
                Foreground = WpfThemeResources.Brush(isActive ? theme.Accent : theme.Muted),
                FontSize = 9.5,
                FontWeight = FontWeights.SemiBold,
                Margin = new Thickness(8, 2, 0, 0)
            };
            Grid.SetColumn(badge, 1);
            titleRow.Children.Add(badge);
            content.Children.Add(titleRow);

            content.Children.Add(new TextBlock
            {
                Text = theme.Description,
                Foreground = WpfThemeResources.Brush(theme.Muted),
                FontSize = 10.5,
                TextWrapping = TextWrapping.Wrap,
                Height = 44,
                Margin = new Thickness(0, 6, 0, 10)
            });

            var swatches = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 11) };
            foreach (var color in new[]
                     {
                         theme.Background, theme.SurfaceRaised, theme.Accent, theme.Text, theme.Muted
                     })
            {
                swatches.Children.Add(new Border
                {
                    Width = 30,
                    Height = 14,
                    Margin = new Thickness(0, 0, 5, 0),
                    CornerRadius = new CornerRadius(3),
                    Background = WpfThemeResources.Brush(color),
                    BorderBrush = WpfThemeResources.Brush(theme.Border),
                    BorderThickness = new Thickness(1)
                });
            }

            content.Children.Add(swatches);

            var footer = new TextBlock
            {
                Text = $"{theme.FontFamily}  ·  radius {theme.CornerRadius:0}",
                Foreground = WpfThemeResources.Brush(theme.Muted),
                FontSize = 9.5,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            content.Children.Add(footer);

            card.Content = content;
            card.Click += async (_, _) => await ApplyAsync(theme);
            ThemePanel.Children.Add(card);
        }
    }

    private async Task ApplyAsync(ThemeDefinition theme)
    {
        if (_applying)
        {
            return;
        }

        _applying = true;
        ThemePanel.IsEnabled = false;
        try
        {
            var result = await _applyTheme(theme);
            StatusText.Text = result.Message;
            StatusText.Foreground = (Brush)FindResource(result.Ok ? "TeshiiAccentBrush" : "TeshiiDangerBrush");
        }
        catch (Exception ex)
        {
            StatusText.Text = "The theme could not be applied: " + ex.Message;
            StatusText.Foreground = (Brush)FindResource("TeshiiDangerBrush");
        }
        finally
        {
            _applying = false;
            ThemePanel.IsEnabled = true;
        }
    }
}
