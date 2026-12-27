# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools\tests\SetupUi.Tests.ps1
# What Setup.ps1 tells its window (-Ui: lines "@@<percent-encoded JSON>"), and that it stops when the window asks for it or is gone, but never in the middle of the copy.
. "$PSScriptRoot\SetupFixture.ps1"
function Start-Ui([string[]]$More, [int]$Window = $PID) {   # Setup as the window starts it: { P, Lines, Stop }
    $name = [guid]::NewGuid().ToString('N'); $ev = New-Object Threading.EventWaitHandle $false, 'ManualReset', "Local\GMODHeartsStop-$name"
    $i = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', ("-NoProfile -ExecutionPolicy Bypass -File `"$setup`" -Ui $Window/$name " + (@($More | ForEach-Object { if ($_ -match '^-\w+$') { $_ } else { "`"$_`"" } }) -join ' '))
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardInput = $true
    $p = [Diagnostics.Process]::Start($i); $p.StandardInput.Close()
    return @{ P = $p; Stop = $ev; Raw = New-Object Collections.ArrayList; Told = New-Object Collections.ArrayList; Task = $p.StandardOutput.ReadLineAsync(); End = $false }
}
function Read-Ui($S) {   # what came so far
    while (-not $S.End -and $S.Task.IsCompleted) {
        $l = $S.Task.Result; if ($null -eq $l) { $S.End = $true; break }
        [void]$S.Raw.Add($l); if ($l.StartsWith('@@')) { [void]$S.Told.Add(([Uri]::UnescapeDataString($l.Substring(2)) | ConvertFrom-Json)) }
        $S.Task = $S.P.StandardOutput.ReadLineAsync()
    }
}
function Wait-Told($S, [string]$T, [double]$Seconds = 25) { return (Wait-For { Read-Ui $S; $S.Told | Where-Object { $_.t -eq $T } | Select-Object -First 1 } $Seconds) }
function Complete-Ui($S, [double]$Seconds = 40) { [void](Wait-For { Read-Ui $S; $S.End } $Seconds); if (-not $S.P.WaitForExit(3000)) { $S.P.Kill(); return 'still running' }; return $S.P.ExitCode }
function Get-Told($S, [string]$T) { return , @($S.Told | Where-Object { $_.t -eq $T }) }
function Show-Ui($S) { return ($S.Raw -join "`n") }
try {
    New-Pc
    # ---- the preview
    $num = [IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json
    function Room($K) { $s = 0; foreach ($n in $num.$K.peak_gb, $num.$K.addon_gb) { $s += [Math]::Floor($n * $num.margin * 10 + 0.5) / 10 }; return $s.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }   # as Setup.ps1 Get-Asked
    $s = Start-Ui @('-WhatIf'); $c = Complete-Ui $s; $f = (Get-Told $s 'found')[0]
    Check 'found: both games, with the letters of their folders' ($c -eq 0 -and $f.kh -eq $kh2 -and $f.gmod -eq $gmod -and $f.kind -eq 'pc') (Show-Ui $s)
    Check 'found: the lines for the window are plain ASCII' (-not @($s.Raw | Where-Object { $_.StartsWith('@@') -and $_ -match '[^\x21-\x7E]' }).Count)
    Check 'found: new here, nothing built yet, minutes and room from setup-numbers.json' ($f.update -eq $false -and $f.built -eq $false -and $f.minutes -eq $num.minutes.whole -and $f.gb -eq (Room 'pc'))
    Check 'the preview writes nothing' (-not (Test-Path -LiteralPath "$pl\build") -and -not (Test-Path -LiteralPath $dst))
    $s = Start-Ui @('-WhatIf', '-PS2Iso', $iso); $c = Complete-Ui $s; $f = (Get-Told $s 'found')[0]
    Check 'found: a disc image' ($c -eq 0 -and $f.kind -eq 'disc' -and $f.iso -eq $iso -and $f.gb -eq (Room 'disc')) (Show-Ui $s)
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup -WhatIf 2>&1 | Out-String
    Check 'without -Ui no such line' ($o -match "Kingdom Hearts II:" -and $o -notmatch '@@')

    # ---- why it cannot start: one page each
    function Get-Stop([string[]]$More) { $script:s = Start-Ui $More; $script:c = Complete-Ui $script:s; return (Get-Told $script:s 'stop')[0] }
    $env:GMODSORA_GAME_FOLDERS = "$root\nosuch"; $x = Get-Stop @('-WhatIf')
    Check 'stop: no Kingdom Hearts II, and the Garry''s Mod that was found' ($c -eq 2 -and $x.page -eq 'kh2' -and $x.gmod -eq $gmod -and -not $x.kh -and $x.lines.Count -gt 0) (Show-Ui $s)
    $env:GMODSORA_GAME_FOLDERS = "$root\Epic Games"
    $x = Get-Stop @('-WhatIf', '-KH2', "$root\nosuch"); Check 'stop: a wrong folder for it' ($x.page -eq 'kh2' -and ($x.lines -join ' ').Contains("$root\nosuch")) (Show-Ui $s)
    $x = Get-Stop @('-WhatIf', '-PS2Iso', "$root\no.iso"); Check 'stop: the disc image is not there' ($x.page -eq 'iso') (Show-Ui $s)
    $x = Get-Stop @('-WhatIf', '-GMod', "$root\nosuch"); Check 'stop: a wrong Garry''s Mod' ($x.page -eq 'gmod' -and $x.kh -eq $kh2) (Show-Ui $s)
    $env:GMODSORA_STEAM_ROOT = "$root\none"; $x = Get-Stop @('-WhatIf'); Check 'stop: no Garry''s Mod' ($x.page -eq 'gmod') (Show-Ui $s); $env:GMODSORA_STEAM_ROOT = "$root\Steam"
    Move-Item -LiteralPath "$pl\kit\python\python.exe" "$pl\kit\python\away"; $x = Get-Stop @('-WhatIf'); Check 'stop: the kit lacks a file' ($x.page -eq 'kit') (Show-Ui $s); Move-Item -LiteralPath "$pl\kit\python\away" "$pl\kit\python\python.exe"
    $env:GMODSORA_FREE = "$root=1"; $x = Get-Stop @('-WhatIf'); Check 'stop: too little room, with the numbers' ($x.page -eq 'space' -and ($x.lines -join ' ') -match 'GB free') (Show-Ui $s); $env:GMODSORA_FREE = $null
    $env:OneDriveConsumer = $root; $s = Start-Ui @('-WhatIf'); $c = Complete-Ui $s
    Check 'found: the folder is in OneDrive' ($c -eq 0 -and (Get-Told $s 'found')[0].cloud -eq $root) (Show-Ui $s)
    $x = Get-Stop @(); Check 'stop: in OneDrive nothing starts without the player''s yes, and nobody waits for a key' ($c -eq 2 -and $x.page -eq 'cloud' -and -not (Test-Path -LiteralPath "$pl\build")) (Show-Ui $s); $env:OneDriveConsumer = $null
    Copy-Item "$env:SystemRoot\System32\PING.EXE" "$gmod\gmod.exe"; $game = Start-Process "$gmod\gmod.exe" '-n 100 127.0.0.1' -WindowStyle Hidden -PassThru
    $x = Get-Stop @(); Check 'stop: Garry''s Mod is running' ($c -eq 2 -and $x.page -eq 'runs') (Show-Ui $s); $game.Kill(); $game.WaitForExit(); Start-Sleep -Milliseconds 300

    # ---- a whole run
    $s = Start-Ui @(); $c = Complete-Ui $s; $parts = Get-Told $s 'part'; $told = @($s.Told | ForEach-Object { $_.t })
    Check 'run: done, and where to' ($c -eq 0 -and $told[-1] -eq 'done' -and (Get-Told $s 'done')[0].addon -eq $dst -and (Get-Told $s 'done')[0].work -eq "$pl\build" -and (Test-Path -LiteralPath "$dst\models\kh2sora\sora_body.mdl")) (Show-Ui $s)
    Check 'run: its parts, each after the one before' (((@($parts | ForEach-Object { $_.stage }) | Select-Object -Unique) -join ',') -eq '0,1,2,3,4,5' -and (@($parts | ForEach-Object { $_.stage }) -join '') -eq (@($parts | ForEach-Object { $_.stage } | Sort-Object) -join '')) (Show-Ui $s)
    $p0 = @($parts | Where-Object { $_.stage -eq 0 } | ForEach-Object { [double]$_.frac }); Check 'run: within a part it only goes up' ($p0.Count -ge 3 -and ($p0 -join ' ') -eq (@($p0 | Sort-Object) -join ' ') -and $p0[-1] -lt 1) "$p0"
    Check 'run: from the copy on it is locked' (($told -join ',') -match '^(part,)+lock,((part|note),)*done$') ($told -join ',')
    Check 'run: what could not be made is told as a note' (@((Get-Told $s 'note') | Where-Object { $_.text -match 'Wisdom Form' }).Count -eq 1) (Show-Ui $s)
    Check 'run: setup.log has the same words as always, none of these lines' (([IO.File]::ReadAllText("$pl\build\setup.log")) -match 'Setup done' -and ([IO.File]::ReadAllText("$pl\build\setup.log")) -notmatch '@@')
    $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); $f = (Get-Told $s 'found')[0]
    Check 'found: an update, with the data kept' ($f.update -and $f.built -and $f.minutes -eq ([IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json).minutes.step2) (Show-Ui $s)

    # ---- the bosses and the Heartless and Nobodies: by their names, and the bar moves with each
    $names = 'form_wisdom', 'boss_roxas', 'boss_axel', 'boss_sephiroth', 'mob_shadow', 'mob_dusk', 'board'; [IO.File]::WriteAllLines("$pl\tools\progress.txt", [string[]]@($names | ForEach-Object { "[progress] 1/1 $_ 3.0 s" })); Remove-Item -LiteralPath "$pl\build" -Recurse
    $s = Start-Ui @(); $c = Complete-Ui $s; $x = @((Get-Told $s 'part') | Where-Object { $_.stage -eq 0 -and $_.say }); $says = @($x | ForEach-Object { $_.say }) -join ', '; $fr = @($x | Select-Object -Skip 1 -First 5 | ForEach-Object { [double]$_.frac })
    Check 'each boss and each enemy by the name it has in the game' ($c -eq 0 -and $says -match 'Data Roxas ready, Data Axel ready, Sephiroth ready, Shadow ready, Dusk ready, the skateboard ready' -and $says -notmatch 'Data Sephiroth') $says
    Check 'the bar moves with every one of them' ($fr.Count -eq 5 -and -not @(1..4 | Where-Object { $fr[$_] - $fr[$_ - 1] -lt 0.05 }).Count -and $x[-1].frac -lt 1 -and $x[-1].frac -ge $fr[-1]) "$fr"; Remove-Item "$pl\tools\progress.txt"

    # ---- it fails
    $was = Get-Tree $gmod; $env:UITEST_FAIL = "$root\fail.txt"; Put $env:UITEST_FAIL; Remove-Item -LiteralPath "$pl\build" -Recurse
    $s = Start-Ui @(); $c = Complete-Ui $s; $x = (Get-Told $s 'failed')[0]
    Check 'failed: what, what to do, the log, and that nothing was changed' ($c -eq 1 -and $x.page -eq 'space' -and "$($x.tip)" -match 'drive is full' -and $x.log -eq "$pl\build\setup.log" -and $x.changed -eq $false -and (Get-Tree $gmod) -eq $was) (Show-Ui $s)
    Remove-Item $env:UITEST_FAIL; $env:UITEST_FAIL = $null

    # ---- the player stops it
    $env:UITEST_BUILD = '60'; $s = Start-Ui @(); [void](Wait-Told $s 'part'); Start-Sleep 1; [void]$s.Stop.Set(); $sw = [Diagnostics.Stopwatch]::StartNew(); $c = Complete-Ui $s 10
    Check 'stop while it builds: at once, and nothing of it goes on' ($c -eq 3 -and $sw.Elapsed.TotalSeconds -lt 5 -and [bool](Wait-For { -not @(Get-Left).Count } 3) -and (Get-Tree $gmod) -eq $was) "$c, $($sw.Elapsed.TotalSeconds) s, left: $((Get-Left).CommandLine)"
    Check 'stop: the log says who stopped it' ([IO.File]::ReadAllText("$pl\build\setup.log") -match 'stopped by the player')
    # ---- the window is gone
    $w = Start-Process powershell '-NoProfile -Command Start-Sleep 100' -WindowStyle Hidden -PassThru; $s = Start-Ui @() $w.Id; [void](Wait-Told $s 'part'); Start-Sleep 1; $w.Kill()
    $c = Complete-Ui $s 10; Check 'window killed while it builds: Setup ends, and nothing of it goes on' ($c -eq 3 -and [bool](Wait-For { -not @(Get-Left).Count } 3) -and (Get-Tree $gmod) -eq $was) "$c, left: $((Get-Left).CommandLine)"
    # ---- Setup itself is killed: its children end with it
    $s = Start-Ui @(); [void](Wait-Told $s 'part'); Start-Sleep 1; $n = @(Get-Left).Count; $s.P.Kill()
    Check 'Setup killed: the programs it had started end too' ($n -ge 2 -and [bool](Wait-For { -not @(Get-Left).Count } 5)) "$n before, left: $((Get-Left).CommandLine)"
    $env:UITEST_BUILD = $null
    # ---- stopped while the models are made: nothing of it stays in the game's folders
    $half = "$gmod\garrysmod\models\kh2sora"; $env:UITEST_MODELS = '60'
    function Start-Models([int]$Window = $PID) { $s = Start-Ui @() $Window; [void](Wait-For { Read-Ui $s; $s.Told | Where-Object { $_.t -eq 'part' -and $_.stage -eq 4 } } 40); return $s }
    $s = Start-Models; $there = Test-Path -LiteralPath "$half\sora_body.mdl"; [void]$s.Stop.Set(); $c = Complete-Ui $s 10; $t = Start-Ui @('-Tidy', '-GMod', $gmod); $c2 = Complete-Ui $t
    Check 'stop while the models are made, then tidied: the game''s folder is as it was' ($there -and $c -eq 3 -and $c2 -eq 0 -and (Get-Told $t 'tidy').Count -eq 1 -and -not (Get-Told $t 'tidy')[0].left -and -not (Test-Path -LiteralPath $half) -and (Get-Tree $gmod) -eq $was) "$there $c $c2 $(Show-Ui $t)"
    $w = Start-Process powershell '-NoProfile -Command Start-Sleep 100' -WindowStyle Hidden -PassThru; $s = Start-Models $w.Id; $w.Kill(); [void](Complete-Ui $s 10)
    Check 'window killed while the models are made: Setup tidies up by itself' ([bool](Wait-For { -not (Test-Path -LiteralPath $half) } 15) -and [bool](Wait-For { -not @(Get-Left).Count } 5) -and (Get-Tree $gmod) -eq $was) "$((Get-Left).CommandLine)"
    $s = Start-Models; $s.P.Kill(); [void](Wait-For { -not @(Get-Left).Count } 5); $env:UITEST_MODELS = $null; Put "$gmod\garrysmod\gmodhearts-new\gmodhearts-build.txt"; Put "$gmod\garrysmod\gmodhearts-new\big.bin"
    $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); $still = Test-Path -LiteralPath $half; $s = Start-Ui @('-Check'); $c = Complete-Ui $s
    Check 'Setup killed: the next look at the games tidies up, a mere -WhatIf does not' ($still -and $c -eq 0 -and (Get-Told $s 'found').Count -eq 1 -and -not (Test-Path -LiteralPath $half) -and (Get-Tree $gmod) -eq $was) "$still $c $(Show-Ui $s)"
    Put "$half\mine.mdl" 'mine'; $s = Start-Ui @('-Tidy', '-GMod', $gmod); $c = Complete-Ui $s
    Check 'tidy: a folder without our mark is the player''s' ($c -eq 0 -and (Test-Path -LiteralPath "$half\mine.mdl")) (Show-Ui $s); Remove-Item -LiteralPath "$gmod\garrysmod\models" -Recurse
    Put "$half\gmodhearts-build.txt"; Put "$half\held.mdl"; $h = [IO.File]::Open("$half\held.mdl", 'Open', 'Read', 'None'); $s = Start-Ui @('-Tidy', '-GMod', $gmod); $c = Complete-Ui $s; $h.Close()
    Check 'tidy: what another program holds is named' ($c -eq 0 -and "$((Get-Told $s 'tidy')[0].left)" -eq $half) (Show-Ui $s); $s = Start-Ui @('-Tidy', '-GMod', $gmod); [void](Complete-Ui $s); Remove-Item -LiteralPath "$gmod\garrysmod\models" -Recurse -ErrorAction SilentlyContinue

    # ---- what the installed Sora was made from
    Put "$dst\lua\kh2sora\gen\hud.lua" 'return {sheets={camp={src="DATA menu/us/camp.2ld (PS2 disc)"}}}'; Put "$pl\build\setup.log" "GMODHearts Setup x`r`nKH2: your PS2 disc image: $iso`r`n"
    $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); $f = (Get-Told $s 'found')[0]
    Check 'found: an installed Sora from the disc, without music: that disc again' ($f.last -eq 'disc' -and $f.kind -eq 'disc' -and $f.iso -eq $iso -and $f.music -eq $false) (Show-Ui $s)
    Move-Item -LiteralPath "$pl\kit\python\python.exe" "$pl\kit\python\away"; $x = Get-Stop @('-WhatIf'); Check 'stop: the kit lacks a file: which disc and that there was no music is told all the same' ($x.page -eq 'kit' -and $x.iso -eq $iso -and -not $x.kh -and $x.music -eq $false) (Show-Ui $s); Move-Item -LiteralPath "$pl\kit\python\away" "$pl\kit\python\python.exe"
    Remove-Item -LiteralPath "$pl\build\setup.log"; $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); $f = (Get-Told $s 'found')[0]
    Check 'found: the disc image is not known any more: the window can ask' ($f.last -eq 'disc' -and $f.kind -eq 'pc') (Show-Ui $s)
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup -WhatIf 2>&1 | Out-String; Check 'as text nothing of that changes' ($o -match "Kingdom Hearts II:" -and $o -notmatch 'your PS2 disc')
    Put "$dst\lua\kh2sora\gen\hud.lua" 'made'; $keepList = [IO.File]::ReadAllText("$dst\gmodhearts-setup.txt"); [IO.File]::AppendAllText("$dst\gmodhearts-setup.txt", ('0' * 64) + " sound\kh2sora_music\a.wav`r`n"); $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); $f = (Get-Told $s 'found')[0]
    Check 'found: an installed Sora from the PC game, with music' ($f.last -eq 'pc' -and $f.music -eq $true) (Show-Ui $s); [IO.File]::WriteAllText("$dst\gmodhearts-setup.txt", $keepList)
    # ---- the same as text (-Ask: Setup.cmd -Console, "Go on as text", a window that cannot open): never another game than last time without a word
    function Ask-Text([string[]]$Keys, [string[]]$More = @()) {
        $i = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', ("-NoProfile -ExecutionPolicy Bypass -File `"$setup`" -Ask -WhatIf " + (@($More | ForEach-Object { if ($_ -match '^-\w+$') { $_ } else { "`"$_`"" } }) -join ' '))
        $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardInput = $true; $q = [Diagnostics.Process]::Start($i); foreach ($k in $Keys) { $q.StandardInput.WriteLine($k) }; $q.StandardInput.Close()
        $o = $q.StandardOutput.ReadToEndAsync(); if (-not $q.WaitForExit(30000)) { $q.Kill() }; return @{ Code = $q.ExitCode; Out = $o.Result }
    }
    $hud = "$dst\lua\kh2sora\gen\hud.lua"; $listAt = "$dst\gmodhearts-setup.txt"; $listWas = [IO.File]::ReadAllText($listAt); $noMusicList = $listWas; $musicList = $listWas + ('0' * 64) + " sound\kh2sora_music\a.wav`r`n"
    $discHud = 'return {sheets={camp={src="DATA menu/us/camp.2ld (PS2 disc)"}}}'; $log = "$pl\build\setup.log"; $asksDisc = 'Your Sora was made from your PS2 disc'; $asksMusic = 'left out last time'
    Put $hud $discHud; [IO.File]::WriteAllText($listAt, $musicList); [IO.File]::Delete($log)
    $r = Ask-Text @('pc'); Check 'as text, disc not known any more: asks, and takes the PC game only on a "pc"' ($r.Code -eq 0 -and $r.Out -match $asksDisc -and $r.Out.Contains("Kingdom Hearts II:  $kh2")) $r.Out
    $r = Ask-Text @("`"$iso`""); Check 'as text: the disc image dragged into the console' ($r.Code -eq 0 -and $r.Out.Contains("your PS2 disc image: $iso")) $r.Out
    $r = Ask-Text @(''); Check 'as text: just Enter stops, nothing was changed' ($r.Code -eq 2 -and $r.Out -match 'Nothing was changed') $r.Out
    $r = Ask-Text @('what'); Check 'as text: another word is no yes' ($r.Code -eq 2 -and $r.Out -match 'Nothing was changed') $r.Out
    $r = Ask-Text @() @('-KH2', $kh2); Check 'as text: a given game is not asked about' ($r.Code -eq 0 -and $r.Out -notmatch $asksDisc) $r.Out
    Put $log "GMODHearts Setup x`r`nKH2: your PS2 disc image: $iso`r`n"; $r = Ask-Text @(); Check 'as text, disc known: the same one again, and it says so' ($r.Code -eq 0 -and $r.Out -notmatch $asksDisc -and $r.Out.Contains("your PS2 disc image: $iso (as last time)")) $r.Out
    [IO.File]::Delete($hud); $r = Ask-Text @(); Check 'a half-done addon without its screen: the last log says which game' ($r.Code -eq 0 -and $r.Out.Contains("your PS2 disc image: $iso")) $r.Out
    [IO.File]::Delete($log); $r = Ask-Text @(''); Check 'as text, nothing says which game it was: asks too' ($r.Code -eq 2 -and $r.Out -match 'cannot tell from which game' -and $r.Out -match 'Nothing was changed') $r.Out
    Put $hud 'made'; [IO.File]::WriteAllText($listAt, $noMusicList); $r = Ask-Text @(''); Check 'as text, without music last time: says so, Enter leaves it out again' ($r.Code -eq 0 -and $r.Out -match $asksMusic -and $r.Out -match 'Music: +left out') $r.Out
    $r = Ask-Text @('m'); Check 'as text: "m" brings the music' ($r.Code -eq 0 -and $r.Out -match $asksMusic -and $r.Out -notmatch 'Music: +left out') $r.Out
    $r = Ask-Text @() @('-NoMusic'); Check 'as text: a given -NoMusic is not asked about' ($r.Code -eq 0 -and $r.Out -notmatch $asksMusic -and $r.Out -match 'Music: +left out') $r.Out
    [IO.File]::WriteAllText($listAt, "# damaged`r`n"); $r = Ask-Text @('m'); Check 'as text, nothing says whether it had music: asks' ($r.Code -eq 0 -and $r.Out -match 'cannot tell whether') $r.Out
    [IO.File]::WriteAllText($listAt, $listWas); [IO.File]::Move($listAt, "$listAt.away"); $r = Ask-Text @(); Check 'as text, nothing installed yet: no question' ($r.Code -eq 0 -and $r.Out -notmatch 'cannot tell|last time') $r.Out; [IO.File]::Move("$listAt.away", $listAt)
    [IO.File]::WriteAllText($listAt, $musicList); $s = Start-Ui @('-WhatIf'); [void](Complete-Ui $s); Check 'found: music is what its list says, also when its folder is half done' ((Get-Told $s 'found')[0].music -eq $true) (Show-Ui $s); [IO.File]::WriteAllText($listAt, $listWas)
    # ---- another Setup runs as administrator: its lock may not even be looked at
    $k = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($dst.ToLowerInvariant())); $sec = New-Object Security.AccessControl.MutexSecurity; $made = $false
    $sec.AddAccessRule((New-Object Security.AccessControl.MutexAccessRule ([Security.Principal.WindowsIdentity]::GetCurrent().User), 'FullControl', 'Deny')); $other = New-Object Threading.Mutex $false, ('Local\GMODHeartsSetup-' + [BitConverter]::ToString($k).Replace('-', '')), ([ref]$made), $sec
    $s = Start-Ui @(); $c = Complete-Ui $s; Check 'stop: another Setup is running as administrator' ($made -and $c -eq 2 -and (Get-Told $s 'stop')[0].page -eq 'lock') "$made $(Show-Ui $s)"
    $s = Start-Ui @('-Check'); $c = Complete-Ui $s; Check 'and the look at the games works all the same' ($c -eq 0 -and (Get-Told $s 'found').Count -eq 1) (Show-Ui $s); $other.Dispose()
    # ---- a damaged GMODHearts folder
    Move-Item "$pl\tools\setup-numbers.json" "$pl\tools\away.json"; $s = Start-Ui @('-Check'); $c = Complete-Ui $s
    Check 'stop: a damaged folder, told before anything else is known' ($c -eq 2 -and (Get-Told $s 'stop')[0].page -eq 'other') (Show-Ui $s); Move-Item "$pl\tools\away.json" "$pl\tools\setup-numbers.json"

    # ---- in the middle of the copy: a file of the new ones is held open, so the swap has to wait for it
    Put "$pl\addon\kh2sora\maps\big.bsp"
    foreach ($how in 'stop', 'window killed') {
        [IO.File]::WriteAllBytes("$pl\addon\kh2sora\maps\big.bsp", (New-Object byte[] (120MB + $how.Length)))   # (after lua\ in the list: time to get hold of it)
        Put "$pl\addon\kh2sora\lua\zz_$($how.Length).lua" $how; $held = "$gmod\garrysmod\gmodhearts-new\lua\zz_$($how.Length).lua"
        $w = Start-Process powershell '-NoProfile -Command Start-Sleep 100' -WindowStyle Hidden -PassThru; $s = Start-Ui @() $w.Id
        $h = Wait-For { try { [IO.File]::Open($held, 'Open', 'Read', 'Read') } catch { $null } } 40 10
        $lock = Wait-Told $s 'lock'; if ($how -eq 'stop') { [void]$s.Stop.Set() } else { $w.Kill() }
        Start-Sleep -Milliseconds 1500; $alive = -not $s.P.HasExited; if ($h) { $h.Close() }; $c = Complete-Ui $s; if (-not $w.HasExited) { $w.Kill() }
        Check "$how in the middle of the copy: the copy is finished first" ($h -and $lock -and $alive -and $c -eq 0 -and [IO.File]::ReadAllText("$dst\lua\zz_$($how.Length).lua") -eq $how -and -not (Test-Path -LiteralPath "$gmod\garrysmod\gmodhearts-new")) "$c held=$([bool]$h) alive=$alive`n$(Show-Ui $s)"
    }
    # ---- Garry's Mod is started while Setup works: it waits, and goes on by itself
    $env:UITEST_CONVERT = '4'; $s = Start-Ui @(); [void](Wait-Told $s 'part'); $game = Start-Process "$gmod\gmod.exe" '-n 100 127.0.0.1' -WindowStyle Hidden -PassThru
    $x = Wait-Told $s 'wait' 30; Start-Sleep 1; [void](Read-Ui $s); $alive = -not $s.P.HasExited; $game.Kill(); $c = Complete-Ui $s
    Check 'Garry''s Mod runs at the end: Setup says so, waits and goes on by itself' ($x.on -and $alive -and $c -eq 0 -and -not (Get-Told $s 'wait')[-1].on) (Show-Ui $s)
    $s = Start-Ui @(); [void](Wait-Told $s 'part'); $game = Start-Process "$gmod\gmod.exe" '-n 100 127.0.0.1' -WindowStyle Hidden -PassThru; [void](Wait-Told $s 'wait' 30); [void]$s.Stop.Set(); $c = Complete-Ui $s 10
    Check 'and while it waits it can be stopped' ($c -eq 3); $game.Kill()

    # ---- KH2's menu sounds (-Check: the preview, then the sounds into the build folder)
    Remove-Item -LiteralPath "$pl\build" -Recurse
    $s = Start-Ui @('-Check'); $c = Complete-Ui $s; $x = (Get-Told $s 'sounds')[0]
    Check 'sounds: when they cannot be taken it says so and all is well' ($c -eq 0 -and (Get-Told $s 'found').Count -eq 1 -and $x -and -not $x.dir) (Show-Ui $s)
    Check 'sounds: nothing but its own folder is written' (@(Get-ChildItem -LiteralPath "$pl\build" -Force | ForEach-Object Name | Where-Object { $_ -ne 'window-sounds' }).Count -eq 0)
    Put "$pl\build\window-sounds\mine.txt"; Remove-Item -LiteralPath "$pl\build\window-sounds\gmodhearts-build.txt" -ErrorAction SilentlyContinue
    $s = Start-Ui @('-Check'); $c = Complete-Ui $s
    Check 'sounds: a folder of that name that is not ours is left alone' ($c -eq 0 -and -not (Get-Told $s 'sounds')[0].dir -and @(Get-ChildItem -LiteralPath "$pl\build\window-sounds" -Force).Count -eq 1) (Show-Ui $s)
} finally { Get-Left | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Remove-Pc }
if ($fail) { Write-Host "$fail failed"; exit 1 } else { Write-Host 'all passed'; exit 0 }
