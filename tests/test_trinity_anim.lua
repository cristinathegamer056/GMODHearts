-- Trinity Limit on the screen: sh_anim.lua and core/animpick.lua (the scaffold of tests/test_gesture_anim.lua): the motion by its own clock and not longer than it is, and in the gap after it he falls or stands
local check = require("lib.check")
local src = assert(io.open("tests/test_gesture_anim.lua", "rb")):read("*a"):gsub("\r\n", "\n")
src = src:sub(1, assert(src:find('check.run("in with', 1, true)) - 1) .. "return { sora = sora, play = play, me = function(p) me = p end, now = function() return now end }"
local T = assert(loadstring(src, "anim scaffold"))()
local Pack = require("kh2sora.core.loco_pack")
local A = require("kh2sora.core.animpick")
local NUM = require("kh2sora.core.attack").motion_id("a870")

check.run("the motion, the gap in the air and on the ground, his own screen and a friend's", function()
	A.set_attack({ a870 = { frames = 222 } })
	for _, own in ipairs({ true, false }) do
		local p = T.sora() T.me(own and p or T.sora()) p.t0 = T.now() T.play(p, 20)
		p.mode, p.atk, p.mseq, p.t0 = Pack.mode_id("trinity"), NUM, 2, T.now()
		local a = T.play(p, 60) check.eq(a.base, "a870") check.near(a.frame, 27, 3) a = T.play(p, 480) check.eq(a.base, "a870", "it is not a loop") check.eq(a.cycle >= 0.99, true)
		for i, pose in ipairs({ "fall", "idle" }) do
			KH2Sora.TrinityPose = function(q) return q == p and q.atk == 0 and pose or nil end
			p.atk, p.mseq, p.t0 = 0, 2 + i, T.now() check.eq(T.play(p, 12).base, pose)
		end
		KH2Sora.TrinityPose = nil
	end
end)
check.run("a model's build without the motion: the air pose, never a missing one", function()
	A.set_attack({}) local p = T.sora() T.me(p) p.mode, p.atk, p.mseq, p.t0 = Pack.mode_id("trinity"), NUM, 2, T.now() check.eq(T.play(p, 10).base, "fall") A.set_attack(nil)
end)
