@echo off
rem Opens the compiler environment for the MU client: build-env.cmd <command ...>
rem The Installer folder holds vswhere.exe, which vcvars64.bat and the native build of the .NET library look for.
rem It also says where Visual Studio 2022 is, which has the compiler, the Windows SDK and CMake.
set VCPKG_DISABLE_METRICS=1
set DOTNET_CLI_TELEMETRY_OPTOUT=1
rem The client builds with a .NET home of its own. Without this, .NET adds a folder of it to the PATH of the user for good.
set DOTNET_ADD_GLOBAL_TOOLS_TO_PATH=false
set "PATH=%PATH%;C:\Program Files (x86)\Microsoft Visual Studio\Installer"
set "VS="
for /f "usebackq delims=" %%i in (`vswhere.exe -latest -products * -version "[17.0,18.0)" -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.Windows11SDK.26100 Microsoft.VisualStudio.Component.VC.CMake.Project -property installationPath`) do set "VS=%%i"
if not defined VS echo Visual Studio 2022 with C++ was not found. zh-client.ps1 installs it. & exit /b 1
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
set VCPKG_ROOT=%~dp0..\..\downloads\vcpkg
%*
