// An example of a brain for the AI teammate: it passes what the game says to a language model, and the answer back.
//   dotnet run brain.cs
// The game calls it, not the other way round. It is an MCP server with the tool "think", and "get_friend" if
// a teammate should be able to be an old friend. Everything else is up to you: the interface is described in docs/接入AI队友.md, and every language with an MCP library will do.
//
// brain.json (copy it from brain.example.json) says which model to use. A key never belongs in there, only the name of the
// environment variable which contains it.
#:sdk Microsoft.NET.Sdk.Web
#:package ModelContextProtocol.AspNetCore@1.4.1
#:property PublishAot=false

using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using ModelContextProtocol.Server;

Console.OutputEncoding = Encoding.UTF8;
var folder = AppContext.GetData("EntryPointFileDirectoryPath") as string ?? Directory.GetCurrentDirectory();
var settingsFile = args.FirstOrDefault() ?? Path.Combine(folder, "brain.json");
var settings = JsonSerializer.Deserialize<Settings>(File.ReadAllText(settingsFile), new JsonSerializerOptions(JsonSerializerDefaults.Web) { ReadCommentHandling = JsonCommentHandling.Skip })!;
settings.FriendsFolder = Path.Combine(Path.GetDirectoryName(Path.GetFullPath(settingsFile))!, "friends");

var builder = WebApplication.CreateBuilder();
builder.Logging.SetMinimumLevel(LogLevel.Warning);

// The brain says itself what went wrong, in one line.
builder.Logging.AddFilter("ModelContextProtocol", LogLevel.None);
if (new Uri(settings.Listen).IsLoopback)
{
    // A web page in the browser can't pretend to be this computer.
    builder.Configuration["AllowedHosts"] = "localhost;127.0.0.1;[::1]";
}

builder.Services.AddSingleton(settings);
builder.Services.AddMcpServer().WithHttpTransport(options => options.Stateless = true).WithTools<Brain>();

var app = builder.Build();
app.MapMcp("/mcp");
app.Urls.Add(settings.Listen);
app.Lifetime.ApplicationStarted.Register(() => Console.WriteLine($"The brain listens at {settings.Listen}/mcp and thinks with: {settings.Mode}"));
app.Run();

[McpServerToolType]
internal sealed class Brain(Settings settings)
{
    private static readonly HttpClient Http = new() { Timeout = Timeout.InfiniteTimeSpan };

    // Keeps Chinese readable instead of writing \u4F60, which also saves tokens.
    private static readonly JsonSerializerOptions Readable = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    [McpServerTool(Name = "think"), Description("Returns what the teammate says and decides, as JSON.")]
    public async Task<string> ThinkAsync(
        [Description("Who the teammate is, the rules, and the format of the answer.")] string instructions,
        [Description("What just happened, and what the teammate knows.")] JsonElement situation,
        CancellationToken cancellationToken)
    {
        var occasion = situation.GetProperty("occasion").GetProperty("text").GetString();
        Console.WriteLine($"{DateTime.Now:T}  > {occasion}");
        var watch = Stopwatch.StartNew();
        try
        {
            var text = JsonSerializer.Serialize(situation, Readable);
            var answer = settings.Mode switch
            {
                "demo" => Answer("I hear you: " + occasion),
                "command" => await RunAsync(settings.Command, $"{instructions}\n\n{text}", cancellationToken),
                "chat" => await ChatAsync(settings.Chat, instructions, text, cancellationToken),
                _ => throw new InvalidOperationException($"Unknown mode in brain.json: {settings.Mode}"),
            };
            Console.WriteLine($"{DateTime.Now:T}  < {answer.Trim()}  ({watch.Elapsed.TotalSeconds:F1} s)");
            return answer;
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            Console.WriteLine($"{DateTime.Now:T}  ! {ex.Message}");
            throw;
        }
    }

    [McpServerTool(Name = "get_friend"), Description("Returns what the player wrote about an old friend, who the teammate will be. It's empty if there is nothing.")]
    public string GetFriend([Description("The name of the old friend.")] string name)
    {
        // The name comes from the game, so it's only compared with the existing files and never becomes a path.
        var file = Directory.Exists(settings.FriendsFolder)
            ? Directory.EnumerateFiles(settings.FriendsFolder, "*.md").FirstOrDefault(path => string.Equals(Path.GetFileNameWithoutExtension(path), name, StringComparison.OrdinalIgnoreCase))
            : null;
        var text = file is null ? string.Empty : File.ReadAllText(file);
        Console.WriteLine($"{DateTime.Now:T}  {(file is null ? $"! There is no {name}.md in {settings.FriendsFolder}" : $"= {name}: {text.Length} characters")}");
        return text;
    }

