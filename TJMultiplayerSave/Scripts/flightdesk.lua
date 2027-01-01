-- Native UMG overlay for TJMultiplayerSave. The controller lives in main.lua.
-- References and MIT notices for the UMG/input techniques are in NOTICE.txt.
local UE = require("UEHelpers")
local M = {}
local api, s
local serial=0
local W,H=1352,862
local function rgb(v,a)
    local function c(b)
        b=b/255
        if b<=0.04045 then return b/12.92 end
        return ((b+.055)/1.055)^2.4
    end
    return {R=c((v>>16)&255),G=c((v>>8)&255),B=c(v&255),A=a or 1}
end
local C={
    navy=rgb(0x111E42),night=rgb(0x0B1633),ink=rgb(0x122043),paper=rgb(0xFFF4DF),
    white=rgb(0xF8FAFF),pearl=rgb(0xFFF9EC),grey=rgb(0xA9BDDE),steel=rgb(0x536687),
    muted=rgb(0x7688A8),line=rgb(0x374F80),edge=rgb(0x536DA5),blue=rgb(0x203365),
    blueHot=rgb(0x304C87),blueOn=rgb(0x294684),coral=rgb(0xFF6C4B),light=rgb(0xFF9372),
    gold=rgb(0xFFD277),mint=rgb(0x79E4C7),teal=rgb(0x176B62),beige=rgb(0xE9DCC4),
    void=rgb(0,0),fog=rgb(0x050E26,.75),shade=rgb(0x02091C,.55),dim=rgb(0x243454)
}

local function valid(o)
    return o~=nil and o:IsValid()
end
local function clean(v)
    if type(v)~="string" or not utf8.len(v) then return "" end
    return v:gsub("%c"," "):gsub("%s+"," "):match("^%s*(.-)%s*$")
end
-- Limit text by approximate glyph width, including mixed CJK/Latin names.
local function crop(v,width)
    v=clean(v)
    local n=0
    for i,ch in utf8.codes(v) do
        n=n+((ch<128 and .61) or 1.04)
        if n>width then return v:sub(1,i-1).."…" end
    end
    return v
