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
--   * Action Bar Look: the bottom row of buttons as an action bar.
--   * Red Map Buttons: the world map's Frenzies / Pools buttons as the
--     game's red buttons, with no box behind them.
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
        mapX        = 0,           -- the map buttons moved from The Fishing Log's place
        mapY        = 0,
        actionBar   = true,        -- the bottom row as an action bar
        barSize     = 28,          -- its buttons, px (The Fishing Log's are 26)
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

-- ---------------------------------------------------------------------------
-- The bottom row as an action bar
-- ---------------------------------------------------------------------------
-- The board's buttons (Cast, Lure, Food: The Fishing Log's secure buttons;
-- Gear, Journal, Volume, Stop, Share: its icon buttons; 26px with the old
-- quickslot edge, in two groups) as one centred row of action buttons: the
-- slot, icon frame, mask, mouseover and pressed art read off the game's
-- ActionButton1, action bar 1's border and dividers round the row (core
-- CreateBarArt). Laid out after each of The Fishing Log's updates (it only
-- updates out of combat: the secure buttons can't move in combat).
local ROW = { "cast", "lure", "food", "pole", "journal", "volume", "stop", "share" }
local ROW_GAP = 2           -- Edit Mode's default padding between action buttons
local TFL_SIZE = 26         -- The Fishing Log's
local ICON_FRAME = "UI-HUD-ActionBar-IconFrame"
local barArt

local ART
local function ActionArt()
    if ART then return ART end
    local function A(tex) return tex and tex.GetAtlas and tex:GetAtlas() or nil end
    local b = _G.ActionButton1
    local a = {
        normal = A(b and b:GetNormalTexture()), pushed = A(b and b:GetPushedTexture()),
        lit = A(b and b:GetHighlightTexture()), slot = A(b and b.SlotBackground), mask = A(b and b.IconMask),
    }
    local NAMES = { normal = ICON_FRAME, pushed = ICON_FRAME .. "-Down", lit = ICON_FRAME .. "-Mouseover",
        slot = ICON_FRAME .. "-Background", mask = ICON_FRAME .. "-Mask" }
    for key, name in pairs(NAMES) do
        if not (a[key] and core.Kit.HasAtlas(a[key])) then a[key] = core.Kit.HasAtlas(name) and name or nil end
    end
    ART = a
    return a
end

local function IconOf(b) return b.icon or (b.GetNormalTexture and b:GetNormalTexture()) end

