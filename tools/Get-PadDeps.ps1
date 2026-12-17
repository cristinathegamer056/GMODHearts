# Fetch the pinned third-party sources for native\kh2pad into native\third_party (git-ignored).
# Versions, URLs and licenses: native\third_party\VERSIONS.md (keep both in sync).
#   Get-PadDeps.ps1 [-Dest <dir>]     exit 0 = present and verified
# Downloads only into this folder (approved by the user 2026-12-08). Nothing is installed system-wide.
param([string]$Dest = '')
. "$PSScriptRoot\Common.ps1"
if (-not $Dest) { $Dest = Join-Path $Repo 'native\third_party' }
$Dest = Get-FullPath $Dest
if (-not (Test-UnderPath $Dest $Root)) { throw "refusing: $Dest is outside $Root" }
New-Item -ItemType Directory -Force $Dest | Out-Null

$SdlVer  = '2.32.10'
$SdlUrl  = "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVer/SDL2-$SdlVer.tar.gz"
$SdlSha  = '5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165'
$GmbUrl  = 'https://github.com/Facepunch/gmod-module-base.git'
$GmbSha  = 'e0156e5f96cd0bad8eed738f0d20e2c9a14b2a0d'

$sdlDir = Join-Path $Dest "SDL2-$SdlVer"
if (-not (Test-Path (Join-Path $sdlDir 'CMakeLists.txt'))) {
    $tgz = Join-Path $Dest "SDL2-$SdlVer.tar.gz"
    if (-not (Test-Path $tgz)) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Output "download $SdlUrl"
        Invoke-WebRequest -UseBasicParsing -Uri $SdlUrl -OutFile $tgz
    }
    $h = (Get-FileHash -Algorithm SHA256 $tgz).Hash.ToLower()
    if ($h -ne $SdlSha) { Remove-Item $tgz -Force; throw "SDL2 archive hash mismatch: $h" }
    # Windows' own bsdtar: Git's GNU tar (often first on PATH) reads a drive letter as a remote host.
    # android-project-ant holds symlinks bsdtar cannot create on Windows; not needed here.
    & (Join-Path $env:SystemRoot 'System32\tar.exe') -xzf $tgz -C $Dest --exclude "SDL2-$SdlVer/android-project-ant"
    if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
}
Write-Output "SDL2 $SdlVer : $sdlDir"

$gmb = Join-Path $Dest 'gmod-module-base'
if (-not (Test-Path (Join-Path $gmb '.git'))) {
    & git clone -q $GmbUrl $gmb
    if ($LASTEXITCODE -ne 0) { throw 'git clone failed' }
}
& git -C $gmb -c advice.detachedHead=false checkout -q $GmbSha
if ($LASTEXITCODE -ne 0) { throw "gmod-module-base: checkout $GmbSha failed" }
$head = (& git -C $gmb rev-parse HEAD).Trim()
if ($head -ne $GmbSha) { throw "gmod-module-base at $head, want $GmbSha" }
Write-Output "gmod-module-base $GmbSha : $gmb"
exit 0
