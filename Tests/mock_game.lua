-- A local simulation. No process access, network, game commands or real paths are exposed.
local function copy(t)
    local ret = {}
    for k,v in pairs(t) do ret[k] = v end
    return ret
end
local function array(t)
    local ops = {}
    function ops:GetArrayNum() return #self end
    function ops:Empty() for i=#self,1,-1 do self[i]=nil end end
    function ops:ForEach(fn)
        for i,v in ipairs(self) do
            if fn(i, {get=function() return v end}) then break end
        end
    end
    return setmetatable(t or {}, {__index=ops})
end
-- A property assignment to a reflected array keeps the UE-style array interface.
local function arraysOn(target,keys)
    local data={}
    for _,k in ipairs(keys) do data[k]=array(target[k]) target[k]=nil end
    return setmetatable(target,{__index=data,__newindex=function(t,k,v)
        if data[k] then data[k]=array(v) else rawset(t,k,v) end
    end})
end
local id = 0
local function obj(name, fields)
    local o = fields or {}
    id=id+1
    local addr=id
    function o:GetAddress() return addr end
    function o:IsValid() return not self.destroyed end
    function o:GetFullName() return name.." /Game/TJ/Maps/L_Game.L_Game:PersistentLevel."..name.."_1" end
    function o:ForceNetUpdate() self.netUpdates=(self.netUpdates or 0)+1 end
    return o
end
local function text(s)
    return setmetatable({ToString=function() return s end},{__tostring=function() return s end})
