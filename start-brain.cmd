@echo off
rem Starts the example brain of the AI teammate, see the guide in the folder docs.
rem Which language model it uses is written in tools\brain\brain.json.
rem Press Ctrl+C in this window to stop it.
setlocal
title AI teammate

set "BRAIN=%~dp0tools\brain"
if not exist "%BRAIN%\brain.json" copy "%BRAIN%\brain.example.json" "%BRAIN%\brain.json" >nul
if not exist "%BRAIN%\friends" mkdir "%BRAIN%\friends"

dotnet run "%BRAIN%\brain.cs"

echo.
echo The brain has stopped.
pause
