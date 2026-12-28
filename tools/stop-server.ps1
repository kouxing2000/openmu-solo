# Stops the server like two times Ctrl+C in its window, so that it saves everything before it ends.
# Exit codes: 0 it ended, or it wasn't running; 1 there is more than one; 2 somebody plays; 3 it didn't end within a minute.
$server = @(Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
if ($server.Count -eq 0) { 'The server is not running.'; exit 0 }
if ($server.Count -gt 1) { "There are $($server.Count) servers."; exit 1 }
$id = [int]$server[0].ProcessId
$wrapper = Get-CimInstance Win32_Process -Filter "ProcessId=$($server[0].ParentProcessId)"

$players = @(Get-NetTCPConnection -State Established -OwningProcess $id -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in 44405, 44406, 45901 })
if ($players.Count -gt 0) { 'Somebody is in the game.'; exit 2 }

Add-Type -Namespace Qiji -Name Console -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool AttachConsole(uint processId);
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool FreeConsole();
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool SetConsoleCtrlHandler(System.IntPtr handler, bool add);
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool GenerateConsoleCtrlEvent(uint type, uint group);
'@
$process = Get-Process -Id $id
[void][Qiji.Console]::FreeConsole()
if ([Qiji.Console]::AttachConsole([uint32]$id)) {
    # This process must not end by the same event.
    [void][Qiji.Console]::SetConsoleCtrlHandler([IntPtr]::Zero, $true)
    [void][Qiji.Console]::GenerateConsoleCtrlEvent(0, 0)
    Start-Sleep -Milliseconds 1500
    [void][Qiji.Console]::GenerateConsoleCtrlEvent(0, 0)
    Start-Sleep -Milliseconds 500
    [void][Qiji.Console]::FreeConsole()
}
if (-not $process.WaitForExit(60000)) { exit 3 }

# The window of the server only waits for a key now.
if ($wrapper -and $wrapper.CommandLine -like '*start-server.cmd*') {
    Start-Sleep -Seconds 1
    Stop-Process -Id $wrapper.ProcessId -Force -ErrorAction SilentlyContinue
}
exit 0
