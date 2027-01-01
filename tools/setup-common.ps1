# What setup.ps1 (the whole game with its server) and setup-client.ps1 (only the client, to join a friend) have in common.
# Both load it with a dot. It uses $root and $Yes of the script which loads it.
$downloads = Join-Path $root 'downloads'
$release = 'https://github.com/Mutizens/MuMain/releases/download'
$archives = @(
    @{ Url = "$release/v1.51.0/MuMain-windows-native-x64-release-editor-off-no-data.tar.gz"; Hash = '6377EC6A6AD9BC29C493EFBD563FDB2EC30BBF78ED1194BBBFC0119F72596156' },
    @{ Url = "$release/data-1dca1ec64c46e125/MuMain-data-1dca1ec64c46e125.tar.gz"; Hash = '57DD4270E9FDD131993FF3BCCB054BDC7D608B5452E5BFF8D396A94AE3CF9887' }
)

function Invoke-Program([string]$File, [string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $File -Leaf) 失败，代码 $LASTEXITCODE。" }
}

# A program which was installed a moment ago is not in the path of this window yet.
function Update-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
# The window of an assistant may be older than the run which installed it.
if (-not (Get-Command git, dotnet -ErrorAction SilentlyContinue | Select-Object -Skip 1)) { Update-Path }

$pages = @{
    'Git.Git' = 'https://git-scm.com/download/win'
    'Microsoft.DotNet.SDK.10' = 'https://dotnet.microsoft.com/download/dotnet/10.0'
    'PostgreSQL.PostgreSQL.18' = 'https://www.postgresql.org/download/windows/'
    'Microsoft.VisualStudio.2022.BuildTools' = 'https://aka.ms/vs/17/release/vs_BuildTools.exe'
}

function Install-Program([string]$Id, [string]$Name, [string[]]$More = @(), [string]$Use = '') {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "要装 $Name，但是这台电脑没有 winget（Windows 的安装工具）。请打开 Microsoft Store，搜索「应用安装程序」，更新以后再运行一次。也可以自己先装好 ${Name}：$($pages[$Id])"
    }
    if (-not $Yes) {
        Write-Host "需要安装 $Name$Use。现在从官方来源下载并安装，同时接受它的许可条款吗？"
        if ((Read-Host '输入 y 再按回车；不同意就输入 n') -ne 'y') { throw "没有安装 $Name，已停止。" }
        Write-Host '正在安装。Windows 弹出窗口问是否允许时，点「是」。它有时藏在任务栏里闪。'
    }
    & winget install --id $Id -e --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity @More | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Name 安装失败，代码 $LASTEXITCODE。" }
    Update-Path
}

function Install-DotNet {
    if (-not (Get-Command dotnet -ErrorAction SilentlyContinue) -or -not (& dotnet --list-sdks | Where-Object { $_ -like '10.*' })) {
        Install-Program 'Microsoft.DotNet.SDK.10' '.NET 10 SDK' -Use '（编译和运行游戏的工具）'
    }
}

# Our scripts for the shops and the texts need the perl which comes with Git.
function Get-GitPerl {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Install-Program 'Git.Git' 'Git' -Use '（下载服务端源码的工具）' }
    $perl = Join-Path (Split-Path (Split-Path (Get-Command git).Source)) 'usr\bin\perl.exe'
    if (-not (Test-Path $perl)) { $perl = "$env:ProgramFiles\Git\usr\bin\perl.exe" }
    if (-not (Test-Path $perl)) { throw '没有找到 Git 自带的 perl，请安装 Git for Windows。' }
    return $perl
}

# Downloads a file which has to be exactly this one, and scans it. It gives back where the file is.
function Get-Download([string]$Url, [string]$Hash) {
    New-Item -ItemType Directory -Force $downloads | Out-Null
    $file = Join-Path $downloads (Split-Path $Url -Leaf)
    if (-not (Test-Path $file) -or (Get-FileHash $file).Hash -ne $Hash) {
        Invoke-Program "$env:SystemRoot\System32\curl.exe" @('-fL', '--retry', '3', '-o', $file, $Url) | Out-Host
    }
    if ((Get-FileHash $file).Hash -ne $Hash) { throw "下载的文件不对，请删掉后重试：$file" }
    $defender = Get-ChildItem "$env:ProgramData\Microsoft\Windows Defender\Platform\*\MpCmdRun.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1 -ExpandProperty FullName
    if ($defender) {
        & $defender -Scan -ScanType 3 -File $file -DisableRemediation | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "病毒扫描没有通过：$file" }
    }
    else { Write-Warning '没有找到 Windows Defender，请自己扫描 downloads 文件夹。' }
    return $file
}

# Downloads the official client and unpacks it. A client which is there already stays as it is.
function Install-Client([string]$Client) {
    if (Test-Path (Join-Path $Client 'Main.exe')) { return }
    # An antivirus program may have taken only the program away. The data next to it has our shops, so it stays.
    $onlyProgram = Test-Path $Client
    $needed = @(if ($onlyProgram) { $archives[0] } else { $archives })
    foreach ($archive in $needed) { $archive.File = Get-Download $archive.Url $archive.Hash }
    if ($onlyProgram) {
        Invoke-Program "$env:SystemRoot\System32\tar.exe" @('-xzf', $needed[0].File, '-C', $Client, './Main.exe')
        return
    }
    $unpacked = "$Client.new"
    New-Item -ItemType Directory -Force $unpacked | Out-Null
    foreach ($archive in $archives) { Invoke-Program "$env:SystemRoot\System32\tar.exe" @('-xzf', $archive.File, '-C', $unpacked) }
    $template = Join-Path $unpacked 'config.ini.template'
    [IO.File]::WriteAllText($template, ([IO.File]::ReadAllText($template) -replace '(?m)^Locale=[^\r\n]*', 'Locale=zh-CN'))
    Move-Item $unpacked $Client
}

# Puts "奇迹 - <Name>" on the desktop. An existing shortcut only changes with -Replace.
function New-DesktopShortcut([string]$Name, [string]$Target, [string]$Arguments, [string]$Icon, [int]$IconIndex, [string]$Folder = $root, [switch]$Replace) {
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) "奇迹 - $Name.lnk"
    if ((Test-Path -LiteralPath $path) -and -not $Replace) { return }
    # WScript.Shell only creates the file: it can't write Chinese paths when Windows uses another system language.
    $temporary = Join-Path $env:TEMP ('qiji-link-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory $temporary | Out-Null
    try {
        $empty = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $temporary 'link.lnk'))
        $empty.TargetPath = "$env:SystemRoot\System32\cmd.exe"
        $empty.Save()
        $shortcut = (New-Object -ComObject Shell.Application).Namespace($temporary).ParseName('link.lnk').GetLink
        $shortcut.Path, $shortcut.Arguments, $shortcut.WorkingDirectory = $Target, $Arguments, $Folder
        if ($Icon) { $shortcut.SetIconLocation($Icon, $IconIndex) }
        $shortcut.Save()
        Move-Item -LiteralPath (Join-Path $temporary 'link.lnk') -Destination $path -Force
    }
    finally { Remove-Item $temporary -Recurse -Force -ErrorAction SilentlyContinue }
}
