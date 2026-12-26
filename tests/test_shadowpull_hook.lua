-- The server glue of kh2sora_feature_pushpull under stubs: the real sh_move.lua (its Tick / PlayerPostThink hooks and the
-- after-physics input; not the Move hook) and sh_debug.lua's kh2sora_dbg_nudge. A pull or a SetPos from a Think, a command's
-- SetPos, a door in his place, a drag, pushpost 0. The contact and the place after the physics step are made up.
local check = require("lib.check")
local V={} V.__index=V
local function vec(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end
V.__add=function(a,b) return vec(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return vec(a.x-b.x,a.y-b.y,a.z-b.z) end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end return vec(a.x*b,a.y*b,a.z*b) end
function V:Length() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:LengthSqr() return self:Length()^2 end
function V:Length2D() return math.sqrt(self.x^2+self.y^2) end function V:Dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
Vector=vec SERVER,CLIENT=true,false
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local hooks,cmds,sents,cv,now,tc={}, {}, {}, {},0,0
hook={Add=function(e,n,f) hooks[e..n]=f end,Remove=function(e,n) hooks[e..n]=nil end}
concommand={Add=function(n,f) cmds[n]=f end}
scripted_ents={Register=function(t,n) sents[n]=t end}
GetConVar=function(n) cv[n]=cv[n] or {v=0,GetBool=function(s) return s.v~=0 end,
	GetInt=function(s) return s.v end,GetFloat=function(s) return s.v end,GetString=function(s) return ""..s.v end} return cv[n] end
CreateConVar=function(n) return GetConVar(n) end CreateClientConVar=CreateConVar
CurTime=function() return now end engine={TickCount=function() return tc end,TickInterval=function() return .015 end}
IsValid=function(e) return type(e)=="table" and e.valid==true end
include=function(p) local f=assert(loadfile("addon/kh2sora/lua/"..p)) return f() end AddCSLuaFile=function() end
cvars={AddChangeCallback=function() end} game={SinglePlayer=function() return true end,GetWorld=function() return any end}
local blocker ; util={TraceHull=function() return {StartSolid=blocker~=nil,Entity=blocker,Hit=blocker~=nil} end}
local P={valid=true,pos=vec(),draw=vec(),mode=12,gfr=0,sw=1}
local po={valid=true,GetPos=function() return P.pos end,SetPos=function() end,GetVelocity=function() return vec(1,2,0) end}
setmetatable(P,{__index=function(_,k) if k:match("^kh2") then return nil end return function() return false end end})
function P:GetPos() return vec(self.pos.x,self.pos.y,self.pos.z) end
function P:SetPos(v) self.pos=v end
function P:GetDrawPos() return self.draw end
function P:GetMode() return self.mode end
function P:GetModeGFR() return self.gfr end
function P:GetKS_swing() return self.sw end
function P:GetYaw() return 90 end
function P:Alive() return true end
function P:GetMoveType() return 2 end
function P:WaterLevel() return 0 end
function P:GetPhysicsObject() return po end
function P:EntIndex() return 2 end
function P:Nick() return "P" end
function P:GetHull() return vec(-16,-16,0),vec(16,16,72) end
function P:IsPlayer() return true end
function P:IsListenServerHost() return true end
function P:UserID() return 2 end
MOVETYPE_WALK=2 MOVETYPE_PUSH=7
player={GetAll=function() return {P} end,GetHumans=function() return {P} end,GetBots=function() return {} end} Entity=function() return P end
local made
ents={FindInSphere=function() return {} end,Create=function(n) made={valid=true,Spawn=function() end,Fire=function() end,NextThink=function() end,Remove=function(s) s.valid=false end} return made end}
setmetatable(_G,{__index=function(_,k) if k:match("^[A-Z][A-Z_]+$") or k=="team" or k=="net" or k=="timer" or k=="file" or k=="list" or k=="physenv" or k=="duplicator" then return any end end})
local log={}
local function count(p) local n=0 for _,l in ipairs(log) do if l:find(p) then n=n+1 end end return n end
KH2Sora={Log=function(f,...) log[#log+1]=string.format(f,...) end,IsSora=function() return true end,NET_VARS={},GenLoad=any}
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_move.lua"))() assert(loadfile("addon/kh2sora/lua/kh2sora/sh_debug.lua"))()
for _,n in ipairs{"actorpush","pushpull"} do GetConVar("kh2sora_feature_"..n).v=1 end
GetConVar("kh2sora_debug_move").v=1 GetConVar("kh2sora_debug_tools").v=1
check.run("pushpull with pushpost 0 says so once",function()
  hooks.Tickkh2sora_move_post() hooks.Tickkh2sora_move_post()
  check.eq(count("does nothing while"),1) end)
GetConVar("kh2sora_feature_pushpost").v=1
local act={valid=true,GetPos=function() return vec(0,P.draw.y-15,0) end,EntIndex=function() return 9 end,GetClass=function() return "func_door" end,
	IsNPC=function() return false end,IsWorld=function() return false end,IsVehicle=function() return false end,GetPhysicsObject=function() return nil end,GetParent=function() return nil end,GetCollisionGroup=function() return 0 end,IsNextBot=function() return false end,IsPlayer=function() return false end,IsRagdoll=function() return false end,GetMoveType=function() return 7 end}
local function tick(thinks)  -- a tick: +4 u lunge, post think, entity thinks, physics input
  tc=tc+1 now=now+.015 P.gfr=P.gfr+1
  hooks.Tickkh2sora_move_post() if hooks.Tickkh2sora_dbg_nudge then hooks.Tickkh2sora_dbg_nudge() end
  if (P.pos-P.draw):Length()>.05 then KH2Sora.Log("EXTERN %.1f",(P.pos-P.draw):Length()) KH2Sora.PushWay(P) P.draw=P.pos end
  P.draw=P.draw+vec(0,4,0) P.pos=P.draw KH2Sora.PushWay(P,P.draw) P.kh2soraPushTouch={[act]={t=now,x=0,y=0}}
  hooks.PlayerPostThinkkh2sora_prephys(P)
  if thinks then thinks() end
  sents.kh2sora_postphys.AcceptInput(nil,"kh2sora_postphys")
end
for _=1,5 do tick() end
local function run(args,n) log={} P.gfr=0 made=nil cmds.kh2sora_dbg_nudge(P,"",args)
  local e=made
  P.sw=P.sw+1
  for _=1,n do
    tick(function() if e and e.valid and e.kh2soraNudge then sents.kh2sora_dbg_nudger.Think(e) end end)
  end
end
check.run("a command's SetPos (before his command) is taken",function()
  run({"host","12","6","tick"},9)
  check.eq(count("nudge P via=tick 1/1"),1)
  check.eq(count("EXTERN 12"),1)
  check.eq(count("why=pull"),0) end)
check.run("a Think's SetPos straight back looks like a pull: put back once (known gap)",function()
  run({"host","12","6","think"},9)
  check.eq(count("nudge P via=think 1/1"),1)
  check.eq(count("EXTERN"),0)
  check.eq(count("why=pull"),1) end)
check.run("a door in his place: taken",function()
  for _=1,10 do tick() end
  blocker=act run({"host","12","6","think"},9) blocker=nil
 
  check.eq(count("pull taken .* why=solid func_door"),1)
  check.eq(count("EXTERN 12"),1)
  check.eq(count("why=pull"),0) end)
check.run("Twilight Town's ground in his place (on a stair, over a bench's end): no door, put back ; its tram: taken",function()
  local ground=setmetatable({GetClass=function() return "kh2sora_town" end},{__index=act}) local was=KH2Sora.IsTownGround
  KH2Sora.IsTownGround=function(e) return e==ground end
  for _=1,10 do tick() end
  P.kh2soraPullRun=nil blocker=ground run({"host","12","6","think"},9)
  check.eq(count("pull taken"),0) check.eq(count("EXTERN 12"),0) check.eq(count("why=pull"),1)
  for _=1,10 do tick() end
  P.kh2soraPullRun=nil ground.kh2sora_towntram=true run({"host","12","6","think"},9) blocker=nil KH2Sora.IsTownGround=was
  check.eq(count("pull taken .* why=solid kh2sora_town"),1) check.eq(count("EXTERN 12"),1) end)
check.run("on a skateboard's rail: put back, with nobody near and for as long as it lasts ; not a door's push, not a teleport before the engine's step",function()
  local was=KH2Sora.BoardMode KH2Sora.BoardMode=function() return "board_grind" end
  local touch=act.GetPos act.GetPos=function() return vec(900,900,0) end
  P.kh2soraPullRun=nil run({"host","10","6","think","40"},50)
  check.eq(count("EXTERN"),0) check.eq(count("why=rail"),40)
  blocker=act run({"host","12","6","think"},9) blocker=nil
  check.eq(count("why=solid func_door"),1) check.eq(count("EXTERN 12"),1)
  run({"host","12","6","tick"},9) check.eq(count("EXTERN 12"),1)
  KH2Sora.BoardMode=function() return "board_roll" end
  run({"host","10","6","think"},9) check.eq(count("why=rail"),0)
  KH2Sora.BoardMode=was act.GetPos=touch end)
-- sv_setpos.lua, the real one, round him from here on: whose SetPos it was (KH2Sora.BoardMode = he grinds)
do
  local PLY,ENT={},{SetPos=function(p,v) p.pos=v end} FindMetaTable=function(n) return n=="Player" and PLY or ENT end
  local create=ents.Create local keeper={valid=true,Spawn=function() end,Fire=function() end,NextThink=function() end}
  ents.Create=function(n) if n=="kh2sora_setpos" then return keeper end return create(n) end
  local own=P.SetPos
  local function grind(first,where,n) -- in each tick after his command: where(t) -> what a Think sets | nil, what the engine does | nil. first: sv_setpos's look after the physics comes first
    log={} P.kh2soraSetAt=nil P.kh2soraPullRun=nil P.kh2soraLagRun=nil P.kh2soraWay=nil P.draw=vec() P.pos=vec()
    local seen={}
    for t=-5,n or 6 do
      tc=tc+1 now=now+.015 P.gfr=P.gfr+1
      hooks.Tickkh2sora_setpos() hooks.Tickkh2sora_move_post()
      if (P.pos-P.draw):Length()>4 then KH2Sora.Log("EXTERN %.1f",(P.pos-P.draw):Length()) KH2Sora.PushWay(P) P.draw=P.pos end
      if not (where(t,"late")) then
        P.draw=P.draw+vec(0,8,0) P.pos=P.draw KH2Sora.PushWay(P,P.draw)
        hooks.PlayerPostThinkkh2sora_prephys(P) hooks.PlayerPostThinkkh2sora_setpos(P)
      end
      local by=where(t,"think") if by then P:SetPos(P.pos+by) end
      sents.kh2sora_setpos.Think(keeper)
      by=where(t,"map") if by then P.pos=P.pos+by end
      by=where(t,"engine") if by then P.pos=P.pos+by end
      local a,b=sents.kh2sora_setpos,sents.kh2sora_postphys if not first then a,b=b,a end
      a.AcceptInput(nil,first and "kh2sora_setpos" or "kh2sora_postphys") b.AcceptInput(nil,first and "kh2sora_postphys" or "kh2sora_setpos")
      seen[t]=P.pos
    end
    return seen
  end
  local function begin()
    assert(loadfile("addon/kh2sora/lua/kh2sora/sv_setpos.lua"))() P.SetPos=PLY.SetPos
    local mode,touch=KH2Sora.BoardMode,act.GetPos
    KH2Sora.BoardMode=function() return "board_grind" end act.GetPos=function() return vec(900,900,0) end P.kh2soraPushTouch=nil
    GetConVar("kh2sora_feature_shadowlag").v=1
    return function() KH2Sora.BoardMode=mode act.GetPos=touch P.SetPos=own P.kh2soraSetAt=nil GetConVar("kh2sora_feature_shadowlag").v=0 end
  end
  for _,first in ipairs{true,false} do
    local name=first and " (sv_setpos looks first)" or " (sv_setpos looks last)"
    check.run("he grinds and somebody sets his place in a Think: near or far, back along his way as the ring does, or aside: taken"..name,function()
      local over=begin()
      for _,by in ipairs{vec(0,-16,0),vec(0,-21,0),vec(12,0,0),vec(0,200,0),vec(-3000,0,0)} do
        grind(first,function(t,what) return t==1 and what=="think" and by or nil end)
        check.eq(count("EXTERN"),1,by.x.." "..by.y) check.eq(count("put back"),0,by.x.." "..by.y)
      end
      over() end)
    check.run("he grinds and the map itself takes him away (no Lua): taken when it is farther than he has come in the last ticks"..name,function()
      local over=begin()
      for _,by in ipairs{vec(0,-200,0),vec(60,0,0),vec(3000,0,0)} do
        grind(first,function(t,what) return t==1 and what=="map" and by or nil end)
        check.eq(count("EXTERN"),1,by.x.." "..by.y) check.eq(count("put back"),0)
      end
      over() end)
    check.run("he grinds and the bench holds his body: put back each tick, also when none of his commands came in a tick; our own put-back is nobody's SetPos"..name,function()
      local over=begin()
      grind(first,function(t,what) if t<1 or t>40 then return nil end if what=="late" then return t%5==0 or t%5==1 end return what=="engine" and vec(t%2*4,-18,-3) or nil end,45)
      check.eq(count("EXTERN"),0) check.eq(count("why=rail")>=24,true,count("why=rail"))
      check.eq((P.pos-P.draw):Length()<.05,true)
      over() end)
  end
end
check.run("dragged 3 u a tick for 40 ticks: put back for RUN_T, then taken every tick",function()
  P.kh2soraPullRun=nil run({"host","3","6","think","40"},50)
 
  check.eq(count("why=pull"),17)
  check.eq(count("EXTERN 3"),23)
  check.eq(count("pull taken .* why=run")>0,true) end)
check.run("the feature off forgets his way; on again it needs new places",function()
 
  check.eq(P.kh2soraWay~=nil,true) KH2Sora.PushWay(P,false)
  check.eq(P.kh2soraWay,nil) end)
