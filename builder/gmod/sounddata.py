"""Sound playback data for the addon (sound plan Task 1): Sora's trigger rows + the sound files they use -> gen/sounds.lua.

Input is the sound miner's recipe (actors["0"] = Sora, DATA P_EX100.mset + 00battle.bin vtbl/atkp) and the sounds table
(kh2_sounds.kh.json "sounds": key -> file, volume, variants). Output keys are the contract for the runtime (see build_sounds).
Triggers: play_sound / footstep_sound / vsb_voice2 rows, and effect_caster rows whose fx has a recipe["effects"] row
with sounds (-> {"f": caster frame + the row's wait, "kind": "se", "key"}; an fx without such a row gives nothing;
aircombo2 task 5, wait: sndfix2),
in every motion (s9, user: Explosion had no blast), but for OWN_KEYS. Such a row carries fx = true: cl_sound.lua gives it its own channel.
Only the subset the triggers need goes in, so the addon's sound folder stays small. KH2-derived: gen/sounds.lua is never committed.
"""
import json
import os
import re
import shutil
import sys
import wave

from boss import roster, scenes   # (builder/ is on sys.path: this package is found there)

from . import combatdata, soundfiles

OWN_KEYS = ("se/se000.win32.scd#114", "se/se000.win32.scd#115")   # the Drive start / revert: cl_sound.lua driveSound plays them itself

SORA_VOICE = "voice/us/battle/hb0_sora.win32.scd"   # DATA: the bank of his and his forms' lines
ROXAS = "20"                    # the recipe's actor with his voice
SOUND_ROOT = "kh2sora"          # sound path prefix: addon sound/kh2sora/...
STEP_FIRST, STEP_LAST = 16, 26  # se705 #16..#26 (hb footstep bank), EXE (HELPER_kh2steps.md)
STEP_BANK = "se/se705.win32.scd#"
_IDX = re.compile(r"#(\d+)$")


# HUD H1 task 6: the recipe "system" sounds the HUD plays (names of builder/sorabuild/sounds/mine/mine_misc.py SYSTEM)
UI = ("cursor", "decide", "submenu", "cancel", "error", "danger", "page", "drive_bar", "drive_full",
      "game_over",    # D-BOSS-82: se000 #19, Sora beaten by a boss (cl_soradown.lua)
      "boss_finish")  # plan 3 Task 6: se000 #23, a boss's finish (cl_boss.lua)


MAGIC_FX = re.compile(r"^(fire|blizzard|thunder|cure|magnet|reflect)_[123]\.\d+$")


def _index(key):
    return int(_IDX.search(key).group(1))


GFR_PER_S = 60   # KH2 game frames per second (the trigger rows' frame unit)


def wait_gfr(wait):
    """an effects row's "wait" (seconds, DATA sounds_recipe.json: the PAX element's f32 +0x14, + mine_effects WAIT_PAD 0.1
    when flags bit 0 is set) -> whole GFR after the caster frame (GUESS: rounded to a whole frame; 0.1 s = 6 GFR exactly)"""
    return int(round(float(wait or 0.0) * GFR_PER_S))


def _wav_dur(path):
    """seconds of a wav, None when unreadable"""
    try:
        with wave.open(path, "rb") as w:
            return w.getnframes() / float(w.getframerate())
    except (OSError, EOFError, wave.Error):
        return None


def actor_rows(recipe, actor):
    """the recipe's rows of one actor ("0" Sora, "10" Valor), None when it has none (no actor or no slots)"""
    a = recipe.get("actors", {}).get(actor)
    return a if a and a.get("slots") else None


CUTS = ("sephiroth",)   # whose lines cut each other on a PS2 build (D-BOSS-300). FOOTAGE: his combo's second line, heard in 18 of 18 on the PS2, in 0 of 7 on the HD version
WEAPON = 500   # a sound id 500000 + n: cue n of the hand's weapon bank (EXE); no such bank: the id as it is


