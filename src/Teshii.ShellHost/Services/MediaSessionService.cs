using System.Security.Cryptography;
using System.Text;
using System.Windows.Media.Imaging;
using Windows.Media.Control;
using Windows.Storage.Streams;

namespace Teshii.ShellHost.Services;

public sealed class MediaSessionInfo
{
    public string AppId { get; set; } = "";
    public string AppName { get; set; } = "";
    public string Status { get; set; } = "closed";
    public string Title { get; set; } = "";
    public string Artist { get; set; } = "";
    public bool IsSelected { get; set; }
}

public sealed class MediaSnapshot
{
    public bool ProviderAvailable { get; set; }
    public string? ProviderError { get; set; }
    public int SessionCount { get; set; }
    public string? AppId { get; set; }
    public string AppName { get; set; } = "";
    public string Title { get; set; } = "";
    public string Artist { get; set; } = "";
    public string Album { get; set; } = "";
    public string Status { get; set; } = "none";
    public bool CanPlayPause { get; set; }
    public bool CanPlay { get; set; }
    public bool CanPause { get; set; }
    public bool CanNext { get; set; }
    public bool CanPrevious { get; set; }
    public bool CanSeek { get; set; }
    public double PositionSeconds { get; set; }
    public double DurationSeconds { get; set; }
    public string? ArtworkPath { get; set; }
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.Now;
    public List<MediaSessionInfo> Sessions { get; set; } = new();
}

public sealed class MediaCommandResult
{
    public bool Ok { get; set; }
    public string Command { get; set; } = "";
    public string Error { get; set; } = "";
    public MediaSnapshot? Snapshot { get; set; }
}

/// <summary>
/// Persistent GSMTC client. It enumerates every session exposed by Windows,
/// prefers a playing session, and publishes a single snapshot used by the
/// desktop widget, dock, top bar and Studio. No browser cookies, page scraping,
/// extension or per-tick PowerShell process is involved.
/// </summary>
public sealed class MediaSessionService : IDisposable
{
    private readonly object _gate = new();
    private readonly SemaphoreSlim _pollGate = new(1, 1);
    private readonly System.Threading.Timer _timer;
    private readonly string _artworkDir;
    private GlobalSystemMediaTransportControlsSessionManager? _manager;
    private MediaSnapshot _snapshot = new();
    private string? _pinnedAppId;
    private string _lastArtworkKey = "";
    private DateTimeOffset _lastMetadataFetch = DateTimeOffset.MinValue;
    private string _lastMetadataKey = "";
    private string _selectedAppId = "";
    private string _selectedTitle = "";
    private string _selectedArtist = "";
    private bool _disposed;

    public MediaSessionService()
    {
        _artworkDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Teshii", "ShellHost", "artwork");
        Directory.CreateDirectory(_artworkDir);
        _timer = new System.Threading.Timer(_ => _ = PollAsync(), null, 250, 700);
    }

    public event EventHandler<MediaSnapshot>? Updated;

    public MediaSnapshot Snapshot
    {
        get
        {
            lock (_gate)
            {
                return Clone(_snapshot);
            }
        }
    }

    public IReadOnlyList<MediaSessionInfo> Sessions
    {
        get
        {
            lock (_gate)
            {
                return _snapshot.Sessions.Select(s => new MediaSessionInfo
                {
                    AppId = s.AppId,
                    AppName = s.AppName,
                    Status = s.Status,
                    Title = s.Title,
                    Artist = s.Artist,
                    IsSelected = s.IsSelected
                }).ToList();
            }
        }
    }

    public void Pin(string? appId)
    {
        _pinnedAppId = string.IsNullOrWhiteSpace(appId) ? null : appId;
        _lastMetadataFetch = DateTimeOffset.MinValue;
        _ = PollAsync();
    }

