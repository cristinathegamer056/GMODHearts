# Setup's window (tools\SetupWindow.ps1) from outside, as a screen reader uses it (UI Automation); dot-sourced. Open-Window starts it off the screen ($env:GMODHEARTS_WINDOW_AT) and
# keeps $p (its process) and $win (the window); See waits for words, Press presses a command, End-It waits for its end ($said = what it said).
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [Windows.Automation.AutomationElement]; $all = [Windows.Automation.Condition]::TrueCondition
function Wait-For([scriptblock]$What, [double]$Seconds = 20, [int]$Every = 100) { $end = [DateTime]::UtcNow.AddSeconds($Seconds); while ([DateTime]::UtcNow -lt $end) { $x = & $What; if ($x) { return $x }; Start-Sleep -Milliseconds $Every }; return $null }
function Find-Window { $c = New-Object Windows.Automation.PropertyCondition ($AE::ProcessIdProperty), $p.Id; try { return ($AE::RootElement.FindAll('Children', $c) | Where-Object { $_.Current.Name -like 'GMODHearts*' -and $_.Current.FrameworkId -eq 'WPF' } | Select-Object -First 1) } catch { return $null } }   # (any window of this PC that closes meanwhile breaks the look: whoever asks looks again)
function Open-Window([string]$More = '', [string]$Tools = "$pl\tools") {
    $i = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -STA -ExecutionPolicy Bypass -File `"$Tools\SetupWindow.ps1`" $More"
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
    $script:p = [Diagnostics.Process]::Start($i); $script:out = $p.StandardOutput.ReadToEndAsync()
    $script:win = Wait-For { Find-Window } 40
    return [bool]$win
}
# (on a busy PC the window can be found before its inside is: that find stays empty for good, so it is looked up again)
function Get-All {
    $x = @(try { $win.FindAll('Descendants', $all) | ForEach-Object { $_ } } catch {})
    if (-not $x.Count -and -not $p.HasExited) { try { $f = Find-Window; if ($f) { $script:win = $f; $x = @($f.FindAll('Descendants', $all) | ForEach-Object { $_ }) } } catch {} }
    return $x
}
function Get-Words { return (@(Get-All | ForEach-Object { try { $_.Current.Name } catch {} }) -join "`n") }
function See([string]$Rx, [double]$Seconds = 8) { return [bool](Wait-For { (Get-Words) -match $Rx } $Seconds) }
function Get-Button([string]$Name) { return (Get-All | Where-Object { try { $_.Current.ControlType.ProgrammaticName -match 'Button|CheckBox' -and $_.Current.Name -like $Name } catch { $false } } | Select-Object -First 1) }
function Get-Commands { return (@(Get-All | Where-Object { try { $_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' -and $_.Current.Name -ne 'Menu sounds' -and $_.Current.AutomationId -like 'cmd*' } catch { $false } } | ForEach-Object { $_.Current.Name }) -join ', ') }
function Press([string]$Name) {
    $b = Wait-For { Get-Button $Name } 6; if (-not $b) { Write-Host "  (no button $Name; there: $(Get-Commands))"; return }
    $k = @($b.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName }); if ($k -match 'Invoke') { $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() } else { $b.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle() }
}
function Close-It { $win.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close() }
function End-It { if (-not $p.WaitForExit(6000)) { $p.Kill(); $p.WaitForExit(); $script:said = ''; return $false }; $script:said = $out.Result; return $true }
function Get-Percent { if ((Get-Words) -match 'About (\d+) %') { return [int]$Matches[1] }; return -1 }
