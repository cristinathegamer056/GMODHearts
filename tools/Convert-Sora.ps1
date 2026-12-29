# Convert the KH2 bake into GMod models + materials (plan Task 7): builder\gmod\compile.py with the kit's python.
#   Convert-Sora.ps1 -N <copy> [-Bake build\kh2] [-Out <worktree>\addon\kh2sora] [-Work build\gmod]
#                    [-Kh2Mot <sora_kh2mot.skkm>] [-KH2 <KH2 install>] [-Kit kit] [-Scale <units per KH cm>] [-NoCompile] [-NoPhys] [-Ps2SfxStereo]
# KH2's own constraint poses (guard plan task 2 / 2c: guard, reflect, airflinch_f / _b, a330 ...): without -Kh2Mot the file is
# build\kh2mot\sora_kh2mot.skkm, (re)made first when missing or older than its inputs: the kit's
# tools\kh2mot\kh2mot.exe (copied to build\kh2mot\tool, the kit is only read) on the KH2 exe (the bake's build-info
# `KH2 exe:` line, else <KH2>\KINGDOM HEARTS II FINAL MIX.exe; only read) and <Bake>.work\kh2\kh2_sixth\original\obj\P_EX100.mdlx
# + .mset (builder\gmod\kh2mot.py make). An input missing: the existing file is used, or the poses are left out (warning).
# A PS2-disc bake has its own <Bake>\out\sora_kh2mot.skkm (Build-KH2, builder\gmod\conposes.py): that one is used, no exe is needed.
# -Kh2Mot <file>: that file as it is (never made). A kh2mot.exe failure stops the run.
# Physics (sora_body.phy, the death ragdoll) is built by default since s6; -NoPhys leaves it out (-Phys is accepted, a no-op).
# Sound clips (Sora's subset of gen/sounds.lua) go to <Out>\sound\kh2sora as 44100 Hz mono; -Ps2SfxStereo keeps PS2 SEs stereo
# (their file path gets the `)` prefix in gen/sounds.lua).
# Sound data needs the bake's sounds\sounds_recipe.json + kh2_sounds.kh.json (Build-KH2 keeps them): without them there is no
# gen/sounds.lua and the old clips are removed. A -NoPS2Sfx bake (build-info `PS2 sound effects: off`) gives se_present=false, voices only.
# A wav the converter cannot read stops the run with the sound key's name.
# Effects (fx plan Task 1): before the compile (fx plan Task 2: builder\gmod\fxdata.py, called by compile.py, turns the recording into
# <Out>\lua\kh2sora\gen\fx.lua + <Out>\materials\kh2sora\fx\*.vtf; no recording = one log line `fx: no fx`), builder\sorabuild\steps\fxrec.py records KH2's Keyblade effect elements
# (W_EX010.a.us 1 2 3 10, 00effect.bar system 11 12 13) with the kit's tools\fxrec_boot\fxrec_boot.exe into <Bake>\fx\kh2_fx.bin + .json
# + all of P_EX100.a.us (Drive, abilities), the six Drive form sets P_EX100_{BTLF,MAGF,ULTF,TRIF,KH1F,HTLF}.a.us and the spells
# magic\<SPELL>_<1..3>.mag (ids: steps\fxrec.py KEEP); fxdata packs them into <Out>\data_static\kh2sora\fx\{drive,valor,wisdom,final,
# master,limit,anti,ground,air,magic}.dat (builder\gmod\fxpack.py) + the index gen\fxdrive.lua. A failed recording (one WARNING line
# with the cause, e.g. a page the extract lacks: run Build-KH2) keeps the bake's earlier kh2_fx.bin;
# one in which only a Keyblade's or a boss's own file failed (one WARNING each) replaces it: those effects are then missing, all others are there
# (the KH2 install and the extract <Bake>.work\kh2 are only read). Needs the PC exe (the bake's `KH2 exe:` line). A PS2 bake (`source: PS2`)
# needs none: builder\gmod\ppprec.py plays the disc's own effect files into the same two files. -NoFx leaves the step out. Same heavy lock.
# Uses the copy's studiomdl.exe with -game games\g<N>\garrysmod (never the real install), takes the heavy lock.
# Output (derived from the user's KH2: gitignored): <Out>\models\kh2sora\*.mdl..., <Out>\materials\models\kh2sora\*.
# Drive forms (drive task 2): a bake with out\forms\valor_*.bin (Build-KH2 step form_valor) also gives valor_body / valor_fingers /
# valor_hair / valor_coat.mdl + gen\valor_{combat,rootmotion,scalekeys}.lua + gen\forms.lua (log `convert: forms: valor seq <n>`);
# without it `convert: forms: none in the bake` (base only, stale valor_* outputs removed). Nothing to pass: compile.py finds them.
# Magic (magic task 4): a bake with params\magi.json also gives gen\magic.lua (log `kh2sora: MAGIC gen spells=4 motions=11 magi=6`) and
# the 11 cast sequences m056..m067 in sora_body.mdl; without it `MAGIC gen: no params/magi.json` and no gen\magic.lua.
# Keyblades (keyblades plan): gen\keyblades.lua (stats), gen\kbtrail.lua (trails), the shared models models\kh2sora\kb\* and each
# blade's own sounds (sound\kh2sora\kb\se<bank>\*.wav, MS-ADPCM, + gen\kbsounds.lua); -NoKbSounds leaves the sounds out.
# -GMod <install> instead of -N (release task 3, tools\Setup.ps1): a player's own Garry's Mod: its studiomdl, -Out defaults
# to its garrysmod\addons\kh2sora, kh2mot goes to <Work>\kh2mot. In a developer checkout only a games copy is accepted.
# The recorder's shell is the kit's busybox (players have no Git bash).
# Exit: 0 done, 1 failed or lock busy, 2 bad input.
# -HeldBy <name>: the caller holds the heavy lock under this name for several builds at once (our notes, heavy jobs): it is checked, not taken or given back
param([int]$N, [string]$GMod = '', [string]$Bake = '', [string]$Out = '', [string]$Work = '',
      [string]$Kit = '', [double]$Scale = 0, [switch]$NoCompile, [switch]$Phys, [switch]$NoPhys, [string]$Kh2Mot = '', [switch]$Ps2SfxStereo,
      [string]$KH2 = '', [switch]$NoFx, [switch]$NoKbSounds, [string]$HeldBy = '')
