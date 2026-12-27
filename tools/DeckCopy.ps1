# "Make a copy for my own Steam Deck": puts the installed, finished addon into one folder on a USB stick or SD card, together with the Deck's part (tools\deck: a file to
# double-click there, which finds Garry's Mod, copies and checks). Dot-sourced by Setup.ps1 -Deck <stick or folder> [-GMod <folder>]; the PC game's Sora and the disc's alike.
#   <chosen>\GMODHearts-for-my-Steam-Deck\   READ-ME-FIRST.txt, Copy-GMODHearts-to-this-Deck.desktop, copy-to-deck.sh, files.sha256, gmodhearts-build.txt (our mark), kh2sora\..., and pad\gmcl_kh2pad_win64.dll when
#   this Garry's Mod has our controller file (for a Garry's Mod that runs with Proton there; the Linux game does not look at it)
# Only files of Setup's own list, and only while they are as Setup made them. Written beside an earlier copy (.new), each file read again, then swapped in by renaming.
# Never through a link, never over a folder without our mark or with somebody else's file in it. Garry's Mod is only read.
# To the window (function Tell): deck { frac, say }, deckdone { at, pad }, deckstop { lines }.
$DeckName = 'GMODHearts-for-my-Steam-Deck'
$DeckParts = 'READ-ME-FIRST.txt', 'Copy-GMODHearts-to-this-Deck.desktop', 'copy-to-deck.sh'
$DeckJunk = '.directory', 'desktop.ini', 'Thumbs.db', '.DS_Store'   # what a file window leaves behind

