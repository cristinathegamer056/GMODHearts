# Fetch and build the pinned LuaJIT 2.1 for the offline Lua tests (tools\luajit\src and \bin, both git-ignored).
# Versions and URL: tools\luajit\VERSIONS.md (keep both in sync). Approved by the user 2026-12-08, into this folder only.
#   Get-LuaJit.ps1     exit 0 = tools\luajit\bin\luajit.exe present
# Needs Visual Studio 2022 (msvcbuild.bat). Takes the heavy lock while compiling (short CPU spike).
. "$PSScriptRoot\Common.ps1"
$Url = 'https://github.com/LuaJIT/LuaJIT.git'
$Sha = 'b82d612fe6d4d9901e63cb9fb9d7ddd201b03180'
$Vs  = "$env:ProgramFiles\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
$Dir = Join-Path $Repo 'tools\luajit'
$Src = Join-Path $Dir 'src'
$Bin = Join-Path $Dir 'bin'
if (Test-Path (Join-Path $Bin 'luajit.exe')) { Write-Output "luajit present: $Bin"; exit 0 }
if (-not (Test-Path $Vs)) { throw "VS 2022 not found: $Vs" }
New-Item -ItemType Directory -Force $Dir | Out-Null
if (-not (Test-Path (Join-Path $Src '.git'))) { & git clone -q $Url $Src; if ($LASTEXITCODE -ne 0) { throw 'git clone failed' } }
& git -C $Src -c advice.detachedHead=false checkout -q $Sha
if ($LASTEXITCODE -ne 0) { throw "checkout $Sha failed" }
& (Join-Path $PSScriptRoot 'HeavyLock.ps1') -Take -Owner luajit-build
if ($LASTEXITCODE -ne 0) { throw 'heavy lock busy' }
try {
    $bat = Join-Path $Dir 'build.bat'   # inside git-ignored tools\luajit
    Set-Content -Encoding ASCII $bat @("@echo off", "set NoDefaultCurrentDirectoryInExePath=", "call `"$Vs`" >nul", "cd /d `"$Src\src`"", "call .\msvcbuild.bat")
    & cmd.exe /c $bat
    if ($LASTEXITCODE -ne 0) { throw 'msvcbuild failed' }
    New-Item -ItemType Directory -Force $Bin | Out-Null
    Copy-Item "$Src\src\luajit.exe", "$Src\src\lua51.dll" $Bin -Force
    Copy-Item "$Src\src\jit" (Join-Path $Bin 'jit') -Recurse -Force
} finally {
    & (Join-Path $PSScriptRoot 'HeavyLock.ps1') -Release -Owner luajit-build | Out-Null
}
Write-Output "luajit built: $Bin"
exit 0
