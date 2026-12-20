"""What the HUD bake takes from the user's KH2 extract, and the KH2 numbers that say where each piece sits.

Only file names, message ids, sprite / animation group ids and positions live here (references, each with its source
tag, our notes section numbers in brackets); the art, the text and the sequence tables
themselves are read from the user's files at build time (builder/hud/hudbake.py) and never committed.
"""

# ---------------------------------------------------------------- input files (relative to the KH2 extract, PC layout)
# sheets: name -> (2D file, SEQD / LAYD entry name, HD PNG of the PC release). DATA kh2_files.json (research 3.1)
SHEETS = {
    "gauge": ("kh2_first/original/field2d/us/es0field.2dd", "gaug",
              "kh2_first/remastered/field2d/us/es0field.2dd/US_es0field_2dd1.png"),
    "command": ("kh2_first/original/field2d/us/tt0command.2dd", "comw",
                "kh2_first/remastered/field2d/us/tt0command.2dd/US_tt0command_2dd0.png"),
    "camp": ("kh2_fifth/original/menu/us/camp.2ld", "camp",
             "kh2_fifth/remastered/menu/us/camp.2ld/US_camp_2ld0.png"),
}
# the target marks (s9): as SHEETS, but a build whose extract lacks them only has no marks (cl_lockmark.lua draws its own)
MARK = ("kh2_first/original/field2d/us/tt0field.2dd", "fiel",
        "kh2_first/remastered/field2d/us/tt0field.2dd/US_tt0field_2dd0.png")
# the other looks of the command menu (menu looks plan, user 2026-12-15): key -> as SHEETS. zz0 = Config's "Kingdom Hearts"
# style (EXE), the rest = KH2's world looks, <world><n>command.2dd (EXE); "command" above is tt0.
# Order = the in-game list's. Left out: eh1 (= tt1), es0 / di0 (unfinished). Files: hud/kh2_looks.json, optional
LOOKS = {k: (f"{p}/original/field2d/us/{k}command.2dd", "comw", f"{p}/remastered/field2d/us/{k}command.2dd/US_{k}command_2dd0.png")
         for k, p in ((k, "kh2_first" if k in ("tt3", "tt4") else "kh2_fifth") for k in (
             "zz0 tt5 tt4 tt3 tt2 tt1 tt6 hb0 hb1 hb2 bb0 he0 he1 al0 mu0 po0 lk0 lm0 dc0 dc1 wi0 nm0 nm1 ca0 tr0 eh0 wm0").split())}
FACE = "kh2_fifth/remastered/menu/shopface/p_ex100.bin/-0.dds"   # Sora's HP-gauge portrait (research 1.2)
FACE_ROXAS = "kh2_fifth/remastered/menu/shopface/p_ex110.bin/-0.dds"   # Roxas' (the skin); optional, sheet face_roxas
FONT_PNG = "kh2_first/remastered/msg/us/fontimage.bar/US_fontimage_bar0.png"   # sys font (fontimage.bar entry 0)
ICON_PNG = "kh2_first/remastered/msg/us/fontimage.bar/US_fontimage_bar2.png"   # icon sheet (fontimage.bar entry 2 'icon')
FONTINFO = "kh2_first/original/msg/us/fontinfo.bar"
SYSBAR = "kh2_first/original/msg/us/sys.bar"
SYSTEM = "kh2_first/original/03system.bin"
# the PS2 disc (builder/hud/disc.py): the pictures sit in the 2D files above, at the PS2's size; only these two replace PC PNGs
DISC_FACE = "kh2_fifth/original/menu/us/shopface/p_ex100.bin"   # the same portrait, 48 x 48 (the disc's menu/fm)
DISC_FACE_ROXAS = "kh2_fifth/original/menu/us/shopface/p_ex110.bin"
DISC_FONT = "kh2_first/original/msg/us/fontimage.bar"           # sys font + icons

# ---------------------------------------------------------------- font / icon cells (PS2 px; the HD sheets are x2)
FONT = {"cols": 28, "cell": [18, 24], "first": 32,
        "src": "GUESS-light: Dusklight hudbake FontCols / CellW / CellH / FontFirst (fits the 1024 x 512 HD sheet: "
               "28 x 18 x 2 = 1008); advances DATA fontinfo.bar 'sys' (one byte per cell from code 32)"}
ICON = {"cols": 21, "cell": [24, 24],
        "src": "DATA fontimage.bar 'icon' via Dusklight hudbake (21 cols of 24 PS2 px cells, HD 48 px); advances "
               "DATA KH2 FM exe icon width table (sounds recipe hud.icon_widths) when the build has it"}
BUTTONS = {   # icon sheet cells (research 1.5 "button prompts": DATA fontimage.bar via CONTROLLER_REF line 202)
    "ps_triangle": 67, "ps_cross": 68, "ps_square": 69, "ps_circle": 70,
    "xb_y": 34, "xb_a": 35, "xb_x": 36, "xb_b": 37,
}
BUTTONS_SRC = "DATA fontimage.bar 'icon' cells via CONTROLLER_REF line 202 / Dusklight hudbake labels 30-35, 42-43"

