-- What a boss's script does for "the player", for every fighter (Data Axel plan Task 11; core/bossgen.lua EACH). KH2 has one player, and some threads of a script
-- watch or strike him: Axel's fire columns come where he goes too far out, the ring of his high dive hits him when its edge passes. Such a thread runs once
-- per fighter here. The first is the script's own; when its starter is done, at the start of the next KH2 frame, each further fighter gets a thread and a
-- record of his own, so all run their first frame together. Server only, pure. Under GMod: include("kh2sora/core/bossparty.lua"); LuaJIT: require.
--   th.fighter = the one a thread is for, th.only = its attacks meet him alone; both go on to every thread it starts. In such a thread the script's "player" is he:
--       BossFight.player, sysobj_party (core/bdxcall/obj.lua). He is out: 0, and the thread goes on, for nobody
--   BossParty.new(each) -> st             each = { [entry] = { size = bytes of its record, own = bool, target = bool } } | nil
--       target: it asks not for "the player" but for the target that its record holds (Larxene's bolts in Raigou): that one is its fighter then, and the thread ends when he is out
--       (else its bolt would fall where a target that is gone is: in the middle of the room)
--   BossParty.started(st, th, entry, arg, by)   (ctx.started) the script has started th at entry with its record arg, from thread by
--   BossParty.frame(run)                  once a KH2 frame, before the threads run. run = core/bossrun.lua's (.party = st)
-- A record (DATA his script L1852 to L1884): its own copies are a copy of the target at +48 and the thread's handle at +52; the thread itself gives both back at its end
local BdxVM, BossFight
if include then
	BdxVM, BossFight = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossfight.lua")
else
	BdxVM, BossFight = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossfight")
end
local peek, poke = BdxVM.peek, BdxVM.poke
local TARGET, THREAD = 48, 52

local BossParty = {}

function BossParty.new(each) return { each = each, new = {}, his = {} } end

function BossParty.started(st, th, entry, arg, by)
	th.by, th.arg = by, arg -- (core/bossorb.lua)
	if by then by.by = nil end -- (one step back is all it asks: a line of threads that start each other keeps no more than that)
	if by and by.fighter then th.fighter, th.only = by.fighter, by.only; return end
	local e = st.each and st.each[entry]
	if e then st.new[#st.new + 1] = { th = th, entry = entry, rec = arg, size = e.size, own = e.own, target = e.target } end
end

local function aim(st, vm, fight, s, id, th, rec)
	if not s.target then return end
	local t = peek(vm, rec + TARGET)
	if t ~= 0 then poke(vm, t, fight.f[id].handle) end
	st.his[#st.his + 1] = { th = th, id = id }
end
-- one more of thread s for fighter id, through the script's own calls (memory_alloc, target_dup, magic_start_thread)
local function copy(vm, s, id)
	local function call(set, n, ...) return (vm.calls[set][n](vm, { ... }, { fighter = id, only = s.own and id or nil }) or {})[1] end
	local rec = call(0, 47, s.size)
	for i = 0, s.size - 4, 4 do poke(vm, rec + i, peek(vm, s.rec + i)) end
	local target = peek(vm, s.rec + TARGET)
	if target ~= 0 then target = call(1, 131, target); poke(vm, rec + TARGET, target) end
	local h = call(2, 20, s.entry, rec)
	if h ~= 0 then poke(vm, rec + THREAD, h); return rec end
	if target ~= 0 then call(1, 132, target) end -- over the cap: he goes without (one log line, core/bdxvm.lua)
	call(0, 48, rec)
end

function BossParty.frame(run)
	local st, fight = run.party, run.fight
	for i = #st.his, 1, -1 do
		local q = st.his[i]
		if q.th.pc and not BossFight.is_in(fight, q.id) then BdxVM.kill(run.vm, q.th) end
		if not q.th.pc then table.remove(st.his, i) end
	end
	if #st.new == 0 then return end
	local new = st.new
	st.new = {}
	for _, s in ipairs(new) do
		if s.th.pc then
			for _, id in ipairs(fight.ids) do
				if not BossFight.is_in(fight, id) then -- (he is out)
				elseif not s.th.fighter then 
					s.th.fighter, s.th.only = id, s.own and id or nil
					aim(st, run.vm, fight, s, id, s.th, s.rec)
				else
					local rec = copy(run.vm, s, id)
					if rec and s.target then aim(st, run.vm, fight, s, id, run.vm.threads[#run.vm.threads], rec) end
				end
			end
		end
	end
end

return BossParty
