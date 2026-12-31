# GMODHearts Setup: builds Sora from the player's own Kingdom Hearts II into the player's own Garry's Mod (release plan
# Task 3). Started by Setup.cmd (double-click). Plain words on screen; every detail and every file written goes to setup.log.
#   Setup.ps1 [-KH2 <install folder>] [-PS2Iso <iso>] [-GMod <install folder>] [-Kit <dir>] [-Work <dir>] [-NoMusic] [-WhatIf] [-Ask]
# 1. finds KH2 (-KH2 / -PS2Iso, else the Epic Games Launcher's manifests, else every Steam library, else the usual game folders)
# 2. finds Garry's Mod (-GMod, else every Steam library)
# 3. Build-KH2.ps1 into <Work>\kh2, from a PS2 disc <Work>\kh2-ps2 (skipped when the same builder already built from the same game)
# 4. Convert-Sora.ps1 -GMod -Out <Work>\gmod\addon: models, textures, sounds, effects, into a folder of ours
# 5. copies them and the addon's code into <GMod>\garrysmod\addons\kh2sora (files of an older version are removed)
#    <addon>\gmodhearts-setup.txt lists every file Setup put there with its sha256: only a listed file that still has that
#    content is deleted or replaced. The player's own files stay; where Setup needs their place, a copy goes to
#    your-files-kept next to Setup.cmd (not into the build folder, which a player may delete).
#    + the controller file of the kit into <GMod>\garrysmod\lua\bin (never over a file that is not ours)
# The copy comes last, so a failed build or convert leaves an earlier install as it was.
# Never: through a link (junction, symbolic link), into a folder that is not ours, over a file that is not ours.
# -WhatIf prints the plan and writes nothing. -Ask (Setup.cmd without options) asks for a folder it cannot find.
# -NoMusic leaves KH2's music out (with or without it = another build: the data is built again).
# -Deck <stick, card or folder>: makes no Sora, but a copy of the installed one for the player's own Steam Deck (DeckCopy.ps1).
# Defaults: -Kit <Setup folder>\kit, -Work <Setup folder>\build (a developer checkout must give -Work and a games copy).
# A folder inside OneDrive is asked about first (-AllowOneDrive: no question).
# -Ui <window's process id>/<name>: started by the window (SetupWindow.ps1). Setup then also prints lines "@@<percent-encoded JSON>" for it (function Tell), asks
#   nothing, and ends when the event Local\GMODHeartsStop-<name> is set or the window is gone; a copy into Garry's Mod that has begun is finished first.
# -Check (with -Ui): the preview, then KH2's menu sounds for the window into <Work>\window-sounds, from the player's own game (builder\menusounds.py).
# -Tidy -GMod <folder> [-TidyAfter <process id>]: only takes away what a Setup stopped in the middle left in the game's folders (function Clear-Leftovers). The window asks for it
#   after a stop; when the window itself is gone, the Setup that ends starts it.
# Tests only: GMODSORA_FREE (<folder>=<GB free>;... or @<file with that>) replaces the drives' free space; GMODSORA_EPIC_MANIFESTS, GMODSORA_STEAM_ROOT, GMODSORA_GAME_FOLDERS replace the real places to look.
# Exit: 0 done, 1 a step failed, 2 something is missing (the message says what to do), 3 stopped by the player (-Ui).
[CmdletBinding()]
param([string]$KH2 = '', [string]$PS2Iso = '', [string]$GMod = '', [string]$Kit = '', [string]$Work = '',
      [switch]$WhatIf, [switch]$Ask, [switch]$AllowOneDrive, [switch]$NoMusic,
      [string]$Ui = '', [switch]$Check, [switch]$Tidy, [int]$TidyAfter = 0,
      [string]$Deck = '')
. "$PSScriptRoot\Common.ps1"
if ($Check) { $WhatIf = $true }

# (where the games are: Common.ps1 Get-SteamLibraries, Find-Kh2)
function Find-GMod {
    foreach ($lib in Get-SteamLibraries) {
        if ([IO.File]::Exists("$lib\steamapps\common\GarrysMod\garrysmod\gameinfo.txt")) { return "$lib\steamapps\common\GarrysMod" }
    }
    return ''
}

$LogFile = ''
function Say([string]$Text = '') {
    Write-Host $Text
    if ($script:LogFile) { [IO.File]::AppendAllText($script:LogFile, $Text + "`r`n") }
}
function Log([string]$Text) { if ($script:LogFile) { [IO.File]::AppendAllText($script:LogFile, $Text + "`r`n") } }
# one line for the window. Percent-encoded: plain ASCII, whatever letters a folder has and whatever this console speaks. (EscapeDataString takes 32766 letters)
function Tell([string]$T, [hashtable]$More = @{}) {
    if (-not $Ui) { return }
    $More.t = $T; $j = ConvertTo-Json $More -Compress -Depth 4
    [Console]::Out.WriteLine('@@' + $(for ($i = 0; $i -lt $j.Length; $i += 8000) { [Uri]::EscapeDataString($j.Substring($i, [Math]::Min(8000, $j.Length - $i))) }) -join '')
    [Console]::Out.Flush()
}
function Say-Note([string]$Text) { Say $Text; Tell 'note' @{ text = $Text.Trim() } }   # something the player should know at the end
# -Page: which page of the window tells it
function Stop-Setup([string[]]$Lines, [int]$Code = 2, [string]$Page = 'other') {
    Say; Say 'Setup stopped.'
    foreach ($l in $Lines) { Say $l }
    if ($Page -ne 'told') { Tell 'stop' @{ page = $Page; music = $lastMusic; lines = @($Lines); kh = $(if ($Page -ne 'kh2') { "$KH2" } else { '' }); iso = $(if ($Page -ne 'iso') { "$PS2Iso" } else { '' }); gmod = $(if ($Page -ne 'gmod') { if ($GMod) { "$GMod" } else { Find-GMod } } else { '' }) } }
    exit $Code
}
# the window's Setup: whatever it starts ends with it (a job), and a second thread ends it when the window asks for it or is gone. Not in the middle of the copy: then this thread
# lets go, and Setup finishes. $watch.Copy is only changed under its lock
$lastMusic = $null   # (not known yet)
$watch = [hashtable]::Synchronized(@{ Copy = $false; Log = ''; After = '' })   # After: what is started when the window is gone too
if ($Ui) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GsJob {
    [StructLayout(LayoutKind.Sequential)] struct Info { public long a, b; public uint flags; public UIntPtr c, d; public uint e; public UIntPtr f; public uint g, h; public ulong i, j, k, l, m, n; public UIntPtr o, p, q, r; }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr sa, string name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int kind, ref Info info, int size);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, uint code);
    [StructLayout(LayoutKind.Sequential)] struct Start { public int cb; public IntPtr a, b, c; public int d, e, f, g, h, i, j, k; public short l, m; public IntPtr n, o, p, q; }
    [StructLayout(LayoutKind.Sequential)] struct Made { public IntPtr process, thread; public int a, b; }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool CreateProcess(string app, System.Text.StringBuilder line, IntPtr a, IntPtr b, bool inherit, uint flags, IntPtr env, string dir, ref Start s, out Made m);
    // one program that outlives this one (0x01000000: outside the job)
    public static bool Leave(string line) { Start s = new Start(); s.cb = Marshal.SizeOf(s); Made m; return CreateProcess(null, new System.Text.StringBuilder(line), IntPtr.Zero, IntPtr.Zero, false, 0x01000000, IntPtr.Zero, null, ref s, out m); }
    // the handle stays open until this process ends: then Windows ends everything it had started
    public static bool Bind() { IntPtr j = CreateJobObject(IntPtr.Zero, null); Info i = new Info(); i.flags = 0x2800; return SetInformationJobObject(j, 9, ref i, Marshal.SizeOf(i)) && AssignProcessToJobObject(j, GetCurrentProcess()); }
    public static void End(uint code) { TerminateProcess(GetCurrentProcess(), code); }
}
'@
    if (-not [GsJob]::Bind()) { Stop-Setup @('Windows did not let Setup watch over the programs it starts.', 'Start it as text: Setup.cmd -Console') }
    $watcher = [PowerShell]::Create().AddScript({
        param($w, $window, $name)
        $ask = $null; $of = $null
        try { $ask = [Threading.EventWaitHandle]::OpenExisting("Local\GMODHeartsStop-$name"); $of = [Diagnostics.Process]::GetProcessById($window); $null = $of.Handle } catch {}
        while ($ask -and $of -and -not $of.HasExited) { if ($ask.WaitOne(200)) { break } }
        [Threading.Monitor]::Enter($w.SyncRoot)
        try { if (-not $w.Copy) { if ($w.Log) { try { [IO.File]::AppendAllText($w.Log, "stopped by the player`r`n") } catch {} }; if ($w.After -and -not ($of -and -not $of.HasExited)) { [void][GsJob]::Leave($w.After) }; [GsJob]::End(3) } } finally { [Threading.Monitor]::Exit($w.SyncRoot) }
    }).AddArgument($watch).AddArgument([int]$Ui.Split('/')[0]).AddArgument($Ui.Split('/')[1])
    $null = $watcher.BeginInvoke()
}
function Set-CopyLock { [Threading.Monitor]::Enter($watch.SyncRoot); try { $watch.Copy = $true } finally { [Threading.Monitor]::Exit($watch.SyncRoot) }; Tell 'lock' }   # for good: what follows takes seconds
# a path typed, pasted or dragged into the window, or given as an option: no quotes, no trailing backslash
function Get-CleanPath([string]$P) {
    $P = $P.Trim().Trim('"', "'", ' ')
    if (-not $P) { return '' }
    try { return Get-FullPath $P } catch { return $P }
}
function Read-Answer([string[]]$Question) {
    Say; foreach ($l in $Question) { Say $l }
    return Get-CleanPath (Read-Host 'Folder (or just Enter to stop)')
}