end
local function nop() end
local function fileSystem(m)
    local io,os = {},{time=function() return 1800000000+math.floor(m.now/1000) end,
                       clock=function() return m.now/1000 end, date=os.date, difftime=os.difftime}
    function os.getenv(k) return ({LOCALAPPDATA="C:\\QA\\Local",USERPROFILE="C:\\QA",TJ_SAVE_LEGACY_BRIDGE="1"})[k] end
    local function path(p) return p:gsub("\\","/"):lower() end
    local function fault(op,count,p)
        if m.fail.slotsOnly and not p:match("/slots/[^/]+%.json") then return false end
        if m.fail[op]==true or (count and m.fail[op]==count) then
            m.injected[op]=(m.injected[op] or 0)+1
            return true
        end
    end
    function os.remove(p)
        p=path(p)
        if fault("remove",nil,p) or not m.files[p] then return nil, "remove failed" end
        m.files[p]=nil
        return true
    end
    function os.rename(src,dst)
        src,dst=path(src),path(dst)
        m.renames=m.renames+1
        if fault("rename",m.renames,dst) or not m.files[src] or m.files[dst] then return nil,"rename failed" end
        m.files[dst],m.files[src]=m.files[src],nil
        return true
    end
    function io.open(p,mode)
        p,mode=path(p),(mode or "r"):sub(1,1)
        if mode=="r" and m.files[p]==nil then return nil,"missing file" end
        if mode~="r" then
            if fault("open",nil,p) or (m.fail.noOverwrite and p:match("/slots/[^/]+%.json$") and m.injected.rename) then return nil,"denied" end
            m.writes=m.writes+1
            if mode=="w" or not m.files[p] then m.files[p]="" end
        end
        local f={pos=1}
        function f:write(...)
            assert(mode~="r" and not self.closed)
            local data=table.concat({...})
            if fault("write",nil,p) then
                m.files[p]=m.files[p]..data:sub(1,math.floor(#data/2))
                return nil,"no space"
            end
            m.files[p]=m.files[p]..data
            return self
        end
        function f:read(fmt)
            assert(not self.closed)
            local data=m.files[p]
            if fmt=="*a" or fmt=="a" or fmt=="*all" then
                local rest=data:sub(self.pos)
                self.pos=#data+1
                return rest
            end
            if self.pos>#data then return nil end
            if type(fmt)=="number" then
                self.pos=self.pos+fmt
                return data:sub(self.pos-fmt,self.pos-1)
            end
            local eol=data:find("\n",self.pos,true) or #data+1
            local row=data:sub(self.pos,eol-1):gsub("\r$","")
            self.pos=eol+1
            return row
        end
        function f:lines() return function() return self:read() end end
        function f:flush() if fault("flush",nil,p) then return nil,"flush failed" end return true end
        function f:close()
            self.closed=true
            if mode~="r" and fault("close",nil,p) then
                m.files[p]=m.files[p]:sub(1,math.floor(#m.files[p]/2))
                return nil,"close failed"
            end
            return true
        end
        return f
    end
    function io.lines(p) return assert(io.open(p,"r")):lines() end
    return io,os
end

function newGame(opts)
    opts=opts or {}
    local m={now=0, files=copy(opts.files or {}), fail={}, injected={}, writes=0, renames=0, registrations={},chat={},
             loops={},queue={},hotkeys={},hooks={},logs={},toasts={},travels=0,purchases=0,spawns=0,sent=0,
             host=opts.host~=false,menu=opts.menu==true,items={},stations={},players={}}
    local world=obj("World")
    local gs=obj("TJGameState",{
        Phase=0,bStaging=false,bFired=false,Money=0,Upgrades=0,RescueLines=0,
        Quota=1500,QuotaEarned=0,FlightsLeft=3,Cycle=0,Day=1,HereBiome=3,HereSky=0,
        DaySky=41319,SelectedContract=-1,bGateOpen=false,SeatsTaken=0,bCheckingPassports=false,
        Contracts=array({{Biome=1,DistanceKm=28.6,Seed=22165,Danger=1,PayMul=2.46,Cells=array(),Way=array({{X=1,Y=2}})},
                         {Biome=5,DistanceKm=48.2,Seed=45868,Danger=2,PayMul=3.49,Cells=array(),Way=array()},
                         {Biome=6,DistanceKm=81.6,Seed=28940,Danger=2,PayMul=5.69,Cells=array(),Way=array()}})})
    for i,c in ipairs(gs.Contracts) do
        c.RidgeX,c.RidgeAlt=0,0
        c.bTame,c.bNight,c.Hour,c.Sky,c.SkyFrom,c.SkyTo=1,0,0,0,0,100
        if i>1 then
            c.bTame=0
            c.Cells=array({{X=140.5,Y=200,R=10,Type=1,Power=0.75},{X=900,Y=625,R=100,Type=3,Power=0.5}})
            c.Way=array({{X=2,Y=4},{X=8,Y=12},{X=30,Y=11},{X=34,Y=4}})
        end
        arraysOn(c,{"Cells","Way"})
    end
    arraysOn(gs,{"Contracts"})
    local plane=obj("TJPlane",{F={Hull=100,Fuel=1,bGear=true,bFlaps=false,bDoorOpen=true},
            WindowBroken=0,WindowPatched=0,OnRep_Windows=nop})
    local gm=obj("TJGameMode",{Lots=array({{}, {}}),GM_RescueLinesShadow=0})
    local pc=obj("TJPlayerController",{IsLocalController=function() return true end})
    local crew=obj("TJCrew")
    local gps=obj("GameplayStatics")
    m.gs,m.plane,m.gm,m.pc,m.crew,m.world=gs,plane,gm,pc,crew,world
    gs.Plane=plane
    gs.PlayerArray=array(m.players)
    function m:assign(i,name,steam)
        local ps = self.players[i]
        ps.GetPlayerName=function() return text(name) end
        ps.UniqueId=nil
        if steam then
            local bytes={17,9}
            for byte in ("0"..steam):gmatch("..") do bytes[#bytes+1]=tonumber(byte,16) end
            ps.UniqueId={ReplicationBytes=array(bytes)}
        end
        return ps
    end
    for i=1,(opts.players or 1) do
        m.players[i]=obj("TJPlayerState",{bHost=m.host and i==1,bReady=false,ColorIndex=i-1,Look=2496,
                          Served=0,Fixed=0,Falls=0})
        m.players[i].GetPlayerName=function() return text("测试玩家"..i) end
    end
    pc.PlayerState=m.players[1]
    pc.Pawn=crew
    function pc:ClientCrewChat(_,message) table.insert(m.chat,tostring(message)) end
    function m:say(s,remote)
        local sender=pc
        if remote then
            sender=obj("TJPlayerController",{IsLocalController=function() return false end,
                PlayerState=m.players[2],HasAuthority=function() return m.host end,ClientCrewChat=pc.ClientCrewChat})
        end
        self.sent=self.sent+1
        local function param(v) return {get=function() return v end} end
        local callback=self.hooks["/Script/TrashJet.TJPlayerController:ServerCrewChat"]
        if callback then callback(param(sender),param(text(s))) end
        self:advance(0)
    end
    function pc:ServerCrewChat(s) m:say(s,false) end
    function pc:GetWorld() return world end
    function pc:K2_GetPawn() return crew end
    function crew:IsLocallyControlled() return true end
    function crew:ServerRelease()
        if self.Held and not m.fail.release then self.Held.Holder=nil self.Held=nil end
    end
    function gs:HasAuthority() return m.host end
    pc.HasAuthority=gs.HasAuthority
    function gs:GetWorld() return world end
    function gs:MultiToast(t) table.insert(m.toasts,tostring(t)) end
    gs.MultiSound2D=nop
    function gps:OpenLevel() m.travels=m.travels+1 end
    function crew:ServerInteract(st)
        m.purchases=m.purchases+1
        if st.Kind==25 and st.Index==7 and gs.Money>=st.Price then
            gs.RescueLines=gs.RescueLines+1
            gm.GM_RescueLinesShadow=gm.GM_RescueLinesShadow+1
            gs.Money=gs.Money-st.Price
        elseif st.Kind==25 and st.Index==4 and gs.Money>=st.Price then
            m:item(50,-1).Holder=crew
            gs.Money=gs.Money-st.Price
        end
    end
    for i,price in ipairs({120,70,60,40,1800,1200,1300,900,2200,3000}) do
        m.stations[i]=obj("TJStation",{Kind=25,Index=i-1,Price=price,State=0})
    end
    function m:item(kind,slot,charge)
        local item=obj("TJItem",{Kind=kind,ClosetSlot=slot,Charge=charge or 1,Seed=192,Parked=0,
            CargoLot=-1,bSecured=false,bOpened=false,bActive=false,
            OnRep_Kind=nop,OnRep_ClosetSlot=nop,OnRep_CargoLot=nop,OnRep_Secured=nop,OnRep_Opened=nop})
        item.Mesh=obj("Mesh",{StaticMesh=obj("StaticMesh"),IsSimulatingPhysics=function() return true end})
        item.RootComponent=item.Mesh
        function item:IsActorBeingDestroyed() return self.destroyed==true end
        function item:K2_TeleportTo(l,r) self.location=l self.rotation=r return true end
        item.bReplicates=true
        function item:K2_GetActorLocation() return self.location or {X=-510,Y=-149,Z=80} end
        function item:K2_GetActorRotation() return self.rotation or {Pitch=0,Yaw=0,Roll=0} end
        function item:IsA(cls) return cls:GetFullName():find("TJItem",1,true)~=nil end
        function item:K2_SetActorLocationAndRotation(l,r) self.location=l self.rotation=r end
        item.OnRep_Tint=nop
        function item:K2_DestroyActor()
            if opts.pendingObjects then self.RootComponent=nil else self.destroyed=true end
        end
        table.insert(m.items,item)
        return item
    end
    for i,kind in ipairs({1,1,2,3,53,4,45,11,46,11,11}) do m:item(kind,i-1) end
    m:item(35,-1).Parked=2
    function gps:BeginDeferredActorSpawnFromClass()
        m.spawns=m.spawns+1
        if m.fail.spawn==true or m.fail.spawn==m.spawns then return nil end
        return m:item(0,-1)
    end
    function gps:FinishSpawningActor(item,xform) item.location=xform.Translation return item end
    local objects={TJGameState=gs,TJGameMode=gm,TJPlayerController=pc,PlayerController=pc,TJCrew=crew,TJPlane=plane,
                   TJPlayerState=m.players[1],TJOutsideWorld=obj("TJOutsideWorld",{BoardTexts=array()})}
    local function first(k)
        if opts.window and k=="TJPlayerController" then return pc end
        if m.menu or (k=="TJGameMode" and not m.host) then return nil end
        return objects[k]
    end
    local function all(k)
        if opts.window and k=="TJPlayerController" then return {pc} end
        if m.menu then return {} end
        local arr=({TJItem=m.items,TJStation=m.stations,TJPlayerState=m.players})[k]
        if not arr then return {first(k)} end
        local alive={}
        for _,v in ipairs(arr) do if v:IsValid() then table.insert(alive,v) end end
        return alive
    end
    local helpers={GetWorld=function() return world end,GetGameplayStatics=function() return gps end,
                   GetKismetMathLibrary=function() return obj("Math",{MakeTransform=function(_,l,r,s)
                       return {Translation=l,Rotation=r,Scale3D=s} end}) end,
                   GetPlayerController=function() return first("TJPlayerController") end,
                   GetGameStateBase=function() return first("TJGameState") end,
                   GetGameModeBase=function() return first("TJGameMode") end}
    if not m.menu then
        world.GameState=gs
        if m.host then world.AuthorityGameMode=gm end
    end
    local function keyTable() return setmetatable({}, {__index=function(_,k) return k end}) end
    local env={assert=assert,error=error,ipairs=ipairs,pairs=pairs,next=next,pcall=pcall,xpcall=xpcall,
        rawget=rawget,rawset=rawset,rawequal=rawequal,select=select,setmetatable=setmetatable,
        math=copy(math),string=copy(string),table=copy(table),utf8=copy(utf8),_VERSION=_VERSION,
        tonumber=tonumber,tostring=tostring,type=type,FName=function(s) return s end,FText=text,
        FString=text,FindFirstOf=first,FindAllOf=all,StaticFindObject=function(k) return obj(k) end,
        Key=keyTable(),ModifierKey=keyTable(),IsValid=function(v) return v and v:IsValid() end}
    env._G=env
    env.PropertyTypes=keyTable()
    env.RegisterCustomProperty=function(p)
        if opts.noCustom then error("mock rejected unsupported property") end
        table.insert(m.registrations,p.Name)
        gm[p.Name]=0
    end
    env.debug={getinfo=function() return {source="@D:\\QA\\Mods\\Save\\Scripts\\main.lua",short_src="main.lua"} end}
    env.io,env.os=fileSystem(m)
    env.require=function(k)
        if k=="UEHelpers" then return helpers end
        if k=="crew" and crew_source then
            if not m.crewTracker then m.crewTracker=assert(load(crew_source,"@crew.lua","t",env))() end
            return m.crewTracker
        end
        if k=="flightdesk" and flightdesk_source then
            if not m.flightdesk then m.flightdesk=assert(load(flightdesk_source,"@flightdesk.lua","t",env))() end
            return m.flightdesk
        end
        if k=="json" and json_source then
            if not m.json then m.json=assert(load(json_source,"@json.lua","t",env))() end
            return m.json
        end
        error("unavailable module "..k)
    end
    if json_source then m.json=env.require("json") end
    env.print=function(...) local msgs={} for i,v in ipairs({...}) do msgs[i]=tostring(v) end
        table.insert(m.logs,table.concat(msgs,"\t")) end
    env.RegisterKeyBind=function(key,mods,fn)
        local name=fn and (table.concat(mods,"+").."+"..key) or key
        m.hotkeys[name]=fn or mods
    end
    env.RegisterHook=function(name,fn)
        m.hooks[name]=fn
        return 1,2
    end
    env.ExecuteInGameThread=function(f) return f() end
    env.ExecuteWithDelay=function(ms,f) table.insert(m.queue,{time=m.now+ms,fn=f}) end
    env.LoopAsync=function(ms,f) table.insert(m.loops,{time=m.now+ms,ms=ms,fn=f}) end
    function m:advance(ms)
        local untilTime=self.now+ms
        for count=1,5000 do
            local due,idx,list
            for _,ls in ipairs({self.queue,self.loops}) do
                for i,ev in ipairs(ls) do
                    if ev.time<=untilTime and (not due or ev.time<due.time) then due,idx,list=ev,i,ls end
                end
            end
            if not due then self.now=untilTime return end
            self.now=due.time
            table.remove(list,idx)
            if not due.fn() and due.ms then due.time=self.now+due.ms table.insert(self.loops,due) end
        end
        error("event limit")
    end
    function m:press(key)
        local fn=assert(self.hotkeys[key],"unregistered key "..key)
        fn()
        self:advance(0)
    end
    if opts.window then attachUMG(env,m,helpers,opts) end
    local fn=assert(load(source,"@main.lua","t",env))
    fn()
    return m
end
local fails,passes,skips=0,0,0
function skip(reason) error("SKIP "..reason,0) end
function check(name,f)
    local budget=0
    debug.sethook(function() budget=budget+1 if budget>1000 then error("test limit") end end,"",10000)
    local ok,err=pcall(f)
    debug.sethook()
    if not ok and tostring(err):match("^SKIP ") then
        skips=skips+1
        print("SKIP  "..name.." | "..tostring(err):sub(6))
        return
    end
    if ok then passes=passes+1 else fails=fails+1 end
    print((ok and "PASS  " or "FAIL  ")..name..(ok and "" or (" | "..tostring(err))))
end
function eq(a,b,msg)
    if a~=b then error((msg or "mismatch")..": "..tostring(a).." (expected "..tostring(b)..")",2) end
end
function finish()
    print(("passed=%d  failed=%d  skipped=%d"):format(passes,fails,skips))
    return fails
end
