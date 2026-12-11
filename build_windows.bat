@echo off
setlocal
rem Gera FINAL_GAME\Cuboterra.exe (Windows 64 bits). Requer a Godot 4.3+ e os templates de exportação instalados.
rem Uso: build_windows.bat "C:\caminho\Godot_v4.x-stable_win64.exe"
set "GODOT=%~1"
if "%GODOT%"=="" set /p GODOT=Caminho completo do godot.exe: 
if not exist "%GODOT%" (
  echo Godot nao encontrada em "%GODOT%".
  exit /b 1
)
if not exist "%~dp0FINAL_GAME" mkdir "%~dp0FINAL_GAME"
echo [1/2] Importando o projeto...
"%GODOT%" --headless --path "%~dp0." --import
echo [2/2] Exportando o executavel de Windows 64 bits...
"%GODOT%" --headless --path "%~dp0." --export-release "Windows Desktop" "%~dp0FINAL_GAME\Cuboterra.exe"
if errorlevel 1 (
  echo FALHA na exportacao. Verifique se os templates de exportacao estao instalados (Editor ^> Gerenciar Templates).
  exit /b 1
)
echo Pronto: FINAL_GAME\Cuboterra.exe
endlocal
