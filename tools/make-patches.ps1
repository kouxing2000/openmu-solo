# Writes our changes of the server (OpenMU) and of the client (MuMainSrc) into the folder patches.
#   powershell -ExecutionPolicy Bypass -File tools\make-patches.ps1
# The version of the original code which a patch belongs to stands in the base.txt next to it.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$patches = Join-Path $root 'patches'

# Every changed file belongs to exactly one patch. What isn't listed here goes into 5-game-rules.
$server = [ordered]@{
    '1-bots'           = 'src/GameLogic/Bots', 'src/GameLogic/Offline', 'src/TeammateBrain', 'src/Persistence/Teammates', 'src/Persistence/EntityFramework/Teammates', 'src/Persistence/EntityFramework/Migrations/Teammates', 'src/Web/AdminPanel.Operations/Teammates', 'src/Web/AdminPanel/Pages/AiFriend*'
    '2-commands'       = 'src/GameLogic/PlugIns/ChatCommands', 'src/GameLogic/PlayerActions/Chat', 'src/GameLogic/Views/Inventory', 'src/GameServer/RemoteView', 'src/Network', 'docs/Packets'
    '3-castle-siege'   = 'src/GameLogic/CastleSiege', 'src/GameLogic/Views/CastleSiege'
    '4-texts'          = 'src/GameLogic/Properties', 'src/GameServer/Properties', 'src/DataModel/CultureHelper.cs'
    '6-tests-and-docs' = 'tests', 'docs-website'
}
$server['5-game-rules'] = @('.') + ($server.Values | ForEach-Object { $_ } | ForEach-Object { ":!$_" })

# The build writes these files.
$generated = ':!src/Persistence/EntityFramework/Model/BasicModelConverter.Generated.cs', ':!src/Web/Map/wwwroot/js'

function Write-Patch([string]$Source, [string]$Base, [string]$File, [string[]]$Paths) {
    & git -C $Source -c core.safecrlf=false diff --no-color --no-ext-diff --full-index --binary "--output=$File" $Base -- @Paths
    if ($LASTEXITCODE -ne 0) { throw "git diff failed: $File" }
    Write-Host ('{0,4} files  {1}' -f @(Select-String -Path $File -Pattern '^diff --git').Count, $File.Substring($root.Length + 1))
}

function Test-NewFile([string]$Source) {
    $new = & git -C $Source ls-files --others --exclude-standard
    if ($new) { throw "These new files would be missing, run 'git add' for them first:`n$($new -join "`n")" }
}

$source = Join-Path $root 'OpenMU'
Test-NewFile $source
$base = (Get-Content "$patches\openmu\base.txt").Trim()
foreach ($name in $server.Keys | Sort-Object) { Write-Patch $source $base "$patches\openmu\$name.patch" ($server[$name] + $generated) }

$source = Join-Path $root 'MuMainSrc'
if (Test-Path $source) {
    Test-NewFile $source
    Write-Patch $source (Get-Content "$patches\mumain\base.txt").Trim() "$patches\mumain\client-source.patch" '.'
}
