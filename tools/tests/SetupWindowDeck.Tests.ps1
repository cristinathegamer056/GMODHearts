# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools\tests\SetupWindowDeck.Tests.ps1
# "Copy for my Steam Deck" in Setup's window, driven from outside (SetupDriver.ps1), with the real Setup.ps1 / DeckCopy.ps1 and pretended builds. The window stands off the screen.
# GMODSORA_STICKS = the folders that play the USB sticks.
. "$PSScriptRoot\SetupFixture.ps1"
. "$PSScriptRoot\SetupDriver.ps1"
$offer = 'Copy for my Steam Deck'; $stick = "$root\stick " + [char]0xFC; $at = "$stick\GMODHearts-for-my-Steam-Deck"
try {
    New-Pc; $env:GMODHEARTS_WINDOW_AT = '-6000,0'; [void][IO.Directory]::CreateDirectory($stick); $env:GMODSORA_STICKS = $stick
    Copy-Item "$repo\tools\DeckCopy.ps1" "$pl\tools"; Copy-Item "$repo\tools\deck" "$pl\tools" -Recurse
    foreach ($n in 'a', 'b') { [IO.File]::WriteAllBytes("$(New-Item -ItemType Directory -Force "$pl\addon\kh2sora\maps")\$n.bsp", (New-Object byte[] 150MB)) }

    [void](Open-Window); [void](See 'my Sora!' 20); Check 'no Sora yet: no copy is offered' ((Get-Commands) -match 'Make my Sora' -and (Get-Commands) -notmatch 'Steam Deck') (Get-Commands)
    Press 'Make my Sora!'; Check 'after Setup: a copy is offered' ((See 'Sora is ready!' 90) -and (Get-Commands) -eq "Start Garry's Mod, Show the work folder, $offer, Close") (Get-Commands)
    Press $offer; Check 'it says what it does, for whom, and that it is not to be shared' ((See 'your own Steam Deck') -and (Get-Words) -match 'do not share' -and (Get-Words) -match 'double-click' -and (Get-Words) -notmatch 'update first') (Get-Words)
    Check 'the sticks, another place, back (UI Automation drops the _ of a name)' ((Get-Commands) -match ('^' + [regex]::Escape($stick.Replace('_', '')) + ' \([\d.,]+ GB free\), Another place\.\.\., Look again, Back$')) (Get-Commands)
    Press 'Back'; Check 'Back: the page of before' ((See 'Sora is ready!') -and (Get-Commands) -eq "Start Garry's Mod, Show the work folder, $offer, Close") (Get-Commands)
    Press $offer; [void](See 'your own Steam Deck'); Press "$($stick.Substring(0, 12))*"; $seen = See '\d+ of \d+ files' 30
    Check 'the copy: how far it is, then ready, and what comes next' ($seen -and (See 'The copy is ready' 60) -and (Get-Words) -match 'safely' -and (Get-Words) -match 'Desktop Mode' -and (Test-Path -LiteralPath "$at\copy-to-deck.sh") -and (Get-Commands) -eq 'Show the copy, Back, Close' -and (Get-Words) -match 'Without the controller file') "$seen`n$(Get-Words)"
    Put "$gmod\garrysmod\lua\bin\gmcl_kh2pad_win64.dll" 'kh2pad 3 SDL 2.30.9 '; Press 'Back'; [void](See 'Sora is ready!'); Press $offer; [void](See 'your own Steam Deck'); Press "$($stick.Substring(0, 12))*"
    Check 'the controller file goes along: the page says so, and what it is for' ((See 'The copy is ready' 90) -and (Get-Words) -match 'With the controller file' -and (Get-Words) -match 'Proton') (Get-Words)
    Press 'Back'; [void](See 'Sora is ready!'); $good = Get-Tree $stick
    Press $offer; [void](See 'your own Steam Deck'); Press "$($stick.Substring(0, 12))*"; [void](See '\d+ of \d+ files' 30); Press 'Stop'
    Check 'Stop: it stops, the copy of before is still there' ((See 'copy was stopped' 20) -and (Get-Tree $stick) -eq $good -and (Get-Commands) -eq 'Choose again, Back, Close') (Get-Words)
    Press 'Choose again'; [void](See 'your own Steam Deck'); Press "$($stick.Substring(0, 12))*"; [void](See '\d+ of \d+ files' 30); Close-It; [void](End-It)
    Check 'the window is closed in the middle: the half copy goes too' ([bool](Wait-For { -not @(Get-Left).Count } 20) -and (Get-Tree $stick) -eq $good) (Get-Tree $stick)

    [void](Open-Window); [void](See 'my Sora!' 20); Check 'the next time: offered at once' ((Get-Commands) -match "$offer$") (Get-Commands)
    Put "$at\holiday.jpg"; Press $offer; Check 'on the update page it says which Sora is copied' (See 'This copies the Sora you have now\. For the new version, update first\.') (Get-Words); Press "$($stick.Substring(0, 12))*"
    Check 'it cannot be made: why, without words of the console' ((See 'could not be made' 20) -and (Get-Words) -match 'holiday\.jpg' -and (Get-Words) -notmatch 'Setup\.cmd') (Get-Words)
    $env:GMODSORA_STICKS = $null; Press 'Back'; Check 'Back: the page of the start' ((See 'Update my Sora!') -and (See ([regex]::Escape($gmod)))) (Get-Words); Close-It; Check 'closed' (End-It)
    Check 'no mistake in the window' ($said -notmatch 'ERROR') $said
    $env:GMODSORA_STICKS = "$root\nothing"; [void](Open-Window); [void](See 'my Sora!' 20); Press $offer; Check 'no stick is in: it asks for one' ((See 'Put in a USB stick') -and (Get-Commands) -eq 'Another place..., Look again, Back') (Get-Commands); Close-It; [void](End-It)
} finally { $env:GMODSORA_STICKS = $null; Get-Left | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Remove-Pc }
if ($fail) { Write-Host "$fail failed"; exit 1 } else { Write-Host 'all passed'; exit 0 }
