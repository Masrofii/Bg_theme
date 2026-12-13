using NAudio.CoreAudioApi;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Teshii.ShellHost.Services;

public sealed class SpectrumSnapshot
{
    public bool Active { get; set; }
    public string? Error { get; set; }
    public string DeviceName { get; set; } = "";
    public int SampleRate { get; set; }
    public int Channels { get; set; }
    public float[] Bands { get; set; } = Array.Empty<float>();
    public float[] Peaks { get; set; } = Array.Empty<float>();
    public float Rms { get; set; }
    public float Peak { get; set; }
    public long Frames { get; set; }
    public DateTimeOffset LastFrameAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.Now;
}

/// <summary>
/// Captures the default render endpoint with WASAPI shared-mode loopback. The
/// sample stream is downmixed in memory, transformed with an FFT and exposed as
/// smoothed logarithmic bands. No audio is recorded, stored, or transmitted.
/// </summary>
public sealed class AudioSpectrumService : IDisposable
{
    private readonly object _gate = new();
    private readonly System.Threading.Timer _healthTimer;
    private WasapiLoopbackCapture? _capture;
    private FftProcessor? _fft;
    private string _deviceId = "";
    private string _deviceName = "";
    private int _bands = 32;
    private double _sensitivity = 1.0;
    private double _smoothing = 0.55;
    private DateTimeOffset _lastData = DateTimeOffset.MinValue;
    private bool _active;
    private string? _error;
    private long _frames;
    private bool _disposed;
    private readonly Queue<float> _pending = new();
    private float[] _lastBands = Array.Empty<float>();
    private float[] _lastPeaks = Array.Empty<float>();
    private WaveOutEvent? _toneOutput;

    public AudioSpectrumService()
    {
        _healthTimer = new System.Threading.Timer(_ => CheckHealth(), null, 3000, 4000);
    }

    public event EventHandler<SpectrumSnapshot>? Updated;

    public bool Active
    {
        get
        {
            lock (_gate)
            {
                return _active;
            }
        }
    }

    public void Configure(int bands, double sensitivity, double smoothing)
    {
        _bands = Math.Clamp(bands, 8, 64);
        _sensitivity = Math.Clamp(sensitivity <= 0 ? 1 : sensitivity, 0.1, 3.0);
        _smoothing = Math.Clamp(smoothing <= 0 ? 0.55 : smoothing, 0.0, 0.95);
        if (_fft is not null && _fft.BandCount != _bands)
        {
            _fft = new FftProcessor(2048, _bands, _capture?.WaveFormat.SampleRate ?? 48000);
        }
    }

    public SpectrumSnapshot Snapshot
    {
        get
        {
            lock (_gate)
            {
                return new SpectrumSnapshot
                {
                    Active = _active,
                    Error = _error,
                    DeviceName = _deviceName,
                    SampleRate = _capture?.WaveFormat.SampleRate ?? 0,
                    Channels = _capture?.WaveFormat.Channels ?? 0,
                    Bands = (float[])_lastBands.Clone(),
                    Peaks = (float[])_lastPeaks.Clone(),
                    Rms = _fft?.Rms ?? 0,
                    Peak = _fft?.Peak ?? 0,
                    Frames = _frames,
                    LastFrameAt = _lastData,
                    UpdatedAt = DateTimeOffset.Now
                };
            }
        }
    }

    public bool Start()
    {
        if (_disposed)
        {
            return false;
        }
        lock (_gate)
        {
            if (_active)
            {
                return true;
            }
        }

        try
        {
            using var enumerator = new MMDeviceEnumerator();
            using var device = enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            var capture = new WasapiLoopbackCapture(device);
            var fft = new FftProcessor(2048, _bands, capture.WaveFormat.SampleRate);
            capture.DataAvailable += OnDataAvailable;
            capture.RecordingStopped += OnRecordingStopped;
            capture.StartRecording();
            lock (_gate)
            {
                _capture = capture;
                _fft = fft;
                _deviceId = device.ID ?? "";
                _deviceName = device.FriendlyName ?? "Default output";
                _error = null;
                _active = true;
                _lastData = DateTimeOffset.Now;
                _pending.Clear();
            }
            return true;
        }
        catch (Exception ex)
        {
            lock (_gate)
            {
                _active = false;
                _error = "Audio capture could not start: " + ex.Message;
            }
            Publish();
            return false;
        }
    }

    public void Stop()
    {
        WasapiLoopbackCapture? capture;
        lock (_gate)
        {
            capture = _capture;
            _capture = null;
            _active = false;
            _error = null;
            _lastBands = Array.Empty<float>();
            _lastPeaks = Array.Empty<float>();
            _pending.Clear();
        }
        if (capture is not null)
        {
            try
            {
                capture.DataAvailable -= OnDataAvailable;
                capture.RecordingStopped -= OnRecordingStopped;
                capture.StopRecording();
                capture.Dispose();
            }
            catch
            {
                // Device removal can fault the capture during shutdown.
            }
        }
        Publish();
    }

