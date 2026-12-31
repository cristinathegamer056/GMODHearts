-- L3 puts the Keyblade away and takes it out again (user 2026-12-16). Ours, not KH2's: KH2 has no button for it. Pure: no GMod globals.
-- Normal Sora only: a Drive Form always has its Keyblades out (user 2026-12-16). form = KS_form, 0 / nil = normal Sora.
--   Sheath.uses(mode) -> bool          a move with the Keyblade: it is out at once and stays out after it (glue: sh_sheath.lua)
--   Sheath.hidden(away, mode, form) -> bool  not drawn now: put away, or he rides the skateboard (KH2 has no Keyblade in those motions)
--   Sheath.out(mode, battle, was, form) -> bool   the server takes it out: a Keyblade move, a Drive Form, or the moment a fight begins (was = in a fight at the last look).
--     Put away in the middle of a fight it stays away until he uses it
--   Sheath.press(L, held) -> bool      a fresh press of the button; held when first seen is none
local Board
if include then Board = include("kh2sora/core/board.lua") else Board = require("kh2sora.core.board") end
local USES = {}
for _, m in ipairs({ "attack", "airattack", "guard", "reflect", "cast", "limit", "airlimit", "trinity", "drive", "entry" }) do USES[m] = true end
local Sheath = {}

function Sheath.uses(mode) return USES[mode or ""] == true end
local function formed(form) return (form or 0) ~= 0 end
function Sheath.may(mode, form) return not Sheath.uses(mode) and not formed(form) end -- may he put it away now?
function Sheath.hidden(away, mode, form) return Board.is(mode) or away and Sheath.may(mode, form) or false end
function Sheath.out(mode, battle, was, form) return not Sheath.may(mode, form) or battle and not was or false end
function Sheath.press(L, held)
	local new = held and L.last == false
	L.last = held and true or false
	return new or false
end

return Sheath
