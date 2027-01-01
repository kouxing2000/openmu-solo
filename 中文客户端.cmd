@echo off
rem Double-click: builds the client with Chinese windows and puts it into the game. It runs zh-client.ps1, which says what it does and can be repeated.
setlocal
title openmu-solo
if not exist "%~dp0zh-client.ps1" goto packed
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0zh-client.ps1" %*
set "RESULT=%errorlevel%"
echo.
if not defined NO_PAUSE pause
exit /b %RESULT%

:packed
rem It was opened inside the ZIP file, so Windows unpacked only this file.
chcp 65001 >nul
echo 请先解压：在下载的 ZIP 文件上点右键，选“全部解压缩”，解压到原来的文件夹，再到那里双击“中文客户端”。
echo.
if not defined NO_PAUSE pause
exit /b 1
