-- ArtPanels.lua  (XpieUI)
-- The panel tool: named, free-standing art panels you place yourself, built
-- only from Blizzard's own art (for example the action bar frame behind a
-- swing timer). They don't anchor or snap to anything; module panels that
-- follow another addon's window are AddonPanels.lua's job.
--
-- Saved in XpieUIDB.artPanels:
--   list      { panel, ... } in creation order
--   selected  index of the panel the settings page edits
-- A panel:
--   name      shown in the settings and on its mover
--   look      "actionbar" | "tooltip" | "dialog" | "tracker" | "window"
--   x, y      offset of its centre from the screen's centre (UI units, whole numbers)
--   width, height
--   opacity   0-100
--   strata    "BACKGROUND" | "LOW" | "MEDIUM" | "HIGH"
--   level     frame level inside its strata
--   shown     false hides it (it still gets a mover while unlocked)
--
-- Moving: "Unlock Panels" (or /xui panels) puts a blue mover over every
-- panel. Drag it to move, drag its corner grip to resize, click it to pick
-- it in the settings. The X, Y, Width and Height sliders step 1 at a time.

local _, addon = ...

local ACTIONBAR_ATLAS = "UI-HUD-ActionBar-Frame"         -- bar 1's frame (as XpieuiTweaks.lua uses it)
local TRACKER_LAYOUT  = "UniqueCornersLayout"
local TRACKER_KIT     = "common-opacity-background"
local TOOLTIP_LAYOUT  = "TooltipDefaultDarkLayout"

addon.ART_PANEL_LOOKS = {
    { key = "actionbar", label = "Action Bar" },
    { key = "tooltip",   label = "Tooltip" },
    { key = "dialog",    label = "Dialog" },
    { key = "tracker",   label = "Quest Tracker" },
    { key = "window",    label = "Window" },
}

addon.ART_PANEL_STRATA = {
    { key = "BACKGROUND", label = "Background" },
    { key = "LOW",        label = "Low" },
    { key = "MEDIUM",     label = "Medium" },
    { key = "HIGH",       label = "High" },
}

local NEW_PANEL = {
    look = "actionbar", x = 0, y = 0, width = 300, height = 40,
    opacity = 100, strata = "BACKGROUND", level = 1, shown = true,
}

addon.defaults.artPanels = { list = {} }

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function DB() return XpieUIDB.artPanels end
local function List() return DB().list end

function addon:GetSelectedArtPanel()
    local db = XpieUIDB and DB()
    return db and db.selected and db.list[db.selected] or nil
end

-- ---------------------------------------------------------------------------
-- Bodies: one frame per look, built the first time a panel uses that look.
-- Each fills the panel and never takes the mouse.
-- ---------------------------------------------------------------------------
local function NineSlice(parent, layout, kit)
    local ok, f = pcall(CreateFrame, "Frame", nil, parent, "NineSlicePanelTemplate")
    if not (ok and f and NineSliceUtil) then return nil end
    if not pcall(NineSliceUtil.ApplyLayoutByName, f, layout, kit) then f:Hide(); return nil end
    return f
end

local BUILDERS = {}

function BUILDERS.actionbar(parent)
    if not HasAtlas(ACTIONBAR_ATLAS) then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local tex = f:CreateTexture(nil, "BACKGROUND")
    tex:SetAtlas(ACTIONBAR_ATLAS)
    tex:SetAllPoints()
    return f
end

function BUILDERS.tooltip(parent)
    local f = NineSlice(parent, TOOLTIP_LAYOUT)
    if not f then return nil end
    local c = TOOLTIP_DEFAULT_BACKGROUND_COLOR
    if c then f:SetCenterColor(c:GetRGB()) else f:SetCenterColor(0.09, 0.09, 0.19) end
    local b = TOOLTIP_DEFAULT_COLOR
    if b then f:SetBorderColor(b:GetRGB()) else f:SetBorderColor(1, 1, 1) end
    return f
end

function BUILDERS.tracker(parent)
    if not HasAtlas(TRACKER_KIT .. "-NineSlice-Center") then return nil end
    return NineSlice(parent, TRACKER_LAYOUT, TRACKER_KIT)
end