function Stop-Deck([string[]]$Lines, [int]$Code = 2) { Tell 'deckstop' @{ lines = @($Lines) }; Stop-Setup -Page 'told' -Code $Code -Lines $Lines }
$deckAsk = $null; $deckOf = $null
function Test-DeckAsked {   # the window asks for the end, or is gone
    if (-not $Ui) { return $false }
    if (-not $script:deckAsk) { try { $script:deckAsk = [Threading.EventWaitHandle]::OpenExisting("Local\GMODHeartsStop-$($Ui.Split('/')[1])"); $script:deckOf = [Diagnostics.Process]::GetProcessById([int]$Ui.Split('/')[0]); $null = $deckOf.Handle } catch { return $true } }
    return ($deckAsk.WaitOne(0) -or $deckOf.HasExited)
}
# reads a file, and writes it to $To when given; -> its sha256. In pieces, so that a stop does not wait for a big file
function Copy-DeckFile([string]$From, [string]$To = '') {
    $sha = [Security.Cryptography.SHA256]::Create(); $out = $null; $in = New-Object IO.FileStream $From, 'Open', 'Read', 'Read'
    try {
        if ($To) { $out = New-Object IO.FileStream $To, 'CreateNew', 'Write', 'None' }
        while (($n = $in.Read($deckBuffer, 0, $deckBuffer.Length)) -gt 0) {
            if (Test-DeckAsked) { throw 'asked to stop' }
            [void]$sha.TransformBlock($deckBuffer, 0, $n, $null, 0); if ($out) { $out.Write($deckBuffer, 0, $n) }
        }
        [void]$sha.TransformFinalBlock($deckBuffer, 0, 0); return [BitConverter]::ToString($sha.Hash).Replace('-', '').ToLowerInvariant()
    } finally { $in.Dispose(); if ($out) { $out.Dispose() }; $sha.Dispose() }
}
# the smallest piece of room a file takes on that drive: 9000 small files on a big stick need much more than their size
function Get-DeckPiece([string]$P) {
    try {
        Add-Type -Namespace Gs -Name Disk -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern bool GetDiskFreeSpace(string root, out uint sectors, out uint bytes, out uint free, out uint all);'
        [uint32]$s = 0; [uint32]$b = 0; [uint32]$f = 0; [uint32]$a = 0
        if ([Gs.Disk]::GetDiskFreeSpace([IO.Path]::GetPathRoot($P), [ref]$s, [ref]$b, [ref]$f, [ref]$a) -and $s -and $b) { return [long]$s * $b }
    } catch {}
    return [long]128KB
}
# our controller file in this Garry's Mod: { File = '' or its path, Say = the line for the player }. Ours by the same signs as in Setup.ps1 Get-PadSkip
$DeckPadName = 'gmcl_kh2pad_win64.dll'
function Get-DeckPad([string]$Game) {
    $bin = Join-Path $Game 'garrysmod\lua\bin'; $f = Join-Path $bin $DeckPadName; $no = 'Without the controller file: '
    foreach ($p in (Split-Path $bin), $bin, $f) { if (Test-IsLink $p) { return @{ File = ''; Say = "$no$p is a link to somewhere else." } } }
    if (-not [IO.File]::Exists($f)) { return @{ File = ''; Say = "${no}it is not in this Garry's Mod." } }
    try {
        $ours = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($f)) -match 'kh2pad \d+ SDL '
        $kitOne = Join-Path $(if ($Kit) { Get-CleanPath $Kit } else { $DefaultKit }) "gmod\$DeckPadName"
        if (-not $ours -and [IO.File]::Exists($kitOne)) { $ours = (Get-FileHash -Algorithm SHA256 -LiteralPath $kitOne).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash }
    } catch { return @{ File = ''; Say = "$no$f cannot be read." } }
    if (-not $ours) { return @{ File = ''; Say = "$no$f is not from GMODHearts." } }
    return @{ File = $f; Say = "With the controller file. It is only used when Garry's Mod runs with Proton on the Deck: READ-ME-FIRST.txt says how." }
}
# a file of the player in an earlier copy: '' or its path
function Find-DeckStranger([string]$Dir) {
    $ours = @{}; foreach ($n in $DeckParts + $BuildMark + 'files.sha256') { $ours[$n] = 1 }
    if ([IO.File]::Exists("$Dir\files.sha256")) { foreach ($l in [IO.File]::ReadAllLines("$Dir\files.sha256")) { if ($l -match '^[0-9a-f]{64}  (.+)$') { $ours[$Matches[1].Replace('/', '\')] = 1 } } }
    foreach ($f in Get-TreeFiles $Dir) { if (-not $ours[(Get-Rel $f $Dir)] -and $DeckJunk -notcontains [IO.Path]::GetFileName($f)) { return $f } }
    return ''
}

function Invoke-DeckCopy([string]$To, [string]$Game) {
    Say 'GMODHearts: a copy for your own Steam Deck'
    Say '=========================================='
    # ---- from where: the installed addon, whole and as Setup made it
    if (-not $Game) { $Game = Find-GMod }
    if (-not $Game) { Stop-Deck @("Garry's Mod not found: Setup looked in all Steam libraries.", 'Tell Setup where it is: Setup.cmd -Deck "E:\" -GMod "<the GarrysMod folder>"') }
    $no = Get-GModRefusal $Game; if ($no) { Stop-Deck @($no) }
    $from = Join-Path $Game 'garrysmod\addons\kh2sora'; $list = "$from\gmodhearts-setup.txt"
    if (-not (Test-FirstLine $list '^# GMODHearts Setup: ')) { Stop-Deck @("Sora is not yet in this Garry's Mod: $Game", 'First let Setup make him here. Then make the copy for your Steam Deck.') }
    $busy = Get-SetupMutex $from; if (-not $busy) { Stop-Deck @('Another GMODHearts Setup is still running. Wait until it is done, then make the copy.') }
    $want = @{}; $twice = $false; $bytes = [long]0
    foreach ($l in [IO.File]::ReadAllLines($list)) { if ($l -match '^([0-9a-f]{64}) (.+)$') { if ($want.ContainsKey($Matches[2])) { $twice = $true }; $want[$Matches[2]] = $Matches[1] } }
    $bad = 'Start Setup and let it finish: that puts it right. Then make the copy for your Steam Deck.'
    if ($twice -or -not $want.Count) { Stop-Deck @("The last Setup did not come to its end, so the Sora in this Garry's Mod is not whole.", $bad) }
    $sizes = @{}
    foreach ($rel in @($want.Keys) + 'gmodhearts-setup.txt') {
        $p = Join-Path $from $rel
        if (-not (Test-UnderPath $p $from) -or -not [IO.File]::Exists($p)) { Stop-Deck @("A file of the Sora in this Garry's Mod is missing: $p", $bad) }
        $sizes[$rel] = (New-Object IO.FileInfo($p)).Length; $bytes += $sizes[$rel]
    }
    $pad = Get-DeckPad $Game; $padSize = [long]0; if ($pad.File) { $padSize = (New-Object IO.FileInfo($pad.File)).Length; $bytes += $padSize }
    # ---- to where
    $To = Get-CleanPath $To
    for ($p = $To; $p; $p = [IO.Path]::GetDirectoryName($p)) { if ([IO.Path]::GetFileName($p) -eq $DeckName) { $To = [IO.Path]::GetDirectoryName($p) } }   # (the folder of an earlier copy was chosen)
    if (-not [IO.Directory]::Exists($To)) { Stop-Deck @("This place was not found: $To", 'Plug in your USB stick or SD card and choose it, for example: Setup.cmd -Deck "E:\"') }
    foreach ($p in @($ProtectedPaths) + $Game) { if ($p -and (Test-UnderPath $To $p)) { Stop-Deck @("This place is inside $p, which is only read here.", 'Choose your USB stick or SD card.') } }
    foreach ($v in 'OneDrive', 'OneDriveConsumer', 'OneDriveCommercial') {
        $o = [Environment]::GetEnvironmentVariable($v); if ($o -and (Test-UnderPath $To $o)) { Stop-Deck @("This place is inside OneDrive ($o), which would upload files made from your game.", 'Choose your USB stick or SD card.') }
    }
    $at = Join-Path $To $DeckName; $new = "$at.new"; $old = "$at.old"
    $held = Get-SetupMutex $at; if (-not $held) { Stop-Deck @('Another window is making this copy already.') }
    foreach ($d in $at, $new, $old) { $no = Get-FolderRefusal $d 'mark'; if ($no) { Stop-Deck @($no, 'Move it away, or choose another place.') } }
    if ([IO.Directory]::Exists($at)) { $x = Find-DeckStranger $at; if ($x) { Stop-Deck @("This file is not from GMODHearts: $x", 'The old copy is replaced as a whole. Move your file out of it, then start again.') } }
    $deckSrc = Join-Path $PSScriptRoot 'deck'
    foreach ($n in $DeckParts) { if (-not [IO.File]::Exists("$deckSrc\$n")) { Stop-Deck @("A file of GMODHearts is missing: $deckSrc\$n", 'Unzip GMODHearts again into this folder.') } }

    if ($WhatIf) { Say 'This was only a preview (-WhatIf): nothing was written.'; Say "The copy would go from $from to $at"; return }
    # from here on this thread heeds the window itself (Test-DeckAsked): the half copy has to go before the end
    [Threading.Monitor]::Enter($watch.SyncRoot); try { $watch.Copy = $true } finally { [Threading.Monitor]::Exit($watch.SyncRoot) }
    [void][GsLink]::Awake(); $script:deckBuffer = New-Object byte[] 1MB; $doing = "writing to $To"
    try {
        # what an earlier one, stopped in the middle, left
        if ([IO.Directory]::Exists($old) -and -not [IO.Directory]::Exists($at)) { [IO.Directory]::Move($old, $at) }
        foreach ($d in $old, $new) { Invoke-Patient { Remove-Tree $d } }
        $piece = Get-DeckPiece $To; $need = [long]0; foreach ($s in @($sizes.Values) + $padSize) { $need += [Math]::Ceiling($s / $piece) * $piece }
        $need = ($need + ($want.Count / 8 + 60) * $piece + 20MB) / 1GB; $drive, $free = Get-Drive $To   # (the folders, the list, some reserve)
        if ($free -lt $need) { Stop-Deck @(("There is too little free space on {0} ({1:N1} GB free, about {2:N1} GB needed)." -f $drive, $free, $need), 'Free some room or take another stick. Nothing was changed.') }

        Say "From:  $from"; Say "To:    $at"
        Say ("Copying {0} files ({1:N1} GB). On a slow stick this can take a while. Every file is read again to check it." -f $sizes.Count, ($bytes / 1GB))
        [void][IO.Directory]::CreateDirectory($new); Set-BuildMark $new
        $lines = New-Object 'Collections.Generic.List[string]'; $done = [long]0; $n = 0; $told = [DateTime]::MinValue; $tenth = 0; $made = @{}
        foreach ($rel in @($sizes.Keys | Sort-Object)) {
            if (Test-DeckAsked) { throw 'asked to stop' }
            $f = Join-Path $from $rel; $t = Join-Path "$new\kh2sora" $rel; $dir = [IO.Path]::GetDirectoryName($t)
            if (-not $made[$dir]) { [void][IO.Directory]::CreateDirectory($dir); $made[$dir] = 1 }
            $sum = Copy-DeckFile $f $t
            if ($want[$rel] -and $sum -ne $want[$rel]) { Remove-Tree $new; Stop-Deck @("A file of the Sora in this Garry's Mod is not as Setup made it: $f", $bad, 'No copy was made.') }
            if ((Copy-DeckFile $t) -ne $sum) { throw "$t was not written correctly. The stick or card may be damaged." }
            $lines.Add("$sum  kh2sora/$($rel.Replace('\', '/'))"); $done += $sizes[$rel]; $n++
            $frac = 0.5 * $done / [Math]::Max(1, $bytes) + 0.5 * $n / $sizes.Count   # (small files take their time too)
            if (([DateTime]::UtcNow - $told).TotalMilliseconds -gt 400) { $told = [DateTime]::UtcNow; Tell 'deck' @{ frac = [Math]::Round($frac, 3); say = "$n of $($sizes.Count) files" } }
            if ([Math]::Floor($frac * 10) -gt $tenth) { $tenth = [Math]::Floor($frac * 10); Write-Host "   $($tenth * 10) % done" }
        }
        if ($pad.File) {
            [void][IO.Directory]::CreateDirectory("$new\pad"); $t = "$new\pad\$DeckPadName"; $sum = Copy-DeckFile $pad.File $t
            if ((Copy-DeckFile $t) -ne $sum) { throw "$t was not written correctly. The stick or card may be damaged." }
            $lines.Add("$sum  pad/$DeckPadName"); $n++
        }
        $lf = New-Object Text.UTF8Encoding $false
        $head = '# GMODHearts, for your own Steam Deck. Made from your own Kingdom Hearts II: please do not share.', "# files $n", "# bytes $bytes"
        [IO.File]::WriteAllText("$new\files.sha256", ((@($head) + $lines + '# end') -join "`n") + "`n", $lf)
        foreach ($p in $DeckParts) { $text = [IO.File]::ReadAllText("$deckSrc\$p").Replace("`r`n", "`n"); if ($p -like '*.txt') { $text = $text.Replace("`n", "`r`n") }; [IO.File]::WriteAllText("$new\$p", $text, $lf) }
        if (Test-DeckAsked) { throw 'asked to stop' }
        # the swap: two renames
        if ([IO.Directory]::Exists($at)) { Invoke-Patient { [IO.Directory]::Move($at, $old) } }
        Invoke-Patient { [IO.Directory]::Move($new, $at) }
    } catch {
        $why = $_.Exception.GetBaseException().Message
        try { if ([IO.Directory]::Exists($old) -and -not [IO.Directory]::Exists($at)) { [IO.Directory]::Move($old, $at) }; Invoke-Patient { Remove-Tree $new } } catch {}
        $rest = if ([IO.Directory]::Exists($new)) { "An unfinished folder is left: $new. The next copy removes it, or delete it." } elseif ([IO.Directory]::Exists($at)) { 'Your earlier copy is still there.' } else { 'Nothing is left on the stick or card.' }
        if ($why -eq 'asked to stop') { Stop-Deck @('The copy was stopped.', $rest) 3 }
        Stop-Deck @("The copy did not work ($doing): $why", $rest, 'Is the stick or card still plugged in, and not write-protected? Then start again.') 1
    }
    try { Invoke-Patient { Remove-Tree $old } } catch { Say-Note "   The old copy could not be removed: $old. You may delete it." }
    Tell 'deckdone' @{ at = $at; pad = $pad.Say }
    Say
    Say "Done: the copy for your Steam Deck is in $at"
    Say $pad.Say
    Say 'Now remove the stick or card safely ("Eject" in Windows), and plug it into your Steam Deck.'
    Say 'In Desktop Mode, open the folder there and double-click "Copy GMODHearts to this Deck". READ-ME-FIRST.txt has every step.'
    Say 'It is made from your own Kingdom Hearts II, for your own Steam Deck: please do not share it.'
}
