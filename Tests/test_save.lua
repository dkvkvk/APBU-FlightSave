-- Exercise the mod itself via its registered callbacks, never by calling a duplicate serializer.
local function snapshot(m)
    local g=m.gs
    local fields={}
    for _,k in ipairs({"Day","Cycle","Money","Quota","QuotaEarned","FlightsLeft","Upgrades","RescueLines","HereBiome","HereSky","DaySky"}) do
        fields[#fields+1]=k.."="..tostring(g[k])
    end
    return table.concat(fields,",")
end
local function equipment(m)
    local fields={}
    for _,it in ipairs(m.items) do
        if it:IsValid() then
            fields[#fields+1]=("%d/%d/%.3f"):format(it.Kind,it.ClosetSlot,it.Charge)
        end
    end
    table.sort(fields)
    return table.concat(fields,",")
end
local function state(m) return snapshot(m).."|"..equipment(m) end
local function routes(m)
    local rows={}
    for _,c in ipairs(m.gs.Contracts) do
        rows[#rows+1]=("%d %d %.2f %d %.2f %d %d %d %d %d %.2f %.2f %d %d"):format(
            c.Biome,c.Seed,c.DistanceKm,c.Danger,c.PayMul,c.Hour,c.Sky,c.SkyFrom,c.SkyTo,c.bTame,
            c.RidgeX,c.RidgeAlt,c.bNight,#c.Cells)
        for _,v in ipairs(c.Cells) do rows[#rows+1]=("C %.2f %.2f %.2f %d %.2f"):format(v.X,v.Y,v.R,v.Type,v.Power) end
        for _,v in ipairs(c.Way) do rows[#rows+1]=("W %.2f %.2f"):format(v.X,v.Y) end
    end
    return table.concat(rows,"|")
end
local function fill(m)
    local g=m.gs
    g.Day,g.Cycle,g.Money,g.Quota,g.QuotaEarned,g.FlightsLeft=7,2,4100,4500,1234,2
    g.Upgrades,g.RescueLines,g.HereBiome,g.HereSky,g.DaySky=3,1,5,2,99999
    for _,k in ipairs(m.registrations) do if k:lower():match("rescue") then m.gm[k]=1 end end
end
local function errlog(m)
    return m.toasts[#m.toasts] or m.chat[#m.chat] or m.logs[#m.logs] or "no message"
end
local function ready(opts)
    local m=newGame(opts)
    m:advance(6000)
    return m
end
local function command(m,verb,slot,other)
    local hook=m.hooks["/Script/TrashJet.TJPlayerController:ServerCrewChat"]
    assert(hook,"chat hook unavailable: "..errlog(m))
    m:say("/"..verb.." "..(slot or 1),other)
    m:advance(1000)
end
local function save(m,slot) command(m,"save",slot) end
local function restore(m,slot) command(m,"load",slot) end
local base="c:/qa/local/trashjet/saved/savemod/"
local slot1=base.."slots/slot_1.json"
local function seed(custom)
    local m=ready{players=2}
    fill(m)
    if custom then custom(m) end
    local before=m.writes
    save(m)
    assert(m.writes>before and m.files[slot1],"no file after save: "..errlog(m))
    return m
end
local function primary(m)
    return slot1,assert(m.files[slot1],"slot missing")
end
local function sameFiles(m,orig)
    for k,v in pairs(orig) do if k:find("/slots/") then assert(m.files[k]==v,"modified: "..k) end end
    for k in pairs(m.files) do if k:find("/slots/") then assert(orig[k]~=nil,"new file: "..k) end end
end
check("host writes a checkpoint",function()
    local m=seed()
    local p,v=primary(m)
    assert(#v>30,"empty save")
    print("    primary",p,#v,"bytes")
end)
check("host saves, restarts and restores shared progress",function()
    local a=seed()
    local b=ready{files=a.files,players=2}
    restore(b)
    eq(snapshot(b),snapshot(a),errlog(b))
end)
check("routes, weather and waypoints survive changing array lengths",function()
    local a=seed(function(m)
        local c=m.gs.Contracts[1]
        c.Seed,c.DistanceKm,c.PayMul,c.Sky=792,43.0,2.96,1
        c.Cells={{X=15000,Y=-500,R=3000,Type=2,Power=.75},{X=35000,Y=800,R=4000,Type=3,Power=.85}}
        c.Way={{X=10000,Y=-1000},{X=25000,Y=1200},{X=50000,Y=0}}
        m.gs.Contracts[2].Cells={}
        m.gs.Contracts[2].Way={{X=19260,Y=0}}
    end)
    local b=ready{files=a.files,players=2}
    restore(b)
    eq(routes(b),routes(a),errlog(b))
end)
check("new room idle 5 minutes preserves old manual slot",function()
    local a=seed()
    local p,v=primary(a)
    local b=ready{files=a.files,players=2}
    b:advance(300000)
    assert(b.files[p]==v,"manual save was overwritten")
end)
check("empty slot leaves current progress unchanged",function()
    local m=ready()
    fill(m)
    local before=state(m)
    restore(m)
    eq(state(m),before)
end)
for _,verb in ipairs({"save","load"}) do
    check("guest chat on host cannot "..verb,function()
        local a=seed()
        local m=ready{files=a.files,players=2}
        local before=state(m)
        command(m,verb,1,true)
        sameFiles(m,a.files)
        eq(state(m),before)
    end)
    check("client cannot "..verb,function()
        local a=seed()
        local m=ready{files=a.files,players=2,host=false}
        local before=state(m)
        command(m,verb)
        sameFiles(m,a.files)
        eq(state(m),before)
    end)
    for phase=1,7 do
        check("phase "..phase.." blocks lobby "..verb,function()
            local a=seed()
            local m=ready{files=a.files,players=2}
            m.gs.Phase=phase
            local before=state(m)
            command(m,verb)
            sameFiles(m,a.files)
            eq(state(m),before)
        end)
    end
end
check("reload preserves slot charges and purchased tools",function()
    local a=seed(function(m)
        m.items[1].Charge=0.42
        m.items[2].Charge=0.73
        m:item(50,-1,0.65)
        m:item(1,-1,0.91)
    end)
    local m=ready{files=a.files}
    restore(m)
    eq(equipment(m),equipment(a),errlog(m))
end)
check("repeated load does not duplicate equipment",function()
    local a=seed(function(m) m:item(50,-1,0.65) end)
    local m=ready{files=a.files}
    restore(m)
    eq(equipment(m),equipment(a))
    m:advance(8000)
    restore(m)
    eq(equipment(m),equipment(a))
end)
for _,failure in ipairs({"open","write","flush","close","rename"}) do
    check(failure.." failure retains last usable save",function()
        local a=seed()
        local p,v=primary(a)
        local m=ready{files=a.files}
        fill(m)
        m.gs.Money=1660
        m.fail.slotsOnly=true
        m.fail[failure]=true
        if failure=="rename" then m.fail.noOverwrite=true end
        save(m)
        if not m.injected[failure] then skip("no such I/O in this path") end
        local b=ready{files=m.files}
        restore(b)
        if snapshot(b)==snapshot(m) and m.files[p]~=v then
            assert((function() for _,bytes in pairs(m.files) do if bytes==v then return true end end end)(),
                "new image readable but old copy lost on I/O error")
            return
        end
        eq(snapshot(b),snapshot(a),errlog(m))
    end)
end
for _,pos in ipairs({0,0.25,0.5,0.9}) do
    check("truncated to "..math.floor(pos*100).."% does not partially restore",function()
        local a=seed(function(m) m:item(50,-1,0.65) end)
        local p,v=primary(a)
        local m=ready{files={[p]=v:sub(1,math.floor(#v*pos))}}
        local before=state(m)
        restore(m)
        eq(state(m),before,errlog(m))
    end)
end
check("on day 2 F6 to auto 4 then F5 must not overwrite manual slot 1",function()
    local a=seed()
    local m=ready{files=a.files}
    m.gs.Day=2
    m:press("F6")
    m:advance(750)
    m:press("F5")
    sameFiles(m,a.files)
end)
check("default fresh room requires second press to overwrite day 7",function()
    local a=seed()
    local m=ready{files=a.files}
    m:press("F5")
    sameFiles(m,a.files)
end)
for _,arg in ipairs({"7","auto1","slot_9"}) do
    check("invalid /save "..arg.." must not overwrite manual slot 1",function()
        local a=seed()
        local m=ready{files=a.files}
        m:say("/save "..arg)
        sameFiles(m,a.files)
    end)
end
check("spawn failure leaves original equipment and progress intact",function()
    local a=seed(function(m) m:item(50,-1,.68) end)
    local m=ready{files=a.files}
    local before=state(m)
    m.fail.spawn=true
    restore(m)
    eq(state(m),before,errlog(m))
end)
local function field(m,key)
    return assert(m.json.decode(m.files[base.."bridge_state.json"]))[key]
end
local function bridge(m,action,slot,when)
    m.files[base.."bridge_cmd.json"]=m.json.encode({action=action,slot=slot or "slot_1",
        sentAt=when or 1800000000+math.floor(m.now/1000)})
    m:advance(400)
end
local function modify(m,fn)
    local t=m.json.decode(m.files[slot1])
    fn(t)
    m.files[slot1]=m.json.encode(t)
end
check("F5 saves selected slot and F9 requires confirmation",function()
    local m=ready()
    fill(m)
    m:press("F7") m:advance(600) m:press("F5")
    assert(m.files[base.."slots/slot_2.json"] and not m.files[slot1])
    m.gs.Day=1
    m:advance(600) m:press("F9")
    eq(m.gs.Day,1)
    m:advance(600) m:press("F9") m:advance(500)
    eq(m.gs.Day,7)
end)
check("F9 confirmation expires",function()
    local m=ready{files=seed().files}
    m:press("F9") m:advance(5200) m:press("F9")
    eq(m.gs.Day,1)
end)
check("client hotkeys cannot change the manual save or room",function()
    local a=seed()
    local m=ready{host=false,players=2,files=a.files}
    m:press("F5") m:advance(600) m:press("F9") m:advance(600) m:press("F9")
    eq(m.gs.Day,1) sameFiles(m,a.files)
end)
check("plane wear survives a restart",function()
    local a=seed(function(m)
        m.plane.WindowBroken,m.plane.WindowPatched,m.plane.F.Hull,m.plane.F.Fuel=5,1,76.5,.63
    end)
    local m=ready{files=a.files}
    restore(m)
    eq(m.plane.WindowBroken,5) eq(m.plane.WindowPatched,1) eq(m.plane.F.Hull,76.5) eq(m.plane.F.Fuel,.63)
end)
check("player with unique nickname restores stats",function()
    local a=seed(function(m) m.players[2].Served=19 end)
    local m=ready{files=a.files,players=2}
    restore(m)
    eq(m.players[1].Served,0) eq(m.players[2].Served,19)
end)
check("same nickname never transfers the other player's stats",function()
    local function sameName(m) m.players[2].GetPlayerName=m.players[1].GetPlayerName end
    local a=seed(function(m) sameName(m) m.players[1].Served=12 m.players[2].Served=19 end)
    local m=ready{files=a.files,players=2}
    sameName(m)
    restore(m)
    assert(m.players[1].Served~=19 and m.players[2].Served~=12,"stats crossed: "..m.players[1].Served.."/"..m.players[2].Served)
end)
check("late joining player recovers their own stats",function()
    local a=seed(function(m) m.players[2].Served=19 end)
    local m=ready{files=a.files,players=2}
    local guest=table.remove(m.players)
    restore(m)
    table.insert(m.players,guest)
    m:advance(10000)
    eq(guest.Served,19)
end)
if crew_source then
    local slot2=base.."slots/slot_2.json"
    local function six(names,files)
        local m=ready{players=6,files=files}
        for i=1,6 do m:assign(i,names:sub(i,i)) end
        return m
    end
    local function logged()
        local a=six("HABCDE")
        fill(a)
        for i=1,6 do
            a.players[i].Served=i*10
            a.players[i].Fixed=i
            a.players[i].Falls=i+1
        end
        save(a)
        return a
    end
    check("six players: reorder and replace, no positional inheritance",function()
        local b=six("HEFCBA",logged().files)
        b.players[3].Served=999
        restore(b)
        eq(b.gs.Day,7)
        for i,count in ipairs({10,60,0,40,30,20}) do eq(b.players[i].Served,count) end
        eq(b.players[3].Fixed,0) eq(b.players[3].Falls,0)
    end)
    check("six players: absent member returns after a new save with replacements",function()
        local b=six("HEFCBA",logged().files)
        restore(b)
        b.players[3].Served=7
        save(b,2)
        local d=assert(b.json.decode(b.files[slot2]))
        eq(#d.meta.crewNames,6) eq(d.meta.crewCount,6) eq(d.crewStats.D,nil)
        eq(d.crewHistory["name:D"].Served,50)
        local c=six("HFDABE",b.files)
        restore(c,2)
        eq(c.players[2].Served,7)
        eq(c.players[3].Served,50) eq(c.players[3].Fixed,5) eq(c.players[3].Falls,6)
    end)
    check("disconnect, resave as five, rejoin in same lobby",function()
        local b=six("HABCDE",logged().files)
        restore(b)
        b.players[4].Served=49
        b:advance(800)
        local away=table.remove(b.players,4)
        b:advance(800)
        save(b,2)
        local d=assert(b.json.decode(b.files[slot2]))
        eq(d.meta.crewCount,5) eq(d.crewStats.C,nil) eq(d.crewHistory["name:C"].Served,49)
        away.Served,away.Fixed,away.Falls=0,0,0
        table.insert(b.players,away)
        b:advance(1200)
        eq(away.Served,49)
        away.Served=51
        b:advance(2000)
        eq(away.Served,51)
    end)
    check("late team member recovers even when seen after boarding",function()
        local b=six("HABCDE",logged().files)
        local late=table.remove(b.players,4)
        restore(b)
        b.gs.bGateOpen=true b.gs.Phase=1
        table.insert(b.players,late)
        b:advance(1200)
        eq(late.Served,40)
    end)
    check("return after autosave without original crew",function()
        local m=ready{files=logged().files}
        restore(m)
        m:advance(11000)
        m.gs.Phase=6 m:advance(800)
        m.gs.Day=8 m.gs.Phase=0 m:advance(5000)
        local old=assert(m.json.decode(m.files[base.."slots/auto_1.json"]))
        eq(old.meta.crewCount,1) eq(old.meta.isMultiplayer,false)
        eq(old.crewHistory["name:D"].Served,50)
    end)
    check("loading an unrelated slot never merges previous crew",function()
        local a=logged()
        local slot=a.files[slot1]
        local other=seed(function(m) m.players[2].Served=98 end)
        local b=ready{files={[slot1]=slot,[slot2]=other.files[slot1]},players=2}
        restore(b) restore(b,2)
        save(b,3)
        local d=assert(b.json.decode(b.files[base.."slots/slot_3.json"]))
        eq(d.crewHistory["name:D"],nil)
        eq(b.players[2].Served,98)
    end)
    check("legacy anonymous roster still loads when names are unique",function()
        local a=logged()
        local d=a.json.decode(a.files[slot1])
        d.crewHistory=nil
        a.files[slot1]=a.json.encode(d)
        local b=six("HEFCBA",a.files)
        restore(b)
        eq(b.players[2].Served,60) eq(b.players[3].Served,0)
    end)
    check("duplicate guest names are not assigned by join order",function()
        local b=six("HEACAA",logged().files)
        restore(b)
        eq(b.players[3].Served,0) eq(b.players[5].Served,0) eq(b.players[6].Served,0)
        save(b,2)
        local d=assert(b.json.decode(b.files[slot2]))
        eq(d.crewStats.A,nil) eq(d.crewHistory["name:A"].Served,20)
    end)
    check("two synthetic Steam accounts share a name and change order",function()
        local a=ready{players=3}
        fill(a)
        a:assign(2,"相同的名字","76561197960265731").Served=3
        a:assign(3,"相同的名字","76561197960265732").Served=14
        save(a)
        local b=ready{files=a.files,players=3}
        b:assign(2,"相同的名字","76561197960265732")
        b:assign(3,"已改名","76561197960265731")
        restore(b)
        eq(b.players[2].Served,14) eq(b.players[3].Served,3)
    end)
    check("new account using prior nickname starts fresh",function()
        local a=seed(function(m) m:assign(2,"X","76561197960265731").Served=17 end)
        local b=ready{files=a.files,players=2}
        b:assign(2,"X","76561197960265732")
        restore(b)
        eq(b.players[2].Served,0)
    end)
    check("cleared campaign does not retain historical records",function()
        local b=six("HEFCBA",logged().files)
        restore(b)
        b.gs.bFired=true b:advance(800)
        b.gs.bFired=false b.gs.Day=1 b:advance(800)
        save(b,2)
        eq(b.json.decode(b.files[slot2]).crewHistory["name:D"],nil)
    end)
end
check("five flights preserve the last four checkpoints in order",function()
    local m=ready()
    for day=2,6 do
        m.gs.Phase=6 m:advance(1200)
        m.gs.Day=day m.gs.Phase=0 m:advance(11600)
    end
    for i=1,4 do
        local t=assert(m.json.decode(m.files[base.."slots/auto_"..i..".json"]))
        eq(t.gameState.Day,7-i) eq(t.meta.slot,"auto_"..i)
    end
end)
check("loading from result screen does not autosave restored day as new flight",function()
    local a=seed()
    local m=ready{files=a.files}
    m.gs.Phase=6 m.gs.Day=3 m:advance(1000)
    restore(m)
    m.gs.Phase=0 m.gs.Day=4 m:advance(3200)
    eq(m.gs.Day,7)
    local f=m.files[base.."slots/auto_1.json"]
    if f then eq(m.json.decode(f).gameState.Day,4,"auto_1 day") end
end)
check("queued load waits for lobby and then restores",function()
    local m=ready{files=seed().files}
    m.gs.bStaging=true
    restore(m)
    eq(m.gs.Day,1) eq(field(m,"pendingLoadSlot"),"slot_1")
    m.gs.bStaging=false m:advance(2500)
    eq(m.gs.Day,7)
end)
check("cancel while still in staging",function()
    local m=ready{files=seed().files}
    m.gs.bStaging=true restore(m)
    bridge(m,"cancel_pending")
    m.gs.bStaging=false m:advance(2400)
    eq(m.gs.Day,1)
end)
check("cancel during pending load delay",function()
    local m=ready{files=seed().files}
    m.gs.bStaging=true restore(m)
    m.gs.bStaging=false m:advance(400)
    bridge(m,"cancel_pending")
    m:advance(2500)
    eq(m.gs.Day,1,"cancel ignored")
end)
check("stale UI request cannot overwrite a new session",function()
    local a=seed()
    local m=ready{files=a.files}
    bridge(m,"save","slot_1",1799900000)
    sameFiles(m,a.files)
end)
check("uninitialized plane cannot overwrite real progress",function()
    local a=seed()
    local m=ready{files=a.files}
    m.gs.Plane=nil
    save(m)
    sameFiles(m,a.files)
end)
check("boarding gate opening cannot overwrite the last good save",function()
    local a=seed()
    local m=ready{files=a.files}
    m.gs.bGateOpen=true
    save(m)
    sameFiles(m,a.files)
end)
for _,case in ipairs({
    {"unsupported version",function(d) d.version=99 end},
    {"missing money",function(d) d.gameState.Money=nil end},
    {"missing items",function(d) d.items=nil end},
    {"invalid items container",function(d) d.items={unexpected=true} end},
    {"missing contract",function(d) table.remove(d.gameState.Contracts) end},
    {"fractional Day",function(d) d.gameState.Day=4.5 end},
    {"unknown item kind",function(d) d.items[1].Kind=255 end},
    {"bad item entry",function(d) d.items[1]=false end}
}) do
    check("reject "..case[1].." before changing the room",function()
        local m=ready{files=seed().files}
        local before=state(m)
        modify(m,case[2])
        restore(m)
        eq(state(m),before,errlog(m))
    end)
end
check("bad checkpoint never blocks a later valid load",function()
    local a=seed()
    local m=ready{files=a.files}
    modify(m,function(d) d.items=nil d.gameState.Day=4 end)
    pcall(restore,m)
    m.files[slot1]=a.files[slot1]
    restore(m)
    eq(m.gs.Day,7,errlog(m))
end)
check("trailing non-JSON input is refused by actual loader",function()
    local m=ready{files=seed().files}
    m.files[slot1]=m.files[slot1]..'{"Day":2}'
    restore(m)
    eq(m.gs.Day,1)
end)
if fixture then
    check("real test flight: load and resave with 12 retired actors still enumerated",function()
        local m=ready{files={[slot1]=fixture},pendingObjects=true}
        local t=m.json.decode(fixture)
        restore(m)
        eq(m.gs.Day,t.gameState.Day) eq(m.gs.Money,t.gameState.Money)
        eq(m.plane.F.Hull,t.plane.Hull)
        save(m,2)
        local re=assert(m.json.decode(m.files[base.."slots/slot_2.json"]))
        eq(#re.items,#t.items)
        for i,it in ipairs(re.items) do
            eq(it.Kind,t.items[i].Kind) eq(it.ClosetSlot,t.items[i].ClosetSlot) eq(it.Charge,t.items[i].Charge)
        end
    end)
end
return finish()