# ---------------------------------------------------------------- label text: key -> sys.bar message id
LABELS = {
    # command menu top page + Drive page (research 1.5: DATA sys.bar via Dusklight hudbake LabelNames)
    "cmd_attack": 480, "cmd_magic": 481, "cmd_items": 482, "cmd_drive": 483,
    "form_revert": 484, "form_valor": 485, "form_wisdom": 486, "form_master": 487, "form_final": 488,
    "form_anti": 489, "form_limit": 20095,
    # ability screen (research 2: camp text keys via Dusklight ours/hud/camp_text.txt; ids & 0x7fff)
    "camp_abilities": 0x044D, "abil_action": 0x32EE, "abil_growth": 0x32EF, "abil_support": 0x32F0,
    "abil_weapons": 0x32ED, "abil_none": 0x3372, "abil_dont_equip": 0x3629, "abil_equip": 0x3627,
    "abil_help_dont_equip": 0x362A, "abil_help_equip": 0x3628, "abil_switch": 0x361A, "stat_ap": 0x455E,
}
LABELS_SRC = "DATA sys.bar (ids: Dusklight hudbake LabelNames / ours/hud/camp_text.txt)"

# ability categories (03system item byte +6, kh2hud.read_abilities)
ABILITY_CATS = {0: "support", 2: "action", 3: "growth"}
ABILITY_CATS_SRC = "DATA 03system item +6; names matched to Kairi sora_abil.h categories = GUESS-light"

# ---------------------------------------------------------------- where the pieces sit (KH2's 512 x 416 HUD frame)
# Each value is a KH2 number with its tag; the game side (core/hudlayout.lua, HUD plan H1) reads them from gen/hud.lua.
PIECES = {
    "frame": {"w": 512, "h": 416, "unit_per_screen_h": 448, "wide_shift_right": 85, "wide_shift_left": -85,
              "src": "frame GUESS-light (Kairi sora_hud.c menu_draw); 1 unit = H / 448 GUESS-light (Kairi / Dusklight); "
                     "shift +-0x55 EXE via Dusklight kh2lvpanel.hpp (research 1.1)"},
    "hp": {"sheet": "gauge", "x": 455, "y": 355, "ring_sprites": [106, 107, 108], "bar_sprites": [111, 110, 112],
           "cap_sprite": 109, "disc_sprite": 127, "rim_sprite": 128, "ring_sg": [91, 92, 93, 94], "ghost_sg": [95, 96],
           "deg_per_hp": 4.5, "ring_hp": 60, "units_per_hp": 3.0, "low_frac": 0.25,
           "src": "orb centre PHH via Kairi sora_hud.c:58-60 (ag 137 (455,355)); sprites / sg DATA es0field 'gaug' via "
                  "Kairi sora_hud.c:1007-1031; lengths EXE, low EXE (guesses-ghidra 5)"},
    "drive": {"sheet": "gauge", "ag_intro": 21, "ag_idle": 23, "ag_charge": 26, "ag_fill": 25, "ag_digit0": 28,
              "digit_dx": 52, "digit_dy": -2, "ag_barup": 22, "ag_full": 20, "mask_w": 50, "mask_h": 120,
              "mask_dx": 50, "mask_dy": 100, "rad_per_point": 0.004014257,
              "src": "PHH EXE via Kairi sora_hud.c:69-76 (research 1.4)"},
    "cmenu": {"sheet": "command", "ag_back": 6, "x": 28, "y": 322, "row_step": 22, "sel_dx": 8, "ag_title": 18,
              "title_y0": 388, "row_y0": 410, "ag_row": 16, "ag_row_last": 11, "ag_row_sel": 9, "ag_icon_frame": 45,
              "ag_cursor": 20, "label_dx": 10, "label_dy": -8, "page_dx": 16,
              "icons": {"attack": 37, "magic": 41, "items": 39, "drive": 44}, "row_states": [0, 2, 5],
              "src": "EXE COMMAND_DRAW (PHH hud_kh2) via Kairi sora_hud.c:30-33, 1197-1199, 1306-1318; icons DATA via "
                     "Kairi menu_draw ICON[]; states EXE (research 1.5)"},
    "rcslot": {"sheet": "command", "ag_offered": 2, "ag_flag": 3, "ag_flash": 4, "ag_offered7": 5, "x": 36, "y0": 377,
               "row_step": 22,
               "src": "DATA comw via Kairi hudbake CmdGroups (ag 4 meaning GUESS); place Kairi sora_hud.c:1234 (research 1.6)"},
    "enemy": {"sheet": "gauge", "ag": 38, "x": 498, "y": 31, "bar_units": 199, "sg": [63, 64, 65, 66, 67, 68, 69, 70, 71],
              "ag_ghost": 41, "pip_off_sg": 67, "pip_on_sg": 68,
              "src": "DATA es0field 'gaug' sg 63-71, ag 38, 41 via Kairi sora_hud.c:998, 1019-1031, 1529; Dusklight "
                     "lockhud (research 1.8)"},
    "abil": {"sheet": "camp", "rows": 9, "head_ags": {"action": 276, "growth": 278, "support": 280, "weapons": 283},
             "row_ags": {"action": 248, "growth": 252, "support": 262, "weapons": 265}, "ap_box_ags": [272, 273, 274],
             "switch_ags": [237, 238, 239], "help_x": 150, "help_y": 352,
             "src": "EXE via Kairi sora_camp_abil.h (research 2)"},
}