# one Setup at a time for a Garry's Mod, a work folder, a lock folder: held until this process ends, or $null
function Get-SetupMutex([string]$For, [int]$Wait = 0) {
    $md5 = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($For.ToLowerInvariant()))
    try {
        $mutex = New-Object Threading.Mutex($false, ('Local\GMODHeartsSetup-' + [BitConverter]::ToString($md5).Replace('-', '')))
        if ($mutex.WaitOne($Wait)) { return $mutex }
    } catch [Threading.AbandonedMutexException] { return $mutex }
    catch { if ($_.Exception.GetBaseException() -isnot [UnauthorizedAccessException]) { throw } }   # another Setup, started as administrator, has it
    return $null
}
# What a Setup that was stopped in the middle leaves in the game's folders: the half filled folder of the model tool and the collected new files. Only with our mark in them, and not
# while another Setup works on this Garry's Mod. -> those that could not go
function Clear-Leftovers([string]$Game, [int]$Wait = 0) {
    $m = Get-SetupMutex (Join-Path $Game 'garrysmod\addons\kh2sora') $Wait; if (-not $m) { return }
    try { foreach ($d in "$Game\garrysmod\models\kh2sora", "$Game\garrysmod\gmodhearts-new") { if ([IO.Directory]::Exists($d) -and -not (Get-FolderRefusal $d 'mark')) { try { Invoke-Patient { Remove-Tree $d } } catch { $d } } } } finally { $m.ReleaseMutex() }
}
# (GMODSORA_FREE: tests)
function Get-Drive([string]$P) {   # name, GB free
    $t = "$env:GMODSORA_FREE"; if ($t.StartsWith('@')) { $t = [IO.File]::ReadAllText($t.Substring(1)) }
    if ($t) { foreach ($e in $t.Split(';')) { $n, $gb = $e.Split('='); if (Test-UnderPath $P $n) { return @($n, [double]::Parse($gb, [Globalization.CultureInfo]::InvariantCulture)) } } }
    $r = [IO.Path]::GetPathRoot($P)
    try { return @($r.ToUpperInvariant(), ((New-Object IO.DriveInfo($r)).AvailableFreeSpace / 1GB)) } catch { return @($r, [double]::MaxValue) }   # (a network path)
}
if ($Tidy) {
    if ($TidyAfter) { try { [void][Diagnostics.Process]::GetProcessById($TidyAfter).WaitForExit(20000) } catch {} }
    $GMod = Get-CleanPath $GMod; $left = @(); if ($GMod -and -not (Get-GModRefusal $GMod)) { $left = @(Clear-Leftovers $GMod 10000) }
    Tell 'tidy' @{ left = ($left -join ', ') }; exit 0
}
if ($PSBoundParameters.ContainsKey('Deck')) { . "$PSScriptRoot\DeckCopy.ps1"; Invoke-DeckCopy $Deck (Get-CleanPath $GMod); exit 0 }

Say 'GMODHearts Setup'
Say '================'

# the measured sizes and minutes: one file for Setup, its tests and the players' texts. peak_gb, stays_gb = the work folder at its fullest and at the end, addon_gb = the finished
# addon (GB of 1024^3, with the music). Asked for is each one times `margin`
$numFile = "$PSScriptRoot\setup-numbers.json"
function Get-Asked([double]$Gb) { return [Math]::Floor($Gb * $num.margin * 10 + 0.5) / 10 }
try {
    $num = [IO.File]::ReadAllText($numFile) | ConvertFrom-Json
    foreach ($k in 'pc', 'disc') { foreach ($n in 'peak_gb', 'addon_gb') { if (-not ((Get-Asked $num.$k.$n) -gt 0)) { throw "$k $n" } } }
    $min = $num.minutes
} catch { Stop-Setup @("A file of GMODHearts is missing or damaged: $numFile", 'What to do: unzip GMODHearts again into this folder, then start Setup again.') }

