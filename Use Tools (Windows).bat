@echo off
rem Run one of the developer tools in Tools\ without opening a window.
rem
rem Usage:
rem   Use Tools (Windows).bat [tool name|all] [-h|--help]
rem
rem With no arguments a menu is shown. Pass part of a tool's name to run it
rem straight away (Use Tools (Windows).bat probe),or "all" for the full
rem workflow:reimport the map model,rebake the navigation mesh,then probe,
rem measure and dump it. Set Godot or Godot_Bin to override the Godot binary.
setlocal
cd /d "%~dp0"

if "%~1"=="--help" goto help
if "%~1"=="-h" goto help

rem The tools that can be run:the name shown,the scene to open and a note on
rem when each one earns its keep. The reimport has no scene because it is a
rem flag on Godot rather than a scene of its own.
set "Menu_Name_1=Reimport Map Model"
set "Menu_Scene_1="
set "Menu_Note_1=after editing Main map.glb:runs the import script that scales the model,merges it and adds collision"
set "Menu_Name_2=Bake Main Map"
set "Menu_Scene_2=Tools/Bake Main Map.tscn"
set "Menu_Note_2=after changing the map geometry:rebakes the navigation mesh the enemies walk on"
set "Menu_Name_3=Probe Main"
set "Menu_Scene_3=Tools/Probe Main.tscn"
set "Menu_Note_3=after any map change:surfaces,collision,navigation,spawns,car and player at a glance"
set "Menu_Name_4=Measure Map"
set "Menu_Scene_4=Tools/Measure Map.tscn"
set "Menu_Note_4=when judging a layout change:navigation mesh area next to the old arena's"
set "Menu_Name_5=Dump Materials"
set "Menu_Scene_5=Tools/Dump Materials.tscn"
set "Menu_Note_5=when hunting a material problem:lists every material on the imported map model"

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
set "Failed_Names="
set "Log=%TEMP%\cool_movement_use_tools.log"

rem No argument opens the menu,"all" picks every step in workflow order and
rem anything else is matched against the tool names without caring about case.
if "%~1"=="" goto menu
if /i "%~1"=="all" set "Run_List=1 2 3 4 5"
if /i "%~1"=="all" goto run_list
set "Run_List="
for /L %%I in (1,1,5) do call :match_tool %%I "%~1"
if not "%Run_List%"=="" goto run_list
echo No tool matches "%~1". Available:
for /L %%I in (1,1,5) do call :print_name %%I
exit /b 1

:menu
echo Run which tool?
for /L %%I in (1,1,5) do call :print_tool %%I
echo    0^) Quit
set /p "Choice=> "
if "%Choice%"=="0" exit /b 0
if "%Choice%"=="" exit /b 0
set "Valid=0"
for /L %%I in (1,1,5) do if "%Choice%"=="%%I" set "Valid=1"
if "%Valid%"=="1" goto choice_ok
echo Unknown choice: %Choice%
exit /b 1
:choice_ok
set "Run_List=%Choice%"

:run_list
for %%I in (%Run_List%) do call :run_tool %%I
echo.
echo === Tool summary ===
echo   %Passed% passed, %Failed% failed
if not "%Failed_Names%"=="" echo   Failed:%Failed_Names%
if "%Failed%"=="0" exit /b 0
exit /b 1

:run_tool
set "Menu_Index=%~1"
call set "Tool_Name=%%Menu_Name_%Menu_Index%%%"
call set "Tool_Scene=%%Menu_Scene_%Menu_Index%%%"
echo.
echo === %Tool_Name% ===
if not "%Tool_Scene%"=="" goto run_scene
rem Reimporting changed assets is what runs Tools\Map Model Import.gd.
"%Godot_Binary%" --headless --path . --import > "%Log%" 2>&1
goto tool_done
:run_scene
"%Godot_Binary%" --headless --path . "res://%Tool_Scene%" > "%Log%" 2>&1
:tool_done
set "Status=%ERRORLEVEL%"
type "%Log%"
findstr /c:"SCRIPT ERROR" /c:"Parse Error" "%Log%" >nul 2>&1
if not errorlevel 1 set "Status=1"
if not "%Status%"=="0" goto tool_failed
echo   [PASS] %Tool_Name%
set /a Passed+=1
exit /b
:tool_failed
echo   [FAIL] %Tool_Name%
rem The exit time leak and HDR warnings are engine noise rather than failures.
findstr /c:"SCRIPT ERROR" /c:"Parse Error" /c:"ERROR: " "%Log%" | findstr /v /c:"leaked at exit" /c:"still in use at exit" /c:"HDR output requested"
set /a Failed+=1
set "Failed_Names=%Failed_Names% %Tool_Name%,"
exit /b

:match_tool
set "Menu_Index=%~1"
call set "Menu_Name=%%Menu_Name_%Menu_Index%%%"
echo %Menu_Name%| findstr /i /c:"%~2" >nul 2>&1
if not errorlevel 1 call set "Run_List=%%Run_List%% %Menu_Index%"
exit /b

:print_tool
set "Menu_Index=%~1"
call set "Menu_Name=%%Menu_Name_%Menu_Index%%%"
call set "Menu_Note=%%Menu_Note_%Menu_Index%%%"
echo   %Menu_Index%) %Menu_Name% - %Menu_Note%
exit /b

:print_name
set "Menu_Index=%~1"
call set "Menu_Name=%%Menu_Name_%Menu_Index%%%"
echo   %Menu_Name%
exit /b

:help
echo Run one of the developer tools in Tools\ without opening a window.
echo.
echo Usage:
echo   %~nx0 [tool name^|all] [-h^|--help]
echo.
echo With no arguments a menu is shown. Pass part of a tool's name to run it
echo straight away,for example %~nx0 probe,or "all" for the full workflow:
echo reimport the map model,rebake the navigation mesh,then probe,measure and
echo dump it. Set Godot or Godot_Bin to override the Godot binary.
exit /b 0
