-- He visits who hides far away (the user's own idea, not KH2; Sephiroth plan Task 18; host's switch kh2sora_boss_visit, off at the start): whose turn it is. Pure, server only
-- (core/bossrun.lua visit_*; whose boss: core/bossgen.lua VISIT). Under GMod: include("kh2sora/core/bossvisit.lua"); LuaJIT: require.
--   BossVisit.new(ids) -> st            ids = the fight's fighters, in its order
--   BossVisit.tick(st, dists, gfr)      dists = { [id] = cm from him }, only those still in; a held one 0. Farther than FAR for TIME without a break and he is due;
--       nearer, held or out sets his time back. With fewer than two still in nobody's time runs
--   BossVisit.due(st) -> id | nil       who waits longest (equal: the fight's order), but not the one of the choice before this one
--   BossVisit.went(st, id)              this choice was the visit to id: his time begins anew
--   BossVisit.own(st)                   this choice was the boss's own
--   BossVisit.clear(st)                 the switch is off
local BossVisit = {}

BossVisit.FAR = 1200 -- cm (GUESS: to be tried live)
BossVisit.TIME = 600 -- GFR, 10 s (GUESS: to be tried live)

function BossVisit.new(ids) return { ids = ids, t = {}, last = nil } end

function BossVisit.tick(st, dists, gfr)
	local n = 0
	for _, id in ipairs(st.ids) do if dists[id] then n = n + 1 end end
	for _, id in ipairs(st.ids) do
		local d = dists[id]
		st.t[id] = n >= 2 and d and d > BossVisit.FAR and (st.t[id] or 0) + gfr or nil
	end
end

function BossVisit.due(st)
	local best
	for _, id in ipairs(st.ids) do
		local t = st.t[id]
		if t and t >= BossVisit.TIME and id ~= st.last and (not best or t > st.t[best]) then best = id end
	end
	return best
end

function BossVisit.went(st, id) st.t[id], st.last = nil, id end
function BossVisit.own(st) st.last = nil end
function BossVisit.clear(st) st.t, st.last = {}, nil end

return BossVisit
