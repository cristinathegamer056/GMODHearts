# Plain test: exits 0 on pass, 1 on fail. Run: powershell -NoProfile -ExecutionPolicy Bypass -File tools/tests/Compare-KH2Builds.Tests.ps1
# Builds two made-up build trees in %TEMP% (no KH2 data) and runs tools\Compare-KH2Builds.ps1 on them.
$ErrorActionPreference = 'Stop'
$fail = 0
function Check($name, $ok) { if ($ok) { Write-Host "PASS: $name" } else { Write-Host "FAIL: $name"; $script:fail++ } }

$tool = Join-Path $PSScriptRoot '..\Compare-KH2Builds.ps1'
if (-not (Test-Path $tool)) { Write-Host 'FAIL: tools/Compare-KH2Builds.ps1 missing'; exit 1 }

function New-Tree([string]$D) {
    New-Item -ItemType Directory -Force "$D\out", "$D\params", "$D\sounds\voice" | Out-Null
    foreach ($b in 'sora_model', 'sora_pose', 'sora_motion', 'sora_hits') { [IO.File]::WriteAllBytes("$D\out\$b.bin", [byte[]](1, 2, 3)) }
    [IO.File]::WriteAllText("$D\skel.txt", "# P_EX100: 1 bones`r`n  0 -1 root`r`n")
    foreach ($p in 'x', 'y') { [IO.File]::WriteAllText("$D\params\$p.json", '{"a": 1}') }
    [IO.File]::WriteAllText("$D\build-info.txt", "built: $([guid]::NewGuid())")   # not compared
    [IO.File]::WriteAllBytes("$D\sounds\voice\a.wav", [byte[]](9, [byte](Get-Random -Maximum 255)))   # not compared
}
function Invoke-Cmp([string]$A, [string]$B) {
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $tool $A $B 2>&1 | Out-String
    return @{ rc = $LASTEXITCODE; out = $o }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('cmpkh2_' + [guid]::NewGuid().ToString('N'))
try {
    New-Tree "$tmp\a"; New-Tree "$tmp\b"
    $r = Invoke-Cmp "$tmp\a" "$tmp\b"
    Check 'equal trees: exit 0' ($r.rc -eq 0)
    Check 'equal trees: SAME lines for bins, skel, params' (($r.out -match 'SAME\s+out\\sora_model\.bin') -and ($r.out -match 'SAME\s+skel\.txt') -and ($r.out -match 'SAME\s+params\\x\.json'))
    Check 'equal trees: no DIFF/MISSING' ($r.out -notmatch '(?m)^(DIFF|MISSING)\s')
    Check 'equal trees: build-info / sounds not compared' ($r.out -notmatch 'build-info|a\.wav')

    [IO.File]::WriteAllText("$tmp\b\params\x.json", '{"a": 2}')
    $r = Invoke-Cmp "$tmp\a" "$tmp\b"
    Check 'one byte changed: exit 1' ($r.rc -eq 1)
    Check 'one byte changed: DIFF names params\x.json' ($r.out -match 'DIFF\s+params\\x\.json')
    Check 'one byte changed: y.json still SAME' ($r.out -match 'SAME\s+params\\y\.json')

    [IO.File]::WriteAllText("$tmp\b\params\x.json", '{"a": 1}')
    Remove-Item "$tmp\b\skel.txt"
    $r = Invoke-Cmp "$tmp\a" "$tmp\b"
    Check 'missing skel.txt: exit 1' ($r.rc -eq 1)
    Check 'missing skel.txt: MISSING skel.txt' ($r.out -match 'MISSING\s+skel\.txt')

    New-Tree "$tmp\b"
    [IO.File]::WriteAllText("$tmp\b\params\z.json", '{}')
    $r = Invoke-Cmp "$tmp\a" "$tmp\b"
    Check 'extra params on one side: exit 1, MISSING z.json' ($r.rc -eq 1 -and $r.out -match 'MISSING\s+params\\z\.json')

    $r = Invoke-Cmp "$tmp\a" "$tmp\nope"
    Check 'missing build folder: exit 2' ($r.rc -eq 2)
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail) { Write-Host "$fail FAILED"; exit 1 }
Write-Host 'ALL PASS'
exit 0
