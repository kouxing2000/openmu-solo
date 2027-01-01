# Builds our own client and puts it into the game: windows and explanations in Chinese, and what the guides mark with ★.
#   powershell -ExecutionPolicy Bypass -File zh-client.ps1          or double-click 中文客户端.cmd
# It gets the tools, the source of the client and our changes. It can be repeated: the tools are only installed once, and what
# somebody changed in MuMainSrc stays, also when this folder has a newer version of our changes.
# The names of items, monsters and skills are in tools\zh-client. With the folder Data\Local of a simplified Chinese client of
# season 6 (-ChineseLocal) the game gets the official names and the dialogues of the quests, too.
param(
    [string]$ClientRepository = 'https://github.com/Mutizens/MuMain.git',
    [string]$ChineseLocal,
    [switch]$Yes           # doesn't ask, e.g. when an assistant runs this and the user agreed before
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\setup-common.ps1')
$work = Join-Path $env:TEMP ('qiji-client-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
. (Join-Path $root 'tools\server-common.ps1')
$tools = Join-Path $root 'tools\zh-client'
$isAsking = -not $Yes

function Write-Step([int]$Number, [string]$Text) { Write-Host "`n[$Number/5] $Text" -ForegroundColor Cyan }

function Test-Place {
    if ($root -match '[^A-Za-z0-9 ()._\\:-]' -or $root.Length -gt 80) { throw "这个文件夹的位置里有中文或特殊符号，或者太长：$root" }
    $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($root))).AvailableFreeSpace / 1GB
    if ($free -lt 15) { throw ('这个硬盘只剩 {0:n0} GB，编译客户端要有 15 GB。请腾出空间再运行一次。' -f $free) }
}

# The compiler. tools\zh-client\build-env.cmd looks for it in the same way.
$installer = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer"
$components = 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64', 'Microsoft.VisualStudio.Component.Windows11SDK.26100', 'Microsoft.VisualStudio.Component.VC.CMake.Project'
function Find-VisualStudio([string]$Product = '*', [string[]]$Requires = (@('-requires') + $components)) {
    if (Test-Path "$installer\vswhere.exe") { & "$installer\vswhere.exe" -latest -products $Product -version '[17.0,18.0)' @Requires -property installationPath }
}

