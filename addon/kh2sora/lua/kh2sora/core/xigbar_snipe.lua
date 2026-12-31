-- Data Xigbar's scope on the server (four members plan, G3, lane S): whose screen it is, where its eye is, his pictures' ends, his cuts, and what happens when that fighter is gone. His script
-- leads it (acts scope_start, scope_end_self, scope_end_player: DATA B_EX140_LV99.bdx L19891, L23543, L23780) by core/bdxcall/xigbar.lua. The state: head of core/boss_xigbar.lua. Pure.
-- Under GMod: include("kh2sora/core/xigbar_snipe.lua"), server only; LuaJIT: require("kh2sora.core.xigbar_snipe").
--   Snipe.begin(ctx, th, height)        camera_begin_scope; Snipe.finish(ctx): camera_end_scope
--   Snipe.camera(ctx) -> eye, look      { x, y, z } each: the camera as the last picture had it (camera_eye, camera_at)
--   Snipe.set(ctx) -> scope | nil       to write into: the last picture is kept first
--   Snipe.show(ctx, th, seq) -> handle, Snipe.change(ctx, handle, seq)      obj_show_picture, picture_change
--   Snipe.event(run, e)                 each event of his: { "camera", name[, "room"] } = one of his cuts begins: on his target's screen
--   Snipe.frame(run)                    once a KH2 frame, after BossRun.frame and its hits
--   Snipe.over(run)                     the fight has ended
--   Snipe.control(run) -> nil | id | 0  func_obj_control_off is for: everybody, that fighter alone, nobody
-- With several players (D-BOSS-455): the scope is the view of the one he aimed at when it began; he stays the target to its end (fight.fixed), the others play on; what they hit takes HP alone
local BossFight, BossObj, EvCam, Link
if include then
	BossFight, BossObj = include("kh2sora/core/bossfight.lua"), include("kh2sora/core/bossobj.lua")
	EvCam, Link = include("kh2sora/core/evcam.lua"), include("kh2sora/core/xigbar_link.lua")
else
	BossFight, BossObj = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj")
	EvCam, Link = require("kh2sora.core.evcam"), require("kh2sora.core.xigbar_link")
end

local Snipe = {}
Snipe.LASTS = { [3] = 30, [4] = 60 } -- KH2 frames of the pictures that do not begin again: DATA B_EX140_LV99.a.us LAYD, sequences 3 and 4 (animation groups 3 and 2)
Snipe.CUTS = { ["00"] = 240, ["10"] = 30, ["20"] = 180 } -- DATA the same file, type 0x16 (a build without them)
Snipe.START, Snipe.ENDS = "scope_start", { scope_end_self = true, scope_end_player = true }

local function whole(fight) return fight.whole or fight end
local function inside(fight, id) return id ~= nil and BossFight.is_in(fight, id) == true end

-- a camera of his own file, at his place and turn (left, up, ahead) -> eye, look
local function cut(cams, name, o)
	local v = cams and cams[name] and EvCam.at(cams[name], cams[name].len, true)
	if not v then return nil end
	local s, c, p = math.sin(BossObj.facing(o)), math.cos(BossObj.facing(o)), o.pos
	local function at(i) return { p.x - c * v[i] + s * v[i + 2], p.y - v[i + 1], p.z + s * v[i] + c * v[i + 2] } end
	return at(1), at(4)
end

-- the scope's eye as its fields were at the end of the last frame: KH2 (EXE) reads the camera that has drawn, softness and all: by it a Break that is pressed in its
-- first frame still brings the shot back in time
local function latch(st, fight, o)
	local s = st.scope
	if not s or s.seen == fight.now then return end
	s.seen = fight.now
	local to = { Link.eye(o.pos.x, o.pos.y - s.height, o.pos.z, s.at.x, s.at.y, s.at.z, s.zoom, s.closeup) }
	st.eye, s.to = Link.soft(st.eye, to, s.to or to), to
	st.look = { s.at.x, s.at.y, s.at.z }
end

function Snipe.camera(ctx)
	local fight, o = whole(ctx.fight), ctx.boss
	local st = Link.state(fight)
	latch(st, fight, o)
	if not st.scope and (o.act == Snipe.START or not st.eye) then
		local eye, look = cut(ctx.def and ctx.def.cams, "10", o)
		if eye then return eye, look end
		local x, y, z = BossFight.where(fight, BossFight.pick_target(fight, fight.now) or 0)
		local p = o.pos
		if not x or (x - p.x) ^ 2 + (z - p.z) ^ 2 < 1 then x, y, z = p.x + math.sin(BossObj.facing(o)), p.y, p.z + math.cos(BossObj.facing(o)) end
		return { p.x, p.y, p.z }, { x, y, z }
	end
	return st.eye, st.look
end

function Snipe.set(ctx)
	local fight = whole(ctx.fight)
	local st = Link.state(fight)
	latch(st, fight, ctx.boss)
	return st.scope
end

local function aimed(ctx, th)
	local fight = whole(ctx.fight)
	return BossFight.id_of(fight, BossFight.player(fight, ctx, th))
end

function Snipe.begin(ctx, th, height)
	local fight = whole(ctx.fight)
	local st, id = Link.state(fight), aimed(ctx, th)
	if not id then return end
	st.eye, st.look = Snipe.camera(ctx)
	st.scope = { who = id, t0 = fight.now, height = height, closeup = Link.CLOSEUP, zoom = Link.ZOOM, at = { x = 0, y = 0, z = 0 }, seen = fight.now }
	st.who, fight.fixed = id, id
