# Build Sora's KH2 data from the user's own KINGDOM HEARTS II FINAL MIX install (plan Task 6) or PS2 disc (PS2 plan Task 7).
#   Build-KH2.ps1 [-KH2 <KH2 install>] [-Out build\kh2] [-Kit kit] [-Work <Out>.work]
#   Build-KH2.ps1 -PS2Iso <SLPM-66675 v1.01 iso> [-VerifyIso] [-NoPS2Sfx] [-FacesFrom <PC install> | none] [-Out build\kh2-ps2] [-Kit ..] [-Work ..]
# PS2 (-PS2Iso; giving -KH2 too is an error): builder\ps2\ident.py checks the disc (SYSTEM.CNF, SLPM_666.75 + KH2.IDX
# sha1; -VerifyIso = whole-ISO sha1 too), then under the lock builder\ps2\unpack.py extracts the files of
# builder\sorabuild\kit\kh2_files_ps2.json into <Work>\kh2 (marker <Work>\done\_ps2unpack = sha256 of that list + the
# KH2.IDX sha1; skipped when equal) and sorabuild runs with config source = ps2 (no kh2img / kh2exe: no step may need
# the PC exe). The PS2 build renders its sound effects from the disc's SEB banks by default (decision 0005: the proof
# against PCSX2 recordings and the user's ear OK, s6); -NoPS2Sfx leaves them out (sounds\se is not written). -PS2Sfx is
# still accepted (the default now). A PC build is unchanged (its sound effects come from the PC SCDs).
# -FacesFrom (user 2026-12-22): Sora's HP-gauge portraits (his, the forms', Roxas', the world costumes') in HD from the player's OWN KH2 for the PC, when this
# computer has one: not given = looked for as Setup does (Common.ps1 Find-Kh2), none = the disc's. Only those 36 pictures are read (builder\hud\
# picklooks.py --faces -> <Work>\pcfaces). Not there, unreadable or another version: the disc's pictures, one plain `portraits:` line, no failure.
# Both: builder\ps2\worksrc.py refuses a <Work> made from the other source (exit 2); build-info.txt starts with
# `source: PC <store> <exe sha1>` / `source: PS2 SLPM-66675 VER 1.01 <KH2.IDX sha1>`.
# Writes (all derived from the user's KH2: never commit them; build\ is gitignored):
#   <Out>\out\sora_model.bin, sora_pose.bin, sora_motion.bin, sora_hits.bin   (kit sorabake / partybake via builder\sorabuild)
#   <Out>\out\sora_bodyvol.json   (step gmod_bodyvol: body attack shapes + body-mset hit windows, ground abilities stage B)
#   <Out>\out\forms\valor_{model,pose,motion,hits_r,hits_l}.bin              (step form_valor: Valor Form, drive task 1)
#   <Out>\out\forms\master_{model,pose,motion,hits_r,hits_l}.bin             (step form_master: Master Form, master task 2)
#   <Out>\out\forms\wisdom_{model,pose,motion}.bin, params\body_wisdom.json (step form_wisdom: Wisdom Form, wisdom task 1; built last,
#   <Out>\out\forms\limit_{model,pose,motion,hits}.bin, params\body_limit.json (step form_limit: Limit Form, limit task 1; the same rule:
#   <Out>\out\forms\final_{model,pose,motion,hits_r,hits_l}.bin, params\body_final.json (step form_final: Final Form, final task 1; the same rule:
#                                                                              a failure = one WARNING, the rest of the build stands)
#   <Out>\out\forms\anti_{model,pose,motion}.bin, anti_bodyvol.json, params\body_anti.json (step form_anti: Anti Form, anti task 1b; the same rule)
#   <Out>\out\boss\<b>\{<b>.json,ai.bdx,model.bin,skel.txt,motion.bin,pose.bin[,motion_2.bin,pose_2.bin][,capture_pose.bin][,ally_*][,kin_*]} (step boss_<b>: a boss of
#                                                                              builder\boss\roster.py; built after the forms: a failure = one
#                                                                              `WARNING boss <b>: ...` line, costs only him). Heartless and Nobodies
#                                                                              too (step mob_<b>, `WARNING enemy <b>: ...`)
#   <Out>\out\floating_pose.bin                                                (step floating: KH2's Game Over motion, D-BOSS-89; a failure = one WARNING)
#   <Out>\out\board\*                                                           (step board: KH2's skateboard, builder\deck; a failure = one WARNING)
#   <Out>\out\gestures\*                                                        (step gestures: KH2's cutscene motions, builder\gesture; a failure = one WARNING)
#   <Out>\out\leap_pose.bin                                                    (step leap: Sora's two motions onto the tram; only with Tram Common open; a failure = one WARNING)
#   <Out>\sounds\se\..\*.wav, <Out>\sounds\voice\..\*.wav                    (the sound recipe's SE + battle voice wavs)
#   <Out>\params\*.json                                                       (builder\kh2params: KH2 tables + body_<form>; magi.json: builder\magibake.py)
#   <Out>\skel.txt                                                            (sorabake skel P_EX100)
#   <Out>\hud\hud.json, hud\sheets\*.png                                        (builder\hud\hudbake.py: KH2's HUD art; a PS2 build: the disc's own)
#   <Out>\arena\arena.json, arena\*.png                                       (builder\arena\glassbake.py: the glass platform under Roxas, Axel's room; optional)
#   <Out>\wall\wall.json, tt20wall.dat, wall\*.png                            (builder\arena\wallfx.py: the wall of fire round Data Axel's ring; optional)
#   <Out>\town\<area>\{ground,picture}.json, town\pics\*                   (builder\town\bake.py: Twilight Town's areas; each optional)
#   <Out>\hud\looks.json, hud\looks\*.png                                      (the same: the other command menu looks; each optional)
#   <Out>\music\music.json, music\<nnn>_{i,l}.ogg                             (builder\music\musicbake.py: KH2 field / battle music; a disc's songs are played by builder\music\ps2music.py)
#   <Out>\out\outfits\{nm,xm,tr,wi}_<body>_model.bin, kb_{nm,tr,wi}_model.bin   (Sora's world costumes, builder\costume; each optional)
#   <Out>\build-info.txt                                                      (KH2 store, exe sha1, builder commit, date)
# Music (music plan task 1): -Music all (default: 13 worlds and the Mysterious Tower, and every other song, ~194 MB; a disc ~132) | tt | tt,hb,.. | none; names in
# builder\music\kh2_music.json. Optional: a missing track = one `music:` line, the build stands.
# Order: check every input first (nothing is written when one is wrong), take tools\HeavyLock.ps1, build into <Out>.tmp,
# check the outputs, then swap <Out>.tmp in for <Out>. On any failure <Out> stays as it was and <Out>.tmp is removed.
# <Work> (default <Out>.work) keeps sorabuild's work tree (KH2 extract, bakes, logs) so a rerun skips finished steps.
# Exit: 0 built, 1 build failed or lock busy, 2 bad input (KH2 not found / unsupported KH2 exe / PS2 ISO not found /
# unsupported PS2 disc / kit missing / bad -Out / a work tree of the other source).
[CmdletBinding()]   # an unknown switch is an error (not a stray $args that leaves a full PC build running)
# -HeldBy <name>: the caller holds the heavy lock under this name for several builds at once (our notes, heavy jobs): it is checked, not taken or given back
param([string]$KH2 = '', [string]$PS2Iso = '', [switch]$VerifyIso, [switch]$PS2Sfx, [switch]$NoPS2Sfx, [string]$FacesFrom = '',
      [string]$Out = '', [string]$Kit = '', [string]$Work = '', [string]$Music = 'all', [string]$HeldBy = '')
