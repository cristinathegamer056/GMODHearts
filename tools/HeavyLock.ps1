# One heavy job at a time (KH2 build, bake, GMod compile, building a game copy). Lock: locks\heavy.lock
#   HeavyLock.ps1 -Take -Owner <name> [-WaitSeconds 600]   exit 0 = taken, 1 = busy (after waiting) or HOLD set
#   HeavyLock.ps1 -Release -Owner <name>
#   HeavyLock.ps1 -Check -Owner <name>                      exit 0 = <name> holds it now and no HOLD: for a job that runs under its caller's lock (-HeldBy)
#   HeavyLock.ps1                                           show status
# A lock older than 45 minutes is treated as stale and taken over (logged).
param([switch]$Take, [switch]$Release, [switch]$Check, [string]$Owner = '', [int]$WaitSeconds = 600)
. "$PSScriptRoot\Common.ps1"
New-Item -ItemType Directory -Force $LockDir | Out-Null
$lock = Join-Path $LockDir 'heavy.lock'

function Read-Lock { if (Test-Path -LiteralPath $lock) { return (Get-Content -LiteralPath $lock -Raw).Trim() } else { return $null } }

if ($Take) {
    if (-not $Owner) { throw '-Owner required' }
    $deadline = (Get-Date).AddSeconds($WaitSeconds)
    while ($true) {
        if (Test-Hold) { Write-Output "HOLD file set ($HoldFile): no heavy jobs now"; exit 1 }
        try {
            $fs = [IO.File]::Open($lock, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
            $w = New-Object IO.StreamWriter($fs)
            $w.Write("$Owner $(Get-Date -Format o)")
            $w.Close()
            Write-Output "lock taken by $Owner"
            exit 0
        } catch [IO.IOException] {
            $cur = Read-Lock
            $age = (Get-Date) - (Get-Item -LiteralPath $lock).LastWriteTime
            if ($age.TotalMinutes -gt 45) {
                Write-Output "stale lock ($cur, $([int]$age.TotalMinutes) min): taking over"
                Remove-Item -LiteralPath $lock -Force
                continue
            }
            if ((Get-Date) -ge $deadline) { Write-Output "busy: $cur"; exit 1 }
            Start-Sleep -Seconds 5
        }
    }
} elseif ($Check) {
    $cur = Read-Lock
    if (Test-Hold) { Write-Output "HOLD file set ($HoldFile): no heavy jobs now"; exit 1 }
    if (-not $Owner -or $null -eq $cur -or -not $cur.StartsWith("$Owner ")) { Write-Output "not held by '$Owner': $cur"; exit 1 }
    Write-Output "held by $Owner"; exit 0
} elseif ($Release) {
    $cur = Read-Lock
    if ($null -eq $cur) { Write-Output 'not locked'; exit 0 }
    if ($Owner -and -not $cur.StartsWith("$Owner ")) { Write-Output "not yours: $cur"; exit 1 }
    Remove-Item -LiteralPath $lock -Force
    Write-Output "released ($cur)"
} else {
    $cur = Read-Lock
    if ($cur) { Write-Output "heavy lock: $cur" } else { Write-Output 'heavy lock: free' }
    if (Test-Hold) { Write-Output "HOLD: set ($((Get-Content -LiteralPath $HoldFile -Raw).Trim()))" } else { Write-Output 'HOLD: off' }
}
