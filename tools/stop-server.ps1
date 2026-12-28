# Stops the server like two times Ctrl+Break in its window, so that it saves everything before it ends. Ctrl+C would do the
# same, but a server which was started by a program without a window, e.g. by a coding assistant, ignores it.
# Exit codes: 0 it ended, or it wasn't running; 1 there is more than one; 2 somebody plays; 3 it didn't end within a minute.
$server = @(Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
if ($server.Count -eq 0) { 'The server is not running.'; exit 0 }
if ($server.Count -gt 1) { "There are $($server.Count) servers."; exit 1 }
$id = [int]$server[0].ProcessId
$wrapper = Get-CimInstance Win32_Process -Filter "ProcessId=$($server[0].ParentProcessId)"

# The client connects to one of the first two ports, and in the game to one of the others, depending on its version.
$players = @(Get-NetTCPConnection -State Established -OwningProcess $id -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in 44405, 44406, 45901, 45902 })
if ($players.Count -gt 0) { 'Somebody is in the game.'; exit 2 }

Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
using System.Threading;

namespace Qiji
{
    public static class ServerConsole
    {
        private delegate bool Handler(uint type);

        // This process must not end by the same event.
        private static readonly Handler Ignore = delegate { return true; };

        public static void Stop(uint processId)
        {
            FreeConsole();
            if (!AttachConsole(processId)) { return; }
            SetConsoleCtrlHandler(Ignore, true);
            GenerateConsoleCtrlEvent(1, 0);
            Thread.Sleep(1500);
            GenerateConsoleCtrlEvent(1, 0);
            Thread.Sleep(500);
            FreeConsole();
        }

        [DllImport("kernel32.dll")] private static extern bool AttachConsole(uint processId);
        [DllImport("kernel32.dll")] private static extern bool FreeConsole();
        [DllImport("kernel32.dll")] private static extern bool SetConsoleCtrlHandler(Handler handler, bool add);
        [DllImport("kernel32.dll")] private static extern bool GenerateConsoleCtrlEvent(uint type, uint group);
    }
}
'@
$process = Get-Process -Id $id
[Qiji.ServerConsole]::Stop($id)
if (-not $process.WaitForExit(60000)) { exit 3 }

# The window of the server only waits for a key now.
if ($wrapper -and $wrapper.CommandLine -like '*start-server.cmd*') {
    Start-Sleep -Seconds 1
    Stop-Process -Id $wrapper.ProcessId -Force -ErrorAction SilentlyContinue
}
exit 0
