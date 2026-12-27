# A made-up player's PC for the tests of Setup's window (SetupUi.Tests.ps1, SetupWindow.Tests.ps1); dot-sourced. Everything is under the temp folder: a GMODHearts folder
# with the real Setup.ps1, an empty kit, a Kingdom Hearts II and a Garry's Mod of empty files, and scripts that only pretend to build.
$ErrorActionPreference = 'Stop'
$fail = 0
$sinceStart = [Diagnostics.Stopwatch]::StartNew()
function Check($Name, $Ok, $More = '') { if ($Ok) { Write-Host "PASS: $Name  ($([int]$sinceStart.Elapsed.TotalSeconds) s)" } else { Write-Host "FAIL: $Name"; if ($More) { Write-Host "$More" }; $script:fail++ } }
function Put([string]$Path, [string]$Text = 'x') { [void][IO.Directory]::CreateDirectory((Split-Path $Path)); [IO.File]::WriteAllText($Path, $Text) }
function New-Gmod([string]$Dir) { Put "$Dir\garrysmod\gameinfo.txt"; Put "$Dir\bin\win64\studiomdl.exe"; Put "$Dir\bin\win64\vtex.exe"; Put "$Dir\gmod_win64.exe" }
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('setupw_' + [guid]::NewGuid().ToString('N'))
$testEnv = 'GMODSORA_GAME_FOLDERS', 'GMODSORA_EPIC_MANIFESTS', 'GMODSORA_STEAM_ROOT', 'GMODHEARTS_NOPAUSE', 'GMODSORA_FREE', 'OneDriveConsumer', 'GMODHEARTS_WINDOW_AT', 'UITEST_BUILD', 'UITEST_CONVERT', 'UITEST_FAIL', 'UITEST_MODELS'
$saved = @{}; foreach ($v in $testEnv) { $saved[$v] = [Environment]::GetEnvironmentVariable($v) }
$pl = Join-Path $root ('My Games ' + [char]0xE9 + ' & co\GMODHearts'); $setup = "$pl\tools\Setup.ps1"
$kh2 = "$root\Epic Games\KH ' " + [char]0xFC + '_1.5_2.5'; $gmod = "$root\Steam\steamapps\common\GarrysMod"; $iso = "$root\my disc\KH2FM.iso"; $dst = "$gmod\garrysmod\addons\kh2sora"
function New-Pc {
    [void][IO.Directory]::CreateDirectory("$pl\tools"); [void][IO.Directory]::CreateDirectory("$root\manifests"); [void][IO.Directory]::CreateDirectory("$root\Steam\steamapps")
    foreach ($f in 'Common.ps1', 'Setup.ps1', 'HeavyLock.ps1', 'setup-numbers.json', 'SetupWindow.ps1') { if (Test-Path "$repo\tools\$f") { Copy-Item "$repo\tools\$f" "$pl\tools" } }
    if (Test-Path "$repo\tools\window") { Copy-Item "$repo\tools\window" "$pl\tools" -Recurse }
    Copy-Item "$repo\Setup.cmd" $pl; [void][IO.Directory]::CreateDirectory("$pl\branding\png"); Copy-Item "$repo\branding\png\gmodhearts-logo-readme.png" "$pl\branding\png"
    Put "$pl\addon\kh2sora\addon.json" '{}'; Put "$pl\addon\kh2sora\lua\autorun\kh2sora_init.lua" 'new'; Put "$pl\builder\x.py" 'pass'
    foreach ($f in 'kit.json', 'python\python.exe', 'dotnet\dotnet.exe', 'vgmstream\vgmstream-cli.exe') { Put "$pl\kit\$f" '{}' }
    Put "$pl\tools\Build-KH2.ps1" @'
param($KH2,$PS2Iso,$Out,$Kit,$Work,$Music,$FacesFrom)
Write-Output "[progress] 1/4 a 3 s"; Write-Output "a line with $KH2"
Start-Sleep -Milliseconds (1000 * [double]"0$env:UITEST_BUILD")
if ($env:UITEST_FAIL -and (Test-Path $env:UITEST_FAIL)) { Write-Output "Build-KH2: FAILED: boom"; Write-Output "OSError: [Errno 28] no room"; exit 1 }
Write-Output "[progress] 4/4 b 3 s"; Write-Output "[progress] 1/1 form 3 s"
if (Test-Path "$PSScriptRoot\progress.txt") { Get-Content "$PSScriptRoot\progress.txt" }
[void][IO.Directory]::CreateDirectory($Out); [IO.File]::WriteAllText("$Out\skel.txt","s"); [IO.File]::WriteAllText("$Out\build-info.txt","source: PC x y"); [IO.File]::WriteAllText("$PSScriptRoot\args.txt","KH2=$KH2|ISO=$PS2Iso|music=$Music"); exit 0
$OptForms = @('wisdom')
$Bosses    = @('roxas', 'axel', 'sephiroth')
$Mobs      = @('shadow', 'dusk')
'@
    Put "$pl\tools\Convert-Sora.ps1" @'
param($GMod,$Bake,$Kit,$Work,$KH2,$Out)
# as the real one: Garry's Mod's model tool only writes into the game's own models folder, for a moment
$m = "$GMod\garrysmod\models\kh2sora"; [void][IO.Directory]::CreateDirectory("$m\kb"); [IO.File]::WriteAllText("$m\gmodhearts-build.txt", 'x'); [IO.File]::WriteAllText("$m\sora_body.mdl", 'half'); [IO.File]::WriteAllText("$m\kb\a.mdl", 'half')
if ($env:UITEST_MODELS) { Write-Output "convert: run `"C:\Games\GMODHearts\bin\win64\studiomdl.exe`" -nop4 1.qc"; Start-Sleep -Milliseconds (1000 * [double]$env:UITEST_MODELS) }
foreach ($f in 'sound\kh2sora\a.wav','models\kh2sora\sora_body.mdl','lua\kh2sora\gen\combat.lua','lua\kh2sora\gen\hud.lua') { [void][IO.Directory]::CreateDirectory((Split-Path "$Out\$f")); [IO.File]::WriteAllText("$Out\$f","made") }
Write-Output "recordall: 2 files (0 heavy, run alone), 1 at a time"; Write-Output "FILE obj/X.a.us   sora   ok (7 s)"
Write-Output "convert: root motion x"; Start-Sleep -Milliseconds (1000 * [double]"0$env:UITEST_CONVERT")
Write-Output "convert: fx: ok"; Write-Output "convert: run `"C:\Games\GMODHearts\bin\win64\studiomdl.exe`" -nop4 1.qc"; [IO.Directory]::Delete($m, $true); exit 0
'@
    New-Item -ItemType Directory -Force "$root\Epic Games" | Out-Null
    Put "$kh2\KINGDOM HEARTS II FINAL MIX.exe"; Put $iso; New-Gmod $gmod
    [IO.File]::WriteAllText("$root\Steam\steamapps\libraryfolders.vdf", "`"libraryfolders`"`n{`n`t`"0`"`n`t{`n`t`t`"path`"`t`t`"$("$root\Steam".Replace('\', '\\'))`"`n`t}`n}`n")
    $env:GMODSORA_EPIC_MANIFESTS = "$root\manifests"; $env:GMODSORA_STEAM_ROOT = "$root\Steam"; $env:GMODSORA_GAME_FOLDERS = "$root\Epic Games"; $env:GMODHEARTS_NOPAUSE = '1'
    foreach ($v in 'GMODSORA_FREE', 'UITEST_BUILD', 'UITEST_CONVERT', 'UITEST_FAIL', 'UITEST_MODELS') { [Environment]::SetEnvironmentVariable($v, $null) }
}
function Remove-Pc { foreach ($v in $testEnv) { [Environment]::SetEnvironmentVariable($v, $saved[$v]) }; Start-Sleep -Milliseconds 300; Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
function Get-Tree([string]$Dir) { return @(Get-ChildItem -LiteralPath $Dir -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName.Substring($Dir.Length)) $((Get-FileHash -LiteralPath $_.FullName).Hash)" } | Sort-Object) -join "`n" }
# every process that has this test's folder in its command line, besides the test itself. Count them as @(Get-Left).Count: a single one has no .Count in PowerShell 5.1
function Get-Left { return @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and "$($_.CommandLine)".Contains((Split-Path $root -Leaf)) }) }
function Wait-For([scriptblock]$What, [double]$Seconds = 20, [int]$Every = 100) { $end = [DateTime]::UtcNow.AddSeconds($Seconds); while ([DateTime]::UtcNow -lt $end) { $x = & $What; if ($x) { return $x }; Start-Sleep -Milliseconds $Every }; return $null }
