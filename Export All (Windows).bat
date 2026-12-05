@echo off
rem Export the game to all configured platforms.
rem
rem Usage:
rem   Export All (Windows).bat [--Release/-r/-R|--Debug/-d/-D]
rem
rem Exports every platform preset. Set Godot or GODOT_BIN to override the
rem Godot binary used (defaults to "godot" on PATH).

setlocal
set "Mode=release"

:parse
if "%~1"=="" goto run

rem Release flags (--Release, --release, -r, -R)
if /i "%~1"=="--release" goto set_release
if /i "%~1"=="-r" goto set_release

rem Debug flags (--Debug, --debug, -d, -D)
if /i "%~1"=="--debug" goto set_debug
if /i "%~1"=="-d" goto set_debug

rem Help flags (--help, -h, /?)
if /i "%~1"=="--help" goto help
if /i "%~1"=="-h" goto help
if "%~1"=="/?" goto help

echo Unknown argument: %~1
exit /b 1

:set_release
set "Mode=release"
shift
goto parse

:set_debug
set "Mode=debug"
shift
goto parse

:help
echo Export the game to all configured platforms.
echo.
echo Usage:
echo   %~nx0 [--Release/-r/-R^|--Debug/-d/-D]
echo.
echo Exports every platform preset. Set Godot or GODOT_BIN to override the
echo Godot binary used (defaults to "godot" on PATH).
exit /b 0

:run
if "%Godot%"=="" set "Godot=%GODOT_BIN%"
if "%Godot%"=="" (
    echo OPTIONAL: Put Godot Executable Path Under %%Godot%% or %%GODOT_BIN%% (e.g. set GODOT_BIN="C:\path\to\godot.exe")
    set "Default_Godot=godot"
    where godot >nul 2>&1
    if errorlevel 1 set "Default_Godot="
    
    if not "%Default_Godot%"=="" (
        set /p "Godot_Binary=Enter path to Godot executable (default: %Default_Godot%): "
        if "%Godot_Binary%"=="" set "Godot_Binary=%Default_Godot%"
    ) else (
        set /p "Godot_Binary=Enter path to Godot executable: "
    )
) else (
    set "Godot_Binary=%Godot%"
)

rem Strip surrounding quotes if the user pasted a quoted path
set "Godot_Binary=%Godot_Binary:"=%"

if "%Godot_Binary%"=="" (
    echo No Godot Executable Under (empty)
    exit /b 1
)

where "%Godot_Binary%" >nul 2>&1
if errorlevel 1 (
    if not exist "%Godot_Binary%" (
        echo No Godot Executable Under %Godot_Binary%
        exit /b 1
    )
)

set "Fail=0"
set "Count=0"

call :export "Web" "Builds\HTML\Cool Movement Demo.html"
call :export "Windows Desktop" "Builds\Windows\Cool Movement Game.exe"
call :export "Linux" "Builds\Linux\Cool Movement Game.x86_64"
call :export "macOS" "Builds\MacOS\Cool Movement Game.zip"
call :export "Dedicated Server (Windows)" "Builds\Dedicated Server\Cool Movement Dedicated Server.exe"
call :export "Dedicated Server (Linux)" "Builds\Dedicated Server\Cool Movement Dedicated Server.x86_64"

echo.
echo === Export summary (%Mode%) ===
if %Fail%==0 (
    echo   All %Count% platforms exported successfully.
) else (
    echo   %Fail% of %Count% platforms FAILED.
)
exit /b %Fail%

:export
for %%D in ("%~2") do set "Out_Dir=%%~dpD"
if not exist "%Out_Dir%" mkdir "%Out_Dir%"
echo === Exporting %~1 (%Mode%) ===
"%Godot_Binary%" --headless --path . --export-%Mode% "%~1"
if errorlevel 1 (
    echo ERROR: export failed for %~1
    set /a Fail+=1
    set /a Count+=1
    exit /b
)
if exist "%~2" (
    echo OK: %~2
) else (
    echo ERROR: export ran but output missing: %~2
    set /a Fail+=1
)
set /a Count+=1
exit /b
