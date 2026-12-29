# Shows what is running before and after a test in the game: the database, the server, the client, who plays, and whether
# the server has the latest code. It changes nothing.
#   powershell -NoProfile -ExecutionPolicy Bypass -File .claude\skills\test-in-game\scripts\status.ps1
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$release = Join-Path $root 'OpenMU\src\Startup\bin\Release'
$ports = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | ForEach-Object { $_.Port }

function Show-Line([string]$Name, [string]$Text) { '{0,-10} {1}' -f $Name, $Text }
function Get-OnOff([bool]$On) { if ($On) { 'on' } else { 'off' } }

Show-Line 'database' (Get-OnOff ($ports -contains 5432))
Show-Line 'panel' "$(Get-OnOff ($ports -contains 80)), http://localhost"
Show-Line 'brain' (Get-OnOff ($ports -contains 5077))

$servers = @(Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
if ($servers.Count -eq 0) { Show-Line 'server' 'off' }
foreach ($server in $servers) {
    $state = if ($ports -contains 44406) { 'ready' } else { 'still starting, or without a client port' }
    Show-Line 'server' "$state, process $($server.ProcessId), since $($server.CreationDate.ToString('MM-dd HH:mm'))"
    $players = @(Get-NetTCPConnection -State Established -OwningProcess $server.ProcessId -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalPort -in 44405, 44406, 45901, 45902 })
    Show-Line 'players' "$($players.Count) connections, also from a login screen"
}

$clients = @(Get-CimInstance Win32_Process -Filter "Name='Main.exe'")
if ($clients.Count -eq 0) { Show-Line 'client' 'off' }
foreach ($client in $clients) {
    Show-Line 'client' "process $($client.ProcessId), since $($client.CreationDate.ToString('MM-dd HH:mm')), $($client.ExecutablePath)"
}

# The server runs from this folder, not from the one of the tests.
$built = Get-ChildItem $release -Filter 'MUnique.OpenMU.*.dll' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$folders = New-Object 'Collections.Generic.Queue[IO.DirectoryInfo]'
$folders.Enqueue((New-Object IO.DirectoryInfo (Join-Path $root 'OpenMU\src')))
$source = $null
while ($folders.Count -gt 0) {
    $folder = $folders.Dequeue()
    if (-not $folder.Exists) { continue }
    foreach ($sub in $folder.GetDirectories()) { if ($sub.Name -notin 'bin', 'obj', 'node_modules') { $folders.Enqueue($sub) } }
    foreach ($file in $folder.GetFiles()) {
        if ($file.Extension -in '.cs', '.razor', '.resx', '.csproj', '.props', '.json', '.css' -and $file.Name -ne 'BasicModelConverter.Generated.cs' -and (-not $source -or $file.LastWriteTime -gt $source.LastWriteTime)) { $source = $file }
    }
}
if (-not $built) { Show-Line 'build' 'there is none' }
elseif ($source -and $source.LastWriteTime -gt $built.LastWriteTime) { Show-Line 'build' "OLD: $($source.Name) was changed after it" }
else { Show-Line 'build' "has the latest code, from $($built.LastWriteTime.ToString('MM-dd HH:mm'))" }

$log = Get-ChildItem (Join-Path $release 'logs') -Filter 'log*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($log) { Show-Line 'log' $log.FullName }
