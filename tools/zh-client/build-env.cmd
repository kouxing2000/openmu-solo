@echo off
rem Opens the compiler environment for the MU client: build-env.cmd <command ...>
rem The Installer folder holds vswhere.exe, which vcvars64.bat and the native build of the .NET library look for.
set VCPKG_DISABLE_METRICS=1
set DOTNET_CLI_TELEMETRY_OPTOUT=1
set "PATH=%PATH%;C:\Program Files (x86)\Microsoft Visual Studio\Installer"
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
set VCPKG_ROOT=%~dp0..\..\downloads\vcpkg
%*