    private static string Answer(string say) => JsonSerializer.Serialize(new { say }, Readable);

    /// <summary>
    /// Runs a command line tool of a model. Only the fixed arguments of brain.json are on the command line. What was said in the
    /// game goes through the standard input, so nobody can smuggle a command into it.
    /// </summary>
    private static async Task<string> RunAsync(CommandSettings command, string prompt, CancellationToken cancellationToken)
    {
        // An empty folder, so that the tool finds neither files nor instructions of a project.
        var workingDirectory = Directory.CreateTempSubdirectory("brain-").FullName;
        var start = new ProcessStartInfo(FindProgram(command.Program), command.Arguments)
        {
            WorkingDirectory = workingDirectory,
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false),
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
        };
        using var process = Process.Start(start)!;
        try
        {
            var output = process.StandardOutput.ReadToEndAsync(cancellationToken);
            var error = process.StandardError.ReadToEndAsync(cancellationToken);
            await process.StandardInput.WriteAsync(prompt.AsMemory(), cancellationToken);
            process.StandardInput.Close();
            await process.WaitForExitAsync(cancellationToken);
            return process.ExitCode == 0
                ? await output
                : throw new InvalidOperationException($"{command.Program} ended with code {process.ExitCode}: {(await error).Trim()} {(await output).Trim()}");
        }
        finally
        {
            if (!process.HasExited)
            {
                process.Kill(entireProcessTree: true);
                await process.WaitForExitAsync(CancellationToken.None);
            }

            Directory.Delete(workingDirectory, recursive: true);
        }
    }

    /// <summary>
    /// Finds a program like the command prompt does, also one which is a .cmd file.
    /// </summary>
    private static string FindProgram(string name)
    {
        var extensions = OperatingSystem.IsWindows() ? new[] { ".exe", ".cmd", ".bat" } : [string.Empty];
        return (Environment.GetEnvironmentVariable("PATH") ?? string.Empty)
            .Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
            .SelectMany(directory => extensions.Select(extension => Path.Combine(directory, name + extension)))
            .FirstOrDefault(File.Exists) ?? name;
    }

    /// <summary>
    /// Asks a chat API: the one of Ollama, or another one which takes a list of messages and answers in the same way as OpenAI.
    /// </summary>
    private static async Task<string> ChatAsync(ChatSettings chat, string instructions, string situation, CancellationToken cancellationToken)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, chat.Url);
        if (chat.KeyVariable is { Length: > 0 } variable)
        {
            var key = Environment.GetEnvironmentVariable(variable) ?? throw new InvalidOperationException($"The environment variable {variable} isn't set.");
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", key);
        }

        var question = new JsonObject
        {
            ["model"] = chat.Model,
            ["messages"] = new JsonArray(
                new JsonObject { ["role"] = "system", ["content"] = instructions },
                new JsonObject { ["role"] = "user", ["content"] = situation }),
            ["stream"] = false,
        };
        foreach (var (name, value) in chat.Extra)
        {
            question[name] = value?.DeepClone();
        }

        request.Content = JsonContent.Create(question);
        using var response = await Http.SendAsync(request, cancellationToken);
        var body = await response.Content.ReadAsStringAsync(cancellationToken);
        if (!response.IsSuccessStatusCode)
        {
            throw new InvalidOperationException($"{(int)response.StatusCode} {response.ReasonPhrase}: {body}");
        }

        using var document = JsonDocument.Parse(body);
        var root = document.RootElement;
        var message = root.TryGetProperty("choices", out var choices) ? choices[0].GetProperty("message") : root.GetProperty("message");
        return message.GetProperty("content").GetString() ?? string.Empty;
    }
}

internal sealed class Settings
{
    public string Mode { get; set; } = "demo";

    public string Listen { get; set; } = "http://127.0.0.1:5077";

    public CommandSettings Command { get; set; } = new();

    public ChatSettings Chat { get; set; } = new();

    [JsonIgnore]
    public string FriendsFolder { get; set; } = string.Empty;
}

internal sealed class CommandSettings
{
    public string Program { get; set; } = string.Empty;

    public string[] Arguments { get; set; } = [];
}

internal sealed class ChatSettings
{
    public string Url { get; set; } = string.Empty;

    public string Model { get; set; } = string.Empty;

    public string? KeyVariable { get; set; }

    /// <summary>
    /// Gets or sets more fields of the request, as the API of the model wants them.
    /// </summary>
    public JsonObject Extra { get; set; } = [];
}