. "$PSScriptRoot\Common.ps1"
if (-not $Kit) { $Kit = $DefaultKit }
if (-not $KH2) { $KH2 = $DefaultKH2 }
if ($PSBoundParameters.ContainsKey('N') -eq [bool]$GMod) { Write-Output 'Convert-Sora: give -N <copy> or -GMod <install> (one of them)'; exit 2 }
if ($GMod) {
    $GMod = Get-FullPath $GMod
    $no = Get-GModRefusal $GMod
    if ($no) { Write-Output "Convert-Sora: $no"; exit 2 }
    if (-not $Out) { $Out = Join-Path $GMod 'garrysmod\addons\kh2sora' }
}

if (-not $Bake) { $Bake = Join-Path $Root 'build\kh2' }
if (-not $Out) { $Out = Join-Path $Repo 'addon\kh2sora' }
if (-not $Work) { $Work = Join-Path $Root 'build\gmod' }
# both are written: never inside the user's real GMod install
Assert-NotRealUserPath $Out
Assert-NotRealUserPath $Work
$game = Join-Path $(if ($GMod) { $GMod } else { Get-CopyDir $N }) 'garrysmod'
$py = Join-Path $Kit 'python\python.exe'
foreach ($p in @($py, (Join-Path $Bake 'skel.txt'), (Join-Path $Bake 'out\sora_model.bin'), (Join-Path $game 'gameinfo.txt'))) {
    if (-not (Test-Path -LiteralPath $p)) { Write-Output "Convert-Sora: missing $p"; exit 1 }
}

# python -I leaves the current folder off sys.path: put the repo root on it, then run the module
$boot = "import sys, runpy; sys.path.insert(0, sys.argv.pop(1)); sys.dont_write_bytecode = True; runpy.run_module('builder.gmod.compile', run_name='__main__')"
$pyArgs = @('-I', '-c', $boot, $Repo, '--bake', $Bake, '--game', $game, '--out', $Out, '--work', $Work)
if ($GMod -and -not (Test-Path -LiteralPath (Join-Path $GMod 'bin\win64\studiomdl.exe'))) { $pyArgs += @('--bin', (Join-Path $GMod 'bin')) }
if ($Scale -gt 0) { $pyArgs += @('--scale', $Scale.ToString([Globalization.CultureInfo]::InvariantCulture)) }
$motArgs = $null
$discMot = Join-Path $Bake 'out\sora_kh2mot.skkm'   # a PS2-disc bake has the poses in it (builder\gmod\conposes.py)
if (-not $Kh2Mot -and (Test-Path -LiteralPath $discMot) -and
    (Select-String -LiteralPath (Join-Path $Bake 'build-info.txt') -Pattern '^source: PS2' -Quiet -ErrorAction SilentlyContinue)) { $Kh2Mot = $discMot }
