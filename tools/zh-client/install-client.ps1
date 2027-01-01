# Puts the client which build-client.cmd made into the game: the program, its library, and the interface files which
# patches\mumain changes, because the build doesn't bring those. What it replaces is kept in server\backups.
#   powershell -ExecutionPolicy Bypass -File tools\zh-client\install-client.ps1
# -Client names another game folder. Run it again after each build. The game has to be closed.
param([string]$Client)
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
if (-not $Client) { $Client = Join-Path $root 'MuMain' }
$source = Join-Path $root 'MuMainSrc'
$build = Join-Path $source 'out\build\windows-x64\src\Release'
$perl = if ($env:SOLO_PERL) { $env:SOLO_PERL } else { "$env:ProgramFiles\Git\usr\bin\perl.exe" }

$files = [ordered]@{}
foreach ($name in 'Main.exe', 'MUnique.Client.Library.dll') { $files[$name] = Join-Path $build $name }
foreach ($line in Get-Content (Join-Path $root 'patches\mumain\client-source.patch') -Encoding UTF8) {
    if ($line -match '^diff --git a/src/bin/(Data/Interface/\S+) b/') { $files[$Matches[1]] = Join-Path $source "src\bin\$($Matches[1])" }
}
foreach ($file in $files.Values) { if (-not (Test-Path $file)) { throw "没有找到 $file。请先运行 build-client.cmd。" } }
if (-not (Test-Path (Join-Path $Client 'Main.exe'))) { throw "$Client 里没有游戏。" }
$Client = (Resolve-Path $Client).Path
if (Get-Process Main -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $Client 'Main.exe') }) { throw '游戏正开着。请先退出游戏，再运行一次。' }

$backup = Join-Path $root "server\backups\client-$(Get-Date -Format 'yyyyMMdd-HHmmss')-before-new-program"
foreach ($name in $files.Keys) {
    $target = Join-Path $Client $name
    if (Test-Path $target) {
        $copy = Join-Path $backup $name
        New-Item -ItemType Directory -Force (Split-Path $copy) | Out-Null
        Copy-Item $target $copy
    }
    New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
    Copy-Item $files[$name] $target -Force
}

# The words in the interface files are English. The Chinese ones are put in again.
& $perl (Join-Path $PSScriptRoot 'interface-words.pl') (Join-Path $PSScriptRoot 'interface-words.tsv') ((Join-Path $Client 'Data\Interface\RmlUi') -replace '\\', '/') (($backup -replace '\\', '/') + '/words')
if ($LASTEXITCODE -ne 0) { throw '界面文件里的中文没有换好。' }
"装好了 $($files.Count) 个文件。旧的在 $backup"