end
function Snipe.finish(ctx) -- (its fighter stays the target until the act is over: the end cut is his)
	local st = Link.state(whole(ctx.fight))
	latch(st, whole(ctx.fight), ctx.boss)
	st.scope = nil
end

function Snipe.show(ctx, th, seq)
	local fight = whole(ctx.fight)
	local st = Link.state(fight)
	st.pic_n = (st.pic_n or 0) + 1
	local who
	if seq ~= 4 then who = aimed(ctx, th) end -- (the room changes round everybody: D-BOSS-456)
	st.pics[st.pic_n] = { seq = seq, t = fight.now, x = 0, y = 0, who = who }
	return st.pic_n
end
function Snipe.change(ctx, h, seq)
	local fight = whole(ctx.fight)
	local p = Link.state(fight).pics[h]
	if p then p.seq, p.t = seq, fight.now end
end

function Snipe.control(run)
	local act, fight = run.boss.act, run.fight
	local st = Link.state(fight)
	if act == Snipe.START then return st.scope and st.scope.who or BossFight.pick_target(fight, fight.now) end
	if Snipe.ENDS[act or ""] then return inside(fight, st.who) and st.who or 0 end
	-- the end's cut lasts longer than its act: until it is over (Snipe.frame gives the controls back) they are off for whom it was for. Not once his script changes the room: its flag 8 comes one
	-- frame before its own func_obj_control_off (DATA L16281), and that one is for everybody
	if st.cut_end and not (act == "change_space" and BossObj.check_flag(run.boss, 8)) then return inside(fight, st.cut_who) and st.cut_who or 0 end
	return nil
end

function Snipe.event(run, e)
	if e[1] ~= "camera" then return end
	local fight, o = run.fight, run.boss
	local st = Link.state(fight)
	local cams = run.ctx.def and run.ctx.def.cams
	local len = cams and cams[e[2]] and cams[e[2]].len or Snipe.CUTS[e[2]]
	if not len then return end
	st.cut_end = nil
	local id = Snipe.control(run)
	st.cut_end, st.cut_who = fight.now + len, id
	local p = inside(fight, id) and run.world.obj(BossFight.handle(fight, id))
	if not p then return end
	p.cam, p.cam_n, p.cam_room = e[2], (p.cam_n or 0) + 1, nil
	if e[3] == "room" then p.cam_at = { 0, 0, 0, dir = run.dir }
	else p.cam_at = { o.pos.x, o.pos.y, o.pos.z, dir = BossObj.facing(o) } end
	p.cam_at.n = p.cam_n
end

-- the scope and its pictures away; back: he returns to the fight, as after a scope that nobody has broken
local function drop(run, st, back)
	local who = st.scope and st.scope.who
	st.scope = nil
	for h, p in pairs(st.pics) do if p.who then st.pics[h] = nil end end
	run.fight.fixed = nil
	if back then
		run.log(("kh2sora: BOSS scope of %s ends: he is out"):format(tostring(who)))
		BossObj.act_start(run.boss, "scope_end_self")
	end
end

function Snipe.frame(run)
	local fight, o = run.fight, run.boss
	local st = Link.state(fight)
	if BossFight.state(fight) ~= "on" then return Snipe.over(run) end
	for h, p in pairs(st.pics) do
		local lasts = Snipe.LASTS[p.seq]
		if lasts and fight.now - p.t >= lasts or p.who and not (inside(fight, p.who) and (st.scope or lasts)) then st.pics[h] = nil end
	end
	-- KH2: Sora is beaten: the scope closes and he stands there for ever, the game is over (L10627). Here the others play on
	if st.scope and not inside(fight, st.scope.who) then drop(run, st, o.act == Snipe.START)
	elseif st.act == Snipe.START and o.act ~= Snipe.START and not Snipe.ENDS[o.act or ""] then -- (a blow has thrown him out of it: in the one frame before he is safe, seen in the simulation)
		drop(run, st)
		st.cut_end = fight.now -- the controls are given back, and the rest that the act's own end would put right: his patterns, the flags of both (L23739)
		BossObj.act_leave(o, "scope_end_self")
	end
	st.act = o.act
	o.beyond = (o.act == Snipe.START or Snipe.ENDS[o.act or ""]) and true or nil -- his ledge is 1900 cm out, however small the ring: the numbers of the duel are made for that way (D-BOSS-458)
	-- from the act's first frame on: the others' blows take HP and do not break it (core/bosschain.lua spares; D-BOSS-455): two friends with magic would hold him, and the view, for ever
	if fight.fixed and not inside(fight, fight.fixed) then fight.fixed = nil end
	if o.act == Snipe.START and not fight.fixed then fight.fixed = BossFight.pick_target(fight, fight.now) end
	if fight.fixed and not st.scope and o.act ~= Snipe.START and not Snipe.ENDS[o.act or ""] then fight.fixed = nil end
	-- a cut gives the controls back at its end: EXE (its start took them: EXE; his script gives none back itself)
	if st.cut_end and fight.now >= st.cut_end then
		st.cut_end = nil
		for k = 0, 1 do
			if fight.control_off and fight.control_off[k] then fight.control_off[k] = nil; BossObj.event(o, { "obj_control", k, true }) end
		end
	end
end

function Snipe.over(run)
	local st = Link.state(run.fight)
	drop(run, st)
	st.pics, st.cut_end = {}, nil
end

return Snipe
