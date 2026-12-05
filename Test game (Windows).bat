@echo off
rem Run every headless test suite.
rem
rem Usage:
rem   Test game (Windows).bat [-h|--help]
rem
rem Runs the editor parse scan, then every Tests\*.tscn scene headlessly, and
rem reports a per suite pass or fail. Exits non zero if any suite fails or any
rem script error shows up. Set Godot or Godot_Bin to override the Godot binary.
setlocal
cd /d "%~dp0"

if "%~1"=="--help" goto help
if "%~1"=="-h" goto help
if not "%~1"=="" (
    echo Unknown argument: %~1
    exit /b 1
)

rem Resolve the Godot binary: %Godot%, then %Godot_Bin%, then %PATH%, then prompt.
rem NOTE: no parentheses inside any echo within a block -- cmd mis-parses the
rem block boundary when they appear, which silently detaches the else branch.
if not "%Godot%"=="" set "Godot_Binary=%Godot%"
if not "%Godot_Bin%"=="" set "Godot_Binary=%Godot_Bin%"
if not "%Godot_Binary%"=="" goto have_godot

echo OPTIONAL: Put the Godot Executable Path Under the Godot variable, for example: set Godot=C:\path\to\godot.exe
set "Default_Godot=godot"
where godot >nul 2>&1
if errorlevel 1 set "Default_Godot="
if "%Default_Godot%"=="" goto prompt_no_default
set /p "Godot_Binary=Enter path to Godot executable [default %Default_Godot%]: "
if "%Godot_Binary%"=="" set "Godot_Binary=%Default_Godot%"
goto have_godot
:prompt_no_default
set /p "Godot_Binary=Enter path to Godot executable: "

:have_godot
if "%Godot_Binary%"=="" (
    echo No Godot executable was given and none was found on PATH.
    exit /b 1
)
where "%Godot_Binary%" >nul 2>&1
if errorlevel 1 if not exist "%Godot_Binary%" (
    echo No Godot executable found at "%Godot_Binary%"
    exit /b 1
)

set "Passed=0"
set "Failed=0"
set "Log=%TEMP%\cool_movement_test.log"

echo === Parse scan ===
"%Godot_Binary%" --headless --path . --editor --quit > "%Log%" 2>&1
findstr /c:"SCRIPT ERROR" /c:"Parse Error" "%Log%" >nul 2>&1
if not errorlevel 1 goto scan_failed
echo   [PASS] parse scan
set /a Passed+=1
goto suites

:scan_failed
echo   [FAIL] parse scan
findstr /c:"SCRIPT ERROR" /c:"Parse Error" "%Log%"
set /a Failed+=1

:suites
echo.
echo === Test suites ===
for %%S in ("Tests\*.tscn") do call :run_suite %%S

echo.
echo === Test summary ===
echo   %Passed% passed, %Failed% failed
if %Failed%==0 exit /b 0
exit /b 1

:run_suite
set "Scene=%~1"
set "Scene_Path=res://%Scene:\=/%"
"%Godot_Binary%" --headless --path . "%Scene_Path%" > "%Log%" 2>&1
set "Status=%ERRORLEVEL%"
findstr /c:"SCRIPT ERROR" /c:"Parse Error" "%Log%" >nul 2>&1
if not errorlevel 1 set "Status=1"
set "Summary="
for /f "delims=" %%L in ('findstr /c:"checks," "%Log%"') do set "Summary=%%L"
if not "%Status%"=="0" goto suite_failed
echo   [PASS] %Scene% %Summary%
set /a Passed+=1
exit /b

:suite_failed
echo   [FAIL] %Scene% %Summary%
findstr /c:"  FAIL" /c:"SCRIPT ERROR" /c:"Parse Error" "%Log%"
set /a Failed+=1
exit /b

:help
echo Run every headless test suite.
echo.
echo Usage:
echo   %~nx0 [-h^|--help]
echo.
echo Runs the editor parse scan, then every Tests\*.tscn scene headlessly, and
echo reports a per suite pass or fail. Exits non zero if any suite fails or any
echo script error shows up. Set Godot or Godot_Bin to override the Godot binary.
exit /b 0
