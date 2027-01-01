# Installs everything which is needed to play: tools, database, server, client, settings and shortcuts on the desktop.
#   powershell -ExecutionPolicy Bypass -File setup.ps1          or double-click 安装.cmd
# It can be repeated: what is there already is left as it is. update.ps1 brings an older installation to the version of this folder.
param(
    [string]$ServerRepository = 'https://github.com/MUnique/OpenMU.git',
    [int]$AdminPort = 80,
    [switch]$Yes,          # don't ask before a program is installed, e.g. when an assistant runs this and the user agreed before
    [switch]$NoShortcuts
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\setup-common.ps1')
$work = Join-Path $env:TEMP ('qiji-setup-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
. (Join-Path $root 'tools\server-common.ps1')

function Write-Step([int]$Number, [string]$Text) { Write-Host "`n[$Number/7] $Text" -ForegroundColor Cyan }

# Better now than after half an hour. The longest path in the folder of the server has 172 characters, and Windows allows 259.
function Test-Place {
    if ($root -match '[^A-Za-z0-9 ()._\\:-]' -or $root.Length -gt 80) {
        throw "这个文件夹的位置里有中文或特殊符号，或者太长：$root`n请把整个文件夹挪到比如 D:\openmu-solo，没有 D 盘就用 C:\openmu-solo，再运行一次。"
    }
    $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($root))).AvailableFreeSpace / 1GB
    if ($free -lt 10) { throw ('这个硬盘只剩 {0:n0} GB，要有 10 GB。请腾出空间，或者把整个文件夹挪到别的硬盘，再运行一次。' -f $free) }
}

