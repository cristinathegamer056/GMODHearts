# Plain test: exits 0 on pass, 1 on fail. Run: powershell -File tools/tests/Lint-NoGameFiles.Tests.ps1
$ErrorActionPreference = 'Stop'
$lint = Join-Path $PSScriptRoot '..\Lint-NoGameFiles.ps1'
$fail = 0
function Check($name, $ok) { if ($ok) { Write-Host "PASS: $name" } else { Write-Host "FAIL: $name"; $script:fail++ } }
function Run-Lint($dir) {
    if (-not (Test-Path $lint)) { return @{ Code = 99; Out = 'lint script missing' } }
    $ErrorActionPreference = 'Continue' # a native stderr line (git fatal) must not abort the test
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $lint -Path $dir 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}
$root = Join-Path ([IO.Path]::GetTempPath()) ('lintt_' + [guid]::NewGuid().ToString('N'))
try {
    $bad = Join-Path $root 'bad'; $good = Join-Path $root 'good'
    New-Item -ItemType Directory -Force "$bad\addon\kh2sora\models" | Out-Null
    New-Item -ItemType Directory -Force $good | Out-Null
    Set-Content "$bad\a.wav" 'x'; Set-Content "$bad\addon\kh2sora\models\x.txt" 'x'
    Set-Content "$good\a.lua" 'print(1)'
    $r = Run-Lint $bad
    Check 'dirty tree exits 1' ($r.Code -eq 1)
    Check 'reports a.wav' ($r.Out -match 'a\.wav')
    Check 'reports models/x.txt' ($r.Out -match 'models[\/]x\.txt')
    $r = Run-Lint $good
    Check 'clean tree exits 0' ($r.Code -eq 0)
    $ps2 = Join-Path $root 'ps2dirty'
    New-Item -ItemType Directory -Force $ps2 | Out-Null
    Set-Content "$ps2\b.vsb" 'x'
    $r = Run-Lint $ps2
    Check 'PS2 type b.vsb -> exit 1' ($r.Code -eq 1 -and $r.Out -match 'b\.vsb')
    # git repo: ignored dirs are skipped; untracked-not-ignored offenders are caught
    $g = Join-Path $root 'gitrepo'
    New-Item -ItemType Directory -Force "$g\games" | Out-Null
    Set-Content "$g\.gitignore" "games/"; Set-Content "$g\a.lua" 'x'; Set-Content "$g\games\x.wav" 'x'
    & git -C $g init -q 2>$null
    $r = Run-Lint $g
    Check 'git repo: ignored games/x.wav -> exit 0' ($r.Code -eq 0)
    Set-Content "$g\b.vtf" 'x'
    $r = Run-Lint $g
    Check 'git repo: untracked non-ignored b.vtf -> exit 1' ($r.Code -eq 1 -and $r.Out -match 'b\.vtf' -and $r.Out -notmatch 'x\.wav')
    # non-ASCII offender names must not be dropped (ASCII-only source: build names from char codes)
    $u = Join-Path $root 'uni'
    New-Item -ItemType Directory -Force $u | Out-Null
    & git -C $u init -q 2>$null
    $nm = ([string][char]0xFC) + 'n' + ([string][char]0xEF) + '.vtf'
    Set-Content (Join-Path $u $nm) 'x'
    $r = Run-Lint $u
    Check 'git repo: non-ASCII offender -> exit 1' ($r.Code -eq 1)
    # git ls-files failing (a corrupt index) must fail closed with exit 2, not pass as an empty tree
    $c = Join-Path $root 'corrupt'
    New-Item -ItemType Directory -Force $c | Out-Null
    & git -C $c init -q 2>$null
    Set-Content (Join-Path $c 'a.vtf') 'x'
    [IO.File]::WriteAllText((Join-Path $c '.git\index'), 'not an index')
    $r = Run-Lint $c
    Check 'git ls-files failure -> exit 2 (fails closed)' ($r.Code -eq 2 -and $r.Out -match 'git ls-files failed')
} finally { Remove-Item -Recurse -Force $root -ErrorAction SilentlyContinue }
if ($fail -gt 0) { exit 1 } else { exit 0 }
