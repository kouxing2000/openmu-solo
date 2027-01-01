# Runs setup.ps1, update.ps1 or zh-client.ps1 of another folder like on a new computer: without the other tools of this one in
# the path, without the settings of git, and without the packages which were loaded before. export.sh fills the folder.
#   powershell -ExecutionPolicy Bypass -File .claude\skills\before-commit\scripts\test-install.ps1 C:\mu-test\openmu-solo setup.ps1 -Yes -NoShortcuts -AdminPort 8099
# The rest of the line goes to the script. Write another database into server\db.env of the folder first (DB_HOST=localhost:5434).
# The packages are kept in <folder>.cache for the next run. Delete both folders at the end.
param([string]$Folder, [string]$Script = 'setup.ps1')
$ErrorActionPreference = 'Stop'
$Folder = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $Folder 'server\db.env'))) { throw "There is no server\db.env in $Folder, so $Script would use the database of this computer." }
$cache = "$Folder.cache"
foreach ($name in 'nuget', 'dotnet', 'vcpkg') { New-Item -ItemType Directory -Force (Join-Path $cache $name) | Out-Null }
$gitConfig = Join-Path $cache 'gitconfig'
if (-not (Test-Path -LiteralPath $gitConfig)) { New-Item -ItemType File $gitConfig | Out-Null }

$env:Path = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0;$env:ProgramFiles\Git\cmd;$env:ProgramFiles\dotnet;$env:LOCALAPPDATA\Microsoft\WindowsApps"
$env:GIT_CONFIG_GLOBAL = $gitConfig
$env:NUGET_PACKAGES = Join-Path $cache 'nuget'
$env:DOTNET_CLI_HOME = Join-Path $cache 'dotnet'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$env:VCPKG_DEFAULT_BINARY_CACHE = Join-Path $cache 'vcpkg'
$env:NO_PAUSE = '1'
$env:MSYSTEM = ''
(Get-Process -Id $PID).PriorityClass = 'BelowNormal'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Set-Location -LiteralPath $Folder
$ErrorActionPreference = 'Continue'
$watch = [Diagnostics.Stopwatch]::StartNew()
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script @args | ForEach-Object { '{0:mm\:ss} {1}' -f $watch.Elapsed, $_ }
$code = $LASTEXITCODE
"$Script ended with $code after $([int]$watch.Elapsed.TotalSeconds) s"
exit $code
