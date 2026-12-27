-- The body of each of Sephiroth's Shadow Flare orbs. KH2 gives every orb an object of its own, 2322 `B_EX360` (sysobj_appear), without a picture: what one can lock on to and hit. All its script
-- does is note "I was hit" (unit argument 1 = 1: DATA B_EX360.bdx); the orb's own thread in his script reads that, takes the object away and lets the orb fly off, away from "the player".
-- With several players that is the one who hit it, or guarded it away: from then on the orb's thread is his (th.fighter, core/bossparty.lua), and so is its new attack. Server only, pure;
-- sv_bossorb.lua puts an entity where each one is. Under GMod: include("kh2sora/core/bossorb.lua"); LuaJIT: require.
--   BossOrb.new() -> st
--   BossOrb.appear(st, id[, th]) -> handle | nil    sysobj_appear(id) from thread th; nil: not an orb
--   BossOrb.obj(st, handle) -> BossObj | nil
--   BossOrb.list(st) -> { { h, x, y, z, r } .. }    those that can be hit now, in the order they came (boss space, KH cm)
--   BossOrb.hit(st, handle, who) -> bool            fighter who hit it; false: gone, or hit already
--   BossOrb.thrown_back(st, r, who)                 his attack r met who's Guard or Reflect: the orb that made it is who's now
--   BossOrb.light(st, handle, vm) -> effect handle | 0    the light it goes with, from the orb's record in his script's memory (DATA his script: +64)
--   BossOrb.frame(st)                               once a KH2 frame after the threads: forgets the gone ones
local BossObj, BdxVM
if include then BossObj, BdxVM = include("kh2sora/core/bossobj.lua"), include("kh2sora/core/bdxvm.lua")
else BossObj, BdxVM = require("kh2sora.core.bossobj"), require("kh2sora.core.bdxvm") end
local LIGHT = 64 -- (DATA, header)

local BossOrb = {}
BossOrb.ID = 2322 -- DATA 00objentry B_EX360, the number his script asks for
BossOrb.ROW = 1170 -- DATA his script: the orb's attack row
BossOrb.R = 40 -- cm: DATA B_EX360.mdlx collision row 1 (type 2, a ball on the object itself)
BossOrb.HANDLE0 = 0x7D800000 -- (outside VM memory, as BossFight.FIGHTER0; core/bossally.lua has 0x7D000000)

function BossOrb.new() return { by = {}, n = 0 } end

function BossOrb.appear(st, id, th)
	if id ~= BossOrb.ID then return nil end
	st.n = st.n + 1
	local h = BossOrb.HANDLE0 + 16 * st.n
	st.by[h] = { o = BossObj.new({ handle = h }), th = th and th.by or nil, rec = th and th.arg or 0 } -- (his script starts a thread of its own for the body: the orb's is the one that started that)
	return h
end

function BossOrb.obj(st, h) local e = st and st.by[h]; return e and e.o or nil end

local function live(e) return e ~= nil and not e.o.left and e.o.unit_args[1] ~= 1 and not BossObj.check_flag(e.o, 3) end

function BossOrb.list(st)
	local out = {}
	for h, e in pairs(st.by) do if live(e) then local p = e.o.pos; out[#out + 1] = { h = h, x = p.x, y = p.y, z = p.z, r = BossOrb.R } end end
	table.sort(out, function(a, b) return a.h < b.h end)
	return out
end

function BossOrb.hit(st, h, who)
	local e = st.by[h]
	if not live(e) then return false end
	e.o.unit_args[1] = 1
	if e.th then e.th.fighter = who end
	return true
end

function BossOrb.thrown_back(st, r, who)
	if r.atkp_row ~= BossOrb.ROW or not r.by then return end
	r.by.fighter = who -- (its body may not be there yet: that comes a frame later)
	for h, e in pairs(st.by) do if e.th == r.by then BossOrb.hit(st, h, who) end end
end

function BossOrb.light(st, h, vm)
	local e = st.by[h]
	return e and e.rec ~= 0 and BdxVM.peek(vm, e.rec + LIGHT) or 0
end

function BossOrb.frame(st) for h, e in pairs(st.by) do if e.o.left then st.by[h] = nil end end end

return BossOrb
