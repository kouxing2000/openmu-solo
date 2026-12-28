# Lets friends on other computers join the game, or closes it again. A new installation only accepts this computer.
#   powershell -ExecutionPolicy Bypass -File friends.ps1            shows the current state and asks
#   powershell -ExecutionPolicy Bypass -File friends.ps1 on         opens it, off closes it
# The admin panel and the database are never opened.
param(
    [ValidateSet('on', 'off')][string]$Mode,
    [string]$Address   # the address of this computer for the friends, when it's not the one in the local network
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$switchFile = Join-Path $root 'server\friends-can-join'    # start-server.cmd looks for it
$envFile = Join-Path $root 'server\db.env'
$joinFile = Join-Path $root 'MuMain\join.cmd'
$serverPort = 44406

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

    if (-not $Address) {
        $Address = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
            Select-Object -First 1 | ForEach-Object { @($_.IPv4Address)[0].IPAddress }
    }
    Write-Host "`n打开了。" -ForegroundColor Green
    if (-not $Address) { Write-Host '这台电脑没有连着网络，连上以后请再运行一次。'; exit 0 }
    [IO.File]::WriteAllText($joinFile, "@start `"`" `"%~dp0Main.exe`" /u$Address /p$serverPort`r`n")
    Write-Host "这台电脑的地址是 $Address。朋友这样加入："
    Write-Host '  1. 双击「奇迹 - 管理后台」，在账号页面给他建一个账号。'
    Write-Host '  2. 把整个 MuMain 文件夹拷到他的电脑上。'
    Write-Host '  3. 他双击里面的 join.cmd 进游戏。您自己还是用「奇迹 - 开始游戏」。'
    Write-Host '朋友要和您在同一个局域网里。不在一起时怎么办，见 docs\安装说明.md 的「让朋友一起玩」。'
}
catch {
    Write-Host "`n$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
