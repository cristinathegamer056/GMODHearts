# Builds our stand-in for vgmstream's libg719_decode.dll (native\g719stub) with the Visual Studio 2022 C compiler of this PC.
#   Build-G719Stub.ps1            -> build\g719stub\libg719_decode.dll   (tools\Make-PlayerKit.ps1 puts it into the player kit)
# One small file, a second of work: no heavy lock. The same source gives the same bytes (/Brepro). Exit 0 built, 1 failed.
. "$PSScriptRoot\Common.ps1"
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = if (Test-Path -LiteralPath $vswhere) { & $vswhere -latest -version '[17.0,18.0)' -property installationPath | Select-Object -First 1 }
if (-not $vs) { $vs = "$env:ProgramFiles\Microsoft Visual Studio\2022\Community" }
$vars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
if (-not (Test-Path -LiteralPath $vars)) { Write-Output "Build-G719Stub: Visual Studio 2022 C++ tools not found ($vars)"; exit 1 }
$src = Join-Path $Repo 'native\g719stub'
$out = Join-Path $Root 'build\g719stub'
New-Item -ItemType Directory -Force $out | Out-Null
$dll = Join-Path $out 'libg719_decode.dll'
if (Test-Path -LiteralPath $dll) { Remove-Item -LiteralPath $dll -Force }
$bat = Join-Path $out 'build.bat'
Set-Content -Encoding ASCII -LiteralPath $bat @('@echo off', "call `"$vars`" >nul", 'cd /d "%~dp0"',
    "cl /nologo /O1 /GS- /W4 /LD `"$src\g719_stub.c`" /Felibg719_decode.dll /link /NOENTRY /NODEFAULTLIB /Brepro /DEF:`"$src\libg719_decode.def`"")
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& cmd /c "`"$bat`"" 2>&1 | ForEach-Object { "$_" }
$rc = $LASTEXITCODE; $ErrorActionPreference = $old
if ($rc -ne 0 -or -not (Test-Path -LiteralPath $dll)) { Write-Output "Build-G719Stub: FAILED (exit $rc)"; exit 1 }
Write-Output "Build-G719Stub: $dll ($((Get-Item -LiteralPath $dll).Length) bytes)"
exit 0
