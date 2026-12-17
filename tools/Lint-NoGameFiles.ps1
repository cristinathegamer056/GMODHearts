# Lint-NoGameFiles.ps1 -Path <dir>
# Exits 0 if the tree has no game-like files, 1 (and lists offenders) otherwise.
# Keep the patterns in sync with .gitignore.
param([Parameter(Mandatory = $true)][string]$Path)
$ErrorActionPreference = 'Stop'

$badExt = '.mdlx','.mset','.bar','.scd','.bin','.wav','.ogg','.mp3','.mdl','.vvd','.vtx','.phy','.vtf','.smd','.dmx','.iso','.seb','.wd','.vsb','.vag','.irx','.fm','.idx','.img','.p2s','.ps2','.mcd','.elf','.pnach'
$badDirs = 'addon/kh2sora/models','addon/kh2sora/materials','addon/kh2sora/sound','addon/kh2sora/data_static','addon/kh2sora/lua/kh2sora/gen','build'

# Allowlist (project decision): non-KH2 fixtures only. Each entry is a path relative to -Path (forward slashes)
# and MUST carry a reason. Empty for now.
$allow = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
# $allow['tests/fixtures/tiny.bin'] = 'hand-made 4-byte test fixture, not KH2-derived'
foreach ($k in $allow.Keys) {
    if ([string]::IsNullOrWhiteSpace($allow[$k])) { Write-Host "LINT CONFIG ERROR: allowlist entry '$k' has no reason"; exit 2 }
}

$root = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\','/')
$offenders = New-Object System.Collections.Generic.List[string]

# Inside a git repo: lint what git would commit (tracked + untracked-but-not-ignored), so ignored
# work areas (games/, build/, wt/) never trip it. Otherwise walk the filesystem.
$inGit = $false
try { $inGit = ((& git -C $root rev-parse --is-inside-work-tree 2>$null) -eq 'true') } catch { $inGit = $false }
if ($inGit) {
    $oldEnc = [Console]::OutputEncoding
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    try { $raw = (& git -C $root -c core.quotepath=off ls-files -z -co --exclude-standard) -join ''; $lsCode = $LASTEXITCODE }
    finally { [Console]::OutputEncoding = $oldEnc }
    # fail closed: an empty list from a failed git must not pass as "no game-like files"
    if ($lsCode -ne 0) { Write-Host 'LINT ERROR: git ls-files failed'; exit 2 }
    $rels = $raw.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and [IO.File]::Exists((Join-Path $root $_)) }
} else {
    $rels = Get-ChildItem -LiteralPath $root -Recurse -Force -File | ForEach-Object { $_.FullName.Substring($root.Length + 1) }
}
foreach ($rel in $rels) {
    $rel = $rel.Replace('\', '/')
    if ($rel -eq '.git' -or $rel.StartsWith('.git/')) { continue }
    if ($allow.ContainsKey($rel)) { continue }
    $low = $rel.ToLowerInvariant()
    $hit = $badExt -contains [IO.Path]::GetExtension($low)
    foreach ($d in $badDirs) { if ($low.StartsWith($d + '/')) { $hit = $true } }
    if ($hit) { $offenders.Add($rel) }
}
if ($offenders.Count -gt 0) {
    Write-Host "LINT FAIL: $($offenders.Count) game-like file(s):"
    $offenders | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host 'LINT OK: no game-like files'
# weapons T7 round 2: addon Lua may only touch allowlisted globals (catches a local read before its declaration)
if (Test-Path (Join-Path $root 'addon')) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Lint-LuaGlobals.ps1') -Path $root
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
exit 0
