-- One active team (up to six) per run. Former crew live in this save's history,
-- never in a global file, and never reconstitute actors or consume player slots.
local json = require("json")
local Crew = {}
local world, history, bound, blocked, settling
local previousDay, previousFired, previousStage
local function attempt(fn)
    local ok, result = pcall(fn)
    if ok then return result end
end
local function number(value)
    if type(value)~="number" or value<0 or value>2147483647 or value~=math.floor(value) then return 0 end
    return value
end
local function totals(t)
    return {Served=number(t.Served), Fixed=number(t.Fixed), Falls=number(t.Falls)}
end
local function empty(t)
    return t.Served==0 and t.Fixed==0 and t.Falls==0
end

-- FUniqueNetIdRepl can be empty (first frame or host), or a transient
-- identifier from the NULL subsystem. Accept only a public desktop Steam
-- individual account in one of the replicated decimal/packed representations.
-- Do not store arbitrary platform strings, network addresses or PlayerId.
local function individual(s)
    if type(s)=="string" and #s==17 and s:match("^%d+$")
        and s>="76561197960265729" and s<="76561202255233023" then return s end
end
local function account(ps)
    return attempt(function()
        local b=ps.UniqueId.ReplicationBytes
        local n=b:GetArrayNum()
        if n<9 or n>64 then return nil end
        local a={}
        b:ForEach(function(_,el) a[#a+1]=el:get() end)
        if #a~=n then return nil end
        if n==11 and a[2]==9 and (a[1] & 1)==1 then
            local h={}
            for i=3,n do h[#h+1]=string.format("%02x",a[i]) end
            local id=table.concat(h)
            if id:sub(1,1)=="0" then return individual(id:sub(2)) end
        elseif n>=17 then
            local raw=string.char(table.unpack(a))
            return individual(raw:match("(%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d)%z?$"))
        end
    end)
end

function Crew.reset()
    world,history,bound,blocked,settling=nil,{},{},{},{}
    previousDay,previousFired,previousStage=nil,false,false
end
Crew.reset()

local function context(gs)
    local w=gs:GetAddress()
    local day=tonumber(gs.Day) or 1
    local stage=gs.bStaging==true
    local fired=gs.bFired==true
    if w~=world or (previousFired and not fired) or (stage and not previousStage)
        or (previousDay and previousDay>1 and day==1 and not stage) then
        Crew.reset()
        world=w
    end
    previousDay,previousFired,previousStage=day,fired,stage
end

local function players(gs, withId)
    local rows,names,ids={},{},{}
    local function add(ps)
        if not ps or not ps:IsValid() or ps.bIsInactive==true or ps.bOnlySpectator==true then return end
        local name=attempt(function() return ps:GetPlayerName():ToString() end)
        if type(name)~="string" then name="" end
        local addr=ps:GetAddress()
        local host=ps.bHost==true
        local ident
        if withId and not host then
            local known=bound[addr]
            ident=known and known.id or account(ps)
        end
        local key=host and "host" or (ident and "steam:"..ident or (name~="" and "name:"..name or nil))
        if key then ids[key]=(ids[key] or 0)+1 end
        names[name]=(names[name] or 0)+1
        rows[#rows+1]={ps=ps,name=name,addr=addr,host=host,id=ident,key=key}
    end
    -- GameState.PlayerArray excludes stale PlayerStates waiting for GC.
    local ok=pcall(function() gs.PlayerArray:ForEach(function(_,el) add(el:get()) end) end)
    if not ok then
        rows,names,ids={},{},{}
        for _,ps in ipairs(FindAllOf("TJPlayerState") or {}) do add(ps) end
    end
    return rows,names,ids
end

local function displayNames(rows)
    local result=json.array()
    for _,r in ipairs(rows) do result[#result+1]=r.name~="" and r.name or "加入中" end
    return result
end
function Crew.names(gs)
    return displayNames(players(gs,false))
end

local function put(key,name,stat)
    local item=totals(stat)
    item.name=name
    history[key]=item
end
local function import(data)
    if type(data.crewHistory)=="table" then
        for key,stat in pairs(data.crewHistory) do
            if type(key)=="string" and type(stat)=="table" and type(stat.name)=="string"
                and (key=="host" or key=="name:"..stat.name or
                    (key:sub(1,6)=="steam:" and individual(key:sub(7)))) then
                put(key,stat.name,stat)
            end
        end
        return
    end
    -- v1 used a map indexed by the display name. Never infer identities from
    -- old array positions. Discard ambiguous legacy entries only.
    local counts={}
    if type(data.meta.crewNames)=="table" then
        for _,name in ipairs(data.meta.crewNames) do
            if type(name)=="string" then counts[name]=(counts[name] or 0)+1 end
        end
    end
    if type(data.crewStats)=="table" then
        for name,stat in pairs(data.crewStats) do
            if type(name)=="string" and name~="" and counts[name]==1 and type(stat)=="table" then
                put("name:"..name,name,stat)
            end
        end
    end
end
local function apply(ps,stat)
    local s=totals(stat or {})
    ps.Served,ps.Fixed,ps.Falls=s.Served,s.Fixed,s.Falls
    attempt(function() ps:ForceNetUpdate() end)
end

local function update(gs,initial,saving)
    context(gs)
    local rows,counts,ids=players(gs,true)
    local seen={}
    for _,r in ipairs(rows) do
        local key,addr,ps=r.key,r.addr,r.ps
        seen[addr]=true
        local old=bound[addr]
        local unique=key and ids[key]==1 and (r.id or r.host or counts[r.name]==1)
        if not unique and key and not r.id and not r.host then blocked[key]=true end
        if not unique or blocked[key] then
            if initial then apply(ps,nil) end
            bound[addr]=nil
        elseif old and old.key==key then
            put(key,r.name,ps)
        else
            local nameKey="name:"..r.name
            local observed=settling[addr]
            -- During join the engine can expose a provisional name. Wait one
            -- sample before assigning nickname-only stats. A load/save itself is synchronous.
            if not initial and not saving and not r.id and not r.host and observed~=key then
                settling[addr]=key
            else
                local stats=history[key]
                if not stats and key~=nameKey and counts[r.name]==1 and not blocked[nameKey] then
                    stats=history[nameKey]
                    if stats then history[nameKey]=nil end
                end
                if initial or (stats and empty(totals(ps))) then apply(ps,stats) end
                if old and old.key~=key and old.key:sub(1,5)=="name:" then
                    local stale=history[old.key]
                    if stale and empty(stale) then history[old.key]=nil end
                end
                bound[addr]={key=key,id=r.id}
                settling[addr]=nil
                put(key,r.name,ps)
            end
        end
    end
    for addr in pairs(bound) do if not seen[addr] then bound[addr]=nil end end
    for addr in pairs(settling) do if not seen[addr] then settling[addr]=nil end end
    return rows,counts
end
function Crew.tick(gs)
    update(gs,false,false)
end
function Crew.restore(gs,data,sharedOnly)
    Crew.reset()
    context(gs)
    if not sharedOnly then import(data) end
    update(gs,true,true)
end
function Crew.capture(gs)
    local rows,counts=update(gs,false,true)
    local current,archive,present={},{},{}
    for _,r in ipairs(rows) do
        if r.key then present[r.key]=true end
        if counts[r.name]==1 and r.name~="" then current[r.name]=totals(r.ps) end
    end
    for key,record in pairs(history) do
        -- Joining can briefly expose a placeholder name. Absent rows with
        -- no personal progress carry nothing to restore.
        if present[key] or not empty(record) then
            local entry=totals(record)
            entry.name=record.name
            archive[key]=entry
        end
    end
    return displayNames(rows),current,archive
end
return Crew
