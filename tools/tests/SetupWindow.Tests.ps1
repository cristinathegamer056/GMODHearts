# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools\tests\SetupWindow.Tests.ps1 [-Pictures <folder>]
# Setup's window (tools\SetupWindow.ps1), driven from outside as a screen reader does (UI Automation): with a made-up Setup that plays a list of lines, then with the real one
# and pretended builds. The window stands off the screen and takes no focus. -Pictures: also a picture of each page.
param([string]$Pictures = '')
. "$PSScriptRoot\SetupFixture.ps1"
. "$PSScriptRoot\SetupDriver.ps1"
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class WinShot { [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); public struct RECT { public int L, T, R, B; } }
'@
# the made-up Setup: tools\play-check.txt (with -Check) or play-run.txt: a line of JSON is told, "sleep 1.5", "exit 2", "wait <file>" = until that file is there. It heeds the window's stop
$player = @'
[CmdletBinding()] param([string]$KH2, [string]$PS2Iso, [string]$GMod, [string]$Ui, [switch]$Check, [switch]$NoMusic, [switch]$AllowOneDrive, [switch]$Tidy)
if ($Tidy) { [IO.File]::AppendAllText("$PSScriptRoot\args.txt", "tidy|GMod=$GMod`n"); Start-Sleep -Milliseconds 700; [Console]::Out.WriteLine('@@' + [Uri]::EscapeDataString($(if (Test-Path "$PSScriptRoot\left.txt") { '{"t":"tidy","left":"LEFTFOLDER"}' } else { '{"t":"tidy","left":""}' }))); exit 0 }
[IO.File]::AppendAllText("$PSScriptRoot\args.txt", "$(if ($Check) { 'check' } else { 'run' })|KH2=$KH2|ISO=$PS2Iso|GMod=$GMod|music=$(-not $NoMusic)|cloud=$AllowOneDrive`n")
try { $stop = [Threading.EventWaitHandle]::OpenExisting("Local\GMODHeartsStop-$($Ui.Split('/')[1])") } catch { exit 3 }   # (the window is gone already)
function Rest([double]$S) { if ($stop.WaitOne([int]($S * 1000))) { [IO.File]::AppendAllText("$PSScriptRoot\args.txt", "stopped`n"); exit 3 } }
foreach ($l in [IO.File]::ReadAllLines("$PSScriptRoot\play-$(if ($Check) { 'check' } else { 'run' }).txt")) {
    if ($l -match '^sleep (.+)$') { Rest $Matches[1] } elseif ($l -match '^exit (\d+)$') { exit [int]$Matches[1] }
    elseif ($l -match '^wait (.+)$') { $f = $Matches[1]; while (-not (Test-Path -LiteralPath $f)) { Rest 0.1 } }
    elseif ($l) { [Console]::Out.WriteLine('@@' + [Uri]::EscapeDataString($l)); [Console]::Out.Flush() }
}
exit 0
'@
$clock = [Diagnostics.Stopwatch]::StartNew()
function J([hashtable]$H) { return (ConvertTo-Json $H -Compress -Depth 4) }
function Save-Picture([string]$Name) {
    if (-not $Pictures) { return }; Start-Sleep -Milliseconds 400; $h = [IntPtr]$win.Current.NativeWindowHandle; $r = New-Object WinShot+RECT; [void][WinShot]::GetWindowRect($h, [ref]$r)
    $b = New-Object Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T); $g = [Drawing.Graphics]::FromImage($b); $dc = $g.GetHdc(); [void][WinShot]::PrintWindow($h, $dc, 2); $g.ReleaseHdc($dc); $g.Dispose(); [void][IO.Directory]::CreateDirectory($Pictures); $b.Save("$Pictures\$Name.png"); $b.Dispose()
}
function Play-Check([string[]]$L) { [IO.File]::WriteAllLines("$pl\tools\play-check.txt", $L) }
function Play-Run([string[]]$L) { [IO.File]::WriteAllLines("$pl\tools\play-run.txt", $L); Remove-Item "$pl\tools\args.txt" -ErrorAction SilentlyContinue }
function Get-Args { if (Test-Path "$pl\tools\args.txt") { return [IO.File]::ReadAllText("$pl\tools\args.txt") }; return '' }
try {
    New-Pc; $env:GMODHEARTS_WINDOW_AT = '-6000,0'
    $real = [IO.File]::ReadAllText($setup); [IO.File]::WriteAllText($setup, $player)
    $min = ([IO.File]::ReadAllText("$repo\tools\setup-numbers.json") | ConvertFrom-Json).minutes; $go = "$root\go.txt"
    $khEx = "$root\KH_1.5_2.5 " + [char]0xE9; $gmEx = "$root\common\GarrysMod"; $isoEx = "$root\KH2FM.iso"
    $found = @{ t = 'found'; kh = $khEx; from = 'found on this PC'; iso = ''; kind = 'pc'; gmod = $gmEx; work = "$pl\build"; update = $false; last = ''; music = $true; built = $false; cloud = ''; minutes = $min.whole; gb = '16.9' }

    # ---- looking, ready
    Play-Check @("wait $go", (J $found), (J @{ t = 'sounds'; dir = '' })); Play-Run @('exit 0')
    Check 'opens, and says what it does at once' ((Open-Window) -and (See 'Looking for your games')) (Get-Words); Save-Picture 'looking'
    Put $go; Check 'ready: both games, minutes and room' ((See ([regex]::Escape($khEx))) -and (See ([regex]::Escape($gmEx))) -and (See "$($min.whole) minutes") -and (See '16\.9 GB')) (Get-Words); Save-Picture 'ready'
    Check 'ready: its commands' ((Get-Commands) -eq "Make my Sora!, Another KH2 folder..., My PS2 disc image..., Another Garry's Mod...") (Get-Commands)
    Check 'a page that is not shown is not there for a screen reader' ((Get-Words) -notmatch 'Sora is ready|Looking for|% done')
    $kb = @(Get-All | Where-Object { $_.Current.IsKeyboardFocusable } | ForEach-Object { $_.Current.Name }) -join ', '
    Check 'every command, the music and the sound button can be reached with keys' ($kb -match 'Make my Sora!' -and $kb -match 'Another Garry' -and $kb -match 'music' -and $kb -match 'Menu sounds') $kb
    Check 'pictures have no name to read out' (-not @(Get-All | Where-Object { $_.Current.ControlType.ProgrammaticName -eq 'ControlType.Image' -and $_.Current.IsControlElement }).Count)
    Press 'With KH2*music'; Press 'Make my Sora!'; [void](Wait-For { (Get-Args) -match 'run' })
    Check 'start: Setup gets exactly what was shown, without music' ((Get-Args) -match [regex]::Escape("run|KH2=$khEx|ISO=|GMod=$gmEx|music=False|cloud=False")) (Get-Args)
    Check 'Setup ends without a word: the window says so' ((See 'Setup ended') -and (Get-Commands) -match 'Try again') (Get-Words); Save-Picture 'ended'
    Close-It; Check 'closed: it is gone' (End-It)

    # ---- a whole made-up run
    $steps = @((J @{ t = 'part'; stage = 0; frac = 0; say = '' }), (J @{ t = 'part'; stage = 0; frac = 0.4; say = 'Wisdom Form ready' }), "wait $root\a", (J @{ t = 'part'; stage = 1; frac = 0; say = '' }), (J @{ t = 'part'; stage = 2; frac = 0; say = '' }), "wait $root\b",
        (J @{ t = 'wait'; on = $true }), "wait $root\c", (J @{ t = 'wait'; on = $false }), (J @{ t = 'part'; stage = 5; frac = 0; say = '' }), (J @{ t = 'lock' }), "wait $root\d")
    Play-Check @((J ($found + @{ })), (J @{ t = 'sounds'; dir = '' })); Play-Run ($steps + @((J @{ t = 'note'; text = "(Wisdom Form could not be made. To try again, delete the folder $pl\build and start Setup again. Details: $pl\build\setup.log)" }), (J @{ t = 'done'; addon = $dst; work = "$pl\build"; gb = '12.1'; log = "$pl\build\setup.log" })))
    [void](Open-Window); Press 'Make my Sora!'
    Check 'building: what is made, and the last thing that is ready' ((See 'Now: Sora, his forms') -and (See 'Wisdom Form ready')) (Get-Words); $p1 = Get-Percent; Save-Picture 'building'
    Check 'building: minutes so far and the usual ones, no promise' ((Get-Words) -match "0 minutes so far, usually $($min.whole)" -and (Get-Words) -notmatch 'left|remaining') (Get-Words)
    Check 'building: each part says for a reader whether it is done' ((Get-Words) -match '(?m)^being made: Sora, forms and Keyblades' -and (Get-Words) -match '(?m)^not yet: Models') (Get-Words)
    Put "$root\a"; [void](See 'Now: the light effects'); $p2 = Get-Percent; Check 'the bar goes up' ($p1 -gt 5 -and $p2 -gt $p1 -and $p2 -lt 90) "$p1 $p2"
    Press 'Stop'; Check 'Stop asks first' ((See 'Stop for now\?') -and (Get-Commands) -eq 'Keep going, Stop') (Get-Words); Save-Picture 'stop'
    Press 'Keep going'; Check 'Keep going: back to the work' ((See 'Now: the light effects') -and (Get-Args) -notmatch 'stopped')
    Close-It; Check 'closing the window asks too' ((See 'Stop for now\?') -and -not $p.HasExited)
    Put "$root\b"; Check 'Garry''s Mod has to be closed: said, even over the question' (See 'Please close Garry''s Mod') (Get-Words); Save-Picture 'waiting'
    Put "$root\c"; Check 'the copy: nothing to stop any more' ((See 'Now: into Garry''s Mod') -and [bool](Wait-For { (Get-Commands) -notmatch 'Stop' } 4)) (Get-Commands)
    Close-It; Start-Sleep -Milliseconds 500; Check 'closing the window in the middle of the copy: it stays, and says why' (-not $p.HasExited -and (See 'Please wait a moment') -and (Get-Words) -notmatch 'Stop for now') (Get-Words); Save-Picture 'copying'
    Put "$root\d"; Check 'done: how to become Sora' ((See 'Sora is ready!') -and (See 'Become Sora') -and (See '12\.1 GB')) (Get-Words); Save-Picture 'done'
    Check 'done: what could not be made is on the page, in the window''s words' ((Get-Words) -match 'Wisdom Form could not be made' -and (Get-Words) -notmatch 'Details:|\(Wisdom') (Get-Words)
    Check 'done: its commands' ((Get-Commands) -eq "Start Garry's Mod, Show the work folder, Close") (Get-Commands)
    Press 'Close'; Check 'Close closes it' (End-It); Check 'nobody stopped Setup' ((Get-Args) -notmatch 'stopped')

    # ---- stopped for good
    Play-Run @((J @{ t = 'part'; stage = 0; frac = 0.1; say = '' }), 'sleep 60'); [void](Open-Window); Press 'Make my Sora!'; [void](See 'Now:'); Press 'Stop'; [void](See 'Stop for now'); Press 'Stop'
    Check 'Stop: Setup is asked to end, the folders are tidied, and then the page says what is kept' ((See 'What is in your Garry') -and (Get-Args) -match '(?s)stopped.*tidy\|GMod=.*GarrysMod' -and (Get-Commands) -eq 'Go on, Close') "$(Get-Args) $(Get-Words)"; Save-Picture 'stopped'
    Play-Run @((J @{ t = 'part'; stage = 0; frac = 0.0; say = '' }), 'sleep 60'); Press 'Go on'; [void](See 'Now:'); Check 'Go on: the bar begins again' ([Math]::Max(0, (Get-Percent)) -le 1) "$(Get-Percent)"; Press 'Stop'; [void](See 'Stop for now'); Put "$pl\tools\left.txt"; Press 'Stop'; Check 'Stop: what could not be tidied is named' (See 'LEFTFOLDER') (Get-Words); Remove-Item "$pl\tools\left.txt"; Play-Run @((J @{ t = 'part'; stage = 0; frac = 0.1; say = '' }), 'sleep 60'); [IO.File]::WriteAllText("$pl\tools\args.txt", "run|`nstopped`n")
    Press 'Go on'; Check 'Go on: it runs again' ([bool](Wait-For { [regex]::Matches((Get-Args), 'run\|').Count -eq 2 }) -and (See 'Now:'))
    Close-It; [void](See 'Stop for now'); Press 'Stop'; Check 'closed and Stop: the window goes when Setup has ended' ((End-It) -and [regex]::Matches((Get-Args), 'stopped').Count -eq 2) (Get-Args)

    # ---- why it cannot start: each has its page, none speaks of a console
    $stop = @{ t = 'stop'; kh = $khEx; iso = ''; gmod = $gmEx; lines = @('A line that says why.', 'What to do: something, then start Setup again.', 'Or tell it where: Setup.cmd -KH2 "<folder>"') }
    foreach ($c in @('kh2', 'Where is your Kingdom Hearts II', 'Choose its folder..., My PS2 disc image..., Look again, Close'), @('iso', 'disc image', "Another disc image..., Another KH2 folder..., Close"), @('gmod', 'Where is your Garry''s Mod', 'Choose its folder..., Look again, Close'),
        @('kit', 'builder kit', 'Look again, Go on as text, Close'), @('space', 'little room', 'Look again, Close'), @('other', 'cannot start', 'Look again, Go on as text, Close')) {
        Play-Check @((J ($stop + @{ page = $c[0] })), 'exit 2'); [void](Open-Window)
        Check "page $($c[0]): its words and commands" ((See $c[1]) -and (Get-Commands) -eq $c[2] -and (Get-Words) -notmatch 'Setup\.cmd|press Enter|start Setup again') "$(Get-Commands)`n$(Get-Words)"; Save-Picture "stop-$($c[0])"
        if ($c[0] -eq 'space') { Check 'page space: Setup''s own line with the numbers' ((Get-Words) -match 'A line that says why' -and (Get-Words) -match 'then press Look again') (Get-Words); Play-Check @((J $found)); Press 'Look again'; Check 'Look again looks again' (See 'Welcome to GMODHearts') (Get-Words) }
        Close-It; [void](End-It)
    }
    $x = $stop.Clone(); $x.page = 'other'; $x.lines = @('Free at least 7.7 GB more there, or move the GMODHearts folder to a drive with more room.', 'Move the GMODHearts folder to a short path, for example C:\Games\GMODHearts, then start Setup again.'); Play-Check @((J $x), 'exit 2'); [void](Open-Window)
    Check 'to move the folder the window has to be closed first' ((See 'close this window, move the GMODHearts folder to a drive with more room and start Setup there') -and (Get-Words) -match 'Close this window, move the GMODHearts folder to a short path, for example C:\\Games\\GMODHearts, and start Setup there') (Get-Words); Close-It; [void](End-It)
    # ---- the installed Sora came from the disc, and only the PC game is found: nobody gets another Sora without a word
    $f2 = $found.Clone(); $f2.update = $true; $f2.last = 'disc'; $f2.music = $false; Play-Check @((J $f2)); Play-Run @('exit 0'); [void](Open-Window)
    Check 'last time from the disc: it asks which one' ((See 'made from your PS2 disc') -and (Get-Commands) -eq 'My PS2 disc image..., Use the PC game now, Close') "$(Get-Commands)`n$(Get-Words)"; Save-Picture 'last-disc'
    Press 'Use the PC game now'; Check 'then the usual page' (See 'Update GMODHearts') (Get-Words); Press 'Update my Sora!'; [void](Wait-For { (Get-Args) -match 'run\|' }); Check 'without music last time: without it again' ((Get-Args) -match 'run\|.*music=False') (Get-Args); Close-It; [void](End-It)
    # ---- installed, but nothing says from which game
    $f2 = $found.Clone(); $f2.update = $true; $f2.last = ''; Play-Check @((J $f2)); Play-Run @('exit 0'); [void](Open-Window)
    Check 'nothing says which game it was: it asks, in the words of the text way' ((See 'Setup cannot tell from which game your Sora was made') -and (Get-Commands) -eq 'My PS2 disc image..., Use the PC game now, Close') "$(Get-Commands)`n$(Get-Words)"; Save-Picture 'last-unknown'
    Press 'Use the PC game now'; Check 'then the usual page' (See 'Update GMODHearts') (Get-Words); Close-It; [void](End-It)
    Play-Check @((J $found))
    foreach ($c in @('runs', 'Garry''s Mod is running', 'Try again, Close'), @('lock', 'still running', 'Try again, Close'), @('held', 'Another program', 'Try again, Close')) {
        Play-Run @((J ($stop + @{ page = $c[0] })), 'exit 2'); [void](Open-Window); Press 'Make my Sora!'
        Check "page $($c[0])" ((See $c[1]) -and (Get-Commands) -eq $c[2]) "$(Get-Commands)`n$(Get-Words)"; Save-Picture "stop-$($c[0])"; Close-It; [void](End-It)
    }
    # ---- OneDrive: a yes is asked for before anything starts
    $f2 = $found.Clone(); $f2.cloud = $root; Play-Check @((J $f2)); Play-Run @('exit 0'); [void](Open-Window); Press 'Make my Sora!'
    Check 'page OneDrive: asks before the start' ((See 'OneDrive') -and (Get-Commands) -eq 'Go on here, Close' -and (Get-Args) -notmatch 'run\|') (Get-Words); Save-Picture 'stop-cloud'
    Press 'Go on here'; Check 'page OneDrive: Go on tells Setup so' ([bool](Wait-For { (Get-Args) -match 'run\|.*cloud=True' })) (Get-Args); Close-It; [void](End-It)
    # ---- as text, with everything that was chosen here
    $keepCmd = [IO.File]::ReadAllText("$pl\Setup.cmd"); [IO.File]::WriteAllText("$pl\Setup.cmd", "@echo %*> `"%~dp0tools\text.txt`"`r`n@exit`r`n"); [void](Open-Window); [void](See 'Make my'); Press 'With KH2*music'; Press 'Make my Sora!'; Press 'Go on here'; [void](See 'Setup ended')
    Press 'Go on as text'; $x = Wait-For { if (Test-Path "$pl\tools\text.txt") { [IO.File]::ReadAllText("$pl\tools\text.txt") } }; Check 'Go on as text: with the folders, without music, with the yes to OneDrive' ("$x" -match '^-Console ' -and "$x".Contains("-GMod `"$gmEx`"") -and "$x" -match ' -NoMusic' -and "$x" -match ' -AllowOneDrive') "$x"; Check 'and the window goes' (End-It); [IO.File]::WriteAllText("$pl\Setup.cmd", $keepCmd)
    # (the same from a page that comes before the games are shown: Setup had already chosen the disc of last time, and no music)
    [IO.File]::WriteAllText("$pl\Setup.cmd", "@echo %*> `"%~dp0tools\text2.txt`"`r`n@exit`r`n"); $x = $stop.Clone(); $x.page = 'kit'; $x.kh = ''; $x.iso = $isoEx; $x.music = $false; Play-Check @((J $x), 'exit 2'); [void](Open-Window); [void](See 'builder kit')
    Press 'Go on as text'; $x = Wait-For { if (Test-Path "$pl\tools\text2.txt") { [IO.File]::ReadAllText("$pl\tools\text2.txt") } }; Check 'Go on as text from the kit page: the disc of last time, without music again' ("$x".Contains("-PS2Iso `"$isoEx`"") -and "$x" -notmatch '-KH2' -and "$x" -match ' -NoMusic') "$x"; [void](End-It); [IO.File]::WriteAllText("$pl\Setup.cmd", $keepCmd)
    # ---- the music box: a click of the player stays, whatever a new look finds
    Play-Check @((J $found)); Play-Run @((J ($stop + @{ page = 'gmod' })), 'exit 2'); [void](Open-Window); [void](See 'Make my'); Press 'With KH2*music'; Press 'Make my Sora!'; [void](See 'Where is your Garry'); Press 'Look again'; [void](See 'Make my')
    Check 'the music box stays as the player set it' ((Get-Button 'With KH2*music').GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'Off'); Close-It; [void](End-It)
    # ---- an update, a disc
    $f2 = $found.Clone(); $f2.update = $true; $f2.kind = 'disc'; $f2.iso = $isoEx; $f2.minutes = $min.step2; Play-Check @((J $f2)); Play-Run @('exit 0'); [void](Open-Window)
    Check 'ready: an update from a disc' ((See 'Update my Sora!') -and (Get-Words).Contains($isoEx) -and (See "$($min.step2) minutes")) (Get-Words); Save-Picture 'ready-update'; Press 'Update my Sora!'
    [void](Wait-For { (Get-Args) -match 'run\|' }); Check 'start: the disc and no PC game' ((Get-Args).Contains("run|KH2=|ISO=$isoEx|GMod=$gmEx|music=True")) (Get-Args); Close-It; [void](End-It)
    # ---- it fails
    foreach ($c in @('space', $false, 'drive is full', 'was not changed'), @('disc', $false, 'another disc', 'was not changed'), @('files', $false, 'not the original', 'was not changed'), @('other', $true, 'had to stop', 'partly old and partly new')) {
        Play-Check @((J $found)); Play-Run @((J @{ t = 'failed'; page = $c[0]; what = 'Building Sora''s data did not work.'; tip = @('Do this, then start Setup again.'); last = @('OSError: x'); log = "$pl\build\setup.log"; changed = $c[1] }), 'exit 1'); [void](Open-Window); Press 'Make my Sora!'
        Check "failed ($($c[0])): what, what to do, and what became of the installed one" ((See $c[2]) -and (See $c[3]) -and (Get-Words) -match 'Do this, then press Try again' -and (Get-Commands) -match 'Try again.*Open setup\.log, Close') "$(Get-Commands)`n$(Get-Words)"; Save-Picture "failed-$($c[0])"
        Play-Run @((J @{ t = 'done'; addon = $dst; work = "$pl\build"; gb = '1'; log = '' })); Press 'Try again'; Check "failed ($($c[0])): Try again" (See 'Sora is ready') (Get-Words); Close-It; [void](End-It)
    }
    # ---- sounds: silent ones here
    $snd = "$pl\build\window-sounds"; [void][IO.Directory]::CreateDirectory($snd)
    $b = New-Object byte[] 844; [Text.Encoding]::ASCII.GetBytes('RIFF').CopyTo($b, 0); [BitConverter]::GetBytes(836).CopyTo($b, 4); [Text.Encoding]::ASCII.GetBytes('WAVEfmt ').CopyTo($b, 8); [BitConverter]::GetBytes(16).CopyTo($b, 16); [BitConverter]::GetBytes([int16]1).CopyTo($b, 20); [BitConverter]::GetBytes([int16]1).CopyTo($b, 22)
    [BitConverter]::GetBytes(8000).CopyTo($b, 24); [BitConverter]::GetBytes(16000).CopyTo($b, 28); [BitConverter]::GetBytes([int16]2).CopyTo($b, 32); [BitConverter]::GetBytes([int16]16).CopyTo($b, 34); [Text.Encoding]::ASCII.GetBytes('data').CopyTo($b, 36); [BitConverter]::GetBytes(800).CopyTo($b, 40)
    foreach ($n in 'cursor', 'decide', 'cancel') { [IO.File]::WriteAllBytes("$snd\$n.wav", $b) }
    Play-Check @((J $found), (J @{ t = 'sounds'; dir = $snd }), 'exit 0'); Play-Run @((J @{ t = 'part'; stage = 0; frac = 0; say = '' }), 'sleep 60')
    [void](Open-Window); [void](See 'Make my'); Start-Sleep 1; Press 'Make my Sora!'; [void](See 'Now:'); Press 'Menu sounds'; Press 'Stop'; [void](See 'Stop for now'); Press 'Stop'; [void](See 'Stopped'); Press 'Close'; [void](End-It)
    Check 'sounds: confirm is played; off: nothing more' ($said -match 'sound decide' -and $said -notmatch 'sound cancel') $said
    [void](Open-Window); [void](See 'Make my'); Start-Sleep 1; Press 'Make my Sora!'; [void](See 'Now:'); Check 'sounds: off is remembered' ((Get-Words) -match 'Sound off'); Press 'Menu sounds'; Press 'Stop'; [void](See 'Stop for now'); Press 'Stop'; [void](See 'Stopped'); Press 'Close'; [void](End-It)
    Check 'sounds: on again: Stop has its own' ($said -match 'sound cancel' -and $said -notmatch 'sound decide.*sound decide') $said
    [IO.File]::WriteAllText("$snd\cursor.wav", 'no sound'); [void](Open-Window); [void](See 'Make my'); Start-Sleep 1; Press 'Make my Sora!'; Check 'sounds: a damaged one costs only the sounds' (See 'Now:') (Get-Words); Close-It; Press 'Stop'; [void](End-It)
    # ---- a small screen
    $env:GMODHEARTS_WINDOW_AT = '-6000,0,1024,560'; [void](Open-Window); $r = $win.Current.BoundingRectangle
    Check 'a small screen: the whole window fits' ($r.Width -le 1024 -and $r.Height -le 560 -and $r.Height -gt 400) "$r"; Save-Picture 'small'; Close-It; [void](End-It); $env:GMODHEARTS_WINDOW_AT = '-6000,0'

    # ---- with the real Setup
    [IO.File]::WriteAllText($setup, $real, (New-Object Text.UTF8Encoding $true)); Remove-Item -LiteralPath "$pl\build" -Recurse
    [void](Open-Window); Check 'the real Setup: found' ((See ([regex]::Escape($gmod)) 20) -and (Get-Words).Contains($kh2)) (Get-Words)
    Press 'Make my Sora!'; Check 'the real Setup: a whole run, with what could not be made on the last page' ((See 'Sora is ready!' 60) -and (Get-Words) -match 'Wisdom Form could not be made' -and (Test-Path -LiteralPath "$dst\models\kh2sora\sora_body.mdl")) (Get-Words); Close-It; [void](End-It)
    Check 'the real Setup: how it was called' ([IO.File]::ReadAllText("$pl\tools\args.txt") -eq "KH2=$kh2|ISO=|music=") ([IO.File]::ReadAllText("$pl\tools\args.txt"))
    $env:UITEST_MODELS = '60'; $was = Get-Tree $gmod; [void](Open-Window); [void](See 'my Sora!' 20); Press '*my Sora!'; [void](See 'Now: the models' 40); $there = Test-Path -LiteralPath "$gmod\garrysmod\models\kh2sora"; Press 'Stop'; [void](See 'Stop for now'); Press 'Stop'
    Check 'the real Setup, stopped while it makes the models: when the page says nothing was changed, that is so' ($there -and (See 'was not changed' 15) -and (Get-Tree $gmod) -eq $was -and -not (Test-Path -LiteralPath "$gmod\garrysmod\models\kh2sora")) (Get-Words); Press 'Close'; [void](End-It); $env:UITEST_MODELS = $null
    $was = Get-Tree $gmod; $env:UITEST_BUILD = '60'; Remove-Item -LiteralPath "$pl\build" -Recurse
    [void](Open-Window); [void](See 'my Sora!' 20); Press '*my Sora!'; [void](See 'Now: Sora' 20); Start-Sleep 1; $n = @(Get-Left).Count; $p.Kill()
    Check 'the window is killed: Setup and its programs end, nothing was changed' ($n -ge 3 -and [bool](Wait-For { -not @(Get-Left).Count } 6) -and (Get-Tree $gmod) -eq $was) "$n before; left: $((Get-Left).CommandLine)"
    $env:UITEST_BUILD = '15'; [void](Open-Window); [void](See 'my Sora!' 20); Press '*my Sora!'; [void](See 'Now: Sora' 20); Start-Sleep 1; $k = Get-Left | Where-Object { $_.CommandLine -match 'tools\\Setup\.ps1' -and $_.CommandLine -notmatch '-Check' } | Select-Object -First 1; Stop-Process -Id $k.ProcessId -Force
    Check 'Setup is killed: the window says so, nothing was changed' ((See 'Setup ended' 10) -and (See 'was not changed') -and (Get-Tree $gmod) -eq $was) (Get-Words); $env:UITEST_BUILD = $null
    Press 'Try again'; Check 'and Try again makes it whole' (See 'Sora is ready!' 60) (Get-Words); Close-It; [void](End-It)

    # ---- the console it came from goes away in the middle of the copy (somebody closes the minimised black window): the copy is finished
    Put "$root\closecon.ps1" @'
param([uint32]$Of)   # closes the console window of a process, as its X does
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class Con { [DllImport("kernel32.dll")] static extern bool FreeConsole(); [DllImport("kernel32.dll")] static extern bool AttachConsole(uint p); [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr a, IntPtr b); public static bool Close(uint p) { FreeConsole(); if (!AttachConsole(p)) return false; IntPtr h = GetConsoleWindow(); FreeConsole(); return PostMessage(h, 0x10, IntPtr.Zero, IntPtr.Zero); } }'
if ([Con]::Close($Of)) { exit 0 } else { exit 1 }
'@
    $env:UITEST_BUILD = $null; Put "$pl\addon\kh2sora\lua\zz_con.lua" 'con'; Put "$pl\addon\kh2sora\maps\big.bsp"; [IO.File]::WriteAllBytes("$pl\addon\kh2sora\maps\big.bsp", (New-Object byte[] 120MB)); $held = "$gmod\garrysmod\gmodhearts-new\lua\zz_con.lua"
    $i = New-Object Diagnostics.ProcessStartInfo 'conhost.exe', "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File `"$pl\tools\SetupWindow.ps1`""; $i.WindowStyle = 'Minimized'; [void][Diagnostics.Process]::Start($i)
    $script:win = $null; $p = Wait-For { $q = Get-Left | Where-Object { $_.Name -eq 'powershell.exe' -and $_.CommandLine -match 'SetupWindow\.ps1' } | Select-Object -First 1; if ($q) { Get-Process -Id $q.ProcessId } }; $script:win = Wait-For { Find-Window } 40
    [void](See 'my Sora!' 20); Press '*my Sora!'; $h = Wait-For { try { [IO.File]::Open($held, 'Open', 'Read', 'Read') } catch { $null } } 60 10; $locked = See 'Please wait a moment' 20
    & powershell -NoProfile -ExecutionPolicy Bypass -File "$root\closecon.ps1" $p.Id; $closed = $LASTEXITCODE -eq 0; $goneFirst = $p.WaitForExit(12000); if ($h) { $h.Close() }; [void](Wait-For { -not @(Get-Left).Count } 30)
    Check 'its console is gone in the middle of the copy: the copy is finished' ($h -and $locked -and $closed -and $goneFirst -and (Test-Path -LiteralPath "$dst\lua\zz_con.lua") -and -not (Test-Path -LiteralPath "$gmod\garrysmod\gmodhearts-new")) "held $([bool]$h) locked $locked closed $closed window gone first $goneFirst"
    Remove-Item "$pl\addon\kh2sora\maps\big.bsp"

    # ---- Setup.cmd (its windows are minimised; the one of the fallback is seen for a moment)
    # (only one of this test: another GMODHearts window may be open on this PC)
    function Find-Clicked { $ids = @(Get-Left | ForEach-Object { $_.ProcessId }); try { return ($AE::RootElement.FindAll('Children', $c) | Where-Object { $ids -contains $_.Current.ProcessId } | Select-Object -First 1) } catch { return $null } }
    $c = New-Object Windows.Automation.AndCondition (New-Object Windows.Automation.PropertyCondition ($AE::NameProperty), 'GMODHearts Setup'), (New-Object Windows.Automation.PropertyCondition ($AE::FrameworkIdProperty), 'WPF')
    Start-Process "$pl\Setup.cmd" -WindowStyle Minimized; $script:win = Wait-For { Find-Clicked } 40
    Check 'a double-click on Setup.cmd opens the window' ($win -and (See 'my Sora!' 20)) (Get-Words); if ($win) { Close-It }; Check 'and nothing stays behind' ([bool](Wait-For { -not @(Get-Left).Count } 8)) "$((Get-Left).CommandLine)"
    $keepTemp = $env:TEMP; $env:TEMP = "$root\t & p"; [void][IO.Directory]::CreateDirectory($env:TEMP); Remove-Item -LiteralPath $dst -Recurse; Start-Process "$pl\Setup.cmd" -WindowStyle Minimized; $script:win = Wait-For { Find-Clicked } 40; [void](See 'my Sora!' 20); if ($win) { Close-It }
    Start-Sleep 4; Check 'a temp folder with an ampersand: closing the window starts no second Setup' ($win -and [bool](Wait-For { -not @(Get-Left).Count } 4) -and -not (Test-Path -LiteralPath $dst)) "$((Get-Left).CommandLine)"; $env:TEMP = $keepTemp
    Put "$pl\tools\window\look.xaml" 'damaged'; Start-Process "$pl\Setup.cmd" -WindowStyle Minimized
    Check 'the window cannot open: Setup goes on as text' ([bool](Wait-For { Test-Path -LiteralPath "$dst\gmodhearts-setup.txt" } 60)); [void](Wait-For { -not @(Get-Left).Count } 20)
} finally { Get-Left | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Remove-Pc }
if ($fail) { Write-Host "$fail failed"; exit 1 } else { Write-Host 'all passed'; exit 0 }