# ---------------------------------------------------------------- 1. Kingdom Hearts II
$KH2 = Get-CleanPath $KH2; $PS2Iso = Get-CleanPath $PS2Iso; $GMod = Get-CleanPath $GMod
if ($KH2 -and $PS2Iso) { Stop-Setup @('Give -KH2 (the PC game) or -PS2Iso (your disc image), not both.') }
$from = 'your choice'
# What the installed Sora was made from: the same again, unless the player says otherwise. For the window (-Ui, which shows and asks it) and for -Ask; whoever gives options says it himself.
# disc / pc: by the addon's own screen table, else by the last setup.log, which also knows the image; music: by the list of what Setup installed (a half-done addon may lack the files)
$last = ''; $lastMusic = $true; $asLast = ''; $installed = $false
if (($Ui -or $Ask) -and ($at = $(if ($GMod) { $GMod } else { Find-GMod })) -and [IO.File]::Exists("$at\garrysmod\addons\kh2sora\gmodhearts-setup.txt")) {
    $a = "$at\garrysmod\addons\kh2sora"; $installed = $true; $names = ''; $logged = ''; $lastIso = ''
    try { $names = [IO.File]::ReadAllText("$a\gmodhearts-setup.txt") } catch {}
    $lastMusic = $(if ($names -match '(?m)^[0-9a-f]{64} ') { $names -match '(?m)^[0-9a-f]{64} sound\\kh2sora_music\\' } else { $null })   # ($null: nothing says so)
    try { if ([IO.File]::ReadAllText("$(if ($Work) { Get-CleanPath $Work } else { Join-Path $Repo 'build' })\setup.log") -match '(?m)^KH2: (your PS2 disc image: )?(.+?)\r?$') { $logged = $(if ($Matches[1]) { $lastIso = $Matches[2]; 'disc' } else { 'pc' }) } } catch {}
    try { $last = $(if ([IO.File]::ReadAllText("$a\lua\kh2sora\gen\hud.lua") -match 'camp\.2ld \(PS2 disc\)') { 'disc' } else { 'pc' }) } catch { $last = $logged }
    if ($last -eq 'disc' -and -not $KH2 -and -not $PS2Iso -and $lastIso -and [IO.File]::Exists($lastIso)) { $PS2Iso = $lastIso; $asLast = ' (as last time)' }
}
if ($Ask -and $installed -and -not $KH2 -and -not $PS2Iso -and $last -ne 'pc' -and (Find-Kh2)) {   # never another game than last time without a word
    Say; Say $(if ($last) { 'Your Sora was made from your PS2 disc. Setup does not know any more where its image is, and found the PC game here.' } else { 'Setup cannot tell from which game your Sora was made, and found the PC game here.' })
    Say 'To use the PS2 disc: drag its .iso file into this window, then press Enter. To use the PC game: type pc, then press Enter.'
    $x = "$(Read-Host 'Disc image, or pc (or just Enter to stop)')".Trim()
    if ($x -match '\.iso"?$') { $PS2Iso = Get-CleanPath $x } elseif ($x -ne 'pc') { Stop-Setup @('Nothing was changed.') }
}
if ($Ask -and $installed -and -not $NoMusic -and -not $lastMusic) {
    Say
    if ($null -eq $lastMusic) {
        Say "Setup cannot tell whether your Sora had KH2's music."
        if ((Read-Host 'Press Enter to have it, or type n and press Enter to leave it out') -match '^\s*n') { $NoMusic = $true }
    } else {
        Say "KH2's music was left out last time."
        if ((Read-Host 'Press Enter to leave it out again, or type m and press Enter to have it') -notmatch '^\s*m') { $NoMusic = $true }
    }
}
$FacesFrom = ''   # PS2 disc: the player's own PC copy, only for the portraits in HD (Build-KH2.ps1 -FacesFrom)
if (-not $KH2 -and -not $PS2Iso) {
    $hit = Find-Kh2
    if ($hit) { $KH2 = $hit.Path; $from = $hit.From }
    elseif ($Ask) {
        $a = Read-Answer @('Setup could not find Kingdom Hearts II Final Mix on this PC by itself.',
            'It is part of "KINGDOM HEARTS -HD 1.5+2.5 ReMIX-" (Steam or Epic Games Store).',
            "Drag the game's folder into this window (the folder with `"$Kh2Exe`" in it), then press Enter.",
            '(If you have the Japanese PS2 Final Mix disc as an .iso file, drag that file here instead.)')
        if ($a -match '\.iso$') { $PS2Iso = $a } else { $KH2 = $a }
    }
}
if ($PS2Iso) {
    if (-not (Test-Path -LiteralPath $PS2Iso -PathType Leaf)) { Stop-Setup @("The disc image was not found: $PS2Iso", 'Check the file name and start Setup again: Setup.cmd -PS2Iso "<your .iso file>"') -Page 'iso' }
    $hit = Find-Kh2
    if ($hit) { $FacesFrom = $hit.Path }
} else {
    if (-not $KH2) {
        Stop-Setup @('KH2 not found: Setup looked in the Epic Games Store, all Steam libraries and the usual game folders.', '',
            'What to do:',
            '- Install "KINGDOM HEARTS -HD 1.5+2.5 ReMIX-" from Steam or the Epic Games Store, then start Setup again.',
            '- If it is installed, tell Setup where: Setup.cmd -KH2 "<the game''s folder>"',
            '- With the Japanese PS2 Final Mix disc as an image: Setup.cmd -PS2Iso "<your .iso file>"') -Page 'kh2'
    }
    if (-not (Test-Path -LiteralPath "$KH2\$Kh2Exe" -PathType Leaf)) {
        Stop-Setup @("KH2 not found: there is no `"$Kh2Exe`" in $KH2", 'Give the folder that file is in: Setup.cmd -KH2 "<the game''s folder>"') -Page 'kh2'
    }
}

# ---------------------------------------------------------------- 2. Garry's Mod
if (-not $GMod) {
    $GMod = Find-GMod
    if (-not $GMod -and $Ask) {
        $GMod = Read-Answer @("Setup could not find Garry's Mod on this PC by itself.",
            "In Steam: right-click Garry's Mod > Manage > Browse local files. Drag that folder into this window, then press Enter.")
    }
}
if (-not $GMod) {
    Stop-Setup @("Garry's Mod not found: Setup looked in all Steam libraries.", '', 'What to do:',
        "- Install Garry's Mod from Steam and start it once, then start Setup again.",
        '- If it is installed, tell Setup where: Setup.cmd -GMod "<the GarrysMod folder>"',
        "  (In Steam: right-click Garry's Mod > Manage > Browse local files shows that folder.)") -Page 'gmod'
}
$no = Get-GModRefusal $GMod
if ($no) { Stop-Setup @($no, 'Give the folder that holds gmod.exe: Setup.cmd -GMod "<the GarrysMod folder>"') -Page 'gmod' }
if (-not (Test-Path -LiteralPath "$GMod\bin\win64\studiomdl.exe") -and -not (Test-Path -LiteralPath "$GMod\bin\studiomdl.exe")) {
    Stop-Setup @("Garry's Mod has no model tool (bin\win64\studiomdl.exe).", "In Steam: right-click Garry's Mod > Properties > Installed Files > Verify integrity of game files. Then start Setup again.") -Page 'gmod'
}
if ($Check) { $null = Clear-Leftovers $GMod }   # (a mere -WhatIf writes nothing)
$addon = Join-Path $GMod 'garrysmod\addons\kh2sora'
$madeHere = @('models', 'materials', 'sound', 'data_static', 'lua\kh2sora\gen')   # Convert-Sora's output: never copied from here
$src = Join-Path $Repo 'addon\kh2sora'
$listFile = Join-Path $addon 'gmodhearts-setup.txt'
$code = @(Get-TreeFiles $src | ForEach-Object { Get-Rel $_ $src } | Where-Object { -not (Test-RelUnder $_ $madeHere) })
# the release's own list: when a new version was unzipped over an older one, files that only the older one had are still in $src
$relList = Join-Path $Repo 'addon\kh2sora-files.txt'; $stale = @()
if (Test-Path -LiteralPath $relList -PathType Leaf) {
    $mine = @{}; foreach ($l in [IO.File]::ReadAllLines($relList)) { if ($l) { $mine[$l.Replace('/', '\')] = 1 } }
    $stale = @($code | Where-Object { -not $mine[$_] }); $code = @($code | Where-Object { $mine[$_] })
    $gone = @($mine.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $src $_) -PathType Leaf) })
    if ($gone.Count) { Stop-Setup @("$($gone.Count) file(s) of GMODHearts are missing, for example $src\$($gone[0])", 'What to do: unzip GMODHearts again into this folder. If that does not help, look into the quarantine of your antivirus.') }
}
# every place Setup will write to: no link on the way (a link elsewhere in the folder is the player's own: never entered)
$links = @()
$dirs = @{ $addon = 1; $listFile = 1; "$listFile.new" = 1; "$addon\lua" = 1; "$addon\lua\kh2sora" = 1 }
foreach ($rel in $code) { $p = Join-Path $addon $rel; if (Test-IsLink $p) { $links += $p }; for ($p = Split-Path $p; $p.Length -gt $addon.Length; $p = Split-Path $p) { $dirs[$p] = 1 } }
foreach ($p in $dirs.Keys) { if (Test-IsLink $p) { $links += $p } }
if (-not $links.Count) { foreach ($d in $madeHere) { $links += @(Get-TreeLinks (Join-Path $addon $d)) } }
if ($links.Count) { Stop-Setup @("$($links[0]) is a link to somewhere else. Setup does not write through links.", 'Remove the link, then start Setup again.') }
# Garry's Mod's model tool can only write into garrysmod\models: builder\gmod\compile.py makes kh2sora there and removes it
$no = Get-FolderRefusal (Join-Path $GMod 'garrysmod\models\kh2sora') 'mark'
if ($no) { Stop-Setup @($no, 'Setup needs that folder for a moment. Move it away (or delete it if you do not need it), then start Setup again.') }
# step 3 first collects the new files here, on Garry's Mod's own drive, and then swaps them in
$next = Join-Path $GMod 'garrysmod\gmodhearts-new'
$no = Get-FolderRefusal $next 'mark'
if ($no) { Stop-Setup @($no, 'Setup needs that folder for a moment. Move it away (or delete it if you do not need it), then start Setup again.') }
function Test-GameRuns {   # the game or a server of this folder
    foreach ($p in @(Get-Process -Name gmod, gmod_win64, hl2, srcds, srcds_win64 -ErrorAction SilentlyContinue)) {
        $at = $null; try { $at = $p.Path } catch {}
        if ($at -and (Test-UnderPath $at $GMod)) { return $true }
    }
    return $false
}
if (-not $WhatIf -and (Test-GameRuns)) { Stop-Setup @("Garry's Mod (or its server) is running. Close it, then start Setup again.") -Page 'runs' }

# ---------------------------------------------------------------- the kit and the work folder
$kitFiles = 'kit.json', 'python\python.exe', 'dotnet\dotnet.exe', 'vgmstream\vgmstream-cli.exe'
function Test-Kit([string]$Dir) { foreach ($k in $kitFiles) { if (-not (Test-Path -LiteralPath (Join-Path $Dir $k) -PathType Leaf)) { return $false } }; return $true }
# a complete kit one or two folders below $Dirs ("Extract All" makes a folder of its own around what is in a zip)
function Find-Kit([string[]]$Dirs) {
    foreach ($d in $Dirs) {
        foreach ($s in @(Get-ChildItem -LiteralPath $d -Directory -ErrorAction SilentlyContinue)) {
            foreach ($c in $s.FullName, (Join-Path $s.FullName 'kit')) { if (Test-Kit $c) { return $c } }
        }
    }
}
$ownKit = -not $Kit
if ($ownKit) { $Kit = $DefaultKit }
$Kit = Get-CleanPath $Kit
if (-not (Test-Kit $Kit)) {
    $found = Find-Kit $(if ($ownKit -and -not (Test-DevCheckout)) { @($Kit, $Repo) } else { @($Kit) })
    if ($found) { Say "The builder kit is in $found (one folder deeper than expected, that is fine)."; $Kit = $found }
    elseif ($ownKit -and -not (Test-DevCheckout)) {   # beside our folder: not ours to use unasked, so say what to move
        $near = Find-Kit @(Split-Path $Repo)
        if ($near) { Stop-Setup @("The builder kit is in the wrong place: $near", '', 'What to do: open that folder and move everything in it into this folder (make it if it is not there):', "  $DefaultKit", 'then start Setup again.') -Page 'kit' }
    }
}
foreach ($k in $kitFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $Kit $k) -PathType Leaf)) {
        Stop-Setup @("The builder kit is missing or not complete: $Kit\$k", '',
            'What to do: download the GMODHearts kit from the same page as GMODHearts and unzip it into this folder:',
            "  $Repo", 'so that it holds a folder named "kit". If it is there already, your antivirus may have removed a file: unzip it again.') -Page 'kit'
    }
}
# The "changed: <file>" entries of $Wrong that are our file with only a signature added, as a mod site does (pesig.py).
# Asked of the kit's python, so only when python itself is as it should be. (A function: its names stay its own.)
function Get-SignedOnly($Wrong, [hashtable]$Changed) {
    $pyRoot = (Join-Path $Kit 'python') + '\'
    if (-not $Changed.Count -or @($Wrong | Where-Object { $_.Contains($pyRoot) -and -not $_.StartsWith("changed: ${pyRoot}Lib\site-packages\") }).Count) { return }
    $listed = Join-Path ([IO.Path]::GetTempPath()) ('gmodhearts-kit-' + [Guid]::NewGuid().ToString('N') + '.txt')
    try {
        $order = @($Changed.Keys); [IO.File]::WriteAllLines($listed, [string[]]@($order | ForEach-Object { "$($Changed[$_])|$_" }))
        $py = 'import sys; sys.path.insert(0, sys.argv[1]); import pesig; [print(i) for i, l in enumerate(open(sys.argv[2], encoding=''utf-8'').read().splitlines()) if pesig.matches(l.split(''|'', 1)[1], l.split(''|'', 1)[0])]'
        & (Join-Path $Kit 'python\python.exe') -I -B -c $py (Join-Path $Repo 'builder\sorabuild') $listed | Where-Object { $_ -match '^\d+$' } | ForEach-Object { 'changed: ' + $order[[int]$_] }
    } catch { } finally { Remove-Item -LiteralPath $listed -Force -ErrorAction SilentlyContinue }
}
# every file of the kit against the list in kit.json: an antivirus may have taken or changed one
# (not its licence texts: no build step reads them, and an update zip may bring other words or line ends)
$list = $null; try { $list = ([IO.File]::ReadAllText((Join-Path $Kit 'kit.json')) | ConvertFrom-Json).files } catch { Stop-Setup @("The builder kit's list cannot be read: $Kit\kit.json", 'Unzip the GMODHearts kit again.') -Page 'kit' }
if ($list) {
    $wrong = @(); $changed = @{}; $sha = [Security.Cryptography.SHA256]::Create()
    foreach ($f in $list.PSObject.Properties) {
        if ($f.Name -match '^(LICENSES\.md|licenses/[^/]+\.(txt|md))$') { continue }
        $p = Join-Path $Kit $f.Name.Replace('/', '\')
        try {
            if (-not [IO.File]::Exists($p)) { $wrong += "missing: $p"; continue }
            $fs = [IO.File]::OpenRead($p); try { $h = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-', '') } finally { $fs.Dispose() }
            if ($h -ine $f.Value) { $wrong += "changed: $p"; $changed[$p] = [string]$f.Value }
        } catch { $wrong += "cannot be read: $p" }
    }
    $signed = @(Get-SignedOnly $wrong $changed)
    if ($signed.Count) { $wrong = @($wrong | Where-Object { $signed -notcontains $_ }); Say "$($signed.Count) program(s) of the builder kit carry an added signature; the files under it are the right ones." }
    if ($wrong.Count) {
        Stop-Setup (@("$($wrong.Count) file(s) of the builder kit are not as they should be:") + @($wrong | Select-Object -First 5 | ForEach-Object { "  $_" }) + @('',
            'What to do: look into the quarantine of your antivirus, then unzip the GMODHearts kit again into this folder:', "  $(Split-Path $Kit)")) -Page 'kit'
    }
}
if (-not $Work) {
    if (Test-DevCheckout) { Stop-Setup @('A dev checkout needs -Work <folder>: never over the shared build folder.') }
    $Work = Join-Path $Repo 'build'
}
$Work = Get-CleanPath $Work
foreach ($p in @($ProtectedPaths) + @($KH2)) { if ($p -and (Test-UnderPath $Work $p)) { Stop-Setup @("The work folder $Work is inside $p, which Setup only reads. Give another one with -Work.") } }
# one set of folders per source: a PS2 build and a PC build never mix
$kind = if ($PS2Iso) { '-ps2' } else { '' }
$bake = Join-Path $Work "kh2$kind"
$gmWork = Join-Path $Work "gmod$kind"
$keyFile = Join-Path $Work "setup-built$kind.txt"
$keepDir = Join-Path $(if (Test-DevCheckout) { $Work } else { $Repo }) 'your-files-kept'
if (Test-IsLink $keepDir) { Stop-Setup @("$keepDir is a link to somewhere else. Setup does not write through links.", 'Remove the link, then start Setup again.') }
$no = Get-BuildRefusal $bake "$bake.work"
if (-not $no) { $no = Get-FolderRefusal $gmWork 'mark' }
foreach ($f in @(@((Join-Path $Work 'setup.log'), '^GMODHearts Setup '), @($keyFile, '^(work )?[0-9a-f]{64}$'))) {
    if (-not $no -and (Test-Path -LiteralPath $f[0]) -and -not (Test-FirstLine $f[0] $f[1])) { $no = "$($f[0]) is not from GMODHearts. It is not touched." }
}
if ($no) { Stop-Setup @($no, 'Give Setup a folder of its own: Setup.cmd -Work "C:\Games\GMODHearts-build"') }
$MaxWork = 137   # Windows ends a path at 259 letters; the longest path below <Work> is 90 (measured 2026-12-15) + temporary names
if ($Work.Length -gt $MaxWork) { Stop-Setup @("The folder's path is too long ($($Work.Length) letters, at most $MaxWork): $Work", 'Move the GMODHearts folder to a short path, for example C:\Games\GMODHearts, then start Setup again.') }

# the optional controller module: '' = write it, else why not. Ours carries its version text "kh2pad <n> SDL <version>".
$padSrc = Join-Path $Kit 'gmod\gmcl_kh2pad_win64.dll'
$padDir = Join-Path $GMod 'garrysmod\lua\bin'
$padDst = Join-Path $padDir 'gmcl_kh2pad_win64.dll'
function Get-PadSkip {
    foreach ($p in (Split-Path $padDir), $padDir, $padDst) { if (Test-IsLink $p) { return "$p is a link to somewhere else: not changed." } }
    if (-not (Test-Path -LiteralPath $padDst)) { return '' }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $padDst).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $padSrc).Hash) { return "already there: $padDst" }
    if ([Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($padDst)) -notmatch 'kh2pad \d+ SDL ') { return "$padDst is not from GMODHearts: not changed. (Move it away and start Setup again to use a controller.)" }
    if ((Get-LinkCount $padDst) -ne 1) { return "$padDst is shared with another folder (hard link): not changed." }
    return ''
}
$source = if ($PS2Iso) { "your PS2 disc image: $PS2Iso" } else { "$KH2 ($from)" }
Say "Kingdom Hearts II:  $source$asLast"
if ($FacesFrom) { Say "Sora's portrait:    in HD, from your own Kingdom Hearts II on this PC ($FacesFrom)" }
elseif ($PS2Iso) { Say "Sora's portrait:    from your disc. (If you also have Kingdom Hearts II on this PC, Setup takes it from there in HD.)" }
Say "Garry's Mod:        $GMod"
Say "Sora goes into:     $addon"
Say "Work files:         $bake"
if ($NoMusic) { Say "Music:              left out (-NoMusic)" }
Say 'Your Kingdom Hearts files are only read. Nothing is uploaded.'

# the build is up to date when the same builder files built it from the same game file
function Get-BuildKey {
    $sha = [Security.Cryptography.SHA256]::Create()
    $sb = New-Object Text.StringBuilder
    $src = if ($PS2Iso) { $PS2Iso } else { "$KH2\$Kh2Exe" }
    $fi = New-Object IO.FileInfo($src)
    [void]$sb.AppendLine("$src $($fi.Length) $($fi.LastWriteTimeUtc.Ticks)")
    if ($NoMusic) { [void]$sb.AppendLine('no music') }
    if ($FacesFrom) { $fi = New-Object IO.FileInfo("$FacesFrom\$Kh2Exe"); [void]$sb.AppendLine("faces $FacesFrom $($fi.Length) $($fi.LastWriteTimeUtc.Ticks)") }
    $files = @("$PSScriptRoot\Build-KH2.ps1", (Join-Path $Kit 'kit.json'))
    $files += @([IO.Directory]::GetFiles((Join-Path $Repo 'builder'), '*', [IO.SearchOption]::AllDirectories) | Where-Object { $_ -notmatch '\\(__pycache__|tests)\\' } | Sort-Object)
    foreach ($f in $files) { [void]$sb.AppendLine([IO.Path]::GetFileName($f) + ' ' + [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($f)))) }
    return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sb.ToString()))).Replace('-', '').ToLowerInvariant()
}
$key = Get-BuildKey
$built = (Test-Path -LiteralPath (Join-Path $bake 'skel.txt')) -and (Test-Path -LiteralPath $keyFile) -and ([IO.File]::ReadAllText($keyFile).Trim() -eq $key)

