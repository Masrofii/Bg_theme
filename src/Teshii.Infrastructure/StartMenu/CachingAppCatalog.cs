using Teshii.Core.Abstractions;
using Teshii.Core.Models;

namespace Teshii.Infrastructure.StartMenu;

/// <summary>
/// Shares one real catalog scan between the Studio overview and the Start menu.
/// Short-lived caching avoids duplicate shell queries without inventing data.
/// </summary>
public sealed class CachingAppCatalog : IAppCatalog
{
    private readonly IAppCatalog _inner;
    private readonly TimeSpan _maxAge;
    private readonly SemaphoreSlim _gate = new(1, 1);
    private AppCatalogSnapshot? _snapshot;

    public CachingAppCatalog(IAppCatalog inner, TimeSpan? maxAge = null)
    {
        _inner = inner ?? throw new ArgumentNullException(nameof(inner));
        _maxAge = maxAge ?? TimeSpan.FromMinutes(2);
    }

    public async Task<AppCatalogSnapshot> LoadAsync(CancellationToken cancellationToken)
    {
        if (_snapshot is not null && DateTimeOffset.Now - _snapshot.LoadedAt < _maxAge)
        {
            return _snapshot;
        }

        await _gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            if (_snapshot is not null && DateTimeOffset.Now - _snapshot.LoadedAt < _maxAge)
            {
                return _snapshot;
            }

            _snapshot = await _inner.LoadAsync(cancellationToken).ConfigureAwait(false);
            return _snapshot;
        }
        finally
        {
            _gate.Release();
        }
    }

    public void Invalidate() => _snapshot = null;
}
