-- One enemy's call reaches the others (KH2: obj_act_shout, an act's name for everyone in the room). Pure.
-- Under GMod: include("kh2sora/core/mobtalk.lua"); LuaJIT: require.
--   MobTalk.new() -> q
--   MobTalk.push(q, from, act, spread)       from = the mob that calls, act = the act's name, spread = the most frames until one answers
--       near(a, b) -> bool: does b hear a (sv_mob.lua: 40 m, the same area of the town)
--   MobTalk.due(q, mobs, rnd, near) -> { { mob, act, delay }, .. }     what each hears now (MobRun.listen); the queue is empty then
-- KH2 (EXE): 64 places, a call more is lost. Each call goes to every object, whatever its kind, the caller too; who has no act of
-- that name does nothing. Spread 0: at once. Else each waits random (0 to 1) x spread frames.
-- KH2 does not start the act itself: it runs the row's own callback for calls (act_table_add argument 10, EXE), and that starts it or not.
-- That is the listener's part (MobRun.listen), not this file's.
local MobTalk = {}

MobTalk.PLACES = 64 -- EXE

function MobTalk.new() return {} end

function MobTalk.push(q, from, act, spread)
	if #q < MobTalk.PLACES then q[#q + 1] = { from, act, spread } end
end

function MobTalk.due(q, mobs, rnd, near)
	local calls, out = {}, {}
	for i = 1, #q do calls[i], q[i] = q[i], nil end -- (emptied first: an error below must not come back every tick)
	for _, c in ipairs(calls) do
		local spread = c[3] or 0
		for _, m in ipairs(mobs) do
			if near(c[1], m) then
				-- KH2 counts 1 down before it looks (EXE), MobRun.listen after: 1 less
				local delay = spread > 0 and math.max(0, math.ceil(rnd() * spread) - 1) or 0
				out[#out + 1] = { m, c[2], delay }
			end
		end
	end
	return out
end

return MobTalk