# free space on the drive of the work folder and on Garry's Mod's drive (the same one: the sum): Get-Drive
# What is asked for: setup-numbers.json. The work folder is at its fullest while the effects are recorded (PC game) or at the end (disc). The addon lies beside the installed one until
# it is swapped in. What an earlier Setup left in these folders is replaced or used again before that moment: it counts for the player
function Get-FolderGB([string]$P) {
    $n = 0.0
    try { if ([IO.Directory]::Exists($P)) { foreach ($f in (New-Object IO.DirectoryInfo($P)).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) { $n += $f.Length } } } catch {}
    return $n / 1GB
}
$old = 0.0
foreach ($p in $bake, "$bake.tmp", "$bake.old", "$bake.work") { $old += Get-FolderGB $p }
$ask1 = if ($PS2Iso) { $num.disc } else { $num.pc }
$needs = @(@($Work, [Math]::Max(0.7, (Get-Asked $ask1.peak_gb) - $old)), @($GMod, (Get-Asked $ask1.addon_gb)))
$sum = @{}; $has = @{}
foreach ($n in $needs) { $d = Get-Drive $n[0]; $sum[$d[0]] += $n[1]; $has[$d[0]] = $d[1] }
$short = @($sum.Keys | Where-Object { $has[$_] -lt $sum[$_] } | Sort-Object)
if ($short.Count) {
    $workDrive = (Get-Drive $Work)[0]; $lines = @()
    foreach ($d in $short) {
        $lines += "There is too little free space on drive {0} ({1:N1} GB free, Setup needs about {2:N1} GB there)." -f $d, $has[$d], $sum[$d]
        $more = [Math]::Ceiling([Math]::Round(($sum[$d] - $has[$d]) * 10, 3)) / 10
        $lines += $(if ($d -eq $workDrive) { "Free at least {0:N1} GB more there, or move the GMODHearts folder to a drive with more room." } else { "Free at least {0:N1} GB more there: Garry's Mod is on that drive, and the finished addon goes into it." }) -f $more
    }
    if ($short -contains $workDrive) { $lines += "Most of it is needed only while Setup works: afterwards you may delete the folder $Work." }
    Stop-Setup ($lines + 'Then start Setup again. Nothing was changed.') -Page 'space'
}