function BUILDERS.dialog(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    return f
end

function BUILDERS.window(parent)
    local f = CreateFrame("Frame", nil, parent)
    addon.Kit.Frame(f)       -- the world map's metal frame over the rock background
    return f
end

local function NoMouse(f)
    f:EnableMouse(false)
    for _, child in ipairs({ f:GetChildren() }) do NoMouse(child) end
end

-- One of the looks above (ART_PANEL_LOOKS keys) as a body filling `parent`,
-- for modules that put this art behind another addon's frame. nil when this
-- game hasn't got the look's art.
function addon:CreateArtBody(look, parent)
    local builder = BUILDERS[look]
    if not builder then return nil end
    local ok, body = pcall(builder, parent)
    if not (ok and body) then return nil end
    body:SetAllPoints()
    NoMouse(body)
    return body
end

-- Children keep their place above the body when the level changes.
local function SetLevelDeep(f, level)
    f:SetFrameLevel(level)
    for _, child in ipairs({ f:GetChildren() }) do SetLevelDeep(child, level + 1) end
end

-- ---------------------------------------------------------------------------
-- Panel frames (a pool, reused by list position)
-- ---------------------------------------------------------------------------
local frames = {}
local settingsPage     -- the Panels page (BuildArtPanelsPage)

-- A Name typed but not yet saved belongs to the panel it was typed for: save
-- it (its focus-lost handler) before the selection changes.
local function SaveTyping()
    if settingsPage then settingsPage:ReleaseTextFocus() end
end
local unlocked = false
local warned = {}

local function Round(v) return math.floor(v + 0.5) end

-- Where a panel is now, as saved values: its centre against the screen's.
local function SaveGeometry(holder, panel)
    local cx, cy = holder:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and ux) then return end
    panel.x, panel.y = Round(cx - ux), Round(cy - uy)
    panel.width, panel.height = Round(holder:GetWidth()), Round(holder:GetHeight())
end

local function Place(holder, panel)
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", panel.x or 0, panel.y or 0)
    holder:SetSize(math.max(8, panel.width or 100), math.max(8, panel.height or 40))
end

-- StartMoving / StartSizing track the cursor from the frame's top-left; a
-- CENTER anchor would make a corner drag grow both sides at once. Re-anchor
-- to the same spot by its top-left first (Place puts it back on CENTER after).
local function AnchorTopLeft(holder)
    local left, top = holder:GetLeft(), holder:GetTop()
    if not (left and top) then return end
    local w, h = holder:GetSize()
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    holder:SetSize(w, h)
end

local function SelectIndex(index)
    SaveTyping()
    DB().selected = index
    addon:ApplyArtPanels()
    addon:RefreshSettings()
end

local MOVER_LEVEL = 200          -- above any panel's level (0-50) and its art's children

local function CreateMover(holder)
    local mover = CreateFrame("Button", nil, UIParent)
    mover:SetAllPoints(holder)
    mover:SetFrameStrata("HIGH")     -- under the settings window (DIALOG)
    mover:SetFrameLevel(MOVER_LEVEL)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:RegisterForClicks("LeftButtonUp")

    mover.fill = mover:CreateTexture(nil, "BACKGROUND")
    mover.fill:SetAllPoints()
    mover.edges = {}
    for i, points in ipairs({
        { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
    }) do
        local e = mover:CreateTexture(nil, "BORDER")
        e:SetPoint(points[1]); e:SetPoint(points[2])
        if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
        mover.edges[i] = e
    end

    mover.label = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mover.label:SetPoint("CENTER")
    mover.label:SetWordWrap(false)

    mover:SetScript("OnDragStart", function()
        holder:SetMovable(true)
        AnchorTopLeft(holder)
        holder:StartMoving()
        holder.dragging = true
    end)
    mover:SetScript("OnDragStop", function()
        holder:StopMovingOrSizing()
        holder.dragging = nil
        local panel = List()[holder.index]
        if panel then
            SaveGeometry(holder, panel)
            Place(holder, panel)
        end
        SelectIndex(holder.index)
    end)
    mover:SetScript("OnClick", function() SelectIndex(holder.index) end)
    mover:SetScript("OnEnter", function(self)
        addon.Kit.Tip(self, "ANCHOR_TOP", List()[holder.index] and List()[holder.index].name,
            "Drag to move. Drag the corner grip to resize. Click to edit it in /xui > Panels.")
    end)
    mover:SetScript("OnLeave", function(self) addon.Kit.HideTip(self) end)

    -- Blizzard's chat-frame size grabber in the corner.
    local grip = CreateFrame("Button", nil, mover)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetFrameLevel(MOVER_LEVEL + 2)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        holder:SetResizable(true)
        if holder.SetResizeBounds then holder:SetResizeBounds(8, 8)
        elseif holder.SetMinResize then holder:SetMinResize(8, 8) end
        AnchorTopLeft(holder)
        holder:StartSizing("BOTTOMRIGHT")
        holder.dragging = true
    end)
    grip:SetScript("OnMouseUp", function()
        if not holder.dragging then return end
        holder:StopMovingOrSizing()
        holder.dragging = nil
        local panel = List()[holder.index]
        if panel then
            SaveGeometry(holder, panel)
            Place(holder, panel)
        end
        SelectIndex(holder.index)
    end)

    -- Live size and position in the label while dragging.
    mover:SetScript("OnUpdate", function()
        if not holder.dragging then return end
        local panel = List()[holder.index]
        if not panel then return end
        local cx, cy = holder:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and ux then
            mover.label:SetText(("%s   %d, %d   %d x %d"):format(panel.name or "",
                Round(cx - ux), Round(cy - uy), Round(holder:GetWidth()), Round(holder:GetHeight())))
        end
    end)
    mover:Hide()
    return mover
