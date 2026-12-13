using System.IO.Pipes;
using System.Text.Json;

namespace Teshii.ShellHost.Services;

public sealed class IpcRequest
{
    public string Id { get; set; } = "";
    public string Command { get; set; } = "";
    public JsonElement Args { get; set; }

    public string GetString(string name, string fallback = "")
    {
        return TryGet(name, out var value) && value.ValueKind == JsonValueKind.String
            ? value.GetString() ?? fallback
            : fallback;
    }

    public bool GetBool(string name, bool fallback = false)
    {
        if (!TryGet(name, out var value))
        {
            return fallback;
        }
        return value.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            JsonValueKind.String => bool.TryParse(value.GetString(), out var parsed) && parsed,
            _ => fallback
        };
    }

    public double GetDouble(string name, double fallback = 0)
    {
        if (!TryGet(name, out var value))
        {
            return fallback;
        }
        return value.ValueKind == JsonValueKind.Number && value.TryGetDouble(out var number)
            ? number
            : fallback;
    }

    public long GetLong(string name, long fallback = 0)
    {
        if (!TryGet(name, out var value))
        {
            return fallback;
        }
        return value.ValueKind == JsonValueKind.Number && value.TryGetInt64(out var number)
            ? number
            : fallback;
    }

    public bool TryGet(string name, out JsonElement value)
    {
        value = default;
        if (Args.ValueKind != JsonValueKind.Object)
        {
            return false;
        }
        return Args.TryGetProperty(name, out value);
    }
}

public sealed class IpcResponse
{
    public string Id { get; set; } = "";
    public bool Ok { get; set; }
    public object? Data { get; set; }
    public string? Error { get; set; }
    public string? Detail { get; set; }
    public List<string> Warnings { get; set; } = new();

    public static IpcResponse Success(string id, object? data = null, List<string>? warnings = null)
    {
        return new IpcResponse { Id = id, Ok = true, Data = data, Warnings = warnings ?? new List<string>() };
    }

    public static IpcResponse Failure(string id, string error, string? detail = null)
    {
        return new IpcResponse { Id = id, Ok = false, Error = error, Detail = detail };
    }
}

/// <summary>
/// Versioned local IPC. A client sends one length-prefixed JSON request and
/// receives one length-prefixed envelope. The pipe is current-user scoped and
/// remote connections are explicitly rejected.
/// </summary>
public sealed class ShellIpcServer : IDisposable
{
    public const string PipeName = "Teshii.ShellHost.v1";
    private const int MaxPayload = 4 * 1024 * 1024;

    private readonly Func<IpcRequest, Task<IpcResponse>> _handler;
    private readonly CancellationTokenSource _cts = new();
    private readonly List<Task> _clients = new();
    private Task? _acceptLoop;
    private bool _disposed;

    public ShellIpcServer(Func<IpcRequest, Task<IpcResponse>> handler)
    {
        _handler = handler;
    }

    public string PipePath => @"\\.\pipe\" + PipeName;

    public void Start()
    {
        _acceptLoop = Task.Run(AcceptLoopAsync);
    }

