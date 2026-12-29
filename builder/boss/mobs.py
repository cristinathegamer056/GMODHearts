"""Heartless and Nobodies the builder knows: data only, one row each (our notes, T3). builder/boss/roster.py puts them behind the
bosses into BOSSES: the same tools make them. The game's side of a kind is core/mobrows.lua.
A new kind = a row and its CAPTURES here, its files in kh2_bosses.json (pickboss.py MORE) + sorabuild/kit/kh2_files_ps2.json, its sharper pictures in hd/roster.py + kh2_hd.json, its sound bank in
mine_sounds.py SE_BANK, its name in tools/Build-KH2.ps1 $Mobs.

  ROWS      {name: what roster.Row wants of it}; COMMON = what no kind has: a second motion set, weapons of their own, a mission with cameras, a start scene, a voice bank
            (DATA their .a.us: no type 34; "none" = a bank nobody has)
            pkg   DATA the names in the PC packages' .hed files: only the Dusk is in kh2_first
            keep  DATA PAX: every element of the file
            loops only what a script ends itself (DATA, sorabuild/fxrec/loopend.py: loop_end=1): the Armored Knight's 17 and the Samurai's 17. The PC recorder drops a file of which it
                  is asked an end that no script gives (recordall.py). The other loops (Neoshadow's 8 and 10, the Large Body's 6, 7, 9, 10, the Hook Bat's 9, the Dancer's 12 to 14)
                  have no tail here
            blade, capture_roots   as a boss's (roster.py). DATA their .mset: the Keyblade's half "0011" of every one of Sora's halves; Cyclone's (soldier 253) and Wind Dance's
                  (neoshadow 252) have attack windows, and Sora goes 8.4 m ahead in the one, up to 4 m high in the other. An extra: a kind can be beaten without them
            blade_se   as a boss's: DATA 00battle atkp 148, 603 name 500011, which no swing of Sora's has
            played     the trails (PPP 241) which the recorder did not get right and the rule of gmod/fxtrail.py therefore leaves (its WARNING lines): the Hook Bat's 11, the way
                       of its body in Bat Cry; the Dancer's 4 and 5 (motions 206, 207)
  CAPTURES  {name: the slots of Sora's halves of its reaction commands}, DATA the nested entries of its .mset. The Large Body's 241 and 242 are the same motions as 255 and 254 and its
            script starts neither (DATA): left out, a sequence on every body of Sora's costs memory. The Creeper has no command
            The Aerial Knocker's 252 to 254 (Rapid Blow) are for Sora as a LION: their names are 0200 and 0201 (everybody else's 0010 and 0011) and they move 133 bones, as many as P_LK100
            has (P_EX100: 228). There is none for his own body: left out, nobody is offered that command. builder/boss/bossbake.py refuses a half for another body
  SHRINKS   those whose bones their motions make so small that the parts vanish (scale 0 to 0.05: the Creeper changes its shape so): gmod/actor.py takes every triangle down with its
            bones instead of switching it off as a whole
"""
COMMON = dict(set2=None, hook=None, hands={}, ally_ids={}, voice="none", mission=None, fx_hands={}, loops=[], tail_late={}, start=None)

ROWS = {
    "shadow": dict(obj="M_EX020", pkg="kh2_fifth", sheets={"story": 34}, fx="mex020", keep=[2, 3, 4], blade={}),
    "dusk": dict(obj="M_EX990", pkg="kh2_first", sheets={"story": 41}, fx="mex990", keep=list(range(18)), blade={241: 6, 242: 6}),
    "soldier": dict(obj="M_EX010", pkg="kh2_fifth", sheets={"story": 33}, fx="mex010", keep=list(range(11)), blade={252: 4, 253: 7}, capture_roots=(253,)),
    "neoshadow": dict(obj="M_EX420", pkg="kh2_fifth", sheets={"story": 9}, fx="mex420", keep=list(range(2, 14)), blade={252: 7}, capture_roots=(252,)),
    # the update of eight (our notes)
    "largebody": dict(obj="M_EX050", pkg="kh2_fifth", sheets={"story": 35}, fx="mex050", keep=list(range(17)), blade=dict.fromkeys(range(252, 257), 7), capture_roots=(253, 254, 255),
                      blade_se=(11,)),
    "hookbat": dict(obj="M_EX520", pkg="kh2_fifth", sheets={"story": 56}, fx="mex520", keep=list(range(12)), blade={252: 7}, capture_roots=(252,), played=(11,)),
    "knocker": dict(obj="M_EX780", pkg="kh2_fifth", sheets={"story": 81}, fx="mex780", keep=list(range(13)), blade={}),
    "thruster": dict(obj="M_EX660", pkg="kh2_fifth", sheets={"story": 38}, fx="mex660", keep=list(range(8)), blade={252: 7, 253: 7}, capture_roots=(252, 253),
                     blade_se=(11,)),
    "knight": dict(obj="M_EX760", pkg="kh2_fifth", sheets={"story": 36}, fx="mex760", keep=list(range(19)), loops=[17], blade={252: 7, 253: 7, 254: 7}),
    "creeper": dict(obj="M_EX880", pkg="kh2_fifth", sheets={"story": 52}, fx="mex880", keep=list(range(9)), blade={}),
    "samurai": dict(obj="M_EX910", pkg="kh2_fifth", sheets={"story": 46}, fx="mex910", keep=list(range(18)), loops=[17], blade={252: 7, 253: 7}),
    "dancer": dict(obj="M_EX930", pkg="kh2_fifth", sheets={"story": 48}, fx="mex930", keep=list(range(18)), blade={252: 7}, capture_roots=(252,), played=(4, 5)),
}
CAPTURES = {"shadow": (), "dusk": (241, 242), "soldier": (252, 253), "neoshadow": (252,), "largebody": (252, 253, 254, 255, 256), "hookbat": (252,), "knocker": (),
            "thruster": (252, 253), "knight": (252, 253, 254), "creeper": (), "samurai": (252, 253), "dancer": (252,)}
SHRINKS = ("creeper",)
