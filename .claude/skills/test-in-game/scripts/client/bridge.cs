// Connects a script with the control socket of the scripted client, see MuMainSrc/docs/control-socket.md:
// every line which comes in goes to the client, and every answer of the client goes out.
// Node can't open this kind of socket on Windows, .NET can. client.js starts it.
using System.Net.Sockets;
using System.Text;

using var socket = new Socket(AddressFamily.Unix, SocketType.Stream, ProtocolType.Unspecified);
await socket.ConnectAsync(new UnixDomainSocketEndPoint(args[0]));
await using var client = new NetworkStream(socket);
await using var input = Console.OpenStandardInput();
await using var output = Console.OpenStandardOutput();
await Task.WhenAny(input.CopyToAsync(client), client.CopyToAsync(output));
