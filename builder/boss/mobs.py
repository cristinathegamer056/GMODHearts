"""Heartless and Nobodies the builder knows: data only, one row each (our notes, T3). builder/boss/roster.py puts them behind the
bosses into BOSSES: the same tools make them. The game's side of a kind is core/mobrows.lua.
A new kind = a row and its CAPTURES here, its files in kh2_bosses.json (pickboss.py MORE) + sorabuild/kit/kh2_files_ps2.json, its sharper pictures in hd/roster.py + kh2_hd.json, its sound bank in
mine_sounds.py SE_BANK, its name in tools/Build-KH2.ps1 $Mobs.

  ROWS      {name: what roster.Row wants of it}; COMMON = what no kind has: a second motion set, weapons of their own, a mission with cameras, a start scene, a voice bank
            (DATA their .a.us: no type 34; "none" = a bank nobody has)
            pkg   DATA the names in the PC packages' .hed files: only the Dusk is in kh2_first
            keep  DATA PAX: every element of the file
            loops (): none of their scripts ends a loop (DATA, sorabuild/fxrec/loopend.py: loop_end=0 for all four), and the PC recorder drops a file of which it is asked an end
                  all the same (recordall.py). Neoshadow's 8 and 10 loop: KH2 fades them out in 6 GFR when the next motion starts (DATA PAX flags 0x61 / 0x65: 0x40), no tail
            blade, capture_roots   as a boss's (roster.py). DATA their .mset: the Keyblade's half "0011" of every one of Sora's halves; Cyclone's (soldier 253) and Wind Dance's
                  (neoshadow 252) have attack windows, and Sora goes 8.4 m ahead in the one, up to 4 m high in the other. An extra: a kind can be beaten without them
  CAPTURES  {name: the slots of Sora's halves of its reaction commands}, DATA the nested entries of its .mset
"""
COMMON = dict(set2=None, hook=None, hands={}, ally_ids={}, voice="none", mission=None, fx_hands={}, loops=[], tail_late={}, start=None)

ROWS = {
    "shadow": dict(obj="M_EX020", pkg="kh2_fifth", sheets={"story": 34}, fx="mex020", keep=[2, 3, 4], blade={}),
    "dusk": dict(obj="M_EX990", pkg="kh2_first", sheets={"story": 41}, fx="mex990", keep=list(range(18)), blade={241: 6, 242: 6}),
    "soldier": dict(obj="M_EX010", pkg="kh2_fifth", sheets={"story": 33}, fx="mex010", keep=list(range(11)), blade={252: 4, 253: 7}, capture_roots=(253,)),
    "neoshadow": dict(obj="M_EX420", pkg="kh2_fifth", sheets={"story": 9}, fx="mex420", keep=list(range(2, 14)), blade={252: 7}, capture_roots=(252,)),
}
CAPTURES = {"shadow": (), "dusk": (241, 242), "soldier": (252, 253), "neoshadow": (252,)}
