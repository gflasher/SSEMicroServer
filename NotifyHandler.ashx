<%@ WebHandler Language="C#" Class="NotifyHandler" %>

using System;
using System.IO;
using System.Text;
using System.Threading.Tasks;
using System.Web;

public class NotifyHandler : IHttpAsyncHandler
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
        if (context.Request.HttpMethod != "POST")
        {
            context.Response.StatusCode = 405;
            context.Response.StatusDescription = "Method Not Allowed";
            return;
        }

        string message;
        using (var reader = new StreamReader(context.Request.InputStream, Encoding.UTF8))
        {
            message = await reader.ReadToEndAsync();
        }

        if (!string.IsNullOrEmpty(message))
        {
            await SseService.BroadcastMessageAsync(message);
        }

        context.Response.StatusCode = 202; // Accepted
        context.Response.StatusDescription = "Accepted";
    }
}
