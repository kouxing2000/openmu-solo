@echo off
rem Builds and runs tests of the client, from the source as it is in MuMainSrc.
rem   .claude\skills\before-commit\scripts\test-client.cmd                          the tests of what we changed
rem   .claude\skills\before-commit\scripts\test-client.cmd test_skill_aim           other ones, by the names in MuMainSrc\tests
rem set TEST_ARGS=-tc=*Jewel* before it runs only the cases with this in their name, and -sf=*test_item_tooltips.cpp the ones
rem of this file. test_item_database_files needs one of them: other cases of it need files of the game which the source doesn't
rem have, and wait behind an error window.
rem Needs the build of tools\zh-client\build-client.cmd, and not at the same time. The first time takes a few minutes.
setlocal
for %%i in ("%~dp0..\..\..\..") do set "ROOT=%%~fi"
set "ENV=%ROOT%\tools\zh-client\build-env.cmd"
set "OUT=out\build\windows-x64"
set "TESTS=%*"
if not defined TESTS set "TESTS=test_ancient_set_options test_text_line_wrap test_item_database"
cd /d "%ROOT%\MuMainSrc" || exit /b 1
if not exist "%OUT%\CMakeCache.txt" (
  echo Build the client first: tools\zh-client\build-client.cmd
  exit /b 1
)
rem The clone of setup.ps1 leaves these files out, but the tests can't be configured without them.
if not exist tests\render\fixtures git sparse-checkout add /tests/render/fixtures/ || exit /b 1
if not exist src\bin\Data\Buffs git sparse-checkout add /src/bin/Data/Items/ /src/bin/Data/Local/Eng/ /src/bin/Data/Local/*.bmd /src/bin/Data/Local/*.json /src/bin/Data/Buffs/ /src/bin/Data/Skills/ /src/bin/Data/Monsters/ || exit /b 1
set RESULT=1
call "%ENV%" cmake -S . -B %OUT% -DBUILD_TESTING=ON > nul || goto :end
call "%ENV%" cmake --build %OUT% --config Release --target %TESTS% --parallel 4 || goto :end
set RESULT=0
for %%t in (%TESTS%) do call :run %%t
:end
rem Without the tests again, so that the next build of the client is as before.
call "%ENV%" cmake -S . -B %OUT% -DBUILD_TESTING=OFF > nul
if %RESULT%==0 (echo OK) else echo NOT OK
exit /b %RESULT%

:run
set "PROGRAM="
for /f "delims=" %%f in ('dir /s /b "%OUT%\tests\%1.exe" 2^>nul') do set "PROGRAM=%%f"
if not defined PROGRAM (
  echo %1 was not built.
  set RESULT=1
  exit /b
)
echo == %1
"%PROGRAM%" %TEST_ARGS% || set RESULT=1
exit /b
