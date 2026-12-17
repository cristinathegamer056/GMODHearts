# Lint-LuaGlobals.ps1 [-Path <repo>]
# Fails (exit 1) when addon Lua reads or writes a global name that is not in tools\lua_globals.txt. LuaJIT's bytecode
# listing (luajit -bl) shows every global access (GGET / GSET), so this catches a local used before its "local" line
# (weapons T7: `cupN` read in a closure declared above `local cupN`, always nil) and typos of locals.
# Called by Lint-NoGameFiles.ps1. Exit 2 = tool error (no LuaJIT, unreadable allowlist).
param([string]$Path = (Join-Path $PSScriptRoot '..'))
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Common.ps1"

$lj = $null
foreach ($d in @((Join-Path $Repo 'tools\luajit\bin'), (Join-Path $Root 'tools\luajit\bin'))) {
    if (Test-Path (Join-Path $d 'luajit.exe')) { $lj = $d; break }
}
if (-not $lj) { Write-Host 'LUA GLOBALS ERROR: luajit.exe not found (tools\Get-LuaJit.ps1)'; exit 2 }
$listFile = Join-Path $PSScriptRoot 'lua_globals.txt'
if (-not (Test-Path $listFile)) { Write-Host "LUA GLOBALS ERROR: no $listFile"; exit 2 }
$allowed = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
foreach ($line in Get-Content $listFile) {
    $t = ($line -replace '#.*$', '').Trim()
    if ($t) { foreach ($n in ($t -split '\s+')) { [void]$allowed.Add($n) } }
}

$root = (Resolve-Path -LiteralPath $Path).Path
$files = @(Get-ChildItem -LiteralPath (Join-Path $root 'addon') -Recurse -File -Filter *.lua)
if ($files.Count -eq 0) { Write-Host 'LUA GLOBALS ERROR: no addon Lua found'; exit 2 }
$bad = New-Object System.Collections.Generic.List[string]
Push-Location $lj   # luajit -bl needs its jit\*.lua modules next to it
try {
    foreach ($f in $files) {
        $out = & .\luajit.exe -bl $f.FullName 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { $bad.Add("$($f.Name): does not compile: $($out | Select-Object -First 1)"); continue }
        $seen = @{}
        foreach ($l in $out) {
            if ($l -match '\b(GGET|GSET)\b.*;\s*"([^"]+)"') {
                $op, $name = $Matches[1], $Matches[2]
                if (-not $allowed.Contains($name) -and -not $seen.ContainsKey("$op $name")) {
                    $seen["$op $name"] = $true
                    $bad.Add("$($f.FullName.Substring($root.Length + 1)): $op $name")
                }
            }
        }
    }
} finally { Pop-Location }
if ($bad.Count -gt 0) {
    Write-Host "LUA GLOBALS FAIL: $($bad.Count) global access(es) not in tools\lua_globals.txt (a local used before its declaration? a typo? a new GMod name -> add it):"
    $bad | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "LUA GLOBALS OK: $($files.Count) files"
exit 0