    public async Task<MediaCommandResult> ExecuteAsync(string command, long? seekTicks = null)
    {
        var session = GetSelectedSession();
        if (session is null)
        {
            return new MediaCommandResult
            {
                Ok = false,
                Command = command,
                Error = "No media session is available.",
                Snapshot = Snapshot
            };
        }

        try
        {
            var ok = command switch
            {
                "playpause" or "toggle" => await session.TryTogglePlayPauseAsync().AsTask().ConfigureAwait(false),
                "play" => await session.TryPlayAsync().AsTask().ConfigureAwait(false),
                "pause" => await session.TryPauseAsync().AsTask().ConfigureAwait(false),
                "next" => await session.TrySkipNextAsync().AsTask().ConfigureAwait(false),
                "previous" => await session.TrySkipPreviousAsync().AsTask().ConfigureAwait(false),
                "seek" when seekTicks.HasValue => await session.TryChangePlaybackPositionAsync(seekTicks.Value).AsTask().ConfigureAwait(false),
                "stop" => await session.TryStopAsync().AsTask().ConfigureAwait(false),
                _ => throw new ArgumentException("Unsupported media command: " + command)
            };
            await PollAsync(forceMetadata: true).ConfigureAwait(false);
            return new MediaCommandResult
            {
                Ok = ok,
                Command = command,
                Error = ok ? "" : "The source app rejected the command.",
                Snapshot = Snapshot
            };
        }
        catch (Exception ex)
        {
            await PollAsync(forceMetadata: true).ConfigureAwait(false);
            return new MediaCommandResult
            {
                Ok = false,
                Command = command,
                Error = ex.Message,
                Snapshot = Snapshot
            };
        }
    }

    public async Task RefreshAsync()
    {
        await PollAsync(forceMetadata: true).ConfigureAwait(false);
    }

