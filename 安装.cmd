@echo off
rem Double-click: installs the game. It runs setup.ps1, which says what it does and can be repeated.
setlocal
title openmu-solo
if not exist "%~dp0setup.ps1" goto packed
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
set "RESULT=%errorlevel%"
echo.
if not defined NO_PAUSE pause
exit /b %RESULT%

:packed
rem It was opened inside the ZIP file, so Windows unpacked only this file.
chcp 65001 >nul
echo 请先解压：在下载的 ZIP 文件上点右键，选“全部解压缩”，再到解压出来的文件夹里双击“安装”。
echo.
if not defined NO_PAUSE pause
exit /b 1