if (-not $Kh2Mot) {
    $motRoot = if ($GMod) { $Work } else { Join-Path $Root 'build' }
    $Kh2Mot = Join-Path $motRoot 'kh2mot\sora_kh2mot.skkm'
    $tool = Join-Path $Kit 'tools\kh2mot\kh2mot.exe'
    $kexe = $null
    $info = Join-Path $Bake 'build-info.txt'
    if (Test-Path -LiteralPath $info) {
        $m = Select-String -LiteralPath $info -Pattern '^KH2 exe: (.+)$' | Select-Object -First 1
        if ($m) { $kexe = $m.Matches[0].Groups[1].Value.Trim() }
    }
    if (-not $kexe) { $kexe = Join-Path "$KH2\." 'KINGDOM HEARTS II FINAL MIX.exe' }   # a PS2 bake has no PC exe of its own
    $obj = Join-Path "$Bake.work" 'kh2\kh2_sixth\original\obj'
    $motIn = @($tool, $kexe, (Join-Path $obj 'P_EX100.mdlx'), (Join-Path $obj 'P_EX100.mset'))
    $miss = @($motIn | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) })
    if ($miss.Count -gt 0) {
        $then = if (Test-Path -LiteralPath $Kh2Mot) { 'using the existing file' } else { "KH2's constraint poses are left out" }
        Write-Output "Convert-Sora: kh2mot: cannot check $Kh2Mot (missing $($miss -join ', ')): $then"
    } else {
        # written only under build\ (never the kit, the KH2 install or the real GMod)
        if (-not (Test-UnderPath $Kh2Mot $motRoot)) { Write-Output "Convert-Sora: kh2mot: $Kh2Mot not under build\"; exit 1 }
        $motBoot = "import sys, runpy; sys.path.insert(0, sys.argv.pop(1)); sys.dont_write_bytecode = True; runpy.run_module('builder.gmod.kh2mot', run_name='__main__')"
        $motArgs = @('-I', '-c', $motBoot, $Repo, '--tool', $motIn[0], '--kh2exe', $motIn[1], '--mdlx', $motIn[2], '--mset', $motIn[3], '--out', $Kh2Mot)
    }
}
if ($NoCompile) { $pyArgs += '--no-compile' }
if ($NoKbSounds) { $pyArgs += '--no-kb-sounds' }
if ($Ps2SfxStereo) { $pyArgs += '--ps2-sfx-stereo' }
if ($Phys -and $NoPhys) { Write-Output 'Convert-Sora: -Phys and -NoPhys together'; exit 1 }
if ($NoPhys) { $pyArgs += '--no-phys' } else { $pyArgs += '--phys' }   # ragdoll collision model for sora_body (sora_body.phy)

if ($HeldBy) { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Check -Owner $HeldBy } else { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Take -Owner convert-sora }
if ($LASTEXITCODE -ne 0) { Write-Output 'Convert-Sora: heavy lock busy'; exit 1 }
try {
    $rc = 0
    if ($motArgs) {
        & $py @motArgs
        if ($LASTEXITCODE -ne 0) { $rc = $LASTEXITCODE; Write-Output 'Convert-Sora: kh2mot failed' }
    }
    if ($rc -eq 0 -and -not $NoFx) {   # before the compile: builder\gmod\fxdata.py (inside compile.py) reads <Bake>\fx\kh2_fx.bin
        $fxExe = ''
        $info = Join-Path $Bake 'build-info.txt'
        if (Test-Path -LiteralPath $info) {
            $m = Select-String -LiteralPath $info -Pattern '^KH2 exe: (.+)$' | Select-Object -First 1
            if ($m -and -not (Select-String -LiteralPath $info -Pattern '^source: PS2' -Quiet)) { $fxExe = $m.Matches[0].Groups[1].Value.Trim() }
        }
        $fxOut = Join-Path $Bake 'fx'
        Assert-NotRealUserPath $fxOut
        $fxArgs = @('-I', (Join-Path $Repo 'builder\sorabuild\steps\fxrec.py'), '--kit', $Kit, '--kh2', (Join-Path "$Bake.work" 'kh2'), '--out', $fxOut)
        if (Select-String -LiteralPath $info -Pattern '^source: PS2' -Quiet -ErrorAction SilentlyContinue) { $fxArgs += '--ps2' }
        if ($fxExe) { $fxArgs += @('--exe', $fxExe) }   # (PS 5.1 drops an empty argument)
        $sh = @((Join-Path $Kit 'busybox\sh.exe'), (Join-Path $env:ProgramFiles 'Git\bin\bash.exe')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($sh) { $fxArgs += @('--bash', $sh) }
        & $py @fxArgs
        if ($LASTEXITCODE -ne 0) { Write-Output 'Convert-Sora: fxrec failed (effects are optional, the convert goes on)' }
    }
    if ($rc -eq 0) {
        if (Test-Path -LiteralPath $Kh2Mot) { $pyArgs += @('--kh2mot', $Kh2Mot) }
        & $py @pyArgs
        $rc = $LASTEXITCODE
    }
} finally {
    if (-not $HeldBy) { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Release -Owner convert-sora | Out-Null }
}
if ($rc -ne 0) { Write-Output "Convert-Sora: failed (exit $rc)"; exit 1 }
Write-Output "Convert-Sora: done -> $Out"
exit 0
