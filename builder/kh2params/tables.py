"""One reader per KH2 table (field layouts: docs/formats/kh2params-outputs.md; type and field names PUBLIC, OpenKH)."""
import struct

from . import bar

# Fixed-size records: output column + how struct reads it. A None column is skipped, a text field stops at its first
# NUL, and a repeated number (58H) becomes one nested list.
ATKP = [("SubId", "H"), ("Id", "H"), ("Type", "B"), ("CriticalAdjust", "B"), ("Power", "H"), ("Team", "B"),
        ("Element", "B"), ("EnemyReaction", "B"), ("EffectOnHit", "B"), ("KnockbackStrength1", "h"),
        ("KnockbackStrength2", "h"), ("Unknown", "h"), ("Flags", "B"), ("RefactSelf", "B"), ("RefactOther", "B"),
        ("ReflectedMotion", "B"), ("ReflectHitBack", "h"), ("ReflectAction", "i"), ("ReflectHitSound", "i"),
        ("ReflectRC", "H"), ("ReflectRange", "B"), ("ReflectAngle", "b"), ("DamageEffect", "B"), ("Switch", "B"),
        ("Interval", "H"), ("FloorCheck", "B"), ("DriveDrain", "B"), ("RevengeDamage", "B"),
        ("AttackTrReaction", "B"), ("ComboGroup", "B"), ("RandomEffect", "B"), ("Kind", "B"), ("HpDrain", "B")]
CMD = [("Id", "H"), ("Execute", "H"), ("Argument", "h"), ("SubMenu", "b"), ("CmdIcon", "B"), ("MessageId", "i"),
       ("Flags", "I"), ("Range", "f"), ("Dir", "f"), ("DirRange", "f"), ("Cost", "B"), ("CmdCamera", "B"),
       ("Priority", "B"), ("CmdReceiver", "B"), ("Time", "H"), ("Require", "H"), ("Mark", "B"), ("CmdAction", "B"),
       ("ReactionCount", "H"), ("DistRange", "H"), ("Score", "H"), ("DisableForm", "H"), ("Group", "B"),
       ("Reserve", "B")]
ITEM = [("Id", "H"), ("Type", "B"), ("Flag0", "B"), ("Flag1", "B"), ("Rank", "B"), ("StatEntry", "H"), ("Name", "H"),
        ("Description", "H"), ("ShopBuy", "H"), ("ShopSell", "H"), ("Command", "H"), ("Slot", "H"), ("Picture", "h"),
        ("Icon1", "B"), ("Icon2", "B")]
STAT = [("Id", "H"), ("Ability", "H"), ("Attack", "B"), ("Magic", "B"), ("Defense", "B"), ("AbilityPoints", "B"),
        ("Unknown08", "B"), ("FireResistance", "B"), ("IceResistance", "B"), ("LightningResistance", "B"),
        ("DarkResistance", "B"), ("Unknown0d", "B"), ("GeneralResistance", "B"), ("Unknown", "B")]
LIMT = [("Id", "B"), ("Character", "B"), ("Summon", "B"), ("Group", "B"), ("FileName", "32s"), ("SpawnId", "I"),
        ("Command", "H"), ("Limit", "H"), ("World", "H"), (None, "18x")]
MAGC = [("Id", "B"), ("Level", "B"), ("World", "B"), (None, "x"), ("FileName", "32s"), ("Item", "H"),
        ("Command", "H"), ("GroundMotion", "h"), ("GroundBlend", "h"), ("FinishMotion", "H"), ("FinishBlend", "h"),
        ("AirMotion", "h"), ("AirBlend", "h"), ("Voice", "b"), ("VoiceFinisher", "b"), ("VoiceSelf", "b"),
        (None, "x")]
PLRP = [("Id", "H"), ("Character", "B"), ("Hp", "B"), ("Mp", "B"), ("Ap", "B"), ("Strength", "B"), ("Magic", "B"),
        ("Defense", "B"), ("ArmorSlotMax", "B"), ("AccessorySlotMax", "B"), ("ItemSlotMax", "B"), ("Items", "58H")]