New-Item -ItemType Directory -Force $work | Out-Null
try {
    if (-not (Test-Path $server)) { Test-Place }

    Write-Step 1 '检查工具：Git 和 .NET 10 SDK'
    $perl = Get-GitPerl
    if (-not (Get-Command dotnet -ErrorAction SilentlyContinue) -or -not (& dotnet --list-sdks | Where-Object { $_ -like '10.*' })) {
        Install-Program 'Microsoft.DotNet.SDK.10' '.NET 10 SDK' -Use '（编译和运行服务端的工具）'
    }

    Write-Step 2 '准备数据库 PostgreSQL'
    $psql = Find-Psql
    if ($psql -and -not (Test-Path $envFile)) {
        throw "这台电脑已经装过 PostgreSQL。如果这个游戏已经装在别的文件夹里，您是想更新，就把这里的文件全部复制到那个文件夹里盖上，再双击那里的「更新」。如果是别的程序装的，请新建文件 $envFile，写两行：DB_ADMIN_USER=postgres 和 DB_ADMIN_PW=您的数据库密码，再运行一次。"
    }
    if (-not $psql) {
        # When an earlier run was closed while PostgreSQL was being installed, its password is there already.
        if (-not (Test-Path $envFile)) {
            $bytes = New-Object byte[] 24
            [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
            $password = [Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'x'
            New-Item -ItemType Directory -Force (Split-Path $envFile) | Out-Null
            [IO.File]::WriteAllText($envFile, "DB_ADMIN_USER=postgres`r`nDB_ADMIN_PW=$password`r`n")
            & icacls $envFile /inheritance:r /grant:r "$($env:USERNAME):F" '*S-1-5-18:F' '*S-1-5-32-544:F' | Out-Null
        }
        $password = (Get-Content $envFile | Where-Object { $_ -like 'DB_ADMIN_PW=*' } | Select-Object -First 1) -replace '^DB_ADMIN_PW=', ''
        $options = Join-Path $work 'postgres.opt'
        [IO.File]::WriteAllText($options, "mode=unattended`nunattendedmodeui=none`nsuperpassword=$password`nserverport=5432`ndisable-components=pgAdmin,stackbuilder`n")
        try { Install-Program 'PostgreSQL.PostgreSQL.18' 'PostgreSQL 18' @('--override', "--optionfile `"$options`"") -Use '（数据库，您的角色存在里面）' }
        catch {
            # The password is still needed when the program is there in spite of the error.
            if (-not (Find-Psql)) { Remove-Item $envFile }
            throw
        }
        finally { Remove-Item $options -Force -ErrorAction SilentlyContinue }
        $psql = Find-Psql
    }
    Connect-Database
    # The file says that an earlier run created the database, but didn't come to the end.
    $pending = Join-Path $root 'server\setup-pending'
    $isNew = (Test-Path $pending) -or -not (Invoke-Sql 'postgres' @('-A', '-t', '-c', "select 1 from pg_database where datname='openmu'"))

    Write-Step 3 '下载原版服务端，打上我们的补丁并编译，第一次约 5 到 10 分钟'
    if (-not (Test-Path $server)) {
        New-Server "$server.new"
        Move-Item "$server.new" $server
    }
    if (-not (Test-Path (Get-ServerProgram $server))) { Build-Server $server }

    Write-Step 4 '下载游戏客户端，约 900 MB'
    Install-Client $client

    Write-Step 5 '建立游戏数据库，约 1 到 2 分钟'
    if ($isNew) {
        [IO.File]::WriteAllText($pending, '')
        Start-ServerOnce $AdminPort
    }
    else { Write-Host '数据库已经有了，保持原样。' }

    Write-Step 6 '写入设置：经验、掉落、电脑玩家、商店和中文公告'
    if ($isNew) {
        Initialize-Applied
        # A run which was closed in the middle has written some of them, and not every file can run twice.
        $done = @(Invoke-SqlText 'select name from solo.applied')
        Write-Settings @(Get-SettingsFiles | Where-Object { $done -notcontains $_.Name })
        Write-Shops
        Add-PlayerAccount
        Set-ClientLogin
        # The bots don't exist yet, and they will get names which suit them.
        Add-Applied $renamer
        Remove-Item $pending
    }
    else { Write-Host '只有新数据库才写入设置，这次跳过。要把装好的游戏换成新版，运行 update.ps1。' }

    Write-Step 7 '在桌面放快捷方式'
    if (-not $NoShortcuts) {
        $powershell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $launch = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$root\launch.ps1`" -Open"
        $links = @(
            @('开始游戏', $powershell, "$launch game", "$root\MuMain\Main.exe", 0),
            @('管理后台', $powershell, "$launch admin", "$env:SystemRoot\System32\imageres.dll", 109),
            @('命令手册', "$root\命令手册.html", '', '', 0),
            @('恢复存档', $powershell, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$root\restore.ps1`"", "$env:SystemRoot\System32\rstrui.exe", 0)
        )
        foreach ($link in $links) { New-DesktopShortcut @link }
    }

    Write-Host "`n装好了。双击桌面上的「奇迹 - 开始游戏」，您到哪张地图，几秒后就有电脑玩家在那里陆续出现。" -ForegroundColor Green
    if (Select-String -Path (Join-Path $client 'config.ini.template') -Pattern '^RememberMe=1' -Quiet) { Write-Host '账号已经建好，登录画面上也填好了，点“确定”就进去。' }
    Write-Host '第一次玩，先双击「奇迹 - 命令手册」，最前面的「第一次玩」写了怎么建角色、叫队友和用哪些键。'
    if (Test-Path (Join-Path $root 'server\friends-can-join')) { Write-Host "`n别的电脑可以连进来。想关掉，在这个文件夹里运行：" }
    else { Write-Host "`n默认只有这台电脑能进游戏，别人连不进来。想让朋友一起玩，在这个文件夹里运行：" }
    Write-Host '  powershell -ExecutionPolicy Bypass -File friends.ps1'
}
catch {
    Write-Host "`n停在这里：$($_.Exception.Message)" -ForegroundColor Red
    Write-Host '解决以后再运行一次，做完的步骤会跳过。下载中断的话，直接再运行一次就行。'
    Write-Host '看不懂就把这个窗口里的字发给会电脑的朋友或者 AI 助手，也可以到 https://github.com/kouxing2000/openmu-solo/issues 问。'
    exit 1
}
finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
