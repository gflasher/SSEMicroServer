using System;
using System.Collections.Concurrent;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Web;

public static class SseService
{
    private static readonly ConcurrentDictionary<Guid, StreamWriter> _clients = new ConcurrentDictionary<Guid, StreamWriter>();

    public static Guid AddClient(StreamWriter client)
    {
        var clientId = Guid.NewGuid();
        _clients.TryAdd(clientId, client);
        return clientId;
    }

    public static void RemoveClient(Guid clientId)
    {
        if (_clients.TryRemove(clientId, out var client))
        {
            try
            {
                client.Dispose();
            }
            catch (ObjectDisposedException) { }
            catch (Exception) { }
        }
    }

    public static async Task BroadcastMessageAsync(string message)
    {
        // Pre-format the message to be sent.
        var formattedMessage = $"data: {message}\n\n";
        var messageBytes = Encoding.UTF8.GetBytes(formattedMessage);

        var disconnectedClients = new ConcurrentBag<Guid>();

        // Asynchronously send the message to all clients.
        var tasks = _clients.Select(async pair =>
        {
            try
            {
                await pair.Value.BaseStream.WriteAsync(messageBytes, 0, messageBytes.Length);
                await pair.Value.FlushAsync();
            }
            catch (HttpException ex) when (ex.ErrorCode == -2147023667) // Client disconnected
            {
                disconnectedClients.Add(pair.Key);
            }
            catch (ObjectDisposedException)
            {
                disconnectedClients.Add(pair.Key);
            }
            catch (Exception)
            {
                // Could be a temporary network issue, but for this simple case,
                // we'll treat it as a disconnection.
                disconnectedClients.Add(pair.Key);
            }
        });

        await Task.WhenAll(tasks);

        // Remove all disconnected clients.
        foreach (var clientId in disconnectedClients)
        {
            RemoveClient(clientId);
        }
    }
}
