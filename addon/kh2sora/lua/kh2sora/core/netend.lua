-- How every net message of the addon ends and goes: 32 spare bits as the last write, then the send. Nobody reads them.
-- Why (our notes, read from a crash dump, not reproduced): Garry's Mod reads a message 4 bytes at a time. One that ends on the last byte
-- of a memory page made net.ReadString touch the next page, which did not exist, and the game crashed. With these the last read stays inside.
-- Server and client run the same addon, so both know them. net.Receive's length counts them: whoever compares it adds NetEnd.BITS.
--   local NetEnd = include("kh2sora/core/netend.lua")
--   net.Start(..) .. net.Write..(..) then, in place of net.Send / net.Broadcast / net.SendToServer / net.SendPVS:
--   NetEnd.to(ply | filter | list) ; NetEnd.all() ; NetEnd.server() ; NetEnd.pvs(pos)
-- tests/test_netend.lua fails when a file sends by itself.
local NetEnd = { BITS = 32 }

local function spare() net.WriteUInt(0, NetEnd.BITS) end
function NetEnd.to(who) spare() net.Send(who) end
function NetEnd.all() spare() net.Broadcast() end
function NetEnd.server() spare() net.SendToServer() end
function NetEnd.pvs(pos) spare() net.SendPVS(pos) end

return NetEnd
