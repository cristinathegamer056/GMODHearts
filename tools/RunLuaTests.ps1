# Run every tests\test_*.lua with LuaJIT (offline, no GMod). One PASS/FAIL line per test; exit 1 on any failure.
# A test may print a "WARN ..." line (no failure): all of them are repeated just above RESULT.
#   RunLuaTests.ps1 [-Filter <name-glob>]     e.g. -Filter test_clock*
# LuaJIT: tools\luajit\bin in this worktree, else the main repo's (build it with tools\Get-LuaJit.ps1).
param([string]$Filter = 'test_*.lua')
. "$PSScriptRoot\Common.ps1"
$lj = $null
foreach ($d in @((Join-Path $Repo 'tools\luajit\bin'), (Join-Path $Root 'tools\luajit\bin'))) {
    if (Test-Path (Join-Path $d 'luajit.exe')) { $lj = Join-Path $d 'luajit.exe'; break }
}
if (-not $lj) { Write-Output 'FAIL: luajit.exe not found; run tools\Get-LuaJit.ps1'; exit 1 }
$files = @(Get-ChildItem (Join-Path $Repo 'tests') -Filter $Filter -File | Sort-Object Name)
if ($files.Count -eq 0) { Write-Output "FAIL: no tests match $Filter"; exit 1 }
Push-Location $Repo
$bad = 0
$warn = @()
try {
    foreach ($f in $files) {
        $out = & $lj 'tests\lib\run_one.lua' ("tests/" + $f.Name) 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { $bad++ }
        $out | ForEach-Object { Write-Output $_ }
        $warn += @($out | Where-Object { $_ -clike 'WARN *' })
    }
} finally { Pop-Location }
$warn | ForEach-Object { Write-Output $_ }
if ($bad -gt 0) { Write-Output "RESULT: FAIL ($bad of $($files.Count) test files failed)"; exit 1 }
Write-Output "RESULT: PASS ($($files.Count) test files)"
exit 0
