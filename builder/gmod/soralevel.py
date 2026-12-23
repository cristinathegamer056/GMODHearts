"""The "Sora level" table (plan 2 Task 7, spec decision 14; HP: boss fix wave A1): a bake's params/lvup.json +
params/plrp.json (+ params/bons.json and params/btlv.json for the HP) -> the addon's lua/kh2sora/gen/soralevel.lua
(KH2-derived, git-ignored; read by the server only: sv_boss.lua -> core/soralevel.lua).

  return {v = 2, hp = <plrp Hp>, lv = {{str, mag, def} for levels 1..99}, hpl = {<KH2 max HP> for levels 1..99}}
    lv[L]  = DATA 00battle lvup character "1" (Sora), row L - 1 (99 rows)
    hp     = DATA 00battle plrp row Character 1, Id 0 (Sora's own HP before any bonus level)
    hpl[L] = hp + every bonus level HP (DATA 00battle bons, CharacterId 1, HpIncrease) Sora has earned at level L
             (user 2026-12-21: "Bonus HP up to that point"; our notes D-BOSS-13):
      - which fight gives which bonus: DATA msn/us/<name>.bar (entry 0) byte 0x0D = the bons RewardId the battle's end
        gives (EXE reads it from the battle's mission record and calls EXE, which applies every bons
        row of that RewardId; checked: EH21_MS101 (Roxas, eh21) = 69). The msn files are not extracted by a build, so
        PLACES below names the RewardIds of the fights whose bons row gives Sora HP (18 of them).
      - the level of that fight: DATA 00battle btlv, the world's column of row Id 0 (first visit) plus row Id 4 (second
        visit; PUBLIC OpenKH Btlv field order = WORLDS) - the area's battle level, which KH2 gives the enemies; which
        visit a fight is = GUESS (PUBLIC story order; the msn number MS2xx = second visit holds for all 18).
      - a bonus counts once Sora's level is above that fight's battle level (GUESS: the player's level = the area's
        battle level at the fight; strictly above, so at Story Roxas' 49 his own and the other TWTNW bonuses are not
        yet earned); a battle level under 1 counts as 1.
      - a Sora bons row with HP whose RewardId is not in PLACES is not counted (one line names them; in the PC and PS2
        files: 51, +60 HP: no mission file names it, GUESS: given by an event or unused). KH2's 120 at the end (seen in the footage of
        the Data fight) only fits without it: 20 + 18 x 5 + the 10 below; with it Sora would have 180.
      - NOT in hpl: the two he won as Roxas (bons CharacterId 14, RewardId 33 and 34, +5 each; the same save slot, EXE);
        core/soralevel.lua adds them (ROXAS_HP), so a table made earlier is right too.
    No bons / btlv (a bake older than A1): hpl = hp at every level, one line.
No lvup / plrp (an older bake) = an older soralevel.lua removed, one line, "no params"; a table of the wrong shape raises
(compile.write_soralevel turns it into one WARNING: the boss fights then use the mod's normal numbers).
"""
import json
import os

from .huddata import lua

GEN = ("lua", "kh2sora", "gen", "soralevel.lua")
SORA = "1"          # lvup character index of Sora (DATA 00battle lvup; plrp Character 1; bons CharacterId 1)
LEVELS = 99         # DATA 00battle lvup: 99 rows per character
# PUBLIC (OpenKH Btlv): the 19 world columns of a btlv row, in order; the msn names' two-letter prefixes
WORLDS = ("ZZ", "ES", "TT", "DI", "HB", "BB", "HE", "AL", "MU", "PO", "LK", "LM", "DC", "WI", "NM", "WM", "CA", "TR", "EH")
FIRST, SECOND = 0, 4   # DATA btlv row Ids: 0 = every world's first-visit level (EH 49 = Story Roxas' level), 4 = the
                       # second-visit additions (GUESS meaning: 0 for worlds visited once, e.g. EH)
# bons RewardId -> (msn file, visit): DATA msn/us/<file>.bar byte 0x0D (read 2026-12-21 from the PC files); visit GUESS
PLACES = {
    56: ("TT14_MS001", 1), 3: ("BB05_MS104B", 1), 4: ("BB15_MS203", 2), 58: ("HE17_MS105", 1), 7: ("HE18_MS108", 1),
    8: ("HE19_MS205", 2), 9: ("MU09_MS108", 1), 46: ("AL10_MS102", 1), 17: ("WI03_MS104", 1), 20: ("NM07_MS204", 2),
    49: ("LK02_MS102", 1), 30: ("LK15_MS202", 2), 45: ("TR03_MS103", 1), 32: ("TR09_MS205", 2), 24: ("EH14_MS103", 1), 25: ("EH15_MS104", 1),
    26: ("EH19_MS105", 1), 69: ("EH21_MS101", 1),
}


def clear_output(out):
    p = os.path.join(out, *GEN)
    if os.path.isfile(p):
        os.remove(p)


