<%@ WebHandler Language="C#" Class="SseHandler" %>

using System;
using System.Configuration;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Web;

public class SseHandler : IHttpAsyncHandler
{
    public bool IsReusable => false;

    public IAsyncResult BeginProcessRequest(HttpContext context, AsyncCallback cb, object extraData)
    {
        throw new NotImplementedException();
    }

    public void EndProcessRequest(IAsyncResult result)
    {
    }

    public async Task ProcessRequestAsync(HttpContext context)
    {
        if (context.Request.HttpMethod != "GET")
        {
            context.Response.StatusCode = 405;
            context.Response.StatusDescription = "Method Not Allowed";
            return;
        }

        var response = context.Response;
        response.ContentType = "text/event-stream";
        response.Cache.SetCacheability(HttpCacheability.NoCache);
        response.BufferOutput = false;

        Guid clientId = Guid.Empty;
        StreamWriter writer = null;
        var clientDisconnectToken = response.ClientDisconnectedToken;

        try
        {
            writer = new StreamWriter(response.OutputStream);
            clientId = SseService.AddClient(writer);

            // Send a welcome message
            await writer.WriteAsync("event: connected\ndata: You are connected.\n\n");
            await writer.FlushAsync();

            var keepAliveTask = KeepAliveAsync(writer, clientDisconnectToken);
            var disconnectTask = Task.Delay(Timeout.Infinite, clientDisconnectToken);

            // Wait for either the client to disconnect or the keep-alive to fail
            await Task.WhenAny(keepAliveTask, disconnectTask);
        }
        catch (OperationCanceledException)
        {
            // Expected when the client disconnects.
        }
        finally
        {
            if (clientId != Guid.Empty)
            {
                SseService.RemoveClient(clientId);
            }
            writer?.Dispose();
        }
    }

    private async Task KeepAliveAsync(StreamWriter writer, CancellationToken cancellationToken)
    {
        if (!int.TryParse(ConfigurationManager.AppSettings["SseKeepAliveInterval"], out int keepAliveInterval) || keepAliveInterval <= 0)
        {
            return; // Keep-alive is disabled.
        }

        while (!cancellationToken.IsCancellationRequested)
        {
            await Task.Delay(keepAliveInterval, cancellationToken);

            // CancellationToken may have been signaled during the delay.
            if (cancellationToken.IsCancellationRequested) break;

            try
            {
                // Send a comment to keep the connection alive.
                await writer.WriteAsync(": keep-alive\n\n");
                await writer.FlushAsync();
            }
            catch
            {
                // If writing fails, the client has disconnected. Break the loop.
                break;
            }
        }
    }
}