SUMN = [("Command", "H"), ("Item", "H"), ("Entity1", "I"), ("Entity2", "I"), ("LimitCommand", "H"), (None, "50x")]
LVUP = [("Exp", "i"), ("Strength", "B"), ("Magic", "B"), ("Defense", "B"), ("Ap", "B"), ("SwordAbility", "H"),
        ("ShieldAbility", "H"), ("StaffAbility", "H"), (None, "2x")]
# boss fix wave A1 (Sora's HP from his level): the bonus levels and the battle levels (PUBLIC OpenKH Bons / Btlv; 16- and
# 32-byte records after the version/count header: bons v2 179 rows = 8 + 179 x 16 = 2872, btlv v1 20 rows = 648, DATA)
BONS = [("RewardId", "B"), ("CharacterId", "B"), ("HpIncrease", "B"), ("MpIncrease", "B"), ("DriveGaugeUpgrade", "B"),
        ("ItemSlotUpgrade", "B"), ("AccessorySlotUpgrade", "B"), ("ArmorSlotUpgrade", "B"), ("BonusItem1", "H"),
        ("BonusItem2", "H"), (None, "4x")]
BTLV = [("Id", "i"), ("ProgressFlag", "i"), ("Levels", "19B"), (None, "5x")]
# what an enemy leaves (mobs T6; PUBLIC OpenKH Przt; checked on the PC's and the disc's file: v2, 184 rows, 8 + 184 x 24 = 4424 = the entry size; the counts are
# the nine kinds of EXE in order, read by EXE)
PRZT = [("Id", "H"), ("SmallHp", "B"), ("BigHp", "B"), ("BigMunny", "B"), ("MediumMunny", "B"), ("SmallMunny", "B"), ("SmallMp", "B"),
        ("BigMp", "B"), ("SmallDrive", "B"), ("BigDrive", "B"), (None, "x"), ("Item1", "H"), ("Item1Percent", "H"), ("Item2", "H"),
        ("Item2Percent", "H"), ("Item3", "H"), ("Item3Percent", "H")]
FMLV_COLS = ["Form", "Level", "Growth", "Ability", "Exp"]
PRTY = ["WalkSpeed", "RunSpeed", "JumpHeight", "TurnSpeed", "HangHeight", "HangMargin", "StunTime", "MpChargeTime",
        "UpDownSpeed", "DashSpeed", "Acceleration", "Brake", "Subjective"]
FMAB = ["HighJumpHeight", "AirDodgeHeight", "AirDodgeSpeed", "AirSlideTime", "AirSlideSpeed", "AirSlideBrake",
        "AirSlideStopBrake", "AirSlideInvulnerableFrames", "GlideSpeed", "GlideFallRatio", "GlideFallHeight",
        "GlideFallMax", "GlideAcceleration", "GlideStartHeight", "GlideEndHeight", "GlideTurnSpeed",
        "DodgeRollInvulnerableFrames"]
# SSTM lists the 97 settings as they follow each other in the file; these are the whole-number ones
SSTM_INT = {"MagicCode", "Unknown", "AntiFormDriveCount", "AntiFormSubCount", "FinalFormSubCount",
            "DriveBerserkAttack", "ComboDamageUp", "ReactionDamageUp", "Defender", "ElementUp", "ItemUp",
            "DefenseMasterRatio"}
