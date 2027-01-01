# What setup.ps1 (a new installation), update.ps1 (one which exists) and zh-client.ps1 (our own client) have in common:
# database, server, settings, shops, and the changes which somebody made in the sources.
# They load it with a dot, after setup-common.ps1. It uses $root, $work, $perl and $ServerRepository of the script which loads it.
$envFile = Join-Path $root 'server\db.env'
$server = Join-Path $root 'OpenMU'
$client = Join-Path $root 'MuMain'
$renamer = 'bot-names/rename.pl'

function Find-Psql {
    Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe" -ErrorAction SilentlyContinue |
        Sort-Object { [int]$_.Directory.Parent.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
}

# Reads how to reach the database from server\db.env.
function Connect-Database {
    $script:psql = Find-Psql
    if (-not $script:psql) { throw '没有找到 PostgreSQL。' }
    foreach ($line in Get-Content $envFile) { if ($line -match '^\s*([A-Z_]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2].Trim() } }
    $env:PGPASSWORD = $env:DB_ADMIN_PW
    $env:PGCLIENTENCODING = 'UTF8'
    $env:PGOPTIONS = '-c client_min_messages=warning'
    $script:databaseHost, $script:databasePort = 'localhost', '5432'
    if ($env:DB_HOST) { $script:databaseHost, $script:databasePort = ($env:DB_HOST + ':5432').Split(':')[0, 1] }
}

function Invoke-Sql([string]$Database, [string[]]$Arguments) {
    Invoke-Program $psql (@('-h', $databaseHost, '-p', $databasePort, '-U', $env:DB_ADMIN_USER, '-d', $Database, '-w', '-q', '-v', 'ON_ERROR_STOP=1') + $Arguments)
}

# For SQL with double quotes, which Windows PowerShell 5.1 doesn't pass to a program as they are.
function Invoke-SqlText([string]$Sql) {
    $file = Join-Path $work 'query.sql'
    [IO.File]::WriteAllText($file, $Sql)
    Invoke-Sql 'openmu' @('-A', '-t', '-f', $file)
}

# The same files have the same version, also when Git or a ZIP file changed their line ends.
function Get-FilesVersion([string[]]$Paths) {
    $text = ($Paths | Sort-Object | ForEach-Object { [IO.File]::ReadAllText($_) -replace "`r", '' }) -join "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text))).Replace('-', '').Substring(0, 16) }
    finally { $sha.Dispose() }
}

function Get-ServerVersion { Get-FilesVersion @(Get-ChildItem (Join-Path $root 'patches\openmu') -File | Select-Object -ExpandProperty FullName) }
function Get-ShopsVersion { Get-FilesVersion @(Get-ChildItem (Join-Path $root 'tools\shops\*'), (Join-Path $root 'tools\zh-client\server-texts.*') -File | Select-Object -ExpandProperty FullName) }
function Get-Stamp([string]$File) { if (Test-Path $File) { [IO.File]::ReadAllText($File).Trim() } }
function Get-ServerStampFile([string]$Folder) { Join-Path $Folder '.git\solo-version' }
$clientStampFile = Join-Path $client 'solo-shops-version.txt'

# The client which zh-client.ps1 builds: the version of our changes and texts, and which one the game has.
$clientSource = Join-Path $root 'MuMainSrc'
$programStampFile = Join-Path $client 'solo-client-version.txt'
function Get-ClientVersion {
    Get-FilesVersion @(Get-ChildItem (Join-Path $root 'patches\mumain\*'), (Join-Path $root 'tools\zh-client\interface\*.tsv'), (Join-Path $root 'tools\zh-client\*.tsv') -File | Select-Object -ExpandProperty FullName)
}

# A clone which our scripts didn't make belongs to somebody who works on this project. We don't replace that.
function Test-OwnSource([string]$Folder) {
    (Test-Path (Join-Path $Folder '.git')) -and -not (Get-Git $Folder @('tag', '--list', 'solo-base')) -and [int](Get-Git $Folder @('rev-list', '--count', 'HEAD')) -gt 1
}

function Get-Git([string]$Folder, [string[]]$Arguments) {
    $output = & git -C $Folder -c core.quotepath=false -c core.safecrlf=false @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments[0]) 失败，代码 $LASTEXITCODE。" }
    return $output
}

# These commits only exist on this computer, so they don't need the name of somebody.
function New-Commit([string]$Folder, [string]$Tree, [string]$Text, [string[]]$Parent = @()) {
    Get-Git $Folder (@('-c', 'user.name=openmu-solo', '-c', 'user.email=openmu-solo@localhost', 'commit-tree', $Tree, '-m', $Text) + @($Parent | ForEach-Object { '-p', $_ }))
}

# The original server at the version which our patches were made for, and then the patches. The tag solo-base is this state,
# so "git diff solo-base" shows what somebody changed afterwards, and an update can take it along.
function New-Server([string]$Folder) {
    $changes = Join-Path $root 'patches\openmu'
    $base = (Get-Content "$changes\base.txt").Trim()
    # An update rarely changes the original version, so the server which is there has it already.
    $source = $ServerRepository
    if (Test-Path (Join-Path $server '.git')) {
        & git -C $server rev-parse --verify --quiet "$base^{commit}" | Out-Null
        if ($LASTEXITCODE -eq 0) { $source = $server }
    }

    if (Test-Path $Folder) { Remove-Item $Folder -Recurse -Force }
    Invoke-Program 'git' @('init', '-q', $Folder)
    Invoke-Program 'git' @('-C', $Folder, 'config', 'core.longpaths', 'true')
    Invoke-Program 'git' @('-C', $Folder, 'remote', 'add', 'origin', $ServerRepository)
    Invoke-Program 'git' @('-C', $Folder, 'fetch', '-q', '--depth', '1', $source, $base)
    Invoke-Program 'git' @('-C', $Folder, 'checkout', '-q', '-B', 'main', 'FETCH_HEAD')
    Invoke-Program 'git' (@('-C', $Folder, 'apply', '--index', '--whitespace=nowarn') + @(Get-ChildItem "$changes\*.patch" | Sort-Object Name | Select-Object -ExpandProperty FullName))
    $commit = New-Commit $Folder (Get-Git $Folder 'write-tree') 'openmu-solo' $base
    Get-Git $Folder @('reset', '-q', '--soft', $commit)
    Get-Git $Folder @('tag', 'solo-base')
    # The next update gets the original version from here. An older Git only gives away what has a name.
    Get-Git $Folder @('update-ref', 'refs/solo/original', $base)
    [IO.File]::WriteAllText((Get-ServerStampFile $Folder), (Get-ServerVersion))
}

# What somebody changed in the source after it was installed, committed or not, as one commit (refs/solo/own) which starts from
# the installed state. It doesn't touch the files, the index or the branches. Nothing comes back when there are no changes.
# -Generated are the files which a build writes.
function Save-OwnChanges([string]$Folder, [string[]]$Generated = @()) {
    $index = Join-Path $Folder '.git\solo-index'
    Copy-Item (Join-Path $Folder '.git\index') $index -Force
    $env:GIT_INDEX_FILE = $index
    try {
        # An installation from before the tag existed has our changes only in its index.
        if (Get-Git $Folder @('tag', '--list', 'solo-base')) { $baseTree = Get-Git $Folder @('rev-parse', 'solo-base^{tree}') }
        else { $baseTree = Get-Git $Folder 'write-tree' }
        Get-Git $Folder (@('add', '-A', '--', '.') + @($Generated | ForEach-Object { ":(exclude)$_" }))
        if ($Generated) { Get-Git $Folder (@('reset', '-q', $baseTree, '--') + $Generated) | Out-Null }
        $tree = Get-Git $Folder 'write-tree'
    }
    finally {
        Remove-Item Env:GIT_INDEX_FILE
        Remove-Item $index -Force
    }
    if ($tree -eq $baseTree) { return }

    $start = New-Commit $Folder $baseTree 'The installed state'
    $own = New-Commit $Folder $tree 'Own changes' $start
    Get-Git $Folder @('update-ref', 'refs/solo/own', $own)
    return [pscustomobject]@{ Tree = $tree; Files = @(Get-Git $Folder @('diff', '--name-only', $start, $own)) }
}

# Puts the saved own changes into the source of the new version. They stay uncommitted there.
function Add-OwnChanges([string]$Folder) {
    # It fails when both changed the same lines. Get-UnmergedFiles says where.
    & git -C $Folder -c user.name=openmu-solo -c user.email=openmu-solo@localhost -c advice.mergeConflict=false cherry-pick --no-commit refs/solo/own | Out-Null
}

function Get-UnmergedFiles([string]$Folder) { @(Get-Git $Folder @('diff', '--name-only', '--diff-filter=U')) }

function Get-ServerProgram([string]$Folder) { Join-Path $Folder 'src\Startup\bin\Release\MUnique.OpenMU.Startup.dll' }

function Build-Server([string]$Folder) {
    Invoke-Program 'dotnet' @('build', (Join-Path $Folder 'src\Startup\MUnique.OpenMU.Startup.csproj'), '-c', 'Release', '-p:ci=true', '-v:q', '-nologo', '-clp:ErrorsOnly;Summary')
}

# Starts the server without opening the game. It creates the tables, or changes them for the new version, and it adds the
# settings of new plugins, which our files need.
function Start-ServerOnce([int]$AdminPort) {
    $program = Get-ServerProgram $server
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

# The save itself remembers which settings it has. So a backup which is brought back still knows what it needs.
function Initialize-Applied {
    Invoke-Sql 'openmu' @('-c', 'create schema if not exists solo; create table if not exists solo.applied (name text primary key, version text not null, at timestamptz not null default now())')
}

function Add-Applied([string]$Name, [string]$Version = '') {
    Invoke-Sql 'openmu' @('-c', "insert into solo.applied (name, version) values ('$Name', '$Version') on conflict (name) do update set version=excluded.version, at=now()")
}

function Get-SettingsFiles { Get-ChildItem (Join-Path $root 'server\settings\*.sql') | Sort-Object Name }

function Write-Settings([IO.FileInfo[]]$Files) {
    foreach ($file in $Files) {
        Write-Host "  $($file.Name)"
        # The tables which the files show are for those who write them. Errors still appear.
        Invoke-Sql 'openmu' @('-f', $file.FullName, '-o', (Join-Path $work 'settings.txt'))
        Add-Applied $file.Name
    }
}

# An account which is ready to play, so nobody has to make one first. The password is the same as the name: that's fine as long
# as only this computer can join, and friends.ps1 asks for another one before it lets others in.
$playerAccount = 'player'
function Add-PlayerAccount {
    # The extension is only needed for the hash, so it doesn't stay in the save.
    $hash = Invoke-SqlText "begin; set client_min_messages=error; create extension if not exists pgcrypto; select crypt('$playerAccount', gen_salt('bf', 11)); rollback;"
    [void](Invoke-SqlText ("insert into data.`"Account`" (`"Id`", `"LoginName`", `"PasswordHash`", `"SecurityCode`", `"EMail`", `"RegistrationDate`", `"State`", `"TimeZone`", `"VaultPassword`", `"IsVaultExtended`", `"LanguageIsoCode`") " +
        "select gen_random_uuid(), '$playerAccount', '$("$hash".Trim())', '', '', now(), 0, 0, '', false, 'zh' where not exists (select from data.`"Account`" where lower(`"LoginName`")='$playerAccount')"))
}

# The client starts with this account filled in. It keeps a login for the user of this computer only, in the way of Windows
# which its older versions used, because Windows PowerShell 5.1 doesn't have the newer one. When somebody logs in with
# another account, the client remembers that one instead.
function Set-ClientLogin {
    Add-Type -AssemblyName System.Security
    $login = [BitConverter]::ToString([Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::Unicode.GetBytes("$playerAccount`0"), $null, 'CurrentUser')).Replace('-', '')
    $file = Join-Path $client 'config.ini.template'
    $text = [IO.File]::ReadAllText($file) -replace '(?m)^(RememberMe|SavePassword)=[^\r\n]*', '$1=1' -replace '(?m)^(EncryptedUsername|EncryptedPassword)=[^\r\n]*', "`$1=$login"
    [IO.File]::WriteAllText($file, $text)
}

# The merchants and their goods, what the client knows about items, and the Chinese announcements.
function Write-Shops {
    $items, $shops, $texts, $textSql = 'items.txt', 'shops.sql', 'texts.txt', 'texts.sql' | ForEach-Object { Join-Path $work $_ }
    Invoke-Sql 'openmu' @('-A', '-t', '-F', '|', '-f', (Join-Path $root 'tools\shops\items.sql'), '-o', $items)
    Invoke-Program $perl @((Join-Path $root 'tools\shops\make-shops.pl'), $items, $shops, (Join-Path $client 'Data\Monsters\Monsters.json')) | Out-Null
    Invoke-Program $perl @((Join-Path $root 'tools\shops\client-items.pl'), (Join-Path $client 'Data\Items')) | Out-Null
    Invoke-Sql 'openmu' @('-f', $shops)

    # Only the line breaks are removed. The type jsonb would sort the properties, but the server needs "$id" as the first one.
    $query = Join-Path $work 'texts-query.sql'
    [IO.File]::WriteAllText($query, "select `"Id`"||E'\t'||translate(`"CustomConfiguration`", E'\r\n', '') from config.`"PlugInConfiguration`" where `"CustomConfiguration`" like '{%';")
    Invoke-Sql 'openmu' @('-A', '-t', '-f', $query, '-o', $texts)
    $zh = Join-Path $root 'tools\zh-client'
    Invoke-Program $perl @("$zh\server-texts.pl", "$zh\server-texts.tsv", $texts, $textSql) | Out-Null
    Invoke-Sql 'openmu' @('-f', $textSql)

    Add-Applied 'shops' (Get-ShopsVersion)
    [IO.File]::WriteAllText($clientStampFile, (Get-ShopsVersion))
}
