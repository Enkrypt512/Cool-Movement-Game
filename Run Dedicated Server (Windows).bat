@echo off
rem Start a dedicated server for the game.
rem
rem Usage:
rem   Run Dedicated Server (Windows).bat [--Port/-p 8789] [--Password/-P mypass] [--Name/-n/-N "My Server"] ^
rem                            [--Max-Players/-m/-M 32] [-h|--help]
rem
rem With no options the server runs on the default port 8789 with no password,
rem 32 max players and 5 minute rounds.
rem The script prefers the exported dedicated server build; if it is missing it
rem falls back to the normal Windows build, then to the Godot binary.
setlocal
cd /d "%~dp0"

set "Port="
set "Password="
set "Name="
set "Max_Players="

:loop
if "%~1"=="" goto done

rem Port: --Port (any case) or -p (lowercase only)
if /i "%~1"=="--port" goto set_port
if "%~1"=="-p" goto set_port

rem Password: --Password (any case) or -P (uppercase only)
if /i "%~1"=="--password" goto set_password
if "%~1"=="-P" goto set_password

rem Name: --Name, -n, -N (any case)
if /i "%~1"=="--name" goto set_name
if /i "%~1"=="-n" goto set_name

rem Max-Players: --Max-Players, -m, -M (any case)
if /i "%~1"=="--max-players" goto set_max_players
if /i "%~1"=="-m" goto set_max_players

rem Help: --help, -h, /?
if /i "%~1"=="--help" goto help
if /i "%~1"=="-h" goto help
if "%~1"=="/?" goto help

echo Unknown argument: %~1
exit /b 1

:set_port
if "%~2"=="" ( echo Missing value for %~1 & exit /b 1 )
set "Port=%~2"
shift
shift
goto loop

:set_password
if "%~2"=="" ( echo Missing value for %~1 & exit /b 1 )
set "Password=%~2"
shift
shift
goto loop

:set_name
if "%~2"=="" ( echo Missing value for %~1 & exit /b 1 )
set "Name=%~2"
shift
shift
goto loop

:set_max_players
if "%~2"=="" ( echo Missing value for %~1 & exit /b 1 )
set "Max_Players=%~2"
shift
shift
goto loop

:help
echo Start a dedicated server for the game.
echo.
echo Usage:
echo   %~nx0 [--Port/-p 8789] [--Password/-P mypass] [--Name/-n/-N "My Server"]
echo                            [--Max-Players/-m/-M 32] [-h^|--help]
echo.
echo With no options the server runs on the default port 8789 with no password,
echo 32 max players and 5 minute rounds.
echo The script prefers the exported dedicated server build; if it is missing it
echo falls back to the normal Windows build, then to the Godot binary.
exit /b 0

:done
rem Each value keeps its own quotes so that a server name or password
rem containing spaces reaches the game as a single argument, the same way the
rem array in the Linux launcher keeps them together.
set "Arguments=--dedicated"
if not "%Port%"=="" set "Arguments=%Arguments% --port "%Port%""
if not "%Password%"=="" set "Arguments=%Arguments% --password "%Password%""
if not "%Name%"=="" set "Arguments=%Arguments% --name "%Name%""
if not "%Max_Players%"=="" set "Arguments=%Arguments% --max-players "%Max_Players%""

set "Server_Port=8789"
if not "%Port%"=="" set "Server_Port=%Port%"
set "Endpoint="
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "$p='%Server_Port%'; $ip = Get-NetIPAddress -AddressFamily IPv4 ^| Where-Object { $_.IPAddress -ne '127.0.0.1' -and $_.PrefixOrigin -ne 'WellKnown' } ^| Sort-Object InterfaceMetric ^| Select-Object -First 1 -ExpandProperty IPAddress; if (-not $ip) { $ip = '127.0.0.1' }; Write-Output ('[' + $ip + ':' + $p + ']')"`) do set "Endpoint=%%i"

rem Match the architecture that export_presets.cfg builds for this host, then
rem resolve the candidate paths. These checks are deliberately written with
rem goto instead of "if exist ( ... )": a parenthesised block that contains
rem parenthesised text gets mis-parsed by cmd, and the dedicated build
rem directory name legally contains a "(".
set "Dedicated_Exe=Cool Movement Server.exe"
set "Game_Exe=Cool Movement Game.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "Dedicated_Exe=Cool Movement Server ARM64.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "Game_Exe=Cool Movement Game ARM64.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" set "Dedicated_Exe=Cool Movement Server 32.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" set "Game_Exe=Cool Movement Game 32.exe"
set "Dedicated_Path=Builds\Dedicated Server (Windows)\%Dedicated_Exe%"
set "Legacy_Path=Builds\Dedicated Server\Cool Movement Dedicated Server.exe"
set "Game_Path=Builds\Windows\%Game_Exe%"

rem First entry is what export_presets.cfg writes; the second keeps builds made
rem by older naming working; the rest fall back to the normal game build.
if not exist "%Dedicated_Path%" goto try_legacy_path
echo Dedicated server started on: %Endpoint%
echo Using exported build: %Dedicated_Path% %Arguments%
start "" /b "%Dedicated_Path%" -- %Arguments%
goto console_loop

:try_legacy_path
if not exist "%Legacy_Path%" goto try_game_path
echo Dedicated server started on: %Endpoint%
echo Using exported build: %Legacy_Path% %Arguments%
start "" /b "%Legacy_Path%" -- %Arguments%
goto console_loop

:try_game_path
if not exist "%Game_Path%" goto resolve_godot
echo Dedicated server started on: %Endpoint%
echo Using exported build: %Game_Path% %Arguments%
start "" /b "%Game_Path%" -- %Arguments%
goto console_loop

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
goto prompt_done
:prompt_no_default
set /p "Godot_Binary=Enter path to Godot executable: "
:prompt_done

:launch_godot
if "%Godot_Binary%"=="" (
    echo No Godot executable was given and none was found on PATH.
    exit /b 1
)
where "%Godot_Binary%" >nul 2>&1
if errorlevel 1 if not exist "%Godot_Binary%" (
    echo No Godot executable found at "%Godot_Binary%"
    exit /b 1
)

echo Dedicated server started on: %Endpoint%
echo Using: %Godot_Binary% --headless --path . res://Scenes/Server.tscn -- %Arguments%
start "" /b "%Godot_Binary%" --headless --path . res://Scenes/Server.tscn -- %Arguments%

:console_loop
if exist server_command.txt del server_command.txt
echo Server console ready. Type commands or messages:
:read_loop
set /p "Line=> "
if not "%Line%"=="" echo %Line% >> server_command.txt
goto read_loop
