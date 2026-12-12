-- TweaksForever.lua  (XpieUI_ForeverCore module)
-- Tweaks Forever's range strip (Interface > Bars and alerts > Range strip),
-- placed and labelled our way. Tweaks Forever itself only turns the strip
-- and its parts on or off; its own saved settings are never changed here.
--
-- The strip: segments (one per attack, each with its icon and its name
-- inside, "Melee" / "Dead zone" / "Auto Shot") and, under them, the band
-- label: one line naming the band the target is in now, in its colour.
--
-- Tweaks Forever internals used (checked against 2.9.31, UI/RangeStrip.lua):
--   the strip is an unnamed frame on UIParent (strata MEDIUM) whose segment
--   textures use the atlas "ui-swingtimerbar-background". It is found by
--   that, once it has segments (its first attackable target).
--   It docks 6px under the lowest shown swing timer (SwingTimerMainHandFrame
--   / SwingTimerRangedFrame) with SetPoint, only when that timer changes;
--   with none shown it sits under the screen centre and sets its width.
--   Every update (5 a second while shown) it sets its scale.
--   The band label is its GameFontNormal font string (anchored to its
--   bottom); segment names are GameFontHighlightSmall, made per segment.
-- So SetPoint, SetWidth and SetScale are hooked: each time Tweaks Forever
-- sets one, ours is put back on top (dock offset, width, scale).

local addonName = ...
local core = XpieUI

local TARGET = "TweaksForever"
local DOCK_GAP = 6                       -- Tweaks Forever's gap under the timer
local SEGMENT_ATLAS = "ui-swingtimerbar-background"

local plugin = core:RegisterPlugin("tweaksforever", {
    module      = addonName,
    title       = "Tweaks Forever",
    description = "Tweaks Forever's range strip: placed under the swing timer where you want it, its size, and its band label above or below with its own offset and font size.",
    addon       = TARGET,
    defaults = {
        stripX      = 0,        -- offset from where Tweaks Forever docks it
        stripY      = 0,
        stripWidth  = 0,        -- 0: the swing timer's width (Tweaks Forever's)
        stripScale  = 100,      -- %, on top of the timer's scale
        labelPos    = "below",  -- "below" | "above" | "hidden"
        labelX      = 0,
        labelY      = 0,
        labelSize   = 12,       -- band label (GameFontNormal's size)
        nameSize    = 10,       -- segment names (GameFontHighlightSmall's size)
    },
})

local strip, label
local dock                  -- the anchor Tweaks Forever last chose
local baseScale = 1         -- the scale Tweaks Forever last set
local applying = false      -- inside our own SetPoint / SetWidth / SetScale

-- ---------------------------------------------------------------------------
-- Finding the strip
-- ---------------------------------------------------------------------------
local function IsStrip(frame)
    if frame:GetName() or frame:GetObjectType() ~= "Frame" or frame:GetFrameStrata() ~= "MEDIUM" then
        return false
    end
    local hasSegment, bandLabel = false, nil
    for _, region in ipairs({ frame:GetRegions() }) do
        local kind = region:GetObjectType()
        if kind == "Texture" and region.GetAtlas and region:GetAtlas() == SEGMENT_ATLAS then
            hasSegment = true
        elseif kind == "FontString" and region:GetFontObject() == GameFontNormal then
            bandLabel = region
        end
    end
    return hasSegment and bandLabel ~= nil, bandLabel
end

local function FindStrip()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        local ok, found, bandLabel = pcall(IsStrip, child)
        if ok and found then return child, bandLabel end
    end
end

-- ---------------------------------------------------------------------------
-- Placing it
-- ---------------------------------------------------------------------------
local function DB() return plugin.db end

local function Place()
    if not (strip and dock) then return end
    local db = DB()
    applying = true
    local x, y = db.stripX or 0, db.stripY or 0
    local width = db.stripWidth or 0
    strip:ClearAllPoints()
    if dock.rel and dock.rel ~= UIParent then
        -- Docked under a swing timer. Width 0 keeps both edges on the timer's.
        if width > 0 then
            strip:SetPoint("TOP", dock.rel, "BOTTOM", x, -DOCK_GAP + y)
            strip:SetWidth(width)
        else
            strip:SetPoint("TOPLEFT", dock.rel, "BOTTOMLEFT", x, -DOCK_GAP + y)
            strip:SetPoint("TOPRIGHT", dock.rel, "BOTTOMRIGHT", x, -DOCK_GAP + y)
        end
    else
        -- No swing timer shown: Tweaks Forever's spot under the screen centre.
        strip:SetPoint(dock.point or "TOP", UIParent, dock.relPoint or "CENTER", (dock.x or 0) + x, (dock.y or 0) + y)
        if width > 0 then strip:SetWidth(width) end
    end
    applying = false
end

local function ApplyScale()
    if not strip then return end
    applying = true
    strip:SetScale(baseScale * (DB().stripScale or 100) / 100)
    applying = false
end

local function PlaceLabel()
    if not label then return end
    local db = DB()
    local x, y = db.labelX or 0, db.labelY or 0
    label:ClearAllPoints()
    if db.labelPos == "above" then
        label:SetPoint("BOTTOMLEFT", strip, "TOPLEFT", x, y)
        label:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT", x, y)
    else
        label:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, y)
        label:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", x, y)
    end
    label:SetAlpha(db.labelPos == "hidden" and 0 or 1)
end

local function SetFontSize(fs, size)
    if not (fs and size) then return end
    local file, current, flags = fs:GetFont()
    if file and math.abs((current or 0) - size) > 0.05 then
        fs:SetFont(file, size, flags or "")
    end
end