def boss_section(snd, table, use):
    """a boss's sounds (plan 5 Task 7) from his json's "snd" (builder/boss/bossbake.py) -> gen/sounds.lua boss.<name>:
      se = {[KH2 id] = files key}: every cue of his own bank this build has a clip for, the 500xxx ids he uses, and the ones of se000 (under 1000)
      voice = {[cue] = files key}: every cue of his voice bank with a clip
      trig = {[motion name] = {{GFR, "se" | "voice" | "step" | "row", id}, ..}}, len = {[motion name] = {len, loop_top}} (GFR)
      cuts = true (CUTS, PS2 build): a line of his always cuts one of the same priority (cl_bosssnd.lua speak)
    An id or cue without a clip is in neither map: silent, as in KH2 (se393 37 / 51 / 61 / 62: DATA)."""
    def cues(bank):
        return {int(k[len(bank) + 1:]): k for k in table if k.startswith(bank + "#")}
    own = cues("se/se%d.win32.scd" % snd["bank"]) if snd.get("bank") else {}
    se = {snd["bank"] * 1000 + i: use(own[i]) for i in sorted(own)}
    # which hand: GUESS (light first). Roxas uses no such id and his Keyblades have no bank (DATA)
    hand = next((b for b in ((snd.get("kb") or {}).get(h) for h in ("light", "dark")) if b), WEAPON)
    for i in snd.get("se") or ():
        key = "se/se%d.win32.scd#%d" % (hand, i % 1000)
        if i // 1000 == WEAPON and key in table:
            se[i] = use(key)
        key = "se/se%d.win32.scd#%d" % divmod(i, 1000)
        if i // 1000 == scenes.BANK and key in table:   # D-BOSS-607
            se[i] = use(key)
        key = "se/se000.win32.scd#%d" % i
        if i < 1000 and key in table:   # an effect's sound that all enemies share
            se[i] = use(key)
    vo = cues("voice/us/battle/%s.win32.scd" % snd["voice"])
    trig = snd.get("trig") or {}
    for r in trig.values():
        for _f, kind, i in (x[:3] for x in r["rows"]):   # Sora's own Keyblade in his halves (Sephiroth's Block)
            if kind == "swing" and "se/se%d.win32.scd#%d" % (WEAPON, i) in table:
                use("se/se%d.win32.scd#%d" % (WEAPON, i))
    return {"se": se, "voice": {i: use(vo[i]) for i in sorted(vo)}, "trig": {n: r["rows"] for n, r in trig.items()},
            "len": {n: [r["len"], r["loop_top"]] for n, r in trig.items()}}


