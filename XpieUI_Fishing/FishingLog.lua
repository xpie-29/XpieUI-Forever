-- FishingLog.lua  (XpieUI_Fishing module)
-- The Fishing Log's on-screen window (its fishing board) in our look:
--   * Frame Style: one of our looks (Tooltip, Dialog, Quest Tracker, Window,
--     Action Bar), none, or The Fishing Log's own; with its opacity.
--   * Background: a colour and its opacity, inside the frame (in place of
--     The Fishing Log's navy background and its own opacity button).
--   * Simple Icon Frame: the fishing icon at the top left without its gold
--     achievement ring, just the icon in a thin dark edge.
--   * Frenzy Glow: off hides the orange glow The Fishing Log puts around the
--     window while the water is in a feeding frenzy (the banner stays).
-- Nothing else of The Fishing Log is changed.
--
-- The Fishing Log internals used (checked against 1.3.1, Rework/Board.lua):
--   _G.TheFishingLog (MF), MF.Rework.Board (B): B:Update() lays the board out
--     each time The Fishing Log updates it (out of combat).
--   AnglersLodgeBoard (f), built the first time the board opens: a
--     BackdropTemplate frame (navy WHITE8X8 background, gold dialog border;
--     B:SetBackgroundAlpha sets its colour again), .badge (W:FramedIcon: a
--     black BACKGROUND square, the icon, .rim the achievement ring), .glow
--     (the frenzy glow, a child frame it shows and pulses), .opacityButton /
--     .opacityPop (its background opacity control). Its parent is the
--     original board underneath, which moves and hides it.

local addonName, ns = ...
local core = XpieUI

local TARGET = "TheFishingLog"

local plugin = core:RegisterPlugin("fishinglog", {
    module      = addonName,
    title       = "The Fishing Log",
    description = "The Fishing Log's fishing window in our look: the frame style, background colour and opacity, a plain icon frame, and its frenzy glow on or off.",
    addon       = TARGET,
    defaults    = {
        look        = "tooltip",   -- an ART_PANEL_LOOKS key, "none", or "original" (The Fishing Log's own)
        lookOpacity = 100,         -- %
        bgColor     = "000000",
        bgOpacity   = 80,          -- %
        simpleIcon  = true,
        frenzyGlow  = true,
        mapButtons  = true,        -- the world map's Frenzies / Pools buttons as red buttons
    },
})

local function DB() return plugin.db end
local function Board() return _G.AnglersLodgeBoard end
local function Running() return core:IsPluginRunning(plugin) end

-- How far in from the frame's edge the background colour starts, per look
-- (inside its border).
local INSET = { tooltip = 3, dialog = 9, tracker = 4, window = 6, actionbar = 2, none = 0 }

local hider = CreateFrame("Frame")
hider:Hide()

local holder, fill
local bodies = {}           -- [look] = body (false: not in this game)
local saved                 -- The Fishing Log's own: backdrop colours, the ring's alpha
local zeroing = false

-- ---------------------------------------------------------------------------
-- Our art, under the board (on its parent, a level below it)
-- ---------------------------------------------------------------------------
local function Body(look)
    if bodies[look] == nil then
        local body = core.CreateArtBody and core:CreateArtBody(look, holder) or false
        if body then
            body:SetFrameLevel(holder:GetFrameLevel() + 1)
            -- the look's own centre off: the background colour shows instead
            if body.Center then body.Center:SetAlpha(0) end
            if look == "dialog" and body.SetBackdropColor then body:SetBackdropColor(0, 0, 0, 0) end
        end
        bodies[look] = body
    end
    return bodies[look] or nil
end

local function MakeHolder(f)
    holder = CreateFrame("Frame", nil, f:GetParent())
    holder:SetAllPoints(f)
    holder:EnableMouse(false)
    fill = holder:CreateTexture(nil, "BACKGROUND", nil, -8)
    -- shows and hides with the board
    f:HookScript("OnShow", function() if holder.on then holder:Show() end end)
    f:HookScript("OnHide", function() holder:Hide() end)
    -- The Fishing Log putting its background colour back (its opacity control)
    hooksecurefunc(f, "SetBackdropColor", function(self)
        if zeroing or not holder.on then return end
        zeroing = true
        self:SetBackdropColor(0, 0, 0, 0)
        zeroing = false
    end)
end

-- ---------------------------------------------------------------------------
-- Styling the board
-- ---------------------------------------------------------------------------
local function Restore(f)
    if not saved then return end
    zeroing = true
    f:SetBackdropColor(unpack(saved.bg))
    f:SetBackdropBorderColor(unpack(saved.border))
    zeroing = false
    if f.opacityButton then f.opacityButton:SetParent(f) end
    if f.opacityPop then f.opacityPop:SetParent(f) end
    saved = nil
    if holder then holder.on = false; holder:Hide() end
end

local function Style()
    local f = Board()
    if not f then return end
    local db = DB()
    local on = Running() and db.look ~= "original"

    -- Frenzy glow and the icon frame (also with The Fishing Log's own look)
    if f.glow then f.glow:SetParent((Running() and not db.frenzyGlow) and hider or f) end
    local rim = f.badge and f.badge.rim
    if rim then rim:SetAlpha((Running() and db.simpleIcon) and 0 or 1) end

    if not on then Restore(f) return end
    if not holder then MakeHolder(f) end

    if not saved then
        saved = { bg = { f:GetBackdropColor() }, border = { f:GetBackdropBorderColor() } }
        -- its background opacity control: ours does that now
        if f.opacityButton then f.opacityButton:SetParent(hider) end
        if f.opacityPop then f.opacityPop:SetParent(hider) end
    end
    zeroing = true
    f:SetBackdropColor(0, 0, 0, 0)
    f:SetBackdropBorderColor(0, 0, 0, 0)
    zeroing = false

    holder:SetFrameStrata(f:GetFrameStrata())
    holder:SetFrameLevel(math.max(0, f:GetFrameLevel() - 2))
    holder.on = true
    holder:SetShown(f:IsShown())

    local look = db.look or "tooltip"
    local body = look ~= "none" and Body(look) or nil
    for _, b in pairs(bodies) do
        if b then b:SetShown(b == body) end
    end
    if body then body:SetAlpha((db.lookOpacity or 100) / 100) end

    local inset = body and (INSET[look] or 3) or 0
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", inset, -inset)
    fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    local r, g, b = 0, 0, 0
    if core.HexToRGB then r, g, b = core.HexToRGB(db.bgColor or "000000") end
    fill:SetColorTexture(r or 0, g or 0, b or 0, (db.bgOpacity or 80) / 100)
end

-- The board is built the first time it opens, and laid out on each update:
-- styled then (cheap: a few setters).
local hooked = false
local function Hook()
    if hooked then return end
    local mf = _G.TheFishingLog
    local B = mf and mf.Rework and mf.Rework.Board
    if not (B and B.Update) then return end
    hooked = true
    hooksecurefunc(B, "Update", function() core:SafeCall(Style) end)
end

function plugin:OnLogin()
    Hook()
    Style()
end

function plugin:Apply()
    Hook()
    Style()
end

-- ---------------------------------------------------------------------------
-- The world map's Frenzies / Pools buttons as the game's red buttons
-- ---------------------------------------------------------------------------
-- The Fishing Log puts a small box on the world map (on its ScrollContainer)
-- with two of its own flat buttons, .frenzy and .pools (MF:CreateButton,
-- Widgets.lua; built in MF:RefreshMapLayerControls, MapPins.lua). Ours, a
-- UIPanelButtonTemplate each, lie over them: a click is theirs (Click()),
-- their text is copied over, a right-drag moves the box as theirs does.
-- Theirs fade out (alpha 0, mouse off) while ours show.
local mapButtons = {}       -- [theirs] = ours

local function MapBox()
    local map = _G.WorldMapFrame
    local viewport = map and (map.ScrollContainer or map)
    if not viewport then return end
    for _, child in ipairs({ viewport:GetChildren() }) do
        if child.frenzy and child.pools then return child end
    end
end

local function RedButton(theirs)
    local ours = mapButtons[theirs]
    if ours then return ours end
    ours = CreateFrame("Button", nil, theirs:GetParent(), "UIPanelButtonTemplate")
    ours:SetAllPoints(theirs)
    ours:SetFrameLevel(theirs:GetFrameLevel() + 2)
    ours:SetText(theirs:GetText() or "")
    ours:SetScript("OnClick", function() theirs:Click() end)
    ours:RegisterForDrag("RightButton")
    ours:SetScript("OnDragStart", function() local s = theirs:GetScript("OnDragStart"); if s then s(theirs) end end)
    ours:SetScript("OnDragStop", function() local s = theirs:GetScript("OnDragStop"); if s then s(theirs) end end)
    ours:SetScript("OnEnter", function() local s = theirs:GetScript("OnEnter"); if s then s(theirs) end end)
    ours:SetScript("OnLeave", function() local s = theirs:GetScript("OnLeave"); if s then s(theirs) end end)
    hooksecurefunc(theirs, "SetText", function(_, text) ours:SetText(text or "") end)
    mapButtons[theirs] = ours
    return ours
end

local function StyleMapButtons()
    local box = MapBox()
    if not box then return end
    local on = Running() and DB().mapButtons
    for _, theirs in ipairs({ box.frenzy, box.pools }) do
        if on then
            local ours = RedButton(theirs)
            ours:SetText(theirs:GetText() or "")
            ours:Show()
            theirs:SetAlpha(0)
            theirs:EnableMouse(false)
        elseif mapButtons[theirs] then
            mapButtons[theirs]:Hide()
            theirs:SetAlpha(1)
            theirs:EnableMouse(true)
        end
    end
end

local mapHooked = false
local function HookMap()
    local mf = _G.TheFishingLog
    if mapHooked or not (mf and mf.RefreshMapLayerControls) then return end
    mapHooked = true
    hooksecurefunc(mf, "RefreshMapLayerControls", function() core:SafeCall(StyleMapButtons) end)
end

-- On top of the window's Apply and OnLogin above.
local applyWindow, loginWindow = plugin.Apply, plugin.OnLogin
function plugin:Apply()
    applyWindow(self)
    HookMap()
    core:SafeCall(StyleMapButtons)
end
function plugin:OnLogin()
    loginWindow(self)
    HookMap()
end

-- What the module sees (testing).
core:RegisterCommand("fishinglog", function()
    local mf = _G.TheFishingLog
    local f = Board()
    core:Print(("Fishing Log: addon %s, board %s, update hook %s, styled %s."):format(
        mf and "loaded" or "missing", f and (f:IsShown() and "shown" or "built, hidden") or "not built yet (open it once)",
        tostring(hooked), tostring(holder and holder.on or false)))
end, "Check the Fishing module can see The Fishing Log's window (testing)")

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
local SWATCHES = {
    { hex = "000000", name = "Black" },
    { hex = "17172f", name = "Tooltip Blue" },
    { hex = "0a0d17", name = "The Fishing Log's Navy" },
    { hex = "1c140c", name = "Dark Brown" },
    { hex = "262626", name = "Charcoal" },
}

local function Looks()
    local list = {}
    for _, look in ipairs(core.ART_PANEL_LOOKS or {}) do list[#list + 1] = look end
    list[#list + 1] = { key = "none", label = "None" }
    list[#list + 1] = { key = "original", label = "The Fishing Log's Own" }
    return list
end

function plugin:BuildSettings(page)
    page:Header("Fishing Window")
    page:Dropdown({ key = "look", label = "Frame Style", icon = "INV_Fabric_Silk_02",
        description = "The frame around The Fishing Log's window. None: no frame, just the background colour. The Fishing Log's Own: its navy and gold look, untouched.",
        values = Looks })
    page:Slider({ key = "lookOpacity", label = "Frame Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the frame is." })
    page:ColorChoice({ key = "bgColor", label = "Background Colour", icon = "INV_Misc_Gem_Sapphire_02", swatches = SWATCHES,
        description = "The colour inside the frame. Pick one or type a hex colour (like 1c140c) and press Enter." })
    page:Slider({ key = "bgOpacity", label = "Background Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the background colour is. (The Fishing Log's own background button is hidden while our frame is on: this does that.)" })

    page:Header("Details")
    page:Checkbox({ key = "simpleIcon", label = "Simple Icon Frame", icon = "Trade_Fishing",
        description = "The fishing icon at the window's top left without its gold achievement ring: just the icon in a thin dark edge." })
    page:Checkbox({ key = "frenzyGlow", label = "Frenzy Glow", icon = "Spell_Fire_Fire",
        description = "The orange glow The Fishing Log puts around the window while the water is in a feeding frenzy. Off: no glow (the frenzy banner inside the window stays)." })

    page:Header("World Map")
    page:Checkbox({ key = "mapButtons", label = "Red Map Buttons", icon = "INV_Misc_Map_01",
        description = "The Fishing Log's Frenzies and Pools buttons on the world map as the game's red buttons. They work as before: click to turn the marks on or off, right-drag to move them." })
end
