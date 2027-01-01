# Lets the game client use the Chinese files (Data\Local\Chs) and the simplified Chinese interface.
#   powershell -ExecutionPolicy Bypass -File tools\zh-client\use-chinese.ps1
# -Client names another game folder. It changes only these two lines: in the settings with which the game starts the first time,
# and in those of the current user, if the game was open before. A copy of the old settings stays. Other games stay as they are.
param([string]$Client = (Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'MuMain'))
$ErrorActionPreference = 'Stop'
$Client = (Resolve-Path $Client).Path
if (Get-Process Main -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $Client 'Main.exe') }) { throw 'The game is open, nothing was changed.' }

# The client names the folder of its settings after its own folder and a hash of the path, see UserFolder.cpp.
[long]$hash = 0x84222325L
foreach ($byte in [Text.Encoding]::UTF8.GetBytes($Client)) { $hash = (($hash -bxor $byte) * 0x1B3) % 0x100000000L }
$settings = Join-Path $env:APPDATA ('MuMain\{0}-{1:x8}\config.ini' -f (Split-Path $Client -Leaf), $hash)

foreach ($file in (Join-Path $Client 'config.ini.template'), $settings) {
    if (-not (Test-Path $file)) { continue }
    $old = [IO.File]::ReadAllText($file)
    $new = $old -replace '(?m)^Language=[^\r\n]*', 'Language=Chs' -replace '(?m)^Locale=[^\r\n]*', 'Locale=zh-CN'
    if ($new -ne $old) {
        if ($file -eq $settings) { Copy-Item $file "$file.bak-before-chinese" -Force }
        [IO.File]::WriteAllText($file, $new)
    }
    $file
}
