@echo off
setlocal
if not exist "%~dp0Cuboterra.pck" (
  echo Cuboterra.pck nao esta nesta pasta. Este .bat nao compila o jogo.
  echo Se voce baixou o codigo-fonte, execute build_windows.bat na pasta acima.
  if not defined CUBOTERRA_NO_PAUSE pause
  exit /b 1
)
set "editor=%~1"
if not defined editor for %%G in (godot.exe) do set "editor=%%~$PATH:G"
if not defined editor set /p "editor=Caminho do executavel Godot 4.7.2: "
set "editor=%editor:"=%"
if not exist "%editor%" exit /b 1
"%editor%" --main-pack "%~dp0Cuboterra.pck"
