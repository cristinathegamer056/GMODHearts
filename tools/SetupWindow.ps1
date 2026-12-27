# The window of GMODHearts Setup (Setup.cmd without options opens it). It installs nothing itself: it runs Setup.ps1 beside it, first as a preview (-Check), then for real, and shows
# what that says in its lines "@@<percent-encoded JSON>" (Setup.ps1, function Tell). Needs nothing but Windows PowerShell 5.1 and WPF, which every Windows 10 / 11 has.
#   SetupWindow.ps1 [-KH2 <folder> | -PS2Iso <iso>] [-GMod <folder>]
# Setup watches this window: when it is gone, or asks for it (the event Local\GMODHeartsStop-<name>), Setup ends with everything it has started; a copy into Garry's Mod that has begun
# is finished first. From then on this window cannot be closed either.
# The look: window\look.xaml. The sounds: KH2's own, taken by Setup.ps1 -Check from the player's game into build\window-sounds; "off" is remembered there (muted.txt).
# GMODHEARTS_OPENED = a file to write when the window is there (Setup.cmd goes on as text when it is not). Tests: GMODHEARTS_WINDOW_AT = <x>,<y>[,<w>,<h> of the screen].
# Exit 0; 1 = the window could not open.
param([string]$KH2 = '', [string]$PS2Iso = '', [string]$GMod = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
$here = $PSScriptRoot; $repo = Split-Path $here; $setup = Join-Path $here 'Setup.ps1'
$num = [IO.File]::ReadAllText("$here\setup-numbers.json") | ConvertFrom-Json
function Get-Uri([string]$P) { return [Security.SecurityElement]::Escape(([Uri]$P).AbsoluteUri) }
$xaml = [IO.File]::ReadAllText("$here\window\look.xaml").Replace('{HERE}', (Get-Uri "$here\window")).Replace('{LOGO}', (Get-Uri "$repo\branding\png\gmodhearts-logo-readme.png"))
$w = [Windows.Markup.XamlReader]::Parse($xaml)
$u = @{}; foreach ($m in [regex]::Matches($xaml, 'x:Name="(\w+)"')) { $e = $w.FindName($m.Groups[1].Value); if ($e) { $u[$m.Groups[1].Value] = $e } }
$pageOf = @{}; foreach ($k in 'Look', 'Ready', 'Say', 'Build', 'Done') { $pageOf[$k] = $u["Page$k"] }
$S = @{ page = ''; check = $null; run = $null; tidy = $null; ended = ''; left = ''; frac = 0.0; chose = $false; musicSet = $false; found = $null; kh = $KH2; iso = $PS2Iso; gmod = $GMod; cloudOk = $false; stage = 0; p = 0.0; t0 = $null; ts = $null; lock = $false; wait = $false; over = $false; notes = @(); log = ''; stopping = $false; closeAfter = $false; quiet = $true; sound = @{}; soundDir = '' }
$stages = @(@('Sora, forms and Keyblades', 'Sora, his forms and Keyblades'), @('Animations and sparks', 'the animations and sparks'), @('Light effects', 'the light effects'), @('Faces and sounds', 'the faces and sounds'), @('Models', 'the models'), @("Into Garry's Mod", "into Garry's Mod"))
$rows = @(foreach ($x in $stages) {
    $r = New-Object Windows.Controls.StackPanel; $r.Orientation = 'Horizontal'; $r.Margin = '0,2.5'
    $a = New-Object Windows.Controls.TextBlock; $a.Width = 25; $a.FontFamily = 'Segoe UI Symbol'; $a.FontSize = 16; $a.Foreground = 'White'; $b = New-Object Windows.Controls.TextBlock; $b.Text = $x[0]; $b.FontSize = 15.5; $b.Foreground = 'White'
    [void]$r.Children.Add($a); [void]$r.Children.Add($b); [void]$u.Parts.Children.Add($r); , @($a, $b)
})
# (only into a file or a pipe: a click into the console holds every line that is written to it, and with it this window)
function Note([string]$T) { if ([Console]::IsOutputRedirected) { Write-Host "window: $T" } }

# ---------------------------------------------------------------- sounds, commands, pages
function Play([string]$N) {
    if ($S.quiet -or $u.Mute.IsChecked -or -not $S.sound[$N]) { return }
    try { $S.sound[$N].Play(); Note "sound $N" } catch { $S.sound = @{} }
}
function Read-Sounds([string]$Dir) {
    $S.sound = @{}; $S.soundDir = $Dir; if (-not $Dir) { return }
    try { $got = @{}; foreach ($n in 'cursor', 'decide', 'cancel') { $p = New-Object Media.SoundPlayer "$Dir\$n.wav"; $p.Load(); $got[$n] = $p }; $S.sound = $got } catch { Note "no sounds: $($_.Exception.GetBaseException().Message)" }
    if ([IO.File]::Exists("$Dir\muted.txt")) { $u.Mute.IsChecked = $true }
}
function Show-Mute { $u.Mute.Content = $(if ($u.Mute.IsChecked) { 'Sound off' } else { 'Sound on' }) }
function Select-Command($B) { foreach ($q in $u.Commands.Children) { $q.Tag = $(if ($q -eq $B) { 'sel' } else { $null }) } }
# each: name, what it does, its sound
function Set-Commands($List) {
    $u.Commands.Children.Clear(); $i = 0
    foreach ($c in $List) {
        $b = New-Object Windows.Controls.Button; $b.Style = $w.FindResource('cmd'); $b.Content = $c[0]; $b.DataContext = @{ do = $c[1]; sound = $c[2] }; [Windows.Automation.AutomationProperties]::SetAutomationId($b, "cmd$i"); $i++
        $b.Add_Click({ Play $this.DataContext.sound; & $this.DataContext.do }); $b.Add_MouseEnter({ [void]$this.Focus() }); $b.Add_GotKeyboardFocus({ Play 'cursor' }); $b.Add_GotFocus({ Select-Command $this })
        [void]$u.Commands.Children.Add($b)
    }
    if ($i) { $was = $S.quiet; $S.quiet = $true; Select-Command $u.Commands.Children[0]; [void]$u.Commands.Children[0].Focus(); $S.quiet = $was }
}
function Read-Out($Block) {   # a screen reader reads it out although it has no focus (Windows 10 1709 and newer; older: it does not)
    try { [Windows.Automation.AutomationProperties]::SetLiveSetting($Block, 'Polite'); [Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Block).RaiseAutomationEvent([Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) } catch {}
}
function Show-Page([string]$P, [string]$Name, $List) {
    $S.page = $P; $u.Pages.Children.Clear(); [void]$u.Pages.Children.Add($pageOf[$P]); $u.PageName.Text = $Name; $u.Foot.Text = 'Your game is only read. Nothing is uploaded.'; Set-Commands $List
}
$cmdText = @('Go on as text', { Start-Text }, 'decide'); $cmdClose = @('Close', { $w.Close() }, 'cancel'); $cmdLook = @('Look again', { Start-Check }, 'decide'); $cmdKh = @('Another KH2 folder...', { Select-Kh2 }, 'decide'); $cmdIso = @('My PS2 disc image...', { Select-Iso }, 'decide')
function Show-Say([string]$Name, [string]$Head, [string[]]$Lines, $List) { Show-Page 'Say' $Name $List; $u.SayHead.Text = $Head; $u.SayText.Text = ($Lines -join "`n").Trim(); Read-Out $u.SayHead; Read-Out $u.SayText }
# Setup's words are written for its text window: without what only helps there. (This window runs in the GMODHearts folder: it cannot be moved before the window is closed)
function Get-Plain($Lines, [string]$Press) { return @($Lines | Where-Object { $_ -notmatch 'Setup\.cmd|^What to do:$|press Enter' } | ForEach-Object { $_ -replace ', or move the GMODHearts folder to (.+?)\.$', ', or close this window, move the GMODHearts folder to $1 and start Setup there.' -replace '^Move the GMODHearts folder to (.+), then start Setup again\.$', 'Close this window, move the GMODHearts folder to $1, and start Setup there.' -replace '\bstart Setup again', "press $Press" -replace '\bStart Setup again', "Press $Press" }) }

# ---------------------------------------------------------------- the player's choices
function Start-Text {   # the same Setup in a console, with what was chosen here
    try {
        $i = New-Object Diagnostics.ProcessStartInfo "$repo\Setup.cmd", ('-Console ' + (Join-Words (Get-RunWords))); $i.WorkingDirectory = $repo; $i.UseShellExecute = $true; $env:GMODHEARTS_OPENED = $null; [void][Diagnostics.Process]::Start($i); $w.Close()
    } catch { $u.Foot.Text = 'It could not be started. Double-click Setup.cmd again.' }
}
function Join-Words($List) { return (@($List | ForEach-Object { if ($_ -match '[^\w\-/]') { '"' + ($_ -replace '(\\+)$', '$1$1') + '"' } else { $_ } }) -join ' ') }
function Select-File([string]$Title, [string]$Filter) { $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Title = $Title; $d.Filter = $Filter; if ($d.ShowDialog($w)) { return $d.FileName } }
function Select-Kh2 { $f = Select-File "Choose KINGDOM HEARTS II FINAL MIX.exe in your game's folder" 'Kingdom Hearts II Final Mix|KINGDOM HEARTS II FINAL MIX.exe'; if ($f) { $S.kh = Split-Path $f; $S.iso = ''; $S.chose = $true; Start-Check } }
function Select-Iso { $f = Select-File 'Choose the image of your own Japanese PS2 disc, Kingdom Hearts II Final Mix' 'Disc image (*.iso)|*.iso'; if ($f) { $S.iso = $f; $S.kh = ''; $S.chose = $true; Start-Check } }
function Select-GMod {
    $f = Select-File "Choose gmod.exe or hl2.exe in your Garry's Mod folder" "Garry's Mod|gmod.exe;gmod_win64.exe;hl2.exe"; if (-not $f) { return }
    $d = Split-Path $f; for ($p = $d; $p; $p = Split-Path $p) { if ([IO.File]::Exists("$p\garrysmod\gameinfo.txt")) { $d = $p; break } }   # (bin\win64\gmod.exe is the game too)
    $S.gmod = $d; Start-Check
}

# ---------------------------------------------------------------- Setup.ps1: started, heard, stopped
# It gets a console of its own, without a window (CreateNoWindow, as other programs start their helpers). The one of Setup.cmd stays where it is, minimised: whoever closes it would
# otherwise end Setup in the middle of the copy. Its input is closed, so nothing can wait for a key
function Start-Setup([string[]]$More) {
    $name = [guid]::NewGuid().ToString('N'); $x = @{ stop = (New-Object Threading.EventWaitHandle $false, 'ManualReset', "Local\GMODHeartsStop-$name"); said = $false; asked = $false }
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $setup, '-Ui', "$PID/$name") + $More
    $i = New-Object Diagnostics.ProcessStartInfo "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe", (Join-Words $a)
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardInput = $true
    $x.p = [Diagnostics.Process]::Start($i); $x.p.StandardInput.Close(); $x.line = $x.p.StandardOutput.ReadLineAsync(); return $x
}
function Get-RunWords { return @(@(Get-Choice) + $(if (-not $u.Music.IsChecked) { '-NoMusic' }) + $(if ($S.cloudOk) { '-AllowOneDrive' }) | Where-Object { $_ }) }   # what a real run gets
function Get-Choice { $a = @(); if ($S.iso) { $a += @('-PS2Iso', $S.iso) } elseif ($S.kh) { $a += @('-KH2', $S.kh) }; if ($S.gmod) { $a += @('-GMod', $S.gmod) }; return $a }
function Start-Check {
    if ($S.check) { [void]$S.check.stop.Set() }
    $S.found = $S.check = $null; Show-Page 'Look' 'Setup' @(, $cmdClose)
    try { $S.check = Start-Setup (@(Get-Choice) + '-Check') } catch { Show-NoStart $_ }
}
function Show-NoStart($Err) { Show-Say 'Setup' 'Setup cannot start' @('Windows did not let this window start Setup:', $Err.Exception.GetBaseException().Message, '', 'Look into the quarantine of your antivirus, or try it as text.') @($cmdLook, $cmdText, $cmdClose) }
function Start-Run {
    if ($S.found.cloud -and -not $S.cloudOk) {
        Show-Say 'Careful' 'This folder is in OneDrive' @('OneDrive would upload several GB of files made from your game, and can lock files while Setup works.', '', 'Better: close this, move the GMODHearts folder to C:\Games\GMODHearts and start Setup there.') @(@('Go on here', { $S.cloudOk = $true; Start-Run }, 'decide'), $cmdClose); return
    }
    $S.run = $S.tidy = $null; $S.left = ''; $S.frac = 0.0; $S.notes = @(); $S.lock = $S.wait = $S.over = $S.stopping = $S.closeAfter = $false; $S.stage = 0; $S.p = 0.0; $S.t0 = $S.ts = [DateTime]::UtcNow; $S.log = Join-Path $S.found.work 'setup.log'
    try { $S.run = Start-Setup (Get-RunWords) } catch { Show-NoStart $_; return }
    $u.SayLast.Text = ''; Show-Build
}
function Show-Build {
    $list = @(, @('Show details', { Show-Log }, 'decide')); if (-not $S.lock) { $list += , @('Stop', { Show-Stop }, 'cancel') }
    Show-Page 'Build' 'Building' $list; if ($S.lock) { $u.Foot.Text = "Please wait a moment and leave the PC on: the files are going into Garry's Mod." }; Show-Progress; Show-Now
}
function Show-Now {
    $u.BuildHead.Text = $(if ($S.wait) { 'One more thing' } else { 'Making your Sora' }); $t = $(if ($S.wait) { "Please close Garry's Mod. Setup then goes on by itself." } else { "Now: $($stages[$S.stage][1])" })
    if ($u.NowText.Text -ne $t) { $u.NowText.Text = $t; Read-Out $u.NowText }
}
function Show-Progress {
    $sh = @($num.shares.($S.found.kind)); if ($S.found.built) { $sh[0] = 0 }; $before = 0.0; for ($i = 0; $i -lt $S.stage; $i++) { $before += $sh[$i] }
    # between two words from Setup the bar goes on with the clock, but never to the end of the part
    $in = [Math]::Min(0.95, ([DateTime]::UtcNow - $S.ts).TotalMinutes / [Math]::Max(0.1, $sh[$S.stage])); $in = [Math]::Max($in, $S.frac)
    $S.p = [Math]::Max($S.p, [Math]::Min(1.0, ($before + $sh[$S.stage] * $in) / ($sh | Measure-Object -Sum).Sum)); $w.TaskbarItemInfo.ProgressValue = $S.p; $w.TaskbarItemInfo.ProgressState = $(if ($S.wait) { 'Paused' } else { 'Normal' })
    $u.Fill.Width = [Math]::Max(22.0, 474 * $S.p); $u.Bar.Value = 100 * $S.p; $u.TimeText.Text = "About $([Math]::Floor(100 * $S.p)) % done. $([Math]::Floor(([DateTime]::UtcNow - $S.t0).TotalMinutes)) minutes so far, usually $($S.found.minutes)."
    for ($i = 0; $i -lt 6; $i++) {
        $k = $(if ($i -lt $S.stage) { 0 } elseif ($i -eq $S.stage) { 1 } else { 2 }); $a, $b = $rows[$i]; $a.Text = [string][char](0x2714, 0x25B6, 0x25CB)[$k]; $b.FontWeight = ('Normal', 'Bold', 'Normal')[$k]; $a.Opacity = $b.Opacity = (1, 1, 0.75)[$k]
        [Windows.Automation.AutomationProperties]::SetName($b, "$(('done', 'being made', 'not yet')[$k]): $($stages[$i][0])"); [Windows.Automation.AutomationProperties]::SetName($a, ' ')
    }
}
function Show-Log { if ([IO.File]::Exists($S.log)) { [void][Diagnostics.Process]::Start("$env:SystemRoot\System32\notepad.exe", "`"$($S.log)`"") } }
function Show-Stop {
    if ($S.lock) { $u.Foot.Text = "Please wait a moment: the files are going into Garry's Mod."; Read-Out $u.Foot; return }
    Show-Say 'Building' 'Stop for now?' @('Finished parts are kept: next time Setup goes on from there.', '', "What is in your Garry's Mod now stays as it is.") @(@('Keep going', { $S.closeAfter = $false; Show-Build }, 'decide'), @('Stop', { Stop-Run }, 'cancel'))
}
function Stop-Run { $S.stopping = $true; [void]$S.run.stop.Set(); Show-Say 'Building' 'Stopping...' @('One moment.') @() }
# a run that did not come to its end: first what it left in the game's folders goes away, then the page says how things are
function Start-Tidy([string]$State) {
    $S.ended = $State; $S.stopping = $true; Show-Say 'Building' $(if ($State -eq 'stopped') { 'Stopping...' } else { 'One moment...' }) @('Tidying up.') @()
    try { $S.tidy = Start-Setup @('-Tidy', '-GMod', $S.gmod) } catch { Show-Ended $State }
}
function Show-Ended([string]$State) {
    $S.over = $true; $w.TaskbarItemInfo.ProgressState = $(if ($State -eq 'stopped') { 'None' } else { 'Error' })
    if ($State -eq 'stopped') { if ($S.closeAfter) { $w.Close(); return }; Show-Say 'Stopped' 'Stopped' @('Finished parts are kept: next time Setup goes on from there.', '', "What is in your Garry's Mod now was not changed.$(if ($S.left) { " Only this could not be tidied up: $($S.left). The next Setup does it." })") @(@('Go on', { Start-Run }, 'decide'), $cmdClose) }
    else { Show-Say 'Stopped' 'Setup ended before it was done' @('Something closed it: a restart, an antivirus or another program.', '', $(if ($S.lock) { "The files in your Garry's Mod may be partly old and partly new. Press Try again: that repairs it." } else { "What is in your Garry's Mod now was not changed. Press Try again: finished parts are kept." })) @(@('Try again', { Start-Run }, 'decide'), @('Open setup.log', { Show-Log }, 'decide'), $cmdText, $cmdClose) }
}
function Show-Why($O, [string]$Press) {   # Setup says why it cannot start
    # what Setup had chosen by then stays chosen, also for "Go on as text"
    if ($O.iso) { $S.iso = $O.iso; $S.kh = '' } elseif ($O.kh) { $S.kh = $O.kh; $S.iso = '' }; if ($null -ne $O.music -and -not $S.chose -and -not $S.musicSet) { $u.Music.IsChecked = [bool]$O.music; $S.musicSet = $false }
    if ($O.gmod) { $S.gmod = $O.gmod }; $say = Get-Plain $O.lines $Press; $again = $(if ($Press -eq 'Try again') { @('Try again', { Start-Run }, 'decide') } else { $cmdLook }); $n = 'Setup'
    switch ($O.page) {
        'kh2' {
            $t = @('Setup did not find it by itself. It is part of KINGDOM HEARTS HD 1.5+2.5 ReMIX (Steam or Epic Games Store).', '', 'Choose its folder, or an .iso file of your own Japanese PS2 disc, Kingdom Hearts II Final Mix.'); if ($S.kh) { $t = @("This is not its folder: $($S.kh)", '', 'It is the one with the file KINGDOM HEARTS II FINAL MIX.exe in it.') }
            $S.kh = ''; Show-Say $n 'Where is your Kingdom Hearts II?' $t @(@('Choose its folder...', { Select-Kh2 }, 'decide'), $cmdIso, $cmdLook, $cmdClose)
        }
        'iso' { $t = "It is not there any more: $($S.iso)"; $S.iso = ''; Show-Say $n 'Your disc image was not found' @($t) @(@('Another disc image...', { Select-Iso }, 'decide'), $cmdKh, $cmdClose) }
        'gmod' { $S.gmod = ''; Show-Say $n "Where is your Garry's Mod?" $say @(@('Choose its folder...', { Select-GMod }, 'decide'), $cmdLook, $cmdClose) }
        'kit' { Show-Say $n 'The builder kit is not complete' $say @($again, $cmdText, $cmdClose) }
        'space' { Show-Say $n 'There is too little room' $say @($again, $cmdClose) }
        'runs' { Show-Say $n "Garry's Mod is running" @("Close Garry's Mod (or its server), then press Try again.") @($again, $cmdClose) }
        'lock' { Show-Say $n 'Another Setup is still running' @('Wait until it is done, then press Try again if you still need this one.') @($again, $cmdClose) }
        'held' { Show-Say $n 'Another program holds a file' $say @($again, $cmdClose) }
        default { Show-Say $n 'Setup cannot start' $say @($again, $cmdText, $cmdClose) }
    }
}
function Show-Failed($O) {
    $S.over = $true; $S.log = $O.log; $w.TaskbarItemInfo.ProgressState = 'Error'; Play 'cancel'
    $head = switch ($O.page) { 'space' { 'The drive is full' } 'disc' { 'This is another disc' } 'files' { 'Your game''s files are not the original ones' } 'lock' { 'Another build is still running' } default { 'Setup had to stop' } }
    $t = @(Get-Plain $O.tip 'Try again') + @('', $(if ($O.changed) { "The files in your Garry's Mod are now partly old and partly new. Press Try again: that repairs it." } else { "What is in your Garry's Mod now was not changed.$(if ("$($O.tip)" -notmatch 'parts are kept') { ' Finished parts are kept.' })" }))
    if ($O.page -eq 'other') { $t = @("$($O.what)") + $t }
    $list = @(, @('Try again', { Start-Run }, 'decide')); if ($O.page -eq 'disc') { $list += , @('Another disc image...', { Select-Iso }, 'decide'); $list += , $cmdKh }
    Show-Say 'Stopped' $head $t ($list + @(@('Open setup.log', { Show-Log }, 'decide'), $cmdClose))
}
function Show-Done($O) {
    $S.over = $true; $S.log = $O.log; $S.work = $O.work; $w.TaskbarItemInfo.ProgressState = 'None'
    $u.TidyText.Text = "The work folder ($($O.gb) GB) is not needed to play. Without it the next update takes longer."
    $t = @($S.notes | ForEach-Object { ($_ -replace '^\((.*)\)$', '$1' -replace ' Details: .*?setup\.log' -replace '\bstart Setup again', 'run Setup again').Trim() })
    $u.NoteBox.Visibility = $(if ($t.Count) { 'Visible' } else { 'Collapsed' }); $u.NoteText.Text = $t -join "`n`n"
    Show-Page 'Done' 'Finished' (@(@("Start Garry's Mod", { [void][Diagnostics.Process]::Start('steam://rungameid/4000') }, 'decide'), @('Show the work folder', { [void][Diagnostics.Process]::Start("$env:SystemRoot\explorer.exe", "`"$($S.work)`"") }, 'decide')) + $cmdDeck + @(, $cmdClose)); Read-Out $u.HowText; Play 'decide'
}
function Show-Ready($O) {
    Show-Page 'Ready' 'Setup' (@(@($(if ($O.update) { 'Update my Sora!' } else { 'Make my Sora!' }), { Start-Run }, 'decide'), $cmdKh, $cmdIso, @("Another Garry's Mod...", { Select-GMod }, 'decide')) + @(if ($O.update) { $cmdDeck })); Read-Out $u.ReadyFine
}

# ---------------------------------------------------------------- the copy for the player's own Steam Deck (Setup.ps1 -Deck, DeckCopy.ps1). GMODSORA_STICKS = folders that play the sticks (tests)
$cmdDeck = @(if ([IO.File]::Exists("$here\DeckCopy.ps1")) { , @('Copy for my Steam Deck', { $S.deckBack = @{ page = $S.page; name = $u.PageName.Text; list = @($u.Commands.Children | ForEach-Object { , @($_.Content, $_.DataContext.do, $_.DataContext.sound) }) }; Show-Deck }, 'decide') })
$cmdDeckBack = @('Back', { Show-Page $S.deckBack.page $S.deckBack.name $S.deckBack.list }, 'cancel')
function Get-Sticks {   # what its command says -> its folder
    $h = [ordered]@{}
    $dirs = $(if ($env:GMODSORA_STICKS) { $env:GMODSORA_STICKS.Split(';') } else { [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Removable' } | ForEach-Object { $_.Name } })
    foreach ($d in $dirs) { try { if ([IO.Directory]::Exists($d)) { $h["$d ($(((New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($d))).AvailableFreeSpace / 1GB).ToString('0.0')) GB free)"] = $d } } catch {} }   # (a card reader without a card)
    return $h
}
function Show-Deck {
    $S.sticks = Get-Sticks
    $list = @($S.sticks.Keys | Select-Object -First 4 | ForEach-Object { , @($_, { Start-Deck $S.sticks[$this.Content] }, 'decide') }) + @(@('Another place...', { Select-Stick }, 'decide'), @('Look again', { Show-Deck }, 'decide'), $cmdDeckBack)
    $which = @(if ($S.deckBack.page -eq 'Ready') { 'This copies the Sora you have now. For the new version, update first.', '' })
    Show-Say 'Steam Deck' 'A copy for your own Steam Deck' ($which + @("Setup puts this Sora on a USB stick or SD card, with a file to double-click on the Deck. That one finds Garry's Mod, copies, and checks every file.", '',
        $(if ($S.sticks.Count) { 'Choose your stick or card. The other files on it stay.' } else { 'Put in a USB stick or SD card, then press Look again.' }), '', 'The copy is made from your own game, for your own Steam Deck: please do not share it. We could not test it on a Deck ourselves.')) $list
}
function Select-Stick {
    Add-Type -AssemblyName System.Windows.Forms; $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Choose your USB stick or SD card'; $d.ShowNewFolderButton = $false
    if ($d.ShowDialog() -eq 'OK') { Start-Deck $d.SelectedPath }
}
function Start-Deck([string]$To) {
    try { $S.deck = Start-Setup @('-Deck', $To, '-GMod', $S.gmod) } catch { Show-NoStart $_; return }
    Show-Say 'Steam Deck' 'Making the copy' @('One moment...') @(, @('Stop', { Stop-Deck }, 'cancel'))
}
function Stop-Deck { [void]$S.deck.stop.Set(); Show-Say 'Steam Deck' 'Stopping...' @('One moment.') @() }
function Show-NoDeck($Lines) { Show-Say 'Steam Deck' $(if ("$Lines" -match '^The copy was stopped') { 'The copy was stopped' } else { 'The copy could not be made' }) (Get-Plain @($Lines | Where-Object { $_ -ne 'The copy was stopped.' }) 'Choose again') @(@('Choose again', { Show-Deck }, 'decide'), $cmdDeckBack, $cmdClose) }
function Read-Deck($O) {
    switch ($O.t) {
        'deck' { if ($u.SayHead.Text -eq 'Making the copy') { $u.SayText.Text = "$($O.say), about $([Math]::Floor(100 * $O.frac)) % done.`n`nOn a slow stick this can take a while. Please leave it in." } }
        'deckstop' { $S.deck.said = $true; Play 'cancel'; Show-NoDeck $O.lines }
        'deckdone' {
            $S.deck.said = $true; $S.deckAt = $O.at; Play 'decide'
            Show-Say 'Steam Deck' 'The copy is ready' @('1. Remove the stick or card safely ("Eject" in Windows).', '2. On the Steam Deck: go to Desktop Mode, plug it in and open its folder GMODHearts-for-my-Steam-Deck.', '3. Double-click "Copy GMODHearts to this Deck" and wait for "Done".', '', "$($O.pad)", 'READ-ME-FIRST.txt in that folder has every step. Please do not share the copy: it is made from your own game.') @(
                @('Show the copy', { [void][Diagnostics.Process]::Start("$env:SystemRoot\explorer.exe", "`"$($S.deckAt)`"") }, 'decide'), $cmdDeckBack, $cmdClose)
        }
    }
}
function Read-Line($X, $O) {
    if ("$($O.t)" -like 'deck*') { if ([object]::ReferenceEquals($X, $S.deck)) { Read-Deck $O }; return }
    $mine = [object]::ReferenceEquals($X, $S.run)   # (else the preview's)
    switch ($O.t) {
        'found' {
            $S.found = $O; $S.kh = $O.kh; $S.iso = $O.iso; if ($O.iso) { $S.kh = '' }; $S.gmod = $O.gmod; $u.KhText.Text = $(if ($O.iso) { $O.iso } else { $O.kh }); $u.GmText.Text = $O.gmod; $u.KhMark.Text = $u.GmMark.Text = [string][char]0x2714
            foreach ($m in $u.KhMark, $u.GmMark) { [Windows.Automation.AutomationProperties]::SetName($m, 'found') }
            $u.ReadyHead.Text = $(if ($O.update) { 'Update GMODHearts' } else { 'Welcome to GMODHearts' }); $u.ReadyFine.Text = "Takes about $($O.minutes) minutes.`nNeeds $($O.gb) GB of free space while it works."
            if ($null -ne $O.music -and -not $S.chose -and -not $S.musicSet) { $u.Music.IsChecked = [bool]$O.music; $S.musicSet = $false }
            if ($O.update -and $O.last -ne 'pc' -and $O.kind -eq 'pc' -and -not $S.chose) {   # (as Setup.ps1 -Ask does)
                $head, $why = $(if ($O.last) { 'Your Sora was made from your PS2 disc', 'Setup does not know any more where its image is, and found the PC game here.' } else { 'Which game is your Sora from?', 'Setup cannot tell from which game your Sora was made, and found the PC game here.' })
                Show-Say 'Setup' $head @($why, '', 'Which one should this Sora be made from?') @($cmdIso, @('Use the PC game now', { $S.chose = $true; Show-Ready $S.found }, 'decide'), $cmdClose); return
            }
            Show-Ready $O
        }
        'sounds' { Read-Sounds $O.dir }
        'stop' { $X.said = $true; if ($mine) { $S.over = $true; $w.TaskbarItemInfo.ProgressState = 'None'; Play 'cancel' }; Show-Why $O $(if ($mine) { 'Try again' } else { 'Look again' }) }
        'part' { if ($O.stage -ne $S.stage) { $S.stage = $O.stage; $S.ts = [DateTime]::UtcNow; $S.frac = 0.0; $u.SayLast.Text = '' }; $S.frac = [Math]::Max([double]$O.frac, [double]$S.frac); if ($O.say) { $u.SayLast.Text = $O.say }; if ($S.page -eq 'Build') { Show-Progress; Show-Now } }
        'wait' { $S.wait = [bool]$O.on; if ($S.wait) { $S.closeAfter = $false; Play 'cancel' }; Show-Build }
        'lock' { $S.lock = $true; $S.closeAfter = $S.stopping = $false; Show-Build }
        'note' { $S.notes += $O.text }
        'tidy' { $X.said = $true; $S.left = $O.left; Show-Ended $S.ended }
        'failed' { $X.said = $true; Show-Failed $O }
        'done' { $X.said = $true; Show-Done $O }
    }
}
function Read-Setup($X) {   # what it has said since; when it has ended without a last word, that is said
    while ($X.line -and $X.line.IsCompleted) {
        $l = $X.line.Result; $X.line = $null
        if ($null -eq $l) { break }
        $X.line = $X.p.StandardOutput.ReadLineAsync()   # first the next one: a mistake with this one must not bring it again and again
        if ($l.StartsWith('@@')) { try { Read-Line $X ([Uri]::UnescapeDataString($l.Substring(2)) | ConvertFrom-Json) } catch { Note "ERROR $($_.Exception.GetBaseException().Message) at $($_.InvocationInfo.ScriptLineNumber)" } }
    }
    if (-not $X.line -and -not $X.said) {
        $X.said = $true
        if ([object]::ReferenceEquals($X, $S.run)) { Start-Tidy $(if ($S.stopping) { 'stopped' } else { 'gone' }) }
        elseif ([object]::ReferenceEquals($X, $S.tidy)) { Show-Ended $S.ended }
        elseif ([object]::ReferenceEquals($X, $S.deck)) { Show-NoDeck @('It ended without a word. Something may have closed it, for example an antivirus.') }
        elseif ($S.page -eq 'Look') { Show-Say 'Setup' 'Setup cannot start' @('It ended without a word. Something may have closed it, for example an antivirus.') @($cmdLook, $cmdText, $cmdClose) }
    }
}
$tick = New-Object Windows.Threading.DispatcherTimer; $tick.Interval = [TimeSpan]::FromMilliseconds(60); $script:beat = 0
$tick.Add_Tick({
    foreach ($x in $S.check, $S.run, $S.tidy, $S.deck) { if ($x) { Read-Setup $x } }
    if ((++$script:beat % 16) -eq 0 -and $S.page -eq 'Build') { Show-Progress }
})
$muted = { Show-Mute; if ($S.soundDir) { try { if ($u.Mute.IsChecked) { [IO.File]::WriteAllText("$($S.soundDir)\muted.txt", 'x') } else { [IO.File]::Delete("$($S.soundDir)\muted.txt") } } catch {} } }
$u.Mute.Add_Checked($muted); $u.Mute.Add_Unchecked($muted)   # (not Click: a screen reader's switch raises none)
$u.Music.Add_Checked({ $S.musicSet = $true }); $u.Music.Add_Unchecked({ $S.musicSet = $true })   # (from then on no new look at the games changes it)
$u.Mute.Add_MouseEnter({ Play 'cursor' }); $u.Music.Add_MouseEnter({ Play 'cursor' }); $u.Music.Add_Click({ Play 'decide' })
$w.Add_PreviewKeyDown({ if ($_.Key -eq 'Escape' -and $S.page -eq 'Build') { $_.Handled = $true; Show-Stop } })
$w.Add_Closing({ if ($S.run -and -not $S.over) { $_.Cancel = $true; if (-not $S.stopping) { $S.closeAfter = -not $S.lock; if ($S.lock -and $S.page -ne 'Build') { Show-Build }; Show-Stop } } })
$w.Add_Closed({ $tick.Stop(); foreach ($x in $S.check, $S.deck) { if ($x) { [void]$x.stop.Set() } } })
# whatever goes wrong in here must not take a running Setup with it
$w.Dispatcher.Add_UnhandledException({ $_.Handled = $true; Note "ERROR $($_.Exception.GetBaseException().Message)" })

# the whole window shrinks on a screen that is too small for it: nothing is cut off
$at = @("$env:GMODHEARTS_WINDOW_AT".Split(',') | Where-Object { $_ } | ForEach-Object { [double]$_ }); $wa = [Windows.SystemParameters]::WorkArea; $sw = $wa.Width; $sh = $wa.Height; if ($at.Count -eq 4) { $sw = $at[2]; $sh = $at[3] }
$k = [Math]::Min(1.0, [Math]::Min(($sw - 24) / 960, ($sh - 48) / 640)); $u.Box.Width = 960 * $k; $u.Box.Height = 640 * $k
if ($at.Count) { $w.WindowStartupLocation = 'Manual'; $w.Left = $at[0]; $w.Top = $at[1]; $w.ShowActivated = $false; $w.ShowInTaskbar = $false }
$w.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$here\window\heart.png"); Show-Mute
$w.Add_ContentRendered({
    if ($env:GMODHEARTS_OPENED) { try { [IO.File]::WriteAllText($env:GMODHEARTS_OPENED, 'open') } catch {} }
    if (-not $at.Count) { $w.Topmost = $true; [void]$w.Activate(); $w.Topmost = $false }   # (the console it comes from is minimised: Windows would leave it behind the others)
    $S.quiet = $false; Start-Check; $tick.Start()
})
[void]$w.ShowDialog()
exit 0
