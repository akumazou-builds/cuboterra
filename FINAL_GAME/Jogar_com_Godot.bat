@echo off
setlocal
set "editor=%~1"
if not defined editor for %%G in (godot.exe) do set "editor=%%~$PATH:G"
if not defined editor set /p "editor=Caminho do executavel Godot 4.7.2: "
set "editor=%editor:"=%"
if not exist "%editor%" exit /b 1
"%editor%" --main-pack "%~dp0Cuboterra.pck"