end
local function cash(x)
    local n=math.floor(tonumber(x) or 0)
    local digits=tostring(math.abs(n)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    return (n<0 and "-$" or "$")..digits
end
local function timeText(meta,short)
    local t=clean(meta.savedAt)
    if t:match("^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d") then
        return t:sub(short and 6 or 1,16):gsub("%-","/")
    end
    return "时间未知"
end
local function setText(t,str,color)
    str=tostring(str or "")
    if s.str[t]~=str then t:SetText(FText(str)) s.str[t]=str end
    if color and s.hue[t]~=color then
        t:SetColorAndOpacity({SpecifiedColor=color,ColorUseRule=0})
        s.hue[t]=color
    end
end
local function tint(im,color)
    if im and s.hue[im]~=color then im:SetColorAndOpacity(color) s.hue[im]=color end
end
local function visible(w,on,mode)
    local flag=on and (mode or 4) or 1
    if s.visible[w]~=flag then w:SetVisibility(flag) s.visible[w]=flag end
end
local function widget(class,parent,name)
    serial=serial+1
    local cls=StaticFindObject("/Script/UMG."..class)
    if not valid(cls) then error("UMG unavailable: "..class) end
    local obj=StaticConstructObject(cls,parent,FName("FD_"..(name or class).."_"..serial))
    if not valid(obj) then error("UMG failed: "..class) end
    return obj
end
local function place(parent,w,x,y,sx,sy,ax,ay)
    local sl=parent:AddChildToCanvas(w)
    sl:SetAnchors({Minimum={X=0,Y=0},Maximum={X=0,Y=0}})
    sl:SetAlignment({X=ax or 0,Y=ay or 0})
    sl:SetPosition({X=x,Y=y})
    if sx then sl:SetSize({X=sx,Y=sy}) else sl:SetAutoSize(true) end
    s.z=s.z+1
    sl:SetZOrder(s.z)
    return sl
end
local function layer(parent,x,y,w,h,name)
    local row=widget("CanvasPanel",parent,name)
    place(parent,row,x,y,w,h)
    row:SetRenderTransformPivot({X=0,Y=0})
    visible(row,true)
    return row
end
local function box(p,x,y,w,h,r,col)
    local im=widget("Image",p)
    if r and r>0 then
        im.Brush.DrawAs=4
        im.Brush.ImageSize={X=32,Y=32}
        local o=im.Brush.OutlineSettings
        o.CornerRadii={X=r,Y=r,Z=r,W=r}
        o.RoundingType=0
        o.Width=0
    end
    tint(im,col)
    place(p,im,x,y,w,h)
    visible(im,true,3)
    return im
end
-- All text is vertically centred on a baseline grid. Auto-sized text keeps
-- mixed Latin/Chinese text aligned with the game's own fallback fonts.
local function txt(p,x,y,str,sz,col,bold,align)
    local t=widget("TextBlock",p)
    t.Font.Size=sz
    if bold then t.Font.TypefaceFontName=FName("Bold") end
    setText(t,str,col)
    place(p,t,x,y,nil,nil,align or 0,.5)
    visible(t,true,3)
    return t
end
local function hit(p,key,x,y,w,h)
    local b=widget("Button",p,key)
    b:SetBackgroundColor(C.void)
    place(p,b,x,y,w,h)
    visible(b,true,0)
    local a={id=key,button=b,enabled=true,shown=true}
    if key~="shield" then
        s.actions[key]=a
        s.order[#s.order+1]=a
    end
    return a
end
local function paint(a)
    if not a.bg then return end
    local high=a.hot and a.enabled
    local bg=high and a.over or a.base
    tint(a.bg,bg)
    if a.label then setText(a.label,a.title,high and a.hotfg or a.fg) end
end
local function style(a,title,kind,enabled)
    a.title=title
    a.enabled=enabled~=false
    if not a.enabled then
        a.base,a.over,a.fg=C.dim,C.dim,C.muted
    elseif kind=="go" then
        a.base,a.over,a.fg=C.coral,C.light,C.ink
    elseif kind=="pale" then
        a.base,a.over,a.fg=C.paper,C.white,C.ink
    elseif kind=="select" then
        a.base,a.over,a.fg=C.blueOn,C.blueHot,C.white
    elseif kind=="flat" then
        a.base,a.over,a.fg=C.night,C.blueHot,C.grey
    else
        a.base,a.over,a.fg=C.blue,C.blueHot,C.white
    end
    a.hotfg=a.fg
    paint(a)
end
local function action(parent,key,x,y,w,h,title,kind,size)
    local p=layer(parent,x,y,w,h)
    local bg=box(p,0,0,w,h,12,C.blue)
    local label=txt(p,w/2,h/2-1,title,size or 21,C.white,true,.5)
    local a=hit(p,key,0,0,w,h)
    a.p,a.bg,a.label=p,bg,label
    style(a,title,kind,true)
    return a
end
local function showAction(a,on)
    a.shown=on
    visible(a.p,on)
end
-- Small original disk pictogram drawn with UMG primitives.
local function disk(p,x,y,sz,fg,bg)
    box(p,x,y,sz,sz,sz*.14,fg)
    box(p,x+sz*.22,y,sz*.5,sz*.34,1,bg)
    box(p,x+sz*.52,y+sz*.055,sz*.11,sz*.22,0,fg)
    box(p,x+sz*.19,y+sz*.54,sz*.62,sz*.46,sz*.06,bg)
    box(p,x+sz*.30,y+sz*.65,sz*.4,sz*.07,0,fg)
    box(p,x+sz*.30,y+sz*.8,sz*.4,sz*.07,0,fg)
end

local function launcher()
    local menu=s.menu
    local w=menu and 464 or 256
    local e=layer(s.top,0,0,w,68,"Launcher")
    s.entry=e
    box(e,0,4,w,63,14,C.night)
    box(e,0,0,w,63,13,C.edge)
    local bg=box(e,1.4,1.4,w-2.8,60.2,12,C.blue)
    disk(e,menu and 30 or 21,21,21,C.coral,C.night)
    local title=txt(e,menu and 63 or 54,31,"航班存档",22,C.white,false)
    box(e,w-74,12,52,39,8,C.night)
    txt(e,w-48,31,"F8",17,C.white,true,.5)
    local a=hit(e,"entry",0,0,w,65)
    a.p,a.bg,a.label=e,bg,title
    a.base,a.over,a.fg,a.hotfg=C.blue,C.blueHot,C.white,C.white
    a.title="航班存档"
    paint(a)
    visible(e,false)
end
local function buildRoot()
    local inst=UE.GetGameInstance()
    if not valid(inst) then return false end
    s.z=0
    s.str,s.hue,s.visible,s.order,s.actions={},{},{},{},{}
    local root=widget("UserWidget",inst,"FlightDesk")
    local tree=widget("WidgetTree",root)
    local can=widget("CanvasPanel",tree)
    root.WidgetTree=tree
    tree.RootWidget=can
    s.root,s.top,s.tree=root,can,tree
    launcher()
    visible(can,true)
    visible(root,true)
    root:AddToViewport(1090)
    return true
end

local function buildPanel()
    local m=layer(s.top,0,0,s.vw,s.vh,"Modal")
    s.modal=m
    s.shade=box(m,0,0,s.vw,s.vh,0,C.fog)
    s.shield=hit(m,"shield",0,0,s.vw,s.vh).button
    local p=layer(m,0,0,W,H,"Panel")
    s.panel=p
    box(p,0,10,W,H,30,C.shade)
    box(p,0,0,W,H,28,C.edge)
    box(p,2,2,W-4,H-4,27,C.navy)
    disk(p,44,38,42,C.coral,C.navy)
    txt(p,106,58,"航班存档",34,C.white,true)
    s.context=txt(p,336,61,"",20,C.grey)
    action(p,"close",1140,28,172,61,"返回   F8",nil,20)
    box(p,40,114,1272,2,0,C.line)
    action(p,"manual",40,140,235,60,"手动存档",nil,21)
    action(p,"auto",285,140,235,60,"自动存档",nil,21)
    s.rows={}
    for i=1,6 do
        local q=layer(p,40,216+(i-1)*94,480,84)
        local r={p=q}
        r.frame=box(q,0,0,480,84,14,C.line)
        r.bg=box(q,2,2,476,80,13,C.blue)
        r.square=box(q,16,14,56,56,10,C.night)
        r.num=txt(q,44,42,string.format("%02d",i),21,C.grey,true,.5)
        r.day=txt(q,92,27,"",21,C.white,true)
        r.funds=txt(q,458,27,"",20,C.white,true,1)
        r.date=txt(q,92,59,"",16,C.grey)
        r.count=txt(q,458,59,"",16,C.grey,false,1)
        r.empty=txt(q,92,42,"",20,C.grey)
        r.a=hit(q,"row"..i,0,0,480,84)
        r.a.p,r.a.bg=q,r.bg
        s.rows[i]=r
    end
    s.autoInfo=layer(p,40,626,480,122)
    txt(s.autoInfo,12,22,"航班结束，回到航站楼后自动保存。",17,C.grey)
    txt(s.autoInfo,12,60,"保留最近 4 次，01 为最新存档。",17,C.grey)
    local detail=layer(p,548,140,764,524,"Detail")
    s.detail=detail
    box(detail,0,0,764,524,18,C.paper)
    box(detail,0,0,764,102,18,C.blueOn)
    box(detail,0,74,764,28,0,C.blueOn)
    box(detail,0,98,764,5,0,C.coral)
    s.head=txt(detail,32,50,"",28,C.white,true)
    s.subtitle=txt(detail,731,52,"",18,C.white,false,1)
    local d=layer(detail,0,104,764,420)
    s.filled=d
    txt(d,32,39,"现金",18,C.steel)
    txt(d,256,39,"配额进度",18,C.steel)
    txt(d,724,39,"剩余航班",18,C.steel,false,1)
    s.money=txt(d,32,86,"",26,C.ink,true)
    s.quota=txt(d,256,86,"",22,C.ink,true)
    s.flights=txt(d,724,86,"",26,C.ink,true,1)
    box(d,32,131,700,10,5,C.beige)
    s.meter=box(d,32,131,700,10,5,C.teal)
    s.plane=txt(d,32,182,"",20,C.ink)
    s.upgrades=txt(d,32,225,"",19,C.steel)
    -- Perforation along the ticket separates the run from its passengers.
    for i=0,24 do box(d,30+28*i,262,17,2,0,C.beige) end
    box(d,-12,251,24,24,12,C.navy)
    box(d,752,251,24,24,12,C.navy)
    s.people=txt(d,32,303,"",19,C.ink,true)
    s.history=txt(d,731,303,"",17,C.teal,false,1)
    s.names=txt(d,32,346,"",18,C.steel)
    s.note=txt(d,32,389,"",17,C.steel)
    local blank=layer(detail,0,104,764,420)
    s.blank=blank
    disk(blank,350,62,64,C.steel,C.paper)
    s.blankTitle=txt(blank,382,184,"",27,C.ink,true,.5)
    s.blankHint=txt(blank,382,246,"",20,C.steel,false,.5)
    s.blankSub=txt(blank,382,293,"",20,C.steel,false,.5)
    action(p,"note",548,688,174,80,"改备注",nil,20)
    action(p,"save",738,688,272,80,"保存本局","pale",22)
    action(p,"load",1026,688,286,80,"读取存档","go",22)
    box(p,40,786,1272,2,0,C.line)
    s.status=txt(p,42,823,"",19,C.grey)
    action(p,"cancel",1100,797,210,49,"取消预约","select",18)
    -- All destructive choices have their own modal. A click on the dimmer
    -- cannot fall through into another save slot or the game's main menu.
    local veil=layer(p,0,0,W,H,"Confirmation")
    s.veil=veil
    box(veil,0,0,W,H,28,C.fog)
    hit(veil,"shield",0,0,W,H)
    local card=layer(veil,222,193,908,476)
    box(card,0,6,908,476,24,C.shade)
    box(card,0,0,908,476,24,C.paper)
    box(card,42,40,8,46,4,C.coral)
    s.dialog=txt(card,72,63,"",29,C.ink,true)
    s.warning=txt(card,44,137,"",21,C.ink)
    s.question=txt(card,44,187,"",19,C.steel)
    action(card,"mode",44,236,820,68,"本次机组",nil,20)
    s.modeHint=txt(card,44,331,"",18,C.steel)
    action(card,"back",44,374,304,70,"取消","select",22)
    action(card,"yes",364,374,500,70,"确认","go",22)
    s.card=card
    visible(veil,false)
    visible(m,false)
end

-- The game draws its own menus in Slate, outside the UMG tree. The companion
-- module only exposes the current page and a painted rectangle, in local pixels.
local readMenu
local function bindMenu()
    local src=debug.getinfo(1,"S").source
    local dir=src and src:match("^@(.+[\\/])")
    if not dir or not package or not package.loadlib then return end
    local fn,why=package.loadlib(dir.."FlightMenu.dll","ReadFlightMenu")
    if not fn then api.log("Menu adapter unavailable: "..tostring(why)) end
    return fn
end
local function locate()
    if not readMenu or not s.pc.bShowMouseCursor then return false end
    local hud=s.pc:GetHUD()
    local gi=UE.GetGameInstance()
    if not valid(hud) or not valid(gi) then return false end
    local gm=0
    if s.menu then
        local title=s.world.AuthorityGameMode
        if not valid(title) then return false end
        gm=title:GetAddress()
    end
    local mode,x,y,w,h,vw,vh=readMenu(hud:GetAddress(),gi:GetAddress(),gm)
    if mode==nil then
        api.log("Unrecognized game or UE4SS build. Menu hidden; save hotkeys remain enabled.")
        readMenu=nil
        return false
    end
    if s.menu then
        if mode~=1 and mode~=3 then return false end
    elseif mode~=2 then return false end
    if not vh or not s.dpi then return false end
    local unit=s.dpi*64
    -- Ignore cached geometry from the previous frame during a window resize.
    if math.abs(vw/unit-s.vw)>2 or math.abs(vh/unit-s.vh)>2 then return false end
    x,y,w,h=x/unit,y/unit,w/unit,h/unit
    local size
    if s.menu then
        -- Home has an optional rejoin row directly above Solo Captain.
        size=w/464
        if h<48*size or h>84*size then return false end
        y=y-(mode==3 and 158 or 77)*size
    else
        -- Center the compact button in the settings footer between Reset and Back.
        size=w/880
        if h<520*size then return false end
        x,y=x+(w-256*size)/2,y+h-86*size
    end
    if x<0 or y<0 or y+68*size>s.vh then return false end
    if s.ex~=x or s.ey~=y or s.es~=size then
        s.ex,s.ey,s.es=x,y,size
        if s.entry then
            s.entry.Slot:SetPosition({X=x,Y=y})
            s.entry:SetRenderScale({X=size,Y=size})
        end
    end
    return true
end
local function layout()
    if not s.entry then return end
    local w,h=s.vw,s.vh
    if s.es then
        s.entry.Slot:SetPosition({X=s.ex,Y=s.ey})
        s.entry:SetRenderScale({X=s.es,Y=s.es})
    end
    if not s.panel then return end
    local zoom=math.min(w/(W+80),h/(H+76),h/1054)
    for _,row in ipairs({s.modal,s.shade,s.shield}) do row.Slot:SetSize({X=w,Y=h}) end
    s.panel.Slot:SetPosition({X=(w-W*zoom)/2,Y=(h-H*zoom)/2})
    s.panel:SetRenderScale({X=zoom,Y=zoom})
end
local function resize(world)
    local lib=s.measure
    if not valid(lib) then
        lib=StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
        s.measure=lib
    end
    if not valid(lib) then return false end
    local size=lib:GetViewportSize(world)
    local dpi=lib:GetViewportScale(world)
    if not size or not dpi or dpi<=0 or size.X<200 or size.Y<140 then return false end
    local w,h=size.X/dpi,size.Y/dpi
    s.dpi=dpi
    if s.vw~=w or s.vh~=h then
        s.vw,s.vh=w,h
        layout()
    end
    return true
end
local function snapshot()
    s.data={}
    for i,id in ipairs(api.slots) do
        local data,reason,raw=api.read(id)
        s.data[i]={id=id,data=data,why=reason,raw=raw}
    end
end
local function choose(i)
    s.index=i
    s.auto=i>6
    s.memory[s.auto and 2 or 1]=i
    s.message=nil
end
local function rowStyle(r,selected,occupied)
    r.a.base=selected and C.blueOn or (occupied and C.blue or C.night)
    r.a.over=C.blueHot
    tint(r.frame,selected and C.coral or (occupied and C.edge or C.line))
    tint(r.square,selected and C.coral or C.navy)
    setText(r.num,r.n,selected and C.ink or C.grey)
    paint(r.a)
end
local function slotList()
    local auto=s.auto
    style(s.actions.manual,"手动存档   6",auto and "flat" or "pale")
    style(s.actions.auto,"自动存档   4",auto and "pale" or "flat")
    visible(s.autoInfo,auto)
    for i,r in ipairs(s.rows) do
        local n=i+(auto and 6 or 0)
        local d=s.data[n]
        showAction(r.a,d~=nil)
        if d then
            local t=d.data
            r.n=string.format("%02d",i)
            rowStyle(r,s.index==n,t~=nil)
            local meta=t and t.meta or {}
            local count=math.max(0,math.min(6,tonumber(meta.crewCount) or 0))
            local nm=clean(meta.note)
            local title=""
            if t then
                title="第 "..t.gameState.Day.." 天"
                if not auto and nm~="" then title=title.."   "..crop(nm,4.8) end
            end
            setText(r.day,title)
            setText(r.funds,t and cash(t.gameState.Money) or "",C.white)
            setText(r.date,t and timeText(meta,true) or "")
            local who=count>0 and (count.." 人") or ""
            local isPending=s.session.pendingLoadSlot==d.id
            setText(r.count,t and (isPending and "已预约" or who) or "",isPending and C.mint or C.grey)
            setText(r.empty,t and "" or (d.why and "存档异常" or "空槽位"),d.why and C.gold or C.muted)
        end
    end
end
local function nameList(meta)
    local list={}
    if type(meta.crewNames)=="table" then
        for i,n in ipairs(meta.crewNames) do
            if i>6 then break end
            local name=clean(n)
            if name~="" then list[#list+1]=name end
        end
    end
    local allowance=(#list<=3 and 7.6 or (#list==4 and 5 or 3.4))
    for i,n in ipairs(list) do list[i]=crop(n,allowance) end
    if #list==0 then return "旧存档未记录姓名" end
    return crop(table.concat(list,"  /  "),26)
end
local function showDetail(record)
    local saved,state=record.data,s.session
    local live=state.live
    local g=saved and saved.gameState or nil
    local preview=not saved and not record.why and live and state.isHost and live.canSave and not s.auto
    if preview then g=live end
    visible(s.filled,g~=nil)
    visible(s.blank,g==nil)
    local label=api.labels[record.id]:gsub(" %(最新%)","")
    if not g then
        setText(s.head,label)
        setText(s.subtitle,record.why and "不可读取" or (s.auto and "航班记录" or "手动记录"))
        if record.why then
            setText(s.blankTitle,"无法读取此存档")
            setText(s.blankHint,"原文件已保留，请先尝试其他存档。")
            setText(s.blankSub,crop(record.why,22))
        elseif s.auto then
            setText(s.blankTitle,"还没有航班记录")
            setText(s.blankHint,"完成航班并返回航站楼时，房主会自动存档。")
            setText(s.blankSub,"自动存档独立轮换，不占用手动槽位。")
        else
            setText(s.blankTitle,"这里可以保存一段新旅程")
            if live and not state.isHost then
                setText(s.blankHint,"当前由房主管理存档，队员无需单独保存。")
                setText(s.blankSub,"下次加入房主的航班即可继续。")
            elseif live then
                setText(s.blankHint,"进入航站楼、登机口关闭时可以手动存档。")
                setText(s.blankSub,"飞行中也能打开这个面板查看已有进度。")
            else
                setText(s.blankHint,"选择「单人机长」或「创建航班」，进入航站楼。")
                setText(s.blankSub,"按 Esc 进入「设置」，在「航班存档」中保存。")
            end
        end
        return
    end
    local meta=saved and saved.meta or {crewCount=live.CrewCount,crewNames=live.CrewNames}
    local plane=saved and saved.plane or live
    local city=(api.biome[g.HereBiome] or "航站楼"):match("^[^/]+")
    local heading="第 "..g.Day.." 天"
    if g.Day<10000 then heading=heading.."  ·  "..crop(city,6.4) end
    setText(s.head,preview and "本局进度" or heading)
    setText(s.subtitle,preview and ("第 "..g.Day.." 天  /  待保存") or timeText(meta,false))
    setText(s.money,cash(g.Money))
    setText(s.quota,cash(g.QuotaEarned).." / "..cash(g.Quota))
    setText(s.flights,tostring(g.FlightsLeft).." 班")
    local ratio=math.max(0,math.min(1,g.QuotaEarned/math.max(1,g.Quota)))
    visible(s.meter,ratio>0,3)
    s.meter.Slot:SetSize({X=math.max(1,700*ratio),Y=10})
    local items=saved and ("设备  "..#saved.items.." 件") or ("周期  "..(g.Cycle+1))
    setText(s.plane,("机体  %.0f%%        燃油  %.0f%%        %s"):format(plane.Hull,plane.Fuel*100,items))
    setText(s.upgrades,"升级     "..crop(api.upgrades(g.Upgrades,g.RescueLines),22))
    local count=math.min(6,math.max(0,tonumber(meta.crewCount) or 0))
    setText(s.people,(preview and "当前机组" or "上次机组").."   "..count.." / 6")
    local history=0
    if saved and type(saved.crewHistory)=="table" then
        for _ in pairs(saved.crewHistory) do history=history+1 end
    end
    setText(s.history,history>count and ("另有 "..(history-count).." 位离队成员") or "允许更换队友")
    setText(s.names,nameList(meta))
    local note=clean(meta.note)
    setText(s.note,preview and "保存后可添加备注" or (note~="" and crop(note,27) or "未添加备注"))
end

local function allow(state,row)
    local live=state.live
    local direct=live and live.canLoadNow==true
    local queue=not live or live.canQueueLoad
    local pending=state.pendingLoadSlot
    local save=live and live.canSave and not s.auto and not row.why
    local load=row.data and (direct or queue) and not pending
    local note=row.data and not s.auto and pending~=row.id and (not live or state.isHost)
    local text
    if pending then
        text="已预约"..api.labels[pending].."。"..(live and "进入航站楼后自动恢复。" or "请返回主菜单，选择单人机长或创建航班。")
    elseif not live then
        text="选好存档后预约读取，再以房主身份开始游戏。"
    elseif not state.isHost then
        text="你是队员。只有房主可以保存或恢复整队进度。"
    elseif live.bStaging then
        text="准备室可预约读档，进入航站楼后自动恢复。"
    elseif live.bFired or live.Phase==6 or live.Phase==7 then
        text="可以预约读档，返回航站楼后恢复。"
    elseif live.bGateOpen or live.Phase~=0 then
        text="已开始登机或正在飞行。请回到航站楼后存读档。"
    elseif not live.canLoadNow then
        text="正在等待飞机和航站楼完成加载。"
    elseif s.auto then
        text="自动存档只读。可在读取后另存到手动槽位。"
    elseif row.why then
        text="已锁定异常存档，防止误覆盖。"
    else
        text="请先放下手持设备。存读档会影响房间内的所有队员。"
    end
    return save==true,load==true,note==true,not direct,text
end

local function render()
    local state=api.session()
    s.session=state
    local live=state.live
    local sub="主菜单"
    if live then
        sub=(state.isHost and "房主" or "队员").."   /   "..live.PhaseName.."   /   "..live.CrewCount.." 人在线"
    end
    setText(s.context,sub)
    slotList()
    local row=s.data[s.index]
    showDetail(row)
    local sv,ld,nt,queue,tip=allow(state,row)
    local pending=state.pendingLoadSlot~=nil
    style(s.actions.note,"改备注",nil,nt)
    style(s.actions.save,row.data and "覆盖保存" or "保存本局","pale",sv)
    style(s.actions.load,queue and "预约读档" or "读取存档","go",ld)
    showAction(s.actions.cancel,pending)
    local msg=s.message or tip
    setText(s.status,crop(msg,pending and 38 or 46),
        s.message and (s.success and C.mint or C.gold) or (pending and C.gold or C.grey))
    visible(s.veil,s.dialogMode~=nil)
end

local function editor()
    if not s.input then
        local e=widget("EditableTextBox",s.card,"NoteInput")
        e.WidgetStyle.TextStyle.Font.Size=23
        local ink={SpecifiedColor=C.ink,ColorUseRule=0}
        e.WidgetStyle.ForegroundColor=ink
        e.WidgetStyle.FocusedForegroundColor=ink
        e.WidgetStyle.TextStyle.ColorAndOpacity=ink
        e:SetHintText(FText("例如  周末六人组"))
        place(s.card,e,44,236,820,68)
        s.input=e
    end
    s.input:SetText(FText(clean(s.data[s.index].data.meta.note)))
    visible(s.input,true,0)
    s.input:SetKeyboardFocus()
end
local function dialog(kind)
    s.dialogMode=kind
    local row=s.data[s.index]
    local record=row.data
    local label=api.labels[row.id]
    local g=record and record.gameState
    visible(s.veil,kind~=nil)
    if s.input then visible(s.input,false) end
    if not kind then return end
    showAction(s.actions.mode,kind=="load")
    setText(s.modeHint,"")
    if kind=="load" then
        local _,_,_,queue=allow(s.session,row)
        s.queued=queue
        setText(s.dialog,(queue and "预约读取" or "读取存档").."   /   "..label)
        setText(s.warning,("恢复第 %d 天，现金 %s，设备 %d 件。"):format(g.Day,cash(g.Money),#record.items))
        setText(s.question,queue and "由你创建航班，进入航站楼后自动恢复。" or "本房间未保存的进度将被替换。请确认全员已放下设备。")
        style(s.actions.mode,s.shared and "仅恢复团队进度    /    切换" or "按身份恢复个人统计    /    切换","select")
        setText(s.modeHint,s.shared and "个人统计清零，原存档不变。重组队伍可另存到新槽位。"
            or "优先匹配账号，否则按唯一昵称匹配。同名换人可切换到仅恢复团队。")
        style(s.actions.yes,queue and "确认预约" or "确认读取","go")
    elseif kind=="save" then
        setText(s.dialog,"确认覆盖   /   "..label)
        setText(s.warning,"原存档     第 "..g.Day.." 天     "..cash(g.Money).."     "..timeText(record.meta,false))
        setText(s.question,"本局进度将替换这个槽位，上一个版本会保留为备份。")
        local current=s.session.live
        setText(s.modeHint,"新进度     第 "..current.Day.." 天      "..cash(current.Money).."      "..current.CrewCount.." 人")
        style(s.actions.yes,"确认覆盖","go")
    elseif kind=="note" then
        setText(s.dialog,"编辑备注   /   "..label)
        setText(s.warning,"写下这支队伍或这次航班的名字。")
        setText(s.question,"最多 24 个字，留空可清除备注。")
        style(s.actions.yes,"保存备注","go")
        editor()
    end
end

local function input(on)
    local pc=s.pc
    if not valid(pc) then return end
    local lib=StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if on then
        s.savedMouse=pc.bShowMouseCursor==true
        if valid(lib) then
            -- Modal only. The game's hand-drawn HUD must never receive the same click.
            lib:SetInputMode_UIOnlyEx(pc,s.actions.close.button,0,true)
        end
        pc.bShowMouseCursor=true
    elseif s.savedMouse~=nil then
        local wasVisible=s.savedMouse
        s.savedMouse=nil
        pc.bShowMouseCursor=wasVisible
        if valid(lib) then
            if wasVisible then
                local ok=pcall(function() lib:SetInputMode_GameAndUIEx(pc,nil,0,false,true) end)
                if not ok then
                    api.log("Using game viewport to return mouse input")
                    lib:SetInputMode_GameOnly(pc,true)
                end
            else
                lib:SetInputMode_GameOnly(pc,true)
            end
            pcall(function() lib:SetFocusToGameViewport() end)
        end
    end
end
local function entryState()
    if not s.entry then return end
    local show=not s.open and s.allowed
    visible(s.entry,show)
    s.actions.entry.shown=show
    local pending=api.pending()
    local a=s.actions.entry
    local title=s.menu and pending and ("已预约   "..api.labels[pending]:gsub(" %(最新%)","")) or "航班存档"
    if title~=a.title then
        a.title=title
        a.fg=pending and C.gold or C.white
        paint(a)
    end
end
local function flushPress()
    s.held,s.latch=nil,false
    s.block=os.clock()+.13
    for _,a in ipairs(s.order or {}) do
        if a.hot then a.hot=false paint(a) end
    end
end
local function close()
    if not s.open then return end
    s.open=false
    s.dialogMode=nil
    input(false)
    visible(s.modal,false)
    if s.input then visible(s.input,false) end
    flushPress()
    entryState()
    s.data,s.session,s.message=nil,nil,nil
end
local function open()
    if not s.entry or not s.allowed then return end
    if not s.panel then buildPanel() layout() end
    snapshot()
    local state=api.session()
    local choice,latest,stamp,any=1,1,-math.huge,nil
    for i,row in ipairs(s.data) do
        if state.activeSlot==row.id then choice=i end
        if state.pendingLoadSlot==row.id then any=i end
        if row.data then
            local t=tonumber(row.data.meta.timestamp) or 0
            if t>stamp then stamp,latest=t,i end
        end
    end
    if not state.live and not s.data[choice].data and stamp>=0 then choice=latest end
    choose(any or choice)
    s.shared,s.open,s.dialogMode=false,true,nil
    visible(s.modal,true)
    entryState()
    render()
    input(true)
    flushPress()
    api.log("Window opened in "..(s.menu and "menu" or "game"))
end
local function commit(kind)
    local row=s.data[s.index]
    local fresh=api.session()
    local sv,ld,nt,queue=allow(fresh,row)
    if kind~="cancel" and not ((kind=="save" and sv) or (kind=="load" and ld and queue==s.queued)
        or (kind=="note" and nt)) then
        dialog(nil)
        s.success,s.message=false,"房间状态已改变，请重新选择。"
        render()
        return
    end
    local option=s.shared
    if kind=="note" then
        option=s.input:GetText():ToString()
        if not utf8.len(option) or utf8.len(option)>24 then
            setText(s.modeHint,"备注不能超过 24 个字，请缩短后再保存。")
            return
        end
    end
    local ok,message=api.run(kind,row.id,row.raw,option)
    if ok and (kind=="save" or kind=="load") then api.select(row.id) end
    dialog(nil)
    snapshot()
    s.success=ok
    if ok then
        if kind=="load" and queue then
            s.message=nil
        elseif kind=="load" then
            s.message="已读取"..api.labels[row.id].."，机组可继续游戏。"
        elseif kind=="save" then
            s.message="已保存到"..api.labels[row.id].."。"
        else s.message=message end
    else
        s.message=message or "操作未完成，请重试。"
    end
    render()
end
local function click(id)
    flushPress()
    if id=="entry" then open() return end
    if not s.open then return end
    if s.dialogMode then
        if id=="yes" then commit(s.dialogMode)
        elseif id=="back" then dialog(nil)
        elseif id=="mode" then s.shared=not s.shared dialog("load") end
        return
    end
    if id=="close" then close() return end
    if id=="cancel" then commit("cancel") return end
    if id=="manual" or id=="auto" then
        choose(s.memory[(id=="manual") and 1 or 2])
        render()
    elseif id:match("^row%d$") then
        local n=tonumber(id:sub(-1))+(s.auto and 6 or 0)
        if s.data[n] then
            choose(n)
            api.select(s.data[n].id)
            render()
        end
    elseif id=="save" and not s.data[s.index].data then
        commit(id)
    elseif id=="note" or id=="save" or id=="load" then
        s.shared=false
        dialog(id)
    end
end
local function actionable(a)
    if not a.shown or not a.enabled then return false end
    if not s.open then return a.id=="entry" end
    if a.id=="entry" then return false end
    local top=a.id=="mode" or a.id=="back" or a.id=="yes"
    return (s.dialogMode~=nil)==top
end
local function mouse()
    if not s.open and not s.allowed then s.latch=false return end
    if os.clock()<(s.block or 0) then s.latch=false return end
    local raw=s.latch
    s.latch=false
    local under,pressed
    for _,a in ipairs(s.order) do
        if actionable(a) then
            local hover=a.button:IsHovered()
            local down=a.button:IsPressed()
            if hover then under=a end
            if down then pressed=a end
            if a.hot~=hover then a.hot=hover paint(a) end
        end
    end
    if pressed then
        if not s.held then s.held=pressed end
    elseif s.held then
        local a=s.held
        s.held=nil
        if actionable(a) and (a==under or (not a.startedWithMouse and a.button:HasAnyUserFocus())) then
            click(a.id)
        end
        a.startedWithMouse=nil
    elseif raw and under then
        -- When both events fit between two game ticks, UE4SS still saw a click.
        click(under.id)
    end
    if pressed and (raw or under==pressed) then pressed.startedWithMouse=true end
end

local function discard()
    if s.open then pcall(input,false) end
    if valid(s.root) then pcall(function() s.root:RemoveFromParent() end) end
    s={memory={1,7},lastProbe=-1,lastLive=-1,block=0}
end
local function hidePage()
    if s.open then
        -- If the game already left settings, it owns the new input mode.
        s.savedMouse=nil
        close()
    end
    if s.allowed then
        s.allowed=false
        flushPress()
        entryState()
    end
    s.latch=false
    return false
end
local function check()
    if not readMenu then return false end
    local now=os.clock()
    if not valid(s.pc) or not valid(s.world) or now-s.lastProbe>.20 then
        s.lastProbe=now
        local world=UE.GetWorld()
        if not valid(world) then return hidePage() end
        local map=world:GetFullName()
        local menu=map:find("L_Menu",1,true)~=nil
        if not menu and not map:find("L_Game",1,true) then
            if s.root then discard() end
            return false
        end
        local pc=api.controller()
        if not valid(pc) then return hidePage() end
        local addr=pc:GetAddress()
        if s.addr and (s.addr~=addr or s.map~=map or (s.root and not valid(s.root))) then discard() end
        s.addr,s.pc,s.map,s.menu,s.world=addr,pc,map,menu,world
    end
    if not s.pc.bShowMouseCursor then return hidePage() end
    if not resize(s.world) or not locate() then return hidePage() end
    if not s.root then
        if not buildRoot() then return false end
        layout()
    elseif not s.root:IsInViewport() then
        s.root:AddToViewport(1090)
    end
    if not s.allowed then flushPress() end
    s.allowed=true
    entryState()
    return true
end
local function toggle()
    if s.open then close() return end
    if check() and s.root then open() end
end
local function back()
    if not s.open then return end
    if s.dialogMode then dialog(nil) flushPress() else close() end
end
local function tick()
    local now=os.clock()
    if now<s.lastProbe or not check() then return end
    if s.open and now-s.lastLive>.6 then
        s.lastLive=now
        local state=api.session()
        local a,b=s.session.live,state.live
        if (a and b and (a.Phase~=b.Phase or a.CrewCount~=b.CrewCount or a.bGateOpen~=b.bGateOpen
            or a.bStaging~=b.bStaging or a.Day~=b.Day or a.Money~=b.Money or a.canSave~=b.canSave
            or a.canLoadNow~=b.canLoadNow)) or ((a==nil)~=(b==nil))
            or s.session.pendingLoadSlot~=state.pendingLoadSlot then
            if s.dialogMode then dialog(nil) end
            s.message=nil
            render()
        end
    end
    if not s.root or not valid(s.root) then return end
    if s.open or s.allowed then mouse() end
end

local function guarded(fn)
    local ok,err=pcall(fn)
    if not ok then
        if not s.reported then api.log("Window error: "..tostring(err)) end
        local failed=s.reported
        discard()
        s.reported=true
        s.lastProbe=os.clock()+(failed and 3 or .4)
    end
end
function M.start(controller)
    api=controller
    readMenu=bindMenu()
    if not readMenu then error("Cannot load FlightMenu.dll") end
    s={}
    discard()
    RegisterKeyBind(Key.LEFT_MOUSE_BUTTON,function() s.latch=true end)
    RegisterKeyBind(Key.ESCAPE,function()
        if s.open then ExecuteInGameThread(function() guarded(back) end) end
    end)
    LoopInGameThreadWithDelay(16,function()
        guarded(tick)
        return false
    end)
    return {
        toggle=function() guarded(toggle) end,
        active=function() return s.open==true end
    }
end
return M