def build_sounds(recipe, table, slots, se_present, ps2_stereo=False, sound_dir=None, ps2_baked=False, actor="0", shoots=False, bosses=None):
    """-> dict (the table gen/sounds.lua returns).
    actor: the recipe actor (drive task 3: "10" = Valor -> gen/valor_sounds.lua, same shape; slots = the form's picked slots).
      A voice trigger whose vtbl row the actor's own vtbl lacks (Valor's recipe has none) gets the row the trigger itself
      carries (its priority / choices: the recipe's own row, DATA 00battle vtbl).
    shoots (wisdom task 9): the form's attacks are bullets: effects gets shot21..shot24, the bullet ends' own sounds (DATA recipe effects wisdom.21..24; cl_shots.lua plays them).
    recipe: sounds_recipe.json; table: kh2_sounds.kh.json["sounds"] (or the whole file); slots: slots.json (motion -> slot);
    se_present: False for a PS2 -NoPS2Sfx build (no se/ wavs: their files entries are left out, triggers stay);
    ps2_stereo: PS2 SEs are stereo, so their `file` gets the `)` prefix (Source's spatial-stereo character: a stereo wav
      with it is still positioned in 3D, without it a stereo wav plays unpositioned; the `src` stays the plain path);
      Task 2's converter gets the same flag. Voices are mono and never get it.
    ps2_baked: a PS2 build: its clips carry their level in the render (DATA decision 0005), so vol is 1.0 for every clip.
    sound_dir: build folder holding the wavs (build-relative `src` paths resolve against it), for `dur`; no folder = no dur.
    files[key] = {file, src, vol, dur?, variants?, variants_src?}; src = path of the wav relative to the build folder."""
    table = table.get("sounds", table)
    a = recipe["actors"][actor]
    files, used = {}, []

    def use(key):
        if key and key not in used:
            used.append(key)
        return key or False

    # --- motions: the trigger rows (DATA P_EX100.mset); frame f fires when prev < f <= now (runtime rule)
    motions = {}
    voice_rows = {}   # vtbl row -> a trigger carrying it (drive task 3: rows the actor's own vtbl lacks)
    loops = a.get("loops", {})
    eff = recipe.get("effects", {})
    rows = combatdata.motion_rows(recipe, slots, actor)
    for name, slot in slots.items():
        sl = rows.get(str(slot))
        if sl is None:
            continue
        trig = []
        for t in sorted(sl["triggers"], key=lambda t: t["frame"]):
            f = int(t["frame"])
            if t.get("type") == "footstep_sound" and t.get("sounds"):
                trig.append({"f": f, "kind": "step", "step": _index(t["sounds"][0]), "cycle": bool(t.get("cycle"))})
            elif t.get("type") == "play_sound" and t.get("sounds"):
                trig.append({"f": f, "kind": "se", "key": use(t["sounds"][0])})
            elif t.get("type") == "vsb_voice2":
                trig.append({"f": f, "kind": "voice", "row": int(t["vtbl"])})
                if t.get("choices") is not None:
                    voice_rows.setdefault(int(t["vtbl"]), t)
            elif (t.get("type") == "effect_caster" and (eff.get(t.get("fx")) or {}).get("sounds")
                  and eff[t["fx"]]["sounds"][0] not in OWN_KEYS):
                # aircombo2 task 5: an effect's own sound (the recipe "effects" row of its fx, DATA 00effect.bar PAX), as a
                # plain se trigger; the effect itself is not played here (later effects pass).
                # sndfix2 (D-AC2-10): it plays at the caster's frame + the row's "wait" (s -> GFR, wait_gfr). fx: not a
                # swing's whoosh, so the next whoosh does not cut it
                trig.append({"f": f + wait_gfr(eff[t["fx"]].get("wait")), "kind": "se", "fx": True,
                             "key": use(eff[t["fx"]]["sounds"][0])})
        trig.sort(key=lambda x: x["f"])   # stable: a wait can move an effect sound past later rows
        m = {"len": int(sl["frames"]), "trig": trig}
        lp = loops.get(str(slot))
        if lp is not None:   # recipe loops hold the loop start as a fraction of the motion length
            # GUESS: rounding to a whole frame (DATA fractions give whole frames for jump and blow: 8)
            m["loop_from"] = int(round(lp["from"] * sl["frames"]))
        motions[name] = m

    # --- voice rows (00battle.bin vtbl): a negative vsb is a silent choice (key false)
    vtbl = {}
    rows = list(a.get("vtbl", {}).values())
    own = {int(r["vtbl"]) for r in rows}
    rows += [r for k, r in sorted(voice_rows.items()) if k not in own]
    for row in rows:
        vtbl[int(row["vtbl"])] = {"pri": int(row["priority"]), "choices": [
            {"key": use(c.get("sound")) if c["vsb"] >= 0 else False, "w": int(c["weight"])} for c in row["choices"]]}

    # --- the Roxas skin: his own voice rows (vtbl character 14). A line this build has no clip for is left out, and a row with none left is no row of
    #     his: core/character.lua voice_row says what speaks then
    roxas = {}
    for r in recipe["actors"].get(ROXAS, {}).get("vtbl", {}).values() if actor == "0" else ():
        ch = [c for c in r["choices"] if c["vsb"] < 0 or c.get("sound") in table]
        if any(c["vsb"] >= 0 for c in ch):
            roxas[int(r["vtbl"])] = {"pri": int(r["priority"]), "choices": [
                {"key": use(c["sound"]) if c["vsb"] >= 0 else False, "w": int(c["weight"])} for c in ch]}

    # --- footstep bank: se705 #16..#26 (kind 0 run #16..19, kind 4 walk #20..23, kind 8 stop #24, jump #25, land #26)
    step = {}
    for i in range(STEP_FIRST, STEP_LAST + 1):
        if STEP_BANK + str(i) in table:
            step[i] = use(STEP_BANK + str(i))

    # --- lock-on: system SE ids 7 / 8 (Kairi's on/off mapping: GUESS-light)
    sysd = recipe.get("system", {})
    lock = {k: use(sysd[n]["sound"]) for k, n in (("on", "lock_on"), ("off", "lock_off")) if n in sysd}

    # --- HUD H1 task 6: the HUD's system SEs (recipe "system" names = DATA se000 #1 2 3 4 5 9 20 32 33, mine_misc.py
    #     SYSTEM), played 2D by cl_sound.lua Sound.play_ui (H1: danger / drive_bar / drive_full; H2 / H4 the menu ones)
    ui = {name: use(sysd[name]["sound"]) for name in UI if name in sysd and sysd[name].get("sound")}

    # --- hit SEs: atkp +0x1c, 500000 + n = se500 #n (DATA 00battle atkp); Anti Form's own bank: 503000 + n -> 3000 + n
    hit = {}
    for h in a.get("hits", {}).values():
        n = int(h["se"]) - 500000
        if n >= 0 and h.get("sounds"):
            hit[n] = use(h["sounds"][0])

    # --- the Guard spark's own sound (fx plan task 5): the effect rows system.11 / 12 / 13 of 00effect.bar (DATA
    #     sounds_recipe.json "effects", mined from the PAX: system.11 -> se000 #108, 12 / 13 -> #107; fx-research 1.3)
    effects = {}
    for n in (11, 12, 13):
        row = eff.get(f"system.{n}")
        if row and row.get("sounds"):
            effects[f"sys{n}"] = use(row["sounds"][0])
    # items task 1: system.0..4 (an item used / the item's own effect, se000 #100..#104); a build from before them has no clip
    for n in range(5):
        k = ((eff.get(f"system.{n}") or {}).get("sounds") or [None])[0]
        if k in table:
            effects[f"sys{n}"] = use(k)

    # --- the wall spark's clank (fx plan task 6): se500 #10 "wall_hit" (EXE). Mined as a recipe sound since M4 (mine_sounds RUNTIME_KEYS;
    #     sfxpack also brings its own copy): the row exists when the build's sounds table carries it
    if "se/se500.win32.scd#10" in table:
        effects["wall"] = use("se/se500.win32.scd#10")

    # --- a Drive, HP or MP orb lands / is taken (se000, EXE): entities/kh2sora_driveorb.lua, at its place
    for n in ("orb_land", "orb_get", "hporb_land", "hporb_get", "mporb_land", "mporb_get"):
        if (sysd.get(n) or {}).get("sound") in table:
            effects[n] = use(sysd[n]["sound"])

    # --- magic task 4: the spell elements' own sounds (recipe "effects" <spell>_<tier>.<element id>, DATA the .mag PAX), Sora
    #     only; wait = GFR after the element starts. The cast voices (magc) are vtbl rows 7 / 11 / 12 / 13 / 22 / 23 above
    magic = {}
    if actor == "0":
        for n in sorted(k for k in eff if MAGIC_FX.match(k)):
            if eff[n].get("sounds"):
                magic[n] = {"key": use(eff[n]["sounds"][0]), "wait": wait_gfr(eff[n].get("wait"))}

    # --- wisdom task 9: the Quick Run effect's own sound (se999 #18, DATA recipe effects sora.110 / wisdom.110; the levels share it),
    #     played by cl_shots.lua at the effect's wait; a shooting form's bullet ends (header)
    def effect_key(fx):
        row = eff.get(fx)
        return use(row["sounds"][0]) if row and row.get("sounds") else None

    for name, fx in [("qrun", {"0": "sora.110", "11": "wisdom.110"}.get(actor))] + (
            [(f"shot{n}", f"wisdom.{n}") for n in (21, 22, 23, 24)] if shoots else []):
        key = effect_key(fx)
        if key:
            effects[name] = key

    # --- the Drive start / revert sounds (DATA: the recipe's effects sora.1 / sora.15): cl_sound.lua driveSound plays them by key
    for k in ("se/se000.win32.scd#114", "se/se000.win32.scd#115"):
        if k in table:
            use(k)

    # --- the bosses' own sounds (plan 5 Task 7): bosses = {name: his json's "snd"}
    boss = {n: boss_section(s, table, use) for n, s in (bosses or {}).items()}
    for n in CUTS if ps2_baked else ():
        if n in boss:
            boss[n]["cuts"] = True
    # the hit of a Keyblade thrown in his capture (roster blade_se): sv_boss.lua sends it as a swing's, so it is one of `hit` and kbsounds.py brings
    # the other Keyblades' own
    for n in sorted({c for b in boss if b in roster.BOSSES for c in roster.BOSSES[b].blade_se}):
        if f"se/se500.win32.scd#{n}" in table:
            hit[n] = use(f"se/se500.win32.scd#{n}")

    # --- the files the keys above need
    for key in used:
        e = table.get(key)
        if e is None:
            print(f"sounds: WARNING key {key} is not in the sounds table: no files entry", file=sys.stderr)
            continue
        if not se_present and key.startswith("se/"):
            continue
        src = "sounds/" + e["file"]
        ent = {"file": SOUND_ROOT + "/" + e["file"], "src": src, "vol": 1.0 if ps2_baked else float(e.get("volume", 1.0))}
        if ps2_stereo and key.startswith("se/"):
            ent["file"] = ")" + ent["file"]
        if boss and e.get("loop"):   # a boss's looping cue (se393 #63): the client starts it again while its effect lives
            ent["loop"] = True
        if e.get("variants"):
            ent["variants_src"] = ["sounds/" + v for v in e["variants"]]
            ent["variants"] = [(")" if ps2_stereo and key.startswith("se/") else "") + SOUND_ROOT + "/" + v
                               for v in e["variants"]]
        if sound_dir:
            ds = [_wav_dur(os.path.join(sound_dir, p)) for p in [src] + ent.get("variants_src", [])]
            ds = [d for d in ds if d is not None]
            if ds:   # the longest take: a variant can be longer than the base clip
                ent["dur"] = round(max(ds), 3)
        files[key] = ent

    out = {"version": 1, "se_present": bool(se_present), "files": files, "motions": motions, "vtbl": vtbl,
           "step": step, "lock": lock, "hit": hit, "effects": effects, "ui": ui, "magic": magic}
    if boss:
        out["boss"] = boss
    return dict(out, roxas_vtbl=roxas) if roxas else out


