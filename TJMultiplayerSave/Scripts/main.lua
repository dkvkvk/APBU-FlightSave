-- ============================================================================
-- TJMultiplayerSave - ALL PASSENGERS BUCKLE UP Demo (TrashJet)
-- Authoritative Host Multiplayer Save & Load System (Host-Only Install)
-- ============================================================================

local UEHelpers = require("UEHelpers")
local json = require("json")

local Crew = require("crew")
local MOD_VERSION = "1.3.0"

-- Paths
local LOCAL_APPDATA = os.getenv("LOCALAPPDATA") or "C:\\Users\\Public\\AppData\\Local"
local SAVE_ROOT = LOCAL_APPDATA .. "\\TrashJet\\Saved\\SaveMod"
local SLOTS_DIR = SAVE_ROOT .. "\\slots"
local BRIDGE_STATE_PATH = SAVE_ROOT .. "\\bridge_state.json"
local BRIDGE_CMD_PATH = SAVE_ROOT .. "\\bridge_cmd.json"
local LOG_PATH = SAVE_ROOT .. "\\save_mod.log"

-- The in-game panel has no desktop dependency. Legacy tools must opt in
-- explicitly, and cannot launch themselves from the game.
local LegacyBridge = os.getenv("TJ_SAVE_LEGACY_BRIDGE")=="1"
local Desk,LastWatchError

-- Slot list: 6 manual + 4 rolling auto-saves
local SLOT_ORDER = {
    "slot_1", "slot_2", "slot_3", "slot_4", "slot_5", "slot_6",
    "auto_1", "auto_2", "auto_3", "auto_4"
}

local SLOT_LABELS = {
    slot_1 = "手动存档 1",
    slot_2 = "手动存档 2",
    slot_3 = "手动存档 3",
    slot_4 = "手动存档 4",
    slot_5 = "手动存档 5",
    slot_6 = "手动存档 6",
    auto_1 = "自动存档 1 (最新)",
    auto_2 = "自动存档 2",
    auto_3 = "自动存档 3",
    auto_4 = "自动存档 4",
}

local PHASE_NAMES = {
    [0] = "航站楼大厅",
    [1] = "登机中",
    [2] = "起飞中",
    [3] = "巡航中",
    [4] = "进近着陆",
    [5] = "已着陆",
    [6] = "结算界面",
    [7] = "被解雇",
}

local BIOME_NAMES = {
    [0] = "平原镇",
    [1] = "尘土峡谷",
    [2] = "雪峰机场",
    [3] = "平原镇国际机场",
    [4] = "沙漠机场",
    [5] = "遗忘堡/椰子机场",
    [6] = "山羊崖/悔恨峰",
}

-- Persistent cabin / tool closet / shop equipment items (ETJItem)
local PERSISTENT_ITEMS = {
    [1]  = "灭火器",
    [2]  = "破冰锤",
    [3]  = "强力胶带",
    [4]  = "拖把",
    [11] = "枕头",
    [12] = "垃圾桶",
    [35] = "餐车",
    [45] = "扫帚",
    [46] = "软木塞枪",
    [47] = "磁铁",
    [49] = "舱门补丁",
    [50] = "扫地机器人",
    [51] = "吹叶机",
    [52] = "催眠飞镖枪",
    [53] = "扩音器",
}

-- Notable shop-bought equipment shown in slot summaries
local SPECIAL_ITEMS = {
    [50] = "扫地机",
    [51] = "吹叶机",
    [52] = "飞镖枪",
    [47] = "磁铁",
    [49] = "舱门补丁",
}

-- Runtime state
local CurrentSlotIndex = 1
local PendingLoadSlot = nil
local PendingTicket, PendingTimer, LoadGeneration = 0, nil, 0
local PendingTeamOnly,PendingContent = false,nil
local StartedAt = os.time()
local ConfirmLoadSlot = nil
local ConfirmLoadExpire = 0
local ConfirmSaveSlot = nil
local ConfirmSaveExpire = 0
local LastHotkeyTime = 0
local LastStatusMsg = "存档系统已就绪 (F5存档 / F6-F7切槽 / F9读档 / F8面板)"
local LastPhase = nil
local LastStaging = nil
local LastGameStateAddr = nil
local IgnoreAutoSaveUntil = 0
local IsLoadingNow = false
local LastBridgeWrite = 0
local LastBridgeHash = ""
local RescueShadowRegistered = false

-- ============================================================================
-- Logging & File Utilities
-- ============================================================================

local function LogLine(msg)
    local ts = os.date("%Y-%m-%d %H:%M:%S")
    local line = string.format("[%s] %s", ts, tostring(msg))
    print("[TJMultiplayerSave] " .. tostring(msg) .. "\n")
    local f = io.open(LOG_PATH, "a")
    if f then
        f:write(line .. "\n")
        f:close()
    end
end

local function SafeReadFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

