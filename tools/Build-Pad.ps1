# Build the DualSense / game-controller module: native\kh2pad -> gmcl_kh2pad_win64.dll (x64) + kh2pad_probe.exe.
#   Build-Pad.ps1 [-Config Release] [-Deploy <N>] [-Clean]
# Heavy job: takes tools\HeavyLock.ps1 (owner kh2pad-build). Build dir: build\kh2pad (gitignored).
# Third-party sources come from this worktree's native\third_party, else the main repo's (tools\Get-PadDeps.ps1).
# Uses VS 2022's own CMake with the "Visual Studio 17 2022" generator, x64 (finds MSVC itself, no dev shell needed).
# SDL2 is linked statically and the CRT is /MT: the DLL needs nothing but Windows system DLLs.
# -Deploy N copies the DLL into games\g<N>\garrysmod\lua\bin (a real folder in a copy; refuses a hardlinked target).
param([string]$Config = 'Release', [int]$Deploy = 0, [switch]$Clean)
. "$PSScriptRoot\Common.ps1"

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = $null
if (Test-Path $vswhere) { $vs = (& $vswhere -latest -version '[17.0,18.0)' -property installationPath | Select-Object -First 1) }
if (-not $vs) { $vs = "$env:ProgramFiles\Microsoft Visual Studio\2022\Community" }
$cmake = Join-Path $vs 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
if (-not (Test-Path $cmake)) { throw "VS 2022 CMake not found: $cmake" }

$src = Join-Path $Repo 'native\kh2pad'
$tp = Join-Path $Repo 'native\third_party'
if (-not (Test-Path (Join-Path $tp 'SDL2-2.32.10\CMakeLists.txt'))) { $tp = Join-Path $Root 'native\third_party' }
if (-not (Test-Path (Join-Path $tp 'SDL2-2.32.10\CMakeLists.txt'))) { throw "third-party sources missing: run tools\Get-PadDeps.ps1" }
$bld = Join-Path $Root 'build\kh2pad'
$out = Join-Path $bld "$Config"

& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Take -Owner kh2pad-build
if ($LASTEXITCODE -ne 0) { Write-Output 'heavy lock busy: not building'; exit 1 }
try {
    if ($Clean -and (Test-Path $bld)) { Remove-Item -Recurse -Force $bld }
    & $cmake -S $src -B $bld -G 'Visual Studio 17 2022' -A x64 "-DKH2PAD_THIRD_PARTY=$($tp.Replace('\','/'))"
    if ($LASTEXITCODE -ne 0) { throw 'cmake configure failed' }
    & $cmake --build $bld --config $Config --target kh2pad kh2pad_probe -- /m /nologo /v:minimal
    if ($LASTEXITCODE -ne 0) { throw 'cmake build failed' }
} finally {
    & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Release -Owner kh2pad-build | Out-Null
}
$dll = Join-Path $out 'gmcl_kh2pad_win64.dll'
if (-not (Test-Path $dll)) { throw "no DLL at $dll" }
Write-Output "built $dll ($((Get-Item $dll).Length) bytes)"
Write-Output "probe $(Join-Path $out 'kh2pad_probe.exe')"

if ($Deploy -gt 0) {
    $bin = Join-Path (Get-CopyDir $Deploy) 'garrysmod\lua\bin'
    Assert-NotRealUserPath $bin
    if (-not (Test-Path $bin)) { throw "$bin missing (GameCopy.ps1 -N $Deploy)" }
    if ((Get-Item $bin).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$bin is a link: refusing" }
    $dst = Join-Path $bin 'gmcl_kh2pad_win64.dll'
    if ((Test-Path $dst) -and (Get-LinkCount $dst) -ne 1) { throw "$dst is a hardlink: refusing to overwrite" }
    Copy-Item -Force $dll $dst
    Write-Output "deployed to $dst (links: $(Get-LinkCount $dst))"
}
exit 0
