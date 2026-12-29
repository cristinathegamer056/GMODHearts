"""Make the Linux kit (Steam Deck) from the Windows player kit and pinned downloads. Run on Linux: the archives hold links and exec marks.
  python3 mklinuxkit.py --base <build/playerkit> --dl <folder for the downloads> --vgmstream <what mkvgmstream.sh made> --out <new folder>
After Legend of Kairi's mklinuxkit.py (MIT). Our own files and the .NET tools are the Windows kit's, byte for byte; only what starts them differs:
  tools/<t>/<t>.exe and <t>   a sh starter: <kit>/dotnet/dotnet <t>.dll. The builder asks for "kh2pick.exe" in about ten places: with this name none changes
  python/python.exe           a link to bin/python3 (python-build-standalone, the version of the Windows kit; NumPy and Pillow too)
  tools/{fxrec_boot,kh2mot}   real Windows programs (they map the player's KH2 exe): need wine/wine.sh
  tools/kh2mot/kh2mot         its starter with the kit's Wine (builder/gmod/kh2mot.py copies it into the work folder: $GMODHEARTS_KIT names the kit there)
  wine/winrun.sh              starts a Windows program with Windows paths: /x becomes Z:\\x (studiomdl, the player's own: build.py makes its starter)
  wine/wine.sh                starts one with $GMODHEARTS_WINE = the wine program of the player's Proton, own prefix $GMODHEARTS_WINEPREFIX (default wine/pfx)
Every download is checked against pins.txt before use. No game files."""
import argparse, hashlib, json, os, re, shutil, stat, subprocess, sys, tarfile, urllib.request, zipfile
HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = ("kh2pick", "sorabake", "partybake", "trigjson")
WINTOOLS = ("fxrec_boot", "kh2mot")
VGMSTREAM = "0cfbfa3d490b65af1b6e742280e80015e0a40ae9b65705a196f2cb884d42d2f0"   # 2,835 of 2,835 sounds of the PC game as with the makers' own program
START = """#!/bin/sh
# the kit's {t}.dll on the kit's own .NET runtime
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# the builder copies a tool into its work folder and names the runtime itself; started inside the kit it is found from here
[ -x "$DOTNET_ROOT/dotnet" ] || DOTNET_ROOT="$D/../../dotnet"
export DOTNET_ROOT DOTNET_CLI_TELEMETRY_OPTOUT=1
exec "$DOTNET_ROOT/dotnet" "$D/{t}.dll" "$@"
"""
WINE = """#!/bin/sh
# start one Windows program with the player's own Proton, in a private Windows folder; Steam is not needed
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
export WINEPREFIX="${GMODHEARTS_WINEPREFIX:-$D/pfx}" WINEDEBUG="${WINEDEBUG:--all}" WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=}"
exec "${GMODHEARTS_WINE:?GMODHEARTS_WINE is not set (the wine program of a Proton)}" "$@"
"""
WINRUN = r"""#!/bin/bash
# winrun.sh <Windows program> [arguments]: every argument that is a full Linux path becomes a Windows one (with the drive letter Z), then wine.sh starts it
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
exe="$1"; shift; a=()
for x in "$@"; do case "$x" in /*) x="Z:${x//\//\\}";; esac; a+=("$x"); done
exec "$D/wine.sh" "$exe" "${a[@]}"
"""
KH2MOT = """#!/bin/sh
# the kit's kh2mot.exe with the player's Proton
K="${GMODHEARTS_KIT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
exec "$K/wine/winrun.sh" "$K/tools/kh2mot/kh2mot.exe" "$@"
"""


def die(m):
    raise SystemExit("mklinuxkit: " + m)


def sha(p, alg="sha256"):
    h = hashlib.new(alg)
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 22), b""):
            h.update(b)
    return h.hexdigest()


def download(dl):
    """pins.txt -> {start of the name: path}; what is missing is loaded, everything is checked"""
    os.makedirs(dl, exist_ok=True)
    got = {}
    for ln in open(os.path.join(HERE, "pins.txt"), encoding="utf-8"):
        if not ln.strip():
            continue
        name, alg, want, url = ln.split()
        p = os.path.join(dl, name)
        if not os.path.isfile(p):
            print("loading  " + name, flush=True)
            with urllib.request.urlopen(url, timeout=60) as r, open(p + ".part", "wb") as f:
                shutil.copyfileobj(r, f)
            os.replace(p + ".part", p)
        if sha(p, alg) != want:
            die("%s is not the pinned file" % p)
        print("checked  " + name, flush=True)
        got[name.split("-")[0]] = p
    return got


