@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Cuboterra: Godot Standard 4.8, templates 4.8, Windows x64.
rem Uso: build_windows.bat "C:\caminho\Godot_v4.8-stable_win64.exe"

set "EXITCODE=1"
set "GODOT=%~1"
if not defined GODOT set /p "GODOT=Cole o caminho completo do executavel da Godot 4.8: "
set "GODOT=%GODOT:"=%"
if not defined GODOT goto no_editor
if not exist "%GODOT%" goto no_editor
for %%G in ("%GODOT%") do set "GODOT=%%~fG"
rem O executavel _console da Godot, quando presente, preserva as mensagens
rem e o codigo de saida dos comandos em headless.
for %%G in ("%GODOT%") do if exist "%%~dpnG_console.exe" set "GODOT=%%~dpnG_console.exe"

pushd "%~dp0"
if errorlevel 1 goto no_project
set "PROJECT=%CD%"
if not exist "project.godot" goto missing_files
if not exist "export_presets.cfg" goto missing_files
if not exist "tools\check_release.gd" goto missing_files

set "OUT=%PROJECT%\FINAL_GAME"
set "WORK=%OUT%\_build"
set "LOG=%OUT%\compilacao.log"
if not exist "%WORK%\" mkdir "%WORK%"
if not exist "%WORK%\" goto no_output
> "%LOG%" echo Cuboterra - compilacao Windows x64
if errorlevel 1 goto no_output
>> "%LOG%" echo Godot: "%GODOT%"
>> "%LOG%" echo Projeto: "%PROJECT%"
set "STAGE=Conferencia da versao da Godot"
"%GODOT%" --version > "%WORK%\versao.log" 2>&1
set "RESULT=%ERRORLEVEL%"
call :finish_stage "%WORK%\versao.log"
if not "%RESULT%"=="0" goto failed
findstr /B /L /C:"4.8.stable.official." "%WORK%\versao.log" >nul
if errorlevel 1 (
    echo Use a Godot Standard 4.8 stable oficial e seus templates 4.8.
    goto failed
)
set "TEMP_EXE=%WORK%\Cuboterra-%RANDOM%-%RANDOM%.exe"
if exist "%TEMP_EXE%" goto no_output

set "STAGE=1/4 Importacao do projeto"
call :begin_stage
"%GODOT%" --headless --path "%PROJECT%" --import > "%WORK%\etapa-1.log" 2>&1
set "RESULT=%ERRORLEVEL%"
call :finish_stage "%WORK%\etapa-1.log"
if errorlevel 1 goto failed

set "STAGE=2/4 Auditoria dos fontes"
call :begin_stage
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/check_release.gd > "%WORK%\etapa-2.log" 2>&1
set "RESULT=%ERRORLEVEL%"
call :finish_stage "%WORK%\etapa-2.log"
if errorlevel 1 goto failed

set "STAGE=3/4 Exportacao Windows Desktop"
call :begin_stage
"%GODOT%" --headless --path "%PROJECT%" --export-release "Windows Desktop" "%TEMP_EXE%" > "%WORK%\etapa-3.log" 2>&1
set "RESULT=%ERRORLEVEL%"
call :finish_stage "%WORK%\etapa-3.log"
if errorlevel 1 goto export_failed
if not exist "%TEMP_EXE%" goto no_exe

set "STAGE=4/4 Auditoria dos dados dentro do EXE"
call :begin_stage
rem Verifica a partir de fora dos fontes: nao use --path para apontar ao projeto aqui.
pushd "%WORK%"
if errorlevel 1 goto failed
"%GODOT%" --headless --main-pack "%TEMP_EXE%" --script "%PROJECT%\tools\check_release.gd" > "%WORK%\etapa-4.log" 2>&1
set "RESULT=%ERRORLEVEL%"
popd
call :finish_stage "%WORK%\etapa-4.log"
if errorlevel 1 goto failed

set "STAGE=Copiando a build final"
move /Y "%TEMP_EXE%" "%OUT%\Cuboterra.exe" >> "%LOG%" 2>&1
if errorlevel 1 (
    echo Feche o Cuboterra se ele estiver aberto e tente novamente.
    goto failed
)
echo Pronto: "%OUT%\Cuboterra.exe"
>> "%LOG%" echo Build concluida.
set "EXITCODE=0"
goto done

:begin_stage
echo [%STAGE%]...
>> "%LOG%" echo.
>> "%LOG%" echo [%STAGE%]
exit /b 0

:finish_stage
if exist "%~1" type "%~1" >> "%LOG%"
>> "%LOG%" echo Codigo de saida: %RESULT%
exit /b %RESULT%

:export_failed
echo Se o log disser que falta um template, instale os templates 4.8
echo em Editor ^> Gerenciar templates de exportacao.
goto failed

:no_exe
>> "%LOG%" echo A Godot terminou sem criar o executavel.
echo A Godot terminou sem criar o executavel.
goto failed

:failed
echo.
echo Falhou em: %STAGE%.
echo Log completo: "%LOG%"
if defined TEMP_EXE if exist "%TEMP_EXE%" del "%TEMP_EXE%"
goto done

:missing_files
echo Extraia todo o ZIP do codigo-fonte antes de executar o .bat na raiz do projeto.
goto done

:no_output
echo Nao foi possivel escrever em FINAL_GAME. Extraia para uma pasta gravavel.
goto done

:no_editor
echo Godot nao encontrada. Use o caminho do .exe Standard 4.8 ja extraido.
goto finish

:no_project
echo Nao foi possivel abrir a pasta do projeto.
goto finish

:done
popd

:finish
if not defined CUBOTERRA_NO_PAUSE pause
exit /b %EXITCODE%
