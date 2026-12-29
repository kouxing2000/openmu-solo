@echo off
rem Builds the MuMain client with the Chinese interface texts of this folder: build-client.cmd
rem build-client.cmd as-is   builds MuMainSrc as it is, with changes which are not in patches\mumain yet
rem Needs: MuMainSrc (clone of Mutizens/MuMain with submodules at the version in patches\mumain\base.txt), downloads\vcpkg,
rem Visual Studio 2022 Build Tools with C++, .NET 10 SDK, Python 3 (downloads\build-tools\python) and the perl of Git.
rem The clone may leave out src/bin/Data except src/bin/Data/Interface/RmlUi, which the build checks (git sparse-checkout).
rem vcpkg.json here is the client's own one without the shader compilers - the client brings its shaders ready made.
setlocal
set "HERE=%~dp0"
for %%i in ("%HERE%..\..") do set "ROOT=%%~fi"
set "R=%ROOT:\=/%"
if not exist "%ROOT%\downloads\vcpkg-manifest" mkdir "%ROOT%\downloads\vcpkg-manifest"
copy /y "%HERE%vcpkg.json" "%ROOT%\downloads\vcpkg-manifest\" >nul
"%ProgramFiles%\Git\usr\bin\perl.exe" "%HERE%interface\make-overlay.pl" "%HERE%interface" "%HERE%interface\overlay" || exit /b 1
"%ProgramFiles%\Git\usr\bin\perl.exe" "%HERE%interface\check-overlay.pl" "%ROOT%\MuMainSrc\src\Localization" "%HERE%interface\overlay" || exit /b 1
cd /d "%ROOT%\MuMainSrc" || exit /b 1
rem Our changes of the program code: see patches\mumain. The patch is skipped when it is already in.
if /i not "%~1"=="as-is" git apply --ignore-whitespace --check -R "%ROOT%\patches\mumain\client-source.patch" 2>nul || git apply --ignore-whitespace "%ROOT%\patches\mumain\client-source.patch" || exit /b 1
call "%HERE%build-env.cmd" cmake --preset windows-x64 "-DVCPKG_MANIFEST_DIR=%R%/downloads/vcpkg-manifest" "-DVCPKG_OVERLAY_TRIPLETS=%R%/MuMainSrc/cmake/triplets" "-DVCPKG_INSTALL_OPTIONS=--x-abi-tools-use-exact-versions" "-DMU_LOCALIZATION_OVERLAY_DIR=%R%/tools/zh-client/interface/overlay" -DMU_COPY_RUNTIME_ASSETS=OFF "-DPython3_EXECUTABLE=%R%/downloads/build-tools/python/tools/python.exe" || exit /b 1
rem The last step looks for the C++ runtime next to the program; Windows itself does not bring all of it.
mkdir "%ROOT%\MuMainSrc\out\build\windows-x64\src\Release" 2>nul
copy /y "%ROOT%\MuMain\vcruntime140*.dll" "%ROOT%\MuMainSrc\out\build\windows-x64\src\Release\" >nul
copy /y "%ROOT%\MuMain\msvcp140*.dll" "%ROOT%\MuMainSrc\out\build\windows-x64\src\Release\" >nul
call "%HERE%build-env.cmd" cmake --build --preset windows-x64-release --parallel 8 || exit /b 1