    private async Task PollAsync(bool forceMetadata = false)
    {
        if (_disposed || !await _pollGate.WaitAsync(0).ConfigureAwait(false))
        {
            return;
        }

        try
        {
            if (_manager is null)
            {
                try
                {
                    _manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync().AsTask().ConfigureAwait(false);
                    _manager.SessionsChanged += (_, _) => _ = PollAsync(forceMetadata: true);
                }
                catch (Exception ex)
                {
                    PublishNoProvider(ex.Message);
                    return;
                }
            }

            var sessions = _manager.GetSessions();
            var summaries = new List<MediaSessionInfo>();
            GlobalSystemMediaTransportControlsSession? selected = null;
            var selectedInfo = default(GlobalSystemMediaTransportControlsSessionPlaybackInfo);

            GlobalSystemMediaTransportControlsSession? firstPlaying = null;
            GlobalSystemMediaTransportControlsSessionPlaybackInfo? firstPlayingInfo = null;
            GlobalSystemMediaTransportControlsSession? firstPaused = null;
            GlobalSystemMediaTransportControlsSessionPlaybackInfo? firstPausedInfo = null;
            GlobalSystemMediaTransportControlsSession? pinned = null;
            GlobalSystemMediaTransportControlsSessionPlaybackInfo? pinnedInfo = null;

            foreach (var session in sessions)
            {
                GlobalSystemMediaTransportControlsSessionPlaybackInfo? info = null;
                try
                {
                    info = session.GetPlaybackInfo();
                }
                catch
                {
                    continue;
                }

                if (info is null)
                {
                    continue;
                }

                var appId = session.SourceAppUserModelId ?? "";
                var status = info.PlaybackStatus.ToString().ToLowerInvariant();
                summaries.Add(new MediaSessionInfo
                {
                    AppId = appId,
                    AppName = FriendlyAppName(appId),
                    Status = status,
                    IsSelected = false
                });

                if (!string.IsNullOrWhiteSpace(_pinnedAppId) &&
                    string.Equals(appId, _pinnedAppId, StringComparison.OrdinalIgnoreCase))
                {
                    pinned = session;
                    pinnedInfo = info;
                }

                if (info.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing)
                {
                    if (firstPlaying is null)
                    {
                        firstPlaying = session;
                        firstPlayingInfo = info;
                    }
                }
                else if (info.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Paused &&
                         firstPaused is null)
                {
                    firstPaused = session;
                    firstPausedInfo = info;
                }
            }

            if (pinned is not null)
            {
                selected = pinned;
                selectedInfo = pinnedInfo;
            }
            else if (firstPlaying is not null)
            {
                selected = firstPlaying;
                selectedInfo = firstPlayingInfo;
            }
            else if (firstPaused is not null)
            {
                selected = firstPaused;
                selectedInfo = firstPausedInfo;
            }
            else if (sessions.Count > 0)
            {
                selected = sessions[0];
                try
                {
                    selectedInfo = selected.GetPlaybackInfo();
                }
                catch
                {
                    selected = null;
                }
            }

            if (selected is null || selectedInfo is null)
            {
                Publish(new MediaSnapshot
                {
                    ProviderAvailable = true,
                    SessionCount = summaries.Count,
                    Status = "none",
                    Sessions = summaries,
                    UpdatedAt = DateTimeOffset.Now
                });
                return;
            }

            var appIdValue = selected.SourceAppUserModelId ?? "";
            var appName = FriendlyAppName(appIdValue);
            if (summaries.Count > 0)
            {
                foreach (var summary in summaries)
                {
                    summary.IsSelected = string.Equals(summary.AppId, appIdValue, StringComparison.OrdinalIgnoreCase);
                }
            }

            var metadataKey = appIdValue + "|" + selectedInfo.PlaybackStatus;
            var shouldFetchMetadata = forceMetadata ||
                                      !string.Equals(_selectedAppId, appIdValue, StringComparison.OrdinalIgnoreCase) ||
                                      DateTimeOffset.Now - _lastMetadataFetch > TimeSpan.FromSeconds(1.2);

            string title = _selectedTitle;
            string artist = _selectedArtist;
            string album = "";
            string? artwork = null;

            if (shouldFetchMetadata)
            {
                try
                {
                    var properties = await selected.TryGetMediaPropertiesAsync().AsTask().ConfigureAwait(false);
                    title = properties?.Title ?? "";
                    artist = properties?.Artist ?? "";
                    album = properties?.AlbumTitle ?? "";
                    var trackKey = appIdValue + "|" + title + "|" + artist + "|" + album;
                    if (!string.Equals(_lastArtworkKey, trackKey, StringComparison.Ordinal))
                    {
                        artwork = await SaveArtworkAsync(properties?.Thumbnail).ConfigureAwait(false) ?? _snapshot.ArtworkPath;
                        _lastArtworkKey = trackKey;
                    }
                    else
                    {
                        artwork = _snapshot.ArtworkPath;
                    }

                    _selectedAppId = appIdValue;
                    _selectedTitle = title;
                    _selectedArtist = artist;
                    _lastMetadataKey = metadataKey;
                    _lastMetadataFetch = DateTimeOffset.Now;
                }
                catch
                {
                    // Keep the last known metadata for this session; the status remains honest.
                    artwork = _snapshot.ArtworkPath;
                }
            }
            else
            {
                artwork = _snapshot.ArtworkPath;
            }

            var position = 0.0;
            var duration = 0.0;
            var canSeek = false;
            try
            {
                var timeline = selected.GetTimelineProperties();
                if (timeline is not null)
                {
                    var start = timeline.StartTime;
                    var end = timeline.EndTime;
                    duration = Math.Max(0, (end - start).TotalSeconds);
                    position = Math.Max(0, (timeline.Position - start).TotalSeconds);
                    if (selectedInfo.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing)
                    {
                        var elapsed = DateTimeOffset.Now - timeline.LastUpdatedTime;
                        if (elapsed > TimeSpan.Zero && elapsed < TimeSpan.FromMinutes(1))
                        {
                            position += elapsed.TotalSeconds;
                        }
                    }
                    canSeek = selectedInfo.Controls.IsPlaybackPositionEnabled;
                }
            }
            catch
            {
                // Timeline is optional; controls and metadata remain available.
            }

            var controls = selectedInfo.Controls;
            var snapshot = new MediaSnapshot
            {
                ProviderAvailable = true,
                SessionCount = summaries.Count,
                AppId = appIdValue,
                AppName = appName,
                Title = title,
                Artist = artist,
                Album = album,
                Status = selectedInfo.PlaybackStatus.ToString().ToLowerInvariant(),
                CanPlayPause = controls.IsPlayPauseToggleEnabled,
                CanPlay = controls.IsPlayEnabled,
                CanPause = controls.IsPauseEnabled,
                CanNext = controls.IsNextEnabled,
                CanPrevious = controls.IsPreviousEnabled,
                CanSeek = canSeek,
                PositionSeconds = duration > 0 ? Math.Min(position, duration) : position,
                DurationSeconds = duration,
                ArtworkPath = artwork,
                Sessions = summaries,
                UpdatedAt = DateTimeOffset.Now
            };
            Publish(snapshot);
        }
        catch (Exception ex)
        {
            PublishNoProvider(ex.Message);
        }
        finally
        {
            _pollGate.Release();
        }
    }

