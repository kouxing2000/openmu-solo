# Shows the backups of the game, and brings the chosen one back. It can also make a new backup.
#   powershell -ExecutionPolicy Bypass -File restore.ps1
# Nothing gets lost: the backup is read into a new database first, the current state is saved as another backup,
# and only then the new database takes the place of the current one.
param(
    [string]$Backup,              # brings this file back without showing the list
    [switch]$Yes,                 # doesn't ask before
    [string]$Database = 'openmu'  # with another name, it's just a trial which leaves the server alone
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$folder = Join-Path $root 'server\backups'
$envFile = Join-Path $root 'server\db.env'
$serverPort = 44406
$isTrial = $Database -ne 'openmu'
$new = "${Database}_restoring"
$old = "${Database}_replaced"
$script:form = $null
$script:status = $null

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

function Show-Status([string]$Text) {
    if (-not $script:form) { Write-Host $Text; return }
    $script:status.Text = $Text
    [Windows.Forms.Application]::DoEvents()
}

function Show-Message([string]$Text, [string]$Icon) {
    if (-not $script:form) { Write-Host $Text; return }
    [void][Windows.Forms.MessageBox]::Show($script:form, $Text, '奇迹 - 恢复存档', 'OK', $Icon)
}

function Confirm-Restore([string]$Text) {
    if ($Yes) { Write-Host $Text; return $true }
    if (-not $script:form) { Write-Host $Text; return (Read-Host '继续吗？(y/n)') -eq 'y' }
    return [Windows.Forms.MessageBox]::Show($script:form, $Text, '奇迹 - 恢复存档', 'OKCancel', 'Question', 'Button2') -eq 'OK'
}

# Runs a program without a window of its own, and keeps ours responsive.
function Invoke-Hidden([string]$File, [string[]]$Arguments, [string]$Directory = $folder) {
    $info = New-Object Diagnostics.ProcessStartInfo $File
    $info.Arguments = ($Arguments | ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }) -join ' '
    $info.WorkingDirectory = $Directory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $process = [Diagnostics.Process]::Start($info)
    $output = $process.StandardOutput.ReadToEndAsync()
    $problems = $process.StandardError.ReadToEndAsync()
    while (-not $process.WaitForExit(100)) { [Windows.Forms.Application]::DoEvents() }
    return @{ Code = $process.ExitCode; Output = $output.Result.Trim(); Problems = $problems.Result.Trim() }
}

function Invoke-Postgres([string]$Name, [string[]]$Arguments, [string]$Directory = $folder) {
    $result = Invoke-Hidden (Join-Path $postgres "$Name.exe") (@('-h', $databaseHost, '-p', $databasePort, '-U', $env:DB_ADMIN_USER, '-w') + $Arguments) $Directory
    if ($result.Code -ne 0) { throw "$Name 失败：$($result.Problems)" }
    return $result.Output
}

function Invoke-Sql([string]$In, [string]$Sql) {
    return Invoke-Postgres 'psql' @('-d', $In, '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-c', $Sql)
}

function Test-Database([string]$Name) { return (Invoke-Sql 'postgres' "select 1 from pg_database where datname='$Name'") -eq '1' }

function Remove-Database([string]$Name) { [void](Invoke-Postgres 'dropdb' @('--if-exists', $Name)) }

