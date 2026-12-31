"""What a finished addon lacks, in the words of tools/Setup.ps1 (its last part, after "Setup done"): the notes for the player at the end.
  lacks.notes(addon, repo, py, work, log, disc, full) -> [text]        builder/tests/test_deck_build.py holds these texts against Setup.ps1's"""
import glob
import os
import re
import subprocess

FORMS = ("wisdom", "limit", "final", "anti", "roxas")                                    # Build-KH2.ps1 $OptForms
COSTUMES = {"nm": "Halloween Town", "xm": "Christmas Town", "tr": "Space Paranoids", "wi": "Timeless River"}      # $CostumeName
COSTUME_KB = {"nm": "the Keyblades of Halloween Town and Christmas Town", "tr": "the Keyblades of Space Paranoids",
              "wi": "the Keyblades of Timeless River"}                                   # $CostumeKbName
COSTUME_VOICE = ("wi",)                                                                  # $CostumeVoice
OWN_ROOM = ("sephiroth", "saix", "xaldin", "xigbar", "larxene")                          # builder/gmod/arenadata.py OWN: a file of its own for the room
BOSS_QUERY = ("import sys; sys.path.insert(0, sys.argv[1]); from boss import pickboss, roster; [print('boss' if n in roster.names() else 'mob', n, "
              "','.join((*b.hands, *b.kin)) or '-', ','.join(m for m in pickboss.MORE.get(n, ()) if m.endswith('.scd')) or '-', "
              "*((b.fx, *b.fx_hands.values(), *(roster.KIN[o].fx for o in b.kin.values())) if b.keep else ())) for n, b in roster.BOSSES.items()]")
TOWN_QUERY = "import sys; sys.path.insert(0, sys.argv[1]); from town import areas; [print('area', a.key, a.name) for a in areas.AREAS.values()]"


def cap(s):
    return s[:1].upper() + s[1:]


