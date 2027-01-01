# Brings an installed game to the version of this folder: server, settings, shops, items of the client, and the bots.
#   powershell -ExecutionPolicy Bypass -File update.ps1
# Get the new files first: git pull, or unpack the new ZIP file over this folder.
# The characters stay. The new server is built while the old one still runs; then the server stops, the save is backed up,
# and it gets the settings which it doesn't have yet. It can be repeated, also after it stopped in the middle.
param(
    [string]$ServerRepository = 'https://github.com/MUnique/OpenMU.git',
    [int]$AdminPort = 80,
    [switch]$Check,    # only shows what is new
    [switch]$Yes,      # doesn't ask before
    [switch]$Separate  # for tests: this folder has its own database, so the server of this computer is left alone
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\setup-common.ps1')
$work = Join-Path $env:TEMP ('qiji-update-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
. (Join-Path $root 'tools\server-common.ps1')
$backups = Join-Path $root 'server\backups'
$newServer, $oldServer = "$server.new", "$server.old"
$mutex = New-Object Threading.Mutex($false, 'Local\QijiServerLauncher')
$encoding = [Console]::OutputEncoding
$owned, $stopped, $backup, $isDone = $false, $false, '', $false

function Write-Step([string]$Text) { Write-Host "`n$Text" -ForegroundColor Cyan }

# Builds the new server next to the old one. What somebody changed in the old one comes along, or nothing is replaced.
function Update-NewServer($Own) {
    $target = "$(Get-ServerVersion) $($Own.Tree)".Trim()
    $stampFile = Get-ServerStampFile $newServer
    $stamp = Get-Stamp $stampFile
    if ($stamp -eq "$target built") { return }

    Write-Step '准备新的服务端'
    # After a conflict somebody works in this folder, so the next run goes on with it.
    if (-not $Own -or $stamp -ne $target) {
        if ($stamp -match ' [0-9a-f]{40}') {
            $aside = "$server.old-$(Get-Date -Format 'yyyyMMdd-HHmmss')-merge"
            Move-Item $newServer $aside
            Write-Host "  上次没合完的留在 $(Split-Path $aside -Leaf)，这次从头来"
        }
        New-Server $newServer
        if ($Own) {
            [IO.File]::WriteAllText($stampFile, $target)
            Get-Git $newServer @('fetch', '-q', '--no-tags', $server, '+refs/solo/own:refs/solo/own')
            Add-OwnChanges $newServer
        }
    }
    $help = '现在的游戏没有动，还能接着玩。请在 OpenMU.new 里改好（可以把这段话交给您的 AI 助手），再运行一次，会接着做。'
    if ($Own) {
        $unmerged = Get-UnmergedFiles $newServer
        if ($unmerged) { throw "您自己改的和新版改的是同一个地方，没法自动合到一起：$($unmerged -join '，')。$help 改好一个文件，就在 OpenMU.new 里对它运行 git add。" }
    }
    try { Build-Server $newServer }
    catch {
        if ($Own) { throw "您自己改的代码已经带到新版里，但是编译不过，错误写在上面。$help" }
        throw
    }
    # An update which stops after this doesn't need to build it again.
    [IO.File]::WriteAllText($stampFile, "$target built")
}

# The files which the save has already. A save from before the list existed shows it by what the files left in it.
function Get-AppliedSettings {
    if (Invoke-SqlText "select 1 from information_schema.tables where table_schema='solo' and table_name='applied'") {
        return @(Invoke-SqlText 'select name from solo.applied')
    }
    $found = @(Invoke-Sql 'openmu' @('-A', '-t', '-F', ' ', '-f', (Join-Path $root 'tools\old-saves.sql')) | ForEach-Object { , $_.Split(' ') })
    if (-not ($found | Where-Object { $_[1] -eq 't' })) { throw '这个存档不是用这里的 setup.ps1 装的，没法更新。' }
    return @($found | Where-Object { $_[1] -eq 't' } | ForEach-Object { $_[0] })
}

function Test-ServerRunning {
    if ($Separate) { return $false }
    return [bool](Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
}

# Asks as long as somebody plays, also on the computer of a friend.
function Stop-Game {
    while ($true) {
        $playing = [bool](Get-Process Main -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$client\*" })
        if (-not $playing) {
            if (-not (Test-ServerRunning)) { return }
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\stop-server.ps1') | Out-Null
            if ($LASTEXITCODE -eq 0) { $script:stopped = $true; return }
            if ($LASTEXITCODE -ne 2) { throw '服务端没有关掉。请自己关掉「OpenMU Server」窗口，再运行一次。' }
        }
        if ($Yes) { throw '还有人在游戏里。请先退出游戏，再运行一次。' }
        [void](Read-Host '新版准备好了，但是还有人在游戏里。请退出游戏，然后按回车')
    }
}

function Save-Everything {
    $time = Get-Date -Format 'yyyyMMdd-HHmmss'
    New-Item -ItemType Directory -Force $backups | Out-Null
    $name = "openmu-$time-before-update.dump"
    Invoke-Program (Join-Path (Split-Path $psql) 'pg_dump.exe') @('-h', $databaseHost, '-p', $databasePort, '-U', $env:DB_ADMIN_USER, '-w', '-Fc', '-f', (Join-Path $backups "$name.part"), 'openmu')
    Rename-Item (Join-Path $backups "$name.part") $name
    $folder = Join-Path $backups "client-$time-before-update"
    New-Item -ItemType Directory $folder | Out-Null
    foreach ($part in 'Items', 'Local', 'Monsters') { Copy-Item (Join-Path $client "Data\$part") $folder -Recurse }
    return $name
}

function Switch-Server {
    if (Test-Path $oldServer) { $script:oldServer = "$server.old-$(Get-Date -Format 'yyyyMMdd-HHmmss')" }
    Move-Item $server $oldServer
    try { Move-Item $newServer $server }
    catch { Move-Item $oldServer $server; throw }
    # The admin panel finds its pictures and styles by these files, which contain the folder where it was built.
    foreach ($file in Get-ChildItem (Split-Path (Get-ServerProgram $server)) -Filter '*.staticwebassets.runtime.json') {
        $text = [IO.File]::ReadAllText($file.FullName)
        [IO.File]::WriteAllText($file.FullName, $text.Replace($newServer.Replace('\', '\\') + '\\', $server.Replace('\', '\\') + '\\'))
    }
}

# Gives the bots a name which suits their gender, if it doesn't yet. The new names are saved next to the backup.
function Rename-Bots {
    $folder = Join-Path $root 'server\settings\bot-names'
    $list, $sql = (Join-Path $work 'bots.txt'), (Join-Path $work 'rename.sql')
    Invoke-Sql 'openmu' @('-A', '-t', '-F', ' ', '-f', (Join-Path $folder 'bots.sql'), '-o', $list)
    $teammates = @(Invoke-SqlText 'select distinct b."Name" from friend."Friend" f join data."Character" b on b."Id"=f."FriendId" join data."Account" ba on ba."Id"=b."AccountId" and ba."IsBot" join data."Character" c on c."Id"=f."CharacterId" join data."Account" ca on ca."Id"=c."AccountId" and not ca."IsBot"')
    $text = (Invoke-Program $perl @((Join-Path $folder 'rename.pl'), $list, '0', "$(Get-Random -Maximum 100000)")) -join "`n"
    if ($text) {
        [IO.File]::WriteAllText($sql, $text)
        Invoke-Sql 'openmu' @('-f', $sql)
        $pairs = @([regex]::Matches($text, "(?m)^    \('([^']+)', '([^']+)'\)") | ForEach-Object { , @($_.Groups[1].Value, $_.Groups[2].Value) })
        $file = Join-Path $backups "新名字-$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"
        [IO.File]::WriteAllLines($file, [string[]]@($pairs | ForEach-Object { "$($_[0]) → $($_[1])" }), (New-Object Text.UTF8Encoding $true))
        Write-Host "  $($pairs.Count) 位改了名，全部名单在 $file"
        $own = @($pairs | Where-Object { $teammates -ccontains $_[0] } | ForEach-Object { "$($_[0]) → $($_[1])" })
        if ($own) { Write-Host "  固定班底里改名的：$($own -join '，')" }
    }
    Add-Applied $renamer
}

New-Item -ItemType Directory -Force $work | Out-Null
try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    if (-not (Test-Path $envFile) -or -not (Test-Path $server) -or -not (Test-Path (Join-Path $client 'Main.exe')) -or (Test-Path (Join-Path $root 'server\setup-pending'))) {
        throw '这个文件夹里没有装好的游戏。游戏在别的文件夹里的话，把这里的文件全部复制过去盖上，再双击那里的「更新」。还没有装过的话，双击「安装」。'
    }
    $perl = Get-GitPerl
    Connect-Database

    $isOwn = Test-OwnSource $server
    $newProgram = -not $isOwn -and (Get-Stamp (Get-ServerStampFile $server)) -ne (Get-ServerVersion)
    $own = if ($newProgram -and (Test-Path (Join-Path $server '.git'))) { Save-OwnChanges $server 'src/Persistence/EntityFramework/Model/BasicModelConverter.Generated.cs', 'src/Web/Map/wwwroot/js' }
    $applied = Get-AppliedSettings
    $files = @(Get-SettingsFiles | Where-Object { $applied -notcontains $_.Name })
    $newNames = $applied -notcontains $renamer
    $newShops = $files -or (Get-Stamp $clientStampFile) -ne (Get-ShopsVersion) -or
        -not (($applied -contains 'shops') -and (Invoke-SqlText "select 1 from solo.applied where name='shops' and version='$(Get-ShopsVersion)'"))

    # Only who has our own client gets the new one.
    $newClient = (Test-Path $programStampFile) -and (Get-Stamp $programStampFile) -ne (Get-ClientVersion)

    if (-not ($newProgram -or $files -or $newShops -or $newNames -or $newClient)) {
        Write-Host '已经是这个版本，没有要更新的。' -ForegroundColor Green
        if ($isOwn) { Write-Host 'OpenMU 是您自己管理的源码，是不是最新的，这里没有检查。' }
        exit 0
    }

    Write-Host '这次要更新：'
    if ($newProgram) { Write-Host '  服务端程序：下载、打补丁、编译，约 5 到 10 分钟，这时还能接着玩' }
    if ($own) {
        Write-Host "  您自己改过服务端的 $($own.Files.Count) 个文件，会一起带到新版里。合不上或者编译不过，就停下来，不换：" -ForegroundColor Yellow
        $own.Files | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
        if ($own.Files.Count -gt 10) { Write-Host '    …' }
    }
    if ($files) { Write-Host "  $($files.Count) 份设置，从 $($files[0].Name.Substring(0, 10)) 到 $($files[-1].Name.Substring(0, 10))，每份改什么写在 server\settings 里那个文件的开头" }
    if ($newShops) { Write-Host '  勇者大陆的商店、客户端的物品数据和中文公告' }
    if ($newClient) { Write-Host '  中文客户端：最后再编译，约几分钟到半小时，您自己改过的也一起带上' }
    if ($newNames) { Write-Host '  名字和性别不合适的电脑玩家：改名，路线和装备不变' }
    if ($isOwn) { Write-Host '  OpenMU 是您自己管理的源码，不动它。请先合并新版的补丁、编译好，再更新下面的设置' -ForegroundColor Yellow }
    Write-Host '角色、等级和装备都保留，动手前先备份。'
    if ($files -or $newShops) { Write-Host '您在管理后台改过的倍率、掉落和价格，如果上面的设置也写了同一项，会换成新版的。' }
    if ($Check) { exit 0 }
    if (-not $Yes -and (Read-Host '现在更新吗？(y/n)') -ne 'y') { Write-Host '没有更新。'; exit 0 }

    if ($newProgram) { Update-NewServer $own }

    # The shortcut of the game uses the same lock, so it can't start the server in the meantime.
    if (-not $Separate) {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { throw '服务端正在启动，请等一会儿再试。' }
    }

    Write-Step '关服务端，备份存档'
    Stop-Game
    $backup = Save-Everything
    Write-Host "  $backup"

    if ($newProgram) {
        Write-Step '换上新的服务端'
        Switch-Server
        [IO.File]::WriteAllText((Get-ServerStampFile $server), (Get-ServerVersion))
    }
    # The settings also need this after an update which stopped here, and a start without changes does no harm.
    if ($newProgram -or $files) { Start-ServerOnce $AdminPort }

    Write-Step '写入新的设置'
    if (-not (Invoke-SqlText "select 1 from information_schema.tables where table_schema='solo' and table_name='applied'")) {
        Initialize-Applied
        foreach ($name in $applied) { Add-Applied $name }
    }
    if ($files) { Write-Settings $files }
    if ($newShops) { Write-Shops }
    if ($newNames) { Rename-Bots }

    if ($stopped) {
        Write-Step '启动服务端'
        Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList "/c `"`"$(Join-Path $root 'start-server.cmd')`"`"" -WorkingDirectory $root -WindowStyle Minimized
        $stopped = $false
    }
    $isDone = $true
    Write-Host "`n更新好了，可以进游戏了。" -ForegroundColor Green
    if ($newProgram) { Write-Host "旧的服务端留在 $(Split-Path $oldServer -Leaf)，玩过没问题再删掉它。" }
    if ($own) { Write-Host '您自己改的已经在新版里，在 OpenMU 里运行 git diff solo-base 就能看到。您自己的提交记录只在旧的那份里。' }
    if ((Test-Path $clientSource) -and -not (Test-Path $programStampFile)) { Write-Host '您的客户端是自己编译的。新版可能也改了客户端，请双击「中文客户端」再编译一次。' }
    if (Test-Path (Join-Path $root 'server\friends-can-join')) { Write-Host '朋友的电脑也要换上新文件，再运行一次 setup-client.ps1，否则他看到的价格和物品不对。' }
}
catch {
    Write-Host "`n停在这里：$($_.Exception.Message)" -ForegroundColor Red
    if ($backup) {
        Write-Host "更新前的存档在 server\backups\$backup。解决以后再运行一次，会接着做。"
        Write-Host '想回到旧版，见 docs\安装说明.md 的「更新」。'
    }
    elseif ($stopped) { Write-Host '服务端已经关掉，存档没有动。双击「奇迹 - 开始游戏」会再启动它。' }
    exit 1
}
finally {
    if ($owned) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
    [Console]::OutputEncoding = $encoding
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}

# The client comes last, because it takes the longest and the game also works with the old one.
if ($newClient) {
    Write-Step '编译新的中文客户端。这时可以先玩，装进去之前再退出游戏'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $root 'zh-client.ps1')) + @(if ($Yes) { '-Yes' })
    & powershell.exe @arguments
    if ($LASTEXITCODE -ne 0) { Write-Host '服务端、设置和存档都更新好了，只有客户端还是旧的，可以接着玩。' -ForegroundColor Yellow; exit 1 }
}