$cloud = ''
foreach ($v in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {
    $o = [Environment]::GetEnvironmentVariable($v)
    if ($o -and ((Test-UnderPath $Work $o) -or (Test-UnderPath $Repo $o))) { $cloud = $o }
}
if ($cloud) {
    Say
    Say "Careful: this folder is inside OneDrive ($cloud)."
    Say 'OneDrive would upload several GB of files made from your game, and can lock files while Setup works.'
    Say 'Better: stop here, move the GMODHearts folder to C:\Games\GMODHearts and start Setup there.'
    if ($Ui -and -not $WhatIf -and -not $AllowOneDrive) { Stop-Setup @('Nothing was changed.') -Page 'cloud' }
    if (-not $WhatIf -and -not $AllowOneDrive) {
        if ((Read-Host 'Go on here anyway? Type y and press Enter (just Enter stops)') -notmatch '^\s*y') { Stop-Setup @('Nothing was changed.') }
    }
}

if ($WhatIf) {
    Tell 'found' @{ kh = "$KH2"; from = $from; iso = "$PS2Iso"; kind = $(if ($PS2Iso) { 'disc' } else { 'pc' }); gmod = $GMod; work = $Work; update = (Test-Path -LiteralPath $listFile); last = $last; music = $lastMusic; built = $built; cloud = $cloud
        minutes = $(if ($built) { $min.step2 } else { $min.whole }); gb = ((Get-Asked $ask1.peak_gb) + (Get-Asked $ask1.addon_gb)).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }
    Say
    Say 'This was only a preview (-WhatIf): nothing was written. Setup would'
    Say $(if ($built) { "  1. keep the Sora data already built in $bake" } else { "  1. build Sora's data from your game into $bake" })
    Say "  2. make Garry's Mod models, textures, sounds and effects from it"
    Say "  3. copy the addon with them into $addon"
    if ((Test-Path -LiteralPath $padSrc) -and -not (Get-PadSkip)) { Say "  and install the controller file $padDst" }
    if ($Check) {   # KH2's own menu sounds, for the window. Whatever goes wrong here: the window stays silent, nothing else
        $dir = ''; $snd = Join-Path $Work 'window-sounds'
        try {
            if (-not $cloud -and -not (Test-IsLink $Work) -and -not (Get-FolderRefusal $snd 'mark')) {
                [void][IO.Directory]::CreateDirectory($snd); Set-BuildMark $snd; $ErrorActionPreference = 'Continue'
                $a = if ($PS2Iso) { @('--iso', $PS2Iso) } else { @('--kh2', $KH2) }
                $out = & (Join-Path $Kit 'python\python.exe') -I -B (Join-Path $Repo 'builder\menusounds.py') @a --kit $Kit --out $snd 2>&1 | Out-String
                if ($LASTEXITCODE -eq 0 -and $out -match '(?m)^menu sounds: ready') { $dir = $snd }
            }
        } catch {}
        Tell 'sounds' @{ dir = $dir }
    }
    exit 0
}

# ---------------------------------------------------------------- one Setup at a time
# for this Garry's Mod, for this work folder and for this GMODHearts folder's lock: held until this window ends
$mutexes = @()
foreach ($k in $addon, $Work, $LockDir) {
    $mutex = Get-SetupMutex $k
    if (-not $mutex) { Stop-Setup @('Another GMODHearts Setup is still running. Wait until it is done, then start Setup again if you still need it.') -Page 'lock' }
    $mutexes += $mutex
}
[void][GsLink]::Awake()
if ($Ui) {
    $watch.After = "`"$PSHOME\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Tidy -TidyAfter $PID -GMod `"$GMod`""
}
if (-not (Test-DevCheckout)) {   # a Setup window closed in the middle leaves its lock: no other Setup uses it now (mutex), so it is old
    $lock = Join-Path $LockDir 'heavy.lock'
    if (Test-Path -LiteralPath $lock) { Remove-Item -LiteralPath $lock -Force }
}
try {
    foreach ($d in $Work, $gmWork) { [void][IO.Directory]::CreateDirectory($d) }
    Set-BuildMark $gmWork
    $LogFile = Join-Path $Work 'setup.log'; $watch.Log = $LogFile
    [IO.File]::WriteAllText($LogFile, "GMODHearts Setup $(Get-Date -Format o)`r`nKH2: $source`r`nGarry's Mod: $GMod`r`nkit: $Kit`r`n")
} catch {
    Stop-Setup @("Windows did not let Setup write into $Work", 'Move the GMODHearts folder to a folder of your own, for example C:\Games\GMODHearts, then start Setup again.')
}

# runs one of our scripts; its full output goes to setup.log, the screen gets one line per finished part
function Tell-Part([int]$Stage, [double]$Frac, [string]$Words = '') { Tell 'part' @{ stage = $Stage; frac = [Math]::Round($Frac, 3); say = $Words } }
$tails = 0
# how many forms, bosses and enemies come one by one: Build-KH2.ps1's own lists
$tailAll = 0; try { foreach ($m in [regex]::Matches([IO.File]::ReadAllText("$PSScriptRoot\Build-KH2.ps1"), '(?m)^\$(?:OptForms|Bosses|Mobs)\s*= @\(([^)]*)\)')) { $tailAll += [regex]::Matches($m.Groups[1].Value, "'\w+'").Count } } catch {}
$tailAll = [Math]::Max(1, $tailAll)
function Tell-Done([int]$N, [int]$Of, [string]$Name) {   # "[progress] 5/19 sora_base": of step 1 the first 19 parts are about a fifth, the forms, bosses and enemies after them the rest (measured 2026-12-25)
    $what = switch -regex ($Name) { '^(form|boss|mob)_' { $script:tails++ } '^boss_sephiroth$' { 'Sephiroth'; break } '^mob_(\w+)$' { "$($Matches[1].Substring(0, 1).ToUpperInvariant())$($Matches[1].Substring(1))"; break } '^form_roxas$' { 'Roxas'; break } '^form_(\w+)$' { "$($Matches[1].Substring(0, 1).ToUpperInvariant())$($Matches[1].Substring(1)) Form"; break } '^boss_(\w+)$' { "Data $($Matches[1].Substring(0, 1).ToUpperInvariant())$($Matches[1].Substring(1))"; break }
        '^costume_' { 'the costumes'; break } '^board$' { 'the skateboard'; break } '^gestures$' { 'the gestures'; break } '^sounds_build$' { 'the sounds'; break } '^chest$|^sora_|^knock' { 'Sora''s moves'; break } }
    $f = if ($Of -gt 1) { 0.2 * $N / $Of } else { 0.2 + 0.6 * [Math]::Min($tailAll, $script:tails) / $tailAll + $(if ($Name -notmatch '^(form|boss|mob)_') { 0.02 }) }
    Tell-Part 0 $f $(if ($what) { "$(@($what)[-1]) ready" })
}
function Invoke-Step([string]$Script, [string[]]$StepArgs) {
    $script:last = @(); $script:fxDone = 0; $script:fxAll = ''
    # a step can be silent for minutes: after a quiet minute a second thread says what it is at, again every minute (At: the last line on the screen,
    # From: when the part began that its minutes count)
    $beat = [hashtable]::Synchronized(@{ Stop = $false; At = [DateTime]::UtcNow; From = [DateTime]::UtcNow; Every = $(if ($env:GMODHEARTS_BEAT) { [double]$env:GMODHEARTS_BEAT } else { 60 }); Text = 'still working' })
    $thread = [PowerShell]::Create().AddScript({
        param($b)
        $at = $b.At; $said = $at
        while (-not $b.Stop) {
            Start-Sleep -Milliseconds 200
            if ($b.At -ne $at) { $at = $b.At; $said = $at }
            $now = [DateTime]::UtcNow
            if (-not $b.Stop -and ($now - $said).TotalSeconds -ge $b.Every) {
                $said = $now
                [Console]::WriteLine("   $($b.Text) ($([Math]::Round(($now - $b.From).TotalMinutes)) min so far)")
            }
        }
    }).AddArgument($beat)
    $running = $thread.BeginInvoke()
    # what is being made when nothing else is said: a line of the build's log that shows it has begun -> (the line for the player, what "still working" says).
    # The minutes: setup-numbers.json. Each once, in this order
    $parts = @(
        @('^Build-KH2: making the music from the disc', "making the music from the disc ($($min.disc_music) minutes)", "still working: the music ($($min.disc_music) minutes)"),
        @('^convert: root motion', "animations ready, now the light effects ($($min.lights) minutes)", "still working: the light effects ($($min.lights) minutes)"),
        @('^convert: (?:fx: (?:ok|no fx)$|WARNING fx: )', "now the faces, motions and sounds ($($min.faces) minutes)", "still working: faces, motions and sounds ($($min.faces) minutes)"),
        @('^convert: run .*\\studiomdl\.exe', "now the models ($($min.models) minutes)", "still working: the models ($($min.models) minutes)"))
    $next = 0
    function Set-Beat([switch]$Part) { $beat.At = [DateTime]::UtcNow; if ($Part) { $beat.From = $beat.At } }
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Script) @StepArgs 2>&1 | ForEach-Object {
            $l = "$_"
            Log $l
            if ($l -match $FullWords) { $script:driveFull = $true }
            if ($l -match '^Build-KH2: WARNING (?:boss|enemy) \w+: .*; this build has no |^bosses and enemies: ') { $script:oneFailed = $true }   # (the second: boss\pickboss.py, files changed by a mod or not read: it fetches them again)
            for ($i = $next; $i -lt $parts.Count; $i++) {
                if ($l -match $parts[$i][0]) { $next = $i + 1; Write-Host "   $($parts[$i][1])"; $beat.Text = $parts[$i][2]; Set-Beat -Part; if ($i) { Tell-Part ($i + 1) 0 } else { Tell-Part 0 0.82 'now the music from the disc' }; break }
            }
            if ($l -match '^\[progress\] (\d+)/(\d+)') { $m1, $m2 = $Matches[1], $Matches[2]; Write-Host "   part $m1 of $m2 done"; Set-Beat -Part; if ($Ui) { Tell-Done $m1 $m2 ($l -split ' ')[2] } }
            elseif ($l -match '^recordall: (\d+) files\b') { $script:fxAll = " of $($Matches[1])" }
            elseif ($l -match '^FILE \S+\s+\S+\s+ok\b') { $script:fxDone++; Write-Host "   effects: $($script:fxDone)$($script:fxAll) ready"; Set-Beat -Part; if ($next -le 1) { Tell-Part 1 ($script:fxDone / [Math]::Max(1, 1.1 * [double]"0$($script:fxAll -replace '\D')")) "effects: $($script:fxDone)$($script:fxAll)" } }
            elseif ($l -match '^(?:convert: )?((?:glass platform|wall of fire|Twilight Town|bosses and enemies): .*)') { Write-Host "   $($Matches[1])"; Set-Beat }   # (the part goes on: its minutes too) builder\arena\glassbake.py, wallfx.py, town\picktown.py TELL, boss\pickboss.py: written for the player
            elseif ($l -match '\S') { $script:last = @($script:last + $l | Select-Object -Last 6) }
        }
        return $LASTEXITCODE
    } finally { $beat.Stop = $true; [void]$thread.EndInvoke($running); $thread.Dispose(); $ErrorActionPreference = $old }
}
function Stop-Failed([string]$What) {
    $all = [IO.File]::ReadAllText($LogFile)
    $kindOf = switch -regex ($all) { 'KH2 files differ|unsupported KH2 exe' { 'files'; break } 'unsupported PS2 disc' { 'disc'; break } 'heavy lock busy|Another .* setup is still running' { 'lock'; break } default { if ($all -match $FullWords) { 'space' } else { 'other' } } }
    $tip = if ($all -match 'KH2 files differ|unsupported KH2 exe') {
        @('Your Kingdom Hearts II files are not the original ones (a mod, or another version).', 'In Steam or the Epic Games Launcher, verify / repair the game''s files, then start Setup again.')
    } elseif ($all -match 'unsupported PS2 disc') {
        @('This disc image is not the supported one: KINGDOM HEARTS II FINAL MIX (Japan), SLPM-66675, version 1.01.')
    } elseif ($all -match 'heavy lock busy|Another .* setup is still running') {
        @('Another build is still running. Wait until it is done (or restart the PC), then start Setup again.')
    } elseif ($all -match $FullWords) {
        @('The drive is full. Free some space, then start Setup again: finished parts are kept, and it says how much room it needs.')
    } elseif ($all -match 'WinError (5|32|225|1260)\b|Errno 13\b|0x80070005|0x80070020|0x800700E1|PermissionDenied|UnauthorizedAccess') {
        @('Windows did not let Setup write or run a file. Close Garry''s Mod, check your antivirus'' quarantine, then start Setup again.')
    } else { @('Start Setup again: finished parts are kept. If it stops at the same place, send setup.log with your question.') }
    Tell 'failed' @{ page = $kindOf; what = "$What did not work."; tip = @($tip); last = @($script:last | ForEach-Object { "$_" }); log = $LogFile; changed = [bool]$swap }
    Stop-Setup -Page 'told' -Code 1 -Lines (@("$What did not work. The last messages were:") + @($script:last | ForEach-Object { "   $_" }) + @('', 'What to do:') + $tip + @("Details: $LogFile"))
}

# the drive was full while a part was made (Invoke-Step). By number: Windows' texts are in the player's language; the town's lines say it in our words (builder\town\safe.py why)
$FullWords = 'WinError (112|39)\b|Errno 28\b|0x80070070|0x80070027|Twilight Town: .*\bthe drive is full\b'
$script:driveFull = $false
$script:oneFailed = $false   # a boss or an enemy could not be made in step 1, or not with all its files: the build goes on without it, and the next Setup tries again

# ---------------------------------------------------------------- 3. build from KH2
Say
if ($built) { Say "Step 1 of 3: Sora's data is already built, nothing to do." }
else {
    Tell-Part 0 0
    Say "Step 1 of 3: building Sora's data from your game. This takes $(if ($PS2Iso) { $min.step1_disc } else { $min.step1_pc }) minutes. Please leave this window open."
    # a new GMODHearts version: every step again (sorabuild only knows that a step ran, not with which code)
    $done = "$bake.work\done"
    if (-not (Test-Path -LiteralPath $keyFile) -or [IO.File]::ReadAllText($keyFile).Trim() -ne "work $key") {
        Remove-Tree $done   # (Get-BuildRefusal: the work tree is ours)
        [IO.File]::WriteAllText($keyFile, "work $key")
    }
    $a = if ($PS2Iso) { @('-PS2Iso', $PS2Iso, '-FacesFrom', $(if ($FacesFrom) { $FacesFrom } else { 'none' })) } else { @('-KH2', $KH2) }
    if ($NoMusic) { $a += @('-Music', 'none') }
    if ((Invoke-Step 'Build-KH2.ps1' ($a + @('-Out', $bake, '-Work', "$bake.work", '-Kit', $Kit))) -ne 0) { Stop-Failed 'Building Sora''s data' }
    [IO.File]::WriteAllText($keyFile, $(if ($oneFailed) { "work $key" } else { $key }))   # ("work": not finished, the next Setup runs step 1 again: sorabuild skips what is done, but Build-KH2 names most steps, and a named one always runs: about the whole time again)
    Log "wrote $bake"
}