SSTM = ["MagicCode", "Unknown", "CeilingStop", "CeilingDisableCommandTime", "HangRangeH", "HangRangeL", "HangRangeXZ",
        "FallMax", "BlowBrakeXZ", "BlowMinXZ", "BlowBrakeUp", "BlowUp", "BlowSpeed", "BlowToHitBack", "HitBack",
        "HitBackSmall", "HitBackToJump", "FlyBlowBrake", "FlyBlowStop", "FlyBlowUpAdjust", "MagicJump", "LockOnRange",
        "LockOnReleaseRange", "StunRecovery", "StunRecoveryHp", "StunRelax", "DriveEnemy", "ChangeTimeEnemy",
        "DriveTime", "DriveTimeRelax", "ChangeTimeAddRate", "ChangeTimeSubRate", "MpDriveRate", "MpToMpDrive",
        "SummonTimeRelax", "SummonPrayTime", "SummonPrayTimeSkip", "AntiFormDriveCount", "AntiFormSubCount",
        "AntiFormDamageRate", "FinalFormRate", "FinalFormMulRate", "FinalFormMaxRate", "FinalFormSubCount",
        "AttackDistanceToSpeed", "AlCarpetDashInner", "AlCarpetDashDelay", "AlCarpetDashAcceleration",
        "AlCarpetDashBrake", "LkDashDriftInner", "LkDashDriftTime", "LkDashAccelerationDrift",
        "LkDashAccelerationStop", "LkDashDriftSpeed", "LkMagicJump", "MickeyChargeWait", "MickeyDownRate",
        "MickeyMinRate", "LmSwimSpeed", "LmSwimControl", "LmSwimAcceleration", "LmDolphinAcceleration",
        "LmDolphinSpeedMax", "LmDolphinSpeedMin", "LmDolphinSpeedMaxDistance", "LmDolphinSpeedMinDistance",
        "LmDolphinRotationMax", "LmDolphinRotationDistance", "LmDolphinRotationMaxDistance",
        "LmDolphinDistanceToTime", "LmDolphinTimeMax", "LmDolphinTimeMin", "LmDolphinNearSpeed",
        "DriveBerserkAttack", "MpHaste", "MpHastera", "MpHastega", "DrawRange", "ComboDamageUp", "ReactionDamageUp",
        "DamageDrive", "DriveBoost", "FormBoost", "ExpChance", "Defender", "ElementUp", "DamageAspir", "HyperHeal",
        "CombinationBoost", "PrizeUp", "LuckUp", "ItemUp", "AutoHeal", "SummonBoost", "DriveConvert", "DefenseMaster",
        "DefenseMasterRatio"]


class TableError(ValueError):
    pass


def _layout(fields):
    fmt = "<" + "".join(code for _n, code in fields)
    return struct.Struct(fmt)


def _record(fields, st, data, off):
    vals = list(st.unpack_from(data, off))
    out = []
    for name, code in fields:
        if name is None:
            continue
        if code.endswith("s"):
            out.append(vals.pop(0).split(b"\0", 1)[0].decode("ascii", "replace"))
        elif code[:-1].isdigit():
            n = int(code[:-1])
            out.append(vals[:n])
            del vals[:n]
        else:
            v = vals.pop(0)
            out.append(float(v) if code == "f" else v)
    return out


def _cols(fields):
    return [n for n, _c in fields if n is not None]


def _table(data, fields, start=0):
    """Version/count header (2 x int32) then count records. -> (rows, end offset)."""
    if len(data) < start + 8:
        raise TableError("table header missing")
    count = struct.unpack_from("<i", data, start + 4)[0]
    st = _layout(fields)
    end = start + 8 + count * st.size
    if count < 0 or end > len(data):
        raise TableError("table of %d records of %d bytes does not fit in %d bytes" % (count, st.size, len(data)))
    rows = [_record(fields, st, data, start + 8 + i * st.size) for i in range(count)]
    return rows, end


def plain(fields):
    def read(data):
        rows, _end = _table(data, fields)
        return {"cols": _cols(fields), "rows": rows}
    return read


def read_item(data):
    items, end = _table(data, ITEM)
    stats, _end = _table(data, STAT, end)
    return {"item_cols": _cols(ITEM), "items": items, "stat_cols": _cols(STAT), "stats": stats}


def read_fmlv(data):
    rows, _end = _table(data, [("b0", "B"), ("Growth", "B"), ("Ability", "H"), ("Exp", "i")])
    return {"cols": list(FMLV_COLS), "rows": [[r[0] >> 4, r[0] & 15, r[1], r[2], r[3]] for r in rows]}