function Test-ServerRunning {
    return [bool](Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" | Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
}

function Test-ServerPort {
    return [bool]([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq $serverPort })
}

function Assert-GameClosed {
    if (-not $isTrial -and (Get-Process Main -ErrorAction SilentlyContinue)) { throw '请先退出游戏，再试一次。' }
}

function Save-Database([string]$Reason) {
    $name = '{0}-{1:yyyyMMdd-HHmmss}-{2}.dump' -f $Database, (Get-Date), $Reason
    try { [void](Invoke-Postgres 'pg_dump' @('-Fc', '-f', "$name.part", $Database)) }
    catch { Remove-Item (Join-Path $folder "$name.part") -Force -ErrorAction SilentlyContinue; throw }
    Rename-Item (Join-Path $folder "$name.part") $name
    return $name
}

# The settings of the game are in the backup, too. This tells whether they are different from the current ones.
function Get-SettingsHash([string]$In) {
    $tables = 'GameConfiguration', 'DropItemGroup', 'PlugInConfiguration', 'MonsterDefinition', 'ItemDefinition'
    return Invoke-Sql $In (($tables | ForEach-Object { "select md5(string_agg(t::text, '|' order by t::text)) from config.`"$_`" t" }) -join ' union all ')
}

function Stop-Server {
    $powershell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $result = Invoke-Hidden $powershell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $root 'tools\stop-server.ps1'))
    if ($result.Code -eq 2) { throw '请先退出游戏，再试一次。' }
    if ($result.Code -ne 0) { throw "服务端没有关掉。请自己关掉「OpenMU Server」窗口，再试一次。（$($result.Output) $($result.Problems)）" }
}

function Start-Server {
    Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList "/c `"`"$(Join-Path $root 'start-server.cmd')`"`"" -WorkingDirectory $root -WindowStyle Minimized
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while (-not (Test-ServerPort)) {
        if ($watch.Elapsed.TotalSeconds -gt 180) { throw '存档已经换好，但服务端没有在 3 分钟内启动。请看任务栏里的「OpenMU Server」窗口。' }
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 300
    }
}

function Wait-NoConnections {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ((Invoke-Sql 'postgres' "select count(*) from pg_stat_activity where datname in ('$Database', '$new') and backend_type='client backend'") -ne '0') {
        if ($watch.Elapsed.TotalSeconds -gt 15) { throw '还有别的程序连着游戏数据库，比如数据库管理工具。请关掉它，再试一次。' }
        Start-Sleep -Milliseconds 500
    }
}

# Returns the name of the backup of the replaced state, or nothing if the user changed the mind.
function Restore-Backup([IO.FileInfo]$File) {
    Assert-GameClosed
    $mutex = New-Object Threading.Mutex($false, 'Local\QijiServerLauncher')
    $owned = $false
    $stopped = $false
    try {
        Show-Status '正在检查这份备份，约 10 秒…'
        Remove-Database $new
        [void](Invoke-Postgres 'createdb' @('-T', 'template0', '-E', 'UTF8', $new))
        try { [void](Invoke-Postgres 'pg_restore' @('--exit-on-error', '-j', '4', '-d', $new, $File.Name) $File.DirectoryName) }
        catch { throw "这份备份读不出来，可能已经损坏。现在的存档没有动。`n`n$($_.Exception.Message)" }
        $characters = Invoke-Sql $new 'select count(*) from data."Character"'

        $exists = Test-Database $Database
        $settings = '游戏设置（掉落、商店、电脑玩家）和现在一样。'
        if ($exists) {
            # The current database may be damaged. That's a reason to restore a backup, so it must not stop us.
            $current = try { Get-SettingsHash $Database } catch { '' }
            if ((Get-SettingsHash $new) -ne $current) { $settings = '注意：这份备份里的游戏设置（掉落、商店、电脑玩家等）和现在不同，会一起变回去。' }
        }
        $question = "恢复 $(Get-BackupTime $File | Get-Date -Format 'yyyy-MM-dd HH:mm') 的存档，里面有 $characters 个角色（包括电脑玩家）。`n`n" +
            "这之后练的等级、得到的装备都会没有。`n$settings`n`n现在的存档会先另存一份，以后可以换回来。大约需要一分钟，服务端会自动关掉再打开。"
        if (-not (Confirm-Restore $question)) { return }

        Assert-GameClosed
        if (-not $isTrial) {
            # The shortcut of the game uses the same lock, so it can't start the server in the meantime.
            try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
            if (-not $owned) { throw '服务端正在启动，请等一会儿再试。' }
            if (Test-ServerRunning) {
                Show-Status '正在关服务端，让它存好所有人的进度，约 30 秒…'
                Stop-Server
                $stopped = $true
            }
        }

        $saved = ''
        Wait-NoConnections
        if ($exists) {
            Show-Status '正在另存现在的存档…'
            try {
                $saved = Save-Database 'before-restore'
                Remove-Database $old
            }
            catch {
                # Without a backup, the current database is kept under another name.
                $old = '{0}_damaged_{1:yyyyMMddHHmmss}' -f $Database, (Get-Date)
                Show-Message "现在的存档没法另存，可能已经损坏。它会原样留在数据库里，名字是 $old。`n`n$($_.Exception.Message)" 'Warning'
            }
        }

        Show-Status '正在换上选中的存档…'
        $rename = "alter database `"$new`" rename to `"$Database`";"
        if ($exists) { $rename = "alter database `"$Database`" rename to `"$old`"; $rename" }
        [void](Invoke-Sql 'postgres' "begin; $rename commit;")
        if ($saved) { Remove-Database $old }
        return "$saved "
    }
    finally {
        try { Remove-Database $new } catch { Write-Warning $_.Exception.Message }
        try {
            if ($stopped) {
                Show-Status '正在启动服务端，约 40 秒…'
                Start-Server
            }
        }
        finally {
            if ($owned) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    }
}

function Get-BackupTime([IO.FileInfo]$File) {
    $time = [DateTime]::MinValue
    if ($File.Name -match '-(\d{8}-\d{6})' -and [DateTime]::TryParseExact($Matches[1], 'yyyyMMdd-HHmmss', $null, 'None', [ref]$time)) { return $time }
    return $File.LastWriteTime
}

function Get-BackupNote([IO.FileInfo]$File) {
    $note = $File.BaseName -replace '^.*?-\d{8}-\d{6}-?', ''
    if ($note -eq 'manual') { return '自己备份的' }
    if ($note -eq 'before-restore') { return '恢复别的存档之前' }
    return $note -replace '^before-(.*)$', '更新之前（$1）'
}

function Get-Age([DateTime]$Time) {
    $age = (Get-Date) - $Time
    if ($age.TotalMinutes -lt 60) { return "$([int][Math]::Max(0, $age.TotalMinutes)) 分钟前" }
    if ($age.TotalHours -lt 48) { return "$([int]$age.TotalHours) 小时前" }
    return "$([int]$age.TotalDays) 天前"
}

function Show-Window {
    $script:form = $form = New-Object Windows.Forms.Form
    $form.Text = '奇迹 - 恢复存档'
    $form.ClientSize = New-Object Drawing.Size(640, 460)
    $form.MinimumSize = New-Object Drawing.Size(520, 320)
    $form.StartPosition = 'CenterScreen'
    $form.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10)

    $list = New-Object Windows.Forms.ListView
    $list.Dock = 'Fill'
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.MultiSelect = $false
    $list.HideSelection = $false
    foreach ($column in @('时间', 160), @('', 100), @('大小', 80), @('说明', 270)) { [void]$list.Columns.Add($column[0], $column[1]) }

    $script:status = New-Object Windows.Forms.Label
    $script:status.Dock = 'Top'
    $script:status.Height = 40
    $script:status.Padding = New-Object Windows.Forms.Padding(8, 0, 8, 0)
    $script:status.TextAlign = 'MiddleLeft'

    $buttons = New-Object Windows.Forms.FlowLayoutPanel
    $buttons.Dock = 'Bottom'
    $buttons.Height = 52
    $buttons.FlowDirection = 'RightToLeft'
    $buttons.Padding = New-Object Windows.Forms.Padding(6)
    $close, $restore, $save = '关闭', '恢复选中的存档', '现在备份一份' | ForEach-Object {
        $button = New-Object Windows.Forms.Button
        $button.Text = $_
        $button.AutoSize = $true
        $button.Height = 36
        $button.Padding = New-Object Windows.Forms.Padding(8, 0, 8, 0)
        $buttons.Controls.Add($button)
        $button
    }
    $form.Controls.AddRange(@($list, $script:status, $buttons))
    $form.CancelButton = $close

    $hint = '选一份存档，再点「恢复选中的存档」。请先退出游戏。'
    $fill = {
        $list.Items.Clear()
        foreach ($file in Get-ChildItem $folder -Filter "$Database-*.dump" | Sort-Object { Get-BackupTime $_ } -Descending) {
            $time = Get-BackupTime $file
            $item = New-Object Windows.Forms.ListViewItem (Get-Date $time -Format 'yyyy-MM-dd HH:mm')
            [void]$item.SubItems.Add((Get-Age $time))
            [void]$item.SubItems.Add(('{0:n1} MB' -f ($file.Length / 1MB)))
            [void]$item.SubItems.Add((Get-BackupNote $file))
            $item.Tag = $file
            [void]$list.Items.Add($item)
        }
        $restore.Enabled = $false
        $script:status.Text = if ($list.Items.Count) { $hint } else { '还没有备份。点「现在备份一份」就有了。' }
    }
    $run = {
        param([scriptblock]$Action)
        $list.Enabled = $buttons.Enabled = $false
        $form.Tag = 'busy'
        try { & $Action }
        catch { Show-Message $_.Exception.Message 'Warning' }
        finally {
            $form.Tag = $null
            $list.Enabled = $buttons.Enabled = $true
            & $fill
        }
    }

    $list.Add_SelectedIndexChanged({ $restore.Enabled = $list.SelectedItems.Count -gt 0 })
    $close.Add_Click({ $form.Close() })
    $form.Add_FormClosing({ if ($form.Tag -eq 'busy') { $_.Cancel = $true } })
    $save.Add_Click({
        & $run {
            Assert-GameClosed
            Show-Status '正在备份…'
            [void](Save-Database 'manual')
            Show-Message '备份好了，在列表的最上面。' 'Information'
        }
    })
    $restore.Add_Click({
        $file = $list.SelectedItems[0].Tag
        & $run {
            if (Restore-Backup $file) { Show-Message '存档恢复好了，可以进游戏了。原来的存档也在列表里，随时能换回来。' 'Information' }
        }
    })

    & $fill
    [void]$form.ShowDialog()
}

try {
    if (-not (Test-Path $envFile)) { throw "没有找到数据库设置：$envFile。请先运行 setup.ps1。" }
    foreach ($line in Get-Content $envFile) { if ($line -match '^\s*([A-Z_]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2].Trim() } }
    $env:PGPASSWORD = $env:DB_ADMIN_PW
    $env:PGCLIENTENCODING = 'UTF8'
    $databaseHost, $databasePort = 'localhost', '5432'
    if ($env:DB_HOST) { $databaseHost, $databasePort = ($env:DB_HOST + ':5432').Split(':')[0, 1] }
    $postgres = Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\pg_restore.exe" -ErrorAction SilentlyContinue |
        Sort-Object { [int]$_.Directory.Parent.Name } -Descending | Select-Object -First 1 -ExpandProperty DirectoryName
    if (-not $postgres) { throw '没有找到 PostgreSQL。请先运行 setup.ps1。' }
    New-Item -ItemType Directory -Force $folder | Out-Null

    if (-not $Backup) { Show-Window; exit 0 }
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $result = Restore-Backup (Get-Item $Backup)
    if (-not $result) { Write-Host '没有恢复，存档还是原来的。'; exit 0 }
    Write-Host "存档恢复好了。$(if ($result.Trim()) { "原来的存档：$($result.Trim())" })"
}
catch {
    if ($Backup) { Write-Host $_.Exception.Message -ForegroundColor Red }
    else { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, '奇迹 - 恢复存档', 'OK', 'Warning') }
    exit 1
}
