using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Runtime.CompilerServices;
using Teshii.Core.Abstractions;
using Teshii.Core.Models;
using Teshii.Core.Mvvm;

namespace Teshii.Shell.StartMenu;

/// <summary>
/// Presentation state for the Start menu. Search is an in-memory filter over a
/// real catalog; no app rows are synthesized. Launch failures are surfaced and
/// the menu stays open.
/// </summary>
public sealed class StartMenuViewModel : INotifyPropertyChanged
{
    private readonly IAppCatalog _catalog;
    private readonly IAppLauncher _launcher;
    private readonly List<AppEntry> _allApps = new();
    private string _searchText = string.Empty;
    private AppEntry? _selectedApp;
    private bool _isLoading;
    private string? _error;
    private string _statusText = "Loading installed applications...";
    private int _resultCount;

    public StartMenuViewModel(IAppCatalog catalog, IAppLauncher launcher)
    {
        _catalog = catalog ?? throw new ArgumentNullException(nameof(catalog));
        _launcher = launcher ?? throw new ArgumentNullException(nameof(launcher));
        LaunchCommand = new AsyncRelayCommand(() => LaunchAsync(SelectedApp));
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    public event EventHandler? CloseRequested;

    public ObservableCollection<AppEntry> VisibleApps { get; } = new();

    public bool ShowIcons { get; set; } = true;

    public bool ShowCategories { get; set; } = true;

    public AsyncRelayCommand LaunchCommand { get; }

    public string SearchText
    {
        get => _searchText;
        set
        {
            if (Set(ref _searchText, value ?? string.Empty))
            {
                ApplyFilter();
            }
        }
    }

    public AppEntry? SelectedApp
    {
        get => _selectedApp;
        set
        {
            if (Set(ref _selectedApp, value))
            {
                (LaunchCommand as AsyncRelayCommand)?.RaiseCanExecuteChanged();
            }
        }
    }

    public bool IsLoading
    {
        get => _isLoading;
        private set => Set(ref _isLoading, value);
    }

    public string? Error
    {
        get => _error;
        private set
        {
            if (Set(ref _error, value))
            {
                OnPropertyChanged(nameof(HasError));
            }
        }
    }

    public bool HasError => !string.IsNullOrWhiteSpace(Error);

    public string StatusText
    {
        get => _statusText;
        private set => Set(ref _statusText, value);
    }

    public int ResultCount
    {
        get => _resultCount;
        private set => Set(ref _resultCount, value);
    }

    public IReadOnlyList<AppEntry> AllApps => _allApps;

    public async Task LoadAsync(CancellationToken cancellationToken = default)
    {
        if (IsLoading)
        {
            return;
        }

        IsLoading = true;
        Error = null;
        StatusText = "Loading installed applications...";

        try
        {
            var snapshot = await _catalog.LoadAsync(cancellationToken).ConfigureAwait(true);
            _allApps.Clear();
            _allApps.AddRange(snapshot.Apps);
            ApplyFilter();

            if (snapshot.Warnings.Count > 0)
            {
                StatusText = string.Join(" ", snapshot.Warnings) + " " +
                             (string.IsNullOrWhiteSpace(SearchText)
                                 ? $"{_allApps.Count} applications found."
                                 : $"{ResultCount} of {_allApps.Count} applications.");
            }
            else
            {
                StatusText = string.IsNullOrWhiteSpace(SearchText)
                    ? $"{_allApps.Count} applications found."
                    : $"{ResultCount} of {_allApps.Count} applications.";
            }
        }
        catch (OperationCanceledException)
        {
            StatusText = "Application discovery was cancelled.";
        }
        catch (Exception ex)
        {
            Error = ex.Message;
            StatusText = "Installed applications could not be loaded.";
        }
        finally
        {
            IsLoading = false;
        }
    }

    public async Task<bool> LaunchAsync(AppEntry? entry)
    {
        if (entry is null || IsLoading)
        {
            return false;
        }

        var outcome = await _launcher.LaunchAsync(entry, CancellationToken.None).ConfigureAwait(true);
        if (outcome.Success)
        {
            StatusText = $"Opened {entry.DisplayName}.";
            Error = null;
            CloseRequested?.Invoke(this, EventArgs.Empty);
            return true;
        }

        Error = outcome.Error ?? $"Windows could not open {entry.DisplayName}.";
        StatusText = "Launch failed. The application is still selected.";
        return false;
    }

    public void MoveSelection(int delta)
    {
        if (VisibleApps.Count == 0)
        {
            return;
        }

        var current = SelectedApp is null ? -1 : VisibleApps.IndexOf(SelectedApp);
        var next = Math.Clamp(current + delta, 0, VisibleApps.Count - 1);
        SelectedApp = VisibleApps[next];
    }

    public void ReportError(string message)
    {
        Error = message;
        StatusText = "The Windows application list could not be opened.";
    }

    private void ApplyFilter()
    {
        var query = SearchText.Trim();
        var matches = string.IsNullOrEmpty(query)
            ? _allApps
            : _allApps
                .Where(app =>
                    app.DisplayName.Contains(query, StringComparison.CurrentCultureIgnoreCase) ||
                    (app.Category?.Contains(query, StringComparison.CurrentCultureIgnoreCase) ?? false))
                .ToList();

        var previous = SelectedApp;
        VisibleApps.Clear();
        foreach (var app in matches)
        {
            VisibleApps.Add(app);
        }

        ResultCount = VisibleApps.Count;
        SelectedApp = previous is not null && VisibleApps.Contains(previous)
            ? previous
            : VisibleApps.FirstOrDefault();

        if (!IsLoading)
        {
            StatusText = string.IsNullOrEmpty(query)
                ? $"{ResultCount} applications"
                : $"{ResultCount} of {_allApps.Count} applications";
        }
    }

    private bool Set<T>(ref T field, T value, [CallerMemberName] string? propertyName = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value))
        {
            return false;
        }

        field = value;
        OnPropertyChanged(propertyName);
        return true;
    }

    private void OnPropertyChanged([CallerMemberName] string? propertyName = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(propertyName));
}