. "$PSScriptRoot\Common.ps1"
if (-not $Kit) { $Kit = $DefaultKit }

function Stop-Input([string]$Msg) { Write-Output "Build-KH2: $Msg"; exit 2 }

$Accepted = $Kh2Accepted; $ImageDir = $Kh2ImageDir; $ExeName = $Kh2Exe   # Common.ps1
# sorabuild steps (+ their deps) that make the files above; builder\tests\test_tree.py checks they exist
$Steps    = @('sora_model', 'sora_mp', 'sora_hits', 'sounds_build', 'gmod_skel', 'gmod_bodyvol', 'form_valor', 'form_master')
$Params   = @('sstm', 'prty', 'fmab', 'cmd', 'item', 'atkp', 'fmlv', 'lvup', 'plrp', 'bons', 'btlv', 'limt', 'sumn', 'magc', 'body_sora', 'body_valor', 'body_master')
$Bins     = @('sora_model.bin', 'sora_pose.bin', 'sora_motion.bin', 'sora_hits.bin', 'sora_bodyvol.json')
# GMODHearts drive task 1: Valor Form (step form_valor: P_EX100_BTLF body + two Keyblade chains) -> <Out>\out\forms\valor_<k>.bin
# GMODHearts master task 2: Master Form (step form_master: P_EX100_TRIF body + two Keyblade chains), the same five files
$FormBins = @('valor_model.bin', 'valor_pose.bin', 'valor_motion.bin', 'valor_hits_r.bin', 'valor_hits_l.bin',
              'master_model.bin', 'master_pose.bin', 'master_motion.bin', 'master_hits_r.bin', 'master_hits_l.bin')
# GMODHearts wisdom / limit / final task 1: forms built after everything above (step form_<f>, params body_<f>,
# forms\<f>_<k>.bin). Each one's failure costs only that form: a WARNING line, and none of its files are in <Out>.
# $OptKinds[f] = the form's files, .bin unless the kind has its own ending (Wisdom has no hit file, Anti's is a .json)
$OptForms = @('wisdom', 'limit', 'final', 'anti', 'roxas')   # roxas = a skin, not a form: only his mesh, no params (Roxas skin task 1)
$OptKinds = @{ 'wisdom' = 'model', 'pose', 'motion'; 'limit' = 'model', 'pose', 'motion', 'hits'; 'final' = 'model', 'pose', 'motion', 'hits_r', 'hits_l';
               'anti' = 'model', 'pose', 'motion', 'bodyvol.json'; 'roxas' = @('model', 'pose') }
function Get-OptFile($f, $k) { if ($k -like '*.*') { "${f}_$k" } else { "${f}_$k.bin" } }
# plan 3 (Organization XIII bosses): bosses built after the forms (step boss_<b>, builder\boss\bossbake.py + sorabake) -> out\boss\<b>\;
# each one's failure costs only that boss: one WARNING line, none of its files in <Out>. The names = builder\boss\roster.py names(); it also says
# which files each of them has: --files = he needs them all, Axel also his capture motions on Sora's skeleton (without them nobody could beat him);
# --extras = Roxas' capture motions (plan 4 Task 7), his weapons as models of their own (D-BOSS-55): none = a WARNING, the boss is kept
$Bosses    = @('roxas', 'axel', 'sephiroth', 'saix', 'xaldin', 'xigbar', 'larxene')
# Heartless and Nobodies (builder\boss\mobs.py = roster.py MOBS), made the same way (step mob_<b>): no bosses, no fight of theirs is offered. One that fails costs only itself
$Mobs      = @('shadow', 'dusk', 'soldier', 'neoshadow', 'largebody', 'hookbat', 'knocker', 'thruster', 'knight', 'creeper', 'samurai', 'dancer')
# D-BOSS-89: small extras, a step each (its file: out\<step>_pose.bin): a failure is one WARNING line and costs only itself
$OptSteps  = @('floating')
# Sora's world costumes (costumes plan; builder\costume\roster.py KEYS / WORLDS): a step each, costume_<key> and costume_kb_<world>, files
# out\outfits\<key>_<body>_model.bin, kb_<world>_model.bin; costume_voice_<key>, out\outfits\voice_<key>.json + _<n>.wav. A failure = one WARNING line, that costume (those Keyblades' colours) missing, the rest built
$Costumes  = @('nm', 'xm', 'tr', 'wi')
$CostumeKb = @('nm', 'tr', 'wi')
$CostumeVoice = @('wi')
$CostumeName = @{ 'nm' = 'Halloween Town'; 'xm' = 'Christmas Town'; 'tr' = 'Space Paranoids'; 'wi' = 'Timeless River' }
$CostumeKbName = @{ 'nm' = 'the Keyblades of Halloween Town and Christmas Town'; 'tr' = 'the Keyblades of Space Paranoids'; 'wi' = 'the Keyblades of Timeless River' }
$SkelBones = 228   # Sora's body skeleton, bones in P_EX100.mdlx (DATA kh2_sixth/original/obj/P_EX100.mdlx, measured Task 6)

# ---------------------------------------------------------------- 1. inputs (nothing written before these pass)
if ($PSBoundParameters.ContainsKey('KH2') -and $PSBoundParameters.ContainsKey('PS2Iso')) { Stop-Input 'give -KH2 or -PS2Iso, not both' }
if ($PS2Sfx -and -not $PS2Iso) { Stop-Input '-PS2Sfx needs -PS2Iso' }
if ($NoPS2Sfx -and -not $PS2Iso) { Stop-Input '-NoPS2Sfx needs -PS2Iso' }
if ($PS2Sfx -and $NoPS2Sfx) { Stop-Input 'give -PS2Sfx or -NoPS2Sfx, not both' }
if ($VerifyIso -and -not $PS2Iso) { Stop-Input '-VerifyIso needs -PS2Iso' }
if ($FacesFrom -and -not $PS2Iso) { Stop-Input '-FacesFrom needs -PS2Iso' }
$IsPs2 = [bool]$PS2Iso
if (-not $IsPs2 -and -not $KH2) { $KH2 = $DefaultKH2 }
$Ps2SfxOn = $IsPs2 -and -not $NoPS2Sfx   # decision 0005: on by default on the PS2 path
if (-not $Out) { $Out = Join-Path $Root $(if ($IsPs2) { 'build\kh2-ps2' } else { 'build\kh2' }) }
$Out = Get-FullPath $Out
if (-not $Work) { $Work = "$Out.work" }
$Work = Get-FullPath $Work
$Tmp = "$Out.tmp"
$no = Get-BuildRefusal $Out $Work   # $Out, .old, .tmp and the work tree are replaced below: only when they are ours
if ($no) { Stop-Input "bad -Out / -Work: $no Give another folder." }

