"""The English words of a HUD bake from the PS2 disc. The supported disc is the Japanese Final Mix: its own text is Japanese, the
mod's menus are English. Names are the abilities' public English names (as core/abil.lua and the guides use them); the help
lines are our own short words, not KH2's text. builder/hud/disc.py's font sheet draws them with the disc's letters.

  encode(text) -> KH2 international codes (builder/gmod/huddata.py labels[].codes); {jump} {square} {stick} {l1} {r1} = the
                  button KH2's texts name there (core/glyph.lua text_cells), {indent} = the PC's empty cell before "Equip"
"""
import re

TOKENS = {"jump": (0x09, 0xdb), "square": (0x09, 0xde), "stick": (0x09, 0xe8), "l1": (0x09, 0xe2), "r1": (0x09, 0xe3),
          "indent": (0x73,)}
SIGNS = {" ": 0x01, "\n": 0x02, "+": 0x2b, "!": 0x48, "?": 0x49, "%": 0x4a, "/": 0x4b, ".": 0x4f, ",": 0x50, ":": 0x52,
         "(": 0x5a, ")": 0x5b, "-": 0x66, "&": 0x86, "'": 0xee}

LABELS = {   # keys of pieces.LABELS
    "cmd_attack": "Attack", "cmd_magic": "Magic", "cmd_items": "Items", "cmd_drive": "Drive",
    "form_revert": "Revert", "form_valor": "Valor Form", "form_wisdom": "Wisdom Form", "form_master": "Master Form",
    "form_final": "Final Form", "form_anti": "Antiform", "form_limit": "Limit Form",
    "camp_abilities": "Abilities", "abil_action": "Action", "abil_growth": "Growth", "abil_support": "Support",
    "abil_weapons": "Weapons", "abil_none": "No abilities here.", "abil_dont_equip": "{indent}Don't Equip",
    "abil_equip": "{indent}Equip", "abil_help_dont_equip": "Take this ability off.", "abil_help_equip": "Put this ability on.",
    "abil_switch": "{l1}{r1}Switch", "stat_ap": "AP",
}

_JUMP = "Hold {jump} to jump higher\nand reach new heights."
_RUN = "Press {square} while pushing {stick} to dash\nacross the ground."
_AIR = "Press {jump} in midair to jump\nonce more."
_ROLL = "Press {square} while pushing {stick} to roll\nclear of enemy attacks."


def _levels(first, name, help_):
    return {first + i: (f"{name} {t}", help_) for i, t in enumerate(("LV1", "LV2", "LV3", "MAX"))}