    public void StartTestTone(double seconds = 4.0)
    {
        StopTestTone();
        try
        {
            var signal = new SignalGenerator(44100, 2)
            {
                Gain = 0.06,
                Frequency = 440,
                Type = SignalGeneratorType.Sin
            };
            var output = new WaveOutEvent();
            output.Init(signal);
            output.Play();
            _toneOutput = output;
            _ = Task.Run(async () =>
            {
                await Task.Delay(TimeSpan.FromSeconds(Math.Clamp(seconds, 1, 15))).ConfigureAwait(false);
                StopTestTone();
            });
        }
        catch
        {
            StopTestTone();
        }
    }

    public void StopTestTone()
    {
        var output = _toneOutput;
        _toneOutput = null;
        if (output is null)
        {
            return;
        }
        try
        {
            output.Stop();
            output.Dispose();
        }
        catch
        {
            // The output device may already be gone.
        }
    }

    private void OnDataAvailable(object? sender, WaveInEventArgs args)
    {
        try
        {
            var capture = sender as WasapiLoopbackCapture;
            if (capture is null || args.BytesRecorded <= 0)
            {
                return;
            }
            var format = capture.WaveFormat;
            var channels = Math.Max(1, format.Channels);
            var bytesPerSample = format.BitsPerSample / 8;
            if (bytesPerSample <= 0)
            {
                return;
            }
            var frameCount = args.BytesRecorded / (bytesPerSample * channels);
            if (frameCount <= 0)
            {
                return;
            }

            lock (_gate)
            {
                for (var frame = 0; frame < frameCount; frame++)
                {
                    var sum = 0.0f;
                    for (var channel = 0; channel < channels; channel++)
                    {
                        var offset = (frame * channels + channel) * bytesPerSample;
                        if (offset + bytesPerSample > args.BytesRecorded)
                        {
                            break;
                        }
                        if (format.Encoding == WaveFormatEncoding.IeeeFloat && bytesPerSample == 4)
                        {
                            sum += BitConverter.ToSingle(args.Buffer, offset);
                        }
                        else if (bytesPerSample == 2)
                        {
                            sum += BitConverter.ToInt16(args.Buffer, offset) / 32768f;
                        }
                        else if (bytesPerSample == 3)
                        {
                            var sample = args.Buffer[offset] | (args.Buffer[offset + 1] << 8) | (args.Buffer[offset + 2] << 16);
                            if ((sample & 0x800000) != 0)
                            {
                                sample |= unchecked((int)0xFF000000);
                            }
                            sum += sample / 8388608f;
                        }
                        else if (bytesPerSample == 4 && format.Encoding == WaveFormatEncoding.Pcm)
                        {
                            sum += BitConverter.ToInt32(args.Buffer, offset) / 2147483648f;
                        }
                    }
                    _pending.Enqueue(sum / channels);
                }

                _frames += frameCount;
                _lastData = DateTimeOffset.Now;
                while (_pending.Count >= 4096)
                {
                    _pending.Dequeue();
                }

                if (_pending.Count >= 2048 && _fft is not null)
                {
                    var samples = _pending.ToArray();
                    _fft.Analyze(
                        new ReadOnlySpan<float>(samples, samples.Length - 2048, 2048),
                        _smoothing,
                        _sensitivity);
                    _lastBands = _fft.Bands.ToArray();
                    _lastPeaks = _fft.Peaks.ToArray();
                }
            }

            Publish();
        }
        catch (Exception ex)
        {
            lock (_gate)
            {
                _error = "Spectrum processing failed: " + ex.Message;
            }
        }
    }

    private void OnRecordingStopped(object? sender, StoppedEventArgs args)
    {
        lock (_gate)
        {
            _active = false;
            if (args.Exception is not null)
            {
                _error = "Audio capture stopped: " + args.Exception.Message;
            }
            _lastBands = Array.Empty<float>();
            _lastPeaks = Array.Empty<float>();
        }
        Publish();
    }

    private void CheckHealth()
    {
        if (_disposed)
        {
            return;
        }
        lock (_gate)
        {
            if (!_active)
            {
                return;
            }
            if (_lastData != DateTimeOffset.MinValue &&
                DateTimeOffset.Now - _lastData > TimeSpan.FromSeconds(1.2))
            {
                if (_fft is not null && _lastBands.Length > 0)
                {
                    _fft.Decay(0.05);
                    _lastBands = _fft.Bands.ToArray();
                    _lastPeaks = _fft.Peaks.ToArray();
                }
            }
        }

        try
        {
            using var enumerator = new MMDeviceEnumerator();
            using var device = enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            var current = device.ID ?? "";
            if (!string.IsNullOrWhiteSpace(current) &&
                !string.Equals(current, _deviceId, StringComparison.OrdinalIgnoreCase))
            {
                Stop();
                Start();
            }
        }
        catch
        {
            // The next real frame or an explicit reconnect handles transient device errors.
        }
    }

    private void Publish()
    {
        var snapshot = Snapshot;
        try
        {
            Updated?.Invoke(this, snapshot);
        }
        catch
        {
            // Diagnostics subscribers must not affect capture.
        }
    }

    public void Dispose()
    {
        _disposed = true;
        _healthTimer.Dispose();
        StopTestTone();
        Stop();
        lock (_gate)
        {
            _fft = null;
        }
    }
}