function Install-VisualStudio {
    $options = '--passive --norestart ' + (($components | ForEach-Object { "--add $_" }) -join ' ')
    $existing = Find-VisualStudio 'Microsoft.VisualStudio.Product.BuildTools' @()
    if ($existing) { Start-Process "$installer\setup.exe" -ArgumentList "modify --installPath `"$existing`" $options" -Verb RunAs -Wait }
    else {
        # It also ends with an error when Windows only wants to restart later, so what counts is whether it is there.
        try { Install-Program 'Microsoft.VisualStudio.2022.BuildTools' 'Visual Studio 2022 生成工具' @('--override', "$options --wait --nocache") -Use '（编译客户端的工具）' }
        catch { if (-not (Find-VisualStudio)) { throw } }
    }
    if (-not (Find-VisualStudio)) { throw 'Visual Studio 2022 生成工具没有装全。请重新启动电脑，再运行一次。' }
}

# vcpkg builds the libraries of the client. It has to be at the version which vcpkg.json names, because a small copy has no other.
function Install-Vcpkg {
    $folder = Join-Path $downloads 'vcpkg'
    $baseline = ([IO.File]::ReadAllText((Join-Path $tools 'vcpkg.json')) | ConvertFrom-Json).'builtin-baseline'
    $isThere = Test-Path (Join-Path $folder '.git')
    if ($isThere) {
        & git -C $folder rev-parse --verify --quiet "$baseline^{commit}" | Out-Null
        if ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $folder 'vcpkg.exe'))) { return }
    }
    else { Invoke-Program 'git' @('init', '-q', $folder) }
    Invoke-Program 'git' @('-C', $folder, 'fetch', '-q', '--depth', '1', 'https://github.com/microsoft/vcpkg.git', $baseline)
    Invoke-Program 'git' @('-C', $folder, '-c', 'advice.detachedHead=false', 'checkout', '-q', '-f', 'FETCH_HEAD')
    Invoke-Program (Join-Path $folder 'bootstrap-vcpkg.bat') @('-disableMetrics') | Out-Host
}

function Install-Python {
    $folder = Join-Path $downloads 'build-tools\python'
    if (Test-Path (Join-Path $folder 'tools\python.exe')) { return }
    $package = Get-Download 'https://api.nuget.org/v3-flatcontainer/python/3.13.17/python.3.13.17.nupkg' 'DCE409744B088F94C6E37BA41F8100C384C27E029E843237364C602D30D475E5'
    New-Item -ItemType Directory -Force $folder | Out-Null
    Invoke-Program "$env:SystemRoot\System32\tar.exe" @('-xf', $package, '-C', $folder)
}

# The original client at the version which our changes were made for, with our changes on top, as one commit.
function New-ClientCommit([string]$Folder) {
    $changes = Join-Path $root 'patches\mumain'
    $base = (Get-Content "$changes\base.txt").Trim()
    if ((Get-Git $Folder @('for-each-ref', '--format=%(objectname)', 'refs/solo/original')) -ne $base) {
        Get-Git $Folder @('fetch', '-q', '--depth', '1', '--filter=blob:none', 'origin', $base)
        # The files which our changes need, all at once. Otherwise git gets them one by one.
        $files = @(Get-Content "$changes\*.patch" -Encoding UTF8 | Where-Object { $_ -match '^diff --git a/(.+) b/' } | ForEach-Object { $Matches[1] })
        $objects = @(Get-Git $Folder (@('ls-tree', $base, '--') + $files) | ForEach-Object { ($_ -split '\s+')[2] })
        Get-Git $Folder (@('-c', 'fetch.negotiationAlgorithm=noop', 'fetch', '-q', '--no-tags', '--no-write-fetch-head', '--recurse-submodules=no', '--filter=blob:none', 'origin') + $objects)
        Get-Git $Folder @('update-ref', 'refs/solo/original', $base)
    }
    $index = Join-Path $Folder '.git\solo-index'
    $env:GIT_INDEX_FILE = $index
    try {
        Get-Git $Folder @('read-tree', $base)
        Get-Git $Folder (@('apply', '--cached', '--whitespace=nowarn') + @(Get-ChildItem "$changes\*.patch" | Sort-Object Name | Select-Object -ExpandProperty FullName))
        # The pictures and models aren't downloaded, the game has them already.
        $tree = Get-Git $Folder @('write-tree', '--missing-ok')
    }
    finally {
        Remove-Item Env:GIT_INDEX_FILE
        Remove-Item $index -Force -ErrorAction SilentlyContinue
    }
    New-Commit $Folder $tree 'openmu-solo' $base
}

function Update-Submodules([string]$Folder) { Invoke-Program 'git' @('-C', $Folder, 'submodule', '--quiet', 'update', '--init', '--depth', '1') }

function New-ClientSource([string]$Folder) {
    if (Test-Path $Folder) { Remove-Item $Folder -Recurse -Force }
    Invoke-Program 'git' @('init', '-q', $Folder)
    Get-Git $Folder @('config', 'core.longpaths', 'true')
    Get-Git $Folder @('remote', 'add', 'origin', $ClientRepository)
    Get-Git $Folder @('sparse-checkout', 'set', '--no-cone', '/*', '!/src/bin/Data/', '!/src/bin/fonts/', '!/tests/render/fixtures/', '/src/bin/Data/Interface/RmlUi/')
    $commit = New-ClientCommit $Folder
    Get-Git $Folder @('checkout', '-q', '-B', 'main', $commit)
    Update-Submodules $Folder
    Get-Git $Folder @('tag', 'solo-base')
    [IO.File]::WriteAllText((Get-ServerStampFile $Folder), (Get-SourceVersion))
}

function Get-SourceVersion { Get-FilesVersion @(Get-ChildItem (Join-Path $root 'patches\mumain') -File | Select-Object -ExpandProperty FullName) }

# Brings the source to the version of our changes. The folder stays the same one, so only what changed is built again. The game
# has its own copy of the program: when this stops in the middle, the game still works.
function Update-ClientSource {
    $stampFile = Get-ServerStampFile $clientSource
    $version = Get-SourceVersion
    # After a conflict somebody works in this folder, so this run goes on with it.
    if ((Get-Stamp $stampFile) -match '^(\S+) merging$') {
        $unmerged = Get-UnmergedFiles $clientSource
        if ($unmerged) { throw "这几个文件还没有合好：$($unmerged -join '，')。在 MuMainSrc 里改好一个，就对它运行 git add，再运行一次。游戏没有动，还能接着玩。" }
        [IO.File]::WriteAllText($stampFile, $Matches[1])
    }
    if ((Get-Stamp $stampFile) -eq $version) { return }

    # A run which was closed in the middle has saved the changes already, and the files may be only half of them.
    if ((Get-Stamp $stampFile) -notmatch ' taking$') {
        Get-Git $clientSource @('update-ref', '-d', 'refs/solo/own')
        $own = Save-OwnChanges $clientSource
        # What was there before stays in the repository under these names.
        $time = Get-Date -Format 'yyyyMMdd-HHmmss'
        Get-Git $clientSource @('update-ref', "refs/solo/before-$time", 'HEAD')
        if ($own) { Get-Git $clientSource @('update-ref', "refs/solo/own-$time", 'refs/solo/own') }
        [IO.File]::WriteAllText($stampFile, "$version taking")
    }
    $hasOwn = [bool](Get-Git $clientSource @('for-each-ref', 'refs/solo/own'))
    $commit = New-ClientCommit $clientSource
    # With the new files in the index the next line takes them away, too. They come back with the other changes.
    Get-Git $clientSource @('add', '-A')
    Get-Git $clientSource @('reset', '-q', '--hard', $commit)
    Get-Git $clientSource @('tag', '-f', 'solo-base', $commit) | Out-Null
    Update-Submodules $clientSource
    if ($hasOwn) {
        Add-OwnChanges $clientSource
        $unmerged = Get-UnmergedFiles $clientSource
        [IO.File]::WriteAllText($stampFile, "$version merging")
        if ($unmerged) { throw "您自己改的和新版改的是同一个地方，没法自动合到一起：$($unmerged -join '，')。游戏没有动，还能接着玩。请在 MuMainSrc 里改好（可以把这段话交给您的 AI 助手），改好一个文件，就对它运行 git add，再运行一次。" }
        Write-Host "  您自己改的也带上了：$(@(Get-Git $clientSource @('diff', '--name-only', 'refs/solo/own^', 'refs/solo/own')) -join '，')"
    }
    [IO.File]::WriteAllText($stampFile, $version)
}

function Wait-GameClosed {
    while (Get-Process Main -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $client 'Main.exe') }) {
        if (-not $isAsking) { throw '新的客户端编译好了，但是游戏正开着。请退出游戏，再运行一次。' }
        [void](Read-Host '新的客户端编译好了，但是游戏正开着。请退出游戏，然后按回车')
    }
}

# The names come from our own lists, or from an official Chinese client. This one is remembered for the next time. When it is
# gone, or somebody filled these files in another way, they stay as they are.
function Add-ChineseNames {
    $local = Join-Path $client 'Data\Local'
    $sourceFile = "$local\Chs\solo-names.txt"
    $source = if ($ChineseLocal) { $ChineseLocal } elseif (Test-Path "$local\Chs\Skill_Chs.bmd") { Get-Stamp $sourceFile } else { '-' }
    $isOfficial = $source -and $source -ne '-'
    if ($isOfficial -and -not (Test-Path -LiteralPath (Join-Path $source 'Skill.bmd'))) { $isOfficial = $false; $source = $null }
    Push-Location $tools
    try {
        if ($isOfficial) { Invoke-Program 'dotnet' @('run', 'ZhClient.cs', '--', 'dump', $source, $work) | Out-Null }
        Invoke-Program 'dotnet' (@('run', 'ZhClient.cs', '--', 'fill', (Join-Path $client 'Data'), $work, 'write') + @(if ($source) { 'again' })) | Out-Null
        if ($source) {
            Invoke-Program 'dotnet' @('run', 'ZhClient.cs', '--', 'legacy', "$local\Eng", $source, $work, "$local\Chs") | Out-Null
            [IO.File]::WriteAllText($sourceFile, $source)
        }
    }
    finally { Pop-Location }
    # These files don't have our own sets yet.
    Invoke-Program $env:SOLO_PERL @((Join-Path $root 'tools\shops\client-items.pl'), (Join-Path $client 'Data\Items')) | Out-Null
    # The pictures with the names of the maps have no Chinese version.
    if (-not (Test-Path "$local\Chs\ImgsMapName")) { Copy-Item "$local\Eng\ImgsMapName" "$local\Chs\ImgsMapName" -Recurse }
    & (Join-Path $tools 'use-chinese.ps1') -Client $client | Out-Null
    if ($source -eq '-') { Write-Host '  任务里的对话还是英文，别的都有中文。' }
}

New-Item -ItemType Directory -Force $work | Out-Null
try {
    if (-not (Test-Path (Join-Path $client 'Main.exe'))) { throw '这个文件夹里没有装好的游戏。请先双击「安装」。' }
    if ($ChineseLocal) {
        foreach ($name in 'item.bmd', 'Skill.bmd', 'NpcName(Chs).txt') {
            if (-not (Test-Path -LiteralPath (Join-Path $ChineseLocal $name))) { throw "$ChineseLocal 里没有 $name。要指到简体中文第六季客户端的 Data\Local 文件夹。" }
        }
        $ChineseLocal = (Resolve-Path -LiteralPath $ChineseLocal).Path
    }
    if ((Test-Path $server) -and -not (Test-OwnSource $server) -and (Get-Stamp (Get-ServerStampFile $server)) -ne (Get-ServerVersion)) {
        throw '服务端还是旧版，和新的客户端合不上。请先双击「更新」，再运行一次。'
    }
    if (-not (Test-Path $clientSource)) {
        Test-Place
        if ($isAsking) {
            Write-Host '这会在您的电脑上编译一份改过的客户端：界面和物品说明是中文，还有说明里标 ★ 的功能。'
            if (-not (Find-VisualStudio)) { Write-Host '要装微软的 Visual Studio 2022 生成工具，装好约 4 GB，同时接受它的许可条款：https://visualstudio.microsoft.com/license-terms/' }
            Write-Host '还要下载客户端的源码、vcpkg 和 Python，它们只放在这个文件夹里，约 8 GB。全部做完可能要一个小时，可以先去做别的。'
            if ((Read-Host '现在开始吗？输入 y 再按回车；不同意就输入 n') -ne 'y') { Write-Host '没有开始。'; exit 0 }
            Write-Host 'Windows 弹出窗口问是否允许时，点「是」。它有时藏在任务栏里闪。'
            $Yes = $true
        }
    }

    Write-Step 1 '检查工具：Git、.NET 10 SDK 和 Visual Studio 2022 生成工具'
    $env:SOLO_PERL = Get-GitPerl
    Install-DotNet
    if (-not (Find-VisualStudio)) { Install-VisualStudio }

    Write-Step 2 '准备 vcpkg 和 Python'
    Install-Vcpkg
    Install-Python

    Write-Step 3 '准备客户端的源码和我们的改动'
    if (-not (Test-Path $clientSource)) {
        New-ClientSource "$clientSource.new"
        Move-Item "$clientSource.new" $clientSource
    }
    elseif (Test-OwnSource $clientSource) { Write-Host '  MuMainSrc 是您自己管理的源码，照它现在的样子编译。想用这里的版本，把它改个名字，再运行一次。' }
    else { Update-ClientSource }

    Write-Step 4 '编译客户端，第一次要 20 到 40 分钟，以后只编译改过的'
    try { Invoke-Program (Join-Path $tools 'build-client.cmd') @('as-is') | Out-Host }
    catch { throw "编译没有成功，原因写在上面。游戏没有动，还能接着玩。" }

    Write-Step 5 '装进游戏'
    Wait-GameClosed
    & (Join-Path $tools 'install-client.ps1') -Client $client | ForEach-Object { Write-Host "  $_" }
    Add-ChineseNames
    [IO.File]::WriteAllText($programStampFile, (Get-ClientVersion))

    Write-Host "`n中文客户端装好了，和以前一样打开游戏就行。" -ForegroundColor Green
}
catch {
    Write-Host "`n停在这里：$($_.Exception.Message)" -ForegroundColor Red
    Write-Host '解决以后再运行一次，做完的步骤会跳过。下载中断的话，直接再运行一次就行。'
    Write-Host '看不懂就把这个窗口里的字发给会电脑的朋友或者 AI 助手，也可以到 https://github.com/kouxing2000/openmu-solo/issues 问。'
    exit 1
}
finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
