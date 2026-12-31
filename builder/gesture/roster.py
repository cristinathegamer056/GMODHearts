"""The twelve gestures: which cutscene motions of KH2 each is made of. The one list for the builder; the ids are the plan's frozen names (core/gesture.lua Gesture.LIST).

DATA anm/<world>/p_ex100/<file>.anb: a BAR with one motion for Sora's 228 bones, 30 frames a second, no sounds, voices or faces; the bytes are the same on the PC
and on the PS2 disc. Lengths and loop points are not written here: the step reads them in the motion's own head (join.py).
"""
FILES = {   # file: (package of the PC version, world)
    "EWI11104E": ("kh2_third", "wi"), "EMU10103E": ("kh2_third", "mu"), "EHE30102E": ("kh2_second", "he"), "EHE21707E": ("kh2_second", "he"),
    "EEX00018E": ("kh2_second", "ex"), "EWI10401E": ("kh2_third", "wi"), "ETR10205E": ("kh2_third", "tr"), "ETR10206E": ("kh2_third", "tr"),
    "EHB20803E": ("kh2_second", "hb"), "EDC10407E": ("kh2_second", "dc"), "EPO00001E": ("kh2_third", "po"), "EPO00002E": ("kh2_third", "po"),
    "EPO00004E": ("kh2_third", "po"), "EPO00005E": ("kh2_third", "po"), "EPO00006E": ("kh2_third", "po"), "EPO00008E": ("kh2_third", "po"),
    "EES99701E": ("kh2_second", "es"), "EEX00001C": ("kh2_second", "ex"), "EEX00016A": ("kh2_second", "ex")}
# no gestures: how he stands, and goes into his stance, when a member of the Organization comes and goes (D-BOSS-604, boss/scenes.py): sequence: file
SCENE = {"gs_scene_stand": "EEX00001C", "gs_scene_guard": "EEX00016A"}
SLOT = {f: i for i, f in enumerate(FILES)}   # its place in the mset the step makes
# what KH2 does at a motion's end, by its head's return frame (DATA); a file not named is played once.
#   point: it goes back into its middle    whole: to its start    stay: he stands still in the last pose (it "goes back" to its end)
HOW = {"EHE30102E": "point", "EWI10401E": "point", "EPO00002E": "whole", "EPO00006E": "whole", "EES99701E": "whole", "ETR10206E": "stay", "EDC10407E": "stay"}


def _g(blend_in, blend_out, *files):
    return {"files": files, "blend_in": blend_in, "blend_out": blend_out}


# Cross-fades in GFR: 8 and 16 are KH2's two (EXE). Which one a gesture gets is ours (GUESS): 8 where the motion begins
# or ends in his standing pose (DATA, within 7.4 cm), 16 where it does not or where it is broken off in another pose
GESTURES = {   # id: the parts in order (None: the only one; a `point` file is cut in two by gmod/gestures.py)
    "wave": _g(8, 8, (None, "EWI11104E")), "hi": _g(8, 8, (None, "EMU10103E")), "cheer": _g(16, 16, (None, "EHE30102E")), "victory": _g(8, 16, (None, "EHE21707E")),
    "relax": _g(8, 8, (None, "EEX00018E")), "arms": _g(8, 16, (None, "EWI10401E")), "think": _g(8, 16, ("in", "ETR10205E"), ("loop", "ETR10206E")),
    "shrug": _g(8, 8, (None, "EHB20803E")), "look": _g(8, 16, (None, "EDC10407E")),
    "breath": _g(8, 16, ("in", "EPO00001E"), ("loop", "EPO00002E"), ("out", "EPO00004E")),
    "crouch": _g(8, 16, ("in", "EPO00005E"), ("loop", "EPO00006E"), ("out", "EPO00008E")), "sit": _g(16, 16, (None, "EES99701E"))}
PREFIX = "gs_"          # his sequences: gs_<id>, gs_<id>_in / _loop / _out
LOOPS = ("gs_cheer_loop", "gs_arms_loop", "gs_breath_loop", "gs_crouch_loop", "gs_sit")   # those that go round: their first pose is their last
OUTPUTS = ["gestures/pose.bin", "gestures/motions.json"]     # step `gestures`, below out/


def path(f):
    return "%s/original/anm/fm/%s/p_ex100/%s.anb" % (*FILES[f], f)


def disc_path(f):
    w = FILES[f][1]
    return "%s/anm/%s/p_ex100/%s.anb" % ("KH2" if w == "ex" else "000" + w, w, f)
