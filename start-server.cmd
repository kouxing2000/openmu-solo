@echo off
rem Starts the local OpenMU server with the PostgreSQL database.
rem Press Ctrl+C in this window to stop the server.
setlocal
title OpenMU Server

set "ROOT=%~dp0"
set "ENVFILE=%ROOT%server\db.env"
set "APP=%ROOT%OpenMU\src\Startup\bin\Release"
rem A terminal which is older than the installation of .NET doesn't find it.
where dotnet >nul 2>nul || set "PATH=%PATH%;%ProgramFiles%\dotnet"

netstat -ano -p TCP | findstr /r /c:":44406 .*LISTENING" >nul
if not errorlevel 1 (
  echo The server is already running.
  if not defined NO_PAUSE pause
  exit /b 0
)

if not exist "%ENVFILE%" (
  echo Database settings not found: "%ENVFILE%"
  pause
  exit /b 1
)
if not exist "%APP%\MUnique.OpenMU.Startup.dll" (
  echo Server build not found: "%APP%"
  pause
  exit /b 1
)

for /f "usebackq tokens=1,* delims==" %%A in ("%ENVFILE%") do set "%%A=%%B"

rem The admin panel is reachable from this computer only.
set "ASPNETCORE_URLS=http://localhost:80"

rem Only this computer can join the game, until friends.ps1 opens it for others.
set "LISTEN_IP=127.0.0.1"
set "ADDRESS=loopback"
if exist "%ROOT%server\friends-can-join" (
  set "LISTEN_IP="
  set "ADDRESS=local"
)

rem An AI friend is saved here before the admin panel deletes it.
set "TEAMMATE_BACKUP_PATH=%ROOT%server\backups\friends"

rem Give the memory back which is not needed anymore, instead of keeping it for a busy server.
if not defined DOTNET_gcServer set "DOTNET_gcServer=0"

cd /d "%APP%"
dotnet MUnique.OpenMU.Startup.dll -autostart -resolveIP:%ADDRESS% %*

echo.
echo The server has stopped.
if not defined NO_PAUSE pause
