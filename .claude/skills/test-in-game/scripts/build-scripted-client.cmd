@echo off
rem Builds a second client which scripts can drive, see MuMainSrc\docs\control-socket.md: build-scripted-client.cmd
rem It is only for tests and pictures on this computer. The client which the player uses is not touched.
rem Builds MuMainSrc as it is. Run tools\zh-client\build-client.cmd once before, it prepares the Chinese texts and vcpkg.
setlocal
for %%i in ("%~dp0..\..\..\..") do set "ROOT=%%~fi"
set "R=%ROOT:\=/%"
set "HERE=%ROOT%\tools\zh-client\"
set "OUT=%ROOT%\MuMainSrc\out\build\scripted"
cd /d "%ROOT%\MuMainSrc" || exit /b 1
call "%HERE%build-env.cmd" cmake --preset windows-x64 -B "%OUT%" -DENABLE_CONTROL_SOCKET=ON "-DVCPKG_MANIFEST_DIR=%R%/downloads/vcpkg-manifest" "-DVCPKG_OVERLAY_TRIPLETS=%R%/MuMainSrc/cmake/triplets" "-DVCPKG_INSTALL_OPTIONS=--x-abi-tools-use-exact-versions" "-DMU_LOCALIZATION_OVERLAY_DIR=%R%/tools/zh-client/interface/overlay" -DMU_COPY_RUNTIME_ASSETS=OFF "-DPython3_EXECUTABLE=%R%/downloads/build-tools/python/tools/python.exe" || exit /b 1
mkdir "%OUT%\src\Release" 2>nul
copy /y "%ROOT%\MuMain\vcruntime140*.dll" "%OUT%\src\Release\" >nul
copy /y "%ROOT%\MuMain\msvcp140*.dll" "%OUT%\src\Release\" >nul
call "%HERE%build-env.cmd" cmake --build "%OUT%" --config Release --target Main --parallel 8 || exit /b 1