# ---------------------------------------------------------------- 4. Garry's Mod models, textures, sounds, effects
Tell-Part 1 0
# into a folder of ours, not into the addon: the converter empties its output folders, and the addon may hold the player's files
Say "Step 2 of 3: making the Garry's Mod models, textures, sounds and effects. This takes $($min.step2) minutes."
$stage = Join-Path $gmWork 'addon'
try { Remove-Tree $stage }   # (Get-FolderRefusal: $gmWork is ours)
catch { $script:last = @($_.Exception.GetBaseException().Message); Log "error: $(Get-ErrorText $_)"; Stop-Failed "Emptying $stage" }
$a = @('-GMod', $GMod, '-Bake', $bake, '-Kit', $Kit, '-Work', $gmWork, '-Out', $stage)
if ($KH2) { $a += @('-KH2', $KH2) }
if ((Invoke-Step 'Convert-Sora.ps1' $a) -ne 0) { Stop-Failed "Making the Garry's Mod files" }
foreach ($f in 'models\kh2sora\sora_body.mdl', 'lua\kh2sora\gen\combat.lua') {
    if (-not (Test-Path -LiteralPath (Join-Path $stage $f))) { $script:last = @("missing: $stage\$f"); Stop-Failed "Making the Garry's Mod files" }
}

# ---------------------------------------------------------------- 5. everything into the addon folder
Tell-Part 5 0
Say "Step 3 of 3: copying the addon into Garry's Mod."
$ListHead = '# GMODHearts Setup: the files it put here and their sha256. It deletes or replaces only these, and only while they are unchanged.'
$isList = '^' + [regex]::Escape($ListHead)
function Get-Sha([string]$F) { return (Get-FileHash -Algorithm SHA256 -LiteralPath $F).Hash.ToLowerInvariant() }
$ours = @{}   # "<rel> <sha256>" of every file an earlier Setup put here
if (Test-FirstLine $listFile $isList) {
    foreach ($l in [IO.File]::ReadAllLines($listFile)) { if ($l -match '^([0-9a-f]{64}) (.+)$') { $ours["$($Matches[2]) $($Matches[1])"] = 1 } }
}
function Save-List($Files) {   # written beside the old list, then put in its place in one go
    $new = "$listFile.new"
    if ([IO.File]::Exists($new) -and -not (Test-FirstLine $new $isList)) { Save-Own (Get-Rel $new $addon) }
    if ([IO.File]::Exists($new)) { Remove-OneFile $new }
    [IO.File]::WriteAllLines($new, [string[]](@($ListHead) + @($Files | Sort-Object | ForEach-Object { $_.Substring($_.Length - 64) + ' ' + $_.Substring(0, $_.Length - 65) })))
    if ([IO.File]::Exists($listFile)) {
        [IO.File]::SetAttributes($listFile, [IO.FileAttributes]::Normal)
        [IO.File]::Replace($new, $listFile, [NullString]::Value)
    } else { [IO.File]::Move($new, $listFile) }
}
# a copy of the player's file in $keepDir before Setup takes its place (never over an earlier copy)
$script:aside = 0
function Save-Own([string]$Rel) {
    $from = Join-Path $addon $Rel; $to = Join-Path $keepDir $Rel; $n = 1
    while ([IO.File]::Exists($to)) { if ((Get-Sha $to) -eq (Get-Sha $from)) { $script:aside++; return }; $n++; $to = (Join-Path $keepDir $Rel) + ".$n" }
    [void][IO.Directory]::CreateDirectory((Split-Path $to))
    [IO.File]::Copy($from, $to)
    $script:aside++; Log "your file $from was copied to $to"
}
function Test-LinkOnWay([string]$File) {   # a link at $File or between it and the addon folder
    for ($p = $File; $p.Length -ge $addon.Length; $p = Split-Path $p) { if (Test-IsLink $p) { return $true } }
    return $false
}
$swap = $false
# the town's map is new to this Garry's Mod: GMODHearts is there, but not the map, or none of the town's tables (an update that broke off half way)
$townMap = 'maps\gm_twilight_town.bsp'
$townNew = ($code -contains $townMap) -and (Test-FirstLine $listFile $isList) -and
    -not ((Test-Path -LiteralPath (Join-Path $addon $townMap)) -and (Test-Path -Path ([Management.Automation.WildcardPattern]::Escape("$addon\lua\kh2sora\gen") + '\town_*.lua')))
try {
    Assert-NotRealUserPath $addon
    [void][IO.Directory]::CreateDirectory($addon)
    $from = @{}; $new = @{}
    foreach ($f in @(Get-TreeFiles $stage)) { $from[(Get-Rel $f $stage)] = $f }
    foreach ($rel in $code) { $from[$rel] = Join-Path $src $rel }
    foreach ($rel in $from.Keys) { $new[$rel] = Get-Sha $from[$rel] }
    foreach ($rel in $stale) { Log "left out, of an older version: $src\$rel" }
    $now = @($new.Keys | ForEach-Object { "$_ $($new[$_])" })
    # first a whole copy of what changes, next to the addons folder; the installed addon stays as it is until all of it is there
    $todo = @(); $bytes = [long]0
    foreach ($rel in @($new.Keys | Sort-Object)) {
        $to = Join-Path $addon $rel
        if (Test-LinkOnWay $to) { throw "$to is behind a link: nothing is written through links" }
        if ([IO.File]::Exists($to) -and (Get-Sha $to) -eq $new[$rel]) { Log "already there: $to"; continue }
        $todo += $rel; $bytes += (New-Object IO.FileInfo($from[$rel])).Length
    }
    Remove-Tree $next   # (Get-FolderRefusal: ours, or not there)
    $d, $free = Get-Drive $GMod
    if ($free -lt ($bytes / 1GB + 0.1)) { Stop-Setup @(("There is too little free space on drive {0} ({1:N1} GB free, {2:N1} GB needed). The installed addon was not changed." -f $d, $free, ($bytes / 1GB + 0.1)), 'Free some space, then start Setup again: finished parts are kept.') -Page 'space' }
    [void][IO.Directory]::CreateDirectory($next); Set-BuildMark $next
    foreach ($rel in $todo) {
        $to = Join-Path $next $rel
        [void][IO.Directory]::CreateDirectory((Split-Path $to)); [IO.File]::Copy($from[$rel], $to); [IO.File]::SetAttributes($to, [IO.FileAttributes]::Normal)
        if ((Get-Sha $to) -ne $new[$rel]) { throw "$to was not copied correctly" }
    }
    while (Test-GameRuns) {
        if ($Ui) { Tell 'wait' @{ on = $true }; Log 'waiting for Garry''s Mod to be closed'; while (Test-GameRuns) { Start-Sleep -Milliseconds 700 }; Tell 'wait' @{ on = $false }; continue }
        if (-not $Ask) { Remove-Tree $next; Stop-Setup @("Garry's Mod (or its server) is running. The installed addon was not changed.", 'Close it, then start Setup again: finished parts are kept.') }
        Say "Garry's Mod (or its server) is running. Close it, then press Enter here."
        [void](Read-Host)
    }
    # one file that another program holds open would stop the change in the middle, when the old models are already gone: each is asked for first. A virus
    # scanner lets go after a moment, so a few tries
    $held = @($todo)
    for ($n = 1; ; $n++) {
        $held = @($held | Where-Object {
            $f = Join-Path $addon $_
            if (-not [IO.File]::Exists($f)) { return $false }
            try { [IO.File]::Open($f, 'Open', 'Read', 'None').Close(); $false } catch { $true }
        })
        if (-not $held.Count) { break }
        if ($n -ge 10) {
            Remove-Tree $next; foreach ($rel in $held) { Log "held open: $addon\$rel" }
            Stop-Setup @("Another program holds a file of the installed addon open: $(Join-Path $addon $held[0])$(if ($held.Count -gt 1) { " (and $($held.Count - 1) more, see $LogFile)" })", 'The installed addon was not changed.',
                "Close the program (a virus scanner, a backup, a model viewer or Explorer's preview, for example) or wait a moment, then start Setup again: finished parts are kept.") -Page 'held'
        }
        Start-Sleep -Milliseconds 500
    }
    Set-CopyLock
    $swap = $true   # from here on the addon changes: files are only renamed, which takes seconds
    if ([IO.File]::Exists($listFile) -and -not (Test-FirstLine $listFile $isList)) { Save-Own (Get-Rel $listFile $addon) }
    Save-List (@($ours.Keys) + @($now | Where-Object { -not $ours[$_] }))   # first: a Setup stopped in the middle still knows its files

    # files of an older version: deleted only when listed and unchanged
    foreach ($k in @($ours.Keys)) {
        $rel = $k.Substring(0, $k.Length - 65); $f = Get-FullPath (Join-Path $addon $rel)
        if ($new.ContainsKey($rel) -or -not (Test-UnderPath $f $addon) -or -not [IO.File]::Exists($f) -or (Test-LinkOnWay $f)) { continue }
        if ((Get-Sha $f) -eq $k.Substring($k.Length - 64)) { Remove-OneFile $f; Log "removed $f" }
    }
    $own = @(Get-TreeFiles $addon | ForEach-Object { Get-Rel $_ $addon } | Where-Object { -not $new.ContainsKey($_) -and $_ -notlike 'gmodhearts-setup.txt*' })
    foreach ($rel in $own) { Log "kept, not from Setup: $addon\$rel" }
    if ($own.Count) { Say-Note "   $($own.Count) file(s) in $addon are not from Setup and stay: $(@($own | Select-Object -First 3) -join ', ')$(if ($own.Count -gt 3) { ', ... (all in setup.log)' })" }

    # the game asks for a model's .mdl alone: an old one goes before anything new comes, a new one comes last (this window may be closed in the middle)
    $todo = @($todo | Where-Object { $_ -notlike '*.mdl' }) + @($todo | Where-Object { $_ -like '*.mdl' })
    foreach ($rel in @($todo | Where-Object { $_ -like '*.mdl' })) {
        $to = Join-Path $addon $rel
        if (-not [IO.File]::Exists($to) -or (Test-LinkOnWay $to)) { continue }
        if (-not $ours["$rel $(Get-Sha $to)"]) { Save-Own $rel }
        if ([IO.File]::Exists($to)) { Invoke-Patient { Remove-OneFile $to } }
        Log "away first: $to"
    }
    foreach ($rel in $todo) {
        $to = Join-Path $addon $rel
        if (Test-LinkOnWay $to) { throw "$to is behind a link: nothing is written through links" }
        if ([IO.File]::Exists($to)) {
            $sha = Get-Sha $to
            if (-not $ours["$rel $sha"]) { Save-Own $rel }
            Invoke-Patient { Remove-OneFile $to }   # not written over: that would change a hard-linked file somewhere else too
        }
        [void][IO.Directory]::CreateDirectory((Split-Path $to))
        Invoke-Patient { [IO.File]::Move((Join-Path $next $rel), $to) }
        Log "wrote $to"
    }
    Save-List $now
    Remove-Tree $next
    if ($script:aside) { Say-Note "   $($script:aside) of Setup's files had been changed by you and were replaced: your versions are in $keepDir" }
} catch {
    $script:last = @($_.Exception.GetBaseException().Message)
    Log "error: $(Get-ErrorText $_)"
    try { if (-not (Get-FolderRefusal $next 'mark')) { Remove-Tree $next } } catch {}
    $script:last += $(if ($swap) { 'The installed addon is now partly old and partly new: start Setup again, that repairs it.' } else { 'The installed addon was not changed.' })
    Stop-Failed "Copying into $addon"
}

