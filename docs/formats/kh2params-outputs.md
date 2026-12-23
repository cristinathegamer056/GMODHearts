# kh2params: the params output contract

`builder/kh2params` is our own rewrite of **tvllerr's** `params_bake` (*Tears of the Keyblade*). It is **not** a
clean-room work: tvllerr's tool was the reference, we ran it and checked our output against its files, and its
`--help` text and one docstring line were seen by the writer. The output layout below is tvllerr's design.

What `Build-KH2.ps1` gets in `<Out>\params\<table>.json` for every table in its `$Params` list. This contract was worked out from:
the output files of the user's builds (`build\kh2\params`, `build\kh2-ps2{,-drive,-nosfx,-snd}\params`, all made by
the old bake), the KH2 files in `<bake>.work\kh2\kh2_first\original\{00battle,03system}.bin` (read as bytes), the
sorabake headers `<bake>.work\bakes\{sora_base,form_valor}\params.h`, and OpenKH's public type definitions
(PUBLIC, Apache-2.0: `OpenKh.Kh2/Battle/{Atkp,Fmlv,Limt,Lvup,Magc,Plrp,Sumn}.cs`,
`OpenKh.Kh2/SystemData/{Cmd,Item}.cs`, `OpenKh.Kh2/SystemData/Pref/{BasePrefTable,Fmab,Prty,Sstm}.cs`, fetched
2026-12-14 from github.com/OpenKH/OpenKh master). The old bake's source file was not opened to read it, but the
writer's contact with the old tool was wider than its output files:
- it was run as a black box four times: a missing header, an unknown table, a normal `sstm body_sora` run, and
  `--help` (its option texts were seen, and two of ours first came out nearly the same; reworded twice since);
- a text search of the repo printed one line of it, the end of a docstring (line 277, where its file lookup came from);
- its note `builder/COPIED_FROM.txt` was read; it states the "last package that has the file" lookup rule.

Every rule below was checked by a prototype that rebuilt all 14 tables of the PC build and all tables of the four
PS2 builds byte-equal to the reference files (except the `_meta.tool` value; the prototype wrote the old value to
compare the whole file).

### What still matches tvllerr's tool, and why
A review compared the first version of kh2params with the original and found passages that read nearly the same (the
file lookup, help texts, BAR entry unpack, float loop, missing-header message, header regexes, table list). They were
restructured or reworded afterwards; the git history keeps the first version. The writer did not compare the new text
with the original again. Known to match:
- Forced by byte-equal output: the JSON layout, all key names (`cols`, `rows`, `moveset`, `chars`, `item_cols`,
  `combo_src`, `defines`, `turn_lock`, ...), the column names and their order, `_meta.src` / `what` / `v`, the file
  names, the cut `KH_` / `<FORM>_` prefixes, "one row per distinct offset, in first-use order", and the rule that a
  float is the shortest decimal that gives the same float32 (so some search over 1 to 9 digits).
- Forced by the KH2 files (PUBLIC, OpenKH): the BAR and record layouts and the field names.
- Forced by sorabake's headers: the struct names `KhPtya` / `KhTurnLock`, the `combo limits ... Items:` comment, the
  folder names `sora_base` / `form_<name>`.
- Kept on purpose: the arguments `--kh2 --work --out <table>...`, the `body_<name>` table names and "the last package
  that has the file wins" (Build-KH2 was written for them and the rule is tvllerr's).

## Command line (same arguments Build-KH2 passes)
`<kit python> -I -B -m builder.kh2params --kh2 <Work>\kh2 --work <Work> --out <Tmp> <table> ...` (run with the repo
root on `sys.path`). Writes `<Tmp>\params\<table>.json` for each named table, then one line
`[kh2params] tables written to <Tmp>\params: <table> ...`. Exit 0 = all written.