    private async Task AcceptLoopAsync()
    {
        while (!_cts.IsCancellationRequested)
        {
            NamedPipeServerStream? pipe = null;
            try
            {
                pipe = CreatePipe();
                await pipe.WaitForConnectionAsync(_cts.Token).ConfigureAwait(false);
                lock (_clients)
                {
                    _clients.RemoveAll(t => t.IsCompleted);
                    _clients.Add(HandleClientAsync(pipe));
                }
                pipe = null;
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch
            {
                await Task.Delay(250, _cts.Token).ConfigureAwait(false);
            }
            finally
            {
                pipe?.Dispose();
            }
        }
    }

    private static NamedPipeServerStream CreatePipe()
    {
        // The process token's default DACL scopes the pipe to the current user,
        // administrators and SYSTEM. Remote clients are rejected by design.
        return new NamedPipeServerStream(
            PipeName,
            PipeDirection.InOut,
            8,
            PipeTransmissionMode.Byte,
            PipeOptions.Asynchronous | PipeOptions.WriteThrough);
    }

    private async Task HandleClientAsync(NamedPipeServerStream pipe)
    {
        try
        {
            using (pipe)
            {
                var request = await ReadRequestAsync(pipe, _cts.Token).ConfigureAwait(false);
                IpcResponse response;
                if (request is null)
                {
                    response = IpcResponse.Failure("", "Malformed request", "The payload was empty or invalid JSON.");
                }
                else
                {
                    try
                    {
                        response = await _handler(request).ConfigureAwait(false);
                        response.Id = request.Id;
                    }
                    catch (Exception ex)
                    {
                        response = IpcResponse.Failure(request.Id, "Command failed", ex.ToString());
                    }
                }
                await WriteResponseAsync(pipe, response, _cts.Token).ConfigureAwait(false);
            }
        }
        catch
        {
            // A client can disconnect at any point; the server stays available.
        }
    }

    private static async Task<IpcRequest?> ReadRequestAsync(Stream stream, CancellationToken token)
    {
        var header = new byte[4];
        if (!await ReadExactAsync(stream, header, token).ConfigureAwait(false))
        {
            return null;
        }
        var length = BitConverter.ToInt32(header, 0);
        if (length <= 0 || length > MaxPayload)
        {
            return null;
        }
        var payload = new byte[length];
        if (!await ReadExactAsync(stream, payload, token).ConfigureAwait(false))
        {
            return null;
        }
        return JsonSerializer.Deserialize<IpcRequest>(payload, Json.Options);
    }

    private static async Task WriteResponseAsync(Stream stream, IpcResponse response, CancellationToken token)
    {
        var payload = JsonSerializer.SerializeToUtf8Bytes(response, Json.Options);
        var header = BitConverter.GetBytes(payload.Length);
        await stream.WriteAsync(header, token).ConfigureAwait(false);
        await stream.WriteAsync(payload, token).ConfigureAwait(false);
        await stream.FlushAsync(token).ConfigureAwait(false);
    }

    private static async Task<bool> ReadExactAsync(Stream stream, byte[] buffer, CancellationToken token)
    {
        var offset = 0;
        while (offset < buffer.Length)
        {
            var read = await stream.ReadAsync(buffer.AsMemory(offset), token).ConfigureAwait(false);
            if (read <= 0)
            {
                return false;
            }
            offset += read;
        }
        return true;
    }

    public static async Task<IpcResponse?> SendAsync(
        string command,
        object? args = null,
        int timeoutMilliseconds = 8000,
        CancellationToken token = default)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(timeoutMilliseconds);
        try
        {
            using var client = new NamedPipeClientStream(".", PipeName, PipeDirection.InOut, PipeOptions.Asynchronous);
            await client.ConnectAsync(350, timeout.Token).ConfigureAwait(false);
            var request = new
            {
                id = Guid.NewGuid().ToString("N"),
                command,
                args = args ?? new { }
            };
            var payload = JsonSerializer.SerializeToUtf8Bytes(request, Json.Options);
            var header = BitConverter.GetBytes(payload.Length);
            await client.WriteAsync(header, timeout.Token).ConfigureAwait(false);
            await client.WriteAsync(payload, timeout.Token).ConfigureAwait(false);
            await client.FlushAsync(timeout.Token).ConfigureAwait(false);

            var responseHeader = new byte[4];
            if (!await ReadExactAsync(client, responseHeader, timeout.Token).ConfigureAwait(false))
            {
                return null;
            }
            var length = BitConverter.ToInt32(responseHeader, 0);
            if (length <= 0 || length > MaxPayload)
            {
                return null;
            }
            var responsePayload = new byte[length];
            if (!await ReadExactAsync(client, responsePayload, timeout.Token).ConfigureAwait(false))
            {
                return null;
            }
            return JsonSerializer.Deserialize<IpcResponse>(responsePayload, Json.Options);
        }
        catch (OperationCanceledException)
        {
            return null;
        }
        catch (IOException)
        {
            return null;
        }
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }
        _disposed = true;
        _cts.Cancel();
        try
        {
            _acceptLoop?.Wait(TimeSpan.FromSeconds(1));
        }
        catch
        {
            // Shutdown does not wait for stuck clients.
        }
        _cts.Dispose();
    }
}