if ($watch.Copy) { Tell-Part 5 0.9 }
# the controller file is optional: whatever happens here, Sora still works with keyboard and mouse
if (Test-Path -LiteralPath $padSrc) {
    try {
        $skip = Get-PadSkip
        if ($skip) { if ($skip -like 'already there*') { Say "   controller file: $skip" } else { Say-Note "   controller file: $skip" } }
        else {
            Assert-NotRealUserPath $padDst
            [void][IO.Directory]::CreateDirectory($padDir)
            if ([IO.File]::Exists($padDst)) { Remove-OneFile $padDst }   # (Get-PadSkip: an older one of ours)
            [IO.File]::Copy($padSrc, $padDst)
            Log "wrote $padDst"
            Say "   controller file installed: $padDst"
        }
    } catch { Say-Note "   controller file: could not be installed ($($_.Exception.GetBaseException().Message)). Sora works without it." }
    if (-not (Test-Path -LiteralPath (Join-Path $GMod 'gmod_win64.exe'))) {
        Say-Note "   A controller needs the 64-bit Garry's Mod: in Steam, right-click Garry's Mod > Properties > Betas > x86-64. Keyboard and mouse work without it."
    }
}

Say
Say "Setup done: GMODHearts built into $addon"
$gen = "$addon\lua\kh2sora\gen"
$noFx = -not (Test-Path -LiteralPath "$gen\fx.lua")
if ($noFx) { Say-Note "(The Keyblade light effects could not be made; Sora plays without them. Details: $LogFile)" }
# forms whose failure does not stop the build (Build-KH2.ps1 $OptForms): say which one this build lacks
$opt = [regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\Build-KH2.ps1"), '(?m)^\$OptForms = @\(([^)]*)\)').Groups[1].Value
$lack = @([regex]::Matches($opt, "'(\w+)'") | ForEach-Object { $_.Groups[1].Value } | Where-Object { -not (Test-Path -LiteralPath "$addon\lua\kh2sora\gen\$(if ($_ -eq 'roxas') { $_ } else { "${_}_combat" }).lua") } |
    ForEach-Object { if ($_ -eq 'roxas') { 'the Roxas skin'; return }; $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) + ' Form' })
