@echo off
setlocal
rem Gera FINAL_GAME\Cuboterra.exe (Windows 64 bits). Requer a Godot Standard 4.7.2 e os templates de exportação instalados.
rem Uso: build_windows.bat "C:\caminho\Godot_v4.x-stable_win64.exe"
set "GODOT=%~1"
if "%GODOT%"=="" set /p GODOT=Caminho completo do godot.exe: 
if not exist "%GODOT%" (
  echo Godot nao encontrada em "%GODOT%".
  exit /b 1
)
if not exist "%~dp0FINAL_GAME" mkdir "%~dp0FINAL_GAME"
echo [1/4] Importando o projeto...
"%GODOT%" --headless --path "%~dp0." --import
if errorlevel 1 exit /b 1
echo [2/4] Conferindo IDs, receitas e slots do Criativo nos fontes...
"%GODOT%" --headless --path "%~dp0." --script res://tools/check_release.gd
if errorlevel 1 exit /b 1
echo [3/4] Exportando o executavel de Windows 64 bits...
"%GODOT%" --headless --path "%~dp0." --export-release "Windows Desktop" "%~dp0FINAL_GAME\Cuboterra.exe"
if errorlevel 1 (
  echo FALHA na exportacao. Verifique se os templates de exportacao estao instalados (Editor ^> Gerenciar Templates).
  exit /b 1
)
echo [4/4] Conferindo os dados incorporados ao executavel...
"%GODOT%" --headless --main-pack "%~dp0FINAL_GAME\Cuboterra.exe" --script "%~dp0tools\check_release.gd"
if errorlevel 1 exit /b 1
echo Pronto: FINAL_GAME\Cuboterra.exe
endlocal
