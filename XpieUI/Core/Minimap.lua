-- Minimap.lua  (XpieUI)
-- The Minimap tab on the General page: the location bar of the game's own
-- minimap header (MinimapCluster.ZoneTextButton, the zone name).
--   Width        the location bar wider or narrower, nothing else in the
--                header resized. The clock sits inside its right end, the
--                calendar on that end and the tracking magnifier on the left
--                one, so they follow it. Grow From picks the end that stays
--                put. The bar's art (StateTexture) fills the button.
--   Tooltip      hovering it lists the zone, coordinates, home, PvP status,
--                zone levels, dungeons in the zone and for your level (with
--                entrance coordinates where the game has them), professions.
--   Right-click  your coordinates into the chat box (not sent).
-- A left-click still opens the world map (the game's own OnClick). Our own
-- code and data; zone levels come from the game when it has them (Forever
-- returns 0), else the table below.

local _, addon = ...

addon.defaults.minimap = {
    customWidth = false,
    width = 152,
    grow = "center",        -- center | left (right end stays) | right (left end stays)
    tooltip = true,
    tipLevels = true,
    tipZoneDungeons = true,
    tipLevelDungeons = true,
    tipProfessions = true,
    dungeonCount = 5,
    rightClickCoords = true,
}

local MIN_WIDTH, MAX_WIDTH = 60, 400

local function DB() return XpieUIDB and XpieUIDB.minimap end

-- ---------------------------------------------------------------------------
-- Width
-- ---------------------------------------------------------------------------
-- The game sets the bar's width and point itself (log in, zoning, Edit
-- Mode's Header Underneath). Hooks keep what it last set as the base and put
-- ours on top of it.
local base              -- { w, textW, point = { p, rel, rp, x, y } }
local applying = false
local widthHooked = false

local function Button() return MinimapCluster and MinimapCluster.ZoneTextButton end

local function ReadPoint(frame)
    if frame:GetNumPoints() ~= 1 then return nil end
    return { frame:GetPoint(1) }
end

-- How far across the point is: LEFT 0, CENTER/TOP/BOTTOM 0.5, RIGHT 1.
local function Across(point)
    if point:find("LEFT") then return 0 end
    if point:find("RIGHT") then return 1 end
    return 0.5
end

local ApplyWidth

local function CaptureBase()
    local btn = Button()
    if not btn then return end
    base = base or {}
    if not base.w then base.w = btn:GetWidth() end
    if not base.textW and MinimapZoneText then base.textW = MinimapZoneText:GetWidth() end
    if not base.point then base.point = ReadPoint(btn) end
end

local function HookWidth(btn)
    if widthHooked then return end
    widthHooked = true
    local function Sized(frame)
        if applying then return end
        base = base or {}
        base.w = frame:GetWidth()
        ApplyWidth()
    end
    hooksecurefunc(btn, "SetWidth", Sized)
    hooksecurefunc(btn, "SetSize", Sized)
    hooksecurefunc(btn, "SetPoint", function(frame)
        if applying then return end
        base = base or {}
        base.point = ReadPoint(frame)
        ApplyWidth()
    end)
end

ApplyWidth = function()
    local btn, db = Button(), DB()
    if not (btn and db and base and base.w) then return end
    if InCombatLockdown() and btn:IsProtected() then
        addon.applyPending = true
        return
    end
    local on = db.customWidth
    local width = on and db.width or base.w
    local delta = width - base.w
    applying = true
    if math.abs(btn:GetWidth() - width) > 0.25 then btn:SetWidth(width) end
    if base.point then
        local p, rel, rp, x, y = unpack(base.point)
        local f, shift = Across(p), 0
        if on then
            if db.grow == "left" then shift = -(1 - f) * delta          -- right end stays
            elseif db.grow == "right" then shift = f * delta             -- left end stays
            else shift = -(0.5 - f) * delta end                         -- centre stays
        end
        btn:ClearAllPoints()
        btn:SetPoint(p, rel, rp, (x or 0) + shift, y or 0)
    end
    if MinimapZoneText and base.textW then
        MinimapZoneText:SetWidth(math.max(20, base.textW + delta))
    end
    applying = false
end

-- ---------------------------------------------------------------------------
-- Zone levels (the game's C_Map.GetMapLevels returns 0 on Forever)
-- ---------------------------------------------------------------------------
-- [uiMapID] = { min, max }: the classic zones' usual level ranges.
local ZONE_LEVELS = {
    -- Eastern Kingdoms
    [1426] = { 1, 10 },  [1429] = { 1, 10 },  [1420] = { 1, 10 },     -- Dun Morogh, Elwynn, Tirisfal
    [1432] = { 10, 20 }, [1421] = { 10, 20 }, [1436] = { 10, 20 },    -- Loch Modan, Silverpine, Westfall
    [1433] = { 15, 25 }, [1431] = { 18, 30 },                         -- Redridge, Duskwood
    [1424] = { 20, 30 }, [1437] = { 20, 30 },                         -- Hillsbrad, Wetlands
    [1416] = { 30, 40 }, [1417] = { 30, 40 }, [1434] = { 30, 45 },    -- Alterac, Arathi, Stranglethorn
    [1418] = { 35, 45 }, [1435] = { 35, 45 },                         -- Badlands, Swamp of Sorrows
    [1425] = { 40, 50 }, [1427] = { 43, 50 }, [1419] = { 45, 55 },    -- Hinterlands, Searing Gorge, Blasted Lands
    [1428] = { 50, 58 }, [1422] = { 51, 58 }, [1423] = { 53, 60 },    -- Burning Steppes, W/E Plaguelands
    [1430] = { 55, 60 },                                              -- Deadwind Pass
    -- Kalimdor
    [1411] = { 1, 10 },  [1412] = { 1, 10 },  [1438] = { 1, 10 },     -- Durotar, Mulgore, Teldrassil
    [1439] = { 10, 20 }, [1413] = { 10, 25 },                         -- Darkshore, The Barrens
    [1442] = { 15, 27 }, [1440] = { 18, 30 }, [1441] = { 25, 35 },    -- Stonetalon, Ashenvale, Thousand Needles
    [1443] = { 30, 40 }, [1445] = { 35, 45 },                         -- Desolace, Dustwallow
    [1444] = { 40, 50 }, [1446] = { 40, 50 }, [1447] = { 45, 55 },    -- Feralas, Tanaris, Azshara
    [1448] = { 48, 55 }, [1449] = { 48, 55 },                         -- Felwood, Un'Goro
    [1451] = { 55, 60 }, [1452] = { 55, 60 },                         -- Silithus, Winterspring
    -- WoW Forever
    [2521] = { 1, 12 },  [2548] = { 35, 45 },                         -- Zephras Isle, Riverglades
    [2652] = { 41, 45 }, [2482] = { 55, 60 },                         -- Shen'dralas, Mount Hyjal
}

-- The same by name, in case a client gives a zone another map ID.
local ZONE_LEVELS_BY_NAME = {
    ["Zephras Isle"] = { 1, 12 },
    ["Riverglades"] = { 35, 45 },
    ["Shen'dralas"] = { 41, 45 },
    ["Mount Hyjal"] = { 55, 60 },
    ["Hyjal"] = { 55, 60 },
}

local function ZoneLevels(mapID)
    local id, guard = mapID, 0
    while id and id ~= 0 and guard < 6 do
        guard = guard + 1
        if C_Map.GetMapLevels then
            local ok, lo, hi = pcall(C_Map.GetMapLevels, id)
            if ok and lo and hi and lo > 0 and hi > 0 then return lo, hi end
        end
        if ZONE_LEVELS[id] then return ZONE_LEVELS[id][1], ZONE_LEVELS[id][2] end
        local info = C_Map.GetMapInfo(id)
        local named = info and ZONE_LEVELS_BY_NAME[info.name]
        if named then return named[1], named[2] end
        -- only climb out of sub-maps (towns, caves) to their zone
        if not info or (Enum.UIMapType and info.mapType <= Enum.UIMapType.Zone) then break end
        id = info.parentMapID
    end
end

local function LevelColor(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    return c or { r = 1, g = 1, b = 1 }
end

local function Hex(c)
    return ("ff%02x%02x%02x"):format((c.r or 1) * 255, (c.g or 1) * 255, (c.b or 1) * 255)
end

local function RangeText(lo, hi)
    local mid = (lo + hi) / 2
    local c = LevelColor(UnitLevel("player") > hi and hi or (UnitLevel("player") < lo and lo or mid))
    return ("|c%s%s|r"):format(Hex(c), lo == hi and tostring(lo) or (lo .. "-" .. hi))
end

-- ---------------------------------------------------------------------------
-- Dungeons: the dungeon finder's list (names, recommended level) and the
-- dungeon entrances the world map shows (zone and position), joined by name.
-- ---------------------------------------------------------------------------
local dungeons          -- list of { name, level, raid }
local entrances         -- [lower-case name] = { mapID, zone, x, y }
local entranceCount = 0

local function LoadDungeons()
    if dungeons then return end
    dungeons = {}
    if type(GetLFGDungeonInfo) ~= "function" then return end
    local seen = {}
    for id = 1, 4000 do
        local ok, name, typeID, _, minLevel, _, recLevel, _, _, _, _, _, _, maxPlayers = pcall(GetLFGDungeonInfo, id)
        -- 0 dungeon (Forever), 1 dungeon, 2 raid; 4 zones and 5 battlegrounds skipped
        if ok and name and (typeID == 0 or typeID == 1 or typeID == 2) and not seen[name] then
            local level = (recLevel and recLevel > 0 and recLevel) or minLevel
            if level and level > 0 then
                seen[name] = true
                dungeons[#dungeons + 1] = {
                    name = name, level = level,
                    raid = typeID == 2 or (type(maxPlayers) == "number" and maxPlayers > 5),
                }
            end
        end
    end
    table.sort(dungeons, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
end

local function EntrancesFor(mapID)
    if not (C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap) then return {} end
    local ok, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, mapID)
    return ok and type(list) == "table" and list or {}
end

local function LoadEntrances()
    if entrances then return end
    entrances = {}
    if not (C_Map.GetMapChildrenInfo and Enum.UIMapType) then return end
    local ok, zones = pcall(C_Map.GetMapChildrenInfo, 947, Enum.UIMapType.Zone, true)
    if not ok or type(zones) ~= "table" then return end
    for _, zone in ipairs(zones) do
        for _, e in ipairs(EntrancesFor(zone.mapID)) do
            if e.name and e.position then
                local key = e.name:lower()
                if not entrances[key] then
                    entrances[key] = { mapID = zone.mapID, zone = zone.name, x = e.position.x * 100, y = e.position.y * 100 }
                    entranceCount = entranceCount + 1
                end
            end
        end
    end
end

local function Coords(x, y) return ("|cffffffff%.0f, %.0f|r"):format(x, y) end

-- ---------------------------------------------------------------------------
-- Tooltip
-- ---------------------------------------------------------------------------
local GOLD = { NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b }
local GREY = { 0.6, 0.6, 0.6 }

local PVP_TEXT = {
    sanctuary = { SANCTUARY_TERRITORY or "Sanctuary", 0.41, 0.8, 0.94 },
    arena = { FREE_FOR_ALL_TERRITORY or "Free-for-all", 1, 0.1, 0.1 },
    combat = { COMBAT_ZONE or "Combat Zone", 1, 0.1, 0.1 },
    contested = { CONTESTED_TERRITORY or "Contested Territory", 1, 0.7, 0 },
}

local function PvPLine()
    -- a global on older clients, C_PvP's on newer ones (Forever)
    local getInfo = (C_PvP and C_PvP.GetZonePVPInfo) or _G.GetZonePVPInfo
    if not getInfo then return end
    local pvpType, _, faction = getInfo()
    if PVP_TEXT[pvpType] then return unpack(PVP_TEXT[pvpType]) end
    if (pvpType == "friendly" or pvpType == "hostile") and faction and FACTION_CONTROLLED_TERRITORY then
        local r, g, b = 0.1, 1, 0.1
        if pvpType == "hostile" then r, g, b = 1, 0.1, 0.1 end
        return FACTION_CONTROLLED_TERRITORY:format(faction), r, g, b
    end
end

local function Section(tip, title)
    tip:AddLine(" ")
    tip:AddLine(title, unpack(GOLD))
end

local function PlayerPosition(mapID)
    if not (mapID and C_Map.GetPlayerMapPosition) then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if pos then
        local x, y = pos:GetXY()
        if x and (x > 0 or y > 0) then return x * 100, y * 100 end
    end
end

local function BuildTooltip(owner)
    local db = DB()
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_LEFT")
    tip:ClearLines()

    local mapID = C_Map.GetBestMapForUnit("player")
    local zone, sub = GetRealZoneText(), GetSubZoneText()
    local pvpText, pr, pg, pb = PvPLine()

    tip:AddLine(GetMinimapZoneText() or zone, pr or 1, pg or 0.82, pb or 0)
    if sub and sub ~= "" and sub ~= zone then tip:AddLine(zone, 1, 1, 1) end
    if pvpText then tip:AddLine(pvpText, pr, pg, pb) end
    tip:AddLine(" ")

    local x, y = PlayerPosition(mapID)
    if x then tip:AddDoubleLine("Coordinates", ("%.1f, %.1f"):format(x, y), 1, 0.82, 0, 1, 1, 1) end
    local home = GetBindLocation and GetBindLocation()
    if home and home ~= "" then tip:AddDoubleLine("Home", home, 1, 0.82, 0, 0.41, 0.8, 0.94) end
    if db.tipLevels and mapID then
        local lo, hi = ZoneLevels(mapID)
        if lo then tip:AddDoubleLine("Zone Levels", RangeText(lo, hi), 1, 0.82, 0, 1, 1, 1) end
    end

    if db.tipZoneDungeons and mapID then
        LoadDungeons()
        local levelOf = {}
        for _, d in ipairs(dungeons) do levelOf[d.name:lower()] = d.level end
        local list = EntrancesFor(mapID)
        if #list > 0 then
            Section(tip, "Dungeons In " .. zone)
            for _, e in ipairs(list) do
                local level = e.name and levelOf[e.name:lower()]
                local c = level and LevelColor(level)
                local right = e.position and Coords(e.position.x * 100, e.position.y * 100) or ""
                if level then right = ("|c%s%d|r  %s"):format(Hex(c), level, right) end
                tip:AddDoubleLine(e.name or "?", right, 1, 1, 1, 1, 1, 1)
            end
        end
    end

    if db.tipLevelDungeons then
        LoadDungeons()
        LoadEntrances()
        local level = UnitLevel("player")
        local shown = 0
        for _, d in ipairs(dungeons) do
            if shown >= db.dungeonCount then break end
            if d.level >= level - 4 then
                if shown == 0 then Section(tip, "Dungeons For Your Level") end
                shown = shown + 1
                local c = LevelColor(d.level)
                local name = d.raid and (d.name .. " |cffff8040(" .. (RAID or "Raid") .. ")|r") or d.name
                local where = entrances[d.name:lower()]
                local right = ("|c%s%d|r"):format(Hex(c), d.level)
                if where then right = ("|cffb0b0b0%s|r %s  %s"):format(where.zone, Coords(where.x, where.y), right) end
                tip:AddDoubleLine(name, right, 1, 1, 1, 1, 1, 1)
            end
        end
    end

    if db.tipProfessions and GetProfessions then
        local first = true
        for _, index in ipairs({ GetProfessions() }) do
            if index then
                local name, icon, rank, maxRank = GetProfessionInfo(index)
                if name then
                    if first then Section(tip, TRADE_SKILLS or "Professions"); first = false end
                    tip:AddDoubleLine(("|T%s:14:14:0:0|t %s"):format(icon or 134400, name),
                        ("%d / %d"):format(rank or 0, maxRank or 0), 1, 1, 1, 1, 1, 1)
                end
            end
        end
    end

    tip:AddLine(" ")
    tip:AddDoubleLine("Click", "World Map", GREY[1], GREY[2], GREY[3], GREY[1], GREY[2], GREY[3])
    if db.rightClickCoords then
        tip:AddDoubleLine("Right-Click", "Coordinates To Chat", GREY[1], GREY[2], GREY[3], GREY[1], GREY[2], GREY[3])
    end
    tip:Show()
end

local function CoordsToChat()
    local mapID = C_Map.GetBestMapForUnit("player")
    local x, y = PlayerPosition(mapID)
    if not x then return end
    local text = ("%s (%.1f, %.1f)"):format(GetMinimapZoneText() or GetRealZoneText() or "", x, y)
    -- globals on older clients, ChatFrameUtil's on newer ones
    local util = _G.ChatFrameUtil
    local getActive = _G.ChatEdit_GetActiveWindow or (util and util.GetActiveWindow)
    local openChat = _G.ChatFrame_OpenChat or (util and util.OpenChat)
    local box = getActive and getActive()
    if box then
        box:Insert(text)
    elseif openChat then
        openChat(text)
    end
end

local tipHooked = false

local function HookTooltip(btn)
    if tipHooked then return end
    tipHooked = true
    -- After the game's own OnEnter (its short zone tooltip): ours replaces it.
    btn:HookScript("OnEnter", function(self)
        local db = DB()
        if db and db.tooltip then addon:SafeCall(BuildTooltip, self) end
    end)
    -- The game's OnClick (world map) takes left clicks only; the right
    -- button reaches OnMouseUp.
    btn:HookScript("OnMouseUp", function(_, mouseButton)
        local db = DB()
        if mouseButton == "RightButton" and db and db.rightClickCoords then addon:SafeCall(CoordsToChat) end
    end)
end

-- ---------------------------------------------------------------------------
function addon:ApplyMinimap()
    local btn = Button()
    if not btn then return end
    CaptureBase()
    HookWidth(btn)
    HookTooltip(btn)
    ApplyWidth()
end

addon:RegisterCommand("location", function()
    LoadDungeons()
    LoadEntrances()
    local btn = Button()
    local mapID = C_Map.GetBestMapForUnit("player")
    addon:Print(("Location bar %s, base width %s, text width %s"):format(
        btn and ("%dx%d"):format(btn:GetWidth(), btn:GetHeight()) or "none",
        tostring(base and base.w), tostring(MinimapZoneText and math.floor(MinimapZoneText:GetWidth()))))
    local lo, hi = ZoneLevels(mapID)
    addon:Print(("Map %s, zone levels %s"):format(tostring(mapID), lo and (lo .. "-" .. hi) or "unknown"))
    addon:Print(("%d dungeons in the dungeon finder, %d entrances on the world map, %d in this zone"):format(
        #dungeons, entranceCount, mapID and #EntrancesFor(mapID) or 0))
end, "List the minimap location bar's size and the dungeon data found (testing)")

-- ---------------------------------------------------------------------------
-- Settings: the Minimap tab
-- ---------------------------------------------------------------------------
local function Option(key)
    return function() return DB()[key] end,
           function(value)
               if type(value) == "boolean" or value == nil then value = value and true or false end
               DB()[key] = value
               addon:SettingsChanged()
           end
end

function addon:BuildMinimapTab(page)
    page:Tab("Minimap", { columns = 1 })
    page:Note("The location bar under (or over) the minimap: the zone name, with the clock in its right end. A click still opens the world map.")
    local get, set

    page:Header("Location Bar")
    get, set = Option("customWidth")
    page:Checkbox({ label = "Custom Width", icon = "Trade_Engineering", get = get, set = set,
        description = "The location bar at the width below. Only the bar changes: the clock, calendar and tracking button stay their size and follow its ends." })
    get, set = Option("width")
    page:Slider({ label = "Width", icon = "INV_Misc_Spyglass_02", min = MIN_WIDTH, max = MAX_WIDTH, step = 1, format = "%d px",
        get = get, set = set,
        description = "The location bar's width in pixels. The game's own is 152. The arrows step 1." })
    get, set = Option("grow")
    page:Dropdown({ label = "Grow From", icon = "Ability_Rogue_Sprint", get = get, set = set,
        description = "Which end of the bar stays put as it gets wider or narrower.",
        values = function() return {
            { key = "center", label = "Both Ends (Centre Stays)" },
            { key = "left", label = "Left (Right End Stays)" },
            { key = "right", label = "Right (Left End Stays)" },
        } end })
    page:Button("Reset Width", function()
        DB().width = addon.defaults.minimap.width
        DB().grow = addon.defaults.minimap.grow
        addon:SettingsChanged()
    end)

    page:Header("Location Tooltip")
    get, set = Option("tooltip")
    page:Checkbox({ label = "Location Tooltip", icon = "INV_Misc_Map_01", get = get, set = set,
        description = "Hovering the location bar shows the zone, your coordinates, your home and the zone's PvP status, with the sections below. Off: the game's own short tooltip." })
    get, set = Option("tipLevels")
    page:Checkbox({ label = "Zone Levels", icon = "Spell_Holy_BorrowedTime", get = get, set = set,
        description = "The zone's level range, coloured for your level. Shown for the zones whose range is known." })
    get, set = Option("tipZoneDungeons")
    page:Checkbox({ label = "Dungeons In This Zone", icon = "INV_Misc_Key_03", get = get, set = set,
        description = "The dungeon entrances the world map shows in this zone, with their level and coordinates." })
    get, set = Option("tipLevelDungeons")
    page:Checkbox({ label = "Dungeons For Your Level", icon = "Ability_Hunter_EagleEye", get = get, set = set,
        description = "The dungeon finder's dungeons from a few levels below yours upwards, with their recommended level, and the zone and coordinates of the entrance where the game has them." })
    get, set = Option("dungeonCount")
    page:Slider({ label = "Dungeons Listed", icon = "INV_Misc_Note_01", min = 1, max = 15, step = 1, format = "%d",
        get = get, set = set, description = "How many dungeons Dungeons For Your Level lists." })
    get, set = Option("tipProfessions")
    page:Checkbox({ label = "Professions", icon = "INV_Misc_Bag_08", get = get, set = set,
        description = "Your professions and their skill." })
    get, set = Option("rightClickCoords")
    page:Checkbox({ label = "Right-Click: Coordinates", icon = "INV_Misc_Spyglass_02", get = get, set = set,
        description = "Right-clicking the location bar puts the zone and your coordinates in the chat box, ready to send." })
end