$py = Join-Path $Kit 'python\python.exe'
function Test-Kit {
    foreach ($k in @($py, (Join-Path $Kit 'kit.json'), (Join-Path $Kit 'dotnet\dotnet.exe'), (Join-Path $Kit 'vgmstream\vgmstream-cli.exe'))) {
        if (-not (Test-Path -LiteralPath $k -PathType Leaf)) { Stop-Input "kit not found: $k missing (kit = $Kit)" }
    }
}
function Invoke-PyOut([string[]]$CmdArgs) {
    # runs the kit python, returns its output lines (stdout + stderr); $LASTEXITCODE is the script's exit code
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return @(& $py @CmdArgs 2>&1 | ForEach-Object { "$_" }) } finally { $ErrorActionPreference = $old }
}

if ($IsPs2) {
    if (-not (Test-Path -LiteralPath $PS2Iso -PathType Leaf)) { Stop-Input "PS2 ISO not found: $PS2Iso" }
    $PS2Iso = Get-FullPath $PS2Iso
    Test-Kit
    $Kit = Get-FullPath $Kit
    $readOnly = @($PS2Iso, $Kit) + $ReadOnlyPaths + $ProtectedPaths
} else {
    if (-not $KH2) { Stop-Input 'KH2 not found: give -KH2 <KINGDOM HEARTS HD 1.5+2.5 ReMIX folder> or -PS2Iso <iso>' }
    if (-not (Test-Path -LiteralPath $KH2 -PathType Container)) { Stop-Input "KH2 not found: $KH2 (no such folder; pass -KH2 <KINGDOM HEARTS HD 1.5+2.5 ReMIX folder>)" }
    $KH2 = Get-FullPath $KH2
    $exe = Join-Path $KH2 $ExeName
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { Stop-Input "unsupported KH2 exe: no '$ExeName' in $KH2 (needs the Steam or Epic KH2 FM install folder)" }
    $sha1 = (Get-FileHash -Algorithm SHA1 -LiteralPath $exe).Hash.ToUpperInvariant()
    if (-not $Accepted.ContainsKey($sha1)) { Stop-Input "unsupported KH2 exe: $exe (sha1 $sha1) is not the Steam or Epic KH2 FM release (modded or another version?)" }
    $store = $Accepted[$sha1]
    $img = Join-Path $KH2 $ImageDir[$store]
    if (-not (Test-Path -LiteralPath (Join-Path $img 'kh2_first.hed') -PathType Leaf)) { Stop-Input "KH2 not found: no kh2_first.hed in $img ($store install)" }

    Test-Kit
    $Kit = Get-FullPath $Kit
    $readOnly = @($KH2, $Kit) + $ReadOnlyPaths + $ProtectedPaths
}
foreach ($p in @($Out, $Work)) {
    foreach ($r in $readOnly) {
        if ((Test-UnderPath $p $r) -or (Test-UnderPath $r $p)) { Stop-Input "bad -Out / -Work: $p overlaps $r (read-only)" }
    }
    if ((Test-UnderPath $Repo $p) -or (Test-UnderPath $Root $p)) { Stop-Input "bad -Out / -Work: $p would hold the repo" }
}
if ($IsPs2) {
    # the disc identity (read-only): exit 2 = its own "PS2 ISO not found:" / "unsupported PS2 disc:" line
    $idArgs = @('-I', '-B', (Join-Path $Repo 'builder\ps2\ident.py'), $PS2Iso) + $(if ($VerifyIso) { @('--full') } else { @() })
    if ($VerifyIso) { Write-Output "Build-KH2: -VerifyIso: hashing the whole ISO (a few minutes)" }
    $idOut = Invoke-PyOut $idArgs
    $rc = $LASTEXITCODE
    $idLine = ($idOut | Where-Object { $_ -match '^(PS2 SLPM-66675 VER 1\.01 KH2\.IDX [0-9a-f]{40}|unsupported PS2 disc:|PS2 ISO not found:)' } | Select-Object -First 1)
    $okLine = '^PS2 SLPM-66675 VER 1\.01 KH2\.IDX ([0-9a-f]{40})$'
    if ($rc -ne 0 -or -not $idLine -or $idLine -notmatch $okLine) {
        if (-not $idLine) { $idLine = "unsupported PS2 disc: ident.py exit $rc ($($idOut -join ' | '))" }
        Stop-Input $idLine
    }
    $IdxSha1 = ([regex]::Match($idLine, $okLine)).Groups[1].Value
    $Source = "source: PS2 SLPM-66675 VER 1.01 $IdxSha1"
    Write-Output "Build-KH2: PS2 disc $PS2Iso (SLPM-66675 VER 1.01, KH2.IDX sha1 $IdxSha1$(if ($VerifyIso) { ', whole ISO sha1 checked' }))"
} else {
    $Source = "source: PC $store $sha1"
    Write-Output "Build-KH2: KH2 $store ($exe, sha1 $sha1), image $img"
}
if (-not $Music) { $Music = 'none' }
$musOut = Invoke-PyOut @('-I', '-B', (Join-Path $Repo 'builder\music\musicbake.py'), '--kit', $Kit, '--work', $Work, '--out', "$Tmp\music", '--music', $Music, '--check')
if ($LASTEXITCODE -ne 0) { Stop-Input "-Music: $($musOut -join ' ')" }
Write-Output "Build-KH2: out $Out (via $Tmp), work $Work, kit $Kit"

# ---------------------------------------------------------------- 2. build (heavy lock)
if ($HeldBy) { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Check -Owner $HeldBy } else { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Take -Owner kh2-build }
if ($LASTEXITCODE -ne 0) { Write-Output 'Build-KH2: heavy lock busy: not building'; exit 1 }

# the work tree's source (builder\ps2\worksrc.py): a tree made from the other source is refused, nothing else is written
$wsOut = Invoke-PyOut @('-I', '-B', (Join-Path $Repo 'builder\ps2\worksrc.py'), 'check', $Work, $Source)
$rc = $LASTEXITCODE
$wsOut | ForEach-Object { Write-Output "Build-KH2: $_" }
if ($rc -ne 0) {
    if (-not $HeldBy) { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Release -Owner kh2-build | Out-Null }
    exit 2
}