local function AtomicWriteFile(path, content)
    -- Keep the previous checkpoint until a verified replacement is available.
    local tmp, backup = path .. ".lua.tmp", path .. ".bak"
    local f = io.open(tmp, "wb")
    if not f then
        return false, "无法写入文件: " .. path
    end
    local wrote, reason = pcall(function()
        assert(f:write(content))
        assert(f:flush())
    end)
    local closed, closeErr = f:close()
    if not wrote or not closed or SafeReadFile(tmp) ~= content then
        os.remove(tmp)
        return false, tostring(reason or closeErr or "回读不一致")
    end
    local previous = SafeReadFile(path)
    local isSlot = path:sub(1,#SLOTS_DIR+1) == SLOTS_DIR .. "\\"
    if previous ~= nil then
        if isSlot then
            -- The previous checkpoint is still in place if rotation fails.
            os.remove(backup)
            local moved, why = os.rename(path, backup)
            if not moved then os.remove(tmp) return false, tostring(why) end
        else
            -- Only the transient UI status file can be discarded.
            os.remove(path)
        end
    end
    local ok, err = os.rename(tmp,path)
    if not ok then
        if previous ~= nil and isSlot then
            local restored = os.rename(backup,path)
            if not restored then err = "旧档保留在 " .. backup end
        end
        os.remove(tmp)
        return false, tostring(err)
    end
    return true, nil
end

local function EnsureSaveDirs()
    local probe = SLOTS_DIR .. "\\.probe"
    local f = io.open(probe, "wb")
    if f then
        f:close()
        os.remove(probe)
        return true
    end
    os.execute(string.format('mkdir "%s" 2>nul', SLOTS_DIR))
    return true
end

local function GetSlotPath(slotId)
    return SLOTS_DIR .. "\\" .. slotId .. ".json"
end

local function IsValidSlotId(slotId)
    return SLOT_LABELS[slotId] ~= nil
end

local function IsManualSlot(slotId)
    return type(slotId) == "string" and slotId:match("^slot_[1-6]$")~=nil
end

-- Refuse incomplete checkpoints before writing to a room or overwriting a slot.
local function ValidateCheckpoint(d)
    local function finite(x)
        return type(x)=="number" and x==x and math.abs(x)<math.huge
    end
    local function integer(x,lo,hi)
        return finite(x) and math.floor(x)==x and x>=(lo or -2147483648) and x<=(hi or 2147483647)
    end
    local function list(t)
        if type(t) ~= "table" then return false end
        local n=0
        for k in pairs(t) do if not integer(k,1,#t) then return false end n=n+1 end
        return n==#t
    end
    local function fields(t,keys)
        if type(t)~="table" then return false end
        for _,k in ipairs(keys) do if not finite(t[k]) then return false end end
        return true
    end
    if type(d)~="table" or d.version~=1 or type(d.meta)~="table"
        or type(d.gameState)~="table" then return false,"存档版本或结构不符" end
    local g=d.gameState
    if not (integer(g.Day,1) and integer(g.Cycle,0) and integer(g.Money) and integer(g.Quota)
        and integer(g.QuotaEarned) and integer(g.FlightsLeft,0) and integer(g.Upgrades,0,255)
        and integer(g.RescueLines,0,3) and integer(g.HereBiome,0,255) and integer(g.HereSky,0,255)
        and integer(g.DaySky)) then return false,"进度字段缺失或越界" end
    if not fields(d.plane,{"Hull","Fuel"}) or not integer(d.plane.WindowBroken,0,65535)
        or not integer(d.plane.WindowPatched,0,65535) then return false,"飞机数据无效" end
    if not list(g.Contracts) or #g.Contracts==0 then return false,"缺少航班" end
    for _,c in ipairs(g.Contracts) do
        if not fields(c,{"DistanceKm","PayMul","RidgeX","RidgeAlt"}) or not integer(c.Seed)
            or not list(c.Way) or not list(c.Cells) then return false,"航线字段无效" end
        for _,k in ipairs({"Biome","Danger","bTame","bNight","Hour","Sky","SkyFrom","SkyTo"}) do
            if not integer(c[k],0,255) then return false,"航线属性无效" end
        end
        for _,pt in ipairs(c.Way) do if not fields(pt,{"X","Y"}) then return false,"航路点无效" end end
        for _,cell in ipairs(c.Cells) do
            if not fields(cell,{"X","Y","R","Power"}) or not integer(cell.Type,0,255) then return false,"天气无效" end
        end
    end
    if not list(d.items) or #d.items==0 then return false,"设备列表为空或无效" end
    local occupied={}
    for _,item in ipairs(d.items) do
        if type(item)~="table" or not PERSISTENT_ITEMS[item.Kind] or not finite(item.Charge)
            or not integer(item.ClosetSlot,-1) or not integer(item.Seed,0,255) or not integer(item.Parked,0,255)
            or not fields(item.Location,{"X","Y","Z"}) or not fields(item.Rotation,{"Pitch","Yaw","Roll"})
            or not fields(item.Tint,{"R","G","B","A"}) then return false,"设备数据无效" end
        if item.ClosetSlot>=0 then
            if occupied[item.ClosetSlot] then return false,"设备槽位重复" end
            occupied[item.ClosetSlot]=true
        end
    end
    return true
end

local function ReadSlotData(slotId)
    local raw = SafeReadFile(GetSlotPath(slotId))
    if not raw then
        if SafeReadFile(GetSlotPath(slotId)..".bak") then return nil,"原文件缺失，已保留备份" end
        return nil
    end
    if raw=="" then return nil,"文件内容为空",raw end
    local data, err = json.decode(raw)
    if type(data) ~= "table" then return nil, err or "数据格式错误",raw end
    local valid,why=ValidateCheckpoint(data)
    if not valid then return nil,why,raw end
    return data,nil,raw
end

local function SafeCall(fn, defaultVal)
    local ok, res = pcall(fn)
    if ok then return res else return defaultVal end
end

local function SanitizeNum(v, fallback)
    local n = tonumber(v)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return fallback or 0
    end
    return n
end

-- ============================================================================
-- Register ATJGameMode RescueLines shadow property at offset 0x39C
-- Verified from TrashJet-Win64-Shipping.exe (UE 5.8, Build 69052845)
-- ============================================================================

local function InitCustomProperties()
    local start=SafeReadFile(LOCAL_APPDATA.."\\TrashJet\\Saved\\Config\\TJStart.ini")
    local build=start and start:match("Build%s*=%s*(%d+)")
    if build and build~="69052845" then
        LogLine("Different game build, disabled build-specific rescue property")
        return
    end
    local ok, err = pcall(function()
        RegisterCustomProperty({
            ["Name"] = "GM_RescueLinesShadow",
            ["Type"] = PropertyTypes.IntProperty,
            ["BelongsToClass"] = "/Script/TrashJet.TJGameMode",
            ["OffsetInternal"] = 0x39C
        })
    end)
    if ok then
        RescueShadowRegistered = true
        LogLine("Registered GM_RescueLinesShadow at ATJGameMode+0x39C")
    else
        LogLine("Note: GM_RescueLinesShadow registration skipped: " .. tostring(err))
    end
end

-- ============================================================================
-- Unreal Game Context & Feedback Helpers
-- ============================================================================

local function GetGameContext()
    local gs = FindFirstOf("TJGameState")
    if not gs or not gs:IsValid() then
        return nil, nil, nil, false, "menu"
    end
    local isAuth = SafeCall(function() return gs:HasAuthority() end, false)
    local gm = nil
    if isAuth then
        local foundGm = FindFirstOf("TJGameMode")
        if foundGm and foundGm:IsValid() then
            gm = foundGm
        end
    end
    local plane = SafeCall(function()
        local p = gs.Plane
        if p and p:IsValid() then return p end
        return nil
    end, nil)

    local hasAuthority = (isAuth == true) and (gm ~= nil)
    return gs, gm, plane, hasAuthority, "game"
end

local function GetLocalPlayerController()
    local pcs = FindAllOf("TJPlayerController") or {}
    for _, pc in ipairs(pcs) do
        if pc:IsValid() and SafeCall(function() return pc:IsLocalController() end, false) then
            return pc
        end
    end
    return FindFirstOf("TJPlayerController")
end

local function BroadcastToast(gs, text, style, soundName)
    LastStatusMsg = text
    LogLine("Toast: " .. text)
    if gs and gs:IsValid() and SafeCall(function() return gs:HasAuthority() end, false) then
        pcall(function()
            gs:MultiToast(FText(text), style or 0)
        end)
        if soundName then
            pcall(function()
                gs:MultiSound2D(FName(soundName), 0.85, 1.0)
            end)
        end
    else
        local pc = GetLocalPlayerController()
        if pc and pc:IsValid() then
            pcall(function()
                pc:ClientCrewChat("存档系统", text)
            end)
        end
    end
end

local function SendHostChatReply(pc, text)
    LastStatusMsg = text
    LogLine("ChatReply: " .. text)
    if pc and pc:IsValid() then
        pcall(function()
            pc:ClientCrewChat("存档系统", text)
        end)
    end
end

local function FormatUpgradesText(upgrades, rescueLines)
    local parts = {}
    local u = tonumber(upgrades) or 0
    local r = tonumber(rescueLines) or 0
    if (u % 2) >= 1 then table.insert(parts, "远程油箱") end
    if (math.floor(u / 2) % 2) >= 1 then table.insert(parts, "机身装甲") end
    if r > 0 then table.insert(parts, "救生索x" .. r) end
    if #parts == 0 then return "无升级" end
    return table.concat(parts, "+")
end

local function FormatSlotSummary(data)
    if not data or not data.gameState then return "空槽位" end
    local g = data.gameState
    local upg = FormatUpgradesText(g.Upgrades, g.RescueLines)
    local extras = {}
    if type(data.items) == "table" then
        local counts = {}
        for _, it in ipairs(data.items) do
            local label = SPECIAL_ITEMS[it.Kind]
            if label then
                counts[label] = (counts[label] or 0) + 1
            end
        end
        for k, v in pairs(counts) do
            table.insert(extras, v > 1 and (k .. "x" .. v) or k)
        end
        table.sort(extras)
    end
    local extraStr = (#extras > 0) and (" | " .. table.concat(extras, "+")) or ""
    return string.format("第%d天(周期%d) | $%d | 配额$%d/$%d | 剩%d班 | %s%s",
        tonumber(g.Day) or 1,
        (tonumber(g.Cycle) or 0) + 1,
        tonumber(g.Money) or 0,
        tonumber(g.QuotaEarned) or 0,
        tonumber(g.Quota) or 1500,
        tonumber(g.FlightsLeft) or 3,
        upg,
        extraStr)
end

-- ============================================================================
-- Capture Current Run State
-- ============================================================================

local function IsInsidePlaneBounds(x, y, z)
    return x >= -950 and x <= 1150 and y >= -215 and y <= 215 and z >= -40 and z <= 240
end

local function CaptureContracts(gs)
    local list = json.array()
    local complete=pcall(function()
        gs.Contracts:ForEach(function(_, elem)
            local c = elem:get()
            local cells = json.array()
            local gotCells=pcall(function()
                c.Cells:ForEach(function(_, celem)
                    local cell = celem:get()
                    table.insert(cells, {
                        X = SanitizeNum(cell.X, 0),
                        Y = SanitizeNum(cell.Y, 0),
                        R = SanitizeNum(cell.R, 2000),
                        Type = tonumber(cell.Type) or 0,
                        Power = SanitizeNum(cell.Power, 0.5),
                    })
                end)
            end)
            local way = json.array()
            local gotWay=pcall(function()
                c.Way:ForEach(function(_, welem)
                    local w = welem:get()
                    table.insert(way, {
                        X = SanitizeNum(w.X, 0),
                        Y = SanitizeNum(w.Y, 0),
                    })
                end)
            end)
            if not gotCells or not gotWay or #cells~=c.Cells:GetArrayNum() or #way~=c.Way:GetArrayNum() then
                error("partial contract data")
            end
            table.insert(list, {
                Biome = tonumber(c.Biome) or 1,
                DistanceKm = SanitizeNum(c.DistanceKm, 30),
                Danger = tonumber(c.Danger) or 1,
                PayMul = SanitizeNum(c.PayMul, 2.5),
                Seed = tonumber(c.Seed) or 1,
                RidgeX = SanitizeNum(c.RidgeX, 0),
                RidgeAlt = SanitizeNum(c.RidgeAlt, 0),
                bTame = tonumber(c.bTame) or 0,
                bNight = tonumber(c.bNight) or 0,
                Hour = tonumber(c.Hour) or 0,
                Sky = tonumber(c.Sky) or 0,
                SkyFrom = tonumber(c.SkyFrom) or 0,
                SkyTo = tonumber(c.SkyTo) or 100,
                Cells = cells,
                Way = way,
            })
        end)
    end)
    if not complete then return nil end
    return list
end

local function IsItemAlive(it)
    if not it or not it:IsValid() then return false end
    if SafeCall(function() return it:IsActorBeingDestroyed() end, false) == true then return false end
    if SafeCall(function() return it.bActorIsBeingDestroyed end, false) == true then return false end
    if not SafeCall(function() return it.RootComponent ~= nil and it.RootComponent:IsValid() end, false) then return false end
    return true
end

local function CapturePersistentItems()
    local itemsOut = {}
    local allItems = FindAllOf("TJItem") or {}
    local fallbackDropIdx = 0

    for _, it in ipairs(allItems) do
        if IsItemAlive(it) then
            local kind = SafeCall(function() return tonumber(it.Kind) end, 0)
            local cargoLot = SafeCall(function() return tonumber(it.CargoLot) end, -1)
            if cargoLot == -1 and PERSISTENT_ITEMS[kind] then
                local closetSlot = SafeCall(function() return tonumber(it.ClosetSlot) end, -1)
                local holderValid = SafeCall(function() return it.Holder ~= nil and it.Holder:IsValid() end, false)
                local loc = SafeCall(function() return it:K2_GetActorLocation() end, { X = 600, Y = 0, Z = 55 })
                local rot = SafeCall(function() return it:K2_GetActorRotation() end, { Pitch = 0, Yaw = 0, Roll = 0 })
                local lx = SanitizeNum(loc.X, 600)
                local ly = SanitizeNum(loc.Y, 0)
                local lz = SanitizeNum(loc.Z, 55)
                local rp = SanitizeNum(rot.Pitch, 0)
                local ry = SanitizeNum(rot.Yaw, 0)
                local rr = SanitizeNum(rot.Roll, 0)
                local parked = SafeCall(function() return tonumber(it.Parked) end, 0)

                -- If item is held by a crew member OR sitting outside the plane in the terminal,
                -- place it safely inside the cabin aisle on load so purchased tools are never lost!
                if holderValid then
                    closetSlot = -1
                    parked = 0
                    if IsInsidePlaneBounds(lx, ly, lz) then
                        lz = math.max(lz, 45)
                    else
                        lx = 680 - (fallbackDropIdx % 8) * 38
                        ly = ((fallbackDropIdx % 2 == 0) and -25 or 25)
                        lz = 55
                        rp, ry, rr = 0, 0, 0
                        fallbackDropIdx = fallbackDropIdx + 1
                    end
                elseif closetSlot < 0 and not IsInsidePlaneBounds(lx, ly, lz) then
                    lx = 680 - (fallbackDropIdx % 8) * 38
                    ly = ((fallbackDropIdx % 2 == 0) and -25 or 25)
                    lz = 55
                    rp, ry, rr = 0, 0, 0
                    fallbackDropIdx = fallbackDropIdx + 1
                end

                local tintR = SanitizeNum(SafeCall(function() return it.Tint.R end, 1), 1)
                local tintG = SanitizeNum(SafeCall(function() return it.Tint.G end, 1), 1)
                local tintB = SanitizeNum(SafeCall(function() return it.Tint.B end, 1), 1)
                local tintA = SanitizeNum(SafeCall(function() return it.Tint.A end, 1), 1)

                table.insert(itemsOut, {
                    Kind = kind,
                    Charge = SanitizeNum(SafeCall(function() return it.Charge end, 1.0), 1.0),
                    Seed = tonumber(SafeCall(function() return it.Seed end, 0)) or 0,
                    ClosetSlot = closetSlot,
                    Parked = parked,
                    bSecured = SafeCall(function() return it.bSecured end, false) == true,
                    bOpened = SafeCall(function() return it.bOpened end, false) == true,
                    Tint = { R = tintR, G = tintG, B = tintB, A = tintA },
                    Location = { X = lx, Y = ly, Z = lz },
                    Rotation = { Pitch = rp, Yaw = ry, Roll = rr },
                })
            end
        end
    end
    return itemsOut
end

local function SaveToSlot(slotId, customNote, isAuto, beforeWrite)
    if not IsValidSlotId(slotId) then
        return false, "无效的存档槽位: " .. tostring(slotId)
    end
    local gs, gm, plane, hasAuth, locState = GetGameContext()
    if locState ~= "game" or not gs then
        return false, "当前在主菜单，请先进入游戏房间后再存档"
    end
    if not hasAuth then
        BroadcastToast(gs, "只有房主(Host)才能执行存档操作", 2, nil)
        return false, "只有房主才能存档"
    end
    if not plane or IsLoadingNow or PendingLoadSlot then
        local msg = "场景仍在加载或已有读档预约，未覆盖存档"
        if not isAuto then BroadcastToast(gs,msg,2,"ui_error") end
        return false,msg
    end
    if SafeCall(function() return gs.bStaging end, false) then
        local msg = "当前在准备室，点击「开始航班」进入航站楼后再存档"
        if not isAuto then BroadcastToast(gs, msg, 2, "ui_error") end
        return false, msg
    end
    local phase = tonumber(SafeCall(function() return gs.Phase end, -1)) or -1
    local bGateOpen = SafeCall(function() return gs.bGateOpen end, false) == true
    if phase ~= 0 or bGateOpen then
        local msg = "登机或飞行途中无法手动存档，落地返回航站楼后会自动存档"
        if not isAuto then BroadcastToast(gs, msg, 2, "ui_error") end
        return false, msg
    end
    if SafeCall(function() return gs.bFired end, false) then
        local msg = "已被解雇，无法覆盖保存失败结局"
        if not isAuto then BroadcastToast(gs, msg, 2, "ui_error") end
        return false, msg
    end

    EnsureSaveDirs()

    -- Preserve previous custom note if saving to same slot without a new note
    local note = customNote
    if not isAuto then
        local prev,problem = ReadSlotData(slotId)
        if problem then
            local message="槽位异常，已保护原文件。请改用其他手动槽位。"
            BroadcastToast(gs,message,2,"ui_error")
            return false,message
        end
        if (not note or note=="") and prev and type(prev.meta.note)=="string" then
            note=prev.meta.note
        end
    end

    local crewNames, crewStats, crewHistory = Crew.capture(gs)
    if #crewNames>6 or #crewNames==0 then return false,"机组名单异常，未覆盖存档" end
    local saveData = {
        version = 1,
        modVersion = MOD_VERSION,
        meta = {
            slot = slotId,
            label = SLOT_LABELS[slotId] or slotId,
            note = note or (isAuto and "航班后自动存档" or ""),
            isAuto = isAuto == true,
            savedAt = os.date("%Y-%m-%d %H:%M:%S"),
            timestamp = os.time(),
            isMultiplayer = (#crewNames > 1),
            crewCount = #crewNames,
            crewNames = crewNames,
        },
        gameState = {
            Money = tonumber(gs.Money) or 0,
            Upgrades = tonumber(gs.Upgrades) or 0,
            RescueLines = tonumber(gs.RescueLines) or 0,
            Quota = tonumber(gs.Quota) or 1500,
            QuotaEarned = tonumber(gs.QuotaEarned) or 0,
            FlightsLeft = tonumber(gs.FlightsLeft) or 3,
            Cycle = tonumber(gs.Cycle) or 0,
            Day = tonumber(gs.Day) or 1,
            HereBiome = tonumber(gs.HereBiome) or 3,
            HereSky = tonumber(gs.HereSky) or 0,
            DaySky = tonumber(gs.DaySky) or 0,
            Contracts = CaptureContracts(gs),
        },
        plane = {
            Fuel = plane and SanitizeNum(SafeCall(function() return plane.F.Fuel end, 1.0), 1.0) or 1.0,
            Hull = plane and SanitizeNum(SafeCall(function() return plane.F.Hull end, 100.0), 100.0) or 100.0,
            WindowBroken = plane and (tonumber(SafeCall(function() return plane.WindowBroken end, 0)) or 0) or 0,
            WindowPatched = plane and (tonumber(SafeCall(function() return plane.WindowPatched end, 0)) or 0) or 0,
        },
        items = CapturePersistentItems(),
        crewStats = crewStats,
        crewHistory = crewHistory,
    }
    local valid,why=ValidateCheckpoint(saveData)
    if not valid or not saveData.gameState.Contracts or #saveData.gameState.Contracts~=gs.Contracts:GetArrayNum() then
        local msg=why or "航班采集不完整，未存档"
        BroadcastToast(gs,msg,2,"ui_error")
        return false,msg
    end
    saveData.meta.summary = FormatSlotSummary(saveData)

    local encodedOk,encoded=pcall(json.encode,saveData,true)
    if not encodedOk then return false,"保存数据转换失败，旧档未动" end
    if beforeWrite then
        local ok, why = beforeWrite()
        if not ok then
            LogLine("Auto-save rotation failed: "..tostring(why))
            BroadcastToast(gs,"自动存档轮换失败，已保留上一次进度",2,"ui_error")
            return false,why
        end
    end
    local ok, err = AtomicWriteFile(GetSlotPath(slotId), encoded)
    if not ok then
        local msg = "存档写入失败: " .. tostring(err)
        BroadcastToast(gs, msg, 2, "ui_error")
        return false, msg
    end

    local prefix = isAuto and "【自动存档】" or ("【已存档 " .. (SLOT_LABELS[slotId] or slotId) .. "】")
    local toastMsg = string.format("%s 第%d天 | $%d | 配额 $%d/$%d | 设备%d件",
        prefix, saveData.gameState.Day, saveData.gameState.Money,
        saveData.gameState.QuotaEarned, saveData.gameState.Quota, #saveData.items)
    BroadcastToast(gs, toastMsg, 0, isAuto and nil or "ui_confirm")
    LogLine("Saved slot " .. slotId .. ": " .. saveData.meta.summary)
    return true, toastMsg
end

local function RotateAndAutoSave()
    return SaveToSlot("auto_1", "航班完成自动存档", true, function()
        -- Only rotate when the new snapshot is fully captured and validated.
        for i=3,1,-1 do
            local src="auto_"..i
            local dst="auto_"..(i+1)
            local data,why=ReadSlotData(src)
            if data then
                data.meta.slot,data.meta.label=dst,SLOT_LABELS[dst]
                local ok,err=AtomicWriteFile(GetSlotPath(dst),json.encode(data,true))
                if not ok then return false,err end
            elseif why then
                LogLine("Skipped bad auto-save "..src)
            end
        end
        return true
    end)
end

-- ============================================================================
-- Restore Run State (Authoritative Server -> Auto-Replicates to All Clients)
-- ============================================================================

local function RestoreRescueLines(gs, gm, targetRescue)
    targetRescue = math.max(0, math.min(3, math.floor(tonumber(targetRescue) or 0)))
    local curGS = tonumber(gs.RescueLines) or 0

    -- Strategy 1: Verified ATJGameMode+0x39C shadow property (silent, supports both inc & dec)
    if RescueShadowRegistered and gm and gm:IsValid() then
        local curShadow = SafeCall(function() return tonumber(gm.GM_RescueLinesShadow) end, -999)
        if curShadow == curGS and curShadow >= 0 and curShadow <= 3 then
            local okW = pcall(function()
                gm.GM_RescueLinesShadow = targetRescue
                gs.RescueLines = targetRescue
            end)
            if okW then
                LogLine("Restored RescueLines via verified GM shadow: " .. targetRescue)
                return
            end
        else
            LogLine(string.format("GM shadow mismatch (shadow=%s, gs=%s), using fallback", tostring(curShadow), tostring(curGS)))
        end
    end

    -- Strategy 2: Fallback via native ShopBuy interaction if incrementing
    if targetRescue > curGS then
        local crew = FindFirstOf("TJCrew")
        local rescueSt = nil
        for _, st in ipairs(FindAllOf("TJStation") or {}) do
            if st:IsValid() and tonumber(st.Kind) == 25 and tonumber(st.Index) == 7 then
                rescueSt = st
                break
            end
        end
        if crew and crew:IsValid() and rescueSt then
            local savedMoney = tonumber(gs.Money) or 0
            gs.Money = 99999
            for _ = 1, (targetRescue - curGS) do
                pcall(function() crew:ServerInteract(rescueSt) end)
            end
            gs.Money = savedMoney
            return
        end
    end

    -- Fallback: set replicated field directly
    gs.RescueLines = targetRescue
end

local function RestoreContracts(gs, savedContracts)
    if type(savedContracts) ~= "table" or #savedContracts == 0 then return end
    local curCount = SafeCall(function() return gs.Contracts:GetArrayNum() end, 0)
    if curCount ~= #savedContracts then
        LogLine(string.format("Contract count mismatch (live=%d, saved=%d), skipping contract overwrite", curCount, #savedContracts))
        return
    end
    for i = 1, curCount do
        local sc = savedContracts[i]
        local applied=pcall(function()
            local c=gs.Contracts[i]
            c.Biome = tonumber(sc.Biome) or c.Biome
            c.DistanceKm = SanitizeNum(sc.DistanceKm, c.DistanceKm)
            c.Danger = tonumber(sc.Danger) or c.Danger
            c.PayMul = SanitizeNum(sc.PayMul, c.PayMul)
            c.Seed = tonumber(sc.Seed) or c.Seed
            c.RidgeX = SanitizeNum(sc.RidgeX, 0)
            c.RidgeAlt = SanitizeNum(sc.RidgeAlt, 0)
            c.bTame = tonumber(sc.bTame) or 0
            c.bNight = tonumber(sc.bNight) or 0
            c.Hour = tonumber(sc.Hour) or 0
            c.Sky = tonumber(sc.Sky) or 0
            c.SkyFrom = tonumber(sc.SkyFrom) or 0
            c.SkyTo = tonumber(sc.SkyTo) or 100

            if type(sc.Cells) == "table" then
                local cellsTbl = {}
                for _, cell in ipairs(sc.Cells) do
                    table.insert(cellsTbl, {
                        X = SanitizeNum(cell.X, 0),
                        Y = SanitizeNum(cell.Y, 0),
                        R = SanitizeNum(cell.R, 2000),
                        Type = tonumber(cell.Type) or 0,
                        Power = SanitizeNum(cell.Power, 0.5),
                    })
                end
                c.Cells = cellsTbl
            end
            if type(sc.Way) == "table" then
                local wayTbl = {}
                for _, w in ipairs(sc.Way) do
                    table.insert(wayTbl, {
                        X = SanitizeNum(w.X, 0),
                        Y = SanitizeNum(w.Y, 0),
                    })
                end
                c.Way = wayTbl
            end
        end)
        if not applied then error("failed to restore contract "..i) end
    end
end

local function RestorePersistentItems(gs, savedItems)
    if type(savedItems) ~= "table" then return end
    local itemClass = StaticFindObject("/Script/TrashJet.TJItem")
    if not itemClass or not itemClass:IsValid() then
        LogLine("ERROR: Could not find /Script/TrashJet.TJItem")
        return
    end

    -- Keep ownership intact. Retry in a quiet lobby after everyone drops their gear.
    for _, crew in ipairs(FindAllOf("TJCrew") or {}) do
        if crew:IsValid() then
            local held = SafeCall(function() return crew.Held end, nil)
            if held and held:IsValid() and SafeCall(function() return held:IsA(itemClass) end, false) then
                local kind = SafeCall(function() return tonumber(held.Kind) end, 0)
                if PERSISTENT_ITEMS[kind] then
                    return false,"请让所有队员先放下设备再读档"
                end
            end
        end
    end

    local function DoSwapItems()
        local world = SafeCall(function() return gs:GetWorld() end, nil)
        local gps = UEHelpers.GetGameplayStatics()
        local kml = UEHelpers.GetKismetMathLibrary()
        if not world or not world:IsValid() or not gps or not gps:IsValid() then
            return false,"场景尚未就绪"
        end

        -- Keep old actors until every replacement has been created successfully.
        local originals,replacements={},{}
        for _, it in ipairs(FindAllOf("TJItem") or {}) do
            if IsItemAlive(it) then
                local kind = SafeCall(function() return tonumber(it.Kind) end, 0)
                local cargoLot = SafeCall(function() return tonumber(it.CargoLot) end, -1)
                if cargoLot == -1 and PERSISTENT_ITEMS[kind] then
                    originals[#originals+1]=it
                end
            end
        end

        -- Step 3: Spawn each saved item on Authority Server (bReplicates=true syncs to all clients!)
        local spawnedCount = 0
        for _, si in ipairs(savedItems) do
            local kind = tonumber(si.Kind) or 0
            if PERSISTENT_ITEMS[kind] then
                pcall(function()
                    local loc = {
                        X = SanitizeNum(si.Location and si.Location.X, 600),
                        Y = SanitizeNum(si.Location and si.Location.Y, 0),
                        Z = SanitizeNum(si.Location and si.Location.Z, 55),
                    }
                    local rot = {
                        Pitch = SanitizeNum(si.Rotation and si.Rotation.Pitch, 0),
                        Yaw = SanitizeNum(si.Rotation and si.Rotation.Yaw, 0),
                        Roll = SanitizeNum(si.Rotation and si.Rotation.Roll, 0),
                    }
                    local scale = { X = 1.0, Y = 1.0, Z = 1.0 }
                    local xform = nil
                    if kml and kml:IsValid() then
                        xform = kml:MakeTransform(loc, rot, scale)
                    else
                        xform = {
                            Rotation = { X = 0.0, Y = 0.0, Z = 0.0, W = 1.0 },
                            Translation = loc,
                            Scale3D = scale
                        }
                    end

                    local newItem = gps:BeginDeferredActorSpawnFromClass(world, itemClass, xform, 1, nil, 0)
                    if newItem and newItem:IsValid() then
                        replacements[#replacements+1]=newItem
                        newItem.Kind = kind
                        newItem.Charge = SanitizeNum(si.Charge, 1.0)
                        newItem.Seed = tonumber(si.Seed) or 0
                        newItem.ClosetSlot = tonumber(si.ClosetSlot) or -1
                        newItem.Parked = tonumber(si.Parked) or 0
                        newItem.bSecured = si.bSecured == true
                        newItem.bOpened = si.bOpened == true
                        if type(si.Tint) == "table" then
                            newItem.Tint = {
                                R = SanitizeNum(si.Tint.R, 1.0),
                                G = SanitizeNum(si.Tint.G, 1.0),
                                B = SanitizeNum(si.Tint.B, 1.0),
                                A = SanitizeNum(si.Tint.A, 1.0),
                            }
                        end

                        gps:FinishSpawningActor(newItem, xform, 0)
                        newItem:OnRep_Kind()
                        pcall(function() newItem:OnRep_Tint() end)
                        if (tonumber(si.ClosetSlot) or -1) >= 0 then
                            pcall(function() newItem:OnRep_ClosetSlot() end)
                        else
                            pcall(function() newItem:K2_TeleportTo(loc, rot) end)
                        end
                        spawnedCount = spawnedCount + 1
                    end
                end)
            end
        end

        if spawnedCount~=#savedItems then
            for _,item in ipairs(replacements) do pcall(function() item:K2_DestroyActor() end) end
            return false,"设备生成不完整，已保留原设备"
        end
        for _,item in ipairs(originals) do item:K2_DestroyActor() end
        LogLine("Restored " .. spawnedCount .. " persistent cabin/closet items.")
        return true
    end

    return DoSwapItems()
end

local function ClearPending()
    PendingTicket=PendingTicket+1
    PendingTimer,PendingLoadSlot,PendingContent,PendingTeamOnly=nil,nil,nil,false
end

local function LoadFromSlot(slotId, allowQueue, teamOnly)
    if not IsValidSlotId(slotId) then
        return false, "无效的存档槽位: " .. tostring(slotId)
    end
    local data, readErr, content = ReadSlotData(slotId)
    if not data or not data.gameState then
        local msg = string.format("[%s] 为空或损坏，无法读取", SLOT_LABELS[slotId] or slotId)
        local gs = FindFirstOf("TJGameState")
        BroadcastToast(gs, msg, 2, "ui_error")
        return false, msg .. (readErr and (" (" .. tostring(readErr) .. ")") or "")
    end

    local gs, gm, plane, hasAuth, locState = GetGameContext()
    if locState ~= "game" or not gs then
        if allowQueue then
            PendingLoadSlot = slotId
            PendingTeamOnly,PendingContent = teamOnly==true,content
            PendingTicket=PendingTicket+1
            PendingTimer=nil
            LastStatusMsg = "已预约 "..SLOT_LABELS[slotId].."，请以房主身份创建航班或选择单人机长"
            LogLine(LastStatusMsg)
            return true, LastStatusMsg
        end
        return false, "请先创建单人或联机房间后再读取存档"
    end

    if not hasAuth then
        BroadcastToast(gs, "只有房主(Host)才能读取存档", 2, nil)
        return false, "只有房主才能读取存档"
    end

    local isStaging = SafeCall(function() return gs.bStaging end, false)
    local phase = tonumber(SafeCall(function() return gs.Phase end, -1)) or -1
    local bGateOpen = SafeCall(function() return gs.bGateOpen end, false)
    local bFired = SafeCall(function() return gs.bFired end, false)

    -- In Crew Room (staging) or Results/GameOver: queue load to apply immediately upon entering Lobby!
    if isStaging or phase == 6 or phase == 7 or bFired or not plane then
        if allowQueue then
            PendingLoadSlot = slotId
            PendingTeamOnly,PendingContent = teamOnly==true,content
            PendingTicket=PendingTicket+1
            PendingTimer=nil
            local msg = string.format("【已预约读档】进入航站楼大厅后将自动恢复 [%s] (第%d天 $%d)",
                SLOT_LABELS[slotId] or slotId, tonumber(data.gameState.Day) or 1, tonumber(data.gameState.Money) or 0)
            BroadcastToast(gs, msg, 0, "ui_confirm")
            return true, msg
        else
            return false, "请等待返回航站楼大厅后再读档"
        end
    end

    if phase ~= 0 or bGateOpen then
        local msg = "登机口已开或飞行中，无法直接读档！请完成航班返回大厅后再读档"
        BroadcastToast(gs, msg, 2, "ui_error")
        return false, msg
    end

    if IsLoadingNow then
        return false, "正在读取存档中，请稍候..."
    end
    if #data.gameState.Contracts~=SafeCall(function() return gs.Contracts:GetArrayNum() end,-1) then
        BroadcastToast(gs,"当前航班数量与存档不符，已取消读档",2,"ui_error")
        return false,"航班数量不符"
    end

    IsLoadingNow = true
    ClearPending()
    local ran,ready,reason=pcall(RestorePersistentItems,gs,data.items)
    if not ran or not ready then
        IsLoadingNow=false
        local errorMsg=reason or "设备恢复失败，请检查存档"
        LogLine("Load failed: "..tostring(ready).." / "..tostring(reason))
        BroadcastToast(gs,errorMsg,2,"ui_error")
        return false,errorMsg
    end
    LoadGeneration=LoadGeneration+1
    IgnoreAutoSaveUntil = os.clock() + 6.0

    local g = data.gameState

    local applied,applyError=pcall(function()
        gs.Day = tonumber(g.Day) or 1
        gs.Cycle = tonumber(g.Cycle) or 0
        gs.Money = tonumber(g.Money) or 0
        gs.Quota = tonumber(g.Quota) or 1500
        gs.QuotaEarned = tonumber(g.QuotaEarned) or 0
        gs.FlightsLeft = tonumber(g.FlightsLeft) or 3
        gs.Upgrades = tonumber(g.Upgrades) or 0
        gs.HereBiome = tonumber(g.HereBiome) or 3
        gs.HereSky = tonumber(g.HereSky) or 0
        gs.DaySky = tonumber(g.DaySky) or 0
        gs.SelectedContract = -1
        gs.bFired = false

    -- 2. Restore RescueLines (BOTH GS.RescueLines AND ATJGameMode+0x39C shadow!)
    RestoreRescueLines(gs, gm, g.RescueLines)

    -- 3. Restore Departure Board Contracts (with Cells & Waypoints)
    RestoreContracts(gs, g.Contracts)

    -- 4. Restore ATJPlane state (Fuel, Hull, WindowBroken, WindowPatched + OnRep_Windows)
    if plane and plane:IsValid() and type(data.plane) == "table" then
        pcall(function()
            plane.F.Fuel = SanitizeNum(data.plane.Fuel, 1.0)
            plane.F.Hull = SanitizeNum(data.plane.Hull, 100.0)
            plane.WindowBroken = tonumber(data.plane.WindowBroken) or 0
            plane.WindowPatched = tonumber(data.plane.WindowPatched) or 0
            plane:OnRep_Windows()
        end)
    end

    -- 5. Restore Crew Member Run Stats
    Crew.restore(gs,data,teamOnly)

    end)
    IsLoadingNow=false
    if not applied then
        LogLine("Load aborted: "..tostring(applyError))
        BroadcastToast(gs,"读档未完成，请重新建房并读取原存档",2,"ui_error")
        return false,"读档未完成"
    end

    local upgStr = FormatUpgradesText(g.Upgrades, g.RescueLines)
    local msg = string.format("【已读档 %s】第%d天 | $%d | 配额 $%d/$%d | %s",
        SLOT_LABELS[slotId] or slotId,
        tonumber(g.Day) or 1,
        tonumber(g.Money) or 0,
        tonumber(g.QuotaEarned) or 0,
        tonumber(g.Quota) or 1500,
        upgStr)
    BroadcastToast(gs, msg, 0, "ui_confirm")
    LogLine("Loaded slot " .. slotId .. " successfully.")
    return true, msg
end

-- ============================================================================
-- The native window and the optional compatibility bridge use identical permissions.
-- ============================================================================
local function OpenSaveManagerUI()
    if Desk then
        Desk.toggle()
    else
        LastStatusMsg="游戏内面板暂不可用，仍可使用 F5、F6、F7 和 F9"
        LogLine(LastStatusMsg)
    end
end

local function BuildState()
    local gs, gm, plane, hasAuth, locState = GetGameContext()
    local state = {
        modVersion = MOD_VERSION,
        updatedAt = os.time(),
        location = locState,
        isHost = hasAuth,
        activeSlot = SLOT_ORDER[CurrentSlotIndex],
        pendingLoadSlot = PendingLoadSlot,
        pendingTeamOnly = PendingTeamOnly,
        lastMessage = LastStatusMsg,
    }

    if gs and gs:IsValid() then
        local phase = tonumber(SafeCall(function() return gs.Phase end, -1)) or -1
        local bStaging = SafeCall(function() return gs.bStaging end, false) == true
        local bGateOpen = SafeCall(function() return gs.bGateOpen end, false) == true
        local bFired = SafeCall(function() return gs.bFired end, false) == true
        local crewNames = Crew.names(gs)
        state.live = {
            bStaging = bStaging,
            Phase = phase,
            PhaseName = bStaging and "联机准备室" or (PHASE_NAMES[phase] or ("阶段" .. phase)),
            bGateOpen = bGateOpen,
            bFired = bFired,
            canSave = hasAuth and not bStaging and phase == 0 and not bGateOpen and not bFired
                and plane ~= nil and not IsLoadingNow and not PendingLoadSlot,
            canLoadNow = hasAuth and (not bStaging) and (phase == 0) and (not bGateOpen) and (not bFired) and (plane ~= nil),
            canQueueLoad = hasAuth and (bStaging or phase == 6 or phase == 7 or bFired),
            Day = tonumber(gs.Day) or 1,
            Cycle = tonumber(gs.Cycle) or 0,
            Money = tonumber(gs.Money) or 0,
            Quota = tonumber(gs.Quota) or 1500,
            QuotaEarned = tonumber(gs.QuotaEarned) or 0,
            FlightsLeft = tonumber(gs.FlightsLeft) or 3,
            Upgrades = tonumber(gs.Upgrades) or 0,
            RescueLines = tonumber(gs.RescueLines) or 0,
            UpgradesText = FormatUpgradesText(gs.Upgrades, gs.RescueLines),
            HereBiome = tonumber(gs.HereBiome) or 3,
            CrewCount = #crewNames,
            CrewNames = crewNames,
            Fuel = plane and SanitizeNum(SafeCall(function() return plane.F.Fuel end, 1.0), 1.0) or 1.0,
            Hull = plane and SanitizeNum(SafeCall(function() return plane.F.Hull end, 100.0), 100.0) or 100.0,
        }
    end

    return state
end

local function SelectSlot(slotId)
    for i,s in ipairs(SLOT_ORDER) do
        if slotId==s then
            CurrentSlotIndex=i
            ConfirmSaveSlot,ConfirmLoadSlot=nil,nil
            return true
        end
    end
    return false
end

local function DeskAction(action,slotId,original,option)
    if action=="cancel" then
        ClearPending()
        LastStatusMsg="已取消预约读档"
        return true,LastStatusMsg
    end
    if not IsValidSlotId(slotId) then return false,"无效的存档位置" end
    local path=GetSlotPath(slotId)
    if SafeReadFile(path)~=original then return false,"存档已更新，请重新选择" end
    if action=="save" and IsManualSlot(slotId) then
        return SaveToSlot(slotId,nil,false)
    elseif action=="load" then
        return LoadFromSlot(slotId,true,option==true)
    elseif action=="note" and IsManualSlot(slotId) then
        local d=ReadSlotData(slotId)
        if not d or type(option)~="string" then return false,"存档内容不可用" end
        if PendingLoadSlot==slotId then return false,"请先取消这个槽位的预约" end
        if not utf8.len(option) or utf8.len(option)>24 then return false,"备注最多 24 个字" end
        d.meta.note=option:gsub("%c"," "):match("^%s*(.-)%s*$")
        local ok=AtomicWriteFile(path,json.encode(d,true))
        return ok,ok and "备注已更新" or "写入失败，原存档已保留"
    end
    return false,"此操作不可用"
end

local function StartDesk()
    if not StaticConstructObject then return end
    local ui=require("flightdesk")
    Desk=ui.start({
        log=LogLine, controller=GetLocalPlayerController, slots=SLOT_ORDER, labels=SLOT_LABELS,
        read=ReadSlotData, session=BuildState, select=SelectSlot, run=DeskAction,
        biome=BIOME_NAMES, upgrades=FormatUpgradesText,
        pending=function() return PendingLoadSlot end
    })
end

local function WriteBridgeState(force)
    if not LegacyBridge then return end
    local now=os.clock()
    if not force and (now-LastBridgeWrite)<0.6 then return end
    local state=BuildState()
    local encoded = json.encode(state, false)
    -- Only write when content changed or every 2.5s heartbeat
    local hashNoTime = encoded:gsub('"updatedAt":%d+', '')
    if force or hashNoTime ~= LastBridgeHash or (now - LastBridgeWrite) >= 2.5 then
        LastBridgeHash = hashNoTime
        LastBridgeWrite = now
        AtomicWriteFile(BRIDGE_STATE_PATH, encoded)
    end
end

local function PollBridgeCommand()
    if not LegacyBridge then return end
    local raw = SafeReadFile(BRIDGE_CMD_PATH)
    if not raw or raw == "" then return end
    if not os.remove(BRIDGE_CMD_PATH) then return end

    local cmd = json.decode(raw)
    if type(cmd) ~= "table" or type(cmd.action) ~= "string" then return end
    local now=os.time()
    if type(cmd.sentAt)~="number" or cmd.sentAt<StartedAt or cmd.sentAt<now-5 or cmd.sentAt>now+2 then
        LastStatusMsg="已忽略过期请求，请重新操作"
        return
    end

    LogLine("Bridge command: " .. tostring(cmd.action) .. " slot=" .. tostring(cmd.slot))

    if cmd.action == "save" and IsManualSlot(cmd.slot) then
        SaveToSlot(cmd.slot, cmd.note, false)
    elseif cmd.action == "load" and IsValidSlotId(cmd.slot) then
        LoadFromSlot(cmd.slot, true)
    elseif cmd.action == "select_slot" and IsValidSlotId(cmd.slot) then
        for i, s in ipairs(SLOT_ORDER) do
            if s == cmd.slot then CurrentSlotIndex = i; break end
        end
    elseif cmd.action == "cancel_pending" then
        ClearPending()
        LastStatusMsg = "已取消预约读档"
    end

    WriteBridgeState(true)
end

-- ============================================================================
-- Phase Watcher: Auto-Save After Flights + Apply Queued Load on Lobby Entry
-- ============================================================================

local function TickWatcher()
    local gs, gm, plane, hasAuth, locState = GetGameContext()
    if locState ~= "game" or not gs then
        LastPhase = nil
        if LastGameStateAddr then
            Crew.reset()
            if PendingLoadSlot then ClearPending() end
        end
        LastStaging = nil
        LastGameStateAddr = nil
        WriteBridgeState(false)
        PollBridgeCommand()
        return
    end

    if hasAuth then
        local gsAddr = SafeCall(function() return gs:GetAddress() end, 0)
        Crew.tick(gs) -- observe disconnects as well as new arrivals
        local phase = tonumber(SafeCall(function() return gs.Phase end, -1)) or -1
        local staging = SafeCall(function() return gs.bStaging end, false) == true
        local bFired = SafeCall(function() return gs.bFired end, false) == true
        local bGateOpen = SafeCall(function() return gs.bGateOpen end, false) == true

        if gsAddr ~= LastGameStateAddr then
            LastGameStateAddr = gsAddr
            LastPhase = phase
            LastStaging = staging
            LogLine(string.format("Entered L_Game as Host (staging=%s phase=%d)", tostring(staging), phase))
        end

        -- 1. Auto-apply queued load once Host enters clean Terminal Lobby!
        if PendingLoadSlot and not PendingTimer and (not staging) and phase == 0 and (not bFired) and (not bGateOpen) and plane and (not IsLoadingNow) then
            local targetSlot,sharedOnly = PendingLoadSlot,PendingTeamOnly
            PendingTicket=PendingTicket+1
            local ticket=PendingTicket
            PendingTimer=ticket
            LogLine("Applying queued load slot after settle delay: " .. targetSlot)
            ExecuteWithDelay(900, function()
                ExecuteInGameThread(function()
                    if PendingTimer~=ticket then return end
                    PendingTimer=nil
                    if PendingLoadSlot~=targetSlot then return end
                    local nowGs=GetGameContext()
                    local expected=PendingContent
                    ClearPending()
                    if not nowGs or nowGs:GetAddress()~=gsAddr then return end
                    if SafeReadFile(GetSlotPath(targetSlot))~=expected then
                        BroadcastToast(nowGs,"预约后该存档发生了变化，请重新选择",2,"ui_error")
                        return
                    end
                    LoadFromSlot(targetSlot, false, sharedOnly)
                    WriteBridgeState(true)
                end)
            end)
        end

        -- 2. Rolling Auto-Save when returning to Terminal Lobby after a flight!
        if LastPhase ~= nil and LastPhase >= 2 and LastPhase <= 6 and phase == 0 and (not staging) and (not bFired) then
            if os.clock() > IgnoreAutoSaveUntil then
                local scheduledAt=LoadGeneration
                IgnoreAutoSaveUntil = os.clock() + 10.0
                LogLine("Detected return to Lobby after flight (prevPhase=" .. tostring(LastPhase) .. "), scheduling Auto-Save...")
                ExecuteWithDelay(1500, function()
                    ExecuteInGameThread(function()
                        local curGs, _, curPlane, curAuth = GetGameContext()
                        if not curGs or curGs:GetAddress()~=gsAddr or LoadGeneration~=scheduledAt
                            or PendingLoadSlot or IsLoadingNow or curGs.bGateOpen then return end
                        if curAuth and curGs and curPlane and tonumber(curGs.Phase) == 0 and not curGs.bStaging and not curGs.bFired then
                            local hasProgress = (tonumber(curGs.Day) or 1) > 1
                                or (tonumber(curGs.Cycle) or 0) > 0
                                or (tonumber(curGs.Money) or 0) > 0
                                or (tonumber(curGs.QuotaEarned) or 0) > 0
                                or (tonumber(curGs.Upgrades) or 0) > 0
                                or (tonumber(curGs.RescueLines) or 0) > 0
                            if hasProgress then
                                RotateAndAutoSave()
                                WriteBridgeState(true)
                            end
                        end
                    end)
                end)
            end
        end

        LastPhase = phase
        LastStaging = staging
    elseif PendingLoadSlot and not gs:HasAuthority() then
        ClearPending()
        LastStatusMsg="当前是队员，预约已取消。请让房主读档。"
        LogLine(LastStatusMsg)
    end

    PollBridgeCommand()
    WriteBridgeState(false)
end

-- ============================================================================
-- Crew Chat Command Handler (/save, /load, /slots, /ui) - Host Only!
-- ============================================================================

local function ParseSlotArg(arg)
    if not arg or arg == "" then return SLOT_ORDER[CurrentSlotIndex] end
    local low = arg:lower()
    if low:match("^[1-6]$") then return "slot_" .. low end
    if low:match("^slot_[1-6]$") then return low end
    if low:match("^auto[1-4]$") then return "auto_" .. low:sub(5, 5) end
    if low:match("^auto_[1-4]$") then return low end
    if low == "auto" then return "auto_1" end
    return nil
end

local function InitChatHook()
    local ok, err = pcall(function()
        RegisterHook("/Script/TrashJet.TJPlayerController:ServerCrewChat", function(selfParam, msgParam)
            local pc = selfParam:get()
            local msg = SafeCall(function() return msgParam:get():ToString() end, "")
            if not msg or msg:sub(1, 1) ~= "/" then return end

            -- Only execute if sender is the Host!
            local isSenderHost = SafeCall(function()
                return pc and pc:IsValid() and pc.PlayerState and pc.PlayerState:IsValid() and pc.PlayerState.bHost == true
            end, false)
            if not isSenderHost then return end

            local cmd, rest = msg:match("^/(%S+)%s*(.*)$")
            if not cmd then return end
            cmd = cmd:lower()

            if cmd == "save" or cmd == "s" then
                local slotArg, note = rest:match("^(%S+)%s*(.*)$")
                local slotId = ParseSlotArg(slotArg)
                if not slotId or not IsManualSlot(slotId) then
                    SendHostChatReply(pc, "未存档。请指定手动槽 1 至 6，例如 /save 2 机场")
                    return
                end
                local _, resMsg = SaveToSlot(slotId, note, false)
                SendHostChatReply(pc, resMsg)
                WriteBridgeState(true)

            elseif cmd == "load" or cmd == "l" then
                local slotArg = rest:match("^(%S+)")
                local slotId = ParseSlotArg(slotArg)
                if not slotId then
                    SendHostChatReply(pc, "用法: /load 1~6 或 /load auto1~auto4")
                    return
                end
                local _, resMsg = LoadFromSlot(slotId, true)
                SendHostChatReply(pc, resMsg)
                WriteBridgeState(true)

            elseif cmd == "slots" or cmd == "saves" then
                local foundAny = false
                for _, sid in ipairs(SLOT_ORDER) do
                    local d = ReadSlotData(sid)
                    if d and d.gameState then
                        foundAny = true
                        local noteStr = (d.meta and d.meta.note and d.meta.note ~= "") and (" [" .. d.meta.note .. "]") or ""
                        SendHostChatReply(pc, string.format("%s%s: %s", SLOT_LABELS[sid], noteStr, FormatSlotSummary(d)))
                    end
                end
                if not foundAny then
                    SendHostChatReply(pc, "当前还没有任何存档。在航站楼按 F5 或输入 /save 1 即可存档。")
                end

            elseif cmd == "ui" or cmd == "savemenu" then
                OpenSaveManagerUI()
                if not Desk then SendHostChatReply(pc, LastStatusMsg) end
            end
        end)
    end)
    if ok then
        LogLine("Hooked ATJPlayerController:ServerCrewChat for /save /load /slots /ui commands.")
    else
        LogLine("Warning: Could not hook ServerCrewChat: " .. tostring(err))
    end
end

-- ============================================================================
-- Hotkeys: F5 Save | F6/F7 Switch Slot | F9 Load (double-tap confirm) | F8 UI
-- ============================================================================

local function CanTriggerHotkey()
    local now = os.clock()
    if (now - LastHotkeyTime) < 0.45 then return false end
    LastHotkeyTime = now
    return true
end

local function AnnounceSelectedSlot()
    local slotId = SLOT_ORDER[CurrentSlotIndex]
    local label = SLOT_LABELS[slotId] or slotId
    local d = ReadSlotData(slotId)
    local info = d and FormatSlotSummary(d) or "空槽位"
    local noteStr = (d and d.meta and d.meta.note and d.meta.note ~= "") and (" (" .. d.meta.note .. ")") or ""
    local gs = FindFirstOf("TJGameState")
    BroadcastToast(gs, string.format("当前槽位 [%s]%s: %s", label, noteStr, info), 0, "ui_tab")
    WriteBridgeState(true)
end

local function RegisterHotkeys()
    -- F5: Quick Save to current manual slot (with safety guard against overwriting high-progress save with fresh Day 1!)
    RegisterKeyBind(Key.F5, function()
        if (Desk and Desk.active()) or not CanTriggerHotkey() then return end
        ExecuteInGameThread(function()
            local slotId = SLOT_ORDER[CurrentSlotIndex]
            if not IsManualSlot(slotId) then
                ConfirmSaveSlot = nil
                BroadcastToast(FindFirstOf("TJGameState"), "自动槽只读，请用 F6 或 F7 选择手动槽", 2, nil)
                return
            end
            ConfirmLoadSlot = nil

            local gs, _, _, hasAuth = GetGameContext()
            if gs and hasAuth then
                local curDay = tonumber(gs.Day) or 1
                local curMoney = tonumber(gs.Money) or 0
                local curEarned = tonumber(gs.QuotaEarned) or 0
                local curUpgrades = tonumber(gs.Upgrades) or 0
                local curRescue = tonumber(gs.RescueLines) or 0
                local isFreshRun = (curDay <= 1 and curMoney == 0 and curEarned == 0 and curUpgrades == 0 and curRescue == 0)

                if isFreshRun then
                    local existing = ReadSlotData(slotId)
                    if existing and existing.gameState then
                        local eg = existing.gameState
                        local existingHasProgress = (tonumber(eg.Day) or 1) > 1 or (tonumber(eg.Money) or 0) > 0 or (tonumber(eg.Upgrades) or 0) > 0
                        local now = os.clock()
                        if existingHasProgress and not (ConfirmSaveSlot == slotId and now <= ConfirmSaveExpire) then
                            ConfirmSaveSlot = slotId
                            ConfirmSaveExpire = now + 4.5
                            BroadcastToast(gs, string.format("防误触：[%s] 已有第%d天($%d)进度！4秒内再按一次 F5 才覆盖",
                                SLOT_LABELS[slotId] or slotId, tonumber(eg.Day) or 1, tonumber(eg.Money) or 0), 2, "ui_error")
                            return
                        end
                    end
                end
            end

            ConfirmSaveSlot = nil
            SaveToSlot(slotId, nil, false)
            WriteBridgeState(true)
        end)
    end)

    -- F6: Previous Save Slot
    RegisterKeyBind(Key.F6, function()
        if (Desk and Desk.active()) or not CanTriggerHotkey() then return end
        ExecuteInGameThread(function()
            CurrentSlotIndex = CurrentSlotIndex - 1
            if CurrentSlotIndex < 1 then CurrentSlotIndex = #SLOT_ORDER end
            ConfirmLoadSlot = nil
            AnnounceSelectedSlot()
        end)
    end)

    -- F7: Next Save Slot
    RegisterKeyBind(Key.F7, function()
        if (Desk and Desk.active()) or not CanTriggerHotkey() then return end
        ExecuteInGameThread(function()
            CurrentSlotIndex = CurrentSlotIndex + 1
            if CurrentSlotIndex > #SLOT_ORDER then CurrentSlotIndex = 1 end
            ConfirmLoadSlot = nil
            AnnounceSelectedSlot()
        end)
    end)

    -- F9: Load Current Save Slot (with 4-second double-tap confirmation to prevent accidents!)
    RegisterKeyBind(Key.F9, function()
        if (Desk and Desk.active()) or not CanTriggerHotkey() then return end
        ExecuteInGameThread(function()
            local slotId = SLOT_ORDER[CurrentSlotIndex]
            local label = SLOT_LABELS[slotId] or slotId
            local d = ReadSlotData(slotId)
            local gs = FindFirstOf("TJGameState")
            if not d or not d.gameState then
                BroadcastToast(gs, string.format("[%s] 为空，请按 F6/F7 切换有数据的槽位", label), 2, "ui_error")
                return
            end

            local now = os.clock()
            if ConfirmLoadSlot == slotId and now <= ConfirmLoadExpire then
                ConfirmLoadSlot = nil
                LoadFromSlot(slotId, true)
                WriteBridgeState(true)
            else
                ConfirmLoadSlot = slotId
                ConfirmLoadExpire = now + 4.5
                BroadcastToast(gs, string.format("4秒内再按一次 F9 确认读取 [%s] (第%d天 $%d)",
                    label, tonumber(d.gameState.Day) or 1, tonumber(d.gameState.Money) or 0), 0, "ui_tab")
            end
        end)
    end)

    RegisterKeyBind(Key.F8, function()
        ExecuteInGameThread(OpenSaveManagerUI)
    end)

    LogLine("Registered hotkeys: F5=Save, F6/F7=Switch Slot, F8=UI Manager, F9=Load(x2 confirm)")
end

-- ============================================================================
-- Initialization
-- ============================================================================

EnsureSaveDirs()
LogLine("=== TJMultiplayerSave v" .. MOD_VERSION .. " Starting ===")
InitCustomProperties()
InitChatHook()
local uiOK,uiError=pcall(StartDesk)
if not uiOK then LogLine("Window init failed: "..tostring(uiError)) end
RegisterHotkeys()

LoopAsync(400, function()
    ExecuteInGameThread(function()
        local ok,err=pcall(TickWatcher)
        if not ok and err~=LastWatchError then
            LastWatchError=err
            LogLine("Save observer failed: "..tostring(err))
        end
    end)
    return false
end)

LogLine("TJMultiplayerSave initialized successfully.")
