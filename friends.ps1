# Lets friends on other computers join the game, or closes it again. A new installation only accepts this computer.
#   powershell -ExecutionPolicy Bypass -File friends.ps1            shows the current state and asks
#   powershell -ExecutionPolicy Bypass -File friends.ps1 on         opens it, off closes it
#   powershell -ExecutionPolicy Bypass -File friends.ps1 invite -Account name
#                                                                   writes an invitation, which an assistant can follow to
#                                                                   install the client on the computer of the friend
# The admin panel and the database are never opened.
param(
    [ValidateSet('on', 'off', 'invite')][string]$Mode,
    [ValidatePattern('^([A-Za-z0-9][A-Za-z0-9.-]*)?$')][string]$Address,   # of this computer for the friends, when it's not the one which is found
    [string]$Account   # the account of the friend in the game, for the invitation
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$switchFile = Join-Path $root 'server\friends-can-join'    # start-server.cmd looks for it
$envFile = Join-Path $root 'server\db.env'
$joinFile = Join-Path $root 'MuMain\join.cmd'
$serverPort = 44406
$repository = 'https://github.com/kouxing2000/openmu-solo'

function Test-ServerPort {
    return [bool]([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq $serverPort })
}

function Test-ServerRunning {
    return [bool](Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
}

# The input goes through a pipe, so a password never appears in the list of processes.
function Invoke-Sql([string]$Sql) {
    $result = $Sql | & $psql -h $databaseHost -p $databasePort -U $env:DB_ADMIN_USER -d openmu -w -q -A -t -v ON_ERROR_STOP=1 -f -
    if ($LASTEXITCODE -ne 0) { throw '数据库没有回应。请看上面的原因。' }
    return $result
}

# Where friends can reach this computer. A virtual network comes first: nobody installs it without friends elsewhere.
function Get-OwnAddresses {
    $all = foreach ($ip in Get-NetIPAddress -AddressFamily IPv4 -AddressState Preferred -ErrorAction SilentlyContinue) {
        $kind, $name, $order = switch -Wildcard ($ip.InterfaceAlias) {
            'Tailscale*' { 'tailscale', 'Tailscale', 0; break }
            'ZeroTier*' { 'zerotier', 'ZeroTier', 1; break }
            'Radmin VPN*' { 'other', 'Radmin VPN', 2; break }
            'Hamachi*' { 'other', 'Hamachi', 2; break }
            default { if (Get-NetRoute -InterfaceIndex $ip.InterfaceIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue) { 'lan', '局域网', 3 } }
        }
        if ($kind) { [pscustomobject]@{ Address = $ip.IPAddress; Kind = $kind; Name = $name; Order = $order; Interface = $ip.InterfaceAlias } }
    }
    return @($all | Sort-Object Order)
}

# The client of the friend needs the shops and items of this server. So the invitation names a version which everybody can
# download, and which has the same scripts for the client as this folder.
function Get-PublicVersion {
    if (-not (Test-Path (Join-Path $root '.git')) -or -not (Get-Command git -ErrorAction SilentlyContinue)) { return 'main' }
    & git -C $root fetch -q $repository main
    if ($LASTEXITCODE -ne 0) { throw '没有连上 GitHub，不知道朋友能下载哪个版本。' }
    $version = & git -C $root merge-base HEAD FETCH_HEAD
    & git -C $root diff --quiet "$version" -- setup-client.ps1 tools/setup-common.ps1 tools/shops
    if ($LASTEXITCODE -ne 0) { throw '这台电脑上的商店和物品比 GitHub 上的新，朋友下载不到一样的。请先把改动推送上去。' }
    return $version
}

function Write-Invitation {
    if (-not $isOpen) { throw '现在别人还连不进来。请先运行 friends.ps1 on。' }
    if (-not (Test-ServerPort)) { throw '服务端没有开。请先双击「奇迹 - 开始游戏」。' }
    if (-not $Account) { $script:Account = Read-Host '朋友的账号名' }
    if ($Account -notmatch '^[A-Za-z0-9]{1,10}$') { throw '账号名是 1 到 10 个字母或数字。' }
    $state = Invoke-CryptSql "select `"State`"||' '||(`"PasswordHash`"=crypt(`"LoginName`", `"PasswordHash`")) from data.`"Account`" where `"LoginName`"='$Account' and not `"IsBot`""
    if (-not $state) { throw "没有账号 $Account。请先双击「奇迹 - 管理后台」，在账号页面建一个，大小写要一样。" }
    if ($state -match '^[23] ') { throw "$Account 是 GM 账号，能改别人的角色。请给朋友建一个普通账号。" }
    if ($state -match 'true$') { Write-Host "提醒：$Account 的密码和账号名一样，谁都猜得到，最好换一个。" -ForegroundColor Yellow }

    $found = if ($Address) { $addresses | Where-Object { $_.Address -eq $Address } | Select-Object -First 1 } else { $addresses | Select-Object -First 1 }
    $kind = if ($found) { $found.Kind } else { 'other' }
    if (-not $Address -and -not $found) { throw '这台电脑没有连着网络，连上以后请再运行一次。' }
    $network = if ($found -and $found.Interface -match '\[([0-9a-f]{16})\]') { $Matches[1] } else { '（我另外告诉您）' }

    $text = [IO.File]::ReadAllText((Join-Path $root 'docs\邀请模板.md'))
    $text = [regex]::Replace($text, '(?s)\{\{#(\w+)\}\}(\r?\n)?(.*?)\{\{/\}\}(\r?\n)?', { param($m) if ($m.Groups[1].Value -eq $kind) { $m.Groups[3].Value } else { '' } })
    $values = @{ DATE = (Get-Date -Format 'yyyy-MM-dd'); ACCOUNT = $Account; ADDRESS = $(if ($Address) { $Address } else { $found.Address })
        PORT = "$serverPort"; NETWORK = $network; REPOSITORY = $repository; COMMIT = (Get-PublicVersion) }
    foreach ($name in $values.Keys) { $text = $text.Replace("{{$name}}", $values[$name]) }
    $file = Join-Path $root "邀请-$Account.md"
    [IO.File]::WriteAllText($file, $text)

    Write-Host "`n写好了：$file" -ForegroundColor Green
    Write-Host "里面的地址是 $($values.ADDRESS)$(if ($found) { "（$($found.Name)）" })。把这个文件发给朋友，密码另外告诉他，不要写进去。"
    if ($kind -eq 'tailscale') { Write-Host '再到 https://login.tailscale.com/admin/machines 分享这台电脑，把分享链接也发给他。链接和密码一样，只给他一个人。' }
    if ($kind -eq 'zerotier') { Write-Host '他加入以后，到 https://my.zerotier.com 同意他的电脑。' }
    if ($kind -eq 'lan') { Write-Host '这是局域网的地址，只有连着同一个网络的人能用。朋友在别处的话，先装 Tailscale 再写一份。' -ForegroundColor Yellow }
}

# The encryption of the passwords comes with PostgreSQL. It's only switched on for this query, the database stays as it is.
function Invoke-CryptSql([string]$Query) { return Invoke-Sql "begin; set client_min_messages=error; create extension if not exists pgcrypto; $Query; rollback;" }

try {
    if (-not (Test-Path $envFile)) { throw "没有找到数据库设置：$envFile。请先运行 setup.ps1。" }
    foreach ($line in Get-Content $envFile) { if ($line -match '^\s*([A-Z_]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2].Trim() } }
    $env:PGPASSWORD = $env:DB_ADMIN_PW
    $env:PGCLIENTENCODING = 'UTF8'
    $databaseHost, $databasePort = 'localhost', '5432'
    if ($env:DB_HOST) { $databaseHost, $databasePort = ($env:DB_HOST + ':5432').Split(':')[0, 1] }
    $psql = Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe" -ErrorAction SilentlyContinue |
        Sort-Object { [int]$_.Directory.Parent.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
    if (-not $psql) { throw '没有找到 PostgreSQL。请先运行 setup.ps1。' }

    $isOpen = Test-Path $switchFile
    Write-Host $(if ($isOpen) { '现在：别的电脑可以连进来。' } else { '现在：只有这台电脑能进游戏，别人连不进来。' }) -ForegroundColor Cyan
    $addresses = Get-OwnAddresses
    if ($Mode -eq 'invite') { Write-Invitation; exit 0 }
    if (-not $Mode) {
        $question = if ($isOpen) { '要关掉，只留这台电脑吗？(y/n)' } else { '要打开，让朋友加入吗？(y/n)' }
        if ((Read-Host $question) -ne 'y') { exit 0 }
        $Mode = if ($isOpen) { 'off' } else { 'on' }
    }

    $change = ''
    if ($Mode -eq 'on') {
        $names = @(Invoke-CryptSql 'select "LoginName" from data."Account" where not "IsBot" and "PasswordHash"=crypt("LoginName", "PasswordHash") order by 1')
        if ($names.Count -gt 0) {
            Write-Host "`n这 $($names.Count) 个账号的密码和账号名一样，谁都猜得到，里面可能有 GM 账号：" -ForegroundColor Yellow
            Write-Host "  $($names -join ', ')"
            do { $password = Read-Host '给它们设一个新密码，4 到 10 个字母或数字（直接回车就不改）' } until ($password -match '^([A-Za-z0-9]{4,10})?$')
            if ($password) {
                $hash = Invoke-CryptSql "select crypt('$password', gen_salt('bf', 11))"
                $list = ($names | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ','
                $change = "update data.`"Account`" set `"PasswordHash`"='$hash' where `"LoginName`" in ($list);"
            }
        }
    }

    # The shortcut of the game uses the same lock, so it can't start the server in the meantime.
    $mutex = New-Object Threading.Mutex($false, 'Local\QijiServerLauncher')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { throw '服务端正在启动，请等一会儿再试。' }
        # Only the address for the friends is new: nobody has to leave the game for that.
        $wasRunning = (($Mode -eq 'on') -ne $isOpen -or $change) -and (Test-ServerRunning)
        if ($wasRunning) {
            Write-Host "`n正在关服务端，让它存好所有人的进度，约 30 秒…"
            $reason = & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\stop-server.ps1')
            if ($LASTEXITCODE -eq 2) { throw '还有人在游戏里。请先退出游戏，再试一次。' }
            if ($LASTEXITCODE -ne 0) { throw "服务端没有关掉。请自己关掉「OpenMU Server」窗口，再试一次。（$reason）" }
        }

        if ($Mode -eq 'on') {
            if ($change) { [void](Invoke-Sql $change) }
            [IO.File]::WriteAllText($switchFile, '')
            if (-not $isOpen) { Write-Host "`n服务端启动时，Windows 如果问要不要允许 .NET Host 访问网络，请点「允许」。" -ForegroundColor Yellow }
        }
        else { Remove-Item $switchFile, $joinFile -Force -ErrorAction SilentlyContinue }

        if ($wasRunning) {
            Write-Host '正在启动服务端，约 40 秒…'
            Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList "/c `"`"$(Join-Path $root 'start-server.cmd')`"`"" -WorkingDirectory $root -WindowStyle Minimized
            $watch = [Diagnostics.Stopwatch]::StartNew()
            while (-not (Test-ServerPort)) {
                if ($watch.Elapsed.TotalSeconds -gt 180) { throw '已经改好，但服务端没有在 3 分钟内启动。请看任务栏里的「OpenMU Server」窗口。' }
                Start-Sleep -Milliseconds 500
            }
        }
    }
    finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }

    if ($Mode -eq 'off') { Write-Host "`n关好了，只有这台电脑能进游戏。" -ForegroundColor Green; exit 0 }

    if (-not $Address) { $Address = $addresses | Select-Object -First 1 -ExpandProperty Address }
    Write-Host "`n打开了。" -ForegroundColor Green
    if ($change -and $names -contains 'player') { Write-Host '您自己的账号 player 也换成了新密码。下次登录时输入一次，游戏会记住。' -ForegroundColor Yellow }
    if (-not $Address) { Write-Host '这台电脑没有连着网络，连上以后请再运行一次。'; exit 0 }
    [IO.File]::WriteAllText($joinFile, "@start `"`" /d `"%~dp0.`" `"%~dp0Main.exe`" /u$Address /p$serverPort`r`n")
    Write-Host "朋友要用的地址是 $Address。这台电脑的地址有："
    foreach ($own in $addresses) { Write-Host "  $($own.Address)（$($own.Name)）" }
    Write-Host "`n让朋友加入："
    Write-Host '  1. 双击「奇迹 - 管理后台」，在账号页面给他建一个账号。'
    Write-Host '  2. 运行 powershell -ExecutionPolicy Bypass -File friends.ps1 invite -Account 他的账号名'
    Write-Host '  3. 把写好的邀请发给他。他的 AI 助手能照着装好游戏，他自己照着做也行。'
    Write-Host '在一起的话，也可以把整个 MuMain 文件夹拷给他，双击里面的 join.cmd 就能进。'
    Write-Host '朋友要和您在同一个局域网或虚拟局域网里，见 docs\安装说明.md 的「让朋友一起玩」。'
}
catch {
    Write-Host "`n$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
