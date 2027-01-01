# Opens the game or the admin panel. Starts the server first when it isn't running yet.
param(
    [ValidateSet('game', 'admin')]
    [string]$Open = 'game',
    [switch]$NoDialog  # for a coding assistant: writes what went wrong instead of waiting for somebody to click OK
)

$root = $PSScriptRoot
$serverPort = 44406
$databasePort = 5432
$client = Join-Path $root 'MuMain\Main.exe'
$serverScript = Join-Path $root 'start-server.cmd'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

function Test-Port([int]$Port) {
    $listeners = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    return [bool]($listeners | Where-Object { $_.Port -eq $Port })
}

function Test-ServerProcess {
    return [bool](Get-CimInstance Win32_Process -Filter "Name='dotnet.exe'" |
        Where-Object { $_.CommandLine -like '*MUnique.OpenMU.Startup.dll*' })
}

function Show-Problem([string]$Text) {
    if ($NoDialog) { [Console]::OutputEncoding = [Text.Encoding]::UTF8; Write-Host $Text; return }
    [void][Windows.Forms.MessageBox]::Show($Text, '奇迹', 'OK', 'Warning')
}

function New-WaitWindow {
    $form = New-Object Windows.Forms.Form
    $form.Text = '奇迹'
    $form.ClientSize = New-Object Drawing.Size(380, 90)
    $form.FormBorderStyle = 'FixedDialog'
    $form.StartPosition = 'CenterScreen'
    $form.ControlBox = $false
    $form.TopMost = $true
    $label = New-Object Windows.Forms.Label
    $label.Text = '服务端还没开，正在自动启动，大约需要 20 秒…'
    $label.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10)
    $label.Dock = 'Fill'
    $label.TextAlign = 'MiddleCenter'
    $form.Controls.Add($label)
    return $form
}

# Waits while keeping the small window responsive.
function Wait-Until([scriptblock]$Condition, [int]$Seconds) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt $Seconds) {
        if (& $Condition) { return $true }
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 300
    }
    return $false
}

function Start-ServerIfNeeded {
    if (Test-Port $serverPort) { return $true }

    $window = New-WaitWindow
    if (-not $NoDialog) { $window.Show() }
    [Windows.Forms.Application]::DoEvents()

    # Only one launcher at a time may start the server; the others wait for it.
    $mutex = New-Object Threading.Mutex($false, 'Local\QijiServerLauncher')
    $owned = $false
    try {
        $owned = Wait-Until {
            try { $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $true }
        } 150
        if (Test-Port $serverPort) { return $true }
        if (-not $owned) { return $false }

        # Right after Windows has started, the database may need a moment.
        if (-not (Wait-Until { Test-Port $databasePort } 45)) {
            $window.Hide()
            Show-Problem "数据库（PostgreSQL）没有运行，服务端无法启动。`n`n请重启电脑，或在 Windows 的“服务”里启动 postgresql-x64-18，然后再试。"
            return $null
        }

        if (-not (Test-ServerProcess)) {
            Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList "/c `"`"$serverScript`"`"" -WorkingDirectory $root -WindowStyle Minimized
        }

        return (Wait-Until { Test-Port $serverPort } 120)
    }
    finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
        $window.Close()
        $window.Dispose()
    }
}

try {
    if ($Open -eq 'game' -and -not (Test-Path $client)) {
        Show-Problem "找不到游戏程序：$client`n`n多半是杀毒软件把它删掉或隔离了。请在杀毒软件里恢复它；恢复不了，就再双击一次「安装」，它会重新放好。"
        exit 1
    }

    $ready = Start-ServerIfNeeded
    if ($null -eq $ready) { exit 1 }
    if (-not $ready) {
        Show-Problem '服务端没有在 2 分钟内启动。请打开任务栏里的 “OpenMU Server” 窗口查看原因。'
        exit 1
    }

    if ($Open -eq 'admin') {
        Start-Process 'http://localhost/'
    }
    else {
        Start-Process -FilePath $client -WorkingDirectory (Split-Path $client)
    }
}
catch {
    Show-Problem "启动失败：$($_.Exception.Message)"
    exit 1
}