end

local function GetHolder(index)
    local holder = frames[index]
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:EnableMouse(false)        -- art never eats clicks
        holder:SetClampedToScreen(false)
        holder.bodies = {}
        holder.mover = CreateMover(holder)
        frames[index] = holder
    end
    holder.index = index
    return holder
end

local function Body(holder, look)
    if holder.bodies[look] == nil then
        local builder = BUILDERS[look]
        local ok, body = pcall(builder or function() end, holder)
        body = ok and body or false
        if body then
            body:SetAllPoints()
            NoMouse(body)
        end
        holder.bodies[look] = body
    end
    return holder.bodies[look] or nil
end

local function ApplyOne(index, panel)
    local holder = GetHolder(index)
    local look = panel.look or "actionbar"
    local body = Body(holder, look)
    if not body and look ~= "tooltip" then
        if not warned[look] then
            warned[look] = true
            addon:Print(("The %s panel art wasn't found in this game version; using the Tooltip look instead."):format(look))
        end
        look = "tooltip"
        body = Body(holder, look)
    end
    -- The holder has no art and stays shown (so a hidden panel's mover can
    -- still drag it); Show only hides the body.
    local visible = panel.shown ~= false
    for _, b in pairs(holder.bodies) do
        if b then b:SetShown(visible and b == body) end
    end

    if not holder.dragging then Place(holder, panel) end
    holder:SetFrameStrata(panel.strata or "BACKGROUND")
    local level = math.max(0, panel.level or 1)
    holder:SetFrameLevel(level)
    if body then
        SetLevelDeep(body, level)
        body:SetAlpha((panel.opacity or 100) / 100)
    end
    holder:Show()

    local mover = holder.mover
    mover:SetShown(unlocked)
    if unlocked then
        local selected = DB().selected == index
        if selected then
            mover.fill:SetColorTexture(1, 0.82, 0, 0.18)
        else
            mover.fill:SetColorTexture(0.25, 0.6, 1, 0.22)
        end
        for _, e in ipairs(mover.edges) do
            if selected then e:SetColorTexture(1, 0.82, 0, 0.9) else e:SetColorTexture(0.35, 0.7, 1, 0.9) end
        end
        local name = panel.name or ("Panel " .. index)
        mover.label:SetText(panel.shown == false and (name .. " (hidden)") or name)
    end
end

function addon:ApplyArtPanels()
    if not XpieUIDB then return end
    local list = List()
    for index, panel in ipairs(list) do
        addon:SafeCall(ApplyOne, index, panel)
    end
    for index = #list + 1, #frames do
        frames[index]:Hide()
        frames[index].mover:Hide()
    end
end

-- Just the selected panel: what a slider calls on every tick of a drag.
local function ApplySelected()
    local db = XpieUIDB and DB()
    local index = db and db.selected
    if index and db.list[index] then addon:SafeCall(ApplyOne, index, db.list[index]) end
end

function addon:AreArtPanelsUnlocked() return unlocked end

function addon:SetArtPanelsUnlocked(on)
    unlocked = on and true or false
    self:ApplyArtPanels()
    self:RefreshSettings()
end

-- ---------------------------------------------------------------------------
-- List changes
-- ---------------------------------------------------------------------------
local function UniqueName()
    local used = {}
    for _, p in ipairs(List()) do used[p.name or ""] = true end
    local n = 1
    while used["Panel " .. n] do n = n + 1 end
    return "Panel " .. n