ABILITIES = {   # 03system item id -> (name, help)
    137: ("Upper Slash", "Launch an enemy into the air with\na rising slash in the middle of a combo."),
    158: ("Aerial Recovery", "Press {jump} to catch yourself in midair\nafter an enemy knocks you away."),
    162: ("Combo Plus", "Extend your ground combos\nby one more hit."),
    163: ("Air Combo Plus", "Extend your air combos\nby one more hit."),
    198: ("Trinity Limit", "Spend all your MP on a storm of blows\nthat ends in a mighty lunge."),
    262: ("Slapshot", "Strike an enemy right in front of you\nwith a lightning-fast swing."),
    263: ("Dodge Slash", "Step in with a sweeping slash that\nhits the enemies around you."),
    264: ("Slide Dash", "Slide across the ground to close in on\na distant enemy and strike."),
    265: ("Guard Break", "End a ground combo with a mighty thrust\nthat breaks through an enemy's guard."),
    266: ("Explosion", "End a ground combo with a burst of magic\nthat blasts the enemies around you."),
    267: ("Finishing Leap", "End a ground combo with a leaping strike\nthat hits every enemy around you."),
    268: ("Counterguard", "Answer a blocked attack with a blow\nthat hits the enemies around you."),
    269: ("Aerial Sweep", "Leap from the ground and sweep an\nairborne enemy with a rising slash."),
    270: ("Aerial Spiral", "Spin through the air to reach\nan enemy that is far away."),
    271: ("Horizontal Slash", "Knock an enemy away with a wide slash\nin the middle of an air combo."),
    272: ("Aerial Finish", "End an air combo with a flurry of\npowerful strikes on a single enemy."),
    273: ("Retaliating Slash", "Strike back with a spinning slash\nafter an enemy knocks you away."),
    390: ("Combo Boost", "Strengthen your ground finishers the\nlonger your combo lasts."),
    391: ("Air Combo Boost", "Strengthen your air finishers the\nlonger your combo lasts."),
    392: ("Reaction Boost", "Strengthen your Reaction Commands\nso they hit enemies harder."),
    393: ("Finishing Plus", "Follow a finisher with one more\nfinisher."),
    394: ("Negative Combo", "Shorten your combos by one hit\nto reach the finisher sooner."),
    395: ("Berserk Charge", "Gain strength while your MP\nis recharging."),
    397: ("Drive Boost", "Fill the Drive Gauge faster while\nyour MP is recharging."),
    398: ("Form Boost", "Stay in your Drive Forms longer."),
    400: ("Combination Boost", "Make your Limits last longer."),
    401: ("Experience Boost", "Earn more experience from enemies\nwhile your HP is low."),
    402: ("Leaf Bracer", "Keep casting Cure even if\nan enemy hits you."),
    404: ("No Experience", "Give up all experience\nfrom defeated enemies."),
    405: ("Draw", "Pull in orbs from farther away."),
    406: ("Jackpot", "Make defeated enemies leave\nmore orbs behind."),
    408: ("Fire Boost", "Strengthen your fire magic\nso it hits enemies harder."),
    409: ("Blizzard Boost", "Strengthen your ice magic\nso it hits enemies harder."),
    410: ("Thunder Boost", "Strengthen your lightning magic\nso it hits enemies harder."),
    411: ("Item Boost", "Restore more with every\nhealing item you use."),
    412: ("MP Rage", "Recover some MP each time\nan enemy hits you."),
    413: ("MP Haste", "Shorten the wait for your MP\nto recharge."),
    414: ("Defender", "Toughen your defense while\nyour HP is low."),
    415: ("Second Chance", "Survive a deadly blow with 1 HP, as long\nas you had more than 1 left."),
    416: ("Once More", "Survive an enemy's combo with 1 HP, even\nif the next hits would defeat you."),
    421: ("MP Hastera", "Greatly shorten the wait for\nyour MP to recharge."),
    422: ("MP Hastega", "Cut the wait for your MP to recharge\nas short as it can be."),
    539: ("Combo Master", "Keep your combo going even when\nyour swings miss."),
    540: ("Drive Converter", "Make defeated enemies leave\nmore Drive orbs behind."),
    541: ("Light & Darkness", "Draw out the darkness sleeping\nin Sora when you Drive."),
    542: ("Damage Control", "Take far less damage while\nyour HP is low."),
    559: ("Flash Step", "Dash at an enemy a few steps ahead\nand strike before they can react."),
    560: ("Aerial Dive", "Leap up and strike an enemy\nthat is high and far away."),
    561: ("Magnet Burst", "End an air combo with a burst that\npulls in the enemies around you."),
    562: ("Vicinity Break", "End a ground combo with a strike that\nscatters the enemies surrounding you."),
}
ABILITIES.update(_levels(94, "High Jump", _JUMP))
ABILITIES.update(_levels(98, "Quick Run", _RUN))
ABILITIES.update(_levels(102, "Aerial Dodge", _AIR))
ABILITIES.update(_levels(564, "Dodge Roll", _ROLL))

SRC = "PUBLIC English names, help lines OURS (builder/hud/disctext.py): the disc's own text is Japanese"


def encode(text):
    out = []
    for token, ch in re.findall(r"\{(\w+)\}|(.)", text, re.S):
        if token:
            out += TOKENS[token]
        elif "A" <= ch <= "Z":
            out.append(0x2e + ord(ch) - 65)
        elif "a" <= ch <= "z":
            out.append(0x9a + ord(ch) - 97)
        elif "0" <= ch <= "9":
            out.append(0x90 + ord(ch) - 48)
        else:
            out.append(SIGNS[ch])
    return out


def plain(text):
    return re.sub(r"\{\w+\}", "", text)