-- Segment names are made as segments appear, so this runs on every show.
local function ApplyFonts()
    if not strip then return end
    local db = DB()
    SetFontSize(label, db.labelSize)
    for _, region in ipairs({ strip:GetRegions() }) do
        if region ~= label and region:GetObjectType() == "FontString" then
            SetFontSize(region, db.nameSize)
        end
    end
end

local function ApplyAllParts()
    Place()
    ApplyScale()
    PlaceLabel()
    ApplyFonts()
end

local function Adopt(frame, bandLabel)
    strip, label = frame, bandLabel
    -- Tweaks Forever's current anchor, before ours replaces it.
    local point, rel, relPoint, x, y = strip:GetPoint(1)
    dock = { point = point, rel = rel, relPoint = relPoint, x = x, y = y }
    baseScale = strip:GetScale() or 1

    hooksecurefunc(strip, "SetPoint", function(_, p, r, rp, px, py)
        if applying then return end
        dock = { point = p, rel = r, relPoint = rp, x = px, y = py }
        Place()
    end)
    hooksecurefunc(strip, "SetWidth", function()
        if applying or (DB().stripWidth or 0) <= 0 then return end
        Place()
    end)
    hooksecurefunc(strip, "SetScale", function(_, scale)
        if applying then return end
        baseScale = scale or 1
        ApplyScale()
    end)
    hooksecurefunc(strip, "Show", ApplyFonts)
    ApplyAllParts()
end

local finder = CreateFrame("Frame")
local function TryFind()
    if strip then return end
    local frame, bandLabel = FindStrip()
    if frame then
        Adopt(frame, bandLabel)
        finder:UnregisterAllEvents()
    end
end

-- ---------------------------------------------------------------------------
-- Plugin
-- ---------------------------------------------------------------------------
function plugin:OnLogin()
    -- The strip gets its segments with the first attackable target.
    finder:RegisterEvent("PLAYER_TARGET_CHANGED")
    finder:SetScript("OnEvent", function() C_Timer.After(0.1, TryFind) end)
    TryFind()
end

function plugin:Apply()
    if strip then ApplyAllParts() end
end

function plugin:BuildSettings(page)
    page:Tab("Range Strip")
    page:Note("Tweaks Forever's range strip (its Interface > Bars and alerts > Range strip option must be on). It docks under the swing timer; these move it from there. The strip appears with an attackable target.")

    page:Header("Strip")
    page:Slider({ key = "stripX", label = "X Offset", icon = "Ability_Rogue_Sprint", min = -400, max = 400, step = 1, format = "%d",
        description = "Left or right of where Tweaks Forever docks it under the swing timer." })
    page:Slider({ key = "stripY", label = "Y Offset", icon = "Spell_Magic_FeatherFall", min = -400, max = 400, step = 1, format = "%d",
        description = "Up or down from where Tweaks Forever docks it (6 under the swing timer)." })
    page:Slider({ key = "stripWidth", label = "Width", icon = "Trade_Engineering", min = 0, max = 800, step = 1, format = "%d",
        description = "0: the swing timer's width, as Tweaks Forever sizes it. Otherwise this width, centred under the timer." })
    page:Slider({ key = "stripScale", label = "Scale", icon = "INV_Misc_Spyglass_02", min = 50, max = 200, step = 1, format = "%d%%",
        description = "On top of the swing timer's own scale, which the strip follows." })

    page:Header("Band Label")
    page:Note("The band label is the one coloured line naming the band your target is in now (\"Dead zone\", \"Auto Shot\"). Segment names are the small names inside each segment. Tweaks Forever's Show band label and Show segment names options turn them on.")
    page:Dropdown({ key = "labelPos", label = "Position", icon = "INV_Misc_Note_01",
        description = "Below the segments (Tweaks Forever's place), above them, or hidden.",
        values = function()
            return { { key = "below", label = "Below" }, { key = "above", label = "Above" }, { key = "hidden", label = "Hidden" } }
        end })
    page:Slider({ key = "labelX", label = "Label X Offset", icon = "Ability_Rogue_Sprint", min = -200, max = 200, step = 1, format = "%d",
        description = "Moves the band label left or right from its position." })
    page:Slider({ key = "labelY", label = "Label Y Offset", icon = "Spell_Magic_FeatherFall", min = -200, max = 200, step = 1, format = "%d",
        description = "Moves the band label up or down from its position." })
    page:Slider({ key = "labelSize", label = "Label Font Size", icon = "INV_Misc_Book_09", min = 6, max = 32, step = 1, format = "%d",
        description = "The band label's size (the game's is 12)." })
    page:Slider({ key = "nameSize", label = "Segment Name Size", icon = "INV_Misc_Book_11", min = 6, max = 24, step = 1, format = "%d",
        description = "The names inside each segment (the game's is 10)." })
    page:Button("Reset Range Strip", function()
        local db = plugin.db
        for key, value in pairs({ stripX = 0, stripY = 0, stripWidth = 0, stripScale = 100,
            labelPos = "below", labelX = 0, labelY = 0, labelSize = 12, nameSize = 10 }) do
            db[key] = value
        end
        core:SettingsChanged()
    end)
end

core:RegisterCommand("rangestrip", function()
    if not strip then TryFind() end
    if not strip then
        core:Print("Range strip: not found yet (it appears with an attackable target; Tweaks Forever's Range strip option must be on).")
        return
    end
    local _, rel = strip:GetPoint(1)
    core:Print(("Range strip: found, %s, docked to %s, width %d, scale %.2f, label %s.")
        :format(strip:IsShown() and "shown" or "hidden", rel and (rel:GetName() or "a frame") or "nothing",
        strip:GetWidth() or 0, strip:GetScale() or 1, DB().labelPos))
end, "Check the Forever Addons module can see Tweaks Forever's range strip (testing)")