function Invoke-Logged([string]$Log, [string[]]$CmdArgs) {
    # native stderr must not become a terminating error under 'Stop' (PS 5.1): lines go to the console and the log
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $py @CmdArgs 2>&1 | ForEach-Object {
            $l = "$_"
            Write-Host $l
            [IO.File]::AppendAllText($Log, $l + "`r`n")
        }
        return $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
}

function Get-BossFiles([string]$What, [string]$Boss) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { @(& $py -I -B (Join-Path $Repo 'builder\boss\roster.py') $What $Boss 2>$null | Where-Object { $_ }) } finally { $ErrorActionPreference = $old }
}

$ok = $false
try {
    Remove-Tree $Tmp
    foreach ($d in $Tmp, (Join-Path $Work 'logs')) { [void][IO.Directory]::CreateDirectory($d) }
    Set-BuildMark $Tmp
    $log = Join-Path $Work 'logs\build-kh2.log'
    [IO.File]::AppendAllText($log, "=== Build-KH2 $(Get-Date -Format o) $(if ($IsPs2) { "PS2 $PS2Iso" } else { "KH2 $store $exe" })`r`n")
    $sbOut = Join-Path $Work 'out'
    if ($IsPs2) {
        # unpack the listed PS2 files into the PC layout; re-run when the list (its files, sources or banks) or the disc changes
        $kh2Dir = Join-Path $Work 'kh2'
        $list = Join-Path $Repo 'builder\sorabuild\kit\kh2_files_ps2.json'
        $mark = Join-Path $Work 'done\_ps2unpack'
        $tag = "$((Get-FileHash -Algorithm SHA256 -LiteralPath $list).Hash.ToLowerInvariant()) $IdxSha1"
        $have = if (Test-Path -LiteralPath $mark) { ([IO.File]::ReadAllText($mark)).Trim() } else { '' }
        if ($have -eq $tag -and (Test-Path -LiteralPath (Join-Path $kh2Dir 'ps2_banks.json'))) {
            Write-Output "Build-KH2: PS2 extract up to date ($kh2Dir), unpack skipped"
        } else {
            if (Test-Path -LiteralPath $mark) { Remove-Item -LiteralPath $mark -Force }
            Write-Output "Build-KH2: unpacking the PS2 files into $kh2Dir"
            $rc = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\ps2\unpack.py'), '--iso', $PS2Iso, '--list', $list, '--dst', $kh2Dir)
            if ($rc -ne 0) { throw "PS2 unpack failed (exit $rc), see $log" }
            New-Item -ItemType Directory -Force (Split-Path $mark) | Out-Null
            [IO.File]::WriteAllText($mark, "$tag`n")
        }
        # no kh2img / kh2exe: a PS2 build never reads the PC install (a step that needs the exe stops with its own message)
        $cfg = [ordered]@{
            kit = $Kit.Replace('\', '/'); kh2 = $kh2Dir.Replace('\', '/'); source = 'ps2'; ps2_sfx = [bool]$Ps2SfxOn
            out = $sbOut.Replace('\', '/'); work = $Work.Replace('\', '/')
            fx = 'fxrec'; sounds = 'recipe'; pose = 'emu'
        }
    } else {
        $cfg = [ordered]@{
            kit = $Kit.Replace('\', '/'); kh2img = $img.Replace('\', '/'); kh2exe = $exe.Replace('\', '/')
            out = $sbOut.Replace('\', '/'); work = $Work.Replace('\', '/')
            fx = 'fxrec'; sounds = 'recipe'; pose = 'emu'
        }
    }
    $cfgPath = Join-Path $Work 'config.gmod.json'
    [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))

    # testtools (our notes): a kit tool Update-Kit rebuilt since this work tree last built drops its steps' done markers
    # (builder\kitmark.py; record <Work>\done\_kitsrc.json), else sorabuild skipped cs_build and used the old copy
    $rc = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\kitmark.py'), $Kit, $Work)
    if ($rc -ne 0) { throw "kitmark failed (exit $rc), see $log" }

    # The bosses' and the Heartless' and Nobodies' files: an own list, never a failure (one that a mod has changed costs only him); before the sounds are read. A disc has them in its main list
    if (-not $IsPs2) { $null = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\boss\pickboss.py'), '--kit', $Kit, '--image', $img, '--work', $Work) }

    $sbpy = Join-Path $Repo 'builder\sorabuild\sorabuild.py'
    $rc = Invoke-Logged $log (@('-I', '-B', $sbpy, '--config', $cfgPath) + $Steps)
    if ($rc -ne 0) {
        if ($IsPs2 -and (Select-String -LiteralPath $log -Pattern "needs.*'?kh2exe" -Quiet)) {
            throw "sorabuild failed (exit $rc): a build step needs the PC KH2 exe, which a PS2 build does not use (PS2 config: no kh2exe); see $log"
        }
        throw "sorabuild failed (exit $rc), see $log and $Work\logs"
    }

    # builder\kh2params (our rewrite of tvllerr's params bake; contract docs\formats\kh2params-outputs.md), run as a
    # module with the repo root on sys.path (python -I leaves the current folder off it)
    $kpBoot = "import sys, runpy; sys.path.insert(0, sys.argv.pop(1)); sys.dont_write_bytecode = True; runpy.run_module('builder.kh2params', run_name='__main__')"
    $rc = Invoke-Logged $log (@('-I', '-c', $kpBoot, $Repo, '--kh2', (Join-Path $Work 'kh2'),
                                '--work', $Work, '--out', $Tmp) + $Params)
    if ($rc -ne 0) { throw "kh2params failed (exit $rc), see $log" }

    # magic task 2: the spell tuning (03system pref/magi) + the cast motions' triggers -> params\magi.json
    $rc = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\magibake.py'), '--kh2', (Join-Path $Work 'kh2'), '--out', $Tmp)
    # optional like the HUD: a failure is a WARNING and no magi.json (Convert-Sora then builds without spells)
    if ($rc -ne 0) {
        Write-Output "Build-KH2: WARNING magic bake failed (exit $rc): no spells in this build, see $log"
        Remove-Item -LiteralPath (Join-Path $Tmp 'params\magi.json') -Force -ErrorAction SilentlyContinue
    }

    $optHave = @()
    foreach ($f in $OptForms) {
        $why = ''
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, "form_$f")
        if ($rc -ne 0) { $why = "its bake failed (exit $rc)" }
        if (-not $why -and $f -ne 'roxas') {
            $rc = Invoke-Logged $log @('-I', '-c', $kpBoot, $Repo, '--kh2', (Join-Path $Work 'kh2'), '--work', $Work, '--out', $Tmp, "body_$f")
            if ($rc -ne 0) { $why = "its params failed (exit $rc)" }
        }
        foreach ($k in $OptKinds[$f]) {
            $b = Join-Path $sbOut "forms\$(Get-OptFile $f $k)"
            if (-not $why -and (-not (Test-Path -LiteralPath $b) -or (Get-Item -LiteralPath $b).Length -le 0)) { $why = "no $(Get-OptFile $f $k)" }
        }
        if ($why) {
            Write-Output "Build-KH2: WARNING form ${f}: $why; this build has no $f form, see $log"
            $pj = Join-Path $Tmp "params\body_$f.json"
            if (Test-Path -LiteralPath $pj) { Remove-Item -LiteralPath $pj -Force }
        } else { $optHave += $f }
    }

    # plan 3: the bosses, after the forms (each optional: a failure is one WARNING line and costs only that boss)
    $bossHave = @()
    $bossFiles = @{}
    foreach ($b in $Bosses + $Mobs) {
        $why = ''
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, "$(if ($Mobs -contains $b) { 'mob' } else { 'boss' })_$b")
        if ($rc -ne 0) { $why = "its bake failed (exit $rc)" }
        $bossFiles[$b] = @(Get-BossFiles '--files' $b)
        if (-not $why -and -not $bossFiles[$b].Count) { $why = 'builder\boss\roster.py names no files of his' }
        foreach ($k in $bossFiles[$b]) {
            $bf = Join-Path $sbOut "boss\$b\$k"
            if (-not $why -and (-not (Test-Path -LiteralPath $bf) -or (Get-Item -LiteralPath $bf).Length -le 0)) { $why = "no $k" }
        }
        if (-not $why) { $bossHave += $b }
        elseif ($Mobs -contains $b) { Write-Output "Build-KH2: WARNING enemy ${b}: $why; this build has no $b, see $log" }
        else { Write-Output "Build-KH2: WARNING boss ${b}: $why; this build has no $b boss, see $log" }
    }

    # KH2's sharper pictures of the PC version (builder\hd\pickhd.py, own list, never a failure; Convert puts them in: builder\gmod\hdtex.py). A disc has none
    if (-not $IsPs2) { $null = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\hd\pickhd.py'), '--kit', $Kit, '--image', $img, '--work', $Work) }

    # Sora's world costumes: first their files (on the PC all of them; the disc's bodies are in its main list: builder\costume\pickcostumes.py, own lists, never a failure), then a step each
    $null = Invoke-Logged $log (@('-I', '-B', (Join-Path $Repo 'builder\costume\pickcostumes.py'), '--work', $Work) + $(if ($IsPs2) { @('--iso', $PS2Iso) } else { @('--kit', $Kit, '--image', $img) }))
    $cosHave = @()
    foreach ($c in $Costumes) {
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, "costume_$c")
        if ($rc -eq 0) { $cosHave += "${c}_*_model.bin" } else { Write-Output "Build-KH2: WARNING costume ${c}: its bake failed (exit $rc); this build has no $($CostumeName[$c]) costume, see $log" }
    }
    foreach ($c in $CostumeKb) {
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, "costume_kb_$c")
        if ($rc -eq 0) { $cosHave += "kb_${c}_model.bin" } else { Write-Output "Build-KH2: WARNING costume kb_${c}: its bake failed (exit $rc); $($CostumeKbName[$c]) keep their normal colours, see $log" }
    }

    foreach ($c in $CostumeVoice) {
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, "costume_voice_$c")
        if ($rc -eq 0) { $cosHave += "voice_${c}*" } else { Write-Output "Build-KH2: WARNING costume voice_${c}: its clips failed (exit $rc); in $($CostumeName[$c])'s costume Sora has his normal voice, see $log" }
    }

    foreach ($s in $OptSteps) {   # D-BOSS-89
        $sf = Join-Path $sbOut "${s}_pose.bin"
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, $s)
        if ($rc -ne 0) {
            Write-Output "Build-KH2: WARNING ${s}: its bake failed (exit $rc): a beaten Sora falls as a ragdoll in this build, see $log"
            if (Test-Path -LiteralPath $sf) { Remove-Item -LiteralPath $sf -Force }   # never an older bake's
            $sr = Join-Path $sbOut "${s}_roxas_pose.bin"
            if (Test-Path -LiteralPath $sr) { Remove-Item -LiteralPath $sr -Force }
        }
    }

    # HUD bake (HUD plan H1): KH2's own HUD sheets + sequence data + label text -> <Out>\hud (hud.json, sheets\*.png);
    # Convert-Sora turns it into gen\hud.lua + materials\kh2sora\hud. A missing file = one `hud: no hud bake: ...`
    # line and no hud folder; a failure here is a WARNING, the rest of the build stands. A PS2 build uses the disc's own pictures.
    # First the other command menu looks (builder\hud\picklooks.py, own list builder\hud\kh2_looks.json): optional, never
    # fails the build; -> <Out>\hud\looks.json, hud\looks\*.png
    if ($IsPs2) {
        $null = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\hud\picklooks.py'), '--iso', $PS2Iso, '--work', $Work)
    } else {
        $null = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\hud\picklooks.py'), '--kit', $Kit, '--image', $img, '--work', $Work)
    }
    $hudArgs = @('-I', '-B', (Join-Path $Repo 'builder\hud\hudbake.py'), '--kh2', (Join-Path $Work 'kh2'),
                 '--out', (Join-Path $Tmp 'hud'), '--recipe', (Join-Path $Work 'sounds_recipe.json'))
    $faces = 'the PS2 disc'
    if ($IsPs2) {
        $hudArgs += '--ps2'
        $pc = if ($FacesFrom -eq 'none') { @{ Image = ''; Why = '-FacesFrom none' } } else {
            if (-not $FacesFrom) { $FacesFrom = if ($DefaultKH2) { $DefaultKH2 } else { (Find-Kh2).Path } }
            Get-Kh2Faces $FacesFrom
        }
        if ($pc.Image -and ((Test-UnderPath $Work $FacesFrom) -or (Test-UnderPath $Out $FacesFrom))) { $pc = @{ Image = ''; Why = 'this build is inside that folder, which is only read' } }
        if ($pc.Image) {
            $null = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\hud\picklooks.py'), '--faces', '--kit', $Kit, '--image', $pc.Image, '--work', $Work)
            $hudArgs += @('--faces', (Join-Path $Work 'pcfaces'))
            if (@(Get-ChildItem -LiteralPath (Join-Path $Work 'pcfaces') -Recurse -File -Filter '*.dds' -ErrorAction SilentlyContinue).Count) { $faces = "HD, the player's own PC copy" }
        } else { Write-Output "Build-KH2: portraits: from the PS2 disc ($($pc.Why))" }
    }
    $rc = Invoke-Logged $log $hudArgs
    if ($rc -ne 0) {
        Write-Output "Build-KH2: WARNING hud bake failed (exit $rc): no KH2 HUD in this build, see $log"
        Remove-Tree (Join-Path $Tmp 'hud')
    }

    # the bosses' arenas (builder\arena\glassbake.py): the glass platform under Roxas, Axel's room -> <Out>\arena (arena.json, *.png). Each optional
    # alone: their own file lists, one line for each that cannot be made. A PS2 build always takes the disc's own pictures (decided, 2026-12-22)
    $glass = Join-Path $Repo 'builder\arena\glassbake.py'
    if ($IsPs2) { $null = Invoke-Logged $log @('-I', '-B', $glass, '--pick', '--iso', $PS2Iso, '--work', $Work) }
    else { $null = Invoke-Logged $log @('-I', '-B', $glass, '--pick', '--kit', $Kit, '--image', $img, '--work', $Work) }
    $rc = Invoke-Logged $log (@('-I', '-B', $glass, '--kh2', (Join-Path $Work 'kh2'), '--out', (Join-Path $Tmp 'arena')) + $(if ($IsPs2) { @('--ps2') } else { @() }))
    if ($rc -ne 0) {
        Write-Output "Build-KH2: WARNING glass platform failed (exit $rc): the boss fights stay on the map, see $log"
        Remove-Tree (Join-Path $Tmp 'arena')
    }

    # the wall of fire round Data Axel's ring (builder\arena\wallfx.py) -> <Out>\wall, from the room file glassbake.py --pick has just brought. Optional
    $rc = Invoke-Logged $log (@('-I', '-B', (Join-Path $Repo 'builder\arena\wallfx.py'), '--kh2', (Join-Path $Work 'kh2'), '--out', (Join-Path $Tmp 'wall')) + $(if ($IsPs2) { @('--ps2') } else { @() }))
    if ($rc -ne 0) {
        Write-Output "Build-KH2: WARNING wall of fire failed (exit $rc): the fight against Axel has none, see $log"
        Remove-Tree (Join-Path $Tmp 'wall')
    }

    # KH2's skateboard (builder\deck): first what the main list lacks of it (own lists, never a failure), then step board; all it makes goes to <Out>\out\board.
    # Optional: without it there is no skateboard in this build
    $null = Invoke-Logged $log (@('-I', '-B', (Join-Path $Repo 'builder\deck\pickdecks.py'), '--work', $Work) + $(if ($IsPs2) { @('--iso', $PS2Iso) } else { @('--kit', $Kit, '--image', $img) }))
    $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, 'board')
    if ($rc -eq 0 -and (Test-Path -LiteralPath (Join-Path $sbOut 'board\board_pose.bin'))) {
        New-Item -ItemType Directory -Force (Join-Path $Tmp 'out') | Out-Null
        Copy-Item -LiteralPath (Join-Path $sbOut 'board') -Destination (Join-Path $Tmp 'out\board') -Recurse
        Write-Output ("Build-KH2: out\board {0} files, {1} decks" -f @(Get-ChildItem -LiteralPath (Join-Path $Tmp 'out\board') -File).Count, @(Get-ChildItem -LiteralPath (Join-Path $Tmp 'out\board') -File -Filter '*_model.bin').Count)
    } else { Write-Output "Build-KH2: WARNING board: its bake failed (exit $rc): no skateboard in this build, see $log" }

    # the gestures (builder\gesture): first their cutscene motions (own lists, never a failure), then step gestures -> <Out>\out\gestures. Optional
    $null = Invoke-Logged $log (@('-I', '-B', (Join-Path $Repo 'builder\gesture\pickgestures.py'), '--work', $Work) + $(if ($IsPs2) { @('--iso', $PS2Iso) } else { @('--kit', $Kit, '--image', $img) }))
    $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, 'gestures')
    if ($rc -eq 0 -and (Test-Path -LiteralPath (Join-Path $sbOut 'gestures\pose.bin'))) {
        New-Item -ItemType Directory -Force (Join-Path $Tmp 'out') | Out-Null
        Copy-Item -LiteralPath (Join-Path $sbOut 'gestures') -Destination (Join-Path $Tmp 'out\gestures') -Recurse
        Write-Output ("Build-KH2: out\gestures\pose.bin {0} bytes" -f (Get-Item -LiteralPath (Join-Path $Tmp 'out\gestures\pose.bin')).Length)
    } else { Write-Output "Build-KH2: WARNING gestures: their bake failed (exit $rc): none in this build, see $log" }

    # Twilight Town (builder\town): the map's areas -> <Out>\town. Its own file lists; each area optional, one line for each that cannot be made. Baked in <Work>
    # and moved here when it is whole: a file of it that another program holds for long would keep the whole build from its place (4. swap in)
    $town = Join-Path $Repo 'builder\town'; $townMade = Join-Path $Work 'town'
    if ($IsPs2) { $null = Invoke-Logged $log @('-I', '-B', "$town\picktown.py", '--iso', $PS2Iso, '--work', $Work) }
    else { $null = Invoke-Logged $log @('-I', '-B', "$town\picktown.py", '--kit', $Kit, '--image', $img, '--work', $Work) }
    $rc = Invoke-Logged $log (@('-I', '-B', "$town\bake.py", '--kh2', (Join-Path $Work 'kh2'), '--out', $townMade) + $(if ($IsPs2) { @('--ps2') } else { @() }))
    if ($rc -ne 0) {
        Write-Output "Twilight Town: its part of the build failed (exit $rc): not in this build, see $log"
        try { Remove-Tree $townMade } catch { Write-Output "Build-KH2: $townMade could not be removed: $(Get-ErrorText $_)" }   # (the next bake empties it)
    } elseif (Test-Path -LiteralPath "$townMade\made.json") {
        try {
            if ([IO.Path]::GetPathRoot($Work) -ieq [IO.Path]::GetPathRoot($Tmp)) { Invoke-Patient { [IO.Directory]::Move($townMade, (Join-Path $Tmp 'town')) } }
            else { Copy-Item -LiteralPath $townMade -Destination (Join-Path $Tmp 'town') -Recurse }   # (a -Work on another drive)
        } catch {
            Write-Output "Build-KH2: $townMade could not be moved: $(Get-ErrorText $_)"
            $full = (39, 112) -contains ($_.Exception.GetBaseException().HResult -band 0xFFFF)   # (the words: builder\town\safe.py)
            Write-Output "Twilight Town: not in this build: $(if ($full) { 'the drive is full' } else { 'another program holds one of its files, often an antivirus' })"
            try { Remove-Tree (Join-Path $Tmp 'town') } catch { Write-Output "Build-KH2: $(Get-ErrorText $_)" }   # (half a copy)
        }
    }

    # onto the tram of Tram Common (D-TOWN-22): his two motions lie in the tram's own file, which is only there when picktown.py has fetched it (that area is open).
    # Optional: without them he does it in the motion of his jump
    $leap = Join-Path $sbOut 'leap_pose.bin'
    if (Test-Path -LiteralPath (Join-Path $Work 'kh2\kh2_first\original\obj\F_TT000.mset')) {
        $rc = Invoke-Logged $log @('-I', '-B', $sbpy, '--config', $cfgPath, 'leap')
        if ($rc -eq 0 -and (Test-Path -LiteralPath $leap)) {
            New-Item -ItemType Directory -Force (Join-Path $Tmp 'out') | Out-Null
            Copy-Item -LiteralPath $leap -Destination (Join-Path $Tmp 'out\leap_pose.bin')
            Write-Output ("Build-KH2: out\leap_pose.bin {0} bytes" -f (Get-Item -LiteralPath $leap).Length)
            $leapRx = Join-Path $sbOut 'leap_roxas_pose.bin'   # (an extra: missing = the step's WARNING)
            if (Test-Path -LiteralPath $leapRx) { Copy-Item -LiteralPath $leapRx -Destination (Join-Path $Tmp 'out\leap_roxas_pose.bin') }
        } else { Write-Output "Build-KH2: WARNING leap: its bake failed (exit $rc): Sora gets onto the tram in the motion of his jump, see $log" }
    }

    # ps2build: the poses of the motions that switch a constraint (Guard's left arm, ..), from the disc's own motion code; on a PC
    # Convert-Sora takes them from the KH2 exe. Optional: without the file those motions keep the plain bake's arms
    if ($IsPs2) {
        New-Item -ItemType Directory -Force (Join-Path $Tmp 'out') | Out-Null
        $rc = Invoke-Logged $log @('-I', '-B', (Join-Path $Repo 'builder\gmod\conposes.py'), '--sorabake', (Join-Path $Work 'cs\sorabake\sorabake.exe'),
                                   '--kh2', (Join-Path $Work 'kh2'), '--dotnet', (Join-Path $Kit 'dotnet'), '--out', (Join-Path $Tmp 'out\sora_kh2mot.skkm'))
        if ($rc -ne 0) { Write-Output "Build-KH2: WARNING constraint poses failed (exit $rc): plain arms in some motions (Guard, ..), see $log" }
    }

    # KH2 music (music plan task 1): optional, never fails the build (the names were checked with the inputs)
    if ($Music -ne 'none') { Write-Output "Build-KH2: making the music$(if ($IsPs2) { ' from the disc' })" }   # (tools\Setup.ps1 shows it: a disc's songs take minutes)
    $musArgs = @('-I', '-B', (Join-Path $Repo 'builder\music\musicbake.py'), '--kit', $Kit, '--work', $Work,
                 '--out', (Join-Path $Tmp 'music'), '--music', $Music)
    if ($IsPs2) { $musArgs += @('--ps2', '--iso', $PS2Iso) } else { $musArgs += @('--image', $img) }
    $null = Invoke-Logged $log $musArgs

    New-Item -ItemType Directory -Force (Join-Path $Tmp 'out'), (Join-Path $Tmp 'sounds') | Out-Null
    foreach ($b in $Bins) { Copy-Item -LiteralPath (Join-Path $sbOut $b) -Destination (Join-Path $Tmp "out\$b") }
    New-Item -ItemType Directory -Force (Join-Path $Tmp 'out\forms') | Out-Null
    foreach ($b in $FormBins) { Copy-Item -LiteralPath (Join-Path $sbOut "forms\$b") -Destination (Join-Path $Tmp "out\forms\$b") }
    foreach ($f in $optHave) {
        foreach ($k in $OptKinds[$f]) {
            $b = Get-OptFile $f $k
            Copy-Item -LiteralPath (Join-Path $sbOut "forms\$b") -Destination (Join-Path $Tmp "out\forms\$b")
            Write-Output ("Build-KH2: out\forms\{0} {1} bytes" -f $b, (Get-Item -LiteralPath (Join-Path $Tmp "out\forms\$b")).Length)
        }
    }
    foreach ($b in $bossHave) {
        New-Item -ItemType Directory -Force (Join-Path $Tmp "out\boss\$b") | Out-Null
        foreach ($bn in $bossFiles[$b]) {
            Copy-Item -LiteralPath (Join-Path $sbOut "boss\$b\$bn") -Destination (Join-Path $Tmp "out\boss\$b\$bn")
            Write-Output ("Build-KH2: out\boss\{0}\{1} {2} bytes" -f $b, $bn, (Get-Item -LiteralPath (Join-Path $Tmp "out\boss\$b\$bn")).Length)
        }
        foreach ($k in Get-BossFiles '--extras' $b) {   # fix M2: an extra missing costs only itself
            $bf = Join-Path $sbOut "boss\$b\$k"
            if (-not (Test-Path -LiteralPath $bf) -or (Get-Item -LiteralPath $bf).Length -le 0) {
                if ($Mobs -contains $b) { Write-Output "Build-KH2: WARNING enemy ${b}: no $k (it is kept; Sora does not move in its reaction command), see $log"; continue }
                Write-Output "Build-KH2: WARNING boss ${b}: no $k (the boss is kept; capture_*: Sora's models get no capture sequence, ally_*: his Keyblades do not fight for Sora), see $log"
                continue
            }
            Copy-Item -LiteralPath $bf -Destination (Join-Path $Tmp "out\boss\$b\$k")
            Write-Output ("Build-KH2: out\boss\{0}\{1} {2} bytes" -f $b, $k, (Get-Item -LiteralPath (Join-Path $Tmp "out\boss\$b\$k")).Length)
        }
    }
    if ($cosHave) { New-Item -ItemType Directory -Force (Join-Path $Tmp 'out\outfits') | Out-Null }
    foreach ($c in $cosHave) {
        foreach ($cf in @(Get-ChildItem -LiteralPath (Join-Path $sbOut 'outfits') -File -Filter $c)) {
            Copy-Item -LiteralPath $cf.FullName -Destination (Join-Path $Tmp "out\outfits\$($cf.Name)")
            Write-Output ("Build-KH2: out\outfits\{0} {1} bytes" -f $cf.Name, $cf.Length)
        }
    }
    foreach ($s in $OptSteps) {
        $sf = Join-Path $sbOut "${s}_pose.bin"
        if ((Test-Path -LiteralPath $sf) -and (Get-Item -LiteralPath $sf).Length -gt 0) {
            Copy-Item -LiteralPath $sf -Destination (Join-Path $Tmp "out\${s}_pose.bin")
            Write-Output ("Build-KH2: out\{0}_pose.bin {1} bytes" -f $s, (Get-Item -LiteralPath $sf).Length)
        }
        $sr = Join-Path $sbOut "${s}_roxas_pose.bin"   # the Roxas skin's own (an extra: missing = the step's WARNING)
        if ((Test-Path -LiteralPath $sf) -and (Test-Path -LiteralPath $sr) -and (Get-Item -LiteralPath $sr).Length -gt 0) {
            Copy-Item -LiteralPath $sr -Destination (Join-Path $Tmp "out\${s}_roxas_pose.bin")
            Write-Output ("Build-KH2: out\{0}_roxas_pose.bin {1} bytes" -f $s, (Get-Item -LiteralPath $sr).Length)
        }
    }
    Copy-Item -LiteralPath (Join-Path $sbOut 'skel.txt') -Destination (Join-Path $Tmp 'skel.txt')
    $SoundKinds = @('se', 'voice')
    if ($IsPs2 -and -not $Ps2SfxOn) {
        $SoundKinds = @('voice')
        Write-Output 'Build-KH2: sound effects: off (-NoPS2Sfx)'
    }
    foreach ($k in $SoundKinds) {
        $src = Join-Path $Work "sounds\kh2_sfx\$k"
        if (-not (Test-Path -LiteralPath $src)) { throw "no sounds at $src" }
        Copy-Item -LiteralPath $src -Destination (Join-Path $Tmp "sounds\$k") -Recurse
    }
    # the trigger rows + key -> file / volume table: Convert-Sora turns them into gen\sounds.lua (sound plan Task 1)
    foreach ($j in @(@('sounds_recipe.json', 'sounds_recipe.json'), @('sounds\mined\kh2_sounds.kh.json', 'kh2_sounds.kh.json'))) {
        $src = Join-Path $Work $j[0]
        if (-not (Test-Path -LiteralPath $src)) { throw "no sound data at $src" }
        Copy-Item -LiteralPath $src -Destination (Join-Path $Tmp "sounds\$($j[1])")
    }

    # ---------------------------------------------------------------- 3. check the outputs
    foreach ($b in $Bins) {
        $f = Get-Item -LiteralPath (Join-Path $Tmp "out\$b")
        if ($f.Length -le 0) { throw "$b is empty" }
        Write-Output ("Build-KH2: out\{0} {1} bytes" -f $b, $f.Length)
    }
    foreach ($b in $FormBins) {
        $f = Get-Item -LiteralPath (Join-Path $Tmp "out\forms\$b")
        if ($f.Length -le 0) { throw "forms\$b is empty" }
        Write-Output ("Build-KH2: out\forms\{0} {1} bytes" -f $b, $f.Length)
    }
    foreach ($k in $SoundKinds) {
        $n = @(Get-ChildItem -LiteralPath (Join-Path $Tmp "sounds\$k") -Recurse -File -Filter '*.wav').Count
        if ($n -le 0) { throw "no $k wavs" }
        # PS2 (sound effects on): a sound effect that varies at random has extra takes <NNN>_v<k>.wav (render.VARIANT_TAKES)
        $v = @(Get-ChildItem -LiteralPath (Join-Path $Tmp "sounds\$k") -Recurse -File -Filter '*_v*.wav').Count
        Write-Output ("Build-KH2: sounds\$k $n wavs" + $(if ($v) { " ($($n - $v) sounds + $v random-variation takes)" } else { '' }))
    }
    $js = @(Get-ChildItem -LiteralPath (Join-Path $Tmp 'params') -File -Filter '*.json')
    foreach ($p in $Params) { if (-not (Test-Path -LiteralPath (Join-Path $Tmp "params\$p.json"))) { throw "params\$p.json missing" } }
    Write-Output "Build-KH2: params $($js.Count) json"
    $hudSheets = @(Get-ChildItem -LiteralPath (Join-Path $Tmp 'hud\sheets') -File -Filter '*.png' -ErrorAction SilentlyContinue).Count
    $hudLooks = @(Get-ChildItem -LiteralPath (Join-Path $Tmp 'hud\looks') -File -Filter '*.png' -ErrorAction SilentlyContinue).Count
    Write-Output $(if ($hudSheets) { "Build-KH2: hud $hudSheets sheets + hud.json, $hudLooks look pictures" } else { 'Build-KH2: hud none (GMod HUD stays)' })
    $skel = @(Get-Content -LiteralPath (Join-Path $Tmp 'skel.txt'))
    if ($skel[0] -notmatch '^# P_EX100: (\d+) bones') { throw "skel.txt: unexpected header '$($skel[0])'" }
    $n = [int]$Matches[1]
    $rows = @($skel | Select-Object -Skip 1 | Where-Object { $_ -match '^\s*\d+\s' }).Count
    if ($n -ne $SkelBones -or $rows -ne $n) { throw "skel.txt: header $n bones, $rows rows (expected $SkelBones)" }
    Write-Output "Build-KH2: skel.txt $n body bones"

    $commit = if (Test-DevCheckout) { (& git -C $Repo rev-parse HEAD 2>$null) } else { 'release' }   # (a player has no git)
    if ($IsPs2) {
        $info = "$Source`r`nPS2 ISO: $PS2Iso`r`nPS2 KH2.IDX sha1: $IdxSha1`r`nPS2 sound effects: $(if ($Ps2SfxOn) { 'on' } else { 'off (-NoPS2Sfx)' })`r`nportraits: $faces`r`nbuilder commit: $commit`r`nbuilt: $(Get-Date -Format o)`r`n"
    } else {
        $info = "$Source`r`nKH2 store: $store`r`nKH2 exe: $exe`r`nKH2 exe sha1: $sha1`r`nbuilder commit: $commit`r`nbuilt: $(Get-Date -Format o)`r`n"
    }
    [IO.File]::WriteAllText((Join-Path $Tmp 'build-info.txt'), $info)

    # ---------------------------------------------------------------- 4. swap in
    $old = "$Out.old"
    Remove-Tree $old
    if (Test-Path -LiteralPath $Out) { Invoke-Patient { [IO.Directory]::Move($Out, $old) } }
    Invoke-Patient { [IO.Directory]::Move($Tmp, $Out) }   # (hundreds of pictures were written just before: a virus scanner may still read one)
    Remove-Tree $old
    $ok = $true
} catch {
    Write-Output "Build-KH2: FAILED: $(Get-ErrorText $_)"
    $old = "$Out.old"   # a failed swap: put the earlier build back
    if ((Test-Path -LiteralPath $old) -and -not (Test-Path -LiteralPath $Out)) { [IO.Directory]::Move($old, $Out) }
} finally {
    if (-not $ok -and (Test-Path -LiteralPath $Tmp)) { try { Remove-Tree $Tmp } catch { Write-Output "Build-KH2: $Tmp could not be removed: $(Get-ErrorText $_)" } }
    if (-not $HeldBy) { & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\HeavyLock.ps1" -Release -Owner kh2-build | Out-Null }
}
if (-not $ok) { exit 1 }
Write-Output "Build-KH2: done -> $Out"
exit 0