## Source file lookup
A table's source file (`00battle.bin` / `03system.bin`) is `<kh2>\<pkg>\original\<file>` for the LAST package that
has it in the order `kh2_first, kh2_second, kh2_third, kh2_fourth, kh2_fifth, kh2_sixth` (a later package overrides
an earlier one, as in KH2's own package order). Evidence: the user's PC and PS2 work trees hold both files only in
`kh2_first` (PC 218320 / 109168 bytes, PS2 218320 / 109160 bytes); the override order is the plan's Review Focus 5
rule, GUESS (no build here has a second copy).

## BAR archives (PUBLIC, OpenKH "BAR"; checked on both files)
Header 16 bytes: `"BAR\x01"`, int32 entry count, 8 bytes. Entries of 16 bytes from offset 16: uint16 type, uint16
duplicate, char[4] name (NUL padded), uint32 offset, uint32 size (from the archive start). A table is the first entry
with its name. `pref` in `03system.bin` is itself a BAR (entries `plyr fmab prty sstm magi`).

Entries used: `00battle.bin`: `atkp fmlv lvup plrp bons btlv limt sumn magc`; `03system.bin`: `cmd item`, `pref/prty`,
`pref/fmab`, `pref/sstm`.

## Common table shape ("version/count" tables)
int32 version, int32 count, then `count` records of a fixed size; bytes after the last record are ignored (atkp has
277 trailing bytes). Records are little-endian; types below use struct codes (`B` uint8, `b` int8, `H` uint16, `h`
int16, `I` uint32, `i` int32, `f` float32). Column names and order = the output's `cols` = OpenKH's field names.
Rows are in file order, one output row per record, every column in record order. `f` values are floats in JSON; all
others are ints. Enum-typed OpenKH fields are written as their raw number.

| table | file / entry | record bytes | layout (column:code; `_` = padding, not output) | evidence |
|---|---|---|---|---|
| atkp | 00battle.bin atkp | 48 | SubId H, Id H, Type B, CriticalAdjust B, Power H, Team B, Element B, EnemyReaction B, EffectOnHit B, KnockbackStrength1 h, KnockbackStrength2 h, Unknown h, Flags B, RefactSelf B, RefactOther B, ReflectedMotion B, ReflectHitBack h, ReflectAction i, ReflectHitSound i, ReflectRC H, ReflectRange B, ReflectAngle b, DamageEffect B, Switch B, Interval H, FloorCheck B, DriveDrain B, RevengeDamage B, AttackTrReaction B, ComboGroup B, RandomEffect B, Kind B, HpDrain B | header `06000000 990a0000` (v6, 2713); row 0 bytes `0000 0000 01 00 c800 01 05 09 04 3200 ...` = `[0, 0, 1, 0, 200, 1, 5, 9, 4, 50, ...]`; ReflectHitSound `ffffffff` = -1 |
| cmd | 03system.bin cmd | 48 | Id H, Execute H, Argument h, SubMenu b, CmdIcon B, MessageId i, Flags I, Range f, Dir f, DirRange f, Cost B, CmdCamera B, Priority B, CmdReceiver B, Time H, Require H, Mark B, CmdAction B, ReactionCount H, DistRange H, Score H, DisableForm H, Group B, Reserve B | v2, 751 rows; row 0 `... ff 00 df810000 11000000 000080bf` = SubMenu -1, MessageId 33247, Flags 17, Range -1.0; row 2 DisableForm `4afd` = 64842 |
| plrp | 00battle.bin plrp | 128 | Id H, Character B, Hp B, Mp B, Ap B, Strength B, Magic B, Defense B, ArmorSlotMax B, AccessorySlotMax B, ItemSlotMax B, Items 58 x H (one nested list) | v1, 64 rows; the output's `Items` lists have 58 values (OpenKH declares 32 + 52 padding bytes; the output keeps all 116 bytes as 58 uint16) |
| limt | 00battle.bin limt | 64 | Id B, Character B, Summon B, Group B, FileName 32 bytes (text up to the first NUL, ASCII), SpawnId I, Command H, Limit H, World H, _ 18 | row 0 `00 05 01 00 "auron.bar"...` = `[0, 5, 1, 0, "auron.bar", 0, 82, 204, 0]` |
| magc | 00battle.bin magc | 56 | Id B, Level B, World B, _ 1, FileName 32 bytes, Item H, Command H, GroundMotion h, GroundBlend h, FinishMotion H, FinishBlend h, AirMotion h, AirBlend h, Voice b, VoiceFinisher b, VoiceSelf b, _ 1 | row 0 = `[0, 1, 0, "magic/FIRE_1.mag", 21, 49, 56, 8, 57, 8, 58, 8, 7, 11, -1]` |
| sumn | 00battle.bin sumn | 64 | Command H, Item H, Entity1 I, Entity2 I, LimitCommand H, _ 50 | row 0 `bf01 7f01 c8060000 00000000 1102` = `[447, 383, 1736, 0, 529]` |
| bons | 00battle.bin bons | 16 | RewardId B, CharacterId B, HpIncrease B, MpIncrease B, DriveGaugeUpgrade B, ItemSlotUpgrade B, AccessorySlotUpgrade B, ArmorSlotUpgrade B, BonusItem1 H, BonusItem2 H, _ 4 | v2, 179 rows (8 + 179 x 16 = 2872 = the entry size); PUBLIC OpenKH Bons; boss fix wave A1 (`builder/gmod/soralevel.py`: Sora's HP per level) |
| btlv | 00battle.bin btlv | 32 | Id i, ProgressFlag i, Levels 19 x B (one nested list: the worlds in OpenKH Btlv order ZZ ES TT DI HB BB HE AL MU PO LK LM DC WI NM WM CA TR EH), _ 5 | v1, 20 rows (8 + 20 x 32 = 648); row Id 0 EH = 49; PUBLIC OpenKH Btlv; boss fix wave A1 |
| fmlv | 00battle.bin fmlv | 8 | byte 0 = Form (high 4 bits) and Level (low 4 bits), Growth B, Ability H, Exp i; output columns `Form, Level, Growth, Ability, Exp` | row 0 `01 00 0000 06000000` = `[0, 1, 0, 0, 6]` (OpenKH Fmlv: FormId = bits 4..7, FormLevel = bits 0..3 of Unk0) |

### item (03system.bin item): two version/count tables back to back
`items` (24-byte records: Id H, Type B, Flag0 B, Flag1 B, Rank B, StatEntry H, Name H, Description H, ShopBuy H,
ShopSell H, Command H, Slot H, Picture h, Icon1 B, Icon2 B) then, right after the last item record, `stats` (16-byte
records: Id H, Ability H, Attack B, Magic B, Defense B, AbilityPoints B, Unknown08 B, FireResistance B, IceResistance B,
LightningResistance B, DarkResistance B, Unknown0d B, GeneralResistance B, Unknown B). Output keys `item_cols`,
`items`, `stat_cols`, `stats`. Evidence: v6 535 items (8 + 535 x 24 = 12848), then v0 151 stats (12848 + 8 + 151 x 16
= 15272 = the entry size).

### lvup (00battle.bin lvup)
int32 version (2), int32 count (14), then `count` int32 offsets in 4-byte units from the table start; 0 = no
character. At `offset * 4`: int32 level count, then that many 16-byte levels: Exp i, Strength B, Magic B, Defense B,
Ap B, SwordAbility H, ShieldAbility H, StaffAbility H, _ 2. Output: `chars` = { "<index>" (the offset's index, as a
string): [level rows] } for each non-zero offset, `cols` = the 8 names. Evidence: offsets `0, 16, 413, ...`, index 0
absent from the output, keys "1".."13" with 99 levels each; `16 x 4 = 64` = 8 + 14 x 4.

### Pref offset tables: prty and fmab (03system.bin pref/prty, pref/fmab)
int32 count, then `count` int32 byte offsets from the table start (0 = none), records of 13 (prty) / 17 (fmab)
float32 at those offsets. Records are taken once per distinct non-zero offset in the order the offsets first appear;
`rows` = those records (all floats). prty also writes `moveset` = `[[i, row index or -1], ...]` for every offset
index i (the NeoMoveset index; offset 0 -> -1). Columns: prty `WalkSpeed RunSpeed JumpHeight TurnSpeed HangHeight
HangMargin StunTime MpChargeTime UpDownSpeed DashSpeed Acceleration Brake Subjective`; fmab `HighJumpHeight
AirDodgeHeight AirDodgeSpeed AirSlideTime AirSlideSpeed AirSlideBrake AirSlideStopBrake AirSlideInvulnerableFrames
GlideSpeed GlideFallRatio GlideFallHeight GlideFallMax GlideAcceleration GlideStartHeight GlideEndHeight GlideTurnSpeed
DodgeRollInvulnerableFrames`. Evidence: prty count 70, offsets `0, 0x11c, 0x150, ...` (52-byte steps), 33 rows,
`moveset[0] = [0, -1]`, `moveset[1] = [1, 0]`; 4 + 70 x 4 = 284 = the first record; fmab count 5, offsets from 0x18,
5 rows of 17.

### sstm (03system.bin pref/sstm)
97 consecutive 4-byte fields in OpenKH `Sstm` order (`MagicCode, Unknown, CeilingStop, ... DefenseMaster,
DefenseMasterRatio`); int32 for `MagicCode Unknown AntiFormDriveCount AntiFormSubCount FinalFormSubCount
DriveBerserkAttack ComboDamageUp ReactionDamageUp Defender ElementUp ItemUp DefenseMasterRatio`, float32 for the rest.
Output: `{"sstm": {name: value}}` (97 keys). Evidence: entry size 388 = 97 x 4; output `AntiFormDriveCount: 5` (int),
`AlCarpetDashInner: 0.8660254` (float).

## body_<name> (from `<work>\bakes\<dir>\params.h`)
- Folder: `sora` -> `sora_base`, any other body -> `form_<name>` (`body_valor` -> `bakes/form_valor/params.h`).
- `body` = the name; `header` = `bakes/<dir>/params.h`.
- `defines`: every line `#define NAME <number>[f]` with an optional `// comment` and nothing else (expressions such as
  `RB_* (1u << n)` and `PTYA_AIR (1u << 0)` are skipped). The name loses a leading `KH_`, else a leading
  `<NAME-UPPER>_` (`VALOR_`); other names stay (`MSLOT_IDLE`, `PTYA_LOCK`). A number with `.`, an exponent or an `f`
  suffix is a float, else an int (`MSLOT_ROLL -1` -> -1). Evidence: body_sora `G: 0.40816` from `#define KH_G
  0.40816f`, `PTYA_ENTRY_AIR: 9`, no `RB_*` keys, no `PTYA_AIR`; body_valor `PTYA_N: 15` from `VALOR_PTYA_N`.
- `ptya`: `{"cols": <KhPtya field names>, "rows": [...]}` from the first `static const KhPtya <x>[...] = { {..}, .. };`
  array, one row per `{...}`, each value an int or float as above, in header order. `turn_lock` the same with
  `KhTurnLock`. Field names = the `typedef struct { ... } KhPtya;` / `KhTurnLock` declarations (`uint8_t id, type;
  int8_t sub, combo_offset; ...` -> `id, type, sub, combo_offset, ...`, so `near_`, `far_` keep their underscore).
  A header without the typedefs (`form_valor` includes `sora_params.h`) takes them from `bakes/sora_base/params.h`.
- `combo_src`: only when a comment line `// combo limits ... in <text> Items: ...` exists: `<text>` (body_valor:
  `plrp Character 0x81 Id 0`; body_sora has none and no key).
- **Combo limits come from the form's own plrp row.** KH2: base 3 ground / 3 air / 1 finisher, + 1 ground per Combo
  Plus (item 162) and + 1 air per Air Combo Plus (163) in the form's plrp row (00battle.bin plrp, Id 0). sorabake does
  that count and writes `COMBO_*` + the comment above; kh2params copies them and does not count again. So the row must be
  named per form in `builder/sorabuild/steps/bakes.py` `FORMS[..]["plrp"]` (without it sorabake takes Valor's 0x81):
  valor 0x81, wisdom 0x82, limit 0x83, master 0x84, final 0x85, anti 0x86 (`test_tree.py` `test_form_plrp_rows`).
  Wisdom's row has neither item: 3 / 3 / 1 (with Valor's row it would have said 4 / 4 / 1).
- `_meta.src` = `work/bakes/<dir>/params.h`; `_meta.what` = `<name>'s numbers (prty / ptya / turn_lock / combo
  limits) from the kit's bake of the player's KH2`.

## JSON layout (from the bytes of every reference file)
- UTF-8, LF line ends, a final `\n`; ASCII only (`\uXXXX` escapes otherwise; none occur).
- Dict keys sorted (byte order: `_meta` before lowercase keys); `": "` after a key, `", "` between inline items.
- A dict is written over lines with an indent of 1 space per level. A list is written over lines (one element per
  line) only when it is non-empty and every element is a list; every other list is inline (`"cols": ["Id", ...]`,
  each row `[0, 1, 20, ..., [0, 0, ...]]` with plrp's nested `Items` inline).
- Numbers: ints as decimal; floats as the shortest decimal that reads back as the same float32, in Python's float repr
  style (`0.8660254`, `60.0`, `-1.0`, `1e-07`). Header floats are parsed text, then written the same way
  (`0.261799`).
- `_meta` = `{"src": <file + BAR path, e.g. "03system.bin pref sstm", "00battle.bin atkp">, "tool": <the tool's
  name>, "v": 1, "what": "KH2's <table> table from the player's own KH2 FM files"}`. The old files have `"tool":
  "tools/sora/kh2bake/params_bake.py"`; ours writes `"builder/kh2params"` (the only allowed difference).

## Errors
- Observed (black box, old bake, `body_wisdom` with no header): the line `[params_bake] body wisdom:
  bakes/form_wisdom/params.h missing (the step form_wisdom did not run?)` and exit 1. kh2params says
  `[kh2params] body wisdom: no header at bakes/form_wisdom/params.h; the form_wisdom bake has to finish first` and
  exits 2 (plan: a bad-input exit), writing no file for the run.
- Observed: an unknown table name was skipped silently (`0 files`, exit 0). kh2params exits 2 `[kh2params] unknown
  table: <name>` instead (Build-KH2 only passes known names).
- An unusable body header: exit 2 with one line `[kh2params] body <name>: bakes/<dir>/params.h: <why>`, nothing
  written. Refused: no `KhPtya` or `KhTurnLock` array, no rows in one, no field names for it, a row of another width or
  with a value that is not a finite number, text in an array that is not a row, a `#define` whose value is neither a
  number nor a `(...)` expression, and a form header with no plrp row behind its combo limits (sorabake's guessed
  fallback). sorabake itself writes a `{0, 0, 0, 0}` row when a body has no turn_lock window, so "no rows" is an error.
- A missing source file / BAR entry / a record that runs past its entry: exit 2 with one `[kh2params] <table>: ...`
  line, nothing written.