    private GlobalSystemMediaTransportControlsSession? GetSelectedSession()
    {
        try
        {
            var manager = _manager;
            if (manager is null)
            {
                return null;
            }
            var sessions = manager.GetSessions();
            var selected = sessions.FirstOrDefault(s =>
                string.Equals(s.SourceAppUserModelId, _snapshot.AppId, StringComparison.OrdinalIgnoreCase));
            if (selected is not null)
            {
                return selected;
            }
            return sessions.FirstOrDefault(s =>
            {
                try
                {
                    return s.GetPlaybackInfo()?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
                }
                catch
                {
                    return false;
                }
            });
        }
        catch
        {
            return null;
        }
    }

    private async Task<string?> SaveArtworkAsync(IRandomAccessStreamReference? reference)
    {
        if (reference is null)
        {
            return null;
        }
        try
        {
            using var stream = await reference.OpenReadAsync().AsTask().ConfigureAwait(false);
            if (stream.Size == 0 || stream.Size > 8UL * 1024 * 1024)
            {
                return null;
            }
            var bytes = new byte[(int)stream.Size];
            using (var reader = new DataReader(stream.GetInputStreamAt(0)))
            {
                await reader.LoadAsync((uint)stream.Size).AsTask().ConfigureAwait(false);
                reader.ReadBytes(bytes);
            }
            using var memory = new MemoryStream(bytes);
            memory.Position = 0;
            var hashBytes = SHA256.HashData(memory.ToArray());
            var key = Convert.ToHexString(hashBytes)[..16].ToLowerInvariant();
            var path = Path.Combine(_artworkDir, key + ".png");
            if (!File.Exists(path))
            {
                memory.Position = 0;
                BitmapDecoder decoder = BitmapDecoder.Create(
                    memory,
                    BitmapCreateOptions.PreservePixelFormat,
                    BitmapCacheOption.OnLoad);
                var frame = decoder.Frames[0];
                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(frame));
                var temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
                using (var output = File.Create(temp))
                {
                    encoder.Save(output);
                }
                File.Move(temp, path, overwrite: true);
                TrimArtworkCache();
            }
            return path;
        }
        catch
        {
            return null;
        }
    }

    private void TrimArtworkCache()
    {
        try
        {
            var files = new DirectoryInfo(_artworkDir).GetFiles("*.png")
                .OrderByDescending(f => f.LastWriteTimeUtc)
                .Skip(24)
                .ToList();
            foreach (var file in files)
            {
                file.Delete();
            }
        }
        catch
        {
            // Artwork cache trimming is opportunistic.
        }
    }

    private void PublishNoProvider(string error)
    {
        Publish(new MediaSnapshot
        {
            ProviderAvailable = false,
            ProviderError = error,
            Status = "unavailable",
            UpdatedAt = DateTimeOffset.Now
        });
    }

    private void Publish(MediaSnapshot snapshot)
    {
        lock (_gate)
        {
            if (snapshot.Status != "none" && snapshot.Status != "unavailable")
            {
                var existingArtwork = snapshot.ArtworkPath ?? _snapshot.ArtworkPath;
                snapshot.ArtworkPath = existingArtwork;
            }
            _snapshot = snapshot;
        }
        try
        {
            Updated?.Invoke(this, Clone(snapshot));
        }
        catch
        {
            // A broken subscriber must not stop media tracking.
        }
    }

    private static string FriendlyAppName(string appId)
    {
        if (string.IsNullOrWhiteSpace(appId))
        {
            return "Media";
        }
        var lower = appId.ToLowerInvariant();
        if (lower.Contains("msedge")) return "Microsoft Edge";
        if (lower.Contains("chrome")) return "Google Chrome";
        if (lower.Contains("firefox")) return "Firefox";
        if (lower.Contains("spotify")) return "Spotify";
        if (lower.Contains("vlc")) return "VLC media player";
        if (lower.Contains("foobar")) return "foobar2000";
        if (lower.Contains("music.ui")) return "Media Player";
        if (lower.Contains("groove")) return "Groove Music";
        if (lower.Contains("zune")) return "Media Player";
        if (lower.Contains("wmplayer")) return "Windows Media Player";
        if (lower.Contains("applemusic")) return "Apple Music";
        if (lower.Contains("tidal")) return "TIDAL";
        if (lower.Contains("deezer")) return "Deezer";
        if (lower.Contains("amazonmusic")) return "Amazon Music";
        if (lower.Contains("opera")) return "Opera";
        if (lower.Contains("brave")) return "Brave";
        if (lower.Contains("vivaldi")) return "Vivaldi";

        var fileName = appId;
        var bang = fileName.IndexOf('!');
        if (bang > 0)
        {
            fileName = fileName[..bang];
        }
        var dot = fileName.LastIndexOf('.');
        if (dot > 0)
        {
            fileName = fileName[..dot];
        }
        fileName = fileName.Replace(".exe", "", StringComparison.OrdinalIgnoreCase);
        return string.IsNullOrWhiteSpace(fileName) ? "Media" : fileName;
    }

    private static MediaSnapshot Clone(MediaSnapshot source)
    {
        return new MediaSnapshot
        {
            ProviderAvailable = source.ProviderAvailable,
            ProviderError = source.ProviderError,
            SessionCount = source.SessionCount,
            AppId = source.AppId,
            AppName = source.AppName,
            Title = source.Title,
            Artist = source.Artist,
            Album = source.Album,
            Status = source.Status,
            CanPlayPause = source.CanPlayPause,
            CanPlay = source.CanPlay,
            CanPause = source.CanPause,
            CanNext = source.CanNext,
            CanPrevious = source.CanPrevious,
            CanSeek = source.CanSeek,
            PositionSeconds = source.PositionSeconds,
            DurationSeconds = source.DurationSeconds,
            ArtworkPath = source.ArtworkPath,
            UpdatedAt = source.UpdatedAt,
            Sessions = source.Sessions.Select(s => new MediaSessionInfo
            {
                AppId = s.AppId,
                AppName = s.AppName,
                Status = s.Status,
                Title = s.Title,
                Artist = s.Artist,
                IsSelected = s.IsSelected
            }).ToList()
        };
    }

    public void Dispose()
    {
        _disposed = true;
        _timer.Dispose();
        _pollGate.Dispose();
        try
        {
            if (_manager is not null)
            {
                _manager = null;
            }
        }
        catch
        {
            // COM cleanup is best effort at process exit.
        }
    }
}
