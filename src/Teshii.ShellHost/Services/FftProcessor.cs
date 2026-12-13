namespace Teshii.ShellHost.Services;

/// <summary>
/// Small, deterministic radix-2 FFT used for the real WASAPI spectrum. It
/// produces logarithmic bands in the 40 Hz - 16 kHz range with bounded attack
/// and release smoothing so the display reacts to actual audio only.
/// </summary>
public sealed class FftProcessor
{
    private readonly int _size;
    private readonly float[] _window;
    private readonly float[] _re;
    private readonly float[] _im;
    private readonly float[] _bands;
    private readonly float[] _peaks;
    private readonly int[][] _bandBins;

    public FftProcessor(int size = 2048, int bands = 32, int sampleRate = 48000)
    {
        if ((size & (size - 1)) != 0)
        {
            throw new ArgumentException("FFT size must be a power of two.", nameof(size));
        }
        _size = size;
        _window = new float[size];
        for (var i = 0; i < size; i++)
        {
            _window[i] = 0.5f - 0.5f * MathF.Cos(2f * MathF.PI * i / (size - 1));
        }
        _re = new float[size];
        _im = new float[size];
        _bands = new float[Math.Clamp(bands, 8, 64)];
        _peaks = new float[_bands.Length];
        _bandBins = BuildBands(_bands.Length, sampleRate, size);
    }

    public int BandCount => _bands.Length;
    public IReadOnlyList<float> Bands => _bands;
    public IReadOnlyList<float> Peaks => _peaks;
    public float Rms { get; private set; }
    public float Peak { get; private set; }

    public void Analyze(ReadOnlySpan<float> samples, double smoothing, double sensitivity)
    {
        Array.Clear(_re);
        Array.Clear(_im);
        var count = Math.Min(samples.Length, _size);
        double sum = 0;
        float peak = 0;
        for (var i = 0; i < count; i++)
        {
            var sample = samples[i];
            sum += sample * sample;
            var abs = Math.Abs(sample);
            if (abs > peak)
            {
                peak = abs;
            }
            _re[i] = sample * _window[i];
        }
        Rms = count > 0 ? (float)Math.Sqrt(sum / count) : 0;
        Peak = Math.Min(1f, peak);
        if (count < _size)
        {
            for (var i = count; i < _size; i++)
            {
                _re[i] = 0;
            }
        }

        Fft(_re, _im);

        var attack = Math.Clamp(0.72 - smoothing * 0.45, 0.08, 0.8);
        var release = Math.Clamp(0.16 + smoothing * 0.72, 0.08, 0.95);
        var gain = Math.Clamp(sensitivity, 0.1, 3.0);
        for (var band = 0; band < _bands.Length; band++)
        {
            var bins = _bandBins[band];
            var magnitude = 0.0;
            for (var i = 0; i < bins.Length; i++)
            {
                var index = bins[i];
                var value = Math.Sqrt(_re[index] * _re[index] + _im[index] * _im[index]) / _size;
                if (value > magnitude)
                {
                    magnitude = value;
                }
            }

            var db = 20.0 * Math.Log10(magnitude + 1e-9);
            var normalized = (float)Math.Clamp((db + 72.0) / 62.0, 0, 1);
            normalized = Math.Clamp(normalized * (float)gain, 0, 1);
            var current = _bands[band];
            var factor = normalized > current ? attack : release;
            current += (normalized - current) * (float)factor;
            if (current < 0.001f)
            {
                current = 0;
            }
            _bands[band] = current;
            var peakValue = _peaks[band];
            peakValue = Math.Max(current, peakValue - 0.012f);
            _peaks[band] = peakValue;
        }
    }

    public void Decay(double amount = 0.12)
    {
        Rms = 0;
        Peak = 0;
        for (var i = 0; i < _bands.Length; i++)
        {
            _bands[i] = Math.Max(0, _bands[i] - (float)amount);
            _peaks[i] = Math.Max(0, _peaks[i] - (float)amount);
        }
    }

    private static int[][] BuildBands(int bands, int sampleRate, int size)
    {
        var result = new int[bands][];
        var minHz = 40.0;
        var maxHz = Math.Min(16000.0, sampleRate / 2.0 - 100);
        var binHz = (double)sampleRate / size;
        for (var band = 0; band < bands; band++)
        {
            var startHz = minHz * Math.Pow(maxHz / minHz, band / (double)bands);
            var endHz = minHz * Math.Pow(maxHz / minHz, (band + 1) / (double)bands);
            var startBin = Math.Max(1, (int)Math.Floor(startHz / binHz));
            var endBin = Math.Max(startBin, (int)Math.Ceiling(endHz / binHz));
            endBin = Math.Min(endBin, size / 2 - 1);
            var bins = new int[endBin - startBin + 1];
            for (var i = startBin; i <= endBin; i++)
            {
                bins[i - startBin] = i;
            }
            result[band] = bins;
        }
        return result;
    }

    private static void Fft(float[] re, float[] im)
    {
        var n = re.Length;
        for (int i = 1, j = 0; i < n; i++)
        {
            var bit = n >> 1;
            for (; (j & bit) != 0; bit >>= 1)
            {
                j ^= bit;
            }
            j ^= bit;
            if (i < j)
            {
                (re[i], re[j]) = (re[j], re[i]);
                (im[i], im[j]) = (im[j], im[i]);
            }
        }

        for (var length = 2; length <= n; length <<= 1)
        {
            var angle = -2 * Math.PI / length;
            var wReal = Math.Cos(angle);
            var wImag = Math.Sin(angle);
            for (var i = 0; i < n; i += length)
            {
                var curReal = 1.0;
                var curImag = 0.0;
                for (var j = 0; j < length / 2; j++)
                {
                    var uReal = re[i + j];
                    var uImag = im[i + j];
                    var vReal = re[i + j + length / 2] * curReal - im[i + j + length / 2] * curImag;
                    var vImag = re[i + j + length / 2] * curImag + im[i + j + length / 2] * curReal;
                    re[i + j] = (float)(uReal + vReal);
                    im[i + j] = (float)(uImag + vImag);
                    re[i + j + length / 2] = (float)(uReal - vReal);
                    im[i + j + length / 2] = (float)(uImag - vImag);
                    var nextReal = curReal * wReal - curImag * wImag;
                    curImag = curReal * wImag + curImag * wReal;
                    curReal = nextReal;
                }
            }
        }
    }
}
