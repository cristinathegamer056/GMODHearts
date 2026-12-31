# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools\tests\Setup.Tests.ps1
# Player Setup (release plan Task 3). Fake Epic / Steam / Garry's Mod folders under the temp folder; every Setup run here is
# -WhatIf (prints the plan, writes nothing) except the two that use fake Build-KH2 / Convert-Sora scripts in a fake copy.
$ErrorActionPreference = 'Stop'
$fail = 0
function Check($name, $ok) { if ($ok) { Write-Host "PASS: $name" } else { Write-Host "FAIL: $name"; if ($script:r) { Write-Host $script:r.Out }; $script:fail++ } }
function Put([string]$Path, [string]$Text = 'x') {
    New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
    [IO.File]::WriteAllText($Path, $Text)
}
function Run-Ps([string]$File, [string[]]$A) {
    if (-not (Test-Path -LiteralPath $File)) { return @{ Code = 99; Out = "missing $File" } }
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $File @A 2>&1 | Out-String -Width 400
    return @{ Code = $LASTEXITCODE; Out = $out }
}
function New-Gmod([string]$Dir) {
    Put "$Dir\garrysmod\gameinfo.txt"; Put "$Dir\bin\win64\studiomdl.exe"; Put "$Dir\bin\win64\vtex.exe"
}
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$exe = 'KINGDOM HEARTS II FINAL MIX.exe'
$root = Join-Path ([IO.Path]::GetTempPath()) ('setupt_' + [guid]::NewGuid().ToString('N'))
$saved = @{}; foreach ($v in 'GMODSORA_GAME_FOLDERS', 'GMODSORA_EPIC_MANIFESTS', 'GMODSORA_STEAM_ROOT', 'GMODSORA_GAMES', 'GMODHEARTS_NOPAUSE', 'GMODHEARTS_BEAT', 'GMODSORA_FREE', 'OneDriveConsumer') { $saved[$v] = [Environment]::GetEnvironmentVariable($v) }
try {
    # a player's copy: no our notes, no tools\dev-paths.json; a folder name with spaces and a non-ASCII letter
    $pl = Join-Path $root ('My Games ' + [char]0xE9 + '\GMODHearts')
    New-Item -ItemType Directory -Force "$pl\tools" | Out-Null
    foreach ($f in 'Common.ps1', 'Setup.ps1', 'HeavyLock.ps1', 'Build-KH2.ps1', 'Convert-Sora.ps1', 'setup-numbers.json') { if (Test-Path "$repo\tools\$f") { Copy-Item "$repo\tools\$f" "$pl\tools" } }
    if (Test-Path "$repo\Setup.cmd") { Copy-Item "$repo\Setup.cmd" $pl }
    Put "$pl\addon\kh2sora\addon.json" '{}'
    Put "$pl\addon\kh2sora\lua\autorun\kh2sora_init.lua" 'new'
    Put "$pl\addon\kh2sora\maps\gm_test_town.bsp" 'map'
    Put "$pl\builder\x.py" 'pass'
    # the builder's list of bosses, with one more whose effects are not recorded yet (an empty keep)
    Put "$pl\builder\boss\pickboss.py" ([IO.File]::ReadAllText("$repo\builder\boss\pickboss.py")); Put "$pl\builder\hud\__init__.py" ''; Put "$pl\builder\hud\picklooks.py" '_run = None'   # (whose sound files; all it takes of picklooks)
    Put "$pl\builder\boss\scenes.py" 'ROWS, BANK = {}, 3315'   # (the arrival and farewell scenes: here nobody has one)
    Put "$pl\builder\boss\__init__.py" ''; Put "$pl\builder\boss\mobs.py" ([IO.File]::ReadAllText("$repo\builder\boss\mobs.py")); Put "$pl\builder\boss\roster.py" ([IO.File]::ReadAllText("$repo\builder\boss\roster.py").Replace("FILES = [`"ai.bdx`"", "MOBS, BOSSES = ('shadow', 'soldier', 'dusk'), {'roxas': BOSSES['roxas'], 'axel': BOSSES['roxas']._replace(fx='bmade', keep=[], hands={}, fx_hands={})}`nFILES = [`"ai.bdx`""))
    foreach ($f in 'kit.json', 'python\python.exe', 'dotnet\dotnet.exe', 'vgmstream\vgmstream-cli.exe') { Put "$pl\kit\$f" '{}' }
    $setup = "$pl\tools\Setup.ps1"

    $epic = Join-Path $root 'epic\Manifests'; $steam = Join-Path $root 'Steam'
    $lib2 = Join-Path $root 'other drive\SteamLibrary'
    New-Item -ItemType Directory -Force $epic, "$steam\steamapps" | Out-Null
    $env:GMODSORA_EPIC_MANIFESTS = $epic; $env:GMODSORA_STEAM_ROOT = $steam; $env:GMODHEARTS_NOPAUSE = '1'
    [IO.File]::WriteAllText("$steam\steamapps\libraryfolders.vdf", "`"libraryfolders`"`n{`n`t`"0`"`n`t{`n`t`t`"path`"`t`t`"$($steam.Replace('\','\\'))`"`n`t}`n`t`"1`"`n`t{`n`t`t`"path`"`t`t`"$($lib2.Replace('\','\\'))`"`n`t}`n}`n")

    $r = Run-Ps $setup @('-WhatIf')
    Check 'kh2_missing_exit2' ($r.Code -eq 2 -and $r.Out -match 'KH2 not found' -and $r.Out -match '-KH2' -and $r.Out -match '-PS2Iso')

    $kh2 = Join-Path $root 'Epic Games\KH_1.5_2.5'; Put "$kh2\$exe"
    Put "$epic\a.item" (@{ InstallLocation = "$root\gone" } | ConvertTo-Json)
    Put "$epic\broken.item" '{not json'
    Put "$epic\b.item" (@{ InstallLocation = $kh2 } | ConvertTo-Json)
    $r = Run-Ps $setup @('-WhatIf')
    Check 'gmod_missing_exit2' ($r.Code -eq 2 -and $r.Out -match "Garry's Mod not found" -and $r.Out -match '-GMod')

    $gmod = "$lib2\steamapps\common\GarrysMod"; New-Gmod $gmod
    $r = Run-Ps $setup @('-WhatIf')
    Check 'finds_epic' ($r.Code -eq 0 -and $r.Out.Contains($kh2) -and $r.Out -match 'Epic')
    Check 'gmod_other_drive' ($r.Out.Contains("$gmod\garrysmod\addons\kh2sora"))
    Check 'whatif_writes_nothing' (-not (Test-Path -LiteralPath "$pl\build") -and -not (Test-Path -LiteralPath "$gmod\garrysmod\addons") -and -not (Test-Path -LiteralPath "$pl\locks"))
    Check 'path_with_spaces' ($r.Code -eq 0 -and $r.Out.Contains("$pl\build\kh2"))

    Remove-Item "$epic\b.item"
    $kh2s = "$lib2\steamapps\common\KH 1.5+2.5 whatever"; Put "$kh2s\$exe"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'finds_steam_second_library' ($r.Code -eq 0 -and $r.Out.Contains($kh2s) -and $r.Out -match 'Steam')
    Remove-Item "$kh2s\$exe"; $env:GMODSORA_GAME_FOLDERS = "$root\nosuch;$root\Epic Games"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'finds_folder_without_launcher_record' ($r.Code -eq 0 -and $r.Out.Contains("$kh2 ("))
    $env:GMODSORA_GAME_FOLDERS = ''; Put "$kh2s\$exe"
    $r = Run-Ps $setup @('-WhatIf', '-KH2', "$kh2\")
    Check 'a given -KH2 wins' ($r.Code -eq 0 -and $r.Out.Contains($kh2) -and -not $r.Out.Contains($kh2s))
    $r = Run-Ps $setup @('-WhatIf', '-KH2', "$root\nosuch")
    Check 'a wrong -KH2 says so' ($r.Code -eq 2 -and $r.Out -match 'KH2 not found' -and $r.Out.Contains("$root\nosuch"))
    $iso = "$root\my disc\KH2FM.iso"; Put $iso
    $r = Run-Ps $setup @('-WhatIf', '-PS2Iso', $iso)
    # (the player's own PC copy, when there is one, gives the portraits in HD: user 2026-12-22)
    Check 'ps2iso_passes' ($r.Code -eq 0 -and $r.Out.Contains("II:  your PS2 disc image: $iso"))
    Check 'ps2iso: the portrait from the own PC copy' ($r.Out -match "Sora's portrait: +in HD, from your own Kingdom Hearts II on this PC" -and $r.Out.Contains($kh2s))
    Move-Item "$kh2s\$exe" "$kh2s\away.exe"
    $r = Run-Ps $setup @('-WhatIf', '-PS2Iso', $iso)
    Check 'ps2iso: no PC copy, the disc, and how to get HD' ($r.Code -eq 0 -and $r.Out -match "Sora's portrait: +from your disc" -and $r.Out -match 'takes it from there in HD')
    Move-Item "$kh2s\away.exe" "$kh2s\$exe"
    # Common.ps1 Get-Kh2Faces, in a window of its own (Common.ps1 has a $Repo and a $Root too)
    Put "$root\faces.ps1" '. "$($args[0])\tools\Common.ps1"; $d = $args[1]; $f = "$d\$Kh2Exe"
"A " + (Get-Kh2Faces $d).Why; "B " + (Get-Kh2Faces "").Why; "C [" + (Get-Kh2Faces "$d\nosuch").Image + "]"
$Kh2Accepted[(Get-FileHash -Algorithm SHA1 -LiteralPath $f).Hash] = "Epic"; "D " + (Get-Kh2Faces $d).Why
[void][IO.Directory]::CreateDirectory("$d\Image\en"); [IO.File]::WriteAllText("$d\Image\en\kh2_first.hed", "x"); $g = Get-Kh2Faces $d; "E " + ($g.Image -eq "$d\Image\en") + " [" + $g.Why + "]"'
    $r = Run-Ps "$root\faces.ps1" @($pl, $kh2s)
    Check 'faces: which PC copy can be used' ($r.Out -match '(?m)^A .*another version' -and $r.Out -match '(?m)^B no Kingdom Hearts II' -and $r.Out -match '(?m)^C \[\]' -and $r.Out -match '(?m)^D no kh2_first.hed' -and $r.Out -match '(?m)^E True \[\]')
    # Common.ps1 Invoke-Patient: a file that a virus scanner holds for a moment
    Put "$root\patient.ps1" '. "$($args[0])\tools\Common.ps1"; $PatientWaits = 0, 0, 0; $n = 0; $f = "$($args[1])\held.txt"; [IO.File]::WriteAllText($f, "x")
$hold = [IO.File]::Open($f, "Open", "Read", "None"); Invoke-Patient { $script:n++; if ($n -eq 3) { $hold.Close() }; [IO.File]::Delete($f) }; "A $n $([IO.File]::Exists($f))"
$n = 0; try { Invoke-Patient { $script:n++; throw (New-Object UnauthorizedAccessException "no") } } catch { "B $n " + $_.Exception.GetBaseException().Message }
$n = 0; try { Invoke-Patient { $script:n++; throw "mine" } } catch { "C $n $_" }
$n = 0; try { Invoke-Patient { $script:n++; [IO.File]::ReadAllText("$f\gone") } } catch { "D $n" }'
    $r = Run-Ps "$root\patient.ps1" @($pl, $root)
    Check 'patient: a held file is tried again, up to the end; another mistake is not' ($r.Out -match '(?m)^A 3 False' -and $r.Out -match '(?m)^B 4 no' -and $r.Out -match '(?m)^C 1 mine' -and $r.Out -match '(?m)^D 1')
    # Build-KH2.ps1's own lines for Twilight Town, with a made-up bake and a file of it that stays held: the build must still get to its place
    $part = [regex]::Match([IO.File]::ReadAllText("$repo\tools\Build-KH2.ps1"), '(?s)    # Twilight Town \(builder\\town\).*?(?=\r?\n    # onto the tram of Tram Common)').Value
    Put "$root\townpart.ps1" (@'
. "$($args[0])\tools\Common.ps1"; $ErrorActionPreference = 'Stop'; $PatientWaits = 0, 0
$d = "$($args[1])\townpart"; $Work = "$d\kh2.work"; $Tmp = "$d\kh2.tmp"; $Out = "$d\kh2"; $log = "$d\x.log"; $Kit = $img = $PS2Iso = 'x'; $IsPs2 = $false
function Invoke-Logged($l, $a) {
    if ("$a" -notmatch 'bake\.py') { return 0 }
    $o = $a[[array]::IndexOf($a, '--out') + 1]; [void][IO.Directory]::CreateDirectory("$o\tt04"); [IO.File]::WriteAllText("$o\made.json", 'm')
    if (-not $script:hold) { [IO.File]::WriteAllText("$o\tt04\ground.json", 'g'); if ($script:held) { $script:hold = [IO.File]::Open("$o\tt04\ground.json", 'Open', 'Read', 'Read') } }
    return $script:code
}
foreach ($case in @(@('crash', 3, $true), @('held', 0, $true), @('fine', 0, $false))) {
    $name, $code, $held = $case; $hold = $null; [void][IO.Directory]::CreateDirectory($Work); [void][IO.Directory]::CreateDirectory($Tmp); [IO.File]::WriteAllText("$Tmp\sora", 's')
    try {
        #PART#
        Invoke-Patient { [IO.Directory]::Move($Tmp, $Out) }
        "$name placed $([IO.File]::Exists("$Out\sora")) town $([IO.File]::Exists("$Out\town\tt04\ground.json"))"
    } catch { "$name FAILED $($_.Exception.GetBaseException().Message)" }
    if ($hold) { $hold.Close() }
    foreach ($x in $Tmp, $Out) { Remove-Tree $x }
}
'@).Replace('#PART#', $part)
    $r = Run-Ps "$root\townpart.ps1" @($pl, $root)
    Check 'town: its bake crashed and a file stays held: only the town is lost' ($part -and $r.Out -match '(?m)^Twilight Town: .*exit 3\)' -and $r.Out -match '(?m)^crash placed True town False')
    Check 'town: baked, but a file stays held: only the town is lost, one line' ($r.Out -match '(?m)^Twilight Town: not in this build: another program holds' -and $r.Out -match '(?m)^held placed True town False')
    Check 'town: the next run takes it, whatever the last one left' ($r.Out -match '(?m)^fine placed True town True')
    $r = Run-Ps $setup @('-WhatIf', '-PS2Iso', $iso, '-KH2', $kh2)
    Check 'ps2iso and KH2 together -> exit 2' ($r.Code -eq 2)
    $r = Run-Ps $setup @('-WhatIf', '-Kit', "$root\nokit")
    Check 'kit_missing_exit2' ($r.Code -eq 2 -and $r.Out -match 'kit')
    # the kit zip unpacked one folder too deep, or beside our folder ("Extract All"); the copy has a small kit folder of its own
    $kit0 = "$root\kit away"; Move-Item -LiteralPath "$pl\kit" $kit0; Put "$pl\kit\LICENSES.md"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'kit_stub alone is no kit' ($r.Code -eq 2 -and $r.Out -match 'missing or not complete')
    foreach ($deep in 'kit\kit', 'kit\GMODHearts-kit', 'GMODHearts-kit\kit', 'GMODHearts-kit') {
        New-Item -ItemType Directory -Force (Split-Path "$pl\$deep") | Out-Null; Move-Item -LiteralPath $kit0 "$pl\$deep"
        $r = Run-Ps $setup @('-WhatIf')
        Check "kit_deep: found in $deep" ($r.Code -eq 0 -and $r.Out.Contains("$pl\$deep (one folder deeper"))
        Move-Item -LiteralPath "$pl\$deep" $kit0
        if ($deep -like 'GMODHearts-kit\*') { Remove-Item -LiteralPath "$pl\GMODHearts-kit" }
    }
    $near = "$(Split-Path $pl)\GMODHearts-kit"; New-Item -ItemType Directory -Force $near | Out-Null; Move-Item -LiteralPath $kit0 "$near\kit"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'kit_near: beside our folder: says where it is and where to move it' ($r.Code -eq 2 -and $r.Out.Contains("$near\kit") -and $r.Out.Contains("  $pl\kit") -and $r.Out -match 'move')
    Remove-Item -LiteralPath "$pl\kit" -Recurse; Move-Item -LiteralPath "$near\kit" "$pl\kit"; Remove-Item -LiteralPath $near -Recurse
    $r = Run-Ps $setup @('-WhatIf', '-GMod', $root)
    Check 'a -GMod without Garry''s Mod -> exit 2' ($r.Code -eq 2 -and $r.Out -match "Garry's Mod not found")

    # the addon folder is a link to somewhere else: never written through
    New-Item -ItemType Directory -Force "$root\elsewhere", "$gmod\garrysmod\addons" | Out-Null
    & cmd /c mklink /J "$gmod\garrysmod\addons\kh2sora" "$root\elsewhere" | Out-Null
    $r = Run-Ps $setup @('-WhatIf')
    Check 'addon_link_refused' ($r.Code -eq 2 -and $r.Out -match 'link')
    & cmd /c rmdir "$gmod\garrysmod\addons\kh2sora"

    # Setup.cmd
    $r = @{}; $ErrorActionPreference = 'Continue'
    $r.Out = & cmd /c "`"$pl\Setup.cmd`" -WhatIf" 2>&1 | Out-String -Width 400; $r.Code = $LASTEXITCODE
    Check 'setup_cmd passes its options and the exit code' ($r.Code -eq 0 -and $r.Out.Contains($kh2s))
    $r.Out = & cmd /c "`"$pl\Setup.cmd`" -Console < nul" 2>&1 | Out-String -Width 400; $r.Code = $LASTEXITCODE
    Check 'setup_cmd -Console: as text, without lines for a window' ($r.Out -match 'Step 1 of 3' -and $r.Out -notmatch '@@')
    $r.Out = & cmd /c "`"$pl\Setup.cmd`" -Console -KH2 `"$root\no such\`" -WhatIf < nul" 2>&1 | Out-String -Width 400
    Check 'setup_cmd -Console: the options after it count' ($r.Out.Contains("$root\no such") -and $r.Out -match 'KH2 not found')
    if (Test-Path -LiteralPath "$pl\build") { Remove-Item -LiteralPath "$pl\build" -Recurse }
    New-Item -ItemType Directory -Force "$root\zip" | Out-Null
    if (Test-Path "$pl\Setup.cmd") { Copy-Item "$pl\Setup.cmd" "$root\zip" }
    $r.Out = & cmd /c "`"$root\zip\Setup.cmd`" -WhatIf" 2>&1 | Out-String -Width 400; $r.Code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Check 'setup_cmd run from inside the zip says unzip first' ($r.Code -eq 2 -and $r.Out -match 'unzip|extract')

    # fake build scripts: the order of the steps, what is copied, what a second run does
    Put "$pl\tools\Build-KH2.ps1" 'param($KH2,$PS2Iso,$Out,$Kit,$Work,$Music,$FacesFrom); [IO.File]::WriteAllText("$PSScriptRoot\music.txt","music=$Music"); [IO.File]::WriteAllText("$PSScriptRoot\faces.txt","faces=$FacesFrom"); [IO.Directory]::CreateDirectory($Out) | Out-Null; [IO.File]::WriteAllText("$Out\skel.txt","s"); [IO.File]::WriteAllText("$Out\build-info.txt","source: PC x y"); Write-Output "[progress] 1/2 sora_model 3 s"; Write-Output "glass platform: another copy, used"; Write-Output "wall of fire: small pictures, used"; if (Test-Path "$PSScriptRoot\own.txt") { Write-Output (Get-Content "$PSScriptRoot\own.txt") }; Write-Output "Twilight Town: the Test Square cannot be made"; if ($PS2Iso) { Write-Output "Build-KH2: making the music from the disc" }; Add-Content "$PSScriptRoot\calls.txt" "build"; if (Test-Path "$PSScriptRoot\fail.txt") { Write-Output "Build-KH2: FAILED: boom"; exit 1 }; exit 0'
    Add-Content "$pl\tools\Build-KH2.ps1" "`n`$OptForms = @('wisdom', 'final')"
    Put "$pl\tools\Convert-Sora.ps1" 'param($GMod,$Bake,$Kit,$Work,$KH2,$Out); $o=$(if ($Out) { $Out } else { "$GMod\garrysmod\addons\kh2sora" }); if (Test-Path -LiteralPath "$o\sound\kh2sora") { Remove-Item -LiteralPath "$o\sound\kh2sora" -Recurse }; New-Item -ItemType Directory -Force "$o\sound\kh2sora" | Out-Null; [IO.File]::WriteAllText("$o\sound\kh2sora\a.wav","a"); New-Item -ItemType Directory -Force "$o\models\kh2sora","$o\lua\kh2sora\gen" | Out-Null; [IO.File]::WriteAllText("$o\models\kh2sora\sora_body.mdl","m"); [IO.File]::WriteAllText("$o\lua\kh2sora\gen\combat.lua","c"); [IO.File]::WriteAllText("$o\lua\kh2sora\gen\final_combat.lua","c"); if (Test-Path "$PSScriptRoot\glass.txt") { [IO.File]::Copy("$PSScriptRoot\glass.txt","$o\lua\kh2sora\gen\arena.lua",$true) }; if (-not (Test-Path "$PSScriptRoot\nohud.txt")) { [IO.File]::WriteAllText("$o\lua\kh2sora\gen\hud.lua","h") }; Write-Output "recordall: 3 files (0 heavy, run alone), 1 at a time"; Write-Output "FILE obj/X.a.us   sora   ok (7 s)"; $beat = [bool]$env:GMODHEARTS_BEAT; Write-Output "convert: root motion x"; if ($beat) { Start-Sleep 3 }; Write-Output "convert: fx: x draws nothing"; Write-Output "convert: fx: ok"; Write-Output "convert: glass platform: packing"; if ($beat) { Start-Sleep 3 }; 1, 2 | ForEach-Object { Write-Output "convert: run `"C:\Games\GMODHearts\bin\win64\studiomdl.exe`" -nop4 $_.qc" }; if ($beat) { Start-Sleep 2 }; Add-Content "$PSScriptRoot\calls.txt" "convert code=$(Test-Path -LiteralPath "$GMod\garrysmod\addons\kh2sora\lua\autorun\kh2sora_init.lua")"; exit 0'
    # what the converter makes of the bosses: tools\gen\*. Setup asks the kit's python who there is: the core of the real kit's one (no kit on this PC = left out)
    Put "$pl\tools\Convert-Sora.ps1" ([IO.File]::ReadAllText("$pl\tools\Convert-Sora.ps1").Replace('Write-Output "recordall:', 'if (Test-Path "$PSScriptRoot\gen") { Copy-Item "$PSScriptRoot\gen\*" "$o\lua\kh2sora\gen" }; if (Test-Path "$PSScriptRoot\townpack") { [void](New-Item -ItemType Directory -Force "$o\data_static\kh2sora\town"); Copy-Item "$PSScriptRoot\townpack\*" "$o\data_static\kh2sora\town" }; if (Test-Path "$PSScriptRoot\wivoice") { [void](New-Item -ItemType Directory -Force "$o\sound\kh2sora\wi"); [IO.File]::WriteAllText("$o\sound\kh2sora\wi\001.wav", "a") }; if (Test-Path "$PSScriptRoot\bossmdl") { [void](New-Item -ItemType Directory -Force "$o\models\kh2sora\boss"); Copy-Item "$PSScriptRoot\bossmdl\*" "$o\models\kh2sora\boss" }; if (Test-Path "$PSScriptRoot\full.txt") { Write-Output "convert: Twilight Town: the Sandlot is not in this build: the drive is full" }; Write-Output "recordall:'))
    $realKit = & { . "$repo\tools\Common.ps1"; if ($env:GMODSORA_KIT) { $env:GMODSORA_KIT } else { $DefaultKit } }
    $pyCore = @(Get-ChildItem -LiteralPath "$realKit\python" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(python\.exe|python3\d*\.(dll|zip|_pth)|vcruntime140(_1)?\.dll)$' })
    foreach ($f in $pyCore) { [IO.File]::Copy($f.FullName, "$pl\kit\python\$($f.Name)", $true) }
    function Check-Bosses($name, $ok) { if ($pyCore) { Check $name $ok } else { Write-Host "SKIP: $name (no builder kit on this PC)" } }
    $dst = "$gmod\garrysmod\addons\kh2sora"
    $oldSrc = "$pl\addon\kh2sora\lua\kh2sora\old_file.lua"; Put $oldSrc 'old'   # a code file the next version no longer has
    Put "$dst\lua\autorun\my_own_binds.lua" 'mine'
    Put "$dst\lua\kh2sora\mine_too.lua" 'mine'
    Put "$pl\tools\fail.txt"
    $r = Run-Ps $setup @()
    Check 'a failed build leaves the addon as it was' ($r.Code -eq 1 -and $r.Out -match 'boom' -and $r.Out -match 'setup\.log' -and (Test-Path "$dst\lua\kh2sora\mine_too.lua") -and -not (Test-Path "$dst\addon.json"))
    Remove-Item "$pl\tools\fail.txt", "$pl\tools\calls.txt"
    Put "$pl\locks\heavy.lock" 'kh2-build from a closed window'
    # C1: links inside the addon folder are never followed (a folder of the player's behind a junction)
    $env:GMODHEARTS_BEAT = '1'
    Put "$pl\addon\kh2sora\lua\autorun\kh2sora_init.lua" "new`nCreateConVar(`"kh2sora_feature_hud`", `"0`", 1)`nCreateConVar(`"kh2sora_feature_drive`", `"1`", 1)"
    Put "$root\outside\precious.lua" 'mine'; & cmd /c mklink /J "$dst\lua\dev" "$root\outside" | Out-Null
    $r = Run-Ps $setup @()
    $calls = (Get-Content "$pl\tools\calls.txt") -join ','
    Check 'setup builds, copies the code, converts' ($r.Code -eq 0 -and $calls -eq 'build,convert code=False' -and $r.Out.Contains("Setup done: GMODHearts built into $dst"))
    Check 'progress lines' ($r.Out -match 'part 1 of 2 done' -and $r.Out -match 'effects: 1 of 3 ready')
    Check 'a form that could not be built is named, a built one is not' ($r.Out.Contains('(Wisdom Form could not be made') -and $r.Out -notmatch 'Final Form')
    Check-Bosses 'end: bosses that could not be built are named' ($r.Out -match '(?m)^\(The boss fight against Roxas, Axel could not be made\. The game''s files may be changed or incomplete, .*To try again' -and $r.Out -notmatch 'Light effects of')
    Check 'end: several parts missing: no line says that everything else works' ($r.Out -match '(?m)^\(Wisdom Form could not be made\. To try again' -and $r.Out -match 'takes place on the normal map\. Another' -and $r.Out -notmatch 'everything else')
    Check 'what the build says about the glass platform is shown as it is' ($r.Out -match '(?m)^\s+glass platform: another copy, used')
    Check 'what the build says about Axel''s wall of fire is shown as it is' ($r.Out -match '(?m)^\s+wall of fire: small pictures, used')
    Check 'what the build says about Twilight Town is shown as it is' ($r.Out -match '(?m)^\s+Twilight Town: the Test Square cannot be made')
    Check 'end: a build without the glass platform says so plainly' ($r.Out -match 'KH2''s glass platform .*could not be made.*normal map' -and $r.Out.Contains("To try again, delete the folder $pl\build and start Setup again. Details:"))
    Check 'the long part of the glass platform is announced' ($r.Out -match '(?m)^\s+glass platform: packing')
    $min = ([IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json).minutes
    Check 'still_working: repeated, and it says what is being made' ([regex]::Matches($r.Out, "still working: the light effects \($($min.lights) minutes\)").Count -ge 2 -and $r.Out -match 'still working: faces, motions and sounds' -and $r.Out -match 'still working: the models')
    Check 'each part is announced once, in order' ($r.Out -match '(?s)now the light effects.*now the faces, motions and sounds.*glass platform: packing.*now the models' -and [regex]::Matches($r.Out, 'now the models').Count -eq 1 -and [regex]::Matches($r.Out, 'now the faces').Count -eq 1)
    Check 'end: how to switch on what is off, only that' ($r.Out -match 'kh2sora_feature_hud 1 ' -and $r.Out -notmatch 'kh2sora_feature_drive')
    Check 'end: the build folder may be deleted, and what that costs' ($r.Out.Contains("You may delete the folder $pl\build (") -and $r.Out -match 'takes longer')
    $env:GMODHEARTS_BEAT = ''
    Put "$pl\tools\gen\fx.lua"; Put "$pl\tools\gen\board.lua"; Put "$pl\tools\bossmdl\roxas.mdl"; Put "$pl\tools\bossmdl\axel.mdl"; Put "$pl\tools\bossmdl\roxas_light.mdl"; Put "$pl\tools\bossmdl\roxas_dark.mdl"
    foreach ($f in 'tt04', 'tt04_pic', 'tt04_pic_1', 'tt05', 'tt05_pic', 'tt05_pic_1') { Put "$pl\tools\gen\town_$f.lua" }   # Twilight Town, whole
    # (these tests work with the Sandlot's two days, whichever areas are open)
    function Put-Areas { [IO.File]::WriteAllText("$pl\builder\town\areas.py", [IO.File]::ReadAllText("$repo\builder\town\areas.py") + "`nAREAS = {k: ALL[k] for k in ('tt04', 'tt05')}`n") }
    Put "$pl\builder\town\__init__.py" ''; Put-Areas
    Put "$pl\tools\gen\boss_roxas.lua"; Put "$pl\tools\gen\boss_axel.lua"; Put "$pl\tools\gen\fxdrive.lua" 'return {el={[1]="bex390.1",[3]="rxkbl.3"}}'
    Put "$pl\tools\nohud.txt"; Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830},roxas={r=1250}}'; $r0 = $r; $r = Run-Ps $setup @()
    Check 'end: no word about the glass platform when it is there' ($r.Code -eq 0 -and $r.Out -notmatch 'could not be made.*normal map')
    Check-Bosses 'end: a boss without all of his effects is named, one whose effects are not recorded yet is not' ($r.Out -match '(?m)^\(Light effects of the boss Roxas are missing; the fight works without them\. To try again, start Setup again\.' -and $r.Out -notmatch 'everything else' -and $r.Out.Contains("delete the folder $pl\build first") -and $r.Out -notmatch 'Axel|boss fight against|look of')
    Remove-Item "$pl\tools\bossmdl\axel.mdl", "$pl\tools\bossmdl\roxas_dark.mdl"
    Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830,back={1,2,3}}}'; $r1 = $r; $r = Run-Ps $setup @()
    Check 'end: only one of the arenas there: the other one is named' ($r.Out -match "glass platform for the fight against Roxas could not be made" -and $r.Out -notmatch 'fight against Axel could not be made')
    Check-Bosses 'end: a boss whose model could not be made is named, one with a model is not' ($r.Out -match '(?m)^\(The look of the boss Axel could not be made: in that fight you see a stand-in figure\.' -and $r.Out.Contains("delete the folder $pl\build and start Setup again. Details:"))
    Check-Bosses 'end: a boss''s own weapon without a model is named, one with a model is not' ($r.Out -match "(?m)^\(The look of the boss's own weapons roxas_dark could not be made: when they fight for you, you do not see them\. To try again, delete the folder" -and $r.Out -notmatch 'roxas_light|everything else')
    # Sephiroth's room has a file of its own, gen\arena_sephiroth.lua: missed only in a build that has him
    Check 'end: a build without Sephiroth: no word about his room' ($r.Out -notmatch 'Sephiroth')
    Put "$pl\tools\gen\boss_sephiroth.lua"; Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830},roxas={r=1250}}'; $r = Run-Ps $setup @()
    Check 'end: Sephiroth without his room: named, the others not' ($r.Out -match "KH2's room for the fight against Sephiroth could not be made; that fight takes place on the normal map" -and $r.Out -notmatch 'fight against (Axel|Roxas) could not')
    Put "$pl\tools\gen\arena_sephiroth.lua" 'return {v=1,sephiroth={r=1522}}'; $r = Run-Ps $setup @()
    Check 'end: Sephiroth with his room: no word' ($r.Out -notmatch 'fight against \w+ could not')
    # .. and each of the four's: only the one that is missing
    foreach ($n in 'saix', 'xaldin', 'xigbar', 'larxene') { Put "$pl\tools\gen\boss_$n.lua"; if ($n -ne 'xigbar') { Put "$pl\tools\gen\arena_$n.lua" "return {v=1,$n={r=900}}" } }
    $r = Run-Ps $setup @()
    Check 'end: one of the four without his room: he is named, the others not' ($r.Out -match "KH2's room for the fight against Xigbar could not be made; that fight takes place on the normal map" -and [regex]::Matches($r.Out, 'for the fight against \w+ could not').Count -eq 1)
    Put "$pl\tools\gen\arena_xigbar.lua" 'return {v=1,xigbar={r=1788}}'; foreach ($n in 'saix', 'xaldin', 'larxene') { Remove-Item "$pl\tools\gen\arena_$n.lua"; Remove-Item "$dst\lua\kh2sora\gen\arena_$n.lua" -ErrorAction SilentlyContinue }
    $r = Run-Ps $setup @()
    Check 'end: .. and the other three the same' ((@([regex]::Matches($r.Out, "KH2's room for the fight against (\w+) could not be made") | ForEach-Object { $_.Groups[1].Value }) -join ' ') -eq 'Saix Xaldin Larxene')
    foreach ($n in 'sephiroth', 'saix', 'xaldin', 'xigbar', 'larxene') { Remove-Item "$pl\tools\gen\boss_$n.lua", "$pl\tools\gen\arena_$n.lua", "$dst\lua\kh2sora\gen\boss_$n.lua", "$dst\lua\kh2sora\gen\arena_$n.lua" -ErrorAction SilentlyContinue }
    Put "$pl\tools\bossmdl\axel.mdl"; Put "$pl\tools\bossmdl\roxas_dark.mdl"; Remove-Item "$pl\tools\gen\fx.lua"
    Put "$pl\tools\glass.txt" 'return {v=1,roxas={r=1250}}'; $r = Run-Ps $setup @()
    Check-Bosses 'end: without any light effects Setup does not say that everything else works' ($r.Out -notmatch 'everything else' -and $r.Out -match 'The Keyblade light effects could not be made' -and $r.Out -match '(?m)^\(Light effects of the boss Roxas are missing; the fight works without them\. To try again' -and $r.Out -notmatch 'look of')
    Check 'end: and the other way round' ($r.Out -match "room for the fight against Axel could not be made; that fight takes place on the normal map" -and $r.Out -notmatch 'glass platform for the fight'); $r = $r1
    Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830},roxas={r=1250}}'; Put "$pl\tools\gen\fx.lua"; Put "$pl\tools\gen\fxdrive.lua" 'return {el={[1]="bex390.1",[3]="rxkbl.3",[4]="rxkbd.3"}}'
    Check 'end: no word about the HUD when the build has none (PS2 disc)' ($r.Code -eq 0 -and $r.Out -notmatch 'kh2sora_feature_hud')
    Remove-Item "$pl\tools\nohud.txt"; Put "$pl\addon\kh2sora\lua\kh2sora\core\hostset.lua"; $r = Run-Ps $setup @()
    Check 'end: with switches on the settings page Setup names the page' ($r.Code -eq 0 -and $r.Out.Contains('Utilities > GMODHearts > Open GMODHearts settings > "Features on / off"') -and $r.Out -notmatch 'kh2sora_feature_')
    Check-Bosses 'end: no word about the bosses when they are whole' ($r.Code -eq 0 -and $r.Out -notmatch 'Light effects of|boss fight against|look of the boss')
    Check-Bosses 'end: no word about the skateboard when it is there' ($r.Out -notmatch 'skateboard')
    # a Heartless or Nobody that could not be made (a KH2 mod in its files) and what the build says of it
    $rosterM = "$pl\builder\boss\roster.py"; $keepM = [IO.File]::ReadAllText($rosterM); [IO.File]::WriteAllText($rosterM, "$keepM`nBOSSES.update(shadow=BOSSES['roxas'], soldier=BOSSES['roxas'])`n")
    Put "$pl\tools\gen\boss_shadow.lua"; Put "$pl\tools\own.txt" 'bosses and enemies: the files of Soldier are not all there'; $r1 = $r; $r = Run-Ps $setup @()
    Check-Bosses 'end: an enemy that could not be made is named, one that is there is not, and no boss' ($r.Code -eq 0 -and $r.Out -match '(?m)^\(Of the Heartless and Nobodies, Soldier could not be made\. The game''s files may be changed or incomplete, for example by a mod: .*To try again, start Setup again\.' -and $r.Out -notmatch 'boss fight against|everything else')
    Check-Bosses 'what the build says about the files of bosses and enemies is shown as it is' ($r.Out -match '(?m)^\s+bosses and enemies: the files of Soldier are not all there')
    [IO.File]::WriteAllText($rosterM, $keepM); Remove-Item "$pl\tools\gen\boss_shadow.lua", "$pl\tools\own.txt"; Remove-Item "$dst\lua\kh2sora\gen\boss_shadow.lua" -ErrorAction SilentlyContinue; $r = $r1
    Check-Bosses 'end: one part alone missing: everything else works' ($r.Out -match '(?m)^\(Wisdom Form could not be made; everything else works\. To try again')
    Put "$pl\tools\gen\wisdom_combat.lua"; Remove-Item "$pl\tools\gen\board.lua"; $r = Run-Ps $setup @()
    Check-Bosses 'end: a skateboard that could not be made is named' ($r.Code -eq 0 -and $r.Out -match '(?m)^\(KH2''s skateboard could not be made; everything else works\. The game''s files may be changed or incomplete, .*To try again, delete the folder')
    Put "$pl\tools\gen\board.lua"; Put "$pl\tools\gen\fxdrive.lua" 'return {el={[1]="bex390.1",[3]="rxkbl.3"}}'; $r = Run-Ps $setup @()
    # world costumes: Setup reads their names from Build-KH2.ps1 and looks for each one's models
    Add-Content "$pl\tools\Build-KH2.ps1" "`n`$CostumeName = @{ 'nm' = 'Halloween Town'; 'wi' = 'Timeless River' }"
    Put "$pl\tools\gen\fxdrive.lua" 'return {el={[1]="bex390.1",[3]="rxkbl.3",[4]="rxkbd.3"}}'; Put "$dst\models\kh2sora\costume\nm\sora_body.mdl"; $r1 = $r; $r = Run-Ps $setup @()
    Check-Bosses 'end: a costume that could not be made is named, one that is there is not' ($r.Code -eq 0 -and $r.Out -match '(?m)^\(The costume of Timeless River could not be made; everything else works\. Who wears it is drawn as normal Sora\. The game''s files may be changed or incomplete, for example by a mod: then let your launcher verify or repair the game first\. To try again, delete the folder' -and $r.Out -notmatch 'Halloween')
    # their Keyblades' colours and Timeless River's voice: only for a costume that is there
    Add-Content "$pl\tools\Build-KH2.ps1" "`n`$CostumeKbName = @{ 'nm' = 'the Keyblades of Halloween Town and Christmas Town'; 'wi' = 'the Keyblades of Timeless River' }`n`$CostumeVoice = @('wi')"
    Put "$dst\models\kh2sora\costume\wi\sora_body.mdl"; Put "$dst\materials\models\kh2sora\kbw_nm_00_t0.vmt"; $r = Run-Ps $setup @()
    Check 'end: missing Keyblade colours and a missing voice are named' ($r.Out -match '(?m)^\(No own colours for the Keyblades of Timeless River: they keep their normal ones\. The game''s files may be changed' -and $r.Out -match '(?m)^\(No own voice for the costume of Timeless River: Sora speaks as always\. The game''s files may be changed' -and $r.Out -notmatch 'Halloween|costume of Timeless River could')
    Put "$dst\materials\models\kh2sora\kbw_wi_00_t0.vmt"; Put "$pl\tools\wivoice"; $r = Run-Ps $setup @()
    Check 'end: no word about them when they are there' ($r.Code -eq 0 -and $r.Out -notmatch 'No own')
    Remove-Item "$dst\materials\models\kh2sora\kbw_*.vmt"; Remove-Item "$pl\tools\wivoice"; Remove-Item "$dst\materials" -Recurse
    Remove-Item "$dst\models\kh2sora\costume" -Recurse; $r = Run-Ps $setup @()
    Check 'end: two of them missing' ($r.Out -match '(?m)^\(The costumes of Halloween Town, Timeless River could not be made\. Who wears them is drawn as normal Sora\.'); $r = $r1
    Check-Bosses 'end: only light effects missing: the fight and everything else work' ($r.Out -match '(?m)^\(Light effects of the boss Roxas are missing; the fight and everything else work\. To try again' -and $r.Out -notmatch 'could not be made')
    # Twilight Town (one plain line for whatever of it is missing; a map that is new to this Garry's Mod is named)
    Put "$pl\tools\gen\fxdrive.lua" 'return {el={[1]="bex390.1",[3]="rxkbl.3",[4]="rxkbd.3"}}'
    # (the costumes are whole here: "everything else works" is said of the town alone)
    foreach ($k in 'nm', 'wi') { Put "$dst\models\kh2sora\costume\$k\sora_body.mdl"; Put "$dst\materials\models\kh2sora\kbw_${k}_00_t0.vmt" }; Put "$pl\tools\wivoice"
    function Get-TownLines { return , @($r.Out -split "`r?`n" | Where-Object { $_ -match '^\S.*Twilight Town' }) }
    function Run-Wide { $ErrorActionPreference = 'Continue'; $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup 2>&1 | Out-String -Width 4000; return @{ Code = $LASTEXITCODE; Out = $o } }   # (a long line stays one)
    Check 'town: whole, and no map in this version: no word' (-not (Get-TownLines).Count -and $r0.Out -notmatch '(?m)^New')
    $twMap = "$pl\addon\kh2sora\maps\gm_twilight_town.bsp"; $twInit = "$pl\addon\kh2sora\lua\autorun\kh2sora_init.lua"; $keepInit = [IO.File]::ReadAllText($twInit)
    Put $twMap 'map'; [IO.File]::AppendAllText($twInit, "`nCreateConVar(`"kh2sora_feature_town`", `"1`", 1)"); $r = Run-Wide
    Check 'town: an update names the new map, once' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -eq 'New: Twilight Town. Kingdom Hearts II''s town is now a map of its own: start a game on gm_twilight_town.' -and (Test-Path "$dst\maps\gm_twilight_town.bsp"))
    $r = Run-Wide
    Check 'town: known the next time' ($r.Code -eq 0 -and -not (Get-TownLines).Count)
    Remove-Item "$dst\lua\kh2sora\gen\town_*.lua"; [IO.File]::WriteAllText($twInit, "$keepInit`nCreateConVar(`"kh2sora_feature_town`", `"0`", 1)"); $r = Run-Wide
    Check 'town: an update that broke off half way: still new; switched off: where the switch is' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^New: Twilight Town\. .* It is still switched off: .* > "Features on / off" > "Twilight Town map"\.$')
    [IO.File]::WriteAllText($twInit, $keepInit)
    # the builder's list of areas is damaged or gone: python's words on stderr must not end Setup before its closing lines
    Put "$pl\builder\town\areas.py" 'def ('; $r = Run-Wide
    Check-Bosses 'town: a damaged list of areas: Setup still ends as it should, the log says why' ($r.Code -eq 0 -and $r.Out -match "(?m)^Now start Garry's Mod" -and $r.Out -match '(?m)^You may delete the folder' -and -not (Get-TownLines).Count -and
        [IO.File]::ReadAllText("$pl\build\setup.log") -match 'the list of Twilight Town''s areas could not be read: \S')
    Remove-Item "$pl\builder\town\areas.py"; $r = Run-Wide
    Check-Bosses 'town: the list of areas is gone: the same' ($r.Code -eq 0 -and $r.Out -match "(?m)^Now start Garry's Mod")
    Put-Areas
    $again = "To try again, delete the folder $pl\build and start Setup again. Details:"
    $noPics5 = '^\(Twilight Town: the Sandlot on the day of the Struggle has no pictures and is shown in plain colours; everything else works\.'
    Put "$pl\tools\gen\town_tt05_pic.lua" 'return {v=1,key="tt05",parts=1,sum="x",sky={}}'; $r = Run-Wide
    Check-Bosses 'town: a day whose pictures come in parts, all there: no word' ($r.Code -eq 0 -and -not (Get-TownLines).Count)
    Put "$pl\tools\gen\town_tt05_pic.lua" 'return {v=1,key="tt05",pack=1,parts=7,sum="x",sky={}}'; $r = Run-Wide
    Check-Bosses 'town: a day whose pictures are packed, and the packed file is missing: that day has none' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match $noPics5)
    Put "$pl\tools\townpack\tt05.dat"; $r = Run-Wide
    Check-Bosses 'town: a day whose pictures are packed: no word' ($r.Code -eq 0 -and -not (Get-TownLines).Count)
    # the Heartless and Nobodies (roster.MOBS): one that could not be made is named, and the next Setup makes it
    $rosterAt = "$pl\builder\boss\roster.py"; $rosterWas = [IO.File]::ReadAllText($rosterAt); [IO.File]::WriteAllText($rosterAt, "$rosterWas`nBOSSES = dict(BOSSES, shadow=BOSSES['roxas']._replace(fx='mshad', hands={}, fx_hands={}), dusk=BOSSES['roxas']._replace(fx='mdusk', hands={}, fx_hands={}))`n")
    $fxWas = [IO.File]::ReadAllText("$pl\tools\gen\fxdrive.lua"); [IO.File]::WriteAllText("$pl\tools\gen\fxdrive.lua", $fxWas.Replace('el={', 'el={[8]="mshad.1",[9]="mdusk.1",'))
    foreach ($k in 'shadow', 'dusk') { Put "$pl\tools\gen\boss_$k.lua"; Put "$pl\tools\bossmdl\$k.mdl" }; $r = Run-Wide
    Check-Bosses 'enemies: no word when they are whole' ($r.Code -eq 0 -and $r.Out -notmatch '(?i)enem(y|ies)|Shadow|Dusk') $r.Out
    Remove-Item "$pl\tools\gen\boss_dusk.lua"; $r = Run-Wide
    Check-Bosses 'enemies: one could not be made: named, everything else works' ($r.Out -match '(?m)^\(Of the Heartless and Nobodies, Dusk could not be made; everything else works\. The game''s files may be changed.* To try again, start Setup again\. If that does not help, delete the folder .+ first\. Details:' -and $r.Out -notmatch 'boss fight against|Shadow') $r.Out
    Remove-Item "$pl\tools\gen\boss_shadow.lua"; $r = Run-Wide
    Check-Bosses 'enemies: two of them: one line' ($r.Out -match '(?m)^\(Of the Heartless and Nobodies, Shadow, Dusk could not be made; everything else works\. .*To try again, start Setup again\.') $r.Out
    foreach ($k in 'shadow', 'dusk') { Put "$pl\tools\gen\boss_$k.lua" }; Remove-Item "$pl\tools\bossmdl\shadow.mdl"; [IO.File]::WriteAllText("$pl\tools\gen\fxdrive.lua", $fxWas.Replace('el={', 'el={[8]="mshad.1",')); $r = Run-Wide
    Check-Bosses 'enemies: without its look, and without light effects' ($r.Out -match '(?m)^\(The look of the enemy Shadow could not be made: you see a stand-in figure\. To try again, start Setup again\.' -and $r.Out -match '(?m)^\(Light effects of the enemy Dusk are missing; it fights without them\. To try again, start Setup again\.' -and $r.Out -notmatch 'everything else') $r.Out
    Put "$pl\tools\bossmdl\shadow.mdl"; [IO.File]::WriteAllText("$pl\tools\gen\fxdrive.lua", $fxWas); [IO.File]::WriteAllText($rosterAt, $rosterWas); Remove-Item "$pl\tools\gen\boss_shadow.lua", "$pl\tools\gen\boss_dusk.lua", "$pl\tools\bossmdl\shadow.mdl", "$pl\tools\bossmdl\dusk.mdl"
    # who has no sounds, or only a part of them (gen\sounds.lua, its line boss=): a missing or changed sound file in the player's KH2 costs only those
    [IO.File]::WriteAllText($rosterAt, "$rosterWas`nBOSSES = dict(BOSSES, shadow=BOSSES['roxas']._replace(keep=[]), dusk=BOSSES['roxas']._replace(keep=[]))`n"); foreach ($k in 'shadow', 'dusk') { Put "$pl\tools\gen\boss_$k.lua"; Put "$pl\tools\bossmdl\$k.mdl" }
    $bank = @{ roxas = 'se/se393.win32.scd#1', 'voice/us/battle/n_roxas.win32.scd#1'; axel = 'se/se262.win32.scd#1', 'voice/us/battle/n_axel_re.win32.scd#1'; shadow = @('se/se201.win32.scd#1'); dusk = @('se/se214.win32.scd#1') }
    function Run-Heard([string[]]$Without) { Put "$pl\tools\gen\sounds.lua" ("return {`nboss={" + (($bank.Keys | ForEach-Object { "[`"$_`"]={" + (($bank[$_] | Where-Object { $Without -notcontains $_ } | ForEach-Object { "[1]=`"$_`"" }) -join ',') + '}' }) -join ',') + "},`nfiles={[`"se/se214.win32.scd#1`"]={}},`n}`n"); return (Run-Wide) }
    $r = Run-Heard @()
    Check-Bosses 'sounds: no word when all have theirs' ($r.Code -eq 0 -and $r.Out -notmatch 'will have no') $r.Out
    $r = Run-Heard $bank.roxas
    Check-Bosses 'sounds: a boss without any: named, why, and everything else works' ($r.Out -match '(?m)^\(The boss Roxas will have no sounds, because a sound file is missing or changed in your KH2; everything else works\. Let your launcher verify or repair the game, then start Setup again\. If that does not help, delete the folder .+ first\. Details:' -and [regex]::Matches($r.Out, 'will have no').Count -eq 1) $r.Out
    $r = Run-Heard @($bank.roxas[0], $bank.axel[1], $bank.dusk[0])
    Check-Bosses 'sounds: only the effects, only the voice, an enemy (another table of the file has its sounds)' ($r.Out -match '(?m)^\(The boss Roxas will have no sound effects, because' -and $r.Out -match '(?m)^\(The boss Axel will have no voice, because' -and $r.Out -match '(?m)^\(The enemy Dusk will have no sounds, because' -and $r.Out -notmatch 'everything else') $r.Out
    $r = Run-Heard @($bank.roxas + $bank.axel + $bank.shadow)
    Check-Bosses 'sounds: several: one line' ($r.Out -match '(?m)^\(The boss Roxas, the boss Axel and the enemy Shadow will have no sounds, because a sound file' -and [regex]::Matches($r.Out, 'will have no').Count -eq 1) $r.Out
    Remove-Item "$pl\tools\gen\boss_shadow.lua"; $r = Run-Heard $bank.shadow
    Check-Bosses 'sounds: who could not be made at all is named for that alone' ($r.Out -match 'Nobodies, Shadow could not be made; everything else works' -and $r.Out -notmatch 'will have no') $r.Out
    [IO.File]::WriteAllText($rosterAt, $rosterWas); Remove-Item "$pl\tools\gen\sounds.lua", "$pl\tools\gen\boss_dusk.lua", "$pl\tools\bossmdl\shadow.mdl", "$pl\tools\bossmdl\dusk.mdl"; Remove-Item "$dst\lua\kh2sora\gen\sounds.lua" -ErrorAction SilentlyContinue
    # its step 1 failed for one of them: the data does not count as finished, so the next Setup builds again; when all are there it is finished
    $buildAt = "$pl\tools\Build-KH2.ps1"; $buildWas = [IO.File]::ReadAllText($buildAt); function Get-Calls { $x = (Get-Content "$pl\tools\calls.txt") -join ' '; Remove-Item "$pl\tools\calls.txt"; return $x }
    foreach ($who in 'enemy dusk', 'boss axel') {
        [IO.File]::WriteAllText($buildAt, $buildWas.Replace('Write-Output "[progress] 1/2', "Write-Output 'Build-KH2: WARNING ${who}: its bake failed (exit 1); this build has no $($who.Split(' ')[1]), see x.log'; Write-Output `"[progress] 1/2")); $r = Run-Wide; [void](Get-Calls)
        $r = Run-Wide; $two = Get-Calls; [IO.File]::WriteAllText($buildAt, $buildWas); $r = Run-Wide; $three = Get-Calls; $r = Run-Wide; $four = Get-Calls
        Check "a failed $($who.Split(' ')[0]): the next Setup tries again, until it is there" ($two -match '^build' -and $three -match '^build' -and $four -notmatch 'build' -and $r.Out -match 'already built') "$two / $three / $four"
    }
    # a mod in an enemy's effects or sounds alone: it is made, without them; the next Setup fetches the files again (pickboss.py), so its step 1 must run
    [IO.File]::WriteAllText($buildAt, $buildWas.Replace('Write-Output "[progress] 1/2', 'Write-Output "bosses and enemies: the files of Dusk are not all there or not the original ones"; Write-Output "[progress] 1/2')); $r = Run-Wide; [void](Get-Calls)
    $r = Run-Wide; $two = Get-Calls; [IO.File]::WriteAllText($buildAt, $buildWas); $r = Run-Wide; [void](Get-Calls); $r = Run-Wide; $three = Get-Calls   # (the same script twice: a changed one builds anyway)
    Check 'changed files of bosses and enemies: the next Setup fetches them again' ($two -match '^build' -and $three -notmatch 'build') "$two / $three"
    [IO.File]::WriteAllText($buildAt, $buildWas.Replace('Write-Output "[progress] 1/2', 'Write-Output "Build-KH2: WARNING enemy dusk: no capture_a (it is kept; Sora does not move in its reaction command), see x.log"; Write-Output "[progress] 1/2')); $r = Run-Wide; [void](Get-Calls); $r = Run-Wide
    Check 'an enemy that is kept, only without an extra: the data is finished' ((Get-Calls) -notmatch 'build') $r.Out; [IO.File]::WriteAllText($buildAt, $buildWas); $r = Run-Wide; [void](Get-Calls)
    # files that are there and cannot be read at the end: they count as there, and Setup says all its last lines. (The bosses' list, asked just before, puts a folder of that
    # name in the place of each: access denied, as from a program that holds it)
    $roster = "$pl\builder\boss\roster.py"; $keepRoster = [IO.File]::ReadAllText($roster)
    [IO.File]::WriteAllText($roster, "$keepRoster`nimport os`nfor _p in os.environ.get('SETUPT_HOLD', '').split('|'):`n    if os.path.isfile(_p):`n        os.remove(_p)`n        os.mkdir(_p)`n")
    $holds = @('arena', 'town_tt05_pic' | ForEach-Object { "$dst\lua\kh2sora\gen\$_.lua" }); $env:SETUPT_HOLD = $holds -join '|'; $r = Run-Wide; $env:SETUPT_HOLD = ''
    Check-Bosses 'end: the arenas'' table and a day''s pictures cannot be read: Setup says nothing of them and all its last lines' (@($holds | Where-Object { Test-Path -LiteralPath $_ -PathType Container }).Count -eq 2 -and $r.Code -eq 0 -and
        $r.Out -notmatch 'for the fight against' -and -not (Get-TownLines).Count -and $r.Out -match '(?m)^You may delete the folder' -and [IO.File]::ReadAllText("$pl\build\setup.log") -match 'town_tt05_pic\.lua could not be read')
    $holds | ForEach-Object { Remove-Item -LiteralPath $_ }; [IO.File]::WriteAllText($roster, $keepRoster)
    Put "$pl\tools\gen\town_tt05_pic.lua" 'return {v=1,key="tt05",parts=2,sum="x",sky={}}'; $r = Run-Wide
    Check-Bosses 'town: a part of a day''s pictures is missing: that day has none' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match $noPics5)
    Remove-Item "$pl\tools\gen\town_tt05_pic.lua"; $r = Run-Wide
    Check-Bosses 'town: a day without pictures: one line' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^\(Twilight Town: the Sandlot on the day of the Struggle has no pictures and is shown in plain colours; everything else works\.' -and (Get-TownLines)[0].Contains($again))
    Remove-Item "$pl\tools\gen\town_tt05.lua"; $r = Run-Wide
    Check-Bosses 'town: a day that could not be made: one line' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^\(Twilight Town: the Sandlot on the day of the Struggle could not be made; everything else works\.')
    Remove-Item "$pl\tools\gen\town_tt04_pic.lua"; $r = Run-Wide
    Check-Bosses 'town: something of both: still one line' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^\(Twilight Town: the Sandlot on the day of the Struggle could not be made, and the Sandlot has no pictures and is shown in plain colours; everything else works\.')
    Remove-Item "$pl\tools\gen\town_tt04.lua"; Remove-Item "$dst\maps\gm_twilight_town.bsp"; $r = Run-Wide
    Check 'town: none of it: Setup ends well, one plain line, all else is there, nothing is called new' ($r.Code -eq 0 -and $r.Out -match 'Setup done' -and (Get-TownLines).Count -eq 1 -and
        (Get-TownLines)[0].StartsWith('(Twilight Town could not be made: on its map gm_twilight_town there is only a plain floor; everything else works. A file of it is missing or changed in your game, another program held one, or the drive was full. Check your game''s files') -and
        (Get-TownLines)[0].Contains($again) -and -not (Test-Path "$dst\lua\kh2sora\gen\town_tt04.lua") -and (Test-Path "$dst\lua\kh2sora\gen\boss_axel.lua"))
    Put "$pl\tools\full.txt"; $r = Run-Wide; Remove-Item "$pl\tools\full.txt"
    Check 'town: the drive was full: the line says that first, and what else it can be' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^\(Twilight Town could not be made: .*; everything else works\. The drive was probably full\. To try again, free some space, delete the folder .* If that does not help, check your game''s files \(Epic.* or your disc image\. Details:' -and
        (Get-TownLines)[0].Contains("delete the folder $pl\build and start Setup again. If") -and (Get-TownLines)[0] -notmatch 'another program')
    # with a costume missing too: neither line says that everything else works, and a full drive comes first for the costume too
    $cosDir = "$dst\models\kh2sora\costume\wi"; Remove-Item -LiteralPath $cosDir -Recurse; $r = Run-Wide
    Check 'town and a costume missing: a line each, none says that everything else works' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1 -and $r.Out -match '(?m)^\(The costume of Timeless River could not be made\. Who wears it is drawn as normal Sora\. The game''s files may be changed' -and $r.Out -notmatch 'everything else')
    Put "$pl\tools\full.txt"; $r = Run-Wide; Remove-Item "$pl\tools\full.txt"
    Check 'town and a costume missing, the drive was full: both lines say that' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match 'The drive was probably full\.' -and $r.Out -match '(?m)^\(The costume of Timeless River could not be made\. Who wears it is drawn as normal Sora\. The drive was probably full: free some space first\. If that does not help, the game''s files may be changed or incomplete, for example by a mod: then let your launcher verify or repair the game first\. To try again')
    # any part of the build that says by number that the drive is full (here: KH2's skateboard), not only the town
    Put "$cosDir\sora_body.mdl"; Put "$pl\tools\gen\town_tt04.lua"; Put "$pl\tools\gen\town_tt04_pic.lua"; Put "$pl\tools\gen\town_tt05.lua"; Put "$pl\tools\gen\town_tt05_pic.lua"
    Remove-Item "$pl\tools\gen\board.lua", "$pl\tools\gen\boss_axel.lua", "$pl\tools\gen\wisdom_combat.lua"; Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830}}'; $conv1 = [IO.File]::ReadAllText("$pl\tools\Convert-Sora.ps1")
    $r = Run-Wide; Check 'a part is missing, no word of a full drive: none is said' ($r.Code -eq 0 -and $r.Out -match "(?m)^\(KH2's skateboard could not be made" -and $r.Out -match '(?m)^\(The boss fight against Axel could not' -and $r.Out -notmatch 'drive was')
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $conv1.Replace('Write-Output "recordall:', 'Write-Output "convert: WARNING board: [Errno 28] kein Platz"; Write-Output "recordall:')); $r = Run-Wide
    Check 'a part is missing, the drive was full: every line says that first' ($r.Code -eq 0 -and $r.Out -match "(?m)^\(KH2's skateboard could not be made\. The drive was probably full: free some space first\. If that does not help, the game's files may be changed" -and
        $r.Out -match '(?m)^\(The boss fight against Axel could not be made\. The drive was probably full: free some space first\. If that does not help, the game''s files may be changed' -and
        $r.Out -match '(?m)^\(Wisdom Form could not be made\. The drive was probably full: free some space first\. To try again' -and
        $r.Out -match "(?m)^\(KH2's glass platform .* on the normal map\. The drive was probably full: free some space first\. If that does not help, another program may have held" -and
        [regex]::Matches($r.Out, 'could not be made').Count -eq [regex]::Matches($r.Out, 'could not be made.*The drive was probably full').Count)
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $conv1); Put "$pl\tools\gen\board.lua"; Put "$pl\tools\gen\boss_axel.lua"; Put "$pl\tools\gen\wisdom_combat.lua"; Put "$pl\tools\glass.txt" 'return {v=1,axel={r=830},roxas={r=1250}}'
    # many places of the town at once: two by name, the rest counted, all of them in the log
    $areas = [IO.File]::ReadAllText("$pl\builder\town\areas.py"); [IO.File]::WriteAllText("$pl\builder\town\areas.py", $areas + "AREAS = ALL`n"); $r = Run-Wide
    Check 'town: many places missing: a short line' ((Get-TownLines).Count -eq 1 -and (Get-TownLines)[0] -match '^\(Twilight Town: the [^,]+, the [^,]+ and \d+ more places could not be made; everything else works\.' -and (Get-TownLines)[0].Length -lt 700)
    Check 'town: many places missing: each one in the log' ([regex]::Matches([IO.File]::ReadAllText("$pl\build\setup.log"), '(?m)^Twilight Town: the .* could not be made').Count -ge 20)
    [IO.File]::WriteAllText("$pl\builder\town\areas.py", $areas); Remove-Item "$pl\tools\gen\town_*.lua"
    Remove-Item $twMap; Remove-Item -LiteralPath "$pl\builder\town" -Recurse; $r = Run-Wide
    Check 'town: whoever could not be asked: the same line' ($r.Code -eq 0 -and (Get-TownLines).Count -eq 1)
    Remove-Item -LiteralPath "$dst\models\kh2sora\costume", "$dst\materials", "$pl\tools\wivoice" -Recurse
    foreach ($f in $pyCore) { Remove-Item -LiteralPath "$pl\kit\python\$($f.Name)" }; Put "$pl\kit\python\python.exe" '{}'; Remove-Item -LiteralPath "$pl\tools\gen", "$pl\tools\bossmdl", "$pl\tools\glass.txt" -Recurse
    Remove-Item "$pl\addon\kh2sora\lua\kh2sora\core\hostset.lua"; $r = $r0
    Check 'C1_link: a file behind a junction is never deleted' ((Test-Path "$root\outside\precious.lua") -and (Test-Path "$dst\lua\dev"))
    Check 'I1_own: the player''s own Lua files stay and Setup says so' ((Test-Path "$dst\lua\autorun\my_own_binds.lua") -and (Test-Path "$dst\lua\kh2sora\mine_too.lua") -and $r.Out -match 'my_own_binds\.lua')
    & cmd /c rmdir "$dst\lua\dev"
    Check 'new code files are copied' ((Test-Path "$dst\lua\kh2sora\old_file.lua") -and ([IO.File]::ReadAllText("$dst\lua\autorun\kh2sora_init.lua")) -match '^new' -and (Test-Path "$dst\addon.json"))
    $log = [IO.File]::ReadAllText("$pl\build\setup.log")
    Check 'the addon''s own map is copied' ((Test-Path "$dst\maps\gm_test_town.bsp") -and [IO.File]::ReadAllText("$dst\maps\gm_test_town.bsp") -match '^map')
    Check 'setup.log lists what was written' ($log.Contains("$dst\lua\autorun\kh2sora_init.lua") -and $log.Contains("$dst\models\kh2sora\sora_body.mdl"))
    # a window closed while the files are renamed: the game asks for the .mdl alone, so an old one goes first and a new one comes last
    Put "$dst\models\kh2sora\sora_body.mdl" 'an older one'; Put "$dst\sound\kh2sora\a.wav" 'an older one'; $r = Run-Ps $setup @(); $log = [IO.File]::ReadAllText("$pl\build\setup.log")
    $away = $log.IndexOf("away first: $dst\models\kh2sora\sora_body.mdl"); $wav = $log.IndexOf("wrote $dst\sound\kh2sora\a.wav"); $mdl = $log.IndexOf("wrote $dst\models\kh2sora\sora_body.mdl")
    Check 'an old .mdl goes before anything new comes, a new one comes last' ($r.Code -eq 0 -and $away -ge 0 -and $log.IndexOf("wrote $dst\") -gt $away -and $wav -gt $away -and $mdl -gt $wav)
    Check 'the replaced .mdl is the new one, the player''s own is kept aside' ([IO.File]::ReadAllText("$dst\models\kh2sora\sora_body.mdl") -ne 'an older one' -and [IO.File]::ReadAllText("$pl\your-files-kept\models\kh2sora\sora_body.mdl") -eq 'an older one')
    Remove-Item "$pl\your-files-kept" -Recurse
    Check 'a lock left by a closed window does not block' (-not (Test-Path "$pl\locks\heavy.lock"))
    $md5 = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($dst.ToLowerInvariant()))
    $mx = New-Object Threading.Mutex($true, ('Local\GMODHeartsSetup-' + [BitConverter]::ToString($md5).Replace('-', '')))
    $r = Run-Ps $setup @()
    Check 'a second Setup for the same Garry''s Mod waits for its turn' ($r.Code -eq 2 -and $r.Out -match 'still running')
    $mx.ReleaseMutex(); $mx.Dispose()
    # I3: two windows for two Garry's Mods share the work folder and the lock
    $gmod2 = "$root\second\GarrysMod"; New-Gmod $gmod2
    foreach ($k in "$pl\build", "$pl\locks") {
        $md5 = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($k.ToLowerInvariant()))
        $mx = New-Object Threading.Mutex($true, ('Local\GMODHeartsSetup-' + [BitConverter]::ToString($md5).Replace('-', '')))
        Put "$pl\locks\heavy.lock" 'kh2-build of the first window'
        $r = Run-Ps $setup @('-GMod', $gmod2)
        Check "I3_shared: a second window that shares $(Split-Path $k -Leaf) stops, the lock stays" ($r.Code -eq 2 -and $r.Out -match 'still running' -and (Test-Path "$pl\locks\heavy.lock") -and -not (Test-Path "$gmod2\garrysmod\addons"))
        $mx.ReleaseMutex(); $mx.Dispose()
    }
    Remove-Item "$pl\tools\calls.txt"
    $r = Run-Ps $setup @()
    Check 'rerun_keeps_build' ($r.Code -eq 0 -and ((Get-Content "$pl\tools\calls.txt") -join ',') -eq 'convert code=True' -and (Test-Path "$dst\lua\kh2sora\gen\combat.lua"))
    Put "$pl\builder\x.py" 'changed'
    Put "$pl\build\kh2.work\done\sora_model" 'x'; Put "$pl\build\kh2.work\source.txt" "source: PC x y"
    Remove-Item "$pl\tools\calls.txt"
    $r = Run-Ps $setup @()
    Check 'a new builder version builds again from the start' ($r.Code -eq 0 -and ((Get-Content "$pl\tools\calls.txt") -join ',') -match '^build,' -and -not (Test-Path "$pl\build\kh2.work\done\sora_model"))

    # I1: only files Setup installed, with Setup's content, are deleted; a changed one is kept / set aside
    # the new version was unzipped over the old one: old_file.lua is still in addon\, but the new version's list lacks it
    Put "$pl\addon\kh2sora\lua\kh2sora\gone2.lua" 'g2'
    Put "$pl\addon\kh2sora-files.txt" "addon.json`nlua/autorun/kh2sora_init.lua`nlua/kh2sora/gone2.lua`n"
    $r = Run-Ps $setup @()
    Check 'I1_old: a code file of the older version is removed' ($r.Code -eq 0 -and -not (Test-Path "$dst\lua\kh2sora\old_file.lua") -and (Test-Path "$dst\lua\kh2sora\gone2.lua") -and (Test-Path $oldSrc))
    Remove-Item "$pl\addon\kh2sora-files.txt", $oldSrc
    Remove-Item "$pl\addon\kh2sora\lua\kh2sora\gone2.lua"; Put "$dst\lua\kh2sora\gone2.lua" 'changed by the player'
    Put "$dst\lua\autorun\kh2sora_init.lua" 'changed by the player'
    Put "$dst\sound\kh2sora\my_voice.wav" 'mine'
    (Get-Item "$dst\addon.json").IsReadOnly = $true; Put "$pl\addon\kh2sora\addon.json" '{"v":2}'
    (Get-Item "$dst\models\kh2sora\sora_body.mdl").IsReadOnly = $true
    $r = Run-Ps $setup @()
    $mineDir = "$pl\your-files-kept"
    Check 'I1_changed: an old file the player changed stays' ($r.Code -eq 0 -and (Test-Path "$dst\lua\kh2sora\gone2.lua"))
    Check 'I1_aside: a changed file of ours is replaced, the player''s text is kept aside' ([IO.File]::ReadAllText("$dst\lua\autorun\kh2sora_init.lua") -match '^new' -and [IO.File]::ReadAllText("$mineDir\lua\autorun\kh2sora_init.lua") -match 'changed' -and $r.Out.Contains($mineDir))
    Check 'I1_gen: the player''s file in a generated folder stays where it is' ((Test-Path "$dst\sound\kh2sora\my_voice.wav") -and $r.Out -match 'my_voice\.wav' -and -not (Test-Path "$mineDir\models") -and -not (Test-Path "$mineDir\sound"))
    Check 'R1: the copies of the player''s files are not in the build folder, which may be deleted' (-not (Test-Path "$pl\build\your-files"))
    # R2: Setup stops while the models are made, the player adds and changes files, Setup runs again
    $conv = [IO.File]::ReadAllText("$pl\tools\Convert-Sora.ps1")
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", ($conv -replace 'exit 0$', 'exit 1'))
    $listBefore = [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt")
    $r = Run-Ps $setup @()
    Check 'R2_fail: a failed convert leaves the addon and its list as they were' ($r.Code -eq 1 -and [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt") -eq $listBefore -and (Test-Path "$dst\sound\kh2sora\a.wav"))
    Put "$dst\sound\kh2sora\added_later.wav" 'mine'; Put "$dst\sound\kh2sora\a.wav" 'my own a'
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $conv)
    $r = Run-Ps $setup @()
    Check 'R2: files added after a stopped Setup stay' ($r.Code -eq 0 -and (Test-Path "$dst\sound\kh2sora\added_later.wav") -and (Test-Path "$dst\sound\kh2sora\my_voice.wav"))
    Check 'R2: a changed generated file is kept aside, ours is back' ([IO.File]::ReadAllText("$dst\sound\kh2sora\a.wav") -eq 'a' -and (Test-Path "$mineDir\sound\kh2sora\a.wav") -and [IO.File]::ReadAllText("$mineDir\sound\kh2sora\a.wav") -eq 'my own a')
    $l = [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt")
    Check 'the list names ours only, no temporary list is left' ($l -match 'a\.wav' -and $l -notmatch 'my_voice|added_later|making' -and @(Get-ChildItem $dst -File -Filter 'gmodhearts-setup*').Count -eq 1)
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $conv.Replace('"$o\sound\kh2sora\a.wav"', '"$o\sound\kh2sora\b.wav"'))
    $r = Run-Ps $setup @()
    Check 'a generated file the new version no longer makes is removed' ($r.Code -eq 0 -and -not (Test-Path "$dst\sound\kh2sora\a.wav") -and (Test-Path "$dst\sound\kh2sora\b.wav"))
    [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $conv)
    Check 'readonly: read-only addon files do not stop Setup' ([IO.File]::ReadAllText("$dst\addon.json") -match '"v":2')
    Put "$dst\gmodhearts-setup.txt" 'my notes'
    $r = Run-Ps $setup @()
    Check 'I1_list: somebody''s own file with the list''s name is kept aside' ($r.Code -eq 0 -and (Test-Path "$mineDir\gmodhearts-setup.txt") -and [IO.File]::ReadAllText("$mineDir\gmodhearts-setup.txt") -eq 'my notes')
    & cmd /c mklink /J "$dst\materials" "$root\outside" | Out-Null
    $r = Run-Ps $setup @()
    Check 'C1_gen: a link where Setup must write stops it, with the link''s name' ($r.Code -eq 2 -and $r.Out.Contains("$dst\materials") -and @(Get-ChildItem "$root\outside").Count -eq 1)
    & cmd /c rmdir "$dst\materials"

    # I2: work folders that are not ours are never replaced
    foreach ($n in 'kh2', 'kh2.old', 'kh2.tmp', 'kh2.work', 'gmod') {
        Put "$root\mods\$n\my_extract\file.txt" 'mine'
        $r = Run-Ps $setup @('-Work', "$root\mods")
        Check "I2_$n of somebody else is refused" ($r.Code -eq 2 -and $r.Out.Contains("$root\mods\$n") -and (Test-Path "$root\mods\$n\my_extract\file.txt") -and -not (Test-Path "$root\mods\setup.log"))
        Remove-Item "$root\mods\$n" -Recurse -Force
    }
    Put "$root\mods\setup.log" 'another program'
    $r = Run-Ps $setup @('-Work', "$root\mods")
    Check 'I2_log: another program''s setup.log is not overwritten' ($r.Code -eq 2 -and [IO.File]::ReadAllText("$root\mods\setup.log") -eq 'another program')
    Put "$root\garry\x.txt"; Put "$gmod\garrysmod\models\kh2sora\own.mdl" 'mine'
    $r = Run-Ps $setup @('-WhatIf')
    Check 'I2_models: somebody''s garrysmod\models\kh2sora is refused' ($r.Code -eq 2 -and $r.Out.Contains("$gmod\garrysmod\models\kh2sora"))
    Remove-Item "$gmod\garrysmod\models" -Recurse -Force

    # I4: a PS2 disc and the PC game never share a work folder
    $r = Run-Ps $setup @('-PS2Iso', $iso)
    Check 'a PS2 disc: the music is announced, it takes minutes' ($r.Out -match "(?m)^\s+making the music from the disc \($(([IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json).minutes.disc_music) minutes\)")
    Check 'ps2iso: Build-KH2 gets the PC copy for the portraits' ([IO.File]::ReadAllText("$pl\tools\faces.txt") -match '^faces=.+')
    Check 'I4_ps2: its own folder, the PC build stays' ($r.Code -eq 0 -and (Test-Path "$pl\build\kh2-ps2\skel.txt") -and (Test-Path "$pl\build\kh2\skel.txt"))
    Remove-Item "$pl\tools\calls.txt"
    $r = Run-Ps $setup @()
    Check 'I4_back to the PC game: nothing to build' ($r.Code -eq 0 -and ((Get-Content "$pl\tools\calls.txt") -join ',') -notmatch 'build')

    # I5: OneDrive
    $savedOne = $env:OneDriveConsumer; $env:OneDriveConsumer = "$root\One Drive"
    $ErrorActionPreference = 'Continue'
    foreach ($ans in 'n', 'y') {
        $o = $ans | & powershell -NoProfile -ExecutionPolicy Bypass -File $setup -Work "$root\One Drive\w" 2>&1 | Out-String -Width 400
        $r = @{ Code = $LASTEXITCODE; Out = $o }
        Check "I5_onedrive: answer $ans" ($r.Out -match 'OneDrive' -and $r.Out -match 'C:\\Games\\GMODHearts' -and $(if ($ans -eq 'n') { $r.Code -eq 2 -and -not (Test-Path "$root\One Drive\w") } else { $r.Code -eq 0 }))
    }
    $ErrorActionPreference = 'Stop'; $env:OneDriveConsumer = $savedOne

    # space on both drives, also when an earlier build is there (tests give the drives with GMODSORA_FREE)
    $env:GMODSORA_FREE = "$pl=20;$gmod=0.1"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'space: the drive of Garry''s Mod is checked' ($r.Code -eq 2 -and $r.Out -match 'too little free space')
    $env:GMODSORA_FREE = "$pl=0.1;$gmod=9"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'space: checked when the build exists too' ($r.Code -eq 2 -and $r.Out -match 'too little free space')
    # what a whole build takes on the way: tools\setup-numbers.json, measured, times its margin; -Work: a folder with nothing in it
    $num = [IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json
    function Asked($Gb) { return [decimal]([Math]::Floor($Gb * $num.margin * 10 + 0.5) / 10) }
    function Dot($Gb) { return ([decimal]$Gb).ToString([Globalization.CultureInfo]::InvariantCulture) }     # for GMODSORA_FREE
    function Rx($Gb) { return ([decimal]$Gb).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture).Replace('.', '\D') + ' GB' }   # as Setup writes it, in any language
    $pcW, $pcG, $dW, $dG = (Asked $num.pc.peak_gb), (Asked $num.pc.addon_gb), (Asked $num.disc.peak_gb), (Asked $num.disc.addon_gb); $t = [decimal]0.1
    foreach ($c in @(@('PC, work folder too small', ($pcW - $t), 5, $false, 2, "$(Rx ($pcW - $t)) free, Setup needs about $(Rx $pcW)"), @('PC, enough on both', ($pcW + $t), ($pcG + $t), $false, 0, 'only a preview'),
                     @('PC, addon too small', 40, ($pcG - $t), $false, 2, "$(Rx ($pcG - $t)) free, Setup needs about $(Rx $pcG)"),
                     @('disc, work folder too small', ($dW - $t), 5, $true, 2, "$(Rx ($dW - $t)) free, Setup needs about $(Rx $dW)"), @('disc, enough', ($dW + $t), ($dG + $t), $true, 0, 'only a preview'))) {
        # (the longer path wins: Garry's Mod's folder lies below $root)
        $env:GMODSORA_FREE = "$gmod=$(Dot $c[2]);$root=$(Dot $c[1])"
        $r = Run-Ps $setup $(if ($c[3]) { @('-WhatIf', '-Work', "$root\w9", '-PS2Iso', $iso) } else { @('-WhatIf', '-Work', "$root\w9") })
        Check "space: $($c[0])" ($r.Code -eq $c[4] -and $r.Out -match $c[5])
        if ($c[0] -eq 'PC, work folder too small') { Check 'space: how much more, and that most of it comes back' ($r.Out -match "Free at least $(Rx $t) more there, or move the GMODHearts folder" -and $r.Out.Contains("afterwards you may delete the folder $root\w9.") -and $r.Out -notmatch "Garry's Mod is on that drive") }
        if ($c[0] -eq 'PC, addon too small') { Check 'space: only the drive of Garry''s Mod: moving our folder would not help' ($r.Out -match "Free at least $(Rx $t) more there: Garry's Mod is on that drive" -and $r.Out -notmatch 'or move the GMODHearts folder|you may delete') }
    }
    $env:GMODSORA_FREE = "$gmod=0.2;$root=3"; $r = Run-Ps $setup @('-WhatIf', '-Work', "$root\w9")
    Check 'space: both drives too small: both are said at once' ($r.Code -eq 2 -and [regex]::Matches($r.Out, 'too little free space on drive').Count -eq 2 -and [regex]::Matches($r.Out, 'Setup stopped').Count -eq 1)
    $all1 = $pcW + $pcG; $env:GMODSORA_FREE = "$root=$(Dot ($all1 - $t))"   # one drive for both: the sum
    $r = Run-Ps $setup @('-WhatIf', '-Work', "$root\w9")
    Check 'space: one drive for both, the sum' ($r.Code -eq 2 -and $r.Out -match "$(Rx ($all1 - $t)) free, Setup needs about $(Rx $all1)" -and $r.Out.Contains("drive $root"))
    # an older build is replaced as Setup goes on: its size counts for the player (a file of 3 GB without content; NTFS)
    Put "$root\w8\kh2\big.bin"; $fs = [IO.File]::OpenWrite("$root\w8\kh2\big.bin"); $fs.Close(); $null = fsutil sparse setflag "$root\w8\kh2\big.bin"
    $fs = [IO.File]::OpenWrite("$root\w8\kh2\big.bin"); $fs.SetLength(3GB); $fs.Close(); Put "$root\w8\kh2\skel.txt"; Put "$root\w8\kh2\gmodhearts-build.txt"
    foreach ($c in @(@(($all1 - 3 - $t), 2), @(($all1 - 3 + $t), 0))) {
        $env:GMODSORA_FREE = "$root=$(Dot $c[0])"
        $r = Run-Ps $setup @('-WhatIf', '-Work', "$root\w8")
        Check "space: an old build of 3 GB is replaced, $($c[0]) GB free" ($r.Code -eq $c[1] -and ($r.Out -match "needs about $(Rx ($all1 - 3))") -eq ($c[1] -eq 2))
    }
    # the file of the numbers damaged or gone (half an unzip): said at once, nothing is guessed
    $env:GMODSORA_FREE = $null; $keepNum = [IO.File]::ReadAllText("$pl\tools\setup-numbers.json")
    foreach ($bad in '{"margin": 1.1', '{"margin": 1.14, "pc": {"peak_gb": 13}}', '') {
        if ($bad) { Put "$pl\tools\setup-numbers.json" $bad } else { Remove-Item "$pl\tools\setup-numbers.json" }
        $r = Run-Ps $setup @('-WhatIf'); Check "numbers: '$bad': unzip again" ($r.Code -eq 2 -and $r.Out -match 'missing or damaged' -and $r.Out.Contains("$pl\tools\setup-numbers.json") -and $r.Out -match 'unzip GMODHearts again')
    }
    Put "$pl\tools\setup-numbers.json" $keepNum
    Remove-Item "$root\w8" -Recurse -Force
    $env:GMODSORA_FREE = $null

    $r = Run-Ps $setup @('-WhatIf', '-Work', ("$root\" + ('long' * 40)))
    Check 'a path that is too long is said before the build' ($r.Code -eq 2 -and $r.Out -match 'too long')

    # tips go by error number: Windows may speak another language
    foreach ($c in @(@('[WinError 5] Zugriff verweigert', 'quarantine'), @('FEHLER (0x80070005)', 'quarantine'), @('[WinError 112] Es steht nicht genug', 'drive is full'), @('[Errno 28] plein', 'drive is full'))) {
        $keepConv = [IO.File]::ReadAllText("$pl\tools\Convert-Sora.ps1")
        [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", "Write-Output '$($c[0])'; exit 1")
        $r = Run-Ps $setup @()
        Check "tip_for $($c[0])" ($r.Code -eq 1 -and $r.Out -match $c[1])
        [IO.File]::WriteAllText("$pl\tools\Convert-Sora.ps1", $keepConv)
    }

    # Setup.cmd: a trailing backslash before the quote; odd folder names
    $ErrorActionPreference = 'Continue'
    $r = @{}; $r.Out = & cmd /c "`"$pl\Setup.cmd`" -KH2 `"$kh2\`" -GMod `"$gmod\`" -WhatIf" 2>&1 | Out-String -Width 400; $r.Code = $LASTEXITCODE
    Check 'cmd_trailing backslash' ($r.Code -eq 0 -and $r.Out.Contains("$kh2 (") -and $r.Out.Contains("$dst"))
    foreach ($n in 'b [v1]', 'b & c', "b's", 'b 100%', 'b!x!', 'b (1)', ('b ' + [char]0x30BD + [char]0x30E9)) {
        $odd = "$root\$n"; [void][IO.Directory]::CreateDirectory($odd)
        & robocopy $pl $odd /E /XD build locks /NJH /NJS /NFL /NDL | Out-Null
        [IO.File]::Copy("$repo\tools\HeavyLock.ps1", "$odd\tools\HeavyLock.ps1", $true)
        $fake = 'param($KH2,$PS2Iso,$Out,$Kit,$Work); & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Take -Owner kh2-build -WaitSeconds 1; if ($LASTEXITCODE) { exit 1 }; [void][IO.Directory]::CreateDirectory($Out); [IO.File]::WriteAllText("$Out\skel.txt","s"); [IO.File]::WriteAllText("$Out\build-info.txt","source: PC x y"); & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Release -Owner kh2-build; if ($LASTEXITCODE) { exit 1 }; exit 0'
        Put "$odd\tools\Build-KH2.ps1" $fake
        $r.Out = & cmd /c "`"$odd\Setup.cmd`" -KH2 `"$kh2`" -GMod `"$gmod`"" 2>&1 | Out-String -Width 400; $r.Code = $LASTEXITCODE
        Check "odd_folder name: $n" ($r.Code -eq 0 -and -not (Test-Path -LiteralPath "$odd\locks\heavy.lock"))
    }
    $ErrorActionPreference = 'Stop'

    # 4: the kit against its own list (kit.json files): a missing or changed file is named before anything starts
    $kj = [IO.File]::ReadAllText("$pl\kit\kit.json"); Put "$pl\kit\tools\a b.exe" 'good'
    $h = (Get-FileHash -Algorithm SHA256 -LiteralPath "$pl\kit\tools\a b.exe").Hash.ToLowerInvariant()
    Put "$pl\kit\kit.json" "{`"files`": {`"tools/a b.exe`": `"$h`"}}"
    $r = Run-Ps $setup @('-WhatIf'); Check 'kit_list: a whole kit passes' ($r.Code -eq 0)
    Put "$pl\kit\tools\a b.exe" 'bad'; $r = Run-Ps $setup @('-WhatIf')
    Check 'kit_list: a changed file is named' ($r.Code -eq 2 -and $r.Out -match 'changed' -and $r.Out.Contains("$pl\kit\tools\a b.exe") -and $r.Out -match 'antivirus')
    Remove-Item -LiteralPath "$pl\kit\tools\a b.exe"; $r = Run-Ps $setup @('-WhatIf')
    Check 'kit_list: a missing file is named' ($r.Code -eq 2 -and $r.Out -match 'missing' -and $r.Out.Contains("$pl\kit\tools\a b.exe"))
    # the licence texts are no part of the build: an update zip that brings other words or line ends must not stop Setup (1.1.0)
    Put "$pl\kit\tools\a b.exe" 'good'; Put "$pl\kit\LICENSES.md" 'newer words'; Put "$pl\kit\licenses\GPL-2.0.txt" "line`r`nend"
    Put "$pl\kit\kit.json" "{`"files`": {`"tools/a b.exe`": `"$h`", `"LICENSES.md`": `"00`", `"licenses/GPL-2.0.txt`": `"00`", `"licenses/gone.txt`": `"00`"}}"
    $r = Run-Ps $setup @('-WhatIf'); Check 'kit_list: other or missing licence texts are fine' ($r.Code -eq 0)
    Put "$pl\kit\licenses\x.exe" 'bad'; Put "$pl\kit\python\licenses\y.txt" 'bad'
    Put "$pl\kit\kit.json" "{`"files`": {`"licenses/x.exe`": `"00`", `"python/licenses/y.txt`": `"00`"}}"
    $r = Run-Ps $setup @('-WhatIf'); Check 'kit_list: only the licence texts at the top are left out' ($r.Code -eq 2 -and $r.Out -match '2 file\(s\) of the builder kit')
    foreach ($f in 'LICENSES.md', 'licenses', 'python\licenses', 'tools\a b.exe') { Remove-Item -LiteralPath "$pl\kit\$f" -Recurse }
    # a signature that a mod site added to a program of the kit is not damage (pesig.py); a really changed file still is.
    # Needs a python that runs: the core of the real kit's one is copied in (no kit on this PC = said and left out)
    $realKit = & { . "$repo\tools\Common.ps1"; if ($env:GMODSORA_KIT) { $env:GMODSORA_KIT } else { $DefaultKit } }
    $dll = "$realKit\vgmstream\libcelt-0061.dll"
    if ((Test-Path -LiteralPath "$realKit\python\python.exe") -and (Test-Path -LiteralPath $dll)) {
        $core = @(Get-ChildItem -LiteralPath "$realKit\python" -File | Where-Object { $_.Name -match '^(python\.exe|python3\d*\.(dll|zip|_pth)|vcruntime140(_1)?\.dll)$' })
        foreach ($f in $core) { [IO.File]::Copy($f.FullName, "$pl\kit\python\$($f.Name)", $true) }
        New-Item -ItemType Directory -Force "$pl\builder\sorabuild" | Out-Null; [IO.File]::Copy("$repo\builder\sorabuild\pesig.py", "$pl\builder\sorabuild\pesig.py")
        $b = [IO.File]::ReadAllBytes($dll); $pe = [BitConverter]::ToInt32($b, 0x3C)
        $sec = $pe + 24 + $(if ([BitConverter]::ToUInt16($b, $pe + 24) -eq 0x20B) { 112 } else { 96 }) + 32   # the Security entry
        $n = [int][Math]::Ceiling($b.Length / 8) * 8; $s = New-Object byte[] ($n + 16); [Array]::Copy($b, $s, $b.Length)
        [BitConverter]::GetBytes([int]$n).CopyTo($s, $sec); [BitConverter]::GetBytes([int]16).CopyTo($s, $sec + 4); $s[$n] = 16; $s[$n + 5] = 2
        $h = (Get-FileHash -Algorithm SHA256 -LiteralPath $dll).Hash.ToLowerInvariant(); $hp = (Get-FileHash -Algorithm SHA256 -LiteralPath "$pl\kit\python\python.exe").Hash.ToLowerInvariant()
        Put "$pl\kit\kit.json" "{`"files`": {`"tools/a b.exe`": `"$h`", `"python/python.exe`": `"$hp`"}}"
        [IO.File]::WriteAllBytes("$pl\kit\tools\a b.exe", $s); $r = Run-Ps $setup @('-WhatIf')
        Check 'kit_list: a signature added to a program is fine' ([BitConverter]::ToInt32($b, $sec) -eq 0 -and $r.Code -eq 0 -and $r.Out -match '1 program\(s\) of the builder kit carry an added signature')
        $s[$n - 64] = $s[$n - 64] -bxor 1; [IO.File]::WriteAllBytes("$pl\kit\tools\a b.exe", $s); $r = Run-Ps $setup @('-WhatIf')
        Check 'kit_list: a signed file that is changed as well is named' ($r.Code -eq 2 -and $r.Out.Contains("changed: $pl\kit\tools\a b.exe"))
        $s[$n - 64] = $s[$n - 64] -bxor 1; [IO.File]::WriteAllBytes("$pl\kit\tools\a b.exe", $s)
        Put "$pl\kit\kit.json" "{`"files`": {`"tools/a b.exe`": `"$h`", `"python/python.exe`": `"$h`"}}"; $r = Run-Ps $setup @('-WhatIf')
        Check 'kit_list: a python that is changed itself is not asked' ($r.Code -eq 2 -and $r.Out -match '2 file\(s\) of the builder kit')
        foreach ($f in $core) { Remove-Item -LiteralPath "$pl\kit\python\$($f.Name)" }; Put "$pl\kit\python\python.exe" '{}'
        Remove-Item -LiteralPath "$pl\kit\tools\a b.exe"; Remove-Item -LiteralPath "$pl\builder\sorabuild" -Recurse
    } else { Write-Host 'SKIP: kit_list signature checks (no builder kit on this PC)' }
    Put "$pl\kit\kit.json" $kj
    Check 'Setup.cmd calls PowerShell by its full path' (-not (@(Get-Content "$repo\Setup.cmd") -match '^\s*powershell') -and (@(Get-Content "$repo\Setup.cmd") -match '^\s*"%SystemRoot%\\System32\\WindowsPowerShell\\v1\.0\\powershell\.exe"').Count -eq 2)

    # 2: before the addon changes: the game (or a server) started meanwhile, a drive that filled up, a file in use
    $conv0 = [IO.File]::ReadAllText("$pl\tools\Convert-Sora.ps1"); $g = "$gmod\garrysmod"; $was = [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt")
    Put "$pl\addon\kh2sora\lua\kh2sora\step3.lua" 'v1'
    Copy-Item "$env:SystemRoot\System32\ping.exe" "$gmod\srcds.exe"
    Put "$pl\tools\Convert-Sora.ps1" $conv0.Replace('exit 0', 'Start-Process -WindowStyle Hidden -FilePath "$GMod\srcds.exe" -ArgumentList "-n 60 127.0.0.1"; exit 0')
    $r = Run-Ps $setup @()
    @(Get-Process srcds -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq "$gmod\srcds.exe" }) | ForEach-Object { $_.Kill(); $_.WaitForExit() }
    Check 'step3_running: nothing changes while a server runs' ($r.Code -eq 2 -and $r.Out -match 'is running' -and -not (Test-Path "$dst\lua\kh2sora\step3.lua") -and [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt") -ceq $was -and -not (Test-Path "$g\gmodhearts-new"))
    Put "$root\free.txt" "$pl=20;$gmod=20"; $env:GMODSORA_FREE = "@$root\free.txt"
    Put "$pl\tools\Convert-Sora.ps1" $conv0.Replace('exit 0', "[IO.File]::WriteAllText('$($root.Replace("'", "''"))\free.txt', '$($pl.Replace("'", "''"))=20;$($gmod.Replace("'", "''"))=0.01'); exit 0")
    $r = Run-Ps $setup @(); $env:GMODSORA_FREE = $null
    Check 'step3_full: too little space is said before the first change' ($r.Code -eq 2 -and $r.Out -match 'too little free space' -and [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt") -ceq $was)
    Put "$pl\tools\Convert-Sora.ps1" $conv0
    Put "$g\gmodhearts-new\own.txt" 'mine'; $r = Run-Ps $setup @()
    Check 'step3_own: a folder of that name that is not ours stays' ($r.Code -eq 2 -and (Test-Path "$g\gmodhearts-new\own.txt"))
    Remove-Item "$g\gmodhearts-new" -Recurse; Put "$g\gmodhearts-new\gmodhearts-build.txt"; Put "$g\gmodhearts-new\old.lua"
    Put "$pl\addon\kh2sora\addon.json" '{"v":9}'; $fs = [IO.File]::Open("$dst\addon.json", 'Open', 'Read', 'Read')
    $r = Run-Ps $setup @(); $fs.Close()
    Check 'step3_locked: a file another program holds open is found before the first change' ($r.Code -eq 2 -and $r.Out -match 'The installed addon was not changed' -and $r.Out.Contains("$dst\addon.json") -and $r.Out -match 'start Setup again' -and $r.Out -notmatch 'partly' -and
        [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt") -ceq $was -and (Test-Path "$dst\models\kh2sora\sora_body.mdl") -and -not (Test-Path "$dst\lua\kh2sora\step3.lua") -and -not (Test-Path "$g\gmodhearts-new"))
    # held from the start and let go 1.5 s after Setup has its copy ready (as by a virus scanner): Setup waits for it
    $go = "$root\held.txt"
    $hold = Start-Process -WindowStyle Hidden -PassThru powershell -ArgumentList '-NoProfile', '-Command', "`"`$f = [IO.File]::Open('$($dst.Replace("'", "''"))\addon.json', 'Open', 'Read', 'Read'); [IO.File]::WriteAllText('$($go.Replace("'", "''"))', 'x'); `$n = 0; while (-not (Test-Path -LiteralPath '$($g.Replace("'", "''"))\gmodhearts-new\addon.json') -and `$n++ -lt 1200) { Start-Sleep -Milliseconds 50 }; Start-Sleep -Milliseconds 1500; `$f.Close()`""
    for ($n = 0; $n -lt 200 -and -not (Test-Path $go); $n++) { Start-Sleep -Milliseconds 50 }
    Check 'step3_wait: the test holds the file' ((Test-Path $go) -and -not $hold.HasExited)
    $r = Run-Ps $setup @()
    Check 'step3_again: the next run finishes, nothing is left over' ($r.Code -eq 0 -and [IO.File]::ReadAllText("$dst\addon.json") -eq '{"v":9}' -and (Test-Path "$dst\lua\kh2sora\step3.lua") -and -not (Test-Path "$g\gmodhearts-new"))
    if (-not $hold.HasExited) { $null = $hold.WaitForExit(20000) }
    # held after the first change (here: a file of the older version, which is only deleted)
    Put "$pl\addon\kh2sora\lua\kh2sora\step3b.lua" 'v1'; $r = Run-Ps $setup @(); Remove-Item "$pl\addon\kh2sora\lua\kh2sora\step3b.lua"
    $fs = [IO.File]::Open("$dst\lua\kh2sora\step3b.lua", 'Open', 'Read', 'Read'); $r = Run-Ps $setup @(); $fs.Close()
    Check 'step3_partly: says that the next Setup repairs it' ($r.Code -eq 1 -and $r.Out -match 'partly' -and $r.Out -match 'start Setup again'); $r = Run-Ps $setup @()
    Check 'step3_partly: and it does' ($r.Code -eq 0 -and -not (Test-Path "$dst\lua\kh2sora\step3b.lua"))

    # everything at once: brackets and other letters in both paths, a read-only file, Setup started twice, then a junction
    $all = "$root\Spiele [v1] " + [char]0xC4 + [char]0xDF + [char]0x30BD; $gm3 = "$all\Garry's [Mod]\GarrysMod"; New-Gmod $gm3
    & robocopy $pl "$all\GMODHearts" /E /XD build locks your-files-kept /NJH /NJS /NFL /NDL | Out-Null
    $two = @(1, 2 | ForEach-Object { Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$all\GMODHearts\tools\Setup.ps1`" -KH2 `"$kh2`" -GMod `"$gm3`"" }); $two | ForEach-Object { [void]$_.Handle; $_.WaitForExit() }
    $a3 = "$gm3\garrysmod\addons\kh2sora"
    $r = @{ Out = "exit codes $(($two | ForEach-Object ExitCode) -join ' ')" }
    Check 'all_twice: one Setup works, the other says no' (((@($two | ForEach-Object ExitCode) | Sort-Object) -join ' ') -eq '0 2' -and (Test-Path -LiteralPath "$a3\addon.json"))
    [IO.File]::SetAttributes("$a3\addon.json", 'ReadOnly'); Put "$all\GMODHearts\addon\kh2sora\addon.json" '{"v":10}'
    $r = Run-Ps "$all\GMODHearts\tools\Setup.ps1" @('-KH2', $kh2, '-GMod', $gm3)
    Check 'all_readonly: replaced' ($r.Code -eq 0 -and [IO.File]::ReadAllText("$a3\addon.json") -eq '{"v":10}')
    [IO.Directory]::Move("$a3\lua", "$all\lua away"); & cmd /c mklink /J "$a3\lua" "$all\lua away" | Out-Null
    $r = Run-Ps "$all\GMODHearts\tools\Setup.ps1" @('-KH2', $kh2, '-GMod', $gm3)
    Check 'all_junction: refused, nothing behind it changed' ($r.Code -eq 2 -and $r.Out -match 'link' -and (Test-Path -LiteralPath "$all\lua away\autorun\kh2sora_init.lua"))
    & cmd /c rmdir "$a3\lua"

    # the controller file: lua\bin is made, an older one of ours is updated, someone else's file is never touched
    $pad = "$gmod\garrysmod\lua\bin\gmcl_kh2pad_win64.dll"
    Check 'no controller file in the kit: nothing is made' (-not (Test-Path "$gmod\garrysmod\lua\bin"))
    Put "$pl\kit\gmod\gmcl_kh2pad_win64.dll" "MZ kh2pad 1 SDL new"
    $r = Run-Ps $setup @('-WhatIf')
    Check 'pad_whatif' ($r.Code -eq 0 -and $r.Out.Contains($pad) -and -not (Test-Path $pad))
    $r = Run-Ps $setup @()
    Check 'pad_installed, folder made, said and logged' ($r.Code -eq 0 -and [IO.File]::ReadAllText($pad) -match 'new' -and $r.Out.Contains("installed: $pad") -and [IO.File]::ReadAllText("$pl\build\setup.log").Contains("wrote $pad"))
    Check 'pad_32bit: one line says what to do' (@($r.Out -split "`n" | Where-Object { $_ -match 'x86-64' }).Count -eq 1)
    Put "$gmod\gmod_win64.exe"; Put $pad 'MZ kh2pad 1 SDL old'
    $r = Run-Ps $setup @()
    Check 'pad_update of our older file' ($r.Code -eq 0 -and [IO.File]::ReadAllText($pad) -match 'new' -and $r.Out -notmatch 'x86-64')
    $r = Run-Ps $setup @()
    Check 'pad_same file is left alone' ($r.Code -eq 0 -and $r.Out -match 'already there' -and -not [IO.File]::ReadAllText("$pl\build\setup.log").Contains("wrote $pad"))
    Put $pad 'MZ somebody else'
    $r = Run-Ps $setup @()
    Check 'pad_foreign file is never overwritten' ($r.Code -eq 0 -and [IO.File]::ReadAllText($pad) -eq 'MZ somebody else' -and $r.Out -match 'not from GMODHearts' -and $r.Out -match 'Setup done')
    Remove-Item $pad; Put "$root\padlink\x.txt"; & cmd /c rmdir "$gmod\garrysmod\lua\bin"; & cmd /c mklink /J "$gmod\garrysmod\lua\bin" "$root\padlink" | Out-Null
    $r = Run-Ps $setup @()
    Check 'pad_linked folder is not written through' ($r.Code -eq 0 -and -not (Test-Path "$root\padlink\gmcl_kh2pad_win64.dll") -and $r.Out -match 'Setup done')
    & cmd /c rmdir "$gmod\garrysmod\lua\bin"

    # -NoMusic: another build, without the music; the same option again has nothing to do
    $was = [IO.File]::ReadAllText("$pl\tools\music.txt"); Remove-Item "$pl\tools\calls.txt" -ErrorAction SilentlyContinue
    $r = Run-Ps $setup @('-NoMusic')
    Check 'NoMusic builds again without the music' ($r.Code -eq 0 -and $was -eq 'music=' -and [IO.File]::ReadAllText("$pl\tools\music.txt") -eq 'music=none' -and $r.Out -match 'left out \(-NoMusic\)')
    $r = Run-Ps $setup @('-NoMusic')
    Check 'NoMusic a second time: already built' ($r.Code -eq 0 -and $r.Out -match 'already built')

    # the developer checkout: only a games copy, and -Work must be said
    if (-not (Test-Path -LiteralPath "$repo\docs\RESUME.md")) { Write-Host 'SKIP: developer checkout cases (a public copy)' } else {
    $r = Run-Ps "$repo\tools\Setup.ps1" @('-WhatIf', '-KH2', $kh2, '-GMod', $gmod, '-Work', "$root\w", '-Kit', "$pl\kit")
    Check 'dev_checkout_refuses_real' ($r.Code -eq 2 -and $r.Out -match 'games copy' -and -not (Test-Path "$root\w"))
    $r = Run-Ps "$repo\tools\Convert-Sora.ps1" @('-GMod', $gmod)
    Check 'Convert-Sora -GMod refuses it too' ($r.Code -eq 2 -and $r.Out -match 'games copy')
    $r = Run-Ps "$repo\tools\Convert-Sora.ps1" @()
    Check 'Convert-Sora needs -N or -GMod' ($r.Code -eq 2 -and $r.Out -match '-N')
    $r = Run-Ps "$repo\tools\Convert-Sora.ps1" @('-N', '1', '-GMod', $gmod)
    Check 'Convert-Sora: not both' ($r.Code -eq 2 -and $r.Out -match '-N')
    $env:GMODSORA_GAMES = "$root\games"; New-Gmod "$root\games\g1"
    $r = Run-Ps "$repo\tools\Setup.ps1" @('-WhatIf', '-KH2', $kh2, '-GMod', "$root\games\g1", '-Kit', "$pl\kit")
    Check 'dev_checkout needs -Work' ($r.Code -eq 2 -and $r.Out -match '-Work')
    $r = Run-Ps "$repo\tools\Setup.ps1" @('-WhatIf', '-KH2', $kh2, '-GMod', "$root\games\g1", '-Work', "$root\w", '-Kit', "$pl\kit")
    Check 'dev_checkout takes a games copy' ($r.Code -eq 0 -and $r.Out.Contains("$root\games\g1\garrysmod\addons\kh2sora"))
    }
} finally {
    foreach ($l in "$root\other drive\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\kh2sora\lua\dev", "$root\other drive\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\kh2sora\materials") { if (Test-Path -LiteralPath $l) { if ((Get-Item -LiteralPath $l -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { & cmd /c rmdir $l } } }
    foreach ($v in $saved.Keys) { [Environment]::SetEnvironmentVariable($v, $saved[$v]) }
    $j = "$root\other drive\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\kh2sora"
    if ((Test-Path -LiteralPath $j) -and ((Get-Item -LiteralPath $j -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { & cmd /c rmdir $j }
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 } else { Write-Host 'all passed'; exit 0 }
