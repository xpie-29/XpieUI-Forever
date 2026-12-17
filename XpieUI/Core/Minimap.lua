-- Minimap.lua  (XpieUI)
-- The Minimap tab on the General page: the location bar of the game's own
-- minimap header (MinimapCluster.ZoneTextButton, the zone name).
--   Width        the location bar wider or narrower, nothing else in the
--                header resized. The clock sits inside its right end, the
--                calendar on that end and the tracking magnifier on the left
--                one, so they follow it. Grow From picks the end that stays
--                put. The bar's art (StateTexture) fills the button.
--   Tooltip      hovering it lists the zone, coordinates, home, PvP status,
--                zone levels, gathering skill, dungeons in the zone and for
--                your level (zone, entrance coordinates, level range),
--                professions. Centred above the header (tracking button to
--                calendar) and at least as wide.
--   Right-click  your coordinates into the chat box (not sent).
-- A left-click still opens the world map (the game's own OnClick). Our own
-- code; the zone and dungeon tables are WoW Forever phase 1 figures (the
-- game has no zone levels or dungeon entrances on Forever).

local _, addon = ...

addon.defaults.minimap = {
    customWidth = false,
    width = 152,
    grow = "center",        -- center | left (right end stays) | right (left end stays)
    tooltip = true,
    tipLevels = true,
    tipGathering = true,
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
-- Zones (the game's C_Map.GetMapLevels returns 0 on Forever): level range
-- and gathering skill per zone, WoW Forever phase 1. herb/mine/skin: the
-- skill range of the zone's nodes and beasts; fish: the skill at which no
-- fish get away. Text as shown; its first number (or a-b) colours it
-- against your own skill.
-- ---------------------------------------------------------------------------
local ZONES = {
    -- WoW Forever's own
    [2521] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Zephras Isle
    [2548] = { 35, 45, herb = "160-235", mine = "125-230", skin = "175-225", fish = "225" },             -- Riverglades
    [2652] = { 41, 45, herb = "185-250", mine = "175-245", skin = "205-225", fish = "225-300" },         -- Shen'dralas
    [2482] = { 55, 60, herb = "270-300", mine = "245-300", skin = "275-300", fish = "330-425 (lures, gear)" }, -- Mount Hyjal
    -- Eastern Kingdoms
    [1426] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Dun Morogh
    [1429] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Elwynn Forest
    [1420] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Tirisfal Glades
    [1432] = { 10, 20, herb = "15-115", mine = "1-125", skin = "50-100", fish = "75" },                 -- Loch Modan
    [1421] = { 10, 20, herb = "15-115", mine = "1-125", skin = "50-100", fish = "75" },                 -- Silverpine Forest
    [1436] = { 10, 20, herb = "15-115", mine = "1-125", skin = "50-100", fish = "75" },                 -- Westfall
    [1433] = { 15, 25, herb = "50-125", mine = "65-125", skin = "75-125", fish = "75" },                -- Redridge Mountains
    [1431] = { 18, 30, herb = "70-160", mine = "65-155", skin = "90-150", fish = "150" },               -- Duskwood
    [1437] = { 20, 30, herb = "70-170", mine = "65-170", skin = "100-150", fish = "150" },              -- Wetlands
    [1424] = { 20, 30, herb = "70-170", mine = "65-170", skin = "100-150", fish = "150" },              -- Hillsbrad Foothills
    [1416] = { 30, 40, herb = "115-205", mine = "125-230", skin = "150-200", fish = "225" },            -- Alterac Mountains
    [1417] = { 30, 40, herb = "115-205", mine = "125-230", skin = "150-200", fish = "225" },            -- Arathi Highlands
    [1434] = { 30, 45, herb = "85-235", mine = "65-230", skin = "150-225", fish = "225 (300 coast)" },  -- Stranglethorn Vale
    [1418] = { 35, 45, herb = "160-235", mine = "125-245", skin = "175-225", fish = "No water" },       -- Badlands
    [1435] = { 35, 45, herb = "160-235", mine = "125-230", skin = "175-225", fish = "225" },            -- Swamp of Sorrows
    [1425] = { 40, 50, herb = "185-270", mine = "175-275", skin = "200-250", fish = "300" },            -- The Hinterlands
    [1427] = { 43, 50, herb = "205-250", mine = "175-275 (Dark Iron 230)", skin = "215-250", fish = "No water" }, -- Searing Gorge
    [1419] = { 45, 55, herb = "220-285", mine = "175-275", skin = "225-275", fish = "No water" },       -- Blasted Lands
    [1428] = { 50, 58, herb = "230-300", mine = "175-300 (Dark Iron 230)", skin = "250-290", fish = "330" }, -- Burning Steppes
    [1422] = { 51, 58, herb = "220-300", mine = "245-300", skin = "255-290", fish = "300" },            -- Western Plaguelands
    [1423] = { 53, 60, herb = "220-300", mine = "245-300", skin = "265-300", fish = "330-425" },        -- Eastern Plaguelands
    [1430] = { 55, 60, herb = "None", mine = "None", skin = "275-300", fish = "330" },                  -- Deadwind Pass
    -- Kalimdor
    [1411] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Durotar
    [1412] = { 1, 12, herb = "1-70", mine = "1-65", skin = "1-60", fish = "25" },                       -- Mulgore
    [1438] = { 1, 12, herb = "1-70", mine = "No nodes", skin = "1-60", fish = "25" },                   -- Teldrassil
    [1439] = { 10, 20, herb = "15-115", mine = "1-125", skin = "50-100", fish = "75" },                 -- Darkshore
    [1413] = { 10, 25, herb = "15-125", mine = "1-125", skin = "50-125", fish = "75 (150 coast)" },     -- The Barrens
    [1442] = { 15, 27, herb = "50-150", mine = "65-170", skin = "75-135", fish = "150" },               -- Stonetalon Mountains
    [1440] = { 18, 30, herb = "70-160", mine = "65-155", skin = "90-150", fish = "150" },               -- Ashenvale
    [1441] = { 25, 35, herb = "100-185", mine = "65-175", skin = "125-175", fish = "225" },             -- Thousand Needles
    [1443] = { 30, 40, herb = "115-220", mine = "125-230", skin = "150-200", fish = "225" },            -- Desolace
    [1445] = { 35, 45, herb = "150-235", mine = "125-230", skin = "175-225", fish = "225" },            -- Dustwallow Marsh
    [1444] = { 40, 50, herb = "185-270", mine = "175-275", skin = "200-250", fish = "300" },            -- Feralas
    [1446] = { 40, 50, herb = "205-250", mine = "175-275", skin = "200-250", fish = "300" },            -- Tanaris
    [1447] = { 45, 55, herb = "210-285", mine = "175-300", skin = "225-275", fish = "300 (425 Bay of Storms)" }, -- Azshara
    [1448] = { 48, 55, herb = "230-290", mine = "175-300", skin = "240-275", fish = "300" },            -- Felwood
    [1449] = { 48, 55, herb = "235-290", mine = "245-300", skin = "240-275", fish = "300" },            -- Un'Goro Crater
    [1450] = { 50, 60, herb = "235-290", mine = "No nodes", skin = "250-300", fish = "300" },           -- Moonglade
    [1452] = { 53, 60, herb = "250-300", mine = "245-300", skin = "265-300", fish = "330" },            -- Winterspring
    [1451] = { 55, 60, herb = "260-300", mine = "245-300", skin = "275-300", fish = "No water" },       -- Silithus
}

-- Forever's zones by name too, in case a client gives one another map ID.
local ZONES_BY_NAME = {
    ["Zephras Isle"] = ZONES[2521], ["Riverglades"] = ZONES[2548],
    ["Shen'dralas"] = ZONES[2652], ["Mount Hyjal"] = ZONES[2482], ["Hyjal"] = ZONES[2482],
}

-- The zone's entry, climbing out of towns and caves to their zone.
local function ZoneData(mapID)
    local id, guard = mapID, 0
    while id and id ~= 0 and guard < 6 do
        guard = guard + 1
        if ZONES[id] then return ZONES[id] end
        local info = C_Map.GetMapInfo(id)
        local named = info and ZONES_BY_NAME[info.name]
        if named then return named end
        if not info or (Enum.UIMapType and info.mapType <= Enum.UIMapType.Zone) then break end
        id = info.parentMapID
    end
end

local function ZoneLevels(mapID)
    if C_Map.GetMapLevels and mapID then
        local ok, lo, hi = pcall(C_Map.GetMapLevels, mapID)
        if ok and lo and hi and lo > 0 and hi > 0 then return lo, hi end
    end
    local z = ZoneData(mapID)
    if z then return z[1], z[2] end
end

local function LevelColor(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    return c or { r = 1, g = 1, b = 1 }
end

local function Hex(c)
    return ("ff%02x%02x%02x"):format((c.r or 1) * 255, (c.g or 1) * 255, (c.b or 1) * 255)
end

-- Coloured like quest levels: the range's low end above you, its high end
-- below you, your own level inside it.
local function RangeText(lo, hi)
    local level = UnitLevel("player")
    local c = LevelColor(level < lo and lo or (level > hi and hi or level))
    return ("|c%s%s|r"):format(Hex(c), lo == hi and tostring(lo) or (lo .. "-" .. hi))
end

-- ---------------------------------------------------------------------------
-- Dungeons and raids (WoW Forever, phase 1): level range and entrance. The
-- game has no dungeon entrances on Forever (GetDungeonEntrancesForMap
-- returns none), so they're listed here. at = { uiMapID, x, y }, the first
-- the main entrance; others (another side of a mountain) also count for
-- Dungeons In This Zone.
-- ---------------------------------------------------------------------------
local DUNGEONS = {
    -- WoW Forever's own
    { name = "Hall of Thanes", lo = 13, hi = 18, at = { { 1455, 43.5, 52.0 } } },
    { name = "Ruins of Lordaeron", lo = 15, hi = 20, at = { { 1458, 72.5, 11.4 } } },
    { name = "Excavation Site: Wetlands", lo = 24, hi = 29, at = { { 1437, 48.1, 56.5 } } },
    { name = "City of Dalaran", lo = 28, hi = 33, at = { { 1421, 69.3, 45.6 } } },
    { name = "The Drowned City", lo = 35, hi = 40, at = { { 1434, 21.0, 28.0 } } },
    { name = "Krol'dok Stronghold", lo = 40, hi = 45, at = { { 2548, 37.5, 37.5 } } },
    { name = "Alcaz Prison", lo = 48, hi = 53, at = { { 1445, 75.3, 14.1 } } },
    { name = "Blackmaw Hold", lo = 55, hi = 60, at = { { 1447, 38.7, 33.4 }, { 1452, 66.6, 84.4 } } },
    { name = "The Shaper's Terrace", lo = 58, hi = 60, at = { { 1449, 48.1, 6.1 } } },
    -- classic
    { name = "Ragefire Chasm", lo = 13, hi = 18, at = { { 1454, 52.0, 49.0 } } },
    { name = "Wailing Caverns", lo = 17, hi = 24, at = { { 1413, 46.0, 36.0 } } },
    { name = "The Deadmines", lo = 17, hi = 26, at = { { 1436, 42.4, 70.4 } } },
    { name = "Shadowfang Keep", lo = 22, hi = 30, at = { { 1421, 42.6, 66.6 } } },
    { name = "Blackfathom Deeps", lo = 24, hi = 32, at = { { 1440, 13.4, 12.8 } } },
    { name = "The Stockade", lo = 24, hi = 32, at = { { 1453, 41.0, 57.0 } } },
    { name = "Gnomeregan", lo = 29, hi = 38, at = { { 1426, 31.6, 36.9 } } },
    { name = "Razorfen Kraul", lo = 29, hi = 38, at = { { 1413, 42.6, 88.5 } } },
    { name = "Scarlet Monastery", lo = 30, hi = 46, at = { { 1420, 82.3, 33.4 } } },
    { name = "Razorfen Downs", lo = 37, hi = 46, at = { { 1413, 50.0, 92.0 } } },
    { name = "Uldaman", lo = 41, hi = 51, at = { { 1418, 42.6, 10.8 }, { 1418, 65.0, 43.0 } } },
    { name = "Zul'Farrak", lo = 44, hi = 54, at = { { 1446, 39.5, 21.3 } } },
    { name = "Maraudon", lo = 46, hi = 55, at = { { 1443, 29.0, 62.0 } } },
    { name = "Sunken Temple", lo = 50, hi = 60, at = { { 1435, 69.6, 53.2 } } },
    { name = "Blackrock Depths", lo = 52, hi = 60, at = { { 1427, 35.2, 84.2 }, { 1428, 29.0, 38.0 } } },
    { name = "Dire Maul", lo = 54, hi = 60, at = { { 1444, 58.9, 41.5 } } },
    { name = "Lower Blackrock Spire", lo = 55, hi = 60, at = { { 1427, 35.2, 84.2 }, { 1428, 29.0, 38.0 } } },
    { name = "Scholomance", lo = 58, hi = 60, at = { { 1422, 69.8, 76.0 } } },
    { name = "Stratholme", lo = 58, hi = 60, at = { { 1423, 30.9, 15.2 }, { 1423, 48.3, 21.8 } } },
    { name = "Upper Blackrock Spire", lo = 59, hi = 60, at = { { 1427, 35.2, 84.2 }, { 1428, 29.0, 38.0 } } },
    -- raids
    { name = "Barrow Deeps", lo = 60, hi = 60, raid = true, at = { { 2482, 70.0, 62.0 }, { 1452, 52.8, 40.4 } } },
    { name = "Hyjal Summit", lo = 60, hi = 60, raid = true, at = { { 2482, 89.0, 32.0 } } },
    { name = "Onyxia's Lair", lo = 60, hi = 60, raid = true, at = { { 1445, 56.0, 71.0 } } },
}
table.sort(DUNGEONS, function(a, b)
    if a.lo ~= b.lo then return a.lo < b.lo end
    return a.name < b.name
end)

local zoneNames = {}
local function ZoneName(mapID)
    if zoneNames[mapID] == nil then
        local info = C_Map.GetMapInfo(mapID)
        zoneNames[mapID] = info and info.name or false
    end
    return zoneNames[mapID] or "?"
end

-- The zone map you're in (climbing out of towns and caves).
local function ZoneMapOf(mapID)
    local id, guard = mapID, 0
    while id and id ~= 0 and guard < 6 do
        guard = guard + 1
        local info = C_Map.GetMapInfo(id)
        if not info then return mapID end
        if not Enum.UIMapType or info.mapType <= Enum.UIMapType.Zone then return id end
        id = info.parentMapID
    end
    return mapID
end

local function Coords(x, y) return ("|cffffffff(%.1f, %.1f)|r"):format(x, y) end

-- ---------------------------------------------------------------------------
-- Tables in the tooltip: a tooltip line has only a left and a right text, so
-- each row is a blank line with our own font strings laid over it in
-- columns. Every column but the last is left-justified and as wide as its
-- widest cell; the last is right-justified on the tooltip's right edge.
-- ---------------------------------------------------------------------------
local GAP = 12
local cells, cellsUsed = {}, 0
local measure
local cellsHooked = false

local function HideCells()
    for i = 1, #cells do cells[i]:Hide() end
    cellsUsed = 0
end

local function Cell(tip, font)
    cellsUsed = cellsUsed + 1
    local fs = cells[cellsUsed]
    if not fs then
        fs = tip:CreateFontString(nil, "ARTWORK")
        cells[cellsUsed] = fs
    end
    fs:SetFontObject(font)
    fs:SetTextColor(1, 1, 1)
    fs:ClearAllPoints()
    fs:Show()
    return fs
end

local function TextWidth(tip, font, text)
    if not measure then
        measure = tip:CreateFontString(nil, "ARTWORK")
        measure:Hide()
    end
    measure:SetFontObject(font)
    measure:SetText(text)
    return measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth() or measure:GetStringWidth()
end

-- rows: { { text, text, ... } }, fonts: one font object per column; a column
-- that's nil in every row is left out. Returns the table's width.
local function AddTable(tip, rows, fonts)
    if not cellsHooked then
        cellsHooked = true
        tip:HookScript("OnHide", HideCells)
    end
    local ncol = #fonts
    local used, widths = {}, {}
    for c = 1, ncol do
        widths[c] = 0
        for _, row in ipairs(rows) do
            if row[c] then
                used[c] = true
                widths[c] = math.max(widths[c], TextWidth(tip, fonts[c], row[c]))
            end
        end
    end
    local last = ncol
    while last > 1 and not used[last] do last = last - 1 end
    local total = widths[last]
    for c = 1, last - 1 do
        if used[c] then total = total + widths[c] + GAP end
    end
    for _, row in ipairs(rows) do
        tip:AddDoubleLine(" ", " ")
        local n = tip:NumLines()
        local left, right = _G["GameTooltipTextLeft" .. n], _G["GameTooltipTextRight" .. n]
        local x = 0
        for c = 1, last - 1 do
            if used[c] then
                if row[c] then
                    local fs = Cell(tip, fonts[c])
                    fs:SetJustifyH("LEFT")
                    fs:SetText(row[c])
                    fs:SetPoint("LEFT", left, "LEFT", x, 0)
                end
                x = x + widths[c] + GAP
            end
        end
        if row[last] then
            local fs = Cell(tip, fonts[last])
            fs:SetJustifyH("RIGHT")
            fs:SetText(row[last])
            fs:SetPoint("RIGHT", right, "RIGHT", 0, 0)
        end
    end
    return total
end

local function DungeonName(d)
    return d.raid and (d.name .. " |cffff8040(" .. (RAID or "Raid") .. ")|r") or d.name
end

-- ---------------------------------------------------------------------------
-- Professions: GetProfessions where the client has it, else the skill lines
-- under the Professions and Secondary Skills headers (classic-style).
-- ---------------------------------------------------------------------------
local function Professions()
    local list = {}
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local name, icon, rank, maxRank = GetProfessionInfo(index)
            if name then list[#list + 1] = { name = name, icon = icon, rank = rank, max = maxRank } end
        end
    end
    if #list == 0 and GetNumSkillLines and GetSkillLineInfo then
        local wanted = { [TRADE_SKILLS or "Professions"] = true, [SECONDARY_SKILLS or "Secondary Skills"] = true }
        local inside = false
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
            if isHeader then
                inside = wanted[name] or false
            elseif inside and name then
                list[#list + 1] = { name = name, rank = rank, max = maxRank }
            end
        end
    end
    return list
end

local GATHERING = {
    { key = "herb", label = "Herbalism" },
    { key = "mine", label = "Mining" },
    { key = "skin", label = "Skinning" },
    { key = "fish", label = "Fishing" },
}

-- A zone's skill text coloured against yours: red below its low end,
-- yellow inside its range (or below a fishing figure: fish get away),
-- green at or above its top. White without the skill, grey without a
-- number ("No water").
local function SkillText(text, skill)
    local lo, hi = text:match("^(%d+)%-(%d+)")
    lo = tonumber(lo or text:match("^(%d+)"))
    hi = tonumber(hi) or lo
    local colour = "ffffffff"
    if not lo then colour = "ff808080"
    elseif skill then
        if skill >= hi then colour = "ff40ff40"
        elseif skill >= lo or lo == hi then colour = "ffffd200"
        else colour = "ffff4040" end
    end
    return ("|c%s%s|r"):format(colour, text)
end

-- Lines other files add under Zone Levels: fn(tip, mapID) (the Fishing
-- module's fishing skill).
addon.locationLines = addon.locationLines or {}
function addon:AddLocationLine(fn) self.locationLines[#self.locationLines + 1] = fn end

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

-- The header: the tracking button, the location bar and the calendar.
local function HeaderSpan(btn)
    local left = btn:GetLeft()
    local right = btn:GetRight()
    local tracking = MinimapCluster.Tracking
    if tracking and tracking:IsShown() and tracking:GetLeft() then left = math.min(left, tracking:GetLeft()) end
    local cal = _G.GameTimeFrame
    if cal and cal:IsShown() and cal:GetRight() and cal:GetParent() == btn:GetParent() then
        right = math.max(right, cal:GetRight())
    end
    return left, right
end

local tipSized = false

-- Centred above the header, at least as wide as it and as the widest table.
local function PlaceTooltip(tip, btn, contentMin)
    local left, right = HeaderSpan(btn)
    if not (left and right) then return end
    local ratio = btn:GetEffectiveScale() / tip:GetEffectiveScale()
    local centre = (btn:GetLeft() + btn:GetRight()) / 2
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOM", btn, "TOP", ((left + right) / 2 - centre) * ratio, 4)
    local want = (right - left) * ratio
    if tip.SetMinimumWidth then
        -- the minimum is the text area's; grow it by what the frame lacks
        local m = contentMin or 0
        tip:SetMinimumWidth(m)
        tip:Show()
        for _ = 1, 2 do
            local lack = want - tip:GetWidth()
            if lack <= 0.5 then break end
            m = math.max(m, tip:GetWidth() - 20) + lack
            tip:SetMinimumWidth(m)
            tip:Show()
        end
        tipSized = true
    end
end

local function BuildTooltip(owner)
    local db = DB()
    local tip = GameTooltip
    HideCells()
    tip:SetOwner(owner, "ANCHOR_NONE")
    tip:ClearLines()

    local mapID = C_Map.GetBestMapForUnit("player")
    local zoneMap = mapID and ZoneMapOf(mapID)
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
    for _, fn in ipairs(addon.locationLines) do addon:SafeCall(fn, tip, zoneMap or mapID) end

    local zoneData = db.tipGathering and mapID and ZoneData(mapID)
    if zoneData then
        local skills = {}
        for _, p in ipairs(Professions()) do skills[p.name] = p.rank end
        Section(tip, "Gathering")
        for _, g in ipairs(GATHERING) do
            local text = zoneData[g.key]
            if text then tip:AddDoubleLine(g.label, SkillText(text, skills[g.label]), 1, 1, 1, 1, 1, 1) end
        end
    end

    -- name | zone | coordinates (small) | level range (right edge)
    local fonts = { GameTooltipText, GameTooltipText, GameTooltipTextSmall or GameTooltipText, GameTooltipText }
    local tableWidth = 0

    if db.tipZoneDungeons and zoneMap then
        local rows = {}
        for _, d in ipairs(DUNGEONS) do
            for _, at in ipairs(d.at) do
                if at[1] == zoneMap then
                    rows[#rows + 1] = { DungeonName(d), nil, Coords(at[2], at[3]), RangeText(d.lo, d.hi) }
                    break
                end
            end
        end
        if #rows > 0 then
            Section(tip, "Dungeons In " .. ZoneName(zoneMap))
            tableWidth = math.max(tableWidth, AddTable(tip, rows, fonts))
        end
    end

    if db.tipLevelDungeons then
        local level = UnitLevel("player")
        local rows = {}
        for _, d in ipairs(DUNGEONS) do
            if #rows >= db.dungeonCount then break end
            if d.hi >= level then
                local at = d.at[1]
                rows[#rows + 1] = { DungeonName(d), "|cffb0b0b0" .. ZoneName(at[1]) .. "|r",
                    Coords(at[2], at[3]), RangeText(d.lo, d.hi) }
            end
        end
        if #rows > 0 then
            Section(tip, "Dungeons For Your Level")
            tableWidth = math.max(tableWidth, AddTable(tip, rows, fonts))
        end
    end

    if db.tipProfessions then
        local list = Professions()
        if #list > 0 then Section(tip, TRADE_SKILLS or "Professions") end
        for _, p in ipairs(list) do
            local name = p.icon and ("|T%s:14:14:0:0|t %s"):format(p.icon, p.name) or p.name
            tip:AddDoubleLine(name, ("%d / %d"):format(p.rank or 0, p.max or 0), 1, 1, 1, 1, 1, 1)
        end
    end

    tip:AddLine(" ")
    tip:AddDoubleLine("Click", "World Map", GREY[1], GREY[2], GREY[3], GREY[1], GREY[2], GREY[3])
    if db.rightClickCoords then
        tip:AddDoubleLine("Right-Click", "Coordinates To Chat", GREY[1], GREY[2], GREY[3], GREY[1], GREY[2], GREY[3])
    end
    tip:Show()
    PlaceTooltip(tip, owner, tableWidth)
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
    -- GameTooltip is everyone's: give its minimum width back.
    btn:HookScript("OnLeave", function()
        HideCells()
        if tipSized and GameTooltip.SetMinimumWidth then
            GameTooltip:SetMinimumWidth(0)
            tipSized = false
        end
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
    local btn = Button()
    local mapID = C_Map.GetBestMapForUnit("player")
    addon:Print(("Location bar %s, base width %s, text width %s"):format(
        btn and ("%dx%d"):format(btn:GetWidth(), btn:GetHeight()) or "none",
        tostring(base and base.w), tostring(MinimapZoneText and math.floor(MinimapZoneText:GetWidth()))))
    local lo, hi = ZoneLevels(mapID)
    addon:Print(("Map %s (zone map %s), zone levels %s, gathering data %s"):format(tostring(mapID),
        tostring(mapID and ZoneMapOf(mapID)), lo and (lo .. "-" .. hi) or "unknown", ZoneData(mapID) and "yes" or "no"))
    local profs = {}
    for _, p in ipairs(Professions()) do profs[#profs + 1] = ("%s %s/%s"):format(p.name, tostring(p.rank), tostring(p.max)) end
    addon:Print(("Professions (%s): %s"):format(
        (GetProfessions and select("#", GetProfessions()) > 0) and "GetProfessions" or (GetNumSkillLines and "skill lines" or "none"),
        #profs > 0 and table.concat(profs, ", ") or "none found"))
    if btn and btn:GetLeft() then
        local l, r = HeaderSpan(btn)
        addon:Print(("Header %d px wide, tooltip scale %.2f vs header %.2f"):format(r - l,
            GameTooltip:GetEffectiveScale(), btn:GetEffectiveScale()))
    end
end, "List the minimap location bar, zone data and professions found (testing)")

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
    get, set = Option("tipGathering")
    page:Checkbox({ label = "Gathering", icon = "Trade_Fishing", get = get, set = set,
        description = "The zone's Herbalism, Mining and Skinning skill range and the Fishing skill at which no fish get away. With the profession: red is below the zone, yellow inside it (or fish getting away), green all of it." })
    get, set = Option("tipZoneDungeons")
    page:Checkbox({ label = "Dungeons In This Zone", icon = "INV_Misc_Key_03", get = get, set = set,
        description = "The dungeons and raids whose entrance is in this zone, with its coordinates and their level range." })
    get, set = Option("tipLevelDungeons")
    page:Checkbox({ label = "Dungeons For Your Level", icon = "Ability_Hunter_EagleEye", get = get, set = set,
        description = "The next dungeons and raids you haven't outlevelled, lowest first, with their level range, and the zone and coordinates of the entrance." })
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
