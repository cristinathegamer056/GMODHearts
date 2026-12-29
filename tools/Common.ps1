# Shared paths + helpers for the GmodSora tools. Dot-source it: . "$PSScriptRoot\Common.ps1"
# Windows PowerShell 5.1 compatible. ASCII only.
$ErrorActionPreference = 'Stop'

$Repo      = [IO.Path]::GetFullPath("$PSScriptRoot\..") # this worktree's root (no Resolve-Path: a folder name may hold [ ])
# Where things are. The developer's PC has tools\dev-paths.json (private, never in a release): the work root, the real
# GMod install nothing may write to, the read-only references. A player's copy has none: it works in its own folder only.
function Test-DevCheckout { return (Test-Path -LiteralPath (Join-Path $Repo 'docs\RESUME.md')) }
$DevPathsFile = Join-Path $PSScriptRoot 'dev-paths.json'
$ReadOnlyPaths = @()
if (Test-Path -LiteralPath $DevPathsFile) {
    $devPaths = Get-Content -LiteralPath $DevPathsFile -Raw | ConvertFrom-Json
    $Root = $devPaths.root.Replace('/', '\')                # work root (main repo)
    $RealGmod = $devPaths.real_gmod.Replace('/', '\')       # the user's real install: READ-ONLY, never write
    $ProtectedPaths = @($devPaths.protected | ForEach-Object { $_.Replace('/', '\') })   # no tool may ever write into these
    $DefaultKH2 = $devPaths.kh2.Replace('/', '\')
    $ReadOnlyPaths = @($devPaths.read_only | ForEach-Object { $_.Replace('/', '\') })
    $DefaultKit = Join-Path $Root 'build\kit'
} elseif (Test-DevCheckout) {
    throw 'tools\dev-paths.json is missing in a developer checkout: refusing to run without the protected paths'
} else {
    $Root = $Repo; $RealGmod = ''; $ProtectedPaths = @(); $DefaultKH2 = ''
    $DefaultKit = Join-Path $Root 'kit'
}
$GmodSrc   = $RealGmod                              # source of copies (hardlinked, so it must be on the same volume)
$Games     = if ($env:GMODSORA_GAMES) { $env:GMODSORA_GAMES } else { Join-Path $Root 'games' }   # copies g1, g2, ...
$LockDir   = Join-Path $Root 'locks'               # the heavy lock's folder
# Tests point the lock at a temp folder with GMODSORA_LOCKS. Only a folder under %TEMP% is accepted, and it is said out
# loud: a stray value elsewhere would move the heavy lock silently and let two heavy jobs run at once.
if ($env:GMODSORA_LOCKS) {
    $lockOverride = [IO.Path]::GetFullPath($env:GMODSORA_LOCKS).TrimEnd('\')
    $tempRoots = @([IO.Path]::GetTempPath(), $env:TEMP) | Where-Object { $_ } |
        ForEach-Object { [IO.Path]::GetFullPath($_).TrimEnd('\') + '\' }
    if (@($tempRoots | Where-Object { ($lockOverride + '\').StartsWith($_, [StringComparison]::OrdinalIgnoreCase) -and ($lockOverride + '\') -ne $_ }).Count) {
        $LockDir = $lockOverride
        Write-Host "kh2sora: heavy lock folder from GMODSORA_LOCKS (tests): $LockDir"
    } else {
        Write-Warning "kh2sora: GMODSORA_LOCKS=$($env:GMODSORA_LOCKS) ignored (only a folder under %TEMP% is accepted); heavy lock stays in $LockDir"
    }
}
$HoldFile  = Join-Path $Root 'HOLD'                 # exists = no new heavy jobs or launches
$AddonName = 'kh2sora'

# --- what a copy holds (see our notes "Game copies") ---
# A hardlinked file IS the real file: a write through it changes the real install. So (project decision) only file types the
# game never writes are hardlinked: $HardlinkExt. Every other file is a real copy (~263 MB per copy). On top of that,
# the folders/files below are real even for those types (modules with updaters), and $CopyEmptyDirs start empty.
$HardlinkExt   = @('.vpk', '.dll', '.exe', '.bsp')
$CopyEmptyDirs = @('garrysmod\data', 'garrysmod\addons', 'garrysmod\cache', 'garrysmod\saves', 'garrysmod\download',
                   'garrysmod\screenshots', 'garrysmod\demos', 'garrysmod\dupes', 'garrysmod\videos', 'crashes')
$CopyRealDirs  = @('garrysmod\cfg', 'garrysmod\settings', 'garrysmod\lua\bin', 'garrysmod\maps\graphs',
                   'garrysmod\downloadlists', 'garrysmod\materials\vgui\logos', 'platform\cfg', 'platform\config')
# (garrysmod\materials\vgui\logos: the game rewrites spray.vtf/spray.vmt there at every start - found in Task 3.)
# Single files that are real copies (a module updater may rewrite them in place).
$CopyRealFiles = @('bin\win64\sm64.dll', 'bin\sm64.dll')

Add-Type -ErrorAction SilentlyContinue -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class GsLink {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool CreateHardLink(string newFile, string existingFile, IntPtr sa);
    [StructLayout(LayoutKind.Sequential)]
    public struct BHFI { public uint attr, ct1, ct2, at1, at2, wt1, wt2, vol, sizeHi, sizeLo, links, idxHi, idxLo; }
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFileInformationByHandle(SafeFileHandle h, out BHFI info);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr tmpl);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct FD { public uint attr, ct1, ct2, at1, at2, wt1, wt2, sizeHi, sizeLo, tag, res1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string alt; }
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr FindFirstFile(string name, out FD d);
    [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
    // a junction, symbolic link or mount point (a "name surrogate" tag); not a OneDrive placeholder, which is the file itself
    public static bool IsLink(string path) {
        FD d; IntPtr h = FindFirstFile(path, out d);
        if (h == new IntPtr(-1)) return false;
        FindClose(h);
        return (d.attr & 0x400) != 0 && (d.tag & 0x20000000) != 0;
    }
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint what);
    // the PC does not fall asleep while this thread works (its screen may); 0 = Windows refused
    public static uint Awake() { return SetThreadExecutionState(0x80000001); }
    public static int LinkCount(string path) {
        // access 0 (query only), share read/write/delete, OPEN_EXISTING, BACKUP_SEMANTICS (works on folders too)
        using (SafeFileHandle h = CreateFile(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(), path);
            BHFI i;
            if (!GetFileInformationByHandle(h, out i)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(), path);
            return (int)i.links;
        }
    }
}
'@

function Get-FullPath([string]$Path) {   # no backslash at the end, but D:\ keeps it ("D:" means the current folder on D:)
    $p = $Path -replace '/', '\'
    if ($p -match '^\s*[A-Za-z]:\s*$') { $p = $p.Trim() + '\' }
    $p = [IO.Path]::GetFullPath($p)
    if ($p -match '^[A-Za-z]:\\+$') { return $p.Substring(0, 3) }
    return $p.TrimEnd('\')
}

function Test-UnderPath([string]$Path, [string]$Parent) {
    $p = Get-FullPath $Path; $r = Get-FullPath $Parent
    return ($p -ieq $r) -or $p.StartsWith($r.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Assert-NotRealUserPath([string]$Path) {
    # Throws for any path in the real GMod install (or the user's workshop content). Call before every write/delete.
    foreach ($bad in $ProtectedPaths) {
        if (Test-UnderPath $Path $bad) { throw "Refusing to touch the user's real Garry's Mod files: $(Get-FullPath $Path)" }
    }
}

# '' when Setup / Convert-Sora -GMod may write into this Garry's Mod, else why not. A developer checkout takes only a games
# copy (games\g<N>): the developer's own install is never written by a test run. A player's copy takes any install.
function Get-GModRefusal([string]$GMod) {
    if ((Test-DevCheckout) -and -not ((Test-UnderPath $GMod $Games) -and (Split-Path $GMod -Leaf) -match '^g\d+$' -and (Split-Path (Get-FullPath $GMod)) -ieq (Get-FullPath $Games))) {
        return "-GMod in a dev checkout must be a games copy ($Games\g<N>), not $GMod"
    }
    foreach ($bad in $ProtectedPaths) { if (Test-UnderPath $GMod $bad) { return "$GMod is protected: never written" } }
    if (-not (Test-Path -LiteralPath (Join-Path $GMod 'garrysmod\gameinfo.txt') -PathType Leaf)) { return "Garry's Mod not found: no garrysmod\gameinfo.txt in $GMod" }
    return ''
}

# --- Setup / Build-KH2: links, deleting, and what proves that a folder is ours ---
function Test-IsLink([string]$Path) { return [GsLink]::IsLink((Get-FullPath $Path)) }

# Every file under $Dir; a link (junction, symbolic link) is never entered or returned: its path goes to -Links.
function Get-TreeFiles([string]$Dir, [Collections.ArrayList]$Links = $null) {
    $todo = New-Object 'System.Collections.Generic.Stack[string]'
    if ([IO.Directory]::Exists($Dir)) { if (Test-IsLink $Dir) { if ($null -ne $Links) { [void]$Links.Add($Dir) } } else { $todo.Push((Get-FullPath $Dir)) } }
    while ($todo.Count) {
        $d = $todo.Pop()
        foreach ($i in (New-Object IO.DirectoryInfo($d)).GetFileSystemInfos()) {
            if (($i.Attributes -band [IO.FileAttributes]::ReparsePoint) -and (Test-IsLink $i.FullName)) { if ($null -ne $Links) { [void]$Links.Add($i.FullName) } }
            elseif ($i -is [IO.DirectoryInfo]) { $todo.Push($i.FullName) }
            else { $i.FullName }
        }
    }
}
function Get-TreeLinks([string]$Dir) { $l = New-Object Collections.ArrayList; $null = @(Get-TreeFiles $Dir $l); return @($l) }

function Remove-OneFile([string]$Path) {   # also a read-only one
    if ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReadOnly) { [IO.File]::SetAttributes($Path, [IO.FileAttributes]::Normal) }
    [IO.File]::Delete($Path)
}
# Runs $PatientDo; when another program holds the file or folder (a virus scanner has just begun to read it), again: for about 8 seconds in all.
# Only for something that may simply be done again. (Long names: the block sees this function's variables)
$PatientWaits = 0.2, 0.5, 1, 2, 4   # s (ours)
function Invoke-Patient([scriptblock]$PatientDo) {
    foreach ($patientFor in $PatientWaits) {
        try { return (& $PatientDo) } catch {
            $patientWhy = $_.Exception.GetBaseException()
            # Windows' numbers: 5 no access, 32 in use, 33 locked
            if (($patientWhy -isnot [IO.IOException] -and $patientWhy -isnot [UnauthorizedAccessException]) -or (5, 32, 33) -notcontains ($patientWhy.HResult -band 0xFFFF)) { throw }
        }
        Start-Sleep -Milliseconds ($patientFor * 1000)
    }
    return (& $PatientDo)
}
# Deletes a folder that the caller has proven to be ours. A link in it is removed itself, never what it points to (PS 5.1's
# Remove-Item -Recurse does not promise that). The files that prove a build folder is ours go last, so a half-deleted
# folder is still known as ours.
function Remove-Tree([string]$Dir) {
    if (-not [IO.Directory]::Exists($Dir)) { return }
    if (Test-IsLink $Dir) { [IO.Directory]::Delete($Dir); return }
    foreach ($d in [IO.Directory]::GetDirectories($Dir)) { Remove-Tree $d }
    $last = @($BuildMark, 'build-info.txt')
    $files = [IO.Directory]::GetFiles($Dir)
    foreach ($f in @($files | Where-Object { $last -notcontains [IO.Path]::GetFileName($_) }) + @($files | Where-Object { $last -contains [IO.Path]::GetFileName($_) })) {
        if (Test-IsLink $f) { [IO.File]::Delete($f) } else { Remove-OneFile $f }
    }
    [IO.Directory]::Delete($Dir)
}

$BuildMark = 'gmodhearts-build.txt'   # in every folder Build-KH2 / Setup makes and may later replace
function Set-BuildMark([string]$Dir) { [IO.File]::WriteAllText((Join-Path $Dir $BuildMark), "Made by GMODHearts Setup, which may replace or delete this whole folder.`r`n") }
function Test-FirstLine([string]$File, [string]$Pattern) {
    if (-not [IO.File]::Exists($File)) { return $false }
    $r = New-Object IO.StreamReader($File)
    try { return ("$($r.ReadLine())" -match $Pattern) } finally { $r.Dispose() }
}
# '' when $Dir may be written / replaced: missing, empty, or ours; else why not. -Kind build: our mark, or Build-KH2's
# build-info.txt (builds from before the mark); -Kind work: builder\ps2\worksrc.py's source.txt or an older tree's done marks.
function Get-FolderRefusal([string]$Dir, [ValidateSet('build', 'work', 'mark')][string]$Kind) {
    if ([IO.File]::Exists($Dir)) { return "$Dir is a file, not a folder." }
    if (-not [IO.Directory]::Exists($Dir)) { if (Test-IsLink $Dir) { return "$Dir is a link to somewhere else." }; return '' }
    $links = @(Get-TreeLinks $Dir)
    if ($links.Count) { return "$($links[0]) is a link to somewhere else: nothing is written through links." }
    if (-not @([IO.Directory]::GetFileSystemEntries($Dir)).Count) { return '' }
    $ours = [IO.File]::Exists((Join-Path $Dir $BuildMark))
    if ($Kind -eq 'build') { $ours = $ours -or (Test-FirstLine (Join-Path $Dir 'build-info.txt') '^(source: (PC|PS2) |KH2 store: )') }
    if ($Kind -eq 'work') {
        $ours = (Test-FirstLine (Join-Path $Dir 'source.txt') '^source: (PC|PS2) ') -or [IO.File]::Exists((Join-Path $Dir 'done\_kh2pick')) -or [IO.File]::Exists((Join-Path $Dir 'done\_ps2unpack'))
    }
    if ($ours) { return '' }
    return "$Dir holds files that GMODHearts did not make. It is not touched."
}
function Get-BuildRefusal([string]$Out, [string]$Work) {
    foreach ($d in $Out, "$Out.old", "$Out.tmp") { $no = Get-FolderRefusal $d 'build'; if ($no) { return $no } }
    return Get-FolderRefusal $Work 'work'
}
# an error as text with its Windows number: the text is in the player's language, the number is not
function Get-ErrorText($Err) {
    $e = $Err.Exception.GetBaseException()
    return '{0} (0x{1:X8})' -f $e.Message, $e.HResult
}

function New-HardLink([string]$NewFile, [string]$Existing) {
    Assert-NotRealUserPath $NewFile
    if (-not [GsLink]::CreateHardLink($NewFile, $Existing, [IntPtr]::Zero)) {
        throw (New-Object ComponentModel.Win32Exception([Runtime.InteropServices.Marshal]::GetLastWin32Error(), "hardlink $NewFile -> $Existing"))
    }
}

function Get-LinkCount([string]$Path) { return [GsLink]::LinkCount((Get-FullPath $Path)) }

function Get-Rel([string]$Full, [string]$Base) { return $Full.Substring($Base.Length).TrimStart('\') }

function Test-RelUnder([string]$Rel, [string[]]$Dirs) {
    foreach ($d in $Dirs) { if ($Rel -ieq $d -or $Rel.StartsWith($d + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true } }
    return $false
}

function Test-RealCopy([string]$Rel) {
    # $true = the copy gets its own real file; $false = hardlink to the source install
    if (Test-RelUnder $Rel $CopyRealDirs) { return $true }
    if ($CopyRealFiles -contains $Rel) { return $true }
    return -not ($HardlinkExt -contains ([IO.Path]::GetExtension($Rel).ToLowerInvariant()))
}

function Copy-GmodTree([string]$Source, [string]$Dest) {
    # Builds $Dest (must not exist) from $Source: hardlinks for $HardlinkExt, real copies for everything else,
    # $CopyEmptyDirs created empty. Returns @{ Link = n; Copy = n; Skip = n; CopyBytes = n }.
    $src = Get-FullPath $Source; $dst = Get-FullPath $Dest
    Assert-NotRealUserPath $dst
    if ([IO.Path]::GetPathRoot($src) -ine [IO.Path]::GetPathRoot($dst)) { throw "hardlinks need $dst on the same volume as $src" }
    if (Test-Path -LiteralPath $dst) { throw "$dst exists" }
    [void][IO.Directory]::CreateDirectory($dst)
    $r = @{ Link = 0; Copy = 0; Skip = 0; CopyBytes = [long]0 }
    foreach ($d in [IO.Directory]::EnumerateDirectories($src, '*', [IO.SearchOption]::AllDirectories)) {
        $rel = Get-Rel $d $src
        if (Test-RelUnder $rel $CopyEmptyDirs) { continue }
        if ((Get-Item -LiteralPath $d -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "reparse point in the install: $d" }
        [void][IO.Directory]::CreateDirectory((Join-Path $dst $rel))
    }
    foreach ($f in [IO.Directory]::EnumerateFiles($src, '*', [IO.SearchOption]::AllDirectories)) {
        $rel = Get-Rel $f $src
        if (Test-RelUnder $rel $CopyEmptyDirs) { $r.Skip++; continue }
        $to = Join-Path $dst $rel
        Assert-NotRealUserPath $to
        if (Test-RealCopy $rel) { [IO.File]::Copy($f, $to, $false); $r.Copy++; $r.CopyBytes += (New-Object IO.FileInfo($to)).Length }
        else { New-HardLink $to $f; $r.Link++ }
    }
    foreach ($e in $CopyEmptyDirs) { [void][IO.Directory]::CreateDirectory((Join-Path $dst $e)) }
    return $r
}

function Get-BranchName {
    $b = (git -C $Repo rev-parse --abbrev-ref HEAD 2>$null)
    if (-not $b) { $b = 'main' }
    return ($b -replace '[^A-Za-z0-9_.-]', '_')
}

# N = 0 is the dedicated test server (pre-flip I2): games\srcds\server, a SteamCMD install of app 4020 (never the real
# GMod install). Its garrysmod\console.log, data\kh2sora\live.txt and live_run.txt sit where a copy's do, so
# Check.ps1 -N 0 and Send-Live.ps1 -N 0 work on it; it is started / stopped by Start-Srcds.ps1 / Stop-Srcds.ps1.
function Get-SrcdsRoot { return (Join-Path $Games 'srcds') }
function Get-SrcdsDir { return (Join-Path (Get-SrcdsRoot) 'server') }
function Get-SrcdsExe { return (Join-Path (Get-SrcdsDir) 'srcds_win64.exe') }
function Get-CopyDir([int]$N) { if ($N -eq 0) { return (Get-SrcdsDir) }; return (Join-Path $Games "g$N") }

# The dedicated test server's process, matched by its pid.txt (PID + start time) AND exe path (never by name).
function Get-SrcdsProcess {
    $pidFile = Join-Path (Get-SrcdsDir) 'pid.txt'
    if (-not (Test-Path $pidFile)) { return $null }
    $lines = @(Get-Content $pidFile | Where-Object { $_ -and $_.Trim() })
    if ($lines.Count -lt 2) { return $null }
    $id = [int]$lines[0].Trim()
    $want = [datetime]::Parse($lines[1].Trim(), $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if ($null -eq $p) { return $null }
    try { $got = $p.StartTime.ToUniversalTime() } catch { return $null }
    if ([math]::Abs(($got - $want).TotalSeconds) -gt 1) { return $null }
    $path = Get-ProcessPath $id
    if (-not $path) { return $null }
    if ((Get-FullPath $path) -ieq (Get-FullPath (Get-SrcdsExe))) { return $p }
    return $null
}

# Which exe of a copy is the game. The root gmod.exe of the 64-bit branch is a launcher that starts
# bin\win64\gmod.exe and exits, so the game process to track is bin\win64\gmod.exe (see Start-Copy.ps1).
function Get-CopyLauncher([int]$N) { return (Join-Path (Get-CopyDir $N) 'gmod.exe') }
function Get-CopyGameExe([int]$N) {
    $d = Get-CopyDir $N
    $e = Join-Path $d 'bin\win64\gmod.exe'
    if (-not (Test-Path $e)) { $w = Join-Path $d 'gmod_win64.exe'; if (Test-Path $w) { return $w } }   # newer installs have no bin\win64\gmod.exe
    return $e
}

function Get-ProcessPath([int]$Id) {
    $c = Get-CimInstance Win32_Process -Filter "ProcessId = $Id" -ErrorAction SilentlyContinue
    if ($c -and $c.ExecutablePath) { return $c.ExecutablePath }
    return $null
}

function Get-CopyProcess([int]$N) {
    # The copy's game process, matched by PID file AND exe path (never by name alone). 0 = the dedicated test server.
    if ($N -eq 0) { return (Get-SrcdsProcess) }
    $dir = Get-CopyDir $N
    $pidFile = Join-Path $dir 'pid.txt'
    if (-not (Test-Path $pidFile)) { return $null }
    # pid.txt = "<pid>" then "<process StartTime, UTC, round-trip>" (a reused PID has another start time)
    $lines = @(Get-Content $pidFile | Where-Object { $_ -and $_.Trim() })
    if ($lines.Count -lt 2) { return $null }
    $id = [int]$lines[0].Trim()
    $want = [datetime]::Parse($lines[1].Trim(), $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if ($null -eq $p) { return $null }
    try { $got = $p.StartTime.ToUniversalTime() } catch { return $null }
    if ([math]::Abs(($got - $want).TotalSeconds) -gt 1) { return $null }
    $path = Get-ProcessPath $id
    if (-not $path) { return $null }
    $path = Get-FullPath $path
    foreach ($exe in @((Get-CopyGameExe $N), (Get-CopyLauncher $N))) {
        if ($path -ieq (Get-FullPath $exe)) { return $p }
    }
    return $null
}

# Roots the safety-net scan checks: every protected path. GMODSORA_SCAN_ROOTS (';'-separated) replaces them, for the
# tests only (a fake "real" dir); it changes the scan, never Assert-NotRealUserPath.
$ScanRoots = if ($env:GMODSORA_SCAN_ROOTS) { @($env:GMODSORA_SCAN_ROOTS -split ';' | Where-Object { $_ }) } else { $ProtectedPaths }

# Files under the scan roots written after $Since (UTC): a write through a hardlink. Note: a Steam update of GMod or of
# a workshop item (workshop\content\4000) also shows up here.
function Get-RealInstallWrites([datetime]$Since, [string[]]$Roots = $ScanRoots) {
    $hits = @()
    foreach ($root in $Roots) {
        if (-not [IO.Directory]::Exists($root)) { continue }
        foreach ($f in [IO.Directory]::EnumerateFiles($root, '*', [IO.SearchOption]::AllDirectories)) {
            $t = [IO.File]::GetLastWriteTimeUtc($f)
            if ($t -gt $Since) { $hits += ('{0}  {1}' -f $t.ToString('o'), $f) }
        }
    }
    return $hits
}

# started.txt in a copy = the time since which the real install has NOT been scanned clean. Start-Copy writes it only
# after a clean scan (or -AcceptRealWrites); Stop-Copy scans against it. Returns the writes since then (@() if none).
function Get-UnscannedWrites([string]$CopyDir) {
    $st = Join-Path $CopyDir 'started.txt'
    if (-not (Test-Path $st)) { return @() }
    $txt = (Get-Content $st -Raw)
    if (-not $txt -or -not $txt.Trim()) { return @() }
    $since = [datetime]::Parse($txt.Trim(), $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    return @(Get-RealInstallWrites $since)
}

function Test-Hold { return (Test-Path -LiteralPath $HoldFile) }

function Invoke-Git {
    # git writes progress to stderr; under PS 5.1 + ErrorActionPreference=Stop that aborts the script.
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $out = & git @args 2>&1 | ForEach-Object { "$_" } } finally { $ErrorActionPreference = $old }
    $code = $LASTEXITCODE
    $out
    $global:LASTEXITCODE = $code
}

# --- mouse / focus (copies must leave the user's mouse and focus alone) ---
# Merge `cl_mouseenable <Value>` (default 0) into autoexec lines: drops older cl_mouseenable lines, keeps all others, ends with ours.
function Merge-MouseCfg([string[]]$Lines, [int]$Value = 0) {
    $keep = @($Lines | Where-Object { $_ -notmatch '^\s*cl_mouseenable' })
    $n = $keep.Count; while ($n -gt 0 -and -not $keep[$n - 1].Trim()) { $n-- }   # drop trailing blank lines
    $keep = if ($n -gt 0) { @($keep[0..($n - 1)]) } else { @() }
    return @($keep) + "cl_mouseenable $Value"
}
# Write it into the copy's garrysmod\cfg\autoexec.cfg (a real file in the copy; never the real install).
function Set-CopyMouse([int]$N, [int]$Value = 0) {
    $f = Join-Path (Get-CopyDir $N) 'garrysmod\cfg\autoexec.cfg'
    Assert-NotRealUserPath $f
    if ((Test-Path $f) -and (Get-LinkCount $f) -ne 1) { throw "$f is a hardlink: refusing to write it" }
    $old = if (Test-Path $f) { @(Get-Content -LiteralPath $f) } else { @() }
    $new = Merge-MouseCfg $old $Value
    if (($old -join "`n") -ne ($new -join "`n")) {
        Set-Content -LiteralPath $f -Value $new -Encoding ascii
        Write-Output "g${N}: cl_mouseenable $Value set in garrysmod\cfg\autoexec.cfg"
    }
}
function Set-CopyMouseOff([int]$N) { Set-CopyMouse $N 0 }

Add-Type -ErrorAction SilentlyContinue -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class GsFocus {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    delegate bool EnumProc(IntPtr h, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetClipCursor(out RECT r);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] public static extern bool ClipCursor(IntPtr r);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out PT p);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    public static bool Unclip() { return ClipCursor(IntPtr.Zero); }
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    public static uint Pid(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }
    // first visible titled top-level window of a process (0 = none yet)
    public static IntPtr FindMain(uint pid) {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr h, IntPtr p) {
            uint q; GetWindowThreadProcessId(h, out q);
            if (q == pid && IsWindowVisible(h) && GetWindowTextLength(h) > 0) { found = h; return false; }
            return true; }, IntPtr.Zero);
        return found;
    }
    // give focus back to h (only ever called with the user's previous window)
    public static bool Restore(IntPtr h) {
        IntPtr fg = GetForegroundWindow();
        uint a = GetCurrentThreadId();
        uint fgThread; uint dummy; fgThread = GetWindowThreadProcessId(fg, out dummy);
        bool att = fgThread != 0 && fgThread != a && AttachThreadInput(a, fgThread, true);
        bool ok = SetForegroundWindow(h);
        if (att) AttachThreadInput(a, fgThread, false);
        return ok;
    }
}
'@

# PIDs of every gmod.exe that runs from ANY game copy (exe path under $Games): such windows are never "the user's window".
# ---- map load state (g3crash, s8) ----
# A copy that is still loading a map crashed (shaderapidx9.dll +0xD79A, null vertex buffer, right after "Redownloading
# all lightmaps") when the next copy was launched during that load. The old -WaitReady returned at the server info
# "Map: <name>", i.e. at the START of the load. Get-LoadState reads a copy's console.log lines:
#   'none'    no "Map: <name>" line yet (menu, connecting)
#   'loading' the last "Map:" line has no "Redownloading all lightmaps" after it (the engine prints it at the end of
#             every client map load, SP / host / client)
#   'loaded'  it has
# The end line can be missing (7 of 1204 loads); a live file moving the player ("RESET reason=tp") also shows that the
# world is up (641 times after the end line, never before). Not "DCLK": drawn frames came BEFORE the end line in 6 loads.
$LoadEndRe = '^(Redownloading all lightmaps$|kh2sora: RESET reason=tp)'
function Get-LoadState([string[]]$Lines) {
    $state = 'none'
    foreach ($l in $Lines) {
        $t = "$l".Trim()
        if ($t -match '^Map: \S+$') { $state = 'loading' }
        elseif ($state -eq 'loading' -and $t -match $LoadEndRe) { $state = 'loaded' }
    }
    return $state
}
# The "Map:" / "Redownloading" lines of copy N's console.log (the game holds the file open: read it shared).
function Get-CopyLoadLines([int]$N) {
    $log = Join-Path (Get-CopyDir $N) 'garrysmod\console.log'
    if (-not (Test-Path -LiteralPath $log)) { return @() }
    try {
        $fs = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
        try { $text = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
    } catch { return @() }
    return @([regex]::Matches($text, '(?m)^[ \t]*(Map: \S+(?=[ \t]*\r?$)|Redownloading all lightmaps|kh2sora: RESET reason=tp)') | ForEach-Object { $_.Groups[1].Value })
}
function Get-CopyLoadState([int]$N) { return Get-LoadState (Get-CopyLoadLines $N) }

# ---- one map load at a time, over all copies and all helpers (locks\mapload.lock) ----
# A copy's map load can crash (shaderapidx9 +0xD79A, our notes) when another Source game creates its D3D device meanwhile:
# the new game tells every other one to free its buffers. So a start or a map change never overlaps another load.
#   A script that changes the map:   Invoke-MapLoad $AllCopies { <the line that sends the map change> }
#     waits for the lock, runs the block, waits until every named copy (host AND clients) has loaded again, gives it back.
#   Start-Copy.ps1 takes it by itself and gives it to the game it started: free once that copy has loaded or is gone.
# Lock file: "<pid> <process start, UTC> <kind> <copies 3,1,4>"; kind change = a script changes their map, launch = a
# Start-Copy is about to start the copy, start = the started game itself. A dead PID (or a reused one: other start time)
# frees it. mapload.queue: who waits, first come first served. Both files are only touched inside one mutex.
# After WaitSec nothing is started: a clear error instead (until s9 the launch went on after 90 s). What cannot end by
# itself does not block for ever: a copy that shows no end of its load (crash dialog, hang, or a load whose end line a
# buffer restore swallowed: 7 of 1204) is given up with a warning after $MapLoadMaxLoad s seen loading / $MapLoadMaxStart s
# after its start.
$MapLoadLock = Join-Path $LockDir 'mapload.lock'
$MapLoadQueue = Join-Path $LockDir 'mapload.queue'
$MapLoadMaxLoad = 120
$MapLoadMaxStart = 300   # a first -Workshop start takes 3-5 min
function Use-MapLoadMutex([scriptblock]$MlBlock) {
    $mlMutex = New-Object Threading.Mutex($false, ('kh2sora_' + ($MapLoadLock -replace '[\\/:]', '_').ToLower()))
    try {
        try { $mlGot = $mlMutex.WaitOne(60000) } catch [Threading.AbandonedMutexException] { $mlGot = $true }   # its holder died: ours now
        if (-not $mlGot) { throw 'the map-load lock''s mutex is not free after 60 s (a stuck PowerShell?)' }
        try { & $MlBlock } finally { $mlMutex.ReleaseMutex() }
    } finally { $mlMutex.Dispose() }
}
function Get-StartText([Diagnostics.Process]$P) { return $P.StartTime.ToUniversalTime().ToString('o') }
function Test-SameProcess([int]$Id, [string]$Start) {
    $p = Get-Process -Id $Id -ErrorAction SilentlyContinue
    if (-not $p) { return $false }
    try { return ((Get-StartText $p) -eq $Start) } catch { return $false }   # ended just now
}
# (the functions with "Raw" run inside the mutex)
function Read-MapLoadRaw {   # $null = free: no file, rubbish, owner dead, or a started copy that has loaded
    if (-not (Test-Path -LiteralPath $MapLoadLock)) { return $null }
    $t = $null
    foreach ($try in 1..5) { try { $t = [IO.File]::ReadAllText($MapLoadLock); break } catch { Start-Sleep -Milliseconds 20 } }
    if ($null -eq $t) { return @{ Id = 0; Start = ''; Kind = 'unreadable'; Copies = @() } }   # held open by something: busy
    if ($t -notmatch '^(\d+) (\S+) (launch|start|change) ([\d,]+)\s*$') { return $null }
    $l = @{ Id = [int]$Matches[1]; Start = $Matches[2]; Kind = $Matches[3]; Copies = @($Matches[4] -split ',' | Where-Object { $_ } | ForEach-Object { [int]$_ }) }
    if (-not (Test-SameProcess $l.Id $l.Start)) { return $null }
    if ($l.Kind -eq 'start' -and (Get-CopyLoadState $l.Copies[0]) -eq 'loaded') { return $null }
    return $l
}
function Write-MapLoadRaw([Diagnostics.Process]$Owner, [string]$Kind, [int[]]$Copies) {
    New-Item -ItemType Directory -Force $LockDir | Out-Null
    $t = "$($Owner.Id) $(Get-StartText $Owner) $Kind $($Copies -join ',')"
    foreach ($try in 1..20) { try { [IO.File]::WriteAllText($MapLoadLock, $t); return } catch { if ($try -eq 20) { throw } ; Start-Sleep -Milliseconds 25 } }
}
# IfOurs: leave a lock alone that another living process holds (g2 started without getting the lock)
function Write-MapLoadLock([Diagnostics.Process]$Owner, [string]$Kind, [int[]]$Copies, [switch]$IfOurs) {
    Use-MapLoadMutex {
        $l = if ($IfOurs) { Read-MapLoadRaw } else { $null }
        if (-not $l -or $l.Id -eq $PID) { Write-MapLoadRaw $Owner $Kind $Copies }
    }
}
function Test-MapLoadHeld([int]$N) {   # a script holds the lock for a map change of this copy
    $l = Use-MapLoadMutex { Read-MapLoadRaw }
    return [bool]($l -and $l.Kind -eq 'change' -and $l.Copies -contains $N)
}
# Why nobody may start / change a map now ($null = free). Seen: when this waiter first saw copy k loading (kept by the caller)
function Get-MapLoadBusyRaw([hashtable]$Seen) {
    $l = Read-MapLoadRaw
    if ($l -and $l.Id -ne $PID) {
        $g = ($l.Copies | ForEach-Object { "g$_" }) -join ', '
        if ($l.Kind -eq 'unreadable') { return "$MapLoadLock cannot be read" }
        if ($l.Kind -eq 'launch') { return "a script is starting $g (PID $($l.Id))" }
        if ($l.Kind -eq 'change') { return "a script changes the map of $g (PID $($l.Id))" }
        $age = ([datetime]::UtcNow - [datetime]::Parse($l.Start, $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()).TotalSeconds
        if ($age -lt $MapLoadMaxStart) { return "$g was started and has not finished loading its map (PID $($l.Id))" }
        if (-not $Seen['s']) { $Seen['s'] = 1; Write-Host "WARNING: $g (PID $($l.Id)) was started $([int]$age) s ago and its log never showed a loaded map (a dialog? a hang?): not waiting for it any more" }
    }
    if (-not (Test-Path $Games)) { return $null }
    foreach ($d in @(Get-ChildItem $Games -Directory | Where-Object { $_.Name -match '^g\d+$' })) {   # also scripts without the lock
        $k = [int]$d.Name.Substring(1)
        $p = Get-CopyProcess $k
        if (-not $p -or (Get-CopyLoadState $k) -ne 'loading') { $Seen.Remove("g$k"); continue }
        if (-not $Seen["g$k"]) { $Seen["g$k"] = Get-Date }
        if (((Get-Date) - $Seen["g$k"]).TotalSeconds -lt $MapLoadMaxLoad) { return "g$k (PID $($p.Id)) is still loading its map" }
        if (-not $Seen["w$k"]) { $Seen["w$k"] = 1; Write-Host "WARNING: g$k (PID $($p.Id)) has been loading for $MapLoadMaxLoad s and its log shows no end: not waiting for it any more" }
    }
    return $null
}
# The waiting line: take our place (First: at the front, the user's g2), drop dead ones, -> who is first.
function Join-MapLoadQueueRaw([string]$Me, [switch]$First, [switch]$Leave) {
    $q = @(if (Test-Path -LiteralPath $MapLoadQueue) { Get-Content -LiteralPath $MapLoadQueue -ErrorAction SilentlyContinue })
    $keep = @($q | Where-Object { $_ -match '^(\d+) (\S+)$' -and $_ -ne $Me -and (Test-SameProcess ([int]$Matches[1]) $Matches[2]) })
    if (-not $Leave) { if ($First) { $keep = @($Me) + $keep } elseif ($q -contains $Me) { $keep = @($q | Where-Object { $_ -eq $Me -or $keep -contains $_ }) } else { $keep += $Me } }
    if (($keep -join "`n") -ne ($q -join "`n")) {
        New-Item -ItemType Directory -Force $LockDir | Out-Null
        try { [IO.File]::WriteAllLines($MapLoadQueue, [string[]]$keep) } catch { }   # the order is a courtesy: never fail for it
    }
    return $(if ($keep.Count) { $keep[0] } else { $null })
}
function Enter-MapLoad([ValidateSet('start', 'change')][string]$Kind, [int[]]$Copies, [int]$WaitSec = 480, [switch]$First) {
    $what = $(if ($Kind -eq 'start') { 'starting ' } else { 'changing the map of ' }) + (($Copies | ForEach-Object { "g$_" }) -join ', ')
    $deadline = (Get-Date).AddSeconds($WaitSec)
    $me = "$PID $(Get-StartText (Get-Process -Id $PID))"
    $seen = @{}; $said = ''; $sayAgain = Get-Date
    try {
        while ($true) {
            $busy = Use-MapLoadMutex {
                $head = Join-MapLoadQueueRaw $me -First:$First
                $why = Get-MapLoadBusyRaw $seen
                if ($why) { $why }
                elseif ($head -and $head -ne $me) { "another one waited first (PID $(($head -split ' ')[0]))" }
                else { Write-MapLoadRaw (Get-Process -Id $PID) $(if ($Kind -eq 'start') { 'launch' } else { 'change' }) $Copies }
            }
            if (-not $busy) { return }
            if ((Get-Date) -ge $deadline) {
                throw "NOT $what`: after $WaitSec s $busy. Run it again later. If that copy hangs, its helper stops it (Stop-Copy.ps1); if a picture shows that its map is up: -NoLoadGate."
            }
            if ($busy -ne $said -or (Get-Date) -ge $sayAgain) { Write-Host "waiting before $what`: $busy"; $said = $busy; $sayAgain = (Get-Date).AddSeconds($(if ($First) { 5 } else { 30 })) }
            Start-Sleep -Milliseconds 500
        }
    } finally { Use-MapLoadMutex { $null = Join-MapLoadQueueRaw $me -Leave } }
}
function Exit-MapLoad {   # only our own
    Use-MapLoadMutex {
        $l = Read-MapLoadRaw
        if ($l -and $l.Id -eq $PID) { Remove-Item -LiteralPath $MapLoadLock -Force }
    }
}
# MlNoGate: no lock (the -NoLoadGate of the tools), it still waits for the copies' loads.
# (names with Ml: the block runs below this function, so a plain $N here would hide the caller's $N from it)
function Invoke-MapLoad([int[]]$MlCopies, [scriptblock]$MlDo, [int]$MlWaitSec = 480, [int]$MlLoadSec = 240, [switch]$MlNoGate) {
    $mlWas = @{}
    foreach ($mlN in $MlCopies) { if ($mlN -ne 0 -and -not (Get-CopyProcess $mlN)) { throw "g$mlN does not run: map not changed" } }
    if (-not $MlNoGate) { Enter-MapLoad change $MlCopies $MlWaitSec }
    try {
        foreach ($mlN in $MlCopies) { $mlWas[$mlN] = @((Get-CopyLoadLines $mlN) -match '^Map: ').Count }
        & $MlDo
        $mlEnd = (Get-Date).AddSeconds($MlLoadSec)
        foreach ($mlN in $MlCopies) {
            if ($mlN -eq 0) { continue }   # the dedicated server draws nothing and logs no map load
            while ($true) {
                $mlLines = @(Get-CopyLoadLines $mlN)
                $mlNew = @($mlLines -match '^Map: ').Count -gt $mlWas[$mlN]
                if ($mlNew -and (Get-LoadState $mlLines) -eq 'loaded') { break }
                if (-not (Get-CopyProcess $mlN)) { throw "g$mlN is gone in its map change (crash? $(Get-CopyDir $mlN)\crashes)" }
                if ((Get-Date) -ge $mlEnd) {
                    if (-not $mlNew) { throw "g$mlN did not finish its map change within $MlLoadSec s: no new map in its log" }
                    Write-Host "WARNING: g$mlN began its map change, but its log shows no end after $MlLoadSec s (look at a picture): going on"
                    break
                }
                Start-Sleep -Milliseconds 250
            }
        }
    } finally { if (-not $MlNoGate) { Exit-MapLoad } }
}
# Live files: a map change ("console kh2sora_dbg_maprestart" / changelevel / map) has to be the last command, so Run-Live can
# send it inside the lock. -> @{ Lines = the file without it; Change = that line or $null; Retry = a client's reconnect or $null }
# NOT covered: "console kh2sora_dbg_retry_as <who>" makes ONE client load again in the middle of a file (hud_mp, items_mp).
# Nobody holds the lock for it; others see it only once that client's log has its new "Map:" line. Run-Live says so.
$MapChangeRe = '^\s*console\s+(kh2sora_dbg_maprestart|changelevel2?|map|restart|reload)\b'
function Split-MapChange([string[]]$FileLines) {
    $retry = @($FileLines -match '^\s*console\s+kh2sora_dbg_retry_as\b') | Select-Object -First 1
    $cmd = @(0..($FileLines.Count - 1) | Where-Object { $FileLines[$_] -and $FileLines[$_].Trim() -and -not $FileLines[$_].TrimStart().StartsWith('#') })
    $hit = @($cmd | Where-Object { $FileLines[$_] -match $MapChangeRe })
    if (-not $hit.Count) { return @{ Lines = $FileLines; Change = $null; Retry = $retry } }
    if ($hit.Count -gt 1 -or $hit[0] -ne $cmd[-1]) { throw "a map change must be the last command of a live file: line $($hit[0] + 1)" }
    return @{ Lines = @($FileLines[0..($hit[0])] | Select-Object -SkipLast 1); Change = $FileLines[$hit[0]].Trim(); Retry = $retry }
}

# Process names a copy runs under: gmod.exe (launcher / old 64-bit branch) and gmod_win64.exe (the game since the
# 2026-12-10 GMod update, and its Chromium children). Matching only "gmod" missed every running game (g3crash, s8).
$CopyProcessNames = @('gmod', 'gmod_win64')
function Get-AllCopyPids {
    $set = New-Object 'System.Collections.Generic.HashSet[uint32]'
    foreach ($q in @(Get-Process -Name $CopyProcessNames -ErrorAction SilentlyContinue)) {
        $path = $null; try { $path = $q.Path } catch {}
        if ($path -and (Test-UnderPath $path (Get-FullPath $Games))) { [void]$set.Add([uint32]$q.Id) }
    }
    return ,$set
}

# ---- live file (garrysmod\data\kh2sora\live.txt): one run id per launch, never replayed across runs ----
# Start-Copy empties live.txt to the single line "#run <id>" before the game starts (Reset-LiveFile) and the seed says
# "1 <id>"; the id is also kept in <copy>\live_run.txt. Send-Live appends (Add-LiveLines) and, if live.txt is gone or
# empty, recreates it with the same header. sv_live.lua only reads a recreated file from byte 0 if it carries that id.
function Get-LivePath([int]$N) { return (Join-Path (Get-CopyDir $N) 'garrysmod\data\kh2sora\live.txt') }
function Get-LiveRunFile([int]$N) { return (Join-Path (Get-CopyDir $N) 'live_run.txt') }
# testtools: sv_live.lua appends "<tick> ECHO|ERROR|RESET|IDLE <text>" lines here at once (Run-Live.ps1 reads it)
function Get-LiveEchoPath([int]$N) { return (Join-Path (Get-CopyDir $N) 'garrysmod\data\kh2sora\live_echo.txt') }
# Run-Live.ps1: the lines it sends for one live file (comments / blanks dropped; "reset" first unless -NoReset; begin /
# end markers so it knows which echo lines are this file's)
function Get-RunLiveLines([string[]]$FileLines, [string]$Tag, [switch]$NoReset) {
    $body = @($FileLines | Where-Object { $_ -and $_.Trim() -and -not $_.TrimStart().StartsWith('#') })
    $pre = if ($NoReset) { @() } else { @('reset', 'waitfor player 600', 'wait 30') }
    return @($pre) + @("echo RUNLIVE begin $Tag") + $body + @("echo RUNLIVE end $Tag")
}
# what is wrong with a Run-Live.ps1 run: $Out = its printed lines, $Code = its exit code -> text | $null (it ended well with
# errors=0; "before=" errors are an earlier file's)
function Get-RunLiveFault([string[]]$Out, [int]$Code) {
    if ($Code) { return "exit $Code" }
    $l = @($Out | Where-Object { $_ -match '^RUNLIVE \S+: \S+ errors=\d+' })
    if (-not $l.Count) { return 'no result line' }
    if ($l[-1] -match ' errors=(\d+)' -and [int]$Matches[1]) { return "$($Matches[1]) error(s): $($l[-1])" }
    return $null
}
# one echo-file line "<tick> <KIND> <text>" -> @{ Tick; Kind; Text } | $null; Kind ECHO / ERROR / RESET / IDLE; a SHOT
# echo also gets Shot = its file-safe name
function ConvertFrom-LiveEcho([string]$Line) {
    if ($Line -notmatch '^(\d+) (ECHO|ERROR|RESET|IDLE) ?(.*)$') { return $null }
    $e = @{ Tick = [int64]$Matches[1]; Kind = $Matches[2]; Text = $Matches[3]; Shot = $null }
    if ($e.Kind -eq 'ECHO' -and $e.Text -match '^SHOT\b\s*(.*)$') {
        $n = ($Matches[1] -replace '[^\w\-]+', '_').Trim('_')
        $e.Shot = if ($n) { $n } else { 'shot' }
    }
    return $e
}
function Write-GuardedFile([string]$Path, [string[]]$Value, [switch]$Append) {
    Assert-NotRealUserPath $Path
    New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
    if ((Test-Path $Path) -and (Get-LinkCount $Path) -ne 1) { throw "$Path is a hardlink: refusing to write it" }
    # in one piece, and beside a game that reads it just now (Add-Content opens for itself alone: "Stream was not readable", 2026-12-28 3:09 PM). Only the opening is tried again, so
    # no line comes twice
    $b = [Text.Encoding]::ASCII.GetBytes(((@($Value) | ForEach-Object { "$_`r`n" }) -join ''))
    $s = $null
    for ($i = 1; -not $s; $i++) {
        try { $s = [IO.File]::Open($Path, $(if ($Append) { 'Append' } else { 'Create' }), 'Write', 'ReadWrite, Delete') }
        catch { if ($i -ge 40 -or $_.Exception.InnerException -isnot [IO.IOException]) { throw }; Start-Sleep -Milliseconds 50 }
    }
    try { $s.Write($b, 0, $b.Length) } finally { $s.Dispose() }
}
# The host's choices (sv_hostset.lua) are neither saved nor restored where this file lies: every launch of a test copy puts it
# there, so no run starts with the switches of an earlier one. Off only for the user's own play and the save test itself.
function Get-TestCopyMarker([int]$N) { return (Join-Path (Get-CopyDir $N) 'garrysmod\data\kh2sora\test_copy.txt') }
function Set-TestCopyMarker([int]$N, [bool]$On) {
    $f = Get-TestCopyMarker $N
    if ($On) { Write-GuardedFile $f 'tools: the host''s choices are not saved here (sv_hostset.lua)' }
    elseif (Test-Path -LiteralPath $f) { Assert-NotRealUserPath $f; Remove-Item -LiteralPath $f -Force }
}
# after a save test: the choices it left in a helper copy (never g2, the user's)
function Clear-HostSave([int]$N) {
    if ($N -eq 2) { throw 'g2 is the user''s copy: his saved choices stay' }
    $f = Join-Path (Get-CopyDir $N) 'garrysmod\data\kh2sora\host_features.txt'
    Assert-NotRealUserPath $f
    if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force }
}
function Reset-LiveFile([int]$N) {
    $id = [guid]::NewGuid().ToString('N').Substring(0, 12)
    Write-GuardedFile (Get-LivePath $N) "#run $id"
    Write-GuardedFile (Get-LiveRunFile $N) $id
    $echo = Get-LiveEchoPath $N   # an empty echo file per launch (an earlier run's lines never count)
    Assert-NotRealUserPath $echo
    if ((Test-Path $echo) -and (Get-LinkCount $echo) -ne 1) { throw "$echo is a hardlink: refusing to write it" }
    [IO.File]::WriteAllText($echo, '')
    return $id
}
# Run id of copy N (from live_run.txt) or $null when Start-Copy never made one.
function Get-LiveRunId([int]$N) {
    $rf = Get-LiveRunFile $N
    if (-not (Test-Path $rf)) { return $null }
    $l = @(Get-Content $rf -TotalCount 1)
    if (-not $l.Count -or -not $l[0]) { return $null }
    return $l[0].Trim()
}
# Run-Live.ps1: live.txt becomes its header + $Lines (the lines already run go). The running copy sees that by the file
# being SHORTER than the place it has read to. A file that is not longer than the new one is therefore not cut but
# appended to (else the copy would go on in the middle of a line). Returns 'cut', 'norun' or as Add-LiveLines.
function Reset-LiveLines([int]$N, [string[]]$Lines) {
    $live = Get-LivePath $N
    $id = Get-LiveRunId $N
    if (-not $id) { return 'norun' }
    $new = @("#run $id") + $Lines
    $len = 0; foreach ($l in $new) { $len += $l.Length + 2 }
    if (-not (Test-Path $live) -or (Get-Item $live).Length -le $len) { return (Add-LiveLines $N $Lines) }
    Write-GuardedFile $live $new
    return 'cut'
}
# Appends lines. Returns 'appended', 'created' (live.txt was gone / empty: header written first) or 'replaced' (live.txt
# had no header of this run, e.g. written by hand: it is rewritten as header + the new lines, because the addon would
# skip a file that is not this run's). Returns 'norun' (nothing written) when the copy has no run id.
function Add-LiveLines([int]$N, [string[]]$Lines) {
    $live = Get-LivePath $N
    $id = Get-LiveRunId $N
    if (-not $id) { return 'norun' }
    $hdr = "#run $id"
    if (-not (Test-Path $live) -or (Get-Item $live).Length -eq 0) {
        Write-GuardedFile $live (@($hdr) + $Lines)
        return 'created'
    }
    $first = @(Get-Content $live -TotalCount 1)
    if (-not $first.Count -or $first[0].Trim() -ne $hdr) {
        Write-GuardedFile $live (@($hdr) + $Lines)
        return 'replaced'
    }
    Write-GuardedFile $live $Lines -Append
    return 'appended'
}

# ---------------------------------------------------------------- where the games are (read only; Setup.ps1, Build-KH2.ps1)
$Kh2Exe = 'KINGDOM HEARTS II FINAL MIX.exe'
function Get-SteamLibraries {
    $roots = @()
    if ($env:GMODSORA_STEAM_ROOT) { $roots = @($env:GMODSORA_STEAM_ROOT) }
    else {
        foreach ($k in @(@('HKCU:\Software\Valve\Steam', 'SteamPath'), @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'InstallPath'), @('HKLM:\SOFTWARE\Valve\Steam', 'InstallPath'))) {
            $v = (Get-ItemProperty -LiteralPath $k[0] -ErrorAction SilentlyContinue).($k[1])
            if ($v) { $roots += $v }
        }
    }
    $libs = @()
    foreach ($r in $roots) {
        $libs += Get-FullPath $r
        $vdf = Join-Path "$r\." 'steamapps\libraryfolders.vdf'
        if (-not [IO.File]::Exists($vdf)) { continue }
        # "path" "D:\\SteamLibrary" (older Steam: "1" "D:\\SteamLibrary")
        foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"(?:path|\d+)"\s+"([^"]*[\\/][^"]*)"')) { $libs += Get-FullPath ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    $seen = @{}
    return @($libs | Where-Object { [IO.Directory]::Exists("$_\steamapps\common") -and -not $seen[$_.ToLowerInvariant()] } | ForEach-Object { $seen[$_.ToLowerInvariant()] = 1; $_ })
}
function Find-Kh2 {
    $dir = if ($env:GMODSORA_EPIC_MANIFESTS) { $env:GMODSORA_EPIC_MANIFESTS } else { Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests' }
    if ([IO.Directory]::Exists($dir)) {
        foreach ($f in [IO.Directory]::GetFiles($dir, '*.item')) {
            try { $at = ([IO.File]::ReadAllText($f) | ConvertFrom-Json).InstallLocation } catch { continue }
            if ($at -and [IO.File]::Exists("$at\$Kh2Exe")) { return @{ Path = (Get-FullPath $at); From = 'Epic Games Store' } }
        }
    }
    foreach ($lib in Get-SteamLibraries) {
        foreach ($d in [IO.Directory]::GetDirectories("$lib\steamapps\common")) {
            if ([IO.File]::Exists("$d\$Kh2Exe")) { return @{ Path = $d; From = 'Steam' } }
        }
    }
    # no launcher knows it (Epic's list is gone after a reinstall, or the folder was moved): the usual folders of every drive
    $dirs = @()
    if ($env:GMODSORA_GAME_FOLDERS) { $dirs = $env:GMODSORA_GAME_FOLDERS.Split(';') }
    elseif (-not $env:GMODSORA_EPIC_MANIFESTS) {
        foreach ($dr in [IO.DriveInfo]::GetDrives()) {
            if ($dr.DriveType -ne 'Fixed' -or -not $dr.IsReady) { continue }
            foreach ($n in 'Epic Games', 'Epic', 'EpicGames', 'Program Files\Epic Games', 'Program Files (x86)\Epic Games', 'Games') { $dirs += $dr.Name + $n }
        }
    }
    foreach ($dir in $dirs) {
        if (-not [IO.Directory]::Exists($dir)) { continue }
        try { $subs = [IO.Directory]::GetDirectories($dir) } catch { continue }
        foreach ($d in $subs) { if ([IO.File]::Exists("$d\$Kh2Exe")) { return @{ Path = (Get-FullPath $d); From = 'found on this PC' } } }
    }
    return $null
}
# a KH2 PC install as Build-KH2 needs it: exe sha1 -> store (same pins as builder\sorabuild\sb.py CFG_KEYS "kh2exe"), its image folder
$Kh2Accepted = @{ '2548F1191FE6587A34947952763CE6BB4F3B5C1A' = 'Steam'; 'F9758C7782C4DD03C5BF8A4BCCE9D897CB21CD62' = 'Epic' }
$Kh2ImageDir = @{ 'Steam' = 'Image\dt'; 'Epic' = 'Image\en' }
# the image folder of the player's own PC copy for the HD portraits of a PS2-disc build: @{ Image; Why }, Why = '' when it can be used. Never throws
function Get-Kh2Faces([string]$Dir) {
    try {
        if (-not $Dir) { return @{ Image = ''; Why = 'no Kingdom Hearts II for the PC on this computer' } }
        if (-not [IO.File]::Exists("$Dir\$Kh2Exe")) { return @{ Image = ''; Why = "no '$Kh2Exe' in $Dir" } }
        $sha = (Get-FileHash -Algorithm SHA1 -LiteralPath "$Dir\$Kh2Exe").Hash.ToUpperInvariant()
        if (-not $Kh2Accepted.ContainsKey($sha)) { return @{ Image = ''; Why = "$Dir is another version (or modded)" } }
        $img = Join-Path $Dir $Kh2ImageDir[$Kh2Accepted[$sha]]
        if (-not [IO.File]::Exists("$img\kh2_first.hed")) { return @{ Image = ''; Why = "no kh2_first.hed in $img" } }
        return @{ Image = $img; Why = '' }
    } catch { return @{ Image = ''; Why = "it could not be read: $($_.Exception.Message)" } }
}
