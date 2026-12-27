@echo off
rem GMODHearts Setup: double-click this file. It builds Sora from your own Kingdom Hearts II into your own Garry's Mod.
rem Without options it opens a window (this console is then minimised). -Console = the same as text. If the window cannot open, Setup goes on as text by itself.
rem Options (from a command prompt), always as text: -KH2 "<folder>"  -PS2Iso "<file>"  -GMod "<folder>"  -NoMusic  -WhatIf
rem   -Deck "E:\"  makes no Sora, but a copy of the one you have for your own Steam Deck, on a USB stick or SD card
setlocal
if not exist "%~dp0tools\Setup.ps1" goto nozip
if /i "%~1"=="-Console" goto console
if /i "%~1"=="-Window" goto window
if not "%~1"=="" goto options
if not exist "%~dp0tools\SetupWindow.ps1" goto console
rem (this file's own path goes on in a variable: a folder name with an ampersand would otherwise end the line)
set GMODHEARTS_ME="%~f0"
start "GMODHearts Setup" /min "%ComSpec%" /s /c "%%GMODHEARTS_ME%% -Window"
exit /b 0
:window
rem (this file is written when the window is there: only without it, and with an error, Setup goes on as text)
set "GMODHEARTS_OPENED=%TEMP%\gmodhearts-window-%RANDOM%%RANDOM%.txt"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0tools\SetupWindow.ps1"
set RC=%ERRORLEVEL%
if exist "%GMODHEARTS_OPENED%" (
  del "%GMODHEARTS_OPENED%"
  exit /b 0
)
if "%RC%"=="0" exit /b 0
start "GMODHearts Setup" "%ComSpec%" /s /c "%%GMODHEARTS_ME%% -Console"
exit /b 0
:console
set ASKED=1
set ASK=-Ask
if "%~2"=="" goto plain
set ARGS=%*
set ARGS=%ARGS:*-Console=%
goto quotes
:plain
set ARGS=
goto run
:options
set ASK=
set ARGS=%*
:quotes
rem a folder typed with a backslash before the closing quote: \" , which Windows reads as a quote inside the name: double that backslash
set ARGS=%ARGS:\\"=\"%
set ARGS=%ARGS:\"=\\"%
:run
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Setup.ps1" %ASK% %ARGS%
set RC=%ERRORLEVEL%
goto end
:nozip
echo.
echo GMODHearts Setup cannot find its other files.
echo You probably started it from inside the zip file. Please unzip the whole download first:
echo right-click the zip, choose "Extract All...", then open the new folder and double-click Setup.cmd there.
set RC=2
if "%~1"=="" set ASKED=1
:end
if "%GMODHEARTS_NOPAUSE%"=="" if "%ASKED%"=="1" (
  echo.
  pause
)
exit /b %RC%
