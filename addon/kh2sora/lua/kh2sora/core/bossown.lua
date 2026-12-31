-- The bosses who bring their own files: core/boss_<name>.lua for each name of BossOwn.LIST, plain tables. Pure: no GMod globals (tests/test_bossown.lua).
-- Under GMod: include("kh2sora/core/bossown.lua"); LuaJIT: require("kh2sora.core.bossown").
--   BossOwn.LIST -> { name, .. }     in the menu's order, after the older three (core/bossgen.lua)
--   BossOwn.of(name) -> own | nil    own = {
--     gen = { LABELS = .., SONGS = .., RING = .., .. }     his row of each of core/bossgen.lua's tables, by the table's name: BossGen.RING[name] = gen.RING. A name BossGen has not yet is a new table
--     def = function(def, t)                               the last word on his def (BossGen.def): t = his gen table | nil
--     actor = { [name or "<name>_<kin>"] = row } | nil     rows of core/actor.lua: his body, his lock-on part; and those of what his script makes }
-- What such a file needs of other modules it asks for inside its functions, not at its top: core/actor.lua reads it too
local BossOwn = { LIST = { "saix", "xaldin", "xigbar", "larxene" } }
local rows = {} -- (each path written out: tests/test_genload.lua lets no other file be loaded by a path made up from a name)
if include then
	rows.saix = include("kh2sora/core/boss_saix.lua")
	rows.xaldin = include("kh2sora/core/boss_xaldin.lua")
	rows.xigbar = include("kh2sora/core/boss_xigbar.lua")
	rows.larxene = include("kh2sora/core/boss_larxene.lua")
else
	for _, name in ipairs(BossOwn.LIST) do rows[name] = require("kh2sora.core.boss_" .. name) end
end
function BossOwn.of(name) return rows[name] end
return BossOwn
