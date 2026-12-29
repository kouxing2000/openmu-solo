# Installs everything which is needed to play: tools, database, server, client, settings and shortcuts on the desktop.
#   powershell -ExecutionPolicy Bypass -File setup.ps1
# It can be repeated: what is there already is left as it is. The settings are only written into a new database.
param(
    [string]$ServerRepository = 'https://github.com/MUnique/OpenMU.git',
    [int]$AdminPort = 80,
    [switch]$Yes,          # don't ask before a program is installed
    [switch]$NoShortcuts
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\setup-common.ps1')
$envFile = Join-Path $root 'server\db.env'
$work = Join-Path $env:TEMP ('qiji-setup-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))

function Write-Step([int]$Number, [string]$Text) { Write-Host "`n[$Number/7] $Text" -ForegroundColor Cyan }

function Find-Psql {
    Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe" -ErrorAction SilentlyContinue |
        Sort-Object { [int]$_.Directory.Parent.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
}

function Invoke-Sql([string]$Database, [string[]]$Arguments) {
    Invoke-Program $psql (@('-h', $databaseHost, '-p', $databasePort, '-U', $env:DB_ADMIN_USER, '-d', $Database, '-w', '-q', '-v', 'ON_ERROR_STOP=1') + $Arguments)
}

New-Item -ItemType Directory -Force $work | Out-Null
try {
    Write-Step 1 '检查工具：Git 和 .NET 10 SDK'
    $perl = Get-GitPerl
    if (-not (Get-Command dotnet -ErrorAction SilentlyContinue) -or -not (& dotnet --list-sdks | Where-Object { $_ -like '10.*' })) {
        Install-Program 'Microsoft.DotNet.SDK.10' '.NET 10 SDK'
    }

    Write-Step 2 '准备数据库 PostgreSQL'
    $psql = Find-Psql
    if (-not (Test-Path $envFile)) {
        if ($psql) { throw "这台电脑已经装过 PostgreSQL。请新建文件 $envFile，写两行：DB_ADMIN_USER=postgres 和 DB_ADMIN_PW=您的数据库密码，再运行一次。" }
        $bytes = New-Object byte[] 24
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        $password = [Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'x'
        New-Item -ItemType Directory -Force (Split-Path $envFile) | Out-Null
        [IO.File]::WriteAllText($envFile, "DB_ADMIN_USER=postgres`r`nDB_ADMIN_PW=$password`r`n")
        & icacls $envFile /inheritance:r /grant:r "$($env:USERNAME):F" '*S-1-5-18:F' '*S-1-5-32-544:F' | Out-Null
        $options = Join-Path $work 'postgres.opt'
        [IO.File]::WriteAllText($options, "mode=unattended`nunattendedmodeui=none`nsuperpassword=$password`nserverport=5432`ndisable-components=pgAdmin,stackbuilder`n")
        try { Install-Program 'PostgreSQL.PostgreSQL.18' 'PostgreSQL 18' @('--override', "--optionfile `"$options`"") }
        catch { Remove-Item $envFile; throw }
        finally { Remove-Item $options -Force -ErrorAction SilentlyContinue }
        $psql = Find-Psql
    }
    if (-not $psql) { throw '没有找到 PostgreSQL。' }
    foreach ($line in Get-Content $envFile) { if ($line -match '^\s*([A-Z_]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2].Trim() } }
    $env:PGPASSWORD = $env:DB_ADMIN_PW
    $env:PGCLIENTENCODING = 'UTF8'
    $databaseHost, $databasePort = 'localhost', '5432'
    if ($env:DB_HOST) { $databaseHost, $databasePort = ($env:DB_HOST + ':5432').Split(':')[0, 1] }
    # The file says that an earlier run created the database, but didn't come to the end.
    $pending = Join-Path $root 'server\setup-pending'
    $isNew = (Test-Path $pending) -or -not (Invoke-Sql 'postgres' @('-A', '-t', '-c', "select 1 from pg_database where datname='openmu'"))

    Write-Step 3 '下载原版服务端，打上我们的补丁并编译，第一次约 5 到 10 分钟'
    $server = Join-Path $root 'OpenMU'
    $program = Join-Path $server 'src\Startup\bin\Release\MUnique.OpenMU.Startup.dll'
    if (-not (Test-Path $server)) {
        # The original server at the version which our patches were made for, and then the patches.
        $changes = Join-Path $root 'patches\openmu'
        $source = "$server.new"
        if (Test-Path $source) { Remove-Item $source -Recurse -Force }
        Invoke-Program 'git' @('init', '-q', $source)
        Invoke-Program 'git' @('-C', $source, 'config', 'core.longpaths', 'true')
        Invoke-Program 'git' @('-C', $source, 'remote', 'add', 'origin', $ServerRepository)
        Invoke-Program 'git' @('-C', $source, 'fetch', '--depth', '1', 'origin', (Get-Content "$changes\base.txt").Trim())
        Invoke-Program 'git' @('-C', $source, 'checkout', '-q', '-B', 'main', 'FETCH_HEAD')
        Invoke-Program 'git' (@('-C', $source, 'apply', '--index', '--whitespace=nowarn') + @(Get-ChildItem "$changes\*.patch" | Sort-Object Name | Select-Object -ExpandProperty FullName))
        Move-Item $source $server
    }
    if (-not (Test-Path $program)) {
        Invoke-Program 'dotnet' @('build', (Join-Path $server 'src\Startup\MUnique.OpenMU.Startup.csproj'), '-c', 'Release', '-p:ci=true', '-v:q', '-nologo', '-clp:ErrorsOnly;Summary')
    }

    Write-Step 4 '下载游戏客户端，约 900 MB'
    $client = Join-Path $root 'MuMain'
    Install-Client $client

    Write-Step 5 '建立游戏数据库，约 1 到 2 分钟'
    if ($isNew) {
        [IO.File]::WriteAllText($pending, '')
        $env:ASPNETCORE_URLS = "http://localhost:$AdminPort"
        $env:LISTEN_IP = '127.0.0.1'
        $log = Join-Path $root 'server\first-start.log'
        $process = Start-Process dotnet -ArgumentList 'MUnique.OpenMU.Startup.dll', '-resolveIP:loopback' -WorkingDirectory (Split-Path $program) -WindowStyle Hidden -RedirectStandardOutput $log -PassThru
        try {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            while (-not (Select-String -Path $log -Pattern 'Host started' -Quiet -ErrorAction SilentlyContinue)) {
                if ($process.HasExited -or $watch.Elapsed.TotalMinutes -gt 8) { throw "服务端第一次启动失败，原因见 $log" }
                Start-Sleep 2
            }
        }
        finally { if (-not $process.HasExited) { Stop-Process -Id $process.Id; $process.WaitForExit() } }
    }
    else { Write-Host '数据库已经有了，保持原样。' }

    Write-Step 6 '写入设置：经验、掉落、电脑玩家、商店和中文公告'
    if ($isNew) {
        foreach ($file in Get-ChildItem (Join-Path $root 'server\settings\*.sql') | Sort-Object Name) {
            Write-Host "  $($file.Name)"
            Invoke-Sql 'openmu' @('-f', $file.FullName)
        }

        $items, $shops, $texts, $textSql = 'items.txt', 'shops.sql', 'texts.txt', 'texts.sql' | ForEach-Object { Join-Path $work $_ }
        Invoke-Sql 'openmu' @('-A', '-t', '-F', '|', '-f', (Join-Path $root 'tools\shops\items.sql'), '-o', $items)
        $monsters = Join-Path $client 'Data\Monsters\Monsters.json'
        Invoke-Program $perl @((Join-Path $root 'tools\shops\make-shops.pl'), $items, $shops, $monsters) | Out-Null
        Invoke-Program $perl @((Join-Path $root 'tools\shops\client-items.pl'), (Join-Path $client 'Data\Items')) | Out-Null
        Invoke-Sql 'openmu' @('-f', $shops)

        # Only the line breaks are removed. The type jsonb would sort the properties, but the server needs "$id" as the first one.
        $query = Join-Path $work 'texts-query.sql'
        [IO.File]::WriteAllText($query, "select `"Id`"||E'\t'||translate(`"CustomConfiguration`", E'\r\n', '') from config.`"PlugInConfiguration`" where `"CustomConfiguration`" like '{%';")
        Invoke-Sql 'openmu' @('-A', '-t', '-f', $query, '-o', $texts)
        $zh = Join-Path $root 'tools\zh-client'
        Invoke-Program $perl @("$zh\server-texts.pl", "$zh\server-texts.tsv", $texts, $textSql) | Out-Null
        Invoke-Sql 'openmu' @('-f', $textSql)
        Remove-Item $pending
    }
    else { Write-Host '只有新数据库才写入设置，这次跳过。' }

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
    if (Test-Path (Join-Path $root 'server\friends-can-join')) { Write-Host "`n别的电脑可以连进来。想关掉，在这个文件夹里运行：" }
    else { Write-Host "`n默认只有这台电脑能进游戏，别人连不进来。想让朋友一起玩，在这个文件夹里运行：" }
    Write-Host '  powershell -ExecutionPolicy Bypass -File friends.ps1'
}
catch {
    Write-Host "`n停在这里：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