local function ButtonArt(b, on)
    local art = ActionArt()
    local x = b.xuiArt
    if on and not x then
        x = { faded = {} }
        -- its quickslot edges (OVERLAY), to fade
        for _, r in ipairs({ b:GetRegions() }) do
            if r:GetObjectType() == "Texture" and r:GetDrawLayer() == "OVERLAY" and r ~= IconOf(b) then
                x.faded[#x.faded + 1] = { r, r:GetAlpha() }
            end
        end
        x.slot = b:CreateTexture(nil, "BACKGROUND", nil, -2)
        x.slot:SetAllPoints(b)
        if art.slot then x.slot:SetAtlas(art.slot) else x.slot:SetColorTexture(0, 0, 0, 0.6) end
        local function Frame(layer, sub, atlas)
            if not atlas then return end
            local t = b:CreateTexture(nil, layer, nil, sub)
            t:SetAtlas(atlas)
            t:SetPoint("TOPLEFT", b, "TOPLEFT")
            t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", b:GetWidth() / 45, 0)   -- Blizzard's 46x45 on a 45 button
            return t
        end
        x.border = Frame("OVERLAY", 2, art.normal)
        x.pushed = Frame("OVERLAY", 3, art.pushed)
        x.lit = Frame("HIGHLIGHT", 0, art.lit)
        if x.pushed then x.pushed:Hide() end
        if art.mask and b.CreateMaskTexture then
            x.mask = b:CreateMaskTexture()
            x.mask:SetAtlas(art.mask)
            x.mask:SetAllPoints(b)
        end
        b:HookScript("OnMouseDown", function() if x.on and x.pushed then x.pushed:Show() end end)
        b:HookScript("OnMouseUp", function() if x.pushed then x.pushed:Hide() end end)
        -- The Fishing Log sets the secure buttons' icon again on each update
        if b.SetNormalTexture then
            hooksecurefunc(b, "SetNormalTexture", function(self)
                local icon = IconOf(self)
                if x.on and x.mask and icon and icon.AddMaskTexture then
                    pcall(icon.RemoveMaskTexture, icon, x.mask)
                    icon:AddMaskTexture(x.mask)
                end
            end)
        end
        b.xuiArt = x
    end
    if not x then return end
    x.on = on
    for _, t in ipairs({ x.slot, x.border, x.lit }) do if t then t:SetShown(on) end end
    if not on and x.pushed then x.pushed:Hide() end
    for _, f in ipairs(x.faded) do f[1]:SetAlpha(on and 0 or f[2]) end
    local hl, pu = b:GetHighlightTexture(), b:GetPushedTexture()
    if hl then hl:SetAlpha(on and 0 or 1) end
    if pu then pu:SetAlpha(on and 0 or 1) end
    local icon = IconOf(b)
    if icon and x.mask and icon.AddMaskTexture then
        if on and not x.masked then icon:AddMaskTexture(x.mask); x.masked = true
        elseif not on and x.masked then icon:RemoveMaskTexture(x.mask); x.masked = false end
    end
end

local barOn = false
local function StyleBar(f)
    if InCombatLockdown() or not f.actRule then return end
    local db = DB()
    local on = Running() and db.actionBar and true or false
    if not on and not barOn then return end
    local size = on and (db.barSize or 28) or TFL_SIZE
    local list = {}
    for _, key in ipairs(ROW) do
        local b = f[key]
        if b then
            ButtonArt(b, on)
            b:SetSize(size, size)
            if b:IsShown() then list[#list + 1] = b end
        end
    end
    if on then
        -- one row, centred under the board's last rule
        local width = #list * size + (#list - 1) * ROW_GAP
        -- Anchored to the board itself, where its rule is (Place keeps the
        -- rule's offset from the board's top left in tflX / tflY): the
        -- secure buttons can't be anchored to a texture.
        local rule = f.actRule
        local rx, ry = rule.tflX, rule.tflY
        if not (rx and ry) then
            local top, rtop = f:GetTop(), rule:GetTop()
            if not (top and rtop and f:GetLeft() and rule:GetLeft()) then return end
            rx, ry = rule:GetLeft() - f:GetLeft(), rtop - top
        end
        local x0 = rx + math.floor(((rule:GetWidth() or 276) - width) / 2 + 0.5)
        local y0 = ry - (rule:GetHeight() or 1) - 7
        for i, b in ipairs(list) do
            b:ClearAllPoints()
            if i == 1 then b:SetPoint("TOPLEFT", f, "TOPLEFT", x0, y0)
            else b:SetPoint("LEFT", list[i - 1], "RIGHT", ROW_GAP, 0) end
            b.tflX, b.tflY = nil, nil     -- The Fishing Log places them again if we stop
        end
        barArt = barArt or (core.CreateBarArt and core:CreateBarArt(f))
        if barArt then barArt:Layout(list) end
    else
        if barArt then barArt:Hide() end
        -- The Fishing Log's own places back on its next update
        f.actionsY = nil
        for _, b in ipairs(list) do b.tflX, b.tflY = nil, nil end
        local mf = _G.TheFishingLog
        local B = mf and mf.Rework and mf.Rework.Board
        barOn = false
        if B and B.Update then B:Update() end
        return
    end
    barOn = on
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
    hooksecurefunc(B, "Update", function()
        core:SafeCall(Style)
        local f = Board()
        if f then core:SafeCall(StyleBar, f) end
    end)
end

function plugin:OnLogin()
    Hook()
    Style()
end

function plugin:Apply()
    Hook()
    Style()
    local f = Board()
    if f then core:SafeCall(StyleBar, f) end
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
    -- the box's own tooltip background and edge: only our buttons show
    if box.SetBackdropColor then
        if on and not box.xuiBackdrop then
            box.xuiBackdrop = { { box:GetBackdropColor() }, { box:GetBackdropBorderColor() } }
            box:SetBackdropColor(0, 0, 0, 0)
            box:SetBackdropBorderColor(0, 0, 0, 0)
        elseif not on and box.xuiBackdrop then
            box:SetBackdropColor(unpack(box.xuiBackdrop[1]))
            box:SetBackdropBorderColor(unpack(box.xuiBackdrop[2]))
            box.xuiBackdrop = nil
        end
    end
    for _, theirs in ipairs({ box.frenzy, box.pools }) do
        if on then
            local ours = RedButton(theirs)
            -- where theirs is, moved by Map Buttons X / Y (both together)
            ours:ClearAllPoints()
            ours:SetSize(theirs:GetSize())
            ours:SetPoint("CENTER", theirs, "CENTER", DB().mapX or 0, DB().mapY or 0)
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

    page:Checkbox({ key = "actionBar", label = "Action Bar Look", icon = "INV_Misc_Spyglass_02",
        description = "The buttons along the window's bottom (Cast, Lure, Food, Gear, Journal, Volume, Stop, Share) as an action bar: the game's action button art on each, one centred row, action bar 1's border round it. They work as before." })
    page:Slider({ key = "barSize", label = "Action Button Size", icon = "Trade_Engineering", min = 22, max = 30, step = 1, format = "%d px",
        description = "The buttons' size (The Fishing Log's own are 26). The arrows step 1." })

    page:Header("World Map")
    page:Checkbox({ key = "mapButtons", label = "Red Map Buttons", icon = "INV_Misc_Map_01",
        description = "The Fishing Log's Frenzies and Pools buttons on the world map as the game's red buttons. They work as before: click to turn the marks on or off, right-drag to move them." })
    page:Slider({ key = "mapX", label = "Map Buttons X", icon = "Ability_Rogue_Sprint", min = -800, max = 800, step = 1, format = "%d",
        description = "Moves both map buttons left (-) or right (+) from where The Fishing Log puts them. They stay inside the map. The arrows step 1." })
    page:Slider({ key = "mapY", label = "Map Buttons Y", icon = "Spell_Magic_FeatherFall", min = -600, max = 600, step = 1, format = "%d",
        description = "Moves both map buttons down (-) or up (+) from where The Fishing Log puts them. The arrows step 1." })
end
