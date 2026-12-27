-- A kind's gen table (gen/boss_<kind>.lua, builder/gmod/bossdata.py) -> the def its runs share (core/mobrun.lua). Pure.
-- Under GMod: include("kh2sora/core/mobgen.lua"); LuaJIT: require.
--   MobGen.LIST, MobGen.ROWS            core/mobrows.lua's
--   MobGen.def(name, gen) -> def | nil, why     BossGen.def's shape and refusals, made an ordinary enemy's (MobGen.adopt)
--   MobGen.adopt(name, def[, row]) -> def       the same for a def made by hand (core/bosstest.lua). Changes it: mob = the row, cost; tables.solo: its HP
--       is the sheet's, however many players there are (as in KH2; the conductor's decision, D-MOB-2); rc_all: its commands are for whoever stands there
--   MobGen.cost(name) -> n              0 = no such kind
local MobRows, BossGen
if include then
	MobRows, BossGen = include("kh2sora/core/mobrows.lua"), include("kh2sora/core/bossgen.lua")
else
	MobRows, BossGen = require("kh2sora.core.mobrows"), require("kh2sora.core.bossgen")
end
local MobGen = { LIST = MobRows.LIST, ROWS = MobRows.ROWS }

function MobGen.cost(name) return MobGen.ROWS[name] and MobGen.ROWS[name].cost or 0 end

function MobGen.adopt(name, def, row)
	row = row or MobGen.ROWS[name]
	def.name, def.label, def.mob, def.cost = name, row.label or name, row, row.cost or 0
	def.tables.solo = true
	def.rc_all = {}
	for id in pairs(row.cmds or {}) do def.rc_all[id] = true end
	return def
end

function MobGen.def(name, t)
	if not MobGen.ROWS[name] then return nil, "no such kind" end
	local def, why = BossGen.def(name, t)
	if not def then return nil, why end
	if not def.tables.enmp[MobGen.ROWS[name].sheet] then return nil, "no sheet " .. MobGen.ROWS[name].sheet end
	return MobGen.adopt(name, def)
end

return MobGen
