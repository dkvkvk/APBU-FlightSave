-- These are release criteria, not a specification for development-only probes.
check("menu stays in menu",function()
    local m=newGame{menu=true}
    m:advance(6000)
    eq(m.travels,0,"automatic level change")
end)
for _,role in ipairs({"host","client"}) do
    local m
    check(role.." starts without Lua error",function()
        m=newGame{host=role=="host",players=2}
        m:advance(6000)
    end)
    check(role.." idle day unchanged",function() eq(m.gs.Day,1,"day") end)
    check(role.." idle cash unchanged",function() eq(m.gs.Money,0,"cash") end)
    check(role.." no automatic purchase",function() eq(m.purchases,0,"calls") end)
    check(role.." no automatic spawn",function() eq(m.spawns,0,"calls") end)
    check(role.." contract remains unchanged",function() eq(m.gs.Contracts[1].DistanceKm,28.6,"km") end)
    check(role.." route remains unchanged",function() eq(m.gs.Contracts[1].Way[1].X,1,"waypoint X") end)
    check(role.." no chat sent",function() eq(m.sent,0,"chat messages") end)
    check(role.." original equipment remains",function() eq(m.items[1]:IsValid(),true,"slot 0") end)
end
return finish()
