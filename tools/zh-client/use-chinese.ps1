# Lets the game client use the Chinese files (Data\Local\Chs) and the simplified Chinese interface.
# Changes only these two lines of the settings of the current user and keeps a copy of the old file.
if (Get-Process Main -ErrorAction SilentlyContinue) { 'The game is open, nothing was changed.'; exit 1 }
$files = @(Get-ChildItem (Join-Path $env:APPDATA 'MuMain') -Directory -Filter 'MuMain-*' | ForEach-Object { Join-Path $_.FullName 'config.ini' } | Where-Object { Test-Path $_ })
if ($files.Count -eq 0) { 'No settings found.'; exit 1 }
foreach ($file in $files) {
    $old = [IO.File]::ReadAllText($file)
    $new = $old -replace '(?m)^Language=[^\r\n]*', 'Language=Chs' -replace '(?m)^Locale=[^\r\n]*', 'Locale=zh-CN'
    if ($new -ne $old) { Copy-Item $file "$file.bak-before-chinese" -Force; [IO.File]::WriteAllText($file, $new) }
    $file
    Get-Content $file | Where-Object { $_ -match '^(Language|Locale|Mode|Width|Height|Font)=' }
}