def runs(p):
    os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def text(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", newline="\n", encoding="utf-8") as f:
        f.write(s)
    runs(p)


def unzip(p, dst, only=None):
    with zipfile.ZipFile(p) as z:
        for n in z.namelist():
            if n.startswith("/") or ".." in n.split("/"):
                die("unsafe path in %s: %s" % (p, n))
        z.extractall(dst, only)


def starters(kit):
    """what starts Windows programs"""
    for rel, s in (("wine/wine.sh", WINE), ("wine/winrun.sh", WINRUN), ("tools/kh2mot/kh2mot", KH2MOT)):
        text(os.path.join(kit, *rel.split("/")), s)


def licences(out, base):
    """LICENSES.md of this kit, and exactly the texts it names"""
    md = open(os.path.join(HERE, "LICENSES.md"), encoding="utf-8").read()
    text(os.path.join(out, "LICENSES.md"), md)
    os.makedirs(os.path.join(out, "licenses"))
    own = {"dotnet-linux-LICENSE.txt": ("dotnet", "LICENSE.txt"), "dotnet-linux-ThirdPartyNotices.txt": ("dotnet", "ThirdPartyNotices.txt")}
    for n in sorted(set(re.findall(r"licenses/([\w.+-]+\.txt)", md))):
        for p in ([os.path.join(out, *own[n])] if n in own else [os.path.join(HERE, "licenses", n), os.path.join(HERE, "..", "..", "release", "kit", "licenses", n), os.path.join(base, "licenses", n)]):
            if os.path.isfile(p):
                shutil.copyfile(p, os.path.join(out, "licenses", n))
                break
        else:
            die("no licence text " + n)


def main():
    ap = argparse.ArgumentParser()
    for k in ("base", "dl", "vgmstream", "out"):
        ap.add_argument("--" + k, required=True)
    a = ap.parse_args()
    if sys.platform == "win32":
        die("run it on Linux")
    base, out = os.path.abspath(a.base), os.path.abspath(a.out)
    if os.path.exists(out) and os.listdir(out):
        die(out + " is not empty")
    kj = json.load(open(os.path.join(base, "kit.json"), encoding="utf-8-sig"))
    # a kit with tools from other sources stops a player's build after minutes (seen 2026-12-28): refuse it here
    sys.path.insert(0, os.path.join(HERE, "..", "..", "builder", "sorabuild"))
    import sb
    old = sb.kit_stale(kj, list(TOOLS))      # WINTOOLS: their C sources are not in this repo
    if old:
        die("--base is older than this tree's sources: %s. Build them (tools\\Update-Kit.ps1, Make-PlayerKit.ps1) and take that kit" % ", ".join(old))
    got = download(os.path.abspath(a.dl))
    os.makedirs(out, exist_ok=True)
    for t in TOOLS + WINTOOLS:
        shutil.copytree(os.path.join(base, "tools", t), os.path.join(out, "tools", t), copy_function=shutil.copyfile,
                        ignore=shutil.ignore_patterns(*((t + ".exe",) if t in TOOLS else ()), "__pycache__", "*.pdb"))
    for t in TOOLS:
        for n in (t, t + ".exe"):
            text(os.path.join(out, "tools", t, n), START.format(t=t))
    for d in ("openkh", "gmod"):      # gmod: the controller file, for the Windows Garry's Mod that Proton runs
        shutil.copytree(os.path.join(base, d), os.path.join(out, d), copy_function=shutil.copyfile)
    with tarfile.open(got["dotnet"]) as tf:
        tf.extractall(os.path.join(out, "dotnet"), filter="tar")
    with tarfile.open(got["cpython"]) as tf:
        tf.extractall(out, filter="tar")
    lib = os.path.join(out, "python", "lib", "python3.12")
    for k in ("numpy", "pillow"):
        unzip(got[k], os.path.join(lib, "site-packages"))
    for d in ("test", "idlelib", "turtledemo", "ensurepip", "lib2to3", "site-packages/pip", "site-packages/pip-24.3.1.dist-info", "../Tix8.4.3"):      # not used by any step (tkinter: the window)
        shutil.rmtree(os.path.join(lib, d), ignore_errors=True)
    os.symlink("bin/python3", os.path.join(out, "python", "python.exe"))
    if sha(a.vgmstream) != VGMSTREAM:
        die("%s is not the pinned program (mkvgmstream.sh makes it; another compiler gives other bytes: then compare its sounds first)" % a.vgmstream)
    os.makedirs(os.path.join(out, "vgmstream"))
    shutil.copyfile(a.vgmstream, os.path.join(out, "vgmstream", "vgmstream-cli"))
    runs(os.path.join(out, "vgmstream", "vgmstream-cli"))
    starters(out)
    licences(out, base)
    py = os.path.join(out, "python", "python.exe")
    for what, want, cmd in (("python", "3.12.10 2.5.3 12.3.0", [py, "-I", "-c", "import sys, numpy, PIL.Image; print(sys.version.split()[0], numpy.__version__, PIL.__version__)"]),
                      ("dotnet", "Microsoft.NETCore.App 8.0.32", [os.path.join(out, "dotnet", "dotnet"), "--list-runtimes"]),
                      ("vgmstream", "r2117", [os.path.join(out, "vgmstream", "vgmstream-cli"), "-V"])):
        r = subprocess.run(cmd, env={"PATH": "/usr/bin:/bin"}, capture_output=True, text=True)
        if want not in r.stdout:      # not the exit code: vgmstream-cli -V ends with 1
            die("%s does not start: %s" % (what, r.stderr[-500:]))
        print("starts   %s: %s" % (what, r.stdout.strip()[:60]), flush=True)
    files = {}
    for r, _d, fs in os.walk(out):
        for f in fs:
            p = os.path.join(r, f)
            if not os.path.islink(p) and "__pycache__" not in r:
                files[os.path.relpath(p, out)] = sha(p)
    kj.update(platform="linux-x86_64", files=files)
    with open(os.path.join(out, "kit.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(kj, f, indent=1, sort_keys=True)
    print("done     %d files, %.0f MB" % (len(files), sum(os.path.getsize(os.path.join(out, k)) for k in files) / 1e6))


if __name__ == "__main__":
    main()
