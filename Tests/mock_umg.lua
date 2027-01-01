-- Lightweight Slate/UMG event double for the Lua window tests. No native I/O.
function attachUMG(env,m,helpers,opts)
    m.widgets,m.boxes,m.viewport={},0,0
    m.width,m.height,m.dpi=1280,720,2/3
    m.page=opts.page or (m.menu and "home" or "settings")
    m.pc.bShowMouseCursor=opts.cursor~=false
    m.world.AuthorityGameMode=m.gm
    m.hud=env.StaticFindObject("TJHUD")
    function m.pc:GetHUD() return m.hud end
    -- Return only a page code and an anchor rectangle, like FlightMenu.dll.
    env.package={loadlib=function(file,symbol)
        assert(file:match("Scripts[/\\]FlightMenu%.dll$") and symbol=="ReadFlightMenu")
        if opts.noAdapter then return nil,"unsupported" end
        return function(hud,gi,gm)
            assert(hud==m.hud:GetAddress() and gi==m.world:GetAddress())
            if m.incompatible then return nil end
            local mode=0
            if gm~=0 and m.menu then
                if m.page=="home" then mode=m.rejoin and 3 or 1 end
            elseif not m.menu and m.page=="settings" then mode=2 end
            if mode==0 then return 0 end
            local dpi=m.dpi
            local x,y,w,h=56*dpi,m.height-552*dpi,464*dpi,63*dpi
            if mode==2 then
                w,h=880*dpi,682*dpi
                x,y=(m.width-w)/2,(m.height-h)/2
            end
            if m.dx then x=x+m.dx end
            if m.dy then y=y+m.dy end
            return mode,x*64,y*64,w*64,h*64,(m.oldWidth or m.width)*64,m.height*64
        end
    end}
    local getenv=env.os.getenv
    env.os.getenv=function(name)
        if name~="TJ_SAVE_LEGACY_BRIDGE" then return getenv(name) end
    end
    function m.world:GetFullName() return m.menu and "World L_Menu" or "World L_Game" end
    helpers.GetGameInstance=function() return m.world end
    env.LoopInGameThreadWithDelay=env.LoopAsync
    local original=env.StaticFindObject
    local noop=function() end
    local lib=original("layout")
    function lib:GetViewportScale() return m.dpi end
    function lib:GetViewportSize() return {X=m.width,Y=m.height} end
    function lib:SetInputMode_UIOnlyEx() m.mode="ui" end
    function lib:SetInputMode_GameOnly() m.mode="game" end
    function lib:SetInputMode_GameAndUIEx() m.mode="both" end
    lib.SetFocusToGameViewport=noop
    env.StaticFindObject=function(path)
        if path:find("Default__Widget",1,true) then return lib end
        return original(path)
    end
    function env.StaticConstructObject(cls,outer,name)
        if opts.badWidget then error("simulated missing UMG") end
        local w=original(name)
        w.owner=outer
        w.Brush={OutlineSettings={}}
        w.WidgetStyle={TextStyle={Font={}}}
        w.Font={}
        w.name=name
        local id=assert(name:match("^FD_(.*)_%d+$"))
        m.widgets[id]=w
        m.boxes=m.boxes+1
        function w:AddChildToCanvas(child)
            child.Slot=original("slot")
            child.parent=self
            local slot=child.Slot
            function slot:SetSize(v) self.size=v end
            function slot:SetPosition(v) self.pos=v end
            slot.SetAnchors,slot.SetAlignment,slot.SetZOrder,slot.SetAutoSize=noop,noop,noop,noop
            return slot
        end
        function w:IsInViewport() return self.mounted==true end
        function w:AddToViewport() self.mounted=true m.viewport=m.viewport+1 end
        function w:RemoveFromParent() self.mounted=false m.viewport=m.viewport-1 end
        function w:SetVisibility(mode) self.visibility=mode end
        function w:SetText(v) self.val=v end
        function w:GetText() return assert(self.val) end
        function w:SetRenderScale(v) self.scale=v end
        function w:IsPressed() return self.pressed==true end
        function w:IsHovered() return self.hover==true end
        function w:HasAnyUserFocus() return self.focus==true end
        w.SetRenderTransformPivot,w.SetColorAndOpacity,w.SetBackgroundColor=noop,noop,noop
        w.SetHintText,w.SetKeyboardFocus=noop,noop
        return w
    end
    function m:shown(id)
        local w=self.widgets[id]
        if not w or self.viewport==0 then return false end
        while w do
            if w.visibility==1 then return false end
            if not w.parent and w.owner and w.owner.owner then
                return w.owner.owner.mounted==true
            end
            w=w.parent
        end
        return true
    end
    function m:click(id,what)
        self:advance(185)
        local w=assert(self.widgets[id],"no widget "..id)
        assert(self:shown(id),"not shown: "..id)
        w.hover=what~="keyboard"
        w.focus=what=="keyboard"
        w.pressed=what~="quick"
        if w.hover then self:press("LEFT_MOUSE_BUTTON") end
        self:advance(64)
        if what=="dragout" then w.hover=false end
        w.pressed=false
        self:advance(64)
        w.hover,w.focus=false,false
    end
    function m:verify()
        for _,log in ipairs(self.logs) do
            if log:find("Window error",1,true) or log:find("observer failed",1,true) then error(log) end
        end
        for f in pairs(self.files) do assert(not f:match("bridge_state"),"legacy bridge unexpectedly active") end
    end
end
