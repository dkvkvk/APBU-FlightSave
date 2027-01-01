local root="c:/qa/local/trashjet/saved/savemod/slots/"
local slot=root.."slot_1.json"
local function ready(opts)
    opts=opts or {}
    opts.window=true
    local m=newGame(opts)
    m:advance(640)
    return m
end
local function seed()
    local m=ready{players=2}
    m.gs.Day,m.gs.Money,m.players[2].Served=9,6850,12
    m:press("F8") m:click("save")
    m:verify()
    assert(m.files[slot])
    return m.files
end
check("home only, never the cinematic, setup or other title pages",function()
    local m=ready{menu=true,page="intro"}
    for _,p in ipairs({"intro","boot","browser","menu-settings","joining","intro"}) do
        m.page=p m:advance(260)
        m:press("F8") m:advance(80)
        eq(m:shown("entry"),false) eq(m:shown("Panel"),false)
    end
    m.page="home" m:advance(160)
    eq(m:shown("entry"),true)
    m.page="menu-settings" m:advance(48)
    eq(m:shown("entry"),false)
    m.page="home" m:advance(240)
    eq(m:shown("entry"),true) eq(m.viewport,1)
    m:verify()
end)
check("only the in-game settings page accepts the entry and hotkey",function()
    local m=ready{page="flight",cursor=false}
    m:press("F8") m:advance(225)
    eq(m:shown("Panel"),false) eq(m.pc.bShowMouseCursor,false)
    m.pc.bShowMouseCursor=true
    for _,p in ipairs({"lobby","wardrobe","shop","crew","pause","other"}) do
        m.page=p m:advance(250) m:press("F8")
        eq(m:shown("entry"),false) eq(m:shown("Panel"),false)
    end
    m.page="settings" m:advance(260)
    eq(m:shown("entry"),true)
    m:click("entry") eq(m:shown("Panel"),true)
    m.page="pause" m:advance(64)
    eq(m:shown("Panel"),false) eq(m:shown("entry"),false)
    m.page="settings" m:advance(260) m:click("entry")
    m.pc.bShowMouseCursor=false m:advance(48)
    eq(m:shown("Panel"),false) eq(m.pc.bShowMouseCursor,false)
    m:verify()
end)
check("entry follows real Solo geometry and avoids rejoin even without resizing",function()
    local m=ready{menu=true}
    local e=m.widgets.Launcher
    local function near(a,b) assert(math.abs(a-b)<.05,tostring(a).." vs "..tostring(b)) end
    near(e.Slot.pos.X,56) near(e.Slot.pos.Y,720/m.dpi-552-77)
    m.rejoin=true m:advance(64)
    near(e.Slot.pos.Y,720/m.dpi-552-158)
    assert(e.Slot.pos.Y+68<720/m.dpi-552-81)
    m.rejoin=false m.dx,m.dy=25,30 m:advance(64)
    near(e.Slot.pos.X,56+25/m.dpi) near(e.Slot.pos.Y,750/m.dpi-552-77)
    eq(m.viewport,1)
    m:verify()
end)
check("settings launcher stays in footer at various viewport sizes",function()
    local m=ready{}
    for _,wh in ipairs({{800,600,.555},{1280,720,.666},{1707,1067,.988},{3440,1440,1.33}}) do
        m.width,m.height,m.dpi=table.unpack(wh) m:advance(265)
        local e=m.widgets.Launcher
        assert(math.abs(e.Slot.pos.X+e.Slot.size.X*e.scale.X/2-m.width/m.dpi/2)<.05)
        assert(math.abs(e.Slot.pos.Y-(m.height/m.dpi+682)/2+86)<.05)
        assert(e.Slot.size.X<400)
    end
    m.oldWidth=m.width-200 m:advance(64)
    eq(m:shown("entry"),false)
    m.oldWidth=nil m:advance(64)
    eq(m:shown("entry"),true)
    m:verify()
end)
check("unrecognized UI builds fail closed and preserve save hotkeys",function()
    for _,missing in ipairs({true,false}) do
        local m=ready{noAdapter=missing}
        m.incompatible=true m:advance(260) m:press("F8")
        eq(m:shown("Panel"),false) eq(m:shown("entry"),false)
        m:press("F5") assert(m.files[slot])
    end
end)
check("hidden page discards presses, including release after changing page",function()
    local m=ready{menu=true}
    local b=m.widgets.entry
    b.hover,b.pressed=true,true
    m:press("LEFT_MOUSE_BUTTON") m:advance(32)
    m.page="browser" m:advance(64)
    b.pressed=false m.page="home" m:advance(240)
    eq(m:shown("Panel"),false) eq(m:shown("entry"),true)
    m:verify()
end)
check("short clicks switch tab, held clicks and drag out do not double fire",function()
    local m=ready{cursor=true}
    m:click("entry","quick")
    m:click("auto")
    eq(m:shown("row5"),false)
    m:click("manual","quick")
    eq(m:shown("row5"),true)
    m:click("save","dragout")
    eq(m.files[slot],nil)
    m:click("save","keyboard")
    assert(m.files[slot])
    m:click("close")
    eq(m.mode,"both")
    m:verify()
end)
check("F8, back, modal focus and hotkey suppression",function()
    local m=ready{files=seed()}
    m:press("F8")
    eq(m.mode,"ui")
    m:click("load")
    eq(m:shown("Confirmation"),true)
    m:press("F5") m:press("F9")
    m:press("ESCAPE")
    eq(m:shown("Confirmation"),false)
    eq(m:shown("Panel"),true)
    eq(m.gs.Day,1)
    m:press("ESCAPE")
    eq(m.mode,"both") eq(m.pc.bShowMouseCursor,true)
    m:verify()
end)
check("entry -> load -> confirm -> single-player room",function()
    local m=ready{menu=true,files=seed(),players=2}
    m:click("entry") m:click("load") m:click("yes")
    eq(m:shown("cancel"),true)
    m:click("close")
    m.menu=false m.pc.bShowMouseCursor=false m:advance(2400)
    eq(m.gs.Day,9) eq(m.gs.Money,6850)
    eq(m.players[2].Served,12)
    m:verify()
end)
check("shared-only branch starts clean and keeps source intact",function()
    local files=seed()
    local m=ready{menu=true,files=files,players=2}
    m:click("entry") m:click("load") m:click("mode") m:click("yes") m:click("close")
    m.menu=false m.pc.bShowMouseCursor=false m:advance(2400)
    eq(m.gs.Day,9) eq(m.players[2].Served,0) eq(m.files[slot],files[slot])
    m:verify()
end)
check("queued load cancelled from main menu",function()
    local m=ready{menu=true,files=seed()}
    m:click("entry") m:click("load") m:click("yes") m:click("cancel") m:click("close")
    m.menu=false m.pc.bShowMouseCursor=false m:advance(2400)
    eq(m.gs.Day,1)
    m:verify()
end)
check("queued load cleared when joining somebody else's room",function()
    local m=ready{menu=true,files=seed(),host=false}
    m:click("entry") m:click("load") m:click("yes") m:click("close")
    m.menu=false m.pc.bShowMouseCursor=false m:advance(2000)
    m.menu=true m.pc.bShowMouseCursor=true m:advance(450)
    m:click("entry")
    eq(m:shown("cancel"),false)
    eq(m.gs.Day,1)
    m:verify()
end)
check("replacement after confirmation opens cannot silently change selected run",function()
    local m=ready{files=seed()}
    m:press("F8") m:click("load")
    m.files[slot]=m.files[slot].." "
    m:click("yes")
    eq(m.gs.Day,1)
    m:verify()
end)
check("queue detects change after returning to lobby",function()
    local m=ready{files=seed(),menu=true}
    m:click("entry") m:click("load") m:click("yes") m:click("close")
    m.files[slot]=m.files[slot].." "
    m.menu=false m.pc.bShowMouseCursor=false m:advance(2200)
    eq(m.gs.Day,1)
    m:verify()
end)
check("note edit, backup, cancelled and confirmed overwrite",function()
    local f=seed()
    local m=ready{files=f}
    m:press("F8") m:click("note")
    m.widgets.NoteInput.val={ToString=function() return "机组 1" end}
    m:click("yes")
    local saved=m.files[slot]
    eq(m.json.decode(saved).meta.note,"机组 1")
    eq(m.files[slot..".bak"],f[slot])
    m:click("save") m:click("back")
    eq(m.files[slot],saved)
    m:click("save") m:click("yes")
    eq(m.json.decode(m.files[slot]).gameState.Day,1)
    eq(m.files[slot..".bak"],saved)
    m:verify()
end)
check("client cannot save, rename or restore even via UI",function()
    local f=seed()
    local m=ready{files=f,host=false,players=2}
    m:press("F8")
    m:click("note") m:click("save") m:click("load")
    eq(m:shown("Confirmation"),false)
    eq(m.files[slot],f[slot]) eq(m.gs.Day,1)
    m:verify()
end)
check("corrupt slot causes no overwrite by window",function()
    local m=ready{files={[slot]="{"}}
    m:press("F8")
    m:click("note") m:click("save") m:click("load")
    eq(m:shown("Confirmation"),false) eq(m.files[slot],"{")
    m:verify()
end)
check("resizing and reopening do not grow the widget tree",function()
    local m=ready{menu=true}
    m:click("entry")
    local count=m.boxes
    for _,wh in ipairs({{800,600,.55},{1920,1080,1},{3440,1440,1.33},{3840,2160,2}}) do
        m.width,m.height,m.dpi=table.unpack(wh)
        m:advance(400)
        local pos=m.widgets.Panel.Slot.pos
        assert(pos.X>0 and pos.Y>0)
        m:click("close") m:click("entry")
    end
    eq(m.viewport,1) eq(m.boxes,count)
    m:verify()
end)
check("failure to create UMG does not disable save logic",function()
    local m=ready{badWidget=true,cursor=true}
    m:press("F8")
    m:advance(600)
    m:press("F5")
    assert(m.files[slot])
end)
return finish()
