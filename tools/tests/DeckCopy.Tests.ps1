# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools\tests\DeckCopy.Tests.ps1
# "Make a copy for my own Steam Deck" (Setup.ps1 -Deck, tools\DeckCopy.ps1), on a made-up PC under the temp folder with pretended builds, for the PC game and the disc. Then the
# Deck's part (tools\deck) with Git Bash: on the stick made here, and by itself (deck_script_test.sh).
. "$PSScriptRoot\SetupFixture.ps1"
function Run-Setup([string[]]$A) {
    $ErrorActionPreference = 'Continue'; $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup @A 2>&1 | Out-String -Width 400
    $script:last = $o; return $LASTEXITCODE
}
function Get-Names([string]$Dir) { return (@(Get-ChildItem -LiteralPath $Dir -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Dir.Length + 1) } | Sort-Object) -join "`n") }
function Get-Bash { foreach ($b in "$env:ProgramFiles\Git\bin\bash.exe", "${env:ProgramFiles(x86)}\Git\bin\bash.exe") { if (Test-Path -LiteralPath $b) { return $b } } }
function Test-List([string]$Dir) {   # files.sha256 names every file under kh2sora with the right sum, and nothing else
    $l = @([IO.File]::ReadAllText("$Dir\files.sha256").Split("`n")); $f = @($l | Where-Object { $_ -match '^[0-9a-f]{64}  ' }); $sum = [long]0
    foreach ($x in $f) { $p = Join-Path $Dir $x.Substring(66).Replace('/', '\'); if (-not (Test-Path -LiteralPath $p) -or (Get-FileHash -LiteralPath $p).Hash -ne $x.Substring(0, 64)) { return $false }; $sum += (Get-Item -LiteralPath $p).Length }
    return ($l -contains "# files $($f.Count)" -and $l -contains "# bytes $sum" -and $l -contains '# end' -and $f.Count -eq @(Get-ChildItem -LiteralPath (@("$Dir\kh2sora", "$Dir\pad") | Where-Object { Test-Path -LiteralPath $_ }) -Recurse -File -Force).Count -and ($l -join '') -notmatch "`r")
}
$stick = "$root\stick " + [char]0xFC; $at = "$stick\GMODHearts-for-my-Steam-Deck"
try {
    New-Pc; [void][IO.Directory]::CreateDirectory($stick)
    Copy-Item "$repo\tools\DeckCopy.ps1" "$pl\tools" -ErrorAction SilentlyContinue; Copy-Item "$repo\tools\deck" "$pl\tools" -Recurse -ErrorAction SilentlyContinue
    $c = Run-Setup @('-Deck', $stick); Check 'no Sora here yet: it says to run Setup first, nothing is written' ($c -eq 2 -and $last -match 'not (yet )?in this Garry' -and -not (Get-ChildItem -LiteralPath $stick -Force)) $last

    foreach ($k in 'pc', 'disc') {
        $a = if ($k -eq 'disc') { @('-PS2Iso', $iso) } else { @() }; $c = Run-Setup $a; Check "$k`: Setup itself" ($c -eq 0) $last
        Check "$k`: Setup tells of the copy for a Steam Deck" ($last -match 'Setup\.cmd -Deck') $last
        Put "$dst\my own.txt" 'mine'; $was = Get-Tree $gmod
        $c = Run-Setup @('-Deck', $stick)
        Check "$k`: the copy is made" ($c -eq 0 -and (Test-Path -LiteralPath "$at\copy-to-deck.sh")) $last
        $n = (Get-Names $dst).Replace("my own.txt`n", '').Replace("`nmy own.txt", '')
        Check "$k`: the whole addon, without the player's own file" ((Get-Names "$at\kh2sora") -eq $n) (Get-Names "$at\kh2sora")
        Check "$k`: its list names every file with its sum" (Test-List $at)
        Check "$k`: this Garry's Mod is only read" ((Get-Tree $gmod) -eq $was)
        Check "$k`: nothing else on the stick" (@(Get-ChildItem -LiteralPath $stick -Force).Count -eq 1)
        Check "$k`: it says that it is not for sharing, on the screen and on the stick" ($last -match 'do not share' -and [IO.File]::ReadAllText("$at\READ-ME-FIRST.txt") -match 'not share') $last
        Remove-Item -LiteralPath "$dst\my own.txt"
    }
    foreach ($f in 'copy-to-deck.sh', 'Copy-GMODHearts-to-this-Deck.desktop') { $t = [IO.File]::ReadAllBytes("$at\$f"); Check "$f`: line ends of Linux, no mark in front" ($t -notcontains 13 -and $t[0] -in 35, 91) }

    # ---- once more, over the first one
    Put "$pl\addon\kh2sora\lua\new.lua" 'new'; Remove-Item -LiteralPath "$pl\addon\kh2sora\addon.json"; [void](Run-Setup @()); $c = Run-Setup @('-Deck', $at)
    Check 'again, with the folder itself chosen: the new files, without the old ones, in the same place' ($c -eq 0 -and (Test-Path -LiteralPath "$at\kh2sora\lua\new.lua") -and -not (Test-Path -LiteralPath "$at\kh2sora\addon.json") -and (Test-List $at) -and @(Get-ChildItem -LiteralPath $stick -Force).Count -eq 1) $last
    $good = Get-Tree $stick
    Put "$at\holiday.jpg" 'photo'; $was = Get-Tree $stick; $c = Run-Setup @('-Deck', $stick); Check 'a file of the player in that folder: refused, named, nothing changed' ($c -eq 2 -and $last -match 'holiday\.jpg' -and (Get-Tree $stick) -eq $was) $last; Remove-Item -LiteralPath "$at\holiday.jpg"
    Put "$at\.directory" 'x'; $c = Run-Setup @('-Deck', $stick); Check 'a file that only a file window left there does not matter' ($c -eq 0 -and (Get-Tree $stick) -eq $good) $last

    # ---- what it refuses
    # (a Setup that works on this Garry's Mod holds this lock; this script plays it: another process than the copy's)
    $k = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($dst.ToLowerInvariant())); $busy = New-Object Threading.Mutex $false, ('Local\GMODHeartsSetup-' + [BitConverter]::ToString($k).Replace('-', '')); [void]$busy.WaitOne(0)
    Put "$pl\addon\kh2sora\lua\new.lua" 'newer'; $c = Run-Setup @('-Deck', $stick); $busy.ReleaseMutex(); $busy.Dispose()
    Check 'a Setup is working on this Garry''s Mod: no copy beside it' ($c -eq 2 -and $last -match 'Setup is still running' -and (Get-Tree $stick) -eq $good) $last; Put "$pl\addon\kh2sora\lua\new.lua" 'new'
    $keep = [IO.File]::ReadAllText("$dst\lua\new.lua"); Put "$dst\lua\new.lua" 'changed'; $c = Run-Setup @('-Deck', $stick)
    Check 'the installed Sora is not as Setup made it: named, no copy, the old one stays' ($c -eq 2 -and $last -match 'new\.lua' -and (Get-Tree $stick) -eq $good) $last
    Remove-Item -LiteralPath "$dst\lua\new.lua"; $c = Run-Setup @('-Deck', $stick); Check 'a file of it is missing: the same' ($c -eq 2 -and $last -match 'new\.lua' -and (Get-Tree $stick) -eq $good) $last; Put "$dst\lua\new.lua" $keep
    $c = Run-Setup @('-Deck', "$root\not there"); Check 'a place that is not there' ($c -eq 2 -and $last -match 'not found' -and -not (Test-Path -LiteralPath "$root\not there")) $last
    $was = Get-Tree $gmod; $c = Run-Setup @('-Deck', "$gmod\garrysmod\addons"); Check 'not into Garry''s Mod' ($c -eq 2 -and (Get-Tree $gmod) -eq $was) $last
    $env:OneDriveConsumer = "$root\cloud"; [void][IO.Directory]::CreateDirectory("$root\cloud"); $c = Run-Setup @('-Deck', "$root\cloud"); Check 'not into OneDrive: that would upload it' ($c -eq 2 -and $last -match 'OneDrive' -and -not (Get-ChildItem -LiteralPath "$root\cloud" -Force)) $last; $env:OneDriveConsumer = $null
    $env:GMODSORA_FREE = "$stick=0.0001"; $c = Run-Setup @('-Deck', $stick); Check 'too little room: says how much is needed' ($c -eq 2 -and $last -match 'free' -and (Get-Tree $stick) -eq $good) $last; $env:GMODSORA_FREE = $null
    [void][IO.Directory]::CreateDirectory("$root\s2\GMODHearts-for-my-Steam-Deck"); Put "$root\s2\GMODHearts-for-my-Steam-Deck\x.txt"; $c = Run-Setup @('-Deck', "$root\s2"); Check 'a folder of that name that is not ours: refused' ($c -eq 2 -and (Get-Names "$root\s2") -eq 'GMODHearts-for-my-Steam-Deck\x.txt') $last
    foreach ($n in '', '.new', '.old') {
        $s = "$root\s3$n"; [void][IO.Directory]::CreateDirectory($s); [void][IO.Directory]::CreateDirectory("$root\far"); Put "$root\far\f"; & cmd /c mklink /J "$s\GMODHearts-for-my-Steam-Deck$n" "$root\far" | Out-Null
        $c = Run-Setup @('-Deck', $s); Check "a link in its place (`"$n`"): refused, nothing behind it is touched" ($c -eq 2 -and $last -match 'link' -and (Get-Names "$root\far") -eq 'f') $last; [IO.Directory]::Delete("$s\GMODHearts-for-my-Steam-Deck$n")
    }

    # ---- our controller file goes along, for Garry's Mod under Proton
    $dllName = 'gmcl_kh2pad_win64.dll'; $dll = "$gmod\garrysmod\lua\bin\$dllName"; $onStick = "$at\pad\$dllName"
    $c = Run-Setup @('-Deck', $stick); Check 'no controller file in this Garry''s Mod: the copy is made, one line says so' ($c -eq 0 -and -not (Test-Path -LiteralPath "$at\pad") -and $last -match 'Without the controller file: it is not in this Garry') $last
    Put $dll "MZ`0`0kh2pad 3 SDL 2.30.9`0more"; $was = Get-Tree $gmod; $c = Run-Setup @('-Deck', $stick)
    Check 'ours is there: it goes along, with its sum in the list' ($c -eq 0 -and (Test-Path -LiteralPath $onStick) -and (Get-FileHash -LiteralPath $onStick).Hash -eq (Get-FileHash -LiteralPath $dll).Hash -and (Test-List $at) -and [IO.File]::ReadAllText("$at\files.sha256") -match "(?m)^[0-9a-f]{64}  pad/$dllName$" -and $last -match 'With the controller file' -and $last -match 'Proton' -and (Get-Tree $gmod) -eq $was) $last
    $c = Run-Setup @('-Deck', $stick); Check 'again: it is no stranger in the earlier copy' ($c -eq 0 -and (Test-List $at) -and (Test-Path -LiteralPath $onStick)) $last
    Put $dll 'somebody'; $c = Run-Setup @('-Deck', $stick); Check 'a file of that name that is not ours stays out, and the line says why' ($c -eq 0 -and -not (Test-Path -LiteralPath "$at\pad") -and (Test-List $at) -and $last -match 'Without the controller file: .*not from GMODHearts') $last
    Put "$pl\kit\gmod\$dllName" 'the kit''s, whatever is in it'; Put $dll 'the kit''s, whatever is in it'; $c = Run-Setup @('-Deck', $stick); Check 'the very file of the builder kit is ours' ($c -eq 0 -and (Test-Path -LiteralPath $onStick)) $last; Remove-Item -LiteralPath "$pl\kit\gmod" -Recurse
    Remove-Item -LiteralPath $dll; [void][IO.Directory]::CreateDirectory("$root\far2"); Put "$root\far2\$dllName" "kh2pad 3 SDL 2.30.9 "; [IO.Directory]::Delete("$gmod\garrysmod\lua\bin"); & cmd /c mklink /J "$gmod\garrysmod\lua\bin" "$root\far2" | Out-Null
    $c = Run-Setup @('-Deck', $stick); Check 'behind a link: not taken' ($c -eq 0 -and -not (Test-Path -LiteralPath "$at\pad") -and $last -match 'Without the controller file: .*link') $last; [IO.Directory]::Delete("$gmod\garrysmod\lua\bin")
    $r = [IO.File]::ReadAllText("$at\READ-ME-FIRST.txt"); Check 'READ-ME-FIRST: Proton, x86-64, a Gamepad layout, not tested by us, and that it works without' ($r -match 'Compatibility' -and $r -match 'x86-64' -and $r -match 'Gamepad' -and $r -match 'could not try' -and $r -match 'Without Proton' -and $r -match '(?s)hold the Menu button for\s+half a second') $r
    Put $dll "MZ`0`0kh2pad 3 SDL 2.30.9`0more"; [void](Run-Setup @('-Deck', $stick)); $good = Get-Tree $stick

    # ---- stopped in the middle: asked by the window, and killed. Two big files, so that there is a middle
    foreach ($n in 'a', 'b') { [IO.File]::WriteAllBytes("$pl\addon\kh2sora\maps_$n.bsp", (New-Object byte[] 150MB)) }; [void](Run-Setup @())
    function Start-Deck([string]$To) {
        $name = [guid]::NewGuid().ToString('N'); $ev = New-Object Threading.EventWaitHandle $false, 'ManualReset', "Local\GMODHeartsStop-$name"
        $i = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -ExecutionPolicy Bypass -File `"$setup`" -Ui $PID/$name -Deck `"$To`""
        $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardInput = $true
        $p = [Diagnostics.Process]::Start($i); $p.StandardInput.Close(); return @{ P = $p; Stop = $ev; Out = $p.StandardOutput.ReadToEndAsync() }
    }
    function Get-Told($S) { return @($S.Out.Result -split "`r?`n" | Where-Object { $_.StartsWith('@@') } | ForEach-Object { [Uri]::UnescapeDataString($_.Substring(2)) | ConvertFrom-Json }) }
    $s = Start-Deck $stick; $mid = Wait-For { Test-Path -LiteralPath "$at.new\kh2sora\maps_a.bsp" } 40 5; [void]$s.Stop.Set(); $ended = $s.P.WaitForExit(20000); $t = Get-Told $s
    Check 'the window asks it to stop: the unfinished copy goes, the copy of before stays' ($mid -and $ended -and $s.P.ExitCode -eq 3 -and (Get-Tree $stick) -eq $good) "$mid $ended $($s.P.ExitCode) $($s.Out.Result)"
    $s = Start-Deck $stick; $mid = Wait-For { Test-Path -LiteralPath "$at.new\kh2sora\maps_a.bsp" } 40 5; $s.P.Kill(); [void]$s.P.WaitForExit(5000)
    Check 'killed: the copy of before is as it was' ($mid -and (Get-Tree $at) -eq ($good -replace [regex]::Escape('\GMODHearts-for-my-Steam-Deck'), '')) "$mid"
    $s = Start-Deck $stick; $ended = $s.P.WaitForExit(60000); $t = Get-Told $s
    Check 'the next start clears that away and makes it whole' ($ended -and $s.P.ExitCode -eq 0 -and (Test-List $at) -and @(Get-ChildItem -LiteralPath $stick -Force).Count -eq 1) $s.Out.Result
    $d = @($t | Where-Object { $_.t -eq 'deck' }); $e = @($t | Where-Object { $_.t -eq 'deckdone' })
    Check 'the window hears how far it is, and the end' ($d.Count -ge 2 -and $d[-1].frac -gt $d[0].frac -and $d[-1].frac -le 1 -and $e.Count -eq 1 -and $e[0].at -eq $at -and $e[0].pad -match '^With the controller file') $s.Out.Result
    $s = Start-Deck "$root\not there"; [void]$s.P.WaitForExit(20000); $t = @(Get-Told $s); Check 'the window hears why not' ($t.Count -eq 1 -and $t[0].t -eq 'deckstop' -and "$($t[0].lines)" -match 'not found') $s.Out.Result

    # ---- with Setup.cmd, and a drive typed with its backslash
    Remove-Item -LiteralPath $at -Recurse; $i = New-Object Diagnostics.ProcessStartInfo 'cmd.exe', "/s /c `"`"$pl\Setup.cmd`" -Deck `"$stick\`"`""; $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
    $q = [Diagnostics.Process]::Start($i); $o = $q.StandardOutput.ReadToEnd(); $q.WaitForExit(); Check 'Setup.cmd -Deck "<drive>\"' ($q.ExitCode -eq 0 -and (Test-List $at)) $o
    $was = Get-Tree $stick; $c = Run-Setup @('-Deck', $stick, '-WhatIf'); Check '-WhatIf writes nothing' ($c -eq 0 -and $last -match 'nothing was written' -and (Get-Tree $stick) -eq $was) $last
    # (stopped between the two renames, and then something else is wrong: the copy of before is there again)
    [IO.Directory]::Move($at, "$at.old"); $env:GMODSORA_FREE = "$stick=0.0001"; $c = Run-Setup @('-Deck', $stick); Check 'stopped between the renames: the copy of before comes back' ($c -eq 2 -and (Get-Tree $stick) -eq $was) $last; $env:GMODSORA_FREE = $null

    # ---- the Deck's part
    $bash = Get-Bash
    if (-not $bash) { Write-Host 'SKIPPED: no Git Bash on this PC, so the Deck''s part was NOT tested' }
    else {
        $lib = "$root\deck home\.local\share\Steam\steamapps"; Put "$lib\common\GarrysMod\garrysmod\gameinfo.txt"; Put "$lib\appmanifest_4000.acf"; $was = Get-Tree $dst
        # (a file of its own: PowerShell 5.1 loses the quotes of a longer command)
        Put "$root\deck.sh" "export HOME=`"`$(cygpath -u `"`$DECK_HOME`")`"; export GMODHEARTS_MEDIA=`"`$HOME/none`"; bash `"`$(cygpath -u `"`$DECK_AT`")`" </dev/null`n"; $sh = "$root\deck.sh".Replace('\', '/')
        $env:DECK_HOME = "$root\deck home"; $env:DECK_AT = "$at\copy-to-deck.sh"; $ErrorActionPreference = 'Continue'; $o = & $bash $sh 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'the stick made here, on a made-up Deck: the same addon, file by file, and the controller file' ($c -eq 0 -and (Get-FileHash -LiteralPath "$lib\common\GarrysMod\garrysmod\lua\bin\$dllName").Hash -eq (Get-FileHash -LiteralPath $dll).Hash -and (Get-Tree "$lib\common\GarrysMod\garrysmod\addons\kh2sora") -eq $was) $o
        $env:DECK_AT = "$repo\tools\tests\deck_script_test.sh"; & $bash $sh 2>&1 | ForEach-Object { Write-Host "  $_" }; $c = $LASTEXITCODE; $ErrorActionPreference = 'Stop'
        Check 'the Deck''s part by itself (deck_script_test.sh)' ($c -eq 0)
    }
} finally { foreach ($v in 'DECK_HOME', 'DECK_AT') { [Environment]::SetEnvironmentVariable($v, $null) }; Get-Left | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Remove-Pc }
if ($fail) { Write-Host "$fail failed"; exit 1 } else { Write-Host 'all passed'; exit 0 }