def read(p):
    """a file's text; None = it cannot be read (nobody says then that something is missing)"""
    try:
        with open(p, encoding="utf-8-sig", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def ask(py, query, repo, want):
    """the builder's own lists, asked with the kit's python"""
    r = subprocess.run([py, "-I", "-B", "-c", query, os.path.join(repo, "builder")], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       stdin=subprocess.DEVNULL, text=True, encoding="utf-8", errors="replace")
    return [ln.strip() for ln in r.stdout.splitlines() if re.match(want, ln)]


def places(names):
    return " and ".join(names) if len(names) <= 3 else "%s, %s and %d more places" % (names[0], names[1], len(names) - 2)


def find(addon, repo, py, say=lambda m: None):
    """-> {what: names} of all that is not there"""
    gen, models = os.path.join(addon, "lua", "kh2sora", "gen"), os.path.join(addon, "models", "kh2sora")
    has = lambda *p: os.path.exists(os.path.join(gen, *p))  # noqa: E731
    model = lambda *p: os.path.exists(os.path.join(models, *p))  # noqa: E731
    g = {"fx": not has("fx.lua"), "hud": not has("hud.lua"), "board": not has("board.lua"), "asked": True, "town": ""}
    g["forms"] = ["the Roxas skin" if f == "roxas" else cap(f) + " Form" for f in FORMS if not has(f + ".lua" if f == "roxas" else f + "_combat.lua")]
    g["costumes"] = [n for k, n in COSTUMES.items() if not model("costume", k, "sora_body.mdl")]
    g["costume_kb"] = [w for k, w in COSTUME_KB.items() if any(n in w and n not in g["costumes"] for n in COSTUMES.values())
                       and not glob.glob(os.path.join(glob.escape(addon), "materials", "models", "kh2sora", "kbw_%s_*.vmt" % k))]
    g["costume_voice"] = [COSTUMES[k] for k in COSTUME_VOICE if COSTUMES[k] not in g["costumes"]
                          and not glob.glob(os.path.join(glob.escape(addon), "sound", "kh2sora", k, "*.wav"))]
    for k in ("boss", "look", "arm", "light", "mob", "mob_look", "mob_light"):
        g[k] = []
    banks = []
    rows = ask(py, BOSS_QUERY, repo, r"(boss|mob) \w")
    if not rows:
        g["asked"] = False
        say("the list of bosses could not be read")
    lights = read(os.path.join(gen, "fxdrive.lua")) or ""
    for row in rows:
        kind, b, hands, scd, *files = row.split(" ")
        name, mob = cap(b), kind == "mob"
        if not has("boss_%s.lua" % b):
            g["mob" if mob else "boss"].append(name)
            continue
        banks.append(("the %s %s" % ("enemy" if mob else "boss", name), [s for s in scd.split(",") if s != "-"]))
        if not model("boss", b + ".mdl"):
            g["mob_look" if mob else "look"].append(name)
        if not mob:
            g["arm"] += ["%s_%s" % (b, h) for h in hands.split(",") if h != "-" and not model("boss", "%s_%s.mdl" % (b, h))]
        if any(f and '"%s.' % f not in lights for f in files):
            g["mob_light" if mob else "light"].append(name)
    g["sounds"] = {"no sounds": [], "no sound effects": [], "no voice": []}
    heard = read(os.path.join(gen, "sounds.lua"))
    if heard:
        m = re.search(r"(?m)^boss=.*$", heard)
        heard = m.group(0) if m else ""
        for who, scds in banks:
            lost = [s for s in scds if "/%s#" % s not in heard]
            if lost:
                g["sounds"]["no sounds" if len(lost) == len(scds) else "no sound effects" if re.match(r"se\d", lost[0]) else "no voice"].append(who)
    arenas = read(os.path.join(gen, "arena.lua")) if has("arena.lua") else ""
    g["arena"] = [(w, n) for k, w, n in (("roxas", "glass platform", "Roxas"), ("axel", "room", "Axel"))
                  if arenas is not None and not re.search(r"[{,]%s=\{" % k, arenas)]
    g["arena"] += [("room", cap(n)) for n in OWN_ROOM if has("boss_%s.lua" % n) and not has("arena_%s.lua" % n)]
    if [f for f in glob.glob(os.path.join(glob.escape(gen), "town_*.lua")) if "_pic" not in os.path.basename(f)]:
        rows = ask(py, TOWN_QUERY, repo, r"area \w+ \S")
        if not rows:
            g["asked"] = False
            say("the list of Twilight Town's areas could not be read")
        ground, pics = [], []
        for row in rows:
            _, k, name = row.split(" ", 2)
            if not has("town_%s.lua" % k):
                ground.append("the " + name)
            elif not town_pictures(addon, gen, k):
                pics.append("the " + name)
        for n in ground:
            say("Twilight Town: %s could not be made" % n)
        for n in pics:
            say("Twilight Town: %s has no pictures" % n)
        t = ["%s could not be made" % places(ground)] if ground else []
        if pics:
            t.append("%s %s shown in plain colours" % (places(pics), "has no pictures and is" if len(pics) == 1 else "have no pictures and are"))
        g["town"] = "Twilight Town: " + ", and ".join(t) if t else ""
    else:
        g["town"] = "Twilight Town could not be made: on its map gm_twilight_town there is only a plain floor"
    return g


def town_pictures(addon, gen, key):
    """gen/town_<key>_pic.lua and, when it says parts=<n>, its files _1 .. _n, or with pack=1 its one file in data_static (builder/gmod/towndata.py)"""
    p = os.path.join(gen, "town_%s_pic.lua" % key)
    if not os.path.exists(p):
        return False
    text = read(p) or ""
    if re.search(r"[{,]pack=1[,}]", text):
        return os.path.exists(os.path.join(addon, "data_static", "kh2sora", "town", key + ".dat"))
    m = re.search(r"[{,]parts=(\d{1,3})[,}]", text)
    return all(os.path.exists(os.path.join(gen, "town_%s_pic_%d.lua" % (key, i + 1))) for i in range(int(m.group(1)) if m else 0))


def words(g, work, log, disc, full):
    """find()'s answer in Setup.ps1's words and order"""
    # "everything else works" only when one part alone is missing
    alone = [g[k] for k in ("fx", "forms", "boss", "look", "arm", "light", "mob", "mob_look", "mob_light", "hud", "board", "town")] + \
        list(g["sounds"].values()) + [not g["asked"]]
    gone = sum(1 for x in alone if x) + sum(len(g[k]) for k in ("arena", "costumes", "costume_kb", "costume_voice"))
    rest = "everything else works" if gone <= 1 else ""
    also = "; " + rest if rest else ""
    free1 = "The drive was probably full: free some space first. " if full else ""
    else1 = free1 + "If that does not help, " if full else ""

    def hint(s):
        return else1 + s[0].lower() + s[1:] if else1 else s
    changed = hint("The disc image may be changed or incomplete: then make it again from your disc first." if disc else
                   "The game's files may be changed or incomplete, for example by a mod: then let your launcher verify or repair the game first.")
    details = "Details: %s)" % log
    again = "To try again, delete the folder %s and start Setup again. %s" % (work, details)
    n = []
    if g["fx"]:
        n.append("(The Keyblade light effects could not be made; Sora plays without them. " + details)
    if g["forms"]:
        n.append("(%s could not be made%s. %s%s" % (", ".join(g["forms"]), also, free1, again))
    if g["costumes"]:
        s, it = ("s", "them") if len(g["costumes"]) > 1 else ("", "it")
        n.append("(The costume%s of %s could not be made%s. Who wears %s is drawn as normal Sora. %s %s" % (s, ", ".join(g["costumes"]), also, it, changed, again))
    for w in g["costume_kb"]:
        n.append("(No own colours for %s: they keep their normal ones%s. %s %s" % (w, also, changed, again))
    for w in g["costume_voice"]:
        n.append("(No own voice for the costume of %s: Sora speaks as always%s. %s %s" % (w, also, changed, again))
    if g["boss"]:
        n.append("(The boss fight against %s could not be made%s. %s %s" % (", ".join(g["boss"]), also, changed, again))
    if g["look"]:
        n.append("(The look of the boss %s could not be made: in that fight you see a stand-in figure. %s%s" % (", ".join(g["look"]), free1, again))
    if g["arm"]:
        n.append("(The look of the boss's own weapons %s could not be made: when they fight for you, you do not see them. %s%s" % (", ".join(g["arm"]), free1, again))
    first = "start Setup again. If that does not help, delete the folder %s first. %s" % (work, details)

    def mobs(names):
        return "enem%s %s" % ("ies" if len(names) > 1 else "y", ", ".join(names))
    if g["mob"]:
        n.append("(Of the Heartless and Nobodies, %s could not be made%s. %s To try again, %s" % (", ".join(g["mob"]), also, changed, first))
    if g["mob_look"]:
        n.append("(The look of the %s could not be made: you see a stand-in figure. %sTo try again, %s" % (mobs(g["mob_look"]), free1, first))
    if g["mob_light"]:
        n.append("(Light effects of the %s are missing; %s without them. %sTo try again, %s" % (
            mobs(g["mob_light"]), "they fight" if len(g["mob_light"]) > 1 else "it fights", free1, first))
    for k, w in g["sounds"].items():
        if w:
            t = ", ".join(w[:-1]) + " and " + w[-1] if len(w) > 1 else w[0]
            why = "" if full else ", because a sound file is missing or changed in your " + ("disc image" if disc else "KH2")
            n.append("(T%s will have %s%s%s. %s%s, then %s" % (t[1:], k, why, also, free1, "Make the image again from your disc" if disc else
                                                               "Let your launcher verify or repair the game", first))
    if g["board"]:
        n.append("(KH2's skateboard could not be made%s. %s %s" % (also, changed, again))
    if g["light"]:
        n.append("(Light effects of the boss %s are missing; %s. %sTo try again, start Setup again. If they are still missing then, delete the folder %s first. %s" % (
            ", ".join(g["light"]), "the fight and everything else work" if rest else "the fight works without them", free1, work, details))
    for what, who in g["arena"]:
        n.append("(KH2's %s for the fight against %s could not be made; that fight takes place on the normal map%s. %s %s" % (
            what, who, ", " + rest if rest else "", hint("Another program may have held one of its files, or the game's files are changed or incomplete."), again))
    if g["town"]:
        where = "check your game's files (Epic: Manage > Verify; Steam: Properties > Installed Files) or your disc image"
        if full:
            n.append("(%s%s. The drive was probably full. To try again, free some space, delete the folder %s and start Setup again. If that does not help, %s. %s" % (
                g["town"], also, work, where, details))
        else:
            n.append("(%s%s. A file of it is missing or changed in your game, another program held one, or the drive was full. C%s. %s" % (g["town"], also, where[1:], again))
    return n


def notes(addon, repo, py, work, log, disc, full, say=lambda m: None):
    return words(find(addon, repo, py, say), work, log, disc, full)
