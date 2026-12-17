-- FIXTURE for tests/test_hudgen.lua: gen/looks/wm0.lua as builder/gmod/huddata.py writes it for the MADE-UP KH2 extract of
-- builder/tests/hudfix.py (no KH2 bytes, names or numbers from game files: invented rects, ids and text). The real
-- gen/looks/wm0.lua is git-ignored. Regenerate: <kit python> -I builder/tests/test_gmod_huddata.py --regen
return {
key="wm0",
seqs={command={agroups={[0]={0,1,0,0,0,10,0,0,0,0,0}},anims={[0]={269168,0,0,10,5,5,-3,-3,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,1,0,1,1,1,0,0,0,0,0,0,0,8421504,2155905152}},parts={[0]={0,0,32,16,0}},sgroups={[0]={0,1}},sheet="command",sprites={[0]={0,0,32,16,0,0,2155905152,2155905152,2155905152,2155905152}}}},
sheets={command={h=32,mat="kh2sora/hud/look_tt6",ps2h=16,ps2w=32,scale=2,src="DATA kh2_fifth/original/field2d/us/wm0command.2dd 'comw' + US_wm0command_2dd0.png",th=32,tw=64,w=64}},
v=1,
}
