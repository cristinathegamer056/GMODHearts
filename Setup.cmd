@echo off
rem GMODHearts Setup: double-click this file. It builds Sora from your own Kingdom Hearts II into your own Garry's Mod.
rem Options (from a command prompt): -KH2 "<folder>"  -PS2Iso "<file>"  -GMod "<folder>"  -NoMusic  -WhatIf
setlocal
if not exist "%~dp0tools\Setup.ps1" goto nozip
if "%~1"=="" (
  "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Setup.ps1" -Ask
) else goto options
set RC=%ERRORLEVEL%
goto end
:options
rem a folder typed with a backslash before the closing quote: \" , which Windows reads as a quote inside the name: double that backslash
set ARGS=%*
set ARGS=%ARGS:\\"=\"%
set ARGS=%ARGS:\"=\\"%
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Setup.ps1" %ARGS%
set RC=%ERRORLEVEL%
goto end
:nozip
echo.
echo GMODHearts Setup cannot find its other files.
echo You probably started it from inside the zip file. Please unzip the whole download first:
echo right-click the zip, choose "Extract All...", then open the new folder and double-click Setup.cmd there.
set RC=2
:end
if "%GMODHEARTS_NOPAUSE%"=="" if "%~1"=="" (
  echo.
  pause
)
exit /b %RC%
