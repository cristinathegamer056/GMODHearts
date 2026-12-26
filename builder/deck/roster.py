"""KH2's skateboard: the one list for the builder. The game's is addon .. core/board.lua (Board.DECKS, Board.MOTION, Board.MODES); tests/test_deck.py compares them.

DATA obj/F_TT010*.mdlx: eight files, one mesh of 8 bones and one script, another picture in each. Two of them have motions (.mset): F_TT010_SORA those with
Sora on it, F_TT010 those with Roxas. In both the rider's motion n is slot n (252 .. 270, a nested BAR: "0010" = Sora's 228 bones, "0140" = Roxas' 229) and
the board's own is slot n - 101. The sounds: one bank, se334, the same in all eight.
"""
DECKS = {"sora": "F_TT010_SORA", "roxas": "F_TT010", "he": "F_TT010_HE", "al": "F_TT010_AL", "ca": "F_TT010_CA", "nm": "F_TT010_NM", "wi": "F_TT010_WI",
         "tr": "F_TT010_TR"}   # in the order of the board model's skins
PKG = {"sora": "kh2_first", "roxas": "kh2_first"}   # the other six: kh2_fifth
MSET, MSET_ROXAS = "F_TT010_SORA", "F_TT010"
MODES = {   # name: (the rider's motion, its length in GFR, the GFR it goes back to | None = it is played once)
    "board_idle": (252, 180, 0), "board_push": (253, 50, 0), "board_roll": (254, 100, 0), "board_leana": (261, 120, 0), "board_leanb": (262, 120, 0),
    "board_jump": (255, 32, 18), "board_fall": (256, 14, 0), "board_land": (257, 48, None), "board_flip": (266, 70, None), "board_spin": (267, 50, None),
    "board_walk": (268, 48, None), "board_grab": (265, 70, None), "board_grind": (269, 120, 28), "board_stand": (270, 60, 0)}
SLOT = {n: r[0] for n, r in MODES.items()}
WHOLE = tuple(n for n, r in MODES.items() if r[2] == 0)     # these go round: their first pose is their last
OWN = 101                    # the board's motion = the rider's - this (EXE and its like: 0x99 beside 0xFE)
PARKED = ("board_parked", 0)  # its rest pose
ROLL, PUSH = 16, 17         # the two sounds a motion holds (range trigger 51: which of two channels, the sound): rolling, which has a loop of its own, and pushing off, which has none
SOUNDS = "kh2_first/remastered/obj/F_TT010.a.us/se/obj/se334"   # PC, in the main list (sorabuild kit/kh2_files.json)
SOUNDS_DISC, WAVES = "kh2_first/original/obj/F_TT010.a.us", "kh2_first/original/se/wave0000.wd"
BANK = 334


def mdlx(key):
    return "%s/original/obj/%s.mdlx" % (PKG.get(key, "kh2_fifth"), DECKS[key])


def mset(name):
    return "kh2_first/original/obj/%s.mset" % name


def outputs():
    """step `board` (builder/sorabuild/steps/bakes.py), below out/: without one of these there is no board in this build"""
    return ["board/pose.bin", "board/board_pose.bin", "board/skel.txt", "board/triggers.json"]


def extras():
    """what the step makes beside them, each on its own: a deck's mesh and picture, Roxas' own motions, the sounds"""
    return ["board/%s_model.bin" % k for k in DECKS] + ["board/roxas_pose.bin", "board/sounds.json"]