def read_lvup(data):
    count = struct.unpack_from("<i", data, 4)[0]
    if count < 0 or 8 + 4 * count > len(data):
        raise TableError("lvup: bad count %d" % count)
    offs = struct.unpack_from("<%di" % count, data, 8)
    st = _layout(LVUP)
    chars = {}
    for i, o in enumerate(offs):
        if o == 0:
            continue
        base = o * 4
        if base < 0 or base + 4 > len(data):
            raise TableError("lvup: character %d starts outside the table" % i)
        n = struct.unpack_from("<i", data, base)[0]
        if n < 0 or base + 4 + n * st.size > len(data):
            raise TableError("lvup: character %d does not fit" % i)
        chars[str(i)] = [_record(LVUP, st, data, base + 4 + k * st.size) for k in range(n)]
    return {"chars": chars, "cols": _cols(LVUP)}


def _offset_table(data, nfloat):
    count = struct.unpack_from("<i", data, 0)[0]
    if count < 0 or 4 + 4 * count > len(data):
        raise TableError("bad offset table count %d" % count)
    offs = struct.unpack_from("<%di" % count, data, 4)
    order, rows = {}, []
    for o in offs:
        if o != 0 and o not in order:
            if o + 4 * nfloat > len(data):
                raise TableError("record at offset %d needs %d bytes, the table has only %d" % (o, 4 * nfloat, len(data)))
            order[o] = len(rows)
            rows.append([float(v) for v in struct.unpack_from("<%df" % nfloat, data, o)])
    return offs, order, rows


def read_prty(data):
    offs, order, rows = _offset_table(data, len(PRTY))
    return {"cols": list(PRTY), "moveset": [[i, order[o] if o != 0 else -1] for i, o in enumerate(offs)],
            "rows": rows}


def read_fmab(data):
    _offs, _order, rows = _offset_table(data, len(FMAB))
    return {"cols": list(FMAB), "rows": rows}


def read_sstm(data):
    if len(data) < 4 * len(SSTM):
        raise TableError("sstm too short")
    out = {}
    for i, name in enumerate(SSTM):
        if name in SSTM_INT:
            out[name] = struct.unpack_from("<i", data, 4 * i)[0]
        else:
            out[name] = float(struct.unpack_from("<f", data, 4 * i)[0])
    return {"sstm": out}


BATTLE, SYSTEM = "00battle.bin", "03system.bin"

# where each output table lives: KH2 file, the BAR entries to open in turn, the function that decodes the last one
TABLES = {
    # what Sora and his forms are
    "plrp": (BATTLE, ("plrp",), plain(PLRP)),
    "lvup": (BATTLE, ("lvup",), read_lvup),
    "fmlv": (BATTLE, ("fmlv",), read_fmlv),
    "bons": (BATTLE, ("bons",), plain(BONS)),
    "btlv": (BATTLE, ("btlv",), plain(BTLV)),
    # what a beaten enemy leaves
    "przt": (BATTLE, ("przt",), plain(PRZT)),
    # how they move
    "prty": (SYSTEM, ("pref", "prty"), read_prty),
    "fmab": (SYSTEM, ("pref", "fmab"), read_fmab),
    "sstm": (SYSTEM, ("pref", "sstm"), read_sstm),
    # what they can do
    "atkp": (BATTLE, ("atkp",), plain(ATKP)),
    "magc": (BATTLE, ("magc",), plain(MAGC)),
    "limt": (BATTLE, ("limt",), plain(LIMT)),
    "sumn": (BATTLE, ("sumn",), plain(SUMN)),
    "cmd": (SYSTEM, ("cmd",), plain(CMD)),
    "item": (SYSTEM, ("item",), read_item),
}


def payload(data, path):
    for name in path:
        nxt = bar.entry(data, name)
        if nxt is None:
            raise TableError("no BAR entry %s" % "/".join(path))
        data = nxt
    return data


def read(name, data):
    """name: a TABLES key; data: the bytes of its source file. -> the table dict (without _meta)."""
    _f, path, reader = TABLES[name]
    return reader(payload(data, path))


def meta(name):
    f, path, _r = TABLES[name]
    return {"src": " ".join((f,) + path), "what": "KH2's %s table from the player's own KH2 FM files" % name}