def table(lvup, plrp):
    cols = lvup["cols"]
    rows = lvup["chars"].get(SORA)
    if not isinstance(rows, list) or len(rows) != LEVELS:
        raise ValueError(f"lvup: Sora (character {SORA}) needs {LEVELS} rows, has {len(rows) if isinstance(rows, list) else 'none'}")
    si, mi, di = (cols.index(c) for c in ("Strength", "Magic", "Defense"))
    lv = []
    for r in rows:
        v = {"str": r[si], "mag": r[mi], "def": r[di]}
        if any(type(x) is not int or x < 0 for x in v.values()):
            raise ValueError(f"lvup: bad row {r}")
        lv.append(v)
    pc = plrp["cols"]
    ci, ii, hi = pc.index("Character"), pc.index("Id"), pc.index("Hp")
    sora = [r for r in plrp["rows"] if r[ci] == int(SORA) and r[ii] == 0]
    if len(sora) != 1 or type(sora[0][hi]) is not int or sora[0][hi] <= 0:
        raise ValueError("plrp: no single row Character 1 Id 0 with an HP")
    return {"v": 2, "hp": sora[0][hi], "lv": lv}


def place_levels(btlv):
    """{RewardId: battle level} for PLACES from the btlv table (DATA rows FIRST / SECOND)"""
    cols = btlv["cols"]
    ii, li = cols.index("Id"), cols.index("Levels")
    rows = {r[ii]: r[li] for r in btlv["rows"]}
    for need in (FIRST, SECOND):
        if not isinstance(rows.get(need), list) or len(rows[need]) != len(WORLDS):
            raise ValueError(f"btlv: no row Id {need} with {len(WORLDS)} world levels")
    out = {}
    for rid, (msn, visit) in PLACES.items():
        w = WORLDS.index(msn[:2])
        lvl = rows[FIRST][w] + (rows[SECOND][w] if visit == 2 else 0)
        out[rid] = max(1, lvl)
    return out


def hp_levels(base, bons, btlv):
    """-> (hpl list for levels 1..99, placed {rid: (level, hp)}, unplaced {rid: hp})"""
    cols = bons["cols"]
    ri, ci, hi = cols.index("RewardId"), cols.index("CharacterId"), cols.index("HpIncrease")
    gain = {}
    for r in bons["rows"]:
        if r[ci] == int(SORA) and r[hi]:
            if type(r[hi]) is not int or r[hi] < 0:
                raise ValueError(f"bons: bad row {r}")
            gain[r[ri]] = gain.get(r[ri], 0) + r[hi]
    at = place_levels(btlv)
    placed = {rid: (at[rid], hp) for rid, hp in gain.items() if rid in at}
    unplaced = {rid: hp for rid, hp in gain.items() if rid not in at}
    hpl = [base + sum(hp for lvl, hp in placed.values() if lvl < level) for level in range(1, LEVELS + 1)]
    return hpl, placed, unplaced


def build(bake, out, log=print):
    """"ok" | "no params"; raises on a broken table"""
    params = os.path.join(bake, "params")
    clear_output(out)
    paths = [os.path.join(params, n + ".json") for n in ("lvup", "plrp")]
    if not all(os.path.isfile(p) for p in paths):
        log("kh2sora: SORALEVEL none: no params/lvup.json or params/plrp.json in this build (boss fights use the normal numbers)")
        return "no params"
    js = []
    for p in paths:
        with open(p, encoding="utf-8") as f:
            js.append(json.load(f))
    t = table(*js)
    extra = [os.path.join(params, n + ".json") for n in ("bons", "btlv")]
    note = ""
    if all(os.path.isfile(p) for p in extra):
        ex = []
        for p in extra:
            with open(p, encoding="utf-8") as f:
                ex.append(json.load(f))
        t["hpl"], placed, unplaced = hp_levels(t["hp"], *ex)
        note = f" bonus={len(placed)}"
        if unplaced:
            note += " unplaced=" + ",".join(f"{rid}(+{hp})" for rid, hp in sorted(unplaced.items()))
    else:
        t["hpl"] = [t["hp"]] * LEVELS
        log("kh2sora: SORALEVEL no params/bons.json or params/btlv.json (a build older than the boss fix wave): HP = plrp's at every level")
    dst = os.path.join(out, *GEN)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, "w", encoding="ascii", newline="\n") as f:
        f.write("-- GMODHearts gen table (builder/gmod/soralevel.py): Sora's KH2 level rows (00battle lvup) and HP (plrp + bons).\n")
        f.write("-- Made from the player's own KH2 files; never in git or a release.\n")
        f.write("return " + lua(t) + "\n")
    log(f"kh2sora: SORALEVEL levels={len(t['lv'])} hp={t['hp']} hp1={t['hpl'][0]} hp49={t['hpl'][48]} hp50={t['hpl'][49]} "
        f"hp99={t['hpl'][-1]}{note} -> {dst}")
    return "ok"
