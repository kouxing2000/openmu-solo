# Installs only the game client, to join the server of a friend. The friend gets this command from the invitation which
# friends.ps1 writes. No server, no database, and nothing of this computer is opened for others.
#   powershell -ExecutionPolicy Bypass -File setup-client.ps1 -Address 100.101.102.103
# It can be repeated, also with another address or after an update of this folder: a client which is there is not downloaded again.
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9.-]*$')][string]$Address,   # of the computer with the server
    [ValidateRange(1, 65535)][int]$Port = 44406,
    [switch]$Yes,          # don't ask before Git is installed
    [switch]$NoShortcuts
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\setup-common.ps1')

function Write-Step([int]$Number, [string]$Text) { Write-Host "`n[$Number/4] $Text" -ForegroundColor Cyan }

function Test-Server {
    $connection = New-Object Net.Sockets.TcpClient
    try { return $connection.ConnectAsync($Address, $Port).Wait(5000) }
    catch { return $false }
    finally { $connection.Dispose() }
}

try {
    $client = Join-Path $root 'MuMain'
    if (Get-Process Main -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$client\Main.exe" }) { throw '游戏正开着。请先退出游戏，再运行一次。' }

    Write-Step 1 '检查工具：Git'
    $perl = Get-GitPerl

    Write-Step 2 '下载游戏客户端，约 900 MB'
    Install-Client $client

    Write-Step 3 '换成朋友服务器上的商店和物品'
    Invoke-Program $perl @((Join-Path $root 'tools\shops\make-shops.pl'), (Join-Path $client 'Data\Monsters\Monsters.json'))
    Invoke-Program $perl @((Join-Path $root 'tools\shops\client-items.pl'), (Join-Path $client 'Data\Items'))

    Write-Step 4 '记下服务器的地址，在桌面放快捷方式'
    $arguments = "/u$Address /p$Port"
    [IO.File]::WriteAllText((Join-Path $client 'join.cmd'), "@start `"`" /d `"%~dp0.`" `"%~dp0Main.exe`" $arguments`r`n")
    if (-not $NoShortcuts) { New-DesktopShortcut '去朋友那里玩' (Join-Path $client 'Main.exe') $arguments (Join-Path $client 'Main.exe') 0 -Folder $client -Replace }

    Write-Host "`n装好了。双击桌面上的「奇迹 - 去朋友那里玩」，或者运行 $client\join.cmd。" -ForegroundColor Green
    if (Test-Server) { Write-Host "服务器 ${Address}:$Port 连得上。" }
    else { Write-Host "但是现在连不上服务器 ${Address}:$Port。请看朋友的服务端开了没有、两边的虚拟局域网连上没有。" -ForegroundColor Yellow; exit 2 }
}
catch {
    Write-Host "`n停在这里：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