# the world costumes (Build-KH2.ps1 $CostumeName): the converter makes all 28 models of one, or none (builder\gmod\costumes.py)
$row = [regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\Build-KH2.ps1"), '(?m)^\$CostumeName = @\{([^}]*)\}').Groups[1].Value
$noCos = @([regex]::Matches($row, "'(\w+)' = '([^']+)'") | Where-Object { -not (Test-Path -LiteralPath "$addon\models\kh2sora\costume\$($_.Groups[1].Value)\sora_body.mdl") } | ForEach-Object { $_.Groups[2].Value })
# what belongs to a costume that is there: its Keyblades' colours (pictures kbw_<world>_*, Build-KH2.ps1 $CostumeKbName) and its own voice ($CostumeVoice)
$noKb = @(); $noVoice = @()
$bk = [IO.File]::ReadAllText("$PSScriptRoot\Build-KH2.ps1")
$cosNames = @{}; foreach ($m in [regex]::Matches($row, "'(\w+)' = '([^']+)'")) { $cosNames[$m.Groups[1].Value] = $m.Groups[2].Value }
foreach ($m in [regex]::Matches([regex]::Match($bk, '(?m)^\$CostumeKbName = @\{([^}]*)\}').Groups[1].Value, "'(\w+)' = '([^']+)'")) {
    $words = $m.Groups[2].Value
    $worn = @($cosNames.Values | Where-Object { $words.Contains($_) -and $noCos -notcontains $_ })
    if ($worn.Count -and -not (Get-ChildItem -LiteralPath "$addon\materials\models\kh2sora" -Filter "kbw_$($m.Groups[1].Value)_*.vmt" -ErrorAction SilentlyContinue | Select-Object -First 1)) { $noKb += $words }
}
foreach ($m in [regex]::Matches([regex]::Match($bk, '(?m)^\$CostumeVoice = @\(([^)]*)\)').Groups[1].Value, "'(\w+)'")) {
    $k = $m.Groups[1].Value
    if ($cosNames[$k] -and $noCos -notcontains $cosNames[$k] -and -not (Get-ChildItem -LiteralPath "$addon\sound\kh2sora\$k" -Filter '*.wav' -ErrorAction SilentlyContinue | Select-Object -First 1)) { $noVoice += $cosNames[$k] }
}
# the bosses, by the builder's own list (builder\boss\roster.py, asked with the kit's python): who is not there, who has no model, whose own weapons have none, and who
# lacks light effects, his own or his weapons' (gen\fxdrive.lua names each one as "<prefix>.<number>"). No prefix = his effects are not recorded in this version: no word
$noBoss = @(); $noLook = @(); $noArm = @(); $noLight = @(); $asked = $true
$noMob = @(); $noMobLook = @(); $noMobLight = @()   # the Heartless and Nobodies (roster.MOBS), the same way
$banks = @()   # who is there, and his sound files (boss\pickboss.py MORE)
try {
    $query = 'import sys; sys.path.insert(0, sys.argv[1]); from boss import pickboss, roster; [print(''boss'' if n in roster.names() else ''mob'', n, '',''.join((*b.hands, *b.kin)) or ''-'', '',''.join(m for m in pickboss.MORE.get(n, ()) if m.endswith(''.scd'')) or ''-'', *((b.fx, *b.fx_hands.values(), *(roster.KIN[o].fx for o in b.kin.values())) if b.keep else ())) for n, b in roster.BOSSES.items()]'
    $rows = @(& (Join-Path $Kit 'python\python.exe') -I -B -c $query (Join-Path $Repo 'builder') 2>$null | Where-Object { $_ -match '^(boss|mob) \w' })
    if (-not $rows.Count) { throw 'no answer' }
    $lights = if (Test-Path -LiteralPath "$gen\fxdrive.lua") { [IO.File]::ReadAllText("$gen\fxdrive.lua") } else { '' }
    foreach ($row in $rows) {
        $kindOf, $b, $hands, $scd, $files = $row.Trim() -split ' '
        $name = $b.Substring(0, 1).ToUpperInvariant() + $b.Substring(1)
        if (Test-Path -LiteralPath "$gen\boss_$b.lua") { $banks += , @("the $(if ($kindOf -eq 'mob') { 'enemy' } else { 'boss' }) $name", @($scd -split ',' | Where-Object { $_ -ne '-' })) }
        if ($kindOf -eq 'mob') {
            if (-not (Test-Path -LiteralPath "$gen\boss_$b.lua")) { $noMob += $name; continue }
            if (-not (Test-Path -LiteralPath "$addon\models\kh2sora\boss\$b.mdl")) { $noMobLook += $name }
            if (@($files | Where-Object { $_ -and -not $lights.Contains("`"$_.") }).Count) { $noMobLight += $name }
            continue
        }
        if (-not (Test-Path -LiteralPath "$gen\boss_$b.lua")) { $noBoss += $name; continue }
        if (-not (Test-Path -LiteralPath "$addon\models\kh2sora\boss\$b.mdl")) { $noLook += $name }   # (compile.py: a model that fails costs the look alone)
        $noArm += @($hands -split ',' | Where-Object { $_ -ne '-' -and -not (Test-Path -LiteralPath "$addon\models\kh2sora\boss\${b}_$_.mdl") } | ForEach-Object { "${b}_$_" })
        if (@($files | Where-Object { $_ -and -not $lights.Contains("`"$_.") }).Count) { $noLight += $name }
    }
} catch { $asked = $false; Log "the list of bosses could not be read: $($_.Exception.GetBaseException().Message)" }
# a file of the finished addon for the lines below; $null = it is there and cannot be read (an antivirus holds it): nobody says then that something is missing, and Setup goes on
function Read-Made([string]$MadeFile) {
    try { return (Invoke-Patient { [IO.File]::ReadAllText($MadeFile) }) } catch { Log "$MadeFile could not be read: $($_.Exception.GetBaseException().Message)"; return $null }
}
# the sounds of each boss and enemy: gen\sounds.lua names every clip by its file, theirs in its line "boss=" (builder\gmod\sounddata.py boss_section). No such file: a build without
# any sound data, not his alone: no word
$noSnd = [ordered]@{ 'no sounds' = @(); 'no sound effects' = @(); 'no voice' = @() }
$heard = if (Test-Path -LiteralPath "$gen\sounds.lua") { Read-Made "$gen\sounds.lua" } else { $null }
if ($heard) {
    $heard = [regex]::Match($heard, '(?m)^boss=.*$').Value
    foreach ($k in $banks) {
        $lost = @($k[1] | Where-Object { -not $heard.Contains("/$_#") })
        if ($lost.Count) { $noSnd[$(if ($lost.Count -eq $k[1].Count) { 'no sounds' } elseif ($lost[0] -match '^se\d') { 'no sound effects' } else { 'no voice' })] += $k[0] }
    }
}
# the bosses' arenas: one file, an entry for each that could be made (builder\gmod\arenadata.py)
$arenas = if (Test-Path -LiteralPath "$gen\arena.lua") { Read-Made "$gen\arena.lua" } else { '' }
$noArena = @(@('roxas', 'glass platform', 'Roxas'), @('axel', 'room', 'Axel') | Where-Object { $null -ne $arenas -and $arenas -notmatch "[{,]$($_[0])=\{" })
# .. and the large ones, each in one of its own (builder\gmod\arenadata.py OWN); only a build that has the boss can miss his
foreach ($n in 'sephiroth', 'saix', 'xaldin', 'xigbar', 'larxene') { if ((Test-Path -LiteralPath "$gen\boss_$n.lua") -and -not (Test-Path -LiteralPath "$gen\arena_$n.lua")) { $noArena += , @($n, 'room', ($n.Substring(0, 1).ToUpperInvariant() + $n.Substring(1))) } }
# Twilight Town, by the builder's own list of areas (builder\town\areas.py): '' = whole or not all known, else what is missing, in one line for the player
$townGone = ''
$townHas = @(Get-ChildItem -LiteralPath $gen -File -Filter 'town_*.lua' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*_pic*.lua' }).Count
if ($townHas) {
    $query = 'import sys; sys.path.insert(0, sys.argv[1]); from town import areas; [print(''area'', a.key, a.name) for a in areas.AREAS.values()]'
    $noGround = @(); $noPics = @(); $rows = @()
    function Test-TownPictures([string]$Key) {   # gen\town_<key>_pic.lua and, when it says parts=<n>, its files _1 .. _n, or with pack=1 its one file in data_static (builder\gmod\towndata.py)
        $head = "$gen\town_${Key}_pic.lua"
        if (-not (Test-Path -LiteralPath $head)) { return $false }
        $text = "$(Read-Made $head)"
        if ($text -match '[{,]pack=1[,}]') { return (Test-Path -LiteralPath "$addon\data_static\kh2sora\town\$Key.dat") }
        $m = [regex]::Match($text, '[{,]parts=(\d{1,3})[,}]')
        for ($i = 1; $m.Success -and $i -le [int]$m.Groups[1].Value; $i++) { if (-not (Test-Path -LiteralPath "$gen\town_${Key}_pic_$i.lua")) { return $false } }
        return $true
    }
    try {   # (python's words on stderr end a script under 'Stop', in spite of 2>$null: PS 5.1)
        $rows = @(& (Join-Path $Kit 'python\python.exe') -I -B -c $query (Join-Path $Repo 'builder') 2>$null | Where-Object { $_ -match '^area \w+ \S' })
        if (-not $rows.Count) { throw 'no answer' }
    } catch { $asked = $false; Log "the list of Twilight Town's areas could not be read: $($_.Exception.GetBaseException().Message)" }
    foreach ($row in $rows) {
        $null, $k, $name = $row.Trim() -split ' ', 3
        if (-not (Test-Path -LiteralPath "$gen\town_$k.lua")) { $noGround += "the $name" } elseif (-not (Test-TownPictures $k)) { $noPics += "the $name" }
    }
    foreach ($k in @($noGround | ForEach-Object { "$_ could not be made" }) + @($noPics | ForEach-Object { "$_ has no pictures" })) { Log "Twilight Town: $k" }
    function Join-Places($Names) { if ($Names.Count -le 3) { $Names -join ' and ' } else { "$($Names[0]), $($Names[1]) and $($Names.Count - 2) more places" } }   # (all of them: setup.log)
    $townGone = @($(if ($noGround) { "$(Join-Places $noGround) could not be made" }), $(if ($noPics) { "$(Join-Places $noPics) $(if ($noPics.Count -eq 1) { 'has no pictures and is' } else { 'have no pictures and are' }) shown in plain colours" }) | Where-Object { $_ }) -join ', and '
    if ($townGone) { $townGone = "Twilight Town: $townGone" }
} else { $townGone = 'Twilight Town could not be made: on its map gm_twilight_town there is only a plain floor' }
$noBoard = -not (Test-Path -LiteralPath "$gen\board.lua")   # KH2's skateboard (builder\gmod\board.py)
# "everything else works" only when one part alone is missing: each line below is one, so are the light effects above, KH2's screen and a list of bosses or areas nobody could read
$gone = @($noFx, $lack, $noBoss, $noLook, $noArm, $noLight, $noMob, $noMobLook, $noMobLight, $noSnd['no sounds'], $noSnd['no sound effects'], $noSnd['no voice'], (-not (Test-Path -LiteralPath "$gen\hud.lua")), (-not $asked), $noBoard, $townGone | Where-Object { $_ }).Count + $noArena.Count + $noCos.Count + $noKb.Count + $noVoice.Count
$rest = if ($gone -le 1) { 'everything else works' } else { '' }
$also = if ($rest) { "; $rest" } else { '' }
# the costumes' files are asked for one by one: one that a mod has changed is left out, and building again alone does not help
# (a full drive while the parts were made is the likely reason for whatever is missing, not the certain one: each line says that first and keeps its other hint)
$free1 = if ($driveFull) { 'The drive was probably full: free some space first. ' } else { '' }
$else1 = if ($driveFull) { "${free1}If that does not help, " } else { '' }
function Join-Hint([string]$Hint) { return $else1 + $(if ($else1) { $Hint.Substring(0, 1).ToLowerInvariant() + $Hint.Substring(1) } else { $Hint }) }
$changed = Join-Hint $(if ($PS2Iso) { 'The disc image may be changed or incomplete: then make it again from your disc first.' } else { "The game's files may be changed or incomplete, for example by a mod: then let your launcher verify or repair the game first." })
if ($lack) { Say-Note "($($lack -join ', ') could not be made$also. ${free1}To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
if ($noCos) {
    $s, $it = if ($noCos.Count -gt 1) { 's', 'them' } else { '', 'it' }
    Say-Note "(The costume$s of $($noCos -join ', ') could not be made$also. Who wears $it is drawn as normal Sora. $changed To try again, delete the folder $Work and start Setup again. Details: $LogFile)"
}
foreach ($w in $noKb) { Say-Note "(No own colours for ${w}: they keep their normal ones$also. $changed To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
foreach ($w in $noVoice) { Say-Note "(No own voice for the costume of ${w}: Sora speaks as always$also. $changed To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
if ($noBoss) { Say-Note "(The boss fight against $($noBoss -join ', ') could not be made$also. $changed To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
if ($noLook) { Say-Note "(The look of the boss $($noLook -join ', ') could not be made: in that fight you see a stand-in figure. ${free1}To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
if ($noArm) { Say-Note "(The look of the boss's own weapons $($noArm -join ', ') could not be made: when they fight for you, you do not see them. ${free1}To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
# (starting again is enough: Convert-Sora makes the look and the effects each time, and step 1 is not finished without one of them, $oneFailed)
function Join-Mobs($Names) { return "enem$(if ($Names.Count -gt 1) { 'ies' } else { 'y' }) $($Names -join ', ')" }
$againMob = "${free1}To try again, start Setup again. If that does not help, delete the folder $Work first. Details: $LogFile)"
if ($noMob) { Say-Note "(Of the Heartless and Nobodies, $($noMob -join ', ') could not be made$also. $changed To try again, start Setup again. If that does not help, delete the folder $Work first. Details: $LogFile)" }
if ($noMobLook) { Say-Note "(The look of the $(Join-Mobs $noMobLook) could not be made: you see a stand-in figure. $againMob" }
if ($noMobLight) { Say-Note "(Light effects of the $(Join-Mobs $noMobLight) are missing; $(if ($noMobLight.Count -gt 1) { 'they fight' } else { 'it fights' }) without them. $againMob" }
foreach ($k in $noSnd.Keys) {   # (starting again is enough: pickboss.py fetches the files again)
    $w = $noSnd[$k]; if (-not $w.Count) { continue }
    $w = if ($w.Count -gt 1) { "$($w[0..($w.Count - 2)] -join ', ') and $($w[-1])" } else { $w[0] }
    $why = if ($driveFull) { '' } else { ", because a sound file is missing or changed in your $(if ($PS2Iso) { 'disc image' } else { 'KH2' })" }
    $first = if ($PS2Iso) { 'Make the image again from your disc' } else { 'Let your launcher verify or repair the game' }
    Say-Note "(T$($w.Substring(1)) will have $k$why$also. ${free1}$first, then start Setup again. If that does not help, delete the folder $Work first. Details: $LogFile)"
}
if ($noBoard) { Say-Note "(KH2's skateboard could not be made$also. $changed To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
$works = if ($rest) { 'the fight and everything else work' } else { 'the fight works without them' }
if ($noLight) { Say-Note "(Light effects of the boss $($noLight -join ', ') are missing; $works. ${free1}To try again, start Setup again. If they are still missing then, delete the folder $Work first. Details: $LogFile)" }
foreach ($a in $noArena) {
    Say-Note "(KH2's $($a[1]) for the fight against $($a[2]) could not be made; that fight takes place on the normal map$(if ($rest) { ", $rest" }). $(Join-Hint "Another program may have held one of its files, or the game's files are changed or incomplete.") To try again, delete the folder $Work and start Setup again. Details: $LogFile)"
}
if ($townGone) {
    $where = "check your game's files (Epic: Manage > Verify; Steam: Properties > Installed Files) or your disc image"
    if ($driveFull) { Say-Note "($townGone$also. The drive was probably full. To try again, free some space, delete the folder $Work and start Setup again. If that does not help, $where. Details: $LogFile)" }   # (builder\town\safe.py why)
    else { Say-Note "($townGone$also. A file of it is missing or changed in your game, another program held one, or the drive was full. C$($where.Substring(1)). To try again, delete the folder $Work and start Setup again. Details: $LogFile)" }
}
$init = "$(Read-Made "$addon\lua\autorun\kh2sora_init.lua")"
if ($townNew -and $townHas) {
    Say-Note ("New: Twilight Town. Kingdom Hearts II's town is now a map of its own: start a game on gm_twilight_town." +
        $(if ($init -match 'CreateConVar\("kh2sora_feature_town", "0"') { ' It is still switched off: the host switches it on in Utilities > GMODHearts > Open GMODHearts settings > "Features on / off" > "Twilight Town map".' }))
}
Say "Now start Garry's Mod, start a game, hold Q and choose Utilities > GMODHearts > Become Sora."
# parts that this version leaves off: read from the addon itself ($init), so the list follows its defaults
$off = @(foreach ($f in @('hud', "KH2's command menu and gauges"), @('drive', 'Drive Forms'), @('abilities_a', 'ground abilities'), @('master', 'Master Form, needs Drive'), @('keyblades', 'the other Keyblades'), @('items', 'items')) {
    if ($f[0] -eq 'hud' -and -not (Test-Path -LiteralPath "$addon\lua\kh2sora\gen\hud.lua")) { continue }   # the screen could not be made from this game
    if ($init -match ('CreateConVar\("kh2sora_feature_' + $f[0] + '", "0"')) { "  kh2sora_feature_$($f[0]) 1   ($($f[1]))" }
})
if ($off -and (Test-Path -LiteralPath "$addon\lua\kh2sora\core\hostset.lua")) {   # the settings page has switches for them
    Say 'Some parts are still switched off. The host switches them on in the game: Utilities > GMODHearts > Open GMODHearts settings > "Features on / off".'
} elseif ($off) {
    Say 'Some parts are still switched off. To switch one on, the host types its line into the console (a server: its own console):'
    $off | ForEach-Object { Say $_ }
}
$size = (Get-ChildItem -LiteralPath $Work -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1GB
Say ("You may delete the folder $Work ({0:0.0} GB): Sora does not need it. The next Setup, for example for an update, then builds everything again and takes longer." -f $size)
Say 'For your own Steam Deck: put in a USB stick or SD card and type Setup.cmd -Deck "E:\" (its drive letter). That makes a copy with everything the Deck needs.'
Tell 'done' @{ addon = $addon; work = $Work; gb = $size.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture); log = $LogFile }
exit 0
