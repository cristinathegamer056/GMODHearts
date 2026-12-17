# "Same as PC" check (PS2 plan Task 7; dev tool, LOCAL; no output hashes are pinned in git).
#   Compare-KH2Builds.ps1 <build A> <build B>      e.g. build\kh2 build\kh2-ps2
# Byte-compares the files GMod uses that must not depend on the KH2 source: out\*.bin, skel.txt, params\*.json.
# The file set is the union of both sides; a file on one side only is MISSING. Sounds and build-info.txt are not compared.
# Prints one line per file: SAME / DIFF / MISSING <rel>  (MISSING says which side lacks it), then a summary.
# Exit: 0 every file SAME, 1 any DIFF or MISSING, 2 a build folder does not exist.
param([Parameter(Mandatory = $true, Position = 0)][string]$A, [Parameter(Mandatory = $true, Position = 1)][string]$B)
$ErrorActionPreference = 'Stop'

foreach ($d in @($A, $B)) {
    if (-not (Test-Path -LiteralPath $d -PathType Container)) { Write-Output "Compare-KH2Builds: no build folder $d"; exit 2 }
}
$A = (Resolve-Path -LiteralPath $A).Path.TrimEnd('\')
$B = (Resolve-Path -LiteralPath $B).Path.TrimEnd('\')

function Get-Compared([string]$Root) {
    $rels = @()
    foreach ($g in @(@('out', '*.bin'), @('params', '*.json'))) {
        $dir = Join-Path $Root $g[0]
        if (Test-Path -LiteralPath $dir -PathType Container) {
            $rels += @(Get-ChildItem -LiteralPath $dir -File -Filter $g[1] | ForEach-Object { "$($g[0])\$($_.Name)" })
        }
    }
    if (Test-Path -LiteralPath (Join-Path $Root 'skel.txt') -PathType Leaf) { $rels += 'skel.txt' }
    return $rels
}

function Get-Sha([string]$P) { return (Get-FileHash -Algorithm SHA256 -LiteralPath $P).Hash }

$ra = @(Get-Compared $A); $rb = @(Get-Compared $B)
$all = @($ra + $rb + @('skel.txt') | Sort-Object -Unique)   # skel.txt is always expected
$n = @{ SAME = 0; DIFF = 0; MISSING = 0 }
foreach ($rel in $all) {
    $pa = Join-Path $A $rel; $pb = Join-Path $B $rel
    $ia = Test-Path -LiteralPath $pa -PathType Leaf; $ib = Test-Path -LiteralPath $pb -PathType Leaf
    if (-not ($ia -and $ib)) {
        $side = if (-not $ia -and -not $ib) { 'both' } elseif (-not $ia) { $A } else { $B }
        Write-Output ("MISSING  {0}  (not in {1})" -f $rel, $side); $n.MISSING++; continue
    }
    $fa = Get-Item -LiteralPath $pa; $fb = Get-Item -LiteralPath $pb
    if ($fa.Length -eq $fb.Length -and (Get-Sha $pa) -eq (Get-Sha $pb)) { Write-Output ("SAME     {0}" -f $rel); $n.SAME++ }
    else { Write-Output ("DIFF     {0}  ({1} vs {2} bytes)" -f $rel, $fa.Length, $fb.Length); $n.DIFF++ }
}
Write-Output ("Compare-KH2Builds: {0} SAME, {1} DIFF, {2} MISSING ({3} vs {4})" -f $n.SAME, $n.DIFF, $n.MISSING, $A, $B)
if ($n.DIFF -or $n.MISSING) { exit 1 }
exit 0
