"""Drop sorabuild done-markers whose kit tool changed since the work tree last used the kit (testtools, our notes).

tools/Build-KH2.ps1 runs it before sorabuild. sorabuild skips a step whose marker <work>/done/<step> exists, so after
tools/Update-Kit.ps1 rebuilt sorabake / partybake (kit.json "src" hash changed) the old cs_build copy in the work tree
was used again ("stale skip"). The kit.json src hashes the work tree last built with are kept in <work>/done/_kitsrc.json;
for every kit tool whose hash differs (or that has no record yet) the markers of the steps that use it (sb.KIT_STEPS) are
removed, so those steps and (sorabuild's own rule) every step after them run again.

  python -I kitmark.py <kit dir> <work dir>      prints one "kitmark: ..." line per tool dropped, then a summary
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "sorabuild"))
import sb  # noqa: E402

RECORD = "_kitsrc.json"


def plan(kit_src, record, kit_steps=None):
    """kit_src / record: {tool: hash}. -> (tools whose steps must re-run, sorted; the steps, sorted)"""
    kit_steps = sb.KIT_STEPS if kit_steps is None else kit_steps
    tools = sorted(t for t in kit_steps if kit_src.get(t) != record.get(t))
    steps = sorted({s for t in tools for s in kit_steps[t]})
    return tools, steps


def run(kit, work, kit_steps=None):
    """-> list of the log lines; removes markers and writes the new record"""
    kj = json.load(open(os.path.join(kit, "kit.json"), encoding="utf-8"))
    src = kj.get("src") if isinstance(kj.get("src"), dict) else {}
    done = os.path.join(work, "done")
    rec_path = os.path.join(done, RECORD)
    try:
        record = json.load(open(rec_path, encoding="utf-8"))
        if not isinstance(record, dict):
            record = {}
    except (OSError, ValueError):
        record = {}
    tools, steps = plan(src, record, kit_steps)
    out = []
    dropped = []
    for s in steps:
        m = os.path.join(done, s)
        if os.path.exists(m):
            os.remove(m)
            dropped.append(s)
    for t in tools:
        out.append("kitmark: kit tool %s %s -> %s" % (t, (record.get(t) or "none")[:12], (src.get(t) or "none")[:12]))
    out.append("kitmark: %d kit tool(s) changed, markers dropped: %s" % (len(tools), " ".join(dropped) or "none"))
    os.makedirs(done, exist_ok=True)
    keep = {t: src.get(t) for t in (sb.KIT_STEPS if kit_steps is None else kit_steps) if src.get(t)}
    with open(rec_path, "w", encoding="utf-8") as f:
        json.dump(keep, f, indent=1, sort_keys=True)
    return out


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")   # redirected = ANSI code page: "?" for a path it cannot show, no UnicodeEncodeError
    if len(sys.argv) != 3:
        raise SystemExit("usage: kitmark.py <kit dir> <work dir>")
    for line in run(sys.argv[1], sys.argv[2]):
        print(line)
