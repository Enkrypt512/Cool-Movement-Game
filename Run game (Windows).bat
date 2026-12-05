@echo off
rem Run the game.
rem
rem Usage:
rem   Run game (Windows).bat [--Headless/-h/-H] [--help] [Game arguments...]
rem
rem With no options the game opens a window. Any argument that is not --Headless
rem (or -h/-H) is handed straight to the game. The script prefers the exported
rem Windows build; if it is missing it falls back to the Godot binary. Set Godot
rem or Godot_Bin to override the Godot binary used.
setlocal
cd /d "%~dp0"

set "Headless=0"
set "Arguments="

:parse
if "%~1"=="" goto done

rem Headless flags: --Headless, --headless, -h, -H
if /i "%~1"=="--headless" goto set_headless
if /i "%~1"=="-h" goto set_headless

rem Help flags: --help, /?
if /i "%~1"=="--help" goto help
if "%~1"=="/?" goto help

rem Each argument keeps its own quotes so that a value containing spaces
rem reaches the game as a single argument.
set "Arguments=%Arguments% "%~1""
shift
goto parse

:set_headless
set "Headless=1"
shift
goto parse

:help
echo Run the game.
echo.
echo Usage:
echo   %~nx0 [--Headless/-h/-H] [--help] [Game arguments...]
echo.
echo With no options the game opens a window. Any argument that is not --Headless
echo (or -h/-H) is handed straight to the game. The script prefers the exported
echo Windows build; if it is missing it falls back to the Godot binary. Set Godot
echo or Godot_Bin to override the Godot binary used.
exit /b 0

:done
set "Mode_Flags="
if "%Headless%"=="1" set "Mode_Flags=--headless"

rem Match the architecture that export_presets.cfg builds for this host. These
rem checks use goto rather than "if exist ( ... )": a parenthesised block that
rem contains parenthesised text gets mis-parsed by cmd.
set "Game_Exe=Cool Movement Game.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "Game_Exe=Cool Movement Game ARM64.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" set "Game_Exe=Cool Movement Game 32.exe"
set "Game_Path=Builds\Windows\%Game_Exe%"

if not exist "%Game_Path%" goto resolve_godot
echo Using exported build: %Game_Path% %Arguments%
start "" "%Game_Path%" %Mode_Flags% -- %Arguments%
exit /b 0

:resolve_godot
rem Resolve the Godot binary: %Godot%, then %Godot_Bin%, then %PATH%, then prompt.
rem NOTE: no parentheses inside any echo within a block -- cmd mis-parses the
rem block boundary when they appear, which silently detaches the else branch.
if not "%Godot%"=="" set "Godot_Binary=%Godot%"
if not "%Godot_Bin%"=="" set "Godot_Binary=%Godot_Bin%"
if not "%Godot_Binary%"=="" goto launch_godot

echo OPTIONAL: Put the Godot Executable Path Under the Godot variable, for example: set Godot=C:\path\to\godot.exe
set "Default_Godot=godot"
where godot >nul 2>&1
if errorlevel 1 set "Default_Godot="
if "%Default_Godot%"=="" goto prompt_no_default
set /p "Godot_Binary=Enter path to Godot executable [default %Default_Godot%]: "
if "%Godot_Binary%"=="" set "Godot_Binary=%Default_Godot%"
goto launch_godot
:prompt_no_default
set /p "Godot_Binary=Enter path to Godot executable: "

:launch_godot
set "Godot_Binary=%Godot_Binary:"=%"
if "%Godot_Binary%"=="" (
    echo No Godot executable was given and none was found on PATH.
    exit /b 1
)
where "%Godot_Binary%" >nul 2>&1
if errorlevel 1 if not exist "%Godot_Binary%" (
    echo No Godot executable found at "%Godot_Binary%"
    exit /b 1
)

echo Using: %Godot_Binary% %Mode_Flags% --path . -- %Arguments%
start "" "%Godot_Binary%" %Mode_Flags% --path . -- %Arguments%
exit /b 0