def drop_costume(out, gen, key):
    """a costume that failed after its voice had been written: its clips, and the line `costume=` of gen/sounds.lua (only one costume has a voice)"""
    from costume import roster
    assert set(roster.VOICE) == {key}, "another costume's voice stands in the same line"
    shutil.rmtree(os.path.join(out, "sound", "kh2sora", key), ignore_errors=True)
    path = os.path.join(gen, "sounds.lua")
    if os.path.isfile(path):
        with open(path, encoding="ascii", newline="") as f:
            lines = f.readlines()
        with open(path, "w", encoding="ascii", newline="") as f:
            f.writelines(x for x in lines if not x.startswith("costume="))


def costume_voice(bake, key, files, log=None):
    """{normal voice key: a row as in files} for the lines of files (every table's) that the costume's own voice bank has (costume/voice.py). The number
    behind the # means the same line in both banks (DATA). A clip that cannot be read is
    left out, one log line for all"""
    d = os.path.join(bake, "out", "outfits")
    p = os.path.join(d, f"voice_{key}.json")
    if not os.path.isfile(p):
        return {}
    with open(p, encoding="utf-8") as f:
        vol = json.load(f)["vol"]
    out, bad = {}, []
    for k in sorted(files):
        bank, n = k.split("#")
        name = f"voice_{key}_{int(n):03d}.wav"
        if bank != SORA_VOICE or n not in vol or not os.path.isfile(os.path.join(d, name)):
            continue
        try:   # as soundfiles.write_subset reads it: a clip that fails there would stop the whole convert
            x, rate = soundfiles.read_wav(os.path.join(d, name))
            if not len(x) or not rate:
                raise ValueError("no samples, or none a second")
        except (ValueError, wave.Error, EOFError, OSError):
            bad.append(int(n))
            continue
        out[k] = {"file": f"{SOUND_ROOT}/{key}/{int(n):03d}.wav", "src": "out/outfits/" + name, "vol": vol[n], "dur": round(len(x) / rate, 3)}
    if bad and log:
        log(f"WARNING costume {key}: his voice: clips {', '.join(map(str, sorted(bad)))} cannot be read: the normal ones are heard there")
    return out


def write_lua(data, path, header=""):
    combatdata.write_lua(data, path, header)


def read_build_info(bake):
    """(se_present, is_ps2) from <bake>/build-info.txt: line 1 `source: PC|PS2 ...`, PS2 has `PS2 sound effects: on|off`"""
    p = os.path.join(bake, "build-info.txt")
    text = ""
    if os.path.isfile(p):
        with open(p, encoding="utf-8", errors="replace") as f:
            text = f.read()
    is_ps2 = text.startswith("source: PS2")
    return not (is_ps2 and "PS2 sound effects: off" in text), is_ps2