end

function addon:NewArtPanel()
    SaveTyping()
    local panel = CopyTable(NEW_PANEL)
    panel.name = UniqueName()
    local list = List()
    list[#list + 1] = panel
    DB().selected = #list
    unlocked = true              -- show the mover so it can be dragged into place
    self:ApplyArtPanels()
    self:RefreshSettings()
    return panel
end

function addon:DeleteSelectedArtPanel()
    local db = DB()
    SaveTyping()
    local index = db.selected
    if not (index and db.list[index]) then return end
    table.remove(db.list, index)
    if #db.list == 0 then db.selected = nil else db.selected = math.min(index, #db.list) end
    self:ApplyArtPanels()
    self:RefreshSettings()
end

addon:RegisterCommand("panels", function()
    addon:SetArtPanelsUnlocked(not unlocked)
    addon:Print(unlocked and "Panels unlocked: drag to move, drag the corner to resize. /xui panels again to lock."
        or "Panels locked.")
end, "Unlock or lock the art panels for dragging")

-- ---------------------------------------------------------------------------
-- Settings page
-- ---------------------------------------------------------------------------
function addon:BuildArtPanelsPage()
    local page = addon:NewSettingsPage({ get = function() end, set = function() end })
    settingsPage = page
    page:Title("Panels", "Art panels you place yourself, made from Blizzard's own frame art.")

    local function Sel() return addon:GetSelectedArtPanel() end
    -- A control on the selected panel: reads fall back to the new-panel
    -- default; a write with no panel puts the control back. live (sliders):
    -- MinimalSlider calls set on every tick of a drag, so only the selected
    -- panel is re-applied and the page isn't rebuilt (nothing else on it
    -- shows these values).
    local function Field(key, live)
        return function()
            local p = Sel()
            if p and p[key] ~= nil then return p[key] end
            return NEW_PANEL[key]
        end, function(value)
            local p = Sel()
            if not p then addon:RefreshSettings() return end
            if p[key] == value then return end
            p[key] = value
            if live then
                ApplySelected()
            else
                addon:ApplyArtPanels()
                addon:RefreshSettings()
            end
        end
    end

    local halfW = math.floor((UIParent:GetWidth() or 4000) / 2 + 0.5)
    local halfH = math.floor((UIParent:GetHeight() or 2000) / 2 + 0.5)
    -- Live ranges (the screen size at login can be before the UI scale is
    -- applied): the centre can go half the panel past each screen edge, so a
    -- panel can sit flush with, or hang off, the bottom like the bars do.
    local function ScreenHalf(horizontal)
        return ((horizontal and UIParent:GetWidth() or UIParent:GetHeight()) or 0) / 2
    end
    local function PanelSize(key) local p = Sel(); return (p and p[key]) or NEW_PANEL[key] end
    local function XRange() local r = ScreenHalf(true) + PanelSize("width") / 2; return -r, r end
    local function YRange() local r = ScreenHalf(false) + PanelSize("height") / 2; return -r, r end
    local function WRange() return 8, math.max(16, ScreenHalf(true) * 2) end
    local function HRange() return 8, math.max(16, ScreenHalf(false) * 2) end

    page:Header("Panels")
    page:Dropdown({
        label = "Panel", icon = "INV_Misc_Note_01",
        description = "Which panel the settings below change. Clicking a panel's mover while unlocked picks it too.",
        values = function()
            local values = {}
            for i, p in ipairs(List()) do values[#values + 1] = { key = i, label = p.name or ("Panel " .. i) } end
            return values
        end,
        get = function() return DB().selected end,
        set = function(value) SelectIndex(value) end,
    })
    local empty = page:Note("")
    page.refreshers[#page.refreshers + 1] = function()
        empty:SetText(#List() == 0 and "|cffffd200No panels yet. Click New Panel.|r" or "")
    end
    page:Button("New Panel", function() addon:NewArtPanel() end)

    local unlock = page:Button("Unlock Panels", function()
        addon:SetArtPanelsUnlocked(not unlocked)
    end)
    page.refreshers[#page.refreshers + 1] = function()
        unlock:SetText(unlocked and "Lock Panels" or "Unlock Panels")
    end

    -- Two clicks, on the same panel: the arm is the panel it was armed on,
    -- so picking another panel in between (list or mover) disarms it.
    local armedPanel, armCount = nil, 0
    local delete
    local function Disarm()
        armedPanel = nil
        delete:SetText("Delete Panel")
    end
    delete = page:Button("Click Again to Delete", function()
        local p = Sel()
        if not p then return end
        if armedPanel == p then
            Disarm()
            addon:DeleteSelectedArtPanel()
        else
            armedPanel = p
            armCount = armCount + 1
            local mine = armCount
            delete:SetText("Click Again to Delete")
            C_Timer.After(5, function()
                if armedPanel and armCount == mine then Disarm() end
            end)
        end
    end)
    delete:SetText("Delete Panel")   -- sized for the longer text above
    page.refreshers[#page.refreshers + 1] = function()
        if armedPanel and armedPanel ~= Sel() then Disarm() end
        delete:SetEnabled(Sel() ~= nil)
    end

    page:Header("Look")
    local getName, setName = Field("name")
    page:TextInput({
        label = "Name", icon = "INV_Misc_Note_02", maxLetters = 40,
        description = "Shown in the Panel list and on the panel's mover.",
        get = getName,
        set = function(value)
            if value ~= "" then setName(value) else addon:RefreshSettings() end   -- empty: put the name back
        end,
    })
    local getLook, setLook = Field("look")
    page:Dropdown({
        label = "Look", icon = "INV_Fabric_Silk_02",
        description = "Action Bar: the frame behind action bar 1. Tooltip: Blizzard's dark tooltip. Dialog: the classic gold-bordered dialog box. Quest Tracker: Edit Mode's tracker background. Window: the world map's metal frame over its rock background.",
        values = function() return addon.ART_PANEL_LOOKS end,
        get = getLook, set = setLook,
    })
    local getOpacity, setOpacity = Field("opacity", true)
    page:Slider({
        label = "Opacity", icon = "Spell_Shadow_Invisibility", min = 0, max = 100, step = 1, format = "%d%%",
        description = "The whole panel's opacity.",
        get = getOpacity, set = setOpacity,
    })
    local getShown, setShown = Field("shown")
    page:Checkbox({
        label = "Show", icon = "Ability_Hunter_EagleEye",
        description = "Off hides the panel but keeps it. While unlocked its mover still shows, marked (hidden).",
        get = function() return getShown() ~= false end,
        set = function(value) setShown(value and true or false) end,
    })

    page:Header("Position and Size")
    local getX, setX = Field("x", true)
    page:Slider({
        label = "X", icon = "Ability_Rogue_Sprint", min = -halfW, max = halfW, range = XRange, step = 1, format = "%d",
        description = "Left or right of the screen's centre, to the panel's centre. The arrows step 1.",
        get = getX, set = setX,
    })
    local getY, setY = Field("y", true)
    page:Slider({
        label = "Y", icon = "Spell_Magic_FeatherFall", min = -halfH, max = halfH, range = YRange, step = 1, format = "%d",
        description = "Above or below the screen's centre, to the panel's centre. The arrows step 1.",
        get = getY, set = setY,
    })
    local getW, setW = Field("width", true)
    page:Slider({
        label = "Width", icon = "Trade_Engineering", min = 8, max = halfW * 2, range = WRange, step = 1, format = "%d",
        description = "The arrows step 1. You can also drag the mover's corner grip while unlocked.",
        get = getW, set = setW,
    })
    local getH, setH = Field("height", true)
    page:Slider({
        label = "Height", icon = "Spell_Nature_Earthquake", min = 8, max = halfH * 2, range = HRange, step = 1, format = "%d",
        description = "The arrows step 1. You can also drag the mover's corner grip while unlocked.",
        get = getH, set = setH,
    })

    page:Header("Layer")
    local getStrata, setStrata = Field("strata")
    page:Dropdown({
        label = "Layer", icon = "INV_Misc_Book_09",
        description = "Background puts it behind the game's own bars and windows. Higher layers draw over more of the UI.",
        values = function() return addon.ART_PANEL_STRATA end,
        get = getStrata, set = setStrata,
    })
    local getLevel, setLevel = Field("level", true)
    page:Slider({
        label = "Level", icon = "INV_Misc_Book_11", min = 0, max = 50, step = 1, format = "%d",
        description = "Order inside its layer: a higher level draws over a lower one, so one panel can sit over another.",
        get = getLevel, set = setLevel,
    })

    page:Finish()
    return page
end
